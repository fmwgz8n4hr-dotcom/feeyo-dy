/* 编译链探针：验证 ubuntu runner 上能用 clang+lld 产出 arm64 iOS dylib
 * 只用运行时符号（objc_msgSend / NSString 字面量 / CommonCrypto），不依赖 SDK 头文件
 */
typedef struct objc_object *id;
typedef struct objc_selector *SEL;
extern id objc_getClass(const char *name);
extern SEL sel_registerName(const char *name);
extern id objc_msgSend(id self, SEL op, ...);

extern unsigned int CC_MD5(const void *data, unsigned int len, unsigned char *md);

__attribute__((constructor)) static void feeyo_probe_init(void)
{
    id pool = objc_msgSend(objc_getClass("NSAutoreleasePool"), sel_registerName("new"));
    id s = (id)@"feeyo-probe-ok";
    unsigned char md[16];
    CC_MD5("abc", 3, md);
    id info = objc_msgSend(objc_getClass("NSProcessInfo"), sel_registerName("processInfo"));
    (void)s; (void)info;
    objc_msgSend(pool, sel_registerName("drain"));
}
