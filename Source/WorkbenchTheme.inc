#pragma once
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import "LocaleEngine.h"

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
    WBThemeTargetTitle,
    WBThemeTargetTitleInactive,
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

static NSColor *wbThemeBaseColor(WBThemeRole role,BOOL dark) {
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
        [WBThemeInactiveTitle]={78,89,116,60,74,98},
        [WBThemeTargetTitle]={33,91,88,36,81,78},
        [WBThemeTargetTitleInactive]={79,102,100,66,86,85},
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
    const unsigned char *c=colors[role]+(dark?3:0);
    return [NSColor colorWithSRGBRed:c[0]/255.0 green:c[1]/255.0 blue:c[2]/255.0 alpha:1];
}

static NSString *const wbThemeDefaultKey=@"AppTheme";
static NSString *const wbColorKey=@"DrawerLandColors111";
static NSString *wbThemeCurrentChoice;
static NSDictionary *wbThemeCurrentColors;

static NSColor *wbThemeResolvedListerPaper111(NSView *view);

static NSColor *wbThemeHex(uint32_t rgb) {
    return [NSColor colorWithSRGBRed:((rgb>>16)&255)/255.0
        green:((rgb>>8)&255)/255.0 blue:(rgb&255)/255.0 alpha:1];
}
static NSArray *wbThemeRGBComponents(NSColor *color) {
    NSColor *c=[color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    if(!c)return nil;
    return @[@(c.redComponent),@(c.greenComponent),@(c.blueComponent)];
}
static NSColor *wbThemeColorFromRGB(id value) {
    if(![value isKindOfClass:NSArray.class]||[value count]!=3)return nil;
    for(id n in value)if(![n isKindOfClass:NSNumber.class]||!isfinite([n doubleValue])||
        [n doubleValue]<0||[n doubleValue]>1)return nil;
    return [NSColor colorWithSRGBRed:[value[0] doubleValue]
        green:[value[1] doubleValue] blue:[value[2] doubleValue] alpha:1];
}
static double wbThemeChannel(double n){
    return n<=.04045?n/12.92:pow((n+.055)/1.055,2.4);
}
static double wbThemeLuma(NSColor *color) {
    NSColor *c=[color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    if(!c)return 0;
    return .2126*wbThemeChannel(c.redComponent)+.7152*wbThemeChannel(c.greenComponent)+.0722*wbThemeChannel(c.blueComponent);
}
static NSColor *wbThemeReadable(NSColor *desired,NSColor *background) {
    if(!background)return desired;
    double L=wbThemeLuma(background), T=wbThemeLuma(desired);
    if((MAX(L,T)+.05)/(MIN(L,T)+.05)>=4.5)return desired;
    return L>.179?NSColor.blackColor:NSColor.whiteColor;
}

static NSColor *wbThemePresetColor(WBThemeRole role,NSString *choice) {
    if([choice isEqualToString:@"light"]){
        switch(role){
            case WBThemeDesktop:return wbThemeHex(0xe4e8ec);
            case WBThemeRail:return wbThemeHex(0xdde5ee);
            case WBThemeChrome:return wbThemeHex(0xf1f3f6);
            case WBThemePath:return wbThemeHex(0xfcfdff);
            default:return nil;
        }
    }
    if([choice isEqualToString:@"dark"]){
        switch(role){
            case WBThemeDesktop:return wbThemeHex(0x282a2d);
            case WBThemeRail:return wbThemeHex(0x313439);
            case WBThemeRailSlot:return wbThemeHex(0x3a3d42);
            case WBThemeRailHover:return wbThemeHex(0x50535a);
            case WBThemeChrome:return wbThemeHex(0x33363a);
            case WBThemePath:return wbThemeHex(0x242629);
            case WBThemeTitle:return wbThemeHex(0x3b4149);
            case WBThemeInactiveTitle:return wbThemeHex(0x45484e);
            default:return nil;
        }
    }
    if([choice isEqualToString:@"amiga"]){
        switch(role){
            case WBThemeDesktop:return wbThemeHex(0x183f85);
            case WBThemeRail:return wbThemeHex(0x254d98);
            case WBThemeRailSlot:return wbThemeHex(0x305b9d);
            case WBThemeRailHover:return wbThemeHex(0x3b65a8);
            case WBThemeChrome:return wbThemeHex(0x233d67);
            case WBThemePath:return wbThemeHex(0x152b50);
            case WBThemeTitle:return wbThemeHex(0x253d6c);
            case WBThemeInactiveTitle:return wbThemeHex(0x415986);
            case WBThemeSourceRole:return wbThemeHex(0xffcd6c);
            case WBThemeAccent:return wbThemeHex(0xffcd6c);
            case WBThemeSelection:return wbThemeHex(0x31598e);
            default:return nil;
        }
    }
    return nil;
}

static NSColor *wbThemeCustomizedColor(WBThemeRole role,BOOL dark) {
    NSDictionary *conf=wbThemeCurrentColors;
    NSColor *ink=wbThemeColorFromRGB(conf[@"ink"])?:wbThemeBaseColor(WBThemeInk,dark);
    NSColor *desktop=wbThemeColorFromRGB(conf[@"desktop"])?:wbThemeBaseColor(WBThemeDesktop,dark);
    NSColor *rail=wbThemeColorFromRGB(conf[@"rail"])?:wbThemeBaseColor(WBThemeRail,dark);
    NSColor *lister=wbThemeColorFromRGB(conf[@"lister"])?:wbThemeBaseColor(WBThemeChrome,dark);
    NSColor *selection=wbThemeColorFromRGB(conf[@"selection"])?:wbThemeBaseColor(WBThemeSelection,dark);
    NSColor *text=wbThemeReadable(ink,lister);
    if(wbThemeReadable(text,selection)!=text){
        for(int i=1;i<=5;i++){
            NSColor *candidate=[selection blendedColorWithFraction:i*.17 ofColor:lister];
            if(wbThemeReadable(text,candidate)==text){selection=candidate;break;}
            if(i==5)selection=lister;
        }
    }
    switch(role){
        case WBThemeDesktop:return desktop;
        case WBThemeRail:return rail;
        case WBThemeRailSlot:return [rail blendedColorWithFraction:.10 ofColor:wbThemeReadable(ink,rail)];
        case WBThemeRailHover:return [rail blendedColorWithFraction:.23 ofColor:wbThemeReadable(ink,rail)];
        case WBThemeChrome:case WBThemePath:return lister;
        case WBThemeInk:case WBThemeMetadata:return text;
        case WBThemeSidebarHeading:case WBThemeChartInk:return wbThemeReadable(ink,desktop);
        case WBThemeAccent:return wbThemeReadable(wbThemeBaseColor(WBThemeAccent,dark),desktop);
        case WBThemeSelection:return selection;
        case WBThemeSelectionInactive:return [selection blendedColorWithFraction:.45 ofColor:lister];
        default:return nil;
    }
}

static NSColor *wbThemeColor(WBThemeRole role) {
    static NSArray<NSColor *> *cache; static dispatch_once_t once;
    dispatch_once(&once,^{
        NSMutableArray<NSColor *> *result=[NSMutableArray arrayWithCapacity:WBThemeCount];
        for(NSUInteger i=0;i<WBThemeCount;i++){
            [result addObject:[NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance){
                BOOL dark=[[appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]] isEqualToString:NSAppearanceNameDarkAqua];
                NSColor *override=[wbThemeCurrentChoice isEqualToString:@"custom"]?
                    wbThemeCustomizedColor(i,dark):wbThemePresetColor(i,wbThemeCurrentChoice);
                return override?:wbThemeBaseColor(i,dark);
            }]];
        }
        cache=[result copy];
    });
    return cache[role];
}

