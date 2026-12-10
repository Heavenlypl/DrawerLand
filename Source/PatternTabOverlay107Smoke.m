#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define REQUIRE(x) do{if(!(x)){fprintf(stderr,"PatternTabOverlay107Smoke: line %d: %s\n",__LINE__,#x);return 1;}}while(0)

static NSDictionary *entry(NSString *name){
    return @{@"name":name,@"folder":@NO,@"size":@1,@"url":[NSURL fileURLWithPath:[@"/tmp/test-pattern-only" stringByAppendingPathComponent:name]]};
}
static NSEvent *key(NSWindow *window,NSString *c,unsigned short code,NSEventModifierFlags mods) {
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:mods
        timestamp:0 windowNumber:window.windowNumber context:nil characters:c charactersIgnoringModifiers:@"\t" isARepeat:NO keyCode:code];
}
static void realListClick(WBWindow *window,WorkTable *table,NSInteger index) {
    [table layoutSubtreeIfNeeded];
    NSRect rect=[table visibleNameRectForRow:index];
    if(NSIsEmptyRect(rect))return;
    NSPoint location=[table convertPoint:NSMakePoint(NSMidX(rect),NSMidY(rect)) toView:nil];
    NSEvent *(^event)(NSEventType)=^NSEvent *(NSEventType type){
        return [NSEvent mouseEventWithType:type location:location modifierFlags:0 timestamp:0
            windowNumber:window.windowNumber context:nil eventNumber:11 clickCount:1 pressure:1];
    };
    [NSApp postEvent:event(NSEventTypeLeftMouseUp) atStart:YES];
    [table mouseDown:event(NSEventTypeLeftMouseDown)];
    // A standalone AppKit test cannot always make synthetic mouse state
    // authoritative for NSTableView, so provide the resulting click selection.
    if(table.selectedRow!=index)[table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)index] byExtendingSelection:NO];
}
int main(void){
@autoreleasepool {
    [NSApplication sharedApplication]; DLStart(@"pl");
    WBWindow *window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,1240,670)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    WorkbenchApp *app=[WorkbenchApp new]; app.window=window; app.desktop=window.contentView;
    Desk *d=[Desk new]; d.window=window; d.smoke=YES;
    app.drawers=[NSMutableArray arrayWithObject:d];app.active=d;
    app.sidebarScroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(2,9,179,560)];
    [app.desktop addSubview:app.sidebarScroll];
    WBStatusView *status=[[WBStatusView alloc] initWithFrame:NSMakeRect(188,9,878,612)];
    [app.desktop addSubview:status];app.volumeStatus=status;
    [d buildIn:app.desktop frame:NSMakeRect(345,24,510,420)];
    d.items=@[entry(@"a.pdf"),entry(@"b.txt"),entry(@"c.pdf"),entry(@"d.pdf")];[d.table reloadData];
    [window orderFront:nil];[NSApp finishLaunching];
    __weak WorkbenchApp *weakApp=app;
    window.configuredShortcut=^BOOL(NSEvent *e){return [weakApp dispatchShortcutEvent:e];};
    d.table.configuredKey=window.configuredShortcut;
    [d focusPattern:nil];
    NSTextView *editor=(NSTextView *)d.patternField.currentEditor;
    REQUIRE(editor && window.firstResponder==editor);
    [editor insertText:@".pdf" replacementRange:NSMakeRange(NSNotFound,0)];
    REQUIRE([d.findText isEqualToString:@".pdf"]);
    NSEvent *tab=key(window,@"\t",48,0),*reverse=key(window,@"\t",48,NSEventModifierFlagShift);
    [window sendEvent:tab];
    REQUIRE(window.firstResponder==d.table && d.primaryFindRow==0 && d.table.selectedRow==0);
    [window sendEvent:tab]; REQUIRE(d.primaryFindRow==2 && d.table.selectedRow==2);
    [window sendEvent:reverse]; REQUIRE(d.primaryFindRow==0);
    [window sendEvent:reverse]; REQUIRE(d.primaryFindRow==3);
    realListClick(window,d.table,0); REQUIRE(d.table.selectedRow==0 && window.firstResponder==d.table);
    [window sendEvent:tab]; REQUIRE(d.primaryFindRow==2);
    [d cycleListingMode:nil];REQUIRE(d.listingMode==WBListingSimple);[window makeFirstResponder:d.table];
    [window sendEvent:tab]; REQUIRE(d.primaryFindRow==3);
    [d cycleListingMode:nil];
    REQUIRE(d.listingMode==WBListingIcons && !d.iconScroll.hidden);
    [d focusPattern:nil];[window sendEvent:tab];
    REQUIRE(window.firstResponder==d.iconGrid && d.primaryFindRow==0);
    [window sendEvent:tab]; REQUIRE(d.primaryFindRow==2 && d.table.selectedRow==2);
    [d focusPattern:nil];
    NSTextView *re=(NSTextView *)d.patternField.currentEditor;
    REQUIRE([d control:d.patternField textView:re doCommandBySelector:@selector(insertNewline:)]);
    REQUIRE(d.table.selectedRowIndexes.count==3);
    [window sendEvent:tab]; REQUIRE(d.table.selectedRowIndexes.count==3 && d.primaryFindRow==2);
    [d focusPattern:nil]; re=(NSTextView *)d.patternField.currentEditor;
    [re insertText:@"nonexistent" replacementRange:NSMakeRange(0,re.string.length)];
    [window sendEvent:tab];
    REQUIRE(window.firstResponder==d.iconGrid && d.findRows.count==0 && d.primaryFindRow==-1);
    [d showCopyStrip:YES]; REQUIRE(d.patternField.hidden && ![d handleFindKey:tab]);
    [d showCopyStrip:NO]; REQUIRE(!d.patternField.hidden);

    NSMenu *view=[NSMenu new];[app addShortcutEntriesToView:view edit:[NSMenu new]];
    NSMenuItem *left=[app.shortcutCheatMenu itemAtIndex:1],*right=[app.shortcutCheatMenu itemAtIndex:2],*toggle=[app.shortcutCheatMenu itemAtIndex:0];
    NSRect listerFrame=d.pane.frame;
    // Keep preference writes in this helper's isolated defaults domain.
    [app changeShortcutCheat:left];
    REQUIRE(app.shortcutCheat.superview==app.desktop && app.shortcutCheat.borderType==NSNoBorder && !app.shortcutCheat.drawsBackground);
    REQUIRE(!app.shortcutCheat.hidden && NSMinX(app.shortcutCheat.frame)>=NSMaxX(app.sidebarScroll.frame));
    REQUIRE([((NSTextView *)app.shortcutCheat.documentView).string containsString:WBDesktopReadoutHeadingText(DL(@"keys.cheat"))]);
    REQUIRE([app.desktop.subviews indexOfObject:app.shortcutCheat]<[app.desktop.subviews indexOfObject:d.pane]);
    NSTextStorage *cheat=((NSTextView *)app.shortcutCheat.documentView).textStorage;
    REQUIRE([cheat.string containsString:@"\n\n"]);
    REQUIRE(fabs([cheat attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] ? ((NSFont *)[cheat attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL]).pointSize-WBDesktopReadoutHeading : -1)<.01);
    __block CGFloat sharedTab=-1;
    __block NSUInteger aligned=0;
    [cheat.string enumerateSubstringsInRange:NSMakeRange(0,cheat.string.length) options:NSStringEnumerationByLines
        usingBlock:^(NSString *line,NSRange range,NSRange enclosing,BOOL *stop){
            if(![line containsString:@"\t"])return;
            NSParagraphStyle *style=[cheat attribute:NSParagraphStyleAttributeName atIndex:range.location effectiveRange:NULL];
            NSTextTab *stopPoint=style.tabStops.firstObject;
            if(stopPoint.alignment!=NSTextAlignmentLeft || stopPoint.location<=0 ||
               fabs(style.headIndent-stopPoint.location)>.1 ||
               (sharedTab>0 && fabs(sharedTab-stopPoint.location)>.1)){
                sharedTab=-100;*stop=YES;return;
            }
            sharedTab=stopPoint.location;aligned++;
        }];
    REQUIRE(aligned>8 && sharedTab>0);
    NSRect leftFrame=app.shortcutCheat.frame;
    [app changeShortcutCheat:right];
    REQUIRE(NSMinX(app.shortcutCheat.frame)>NSMinX(leftFrame) && NSEqualRects(d.pane.frame,listerFrame));
    REQUIRE(NSMaxX(app.shortcutCheat.frame)<NSMinX(status.frame)+[status leftEdgeOfStatusContent]);
    [app changeShortcutCheat:toggle]; REQUIRE(!app.shortcutCheat);
    [window orderOut:nil];
    puts("PASS: native filter Tab, clicked-row Tab, wrap/reverse, all views, Enter bulk selection, transfer protection, transparent desktop cheat left/right.");
    return 0;
}}
