// TGGestureRecognizer — 纯手势识别逻辑（不依赖任何系统设备，便于单测）
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "MultitouchSupport.h"
#import "TGRule.h"
#import "TGAppContext.h"

NS_ASSUME_NONNULL_BEGIN

@interface TGGestureRecognizer : NSObject

@property (nonatomic, copy) NSArray<TGRule *> *rules;
@property (nonatomic, assign) BOOL invertY;   // 若上下方向相反（含上下边缘/角落），改为 true
@property (nonatomic, assign) BOOL logDetections;

// 当前前台应用；由主程序在应用切换时更新
@property (atomic, strong, nullable) TGAppContext *appContext;

// 当前按住的修饰键；默认读取系统状态，测试可注入
@property (nonatomic, copy, nullable) CGEventFlags (^modifierProvider)(void);

@property (nonatomic, copy, nullable) void (^onTrigger)(TGRule *rule, NSString *detail);
@property (nonatomic, copy, nullable) void (^onLog)(NSString *line);

// 录制模式：只识别、不触发规则
@property (nonatomic, assign) BOOL recordingMode;
@property (nonatomic, copy, nullable) void (^onRecorded)(int fingers, NSString *type, NSString *direction,
                                                         NSString *edge, double duration, double movement);

- (instancetype)initWithRules:(NSArray<TGRule *> *)rules invertY:(BOOL)invertY;

// 每帧触摸数据（count 为原始数组长度，内部会过滤非接触状态）
- (void)processTouches:(const MTTouch *)touches count:(int)count timestamp:(double)ts;

// 定时心跳：用于在抬指后、没有新触摸帧时结算「待定单击」
- (void)tick:(double)ts;

- (void)reset;

@end

NS_ASSUME_NONNULL_END