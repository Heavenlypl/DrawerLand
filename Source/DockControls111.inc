static const CGFloat wbDockControlHeight=27;
-(void)buildDockControls111 {
    self.dockContainer=[[WBThemeSurface alloc] initWithFrame:NSZeroRect];
    self.dockContainer.autoresizingMask=NSViewMinXMargin|NSViewHeightSizable;
    wbThemePaint(self.dockContainer,wbThemeColor(WBThemeRail),YES);
    [self.dockContainer addSubview:self.dockScroll];
    self.dockScroll.autoresizingMask=NSViewNotSizable;
    self.dockScroll.borderType=NSNoBorder;
    NSArray *titles=@[DL(@"dock.auto_hide111"),DL(@"dock.pin111")];
    NSArray *actions=@[NSStringFromSelector(@selector(toggleDockAutoHide111:)),NSStringFromSelector(@selector(toggleFloatingDock:))];
    for(NSUInteger i=0;i<2;i++){
        RunningAppButton *c=[[RunningAppButton alloc] initWithFrame:NSZeroRect];
        [c setButtonType:NSButtonTypeSwitch];
        c.title=titles[i];c.target=self;c.action=NSSelectorFromString(actions[i]);
        c.font=[NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
        c.toolTip=DL(i==0?@"dock.auto_hide_hint111":@"dock.pin_hint111");
        wbThemePaint(c,wbThemeColor(WBThemeRailSlot),NO);
        wbThemePaintBorder(c,WBThemeRailBorder,.5);
        [self.dockContainer addSubview:c];
        if(i==0)self.dockAutoHideCheck=c;else self.dockPinCheck=c;
    }
}
-(void)fitDockControls111 {
    CGFloat w=NSWidth(self.dockContainer.bounds), h=NSHeight(self.dockContainer.bounds), c=wbDockControlHeight;
    __block BOOL dark=NO;
    [self.dockContainer.effectiveAppearance performAsCurrentDrawingAppearance:^{
        dark=wbThemeLuma(wbThemeColor(WBThemeRailSlot))<.32;
    }];
    NSAppearance *controlLook=[NSAppearance appearanceNamed:dark?NSAppearanceNameDarkAqua:NSAppearanceNameAqua];
    self.dockAutoHideCheck.appearance=controlLook;
    self.dockPinCheck.appearance=controlLook;
    self.dockPinCheck.frame=NSMakeRect(5,2,MAX(0,w-10),c-2);
    self.dockScroll.frame=NSMakeRect(1,c,MAX(0,w-2),MAX(0,h-2*c));
    self.dockAutoHideCheck.frame=NSMakeRect(5,h-c,MAX(0,w-10),c-2);
}
-(void)toggleDockAutoHide111:(NSButton *)sender {
    NSUserDefaults *ud=[self displaySettingsDefaults];
    NSMutableDictionary *display=[[ud dictionaryForKey:wbDisplayKey] mutableCopy]?:[NSMutableDictionary dictionary];
    display[@"autoHide"]=@(sender.state==NSControlStateValueOn);
    [ud setObject:display forKey:wbDisplayKey];
    // Do not hide the control during the click that just enabled auto-hide.
    self.dockIsHovered=YES;
    [self configureDisplay];
    self.dockIsHovered=YES;
    [self syncDock:nil];
}
