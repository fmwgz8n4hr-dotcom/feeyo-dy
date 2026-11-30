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
    NSLog(@"[feeyo v27] %@", s ?: @"(nil)");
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
    __block BOOL retried = NO;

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

    fd_step_fetch(bp, apt, out, fd_start_cursor(), 0, 10, finish);
}

/* ---------- 拦截一：NSURLProtocol ---------- */

@interface FeeyoURLProtocol : NSURLProtocol
@end

@implementation FeeyoURLProtocol

+ (BOOL)canInitWithRequest:(NSURLRequest *)request
{
    NSString *u = [[request URL] absoluteString];
    if (!u || ![u containsString:@"/airport/inqueuev5"]) return NO;
    if ([NSURLProtocol propertyForKey:kMark inRequest:request]) return NO;
    return YES;
}

+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request
{
    return request;
}

- (void)startLoading
{
    NSURLRequest *orig = [self request];
    NSMutableURLRequest *req = [[NSMutableURLRequest alloc] initWithURL:[orig URL]];
    [req setHTTPMethod:@"GET"];
    id hdrs = [orig allHTTPHeaderFields];
    if ([hdrs isKindOfClass:[NSDictionary class]]) {
        NSArray *ks = [(NSDictionary *)hdrs allKeys];
        for (NSUInteger i = 0; i < [ks count]; i++) {
            NSString *k = [ks objectAtIndex:i];
            [req setValue:fd_str([(NSDictionary *)hdrs objectForKey:k]) forHTTPHeaderField:k];
        }
    }
    [req setValue:@"1" forHTTPHeaderField:kMark];
    [req setTimeoutInterval:20.0];

    NSURLSessionDataTask *task = [[NSURLSession sharedSession]
        dataTaskWithRequest:req
          completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
            if (e) { [self.client URLProtocol:self didFailWithError:e]; return; }
            NSString *body = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil;
            NSString *u = [[orig URL] absoluteString];
            fd_process(body, u, ^(NSString *nb) {
                NSData *outData = nb ? [nb dataUsingEncoding:NSUTF8StringEncoding] : d;
                NSHTTPURLResponse *nr = nil;
                if ([r isKindOfClass:[NSHTTPURLResponse class]]) {
                    NSMutableDictionary *h = [NSMutableDictionary dictionaryWithDictionary:[(NSHTTPURLResponse *)r allHeaderFields]];
                    [h setObject:[NSString stringWithFormat:@"%lu", (unsigned long)[outData length]] forKey:@"Content-Length"];
                    nr = [[NSHTTPURLResponse alloc] initWithURL:[r URL]
                                                     statusCode:[(NSHTTPURLResponse *)r statusCode]
                                                    HTTPVersion:@"HTTP/1.1"
                                                   headerFields:h];
                }
                [self.client URLProtocol:self didReceiveResponse:(nr ?: r) cacheStoragePolicy:0];
                if (outData) [self.client URLProtocol:self didLoadData:outData];
                [self.client URLProtocolDidFinishLoading:self];
            });
          }];
    [task resume];
}

- (void)stopLoading
{
}

@end

/* ---------- 拦截二：NSURLSession completionHandler ---------- */

static IMP gOrigDataTaskCompletion = NULL;

