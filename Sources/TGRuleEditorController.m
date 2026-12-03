#import "TGRuleEditorController.h"
#import "TGPresets.h"
#import "TGKeyRecorderView.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSArray<NSString *> *TGDirections(void) { return @[@"up", @"down", @"left", @"right"]; }
static NSArray<NSString *> *TGDirectionTitles(void) { return @[@"上滑", @"下滑", @"左滑", @"右滑"]; }

@interface TGEditorFlippedView : NSView
@end
@implementation TGEditorFlippedView
- (BOOL)isFlipped { return YES; }
@end

@interface TGRuleEditorController () <NSWindowDelegate>
@property (nonatomic, strong) NSView *doc;
@property (nonatomic, strong) TGRule *original;

@property (nonatomic, strong) NSTextField *nameField;
@property (nonatomic, strong) NSPopUpButton *fingersPopup;
@property (nonatomic, strong) NSPopUpButton *typePopup;
@property (nonatomic, strong) NSPopUpButton *directionPopup;
@property (nonatomic, strong) NSPopUpButton *edgePopup;
@property (nonatomic, strong) NSPopUpButton *tapsPopup;
@property (nonatomic, strong) NSPopUpButton *cornerPopup;
@property (nonatomic, strong) NSTextField *holdField;

@property (nonatomic, strong) NSTextField *minDistField;
@property (nonatomic, strong) NSTextField *maxCrossField;
@property (nonatomic, strong) NSTextField *maxDurationField;
@property (nonatomic, strong) NSTextField *maxMovementField;
@property (nonatomic, strong) NSTextField *edgeSizeField;
@property (nonatomic, strong) NSTextField *cornerSizeField;
@property (nonatomic, strong) NSTextField *tapWindowField;

@property (nonatomic, strong) NSTextField *directionLabel;
@property (nonatomic, strong) NSTextField *minDistLabel;
@property (nonatomic, strong) NSTextField *maxCrossLabel;
@property (nonatomic, strong) NSTextField *maxDurationLabel;
@property (nonatomic, strong) NSTextField *maxMovementLabel;
@property (nonatomic, strong) NSTextField *edgeSizeLabel;
@property (nonatomic, strong) NSTextField *cornerSizeLabel;
@property (nonatomic, strong) NSTextField *tapWindowLabel;
@property (nonatomic, strong) NSTextField *edgeLabel;
@property (nonatomic, strong) NSTextField *tapsLabel;
@property (nonatomic, strong) NSTextField *cornerLabel;
@property (nonatomic, strong) NSTextField *holdLabel;
@property (nonatomic, strong) NSTextField *holdSuffix;

@property (nonatomic, strong) NSPopUpButton *scopePopup;
@property (nonatomic, strong) NSTextField *scopeHint;
@property (nonatomic, strong) NSTokenField *appsField;
@property (nonatomic, strong) NSButton *addCurrentAppButton;
@property (nonatomic, strong) NSButton *chooseAppButton;

@property (nonatomic, strong) NSButton *ctrlBox;
@property (nonatomic, strong) NSButton *altBox;
@property (nonatomic, strong) NSButton *shiftBox;
@property (nonatomic, strong) NSButton *cmdBox;
@property (nonatomic, strong) NSButton *exactBox;

@property (nonatomic, strong) NSPopUpButton *actionTypePopup;
@property (nonatomic, strong) NSPopUpButton *presetPopup;
@property (nonatomic, strong) TGKeyRecorderView *keyRecorder;
@property (nonatomic, strong) NSButton *clearKeyButton;
@property (nonatomic, strong) NSPopUpButton *mousePopup;
@property (nonatomic, strong) NSButton *chooseActionAppButton;
@property (nonatomic, strong) NSTextField *actionAppLabel;
@property (nonatomic, strong) NSTextField *urlField;
@property (nonatomic, strong) NSTextField *shellField;
@property (nonatomic, strong) NSTextField *actionHint;

@property (nonatomic, copy) NSString *actionAppBundleID;
@property (nonatomic, copy) NSString *actionAppName;
@property (nonatomic, assign) BOOL didSave;
@property (nonatomic, assign) BOOL building;
@end

@implementation TGRuleEditorController

- (instancetype)initWithRule:(TGRule *)rule {
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 560, 640)
                                              styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
    w.title = @"手势设置";
    w.releasedWhenClosed = NO;
    if ((self = [super initWithWindow:w])) {
        _original = rule;
        _ruleIndex = NSNotFound;
        w.delegate = self;
        [self buildUI];
        [self populateWithRule:rule];
    }
    return self;
}

- (void)showWindow:(id)sender {
    [super showWindow:sender];
    [self.window center];
    [NSApp activateIgnoringOtherApps:YES];
    [self.window makeKeyAndOrderFront:nil];
}

#pragma mark - 构建控件

- (NSTextField *)makeLabel:(NSString *)text frame:(NSRect)frame
                      size:(CGFloat)size bold:(BOOL)bold color:(NSColor *)color {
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

- (NSTextField *)fieldAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h {
    NSTextField *f = [[NSTextField alloc] initWithFrame:NSMakeRect(x, y, w, h)];
    f.font = [NSFont systemFontOfSize:11];
    f.bezelStyle = NSTextFieldRoundedBezel;
    f.controlSize = NSControlSizeSmall;
    f.alignment = NSTextAlignmentRight;
    return f;
}

- (NSPopUpButton *)popupAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h {
    NSPopUpButton *p = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(x, y, w, h) pullsDown:NO];
    p.font = [NSFont systemFontOfSize:11];
    p.controlSize = NSControlSizeSmall;
    return p;
}

