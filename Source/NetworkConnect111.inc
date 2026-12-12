static NSString *const wbNetworkFavoritesKey=@"NetworkConnectFavorites";
static NSString *const wbNetworkLastAddressKey=@"NetworkConnectLastAddress";

-(NSUserDefaults *)networkConnectDefaults { return NSUserDefaults.standardUserDefaults; }
-(NSArray<NSString *> *)networkFavoriteAddresses {
    NSMutableOrderedSet<NSString *> *verified=[NSMutableOrderedSet orderedSet];
    for(id item in [[self networkConnectDefaults] arrayForKey:wbNetworkFavoritesKey]){
        if(![item isKindOfClass:NSString.class])continue;
        NSURL *url=wbCheckedSMBAddress(item);
        if(url)[verified addObject:url.absoluteString];
        if(verified.count>=128)break;
    }
    return verified.array;
}
-(NSString *)liveNetworkConnectAddress {
    return self.networkConnectAddress.currentEditor.string?:self.networkConnectAddress.stringValue?:@"";
}
-(void)refreshNetworkFavoritesSelecting:(NSString *)wanted {
    NSPopUpButton *pop=self.networkConnectFavorites;
    [pop removeAllItems];
    [pop addItemWithTitle:DL(@"smb.favorite_addresses")];
    NSInteger selected=0;
    for(NSString *address in [self networkFavoriteAddresses]){
        [pop addItemWithTitle:address];
        pop.lastItem.representedObject=address;
        if([address isEqualToString:wanted])selected=pop.numberOfItems-1;
    }
    [pop selectItemAtIndex:selected];
    self.networkFavoriteRemove.enabled=selected>0 && !self.networkConnectBusy;
}
-(void)selectedNetworkFavorite:(id)sender {
    NSString *address=self.networkConnectFavorites.selectedItem.representedObject;
    if(self.networkConnectBusy || !address.length)return;
    [self.networkConnectPanel makeFirstResponder:nil];
    self.networkConnectAddress.stringValue=address;
    self.networkConnectStatus.stringValue=@"";
    self.networkFavoriteRemove.enabled=YES;
    [self.networkConnectPanel makeFirstResponder:self.networkConnectAddress];
    NSText *editor=self.networkConnectAddress.currentEditor;
    [editor setSelectedRange:NSMakeRange(editor.string.length,0)];
}
-(void)addNetworkFavorite:(id)sender {
    if(self.networkConnectBusy)return;
    NSURL *url=wbCheckedSMBAddress([self liveNetworkConnectAddress]);
    if(!url){self.networkConnectStatus.stringValue=DL(@"smb.invalid_address");return;}
    NSMutableOrderedSet<NSString *> *favorites=[NSMutableOrderedSet orderedSetWithArray:[self networkFavoriteAddresses]];
    if(favorites.count>=128 && ![favorites containsObject:url.absoluteString])return;
    [favorites addObject:url.absoluteString];
    [[self networkConnectDefaults] setObject:favorites.array forKey:wbNetworkFavoritesKey];
    [self refreshNetworkFavoritesSelecting:url.absoluteString];
    self.networkConnectStatus.stringValue=@"";
}
-(void)removeNetworkFavorite:(id)sender {
    if(self.networkConnectBusy)return;
    NSString *address=self.networkConnectFavorites.selectedItem.representedObject;
    if(!address.length)return;
    NSMutableArray *values=[[self networkFavoriteAddresses] mutableCopy];
    [values removeObject:address];
    [[self networkConnectDefaults] setObject:values forKey:wbNetworkFavoritesKey];
    [self refreshNetworkFavoritesSelecting:nil];
}
-(void)rememberNetworkConnectDraft {
    NSString *value=[self liveNetworkConnectAddress];
    NSURL *url=wbCheckedSMBAddress(value);
    // Keep an ordinary unfinished edit only in memory. Never retain credentials.
    self.networkConnectDraft=url?value:(value.length<=4096 && ![value containsString:@"@"] &&
        ![value.lowercaseString containsString:@"%40"]?value:nil);
    if(url)[[self networkConnectDefaults] setObject:url.absoluteString forKey:wbNetworkLastAddressKey];
}
-(void)dismissNetworkConnect:(id)sender {
    if(self.networkConnectBusy)return;
    NSPanel *panel=self.networkConnectPanel;
    if(!panel)return;
    [self rememberNetworkConnectDraft];
    [self.window endSheet:panel];
    [panel orderOut:nil];
    self.networkConnectPanel=nil;
    self.networkConnectAddress=nil; self.networkConnectStatus=nil;
    self.networkConnectFavorites=nil; self.networkConnectButton=nil;
    self.networkFavoriteAdd=nil; self.networkFavoriteRemove=nil;
}
-(void)mountNetworkAddress:(NSURL *)url completion:(void (^)(int,NSArray<NSString *> *))completion {
    // NetAuth Agent handles all account prompting and Keychain behavior. No usernames or passwords pass from our code.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        CFArrayRef mounted=NULL;
        int code=NetFSMountURLSync((__bridge CFURLRef)url,NULL,NULL,NULL,NULL,NULL,&mounted);
        NSArray *paths=CFBridgingRelease(mounted);
        dispatch_async(dispatch_get_main_queue(),^{ completion(code,paths?:@[]); });
    });
}
-(void)setNetworkConnectControlsBusy:(BOOL)busy {
    self.networkConnectBusy=busy;
    self.networkConnectAddress.enabled=!busy; self.networkConnectFavorites.enabled=!busy;
    self.networkConnectButton.enabled=!busy; self.networkFavoriteAdd.enabled=!busy;
    self.networkFavoriteRemove.enabled=!busy && self.networkConnectFavorites.indexOfSelectedItem>0;
}
-(void)requestNetworkConnect:(id)sender {
    if(self.networkConnectBusy || !self.networkConnectPanel)return;
    NSURL *url=wbCheckedSMBAddress([self liveNetworkConnectAddress]);
    if(!url){self.networkConnectStatus.stringValue=DL(@"smb.invalid_address");return;}
    [self rememberNetworkConnectDraft];
    [self.networkConnectPanel makeFirstResponder:nil];
    [self setNetworkConnectControlsBusy:YES];
    self.networkMountURL=url;
    self.networkConnectStatus.stringValue=DL(@"smb.connecting");
    NSPanel *panel=self.networkConnectPanel;
    __weak WorkbenchApp *owner=self;
    [self mountNetworkAddress:url completion:^(int status,NSArray<NSString *> *mountpoints){
        WorkbenchApp *app=owner;
        if(!app || app.networkConnectPanel!=panel || app.networkMountURL!=url)return;
        app.networkMountURL=nil;
        [app setNetworkConnectControlsBusy:NO];
        if(status!=0){
            app.networkConnectStatus.stringValue=status==-128?@"":[NSString stringWithFormat:DL(@"smb.connect_failed"),status];
            [panel makeFirstResponder:app.networkConnectAddress];
            NSText *editor=app.networkConnectAddress.currentEditor;
            [editor setSelectedRange:NSMakeRange(editor.string.length,0)];
            return;
        }
        [app dismissNetworkConnect:nil];
        for(id path in mountpoints){
            if(![path isKindOfClass:NSString.class] || ![path hasPrefix:@"/"])continue;
            [app openDrawer:[NSURL fileURLWithPath:path isDirectory:YES] smoke:NO];
        }
    }];
}
-(void)connectToServer:(id)sender {
    if(self.networkConnectPanel || self.window.attachedSheet)return;
    NSPanel *panel=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,500,186)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    panel.title=DL(@"ui.connect_to_server"); panel.releasedWhenClosed=NO;
    NSView *body=panel.contentView;
    NSTextField *label=[NSTextField labelWithString:DL(@"smb.address_label")];
    label.frame=NSMakeRect(20,147,460,20); [body addSubview:label];
    NSTextField *address=[[NSTextField alloc] initWithFrame:NSMakeRect(20,115,460,25)];
    [address setAccessibilityLabel:label.stringValue];
    address.placeholderString=@"smb://server/share";
    NSString *persisted=[[self networkConnectDefaults] stringForKey:wbNetworkLastAddressKey];
    address.stringValue=self.networkConnectDraft?:wbCheckedSMBAddress(persisted).absoluteString?:@"";
    address.target=self; address.action=@selector(requestNetworkConnect:);
    address.cell.sendsActionOnEndEditing=NO; [body addSubview:address];
    NSPopUpButton *pop=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(20,80,386,28) pullsDown:NO];
    [pop setAccessibilityLabel:DL(@"smb.favorite_addresses")];
    pop.target=self; pop.action=@selector(selectedNetworkFavorite:); [body addSubview:pop];
    NSButton *plus=[NSButton buttonWithTitle:@"+" target:self action:@selector(addNetworkFavorite:)];
    plus.frame=NSMakeRect(410,80,32,28); plus.toolTip=DL(@"smb.add_address"); [plus setAccessibilityLabel:plus.toolTip]; [body addSubview:plus];
    NSButton *minus=[NSButton buttonWithTitle:@"−" target:self action:@selector(removeNetworkFavorite:)];
    minus.frame=NSMakeRect(448,80,32,28); minus.toolTip=DL(@"smb.remove_address"); [minus setAccessibilityLabel:minus.toolTip]; [body addSubview:minus];
    NSTextField *status=[NSTextField labelWithString:@""];
    status.textColor=NSColor.secondaryLabelColor; status.frame=NSMakeRect(20,48,460,23); [body addSubview:status];
    NSButton *cancel=[NSButton buttonWithTitle:DL(@"ui.cancel") target:self action:@selector(dismissNetworkConnect:)];
    cancel.frame=NSMakeRect(266,12,100,30); cancel.keyEquivalent=@"\e"; [body addSubview:cancel];
    NSButton *connect=[NSButton buttonWithTitle:DL(@"smb.connect") target:self action:@selector(requestNetworkConnect:)];
    connect.frame=NSMakeRect(376,12,106,30); connect.keyEquivalent=@"\r"; [body addSubview:connect];
    self.networkConnectPanel=panel; self.networkConnectAddress=address; self.networkConnectStatus=status;
    self.networkConnectFavorites=pop; self.networkConnectButton=connect;
    self.networkFavoriteAdd=plus; self.networkFavoriteRemove=minus;
    [self refreshNetworkFavoritesSelecting:nil];
    [self.window beginSheet:panel completionHandler:nil];
    [panel makeFirstResponder:address];
    NSText *editor=address.currentEditor;
    [editor setSelectedRange:NSMakeRange(editor.string.length,0)];
}
