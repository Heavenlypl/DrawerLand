
@interface WB102TestDesk : Desk
@property NSUInteger jobs;
@property NSArray<NSURL *> *testTargets;
@property NSString *testIssue;
@end
@implementation WB102TestDesk
-(void)queueFileJob:(NSArray<NSURL *> *)src targets:(NSArray<NSURL *> *)dirs moving:(BOOL)moving clipboard:(NSInteger)generation {
    self.jobs++; self.testTargets=dirs;
}
-(void)showFileIssue:(NSString *)title detail:(NSString *)detail { self.testIssue=title; }
@end

@interface WB102TestDrag : NSObject
@property NSPasteboard *draggingPasteboard;
@property NSInteger draggingSequenceNumber;
@end
@implementation WB102TestDrag
@end

static BOOL wb102Wait(Desk *d) {
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:5];
    while(d.listingBusy && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    return !d.listingBusy;
}
static NSInteger wb102Row(Desk *d,NSString *name) {
    return (NSInteger)[d.items indexOfObjectPassingTest:^BOOL(NSDictionary *item,NSUInteger i,BOOL *stop){
        return [item[@"name"] isEqualToString:name];
    }];
}
static BOOL wb102Set(Desk *d,NSString *anchor,CGFloat offset,NSString *selected) {
    NSInteger a=wb102Row(d,anchor),s=wb102Row(d,selected);
    if(a==(NSInteger)NSNotFound || s==(NSInteger)NSNotFound)return NO;
    [d.table selectRowIndexes:[NSIndexSet indexSetWithIndex:s] byExtendingSelection:NO];
    NSScrollView *list=d.table.enclosingScrollView;
    [list.contentView scrollToPoint:NSMakePoint(0,NSMinY([d.table rectOfRow:a])+offset)];
    [list reflectScrolledClipView:list.contentView];
    return YES;
}
static BOOL wb102Match(Desk *d,NSString *anchor,CGFloat offset,NSString *selected) {
    WBListerVisit *v=[d visitSnapshot];
    return [v.anchor.lastPathComponent isEqualToString:anchor] &&
           fabs(v.offset-offset)<.75 &&
           (selected?[v.selected containsObject:[d.directory.path stringByAppendingPathComponent:selected]]:v.selected.count==0);
}
static WB102TestDesk *wb102Desk(WorkbenchApp *app,CGFloat width) {
    WB102TestDesk *d=[WB102TestDesk new]; d.window=app.window; d.smoke=YES;
    [d buildIn:app.desktop frame:NSMakeRect(0,0,width,380)]; [app.drawers addObject:d]; return d;
}
static int wb102NavigationSmoke(NSString *fixture) {
    (void)[NSApplication sharedApplication];
    folderCache=[NSCache new]; sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    wbListQueue=[NSOperationQueue new]; wbListQueue.maxConcurrentOperationCount=3;
    wbRecentPaths=[NSMutableOrderedSet orderedSet];
    NSURL *base=[NSURL fileURLWithPath:fixture isDirectory:YES].URLByStandardizingPath;
    NSURL *root=[base URLByAppendingPathComponent:@"Root" isDirectory:YES];
    NSURL *sub=[root URLByAppendingPathComponent:@"Sub" isDirectory:YES];
    NSURL *other=[base URLByAppendingPathComponent:@"Other" isDirectory:YES];

    WorkbenchApp *app=[WorkbenchApp new];
    app.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,1000,620)
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    app.desktop=[[NSView alloc] initWithFrame:app.window.contentView.bounds];
    app.window.contentView=app.desktop; app.drawers=[NSMutableArray array];
    WB102TestDesk *a=wb102Desk(app,520),*b=wb102Desk(app,660);
    [a navigate:root remember:NO completion:nil]; [b navigate:root remember:NO completion:nil];
    if(!wb102Wait(a)||!wb102Wait(b) || a.items.count<100)return 101;
    if(!wb102Set(a,@"item-030",7,@"item-033") || !wb102Set(b,@"item-055",11,@"item-057"))return 102;
    if(!wb102Match(a,@"item-030",7,@"item-033") || !wb102Match(b,@"item-055",11,@"item-057"))return 103;
    [a navigate:sub remember:YES completion:nil]; [b navigate:sub remember:YES completion:nil];
    if(!wb102Wait(a)||!wb102Wait(b))return 104;

    dispatch_semaphore_t gate=dispatch_semaphore_create(0);
    a.testListing=^NSError *(NSURL *url){
        if(wbSameListerURL(url,root))dispatch_semaphore_wait(gate,dispatch_time(DISPATCH_TIME_NOW,4*NSEC_PER_SEC)); return nil;
    };
    [a.backButton performClick:nil];
    if(!a.listingBusy || !wb102Match(a,@"item-030",7,@"item-033"))return 105;
    // The second lister has independent history even with the same cache key.
    [b.backButton performClick:nil];
    if(!wb102Match(b,@"item-055",11,@"item-057"))return 106;

    NSURL *inserted=[root URLByAppendingPathComponent:@"aaa-inserted"];
    if(![[NSData data] writeToURL:inserted atomically:YES])return 107;
    if(!wb102Set(a,@"item-077",4,@"item-079"))return 108;
    dispatch_semaphore_signal(gate); a.testListing=nil;
    if(!wb102Wait(a)||!wb102Wait(b) || wb102Row(a,@"aaa-inserted")==(NSInteger)NSNotFound ||
       !wb102Match(a,@"item-077",4,@"item-079") || !wb102Match(b,@"item-055",11,@"item-057"))return 109;

    // A cold cache and removed old top/selection restore nearby without selecting a random row.
    if(!wb102Set(a,@"item-030",7,@"item-033"))return 110;
    [a navigate:sub remember:YES completion:nil]; if(!wb102Wait(a))return 111;
    [folderCache removeObjectForKey:root.path];
    for(NSString *name in @[@"item-030",@"item-033"])
        if(![NSFileManager.defaultManager removeItemAtURL:[root URLByAppendingPathComponent:name] error:NULL])return 112;
    [a goBack:nil]; if(!wb102Wait(a))return 113;
    WBListerVisit *fallback=[a visitSnapshot];
    if(![fallback.anchor.lastPathComponent isEqualToString:@"item-031"] || fallback.selected.count || fabs(fallback.offset-7)>.75)return 114;

    NSURL *file=[root URLByAppendingPathComponent:@"item-001"];
    WB102TestDrag *mock=[WB102TestDrag new]; mock.draggingSequenceNumber=51;
    mock.draggingPasteboard=[NSPasteboard pasteboardWithUniqueName];
    if(![mock.draggingPasteboard writeObjects:@[file]])return 115;
    WBHoverNavigationButton *back=(WBHoverNavigationButton *)a.backButton,*up=(WBHoverNavigationButton *)a.upButton;
    if(back.enabled || !up.enabled || ![back.registeredDraggedTypes containsObject:NSPasteboardTypeFileURL] ||
       ![up.registeredDraggedTypes containsObject:NSPasteboardTypeFileURL] || a.roleCopyButton.registeredDraggedTypes.count)return 116;
    if([back draggingEntered:(id)mock]!=NSDragOperationNone || !wbSameListerURL(a.directory,root))return 117;
    [back draggingExited:(id)mock];

    [a navigate:sub remember:YES completion:nil]; if(!wb102Wait(a))return 118;
    if([up draggingEntered:(id)mock]!=NSDragOperationNone || !wbSameListerURL(a.directory,root))return 119;
    if([up draggingUpdated:(id)mock]!=NSDragOperationNone ||
       [up draggingEntered:(id)mock]!=NSDragOperationNone || !wbSameListerURL(a.directory,root) ||
       [up prepareForDragOperation:(id)mock] || [up performDragOperation:(id)mock] || a.jobs)return 120;
    [up draggingExited:(id)mock];
    if([up draggingEntered:(id)mock]!=NSDragOperationNone || !wbSameListerURL(a.directory,base))return 121;
    if([back draggingEntered:(id)mock]!=NSDragOperationNone || !wbSameListerURL(a.directory,root))return 122;
    [back draggingExited:(id)mock];
    if(!wb102Wait(a))return 123;

    if(!wb102Set(a,@"item-016",3,@"item-017"))return 124;
    [app transferFrom:a moving:NO];
    if(![a.targetHint.stringValue isEqualToString:DL(@"ui.no_target_selected")] ||
       app.window.attachedSheet || a.jobs || [a.targetHint hitTest:NSMakePoint(1,1)])return 125;
    [app transferFrom:a moving:YES];
    if(!a.targetHint.superview || app.window.attachedSheet || a.jobs)return 126;
    b.targetRole=YES;
    [app transferFrom:a moving:NO];
    if(![a.testIssue isEqualToString:DL(@"ui.the_target_is_the_same_folder_as_the_source")])return 127;
    [b navigate:other remember:NO completion:nil];
    WB102TestDesk *c=wb102Desk(app,640); [c navigate:sub remember:NO completion:nil]; c.targetRole=YES;
    [app transferFrom:a moving:YES];
    if(![a.testIssue isEqualToString:DL(@"ui.moving_requires_exactly_one_target")] || a.jobs)return 128;
    [app transferFrom:a moving:NO];
    if(a.jobs!=1 || a.testTargets.count!=2 ||
       !wbSameListerURL(a.testTargets[0],other) || !wbSameListerURL(a.testTargets[1],sub))return 129;

    puts("PASS: cached Back with precise scroll/selection, separate listers, live refresh follows the user, cold-cache missing-file fallback, drag hover/reentry and non-drop, zero-target Copy/Move tooltips and existing target validation");
    return 0;
}

