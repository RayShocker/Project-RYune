# P29: T Scan (v16)

## `/vendor`: files added from S20 G980FXXSNHYB1 `/vendor`

```
bin/hw/vendor.samsung.hardware.snap-service                                72256  5a1c33db06407ba53ad07f5102b4e50e872cad4c27b14c0fee47229070556bab  0755 0:2000 u:object_r:snap_hidl_exec:s0
etc/init/vendor.samsung.hardware.snap-default.rc                             143  407be6493349a3cd84c7323d85cd057bbd4d1146949b6e0166df0ae76bf12c4a  0644 0:0 u:object_r:vendor_configs_file:s0
lib64/vendor.samsung.hardware.snap-V1-ndk_platform.so                     111656  e5bf18e95dc45bb36315f027c22e05291aeff6ffee79590197723218d457a8a1  0644 0:0 u:object_r:vendor_file:s0
lib64/libsnap_vnd2.so                                                    2845496  027e9412b376d1f07001049310fe2ba929416edc88a2a8676529e79e638436a5  0644 0:0 u:object_r:same_process_hal_file:s0
lib64/libsnap_compute_wrappe2.so                                          264048  822dc36889ac9e264afb3092559fd25cb31b04a8a4ef8fd63feee6576efa0fa5  0644 0:0 u:object_r:same_process_hal_file:s0
lib64/libsnap_comput2.so                                                35488096  24e7cd999a6689a2ca9f90896319f3b13dd361727b168cb76bb4a318e55e26c5  0644 0:0 u:object_r:same_process_hal_file:s0
lib64/libhypervint2.so                                                     33440  22a46df3cfcf6c55390c6dd4531d1281b4f8aeb921ae38a19f2640d7574f643d  0644 0:0 u:object_r:vendor_file:s0
saiv/image_understanding/db/smartscan_rectifier/                             dir                                                                    0755 0:2000 u:object_r:vendor_snap_file:s0
saiv/image_understanding/db/smartscan_rectifier/deep_dewarp_cnn.onnx    29152654  dfaca6fc0b931eca359df9d15333d29366cf7ebc3f4bcd10039f2c77bf1d74d8  0644 0:0 u:object_r:vendor_snap_file:s0
saiv/image_understanding/db/srr_interaction/srr_interaction_cnn.tflite  17902988  4324f86a918d926e3beb5641d3df9f3320de350ff64efb395d14b3a41b86d210  0644 0:0 u:object_r:vendor_snap_file:s0
```

## Renamed

```
lib64/libsnap_vndk.so             ->  lib64/libsnap_vnd2.so
lib64/libsnap_compute_wrapper.so  ->  lib64/libsnap_compute_wrappe2.so
lib64/libsnap_compute.so          ->  lib64/libsnap_comput2.so
lib64/libhypervintf.so            ->  lib64/libhypervint2.so
```

## `bin/hw/vendor.samsung.hardware.snap-service`

```
sha256 before  3c449985611431f68ee7826ba88ab176d7f1a9c70aa12bc5165d54fac7b09523
0x1fe0         "libhypervintf.so" -> "libhypervint2.so"
0x29f4         "libsnap_vndk.so"  -> "libsnap_vnd2.so"
sha256 after   5a1c33db06407ba53ad07f5102b4e50e872cad4c27b14c0fee47229070556bab
```

## `lib64/libsnap_vnd2.so`

```
sha256 before  8cf1a45e6313348478bf5867b22067c2d9d58b9d380c038080342e7f0d85307f
0x21bce3       "/vendor/lib64/libsnap_compute_wrapper.so" -> "/vendor/lib64/libsnap_compute_wrappe2.so"
sha256 after   027e9412b376d1f07001049310fe2ba929416edc88a2a8676529e79e638436a5
```

## `lib64/libsnap_compute_wrappe2.so`

```
sha256 before  20e188b0c2f3ae041a635486c4f71d40cdb65a3c7b8c08672e0009b4993072d5
0x576f         "libsnap_compute.so" -> "libsnap_comput2.so"
sha256 after   822dc36889ac9e264afb3092559fd25cb31b04a8a4ef8fd63feee6576efa0fa5
```

## `lib64/libhypervint2.so`

```
sha256 before  57ca8c2f9d94d77c0b0460d4b814cc15886e74cc85741d0a62f1529db9b60a82
0x20fe         "libhypervintf.so" -> "libhypervint2.so"
sha256 after   22a46df3cfcf6c55390c6dd4531d1281b4f8aeb921ae38a19f2640d7574f643d
```

## `etc/vintf/manifest.xml`

```diff
--- a/etc/vintf/manifest.xml
+++ b/etc/vintf/manifest.xml
@@ -482,4 +482,8 @@
     <sepolicy>
         <version>31.0</version>
     </sepolicy>
+    <hal format="aidl">
+        <name>vendor.samsung.hardware.snap</name>
+        <fqname>ISehSnap/default</fqname>
+    </hal>
 </manifest>
```

## `etc/selinux/vendor_sepolicy.cil`

```diff
--- a/etc/selinux/vendor_sepolicy.cil
+++ b/etc/selinux/vendor_sepolicy.cil
@@ -17510,3 +17510,8 @@
 (typeattribute base_typeattr_533_31_0)
 (typeattributeset base_typeattr_533_31_0 ((and (domain) ((not (coredomain init_31_0 vendor_init_31_0))))))
 
+(allow servicemanager_31_0 snap_hidl (binder (call transfer)))
+(allow servicemanager_31_0 snap_hidl (fd (use)))
+(allow snap_hidl hal_snap_service (service_manager (add)))
+(allow snap_hidl servicemanager_31_0 (binder (transfer)))
+(allow snap_hidl exported_system_prop_31_0 (file (read getattr map open)))
```
