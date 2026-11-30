/* 飞常准 · 进港排队全天补全 v25
 * 排队接口只给未来 3 小时（账号级限制，参数改不动）
 * → 主动翻 /airport/screenList（out=0 到达）拿全天，按时间合并
 * → 乘客数/延误从排队接口原始响应里学习并持久化，按航班号回填
 */
var SK = 'veoxpcaCPEmj9jeHc7ya4yoAb8UuzXrD';
var AES_KEY = 'ce77c4ff557fb4b1';
var PAX_KEY = 'feeyo_pax_v32';
var POOL_KEY = 'feeyo_pool_v32';
var POOL_TTL = 150000;
var BUSY_KEY = 'feeyo_busy_v33';
var UA = 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_1_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148';

var SB = [], IB = [], RC = [0, 1, 2, 4, 8, 16, 32, 64, 128, 27, 54];
(function () {
  var h = '637c777bf26b6fc53001672bfed7ab76ca82c97dfa5947f0add4a2af9ca472c0' +
          'b7fd9326363ff7cc34a5e5f171d8311504c723c31896059a071280e2eb27b275' +
          '09832c1a1b6e5aa0523bd6b329e32f8453d100ed20fcb15b6acbbe394a4c58cf' +
          'd0efaafb434d338545f9027f503c9fa851a3408f929d38f5bcb6da2110fff3d2' +
          'cd0c13ec5f974417c4a77e3d645d197360814fdc222a908846eeb814de5e0bdb' +
          'e0323a0a4906245cc2d3ac629195e479e7c8376d8dd54ea96c56f4ea657aae08' +
          'ba78252e1ca6b4c6e8dd741f4bbd8b8a703eb5664803f60e613557b986c11d9e' +
          'e1f8981169d98e949b1e87e9ce5528df8ca1890dbfe6426841992d0fb054bb16';
  for (var i = 0; i < 256; i++) { SB[i] = parseInt(h.substr(i * 2, 2), 16); IB[SB[i]] = i; }
})();
function xt(a) { return ((a << 1) ^ ((a & 0x80) ? 0x1b : 0)) & 0xff; }
function gm(a, b) { var p = 0; while (b) { if (b & 1) p ^= a; a = xt(a); b >>= 1; } return p & 0xff; }
var M9 = [], M11 = [], M13 = [], M14 = [], M2 = [], M3 = [];
for (var _i = 0; _i < 256; _i++) { M9[_i] = gm(_i, 9); M11[_i] = gm(_i, 11); M13[_i] = gm(_i, 13); M14[_i] = gm(_i, 14); M2[_i] = gm(_i, 2); M3[_i] = gm(_i, 3); }
function aesW(key) {
  var w = [[key[0], key[1], key[2], key[3]], [key[4], key[5], key[6], key[7]],
           [key[8], key[9], key[10], key[11]], [key[12], key[13], key[14], key[15]]];
  for (var i = 4; i < 44; i++) {
    var t = w[i - 1].slice(0), p = w[i - 4];
    if (i % 4 === 0) { var x = t[0]; t[0] = SB[t[1]] ^ RC[i >> 2]; t[1] = SB[t[2]]; t[2] = SB[t[3]]; t[3] = SB[x]; }
    w.push([p[0] ^ t[0], p[1] ^ t[1], p[2] ^ t[2], p[3] ^ t[3]]);
  }
  return w;
}
function aesEnc(b, w) {
  var s = new Array(16), c, r, row, o, a0, a1, a2, a3;
  for (c = 0; c < 4; c++) for (r = 0; r < 4; r++) s[c * 4 + r] = b[r + 4 * c];
  function ark(n) { for (var cc = 0; cc < 4; cc++) for (var rr = 0; rr < 4; rr++) s[cc * 4 + rr] ^= w[n * 4 + cc][rr]; }
  ark(0);
  for (var n = 1; n <= 10; n++) {
    for (c = 0; c < 16; c++) s[c] = SB[s[c]];
    for (r = 1; r < 4; r++) {
      row = [s[0 * 4 + r], s[1 * 4 + r], s[2 * 4 + r], s[3 * 4 + r]];
      for (c = 0; c < 4; c++) s[c * 4 + r] = row[(c + r) % 4];
    }
    if (n !== 10) {
      o = new Array(16);
      for (c = 0; c < 4; c++) {
        a0 = s[c * 4]; a1 = s[c * 4 + 1]; a2 = s[c * 4 + 2]; a3 = s[c * 4 + 3];
        o[c * 4] = M2[a0] ^ M3[a1] ^ a2 ^ a3;
        o[c * 4 + 1] = a0 ^ M2[a1] ^ M3[a2] ^ a3;
        o[c * 4 + 2] = a0 ^ a1 ^ M2[a2] ^ M3[a3];
        o[c * 4 + 3] = M3[a0] ^ a1 ^ a2 ^ M2[a3];
      }
      s = o;
    }
    ark(n);
  }
  o = new Array(16);
  for (c = 0; c < 4; c++) for (r = 0; r < 4; r++) o[r + 4 * c] = s[c * 4 + r];
  return o;
}
function aesDec(b, w) {
  var s = new Array(16), c, r, row, o, a0, a1, a2, a3;
  for (c = 0; c < 4; c++) for (r = 0; r < 4; r++) s[c * 4 + r] = b[r + 4 * c];
  function ark(n) { for (var cc = 0; cc < 4; cc++) for (var rr = 0; rr < 4; rr++) s[cc * 4 + rr] ^= w[n * 4 + cc][rr]; }
  ark(10);
  for (var n = 9; n >= 1; n--) {
    for (r = 1; r < 4; r++) {
      row = [s[0 * 4 + r], s[1 * 4 + r], s[2 * 4 + r], s[3 * 4 + r]];
      for (c = 0; c < 4; c++) s[c * 4 + r] = row[(c - r + 4) % 4];
    }
    for (c = 0; c < 16; c++) s[c] = IB[s[c]];
    ark(n);
    o = new Array(16);
    for (c = 0; c < 4; c++) {
      a0 = s[c * 4]; a1 = s[c * 4 + 1]; a2 = s[c * 4 + 2]; a3 = s[c * 4 + 3];
      o[c * 4] = M14[a0] ^ M11[a1] ^ M13[a2] ^ M9[a3];
      o[c * 4 + 1] = M9[a0] ^ M14[a1] ^ M11[a2] ^ M13[a3];
      o[c * 4 + 2] = M13[a0] ^ M9[a1] ^ M14[a2] ^ M11[a3];
      o[c * 4 + 3] = M11[a0] ^ M13[a1] ^ M9[a2] ^ M14[a3];
    }
    s = o;
  }
  for (r = 1; r < 4; r++) {
    row = [s[0 * 4 + r], s[1 * 4 + r], s[2 * 4 + r], s[3 * 4 + r]];
    for (c = 0; c < 4; c++) s[c * 4 + r] = row[(c - r + 4) % 4];
  }
  for (c = 0; c < 16; c++) s[c] = IB[s[c]];
  ark(0);
  o = new Array(16);
  for (c = 0; c < 4; c++) for (r = 0; r < 4; r++) o[r + 4 * c] = s[c * 4 + r];
  return o;
}
function keyBytes(str) { var k = []; for (var i = 0; i < 16; i++) k.push(str.charCodeAt(i) & 0xff); return k; }
var B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
function b64dec(s) {
  var m = {}, out = [], buf = 0, bits = 0, i;
  for (i = 0; i < 64; i++) m[B64.charAt(i)] = i;
  s = String(s).replace(/[\s\r\n]+/g, '');
  for (i = 0; i < s.length; i++) {
    var ch = s.charAt(i);
    if (ch === '=') break;
    var v = m[ch];
    if (v === undefined) return null;
    buf = (buf << 6) | v; bits += 6;
    if (bits >= 8) { bits -= 8; out.push((buf >> bits) & 0xff); }
  }
  return out;
}
function b64enc(b) {
  var out = '', i;
  for (i = 0; i < b.length; i += 3) {
    var n = (b[i] << 16) | ((b[i + 1] || 0) << 8) | (b[i + 2] || 0);
    out += B64.charAt((n >> 18) & 63) + B64.charAt((n >> 12) & 63) +
           (i + 1 < b.length ? B64.charAt((n >> 6) & 63) : '=') +
           (i + 2 < b.length ? B64.charAt(n & 63) : '=');
  }
  return out;
}
function u8dec(b) {
  var s = '', i = 0;
  while (i < b.length) {
    var c = b[i++];
    if (c < 0x80) s += String.fromCharCode(c);
    else if (c < 0xE0) s += String.fromCharCode(((c & 0x1F) << 6) | (b[i++] & 0x3F));
    else if (c < 0xF0) s += String.fromCharCode(((c & 0x0F) << 12) | ((b[i++] & 0x3F) << 6) | (b[i++] & 0x3F));
    else {
      var cp = ((c & 0x07) << 18) | ((b[i++] & 0x3F) << 12) | ((b[i++] & 0x3F) << 6) | (b[i++] & 0x3F);
      cp -= 0x10000;
      s += String.fromCharCode(0xD800 + (cp >> 10), 0xDC00 + (cp & 0x3FF));
    }
  }
  return s;
}
function u8enc(s) {
  var out = [];
  for (var i = 0; i < s.length; i++) {
    var c = s.charCodeAt(i);
    if (c < 0x80) out.push(c);
    else if (c < 0x800) out.push(0xC0 | (c >> 6), 0x80 | (c & 0x3F));
    else if (c >= 0xD800 && c <= 0xDBFF) {
      var c2 = s.charCodeAt(++i), cp = 0x10000 + ((c & 0x3FF) << 10) + (c2 & 0x3FF);
      out.push(0xF0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3F), 0x80 | ((cp >> 6) & 0x3F), 0x80 | (cp & 0x3F));
    } else out.push(0xE0 | (c >> 12), 0x80 | ((c >> 6) & 0x3F), 0x80 | (c & 0x3F));
  }
  return out;
}
function md5hex(str) {
  var bytes = u8enc(str), K = [], i, j;
  var SH = [7,12,17,22,7,12,17,22,7,12,17,22,7,12,17,22,
            5,9,14,20,5,9,14,20,5,9,14,20,5,9,14,20,
            4,11,16,23,4,11,16,23,4,11,16,23,4,11,16,23,
            6,10,15,21,6,10,15,21,6,10,15,21,6,10,15,21];
  for (i = 0; i < 64; i++) K[i] = Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296) | 0;
  var len = bytes.length, nlen = (((len + 8) >> 6) + 1) << 4, w = new Array(nlen);
  for (i = 0; i < nlen; i++) w[i] = 0;
  for (i = 0; i < len; i++) w[i >> 2] |= (bytes[i] & 0xff) << ((i % 4) * 8);
  w[len >> 2] |= 0x80 << ((len % 4) * 8);
  w[nlen - 2] = (len * 8) | 0;
  w[nlen - 1] = Math.floor(len / 536870912);
  var a = 0x67452301, b = 0xefcdab89 | 0, c0 = 0x98badcfe | 0, d = 0x10325476;
  function rl(x, c) { return (x << c) | (x >>> (32 - c)); }
  for (i = 0; i < nlen; i += 16) {
    var A = a, B = b, C = c0, D = d, f, g;
    for (j = 0; j < 64; j++) {
      if (j < 16) { f = (B & C) | (~B & D); g = j; }
      else if (j < 32) { f = (D & B) | (~D & C); g = (5 * j + 1) % 16; }
      else if (j < 48) { f = B ^ C ^ D; g = (3 * j + 5) % 16; }
      else { f = C ^ (B | ~D); g = (7 * j) % 16; }
      var t = D; D = C; C = B;
      var x = (A + f + K[j] + (w[i + g] | 0)) | 0;
      B = (B + rl(x, SH[j])) | 0; A = t;
    }
    a = (a + A) | 0; b = (b + B) | 0; c0 = (c0 + C) | 0; d = (d + D) | 0;
  }
  function le(n) { var s = ''; for (var k = 0; k < 4; k++) s += ('0' + ((n >>> (k * 8)) & 0xff).toString(16)).slice(-2); return s; }
  return le(a) + le(b) + le(c0) + le(d);
}
function pget(k) { try { var v = $prefs.valueForKey(k); return v ? JSON.parse(v) : null; } catch (e) { return null; } }
function pset(k, v) { try { $prefs.setValueForKey(JSON.stringify(v), k); } catch (e) {} }
function parseQuery(u) {
  var o = {}, i = u.indexOf('?');
  if (i < 0) return o;
  var qs = u.slice(i + 1).split('&');
  for (var k = 0; k < qs.length; k++) {
    if (!qs[k]) continue;
    var p = qs[k].indexOf('=');
    o[decodeURIComponent(p < 0 ? qs[k] : qs[k].slice(0, p))] = p < 0 ? '' : decodeURIComponent(qs[k].slice(p + 1));
  }
  return o;
}
function decodeAny(body) {
  var t = String(body).replace(/^\s+/, '');
  if (t.charAt(0) === '{') { try { return { obj: JSON.parse(t), mode: 'json' }; } catch (e) {} }
  var raw = b64dec(body);
  if (!raw || !raw.length) return null;
  var w = aesW(keyBytes(AES_KEY)), pt = [];
  for (var i = 0; i + 16 <= raw.length; i += 16) pt = pt.concat(aesDec(raw.slice(i, i + 16), w));
  var txt = u8dec(pt), o = null;
  try { o = JSON.parse(txt.trim()); } catch (e2) { try { o = JSON.parse(txt); } catch (e3) { return null; } }
  return { obj: o, mode: 'aes' };
}
function encodeAny(obj, mode) {
  if (mode === 'json') return JSON.stringify(obj);
  var s = JSON.stringify(obj, null, 2), b = u8enc(s), i;
  while (b.length % 16) b.push(9);
  var w = aesW(keyBytes(AES_KEY)), out = [];
  for (i = 0; i < b.length; i += 16) out = out.concat(aesEnc(b.slice(i, i + 16), w));
  return b64enc(out);
}
function hhmm(ts) {
  if (!ts || ts < 0) return '';
  var d = new Date(ts * 1000), h = d.getHours(), m = d.getMinutes();
  return (h < 10 ? '0' + h : h) + ':' + (m < 10 ? '0' + m : m);
}
function ymd(d) { var m = d.getMonth() + 1, x = d.getDate(); return d.getFullYear() + '-' + (m < 10 ? '0' + m : m) + '-' + (x < 10 ? '0' + x : x); }
function learnPax(pax, data, today) {
  var arrs = [data.list, data.preFly, data.preFlight, data.prolist, data.queueList], n = 0;
  for (var i = 0; i < arrs.length; i++) {
    var a = arrs[i];
    if (!Array.isArray(a)) continue;
    for (var j = 0; j < a.length; j++) {
      var it = a[j];
      if (!it || typeof it !== 'object') continue;
      var fn = String(it.fnum || it.flightNumber || '').toUpperCase().replace(/\s+/g, '');
      if (!fn) continue;
      if (!it.passager && !it.yw) continue;
      var oldp = pax[fn] || {};
      pax[fn] = { p: it.passager || oldp.p || '', y: it.yw || oldp.y || '', d: today };
      n++;
    }
  }
  return n;
}
function apiGet(path, params, cb) {
  var p = {}, k, i;
  for (k in params) if (Object.prototype.hasOwnProperty.call(params, k)) p[k] = params[k];
  var ks = Object.keys(p).sort(), a = [];
  for (i = 0; i < ks.length; i++) a.push(ks[i] + '=' + p[ks[i]]);
  p.signature = md5hex(a.join('&') + SK);
  var qs = [];
  ks = Object.keys(p).sort();
  for (i = 0; i < ks.length; i++) qs.push(ks[i] + '=' + p[ks[i]]);
  console.log('[feeyo v41] GET ' + path + ' timeNode=' + params.timeNode + ' k=' + ks.length);
  console.log('[feeyo v41] outUrl=' + ('https://app.variflight.com' + path + '?' + qs.join('&')).slice(0, 700));
  $task.fetch({
    url: 'https://app.variflight.com' + path + '?' + qs.join('&'),
    headers: { 'User-Agent': UA, 'Accept': '*/*' }
  }).then(function (r) {
    var o = null;
    try { o = JSON.parse(r.body); } catch (e) {}
    console.log('[feeyo v41] resp code=' + (o ? o.code : 'parse_fail')
      + ' n=' + (o && o.data && o.data.list ? o.data.list.length : -1)
      + ' head=' + String(r.body || '').slice(0, 60).replace(/\s+/g, ' '));
    cb(o);
  }, function (e) {
    console.log('[feeyo v41] fetch 失败: ' + (e && e.message ? e.message : e));
    cb(null);
  });
}
(function () {
  try {
  var url = ($request && $request.url) || '';
  if (/\/(airport\/screenList|airport\/quantizeScreenList|v4\/airport\/overviewv6)/i.test(url)) {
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
    console.log('[feeyo v41] cap ' + String(url).replace(/^https?:\/\/[^\/]+/, '').split('?')[0]
      + ' found=' + found2.length + ' +' + cadd2 + ' total=' + tot2
      + ' t=' + (clo2 ? hhmm(clo2) : '?') + '~' + (chi2 ? hhmm(chi2) : '?'));
    $done({});
    return;
  }
  var CAP_KEY = 'feeyo_cap_v37';
  if (/\/airport\/screenList/i.test(url)) {
    var cs = ($response && typeof $response.body === 'string') ? $response.body : '';
    var cdec = decodeAny(cs);
    if (!cdec || !cdec.obj) { $done({}); return; }
    var cdata = (cdec.obj.data && typeof cdec.obj.data === 'object') ? cdec.obj.data : cdec.obj;
    var clist = cdata.list;
    var cq = parseQuery(url), capt = String(cq.airport || '').toUpperCase();
    if (!capt || !Array.isArray(clist) || !clist.length) { $done({}); return; }
    var cday = ymd(new Date()), cap = pget(CAP_KEY) || {}, ckey = capt + '_' + cday;
    var cent = cap[ckey] || { items: [] }, chave = {}, i2;
    for (i2 = 0; i2 < cent.items.length; i2++) chave[cent.items[i2].fn] = 1;
    var cadd = 0, clo = 0, chi = 0;
    for (i2 = 0; i2 < clist.length; i2++) {
      var cx = clist[i2];
      var cfn = String(cx.flightNumber || '').toUpperCase();
      if (!cfn || chave[cfn]) continue;
      if (cx.arrivalCode && String(cx.arrivalCode).toUpperCase() !== capt) continue;
      var cts = Number(cx.arrivalEstimateTimestamp) || Number(cx.arrivalPlanTimestamp) || 0;
      if (cts && cts < Date.now() / 1000 - 600) continue;
      chave[cfn] = 1;
      cent.items.push({ fn: cfn, ts: cts, src: cx });
      cadd++;
      if (cts) { if (!clo || cts < clo) clo = cts; if (cts > chi) chi = cts; }
    }
    cent.t = Date.now();
    cap[ckey] = cent;
    pset(CAP_KEY, cap);
    console.log('[feeyo v41] cap apt=' + capt + ' len=' + clist.length + ' +' + cadd
      + ' total=' + cent.items.length + ' t=' + (clo ? hhmm(clo) : '?') + '~' + (chi ? hhmm(chi) : '?')
      + ' tn=' + cq.timeNode + ' out=' + cq.out);
    $done({});
    return;
  }
  if (!/\/airport\/(in|out)queuev5/i.test(url)) {
    var p2 = String(url).replace(/^https?:\/\/[^\/]+/, '').split('?')[0];
    var seeMap = pget('feeyo_see_v38') || {};
    var nowS = Math.floor(Date.now() / 1000);
    if (!seeMap[p2] || (nowS - seeMap[p2]) > 60) {
      if (Object.keys(seeMap).length > 150) seeMap = {};
      seeMap[p2] = nowS;
      pset('feeyo_see_v38', seeMap);
      var b2 = ($response && typeof $response.body === 'string') ? $response.body : '';
      var k2 = 'other';
      if (b2.charAt(0) === '{' || b2.charAt(0) === '[') k2 = 'json';
      else if (!b2.length) k2 = 'empty';
      else if (/^[A-Za-z0-9+\/=\s]{40,}$/.test(b2)) k2 = 'b64/aes';
      console.log('[feeyo v41] see ' + p2.slice(0, 90) + ' '
        + (($request && $request.method) || 'GET') + ' len=' + b2.length + ' ' + k2);
    }
    $done({});
    return;
  }
  var body = ($response && typeof $response.body === 'string') ? $response.body : '';
  if (!/\/airport\/inqueuev5/i.test(url) || !body) { $done({}); return; }
  var dec = decodeAny(body);
  if (!dec || !dec.obj) { $done({}); return; }
  var obj = dec.obj, data = (obj.data && typeof obj.data === 'object') ? obj.data : obj;
  if (!Array.isArray(data.list) || !data.list.length) { $done({}); return; }
  var today = ymd(new Date());
  try {
    var L0 = data.list || [];
    var tt0 = 0, tt1 = 0, li0;
    for (li0 = 0; li0 < L0.length; li0++) {
      var ts0 = Number(L0[li0].arrivalEstimateTimestamp) || Number(L0[li0].arrivalPlanTimestamp) || 0;
      if (ts0) { if (!tt0 || ts0 < tt0) tt0 = ts0; if (ts0 > tt1) tt1 = ts0; }
    }
    var lastIt = L0[L0.length - 1] || {};
    var flagStr = [], kk0;
    for (kk0 in lastIt) {
      if (/lock|vip|pro|hide|show|type|flag|price|right|level|auth|limit/i.test(kk0)) {
        flagStr.push(kk0 + '=' + JSON.stringify(lastIt[kk0]));
      }
    }
    var tail = [], ti0;
    for (ti0 = Math.max(0, L0.length - 4); ti0 < L0.length; ti0++) {
      tail.push(String(L0[ti0].fnum || L0[ti0].flightNumber || '?') + '@'
        + (L0[ti0].arrEst || (L0[ti0].arrivalPlanTimestamp ? hhmm(L0[ti0].arrivalPlanTimestamp) : '?')));
    }
    console.log('[feeyo v41] list n=' + L0.length
      + ' t=' + (tt0 ? hhmm(tt0) : '?') + '~' + (tt1 ? hhmm(tt1) : '?')
      + ' tail=' + tail.join(','));
    console.log('[feeyo v41] lastKeys=' + Object.keys(lastIt).join(','));
    console.log('[feeyo v41] flags=' + flagStr.join(' '));
  } catch (e0) {
    console.log('[feeyo v41] inspect err ' + e0);
  }
  var pax = pget(PAX_KEY) || {};
  learnPax(pax, data, today);
  pset(PAX_KEY, pax);
  var q = parseQuery(url), apt = String(q.airport || '').toUpperCase();
  if (!apt) { $done({}); return; }
  var today = ymd(new Date()), landed = {}, i;
  var pf = data.preFly || data.preFlight || [];
  for (i = 0; i < pf.length; i++) { var f = String(pf[i].fnum || '').toUpperCase(); if (f) landed[f] = 1; }
  var poolKey = apt + '_' + today, pool = pget(POOL_KEY) || {}, ent = pool[poolKey];
  var capAll = pget(CAP_KEY) || {};
  var capEnt = capAll[apt + '_' + today];
  var out0 = {}, mi;
  if (capEnt && capEnt.items && capEnt.items.length) {
    for (mi = 0; mi < capEnt.items.length; mi++) out0[capEnt.items[mi].fn] = capEnt.items[mi].src;
    console.log('[feeyo v41] merge from pool=' + capEnt.items.length + ' 条');
  } else {
    console.log('[feeyo v41] 池子为空：先去「机场 → 大屏/航班动态」翻一下，让 App 自己请求 screenList');
  }
  var bp = {}, keep = ['airport','appKey','appType','arr','channelID','date','dep','device','deviceID',
    'deviceType','deviceVersion','devicetimezone','fnum','isVip','isYn','language','lat','lng','memberLevel',
    'proplus','token','uid','uniqueID','userLevel','version'];
  for (i = 0; i < keep.length; i++) if (q[keep[i]] !== undefined) bp[keep[i]] = q[keep[i]];
  console.log('[feeyo v41] hit apt=' + apt + ' list=' + data.list.length + ' mode=' + dec.mode);
  console.log('[feeyo v41] hkeys=' + Object.keys(($request && $request.headers) || {}).sort().join(','));
  console.log('[feeyo v41] qkeys=' + Object.keys(q).sort().join(',')
    + ' lvl=' + q.memberLevel + ' isVip=' + q.isVip + ' proplus=' + q.proplus
    + ' token=' + (q.token ? 1 : 0) + ' uid=' + (q.uid ? 1 : 0) + ' unique=' + (q.uniqueID ? 1 : 0)
    + ' dev=' + (q.deviceID ? 1 : 0) + ' ver=' + q.version);
  console.log('[feeyo v41] tip=' + JSON.stringify(data.tip || '') + ' pro=' + JSON.stringify(data.proplus || null)
    + ' speed=' + JSON.stringify(data.speed || '') + ' pt=' + (data.passengerTraffic ? 1 : 0));
  if (ent && ent.items && ent.items.length && (Date.now() - ent.t) < POOL_TTL) {
    console.log('[feeyo v41] cache hit ' + ent.items.length + ' 条');
    emit(ent.items, 'cache');
    return;
  }
  var busyAt = Number(pget(BUSY_KEY) || 0);
  if (busyAt && (Date.now() - busyAt) < 8000) {
    console.log('[feeyo v41] 上一轮还在拉，先放行原响应');
    $done({});
    return;
  }
  pset(BUSY_KEY, Date.now());
  /* 起点：只可能留下来的航班最早也在 1 小时前，从那里起步能少翻 4~5 页 */
  var midnight = (function () { var d = new Date(); d.setHours(0, 0, 0, 0); return Math.floor(d.getTime() / 1000); })();
  var nowSec = Math.floor(Date.now() / 1000);
  var cursor = Math.max(midnight, nowSec - 3600);
  var _nowMs = Date.now(), _sec = Math.floor(_nowMs / 1000);
  bp.reqid = '2-' + _sec + '-' + (_sec * 1000 + (_nowMs % 1000));
  console.log('[feeyo v41] reqid=' + bp.reqid
    + ' tokSpecial=' + (/[^A-Za-z0-9]/.test(String(bp.token || '')) ? 1 : 0)
    + ' tokLen=' + String(bp.token || '').length
    + ' keys=' + Object.keys(bp).sort().join(','));
  var out = {}, seen = {}, pages = 0, maxPages = 0, retried = true;
  for (var mkey in out0) out[mkey] = out0[mkey];
  function step() {
    if (pages >= maxPages) { return finish(); }
    var params = {}, k;
    for (k in bp) params[k] = bp[k];
    params.out = '0';
    params.timeNode = String(cursor);
    pages++;
    apiGet('/airport/screenList', params, function (r) {
      if (!r || r.code !== 0 || !r.data || !Array.isArray(r.data.list) || !r.data.list.length) {
        if (r && r.code !== 0) console.log('[feeyo v41] screenList code=' + r.code + '（515=会话锁，稍后自愈）');
        return finish();
      }
      var lst = r.data.list, last = 0;
      for (var j = 0; j < lst.length; j++) {
        var x = lst[j], num = String(x.flightNumber || '').toUpperCase();
        var ap = x.arrivalPlanTimestamp || 0;
        if (ap > last) last = ap;
        if (!num || seen[num]) continue;
        if (x.arrivalCode && String(x.arrivalCode).toUpperCase() !== apt) continue;
        seen[num] = 1; out[num] = x;
      }
      if (!last || last + 60 <= cursor) return finish();
      cursor = last + 60;
      step();
    });
  }
  function finish() {
    var items = buildItems(), k;
    if (!items.length && !retried) {
      retried = true;
      pages = 0;
      maxPages = 14;
      cursor = midnight;
      console.log('[feeyo v41] 首页为空，改从当天 00:00 兜底重翻');
      return step();
    }
    if (!items.length && ent && ent.items && ent.items.length) {
      items = ent.items;
      console.log('[feeyo v41] screenList 无数据，回退当日缓存池 ' + items.length + ' 条');
    }
    pset(BUSY_KEY, 0);
    console.log('[feeyo v41] fresh pages=' + pages + ' items=' + items.length);
    if (items.length) {
      pool[poolKey] = { t: Date.now(), items: items };
      pset(POOL_KEY, pool);
    }
    emit(items, 'pool' + pages);
  }
  function buildItems() {
    var items = [], k;
    for (k in out) {
      var x = out[k], st = String(x.flightStatus || '');
      if (/取消|cancel/i.test(st) || /^(到达|已到达|落地|已落地)$/.test(st)) continue;
      if (x.arrivalActualTimestamp) continue;
      var est = x.arrivalEstimateTimestamp, plan = x.arrivalPlanTimestamp || 0;
      var ts = (est && est > 0) ? est : plan;
      if (!ts || ts <= 0) continue;
      if (ts < Date.now() / 1000 - 600) continue;
      var pc = pax[k] || {};
      var sameDay = !pc.d || pc.d === today;
      items.push({ fn: k, ts: ts, plan: plan, est: est, dep: x.departureCode || '', arr: x.arrivalCode || '',
        depName: x.departure || '', status: st,
        passager: sameDay ? (pc.p || '') : '', yw: sameDay ? (pc.y || '') : '', src: x });
    }
    return items;
  }
  function mk(tpl, it) {
    var o = {};
    for (var tk in tpl) {
      if (!Object.prototype.hasOwnProperty.call(tpl, tk)) continue;
      var lk = tk.toLowerCase(), v;
      if (/^(fnum|flightnum|flightno|flightnumber)$/.test(lk)) v = it.fn;
      else if (/^(dep|depcode|departurecode)$/.test(lk)) v = it.dep;
      else if (/^(arr|arrcode|arrivalcode)$/.test(lk)) v = it.arr;
      else if (/^(departure|depcityname)$/.test(lk)) v = it.depName;
      else if (/^flightstatus$/.test(lk)) v = it.status;
      else if (/^arrest$/.test(lk)) v = hhmm(it.ts);
      else if (/^(passager|passagernum)$/.test(lk)) v = it.passager;
      else if (/^(yw|delay)$/.test(lk)) v = it.yw;
      else if (/^date$/.test(lk)) v = today;
      else if (/^arrivalplantimestamp$/.test(lk)) v = it.plan;
      else if (/^arrivalestimatetimestamp$/.test(lk)) v = it.est;
      else if (/^(terminal|arrivalterminal)$/.test(lk)) v = it.src ? (it.src.arrivalTerminal || '') : '';
      else if (/^departureterminal$/.test(lk)) v = it.src ? (it.src.departureTerminal || '') : '';
      else if (/^boardinggate$/.test(lk)) v = it.src ? (it.src.boardingGate || '') : '';
      else if (/^checkintable$/.test(lk)) v = it.src ? (it.src.checkinTable || '') : '';
      else if (/^baggageturntable$/.test(lk)) v = it.src ? (it.src.baggageTurntable || '') : '';
      else if (/^aircraftnumber$/.test(lk)) v = it.src ? (it.src.aircraftNumber || '') : '';
      else if (/^airlinesname$/.test(lk)) v = it.src ? (it.src.airlinesName || '') : '';
      else if (/^flightstatuscode$/.test(lk)) v = it.src ? (it.src.flightStatusCode || '') : '';
      else if (/^color$/.test(lk)) v = it.src ? (it.src.color || '') : '';
      else if (/^isstop$/.test(lk)) v = it.src ? (typeof it.src.isStop === 'boolean' ? it.src.isStop : false) : false;
      else if (/^jumpurl$/.test(lk)) v = it.src ? (it.src.jumpUrl || '') : '';
      else if (/^arrival$/.test(lk)) v = it.src ? (it.src.arrival || '') : '';
      else if (/timestamp$/.test(lk)) v = 0;
      else if (typeof tpl[tk] === 'number') v = 0;
      else if (typeof tpl[tk] === 'boolean') v = false;
      else v = '';
      o[tk] = v;
    }
    return o;
  }
  function skey(o) {
    var ts = Number(o.arrivalEstimateTimestamp) || 0;
    if (ts <= 0) ts = Number(o.arrivalPlanTimestamp) || 0;
    if (ts > 0) return ts;
    var s = String(o.arrEst || ''), m = s.match(/^(\d{1,2}):(\d{2})$/);
    if (m) { var d = new Date(); d.setHours(Number(m[1]), Number(m[2]), 0, 0); return Math.floor(d.getTime() / 1000); }
    m = s.match(/^(\d+)分钟前$/); if (m) return Math.floor(Date.now() / 1000) - Number(m[1]) * 60;
    m = s.match(/^(\d+)分钟后$/); if (m) return Math.floor(Date.now() / 1000) + Number(m[1]) * 60;
    return 9e12;
  }
  function emit(items, tag) {
    var tpl = data.list[0], have = {}, i, all = data.list.slice(0), extra = 0;
    for (i = 0; i < data.list.length; i++) {
      var hn = String(data.list[i].fnum || data.list[i].flightNumber || '').toUpperCase();
      if (hn) have[hn] = 1;
    }
    for (i = 0; i < items.length; i++) {
      var it = items[i];
      if (have[it.fn] || landed[it.fn]) continue;
      have[it.fn] = 1;
      all.push(mk(tpl, it));
      extra++;
    }
    all.sort(function (a, b) { return skey(a) - skey(b); });
    data.list = all;
    var capAll3 = pget('feeyo_cap_v37') || {};
    var ent3 = capAll3[apt + '_' + today], cn3 = 0, lo3 = 0, hi3 = 0, q3;
    if (ent3 && ent3.items) {
      cn3 = ent3.items.length;
      for (q3 = 0; q3 < ent3.items.length; q3++) {
        var t3 = ent3.items[q3].ts;
        if (t3) { if (!lo3 || t3 < lo3) lo3 = t3; if (t3 > hi3) hi3 = t3; }
      }
    }
    if ('tip' in data) {
      data.tip = cn3
        ? ('已补 ' + extra + ' 条 · 池子 ' + cn3 + ' 条 · ' + hhmm(lo3) + '~' + hhmm(hi3))
        : '池子为空：打开「机场 → 珠海金湾 → 大屏」往下滑几屏';
    }

    if ('showPassager' in data) data.showPassager = true;
    if ('showTerminal' in data) data.showTerminal = true;
    if ('notifyState' in data) data.notifyState = false;
    if (data.proplus && typeof data.proplus === 'object') { data.proplus.status = 1; data.proplus.explain = ''; }
    if (!extra) {
      console.log('[feeyo v41] ' + apt + ' ' + tag + ' 无新增，仅更新提示');
      pset(BUSY_KEY, 0);
      var ob0 = null;
      try { ob0 = encodeAny(obj, dec.mode); } catch (e0) { ob0 = null; }
      if (ob0) $done({ body: ob0, headers: $response.headers });
      else $done({});
      return;
    }
    var ob;
    try { ob = encodeAny(obj, dec.mode); } catch (e) {
      console.log('[feeyo v41] encode 失败: ' + e);
      ob = body;
    }
    console.log('[feeyo v41] ' + apt + ' ' + tag + ' total=' + all.length + ' +' + extra + ' len=' + ob.length);
    $done({ body: ob, headers: $response.headers });
  }
  step();
} catch (e) {
    console.log('[feeyo v41] err=' + (e && e.message ? e.message : e));
    try { $done({}); } catch (e2) {}
  }
})();
