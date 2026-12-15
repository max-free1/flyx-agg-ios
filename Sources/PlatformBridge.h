#import <Foundation/Foundation.h>
#import <Libbox/Libbox.h>

@interface FLXPlatformBridge : NSObject <LibboxPlatformInterface>
@property (nonatomic, copy) void (^onLog)(NSString *line);
@end
