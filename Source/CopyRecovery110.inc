// Recovery journal is local. The staging payload stays on the validated destination volume.
@interface WBCopyRecovery : NSObject
@property NSURL *recordURL;
@property NSMutableDictionary *state;
@property NSMutableDictionary *entries;
@property BOOL recovering;
@property(atomic) BOOL requestedQueue;
-(BOOL)save:(NSError **)error;
@end
@implementation WBCopyRecovery
-(BOOL)save:(NSError **)error {
    self.state[@"entries"]=self.entries;
    self.state[@"queued"]=@(self.requestedQueue);
    NSData *data=[NSPropertyListSerialization dataWithPropertyList:self.state format:NSPropertyListBinaryFormat_v1_0 options:0 error:error];
    return data && [data writeToURL:self.recordURL options:NSDataWritingAtomic error:error];
}
@end
static NSURL *wbRecoveryHomeOverride;
static NSURL *wbRecoveryHome(void) {
    if(wbRecoveryHomeOverride)return wbRecoveryHomeOverride;
    return [[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"DrawerLand/CopyRecovery110" isDirectory:YES];
}
static NSArray *wbRecPaths(NSArray<NSURL *> *urls) {
    NSMutableArray *out=[NSMutableArray new];
    for(NSURL *u in urls)if(u.isFileURL && u.path.length)[out addObject:u.path.stringByStandardizingPath];
    return out;
}
static WBCopyRecovery *wbRecoveryNew(NSArray *src,NSArray *dirs,NSError **err) {
    NSURL *home=wbRecoveryHome();
    if(![NSFileManager.defaultManager createDirectoryAtURL:home withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:err])return nil;
    WBCopyRecovery *rec=[WBCopyRecovery new];
    rec.recordURL=[home URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"plist"]];
    rec.entries=[NSMutableDictionary new];
    rec.state=[@{@"v":@1,@"started":NSDate.date,@"sources":wbRecPaths(src),@"targets":wbRecPaths(dirs)} mutableCopy];
    return [rec save:err]?rec:nil;
}
static NSURL *wbRecoveryFlagURL(WBCopyRecovery *rec) {
    return [rec.recordURL URLByAppendingPathExtension:@"queued"];
}
static void wbRecoverySaveQueueChoice(WBCopyRecovery *rec,BOOL queued) {
    [(queued?@"1":@"0") writeToURL:wbRecoveryFlagURL(rec) atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
static BOOL wbRecoveryValidPaths(id values) {
    if(![values isKindOfClass:NSArray.class] || ![values count])return NO;
    for(id s in values)if(![s isKindOfClass:NSString.class] || ![s hasPrefix:@"/"] || ![s isEqual:[s stringByStandardizingPath]])return NO;
    return YES;
}
static NSArray<WBCopyRecovery *> *wbRecoveryPending(void) {
    NSURL *home=wbRecoveryHome();
    NSMutableArray *found=[NSMutableArray new];
    NSArray<NSURL *> *urls=[NSFileManager.defaultManager contentsOfDirectoryAtURL:home includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];
    for(NSURL *u in urls) {
        struct stat st;
        if(![u.pathExtension isEqualToString:@"plist"] || lstat(u.fileSystemRepresentation,&st) || !S_ISREG(st.st_mode) || st.st_size>64*1024*1024)continue;
        id raw=[NSDictionary dictionaryWithContentsOfURL:u];
        if(![raw isKindOfClass:NSDictionary.class] || ![raw[@"v"] isEqual:@1] ||
           ![raw[@"started"] isKindOfClass:NSDate.class] || !wbRecoveryValidPaths(raw[@"sources"]) || !wbRecoveryValidPaths(raw[@"targets"]) ||
           ![raw[@"entries"] isKindOfClass:NSDictionary.class] || [raw[@"cancelledDuringUncertainSMB"] isEqual:@YES])continue;
        WBCopyRecovery *rec=[WBCopyRecovery new];
        rec.recordURL=u;rec.state=[raw mutableCopy];rec.entries=[raw[@"entries"] mutableCopy];rec.recovering=YES;
        NSString *flag=[NSString stringWithContentsOfURL:wbRecoveryFlagURL(rec) encoding:NSUTF8StringEncoding error:nil];
        rec.requestedQueue=flag.length?[flag isEqual:@"1"]:[raw[@"queued"] boolValue];[found addObject:rec];
    }
    [found sortUsingComparator:^NSComparisonResult(WBCopyRecovery *a,WBCopyRecovery *b){return [a.state[@"started"] compare:b.state[@"started"]];}];
    return found;
}
static NSString *wbRecoveryKey(NSURL *u,NSURL *dir) {
    NSData *data=[NSPropertyListSerialization dataWithPropertyList:@[u.path.stringByStandardizingPath,dir.path.stringByStandardizingPath] format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];CC_SHA256(data.bytes,(CC_LONG)data.length,hash);
    NSMutableString *hex=[NSMutableString new];for(NSUInteger i=0;i<sizeof hash;i++)[hex appendFormat:@"%02x",hash[i]];
    return hex;
}
static NSDictionary *wbRecoveryIdentity(NSURL *u,BOOL contents) {
    struct stat s; struct statfs fs;
    if(lstat(u.fileSystemRepresentation,&s))return nil;
    NSURL *mountProbe=S_ISLNK(s.st_mode)?u.URLByDeletingLastPathComponent:u;
    if(statfs(mountProbe.fileSystemRepresentation,&fs))return nil;
    NSString *mount=[NSString stringWithUTF8String:fs.f_mntonname]?:@"";
    NSString *device=[NSString stringWithUTF8String:fs.f_mntfromname]?:@"";
    NSString *type=[NSString stringWithUTF8String:fs.f_fstypename]?:@"";
    NSString *volume=nil;[mountProbe getResourceValue:&volume forKey:NSURLVolumeUUIDStringKey error:nil];
    NSString *path=u.URLByResolvingSymlinksInPath.path?:u.path;
    if(S_ISLNK(s.st_mode))path=u.path;
    NSMutableDictionary *idn=[@{@"path":path,@"mount":mount,@"device":device,@"fs":type,
        @"volume":volume?:@"",@"inode":@((uint64_t)s.st_ino),@"type":@(s.st_mode&S_IFMT)} mutableCopy];
    if(contents){
        idn[@"size"]=@(s.st_size);
        idn[@"mtime"]=@(s.st_mtimespec.tv_sec);idn[@"ns"]=@(s.st_mtimespec.tv_nsec);
    }
    return idn;
}
static NSError *wbRecError(NSString *key) { return copyError(DL(key)); }
static NSMutableDictionary *wbRecoveryRow(WBCopyJob *job,NSURL *u,NSURL *dir) {
    id row=job.recovery.entries[wbRecoveryKey(u,dir)];
    return [row isKindOfClass:NSDictionary.class]?[row mutableCopy]:[NSMutableDictionary new];
}
static BOOL wbRecoveryPut(WBCopyJob *job,NSURL *u,NSURL *dir,NSDictionary *row,NSError **err) {
    if(!job.recovery)return YES;
    NSString *key=wbRecoveryKey(u,dir);
    id previous=job.recovery.entries[key];
    job.recovery.entries[key]=row;
    if([job.recovery save:err])return YES;
    job.recovery.entries[key]=previous;
    return NO;
}
static BOOL wbRecoveryPrepare(WBCopyJob *job,NSURL *u,NSURL *dir,NSError **err) {
    if(!job.recovery)return YES;
    NSMutableDictionary *row=wbRecoveryRow(job,u,dir);
    NSDictionary *src=wbRecoveryIdentity(u,YES),*dst=wbRecoveryIdentity(dir,NO);
    NSDictionary *sourceAnchors=job.recovery.state[@"sourceAnchors"],*targetAnchors=job.recovery.state[@"targetAnchors"];
    id initialSrc=sourceAnchors[u.path.stringByStandardizingPath],initialDst=targetAnchors[dir.path.stringByStandardizingPath];
    if((job.recovery.recovering && ((!row[@"source"]&&!initialSrc) || (!row[@"volume"]&&!initialDst))) ||
       (initialSrc && ![initialSrc isEqual:src]) || (initialDst && ![initialDst isEqual:dst])){
        if(err)*err=wbRecError(@"recovery.changed");return NO;
    }
    if(!src || !dst || ![dst[@"type"] isEqual:@(S_IFDIR)] ||
       (row[@"source"] && ![row[@"source"] isEqual:src]) || (row[@"volume"] && ![row[@"volume"] isEqual:dst])){
        if(err)*err=wbRecError(@"recovery.changed");return NO;
    }
    if(!row[@"source"]){row[@"source"]=src;row[@"volume"]=dst;return wbRecoveryPut(job,u,dir,row,err);}
    return YES;
}
static NSURL *wbRecStageFromRow(NSDictionary *row,NSURL *dir) {
    NSString *name=row[@"staging"];
    if(![name isKindOfClass:NSString.class] || ![name hasPrefix:@".workbench-copy-"] || ![name.lastPathComponent isEqual:name] || !row[@"stageID"])return nil;
    NSURL *stage=[dir URLByAppendingPathComponent:name isDirectory:YES];
    NSDictionary *actual=wbRecoveryIdentity(stage,NO);
    return [actual[@"type"] isEqual:@(S_IFDIR)] && [row[@"stageID"] isEqual:actual]?stage:nil;
}
static id wbRecDigest(NSURL *url,WBCopyJob *job) {
    int fd=open(url.fileSystemRepresentation,O_RDONLY|O_NOFOLLOW|O_NONBLOCK);
    if(fd<0)return nil;
    struct stat before,after;
    if(fstat(fd,&before) || !S_ISREG(before.st_mode)){close(fd);return nil;}
    CC_SHA256_CTX hash;CC_SHA256_Init(&hash);
    unsigned char buf[64*1024],digest[CC_SHA256_DIGEST_LENGTH];
    ssize_t n=0;BOOL ok=YES;
    while((n=read(fd,buf,sizeof buf))>0){ 
        if(job.cancelled){ok=NO;break;}
        CC_SHA256_Update(&hash,buf,(CC_LONG)n);
    }
    ok=ok && n==0 && !fstat(fd,&after) && wbSameIdentity(&before,&after);
    close(fd);if(!ok)return nil;
    CC_SHA256_Final(digest,&hash);
    return [NSData dataWithBytes:digest length:sizeof digest];
}
static NSString *wbRecoveryRestoredName(WBCopyJob *job,NSURL *u,NSURL *dir) {
    if(!job.recovery.recovering)return nil;
    id name=wbRecoveryRow(job,u,dir)[@"destination"];
    if(![name isKindOfClass:NSString.class] || ![name length] ||
       ![[name lastPathComponent] isEqual:name] || [name isEqual:@"."] || [name isEqual:@".."])return nil;
    return name;
}
static NSString *wbRecoveryDecisionDetail(WBCopyJob *job,NSURL *u,NSURL *dir,NSURL *dest) {
    if(!job.recovery.recovering || ![wbRecoveryRow(job,u,dir)[@"phase"] isEqual:@"publishing"])return nil;
    NSData *a=wbRecDigest(u,job),*b=wbRecDigest(dest,job);
    NSString *answer=DL((!a||!b)?@"recovery.hash_unknown":[a isEqual:b]?@"recovery.hash_same":@"recovery.hash_different");
    return [NSString stringWithFormat:@"%@\n%@",DL(@"recovery.ambiguous"),answer];
}
static int wbRecoveryLeafCopy(NSURL *from,NSURL *to,WBCopyJob *job,copyfile_flags_t flags) {
    copyfile_state_t st=copyfile_state_alloc();
    if(!st)return ENOMEM;
    unsigned int bs=512*1024;
    copyfile_state_set(st,COPYFILE_STATE_STATUS_CB,(const void *)wbCopyStatus);
    copyfile_state_set(st,COPYFILE_STATE_STATUS_CTX,(__bridge const void *)job);
    copyfile_state_set(st,COPYFILE_STATE_BSIZE,&bs);
    job.lastCopied=0;
    int code=copyfile(from.fileSystemRepresentation,to.fileSystemRepresentation,st,flags);
    int failure=errno;copyfile_state_free(st);
    return code?(failure?:EIO):0;
}
static BOOL wbRecoveryTree(NSURL *src,NSURL *staged,NSURL *privateStage,WBCopyJob *job,NSUInteger depth,NSError **err) {
    [job waitForQueueBoundary]; [job waitIfPaused];
    if(job.cancelled || depth>512){if(err)*err=wbFileError(job.cancelled?ECANCELED:ELOOP,src);return NO;}
    struct stat before,old;
    if(lstat(src.fileSystemRepresentation,&before)){if(err)*err=wbFileError(errno,src);return NO;}
    BOOL present=lstat(staged.fileSystemRepresentation,&old)==0;
    if(!present && errno!=ENOENT){if(err)*err=wbFileError(errno,staged);return NO;}
    if(S_ISDIR(before.st_mode)) {
        if(present && !S_ISDIR(old.st_mode)){if(err)*err=wbRecError(@"recovery.changed");return NO;}
        if(!present && mkdir(staged.fileSystemRepresentation,0700)){if(err)*err=wbFileError(errno,staged);return NO;}
        // Restore only owner access to our own private staging during replay.
        if(present && chmod(staged.fileSystemRepresentation,0700)){if(err)*err=wbFileError(errno,staged);return NO;}
        NSArray *children=[NSFileManager.defaultManager contentsOfDirectoryAtPath:src.path error:err];
        if(!children)return NO;
        if(present){
            NSArray *known=[NSFileManager.defaultManager contentsOfDirectoryAtPath:staged.path error:err];
            if(!known)return NO;
            NSSet *wanted=[NSSet setWithArray:children];
            for(NSString *file in known)if(![wanted containsObject:file]){if(err)*err=wbRecError(@"recovery.changed");return NO;}
        }
        for(NSString *file in children) {
            // Retain a child's error before draining its per-entry autorelease pool.
            // Passing the caller's autoreleasing out pointer through the pool would
            // hand a dangling NSError to the outer worker on cancellation or failure.
            NSError *childError=nil;
            BOOL copied;
            @autoreleasepool {
                copied=wbRecoveryTree([src URLByAppendingPathComponent:file],
                    [staged URLByAppendingPathComponent:file],privateStage,job,depth+1,err?&childError:NULL);
            }
            if(!copied){if(err)*err=childError;return NO;}
        }
        int meta=wbRecoveryLeafCopy(src,staged,job,COPYFILE_METADATA|COPYFILE_NOFOLLOW);
        if(meta){if(err)*err=wbFileError(meta,src);return NO;}
        return YES;
    }
    if(!S_ISREG(before.st_mode) && !S_ISLNK(before.st_mode)){if(err)*err=wbFileError(ENOTSUP,src);return NO;}
    if(present) {
        if((old.st_mode&S_IFMT)!=(before.st_mode&S_IFMT) || !wbSameContents(src,staged,job)){
            if(err)*err=wbRecError(@"recovery.changed");return NO;
        }
        // Completed staging is never re-copied; refresh metadata separately.
        if(S_ISREG(before.st_mode)){
            int meta=wbRecoveryLeafCopy(src,staged,job,COPYFILE_METADATA|COPYFILE_NOFOLLOW);
            if(meta){if(err)*err=wbFileError(meta,src);return NO;}
            unsigned long long bytes=job.bytes;if(wbAddTransferAmount(&bytes,(unsigned long long)MAX(before.st_size,0)))job.bytes=bytes;
        }
        wbTransferStagedFile(job);return YES;
    }
    NSURL *fragment=[privateStage URLByAppendingPathComponent:[@".fragment-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    int code=wbRecoveryLeafCopy(src,fragment,job,COPYFILE_ALL|COPYFILE_NOFOLLOW|COPYFILE_EXCL);
    if(code){if(err)*err=wbFileError(job.cancelled?ECANCELED:code,src);[NSFileManager.defaultManager removeItemAtURL:fragment error:nil];return NO;}
    struct stat after;
    if(lstat(src.fileSystemRepresentation,&after) || !wbSameIdentity(&before,&after)){
        [NSFileManager.defaultManager removeItemAtURL:fragment error:nil];if(err)*err=wbRecError(@"recovery.changed");return NO;
    }
    if(S_ISREG(before.st_mode)){
        int fd=open(fragment.fileSystemRepresentation,O_RDONLY|O_NOFOLLOW|O_NONBLOCK);
        if(fd<0 || fsync(fd)){int failure=errno;if(fd>=0)close(fd);[NSFileManager.defaultManager removeItemAtURL:fragment error:nil];if(err)*err=wbFileError(failure,fragment);return NO;}
        close(fd);
    }
    if(job.cancelled || !wbRenameNew(fragment,staged,err)){[NSFileManager.defaultManager removeItemAtURL:fragment error:nil];return NO;}
    wbTransferStagedFile(job);return YES;
}
static NSURL *wbRecoverableCopy(NSURL *src,NSURL *target,NSString *name,WBCopyJob *job,const struct stat *replace,NSError **err) {
    if(!prepareCloudSource(src,job,err) || !legitimateFileTarget(src,target,err) || !wbRecoveryPrepare(job,src,target,err))return nil;
    NSMutableDictionary *row=wbRecoveryRow(job,src,target);
    NSURL *stage=wbRecStageFromRow(row,target);
    if(row[@"staging"] && !stage){if(err)*err=wbRecError(@"recovery.changed");return nil;}
    if(!stage) {
        stage=wbTransferStage(target,err);
        if(!stage)return nil;
        row[@"staging"]=stage.lastPathComponent;row[@"stageID"]=wbRecoveryIdentity(stage,NO);
    }
    NSURL *dest=[target URLByAppendingPathComponent:name?:src.lastPathComponent];
    if(wbFileExists([stage URLByAppendingPathComponent:wbRollbackName])){
        // A non-atomic legacy replacement stopped between renames. Never delete its preserved original.
        if(err)*err=copyError([NSString stringWithFormat:DL(@"recovery.rollback"),stage.path]);return nil;
    }
    NSString *payload=[row[@"payload"] isKindOfClass:NSString.class]?row[@"payload"]:@".payload";
    if(![payload.lastPathComponent isEqual:payload] || ![payload hasPrefix:@".payload"]){if(err)*err=wbRecError(@"recovery.changed");return nil;}
    // An atomic swap may have left the *old* target in the prior staged payload.
    // On a publishing retry never reuse that payload as the transfer's new copy.
    if([row[@"phase"] isEqual:@"publishing"] && wbFileExists(dest))
        payload=[@".payload-" stringByAppendingString:NSUUID.UUID.UUIDString];
    row[@"payload"]=payload;row[@"destination"]=dest.lastPathComponent;row[@"phase"]=@"copying";
    if(!row[@"stageID"] || !wbRecoveryPut(job,src,target,row,err))return nil;
    // Keep an isolated copy tree in the stage, so a crash after a child's rename is unambiguous there.
    NSURL *tree=[stage URLByAppendingPathComponent:payload];
    if(!wbRecoveryTree(src,tree,stage,job,0,err))return nil;
    [job waitForQueueBoundary]; [job waitIfPaused];if(job.cancelled)return nil;
    if(!wbRecoveryPrepare(job,src,target,err))return nil;
    row[@"phase"]=@"publishing";
    if(!wbRecoveryPut(job,src,target,row,err))return nil;
    // If overwrite requires an old-to-backup step on this volume, the durable
    // publishing record and the retained stage allow it to be recovered manually.
    NSURL *out=publishFile(tree,dest,target,stage,replace,NO,err);
    if(!out)return nil;
    if([job.smbWatch needsVerification]){
        if(!wbRecoveryPrepare(job,src,target,err))return nil;
        struct stat sourceStat,destStat;
        BOOL readable=!lstat(src.fileSystemRepresentation,&sourceStat) &&
                      !lstat(dest.fileSystemRepresentation,&destStat);
        BOOL identical=NO;
        if(readable && S_ISREG(sourceStat.st_mode) && S_ISREG(destStat.st_mode)){
            NSData *from=wbRecDigest(src,job),*to=wbRecDigest(dest,job);
            identical=from && [from isEqual:to] && wbTransferPathUnchanged(dest,&destStat);
        } else if(readable) {
            identical=wbSameContents(src,dest,job);
        }
        if(!identical || !wbRecoveryPrepare(job,src,target,err)){
            if(err && !*err)*err=wbRecError(@"recovery.smb_conflict");return nil;
        }
    }
    row[@"phase"]=@"done";
    if(!wbRecoveryPut(job,src,target,row,nil)){
        job.recoveryPreserve=YES;
        // Publication did succeed. Keep the prior durable record to allow explicit reconciliation.
        return out;
    }
    NSURL *verifiedStage=job.smbWatch.active?wbRecStageFromRow(row,target):stage;
    if(verifiedStage)[NSFileManager.defaultManager removeItemAtURL:verifiedStage error:nil];
    return out;
}
static BOOL wbRecoveryFinishItem(WBCopyJob *job,NSURL *u,NSURL *dir,NSError **err) {
    if(!job.recovery)return YES;
    NSMutableDictionary *row=wbRecoveryRow(job,u,dir);
    NSURL *stage=wbRecStageFromRow(row,dir);
    if(stage && wbFileExists([stage URLByAppendingPathComponent:wbRollbackName])){
        job.recoveryPreserve=YES;if(err)*err=copyError([NSString stringWithFormat:DL(@"recovery.rollback"),stage.path]);return NO;
    }
    row[@"phase"]=@"done";
    if(!wbRecoveryPut(job,u,dir,row,err)){job.recoveryPreserve=YES;return NO;}
    if(stage)[NSFileManager.defaultManager removeItemAtURL:stage error:nil];
    return YES;
}
static void wbRecoveryCloseJob(WBCopyJob *job) {
    if(!job.recovery)return;
    if(job.smbUncertainCancel && job.cancelled){
        // Keep the journal and any rollback files for manual inspection, but
        // never present the explicit cancellation as an unexpected quit.
        job.recovery.state[@"cancelledDuringUncertainSMB"]=@YES;
        [job.recovery save:nil];
        return;
    }
    if(job.recoveryPreserve)return;
    if(job.cancelled)for(NSString *dir in job.recovery.state[@"targets"]){
        NSURL *d=[NSURL fileURLWithPath:dir isDirectory:YES];
        for(NSString *path in job.recovery.state[@"sources"]){
            NSMutableDictionary *row=wbRecoveryRow(job,[NSURL fileURLWithPath:path],d);
            if(row[@"volume"] && ![row[@"volume"] isEqual:wbRecoveryIdentity(d,NO)]){job.recoveryPreserve=YES;continue;}
            NSURL *st=wbRecStageFromRow(row,d);
            if(st && wbFileExists([st URLByAppendingPathComponent:wbRollbackName])){job.recoveryPreserve=YES;continue;}
            if(st)[NSFileManager.defaultManager removeItemAtURL:st error:nil];
        }
    }
    if(!job.recoveryPreserve){
        [NSFileManager.defaultManager removeItemAtURL:job.recovery.recordURL error:nil];
        [NSFileManager.defaultManager removeItemAtURL:wbRecoveryFlagURL(job.recovery) error:nil];
    }
}
