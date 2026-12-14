#import "TunnelBridge.h"

@implementation FLXTunnelBridge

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
    // 从系统给扩展的 packetFlow 里取出 utun fd（这是 NE 真正在用的接口）。
    @try {
        if (self.provider) {
            id flow = [self.provider valueForKey:@"packetFlow"];
            if (flow) {
                NSNumber *fdNumber = [flow valueForKeyPath:@"socket.fileDescriptor"];
                if (fdNumber && fdNumber.intValue >= 0) {
                    if (ret0_) { *ret0_ = fdNumber.intValue; }
                    return YES;
                }
            }
        }
    } @catch (__unused NSException *exception) {
        // 拿不到内部 fd 时退回自己打开的 utun
    }
    if (self.utunFD < 0) {
        if (error) { *error = [NSError errorWithDomain:@"flyx.tunnel" code:4 userInfo:@{NSLocalizedDescriptionKey: @"utun 打开失败"}]; }
        return NO;
    }
    if (ret0_) { *ret0_ = self.utunFD; }
    return YES;
}
- (NSString *)packageNameByUid:(int32_t)uid error:(NSError **)error { return @""; }
- (LibboxWIFIState *)readWIFIState { return nil; }
- (BOOL)sendNotification:(LibboxNotification *)notification error:(NSError **)error { return YES; }
- (BOOL)startDefaultInterfaceMonitor:(id<LibboxInterfaceUpdateListener>)listener error:(NSError **)error { return YES; }
- (BOOL)uidByPackageName:(NSString *)packageName ret0_:(int32_t *)ret0_ error:(NSError **)error { if (ret0_) { *ret0_ = 0; } return NO; }
- (BOOL)underNetworkExtension { return YES; }
- (BOOL)usePlatformAutoDetectInterfaceControl { return NO; }
- (BOOL)usePlatformDefaultInterfaceMonitor { return NO; }
- (BOOL)usePlatformInterfaceGetter { return NO; }
- (BOOL)useProcFS { return NO; }
- (void)writeLog:(NSString *)message {}

@end
