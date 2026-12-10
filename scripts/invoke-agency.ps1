#Requires -Version 5.1
# Windows bridge used by the installed agency.cmd.
# The bin stub is ASCII and starts this file; this file calls scripts\agency.cmd,
# which is the launcher CMD on this runner can execute.
$ErrorActionPreference = 'Stop'
if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) {
  $PSNativeCommandUseErrorActionPreference = $false
}

$root = $env:AGENCY_ROOT
if ([string]::IsNullOrWhiteSpace($root)) {
  $root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}
$root = $root.TrimEnd('\')
$agencyCmd = Join-Path $root 'scripts\agency.cmd'
if (-not (Test-Path -LiteralPath $agencyCmd -PathType Leaf)) {
  [Console]::Error.WriteLine("agency: scripts\agency.cmd not found under $root")
  exit 1
}

function ConvertTo-Win32Argument {
  param([string[]]$Values)
  $parts = New-Object System.Collections.Generic.List[string]
  foreach ($value in $Values) {
    if ($null -eq $value) { $value = '' }
    $needsQuote = $value.Length -eq 0 -or $value -match '[\s"&|<>^()]' -or $value -match '[^\x00-\x7F]'
    if (-not $needsQuote) {
      $parts.Add($value)
      continue
    }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    $slashes = 0
    foreach ($ch in $value.ToCharArray()) {
      if ($ch -eq '\') { $slashes++; continue }
      if ($ch -eq '"') {
        [void]$sb.Append('\', ($slashes * 2 + 1))
        [void]$sb.Append('"')
        $slashes = 0
        continue
      }
      if ($slashes -gt 0) { [void]$sb.Append('\', $slashes); $slashes = 0 }
      [void]$sb.Append($ch)
    }
    if ($slashes -gt 0) { [void]$sb.Append('\', ($slashes * 2)) }
    [void]$sb.Append('"')
    $parts.Add($sb.ToString())
  }
  return ($parts -join ' ')
}

$userArgs = @()
if ($args.Count -gt 0) { $userArgs = @($args) }
$inner = ConvertTo-Win32Argument (@($agencyCmd) + $userArgs)
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'
# A bare "exit /b" in this command line clears the code. Delayed expansion
# captures it after call. agency: "!" in an argument is expanded by /v:on.
# Upgrade path: pass the exit code through a side file if a path contains "!".
$psi.Arguments = '/v:on /d /s /c "call ' + $inner + ' & exit /b !ERRORLEVEL!"'
$psi.UseShellExecute = $false
try {
  $cwd = (Get-Location).ProviderPath
} catch {
  $cwd = [Environment]::CurrentDirectory
}
if (-not [string]::IsNullOrWhiteSpace($cwd)) { $psi.WorkingDirectory = $cwd }
$proc = [System.Diagnostics.Process]::Start($psi)
$proc.WaitForExit()
exit $proc.ExitCode
