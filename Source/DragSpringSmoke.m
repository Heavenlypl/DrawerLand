#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(C,N) do { if(!(C)) { fprintf(stderr,"DragSpringSmoke: %s (line %d)\n",N,__LINE__);return 1; } } while(0)
@interface WBSpringTestDrag : NSObject
@property NSPasteboard *draggingPasteboard;
@property NSPoint draggingLocation;
@property NSInteger draggingSequenceNumber;
@property NSDragOperation draggingSourceOperationMask;
@end
@implementation WBSpringTestDrag
@end
@interface WBSpringTestDesk : Desk
@property NSUInteger reveals, transfers;
@property NSURL *transferDst;
@property NSArray *nextRows;
@end
@implementation WBSpringTestDesk
-(void)navigate:(NSURL *)url remember:(BOOL)remember completion:(void (^)(BOOL))done {
    ++self.reveals; self.directory=url;
    if(self.nextRows){self.items=self.nextRows;[self.table reloadData];}
    if(done)done(YES);
}
-(void)queueCopies:(NSArray<NSURL *> *)files into:(NSURL *)dst {
    ++self.transfers; self.transferDst=dst;
}
@end
static void WBRun(NSTimeInterval seconds,NSRunLoopMode mode) {
    NSDate *until=[NSDate dateWithTimeIntervalSinceNow:seconds];
    while(until.timeIntervalSinceNow>0){
        [NSRunLoop.mainRunLoop runMode:mode beforeDate:[NSDate dateWithTimeIntervalSinceNow:MIN(.02,until.timeIntervalSinceNow)]];
    }
}
static NSURL *dir(NSString *path) { return [NSURL fileURLWithPath:path isDirectory:YES]; }
static NSDictionary *folder(NSURL *url) { return @{@"url":url,@"name":url.lastPathComponent,@"folder":@YES}; }
static NSPoint rowPoint(WBSpringTestDesk *desk,NSInteger row) {
    NSRect rect=[desk.table visibleNameRectForRow:row];
    return [desk.table convertPoint:NSMakePoint(NSMidX(rect),NSMidY(rect)) toView:nil];
}
static NSEvent *gestureEvent(WorkTable *table,NSEventType type,NSPoint point,NSEventModifierFlags mods) {
    return [NSEvent mouseEventWithType:type location:[table convertPoint:point toView:nil] modifierFlags:mods
          timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:table.window.windowNumber context:nil
          eventNumber:487 clickCount:1 pressure:type==NSEventTypeLeftMouseUp?0:1];
}
static void marquee(WorkTable *table,NSPoint start,NSPoint end,NSEventModifierFlags mods) {
    [NSApp postEvent:gestureEvent(table,NSEventTypeLeftMouseUp,end,mods) atStart:YES];
    [NSApp postEvent:gestureEvent(table,NSEventTypeLeftMouseDragged,end,mods) atStart:YES];
    [table mouseDown:gestureEvent(table,NSEventTypeLeftMouseDown,start,mods)];
}
int main(void) {
 @autoreleasepool {
    DLStart(@"en");
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    NSUserDefaults *scratch=[[NSUserDefaults alloc] initWithSuiteName:@"drawer.spring.smoke.unused"];
    CHECK(wbDragSpringDelay(scratch)==.5,"factory delay is 0.5s");
    WBSpringTestDrag *fake=[WBSpringTestDrag new];
    fake.draggingSequenceNumber=11; fake.draggingSourceOperationMask=NSDragOperationCopy;
    fake.draggingPasteboard=[NSPasteboard pasteboardWithUniqueName];
    NSURL *source=dir(@"/tmp/wb-spring-smoke/A/source"),*a=dir(@"/tmp/wb-spring-smoke/A");
    NSURL *b=dir(@"/tmp/wb-spring-smoke/B"),*x=dir(@"/tmp/wb-spring-smoke/A/first"),*y=dir(@"/tmp/wb-spring-smoke/A/second");
    NSURL *z=dir(@"/tmp/wb-spring-smoke/A/second/child"),*w=dir(@"/tmp/wb-spring-smoke/B/folder");
    CHECK([fake.draggingPasteboard writeObjects:@[source]],"put a file URL on a unique test pasteboard");
    CHECK(!wbDragAllowsFolder(@[source],source) && !wbDragAllowsFolder(@[source],[source URLByAppendingPathComponent:@"sub"]) &&
       wbDragAllowsFolder(@[source],dir(@"/tmp/wb-spring-smoke/A/source2")),"own-directory and descendant guard");
    id<NSDraggingInfo> drag=(id)fake;
    WBSpringTestDesk *left=[WBSpringTestDesk new],*right=[WBSpringTestDesk new];
    NSWindow *window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,1500,650)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    left.window=window; right.window=window;
    left.smoke=YES; right.smoke=YES;
    [left buildIn:window.contentView frame:NSMakeRect(184,40,520,510)];
    [right buildIn:window.contentView frame:NSMakeRect(718,40,520,510)];
    left.directory=a; left.items=@[folder(x),folder(y)]; left.nextRows=@[folder(z)]; left.listLoaded=YES;
    right.directory=b; right.items=@[folder(w)]; right.listLoaded=YES;
    [left.table reloadData]; [right.table reloadData];
    CHECK(!NSIsEmptyRect([left.table visibleNameRectForRow:0]),"folder name is measured");
    for(NSUInteger mode=0;mode<2;mode++){
        if(mode)[left cycleListingMode:nil];
        CHECK(left.listingMode==(WBListingMode)mode,"details and simple mode");
        NSRect first=[left.table visibleNameRectForRow:0], second=[left.table visibleNameRectForRow:1];
        NSPoint start=NSMakePoint(NSMaxX(first)+20,NSMidY(first)),end=NSMakePoint(NSMinX(second)-3,NSMidY(second));
        [left.table deselectAll:nil];
        marquee(left.table,start,end,0);
        NSIndexSet *both=[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0,2)];
        CHECK([left.table.selectedRowIndexes isEqual:both] && !left.table.nameMarqueeOverlay && left.transfers==0,
              "native mouse-down/drag/up from blank area selects both names without moving files");
        CHECK(![left.table canDragRowsWithIndexes:both atPoint:start] &&
            [left.table canDragRowsWithIndexes:both atPoint:NSMakePoint(NSMidX(first),NSMidY(first))],
            "AppKit allows a selected-group drag only from a filename");
        marquee(left.table,start,end,NSEventModifierFlagCommand);
        CHECK(left.table.selectedRowIndexes.count==0,"command-marquee toggles the same group");
        NSPoint metadata=NSMakePoint(NSMidX([left.table frameOfCellAtColumn:[left.table columnWithIdentifier:@"size"] row:0]),NSMidY(first));
        fake.draggingLocation=[left.table convertPoint:metadata toView:nil]; [left.table updateDragSpring:drag];
        WBRun(.56,NSDefaultRunLoopMode);
        CHECK(!left.table.dragSpring.timer && left.reveals==0 &&
            [left tableView:left.table acceptDrop:drag row:0 dropOperation:NSTableViewDropOn] &&
            wbSameListerURL(left.transferDst,a),"Size column never opens or receives as a subfolder in either list mode");
        left.transfers=0;
    }
    [left cycleListingMode:nil]; [left cycleListingMode:nil];
    CHECK(left.listingMode==WBListingDetails,"return to Details");
    NSRect initialName=[left.table visibleNameRectForRow:0];
    NSFont *originalFolderFont=left.listFolderFont;
    left.listFolderFont=[NSFont systemFontOfSize:24 weight:NSFontWeightSemibold];
    [left.table reloadData]; [left.table layoutSubtreeIfNeeded];
    CHECK(NSWidth([left.table visibleNameRectForRow:0])>NSWidth(initialName),"larger font increases hit width");
    NSTableColumn *nameCol=[left.table tableColumnWithIdentifier:@"name"];
    CGFloat originalWidth=nameCol.width;
    nameCol.width=70;
    NSURL *longName=dir(@"/tmp/wb-spring-smoke/A/very-long-folder-name-for-truncation-check");
    left.items=@[folder(longName),folder(y)]; [left.table reloadData]; [left.table layoutSubtreeIfNeeded];
    NSRect actual=[left.table visibleNameRectForRow:0], column=[left.table frameOfCellAtColumn:[left.table columnWithIdentifier:@"name"] row:0];
    CHECK(!NSIsEmptyRect(actual) && NSContainsRect(column,actual) &&
        [left.table nameRowAtPoint:NSMakePoint(NSMidX(actual),NSMidY(actual))]==0 &&
        [left.table nameRowAtPoint:NSMakePoint(NSMaxX(column)+10,NSMidY(actual))]<0,
        "truncated name hit width stays inside the displayed column");
    nameCol.width=originalWidth; left.listFolderFont=originalFolderFont;
    left.items=@[folder(x),folder(y)]; [left.table reloadData];
    NSRect offNameRow=[left.table rectOfRow:0];
    const CGFloat dateX=NSMidX([left.table frameOfCellAtColumn:[left.table columnWithIdentifier:@"date"] row:0]);
    for(NSNumber *xPosition in @[@10,@(dateX),@(NSMaxX([left.table visibleNameRectForRow:0])+20)]){
        fake.draggingLocation=[left.table convertPoint:NSMakePoint(xPosition.doubleValue,NSMidY(offNameRow)) toView:nil];
        [left.table updateDragSpring:drag];
        WBRun(.56,NSDefaultRunLoopMode);
        CHECK(!left.table.dragSpring.timer && left.reveals==0 && wbSameListerURL(left.directory,a),"icon, date and blank same-row dwell do not spring");
        CHECK([left tableView:left.table validateDrop:drag proposedRow:0 proposedDropOperation:NSTableViewDropOn]==NSDragOperationCopy &&
            !left.table.nameDropOverlay && [left tableView:left.table acceptDrop:drag row:0 dropOperation:NSTableViewDropOn] &&
            wbSameListerURL(left.transferDst,a),"same-row drop outside filename lands in open directory");
    }
    fake.draggingLocation=rowPoint(left,0);
    CHECK([left tableView:left.table validateDrop:drag proposedRow:1 proposedDropOperation:NSTableViewDropAbove]==NSDragOperationCopy &&
        left.table.nameDropOverlay && [left tableView:left.table acceptDrop:drag row:1 dropOperation:NSTableViewDropAbove] &&
        wbSameListerURL(left.transferDst,x),"file lands in named folder regardless of AppKit's cached row");
    [left.table setNameDropFeedbackForRow:-1];
    left.transfers=0;
    fake.draggingLocation=rowPoint(left,0); [left.table updateDragSpring:drag];
    CHECK(left.table.dragSpring.timer!=nil,"hover chooses first actual row of source lister");
    WBRun(.26,NSEventTrackingRunLoopMode);
    CHECK(left.reveals==0 && left.transfers==0,"no early navigation or transfer");
    fake.draggingLocation=rowPoint(left,1); [left.table updateDragSpring:drag];
    WBRun(.30,NSEventTrackingRunLoopMode);
    CHECK(left.reveals==0 && left.transfers==0,"changing rows resets the countdown");
    WBRun(.28,NSEventTrackingRunLoopMode);
    CHECK(left.reveals==1 && wbSameListerURL(left.directory,y) && left.transfers==0,"hover opens folder in same lister, without copying");
    fake.draggingLocation=rowPoint(left,0); // Restore exact pointer position from just before opening below.
    fake.draggingLocation=left.table.dragSpring.openPoint;
    [left.table updateDragSpring:drag];
    WBRun(.55,NSDefaultRunLoopMode);
    CHECK(left.reveals==1 && [left.table.dragSpring holdsOpenAt:drag],"stationary pointer doesn't auto-descend");
    CHECK([left tableView:left.table acceptDrop:drag row:0 dropOperation:NSTableViewDropOn] &&
        left.transfers==1 && wbSameListerURL(left.transferDst,y),"only drop copies, to opened folder and not incidental child");

    fake.draggingLocation=rowPoint(right,0); [right.table updateDragSpring:drag];
    WBRun(.55,NSDefaultRunLoopMode);
    CHECK(right.reveals==1 && wbSameListerURL(right.directory,w) && right.transfers==0,"same drag into a different lister");
    [right.table.dragSpring reset]; right.directory=b;
    fake.draggingSequenceNumber++; fake.draggingLocation=rowPoint(right,0);
    [right.table updateDragSpring:drag]; CHECK(right.table.dragSpring.timer!=nil,"new drag can arm");
    [right.table.dragSpring reset];
    WBRun(.55,NSDefaultRunLoopMode);
    CHECK(right.reveals==1,"leaving or ending drag disarms timer");

    [right updateDriveStrip:@[@{@"url":b,@"name":@"Example Share"}]];
    WBDriveSpringButton *mac=(id)right.driveStrip.documentView.subviews[0],*share=(id)right.driveStrip.documentView.subviews[1];
    CHECK([mac isKindOfClass:WBDriveSpringButton.class] && [share isKindOfClass:WBDriveSpringButton.class],"both mounted share and Mac toolbar drive register spring hover");
    fake.draggingSequenceNumber++;
    CHECK([share draggingEntered:drag]==NSDragOperationNone,"volume toolbar does not accept a file transfer");
    [share draggingExited:drag]; WBRun(.55,NSDefaultRunLoopMode);
    CHECK(right.reveals==1 && right.transfers==0,"leaving volume icon disarms timer");
    [share draggingEntered:drag]; WBRun(.55,NSDefaultRunLoopMode);
    CHECK(right.reveals==2 && wbSameListerURL(right.directory,b) && right.transfers==0,"volume icon navigates but never copies");
    [share draggingEnded:drag]; [mac draggingEntered:drag]; WBRun(.55,NSDefaultRunLoopMode);
    CHECK(right.reveals==3 && isComputer(right.directory) && right.transfers==0,"Mac icon opens computer view");
    [mac draggingExited:drag];

    right.directory=w; right.upButton.enabled=YES;
    CHECK([(id<NSDraggingDestination>)right.upButton draggingEntered:drag]==NSDragOperationNone &&
        wbSameListerURL(right.directory,b) && right.reveals==4,"Up remains immediate");
    puts("DragSpringSmoke PASS: settings default; real table rows, two listers, tracking/default run loop; dwell/reset, stationary drop, share/Mac, Up");
    return 0;
 }
}
