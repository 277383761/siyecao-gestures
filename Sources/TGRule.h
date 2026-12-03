// TGRule — 一条手势规则，从 JSON 解析而来
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "TGAppContext.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, TGRuleType) {
    TGRuleTypeSwipe = 0,   // 滑动
    TGRuleTypeTap,         // 轻点（可 1 次或 2 次）
    TGRuleTypeHold,        // 长按
    TGRuleTypeEdgeSwipe,   // 从触控板边缘起手的滑动
};

typedef NS_ENUM(NSInteger, TGRuleScope) {
    TGRuleScopeGlobal = 0, // 所有应用
    TGRuleScopeInclude,    // 仅在列出的应用
    TGRuleScopeExclude,    // 除列出的应用之外
};

FOUNDATION_EXPORT CGEventFlags const TGModifierMask;

FOUNDATION_EXPORT NSDictionary<NSString *, NSNumber *> *TGKeyCodeMap(void);
FOUNDATION_EXPORT NSString *TGKeyNameForCode(CGKeyCode code);
FOUNDATION_EXPORT NSString *TGKeyDisplayName(NSString *keyName);
FOUNDATION_EXPORT CGEventFlags TGModifierFlagsFromNames(NSArray<NSString *> *names);
FOUNDATION_EXPORT NSArray<NSString *> *TGModifierNamesFromFlags(CGEventFlags flags);
FOUNDATION_EXPORT NSString *TGModifierSymbols(CGEventFlags flags);

@interface TGRule : NSObject

@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, assign) TGRuleType type;
@property (nonatomic, assign) int fingers;              // 2–5
@property (nonatomic, copy) NSString *direction;        // swipe/edgeSwipe: down/up/left/right
@property (nonatomic, assign) double minDistance;       // swipe/edgeSwipe: 主轴最小位移（归一化）
@property (nonatomic, assign) double maxCross;          // swipe/edgeSwipe: 副轴最大位移
@property (nonatomic, assign) double maxCrossRatio;     // swipe/edgeSwipe: 副轴/主轴比例上限
@property (nonatomic, assign) double maxDuration;       // 手势最大时长（秒）
@property (nonatomic, assign) double maxMovement;       // tap/hold: 允许的最大移动
@property (nonatomic, assign) int taps;                 // tap: 1=轻点, 2=双击
@property (nonatomic, assign) double tapWindow;         // tap=2: 两次轻点的最大间隔（秒）
@property (nonatomic, copy) NSString *corner;           // tap: ""/tl/tr/bl/br
@property (nonatomic, assign) double cornerSize;        // 角落占比（0.05–0.45）
@property (nonatomic, copy) NSString *edge;             // edgeSwipe: left/right/top/bottom
@property (nonatomic, assign) double edgeSize;          // 边缘起手区域占比
@property (nonatomic, assign) double holdDuration;      // hold: 按住时长（秒）

// 组合键：需同时按住的修饰键（可与普通手势区分）
@property (nonatomic, assign) CGEventFlags requiredModifiers;
@property (nonatomic, assign) BOOL modifiersExact;      // YES=不允许额外的修饰键

// 生效范围
@property (nonatomic, assign) TGRuleScope scope;
@property (nonatomic, copy) NSArray<NSString *> *apps;  // Bundle ID / 应用名 / 通配

// 动作
@property (nonatomic, copy) NSString *actionKind;       // key / mouse / shell / app / url
@property (nonatomic, assign) CGKeyCode keyCode;        // key
@property (nonatomic, assign) CGEventFlags keyFlags;    // key
@property (nonatomic, copy, nullable) NSString *keyName; // 仅用于展示/序列化
@property (nonatomic, copy, nullable) NSString *mouseButton; // middle / left / right
@property (nonatomic, copy, nullable) NSString *shellCommand;
@property (nonatomic, copy, nullable) NSString *appBundleID;
@property (nonatomic, copy, nullable) NSString *appName; // 仅用于展示
@property (nonatomic, copy, nullable) NSString *urlString;

+ (nullable instancetype)ruleFromDictionary:(NSDictionary *)dict;
- (NSDictionary *)dictionary;   // 序列化回 JSON
- (TGRule *)copyRule;

- (BOOL)acceptsModifiers:(CGEventFlags)flags;
- (BOOL)appliesToApp:(nullable TGAppContext *)app;
- (int)specificity;             // 越具体越高：应用规则 > 全局，边缘/角落 > 普通

- (NSString *)gestureSummary;   // 例：⌥ + 四指轻点（双击）· 左下角
- (NSString *)appSummary;       // 例：Safari、Chrome / 所有应用 / 除 Finder
- (NSString *)actionSummary;    // 例：⌘T / 鼠标中键 / 打开 Safari

@end

NS_ASSUME_NONNULL_END