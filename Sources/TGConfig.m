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
            // 扩展示例（默认关闭）：五指上滑 → 运行 shell 命令
            @{
                @"name": @"五指上滑 → 打开访达（示例）",
                @"enabled": @NO,
                @"type": @"swipe",
                @"fingers": @5,
                @"direction": @"up",
                @"minDistance": @0.07,
                @"action": @{ @"kind": @"shell", @"command": @"open -a Finder" }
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

- (BOOL)save {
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
    return [data writeToFile:self.path atomically:YES];
}

@end
