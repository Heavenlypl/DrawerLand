
#define main wbNavigationAppMain
#import "Workbench.m"
#undef main

@interface WB103Desk : Desk
@property NSUInteger trashRequests,infoRequests;
@end
@implementation WB103Desk
-(void)trashSelectedFiles:(id)sender { self.trashRequests++; }
-(void)showSelectedProperties:(id)sender { self.infoRequests++; }
@end
static BOOL wb103Wait(Desk *d) {
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:5];
    while(d.listingBusy && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    return !d.listingBusy;
}
static NSInteger wb103Row(Desk *d,NSString *name) {
    return (NSInteger)[d.items indexOfObjectPassingTest:^BOOL(NSDictionary *item,NSUInteger i,BOOL *stop){
        return [item[@"name"] isEqualToString:name];
    }];
}
static BOOL wb103Position(Desk *d,NSString *top,NSString *selected,CGFloat offset,BOOL set) {
    NSInteger a=wb103Row(d,top), s=wb103Row(d,selected);
    if(a==(NSInteger)NSNotFound || s==(NSInteger)NSNotFound)return NO;
    NSScrollView *list=d.table.enclosingScrollView;
    CGFloat y=NSMinY([d.table rectOfRow:a])+offset;
    if(set){
        [d.table selectRowIndexes:[NSIndexSet indexSetWithIndex:s] byExtendingSelection:NO];
        [list.contentView scrollToPoint:NSMakePoint(0,y)];
        [list reflectScrolledClipView:list.contentView];
    }
    return fabs(list.contentView.bounds.origin.y-y)<.75 && [d.table.selectedRowIndexes containsIndex:s];
}
static NSEvent *wb103Key(NSWindow *w,NSString *text,NSString *plain,unsigned short key,NSEventModifierFlags mods,BOOL repeated) {
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:mods timestamp:0
                       windowNumber:w.windowNumber context:nil characters:text charactersIgnoringModifiers:plain isARepeat:repeated keyCode:key];
}
static int wb103Run(NSString *fixture) {
    DLStart(nil);
    (void)[NSApplication sharedApplication];
    folderCache=[NSCache new]; sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    wbListQueue=[NSOperationQueue new]; wbRecentPaths=[NSMutableOrderedSet orderedSet];
    NSURL *base=[NSURL fileURLWithPath:fixture isDirectory:YES].URLByStandardizingPath;
    NSURL *root=[base URLByAppendingPathComponent:@"Root A" isDirectory:YES];
    NSURL *sub=[root URLByAppendingPathComponent:@"Sub B" isDirectory:YES];
    NSURL *other=[base URLByAppendingPathComponent:@"Sibling C" isDirectory:YES];
    WorkbenchApp *app=[WorkbenchApp new];
    app.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,1200,680)
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    app.desktop=[[DesktopSurface alloc] initWithFrame:app.window.contentView.bounds];
    app.window.contentView=app.desktop;
    app.drawers=[NSMutableArray array];
    WB103Desk *a=[WB103Desk new],*b=[WB103Desk new];
    for(WB103Desk *d in @[a,b]){
        d.window=app.window; d.smoke=YES;
        [d buildIn:app.desktop frame:NSMakeRect(d==a?0:600,0,560,380)]; [app.drawers addObject:d];
        __weak WB103Desk *weakDesk=d; __weak WorkbenchApp *weakApp=app;
        d.table.trashKey=^BOOL(BOOL repeated){return [weakApp trashFromKeyboardIn:weakDesk repeated:repeated];};
    }
    __weak WorkbenchApp *mouseApp=app;
    app.window.mouseNavigate=^BOOL(DrawerPane *pane,BOOL forward){return [mouseApp handleHistoryMouseInPane:pane forward:forward];};
    [app promote:a]; [app.window makeFirstResponder:a.table];
    [a navigate:root remember:NO completion:nil]; [b navigate:root remember:NO completion:nil];
    if(!wb103Wait(a)||!wb103Wait(b) || !wb103Position(a,@"item-030",@"item-033",7,YES) ||
       !wb103Position(b,@"item-055",@"item-056",11,YES))return 141;

    [a navigate:sub remember:YES completion:nil];
    if(!wb103Wait(a) || !wb103Position(a,@"item-022",@"item-025",5,YES))return 142;
    [a goBack:nil];
    if(!wb103Position(a,@"item-030",@"item-033",7,NO) || !wb103Position(b,@"item-055",@"item-056",11,NO))return 143;
    [a goForward:nil];
    if(!wb103Position(a,@"item-022",@"item-025",5,NO) || !wb103Wait(a))return 144;
    [a goBack:nil]; [a reload:nil]; if(!wb103Wait(a) || a.forwardHistory.count!=1)return 145;
    [app promote:b];
    if(![app handleHistoryMouseInPane:a.pane forward:YES] || app.active!=a || !wbSameListerURL(a.directory,sub) ||
       b.forwardHistory.count || !wb103Position(a,@"item-022",@"item-025",5,NO))return 146;

    // Native window button event (not only the callback). The active lister is the fallback
    // when the synthetic event has no screen/window location.
    [a goBack:nil];
    CGEventRef mouse=CGEventCreateMouseEvent(NULL,kCGEventOtherMouseDown,CGPointZero,(CGMouseButton)4);
    CGEventSetIntegerValueField(mouse,kCGMouseEventButtonNumber,4);
    NSEvent *forwardEvent=[NSEvent eventWithCGEvent:mouse]; CFRelease(mouse);
    if(forwardEvent.buttonNumber!=4)return 162;
    [app.window sendEvent:forwardEvent];
    if(!wbSameListerURL(a.directory,sub))return 163;

    // Real menu dispatch, with the same menu items installed by the production launch.
    NSMenu *main=[NSMenu new]; NSMenuItem *view=[NSMenuItem new];
    [main addItem:view]; view.submenu=[[NSMenu alloc] initWithTitle:@"View"];
    [app addListerNavigationMenuItems:view.submenu]; NSApp.mainMenu=main;
    BOOL (^key)(NSString *,NSString *,unsigned short,NSEventModifierFlags)=^BOOL(NSString *c,NSString *u,unsigned short code,NSEventModifierFlags mods){
        return [NSApp.mainMenu performKeyEquivalent:wb103Key(app.window,c,u,code,mods,NO)];
    };
    if(!key(@"[",@"[",33,NSEventModifierFlagCommand) || !wbSameListerURL(a.directory,root) ||
       !key(@"]",@"]",30,NSEventModifierFlagCommand) || !wbSameListerURL(a.directory,sub))return 147;
    unichar upChar=NSUpArrowFunctionKey;
    NSString *up=[NSString stringWithCharacters:&upChar length:1];
    if(!key(up,up,126,NSEventModifierFlagCommand|NSEventModifierFlagFunction) || !wbSameListerURL(a.directory,root))return 148;
    [a goBack:nil];
    if(!a.forwardHistory.count)return 149;
    [a navigate:other remember:YES completion:nil]; [a goForward:nil];
    if(a.forwardHistory.count || !wbSameListerURL(a.directory,other) || !wb103Wait(a))return 150;

    [a navigate:root remember:YES completion:nil];
    if(!wb103Wait(a)|| !wb103Position(a,@"item-025",@"item-028",3,YES))return 151;
    if(!key(@"i",@"i",34,NSEventModifierFlagCommand) || a.infoRequests!=1)return 152;
    if(!key(@"G",@"G",5,NSEventModifierFlagCommand|NSEventModifierFlagShift))return 153;
    NSTextView *editor=(NSTextView *)a.pathView.currentEditor;
    if(!editor || editor.selectedRange.length!=editor.string.length)return 154;
    [app.window makeFirstResponder:a.table];
    if(!key(@"l",@"l",37,NSEventModifierFlagCommand) || !a.pathView.currentEditor)return 155;
    [app.window makeFirstResponder:a.table];

    NSPoint pos=[a.pathView convertPoint:NSMakePoint(8,10) toView:nil];
    NSEvent *click=[NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:pos modifierFlags:0
                      timestamp:0 windowNumber:app.window.windowNumber context:nil eventNumber:11 clickCount:1 pressure:1];
    [a.pathView mouseDown:click];
    editor=(NSTextView *)a.pathView.currentEditor;
    if(!editor || editor.string.length<5 || !NSEqualRanges(editor.selectedRange,NSMakeRange(0,editor.string.length)))return 156;
    NSUInteger length=editor.string.length;
    [editor setSelectedRange:NSMakeRange(length,0)];
    [editor insertText:@"x" replacementRange:NSMakeRange(NSNotFound,0)];
    if(editor.string.length!=length+1 || editor.selectedRange.location!=length+1 || editor.selectedRange.length)return 157;

    unichar deleteChar=NSDeleteFunctionKey;
    NSString *del=[NSString stringWithCharacters:&deleteChar length:1], *bs=@"\x7f";
    [a.table keyDown:wb103Key(app.window,del,del,117,NSEventModifierFlagFunction,NO)];
    if(a.trashRequests)return 158;  // editing path / not table focus
    [app.window makeFirstResponder:a.table];
    [a.table keyDown:wb103Key(app.window,del,del,117,NSEventModifierFlagFunction,NO)];
    [a.table keyDown:wb103Key(app.window,bs,bs,51,NSEventModifierFlagCommand,NO)];
    [a.table keyDown:wb103Key(app.window,bs,bs,51,NSEventModifierFlagCommand,YES)];
    if(a.trashRequests!=2)return 159;
    a.findText=@"item";
    [a.table keyDown:wb103Key(app.window,del,del,117,NSEventModifierFlagFunction,NO)];
    [a.table keyDown:wb103Key(app.window,bs,bs,51,NSEventModifierFlagCommand,NO)];
    if(a.trashRequests!=2)return 160;
    a.findText=nil;
    [app promote:b]; [app.window makeFirstResponder:b.table];
    [a.table keyDown:wb103Key(app.window,del,del,117,NSEventModifierFlagFunction,NO)];
    if(a.trashRequests!=2 || b.trashRequests)return 161;
    puts("PASS: native lister path first-click selection/editing, both history directions and branch, native menu shortcut dispatch, mouse-forward routing, active-table Trash only");
    return 0;
}
int main(int argc,char **argv) {
    @autoreleasepool { return argc==2?wb103Run(@(argv[1])):2; }
}

