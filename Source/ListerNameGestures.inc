@interface WBListGestureOverlay : NSView
@property BOOL fileDrop;
@end
@implementation WBListGestureOverlay
-(NSView *)hitTest:(NSPoint)point {return nil;}
-(void)drawRect:(NSRect)dirty {
    NSColor *color=self.fileDrop?NSColor.controlAccentColor:NSColor.selectedContentBackgroundColor;
    [[color colorWithAlphaComponent:self.fileDrop?.27:.16] setFill];
    NSRectFillUsingOperation(dirty,NSCompositingOperationSourceOver);
    [color setFill]; NSFrameRect(NSInsetRect(self.bounds,.5,.5));
}
@end

static WBListGestureOverlay *wbListOverlay(NSView *host, WBListGestureOverlay *overlay, NSRect bounds, BOOL drop) {
    bounds=NSIntersectionRect(bounds,host.visibleRect);
    if(NSWidth(bounds)<1 || NSHeight(bounds)<1){[overlay removeFromSuperview]; return nil;}
    if(!overlay){
        overlay=[[WBListGestureOverlay alloc] initWithFrame:bounds]; overlay.fileDrop=drop;
        [overlay setAccessibilityElement:NO];
        [host addSubview:overlay positioned:NSWindowAbove relativeTo:nil];
    } else overlay.frame=bounds;
    [overlay setNeedsDisplay:YES];
    return overlay;
}
