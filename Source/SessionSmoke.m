#define main wbApplicationMain
#import "Workbench.m"
#undef main
static BOOL spin19(BOOL (^ready)(void)){
    NSDate *end=[NSDate dateWithTimeIntervalSinceNow:8];
    while(!ready() && [end timeIntervalSinceNow]>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.035]];
    return ready();
}
static WorkbenchApp *sessionApp(void){
    WorkbenchApp *app=[WorkbenchApp new];
    app.desktop=[[NSView alloc] initWithFrame:NSMakeRect(0,0,1800,950)];
    app.drawers=[NSMutableArray array];
    return app;
}
int main(int argc,const char **argv){
 @autoreleasepool {
    if(argc!=2)return 2;
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    wbListQueue=[NSOperationQueue new]; wbListQueue.maxConcurrentOperationCount=4;
    folderCache=[NSCache new]; wbRecentPaths=[NSMutableOrderedSet orderedSet]; wbMountedShares=@{};
    sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    NSURL *root=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
    NSURL *A=[root URLByAppendingPathComponent:@"a" isDirectory:YES],*B=[root URLByAppendingPathComponent:@"b" isDirectory:YES];
    WorkbenchApp *original=sessionApp();
    Desk *a=[original makeDrawer:A smoke:YES];
    Desk *b=[original makeDrawer:B smoke:YES];
    a.directory=A; b.directory=B;
    NSRect AFrame=NSMakeRect(220,180,595,410), BFrame=NSMakeRect(870,205,600,390);
    a.pane.frame=AFrame; b.pane.frame=BFrame; [b.pane toggleZoom]; [b toggleRole:nil];
    NSTableColumn *sort=b.table.tableColumns[1]; [b tableView:b.table didClickTableColumn:sort]; [b tableView:b.table didClickTableColumn:sort];
    [original promote:a];
    NSArray *last=[original listerSessionSnapshot];
    if(last.count!=2 || ![last.lastObject[@"path"] isEqual:a.directory.path])return 3;
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    WorkbenchApp *restored=sessionApp();
    [d setVolatileDomain:@{wbRestoreListersKey:@NO,wbListerSessionKey:last} forName:NSArgumentDomain];
    [restored restoreListerSessionIfEnabled:d];
    if(restored.drawers.count)return 4;
    [d setVolatileDomain:@{wbRestoreListersKey:@YES,wbListerSessionKey:last} forName:NSArgumentDomain];
    [restored restoreListerSessionIfEnabled:d];
    if(restored.drawers.count!=2 || !spin19(^BOOL{
        return restored.drawers.firstObject.listLoaded && restored.drawers.lastObject.listLoaded;
    }))return 5;
    Desk *rb=restored.drawers.firstObject,*ra=restored.drawers.lastObject;
    if(!wbSameListerURL(ra.directory,A) || !NSEqualRects(ra.pane.frame,AFrame) || !wbSameListerURL(rb.directory,B) ||
       !rb.pane.zoomed || !NSEqualRects(rb.pane.savedFrame,BFrame) || !rb.targetRole ||
       ![rb.sortKey isEqualToString:@"date"] || !rb.sortDescending || restored.active!=ra)return 6;
    [restored closeAllListers:nil];
    if(restored.drawers.count || [(NSArray *)[restored listerSessionSnapshot] count])return 7;
    NSView *parent=[[NSView alloc] initWithFrame:NSMakeRect(0,0,210,520)];
    restored.sidebarScroll=[[NSScrollView alloc] initWithFrame:parent.bounds];
    restored.sidebar=[[SidebarSurface alloc] initWithFrame:NSMakeRect(0,0,176,520)];
    restored.sidebarScroll.documentView=restored.sidebar;
    restored.shareRows=@[@{@"url":[NSURL fileURLWithPath:@"/Volumes/Test"],@"name":@"Próbny udział"}];
    [d setVolatileDomain:@{@"VisibleDrawers":@12} forName:NSArgumentDomain];
    [restored layoutSidebar];
    NSMutableArray *titles=[NSMutableArray array];
    NSInteger close=-1, share=-1, lastSlot=-1;
    for(NSView *view in restored.sidebar.subviews){
       if([view isKindOfClass:NSTextField.class]){[titles addObject:((NSTextField *)view).stringValue];}
       if([view isKindOfClass:NSButton.class]){
           NSButton *btn=(NSButton *)view;
           [titles addObject:btn.title];
           if(btn.action==@selector(closeAllListers:))close=titles.count-1;
           if(btn.action==@selector(openShare:))share=titles.count-1;
           if(btn.action==@selector(openCustom:) && btn.tag==12)lastSlot=titles.count-1;
       }
    }
    NSUInteger p=[titles indexOfObject:@"PROGRAMY"], sz=[titles indexOfObject:@"SZUFLADY"];
    if(p==NSNotFound || sz==NSNotFound || close<0 || share<0 ||
       [titles containsObject:@"Praca"] ||
       ![titles[sz+1] isEqualToString:@"Programy"] || ![titles[sz+2] isEqualToString:@"Udziały"] ||
       lastSlot<0 || lastSlot+1!=close || close>=share)return 8;
    puts("PASS: restore enabled/disabled, two directories with geometry, zoom, ordering and active state, close listers and generic public sidebar.");
    return 0;
 }
}

