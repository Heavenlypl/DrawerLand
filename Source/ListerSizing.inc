// Contextual, live size controls. Preferences are shared across listers, but
// list text and Icon mode maintain independent values.
-(void)configureListerSizePopover {
    if(!self.listerSizeSlider)return;
    BOOL icons=self.listingMode==WBListingIcons;
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    NSString *title=DL(icons?@"ui.lister_icon_size":@"ui.lister_list_font_size");
    NSInteger size=icons?wbListerIconSize(ud):wbListerFontSize(ud);
    self.listerSizeTitle.stringValue=title;
    self.listerSizeSlider.accessibilityLabel=title;
    self.listerSizeSlider.minValue=icons?wbListerIconMin:wbListerFontMin;
    self.listerSizeSlider.maxValue=icons?wbListerIconMax:wbListerFontMax;
    self.listerSizeSlider.integerValue=size;
    self.listerSizeValue.hidden=icons;
    self.listerSizeValue.stringValue=icons?@"":[NSString localizedStringWithFormat:DL(@"ui.lister_points"),(long)size];
    self.listerSizeSlider.frame=NSMakeRect(12,9,icons?224:167,26);
}
-(void)listerSizePreferenceDidChange:(NSNotification *)note {
    if(!self.pane.superview)return;
    BOOL icons=[note.userInfo[@"icons"] boolValue];
    if(icons)[self applyListerIconSize]; else [self applyListerTextStyle];
    if(note.object!=self && self.listerSizePopover.shown && icons==(self.listingMode==WBListingIcons))
        [self configureListerSizePopover];
}
-(void)changeListerSize:(NSSlider *)slider {
    if(slider!=self.listerSizeSlider || !self.pane.superview)return;
    BOOL icons=self.listingMode==WBListingIcons;
    NSInteger n=(NSInteger)lround(slider.doubleValue);
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    NSInteger previous=icons?wbListerIconSize(ud):wbListerFontSize(ud);
    n=icons?wbClampIconSize(n):MAX(wbListerFontMin,MIN(wbListerFontMax,n));
    self.listerSizeValue.stringValue=icons?@"":[NSString localizedStringWithFormat:DL(@"ui.lister_points"),(long)n];
    if(n==previous)return;
    [ud setInteger:n forKey:icons?wbListerIconSizeKey:wbListerFontSizeKey];
    [NSNotificationCenter.defaultCenter postNotificationName:wbListerSizePreferenceNotification
        object:self userInfo:@{@"icons":@(icons)}];
}
-(void)showListerSizePopover:(id)sender {
    NSView *anchor=self.viewModeButton;
    if(!anchor.window.visible || !self.pane.superview)return;
    [self.viewModeButton clearHover];
    if(!self.listerSizePopover){
        NSViewController *vc=[NSViewController new];
        NSView *body=[[NSView alloc] initWithFrame:NSMakeRect(0,0,248,62)];
        vc.view=body;
        self.listerSizeTitle=label(@"",13,NSFontWeightSemibold,NSColor.labelColor,NSMakeRect(12,36,224,19));
        self.listerSizeValue=label(@"",13,NSFontWeightMedium,NSColor.labelColor,NSMakeRect(181,11,55,19));
        self.listerSizeValue.alignment=NSTextAlignmentRight;
        self.listerSizeSlider=[NSSlider sliderWithValue:0 minValue:0 maxValue:1 target:self action:@selector(changeListerSize:)];
        self.listerSizeSlider.continuous=YES;
        [body addSubview:self.listerSizeTitle]; [body addSubview:self.listerSizeSlider]; [body addSubview:self.listerSizeValue];
        NSPopover *pop=[NSPopover new]; pop.contentViewController=vc; pop.contentSize=body.frame.size;
        pop.behavior=NSPopoverBehaviorSemitransient; pop.animates=NO;
        self.listerSizePopover=pop;
    }
    [self configureListerSizePopover];
    if(!self.listerSizePopover.shown)
        [self.listerSizePopover showRelativeToRect:anchor.bounds ofView:anchor preferredEdge:NSRectEdgeMinY];
}
