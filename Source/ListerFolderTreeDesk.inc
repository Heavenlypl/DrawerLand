-(void)layoutListerFolderTree:(NSNotification *)note {
    if(self.layingOutFolderTree || !self.folderTree)return;
    NSScrollView *list=self.table.enclosingScrollView;
    if(!list)return;
    self.layingOutFolderTree=YES;
    NSRect current=list.frame;
    CGFloat available=MAX(1,NSWidth(self.pane.bounds)-14), divider=6;
    CGFloat tree=self.folderTree.visible?MIN(self.folderTreeWidth,MAX(64,available-232-divider)):0;
    CGFloat left=tree>0?tree+divider:0;
    NSRect content=NSMakeRect(7+left,NSMinY(current),MAX(1,available-left),NSHeight(current));
    if(!NSEqualRects(current,content))list.frame=content;
    self.iconScroll.frame=content;
    self.folderTree.scroll.frame=NSMakeRect(7,NSMinY(content),tree,NSHeight(content));
    self.folderTreeDivider.frame=NSMakeRect(7+tree,NSMinY(content),divider,NSHeight(content));
    self.layingOutFolderTree=NO;
}
-(void)toggleListerFolderTree:(id)sender {
    NSScrollView *list=self.table.enclosingScrollView;
    if(!self.folderTree){
        self.folderTree=[WBFolderTree new];
        self.folderTreeWidth=180;
        self.folderTreeDivider=[[WBFolderTreeDivider alloc] initWithFrame:NSZeroRect];
        __weak Desk *weakSelf=self;
        self.folderTree.openURL=^(NSURL *url){
            Desk *desk=weakSelf;
            if(desk && !wbSameListerURL(url,desk.directory))[desk navigate:url remember:YES completion:nil];
        };
        self.folderTreeDivider.addWidth=^(CGFloat delta){
            Desk *desk=weakSelf;
            if(!desk)return;
            CGFloat current=NSWidth(desk.folderTree.scroll.frame);
            desk.folderTreeWidth=MIN(MAX(90,current+delta),MAX(90,NSWidth(desk.pane.bounds)-252));
            [desk layoutListerFolderTree:nil];
        };
        [self.pane addSubview:self.folderTree.scroll positioned:NSWindowBelow relativeTo:list];
        [self.pane addSubview:self.folderTreeDivider positioned:NSWindowAbove relativeTo:self.folderTree.scroll];
        list.postsFrameChangedNotifications=YES;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(layoutListerFolderTree:) name:NSViewFrameDidChangeNotification object:list];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(layoutListerFolderTree:) name:NSViewFrameDidChangeNotification object:self.pane];
    }
    WBFolderTree *tree=self.folderTree;
    tree.visible=!tree.visible;
    tree.scroll.hidden=self.folderTreeDivider.hidden=!tree.visible;
    self.folderTreeButton.state=tree.visible?NSControlStateValueOn:NSControlStateValueOff;
    self.folderTreeButton.contentTintColor=tree.visible?[NSColor colorWithWhite:.76 alpha:1]:NSColor.whiteColor;
    if(tree.visible){
        tree.wantedURL=self.directory;
        [tree reloadVolumes];
    }else{
        ++tree.revision;
        if(self.window.firstResponder==tree.outline)[self.window makeFirstResponder:self.table];
    }
    [self layoutListerFolderTree:nil];
}
