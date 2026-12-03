#import <Foundation/Foundation.h>
#import "TGRule.h"

NS_ASSUME_NONNULL_BEGIN

@interface TGConfig : NSObject

@property (nonatomic, copy) NSArray<TGRule *> *rules;
@property (nonatomic, assign) BOOL invertY;
@property (nonatomic, assign) BOOL logDetections;
@property (nonatomic, copy) NSString *path;

// iCloud Drive 副本（~/Library/Mobile Documents/com~apple~CloudDocs/四叶草手势/config.json）
// 开启后每次保存配置会同步写一份到 iCloud，多台 Mac 可互相同步
@property (nonatomic, assign) BOOL syncToICloud;

+ (instancetype)loadOrCreateDefault;
- (BOOL)reload;
- (BOOL)save;

// 写入任意路径（导出 / iCloud 上传共用）
- (BOOL)writeToPath:(NSString *)path;
// iCloud 副本路径；未登录 iCloud Drive 时返回 nil
+ (nullable NSString *)icloudConfigPath;
// 从任意路径读取（导入 / iCloud 下载共用）
- (BOOL)loadRulesFromPath:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
