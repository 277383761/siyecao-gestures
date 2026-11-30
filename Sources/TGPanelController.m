#import "TGPanelController.h"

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
    return @"";
}

@interface TGFlipView : NSView
@end
@implementation TGFlipView
- (BOOL)isFlipped { return YES; }
@end

@interface TGPanelController ()
@property (nonatomic, strong) NSView *listContainer;
@property (nonatomic, strong) NSView *recordContainer;
@property (nonatomic, strong) NSTextField *countLabel;
@property (nonatomic, strong) NSScrollView *scroll;
@property (nonatomic, strong) TGFlipView *listView;
@property (nonatomic, strong) NSTextField *recStatus;
@property (nonatomic, strong) NSPopUpButton *actionPopup;
@property (nonatomic, strong) NSButton *saveButton;
@property (nonatomic, assign) int detectedFingers;
@property (nonatomic, copy) NSString *detectedType;
@property (nonatomic, copy) NSString *detectedDirection;
@property (nonatomic, strong) NSTimer *recordTimer;
@end

@implementation TGPanelController

static NSArray<NSDictionary *> *TGActionOptions(void) {
    return @[
        @{ @"title": @"关闭窗口  ⌘W", @"label": @"关闭窗口",
           @"action": @{ @"kind": @"key", @"key": @"w", @"modifiers": @[@"cmd"] } },
        @{ @"title": @"退出应用  ⌘Q", @"label": @"退出应用",
           @"action": @{ @"kind": @"key", @"key": @"q", @"modifiers": @[@"cmd"] } },
        @{ @"title": @"新建标签页  ⌘T", @"label": @"新建标签页",
           @"action": @{ @"kind": @"key", @"key": @"t", @"modifiers": @[@"cmd"] } },
        @{ @"title": @"全屏  ⌃⌘F", @"label": @"全屏",
           @"action": @{ @"kind": @"key", @"key": @"f", @"modifiers": @[@"cmd", @"ctrl"] } },
        @{ @"title": @"鼠标中键", @"label": @"鼠标中键",
           @"action": @{ @"kind": @"mouse", @"button": @"middle" } },
        @{ @"title": @"鼠标右键", @"label": @"鼠标右键",
           @"action": @{ @"kind": @"mouse", @"button": @"right" } },
        @{ @"title": @"打开访达", @"label": @"打开访达",
           @"action": @{ @"kind": @"shell", @"command": @"open -a Finder" } },
    ];
}

- (void)loadView {
    self.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 340, 420)];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.preferredContentSize = NSMakeSize(340, 420);
    [self buildListContainer];
    [self buildRecordContainer];
    [self reloadRules];
}

#pragma mark - 构建

- (NSTextField *)label:(NSString *)text size:(CGFloat)size bold:(BOOL)bold color:(NSColor *)color {
    NSTextField *l = [[NSTextField alloc] initWithFrame:NSZeroRect];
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

- (NSButton *)button:(NSString *)title action:(SEL)sel x:(CGFloat)x {
    NSButton *b = [NSButton buttonWithTitle:title target:self action:sel];
    b.bezelStyle = NSBezelStyleRounded;
    b.frame = NSMakeRect(x, 14, 140, 32);
    return b;
}

- (void)buildListContainer {
    NSView *c = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 340, 420)];
    self.listContainer = c;

    NSTextField *title = [self label:@"手势" size:15 bold:YES color:NSColor.labelColor];
    title.frame = NSMakeRect(16, 382, 200, 20);
    [c addSubview:title];

    self.countLabel = [self label:@"" size:12 bold:NO color:NSColor.secondaryLabelColor];
    self.countLabel.frame = NSMakeRect(16, 364, 240, 16);
    [c addSubview:self.countLabel];

    self.listView = [[TGFlipView alloc] initWithFrame:NSMakeRect(0, 0, 340, 100)];
    self.scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 60, 340, 296)];
    self.scroll.drawsBackground = NO;
    self.scroll.hasVerticalScroller = YES;
    self.scroll.autohidesScrollers = YES;
    self.scroll.documentView = self.listView;
    [c addSubview:self.scroll];

    NSButton *rec = [self button:@"＋ 录入手势" action:@selector(startRecording:) x:16];
    rec.frame = NSMakeRect(16, 14, 150, 32);
    [c addSubview:rec];

    NSButton *cfg = [self button:@"打开配置文件" action:@selector(openConfigFile:) x:178];
    cfg.frame = NSMakeRect(178, 14, 146, 32);
    [c addSubview:cfg];

    [self.view addSubview:c];
}

