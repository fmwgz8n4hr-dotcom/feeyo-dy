/* FeeyoV25.dylib —— 飞常准 进港排队「全天」补全（进程内实现）
 *
 * 与 QX 脚本 feeyo_v25.js 等价：拦截 /airport/inqueuev5 的响应，
 * 主动翻 /airport/screenList 取全天到达，合并排序、乘客数/延误回填、按原格式回写。
 *
 * 编译：clang -target arm64-apple-ios14.0 -dynamiclib -fuse-ld=lld -nostdlib \
 *        -undefined dynamic_lookup -fobjc-arc（见 build.sh）
 */
#import "fnd.h"
#import "md5.h"

static NSString *const kSK   = @"veoxpcaCPEmj9jeHc7ya4yoAb8UuzXrD";
static const char     kAESKey[17] = "ce77c4ff557fb4b1";
static NSString *const kPaxKey  = @"feeyo_pax_v26";
static NSString *const kPoolKey = @"feeyo_pool_v26";
static NSString *const kMark    = @"X-Feeyo-Internal";
static NSString *const kUA = @"Mozilla/5.0 (iPhone; CPU iPhone OS 17_1_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148";
static const double kPoolTTL = 150000.0;

static void fd_log(NSString *s)
{
    NSLog(@@"[feeyo v40] %@", s ?: @"(nil)");
}

/* ---------- 基础工具 ---------- */

static NSString *fd_str(id v)
{
    if (!v) return nil;
    if ([v isKindOfClass:[NSString class]]) return (NSString *)v;
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v stringValue];
    return nil;
}

static BOOL fd_in(NSString *s, NSArray *set)
{
    for (NSUInteger i = 0; i < [set count]; i++) {
        if ([s isEqualToString:(NSString *)[set objectAtIndex:i]]) return YES;
    }
    return NO;
}

static NSString *fd_trim(NSString *s)
{
    if (!s) return @"";
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}


