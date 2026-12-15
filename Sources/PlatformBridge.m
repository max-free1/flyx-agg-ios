#import "PlatformBridge.h"

@implementation FLXPlatformBridge

- (BOOL)autoDetectInterfaceControl:(int32_t)fd error:(NSError **)error { return YES; }
- (void)clearDNSCache {}
- (BOOL)closeDefaultInterfaceMonitor:(id<LibboxInterfaceUpdateListener>)listener error:(NSError **)error { return YES; }
- (BOOL)findConnectionOwner:(int32_t)ipProtocol sourceAddress:(NSString *)sourceAddress sourcePort:(int32_t)sourcePort destinationAddress:(NSString *)destinationAddress destinationPort:(int32_t)destinationPort ret0_:(int32_t *)ret0_ error:(NSError **)error {
    if (ret0_) { *ret0_ = 0; }
    return NO;
}
- (id<LibboxNetworkInterfaceIterator>)getInterfaces:(NSError **)error { return nil; }
- (BOOL)includeAllNetworks { return NO; }
- (BOOL)openTun:(id<LibboxTunOptions>)options ret0_:(int32_t *)ret0_ error:(NSError **)error {
    if (ret0_) { *ret0_ = -1; }
    if (error) { *error = [NSError errorWithDomain:@"flyx.core" code:3 userInfo:@{NSLocalizedDescriptionKey: @"TUN 模式未启用"}]; }
    return NO;
}
- (NSString *)packageNameByUid:(int32_t)uid error:(NSError **)error { return @""; }
- (LibboxWIFIState *)readWIFIState { return nil; }
- (BOOL)sendNotification:(LibboxNotification *)notification error:(NSError **)error { return YES; }
- (BOOL)startDefaultInterfaceMonitor:(id<LibboxInterfaceUpdateListener>)listener error:(NSError **)error { return YES; }
- (BOOL)uidByPackageName:(NSString *)packageName ret0_:(int32_t *)ret0_ error:(NSError **)error {
    if (ret0_) { *ret0_ = 0; }
    return NO;
}
- (BOOL)underNetworkExtension { return NO; }
- (BOOL)usePlatformAutoDetectInterfaceControl { return NO; }
- (BOOL)usePlatformDefaultInterfaceMonitor { return NO; }
- (BOOL)usePlatformInterfaceGetter { return NO; }
- (BOOL)useProcFS { return NO; }
- (void)writeLog:(NSString *)message {
    if (self.onLog && message) { self.onLog(message); }
}

@end
