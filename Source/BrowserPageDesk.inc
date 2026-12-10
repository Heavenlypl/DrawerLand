-(BOOL)saveBrowserPage:(NSURL *)url into:(NSURL *)dst {
    if(!url || !dst.isFileURL || ![self canBeginExternalListerDrop])return NO;
    self.externalDropPending=YES; activeFileJobs++;
    self.status.stringValue=DL(@"browser.page_loading");
    self.status.toolTip=self.status.stringValue;
    __weak Desk *owner=self;
    WBWebArchiveCapture *capture=[WBWebArchiveCapture new];
    void (^failed)(Desk *,NSString *)=^(Desk *desk,NSString *detail){
        desk.status.stringValue=DL(@"browser.page_failure");
        desk.status.toolTip=detail;
        [desk showFileIssue:desk.status.stringValue detail:detail];
    };
    [capture capture:url completion:^(NSData *data,NSString *filename,NSError *error){
        Desk *desk=owner;
        if(!desk || !desk.pane.superview || error){
            desk.externalDropPending=NO; if(activeFileJobs)activeFileJobs--;
            if(!desk || !desk.pane.superview)return;
            failed(desk,error.localizedDescription);
            return;
        }
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
            NSError *localError=nil;
            WBExternalDropStage *stage=[WBExternalDropStage create:&localError];
            NSURL *file=[stage.directory URLByAppendingPathComponent:filename isDirectory:NO];
            BOOL saved=file && [data writeToURL:file options:NSDataWritingWithoutOverwriting error:&localError];
            dispatch_async(dispatch_get_main_queue(),^{
                Desk *current=owner;
                current.externalDropPending=NO; if(activeFileJobs)activeFileJobs--;
                if(!current || !current.pane.superview)return;
                if(!saved){
                    failed(current,[NSString stringWithFormat:DL(@"browser.page_write"),(long)localError.code]);
                    return;
                }
                if(![current queueStagedListerCopies:@[file] into:dst stage:stage])failed(current,DL(@"browser.page_target"));
            });
        });
    }];
    return YES;
}
