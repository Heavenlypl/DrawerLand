-(void)ensureIconGrid {
    if(self.iconGrid)return;
    NSScrollView *list=self.table.enclosingScrollView;
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:list.frame];
    scroll.autoresizingMask=list.autoresizingMask; scroll.borderType=list.borderType;
    scroll.hasVerticalScroller=YES; scroll.autohidesScrollers=YES;
    WBIconGrid *grid=[[WBIconGrid alloc] initWithFrame:scroll.contentView.bounds];
    NSCollectionViewFlowLayout *layout=[NSCollectionViewFlowLayout new];
    layout.itemSize=wbIconTileSize(wbListerIconSize(NSUserDefaults.standardUserDefaults)); layout.minimumInteritemSpacing=5; layout.minimumLineSpacing=6;
    layout.sectionInset=NSEdgeInsetsMake(9,8,9,8);
    grid.collectionViewLayout=layout; grid.autoresizingMask=NSViewWidthSizable;
    grid.selectable=YES; grid.allowsMultipleSelection=YES;
    grid.backgroundColors=@[wbThemeColor(WBThemePath)];
    scroll.backgroundColor=wbThemeColor(WBThemePath);
    [grid registerClass:WBIconTile.class forItemWithIdentifier:@"WBIconTile"];
    [grid registerForDraggedTypes:wbListerDropTypes()];
    [grid setDraggingSourceOperationMask:NSDragOperationCopy forLocal:YES];
    [grid setDraggingSourceOperationMask:NSDragOperationCopy forLocal:NO];
    self.iconGrid=grid; self.iconScroll=scroll;
    scroll.documentView=grid; [self.pane addSubview:scroll positioned:NSWindowAbove relativeTo:list];
    self.table.alternateEventsView=grid;
    grid.dataSource=self; grid.delegate=self;
    grid.menu=[self.table.menu copy];
    __weak Desk *weak=self;
    grid.openItem=^(NSInteger i){[weak openRow:i];};
    grid.selectItem=^(NSInteger i){
        Desk *owner=weak;
        if(i<0){[owner.table deselectAll:nil]; [owner syncIconSelection];}
        else if(i<(NSInteger)owner.items.count && ![owner.table.selectedRowIndexes containsIndex:(NSUInteger)i]){
            [owner.table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)i] byExtendingSelection:NO];
            [owner syncIconSelection];
        }
    };
    grid.folderAtItem=^NSURL *(NSInteger i){return weak.table.dragFolderAtRow?weak.table.dragFolderAtRow(i):nil;};
    grid.revealFolder=^(NSURL *u){[weak navigate:u remember:YES completion:nil];};
    grid.handleKey=^BOOL(NSEvent *e) {
        Desk *owner=weak; if(!owner)return NO;
        if(owner.table.configuredKey && owner.table.configuredKey(e))return YES;
        NSEventModifierFlags mods=e.modifierFlags&(NSEventModifierFlagCommand|NSEventModifierFlagShift|NSEventModifierFlagControl|NSEventModifierFlagOption);
        if(mods==NSEventModifierFlagCommand){
            NSString *key=e.charactersIgnoringModifiers.lowercaseString;
            if([key isEqual:@"c"]){[owner copySelectedFiles];return YES;}
            if([key isEqual:@"v"]){[owner pasteSelectedFiles];return YES;}
            if([key isEqual:@"x"]){[owner cutSelectedFiles];return YES;}
            if([key isEqual:@"a"]){[owner.table selectAll:nil];[owner syncIconSelection];return YES;}
        }
        if([owner handleFindKey:e])return YES;
        if(mods==0 && e.keyCode==49){[owner.table togglePreview:nil];return YES;}
        if(!owner.table.configuredKey && mods==0 && (e.keyCode==36 || e.keyCode==76)){[owner openCurrent:nil];return YES;}
        if((mods==0 && e.keyCode==117) || (mods==NSEventModifierFlagCommand && e.keyCode==51))
            return owner.table.trashKey?owner.table.trashKey(e.isARepeat):NO;
        return NO;
    };
    list.postsFrameChangedNotifications=YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(alignIconGrid:) name:NSViewFrameDidChangeNotification object:list];
}
-(void)applyListerIconSize {
    if(!self.iconGrid)return;
    NSInteger size=wbListerIconSize(NSUserDefaults.standardUserDefaults);
    NSCollectionViewFlowLayout *layout=(NSCollectionViewFlowLayout *)self.iconGrid.collectionViewLayout;
    NSSize wanted=wbIconTileSize(size);
    if(NSEqualSizes(layout.itemSize,wanted))return;
    NSInteger anchor=NSIntegerMax;
    for(NSIndexPath *index in self.iconGrid.indexPathsForVisibleItems)anchor=MIN(anchor,(NSInteger)index.item);
    layout.itemSize=wanted;
    for(WBIconTile *tile in self.iconGrid.visibleItems)if([tile isKindOfClass:WBIconTile.class])[tile fitArtworkSize:size];
    [layout invalidateLayout];
    if(self.listingMode==WBListingIcons){
        [self.iconScroll layoutSubtreeIfNeeded];
        if(anchor<NSIntegerMax)[self scrollIconTo:anchor];
    }
}
-(void)alignIconGrid:(NSNotification *)note {self.iconScroll.frame=self.table.enclosingScrollView.frame;}
-(void)updateViewButton {
    NSArray *modes=@[DL(@"ui.listing_details"),DL(@"ui.listing_simple"),DL(@"ui.listing_icons")];
    NSArray *symbols=@[@"list.bullet.rectangle",@"list.bullet",@"square.grid.2x2"];
    NSUInteger current=(NSUInteger)self.listingMode,next=(current+1)%3;
    wbMakeListerIcon(self.viewModeButton,symbols[current],@"▦");
    NSString *hint=[NSString stringWithFormat:DL(@"ui.listing_mode_hint"),modes[current],modes[next]];
    hint=[hint stringByAppendingFormat:@"\n%@",DL(@"ui.lister_size_rmb_hint")];
    wbSetListerHint(self.viewModeButton,self.pane,hint,wbListerActionHintsKey);
}
-(void)applyListingMode:(WBListingMode)mode {
    WBListingMode previous=self.listingMode;
    if(mode<WBListingDetails || mode>WBListingIcons || mode==previous)return;
    self.listingMode=mode;
    NSScrollView *list=self.table.enclosingScrollView;
    NSInteger anchor=[self.table rowAtPoint:NSMakePoint(2,list.contentView.bounds.origin.y+1)];
    if(previous==WBListingIcons){
        NSInteger top=NSIntegerMax;
        for(NSIndexPath *i in self.iconGrid.indexPathsForVisibleItems)top=MIN(top,(NSInteger)i.item);
        if(top<NSIntegerMax)anchor=top;
    }
    [self.viewModeButton clearHover]; [self updateViewButton];
    [self.table tableColumnWithIdentifier:@"date"].hidden=self.listingMode!=WBListingDetails;
    [self fitListColumns:nil];
    if(self.listingMode==WBListingIcons){
        [self ensureIconGrid]; self.iconScroll.hidden=NO; list.hidden=YES;
        [self reloadIconGrid]; [self scrollIconTo:anchor];
        [self.window makeFirstResponder:self.iconGrid];
    }else{
        [self cancelIconArtwork]; self.iconScroll.hidden=YES; [self.iconGrid.spring reset]; list.hidden=NO;
        if(previous==WBListingIcons && anchor>=0 && anchor<(NSInteger)self.items.count){
            NSClipView *clip=list.contentView; NSRect bounds=clip.bounds;
            bounds.origin.y=NSMinY([self.table rectOfRow:anchor]);
            [clip scrollToPoint:[clip constrainBoundsRect:bounds].origin]; [list reflectScrolledClipView:clip];
        }
        [self.window makeFirstResponder:self.table]; [self visibleRowsChanged:nil];
    }
    if(self.listerSizePopover.shown) [self configureListerSizePopover];
}
-(void)cycleListingMode:(id)sender {
    [self applyListingMode:(self.listingMode+1)%3];
    // Switching from the toolbar both changes mode and exposes its control.
    // Keyboard shortcuts preserve their existing, unobtrusive cycle behavior.
    if(sender==self.viewModeButton)[self showListerSizePopover:sender];
}
-(void)setItems:(NSArray<NSDictionary *> *)items {
    _items=items;
    if(self.listingMode!=WBListingIcons || self.iconReloadQueued)return;
    self.iconReloadQueued=YES;
    __weak Desk *weak=self;
    dispatch_async(dispatch_get_main_queue(),^{Desk *d=weak;d.iconReloadQueued=NO;[d reloadIconGrid];});
}
-(void)reloadIconGrid {
    if(self.listingMode!=WBListingIcons || !self.iconGrid || !self.pane.superview)return;
    [self cancelIconArtwork];
    self.iconSyncing=YES; [self.iconGrid reloadData]; self.iconSyncing=NO;
    [self syncIconSelection];
}
-(void)syncIconSelection {
    if(self.listingMode!=WBListingIcons || !self.iconGrid || self.iconSyncing || self.iconReloadQueued)return;
    self.iconSyncing=YES;
    NSMutableSet *indexes=[NSMutableSet set];
    [self.table.selectedRowIndexes enumerateIndexesUsingBlock:^(NSUInteger i,BOOL *stop){
        if(i<self.items.count)[indexes addObject:[NSIndexPath indexPathForItem:i inSection:0]];
    }];
    if(![self.iconGrid.selectionIndexPaths isEqualToSet:indexes])self.iconGrid.selectionIndexPaths=indexes;
    self.iconSyncing=NO;
}
-(void)takeIconSelection {
    if(self.iconSyncing || self.iconReloadQueued || self.listingMode!=WBListingIcons)return;
    self.iconSyncing=YES;
    NSMutableIndexSet *indexes=[NSMutableIndexSet indexSet];
    for(NSIndexPath *path in self.iconGrid.selectionIndexPaths)if(path.item<self.items.count)[indexes addIndex:path.item];
    [self.table selectRowIndexes:indexes byExtendingSelection:NO];
    if(indexes.count)[self.table scrollRowToVisible:(NSInteger)indexes.firstIndex];
    self.iconSyncing=NO;
}
-(void)scrollIconTo:(NSInteger)i {
    if(self.listingMode!=WBListingIcons || i<0 || i>=(NSInteger)self.items.count || self.iconReloadQueued)return;
    NSIndexPath *index=[NSIndexPath indexPathForItem:(NSUInteger)i inSection:0];
    if(![self.iconGrid.indexPathsForVisibleItems containsObject:index])
        [self.iconGrid scrollToItemsAtIndexPaths:[NSSet setWithObject:index] scrollPosition:NSCollectionViewScrollPositionNearestVerticalEdge];
}
-(void)showGridSelection { [self scrollIconTo:self.table.selectedRow]; }
-(void)collectionView:(NSCollectionView *)grid didSelectItemsAtIndexPaths:(NSSet<NSIndexPath *> *)paths {[self takeIconSelection];}
-(void)collectionView:(NSCollectionView *)grid didDeselectItemsAtIndexPaths:(NSSet<NSIndexPath *> *)paths {[self takeIconSelection];}
-(NSInteger)collectionView:(NSCollectionView *)grid numberOfItemsInSection:(NSInteger)section {return self.items.count;}
-(void)cancelIconArtwork {
    for(WBIconTile *tile in self.iconGrid.visibleItems) if([tile isKindOfClass:WBIconTile.class])[tile cancelArtwork];
}
-(void)collectionView:(NSCollectionView *)grid didEndDisplayingItem:(NSCollectionViewItem *)item forRepresentedObjectAtIndexPath:(NSIndexPath *)index {
    if([item isKindOfClass:WBIconTile.class])[(WBIconTile *)item cancelArtwork];
}
-(NSCollectionViewItem *)collectionView:(NSCollectionView *)grid itemForRepresentedObjectAtIndexPath:(NSIndexPath *)index {
    WBIconTile *tile=(WBIconTile *)[grid makeItemWithIdentifier:@"WBIconTile" forIndexPath:index];
    [tile fitArtworkSize:wbListerIconSize(NSUserDefaults.standardUserDefaults)];
    if(index.item>=self.items.count)return tile;
    NSDictionary *entry=self.items[index.item]; NSURL *url=entry[@"url"];
    BOOL isFolder=[entry[@"folder"] boolValue],deleted=[self.deletedPending containsObject:url.path?:@""];
    BOOL isApp=wbIconIsApp(url),isImage=wbMayThumbnail(entry);
    [tile cancelArtwork];
    NSString *name=entry[@"name"]?:@"";
    tile.nameField.stringValue=name; tile.nameField.toolTip=name; tile.view.toolTip=name;
    [tile.view setAccessibilityLabel:name];
    tile.view.alphaValue=deleted?.42:1;
    tile.compareMarked=[self compareMarkedAtIndex:index.item];
    tile.patternCurrent=(NSInteger)index.item==self.primaryFindRow && [self.findRows containsIndex:index.item];
    tile.picture.contentTintColor=isFolder?wbThemeColor(WBThemeFolderGlyph):wbThemeColor(WBThemeInk);
    NSString *symbol=wbNetworkGlyph(entry)?: (entry[@"volume"]?@"externaldrive.fill":isApp?@"app":isFolder?@"folder.fill":isImage?@"photo":@"doc");
    tile.picture.image=[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil];
    if(deleted || (!isApp && !isImage))return tile;
    static NSCache<NSString *,NSImage *> *cache; static NSOperationQueue *queue,*cloudQueue;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        cache=[NSCache new]; cache.totalCostLimit=24*1024*1024; cache.countLimit=256;
        queue=[NSOperationQueue new]; queue.maxConcurrentOperationCount=3; queue.qualityOfService=NSQualityOfServiceUtility;
        cloudQueue=[NSOperationQueue new]; cloudQueue.maxConcurrentOperationCount=2; cloudQueue.qualityOfService=NSQualityOfServiceUtility;
    });
    WBIconArtworkRequest *request=[WBIconArtworkRequest new];
    request.cacheKey=[NSString stringWithFormat:@"%@\n%@\n%@",url.absoluteString,entry[@"date"]?:@"",entry[@"size"]?:@""];
    tile.artwork=request;
    NSImage *known=[cache objectForKey:request.cacheKey];
    if(known){tile.picture.contentTintColor=nil; tile.picture.image=known;return tile;}
    __weak WBIconTile *weakTile=tile; __weak Desk *weak=self;
    void (^show)(NSImage *,NSUInteger)=^(NSImage *image,NSUInteger cost){
        if(!image || request.cancelled)return;
        [cache setObject:image forKey:request.cacheKey cost:cost];
        dispatch_async(dispatch_get_main_queue(),^{
            WBIconTile *ready=weakTile; Desk *d=weak;
            if(!request.cancelled && d.pane.superview && d.listingMode==WBListingIcons &&
               ready.artwork==request && [d.iconGrid.visibleItems containsObject:ready]){
                ready.picture.contentTintColor=nil; ready.picture.image=image;
            }
        });
    };
    void (^makeThumbnail)(void)=^{
        if(request.cancelled)return;
        CGImageRef cg=wbCreateIconThumbnail([NSURL fileURLWithPath:url.path]);
        if(cg){
            NSImage *thumbnail=[[NSImage alloc] initWithCGImage:cg size:NSZeroSize];
            NSUInteger cost=CGImageGetBytesPerRow(cg)*CGImageGetHeight(cg);
            CGImageRelease(cg); show(thumbnail,cost);
        }
    };
    // A fast scroll doesn't open every image or app that flashes past.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.16*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        Desk *d=weak; WBIconTile *ready=weakTile;
        if(request.cancelled || d.listingMode!=WBListingIcons || ready.artwork!=request ||
           ![d.iconGrid.visibleItems containsObject:ready])return;
        [queue addOperationWithBlock:^{
            if(request.cancelled)return;
            if(isApp){
                NSImage *art=[NSWorkspace.sharedWorkspace iconForFile:url.path];
                show(art,96*96*4); return;
            }
            if([entry[@"size"] unsignedLongLongValue]>80*1024*1024)return;
            WBPreviewAvailability state=wbIconAvailability(url,NULL);
            if(state==WBPreviewLocal){
                makeThumbnail(); return;
            }
            if(state==WBPreviewCloudError)return;
            [cloudQueue addOperationWithBlock:^{
                if(wbIconCloudReady(url,request,^WBPreviewAvailability(NSURL *f,NSError **err){
                    return wbIconAvailability(f,err);
                },^BOOL(NSURL *candidate,NSError **err){
                    return [NSFileManager.defaultManager startDownloadingUbiquitousItemAtURL:candidate error:err];
                },18,.3))makeThumbnail();
            }];
        }];
    });
    return tile;
}
-(id<NSPasteboardWriting>)collectionView:(NSCollectionView *)grid pasteboardWriterForItemAtIndexPath:(NSIndexPath *)index {
    return [self tableView:self.table pasteboardWriterForRow:(NSInteger)index.item];
}
-(NSDragOperation)collectionView:(NSCollectionView *)grid validateDrop:(id<NSDraggingInfo>)info
        proposedIndexPath:(NSIndexPath *__autoreleasing *)index dropOperation:(NSCollectionViewDropOperation *)operation {
    // The collection view validates periodically even on macOS builds that don't
    // deliver the view's own draggingUpdated: for every tile.
    [self.iconGrid updateSpring:info];
    NSInteger i=[self.iconGrid.spring holdsOpenAt:info]?-1:[self.iconGrid itemAtWindowPoint:info.draggingLocation];
    NSTableViewDropOperation tableOp=NSTableViewDropOn;
    NSURL *dst=[self copyTargetForRow:i operation:&tableOp];
    NSDragOperation accepted=[self listerDropOperation:info into:dst];
    if(accepted==NSDragOperationNone)return accepted;
    if(i>=0 && !wbSameListerURL(dst,self.directory)){
        if(index)*index=[NSIndexPath indexPathForItem:(NSUInteger)i inSection:0];
        if(operation)*operation=NSCollectionViewDropOn;
    }else{
        if(index)*index=[NSIndexPath indexPathForItem:self.items.count inSection:0];
        if(operation)*operation=NSCollectionViewDropBefore;
    }
    return accepted;
}
-(BOOL)collectionView:(NSCollectionView *)grid acceptDrop:(id<NSDraggingInfo>)info indexPath:(NSIndexPath *)index dropOperation:(NSCollectionViewDropOperation)operation {
    NSInteger i=[self.iconGrid.spring holdsOpenAt:info]?-1:[self.iconGrid itemAtWindowPoint:info.draggingLocation];
    NSTableViewDropOperation tableOp=NSTableViewDropOn;
    NSURL *dst=[self copyTargetForRow:i operation:&tableOp];
    return [self acceptListerDrop:info into:dst];
}

