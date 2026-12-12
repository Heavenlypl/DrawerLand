
#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define R(x) do { if(!(x)){fprintf(stderr,"FAIL WindowTheme111 %d: %s\n",__LINE__,#x);return 1;} } while(0)

@interface WindowThemeFixture : WorkbenchApp
@property NSUserDefaults *fixture;
@end
@implementation WindowThemeFixture
-(NSUserDefaults *)displaySettingsDefaults { return self.fixture; }
-(void)saveListerSession {}
@end
static BOOL act(NSMenuItem *item){ return item && [NSApp sendAction:item.action to:item.target from:item]; }
static NSMenuItem *theme(WindowThemeFixture *app,NSString *id){
    for(NSMenuItem *item in app.themeMenu.itemArray)if([item.representedObject isEqual:id])return item;
    return nil;
}
static void spin(void){[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.12]];}
static WindowThemeFixture *app(NSUserDefaults *suite) {
    WindowThemeFixture *a=[WindowThemeFixture new];a.fixture=suite;
    a.trackListerSession=YES;
    a.drawers=[NSMutableArray new];
    a.fillDesktopEnabled=![suite objectForKey:@"FillDesktop"] || [suite boolForKey:@"FillDesktop"];
    a.ordinaryStyle=NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable;
    a.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,970,590) styleMask:a.ordinaryStyle
        backing:NSBackingStoreBuffered defer:NO];
    a.window.releasedWhenClosed=NO;
    a.window.delegate=a; a.window.title=@"Szuflandia smoke";
    DesktopSurface *desktop=[[DesktopSurface alloc] initWithFrame:a.window.contentView.bounds];
    a.desktop=desktop;a.window.contentView=desktop;
    wbThemeApplyChoice(suite);
    desktop.wallpaperOpacity=wbSavedWallpaperOpacity([a displayPreferences]);
    [a.window center]; a.savedDesktopFrame=a.window.frame;
    NSMenu *view=[[NSMenu alloc] initWithTitle:@"Widok"];
    [a addMainWindowItems111:view]; [a addThemeMenu111:view];
    [a restoreMainWindowAtLaunch111];
    return a;
}
static NSColor *pixel(DesktopSurface *surface) {
    NSImage *test=[[NSImage alloc] initWithSize:NSMakeSize(16,16)];
    DesktopSurface *small=[[DesktopSurface alloc] initWithFrame:NSMakeRect(0,0,16,16)];
    small.desktopWallpaper=surface.desktopWallpaper;
    small.wallpaperOpacity=surface.wallpaperOpacity;
    [test lockFocus];
    [NSColor.blackColor setFill]; NSRectFill(small.bounds);
    [small drawRect:small.bounds];
    NSBitmapImageRep *rep=[[NSBitmapImageRep alloc] initWithFocusedViewRect:small.bounds];
    [test unlockFocus];
    return [[rep colorAtX:8 y:8] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
}
int main(int argc,char **argv){
 @autoreleasepool {
    if(argc!=2)return 2;
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    DLStart(@"pl");
    NSString *name=[@"fixture.drawerland.window111." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *d=[[NSUserDefaults alloc] initWithSuiteName:name];
    WindowThemeFixture *a=app(d);
    R(a.window.screen && a.fillDesktopEnabled && a.window.underDock);
    R(a.window.styleMask==NSWindowStyleMaskBorderless && ![a mainWindowNativeFullscreen111]);
    R(a.fillDesktopMenu.state==NSControlStateValueOn && a.mainWindowButtonsMenu.state==NSControlStateValueOff);
    NSRect filled=a.window.frame;
    R(act(a.mainWindowButtonsMenu));
    R(NSEqualRects(a.window.frame,filled) && a.window.underDock);
    R(![a.window standardWindowButton:NSWindowCloseButton].hidden && ![a.window standardWindowButton:NSWindowMiniaturizeButton].hidden);
    R(act(a.mainWindowButtonsMenu) && a.window.styleMask==NSWindowStyleMaskBorderless);
    R(act(a.fillDesktopMenu) && !a.window.underDock && !a.fillDesktopEnabled);
    R([a.window standardWindowButton:NSWindowCloseButton].hidden && [a.window standardWindowButton:NSWindowMiniaturizeButton].hidden);
    NSRect ordinary=NSInsetRect(a.window.screen.visibleFrame,70,60);
    ordinary.size.width=MIN(ordinary.size.width,1010);
    ordinary.size.height=MIN(ordinary.size.height,578);
    [a.window setFrame:ordinary display:NO];
    R([a windowShouldClose:a.window]);
    R(NSEqualRects(ordinary,wbReadMainWindowFrame111(d)));
    WindowThemeFixture *b=app(d);
    R(!b.fillDesktopEnabled && !b.window.underDock && NSEqualRects(b.window.frame,ordinary));
    R(b.mainWindowButtonsMenu.state==NSControlStateValueOff);
    R(act(b.mainWindowButtonsMenu) && b.mainWindowButtonsMenu.state==NSControlStateValueOn && NSEqualRects(b.window.frame,ordinary));
    R(act(b.fillDesktopMenu) && b.fillDesktopEnabled && act(b.fillDesktopMenu) && NSEqualRects(b.window.frame,ordinary));
    R([b windowShouldClose:b.window]);
    R(![d boolForKey:@"FillDesktop"]);
    [d setObject:@[@100000,@-100000,@860,@510] forKey:wbMainWindowFrame111];
    WindowThemeFixture *lostDisplay=app(d);
    R(NSContainsRect(lostDisplay.window.screen.visibleFrame,lostDisplay.window.frame));
    R(NSWidth(lostDisplay.window.frame)==860 && NSHeight(lostDisplay.window.frame)==510);
    [d setObject:@[@1,@2,@"bad",@4] forKey:wbMainWindowFrame111];
    R(NSEqualRects(wbReadMainWindowFrame111(d),NSZeroRect));

    R(a.themeMenu.itemArray.count==5 && theme(a,@"system").state==NSControlStateValueOn);
    R(act(theme(a,@"amiga")) && [wbThemeCurrentChoice isEqual:@"amiga"] && [wbThemeChoice(d) isEqual:@"amiga"]);
    R(theme(a,@"amiga").state==NSControlStateValueOn && theme(a,@"system").state==NSControlStateValueOff);
    [d setObject:@{@"lister":@[@.08,@.23,@.38],@"ink":@[@1,@1,@1]} forKey:wbColorKey];
    R(act(theme(a,@"custom")) && [wbThemeCurrentColors isEqual:[d dictionaryForKey:wbColorKey]]);
    R([wbThemeChoice(d) isEqual:@"custom"]);
    R(act(theme(a,@"light")) && theme(a,@"light").state==NSControlStateValueOn);
    R(([[d dictionaryForKey:wbColorKey][@"lister"] isEqual:@[@.08,@.23,@.38]]));

    Desk *desk=[Desk new];
    desk.table=[[WorkTable alloc] initWithFrame:NSZeroRect];
    desk.pane=[DrawerPane new];[a.desktop addSubview:desk.pane];
    desk.iconGrid=[[WBIconGrid alloc] initWithFrame:NSZeroRect];
    desk.iconScroll=[NSScrollView new];desk.folderTree=[WBFolderTree new];
    [a.drawers addObject:desk];
    for(NSString *choice in @[@"system",@"amiga",@"light",@"dark",@"custom"]){
        R(act(theme(a,choice)));
        NSColor *paper=wbThemeResolvedListerPaper111(desk.pane);
        R([desk.iconGrid.backgroundColors.firstObject isEqual:paper] && [desk.iconScroll.backgroundColor isEqual:paper]);
        R([desk.folderTree.outline.backgroundColor isEqual:paper] && [desk.folderTree.scroll.backgroundColor isEqual:paper]);
        if(![choice isEqual:@"system"])
            R([desk.table.backgroundColor isEqual:wbThemeColor(WBThemePath)]);
    }
    [a.drawers removeAllObjects];
    R(act(theme(a,@"system")));
    [a showSettings:nil];
    NSButton *appearance=nil;
    for(NSView *v in a.settingsDocument.subviews)
        if([v isKindOfClass:NSButton.class] && ((NSButton *)v).action==@selector(showAppearanceSettings:))appearance=(NSButton *)v;
    R(appearance);[appearance performClick:nil];R(a.appearancePanel.sheetParent==a.settingsPanel);
    DesktopSurface *surface=(DesktopSurface *)a.desktop;
    R(fabs(surface.wallpaperOpacity-.38)<.0001 && !a.appearanceWallpaperOpacity.enabled);
    NSImage *red=[[NSImage alloc] initWithSize:NSMakeSize(16,16)];
    [red lockFocus];[NSColor.redColor setFill];NSRectFill(NSMakeRect(0,0,16,16));[red unlockFocus];
    surface.desktopWallpaper=red;
    a.appearanceWallpaperPath=@(argv[1]);
    a.appearanceWallpaperOpacity.integerValue=0;
    R([NSApp sendAction:a.appearanceWallpaperOpacity.action to:a.appearanceWallpaperOpacity.target from:a.appearanceWallpaperOpacity]);
    R(surface.wallpaperOpacity==0 && a.appearanceWallpaperOpacity.enabled && [a.appearanceOpacityValue.stringValue isEqual:@"0%"]);
    NSColor *zero=pixel(surface);
    a.appearanceWallpaperOpacity.integerValue=100;
    R([NSApp sendAction:a.appearanceWallpaperOpacity.action to:a.appearanceWallpaperOpacity.target from:a.appearanceWallpaperOpacity]);
    R(surface.wallpaperOpacity==1 && pixel(surface).redComponent>.90 && zero.redComponent<.04);
    a.appearanceWallpaperOpacity.integerValue=50;
    R([NSApp sendAction:a.appearanceWallpaperOpacity.action to:a.appearanceWallpaperOpacity.target from:a.appearanceWallpaperOpacity]);
    R(surface.wallpaperOpacity==.50 && pixel(surface).redComponent>.15 && pixel(surface).redComponent<.85);
    NSButton *save=nil, *cancel=nil;
    for(NSView *v in a.appearancePanel.contentView.subviews)
        if([v isKindOfClass:NSButton.class] && ((NSButton *)v).action==@selector(finishAppearance:))
            { if(v.tag==1)save=(NSButton *)v;else cancel=(NSButton *)v; }
    R(save && cancel);[save performClick:nil];spin();
    R([wbThemeChoice(d) isEqual:@"system"] && fabs(wbSavedWallpaperOpacity([a displayPreferences])-.50)<.0001);
    R([[a displayPreferences][@"wallpaper"] isEqual:@(argv[1])]);
    [appearance performClick:nil];
    R(a.appearanceWallpaperOpacity.integerValue==50);
    a.appearanceWallpaperOpacity.integerValue=88;[a previewWallpaperOpacity:nil];
    for(NSView *v in a.appearancePanel.contentView.subviews)
        if([v isKindOfClass:NSButton.class] && ((NSButton *)v).action==@selector(finishAppearance:) && v.tag==0)cancel=(NSButton *)v;
    [cancel performClick:nil];spin();
    R(fabs(surface.wallpaperOpacity-.50)<.0001 && fabs(wbSavedWallpaperOpacity([a displayPreferences])-.50)<.0001);
    [a.window endSheet:a.settingsPanel returnCode:NSModalResponseCancel];
    [d removePersistentDomainForName:name];
    puts("PASS WindowTheme111: real View actions, independent native buttons, fresh fill mode and framed restore, missing display clamp, instant saved palettes and grid/tree colors, live opacity pixels and save/cancel.");
 }
 return 0;
}

