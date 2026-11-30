#import "TGRule.h"

// 按键名 → 虚拟键码（US 键盘布局）
static NSDictionary<NSString *, NSNumber *> *KeyCodeMap(void) {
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
        };
    });
    return map;
}

@implementation TGRule

+ (instancetype)ruleFromDictionary:(NSDictionary *)dict {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    TGRule *r = [TGRule new];
    r.name = dict[@"name"] ?: @"未命名手势";
    r.enabled = dict[@"enabled"] ? [dict[@"enabled"] boolValue] : YES;

    NSString *type = dict[@"type"] ?: @"swipe";
    r.type = [type isEqualToString:@"tap"] ? TGRuleTypeTap : TGRuleTypeSwipe;
    r.fingers = dict[@"fingers"] ? [dict[@"fingers"] intValue] : (r.type == TGRuleTypeTap ? 3 : 4);
    r.direction = dict[@"direction"] ?: @"down";
    r.minDistance = dict[@"minDistance"] ? [dict[@"minDistance"] doubleValue] : 0.07;
    r.maxCross = dict[@"maxCross"] ? [dict[@"maxCross"] doubleValue] : 0.30;
    r.maxCrossRatio = dict[@"maxCrossRatio"] ? [dict[@"maxCrossRatio"] doubleValue] : 0.75;
    r.maxDuration = dict[@"maxDuration"] ? [dict[@"maxDuration"] doubleValue] : (r.type == TGRuleTypeTap ? 0.35 : 1.2);
    r.maxMovement = dict[@"maxMovement"] ? [dict[@"maxMovement"] doubleValue] : 0.035;

    NSDictionary *action = dict[@"action"];
    if (![action isKindOfClass:[NSDictionary class]]) return nil;
    r.actionKind = action[@"kind"] ?: @"key";

    if ([r.actionKind isEqualToString:@"key"]) {
        NSString *key = [action[@"key"] lowercaseString] ?: @"w";
        NSNumber *code = KeyCodeMap()[key];
        if (!code) {
            NSLog(@"[TGRule] 未知按键: %@", key);
            return nil;
        }
        r.keyCode = (CGKeyCode)code.unsignedShortValue;
        r.keyName = key;
        CGEventFlags flags = 0;
        NSArray *mods = [action[@"modifiers"] isKindOfClass:[NSArray class]] ? action[@"modifiers"] : @[];
        for (NSString *m in mods) {
            NSString *lm = [m lowercaseString];
            if ([lm isEqualToString:@"cmd"] || [lm isEqualToString:@"command"]) flags |= kCGEventFlagMaskCommand;
            else if ([lm isEqualToString:@"shift"]) flags |= kCGEventFlagMaskShift;
            else if ([lm isEqualToString:@"alt"] || [lm isEqualToString:@"option"]) flags |= kCGEventFlagMaskAlternate;
            else if ([lm isEqualToString:@"ctrl"] || [lm isEqualToString:@"control"]) flags |= kCGEventFlagMaskControl;
        }
        r.keyFlags = flags;
    } else if ([r.actionKind isEqualToString:@"mouse"]) {
        r.mouseButton = action[@"button"] ?: @"middle";
    } else if ([r.actionKind isEqualToString:@"shell"]) {
        r.shellCommand = action[@"command"];
        if (r.shellCommand.length == 0) {
            NSLog(@"[TGRule] shell 动作缺少 command");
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
    d[@"type"] = (self.type == TGRuleTypeTap) ? @"tap" : @"swipe";
    d[@"fingers"] = @(self.fingers);
    if (self.type == TGRuleTypeSwipe) {
        d[@"direction"] = self.direction ?: @"down";
        d[@"minDistance"] = @(self.minDistance);
        d[@"maxCross"] = @(self.maxCross);
        d[@"maxCrossRatio"] = @(self.maxCrossRatio);
        d[@"maxDuration"] = @(self.maxDuration);
    } else {
        d[@"maxDuration"] = @(self.maxDuration);
        d[@"maxMovement"] = @(self.maxMovement);
    }

    if ([self.actionKind isEqualToString:@"key"]) {
        NSMutableArray *mods = [NSMutableArray array];
        if (self.keyFlags & kCGEventFlagMaskControl) [mods addObject:@"ctrl"];
        if (self.keyFlags & kCGEventFlagMaskAlternate) [mods addObject:@"alt"];
        if (self.keyFlags & kCGEventFlagMaskShift) [mods addObject:@"shift"];
        if (self.keyFlags & kCGEventFlagMaskCommand) [mods addObject:@"cmd"];
        d[@"action"] = @{ @"kind": @"key", @"key": self.keyName ?: @"w", @"modifiers": mods };
    } else if ([self.actionKind isEqualToString:@"mouse"]) {
        d[@"action"] = @{ @"kind": @"mouse", @"button": self.mouseButton ?: @"middle" };
    } else {
        d[@"action"] = @{ @"kind": @"shell", @"command": self.shellCommand ?: @"" };
    }
    return d;
}

- (NSString *)description {
    if ([self.actionKind isEqualToString:@"key"]) {
        NSMutableString *s = [NSMutableString string];
        if (self.keyFlags & kCGEventFlagMaskControl) [s appendString:@"⌃"];
        if (self.keyFlags & kCGEventFlagMaskAlternate) [s appendString:@"⌥"];
        if (self.keyFlags & kCGEventFlagMaskShift) [s appendString:@"⇧"];
        if (self.keyFlags & kCGEventFlagMaskCommand) [s appendString:@"⌘"];
        [s appendString:[self.keyName uppercaseString]];
        return s;
    }
    if ([self.actionKind isEqualToString:@"shell"]) return self.shellCommand;
    return [NSString stringWithFormat:@"%@ 键", self.mouseButton];
}

@end
