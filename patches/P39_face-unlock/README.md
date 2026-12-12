# P39: face unlock (v16.1)

## `/vendor`: files added

```
bin/hw/vendor.samsung.hardware.biometrics.face@2.0-service                    S20, patched
etc/init/vendor.samsung.hardware.biometrics.face@2.0-service.rc               S20
etc/vintf/manifest/vendor.samsung.hardware.biometrics.face@2.0-service.xml    below
lib64/libFaceService.so                                                       S20, patched
lib64/libsecfr_model.so                                                       S20, patched
lib64/libsecfr_engine.so                                                      S20
lib64/vendor.samsung.hardware.biometrics.face@2.0.so                          S20
lib64/libcamera2ndk_vendor.so                                                 S20
lib64/android.hardware.biometrics.face@1.0.so                                 VNDK v30 APEX
lib64/libsfshim.so                                                            libsfshim.patch
lib64/libsecfr_engS10.so                                                      S10 /system/lib64/libsecfr_engine.so, renamed
lib64/libsecfr_mdS10.so                                                       S10 /system/lib64/libsecfr_model.so, renamed
```

## `vendor.samsung.hardware.biometrics.face@2.0-service.xml`

```xml
<manifest version="1.0" type="device">
    <hal format="hidl">
        <name>android.hardware.biometrics.face</name>
        <transport>hwbinder</transport>
        <version>1.0</version>
        <interface>
            <name>IBiometricsFace</name>
            <instance>default</instance>
        </interface>
    </hal>
    <hal format="hidl">
        <name>vendor.samsung.hardware.biometrics.face</name>
        <transport>hwbinder</transport>
        <version>2.0</version>
        <interface>
            <name>ISehBiometricsFace</name>
            <instance>default</instance>
        </interface>
    </hal>
</manifest>
```

## `vendor.samsung.hardware.biometrics.face@2.0-service`

```
sha256 before  cbf47a814b3029fcc9de3f883c62e1f64e8a0b54f62069976b1d274af3d1f66b
0x1d93         63 75 74 69 6c 73 -> 73 66 73 68 69 6d      NEEDED libcutils.so -> libsfshim.so
sha256 after   1929658561b863b1b9d7375b52972564adca321bc19dc5b742b3bb6912bbd1ec
```

## `libsecfr_model.so` (S20)

```
sha256 before  3d65372427cfb2bd3a4666ccaedf3ddabc75207db5bde552f4864d01b00d58c7
0x1654c        54020036 -> 12000014      tbz w20,#0,0x16594 -> b 0x16594
sha256 after   acbc5a73ab7c4790682ad4ad0955cccb4bb4ff613658bab53270f56032068f30
```

## `libFaceService.so` (S20)

```
sha256 before  12ed82544703ace94d47feb1f40b47fc93887768f457c1bd30a6c9e7882d9e06
0x5afc4        1f4c0071 -> 1f6c0171      cmp w0,#0x13 -> cmp w0,#0x5b
0x5afc8        e0d79f1a -> e0079f1a      cset w0,gt -> cset w0,ne
sha256 after   825d9975d966b4682f13a7c4bb0a586deee5cc374fc7bc8c97684b0eaf7a4f0a
```

## `libsecfr_engS10.so` (S10 `libsecfr_engine.so`)

```
sha256 before  6c16f86cf3a7a4f2e4293c99a9792405bf859ed2116fcb53f89c6c18aa05833b
symbol         sec_fr_engine_init   -> sab_fr_engine_init
symbol         sec_fr_engine_deinit -> sai_fr_engine_deinit
SONAME         libsecfr_engine.so   -> libsecfr_engS10.so
NEEDED         libsecfr_model.so    -> libsecfr_mdS10.so
sha256 after   03e1dae9b24f995ffce5279a5cda8493a5d227bf813a5c41b79d92b268d8a1a5
```

## `libsecfr_mdS10.so` (S10 `libsecfr_model.so`)

```
sha256 before  9a84ded7b06cbcbc509da106dca37df764e6476764cf809dfbd6c2c76941642e
SONAME         libsecfr_model.so -> libsecfr_mdS10.so
sha256 after   926c2527d5a3828ce4fa04408c0c74d5df6ceaa0e8a4e6e3961b480ca81b6bdb
```

## `libsfshim.so`

Source: [`libsfshim.patch`](libsfshim.patch)

```sh
# libc.so, libdl.so: /system/apex/com.android.runtime/lib64/bionic/   liblog.so, libcutils.so: /system/lib64/   (v16 system)
git apply libsfshim.patch
aarch64-linux-gnu-gcc -O2 -Wall -Wextra -Wno-unused-parameter -fPIC -shared -nostdlib -ffreestanding \
  -fno-stack-protector -fno-builtin-malloc -mno-outline-atomics -fvisibility=hidden \
  -Wl,-soname,libsfshim.so -Wl,--hash-style=both -Wl,-z,max-page-size=4096 -Wl,-z,noexecstack \
  -Wl,-z,now -Wl,-z,global -Wl,--no-undefined \
  -o libsfshim.so shim/libsfshim.c -Wl,--no-as-needed libcutils.so libc.so libdl.so liblog.so
# sha256 8b94404cb593f8f4c2fdf843f7d11c8cfdba46fd14e944bbf7c5f946e4399ce5
```

## `/system/etc/floating_feature.xml`

```diff
-    <SEC_FLOATING_FEATURE_LOCKSCREEN_CONFIG_PUNCHHOLE_VI>face,pos:0.8991:0.0304,size:0.113:0.0597,type:b1</SEC_FLOATING_FEATURE_LOCKSCREEN_CONFIG_PUNCHHOLE_VI>
+    <SEC_FLOATING_FEATURE_LOCKSCREEN_CONFIG_PUNCHHOLE_VI>face,pos:0.8991:0.0304,size:0.113:0.0597,type:circle</SEC_FLOATING_FEATURE_LOCKSCREEN_CONFIG_PUNCHHOLE_VI>
```
