#import "TGPresets.h"

static NSDictionary *TGKeyAction(NSString *key, NSArray<NSString *> *mods) {
    return @{ @"kind": @"key", @"key": key, @"modifiers": mods ?: @[] };
}

static NSDictionary *TGMouseAction(NSString *button) {
    return @{ @"kind": @"mouse", @"button": button };
}

static NSDictionary *TGAppAction(NSString *bundleID, NSString *name) {
    return @{ @"kind": @"app", @"bundleID": bundleID, @"appName": name };
}

static NSDictionary *TGRuleBase(NSString *name, NSString *type, int fingers,
                                NSDictionary *action) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"name"] = name;
    d[@"enabled"] = @YES;
    d[@"type"] = type;
    d[@"fingers"] = @(fingers);
    d[@"action"] = action;
    return d;
}

static NSDictionary *TGSwipeRule(NSString *name, int fingers, NSString *direction,
                                 NSString *edge, NSDictionary *action) {
    NSMutableDictionary *d = [TGRuleBase(name, edge.length ? @"edgeSwipe" : @"swipe", fingers, action) mutableCopy];
    d[@"direction"] = direction;
    d[@"minDistance"] = @0.07;
    d[@"maxCross"] = @0.30;
    d[@"maxCrossRatio"] = @0.75;
    d[@"maxDuration"] = @1.2;
    if (edge.length) {
        d[@"edge"] = edge;
        d[@"edgeSize"] = @0.10;
    }
    return d;
}

static NSDictionary *TGTapRule(NSString *name, int fingers, int taps,
                               NSString *corner, NSDictionary *action) {
    NSMutableDictionary *d = [TGRuleBase(name, @"tap", fingers, action) mutableCopy];
    d[@"taps"] = @(taps);
    d[@"maxDuration"] = @0.35;
    d[@"maxMovement"] = @0.035;
    d[@"tapWindow"] = @0.30;
    if (corner.length) {
        d[@"corner"] = corner;
        d[@"cornerSize"] = @0.16;
    }
    return d;
}

static NSDictionary *TGHoldRule(NSString *name, int fingers, double duration,
                                NSDictionary *action) {
    NSMutableDictionary *d = [TGRuleBase(name, @"hold", fingers, action) mutableCopy];
    d[@"holdDuration"] = @(duration);
    d[@"maxMovement"] = @0.04;
    return d;
}

static NSDictionary *TGInclude(NSMutableDictionary *rule, NSArray<NSString *> *apps) {
    rule[@"scope"] = @"include";
    rule[@"apps"] = apps;
    return rule;
}

NSArray<NSDictionary *> *TGActionPresets(void) {
    static NSArray *presets;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        presets = @[
            @{ @"title": @"关闭窗口  ⌘W", @"action": TGKeyAction(@"w", @[@"cmd"]) },
            @{ @"title": @"退出应用  ⌘Q", @"action": TGKeyAction(@"q", @[@"cmd"]) },
            @{ @"title": @"新建标签页  ⌘T", @"action": TGKeyAction(@"t", @[@"cmd"]) },
            @{ @"title": @"复制  ⌘C", @"action": TGKeyAction(@"c", @[@"cmd"]) },
            @{ @"title": @"粘贴  ⌘V", @"action": TGKeyAction(@"v", @[@"cmd"]) },
            @{ @"title": @"撤销  ⌘Z", @"action": TGKeyAction(@"z", @[@"cmd"]) },
            @{ @"title": @"全选  ⌘A", @"action": TGKeyAction(@"a", @[@"cmd"]) },
            @{ @"title": @"查找  ⌘F", @"action": TGKeyAction(@"f", @[@"cmd"]) },
            @{ @"title": @"保存  ⌘S", @"action": TGKeyAction(@"s", @[@"cmd"]) },
            @{ @"title": @"后退  ⌘[", @"action": TGKeyAction(@"[", @[@"cmd"]) },
            @{ @"title": @"前进  ⌘]", @"action": TGKeyAction(@"]", @[@"cmd"]) },
            @{ @"title": @"刷新  ⌘R", @"action": TGKeyAction(@"r", @[@"cmd"]) },
            @{ @"title": @"全屏  ⌃⌘F", @"action": TGKeyAction(@"f", @[@"ctrl", @"cmd"]) },
            @{ @"title": @"任务控制  ⌃↑", @"action": TGKeyAction(@"up", @[@"ctrl"]) },
            @{ @"title": @"应用窗口  ⌃↓", @"action": TGKeyAction(@"down", @[@"ctrl"]) },
            @{ @"title": @"显示桌面  F11", @"action": TGKeyAction(@"f11", @[]) },
            @{ @"title": @"鼠标中键", @"action": TGMouseAction(@"middle") },
            @{ @"title": @"鼠标右键", @"action": TGMouseAction(@"right") },
            @{ @"title": @"打开访达", @"action": TGAppAction(@"com.apple.finder", @"访达") },
            @{ @"title": @"打开终端", @"action": TGAppAction(@"com.apple.Terminal", @"终端") },
        ];
    });
    return presets;
}