static NSColor *wbThemeResolvedListerPaper111(NSView *view) {
    __block NSColor *paper=nil;
    [view.effectiveAppearance performAsCurrentDrawingAppearance:^{
        paper=[wbThemeColor(WBThemePath) colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    }];
    return paper?:wbThemeColor(WBThemePath);
}

static BOOL wbThemeChoiceValid(NSString *value) {
    return value && [@[@"system",@"light",@"dark",@"amiga",@"custom"] containsObject:value];
}
static NSString *wbThemeChoice(NSUserDefaults *defaults) {
    NSString *value=[defaults stringForKey:wbThemeDefaultKey];
    return wbThemeChoiceValid(value)?value:@"system";
}
static void wbThemeActivate(NSString *value,NSDictionary *colors) {
    wbThemeCurrentChoice=[wbThemeChoiceValid(value)?value:@"system" copy];
    wbThemeCurrentColors=[colors copy]?:@{};
    NSAppearanceName selected=([value isEqualToString:@"dark"]||[value isEqualToString:@"amiga"])?NSAppearanceNameDarkAqua:
        [value isEqualToString:@"light"]?NSAppearanceNameAqua:nil;
    if([value isEqualToString:@"custom"]){
        NSColor *chrome=wbThemeColorFromRGB(colors[@"lister"]);
        selected=chrome && wbThemeLuma(chrome)<.179?NSAppearanceNameDarkAqua:NSAppearanceNameAqua;
    }
    NSApp.appearance=selected?[NSAppearance appearanceNamed:selected]:nil;
}
static void wbThemeApplyChoice(NSUserDefaults *defaults) {
    wbThemeActivate(wbThemeChoice(defaults),[defaults dictionaryForKey:wbColorKey]);
}
static NSArray<NSArray<NSString *> *> *wbThemeLabels(void) {
    BOOL pl=[DLActiveID isEqualToString:@"pl"];
    return @[@[@"system",pl?@"Klasyczny (systemowy)":@"Classic (system)"],
             @[@"light",pl?@"Jasny":@"Light"],@[@"dark",pl?@"Grafitowy":@"Graphite"],
             @[@"amiga",@"Amiga"],@[@"custom",pl?@"Własny":@"Custom"]];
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

