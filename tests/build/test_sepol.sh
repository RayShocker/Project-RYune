#!/bin/bash
# sepol_fix.py with a fake secilc: it may only comment out lines in the system_ext / product MAPPING files, only on copies
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
need python3
mkdir -p "$W/bin"
cat > "$W/bin/secilc" <<'SH'
#!/bin/bash
# fake secilc: the first .cil file that contains a line with BAD fails with the real error format
if [ -n "${FAKE_SECILC_GARBAGE:-}" ]; then echo "something else went wrong"; exit 1; fi
for a in "$@"; do
  case "$a" in *.cil) n=$(grep -n -m1 BAD "$a" | cut -d: -f1)
                      if [ -n "$n" ]; then echo "Failed to resolve typeattributeset statement at $a:$n"; exit 1; fi;; esac
done
exit 0
SH
chmod +x "$W/bin/secilc"
SYS=$W/sys; V=$W/ven; P=$W/prod
mk() { rm -rf "$SYS" "$V" "$P"
  mkdir -p "$SYS/system/etc/selinux/mapping" "$SYS/system/system_ext/etc/selinux/mapping" "$V/etc/selinux" "$P/etc/selinux/mapping"
  printf '(a)\n(b)\n' > "$SYS/system/etc/selinux/plat_sepolicy.cil"
  printf '(a)\n' > "$SYS/system/etc/selinux/mapping/31.0.cil"
  printf '(a)\n' > "$SYS/system/etc/selinux/mapping/31.0.compat.cil"
  printf '(a)\n' > "$SYS/system/system_ext/etc/selinux/system_ext_sepolicy.cil"
  printf '(a)\n(BAD one)\n(c)\n' > "$SYS/system/system_ext/etc/selinux/mapping/31.0.cil"
  printf '(a)\n' > "$SYS/system/system_ext/etc/selinux/mapping/31.0.compat.cil"
  printf '(a)\n' > "$P/etc/selinux/product_sepolicy.cil"
  printf '(a)\n(b)\n(BAD two)\n' > "$P/etc/selinux/mapping/31.0.cil"
  printf '(a)\n' > "$V/etc/selinux/plat_pub_versioned.cil"
  printf '(a)\n' > "$V/etc/selinux/vendor_sepolicy.cil"; }
run() { PATH="$W/bin:$PATH" python3 -I "$RT/bytes/sepol_fix.py" "$SYS" "$V" "$P" "$W/work" 2>&1; }
snapshot() { (cd "$W" && find sys ven prod -type f | sort | xargs sha256sum | sha256sum); }

mk; before=$(snapshot)
out=$(run)
has  "ends clean after removing the two bad lines" "$out" "CLEAN after 2 lines removed"
has  "reports the count" "$out" "lines removed: 2"
eq   "the original files are never modified" "$(snapshot)" "$before"
eq   "removed.txt lists both lines" "$(grep -c . "$W/work/removed.txt")" 2
has  "removed.txt names the system_ext mapping" "$(cat "$W/work/removed.txt")" "31.0.cil:2 [typeattributeset] (BAD one)"
check "the copy has the line commented out" grep -rqF "; removed" "$W/work"
eq   "no BAD line left in the copies" "$(cat "$W"/work/*.cil | grep -c BAD)" 0

mk; printf '(a)\n(BAD core)\n' > "$SYS/system/system_ext/etc/selinux/system_ext_sepolicy.cil"; before=$(snapshot)
out=$(run)
has  "a bad line outside a mapping file stops the run" "$out" "STOPPED, error in a file that must not be changed"
has  "and nothing was removed" "$out" "lines removed: 0"
eq   "originals untouched" "$(snapshot)" "$before"

mk; printf '(a)\n(BAD core)\n' > "$SYS/system/etc/selinux/plat_sepolicy.cil"
out=$(run); has "plat_sepolicy.cil is protected" "$out" "STOPPED, error in a file that must not be changed"
mk; printf '(a)\n(BAD vendor)\n' > "$V/etc/selinux/vendor_sepolicy.cil"
out=$(run); has "vendor policy is protected" "$out" "STOPPED, error in a file that must not be changed"
mk; printf '(a)\n(BAD plat mapping)\n' > "$SYS/system/etc/selinux/mapping/31.0.cil"
out=$(run); has "the plat (system) mapping is protected too" "$out" "STOPPED, error in a file that must not be changed"
mk; out=$(FAKE_SECILC_GARBAGE=1 run); has "an unexpected error stops the run" "$out" "STOPPED, error outside the expected pattern"
finish
