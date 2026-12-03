#import "TGPanelController.h"
#import "TGRuleEditorController.h"
#import "TGPresets.h"

@interface TGFlipView : NSView
@end
@implementation TGFlipView
- (BOOL)isFlipped { return YES; }
@end

@interface TGPanelController ()
@property (nonatomic, strong) NSView *listContainer;
@property (nonatomic, strong) NSView *recordContainer;
@property (nonatomic, strong) NSTextField *countLabel;
@property (nonatomic, strong) NSButton *currentAppButton;
@property (nonatomic, strong) NSScrollView *scroll;
@property (nonatomic, strong) TGFlipView *listView;
@property (nonatomic, strong) NSTextField *recStatus;
@property (nonatomic, strong) NSTimer *recordTimer;
@property (nonatomic, assign) BOOL recording;
@property (nonatomic, strong, nullable) TGRuleEditorController *editor;
@end

@implementation TGPanelController

- (void)loadView {
    self.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 360, 520)];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.preferredContentSize = NSMakeSize(360, 520);
    [self buildListContainer];
    [self buildRecordContainer];
    [self reloadRules];
}

#pragma mark - 构建

- (NSTextField *)label:(NSString *)text frame:(NSRect)frame size:(CGFloat)size
                  bold:(BOOL)bold color:(NSColor *)color {
    NSTextField *l = [[NSTextField alloc] initWithFrame:frame];
    l.stringValue = text;
    l.bezeled = NO;
    l.editable = NO;
    l.selectable = NO;
    l.drawsBackground = NO;
    l.font = bold ? [NSFont systemFontOfSize:size weight:NSFontWeightSemibold]
                  : [NSFont systemFontOfSize:size];
    l.textColor = color;
    l.lineBreakMode = NSLineBreakByTruncatingTail;
    return l;
}

- (NSButton *)bottomButton:(NSString *)title action:(SEL)sel x:(CGFloat)x w:(CGFloat)w {
    NSButton *b = [NSButton buttonWithTitle:title target:self action:sel];
    b.bezelStyle = NSBezelStyleRounded;
    b.controlSize = NSControlSizeSmall;
    b.font = [NSFont systemFontOfSize:11];
    b.frame = NSMakeRect(x, 14, w, 30);
    return b;
}

- (void)buildListContainer {
    NSView *c = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 360, 520)];
    self.listContainer = c;

    [c addSubview:[self label:@"手势" frame:NSMakeRect(18, 482, 200, 20) size:16 bold:YES
                        color:NSColor.labelColor]];

    self.countLabel = [self label:@"" frame:NSMakeRect(18, 462, 240, 16) size:11 bold:NO
                            color:NSColor.secondaryLabelColor];
    [c addSubview:self.countLabel];

    self.currentAppButton = [NSButton buttonWithTitle:@"当前应用" target:self
                                               action:@selector(addForCurrentApp:)];
    self.currentAppButton.bezelStyle = NSBezelStyleRounded;
    self.currentAppButton.controlSize = NSControlSizeSmall;
    self.currentAppButton.font = [NSFont systemFontOfSize:11];
    self.currentAppButton.frame = NSMakeRect(16, 428, 328, 28);
    [c addSubview:self.currentAppButton];

    self.listView = [[TGFlipView alloc] initWithFrame:NSMakeRect(0, 0, 360, 360)];
    self.scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 60, 360, 360)];
    self.scroll.drawsBackground = NO;
    self.scroll.hasVerticalScroller = YES;
    self.scroll.autohidesScrollers = YES;
    self.scroll.scrollerStyle = NSScrollerStyleOverlay;
    self.scroll.documentView = self.listView;
    [c addSubview:self.scroll];

    [c addSubview:[self bottomButton:@"＋ 新建" action:@selector(newRule:) x:16 w:92]];
    [c addSubview:[self bottomButton:@"录入手势" action:@selector(startRecording:) x:116 w:92]];
    [c addSubview:[self bottomButton:@"预设" action:@selector(showPresets:) x:216 w:70]];
    [c addSubview:[self bottomButton:@"配置" action:@selector(openConfig:) x:294 w:50]];

    [self.view addSubview:c];
}

- (void)buildRecordContainer {
    NSView *c = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 360, 520)];
    c.hidden = YES;
    self.recordContainer = c;

    [c addSubview:[self label:@"录入手势" frame:NSMakeRect(18, 482, 300, 20) size:16 bold:YES
                        color:NSColor.labelColor]];

    NSTextField *hint = [self label:@"① 在触控板上做一次手势\n② 识别后进入详细设置，可指定应用、组合键与动作"
                              frame:NSMakeRect(18, 436, 324, 40) size:12 bold:NO
                              color:NSColor.secondaryLabelColor];
    hint.maximumNumberOfLines = 2;
    [c addSubview:hint];

    self.recStatus = [self label:@"等待手势…" frame:NSMakeRect(18, 388, 324, 24) size:14 bold:YES
                           color:NSColor.labelColor];
    [c addSubview:self.recStatus];

    NSButton *cancel = [self bottomButton:@"取消" action:@selector(cancelRecording:) x:18 w:100];
    [c addSubview:cancel];

    [self.view addSubview:c];
}

