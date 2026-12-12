# P39: face unlock (v16.1)

## `/vendor`: files added from S20 G980FXXSNHYB1 `/vendor`

```
bin/hw/vendor.samsung.hardware.biometrics.face@2.0-service        40328  1929658561b863b1b9d7375b52972564adca321bc19dc5b742b3bb6912bbd1ec  0755 0:2000 u:object_r:hal_face_default_exec:s0
etc/init/vendor.samsung.hardware.biometrics.face@2.0-service.rc     334  6bb4bfe7682434019367951301a851e2ec331037484d5313a09c81289b26b247  0644 0:0 u:object_r:vendor_configs_file:s0
lib64/libFaceService.so                                          412960  825d9975d966b4682f13a7c4bb0a586deee5cc374fc7bc8c97684b0eaf7a4f0a  0644 0:0 u:object_r:vendor_file:s0
lib64/libsecfr_model.so                                          114040  acbc5a73ab7c4790682ad4ad0955cccb4bb4ff613658bab53270f56032068f30  0644 0:0 u:object_r:vendor_file:s0
lib64/libsecfr_engine.so                                          74824  5e08d14d96cddaa93bc864bb956c689ad4663a0ab1ff83a3cfd5cd6f434f2a3c  0644 0:0 u:object_r:vendor_file:s0
lib64/vendor.samsung.hardware.biometrics.face@2.0.so             234984  393bc360eed6b4741d12a5b2ae639c132858d81106ff44b9d361293f4b3719c4  0644 0:0 u:object_r:vendor_file:s0
lib64/libcamera2ndk_vendor.so                                    316616  5bacacc17485f6db951e5d658ea00688e5d52ae8cf8b78c7882bde4060040f03  0644 0:0 u:object_r:vendor_file:s0
```

## `/vendor`: file added from the S20 VNDK v30 APEX

```
lib64/android.hardware.biometrics.face@1.0.so  176176  3c3b760c4e10b17f7de9fd47774fd1ae2a1c2f7acfc824df1cd17a44ddb4ec5a  0644 0:0 u:object_r:vendor_file:s0
```

## `/vendor`: files added from S10 G973FXXSGHWC1 `/system`

```
lib64/libsecfr_engine.so  ->  lib64/libsecfr_engS10.so
lib64/libsecfr_model.so   ->  lib64/libsecfr_mdS10.so
```

```
lib64/libsecfr_engS10.so   48496  03e1dae9b24f995ffce5279a5cda8493a5d227bf813a5c41b79d92b268d8a1a5  0644 0:0 u:object_r:vendor_file:s0
lib64/libsecfr_mdS10.so    19264  926c2527d5a3828ce4fa04408c0c74d5df6ceaa0e8a4e6e3961b480ca81b6bdb  0644 0:0 u:object_r:vendor_file:s0
```

## `/vendor`: files added

```
etc/vintf/manifest/vendor.samsung.hardware.biometrics.face@2.0-service.xml     627  e3355460f13738917a497a45725cb132b90a061be06edbcc56700d8e6f5df236  0644 0:0 u:object_r:vendor_configs_file:s0
lib64/libsfshim.so                                                           22264  8b94404cb593f8f4c2fdf843f7d11c8cfdba46fd14e944bbf7c5f946e4399ce5  0644 0:0 u:object_r:vendor_file:s0
```

## `etc/vintf/manifest/vendor.samsung.hardware.biometrics.face@2.0-service.xml`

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

## `bin/hw/vendor.samsung.hardware.biometrics.face@2.0-service`

```
sha256 before  cbf47a814b3029fcc9de3f883c62e1f64e8a0b54f62069976b1d274af3d1f66b
0x1d93         "cutils" -> "sfshim"
sha256 after   1929658561b863b1b9d7375b52972564adca321bc19dc5b742b3bb6912bbd1ec
```

## `lib64/libsecfr_model.so`

```
sha256 before  3d65372427cfb2bd3a4666ccaedf3ddabc75207db5bde552f4864d01b00d58c7
0x1654c        54020036 -> 12000014
sha256 after   acbc5a73ab7c4790682ad4ad0955cccb4bb4ff613658bab53270f56032068f30
```

## `lib64/libFaceService.so`

```
sha256 before  12ed82544703ace94d47feb1f40b47fc93887768f457c1bd30a6c9e7882d9e06
0x5afc4        1f4c0071 -> 1f6c0171
0x5afc8        e0d79f1a -> e0079f1a
sha256 after   825d9975d966b4682f13a7c4bb0a586deee5cc374fc7bc8c97684b0eaf7a4f0a
```

## `lib64/libsecfr_engS10.so`

```
sha256 before  6c16f86cf3a7a4f2e4293c99a9792405bf859ed2116fcb53f89c6c18aa05833b
symbol         sec_fr_engine_init   -> sab_fr_engine_init
symbol         sec_fr_engine_deinit -> sai_fr_engine_deinit
SONAME         libsecfr_engine.so   -> libsecfr_engS10.so
NEEDED         libsecfr_model.so    -> libsecfr_mdS10.so
sha256 after   03e1dae9b24f995ffce5279a5cda8493a5d227bf813a5c41b79d92b268d8a1a5
```

## `lib64/libsecfr_mdS10.so`

```
sha256 before  9a84ded7b06cbcbc509da106dca37df764e6476764cf809dfbd6c2c76941642e
SONAME         libsecfr_model.so -> libsecfr_mdS10.so
sha256 after   926c2527d5a3828ce4fa04408c0c74d5df6ceaa0e8a4e6e3961b480ca81b6bdb
```

## `lib64/libsfshim.so`: link inputs from RYuneROM v16 `/system`

```
apex/com.android.runtime/lib64/bionic/libc.so
apex/com.android.runtime/lib64/bionic/libdl.so
lib64/liblog.so
lib64/libcutils.so
```

## `lib64/libsfshim.so`: build

```sh
git apply libsfshim.patch
aarch64-linux-gnu-gcc -O2 -Wall -Wextra -Wno-unused-parameter -fPIC -shared -nostdlib -ffreestanding \
  -fno-stack-protector -fno-builtin-malloc -mno-outline-atomics -fvisibility=hidden \
  -Wl,-soname,libsfshim.so -Wl,--hash-style=both -Wl,-z,max-page-size=4096 -Wl,-z,noexecstack \
  -Wl,-z,now -Wl,-z,global -Wl,--no-undefined \
  -o libsfshim.so shim/libsfshim.c -Wl,--no-as-needed libcutils.so libc.so libdl.so liblog.so
```

```
sha256 after   8b94404cb593f8f4c2fdf843f7d11c8cfdba46fd14e944bbf7c5f946e4399ce5
```

## `/system/etc/floating_feature.xml`

```diff
-    <SEC_FLOATING_FEATURE_LOCKSCREEN_CONFIG_PUNCHHOLE_VI>face,pos:0.8991:0.0304,size:0.113:0.0597,type:b1</SEC_FLOATING_FEATURE_LOCKSCREEN_CONFIG_PUNCHHOLE_VI>
+    <SEC_FLOATING_FEATURE_LOCKSCREEN_CONFIG_PUNCHHOLE_VI>face,pos:0.8991:0.0304,size:0.113:0.0597,type:circle</SEC_FLOATING_FEATURE_LOCKSCREEN_CONFIG_PUNCHHOLE_VI>
```
