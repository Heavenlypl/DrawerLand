#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(condition,n) do { if(!(condition)){fprintf(stderr,"ListerToolbarSmoke: case %d, line %d\n",n,__LINE__);return n;} } while(0)

static BOOL spin(BOOL (^ready)(void)) {
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:8];
    while(!ready() && [deadline timeIntervalSinceNow]>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.015]];
    return ready();
}

static NSTextField *fieldForName(NSView *view) {
    if([view isKindOfClass:NSTextField.class] && [(NSTextField *)view isEditable])return (NSTextField *)view;
    for(NSView *child in view.subviews){NSTextField *found=fieldForName(child);if(found)return found;}
    return nil;
}
static NSButton *buttonNamed(NSView *view,NSString *title) {
    if([view isKindOfClass:NSButton.class] && [[(NSButton *)view title] isEqualToString:title])return (NSButton *)view;
    for(NSView *child in view.subviews){NSButton *found=buttonNamed(child,title);if(found)return found;}
    return nil;
}
static BOOL submit(Desk *desk,NSString *name) {
    NSWindow *sheet=desk.window.attachedSheet;
    NSTextField *field=fieldForName(sheet.contentView);
    NSButton *button=buttonNamed(sheet.contentView,DL(@"ui.new_folder_create"));
    if(!field || !button)return NO;
    field.stringValue=name;
    [sheet makeFirstResponder:button]; [button performClick:nil];
    return YES;
}
static NSEvent *eventForHover(NSView *view) {
    NSPoint pos=[view convertPoint:NSMakePoint(NSMidX(view.bounds),NSMidY(view.bounds)) toView:nil];
    return [NSEvent enterExitEventWithType:NSEventTypeMouseEntered location:pos modifierFlags:0
        timestamp:0 windowNumber:view.window.windowNumber context:nil eventNumber:0 trackingNumber:1 userData:NULL];
}

