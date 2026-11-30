/* fnd.h — 最小 Foundation/运行时 声明集
 * 目的：在无 iOS SDK 的主机（ubuntu + clang + ld64.lld）上交叉编译 arm64 dylib。
 * 所有符号在链接期用 -undefined dynamic_lookup 挂着，运行时由系统库解析。
 */
#ifndef FND_H
#define FND_H

typedef signed char BOOL;
typedef long NSInteger;
typedef unsigned long NSUInteger;
typedef double CGFloat;
typedef unsigned long size_t;
typedef long ssize_t;
typedef void (*IMP)(void);
typedef unsigned int uint32_t;
typedef unsigned long long uint64_t;
typedef long intptr_t;
typedef unsigned long uintptr_t;

#define nil ((id)0)
#define NULL ((void *)0)
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil_s ((NSString *)0)

typedef struct objc_object *id;
typedef struct objc_selector *SEL;
typedef struct objc_class *Class;
typedef struct objc_method *Method;
typedef struct objc_method_list *MethodList;

@class NSData;
@class NSArray;
@class NSDictionary;
@class NSString;
@class NSError;
@class NSURL;
@class NSURLRequest;
@class NSURLResponse;
@class NSMutableURLRequest;

typedef enum {
    NSUTF8StringEncoding = 4,
    NSISOLatin1StringEncoding = 5
} NSStringEncoding;

typedef enum {
    NSJSONReadingMutableContainers = 1,
    NSJSONReadingMutableLeaves = 2,
    NSJSONReadingFragmentsAllowed = 4
} NSJSONReadingOptions;
typedef enum { NSJSONWritingPrettyPrinted = 1 } NSJSONWritingOptions;

typedef enum { NSOrderedAscending = -1, NSOrderedSame = 0, NSOrderedDescending = 1 } NSComparisonResult;


/* ---- 运行时 ---- */
extern id objc_getClass(const char *name);
extern Class objc_getMetaClass(const char *name);
extern SEL sel_registerName(const char *name);
extern const char *sel_getName(SEL sel);
extern id objc_msgSend(id self, SEL op, ...);
extern int objc_getClassList(Class *buffer, int count);
extern Class class_getSuperclass(Class cls);
extern const char *class_getName(Class cls);
extern Method class_getInstanceMethod(Class cls, SEL name);
extern Method class_getClassMethod(Class cls, SEL name);
extern IMP method_getImplementation(Method m);
extern IMP method_setImplementation(Method m, IMP imp);
extern void method_exchangeImplementations(Method a, Method b);
extern IMP imp_implementationWithBlock(void *block);
extern BOOL class_addMethod(Class cls, SEL name, IMP imp, const char *types);
extern IMP class_replaceMethod(Class cls, SEL name, IMP imp, const char *types);
extern Class objc_allocateClassPair(Class superclass, const char *name, size_t extra);
extern void objc_registerClassPair(Class cls);
extern const char *object_getClassName(id obj);
extern Class object_getClass(id obj);
extern id objc_retain(id obj);
extern void objc_release(id obj);
extern id objc_autorelease(id obj);
extern void objc_autoreleasePoolPush(void);
extern void objc_autoreleasePoolPop(void *pool);

/* ---- 基本类 ---- */
__attribute__((objc_root_class))
@interface NSObject
+ (id)alloc;
+ (id)new;
+ (Class)class;
- (id)init;
- (Class)class;
- (Class)superclass;
- (BOOL)isKindOfClass:(Class)c;
- (BOOL)isEqual:(id)o;
- (BOOL)respondsToSelector:(SEL)s;
- (id)performSelector:(SEL)s;
- (NSUInteger)hash;
- (id)copy;
- (id)mutableCopy;
- (void)release;
- (id)retain;
+ (BOOL)instancesRespondToSelector:(SEL)s;
@end

