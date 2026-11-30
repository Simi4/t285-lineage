#!/bin/bash
# Patches applied on top of the synced tree (runs inside the build container, idempotent).
#   - smt285's framework patches (external/android_patches)
#   - small build fix in system/bt
#   - binary fix for the prebuilt camera HAL (camfix/patch-camera-hal.py)
# Device, kernel and app changes live in the t-shock device/kernel forks, not here.
set -u
cd "${SRC:-/src}"
KIT=${KIT:-/kit}
GIT_ID=(-c user.name=t285-build -c user.email=t285-build@localhost)

declare -A MAP=(
  [android_bionic.patch]=bionic        [android_build.patch]=build
  [external_icu.patch]=external/icu    [frameworks_av.patch]=frameworks/av
  [frameworks_native.patch]=frameworks/native
  [system_core.patch]=system/core      [system_sepolicy.patch]=system/sepolicy
  # hardware_libhardware.patch intentionally NOT applied: it rewrites the BT HAL headers for
  # jedld's old source BT stack. This tree installs the prebuilt BT stack (vendor
  # Bluetooth-Prebuilt + bluetooth.default.so override the source ones), and the patched
  # headers break compiling today's system/bt.
)
fail=0
for p in "${!MAP[@]}"; do
  proj=${MAP[$p]}; pf="$PWD/external/android_patches/$p"
  # system_sepolicy.patch is in `repo diff` format (paths prefixed with system/sepolicy/)
  P=-p1; [ "$p" = system_sepolicy.patch ] && P=-p3
  if git -C "$proj" apply $P --reverse --check "$pf" 2>/dev/null; then echo "= already applied: $p"; continue; fi
  if git -C "$proj" apply $P --check "$pf" 2>/dev/null; then
    git -C "$proj" apply $P --index "$pf" && git -C "$proj" "${GIT_ID[@]}" commit -qm "gtexslte: apply $p" \
      && echo "+ applied: $p"
  elif git -C "$proj" apply $P --3way "$pf"; then
    git -C "$proj" "${GIT_ID[@]}" commit -qam "gtexslte: apply $p (3way)" && echo "+ applied (3way): $p"
  else echo "!! FAILED: $p -> $proj"; fail=1; fi
done

# system/bt's debug-only test tools don't build against this tree; don't auto-build them in userdebug.
if grep -lq 'LOCAL_MODULE_TAGS *:= *debug' system/bt/test/*/Android.mk 2>/dev/null; then
  sed -i -E 's/^(LOCAL_MODULE_TAGS *:= *)debug( optional)?$/\1optional/' system/bt/test/*/Android.mk
  git -C system/bt "${GIT_ID[@]}" commit -qam "gtexslte: don't build BT test tools in userdebug" \
    && echo "+ system/bt test tools set to optional"
fi

# Camera: fix the prebuilt HAL's gralloc field offset (see camfix/README.md). Verifies md5s.
python3 "$KIT/camfix/patch-camera-hal.py" vendor/samsung/gtexslte/proprietary/lib/hw/camera.sc8830.so || fail=1

# TWRP builds (RECOVERY_VARIANT=twrp): healthd/charger must also see the TWRP minui headers
# (same fix as smt285/android_vendor_cm "fix RECOVERY_VARIANT var").
CH=vendor/cm/charger/Android.mk
if [ -f $CH ] && ! grep -q 'bootable/recovery-$(RECOVERY_VARIANT)' $CH; then
  sed -i 's#^    bootable/recovery$#    bootable/recovery \\\n    bootable/recovery-$(RECOVERY_VARIANT)#' $CH
  git -C vendor/cm "${GIT_ID[@]}" commit -qam "charger: include RECOVERY_VARIANT recovery headers" && echo "+ vendor/cm charger include for TWRP"
fi

exit $fail
