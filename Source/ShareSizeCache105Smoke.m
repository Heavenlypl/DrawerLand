#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define OK(c,m) do {if(!(c)){fprintf(stderr,"%s at %d\n",m,__LINE__);return 1;}}while(0)
static BOOL spin(BOOL (^ready)(void)) {
    NSTimeInterval end=NSProcessInfo.processInfo.systemUptime+4;
    while(!ready() && NSProcessInfo.processInfo.systemUptime<end)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.03]];
    return ready();
}
int main(int argc,char **argv){
 @autoreleasepool {
    OK(argc==2,"fixture path");
    NSURL *base=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
    NSURL *share=[base URLByAppendingPathComponent:@"test-share" isDirectory:YES];
    NSURL *child=[share URLByAppendingPathComponent:@"DocumentVault" isDirectory:YES];
    NSURL *elsewhere=[base URLByAppendingPathComponent:@"elsewhere" isDirectory:YES];
    NSFileManager *fm=NSFileManager.defaultManager;
    for(NSURL *u in @[child,elsewhere])
        OK([fm createDirectoryAtURL:u withIntermediateDirectories:YES attributes:nil error:NULL],"make isolated fixture");
    OK([[NSData dataWithBytes:"1234567" length:7] writeToURL:[child URLByAppendingPathComponent:@"bytes"] atomically:YES],"test payload");
    NSData *mount=[@"different test mount" dataUsingEncoding:NSUTF8StringEncoding];
    wbMountedShares=@{share.path:mount};
    wbRecentPaths=[NSMutableOrderedSet orderedSet]; folderCache=[NSCache new]; sizeCache=[NSCache new];
    wbListQueue=[NSOperationQueue new]; sizeQueue=[NSOperationQueue new]; shareSizeQueue=[NSOperationQueue new];
    shareSizeQueue.maxConcurrentOperationCount=1;
    wbPersistentShareSizes=[NSMutableDictionary dictionary];
    NSURL *cache=[[base URLByAppendingPathComponent:@"cache" isDirectory:YES] URLByAppendingPathComponent:@"FolderSizes-v1.plist"];
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    WBWindow *win=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,800,550) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    Desk *d=[Desk new]; d.window=win;d.smoke=YES; [d buildIn:win.contentView frame:NSMakeRect(0,0,700,460)];
    [d navigate:share remember:NO completion:nil];
    if(!spin(^BOOL{return d.sizes[child.path]!=nil;})){
        fprintf(stderr,"first visit: loaded=%d busy=%d rows=%lu next=%lu bounds=%s dir=%s child=%s status=%s\n",
          d.listLoaded,d.listingBusy,(unsigned long)d.items.count,(unsigned long)d.sizeJobs.count,
          NSStringFromRect(d.table.visibleRect).UTF8String,d.directory.path.UTF8String,child.path.UTF8String,d.status.stringValue.UTF8String);
        for(NSDictionary *e in d.items)fprintf(stderr,"row: %s\n",[[e[@"url"] path] UTF8String]);
        return 2;
    }
    NSString *key=wbShareSizeKey(child.path,mount);
    NSDictionary *saved=wbPersistentShareSizes[key];
    OK(key.length==64 && [saved[@"date"] isKindOfClass:NSDate.class] && [saved[@"bytes"] unsignedLongLongValue]==7,"persist exact reading by mount, URL and freshness");
    wbWriteShareSizes(cache,wbPersistentShareSizes);
    NSString *bytesOnDisk=[[NSString alloc] initWithData:[NSData dataWithContentsOfURL:cache] encoding:NSISOLatin1StringEncoding];
    OK(bytesOnDisk && ![bytesOnDisk containsString:@"DocumentVault"] && ![bytesOnDisk containsString:@"different test mount"],"no raw paths/share identifiers on disk");
    wbPersistentShareSizes=[wbReadShareSizes(cache) mutableCopy];
    [d navigate:elsewhere remember:NO completion:nil];
    OK(spin(^BOOL{return d.listLoaded&&!d.listingBusy;}),"leave first listing");
    [sizeCache removeAllObjects]; shareSizeQueue.suspended=YES;
    [d navigate:share remember:NO completion:nil];
    OK(spin(^BOOL{return d.sizes[child.path]!=nil;}),"re-enter using only the re-read disk cache");
    OK([d.sizes[child.path][@"bytes"] unsignedLongLongValue]==7 &&
       ![d.sizes[child.path][@"stale"] boolValue] && !d.sizeJobs[child.path],"fresh disk result avoids a second scan");
    NSDate *stamp=saved[@"date"];
    NSData *otherMount=[@"another server" dataUsingEncoding:NSUTF8StringEncoding];
    OK(!wbShareSizeLookup(wbShareSizeKey(child.path,otherMount),stamp,otherMount),"remount or different server cannot reuse result");
    OK(!wbShareSizeLookup(key,[stamp dateByAddingTimeInterval:1],mount),"modification changes reject old value");
    wbPersistentShareSizes[key]=@{@"at":@(NSDate.date.timeIntervalSince1970-601),@"date":stamp,@"bytes":@7};
    OK([wbShareSizeLookup(key,stamp,mount)[@"stale"] boolValue],"older result is visibly an estimate while refreshing");
    wbForgetShareSize(child.path,mount);
    OK(!wbShareSizeLookup(key,stamp,mount),"deleting invalidates cache");
    wbRememberShareSize(key,stamp,@{@"bytes":@0,@"partial":@YES});
    OK(!wbPersistentShareSizes[key],"failed reads are not persisted");
    puts("PASS SMB size cache: native lister real folder read, plist reload, no re-scan, mount and timestamp validation, stale marking, invalidate and no paths on disk");
    return 0;
 }
}
