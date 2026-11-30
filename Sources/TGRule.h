// TGRule — 一条手势规则，从 JSON 解析而来
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

typedef NS_ENUM(NSInteger, TGRuleType) {
    TGRuleTypeSwipe,
    TGRuleTypeTap,
};

@interface TGRule : NSObject

@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, assign) TGRuleType type;
@property (nonatomic, assign) int fingers;          // 触发手指数
@property (nonatomic, copy) NSString *direction;    // swipe: down/up/left/right
@property (nonatomic, assign) double minDistance;   // swipe: 主轴最小位移（归一化）
@property (nonatomic, assign) double maxCross;      // swipe: 副轴最大位移
@property (nonatomic, assign) double maxCrossRatio;  // swipe: 副轴/主轴位移比例上限
@property (nonatomic, assign) double maxDuration;   // swipe/tap: 最大时长（秒）
@property (nonatomic, assign) double maxMovement;   // tap: 最大移动范围

// 动作
@property (nonatomic, copy) NSString *actionKind;   // key / mouse / shell
@property (nonatomic, assign) CGKeyCode keyCode;    // key 动作
@property (nonatomic, assign) CGEventFlags keyFlags;
@property (nonatomic, assign) NSString *keyName;    // 仅用于日志
@property (nonatomic, assign) NSString *mouseButton; // middle / left / right
@property (nonatomic, copy) NSString *shellCommand;  // shell 动作：用 /bin/sh -c 执行

+ (nullable instancetype)ruleFromDictionary:(NSDictionary *)dict;
- (NSDictionary *)dictionary;   // 序列化回 JSON

@end
