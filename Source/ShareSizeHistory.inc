// SMB sizes survive an app restart while the same share is still mounted.
// The on-disk cache contains hashed keys, timestamps and counts, never paths.
static NSURL *wbShareSizeCacheFile;
static dispatch_queue_t wbShareSizeCacheIO;
static NSMutableDictionary<NSString *,NSDictionary *> *wbPersistentShareSizes;
static const NSTimeInterval wbShareSizeFreshFor=600, wbShareSizeKeepFor=172800;
static BOOL wbShareSizeSaveScheduled,wbShareSizeCacheDirty;

static NSString *wbShareSizeKey(NSString *path,NSData *mount) {
    if(!path.length || !mount.length)return nil;
    NSMutableData *d=[mount mutableCopy]; const char zero=0;
    [d appendBytes:&zero length:1]; [d appendData:[path dataUsingEncoding:NSUTF8StringEncoding]];
    unsigned char hash[CC_SHA256_DIGEST_LENGTH]; CC_SHA256(d.bytes,(CC_LONG)d.length,hash);
    NSMutableString *s=[NSMutableString stringWithCapacity:sizeof(hash)*2];
    for(NSUInteger i=0;i<sizeof(hash);i++)[s appendFormat:@"%02x",hash[i]];
    return s;
}
static NSDictionary *wbReadShareSizes(NSURL *url) {
    NSNumber *size=nil;
    if(![url getResourceValue:&size forKey:NSURLFileSizeKey error:NULL] || size.unsignedLongLongValue>1024*1024)return @{};
    NSData *data=[NSData dataWithContentsOfURL:url options:0 error:NULL];
    if(!data || data.length>1024*1024)return @{};
    id p=[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL];
    if(![p isKindOfClass:NSDictionary.class] || [p count]>2000)return @{};
    NSMutableDictionary *out=[NSMutableDictionary dictionary];
    NSTimeInterval now=NSDate.date.timeIntervalSince1970;
    for(id key in p){
        id r=p[key];
        if(![key isKindOfClass:NSString.class] || [key length]!=64 || ![r isKindOfClass:NSDictionary.class])continue;
        id measured=r[@"at"], bytes=r[@"bytes"], date=r[@"date"];
        if(![measured isKindOfClass:NSNumber.class] || ![bytes isKindOfClass:NSNumber.class] ||
           ![date isKindOfClass:NSDate.class] || [bytes longLongValue]<0)continue;
        NSTimeInterval age=now-[measured doubleValue];
        if(!isfinite(age) || age < -30 || age>wbShareSizeKeepFor)continue;
        out[key]=@{@"at":measured,@"bytes":bytes,@"date":date};
    }
    return out;
}
static void wbWriteShareSizes(NSURL *file,NSDictionary *sizes) {
    if(!file || !sizes)return;
    NSFileManager *fm=NSFileManager.defaultManager;
    if(![fm createDirectoryAtURL:file.URLByDeletingLastPathComponent withIntermediateDirectories:YES
                     attributes:@{NSFilePosixPermissions:@0700} error:NULL])return;
    NSData *data=[NSPropertyListSerialization dataWithPropertyList:sizes format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    if(data.length)[data writeToURL:file options:NSDataWritingAtomic error:NULL];
}
static void wbFlushShareSizes(BOOL wait) {
    if(!wbShareSizeCacheIO || !wbShareSizeCacheFile || !wbPersistentShareSizes)return;
    NSURL *file=wbShareSizeCacheFile; NSDictionary *copy=[wbPersistentShareSizes copy];
    void (^save)(void)=^{wbWriteShareSizes(file,copy);};
    if(wait)dispatch_sync(wbShareSizeCacheIO,save); else dispatch_async(wbShareSizeCacheIO,save);
}
static void wbScheduleShareSizesSave(void) {
    if(!wbShareSizeCacheIO)return;
    wbShareSizeCacheDirty=YES;
    if(wbShareSizeSaveScheduled)return;
    wbShareSizeSaveScheduled=YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.35*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        wbShareSizeSaveScheduled=NO; wbFlushShareSizes(NO);
    });
}
static NSDictionary *wbShareSizeLookup(NSString *cacheKey,NSDate *listingDate,NSData *mount) {
    if(!cacheKey || ![listingDate isKindOfClass:NSDate.class])return nil;
    NSDictionary *r=wbPersistentShareSizes[cacheKey];
    if(![r[@"date"] isEqualToDate:listingDate])return nil;
    NSTimeInterval age=NSDate.date.timeIntervalSince1970-[r[@"at"] doubleValue];
    if(!isfinite(age) || age < -30 || age>wbShareSizeKeepFor)return nil;
    BOOL stale=age>=wbShareSizeFreshFor;
    return @{@"bytes":r[@"bytes"],@"partial":@NO,@"stale":@(stale),@"mount":mount,
             @"expires":@(stale?0:CACurrentMediaTime()+wbShareSizeFreshFor-MAX(age,0))};
}
static void wbRememberShareSize(NSString *key,NSDate *date,NSDictionary *reading) {
    if(!wbPersistentShareSizes || !key || ![date isKindOfClass:NSDate.class] || [reading[@"partial"] boolValue] || !reading[@"bytes"])return;
    wbPersistentShareSizes[key]=@{@"date":date,@"bytes":reading[@"bytes"],@"at":@(NSDate.date.timeIntervalSince1970)};
    if(wbPersistentShareSizes.count>1600){
        NSArray *old=[wbPersistentShareSizes keysSortedByValueUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){return [a[@"at"] compare:b[@"at"]];}];
        [wbPersistentShareSizes removeObjectsForKeys:[old subarrayWithRange:NSMakeRange(0,old.count-1500)]];
    }
    wbScheduleShareSizesSave();
}
static void wbForgetShareSize(NSString *path,NSData *mount) {
    NSString *key=wbShareSizeKey(path,mount);
    if(key && wbPersistentShareSizes[key]){
        [wbPersistentShareSizes removeObjectForKey:key]; wbScheduleShareSizesSave();
    }
}

