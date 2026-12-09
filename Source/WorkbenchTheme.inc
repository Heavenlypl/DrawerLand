#pragma once
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

// Native controls keep AppKit's appearance. These roles cover only colors
// drawn by DrawerLand itself, including CALayers whose CGColor cannot adapt.
typedef NS_ENUM(NSUInteger, WBThemeRole) {
    WBThemeDesktop,
    WBThemeChrome,
    WBThemePath,
    WBThemeRail,
    WBThemeRailSlot,
    WBThemeRailHover,
    WBThemeBorder,
    WBThemeRailBorder,
    WBThemeTitle,
    WBThemeInactiveTitle,
    WBThemeInk,
    WBThemeMetadata,
    WBThemeSidebarHeading,
    WBThemeSettingsSecondary,
    WBThemeSettingsError,
    WBThemeFolderGlyph,
    WBThemeAccent,
    WBThemeActiveChoice,
    WBThemeInactiveChoice,
    WBThemeToolbarHint,
    WBThemeMissingTargetHint,
    WBThemeWarning,
    WBThemeWarningInk,
    WBThemeNoticeInk,
    WBThemeSourceRole,
    WBThemeSidebarApps,
    WBThemeSidebarNetwork,
    WBThemeSidebarDrawers,
    WBThemeSidebarClose,
    WBThemeSidebarTrello,
    WBThemeSidebarMessenger,
    WBThemeSidebarAllegro,
    WBThemeSidebarInvoice,
    WBThemeSearchFirst,
    WBThemeSearchOther,
    WBThemeSearchBlueMarker,
    WBThemeSearchAmberMarker,
    WBThemeSelection,
    WBThemeSelectionInactive,
    WBThemeChartInk,
    WBThemeChartFrame,
    WBThemeChartTrack,
    WBThemeChartFill,
    WBThemeChartDiskFill,
    WBThemeChartThermal,
    WBThemeChartDivider,
    WBThemeCount
};

static NSColor *wbThemeColor(WBThemeRole role) {
    static const unsigned char colors[WBThemeCount][6]={
        [WBThemeDesktop]={194,199,207,24,28,37},
        [WBThemeChrome]={230,232,236,36,43,54},
        [WBThemePath]={250,250,252,25,32,43},
        [WBThemeRail]={218,224,233,29,36,47},
        [WBThemeRailSlot]={226,233,243,40,49,61},
        [WBThemeRailHover]={199,212,232,55,67,84},
        [WBThemeBorder]={137,147,161,75,90,111},
        [WBThemeRailBorder]={185,196,211,74,89,109},
        [WBThemeTitle]={17,38,100,24,53,102},
        [WBThemeInactiveTitle]={94,103,116,65,75,91},
        [WBThemeInk]={33,43,59,236,242,251},
        [WBThemeMetadata]={78,87,104,197,210,229},
        [WBThemeSidebarHeading]={68,79,98,199,212,232},
        [WBThemeSettingsSecondary]={61,74,96,197,210,229},
        [WBThemeSettingsError]={150,33,23,255,164,159},
        [WBThemeFolderGlyph]={47,103,170,181,218,255},
        [WBThemeAccent]={37,76,151,154,202,255},
        [WBThemeActiveChoice]={17,70,153,167,210,255},
        [WBThemeInactiveChoice]={43,51,65,229,238,251},
        [WBThemeToolbarHint]={40,49,68,31,37,48},
        [WBThemeMissingTargetHint]={29,43,66,32,42,61},
        [WBThemeWarning]={255,244,218,64,47,25},
        [WBThemeWarningInk]={60,40,13,255,225,172},
        [WBThemeNoticeInk]={118,48,25,255,199,173},
        [WBThemeSourceRole]={255,224,132,255,224,132},
        [WBThemeSidebarApps]={161,82,17,255,191,126},
        [WBThemeSidebarNetwork]={27,104,75,143,224,187},
        [WBThemeSidebarDrawers]={17,64,90,171,221,255},
        [WBThemeSidebarClose]={128,49,44,255,174,166},
        [WBThemeSidebarTrello]={94,57,139,220,192,255},
        [WBThemeSidebarMessenger]={24,92,151,168,216,255},
        [WBThemeSidebarAllegro]={177,77,13,255,185,129},
        [WBThemeSidebarInvoice]={24,111,85,149,229,193},
        [WBThemeSearchFirst]={203,225,249,42,71,104},
        [WBThemeSearchOther]={255,235,167,74,55,28},
        [WBThemeSearchBlueMarker]={53,106,177,154,202,255},
        [WBThemeSearchAmberMarker]={145,96,12,255,201,97},
        [WBThemeSelection]={197,223,252,34,72,109},
        [WBThemeSelectionInactive]={219,229,241,50,62,81},
        [WBThemeChartInk]={26,38,66,224,234,248},
        [WBThemeChartFrame]={125,135,150,106,123,146},
        [WBThemeChartTrack]={219,224,232,46,57,73},
        [WBThemeChartFill]={69,110,171,114,169,239},
        [WBThemeChartDiskFill]={69,110,171,69,110,171},
        [WBThemeChartThermal]={209,143,33,235,172,80},
        [WBThemeChartDivider]={112,122,140,106,123,146},
    };
    static NSArray<NSColor *> *cache; static dispatch_once_t once;
    dispatch_once(&once,^{
        NSMutableArray<NSColor *> *result=[NSMutableArray arrayWithCapacity:WBThemeCount];
        for(NSUInteger i=0;i<WBThemeCount;i++){
            [result addObject:[NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance){
                BOOL dark=[[appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]] isEqualToString:NSAppearanceNameDarkAqua];
                const unsigned char *c=colors[i]+(dark?3:0);
                return [NSColor colorWithSRGBRed:c[0]/255.0 green:c[1]/255.0 blue:c[2]/255.0 alpha:1];
            }]];
        }
        cache=[result copy];
    });
    return cache[role];
}

