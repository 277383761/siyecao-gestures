// TGGestureRecognizer — 纯手势识别逻辑（不依赖任何系统设备，便于单测）
#import <Foundation/Foundation.h>
#import "MultitouchSupport.h"
#import "TGRule.h"

@interface TGGestureRecognizer : NSObject

@property (nonatomic, copy) NSArray<TGRule *> *rules;
@property (nonatomic, assign) BOOL invertY;   // 如果上下方向反了，把配置里的 invertY 改成 true
@property (nonatomic, assign) BOOL logDetections;
@property (nonatomic, copy) void (^onTrigger)(TGRule *rule, NSString *detail);
@property (nonatomic, copy) void (^onLog)(NSString *line);

// 录制模式：只识别、不触发规则
@property (nonatomic, assign) BOOL recordingMode;
@property (nonatomic, copy) void (^onRecorded)(int fingers, NSString *type, NSString *direction,
                                               double duration, double movement);

- (instancetype)initWithRules:(NSArray<TGRule *> *)rules invertY:(BOOL)invertY;

// 每帧触摸数据（count 为原始数组长度，内部会过滤非接触状态）
- (void)processTouches:(const MTTouch *)touches count:(int)count timestamp:(double)ts;

- (void)reset;

@end
