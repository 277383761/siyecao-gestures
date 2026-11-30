#import <Cocoa/Cocoa.h>
#import "TGConfig.h"

// 菜单栏弹出的手势管理面板（方案 A）：手势开关、删除、录制新手势
@interface TGPanelController : NSViewController

@property (nonatomic, strong) TGConfig *config;
@property (nonatomic, copy) void (^onRulesChanged)(void);         // 规则改变，需要重建识别器
@property (nonatomic, copy) void (^onRecordingChanged)(BOOL);     // 进入/退出录制模式
@property (nonatomic, copy) void (^onConfigFileRequested)(void);  // 打开配置文件（高级）

// 录制结果（来自识别器回调）
- (void)didRecordFingers:(int)fingers type:(NSString *)type direction:(NSString *)direction;

- (void)reloadRules;

@end
