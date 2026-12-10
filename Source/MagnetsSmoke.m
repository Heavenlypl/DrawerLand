#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(C,N) do { if(!(C)) { fprintf(stderr,"MagnetsSmoke: %s, line %d\n",N,__LINE__);return 1; } } while(0)
static WBMagneticDrag *start(CGFloat previousY) {
    WBMagneticDrag *drag=[WBMagneticDrag new]; drag.previousRawY=previousY; return drag;
}
static NSEvent *event(NSEventType type,CGFloat x,CGFloat y) {
    return [NSEvent mouseEventWithType:type location:NSMakePoint(x,y) modifierFlags:0 timestamp:0 windowNumber:0 context:nil eventNumber:0 clickCount:1 pressure:1];
}
int main(void) {
 @autoreleasepool {
    NSView *host=[[NSView alloc] initWithFrame:NSMakeRect(0,0,1800,950)];
    DrawerPane *a=[[DrawerPane alloc] initWithFrame:NSMakeRect(240,200,520,280)];
    DrawerPane *b=[[DrawerPane alloc] initWithFrame:NSMakeRect(760,230,520,340)];
    [host addSubview:a]; [host addSubview:b];
    DrawerGrip *grip=[DrawerGrip new]; grip.pane=a;
    [grip mouseDown:event(NSEventTypeLeftMouseDown,250,450)];
    [grip mouseDragged:event(NSEventTypeLeftMouseDragged,255,475)];
    CHECK(NSEqualRects(a.frame,NSMakeRect(240,230,520,280)),"left of neighbor, moving up to bottom, no resize");
    [grip mouseDragged:event(NSEventTypeLeftMouseDragged,261,491)];
    CHECK(NSEqualRects(a.frame,NSMakeRect(240,230,520,280)),"hold both edges through the hysteresis band");
    [grip mouseDragged:event(NSEventTypeLeftMouseDragged,261,496)];
    CHECK(NSEqualRects(a.frame,NSMakeRect(240,246,520,280)),"release bottom at 16pt but retain side");
    [grip mouseDragged:event(NSEventTypeLeftMouseDragged,261,534)];
    CHECK(NSEqualRects(a.frame,NSMakeRect(240,290,520,280)),"capture the upper edge after pulling free");
    [grip mouseDragged:event(NSEventTypeLeftMouseDragged,234,534)];
    CHECK(NSEqualRects(a.frame,NSMakeRect(224,290,520,280)),"side release opens a gap but preserves the independent alignment");
    [grip mouseUp:event(NSEventTypeLeftMouseUp,234,534)];
    CHECK(grip.magneticDrag==nil,"mouse-up clears held targets");

    a.frame=NSMakeRect(765,315,520,280); b.frame=NSMakeRect(240,230,520,340);
    [grip mouseDown:event(NSEventTypeLeftMouseDown,800,550)];
    [grip mouseDragged:event(NSEventTypeLeftMouseDragged,800,532)];
    CHECK(NSEqualRects(a.frame,NSMakeRect(765,290,520,280)),"right side, moving down aligns upper edge without closing the gap");
    [grip mouseUp:event(NSEventTypeLeftMouseUp,800,532)];

    WBMagneticDrag *d=start(215);
    NSRect raw=NSMakeRect(765,239,520,325);
    CHECK(NSMinY(wbDragMagneticFrame(raw,a,d))==230 && d.yEdge==WBMagneticYBottom,"upward step crossing both bands chooses first, not nearest");
    d=start(260);
    raw.origin.y=236;
    CHECK(NSMinY(wbDragMagneticFrame(raw,a,d))==245 && d.yEdge==WBMagneticYTop,"downward step crossing both bands chooses first, not nearest");
    d=start(120);
    raw=NSMakeRect(765,167,520,400);
    CHECK(NSMinY(wbDragMagneticFrame(raw,a,d))==170 && d.yEdge==WBMagneticYTop,"moving pane taller on right: upper edge first when ascending");
    d=start(250);
    raw.origin.y=237;
    CHECK(NSMinY(wbDragMagneticFrame(raw,a,d))==230 && d.yEdge==WBMagneticYBottom,"moving pane taller on right: bottom edge first when descending");

    d=start(5);
    raw=NSMakeRect(245,574,520,280);
    CHECK(NSEqualRects(wbDragMagneticFrame(raw,a,d),NSMakeRect(240,570,520,280)),"top/bottom adjacency also aligns the nearest vertical side");
    d=start(5);
    b.zoomed=YES;
    CHECK(NSEqualRects(wbDragMagneticFrame(raw,a,d),raw),"zoomed pane never attracts");
    b.zoomed=NO; b.hidden=YES;
    CHECK(NSEqualRects(wbDragMagneticFrame(raw,a,d),raw),"hidden pane never attracts");
    b.hidden=NO;

    d=start(34); a.safeBottom=50; b.frame=NSMakeRect(240,45,520,340);
    raw=NSMakeRect(765,50,520,280);
    CHECK(NSEqualRects(wbDragMagneticFrame(raw,a,d),NSMakeRect(760,50,520,280)) && d.yEdge==WBMagneticYNone,"reject alignment outside usable desktop");
    puts("MagnetsSmoke PASS: drag lifecycle, both directions, both sides, unequal heights, first crossing, hysteresis, vertical adjacency, validity");
    return 0;
 }
}
