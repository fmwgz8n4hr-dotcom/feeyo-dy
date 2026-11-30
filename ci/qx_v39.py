#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""v38 → v39：抓取点扩到 quantizeScreenList 与 v4/airport/overviewv6（AES 解密只读）"""
import hashlib
import pathlib
import sys

SRC = pathlib.Path('qx/feeyo_v38.js')
OUT_JS = pathlib.Path('qx/feeyo_v39.js')
OUT_PL = pathlib.Path('qx/feeyo_v39.plugin')
EXPECT = '75d8935f39add67592dc91db506feb675503648688fefeae0e339ee116245409'
PIN = 'main'
REMOTE = 'https://cdn.jsdelivr.net/gh/fmwgz8n4hr-dotcom/feeyo-dy@' + PIN + '/qx/feeyo_v39.js'


def rep(s, old, new, label):
    if old not in s:
        sys.exit('anchor missing: ' + label)
    return s.replace(old, new, 1)


BRANCH = r'''  if (/\/(airport\/screenList|airport\/quantizeScreenList|v4\/airport\/overviewv6)/i.test(url)) {
    var cs2 = ($response && typeof $response.body === 'string') ? $response.body : '';
    var cd2 = decodeAny(cs2);
    if (!cd2 || !cd2.obj) { $done({}); return; }
    var cq2 = parseQuery(url), capt2 = String(cq2.airport || '').toUpperCase();
    var found2 = [];
    function harvest2(node, depth) {
      if (!node || depth > 7) return;
      if (Array.isArray(node)) {
        for (var a = 0; a < node.length; a++) {
          var el = node[a];
          if (el && typeof el === 'object' && !Array.isArray(el)) {
            var f0 = el.flightNumber || el.fnum || el.flightNo || el.flightCode;
            if (f0) { found2.push(el); continue; }
          }
          harvest2(el, depth + 1);
        }
      } else if (typeof node === 'object') {
        for (var k2 in node) harvest2(node[k2], depth + 1);
      }
    }
    harvest2(cd2.obj, 0);
    var cday2 = ymd(new Date()), cap2 = pget('feeyo_cap_v37') || {}, cadd2 = 0, clo2 = 0, chi2 = 0, seen2 = {}, m2, j2;
    for (j2 = 0; j2 < found2.length; j2++) {
      var it2 = found2[j2];
      var fn2 = String(it2.flightNumber || it2.fnum || it2.flightNo || it2.flightCode || '').toUpperCase().replace(/\s+/g, '');
      if (!fn2) continue;
      var ac2 = String(it2.arrivalCode || it2.arr || it2.arrCode || '').toUpperCase();
      var ap2 = capt2 || ac2;
      if (!ap2) continue;
      if (ac2 && capt2 && ac2 !== capt2) continue;
      var ts2 = Number(it2.arrivalEstimateTimestamp) || Number(it2.arrivalPlanTimestamp)
        || Number(it2.arrivalTimestamp) || Number(it2.planTimestamp) || 0;
      if (ts2 && ts2 < Date.now() / 1000 - 600) continue;
      var key2 = ap2 + '_' + cday2, ent2 = cap2[key2] || { items: [] };
      var dup2 = seen2[key2 + '|' + fn2];
      if (!dup2) {
        for (m2 = 0; m2 < ent2.items.length; m2++) if (ent2.items[m2].fn === fn2) { dup2 = 1; break; }
      }
      seen2[key2 + '|' + fn2] = 1;
      if (dup2) continue;
      ent2.items.push({ fn: fn2, ts: ts2, src: it2 });
      ent2.t = Date.now();
      cap2[key2] = ent2;
      cadd2++;
      if (ts2) { if (!clo2 || ts2 < clo2) clo2 = ts2; if (ts2 > chi2) chi2 = ts2; }
    }
    pset('feeyo_cap_v37', cap2);
    var tot2 = 0, kk2;
    for (kk2 in cap2) if (cap2[kk2] && cap2[kk2].items) tot2 += cap2[kk2].items.length;
    console.log('[feeyo v39] cap ' + String(url).replace(/^https?:\/\/[^\/]+/, '').split('?')[0]
      + ' found=' + found2.length + ' +' + cadd2 + ' total=' + tot2
      + ' t=' + (clo2 ? hhmm(clo2) : '?') + '~' + (chi2 ? hhmm(chi2) : '?'));
    $done({});
    return;
  }
'''


def main():
    if not SRC.exists():
        sys.exit('missing qx/feeyo_v38.js')
    s = SRC.read_text()
    s = rep(s, "  var CAP_KEY = 'feeyo_cap_v37';", BRANCH + "  var CAP_KEY = 'feeyo_cap_v37';", 'branch')
    s = s.replace('[feeyo v38]', '[feeyo v39]')

    OUT_JS.write_text(s)
    OUT_PL.write_text(
        "#!name=飞常准 v39\n"
        "#!desc=v39：抓取 App 自己的 screenList / quantizeScreenList / v4 overviewv6 响应（AES 解密只读），合并进队列页\n"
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
    print('qx/feeyo_v39.js  %d bytes  sha256=%s' % (len(OUT_JS.read_bytes()), h))
    print('qx/feeyo_v39.plugin %d bytes' % len(OUT_PL.read_bytes()))
    print('sha check:', 'OK' if h == EXPECT else 'MISMATCH expected %s' % EXPECT)
    return 0 if h == EXPECT else 1


if __name__ == '__main__':
    sys.exit(main())
