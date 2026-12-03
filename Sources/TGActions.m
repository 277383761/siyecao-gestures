#import "TGActions.h"
#import <ApplicationServices/ApplicationServices.h>
#import <Cocoa/Cocoa.h>

BOOL TGAccessibilityGranted(void) {
    return AXIsProcessTrusted();
}

void TGRequestAccessibility(void) {
    NSDictionary *opts = @{(__bridge id)kAXTrustedCheckOptionPrompt : @YES};
    AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)opts);
}

static void TGPostKey(CGKeyCode code, CGEventFlags flags) {
    CGEventSourceRef src = CGEventSourceCreate(kCGEventSourceStateHIDSystemState);
    CGEventRef down = CGEventCreateKeyboardEvent(src, code, true);
    CGEventSetFlags(down, flags);
    // 附加 flagsChanged 以便部分应用正确识别修饰键
    CGEventPost(kCGHIDEventTap, down);
    CFRelease(down);

    CGEventRef up = CGEventCreateKeyboardEvent(src, code, false);
    CGEventSetFlags(up, flags);
    CGEventPost(kCGHIDEventTap, up);
    CFRelease(up);
    if (src) CFRelease(src);
}

static void TGPostMouseClick(CGEventType downType, CGEventType upType, CGMouseButton button) {
    CGEventSourceRef src = CGEventSourceCreate(kCGEventSourceStateHIDSystemState);
    CGEventRef locEvent = CGEventCreate(src);
    CGPoint loc = CGEventGetLocation(locEvent);
    if (locEvent) CFRelease(locEvent);

    CGEventRef down = CGEventCreateMouseEvent(src, downType, loc, button);
    CGEventSetIntegerValueField(down, kCGMouseEventClickState, 1);
    CGEventSetFlags(down, 0);   // 不把「组合键手势」按住的修饰键带进鼠标动作
    CGEventPost(kCGHIDEventTap, down);
    CFRelease(down);

    CGEventRef up = CGEventCreateMouseEvent(src, upType, loc, button);
    CGEventSetIntegerValueField(up, kCGMouseEventClickState, 1);
    CGEventSetFlags(up, 0);
    CGEventPost(kCGHIDEventTap, up);
    CFRelease(up);
    if (src) CFRelease(src);
}

static void TGOpenApplication(NSString *bundleID) {
    if (bundleID.length == 0) return;
    NSURL *url = [[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:bundleID];
    if (url) {
        NSWorkspaceOpenConfiguration *cfg = [NSWorkspaceOpenConfiguration configuration];
        cfg.activates = YES;
        [[NSWorkspace sharedWorkspace] openApplicationAtURL:url
                                              configuration:cfg
                                          completionHandler:nil];
        return;
    }
    // 兜底：交给 LaunchServices 按 Bundle ID 查找
    NSTask *task = [NSTask new];
    task.launchPath = @"/usr/bin/open";
    task.arguments = @[@"-b", bundleID];
    task.standardOutput = [NSFileHandle fileHandleWithNullDevice];
    task.standardError = [NSFileHandle fileHandleWithNullDevice];
    @try { [task launch]; } @catch (NSException *e) { NSLog(@"[TGActions] 打开应用失败: %@", e); }
}

static void TGOpenURL(NSString *urlString) {
    if (urlString.length == 0) return;
    NSString *s = urlString;
    if ([s rangeOfString:@"://"].location == NSNotFound) {
        s = [@"https://" stringByAppendingString:s];
    }
    NSURL *url = [NSURL URLWithString:s];
    if (url) [[NSWorkspace sharedWorkspace] openURL:url];
}

void TGPerformAction(TGRule *rule) {
    if ([rule.actionKind isEqualToString:@"key"]) {
        TGPostKey(rule.keyCode, rule.keyFlags);
    } else if ([rule.actionKind isEqualToString:@"mouse"]) {
        if ([rule.mouseButton isEqualToString:@"middle"]) {
            TGPostMouseClick(kCGEventOtherMouseDown, kCGEventOtherMouseUp, kCGMouseButtonCenter);
        } else if ([rule.mouseButton isEqualToString:@"left"]) {
            TGPostMouseClick(kCGEventLeftMouseDown, kCGEventLeftMouseUp, kCGMouseButtonLeft);
        } else if ([rule.mouseButton isEqualToString:@"right"]) {
            TGPostMouseClick(kCGEventRightMouseDown, kCGEventRightMouseUp, kCGMouseButtonRight);
        }
    } else if ([rule.actionKind isEqualToString:@"app"]) {
        TGOpenApplication(rule.appBundleID);
    } else if ([rule.actionKind isEqualToString:@"url"]) {
        TGOpenURL(rule.urlString);
    } else if ([rule.actionKind isEqualToString:@"shell"]) {
        NSTask *task = [NSTask new];
        task.launchPath = @"/bin/sh";
        task.arguments = @[@"-c", rule.shellCommand ?: @""];
        @try { [task launch]; } @catch (NSException *e) { NSLog(@"[TGActions] shell 执行失败: %@", e); }
    }
}
