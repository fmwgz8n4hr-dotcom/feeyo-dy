/* FeeyoV39.dylib —— 空壳 + 一个空 ObjC 类（不继承 NSURLProtocol、不做任何事）
 * 目的：v38（有类、不注册）点机场闪退，v34（无类）不闪。这一版只多一个空类，二分确认「类本身」是不是触发点。
 */
#import "fnd.h"

@interface FDPlain : NSObject
@end

@implementation FDPlain
@end

__attribute__((constructor)) static void feeyo_min2_init(void)
{
    NSLog(@"[feeyo v39] plain class loaded");
}
