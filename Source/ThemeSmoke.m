#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(condition) do { if(!(condition)){ fprintf(stderr,"FAIL theme line %d: %s\n",__LINE__,#condition); return 1; } } while(0)

static double channel(double n){return n<=.04045?n/12.92:pow((n+.055)/1.055,2.4);}
static double luma(NSColor *c) {
    NSColor *rgb=[c colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    return .2126*channel(rgb.redComponent)+.7152*channel(rgb.greenComponent)+.0722*channel(rgb.blueComponent);
}
static double ratio(NSColor *a,NSColor *b) {
    double x=luma(a), y=luma(b);
    return (MAX(x,y)+.05)/(MIN(x,y)+.05);
}
static NSColor *colorIn(NSColor *color,NSAppearance *appearance) {
    __block NSColor *c=nil;
    [appearance performAsCurrentDrawingAppearance:^{ c=[color colorUsingColorSpace:NSColorSpace.sRGBColorSpace]; }];
    return c;
}
static BOOL sameColor(CGColorRef layer,NSColor *target,NSAppearance *appearance) {
    NSColor *a=[[NSColor colorWithCGColor:layer] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    NSColor *b=colorIn(target,appearance);
    return fabs(a.redComponent-b.redComponent)<.002 && fabs(a.greenComponent-b.greenComponent)<.002 && fabs(a.blueComponent-b.blueComponent)<.002;
}
static void spin(void){[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.13]];}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        NSAppearance *light=[NSAppearance appearanceNamed:NSAppearanceNameAqua];
        NSAppearance *dark=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
        [defaults setVolatileDomain:@{wbThemeDefaultKey:@"dark"} forName:NSArgumentDomain];
        wbThemeApplyChoice(defaults); CHECK([NSApp.appearance.name isEqualToString:dark.name]);
        WorkbenchApp *desktop=[WorkbenchApp new];
        desktop.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,960,640)
              styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        desktop.desktop=[[DesktopSurface alloc] initWithFrame:desktop.window.contentView.bounds];
        desktop.window.contentView=desktop.desktop;
        wbThemePaint(desktop.desktop,wbThemeColor(WBThemeDesktop),NO);
        NSView *lister=[[NSView alloc] initWithFrame:NSMakeRect(0,0,600,400)];
        [desktop.desktop addSubview:lister]; wbThemePaint(lister,wbThemeColor(WBThemeChrome),YES);
        [desktop buildFloatingDock];
        spin();
        CHECK(sameColor(desktop.desktop.layer.backgroundColor,wbThemeColor(WBThemeDesktop),dark));
        CHECK(sameColor(lister.layer.backgroundColor,wbThemeColor(WBThemeChrome),dark));
        CHECK(sameColor(lister.layer.borderColor,wbThemeColor(WBThemeBorder),dark));
        CHECK(sameColor(desktop.floatingDock.contentView.layer.backgroundColor,wbThemeColor(WBThemeRail),dark));
        NSMenu *view=[[NSMenu alloc] initWithTitle:@"View"];
        [desktop addThemeMenu111:view];
        CHECK([desktop.themeMenu.itemArray[2].representedObject isEqual:@"dark"]);
        CHECK(desktop.themeMenu.itemArray[2].state==NSControlStateValueOn);
        CHECK(([[desktop.themeMenu.itemArray valueForKey:@"representedObject"] isEqual:@[@"system",@"light",@"dark",@"amiga",@"custom"]]));
        [defaults setVolatileDomain:@{wbThemeDefaultKey:@"light"} forName:NSArgumentDomain];
        wbThemeApplyChoice(defaults); spin();
        CHECK([NSApp.appearance.name isEqual:light.name]);
        CHECK(sameColor(desktop.desktop.layer.backgroundColor,wbThemeColor(WBThemeDesktop),light));
        CHECK(sameColor(lister.layer.backgroundColor,wbThemeColor(WBThemeChrome),light));
        CHECK(sameColor(lister.layer.borderColor,wbThemeColor(WBThemeBorder),light));
        CHECK(sameColor(desktop.floatingDock.contentView.layer.backgroundColor,wbThemeColor(WBThemeRail),light));
        [defaults setVolatileDomain:@{wbThemeDefaultKey:@"system"} forName:NSArgumentDomain];
        wbThemeApplyChoice(defaults); spin();
        CHECK(NSApp.appearance==nil);
        CHECK([desktop.window.effectiveAppearance.name isEqual:NSApp.effectiveAppearance.name]);
        [defaults setVolatileDomain:@{wbThemeDefaultKey:@"invalid"} forName:NSArgumentDomain];
        CHECK([wbThemeChoice(defaults) isEqualToString:@"system"]);
        [defaults setVolatileDomain:@{} forName:NSArgumentDomain];
        CHECK([wbThemeChoice(defaults) isEqualToString:@"system"]);
        CHECK(wbJollyRoger().isTemplate);
        for(NSAppearance *appearance in @[light,dark]){
            NSArray<NSArray<NSNumber *> *> *pairings=@[
                @[@(WBThemeChartInk),@(WBThemeDesktop)], @[@(WBThemeSidebarHeading),@(WBThemeDesktop)],
                @[@(WBThemeInk),@(WBThemeChrome)], @[@(WBThemeInk),@(WBThemePath)],
                @[@(WBThemeMetadata),@(WBThemePath)], @[@(WBThemeInk),@(WBThemeSelection)],
                @[@(WBThemeInk),@(WBThemeSelectionInactive)], @[@(WBThemeMetadata),@(WBThemeSelection)],
                @[@(WBThemeMetadata),@(WBThemeSelectionInactive)], @[@(WBThemeInk),@(WBThemeSearchFirst)],
                @[@(WBThemeInk),@(WBThemeSearchOther)], @[@(WBThemeMetadata),@(WBThemeSearchFirst)],
                @[@(WBThemeMetadata),@(WBThemeSearchOther)], @[@(WBThemeWarningInk),@(WBThemeWarning)]
            ];
            for(NSArray<NSNumber *> *pair in pairings){
                double value=ratio(colorIn(wbThemeColor(pair[0].unsignedIntegerValue),appearance),
                                  colorIn(wbThemeColor(pair[1].unsignedIntegerValue),appearance));
                if(value<4.5)fprintf(stderr,"contrast %s %lu/%lu=%.2f\n",appearance.name.UTF8String,pair[0].unsignedIntegerValue,pair[1].unsignedIntegerValue,value);
                CHECK(value>=4.5);
            }
            for(NSNumber *role in @[@(WBThemeTitle),@(WBThemeInactiveTitle),@(WBThemeToolbarHint),@(WBThemeMissingTargetHint)]){
                CHECK(ratio(NSColor.whiteColor,colorIn(wbThemeColor(role.unsignedIntegerValue),appearance))>=4.5);
            }
            CHECK(ratio(colorIn(wbThemeColor(WBThemeFolderGlyph),appearance),colorIn(wbThemeColor(WBThemeSelection),appearance))>=3);
        }
        CHECK([DLEnglish()[@"ui.theme_dark"] isEqual:@"Dark"] && [DLPolish()[@"ui.theme_dark"] isEqual:@"Ciemny"]);
        puts("PASS: native System/Light/Dark; Settings and safe fallback; live desktop/lister/separate rail layers; search/selection/SR indicators and contrast in both themes.");
    }
    return 0;
}

