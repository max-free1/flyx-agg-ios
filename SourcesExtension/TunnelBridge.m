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
    if (!options) {
        if (error) { *error = [NSError errorWithDomain:@"flyx.tunnel" code:4 userInfo:@{NSLocalizedDescriptionKey: @"缺少 TunOptions"}]; }
        return NO;
    }
    NEPacketTunnelProvider *provider = self.provider;
    if (!provider) {
        if (error) { *error = [NSError errorWithDomain:@"flyx.tunnel" code:4 userInfo:@{NSLocalizedDescriptionKey: @"没有 provider"}]; }
        return NO;
    }

    // 用 libbox 给的参数构造隧道设置（和 sing-box 官方客户端一致）。
    NEPacketTunnelNetworkSettings *settings = [[NEPacketTunnelNetworkSettings alloc] initWithTunnelRemoteAddress:@"172.19.0.1"];
    settings.mtu = @(options.getMTU);
    id<LibboxRoutePrefixIterator> prefixes = [options getInet4Address];
    NSMutableArray<NSString *> *addresses = [NSMutableArray array];
    NSMutableArray<NSString *> *masks = [NSMutableArray array];
    while (prefixes && [prefixes hasNext]) {
        LibboxRoutePrefix *prefix = [prefixes next];
        if (prefix) {
            [addresses addObject:prefix.address];
            [masks addObject:prefix.mask];
        }
    }
    if (addresses.count == 0) {
        [addresses addObject:@"172.19.0.1"];
        [masks addObject:@"255.255.255.252"];
    }
    NEIPv4Settings *ipv4 = [[NEIPv4Settings alloc] initWithAddresses:addresses subnetMasks:masks];
    ipv4.includedRoutes = @[[NEIPv4Route defaultRoute]];
    settings.ipv4Settings = ipv4;
    settings.dnsSettings = [[NEDNSSettings alloc] initWithServers:@[@"1.1.1.1", @"8.8.8.8"]];
    if (settings.dnsSettings) {
        settings.dnsSettings.matchDomains = @[@""];
    }

    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    __block NSError *setError = nil;
    [provider setTunnelNetworkSettings:settings completionHandler:^(NSError * _Nullable err) {
        setError = err;
        dispatch_semaphore_signal(sem);
    }];
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)));
    if (setError) {
        if (error) { *error = setError; }
        return NO;
    }

    @try {
        id flow = [provider valueForKey:@"packetFlow"];
        if (flow) {
            NSNumber *fdNumber = [flow valueForKeyPath:@"socket.fileDescriptor"];
            if (fdNumber && fdNumber.intValue >= 0) {
                if (ret0_) { *ret0_ = fdNumber.intValue; }
                return YES;
            }
        }
    } @catch (__unused NSException *exception) {
        // 拿不到 fd 时退回自己打开的 utun
    }
    if (self.utunFD >= 0) {
        if (ret0_) { *ret0_ = self.utunFD; }
        return YES;
    }
    if (error) { *error = [NSError errorWithDomain:@"flyx.tunnel" code:5 userInfo:@{NSLocalizedDescriptionKey: @"无法获取 utun fd"}]; }
    return NO;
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
