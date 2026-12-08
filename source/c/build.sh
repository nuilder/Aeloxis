#!/bin/sh
# build: clang (--target=x86_64-pc-windows-msvc) + lld-link. ผลลัพธ์อยู่ใน out/
set -e
cd "$(dirname "$0")"; ./mkimplibs.sh; mkdir -p out
CF="--target=x86_64-pc-windows-msvc -O2 -ffreestanding -fno-builtin -fno-stack-protector -mno-stack-arg-probe -fno-unwind-tables -fno-asynchronous-unwind-tables -Wall -Wextra -Wno-unused-function -Wno-unused-parameter -c"
llvm-rc /FO out/app.res res/app.rc
clang $CF crt.c -o out/crt.obj
clang $CF setup.c -o out/setup.obj
LK="/nodefaultlib /subsystem:windows /manifest:embed /manifestuac:level='requireAdministrator' /libpath:lib /opt:ref /opt:icf"
lld-link $LK "/manifestdependency:type='win32' name='Microsoft.Windows.Common-Controls' version='6.0.0.0' processorArchitecture='*' publicKeyToken='6595b64144ccf1df' language='*'" /entry:setup_main out/setup.obj out/crt.obj out/app.res kernel32.lib user32.lib gdi32.lib advapi32.lib shell32.lib ole32.lib /out:out/aeloxis-setup.exe
if [ -f ide.c ]; then
  clang $CF ide.c -o out/ide.obj
  lld-link /nodefaultlib /subsystem:windows /manifest:embed "/manifestuac:level='asInvoker'" \
    "/manifestdependency:type='win32' name='Microsoft.Windows.Common-Controls' version='6.0.0.0' processorArchitecture='*' publicKeyToken='6595b64144ccf1df' language='*'" \
    /libpath:lib /opt:ref /opt:icf /stack:4194304 /entry:ide_main out/ide.obj out/crt.obj out/app.res kernel32.lib user32.lib gdi32.lib comdlg32.lib /out:out/aeloxis_ide.exe
fi
if [ -f axlide.c ]; then
  llvm-rc /FO out/axlide.res res/axlide.rc
  clang $CF axlide.c -o out/axlide.obj
  lld-link /nodefaultlib /subsystem:windows /manifest:embed "/manifestuac:level='asInvoker'" \
    "/manifestdependency:type='win32' name='Microsoft.Windows.Common-Controls' version='6.0.0.0' processorArchitecture='*' publicKeyToken='6595b64144ccf1df' language='*'" \
    /libpath:lib /opt:ref /opt:icf /stack:4194304 /entry:axlide_main out/axlide.obj out/crt.obj out/axlide.res kernel32.lib user32.lib gdi32.lib comdlg32.lib /out:out/axlib_ide.exe
fi
ls -l out/*.exe
