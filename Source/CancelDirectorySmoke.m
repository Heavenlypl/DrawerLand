#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define OK(x,n) do { if(!(x)){fprintf(stderr,"CancelDirectorySmoke: %d line %d\n",n,__LINE__);return n;}}while(0)
static BOOL spinCancel(BOOL (^ready)(void), double sec) {
    NSDate *until=[NSDate dateWithTimeIntervalSinceNow:sec];
    while(!ready() && until.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.002]];
    return ready();
}
int main(int argc,const char **argv){@autoreleasepool {
    if(argc!=2)return 2;
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyProhibited];
    DLStart(@"pl");
    folderCache=[NSCache new]; wbRecentPaths=[NSMutableOrderedSet orderedSet]; wbMountedShares=@{};
    wbListQueue=[NSOperationQueue new]; sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    NSURL *root=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
    NSURL *src=[root URLByAppendingPathComponent:@"Folder"], *nested=[src URLByAppendingPathComponent:@"Nested"];
    NSURL *dst=[root URLByAppendingPathComponent:@"target"];
    NSURL *prior=[root URLByAppendingPathComponent:@"already.txt"], *priorCopy=[dst URLByAppendingPathComponent:@"already.txt"];
    NSURL *after=[root URLByAppendingPathComponent:@"after.txt"];
    wbRecoveryHomeOverride=[root URLByAppendingPathComponent:@"journal"];
    NSFileManager *fm=NSFileManager.defaultManager;
    NSError *err=nil;
    OK([fm createDirectoryAtURL:nested withIntermediateDirectories:YES attributes:nil error:&err],3);
    OK([fm createDirectoryAtURL:dst withIntermediateDirectories:NO attributes:nil error:&err],4);
    NSMutableData *data=[NSMutableData dataWithLength:128*1024];
    memset(data.mutableBytes,37,data.length);
    for(NSUInteger i=0;i<512;i++){
        NSURL *f=[nested URLByAppendingPathComponent:[NSString stringWithFormat:@"part-%04lu",i]];
        OK([data writeToURL:f options:0 error:&err],5);
    }
    OK([@"prior" writeToURL:prior atomically:YES encoding:NSUTF8StringEncoding error:&err],6);
    OK([@"after" writeToURL:after atomically:YES encoding:NSUTF8StringEncoding error:&err],7);
    NSView *parent=[[NSView alloc] initWithFrame:NSMakeRect(0,0,800,600)];
    NSWindow *window=[[NSWindow alloc] initWithContentRect:parent.frame styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:YES];
    window.contentView=parent;
    Desk *d=[Desk new]; d.smoke=YES;
    [d buildIn:parent frame:NSMakeRect(0,0,650,510)];
    d.pendingCopyRecovery=wbRecoveryNew(@[prior,src],@[dst],&err);
    OK(d.pendingCopyRecovery,8);
    [d queueCopies:@[prior,src] into:dst];
    OK(spinCancel(^BOOL{
        NSArray *items=[fm contentsOfDirectoryAtPath:dst.path error:nil];
        for(NSString *n in items)if([n hasPrefix:@".workbench-copy-"]) {
            NSString *p=[[[dst.path stringByAppendingPathComponent:n] stringByAppendingPathComponent:@".payload"] stringByAppendingPathComponent:@"Nested"];
            if([fm contentsOfDirectoryAtPath:p error:nil].count>4 && [fm fileExistsAtPath:priorCopy.path])return YES;
        }
        return NO;
    },10),9);
    OK(d.transferJob && d.cancelCopyButton.enabled,10);
    [d.cancelCopyButton performClick:nil];
    OK(spinCancel(^BOOL{return !d.transferJob;},12),11);
    OK([fm fileExistsAtPath:priorCopy.path] && [fm fileExistsAtPath:nested.path] &&
       ![fm fileExistsAtPath:[dst URLByAppendingPathComponent:src.lastPathComponent].path],12);
    OK([fm contentsOfDirectoryAtPath:dst.path error:nil].count==1 && wbRecoveryPending().count==0,13);
    d.pendingCopyRecovery=nil;
    [d queueCopies:@[after] into:dst];
    OK(spinCancel(^BOOL{return !d.transferJob;},8) && [fm fileExistsAtPath:[dst URLByAppendingPathComponent:after.lastPathComponent].path],14);
    puts("PASS: real Cancel button during nested folder copy; previous copy and source intact; no partial folder or recovery prompt; next copy works.");
    return 0;
}}

