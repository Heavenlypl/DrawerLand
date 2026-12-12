static NSURL *wbFolderTreeNetworkURL(void) {
    return [NSURL URLWithString:@"workbench://network/smb"];
}

@interface WBFolderTreeNode : NSObject
@property NSString *caption, *symbol;
@property NSURL *url;
@property NSMutableArray<WBFolderTreeNode *> *children;
@property BOOL folder, loaded, loading;
+(instancetype)node:(NSString *)caption symbol:(NSString *)symbol url:(NSURL *)url folder:(BOOL)folder;
@end

@implementation WBFolderTreeNode
+(instancetype)node:(NSString *)caption symbol:(NSString *)symbol url:(NSURL *)url folder:(BOOL)folder {
    WBFolderTreeNode *node=[self new];
    node.caption=caption; node.symbol=symbol; node.url=url; node.folder=folder;
    node.children=[NSMutableArray new];
    return node;
}
@end

@interface WBFolderTreeOutline : NSOutlineView
@property(copy) void (^openItem)(WBFolderTreeNode *);
@end

@implementation WBFolderTreeOutline
-(void)mouseDown:(NSEvent *)event {
    NSPoint point=[self convertPoint:event.locationInWindow fromView:nil];
    NSInteger row=[self rowAtPoint:point];
    WBFolderTreeNode *node=row<0?nil:[self itemAtRow:row];
    BOOL disclosure=row>=0 && [self isExpandable:node] && NSPointInRect(point,[self frameOfOutlineCellAtRow:row]);
    [super mouseDown:event];
    if(node.url && !disclosure && event.clickCount==1 && self.openItem)self.openItem(node);
}
-(void)keyDown:(NSEvent *)event {
    if((event.keyCode==36 || event.keyCode==76) && self.selectedRow>=0 && self.openItem){
        WBFolderTreeNode *node=[self itemAtRow:self.selectedRow];
        if(node.url){ self.openItem(node); return; }
    }
    [super keyDown:event];
}
@end

