#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""v36 → v37：复用 App 自己签好名的 screenList 响应（不再自造签名）"""
import hashlib
import pathlib
import sys

SRC = pathlib.Path('qx/feeyo_v36.js')
OUT_JS = pathlib.Path('qx/feeyo_v37.js')
OUT_PL = pathlib.Path('qx/feeyo_v37.plugin')
EXPECT = '4c37d30ddfbbc01159165efcb1d083a04eef59c073f8ee16c5e42e56c48a45d2'
REMOTE_JS = 'https://cdn.jsdelivr.net/gh/fmwgz8n4hr-dotcom/feeyo-dy@main/qx/feeyo_v37.js'


def rep(s, old, new, label):
    if old not in s:
        sys.exit('anchor missing: ' + label)
    return s.replace(old, new, 1)


def main():
    if not SRC.exists():
        sys.exit('missing qx/feeyo_v36.js')
    s = SRC.read_text()

    s = rep(s, "  var url = ($request && $request.url) || '';",
            "  var url = ($request && $request.url) || '';\n"
            "  var CAP_KEY = 'feeyo_cap_v37';\n"
            "  if (/\\/airport\\/screenList/i.test(url)) {\n"
            "    var cs = ($response && typeof $response.body === 'string') ? $response.body : '';\n"
            "    var cdec = decodeAny(cs);\n"
            "    if (!cdec || !cdec.obj) { $done({}); return; }\n"
            "    var cdata = (cdec.obj.data && typeof cdec.obj.data === 'object') ? cdec.obj.data : cdec.obj;\n"
            "    var clist = cdata.list;\n"
            "    var cq = parseQuery(url), capt = String(cq.airport || '').toUpperCase();\n"
            "    if (!capt || !Array.isArray(clist) || !clist.length) { $done({}); return; }\n"
            "    var cday = ymd(new Date()), cap = pget(CAP_KEY) || {}, ckey = capt + '_' + cday;\n"
            "    var cent = cap[ckey] || { items: [] }, chave = {}, i2;\n"
            "    for (i2 = 0; i2 < cent.items.length; i2++) chave[cent.items[i2].fn] = 1;\n"
            "    var cadd = 0, clo = 0, chi = 0;\n"
            "    for (i2 = 0; i2 < clist.length; i2++) {\n"
            "      var cx = clist[i2];\n"
            "      var cfn = String(cx.flightNumber || '').toUpperCase();\n"
            "      if (!cfn || chave[cfn]) continue;\n"
            "      if (cx.arrivalCode && String(cx.arrivalCode).toUpperCase() !== capt) continue;\n"
            "      var cts = Number(cx.arrivalEstimateTimestamp) || Number(cx.arrivalPlanTimestamp) || 0;\n"
            "      if (cts && cts < Date.now() / 1000 - 600) continue;\n"
            "      chave[cfn] = 1;\n"
            "      cent.items.push({ fn: cfn, ts: cts, src: cx });\n"
            "      cadd++;\n"
            "      if (cts) { if (!clo || cts < clo) clo = cts; if (cts > chi) chi = cts; }\n"
            "    }\n"
            "    cent.t = Date.now();\n"
            "    cap[ckey] = cent;\n"
            "    pset(CAP_KEY, cap);\n"
            "    console.log('[feeyo v37] cap apt=' + capt + ' len=' + clist.length + ' +' + cadd\n"
            "      + ' total=' + cent.items.length + ' t=' + (clo ? hhmm(clo) : '?') + '~' + (chi ? hhmm(chi) : '?')\n"
            "      + ' tn=' + cq.timeNode + ' out=' + cq.out);\n"
            "    $done({});\n"
            "    return;\n"
            "  }", 'capture branch')

    s = rep(s, "  var out = {}, seen = {}, pages = 0, maxPages = 10, retried = false;",
            "  var out = {}, seen = {}, pages = 0, maxPages = 0, retried = true;", 'no self fetch')

    s = rep(s, "  var bp = {}, keep = [",
            "  var capAll = pget(CAP_KEY) || {};\n"
            "  var capEnt = capAll[apt + '_' + today];\n"
            "  var out0 = {}, mi;\n"
            "  if (capEnt && capEnt.items && capEnt.items.length) {\n"
            "    for (mi = 0; mi < capEnt.items.length; mi++) out0[capEnt.items[mi].fn] = capEnt.items[mi].src;\n"
            "    console.log('[feeyo v37] merge from pool=' + capEnt.items.length + ' 条');\n"
            "  } else {\n"
            "    console.log('[feeyo v37] 池子为空：先去「机场 → 大屏/航班动态」翻一下，让 App 自己请求 screenList');\n"
            "  }\n"
            "  var bp = {}, keep = [", 'pool preload')

    s = rep(s, "  var out = {}, seen = {}, pages = 0, maxPages = 0, retried = true;",
            "  for (var mk in out0) out[mk] = out0[mk];\n"
            "  var seen = {}, pages = 0, maxPages = 0, retried = true;", 'seed out')

    s = rep(s, "    pset(BUSY_KEY, 0);\n    console.log('[feeyo v36] fresh pages=' + pages + ' items=' + items.length);\n    pool[poolKey] = { t: Date.now(), items: items };\n    pset(POOL_KEY, pool);\n    emit(items, 'fresh' + pages);",
            "    pset(BUSY_KEY, 0);\n"
            "    console.log('[feeyo v37] fresh pages=' + pages + ' items=' + items.length);\n"
            "    if (items.length) {\n"
            "      pool[poolKey] = { t: Date.now(), items: items };\n"
            "      pset(POOL_KEY, pool);\n"
            "    }\n"
            "    emit(items, 'pool' + pages);", 'no empty cache')

    s = rep(s, "  console.log('[feeyo v36] inUrl=' + String(url).slice(0, 700));",
            "  console.log('[feeyo v37] hkeys=' + Object.keys(($request && $request.headers) || {}).sort().join(','));", 'header keys')

    s = rep(s, "  if (ent && ent.items && (Date.now() - ent.t) < POOL_TTL) {",
            "  if (ent && ent.items && ent.items.length && (Date.now() - ent.t) < POOL_TTL) {", 'cache only non-empty')

    s = s.replace('[feeyo v36]', '[feeyo v37]')

    OUT_JS.write_text(s)
    OUT_PL.write_text(
        "#!name=飞常准 进港排队全天 v37（复用 App 自己的请求）\n"
        "#!desc=v37：抓取 App 自己请求的 screenList 结果，再合并进队列页；不再自造签名\n"
        "\n[mitm]\n"
        "hostname = app.variflight.com, *.variflight.com\n"
        "\n[rewrite_local]\n"
        "^https?://app.variflight.com/airport/screenList url script-response-body " + REMOTE_JS + "\n"
        "^https?://app.variflight.com/airport/(in|out)queuev5 url script-response-body " + REMOTE_JS + "\n"
    )
    h = hashlib.sha256(OUT_JS.read_bytes()).hexdigest()
    print('qx/feeyo_v37.js  %d bytes  sha256=%s' % (len(OUT_JS.read_bytes()), h))
    print('qx/feeyo_v37.plugin %d bytes' % len(OUT_PL.read_bytes()))
    print('sha check:', 'OK' if h == EXPECT else 'MISMATCH expected %s' % EXPECT)
    return 0 if h == EXPECT else 1


if __name__ == '__main__':
    sys.exit(main())
