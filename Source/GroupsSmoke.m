#import <AppKit/AppKit.h>
#define main szufMain
#import "Workbench.m"
#undef main
#define CHECK(x) do{ if(!(x)){fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#x);return 1;} }while(0)
static BOOL closeEnough(CGFloat a, CGFloat b){return fabs(a-b)<.03;}
@interface WBGroupsFixture : WorkbenchApp
@end
@implementation WBGroupsFixture
-(Desk *)makeDrawer:(NSURL *)url smoke:(BOOL)smoke{
    return [super makeDrawer:url smoke:YES];
}
@end
static NSEvent *event(NSWindow *w,NSEventType type,NSPoint p) {
    return [NSEvent mouseEventWithType:type location:p modifierFlags:0 timestamp:0 windowNumber:w.windowNumber
        context:nil eventNumber:1 clickCount:1 pressure:1];
}
int main(void){
 @autoreleasepool {
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    DLStart(@"pl");
    WBGroupsFixture *app=[WBGroupsFixture new]; app.drawers=[NSMutableArray new];
    app.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,1800,1020)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    app.desktop=[[DesktopSurface alloc] initWithFrame:app.window.contentView.bounds]; app.window.contentView=app.desktop;
    app.pairMenu=[NSMenuItem new];
    NSURL *url=[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
    Desk *previous=[app makeDrawer:url smoke:YES]; CHECK(app.drawers.count==1);
    [app togglePair:nil]; CHECK(app.drawers.count==3);
    Desk *left=app.pairA,*right=app.pairB;
    CHECK(left && right && left!=previous && right!=previous && left!=right && !left.targetRole && right.targetRole);
    [left.roleButton performClick:nil]; CHECK(left.targetRole && !right.targetRole);
    [left.roleButton performClick:nil]; CHECK(!left.targetRole && right.targetRole);
    CHECK(wbGroupMembers(left.pane).count==2 && [wbGroupMembers(left.pane) containsObject:right.pane]);
    NSRect oldA=left.pane.frame,oldB=right.pane.frame;
    WBGroupResize seam=wbGroupStartResize(left.pane); CHECK(seam!=nil);
    seam(EdgeRight,44,0);
    CHECK(closeEnough(NSMaxX(left.pane.frame),NSMinX(right.pane.frame)) &&
       closeEnough(NSWidth(left.pane.frame),NSWidth(oldA)+44) && closeEnough(NSWidth(right.pane.frame),NSWidth(oldB)-44));
    EdgeGrip *edge=[[EdgeGrip alloc] initWithFrame:NSZeroRect];edge.pane=right.pane;edge.edges=EdgeTop;
    NSPoint pos=NSMakePoint(10,100);
    [edge mouseDown:event(app.window,NSEventTypeLeftMouseDown,pos)];
    [edge mouseDragged:event(app.window,NSEventTypeLeftMouseDragged,NSMakePoint(10,40))];
    [edge mouseUp:event(app.window,NSEventTypeLeftMouseUp,NSMakePoint(10,40))];
    CHECK(closeEnough(NSHeight(left.pane.frame),NSHeight(oldA)-60) && closeEnough(NSHeight(left.pane.frame),NSHeight(right.pane.frame)));
    right.deleteBusy=YES;[left close:nil];CHECK(app.drawers.count==2 && [app.drawers containsObject:right]);
    right.deleteBusy=NO;[right close:nil]; CHECK(app.drawers.count==1 && app.drawers.firstObject==previous && previous.pane.superview);
    [app togglePair:nil]; left=app.pairA;right=app.pairB;
    // Keep an unrelated lister geometrically adjacent without any actual gluing gesture.
    previous.pane.frame=NSMakeRect(NSMaxX(right.pane.frame),NSMinY(right.pane.frame),520,260);
    CHECK(![wbGroupMembers(right.pane) containsObject:previous.pane]);
    left.pane.frame=NSOffsetRect(left.pane.frame,0,NSHeight(left.pane.frame)+25);
    wbGroupFinishMove(left.pane);
    CHECK(wbGroupMembers(left.pane).count==1);
    [left close:nil]; CHECK(app.drawers.count==2 && [app.drawers containsObject:right] && [app.drawers containsObject:previous]);
    [right close:nil];CHECK(app.drawers.count==1);

    // Manually group a 2×2 cluster from four independent listers.
    NSMutableArray<Desk *> *four=[NSMutableArray new];
    for(NSUInteger i=0;i<4;i++){
        Desk *d=[app makeDrawer:url smoke:YES]; [four addObject:d];
        d.pane.frame=NSMakeRect(220+(i%2)*540,170+(i/2)*310,540,310);
        wbGroupFinishMove(d.pane);
    }
    for(Desk *d in four)CHECK(wbGroupMembers(d.pane).count==4);
    WBGroupResize interior=wbGroupStartResize(four[0].pane);
    interior(EdgeRight,12,0);
    CHECK(closeEnough(NSMaxX(four[0].pane.frame),NSMinX(four[1].pane.frame)));
    CHECK(closeEnough(NSMaxX(four[2].pane.frame),NSMinX(four[3].pane.frame)));
    WBGroupResize outside=wbGroupStartResize(four[3].pane);outside(EdgeRight|EdgeTop,100,60);
    for(Desk *d in four)CHECK(wbGroupMembers(d.pane).count==4);
    CHECK(closeEnough(NSMaxX(four[3].pane.frame),1400) && closeEnough(NSMaxY(four[3].pane.frame),850));
    for(Desk *d in four)CHECK(NSWidth(d.pane.frame)>=520 && NSHeight(d.pane.frame)>=260);
    WBGroupResize clamped=wbGroupStartResize(four[3].pane);clamped(EdgeRight|EdgeTop,-900,-700);
    for(Desk *d in four)CHECK(wbGroupMembers(d.pane).count==4 && NSWidth(d.pane.frame)>=519.99 && NSHeight(d.pane.frame)>=259.99);
    [four[2] close:nil];CHECK(app.drawers.count==4 && ![app.drawers containsObject:four[2]]);
    for(Desk *d in four)if(d.pane.superview)[d close:nil];
    CHECK(app.drawers.count==1 && app.drawers.firstObject==previous);

    // Actual title-grip drag event snaps and registers only after release.
    previous.pane.frame=NSMakeRect(210,160,520,320);
    Desk *manual=[app makeDrawer:url smoke:YES]; manual.pane.frame=NSMakeRect(760,160,520,320);
    DrawerGrip *title=manual.titleGrip; NSPoint p=NSMakePoint(800,470);
    [title mouseDown:event(app.window,NSEventTypeLeftMouseDown,p)];
    [title mouseDragged:event(app.window,NSEventTypeLeftMouseDragged,NSMakePoint(772,470))];
    CHECK(wbGroupMembers(manual.pane).count==1);
    [title mouseUp:event(app.window,NSEventTypeLeftMouseUp,NSMakePoint(772,470))];
    CHECK(wbGroupMembers(manual.pane).count==2);
    [title mouseDown:event(app.window,NSEventTypeLeftMouseDown,p)];
    [title mouseDragged:event(app.window,NSEventTypeLeftMouseDragged,NSMakePoint(851,470))];
    [title mouseUp:event(app.window,NSEventTypeLeftMouseUp,NSMakePoint(851,470))];
    CHECK(wbGroupMembers(manual.pane).count==1);
    [manual close:nil];CHECK(app.drawers.count==1 && app.drawers.firstObject==previous);
    puts("PASS: new pair does not reuse listers, roles and linked close, busy guard, real grip joins/detaches, four lister seams/exterior/minima, unrelated windows preserved");
    return 0;
 }
}
