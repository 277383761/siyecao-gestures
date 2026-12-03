#import <Cocoa/Cocoa.h>
#import "TGConfig.h"

NS_ASSUME_NONNULL_BEGIN

@interface TGRuleEditorController : NSWindowController

- (instancetype)initWithRule:(nullable TGRule *)rule;

@property (nonatomic, assign) NSInteger ruleIndex;              // NSNotFound = 新建
@property (nonatomic, strong, nullable) TGAppContext *currentApp;
@property (nonatomic, copy, nullable) void (^onSave)(TGRule *rule);
@property (nonatomic, copy, nullable) void (^onCancel)(void);

@end

NS_ASSUME_NONNULL_END