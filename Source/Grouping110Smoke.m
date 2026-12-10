#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(C,N) do { if(!(C)) { fprintf(stderr,"Grouping110Smoke: %s, line %d\n",N,__LINE__);return 1; } } while(0)
@interface WBGroupingFixture : WorkbenchApp
@property NSUInteger tooNarrow;
@end
@implementation WBGroupingFixture
-(void)showThreeListersNoRoom { self.tooNarrow++; }
@end
static WBGroupingFixture *fixture(CGFloat width) {
    WBGroupingFixture *app=[WBGroupingFixture new]; app.drawers=[NSMutableArray new];
    app.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,width,1020)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    app.desktop=[[DesktopSurface alloc] initWithFrame:app.window.contentView.bounds];
    app.window.contentView=app.desktop;
    __weak WBGroupingFixture *owner=app;
    app.window.configuredShortcut=^BOOL(NSEvent *e){return [owner dispatchShortcutEvent:e];};
    return app;
}
static NSEvent *command(NSWindow *window, NSString *c, unsigned short key) {
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:NSEventModifierFlagCommand
        timestamp:0 windowNumber:window.windowNumber context:nil characters:c charactersIgnoringModifiers:c isARepeat:NO keyCode:key];
}
static void clickX(Desk *desk) {
    for(NSView *view in desk.titleGrip.subviews)if([view isKindOfClass:CloseGadget.class]){
        [(CloseGadget *)view performClick:nil];return;
    }
}
static BOOL waitForListing(Desk *d) {
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:8];
    while(!d.listLoaded && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    return d.listLoaded;
}
int main(int argc,const char **argv) {
 @autoreleasepool {
    if(argc!=2)return 2;
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    DLStart(@"pl");
    wbListQueue=[NSOperationQueue new]; wbListQueue.maxConcurrentOperationCount=3;
    wbMountedShares=@{}; wbRecentPaths=[NSMutableOrderedSet orderedSet];
    folderCache=[NSCache new]; sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    copyQueue=dispatch_queue_create("szuf.grouping.smoke.copy",DISPATCH_QUEUE_SERIAL);
    NSURL *parent=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
    NSURL *child=[parent URLByAppendingPathComponent:@"child" isDirectory:YES];
    WBGroupingFixture *app=fixture(1800);
    Desk *unrelated=[app makeDrawer:child smoke:NO];
    NSRect original=unrelated.pane.frame;
    CHECK([app.window performKeyEquivalent:command(app.window,@"3",20)] && app.drawers.count==4,"Command+3 action creates three");
    Desk *a=app.drawers[1],*b=app.drawers[2],*c=app.drawers[3];
    CHECK(app.active==a && !a.targetRole && b.targetRole && c.targetRole && wbSameListerURL(a.directory,child),"roles and seed folder");
    CHECK(NSEqualRects(unrelated.pane.frame,original) && unrelated.pane.superview,"preserves independent lister");
    CHECK(wbGroupMembers(a.pane).count==3 && !a.pane.sharedClosePartner && !b.pane.sharedClosePartner && !c.pane.sharedClosePartner,"magnetically grouped without shared X");
    CHECK(NSWidth(a.pane.frame)>=360 && NSWidth(b.pane.frame)>=360 && NSWidth(c.pane.frame)>=360 &&
        NSHeight(a.pane.frame)==NSHeight(c.pane.frame) && fabs(NSMaxX(a.pane.frame)-NSMinX(b.pane.frame))<.01 &&
        fabs(NSMaxX(b.pane.frame)-NSMinX(c.pane.frame))<.01 &&
        fabs(NSMaxX(c.pane.frame)-(NSWidth(app.desktop.bounds)-dockReserve))<.01,"three tall touching columns within right reserve");
    clickX(b);
    CHECK(!b.pane.superview && a.pane.superview && c.pane.superview && unrelated.pane.superview,"X closes only its own lister");
    clickX(a);clickX(c);
    CHECK(app.drawers.count==1 && waitForListing(unrelated) && unrelated.items.count==1,"original remains available");
    [unrelated.table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    NSIndexSet *selection=[unrelated.table.selectedRowIndexes copy];
    unrelated.targetRole=YES;
    [unrelated.cloneButton performClick:nil];
    CHECK(app.drawers.count==2,"real LMB button opens new lister");
    Desk *same=app.drawers.lastObject;
    CHECK(wbSameListerURL(same.directory,child) && !unrelated.targetRole && same.targetRole &&
        NSEqualRects(unrelated.pane.frame,original) && wbSameListerURL(unrelated.directory,child) &&
        [unrelated.table.selectedRowIndexes isEqual:selection],"clone uses same directory, preserves original and sets roles");
    [unrelated.roleCopyButton performClick:nil];
    CHECK(!unrelated.transferJob && unrelated.fileDecision,"same-directory copy rejected before queuing");
    CHECK([NSFileManager.defaultManager contentsOfDirectoryAtPath:child.path error:nil].count==1,"same-directory copy has no filesystem effects");
    [unrelated closeFileDecision];
    [unrelated.cloneButton rightMouseDown:[NSEvent mouseEventWithType:NSEventTypeRightMouseDown
        location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:app.window.windowNumber context:nil eventNumber:1 clickCount:1 pressure:1]];
    Desk *above=app.drawers.lastObject;
    CHECK(app.drawers.count==3 && above!=same && above.targetRole && wbSameListerURL(above.directory,parent) &&
        wbSameListerURL(unrelated.directory,child) && [unrelated.table.selectedRowIndexes isEqual:selection],"RMB clones to parent without navigating original");
    WBGroupingFixture *narrow=fixture(1100);
    CHECK([narrow.window performKeyEquivalent:command(narrow.window,@"3",20)] && narrow.tooNarrow==1 && !narrow.drawers.count,
        "too-narrow desktop keeps existing state without partially opening");
    CHECK([app.window performKeyEquivalent:command(app.window,@"2",19)] && [app canCloseMenuPairFrom:app.pairA],"Cmd+2 still arms shared X for pristine pair only");
    Desk *oldPairB=app.pairB;
    clickX(app.pairA);
    CHECK(app.drawers.count==3 && above.pane.superview && same.pane.superview && unrelated.pane.superview && !oldPairB.pane.superview,
        "pristine-pair X doesn't affect other listers");
    puts("PASS: Command+3 roles, geometry, narrow guard, independent X; actual clone LMB and RMB; original selection/path kept; same-folder no-op and Command+2 unchanged.");
    return 0;
 }
}
