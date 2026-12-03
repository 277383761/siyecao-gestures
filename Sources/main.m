// TrackpadGestures — 菜单栏触摸板手势工具
// 四指下滑 → ⌘W；三指轻点 → 鼠标中键。规则全部来自可编辑的 config.json。
#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <unistd.h>
#import <fcntl.h>
#import <sys/file.h>
#import <errno.h>
#import <string.h>
#import "MultitouchSupport.h"
#import "TGConfig.h"
#import "TGGestureRecognizer.h"
#import "TGActions.h"
#import "TGPanelController.h"
#import "TGAppContext.h"
#import "TGRuleEditorController.h"

#pragma mark - 日志

static NSString *LogPath(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Logs/TrackpadGestures.log"];
}

static void TGLog(NSString *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSString *line = [NSString stringWithFormat:@"[%@] %@\n", [NSDate date], msg];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:LogPath()];
    if (!fh) {
        [[NSFileManager defaultManager] createFileAtPath:LogPath() contents:nil attributes:nil];
        fh = [NSFileHandle fileHandleForWritingAtPath:LogPath()];
    }
    if (fh) {
        [fh seekToEndOfFile];
        [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
        [fh closeFile];
    }
    NSLog(@"%@", msg);
}

#pragma mark - 单实例

static NSString *const TGShowPanelNotification = @"com.local.trackpadgestures.showPanel";
static int gSingleInstanceFD = -1;

static BOOL TGAcquireSingleInstanceLock(void) {
    NSString *dir = [NSHomeDirectory() stringByAppendingPathComponent:
                     @"Library/Application Support/TrackpadGestures"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    NSString *path = [dir stringByAppendingPathComponent:@"app.lock"];
    int fd = open(path.fileSystemRepresentation, O_CREAT | O_RDWR, 0600);
    if (fd < 0) {
        TGLog(@"单实例锁文件无法打开: %s", strerror(errno));
        return YES;   // 锁不可用时不要阻止启动
    }
    if (flock(fd, LOCK_EX | LOCK_NB) != 0) {
        BOOL held = (errno == EWOULDBLOCK || errno == EAGAIN);
        close(fd);
        if (held) return NO;
        TGLog(@"单实例锁获取失败: %s", strerror(errno));
        return YES;
    }
    gSingleInstanceFD = fd;   // 持有到进程退出，系统自动释放
    return YES;
}

static void TGNotifyExistingInstance(void) {
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName:TGShowPanelNotification
                      object:nil
                    userInfo:nil
          deliverImmediately:YES];
}

#pragma mark - 开机自启动（LaunchAgent）

static NSString *TGLoginItemLabel(void) { return @"com.local.trackpadgestures"; }

static NSString *TGLoginItemPlistPath(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:
            @"Library/LaunchAgents/com.local.trackpadgestures.plist"];
}

static void TGRunLaunchctl(NSArray<NSString *> *args) {
    NSTask *t = [NSTask new];
    t.launchPath = @"/bin/launchctl";
    t.arguments = args;
    t.standardOutput = [NSFileHandle fileHandleWithNullDevice];
    t.standardError = [NSFileHandle fileHandleWithNullDevice];
    @try { [t launch]; [t waitUntilExit]; } @catch (NSException *e) { TGLog(@"launchctl 执行失败: %@", e); }
}

#pragma mark - 触摸源

static TGGestureRecognizer *gRecognizer = nil;
static BOOL gEnabled = YES;

// 最近一次收到触摸帧的时间：用于判断监听是否已失效（蓝牙触控板休眠重连后旧句柄会静默失效）
static double gLastFrameTs = 0;

static NSString *TGSelfBundleID(void) {
    return [[NSBundle mainBundle] bundleIdentifier] ?: @"com.local.trackpadgestures";
}

static BOOL TGSnapshotView(NSView *view, NSString *path) {
    if (!view) return NO;
    [view layoutSubtreeIfNeeded];
    [view displayIfNeeded];
    NSBitmapImageRep *rep = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    if (!rep) return NO;
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:rep];
    NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    return [png writeToFile:path atomically:YES];
}

static void TGContactFrameCallback(MTDeviceRef device, MTTouch touches[], int numTouches,
                                   double timestamp, int frame) {
    TGGestureRecognizer *recognizer = gRecognizer;   // 局部强引用，避免重载规则时被释放
    if (!gEnabled || !recognizer) return;
    gLastFrameTs = CFAbsoluteTimeGetCurrent();
    @autoreleasepool {
        [recognizer processTouches:touches count:numTouches timestamp:timestamp];
    }
}

