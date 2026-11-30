#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把仓库里已生成的 qx/feeyo_v32.js 升级成 v33（可诊断 + 并发闸门 + 无新增放行）"""
import hashlib
import pathlib
import sys

SRC = pathlib.Path('qx/feeyo_v32.js')
OUT_JS = pathlib.Path('qx/feeyo_v33.js')
OUT_PL = pathlib.Path('qx/feeyo_v33.plugin')
EXPECT = '059bd983422d23692cf28dfc6caf23f73b4cc1f7844e296f725c8eb20ebe15d0'
REMOTE_JS = 'https://cdn.jsdelivr.net/gh/fmwgz8n4hr-dotcom/feeyo-dy@main/qx/feeyo_v33.js'


def rep(s, old, new, label):
    if old not in s:
        sys.exit('anchor missing: ' + label)
    return s.replace(old, new, 1)


def main():
    if not SRC.exists():
        sys.exit('missing qx/feeyo_v32.js')
    s = SRC.read_text()

    s = rep(s, "var POOL_TTL = 150000;",
            "var POOL_TTL = 150000;\nvar BUSY_KEY = 'feeyo_busy_v33';", 'BUSY_KEY')

    s = rep(s, "    cb(o);\n  }, function () { cb(null); });",
            "    cb(o);\n  }, function (e) {\n"
            "    console.log('[feeyo v33] fetch 失败: ' + (e && e.message ? e.message : e));\n"
            "    cb(null);\n  });", 'fetch fail log')

    s = rep(s, "  if (ent && ent.items && (Date.now() - ent.t) < POOL_TTL) { emit(ent.items, 'cache'); return; }",
            "  console.log('[feeyo v33] hit apt=' + apt + ' list=' + data.list.length + ' mode=' + dec.mode);\n"
            "  if (ent && ent.items && (Date.now() - ent.t) < POOL_TTL) {\n"
            "    console.log('[feeyo v33] cache hit ' + ent.items.length + ' 条');\n"
            "    emit(ent.items, 'cache');\n"
            "    return;\n"
            "  }\n"
            "  var busyAt = Number(pget(BUSY_KEY) || 0);\n"
            "  if (busyAt && (Date.now() - busyAt) < 8000) {\n"
            "    console.log('[feeyo v33] 上一轮还在拉，先放行原响应');\n"
            "    $done({});\n"
            "    return;\n"
            "  }\n"
            "  pset(BUSY_KEY, Date.now());", 'busy gate')

    s = rep(s, "    var ob;\n    try { ob = encodeAny(obj, dec.mode); } catch (e) { ob = body; }",
            "    if (!extra) {\n"
            "      console.log('[feeyo v33] ' + apt + ' ' + tag + ' 无新增航班，原响应放行');\n"
            "      pset(BUSY_KEY, 0);\n"
            "      $done({});\n"
            "      return;\n"
            "    }\n"
            "    var ob;\n"
            "    try { ob = encodeAny(obj, dec.mode); } catch (e) {\n"
            "      console.log('[feeyo v33] encode 失败: ' + e);\n"
            "      ob = body;\n"
            "    }", 'no extra pass-through')

    s = rep(s, "    pool[poolKey] = { t: Date.now(), items: items };\n    pset(POOL_KEY, pool);\n    emit(items, 'fresh' + pages);",
            "    pset(BUSY_KEY, 0);\n"
            "    console.log('[feeyo v33] fresh pages=' + pages + ' items=' + items.length);\n"
            "    pool[poolKey] = { t: Date.now(), items: items };\n"
            "    pset(POOL_KEY, pool);\n"
            "    emit(items, 'fresh' + pages);", 'finish clear busy')

    s = s.replace('[feeyo v32]', '[feeyo v33]')

    open_marker = "(function () {\n  var url = ($request && $request.url) || '';"
    s = rep(s, open_marker,
            "(function () {\n  try {\n  var url = ($request && $request.url) || '';", 'try open')
    cut = s.rindex('})();')
    s = s[:cut] + ("} catch (e) {\n"
                   "    console.log('[feeyo v33] err=' + (e && e.message ? e.message : e));\n"
                   "    try { $done({}); } catch (e2) {}\n"
                   "  }\n"
                   "})();\n") + s[cut + len('})();\n'):]

    OUT_JS.write_text(s)
    OUT_PL.write_text(
        "#!name=飞常准 进港排队全天 v33\n"
        "#!desc=v33：可诊断日志 + 并发闸门(8s) + 无新增放行 + 近端游标 + 515 回退缓存\n"
        "\n[mitm]\n"
        "hostname = app.variflight.com, *.variflight.com\n"
        "\n[rewrite_local]\n"
        "^https?://app.variflight.com/airport/(in|out)queuev5 url script-response-body " + REMOTE_JS + "\n"
    )
    h = hashlib.sha256(OUT_JS.read_bytes()).hexdigest()
    print('qx/feeyo_v33.js  %d bytes  sha256=%s' % (len(OUT_JS.read_bytes()), h))
    print('qx/feeyo_v33.plugin %d bytes' % len(OUT_PL.read_bytes()))
    print('sha check:', 'OK' if h == EXPECT else 'MISMATCH expected %s' % EXPECT)
    return 0 if h == EXPECT else 1


if __name__ == '__main__':
    sys.exit(main())
