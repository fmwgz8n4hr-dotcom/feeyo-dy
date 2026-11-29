#!/usr/bin/env bash
# 交叉编译 arm64 iOS dylib：clang + ld64.lld，无 SDK（符号全走 dynamic_lookup）
# 用法：bash build.sh
set -uo pipefail
mkdir -p build

SRCS="${SRCS:-Sources/FeeyoV25.m Sources/md5.c}"
OUT="${OUT:-build/FeeyoV26.dylib}"
COMMON="-target arm64-apple-ios14.0 -O2 -fobjc-arc -fblocks -Wno-objc-root-class -I Sources"

try() {
  local desc="$1"; shift
  echo "--- try: $desc"
  clang $COMMON "$@" -dynamiclib -o "$OUT" $SRCS 2>&1 | tail -40
  if [ -f "$OUT" ] && [ -s "$OUT" ]; then
    echo "OK: $desc -> $OUT ($(wc -c <"$OUT") bytes)"
    return 0
  fi
  echo "FAIL: $desc"
  return 1
}

try "lld + dynamic_lookup + adhoc"   -fuse-ld=lld -nostdlib -undefined dynamic_lookup -Wl,-adhoc_codesign && exit 0
try "lld + dynamic_lookup"           -fuse-ld=lld -nostdlib -undefined dynamic_lookup && exit 0
try "system ld + dynamic_lookup"     -nostdlib -undefined dynamic_lookup && exit 0
try "plain dynamiclib"               -undefined dynamic_lookup && exit 0

echo "ALL BUILD STRATEGIES FAILED"
exit 1
