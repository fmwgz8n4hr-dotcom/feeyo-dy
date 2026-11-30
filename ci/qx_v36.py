#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""v35 → v36：修 500 第二轮（去编码 + 打出收发完整 URL）"""
import hashlib
import pathlib
import sys

SRC = pathlib.Path('qx/feeyo_v35.js')
OUT_JS = pathlib.Path('qx/feeyo_v36.js')
OUT_PL = pathlib.Path('qx/feeyo_v36.plugin')
EXPECT = '65624ff139e37a5aeabd4b8af37b57a7b2da04e51d9e36bd77406930468262c5'
REMOTE_JS = 'https://cdn.jsdelivr.net/gh/fmwgz8n4hr-dotcom/feeyo-dy@main/qx/feeyo_v36.js'


def rep(s, old, new, label):
    if old not in s:
        sys.exit('anchor missing: ' + label)
    return s.replace(old, new, 1)


def main():
    if not SRC.exists():
        sys.exit('missing qx/feeyo_v35.js')
    s = SRC.read_text()

    s = rep(s, "  for (i = 0; i < ks.length; i++) qs.push(ks[i] + '=' + encodeURIComponent(String(p[ks[i]])));",
            "  for (i = 0; i < ks.length; i++) qs.push(ks[i] + '=' + p[ks[i]]);", 'revert encode')

    s = rep(s, "  console.log('[feeyo v35] qkeys=' + Object.keys(q).sort().join(',')",
            "  console.log('[feeyo v36] inUrl=' + String(url).slice(0, 700));\n"
            "  console.log('[feeyo v35] qkeys=' + Object.keys(q).sort().join(',')", 'in url log')

    s = rep(s, "  console.log('[feeyo v35] GET ' + path + ' timeNode=' + params.timeNode + ' k=' + ks.length);",
            "  console.log('[feeyo v35] GET ' + path + ' timeNode=' + params.timeNode + ' k=' + ks.length);\n"
            "  console.log('[feeyo v36] outUrl=' + ('https://app.variflight.com' + path + '?' + qs.join('&')).slice(0, 700));", 'out url log')

    s = s.replace('[feeyo v35]', '[feeyo v36]')

    OUT_JS.write_text(s)
    OUT_PL.write_text(
        "#!name=飞常准 进港排队全天 v36\n"
        "#!desc=v36：去掉百分号编码（保留 reqid/lat/lng），并打出收发两条完整 URL 供比对\n"
        "\n[mitm]\n"
        "hostname = app.variflight.com, *.variflight.com\n"
        "\n[rewrite_local]\n"
        "^https?://app.variflight.com/airport/(in|out)queuev5 url script-response-body " + REMOTE_JS + "\n"
    )
    h = hashlib.sha256(OUT_JS.read_bytes()).hexdigest()
    print('qx/feeyo_v36.js  %d bytes  sha256=%s' % (len(OUT_JS.read_bytes()), h))
    print('qx/feeyo_v36.plugin %d bytes' % len(OUT_PL.read_bytes()))
    print('sha check:', 'OK' if h == EXPECT else 'MISMATCH expected %s' % EXPECT)
    return 0 if h == EXPECT else 1


if __name__ == '__main__':
    sys.exit(main())
