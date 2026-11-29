#!/usr/bin/env bash
# 交叉编译 arm64 iOS dylib：clang + ld64.lld，无 SDK（全部符号走 dynamic_lookup）
# 用法：bash build.sh            # 产出 build/FeeyoV25.dylib
set -uo pipefail
mkdir -p build

SRC=${SRC:-Sources/FeeyoV25.m}
OUT=${OUT:-build/FeeyoV25.dylib}

COMMON="-target arm64-apple-ios14.0 -O2 -fobjc-arc -fblocks -Wno-objc-root-class -I Sources"

try() {
  local desc="$1"; shift
  echo "--- try: $desc"
  if clang $COMMON "$@" -dynamiclib -o "$OUT" $SRC 2>&1 | tail -30; then
    if [ -f "$OUT" ] && [ -s "$OUT" ]; then
      echo "OK: $desc -> $OUT ($(wc -c <"$OUT") bytes)"
      return 0
    fi
  fi
  echo "FAIL: $desc"
  return 1
}

# 依次尝试：不同链接器入口 / 代码签名方式
try "lld + dynamic_lookup + adhoc"   -fuse-ld=lld -nostdlib -undefined dynamic_lookup -Wl,-adhoc_codesign && exit 0
try "lld + dynamic_lookup"           -fuse-ld=lld -nostdlib -undefined dynamic_lookup && exit 0
try "default ld + dynamic_lookup"    -nostdlib -undefined dynamic_lookup && exit 0
try "default ld + platform_version"  -nostdlib -undefined dynamic_lookup -Wl,-platform_version -Wl,ios -Wl,14.0 -Wl,14.0 && exit 0
try "plain dynamiclib"               -undefined dynamic_lookup && exit 0

echo "ALL BUILD STRATEGIES FAILED"
exit 1
