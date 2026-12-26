# LineageOS 15.1 (Android 8.1) for the Galaxy Tab A 7.0 LTE 2016 — SM-T285 (`gtexslte`)

Unofficial **LineageOS 15.1 (Android 8.1 Oreo)** port for the **SM-T285** (`gtexslte`), version **v31**.
Built on top of the smt285 `lineage-15.1` bring-up trees with heavy device-specific fixes, kernel/gralloc
work, a custom **zero-copy display scanout** path and a **working Camera1 HAL** camera setup.

> **Status: experimental / community preview.** Tested on one SM-T285 unit.
> This is a separate line from the 14.1 builds in the parent directory of this repository.

## Download

- Releases page: https://github.com/Simi4/t285-lineage/releases (tag `lineage-15.1-v31`)
- Package for **v31**: `lineage-15.1-v31-gtexslte-nocheck.zip` (350,289,614 bytes ≈ 334 MiB)
- MD5: `6fd8493a774a1b68eefa309f55738e4b`
- v30 (previous release, no camera fix): tag `lineage-15.1-v30`, MD5 `870d5cf783870df08a99e916971b19f0`
- The `-nocheck` zip has the device assert removed from `updater-script` and OTA signature metadata removed,
  so TWRP 3.0.x installs it without signature/device checks.

## What works (tested on hardware)

- Boots to UI (`sys.boot_completed=1`), reboot / sleep / wake cycle via power key works without hangs
- Display, touchscreen and hardware buttons (Back, Recents) — screen-off / keyguard wake verified
- Wi-Fi (SC2341 / Marlin via patched `hardware/sprd` Wi-Fi HAL and HIDL `libwifi_hal`)
- Audio playback (music, speaker) and AudioFX without crashes
- **Cameras: both camera devices detected by the system; back camera (S5K4ECGX, ~5 MP) verified with live preview and full-resolution JPEG photo saving** (installed via the zip itself, no post-flash hacks)
- USB / ADB

## Not tested / out of scope in this port

- **LTE / modem / SIM / calls / SMS and Bluetooth** were **not tested** — the build was tuned for Wi-Fi use.
- Camera video recording, front-camera switching in the stock `Camera2` app and other camera sensors
  modes beyond live preview / still photo are not verified.
- **GPS** is untested and its HAL currently fails to load (`gps.default.so` references missing legacy symbol
  `androidGetTid`). Sensors/accelerometer are not part of the verified list above.

## Highlights of v30

### 1. Zero-copy display scanout

Stock 15.1 composition on this device copied every composed frame with CPU `memcpy` from SurfaceFlinger's
framebuffer target into the legacy `fb0` buffer (`fb_post`). `memcpy` alone accounted for **~60%** of
SurfaceFlinger main-thread samples.

How v30 works instead:

- Reserves **16 MiB** of physical RAM at `0x9FE00000` (`memblock_reserve`) and registers an extra cached
  **ION carveout heap** `ion_heap_carveout_fb` (heap mask `1 << 4`).
- `gralloc.sc8830` allocates `FBTarget` buffers (`GRALLOC_USAGE_HW_FB`) from that pool with
  `ION_FLAG_CACHED | ION_FLAG_CACHED_NEEDS_SYNC` (pool fits 4 slots of 4,096,000 bytes; SurfaceFlinger uses 3).
  The physical address is resolved once at allocation via `ION_IOC_CUSTOM` / `ION_SPRD_CUSTOM_PHYS`.
- In `fb_post`, instead of `memcpy`, gralloc calls ioctl **`SPRD_FB_SET_DIRECT_ADDR`** with `{phys, size}` and
  returns. The `sprdfb` kernel driver validates that the buffer lies inside the carveout pool and runs the
  normal panel `refresh()` path: vsync wait (`dispc_sync`), cache maintenance
  (`clean_dcache_area` + `outer_clean_range`), then programs `DISPC_OSD_BASE_ADDR`.
- Legacy paths (`FBIOPAN_DISPLAY` / pan display) clear `dev->direct_base` and fall back to the stock copy path
  automatically; allocation also falls back to `ION_HEAP_ID_MASK_SYSTEM` if the carveout pool is exhausted.

Measured before → after on the same scroll benchmark (Settings app list, `interactive` governor tuned in both):

