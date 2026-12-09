#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(C,N) do { if(!(C)) { fprintf(stderr,"Magnets105: %s, line %d\n",N,__LINE__);return 1; } } while(0)
static NSEvent *event(NSEventType type,CGFloat x,CGFloat y) {
    return [NSEvent mouseEventWithType:type location:NSMakePoint(x,y) modifierFlags:0 timestamp:0 windowNumber:0 context:nil eventNumber:0 clickCount:1 pressure:1];
}
static void down(NSView *grip) { [grip mouseDown:event(NSEventTypeLeftMouseDown,700,400)]; }
static void drag(NSView *grip,CGFloat x,CGFloat y) { [grip mouseDragged:event(NSEventTypeLeftMouseDragged,700+x,400+y)]; }
static void up(NSView *grip) { [grip mouseUp:event(NSEventTypeLeftMouseUp,700,400)]; }
int main(void) {
 @autoreleasepool {
    NSView *host=[[NSView alloc] initWithFrame:NSMakeRect(0,0,1800,950)];
    DrawerPane *a=[[DrawerPane alloc] initWithFrame:NSZeroRect];
    DrawerPane *b=[[DrawerPane alloc] initWithFrame:NSMakeRect(810,200,600,340)];
    [host addSubview:a]; [host addSubview:b];
    DrawerGrip *g=[DrawerGrip new]; g.pane=a;
    NSRect target=b.frame;
    a.frame=NSMakeRect(250,220,520,280); down(g); drag(g,29,0);
    CHECK(NSMinX(a.frame)==290 && NSMinY(a.frame)==220,"eastward ordinary side contact at 11pt");
    drag(g,54,0); CHECK(NSMinX(a.frame)==290,"same side holds at 14pt");
    drag(g,56,0); CHECK(NSMinX(a.frame)==306 && NSEqualRects(target,b.frame),"side releases at 16pt and never moves neighbor");
    up(g);
    a.frame=NSMakeRect(250,220,520,280); down(g); drag(g,54,0);
    CHECK(NSMinX(a.frame)==290,"crossing between samples catches even when landing 14pt beyond");
    up(g);
    a.frame=NSMakeRect(250,220,520,280); down(g); drag(g,290,0);
    CHECK(NSMinX(a.frame)==540,"fast event traversing contact from far away does not get stuck");
    up(g);
    b.frame=NSMakeRect(240,200,520,340);
    a.frame=NSMakeRect(810,220,520,280); down(g); drag(g,-64,0);
    CHECK(NSMinX(a.frame)==760,"westward ordinary crossing");
    up(g);
    a.safeBottom=70; a.frame=NSMakeRect(810,70,520,300); down(g); drag(g,-38,-450);
    CHECK(NSMinX(a.frame)==760 && NSMinY(a.frame)==70,"snap uses rendered overlap even after pointer overshoots bottom of desktop");
    up(g); a.safeBottom=0;
    b.frame=NSMakeRect(370,300,600,300);
    a.frame=NSMakeRect(340,621,520,280); down(g); drag(g,24,-15);
    CHECK(NSMinX(a.frame)==370 && NSMinY(a.frame)==600,"southward stacking aligns left edges");
    up(g);
    b.frame=NSMakeRect(370,415,600,300);
    a.frame=NSMakeRect(489,100,520,280); down(g); drag(g,-33,30);
    CHECK(NSMaxX(a.frame)==970 && NSMaxY(a.frame)==415,"northward stacking aligns right edges");
    up(g);

    EdgeGrip *edge=[EdgeGrip new];edge.pane=a;
    for(NSUInteger i=0;i<2;i++) {
        b.frame=i?NSMakeRect(240,215,520,390):NSMakeRect(794,215,520,390);
        CGFloat x=i?778:260;
        NSRect neighbor=b.frame;
        a.frame=NSMakeRect(x,260,520,310);
        edge.edges=EdgeTop; down(edge); drag(edge,0,29);
        CHECK(NSMaxY(a.frame)==605 && NSMinY(a.frame)==260 && NSEqualRects(b.frame,neighbor),"top resize snaps and preserves opposite edge and neighbor, left/right");
        drag(edge,0,48); CHECK(NSMaxY(a.frame)==605,"top resize held inside release zone");
        drag(edge,0,51); CHECK(NSMaxY(a.frame)==621,"top resize releases outside zone");
        up(edge);
        a.frame=NSMakeRect(x,260,520,310);
        edge.edges=EdgeBottom; down(edge); drag(edge,0,-41);
        CHECK(NSMinY(a.frame)==215 && NSMaxY(a.frame)==570 && NSEqualRects(b.frame,neighbor),"bottom resize snaps and preserves opposite edge and neighbor, left/right");
        up(edge);
        a.frame=NSMakeRect(x,260,520,380); edge.edges=EdgeTop; down(edge); drag(edge,0,-39);
        CHECK(NSMaxY(a.frame)==605,"top catches on downward resize too");
        up(edge);
        a.frame=NSMakeRect(x,195,520,375);
        edge.edges=EdgeBottom; down(edge); drag(edge,0,15);
        CHECK(NSMinY(a.frame)==215 && NSMaxY(a.frame)==570,"bottom catches on upward resize too");
        up(edge);
    }
    b.frame=NSMakeRect(810,215,520,390);
    a.frame=NSMakeRect(260,260,520,310); g.resizing=YES; down(g); drag(g,14,-41);
    CHECK(NSMinY(a.frame)==215 && NSMaxY(a.frame)==570 && NSMaxX(a.frame)==794,"legacy bottom-right grip also aligns only the moving edges");
    up(g);
    b.frame=NSMakeRect(840,215,520,390);
    a.frame=NSMakeRect(240,260,520,310); edge.edges=EdgeTop;down(edge);drag(edge,0,29);
    CHECK(NSMaxY(a.frame)==599,"a remote, non-neighbor window is ignored");
    up(edge);
    b.frame=NSMakeRect(765,215,520,390); b.hidden=YES;
    a.frame=NSMakeRect(240,260,520,310); edge.edges=EdgeTop;down(edge);drag(edge,0,29);
    CHECK(NSMaxY(a.frame)==599,"hidden window is ignored");
    puts("Magnets105 PASS: NSEvent E/W side contact, N/S stack alignment, eight vertical resize directions/sides, corner grip and release bounds");
    return 0;
 }
}

