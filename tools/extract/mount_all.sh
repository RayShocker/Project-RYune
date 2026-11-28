#!/bin/bash
# Mount the donor (S20) and base (S10) images read-only, plus the working system image read-write, under $PORT/mnt.
# Needs sudo (loop mounts). Expected layout under $PORT:
#   s20/super/{system,vendor,product,odm}.img   S20 logical partitions (from lpunpack.py)
#   s10/{system,vendor}.img, s10/csc/product.img   S10 stock images
#   build/system_new.img                          the system image being built (mounted read-write)
PORT=${PORT:-$HOME/port}
M=$PORT/mnt
ro() { mkdir -p "$2"; mountpoint -q "$2" || sudo mount -o loop,ro "$1" "$2"; }
ro "$PORT/s20/super/system.img"  $M/system
ro "$PORT/s20/super/vendor.img"  $M/vendor
ro "$PORT/s20/super/product.img" $M/product
ro "$PORT/s20/super/odm.img"     $M/odm
ro "$PORT/s10/system.img"        $M/s10system
ro "$PORT/s10/vendor.img"        $M/s10vendor
ro "$PORT/s10/csc/product.img"   $M/s10product
mkdir -p $M/new_system
mountpoint -q $M/new_system || sudo mount -o loop "$PORT/build/system_new.img" $M/new_system
df -h $M/system $M/vendor $M/product $M/odm $M/s10system $M/s10vendor $M/s10product $M/new_system
