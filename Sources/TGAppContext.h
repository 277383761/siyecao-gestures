// TGAppContext — 当前前台应用的身份信息，用于「按应用生效」的手势规则
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface TGAppContext : NSObject <NSCopying>

@property (nonatomic, copy, nullable) NSString *bundleID;     // com.apple.Safari
@property (nonatomic, copy, nullable) NSString *name;         // Safari
@property (nonatomic, copy, nullable) NSString *executable;   // Safari
@property (nonatomic, copy, nullable) NSString *path;         // /Applications/Safari.app

+ (instancetype)contextWithBundleID:(nullable NSString *)bundleID
                               name:(nullable NSString *)name;

- (NSString *)displayName;   // 优先本地化名称，其次 Bundle ID

// token 可以是 Bundle ID、应用名、可执行文件名，支持 * 与 ? 通配（不区分大小写）
- (BOOL)matchesAnyToken:(NSArray<NSString *> *)tokens;
- (BOOL)matchesToken:(NSString *)token;

@end

NS_ASSUME_NONNULL_END