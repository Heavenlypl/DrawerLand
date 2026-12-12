#define main DrawerApplicationMain
#import "Workbench.m"
#undef main
#define REQUIRE(pred,why) do { if(!(pred)){fprintf(stderr,"%s\n",why);return 1;} }while(0)
static void tick(double seconds) {
    CFRunLoopRunInMode(kCFRunLoopDefaultMode,seconds,NO);
}
int main(int argc,char **argv){@autoreleasepool {
    if(argc!=2)return 2;
    DLStart(@"pl");
    WBSMBCopyWatch *watch=[WBSMBCopyWatch new];watch.limit=.12;
    __block NSUInteger shown=0,clear=0;
    watch.changed=^(BOOL active){if(active)shown++;else clear++;};
    [watch begin];tick(.16);
    REQUIRE(shown==1 && [watch needsVerification],"stuck I/O not announced");
    [watch progress];tick(.03);
    REQUIRE(clear==1 && [watch needsVerification],"progress must hide warning but not erase need to verify");
    REQUIRE([watch finish],"stalled attempt lost verification state");
    tick(.01);
    [watch begin];tick(.05);[watch progress];tick(.05);
    REQUIRE(shown==1 && ![watch needsVerification],"healthy progress reported as stall");
    [watch finish];tick(.17);REQUIRE(shown==1,"old timeout fired after finish");
    [watch begin];[watch finish];[watch begin];tick(.16);REQUIRE(shown==2,"timer crossed into the next attempt");
    [watch finish];tick(.01);REQUIRE(clear==2,"warning did not clear after return");
    REQUIRE(wbSMBCopyConnectivityError(wbFileError(ECONNRESET,nil)) &&
            !wbSMBCopyConnectivityError(wbFileError(ENOSPC,nil)),"connectivity classification");
    NSURL *root=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];NSFileManager *fm=NSFileManager.defaultManager;
    NSError *err=nil;
    wbRecoveryHomeOverride=[root URLByAppendingPathComponent:@"journal"];
    NSURL *src=[root URLByAppendingPathComponent:@"source"],*dir=[root URLByAppendingPathComponent:@"target"];
    REQUIRE([@"same contents" writeToURL:src atomically:YES encoding:NSUTF8StringEncoding error:&err],"write source");
    REQUIRE([fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:&err],"create target");
    NSURL *dest=[dir URLByAppendingPathComponent:@"source"];
    WBCopyJob *job=[WBCopyJob new];job.recovery=wbRecoveryNew(@[src],@[dir],&err);
    REQUIRE(job.recovery && wbRecoveryPrepare(job,src,dir,&err),"prepare");
    REQUIRE(wbSMBCopyCheckBeforeRetry(job,src,dir,dest,NULL,&err)==WBSMBCopyRetry,"missing exact target path should retry");
    NSMutableDictionary *row=wbRecoveryRow(job,src,dir);
    row[@"phase"]=@"publishing";row[@"destination"]=dest.lastPathComponent;
    REQUIRE(wbRecoveryPut(job,src,dir,row,&err),"persist publishing");
    REQUIRE([@"different!!!!" writeToURL:dest atomically:YES encoding:NSUTF8StringEncoding error:&err],"write conflict");
    REQUIRE(wbSMBCopyCheckBeforeRetry(job,src,dir,dest,NULL,&err)==WBSMBCopyCannotRetry,"must reject different contents");
    REQUIRE([[NSString stringWithContentsOfURL:dest encoding:NSUTF8StringEncoding error:nil] isEqual:@"different!!!!"],"must preserve target");
    REQUIRE([fm removeItemAtURL:dest error:nil],"remove conflict");
    NSURL *original=[root URLByAppendingPathComponent:@"original-target"];
    REQUIRE([fm moveItemAtURL:dir toURL:original error:nil] &&
            [fm createDirectoryAtURL:dir withIntermediateDirectories:NO attributes:nil error:nil],"replace mount directory fixture");
    err=nil;
    REQUIRE(wbSMBCopyCheckBeforeRetry(job,src,dir,dest,NULL,&err)==WBSMBCopyCannotRetry &&
            ![fm fileExistsAtPath:dest.path],"must reject replacement directory before writing");
    REQUIRE([fm removeItemAtURL:dir error:nil] && [fm moveItemAtURL:original toURL:dir error:nil],"restore directory");
    REQUIRE([fm copyItemAtURL:src toURL:dest error:nil],"write already published bytes");
    err=nil;
    REQUIRE(wbSMBCopyCheckBeforeRetry(job,src,dir,dest,NULL,&err)==WBSMBCopyAlreadyPublished,"checksum must reconcile and not rewrite");
    REQUIRE([wbRecoveryRow(job,src,dir)[@"phase"] isEqual:@"done"],"record was not finalized");
    REQUIRE([fm contentsEqualAtPath:src.path andPath:dest.path],"contents changed");
    job.smbUncertainCancel=YES;job.recoveryPreserve=YES;[job cancelJob];
    wbRecoveryCloseJob(job);
    REQUIRE([fm fileExistsAtPath:job.recovery.recordURL.path] && wbRecoveryPending().count==0,
            "explicit SMB cancel must preserve evidence without presenting a recovery offer");
    REQUIRE(wbSMBCopyCheckBeforeRetry(job,src,dir,dest,NULL,NULL)==WBSMBCopyCannotRetry,"cancel still allowed retry");
    puts("PASS: watchdog/main queue, cancellation, unchanged directory guard, missing target, checksum-equal/different.");
    return 0;
}}
