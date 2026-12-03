#import <Foundation/Foundation.h>
#import "TGGestureRecognizer.h"
#import "TGRule.h"
#import "TGAppContext.h"
#import "TGConfig.h"

static int gPass = 0, gFail = 0;

static void check(BOOL cond, NSString *what) {
    if (cond) { gPass++; printf("  PASS  %s\n", what.UTF8String); }
    else      { gFail++; printf("  FAIL  %s\n", what.UTF8String); }
}

static NSString *firedText(NSArray<NSString *> *fired) {
    return [fired componentsJoinedByString:@", "];
}

static MTTouch mk(float x, float y, int stage, int ident) {
    MTTouch t = {0};
    t.identifier = ident;
    t.stage = stage;
    t.normalizedVector.position.x = x;
    t.normalizedVector.position.y = y;
    return t;
}

@interface TGRunner : NSObject
@property (nonatomic, strong) TGGestureRecognizer *rec;
@property (nonatomic, strong) NSMutableArray<NSString *> *fired;
@property (nonatomic, strong) NSMutableArray<NSString *> *recorded;
@property (nonatomic, assign) double ts;
@end

@implementation TGRunner

- (instancetype)initWithRules:(NSArray<TGRule *> *)rules
                          app:(TGAppContext *)app
                    modifiers:(CGEventFlags)mods {
    if ((self = [super init])) {
        _fired = [NSMutableArray array];
        _recorded = [NSMutableArray array];
        _ts = 100.0;
        _rec = [[TGGestureRecognizer alloc] initWithRules:rules invertY:NO];
        _rec.appContext = app;
        _rec.modifierProvider = ^{ return mods; };
        __weak typeof(self) weakSelf = self;
        _rec.onTrigger = ^(TGRule *r, NSString *detail) { [weakSelf.fired addObject:r.name]; };
        _rec.onRecorded = ^(int f, NSString *type, NSString *dir, NSString *edge, double dur, double mv) {
            [weakSelf.recorded addObject:[NSString stringWithFormat:@"%@:%d:%@:%@", type, f, dir, edge]];
        };
    }
    return self;
}

- (void)frame:(int)fingers x:(double)x y:(double)y stage:(int)stage dt:(double)dt {
    MTTouch frame[8];
    for (int i = 0; i < fingers; i++) frame[i] = mk((float)x, (float)y, stage, i);
    [self.rec processTouches:frame count:fingers timestamp:self.ts];
    self.ts += dt;
}

- (void)liftFrame:(int)fingers x:(double)x y:(double)y dt:(double)dt {
    [self frame:fingers x:x y:y stage:5 dt:dt];
    MTTouch dummy = {0};
    [self.rec processTouches:&dummy count:0 timestamp:self.ts];
    self.ts += dt;
}

// 一次完整轻点（含落指、几帧静止、抬指）
- (void)tap:(int)fingers x:(double)x y:(double)y {
    [self tap:fingers x:x y:y duration:0.045];
}

- (void)tap:(int)fingers x:(double)x y:(double)y duration:(double)duration {
    double dt = duration / 5.0;
    [self frame:fingers x:x y:y stage:3 dt:dt];
    for (int i = 0; i < 3; i++) [self frame:fingers x:x y:y stage:4 dt:dt];
    [self liftFrame:fingers x:x y:y dt:dt];
}

// 从 (x0,y0) 滑到 (x1,y1)
- (void)swipe:(int)fingers x0:(double)x0 y0:(double)y0 x1:(double)x1 y1:(double)y1
       frames:(int)frames dt:(double)dt {
    [self frame:fingers x:x0 y:y0 stage:3 dt:dt];
    for (int f = 1; f <= frames; f++) {
        double k = (double)f / frames;
        [self frame:fingers x:x0 + (x1 - x0) * k y:y0 + (y1 - y0) * k stage:4 dt:dt];
    }
    [self liftFrame:fingers x:x1 y:y1 dt:dt];
}

// 按住不动
- (void)hold:(int)fingers x:(double)x y:(double)y seconds:(double)seconds {
    double dt = 0.02;
    [self frame:fingers x:x y:y stage:3 dt:dt];
    int n = (int)(seconds / dt);
    for (int i = 0; i < n; i++) [self frame:fingers x:x y:y stage:4 dt:dt];
    [self liftFrame:fingers x:x y:y dt:0.02];
}

- (void)wait:(double)seconds {
    self.ts += seconds;
}

- (void)tickAfter:(double)seconds {
    self.ts += seconds;
    [self.rec tick:self.ts];
}

@end

#pragma mark - 规则构造

