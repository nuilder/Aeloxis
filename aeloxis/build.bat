@echo off
setlocal
if "%~1"=="" (
  echo usage: build.bat file.axis [bin^|exe^|elf^|efi^|sys^|rom^|img^|boot^|dll^|obj^|so ^|x86exe^|x86elf^|x86bin^|a64elf^|a64bin]
  echo   bin = raw machine code ^(any OS^)   exe = Windows PE64   elf = Linux ELF64   efi / sys / rom / img = OS-free images
  echo   dll = Windows library   obj = COFF object   so = Linux object ^(.o, link it with: ld -shared -o name.so name.o^)
  echo   boot = BIOS disk image ^(your own OS: boot sector, long mode, VGA^)
  echo   x86exe / x86elf / x86bin = 32-bit x86      a64elf / a64bin = ARM64
  exit /b 1
)
set "N=0"
set "A=0"
set "EXT=bin"
set "K=%~2"
if /i "%K%"=="exe" (set "N=1" & set "EXT=exe")
if /i "%K%"=="elf" (set "N=2" & set "EXT=elf")
if /i "%K%"=="efi" (set "N=3" & set "EXT=efi")
if /i "%K%"=="dll" (set "N=4" & set "EXT=dll")
if /i "%K%"=="so"  (set "N=5" & set "EXT=o")
if /i "%K%"=="obj" (set "N=6" & set "EXT=obj")
if /i "%K%"=="sys" (set "N=7" & set "EXT=sys")
if /i "%K%"=="rom" (set "N=8" & set "EXT=rom")
if /i "%K%"=="img" (set "N=9" & set "EXT=img")
if /i "%K%"=="boot" (set "N=10" & set "EXT=boot")
if /i "%K%"=="x86exe" (set "N=1" & set "A=1" & set "EXT=x86.exe")
if /i "%K%"=="x86elf" (set "N=2" & set "A=1" & set "EXT=x86.elf")
if /i "%K%"=="x86bin" (set "N=0" & set "A=1" & set "EXT=x86.bin")
if /i "%K%"=="a64elf" (set "N=2" & set "A=2" & set "EXT=a64.elf")
if /i "%K%"=="a64bin" (set "N=0" & set "A=2" & set "EXT=a64.bin")
set "INCLUDE=%~dp0include"
set "OPT=-S"
if "%A%"=="0" set "OPT=-X"
"%~dp0aeloxisc.exe" %OPT% "%~1" > "%~dpn1.asm"
if errorlevel 1 exit /b 1
"%~dp0fasmg.exe" -i "TARGET=%N%" -i "ARCH=%A%" "%~dpn1.asm" "%~dpn1.%EXT%"
if errorlevel 1 exit /b 1
echo Built: %~dpn1.%EXT%
