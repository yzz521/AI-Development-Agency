#Requires -Version 5.1
# Windows launcher regression test. Run on Windows PowerShell 5.1 or PowerShell 7.
# Covers CMD, both PowerShell hosts, spaced and Chinese paths, a missing Git Bash,
# agency memory, agency init, and a launcher that still tracks a CLI update.
$ErrorActionPreference = 'Stop'
if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) {
  $PSNativeCommandUseErrorActionPreference = $false
}

if ($env:OS -ne 'Windows_NT') {
  [Console]::Error.WriteLine('win-cli-selftest.ps1 只能在 Windows 上运行。')
  exit 2
}

$script:Fails = 0
$RepoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$Installer = Join-Path $PSScriptRoot 'install-cli.ps1'
$Launcher = Join-Path $PSScriptRoot 'agency.cmd'
$Pwsh = Get-Command pwsh -ErrorAction SilentlyContinue
$PowerShell51 = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$CmdExe = Join-Path $env:SystemRoot 'System32\cmd.exe'

function Write-Ok([string]$Name) { [Console]::WriteLine("OK $Name") }

function Write-Fail([string]$Name, $Result) {
  $script:Fails++
  [Console]::Error.WriteLine("FAIL $Name")
  if ($null -eq $Result) { return }
  $out = [string]$Result.Out
  $err = [string]$Result.Err
  if ($out.Length -gt 2000) { $out = $out.Substring(0, 2000) }
  if ($err.Length -gt 2000) { $err = $err.Substring(0, 2000) }
  [Console]::Error.WriteLine("exit=$($Result.Code)")
  [Console]::Error.WriteLine("STDOUT: $out")
  [Console]::Error.WriteLine("STDERR: $err")
}