@interface NSNumber : NSObject
+ (NSNumber *)numberWithInt:(int)v;
+ (NSNumber *)numberWithLongLong:(long long)v;
+ (NSNumber *)numberWithDouble:(double)v;
+ (NSNumber *)numberWithBool:(BOOL)v;
- (int)intValue;
- (long long)longLongValue;
- (double)doubleValue;
- (BOOL)boolValue;
- (NSString *)stringValue;
@end

@interface NSString : NSObject
+ (instancetype)stringWithUTF8String:(const char *)s;
+ (instancetype)stringWithFormat:(NSString *)fmt, ...;
- (NSUInteger)length;
- (const char *)UTF8String;
- (id)initWithData:(NSData *)d encoding:(NSStringEncoding)e;
- (NSData *)dataUsingEncoding:(NSStringEncoding)e;
- (BOOL)hasPrefix:(NSString *)s;
- (BOOL)hasSuffix:(NSString *)s;
- (BOOL)containsString:(NSString *)s;
- (NSArray *)componentsSeparatedByString:(NSString *)s;
- (NSString *)stringByReplacingOccurrencesOfString:(NSString *)a withString:(NSString *)b;
- (NSString *)stringByTrimmingCharactersInSet:(id)set;
- (NSString *)lowercaseString;
- (NSString *)uppercaseString;
- (NSComparisonResult)compare:(NSString *)s;
- (BOOL)isEqualToString:(NSString *)s;
- (double)doubleValue;
- (long long)longLongValue;
- (NSData *)dataUsingEncoding:(NSStringEncoding)e allowLossyConversion:(BOOL)l;
- (NSString *)stringByAppendingString:(NSString *)s;
- (NSString *)stringByRemovingPercentEncoding;
- (NSString *)stringByAppendingPathComponent:(NSString *)s;
@end

@interface NSMutableString : NSString
+ (instancetype)string;
- (void)appendString:(NSString *)s;
- (void)appendFormat:(NSString *)fmt, ...;
@end

@interface NSData : NSObject
+ (instancetype)data;
+ (instancetype)dataWithBytes:(const void *)b length:(NSUInteger)l;
+ (instancetype)dataWithContentsOfFile:(NSString *)p;
+ (instancetype)dataWithBase64EncodedString:(NSString *)s options:(NSUInteger)o;
- (instancetype)initWithBase64EncodedString:(NSString *)s options:(NSUInteger)o;
- (NSString *)base64EncodedStringWithOptions:(NSUInteger)o;
- (instancetype)initWithBytes:(const void *)b length:(NSUInteger)l;
- (const void *)bytes;
- (NSUInteger)length;
- (BOOL)writeToFile:(NSString *)p atomically:(BOOL)a;
@end

@interface NSMutableData : NSData
+ (instancetype)dataWithCapacity:(NSUInteger)c;
- (void)appendBytes:(const void *)b length:(NSUInteger)l;
- (void)appendData:(NSData *)d;
- (void *)mutableBytes;
- (void)setLength:(NSUInteger)l;
@end

@interface NSArray : NSObject
+ (instancetype)array;
+ (instancetype)arrayWithObjects:(const id *)objs count:(NSUInteger)cnt;
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)i;
- (id)lastObject;
- (id)firstObject;
- (BOOL)containsObject:(id)o;
- (NSUInteger)countByEnumeratingWithState:(void *)state objects:(id *)buf count:(NSUInteger)len;
- (NSArray *)sortedArrayUsingComparator:(NSInteger (^)(id a, id b))cmp;
- (NSArray *)arrayByAddingObjectsFromArray:(NSArray *)o;
- (NSString *)componentsJoinedByString:(NSString *)s;
@end

@interface NSMutableArray : NSArray
+ (instancetype)array;
+ (instancetype)arrayWithCapacity:(NSUInteger)c;
+ (instancetype)arrayWithArray:(NSArray *)a;
- (void)addObject:(id)o;
- (void)addObjectsFromArray:(NSArray *)a;
- (void)removeObjectAtIndex:(NSUInteger)i;
- (void)sortUsingComparator:(NSInteger (^)(id a, id b))cmp;
- (void)insertObject:(id)o atIndex:(NSUInteger)i;
@end

