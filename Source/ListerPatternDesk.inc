// Single bottom-bar query field, shared across all three lister modes.
-(void)buildPatternControlsIn:(NSView *)host {
    NSTextField *f=[[NSTextField alloc] initWithFrame:NSZeroRect];
    f.font=[NSFont systemFontOfSize:12];
    f.placeholderString=DL(@"pattern.field");
    f.toolTip=DL(@"pattern.help");
    f.delegate=self;
    f.target=self; f.action=@selector(submitPattern:);
    f.cell.sendsActionOnEndEditing=NO;
    f.cell.usesSingleLineMode=YES;
    [f setAccessibilityLabel:DL(@"pattern.field")];
    self.patternField=f;
    [host addSubview:f];
    self.patternClear=[self button:DL(@"pattern.clear") action:@selector(clearPatternFromControl:)
                            frame:NSZeroRect parent:host mask:NSViewNotSizable];
    [self.patternClear setAccessibilityLabel:DL(@"pattern.clear")];
    [self layoutPatternControls:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(layoutPatternControls:)
        name:NSViewFrameDidChangeNotification object:host];
}
-(void)layoutPatternControls:(NSNotification *)note {
    CGFloat w=NSWidth(self.pane.bounds);
    CGFloat y=10,buttonWidth=MAX(66,MIN(108,self.patternClear.intrinsicContentSize.width+3));
    CGFloat fieldWidth=MIN(240,MAX(118,floor(.37*w)));
    CGFloat buttonX=w-10-buttonWidth,fieldX=buttonX-fieldWidth-4;
    self.patternField.frame=NSMakeRect(fieldX,y+2,fieldWidth,24);
    self.patternClear.frame=NSMakeRect(buttonX,y,buttonWidth,28);
    NSRect s=self.status.frame;
    s.size.width=MAX(40,(self.transferStrip?w-11:fieldX-7)-s.origin.x);
    self.status.frame=s;
}
-(void)focusPattern:(id)sender {
    if(!self.patternField || self.patternField.hidden || self.transferStrip)return;
    [self.patternField selectText:nil];
}
-(void)focusListingAfterPattern {
    NSView *listing=self.listingMode==WBListingIcons ? (NSView *)self.iconGrid : (NSView *)self.table;
    if(listing.window==self.window)[self.window makeFirstResponder:listing];
}
-(void)setPatternHiddenForTransfer:(BOOL)hidden {
    if(hidden && self.patternField.currentEditor)[self focusListingAfterPattern];
    self.patternField.hidden=self.patternClear.hidden=hidden;
    [self layoutPatternControls:nil];
}
-(void)clearPatternFromControl:(id)sender {
    if(self.patternField.hidden || self.transferStrip)return;
    NSMutableIndexSet *retained=[self.table.selectedRowIndexes mutableCopy];
    [self.table.selectedRowIndexes enumerateIndexesUsingBlock:^(NSUInteger i,BOOL *stop){
        if(i>=self.items.count)return;
        NSString *key=wbPatternPathKey(self.items[i]);
        if(key && [self.patternSelectedPaths containsObject:key])[retained removeIndex:i];
    }];
    [self focusListingAfterPattern];
    [self clearFind];
    [self.table selectRowIndexes:retained byExtendingSelection:NO];
    [self syncIconSelection];
    [self updateFileSummary];
}
-(void)clearFind {
    self.findText=nil; self.findRows=nil; self.primaryFindRow=-1;
    self.patternSelectedPaths=nil;
    self.patternField.stringValue=@"";
    NSText *editor=self.patternField.currentEditor;
    if(editor)editor.string=@"";
    [self paintFindRows]; [self updateFileSummary];
}
-(void)applyFind:(NSString *)q {
    // This is preview only; coordinates/results never become a selection
    // until Return, so a partially typed pattern cannot change a transfer.
    self.findText=[q copy];
    WBPatternMatch match=wbPatternMatcher(q);
    NSMutableIndexSet *hits=[NSMutableIndexSet indexSet];
    if(match)[self.items enumerateObjectsUsingBlock:^(NSDictionary *entry,NSUInteger i,BOOL *stop){
        if(![self.deletedPending containsObject:wbPatternPathKey(entry)] && match(entry))[hits addIndex:i];
    }];
    self.findRows=hits;
    self.primaryFindRow=hits.firstIndex==NSNotFound?-1:(NSInteger)hits.firstIndex;
    if(self.primaryFindRow>=0){
        [self.table scrollRowToVisible:self.primaryFindRow];
        [self scrollIconTo:self.primaryFindRow];
    }
    [self paintFindRows]; [self updateFileSummary];
}
-(void)submitPattern:(id)sender {
    if(self.patternField.hidden || self.transferStrip)return;
    NSString *q=[(self.patternField.currentEditor.string?:self.patternField.stringValue) copy];
    if(!q.length){[self clearPatternFromControl:sender];return;}
    [self applyFind:q];
    NSMutableSet *keys=[NSMutableSet set];
    [self.findRows enumerateIndexesUsingBlock:^(NSUInteger i,BOOL *stop){
        if(i<self.items.count){
            NSString *key=wbPatternPathKey(self.items[i]);
            if(key)[keys addObject:key];
        }
    }];
    self.patternSelectedPaths=keys;
    [self.table selectRowIndexes:self.findRows byExtendingSelection:NO];
    [self syncIconSelection]; [self focusListingAfterPattern];
    self.patternField.stringValue=q;
    [self paintFindRows]; [self updateFileSummary];
}
// Move the match cursor without erasing a selection the user explicitly made.
-(void)revealPatternMatch:(NSUInteger)index {
    if(index==NSNotFound || index>=self.items.count)return;
    self.primaryFindRow=(NSInteger)index;
    if(self.table.selectedRowIndexes.count<=1 && self.table.selectedRow!=(NSInteger)index) {
        NSString *path=wbPatternPathKey(self.items[index]);
        self.patternSelectedPaths=path?[NSSet setWithObject:path]:nil;
        [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:index] byExtendingSelection:NO];
        [self syncIconSelection];
    }
    [self.table scrollRowToVisible:(NSInteger)index];
    [self scrollIconTo:(NSInteger)index];
    [self paintFindRows]; [self updateFileSummary];
}
-(BOOL)leavePatternEditorForListing:(NSTextView *)editor {
    if(self.transferStrip || self.patternField.hidden || editor.hasMarkedText)return NO;
    NSString *q=[editor.string copy];
    if(!q.length)return NO;
    if(![q isEqualToString:self.findText?:@""])[self applyFind:q];
    [self focusListingAfterPattern];
    if(self.findRows.count)[self revealPatternMatch:self.findRows.firstIndex];
    return YES;
}
-(BOOL)handleFindKey:(NSEvent *)e {
    NSEventModifierFlags mods=e.modifierFlags;
    if(self.loading || self.transferStrip || !self.patternField || self.patternField.hidden ||
       (mods & (NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagFunction)))return NO;
    if(e.keyCode==48){
        if(!self.findText.length || (mods&NSEventModifierFlagOption))return NO;
        if(!self.findRows.count){NSBeep();return YES;}
        BOOL backwards=(mods&NSEventModifierFlagShift)!=0;
        NSInteger anchor=self.primaryFindRow,selection=self.table.selectedRow;
        if(self.table.selectedRowIndexes.count==1 && selection>=0 &&
           [self.findRows containsIndex:(NSUInteger)selection])anchor=selection;
        NSUInteger next=NSNotFound;
        if(anchor>=0)next=backwards?[self.findRows indexLessThanIndex:(NSUInteger)anchor]:
                [self.findRows indexGreaterThanIndex:(NSUInteger)anchor];
        if(next==NSNotFound)next=backwards?self.findRows.lastIndex:self.findRows.firstIndex;
        [self revealPatternMatch:next];
        return YES;
    }
    NSString *typed=e.characters;
    if(!typed.length || typed.length>256)return NO;
    unichar lead=[typed characterAtIndex:0];
    if(lead<=0x20 || lead==0x7f || (lead>=0xf700 && lead<=0xf8ff))return NO;
    [self focusPattern:nil];
    NSText *editor=self.patternField.currentEditor;
    if(!editor)return NO;
    self.patternField.stringValue=typed;
    editor.string=typed;
    editor.selectedRange=NSMakeRange(typed.length,0);
    [self applyFind:typed];
    return YES;
}

