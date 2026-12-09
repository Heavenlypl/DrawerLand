#define main workbenchRealMain
#import "Workbench.m"
#undef main
#define REQUIRE(c) do { if(!(c)) { fprintf(stderr,"FAIL line %d: %s (%s)\n",__LINE__,#c,e.localizedDescription.UTF8String ?: "—"); return 1; } } while(0)
@interface WBCancelAfterWriteJob : WBCopyJob
@property unsigned long long cancelAbove;
@property BOOL sawFinalizing;
@property dispatch_semaphore_t pausedSignal;
@end
@implementation WBCancelAfterWriteJob
-(void)report:(BOOL)force {
    if(self.transfer.finalizing)self.sawFinalizing=YES;
    if(self.cancelAbove && self.bytes>=self.cancelAbove && !self.cancelled) {
        if(self.pausedSignal) {
            if(!self.paused) { [self togglePause]; dispatch_semaphore_signal(self.pausedSignal); }
            [self waitIfPaused];
        } else [self cancelJob];
    }
    [super report:force];
}
@end
static NSURL *sub(NSURL *parent,NSString *name) {
    return [parent URLByAppendingPathComponent:name];
}
int main(int argc,char **argv) {
    @autoreleasepool {
        if(argc!=2)return 2;
        DLStart(@"en");
        NSURL *temp=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
        NSURL *source=sub(temp,@"source"),*target1=sub(temp,@"target1"),*target2=sub(temp,@"target2");
        NSFileManager *fm=NSFileManager.defaultManager;
        NSError *e=nil;
        for(NSURL *dir in @[source,target1,target2])
            REQUIRE([fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:&e]);
        NSMutableArray<NSURL *> *roots=[NSMutableArray array];
        NSData *buffer=[NSMutableData dataWithLength:1024*1024];
        for(NSUInteger i=0;i<5;i++){
            NSURL *folder=sub(source,[@(i) stringValue]);
            [roots addObject:folder];
            NSString *nestedName=i==2?@"Package.app":@"nested";
            NSURL *nested=sub(folder,nestedName);
            REQUIRE([fm createDirectoryAtURL:nested withIntermediateDirectories:YES attributes:nil error:&e]);
            REQUIRE([buffer writeToURL:sub(nested,@"first") options:0 error:&e]);
            REQUIRE([buffer writeToURL:sub(folder,@".hidden") options:0 error:&e]);
        }
        WBCancelAfterWriteJob *job=[WBCancelAfterWriteJob new];
        job.total=10;
        wbBuildTransferPlan(roots,2,job);
        REQUIRE(job.transfer.known && job.transfer.filesTotal==20 && job.transfer.planned==20*buffer.length);
        // Change the tree after preflight: count callbacks from real output, not the estimate.
        NSURL *empty=sub(roots[2],@"empty-after-preflight"),*link=sub(roots[2],@"link-to-hidden");
        REQUIRE([NSData.data writeToURL:empty options:0 error:&e]);
        REQUIRE(symlink(".hidden",link.fileSystemRepresentation)==0);
        for(NSUInteger i=0;i<5;i++){
            NSURL *folder=roots[i];
            REQUIRE(copyOneWithDecision(folder,target1,job,NULL,&e));
            wbTransferResolved(job,1);
            if(job.bytes!=(i+1)*buffer.length*2)fprintf(stderr,"observed %llu, expected %lu\n",job.bytes,(unsigned long)((i+1)*buffer.length*2));
            REQUIRE(job.bytes==(i+1)*buffer.length*2);
        }
        for(NSUInteger i=0;i<3;i++){
            NSURL *folder=roots[i];
            REQUIRE(copyOneWithDecision(folder,target2,job,NULL,&e));
            wbTransferResolved(job,1);
        }
        REQUIRE(job.transfer.filesDone==20 && !job.transfer.filesStaged && job.transfer.succeeded==8 && job.sawFinalizing);
        unsigned long long before=job.bytes;
        job.cancelAbove=before+buffer.length+256*1024;
        job.pausedSignal=dispatch_semaphore_create(0);
        __block NSURL *cancelledResult=nil;
        dispatch_semaphore_t finished=dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
            NSError *localError=nil;
            cancelledResult=copyOneWithDecision(roots[3],target2,job,NULL,&localError);
            dispatch_semaphore_signal(finished);
        });
        REQUIRE(dispatch_semaphore_wait(job.pausedSignal,dispatch_time(DISPATCH_TIME_NOW,5*NSEC_PER_SEC))==0);
        REQUIRE(job.paused && !wbFileExists(sub(target2,@"3")));
        REQUIRE(job.transfer.filesStaged==1 && job.transfer.filesDone==20);
        REQUIRE(dispatch_semaphore_wait(finished,dispatch_time(DISPATCH_TIME_NOW,50*NSEC_PER_MSEC))!=0);
        [job cancelJob];
        REQUIRE(dispatch_semaphore_wait(finished,dispatch_time(DISPATCH_TIME_NOW,5*NSEC_PER_SEC))==0);
        REQUIRE(!cancelledResult);
        wbTransferResolved(job,0);
        REQUIRE(job.cancelled && job.discardedStaging && job.bytes>before);
        for(NSInteger i=0;i<5;i++){
            NSString *name=[@(i) stringValue];
            REQUIRE(wbFileExists(roots[i]) && wbFileExists(sub(target1,name)));
            REQUIRE(wbFileExists(sub(target2,name))==(i<3));
        }
        for(NSString *name in [fm contentsOfDirectoryAtPath:target2.path error:&e])
            REQUIRE(![name hasPrefix:@".workbench-copy-"]);
        REQUIRE(job.transfer.succeeded==8 && job.transfer.filesDone==20 && job.transfer.failed==0);
        REQUIRE(!job.transfer.filesStaged);
        NSString *summary=wbTransferSummary(job.transfer,YES,YES);
        REQUIRE([summary containsString:@"Files kept: 20"] && ![summary containsString:@"21"]);
        WBCopyJob *top=[WBCopyJob new];
        REQUIRE(copyOneWithDecision(empty,target2,top,NULL,&e));
        wbTransferResolved(top,1);
        REQUIRE(top.transfer.filesDone==1 && !top.transfer.filesStaged);
        REQUIRE(copyOneWithDecision(sub(roots[2],@".hidden"),target2,top,NULL,&e));
        wbTransferResolved(top,1);
        REQUIRE(top.transfer.filesDone==2 && !top.transfer.filesStaged);
        WBCopyJob *outcomes=[WBCopyJob new];
        outcomes.total=2;
        wbTransferResolved(outcomes,2);
        // Reject publication after copying files (full staging, existing target).
        WBCopyJob *failed=[WBCopyJob new];
        REQUIRE(!copyOneWithDecision(roots[2],target2,failed,NULL,&e));
        REQUIRE(failed.transfer.filesStaged==4);
        wbTransferResolved(failed,0);
        REQUIRE(failed.transfer.filesDone==0 && failed.transfer.filesStaged==0 && failed.transfer.failed==1);
        wbTransferResolved(outcomes,0);
        REQUIRE(outcomes.transfer.succeeded==0 && outcomes.transfer.skipped==1 && outcomes.transfer.failed==1);
        WBTransferProgress w={.total=2,.succeeded=1,.moving=YES};
        REQUIRE(wbTransferFraction(w)==.5);
        w=(WBTransferProgress){.total=1,.planned=100,.written=100,.known=YES,.finalizing=YES};
        REQUIRE(wbTransferFraction(w)<1);
        w.succeeded=1;
        REQUIRE(wbTransferFraction(w)==1);
        w=(WBTransferProgress){.total=1,.counting=YES};
        REQUIRE(wbTransferFraction(w)==-1);
        w.counting=NO;
        REQUIRE(wbTransferFraction(w)==-1);
        puts("PASS: nested packages/dotfiles, two-target plan, actual staged bytes, publish boundary, mid-fourth cancellation/cleanup, retained copies, separate outcomes, rename count, static unknown.");
    }
    return 0;
}