| Metric | Before zero-copy | v30 zero-copy |
|---|---:|---:|
| Frame interval median (`FrameCompleted` delta p50) | 37.96 ms | **22.83 ms** |
| Frame interval p90 | 43.40 ms | **27.13 ms** |
| Share of intervals > 25 ms | 98.32% | **19.33%** |
| Share of intervals > 33 ms (visible stutter) | 90.76% | **0.84%** |
| Draw duration (`IssueDrawCommandsStart` → `SwapBuffers`) p50 | 31.66 ms | **12.01 ms** |
| `DequeueBufferDuration` p50 | 23.27 ms | **1.10 ms** |
| SurfaceFlinger CPU during scroll (% of 1 core) | 80.6% | **48.9%** |
| `memcpy` share of SF main-thread `simpleperf` samples | 59.78% | **2.17%** |

### 2. CPU governor & memory tuning

- `interactive` governor tuned in `init.gtexslte_base.rc`: `timer_rate=20000`, `min_sample_time=20000`,
  `target_loads=80`, `go_hispeed_load=65`, `above_hispeed_delay=0` (stock hotplug left enabled).
- **VNSWAP / sswap** swap (~786 MB) is used; the dead stock `zram` service is removed from `init.sc8830.rc`.
- Wi-Fi Direct / Miracast disabled in overlays and `wpa_supplicant.conf` to prevent `p2p0` breaking Wi-Fi
  on Marlin and `WifiP2pService` NPEs in `system_server`.
- MediaCodec service pointed at the Oreo `omx@1.0` HAL binary so `media.codec` registers properly.

### 3. SELinux and boot notes

- **SELinux is Permissive** (set on kernel command line; `getenforce` returns `Permissive`).
- Because of this, the boot logo shows red text **`kernel is not seandroid enforcing`** — this is expected
  on this port and does not block boot.
- `userdebug` build, build number `15`.

### 4. Working camera (new in v31)

The stock prebuilt Spreadtrum `camera.sc8830.so` is a Camera1 HAL blob that was never wired up in the 15.1
device tree. v31 integrates it end-to-end:

- Uses LineageOS's legacy Camera1 passthrough stack: `android.hardware.camera.provider@2.4-impl-legacy` and
  `camera.device@1.0-impl-legacy` (module names fixed from old `.legacy` entries in `PRODUCT_PACKAGES`),
  with an `android.hardware.camera.provider` 2.4 `passthrough` entry for `legacy/0` in VINTF `manifest.xml`.
- Applies the known binary `camfix` patch to `camera.sc8830.so` (7 Thumb `ldr` instructions moving gralloc
  `private_handle_t` `base` offset from 32 to 48 to match our `hardware/sprd` gralloc layout).
- Adds a tiny `libatomicshim.so` (prebuilt in `device/.../libs/prebuilt`, source alongside) exporting legacy
  `android_atomic_*` symbols (`__atomic` builtins) needed by `libmemoryheapion.so` but removed from Oreo's
  `libcutils.so`, preloaded into `cameraserver` via `setenv LD_PRELOAD` in `cameraserver.rc`.

## Installation (TWRP)

1. Charge the battery and back up your files. Have **TWRP** installed (e.g. via Odin or Heimdall).
2. Boot into TWRP and copy `lineage-15.1-v31-gtexslte-nocheck.zip` to internal storage (MTP or
   `adb push`; a microSD card is not required).
3. In **Wipe → Advanced Wipe** select **Data, Cache, Dalvik**.
   Do **not** run *Format Data* unless you want to erase files in internal storage.
4. **Install** → select `lineage-15.1-v31-gtexslte-nocheck.zip` → swipe to confirm.
   (If TWRP prints `E:unknown command [log]` — that is a harmless TWRP 3.0 script quirk; the script finishes
   with `script succeeded: result was [1.000000]`.)
5. Reboot to System. First boot takes a couple of minutes.

**GApps:** not included. If you want Google apps, flash an **ARM / Android 8.1 / pico or nano** package
in TWRP before the first boot of the ROM. Keep in mind the tablet only has **1 GB RAM**.

**Updating from v30:** tested via TWRP directly over v30 **without wiping Data** (same build keys). If you
notice odd behavior, wipe Cache and Dalvik in TWRP.