@interface TGAppDelegate : NSObject <NSApplicationDelegate>
@property (nonatomic, strong) NSStatusItem *statusItem;
@property (nonatomic, strong) TGConfig *config;
@property (nonatomic, strong) NSTimer *retryTimer;
@property (nonatomic, assign) MTDeviceRef device;
@property (nonatomic, assign) BOOL mtsRunning;
@property (nonatomic, assign) CFMachPortRef eventTap;
@property (nonatomic, assign) BOOL inputMonitoringReady;
@property (nonatomic, strong) NSMenuItem *toggleItem;
@property (nonatomic, strong) NSMenuItem *loginItem;
@property (nonatomic, strong) NSMenuItem *statusLine;
@property (nonatomic, strong) NSMenuItem *icloudSyncItem;
@property (nonatomic, strong) TGPanelController *panel;
@property (nonatomic, strong) NSPopover *popover;
@property (nonatomic, strong) NSMenuItem *dockItem;
@property (nonatomic, strong) NSWindowController *panelWindowController;
@property (nonatomic, strong) TGAppContext *lastExternalApp;
@property (nonatomic, strong) NSTimer *tickTimer;
@end

@interface TGAppDelegate ()
- (BOOL)renderUIIfRequested;
- (nullable TGAppContext *)contextForRunningApplication:(nullable NSRunningApplication *)app;
- (nullable TGAppContext *)currentAppContext;
- (void)appDidActivate:(NSNotification *)note;
- (void)tick:(NSTimer *)timer;
- (void)showPanelFromAnotherInstance:(NSNotification *)note;
@end

@implementation TGAppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    if ([self renderUIIfRequested]) return;

    self.config = [TGConfig loadOrCreateDefault];
    TGLog(@"配置文件: %@ (共 %lu 条规则, invertY=%d)",
          self.config.path, (unsigned long)self.config.rules.count, self.config.invertY);
    self.config.syncToICloud = [self icloudSyncEnabled];
    [self reconcileICloudOnStartup];   // 自动同步开启时：启动时对齐 iCloud 副本
    self.lastExternalApp = [self contextForRunningApplication:[NSWorkspace sharedWorkspace].frontmostApplication];
    [self buildRecognizer];
    [self setupStatusItem];
    [self applyDockPolicy];

    // 首次运行自动注册开机自启动（之后以菜单开关为准）
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (![ud boolForKey:@"didSetupLoginItem"]) {
        [self setLoginItemEnabled:YES];
        [ud setBool:YES forKey:@"didSetupLoginItem"];
    }

    // 权限：辅助功能（用于发送合成事件）
    if (!TGAccessibilityGranted()) {
        TGLog(@"辅助功能未授权，已请求。请到 系统设置→隐私与安全性→辅助功能 中打开本程序。");
        TGRequestAccessibility();
    } else {
        TGLog(@"辅助功能已授权");
    }

    [[NSWorkspace sharedWorkspace].notificationCenter addObserver:self
                                                         selector:@selector(didWake:)
                                                             name:NSWorkspaceDidWakeNotification object:nil];
    // 显示器休眠/唤醒（Mac 不休眠、只关屏时也常见）：蓝牙触控板会断连重连
    [[NSWorkspace sharedWorkspace].notificationCenter addObserver:self
                                                         selector:@selector(screensDidWake:)
                                                             name:NSWorkspaceScreensDidWakeNotification object:nil];
    [[NSWorkspace sharedWorkspace].notificationCenter addObserver:self
                                                         selector:@selector(appDidActivate:)
                                                             name:NSWorkspaceDidActivateApplicationNotification
                                                           object:nil];
    [[NSDistributedNotificationCenter defaultCenter] addObserver:self
                                                        selector:@selector(showPanelFromAnotherInstance:)
                                                            name:TGShowPanelNotification
                                                          object:nil];

    [self ensureInputMonitoringTap];
    [self startMultitouch];

    self.retryTimer = [NSTimer scheduledTimerWithTimeInterval:2.0 target:self
                                                     selector:@selector(retryTick:) userInfo:nil repeats:YES];
    // 每 50ms 结算一次「待定单击」，保证没有新触摸帧时双击判定也能按时结束
    self.tickTimer = [NSTimer scheduledTimerWithTimeInterval:0.05 target:self
                                                     selector:@selector(tick:) userInfo:nil repeats:YES];
}

#pragma mark - 前台应用

- (nullable TGAppContext *)contextForRunningApplication:(nullable NSRunningApplication *)app {
    if (!app) return nil;
    if (app.bundleIdentifier.length == 0 && app.localizedName.length == 0) return nil;
    TGAppContext *ctx = [TGAppContext contextWithBundleID:app.bundleIdentifier
                                                     name:app.localizedName];
    ctx.executable = app.executableURL.lastPathComponent;
    ctx.path = app.bundleURL.path;
    return ctx;
}

// 手势作用于「最后一个非本程序的前台应用」——打开面板/编辑器时不会把目标变成自己
- (nullable TGAppContext *)currentAppContext {
    NSRunningApplication *front = [NSWorkspace sharedWorkspace].frontmostApplication;
    if (front && ![front.bundleIdentifier isEqualToString:TGSelfBundleID()]) {
        TGAppContext *ctx = [self contextForRunningApplication:front];
        if (ctx) self.lastExternalApp = ctx;
    }
    return self.lastExternalApp;
}

