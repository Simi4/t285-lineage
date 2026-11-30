# Camera HAL fix (SM-T285)

**Symptom:** any camera app crashed ~1–2 s after opening (`SIGSEGV` in thread `prev_assist_th`,
`memcpy` from address `0x400`, inside `camera.sc8830.so` → `ipm_transfer_frame`).

**Cause:** the prebuilt `camera.sc8830.so` (smt285 vendor tree) was compiled against an older
gralloc `private_handle_t` in which `base` sits at offset 32, right after `size`. The gralloc
built from `hardware/sprd/gralloc/sc8830` has `width/height/format/stride` there and `base` at
offset 48. The HAL therefore used `width` (1024 = `0x400`) as the CPU address of every preview
buffer (`mPreviewHeapArray_vir[i] = 0x400` in logcat). Display worked (it uses the physical
address), but face detection copies the frame through the virtual address and crashed as soon as
the camera app enabled it.

**Fix:** [`patch-camera-hal.py`](patch-camera-hal.py) rewrites the 7 Thumb loads
`ldr rX, [rH, #32]` → `[rH, #48]` (`rH` = the gralloc handle) in
`allocatePreviewMemFromGraphics` (0x2ee06, 0x2ee4e, 0x2ee60, 0x2ee6e) and
`allocatePreviewMemByGraphics` (0x305a6, 0x305f6, 0x30600). It only patches a file whose md5 matches
the known original (`183646fc…`) and verifies the result (`02a5f706…`). `scripts/apply-patches.sh`
runs it on the synced vendor tree, so the Samsung binary itself is never redistributed here.

`phyaddr` is not read from the handle by this prebuilt (`displayOneFrame*` go through gralloc
`lock`/`unlock`), and `share_fd`/`size` offsets already match, so nothing else needs changing.

**Front camera:** AOSP Camera2's CaptureModule asks for camera2 characteristics, which on a HAL1
device require opening the camera; with the back camera open the front one reports
`CAMERA_IN_USE`, so the switch button disappears. The device tree therefore ships **Snap**
(Camera1 API) instead.
