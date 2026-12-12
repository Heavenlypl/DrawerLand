static NSError *wbUnderlyingPOSIX(NSError *error);

// A stalled SMB syscall is not a failed copy. Observe it without interrupting
// macOS or allowing another writer. This timer never calls the filesystem.
static const NSTimeInterval wbSMBCopyWaitSeconds=30.0;

@interface WBSMBCopyWatch : NSObject
@property(atomic) BOOL active;
@property(atomic) CFTimeInterval lastProgress;
@property(atomic) NSUInteger serial;
@property(atomic) BOOL sawStall;
@property BOOL announced; // main queue only
@property NSTimeInterval limit;
@property(copy) void (^changed)(BOOL);
-(void)begin;
-(void)progress;
-(BOOL)finish;
-(BOOL)needsVerification;
@end
@implementation WBSMBCopyWatch
-(instancetype)init {if((self=[super init]))_limit=wbSMBCopyWaitSeconds;return self;}
-(void)schedule:(NSUInteger)token after:(NSTimeInterval)seconds {
    __weak WBSMBCopyWatch *weakSelf=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(MAX(0.005,seconds)*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        WBSMBCopyWatch *self=weakSelf;
        if(!self || !self.active || self.serial!=token)return;
        NSTimeInterval remaining=self.limit-(CACurrentMediaTime()-self.lastProgress);
        if(remaining>0){[self schedule:token after:remaining];return;}
        self.sawStall=YES;
        if(!self.announced){self.announced=YES;if(self.changed)self.changed(YES);}
    });
}
-(void)begin {
    self.lastProgress=CACurrentMediaTime();
    self.sawStall=NO;self.serial++;
    self.active=YES;
    [self schedule:self.serial after:self.limit];
}
-(void)progress {
    if(!self.active)return;
    const CFTimeInterval earlier=self.lastProgress;
    self.lastProgress=CACurrentMediaTime();
    if(self.lastProgress-earlier>=self.limit)self.sawStall=YES;
    if(self.lastProgress-earlier<self.limit)return;
    NSUInteger token=self.serial;
    dispatch_async(dispatch_get_main_queue(),^{
        if(!self.active || self.serial!=token)return;
        if(self.announced){self.announced=NO;if(self.changed)self.changed(NO);}
        [self schedule:token after:self.limit];
    });
}
-(BOOL)needsVerification {
    return self.active && (self.sawStall || CACurrentMediaTime()-self.lastProgress>=self.limit);
}
-(BOOL)finish {
    BOOL stalled=[self needsVerification];
    self.active=NO;
    NSUInteger token=self.serial;
    dispatch_async(dispatch_get_main_queue(),^{
        if(self.active || self.serial!=token)return;
        if(self.announced){self.announced=NO;if(self.changed)self.changed(NO);}
    });
    return stalled;
}
@end

// Read only the kernel mount table, never touch a potentially dead mount.
// A symlink target is handled by the worker's later identity check.
static NSSet<NSString *> *wbSMBCopyMountRoots(void) {
    int count=getfsstat(NULL,0,MNT_NOWAIT);
    if(count<=0 || count>16384)return [NSSet set];
    size_t slots=(size_t)count+8;
    struct statfs *entries=calloc(slots,sizeof(*entries));
    if(!entries)return [NSSet set];
    int seen=getfsstat(entries,(int)(slots*sizeof(*entries)),MNT_NOWAIT);
    NSMutableSet *roots=[NSMutableSet new];
    for(int i=0;i<seen && i<(int)slots;i++){
        struct statfs *entry=&entries[i];
        if(strcmp(entry->f_fstypename,"smbfs"))continue;
        NSString *root=[NSFileManager.defaultManager stringWithFileSystemRepresentation:entry->f_mntonname
            length:strnlen(entry->f_mntonname,sizeof entry->f_mntonname)];
        if(root.length>1)[roots addObject:root.stringByStandardizingPath];
    }
    free(entries);
    return roots;
}
static BOOL wbSMBCopyPathOnShare(NSURL *url,NSSet<NSString *> *roots) {
    NSString *path=url.path.stringByStandardizingPath;
    for(NSString *root in roots)
        if([path isEqual:root] || [path hasPrefix:[root stringByAppendingString:@"/"]])return YES;
    return NO;
}
static BOOL wbSMBCopyConnectivityError(NSError *error) {
    NSInteger n=wbUnderlyingPOSIX(error).code;
    return n==ENETDOWN || n==ENETUNREACH || n==ENETRESET || n==ETIMEDOUT ||
           n==ECONNRESET || n==ECONNABORTED || n==ENOTCONN || n==ESTALE ||
           n==EHOSTDOWN || n==EHOSTUNREACH || n==EPIPE || n==EIO;
}
