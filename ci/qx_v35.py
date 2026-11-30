#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""v34 → v35：修 screenList 的 500（非法请求）"""
import hashlib
import pathlib
import sys

SRC = pathlib.Path('qx/feeyo_v34.js')
OUT_JS = pathlib.Path('qx/feeyo_v35.js')
OUT_PL = pathlib.Path('qx/feeyo_v35.plugin')
EXPECT = 'ef8569a9592e6c99d57665d7bae9d8164e9a4cdd153bf256f246369edf224b3d'
REMOTE_JS = 'https://cdn.jsdelivr.net/gh/fmwgz8n4hr-dotcom/feeyo-dy@main/qx/feeyo_v35.js'


def rep(s, old, new, label):
    if old not in s:
        sys.exit('anchor missing: ' + label)
    return s.replace(old, new, 1)


def main():
    if not SRC.exists():
        sys.exit('missing qx/feeyo_v34.js')
    s = SRC.read_text()

    s = rep(s, "'deviceType','deviceVersion','devicetimezone','fnum','isVip','isYn','language','memberLevel',",
            "'deviceType','deviceVersion','devicetimezone','fnum','isVip','isYn','language','lat','lng','memberLevel',",
            'keep lat/lng')

    s = rep(s, "  var out = {}, seen = {}, pages = 0, maxPages = 10, retried = false;",
            "  var _nowMs = Date.now(), _sec = Math.floor(_nowMs / 1000);\n"
            "  bp.reqid = '2-' + _sec + '-' + (_sec * 1000 + (_nowMs % 1000));\n"
            "  console.log('[feeyo v35] reqid=' + bp.reqid\n"
            "    + ' tokSpecial=' + (/[^A-Za-z0-9]/.test(String(bp.token || '')) ? 1 : 0)\n"
            "    + ' tokLen=' + String(bp.token || '').length\n"
            "    + ' keys=' + Object.keys(bp).sort().join(','));\n"
            "  var out = {}, seen = {}, pages = 0, maxPages = 10, retried = false;", 'reqid + log')

    s = rep(s, "  var qs = [];\n  ks = Object.keys(p).sort();\n  for (i = 0; i < ks.length; i++) qs.push(ks[i] + '=' + p[ks[i]]);",
            "  var qs = [];\n  ks = Object.keys(p).sort();\n"
            "  for (i = 0; i < ks.length; i++) qs.push(ks[i] + '=' + encodeURIComponent(String(p[ks[i]])));", 'encode query')

    s = s.replace('[feeyo v34]', '[feeyo v35]')

    OUT_JS.write_text(s)
    OUT_PL.write_text(
        "#!name=飞常准 进港排队全天 v35\n"
        "#!desc=v35：修 screenList 500（补 lat/lng/reqid + 值做百分号编码）+ 诊断日志 + 并发闸门\n"
        "\n[mitm]\n"
        "hostname = app.variflight.com, *.variflight.com\n"
        "\n[rewrite_local]\n"
        "^https?://app.variflight.com/airport/(in|out)queuev5 url script-response-body " + REMOTE_JS + "\n"
    )
    h = hashlib.sha256(OUT_JS.read_bytes()).hexdigest()
    print('qx/feeyo_v35.js  %d bytes  sha256=%s' % (len(OUT_JS.read_bytes()), h))
    print('qx/feeyo_v35.plugin %d bytes' % len(OUT_PL.read_bytes()))
    print('sha check:', 'OK' if h == EXPECT else 'MISMATCH expected %s' % EXPECT)
    return 0 if h == EXPECT else 1


if __name__ == '__main__':
    sys.exit(main())
