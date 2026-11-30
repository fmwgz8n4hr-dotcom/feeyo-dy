#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""v39 → v40：体检版（记录 inqueuev5 列表时间跨度 / 末尾行 / 锁定字段）"""
import hashlib
import pathlib
import sys

SRC = pathlib.Path('qx/feeyo_v39.js')
OUT_JS = pathlib.Path('qx/feeyo_v40.js')
OUT_PL = pathlib.Path('qx/feeyo_v40.plugin')
EXPECT = 'f15118a71b08404b70f75341374c1c9e7e7726657e2446871c1066fe0a9db9c9'
PIN = 'main'
REMOTE = 'https://cdn.jsdelivr.net/gh/fmwgz8n4hr-dotcom/feeyo-dy@' + PIN + '/qx/feeyo_v40.js'


def rep(s, old, new, label):
    if old not in s:
        sys.exit('anchor missing: ' + label)
    return s.replace(old, new, 1)


INSPECT = (
    "  try {\n"
    "    var L0 = data.list || [];\n"
    "    var tt0 = 0, tt1 = 0, li0;\n"
    "    for (li0 = 0; li0 < L0.length; li0++) {\n"
    "      var ts0 = Number(L0[li0].arrivalEstimateTimestamp) || Number(L0[li0].arrivalPlanTimestamp) || 0;\n"
    "      if (ts0) { if (!tt0 || ts0 < tt0) tt0 = ts0; if (ts0 > tt1) tt1 = ts0; }\n"
    "    }\n"
    "    var lastIt = L0[L0.length - 1] || {};\n"
    "    var flagStr = [], kk0;\n"
    "    for (kk0 in lastIt) {\n"
    "      if (/lock|vip|pro|hide|show|type|flag|price|right|level|auth|limit/i.test(kk0)) {\n"
    "        flagStr.push(kk0 + '=' + JSON.stringify(lastIt[kk0]));\n"
    "      }\n"
    "    }\n"
    "    var tail = [], ti0;\n"
    "    for (ti0 = Math.max(0, L0.length - 4); ti0 < L0.length; ti0++) {\n"
    "      tail.push(String(L0[ti0].fnum || L0[ti0].flightNumber || '?') + '@'\n"
    "        + (L0[ti0].arrEst || (L0[ti0].arrivalPlanTimestamp ? hhmm(L0[ti0].arrivalPlanTimestamp) : '?')));\n"
    "    }\n"
    "    console.log('[feeyo v40] list n=' + L0.length\n"
    "      + ' t=' + (tt0 ? hhmm(tt0) : '?') + '~' + (tt1 ? hhmm(tt1) : '?')\n"
    "      + ' tail=' + tail.join(','));\n"
    "    console.log('[feeyo v40] lastKeys=' + Object.keys(lastIt).join(','));\n"
    "    console.log('[feeyo v40] flags=' + flagStr.join(' '));\n"
    "  } catch (e0) {\n"
    "    console.log('[feeyo v40] inspect err ' + e0);\n"
    "  }\n"
)


def main():
    if not SRC.exists():
        sys.exit('missing qx/feeyo_v39.js')
    s = SRC.read_text()
    s = rep(s, "  var pax = pget(PAX_KEY) || {};", INSPECT + "  var pax = pget(PAX_KEY) || {};", 'inspect')
    s = s.replace('[feeyo v39]', '[feeyo v40]')

    OUT_JS.write_text(s)
    OUT_PL.write_text(
        "#!name=飞常准 v40（体检）\n"
        "#!desc=v40：记录 inqueuev5 列表的时间跨度、末尾几行、以及可能的锁定字段\n"
        "\n[mitm]\n"
        "hostname = app.variflight.com, *.variflight.com\n"
        "\n[rewrite_local]\n"
        "^https?://app.variflight.com/airport/screenList url script-response-body " + REMOTE + "\n"
        "^https?://app.variflight.com/airport/quantizeScreenList url script-response-body " + REMOTE + "\n"
        "^https?://app.variflight.com/v4/airport/overviewv6 url script-response-body " + REMOTE + "\n"
        "^https?://app.variflight.com/airport/(in|out)queuev5 url script-response-body " + REMOTE + "\n"
        "^https?://[^/]*variflight\\.com/ url script-response-body " + REMOTE + "\n"
    )
    h = hashlib.sha256(OUT_JS.read_bytes()).hexdigest()
    print('qx/feeyo_v40.js  %d bytes  sha256=%s' % (len(OUT_JS.read_bytes()), h))
    print('qx/feeyo_v40.plugin %d bytes' % len(OUT_PL.read_bytes()))
    print('sha check:', 'OK' if h == EXPECT else 'MISMATCH expected %s' % EXPECT)
    return 0 if h == EXPECT else 1


if __name__ == '__main__':
    sys.exit(main())