@interface NSDictionary : NSObject
+ (instancetype)dictionary;
+ (instancetype)dictionaryWithObjects:(const id *)objs forKeys:(const id *)keys count:(NSUInteger)cnt;
+ (instancetype)dictionaryWithObject:(id)o forKey:(id)k;
- (id)objectForKey:(id)k;
- (id)objectForKeyedSubscript:(id)k;
- (NSArray *)allKeys;
- (NSArray *)allValues;
- (NSUInteger)count;
- (NSArray *)allKeysForObject:(id)o;
@end

@interface NSMutableDictionary : NSDictionary
+ (instancetype)dictionary;
+ (instancetype)dictionaryWithDictionary:(NSDictionary *)d;
- (void)setObject:(id)o forKey:(id)k;
- (void)setObject:(id)o forKeyedSubscript:(id)k;
- (void)removeObjectForKey:(id)k;
- (void)removeAllObjects;
@end

@interface NSNumberFormatter : NSObject
+ (instancetype)alloc;
- (NSString *)stringFromNumber:(NSNumber *)n;
@end

@interface NSDate : NSObject
+ (instancetype)date;
+ (instancetype)dateWithTimeIntervalSince1970:(double)t;
- (double)timeIntervalSince1970;
- (NSDate *)dateByAddingTimeInterval:(double)t;
@end

@interface NSDateFormatter : NSObject
+ (instancetype)alloc;
- (id)init;
- (void)setDateFormat:(NSString *)s;
- (void)setTimeZone:(id)tz;
- (NSString *)stringFromDate:(NSDate *)d;
- (NSDate *)dateFromString:(NSString *)s;
@end

@interface NSTimeZone : NSObject
+ (id)localTimeZone;
+ (id)timeZoneWithName:(NSString *)n;
@end

@interface NSCalendar : NSObject
+ (id)currentCalendar;
- (id)components:(NSUInteger)unit fromDate:(NSDate *)d;
@end

@interface NSNull : NSObject
+ (id)null;
@end

@interface NSError : NSObject
- (NSInteger)code;
- (NSString *)localizedDescription;
@end

@interface NSCharacterSet : NSObject
+ (id)whitespaceAndNewlineCharacterSet;
@end

/* ---- 网络 ---- */
@interface NSURL : NSObject
+ (instancetype)URLWithString:(NSString *)s;
- (NSString *)absoluteString;
- (NSString *)path;
- (NSString *)host;
- (NSString *)query;
- (id)scheme;
@end

@interface NSURLRequest : NSObject
+ (instancetype)requestWithURL:(NSURL *)u;
- (NSURL *)URL;
- (id)allHTTPHeaderFields;
- (NSString *)HTTPMethod;
- (id)valueForHTTPHeaderField:(NSString *)f;
- (NSData *)HTTPBody;
- (void)setHTTPBody:(NSData *)b;
@end

@interface NSMutableURLRequest : NSURLRequest
+ (instancetype)requestWithURL:(NSURL *)u;
- (instancetype)initWithURL:(NSURL *)u;
- (void)setURL:(NSURL *)u;
- (void)setHTTPMethod:(NSString *)m;
- (void)setValue:(NSString *)v forHTTPHeaderField:(NSString *)f;
- (void)setTimeoutInterval:(double)t;
@end

@interface NSURLResponse : NSObject
- (NSURL *)URL;
- (NSString *)MIMEType;
- (long long)expectedContentLength;
@end

@interface NSHTTPURLResponse : NSURLResponse
- (instancetype)initWithURL:(NSURL *)u statusCode:(NSInteger)sc HTTPVersion:(NSString *)v headerFields:(NSDictionary *)h;
- (NSInteger)statusCode;
- (id)allHeaderFields;
@end

