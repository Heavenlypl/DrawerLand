#define main wbApplicationMain
#import "Workbench.m"
#undef main
static BOOL spin(BOOL (^ready)(void), double sec) {
    NSDate *end=[NSDate dateWithTimeIntervalSinceNow:sec];
    while(!ready() && [end timeIntervalSinceNow]>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.035]];
    return ready();
}
int main(int argc, const char **argv){
 @autoreleasepool {
    if(argc==3 && (!strcmp(argv[1],"--measure") || !strcmp(argv[1],"--baseline"))){
        BOOL baseline=!strcmp(argv[1],"--baseline");
        NSURL *url=[NSURL fileURLWithPath:@(argv[2]) isDirectory:YES];
        NSDictionary *mounts=wbNetworkMounts();
        NSString *root=wbShareForPath(url.path,mounts);
        if(!root){fprintf(stderr,"Not recognized as mounted network share\n");return 10;}
        NSError *err=nil; __block BOOL seen=NO;
        double start=CACurrentMediaTime();
        void (^preview)(NSArray *)=^(NSArray *part){
            if(!seen && part.count){printf("first: %.1f ms (%lu names)\n",(CACurrentMediaTime()-start)*1000,(unsigned long)part.count);fflush(stdout);seen=YES;}
        };
        NSArray *rows=wbReadListing(url,&err,nil,baseline?nil:preview);
        if(err || !rows){fprintf(stderr,"Cannot list share: %ld\n",(long)err.code);return 11;}
        printf("full: %.1f ms (%lu entries); %lu mounted network shares\n",(CACurrentMediaTime()-start)*1000,(unsigned long)rows.count,(unsigned long)mounts.count);
        return 0;
    }
    if(argc!=2)return 2;
    NSURL *url=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
    NSFileManager *fm=NSFileManager.defaultManager;
    NSError *err=nil; __block BOOL early=NO;
    __block NSUInteger firstCount=0;
    NSArray *rows=wbReadListing(url,&err,nil,^(NSArray *part){
        if(!firstCount){firstCount=part.count; early=!part.firstObject[@"date"];}
    });
    NSDictionary *sample=[rows filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"name == %@",@"Item 177.txt"]].firstObject;
    if(err || firstCount!=32 || !early || rows.count!=402 || !sample[@"date"] || !sample[@"size"]){
        fprintf(stderr,"early=%d first=%lu rows=%lu details=%d error=%ld\n",early,(unsigned long)firstCount,(unsigned long)rows.count,sample[@"date"] && sample[@"size"],(long)err.code);return 3;
    }
    if([[rows valueForKey:@"name"] containsObject:@"nested.txt"] || [[rows valueForKey:@"name"] containsObject:@".hidden"])return 4;
    NSURL *missing=[url URLByAppendingPathComponent:@"nie-istnieje"];
    err=nil;if(wbReadListing(missing,&err,nil,nil)!=nil || !err)return 5;
    NSApplication *app=NSApplication.sharedApplication;
    [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
    folderCache=[NSCache new]; wbRecentPaths=[NSMutableOrderedSet orderedSet]; wbMountedShares=@{};
    wbListQueue=[NSOperationQueue new]; wbListQueue.maxConcurrentOperationCount=4;
    sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    wbShareQueue=dispatch_queue_create("workbench.test.shares",DISPATCH_QUEUE_SERIAL);
    WorkbenchApp *test=[WorkbenchApp new]; test.shareScanned=[NSMutableDictionary dictionary];
    NSDictionary *pretendMount=@{url.path:[NSData dataWithBytes:"x" length:1]};
    [test scanSharedFoldersIn:pretendMount];
    if(!spin(^BOOL{return [folderCache objectForKey:url.path].count==402;},8))return 13;
    [test scanSharedFoldersIn:@{}];
    if([folderCache objectForKey:url.path])return 14;
    NSMenu *menu=[test runningAppMenu:NSRunningApplication.currentApplication];
    if(menu.numberOfItems!=4 || [menu itemAtIndex:2].action!=@selector(quitDockApp:) ||
       [menu itemAtIndex:3].action!=@selector(askForceQuitDockApp:) ||
       [test validateMenuItem:[menu itemAtIndex:3]])return 15;
    NSView *parent=[[NSView alloc] initWithFrame:NSMakeRect(0,0,800,600)];
    Desk *desk=[Desk new];desk.smoke=NO;
    [desk buildIn:parent frame:NSMakeRect(0,0,650,510)];
    __block BOOL first=NO;[desk navigate:url remember:NO completion:^(BOOL ok){first=ok;}];
    if(!spin(^BOOL{return first && desk.folderWatch!=nil;},8))return 6;
    NSURL *chosen=[url URLByAppendingPathComponent:@"Item 177.txt"];
    NSUInteger row=[desk.items indexOfObjectPassingTest:^BOOL(NSDictionary *item,NSUInteger i,BOOL *stop){return [[item[@"url"] path] isEqualToString:chosen.path];}];
    if(row==NSNotFound)return 7;
    [desk.table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
    [desk.table scrollRowToVisible:row];
    NSTask *unzip=[NSTask new];unzip.executableURL=[NSURL fileURLWithPath:@"/usr/bin/ditto"];
    unzip.arguments=@[@"-x",@"-k",[[url URLByDeletingLastPathComponent] URLByAppendingPathComponent:@"fixture.zip"].path,url.path];
    if(![unzip launchAndReturnError:&err])return 8;
    if(!spin(^BOOL{return !unzip.running && desk.items.count==403;},8) || unzip.terminationStatus ||
       ![[desk.items valueForKey:@"name"] containsObject:@"Rozpakowany"] ||
       ![[desk.selectedFileURLs valueForKey:@"path"] containsObject:chosen.path])return 9;
    [desk close:nil]; if(desk.folderWatch || desk.pane.superview)return 12;
    puts("PASS: early listing without metadata, final details, no recursion, ZIP extraction refresh without manual command, selection preserved, prewarmed share, cache cleared on unmount, dock menu and self protection.");
    (void)fm;
    return 0;
 }
}

