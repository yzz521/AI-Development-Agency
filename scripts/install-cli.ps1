#Requires -Version 5.1
<#
.SYNOPSIS
  Install the agency command for the current Windows user.

.DESCRIPTION
  Writes agency.cmd into a user-writable directory and appends that directory
  to the user PATH. Does not modify the system PATH and does not need an
  administrator. The launcher calls scripts/agency.sh through Git Bash.
  PowerShell 5.1 and PowerShell 7 both support this script.

.PARAMETER AgencyRoot
  Repository root. Defaults to the parent of this script.

.PARAMETER BinDir
  Directory that will receive agency.cmd. Defaults to
  %LOCALAPPDATA%\Programs\AI-Development-Agency\bin.

.PARAMETER BashPath
  Use this bash.exe and do not search. If the file is missing, installation stops.

.PARAMETER ShowBashMissing
  Print the Git Bash install instructions and exit 1. Used by agency.cmd.
#>
[CmdletBinding()]
param(
  [string]$AgencyRoot,
  [string]$BinDir,
  [string]$BashPath,
  [switch]$ShowBashMissing
)

$ErrorActionPreference = 'Stop'
if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) {
  $PSNativeCommandUseErrorActionPreference = $false
}

function Enable-Utf8Output {
  try {
    $utf8 = New-Object System.Text.UTF8Encoding $false
    [Console]::OutputEncoding = $utf8
    [Console]::InputEncoding = $utf8
  } catch { }
  $chcp = Join-Path $env:SystemRoot 'System32\chcp.com'
  $cmd = Join-Path $env:SystemRoot 'System32\cmd.exe'
  if ((Test-Path -LiteralPath $chcp) -and (Test-Path -LiteralPath $cmd)) {
    & $cmd /d /c 'chcp 65001 >nul'
  }
}

Enable-Utf8Output

function Write-AgencyBashMissing {
  $message = @'
未找到 Git for Windows 的 Bash，agency 无法启动。

agency 的命令实现在 scripts/agency.sh。Windows 上由 Git Bash 执行这个脚本，PowerShell 和 CMD 不能直接运行它。

请安装 Git for Windows（包含 Git Bash）：
  https://git-scm.com/download/win

安装时保留 “Git Bash”。选择 “仅当前用户” 时不需要管理员。

如果 Git 已安装但不在默认目录，把 bash.exe 的完整路径写入当前用户的环境变量 AGENCY_BASH。PowerShell 示例：

  [Environment]::SetEnvironmentVariable('AGENCY_BASH', 'C:\Program Files\Git\bin\bash.exe', 'User')

常见路径：
  C:\Program Files\Git\bin\bash.exe
  %LOCALAPPDATA%\Programs\Git\bin\bash.exe

不要使用 C:\Windows\System32\bash.exe。那是 WSL 的入口，不能按 Windows 路径稳定运行本仓库脚本。

设置完成后请关闭并重新打开 PowerShell 或 CMD，再执行：
  agency version
'@
  [Console]::Error.WriteLine($message.TrimEnd())
}

if ($ShowBashMissing) {
  Write-AgencyBashMissing
  exit 1
}

function Test-IgnoredBash {
  param([string]$Path)
  return $Path -match '\\(System32|SysWOW64|Sysnative|WindowsApps)\\bash\.exe$'
}

