#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# patch1.sh: first set of changes to the working system image (build/system_new.img, mounted read-write):
#   - back up the three files it replaces,
#   - change the device identity in build.prop from S20 to S10 (patch_identity.py),
#   - copy the S10's floating_feature.xml, camera-feature.xml and libSribStarEffect.camera.samsung.so,
#   - copy the root entries dpolicy, persist, lib and publiccert.pem from the S10 system if the image does not have them.
# Needs both images mounted first ($PORT/mnt/new_system read-write, $PORT/mnt/s10system read-only). Needs sudo. Does NOT write to the phone.
#
# Environment:
#   PORT  project folder (default: $HOME/port)
#   B     where the originals are backed up (default: $PORT/backup/orig_s20)
set -e
PORT=${PORT:-$HOME/port}
HERE=$(cd "$(dirname "$0")" && pwd)
N=$PORT/mnt/new_system
S=$PORT/mnt/s10system
B=${B:-$PORT/backup/orig_s20}
# check: both mounts must exist
[ -f "$N/system/build.prop" ] || { echo "FAILED: $N is not mounted"; exit 1; }
[ -f "$S/system/build.prop" ] || { echo "FAILED: $S is not mounted"; exit 1; }
mkdir -p "$B"
echo "== backup"
sudo cp -an "$N/system/build.prop"                  "$B/system_build.prop"
sudo cp -an "$N/system/etc/floating_feature.xml"    "$B/floating_feature.xml"
sudo cp -an "$N/system/cameradata/camera-feature.xml" "$B/camera-feature.xml"
echo "== identity"
sudo python3 "$HERE/patch_identity.py" "$N/system/build.prop"
echo "== S10 files"
sudo cp -a "$S/system/etc/floating_feature.xml"        "$N/system/etc/floating_feature.xml"
sudo cp -a "$S/system/cameradata/camera-feature.xml"   "$N/system/cameradata/camera-feature.xml"
sudo cp -a "$S/system/lib/libSribStarEffect.camera.samsung.so"   "$N/system/lib/"
sudo cp -a "$S/system/lib64/libSribStarEffect.camera.samsung.so" "$N/system/lib64/"
echo "== root entries"
for f in dpolicy persist lib publiccert.pem; do
  [ -e "$N/$f" ] || [ -L "$N/$f" ] && { echo "already there: $f"; continue; }
  sudo cp -a "$S/$f" "$N/$f"; echo "copied: $f"
done
echo "== done"
