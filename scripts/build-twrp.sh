#!/bin/bash
# TWRP 3.1.1 recovery for SM-T285 -> /dist/twrp/ (recovery.img + Odin tar)
# Built in a separate out dir so the ROM build output is untouched.
set -eo pipefail
cd /src
export OUT_DIR=/src/out-twrp RECOVERY_VARIANT=twrp   # absolute: kernel.mk passes it to make -C kernel
set +u; source build/envsetup.sh
lunch twrp_gtexslte-eng
OUT=$OUT_DIR/target/product/gtexslte
rm -f "$OUT/recovery.img"
mka -j"${JOBS:-10}" recoveryimage
D=/dist/twrp; rm -rf "$D"; mkdir -p "$D"
V=$(sed -n 's/.*TW_MAIN_VERSION_STR *"\(.*\)".*/\1/p' bootable/recovery-twrp/variables.h)
NAME="twrp-$V-$(date +%Y%m%d)-gtexslte"
cp "$OUT/recovery.img" "$D/$NAME.img"
( cd "$OUT" && tar -H ustar -c recovery.img > "$D/$NAME.tar" )
( cd "$D" && md5sum -t "$NAME.tar" >> "$NAME.tar" && mv "$NAME.tar" "$NAME.tar.md5" && sha256sum "$NAME.img" "$NAME.tar.md5" > SHA256SUMS )
ls -la "$D"
