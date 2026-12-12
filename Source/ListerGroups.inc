typedef void (^WBGroupResize)(NSUInteger edges, CGFloat dx, CGFloat dy);

static BOOL wbGroupFramesTouch(NSRect x, NSRect y) {
    CGFloat ox=MIN(NSMaxX(x),NSMaxX(y))-MAX(NSMinX(x),NSMinX(y)),
            oy=MIN(NSMaxY(x),NSMaxY(y))-MAX(NSMinY(x),NSMinY(y));
    return (oy>=20 && (fabs(NSMaxX(x)-NSMinX(y))<.8 || fabs(NSMaxX(y)-NSMinX(x))<.8)) ||
           (ox>=20 && (fabs(NSMaxY(x)-NSMinY(y))<.8 || fabs(NSMaxY(y)-NSMinY(x))<.8));
}
static BOOL wbGroupTouching(DrawerPane *a, DrawerPane *b) {
    if(!a || !b || a==b || !a.superview || a.superview!=b.superview || a.hidden || b.hidden || a.zoomed || b.zoomed)return NO;
    return wbGroupFramesTouch(a.frame,b.frame);
}
static BOOL wbGroupSnapshotTouching(DrawerPane *a,DrawerPane *b) {
    if(!a || !b || a==b || !a.superview || a.superview!=b.superview || a.hidden || b.hidden)return NO;
    return wbGroupFramesTouch(a.zoomed?a.savedFrame:a.frame,b.zoomed?b.savedFrame:b.frame);
}
static void wbGroupUnlink(DrawerPane *a) {
    for(DrawerPane *peer in a.groupLinks.allObjects)[peer.groupLinks removeObject:a];
    [a.groupLinks removeAllObjects];
}
static void wbGroupRecordLink(DrawerPane *a,DrawerPane *b) {
    if(!a.groupLinks)a.groupLinks=[NSHashTable weakObjectsHashTable];
    if(!b.groupLinks)b.groupLinks=[NSHashTable weakObjectsHashTable];
    [a.groupLinks addObject:b]; [b.groupLinks addObject:a];
}
static void wbGroupLink(DrawerPane *a,DrawerPane *b) {
    if(wbGroupTouching(a,b))wbGroupRecordLink(a,b);
}
static void wbGroupFinishMove(DrawerPane *pane) {
    wbGroupUnlink(pane);
    for(NSView *peer in pane.superview.subviews)
        if([peer isKindOfClass:DrawerPane.class])wbGroupLink(pane,(DrawerPane *)peer);
}
static NSArray<DrawerPane *> *wbGroupMembers(DrawerPane *pane) {
    if(!pane.superview)return @[];
    NSMutableOrderedSet<DrawerPane *> *found=[NSMutableOrderedSet orderedSetWithObject:pane];
    for(NSUInteger i=0;i<found.count;i++){
        DrawerPane *source=found[i];
        for(DrawerPane *peer in source.groupLinks.allObjects)
            if(wbGroupTouching(source,peer))[found addObject:peer];
    }
    return found.array;
}
static NSArray<NSValue *> *wbGroupLayoutAxis(NSArray<DrawerPane *> *panes,NSArray<NSValue *> *frames,
    NSRect room,NSRect grabbed,BOOL vertical,BOOL upper,CGFloat delta) {
    if(!delta)return frames;
    CGFloat (^lo)(NSRect)=^CGFloat(NSRect r){return vertical?NSMinY(r):NSMinX(r);};
    CGFloat (^hi)(NSRect)=^CGFloat(NSRect r){return vertical?NSMaxY(r):NSMaxX(r);};
    NSRect group=frames.firstObject.rectValue;
    for(NSValue *x in frames)group=NSUnionRect(group,x.rectValue);
    CGFloat at=upper?hi(grabbed):lo(grabbed),outside=upper?hi(group):lo(group),fixed=upper?lo(group):hi(group);
    BOOL whole=fabs(at-outside)<.8 && fabs(at-fixed)>1;
    NSArray *(^tryDelta)(CGFloat)=^NSArray *(CGFloat change){
        CGFloat (^map)(CGFloat)=^CGFloat(CGFloat value){
            if(whole)return fixed+(value-fixed)*(at+change-fixed)/(at-fixed);
            return fabs(value-at)<.8?at+change:value;
        };
        NSMutableArray *out=[NSMutableArray arrayWithCapacity:frames.count];
        for(NSUInteger i=0;i<frames.count;i++){
            NSRect r=frames[i].rectValue; CGFloat a=map(lo(r)),b=map(hi(r));
            CGFloat minimum=vertical?260:(panes[i].compactMinimum?:520);
            minimum=MIN(minimum,hi(r)-lo(r));
            if(a<lo(room)-.01 || b>hi(room)+.01 || (b-a)+.001<minimum)return nil;
            if(vertical){r.origin.y=a;r.size.height=b-a;}else{r.origin.x=a;r.size.width=b-a;}
            [out addObject:[NSValue valueWithRect:r]];
        }
        return out;
    };
    NSArray *full=tryDelta(delta); if(full)return full;
    CGFloat lower=0,higher=1; NSArray *best=frames;
    for(NSUInteger i=0;i<22;i++){
        CGFloat mid=(lower+higher)/2; NSArray *attempt=tryDelta(delta*mid);
        if(attempt){lower=mid;best=attempt;}else higher=mid;
    }
    return best;
}
static WBGroupResize wbGroupStartResize(DrawerPane *pane) {
    NSArray<DrawerPane *> *panes=wbGroupMembers(pane); if(panes.count<2)return nil;
    NSMutableArray<NSValue *> *saved=[NSMutableArray arrayWithCapacity:panes.count];
    CGFloat floorY=dockTop; NSView *desktop=pane.superview; NSRect grab=pane.frame;
    for(DrawerPane *p in panes){[saved addObject:[NSValue valueWithRect:p.frame]];floorY=MAX(floorY,p.safeBottom);}
    NSRect room=NSMakeRect(184,floorY,NSWidth(desktop.bounds)-wbListerRightReserve(desktop)-184,NSHeight(desktop.bounds)-52-floorY);
    return ^(NSUInteger edges,CGFloat dx,CGFloat dy){
        for(DrawerPane *p in panes)if(p.superview!=desktop || p.zoomed)return;
        NSArray<NSValue *> *result=saved;
        if(edges&(EdgeLeft|EdgeRight))result=wbGroupLayoutAxis(panes,result,room,grab,NO,(edges&EdgeRight)!=0,dx);
        if(edges&(EdgeTop|EdgeBottom))result=wbGroupLayoutAxis(panes,result,room,grab,YES,(edges&EdgeTop)!=0,dy);
        for(NSUInteger i=0;i<panes.count;i++)panes[i].frame=result[i].rectValue;
    };
}
