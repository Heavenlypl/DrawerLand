#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(condition) do{ if(!(condition)){ fprintf(stderr,"FAIL role theme line %d: %s\n",__LINE__,#condition);return 1; } }while(0)

static NSColor *colorIn(NSColor *color,NSAppearance *appearance) {
    __block NSColor *c=nil;
    [appearance performAsCurrentDrawingAppearance:^{ c=[color colorUsingColorSpace:NSColorSpace.sRGBColorSpace]; }];
    return c;
}
static NSColor *layerColor(Desk *desk) {
    return [[NSColor colorWithCGColor:desk.titleGrip.layer.backgroundColor] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
}
static BOOL matches(NSColor *a,NSColor *b) {
    return fabs(a.redComponent-b.redComponent)+fabs(a.greenComponent-b.greenComponent)+fabs(a.blueComponent-b.blueComponent)<.008;
}
static double linear(double n){return n<=.04045?n/12.92:pow((n+.055)/1.055,2.4);}
static double luma(NSColor *c){c=[c colorUsingColorSpace:NSColorSpace.sRGBColorSpace]; return .2126*linear(c.redComponent)+.7152*linear(c.greenComponent)+.0722*linear(c.blueComponent);}
static double contrast(NSColor *a,NSColor *b){double x=luma(a),y=luma(b); return (MAX(x,y)+.05)/(MIN(x,y)+.05);}
static void spin(void){[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.13]];}
int main(void){ @autoreleasepool {
    [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    NSWindow *win=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,900,620) styleMask:NSWindowStyleMaskTitled
        backing:NSBackingStoreBuffered defer:NO];
    DesktopSurface *surface=[[DesktopSurface alloc] initWithFrame:win.contentView.bounds]; win.contentView=surface;
    Desk *desk=[Desk new]; desk.window=(id)win;
    [desk buildIn:surface frame:NSMakeRect(0,0,640,420)];
    __block NSUInteger callbacks=0; __block BOOL lastRole=NO;
    desk.roleDidToggle=^(BOOL target){ callbacks++; lastRole=target; };
    for(NSAppearanceName name in @[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]){
        NSAppearance *appearance=[NSAppearance appearanceNamed:name]; NSApp.appearance=appearance; spin();
        NSColor *inactiveSource=colorIn(wbThemeColor(WBThemeInactiveTitle),appearance);
        NSColor *activeSource=colorIn(wbThemeColor(WBThemeTitle),appearance);
        NSColor *inactiveTarget=colorIn(wbThemeColor(WBThemeTargetTitleInactive),appearance);
        NSColor *activeTarget=colorIn(wbThemeColor(WBThemeTargetTitle),appearance);
        [desk setActiveAppearance:NO]; CHECK(!desk.targetRole);
        CHECK([desk.roleButton.title isEqual:DL(@"ui.source")] && matches(layerColor(desk),inactiveSource));
        NSUInteger prior=callbacks;
        [desk.roleButton performClick:nil]; CHECK(desk.targetRole && callbacks==prior+1 && lastRole);
        CHECK([desk.roleButton.title isEqual:DL(@"ui.target")] && matches(layerColor(desk),inactiveTarget));
        [desk setActiveAppearance:YES]; CHECK(matches(layerColor(desk),activeTarget));
        [desk.roleButton performClick:nil]; CHECK(!desk.targetRole && callbacks==prior+2 && !lastRole);
        CHECK([desk.roleButton.title isEqual:DL(@"ui.source")] && matches(layerColor(desk),activeSource));
        desk.targetRole=YES; CHECK(callbacks==prior+2);
        CHECK([desk.roleButton.title isEqual:DL(@"ui.target")] && matches(layerColor(desk),activeTarget));
        NSApp.appearance=[NSAppearance appearanceNamed:[name isEqual:NSAppearanceNameAqua]?NSAppearanceNameDarkAqua:NSAppearanceNameAqua]; spin();
        CHECK(matches(layerColor(desk),colorIn(wbThemeColor(WBThemeTargetTitle),NSApp.appearance)));
        NSApp.appearance=appearance; spin();
        CHECK(matches(layerColor(desk),activeTarget));
        CHECK(!matches(activeSource,activeTarget) && !matches(inactiveSource,inactiveTarget));
        CHECK(!matches(activeSource,inactiveSource) && !matches(activeTarget,inactiveTarget));
        CHECK(activeSource.blueComponent>activeSource.greenComponent && activeTarget.greenComponent>activeTarget.redComponent);
        for(NSColor *bg in @[activeSource,inactiveSource,activeTarget,inactiveTarget])
            CHECK(contrast(NSColor.whiteColor,bg)>=4.5);
        for(NSColor *bg in @[activeTarget,inactiveTarget])CHECK(contrast(colorIn(wbThemeColor(WBThemeSourceRole),appearance),bg)>=4.5);
        desk.targetRole=NO;
    }
    puts("PASS: role button and direct restore update title immediately; navy/teal and active/inactive are distinct; launch and live Aqua/Dark Aqua; title and role text contrast.");
    return 0;
} }

