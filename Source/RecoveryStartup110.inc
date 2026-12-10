-(void)offerCopyRecovery110 {
    // The local journal is read before asking; destination validation happens after consent.
    NSArray<WBCopyRecovery *> *left=wbRecoveryPending();
    if(!left.count || !self.window || self.window.attachedSheet)return;
    NSAlert *prompt=[NSAlert new];
    prompt.messageText=DL(@"recovery.prompt");
    prompt.informativeText=[NSString stringWithFormat:DL(@"recovery.pending_count"),(unsigned long)left.count];
    [prompt addButtonWithTitle:DL(@"recovery.continue")];
    [prompt addButtonWithTitle:DL(@"recovery.later")];
    __weak WorkbenchApp *weakSelf=self;
    [prompt beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result){
        WorkbenchApp *owner=weakSelf;
        if(!owner || result!=NSAlertFirstButtonReturn)return;
        for(WBCopyRecovery *record in left){
            NSMutableArray *sources=[NSMutableArray new],*targets=[NSMutableArray new];
            for(NSString *p in record.state[@"sources"])[sources addObject:[NSURL fileURLWithPath:p]];
            for(NSString *p in record.state[@"targets"])[targets addObject:[NSURL fileURLWithPath:p isDirectory:YES]];
            if(!sources.count || !targets.count)continue;
            Desk *desk=[owner makeDrawer:computerURL() smoke:YES];
            if(!desk || desk.transferJob)continue;
            // Do not navigate to a substitute writable directory if a target is missing.
            desk.pendingCopyRecovery=record;
            [desk queueFileJob:sources targets:targets moving:NO clipboard:-1];
            desk.pendingCopyRecovery=nil;
        }
    }];
}
