// Included in the Desk implementation. One short browse per opened Network view.
-(void)stopSMBBrowser {
    NSNetServiceBrowser *browser=self.smbBrowser;
    self.smbBrowser=nil;
    browser.delegate=nil;
    [browser stop];
}
-(void)stopSMBResolver {
    NSNetService *service=self.smbResolving;
    self.smbResolving=nil;
    service.delegate=nil;
    [service stop];
}
-(void)leaveSMBNetwork {
    [self stopSMBBrowser]; [self stopSMBResolver];
    self.smbServices=nil; self.smbStatus=nil; self.smbStatusDetail=nil; ++self.smbHandoff;
}
-(void)setSMBStatus:(NSString *)status detail:(NSString *)detail {
    self.smbStatus=status; self.smbStatusDetail=detail;
    [self updateFileSummary];
}
-(void)showSMBRows {
    if(!wbIsNetworkBrowseURL(self.directory))return;
    NSMutableArray *rows=[NSMutableArray arrayWithCapacity:self.smbServices.count+1];
    [self.smbServices enumerateKeysAndObjectsUsingBlock:^(NSURL *url,NSNetService *service,BOOL *stop){
        [rows addObject:@{@"url":url,@"name":service.name,@"networkServer":@YES}];
    }];
    [rows addObject:@{@"url":wbSMBManualRowURL(),@"name":DL(@"smb.enter_address"),@"networkManual":@YES}];
    [self acceptRows:wbNamesSorted(rows)];
}
-(NSString *)smbResultsStatus {
    if(self.smbBrowser)return DL(@"smb.discovering");
    if(self.smbServices.count)return [NSString stringWithFormat:DL(@"smb.servers_found"),(unsigned long)self.smbServices.count];
    return DL(@"smb.none_found");
}
-(void)openSMBNetworkReplacingRows:(BOOL)replace {
    [self leaveSMBNetwork];
    self.smbServices=[NSMutableDictionary dictionary];
    self.loading=NO; self.refreshing=NO; self.listingBusy=NO; self.fileSummaryUnavailable=NO;
    if(replace){
        self.items=@[];
        [self.table deselectAll:nil]; [self.table reloadData];
        [self.table.enclosingScrollView.contentView scrollToPoint:NSZeroPoint];
    }
    self.caption.stringValue=DL(@"net.network");
    self.pathView.stringValue=@"";
    self.pathView.placeholderString=DL(@"smb.address_hint");
    self.pathView.toolTip=DL(@"smb.address_hint");
    if(!self.smoke){
        NSNetServiceBrowser *browser=[NSNetServiceBrowser new];
        self.smbBrowser=browser; browser.delegate=self; browser.includesPeerToPeer=NO;
        [browser searchForServicesOfType:@"_smb._tcp." inDomain:@"local."];
        __weak Desk *owner=self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,8*NSEC_PER_SEC),dispatch_get_main_queue(),^{
            Desk *desk=owner;
            if(desk.smbBrowser!=browser)return;
            [desk stopSMBBrowser];
            [desk showSMBRows];
        });
    }
    [self showSMBRows]; [self updateControls]; [self updateFileSummary];
}
-(void)netServiceBrowser:(NSNetServiceBrowser *)browser didFindService:(NSNetService *)service moreComing:(BOOL)more {
    if(browser!=self.smbBrowser)return;
    NSURL *key=wbSMBServiceRowURL(service);
    if(key && (self.smbServices.count<256 || self.smbServices[key]))self.smbServices[key]=service;
    if(!more)[self showSMBRows];
}
-(void)netServiceBrowser:(NSNetServiceBrowser *)browser didRemoveService:(NSNetService *)service moreComing:(BOOL)more {
    if(browser!=self.smbBrowser)return;
    NSURL *key=wbSMBServiceRowURL(service);
    if(key)[self.smbServices removeObjectForKey:key];
    if(!more)[self showSMBRows];
}
-(void)netServiceBrowser:(NSNetServiceBrowser *)browser didNotSearch:(NSDictionary<NSString *,NSNumber *> *)errorInfo {
    if(browser!=self.smbBrowser)return;
    [self stopSMBBrowser];
    [self setSMBStatus:DL(@"smb.browse_failed") detail:wbSMBErrorDetail(errorInfo)];
}
-(void)openFinderForSMBAddress:(NSURL *)address {
    if(!address || !wbIsNetworkBrowseURL(self.directory))return;
    [self stopSMBResolver];
    if(self.smoke){ self.testOpened=address; return; }
    NSWorkspace *workspace=NSWorkspace.sharedWorkspace;
    NSURL *finder=[workspace URLForApplicationWithBundleIdentifier:@"com.apple.finder"];
    if(!finder){
        [self setSMBStatus:DL(@"smb.finder_failed") detail:nil];
        return;
    }
    NSWorkspaceOpenConfiguration *config=[NSWorkspaceOpenConfiguration configuration]; config.activates=YES;
    config.addsToRecentItems=NO;
    NSUInteger ticket=++self.smbHandoff;
    [self setSMBStatus:DL(@"smb.opening_finder") detail:nil];
    __weak Desk *owner=self;
    [workspace openURLs:@[address] withApplicationAtURL:finder configuration:config
      completionHandler:^(NSRunningApplication *app,NSError *error){
        dispatch_async(dispatch_get_main_queue(),^{
            Desk *desk=owner;
            if(!desk || desk.smbHandoff!=ticket || !wbIsNetworkBrowseURL(desk.directory))return;
            NSString *detail=error?[NSString stringWithFormat:@"%@ (%ld)",error.domain,(long)error.code]:nil;
            [desk setSMBStatus:DL(error?@"smb.finder_failed":@"smb.finder_opened") detail:detail];
        });
    }];
}
-(void)openSMBRow:(NSDictionary *)entry {
    if(entry[@"networkManual"]){
        [self focusPath:nil];
        [self setSMBStatus:DL(@"smb.address_hint") detail:nil];
        return;
    }
    NSNetService *found=self.smbServices[entry[@"url"]];
    if(!found){
        [self setSMBStatus:DL(@"smb.server_gone") detail:nil];
        return;
    }
    if(self.smoke)return;
    [self stopSMBResolver]; ++self.smbHandoff;
    NSNetService *service=[[NSNetService alloc] initWithDomain:found.domain type:found.type name:found.name];
    self.smbResolving=service; service.delegate=self;
    [self setSMBStatus:DL(@"smb.resolving") detail:nil];
    [service resolveWithTimeout:6.0];
}
-(void)netServiceDidResolveAddress:(NSNetService *)service {
    if(service!=self.smbResolving)return;
    NSURL *address=wbSMBServiceAddress(service.hostName,service.port);
    [self stopSMBResolver];
    if(!address){ [self setSMBStatus:DL(@"smb.resolve_failed") detail:nil]; return; }
    [self openFinderForSMBAddress:address];
}
-(void)netService:(NSNetService *)service didNotResolve:(NSDictionary<NSString *,NSNumber *> *)errorInfo {
    if(service!=self.smbResolving)return;
    [self stopSMBResolver];
    [self setSMBStatus:DL(@"smb.resolve_failed") detail:wbSMBErrorDetail(errorInfo)];
}
