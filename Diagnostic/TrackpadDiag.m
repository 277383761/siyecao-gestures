// TrackpadDiag v3 — 带权限引导的触摸板数据诊断
// 流程: 检测权限 → 指引授权(自动打开系统设置) → 轮询直到就绪 → 采集 12 秒 → 输出报告
#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>
#import <CoreGraphics/CoreGraphics.h>
#import <IOKit/hid/IOHIDManager.h>
#import <IOKit/hid/IOHIDValue.h>
#import <IOKit/hid/IOHIDElement.h>
#import <IOKit/hid/IOHIDKeys.h>
#import <dlfcn.h>
#import <time.h>

#pragma mark - 私有 IOHIDEventSystemClient（动态解析）
typedef void *HIDEvtClient;
typedef void *HIDEvt;
typedef void (*HIDEvtCB)(void *target, void *refcon, void *sender, HIDEvt event);

static HIDEvtClient (*pClientCreate)(CFAllocatorRef);
static HIDEvtClient (*pClientCreateWithType)(CFAllocatorRef, int, CFDictionaryRef);
static void (*pRegisterEventCB)(HIDEvtClient, HIDEvtCB, void *, void *);
static void (*pSchedule)(HIDEvtClient, CFRunLoopRef, CFStringRef);
static void (*pUnschedule)(HIDEvtClient, CFRunLoopRef, CFStringRef);
static int (*pEventGetType)(HIDEvt);
static double (*pFloatValue)(HIDEvt, uint32_t);
static long long (*pIntValue)(HIDEvt, uint32_t);
static CFArrayRef (*pGetChildren)(HIDEvt);
static int (*pCheckAccess)(int);
static int (*pRequestAccess)(int);

#pragma mark - 全局状态
static FILE *g_report = NULL;
static int g_evtTypeCount[256];
static long g_totalEvents = 0;
static int g_anyDumpsLeft = 3;

static long g_hidValues = 0;
static long g_hidDigitizerValues = 0;
static NSMutableDictionary *g_hidPairs = nil;

#include <stdlib.h>

static int g_digEvents = 0;
static int g_digDumpsLeft = 12;
static int g_maxChildren = 0;
static int g_captureSecs = 12;

#define ACCESS_GRANTED 0
#define REQ_LISTEN_EVENT 1

static void logline(const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    vfprintf(g_report, fmt, ap);
    va_end(ap);
    fflush(g_report);
}

#pragma mark - 后端 A 回调
static void hid_value_cb(void *ctx, IOReturn res, void *sender, IOHIDValueRef value) {
    g_hidValues++;
    IOHIDElementRef el = IOHIDValueGetElement(value);
    uint32_t page = IOHIDElementGetUsagePage(el);
    uint32_t usage = IOHIDElementGetUsage(el);
    long iv = (long)IOHIDValueGetIntegerValue(value);

    NSString *key = [NSString stringWithFormat:@"page 0x%02X usage 0x%02X", page, usage];
    NSNumber *c = g_hidPairs[key];
    g_hidPairs[key] = @(c ? c.longValue + 1 : 1);
    if (page == 0x0D) g_hidDigitizerValues++;

    if (g_hidValues <= 30) logline("  [A] %s  int=%ld\n", [key UTF8String], iv);
}

#pragma mark - 后端 B 回调
static void dump_digitizer_fields(HIDEvt e, const char *label, int indent) {
    uint32_t base = (uint32_t)(11u << 16);
    int printed = 0;
    for (uint32_t off = 0; off < 0x10000; off++) {
        uint32_t f = base | off;
        double fv = pFloatValue ? pFloatValue(e, f) : 0;
        long long iv = pIntValue ? pIntValue(e, f) : 0;
        if (fv != 0.0 || iv != 0) {
            logline("%*s[%s] off=0x%04X  int=%-12lld float=%.6f\n", indent, "", label, off, iv, fv);
            if (++printed > 40) { logline("%*s...(截断)\n", indent, ""); break; }
        }
    }
    if (printed == 0) logline("%*s[%s] (无可读字段)\n", indent, "", label);
}

