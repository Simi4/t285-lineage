#!/usr/bin/env bash
# Apply the LineageOS 15.1 v31 (gtexslte) patch series onto a synced LineageOS 15.1 tree.
# Usage: ./apply_patches.sh /path/to/lineage15-source
set -euo pipefail

ROOT="${1:?Usage: $0 /path/to/lineage15-source}"
HERE="$(cd "$(dirname "$0")" && pwd)"

apply_series() {
    local name="$1" relpath="$2" url="$3" base="$4"
    local dest="$ROOT/$relpath"
    echo "=== $name ($relpath) ==="
    if [ ! -d "$dest/.git" ]; then
        mkdir -p "$dest"
        git -C "$dest" init -q
        git -C "$dest" remote add origin "$url"
    fi
    if [ -n "$(git -C "$dest" status --porcelain 2>/dev/null)" ]; then
        echo "ERROR: $dest has uncommitted changes; aborting." >&2
        exit 1
    fi
    git -C "$dest" fetch --depth=1 "$url" "$base"
    git -C "$dest" checkout -q -B gtexslte-v31 FETCH_HEAD
    git -C "$dest" -c user.name="gtexslte-port" -c user.email="port@localhost" am -q --keep-cr "$HERE/$name"/*.patch
    echo "Applied $(ls "$HERE/$name"/*.patch | wc -l) patches."
}

apply_series kernel_samsung_gtexslte kernel/samsung/gtexslte https://github.com/smt285/kernel_samsung_gtexslte f5ec431ee2969eda3df9eca0c722a12768ae88cf
apply_series device_samsung_gtexslte device/samsung/gtexslte https://github.com/smt285/device_samsung_gtexslte 041d21a87f9d30e435717d5d99df2e2f1cbf8c25
apply_series hardware_sprd hardware/sprd https://github.com/smt285/hardware_sprd 4b2822902786e9c901e51171fd95fb53010da5de
apply_series vendor_samsung_gtexslte vendor/samsung/gtexslte https://github.com/smt285/vendor_samsung_gtexslte 072f20caed4b26e596e3c0688bd1bddef3b2d8dd
apply_series frameworks_av frameworks/av https://github.com/LineageOS/android_frameworks_av a7fa27a170d299fd177a30d2fe970295d68ed706
apply_series build_make build/make https://github.com/LineageOS/android_build 6f55816a6c1e1bc79a27c616601d6dcac69376dc
apply_series frameworks_opt_net_wifi frameworks/opt/net/wifi https://github.com/LineageOS/android_frameworks_opt_net_wifi 91b3cd32165f74db0c4f39134a65b1eb2a4cda41
apply_series system_libhwbinder system/libhwbinder https://github.com/LineageOS/android_system_libhwbinder 8c0b7c022e68d5df302c4b90959824572245f387
apply_series vendor_lineage vendor/lineage https://github.com/LineageOS/android_vendor_lineage 921feb7d99058da0ef17a5c2361fa91a6b87b488
echo "All v31 patch series applied cleanly."
