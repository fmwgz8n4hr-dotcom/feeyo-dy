/* FeeyoV39.dylib —— 空壳 + 一个空 ObjC 类（不继承 NSURLProtocol、不做任何事）
 * 目的：v38（有类、不注册）会闪退，v34（无类）不闪。这一版只多一个空类，用来确认「类本身」是不是触发点。
 */
typedef struct objc_object *id;
extern void NSLog(id format, ...);

__attribute__((objc_root_class))
@interface FDPlain : NSObject
@end

@implementation FDPlain
@end

__attribute__((constructor)) static void feeyo_min2_init(void)
{
    NSLog(@"[feeyo v39] plain class loaded");
}