- (void)appDidActivate:(NSNotification *)note {
    NSRunningApplication *app = note.userInfo[NSWorkspaceApplicationKey];
    if (!app) return;
    if ([app.bundleIdentifier isEqualToString:TGSelfBundleID()]) return;
    TGAppContext *ctx = [self contextForRunningApplication:app];
    if (!ctx) return;
    self.lastExternalApp = ctx;
    if (gRecognizer) gRecognizer.appContext = ctx;
    TGLog(@"前台应用: %@ (%@)", ctx.displayName, ctx.bundleID ?: @"?");
}

- (void)tick:(NSTimer *)timer {
    if (gRecognizer) [gRecognizer tick:[NSProcessInfo processInfo].systemUptime];
}

#pragma mark - UI 渲染调试（TG_RENDER_UI=/tmp/xxx）

- (BOOL)renderUIIfRequested {
    NSString *prefix = [NSProcessInfo processInfo].environment[@"TG_RENDER_UI"];
    if (prefix.length == 0) return NO;

    self.config = [TGConfig loadOrCreateDefault];
    TGAppContext *safari = [TGAppContext contextWithBundleID:@"com.apple.Safari" name:@"Safari"];

    TGPanelController *panel = [[TGPanelController alloc] init];
    panel.config = self.config;
    panel.currentAppProvider = ^{ return safari; };
    NSWindow *panelWindow = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 360, 520)
                                                       styleMask:NSWindowStyleMaskTitled
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
    panelWindow.title = @"四叶草手势";
    panelWindow.contentViewController = panel;
    [panelWindow setContentSize:NSMakeSize(360, 520)];
    [panelWindow orderFront:nil];

    TGRule *rule = self.config.rules.firstObject;
    if (!rule) {
        rule = [TGRule ruleFromDictionary:@{
            @"name": @"Safari · 四指轻点 → 新建标签页", @"type": @"tap", @"fingers": @4,
            @"scope": @"include", @"apps": @[@"com.apple.Safari"],
            @"modifiers": @[@"alt"],
            @"action": @{ @"kind": @"key", @"key": @"t", @"modifiers": @[@"cmd"] }
        }];
    }
    TGRuleEditorController *editor = [[TGRuleEditorController alloc] initWithRule:rule];
    editor.currentApp = safari;
    [editor showWindow:nil];

    TGRule *edgeRule = [TGRule ruleFromDictionary:@{
        @"name": @"浏览器 · 右边起手左滑 → 后退", @"type": @"edgeSwipe", @"fingers": @4,
        @"edge": @"right", @"edgeSize": @0.10, @"direction": @"left",
        @"scope": @"include", @"apps": @[@"com.apple.Safari", @"com.google.Chrome"],
        @"modifiers": @[@"alt"],
        @"action": @{ @"kind": @"key", @"key": @"[", @"modifiers": @[@"cmd"] }
    }];
    TGRuleEditorController *edgeEditor = [[TGRuleEditorController alloc] initWithRule:edgeRule];
    edgeEditor.currentApp = safari;
    [edgeEditor showWindow:nil];

    TGRuleEditorController *newEditor = [[TGRuleEditorController alloc] initWithRule:nil];
    newEditor.currentApp = safari;
    [newEditor showWindow:nil];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        BOOL a = TGSnapshotView(panel.view, [prefix stringByAppendingString:@"-panel.png"]);
        BOOL b = TGSnapshotView(editor.window.contentView, [prefix stringByAppendingString:@"-editor.png"]);
        BOOL c = TGSnapshotView(edgeEditor.window.contentView, [prefix stringByAppendingString:@"-editor-edge.png"]);
        BOOL d = TGSnapshotView(newEditor.window.contentView, [prefix stringByAppendingString:@"-editor-new.png"]);
        TGLog(@"UI 渲染: panel=%d editor=%d edge=%d new=%d", a, b, c, d);
        (void)panelWindow;
        [NSApp terminate:nil];
    });
    return YES;
}

- (void)buildRecognizer {
    __weak typeof(self) weakSelf = self;
    if (!gRecognizer) {
        gRecognizer = [[TGGestureRecognizer alloc] initWithRules:self.config.rules invertY:self.config.invertY];
    } else {
        // 复用同一个识别器：规则热更新时不会与触摸回调线程发生对象释放竞争
        gRecognizer.rules = self.config.rules;
        gRecognizer.invertY = self.config.invertY;
        [gRecognizer reset];
    }
    gRecognizer.logDetections = self.config.logDetections;
    gRecognizer.appContext = [self currentAppContext];
    gRecognizer.onLog = ^(NSString *line) { TGLog(@"[识别] %@", line); };
    gRecognizer.onTrigger = ^(TGRule *rule, NSString *detail) {
        dispatch_async(dispatch_get_main_queue(), ^{
            BOOL dryRun = getenv("TG_DRY_RUN") != NULL;
            if (!dryRun) TGPerformAction(rule);
            TGLog(@"[%@触发] %@ (%@) → %@", dryRun ? @"DRY " : @"", rule.name, detail, rule.actionSummary);
            [weakSelf flashStatus];
        });
    };
    gRecognizer.onRecorded = ^(int fingers, NSString *type, NSString *direction, NSString *edge,
                               double dur, double mv) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf.panel didRecordFingers:fingers type:type direction:direction edge:edge];
        });
    };
}

