#import "TGRule.h"

CGEventFlags const TGModifierMask =
    kCGEventFlagMaskCommand | kCGEventFlagMaskAlternate |
    kCGEventFlagMaskControl | kCGEventFlagMaskShift;

// 按键名 → 虚拟键码（US 键盘布局）
NSDictionary<NSString *, NSNumber *> *TGKeyCodeMap(void) {
    static NSDictionary *map;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = @{
            @"a": @0, @"s": @1, @"d": @2, @"f": @3, @"h": @4, @"g": @5,
            @"z": @6, @"x": @7, @"c": @8, @"v": @9, @"b": @11, @"q": @12,
            @"w": @13, @"e": @14, @"r": @15, @"y": @16, @"t": @17,
            @"1": @18, @"2": @19, @"3": @20, @"4": @21, @"6": @22, @"5": @23,
            @"=": @24, @"9": @25, @"7": @26, @"-": @27, @"8": @28, @"0": @29,
            @"]": @30, @"o": @31, @"u": @32, @"[": @33, @"i": @34, @"p": @35,
            @"return": @36, @"enter": @36, @"l": @37, @"j": @38, @"'": @39,
            @"k": @40, @";": @41, @"\\": @42, @",": @43, @"/": @44, @"n": @45,
            @"m": @46, @".": @47, @"tab": @48, @"space": @49, @"`": @50,
            @"delete": @51, @"escape": @53, @"esc": @53,
            @"left": @123, @"right": @124, @"down": @125, @"up": @126,
            @"home": @115, @"end": @119, @"pageup": @116, @"pagedown": @121,
            @"forwarddelete": @117,
            @"f1": @122, @"f2": @120, @"f3": @99, @"f4": @118,
            @"f5": @96, @"f6": @97, @"f7": @98, @"f8": @100,
            @"f9": @101, @"f10": @109, @"f11": @103, @"f12": @111,
        };
    });
    return map;
}

NSString *TGKeyNameForCode(CGKeyCode code) {
    static NSDictionary<NSNumber *, NSString *> *reverse;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *r = [NSMutableDictionary dictionary];
        // 固定偏好：可读性更好的名字优先
        NSArray *preferred = @[@"return", @"escape", @"delete", @"forwarddelete",
                               @"left", @"right", @"up", @"down", @"tab", @"space"];
        for (NSString *name in preferred) {
            NSNumber *num = TGKeyCodeMap()[name];
            if (num && !r[num]) r[num] = name;
        }
        NSArray *keys = [TGKeyCodeMap().allKeys sortedArrayUsingSelector:@selector(compare:)];
        for (NSString *name in keys) {
            NSNumber *num = TGKeyCodeMap()[name];
            if (!r[num]) r[num] = name;
        }
        reverse = [r copy];
    });
    return reverse[@(code)] ?: [NSString stringWithFormat:@"#%d", (int)code];
}

NSString *TGKeyDisplayName(NSString *keyName) {
    NSString *k = [keyName lowercaseString] ?: @"";
    if ([k isEqualToString:@"up"]) return @"↑";
    if ([k isEqualToString:@"down"]) return @"↓";
    if ([k isEqualToString:@"left"]) return @"←";
    if ([k isEqualToString:@"right"]) return @"→";
    if ([k isEqualToString:@"return"] || [k isEqualToString:@"enter"]) return @"↵";
    if ([k isEqualToString:@"space"]) return @"Space";
    if ([k isEqualToString:@"tab"]) return @"Tab";
    if ([k isEqualToString:@"escape"] || [k isEqualToString:@"esc"]) return @"Esc";
    if ([k isEqualToString:@"delete"]) return @"⌫";
    if ([k isEqualToString:@"forwarddelete"]) return @"⌦";
    if ([k isEqualToString:@"pageup"]) return @"PgUp";
    if ([k isEqualToString:@"pagedown"]) return @"PgDn";
    if ([k isEqualToString:@"home"]) return @"Home";
    if ([k isEqualToString:@"end"]) return @"End";
    return k.uppercaseString;
}