static id fd_dataTaskWithRequestCompletion(id self, SEL _cmd, NSURLRequest *req, id handler)
{
    NSString *u = [[req URL] absoluteString];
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
 * 崩溃证据（2026-11-30 08:14:04，iOS 18.6，LCSign 签名包）：
 *   com.apple.root.default-qos → _dispatch_client_callout → pc=0xb5a15000（未映射）
 *   termination: CODESIGNING / Invalid Page
 * 即：有人在全局队列上投递了一个 invoke 指针是垃圾值的 block。
 * 合法 block 的 invoke 一定落在某个已加载镜像的 __TEXT 里，据此判定并丢弃。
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

static uintptr_t g_lo[FD_MAX_RANGES];
static uintptr_t g_hi[FD_MAX_RANGES];
static int g_nrange = 0;
static uint32_t g_seen_images = 0;

static void fd_refresh_code_ranges(void)
{
    uint32_t cnt = _dyld_image_count();
    if (cnt > FD_MAX_RANGES) cnt = FD_MAX_RANGES;
    g_nrange = 0;
    for (uint32_t i = 0; i < cnt; i++) {
        const struct fd_mach_header_64 *mh = (const struct fd_mach_header_64 *)_dyld_get_image_header(i);
        if (!mh || mh->magic != 0xfeedfacf) continue;
        intptr_t slide = _dyld_get_image_vmaddr_slide(i);
        const unsigned char *base = (const unsigned char *)mh;
        uint32_t off = sizeof(struct fd_mach_header_64);
        for (uint32_t k = 0; k < mh->ncmds && off + sizeof(struct fd_segment_command_64) <= mh->sizeofcmds + 32; k++) {
            const struct fd_segment_command_64 *sc = (const struct fd_segment_command_64 *)(base + off);
            if (sc->cmdsize < sizeof(struct fd_segment_command_64)) break;
            if (sc->cmd == 0x19 && sc->segname[0] == '_' && sc->segname[1] == '_'
                && sc->segname[2] == 'T' && sc->segname[3] == 'E'
                && sc->segname[4] == 'X' && sc->segname[5] == 'T') {
                if (g_nrange < FD_MAX_RANGES) {
                    uintptr_t lo = (uintptr_t)(sc->vmaddr + (uint64_t)slide);
                    g_lo[g_nrange] = lo;
                    g_hi[g_nrange] = lo + (uintptr_t)sc->vmsize;
                    g_nrange++;
                }
                break;
            }
            off += sc->cmdsize;
        }
    }
    g_seen_images = _dyld_image_count();
}

static BOOL fd_ptr_in_code(uintptr_t p)
{
    for (int i = 0; i < g_nrange; i++) {
        if (p >= g_lo[i] && p < g_hi[i]) return YES;
    }
    return NO;
}

static BOOL fd_work_ptr_ok(void *fn)
{
    if (!fn) return NO;
    if (_dyld_image_count() != g_seen_images) fd_refresh_code_ranges();
    if (fd_ptr_in_code((uintptr_t)fn)) return YES;
    fd_refresh_code_ranges();
    return fd_ptr_in_code((uintptr_t)fn);
}

static BOOL fd_block_ok(id blk)
{
    if (!blk) return NO;
    if (_dyld_image_count() != g_seen_images) fd_refresh_code_ranges();
    uintptr_t b = (uintptr_t)blk;
    uintptr_t invoke = *(uintptr_t *)(b + 16);   /* block 布局: isa, flags, reserved, invoke */
    if (fd_ptr_in_code(invoke)) return YES;
    fd_refresh_code_ranges();
    invoke = *(uintptr_t *)(b + 16);
    if (fd_ptr_in_code(invoke)) return YES;
    fd_log([NSString stringWithFormat:@"拦下野指针 block：invoke=%p（已丢弃，防自毁）", (void *)invoke]);
    return NO;
}

/* 取 libdispatch 真实函数（指定 handle 拿，绕过 interpose 自身） */
static void *g_libdispatch = NULL;
static void *fd_real_sym(const char *name)
{
    if (!g_libdispatch) {
        static const char *paths[] = {"/usr/lib/libdispatch.dylib",
                                      "/usr/lib/system/libdispatch.dylib",
                                      "/usr/lib/libSystem.B.dylib"};
        for (int i = 0; i < 3 && !g_libdispatch; i++) {
            g_libdispatch = dlopen(paths[i], RTLD_LAZY);
        }
    }
    return g_libdispatch ? dlsym(g_libdispatch, name) : NULL;
}

typedef void (*fd_async_blk_fn)(void *, id);
typedef void (*fd_async_f_fn)(void *, void *, void *);
typedef void (*fd_after_blk_fn)(dispatch_time_t, void *, id);
typedef void (*fd_after_f_fn)(dispatch_time_t, void *, void *, void *);
typedef void (*fd_group_blk_fn)(void *, void *, id);
typedef void (*fd_group_f_fn)(void *, void *, void *, void *);

static fd_async_blk_fn g_da = NULL;
static fd_async_f_fn g_daf = NULL;
static fd_after_blk_fn g_dat = NULL;
static fd_after_f_fn g_datf = NULL;
static fd_group_blk_fn g_dga = NULL;
static fd_group_f_fn g_dgaf = NULL;
static fd_async_blk_fn g_dba = NULL;
static fd_async_f_fn g_dbaf = NULL;

#define FD_RESOLVE(slot, name) do { if (!slot) slot = (typeof(slot))fd_real_sym(name); if (!slot) return; } while (0)

static void fd_h_dispatch_async(void *q, id blk)
{
    FD_RESOLVE(g_da, "dispatch_async");
    if (!fd_block_ok(blk)) return;
    g_da(q, blk);
}

static void fd_h_dispatch_async_f(void *q, void *ctx, void *work)
{
    FD_RESOLVE(g_daf, "dispatch_async_f");
    if (!fd_work_ptr_ok(work)) { fd_log(@"拦下野指针函数投递：dispatch_async_f"); return; }
    g_daf(q, ctx, work);
}

static void fd_h_dispatch_after(dispatch_time_t w, void *q, id blk)
{
    FD_RESOLVE(g_dat, "dispatch_after");
    if (!fd_block_ok(blk)) return;
    g_dat(w, q, blk);
}

static void fd_h_dispatch_after_f(dispatch_time_t w, void *q, void *ctx, void *work)
{
    FD_RESOLVE(g_datf, "dispatch_after_f");
    if (!fd_work_ptr_ok(work)) { fd_log(@"拦下野指针函数投递：dispatch_after_f"); return; }
    g_datf(w, q, ctx, work);
}

static void fd_h_group_async(void *g, void *q, id blk)
{
    FD_RESOLVE(g_dga, "dispatch_group_async");
    if (!fd_block_ok(blk)) return;
    g_dga(g, q, blk);
}

static void fd_h_group_async_f(void *g, void *q, void *ctx, void *work)
{
    FD_RESOLVE(g_dgaf, "dispatch_group_async_f");
    if (!fd_work_ptr_ok(work)) { fd_log(@"拦下野指针函数投递：dispatch_group_async_f"); return; }
    g_dgaf(g, q, ctx, work);
}

static void fd_h_barrier_async(void *q, id blk)
{
    FD_RESOLVE(g_dba, "dispatch_barrier_async");
    if (!fd_block_ok(blk)) return;
    g_dba(q, blk);
}

static void fd_h_barrier_async_f(void *q, void *ctx, void *work)
{
    FD_RESOLVE(g_dbaf, "dispatch_barrier_async_f");
    if (!fd_work_ptr_ok(work)) { fd_log(@"拦下野指针函数投递：dispatch_barrier_async_f"); return; }
    g_dbaf(q, ctx, work);
}

#define FD_INTERPOSE(repl, orig) \
    __attribute__((used)) static struct { const void *r; const void *o; } \
    fd_ip_##orig __attribute__((section("__DATA,__interpose"))) = { (const void *)(repl), (const void *)(orig) }

FD_INTERPOSE(fd_h_dispatch_async, dispatch_async);
FD_INTERPOSE(fd_h_dispatch_async_f, dispatch_async_f);
FD_INTERPOSE(fd_h_dispatch_after, dispatch_after);
FD_INTERPOSE(fd_h_dispatch_after_f, dispatch_after_f);
FD_INTERPOSE(fd_h_group_async, dispatch_group_async);
FD_INTERPOSE(fd_h_group_async_f, dispatch_group_async_f);
FD_INTERPOSE(fd_h_barrier_async, dispatch_barrier_async);
FD_INTERPOSE(fd_h_barrier_async_f, dispatch_barrier_async_f);

/* ---------- 入口 ---------- */


__attribute__((constructor)) static void feeyo_init(void)
{
    @autoreleasepool {
        fd_log(@"dylib loaded");
        [NSURLProtocol registerClass:[FeeyoURLProtocol class]];
        fd_swizzle_session();
    }
}