- (void)addSection:(NSString *)title y:(CGFloat)y {
    NSTextField *l = [self makeLabel:title frame:NSMakeRect(24, y, 400, 16)
                                size:11 bold:YES color:NSColor.secondaryLabelColor];
    [self.doc addSubview:l];
}

- (void)addSeparatorAtY:(CGFloat)y {
    NSBox *box = [[NSBox alloc] initWithFrame:NSMakeRect(24, y, 512, 1)];
    box.boxType = NSBoxSeparator;
    [self.doc addSubview:box];
}

- (void)buildUI {
    NSView *content = self.window.contentView;
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 56, 560, 568)];
    scroll.drawsBackground = NO;
    scroll.hasVerticalScroller = YES;
    scroll.autohidesScrollers = YES;
    [content addSubview:scroll];

    TGEditorFlippedView *doc = [[TGEditorFlippedView alloc] initWithFrame:NSMakeRect(0, 0, 560, 560)];
    self.doc = doc;
    scroll.documentView = doc;

    // 手势
    [self addSection:@"手势" y:16];

    [doc addSubview:[self makeLabel:@"名称" frame:NSMakeRect(24, 44, 36, 16)
                                size:11 bold:NO color:NSColor.secondaryLabelColor]];
    self.nameField = [self fieldAtX:64 y:38 w:472 h:26];
    self.nameField.alignment = NSTextAlignmentLeft;
    self.nameField.placeholderString = @"留空会自动生成，例如：四指轻点 → 新建标签页";
    [doc addSubview:self.nameField];

    [doc addSubview:[self makeLabel:@"手指数" frame:NSMakeRect(24, 76, 50, 16)
                                size:11 bold:NO color:NSColor.secondaryLabelColor]];
    self.fingersPopup = [self popupAtX:76 y:70 w:74 h:26];
    for (int i = 2; i <= 5; i++) {
        [self.fingersPopup addItemWithTitle:[NSString stringWithFormat:@"%d 指", i]];
        self.fingersPopup.lastItem.representedObject = @(i);
    }
    [doc addSubview:self.fingersPopup];

    [doc addSubview:[self makeLabel:@"类型" frame:NSMakeRect(166, 76, 34, 16)
                                size:11 bold:NO color:NSColor.secondaryLabelColor]];
    self.typePopup = [self popupAtX:202 y:70 w:150 h:26];
    NSArray *types = @[@[@"滑动", @"swipe"], @[@"轻点", @"tap"],
                       @[@"长按", @"hold"], @[@"边缘滑动", @"edgeSwipe"]];
    for (NSArray *pair in types) {
        [self.typePopup addItemWithTitle:pair[0]];
        self.typePopup.lastItem.representedObject = pair[1];
    }
    self.typePopup.target = self;
    self.typePopup.action = @selector(typeChanged:);
    [doc addSubview:self.typePopup];

    // 手势参数行
    self.directionLabel = [self makeLabel:@"方向" frame:NSMakeRect(24, 112, 34, 16)
                                     size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.directionLabel];
    self.directionPopup = [self popupAtX:60 y:106 w:96 h:26];
    for (NSUInteger i = 0; i < TGDirections().count; i++) {
        [self.directionPopup addItemWithTitle:TGDirectionTitles()[i]];
        self.directionPopup.lastItem.representedObject = TGDirections()[i];
    }
    [doc addSubview:self.directionPopup];

    self.edgeLabel = [self makeLabel:@"起始边缘" frame:NSMakeRect(176, 112, 60, 16)
                                size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.edgeLabel];
    self.edgePopup = [self popupAtX:238 y:106 w:96 h:26];
    NSArray *edges = @[@[@"左", @"left"], @[@"右", @"right"], @[@"上", @"top"], @[@"下", @"bottom"]];
    for (NSArray *pair in edges) {
        [self.edgePopup addItemWithTitle:pair[0]];
        self.edgePopup.lastItem.representedObject = pair[1];
    }
    [doc addSubview:self.edgePopup];

    self.tapsLabel = [self makeLabel:@"次数" frame:NSMakeRect(24, 112, 34, 16)
                                size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.tapsLabel];
    self.tapsPopup = [self popupAtX:60 y:106 w:96 h:26];
    [self.tapsPopup addItemWithTitle:@"1 次"];
    self.tapsPopup.lastItem.representedObject = @1;
    [self.tapsPopup addItemWithTitle:@"2 次（双击）"];
    self.tapsPopup.lastItem.representedObject = @2;
    self.tapsPopup.target = self;
    self.tapsPopup.action = @selector(typeChanged:);
    [doc addSubview:self.tapsPopup];

    self.cornerLabel = [self makeLabel:@"位置" frame:NSMakeRect(176, 112, 34, 16)
                                  size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.cornerLabel];
    self.cornerPopup = [self popupAtX:212 y:106 w:110 h:26];
    NSArray *corners = @[@[@"任意位置", @""], @[@"左上角", @"tl"], @[@"右上角", @"tr"],
                         @[@"左下角", @"bl"], @[@"右下角", @"br"]];
    for (NSArray *pair in corners) {
        [self.cornerPopup addItemWithTitle:pair[0]];
        self.cornerPopup.lastItem.representedObject = pair[1];
    }
    self.cornerPopup.target = self;
    self.cornerPopup.action = @selector(typeChanged:);
    [doc addSubview:self.cornerPopup];

    self.holdLabel = [self makeLabel:@"按住" frame:NSMakeRect(24, 112, 34, 16)
                                size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.holdLabel];
    self.holdField = [self fieldAtX:60 y:106 w:60 h:24];
    [doc addSubview:self.holdField];
    self.holdSuffix = [self makeLabel:@"秒不动" frame:NSMakeRect(126, 112, 80, 16)
                                size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.holdSuffix];

    // 高级参数
    [self addSeparatorAtY:148];
    [self addSection:@"识别阈值（高级，通常不用改）" y:154];

    self.minDistLabel = [self makeLabel:@"最短滑动" frame:NSMakeRect(24, 180, 56, 16)
                                   size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.minDistLabel];
    self.minDistField = [self fieldAtX:84 y:174 w:58 h:22];
    [doc addSubview:self.minDistField];

    self.maxCrossLabel = [self makeLabel:@"副轴上限" frame:NSMakeRect(152, 180, 56, 16)
                                    size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.maxCrossLabel];
    self.maxCrossField = [self fieldAtX:212 y:174 w:58 h:22];
    [doc addSubview:self.maxCrossField];

    self.maxDurationLabel = [self makeLabel:@"最长时间" frame:NSMakeRect(280, 180, 56, 16)
                                       size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.maxDurationLabel];
    self.maxDurationField = [self fieldAtX:340 y:174 w:58 h:22];
    [doc addSubview:self.maxDurationField];

    self.maxMovementLabel = [self makeLabel:@"位移上限" frame:NSMakeRect(408, 180, 56, 16)
                                       size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.maxMovementLabel];
    self.maxMovementField = [self fieldAtX:468 y:174 w:58 h:22];
    [doc addSubview:self.maxMovementField];

    self.edgeSizeLabel = [self makeLabel:@"边缘宽度" frame:NSMakeRect(24, 208, 56, 16)
                                    size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.edgeSizeLabel];
    self.edgeSizeField = [self fieldAtX:84 y:202 w:58 h:22];
    [doc addSubview:self.edgeSizeField];

    self.cornerSizeLabel = [self makeLabel:@"角落比例" frame:NSMakeRect(152, 208, 56, 16)
                                      size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.cornerSizeLabel];
    self.cornerSizeField = [self fieldAtX:212 y:202 w:58 h:22];
    [doc addSubview:self.cornerSizeField];

    self.tapWindowLabel = [self makeLabel:@"双击间隔" frame:NSMakeRect(280, 208, 56, 16)
                                     size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.tapWindowLabel];
    self.tapWindowField = [self fieldAtX:340 y:202 w:58 h:22];
    [doc addSubview:self.tapWindowField];

    // 生效应用
    [self addSeparatorAtY:236];
    [self addSection:@"生效应用" y:242];
    self.scopePopup = [self popupAtX:24 y:260 w:170 h:26];
    [self.scopePopup addItemsWithTitles:@[@"所有应用", @"仅以下应用", @"除以下应用"]];
    self.scopePopup.target = self;
    self.scopePopup.action = @selector(scopeChanged:);
    [doc addSubview:self.scopePopup];

    self.scopeHint = [self makeLabel:@"" frame:NSMakeRect(206, 264, 330, 16)
                                size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.scopeHint];

    self.appsField = [[NSTokenField alloc] initWithFrame:NSMakeRect(24, 292, 352, 28)];
    self.appsField.font = [NSFont systemFontOfSize:11];
    self.appsField.placeholderString = @"Safari、com.google.Chrome、com.apple.*";
    self.appsField.tokenizingCharacterSet = [NSCharacterSet characterSetWithCharactersInString:@",，"];
    [doc addSubview:self.appsField];

    self.addCurrentAppButton = [NSButton buttonWithTitle:@"＋ 当前应用" target:self
                                                 action:@selector(addCurrentApp:)];
    self.addCurrentAppButton.font = [NSFont systemFontOfSize:11];
    self.addCurrentAppButton.bezelStyle = NSBezelStyleRounded;
    self.addCurrentAppButton.controlSize = NSControlSizeSmall;
    self.addCurrentAppButton.frame = NSMakeRect(384, 292, 78, 26);
    [doc addSubview:self.addCurrentAppButton];

    self.chooseAppButton = [NSButton buttonWithTitle:@"选择…" target:self
                                             action:@selector(chooseApp:)];
    self.chooseAppButton.font = [NSFont systemFontOfSize:11];
    self.chooseAppButton.bezelStyle = NSBezelStyleRounded;
    self.chooseAppButton.controlSize = NSControlSizeSmall;
    self.chooseAppButton.frame = NSMakeRect(470, 292, 66, 26);
    [doc addSubview:self.chooseAppButton];

    NSTextField *appHint = [self makeLabel:@"可填应用名或 Bundle ID；支持通配（如 com.apple.*）。应用专属规则的优先级高于全局规则。"
                                      frame:NSMakeRect(24, 326, 512, 30)
                                       size:10 bold:NO color:NSColor.tertiaryLabelColor];
    appHint.maximumNumberOfLines = 2;
    [doc addSubview:appHint];

    // 组合键
    [self addSeparatorAtY:362];
    [self addSection:@"组合键（可选）" y:368];

    self.ctrlBox = [NSButton checkboxWithTitle:@"⌃" target:nil action:nil];
    self.ctrlBox.frame = NSMakeRect(24, 390, 54, 22);
    self.ctrlBox.font = [NSFont systemFontOfSize:13];
    [doc addSubview:self.ctrlBox];

    self.altBox = [NSButton checkboxWithTitle:@"⌥" target:nil action:nil];
    self.altBox.frame = NSMakeRect(82, 390, 54, 22);
    self.altBox.font = [NSFont systemFontOfSize:13];
    [doc addSubview:self.altBox];

    self.shiftBox = [NSButton checkboxWithTitle:@"⇧" target:nil action:nil];
    self.shiftBox.frame = NSMakeRect(140, 390, 54, 22);
    self.shiftBox.font = [NSFont systemFontOfSize:13];
    [doc addSubview:self.shiftBox];

    self.cmdBox = [NSButton checkboxWithTitle:@"⌘" target:nil action:nil];
    self.cmdBox.frame = NSMakeRect(198, 390, 54, 22);
    self.cmdBox.font = [NSFont systemFontOfSize:13];
    [doc addSubview:self.cmdBox];

    self.exactBox = [NSButton checkboxWithTitle:@"仅完全匹配（不允许额外的修饰键）" target:nil action:nil];
    self.exactBox.frame = NSMakeRect(264, 390, 270, 22);
    self.exactBox.font = [NSFont systemFontOfSize:11];
    [doc addSubview:self.exactBox];

    NSTextField *modHint = [self makeLabel:@"例：⌥ + 四指轻点 可与「四指轻点」并存；普通手势不必勾选。"
                                      frame:NSMakeRect(24, 418, 512, 18)
                                       size:10 bold:NO color:NSColor.tertiaryLabelColor];
    [doc addSubview:modHint];

    // 动作
    [self addSeparatorAtY:442];
    [self addSection:@"动作" y:448];

    self.actionTypePopup = [self popupAtX:24 y:470 w:190 h:26];
    [self.actionTypePopup addItemsWithTitles:@[@"常用动作", @"自定义快捷键", @"鼠标按键",
                                               @"打开应用", @"打开网址", @"运行命令"]];
    self.actionTypePopup.target = self;
    self.actionTypePopup.action = @selector(actionTypeChanged:);
    [doc addSubview:self.actionTypePopup];

    // 常用动作
    self.presetPopup = [self popupAtX:24 y:506 w:512 h:26];
    for (NSDictionary *opt in TGActionPresets()) [self.presetPopup addItemWithTitle:opt[@"title"]];
    [doc addSubview:self.presetPopup];

    // 自定义快捷键
    self.keyRecorder = [[TGKeyRecorderView alloc] initWithFrame:NSMakeRect(24, 504, 300, 30)];
    [doc addSubview:self.keyRecorder];
    self.clearKeyButton = [NSButton buttonWithTitle:@"清除" target:self action:@selector(clearKey:)];
    self.clearKeyButton.font = [NSFont systemFontOfSize:11];
    self.clearKeyButton.bezelStyle = NSBezelStyleRounded;
    self.clearKeyButton.controlSize = NSControlSizeSmall;
    self.clearKeyButton.frame = NSMakeRect(330, 508, 70, 26);
    [doc addSubview:self.clearKeyButton];

    // 鼠标
    self.mousePopup = [self popupAtX:24 y:506 w:160 h:26];
    [self.mousePopup addItemsWithTitles:@[@"鼠标中键", @"鼠标左键", @"鼠标右键"]];
    self.mousePopup.itemArray[0].representedObject = @"middle";
    self.mousePopup.itemArray[1].representedObject = @"left";
    self.mousePopup.itemArray[2].representedObject = @"right";
    [doc addSubview:self.mousePopup];

    // 打开应用
    self.chooseActionAppButton = [NSButton buttonWithTitle:@"选择应用…" target:self
                                                    action:@selector(chooseActionApp:)];
    self.chooseActionAppButton.font = [NSFont systemFontOfSize:11];
    self.chooseActionAppButton.bezelStyle = NSBezelStyleRounded;
    self.chooseActionAppButton.controlSize = NSControlSizeSmall;
    self.chooseActionAppButton.frame = NSMakeRect(24, 508, 110, 26);
    [doc addSubview:self.chooseActionAppButton];
    self.actionAppLabel = [self makeLabel:@"未选择" frame:NSMakeRect(142, 512, 390, 18)
                                     size:11 bold:NO color:NSColor.secondaryLabelColor];
    [doc addSubview:self.actionAppLabel];

    // URL
    self.urlField = [self fieldAtX:24 y:506 w:512 h:26];
    self.urlField.alignment = NSTextAlignmentLeft;
    self.urlField.placeholderString = @"https://example.com";
    [doc addSubview:self.urlField];

    // Shell
    self.shellField = [self fieldAtX:24 y:506 w:512 h:26];
    self.shellField.alignment = NSTextAlignmentLeft;
    self.shellField.placeholderString = @"例如 open -a Finder";
    [doc addSubview:self.shellField];

    self.actionHint = [self makeLabel:@"" frame:NSMakeRect(24, 542, 512, 16)
                                 size:10 bold:NO color:NSColor.tertiaryLabelColor];
    [doc addSubview:self.actionHint];

    // 底部按钮
    NSButton *cancel = [NSButton buttonWithTitle:@"取消" target:self action:@selector(cancel:)];
    cancel.bezelStyle = NSBezelStyleRounded;
    cancel.frame = NSMakeRect(330, 14, 90, 30);
    cancel.keyEquivalent = @".";
    cancel.keyEquivalentModifierMask = NSEventModifierFlagCommand;
    [content addSubview:cancel];

    NSButton *save = [NSButton buttonWithTitle:@"保存" target:self action:@selector(save:)];
    save.bezelStyle = NSBezelStyleRounded;
    save.frame = NSMakeRect(430, 14, 100, 30);
    save.keyEquivalent = @"\r";
    [content addSubview:save];
}

