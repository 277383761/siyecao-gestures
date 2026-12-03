#import "TGKeyRecorderView.h"

@implementation TGKeyRecorderView {
    BOOL _capturing;
    CGEventFlags _liveModifiers;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        self.wantsLayer = YES;
        _liveModifiers = 0;
    }
    return self;
}

- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)becomeFirstResponder { [self setNeedsDisplay:YES]; return YES; }
- (BOOL)resignFirstResponder { _capturing = NO; [self setNeedsDisplay:YES]; return YES; }

- (void)setKeyCode:(CGKeyCode)code flags:(CGEventFlags)flags {
    _hasKey = YES;
    _keyCode = code;
    _flags = flags & TGModifierMask;
    _capturing = NO;
    [self setNeedsDisplay:YES];
}

- (void)clearKey {
    _hasKey = NO;
    _keyCode = 0;
    _flags = 0;
    _liveModifiers = 0;
    _capturing = NO;
    [self setNeedsDisplay:YES];
    if (self.onChange) self.onChange();
}

- (void)mouseDown:(NSEvent *)event {
    [self.window makeFirstResponder:self];
    _capturing = YES;
    _liveModifiers = 0;
    [self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)dirtyRect {
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 1, 1)
                                                        xRadius:6 yRadius:6];
    NSColor *bg = _capturing ? [[NSColor controlAccentColor] colorWithAlphaComponent:0.12]
                             : [NSColor controlBackgroundColor];
    [bg setFill];
    [path fill];
    NSColor *border = _capturing ? [NSColor controlAccentColor] : [NSColor separatorColor];
    [border setStroke];
    path.lineWidth = 1;
    [path stroke];

    NSString *text = nil;
    NSColor *color = [NSColor secondaryLabelColor];
    NSFont *font = [NSFont systemFontOfSize:12];
    if (_capturing) {
        text = _liveModifiers ? [NSString stringWithFormat:@"%@ … 再按一个键", TGModifierSymbols(_liveModifiers)]
                              : @"请按下快捷键…（Esc 清除）";
        color = [NSColor controlAccentColor];
    } else if (_hasKey) {
        text = [NSString stringWithFormat:@"%@%@",
                TGModifierSymbols(_flags), TGKeyDisplayName(TGKeyNameForCode(_keyCode))];
        color = [NSColor labelColor];
        font = [NSFont monospacedSystemFontOfSize:14 weight:NSFontWeightMedium];
    } else {
        text = @"点击后录制快捷键";
    }

    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
    ps.alignment = NSTextAlignmentCenter;
    ps.lineBreakMode = NSLineBreakByTruncatingTail;
    NSDictionary *attrs = @{ NSFontAttributeName: font,
                             NSForegroundColorAttributeName: color,
                             NSParagraphStyleAttributeName: ps };
    NSRect textRect = NSInsetRect(self.bounds, 8, 6);
    textRect.size.height = 18;
    textRect.origin.y = NSMidY(self.bounds) - 9;
    [text drawInRect:textRect withAttributes:attrs];
}

- (void)keyDown:(NSEvent *)event {
    if (event.keyCode == 53) {   // Esc 清除
        [self clearKey];
        return;
    }
    if (!_capturing) {
        _capturing = YES;
    }
    _flags = event.modifierFlags & TGModifierMask;
    _keyCode = event.keyCode;
    _hasKey = YES;
    _capturing = NO;
    _liveModifiers = 0;
    [self setNeedsDisplay:YES];
    if (self.onChange) self.onChange();
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    if (event.type == NSEventTypeKeyDown) {
        [self keyDown:event];
        return YES;
    }
    return NO;
}

- (void)flagsChanged:(NSEvent *)event {
    if (!_capturing) return;
    _liveModifiers = event.modifierFlags & TGModifierMask;
    [self setNeedsDisplay:YES];
}

@end