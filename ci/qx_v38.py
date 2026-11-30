#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""v37 → v38：加 see 模式（记录所有 variflight 请求，去重每分钟一次）"""
import hashlib
import pathlib
import sys

SRC = pathlib.Path('qx/feeyo_v37.js')
OUT_JS = pathlib.Path('qx/feeyo_v38.js')
OUT_PL = pathlib.Path('qx/feeyo_v38.plugin')
EXPECT = '70230b16dec320441e79c55fb7b8e7ef46a675cda094f003436f18618e4d55b4'
PIN = 'main'
REMOTE_JS = 'https://cdn.jsdelivr.net/gh/fmwgz8n4hr-dotcom/feeyo-dy@' + PIN + '/qx/feeyo_v38.js'


def rep(s, old, new, label):
    if old not in s:
        sys.exit('anchor missing: ' + label)
    return s.replace(old, new, 1)


def main():
    if not SRC.exists():
        sys.exit('missing qx/feeyo_v37.js')
    s = SRC.read_text()

    see = (
        "    $done({});\n"
        "    return;\n"
        "  }\n"
        "  if (!/\\/airport\\/(in|out)queuev5/i.test(url)) {\n"
        "    var p2 = String(url).replace(/^https?:\\/\\/[^\\/]+/, '').split('?')[0];\n"
        "    var seeMap = pget('feeyo_see_v38') || {};\n"
        "    var nowS = Math.floor(Date.now() / 1000);\n"
        "    if (!seeMap[p2] || (nowS - seeMap[p2]) > 60) {\n"
        "      if (Object.keys(seeMap).length > 150) seeMap = {};\n"
        "      seeMap[p2] = nowS;\n"
        "      pset('feeyo_see_v38', seeMap);\n"
        "      var b2 = ($response && typeof $response.body === 'string') ? $response.body : '';\n"
        "      var k2 = 'other';\n"
        "      if (b2.charAt(0) === '{' || b2.charAt(0) === '[') k2 = 'json';\n"
        "      else if (!b2.length) k2 = 'empty';\n"
        "      else if (/^[A-Za-z0-9+\\/=\\s]{40,}$/.test(b2)) k2 = 'b64/aes';\n"
        "      console.log('[feeyo v38] see ' + p2.slice(0, 90) + ' '\n"
        "        + (($request && $request.method) || 'GET') + ' len=' + b2.length + ' ' + k2);\n"
        "    }\n"
        "    $done({});\n"
        "    return;\n"
        "  }\n"
    )
    marker = "    $done({});\n    return;\n  }\n"
    idx = s.index(marker)
    s = s[:idx] + see + s[idx + len(marker):]

    s = s.replace('[feeyo v37]', '[feeyo v38]')

    OUT_JS.write_text(s)
    OUT_PL.write_text(
        "#!name=飞常准 v38（看见模式）\n"
        "#!desc=v38：记录所有 variflight 请求（去重），用来定位全天数据来自哪个接口；保留 screenList 抓取 + 队列合并\n"
        "\n[mitm]\n"
        "hostname = app.variflight.com, *.variflight.com\n"
        "\n[rewrite_local]\n"
        "^https?://app.variflight.com/airport/screenList url script-response-body " + REMOTE_JS + "\n"
        "^https?://app.variflight.com/airport/(in|out)queuev5 url script-response-body " + REMOTE_JS + "\n"
        "^https?://[^/]*variflight\\.com/ url script-response-body " + REMOTE_JS + "\n"
    )
    h = hashlib.sha256(OUT_JS.read_bytes()).hexdigest()
    print('qx/feeyo_v38.js  %d bytes  sha256=%s' % (len(OUT_JS.read_bytes()), h))
    print('qx/feeyo_v38.plugin %d bytes' % len(OUT_PL.read_bytes()))
    print('sha check:', 'OK' if h == EXPECT else 'MISMATCH expected %s' % EXPECT)
    return 0 if h == EXPECT else 1


if __name__ == '__main__':
    sys.exit(main())