CGEventFlags TGModifierFlagsFromNames(NSArray<NSString *> *names) {
    CGEventFlags flags = 0;
    for (NSString *m in names) {
        if (![m isKindOfClass:[NSString class]]) continue;
        NSString *lm = m.lowercaseString;
        if ([lm isEqualToString:@"cmd"] || [lm isEqualToString:@"command"]) {
            flags |= kCGEventFlagMaskCommand;
        } else if ([lm isEqualToString:@"shift"]) {
            flags |= kCGEventFlagMaskShift;
        } else if ([lm isEqualToString:@"alt"] || [lm isEqualToString:@"option"] || [lm isEqualToString:@"opt"]) {
            flags |= kCGEventFlagMaskAlternate;
        } else if ([lm isEqualToString:@"ctrl"] || [lm isEqualToString:@"control"]) {
            flags |= kCGEventFlagMaskControl;
        }
    }
    return flags;
}

NSArray<NSString *> *TGModifierNamesFromFlags(CGEventFlags flags) {
    NSMutableArray *mods = [NSMutableArray array];
    if (flags & kCGEventFlagMaskControl) [mods addObject:@"ctrl"];
    if (flags & kCGEventFlagMaskAlternate) [mods addObject:@"alt"];
    if (flags & kCGEventFlagMaskShift) [mods addObject:@"shift"];
    if (flags & kCGEventFlagMaskCommand) [mods addObject:@"cmd"];
    return mods;
}

NSString *TGModifierSymbols(CGEventFlags flags) {
    NSMutableString *s = [NSMutableString string];
    if (flags & kCGEventFlagMaskControl) [s appendString:@"⌃"];
    if (flags & kCGEventFlagMaskAlternate) [s appendString:@"⌥"];
    if (flags & kCGEventFlagMaskShift) [s appendString:@"⇧"];
    if (flags & kCGEventFlagMaskCommand) [s appendString:@"⌘"];
    return s;
}

static NSString *TGNumeral(int n) {
    switch (n) {
        case 2: return @"两";
        case 3: return @"三";
        case 4: return @"四";
        case 5: return @"五";
        default: return [NSString stringWithFormat:@"%d", n];
    }
}

static NSString *TGDirectionWord(NSString *dir) {
    if ([dir isEqualToString:@"down"]) return @"下滑";
    if ([dir isEqualToString:@"up"]) return @"上滑";
    if ([dir isEqualToString:@"left"]) return @"左滑";
    if ([dir isEqualToString:@"right"]) return @"右滑";
    return @"滑动";
}

static NSString *TGEdgeWord(NSString *edge) {
    if ([edge isEqualToString:@"left"]) return @"左边";
    if ([edge isEqualToString:@"right"]) return @"右边";
    if ([edge isEqualToString:@"top"]) return @"上边";
    if ([edge isEqualToString:@"bottom"]) return @"下边";
    return @"边缘";
}

static NSString *TGCornerWord(NSString *corner) {
    if ([corner isEqualToString:@"tl"]) return @"左上角";
    if ([corner isEqualToString:@"tr"]) return @"右上角";
    if ([corner isEqualToString:@"bl"]) return @"左下角";
    if ([corner isEqualToString:@"br"]) return @"右下角";
    return @"";
}

static BOOL TGValidString(NSString *s, NSSet *allowed) {
    return [s isKindOfClass:[NSString class]] && [allowed containsObject:s.lowercaseString];
}

static double TGClamp(double v, double lo, double hi) {
    return MAX(lo, MIN(hi, v));
}

@implementation TGRule