@interface NSURLSessionConfiguration : NSObject
+ (instancetype)defaultSessionConfiguration;
+ (instancetype)ephemeralSessionConfiguration;
- (id)protocolClasses;
- (void)setProtocolClasses:(id)a;
- (void)setTimeoutIntervalForRequest:(double)t;
- (void)setHTTPAdditionalHeaders:(id)h;
@end

@interface NSURLSessionDataTask : NSObject
- (void)resume;
- (void)cancel;
- (NSURLRequest *)originalRequest;
@end

@interface NSURLSession : NSObject
+ (NSURLSession *)sharedSession;
+ (NSURLSession *)sessionWithConfiguration:(NSURLSessionConfiguration *)c;
+ (NSURLSession *)sessionWithConfiguration:(NSURLSessionConfiguration *)c delegate:(id)d delegateQueue:(id)q;
- (NSURLSessionDataTask *)dataTaskWithRequest:(NSURLRequest *)r;
- (NSURLSessionDataTask *)dataTaskWithRequest:(NSURLRequest *)r completionHandler:(void (^)(NSData *, NSURLResponse *, NSError *))h;
- (NSURLSessionDataTask *)dataTaskWithURL:(NSURL *)u completionHandler:(void (^)(NSData *, NSURLResponse *, NSError *))h;
- (void)invalidateAndCancel;
@end

@interface NSURLProtocol : NSObject
+ (BOOL)registerClass:(Class)c;
+ (void)unregisterClass:(Class)c;
+ (id)propertyForKey:(NSString *)k inRequest:(NSURLRequest *)r;
+ (void)setProperty:(id)v forKey:(NSString *)k inRequest:(NSMutableURLRequest *)r;
+ (BOOL)canInitWithRequest:(NSURLRequest *)r;
+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)r;
- (id)initWithRequest:(NSURLRequest *)r cachedResponse:(id)c client:(id)client;
- (void)startLoading;
- (void)stopLoading;
- (NSURLRequest *)request;
- (id)client;
@end

@protocol NSURLProtocolClient
- (void)URLProtocol:(NSURLProtocol *)p didReceiveResponse:(NSURLResponse *)r cacheStoragePolicy:(NSUInteger)policy;
- (void)URLProtocol:(NSURLProtocol *)p didLoadData:(NSData *)d;
- (void)URLProtocol:(NSURLProtocol *)p didFinishLoadingWithError:(NSError *)e;
- (void)URLProtocol:(NSURLProtocol *)p didFailWithError:(NSError *)e;
- (void)URLProtocolDidFinishLoading:(NSURLProtocol *)p;
@end

/* ---- 其它 ---- */
@interface NSUserDefaults : NSObject
+ (id)standardUserDefaults;
- (id)objectForKey:(NSString *)k;
- (void)setObject:(id)v forKey:(NSString *)k;
- (void)removeObjectForKey:(NSString *)k;
- (void)synchronize;
@end

@interface NSJSONSerialization : NSObject
+ (id)JSONObjectWithData:(NSData *)d options:(NSUInteger)o error:(NSError **)e;
+ (NSData *)dataWithJSONObject:(id)o options:(NSUInteger)o error:(NSError **)e;
+ (BOOL)isValidJSONObject:(id)o;
@end

@interface NSFileManager : NSObject
+ (id)defaultManager;
- (id)attributesOfItemAtPath:(NSString *)p error:(NSError **)e;
@end

@interface NSBundle : NSObject
+ (NSBundle *)mainBundle;
- (NSString *)bundlePath;
- (NSString *)executablePath;
- (NSString *)pathForResource:(NSString *)n ofType:(NSString *)t;
@end

@interface NSProcessInfo : NSObject
+ (id)processInfo;
- (id)environment;
- (id)processName;
- (NSInteger)processIdentifier;
- (id)arguments;
@end

@interface UIApplication_stub : NSObject
@end

