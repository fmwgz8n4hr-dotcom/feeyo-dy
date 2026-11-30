#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""修复 qx/feeyo_v37.js 的两处声明冲突

qx_v37.py 生成的版本有两个问题：
  1) `for (var mk in out0)` 与脚本里的 `function mk(...)` 重名 → SyntaxError
  2) `out` 的声明被替换掉了 → ReferenceError: out is not defined
本脚本定向修正，并校验最终 sha。
"""
import hashlib
import pathlib
import sys

P = pathlib.Path('qx/feeyo_v37.js')
EXPECT = '6f8d636be3cee6e75016f56c07ef22e08eafecfc30ab495929712ac183dee704'


def rep(s, old, new, label):
    if old not in s:
        sys.exit('anchor missing: ' + label)
    return s.replace(old, new, 1)


def main():
    if not P.exists():
        sys.exit('missing qx/feeyo_v37.js')
    s = P.read_text()
    s = rep(s, 'for (var mk in out0) out[mk] = out0[mk];',
            'for (var mkey in out0) out[mkey] = out0[mkey];', 'rename mk')
    s = rep(s, "  for (var mkey in out0) out[mkey] = out0[mkey];\n  var seen = {}, pages = 0, maxPages = 0, retried = true;",
            "  var out = {}, seen = {}, pages = 0, maxPages = 0, retried = true;\n"
            "  for (var mkey in out0) out[mkey] = out0[mkey];", 'declare out')
    P.write_text(s)
    h = hashlib.sha256(P.read_bytes()).hexdigest()
    print('qx/feeyo_v37.js  %d bytes  sha256=%s' % (len(P.read_bytes()), h))
    print('sha check:', 'OK' if h == EXPECT else 'MISMATCH expected %s' % EXPECT)
    return 0 if h == EXPECT else 1


if __name__ == '__main__':
    sys.exit(main())
