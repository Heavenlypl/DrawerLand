#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define REQUIRE(x,n) do { if(!(x)){fprintf(stderr,"TaskLayoutsSmoke: %d line %d\n",n,__LINE__);return n;} } while(0)

@interface WBTaskSmokeApp : WorkbenchApp
@property NSUserDefaults *fixtureDefaults;
@property NSMenu *capturedMenu;
@property NSUInteger noticeCount;
@property NSString *lastNotice;
@end
@implementation WBTaskSmokeApp
-(NSUserDefaults *)taskLayoutDefaults { return self.fixtureDefaults; }
-(void)showTaskLayoutMenu:(NSButton *)sender { self.capturedMenu=[self taskLayoutMenuForSlot:sender.tag]; }
-(void)taskLayoutNotice:(NSString *)title detail:(NSString *)detail {++self.noticeCount; self.lastNotice=detail;}
@end

static WBActionButton *taskButton(WBTaskSmokeApp *app, NSInteger slot) {
    for(NSView *view in app.taskLayoutScroll.documentView.subviews)
        if([view isKindOfClass:WBActionButton.class] && ((WBActionButton *)view).tag==slot)return (WBActionButton *)view;
    return nil;
}
static WBTaskSmokeApp *fixture(NSUserDefaults *defaults) {
    WBTaskSmokeApp *app=[WBTaskSmokeApp new];
    app.fixtureDefaults=defaults;
    app.drawers=[NSMutableArray array];
    app.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,1800,950)
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    app.desktop=[[DesktopSurface alloc] initWithFrame:NSMakeRect(0,0,1800,950)];
    app.window.contentView=app.desktop;
    app.sidebarScroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(2,30,179,800)];
    app.sidebar=[[WBPinnedShelf alloc] initWithFrame:NSMakeRect(0,0,176,1)];
    app.sidebarScroll.documentView=app.sidebar;
    [app.desktop addSubview:app.sidebarScroll];
    [app layoutSidebar];return app;
}
static BOOL clickAndWait(WBTaskSmokeApp *app,NSInteger slot) {
    WBActionButton *open=taskButton(app,slot);
    if(![NSApp sendAction:open.action to:open.target from:open])return NO;
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:8];
    while(app.pendingTaskLayoutProbe && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    return app.pendingTaskLayoutProbe==nil;
}
int main(int argc,const char **argv){
 @autoreleasepool {
    if(argc!=2)return 2;
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    DLStart(@"pl");
    wbListQueue=[NSOperationQueue new]; wbListQueue.maxConcurrentOperationCount=3;
    folderCache=[NSCache new]; wbRecentPaths=[NSMutableOrderedSet orderedSet]; wbMountedShares=@{};
    sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    NSURL *root=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
    NSURL *A=[root URLByAppendingPathComponent:@"a" isDirectory:YES],*B=[root URLByAppendingPathComponent:@"b" isDirectory:YES];
    NSURL *C=[root URLByAppendingPathComponent:@"unrelated" isDirectory:YES];
    NSString *suite=[@"fixture.task-layout." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
    WBTaskSmokeApp *app=fixture(defaults);
    REQUIRE([app taskLayoutCount]==3 && taskButton(app,1) && taskButton(app,3) && !taskButton(app,4),3);
    REQUIRE(NSMaxY(app.taskLayoutDock.frame)==NSMinY(app.sidebarScroll.frame),4);
    REQUIRE(NSMinY(taskButton(app,1).frame)>NSMinY(taskButton(app,3).frame),5);
    Desk *a=[app makeDrawer:A smoke:YES],*b=[app makeDrawer:B smoke:YES];
    a.directory=A; b.directory=B;
    NSRect af=NSMakeRect(230,180,560,330),bf=NSMakeRect(820,155,580,360);
    a.pane.frame=af; b.pane.frame=bf; [b toggleRole:nil];
    WBActionButton *button=taskButton(app,3);
    NSPoint location=[button convertPoint:NSMakePoint(10,10) toView:nil];
    NSEvent *event=[NSEvent mouseEventWithType:NSEventTypeRightMouseDown location:location modifierFlags:0
        timestamp:0 windowNumber:app.window.windowNumber context:nil eventNumber:1 clickCount:1 pressure:1];
    [button rightMouseDown:event];
    REQUIRE(app.capturedMenu.itemArray.count==2 && ![app taskLayoutSnapshotAtSlot:3].count,6);
    NSMenuItem *save=app.capturedMenu.itemArray[0],*rename=app.capturedMenu.itemArray[1];
    REQUIRE([save.title isEqualToString:@"Zapisz układ"] && save.tag==3 && [rename.title isEqualToString:@"Zmień nazwę"],7);
    REQUIRE([NSApp sendAction:save.action to:save.target from:save],8);
    NSArray *snap=[app taskLayoutSnapshotAtSlot:3];
    REQUIRE(snap.count==2 && [app storeTaskLayoutName:@" Zlecenia " slot:3],9);
    REQUIRE([[app taskLayoutName:3] isEqualToString:@"Zlecenia"] && [snap isEqualToArray:[app taskLayoutSnapshotAtSlot:3]],10);
    REQUIRE(![app storeTaskLayoutName:@" \n " slot:3],11);
    [defaults setInteger:1 forKey:wbTaskLayoutCountKey]; [app layoutSidebar];
    REQUIRE(!taskButton(app,3) && [snap isEqualToArray:[app taskLayoutSnapshotAtSlot:3]],12);
    [defaults setInteger:10 forKey:wbTaskLayoutCountKey];
    WBTaskSmokeApp *fresh=fixture(defaults);
    REQUIRE(taskButton(fresh,10) && [taskButton(fresh,3).title isEqualToString:@"Zlecenia"],13);
    REQUIRE(![fresh storeTaskLayout:3] && [snap isEqualToArray:[fresh taskLayoutSnapshotAtSlot:3]],14);
    Desk *other=[fresh makeDrawer:C smoke:YES]; other.directory=C;
    REQUIRE(clickAndWait(fresh,3) && fresh.drawers.count==3 && fresh.drawers[0]==other,15);
    Desk *ra=fresh.drawers[1],*rb=fresh.drawers[2];
    REQUIRE(wbSameListerURL(ra.directory,A) && wbSameListerURL(rb.directory,B) &&
       !ra.targetRole && rb.targetRole && NSEqualRects(ra.pane.frame,af) && NSEqualRects(rb.pane.frame,bf),16);
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:8];
    while(!(ra.listLoaded && rb.listLoaded) && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.025]];
    REQUIRE(ra.listLoaded && rb.listLoaded,17);
    // Two targets in A, one different target in B, plus an unrelated lister.
    NSMutableDictionary *ta=[snap[0] mutableCopy]; ta[@"target"]=@YES;
    NSMutableDictionary *tb=[snap[1] mutableCopy];
    [fresh setTaskLayoutValue:@[ta,tb] key:@"listers" slot:4];
    NSMutableDictionary *tc=[tb mutableCopy];
    NSURL *third=[root URLByAppendingPathComponent:@"third" isDirectory:YES];
    tc[@"path"]=third.path;
    [fresh setTaskLayoutValue:@[tc] key:@"listers" slot:5];
    REQUIRE(clickAndWait(fresh,4) && fresh.drawers.count==3 && !ra.pane.superview && !rb.pane.superview,18);
    Desk *beforeA=fresh.drawers[1],*beforeB=fresh.drawers[2];
    REQUIRE(beforeA.targetRole && beforeB.targetRole && fresh.drawers[0]==other,19);

    // Empty and malformed layouts must leave every previous lister intact.
    REQUIRE(clickAndWait(fresh,6) && fresh.noticeCount==1 && fresh.drawers.count==3,20);
    [fresh setTaskLayoutValue:@[tc,@{@"path":@"/invalid", @"frame":@"oops", @"computer":@NO}] key:@"listers" slot:6];
    REQUIRE(clickAndWait(fresh,6) && fresh.noticeCount==2 && fresh.drawers.count==3 && beforeA.pane.superview,21);

    // A missing second path is not a partial switch or a fallback to any directory.
    NSMutableDictionary *missing=[tc mutableCopy];
    missing[@"path"]=[root.path stringByAppendingPathComponent:@"does-not-exist"];
    [fresh setTaskLayoutValue:@[tc,missing] key:@"listers" slot:7];
    REQUIRE(clickAndWait(fresh,7) && fresh.noticeCount==3 && fresh.drawers.count==3 &&
        [fresh.lastNotice containsString:@"does-not-exist"] && beforeB.pane.superview,22);

    // A busy lister late in the group blocks all closes, including while paused.
    beforeB.transferJob=[WBCopyJob new]; beforeB.transferJob.paused=YES;
    REQUIRE(clickAndWait(fresh,5) && fresh.noticeCount==4 && fresh.drawers.count==3 && beforeA.pane.superview,23);
    beforeB.transferJob=nil;
    beforeB.deleteBusy=YES;
    REQUIRE(clickAndWait(fresh,5) && fresh.noticeCount==5 && fresh.drawers.count==3 && beforeA.pane.superview,24);
    beforeB.deleteBusy=NO;
    beforeB.newFolderBusy=YES;
    REQUIRE(clickAndWait(fresh,5) && fresh.noticeCount==6 && fresh.drawers.count==3 && beforeA.pane.superview,25);
    beforeB.newFolderBusy=NO;
    beforeB.fileDecisionIsConfirmation=YES;
    REQUIRE(clickAndWait(fresh,5) && fresh.noticeCount==7 && fresh.drawers.count==3 && beforeA.pane.superview,26);
    beforeB.fileDecisionIsConfirmation=NO;
    WBActionButton *later=taskButton(fresh,5);
    REQUIRE([NSApp sendAction:later.action to:later.target from:later] && fresh.pendingTaskLayoutProbe,27);
    beforeB.shortcutRenameBusy=YES; // Operation begins after first preflight.
    NSDate *switchDeadline=[NSDate dateWithTimeIntervalSinceNow:8];
    while(fresh.pendingTaskLayoutProbe && switchDeadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    REQUIRE(!fresh.pendingTaskLayoutProbe && fresh.noticeCount==8 && fresh.drawers.count==3 && beforeA.pane.superview,28);
    beforeB.shortcutRenameBusy=NO;
    REQUIRE(clickAndWait(fresh,5) && fresh.drawers.count==2 && fresh.drawers[0]==other &&
        !beforeA.pane.superview && !beforeB.pane.superview,29);
    Desk *reopened=fresh.drawers[1];
    REQUIRE(reopened.targetRole && wbSameListerURL(reopened.directory,third),30);
    REQUIRE(clickAndWait(fresh,5) && fresh.drawers.count==2 && fresh.drawers[0]==other &&
        !reopened.pane.superview && fresh.drawers[1].targetRole && wbSameListerURL(fresh.drawers[1].directory,third),31);
    [fresh closeAllListers:nil];
    [defaults removePersistentDomainForName:suite];
    puts("PASS: native layout buttons; A to B to B swaps only tracked listers, no stale targets; invalid or missing destinations and busy operations block the entire swap.");
    return 0;
 }
}

