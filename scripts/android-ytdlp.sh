#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

python_version=3.14.11
ytdlp_version=2026.10.26
output="$PWD/out/android-ytdlp"
downloads="$PWD/out/downloads"
llvm="${ANDROID_NDK_ROOT:?Enter nix develop first}/toolchains/llvm/prebuilt/linux-x86_64/bin"
mkdir -p "$output/assets/aniparser-python" "$downloads"

download_verified() {
  local url="$1" digest="$2" file="$3"
  if [[ ! -f "$file" ]]; then
    curl --fail --location --retry 3 "$url" -o "$file.tmp"
    printf '%s  %s\n' "$digest" "$file.tmp" | sha256sum --check --status
    mv "$file.tmp" "$file"
  fi
  printf '%s  %s\n' "$digest" "$file" | sha256sum --check --status
}

wheel="$downloads/yt_dlp-$ytdlp_version-py3-none-any.whl"
download_verified \
  "https://files.pythonhosted.org/packages/7f/3d/16ea7d5638cf585991f2c5705e8083688dde633d32d0871f2404e0f4d827/${wheel##*/}" \
  a05c5b5d8562f7e8a62f5334348b406af4930d56d3a65f8021d14af0e22339ae "$wheel"

for triplet in "${@:-arm64-android}"; do
  case "$triplet" in
    arm64-android)
      abi=arm64-v8a
      arch=aarch64
      digest=7d4ee7897a964d7045a4f0938d19491583a5e747165d69ad25dfa038189e8ab4
      ;;
    x64-android)
      abi=x86_64
      arch=x86_64
      digest=01b813a6500a0408a5294883dec293ccd8aff1c8a906e4701aa097176c4b0cd0
      ;;
    *) exit 2 ;;
  esac
  archive="$downloads/python-$python_version-$arch-linux-android.tar.gz"
  download_verified "https://www.python.org/ftp/python/$python_version/${archive##*/}" "$digest" "$archive"

  work=$(mktemp -d "$output/$abi.XXXXXX")
  trap 'rm -rf "$work"' EXIT
  tar -xzf "$archive" -C "$work" ./prefix/lib ./prefix/include
  prefix="$work/prefix"
  dest="$output/jniLibs/$abi"
  mkdir -p "$dest" "$work/runtime/lib"
  for library in "$prefix"/lib/libpython3.14.so "$prefix"/lib/lib*_python.so; do
    install -m 755 "$library" "$dest/"
  done
  "$llvm/$arch-linux-android28-clang" -I"$prefix/include/python3.14" \
    -L"$dest" -Wl,-rpath,'$ORIGIN' -Wl,-z,max-page-size=16384 \
    "$PWD/native/android_ytdlp.c" -lpython3.14 -o "$dest/libaniparser_ytdlp.so"

  mv "$prefix/lib/python3.14" "$work/runtime/lib/"
  install -m 644 native/aniparser_download.py "$work/runtime/lib/python3.14/"
  install -m 644 "$wheel" "$work/runtime/yt-dlp.whl"
  runtime="$output/assets/aniparser-python/$abi"
  # A separate version key lets the app extract each updated payload atomically.
  launcher_hash=$(sha256sum native/aniparser_download.py | cut -c1-12)
  printf '%s-%s-%s\n' "$python_version" "$ytdlp_version" "$launcher_hash" > "$runtime.version"
  (
    cd "$work/runtime"
    zip -qr "$runtime.tmp.zip" lib yt-dlp.whl -x '*/__pycache__/*' '*/python3.14/test/*' '*/ensurepip/_bundled/*'
  )
  mv "$runtime.tmp.zip" "$runtime.zip"
  rm -rf "$work"
  trap - EXIT
done