#pragma mark - 列表

- (void)refreshCurrentApp {
    TGAppContext *app = self.currentAppProvider ? self.currentAppProvider() : nil;
    NSString *name = app.displayName ?: @"未知应用";
    NSString *title = [NSString stringWithFormat:@"当前：%@　＋ 为它添加手势", name];
    [self.currentAppButton setTitle:title];
    self.currentAppButton.toolTip = title;
}

- (void)reloadRules {
    if (!self.listView) return;
    for (NSView *v in [self.listView.subviews copy]) [v removeFromSuperview];

    CGFloat rowH = 60;
    NSArray<TGRule *> *rules = self.config.rules ?: @[];
    NSUInteger enabled = 0;
    for (TGRule *r in rules) if (r.enabled) enabled++;
    self.countLabel.stringValue = [NSString stringWithFormat:@"%lu 条已启用 / 共 %lu 条",
                                   (unsigned long)enabled, (unsigned long)rules.count];
    [self refreshCurrentApp];

    if (rules.count == 0) {
        NSTextField *empty = [self label:@"还没有手势。点「新建」「录入手势」或「预设」开始。"
                                   frame:NSMakeRect(18, 24, 324, 18) size:11 bold:NO
                                   color:NSColor.secondaryLabelColor];
        [self.listView addSubview:empty];
    }

    for (NSUInteger i = 0; i < rules.count; i++) {
        TGRule *r = rules[i];
        NSView *row = [[NSView alloc] initWithFrame:NSMakeRect(0, i * rowH, 360, rowH)];

        NSTextField *name = [self label:r.name frame:NSMakeRect(18, 6, 196, 17) size:12 bold:YES
                                  color:NSColor.labelColor];
        name.toolTip = r.name;
        [row addSubview:name];

        NSString *gesture = [NSString stringWithFormat:@"%@ · %@", [r gestureSummary], [r appSummary]];
        NSTextField *sub = [self label:gesture frame:NSMakeRect(18, 22, 196, 15) size:10 bold:NO
                                 color:NSColor.secondaryLabelColor];
        sub.toolTip = gesture;
        [row addSubview:sub];

        NSTextField *action = [self label:[@"→ " stringByAppendingString:[r actionSummary]]
                                     frame:NSMakeRect(18, 39, 196, 15) size:10 bold:NO
                                     color:NSColor.tertiaryLabelColor];
        [row addSubview:action];

        NSSwitch *sw = [[NSSwitch alloc] initWithFrame:NSMakeRect(222, 18, 36, 20)];
        sw.state = r.enabled ? NSControlStateValueOn : NSControlStateValueOff;
        sw.tag = (NSInteger)i;
        sw.target = self;
        sw.action = @selector(toggleRow:);
        [row addSubview:sw];

        NSButton *edit = [NSButton buttonWithTitle:@"编辑" target:self action:@selector(editRow:)];
        edit.tag = (NSInteger)i;
        edit.bezelStyle = NSBezelStyleRounded;
        edit.controlSize = NSControlSizeSmall;
        edit.font = [NSFont systemFontOfSize:10];
        edit.frame = NSMakeRect(264, 17, 48, 22);
        [row addSubview:edit];

        NSButton *del = [NSButton buttonWithTitle:@"−" target:self action:@selector(deleteRow:)];
        del.tag = (NSInteger)i;
        del.bezelStyle = NSBezelStyleCircular;
        del.font = [NSFont systemFontOfSize:13];
        del.frame = NSMakeRect(318, 17, 22, 22);
        [row addSubview:del];

        NSBox *sep = [[NSBox alloc] initWithFrame:NSMakeRect(18, rowH - 1, 324, 1)];
        sep.boxType = NSBoxSeparator;
        [row addSubview:sep];

        [self.listView addSubview:row];
    }

    self.listView.frame = NSMakeRect(0, 0, 360, MAX(360, rules.count * rowH));
}

