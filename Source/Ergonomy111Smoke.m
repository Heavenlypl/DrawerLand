
#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define R(x) do { if(!(x)){fprintf(stderr,"FAIL Ergonomy111 %d: %s\n",__LINE__,#x);return 1;} } while(0)

@interface ErgonomyFixture111 : WorkbenchApp
@property NSUserDefaults *fixture;
@property NSURL *folder;
@end
@implementation ErgonomyFixture111
-(NSUserDefaults *)displaySettingsDefaults { return self.fixture; }
-(NSUserDefaults *)taskLayoutDefaults { return self.fixture; }
-(NSUserDefaults *)settingsDefaults111 { return self.fixture; }
-(NSURL *)defaultDrawerURL { return self.folder; }
@end
static BOOL act(NSMenuItem *n){return n && [NSApp sendAction:n.action to:n.target from:n];}
static BOOL childOf(NSView *view,NSView *ancestor){
    for(NSView *v=view;v;v=v.superview)if(v==ancestor)return YES;
    return NO;
}
static NSButton *button(NSView *view,SEL sel){
    for(NSView *v in view.subviews)if([v isKindOfClass:NSButton.class] && ((NSButton *)v).action==sel)return (NSButton *)v;
    return nil;
}
static BOOL labelFits(NSView *doc,NSString *string) {
    for(NSView *v in doc.subviews)if([v isKindOfClass:NSTextField.class] && [((NSTextField *)v).stringValue isEqual:string])
        return NSWidth(v.frame)+.5>=((NSTextField *)v).cell.cellSize.width;
    return NO;
}
int main(int argc,char **argv){
 @autoreleasepool {
    if(argc!=3)return 2;
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    NSString *language=@(argv[1]);DLStart(language);
    BOOL pl=[language isEqual:@"pl"];
    wbListQueue=[NSOperationQueue new];wbListQueue.maxConcurrentOperationCount=3;
    folderCache=[NSCache new]; wbRecentPaths=[NSMutableOrderedSet orderedSet]; wbMountedShares=@{};
    sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    NSString *suite=[@"fixture.drawerland.ergonomy111." stringByAppendingString:NSUUID.UUID.UUIDString];
    ErgonomyFixture111 *a=[ErgonomyFixture111 new];
    a.fixture=[[NSUserDefaults alloc] initWithSuiteName:suite];
    a.folder=[NSURL fileURLWithPath:@(argv[2]) isDirectory:YES];
    [a.fixture setObject:@{@"autoHide":@NO,@"showSystem":@NO,@"systemLeft":@YES,@"wallpaperOpacity":@.44} forKey:wbDisplayKey];
    [a.fixture setInteger:7 forKey:@"VisibleDrawers"];[a.fixture setInteger:4 forKey:wbTaskLayoutCountKey];
    [a.fixture setObject:language forKey:DLLanguageKey];
    a.drawers=[NSMutableArray new];
    a.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,920,516)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    DesktopSurface *desktop=[[DesktopSurface alloc] initWithFrame:a.window.contentView.bounds];
    a.window.contentView=a.desktop=desktop;
    a.sidebarScroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(0,9,179,446)];
    a.sidebar=[[WBPinnedShelf alloc] initWithFrame:NSMakeRect(0,0,176,1)];a.sidebarScroll.documentView=a.sidebar;
    [desktop addSubview:a.sidebarScroll];
    a.dockScroll=[NSScrollView new];
    a.dock=[[SidebarSurface alloc] initWithFrame:NSMakeRect(0,0,154,400)];
    a.dockScroll.documentView=a.dock;[desktop addSubview:a.dockScroll];
    WBStatusView *sys=[[WBStatusView alloc] initWithFrame:NSZeroRect];
    a.volumeStatus=sys;[desktop addSubview:sys];
    NSMenu *edit=[[NSMenu alloc] initWithTitle:@"Edit"],*view=[[NSMenu alloc] initWithTitle:@"View"];
    [a addShortcutEntriesToView:view edit:edit];[a addSystemMenu111:view];
    [a configureDisplay];
    NSControlStateValue cheat=[a.shortcutCheatMenu itemAtIndex:0].state;
    R(sys.hidden && [a.systemPanelMenu itemAtIndex:1].state==NSControlStateValueOn);
    R(act([a.systemPanelMenu itemAtIndex:2]) && sys.hidden);
    R(act([a.systemPanelMenu itemAtIndex:0]) && !sys.hidden);
    CGFloat rightWidth=NSWidth(sys.frame);
    R(act([a.systemPanelMenu itemAtIndex:1]) && NSWidth(sys.frame)<rightWidth);
    R(act([a.systemPanelMenu itemAtIndex:0]) && sys.hidden);
    R([a.shortcutCheatMenu itemAtIndex:0].state==cheat && [a.displayPreferences[@"wallpaperOpacity"] doubleValue]==.44);
    R([a.dockPinCheck.title isEqual:(pl?@"Pasek nad oknami":@"Bar Above Windows")]);
    R(wbListerRightReserve(a.desktop)==dockReserve);
    R(act([a.systemPanelMenu itemAtIndex:2]));
    R(([a.displayPreferences[@"showSystem"] boolValue]==NO && [a.displayPreferences[@"systemLeft"] boolValue]==NO));

    DrawerPane *single=[[DrawerPane alloc] initWithFrame:NSMakeRect(184,9,520,320)];
    [desktop addSubview:single];
    NSRect probe=NSOffsetRect(single.frame,600,0);
    WBMagneticDrag *drag=[WBMagneticDrag new];
    NSRect oldLimit=wbDragMagneticFrame(probe,single,drag);
    single.frame=oldLimit;[single constrain];
    R(NSMaxX(single.frame)==920-dockReserve);
    [a.dockAutoHideCheck performClick:nil];
    R([a.displayPreferences[@"autoHide"] boolValue] && wbListerRightReserve(a.desktop)==wbProgramOverlayGutter);
    R(a.dockContainer.superview==desktop && !a.dockContainer.hidden);
    drag=[WBMagneticDrag new];
    single.frame=wbDragMagneticFrame(probe,single,drag);[single constrain];
    R(NSMaxX(single.frame)==920-wbProgramOverlayGutter);
    [single toggleZoom];R(NSMaxX(single.frame)==920-wbProgramOverlayGutter);
    NSRect before=single.frame;
    a.dockIsHovered=NO;[a syncDock:nil];R(a.dockContainer.hidden && NSEqualRects(before,single.frame));
    a.dockIsHovered=YES;[a syncDock:nil];R(!a.dockContainer.hidden && NSEqualRects(before,single.frame));
    R(desktop.subviews.lastObject==a.dockContainer);
    NSRect rail=[a dockRectInDesktop];
    R(childOf([desktop hitTest:NSMakePoint(NSMinX(rail)+15,NSMinY(rail)+12)],a.dockContainer));
    R(wbDockRevealsAtPoint(NSMakePoint(919,NSMidY(rail)),desktop.bounds,rail,NO));
    R(!wbDockRevealsAtPoint(NSMakePoint(NSMaxX(single.frame),NSMidY(rail)),desktop.bounds,rail,NO));
    [single removeFromSuperview];

    [a togglePair:nil];R(a.drawers.count==2);
    R(a.pairA.pane.compactMinimum==360 && wbGroupMembers(a.pairB.pane).count==2);
    R(NSMaxX(a.pairA.pane.frame)==NSMinX(a.pairB.pane.frame) && NSMaxX(a.pairB.pane.frame)==920-wbProgramOverlayGutter);
    R(desktop.subviews.lastObject==a.dockContainer);
    NSRect b=a.pairB.pane.frame;
    a.dockIsHovered=NO;[a syncDock:nil];a.dockIsHovered=YES;[a syncDock:nil];
    R(NSEqualRects(b,a.pairB.pane.frame));
    a.pairB.pane.frame=NSInsetRect(a.pairB.pane.frame,0,0);
    WBGroupResize resize=wbGroupStartResize(a.pairB.pane);
    R(resize);resize(EdgeRight,55,0);
    R(fabs(NSMaxX(a.pairB.pane.frame)-(920-wbProgramOverlayGutter))<.05);
    [a closeAllListers:nil];
    [a.dockAutoHideCheck performClick:nil];
    R(![a.displayPreferences[@"autoHide"] boolValue] && wbListerRightReserve(a.desktop)==dockReserve);
    R(!a.dockContainer.hidden);
    [a.dockPinCheck performClick:nil];
    R(a.floatingDockEnabled && [a.fixture boolForKey:@"FloatingDock"]);
    [a.dockPinCheck performClick:nil];R(!a.floatingDockEnabled && ![a.fixture boolForKey:@"FloatingDock"]);

    [a showSettings:nil];
    R(a.settingsPanel && a.settingsDocument && (a.settingsPanel.styleMask&NSWindowStyleMaskResizable));
    R(a.settingsPanel.contentMinSize.width>=520 && a.settingsPanel.contentMinSize.height>360);
    R(a.drawerCountField.integerValue==7 && a.taskLayoutCountField.integerValue==4);
    R(a.drawerCountField.editable && a.taskLayoutCountField.editable);
    R(NSMinX(a.drawerCountField.frame)==NSMinX(a.taskLayoutCountField.frame));
    R(NSMaxY(a.drawerCountField.frame)<NSMinY(a.taskLayoutCountField.frame));
    R(labelFits(a.settingsDocument,DL(@"ui.visible_drawers_0_64")) && labelFits(a.settingsDocument,DL(@"task.visible")));
    CGFloat dropdown=NSWidth(a.listerSortPicker.frame);
    R(dropdown<260);
    for(NSMenuItem *item in a.listerSortPicker.itemArray){
        CGFloat line=[item.title sizeWithAttributes:@{NSFontAttributeName:a.listerSortPicker.font?:[NSFont systemFontOfSize:13]}].width;
        R(line+40<dropdown);
    }
    NSButton *appearance=button(a.settingsDocument,@selector(showAppearanceSettings:));
    R(appearance && NSMinY(appearance.frame)>NSMinY(a.taskLayoutCountField.frame));
    R(labelFits(a.settingsDocument,pl?@"Ustawienia wyglądu i kolorów":@"Appearance and color settings"));
    for(NSView *v in a.settingsDocument.subviews)R(NSContainsRect(a.settingsDocument.bounds,v.frame));
    [a.settingsPanel setContentSize:NSMakeSize(520,465)];
    [a.settingsPanel.contentView layoutSubtreeIfNeeded];
    for(NSView *v in a.settingsDocument.subviews)R(NSContainsRect(a.settingsDocument.bounds,v.frame));
    [appearance performClick:nil];R(a.appearancePanel.sheetParent==a.settingsPanel);
    for(NSView *v in a.appearancePanel.contentView.subviews){
        if(![v isKindOfClass:NSButton.class])continue;
        R([((NSButton *)v).title rangeOfString:@"System"].location==NSNotFound);
    }
    NSButton *cancel=nil;
    for(NSView *v in a.appearancePanel.contentView.subviews)
        if([v isKindOfClass:NSButton.class] && ((NSButton *)v).action==@selector(finishAppearance:) && v.tag==0)cancel=(NSButton *)v;
    R(cancel);[cancel performClick:nil];
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.15]];
    NSButton *save=button(a.settingsPanel.contentView,@selector(saveSettings:));R(save);
    a.drawerCountField.stringValue=@"65";a.taskLayoutCountField.stringValue=@"9";[save performClick:nil];
    R([a.settingsHint.stringValue isEqual:DL(@"ui.drawer_count_must_be_between_0_and_64")]);
    R([a.fixture integerForKey:@"VisibleDrawers"]==7 && [a.fixture integerForKey:wbTaskLayoutCountKey]==4);
    [a.settingsPanel makeFirstResponder:nil];a.drawerCountField.stringValue=@"0";a.taskLayoutCountField.stringValue=@"9.5";[save performClick:nil];
    R([a.settingsHint.stringValue isEqual:DL(@"task.count_invalid111")]);
    R([a.fixture integerForKey:@"VisibleDrawers"]==7 && [a.fixture integerForKey:wbTaskLayoutCountKey]==4);
    [a.settingsPanel makeFirstResponder:nil];a.drawerCountField.stringValue=@"64";a.taskLayoutCountField.stringValue=@"10";
    [a.listerSortPicker selectItemAtIndex:1];[save performClick:nil];
    R([a.fixture integerForKey:@"VisibleDrawers"]==64 && [a.fixture integerForKey:wbTaskLayoutCountKey]==10);
    R([a.fixture boolForKey:wbMixedSortKey] && ![a.displayPreferences[@"showSystem"] boolValue]);
    [a.fixture removePersistentDomainForName:suite];
    printf("PASS Ergonomy111 %s: native rail overlay, drag/resize/pair/hit testing, independent System menu, resized settings, keyboard counts, range validation and save.\n",argv[1]);
 }
 return 0;
}

