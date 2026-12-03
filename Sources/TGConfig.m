#import "TGConfig.h"

static NSString *TGConfigDir(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/TrackpadGestures"];
}

static NSDictionary *TGDefaultConfig(void) {
    return @{
        @"invertY": @NO,
        @"logDetections": @YES,
        @"gestures": @[
            @{
                @"name": @"四指下滑 → 关闭窗口 (⌘W)",
                @"enabled": @YES,
                @"type": @"swipe",
                @"fingers": @4,
                @"direction": @"down",
                @"minDistance": @0.07,
                @"maxCross": @0.30,
                @"maxDuration": @1.2,
                @"action": @{ @"kind": @"key", @"key": @"w", @"modifiers": @[@"cmd"] }
            },
            @{
                @"name": @"四指轻点 → 鼠标中键",
                @"enabled": @YES,
                @"type": @"tap",
                @"fingers": @4,
                @"maxDuration": @0.35,
                @"maxMovement": @0.035,
                @"action": @{ @"kind": @"mouse", @"button": @"middle" }
            },
            // 以下为新增能力的示例，默认关闭；可在面板「预设」里一键添加
            @{
                @"name": @"四指双击 → 显示桌面",
                @"enabled": @NO,
                @"type": @"tap",
                @"fingers": @4,
                @"taps": @2,
                @"tapWindow": @0.30,
                @"maxDuration": @0.35,
                @"maxMovement": @0.035,
                @"action": @{ @"kind": @"key", @"key": @"f11", @"modifiers": @[] }
            },
            @{
                @"name": @"四指长按 → 任务控制",
                @"enabled": @NO,
                @"type": @"hold",
                @"fingers": @4,
                @"holdDuration": @0.55,
                @"maxMovement": @0.04,
                @"action": @{ @"kind": @"key", @"key": @"up", @"modifiers": @[@"ctrl"] }
            },
            @{
                @"name": @"浏览器四指轻点 → 新建标签页",
                @"enabled": @NO,
                @"type": @"tap",
                @"fingers": @4,
                @"maxDuration": @0.35,
                @"maxMovement": @0.035,
                @"scope": @"include",
                @"apps": @[@"com.apple.Safari", @"com.google.Chrome"],
                @"action": @{ @"kind": @"key", @"key": @"t", @"modifiers": @[@"cmd"] }
            },
            @{
                @"name": @"访达四指轻点 → 打开所选",
                @"enabled": @NO,
                @"type": @"tap",
                @"fingers": @4,
                @"maxDuration": @0.35,
                @"maxMovement": @0.035,
                @"scope": @"include",
                @"apps": @[@"com.apple.finder"],
                @"action": @{ @"kind": @"key", @"key": @"o", @"modifiers": @[@"cmd"] }
            },
            @{
                @"name": @"右边起手左滑 → 后退",
                @"enabled": @NO,
                @"type": @"edgeSwipe",
                @"fingers": @4,
                @"edge": @"right",
                @"edgeSize": @0.10,
                @"direction": @"left",
                @"minDistance": @0.07,
                @"maxCross": @0.30,
                @"maxDuration": @1.2,
                @"action": @{ @"kind": @"key", @"key": @"[", @"modifiers": @[@"cmd"] }
            },
            @{
                @"name": @"⌥ + 四指长按 → 退出应用",
                @"enabled": @NO,
                @"type": @"hold",
                @"fingers": @4,
                @"holdDuration": @0.55,
                @"maxMovement": @0.04,
                @"modifiers": @[@"alt"],
                @"modifiersExact": @YES,
                @"action": @{ @"kind": @"key", @"key": @"q", @"modifiers": @[@"cmd"] }
            }
        ]
    };
}

@implementation TGConfig

+ (instancetype)loadOrCreateDefault {
    [[NSFileManager defaultManager] createDirectoryAtPath:TGConfigDir()
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    TGConfig *cfg = [TGConfig new];
    const char *override = getenv("TG_CONFIG_PATH");
    cfg.path = override ? [NSString stringWithUTF8String:override]
                        : [TGConfigDir() stringByAppendingPathComponent:@"config.json"];
    if (override) {
        [cfg reload];
        return cfg;
    }

    if (![[NSFileManager defaultManager] fileExistsAtPath:cfg.path]) {
        NSData *data = [NSJSONSerialization dataWithJSONObject:TGDefaultConfig()
                                                       options:NSJSONWritingPrettyPrinted error:NULL];
        [data writeToFile:cfg.path atomically:YES];
    }
    [cfg reload];
    return cfg;
}

- (BOOL)reload {
    NSData *data = [NSData dataWithContentsOfFile:self.path];
    if (!data) {
        NSLog(@"[TGConfig] 读取失败: %@", self.path);
        return NO;
    }
    NSError *err = nil;
    NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:&err];
    if (![json isKindOfClass:[NSDictionary class]]) {
        NSLog(@"[TGConfig] JSON 解析失败: %@", err);
        return NO;
    }

    self.invertY = json[@"invertY"] ? [json[@"invertY"] boolValue] : NO;
    self.logDetections = json[@"logDetections"] ? [json[@"logDetections"] boolValue] : YES;

    NSMutableArray *rules = [NSMutableArray array];
    for (NSDictionary *d in json[@"gestures"]) {
        TGRule *r = [TGRule ruleFromDictionary:d];
        if (r) [rules addObject:r];
    }
    self.rules = rules;
    return YES;
}

- (BOOL)loadRulesFromPath:(NSString *)path {
    NSString *oldPath = self.path;
    self.path = path;
    BOOL ok = [self reload];
    self.path = oldPath;
    return ok;
}

- (BOOL)writeToPath:(NSString *)path {
    NSMutableArray *arr = [NSMutableArray array];
    for (TGRule *r in self.rules) [arr addObject:[r dictionary]];
    NSDictionary *json = @{
        @"invertY": @(self.invertY),
        @"logDetections": @(self.logDetections),
        @"gestures": arr
    };
    NSError *err = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:json
                                                   options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys
                                                     error:&err];
    if (!data) return NO;
    return [data writeToFile:path atomically:YES];
}

- (BOOL)save {
    if (![self writeToPath:self.path]) return NO;
    if (self.syncToICloud) {
        NSString *icloud = [TGConfig icloudConfigPath];
        if (icloud) {
            [self writeToPath:icloud];   // 失败不阻断本地保存，仅记录
            NSLog(@"[TGConfig] 已同步配置到 iCloud");
        } else {
            NSLog(@"[TGConfig] iCloud Drive 不可用，跳过同步");
        }
    }
    return YES;
}

+ (NSString *)icloudConfigPath {
    NSString *cloud = [NSHomeDirectory() stringByAppendingPathComponent:
                       @"Library/Mobile Documents/com~apple~CloudDocs"];
    BOOL isDir = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath:cloud isDirectory:&isDir] || !isDir) {
        return nil;
    }
    NSString *dir = [cloud stringByAppendingPathComponent:@"四叶草手势"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    return [dir stringByAppendingPathComponent:@"config.json"];
}

@end