#pragma mark - 填充 / 读取

- (void)selectPopup:(NSPopUpButton *)popup value:(id)value {
    for (NSMenuItem *item in popup.itemArray) {
        if ([item.representedObject isEqual:value]) {
            [popup selectItem:item];
            return;
        }
    }
    [popup selectItemAtIndex:0];
}

- (id)valueOfPopup:(NSPopUpButton *)popup {
    return popup.selectedItem.representedObject;
}

- (void)populateWithRule:(TGRule *)rule {
    TGRule *r = rule;
    if (!r) {
        r = [TGRule ruleFromDictionary:@{
            @"name": @"", @"type": @"tap", @"fingers": @4, @"taps": @1,
            @"scope": @"global",
            @"action": @{ @"kind": @"mouse", @"button": @"middle" }
        }];
    }

    self.nameField.stringValue = rule ? (rule.name ?: @"") : @"";

    [self selectPopup:self.fingersPopup value:@(r.fingers)];
    NSString *type = @"swipe";
    if (r.type == TGRuleTypeTap) type = @"tap";
    else if (r.type == TGRuleTypeHold) type = @"hold";
    else if (r.type == TGRuleTypeEdgeSwipe) type = @"edgeSwipe";
    [self selectPopup:self.typePopup value:type];
    [self selectPopup:self.directionPopup value:(r.direction ?: @"down")];
    [self selectPopup:self.edgePopup value:(r.edge ?: @"left")];
    [self selectPopup:self.tapsPopup value:@(r.taps)];
    [self selectPopup:self.cornerPopup value:(r.corner ?: @"")];

    self.holdField.stringValue = [NSString stringWithFormat:@"%.2f", r.holdDuration];
    self.minDistField.stringValue = [NSString stringWithFormat:@"%.2f", r.minDistance];
    self.maxCrossField.stringValue = [NSString stringWithFormat:@"%.2f", r.maxCross];
    self.maxDurationField.stringValue = [NSString stringWithFormat:@"%.2f", r.maxDuration];
    self.maxMovementField.stringValue = [NSString stringWithFormat:@"%.3f", r.maxMovement];
    self.edgeSizeField.stringValue = [NSString stringWithFormat:@"%.2f", r.edgeSize];
    self.cornerSizeField.stringValue = [NSString stringWithFormat:@"%.2f", r.cornerSize];
    self.tapWindowField.stringValue = [NSString stringWithFormat:@"%.2f", r.tapWindow];

    [self.scopePopup selectItemAtIndex:(NSInteger)r.scope];
    self.appsField.objectValue = r.apps ?: @[];

    self.ctrlBox.state = (r.requiredModifiers & kCGEventFlagMaskControl) ? NSControlStateValueOn : NSControlStateValueOff;
    self.altBox.state = (r.requiredModifiers & kCGEventFlagMaskAlternate) ? NSControlStateValueOn : NSControlStateValueOff;
    self.shiftBox.state = (r.requiredModifiers & kCGEventFlagMaskShift) ? NSControlStateValueOn : NSControlStateValueOff;
    self.cmdBox.state = (r.requiredModifiers & kCGEventFlagMaskCommand) ? NSControlStateValueOn : NSControlStateValueOff;
    self.exactBox.state = r.modifiersExact ? NSControlStateValueOn : NSControlStateValueOff;

    self.building = YES;
    if ([r.actionKind isEqualToString:@"key"]) {
        NSInteger presetIndex = [self presetIndexForKeyCode:r.keyCode flags:r.keyFlags];
        if (presetIndex >= 0) {
            [self.actionTypePopup selectItemAtIndex:0];
            [self.presetPopup selectItemAtIndex:presetIndex];
        } else {
            [self.actionTypePopup selectItemAtIndex:1];
            [self.keyRecorder setKeyCode:r.keyCode flags:r.keyFlags];
        }
    } else if ([r.actionKind isEqualToString:@"mouse"]) {
        [self.actionTypePopup selectItemAtIndex:2];
        [self selectPopup:self.mousePopup value:(r.mouseButton ?: @"middle")];
    } else if ([r.actionKind isEqualToString:@"app"]) {
        [self.actionTypePopup selectItemAtIndex:3];
        self.actionAppBundleID = r.appBundleID;
        self.actionAppName = r.appName ?: [r.appBundleID lastPathComponent];
        self.actionAppLabel.stringValue = [NSString stringWithFormat:@"%@（%@）",
                                           self.actionAppName ?: @"?", r.appBundleID ?: @"?"];
    } else if ([r.actionKind isEqualToString:@"url"]) {
        [self.actionTypePopup selectItemAtIndex:4];
        self.urlField.stringValue = r.urlString ?: @"";
    } else {
        [self.actionTypePopup selectItemAtIndex:5];
        self.shellField.stringValue = r.shellCommand ?: @"";
    }
    self.building = NO;

    [self updateTypeRows];
    [self scopeChanged:nil];
    [self updateActionRows];
}

