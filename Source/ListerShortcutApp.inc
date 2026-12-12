-(BOOL)isShortcutEditingText {
    NSResponder *responder=self.window.firstResponder;
    return [responder isKindOfClass:NSText.class] || [responder isKindOfClass:NSTextField.class];
}
-(BOOL)canUseShortcut:(NSString *)identifier {
    if(!identifier.length || self.window.attachedSheet || [self isShortcutEditingText])return NO;
    if([identifier isEqual:@"pair"] || [identifier isEqual:@"three"])return YES;
    Desk *desk=self.active;
    if(!desk || !desk.pane.superview)return NO;
    if([identifier isEqual:@"rename"])return [desk canRenameSelection];
    if([identifier isEqual:@"parent"])return desk.upButton.enabled;
    if([identifier isEqual:@"newFolder"])return [desk canCreateNewFolder];
    if([identifier isEqual:@"enter"])return [desk contextOpenEntry]!=nil;
    if([identifier isEqual:@"duplicate"] || [identifier isEqual:@"targets"])return desk.selectedFileURLs.count>0 && !desk.transferJob;
    if([identifier isEqual:@"moveHere"])return desk.directory.isFileURL && !desk.transferJob && fileURLs(NSPasteboard.generalPasteboard).count;
    if([identifier isEqual:@"hidden"])return [self respondsToSelector:NSSelectorFromString(@"toggleHiddenFromMenu:")];
    return YES;
}
-(BOOL)runShortcut:(NSString *)identifier {
    if(![self canUseShortcut:identifier])return NO;
    Desk *desk=self.active;
    if([identifier isEqual:@"rename"])[desk renameSelected:nil];
    else if([identifier isEqual:@"duplicate"])[desk duplicateSelected:nil];
    else if([identifier isEqual:@"moveHere"])[desk moveClipboardHere:nil];
    else if([identifier isEqual:@"newFolder"])[desk showNewFolderPrompt:nil];
    else if([identifier isEqual:@"targets"])[desk copyFromRole:nil];
    else if([identifier isEqual:@"parent"])[desk goUp:nil];
    else if([identifier isEqual:@"enter"])[desk openCurrent:nil];
    else if([identifier isEqual:@"folder"])[desk focusPath:nil];
    else if([identifier isEqual:@"downloads"]){
        NSURL *download=[NSFileManager.defaultManager URLsForDirectory:NSDownloadsDirectory inDomains:NSUserDomainMask].firstObject;
        if(!download){NSBeep();return YES;}
        [desk navigate:download remember:YES completion:nil];
    }
    else if([identifier isEqual:@"refresh"])[desk reload:nil];
    else if([identifier isEqual:@"hidden"])[NSApp sendAction:NSSelectorFromString(@"toggleHiddenFromMenu:") to:self from:self];
    else if([identifier isEqual:@"mode"])[desk cycleListingMode:nil];
    else if([identifier isEqual:@"role"])[desk toggleRole:nil];
    else if([identifier isEqual:@"pair"])[self togglePair:nil];
    else if([identifier isEqual:@"three"])[self openThreeListers:nil];
    else return NO;
    return YES;
}
-(BOOL)dispatchShortcutEvent:(NSEvent *)event {
    if(self.window.attachedSheet || [self isShortcutEditingText])return NO;
    NSResponder *responder=self.window.firstResponder;
    if(event.keyCode==48 && (responder==self.active.table || responder==self.active.iconGrid) &&
       [self.active handleFindKey:event])return YES;
    NSString *identifier=wbShortcutChoice(event,wbShortcutStored());
    if(!identifier)return NO;
    if(!wbShortcutModifiers(event.modifierFlags) && responder!=self.active.table && responder!=self.active.iconGrid)return NO;
    if(!event.isARepeat && ![self runShortcut:identifier])NSBeep();
    return YES;
}
-(void)shortcutRequestsMenu:(NSMenuItem *)item {[self runShortcut:item.representedObject];}
-(NSMenuItem *)addShortcutAction:(NSString *)identifier toMenu:(NSMenu *)menu {
    NSArray *item=wbShortcutMatch(identifier);
    NSMenuItem *entry=[menu addItemWithTitle:DL(item[2]) action:@selector(shortcutRequestsMenu:) keyEquivalent:@""];
    entry.target=self; entry.representedObject=identifier;
    return entry;
}
-(void)addShortcutEntriesToView:(NSMenu *)viewMenu edit:(NSMenu *)edit {
    [self addShortcutAction:@"rename" toMenu:edit];
    [self addShortcutAction:@"duplicate" toMenu:edit];
    [self addShortcutAction:@"moveHere" toMenu:edit];
    [self addShortcutAction:@"targets" toMenu:edit];
    [self addShortcutAction:@"hidden" toMenu:viewMenu];
    [self addShortcutAction:@"mode" toMenu:viewMenu];
    NSMenuItem *entry=[viewMenu addItemWithTitle:DL(@"keys.cheat") action:NULL keyEquivalent:@""];
    entry.submenu=[[NSMenu alloc] initWithTitle:DL(@"keys.cheat")];
    NSArray *labels=@[@"keys.cheat_show",@"keys.cheat_left",@"keys.cheat_right"];
    for(NSInteger i=0;i<3;i++){
        NSMenuItem *choice=[entry.submenu addItemWithTitle:DL(labels[i]) action:@selector(changeShortcutCheat:) keyEquivalent:@""];
        choice.target=self; choice.tag=i;
    }
    self.shortcutCheatMenu=entry.submenu;
}
-(void)layoutShortcutCheat {
    if(!self.shortcutCheat.superview)return;
    BOOL right=[NSUserDefaults.standardUserDefaults boolForKey:@"WBKeyCheatRight"];
    CGFloat left=MAX(192,NSMaxX(self.sidebarScroll.frame)+11);
    CGFloat ceiling=NSHeight(self.desktop.bounds)-51, bottom=[self safeDesktopBottom]+5;
    CGFloat end=NSWidth(self.desktop.bounds)-wbListerRightReserve(self.desktop)-10;
    WBStatusView *status=self.volumeStatus;
    if(status && !status.hidden){
        if([[self displayPreferences][@"systemLeft"] boolValue])left=MAX(left,NSMaxX(status.frame)+8);
        else end=MIN(end,NSMinX(status.frame)+[status leftEdgeOfStatusContent]-12);
    }
    CGFloat width=MIN(ceil(235*1.5),end-left),height=MIN(630,ceiling-bottom);
    self.shortcutCheat.hidden=(width<120 || height<64);
    if(self.shortcutCheat.hidden)return;
    CGFloat x=right?end-width:left;
    self.shortcutCheat.frame=NSMakeRect(x,ceiling-height,width,height);
    NSTextView *content=(NSTextView *)self.shortcutCheat.documentView;
    if(content){
        NSSize old=content.frame.size; old.width=self.shortcutCheat.contentSize.width; content.frameSize=old;
        [content.layoutManager ensureLayoutForTextContainer:content.textContainer];
        old.height=MAX(self.shortcutCheat.contentSize.height,ceil(NSHeight([content.layoutManager usedRectForTextContainer:content.textContainer]))+10);
        content.frameSize=old;
        self.shortcutCheat.hasVerticalScroller=(old.height>self.shortcutCheat.contentSize.height+.5);
    }
}
-(void)updateShortcutCheat {
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    BOOL enabled=[defaults boolForKey:@"WBKeyCheatVisible"],right=[defaults boolForKey:@"WBKeyCheatRight"];
    [self.shortcutCheatMenu itemAtIndex:0].state=enabled?NSControlStateValueOn:NSControlStateValueOff;
    [self.shortcutCheatMenu itemAtIndex:1].state=right?NSControlStateValueOff:NSControlStateValueOn;
    [self.shortcutCheatMenu itemAtIndex:2].state=right?NSControlStateValueOn:NSControlStateValueOff;
    if(!self.desktop)return;
    if(!enabled){[self.shortcutCheat removeFromSuperview];self.shortcutCheat=nil;return;}
    if(!self.shortcutCheat){
        NSScrollView *panel=[[WBShortcutOverlay alloc] initWithFrame:NSZeroRect];
        panel.borderType=NSNoBorder; panel.drawsBackground=NO;
        panel.scrollerStyle=NSScrollerStyleOverlay; panel.autohidesScrollers=YES;
        [panel setAccessibilityLabel:DL(@"keys.cheat")];
        self.shortcutCheat=panel;
        NSView *backmostLister=nil;
        for(NSView *view in self.desktop.subviews)if([view isKindOfClass:DrawerPane.class]){backmostLister=view;break;}
        if(backmostLister)[self.desktop addSubview:panel positioned:NSWindowBelow relativeTo:backmostLister];
        else [self.desktop addSubview:panel];
    }
    NSDictionary *stored=wbShortcutStored();
    NSMutableAttributedString *lines=[NSMutableAttributedString new];
    NSMutableParagraphStyle *head=[NSMutableParagraphStyle new],*row=[NSMutableParagraphStyle new];
    head.paragraphSpacingBefore=0; head.paragraphSpacing=3;row.paragraphSpacing=1;
    NSFont *captionFont=WBDesktopReadoutFont(WBDesktopReadoutBody,NSFontWeightMedium);
    NSDictionary *captionMetrics=@{NSFontAttributeName:captionFont};
    CGFloat tab=0;
    for(NSArray *item in wbShortcutCatalog()){
        NSArray *binding=wbShortcutBinding(item,stored);
        if([binding[0] length])tab=MAX(tab,[wbShortcutCaption(binding) sizeWithAttributes:captionMetrics].width);
    }
    for(NSString *fixed in @[@"⌘I",@"⌘⌫",wbShortcutCaption(@[@" ",@0])])
        tab=MAX(tab,[fixed sizeWithAttributes:captionMetrics].width);
    tab=ceil(tab)+14;
    row.tabStops=@[[[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentLeft location:tab options:@{}]];
    row.headIndent=tab; // Wrapped descriptions stay in the same column.
    void (^append)(NSString *,NSString *)=^(NSString *value,NSString *shortcut){
        BOOL heading=shortcut==nil;
        NSDictionary *style=@{NSFontAttributeName:WBDesktopReadoutFont(heading?WBDesktopReadoutHeading:WBDesktopReadoutBody,
            heading?NSFontWeightSemibold:NSFontWeightRegular),
            NSForegroundColorAttributeName:wbThemeColor(WBThemeChartInk),
            NSParagraphStyleAttributeName:heading?head:row};
        if(shortcut){
            NSMutableDictionary *keyStyle=[style mutableCopy];
            keyStyle[NSFontAttributeName]=captionFont;
            keyStyle[NSForegroundColorAttributeName]=wbThemeColor(WBThemeAccent);
            [lines appendAttributedString:[[NSAttributedString alloc] initWithString:[shortcut stringByAppendingString:@"\t"] attributes:keyStyle]];
        }
        [lines appendAttributedString:[[NSAttributedString alloc] initWithString:[(heading?WBDesktopReadoutHeadingText(value):value) stringByAppendingString:@"\n"] attributes:style]];
    };
    append(DL(@"keys.cheat"),nil);
    NSString *section=nil;
    for(NSArray *item in wbShortcutCatalog()){
        NSArray *binding=wbShortcutBinding(item,stored);
        if(![binding[0] length])continue;
        if(![section isEqual:item[1]]){section=item[1];append(@"",nil);append(DL(section),nil);}
        append(DL(item[2]),wbShortcutCaption(binding));
    }
    append(@"",nil);append(DL(@"keys.builtins"),nil);
    append(DL(@"ui.get_info"),@"⌘I");
    append(DL(@"ui.delete"),@"⌘⌫");
    append(DL(@"ui.quick_look"),wbShortcutCaption(@[@" ",@0]));
    NSTextView *content=[[NSTextView alloc] initWithFrame:NSMakeRect(0,0,353,630)];
    content.textContainerInset=NSMakeSize(1,2);content.drawsBackground=NO;
    content.textContainer.widthTracksTextView=YES;content.textContainer.heightTracksTextView=NO;
    content.textContainer.containerSize=NSMakeSize(353,CGFLOAT_MAX);
    content.textContainer.lineFragmentPadding=2;
    content.editable=NO;content.selectable=NO;content.verticallyResizable=YES;
    [content.textStorage setAttributedString:lines];
    self.shortcutCheat.documentView=content;
    [self layoutShortcutCheat];
}
-(void)changeShortcutCheat:(NSMenuItem *)item {
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    if(!item.tag)[d setBool:![d boolForKey:@"WBKeyCheatVisible"] forKey:@"WBKeyCheatVisible"];
    else{[d setBool:item.tag==2 forKey:@"WBKeyCheatRight"];[d setBool:YES forKey:@"WBKeyCheatVisible"];}
    [self updateShortcutCheat];
}
-(void)showShortcutSettings:(id)sender {
    if(!self.settingsPanel || self.settingsPanel.attachedSheet)return;
    WBShortcutSheet *sheet=[[WBShortcutSheet alloc] initWithContentRect:NSMakeRect(0,0,580,545)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    sheet.title=DL(@"keys.settings");NSView *base=sheet.contentView;
    NSTextField *hint=label(DL(@"keys.instructions"),12,NSFontWeightMedium,wbThemeColor(WBThemeInk),NSMakeRect(16,12,298,55));
    hint.cell.wraps=YES;hint.lineBreakMode=NSLineBreakByWordWrapping;
    [base addSubview:hint];
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(16,73,548,456)];
    scroll.borderType=NSBezelBorder;scroll.hasVerticalScroller=YES;scroll.autohidesScrollers=YES;
    [base addSubview:scroll];
    NSArray *catalog=wbShortcutCatalog();
    NSMutableDictionary *draft=[wbShortcutStored() mutableCopy];
    NSMapTable<NSString *,NSButton *> *buttons=[NSMapTable strongToWeakObjectsMapTable];
    NSView *body=[[NSView alloc] initWithFrame:NSMakeRect(0,0,525,32*catalog.count+125)];
    scroll.documentView=body;
    void (^update)(void)=^{
        for(NSArray *row in catalog){NSButton *button=[buttons objectForKey:row[0]];button.title=wbShortcutCaption(wbShortcutBinding(row,draft));}
    };
    __weak WBShortcutSheet *weakSheet=sheet;
    __weak WorkbenchApp *owner=self;
    __block NSString *recordingID=nil;
    NSString *section=nil; CGFloat y=NSHeight(body.bounds)-35;
    for(NSArray *item in catalog){
        if(![item[1] isEqual:section]){
            section=item[1];[body addSubview:label(DL(section),14,NSFontWeightSemibold,wbThemeColor(WBThemeInk),NSMakeRect(11,y,490,24))];y-=29;
        }
        [body addSubview:label(DL(item[2]),12,NSFontWeightRegular,wbThemeColor(WBThemeInk),NSMakeRect(13,y,340,23))];
        NSString *identifier=item[0];
        WBShortcutButton *capture=[WBShortcutButton shortcutButton:@""];
        capture.frame=NSMakeRect(351,y-2,91,27);capture.accessibilityLabel=DL(item[2]);
        capture.customAction=^{
            WBShortcutSheet *active=weakSheet;if(!active)return;
            recordingID=identifier;
            update();((NSButton *)[buttons objectForKey:identifier]).title=DL(@"keys.recording");
            hint.stringValue=DL(@"keys.press");
            active.recording=^BOOL(NSEvent *event){
                if(event.keyCode==53){recordingID=nil;weakSheet.recording=nil;hint.stringValue=DL(@"keys.instructions");update();return YES;}
                if(event.isARepeat)return YES;
                NSArray *value=wbShortcutEvent(event);
                if(!value){hint.stringValue=DL(@"keys.invalid");return YES;}
                unichar c=[value[0] characterAtIndex:0];
                if([value[1] unsignedIntegerValue]==0 && c!=NSDeleteCharacter && c!='\r' && !(c>=NSF1FunctionKey && c<=NSF35FunctionKey)){
                    hint.stringValue=DL(@"keys.use_modifier");return YES;
                }
                NSString *conflict=wbShortcutConflictInMenu(NSApp.mainMenu,value);
                if([value isEqual:@[wbKeyToken(NSDeleteCharacter),@(NSEventModifierFlagCommand)]] ||
                   [value isEqual:@[wbKeyToken(NSDeleteFunctionKey),@0]])conflict=DL(@"ui.delete");
                if([value isEqual:@[@" ",@0]])conflict=DL(@"ui.quick_look");
                for(NSArray *other in catalog)
                    if(![other[0] isEqual:identifier] && [wbShortcutBinding(other,draft) isEqual:value]){conflict=DL(other[2]);break;}
                if(conflict.length){hint.stringValue=[NSString stringWithFormat:DL(@"keys.conflict"),conflict];return YES;}
                draft[identifier]=value;recordingID=nil;weakSheet.recording=nil;hint.stringValue=DL(@"keys.instructions");update();return YES;
            };
        };
        [buttons setObject:capture forKey:identifier];[body addSubview:capture];
        WBShortcutButton *clear=[WBShortcutButton shortcutButton:DL(@"keys.clear")];
        clear.frame=NSMakeRect(445,y-2,76,27);
        clear.customAction=^{
            recordingID=nil;weakSheet.recording=nil;
            draft[identifier]=@[@"",@0];hint.stringValue=DL(@"keys.instructions");update();
        };
        [body addSubview:clear];y-=32;
    }
    update();[scroll.contentView scrollToPoint:NSMakePoint(0,MAX(0,NSHeight(body.bounds)-NSHeight(scroll.contentView.bounds)))];
    NSArray *titles=@[@"keys.reset",@"ui.cancel",@"ui.save"];
    for(NSInteger i=0;i<3;i++){
        CGFloat width=i==0?123:59; CGFloat x=i==0?309:i==1?436:499;
        WBShortcutButton *button=[WBShortcutButton shortcutButton:DL(titles[i])];
        button.frame=NSMakeRect(x,18,width,31);
        button.customAction=^{
            recordingID=nil;weakSheet.recording=nil;
            if(i==0){[draft removeAllObjects];update();hint.stringValue=DL(@"keys.instructions");return;}
            if(i==2){[NSUserDefaults.standardUserDefaults setObject:draft forKey:wbShortcutDefaultsKey];[owner updateShortcutCheat];}
            [owner.settingsPanel endSheet:weakSheet returnCode:i==2?NSModalResponseOK:NSModalResponseCancel];
        };
        [base addSubview:button];
    }
    [self.settingsPanel beginSheet:sheet completionHandler:^(__unused NSModalResponse result){weakSheet.recording=nil;}];
}

