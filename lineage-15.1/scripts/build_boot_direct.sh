#!/bin/bash
set -e
echo '1' | sudo -S docker run --rm \
  -v /home/max/android/lineage15:/home/android/lineage \
  -v /home/max/android/ccache:/home/android/ccache \
  -v /home/max/android:/home/max/android \
  -w /home/android/lineage \
  -e USE_CCACHE=1 -e CCACHE_DIR=/home/android/ccache -e LC_ALL=C \
  gtexslte-builder /bin/bash -c "
    git config --global --add safe.directory '*'
    ln -sfn /home/android/lineage /home/android-work
    /home/android/bin/python_switch 2
    ccache -M 25G >/dev/null 2>&1 || true
    source /home/android/lineage/build/envsetup.sh >/dev/null
    cd /home/android/lineage
    lunch lineage_gtexslte-userdebug >/dev/null
    export BUILD_NUMBER=15
    prebuilts/build-tools/linux-x86/bin/ninja -f out/build-lineage_gtexslte.ninja -j24 bootimage
  "
