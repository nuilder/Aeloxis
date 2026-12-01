Aeloxis toolchain (installed by aeloxis-setup.exe)

aeloxis\aeloxisc.exe        Aeloxis core engine (written in fasm2): .axis -> fasm assembly
aeloxis\fasmg.exe           FASM2 assembler (assembly -> .bin / .exe / ELF)
aeloxis\include\            fasm2 headers (used only by the IDE / build.bat - system INCLUDE is NOT touched)
aeloxis\build.bat           build.bat file.axis [bin|exe|elf|efi|dll|x86elf|a64elf ...]
aeloxis\inc\               packages: in:py in:lua in:c in:lib in:hdd in:ssd in:gpu in:opencl in:hw  (small zip files, add your own)
aeloxiside\aeloxis_ide.exe  IDE (written in C): checks your .axis, sends it to the core, then fasmg builds the type you pick
icon\                      optional: put icon.ico here (see PUT-YOUR-ICON-HERE.txt)
examples\ docs\             samples and language notes
uninstall.exe               removes everything Aeloxis added (Settings > Apps > Aeloxis also works)
