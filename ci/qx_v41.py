#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""v40 → v41：把池子状态写进 App 显示的 tip"""
import hashlib
import pathlib
import sys

SRC = pathlib.Path('qx/feeyo_v40.js')
OUT_JS = pathlib.Path('qx/feeyo_v41.js')
OUT_PL = pathlib.Path('qx/feeyo_v41.plugin')
EXPECT = '3160aa4764a2c760c7a1f24959984263c43666768537de026a08592a4fb9aaa3'
PIN = 'main'
REMOTE = 'https://cdn.jsdelivr.net/gh/fmwgz8n4hr-dotcom/feeyo-dy@' + PIN + '/qx/feeyo_v41.js'


def rep(s, old, new, label):
    if old not in s:
        sys.exit('anchor missing: ' + label)
    return s.replace(old, new, 1)


TIP = (
    "    var capAll3 = pget('feeyo_cap_v37') || {};\n"
    "    var ent3 = capAll3[apt + '_' + today], cn3 = 0, lo3 = 0, hi3 = 0, q3;\n"
    "    if (ent3 && ent3.items) {\n"
    "      cn3 = ent3.items.length;\n"
    "      for (q3 = 0; q3 < ent3.items.length; q3++) {\n"
    "        var t3 = ent3.items[q3].ts;\n"
    "        if (t3) { if (!lo3 || t3 < lo3) lo3 = t3; if (t3 > hi3) hi3 = t3; }\n"
    "      }\n"
    "    }\n"
    "    if ('tip' in data) {\n"
    "      data.tip = cn3\n"
    "        ? ('已补 ' + extra + ' 条 · 池子 ' + cn3 + ' 条 · ' + hhmm(lo3) + '~' + hhmm(hi3))\n"
    "        : '池子为空：打开「机场 → 珠海金湾 → 大屏」往下滑几屏';\n"
    "    }\n"
)


def main():
    if not SRC.exists():
        sys.exit('missing qx/feeyo_v40.js')
    s = SRC.read_text()
    s = rep(s, "    if ('tip' in data) data.tip = '';", TIP, 'tip status')
    s = rep(s, "      console.log('[feeyo v40] ' + apt + ' ' + tag + ' 无新增航班，原响应放行');\n"
               "      pset(BUSY_KEY, 0);\n"
               "      $done({});\n"
               "      return;",
            "      console.log('[feeyo v41] ' + apt + ' ' + tag + ' 无新增，仅更新提示');\n"
            "      pset(BUSY_KEY, 0);\n"
            "      var ob0 = null;\n"
            "      try { ob0 = encodeAny(obj, dec.mode); } catch (e0) { ob0 = null; }\n"
            "      if (ob0) $done({ body: ob0, headers: $response.headers });\n"
            "      else $done({});\n"
            "      return;", 'no-extra passthrough')
    s = s.replace('[feeyo v40]', '[feeyo v41]')

    OUT_JS.write_text(s)
    OUT_PL.write_text(
        "#!name=飞常准 v41\n"
        "#!desc=v41：在页面底部直接显示「已补 N 条 · 池子 M 条 · 时间段」；抓取与合并同 v40\n"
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
    print('qx/feeyo_v41.js  %d bytes  sha256=%s' % (len(OUT_JS.read_bytes()), h))
    print('qx/feeyo_v41.plugin %d bytes' % len(OUT_PL.read_bytes()))
    print('sha check:', 'OK' if h == EXPECT else 'MISMATCH expected %s' % EXPECT)
    return 0 if h == EXPECT else 1


if __name__ == '__main__':
    sys.exit(main())