- (void)buildRecordContainer {
    NSView *c = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 340, 420)];
    c.hidden = YES;
    self.recordContainer = c;

    NSTextField *title = [self label:@"录制新手势" size:15 bold:YES color:NSColor.labelColor];
    title.frame = NSMakeRect(16, 382, 300, 20);
    [c addSubview:title];

    NSTextField *hint = [self label:@"① 在触控板上做一次手势\n② 选择它要执行的动作" size:12 bold:NO
                             color:NSColor.secondaryLabelColor];
    hint.frame = NSMakeRect(16, 336, 308, 40);
    hint.maximumNumberOfLines = 2;
    [c addSubview:hint];

    self.recStatus = [self label:@"等待手势…" size:14 bold:YES color:NSColor.labelColor];
    self.recStatus.frame = NSMakeRect(16, 296, 308, 20);
    [c addSubview:self.recStatus];

    self.actionPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(16, 252, 308, 28) pullsDown:NO];
    for (NSDictionary *opt in TGActionOptions()) {
        [self.actionPopup addItemWithTitle:opt[@"title"]];
    }
    self.actionPopup.hidden = YES;
    [c addSubview:self.actionPopup];

    self.saveButton = [self button:@"保存" action:@selector(saveRecording:) x:16];
    self.saveButton.frame = NSMakeRect(16, 14, 110, 32);
    self.saveButton.enabled = NO;
    self.saveButton.keyEquivalent = @"\r";
    [c addSubview:self.saveButton];

    NSButton *cancel = [self button:@"取消" action:@selector(cancelRecording:) x:138];
    cancel.frame = NSMakeRect(138, 14, 110, 32);
    [c addSubview:cancel];

    [self.view addSubview:c];
}

#pragma mark - 列表

- (void)reloadRules {
    for (NSView *v in [self.listView.subviews copy]) [v removeFromSuperview];

    CGFloat rowH = 54;
    NSArray<TGRule *> *rules = self.config.rules;
    NSUInteger enabled = 0;
    for (TGRule *r in rules) if (r.enabled) enabled++;
    self.countLabel.stringValue = [NSString stringWithFormat:@"%lu 条已启用 / 共 %lu 条",
                                   (unsigned long)enabled, (unsigned long)rules.count];

    if (rules.count == 0) {
        NSTextField *empty = [self label:@"还没有手势，点下方「录入手势」创建" size:12 bold:NO
                                   color:NSColor.secondaryLabelColor];
        empty.frame = NSMakeRect(16, 20, 308, 18);
        [self.listView addSubview:empty];
    }

    for (NSUInteger i = 0; i < rules.count; i++) {
        TGRule *r = rules[i];
        NSView *row = [[NSView alloc] initWithFrame:NSMakeRect(0, i * rowH, 340, rowH)];

        NSTextField *name = [self label:r.name size:13 bold:YES color:NSColor.labelColor];
        name.frame = NSMakeRect(16, 9, 205, 18);
        [row addSubview:name];

        NSString *summary = [NSString stringWithFormat:@"%@ · %@",
                             (r.type == TGRuleTypeTap ? @"轻点" : TGDirectionWord(r.direction)),
                             [r description]];
        NSTextField *sub = [self label:summary size:11 bold:NO color:NSColor.secondaryLabelColor];
        sub.frame = NSMakeRect(16, 29, 205, 16);
        [row addSubview:sub];

        NSSwitch *sw = [[NSSwitch alloc] initWithFrame:NSMakeRect(236, 15, 38, 22)];
        sw.state = r.enabled ? NSControlStateValueOn : NSControlStateValueOff;
        sw.tag = (NSInteger)i;
        sw.target = self;
        sw.action = @selector(toggleRow:);
        [row addSubview:sw];

        NSButton *del = [NSButton buttonWithTitle:@"−" target:self action:@selector(deleteRow:)];
        del.tag = (NSInteger)i;
        del.bezelStyle = NSBezelStyleCircular;
        del.frame = NSMakeRect(282, 13, 26, 26);
        [row addSubview:del];

        NSBox *sep = [[NSBox alloc] initWithFrame:NSMakeRect(16, rowH - 1, 308, 1)];
        sep.boxType = NSBoxSeparator;
        [row addSubview:sep];

        [self.listView addSubview:row];
    }

    self.listView.frame = NSMakeRect(0, 0, 340, MAX(296, rules.count * rowH));
}

- (void)toggleRow:(NSSwitch *)sender {
    NSMutableArray *rules = [self.config.rules mutableCopy];
    if (sender.tag < 0 || sender.tag >= (NSInteger)rules.count) return;
    TGRule *r = rules[sender.tag];
    r.enabled = (sender.state == NSControlStateValueOn);
    self.config.rules = rules;
    [self.config save];
    [self refreshCountOnly];
    if (self.onRulesChanged) self.onRulesChanged();
}

