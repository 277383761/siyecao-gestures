#import <Foundation/Foundation.h>
#import "TGRule.h"

// 执行规则定义的动作：发送快捷键 / 鼠标按键
BOOL TGAccessibilityGranted(void);
void TGRequestAccessibility(void);
void TGPerformAction(TGRule *rule);