#pragma mark - 手势面板

- (void)showGesturePanel:(id)sender {
    if (!self.statusItem.button.window) {
        [self showPanelWindow];
        return;
    }
    if (!self.panel) {
        self.panel = [self makePanel];
        self.popover = [NSPopover new];
        self.popover.contentViewController = self.panel;
        self.popover.behavior = NSPopoverBehaviorTransient;
    }
    self.panel.config = self.config;
    self.panel.preferredContentSize = NSMakeSize(360, 520);
    [self.panel reloadRules];
    [self.popover showRelativeToRect:self.statusItem.button.bounds
                              ofView:self.statusItem.button
                       preferredEdge:NSRectEdgeMinY];
}

- (TGPanelController *)makePanel {
    __weak typeof(self) weakSelf = self;
    TGPanelController *panel = [[TGPanelController alloc] init];
    panel.onRulesChanged = ^{
        [weakSelf buildRecognizer];
        [weakSelf updateStatus:@"✅ 手势已更新"];
    };
    panel.onRecordingChanged = ^(BOOL recording) {
        if (gRecognizer) gRecognizer.recordingMode = recording;
        TGLog(recording ? @"进入手势录制模式" : @"退出手势录制模式");
    };
    panel.onConfigFileRequested = ^{
        [[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:weakSelf.config.path]];
    };
    panel.currentAppProvider = ^TGAppContext *(void) {
        return [weakSelf currentAppContext];
    };
    return panel;
}

// 菜单栏图标不可见时（被挤掉/被刘海遮住），用独立窗口展示面板
- (void)showPanelWindow {
    if (self.panelWindowController && self.panelWindowController.window.isVisible) {
        [NSApp activateIgnoringOtherApps:YES];
        [self.panelWindowController.window makeKeyAndOrderFront:nil];
        return;
    }
    TGPanelController *panel = [self makePanel];
    panel.config = self.config;
    panel.preferredContentSize = NSMakeSize(360, 520);

    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 360, 520)
                                             styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
                                               backing:NSBackingStoreBuffered
                                                 defer:NO];
    w.title = @"四叶草手势";
    w.contentViewController = panel;
    w.releasedWhenClosed = NO;
    [w center];

    self.panelWindowController = [[NSWindowController alloc] initWithWindow:w];
    [self.panelWindowController showWindow:nil];
    [NSApp activateIgnoringOtherApps:YES];
    TGLog(@"菜单栏图标不可见，改用窗口展示面板");
}

- (BOOL)dockIconEnabled {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud objectForKey:@"showInDock"] == nil) return NO;   // 默认不显示 Dock 图标，只要菜单栏
    return [ud boolForKey:@"showInDock"];
}

- (void)applyDockPolicy {
    BOOL show = [self dockIconEnabled];
    [NSApp setActivationPolicy:show ? NSApplicationActivationPolicyRegular
                                   : NSApplicationActivationPolicyAccessory];
    self.dockItem.state = show ? NSControlStateValueOn : NSControlStateValueOff;
}

- (void)toggleDock:(NSMenuItem *)item {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setBool:![self dockIconEnabled] forKey:@"showInDock"];
    [self applyDockPolicy];
}

- (void)showPanelFromAnotherInstance:(NSNotification *)note {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self showPanelWindow];
    });
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    // 从访达/Dock 再次打开时，直接给一个独立窗口，保证一定能看到界面
    [self showPanelWindow];
    return YES;
}

