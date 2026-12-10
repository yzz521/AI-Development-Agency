@echo off
setlocal EnableExtensions DisableDelayedExpansion

rem Windows launcher for agency. Business commands stay in agency.sh.
rem Search order matches scripts/install-cli.ps1 (Git for Windows bash.exe).
rem agency: arguments go through cmd %%* ; a literal percent sign is expanded by cmd.
rem agency: upgrade path is to invoke Git Bash from PowerShell with an argument array, skipping cmd.

if exist "%~dp0agency.sh" goto locate_ok
echo agency: scripts\agency.sh was not found next to this launcher. 1>&2
echo Run scripts\install-cli.ps1 from the Agency repository. 1>&2
exit /b 1

:locate_ok
set "AGENCY_SH=%~dp0agency.sh"
set "AGENCY_BASH_FOUND="

if defined AGENCY_BASH goto use_explicit
if /I "%AGENCY_SKIP_BASH_SEARCH%"=="1" goto missing
goto search

:use_explicit
if exist "%AGENCY_BASH%" (
  set "AGENCY_BASH_FOUND=%AGENCY_BASH%"
  goto run
)
goto missing

:search
call :probe "%ProgramFiles%\Git\bin\bash.exe"
if defined AGENCY_BASH_FOUND goto run
call :probe "%ProgramFiles%\Git\usr\bin\bash.exe"
if defined AGENCY_BASH_FOUND goto run
call :probe "%ProgramFiles(x86)%\Git\bin\bash.exe"
if defined AGENCY_BASH_FOUND goto run
call :probe "%ProgramFiles(x86)%\Git\usr\bin\bash.exe"
if defined AGENCY_BASH_FOUND goto run
call :probe "%LocalAppData%\Programs\Git\bin\bash.exe"
if defined AGENCY_BASH_FOUND goto run
call :probe "%LocalAppData%\Programs\Git\usr\bin\bash.exe"
if defined AGENCY_BASH_FOUND goto run
call :from_reg HKCU Software\GitForWindows
if defined AGENCY_BASH_FOUND goto run
call :from_reg HKLM Software\GitForWindows
if defined AGENCY_BASH_FOUND goto run
call :from_reg HKLM Software\WOW6432Node\GitForWindows
if defined AGENCY_BASH_FOUND goto run
call :from_where
if defined AGENCY_BASH_FOUND goto run
goto missing

:run
set "AGENCY_CP="
for /f "delims=" %%P in ('chcp') do set "AGENCY_CP_LINE=%%P"
for %%N in (%AGENCY_CP_LINE%) do set "AGENCY_CP=%%N"
chcp 65001 >nul 2>&1
set "LANG=C.UTF-8"
set "LC_ALL=C.UTF-8"
"%AGENCY_BASH_FOUND%" "%AGENCY_SH%" %*
set "RC=%ERRORLEVEL%"
if defined AGENCY_CP call :restore_cp
endlocal & exit /b %RC%

:probe
if not exist "%~1" exit /b 0
echo "%~1"| findstr /I /C:"\System32\bash.exe" /C:"\SysWOW64\bash.exe" /C:"\Sysnative\bash.exe" /C:"\WindowsApps\bash.exe" >nul
if not errorlevel 1 exit /b 0
set "AGENCY_BASH_FOUND=%~1"
exit /b 0

:from_reg
set "GIT_INSTALL="
for /f "tokens=1,2,*" %%A in ('reg query "%~1\%~2" /v InstallPath 2^>nul') do (
  if /I "%%A"=="InstallPath" set "GIT_INSTALL=%%C"
)
if not defined GIT_INSTALL exit /b 0
call :probe "%GIT_INSTALL%\bin\bash.exe"
if defined AGENCY_BASH_FOUND exit /b 0
call :probe "%GIT_INSTALL%\usr\bin\bash.exe"
exit /b 0

:from_where
for /f "delims=" %%B in ('where.exe bash.exe 2^>nul') do call :probe "%%B"
exit /b 0

:restore_cp
echo %AGENCY_CP%| findstr /R "^[0-9][0-9]*$" >nul
if not errorlevel 1 chcp %AGENCY_CP% >nul 2>&1
exit /b 0

:missing
where.exe powershell.exe >nul 2>&1
if errorlevel 1 goto missing_ascii
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install-cli.ps1" -ShowBashMissing
exit /b 1

:missing_ascii
echo agency: Git for Windows Bash was not found. 1>&2
echo Install Git for Windows: https://git-scm.com/download/win 1>&2
echo Keep the Git Bash component. A per-user install does not need an administrator. 1>&2
echo If Git is already installed, set the user environment variable AGENCY_BASH to bash.exe. 1>&2
echo Example: setx AGENCY_BASH "C:\Program Files\Git\bin\bash.exe" 1>&2
echo Do not use C:\Windows\System32\bash.exe. That entry is WSL, not Git Bash. 1>&2
echo Then open a new PowerShell or CMD window and run: agency version 1>&2
exit /b 1
