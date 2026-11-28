#!/bin/bash
# Runs every test of the tools/ and patches/ folders. No phone and no Samsung firmware needed: the tests build tiny synthetic fixtures
# (fake vbmeta / super / APEX files, small ext4 images, a fake adb, a fake secilc).
#   tests/build/run_all.sh
# Needs: bash, python3, e2fsprogs (mke2fs, e2fsck). Optional: gcc + binutils (needed.py test), git (hygiene test).
# test_images.sh does real loop mounts and is skipped unless you are root or have passwordless sudo.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
fails=0
for t in test_hygiene test_patch_tools test_inspect test_arsc test_overlay test_vbmeta_lpunpack test_sepol test_flash_dev test_images test_product_overlay test_vendor_recovery_stub; do
  echo "== $t"
  bash "$HERE/$t.sh" || fails=$((fails+1))
done
echo
[ $fails -eq 0 ] && echo "ALL SCRIPT TESTS PASSED" || { echo "$fails test file(s) FAILED"; exit 1; }