static NSString *const wbThemeDefaultKey=@"AppTheme";
static NSString *wbThemeChoice(NSUserDefaults *defaults) {
    NSString *value=[defaults stringForKey:wbThemeDefaultKey];
    return ([value isEqualToString:@"light"] || [value isEqualToString:@"dark"])?value:@"system";
}
static void wbThemeApplyChoice(NSUserDefaults *defaults) {
    NSString *value=wbThemeChoice(defaults);
    NSAppearanceName selected=[value isEqualToString:@"dark"]?NSAppearanceNameDarkAqua:
        [value isEqualToString:@"light"]?NSAppearanceNameAqua:nil;
    NSApp.appearance=selected?[NSAppearance appearanceNamed:selected]:nil;
}

static char wbThemeBackgroundKey, wbThemeBorderKey, wbThemeQueuedKey;
static void wbThemeUpdateLayer(NSView *view) {
    NSColor *background=objc_getAssociatedObject(view,&wbThemeBackgroundKey);
    NSColor *border=objc_getAssociatedObject(view,&wbThemeBorderKey);
    if(!background && !border)return;
    NSAppearance *appearance=view.window?view.effectiveAppearance:(NSApp.effectiveAppearance ?: view.effectiveAppearance);
    [appearance performAsCurrentDrawingAppearance:^{
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        if(background)view.layer.backgroundColor=background.CGColor;
        if(border)view.layer.borderColor=border.CGColor;
        [CATransaction commit];
    }];
}
static void wbThemePaint(NSView *view,NSColor *background,BOOL border) {
    view.wantsLayer=YES;
    objc_setAssociatedObject(view,&wbThemeBackgroundKey,background,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if(border){
        objc_setAssociatedObject(view,&wbThemeBorderKey,wbThemeColor(WBThemeBorder),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.layer.borderWidth=1;
    }
    wbThemeUpdateLayer(view);
}
static void wbThemePaintBorder(NSView *view,WBThemeRole role,CGFloat width) {
    view.wantsLayer=YES; view.layer.borderWidth=width;
    objc_setAssociatedObject(view,&wbThemeBorderKey,wbThemeColor(role),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    wbThemeUpdateLayer(view);
}
static void wbThemeRefreshBranch(NSView *view) {
    wbThemeUpdateLayer(view);
    [view setNeedsDisplay:YES];
    for(NSView *child in view.subviews)wbThemeRefreshBranch(child);
}

@interface WBThemeSurface : NSView
@end
@implementation WBThemeSurface
-(void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    if(objc_getAssociatedObject(self,&wbThemeQueuedKey))return;
    objc_setAssociatedObject(self,&wbThemeQueuedKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // AppKit propagates the new effective appearance from parent to child.
    // Wait until it is visible to the entire tree before resolving CGColors.
    __weak WBThemeSurface *weakSelf=self;
    dispatch_async(dispatch_get_main_queue(),^{
        WBThemeSurface *surface=weakSelf;
        if(!surface)return;
        objc_setAssociatedObject(surface,&wbThemeQueuedKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        wbThemeRefreshBranch(surface);
    });
}
@end