- (NSInteger)presetIndexForKeyCode:(CGKeyCode)code flags:(CGEventFlags)flags {
    NSArray *presets = TGActionPresets();
    for (NSUInteger i = 0; i < presets.count; i++) {
        NSDictionary *action = presets[i][@"action"];
        if (![action[@"kind"] isEqualToString:@"key"]) continue;
        NSNumber *num = TGKeyCodeMap()[action[@"key"]];
        CGEventFlags presetFlags = TGModifierFlagsFromNames(action[@"modifiers"]);
        if (num && num.unsignedShortValue == code && presetFlags == (flags & TGModifierMask)) return (NSInteger)i;
    }
    return -1;
}

- (CGEventFlags)selectedModifiers {
    CGEventFlags flags = 0;
    if (self.ctrlBox.state == NSControlStateValueOn) flags |= kCGEventFlagMaskControl;
    if (self.altBox.state == NSControlStateValueOn) flags |= kCGEventFlagMaskAlternate;
    if (self.shiftBox.state == NSControlStateValueOn) flags |= kCGEventFlagMaskShift;
    if (self.cmdBox.state == NSControlStateValueOn) flags |= kCGEventFlagMaskCommand;
    return flags;
}

- (NSArray<NSString *> *)appTokens {
    id value = self.appsField.objectValue;
    NSMutableArray *tokens = [NSMutableArray array];
    NSMutableArray *raw = [NSMutableArray array];
    if ([value isKindOfClass:[NSArray class]]) {
        [raw addObjectsFromArray:value];
    } else if ([value isKindOfClass:[NSString class]]) {
        [raw addObjectsFromArray:[value componentsSeparatedByCharactersInSet:
                                 [NSCharacterSet characterSetWithCharactersInString:@",，\n"]]];
    }
    for (id item in raw) {
        if (![item isKindOfClass:[NSString class]]) continue;
        NSString *t = [item stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (t.length == 0) continue;
        BOOL exists = NO;
        for (NSString *old in tokens) {
            if ([old caseInsensitiveCompare:t] == NSOrderedSame) { exists = YES; break; }
        }
        if (!exists) [tokens addObject:t];
    }
    return tokens;
}

- (void)setAppTokens:(NSArray<NSString *> *)tokens {
    self.appsField.objectValue = tokens ?: @[];
}

- (double)doubleFromField:(NSTextField *)field fallback:(double)fallback {
    NSString *s = [field.stringValue stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (s.length == 0) return fallback;
    double v = s.doubleValue;
    return v;
}

- (void)typeChanged:(id)sender {
    [self updateTypeRows];
}

- (void)scopeChanged:(id)sender {
    NSInteger scope = self.scopePopup.indexOfSelectedItem;
    BOOL needsApps = scope != 0;
    self.appsField.enabled = needsApps;
    self.appsField.editable = needsApps;
    self.appsField.selectable = needsApps;
    self.appsField.textColor = needsApps ? NSColor.labelColor : NSColor.disabledControlTextColor;
    self.appsField.alphaValue = needsApps ? 1.0 : 0.45;
    self.appsField.placeholderString = needsApps
        ? @"Safari、com.google.Chrome、com.apple.*"
        : @"选择「仅以下应用 / 除以下应用」后可填";
    self.addCurrentAppButton.enabled = needsApps;
    self.chooseAppButton.enabled = needsApps;

    if (needsApps) {
        if (scope == 1) {
            self.scopeHint.stringValue = @"只在下列应用生效，并优先于全局规则";
        } else {
            self.scopeHint.stringValue = @"除下列应用外都生效";
        }
        if ([self appTokens].count == 0 && self.currentApp && !self.building) {
            [self addAppToken:(self.currentApp.bundleID.length ? self.currentApp.bundleID : self.currentApp.name)];
        }
    } else {
        self.scopeHint.stringValue = @"对所有应用生效";
    }
}

- (NSArray<NSDictionary *> *)advancedPairs {
    return @[
        @{ @"label": self.minDistLabel, @"field": self.minDistField, @"key": @"minDistance" },
        @{ @"label": self.maxCrossLabel, @"field": self.maxCrossField, @"key": @"maxCross" },
        @{ @"label": self.maxDurationLabel, @"field": self.maxDurationField, @"key": @"maxDuration" },
        @{ @"label": self.maxMovementLabel, @"field": self.maxMovementField, @"key": @"maxMovement" },
        @{ @"label": self.edgeSizeLabel, @"field": self.edgeSizeField, @"key": @"edgeSize" },
        @{ @"label": self.cornerSizeLabel, @"field": self.cornerSizeField, @"key": @"cornerSize" },
        @{ @"label": self.tapWindowLabel, @"field": self.tapWindowField, @"key": @"tapWindow" },
    ];
}

- (void)layoutAdvancedPairsForType:(NSString *)type {
    BOOL swipe = [type isEqualToString:@"swipe"];
    BOOL tap = [type isEqualToString:@"tap"];
    BOOL hold = [type isEqualToString:@"hold"];
    BOOL edge = [type isEqualToString:@"edgeSwipe"];
    int taps = [[self valueOfPopup:self.tapsPopup] intValue];
    NSString *corner = [self valueOfPopup:self.cornerPopup] ?: @"";

    NSMutableArray<NSString *> *visibleKeys = [NSMutableArray array];
    if (swipe || edge) {
        [visibleKeys addObject:@"minDistance"];
        [visibleKeys addObject:@"maxCross"];
    }
    if (swipe || tap || edge) [visibleKeys addObject:@"maxDuration"];
    if (tap || hold) [visibleKeys addObject:@"maxMovement"];
    if (edge) [visibleKeys addObject:@"edgeSize"];
    if (tap && taps == 2) [visibleKeys addObject:@"tapWindow"];
    if (tap && corner.length) [visibleKeys addObject:@"cornerSize"];

    NSArray *pairs = [self advancedPairs];
    for (NSDictionary *pair in pairs) {
        ((NSView *)pair[@"label"]).hidden = YES;
        ((NSView *)pair[@"field"]).hidden = YES;
    }

    CGFloat slots[4] = { 24, 152, 280, 408 };
    for (NSUInteger i = 0; i < visibleKeys.count && i < 8; i++) {
        NSDictionary *pair = nil;
        for (NSDictionary *p in pairs) if ([p[@"key"] isEqualToString:visibleKeys[i]]) { pair = p; break; }
        if (!pair) continue;
        NSTextField *label = pair[@"label"];
        NSTextField *field = pair[@"field"];
        label.hidden = NO;
        field.hidden = NO;
        CGFloat base = (i < 4) ? 174 : 202;
        CGFloat x = slots[i % 4];
        label.frame = NSMakeRect(x, base + 6, 56, 16);
        field.frame = NSMakeRect(x + 60, base, 58, 22);
    }
}

- (void)updateTypeRows {
    NSString *type = [self valueOfPopup:self.typePopup];
    BOOL swipe = [type isEqualToString:@"swipe"];
    BOOL tap = [type isEqualToString:@"tap"];
    BOOL hold = [type isEqualToString:@"hold"];
    BOOL edge = [type isEqualToString:@"edgeSwipe"];

    self.directionLabel.hidden = !(swipe || edge);
    self.directionPopup.hidden = !(swipe || edge);
    self.edgeLabel.hidden = !edge;
    self.edgePopup.hidden = !edge;
    self.tapsLabel.hidden = !tap;
    self.tapsPopup.hidden = !tap;
    self.cornerLabel.hidden = !tap;
    self.cornerPopup.hidden = !tap;
    self.holdLabel.hidden = !hold;
    self.holdField.hidden = !hold;
    self.holdSuffix.hidden = !hold;

    [self layoutAdvancedPairsForType:type];
}

- (void)actionTypeChanged:(id)sender {
    NSInteger idx = self.actionTypePopup.indexOfSelectedItem;
    if (idx == 3 && self.actionAppBundleID.length == 0 && self.currentApp) {
        self.actionAppBundleID = self.currentApp.bundleID;
        self.actionAppName = self.currentApp.displayName;
        self.actionAppLabel.stringValue = [NSString stringWithFormat:@"%@（%@）",
                                           self.actionAppName ?: @"?",
                                           self.actionAppBundleID ?: @"?"];
    }
    [self updateActionRows];
}

- (void)updateActionRows {
    NSInteger idx = self.actionTypePopup.indexOfSelectedItem;
    self.presetPopup.hidden = (idx != 0);
    self.keyRecorder.hidden = (idx != 1);
    self.clearKeyButton.hidden = (idx != 1);
    self.mousePopup.hidden = (idx != 2);
    self.chooseActionAppButton.hidden = (idx != 3);
    self.actionAppLabel.hidden = (idx != 3);
    self.urlField.hidden = (idx != 4);
    self.shellField.hidden = (idx != 5);

    if (idx == 0) self.actionHint.stringValue = @"选择常用动作；也可切换到「自定义快捷键」自己录制";
    else if (idx == 1) self.actionHint.stringValue = @"点击右侧方框后按下组合键；Esc 清除";
    else if (idx == 2) self.actionHint.stringValue = @"选择要模拟的鼠标按键";
    else if (idx == 3) self.actionHint.stringValue = @"打开指定应用（若未运行则启动并激活）";
    else if (idx == 4) self.actionHint.stringValue = @"用默认浏览器打开网址；省略协议时自动补 https://";
    else self.actionHint.stringValue = @"通过 /bin/sh -c 执行，请只运行可信命令";
}

#pragma mark - 应用选择

- (void)addAppToken:(NSString *)token {
    if (token.length == 0) return;
    NSMutableArray *tokens = [[self appTokens] mutableCopy];
    for (NSString *old in tokens) {
        if ([old caseInsensitiveCompare:token] == NSOrderedSame) return;
    }
    [tokens addObject:token];
    [self setAppTokens:tokens];
}

- (void)addCurrentApp:(id)sender {
    if (!self.currentApp) {
        [self showError:@"当前没有可识别的前台应用。请直接输入应用名或 Bundle ID。"];
        return;
    }
    NSString *token = self.currentApp.bundleID.length ? self.currentApp.bundleID : self.currentApp.name;
    if (token.length == 0) {
        [self showError:@"无法读取当前应用的 Bundle ID，请手动输入。"];
        return;
    }
    [self addAppToken:token];
}

- (void)chooseApp:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = YES;
    panel.canChooseDirectories = NO;
    panel.allowsMultipleSelection = YES;
    panel.allowedContentTypes = @[UTTypeApplicationBundle];
    panel.directoryURL = [NSURL fileURLWithPath:@"/Applications"];
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK) return;
        NSMutableArray *tokens = [[self appTokens] mutableCopy];
        for (NSURL *url in panel.URLs) {
            NSBundle *bundle = [NSBundle bundleWithURL:url];
            NSString *bundleID = bundle.bundleIdentifier;
            NSString *name = [[NSFileManager defaultManager] displayNameAtPath:url.path];
            if (name.pathExtension.length) name = [name stringByDeletingPathExtension];
            NSString *token = bundleID.length ? bundleID : name;
            if (token.length == 0) continue;
            BOOL exists = NO;
            for (NSString *old in tokens) {
                if ([old caseInsensitiveCompare:token] == NSOrderedSame) { exists = YES; break; }
            }
            if (!exists) [tokens addObject:token];
        }
        [self setAppTokens:tokens];
    }];
}

