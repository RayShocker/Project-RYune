#!/bin/bash
# Build a small fixture "port" folder (release/v14 with seven fake-but-valid images) for the package tests. Sandbox only.
# usage: mkfx.sh OUTPORT [FSTAB_FILE]   (default fstab = the realistic one below)
set -e
OUTPORT=${1:?usage: mkfx.sh OUTPORT [FSTAB_FILE]}
FSTAB_FILE=${2:-}
REL=$OUTPORT/release/v14
rm -rf "$OUTPORT"; mkdir -p "$REL"
T=$(mktemp -d)
mkdir -p $T/vendor/etc/init
if [ -n "$FSTAB_FILE" ]; then cp "$FSTAB_FILE" $T/vendor/etc/fstab.exynos9820; else
cat > $T/vendor/etc/fstab.exynos9820 <<'EOF'
# Android fstab file (fixture; userdata line is the real one from the S10 v14 vendor)
/dev/block/platform/13d60000.ufs/by-name/system   /system_root  ext4  ro  wait,logical,first_stage_mount
/dev/block/by-name/userdata     /data   ext4    noatime,nosuid,nodev,noauto_da_alloc,discard,journal_checksum,data=ordered,errors=panic wait,check,fileencryption=ice,quota,reservedsize=128M
/dev/block/by-name/cache        /cache  ext4    noatime,nosuid,nodev,noauto_da_alloc,discard,journal_checksum,data=ordered,errors=panic wait,check
/dev/block/by-name/efs          /mnt/vendor/efs ext4 noatime,nosuid,nodev,noauto_da_alloc,discard,journal_checksum,data=ordered,errors=panic wait,check
/dev/block/platform/13d60000.ufs/by-name/keydata   /keydata   ext4 noatime,nosuid,nodev,noauto_da_alloc,discard,journal_checksum,data=ordered,errors=panic wait,check,fileencryption=ice
/dev/block/platform/13d60000.ufs/by-name/keyrefuge /keyrefuge ext4 noatime,nosuid,nodev,noauto_da_alloc,discard,journal_checksum,data=ordered,errors=panic wait,check,fileencryption=ice
/devices/platform/13d60000.ufs/host0/target0:0:0/0:0:0:0/block/sda   auto   auto   defaults   voldmanaged=sdcard:auto
EOF
fi
printf 'on fs\n    mount_all /vendor/etc/fstab.exynos9820 --early\n' > $T/vendor/etc/init/init.exynos9820.rc
mkdir -p $T/system $T/product
head -c 6000000 /dev/urandom > $T/system/blob; head -c 3000000 /dev/urandom > $T/product/blob; head -c 1000000 /dev/urandom > $T/vendor/blob
mke2fs -q -t ext4 -F -b 4096 -O ^has_journal -d $T/system  $REL/system.img  24M
mke2fs -q -t ext4 -F -b 4096 -O ^has_journal -d $T/product $REL/product.img 12M
mke2fs -q -t ext4 -F -b 4096 -O ^has_journal -d $T/vendor  $REL/vendor.img  12M
{ printf 'ANDROID!'; head -c 4194296 /dev/urandom; } > $REL/boot.img
head -c 2097152 /dev/urandom > $REL/dtb.img
{ printf '\xd7\xb7\xab\x1e'; head -c 2097148 /dev/urandom; } > $REL/dtbo.img
{ printf 'AVB0'; head -c 65532 /dev/urandom; } > $REL/vbmeta.img
( cd $REL && sha256sum boot.img dtb.img dtbo.img product.img system.img vbmeta.img vendor.img > SHA256SUMS )
printf 'fixture release notes\n' > $REL/CATATAN.txt
rm -rf $T
echo "fixture ready: $REL"
