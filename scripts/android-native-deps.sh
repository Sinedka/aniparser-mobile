#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export ANDROID_NDK_HOME="${ANDROID_NDK_ROOT:?Enter nix develop first}"
# OpenSSL inherits these variables and otherwise invokes the Nix host GCC.
unset CC CXX AR LD RANLIB STRIP
export PATH="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/linux-x86_64/bin:$PATH"
for triplet in "${@:-arm64-android}"; do
  case "$triplet" in arm64-android|x64-android) ;; *) exit 2 ;; esac
  mkdir -p "$PWD/out/vcpkg/$triplet" "$PWD/out/buildtrees/$triplet" "$PWD/out/packages/$triplet" "$PWD/out/downloads"
  vcpkg install --triplet "$triplet" --x-manifest-root="$PWD/native" \
    --x-install-root="$PWD/out/vcpkg/$triplet" --x-buildtrees-root="$PWD/out/buildtrees/$triplet" \
    --x-packages-root="$PWD/out/packages/$triplet" --downloads-root="$PWD/out/downloads"
done
./scripts/android-ffmpeg.sh "$@"
./scripts/android-ytdlp.sh "$@"