- (void)setupStatusItem {
    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    NSImage *img = [NSImage imageWithSystemSymbolName:@"hand.tap" accessibilityDescription:@"四叶草手势"];
    if (img) {
        img.template = YES;
        self.statusItem.button.image = img;
    } else {
        self.statusItem.button.title = @"TG";
    }

    NSMenu *menu = [[NSMenu alloc] init];
    self.statusLine = [[NSMenuItem alloc] initWithTitle:@"正在启动…" action:nil keyEquivalent:@""];
    self.statusLine.enabled = NO;
    [menu addItem:self.statusLine];
    [menu addItem:[NSMenuItem separatorItem]];

    self.toggleItem = [[NSMenuItem alloc] initWithTitle:@"启用手势" action:@selector(toggleEnabled:) keyEquivalent:@""];
    self.toggleItem.target = self;
    self.toggleItem.state = NSControlStateValueOn;
    [menu addItem:self.toggleItem];

    NSMenuItem *reload = [[NSMenuItem alloc] initWithTitle:@"重新加载配置" action:@selector(reloadConfig:) keyEquivalent:@""];
    reload.target = self;
    [menu addItem:reload];

    NSMenuItem *reconnect = [[NSMenuItem alloc] initWithTitle:@"重新连接触摸板" action:@selector(reconnectMultitouch:) keyEquivalent:@""];
    reconnect.target = self;
    [menu addItem:reconnect];

    NSMenuItem *editGestures = [[NSMenuItem alloc] initWithTitle:@"修改手势" action:@selector(showGesturePanel:) keyEquivalent:@""];
    editGestures.target = self;
    [menu addItem:editGestures];

    NSMenuItem *openFolder = [[NSMenuItem alloc] initWithTitle:@"打开配置文件夹" action:@selector(openConfigFolder:) keyEquivalent:@""];
    openFolder.target = self;
    [menu addItem:openFolder];

    NSMenuItem *exportItem = [[NSMenuItem alloc] initWithTitle:@"导出配置…" action:@selector(exportConfig:) keyEquivalent:@""];
    exportItem.target = self;
    [menu addItem:exportItem];

    NSMenuItem *importItem = [[NSMenuItem alloc] initWithTitle:@"导入配置…" action:@selector(importConfig:) keyEquivalent:@""];
    importItem.target = self;
    [menu addItem:importItem];

    NSMenu *icloudMenu = [[NSMenu alloc] initWithTitle:@"iCloud 同步"];
    self.icloudSyncItem = [[NSMenuItem alloc] initWithTitle:@"自动同步（保存时上传）" action:@selector(toggleICloudSync:) keyEquivalent:@""];
    self.icloudSyncItem.target = self;
    self.icloudSyncItem.state = [self icloudSyncEnabled] ? NSControlStateValueOn : NSControlStateValueOff;
    [icloudMenu addItem:self.icloudSyncItem];
    [icloudMenu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *icloudUp = [[NSMenuItem alloc] initWithTitle:@"上传当前配置到 iCloud" action:@selector(uploadConfigToICloud:) keyEquivalent:@""];
    icloudUp.target = self;
    [icloudMenu addItem:icloudUp];
    NSMenuItem *icloudDown = [[NSMenuItem alloc] initWithTitle:@"从 iCloud 恢复配置…" action:@selector(downloadConfigFromICloud:) keyEquivalent:@""];
    icloudDown.target = self;
    [icloudMenu addItem:icloudDown];
    NSMenuItem *icloudItem = [[NSMenuItem alloc] initWithTitle:@"iCloud 同步" action:nil keyEquivalent:@""];
    icloudItem.submenu = icloudMenu;
    [menu addItem:icloudItem];

    self.loginItem = [[NSMenuItem alloc] initWithTitle:@"开机自启动" action:@selector(toggleLoginItem:) keyEquivalent:@""];
    self.loginItem.target = self;
    self.loginItem.state = [self loginItemEnabled] ? NSControlStateValueOn : NSControlStateValueOff;
    [menu addItem:self.loginItem];

    self.dockItem = [[NSMenuItem alloc] initWithTitle:@"在程序坞显示图标" action:@selector(toggleDock:) keyEquivalent:@""];
    self.dockItem.target = self;
    self.dockItem.state = [self dockIconEnabled] ? NSControlStateValueOn : NSControlStateValueOff;
    [menu addItem:self.dockItem];

    NSMenuItem *openLog = [[NSMenuItem alloc] initWithTitle:@"打开日志" action:@selector(openLog:) keyEquivalent:@""];
    openLog.target = self;
    [menu addItem:openLog];

    [menu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *quit = [[NSMenuItem alloc] initWithTitle:@"退出" action:@selector(quit:) keyEquivalent:@"q"];
    quit.target = self;
    [menu addItem:quit];

    self.statusItem.menu = menu;
}

static CGEventRef TGEventTapPassthrough(CGEventTapProxy proxy, CGEventType type,
                                       CGEventRef event, void *refcon) {
    return event;
}

- (void)ensureInputMonitoringTap {
    if (self.eventTap) { self.inputMonitoringReady = YES; return; }
    CFMachPortRef tap = CGEventTapCreate(kCGHIDEventTap, kCGHeadInsertEventTap, kCGEventTapOptionListenOnly,
                                         CGEventMaskBit(kCGEventFlagsChanged) | CGEventMaskBit(kCGEventKeyDown),
                                         TGEventTapPassthrough, NULL);
    if (tap) {
        self.eventTap = tap;
        self.inputMonitoringReady = YES;
        TGLog(@"输入监控已就绪");
    } else {
        self.inputMonitoringReady = NO;
    }
}

- (BOOL)startMultitouch {
    if (self.mtsRunning) return YES;
    if (!MTDeviceIsAvailable()) {
        [self updateStatus:@"⚠️ 触摸板不可用"];
        return NO;
    }
    MTDeviceRef dev = MTDeviceCreateDefault();
    if (!dev) {
        [self updateStatus:@"⚠️ 无法创建设备"];
        return NO;
    }
    MTRegisterContactFrameCallback(dev, TGContactFrameCallback);
    int rc = MTDeviceStart(dev, 0);
    if (rc != 0) {
        MTDeviceRelease(dev);
        [self updateStatus:(self.inputMonitoringReady ? @"⚠️ 启动失败" : @"⚠️ 等待输入监控授权")];
        return NO;
    }
    self.device = dev;
    self.mtsRunning = YES;
    gLastFrameTs = CFAbsoluteTimeGetCurrent();
    TGLog(@"触摸板监听已启动 (device=%p)", dev);
    [self updateStatus:@"✅ 手势已启用"];
    return YES;
}

- (void)stopMultitouch {
    if (!self.mtsRunning || !self.device) return;
    MTUnregisterContactFrameCallback(self.device, TGContactFrameCallback);
    MTDeviceStop(self.device);
    MTDeviceRelease(self.device);
    self.device = NULL;
    self.mtsRunning = NO;
}

- (void)retryTick:(NSTimer *)t {
    [self ensureInputMonitoringTap];
    [self restartMultitouchIfStalled];
    [self startMultitouch];
    if (gRecognizer) gRecognizer.appContext = [self currentAppContext];
    if (!TGAccessibilityGranted()) {
        [self updateStatus:@"⚠️ 需在 系统设置→隐私与安全性→辅助功能 中授权"];
    }
}

// 健康检查：设备还在监听、但长时间收不到需要触摸帧，而系统仍在被使用 → 重启监听。
// 典型场景：蓝牙妙控板休眠/重连或显示器休眠唤醒后，旧设备句柄静默失效。
- (void)restartMultitouchIfStalled {
    if (!self.mtsRunning) return;
    double now = CFAbsoluteTimeGetCurrent();
    if (gLastFrameTs <= 0) { gLastFrameTs = now; return; }
    double silence = now - gLastFrameTs;
    if (silence < 300) return;
    double idle = CGEventSourceSecondsSinceLastEventType(kCGEventSourceStateHIDSystemState,
                                                        kCGAnyInputEventType);
    if (idle >= 20) return;   // 人不在用电脑，静默属正常
    TGLog(@"触摸板 %.0f 秒没有触摸帧且系统活跃，判定监听失效，重新连接", silence);
    [self restartMultitouch:@"长时间无触摸数据"];
}

- (void)restartMultitouch:(NSString *)reason {
    TGLog(@"重启触摸板监听：%@", reason);
    [self stopMultitouch];
    gLastFrameTs = CFAbsoluteTimeGetCurrent();
    if ([self startMultitouch]) {
        TGLog(@"触摸板监听已恢复");
    } else {
        TGLog(@"触摸板暂时不可用，将自动重试");
    }
    if (gRecognizer) {
        [gRecognizer reset];
        gRecognizer.appContext = [self currentAppContext];
    }
}

- (void)reconnectMultitouch:(id)sender {
    [self restartMultitouch:@"手动重新连接"];
}

// 显示器休眠会让蓝牙触控板断开，唤醒后设备句柄已变，必须重新注册
- (void)screensDidWake:(NSNotification *)n {
    TGLog(@"屏幕唤醒，稍后重新注册触摸板监听");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self restartMultitouch:@"屏幕唤醒"];
    });
}

