# LineageOS 16.0 (Android 9 Pie) for the Galaxy Tab A 7.0 LTE 2016 — SM-T285 (`gtexslte`)

Unofficial **LineageOS 16.0 (Android 9 Pie)** port for the **SM-T285** (`gtexslte`), based on our
working LineageOS 15.1 v31 port (kernel **3.10.107**, Spreadtrum `sc8830`, ARM32, non-Treble layout
with HWC2 / passthrough HIDL adaptation).

> **Status: work in progress / experimental port.** Boots to a usable desktop and tested on one
> SM-T285 unit. This page records the current source status and full patch series — it is not yet a
> separate tagged release build.

## Current status (tested on hardware)

- **Boots to desktop** (`sys.boot_completed=1`, `ro.build.version.release=9`), graphical UI and ART work
- **Display orientation is correct** (panel is physically mounted upside-down; `ro.sf.hwrotation=180` honored)
- **Touchscreen and hardware buttons** (Back, Recents, power) work, including after screen sleep/wake
- **Stable USB ADB** (`adb` comes up in ~28 s without `offline` loops, `adb root` works)
- **Sound / music playback works** (verified on speaker with `.mp3` and `.ogg`; note the music stream
  volume can land on 0 after data migration — press volume-up if silent)
- **Camera works**: both camera devices are enumerated by CameraService, back camera has **live preview**
  and **saves full-resolution JPEG photos** to `/sdcard/DCIM/Camera/` (no SD card required)
- **Wi-Fi turns on and brings up `wlan0`** (SC2341/Marlin driver + `wpa_supplicant` + vendor HAL running)
- **SELinux runs permissive** (legacy Samsung/Spreadtrum blobs would otherwise be blocked; `avc` denials are logged)

## Known limitations / untested

- **LTE / modem / SIM / calls / SMS and Bluetooth** are out of scope (user does not need them).
- On the test device `com.android.phone` is disabled locally (`pm disable-user --user 0 com.android.phone`)
  because `RIL` blocks its main thread waiting forever for HIDL `android.hardware.radio@1.0::IRadio/slot1`,
  causing recurring `com.android.phone` ANRs. This is **not** baked into the zip (apply manually on a tablet
  if you also do not use the modem). `audioserver` also periodically logs `atchannel` / `vbc_ctl_modem_monitor`
  connection errors (harmless noise from the audio HAL modem monitor).
- **Saved Wi-Fi networks are cleared on migration** from 15.1 data (`WifiConfigManager` resets its store) —
  connect to your network again in Settings. Wi-Fi association to a router was left for manual verification
  after the `wlan0` interface came up.
- **Wi-Fi hotspot / Wi-Fi Direct, GPS, camera video recording and front-camera preview in `Camera2`** are untested.
  `Camera2` may occasionally warn about SD card / focus if launched behind a locked keyguard — keep the
  screen unlocked when opening it.

## What had to be fixed for Android 9 (highlights)

1. **USB `adbd` stuck in `offline` with `transport_id` climbing every second**
   - Root cause found via persistent `logcatd` files in `/data/misc/logd/`: Pie `adbd` uses Linux AIO
     (`io_submit`) on functionfs endpoints. Kernel 3.10 lacks the functionfs AIO support, so `adbd` looped:
     `initializing functionfs` → `aio: got error submitting read: Invalid argument` → `closing functionfs transport`.
   - Fix: AOSP's built-in legacy fallback property **`sys.usb.ffs.aio_compat=true`** (in `system.prop`).

2. **Upside-down screen in Pie**
   - Pie removed `ro.sf.hwrotation` from `SurfaceFlinger` (it now reads `primaryDisplayOrientation` from
     `ISurfaceFlingerConfigs` configstore, which our device does not populate).
   - Fix: read `ro.sf.hwrotation` in the `SurfaceFlinger` constructor and map it onto the stock
     `SurfaceFlinger::primaryDisplayOrientation` variable, so both GPU and HWC composition paths honor it
     (`frameworks/native` patch).

3. **Camera (three separate blockers)**
   - **`libynoise.so` has text relocations**: bionic in Pie rejects `DT_TEXTREL` for `target_sdk_version >= 23`.
     Fix: enable `enable.target.sdk.version = true` in `ld.config.legacy.txt` and install
     `/system/bin/.version` containing `22` via a prebuilt module (`LOCAL_MODULE_STEM := .version` — note
     `PRODUCT_COPY_FILES` and `LOCAL_MODULE_FILENAME` do not install dotfiles in this build system).
     Java apps are unaffected (ART sets per-app target SDK at runtime).
   - **`dequeue_buffer error` in `allocatePreviewMemFromGraphics`**: the camera HAL requests gralloc usage
     `0x24000130`, and Pie's `Gralloc2::Mapper::validateBufferDescriptorInfo` rejects bit `0x04000000` with
     `BAD_VALUE` (the check did not exist in 15.1). Fix: allow `0x04000000ULL` in `getValid10UsageBits()`
     (`frameworks/native/libs/ui/Gralloc2.cpp`).
   - **"Insert an SD card before using the camera" toast and disabled shutter button**: `Camera2` checks
     `dir.canWrite()` on `/sdcard/DCIM/Camera`, got `false` and called `setDisableAllUserInteractions(true)`.
     Cause: Pie's `/system/bin/sdcard` creates the `read`/`write` runtime views by **bind-mounting and remounting**
     `default`, expecting `MS_REMOUNT` to change per-mount `gid`/`mask`. Kernel 3.10 has no `vfsmount`-aware
     `remount_fs` for `sdcardfs`, so all three views kept `default`'s `gid=sdcard_rw` and `mask=6` (`0771`),
     while apps in Pie no longer receive the `sdcard_rw` GID. Fix: in `sdcard.cpp` mount `read` and `write`
     views **directly with `sdcardfs_setup(source_path, ...)`** so each gets its own `gid=everybody` / `mask`.
   - Also present from our 15.1 work: binary gralloc `base` offset patch (`32 -> 48`) on `camera.sc8830.so`,
     `libatomicshim.so` preloaded into `cameraserver` (`frameworks/av` + device patches), legacy HIDL camera
     provider (`2.4` passthrough `legacy/0`).

