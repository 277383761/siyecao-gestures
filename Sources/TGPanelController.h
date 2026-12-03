#import <Cocoa/Cocoa.h>
#import "TGConfig.h"
#import "TGAppContext.h"

NS_ASSUME_NONNULL_BEGIN

// 菜单栏弹出的手势管理面板：列表、开关、删除、录制、预设、按应用新建
@interface TGPanelController : NSViewController

@property (nonatomic, strong) TGConfig *config;
@property (nonatomic, copy, nullable) void (^onRulesChanged)(void);
@property (nonatomic, copy, nullable) void (^onRecordingChanged)(BOOL recording);
@property (nonatomic, copy, nullable) void (^onConfigFileRequested)(void);
@property (nonatomic, copy, nullable) TGAppContext *(^currentAppProvider)(void);

- (void)reloadRules;

// 录制结果（来自识别器回调）
- (void)didRecordFingers:(int)fingers
                    type:(NSString *)type
               direction:(NSString *)direction
                    edge:(NSString *)edge;

@end

NS_ASSUME_NONNULL_END