- (void)refreshCountOnly {
    NSUInteger enabled = 0;
    for (TGRule *r in self.config.rules) if (r.enabled) enabled++;
    self.countLabel.stringValue = [NSString stringWithFormat:@"%lu 条已启用 / 共 %lu 条",
                                   (unsigned long)enabled, (unsigned long)self.config.rules.count];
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

#pragma mark - 录制

- (void)startRecording:(id)sender {
    self.listContainer.hidden = YES;
    self.recordContainer.hidden = NO;
    self.detectedFingers = 0;
    self.detectedType = nil;
    self.detectedDirection = nil;
    self.recStatus.stringValue = @"等待手势…";
    self.actionPopup.hidden = YES;
    self.saveButton.enabled = NO;

    if (self.onRecordingChanged) self.onRecordingChanged(YES);
    [self armRecordTimer];
}

- (void)armRecordTimer {
    [self.recordTimer invalidate];
    self.recordTimer = [NSTimer scheduledTimerWithTimeInterval:12.0 target:self
                                                      selector:@selector(recordTimeout:)
                                                      userInfo:nil repeats:NO];
}

- (void)recordTimeout:(NSTimer *)t {
    if (self.recordContainer.hidden) return;
    self.recStatus.stringValue = @"未检测到手势，请再试一次";
}

- (void)didRecordFingers:(int)fingers type:(NSString *)type direction:(NSString *)direction {
    if (self.recordContainer.hidden) return;
    if (fingers < 2 || type.length == 0) {
        self.recStatus.stringValue = @"没识别出来，请再试一次";
        [self armRecordTimer];
        return;
    }
    [self.recordTimer invalidate];
    self.detectedFingers = fingers;
    self.detectedType = [type copy];
    self.detectedDirection = [direction copy];

    NSString *desc = [type isEqualToString:@"tap"]
        ? [NSString stringWithFormat:@"%@指轻点", TGNumeral(fingers)]
        : [NSString stringWithFormat:@"%@指%@", TGNumeral(fingers), TGDirectionWord(direction)];
    self.recStatus.stringValue = [NSString stringWithFormat:@"检测到：%@", desc];
    self.actionPopup.hidden = NO;
    self.saveButton.enabled = YES;
}

- (void)saveRecording:(id)sender {
    if (self.detectedFingers < 2) return;
    NSDictionary *opt = TGActionOptions()[[self.actionPopup indexOfSelectedItem]];
    BOOL isTap = [self.detectedType isEqualToString:@"tap"];
    NSString *gestureName = isTap
        ? [NSString stringWithFormat:@"%@指轻点", TGNumeral(self.detectedFingers)]
        : [NSString stringWithFormat:@"%@指%@", TGNumeral(self.detectedFingers),
                                     TGDirectionWord(self.detectedDirection)];

    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"name"] = [NSString stringWithFormat:@"%@ → %@", gestureName, opt[@"label"]];
    d[@"enabled"] = @YES;
    d[@"type"] = isTap ? @"tap" : @"swipe";
    d[@"fingers"] = @(self.detectedFingers);
    if (isTap) {
        d[@"maxDuration"] = @0.35;
        d[@"maxMovement"] = @0.035;
    } else {
        d[@"direction"] = self.detectedDirection ?: @"down";
        d[@"minDistance"] = @0.07;
        d[@"maxCross"] = @0.30;
        d[@"maxCrossRatio"] = @0.75;
        d[@"maxDuration"] = @1.2;
    }
    d[@"action"] = opt[@"action"];

    TGRule *rule = [TGRule ruleFromDictionary:d];
    if (!rule) {
        self.recStatus.stringValue = @"保存失败，请重试";
        return;
    }

    NSMutableArray *rules = [self.config.rules mutableCopy];
    [rules addObject:rule];
    self.config.rules = rules;
    if (![self.config save]) {
        self.recStatus.stringValue = @"写入配置失败";
        return;
    }

    [self exitRecording];
    [self reloadRules];
    if (self.onRulesChanged) self.onRulesChanged();
}

- (void)cancelRecording:(id)sender {
    [self exitRecording];
}

- (void)exitRecording {
    [self.recordTimer invalidate];
    self.recordTimer = nil;
    if (self.onRecordingChanged) self.onRecordingChanged(NO);
    self.recordContainer.hidden = YES;
    self.listContainer.hidden = NO;
}

- (void)openConfigFile:(id)sender {
    if (self.onConfigFileRequested) self.onConfigFileRequested();
}

- (void)viewDidDisappear {
    [super viewDidDisappear];
    if (!self.recordContainer.hidden) [self exitRecording];
}

@end