static NSDictionary *KeyAction(NSString *key, NSArray *mods) {
    return @{ @"kind": @"key", @"key": key, @"modifiers": mods ?: @[] };
}

static TGRule *Rule(NSDictionary *d) {
    TGRule *r = [TGRule ruleFromDictionary:d];
    if (!r) printf("  !! 规则构造失败: %s\n", [d[@"name"] UTF8String]);
    return r;
}

static TGRule *GlobalTap(NSString *name, NSString *actionKey) {
    return Rule(@{ @"name": name, @"type": @"tap", @"fingers": @4,
                   @"maxDuration": @0.35, @"maxMovement": @0.035,
                   @"action": KeyAction(actionKey, @[@"cmd"]) });
}

static TGRule *AppTap(NSString *name, NSString *app, NSString *actionKey) {
    return Rule(@{ @"name": name, @"type": @"tap", @"fingers": @4,
                   @"maxDuration": @0.35, @"maxMovement": @0.035,
                   @"scope": @"include", @"apps": @[app],
                   @"action": KeyAction(actionKey, @[@"cmd"]) });
}

int main(void) {
    @autoreleasepool {
        printf("== 手势识别单元测试 ==\n");

        TGAppContext *safari = [TGAppContext contextWithBundleID:@"com.apple.Safari" name:@"Safari"];
        TGAppContext *finder = [TGAppContext contextWithBundleID:@"com.apple.finder" name:@"Finder"];
        TGAppContext *chrome = [TGAppContext contextWithBundleID:@"com.google.Chrome" name:@"Google Chrome"];

        TGRule *swipeDown = Rule(@{
            @"name": @"四指下滑", @"type": @"swipe", @"fingers": @4, @"direction": @"down",
            @"minDistance": @0.07, @"maxCross": @0.30, @"maxDuration": @1.2,
            @"action": KeyAction(@"w", @[@"cmd"]) });
        TGRule *tapGlobal = GlobalTap(@"四指轻点", @"t");
        TGRule *tapSafari = AppTap(@"Safari四指轻点", @"com.apple.Safari", @"t");

        // 1. 原有基线：四指下滑
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[swipeDown, tapGlobal] app:finder modifiers:0];
            [r swipe:4 x0:0.5 y0:0.80 x1:0.5 y1:0.60 frames:25 dt:0.011];
            check(r.fired.count == 1 && [r.fired[0] containsString:@"四指下滑"],
                  [NSString stringWithFormat:@"四指下滑 dy=-0.20 → 触发一次（实际: %@）", firedText(r.fired)]);
        }
        // 2. 微小移动不触发
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[swipeDown, tapGlobal] app:finder modifiers:0];
            [r swipe:4 x0:0.5 y0:0.70 x1:0.5 y1:0.65 frames:10 dt:0.011];
            check(r.fired.count == 0, @"四指微小移动 dy=-0.05 → 不触发");
        }
        // 3. 四指轻点
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[swipeDown, tapGlobal] app:finder modifiers:0];
            [r tap:4 x:0.4 y:0.5];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"四指轻点"],
                  [NSString stringWithFormat:@"四指轻点 → 触发一次（实际: %@）", firedText(r.fired)]);
        }
        // 4. 三指轻点不触发四指规则
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[swipeDown, tapGlobal] app:finder modifiers:0];
            [r tap:3 x:0.4 y:0.5];
            check(r.fired.count == 0, @"三指轻点 → 不触发");
        }
        // 5. 长按不误判为轻点
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[tapGlobal] app:finder modifiers:0];
            [r hold:4 x:0.4 y:0.5 seconds:0.6];
            check(r.fired.count == 0, @"四指长按 0.6s → 不触发轻点");
        }
        // 6. 轻点位移过大不触发
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[tapGlobal] app:finder modifiers:0];
            [r swipe:4 x0:0.5 y0:0.50 x1:0.5 y1:0.56 frames:5 dt:0.011];
            check(r.fired.count == 0, @"四指轻点位移过大 → 不触发");
        }
        // 7. 斜向大幅滑动不触发
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[swipeDown, tapGlobal] app:finder modifiers:0];
            [r swipe:4 x0:0.20 y0:0.80 x1:0.70 y1:0.60 frames:20 dt:0.011];
            check(r.fired.count == 0, @"四指斜向大幅滑动 → 不触发");
        }
        // 8. 动作解析
        {
            check(swipeDown.keyCode == 13 &&
                  (swipeDown.keyFlags & kCGEventFlagMaskCommand) != 0,
                  @"四指下滑解析为 ⌘W (keyCode=13)");
        }

        // 9. 应用规则覆盖全局规则
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[tapGlobal, tapSafari] app:safari modifiers:0];
            [r tap:4 x:0.5 y:0.5];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"Safari四指轻点"],
                  [NSString stringWithFormat:@"Safari 内四指轻点 → 应用规则覆盖全局（实际: %@）", firedText(r.fired)]);
        }
        // 10. 其他应用仍走全局
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[tapGlobal, tapSafari] app:finder modifiers:0];
            [r tap:4 x:0.5 y:0.5];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"四指轻点"],
                  [NSString stringWithFormat:@"Finder 内四指轻点 → 全局规则（实际: %@）", firedText(r.fired)]);
        }
        // 11. 应用规则被禁用时回退全局
        {
            tapSafari.enabled = NO;
            TGRunner *r = [[TGRunner alloc] initWithRules:@[tapGlobal, tapSafari] app:safari modifiers:0];
            [r tap:4 x:0.5 y:0.5];
            tapSafari.enabled = YES;
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"四指轻点"],
                  @"Safari 规则禁用 → 回退全局规则");
        }
        // 12. 通配符匹配
        {
            TGRule *wild = Rule(@{ @"name": @"苹果系应用", @"type": @"tap", @"fingers": @4,
                                   @"scope": @"include", @"apps": @[@"com.apple.*"],
                                   @"action": KeyAction(@"t", @[@"cmd"]) });
            BOOL a = [wild appliesToApp:safari];
            BOOL b = [wild appliesToApp:chrome];
            BOOL c = [wild appliesToApp:finder];
            check(a && !b && c, @"com.apple.* 通配 → Safari/Finder 命中，Chrome 不命中");
        }
        // 13. 排除模式
        {
            TGRule *except = Rule(@{ @"name": @"除 Safari", @"type": @"tap", @"fingers": @4,
                                     @"scope": @"exclude", @"apps": @[@"com.apple.Safari"],
                                     @"action": KeyAction(@"t", @[@"cmd"]) });
            check(![except appliesToApp:safari] && [except appliesToApp:finder],
                  @"排除 Safari → Safari 不生效，Finder 生效");
        }
        // 14. 按应用名匹配（不写 Bundle ID）
        {
            TGRule *byName = Rule(@{ @"name": @"按名称", @"type": @"tap", @"fingers": @4,
                                     @"scope": @"include", @"apps": @[@"Google Chrome"],
                                     @"action": KeyAction(@"t", @[@"cmd"]) });
            check([byName appliesToApp:chrome], @"应用名匹配 Google Chrome");
        }
        // 15. 组合键：无修饰键走普通规则
        {
            TGRule *plain = GlobalTap(@"普通轻点", @"t");
            NSMutableDictionary *d = [@{ @"name": @"⌥轻点", @"type": @"tap", @"fingers": @4,
                                          @"modifiers": @[@"alt"],
                                          @"action": KeyAction(@"w", @[@"cmd"]) } mutableCopy];
            TGRule *withAlt = Rule(d);
            TGRunner *r = [[TGRunner alloc] initWithRules:@[plain, withAlt] app:safari modifiers:0];
            [r tap:4 x:0.5 y:0.5];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"普通轻点"],
                  @"未按 ⌥ → 普通规则");
        }
        // 16. 组合键：按住 ⌥ 走组合规则
        {
            TGRule *plain = GlobalTap(@"普通轻点", @"t");
            TGRule *withAlt = Rule(@{ @"name": @"⌥轻点", @"type": @"tap", @"fingers": @4,
                                      @"modifiers": @[@"alt"],
                                      @"action": KeyAction(@"w", @[@"cmd"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[plain, withAlt] app:safari
                                               modifiers:kCGEventFlagMaskAlternate];
            [r tap:4 x:0.5 y:0.5];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"⌥轻点"],
                  [NSString stringWithFormat:@"按住 ⌥ → 组合规则优先（实际: %@）", firedText(r.fired)]);
        }
        // 17. modifiersExact：普通规则不再接受额外修饰键
        {
            TGRule *exact = Rule(@{ @"name": @"严格普通", @"type": @"tap", @"fingers": @4,
                                    @"modifiersExact": @YES,
                                    @"action": KeyAction(@"t", @[@"cmd"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[exact] app:safari
                                               modifiers:kCGEventFlagMaskAlternate];
            [r tap:4 x:0.5 y:0.5];
            check(r.fired.count == 0, @"modifiersExact + 按住 ⌥ → 不触发");
        }

        // 18. 双击：两次轻点在窗口内 → 只触发双击
        {
            TGRule *single = GlobalTap(@"单击", @"t");
            TGRule *dbl = Rule(@{ @"name": @"双击", @"type": @"tap", @"fingers": @4, @"taps": @2,
                                  @"maxDuration": @0.35, @"maxMovement": @0.035, @"tapWindow": @0.30,
                                  @"action": KeyAction(@"n", @[@"cmd"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[single, dbl] app:safari modifiers:0];
            [r tap:4 x:0.5 y:0.5];
            [r wait:0.10];
            [r tap:4 x:0.5 y:0.5];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"双击"],
                  [NSString stringWithFormat:@"四指双击 → 触发双击一次（实际: %@）", firedText(r.fired)]);
        }
        // 19. 单击：等待双击窗口后结算
        {
            TGRule *single = GlobalTap(@"单击", @"t");
            TGRule *dbl = Rule(@{ @"name": @"双击", @"type": @"tap", @"fingers": @4, @"taps": @2,
                                  @"maxDuration": @0.35, @"maxMovement": @0.035, @"tapWindow": @0.30,
                                  @"action": KeyAction(@"n", @[@"cmd"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[single, dbl] app:safari modifiers:0];
            [r tap:4 x:0.5 y:0.5];
            check(r.fired.count == 0, @"单击后先不触发（等待双击窗口）");
            [r tickAfter:0.4];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"单击"],
                  [NSString stringWithFormat:@"双击窗口结束 → 结算单击（实际: %@）", firedText(r.fired)]);
        }
        // 20. 只有双击规则时，单击不产生动作
        {
            TGRule *dbl = Rule(@{ @"name": @"双击", @"type": @"tap", @"fingers": @4, @"taps": @2,
                                  @"maxDuration": @0.35, @"maxMovement": @0.035, @"tapWindow": @0.30,
                                  @"action": KeyAction(@"n", @[@"cmd"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[dbl] app:safari modifiers:0];
            [r tap:4 x:0.5 y:0.5];
            [r tickAfter:0.4];
            check(r.fired.count == 0, @"只有双击规则 → 单击无动作");
        }
        // 21. 两次轻点间隔过长 → 触发两次单击
        {
            TGRule *single = GlobalTap(@"单击", @"t");
            TGRule *dbl = Rule(@{ @"name": @"双击", @"type": @"tap", @"fingers": @4, @"taps": @2,
                                  @"maxDuration": @0.35, @"maxMovement": @0.035, @"tapWindow": @0.25,
                                  @"action": KeyAction(@"n", @[@"cmd"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[single, dbl] app:safari modifiers:0];
            [r tap:4 x:0.5 y:0.5];
            [r wait:0.45];
            [r tap:4 x:0.5 y:0.5];
            [r tickAfter:0.4];
            check(r.fired.count == 2 && [r.fired[0] isEqualToString:@"单击"] && [r.fired[1] isEqualToString:@"单击"],
                  [NSString stringWithFormat:@"慢速两次轻点 → 两次单击（实际: %@）", firedText(r.fired)]);
        }
        // 22. 应用切换时取消待定单击
        {
            TGRule *single = GlobalTap(@"单击", @"t");
            TGRule *dbl = Rule(@{ @"name": @"双击", @"type": @"tap", @"fingers": @4, @"taps": @2,
                                  @"maxDuration": @0.35, @"maxMovement": @0.035, @"tapWindow": @0.30,
                                  @"action": KeyAction(@"n", @[@"cmd"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[single, dbl] app:safari modifiers:0];
            [r tap:4 x:0.5 y:0.5];
            r.rec.appContext = finder;
            [r tickAfter:0.4];
            check(r.fired.count == 0, @"单击后切换应用 → 取消延迟动作");
        }

        // 22b. 双击不能跨应用拼成
        {
            TGRule *dbl = Rule(@{ @"name": @"双击", @"type": @"tap", @"fingers": @4, @"taps": @2,
                                  @"maxDuration": @0.35, @"maxMovement": @0.035, @"tapWindow": @0.30,
                                  @"action": KeyAction(@"n", @[@"cmd"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[dbl] app:safari modifiers:0];
            [r tap:4 x:0.5 y:0.5];
            [r wait:0.05];
            r.rec.appContext = finder;
            [r tap:4 x:0.5 y:0.5];
            [r tickAfter:0.4];
            check(r.fired.count == 0, @"第一次轻点在 Safari、第二次在 Finder → 不拼成双击");
        }

        // 23. 长按规则
        {
            TGRule *hold = Rule(@{ @"name": @"四指长按", @"type": @"hold", @"fingers": @4,
                                   @"holdDuration": @0.55, @"maxMovement": @0.04,
                                   @"action": KeyAction(@"up", @[@"ctrl"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[hold] app:safari modifiers:0];
            [r hold:4 x:0.4 y:0.5 seconds:0.8];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"四指长按"],
                  [NSString stringWithFormat:@"四指长按 0.8s → 触发一次（实际: %@）", firedText(r.fired)]);
        }
        // 24. 长按时移动过大不触发
        {
            TGRule *hold = Rule(@{ @"name": @"四指长按", @"type": @"hold", @"fingers": @4,
                                   @"holdDuration": @0.55, @"maxMovement": @0.04,
                                   @"action": KeyAction(@"up", @[@"ctrl"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[hold] app:safari modifiers:0];
            double dt = 0.02;
            [r frame:4 x:0.4 y:0.5 stage:3 dt:dt];
            for (int i = 0; i < 40; i++) {
                [r frame:4 x:0.4 + i * 0.004 y:0.5 stage:4 dt:dt];
            }
            MTTouch dummy = mk(0.56f, 0.5f, 5, 0);
            [r.rec processTouches:&dummy count:0 timestamp:r.ts];
            check(r.fired.count == 0, @"长按过程中移动 → 不触发");
        }

        // 25. 边缘滑动：左边起手向右
        {
            TGRule *edgeRule = Rule(@{ @"name": @"左边缘右滑", @"type": @"edgeSwipe", @"fingers": @4,
                                       @"edge": @"left", @"edgeSize": @0.10, @"direction": @"right",
                                       @"minDistance": @0.07, @"maxCross": @0.30, @"maxDuration": @1.2,
                                       @"action": KeyAction(@"[", @[@"cmd"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[edgeRule] app:safari modifiers:0];
            [r swipe:4 x0:0.02 y0:0.5 x1:0.30 y1:0.5 frames:15 dt:0.011];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"左边缘右滑"],
                  [NSString stringWithFormat:@"左边缘起手右滑 → 触发（实际: %@）", firedText(r.fired)]);
        }
        // 26. 同样方向但从中间起手 → 不触发边缘规则
        {
            TGRule *edgeRule = Rule(@{ @"name": @"左边缘右滑", @"type": @"edgeSwipe", @"fingers": @4,
                                       @"edge": @"left", @"edgeSize": @0.10, @"direction": @"right",
                                       @"minDistance": @0.07, @"maxCross": @0.30, @"maxDuration": @1.2,
                                       @"action": KeyAction(@"[", @[@"cmd"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[edgeRule] app:safari modifiers:0];
            [r swipe:4 x0:0.50 y0:0.5 x1:0.80 y1:0.5 frames:15 dt:0.011];
            check(r.fired.count == 0, @"中间起手右滑 → 不命中边缘规则");
        }
        // 27. 边缘规则优先于普通滑动
        {
            TGRule *generic = Rule(@{ @"name": @"普通右滑", @"type": @"swipe", @"fingers": @4,
                                      @"direction": @"right", @"minDistance": @0.07,
                                      @"maxCross": @0.30, @"maxDuration": @1.2,
                                      @"action": KeyAction(@"]", @[@"cmd"]) });
            TGRule *edgeRule = Rule(@{ @"name": @"左边缘右滑", @"type": @"edgeSwipe", @"fingers": @4,
                                       @"edge": @"left", @"edgeSize": @0.10, @"direction": @"right",
                                       @"minDistance": @0.07, @"maxCross": @0.30, @"maxDuration": @1.2,
                                       @"action": KeyAction(@"[", @[@"cmd"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[generic, edgeRule] app:safari modifiers:0];
            [r swipe:4 x0:0.02 y0:0.5 x1:0.30 y1:0.5 frames:15 dt:0.011];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"左边缘右滑"],
                  @"边缘起手时边缘规则优先于普通右滑");
        }
        // 28. 下边缘上滑
        {
            TGRule *edgeRule = Rule(@{ @"name": @"下边缘上滑", @"type": @"edgeSwipe", @"fingers": @3,
                                       @"edge": @"bottom", @"edgeSize": @0.10, @"direction": @"up",
                                       @"minDistance": @0.07, @"maxCross": @0.30, @"maxDuration": @1.2,
                                       @"action": KeyAction(@"up", @[@"ctrl"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[edgeRule] app:safari modifiers:0];
            [r swipe:3 x0:0.5 y0:0.02 x1:0.5 y1:0.30 frames:15 dt:0.011];
            check(r.fired.count == 1, @"下边缘起手上滑 → 触发");
        }

        // 29. 角落轻点
        {
            TGRule *corner = Rule(@{ @"name": @"左下角轻点", @"type": @"tap", @"fingers": @4,
                                     @"corner": @"bl", @"cornerSize": @0.16,
                                     @"maxDuration": @0.35, @"maxMovement": @0.035,
                                     @"action": KeyAction(@"f11", @[]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[corner] app:safari modifiers:0];
            [r tap:4 x:0.10 y:0.10];
            check(r.fired.count == 1, [NSString stringWithFormat:@"左下角轻点 → 触发（实际: %@）", firedText(r.fired)]);
            TGRunner *r2 = [[TGRunner alloc] initWithRules:@[corner] app:safari modifiers:0];
            [r2 tap:4 x:0.5 y:0.5];
            check(r2.fired.count == 0, @"中间轻点 → 不命中角落规则");
        }
        // 30. 角落规则优先于全局轻点
        {
            TGRule *global = GlobalTap(@"全局轻点", @"t");
            TGRule *corner = Rule(@{ @"name": @"左下角轻点", @"type": @"tap", @"fingers": @4,
                                     @"corner": @"bl", @"cornerSize": @0.16,
                                     @"maxDuration": @0.35, @"maxMovement": @0.035,
                                     @"action": KeyAction(@"f11", @[]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[global, corner] app:safari modifiers:0];
            [r tap:4 x:0.10 y:0.10];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"左下角轻点"],
                  @"角落轻点时角落规则覆盖全局轻点");
        }

        // 31. 录制：轻点 / 滑动 / 边缘 / 长按
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[] app:safari modifiers:0];
            r.rec.recordingMode = YES;
            [r tap:4 x:0.4 y:0.5];
            check(r.recorded.count == 1 && [r.recorded[0] hasPrefix:@"tap:4"],
                  [NSString stringWithFormat:@"录制轻点（实际: %@）", firedText(r.recorded)]);
        }
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[] app:safari modifiers:0];
            r.rec.recordingMode = YES;
            [r swipe:4 x0:0.5 y0:0.8 x1:0.5 y1:0.6 frames:20 dt:0.011];
            check(r.recorded.count == 1 && [r.recorded[0] containsString:@"swipe:4:down"],
                  [NSString stringWithFormat:@"录制下滑（实际: %@）", firedText(r.recorded)]);
        }
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[] app:safari modifiers:0];
            r.rec.recordingMode = YES;
            [r swipe:4 x0:0.02 y0:0.5 x1:0.3 y1:0.5 frames:20 dt:0.011];
            check(r.recorded.count == 1 && [r.recorded[0] containsString:@"edgeSwipe:4:right:left"],
                  [NSString stringWithFormat:@"录制边缘滑动（实际: %@）", firedText(r.recorded)]);
        }
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[] app:safari modifiers:0];
            r.rec.recordingMode = YES;
            [r hold:4 x:0.4 y:0.5 seconds:0.7];
            check(r.recorded.count == 1 && [r.recorded[0] hasPrefix:@"hold:4"],
                  [NSString stringWithFormat:@"录制长按（实际: %@）", firedText(r.recorded)]);
        }

        // 32. 序列化往返
        {
            NSDictionary *src = @{
                @"name": @"序列化测试", @"enabled": @NO, @"type": @"tap", @"fingers": @3, @"taps": @2,
                @"tapWindow": @0.25, @"corner": @"br", @"cornerSize": @0.2,
                @"scope": @"include", @"apps": @[@"com.apple.Safari", @"com.google.*"],
                @"modifiers": @[@"alt", @"shift"], @"modifiersExact": @YES,
                @"action": @{ @"kind": @"app", @"bundleID": @"com.apple.finder", @"appName": @"Finder" }
            };
            TGRule *r = Rule(src);
            NSDictionary *out = [r dictionary];
            TGRule *r2 = Rule(out);
            check(r2 && r2.taps == 2 && r2.fingers == 3 &&
                  [r2.corner isEqualToString:@"br"] && r2.scope == TGRuleScopeInclude &&
                  r2.apps.count == 2 && r2.modifiersExact &&
                  (r2.requiredModifiers & kCGEventFlagMaskAlternate) &&
                  [r2.actionKind isEqualToString:@"app"] &&
                  [r2.appBundleID isEqualToString:@"com.apple.finder"] &&
                  !r2.enabled,
                  @"规则（应用/双击/角落/组合键/打开应用）序列化往返一致");
        }
        // 33. 旧配置向后兼容
        {
            TGRule *old = Rule(@{ @"name": @"旧规则", @"type": @"tap", @"fingers": @4,
                                  @"maxDuration": @0.35,
                                  @"action": @{ @"kind": @"mouse", @"button": @"middle" } });
            check(old && old.scope == TGRuleScopeGlobal && old.taps == 1 &&
                  old.requiredModifiers == 0 && old.apps.count == 0,
                  @"旧配置（无应用/组合键/次数字段）默认全局、单击、无修饰键");
        }
        // 34. 应用范围为空时回退全局
        {
            TGRule *empty = Rule(@{ @"name": @"空应用列表", @"type": @"tap", @"fingers": @4,
                                    @"scope": @"include", @"apps": @[],
                                    @"action": KeyAction(@"t", @[@"cmd"]) });
            check(empty && empty.scope == TGRuleScopeGlobal, @"include 但应用列表为空 → 回退全局");
        }
        // 35. 打开应用/网址动作解析
        {
            TGRule *appRule = Rule(@{ @"name": @"打开Safari", @"type": @"tap", @"fingers": @4,
                                      @"action": @{ @"kind": @"app", @"bundleID": @"com.apple.Safari" } });
            TGRule *urlRule = Rule(@{ @"name": @"打开网址", @"type": @"tap", @"fingers": @4,
                                      @"action": @{ @"kind": @"url", @"url": @"https://example.com" } });
            check([appRule.actionKind isEqualToString:@"app"] &&
                  [appRule.actionSummary containsString:@"Safari"] &&
                  [urlRule.actionKind isEqualToString:@"url"],
                  @"打开应用 / 打开网址动作解析");
        }

        // 36. 轻点去抖：一次物理轻点被拆成两段（手指瞬断）→ 只触发一次
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[tapGlobal] app:finder modifiers:0];
            [r tap:4 x:0.4 y:0.5];
            [r wait:0.03];
            [r tap:4 x:0.4 y:0.5];
            check(r.fired.count == 1,
                  [NSString stringWithFormat:@"轻点后 30ms 内又出现一段触摸 → 只触发一次（实际: %@）", firedText(r.fired)]);
        }
        // 37. 轻点去抖不误伤正常连点
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[tapGlobal] app:finder modifiers:0];
            [r tap:4 x:0.4 y:0.5];
            [r wait:0.60];
            [r tap:4 x:0.4 y:0.5];
            check(r.fired.count == 2,
                  [NSString stringWithFormat:@"两次轻点间隔 600ms → 正常触发两次（实际: %@）", firedText(r.fired)]);
        }
        // 38. 单帧接触按杂讯忽略
        {
            TGRunner *r = [[TGRunner alloc] initWithRules:@[tapGlobal] app:finder modifiers:0];
            [r frame:4 x:0.4 y:0.5 stage:4 dt:0.008];
            MTTouch dummy = {0};
            [r.rec processTouches:&dummy count:0 timestamp:r.ts];
            check(r.fired.count == 0, @"仅一帧接触 → 视为杂讯，不触发轻点");
        }

        // 39. 指定应用规则优先于全局（即使全局的 specificity 得分更高）
        {
            TGRule *global = Rule(@{ @"name": @"全局组合键轻点", @"type": @"tap", @"fingers": @4,
                                     @"modifiers": @[@"cmd", @"alt", @"shift", @"ctrl"],
                                     @"modifiersExact": @YES,
                                     @"maxDuration": @0.35, @"maxMovement": @0.035,
                                     @"action": KeyAction(@"t", @[@"cmd"]) });
            TGRule *appTap = AppTap(@"Safari专属轻点", @"com.apple.Safari", @"t");
            TGRunner *r = [[TGRunner alloc] initWithRules:@[global, appTap] app:safari modifiers:0];
            [r tap:4 x:0.5 y:0.5];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"Safari专属轻点"],
                  [NSString stringWithFormat:@"Safari 内只触发指定应用规则，全局规则不参与（实际: %@）", firedText(r.fired)]);
        }
        // 40. 指定应用滑动规则优先于全局滑动
        {
            TGRule *globalSwipe = Rule(@{ @"name": @"全局下滑", @"type": @"swipe", @"fingers": @4, @"direction": @"down",
                                           @"minDistance": @0.07, @"maxCross": @0.30, @"maxDuration": @1.2,
                                           @"action": KeyAction(@"w", @[@"cmd"]) });
            TGRule *appSwipe = Rule(@{ @"name": @"Safari专属下滑", @"type": @"swipe", @"fingers": @4, @"direction": @"down",
                                       @"minDistance": @0.07, @"maxCross": @0.30, @"maxDuration": @1.2,
                                       @"scope": @"include", @"apps": @[@"com.apple.Safari"],
                                       @"action": KeyAction(@"t", @[@"cmd"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[globalSwipe, appSwipe] app:safari modifiers:0];
            [r swipe:4 x0:0.5 y0:0.80 x1:0.5 y1:0.60 frames:25 dt:0.011];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"Safari专属下滑"],
                  [NSString stringWithFormat:@"Safari 内四指下滑只触发指定应用规则（实际: %@）", firedText(r.fired)]);
        }
        // 41. 其他应用不受 Safari 规则影响，仍走全局
        {
            TGRule *appTap = AppTap(@"Safari专属轻点", @"com.apple.Safari", @"t");
            TGRule *global = GlobalTap(@"全局轻点", @"t");
            TGRunner *r = [[TGRunner alloc] initWithRules:@[appTap, global] app:chrome modifiers:0];
            [r tap:4 x:0.5 y:0.5];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"全局轻点"],
                  [NSString stringWithFormat:@"Chrome 内无指定应用规则 → 走全局（实际: %@）", firedText(r.fired)]);
        }
        // 42. 排除规则层：Safari 规则不在 Chrome 生效时，排除规则的层级处理
        {
            TGRule *exclude = Rule(@{ @"name": @"除Safari外轻点", @"type": @"tap", @"fingers": @4,
                                      @"maxDuration": @0.35, @"maxMovement": @0.035,
                                      @"scope": @"exclude", @"apps": @[@"com.apple.Safari"],
                                      @"action": KeyAction(@"t", @[@"cmd"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[exclude] app:chrome modifiers:0];
            [r tap:4 x:0.5 y:0.5];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"除Safari外轻点"],
                  @"Chrome 不在排除名单 → 排除规则生效");
            TGRunner *r2 = [[TGRunner alloc] initWithRules:@[exclude] app:safari modifiers:0];
            [r2 tap:4 x:0.5 y:0.5];
            check(r2.fired.count == 0, @"Safari 在排除名单 → 不触发");
        }
        // 43. 指定应用规则存在时，排除规则也不参与（层级 include > exclude）
        {
            TGRule *include = AppTap(@"Chrome专属轻点", @"com.google.Chrome", @"t");
            TGRule *exclude = Rule(@{ @"name": @"除Safari外轻点", @"type": @"tap", @"fingers": @4,
                                      @"maxDuration": @0.35, @"maxMovement": @0.035,
                                      @"scope": @"exclude", @"apps": @[@"com.apple.Safari"],
                                      @"action": KeyAction(@"w", @[@"cmd"]) });
            TGRunner *r = [[TGRunner alloc] initWithRules:@[include, exclude] app:chrome modifiers:0];
            [r tap:4 x:0.5 y:0.5];
            check(r.fired.count == 1 && [r.fired[0] isEqualToString:@"Chrome专属轻点"],
                  [NSString stringWithFormat:@"Chrome 有指定应用规则 → 排除规则不参与（实际: %@）", firedText(r.fired)]);
        }
        // 44. 配置导出/导入往返：写入临时路径再读回一致
        {
            TGConfig *cfg = [[TGConfig alloc] init];
            cfg.invertY = YES;
            cfg.logDetections = NO;
            cfg.rules = @[tapGlobal, swipeDown];
            NSString *tmp = @"/tmp/tg_config_roundtrip.json";
            [[NSFileManager defaultManager] removeItemAtPath:tmp error:NULL];
            BOOL wrote = [cfg writeToPath:tmp];
            TGConfig *back = [[TGConfig alloc] init];
            BOOL readBack = wrote && [back loadRulesFromPath:tmp];
            check(readBack && back.rules.count == 2 &&
                  back.rules[1].type == TGRuleTypeSwipe && back.invertY && !back.logDetections,
                  @"配置写入任意路径再读回：规则与开关一致（导出/导入的基础）");
        }
        // 45. 旧配置默认值兼容：新读入无 taps/scope 字段的配置仍可用
        {
            TGConfig *cfg = [[TGConfig alloc] init];
            NSString *tmp = @"/tmp/tg_config_legacy.json";
            NSString *json = @"{\"invertY\":false,\"gestures\":[{\"name\":\"旧规则\",\"type\":\"tap\",\"fingers\":4,\"maxDuration\":0.35,\"action\":{\"kind\":\"mouse\",\"button\":\"middle\"}}]}";
            [json writeToFile:tmp atomically:YES encoding:NSUTF8StringEncoding error:NULL];
            BOOL ok = [cfg loadRulesFromPath:tmp];
            check(ok && cfg.rules.count == 1 && cfg.rules[0].scope == TGRuleScopeGlobal && cfg.rules[0].taps == 1,
                  @"旧格式配置读入：默认全局、单击");
        }

        printf("\n结果: %d 通过, %d 失败\n", gPass, gFail);
        return gFail == 0 ? 0 : 1;
    }
}