4. **Wi-Fi fails with `Failed to open socket to set up/down state (Permission denied)`**
   - On kernel 3.10 `android.hardware.wifi@1.0-service` (`user wifi` + `capabilities ...`) ends up with
     `CapEff=0` after `execve` and cannot bring up `wlan0`. Fix: run `vendor.wifi_hal_legacy` as **`user root`**
     (`hardware/interfaces/wifi/1.2/default/android.hardware.wifi@1.0-service.rc`). AppOps `*ERROR_NOT_SUPPORTED*`
     warnings for link-layer stats/powersave on `sprdwl` are expected and harmless.

5. **Build / bring-up compatibility fixes for Pie clang-4691093 & Soong/kati**
   - `bionic`: guard `binder_fd_array_object` `pad` member with `#ifndef BINDER_IPC_32BIT` (Pie builds
     `libbinder`/`libhwbinder` with `BINDER_IPC_32BIT=1` on 32-bit targets).
   - `build/soong`: add `hardware/sprd/` to `WarningAllowedProjects` so Pie does not force `-Wall -Werror`.
   - `hardware/sprd`: `-Wno-error` for legacy C modules; `O_TMPFILE` in legacy kernel headers (`libion_sprd`/`gralloc`
     otherwise break against bionic `O_TMPFILE`); `wpa_supplicant_8_lib` pointer-sign / `hwaddr_aton` fixes;
     earlier port commits (gralloc ION / zero-copy fb scanout, Wi-Fi HAL, `degas-mkbootimg` fixes).
   - `device/samsung/gtexslte`: rename product makefile to `lineage_gtexslte.mk` (Pie product config lookup),
     replace `ANDROID_BUILD_TOP`, clean minimal sepolicy dir (permissive SELinux), HWC2 passthrough service
     and mapper entries, legacy camera provider packages, minimal `keylayout` kept with `VIRTUAL` touchkeys.
   - `kernel/samsung/gtexslte`: `CONFIG_SW_SYNC=y` for Pie `libsync` (legacy fence ioctl path).

## Source patches and reproduction

Directory layout mirrors `lineage-15.1/`:

- `patches/manifest.json` — 12 repositories with exact upstream `base` commits and patch counts
- `patches/apply_patches.sh` — applies all series onto a synced LineageOS 16.0 tree (`git fetch` + `git am`),
  including binary git diffs (`format-patch --binary`, used for `camera.sc8830.so`)
- `local_manifests/gtexslte.xml` — `repo` local manifest pinning the 4 `smt285/*` trees to their upstream bases
- `scripts/build_bacon.sh` — `soong_ui.bash --make-mode` full build (`bacon`), including the `mkbootimg` workaround
- `scripts/make_nocheck.py` — strips `assert(getprop(...))` and META-INF signature files for TWRP 3.0.2

Steps on a build machine (Ubuntu 20.04, Java 8, Python 2 + Python 3):

```bash
repo init -u https://github.com/LineageOS/android.git -b lineage-16.0
# copy local_manifests/gtexslte.xml into .repo/local_manifests/gtexslte.xml
repo sync -c -j$(nproc) --no-tags --no-clone-bundle

# do NOT run repo sync after applying patches (it would reset the local commits)
./lineage-16.0/patches/apply_patches.sh /path/to/lineage16 /path/to/lineage15
./lineage-16.0/scripts/build_bacon.sh /path/to/lineage16 /path/to/ccache
sudo python3 ./lineage-16.0/scripts/make_nocheck.py \
  /path/to/lineage16/out/target/product/gtexslte/lineage-16.0-*-UNOFFICIAL-gtexslte.zip
```

Notes:

- `external/chromium-webview/prebuilt/arm/webview.apk` was a 133-byte Git LFS pointer on our 16.0 checkout;
  we copied the real ~90 MB arm APK from our 15.1 tree (pass that tree as the 2nd arg to `apply_patches.sh`).
- `ALLOW_MISSING_DEPENDENCIES=true` is required; an empty `cts/apps/CameraITS` directory placeholder was
  used on our host. `prebuilts/misc` `androidx-test` bp is disabled by patch (unneeded test deps).

## Flashing on our test tablet (no wipe data from 15.1 v31)

1. Make a backup in TWRP (at minimum `boot` and `system` — on our tablet gzipped images were saved to
   `/data/media/0/backup_v31_*.img.gz` and verified with `gzip -t`).
2. Boot into TWRP 3.0.2, copy the `-nocheck.zip` to `/data/media/0/` (`adb push ... /data/media/0/`).
3. `twrp wipe cache` and `twrp install /data/media/0/<package>.zip` (look for `result was [1.000000]`).
4. Reboot to system; USB ADB should come up on its own once `sys.usb.ffs.aio_compat=true` is in `build.prop`.
