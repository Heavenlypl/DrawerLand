#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define REQUIRE(x) do { if(!(x)){fprintf(stderr,"SessionGlue111Smoke: line %d\n",__LINE__);return 1;} } while(0)

@interface WBSnapshotSmokeApp : WorkbenchApp
@property NSUserDefaults *isolatedDefaults;
@end
@implementation WBSnapshotSmokeApp
-(NSUserDefaults *)taskLayoutDefaults { return self.isolatedDefaults; }
@end

static WBSnapshotSmokeApp *fixture(NSUserDefaults *prefs) {
    WBSnapshotSmokeApp *app=[WBSnapshotSmokeApp new];
    app.isolatedDefaults=prefs;
    app.drawers=[NSMutableArray array];
    app.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,2200,1100)
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    app.desktop=[[DesktopSurface alloc] initWithFrame:NSMakeRect(0,0,2200,1100)];
    app.window.contentView=app.desktop;
    app.sidebarScroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(2,30,179,900)];
    app.sidebar=[[WBPinnedShelf alloc] initWithFrame:NSMakeRect(0,0,176,1)];
    app.sidebarScroll.documentView=app.sidebar;
    [app.desktop addSubview:app.sidebarScroll];
    [app layoutSidebar];return app;
}
static NSArray<Desk *> *topology(WorkbenchApp *app,NSURL *root) {
    NSMutableArray *d=[NSMutableArray array];
    const NSPoint pts[]={{200,170},{600,170},{1000,170},{1400,170},{200,460},{600,460}};
    for(NSUInteger i=0;i<6;i++){
        NSURL *url=[root URLByAppendingPathComponent:[NSString stringWithFormat:@"%lu",(unsigned long)i] isDirectory:YES];
        Desk *desk=[app makeDrawer:url smoke:YES];
        desk.directory=url;
        desk.pane.compactMinimum=360;
        desk.pane.frame=NSMakeRect(pts[i].x,pts[i].y,400,290);
        desk.targetRole=(i==1 || i==2 || i==5);
        [d addObject:desk];
    }
    wbGroupLink([d[0] pane],[d[1] pane]); wbGroupLink([d[1] pane],[d[2] pane]);
    wbGroupLink([d[4] pane],[d[5] pane]);
    [[d[5] pane] toggleZoom];
    [app promote:d[1]];
    return d;
}
static Desk *at(WorkbenchApp *app,NSUInteger index){
    NSString *component=[NSString stringWithFormat:@"%lu",(unsigned long)index];
    for(Desk *d in app.drawers)if([d.directory.lastPathComponent isEqualToString:component])return d;
    return nil;
}
static BOOL checkGroups(WorkbenchApp *app,NSArray<Desk *> *original,BOOL testActive){
    if(app.drawers.count!=6)return NO;
    Desk *a=at(app,0),*b=at(app,1),*c=at(app,2),*d=at(app,3),*e=at(app,4),*f=at(app,5);
    if(!a || !b || !c || !d || !e || !f)return NO;
    if(testActive&&app.active!=b)return NO;
    for(NSUInteger i=0;i<5;i++){
        Desk *desk=at(app,i);
        if(desk.targetRole!=original[i].targetRole || !NSEqualRects(desk.pane.frame,original[i].pane.frame) ||
            desk.pane.compactMinimum!=original[i].pane.compactMinimum)return NO;
        if(![desk.directory.path isEqualToString:original[i].directory.path])return NO;
    }
    if(!f.pane.zoomed || !f.targetRole || !NSEqualRects(f.pane.savedFrame,original[5].pane.savedFrame))return NO;
    if(wbGroupMembers(b.pane).count!=3 || ![wbGroupMembers(b.pane) containsObject:a.pane] ||
        ![wbGroupMembers(b.pane) containsObject:c.pane])return NO;
    if(!wbGroupTouching(c.pane,d.pane) || wbGroupMembers(d.pane).count!=1)return NO;
    if(wbGroupMembers(e.pane).count!=1 || ![e.pane.groupLinks containsObject:f.pane])return NO;
    [f.pane toggleZoom];
    if(wbGroupMembers(f.pane).count!=2 || ![wbGroupMembers(f.pane) containsObject:e.pane])return NO;
    WBGroupResize r=wbGroupStartResize(b.pane); if(!r)return NO;
    r(EdgeRight,30,0);
    if(!wbGroupTouching(b.pane,c.pane) || NSMaxX(b.pane.frame)!=1030 ||
        !NSEqualRects(d.pane.frame,original[3].pane.frame))return NO;
    return !b.pane.sharedClosePartner;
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
    NSString *suite=[@"fixture.session-glue111." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *prefs=[[NSUserDefaults alloc] initWithSuiteName:suite];
    WBSnapshotSmokeApp *original=fixture(prefs);
    NSArray *desks=topology(original,root);
    NSArray *saved=[original listerSessionSnapshot];
    REQUIRE(saved.count==6);
    WBSnapshotSmokeApp *startup=fixture(prefs);
    [prefs setVolatileDomain:@{wbRestoreListersKey:@NO,wbListerSessionKey:saved} forName:NSArgumentDomain];
    [startup restoreListerSessionIfEnabled:prefs]; REQUIRE(startup.drawers.count==0);
    [prefs setVolatileDomain:@{wbRestoreListersKey:@YES,wbListerSessionKey:saved} forName:NSArgumentDomain];
    [startup restoreListerSessionIfEnabled:prefs];
    REQUIRE(checkGroups(startup,desks,YES));
    [prefs removeVolatileDomainForName:NSArgumentDomain];

    NSMenu *menu=[original taskLayoutMenuForSlot:1];
    NSMenuItem *save=menu.itemArray.firstObject;
    REQUIRE([NSApp sendAction:save.action to:save.target from:save]);
    WBSnapshotSmokeApp *recall=fixture(prefs);
    NSButton *slot=nil;
    for(NSView *view in recall.taskLayoutScroll.documentView.subviews)
        if([view isKindOfClass:NSButton.class] && ((NSButton *)view).tag==1){slot=(NSButton *)view;break;}
    REQUIRE(slot && [NSApp sendAction:slot.action to:slot.target from:slot] && recall.pendingTaskLayoutProbe);
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:8];
    while(recall.pendingTaskLayoutProbe && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    REQUIRE(!recall.pendingTaskLayoutProbe && checkGroups(recall,desks,YES));

    WBSnapshotSmokeApp *legacy=fixture(prefs);
    NSMutableArray *old=[NSMutableArray array];
    for(NSDictionary *raw in saved){
        NSMutableDictionary *entry=[raw mutableCopy];
        [entry removeObjectForKey:@"joinedPeers"];
        [entry removeObjectForKey:@"compactMinimum"];
        [old addObject:entry];
    }
    [legacy restoreListerSession:old];
    REQUIRE(legacy.drawers.count==6 && wbGroupTouching(at(legacy,0).pane,at(legacy,1).pane));
    for(Desk *lister in legacy.drawers) REQUIRE(lister.pane.groupLinks.count==0);

    WBSnapshotSmokeApp *damaged=fixture(prefs);
    NSMutableArray *malformed=[saved mutableCopy];
    for(NSUInteger i=0;i<malformed.count;i++){
        NSMutableDictionary *entry=[malformed[i] mutableCopy];
        if([entry[@"path"] hasSuffix:@"/1"])malformed[i]=@{};
        else{entry[@"joinedPeers"]=@[@(i),@(-1),@64,@(INFINITY),@(NAN),@1.2,@"0",@YES];malformed[i]=entry;}
    }
    [damaged restoreListerSession:malformed];
    REQUIRE(damaged.drawers.count==5);
    for(Desk *lister in damaged.drawers) REQUIRE(lister.pane.groupLinks.count==0);
    [prefs removePersistentDomainForName:suite];
    puts("PASS: native startup flag and saved-layout action restore exact independent groups, z-order, zoom, roles and group resize; legacy/damaged snapshots neither relink adjacent windows nor break restore.");
    return 0;
 }
}