- (void)chooseActionApp:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = YES;
    panel.canChooseDirectories = NO;
    panel.allowsMultipleSelection = NO;
    panel.allowedContentTypes = @[UTTypeApplicationBundle];
    panel.directoryURL = [NSURL fileURLWithPath:@"/Applications"];
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK || panel.URLs.count == 0) return;
        NSURL *url = panel.URLs.firstObject;
        NSBundle *bundle = [NSBundle bundleWithURL:url];
        NSString *bundleID = bundle.bundleIdentifier;
        NSString *name = [[NSFileManager defaultManager] displayNameAtPath:url.path];
        if (name.pathExtension.length) name = [name stringByDeletingPathExtension];
        if (bundleID.length == 0) {
            [self showError:@"无法读取该应用的 Bundle ID，请换一个应用。"];
            return;
        }
        self.actionAppBundleID = bundleID;
        self.actionAppName = name;
        self.actionAppLabel.stringValue = [NSString stringWithFormat:@"%@（%@）", name, bundleID];
    }];
}

#pragma mark - 保存

- (NSDictionary *)currentActionDictionary {
    NSInteger idx = self.actionTypePopup.indexOfSelectedItem;
    if (idx == 0) {
        NSInteger i = self.presetPopup.indexOfSelectedItem;
        NSArray *presets = TGActionPresets();
        if (i < 0 || i >= (NSInteger)presets.count) return nil;
        return presets[i][@"action"];
    }
    if (idx == 1) {
        if (!self.keyRecorder.hasKey) return nil;
        return @{ @"kind": @"key",
                  @"key": TGKeyNameForCode(self.keyRecorder.keyCode),
                  @"modifiers": TGModifierNamesFromFlags(self.keyRecorder.flags) };
    }
    if (idx == 2) {
        NSString *button = [self valueOfPopup:self.mousePopup] ?: @"middle";
        return @{ @"kind": @"mouse", @"button": button };
    }
    if (idx == 3) {
        if (self.actionAppBundleID.length == 0) return nil;
        NSMutableDictionary *a = [NSMutableDictionary dictionaryWithDictionary:
                                  @{ @"kind": @"app", @"bundleID": self.actionAppBundleID }];
        if (self.actionAppName.length) a[@"appName"] = self.actionAppName;
        return a;
    }
    if (idx == 4) {
        NSString *url = [self.urlField.stringValue stringByTrimmingCharactersInSet:
                         [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (url.length == 0) return nil;
        return @{ @"kind": @"url", @"url": url };
    }
    NSString *cmd = [self.shellField.stringValue stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (cmd.length == 0) return nil;
    return @{ @"kind": @"shell", @"command": cmd };
}

- (void)showError:(NSString *)text {
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"四叶草手势";
    alert.informativeText = text;
    [alert addButtonWithTitle:@"好"];
    if (self.window) [alert beginSheetModalForWindow:self.window completionHandler:nil];
    else [alert runModal];
}

- (void)save:(id)sender {
    // 先结束当前编辑，确保 TokenField / 文本框的最新内容已提交
    [self.window makeFirstResponder:nil];

    NSString *type = [self valueOfPopup:self.typePopup] ?: @"swipe";
    NSArray *apps = [self appTokens];
    NSInteger scope = self.scopePopup.indexOfSelectedItem;
    if (scope != 0 && apps.count == 0) {
        [self showError:@"「仅以下应用 / 除以下应用」需要至少填写一个应用。"];
        return;
    }
    NSDictionary *action = [self currentActionDictionary];
    if (!action) {
        [self showError:@"请选择一个动作；若使用自定义快捷键，请先录制按键。"];
        return;
    }

    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"name"] = self.nameField.stringValue ?: @"";
    d[@"enabled"] = @(self.original ? self.original.enabled : YES);
    d[@"type"] = type;
    d[@"fingers"] = [self valueOfPopup:self.fingersPopup] ?: @4;

    BOOL swipe = [type isEqualToString:@"swipe"];
    BOOL tap = [type isEqualToString:@"tap"];
    BOOL hold = [type isEqualToString:@"hold"];
    BOOL edge = [type isEqualToString:@"edgeSwipe"];

    if (swipe || edge) {
        d[@"direction"] = [self valueOfPopup:self.directionPopup] ?: @"down";
        d[@"minDistance"] = @([self doubleFromField:self.minDistField fallback:0.07]);
        d[@"maxCross"] = @([self doubleFromField:self.maxCrossField fallback:0.30]);
        d[@"maxCrossRatio"] = @(self.original ? self.original.maxCrossRatio : 0.75);
        d[@"maxDuration"] = @([self doubleFromField:self.maxDurationField fallback:1.2]);
    }
    if (edge) {
        d[@"edge"] = [self valueOfPopup:self.edgePopup] ?: @"left";
        d[@"edgeSize"] = @([self doubleFromField:self.edgeSizeField fallback:0.10]);
    }
    if (tap) {
        d[@"taps"] = [self valueOfPopup:self.tapsPopup] ?: @1;
        d[@"maxDuration"] = @([self doubleFromField:self.maxDurationField fallback:0.35]);
        d[@"maxMovement"] = @([self doubleFromField:self.maxMovementField fallback:0.035]);
        d[@"tapWindow"] = @([self doubleFromField:self.tapWindowField fallback:0.30]);
        NSString *corner = [self valueOfPopup:self.cornerPopup] ?: @"";
        if (corner.length) {
            d[@"corner"] = corner;
            d[@"cornerSize"] = @([self doubleFromField:self.cornerSizeField fallback:0.16]);
        }
    }
    if (hold) {
        d[@"holdDuration"] = @([self doubleFromField:self.holdField fallback:0.55]);
        d[@"maxMovement"] = @([self doubleFromField:self.maxMovementField fallback:0.04]);
    }

    if (scope != 0) {
        d[@"scope"] = (scope == 1) ? @"include" : @"exclude";
        d[@"apps"] = apps;
    }
    CGEventFlags mods = [self selectedModifiers];
    if (mods) d[@"modifiers"] = TGModifierNamesFromFlags(mods);
    if (self.exactBox.state == NSControlStateValueOn) d[@"modifiersExact"] = @YES;
    d[@"action"] = action;

    TGRule *rule = [TGRule ruleFromDictionary:d];
    if (!rule) {
        [self showError:@"规则参数无效，请检查快捷键、应用 Bundle ID 或命令。"];
        return;
    }
    if (rule.name.length == 0) {
        rule.name = [NSString stringWithFormat:@"%@ → %@", rule.gestureSummary, rule.actionSummary];
    }

    self.didSave = YES;
    void (^callback)(TGRule *) = self.onSave;
    [self close];
    if (callback) callback(rule);
}

- (void)clearKey:(id)sender {
    [self.keyRecorder clearKey];
}

- (void)cancel:(id)sender {
    [self close];
}

- (void)windowWillClose:(NSNotification *)notification {
    if (self.didSave) return;
    void (^callback)(void) = self.onCancel;
    if (callback) callback();
}

@end