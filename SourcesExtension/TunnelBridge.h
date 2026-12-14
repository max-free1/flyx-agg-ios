#import <Foundation/Foundation.h>
#import <Libbox/Libbox.h>

@interface FLXTunnelBridge : NSObject <LibboxPlatformInterface>
@property (nonatomic, assign) int32_t utunFD;
@end