- (void)toggleRow:(NSSwitch *)sender {
    NSMutableArray *rules = [self.config.rules mutableCopy];
    if (sender.tag < 0 || sender.tag >= (NSInteger)rules.count) return;
    TGRule *r = rules[sender.tag];
    r.enabled = (sender.state == NSControlStateValueOn);
    self.config.rules = rules;
    [self.config save];
    NSUInteger enabled = 0;
    for (TGRule *x in rules) if (x.enabled) enabled++;
    self.countLabel.stringValue = [NSString stringWithFormat:@"%lu 条已启用 / 共 %lu 条",
                                   (unsigned long)enabled, (unsigned long)rules.count];
    if (self.onRulesChanged) self.onRulesChanged();
}

- (void)deleteRow:(NSButton *)sender {
    NSMutableArray *rules = [self.config.rules mutableCopy];
    if (sender.tag < 0 || sender.tag >= (NSInteger)rules.count) return;
    [rules removeObjectAtIndex:sender.tag];
    self.config.rules = rules;
    [self.config save];
    [self reloadRules];
    if (self.onRulesChanged) self.onRulesChanged();
}

- (void)editRow:(NSButton *)sender {
    NSArray<TGRule *> *rules = self.config.rules;
    if (sender.tag < 0 || sender.tag >= (NSInteger)rules.count) return;
    [self openEditorWithRule:rules[sender.tag] index:sender.tag];
}

#pragma mark - 新建 / 预设

- (void)newRule:(id)sender {
    NSDictionary *d = @{
        @"name": @"", @"type": @"tap", @"fingers": @4, @"taps": @1,
        @"scope": @"global",
        @"action": @{ @"kind": @"mouse", @"button": @"middle" }
    };
    TGRule *rule = [TGRule ruleFromDictionary:d];
    if (rule) [self openEditorWithRule:rule index:NSNotFound];
}

- (void)addForCurrentApp:(id)sender {
    TGAppContext *app = self.currentAppProvider ? self.currentAppProvider() : nil;
    if (!app || (app.bundleID.length == 0 && app.name.length == 0)) {
        [self showAlert:@"当前没有可识别的前台应用。请先在「系统设置 → 隐私与安全性 → 输入监控」授权，或直接输入 Bundle ID。"];
        return;
    }
    NSMutableDictionary *d = [@{
        @"name": @"", @"type": @"tap", @"fingers": @4, @"taps": @1,
        @"scope": @"include",
        @"apps": @[app.bundleID.length ? app.bundleID : app.name],
        @"action": @{ @"kind": @"mouse", @"button": @"middle" }
    } mutableCopy];
    TGRule *rule = [TGRule ruleFromDictionary:d];
    if (rule) [self openEditorWithRule:rule index:NSNotFound];
}

- (void)showPresets:(NSButton *)sender {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"预设"];
    for (NSDictionary *preset in TGGesturePresets()) {
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:preset[@"title"]
                                                      action:@selector(addPreset:)
                                               keyEquivalent:@""];
        item.target = self;
        item.representedObject = preset;
        [menu addItem:item];
    }
    [menu popUpMenuPositioningItem:nil
                        atLocation:NSMakePoint(NSMinX(sender.frame), NSMaxY(sender.frame) + 2)
                            inView:sender.superview];
}

- (void)addPreset:(NSMenuItem *)sender {
    NSDictionary *preset = sender.representedObject;
    TGRule *rule = [TGRule ruleFromDictionary:preset[@"rule"]];
    if (!rule) {
        [self showAlert:@"这个预设无法解析，请检查配置文件。"];
        return;
    }
    NSMutableArray *rules = [self.config.rules mutableCopy];
    [rules addObject:rule];
    self.config.rules = rules;
    if (![self.config save]) {
        [self showAlert:@"写入配置失败，请检查配置文件权限。"];
        return;
    }
    [self reloadRules];
    if (self.onRulesChanged) self.onRulesChanged();
    [self openEditorWithRule:rule index:(NSInteger)rules.count - 1];
}

#pragma mark - 编辑器

- (void)openEditorWithRule:(TGRule *)rule index:(NSInteger)index {
    TGRuleEditorController *ed = [[TGRuleEditorController alloc] initWithRule:rule];
    ed.ruleIndex = index;
    ed.currentApp = self.currentAppProvider ? self.currentAppProvider() : nil;

    __weak typeof(self) weakSelf = self;
    ed.onSave = ^(TGRule *savedRule) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf applyRule:savedRule atIndex:index];
            weakSelf.editor = nil;
        });
    };
    ed.onCancel = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            weakSelf.editor = nil;
        });
    };
    self.editor = ed;
    [ed showWindow:nil];
}

