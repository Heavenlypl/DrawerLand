#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define OK(c,m) do {if(!(c)){fprintf(stderr,"%s at %d\n",m,__LINE__);return 1;}}while(0)
static void spin(void){[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.05]];}
int main(void){
 @autoreleasepool {
    DLStart(@"pl");
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    folderCache=[NSCache new]; wbRecentPaths=[NSMutableOrderedSet orderedSet]; wbMountedShares=@{};
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    for(NSString *k in @[wbListerIconSizeKey,wbListerFontFamilyKey,wbListerFontSizeKey])[ud removeObjectForKey:k];
    WorkbenchApp *app=[WorkbenchApp new]; app.drawers=[NSMutableArray array];
    WBWindow *win=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,1330,820) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    app.window=win; app.desktop=[[DesktopSurface alloc] initWithFrame:win.contentView.bounds]; win.contentView=app.desktop;
    Desk *icon=[Desk new],*simple=[Desk new],*detail=[Desk new];
    CGFloat x=10;
    for(Desk *d in @[icon,simple,detail]){
        d.smoke=YES; d.window=win;
        [d buildIn:app.desktop frame:NSMakeRect(x,10,530,430)]; x+=35;
        d.items=@[@{@"name":@"Example.txt",@"url":[NSURL fileURLWithPath:@"/tmp/szuf-lister-fixture-name.txt"],@"size":@500}];
        [d.table reloadData]; [d.table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
        [app.drawers addObject:d];
    }
    [icon.viewModeButton performClick:nil]; [icon.viewModeButton performClick:nil];
    [simple.viewModeButton performClick:nil];
    [app.desktop layoutSubtreeIfNeeded]; spin();
    NSCollectionViewFlowLayout *layout=(id)icon.iconGrid.collectionViewLayout;
    OK(NSEqualSizes(layout.itemSize,wbIconTileSize(68)) && simple.table.rowHeight==24 && detail.table.rowHeight==24,"defaults");
    OK([[simple.table tableColumnWithIdentifier:@"date"] isHidden] && ![[detail.table tableColumnWithIdentifier:@"date"] isHidden],"both list modes");
    [win makeKeyAndOrderFront:nil]; spin();
    NSPoint pos=[detail.viewModeButton convertPoint:NSMakePoint(5,5) toView:nil];
    NSEvent *rightClick=[NSEvent mouseEventWithType:NSEventTypeRightMouseDown location:pos modifierFlags:0
        timestamp:0 windowNumber:win.windowNumber context:nil eventNumber:11 clickCount:1 pressure:1];
    [detail.viewModeButton rightMouseDown:rightClick];
    NSSlider *slider=detail.listerSizeSlider;
    OK(detail.listingMode==WBListingDetails && detail.listerSizePopover.shown && slider.isContinuous &&
       slider.integerValue==13 && slider.minValue==10 && slider.maxValue==24 &&
       [detail.listerSizeValue.stringValue isEqualToString:@"13 pkt"],"RMB directly opens current list slider");
    slider.integerValue=20; [slider sendAction:slider.action to:slider.target];
    OK([detail.listerSizeValue.stringValue isEqualToString:@"20 pkt"] &&
       detail.listNameFont.pointSize==20 && simple.listNameFont.pointSize==20 &&
       wbListerFontSize(ud)==20 && wbListerIconSize(ud)==68,"list size changes immediately across all lists");
    [detail.viewModeButton performClick:nil];
    OK(detail.listingMode==WBListingSimple && detail.listerSizePopover.shown &&
       slider.integerValue==20 && !detail.listerSizeValue.hidden,"LMB opens current size after switching to Simple");
    [detail.viewModeButton performClick:nil];
    OK(detail.listingMode==WBListingIcons && detail.listerSizePopover.shown &&
       slider.integerValue==68 && slider.minValue==40 && slider.maxValue==112 &&
       detail.listerSizeValue.hidden && !detail.listerSizeValue.stringValue.length,"switch to Icons, no numeric label");
    slider.integerValue=100; [slider sendAction:slider.action to:slider.target]; spin();
    OK(wbListerIconSize(ud)==100 && wbListerFontSize(ud)==20 &&
       NSEqualSizes(layout.itemSize,wbIconTileSize(100)) && icon.iconGrid.selectionIndexPaths.count==1,"global live icon size preserves selection");
    [detail.listerSizePopover close];
    [detail.viewModeButton rightMouseDown:rightClick];
    OK(detail.listingMode==WBListingIcons && detail.listerSizePopover.shown && slider.integerValue==100 &&
       detail.listerSizeValue.hidden,"RMB reopens remembered value without mode change");
    [detail.viewModeButton performClick:nil];
    OK(detail.listingMode==WBListingDetails && slider.integerValue==20 && !detail.listerSizeValue.hidden &&
       [detail.listerSizeValue.stringValue isEqualToString:@"20 pkt"],"back to Details recovers different size");
    [detail.listerSizePopover close];
    [app showSettings:nil];
    [app.listerFontFamilyPicker selectItemWithTitle:@"Menlo"]; OK([app.listerFontFamilyPicker.titleOfSelectedItem isEqualToString:@"Menlo"],"Menlo exists");
    NSButton *save=nil;
    for(NSView *view in app.settingsPanel.contentView.subviews){
        if([view isKindOfClass:NSButton.class] && ((NSButton *)view).action==@selector(saveSettings:))save=(NSButton *)view;
        OK(![view isKindOfClass:NSSlider.class] &&
           ![view.accessibilityLabel isEqualToString:DL(@"ui.lister_list_font_size")],"Settings no longer has size controls");
    }
    OK(save!=nil,"native save button"); [save performClick:nil]; spin();
    OK(!win.attachedSheet && wbListerIconSize(ud)==100 && wbListerFontSize(ud)==20 &&
       [wbListerFontFamily(ud) isEqualToString:@"Menlo"],"Save persists font family without touching sizes");
    WBIconTile *tile=(WBIconTile *)[icon.iconGrid itemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
    OK(tile && NSWidth(tile.picture.frame)==100 && tile.nameField.font.pointSize==13,"icon caption not resized by list setting");
    for(Desk *d in @[simple,detail]){
        NSTableCellView *view=(id)[d tableView:d.table viewForTableColumn:d.table.tableColumns[0] row:0];
        OK([view.textField.font.familyName isEqualToString:@"Menlo"] && view.textField.font.pointSize==20 &&
           d.table.rowHeight>24 && d.table.selectedRow==0,"both list modes use the selected face and size");
    }
    [win orderOut:nil];
    puts("PASS native contextual LMB/RMB sizing, remembered mode-specific values, live global changes, independent Settings font family");
    return 0;
 }
}
