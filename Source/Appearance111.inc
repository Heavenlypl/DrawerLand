// Display settings belong to DrawerLand, not macOS.
static NSString *const wbDisplayKey=@"DrawerLandDisplay111";

static NSString *wbAppearanceText(NSString *pl,NSString *en) {
    return [DLActiveID isEqualToString:@"pl"]?pl:en;
}

static BOOL wbDockRevealsAtPoint(NSPoint p, NSRect desktop, NSRect bar, BOOL alreadyVisible) {
    // Bridge the normal horizontal margin between the activation edge and bar.
    NSRect edge=NSMakeRect(NSMaxX(desktop)-wbProgramRevealWidth,NSMinY(bar),wbProgramRevealWidth,NSHeight(bar));
    NSRect expanded=NSMakeRect(NSMinX(bar)-5,NSMinY(bar)-5,
        NSMaxX(desktop)-NSMinX(bar)+5,NSHeight(bar)+10);
    return NSPointInRect(p,alreadyVisible?expanded:edge);
}

static CGFloat wbSavedWallpaperOpacity(NSDictionary *display) {
    id value=display[@"wallpaperOpacity"];
    if(![value isKindOfClass:NSNumber.class] || !isfinite([value doubleValue]))return .38;
    return MAX(0,MIN(1,[value doubleValue]));
}

static NSArray<NSString *> *wbEditableColors(void) {
    return @[@"desktop",@"rail",@"lister",@"ink",@"selection"];
}


