#!/bin/sh
# รันเทสต์ทั้งชุด (ผลสรุปท้ายสุด) :  sh test/run_all.sh   ; ใช้เวลาหลายนาที -> รันเบื้องหลังแล้วดู /tmp/aeloxis_all.log
cd "$(dirname "$0")/.." || exit 1
export INCLUDE="$PWD/tc/include"
tools/mkbin.sh >/dev/null || { echo "mkbin FAILED"; exit 1; }
tc/fasmg.x64 src/main.asm aeloxisc >/dev/null || { echo "build aeloxisc FAILED"; exit 1; }
fail=0; ok=0
for t in bin_test axlib_test bigint_test include_test photon_test photon_labels_test photon_big_test examples_test review_fixes_test divconst_test lang_tests math_test exact_test sec_test io_test float_test limit_tests list_test load_test method_test par_test promo_test loop_local_test inline_test nosave_test protect_test limits_test exam_test recursion_test opt_equiv_test ir_equiv_test xl_test bit_equiv_test checked_equiv_test mc_verify_test cpuinfo_test sys_test boot_test opencl_test theme_test pkg_fuzz_test arch_diff_test arm_fuse_test float_list_test unroll_test linux_ide_test linux_setup_test; do
  [ -f test/$t.py ] || continue
  if timeout 900 python3 test/$t.py > /tmp/aeloxis_t_$t.log 2>&1; then ok=$((ok+1)); echo "PASS $t"; else fail=$((fail+1)); echo "FAIL $t  (see /tmp/aeloxis_t_$t.log)"; fi
done
for t in core_api_test win_host_test; do
  if timeout 900 sh test/$t.sh > /tmp/aeloxis_t_$t.log 2>&1; then ok=$((ok+1)); echo "PASS $t"; else fail=$((fail+1)); echo "FAIL $t  (see /tmp/aeloxis_t_$t.log)"; fi
done
echo "DONE pass=$ok fail=$fail"
