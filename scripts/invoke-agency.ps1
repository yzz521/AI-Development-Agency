#Requires -Version 5.1
# Windows bridge used by the installed agency.cmd.
# The bin stub is ASCII and starts this file; this file calls scripts\agency.cmd,
# which is the launcher CMD on this runner can execute.
$ErrorActionPreference = 'Stop'
if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) {
  $PSNativeCommandUseErrorActionPreference = $false
}

function Stop-Agency([int]$Code) {
  # exit in a nested script does not end powershell -File. The entry script reads this.
  $global:AGENCY_EXIT = $Code
  exit $Code
}

$root = $env:AGENCY_ROOT
if ([string]::IsNullOrWhiteSpace($root)) {
  $root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}
$root = $root.TrimEnd('\')
$agencyCmd = Join-Path $root 'scripts\agency.cmd'
if (-not (Test-Path -LiteralPath $agencyCmd -PathType Leaf)) {
  [Console]::Error.WriteLine("agency: scripts\agency.cmd not found under $root")
  Stop-Agency 1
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

function Find-GitBash {
  if (-not [string]::IsNullOrWhiteSpace($env:AGENCY_BASH)) {
    if (Test-Path -LiteralPath $env:AGENCY_BASH -PathType Leaf) {
      return [System.IO.Path]::GetFullPath($env:AGENCY_BASH)
    }
    return $null
  }
  if ($env:AGENCY_SKIP_BASH_SEARCH -eq '1') { return $null }
  $candidates = New-Object System.Collections.Generic.List[string]
  $roots = New-Object System.Collections.Generic.List[string]
  if ($env:ProgramFiles) { $roots.Add($env:ProgramFiles) }
  if (${env:ProgramFiles(x86)}) { $roots.Add(${env:ProgramFiles(x86)}) }
  if ($env:LOCALAPPDATA) { $roots.Add((Join-Path $env:LOCALAPPDATA 'Programs')) }
  foreach ($gitRoot in $roots) {
    $git = Join-Path $gitRoot 'Git'
    # usr\bin\bash.exe is the real binary. bin\bash.exe can drop the exit code.
    $candidates.Add((Join-Path $git 'usr\bin\bash.exe'))
    $candidates.Add((Join-Path $git 'bin\bash.exe'))
  }
  foreach ($key in @(
      'HKCU:\Software\GitForWindows',
      'HKLM:\Software\GitForWindows',
      'HKLM:\Software\WOW6432Node\GitForWindows'
    )) {
    try {
      $install = [string](Get-ItemProperty -Path $key -Name InstallPath -ErrorAction Stop).InstallPath
    } catch { continue }
    if ([string]::IsNullOrWhiteSpace($install)) { continue }
    $install = $install.Trim().TrimEnd('\')
    $candidates.Add((Join-Path $install 'usr\bin\bash.exe'))
    $candidates.Add((Join-Path $install 'bin\bash.exe'))
  }
  foreach ($candidate in $candidates) {
    if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
      return [System.IO.Path]::GetFullPath($candidate)
    }
  }
  return $null
}

$agencySh = Join-Path $root 'scripts\agency.sh'
if (-not (Test-Path -LiteralPath $agencySh -PathType Leaf)) {
  [Console]::Error.WriteLine("agency: scripts\agency.sh not found under $root")
  Stop-Agency 1
}
$bash = Find-GitBash
if (-not $bash) {
  & (Join-Path $PSScriptRoot 'install-cli.ps1') -ShowBashMissing
  Stop-Agency 1
}

$userArgs = @()
if ($args.Count -gt 0) { $userArgs = @($args) }
$exitFile = [System.IO.Path]::GetTempFileName()
$runner = Join-Path ([System.IO.Path]::GetTempPath()) ('agency-runner-' + [guid]::NewGuid().ToString('n') + '.sh')
$runnerBody = @'
set +e
"$1" "${@:2}"
status=$?
out="$AGENCY_EXIT_FILE"
case "$out" in
  [A-Za-z]:*) out="$(cygpath -u "$out")" ;;
esac
printf '%s' "$status" > "$out"
exit "$status"
'@
$utf8 = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllText($runner, ($runnerBody -replace "`r`n", "`n"), $utf8)
$code = 0
try {
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $bash
  $psi.Arguments = ConvertTo-Win32Argument (@($runner, $agencySh) + $userArgs)
  $psi.UseShellExecute = $false
  try { $psi.EnvironmentVariables['LANG'] = 'C.UTF-8' } catch { }
  try { $psi.EnvironmentVariables['LC_ALL'] = 'C.UTF-8' } catch { }
  try { $psi.EnvironmentVariables['AGENCY_EXIT_FILE'] = $exitFile } catch { }
  try {
    $cwd = (Get-Location).ProviderPath
  } catch {
    $cwd = [Environment]::CurrentDirectory
  }
  if (-not [string]::IsNullOrWhiteSpace($cwd)) { $psi.WorkingDirectory = $cwd }
  $proc = [System.Diagnostics.Process]::Start($psi)
  $proc.WaitForExit()
  $codeText = ''
  if (Test-Path -LiteralPath $exitFile) {
    $codeText = ([System.IO.File]::ReadAllText($exitFile)).Trim()
  }
  if ($codeText -match '^\d+$') {
    $code = [int]$codeText
  } elseif ($proc.ExitCode -ne 0) {
    $code = $proc.ExitCode
  }
} finally {
  Remove-Item -LiteralPath $runner, $exitFile -Force -ErrorAction SilentlyContinue
}
Stop-Agency $code
