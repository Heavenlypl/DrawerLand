
static NSString *const wbMainWindowFrame111=@"DrawerLandMainWindowFrame111";
static NSString *const wbMainWindowButtons111=@"DrawerLandMainWindowButtons111";
static NSString *const wbMainNativeFull111=@"DrawerLandNativeFullscreen111";

static NSRect wbClampedMainWindow111(NSRect candidate, NSRect bounds, NSSize fallback) {
    BOOL valid=!NSIsEmptyRect(candidate) && isfinite(NSMinX(candidate)) && isfinite(NSMinY(candidate)) &&
        isfinite(NSWidth(candidate)) && isfinite(NSHeight(candidate));
    CGFloat w=MIN(NSWidth(bounds),valid?NSWidth(candidate):fallback.width);
    CGFloat h=MIN(NSHeight(bounds),valid?NSHeight(candidate):fallback.height);
    if(!valid || NSIsEmptyRect(NSIntersectionRect(candidate,bounds)))
        return NSMakeRect(NSMidX(bounds)-w/2,NSMidY(bounds)-h/2,w,h);
    return NSMakeRect(MAX(NSMinX(bounds),MIN(NSMinX(candidate),NSMaxX(bounds)-w)),
                      MAX(NSMinY(bounds),MIN(NSMinY(candidate),NSMaxY(bounds)-h)),w,h);
}

static NSScreen *wbMainWindowScreen111(NSRect frame) {
    NSScreen *best=nil; CGFloat bestOverlap=0;
    for(NSScreen *screen in NSScreen.screens){
        NSRect overlap=NSIntersectionRect(frame,screen.visibleFrame);
        CGFloat area=NSWidth(overlap)*NSHeight(overlap);
        if(area>bestOverlap){best=screen;bestOverlap=area;}
    }
    return best?:NSScreen.mainScreen?:NSScreen.screens.firstObject;
}

static NSRect wbReadMainWindowFrame111(NSUserDefaults *defaults) {
    NSArray *a=[defaults arrayForKey:wbMainWindowFrame111];
    if(a.count!=4)return NSZeroRect;
    for(id n in a)if(![n isKindOfClass:NSNumber.class] || !isfinite([n doubleValue]))return NSZeroRect;
    if([a[2] doubleValue]<=0 || [a[3] doubleValue]<=0)return NSZeroRect;
    return NSMakeRect([a[0] doubleValue],[a[1] doubleValue],[a[2] doubleValue],[a[3] doubleValue]);
}

-(BOOL)mainWindowNativeFullscreen111 { return (self.window.styleMask & NSWindowStyleMaskFullScreen)!=0; }
-(BOOL)mainWindowButtonsShown111InFill:(BOOL)fill {
    NSNumber *setting=[[self displaySettingsDefaults] objectForKey:wbMainWindowButtons111];
    return setting?setting.boolValue:!fill;
}
-(void)updateMainWindowMenu111 {
    self.fillDesktopMenu.state=self.fillDesktopEnabled?NSControlStateValueOn:NSControlStateValueOff;
    self.mainWindowButtonsMenu.state=[self mainWindowButtonsShown111InFill:self.fillDesktopEnabled]
        ?NSControlStateValueOn:NSControlStateValueOff;
}
-(void)rememberOrdinaryFrame111 {
    if(!self.window || self.window.underDock || [self mainWindowNativeFullscreen111] ||
       self.nativeFullscreenTransition111 || self.adjustingDesktop)return;
    NSRect frame=self.window.frame;
    if(!NSIsEmptyRect(frame))self.savedDesktopFrame=frame;
}
-(void)saveMainWindowState111 {
    if(!self.trackListerSession || !self.window)return;
    if(!self.fillDesktopEnabled)[self rememberOrdinaryFrame111];
    NSUserDefaults *d=[self displaySettingsDefaults];
    [d setBool:self.fillDesktopEnabled forKey:@"FillDesktop"];
    [d setBool:[self mainWindowNativeFullscreen111] forKey:wbMainNativeFull111];
    NSRect f=self.savedDesktopFrame;
    if(!NSIsEmptyRect(f))[d setObject:@[@(NSMinX(f)),@(NSMinY(f)),@(NSWidth(f)),@(NSHeight(f))] forKey:wbMainWindowFrame111];
}
-(void)applyMainWindowStyle111ForFill:(BOOL)fill {
    BOOL buttons=[self mainWindowButtonsShown111InFill:fill];
    NSWindowStyleMask style=fill?(buttons?(self.ordinaryStyle & ~NSWindowStyleMaskResizable):NSWindowStyleMaskBorderless):self.ordinaryStyle;
    if(self.window.styleMask!=style)self.window.styleMask=style;
    self.window.movable=!fill;
    [self.window standardWindowButton:NSWindowCloseButton].hidden=!buttons;
    [self.window standardWindowButton:NSWindowMiniaturizeButton].hidden=!buttons;
    [self.window standardWindowButton:NSWindowZoomButton].hidden=fill;
}
-(void)restoreOrdinaryWindow111 {
    self.adjustingDesktop=YES;
    self.window.underDock=NO;
    [self applyMainWindowStyle111ForFill:NO];
    NSScreen *screen=wbMainWindowScreen111(self.savedDesktopFrame);
    NSRect frame=screen?wbClampedMainWindow111(self.savedDesktopFrame,screen.visibleFrame,self.window.frame.size):self.savedDesktopFrame;
    if(!NSIsEmptyRect(frame))[self.window setFrame:frame display:YES animate:NO];
    self.savedDesktopFrame=self.window.frame;
    self.adjustingDesktop=NO;
    [self layoutDesktopSafety];[self syncDock:nil];
}
-(void)restoreMainWindowAtLaunch111 {
    NSRect stored=wbReadMainWindowFrame111([self displaySettingsDefaults]);
    if(!NSIsEmptyRect(stored))self.savedDesktopFrame=stored;
    [self restoreOrdinaryWindow111];
    if(self.fillDesktopEnabled)[self fitDesktop];
}
-(void)toggleMainWindowButtons111:(id)sender {
    if(self.window.attachedSheet || [self mainWindowNativeFullscreen111] || self.nativeFullscreenTransition111)return;
    BOOL show=![self mainWindowButtonsShown111InFill:self.fillDesktopEnabled];
    [[self displaySettingsDefaults] setBool:show forKey:wbMainWindowButtons111];
    if(self.fillDesktopEnabled)[self fitDesktop];
    else [self applyMainWindowStyle111ForFill:NO];
    [self updateMainWindowMenu111];
}
-(void)addMainWindowItems111:(NSMenu *)viewMenu {
    self.fillDesktopMenu=[viewMenu addItemWithTitle:wbAppearanceText(@"Wypełnij ekran",@"Fill Display")
        action:@selector(toggleDesktopFill:) keyEquivalent:@""];
    self.fillDesktopMenu.target=self;
    self.mainWindowButtonsMenu=[viewMenu addItemWithTitle:wbAppearanceText(@"Pokaż przyciski zamykania i minimalizacji",@"Show Close and Minimize Buttons")
        action:@selector(toggleMainWindowButtons111:) keyEquivalent:@""];
    self.mainWindowButtonsMenu.target=self;
    [self updateMainWindowMenu111];
}

