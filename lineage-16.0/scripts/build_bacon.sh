#!/usr/bin/env bash
# Direct soong build of the full LineageOS 16.0 package for gtexslte.
# Usage: ./build_bacon.sh [source_dir] [ccache_dir]
# Adjust DOCKER_IMAGE and paths to your build environment.
set -euo pipefail

SRC="${1:-/home/max/android/lineage16}"
CCACHE="${2:-/home/max/android/ccache16}"
IMAGE="${DOCKER_IMAGE:-gtexslte-builder}"

docker run --rm \
  -v "$SRC:/home/android/lineage" \
  -v "$CCACHE:/home/android/ccache" \
  -w /home/android/lineage \
  -e USE_CCACHE=1 -e CCACHE_DIR=/home/android/ccache -e LC_ALL=C \
  "$IMAGE" /bin/bash -c "
    git config --global --add safe.directory '*'
    /home/android/bin/python_switch 2 >/dev/null 2>&1 || true
    source /home/android/lineage/build/envsetup.sh >/dev/null
    lunch lineage_gtexslte-userdebug >/dev/null
    export BUILD_NUMBER=16
    export ALLOW_MISSING_DEPENDENCIES=true
    mkdir -p out/host/linux-x86/bin
    cp -f system/core/mkbootimg/mkbootimg out/host/linux-x86/bin/mkbootimg
    chmod 755 out/host/linux-x86/bin/mkbootimg
    build/soong/soong_ui.bash --make-mode -j24 -k 0 bacon
  "
