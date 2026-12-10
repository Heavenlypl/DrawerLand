-(BOOL)canRenameSelection {
    NSDictionary *entry=[self contextOpenEntry]; NSURL *u=entry[@"url"];
    return u.isFileURL && !entry[@"volume"] && self.directory.isFileURL && self.pane.superview &&
       !self.shortcutRenameBusy && !self.transferJob && !self.deleteBusy && !self.fileDecisionIsConfirmation && !self.window.attachedSheet;
}
-(void)renameSelected:(id)sender {
    if(![self canRenameSelection]){NSBeep();return;}
    NSURL *old=[self contextOpenEntry][@"url"],*parent=self.directory;
    NSUInteger locationRevision=self.pathRevision;
    NSAlert *prompt=[NSAlert new]; prompt.messageText=DL(@"keys.rename");
    [prompt addButtonWithTitle:DL(@"keys.rename")]; [prompt addButtonWithTitle:DL(@"ui.cancel")];
    NSTextField *field=[[NSTextField alloc] initWithFrame:NSMakeRect(0,0,320,26)];
    field.stringValue=old.lastPathComponent; field.accessibilityLabel=DL(@"keys.rename");
    prompt.accessoryView=field; [prompt.window setInitialFirstResponder:field];
    __weak Desk *owner=self;
    [prompt beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result){
        Desk *desk=owner;
        if(!desk || result!=NSAlertFirstButtonReturn || !desk.pane.superview || desk.pathRevision!=locationRevision)return;
        NSString *name=[field.stringValue copy];
        if([name isEqualToString:old.lastPathComponent])return;
        if(!wbValidNewFolderName(name)){[desk showFileIssue:DL(@"keys.rename_failed") detail:DL(@"keys.bad_name")];return;}
        NSURL *newURL=[parent URLByAppendingPathComponent:name];
        desk.shortcutRenameBusy=YES; activeFileJobs++;
        dispatch_async(copyQueue,^{
            NSError *error=nil;
            BOOL ok=wbRenameNew(old,newURL,&error);
            dispatch_async(dispatch_get_main_queue(),^{
                desk.shortcutRenameBusy=NO; activeFileJobs--;
                if(!ok){[desk showFileIssue:DL(@"keys.rename_failed") detail:error.localizedDescription];return;}
                [folderCache removeObjectForKey:parent.path]; wbInvalidateShareWork(parent.path);
                if(desk.didCopyItems)desk.didCopyItems(parent,@[newURL]);
                if(desk.pane.superview && desk.pathRevision==locationRevision)
                    [desk navigate:parent remember:NO completion:^(BOOL refreshed){if(refreshed)[desk selectCopiedURLs:@[newURL]];}];
            });
        });
    }];
    [field selectText:nil];
}
-(void)moveClipboardHere:(id)sender {
    NSPasteboard *pb=NSPasteboard.generalPasteboard;
    NSInteger generation=pb.changeCount;
    NSArray *urls=fileURLs(pb);
    if(!self.directory.isFileURL || !urls.count){NSBeep();return;}
    [self queueFileJob:urls into:self.directory moving:YES clipboard:generation];
}
-(void)duplicateSelected:(id)sender {
    NSArray *urls=[self selectedFileURLs];
    if(!self.directory.isFileURL || !urls.count){NSBeep();return;}
    [self queueFileJob:urls targets:@[self.directory] moving:NO clipboard:-1 duplicating:YES];
}

