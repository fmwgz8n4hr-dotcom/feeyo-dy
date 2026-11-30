#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把 qx/feeyo_v33.js 升成 v34：并入探针能力（只留一个插件）"""
import hashlib
import pathlib
import sys

SRC = pathlib.Path('qx/feeyo_v33.js')
OUT_JS = pathlib.Path('qx/feeyo_v34.js')
OUT_PL = pathlib.Path('qx/feeyo_v34.plugin')
EXPECT = 'bc41ed730cfa2895d79eca4a0ee93e436fbdadda617bb395f67db686cd1dbe36'
REMOTE_JS = 'https://cdn.jsdelivr.net/gh/fmwgz8n4hr-dotcom/feeyo-dy@main/qx/feeyo_v34.js'


def rep(s, old, new, label):
    if old not in s:
        sys.exit('anchor missing: ' + label)
    return s.replace(old, new, 1)


def main():
    if not SRC.exists():
        sys.exit('missing qx/feeyo_v33.js')
    s = SRC.read_text()

    s = rep(s, "  console.log('[feeyo v33] hit apt=' + apt + ' list=' + data.list.length + ' mode=' + dec.mode);",
            "  console.log('[feeyo v33] hit apt=' + apt + ' list=' + data.list.length + ' mode=' + dec.mode);\n"
            "  console.log('[feeyo v34] qkeys=' + Object.keys(q).sort().join(',')\n"
            "    + ' lvl=' + q.memberLevel + ' isVip=' + q.isVip + ' proplus=' + q.proplus\n"
            "    + ' token=' + (q.token ? 1 : 0) + ' uid=' + (q.uid ? 1 : 0) + ' unique=' + (q.uniqueID ? 1 : 0)\n"
            "    + ' dev=' + (q.deviceID ? 1 : 0) + ' ver=' + q.version);\n"
            "  console.log('[feeyo v34] tip=' + JSON.stringify(data.tip || '') + ' pro=' + JSON.stringify(data.proplus || null)\n"
            "    + ' speed=' + JSON.stringify(data.speed || '') + ' pt=' + (data.passengerTraffic ? 1 : 0));", 'hit diag')

    s = rep(s, "  $task.fetch({\n    url: 'https://app.variflight.com' + path + '?' + qs.join('&'),",
            "  console.log('[feeyo v34] GET ' + path + ' timeNode=' + params.timeNode + ' k=' + ks.length);\n"
            "  $task.fetch({\n    url: 'https://app.variflight.com' + path + '?' + qs.join('&'),", 'fetch diag')

    s = rep(s, "    var o = null;\n    try { o = JSON.parse(r.body); } catch (e) {}",
            "    var o = null;\n    try { o = JSON.parse(r.body); } catch (e) {}\n"
            "    console.log('[feeyo v34] resp code=' + (o ? o.code : 'parse_fail')\n"
            "      + ' n=' + (o && o.data && o.data.list ? o.data.list.length : -1)\n"
            "      + ' head=' + String(r.body || '').slice(0, 60).replace(/\\s+/g, ' '));", 'resp diag')

    s = s.replace('[feeyo v33]', '[feeyo v34]')

    OUT_JS.write_text(s)
    OUT_PL.write_text(
        "#!name=飞常准 进港排队全天 v34（含诊断）\n"
        "#!desc=v34：并入探针能力（只留这一个插件）+ 并发闸门 + 无新增放行 + 近端游标 + 515 回退\n"
        "\n[mitm]\n"
        "hostname = app.variflight.com, *.variflight.com\n"
        "\n[rewrite_local]\n"
        "^https?://app.variflight.com/airport/(in|out)queuev5 url script-response-body " + REMOTE_JS + "\n"
    )
    h = hashlib.sha256(OUT_JS.read_bytes()).hexdigest()
    print('qx/feeyo_v34.js  %d bytes  sha256=%s' % (len(OUT_JS.read_bytes()), h))
    print('qx/feeyo_v34.plugin %d bytes' % len(OUT_PL.read_bytes()))
    print('sha check:', 'OK' if h == EXPECT else 'MISMATCH expected %s' % EXPECT)
    return 0 if h == EXPECT else 1


if __name__ == '__main__':
    sys.exit(main())