+ (instancetype)ruleFromDictionary:(NSDictionary *)dict {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    TGRule *r = [TGRule new];
    r.name = [dict[@"name"] isKindOfClass:[NSString class]] ? dict[@"name"] : @"未命名手势";
    r.enabled = dict[@"enabled"] ? [dict[@"enabled"] boolValue] : YES;

    NSString *type = [dict[@"type"] isKindOfClass:[NSString class]] ? ((NSString *)dict[@"type"]).lowercaseString : @"swipe";
    NSString *edgeValue = [dict[@"edge"] isKindOfClass:[NSString class]] ? ((NSString *)dict[@"edge"]).lowercaseString : @"";
    if ([type isEqualToString:@"tap"]) {
        r.type = TGRuleTypeTap;
    } else if ([type isEqualToString:@"hold"] || [type isEqualToString:@"longpress"]) {
        r.type = TGRuleTypeHold;
    } else if ([type isEqualToString:@"edgeswipe"] || [type isEqualToString:@"edge_swipe"] ||
               ([type isEqualToString:@"swipe"] && edgeValue.length)) {
        r.type = TGRuleTypeEdgeSwipe;
    } else if ([type isEqualToString:@"swipe"]) {
        r.type = TGRuleTypeSwipe;
    } else {
        NSLog(@"[TGRule] 未知手势类型: %@", type);
        return nil;
    }

    int fingers = dict[@"fingers"] ? [dict[@"fingers"] intValue] : 4;
    r.fingers = (int)TGClamp(fingers, 2, 5);

    r.direction = @"down";
    NSString *dir = [dict[@"direction"] isKindOfClass:[NSString class]] ? ((NSString *)dict[@"direction"]).lowercaseString : nil;
    if (dir && TGValidString(dir, [NSSet setWithObjects:@"down", @"up", @"left", @"right", nil])) {
        r.direction = dir;
    }

    r.minDistance = dict[@"minDistance"] ? TGClamp([dict[@"minDistance"] doubleValue], 0.02, 0.5) : 0.07;
    r.maxCross = dict[@"maxCross"] ? TGClamp([dict[@"maxCross"] doubleValue], 0.05, 1.0) : 0.30;
    r.maxCrossRatio = dict[@"maxCrossRatio"] ? TGClamp([dict[@"maxCrossRatio"] doubleValue], 0.1, 3.0) : 0.75;
    r.maxMovement = dict[@"maxMovement"] ? TGClamp([dict[@"maxMovement"] doubleValue], 0.01, 0.3) : 0.035;

    r.taps = dict[@"taps"] ? (int)TGClamp([dict[@"taps"] intValue], 1, 2) : 1;
    r.tapWindow = dict[@"tapWindow"] ? TGClamp([dict[@"tapWindow"] doubleValue], 0.15, 0.8) : 0.30;

    NSString *corner = [dict[@"corner"] isKindOfClass:[NSString class]] ? ((NSString *)dict[@"corner"]).lowercaseString : @"";
    r.corner = TGValidString(corner, [NSSet setWithObjects:@"tl", @"tr", @"bl", @"br", nil]) ? corner : @"";
    r.cornerSize = dict[@"cornerSize"] ? TGClamp([dict[@"cornerSize"] doubleValue], 0.05, 0.45) : 0.16;

    r.edge = TGValidString(edgeValue, [NSSet setWithObjects:@"left", @"right", @"top", @"bottom", nil]) ? edgeValue : @"left";
    r.edgeSize = dict[@"edgeSize"] ? TGClamp([dict[@"edgeSize"] doubleValue], 0.03, 0.40) : 0.10;
    r.holdDuration = dict[@"holdDuration"] ? TGClamp([dict[@"holdDuration"] doubleValue], 0.25, 3.0) : 0.55;

    double defaultDuration = (r.type == TGRuleTypeTap) ? 0.35 : 1.2;
    r.maxDuration = dict[@"maxDuration"] ? TGClamp([dict[@"maxDuration"] doubleValue], 0.10, 5.0) : defaultDuration;

    // 生效范围
    NSString *scope = [dict[@"scope"] isKindOfClass:[NSString class]] ? ((NSString *)dict[@"scope"]).lowercaseString : @"global";
    if ([scope isEqualToString:@"app"] || [scope isEqualToString:@"include"] || [scope isEqualToString:@"only"]) {
        r.scope = TGRuleScopeInclude;
    } else if ([scope isEqualToString:@"exclude"] || [scope isEqualToString:@"except"]) {
        r.scope = TGRuleScopeExclude;
    } else {
        r.scope = TGRuleScopeGlobal;
    }

    NSMutableArray<NSString *> *apps = [NSMutableArray array];
    id appsValue = dict[@"apps"];
    if ([appsValue isKindOfClass:[NSArray class]]) {
        for (id token in appsValue) {
            if (![token isKindOfClass:[NSString class]]) continue;
            NSString *trimmed = [token stringByTrimmingCharactersInSet:
                                 [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (trimmed.length) [apps addObject:trimmed];
        }
    } else if ([appsValue isKindOfClass:[NSString class]]) {
        for (NSString *token in [appsValue componentsSeparatedByString:@","]) {
            NSString *trimmed = [token stringByTrimmingCharactersInSet:
                                 [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (trimmed.length) [apps addObject:trimmed];
        }
    }
    r.apps = apps;
    if (r.scope != TGRuleScopeGlobal && apps.count == 0) {
        NSLog(@"[TGRule] 「%@」设置了应用范围但没有应用列表，按全局处理", r.name);
        r.scope = TGRuleScopeGlobal;
    }

    // 组合键
    id modsValue = dict[@"modifiers"];
    NSArray *mods = [modsValue isKindOfClass:[NSArray class]] ? modsValue : @[];
    r.requiredModifiers = TGModifierFlagsFromNames(mods);
    r.modifiersExact = dict[@"modifiersExact"] ? [dict[@"modifiersExact"] boolValue] : NO;

    // 动作
    NSDictionary *action = dict[@"action"];
    if (![action isKindOfClass:[NSDictionary class]]) return nil;
    r.actionKind = [action[@"kind"] isKindOfClass:[NSString class]] ? ((NSString *)action[@"kind"]).lowercaseString : @"key";

    if ([r.actionKind isEqualToString:@"key"]) {
        NSString *key = [action[@"key"] isKindOfClass:[NSString class]] ? ((NSString *)action[@"key"]).lowercaseString : @"w";
        NSNumber *code = TGKeyCodeMap()[key];
        if (!code) {
            NSLog(@"[TGRule] 未知按键: %@", key);
            return nil;
        }
        r.keyCode = (CGKeyCode)code.unsignedShortValue;
        r.keyName = key;
        r.keyFlags = TGModifierFlagsFromNames([action[@"modifiers"] isKindOfClass:[NSArray class]]
                                              ? action[@"modifiers"] : @[]);
    } else if ([r.actionKind isEqualToString:@"mouse"]) {
        r.mouseButton = [action[@"button"] isKindOfClass:[NSString class]] ? ((NSString *)action[@"button"]).lowercaseString : @"middle";
        if (!TGValidString(r.mouseButton, [NSSet setWithObjects:@"middle", @"left", @"right", nil])) {
            r.mouseButton = @"middle";
        }
    } else if ([r.actionKind isEqualToString:@"shell"]) {
        r.shellCommand = [action[@"command"] isKindOfClass:[NSString class]] ? action[@"command"] : nil;
        if (r.shellCommand.length == 0) {
            NSLog(@"[TGRule] shell 动作缺少 command");
            return nil;
        }
    } else if ([r.actionKind isEqualToString:@"app"]) {
        r.appBundleID = [action[@"bundleID"] isKindOfClass:[NSString class]] ? action[@"bundleID"] : nil;
        r.appName = [action[@"appName"] isKindOfClass:[NSString class]] ? action[@"appName"] : nil;
        if (r.appBundleID.length == 0) {
            NSLog(@"[TGRule] app 动作缺少 bundleID");
            return nil;
        }
    } else if ([r.actionKind isEqualToString:@"url"]) {
        r.urlString = [action[@"url"] isKindOfClass:[NSString class]] ? action[@"url"] : nil;
        if (r.urlString.length == 0) {
            NSLog(@"[TGRule] url 动作缺少 url");
            return nil;
        }
    } else {
        NSLog(@"[TGRule] 不支持的动作类型: %@", r.actionKind);
        return nil;
    }
    return r;
}

- (NSDictionary *)dictionary {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"name"] = self.name ?: @"未命名手势";
    d[@"enabled"] = @(self.enabled);
    NSString *type = @"swipe";
    if (self.type == TGRuleTypeTap) type = @"tap";
    else if (self.type == TGRuleTypeHold) type = @"hold";
    else if (self.type == TGRuleTypeEdgeSwipe) type = @"edgeSwipe";
    d[@"type"] = type;
    d[@"fingers"] = @(self.fingers);

    if (self.type == TGRuleTypeSwipe || self.type == TGRuleTypeEdgeSwipe) {
        d[@"direction"] = self.direction ?: @"down";
        d[@"minDistance"] = @(self.minDistance);
        d[@"maxCross"] = @(self.maxCross);
        d[@"maxCrossRatio"] = @(self.maxCrossRatio);
        d[@"maxDuration"] = @(self.maxDuration);
    }
    if (self.type == TGRuleTypeEdgeSwipe) {
        d[@"edge"] = self.edge ?: @"left";
        d[@"edgeSize"] = @(self.edgeSize);
    }
    if (self.type == TGRuleTypeTap) {
        d[@"taps"] = @(self.taps);
        d[@"maxDuration"] = @(self.maxDuration);
        d[@"maxMovement"] = @(self.maxMovement);
        if (self.taps > 1) d[@"tapWindow"] = @(self.tapWindow);
        if (self.corner.length) {
            d[@"corner"] = self.corner;
            d[@"cornerSize"] = @(self.cornerSize);
        }
    }
    if (self.type == TGRuleTypeHold) {
        d[@"holdDuration"] = @(self.holdDuration);
        d[@"maxMovement"] = @(self.maxMovement);
    }

    if (self.scope != TGRuleScopeGlobal) {
        d[@"scope"] = (self.scope == TGRuleScopeInclude) ? @"include" : @"exclude";
        d[@"apps"] = self.apps ?: @[];
    }
    NSArray *mods = TGModifierNamesFromFlags(self.requiredModifiers);
    if (mods.count) d[@"modifiers"] = mods;
    if (self.modifiersExact) d[@"modifiersExact"] = @YES;

    if ([self.actionKind isEqualToString:@"key"]) {
        d[@"action"] = @{ @"kind": @"key",
                          @"key": self.keyName ?: TGKeyNameForCode(self.keyCode),
                          @"modifiers": TGModifierNamesFromFlags(self.keyFlags) };
    } else if ([self.actionKind isEqualToString:@"mouse"]) {
        d[@"action"] = @{ @"kind": @"mouse", @"button": self.mouseButton ?: @"middle" };
    } else if ([self.actionKind isEqualToString:@"app"]) {
        NSMutableDictionary *a = [NSMutableDictionary dictionaryWithDictionary:
                                  @{ @"kind": @"app", @"bundleID": self.appBundleID ?: @"" }];
        if (self.appName.length) a[@"appName"] = self.appName;
        d[@"action"] = a;
    } else if ([self.actionKind isEqualToString:@"url"]) {
        d[@"action"] = @{ @"kind": @"url", @"url": self.urlString ?: @"" };
    } else {
        d[@"action"] = @{ @"kind": @"shell", @"command": self.shellCommand ?: @"" };
    }
    return d;
}

- (TGRule *)copyRule {
    return [TGRule ruleFromDictionary:[self dictionary]];
}

- (BOOL)acceptsModifiers:(CGEventFlags)flags {
    CGEventFlags held = flags & TGModifierMask;
    if (self.modifiersExact) return held == self.requiredModifiers;
    if (self.requiredModifiers != 0) return (held & self.requiredModifiers) == self.requiredModifiers;
    return YES;
}

- (BOOL)appliesToApp:(TGAppContext *)app {
    if (self.scope == TGRuleScopeGlobal) return YES;
    BOOL listed = app ? [app matchesAnyToken:self.apps] : NO;
    if (self.scope == TGRuleScopeInclude) return listed;
    return !listed;   // 无法判定应用时，排除规则仍生效
}

- (int)specificity {
    int s = 0;
    if (self.scope == TGRuleScopeInclude) s += 100;
    else if (self.scope == TGRuleScopeExclude) s += 60;

    int bits = 0;
    CGEventFlags m = self.requiredModifiers & TGModifierMask;
    while (m) { bits += (m & 1); m >>= 1; }
    s += bits * 30;
    if (self.modifiersExact) s += 5;
    if (self.type == TGRuleTypeEdgeSwipe) s += 20;
    if (self.type == TGRuleTypeTap && self.corner.length) s += 20;
    if (self.type == TGRuleTypeTap && self.taps == 2) s += 15;
    return s;
}

- (NSString *)gestureSummary {
    NSMutableString *prefix = [NSMutableString string];
    NSString *mods = TGModifierSymbols(self.requiredModifiers);
    if (mods.length) [prefix appendFormat:@"%@ + ", mods];

    NSString *base = nil;
    if (self.type == TGRuleTypeTap) {
        base = [NSString stringWithFormat:@"%@指轻点", TGNumeral(self.fingers)];
        if (self.taps == 2) base = [base stringByAppendingString:@"（双击）"];
        if (self.corner.length) {
            base = [base stringByAppendingFormat:@" · %@", TGCornerWord(self.corner)];
        }
    } else if (self.type == TGRuleTypeHold) {
        base = [NSString stringWithFormat:@"%@指长按 %.1fs", TGNumeral(self.fingers), self.holdDuration];
    } else if (self.type == TGRuleTypeEdgeSwipe) {
        base = [NSString stringWithFormat:@"%@指 · %@起手%@",
                TGNumeral(self.fingers), TGEdgeWord(self.edge), TGDirectionWord(self.direction)];
    } else {
        base = [NSString stringWithFormat:@"%@指%@", TGNumeral(self.fingers), TGDirectionWord(self.direction)];
    }
    return [prefix stringByAppendingString:base];
}

static NSString *TGShortAppToken(NSString *token) {
    if (token.length == 0) return token;
    if ([token containsString:@"*"] || [token containsString:@"?"]) return token;
    if ([token containsString:@" "] || [token rangeOfString:@"."].location == NSNotFound) return token;
    NSString *last = [[token componentsSeparatedByString:@"."] lastObject];
    if (last.length && [last isEqualToString:last.lowercaseString]) last = [last capitalizedString];
    return last.length ? last : token;
}

- (NSString *)appSummary {
    if (self.scope == TGRuleScopeGlobal || self.apps.count == 0) return @"所有应用";
    NSArray *apps = self.apps;
    NSMutableArray *shortNames = [NSMutableArray array];
    for (NSString *token in apps) [shortNames addObject:TGShortAppToken(token)];
    NSString *joined = nil;
    if (shortNames.count <= 2) {
        joined = [shortNames componentsJoinedByString:@"、"];
    } else {
        joined = [NSString stringWithFormat:@"%@ 等 %lu 个",
                  shortNames[0], (unsigned long)shortNames.count];
    }
    return (self.scope == TGRuleScopeInclude) ? joined : [@"除 " stringByAppendingString:joined];
}

- (NSString *)actionSummary {
    if ([self.actionKind isEqualToString:@"key"]) {
        return [TGModifierSymbols(self.keyFlags) stringByAppendingString:
                TGKeyDisplayName(self.keyName ?: TGKeyNameForCode(self.keyCode))];
    }
    if ([self.actionKind isEqualToString:@"mouse"]) {
        if ([self.mouseButton isEqualToString:@"middle"]) return @"鼠标中键";
        if ([self.mouseButton isEqualToString:@"left"]) return @"鼠标左键";
        if ([self.mouseButton isEqualToString:@"right"]) return @"鼠标右键";
        return @"鼠标按键";
    }
    if ([self.actionKind isEqualToString:@"app"]) {
        NSString *name = self.appName.length ? self.appName : [self.appBundleID lastPathComponent];
        return [@"打开 " stringByAppendingString:(name ?: @"应用")];
    }
    if ([self.actionKind isEqualToString:@"url"]) {
        NSString *s = self.urlString ?: @"";
        return [@"打开 " stringByAppendingString:(s.length > 32 ? [[s substringToIndex:32] stringByAppendingString:@"…"] : s)];
    }
    NSString *cmd = self.shellCommand ?: @"";
    if (cmd.length > 36) cmd = [[cmd substringToIndex:36] stringByAppendingString:@"…"];
    return [@"运行 " stringByAppendingString:cmd];
}

- (NSString *)description {
    return self.actionSummary;
}

@end