
-(NSArray<Desk *> *)compareTargetsFor:(Desk *)source {
    NSMutableArray *choices=[NSMutableArray array];
    for(Desk *other in self.drawers)
        if(other!=source && other.pane.superview && other.targetRole && other.directory.isFileURL)[choices addObject:other];
    return choices;
}
-(void)chooseCompareTargetFrom:(Desk *)source button:(NSButton *)button {
    if(!source || source.targetRole || source.compareBusy || !source.pane.superview || self.window.attachedSheet)return;
    if(!source.directory.isFileURL){[source showFileIssue:DL(@"compare.report") detail:DL(@"compare.folder")];return;}
    NSArray *choices=[self compareTargetsFor:source];
    if(!choices.count){[source showMissingTargetHint];return;}
    if(choices.count==1){[self compareSource:source target:choices.firstObject];return;}
    NSMenu *menu=[[NSMenu alloc] initWithTitle:DL(@"ui.target")];
    for(Desk *target in choices){
        NSMenuItem *item=[[NSMenuItem alloc] initWithTitle:target.directory.path action:@selector(compareMenuChoice:) keyEquivalent:@""];
        item.target=self; item.representedObject=@[source,target]; [menu addItem:item];
    }
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,0) inView:button];
}
-(void)compareMenuChoice:(NSMenuItem *)choice {
    NSArray *desks=choice.representedObject;
    if(desks.count==2)[self compareSource:desks[0] target:desks[1]];
}
-(void)showCompareReport:(NSDictionary *)report source:(NSURL *)from target:(NSURL *)to {
    NSAlert *alert=[NSAlert new]; alert.messageText=DL(@"compare.report");
    alert.informativeText=[NSString stringWithFormat:DL(@"compare.summary"),from.path,to.path];
    [alert addButtonWithTitle:DL(@"ui.close")];
    NSMutableString *body=[NSMutableString string];
    for(NSString *group in @[@"compare.source_only",@"compare.target_only",@"compare.changed",@"compare.unknown"]){
        NSArray *names=report[group]; if(!names.count)continue;
        [body appendFormat:@"%@ (%lu)\n",DL(group),(unsigned long)names.count];
        for(NSString *name in names){
            NSString *line=[[name stringByReplacingOccurrencesOfString:@"\n" withString:@"␤"] stringByReplacingOccurrencesOfString:@"\r" withString:@"␍"];
            [body appendFormat:@"  %@\n",line];
        }
        [body appendString:@"\n"];
    }
    if(!body.length)[body appendString:DL(@"compare.none")];
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(0,0,500,245)];
    scroll.hasVerticalScroller=YES; scroll.borderType=NSBezelBorder;
    NSTextView *view=[[NSTextView alloc] initWithFrame:scroll.contentView.bounds];
    view.verticallyResizable=YES; view.horizontallyResizable=NO;
    view.autoresizingMask=NSViewWidthSizable; view.textContainer.widthTracksTextView=YES;
    view.editable=NO; view.selectable=YES; view.textContainerInset=NSMakeSize(7,7);
    view.string=body; view.font=[NSFont systemFontOfSize:13]; scroll.documentView=view;
    [view scrollRangeToVisible:NSMakeRange(0,0)]; alert.accessoryView=scroll;
    [alert beginSheetModalForWindow:self.window completionHandler:nil];
}
-(void)compareSource:(Desk *)source target:(Desk *)target {
    if(source.compareBusy || source.targetRole || !target.targetRole || !source.pane.superview || !target.pane.superview || self.window.attachedSheet)return;
    NSURL *from=source.directory,*to=target.directory;
    if(!from.isFileURL || !to.isFileURL){[source showFileIssue:DL(@"compare.report") detail:DL(@"compare.folder")];return;}
    source.compareBusy=YES; source.compareButton.enabled=NO;
    NSUInteger a=++source.compareEpoch,b=++target.compareEpoch;
    BOOL showHidden=wbShowHiddenFiles;
    static NSOperationQueue *queue; static dispatch_once_t once;
    dispatch_once(&once,^{queue=[NSOperationQueue new]; queue.qualityOfService=NSQualityOfServiceUtility; queue.maxConcurrentOperationCount=2;});
    __weak WorkbenchApp *owner=self;
    [queue addOperationWithBlock:^{
        NSError *err=nil; NSArray *left=wbReadListing(from,&err,nil,nil);
        NSArray *right=left?wbReadListing(to,&err,nil,nil):nil;
        NSDictionary *report=left && right?wbCompareListings(left,right,showHidden):nil;
        dispatch_async(dispatch_get_main_queue(),^{
            source.compareBusy=NO; source.compareButton.enabled=!source.targetRole;
            if(!owner || !source.pane.superview)return;
            if(!target.pane.superview || source.compareEpoch!=a || target.compareEpoch!=b || showHidden!=wbShowHiddenFiles){
                [source showFileIssue:DL(@"compare.report") detail:DL(@"compare.context")]; return;
            }
            if(!report){
                NSString *detail=[NSString stringWithFormat:DL(@"compare.failure"),(left?to:from).path,err.localizedDescription?:@""];
                [source showFileIssue:DL(@"compare.report") detail:detail];return;
            }
            if(owner.window.attachedSheet){[source showFileIssue:DL(@"compare.report") detail:DL(@"compare.context")];return;}
            [target applyCompareMarks:report[@"marks"]];
            [owner showCompareReport:report source:from target:to];
        });
    }];
}

