#pragma once
// Merge only plain directories, without touching their existing metadata or following aliases.
static BOOL wbMergeDirectory(NSURL *url, const struct stat *st) {
    if(!S_ISDIR(st->st_mode))return NO;
    NSNumber *package=nil;
    [url getResourceValue:&package forKey:NSURLIsPackageKey error:nil];
    return !package.boolValue;
}
static NSArray<NSDictionary *> *wbMergeCopyChildren(WBCopyJob *job,NSURL *source,NSURL *into,NSURL *existing,NSError **err) {
    if(!legitimateFileTarget(source,into,err))return nil;
    NSDictionary *anchor=wbRecoveryIdentity(existing,NO),*origin=wbRecoveryIdentity(source,YES);
    if(![anchor[@"type"] isEqual:@(S_IFDIR)] || ![origin[@"type"] isEqual:@(S_IFDIR)] ||
       [origin[@"path"] isEqual:anchor[@"path"]]){
        if(err)*err=wbRecError(@"recovery.changed");return nil;
    }
    NSMutableDictionary *row=wbRecoveryRow(job,source,into);
    if(row[@"mergeTarget"] && ![row[@"mergeTarget"] isEqual:anchor]){
        if(err)*err=wbRecError(@"recovery.changed");return nil;
    }
    NSArray<NSString *> *names=[NSFileManager.defaultManager contentsOfDirectoryAtPath:source.path error:err];
    if(!names)return nil;
    if(![anchor isEqual:wbRecoveryIdentity(existing,NO)] || ![origin isEqual:wbRecoveryIdentity(source,YES)]){
        if(err)*err=wbRecError(@"recovery.changed");return nil;
    }
    NSMutableArray *out=[NSMutableArray new];
    NSDictionary *parent=@{@"source":source,@"target":existing,@"original":origin,@"volume":anchor};
    for(NSString *name in names){
        if(!name.length || ![name.lastPathComponent isEqual:name] || [name isEqual:@"."] || [name isEqual:@".."]){
            if(err)*err=wbRecError(@"recovery.changed");return nil;
        }
        NSDictionary *task=@{@"source":[source URLByAppendingPathComponent:name],@"target":existing,@"parent":parent};
        [out addObject:task];
    }
    if(job.recovery){
        row[@"mergeTarget"]=anchor;
        row[@"phase"]=@"merging";
        if(!wbRecoveryPut(job,source,into,row,err))return nil;
    }
    return out;
}
static BOOL wbMergeGuardTask(WBCopyJob *job, NSDictionary *task, NSError **err) {
    NSDictionary *parent=task[@"parent"];
    if(!parent)return YES;
    NSURL *u=task[@"source"],*d=task[@"target"];
    if(![parent[@"original"] isEqual:wbRecoveryIdentity(parent[@"source"],YES)] ||
       ![parent[@"volume"] isEqual:wbRecoveryIdentity(d,NO)]){
        if(err)*err=wbRecError(@"recovery.changed");return NO;
    }
    if(job.recovery){
        NSMutableDictionary *r=wbRecoveryRow(job,u,d);
        if(!r[@"source"]){
            NSDictionary *src=wbRecoveryIdentity(u,YES);
            if(!src){if(err)*err=wbRecError(@"recovery.changed");return NO;}
            r[@"source"]=src;r[@"volume"]=parent[@"volume"];
            return wbRecoveryPut(job,u,d,r,err);
        }
    }
    return YES;
}
static void wbAppendCopyReport(NSMutableArray *rows,NSURL *source,NSURL *destination,NSString *reason) {
    if(!source.path || !destination.path)return;
    [rows addObject:@{@"source":source.path,@"destination":destination.path,@"reason":reason?:DL(@"ui.unknown")}];
}

static BOOL wbVerifiedCopyDuplicate(NSURL *u,NSURL *dest,const struct stat *a,const struct stat *b,WBCopyJob *job) {
    if(!S_ISREG(a->st_mode)||!S_ISREG(b->st_mode)||a->st_size!=b->st_size || job.cancelled)return NO;
    NSNumber *aCloud=nil,*bCloud=nil;
    [u getResourceValue:&aCloud forKey:NSURLIsUbiquitousItemKey error:nil];
    [dest getResourceValue:&bCloud forKey:NSURLIsUbiquitousItemKey error:nil];
    if((aCloud.boolValue && !cloudLocalData(u)) || (bCloud.boolValue && !cloudLocalData(dest)))return NO;
    NSData *src=wbRecDigest(u,job),*dst=wbRecDigest(dest,job);
    struct stat aa,bb;
    return src && dst && !job.cancelled && !lstat(u.fileSystemRepresentation,&aa) && !lstat(dest.fileSystemRepresentation,&bb) &&
      wbSameIdentity(a,&aa) && wbSameIdentity(b,&bb) && [src isEqual:dst];
}

static void wbAppendCopyReportTree(NSMutableArray *rows,NSURL *u,NSURL *dest,NSString *reason,WBCopyJob *job,NSUInteger depth) {
    struct stat s;
    if(!job.cancelled && depth<128 && !lstat(u.fileSystemRepresentation,&s) && wbMergeDirectory(u,&s)) {
        NSArray<NSString *> *names=[NSFileManager.defaultManager contentsOfDirectoryAtPath:u.path error:nil];
        if(names.count){
            for(NSString *n in names){
                if(job.cancelled)break;
                if(![n.lastPathComponent isEqual:n] || [n isEqual:@"."] || [n isEqual:@".."])continue;
                wbAppendCopyReportTree(rows,[u URLByAppendingPathComponent:n],[dest URLByAppendingPathComponent:n],reason,job,depth+1);
            }
            return;
        }
    }
    wbAppendCopyReport(rows,u,dest,reason);
}
