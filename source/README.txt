Aeloxis core engine v1.0.2  (assembler-like language, simple syntax, assembler-close; core written in fasm2)

Build (Linux):   export INCLUDE=$PWD/tc/include ; fasmg src/main.asm aeloxisc          (tc/ has fasmg + the fasm2 includes)
Build (Windows host exe):  fasmg -i OS=1 src/main.asm aeloxisc.exe
Core only, no OS at all:   fasmg -i FMT=0 src/core_obj.asm core.o   (ELF64)   /  -i FMT=1 ... core.obj (COFF)  - see include/aeloxis_core.h
Use:  aeloxisc -S file.axis > file.asm ; fasmg [-i TARGET=n] [-i ARCH=0|1|2] file.asm out     (n: 0 bin 1 exe 2 elf 3 efi 4 dll 5 .o 6 .obj 7 sys 8 rom 9 img)
Packages: in:NAME loads inc/NAME.bin (encrypted, signed; readable header) found next to aeloxisc (or ./inc).  Build them all: sh tools/mkbin.sh  (inc_src/NAME/inc.txt or NAME.axl -> .bin).
Aeloxislibc kit: axlib input.axl -> input.bin   (build: fasmg src/axlib/axlib_main.asm axlib ; -i OS=1 for axlib.exe ; docs: AXLIB.txt). Everything (packer, translator, loader) is fasm.
Release: sh tools/release.sh   All tests: sh test/run_all.sh
Tests: python3 test/lang_tests.py ; python3 test/limit_tests.py ; python3 test/ir_equiv_test.py ; python3 test/arch_diff_test.py ;
       python3 test/a64_encoding_test.py ; python3 test/opencl_test.py ; python3 test/pkg_fuzz_test.py ; bash test/core_api_test.sh ; bash test/win_host_test.sh ; bash c/test/run_setup_tests.sh

New in 0.54: packages are encrypted .bin files (ChaCha20 + SipHash-2-4, header readable for the IDE); Aeloxislibc (.axl) + axlib kit, optional at setup; in:precise (exact sums/dot/rounding errors/fma/ulp_dist); lists give a clear error on x86-32/ARM64.
New in 0.28: hardware:cpu:core:do.all { } runs a block on every CPU core (in:os + in:cpu + in:hw; core_id(), core_count(); Linux run-tested with real threads, Windows thread code assembled only); two cores in one package (Windows aeloxisc.exe + Linux aeloxis/linux/aeloxisc; setup keeps the Windows one, Linux: sh aeloxis/linux/install.sh); ':' before a block is optional (function f(x) { }); groups pub g = {a, b}; in:math / in:wave / in:sec / in:exact packages; register-promoting optimizer with fused compare-jumps; IDE understands all of it; program exit is exit_group.
Linux: ./aeloxisc -S file.axis > file.asm ; INCLUDE=include linux/fasmg -i TARGET=2 file.asm file.elf   (or aeloxis/linux/build.sh).
New in 0.27: in:opencl package (send work to a GPU as OpenCL C; tested against a fake OpenCL only); package loader hardened (fuzz-tested, 2625 cases: damaged/oversized packages give clear errors, no crashes).
New in 0.26: outer in: modules are packages (inc/*.inc, zip) - py lua c lib hdd ssd gpu hw; data exchange with C/Python/Lua (rd8 wr8 rd32 wr32 rd64 wr64 cstrlen callc0..3);
  33 more in:cpu commands (atomics xchg/xadd/cas, bswap32, rotl32, sext/zext, pext/pdep, ...); hardware packages (ATA disk, NVMe, PCI/GPU rings, serial, CMOS, PIT, APIC);
  x86-32 and ARM64 back ends through the IR (ARCH=1/2); IDE: new targets + package-aware hints; new setup window.
See LANGUAGE.txt.
