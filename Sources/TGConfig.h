#import <Foundation/Foundation.h>
#import "TGRule.h"

@interface TGConfig : NSObject

@property (nonatomic, copy) NSArray<TGRule *> *rules;
@property (nonatomic, assign) BOOL invertY;
@property (nonatomic, assign) BOOL logDetections;
@property (nonatomic, copy) NSString *path;

+ (instancetype)loadOrCreateDefault;
- (BOOL)reload;
- (BOOL)save;

@end
