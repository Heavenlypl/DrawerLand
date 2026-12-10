#define main wbApplicationMain
#import "Workbench.m"
#undef main
static NSInteger indexOf(Desk *d, NSString *name) {
    return [d.items indexOfObjectPassingTest:^BOOL(NSDictionary *e, NSUInteger i, BOOL *stop) { return [e[@"name"] isEqual:name]; }];
}
static BOOL loadFolder(Desk *d, NSURL *url) {
    __block BOOL done=NO,ok=NO;
    [d navigate:url remember:NO completion:^(BOOL success){ok=success;done=YES;}];
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:8];
    while(!done && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    return done&&ok;
}
int main(int argc, const char **argv){
 @autoreleasepool {
    if(argc!=2)return 2;
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyProhibited];
    folderCache=[NSCache new]; wbRecentPaths=[NSMutableOrderedSet orderedSet]; wbMountedShares=@{};
    wbListQueue=[NSOperationQueue new]; sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    NSError *err=nil;
    NSURL *root=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
    NSFileManager *fm=NSFileManager.defaultManager;
    for(NSUInteger i=0;i<60;i++)
        if(![fm createDirectoryAtURL:[root URLByAppendingPathComponent:[NSString stringWithFormat:@"Item %03lu",i] isDirectory:YES] withIntermediateDirectories:NO attributes:nil error:&err]) return 3;
    NSView *parent=[[NSView alloc] initWithFrame:NSMakeRect(0,0,800,600)];
    // Use real AppKit layout with a window, but never show or activate it.
    NSWindow *window=[[NSWindow alloc] initWithContentRect:parent.frame styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:YES];
    window.contentView=parent;
    Desk *d=[Desk new]; d.smoke=YES;
    [d buildIn:parent frame:NSMakeRect(0,0,650,510)];
    if(!loadFolder(d,root) || d.items.count!=60)return 4;
    NSScrollView *list=d.table.enclosingScrollView; NSClipView *clip=list.contentView;
    [window.contentView layoutSubtreeIfNeeded];
    // The old navigation path explicitly positioned the clip at y=0 even though
    // AppKit's natural top in this window is above that, under the column header.
    [clip scrollToPoint:NSZeroPoint]; [list reflectScrolledClipView:clip];
    CGFloat initial=clip.bounds.origin.y;
    CGFloat naturalTop=NSMinY([clip constrainBoundsRect:NSOffsetRect(clip.bounds,0,-NSHeight(clip.bounds))]);
    if(![fm createDirectoryAtURL:[root URLByAppendingPathComponent:@"000 New" isDirectory:YES] withIntermediateDirectories:NO attributes:nil error:&err])return 5;
    if(!loadFolder(d,root) || indexOf(d,@"000 New")!=0)return 6;
    CGFloat atTop=clip.bounds.origin.y;
    printf("top before=%.2f after=%.2f first=%.2f visible=%.2f\n",initial,atTop,NSMinY([d.table rectOfRow:0]),NSMinY(d.table.visibleRect));
    if(fabs(atTop-naturalTop)>.6)return 7;
    NSPoint pos=clip.bounds.origin;
    NSInteger anchor=indexOf(d,@"Item 030"); pos.y=NSMinY([d.table rectOfRow:anchor])+7;
    [clip scrollToPoint:pos]; [list reflectScrolledClipView:clip];
    [d.table selectRowIndexes:[NSIndexSet indexSetWithIndex:anchor] byExtendingSelection:NO];
    if(![fm createDirectoryAtURL:[root URLByAppendingPathComponent:@"001 New" isDirectory:YES] withIntermediateDirectories:NO attributes:nil error:&err])return 8;
    if(!loadFolder(d,root))return 9;
    NSInteger now=indexOf(d,@"Item 030");
    CGFloat delta=clip.bounds.origin.y-NSMinY([d.table rectOfRow:now]);
    if(fabs(delta-7)>.6 || d.table.selectedRow!=now){printf("anchor offset=%.2f row=%ld selected=%ld\n",delta,(long)now,(long)d.table.selectedRow);return 10;}
    puts("PASS: new first row visible at top; scrolled row and selection preserved after refresh.");
    return 0;
 }
}