- (void)didWake:(NSNotification *)n {
    TGLog(@"系统唤醒，重启触摸板监听");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self restartMultitouch:@"系统唤醒"];
    });
}

- (void)updateStatus:(NSString *)text {
    self.statusLine.title = text;
    self.statusItem.button.toolTip = text;
}

- (void)flashStatus {
    NSImage *img = self.statusItem.button.image;
    if (!img) return;
    self.statusItem.button.appearsDisabled = NO;
    // 短暂的图标高亮，作为触发反馈
    self.statusItem.button.highlighted = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self.statusItem.button.highlighted = NO;
    });
}

#pragma mark - 菜单动作

- (void)toggleEnabled:(NSMenuItem *)item {
    gEnabled = !gEnabled;
    item.state = gEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    gLastFrameTs = CFAbsoluteTimeGetCurrent();
    [gRecognizer reset];
    [self updateStatus:(gEnabled ? @"✅ 手势已启用" : @"⏸ 手势已暂停")];
    TGLog(@"手势%@", gEnabled ? @"启用" : @"暂停");
}

- (void)reloadConfig:(id)sender {
    if ([self.config reload]) {
        [self buildRecognizer];
        TGLog(@"配置已重新加载，共 %lu 条规则", (unsigned long)self.config.rules.count);
        [self updateStatus:@"✅ 配置已重载"];
    } else {
        TGLog(@"配置重载失败");
        [self updateStatus:@"⚠️ 配置有误"];
    }
}