- (void)applyRule:(TGRule *)rule atIndex:(NSInteger)index {
    NSMutableArray *rules = [self.config.rules mutableCopy] ?: [NSMutableArray array];
    if (index != NSNotFound && index >= 0 && index < (NSInteger)rules.count) {
        rules[index] = rule;
    } else {
        [rules addObject:rule];
    }
    self.config.rules = rules;
    if (![self.config save]) {
        [self showAlert:@"写入配置失败，请检查配置文件权限。"];
        return;
    }
    [self reloadRules];
    if (self.onRulesChanged) self.onRulesChanged();
}

#pragma mark - 录制

- (void)startRecording:(id)sender {
    self.listContainer.hidden = YES;
    self.recordContainer.hidden = NO;
    self.recording = YES;
    self.recStatus.stringValue = @"等待手势…";
    self.recStatus.textColor = NSColor.labelColor;
    if (self.onRecordingChanged) self.onRecordingChanged(YES);
    [self armRecordTimer];
}

- (void)armRecordTimer {
    [self.recordTimer invalidate];
    self.recordTimer = [NSTimer scheduledTimerWithTimeInterval:15.0 target:self
                                                      selector:@selector(recordTimeout:)
                                                      userInfo:nil repeats:NO];
}

- (void)recordTimeout:(NSTimer *)t {
    if (!self.recording) return;
    self.recStatus.stringValue = @"还没识别到手势，请再试一次";
    self.recStatus.textColor = NSColor.secondaryLabelColor;
}

- (void)didRecordFingers:(int)fingers type:(NSString *)type direction:(NSString *)direction edge:(NSString *)edge {
    if (!self.recording) return;
    if (fingers < 2 || type.length == 0) {
        self.recStatus.stringValue = @"没识别出来，请再试一次";
        self.recStatus.textColor = NSColor.secondaryLabelColor;
        [self armRecordTimer];
        return;
    }

    [self exitRecording];

    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"name"] = @"";
    d[@"enabled"] = @YES;
    d[@"type"] = type;
    d[@"fingers"] = @(fingers);

    NSDictionary *action = nil;
    if ([type isEqualToString:@"tap"]) {
        d[@"taps"] = @1;
        d[@"maxDuration"] = @0.35;
        d[@"maxMovement"] = @0.035;
        d[@"tapWindow"] = @0.30;
        action = @{ @"kind": @"mouse", @"button": @"middle" };
    } else if ([type isEqualToString:@"hold"]) {
        d[@"holdDuration"] = @0.55;
        d[@"maxMovement"] = @0.04;
        action = @{ @"kind": @"key", @"key": @"up", @"modifiers": @[@"ctrl"] };
    } else {
        d[@"direction"] = direction.length ? direction : @"down";
        d[@"minDistance"] = @0.07;
        d[@"maxCross"] = @0.30;
        d[@"maxCrossRatio"] = @0.75;
        d[@"maxDuration"] = @1.2;
        if ([type isEqualToString:@"edgeSwipe"]) {
            d[@"edge"] = edge.length ? edge : @"left";
            d[@"edgeSize"] = @0.10;
        }
        if ([direction isEqualToString:@"down"]) {
            action = @{ @"kind": @"key", @"key": @"w", @"modifiers": @[@"cmd"] };
        } else if ([direction isEqualToString:@"up"]) {
            action = @{ @"kind": @"key", @"key": @"up", @"modifiers": @[@"ctrl"] };
        } else if ([direction isEqualToString:@"left"]) {
            action = @{ @"kind": @"key", @"key": @"[", @"modifiers": @[@"cmd"] };
        } else {
            action = @{ @"kind": @"key", @"key": @"]", @"modifiers": @[@"cmd"] };
        }
    }
    d[@"action"] = action;

    TGRule *rule = [TGRule ruleFromDictionary:d];
    if (!rule) {
        [self showAlert:@"识别结果无法转换为规则，请手动新建。"];
        return;
    }
    // 名称留空，由编辑器按最终手势/动作自动生成
    [self openEditorWithRule:rule index:NSNotFound];
}

- (void)cancelRecording:(id)sender {
    [self exitRecording];
}

- (void)exitRecording {
    [self.recordTimer invalidate];
    self.recordTimer = nil;
    if (!self.recording) return;
    self.recording = NO;
    if (self.onRecordingChanged) self.onRecordingChanged(NO);
    self.recordContainer.hidden = YES;
    self.listContainer.hidden = NO;
}

- (void)viewDidDisappear {
    [super viewDidDisappear];
    [self exitRecording];
}

- (void)openConfig:(id)sender {
    if (self.onConfigFileRequested) self.onConfigFileRequested();
}

#pragma mark - 辅助

- (void)showAlert:(NSString *)text {
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"四叶草手势";
    alert.informativeText = text;
    [alert addButtonWithTitle:@"好"];
    if (self.view.window) [alert beginSheetModalForWindow:self.view.window completionHandler:nil];
    else [alert runModal];
}

@end