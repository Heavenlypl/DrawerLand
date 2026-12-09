#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(C,N) do{if(!(C)){fprintf(stderr,"NavigationSmoke: %d line %d\n",N,__LINE__);return N;}}while(0)

@interface WBSyntheticFileDrag : NSObject
@property NSPasteboard *draggingPasteboard;
@end
@implementation WBSyntheticFileDrag
@end

static BOOL waitFor(BOOL (^ready)(void)) {
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:8];
    while(!ready() && [deadline timeIntervalSinceNow]>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.015]];
    return ready();
}
static BOOL navigateFinished(Desk *desk,NSURL *url,BOOL remember) {
    __block BOOL done=NO,ok=NO;
    [desk navigate:url remember:remember completion:^(BOOL success){ok=success;done=YES;}];
    return waitFor(^BOOL{return done;}) && ok;
}
static NSInteger indexFor(Desk *desk,NSString *name) {
    NSUInteger i=[desk.items indexOfObjectPassingTest:^BOOL(NSDictionary *entry,NSUInteger i,BOOL *stop){
        return [entry[@"name"] isEqualToString:name];
    }];
    return i==NSNotFound?-1:(NSInteger)i;
}
static void position(Desk *desk,NSInteger i,CGFloat offset) {
    NSClipView *clip=desk.table.enclosingScrollView.contentView;
    [clip scrollToPoint:NSMakePoint(0,NSMinY([desk.table rectOfRow:i])+offset)];
    [desk.table.enclosingScrollView reflectScrolledClipView:clip];
}
static BOOL near(Desk *desk,NSString *name,CGFloat offset) {
    NSInteger i=indexFor(desk,name);
    if(i<0)return NO;
    CGFloat actual=NSMinY(desk.table.enclosingScrollView.contentView.bounds);
    CGFloat expected=NSMinY([desk.table rectOfRow:i])+offset;
    if(fabs(actual-expected)>1.01){
        fprintf(stderr,"viewport: %s index %ld actual %.2f expected %.2f\n",name.UTF8String,(long)i,actual,expected);
        return NO;
    }
    return YES;
}
int main(int argc, const char **argv){
 @autoreleasepool {
    if(argc!=2)return 2;
    DLStart(@"en");
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    folderCache=[NSCache new]; wbRecentPaths=[NSMutableOrderedSet orderedSet]; wbMountedShares=@{};
    wbListQueue=[NSOperationQueue new]; wbListQueue.maxConcurrentOperationCount=3;
    sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    wbShareQueue=dispatch_queue_create("drawerland.synthetic.shares",DISPATCH_QUEUE_SERIAL);
    NSURL *tmp=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES].URLByStandardizingPath;
    NSURL *root=[tmp URLByAppendingPathComponent:@"List" isDirectory:YES];
    NSURL *sub=[root URLByAppendingPathComponent:@"Child" isDirectory:YES];
    NSFileManager *fm=NSFileManager.defaultManager;
    CHECK([fm createDirectoryAtURL:sub withIntermediateDirectories:YES attributes:nil error:NULL],3);
    for(NSUInteger i=0;i<180;i++){
        NSURL *url=[root URLByAppendingPathComponent:[NSString stringWithFormat:@"Item %03lu.txt",(unsigned long)i]];
        CHECK([@"fixture" writeToURL:url atomically:NO encoding:NSUTF8StringEncoding error:NULL],4);
    }
    [@"child fixture" writeToURL:[sub URLByAppendingPathComponent:@"Inside"] atomically:NO encoding:NSUTF8StringEncoding error:NULL];
    WorkbenchApp *app=[WorkbenchApp new];
    app.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,1240,550) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    app.desktop=[[NSView alloc] initWithFrame:app.window.contentView.bounds];
    app.window.contentView=app.desktop;
    Desk *left=[Desk new],*right=[Desk new];
    app.drawers=[NSMutableArray arrayWithArray:@[left,right]];
    left.window=app.window;right.window=app.window;left.smoke=YES;right.smoke=YES;
    [left buildIn:app.desktop frame:NSMakeRect(8,10,600,500)];
    [right buildIn:app.desktop frame:NSMakeRect(620,10,600,500)];
    CHECK(navigateFinished(left,root,NO) && navigateFinished(right,root,NO),5);
    NSString *leftTop=@"Item 067.txt",*rightTop=@"Item 122.txt",*leftPick=@"Item 081.txt",*rightPick=@"Item 130.txt";
    [left.table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)indexFor(left,leftPick)] byExtendingSelection:NO];
    [right.table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)indexFor(right,rightPick)] byExtendingSelection:NO];
    position(left,indexFor(left,leftTop),7); position(right,indexFor(right,rightTop),11);
    CHECK(near(left,leftTop,7) && near(right,rightTop,11),6);
    CHECK(navigateFinished(left,sub,YES) && navigateFinished(right,sub,YES),7);
    wbListQueue.suspended=YES;
    [left goBack:nil]; [right goBack:nil];
    CHECK(near(left,leftTop,7) && near(right,rightTop,11),8);
    CHECK(left.table.selectedRow==indexFor(left,leftPick) && right.table.selectedRow==indexFor(right,rightPick),9);
    position(left,indexFor(left,@"Item 098.txt"),5);
    CHECK([@"new data" writeToURL:[root URLByAppendingPathComponent:@"AAA Inserted"] atomically:NO encoding:NSUTF8StringEncoding error:NULL],10);
    wbListQueue.suspended=NO;
    CHECK(waitFor(^BOOL{return !left.listingBusy && !right.listingBusy && indexFor(left,@"AAA Inserted")>=0;}),11);
    CHECK(near(left,@"Item 098.txt",5) && near(right,rightTop,11),12);
    CHECK(left.table.selectedRow==indexFor(left,leftPick) && right.table.selectedRow==indexFor(right,rightPick),13);

    // Empty cache: defer until full listing, then restore stable IDs.
    position(left,indexFor(left,leftTop),7);
    CHECK(navigateFinished(left,sub,YES),14);
    [folderCache removeObjectForKey:root.path];
    [left goBack:nil];
    CHECK(waitFor(^BOOL{return !left.listingBusy;}),15);
    CHECK(near(left,leftTop,7) && left.table.selectedRow==indexFor(left,leftPick),16);
    CHECK([fm removeItemAtURL:[root URLByAppendingPathComponent:leftTop] error:NULL],17);
    CHECK(navigateFinished(left,sub,YES),18);
    [left goBack:nil]; CHECK(waitFor(^BOOL{return !left.listingBusy;}),19);
    CHECK(near(left,@"Item 068.txt",7) && left.table.selectedRow==indexFor(left,leftPick),20);
    NSInteger row=[left.table selectedRow];
    [app transferFrom:left moving:NO];
    CHECK(left.missingTargetHint!=nil && !app.window.attachedSheet &&
          left.table.selectedRow==row && [left.missingTargetHint hitTest:NSZeroPoint]==nil,21);
    CHECK([[(NSTextField *)left.missingTargetHint.subviews.firstObject stringValue] isEqualToString:DL(@"ui.no_target_cursor_hint")],22);
    right.targetRole=YES;
    [app transferFrom:left moving:YES];
    CHECK(left.fileDecision!=nil && !app.window.attachedSheet,23);
    [left closeFileDecision];
    right.targetRole=NO;
    CHECK(navigateFinished(left,sub,YES),24);
    WBSyntheticFileDrag *file=[WBSyntheticFileDrag new];
    file.draggingPasteboard=[NSPasteboard pasteboardWithUniqueName];
    NSURL *payload=[sub URLByAppendingPathComponent:@"Inside"];
    [file.draggingPasteboard clearContents];
    CHECK([file.draggingPasteboard writeObjects:@[payload]],25);
    WBNavigationButton *up=(WBNavigationButton *)left.upButton;
    WBNavigationButton *back=(WBNavigationButton *)left.backButton;
    CHECK([up isKindOfClass:WBNavigationButton.class] && [back isKindOfClass:WBNavigationButton.class],26);
    CHECK([up draggingEntered:(id)file]==NSDragOperationNone && wbSameListerURL(left.directory,root),27);
    CHECK([up draggingUpdated:(id)file]==NSDragOperationNone && wbSameListerURL(left.directory,root),28);
    CHECK(![up prepareForDragOperation:(id)file] && ![up performDragOperation:(id)file],29);
    [up draggingExited:(id)file];
    CHECK([up draggingEntered:(id)file]==NSDragOperationNone && wbSameListerURL(left.directory,tmp),30);
    [up draggingExited:(id)file];
    [back draggingEntered:(id)file]; CHECK(wbSameListerURL(left.directory,root),31);
    [back draggingUpdated:(id)file]; CHECK(wbSameListerURL(left.directory,root),32);
    [back draggingExited:(id)file]; [back draggingEntered:(id)file]; CHECK(wbSameListerURL(left.directory,sub),33);
    [back draggingExited:(id)file];
    [file.draggingPasteboard clearContents];
    [file.draggingPasteboard writeObjects:@[[NSURL URLWithString:@"https://example.invalid/"]]];
    [up draggingEntered:(id)file];CHECK(wbSameListerURL(left.directory,sub),34);
    [up draggingExited:(id)file]; [file.draggingPasteboard clearContents]; [file.draggingPasteboard writeObjects:@[payload]];
    up.enabled=NO;
    [up draggingEntered:(id)file];CHECK(wbSameListerURL(left.directory,sub),35);
    CHECK([fm fileExistsAtPath:payload.path] && ![fm fileExistsAtPath:[[root URLByAppendingPathComponent:@"Inside"] path]],36);
    [file.draggingPasteboard releaseGlobally];
    CHECK(waitFor(^BOOL{return !left.listingBusy;}),37);
    puts("PASS: cached Back with exact selection and offset; split views independent; live scroll survives refreshed listing; cold cache and missing anchor; cursor hint/no chooser; native file hover callbacks including reentry, no drop, and disabled/invalid drags.");
    return 0;
 }
}
