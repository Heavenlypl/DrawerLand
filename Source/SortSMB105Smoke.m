#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define REQUIRE(c,n) do { if(!(c)) {fputs(#n "\n",stderr);return n;} } while(0)
static BOOL spin(BOOL (^ready)(void), double sec) {
    NSDate *end=[NSDate dateWithTimeIntervalSinceNow:sec];
    while(!ready() && [end timeIntervalSinceNow]>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.03]];
    return ready();
}
static BOOL order(Desk *d,NSArray *names) {return [[d.items valueForKey:@"name"] isEqualToArray:names];}
static NSButton *settingsButton(NSView *v,SEL action){
    for(NSView *sub in v.subviews) if([sub isKindOfClass:NSButton.class] && ((NSButton *)sub).action==action)return (NSButton *)sub;
    return nil;
}
int main(int argc,const char *argv[]) {
 @autoreleasepool {
    REQUIRE(argc==2 || argc==3,1);
    [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
    NSURL *volume=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
    NSURL *network=argc==3?[NSURL fileURLWithPath:@(argv[2]) isDirectory:YES]:nil;
    NSDictionary *mounted=network?wbNetworkMounts():@{};
    if(network)REQUIRE(wbShareForPath(network.path,mounted),2);
    wbMountedShares=network?mounted:@{volume.path:[@"isolated test" dataUsingEncoding:NSUTF8StringEncoding]};
    wbRecentPaths=[NSMutableOrderedSet orderedSet]; folderCache=[NSCache new]; sizeCache=[NSCache new];
    wbListQueue=[NSOperationQueue new]; wbListQueue.maxConcurrentOperationCount=1;
    sizeQueue=[NSOperationQueue new]; sizeQueue.maxConcurrentOperationCount=1;
    shareSizeQueue=[NSOperationQueue new]; shareSizeQueue.maxConcurrentOperationCount=1;
    NSWorkspace *workspace=NSWorkspace.sharedWorkspace; (void)workspace;
    [NSUserDefaults.standardUserDefaults removeObjectForKey:wbMixedSortKey];
    WorkbenchApp *desktop=[WorkbenchApp new]; desktop.drawers=[NSMutableArray array];
    desktop.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,850,740)
                      styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    NSView *parent=desktop.window.contentView;
    Desk *desk=[Desk new]; desk.window=desktop.window; desk.smoke=YES;
    [desk buildIn:parent frame:NSMakeRect(0,0,733,620)];
    [desktop.drawers addObject:desk];
    __block BOOL ready=NO;
    [desk navigate:volume remember:NO completion:^(BOOL ok){ready=ok;}];
    REQUIRE(spin(^BOOL{return ready;},8),3);
    REQUIRE(order(desk,@[@"Beta",@"Delta",@"Alpha.txt",@"Charlie.txt"]),4);
    NSString *beta=[volume URLByAppendingPathComponent:@"Beta"].path;
    NSString *delta=[volume URLByAppendingPathComponent:@"Delta"].path;
    REQUIRE(!desk.table.selectedRowIndexes.count && spin(^BOOL{return desk.sizes[beta] && desk.sizes[delta];},8),5);
    REQUIRE([desk.sizes[beta][@"bytes"] unsignedLongLongValue]==21 &&
            [desk.sizes[delta][@"bytes"] unsignedLongLongValue]==2 && ![desk.sizes[beta][@"partial"] boolValue],6);
    NSTableColumn *name=desk.table.tableColumns[0],*date=desk.table.tableColumns[1],*size=desk.table.tableColumns[2];
    [desk.table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    [desk tableView:desk.table didClickTableColumn:name];
    [desk tableView:desk.table didClickTableColumn:name];
    REQUIRE(order(desk,@[@"Delta",@"Beta",@"Charlie.txt",@"Alpha.txt"]),7);
    REQUIRE([desk.selectedFileURLs.firstObject.path isEqual:beta],8);
    [desk tableView:desk.table didClickTableColumn:date]; [desk tableView:desk.table didClickTableColumn:date];
    REQUIRE(order(desk,@[@"Delta",@"Beta",@"Charlie.txt",@"Alpha.txt"]),9);
    [desk tableView:desk.table didClickTableColumn:size];
    REQUIRE(order(desk,@[@"Delta",@"Beta",@"Alpha.txt",@"Charlie.txt"]),10);
    [desk tableView:desk.table didClickTableColumn:size];
    REQUIRE(order(desk,@[@"Beta",@"Delta",@"Charlie.txt",@"Alpha.txt"]),11);
    [desktop showSettings:nil];
    REQUIRE(desktop.listerSortPicker.numberOfItems==2 && desktop.listerSortPicker.indexOfSelectedItem==0,12);
    [desktop.listerSortPicker selectItemAtIndex:1];
    [settingsButton(desktop.settingsPanel.contentView,@selector(saveSettings:)) performClick:nil];
    REQUIRE([NSUserDefaults.standardUserDefaults boolForKey:wbMixedSortKey],13);
    REQUIRE(order(desk,@[@"Beta",@"Charlie.txt",@"Alpha.txt",@"Delta"]),14);
    REQUIRE([desk.selectedFileURLs.firstObject.path isEqual:beta],15);
    [desk tableView:desk.table didClickTableColumn:name];
    REQUIRE(order(desk,@[@"Alpha.txt",@"Beta",@"Charlie.txt",@"Delta"]),16);
    [desk tableView:desk.table didClickTableColumn:name];
    REQUIRE(order(desk,@[@"Delta",@"Charlie.txt",@"Beta",@"Alpha.txt"]),17);
    [desk tableView:desk.table didClickTableColumn:date]; [desk tableView:desk.table didClickTableColumn:date];
    REQUIRE(order(desk,@[@"Delta",@"Charlie.txt",@"Beta",@"Alpha.txt"]),18);
    NSURL *missing=[volume URLByAppendingPathComponent:@"Missing"];
    NSDictionary *failed=measureShareFolder(missing,[NSOperation new]);
    REQUIRE([failed[@"partial"] boolValue] && [failed[@"bytes"] unsignedLongLongValue]==0,19);
    [NSUserDefaults.standardUserDefaults removeObjectForKey:wbMixedSortKey];
    if(network){
        ready=NO;
        [desk navigate:network remember:NO completion:^(BOOL ok){ready=ok;}];
        REQUIRE(spin(^BOOL{return ready;},12),20);
        REQUIRE(!desk.table.selectedRowIndexes.count && spin(^BOOL{return desk.sizes.count>0;},12),21);
        REQUIRE(desk.sizeJobs.count<=3,22);
        NSUInteger exact=0;
        for(NSDictionary *v in desk.sizes.allValues)if(![v[@"partial"] boolValue])exact++;
        printf("PASS real mounted SMB, no selection or writes: %lu exact, %lu partial\n",(unsigned long)exact,(unsigned long)(desk.sizes.count-exact));
    }
    puts("PASS native lister column actions and Settings Save: all sort directions; selection preserved; visible folder size and inaccessible case, bounded share queue.");
    return 0;
 }
}

