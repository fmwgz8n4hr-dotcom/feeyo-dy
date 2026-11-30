#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""CI 里把 feeyo_v25.js 改造成 feeyo_v32.js（QX 远程规则用）

输入：a.js —— 由 workflow 从 jsDelivr 拉下来的 feeyo_v25.js
输出：qx/feeyo_v32.js、qx/feeyo_v32.plugin
自检：产物 sha256 必须等于 EXPECT，否则退出码 1
"""
import hashlib
import pathlib
import sys

BASE = pathlib.Path('a.js')
OUT_JS = pathlib.Path('qx/feeyo_v32.js')
OUT_PL = pathlib.Path('qx/feeyo_v32.plugin')

EXPECT = '9e81ecf87938e1e2948711511cea777eac483ada1d98c017ed340f58f50fee04'
REMOTE_JS = 'https://cdn.jsdelivr.net/gh/fmwgz8n4hr-dotcom/feeyo-dy@main/qx/feeyo_v32.js'


def rep(s, old, new, label):
    if old not in s:
        sys.exit('anchor missing: ' + label)
    return s.replace(old, new, 1)


def build(s):
    s = rep(s, "var PAX_KEY = 'feeyo_pax_v25';", "var PAX_KEY = 'feeyo_pax_v32';", 'PAX_KEY')
    s = rep(s, "var POOL_KEY = 'feeyo_pool_v25';", "var POOL_KEY = 'feeyo_pool_v32';", 'POOL_KEY')

    s = rep(s, "function learnPax(pax, data) {", "function learnPax(pax, data, today) {", 'learnPax def')
    s = rep(s,
            "      if (!it.passager && !it.yw) continue;\n      pax[fn] = { p: it.passager || '', y: it.yw || '' };",
            "      if (!it.passager && !it.yw) continue;\n      var oldp = pax[fn] || {};\n      pax[fn] = { p: it.passager || oldp.p || '', y: it.yw || oldp.y || '', d: today };",
            'learnPax body')

    s = rep(s,
            "  var pax = pget(PAX_KEY) || {};\n  learnPax(pax, data);\n  pset(PAX_KEY, pax);",
            "  var today = ymd(new Date());\n  var pax = pget(PAX_KEY) || {};\n  learnPax(pax, data, today);\n  pset(PAX_KEY, pax);",
            'main head')

    s = rep(s,
            "  var out = {}, seen = {}, pages = 0;\n  var cursor = (function () { var d = new Date(); d.setHours(0, 0, 0, 0); return Math.floor(d.getTime() / 1000); })();",
            "  /* 起点：只可能留下来的航班最早也在 1 小时前，从那里起步能少翻 4~5 页 */\n  var midnight = (function () { var d = new Date(); d.setHours(0, 0, 0, 0); return Math.floor(d.getTime() / 1000); })();\n  var nowSec = Math.floor(Date.now() / 1000);\n  var cursor = Math.max(midnight, nowSec - 3600);\n  var out = {}, seen = {}, pages = 0, maxPages = 10, retried = false;",
            'cursor')

    s = rep(s, "    if (pages >= 14) { return finish(); }",
            "    if (pages >= maxPages) { return finish(); }", 'step head')

    s = rep(s,
            "  function finish() {\n    var items = [], k;",
            ("  function finish() {\n"
             "    var items = buildItems(), k;\n"
             "    if (!items.length && !retried) {\n"
             "      retried = true;\n"
             "      pages = 0;\n"
             "      maxPages = 14;\n"
             "      cursor = midnight;\n"
             "      console.log('[feeyo v32] 首页为空，改从当天 00:00 兜底重翻');\n"
             "      return step();\n"
             "    }\n"
             "    if (!items.length && ent && ent.items && ent.items.length) {\n"
             "      items = ent.items;\n"
             "      console.log('[feeyo v32] screenList 无数据，回退当日缓存池 ' + items.length + ' 条');\n"
             "    }\n"
             "    pool[poolKey] = { t: Date.now(), items: items };\n"
             "    pset(POOL_KEY, pool);\n"
             "    emit(items, 'fresh' + pages);\n"
             "  }\n"
             "  function buildItems() {\n"
             "    var items = [], k;"),
            'finish head')

    s = rep(s,
            ("      var pc = pax[k] || {};\n"
             "      items.push({ fn: k, ts: ts, plan: plan, est: est, dep: x.departureCode || '', arr: x.arrivalCode || '',\n"
             "        depName: x.departure || '', status: st, passager: pc.p || '', yw: pc.y || '' });\n"
             "    }\n"
             "    pool[poolKey] = { t: Date.now(), items: items };\n"
             "    pset(POOL_KEY, pool);\n"
             "    emit(items, 'fresh' + pages);\n"
             "  }"),
            ("      var pc = pax[k] || {};\n"
             "      var sameDay = !pc.d || pc.d === today;\n"
             "      items.push({ fn: k, ts: ts, plan: plan, est: est, dep: x.departureCode || '', arr: x.arrivalCode || '',\n"
             "        depName: x.departure || '', status: st,\n"
             "        passager: sameDay ? (pc.p || '') : '', yw: sameDay ? (pc.y || '') : '', src: x });\n"
             "    }\n"
             "    return items;\n"
             "  }"),
            'buildItems')

    s = rep(s, "      else if (/^arrivalestimatetimestamp$/.test(lk)) v = it.est;",
            ("      else if (/^arrivalestimatetimestamp$/.test(lk)) v = it.est;\n"
             "      else if (/^(terminal|arrivalterminal)$/.test(lk)) v = it.src ? (it.src.arrivalTerminal || '') : '';\n"
             "      else if (/^departureterminal$/.test(lk)) v = it.src ? (it.src.departureTerminal || '') : '';\n"
             "      else if (/^boardinggate$/.test(lk)) v = it.src ? (it.src.boardingGate || '') : '';\n"
             "      else if (/^checkintable$/.test(lk)) v = it.src ? (it.src.checkinTable || '') : '';\n"
             "      else if (/^baggageturntable$/.test(lk)) v = it.src ? (it.src.baggageTurntable || '') : '';\n"
             "      else if (/^aircraftnumber$/.test(lk)) v = it.src ? (it.src.aircraftNumber || '') : '';\n"
             "      else if (/^airlinesname$/.test(lk)) v = it.src ? (it.src.airlinesName || '') : '';\n"
             "      else if (/^flightstatuscode$/.test(lk)) v = it.src ? (it.src.flightStatusCode || '') : '';\n"
             "      else if (/^color$/.test(lk)) v = it.src ? (it.src.color || '') : '';\n"
             "      else if (/^isstop$/.test(lk)) v = it.src ? (typeof it.src.isStop === 'boolean' ? it.src.isStop : false) : false;\n"
             "      else if (/^jumpurl$/.test(lk)) v = it.src ? (it.src.jumpUrl || '') : '';\n"
             "      else if (/^arrival$/.test(lk)) v = it.src ? (it.src.arrival || '') : '';"),
            'mk tail')

    s = rep(s, "console.log('[feeyo v25] ' + apt + ' ", "console.log('[feeyo v32] ' + apt + ' ", 'log tag')

    s = rep(s,
            "      if (!r || r.code !== 0 || !r.data || !Array.isArray(r.data.list) || !r.data.list.length) return finish();",
            ("      if (!r || r.code !== 0 || !r.data || !Array.isArray(r.data.list) || !r.data.list.length) {\n"
             "        if (r && r.code !== 0) console.log('[feeyo v32] screenList code=' + r.code + '（515=会话锁，稍后自愈）');\n"
             "        return finish();\n"
             "      }"),
            'code0')
    return s


def main():
    if not BASE.exists():
        sys.exit('missing a.js (workflow should fetch feeyo_v25.js from jsDelivr first)')
    out = build(BASE.read_text())

    OUT_JS.parent.mkdir(parents=True, exist_ok=True)
    OUT_JS.write_text(out)
    OUT_PL.write_text(
        "#!name=飞常准 进港排队全天 v32\n"
        "#!desc=v32：近端游标(少翻 4~5 页) + 515/空返回回退缓存池 + 航站楼/登机口/机号回填 + 同日乘客数\n"
        "\n[mitm]\n"
        "hostname = app.variflight.com, *.variflight.com\n"
        "\n[rewrite_local]\n"
        "^https?://app.variflight.com/airport/(in|out)queuev5 url script-response-body " + REMOTE_JS + "\n"
    )

    h = hashlib.sha256(OUT_JS.read_bytes()).hexdigest()
    print('qx/feeyo_v32.js  %d bytes  sha256=%s' % (len(OUT_JS.read_bytes()), h))
    print('qx/feeyo_v32.plugin %d bytes' % len(OUT_PL.read_bytes()))
    print('sha check:', 'OK' if h == EXPECT else 'MISMATCH expected %s' % EXPECT)
    return 0 if h == EXPECT else 1


if __name__ == '__main__':
    sys.exit(main())
