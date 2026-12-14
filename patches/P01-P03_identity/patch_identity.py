#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Change the identity in build.prop files from the S20 to the S10. Usage: python3 patch_identity.py FILE...
# Safe to run twice: a line that already has the S10 value is not touched.
import sys, re

SET = {  # key -> S10 value (replaces the whole value)
    "ro.product.system.device": "beyond1", "ro.product.product.device": "beyond1",
    "ro.product.system.model": "SM-G973F",  "ro.product.product.model": "SM-G973F",
    "ro.product.system.name": "beyond1ltexx", "ro.product.product.name": "beyond1ltexx",
    "ro.build.product": "beyond1lte",
    "ro.build.flavor": "beyond1ltexx-user",
    "ro.build.system_root_image": "true",
}
SUB = {  # key -> (old, new) replaces only part of the value
    "ro.system.build.fingerprint": ("x1sxx/essi", "beyond1ltexx/beyond1"),
    "ro.product.build.fingerprint": ("x1sxx/essi", "beyond1ltexx/beyond1"),
    "ro.build.description": ("x1sxx-user", "beyond1ltexx-user"),
}
for path in sys.argv[1:]:
    out, n = [], 0
    for line in open(path, encoding="utf-8").read().split("\n"):
        k, eq, v = line.partition("=")
        if eq and not line.startswith("#"):
            if k in SET and v != SET[k]:
                line = k + "=" + SET[k]; n += 1
            elif k in SUB and SUB[k][0] in v:
                line = k + "=" + v.replace(*SUB[k]); n += 1
        out.append(line)
    open(path, "w", encoding="utf-8").write("\n".join(out))
    print("%s: %d lines changed" % (path, n))
