@echo off
setlocal

set "VERSION=0.4.54"
set "CONFIG=C:\Users\Aran Thananjayan\Desktop\windows-main\config\discord"
set "BUILD=C:\Users\Aran Thananjayan\AppData\Local\rustcord-build"
set "APP=C:\Users\Aran Thananjayan\AppData\Local\Programs\Discord"

set "PATH=%USERPROFILE%\.cargo\bin;%BUILD%\py\Scripts;%LOCALAPPDATA%\bin\NASM;%PATH%"
set "NASM=%LOCALAPPDATA%\bin\NASM\nasm.exe"
set "ASM_NASM=%NASM%"
set "LIBCLANG_PATH=%BUILD%\py\Lib\site-packages\clang\native"
set "CARGO_PROFILE_RELEASE_LTO=false"
set "CARGO_PROFILE_RELEASE_INCREMENTAL=true"

if not exist "%BUILD%" mkdir "%BUILD%"
if not exist "%BUILD%\py\Scripts\cmake.exe" (
    python -m venv "%BUILD%\py" || goto failed
    "%BUILD%\py\Scripts\python.exe" -m pip install cmake libclang || goto failed
)
if not exist "%BUILD%\src\.git" (
    git -c core.autocrlf=false clone --depth 1 --branch v%VERSION% https://github.com/VRonGitHub/RustCord "%BUILD%\src" || goto failed
    git -C "%BUILD%\src" config core.autocrlf false
)

cd /d "%BUILD%\src" || goto failed
git fetch --depth 1 origin tag v%VERSION% || goto failed
git checkout --force v%VERSION% || goto failed
git apply "%CONFIG%\minimal.patch" || goto failed
cargo build --release --locked -p rustcord || goto failed

if not exist "%APP%" mkdir "%APP%"
if exist "%APP%\rustcord.exe" move /y "%APP%\rustcord.exe" "%APP%\rustcord.old" >nul
copy /y "target\release\rustcord.exe" "%APP%\rustcord.exe" || goto failed
powershell -NoProfile -Command "$s = (New-Object -ComObject WScript.Shell).CreateShortcut([Environment]::GetFolderPath('Programs') + '\Discord.lnk'); $s.TargetPath = '%APP%\rustcord.exe'; $s.Save()"
call "%~dp0discord.bat"
ie4uinit.exe -show
start "" "%APP%\rustcord.exe" --replace
echo done
pause
exit /b 0

:failed
echo build failed
pause
exit /b 1
