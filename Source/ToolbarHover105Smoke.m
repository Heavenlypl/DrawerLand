#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define REQUIRE(...) do { if(!(__VA_ARGS__)){ fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#__VA_ARGS__);return 1;} } while(0)
static NSEvent *event(NSView *view,NSPoint p,NSEventType type){
    return [NSEvent enterExitEventWithType:type location:[view convertPoint:p toView:nil] modifierFlags:0
        timestamp:0 windowNumber:view.window.windowNumber context:nil eventNumber:0 trackingNumber:1 userData:NULL];
}
static NSArray *descendants(NSView *host){
    NSMutableArray *result=[NSMutableArray arrayWithArray:host.subviews];
    for(NSView *child in host.subviews)[result addObjectsFromArray:descendants(child)];
    return result;
}
int main(void){
 @autoreleasepool {
    DLStart(@"pl");
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    wbMountedShares=@{}; folderCache=[NSCache new]; wbRecentPaths=[NSMutableOrderedSet orderedSet];
    wbListQueue=[NSOperationQueue new]; sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    NSDictionary *saved=[ud volatileDomainForName:NSArgumentDomain] ?: @{};
    NSMutableDictionary *prefs=[saved mutableCopy];
    prefs[wbListerActionHintsKey]=@YES; prefs[wbListerDriveHintsKey]=@YES;
    [ud setVolatileDomain:prefs forName:NSArgumentDomain];
    WBWindow *win=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,850,590) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    NSView *desktop=[[NSView alloc] initWithFrame:win.contentView.bounds]; win.contentView=desktop;
    Desk *desk=[Desk new];desk.window=win;desk.smoke=YES;
    [desk buildIn:desktop frame:NSMakeRect(110,95,580,420)];
    [desk updateDriveStrip:@[]];
    NSView *pane=desk.pane;
    WBToolbarHoverButton *trash=nil,*drive=desk.driveStrip.documentView.subviews.firstObject;
    for(NSView *view in descendants(pane))
        if([view isKindOfClass:WBActionButton.class] && ((WBActionButton *)view).secondaryAction==@selector(deletePermanently:))
            trash=(WBToolbarHoverButton *)view;
    REQUIRE(trash && drive && !win.isVisible);
    NSRect oldFrame=trash.frame;
    REQUIRE([trash.hoverTitle isEqualToString:@"LMB – przenieś do Kosza\nRMB – usuń trwale"]);
    REQUIRE([DLEnglish()[@"ui.left_click_move_to_trash_right_click_delete_permanently"]
        isEqualToString:@"LMB – move to Trash\nRMB – delete permanently"]);
    NSEvent *enter=event(trash,NSMakePoint(NSMidX(trash.bounds),NSMidY(trash.bounds)),NSEventTypeMouseEntered);
    [trash mouseEntered:enter];
    NSTextField *hint=trash.hoverLabel;
    REQUIRE(hint.superview==pane && hint.maximumNumberOfLines==2 && !hint.cell.usesSingleLineMode);
    REQUIRE(NSContainsRect(pane.bounds,hint.frame) && hint.font.pointSize==14 && ![hint hitTest:NSMakePoint(3,3)]);
    CGFloat luminance=[(NSColor *)[NSColor colorWithCGColor:hint.layer.backgroundColor] colorUsingColorSpace:NSColorSpace.sRGBColorSpace].redComponent;
    REQUIRE(luminance<.10 && [hint.textColor isEqual:NSColor.whiteColor]);
    NSPoint pos=[pane convertPoint:enter.locationInWindow fromView:nil];
    REQUIRE(pos.y-NSMaxY(hint.frame)>=20.99);
    REQUIRE(NSEqualRects(oldFrame,trash.frame));
    REQUIRE([trash.accessibilityLabel isEqualToString:trash.hoverTitle] && !trash.toolTip);
    [trash mouseExited:nil]; REQUIRE(!trash.hoverLabel && !hint.superview);

    // Check both lister edges using native events with boundary locations.
    NSRect b=pane.bounds;
    [trash mouseEntered:event(pane,NSMakePoint(NSMaxX(b)-2,NSMaxY(b)-28),NSEventTypeMouseEntered)];
    REQUIRE(trash.hoverLabel.superview==pane && NSMaxX(trash.hoverLabel.frame)<=NSMaxX(b)-5.9);
    [trash mouseEntered:event(pane,NSMakePoint(NSMinX(b)+2,NSMaxY(b)-28),NSEventTypeMouseEntered)];
    REQUIRE(trash.hoverLabel.superview==pane && NSMinX(trash.hoverLabel.frame)>=NSMinX(b)+5.9);
    [trash mouseEntered:event(pane,NSMakePoint(NSMidX(b),NSMinY(b)+3),NSEventTypeMouseEntered)];
    REQUIRE(trash.hoverLabel.superview==desktop && NSContainsRect(desktop.bounds,trash.hoverLabel.frame));
    [trash mouseExited:nil]; REQUIRE(!trash.hoverLabel);
    
    prefs[wbListerActionHintsKey]=@NO;
    [ud setVolatileDomain:prefs forName:NSArgumentDomain];
    [trash mouseEntered:enter]; [drive mouseEntered:event(drive,NSMakePoint(5,5),NSEventTypeMouseEntered)];
    REQUIRE(!trash.hoverLabel && drive.hoverLabel && drive.hoverLabel.maximumNumberOfLines==1);
    prefs[wbListerActionHintsKey]=@YES; prefs[wbListerDriveHintsKey]=@NO;
    [ud setVolatileDomain:prefs forName:NSArgumentDomain];
    [trash mouseEntered:enter]; [drive mouseEntered:event(drive,NSMakePoint(5,5),NSEventTypeMouseEntered)];
    REQUIRE(trash.hoverLabel && !drive.hoverLabel);
    [ud setVolatileDomain:saved forName:NSArgumentDomain];
    [trash mouseExited:nil]; REQUIRE(!win.isVisible);
    puts("PASS: real Polish delete and drive controls, native hover entry/exit, two-line delete hint, accessible button, unchanged hitbox, darker background, cursor gap, edge clamp, bounded overflow, independent action/drive preferences.");
 }
 return 0;
}