static void evt_cb(void *target, void *refcon, void *sender, HIDEvt e) {
    g_totalEvents++;
    int type = pEventGetType ? pEventGetType(e) : -1;
    if (type >= 0 && type < 256) g_evtTypeCount[type]++;

    if (g_anyDumpsLeft > 0) {
        g_anyDumpsLeft--;
        CFArrayRef kids = pGetChildren ? pGetChildren(e) : NULL;
        int nk = kids ? (int)CFArrayGetCount(kids) : 0;
        logline("\n[任意事件] type=%d children=%d\n", type, nk);
    }

    if (type == 11) {
        g_digEvents++;
        CFArrayRef kids = pGetChildren ? pGetChildren(e) : NULL;
        int nk = kids ? (int)CFArrayGetCount(kids) : 0;
        if (nk > g_maxChildren) g_maxChildren = nk;

        if (g_digDumpsLeft > 0) {
            g_digDumpsLeft--;
            logline("\n[B] digitizer 事件 #%d  children=%d\n", g_digEvents, nk);
            logline("  -- 父事件 --\n");
            dump_digitizer_fields(e, "p", 4);
            for (int i = 0; i < nk && i < 6; i++) {
                HIDEvt kid = (HIDEvt)CFArrayGetValueAtIndex(kids, i);
                logline("  -- 子事件 %d --\n", i);
                dump_digitizer_fields(kid, "c", 4);
            }
        }
    }
}

