// The caller is the original worker, and must only enter after the old
// copy/publish stack has fully returned. The existing journal remains the
// authority on reconnected volume and directory identity.
typedef NS_ENUM(NSInteger,WBSMBCopyOutcome) {
    WBSMBCopyCannotRetry, WBSMBCopyRetry, WBSMBCopyAlreadyPublished
};
static WBSMBCopyOutcome wbSMBCopyCheckBeforeRetry(WBCopyJob *job,NSURL *src,NSURL *dir,NSURL *dest,
       const struct stat *originalDestination,NSError **err) {
    if(job.cancelled || !job.recovery)return WBSMBCopyCannotRetry;
    if(!wbRecoveryPrepare(job,src,dir,err))return WBSMBCopyCannotRetry;
    NSMutableDictionary *row=wbRecoveryRow(job,src,dir);
    BOOL publishing=[row[@"phase"] isEqual:@"publishing"];
    NSURL *stage=wbRecStageFromRow(row,dir);
    if(row[@"staging"] && !stage){if(err)*err=wbRecError(@"recovery.changed");return WBSMBCopyCannotRetry;}
    if(stage){
        struct stat rollback;
        NSURL *backup=[stage URLByAppendingPathComponent:wbRollbackName];
        if(lstat(backup.fileSystemRepresentation,&rollback)==0){
            if(err)*err=copyError([NSString stringWithFormat:DL(@"recovery.rollback"),stage.path]);
            return WBSMBCopyCannotRetry;
        }
        if(errno!=ENOENT){if(err)*err=wbFileError(errno,backup);return WBSMBCopyCannotRetry;}
    }
    struct stat existing;
    if(lstat(dest.fileSystemRepresentation,&existing)!=0){
        int n=errno;
        if(n==ENOENT && !originalDestination && wbRecoveryPrepare(job,src,dir,err))return WBSMBCopyRetry;
        if(err && !*err)*err=n==ENOENT?wbRecError(@"recovery.changed"):wbFileError(n,dest);
        return WBSMBCopyCannotRetry;
    }
    if(!publishing){
        if(originalDestination && wbSameIdentity(originalDestination,&existing))return WBSMBCopyRetry;
        if(err)*err=wbRecError(@"recovery.smb_conflict");
        return WBSMBCopyCannotRetry;
    }
    // A publish might have committed even if the kernel returned an error.
    // An uncertain or different path is never overwritten by a retry.
    if(!S_ISREG(existing.st_mode) || ![row[@"destination"] isEqual:dest.lastPathComponent]){
        if(err)*err=wbRecError(@"recovery.smb_conflict");
        return WBSMBCopyCannotRetry;
    }
    NSData *from=wbRecDigest(src,job),*to=wbRecDigest(dest,job);
    if(job.cancelled || !from || ![from isEqual:to] || !wbTransferPathUnchanged(dest,&existing)){
        if(err)*err=wbRecError(@"recovery.smb_conflict");
        return WBSMBCopyCannotRetry;
    }
    if(!wbRecoveryPrepare(job,src,dir,err))return WBSMBCopyCannotRetry;
    if(!wbTransferPathUnchanged(dest,&existing)){
        if(err)*err=wbRecError(@"recovery.smb_conflict");return WBSMBCopyCannotRetry;
    }
    // Keep recovery evidence if publication cannot be recorded durably.
    if(!wbRecoveryFinishItem(job,src,dir,err))return WBSMBCopyCannotRetry;
    return WBSMBCopyAlreadyPublished;
}