static NSImage *wbLoadDesktopWallpaper(NSString *path) {
    if(!path.length)return nil;
    NSURL *url=[NSURL fileURLWithPath:path isDirectory:NO];
    NSNumber *size=nil,*regular=nil;
    [url getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
    [url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil];
    if(!regular.boolValue || size.unsignedLongLongValue>128*1024*1024)return nil;
    NSDictionary *options=@{(__bridge NSString *)kCGImageSourceShouldCache:@NO};
    CGImageSourceRef src=CGImageSourceCreateWithURL((__bridge CFURLRef)url,(__bridge CFDictionaryRef)options);
    if(!src)return nil;
    NSDictionary *thumbOptions=@{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
        (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@YES,
        (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@4096};
    CGImageRef frame=CGImageSourceCreateThumbnailAtIndex(src,0,(__bridge CFDictionaryRef)thumbOptions); CFRelease(src);
    if(!frame)return nil;
    NSImage *img=[[NSImage alloc] initWithCGImage:frame size:NSZeroSize]; CGImageRelease(frame);
    return img;
}

-(NSUserDefaults *)displaySettingsDefaults { return NSUserDefaults.standardUserDefaults; }
-(NSDictionary *)displayPreferences {
    return [[self displaySettingsDefaults] dictionaryForKey:wbDisplayKey]?:@{};
}

-(void)updateThemeMenu111 {
    NSString *choice=wbThemeChoice([self displaySettingsDefaults]);
    for(NSMenuItem *item in self.themeMenu.itemArray)
        item.state=[item.representedObject isEqual:choice]?NSControlStateValueOn:NSControlStateValueOff;
}
-(void)addThemeMenu111:(NSMenu *)viewMenu {
    NSString *title=wbAppearanceText(@"Motyw",@"Theme");
    NSMenuItem *parent=[viewMenu addItemWithTitle:title action:nil keyEquivalent:@""];
    self.themeMenu=parent.submenu=[[NSMenu alloc] initWithTitle:title];
    for(NSArray *pair in wbThemeLabels()){
        NSMenuItem *item=[self.themeMenu addItemWithTitle:pair[1] action:@selector(selectTheme111:) keyEquivalent:@""];
        item.target=self;item.representedObject=pair[0];
    }
    [self updateThemeMenu111];
}
-(void)selectTheme111:(NSMenuItem *)sender {
    if(self.window.attachedSheet || !wbThemeChoiceValid(sender.representedObject))return;
    NSUserDefaults *defaults=[self displaySettingsDefaults];
    [defaults setObject:sender.representedObject forKey:wbThemeDefaultKey];
    wbThemeApplyChoice(defaults);
    [self updateThemeMenu111];
    [self refreshAppearanceWindows];
}

-(void)updateSystemMenu111 {
    NSDictionary *display=[self displayPreferences];
    BOOL visible=!display[@"showSystem"] || [display[@"showSystem"] boolValue];
    BOOL left=[display[@"systemLeft"] boolValue];
    [self.systemPanelMenu itemAtIndex:0].state=visible?NSControlStateValueOn:NSControlStateValueOff;
    [self.systemPanelMenu itemAtIndex:1].state=left?NSControlStateValueOn:NSControlStateValueOff;
    [self.systemPanelMenu itemAtIndex:2].state=left?NSControlStateValueOff:NSControlStateValueOn;
}
-(void)addSystemMenu111:(NSMenu *)viewMenu {
    NSString *title=DL(@"system.panel111");
    NSMenuItem *parent=[viewMenu addItemWithTitle:title action:nil keyEquivalent:@""];
    self.systemPanelMenu=parent.submenu=[[NSMenu alloc] initWithTitle:title];
    NSArray<NSString *> *keys=@[@"system.show111",@"system.left111",@"system.right111"];
    [keys enumerateObjectsUsingBlock:^(NSString *key,NSUInteger i,BOOL *stop){
        NSMenuItem *item=[self.systemPanelMenu addItemWithTitle:DL(key) action:@selector(changeSystemPanel111:) keyEquivalent:@""];
        item.target=self;item.tag=i;
    }];
    [self updateSystemMenu111];
}
-(void)changeSystemPanel111:(NSMenuItem *)sender {
    if(!sender || self.window.attachedSheet || sender.tag<0 || sender.tag>2)return;
    NSUserDefaults *ud=[self displaySettingsDefaults];
    NSMutableDictionary *display=[[ud dictionaryForKey:wbDisplayKey] mutableCopy]?:[NSMutableDictionary new];
    if(sender.tag==0)display[@"showSystem"]=@(display[@"showSystem"] && ![display[@"showSystem"] boolValue]);
    else display[@"systemLeft"]=@(sender.tag==1);
    [ud setObject:display forKey:wbDisplayKey];
    [self updateSystemMenu111];
    [self layoutDisplayStatus];
    [self layoutShortcutCheat];
}
-(void)configureDisplay {
    NSDictionary *display=[self displayPreferences];
    BOOL autoHide=[display[@"autoHide"] boolValue];
    if(autoHide && !self.dockHoverTimer){
        self.dockIsHovered=NO;
        self.dockHoverTimer=[NSTimer scheduledTimerWithTimeInterval:.10 target:self
            selector:@selector(updateDockHover:) userInfo:nil repeats:YES];
        self.dockHoverTimer.tolerance=.02;
    } else if(!autoHide && self.dockHoverTimer){
        [self.dockHoverTimer invalidate]; self.dockHoverTimer=nil; self.dockIsHovered=NO;
    }
    DesktopSurface *surface=[self.desktop isKindOfClass:DesktopSurface.class]?(DesktopSurface *)self.desktop:nil;
    BOOL changed=surface && surface.programsOverlay!=autoHide;
    surface.programsOverlay=autoHide;
    [self updateSystemMenu111];
    if(changed && self.sidebarScroll)[self layoutDesktopSafety];
    else { [self layoutDisplayStatus]; [self layoutShortcutCheat]; }
    [self syncDock:nil];
}

-(void)updateDockHover:(NSTimer *)timer {
    BOOL was=self.dockIsHovered;
    BOOL eligible=(self.window.isKeyWindow || self.floatingDockEnabled) && !self.dockSuspended &&
        self.window.isVisible && !self.window.isMiniaturized && !NSApp.hidden && self.window.isOnActiveSpace;
    self.dockIsHovered=NO;
    if(eligible){
        NSPoint p=[NSEvent mouseLocation];
        NSRect desktop=[self.window convertRectToScreen:[self.desktop convertRect:self.desktop.bounds toView:nil]];
        NSRect bar=[self.window convertRectToScreen:[self.desktop convertRect:[self dockRectInDesktop] toView:nil]];
        self.dockIsHovered=wbDockRevealsAtPoint(p,desktop,bar,was) ||
            (was && self.floatingDock.isVisible && NSPointInRect(p,self.floatingDock.frame));
    }
    if(was!=self.dockIsHovered)[self syncDock:nil];
}

-(void)layoutDisplayStatus {
    if(!self.volumeStatus)return;
    NSDictionary *display=[self displayPreferences];
    NSRect b=self.desktop.bounds; CGFloat floor=[self safeDesktopBottom];
    BOOL left=[display[@"systemLeft"] boolValue];
    BOOL show=!display[@"showSystem"] || [display[@"showSystem"] boolValue];
    CGFloat room=MAX(0,NSWidth(b)-188-wbListerRightReserve(self.desktop));
    CGFloat width=left?MIN(room,290):room;
    self.volumeStatus.hidden=!show;
    NSRect f=NSMakeRect(188,floor,width,MAX(0,NSHeight(b)-49-floor));
    if(!NSEqualRects(f,self.volumeStatus.frame))self.volumeStatus.frame=f;
}

-(void)refreshAppearanceWindows {
    wbThemeRefreshBranch(self.desktop);
    if(self.floatingDock)wbThemeRefreshBranch(self.floatingDock.contentView);
    for(Desk *d in self.drawers)[self applyAppearanceToLister:d];
    [self layoutSidebar];
    [self updateShortcutCheat];
    [self configureDisplay];
}

-(void)applyAppearanceToLister:(Desk *)d {
    BOOL classic=[wbThemeCurrentChoice isEqualToString:@"system"];
    d.table.usesAlternatingRowBackgroundColors=classic;
    d.table.backgroundColor=classic?NSColor.controlBackgroundColor:wbThemeColor(WBThemePath);
    [d.table setNeedsDisplay:YES];
    NSColor *paper=wbThemeResolvedListerPaper111(d.pane);
    d.iconGrid.backgroundColors=@[paper];
    d.iconScroll.backgroundColor=paper;
    d.folderTree.outline.backgroundColor=paper;
    d.folderTree.scroll.backgroundColor=paper;
    [d.iconGrid setNeedsDisplay:YES];
    [d.folderTree.outline setNeedsDisplay:YES];
}

-(void)editAppearanceCustom:(id)sender {
    self.appearanceEditingCustom=YES;
    [self previewAppearance:sender];
}

-(void)previewAppearance:(id)sender {
    NSMutableDictionary *colors=[NSMutableDictionary dictionary];
    [wbEditableColors() enumerateObjectsUsingBlock:^(NSString *key,NSUInteger i,BOOL *stop){
        NSColorWell *well=self.appearanceWells[i];
        well.enabled=self.appearanceEditingCustom;
        NSArray *rgb=wbThemeRGBComponents(well.color);
        if(rgb)colors[key]=rgb;
    }];
    if(self.appearanceEditingCustom)wbThemeActivate(@"custom",colors);
    [self refreshAppearanceWindows];
}

-(void)chooseAppearanceWallpaper:(id)sender {
    NSOpenPanel *panel=NSOpenPanel.openPanel;
    panel.title=wbAppearanceText(@"Wybierz tapetę pulpitu Szuflandii",@"Choose a DrawerLand desktop wallpaper");
    panel.allowedContentTypes=@[UTTypeImage];
    panel.allowsMultipleSelection=NO;panel.canChooseDirectories=NO;
    [panel beginSheetModalForWindow:self.appearancePanel completionHandler:^(NSModalResponse result){
        if(result!=NSModalResponseOK || !panel.URL.isFileURL)return;
        NSImage *image=wbLoadDesktopWallpaper(panel.URL.path);
        if(!image){
            self.appearanceWallpaperLabel.stringValue=wbAppearanceText(@"Nie można wczytać obrazu.",@"Could not open this image.");
            return;
        }
        self.appearanceWallpaperPath=panel.URL.path;
        [(DesktopSurface *)self.desktop setDesktopWallpaper:image];
        self.appearanceWallpaperLabel.stringValue=panel.URL.lastPathComponent;
        [self previewWallpaperOpacity:nil];
    }];
}

-(void)clearAppearanceWallpaper:(id)sender {
    self.appearanceWallpaperPath=nil;
    [(DesktopSurface *)self.desktop setDesktopWallpaper:nil];
    self.appearanceWallpaperLabel.stringValue=wbAppearanceText(@"Kolor motywu",@"Theme color");
    [self previewWallpaperOpacity:nil];
}

-(void)previewWallpaperOpacity:(id)sender {
    DesktopSurface *desktop=(DesktopSurface *)self.desktop;
    NSInteger percent=self.appearanceWallpaperOpacity.integerValue;
    desktop.wallpaperOpacity=percent/100.0;
    self.appearanceWallpaperOpacity.enabled=desktop.desktopWallpaper!=nil;
    self.appearanceOpacityValue.stringValue=[NSString stringWithFormat:@"%ld%%",(long)percent];
}

-(void)resetAppearanceColors:(id)sender {
    self.appearanceEditingCustom=YES;
    NSArray *roles=@[@(WBThemeDesktop),@(WBThemeRail),@(WBThemeChrome),@(WBThemeInk),@(WBThemeSelection)];
    for(NSUInteger i=0;i<roles.count;i++)
        self.appearanceWells[i].color=wbThemeBaseColor([roles[i] unsignedIntegerValue],NO);
    [self previewAppearance:nil];
}

-(void)finishAppearance:(NSButton *)sender {
    BOOL save=(sender.tag==1);
    NSUserDefaults *defaults=[self displaySettingsDefaults];
    DesktopSurface *desktop=(DesktopSurface *)self.desktop;
    if(save){
        NSMutableDictionary *display=[[defaults dictionaryForKey:wbDisplayKey] mutableCopy]?:[NSMutableDictionary new];
        if(self.appearanceWallpaperPath.length)display[@"wallpaper"]=self.appearanceWallpaperPath;
        else [display removeObjectForKey:@"wallpaper"];
        display[@"wallpaperOpacity"]=@(desktop.wallpaperOpacity);
        [defaults setObject:display forKey:wbDisplayKey];
        if(self.appearanceEditingCustom){
            [defaults setObject:wbThemeCurrentColors?:@{} forKey:wbColorKey];
            [defaults setObject:@"custom" forKey:wbThemeDefaultKey];
        }
    } else {
        desktop.desktopWallpaper=self.appearanceOriginalWallpaper;
        desktop.wallpaperOpacity=self.appearanceOriginalOpacity;
    }
    wbThemeApplyChoice(defaults);
    [self updateThemeMenu111];
    for(NSColorWell *well in self.appearanceWells)[well deactivate];
    [self refreshAppearanceWindows];
    [self.settingsPanel endSheet:self.appearancePanel returnCode:save?NSModalResponseOK:NSModalResponseCancel];
}

-(void)showAppearanceSettings:(id)sender {
    if(self.appearancePanel || !self.settingsPanel)return;
    NSPanel *panel=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,525,400)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    self.appearancePanel=panel;panel.title=wbAppearanceText(@"Wygląd Szuflandii",@"DrawerLand appearance");
    NSView *body=panel.contentView;
    NSColor *text=NSColor.labelColor, *secondary=NSColor.secondaryLabelColor;
    [body addSubview:label(wbAppearanceText(@"Własny motyw",@"Custom theme"),15,NSFontWeightSemibold,text,NSMakeRect(22,360,210,24))];
    [self button:wbAppearanceText(@"Edytuj kolory",@"Edit colors") action:@selector(editAppearanceCustom:)
        frame:NSMakeRect(322,357,179,29) parent:body mask:0];
    self.appearanceEditingCustom=[wbThemeCurrentChoice isEqualToString:@"custom"];
    NSArray *labels=@[wbAppearanceText(@"Pulpit",@"Desktop"),wbAppearanceText(@"Paski",@"Sidebars"),
        wbAppearanceText(@"Listery",@"Listers"),wbAppearanceText(@"Tekst",@"Text"),wbAppearanceText(@"Zaznaczenie",@"Selection")];
    NSArray *roles=@[@(WBThemeDesktop),@(WBThemeRail),@(WBThemeChrome),@(WBThemeInk),@(WBThemeSelection)];
    NSMutableArray *wells=[NSMutableArray array];
    NSDictionary *colors=[[self displaySettingsDefaults] dictionaryForKey:wbColorKey];
    [wbEditableColors() enumerateObjectsUsingBlock:^(NSString *key,NSUInteger i,BOOL *stop){
        CGFloat x=22+97*i;
        [body addSubview:label(labels[i],12,NSFontWeightMedium,text,NSMakeRect(x,316,95,20))];
        NSColorWell *well=[[NSColorWell alloc] initWithFrame:NSMakeRect(x,278,66,34)];
        well.accessibilityLabel=labels[i];
        well.color=wbThemeColorFromRGB(colors[key])?:wbThemeBaseColor([roles[i] unsignedIntegerValue],NO);
        well.target=self;well.action=@selector(previewAppearance:);well.continuous=YES;
        [wells addObject:well];[body addSubview:well];
    }];
    self.appearanceWells=wells;
    [self button:wbAppearanceText(@"Przywróć kolory",@"Reset colors") action:@selector(resetAppearanceColors:)
        frame:NSMakeRect(20,236,142,28) parent:body mask:0];
    [body addSubview:label(wbAppearanceText(@"Gotowe motywy znajdziesz w menu Widok.",@"Choose presets from the View menu."),
        12,NSFontWeightRegular,secondary,NSMakeRect(169,241,331,20))];
    NSDictionary *display=[self displayPreferences];
    self.appearanceOriginalWallpaper=((DesktopSurface *)self.desktop).desktopWallpaper;
    self.appearanceOriginalOpacity=((DesktopSurface *)self.desktop).wallpaperOpacity;
    self.appearanceWallpaperPath=[display[@"wallpaper"] isKindOfClass:NSString.class]?display[@"wallpaper"]:nil;
    self.appearanceWallpaperLabel=label(self.appearanceWallpaperPath.lastPathComponent?:wbAppearanceText(@"Kolor motywu",@"Theme color"),
        13,NSFontWeightRegular,secondary,NSMakeRect(22,165,480,22));
    [body addSubview:label(wbAppearanceText(@"Tło pulpitu",@"Desktop background"),15,NSFontWeightSemibold,text,NSMakeRect(22,190,220,22))];
    [body addSubview:self.appearanceWallpaperLabel];
    [self button:wbAppearanceText(@"Wybierz obraz…",@"Choose Image…") action:@selector(chooseAppearanceWallpaper:)
        frame:NSMakeRect(20,132,160,29) parent:body mask:0];
    [self button:wbAppearanceText(@"Użyj koloru motywu",@"Use Theme Color") action:@selector(clearAppearanceWallpaper:)
        frame:NSMakeRect(184,132,173,29) parent:body mask:0];
    NSString *opacity=wbAppearanceText(@"Krycie tapety",@"Wallpaper opacity");
    [body addSubview:label(opacity,13,NSFontWeightMedium,text,NSMakeRect(22,93,145,22))];
    self.appearanceOpacityValue=label(@"",12,NSFontWeightMedium,secondary,NSMakeRect(169,93,48,22));
    [body addSubview:self.appearanceOpacityValue];
    self.appearanceWallpaperOpacity=[[NSSlider alloc] initWithFrame:NSMakeRect(220,91,281,24)];
    self.appearanceWallpaperOpacity.minValue=0;
    self.appearanceWallpaperOpacity.maxValue=100;
    self.appearanceWallpaperOpacity.integerValue=lround(self.appearanceOriginalOpacity*100);
    self.appearanceWallpaperOpacity.continuous=YES;
    self.appearanceWallpaperOpacity.accessibilityLabel=opacity;
    self.appearanceWallpaperOpacity.target=self;
    self.appearanceWallpaperOpacity.action=@selector(previewWallpaperOpacity:);
    [body addSubview:self.appearanceWallpaperOpacity];
    [body addSubview:label(wbAppearanceText(@"Podgląd na żywo. Nie zmienia tapety macOS.",@"Live preview. Does not change the macOS wallpaper."),
        11,NSFontWeightRegular,secondary,NSMakeRect(22,56,480,18))];
    NSButton *cancel=[self button:DL(@"ui.cancel") action:@selector(finishAppearance:) frame:NSMakeRect(317,14,80,30) parent:body mask:0];
    cancel.tag=0;
    cancel.keyEquivalent=@"\033";
    NSButton *save=[self button:DL(@"ui.save") action:@selector(finishAppearance:) frame:NSMakeRect(402,14,99,30) parent:body mask:0];
    save.keyEquivalent=@"\r";save.tag=1;
    [self previewAppearance:nil];
    [self previewWallpaperOpacity:nil];
    [self.settingsPanel beginSheet:panel completionHandler:^(NSModalResponse result){
        self.appearancePanel=nil;self.appearanceEditingCustom=NO;
        self.appearanceOpacityValue=nil;self.appearanceWallpaperOpacity=nil;
        self.appearanceWells=nil;
        self.appearanceWallpaperLabel=nil;self.appearanceWallpaperPath=nil;self.appearanceOriginalWallpaper=nil;
    }];
}
