-(BOOL)canBeginExternalListerDrop {
    return self.pane.superview && !self.transferJob && !self.deleteBusy && !self.newFolderBusy &&
           !self.shortcutRenameBusy && !self.fileDecisionIsConfirmation && !self.externalDropPending;
}
-(void)showBrowserImageDropIssue:(NSString *)detail {
    if(!self.pane.superview)return;
    self.status.stringValue=DL(@"browser.image_failure");
    self.status.toolTip=detail;
    [self showFileIssue:self.status.stringValue detail:detail];
}
-(void)finishBrowserImageDrop:(NSArray<NSURL *> *)files into:(NSURL *)dst stage:(WBExternalDropStage *)stage error:(NSError *)error {
    self.externalDropPending=NO; if(activeFileJobs)activeFileJobs--;
    if(!self.pane.superview)return;
    if(error || !files.count){
        [self showBrowserImageDropIssue:(error?:wbImageDropError(@"browser.image_not_received")).localizedDescription];
        return;
    }
    if(![self queueStagedListerCopies:files into:dst stage:stage])
        [self showBrowserImageDropIssue:DL(@"browser.image_busy")];
}
-(BOOL)receiveBrowserImageDrop:(NSPasteboard *)pb into:(NSURL *)dst {
    NSArray<NSFilePromiseReceiver *> *promises=wbPromisedImageReceivers(pb);
    NSPasteboardType type=[pb availableTypeFromArray:wbRawImageDropTypes()];
    if(!promises.count && !type)return NO;
    if(![self canBeginExternalListerDrop]){
        [self showBrowserImageDropIssue:DL(@"browser.image_busy")];
        return NO;
    }
    NSError *error=nil;
    WBExternalDropStage *stage=[WBExternalDropStage create:&error];
    if(!stage){
        [self showBrowserImageDropIssue:[NSString stringWithFormat:@"%@: %@", DL(@"browser.image_temp_failure"), error.localizedDescription?:@""]];
        return NO;
    }
    // This directory is captured now, not re-read when the browser finishes.
    self.externalDropPending=YES;activeFileJobs++;
    self.status.stringValue=DL(@"browser.image_receiving");
    NSData *bytes=type?[pb dataForType:type]:nil;
    if(bytes.length>wbExternalImageMaxBytes && promises.count)bytes=nil;
    NSString *sourceAddress=type?[pb stringForType:NSPasteboardTypeURL]:nil;
    NSURL *sourceURL=sourceAddress.length?[NSURL URLWithString:sourceAddress]:nil;
    void (^stageRaw)(void)=^{
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
            NSError *failure=nil;
            NSURL *file=wbStageRawBrowserImage(bytes,sourceURL,stage,&failure);
            dispatch_async(dispatch_get_main_queue(),^{
                [self finishBrowserImageDrop:file?@[file]:@[] into:dst stage:stage error:failure];
            });
        });
    };
    if(!promises.count){stageRaw();return YES;}
    NSOperationQueue *delivery=[NSOperationQueue new];
    delivery.name=@"DrawerLand browser image handoff";
    delivery.maxConcurrentOperationCount=1;
    delivery.qualityOfService=NSQualityOfServiceUtility;
    NSMutableArray<NSURL *> *files=[NSMutableArray array];
    NSMutableSet<NSString *> *received=[NSMutableSet set];
    __block NSUInteger expected=0, callbacks=0;
    __block BOOL done=NO;
    __block NSError *firstFailure=nil;
    for(NSFilePromiseReceiver *receiver in promises){
        [receiver receivePromisedFilesAtDestination:stage.directory options:@{} operationQueue:delivery reader:^(NSURL *file,NSError *failure){
            NSError *invalid=nil;
            NSURL *valid=failure?nil:wbValidatedPromisedImage(file,stage,&invalid);
            dispatch_async(dispatch_get_main_queue(),^{
                if(done)return;
                callbacks++;
                if(!firstFailure)firstFailure=failure?:invalid;
                if(valid){
                    NSString *key=valid.path.precomposedStringWithCanonicalMapping.lowercaseString;
                    if([received containsObject:key]){
                        if(!firstFailure)firstFailure=wbImageDropError(@"browser.image_duplicate_promise");
                    } else {
                        [received addObject:key];
                        [files addObject:valid];
                    }
                }
                if(callbacks>=expected){
                    done=YES;
                    if(!files.count && bytes.length){stageRaw();return;}
                    [self finishBrowserImageDrop:files into:dst stage:stage error:firstFailure];
                }
            });
        }];
        // fileNames is populated after requesting a promise. Legacy promises
        // can send multiple files with the same UTI.
        expected+=MAX(1,receiver.fileNames.count ?: receiver.fileTypes.count);
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,25*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        if(done)return;
        done=YES;
        if(!files.count && bytes.length){stageRaw();return;}
        [self finishBrowserImageDrop:@[] into:dst stage:stage error:wbImageDropError(@"browser.image_timeout")];
    });
    return YES;
}
-(NSDragOperation)listerDropOperation:(id<NSDraggingInfo>)info into:(NSURL *)dst {
    if(!dst.isFileURL || self.externalDropPending)return NSDragOperationNone;
    NSPasteboard *pb=info.draggingPasteboard;
    NSDragOperation mask=info.draggingSourceOperationMask;
    NSArray<NSURL *> *urls=wbListerFileURLs(pb);
    if(urls.count)return (mask&NSDragOperationCopy) && wbDragAllowsFolder(urls,dst)?NSDragOperationCopy:NSDragOperationNone;
    if([self canBeginExternalListerDrop] && (mask&NSDragOperationCopy) && wbHasImageDrag(pb))return NSDragOperationCopy;
    if([self canBeginExternalListerDrop] && wbBrowserPageURL(pb)){
        if(mask&NSDragOperationCopy)return NSDragOperationCopy;
        if(mask&NSDragOperationLink)return NSDragOperationLink;
    }
    return NSDragOperationNone;
}
-(BOOL)acceptListerDrop:(id<NSDraggingInfo>)info into:(NSURL *)dst {
    if([self listerDropOperation:info into:dst]==NSDragOperationNone)return NO;
    NSPasteboard *pb=info.draggingPasteboard;
    NSArray<NSURL *> *urls=wbListerFileURLs(pb);
    if(urls.count){[self queueCopies:urls into:dst];return YES;}
    if(wbHasImageDrag(pb))return [self receiveBrowserImageDrop:pb into:dst];
    NSURL *page=wbBrowserPageURL(pb);
    return page ? [self saveBrowserPage:page into:dst] : NO;
}