function ConvertTo-Win32Argument {
  param([string[]]$Values)
  $parts = New-Object System.Collections.Generic.List[string]
  foreach ($value in $Values) {
    if ($null -eq $value) { $value = '' }
    if ($value -notmatch '[\s"]') {
      if ($value.Length -eq 0) { $parts.Add('""') } else { $parts.Add($value) }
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

function Set-StartInfoEnvironment {
  param($StartInfo, [hashtable]$Extra)
  if (-not $Extra) { return }
  # PowerShell 7 enumerates StringDictionary and calls the method on each
  # DictionaryEntry. Invoke the .NET method directly.
  $dict = $StartInfo.EnvironmentVariables
  $stringType = [type]([string])
  $remove = [System.Collections.Specialized.StringDictionary].GetMethod('Remove', [type[]]@($stringType))
  $item = [System.Collections.Specialized.StringDictionary].GetProperty('Item', [type[]]@($stringType))
  if ($null -eq $remove -or $null -eq $item) {
    throw '无法调用 StringDictionary.Remove 或 Item。'
  }
  foreach ($key in @($Extra.Keys)) {
    $name = [string]$key
    if ($null -eq $Extra[$key]) {
      [void]$remove.Invoke($dict, @($name))
    } else {
      $item.SetValue($dict, [string]$Extra[$key], @($name))
    }
  }
}

function Invoke-Captured {
  param(
    [string]$FileName,
    [string]$Arguments,
    [hashtable]$ExtraEnv,
    [int]$TimeoutSec = 180
  )
  $utf8 = New-Object System.Text.UTF8Encoding $false
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $FileName
  $psi.Arguments = $Arguments
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.StandardOutputEncoding = $utf8
  $psi.StandardErrorEncoding = $utf8
  Set-StartInfoEnvironment -StartInfo $psi -Extra $ExtraEnv
  $proc = [System.Diagnostics.Process]::Start($psi)
  $outTask = $proc.StandardOutput.ReadToEndAsync()
  $errTask = $proc.StandardError.ReadToEndAsync()
  if (-not $proc.WaitForExit($TimeoutSec * 1000)) {
    try { $proc.Kill() } catch { }
    return @{ Code = 124; Out = ''; Err = "timeout after $TimeoutSec s" }
  }
  [void]$proc.WaitForExit()
  [void]$outTask.Wait(5000)
  [void]$errTask.Wait(5000)
  return @{ Code = $proc.ExitCode; Out = $outTask.Result; Err = $errTask.Result }
}

function Invoke-Installer {
  param([string]$HostExe, [string[]]$InstallerArgs)
  $argumentList = @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', $Installer) + @($InstallerArgs)
  return Invoke-Captured -FileName $HostExe -Arguments (ConvertTo-Win32Argument $argumentList)
}

function Invoke-CmdCommand {
  param([string]$Command, [hashtable]$ExtraEnv, [int]$TimeoutSec = 180)
  $arguments = '/d /s /c "' + $Command + '"'
  return Invoke-Captured -FileName $CmdExe -Arguments $arguments -ExtraEnv $ExtraEnv -TimeoutSec $TimeoutSec
}

function Format-PsLiteral([string]$Value) { return "'" + $Value.Replace("'", "''") + "'" }

function Invoke-PowerShellAgency {
  param([string]$HostExe, [string]$Body, [hashtable]$ExtraEnv, [int]$TimeoutSec = 180)
  $bytes = [System.Text.Encoding]::Unicode.GetBytes($Body)
  $encoded = [Convert]::ToBase64String($bytes)
  $arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encoded"
  return Invoke-Captured -FileName $HostExe -Arguments $arguments -ExtraEnv $ExtraEnv -TimeoutSec $TimeoutSec
}

function Get-UserPathState {
  $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $false)
  if (-not $key) { return @{ Found = $false; Value = ''; Expand = $true } }
  try {
    $current = $key.GetValue('Path', $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
    if ($null -eq $current) { return @{ Found = $false; Value = ''; Expand = $true } }
    $kind = $key.GetValueKind('Path')
    return @{ Found = $true; Value = [string]$current; Expand = ($kind -eq [Microsoft.Win32.RegistryValueKind]::ExpandString) }
  } finally { $key.Close() }
}

function Set-UserPathState($State) {
  $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Environment')
  try {
    if (-not $State.Found) {
      if ($null -ne $key.GetValue('Path', $null)) { $key.DeleteValue('Path', $false) }
      return
    }
    $kind = [Microsoft.Win32.RegistryValueKind]::String
    if ($State.Expand) { $kind = [Microsoft.Win32.RegistryValueKind]::ExpandString }
    $key.SetValue('Path', [string]$State.Value, $kind)
  } finally { $key.Close() }
}

function Count-UserPathDir([string]$Directory) {
  $state = Get-UserPathState
  if (-not $state.Found) { return 0 }
  $want = [System.IO.Path]::GetFullPath($Directory).TrimEnd('\')
  $count = 0
  foreach ($part in @($state.Value -split ';')) {
    if ([string]::IsNullOrWhiteSpace($part)) { continue }
    try {
      $full = [System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($part.Trim())).TrimEnd('\')
    } catch { continue }
    if ([string]::Equals($full, $want, [System.StringComparison]::OrdinalIgnoreCase)) { $count++ }
  }
  return $count
}

function Get-LoginPath {
  $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
  $user = [Environment]::GetEnvironmentVariable('Path', 'User')
  if ([string]::IsNullOrWhiteSpace($machine)) { return $user }
  if ([string]::IsNullOrWhiteSpace($user)) { return $machine }
  return $machine.TrimEnd(';') + ';' + $user
}

function Assert-Exit($Result, [int]$Expected, [string]$Name) {
  if ($Result.Code -ne $Expected) { Write-Fail "$Name (exit $($Result.Code), expected $Expected)" $Result; return $false }
  Write-Ok $Name
  return $true
}

function Assert-Text($Result, [string]$Pattern, [string]$Name) {
  $hay = [string]$Result.Out + "`n" + [string]$Result.Err
  if ($hay -notmatch $Pattern) { Write-Fail "$Name (missing /$Pattern/)" $Result; return $false }
  Write-Ok $Name
  return $true
}

[Console]::WriteLine("== Windows agency CLI self-test ==")
[Console]::WriteLine("host: $($PSVersionTable.PSVersion)")
if (-not (Test-Path -LiteralPath $PowerShell51)) { throw "找不到 Windows PowerShell 5.1：$PowerShell51" }
if (-not $Pwsh) { throw '找不到 pwsh。windows-latest 应自带 PowerShell 7。' }

$version51 = & $PowerShell51 -NoProfile -Command '$PSVersionTable.PSVersion.ToString()'
if ($version51 -notmatch '^5\.') { throw "Windows PowerShell 不是 5.x：$version51" }
Write-Ok "Windows PowerShell $version51"
Write-Ok "PowerShell $($Pwsh.Version)"

$savedPath = Get-UserPathState
$defaultBin = [System.IO.Path]::GetFullPath((Join-Path $env:LOCALAPPDATA 'Programs\AI-Development-Agency\bin'))
$defaultCmd = Join-Path $defaultBin 'agency.cmd'
$backupCmd = $null
if (Test-Path -LiteralPath $defaultCmd) {
  $backupCmd = Join-Path $env:TEMP ('agency-cmd-backup-' + [guid]::NewGuid().ToString('n'))
  Copy-Item -LiteralPath $defaultCmd -Destination $backupCmd -Force
}
# Git Bash maps the user Temp directory to /tmp, where ln fails on this path.
$tempRoot = Join-Path $env:SystemDrive 'agency win test'
$copyRoot = Join-Path $tempRoot '规范 仓库'
$spaceBin = Join-Path $tempRoot 'bin dir'
$project = Join-Path $tempRoot '演示 项目'

try {
  $missing = Invoke-Installer -HostExe $PowerShell51 -InstallerArgs @('-BashPath', 'C:\agency-missing\bash.exe')
  Assert-Exit $missing 1 'PowerShell 5.1 reports missing Git Bash' | Out-Null
  Assert-Text $missing 'git-scm.com/download/win' 'missing Git Bash message has the install URL' | Out-Null
  Assert-Text $missing 'AGENCY_BASH' 'missing Git Bash message explains AGENCY_BASH' | Out-Null
  Assert-Text $missing 'System32\\bash.exe' 'missing Git Bash message rejects WSL bash' | Out-Null
  $afterMissing = Get-UserPathState
  if ($afterMissing.Found -ne $savedPath.Found -or $afterMissing.Value -ne $savedPath.Value) {
    Write-Fail 'missing Git Bash must not change the user PATH' $null
  } else {
    Write-Ok 'missing Git Bash does not change the user PATH'
  }

  $skipEnv = @{ AGENCY_SKIP_BASH_SEARCH = '1'; AGENCY_BASH = $null }
  $missingCmd = Invoke-CmdCommand -Command ('"' + $Launcher + '" version') -ExtraEnv $skipEnv
  Assert-Exit $missingCmd 1 'agency.cmd exits 1 when Git Bash cannot be found' | Out-Null
  Assert-Text $missingCmd 'git-scm.com/download/win' 'agency.cmd prints the Git Bash install instructions' | Out-Null

  $first = Invoke-Installer -HostExe $PowerShell51 -InstallerArgs @()
  Assert-Exit $first 0 'install-cli.ps1 on Windows PowerShell 5.1' | Out-Null
  if (-not (Test-Path -LiteralPath $defaultCmd)) { Write-Fail "default launcher missing: $defaultCmd" $null } else { Write-Ok 'default launcher path' }
  $cmdBytes = [System.IO.File]::ReadAllBytes($defaultCmd)
  if ($cmdBytes.Length -ge 2 -and $cmdBytes[0] -eq 0xFF -and $cmdBytes[1] -eq 0xFE) { Write-Fail 'installed agency.cmd is UTF-16 and cmd.exe will not run it' $null } else { Write-Ok 'installed agency.cmd is not UTF-16' }
  $launchPs1 = Join-Path $defaultBin 'agency-launch.ps1'
  $utf8 = New-Object System.Text.UTF8Encoding $true
  $stub = [System.IO.File]::ReadAllText($launchPs1, $utf8)
  if ($stub -notlike ('*' + $RepoRoot + '*')) { Write-Fail 'stub does not point at this repository' $null } else { Write-Ok 'stub points at the repository' }
  if (Test-Path -LiteralPath (Join-Path $defaultBin 'agency.sh')) { Write-Fail 'installer copied agency.sh' $null } else { Write-Ok 'installer does not copy agency.sh' }
  if ((Count-UserPathDir $defaultBin) -ne 1) { Write-Fail "user PATH count for default bin is $(Count-UserPathDir $defaultBin)" $null } else { Write-Ok 'user PATH contains the default bin once' }

  $loginPath = Get-LoginPath
  $pathEnv = @{ Path = $loginPath }
  $cmdVersion = Invoke-CmdCommand -Command 'agency version' -ExtraEnv $pathEnv
  Assert-Exit $cmdVersion 0 'CMD agency version' | Out-Null
  Assert-Text $cmdVersion 'AI Development Agency' 'CMD version text' | Out-Null
  $cmdHelp = Invoke-CmdCommand -Command 'agency help' -ExtraEnv $pathEnv
  Assert-Exit $cmdHelp 0 'CMD agency help' | Out-Null
  Assert-Text $cmdHelp 'agency memory' 'CMD help lists memory' | Out-Null
  Assert-Text $cmdHelp 'agency init' 'CMD help lists init' | Out-Null
  Assert-Text $cmdHelp 'agency validate' 'CMD help lists validate' | Out-Null
  $cmdMemory = Invoke-CmdCommand -Command 'agency memory' -ExtraEnv $pathEnv
  Assert-Exit $cmdMemory 0 'CMD agency memory' | Out-Null
  Assert-Text $cmdMemory 'Agency Project Memory' 'CMD memory usage' | Out-Null
  $cmdBad = Invoke-CmdCommand -Command 'agency not-a-command' -ExtraEnv $pathEnv
  Assert-Exit $cmdBad 1 'CMD unknown command exits 1' | Out-Null

  $psBody = "& agency version`r`nexit `$LASTEXITCODE"
  $psVersion = Invoke-PowerShellAgency -HostExe $PowerShell51 -Body $psBody -ExtraEnv $pathEnv
  Assert-Exit $psVersion 0 'Windows PowerShell 5.1 agency version' | Out-Null
  Assert-Text $psVersion 'AI Development Agency' 'Windows PowerShell version text' | Out-Null
  $pwshVersion = Invoke-PowerShellAgency -HostExe $Pwsh.Source -Body $psBody -ExtraEnv $pathEnv
  Assert-Exit $pwshVersion 0 'PowerShell 7 agency version' | Out-Null
  $psBadBody = "& agency not-a-command`r`nexit `$LASTEXITCODE"
  $psBad = Invoke-PowerShellAgency -HostExe $PowerShell51 -Body $psBadBody -ExtraEnv $pathEnv
  Assert-Exit $psBad 1 'Windows PowerShell unknown command exits 1' | Out-Null
  $pwshBad = Invoke-PowerShellAgency -HostExe $Pwsh.Source -Body $psBadBody -ExtraEnv $pathEnv
  Assert-Exit $pwshBad 1 'PowerShell 7 unknown command exits 1' | Out-Null

  $second = Invoke-Installer -HostExe $Pwsh.Source -InstallerArgs @()
  Assert-Exit $second 0 'reinstall on PowerShell 7' | Out-Null
  Assert-Text $second '未重复添加' 'reinstall says the PATH entry was not duplicated' | Out-Null
  if ((Count-UserPathDir $defaultBin) -ne 1) { Write-Fail 'user PATH duplicated the default bin' $null } else { Write-Ok 'reinstall keeps a single user PATH entry' }
  $afterUpdate = Invoke-CmdCommand -Command 'agency version' -ExtraEnv @{ Path = (Get-LoginPath) }
  Assert-Exit $afterUpdate 0 'agency version after reinstall' | Out-Null

  if (Test-Path -LiteralPath $tempRoot) { Remove-Item -LiteralPath $tempRoot -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $copyRoot | Out-Null
  & robocopy $RepoRoot $copyRoot /E /NFL /NDL /NJH /NJS /XD .git | Out-Null
  if ($LASTEXITCODE -ge 8) { throw "robocopy failed: $LASTEXITCODE" }

  $spaceInstall = Invoke-Installer -HostExe $Pwsh.Source -InstallerArgs @('-AgencyRoot', $copyRoot, '-BinDir', $spaceBin)
  Assert-Exit $spaceInstall 0 'install from a path that contains spaces and Chinese' | Out-Null
  $spaceCmd = Join-Path $spaceBin 'agency.cmd'
  $spaceStub = [System.IO.File]::ReadAllText((Join-Path $spaceBin 'agency-launch.ps1'), (New-Object System.Text.UTF8Encoding $true))
  $stubRoot = $null
  if ($spaceStub -match "AGENCY_ROOT = '([^']*)'") { $stubRoot = $Matches[1] }
  $stubFull = ''
  $copyFull = ''
  if ($stubRoot) { $stubFull = (Get-Item -LiteralPath $stubRoot).FullName.TrimEnd('\') }
  if (Test-Path -LiteralPath $copyRoot) { $copyFull = (Get-Item -LiteralPath $copyRoot).FullName.TrimEnd('\') }
  if ($stubFull -and [string]::Equals($stubFull, $copyFull, [System.StringComparison]::OrdinalIgnoreCase)) {
    Write-Ok 'spaced stub keeps the repository path'
  } else {
    Write-Fail "spaced stub root [$stubFull] != [$copyFull]" $null
  }
  if ((Count-UserPathDir $spaceBin) -ne 1) { Write-Fail 'spaced bin PATH count is not 1' $null } else { Write-Ok 'spaced bin was added to the user PATH once' }

  $before = Invoke-CmdCommand -Command ('"' + $spaceCmd + '" version')
  Assert-Exit $before 0 'spaced launcher agency version' | Out-Null
  if ($before.Out -match 'v9\.9\.9') { Write-Fail 'version already contains the test marker' $before } else { Write-Ok 'version does not yet contain the update marker' }

  $agentsFile = Join-Path $copyRoot 'AGENTS.md'
  $utf8 = New-Object System.Text.UTF8Encoding $false
  $agentsText = [System.IO.File]::ReadAllText($agentsFile, $utf8)
  $agentsPattern = New-Object System.Text.RegularExpressions.Regex '(?m)^(# .*?)v[0-9]+\.[0-9]+\.[0-9]+'
  $agentsNew = $agentsPattern.Replace($agentsText, '${1}v9.9.9', 1)
  [System.IO.File]::WriteAllText($agentsFile, $agentsNew, $utf8)
  $afterEdit = Invoke-CmdCommand -Command ('"' + $spaceCmd + '" version')
  Assert-Exit $afterEdit 0 'agency version after the repository CLI text changes' | Out-Null
  Assert-Text $afterEdit 'v9\.9\.9' 'installed launcher picks up the repository update without reinstall' | Out-Null

  New-Item -ItemType Directory -Force -Path $project | Out-Null
  $init = Invoke-CmdCommand -Command ('"' + $spaceCmd + '" init "' + $project + '"') -TimeoutSec 180
  Assert-Exit $init 0 'CMD agency init on a spaced Chinese project path' | Out-Null
  foreach ($relative in @('AGENTS.md', '.ai\agency', '.ai\memory\WORKSPACE_MEMORY.md')) {
    $full = Join-Path $project $relative
    if (-not (Test-Path -LiteralPath $full)) { Write-Fail "init did not create $relative" $init } else { Write-Ok "init created $relative" }
  }

  $saveBody = "& $(Format-PsLiteral $spaceCmd) memory save --type fact --title 'win cli space' --content 'launcher-ok 路径正常' --dir $(Format-PsLiteral $project)`r`nexit `$LASTEXITCODE"
  $save = Invoke-PowerShellAgency -HostExe $PowerShell51 -Body $saveBody
  Assert-Exit $save 0 'Windows PowerShell agency memory save' | Out-Null
  $records = @(Get-ChildItem -LiteralPath (Join-Path $project '.ai\memory\records') -Recurse -Filter *.md -ErrorAction SilentlyContinue)
  if ($records.Count -lt 1) {
    Write-Fail 'memory save did not write a record' $save
  } else {
    $recordText = [System.IO.File]::ReadAllText($records[0].FullName, $utf8)
    if ($recordText -notmatch 'launcher-ok') { Write-Fail 'memory record lost launcher-ok' $save } else { Write-Ok 'memory record contains launcher-ok' }
    if ($recordText -notmatch '路径正常') { Write-Fail 'memory record lost Chinese content' $save } else { Write-Ok 'memory record contains Chinese content' }
  }

  $statusBody = "& $(Format-PsLiteral $spaceCmd) memory status $(Format-PsLiteral $project)`r`nexit `$LASTEXITCODE"
  $status = Invoke-PowerShellAgency -HostExe $Pwsh.Source -Body $statusBody
  Assert-Exit $status 0 'PowerShell 7 agency memory status' | Out-Null
  Assert-Text $status 'records: [1-9]' 'memory status sees the saved record' | Out-Null

  $search = Invoke-CmdCommand -Command ('"' + $spaceCmd + '" memory search launcher-ok "' + $project + '"')
  Assert-Exit $search 0 'CMD agency memory search' | Out-Null
  Assert-Text $search 'launcher-ok' 'CMD memory search finds the record' | Out-Null

  $direct = Invoke-CmdCommand -Command ('"' + (Join-Path $copyRoot 'scripts\agency.cmd') + '" help')
  Assert-Exit $direct 0 'repository agency.cmd help from a spaced Chinese path' | Out-Null
} finally {
  Set-UserPathState $savedPath
  if ($backupCmd) {
    $destDir = Split-Path -Parent $defaultCmd
    if (-not (Test-Path -LiteralPath $destDir)) { New-Item -ItemType Directory -Force -Path $destDir | Out-Null }
    Copy-Item -LiteralPath $backupCmd -Destination $defaultCmd -Force
    Remove-Item -LiteralPath $backupCmd -Force
  } elseif (Test-Path -LiteralPath $defaultCmd) {
    Remove-Item -LiteralPath $defaultCmd -Force
  }
  if (Test-Path -LiteralPath $tempRoot) { Remove-Item -LiteralPath $tempRoot -Recurse -Force }
}

if ($script:Fails -ne 0) {
  [Console]::Error.WriteLine("FAILS=$($script:Fails)")
  exit 1
}
[Console]::WriteLine('PASS')
exit 0
