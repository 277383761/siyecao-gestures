// TrackpadGestures — 菜单栏触摸板手势工具
// 四指下滑 → ⌘W；三指轻点 → 鼠标中键。规则全部来自可编辑的 config.json。
#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>
#import <unistd.h>
#import "MultitouchSupport.h"
#import "TGConfig.h"
#import "TGGestureRecognizer.h"
#import "TGActions.h"
#import "TGPanelController.h"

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

static void TGContactFrameCallback(MTDeviceRef device, MTTouch touches[], int numTouches,
                                   double timestamp, int frame) {
    if (!gEnabled || !gRecognizer) return;
    @autoreleasepool {
        [gRecognizer processTouches:touches count:numTouches timestamp:timestamp];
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
@property (nonatomic, strong) TGPanelController *panel;
@property (nonatomic, strong) NSPopover *popover;
@property (nonatomic, strong) NSMenuItem *dockItem;
@property (nonatomic, strong) NSWindowController *panelWindowController;
@end

@implementation TGAppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    self.config = [TGConfig loadOrCreateDefault];
    TGLog(@"配置文件: %@ (共 %lu 条规则, invertY=%d)",
          self.config.path, (unsigned long)self.config.rules.count, self.config.invertY);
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

    [self ensureInputMonitoringTap];
    [self startMultitouch];

    self.retryTimer = [NSTimer scheduledTimerWithTimeInterval:2.0 target:self
                                                     selector:@selector(retryTick:) userInfo:nil repeats:YES];
}

- (void)buildRecognizer {
    __weak typeof(self) weakSelf = self;
    gRecognizer = [[TGGestureRecognizer alloc] initWithRules:self.config.rules invertY:self.config.invertY];
    gRecognizer.logDetections = self.config.logDetections;
    gRecognizer.onLog = ^(NSString *line) { TGLog(@"[识别] %@", line); };
    gRecognizer.onTrigger = ^(TGRule *rule, NSString *detail) {
        dispatch_async(dispatch_get_main_queue(), ^{
            BOOL dryRun = getenv("TG_DRY_RUN") != NULL;
            if (!dryRun) TGPerformAction(rule);
            TGLog(@"[%@触发] %@ (%@) → %@", dryRun ? @"DRY " : @"", rule.name, detail, rule.description);
            [weakSelf flashStatus];
        });
    };
    gRecognizer.onRecorded = ^(int fingers, NSString *type, NSString *direction, double dur, double mv) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf.panel didRecordFingers:fingers type:type direction:direction];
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
        [[NSWorkspace sharedWorkspace] openFile:weakSelf.config.path];
    };
    return panel;
}

// 菜单栏图标不可见时（被挤掉/被刘海遮住），用独立窗口展示面板
- (void)showPanelWindow {
    TGPanelController *panel = [self makePanel];
    panel.config = self.config;
    panel.preferredContentSize = NSMakeSize(340, 420);

    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 340, 420)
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

    NSMenuItem *editGestures = [[NSMenuItem alloc] initWithTitle:@"修改手势" action:@selector(showGesturePanel:) keyEquivalent:@""];
    editGestures.target = self;
    [menu addItem:editGestures];

    NSMenuItem *openFolder = [[NSMenuItem alloc] initWithTitle:@"打开配置文件夹" action:@selector(openConfigFolder:) keyEquivalent:@""];
    openFolder.target = self;
    [menu addItem:openFolder];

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
    [self startMultitouch];
    if (!TGAccessibilityGranted()) {
        [self updateStatus:@"⚠️ 需在 系统设置→隐私与安全性→辅助功能 中授权"];
    }
}

- (void)didWake:(NSNotification *)n {
    TGLog(@"系统唤醒，重启触摸板监听");
    [self stopMultitouch];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self startMultitouch];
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
    [[NSWorkspace sharedWorkspace] openFile:[self.config.path stringByDeletingLastPathComponent]];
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
    [[NSWorkspace sharedWorkspace] openFile:LogPath()];
}

- (void)quit:(id)sender {
    [NSApp terminate:nil];
}

- (void)applicationWillTerminate:(NSNotification *)note {
    [self stopMultitouch];
}

@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        TGAppDelegate *delegate = [TGAppDelegate new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