/* ---- CommonCrypto ---- */
typedef int CCCryptorStatus;
typedef unsigned int CCOperation;
enum { kCCEncrypt = 0, kCCDecrypt = 1 };
enum { kCCAlgorithmAES128 = 0, kCCAlgorithmAES = 0 };
enum { kCCOptionPKCS7Padding = 1, kCCOptionECBMode = 2 };
enum { kCCSuccess = 0, kCCDecodeError = -4304 };

extern CCCryptorStatus CCCrypt(CCOperation op, unsigned int alg, unsigned int options,
                               const void *key, size_t keyLen, const void *iv,
                               const void *dataIn, size_t dataInLength,
                               void *dataOut, size_t dataOutAvailable, size_t *dataOutMoved);
extern unsigned int CC_MD5(const void *data, unsigned int len, unsigned char *md);


/* ---- libdispatch（用于拦截野指针 block 的投递） ---- */
typedef void *dispatch_queue_t;
typedef void *dispatch_group_t;
typedef unsigned long long dispatch_time_t;
typedef void (^dispatch_block_t)(void);
typedef void (*dispatch_function_t)(void *);

extern void dispatch_async(dispatch_queue_t q, dispatch_block_t b);
extern void dispatch_async_f(dispatch_queue_t q, void *ctx, dispatch_function_t work);
extern void dispatch_after(dispatch_time_t when, dispatch_queue_t q, dispatch_block_t b);
extern void dispatch_after_f(dispatch_time_t when, dispatch_queue_t q, void *ctx, dispatch_function_t work);
extern void dispatch_group_async(dispatch_group_t g, dispatch_queue_t q, dispatch_block_t b);
extern void dispatch_group_async_f(dispatch_group_t g, dispatch_queue_t q, void *ctx, dispatch_function_t work);
extern void dispatch_barrier_async(dispatch_queue_t q, dispatch_block_t b);
extern void dispatch_barrier_async_f(dispatch_queue_t q, void *ctx, dispatch_function_t work);

extern void *_dispatch_client_callout(void *ctxt, void *f);

/* ---- dyld 镜像枚举 ---- */
extern uint32_t _dyld_image_count(void);
extern const void *_dyld_get_image_header(uint32_t i);
extern intptr_t _dyld_get_image_vmaddr_slide(uint32_t i);
extern const char *_dyld_get_image_name(uint32_t i);
extern int mprotect(void *addr, size_t len, int prot);
extern int getpagesize(void);
extern void _dyld_register_func_for_add_image(void (*func)(const void *mh, intptr_t slide));


#define RTLD_NEXT ((void *)-1)

/* ---- C 库（libSystem，运行时解析） ---- */
/* ---- Blocks runtime（libSystem） ---- */
extern void *_Block_copy(id aBlock);
extern void _Block_release(void *aBlock);

extern void *dlopen(const char *path, int mode);
extern void *dlsym(void *handle, const char *symbol);
extern int dladdr(const void *addr, void *info);
extern int dlclose(void *handle);
#define RTLD_LAZY 0x1
#define RTLD_NOW 0x2
#define RTLD_DEFAULT ((void *)-2)

extern void NSLog(id format, ...);
extern int printf(const char *fmt, ...);
extern int snprintf(char *buf, size_t n, const char *fmt, ...);
extern void *malloc(size_t n);
extern void free(void *p);
extern size_t strlen(const char *s);
extern int strcmp(const char *a, const char *b);
extern int strncmp(const char *a, const char *b, size_t n);
extern char *strdup(const char *s);
extern char *strstr(const char *h, const char *n);
extern char *strrchr(const char *s, int c);
extern void *memcpy(void *d, const void *s, size_t n);
extern void *memset(void *d, int c, size_t n);
extern int time(int *t);
extern int getpid(void);
extern int getppid(void);
extern int usleep(unsigned int us);
extern int sleep(unsigned int s);

#endif
