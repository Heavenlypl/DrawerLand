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
    [app showSettings:nil];
    NSSlider *slider=app.listerIconSizeSlider;
    OK(slider.integerValue==68 && slider.minValue==40 && slider.maxValue==112,"native settings slider has range");
    [app.listerFontFamilyPicker selectItemWithTitle:@"Menlo"]; OK([app.listerFontFamilyPicker.titleOfSelectedItem isEqualToString:@"Menlo"],"Menlo exists");
    [app.listerFontSizePicker selectItemWithTitle:@"20 pt"];
    slider.integerValue=100; [slider sendAction:slider.action to:slider.target];
    OK([app.listerIconSizeValue.stringValue isEqualToString:@"100 pt"],"live slider label");
    NSButton *save=nil;
    for(NSView *view in app.settingsPanel.contentView.subviews)
        if([view isKindOfClass:NSButton.class] && ((NSButton *)view).action==@selector(saveSettings:))save=(NSButton *)view;
    OK(save!=nil,"native save button"); [save performClick:nil]; spin();
    OK(!win.attachedSheet && wbListerIconSize(ud)==100 && wbListerFontSize(ud)==20 &&
       [wbListerFontFamily(ud) isEqualToString:@"Menlo"],"Save persists both settings");
    OK(NSEqualSizes(layout.itemSize,wbIconTileSize(100)) && icon.iconGrid.selectionIndexPaths.count==1,"open icon grid resizes and keeps selection");
    WBIconTile *tile=(WBIconTile *)[icon.iconGrid itemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
    OK(tile && NSWidth(tile.picture.frame)==100 && tile.nameField.font.pointSize==13,"icon caption not resized by list setting");
    for(Desk *d in @[simple,detail]){
        NSTableCellView *view=(id)[d tableView:d.table viewForTableColumn:d.table.tableColumns[0] row:0];
        OK([view.textField.font.familyName isEqualToString:@"Menlo"] && view.textField.font.pointSize==20 &&
           d.table.rowHeight>24 && d.table.selectedRow==0,"both list modes use the selected face and size");
    }
    [app showSettings:nil];
    OK(app.listerIconSizeSlider.integerValue==100 &&
       [app.listerFontSizePicker.selectedItem.representedObject integerValue]==20 &&
       [app.listerFontFamilyPicker.selectedItem.representedObject isEqualToString:@"Menlo"],"reopening Settings recalls both");
    app.listerIconSizeSlider.integerValue=40; [app.listerFontSizePicker selectItemWithTitle:@"10 pt"];
    [app cancelSettings:nil]; spin();
    OK(wbListerIconSize(ud)==100 && wbListerFontSize(ud)==20,"cancel doesn't commit");
    puts("PASS native Settings: icon slider, list family and size, settings persistence, separate appearances, selection and cancel");
    return 0;
 }
}