NSArray<NSDictionary *> *TGGesturePresets(void) {
    static NSArray *presets;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray *browsers = @[@"com.apple.Safari", @"com.google.Chrome", @"com.microsoft.edgemac",
                              @"org.mozilla.firefox", @"company.thebrowser.Browser"];
        NSArray *editors = @[@"com.microsoft.VSCode", @"com.todesktop.230313mzl4w4u92",
                             @"com.apple.dt.Xcode"];
        NSArray *terminals = @[@"com.apple.Terminal", @"com.googlecode.iterm2"];

        NSMutableArray *list = [NSMutableArray array];

        [list addObject:@{
            @"title": @"浏览器四指轻点 → 新建标签页 ⌘T",
            @"rule": TGInclude([TGTapRule(@"浏览器四指轻点 → 新建标签页", 4, 1, @"", TGKeyAction(@"t", @[@"cmd"])) mutableCopy], browsers)
        }];
        [list addObject:@{
            @"title": @"浏览器四指双击 → 关闭标签页 ⌘W",
            @"rule": TGInclude([TGTapRule(@"浏览器四指双击 → 关闭标签页", 4, 2, @"", TGKeyAction(@"w", @[@"cmd"])) mutableCopy], browsers)
        }];
        [list addObject:@{
            @"title": @"浏览器右边缘左滑 → 后退 ⌘[",
            @"rule": TGInclude([TGSwipeRule(@"浏览器右边缘左滑 → 后退", 4, @"left", @"right", TGKeyAction(@"[", @[@"cmd"])) mutableCopy], browsers)
        }];
        [list addObject:@{
            @"title": @"访达四指轻点 → 打开所选 ⌘O",
            @"rule": TGInclude([TGTapRule(@"访达四指轻点 → 打开所选", 4, 1, @"", TGKeyAction(@"o", @[@"cmd"])) mutableCopy], @[@"com.apple.finder"])
        }];
        [list addObject:@{
            @"title": @"访达四指双击 → 新建窗口 ⌘N",
            @"rule": TGInclude([TGTapRule(@"访达四指双击 → 新建窗口", 4, 2, @"", TGKeyAction(@"n", @[@"cmd"])) mutableCopy], @[@"com.apple.finder"])
        }];
        [list addObject:@{
            @"title": @"终端四指轻点 → 新建标签页 ⌘T",
            @"rule": TGInclude([TGTapRule(@"终端四指轻点 → 新建标签页", 4, 1, @"", TGKeyAction(@"t", @[@"cmd"])) mutableCopy], terminals)
        }];
        [list addObject:@{
            @"title": @"编辑器四指轻点 → 终端面板 ⌃`",
            @"rule": TGInclude([TGTapRule(@"编辑器四指轻点 → 终端面板", 4, 1, @"", TGKeyAction(@"`", @[@"ctrl"])) mutableCopy], editors)
        }];
        [list addObject:@{
            @"title": @"四指双击 → 显示桌面",
            @"rule": TGTapRule(@"四指双击 → 显示桌面", 4, 2, @"", TGKeyAction(@"f11", @[]))
        }];
        [list addObject:@{
            @"title": @"四指长按 → 任务控制",
            @"rule": TGHoldRule(@"四指长按 → 任务控制", 4, 0.55, TGKeyAction(@"up", @[@"ctrl"]))
        }];
        [list addObject:@{
            @"title": @"四指左滑 → 后退 ⌘[",
            @"rule": TGSwipeRule(@"四指左滑 → 后退", 4, @"left", @"", TGKeyAction(@"[", @[@"cmd"]))
        }];
        [list addObject:@{
            @"title": @"四指右滑 → 前进 ⌘]",
            @"rule": TGSwipeRule(@"四指右滑 → 前进", 4, @"right", @"", TGKeyAction(@"]", @[@"cmd"]))
        }];
        [list addObject:@{
            @"title": @"左下角四指轻点 → 显示桌面",
            @"rule": TGTapRule(@"左下角四指轻点 → 显示桌面", 4, 1, @"bl", TGKeyAction(@"f11", @[]))
        }];
        NSMutableDictionary *modRule = [TGHoldRule(@"⌥ + 四指长按 → 退出应用", 4, 0.55,
                                                   TGKeyAction(@"q", @[@"cmd"])) mutableCopy];
        modRule[@"modifiers"] = @[@"alt"];
        [list addObject:@{ @"title": @"⌥ + 四指长按 → 退出应用 ⌘Q", @"rule": modRule }];

        presets = [list copy];
    });
    return presets;
}