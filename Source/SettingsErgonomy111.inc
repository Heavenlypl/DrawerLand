
static BOOL wbReadSettingsCount111(NSString *text,NSInteger lower,NSInteger upper,NSInteger *value) {
    NSScanner *number=[NSScanner scannerWithString:text?:@""];
    NSInteger parsed=0;
    if(![number scanInteger:&parsed] || !number.isAtEnd || parsed<lower || parsed>upper)return NO;
    if(value)*value=parsed;
    return YES;
}

-(NSUserDefaults *)settingsDefaults111 { return NSUserDefaults.standardUserDefaults; }
-(void)settingsSection111:(NSString *)title x:(CGFloat)x y:(CGFloat)y in:(NSView *)doc {
    CGFloat w=NSWidth(doc.bounds);
    NSBox *rule=[[NSBox alloc] initWithFrame:NSMakeRect(x,y,w-2*x,1)];
    rule.boxType=NSBoxSeparator;rule.autoresizingMask=NSViewWidthSizable;
    [doc addSubview:rule];
    NSTextField *head=label(title,15,NSFontWeightSemibold,NSColor.labelColor,NSMakeRect(x,y+12,w-2*x,23));
    head.autoresizingMask=NSViewWidthSizable;
    [doc addSubview:head];
}
-(void)settingsRowLabel111:(NSString *)title y:(CGFloat)y in:(NSView *)doc {
    [doc addSubview:label(title,13,NSFontWeightMedium,NSColor.labelColor,NSMakeRect(22,y+3,204,22))];
}
-(NSTextField *)settingsCountField111:(NSString *)title y:(CGFloat)y value:(NSInteger)value in:(NSView *)doc {
    NSTextField *field=[[NSTextField alloc] initWithFrame:NSMakeRect(234,y,68,25)];
    field.integerValue=value;
    field.accessibilityLabel=title;
    [doc addSubview:field];
    return field;
}
-(void)failSettingsCount111:(NSTextField *)field message:(NSString *)message {
    self.settingsHint.stringValue=message;
    [field scrollRectToVisible:field.bounds];
    [self.settingsPanel makeFirstResponder:field];
    [field selectText:nil];
}