int main(int argc,char **argv){
 @autoreleasepool {
    if(argc!=2)return 2;
    DLStart(@"en");
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    folderCache=[NSCache new]; wbRecentPaths=[NSMutableOrderedSet orderedSet]; wbMountedShares=@{};
    wbListQueue=[NSOperationQueue new]; wbListQueue.maxConcurrentOperationCount=3;
    sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    wbShareQueue=dispatch_queue_create("listertoolbar.synthetic.shares",DISPATCH_QUEUE_SERIAL);
    NSURL *tmp=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES].URLByStandardizingPath;
    NSURL *root=[tmp URLByAppendingPathComponent:@"List" isDirectory:YES];
    NSFileManager *fm=NSFileManager.defaultManager;
    NSError *error=nil;
    CHECK([fm createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:&error],3);
    NSURL *existing=[root URLByAppendingPathComponent:@"Existing.txt"];
    CHECK([@"untouched" writeToURL:existing atomically:NO encoding:NSUTF8StringEncoding error:&error],4);
    int fd=open(root.fileSystemRepresentation,O_RDONLY|O_DIRECTORY|O_CLOEXEC);
    CHECK(fd>=0,5);
    CHECK(!wbValidNewFolderName(@"../outside") && !wbValidNewFolderName(@".") &&
          !wbValidNewFolderName(@" ") && !wbValidNewFolderName(@"slash/name") &&
          !wbValidNewFolderName(@"bad:name") && !wbValidNewFolderName(@"line\nbreak") && wbValidNewFolderName(@"Zażółć"),6);
    CHECK(!wbCreateFolderAt(fd,root,@"Existing.txt",&error) && error.code==EEXIST,7);
    CHECK([[@"untouched" dataUsingEncoding:NSUTF8StringEncoding] isEqual:[NSData dataWithContentsOfURL:existing]],8);
    CHECK(!wbCreateFolderAt(fd,root,@"../outside",&error) && error.code==EINVAL,9);
    NSURL *stale=[tmp URLByAppendingPathComponent:@"Stale" isDirectory:YES];
    NSURL *moved=[tmp URLByAppendingPathComponent:@"Moved" isDirectory:YES];
    CHECK([fm createDirectoryAtURL:stale withIntermediateDirectories:NO attributes:nil error:&error],10);
    int staleFD=open(stale.fileSystemRepresentation,O_RDONLY|O_DIRECTORY|O_CLOEXEC);
    CHECK(staleFD>=0,11);
    CHECK([fm moveItemAtURL:stale toURL:moved error:&error] &&
          [fm createDirectoryAtURL:stale withIntermediateDirectories:NO attributes:nil error:&error],12);
    CHECK(!wbCreateFolderAt(staleFD,stale,@"Never",&error) && error.code==ESTALE &&
          ![fm fileExistsAtPath:[[stale URLByAppendingPathComponent:@"Never"] path]] &&
          ![fm fileExistsAtPath:[[moved URLByAppendingPathComponent:@"Never"] path]],13);
    close(staleFD);close(fd);
    CHECK([wbNewFolderErrorDetail(wbNewFolderError(EACCES)) isEqualToString:DL(@"ui.new_folder_not_writable")],14);

    WorkbenchApp *app=[WorkbenchApp new];
    app.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,800,540) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    app.desktop=[[NSView alloc] initWithFrame:app.window.contentView.bounds];
    app.window.contentView=app.desktop;
    Desk *desk=[Desk new]; app.drawers=[NSMutableArray arrayWithObject:desk]; app.active=desk;
    desk.window=app.window; desk.smoke=YES;
    [desk buildIn:app.desktop frame:NSMakeRect(0,0,360,470)];
    [app.window orderFront:nil];
    CHECK(!desk.folderCreateButton.enabled,15);
    [desk navigate:root remember:NO completion:nil];
    CHECK(spin(^BOOL{return desk.listLoaded && !desk.listingBusy;}) && desk.items.count==1 && desk.folderCreateButton.enabled,16);
    NSArray *iconButtons=@[desk.roleCopyButton,desk.roleMoveButton,desk.folderCreateButton];
    for(NSButton *button in iconButtons){
        CHECK(button.title.length==0 && button.image!=nil && button.imagePosition==NSImageOnly &&
              NSWidth(button.frame)<=49 && button.accessibilityLabel.length && !button.toolTip.length,17);
    }
    [desk updateDriveStrip:@[]];
    CHECK(NSMaxX(desk.folderCreateButton.frame)<NSMinX(desk.driveStrip.frame) &&
          NSWidth(desk.driveStrip.frame)>=40 && NSMaxX([desk.table rectOfColumn:2])<=NSWidth(desk.table.enclosingScrollView.contentView.bounds)+1,18);

    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    NSDictionary *saved=[ud volatileDomainForName:NSArgumentDomain] ?: @{};
    NSMutableDictionary *test=[saved mutableCopy];
    [test removeObjectForKey:wbListerActionHintsKey];[test removeObjectForKey:wbListerDriveHintsKey];
    [ud setVolatileDomain:test forName:NSArgumentDomain];
    CHECK(wbListerHintsEnabled([[NSUserDefaults alloc] initWithSuiteName:@"drawerland.synthetic.toolbar.103"],wbListerActionHintsKey),19);
    WBToolbarHoverButton *drive=desk.driveStrip.documentView.subviews.firstObject;
    WBToolbarHoverButton *action=desk.folderCreateButton;
    test[wbListerActionHintsKey]=@YES;test[wbListerDriveHintsKey]=@NO;
    [ud setVolatileDomain:test forName:NSArgumentDomain];
    [action mouseEntered:eventForHover(action)]; [drive mouseEntered:eventForHover(drive)];
    CHECK(action.hoverLabel.superview==desk.pane && drive.hoverLabel==nil && drive.accessibilityLabel.length,20);
    test[wbListerActionHintsKey]=@NO;test[wbListerDriveHintsKey]=@YES;
    [ud setVolatileDomain:test forName:NSArgumentDomain];
    [action mouseEntered:eventForHover(action)]; [drive mouseEntered:eventForHover(drive)];
    CHECK(action.hoverLabel==nil && drive.hoverLabel.superview==desk.pane && action.accessibilityLabel.length,21);
    [desk clearListerTooltipViews]; [ud setVolatileDomain:saved forName:NSArgumentDomain];

    [desk.folderCreateButton performClick:nil];
    CHECK(spin(^BOOL{return app.window.attachedSheet!=nil;}) && desk.items.count==1,22);
    CHECK(submit(desk,@"Zażółć toolbar") && desk.items.count>=1,23);
    CHECK(spin(^BOOL{return !desk.newFolderBusy && !desk.listingBusy && desk.items.count==2;}),24);
    CHECK([fm fileExistsAtPath:[[root URLByAppendingPathComponent:@"Zażółć toolbar"] path]],25);
    NSMenu *edit=[NSMenu new];
    NSMenuItem *item=wbNewFolderMenuItem(app); [edit addItem:item];
    CHECK([[item.keyEquivalent uppercaseString] isEqualToString:@"N"] &&
          item.keyEquivalentModifierMask==(NSEventModifierFlagCommand|NSEventModifierFlagShift) && [app validateMenuItem:item],26);
    NSEvent *shortcut=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
        modifierFlags:NSEventModifierFlagCommand|NSEventModifierFlagShift timestamp:0
        windowNumber:app.window.windowNumber context:nil characters:@"N" charactersIgnoringModifiers:@"N" isARepeat:NO keyCode:45];
    CHECK([edit performKeyEquivalent:shortcut] && spin(^BOOL{return app.window.attachedSheet!=nil;}),27);
    CHECK(submit(desk,@"Keyboard folder") && spin(^BOOL{return !desk.newFolderBusy && !desk.listingBusy && desk.items.count==3;}),28);
    CHECK([fm fileExistsAtPath:[[root URLByAppendingPathComponent:@"Keyboard folder"] path]],29);
    [desk.folderCreateButton performClick:nil];
    CHECK(spin(^BOOL{return app.window.attachedSheet!=nil;}) && submit(desk,@"Existing.txt") &&
          spin(^BOOL{return !desk.newFolderBusy && !app.window.attachedSheet && desk.fileDecision!=nil;}),30);
    CHECK(desk.items.count==3 &&
          [[@"untouched" dataUsingEncoding:NSUTF8StringEncoding] isEqual:[NSData dataWithContentsOfURL:existing]],31);
    [desk closeFileDecision];
    [desk navigate:computerURL() remember:NO completion:nil];
    CHECK(!desk.folderCreateButton.enabled && ![app validateMenuItem:item],32);
    CHECK(spin(^BOOL{return !desk.listingBusy;}),33);
    [app.window orderOut:nil];
    puts("PASS: localized icon actions and accessibility, independent instant hover switches, narrow toolbar, native New Folder button and shift-command-N, no overwrite, stale parent/invalid name checks, same-list refresh, unavailable location.");
    return 0;
 }
}