- (void)openConfigFolder:(id)sender {
    [[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:[self.config.path stringByDeletingLastPathComponent]]];
}

- (BOOL)loginItemEnabled {
    return [[NSFileManager defaultManager] fileExistsAtPath:TGLoginItemPlistPath()];
}

- (void)setLoginItemEnabled:(BOOL)enable {
    NSString *path = TGLoginItemPlistPath();
    NSString *domain = [NSString stringWithFormat:@"gui/%d", (int)getuid()];
    NSString *service = [domain stringByAppendingFormat:@"/%@", TGLoginItemLabel()];

    if (enable) {
        [[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent]
                                  withIntermediateDirectories:YES attributes:nil error:NULL];
        NSDictionary *plist = @{
            @"Label": TGLoginItemLabel(),
            @"ProgramArguments": @[@"/usr/bin/open", @"-a", [[NSBundle mainBundle] bundlePath]],
            @"RunAtLoad": @YES,
            @"ProcessType": @"Interactive",
        };
        if (![plist writeToFile:path atomically:YES]) {
            TGLog(@"写入登录项失败: %@", path);
            return;
        }
        TGRunLaunchctl(@[@"bootout", service]);
        TGRunLaunchctl(@[@"bootstrap", domain, path]);
        TGLog(@"已开启开机自启动 → %@", [[NSBundle mainBundle] bundlePath]);
    } else {
        TGRunLaunchctl(@[@"bootout", service]);
        [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
        TGLog(@"已关闭开机自启动");
    }
    self.loginItem.state = enable ? NSControlStateValueOn : NSControlStateValueOff;
}

- (void)toggleLoginItem:(NSMenuItem *)item {
    BOOL enable = ![self loginItemEnabled];
    [self setLoginItemEnabled:enable];
    if ([self loginItemEnabled] == enable) {
        [self updateStatus:(enable ? @"✅ 已开启开机自启动" : @"⏸ 已关闭开机自启动")];
    } else {
        [self updateStatus:@"⚠️ 开机自启动设置失败，查看日志"];
    }
}

- (void)openLog:(id)sender {
    [[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:LogPath()]];
}

#pragma mark - 配置导入导出 / iCloud 同步

- (BOOL)icloudSyncEnabled {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"tgICloudSyncEnabled"];
}

- (void)showMessage:(NSString *)title text:(NSString *)text {
    NSAlert *alert = [NSAlert new];
    alert.messageText = title;
    alert.informativeText = text;
    [alert addButtonWithTitle:@"好"];
    [alert runModal];
}

// 导出配置到用户选的位置
- (void)exportConfig:(id)sender {
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.allowedContentTypes = @[[UTType typeWithIdentifier:@"public.json"]];
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    [df setDateFormat:@"yyyyMMdd-HHmm"];
    panel.nameFieldStringValue = [NSString stringWithFormat:@"四叶草手势配置-%@.json", [df stringFromDate:[NSDate date]]];
    if ([panel runModal] != NSModalResponseOK || !panel.URL) return;
    if ([self.config writeToPath:panel.URL.path]) {
        TGLog(@"配置已导出: %@", panel.URL.path);
        [self updateStatus:@"✅ 配置已导出"];
    } else {
        [self showMessage:@"导出失败" text:@"无法写入所选位置，请检查磁盘与权限。"];
    }
}

// 从用户选的文件导入配置（替换当前全部规则）
- (void)importConfig:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowedContentTypes = @[[UTType typeWithIdentifier:@"public.json"]];
    panel.allowsMultipleSelection = NO;
    panel.canChooseDirectories = NO;
    if ([panel runModal] != NSModalResponseOK || !panel.URL) return;
    [self importConfigFromPath:panel.URL.path askForConfirm:YES];
}

- (void)importConfigFromPath:(NSString *)path askForConfirm:(BOOL)confirm {
    TGConfig *tmp = [[TGConfig alloc] init];
    if (![tmp loadRulesFromPath:path] || tmp.rules.count == 0) {
        [self showMessage:@"导入失败" text:@"这个文件不是有效的四叶草手势配置（JSON 解析失败或没有可用的手势规则）。"];
        return;
    }
    if (confirm) {
        NSAlert *alert = [NSAlert new];
        alert.messageText = @"确认导入？";
        alert.informativeText = [NSString stringWithFormat:
            @"将用导入的 %lu 条规则替换当前的 %lu 条（含生效范围、组合键、动作等）。建议先导出一份当前配置作备份。",
            (unsigned long)tmp.rules.count, (unsigned long)self.config.rules.count];
        [alert addButtonWithTitle:@"导入"];
        [alert addButtonWithTitle:@"取消"];
        if ([alert runModal] != NSAlertFirstButtonReturn) return;
    }
    self.config.invertY = tmp.invertY;
    self.config.logDetections = tmp.logDetections;
    self.config.rules = tmp.rules;
    if (![self.config save]) {
        [self showMessage:@"导入失败" text:@"写入配置文件失败，请检查磁盘与权限。"];
        return;
    }
    [self buildRecognizer];
    self.panel = nil;   // 下次打开面板时重建，列表显示新规则
    TGLog(@"配置已导入: %@（%lu 条规则）", path, (unsigned long)self.config.rules.count);
    [self updateStatus:@"✅ 配置已导入"];
}

