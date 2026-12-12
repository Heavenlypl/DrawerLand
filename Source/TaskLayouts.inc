// Saved task layouts are separate from the automatic last-session record.
static NSString *const wbShowStarterLayoutKey=@"ShowStarterLayout111";
static NSString *const wbTaskLayoutCountKey=@"VisibleTaskLayouts";
static NSString *const wbTaskLayoutSlotsKey=@"WorkbenchTaskLayouts";
static const NSInteger wbTaskLayoutMin=1, wbTaskLayoutMax=10, wbTaskLayoutDefault=3;

-(NSUserDefaults *)taskLayoutDefaults { return NSUserDefaults.standardUserDefaults; }
-(NSInteger)taskLayoutCount {
    id raw=[[self taskLayoutDefaults] objectForKey:wbTaskLayoutCountKey];
    return [raw isKindOfClass:NSNumber.class]?MIN(wbTaskLayoutMax,MAX(wbTaskLayoutMin,[raw integerValue])):wbTaskLayoutDefault;
}
-(NSDictionary *)taskLayoutForSlot:(NSInteger)slot {
    if(slot<wbTaskLayoutMin || slot>wbTaskLayoutMax)return @{};
    id value=[[self taskLayoutDefaults] dictionaryForKey:wbTaskLayoutSlotsKey][@(slot).stringValue];
    return [value isKindOfClass:NSDictionary.class]?value:@{};
}
-(BOOL)hasSavedTaskLayout111 {
    for(NSInteger n=wbTaskLayoutMin;n<=wbTaskLayoutMax;n++)if([self taskLayoutSnapshotAtSlot:n].count)return YES;
    return NO;
}
-(BOOL)showStarterLayoutEnabled{
    id configured=[[self taskLayoutDefaults] objectForKey:wbShowStarterLayoutKey];
    return [configured isKindOfClass:NSNumber.class]?[configured boolValue]:![self hasSavedTaskLayout111];
}
-(NSString *)taskLayoutName:(NSInteger)slot {
    id name=[self taskLayoutForSlot:slot][@"name"];
    return [name isKindOfClass:NSString.class] && [name length]?name:
        [NSString stringWithFormat:DL(@"task.slot"),(long)slot];
}
-(NSArray *)taskLayoutSnapshotAtSlot:(NSInteger)slot {
    id value=[self taskLayoutForSlot:slot][@"listers"];
    return [value isKindOfClass:NSArray.class]?value:@[];
}
-(void)setTaskLayoutValue:(id)value key:(NSString *)key slot:(NSInteger)slot {
    if(slot<wbTaskLayoutMin || slot>wbTaskLayoutMax || !value)return;
    NSUserDefaults *ud=[self taskLayoutDefaults];
    NSMutableDictionary *slots=[[ud dictionaryForKey:wbTaskLayoutSlotsKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableDictionary *record=[[self taskLayoutForSlot:slot] mutableCopy];
    record[key]=value;
    slots[@(slot).stringValue]=record;
    [ud setObject:slots forKey:wbTaskLayoutSlotsKey];
    [self rebuildTaskLayoutDock];
}
-(BOOL)storeTaskLayout:(NSInteger)slot {
    if(slot<1 || slot>[self taskLayoutCount])return NO;
    NSArray *snap=[self listerSessionSnapshot];
    if(!snap.count)return NO;  // Empty desktop must not erase a saved layout.
    BOOL first=![self hasSavedTaskLayout111];
    [self setTaskLayoutValue:snap key:@"listers" slot:slot];
    if(first){
        [[self taskLayoutDefaults] setBool:NO forKey:wbShowStarterLayoutKey];
        self.showStarterLayoutCheck.state=NSControlStateValueOff;
    }
    return YES;
}
-(BOOL)storeTaskLayoutName:(NSString *)name slot:(NSInteger)slot {
    if(slot<1 || slot>[self taskLayoutCount])return NO;
    NSString *clean=[name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if(!clean.length || clean.length>64 ||
       [clean rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)return NO;
    [self setTaskLayoutValue:clean key:@"name" slot:slot];
    return YES;
}
-(void)taskLayoutNotice:(NSString *)title detail:(NSString *)detail {
    if(!self.window || self.window.attachedSheet){NSBeep();return;}
    NSAlert *alert=[NSAlert new]; alert.messageText=title; alert.informativeText=detail;
    [alert addButtonWithTitle:@"OK"];
    [alert beginSheetModalForWindow:self.window completionHandler:nil];
}
// Validate the real filesystem, not the cached listing. In particular a stale
// mount-point folder under /Volumes must not become a writable local target.
static int wbTaskLayoutDirectoryError(NSURL *url) {
    NSURL *standard=url.URLByStandardizingPath;
    NSString *path=standard.path;
    NSArray<NSString *> *parts=path.pathComponents;
    BOOL isMountPath=parts.count>2 && [parts[1] isEqualToString:@"Volumes"];
    NSString *mountRoot=isMountPath?[@"/Volumes" stringByAppendingPathComponent:parts[2]]:nil;
    const char *native=standard.fileSystemRepresentation;
    if(!native)return EINVAL;
    // Do not open an absent remote volume based on a remembered directory alone.
    if(mountRoot){
        struct statfs rootFS;
        if(statfs(mountRoot.fileSystemRepresentation,&rootFS)!=0)return errno ?: ENODEV;
        NSString *actual=[[NSFileManager defaultManager] stringWithFileSystemRepresentation:rootFS.f_mntonname
            length:strnlen(rootFS.f_mntonname,sizeof(rootFS.f_mntonname))];
        if(![actual isEqualToString:mountRoot])return ENODEV;
    }
    int fd=open(native,O_RDONLY|O_DIRECTORY|O_CLOEXEC);
    if(fd<0)return errno ?: EIO;
    int reason=access(native,R_OK|X_OK)==0?0:(errno ?: EACCES);
    close(fd);
    return reason;
}
-(NSArray<Desk *> *)previousTaskLayoutListers {
    NSObject *token=self.currentTaskLayoutOwner;
    if(!token)return @[];
    NSMutableArray<Desk *> *prior=[NSMutableArray array];
    for(Desk *desk in self.drawers)
        if(desk.taskLayoutOwner==token && desk.pane.superview)[prior addObject:desk];
    return prior;
}
-(NSString *)taskLayoutSwitchBlockerIn:(NSArray<Desk *> *)previous {
    for(Desk *desk in previous){
        if(desk.transferJob || desk.externalDropPending)return DL(@"task.busy_transfer");
        if(desk.deleteBusy)return DL(@"task.busy_delete");
        if(desk.newFolderBusy || desk.inlineNewFolderEditor)return DL(@"task.busy_new_folder");
        if(desk.shortcutRenameBusy)return DL(@"task.busy_rename");
        if(desk.fileDecisionIsConfirmation)return DL(@"task.busy_decision");
    }
    return nil;
}
-(void)openTaskLayout:(NSButton *)sender {
    NSInteger slot=sender.tag;
    if(slot<1 || slot>[self taskLayoutCount])return;
    if(self.pendingTaskLayoutProbe){NSBeep();return;}
    NSArray *snap=[self taskLayoutSnapshotAtSlot:slot];
    NSString *name=[self taskLayoutName:slot];
    if(!snap.count){[self taskLayoutNotice:name detail:DL(@"task.empty")];return;}
    if(snap.count>64){[self taskLayoutNotice:name detail:DL(@"task.no_valid_listers")];return;}
    NSMutableArray<NSURL *> *urls=[NSMutableArray arrayWithCapacity:snap.count];
    NSMutableArray<NSValue *> *frames=[NSMutableArray arrayWithCapacity:snap.count];
    for(id entry in snap){
        NSRect frame=NSZeroRect;
        NSURL *url=wbListerSnapshotEntry(entry,&frame);
        if(!url){[self taskLayoutNotice:name detail:DL(@"task.no_valid_listers")];return;}
        [urls addObject:url]; [frames addObject:[NSValue valueWithRect:frame]];
    }
    NSString *blocked=[self taskLayoutSwitchBlockerIn:[self previousTaskLayoutListers]];
    if(blocked){[self taskLayoutNotice:name detail:blocked];return;}
    NSObject *probe=[NSObject new];
    self.pendingTaskLayoutProbe=probe;
    __weak WorkbenchApp *weakSelf=self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSURL *unavailable=nil; int reason=0;
        for(NSURL *url in urls){
            if(isComputer(url))continue;
            reason=wbTaskLayoutDirectoryError(url);
            if(reason){unavailable=url;break;}
        }
        dispatch_async(dispatch_get_main_queue(),^{
            WorkbenchApp *app=weakSelf;
            if(!app || app.pendingTaskLayoutProbe!=probe)return;
            app.pendingTaskLayoutProbe=nil;
            if(!app.window || !app.desktop || app.window.attachedSheet)return;
            if(slot>[app taskLayoutCount] || ![[app taskLayoutSnapshotAtSlot:slot] isEqualToArray:snap]){
                [app taskLayoutNotice:name detail:DL(@"task.updated_during_check")];return;
            }
            if(unavailable){
                NSString *error=[NSError errorWithDomain:NSPOSIXErrorDomain code:reason userInfo:nil].localizedDescription;
                [app taskLayoutNotice:name detail:[NSString stringWithFormat:DL(@"task.directory_unavailable"),unavailable.path,error,reason]];
                return;
            }
            NSArray<Desk *> *previous=[app previousTaskLayoutListers];
            NSString *why=[app taskLayoutSwitchBlockerIn:previous];
            if(why){[app taskLayoutNotice:name detail:why];return;}
            // A linked neighbour may be unrelated to this layout. Disable only
            // shared X for the closing window and use the standard cleanup path.
            for(Desk *desk in previous)[desk.pane invalidateSharedClose];
            for(Desk *desk in previous)[desk close:nil];
            NSObject *owner=[NSObject new];
            app.currentTaskLayoutOwner=owner;
            NSMutableArray *panes=[NSMutableArray arrayWithCapacity:urls.count];
            for(NSUInteger i=0;i<urls.count;i++){
                Desk *desk=[app restoreListerSnapshotEntry:snap[i] URL:urls[i] frame:frames[i].rectValue owner:owner];
                [panes addObject:desk.pane ?: NSNull.null];
            }
            wbRestoreListerSnapshotLinks(snap,panes);
        });
    });
}
-(NSMenu *)taskLayoutMenuForSlot:(NSInteger)slot {
    NSMenu *menu=[[NSMenu alloc] initWithTitle:[self taskLayoutName:slot]];
    NSMenuItem *save=[menu addItemWithTitle:DL(@"task.save") action:@selector(saveTaskLayoutFromMenu:) keyEquivalent:@""];
    save.target=self; save.tag=slot;
    NSMenuItem *rename=[menu addItemWithTitle:DL(@"task.rename") action:@selector(renameTaskLayoutFromMenu:) keyEquivalent:@""];
    rename.target=self; rename.tag=slot;
    return menu;
}
-(void)showTaskLayoutMenu:(NSButton *)sender {
    [[self taskLayoutMenuForSlot:sender.tag] popUpMenuPositioningItem:nil
        atLocation:NSMakePoint(0,NSHeight(sender.bounds)) inView:sender];
}
-(void)saveTaskLayoutFromMenu:(NSMenuItem *)sender {
    if(![self storeTaskLayout:sender.tag])
        [self taskLayoutNotice:DL(@"task.not_saved") detail:DL(@"task.open_listers")];
}
-(void)renameTaskLayoutFromMenu:(NSMenuItem *)sender {
    NSInteger slot=sender.tag;
    if(slot<1 || slot>[self taskLayoutCount] || self.window.attachedSheet || !self.window)return;
    NSAlert *alert=[NSAlert new]; alert.messageText=DL(@"task.rename");
    alert.informativeText=DL(@"task.name_limit");
    [alert addButtonWithTitle:DL(@"ui.save")]; [alert addButtonWithTitle:DL(@"ui.cancel")];
    NSTextField *field=[[NSTextField alloc] initWithFrame:NSMakeRect(0,0,290,24)];
    field.stringValue=[self taskLayoutName:slot]; field.accessibilityLabel=DL(@"task.rename");
    alert.accessoryView=field; alert.window.initialFirstResponder=field;
    __weak WorkbenchApp *owner=self;
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result){
        if(result!=NSAlertFirstButtonReturn)return;
        if(![owner storeTaskLayoutName:field.stringValue slot:slot])
            dispatch_async(dispatch_get_main_queue(),^{[owner taskLayoutNotice:DL(@"task.invalid_name") detail:DL(@"task.name_limit")];});
    }];
}
-(void)rebuildTaskLayoutDock {
    if(!self.desktop || self.sidebarScroll.superview!=self.desktop)return;
    if(!self.taskLayoutDock){
        self.taskLayoutDock=[[NSView alloc] initWithFrame:NSZeroRect];
        self.taskLayoutScroll=[[NSScrollView alloc] initWithFrame:NSZeroRect];
        self.taskLayoutScroll.drawsBackground=NO;
        self.taskLayoutScroll.borderType=NSNoBorder;
        self.taskLayoutScroll.hasVerticalScroller=YES;
        self.taskLayoutScroll.autohidesScrollers=YES;
        self.taskLayoutScroll.scrollerStyle=NSScrollerStyleOverlay;
        [self.taskLayoutDock addSubview:self.taskLayoutScroll];
        self.taskLayoutHeading=label(DL(@"task.heading"),10,NSFontWeightBold,
            wbThemeColor(WBThemeSidebarHeading),NSZeroRect);
        [self.taskLayoutDock addSubview:self.taskLayoutHeading];
        [self.desktop addSubview:self.taskLayoutDock positioned:NSWindowAbove relativeTo:self.sidebarScroll];
    }
    NSInteger slots=[self taskLayoutCount];
    SidebarSurface *doc=[[SidebarSurface alloc] initWithFrame:NSMakeRect(0,0,176,slots*31+2)];
    for(NSInteger n=1;n<=slots;n++){
        BOOL configured=[self taskLayoutSnapshotAtSlot:n].count!=0;
        NSString *name=[self taskLayoutName:n];
        WBActionButton *b=actionButton(name,self,@selector(openTaskLayout:),NSMakeRect(8,1+(slots-n)*31,159,29),doc,0);
        b.tag=n;
        b.bezelStyle=NSBezelStyleRegularSquare; b.alignment=NSTextAlignmentLeft; b.lineBreakMode=NSLineBreakByTruncatingMiddle;
        b.secondaryAction=@selector(showTaskLayoutMenu:);
        b.image=[[NSImage imageWithSystemSymbolName:configured?@"rectangle.3.group.fill":@"rectangle.3.group" accessibilityDescription:nil]
            imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:15 weight:NSFontWeightMedium]];
        b.imagePosition=NSImageLeading; b.contentTintColor=wbThemeColor(WBThemeSidebarDrawers);
        b.toolTip=[NSString stringWithFormat:@"%@ — %@",name,DL(@"task.tip")];
        b.accessibilityLabel=name;
    }
    self.taskLayoutScroll.documentView=doc;
    [self layoutTaskLayoutDock];
    NSClipView *clip=self.taskLayoutScroll.contentView;
    [clip scrollToPoint:[clip constrainBoundsRect:NSMakeRect(0,NSHeight(doc.frame),NSWidth(clip.bounds),NSHeight(clip.bounds))].origin];
    [self.taskLayoutScroll reflectScrolledClipView:clip];
}
-(void)layoutTaskLayoutDock {
    if(!self.taskLayoutDock || !self.desktop)return;
    CGFloat bottom=[self safeDesktopBottom], available=MAX(0,NSHeight(self.desktop.bounds)-51-bottom);
    CGFloat desired=[self taskLayoutCount]*31+25;
    CGFloat footer=MIN(desired,floor(available*.5));
    self.taskLayoutDock.frame=NSMakeRect(2,bottom,179,footer);
    self.taskLayoutDock.hidden=footer<45;
    if(self.taskLayoutDock.hidden)footer=0;
    self.taskLayoutHeading.frame=NSMakeRect(13,MAX(0,footer-19),151,16);
    self.taskLayoutScroll.frame=NSMakeRect(0,0,179,MAX(0,footer-22));
    self.sidebarScroll.frame=NSMakeRect(2,bottom+footer,179,MAX(0,available-footer));
}

