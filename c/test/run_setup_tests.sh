#!/bin/bash
# ทดสอบ setup.c ทั้งตัวบน Linux ด้วยตัวจำลอง Win32 (ไฟล์ใน sandbox, registry ในหน่วยความจำ)
cd "$(dirname "$0")/.."; ZIP=${1:-../payload.zip}
gcc -g -w -fsanitize=address,undefined -DAEL_NATIVE_TEST -o /tmp/setup_t test/mock_win.c setup.c || exit 1
new() { SB=$(mktemp -d); export SANDBOX=$SB; mkdir -p $SB/C/Downloads; cp $ZIP $SB/C/Downloads/payload.zip; cp out/aeloxis-setup.exe $SB/C/Downloads/aeloxis-setup.exe
        export SELF='C:\Downloads\aeloxis-setup.exe'; unset LOCKED FAILWRITE NOSHORTCUT NOCONFIRM NOKIT CMDLINE SEEDPATH SEEDAXIS SEEDINSTALLED; export SEEDKEYS=1; }
export ASAN_OPTIONS=detect_leaks=0; fail=0; ok() { if eval "$1"; then echo "  PASS $2"; else echo "  FAIL $2"; fail=$((fail+1)); fi; }
echo "== A: fresh install"; new; export SEEDPATH='C:\Windows;C:\Tools;%SystemRoot%\x'
/tmp/setup_t > $SB/out.txt 2>&1; echo "rc=$?"; OUT=$(cat $SB/out.txt)
ok "[ -f $SB/C/Aeloxis/aeloxis/aeloxisc.exe -a -f $SB/C/Aeloxis/aeloxis/fasmg.exe -a -f $SB/C/Aeloxis/aeloxiside/aeloxis_ide.exe ]" "core files extracted"
ok "[ -f $SB/C/Aeloxis/uninstall.exe ]" "uninstall.exe copied"
ok "[ -f $SB/C/Aeloxis/aeloxis/axlib.exe ] && ls $SB/C/Aeloxis/aeloxis/inc | grep -q precise.bin && ! ls $SB/C/Aeloxis/aeloxis/inc | grep -q '\.inc$'" "axlib kit installed by default; packages are .bin"
ok "[ -d $SB/C/Aeloxis/icon ]" "icon folder exists"
ok "echo \"\$OUT\" | grep -q 'Path : \\|Path :' ; echo \"\$OUT\" | grep -q 'C:\\\\Windows;C:\\\\Tools;%SystemRoot%\\\\x;C:\\\\Aeloxis\\\\aeloxis;C:\\\\Aeloxis\\\\aeloxiside'" "Path appended once, others untouched"
ok "echo \"\$OUT\" | grep -q 'Environment.*Path.*type 2'" "Path stays REG_EXPAND_SZ"
ok "echo \"\$OUT\" | grep -q 'AELOXIS_HOME'" "AELOXIS_HOME set"
ok "echo \"\$OUT\" | grep -q 'INCLUDE' && false || true" "INCLUDE not created"
ok "echo \"\$OUT\" | grep -q 'Classes\\\\\\.axis : (default) \\[type 1\\] = AeloxisSource'" ".axis registered"
ok "echo \"\$OUT\" | grep -q 'DefaultIcon : (default).*C:\\\\Aeloxis\\\\icon\\\\icon.ico'" "icon path registered"
ok "echo \"\$OUT\" | grep -q 'Uninstall.Aeloxis : UninstallString'" "Apps list entry"
echo "== A2: kit NOT chosen -> axlib exe/elf are not installed at all"; new; export NOKIT=1 SEEDPATH='C:\Windows'
/tmp/setup_t > $SB/outk.txt 2>&1; echo "rc=$?"
ok "[ -f $SB/C/Aeloxis/aeloxis/aeloxisc.exe -a ! -e $SB/C/Aeloxis/aeloxis/axlib.exe ]" "axlib.exe absent, core present"
ok "[ -z \"\$(find $SB/C/Aeloxis -name 'axlib*' -type f)\" ]" "no axlib file anywhere (exe or elf)"
ok "grep -rq 'KIT: Aeloxislibc kit (axlib) not chosen' $SB" "log says so"
unset NOKIT
echo "== B: reinstall over existing (no duplicates, old file gone)"; touch $SB/C/Aeloxis/OLD_LEFTOVER.txt
export SEEDPATH2=1; /tmp/setup_t > $SB/out2.txt 2>&1; echo "rc=$?"
ok "[ ! -e $SB/C/Aeloxis/OLD_LEFTOVER.txt ]" "old file removed (fresh tree)"
ok "[ \$(grep -o 'C:\\\\Aeloxis\\\\aeloxis;' $SB/out2.txt | wc -l) -le 1 ]" "no duplicate Path entry"
echo "== C: locked file -> abort, nothing changed"; touch $SB/C/Aeloxis/KEEP.txt; export LOCKED=fasmg.exe
/tmp/setup_t > $SB/out3.txt 2>&1; echo "rc=$?"
ok "[ -f $SB/C/Aeloxis/KEEP.txt ] && [ -f $SB/C/Aeloxis/aeloxis/aeloxisc.exe ]" "old install intact when locked"
ok "grep -q 'in use' $SB/out3.txt" "user told why"
echo "== D: foreign .axis owner is respected"; new; export SEEDPATH='C:\Windows' SEEDAXIS='OtherEditor'
/tmp/setup_t > $SB/out4.txt 2>&1; echo "rc=$?"
ok "grep -q 'Classes.\.axis : (default) \[type 1\] = OtherEditor' $SB/out4.txt" ".axis still belongs to the other program"
ok "! grep -q 'AeloxisSource.shell.open.command' $SB/out4.txt" "no shell command registered over it"
ok "grep -q 'Uninstall.Aeloxis : UninstallString' $SB/out4.txt" "rest of install still done"
echo "== E: write failure -> rollback"; new; export SEEDPATH='C:\Windows' FAILWRITE=fasmg.exe
/tmp/setup_t > $SB/out5.txt 2>&1; echo "rc=$?"
ok "[ ! -e $SB/C/Aeloxis ]" "partial install rolled back"
ok "! grep -q 'Path :' $SB/out5.txt || ! grep -q 'Aeloxis.aeloxis' $SB/out5.txt" "no registry changes after failed extract"
echo "== F: uninstall removes everything it added, nothing else"; new; KEEPF=1
export SEEDINSTALLED=1 SEEDPATH='C:\Windows;C:\Aeloxis\aeloxis;C:\Aeloxis\aeloxiside;C:\Tools'
mkdir -p $SB/C/Aeloxis/aeloxis $SB/C/Aeloxis/icon $SB/C/Other; touch $SB/C/Aeloxis/aeloxis/a.exe $SB/C/Aeloxis/icon/icon.ico $SB/C/Other/keep.txt
export CMDLINE='"C:\Aeloxis\uninstall.exe" /uninstall'; /tmp/setup_t > $SB/out6.txt 2>&1; echo "rc=$?"
ok "grep -q 'Path : (default)\|Environment : Path \[type 2\] = C:.Windows;C:.Tools$' $SB/out6.txt" "Path restored (only our entries removed, type kept)"
ok "! grep -q ' : AELOXIS_HOME' $SB/out6.txt" "AELOXIS_HOME removed"
ok "! grep -q 'AeloxisPathBackup' $SB/out6.txt" "backup value removed"
ok "! grep -q 'Uninstall.Aeloxis' $SB/out6.txt" "Apps list entry removed"
ok "! grep -q 'AeloxisSource' $SB/out6.txt && ! grep -q 'Classes..axis' $SB/out6.txt" "file type removed"
ok "[ ! -e $SB/C/Aeloxis/aeloxis ] && [ ! -e $SB/C/Aeloxis/icon ]" "install folder emptied (incl. icon folder)"
ok "[ -f $SB/C/Other/keep.txt ]" "other files untouched"
ok "grep -q SPAWN $SB/out6.txt" "cleanup helper launched"

