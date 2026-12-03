#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// 动作预设（编辑器里的「常用动作」下拉）
NSArray<NSDictionary *> *TGActionPresets(void);   // @{ title, action }

// 整体手势预设（面板里的「预设」菜单，一键添加并继续编辑）
NSArray<NSDictionary *> *TGGesturePresets(void);  // @{ title, rule }

NS_ASSUME_NONNULL_END