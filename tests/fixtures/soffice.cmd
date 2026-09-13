@echo off
setlocal EnableExtensions

set "CONVERT_TO="
set "OUTDIR="
set "INPUT="

:parse
if "%~1"=="" goto run
if /I "%~1"=="--headless" (
  shift
  goto parse
)
if /I "%~1"=="--convert-to" (
  set "CONVERT_TO=%~2"
  shift
  shift
  goto parse
)
if /I "%~1"=="--outdir" (
  set "OUTDIR=%~2"
  shift
  shift
  goto parse
)
if "%~1"=="--" (
  shift
  goto parse
)
set "INPUT=%~1"
shift
goto parse

:run
if not defined CONVERT_TO goto usage
if not defined OUTDIR goto usage
if not defined INPUT goto usage

for /f "tokens=1 delims=:" %%E in ("%CONVERT_TO%") do set "EXT=%%E"
for %%I in ("%INPUT%") do set "NAME=%%~nI"
if not exist "%OUTDIR%" mkdir "%OUTDIR%"
> "%OUTDIR%\%NAME%.%EXT%" echo tiny-converted
exit /b 0

:usage
echo stub soffice: expected --convert-to EXT --outdir DIR INPUT 1>&2
exit /b 2