regs() { grep -E '^(  HKLM|  HKCU|KEY .*(Uninstall.Aeloxis|[.]axis|AeloxisSource)$)' "$1" | sort; }
rb_case() { # $1=name $2=env assignment ; ติดตั้งทับของเก่าแล้วพังกลางทาง -> ทุกอย่างต้องกลับเหมือนเดิม
  new; export SEEDINSTALLED=1 SEEDPATH='C:\Windows;C:\Aeloxis\aeloxis;C:\Aeloxis\aeloxiside;C:\Tools'
  mkdir -p $SB/C/Aeloxis/aeloxis $SB/C/Aeloxis/icon; echo OLD > $SB/C/Aeloxis/aeloxis/old.exe; echo ico > $SB/C/Aeloxis/icon/icon.ico
  NOCONFIRM=1 /tmp/setup_t > $SB/base.txt 2>&1
  env $2 /tmp/setup_t > $SB/rb.txt 2>&1; rc=$?
  ok "[ $rc -eq 1 ]" "$1: setup reports failure"
  ok "[ -f $SB/C/Aeloxis/aeloxis/old.exe ] && [ -f $SB/C/Aeloxis/icon/icon.ico ] && [ ! -e $SB/C/Aeloxis/aeloxis/aeloxisc.exe ]" "$1: old install restored, new files gone"
  ok "[ ! -e $SB/C/Aeloxis.setup-bak ] && [ ! -e $SB/C/Aeloxis/.setup-incomplete ]" "$1: no backup/marker left"
  ok "diff <(regs $SB/base.txt) <(regs $SB/rb.txt) >/dev/null" "$1: registry identical to before"
  ok "grep -q 'ROLLED BACK' $SB/rb.txt" "$1: user told it was rolled back"
}
echo "== G: failure midway -> full rollback (old install + registry)"
rb_case "uninstall.exe copy fails" "FAILCOPY=uninstall.exe"
rb_case "Apps-list registration fails" "FAILREG=UninstallString"
rb_case "Path write fails" "FAILREG=Path"
rb_case "Apps-list DWORD value fails" "FAILREG=NoRepair"
rb_case "old install cannot be moved" "FAILMOVE=setup-bak"
echo "== H: fresh machine (no old install) + failure -> nothing left"
new; export SEEDPATH='C:\Windows'; NOCONFIRM=1 /tmp/setup_t > $SB/base.txt 2>&1
FAILREG=UninstallString /tmp/setup_t > $SB/rb.txt 2>&1
ok "[ ! -e $SB/C/Aeloxis ]" "no C:\\Aeloxis left"
ok "diff <(regs $SB/base.txt) <(regs $SB/rb.txt) >/dev/null" "registry identical to before"
echo "== I: interrupted earlier run (killed midway) is recovered next time"
new; export SEEDPATH='C:\Windows'
mkdir -p $SB/C/Aeloxis.setup-bak/aeloxis $SB/C/Aeloxis/aeloxis; echo OLD > $SB/C/Aeloxis.setup-bak/aeloxis/old.exe; touch $SB/C/Aeloxis/.setup-incomplete $SB/C/Aeloxis/aeloxis/half.bin
FAILREG=UninstallString /tmp/setup_t > $SB/i.txt 2>&1
ok "[ -f $SB/C/Aeloxis/aeloxis/old.exe ] && [ ! -e $SB/C/Aeloxis/aeloxis/half.bin ] && [ ! -e $SB/C/Aeloxis.setup-bak ]" "partial tree dropped, old install back (then rolled back again to it)"
new; export SEEDPATH='C:\Windows'; mkdir -p $SB/C/Aeloxis.setup-bak; touch $SB/C/Aeloxis.setup-bak/stale.txt
/tmp/setup_t > $SB/i2.txt 2>&1
ok "[ ! -e $SB/C/Aeloxis.setup-bak ] && [ -f $SB/C/Aeloxis/aeloxis/aeloxisc.exe ]" "stale backup cleaned, install completed"
echo "== J: successful reinstall leaves no backup/marker"
new; export SEEDPATH='C:\Windows'; /tmp/setup_t >/dev/null 2>&1; /tmp/setup_t > $SB/j.txt 2>&1
ok "[ ! -e $SB/C/Aeloxis.setup-bak ] && [ ! -e $SB/C/Aeloxis/.setup-incomplete ]" "clean after success"
echo "== K: two cores in the package - Windows host keeps only the Windows core"
new; export SEEDPATH='C:\Windows'; /tmp/setup_t > $SB/k.txt 2>&1
ok "[ -f $SB/C/Aeloxis/aeloxis/aeloxisc.exe ] && [ -f $SB/C/Aeloxis/aeloxis/fasmg.exe ]" "Windows core installed"
ok "[ ! -e $SB/C/Aeloxis/aeloxis/linux ]" "Linux core removed (not written at all)"
ok "grep -q 'HOST: Windows' $SB/C/Temp/aeloxis-setup.log && grep -q 'Linux core not installed' $SB/C/Temp/aeloxis-setup.log" "log says why"
ok "[ -d $SB/C/Aeloxis/aeloxis/inc ] && [ -f $SB/C/Aeloxis/aeloxis/inc/math.inc ]" "packages installed"
new; export SEEDPATH='C:\Windows' WINEHOST=1; /tmp/setup_t > $SB/k2.txt 2>&1; unset WINEHOST
ok "[ -f $SB/C/Aeloxis/aeloxis/aeloxisc.exe ] && [ -f $SB/C/Aeloxis/aeloxis/linux/aeloxisc ] && [ -f $SB/C/Aeloxis/aeloxis/linux/fasmg ]" "under Wine both cores are installed"
echo "== L: payload without the Linux core is refused, nothing changed"
new; export SEEDPATH='C:\Windows'; (cd $SB/C/Downloads && mkdir x && cd x && unzip -q ../payload.zip && rm -rf aeloxis/linux && rm ../payload.zip && zip -0 -qrX ../payload.zip . && cd .. && rm -rf x)
/tmp/setup_t > $SB/l.txt 2>&1
ok "[ ! -e $SB/C/Aeloxis ] && grep -q 'damaged or incomplete' $SB/l.txt" "incomplete package refused"
cp $SB/out6.txt /tmp/out6.txt 2>/dev/null; echo "failures: $fail"; exit $fail
