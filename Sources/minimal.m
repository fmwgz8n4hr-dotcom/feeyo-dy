/* FeeyoV34.dylib —— 空壳探针：只证明「我们存在」，不做任何事 */
typedef struct objc_object *id;
extern void NSLog(id format, ...);

__attribute__((constructor)) static void feeyo_min_init(void)
{
    NSLog(@"[feeyo v34] minimal dylib loaded");
}
