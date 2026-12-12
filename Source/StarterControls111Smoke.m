#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define R(x) do { if(!(x)){fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#x);return 1;} } while(0)

@interface StarterSmokeApp : WorkbenchApp
@property NSUserDefaults *fixture;
@property NSArray *urls;
@end
@implementation StarterSmokeApp
-(NSUserDefaults *)taskLayoutDefaults { return self.fixture; }
-(NSUserDefaults *)displaySettingsDefaults { return self.fixture; }
-(NSArray *)starterLayoutURLs { return self.urls; }
@end
static StarterSmokeApp *app(NSString *suite,NSArray *paths,CGFloat w,CGFloat h){
    StarterSmokeApp *a=[StarterSmokeApp new];
    a.fixture=[[NSUserDefaults alloc] initWithSuiteName:suite]; a.urls=paths;
    a.drawers=[NSMutableArray array];
    a.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,w,h) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    a.desktop=[[DesktopSurface alloc] initWithFrame:NSMakeRect(0,0,w,h)]; a.window.contentView=a.desktop;
    a.sidebarScroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(2,9,179,h-60)];
    a.sidebar=[[WBPinnedShelf alloc] initWithFrame:NSMakeRect(0,0,176,1)];a.sidebarScroll.documentView=a.sidebar;
    [a.desktop addSubview:a.sidebarScroll];
    a.dockScroll=[[NSScrollView alloc] initWithFrame:NSZeroRect];
    a.dock=[[SidebarSurface alloc] initWithFrame:NSMakeRect(0,0,154,250)];
    a.dockScroll.documentView=a.dock;[a.desktop addSubview:a.dockScroll];
    [a rebuildTaskLayoutDock]; [a syncDock:nil];
    return a;
}
static BOOL clickSlot(StarterSmokeApp *a){
    for(NSView *v in a.taskLayoutScroll.documentView.subviews){
        if(![v isKindOfClass:NSButton.class] || [(NSButton *)v tag]!=1)continue;
        NSButton *btn=(NSButton *)v;
        [btn performClick:nil];
        NSDate *end=[NSDate dateWithTimeIntervalSinceNow:8];
        while(a.pendingTaskLayoutProbe && end.timeIntervalSinceNow>0)
            [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
        return !a.pendingTaskLayoutProbe;
    }
    return NO;
}
int main(int argc,char **argv){
 @autoreleasepool {
    if(argc!=2)return 2;
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    DLStart(@"pl");
    wbListQueue=[NSOperationQueue new]; wbListQueue.maxConcurrentOperationCount=3;
    folderCache=[NSCache new]; wbRecentPaths=[NSMutableOrderedSet orderedSet]; wbMountedShares=@{};
    sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    NSURL *root=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
    NSMutableArray *paths=[NSMutableArray array];
    for(NSString *name in @[@"Applications",@"Documents",@"Desktop",@"iCloud"]){
        NSURL *u=[root URLByAppendingPathComponent:name isDirectory:YES];[paths addObject:u];
        R([NSFileManager.defaultManager createDirectoryAtURL:u withIntermediateDirectories:YES attributes:nil error:nil]);
    }
    NSString *suite=[@"fixture.starter111." stringByAppendingString:NSUUID.UUID.UUIDString];
    StarterSmokeApp *a=app(suite,paths,2200,1150);
    R([a showStarterLayoutEnabled] && ![a storeTaskLayout:1]);
    R([a storeTaskLayoutName:@"Test" slot:1] && [a showStarterLayoutEnabled]);
    [a openStarterLayoutIfNeeded]; R(a.drawers.count==4);
    Desk *apps=a.drawers[0],*docs=a.drawers[1],*desktop=a.drawers[2],*cloud=a.drawers[3];
    R(apps.listingMode==WBListingIcons && apps.iconGrid && !apps.iconScroll.hidden && apps.table.enclosingScrollView.hidden);
    R(docs.listingMode==WBListingDetails && desktop.listingMode==WBListingDetails);
    R(desktop.folderTree.visible && !apps.folderTree.visible && !docs.folderTree.visible && !cloud.folderTree.visible);
    R(NSMinX(apps.pane.frame)==NSMinX(docs.pane.frame) && NSMinY(apps.pane.frame)==NSMaxY(docs.pane.frame));
    R(wbGroupMembers(apps.pane).count==2 && wbGroupMembers(desktop.pane).count==1);
    R(NSMaxX(apps.pane.frame)+10==NSMinX(desktop.pane.frame) && NSMaxX(desktop.pane.frame)+10==NSMinX(cloud.pane.frame));
    [docs cycleListingMode:nil]; R(docs.listingMode==WBListingSimple);
    NSMenu *slotMenu=[a taskLayoutMenuForSlot:1]; NSMenuItem *save=slotMenu.itemArray.firstObject;
    R([NSApp sendAction:save.action to:save.target from:save] && ![a showStarterLayoutEnabled]);

    StarterSmokeApp *b=app(suite,paths,2200,1150);
    [b openStarterLayoutIfNeeded]; R(b.drawers.count==0);
    R(clickSlot(b) && b.drawers.count==4);
    R(b.drawers[0].listingMode==WBListingIcons && b.drawers[1].listingMode==WBListingSimple &&
      b.drawers[2].listingMode==WBListingDetails && b.drawers[2].folderTree.visible);
    R([b.drawers[1].table tableColumnWithIdentifier:@"date"].hidden &&
       ![b.drawers[2].table tableColumnWithIdentifier:@"date"].hidden);
    R(!b.drawers[0].listerSizePopover.shown && wbGroupMembers(b.drawers[0].pane).count==2);
    [b.fixture setBool:YES forKey:wbShowStarterLayoutKey];
    R([b storeTaskLayout:1] && [b showStarterLayoutEnabled]);
    StarterSmokeApp *session=app(suite,paths,2200,1150);
    [session restoreListerSession:[b listerSessionSnapshot]]; [session openStarterLayoutIfNeeded];
    R(session.drawers.count==4 && session.drawers[0].listingMode==WBListingIcons && session.drawers[2].folderTree.visible);
    StarterSmokeApp *legacy=app(suite,paths,2200,1150);
    NSMutableDictionary *old=[(NSDictionary *)[b listerSessionSnapshot][0] mutableCopy];
    [old removeObjectForKey:@"view"]; [old removeObjectForKey:@"tree"]; [old removeObjectForKey:@"treeWidth"];
    [legacy restoreListerSession:@[old]]; R(legacy.drawers.count==1 && legacy.drawers[0].listingMode==WBListingDetails);
    NSString *clean=[suite stringByAppendingString:@".compact"];
    StarterSmokeApp *small=app(clean,@[paths[0],paths[1],paths[2],NSNull.null],1280,720);
    [small.fixture setBool:NO forKey:wbShowStarterLayoutKey];[small openStarterLayoutIfNeeded];R(!small.drawers.count);
    [small.fixture setBool:YES forKey:wbShowStarterLayoutKey];[small openStarterLayoutIfNeeded];R(small.drawers.count==3);
    for(Desk *desk in small.drawers)R(NSContainsRect(small.desktop.bounds,desk.pane.frame));
    R(wbGroupMembers(small.drawers[0].pane).count==2);
    [a makeDrawer:paths[0] smoke:YES]; // Rail controls remain outside the program document.
    [a.fixture setObject:@{@"wallpaper":@"example",@"showSystem":@NO} forKey:wbDisplayKey];
    a.dockScroll.hasVerticalScroller=YES; [a.dock setFrameSize:NSMakeSize(154,2700)]; [a syncDock:nil];
    R(NSMaxY(a.dockPinCheck.frame)<=NSMinY(a.dockScroll.frame) &&
      NSMinY(a.dockAutoHideCheck.frame)>=NSMaxY(a.dockScroll.frame) &&
      NSHeight(a.dockAutoHideCheck.frame)<dockRowHeight);
    R([a.dockAutoHideCheck.title isEqual:@"Autoukrywanie"] && [a.dockPinCheck.title isEqual:@"Pasek nad oknami"]);
    [a.dockAutoHideCheck performClick:nil];
    R(a.dockHoverTimer && !a.dockContainer.hidden && [a.displayPreferences[@"autoHide"] boolValue]);
    R([a.displayPreferences[@"wallpaper"] isEqual:@"example"] && ![a.displayPreferences[@"showSystem"] boolValue]);
    a.dockIsHovered=NO;[a syncDock:nil];R(a.dockContainer.hidden);
    a.dockIsHovered=YES;[a syncDock:nil];R(!a.dockContainer.hidden);
    [a.dockPinCheck performClick:nil];R(a.floatingDockEnabled && [a.fixture boolForKey:@"FloatingDock"] && [a.displayPreferences[@"autoHide"] boolValue]);
    [a.dockAutoHideCheck performClick:nil]; R(!a.dockHoverTimer && !a.dockContainer.hidden && a.floatingDockEnabled);
    [a.dockPinCheck performClick:nil];R(!a.floatingDockEnabled && ![a.fixture boolForKey:@"FloatingDock"]);
    [a.fixture removePersistentDomainForName:suite];[small.fixture removePersistentDomainForName:clean];
    puts("PASS starter, separate views, tree, glue, mixed layout, preference, controls, legacy and unavailable iCloud");
    return 0;
 }
}
