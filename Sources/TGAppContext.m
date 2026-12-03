#import "TGAppContext.h"

// 简单的 glob 匹配：支持 * 与 ?，不区分大小写，整体匹配
static BOOL TGGlobMatch(NSString *pattern, NSString *text) {
    if (pattern.length == 0 || text.length == 0) return NO;
    const char *p = pattern.lowercaseString.UTF8String;
    const char *t = text.lowercaseString.UTF8String;
    const char *star = NULL;
    const char *mark = NULL;
    while (*t) {
        if (*p == '?' || *p == *t) {
            p++;
            t++;
        } else if (*p == '*') {
            star = p++;
            mark = t;
        } else if (star) {
            p = star + 1;
            t = ++mark;
        } else {
            return NO;
        }
    }
    while (*p == '*') p++;
    return *p == '\0';
}

@implementation TGAppContext

+ (instancetype)contextWithBundleID:(NSString *)bundleID name:(NSString *)name {
    TGAppContext *ctx = [TGAppContext new];
    ctx.bundleID = bundleID;
    ctx.name = name;
    ctx.executable = name;
    return ctx;
}

- (id)copyWithZone:(NSZone *)zone {
    TGAppContext *c = [[TGAppContext allocWithZone:zone] init];
    c.bundleID = self.bundleID;
    c.name = self.name;
    c.executable = self.executable;
    c.path = self.path;
    return c;
}

- (NSString *)displayName {
    if (self.name.length) return self.name;
    if (self.bundleID.length) return self.bundleID;
    return @"未知应用";
}

- (BOOL)matchesAnyToken:(NSArray<NSString *> *)tokens {
    for (NSString *token in tokens) {
        if ([self matchesToken:token]) return YES;
    }
    return NO;
}

- (BOOL)matchesToken:(NSString *)token {
    NSString *t = [token stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (t.length == 0) return NO;

    NSMutableArray<NSString *> *candidates = [NSMutableArray array];
    if (self.bundleID.length) [candidates addObject:self.bundleID];
    if (self.name.length) [candidates addObject:self.name];
    if (self.executable.length && ![candidates containsObject:self.executable]) {
        [candidates addObject:self.executable];
    }

    for (NSString *candidate in candidates) {
        if ([candidate caseInsensitiveCompare:t] == NSOrderedSame) return YES;
        if ([t rangeOfString:@"*"].location != NSNotFound ||
            [t rangeOfString:@"?"].location != NSNotFound) {
            if (TGGlobMatch(t, candidate)) return YES;
        }
    }
    return NO;
}

@end