#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(C,N) do { if(!(C)) { fprintf(stderr,"PairCloseSmoke: %s, line %d\n",N,__LINE__);return 1; } } while(0)
@interface WBPairCloseFixture : WorkbenchApp
@end
@implementation WBPairCloseFixture
-(Desk *)makeDrawer:(NSURL *)url smoke:(BOOL)smoke {
    return [super makeDrawer:url smoke:YES];
}
@end
static WBPairCloseFixture *fixture(CGFloat width) {
    WBPairCloseFixture *app=[WBPairCloseFixture new]; app.drawers=[NSMutableArray new];
    app.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,width,1020)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    app.desktop=[[DesktopSurface alloc] initWithFrame:app.window.contentView.bounds];
    app.window.contentView=app.desktop;
    app.pairMenu=[[NSMenuItem alloc] initWithTitle:DL(@"ui.two_listers_source_and_target") action:@selector(togglePair:) keyEquivalent:@"2"];
    app.pairMenu.target=app;
    return app;
}
static void openPair(WBPairCloseFixture *app) { [NSApp sendAction:app.pairMenu.action to:app.pairMenu.target from:app.pairMenu]; }
static void clickX(Desk *desk) {
    for(NSView *view in desk.titleGrip.subviews)if([view isKindOfClass:CloseGadget.class]){
        [(CloseGadget *)view performClick:nil];return;
    }
}
static EdgeGrip *gripWithEdges(Desk *desk,DrawerEdge edges) {
    for(NSView *view in desk.pane.subviews)if([view isKindOfClass:EdgeGrip.class] && ((EdgeGrip *)view).edges==edges)
        return (EdgeGrip *)view;
    return nil;
}
static NSEvent *event(NSWindow *window,NSEventType type,NSPoint p) {
    return [NSEvent mouseEventWithType:type location:p modifierFlags:0 timestamp:0 windowNumber:window.windowNumber
        context:nil eventNumber:1 clickCount:1 pressure:1];
}
static void gesture(NSView *view,NSWindow *window,NSPoint p,CGFloat dx,CGFloat dy) {
    NSPoint q=NSMakePoint(p.x+dx,p.y+dy);
    [view mouseDown:event(window,NSEventTypeLeftMouseDown,p)];
    [view mouseDragged:event(window,NSEventTypeLeftMouseDragged,q)];
    [view mouseUp:event(window,NSEventTypeLeftMouseUp,q)];
}
int main(void) {
 @autoreleasepool {
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    DLStart(@"pl");
    NSURL *url=[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
    WBPairCloseFixture *app=fixture(1800);
    Desk *unrelated=[app makeDrawer:url smoke:YES];
    openPair(app);
    Desk *a=app.pairA,*b=app.pairB;
    CHECK(a && b && app.drawers.count==3,"menu opens a new, full-width pair");
    b.deleteBusy=YES; clickX(a);
    CHECK(app.drawers.count==3 && [app canCloseMenuPairFrom:a],"paired X honors busy peer");
    b.deleteBusy=NO;
    EdgeGrip *edge=gripWithEdges(a,EdgeTop);
    CHECK(edge,"find actual top edge");
    gesture(edge,app.window,NSMakePoint(500,968),0,100);
    CHECK([app canCloseMenuPairFrom:a],"clamped, no-op resizing leaves shared close active");
    clickX(b);
    CHECK(app.drawers.count==1 && app.drawers.firstObject==unrelated && !app.pairA && !app.pairB,
        "real X closes both pristine listers, not a third one");

    openPair(app);a=app.pairA;b=app.pairB;
    NSRect oldA=a.pane.frame,oldB=b.pane.frame;
    edge=gripWithEdges(a,EdgeRight);
    CHECK(edge,"find real seam edge");
    gesture(edge,app.window,NSMakePoint(NSMaxX(oldA)-2,300),40,0);
    CHECK(!NSEqualSizes(oldA.size,a.pane.frame.size) && !NSEqualSizes(oldB.size,b.pane.frame.size) &&
        wbGroupMembers(a.pane).count==2 && ![app canCloseMenuPairFrom:a],"seam adjusts both panes but disarms shared X");
    gesture(edge,app.window,NSMakePoint(NSMaxX(a.pane.frame)-2,300),-40,0);
    CHECK(NSEqualRects(a.pane.frame,oldA) && NSEqualRects(b.pane.frame,oldB) && ![app canCloseMenuPairFrom:a],
        "resizing back to the original frames does not rearm the pair");
    clickX(a);
    CHECK(app.drawers.count==2 && !a.pane.superview && b.pane.superview,"after resize X closes only the clicked pane");
    clickX(b);

    // In a narrow desktop the official layout is a vertical pair.
    WBPairCloseFixture *narrow=fixture(940);
    openPair(narrow);Desk *top=narrow.pairA,*bottom=narrow.pairB;
    CHECK(top && bottom && NSMinY(top.pane.frame)>NSMinY(bottom.pane.frame),"menu creates a stacked pair when too narrow");
    clickX(top);
    CHECK(!narrow.drawers.count,"full-height menu pair closes together too");

    openPair(app);a=app.pairA;b=app.pairB;
    edge=gripWithEdges(a,EdgeRight);gesture(edge,app.window,NSMakePoint(NSMaxX(a.pane.frame)-2,300),40,0);
    openPair(app);
    CHECK(app.drawers.count==5 && a.pane.superview && b.pane.superview && app.pairA!=a && app.pairB!=b,
        "menu after resize opens a fresh pair without closing either previous lister");
    openPair(app);
    CHECK(app.drawers.count==3 && a.pane.superview && b.pane.superview,"menu closes the pristine pair only");
    clickX(a);clickX(b);

    Desk *left=[app makeDrawer:url smoke:YES],*right=[app makeDrawer:url smoke:YES];
    left.pane.frame=NSMakeRect(210,160,520,320); right.pane.frame=NSMakeRect(760,160,520,320);
    gesture(right.titleGrip,app.window,NSMakePoint(800,470),-28,0);
    CHECK(wbGroupMembers(right.pane).count==2 && ![app canCloseMenuPairFrom:right],"title gesture creates manual magnetic group only");
    clickX(right);
    CHECK(app.drawers.count==2 && left.pane.superview && !right.pane.superview && wbGroupMembers(left.pane).count==1,
        "real X closes only one pane in a manual group");
    clickX(left);

    openPair(app);a=app.pairA;b=app.pairB;
    NSRect starting=a.pane.frame;
    gesture(a.titleGrip,app.window,NSMakePoint(NSMinX(starting)+130,NSMaxY(starting)-10),0,0);
    CHECK([app canCloseMenuPairFrom:a],"click or empty motion doesn't invalidate");
    // Pure menu geometry no longer fills a desktop which became larger without resizing either pane.
    [app.desktop setFrameSize:NSMakeSize(NSWidth(app.desktop.frame)+80,NSHeight(app.desktop.frame))];
    CHECK(![app canCloseMenuPairFrom:a],"menu pair not filling current desktop is not eligible");
    clickX(b);
    CHECK(a.pane.superview && !b.pane.superview,"X in incomplete desktop layout closes only itself");
    puts("PairCloseSmoke PASS: real menu and each actual X; horizontal/vertical; blocked and real resize; restored geometry; manual group; incomplete desktop");
    return 0;
 }
}