static NSString *fd_md5hex(NSString *s)
{
    NSData *d = [s dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char md[16];
    fd_md5_raw((const unsigned char *)[d bytes], (unsigned int)[d length], md);
    char hex[33];
    for (int i = 0; i < 16; i++) snprintf(hex + i * 2, 3, "%02x", md[i]);
    hex[32] = 0;
    return [NSString stringWithUTF8String:hex];
}

static NSData *fd_aes(NSData *in, BOOL dec)
{
    if (!in || [in length] == 0) return nil;
    size_t cap = [in length] + 16;
    NSMutableData *out = [NSMutableData dataWithCapacity:cap];
    [out setLength:cap];
    size_t moved = 0;
    CCCrypt(dec ? kCCDecrypt : kCCEncrypt, kCCAlgorithmAES, kCCOptionECBMode,
            kAESKey, 16, NULL, [in bytes], [in length],
            [out mutableBytes], cap, &moved);
    [out setLength:moved];
    return out;
}

static id fd_json_parse(NSString *s)
{
    if (!s || [s length] == 0) return nil;
    NSError *err = nil;
    id r = [NSJSONSerialization JSONObjectWithData:[s dataUsingEncoding:NSUTF8StringEncoding]
                                           options:NSJSONReadingMutableContainers
                                             error:&err];
    return r;
}

/* 返回 @[根对象, 模式] 模式为 @"json" 或 @"aes" */
static NSArray *fd_decode(NSString *body)
{
    NSString *t = fd_trim(body);
    if ([t hasPrefix:@"{"]) {
        id o = fd_json_parse(t);
        if ([o isKindOfClass:[NSDictionary class]]) return @[o, @"json"];
    }
    NSString *b64 = [t stringByReplacingOccurrencesOfString:@"\n" withString:@""];
    b64 = [b64 stringByReplacingOccurrencesOfString:@"\r" withString:@""];
    b64 = [b64 stringByReplacingOccurrencesOfString:@" " withString:@""];
    NSData *raw = [[NSData alloc] initWithBase64EncodedString:b64 options:1];
    if (!raw) raw = [[NSData alloc] initWithBase64EncodedString:b64 options:0];
    if (!raw || [raw length] < 16 || ([raw length] % 16) != 0) return nil;
    NSData *pt = fd_aes(raw, YES);
    if (!pt || [pt length] == 0) return nil;
    NSString *txt = [[NSString alloc] initWithData:pt encoding:NSUTF8StringEncoding];
    if (!txt) return nil;
    id o = fd_json_parse(fd_trim(txt));
    if ([o isKindOfClass:[NSDictionary class]]) return @[o, @"aes"];
    id o2 = fd_json_parse(txt);
    if ([o2 isKindOfClass:[NSDictionary class]]) return @[o2, @"aes"];
    return nil;
}

static NSString *fd_encode(id obj, NSString *mode)
{
    NSError *err = nil;
    if ([mode isEqualToString:@"json"]) {
        NSData *d = [NSJSONSerialization dataWithJSONObject:obj options:0 error:&err];
        if (!d) return nil;
        return [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
    }
    NSData *jd = [NSJSONSerialization dataWithJSONObject:obj options:NSJSONWritingPrettyPrinted error:&err];
    if (!jd) return nil;
    NSUInteger padded = (([jd length] + 15) / 16) * 16;
    NSMutableData *buf = [NSMutableData dataWithCapacity:padded];
    [buf appendData:jd];
    while ([buf length] < padded) {
        unsigned char nine = 9;
        [buf appendBytes:&nine length:1];
    }
    NSData *ct = fd_aes(buf, NO);
    if (!ct) return nil;
    return [ct base64EncodedStringWithOptions:0];
}

static NSMutableDictionary *fd_query(NSString *url)
{
    NSMutableDictionary *o = [NSMutableDictionary dictionary];
    if (!url) return o;
    NSArray *parts = [url componentsSeparatedByString:@"?"];
    if ([parts count] < 2) return o;
    NSString *qs = [parts objectAtIndex:1];
    NSArray *pairs = [qs componentsSeparatedByString:@"&"];
    for (NSUInteger i = 0; i < [pairs count]; i++) {
        NSString *kv = [pairs objectAtIndex:i];
        if ([kv length] == 0) continue;
        NSArray *one = [kv componentsSeparatedByString:@"="];
        NSString *rk = [one objectAtIndex:0];
        NSString *dk = [rk stringByRemovingPercentEncoding];
        NSString *k = dk ? dk : rk;
        NSMutableString *rv = [NSMutableString string];
        for (NSUInteger j = 1; j < [one count]; j++) {
            if (j > 1) [rv appendString:@"="];
            [rv appendString:[one objectAtIndex:j]];
        }
        NSString *dv = [rv stringByRemovingPercentEncoding];
        [o setObject:(dv ? dv : rv) forKey:k];
    }
    return o;
}


static NSString *fd_fnum(id it)
{
    if (![it isKindOfClass:[NSDictionary class]]) return nil;
    NSString *fn = fd_str([(NSDictionary *)it objectForKey:@"fnum"]);
    if (!fn) fn = fd_str([(NSDictionary *)it objectForKey:@"flightNumber"]);
    if (!fn) return nil;
    fn = [fn uppercaseString];
    fn = [fn stringByReplacingOccurrencesOfString:@" " withString:@""];
    return [fn length] ? fn : nil;
}

static NSString *fd_ymd(void)
{
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    [f setDateFormat:@"yyyy-MM-dd"];
    return [f stringFromDate:[NSDate date]];
}

static NSString *fd_hhmm(double ts)
{
    if (ts <= 0) return @"";
    NSDate *d = [NSDate dateWithTimeIntervalSince1970:ts];
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    [f setDateFormat:@"HH:mm"];
    return [f stringFromDate:d];
}

static double fd_today_start(void)
{
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    [f setDateFormat:@"yyyy-MM-dd 00:00:00"];
    NSString *s = [f stringFromDate:[NSDate date]];
    NSDate *d = [f dateFromString:s];
    return d ? [d timeIntervalSince1970] : 0;
}

/* 只可能被 seen 之后的过滤保留下来的航班，最早也在 1 小时前，从那里起翻能少翻 4~5 页 */
static double fd_start_cursor(void)
{
    double t0 = fd_today_start();
    double t = [[NSDate date] timeIntervalSince1970] - 3600.0;
    return (t > t0) ? t : t0;
}


static int fd_learn(NSMutableDictionary *pax, NSDictionary *data, NSString *today)
{
    NSArray *keys = @[@"list", @"preFly", @"preFlight", @"prolist", @"queueList"];
    int n = 0;
    for (NSUInteger i = 0; i < [keys count]; i++) {
        id a = [data objectForKey:[keys objectAtIndex:i]];
        if (![a isKindOfClass:[NSArray class]]) continue;
        for (NSUInteger j = 0; j < [(NSArray *)a count]; j++) {
            id it = [(NSArray *)a objectAtIndex:j];
            if (![it isKindOfClass:[NSDictionary class]]) continue;
            NSString *fn = fd_fnum(it);
            if (!fn) continue;
            NSString *p = fd_str([(NSDictionary *)it objectForKey:@"passager"]);
            NSString *y = fd_str([(NSDictionary *)it objectForKey:@"yw"]);
            if (!p && !y) continue;
            NSDictionary *old = [pax objectForKey:fn];
            NSString *op = fd_str([old objectForKey:@"p"]);
            NSString *oy = fd_str([old objectForKey:@"y"]);
            if (!p || [p length] == 0) p = (op ? op : @"");
            if (!y || [y length] == 0) y = (oy ? oy : @"");
            [pax setObject:@{ @"p": p, @"y": y, @"d": (today ? today : @"") } forKey:fn];
            n++;
        }
    }
    return n;
}

/* 只保留 plist 可存的键值，避免 NSNull 让 NSUserDefaults 抛异常 */
static NSDictionary *fd_plist_safe(id d)
{
    if (![d isKindOfClass:[NSDictionary class]]) return nil;
    NSMutableDictionary *o = [NSMutableDictionary dictionary];
    NSArray *ks = [(NSDictionary *)d allKeys];
    for (NSUInteger i = 0; i < [ks count]; i++) {
        id k = [ks objectAtIndex:i];
        if (![k isKindOfClass:[NSString class]]) continue;
        id v = [(NSDictionary *)d objectForKey:k];
        if ([v isKindOfClass:[NSString class]] || [v isKindOfClass:[NSNumber class]]) {
            [o setObject:v forKey:(NSString *)k];
        }
    }
    return [o count] ? o : nil;
}


/* ---------- HTTP ---------- */

static void fd_api_get(NSDictionary *params, void (^cb)(NSDictionary *json))
{
    NSArray *ks = [[params allKeys] sortedArrayUsingComparator:^NSInteger(id a, id b) {
        return [(NSString *)a compare:(NSString *)b];
    }];
    NSMutableString *raw = [NSMutableString string];
    for (NSUInteger i = 0; i < [ks count]; i++) {
        NSString *k = [ks objectAtIndex:i];
        if (i) [raw appendString:@"&"];
        [raw appendString:k];
        [raw appendString:@"="];
        [raw appendString:(fd_str([params objectForKey:k]) ?: @"")];
    }
    NSString *sig = fd_md5hex([raw stringByAppendingString:kSK]);

    NSMutableDictionary *p = [NSMutableDictionary dictionaryWithDictionary:params];
    [p setObject:sig forKey:@"signature"];
    NSArray *ks2 = [[p allKeys] sortedArrayUsingComparator:^NSInteger(id a, id b) {
        return [(NSString *)a compare:(NSString *)b];
    }];
    NSMutableString *qs = [NSMutableString string];
    for (NSUInteger i = 0; i < [ks2 count]; i++) {
        NSString *k = [ks2 objectAtIndex:i];
        if (i) [qs appendString:@"&"];
        [qs appendString:k];
        [qs appendString:@"="];
        [qs appendString:(fd_str([p objectForKey:k]) ?: @"")];
    }
    NSString *url = [@"https://app.variflight.com/airport/screenList?" stringByAppendingString:qs];

    NSMutableURLRequest *req = [[NSMutableURLRequest alloc] initWithURL:[NSURL URLWithString:url]];
    [req setValue:kUA forHTTPHeaderField:@"User-Agent"];
    [req setValue:@"*/*" forHTTPHeaderField:@"Accept"];
    [req setValue:@"1" forHTTPHeaderField:kMark];
    [req setTimeoutInterval:20.0];

    NSURLSessionDataTask *task = [[NSURLSession sharedSession]
        dataTaskWithRequest:req
          completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
            NSDictionary *o = nil;
            if (d && !e) {
                NSString *txt = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
                id j = fd_json_parse(txt);
                if ([j isKindOfClass:[NSDictionary class]]) o = j;
            }
            if (cb) cb(o);
          }];
    [task resume];
}


/* 逐页拉取 screenList：C 函数递归，避免 block 自持有 */
static void fd_step_fetch(NSDictionary *bp, NSString *apt, NSMutableDictionary *out,
                          double cursor, int page, int maxPages, void (^finish)(int pages))
{
    if (page >= maxPages) { finish(page); return; }
    NSMutableDictionary *p = [NSMutableDictionary dictionaryWithDictionary:bp];
    [p setObject:@"0" forKey:@"out"];
    [p setObject:[NSString stringWithFormat:@"%.0f", cursor] forKey:@"timeNode"];
    fd_api_get(p, ^(NSDictionary *r) {
        NSDictionary *rd = nil;
        if (r) {
            id d = [r objectForKey:@"data"];
            if ([d isKindOfClass:[NSDictionary class]]) rd = (NSDictionary *)d;
        }
        id code = [r objectForKey:@"code"];
        NSInteger c0 = [code isKindOfClass:[NSNumber class]] ? [(NSNumber *)code intValue] : -1;
        NSArray *lst = rd ? [rd objectForKey:@"list"] : nil;
        if (!r || c0 != 0 || ![lst isKindOfClass:[NSArray class]] || [lst count] == 0) {
            if (r && c0 != 0) {
                fd_log([NSString stringWithFormat:@"screenList code=%ld（515=会话锁，稍后自愈）", (long)c0]);
            }
            finish(page + 1);
            return;
        }
        double last = 0;
        for (NSUInteger j = 0; j < [lst count]; j++) {
            NSDictionary *x = [lst objectAtIndex:j];
            NSString *num = fd_fnum(x);
            double ap = [[x objectForKey:@"arrivalPlanTimestamp"] doubleValue];
            if (ap > last) last = ap;
            if (!num || [out objectForKey:num]) continue;
            NSString *ac = fd_str([x objectForKey:@"arrivalCode"]);
            if (ac && ![[ac uppercaseString] isEqualToString:apt]) continue;
            [out setObject:x forKey:num];
        }
        if (last <= 0 || last + 60.0 <= cursor) { finish(page + 1); return; }
        fd_step_fetch(bp, apt, out, last + 60.0, page + 1, maxPages, finish);
    });
}


/* ---------- 合并与回写 ---------- */

static double fd_skey(NSDictionary *o)
{
    double ts = [[o objectForKey:@"arrivalEstimateTimestamp"] doubleValue];
    if (ts <= 0) ts = [[o objectForKey:@"arrivalPlanTimestamp"] doubleValue];
    if (ts > 0) return ts;
    NSString *s = fd_str([o objectForKey:@"arrEst"]);
    if (s && [s length] == 5) {
        NSArray *hm = [s componentsSeparatedByString:@":"];
        if ([hm count] == 2) {
            double h = [[hm objectAtIndex:0] doubleValue];
            double m = [[hm objectAtIndex:1] doubleValue];
            double t0 = fd_today_start();
            if (t0 > 0 && h >= 0 && h < 24) return t0 + h * 3600.0 + m * 60.0;
        }
    }
    return 9e12;
}

static id fd_mk(id tpl, NSDictionary *it, NSString *today)
{
    NSMutableDictionary *o = [NSMutableDictionary dictionary];
    if (![tpl isKindOfClass:[NSDictionary class]]) return o;
    NSDictionary *src = [it objectForKey:@"src"];
    if (![src isKindOfClass:[NSDictionary class]]) src = [NSDictionary dictionary];
    NSArray *ks = [(NSDictionary *)tpl allKeys];
    for (NSUInteger i = 0; i < [ks count]; i++) {
        NSString *tk = [ks objectAtIndex:i];
        id tv = [(NSDictionary *)tpl objectForKey:tk];
        NSString *lk = [tk lowercaseString];
        id v = nil;
        if (fd_in(lk, @[@"fnum", @"flightnum", @"flightno", @"flightnumber"])) v = [it objectForKey:@"fn"];
        else if (fd_in(lk, @[@"dep", @"depcode", @"departurecode"])) v = [it objectForKey:@"dep"];
        else if (fd_in(lk, @[@"arr", @"arrcode", @"arrivalcode"])) v = [it objectForKey:@"arr"];
        else if (fd_in(lk, @[@"departure", @"depcityname"])) v = [it objectForKey:@"depName"];
        else if ([lk isEqualToString:@"arrival"]) v = [src objectForKey:@"arrival"];
        else if ([lk isEqualToString:@"flightstatus"]) v = [it objectForKey:@"status"];
        else if ([lk isEqualToString:@"arrest"]) v = fd_hhmm([[it objectForKey:@"ts"] doubleValue]);
        else if (fd_in(lk, @[@"passager", @"passagernum"])) v = [it objectForKey:@"passager"];
        else if (fd_in(lk, @[@"yw", @"delay"])) v = [it objectForKey:@"yw"];
        else if ([lk isEqualToString:@"date"]) v = today;
        else if ([lk isEqualToString:@"arrivalplantimestamp"]) v = [it objectForKey:@"plan"];
        else if ([lk isEqualToString:@"arrivalestimatetimestamp"]) v = [it objectForKey:@"est"];
        else if (fd_in(lk, @[@"terminal", @"arrivalterminal"])) v = [src objectForKey:@"arrivalTerminal"];
        else if ([lk isEqualToString:@"departureterminal"]) v = [src objectForKey:@"departureTerminal"];
        else if ([lk isEqualToString:@"boardinggate"]) v = [src objectForKey:@"boardingGate"];
        else if ([lk isEqualToString:@"checkintable"]) v = [src objectForKey:@"checkinTable"];
        else if ([lk isEqualToString:@"baggageturntable"]) v = [src objectForKey:@"baggageTurntable"];
        else if ([lk isEqualToString:@"aircraftnumber"]) v = [src objectForKey:@"aircraftNumber"];
        else if ([lk isEqualToString:@"airlinesname"]) v = [src objectForKey:@"airlinesName"];
        else if ([lk isEqualToString:@"flightstatuscode"]) v = [src objectForKey:@"flightStatusCode"];
        else if ([lk isEqualToString:@"color"]) v = [src objectForKey:@"color"];
        else if ([lk isEqualToString:@"isstop"]) v = [src objectForKey:@"isStop"];
        else if ([lk isEqualToString:@"fservice"]) v = [src objectForKey:@"fservice"];
        else if ([lk isEqualToString:@"jumpurl"]) v = [src objectForKey:@"jumpUrl"];
        else if ([lk hasSuffix:@"timestamp"]) v = @0;
        else if ([tv isKindOfClass:[NSNumber class]]) v = @0;
        else v = @"";
        [o setObject:(v ?: @"") forKey:tk];
    }
    return o;
}


static void fd_emit(id root, NSMutableDictionary *data, NSArray *items,
                    NSDictionary *pax, NSDictionary *landed,
                    NSString *today, NSString *apt, NSString *mode,
                    NSString *tag, void (^done)(NSString *))
{
    NSArray *orig = [data objectForKey:@"list"];
    NSMutableArray *all = [NSMutableArray arrayWithArray:(orig ?: [NSArray array])];
    NSMutableDictionary *have = [NSMutableDictionary dictionary];
    for (NSUInteger i = 0; i < [all count]; i++) {
        NSString *fn = fd_fnum([all objectAtIndex:i]);
        if (fn) [have setObject:@1 forKey:fn];
    }
    id tpl = [all count] ? [all objectAtIndex:0] : [NSDictionary dictionary];
    int extra = 0;
    for (NSUInteger i = 0; i < [items count]; i++) {
        NSDictionary *it = [items objectAtIndex:i];
        NSString *fn = fd_str([it objectForKey:@"fn"]);
        if (!fn || [have objectForKey:fn] || [landed objectForKey:fn]) continue;
        [have setObject:@1 forKey:fn];
        [all addObject:fd_mk(tpl, it, today)];
        extra++;
    }
    [all sortUsingComparator:^NSInteger(id a, id b) {
        double x = fd_skey((NSDictionary *)a);
        double y = fd_skey((NSDictionary *)b);
        if (x < y) return NSOrderedAscending;
        if (x > y) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    [data setObject:all forKey:@"list"];

    if ([data objectForKey:@"tip"]) [data setObject:@"" forKey:@"tip"];
    if ([data objectForKey:@"showPassager"]) [data setObject:@YES forKey:@"showPassager"];
    if ([data objectForKey:@"showTerminal"]) [data setObject:@YES forKey:@"showTerminal"];
    if ([data objectForKey:@"notifyState"]) [data setObject:@NO forKey:@"notifyState"];
    id pp = [data objectForKey:@"proplus"];
    if (pp && [pp isKindOfClass:[NSDictionary class]]) {
        [(NSMutableDictionary *)pp setObject:@1 forKey:@"status"];
        [(NSMutableDictionary *)pp setObject:@"" forKey:@"explain"];
    }

    NSString *nb = fd_encode(root, mode);
    fd_log([NSString stringWithFormat:@"%@ %@ total=%lu +%d len=%lu", apt, tag,
            (unsigned long)[all count], extra, (unsigned long)[(nb ?: @"") length]]);
    if (done) done(nb);
}

/* ---------- 抓取池：把 App 自己请求的 screenList/overviewv6 响应存下来 ---------- */

static NSString *fd_url_path(NSString *url)
{
    if (!url) return @"";
    NSArray *p = [url componentsSeparatedByString:@"?"];
    return [[p objectAtIndex:0] lowercaseString];
}

/* v36：只抓 GET 的 /airport/screenList。
 * 之前把 overviewv6/quantize 也接管了，但那两条是 POST —— 我们转发时改成了 GET、且丢了 body，
 * 于是「点机场就闪退」。抓取只做真正需要的那一条。 */
static BOOL fd_is_capture_url(NSString *url)
{
    NSString *p = fd_url_path(url);
    return [p containsString:@"/airport/screenlist"] ? YES : NO;
}

static void fd_harvest(id node, int depth, NSMutableArray *out);

static void fd_harvest(id node, int depth, NSMutableArray *out)
{
    if (!node || depth > 7) return;
    if ([node isKindOfClass:[NSArray class]]) {
        NSArray *a = (NSArray *)node;
        for (NSUInteger i = 0; i < [a count]; i++) {
            id el = [a objectAtIndex:i];
            if ([el isKindOfClass:[NSDictionary class]]) {
                if (fd_fnum(el) != nil) { [out addObject:el]; continue; }
            }
            fd_harvest(el, depth + 1, out);
        }
    } else if ([node isKindOfClass:[NSDictionary class]]) {
        NSArray *ks = [(NSDictionary *)node allKeys];
        for (NSUInteger i = 0; i < [ks count]; i++) {
            fd_harvest([(NSDictionary *)node objectForKey:[ks objectAtIndex:i]], depth + 1, out);
        }
    }
}

static void fd_capture_obj(NSString *url, id root)
{
    NSMutableArray *found = [NSMutableArray array];
    fd_harvest(root, 0, found);
    if (![found count]) return;
    NSMutableDictionary *q = fd_query(url);
    NSString *apt = [fd_str([q objectForKey:@"airport"]) uppercaseString];
    NSString *today = fd_ymd();
    NSUserDefaults *def = [NSUserDefaults standardUserDefaults];
    id raw = [def objectForKey:@"feeyo_cap_v35"];
    NSMutableDictionary *pool = [raw isKindOfClass:[NSDictionary class]]
        ? [NSMutableDictionary dictionaryWithDictionary:(NSDictionary *)raw]
        : [NSMutableDictionary dictionary];
    NSString *ckey = [NSString stringWithFormat:@"%@_%@", (apt ? apt : @"?"), today];
    id entRaw = [pool objectForKey:ckey];
    NSMutableArray *items = [entRaw isKindOfClass:[NSArray class]]
        ? [NSMutableArray arrayWithArray:(NSArray *)entRaw] : [NSMutableArray array];
    NSMutableDictionary *have = [NSMutableDictionary dictionary];
    for (NSUInteger i = 0; i < [items count]; i++) {
        NSString *f = fd_fnum([items objectAtIndex:i]);
        if (f) [have setObject:@1 forKey:f];
    }
    double now = [[NSDate date] timeIntervalSince1970];
    int added = 0;
    for (NSUInteger i = 0; i < [found count]; i++) {
        id it = [found objectAtIndex:i];
        NSString *fn = fd_fnum(it);
        if (!fn || [have objectForKey:fn]) continue;
        NSString *ac = fd_str([it objectForKey:@"arrivalCode"]);
        if (ac && apt && ![[ac uppercaseString] isEqualToString:apt]) continue;
        double ts = [[it objectForKey:@"arrivalEstimateTimestamp"] doubleValue];
        if (ts <= 0) ts = [[it objectForKey:@"arrivalPlanTimestamp"] doubleValue];
        if (ts > 0 && ts < now - 600) continue;
        NSDictionary *safe = fd_plist_safe(it);
        if (!safe) continue;
        [items addObject:safe];
        [have setObject:@1 forKey:fn];
        added++;
    }
    if (!added) return;
    [pool setObject:items forKey:ckey];
    [def setObject:pool forKey:@"feeyo_cap_v35"];
    [def synchronize];
    fd_log([NSString stringWithFormat:@"cap %@ found=%lu +%d total=%lu",
            fd_url_path(url), (unsigned long)[found count], added, (unsigned long)[items count]]);
}

static void fd_capture_body(NSString *url, NSData *data)
{
    if (!data || [data length] == 0) return;
    NSString *body = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    NSArray *dec = fd_decode(body);
    if (!dec) return;
    id root = [dec objectAtIndex:0];
    NSMutableArray *found = [NSMutableArray array];
    fd_harvest(root, 0, found);
    if (![found count]) return;

    NSMutableDictionary *q = fd_query(url);
    NSString *apt = [fd_str([q objectForKey:@"airport"]) uppercaseString];
    NSString *today = fd_ymd();
    NSUserDefaults *def = [NSUserDefaults standardUserDefaults];
    id raw = [def objectForKey:@"feeyo_cap_v35"];
    NSMutableDictionary *pool = [raw isKindOfClass:[NSDictionary class]]
        ? [NSMutableDictionary dictionaryWithDictionary:(NSDictionary *)raw]
        : [NSMutableDictionary dictionary];
    NSString *ckey = [NSString stringWithFormat:@"%@_%@", (apt ? apt : @"?"), today];
    id entRaw = [pool objectForKey:ckey];
    NSMutableArray *items = [entRaw isKindOfClass:[NSArray class]]
        ? [NSMutableArray arrayWithArray:(NSArray *)entRaw]
        : [NSMutableArray array];

    NSMutableDictionary *have = [NSMutableDictionary dictionary];
    for (NSUInteger i = 0; i < [items count]; i++) {
        NSString *f = fd_str([(NSDictionary *)[items objectAtIndex:i] objectForKey:@"fnum"]);
        if (!f) f = fd_fnum([items objectAtIndex:i]);
        if (f) [have setObject:@1 forKey:[f uppercaseString]];
    }

    double now = [[NSDate date] timeIntervalSince1970];
    int added = 0;
    for (NSUInteger i = 0; i < [found count]; i++) {
        id it = [found objectAtIndex:i];
        NSString *fn = fd_fnum(it);
        if (!fn || [have objectForKey:fn]) continue;
        NSString *ac = fd_str([it objectForKey:@"arrivalCode"]);
        if (ac && apt && ![[ac uppercaseString] isEqualToString:apt]) continue;
        double ts = [[it objectForKey:@"arrivalEstimateTimestamp"] doubleValue];
        if (ts <= 0) ts = [[it objectForKey:@"arrivalPlanTimestamp"] doubleValue];
        if (ts > 0 && ts < now - 600) continue;
        NSDictionary *safe = fd_plist_safe(it);
        if (!safe) continue;
        [items addObject:safe];
        [have setObject:@1 forKey:fn];
        added++;
    }
    if (!added) return;
    [pool setObject:items forKey:ckey];
    [def setObject:pool forKey:@"feeyo_cap_v35"];
    [def synchronize];
    fd_log([NSString stringWithFormat:@"cap %@ found=%lu +%d total=%lu",
            fd_url_path(url), (unsigned long)[found count], added, (unsigned long)[items count]]);
}

/* ---------- 主流程 ---------- */

static void fd_process(NSString *body, NSString *url, void (^done)(NSString *))
{
    NSArray *dec = fd_decode(body);
    if (!dec) { if (done) done(nil); return; }
    id root = [dec objectAtIndex:0];
    NSString *mode = [dec objectAtIndex:1];
    id dataObj = [root isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)root objectForKey:@"data"] : nil;
    if (![dataObj isKindOfClass:[NSDictionary class]]) dataObj = root;
    NSMutableDictionary *data = (NSMutableDictionary *)dataObj;
    NSArray *list = [data objectForKey:@"list"];
    if (![list isKindOfClass:[NSArray class]] || [list count] == 0) { if (done) done(nil); return; }

    NSUserDefaults *def = [NSUserDefaults standardUserDefaults];
    id paxRaw = [def objectForKey:kPaxKey];
    NSMutableDictionary *pax = [paxRaw isKindOfClass:[NSDictionary class]]
        ? [NSMutableDictionary dictionaryWithDictionary:(NSDictionary *)paxRaw]
        : [NSMutableDictionary dictionary];
    fd_learn(pax, data, fd_ymd());
    [def setObject:pax forKey:kPaxKey];

    NSMutableDictionary *q = fd_query(url);
    NSString *apt = [fd_str([q objectForKey:@"airport"]) uppercaseString];
    if (!apt || [apt length] == 0) { if (done) done(nil); return; }
    NSString *today = fd_ymd();

    NSMutableDictionary *landed = [NSMutableDictionary dictionary];
    id pf = [data objectForKey:@"preFly"];
    if (![pf isKindOfClass:[NSArray class]]) pf = [data objectForKey:@"preFlight"];
    if ([pf isKindOfClass:[NSArray class]]) {
        for (NSUInteger i = 0; i < [(NSArray *)pf count]; i++) {
            NSString *f = fd_fnum([(NSArray *)pf objectAtIndex:i]);
            if (f) [landed setObject:@1 forKey:f];
        }
    }

    id poolRaw = [def objectForKey:kPoolKey];
    NSMutableDictionary *pool = [poolRaw isKindOfClass:[NSDictionary class]]
        ? [NSMutableDictionary dictionaryWithDictionary:(NSDictionary *)poolRaw]
        : [NSMutableDictionary dictionary];
    NSString *poolKey = [NSString stringWithFormat:@"%@_%@", apt, today];

    NSArray *keep = @[@"airport", @"appKey", @"appType", @"arr", @"channelID", @"date", @"dep",
                      @"device", @"deviceID", @"deviceType", @"deviceVersion", @"devicetimezone",
                      @"fnum", @"isVip", @"isYn", @"language", @"memberLevel", @"proplus",
                      @"token", @"uid", @"uniqueID", @"userLevel", @"version"];
    NSMutableDictionary *bp = [NSMutableDictionary dictionary];
    for (NSUInteger i = 0; i < [keep count]; i++) {
        NSString *k = [keep objectAtIndex:i];
        id v = [q objectForKey:k];
        if (v) [bp setObject:v forKey:k];
    }

    id ent = [pool objectForKey:poolKey];
    if (ent && [ent isKindOfClass:[NSDictionary class]]) {
        id items = [(NSDictionary *)ent objectForKey:@"items"];
        double tt = [[(NSDictionary *)ent objectForKey:@"t"] doubleValue];
        double now = [[NSDate date] timeIntervalSince1970] * 1000.0;
        if (items && [items isKindOfClass:[NSArray class]] && (now - tt) < kPoolTTL) {
            fd_emit(root, data, (NSArray *)items, pax, landed, today, apt, mode, @"cache", done);
            return;
        }
    }

    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    /* 用抓到的池子填充（不再自己发 screenList：签名推不出来） */
    id capRaw = [def objectForKey:@"feeyo_cap_v35"];
    if ([capRaw isKindOfClass:[NSDictionary class]]) {
        id itemsRaw = [(NSDictionary *)capRaw objectForKey:poolKey];
        if ([itemsRaw isKindOfClass:[NSArray class]]) {
            NSArray *arr = (NSArray *)itemsRaw;
            for (NSUInteger i = 0; i < [arr count]; i++) {
                NSString *fn = fd_fnum([arr objectAtIndex:i]);
                if (fn) [out setObject:[arr objectAtIndex:i] forKey:fn];
            }
            fd_log([NSString stringWithFormat:@"pool %lu 条", (unsigned long)[arr count]]);
        }
    }
    if (![out count]) fd_log(@"池子为空：先在 App 里打开机场大屏页翻一下");
    __block BOOL retried = YES;

    void (^emitNow)(int) = ^(int pages) {
        NSMutableArray *items = [NSMutableArray array];
        NSArray *oks = [out allKeys];
        double now = [[NSDate date] timeIntervalSince1970];
        for (NSUInteger i = 0; i < [oks count]; i++) {
            NSString *k = [oks objectAtIndex:i];
            NSDictionary *x = [out objectForKey:k];
            NSString *st = fd_str([x objectForKey:@"flightStatus"]) ?: @"";
            NSString *stl = [st lowercaseString];
            if ([stl containsString:@"cancel"] || [st hasPrefix:@"取消"]) continue;
            if (fd_in(st, @[@"到达", @"已到达", @"落地", @"已落地"])) continue;
            if ([[x objectForKey:@"arrivalActualTimestamp"] doubleValue] > 0) continue;
            double est = [[x objectForKey:@"arrivalEstimateTimestamp"] doubleValue];
            double plan = [[x objectForKey:@"arrivalPlanTimestamp"] doubleValue];
            double ts = (est > 0) ? est : plan;
            if (ts <= 0) continue;
            if (ts < now - 600) continue;
            NSDictionary *pc = [pax objectForKey:k];
            NSString *pv = nil;
            NSString *yv = nil;
            NSString *pd = fd_str([pc objectForKey:@"d"]);
            if (!pd || [pd isEqualToString:today]) {
                pv = fd_str([pc objectForKey:@"p"]);
                yv = fd_str([pc objectForKey:@"y"]);
            }
            NSDictionary *src = fd_plist_safe(x);
            [items addObject:@{
                @"fn": k, @"ts": @(ts), @"plan": @(plan), @"est": @(est),
                @"dep": fd_str([x objectForKey:@"departureCode"]) ?: @"",
                @"arr": fd_str([x objectForKey:@"arrivalCode"]) ?: @"",
                @"depName": fd_str([x objectForKey:@"departure"]) ?: @"",
                @"status": st,
                @"passager": (pv ?: @""),
                @"yw": (yv ?: @""),
                @"src": (src ? src : [NSDictionary dictionary])
            }];
        }
        NSArray *useItems = items;
        if ([items count] == 0 && ent && [ent isKindOfClass:[NSDictionary class]]) {
            id ci = [(NSDictionary *)ent objectForKey:@"items"];
            if ([ci isKindOfClass:[NSArray class]] && [ci count]) {
                useItems = (NSArray *)ci;
                fd_log(@"screenList 本轮无可用数据，回退到当日缓存池");
            }
        }
        double nowMs = [[NSDate date] timeIntervalSince1970] * 1000.0;
        if ([useItems count]) {
            [pool setObject:@{ @"t": @(nowMs), @"items": useItems } forKey:poolKey];
            [def setObject:pool forKey:kPoolKey];
            [def synchronize];
        }
        fd_emit(root, data, useItems, pax, landed, today, apt, mode,
                [NSString stringWithFormat:@"fresh%d", pages], done);
    };

    void (^finish)(int) = ^(int pages) {
        if ([out count] == 0 && !retried) {
            retried = YES;
            fd_log(@"首页为空，改用当天 00:00 兜底重翻");
            fd_step_fetch(bp, apt, out, fd_today_start(), 0, 14, emitNow);
            return;
        }
        emitNow(pages);
    };

    finish(0);
}

/* ---------- 拦截二：NSURLSession completionHandler ---------- */

static IMP gOrigDataTaskCompletion = NULL;

static id fd_dataTaskWithRequestCompletion(id self, SEL _cmd, NSURLRequest *req, id handler)
{
    NSString *u = [[req URL] absoluteString];
    if (u && fd_is_capture_url(u) && ![req valueForHTTPHeaderField:kMark]) {
        void (^h0)(NSData *, NSURLResponse *, NSError *) = handler;
        void (^w0)(NSData *, NSURLResponse *, NSError *) = ^(NSData *d, NSURLResponse *r, NSError *e) {
            if (d && !e) fd_capture_body(u, d);
            if (h0) h0(d, r, e);
        };
        return ((id (*)(id, SEL, NSURLRequest *, id))gOrigDataTaskCompletion)(self, _cmd, req, w0);
    }
    BOOL hit = (u && [u containsString:@"/airport/inqueuev5"]
                && ![req valueForHTTPHeaderField:kMark]);
    if (!hit) {
        return ((id (*)(id, SEL, NSURLRequest *, id))gOrigDataTaskCompletion)(self, _cmd, req, handler);
    }
    void (^h)(NSData *, NSURLResponse *, NSError *) = handler;
    void (^wrapped)(NSData *, NSURLResponse *, NSError *) = ^(NSData *d, NSURLResponse *r, NSError *e) {
        if (!h) return;
        if (!d || e) { h(d, r, e); return; }
        NSString *body = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
        fd_process(body, u, ^(NSString *nb) {
            h(nb ? [nb dataUsingEncoding:NSUTF8StringEncoding] : d, r, e);
        });
    };
    return ((id (*)(id, SEL, NSURLRequest *, id))gOrigDataTaskCompletion)(self, _cmd, req, wrapped);
}

static void fd_swizzle_session(void)
{
    Class base = objc_getClass("NSURLSession");
    if (!base) return;
    SEL sel = sel_registerName("dataTaskWithRequest:completionHandler:");
    Method m = class_getInstanceMethod(base, sel);
    if (m) gOrigDataTaskCompletion = method_setImplementation(m, (IMP)fd_dataTaskWithRequestCompletion);
    if (!gOrigDataTaskCompletion) return;

    int n = objc_getClassList(NULL, 0);
    if (n <= 0) return;
    Class *buf = (Class *)malloc(sizeof(Class) * (size_t)n);
    n = objc_getClassList(buf, n);
    for (int i = 0; i < n; i++) {
        Class c = buf[i];
        BOOL derived = NO;
        for (Class s = class_getSuperclass(c); s; s = class_getSuperclass(s)) {
            if (s == base) { derived = YES; break; }
        }
        if (!derived) continue;
        Method mm = class_getInstanceMethod(c, sel);
        if (mm) method_setImplementation(mm, (IMP)fd_dataTaskWithRequestCompletion);
    }
    free(buf);
}


/* ---------- 反自毁：拦下「野指针 block」的投递 ----------
 * 崩溃证据 1（v26，08:14:04）：com.apple.root.default-qos → _dispatch_client_callout → pc=0xb5a15000
 *   地址不在任何映射区；termination CODESIGNING / Invalid Page → 有人投递了 invoke 是垃圾值的 block。
 * 崩溃证据 2（v27，08:28:03）：主线程栈溢出（far 落在 STACK GUARD）。
 *   栈是 fd_block_ok ← fd_h_dispatch_async ← fd_h_dispatch_async … 无限递归：
 *   dlsym 取「原函数」拿回来的还是被 interpose 的自己。
 *
 * v28 的做法：只 interpose block 版接口，转调**未拦截的 _f 版**，完全不需要「原函数地址」。
 */

struct fd_mach_header_64 {
    uint32_t magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved;
};
struct fd_segment_command_64 {
    uint32_t cmd, cmdsize;
    char segname[16];
    uint64_t vmaddr, vmsize, fileoff, filesize;
    uint32_t maxprot, initprot, nsects, segflags;
};

#define FD_MAX_RANGES 640

/* 双缓冲：刷新往另一张表写，写完再翻指针，读者永远读到完整的一张 */
static uintptr_t g_lo[2][FD_MAX_RANGES];
static uintptr_t g_hi[2][FD_MAX_RANGES];
static int g_nrange[2];
static volatile int g_cur = 0;
static volatile int g_refreshing = 0;
static uint32_t g_seen_images = 0;

static void fd_refresh_code_ranges(void)
{
    int dst = 1 - g_cur;
    int n = 0;
    uint32_t cnt = _dyld_image_count();
    if (cnt > FD_MAX_RANGES) cnt = FD_MAX_RANGES;
    for (uint32_t i = 0; i < cnt; i++) {
        const struct fd_mach_header_64 *mh = (const struct fd_mach_header_64 *)_dyld_get_image_header(i);
        if (!mh || mh->magic != 0xfeedfacf) continue;
        intptr_t slide = _dyld_get_image_vmaddr_slide(i);
        const unsigned char *base = (const unsigned char *)mh;
        uint32_t off = sizeof(struct fd_mach_header_64);
        for (uint32_t k = 0; k < mh->ncmds; k++) {
            const struct fd_segment_command_64 *sc = (const struct fd_segment_command_64 *)(base + off);
            if (sc->cmdsize < sizeof(struct fd_segment_command_64)) break;
            if (sc->cmd == 0x19
                && sc->segname[0] == '_' && sc->segname[1] == '_'
                && sc->segname[2] == 'T' && sc->segname[3] == 'E'
                && sc->segname[4] == 'X' && sc->segname[5] == 'T') {
                if (n < FD_MAX_RANGES) {
                    uintptr_t lo = (uintptr_t)(sc->vmaddr + (uint64_t)slide);
                    g_lo[dst][n] = lo;
                    g_hi[dst][n] = lo + (uintptr_t)sc->vmsize;
                    n++;
                }
                break;
            }
            off += sc->cmdsize;
        }
    }
    g_nrange[dst] = n;
    g_cur = dst;
    g_seen_images = _dyld_image_count();
}

static BOOL fd_ptr_in_code(uintptr_t p)
{
    int c = g_cur;
    int n = g_nrange[c];
    for (int i = 0; i < n; i++) {
        if (p >= g_lo[c][i] && p < g_hi[c][i]) return YES;
    }
    return NO;
}

/* 镜像数变了才刷新；同一时刻只允许一个线程刷，其它线程先用旧表 */
static void fd_maybe_refresh(void)
{
    if (_dyld_image_count() == g_seen_images) return;
    if (g_refreshing) return;
    g_refreshing = 1;
    fd_refresh_code_ranges();
    g_refreshing = 0;
}

/* 合法 work / block invoke 一定落在某个已加载镜像的 __TEXT 里 */
static BOOL fd_code_ptr_ok(uintptr_t p)
{
    if (!p) return NO;
    fd_maybe_refresh();
    if (fd_ptr_in_code(p)) return YES;
    if (!g_refreshing) fd_refresh_code_ranges();
    return fd_ptr_in_code(p);
}

/* ---------- v31：不用 interpose，直接改各镜像 __got__ 里的函数指针 ----------
 * 为什么前几版拦不住：dyld 的 __interpose 只对「我们之后注册的绑定」生效。
 * 我们的 dylib 是主二进制最后一个依赖，App 自带的一堆 framework（AFNetworking、
 * VariFlightRadarSDK、FYBaseModule…）都在我们之前完成绑定，它们的 dispatch_async
 * 早就指向真函数了 —— 所以 v28/v30 的钩子看不见它们的调用。
 *
 * 现在改成 fishhook 式：把自己的 dylib 当补丁工具，扫描每个已加载镜像的
 * __got / __la_symbol_ptr，把指向真 dispatch_* 的槽改成我们的钩子；
 * 并注册 _dyld_register_func_for_add_image，后加载的镜像同样处理。
 * 钩子直接调用 dlsym 拿到的真函数（此时没有 interpose，不会绕回自己）。
 */

struct fd_section_64 {
    char sectname[16];
    char segname[16];
    uint64_t addr, size;
    uint32_t offset, align, reloff, nreloc, flags, r1, r2, r3;
};

typedef void (*fd_t_async)(void *, id);
typedef void (*fd_t_async_f)(void *, void *, void *);
typedef void (*fd_t_after)(uint64_t, void *, id);
typedef void (*fd_t_after_f)(uint64_t, void *, void *, void *);
typedef void (*fd_t_group)(void *, void *, id);
typedef void (*fd_t_group_f)(void *, void *, void *, void *);

static fd_t_async g_real_async = NULL;
static fd_t_async_f g_real_async_f = NULL;
static fd_t_after g_real_after = NULL;
static fd_t_after_f g_real_after_f = NULL;
static fd_t_group g_real_group = NULL;
static fd_t_group_f g_real_group_f = NULL;
static fd_t_async g_real_barrier = NULL;
static fd_t_async_f g_real_barrier_f = NULL;

static void *g_patch_targets[24];
static void *g_patch_repls[24];
static int g_patch_n = 0;
static int g_patch_hits = 0;

/* ---- 钩子（先校验，再调真函数） ---- */

static BOOL fd_block_valid(id blk, const char *who)
{
    if (!blk) return NO;
    uintptr_t invoke = *(uintptr_t *)((uintptr_t)blk + 16);
    if (fd_code_ptr_ok(invoke)) return YES;
    fd_log([NSString stringWithFormat:@"拦下野指针 block（%s）：invoke=%p，已丢弃", who, (void *)invoke]);
    return NO;
}

static BOOL fd_work_valid(void *work, const char *who)
{
    if (!work) return NO;
    if (fd_code_ptr_ok((uintptr_t)work)) return YES;
    fd_log([NSString stringWithFormat:@"拦下野指针函数（%s）：work=%p，已丢弃", who, work]);
    return NO;
}

static void fd_h_async(void *q, id blk)
{
    if (!fd_block_valid(blk, "dispatch_async")) return;
    if (g_real_async) g_real_async(q, blk);
}

static void fd_h_async_f(void *q, void *ctx, void *work)
{
    if (!fd_work_valid(work, "dispatch_async_f")) return;
    if (g_real_async_f) g_real_async_f(q, ctx, work);
}

static void fd_h_after(uint64_t when, void *q, id blk)
{
    if (!fd_block_valid(blk, "dispatch_after")) return;
    if (g_real_after) g_real_after(when, q, blk);
}

static void fd_h_after_f(uint64_t when, void *q, void *ctx, void *work)
{
    if (!fd_work_valid(work, "dispatch_after_f")) return;
    if (g_real_after_f) g_real_after_f(when, q, ctx, work);
}

static void fd_h_group(void *g, void *q, id blk)
{
    if (!fd_block_valid(blk, "dispatch_group_async")) return;
    if (g_real_group) g_real_group(g, q, blk);
}

static void fd_h_group_f(void *g, void *q, void *ctx, void *work)
{
    if (!fd_work_valid(work, "dispatch_group_async_f")) return;
    if (g_real_group_f) g_real_group_f(g, q, ctx, work);
}

static void fd_h_barrier(void *q, id blk)
{
    if (!fd_block_valid(blk, "dispatch_barrier_async")) return;
    if (g_real_barrier) g_real_barrier(q, blk);
}

static void fd_h_barrier_f(void *q, void *ctx, void *work)
{
    if (!fd_work_valid(work, "dispatch_barrier_async_f")) return;
    if (g_real_barrier_f) g_real_barrier_f(q, ctx, work);
}

/* ---- 改 GOT ---- */

static void fd_patch_image(const struct fd_mach_header_64 *mh, intptr_t slide)
{
    if (!mh || mh->magic != 0xfeedfacf) return;
    if (g_patch_n == 0) return;
    const unsigned char *base = (const unsigned char *)mh;
    uint32_t off = sizeof(struct fd_mach_header_64);
    for (uint32_t k = 0; k < mh->ncmds; k++) {
        const struct fd_segment_command_64 *sg = (const struct fd_segment_command_64 *)(base + off);
        if (sg->cmdsize < sizeof(struct fd_segment_command_64)) break;
        if (sg->cmd == 0x19) {
            uint32_t nsects = sg->nsects;
            const struct fd_section_64 *sc = (const struct fd_section_64 *)((const unsigned char *)sg + sizeof(struct fd_segment_command_64));
            for (uint32_t i = 0; i < nsects; i++) {
                BOOL got_like = NO;
                if (sc[i].sectname[0] == '_' && sc[i].sectname[1] == '_') {
                    const char *n = sc[i].sectname;
                    if (n[2] == 'g' && n[3] == 'o' && n[4] == 't') got_like = YES;                       /* __got */
                    if (n[2] == 'l' && n[3] == 'a' && n[4] == '_') got_like = YES;                       /* __la_symbol_ptr */
                }
                if (!got_like || sc[i].size < 8) continue;
                uintptr_t lo = (uintptr_t)(sc[i].addr + (uint64_t)slide);
                uintptr_t hi = lo + (uintptr_t)sc[i].size;
                long ps = getpagesize();
                if (ps <= 0) ps = 16384;
                uintptr_t pg = lo & ~(uintptr_t)(ps - 1);
                uintptr_t pge = (hi + (uintptr_t)ps - 1) & ~(uintptr_t)(ps - 1);
                if (mprotect((void *)pg, (size_t)(pge - pg), 0x1 | 0x2) != 0) continue;   /* PROT_READ|PROT_WRITE */
                for (uintptr_t slot = lo; slot + 8 <= hi; slot += 8) {
                    uintptr_t v = *(volatile uintptr_t *)slot;
                    for (int t = 0; t < g_patch_n; t++) {
                        if (v == (uintptr_t)g_patch_targets[t]) {
                            *(volatile uintptr_t *)slot = (uintptr_t)g_patch_repls[t];
                            g_patch_hits++;
                            break;
                        }
                    }
                }
            }
        }
        off += sg->cmdsize;
    }
}

static void fd_image_added(const void *mh, intptr_t slide)
{
    fd_patch_image((const struct fd_mach_header_64 *)mh, slide);
}

/* ---------- v32：把我们的镜像从 dyld / ObjC 的枚举里藏起来 ----------
 * 依据：用户手上那份 v18_profull.ipa（同样是砸壳+重签，但**没有任何注入**）不闪退；
 * 而 v26..v31 每一版都闪退。差别只有一个 —— 我们多了一个 dyld 镜像。
 * 会话记录里也写明对方的反注入是 `__dyld_get_image_name` / `__dyld_register_func_for_add_image`。
 * 所以不再拦投递，改为让检测器「看不见我们」。
 */

struct fd_dl_info {
    const char *dli_fname;
    void *dli_fbase;
    const char *dli_sname;
    void *dli_saddr;
};

typedef uint32_t (*fd_t_imgcount)(void);
typedef const char *(*fd_t_imgname)(uint32_t);
typedef const void *(*fd_t_imghdr)(uint32_t);
typedef intptr_t (*fd_t_imgslide)(uint32_t);
typedef void (*fd_t_regadd)(void (*)(const void *, intptr_t));
typedef const char **(*fd_t_objcnames)(uint32_t *);

static fd_t_imgcount r_imgcount = NULL;
static fd_t_imgname r_imgname = NULL;
static fd_t_imghdr r_imghdr = NULL;
static fd_t_imgslide r_imgslide = NULL;
static fd_t_regadd r_regadd = NULL;
static fd_t_objcnames r_objcnames = NULL;

static int g_self_idx = -1;
static const void *g_self_hdr = NULL;
static const char *g_self_name = NULL;
static void (*g_add_cb)(const void *, intptr_t) = NULL;

static uint32_t fd_h_imgcount(void)
{
    uint32_t n = r_imgcount ? r_imgcount() : 0;
    if (g_self_idx >= 0 && n > 0) n -= 1;
    return n;
}

static uint32_t fd_map_idx(uint32_t i)
{
    if (g_self_idx >= 0 && (int)i >= g_self_idx) return i + 1;
    return i;
}

static const char *fd_h_imgname(uint32_t i) { return r_imgname ? r_imgname(fd_map_idx(i)) : NULL; }
static const void *fd_h_imghdr(uint32_t i) { return r_imghdr ? r_imghdr(fd_map_idx(i)) : NULL; }
static intptr_t fd_h_imgslide(uint32_t i) { return r_imgslide ? r_imgslide(fd_map_idx(i)) : 0; }

static BOOL fd_name_is_self(const char *p)
{
    if (!p) return NO;
    if (g_self_name && strstr(p, g_self_name)) return YES;
    return (strstr(p, "FeeyoV") != NULL) ? YES : NO;
}

static void fd_add_wrapper(const void *mh, intptr_t slide)
{
    if (g_self_hdr && mh == g_self_hdr) return;
    if (g_add_cb) g_add_cb(mh, slide);
}

static void fd_h_regadd(void (*f)(const void *, intptr_t))
{
    if (!f) return;
    g_add_cb = f;
    if (r_regadd) r_regadd(fd_add_wrapper);
}

static const char **fd_h_objcnames(uint32_t *outCount)
{
    if (!r_objcnames) return NULL;
    uint32_t n = 0;
    const char **arr = r_objcnames(&n);
    if (!arr || g_self_idx < 0) return arr;
    uint32_t m = 0, i;
    for (i = 0; i < n; i++) if (!fd_name_is_self(arr[i])) m++;
    const char **out = (const char **)malloc(sizeof(char *) * (m ? m : 1));
    if (!out) return arr;
    uint32_t k = 0;
    for (i = 0; i < n; i++) {
        if (fd_name_is_self(arr[i])) continue;
        out[k++] = arr[i];
    }
    if (outCount) *outCount = k;
    return out;
}

static void fd_locate_self(void)
{
    struct fd_dl_info info;
    memset(&info, 0, sizeof(info));
    if (!dladdr((const void *)fd_h_imgcount, &info) || !info.dli_fbase) return;
    g_self_hdr = info.dli_fbase;
    g_self_name = info.dli_fname;
    uint32_t n = r_imgcount ? r_imgcount() : 0;
    for (uint32_t i = 0; i < n; i++) {
        const void *h = r_imghdr ? r_imghdr(i) : NULL;
        if (h == g_self_hdr) { g_self_idx = (int)i; break; }
    }
}

static void fd_resolve_reals(void)
{
    g_real_async     = (fd_t_async)dlsym(RTLD_DEFAULT, "dispatch_async");
    g_real_async_f   = (fd_t_async_f)dlsym(RTLD_DEFAULT, "dispatch_async_f");
    g_real_after     = (fd_t_after)dlsym(RTLD_DEFAULT, "dispatch_after");
    g_real_after_f   = (fd_t_after_f)dlsym(RTLD_DEFAULT, "dispatch_after_f");
    g_real_group     = (fd_t_group)dlsym(RTLD_DEFAULT, "dispatch_group_async");
    g_real_group_f   = (fd_t_group_f)dlsym(RTLD_DEFAULT, "dispatch_group_async_f");
    g_real_barrier   = (fd_t_async)dlsym(RTLD_DEFAULT, "dispatch_barrier_async");
    g_real_barrier_f = (fd_t_async_f)dlsym(RTLD_DEFAULT, "dispatch_barrier_async_f");

    g_patch_n = 0;
    /* v33：不再改 dispatch 系列的 GOT（v32 崩溃栈里出现 fd_h_group，先排除自身影响） */
    (void)fd_h_async; (void)fd_h_async_f; (void)fd_h_after; (void)fd_h_after_f;
    (void)fd_h_group; (void)fd_h_group_f; (void)fd_h_barrier; (void)fd_h_barrier_f;

    r_imgcount  = (fd_t_imgcount)dlsym(RTLD_DEFAULT, "_dyld_image_count");
    r_imgname   = (fd_t_imgname)dlsym(RTLD_DEFAULT, "_dyld_get_image_name");
    r_imghdr    = (fd_t_imghdr)dlsym(RTLD_DEFAULT, "_dyld_get_image_header");
    r_imgslide  = (fd_t_imgslide)dlsym(RTLD_DEFAULT, "_dyld_get_image_vmaddr_slide");
    r_regadd    = (fd_t_regadd)dlsym(RTLD_DEFAULT, "_dyld_register_func_for_add_image");
    r_objcnames = (fd_t_objcnames)dlsym(RTLD_DEFAULT, "objc_copyImageNames");

    fd_locate_self();

    if (r_imgcount) { g_patch_targets[g_patch_n] = (void *)r_imgcount; g_patch_repls[g_patch_n++] = (void *)fd_h_imgcount; }
    if (r_imgname)  { g_patch_targets[g_patch_n] = (void *)r_imgname;  g_patch_repls[g_patch_n++] = (void *)fd_h_imgname; }
    if (r_imghdr)   { g_patch_targets[g_patch_n] = (void *)r_imghdr;   g_patch_repls[g_patch_n++] = (void *)fd_h_imghdr; }
    if (r_imgslide) { g_patch_targets[g_patch_n] = (void *)r_imgslide; g_patch_repls[g_patch_n++] = (void *)fd_h_imgslide; }
    if (r_regadd)   { g_patch_targets[g_patch_n] = (void *)r_regadd;   g_patch_repls[g_patch_n++] = (void *)fd_h_regadd; }
    if (r_objcnames){ g_patch_targets[g_patch_n] = (void *)r_objcnames; g_patch_repls[g_patch_n++] = (void *)fd_h_objcnames; }

    fd_log([NSString stringWithFormat:@"自身镜像: idx=%d hdr=%p name=%s", g_self_idx, g_self_hdr, g_self_name ? g_self_name : "(null)"]);
}

static void fd_install_got_hooks(void)
{
    fd_resolve_reals();
    if (g_patch_n == 0) { fd_log(@"真函数解析全失败，跳过 GOT 打补丁"); return; }
    uint32_t cnt = _dyld_image_count();
    for (uint32_t i = 0; i < cnt; i++) {
        const struct fd_mach_header_64 *mh = (const struct fd_mach_header_64 *)_dyld_get_image_header(i);
        fd_patch_image(mh, _dyld_get_image_vmaddr_slide(i));
    }
    _dyld_register_func_for_add_image(fd_image_added);
    fd_log([NSString stringWithFormat:@"GOT 打点完成：%d 个符号，改写 %d 处", g_patch_n, g_patch_hits]);
}

/* ---------- v40：只改 AFNetworking 的 JSON 反序列化，不碰网络层 ----------
 * 依据：v39（空壳 + 一个空类）不闪；v38（有 NSURLProtocol 子类、但不注册）点机场就闪。
 * 说明对方会检查“镜像里有没有 NSURLProtocol 的子类”。所以彻底不建子类、不注册协议，
 * 改为在 JSON 反序列化返回前修改解析结果——App 拿到的就是合并后的数据。
 */

static IMP g_orig_ser = NULL;

static id fd_serializer_replacement(id self, SEL _cmd, NSURLResponse *resp, NSData *data, void *err)
{
    id out = ((id (*)(id, SEL, id, id, void *))g_orig_ser)(self, _cmd, resp, data, err);
    if (!out || ![out isKindOfClass:[NSDictionary class]]) return out;
    NSString *u = [[resp URL] absoluteString];
    if (!u) return out;

    if (fd_is_capture_url(u)) {
        fd_capture_obj(u, out);
        return out;
    }
    if (![u containsString:@"/airport/inqueuev5"]) return out;

    NSData *jd = [NSJSONSerialization dataWithJSONObject:out options:0 error:NULL];
    if (!jd) return out;
    NSString *body = [[NSString alloc] initWithData:jd encoding:NSUTF8StringEncoding];
    if (!body) return out;
    __block NSString *merged = nil;
    fd_process(body, u, ^(NSString *nb) { merged = nb; });
    if (!merged) return out;
    id n = fd_json_parse(merged);
    return n ? n : out;
}

static void fd_swizzle_serializer(void)
{
    Class cls = objc_getClass("AFJSONResponseSerializer");
    if (!cls) { fd_log(@"AFJSONResponseSerializer 不存在，跳过"); return; }
    SEL sel = sel_registerName("responseObjectForResponse:data:error:");
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) { fd_log(@"responseObjectForResponse:data:error: 不存在，跳过"); return; }
    g_orig_ser = method_setImplementation(m, (IMP)fd_serializer_replacement);
    fd_log([NSString stringWithFormat:@"serializer hooked: %p", (void *)g_orig_ser]);
}

/* ---------- 入口 ---------- */
/* ---------- 入口 ---------- */


__attribute__((constructor)) static void feeyo_init(void)
{
    @autoreleasepool {
        fd_log(@"dylib loaded");
        fd_swizzle_serializer();
    }
}
