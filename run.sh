#!/bin/bash
# Host wrapper for the SM-T285 LineageOS 14.1 build container.
#   ./run.sh image            build the container image
#   ./run.sh sync             repo init (pinned manifest, default.xml) + sync into ./src
#   ./run.sh patches          apply framework patches + camera HAL fix
#   ./run.sh build [tag]      full build -> dist/<tag>/ (boot.img, system.img, Odin tar, TWRP zip)
#   ./run.sh twrp             TWRP recovery -> dist/twrp/ (recovery.img, Odin tar)
#   ./run.sh exec 'CMD'       run a command in the container (cwd /src)
#   ./run.sh shell            interactive shell
#   ./run.sh usb 'CMD'        run CMD as root with USB access (heimdall), cwd dist/
set -e
cd "$(dirname "$0")"
ROOT=$PWD
IMG=t285-los14-builder

# Use the native docker engine; go through `sg docker` if this login session
# predates the docker group membership.
d() {
  if docker --context default info >/dev/null 2>&1; then
    docker --context default "$@"
  else
    sg docker -c "$(printf '%q ' docker --context default "$@")"
  fi
}
mkdir -p src dist
RUN=(run --rm -v "$ROOT:/kit" -v "$ROOT/src:/src" -v "$ROOT/scripts:/scripts:ro" -v "$ROOT/dist:/dist" -w /src)

case "$1" in
  image)   d build --build-arg UID="$(id -u)" --build-arg GID="$(id -g)" -t $IMG docker ;;
  sync)    d "${RUN[@]}" $IMG bash -c 'repo init -u /kit -b "$(git -C /kit rev-parse --abbrev-ref HEAD)" -m default.xml --depth=1 \
             && repo sync -c -j8 --no-tags --no-clone-bundle \
             && cd external/chromium-webview/prebuilt/arm && git lfs pull' ;;
  patches) d "${RUN[@]}" $IMG bash /scripts/apply-patches.sh ;;
  build)   shift; d "${RUN[@]}" -e JOBS="${JOBS:-10}" $IMG bash /scripts/build.sh "$@" ;;
  twrp)    d "${RUN[@]}" -e JOBS="${JOBS:-10}" $IMG bash /scripts/build-twrp.sh ;;
  exec)    shift; d "${RUN[@]}" $IMG bash -c "$*" ;;
  shell)   d "${RUN[@]}" -it $IMG bash ;;
  usb)     shift; d run --rm --privileged -v /dev/bus/usb:/dev/bus/usb -v "$ROOT/dist:/dist" -w /dist $IMG sudo bash -c "$*" ;;
  *) echo "usage: $0 image|sync|patches|build [tag]|twrp|exec 'CMD'|shell|usb 'CMD'"; exit 1 ;;
esac
