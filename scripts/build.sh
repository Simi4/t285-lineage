#!/bin/bash
# LineageOS 14.1 build for SM-T285 -> /dist/<tag>/ (Odin tar + images + TWRP zip)
# usage: build.sh [tag]   e.g. build.sh cve-kernel | build.sh orig-kernel
set -eo pipefail
TAG=${1:-$(git -C /src/kernel/samsung/gtexslte rev-parse --abbrev-ref HEAD)}
KIT=${KIT:-/kit}
cd /src
ccache -M 40G >/dev/null

# Private release keys: <kit>/keys/{releasekey,platform,shared,media,cyngn-app,cyngn-priv-app}.{pk8,x509.pem}
# The device tree signs with vendor/t285-keys when it exists, else with the public test-keys.
if [ -f "$KIT/keys/releasekey.x509.pem" ]; then ln -sfn "$KIT/keys" vendor/t285-keys; KEYS=dev-keys   # Android 7 tags builds signed with own keys "dev-keys"
  # sepolicy keys.conf maps @RELEASE to $DEFAULT_SYSTEM_DEV_CERTIFICATE/testkey: same cert as releasekey
  for e in pk8 x509.pem; do [ -e "$KIT/keys/testkey.$e" ] || ln -s "releasekey.$e" "$KIT/keys/testkey.$e"; done
else rm -f vendor/t285-keys; KEYS=test-keys; fi
echo "== signing: $KEYS ($( [ $KEYS = dev-keys ] && echo private keys || echo PUBLIC AOSP test-keys))"

set +u; source build/envsetup.sh
export LOS=true            # device tree: LineageOS flavour (not diOS / /e/)
lunch lineage_gtexslte-userdebug
OUT=out/target/product/gtexslte
# kernel + its modules land in boot.img / system.img: always rebuild both together
rm -rf "$OUT/obj/KERNEL_OBJ" "$OUT/system/lib/modules" "$OUT/boot.img" "$OUT/system.img"
mkdir -p "$OUT/obj/KERNEL_OBJ"   # kernel.mk copies .additional_config here before its own mkdir rule
mka -k -j"${JOBS:-10}" bootimage systemimage
grep -q "ro.build.tags=$KEYS" "$OUT/system/build.prop" || { echo "!! build.prop is not $KEYS"; exit 1; }

D=/dist/$TAG; rm -rf "$D"; mkdir -p "$D"
NAME="lineage-14.1-$(date +%Y%m%d)-UNOFFICIAL-gtexslte-$TAG"
( cd "$OUT" && tar -H ustar -c boot.img system.img > "$D/$NAME.tar" )
( cd "$D" && md5sum -t "$NAME.tar" >> "$NAME.tar" && mv "$NAME.tar" "$NAME.tar.md5" )
cp "$OUT/boot.img" "$OUT/system.img" "$D/"
{ git -C kernel/samsung/gtexslte log -1 --format='kernel: %H %s'
  git -C device/samsung/gtexslte log -1 --format='device: %H %s'
  grep -E 'ro.build.(display.id|version.security_patch|date|tags)=' "$OUT/system/build.prop"; } > "$D/BUILDINFO.txt"
echo "== Odin package ready: $D/$NAME.tar.md5"
# TWRP-flashable zip is a bonus; don't fail the build over it
if mka -j"${JOBS:-10}" bacon; then
  for z in "$OUT"/lineage-14.1-*-gtexslte.zip; do cp "$z" "$D/$(basename "$z" .zip)-$TAG-TWRP.zip"; done
else echo "!! bacon (TWRP zip) failed - Odin package above is still valid"; fi
( cd "$D" && sha256sum *.tar.md5 *.zip boot.img system.img > SHA256SUMS )
ls -la "$D"