Coming from LineageOS 14.1, stock, or another ROM requires a full data wipe. To return to 14.1 / stock,
flash your previous build via TWRP or stock firmware via Odin.

> First camera app launch: Android shows runtime permission dialogs (camera / location). Preview may stay
> black or paused until you answer them — grant permissions and let the app reopen.

## Source code & patches

This repository carries **all source modifications** of this build (v31, verified applied byte-for-byte)
as `git format-patch --binary` series under `lineage-15.1/patches/` (GPL kernel source included). No extra
GitHub forks are needed to rebuild it.

Base branches are LineageOS `lineage-15.1` plus `smt285` device/kernel/hardware branches:

| Directory | Repo | Base commit | Patches |
|---|---|---|---:|
| `kernel/samsung/gtexslte` | `smt285/kernel_samsung_gtexslte` | `f5ec431ee2969eda3df9eca0c722a12768ae88cf` | 72 |
| `device/samsung/gtexslte` | `smt285/device_samsung_gtexslte` | `041d21a87f9d30e435717d5d99df2e2f1cbf8c25` | 28 |
| `hardware/sprd` | `smt285/hardware_sprd` | `4b2822902786e9c901e51171fd95fb53010da5de` | 14 |
| `vendor/samsung/gtexslte` | `smt285/vendor_samsung_gtexslte` | `072f20caed4b26e596e3c0688bd1bddef3b2d8dd` | 2 |
| `build/make` | `LineageOS/android_build` | `6f55816a6c1e1bc79a27c616601d6dcac69376dc` | 1 |
| `frameworks/opt/net/wifi` | `LineageOS/android_frameworks_opt_net_wifi` | `91b3cd32165f74db0c4f39134a65b1eb2a4cda41` | 2 |
| `system/libhwbinder` | `LineageOS/android_system_libhwbinder` | `8c0b7c022e68d5df302c4b90959824572245f387` | 1 |
| `vendor/lineage` | `LineageOS/android_vendor_lineage` | `921feb7d99058da0ef17a5c2361fa91a6b87b488` | 1 |

Kernel version is **3.10.107**. Base `f5ec431` is a regular public commit in `smt285/kernel_samsung_gtexslte`
(the point where our local branch snapshot started). The small LineageOS core patches only fix
`LINEAGE_SRC_API_DIR` / Lineage SDK lookup for this branch and binder 32-bit fd_array struct layout.

## Building from source

1. Sync LineageOS 15.1 (`repo init -u https://github.com/LineageOS/android.git -b lineage-15.1`) with the
   `smt285` local manifest replacements for the four `smt285` projects above (or run the script on a clean
   folder — it clones the 8 affected repos itself).
2. Apply all patches:
   ```sh
   cd lineage-15.1/patches
   ./apply_patches.sh /path/to/lineage15-source
   ```
3. Ensure proprietary blobs from `vendor/samsung/gtexslte` are in place (see smt285's tree for the blob
   source). The build uses prebuilt `dt.img` from the device tree and builds `boot.img` from kernel source.
4. Build inside a Linux Docker environment with Python 2 + Java 8 (Ubuntu 16.04/18.04 era toolchain for
   Oreo). Reference helper scripts used for this release are in `lineage-15.1/scripts/`:
   - `build_boot_direct.sh` — builds `bootimage` via pre-generated `out/build-lineage_gtexslte.ninja`
     (~1.5 min incremental). Using ninja directly avoids re-running kati/Make regeneration, which is
     slow or brittle in this tree.
   - `build_bacon_direct.sh` — runs `ninja ... bacon` to produce the OTA zip
     (`out/target/product/gtexslte/lineage-15.1-*-gtexslte.zip`).
   - `make_nocheck.py` — strips signature files and `assert(getprop(...))` device asserts from the zip to
     produce `-nocheck.zip` for TWRP 3.0.x.

   Adjust the hardcoded paths (`/home/max/android/lineage15`, docker image `gtexslte-builder`) inside
   those scripts to match your environment.

## Credits

- **jedld** (Joseph Emmanuel Dayo) and **smt285** (steadfasterX) — original SM-T285 bring-up, kernel/device/vendor trees.
- **t-shock** — `t285-lineage` build kit, kernel 3.10.107 + CVE backports basis.
- **LineageOS** — LineageOS 15.1 sources.
