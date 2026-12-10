
#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(condition,n) do { if(!(condition)){fprintf(stderr,"CompareHiddenSmoke: case %d, line %d\n",n,__LINE__);return n;} } while(0)
static BOOL spin106(BOOL (^ready)(void)){
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:8];
    while(!ready() && [deadline timeIntervalSinceNow]>0)[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    return ready();
}
int main(int argc,char **argv){@autoreleasepool {
    if(argc!=2)return 2;
    [NSApplication sharedApplication]; DLStart(@"pl"); wbThemeApplyChoice(NSUserDefaults.standardUserDefaults);
    NSString *base=@(argv[1]),*from=[base stringByAppendingPathComponent:@"from"],*to=[base stringByAppendingPathComponent:@"to"];
    NSFileManager *fm=NSFileManager.defaultManager;
    for(NSString *path in @[from,to,[to stringByAppendingPathComponent:@"folder"]])
        CHECK([fm createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:nil],3);
    for(NSArray *pair in @[@[from,@"source-only",@"0"],@[from,@"changed",@"0"],@[to,@"changed",@"xyz"],@[to,@".dot",@"1"],@[to,@"target-only",@"2"],@[to,@"flag-hidden",@"3"]]){
        CHECK([pair[2] writeToFile:[pair[0] stringByAppendingPathComponent:pair[1]] atomically:YES encoding:NSUTF8StringEncoding error:nil],4);
    }
    NSURL *sysHidden=[NSURL fileURLWithPath:[to stringByAppendingPathComponent:@"flag-hidden"]];
    CHECK([sysHidden setResourceValue:@YES forKey:NSURLIsHiddenKey error:nil],5);
    NSURL *fromURL=[NSURL fileURLWithPath:from],*toURL=[NSURL fileURLWithPath:to];
    NSError *error=nil;
    NSArray *left=wbReadListing(fromURL,&error,nil,nil),*right=wbReadListing(toURL,&error,nil,nil);
    CHECK(left && right && !error,6);
    NSDictionary *r=wbCompareListings(left,right,NO);
    CHECK(([r[@"marks"] isEqual:[NSSet setWithArray:@[@"changed",@"folder",@"target-only"]]]),7);
    CHECK([r[@"compare.source_only"] isEqual:@[@"source-only"]],8);
    CHECK(![r[@"marks"] containsObject:@".dot"] && ![r[@"marks"] containsObject:@"flag-hidden"],9);
    NSDictionary *all=wbCompareListings(left,right,YES);
    CHECK([all[@"marks"] containsObject:@".dot"] && [all[@"marks"] containsObject:@"flag-hidden"],10);
    WorkbenchApp *app=[WorkbenchApp new]; app.drawers=[NSMutableArray array];
    WBWindow *win=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,1100,680) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    app.window=win;
    NSView *host=win.contentView;
    Desk *a=[Desk new],*b=[Desk new]; a.window=b.window=win; a.smoke=b.smoke=YES;
    a.directory=fromURL; b.directory=toURL; b.targetRole=YES;
    [a buildIn:host frame:NSMakeRect(0,0,540,470)]; [b buildIn:host frame:NSMakeRect(540,0,540,470)];
    [app.drawers addObjectsFromArray:@[a,b]];
    [a acceptRows:left]; [b acceptRows:right];
    CHECK(b.items.count==3,11);
    a.requestCompare=^(NSButton *sender){[app chooseCompareTargetFrom:a button:sender];};
    [NSApp sendAction:a.compareButton.action to:a.compareButton.target from:a.compareButton];
    CHECK(spin106(^BOOL{return !a.compareBusy;}),12);
    CHECK([b.compareMarks isEqual:r[@"marks"]] && !a.compareMarks.count && !b.table.selectedRowIndexes.count && win.attachedSheet,13);
    [win endSheet:win.attachedSheet]; [a setTargetRole:YES]; [b setTargetRole:NO];
    CHECK(!a.compareButton.enabled && b.compareButton.enabled && !b.compareMarks.count,14);
    wbShowHiddenFiles=YES; [b acceptRows:right]; CHECK(b.items.count==5,15);
    wbShowHiddenFiles=NO; [b acceptRows:right]; CHECK(b.items.count==3,16);
    a.requestCompare=nil;
    puts("PASS compare: real toolbar action, report, target-only non-selection marks; dot and system-hidden files");
    return 0;
}}

