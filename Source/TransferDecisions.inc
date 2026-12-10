-(void)openTransferCardPreview:(id)sender {
    WBTransferPreviewButton *button=sender;
    if(!button.fileURL || !self.fileDecision || !self.transferJob)return;
    if(currentWBPreview.isVisible)[currentWBPreview close];
    NSRect screen=(self.window.screen ?: NSScreen.mainScreen).visibleFrame;
    WBPreviewWindow *panel=[[WBPreviewWindow alloc] initWithContentRect:previewRect(screen,NSUserDefaults.standardUserDefaults)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    panel.delegate=panel; panel.releasedWhenClosed=NO; panel.hidesOnDeactivate=YES; panel.level=NSFloatingWindowLevel;
    panel.animationBehavior=NSWindowAnimationBehaviorNone; panel.collectionBehavior=NSWindowCollectionBehaviorFullScreenAuxiliary;
    QLPreviewView *view=[[QLPreviewView alloc] initWithFrame:panel.contentView.bounds style:QLPreviewViewStyleNormal];
    view.autostarts=NO; view.shouldCloseWithWindow=YES;
    [panel configurePreview:view]; panel.files=@[button.fileURL]; panel.originTable=self.table;
    panel.returnToResponder=self.fileDecision;
    currentWBPreview=panel; [panel showFileAt:0]; [panel makeKeyAndOrderFront:nil];
}
-(void)beginTransferDecision:(NSString *)heading detail:(NSString *)detail buttons:(NSArray *)titles completion:(void (^)(NSInteger))answer {
    __weak Desk *owner=self;
    self.deleteAnchor=NSMakePoint(10,NSHeight(self.pane.bounds)-44);
    [self showFileDecision:heading detail:detail buttons:titles action:^(NSInteger picked){
        owner.cancelTransferDecision=nil;
        [owner closeFileDecision];
        answer(picked);
    } focus:YES];
    if(self.fileDecision)self.cancelTransferDecision=^{answer(0);};
    else answer(0);
}
-(void)showTransferConflict:(NSArray<NSDictionary *> *)cards alternative:(NSString *)name recoveryDetail:(NSString *)recoveryDetail allowSkipAll:(BOOL)allowSkipAll completion:(void (^)(NSInteger))answer {
    NSArray *titles=recoveryDetail.length?@[DL(@"ui.cancel"),DL(@"ui.skip_file"),DL(@"ui.replace")]:@[DL(@"ui.cancel"),DL(@"ui.skip_file"),DL(@"ui.replace"),DL(@"ui.transfer_keep_both")];
    BOOL batch=allowSkipAll && !recoveryDetail.length;
    if(batch)titles=[titles arrayByAddingObject:DL(@"copy.skip_all_names")];
    [self beginTransferDecision:DL(@"ui.item_already_exists") detail:@"" buttons:titles completion:answer];
    WBFileDecision *overlay=self.fileDecision; if(!overlay)return;
    CGFloat width=MIN(570,NSWidth(self.pane.bounds)-14),height=recoveryDetail.length?253:221;
    if(batch)height+=25;
    overlay.frame=NSMakeRect(floor((NSWidth(self.pane.bounds)-width)*.5),MAX(7,floor((NSHeight(self.pane.bounds)-height)*.5)),width,height);
    for(NSView *sub in [overlay.subviews copy])if([sub isKindOfClass:NSTextField.class])[sub removeFromSuperview];
    CGFloat cell=(width-22)*.5;
    NSColor *ink=wbThemeColor(WBThemeWarningInk);
    NSTextField *head=label(DL(@"ui.item_already_exists"),13,NSFontWeightBold,ink,NSMakeRect(9,height-23,width-18,18));
    [overlay addSubview:head];
    if(recoveryDetail.length){
        NSArray<NSString *> *lines=[recoveryDetail componentsSeparatedByString:@"\n"];
        for(NSUInteger i=0;i<MIN(lines.count,2);i++){
            NSTextField *info=label(lines[i],11,NSFontWeightRegular,ink,NSMakeRect(9,height-42-15*i,width-18,16));
            info.lineBreakMode=NSLineBreakByTruncatingTail; info.toolTip=recoveryDetail; [overlay addSubview:info];
        }
    }
    for(NSUInteger i=0;i<cards.count && i<2;i++){
        NSDictionary *entry=cards[i]; NSURL *url=entry[@"url"]; CGFloat x=9+i*(cell+4);
        NSString *caption=i?DL(@"ui.transfer_existing"):DL(@"ui.transfer_source");
        NSString *item=[NSString stringWithFormat:@"%@: %@",caption,url.lastPathComponent];
        NSTextField *title=label(item,12,NSFontWeightBold,ink,NSMakeRect(x,171+(batch?25:0),cell-4,17));
        title.lineBreakMode=NSLineBreakByTruncatingMiddle; title.toolTip=url.path; [overlay addSubview:title];
        id date=entry[@"date"],size=entry[@"size"];
        NSString *dateLine=[date isKindOfClass:NSDate.class]?[NSDateFormatter localizedStringFromDate:date dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle]:DL(@"ui.unknown");
        NSString *sizeLine=[size isKindOfClass:NSNumber.class]?[NSByteCountFormatter stringFromByteCount:[size longLongValue] countStyle:NSByteCountFormatterCountStyleFile]:DL(@"ui.unknown");
        NSTextField *metadata=label(dateLine,11,NSFontWeightRegular,ink,NSMakeRect(x,153+(batch?25:0),cell-4,16));
        metadata.lineBreakMode=NSLineBreakByTruncatingTail; metadata.toolTip=dateLine; [overlay addSubview:metadata];
        [overlay addSubview:label(sizeLine,11,NSFontWeightRegular,ink,NSMakeRect(x,137+(batch?25:0),cell-4,16))];
        if([entry[@"preview"] boolValue]){
            WBTransferPreviewButton *preview=[[WBTransferPreviewButton alloc] initWithFrame:NSMakeRect(x-2,55+(batch?25:0),cell-3,80)];
            preview.title=DL(@"ui.transfer_click_to_preview"); preview.font=[NSFont systemFontOfSize:11]; preview.bezelStyle=NSBezelStyleRounded;
            preview.imagePosition=NSImageAbove;preview.imageScaling=NSImageScaleProportionallyDown;
            preview.image=[NSWorkspace.sharedWorkspace iconForFile:url.path];
            preview.target=self; preview.action=@selector(openTransferCardPreview:); preview.fileURL=url; [overlay addSubview:preview];
            BOOL local=[NSFileManager.defaultManager isUbiquitousItemAtURL:url]?cloudLocalData(url):YES;
            if(local){
                QLThumbnailGenerationRequest *thumbnail=[[QLThumbnailGenerationRequest alloc] initWithFileAtURL:url size:NSMakeSize(MIN(128,cell-10),54) scale:2 representationTypes:QLThumbnailGenerationRequestRepresentationTypeLowQualityThumbnail|QLThumbnailGenerationRequestRepresentationTypeThumbnail];
                __weak WBTransferPreviewButton *weakPreview=preview;
                [QLThumbnailGenerator.sharedGenerator generateBestRepresentationForRequest:thumbnail completionHandler:^(QLThumbnailRepresentation *rep,NSError *error){
                    if(!rep.CGImage || error)return;
                    dispatch_async(dispatch_get_main_queue(),^{
                        WBTransferPreviewButton *button=weakPreview;if(!button.superview)return;
                        button.image=[[NSImage alloc] initWithCGImage:rep.CGImage size:NSZeroSize];
                    });
                }];
            }
        }
    }
    NSString *detail=name.length?[NSString stringWithFormat:DL(@"ui.transfer_copy_as"),name]:DL(@"ui.transfer_no_free_name");
    NSTextField *alt=label(detail,11,NSFontWeightRegular,ink,NSMakeRect(9,34+(batch?25:0),width-18,16));
    alt.lineBreakMode=NSLineBreakByTruncatingMiddle; alt.toolTip=detail; if(!recoveryDetail.length)[overlay addSubview:alt];
    NSUInteger count=overlay.actions.count-(batch?1:0);
    CGFloat bw=floor((width-20-6*(count-1))/count);
    for(NSUInteger i=0;i<overlay.actions.count;i++){
        NSButton *btn=overlay.actions[i]; btn.frame=i<count?NSMakeRect(10+i*(bw+6),batch?28:3,bw,26):NSMakeRect(10,3,width-20,25);
        btn.autoresizingMask=NSViewNotSizable; btn.font=[NSFont systemFontOfSize:11]; btn.toolTip=btn.title;
    }
    if(!name.length && !recoveryDetail.length)overlay.actions[3].enabled=NO;
}
-(void)showTransferRetry:(NSURL *)url reason:(NSString *)reason openers:(NSString *)openers allowSkip:(BOOL)allowSkip busy:(BOOL)busy completion:(void (^)(NSInteger))answer {
    NSString *detail=openers.length?[NSString stringWithFormat:@"%@ · %@: %@",reason,DL(@"ui.transfer_open_locally"),openers]:reason;
    NSString *title=[NSString stringWithFormat:DL(@"ui.transfer_couldnt_finish_item"),url.lastPathComponent];
    NSArray *titles=allowSkip?@[DL(@"ui.cancel"),DL(@"ui.transfer_retry"),DL(@"ui.skip_file")]:@[DL(@"ui.cancel"),DL(@"ui.transfer_retry")];
    if(allowSkip && busy)titles=[titles arrayByAddingObject:DL(@"copy.skip_all_busy")];
    [self beginTransferDecision:title detail:detail buttons:titles completion:answer];
    // Two separate lines so confirmed open processes remain visible, not hidden behind the reason.
    if(openers.length && self.fileDecision) {
        WBFileDecision *surface=self.fileDecision;
        NSRect f=surface.frame; f.origin.y=MAX(7,f.origin.y-16); f.size.height+=16; surface.frame=f;
        for(NSView *v in surface.subviews)if([v isKindOfClass:NSTextField.class]){
            NSRect t=v.frame; t.origin.y+=16; v.frame=t;
            if(t.origin.y<55){((NSTextField *)v).stringValue=reason; v.toolTip=reason;}
        }
        NSString *line=[NSString stringWithFormat:@"%@: %@",DL(@"ui.transfer_open_locally"),openers];
        NSTextField *holders=label(line,11,NSFontWeightRegular,wbThemeColor(WBThemeWarningInk),NSMakeRect(8,27,NSWidth(f)-16,16));
        holders.lineBreakMode=NSLineBreakByTruncatingTail; holders.toolTip=line; [surface addSubview:holders];
    }
    if(allowSkip && self.fileDecision){
        WBFileDecision *surface=self.fileDecision;
        CGFloat w=NSWidth(surface.bounds), step=(w-22)/3;
        for(NSUInteger i=0;i<3;i++){
            NSButton *btn=surface.actions[i];btn.frame=NSMakeRect(7+i*(step+3),busy?27:1,step,25);btn.font=[NSFont systemFontOfSize:11];btn.toolTip=btn.title;
        }
        if(busy){
            NSRect f=surface.frame;f.size.height+=26;f.origin.y=MAX(7,f.origin.y-13);surface.frame=f;
            for(NSView *v in surface.subviews)if([v isKindOfClass:NSTextField.class]){NSRect t=v.frame;t.origin.y+=26;v.frame=t;}
            NSButton *btn=surface.actions[3];btn.frame=NSMakeRect(7,1,w-14,25);btn.toolTip=btn.title;
        }
    }

}