// 开启后：每次保存配置同时上传 iCloud 副本；启动时对齐
- (void)toggleICloudSync:(NSMenuItem *)sender {
    BOOL enable = ![self icloudSyncEnabled];
    if (enable) {
        NSString *path = [TGConfig icloudConfigPath];
        if (!path) {
            [self showMessage:@"iCloud Drive 不可用"
                         text:@"未检测到 iCloud Drive。请先在 系统设置→Apple ID→iCloud 中登录并开启 iCloud Drive，再重试。"];
            return;
        }
    }
    [[NSUserDefaults standardUserDefaults] setBool:enable forKey:@"tgICloudSyncEnabled"];
    self.config.syncToICloud = enable;
    sender.state = enable ? NSControlStateValueOn : NSControlStateValueOff;
    if (enable) {
        [self uploadConfigToICloud:nil];
        TGLog(@"已开启 iCloud 自动同步");
    } else {
        TGLog(@"已关闭 iCloud 自动同步");
    }
}

- (void)uploadConfigToICloud:(id)sender {
    NSString *path = [TGConfig icloudConfigPath];
    if (!path) {
        [self showMessage:@"iCloud Drive 不可用"
                     text:@"未检测到 iCloud Drive。请先在 系统设置→Apple ID→iCloud 中登录并开启 iCloud Drive。"];
        return;
    }
    if (![self.config writeToPath:path]) {
        [self showMessage:@"上传失败" text:@"无法写入 iCloud Drive，请检查 iCloud 空间与权限。"];
        return;
    }
    TGLog(@"配置已上传到 iCloud: %@", path);
    [self updateStatus:@"✅ 已上传到 iCloud"];
}

- (void)downloadConfigFromICloud:(id)sender {
    NSString *path = [TGConfig icloudConfigPath];
    if (!path || ![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        [self showMessage:@"没有可恢复的 iCloud 副本"
                     text:@"iCloud 中还没有四叶草手势的配置副本。先点「上传当前配置到 iCloud」。"];
        return;
    }
    [self importConfigFromPath:path askForConfirm:YES];
}

// 启动时对齐 iCloud：内容不同且 iCloud 副本较新 → 采用 iCloud；本地较新 → 上传本地
- (void)reconcileICloudOnStartup {
    if (!self.config.syncToICloud) return;
    NSString *icloud = [TGConfig icloudConfigPath];
    if (!icloud || ![[NSFileManager defaultManager] fileExistsAtPath:icloud]) return;

    NSFileManager *fm = [NSFileManager defaultManager];
    NSData *local = [NSData dataWithContentsOfFile:self.config.path];
    NSData *remote = [NSData dataWithContentsOfFile:icloud];   // 可能触发 iCloud 下载
    if (!remote) { TGLog(@"iCloud 副本读取失败（可能未下载），跳过对齐"); return; }
    if (local && [local isEqualToData:remote]) return;

    NSDate *localDate = [fm attributesOfItemAtPath:self.config.path error:nil].fileModificationDate;
    NSDate *remoteDate = [fm attributesOfItemAtPath:icloud error:nil].fileModificationDate;
    if ([remoteDate compare:localDate] == NSOrderedDescending) {
        TGConfig *tmp = [[TGConfig alloc] init];
        if ([tmp loadRulesFromPath:icloud] && tmp.rules.count > 0) {
            self.config.invertY = tmp.invertY;
            self.config.logDetections = tmp.logDetections;
            self.config.rules = tmp.rules;
            [self.config save];
            TGLog(@"启动时从 iCloud 恢复了较新的配置（%lu 条规则）", (unsigned long)tmp.rules.count);
        }
    } else {
        [self.config writeToPath:icloud];
        TGLog(@"本地配置较新，已上传到 iCloud");
    }
}

- (void)quit:(id)sender {
    [NSApp terminate:nil];
}

- (void)applicationWillTerminate:(NSNotification *)note {
    [self.tickTimer invalidate];
    self.tickTimer = nil;
    [self stopMultitouch];
}

@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        // 只允许一个实例监听触摸板；重复启动时通知已有实例打开面板并退出
        if (getenv("TG_RENDER_UI") == NULL && !TGAcquireSingleInstanceLock()) {
            TGLog(@"检测到已有实例在运行，通知其打开面板后退出");
            TGNotifyExistingInstance();
            usleep(150000);
            return 0;
        }
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        TGAppDelegate *delegate = [TGAppDelegate new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