@interface WBFolderTreeDivider : NSView
@property(copy) void (^addWidth)(CGFloat);
@end
@implementation WBFolderTreeDivider
-(void)resetCursorRects { [self addCursorRect:self.bounds cursor:NSCursor.resizeLeftRightCursor]; }
-(BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
-(void)mouseDragged:(NSEvent *)e { if(self.addWidth)self.addWidth(e.deltaX); }
-(void)drawRect:(NSRect)dirty {
    [NSColor.separatorColor setFill];
    NSRectFill(NSMakeRect(NSMidX(self.bounds)-0.5,0,1,NSHeight(self.bounds)));
}
@end

@interface WBFolderTree : NSObject <NSOutlineViewDelegate,NSOutlineViewDataSource>
@property NSScrollView *scroll;
@property WBFolderTreeOutline *outline;
@property WBFolderTreeNode *computer,*local,*shares,*network;
@property NSArray<WBFolderTreeNode *> *volumes;
@property NSURL *wantedURL;
@property NSUInteger revision;
@property BOOL visible, installedVolumes, showingHidden;
@property(copy) void (^openURL)(NSURL *);
-(void)reloadVolumes;
-(void)revealURL:(NSURL *)url;
@end

@implementation WBFolderTree
+(NSOperationQueue *)listingQueue {
    static NSOperationQueue *queue; static dispatch_once_t once;
    dispatch_once(&once,^{
        queue=[NSOperationQueue new]; queue.name=@"drawerland.folder-tree";
        queue.maxConcurrentOperationCount=2; queue.qualityOfService=NSQualityOfServiceUtility;
    });
    return queue;
}
-(instancetype)init {
    if(!(self=[super init]))return nil;
    self.installedVolumes=NO;
    self.scroll=[[NSScrollView alloc] initWithFrame:NSZeroRect];
    self.scroll.hasVerticalScroller=YES; self.scroll.autohidesScrollers=YES; self.scroll.borderType=NSBezelBorder;
    self.outline=[[WBFolderTreeOutline alloc] initWithFrame:self.scroll.contentView.bounds];
    self.scroll.backgroundColor=self.outline.backgroundColor=wbThemeColor(WBThemePath);
    NSTableColumn *column=[[NSTableColumn alloc] initWithIdentifier:@"folder"];
    column.minWidth=1; column.resizingMask=NSTableColumnAutoresizingMask;
    [self.outline addTableColumn:column]; self.outline.outlineTableColumn=column;
    self.outline.columnAutoresizingStyle=NSTableViewUniformColumnAutoresizingStyle;
    self.outline.headerView=nil; self.outline.indentationPerLevel=12; self.outline.rowHeight=22;
    self.outline.autoresizingMask=NSViewWidthSizable;
    self.outline.allowsEmptySelection=YES; self.outline.dataSource=self; self.outline.delegate=self;
    self.scroll.documentView=self.outline;
    __weak WBFolderTree *weakSelf=self;
    self.outline.openItem=^(WBFolderTreeNode *node){ WBFolderTree *tree=weakSelf; if(tree.openURL)tree.openURL(node.url); };
    [self installVolumes:@[]];
    return self;
}
-(void)installVolumes:(NSArray<NSDictionary *> *)rows {
    self.computer=[WBFolderTreeNode node:computerName() symbol:@"desktopcomputer" url:computerURL() folder:NO];
    self.local=[WBFolderTreeNode node:DL(@"tree.drives") symbol:@"internaldrive" url:nil folder:NO];
    self.shares=[WBFolderTreeNode node:DL(@"ui.shares") symbol:@"externaldrive.connected.to.line.below" url:nil folder:NO];
    self.network=[WBFolderTreeNode node:DL(@"tree.network") symbol:@"network" url:wbFolderTreeNetworkURL() folder:NO];
    [self.computer.children addObjectsFromArray:@[self.local,self.shares,self.network]];
    NSMutableArray *volumes=[NSMutableArray new];
    for(NSDictionary *row in rows){
        BOOL remote=[row[@"remote"] boolValue]; 
        WBFolderTreeNode *volume=[WBFolderTreeNode node:row[@"name"] symbol:remote?@"externaldrive.connected.to.line.below":@"internaldrive" url:row[@"url"] folder:YES];
        [(remote?self.shares:self.local).children addObject:volume];
        [volumes addObject:volume];
    }
    self.volumes=volumes;
    [self.outline reloadData];
    [self.outline expandItem:self.computer];
}
-(void)reloadVolumes {
    if(!self.visible)return;
    NSUInteger revision=++self.revision;
    self.showingHidden=wbShowHiddenFiles;
    __weak WBFolderTree *weakSelf=self;
    [WBFolderTree.listingQueue addOperationWithBlock:^{
        NSArray *rows=[drives() sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b) {
            if([a[@"url"] path].length==1)return [b[@"url"] path].length==1?NSOrderedSame:NSOrderedAscending;
            if([b[@"url"] path].length==1)return NSOrderedDescending;
            return [a[@"name"] localizedStandardCompare:b[@"name"]];
        }];
        dispatch_async(dispatch_get_main_queue(),^{
            WBFolderTree *tree=weakSelf;
            if(!tree.visible || tree.revision!=revision)return;
            tree.installedVolumes=YES; [tree installVolumes:rows];
            [tree revealURL:tree.wantedURL];
        });
    }];
}
-(NSInteger)outlineView:(NSOutlineView *)outline numberOfChildrenOfItem:(WBFolderTreeNode *)node {
    return node?node.children.count:(self.computer?1:0);
}
-(id)outlineView:(NSOutlineView *)outline child:(NSInteger)i ofItem:(WBFolderTreeNode *)node {
    return node?node.children[i]:self.computer;
}
-(BOOL)outlineView:(NSOutlineView *)outline isItemExpandable:(WBFolderTreeNode *)node {
    return node.children.count || (node.folder && !node.loaded);
}
-(BOOL)outlineView:(NSOutlineView *)outline shouldSelectItem:(WBFolderTreeNode *)node { return node.url!=nil; }
-(NSView *)outlineView:(NSOutlineView *)outline viewForTableColumn:(NSTableColumn *)col item:(WBFolderTreeNode *)node {
    NSTableCellView *view=[outline makeViewWithIdentifier:@"tree.cell" owner:self];
    if(!view){
        view=[[NSTableCellView alloc] initWithFrame:NSMakeRect(0,0,NSWidth(outline.bounds),22)];
        view.identifier=@"tree.cell";
        NSImageView *image=[[NSImageView alloc] initWithFrame:NSMakeRect(1,3,16,16)];
        image.imageScaling=NSImageScaleProportionallyDown; image.contentTintColor=wbThemeColor(WBThemeMetadata);
        NSTextField *caption=[NSTextField labelWithString:@""];
        caption.frame=NSMakeRect(21,2,MAX(1,NSWidth(view.bounds)-23),17);
        caption.lineBreakMode=NSLineBreakByTruncatingMiddle;
        caption.autoresizingMask=NSViewWidthSizable;
        [view addSubview:image]; view.imageView=image;
        [view addSubview:caption]; view.textField=caption;
    }
    view.imageView.image=node.symbol?[NSImage imageWithSystemSymbolName:node.symbol accessibilityDescription:nil]:nil;
    view.textField.stringValue=node.caption;
    view.textField.textColor=wbThemeColor(node.url?WBThemeInk:WBThemeMetadata);
    view.textField.font=[NSFont systemFontOfSize:12 weight:node.folder?NSFontWeightRegular:NSFontWeightSemibold];
    view.toolTip=node.url.isFileURL?node.url.path:node.caption;
    return view;
}
-(BOOL)outlineView:(NSOutlineView *)outline shouldExpandItem:(WBFolderTreeNode *)node {
    if(node.folder)[self loadChildrenOf:node];
    return YES;
}
-(void)loadChildrenOf:(WBFolderTreeNode *)node {
    if(node.loading || node.loaded)return;
    node.loading=YES;
    NSURL *url=node.url; BOOL hidden=self.showingHidden;
    NSUInteger revision=self.revision;
    __weak WBFolderTree *weakSelf=self;
    __weak WBFolderTreeNode *weakNode=node;
    [WBFolderTree.listingQueue addOperationWithBlock:^{
        NSError *error=nil;
        NSArray *keys=@[NSURLIsDirectoryKey,NSURLIsPackageKey,NSURLIsSymbolicLinkKey];
        NSArray *entries=[NSFileManager.defaultManager contentsOfDirectoryAtURL:url includingPropertiesForKeys:keys
            options:hidden?0:NSDirectoryEnumerationSkipsHiddenFiles error:&error];
        NSMutableArray<NSURL *> *folders=[NSMutableArray new];
        for(NSURL *entry in entries){
            NSDictionary *r=[entry resourceValuesForKeys:keys error:NULL];
            if([r[NSURLIsDirectoryKey] boolValue] && ![r[NSURLIsPackageKey] boolValue] && ![r[NSURLIsSymbolicLinkKey] boolValue])
                [folders addObject:entry];
        }
        [folders sortUsingComparator:^NSComparisonResult(NSURL *a,NSURL *b){return [a.lastPathComponent localizedStandardCompare:b.lastPathComponent];}];
        dispatch_async(dispatch_get_main_queue(),^{
            WBFolderTree *tree=weakSelf; WBFolderTreeNode *parent=weakNode;
            if(!tree.visible || tree.revision!=revision || !parent)return;
            parent.loading=NO;
            NSMutableDictionary<NSString *,WBFolderTreeNode *> *current=[NSMutableDictionary new];
            for(WBFolderTreeNode *child in parent.children)if(child.url)current[child.url.path.stringByStandardizingPath]=child;
            NSMutableArray *next=[NSMutableArray new];
            for(NSURL *child in folders){
                NSString *path=child.path.stringByStandardizingPath;
                WBFolderTreeNode *item=current[path]?:[WBFolderTreeNode node:child.lastPathComponent symbol:@"folder" url:child folder:YES];
                [next addObject:item]; [current removeObjectForKey:path];
            }
            // Preserve a path seeded by the active lister even when the directory is hidden or unreadable.
            NSString *active=tree.wantedURL.isFileURL?tree.wantedURL.path.stringByStandardizingPath:nil;
            for(WBFolderTreeNode *child in current.allValues){
                NSString *path=child.url.path.stringByStandardizingPath;
                if([active isEqualToString:path] || [active hasPrefix:[path stringByAppendingString:@"/"]]) [next addObject:child];
            }
            if(error) {
                NSString *reason=[NSString stringWithFormat:DL(@"tree.read_error"),error.localizedDescription?:@""];
                [next addObject:[WBFolderTreeNode node:reason symbol:@"exclamationmark.triangle" url:nil folder:NO]];
            }
            WBFolderTreeNode *selected=tree.outline.selectedRow>=0?[tree.outline itemAtRow:tree.outline.selectedRow]:nil;
            BOOL expanded=[tree.outline isItemExpanded:parent];

            parent.loaded=YES; parent.children=next;
            [tree.outline reloadItem:parent reloadChildren:YES];
            if(selected){
                NSInteger row=[tree.outline rowForItem:selected];
                if(row>=0)[tree.outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
                else if(expanded && wbSameListerURL(selected.url,tree.wantedURL))[tree revealURL:tree.wantedURL];
            }

        });
    }];
}
-(void)revealURL:(NSURL *)url {
    if(!self.visible)return;
    self.wantedURL=url;
    if(self.showingHidden!=wbShowHiddenFiles){ [self reloadVolumes]; return; }
    if(!url)return;
    WBFolderTreeNode *selected=nil;
    if(wbSameListerURL(url,computerURL()))selected=self.computer;
    else if(!url.isFileURL){
        if([url.scheme isEqualToString:@"workbench"] && [url.host isEqualToString:@"network"])selected=self.network;
    }else{
        NSString *path=url.path.stringByStandardizingPath;
        for(WBFolderTreeNode *volume in self.volumes){
            NSString *root=volume.url.path.stringByStandardizingPath;
            if(([root isEqualToString:@"/"] || [path isEqualToString:root] || [path hasPrefix:[root stringByAppendingString:@"/"]]) &&
               root.length>selected.url.path.length)selected=volume;
        }
        if(selected){
            WBFolderTreeNode *group=[self.shares.children containsObject:selected]?self.shares:self.local;
            [self.outline expandItem:self.computer]; [self.outline expandItem:group];
            NSArray *components=path.pathComponents;
            for(NSUInteger i=selected.url.path.stringByStandardizingPath.pathComponents.count; i<components.count; i++){
                NSURL *childURL=[selected.url URLByAppendingPathComponent:components[i] isDirectory:YES];
                WBFolderTreeNode *child=nil;
                for(WBFolderTreeNode *existing in selected.children)
                    if([existing.url.path.stringByStandardizingPath isEqualToString:childURL.path.stringByStandardizingPath]){child=existing; break;}
                if(!child){
                    child=[WBFolderTreeNode node:components[i] symbol:@"folder" url:childURL folder:YES];
                    [selected.children insertObject:child atIndex:0];
                    [self.outline reloadItem:selected reloadChildren:YES];
                }
                [self.outline expandItem:selected];
                selected=child;
            }
        }
    }
    NSInteger row=selected?[self.outline rowForItem:selected]:-1;
    if(row>=0){
        [self.outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
        [self.outline scrollRowToVisible:row];
    }else [self.outline deselectAll:nil];
}
@end