-(void)showSettings:(id)sender {
    if(self.settingsPanel)return;
    const CGFloat width=570,footer=56,height=MIN(790,MAX(425,NSHeight(self.window.screen.visibleFrame)-70));
    NSPanel *sheet=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,width,height)
                   styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    self.settingsPanel=sheet; sheet.title=DL(@"ui.drawerland_settings");
    sheet.contentMinSize=NSMakeSize(520,410);
    sheet.autorecalculatesKeyViewLoop=YES;
    NSView *body=sheet.contentView;
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(0,footer,width,MAX(350,height-footer))];
    scroll.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    scroll.hasVerticalScroller=YES;scroll.autohidesScrollers=YES;scroll.drawsBackground=NO;
    scroll.scrollerStyle=NSScrollerStyleOverlay;
    [body addSubview:scroll];
    SidebarSurface *doc=[[SidebarSurface alloc] initWithFrame:NSMakeRect(0,0,scroll.contentSize.width,748)];
    doc.autoresizingMask=NSViewWidthSizable;
    scroll.documentView=doc;
    self.settingsDocument=doc;
    NSUserDefaults *prefs=[self settingsDefaults111];
    NSColor *ink=NSColor.labelColor,*secondary=NSColor.secondaryLabelColor;
    [doc addSubview:label(DL(@"settings.language111"),15,NSFontWeightSemibold,ink,NSMakeRect(22,17,220,23))];
    [self button:DL(@"keys.settings") action:@selector(showShortcutSettings:)
        frame:NSMakeRect(width-224,12,202,31) parent:doc mask:NSViewMinXMargin];
    [self settingsRowLabel111:DL(@"locale.language") y:49 in:doc];
    self.languagePicker=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(234,48,237,29) pullsDown:NO];
    self.languagePicker.accessibilityLabel=DL(@"locale.language");
    [doc addSubview:self.languagePicker];
    [self fillLanguagePicker:[prefs stringForKey:DLLanguageKey]?:DLActiveID?:@"pl"];
    [self button:DL(@"locale.export") action:@selector(exportLanguageTemplate:) frame:NSMakeRect(22,82,224,29) parent:doc mask:0];
    [self button:DL(@"locale.import") action:@selector(importLanguage:) frame:NSMakeRect(256,82,224,29) parent:doc mask:0];
    self.languageHint=label(DL(@"locale.restart_hint"),11,NSFontWeightRegular,secondary,NSMakeRect(22,114,width-44,20));
    self.languageHint.autoresizingMask=NSViewWidthSizable;
    [doc addSubview:self.languageHint];

    [self settingsSection111:DL(@"settings.listers111") x:22 y:142 in:doc];
    [self settingsRowLabel111:DL(@"ui.lister_sorting") y:177 in:doc];
    self.listerSortPicker=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(234,176,220,29) pullsDown:NO];
    self.listerSortPicker.accessibilityLabel=DL(@"ui.lister_sorting");
    [self.listerSortPicker addItemWithTitle:DL(@"ui.lister_folders_first")];
    [self.listerSortPicker addItemWithTitle:DL(@"ui.lister_folders_mixed")];
    [self.listerSortPicker selectItemAtIndex:[prefs boolForKey:wbMixedSortKey]?1:0];
    [doc addSubview:self.listerSortPicker];
    [self settingsRowLabel111:DL(@"ui.lister_list_font") y:210 in:doc];
    self.listerFontFamilyPicker=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(234,209,width-256,28) pullsDown:NO];
    self.listerFontFamilyPicker.autoresizingMask=NSViewWidthSizable;
    self.listerFontFamilyPicker.accessibilityLabel=DL(@"ui.lister_list_font");
    [self.listerFontFamilyPicker addItemWithTitle:DL(@"ui.lister_system_font")];
    self.listerFontFamilyPicker.lastItem.representedObject=@"";
    NSString *chosenFamily=wbListerFontFamily(prefs);
    for(NSString *family in [NSFontManager.sharedFontManager.availableFontFamilies sortedArrayUsingSelector:@selector(localizedStandardCompare:)]){
        [self.listerFontFamilyPicker addItemWithTitle:family];
        self.listerFontFamilyPicker.lastItem.representedObject=family;
        if([family isEqualToString:chosenFamily])[self.listerFontFamilyPicker selectItem:self.listerFontFamilyPicker.lastItem];
    }
    [doc addSubview:self.listerFontFamilyPicker];
    [self settingsRowLabel111:DL(@"ui.size_width_height") y:244 in:doc];
    self.widthField=[[NSTextField alloc] initWithFrame:NSMakeRect(234,244,68,25)];
    self.heightField=[[NSTextField alloc] initWithFrame:NSMakeRect(328,244,68,25)];
    NSSize size=[self defaultDrawerSize];
    self.widthField.integerValue=size.width>0?size.width:695;
    self.heightField.integerValue=size.height>0?size.height:465;
    self.widthField.accessibilityLabel=DL(@"ui.width");self.heightField.accessibilityLabel=DL(@"ui.height");
    [doc addSubview:self.widthField];[doc addSubview:self.heightField];
    [doc addSubview:label(@"×",13,NSFontWeightMedium,ink,NSMakeRect(309,247,14,20))];
    NSTextField *opens=label(DL(@"ui.open_when_double_clicking_the_desktop_or_pressing_n"),12,NSFontWeightRegular,secondary,
        NSMakeRect(22,277,width-44,22));
    opens.autoresizingMask=NSViewWidthSizable;
    [doc addSubview:opens];
    self.settingsPath=[self defaultDrawerURL].isFileURL?[self defaultDrawerURL].path:nil;
    self.settingsPathLabel=label(@"",13,NSFontWeightRegular,ink,NSMakeRect(22,301,width-44,22));
    self.settingsPathLabel.lineBreakMode=NSLineBreakByTruncatingMiddle;
    self.settingsPathLabel.autoresizingMask=NSViewWidthSizable;
    [doc addSubview:self.settingsPathLabel];[self refreshSettingsPath];
    [self button:DL(@"ui.choose_folder") action:@selector(pickDefaultDrawer:) frame:NSMakeRect(22,329,144,28) parent:doc mask:0];
    [self button:DL(@"ui.mac_drives") action:@selector(resetDefaultDrawer:) frame:NSMakeRect(172,329,150,28) parent:doc mask:0];

    [self settingsSection111:DL(@"settings.layouts111") x:22 y:370 in:doc];
    [self settingsRowLabel111:DL(@"ui.visible_drawers_0_64") y:407 in:doc];
    self.drawerCountField=[self settingsCountField111:DL(@"ui.number_of_visible_drawers") y:407 value:[self drawerCount] in:doc];
    [self settingsRowLabel111:DL(@"task.visible") y:439 in:doc];
    self.taskLayoutCountField=[self settingsCountField111:DL(@"task.visible") y:439 value:[self taskLayoutCount] in:doc];
    self.showStarterLayoutCheck=[NSButton checkboxWithTitle:DL(@"task.show_starter111") target:nil action:NULL];
    self.showStarterLayoutCheck.frame=NSMakeRect(22,471,width-44,22);
    self.showStarterLayoutCheck.autoresizingMask=NSViewWidthSizable;
    self.showStarterLayoutCheck.state=[self showStarterLayoutEnabled]?NSControlStateValueOn:NSControlStateValueOff;
    self.showStarterLayoutCheck.toolTip=DL(@"task.show_starter_hint111");
    [doc addSubview:self.showStarterLayoutCheck];
    self.restoreListersCheck=[NSButton checkboxWithTitle:DL(@"ui.reopen_listers_on_launch") target:nil action:NULL];
    self.restoreListersCheck.frame=NSMakeRect(22,499,width-44,22);
    self.restoreListersCheck.autoresizingMask=NSViewWidthSizable;
    self.restoreListersCheck.state=[prefs boolForKey:wbRestoreListersKey]?NSControlStateValueOn:NSControlStateValueOff;
    self.restoreListersCheck.toolTip=DL(@"ui.restore_lister_folders_positions_and_sizes_from_the_previous_sessi");
    [doc addSubview:self.restoreListersCheck];

    [self settingsSection111:DL(@"settings.gestures111") x:22 y:531 in:doc];
    self.listerActionHintsCheck=[NSButton checkboxWithTitle:DL(@"ui.lister_action_tooltips") target:nil action:NULL];
    self.listerActionHintsCheck.frame=NSMakeRect(22,568,width-44,22);
    self.listerActionHintsCheck.autoresizingMask=NSViewWidthSizable;
    self.listerActionHintsCheck.state=wbListerHintsEnabled(prefs,wbListerActionHintsKey)?NSControlStateValueOn:NSControlStateValueOff;
    [doc addSubview:self.listerActionHintsCheck];
    self.listerDriveHintsCheck=[NSButton checkboxWithTitle:DL(@"ui.lister_drive_tooltips") target:nil action:NULL];
    self.listerDriveHintsCheck.frame=NSMakeRect(22,596,width-44,22);
    self.listerDriveHintsCheck.autoresizingMask=NSViewWidthSizable;
    self.listerDriveHintsCheck.state=wbListerHintsEnabled(prefs,wbListerDriveHintsKey)?NSControlStateValueOn:NSControlStateValueOff;
    [doc addSubview:self.listerDriveHintsCheck];
    [doc addSubview:label(DL(@"ui.drag_spring_delay"),13,NSFontWeightMedium,ink,NSMakeRect(22,627,308,22))];
    self.dragSpringDelayPicker=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(342,623,110,29) pullsDown:NO];
    self.dragSpringDelayPicker.accessibilityLabel=DL(@"ui.drag_spring_delay");
    NSTimeInterval currentDelay=wbDragSpringDelay(prefs);
    for(NSNumber *delay in wbDragSpringDelays()) {
        NSString *seconds=[NSNumberFormatter localizedStringFromNumber:delay numberStyle:NSNumberFormatterDecimalStyle];
        [self.dragSpringDelayPicker addItemWithTitle:[seconds stringByAppendingString:@" s"]];
        self.dragSpringDelayPicker.lastItem.representedObject=delay;
        if(delay.doubleValue==currentDelay)[self.dragSpringDelayPicker selectItem:self.dragSpringDelayPicker.lastItem];
    }
    [doc addSubview:self.dragSpringDelayPicker];

    [self settingsSection111:DL(@"settings.appearance111") x:22 y:663 in:doc];
    NSButton *appearance=[self button:DL(@"settings.appearance_open111") action:@selector(showAppearanceSettings:)
        frame:NSMakeRect(22,698,143,30) parent:doc mask:0];
    appearance.toolTip=DL(@"settings.appearance_hint111");
    NSTextField *hint=label(DL(@"settings.appearance_hint111"),13,NSFontWeightRegular,secondary,NSMakeRect(177,703,width-199,20));
    hint.autoresizingMask=NSViewWidthSizable;
    [doc addSubview:hint];

    NSBox *rule=[[NSBox alloc] initWithFrame:NSMakeRect(0,footer-1,width,1)];
    rule.boxType=NSBoxSeparator;rule.autoresizingMask=NSViewWidthSizable;[body addSubview:rule];
    self.settingsHint=[NSTextField wrappingLabelWithString:@""];
    self.settingsHint.frame=NSMakeRect(22,10,width-235,35);self.settingsHint.font=[NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
    self.settingsHint.textColor=wbThemeColor(WBThemeSettingsError);
    self.settingsHint.autoresizingMask=NSViewWidthSizable;[body addSubview:self.settingsHint];
    NSButton *cancel=[self button:DL(@"ui.cancel") action:@selector(cancelSettings:) frame:NSMakeRect(width-200,13,80,30) parent:body mask:NSViewMinXMargin];
    cancel.keyEquivalent=@"\033";
    NSButton *save=[self button:DL(@"ui.save") action:@selector(saveSettings:) frame:NSMakeRect(width-112,13,90,30) parent:body mask:NSViewMinXMargin];
    save.keyEquivalent=@"\r";
    [self.window beginSheet:sheet completionHandler:^(NSModalResponse result){
        self.settingsPanel=nil;self.settingsDocument=nil;self.listerFontFamilyPicker=nil;self.listerSortPicker=nil;
        self.dragSpringDelayPicker=nil;self.languagePicker=nil;self.languageHint=nil;self.restoreListersCheck=nil;
        self.showStarterLayoutCheck=nil;self.listerActionHintsCheck=nil;self.listerDriveHintsCheck=nil;
        self.drawerCountField=nil;self.taskLayoutCountField=nil;self.widthField=nil;self.heightField=nil;
        self.settingsPathLabel=nil;self.settingsHint=nil;
    }];
}