function Get-GitBashCandidates {
  # Keep this order aligned with scripts/agency.cmd.
  $list = New-Object System.Collections.Generic.List[string]
  $roots = New-Object System.Collections.Generic.List[string]
  if ($env:ProgramFiles) { $roots.Add($env:ProgramFiles) }
  if (${env:ProgramFiles(x86)}) { $roots.Add(${env:ProgramFiles(x86)}) }
  if ($env:LOCALAPPDATA) { $roots.Add((Join-Path $env:LOCALAPPDATA 'Programs')) }
  foreach ($root in $roots) {
    $git = Join-Path $root 'Git'
    $list.Add((Join-Path $git 'bin\bash.exe'))
    $list.Add((Join-Path $git 'usr\bin\bash.exe'))
  }
  foreach ($key in @(
      'HKCU:\Software\GitForWindows',
      'HKLM:\Software\GitForWindows',
      'HKLM:\Software\WOW6432Node\GitForWindows'
    )) {
    try {
      $item = Get-ItemProperty -Path $key -Name InstallPath -ErrorAction Stop
    } catch {
      continue
    }
    $install = [string]$item.InstallPath
    if ([string]::IsNullOrWhiteSpace($install)) { continue }
    $install = $install.Trim().TrimEnd('\')
    $list.Add((Join-Path $install 'bin\bash.exe'))
    $list.Add((Join-Path $install 'usr\bin\bash.exe'))
  }
  $whereExe = Join-Path $env:SystemRoot 'System32\where.exe'
  if (Test-Path -LiteralPath $whereExe -PathType Leaf) {
    $found = & $whereExe bash.exe 2>$null
    if ($LASTEXITCODE -eq 0) {
      foreach ($line in @($found)) {
        if (-not [string]::IsNullOrWhiteSpace($line)) { $list.Add($line.Trim()) }
      }
    }
  }
  return $list
}

function Find-GitBash {
  param(
    [string]$Explicit,
    [switch]$ExplicitOnly
  )
  if ($ExplicitOnly) {
    if (-not [string]::IsNullOrWhiteSpace($Explicit) -and (Test-Path -LiteralPath $Explicit -PathType Leaf)) {
      return [System.IO.Path]::GetFullPath($Explicit)
    }
    return $null
  }
  if (-not [string]::IsNullOrWhiteSpace($env:AGENCY_BASH)) {
    if (Test-Path -LiteralPath $env:AGENCY_BASH -PathType Leaf) {
      return [System.IO.Path]::GetFullPath($env:AGENCY_BASH)
    }
    return $null
  }
  if ($env:AGENCY_SKIP_BASH_SEARCH -eq '1') { return $null }
  foreach ($candidate in (Get-GitBashCandidates)) {
    if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
    if (Test-IgnoredBash -Path $candidate) { continue }
    if (Test-Path -LiteralPath $candidate -PathType Leaf) {
      return [System.IO.Path]::GetFullPath($candidate)
    }
  }
  return $null
}

function Test-SameDirectory {
  param([string]$Left, [string]$Right)
  if ([string]::IsNullOrWhiteSpace($Left) -or [string]::IsNullOrWhiteSpace($Right)) { return $false }
  try {
    $a = [System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Left.Trim())).TrimEnd('\')
    $b = [System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Right.Trim())).TrimEnd('\')
  } catch {
    return $false
  }
  return [string]::Equals($a, $b, [System.StringComparison]::OrdinalIgnoreCase)
}

function Get-UserPathState {
  $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $false)
  if (-not $key) { return @{ Found = $false; Value = ''; Expand = $true } }
  try {
    $current = $key.GetValue('Path', $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
    if ($null -eq $current) { return @{ Found = $false; Value = ''; Expand = $true } }
    $kind = $key.GetValueKind('Path')
    $expand = ($kind -eq [Microsoft.Win32.RegistryValueKind]::ExpandString)
    return @{ Found = $true; Value = [string]$current; Expand = $expand }
  } finally {
    $key.Close()
  }
}

function Set-UserPathState {
  param($State)
  $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Environment')
  try {
    if (-not $State.Found) {
      $existing = $key.GetValue('Path', $null)
      if ($null -ne $existing) { $key.DeleteValue('Path', $false) }
      return
    }
    $kind = [Microsoft.Win32.RegistryValueKind]::String
    if ($State.Expand) { $kind = [Microsoft.Win32.RegistryValueKind]::ExpandString }
    $key.SetValue('Path', [string]$State.Value, $kind)
  } finally {
    $key.Close()
  }
}

function Publish-EnvironmentChange {
  try {
    if (-not ('AgencyEnvBroadcast' -as [type])) {
      Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class AgencyEnvBroadcast {
  [DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]
  public static extern IntPtr SendMessageTimeout(IntPtr hWnd, int Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
}
'@
    }
    $result = [UIntPtr]::Zero
    [void][AgencyEnvBroadcast]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'Environment', 0x0002, 2000, [ref]$result)
  } catch {
    [Console]::Error.WriteLine('PATH 已写入注册表。通知其它窗口刷新环境变量没有成功，请重新打开终端。')
  }
}

function Add-UserPathDirectory {
  param([string]$Directory)
  $state = Get-UserPathState
  $parts = @()
  if ($state.Found) { $parts = @($state.Value -split ';') }
  foreach ($part in $parts) {
    if (Test-SameDirectory -Left $part -Right $Directory) { return 'present' }
  }
  $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
  if ($machine) {
    foreach ($part in @($machine -split ';')) {
      if (Test-SameDirectory -Left $part -Right $Directory) { return 'machine' }
    }
  }
  $updated = ''
  if ($state.Found) { $updated = $state.Value.TrimEnd(';') }
  if ([string]::IsNullOrWhiteSpace($updated)) {
    $updated = $Directory
  } else {
    $updated = $updated + ';' + $Directory
  }
  $expand = $true
  if ($state.Found) { $expand = [bool]$state.Expand }
  Set-UserPathState @{ Found = $true; Value = $updated; Expand = $expand }
  Publish-EnvironmentChange
  return 'added'
}

function Update-ProcessPath {
  param([string]$Directory)
  $segments = @()
  if ($env:Path) { $segments = @($env:Path -split ';') }
  foreach ($segment in $segments) {
    if (Test-SameDirectory -Left $segment -Right $Directory) { return }
  }
  if ([string]::IsNullOrWhiteSpace($env:Path)) {
    $env:Path = $Directory
  } else {
    $env:Path = $Directory + ';' + $env:Path
  }
}

function Write-AgencyStub {
  param([string]$Path, [string]$RepoRoot)
  $root = $RepoRoot.TrimEnd('\')
  if ($root.IndexOf("`n") -ge 0 -or $root.IndexOf("`r") -ge 0) {
    throw "仓库路径包含换行，无法写入启动器：$root"
  }
  # cmd.exe on current Windows does not execute a UTF-16 .cmd. Keep agency.cmd
  # ASCII and store the repository path in a UTF-8 PowerShell stub.
  # exit (not exit /b) when cmd.exe was started with /c, so PowerShell sees the code.
  # An interactive CMD session uses exit /b and stays open.
  $cmdText = "@echo off`r`n`"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe`" -NoProfile -ExecutionPolicy Bypass -File `"%~dp0agency-launch.ps1`" %*`r`nset `"RC=%ERRORLEVEL%`"`r`necho %CMDCMDLINE%| findstr /I /C:`"/c`" >nul`r`nif not errorlevel 1 exit %RC%`r`nexit /b %RC%`r`n"
  $ascii = New-Object System.Text.ASCIIEncoding
  [System.IO.File]::WriteAllText($Path, $cmdText, $ascii)

  $literal = $root.Replace("'", "''")
  $ps = @"
#Requires -Version 5.1
`$env:AGENCY_ROOT = '$literal'
& (Join-Path `$env:AGENCY_ROOT 'scripts\invoke-agency.ps1') @args
"@
  $ps = ($ps -replace "`r`n", "`n" -replace "`n", "`r`n")
  if (-not $ps.EndsWith("`r`n")) { $ps += "`r`n" }
  $utf8 = New-Object System.Text.UTF8Encoding $true
  $psPath = Join-Path (Split-Path -Parent $Path) 'agency-launch.ps1'
  [System.IO.File]::WriteAllText($psPath, $ps, $utf8)
}

function Invoke-AgencySmoke {
  param([string]$CmdPath)
  $command = '"' + $CmdPath + '" version'
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'
  $psi.Arguments = '/d /s /c "' + $command + '"'
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $utf8 = New-Object System.Text.UTF8Encoding $false
  $psi.StandardOutputEncoding = $utf8
  $psi.StandardErrorEncoding = $utf8
  $proc = [System.Diagnostics.Process]::Start($psi)
  $outTask = $proc.StandardOutput.ReadToEndAsync()
  $errTask = $proc.StandardError.ReadToEndAsync()
  if (-not $proc.WaitForExit(60000)) {
    try { $proc.Kill() } catch { }
    throw 'agency version 超过 60 秒没有结束。'
  }
  [void]$proc.WaitForExit()
  [void]$outTask.Wait(5000)
  [void]$errTask.Wait(5000)
  return @{ Code = $proc.ExitCode; Out = $outTask.Result; Err = $errTask.Result }
}

if ([string]::IsNullOrWhiteSpace($AgencyRoot)) {
  $AgencyRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
} else {
  $AgencyRoot = [System.IO.Path]::GetFullPath($AgencyRoot)
}
$AgencyRoot = $AgencyRoot.TrimEnd('\')

$agencySh = Join-Path $AgencyRoot 'scripts\agency.sh'
$agencyCmd = Join-Path $AgencyRoot 'scripts\agency.cmd'
$invoke = Join-Path $AgencyRoot 'scripts\invoke-agency.ps1'
foreach ($required in @($agencySh, $agencyCmd, $invoke, $PSCommandPath)) {
  if (-not (Test-Path -LiteralPath $required -PathType Leaf)) {
    throw "找不到 $required 。请在 AI-Development-Agency 仓库里运行 scripts\install-cli.ps1。"
  }
}

$explicitOnly = -not [string]::IsNullOrWhiteSpace($BashPath)
$bash = Find-GitBash -Explicit $BashPath -ExplicitOnly:$explicitOnly
if (-not $bash) {
  Write-AgencyBashMissing
  exit 1
}

if ([string]::IsNullOrWhiteSpace($BinDir)) {
  $BinDir = Join-Path $env:LOCALAPPDATA 'Programs\AI-Development-Agency\bin'
}
$BinDir = [System.IO.Path]::GetFullPath($BinDir).TrimEnd('\')
New-Item -ItemType Directory -Force -Path $BinDir | Out-Null

$installedCmd = Join-Path $BinDir 'agency.cmd'
Write-AgencyStub -Path $installedCmd -RepoRoot $AgencyRoot

$pathResult = Add-UserPathDirectory -Directory $BinDir
Update-ProcessPath -Directory $BinDir

$smoke = Invoke-AgencySmoke -CmdPath $installedCmd
if ($smoke.Code -ne 0 -or $smoke.Out -notmatch 'AI Development Agency') {
  [Console]::Error.WriteLine($smoke.Out)
  [Console]::Error.WriteLine($smoke.Err)
  throw "启动器已写入，但 agency version 没有成功（退出码 $($smoke.Code)）。"
}

[Console]::WriteLine('已安装 agency。')
[Console]::WriteLine("  启动器：$installedCmd")
[Console]::WriteLine("  仓库：$AgencyRoot")
[Console]::WriteLine("  Bash：$bash")
switch ($pathResult) {
  'added' { [Console]::WriteLine('  已把该目录加入当前用户 PATH。未修改系统 PATH，不需要管理员。') }
  'present' { [Console]::WriteLine('  当前用户 PATH 已包含该目录，未重复添加。') }
  'machine' { [Console]::WriteLine('  系统 PATH 已包含该目录，未再写入用户 PATH。') }
  default { [Console]::WriteLine("  PATH 状态：$pathResult") }
}
[Console]::WriteLine('请关闭并重新打开 PowerShell 或 CMD，然后执行：')
[Console]::WriteLine('  agency version')
[Console]::WriteLine('  agency help')
[Console]::WriteLine('仓库里的 scripts\agency.sh 更新后会立即生效。启动器格式变化或仓库换了位置时，再运行一次本脚本。')
exit 0
