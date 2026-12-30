#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

version=8.1.3
checksum=7138d28c96d9d3e3af4ee3d8cad72741f8ffb40da90c1112235dea3ecd3178a3
output="$PWD/out/android-ffmpeg"
archive="$PWD/out/downloads/ffmpeg-$version.tar.xz"
llvm="${ANDROID_NDK_ROOT:?Enter nix develop first}/toolchains/llvm/prebuilt/linux-x86_64/bin"
mkdir -p "$output" "$(dirname "$archive")"
if [[ ! -f "$archive" ]]; then
  curl --fail --location --retry 3 "https://ffmpeg.org/releases/ffmpeg-$version.tar.xz" -o "$archive.tmp"
  mv "$archive.tmp" "$archive"
fi
printf '%s  %s\n' "$checksum" "$archive" | sha256sum --check --status

if [[ ! -f "$output/ffmpeg-$version/.aniparser-source" ||
      "$PWD/native/ffmpeg/abort-on-hls-error.patch" -nt "$output/ffmpeg-$version/.aniparser-source" ||
      "$PWD/native/ffmpeg/verify-tls.patch" -nt "$output/ffmpeg-$version/.aniparser-source" ]]; then
  tar -xJf "$archive" -C "$output"
  patch -d "$output/ffmpeg-$version" -p1 < native/ffmpeg/abort-on-hls-error.patch
  patch -d "$output/ffmpeg-$version" -p1 < native/ffmpeg/verify-tls.patch
  touch "$output/ffmpeg-$version/.aniparser-source"
fi
source_dir="$output/ffmpeg-$version"

for triplet in "${@:-arm64-android}"; do
  case "$triplet" in
    arm64-android) abi=arm64-v8a; arch=aarch64; target=aarch64-linux-android ;;
    x64-android) abi=x86_64; arch=x86_64; target=x86_64-linux-android ;;
    *) exit 2 ;;
  esac
  deps="$PWD/out/vcpkg/$triplet/$triplet"
  build="$output/build/$abi"
  dest="$output/jniLibs/$abi"
  mkdir -p "$build" "$dest"
  (
    cd "$build"
    # Use vcpkg's Android OpenSSL and zlib. Ignore host pkg-config modules.
    export PKG_CONFIG_PATH= PKG_CONFIG_LIBDIR="$deps/lib/pkgconfig"
    "$source_dir/configure" \
      --target-os=android --arch="$arch" --enable-cross-compile \
      --cc="$llvm/${target}28-clang" --ld="$llvm/${target}28-clang" \
      --ar="$llvm/llvm-ar" --nm="$llvm/llvm-nm" --ranlib="$llvm/llvm-ranlib" \
      --strip="$llvm/llvm-strip" --disable-x86asm --disable-debug \
      --disable-autodetect --enable-openssl --enable-zlib \
      --pkg-config="$(command -v pkg-config)" --pkg-config-flags=--static \
      --disable-doc --disable-ffplay --disable-avdevice \
      --disable-everything --enable-ffmpeg --enable-ffprobe --enable-network \
      --enable-protocol=file,http,https,tcp,tls,udp,crypto \
      --enable-demuxer=hls,mov,mpegts,matroska,aac,mp3 \
      --enable-muxer=mp4,matroska \
      --enable-decoder=h264,hevc,av1,vp9,aac,aac_latm,mp3,opus,ac3,eac3 \
      --enable-parser=h264,hevc,av1,vp9,aac,aac_latm,mpegaudio,opus,ac3 \
      --enable-bsf=aac_adtstoasc,extract_extradata \
      --extra-ldflags='-Wl,-z,max-page-size=16384'
    make -j"${ANIPARSER_BUILD_JOBS:-4}" ffmpeg ffprobe
    install -m 755 ffmpeg "$dest/libaniparser_ffmpeg.so"
    install -m 755 ffprobe "$dest/libaniparser_ffprobe.so"
  )
done