#pragma mark - main
int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *desktop = [NSSearchPathForDirectoriesInDomains(NSDesktopDirectory, NSUserDomainMask, YES) firstObject];
        NSString *reportPath = [desktop stringByAppendingPathComponent:@"触摸板诊断报告.txt"];
        g_report = fopen([reportPath UTF8String], "w");
        if (!g_report) { reportPath = @"/tmp/触摸板诊断报告.txt"; g_report = fopen([reportPath UTF8String], "w"); }

        logline("========== 触摸板诊断报告 v3 ==========\n");
        logline("时间: %s\n", [[[NSDate date] description] UTF8String]);
        logline("App 路径: %s\n", [[[NSBundle mainBundle] bundlePath] UTF8String]);
        const char *envSecs = getenv("TRACKPAD_CAPTURE_SECS");
        if (envSecs) { int s = atoi(envSecs); if (s > 0) g_captureSecs = s; }

        // 动态解析
        void *iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW);
        if (iokit) {
            pClientCreate = dlsym(iokit, "IOHIDEventSystemClientCreate");
            pClientCreateWithType = dlsym(iokit, "IOHIDEventSystemClientCreateWithType");
            pRegisterEventCB = dlsym(iokit, "IOHIDEventSystemClientRegisterEventCallback");
            pSchedule = dlsym(iokit, "IOHIDEventSystemClientScheduleWithRunLoop");
            pUnschedule = dlsym(iokit, "IOHIDEventSystemClientUnscheduleFromRunLoop");
            pEventGetType = dlsym(iokit, "IOHIDEventGetType");
            pFloatValue = dlsym(iokit, "IOHIDEventGetFloatValue");
            pIntValue = dlsym(iokit, "IOHIDEventGetIntegerValue");
            pGetChildren = dlsym(iokit, "IOHIDEventGetChildren");
            pCheckAccess = dlsym(iokit, "IOHIDCheckAccess");
            pRequestAccess = dlsym(iokit, "IOHIDRequestAccess");
        }
        logline("私有 API: GetType=%s Children=%s CheckAccess=%s RequestAccess=%s\n",
                pEventGetType ? "✓" : "✗", pGetChildren ? "✓" : "✗",
                pCheckAccess ? "✓" : "✗", pRequestAccess ? "✓" : "✗");

        // ---------- 权限检查与引导 ----------
        logline("\n---------- 权限 ----------\n");
        BOOL ax = AXIsProcessTrusted();
        int inputAccess = pCheckAccess ? pCheckAccess(REQ_LISTEN_EVENT) : -1;
        logline("辅助功能: %s\n", ax ? "已授权" : "未授权");
        logline("输入监控: %s\n",
                inputAccess == 0 ? "已授权" : (inputAccess == 1 ? "被拒绝" : (inputAccess == 2 ? "未知/未决定" : "无法查询")));

        if (!ax) {
            NSDictionary *opts = @{(__bridge id)kAXTrustedCheckOptionPrompt : @YES};
            AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)opts);
        }
        if (inputAccess != 0 && pRequestAccess) pRequestAccess(REQ_LISTEN_EVENT);

        if (!ax || inputAccess != 0) {
            logline("\n>>> 需要授权：请到 系统设置 → 隐私与安全性 中，把本 App 加入并打开以下开关 <<<\n");
            logline("    • 辅助功能 (Accessibility)\n    • 输入监控 (Input Monitoring)\n");
            logline("    如果列表里已有「触摸板诊断」但开关是开的，请先关闭再打开（签名变更后需要重新授权）。\n");
            logline("    授权完成后无需其它操作，本程序会自动检测并继续（最多等待 180 秒）...\n");
            fflush(g_report);

            NSWorkspace *ws = [NSWorkspace sharedWorkspace];
            [ws openFile:reportPath];
            [ws openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"]];

            time_t start = time(NULL);
            int lastReport = 0;
            while (time(NULL) - start < 180) {
                [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:2.0]];
                ax = AXIsProcessTrusted();
                inputAccess = pCheckAccess ? pCheckAccess(REQ_LISTEN_EVENT) : -1;
                if (ax && (inputAccess == 0 || inputAccess == -1)) break;
                if (time(NULL) - start - lastReport >= 30) {
                    lastReport = (int)(time(NULL) - start);
                    logline("    ...等待中 (%ds) 辅助功能=%s 输入监控=%s\n",
                            lastReport, ax ? "✓" : "✗",
                            inputAccess == 0 ? "✓" : (inputAccess == 1 ? "✗拒绝" : "?未知"));
                }
            }
            logline("\n轮询结束: 辅助功能=%s 输入监控=%s\n",
                    AXIsProcessTrusted() ? "✓" : "✗",
                    (pCheckAccess && pCheckAccess(REQ_LISTEN_EVENT) == 0) ? "✓" : "✗");
        }

        // ---------- 开始采集 ----------
        logline("\n---------- 开始采集（12 秒）----------\n");
        g_hidPairs = [NSMutableDictionary dictionary];

        IOHIDManagerRef mgr = IOHIDManagerCreate(kCFAllocatorDefault, kIOHIDOptionsTypeNone);
        IOHIDManagerSetDeviceMatching(mgr, NULL);
        IOHIDManagerRegisterInputValueCallback(mgr, hid_value_cb, NULL);
        IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
        IOReturn openRes = IOHIDManagerOpen(mgr, kIOHIDOptionsTypeNone);
        logline("后端A IOHIDManagerOpen -> 0x%x %s\n", (unsigned)openRes, openRes == 0 ? "✓" : "✗");

        HIDEvtClient client = NULL;
        if (pClientCreateWithType) client = pClientCreateWithType(kCFAllocatorDefault, 1, NULL);
        if (!client && pClientCreate) client = pClientCreate(kCFAllocatorDefault);
        if (client && pRegisterEventCB && pSchedule) {
            pRegisterEventCB(client, evt_cb, NULL, NULL);
            pSchedule(client, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
            logline("后端B IOHIDEventSystemClient -> ✓ 已调度\n");
        } else {
            logline("后端B IOHIDEventSystemClient -> ✗ 创建失败\n");
        }

        logline("\n>>> 接下来 %d 秒：请反复做 ①单指画圈 ②四指下滑/上滑 ③三指轻点 <<<\n", g_captureSecs);
        fflush(g_report);
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:g_captureSecs]];

        if (client && pUnschedule) pUnschedule(client, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
        IOHIDManagerClose(mgr, kIOHIDOptionsTypeNone);

        // ---------- 结果 ----------
        logline("\n---------- 后端 A 结果 ----------\n");
        logline("输入值总数: %ld  Digitizer(page0x0D)值: %ld\n", g_hidValues, g_hidDigitizerValues);
        for (NSString *k in [g_hidPairs.allKeys sortedArrayUsingSelector:@selector(compare:)])
            logline("    %s ×%d\n", [k UTF8String], [g_hidPairs[k] intValue]);

        logline("\n---------- 后端 B 结果 ----------\n");
        logline("事件总数: %ld\n", g_totalEvents);
        logline("类型统计: ");
        for (int i = 0; i < 256; i++) if (g_evtTypeCount[i]) logline("%d×%d  ", i, g_evtTypeCount[i]);
        logline("\nDigitizer(11) 事件: %d  最大手指数: %d\n", g_digEvents, g_maxChildren);

        logline("\n========== 结论 ==========\n");
        if (g_digEvents > 0) {
            logline("✅ 后端B可用：%d 个 digitizer 事件，最多 %d 指。\n", g_digEvents, g_maxChildren);
            logline("   上面的字段 dump 可用于确定 X/Y 字段偏移。\n");
        } else if (g_hidDigitizerValues > 0) {
            logline("✅ 后端A可用：%ld 个 digitizer 元素值。\n", g_hidDigitizerValues);
        } else if (g_totalEvents > 0) {
            logline("△ 后端B有事件(%ld)但无 digitizer，触摸板原始触点未通过该接口暴露。\n", g_totalEvents);
        } else if (g_hidValues > 0) {
            logline("△ 后端A仅指针数据(%ld)，无原始触点。\n", g_hidValues);
        } else {
            logline("❌ 两后端均无数据。若权限已全部授权，则说明该 macOS 版本封锁了原始触摸读取。\n");
        }
        logline("\n===== 报告结束 =====\n");
        fclose(g_report);
        [[NSWorkspace sharedWorkspace] openFile:reportPath];
    }
    return 0;
}
