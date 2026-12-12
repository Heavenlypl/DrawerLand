#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define REQUIRE(c) do { if(!(c)){ fprintf(stderr,"FAIL Appearance111 %d: %s\n",__LINE__,#c);return 1;} } while(0)

static double readLuma(NSColor *c) {
    __block double v=0;
    [NSApp.effectiveAppearance performAsCurrentDrawingAppearance:^{v=wbThemeLuma(c);}];
    return v;
}

int main(int argc,char **argv){
    @autoreleasepool {
        [NSApplication sharedApplication];[NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        DLStart(@"pl");
        WorkbenchApp *app=[WorkbenchApp new];app.drawers=[NSMutableArray array];
        app.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,1050,730)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        DesktopSurface *desktop=[[DesktopSurface alloc] initWithFrame:app.window.contentView.bounds];
        app.window.contentView=app.desktop=desktop;
        wbThemeApplyChoice(NSUserDefaults.standardUserDefaults);
        wbThemePaint(desktop,wbThemeColor(WBThemeDesktop),NO);
        app.sidebarScroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(2,9,179,650)];
        [desktop addSubview:app.sidebarScroll];
        NSRect sidebarFrame=app.sidebarScroll.frame;
        WBStatusView *sys=[[WBStatusView alloc] initWithFrame:NSZeroRect];
        app.volumeStatus=sys;[desktop addSubview:sys];
        app.dockScroll=[[NSScrollView alloc] initWithFrame:NSZeroRect];
        app.dock=[[SidebarSurface alloc] initWithFrame:NSMakeRect(0,0,154,250)];
        app.dockScroll.documentView=app.dock;[desktop addSubview:app.dockScroll];
        [app configureDisplay];
        REQUIRE(!app.volumeStatus.hidden && !app.dockScroll.hidden);
        CGFloat right=NSMinX(sys.frame)+[sys leftEdgeOfStatusContent];
        REQUIRE(right>NSWidth(desktop.bounds)/2-25 && NSMaxX(sys.frame)<NSWidth(desktop.bounds)-dockRailWidth);
        [app showSettings:nil]; REQUIRE(app.settingsPanel!=nil);
        NSButton *appearance=nil;
        for(NSView *view in app.settingsDocument.subviews)
            if([view isKindOfClass:NSButton.class] && ((NSButton *)view).action==@selector(showAppearanceSettings:))appearance=(NSButton *)view;
        REQUIRE(appearance);[appearance performClick:nil];
        REQUIRE(app.appearancePanel!=nil);
        REQUIRE(app.appearancePanel.sheetParent==app.settingsPanel);
        NSButton *editCustom=nil;
        for(NSView *v in app.appearancePanel.contentView.subviews)
            if([v isKindOfClass:NSButton.class] && ((NSButton *)v).action==@selector(editAppearanceCustom:))editCustom=(NSButton *)v;
        REQUIRE(editCustom);
        [editCustom performClick:nil];
        REQUIRE([wbThemeCurrentChoice isEqualToString:@"custom"]);
        app.appearanceWells[0].color=NSColor.blackColor;
        app.appearanceWells[2].color=NSColor.whiteColor;
        app.appearanceWells[3].color=NSColor.whiteColor;
        [app previewAppearance:nil];
        REQUIRE(app.appearanceWells[0].enabled);
        REQUIRE(readLuma(wbThemeColor(WBThemeDesktop))<.01);
        REQUIRE(readLuma(wbThemeColor(WBThemeInk))<.01);
        app.appearanceWells[0].color=NSColor.whiteColor;
        [app previewAppearance:nil];
        REQUIRE(readLuma(wbThemeColor(WBThemeDesktop))>.99);
        NSColor *drawn=[NSColor colorWithCGColor:desktop.layer.backgroundColor];
        REQUIRE(wbThemeLuma(drawn)>.99);
        REQUIRE(!app.dockScroll.hidden && app.dockHoverTimer==nil);
        REQUIRE(NSMinX(sys.frame)+[sys leftEdgeOfStatusContent]==right);
        REQUIRE(NSEqualRects(sidebarFrame,app.sidebarScroll.frame));
        app.dockIsHovered=YES; [app syncDock:nil];
        REQUIRE(!app.dockScroll.hidden);
        REQUIRE(!sys.hidden);
        NSRect desk=NSMakeRect(0,0,1050,730),bar=NSMakeRect(884,123,158,550);
        REQUIRE(wbDockRevealsAtPoint(NSMakePoint(1045,330),desk,bar,NO));
        REQUIRE(!wbDockRevealsAtPoint(NSMakePoint(920,330),desk,bar,NO));
        REQUIRE(wbDockRevealsAtPoint(NSMakePoint(920,330),desk,bar,YES));
        REQUIRE(!wbDockRevealsAtPoint(NSMakePoint(720,330),desk,bar,YES));
        if(argc>1){
            NSImage *wall=wbLoadDesktopWallpaper([NSString stringWithUTF8String:argv[1]]);
            REQUIRE(wall && wall.size.width>0);
            desktop.desktopWallpaper=wall;
            [app clearAppearanceWallpaper:nil];REQUIRE(desktop.desktopWallpaper==nil);
        }
        NSButton *cancel=[NSButton new];cancel.tag=0;
        [app finishAppearance:cancel];[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.2]];
        REQUIRE(!sys.hidden && !app.dockScroll.hidden && !app.dockHoverTimer);
        puts("PASS Appearance111: actual Settings sheet, palettes and same-appearance live redraw, rail hit geometry and visibility, wallpaper decode, and Cancel restores display.");
    }
    return 0;
}
