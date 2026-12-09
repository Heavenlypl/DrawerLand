#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(C,N) do { if(!(C)) { fprintf(stderr,"AlignListersSmoke: %s, line %d\n",N,__LINE__);return 1; } } while(0)
static NSEvent *event(NSEventType type,CGFloat x,CGFloat y) {
    return [NSEvent mouseEventWithType:type location:NSMakePoint(x,y) modifierFlags:0 timestamp:0 windowNumber:0 context:nil eventNumber:0 clickCount:1 pressure:1];
}
static void gesture(NSView *grip,CGFloat x,CGFloat y) {
    [grip mouseDown:event(NSEventTypeLeftMouseDown,700,400)];
    [grip mouseDragged:event(NSEventTypeLeftMouseDragged,700+x,400+y)];
    [grip mouseUp:event(NSEventTypeLeftMouseUp,700+x,400+y)];
}
int main(void) {
 @autoreleasepool {
    NSView *host=[[NSView alloc] initWithFrame:NSMakeRect(0,0,1800,1020)];
    DrawerPane *a=[[DrawerPane alloc] initWithFrame:NSZeroRect];
    DrawerPane *b=[[DrawerPane alloc] initWithFrame:NSZeroRect];
    [host addSubview:a]; [host addSubview:b];
    DrawerGrip *title=[DrawerGrip new]; title.pane=a;
    EdgeGrip *edge=[EdgeGrip new]; edge.pane=a;

    b.frame=NSMakeRect(300,548,650,300); a.frame=NSMakeRect(245,200,540,300);
    NSRect other=b.frame; gesture(title,49,0);
    CHECK(NSMinX(a.frame)==300 && NSMaxY(a.frame)==500 && wbGroupMembers(a).count==1 && NSEqualRects(b.frame,other),
        "first align left while preserving the 48 point gap");
    edge.edges=EdgeRight; gesture(edge,105,0);
    CHECK(NSMinX(a.frame)==300 && NSMaxX(a.frame)==950 && NSMaxY(a.frame)==500 && wbGroupMembers(a).count==1 &&
          NSEqualRects(b.frame,other),"then snap width without moving either the fixed left side or the neighbor");
    gesture(title,0,42);
    CHECK(NSMaxY(a.frame)==NSMinY(b.frame) && wbGroupMembers(a).count==2 && NSEqualRects(b.frame,other),
        "upward title drag finally joins the group");
    edge.edges=EdgeBottom; gesture(edge,0,-30);
    CHECK(wbGroupMembers(a).count==2 && NSHeight(a.frame)>300 && NSHeight(b.frame)>300,"group resize remains operational");
    gesture(title,0,-75);
    CHECK(wbGroupMembers(a).count==1,"pulling away still detaches");

    wbGroupUnlink(a); a.frame=NSMakeRect(438,200,540,300); b.frame=NSMakeRect(300,548,650,300);
    other=b.frame; gesture(title,-23,0);
    CHECK(NSMaxX(a.frame)==950 && NSMaxY(a.frame)==500 && wbGroupMembers(a).count==1,"right edges align across the gap");
    edge.edges=EdgeLeft; gesture(edge,-104,0);
    CHECK(NSMinX(a.frame)==300 && NSMaxX(a.frame)==950 && NSEqualRects(b.frame,other),"left handle snaps and right edge stays fixed");

    wbGroupUnlink(a); a.frame=NSMakeRect(260,175,520,310);b.frame=NSMakeRect(824,235,520,385);
    other=b.frame; gesture(title,0,54);
    CHECK(NSMinY(a.frame)==235 && NSMaxX(a.frame)==780 && wbGroupMembers(a).count==1,"side-by-side bottom alignment retains the gap");
    edge.edges=EdgeTop;gesture(edge,0,70);
    CHECK(NSMinY(a.frame)==235 && NSMaxY(a.frame)==620 && NSEqualRects(b.frame,other) && wbGroupMembers(a).count==1,
        "top handle snaps, bottom and neighbor stay put");
    gesture(title,39,0);
    CHECK(NSMaxX(a.frame)==NSMinX(b.frame) && wbGroupMembers(a).count==2,"sideways intentional contact joins");

    wbGroupUnlink(a); a.frame=NSMakeRect(260,338,520,310);
    gesture(title,0,-23);
    CHECK(NSMaxY(a.frame)==620 && NSMaxX(a.frame)==780 && wbGroupMembers(a).count==1,"side-by-side top alignment retains the gap");
    edge.edges=EdgeBottom;gesture(edge,0,-70);
    CHECK(NSMinY(a.frame)==235 && NSMaxY(a.frame)==620 && NSEqualRects(b.frame,other),"bottom handle snaps, top and neighbor stay put");

    b.frame=NSMakeRect(300,505,650,300); a.frame=NSMakeRect(245,200,540,300);
    gesture(title,49,0);
    CHECK(NSMinX(a.frame)==300 && NSMaxY(a.frame)==500 && wbGroupMembers(a).count==1,
        "tangential drag must not join even within the usual seam distance");
    a.frame=NSMakeRect(245,205,540,300);
    gesture(title,49,0);
    CHECK(NSMinX(a.frame)==300 && NSMaxY(a.frame)==505 && wbGroupMembers(a).count==1,
        "a previously touching independent frame is not joined by a tangential drag");
    a.frame=NSMakeRect(245,75,540,300);
    gesture(title,49,0);
    CHECK(NSMinX(a.frame)==294,"far-away window does not attract");
    puts("AlignListersSmoke PASS: align across gap; both width and height handles; join only on intentional drag; group resize/detach");
    return 0;
 }
}

