#import <Cocoa/Cocoa.h>
#import "TGRule.h"

NS_ASSUME_NONNULL_BEGIN

// 快捷键录制控件：点击后按下任意组合键
@interface TGKeyRecorderView : NSView

@property (nonatomic, assign) BOOL hasKey;
@property (nonatomic, assign) CGKeyCode keyCode;
@property (nonatomic, assign) CGEventFlags flags;
@property (nonatomic, copy, nullable) void (^onChange)(void);

- (void)setKeyCode:(CGKeyCode)code flags:(CGEventFlags)flags;
- (void)clearKey;

@end

NS_ASSUME_NONNULL_END