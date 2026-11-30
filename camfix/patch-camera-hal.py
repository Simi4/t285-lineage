#!/usr/bin/env python3
"""Fix the SM-T285 prebuilt camera HAL (camera.sc8830.so from smt285/vendor_samsung_gtexslte).

The blob was compiled against an older gralloc private_handle_t where `base` sat at offset 32;
the gralloc built from hardware/sprd has width/height/format/stride there and `base` at 48.
The HAL therefore read `width` (0x400) as the preview buffer address and face detection crashed
(SIGSEGV in prev_assist_th) about a second after the camera opened.

This rewrites 7 Thumb `ldr rX, [rH, #32]` loads to `[rH, #48]`. It only touches a file whose
md5 matches the known original, and checks the result. Idempotent.

usage: patch-camera-hal.py path/to/camera.sc8830.so
"""
import hashlib, sys

ORIG_MD5 = "183646fce04aa8b769390cf3d36c7203"
PATCHED_MD5 = "02a5f706a0fefaf77412cd9fb271abcc"
# file offset (== vaddr for this .so) : original Thumb halfword
SITES = {0x2ee06: 0x6a2a, 0x2ee4e: 0x6a2b, 0x2ee60: 0x6a28, 0x2ee6e: 0x6a29,   # allocatePreviewMemFromGraphics
         0x305a6: 0x6a33, 0x305f6: 0x6a31, 0x30600: 0x6a32}                   # allocatePreviewMemByGraphics

path = sys.argv[1]
data = bytearray(open(path, "rb").read())
md5 = hashlib.md5(data).hexdigest()
if md5 == PATCHED_MD5:
    print("camera HAL already patched"); sys.exit(0)
if md5 != ORIG_MD5:
    sys.exit(f"unexpected camera HAL (md5 {md5}); refusing to patch")
for off, ins in SITES.items():
    cur = data[off] | data[off + 1] << 8
    assert cur == ins, (hex(off), hex(cur))
    new = ins + 0x100                      # imm5 8 -> 12 : #32 -> #48
    data[off], data[off + 1] = new & 0xFF, new >> 8
assert hashlib.md5(data).hexdigest() == PATCHED_MD5
open(path, "wb").write(data)
print("camera HAL patched (7 loads: gralloc base offset 32 -> 48)")
