#import <Foundation/Foundation.h>
#import "TGGestureRecognizer.h"
#import "TGRule.h"

static int gPass = 0, gFail = 0;

static void check(BOOL cond, NSString *what) {
    if (cond) { gPass++; printf("  PASS  %s\n", what.UTF8String); }
    else      { gFail++; printf("  FAIL  %s\n", what.UTF8String); }
}

// 构造一帧触摸数据
static MTTouch mk(float x, float y, int stage, int ident) {
    MTTouch t = {0};
    t.identifier = ident;
    t.stage = stage;
    t.normalizedVector.position.x = x;
    t.normalizedVector.position.y = y;
    return t;
}

static NSArray<TGRule *> *DefaultRules(void) {
    NSDictionary *swipe = @{
        @"name": @"四指下滑", @"type": @"swipe", @"fingers": @4, @"direction": @"down",
        @"minDistance": @0.07, @"maxCross": @0.30, @"maxDuration": @1.2,
        @"action": @{ @"kind": @"key", @"key": @"w", @"modifiers": @[@"cmd"] }
    };
    NSDictionary *tap = @{
        @"name": @"四指轻点", @"type": @"tap", @"fingers": @4,
        @"maxDuration": @0.35, @"maxMovement": @0.035,
        @"action": @{ @"kind": @"mouse", @"button": @"middle" }
    };
    return @[[TGRule ruleFromDictionary:swipe], [TGRule ruleFromDictionary:tap]];
}

// 以指定手指数从 (x0,y0) 线性移动到 (x1,y1)，再抬指
static NSArray<TGRule *> *RunGesture(NSArray<TGRule *> *rules, int fingers,
                                     double x0, double y0, double x1, double y1,
                                     int moveFrames, double frameDt,
                                     BOOL includeHover, BOOL endWithLift,
                                     NSMutableArray<NSString *> *fired) {
    TGGestureRecognizer *rec = [[TGGestureRecognizer alloc] initWithRules:rules invertY:NO];
    rec.onTrigger = ^(TGRule *r, NSString *detail) { [fired addObject:r.name]; };

    double ts = 100.0;
    MTTouch frame[8];

    // 落指：stage 1 悬停 → 3 接触 → 4 触摸
    if (includeHover) {
        for (int i = 0; i < fingers; i++) frame[i] = mk(x0, y0, 1, i);
        [rec processTouches:frame count:fingers timestamp:ts]; ts += frameDt;
    }
    for (int i = 0; i < fingers; i++) frame[i] = mk(x0, y0, 3, i);
    [rec processTouches:frame count:fingers timestamp:ts]; ts += frameDt;

    // 移动
    for (int f = 0; f <= moveFrames; f++) {
        double k = moveFrames ? (double)f / moveFrames : 1.0;
        for (int i = 0; i < fingers; i++)
            frame[i] = mk((float)(x0 + (x1 - x0) * k), (float)(y0 + (y1 - y0) * k), 4, i);
        [rec processTouches:frame count:fingers timestamp:ts]; ts += frameDt;
    }

    // 抬指
    if (endWithLift) {
        for (int i = 0; i < fingers; i++) frame[i] = mk(x1, y1, 5, i);
        [rec processTouches:frame count:fingers timestamp:ts]; ts += frameDt;
        [rec processTouches:frame count:0 timestamp:ts];
    }
    return rules;
}

int main(void) {
    @autoreleasepool {
        printf("== 手势识别单元测试 ==\n");
        NSArray<TGRule *> *rules = DefaultRules();

        // 1. 真实数据特征：四指下滑，dy≈-0.20，约 280ms
        {
            NSMutableArray *fired = [NSMutableArray array];
            RunGesture(rules, 4, 0.5, 0.80, 0.5, 0.60, 25, 0.011, YES, YES, fired);
            check(fired.count == 1 && [fired[0] containsString:@"四指下滑"],
                  [NSString stringWithFormat:@"四指下滑 dy=-0.20 → 触发一次 (实际: %@)", fired]);
        }
        // 2. 四指小幅移动 dy≈-0.05 → 不应触发
        {
            NSMutableArray *fired = [NSMutableArray array];
            RunGesture(rules, 4, 0.5, 0.70, 0.5, 0.65, 10, 0.011, YES, YES, fired);
            check(fired.count == 0, @"四指微小移动 dy=-0.05 → 不触发");
        }
        // 3. 四指轻点：80ms，位移 0.01 → 中键
        {
            NSMutableArray *fired = [NSMutableArray array];
            RunGesture(rules, 4, 0.4, 0.5, 0.41, 0.505, 5, 0.011, YES, YES, fired);
            check(fired.count == 1 && [fired[0] containsString:@"四指轻点"],
                  [NSString stringWithFormat:@"四指轻点 → 触发一次 (实际: %@)", fired]);
        }
        // 4. 三指轻点 → 不触发（规则已改为四指）
        {
            NSMutableArray *fired = [NSMutableArray array];
            RunGesture(rules, 3, 0.4, 0.5, 0.41, 0.505, 5, 0.011, YES, YES, fired);
            check(fired.count == 0, @"三指轻点 → 不触发");
        }
        // 4b. 四指长按 0.6s → 不应触发轻点
        {
            NSMutableArray *fired = [NSMutableArray array];
            RunGesture(rules, 4, 0.4, 0.5, 0.4, 0.5, 55, 0.011, YES, YES, fired);
            check(fired.count == 0, @"四指长按 0.6s → 不触发");
        }
        // 5. 两指滑动 → 不触发
        {
            NSMutableArray *fired = [NSMutableArray array];
            RunGesture(rules, 2, 0.5, 0.80, 0.5, 0.55, 20, 0.011, YES, YES, fired);
            check(fired.count == 0, @"两指滑动 → 不触发");
        }
        // 6. 四指轻点但位移过大(0.06) → 不应触发中键
        {
            NSMutableArray *fired = [NSMutableArray array];
            RunGesture(rules, 4, 0.5, 0.50, 0.5, 0.56, 5, 0.011, YES, YES, fired);
            check(fired.count == 0, @"四指轻点位移过大 → 不触发中键");
        }
        // 7. 四指下滑但横向偏移过大 → 不触发
        {
            NSMutableArray *fired = [NSMutableArray array];
            RunGesture(rules, 4, 0.20, 0.80, 0.70, 0.60, 20, 0.011, YES, YES, fired);
            check(fired.count == 0, @"四指斜向大幅滑动 → 不触发");
        }
        // 8. 规则动作解析正确
        {
            TGRule *swipe = rules[0];
            check(swipe.keyCode == 13 && (swipe.keyFlags & kCGEventFlagMaskCommand) != 0,
                  @"四指下滑动作解析为 ⌘W (keyCode=13)");
            TGRule *tap = rules[1];
            check([tap.mouseButton isEqualToString:@"middle"], @"四指轻点动作解析为鼠标中键");
        }

        printf("\n结果: %d 通过, %d 失败\n", gPass, gFail);
        return gFail == 0 ? 0 : 1;
    }
}
