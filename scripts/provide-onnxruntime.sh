#!/usr/bin/env bash
# Pre-stage ONNX Runtime 1.22.0 where the build expects it.
#
# Since 2026-11-17 github.com/microsoft/onnxruntime (and its release downloads)
# returns 404, so flutter_onnxruntime's CMake download and our Windows GPU
# override both fail and the native builds stop. NuGet still serves the same
# release: the GPU DLL in Microsoft.ML.OnnxRuntime.Gpu.Windows 1.22.0 is
# byte-identical to the onnxruntime-win-x64-gpu-1.22.0.zip build we shipped
# before. This script lays the NuGet files out exactly like the old archives,
# so both CMake scripts find them and skip their own download.
#
# Usage: scripts/provide-onnxruntime.sh windows|linux
set -euo pipefail
# Without this a failure inside "$(fetch ...)", a wrong checksum included, is
# ignored and the script carries on.
shopt -s inherit_errexit

PLATFORM="${1:?usage: provide-onnxruntime.sh windows|linux}"
VERSION="1.22.0"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

CPU_PKG="microsoft.ml.onnxruntime"
CPU_SHA="d571e63a2329baacb713f441e65ad75284de354db6e1ac435fe4bebbb417986a"
GPU_PKG="microsoft.ml.onnxruntime.gpu.windows"
GPU_SHA="5496c77ed4ea1835caf27fe2f1cc3e52f68fc4a29c3dd84125b8e15c0e444daa"

fetch() { # name sha -> extracted dir
  local name="$1" sha="$2" file="$WORK/$1.nupkg"
  curl -fsSL --retry 3 -o "$file" \
    "https://api.nuget.org/v3-flatcontainer/$name/$VERSION/$name.$VERSION.nupkg"
  echo "$sha  $file" | sha256sum -c - >&2
  mkdir -p "$WORK/$name"
  if command -v unzip >/dev/null; then
    unzip -q -o "$file" -d "$WORK/$name"
  else
    # GitHub's Windows image has had no unzip since December 2026. The tar that
    # comes with Windows reads zip files; Git Bash's own tar does not.
    "$(cygpath -u "$SYSTEMROOT")/System32/tar.exe" \
      -xf "$(cygpath -w "$file")" -C "$(cygpath -w "$WORK/$name")"
  fi
  echo "$WORK/$name"
}

case "$PLATFORM" in
  windows)
    cpu="$(fetch "$CPU_PKG" "$CPU_SHA")"
    dest="$ROOT/build/windows/x64/plugins/flutter_onnxruntime/onnxruntime/onnxruntime-win-x64-$VERSION"
    mkdir -p "$dest/include" "$dest/lib"
    cp "$cpu"/build/native/include/*.h "$dest/include/"
    cp "$cpu"/runtimes/win-x64/native/* "$dest/lib/"

    gpu="$(fetch "$GPU_PKG" "$GPU_SHA")"
    dest="$ROOT/build/windows/x64/ort_gpu/onnxruntime-win-x64-gpu-$VERSION"
    mkdir -p "$dest/include" "$dest/lib"
    cp "$gpu"/buildTransitive/native/include/*.h "$dest/include/"
    cp "$gpu"/runtimes/win-x64/native/* "$dest/lib/"
    ;;
  linux)
    cpu="$(fetch "$CPU_PKG" "$CPU_SHA")"
    dest="$ROOT/build/linux/x64/release/plugins/flutter_onnxruntime/onnxruntime/onnxruntime-linux-x64-$VERSION"
    mkdir -p "$dest/include" "$dest/lib"
    cp "$cpu"/build/native/include/*.h "$dest/include/"
    # Same layout as the official tarball: the real file is versioned and the
    # SONAME (libonnxruntime.so.1) and dev names are symlinks to it.
    cp "$cpu/runtimes/linux-x64/native/libonnxruntime.so" "$dest/lib/libonnxruntime.so.$VERSION"
    ln -sf "libonnxruntime.so.$VERSION" "$dest/lib/libonnxruntime.so.1"
    ln -sf "libonnxruntime.so.1" "$dest/lib/libonnxruntime.so"
    cp "$cpu/runtimes/linux-x64/native/libonnxruntime_providers_shared.so" "$dest/lib/"
    ;;
  *)
    echo "unknown platform: $PLATFORM" >&2
    exit 2
    ;;
esac

echo "ONNX Runtime $VERSION staged for $PLATFORM"
