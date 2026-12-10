#define main DrawerApplicationMain
#import "Workbench.m"
#undef main
#define OK(x,n) do { if(!(x)){fprintf(stderr,"Recovery110Smoke line %d: %s (%d)\n",__LINE__,#x,n);return n;}}while(0)
static BOOL writeString(NSURL *u,NSString *v){return [v writeToURL:u atomically:YES encoding:NSUTF8StringEncoding error:nil];}
static NSString *contents(NSURL *u){return [NSString stringWithContentsOfURL:u encoding:NSUTF8StringEncoding error:nil];}
int main(int argc,const char **argv){@autoreleasepool {
    if(argc!=3)return 2;
    DLStart(@"pl");
    NSURL *root=[NSURL fileURLWithPath:@(argv[2]) isDirectory:YES],*dst=[root URLByAppendingPathComponent:@"target"];
    NSURL *sources=[root URLByAppendingPathComponent:@"source"],*first=[sources URLByAppendingPathComponent:@"first.txt"];
    NSURL *folder=[sources URLByAppendingPathComponent:@"Folder"],*second=[folder URLByAppendingPathComponent:@"second.txt"],*third=[folder URLByAppendingPathComponent:@"third.txt"];
    NSURL *uncertain=[sources URLByAppendingPathComponent:@"uncertain.txt"],*ambiguous=[dst URLByAppendingPathComponent:@"uncertain.txt"];
    wbRecoveryHomeOverride=[root URLByAppendingPathComponent:@"journal"];
    WBCopyJob *job=[WBCopyJob new];NSError *err=nil;
    if(!strcmp(argv[1],"crash")){
        NSFileManager *fm=NSFileManager.defaultManager;
        OK([fm createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:&err],3);
        OK([fm createDirectoryAtURL:dst withIntermediateDirectories:YES attributes:nil error:&err],4);
        OK(writeString(first,@"first") && writeString(second,@"second") && writeString(third,@"third") && writeString(uncertain,@"ambiguous"),5);
        job.recovery=wbRecoveryNew(@[first,folder,uncertain],@[dst],&err);OK(job.recovery,6);
        OK(wbRecoverableCopy(first,dst,nil,job,NULL,&err),7);
        OK(wbRecoveryPrepare(job,folder,dst,&err),8);
        NSMutableDictionary *part=wbRecoveryRow(job,folder,dst);
        NSURL *temp=wbTransferStage(dst,&err);NSURL *payload=[temp URLByAppendingPathComponent:@".payload"];
        OK(temp && [fm createDirectoryAtURL:payload withIntermediateDirectories:NO attributes:nil error:&err],9);
        part[@"staging"]=temp.lastPathComponent;part[@"stageID"]=wbRecoveryIdentity(temp,NO);
        part[@"phase"]=@"copying";part[@"payload"]=@".payload";
        OK(wbRecoveryPut(job,folder,dst,part,&err),10);
        OK(wbRecoveryTree(second,[payload URLByAppendingPathComponent:@"second.txt"],temp,job,0,&err),11);
        OK(writeString([temp URLByAppendingPathComponent:@".fragment-incomplete"],@"bad"),12);
        // Model the moment after the final rename but before updating the copy receipt.
        OK(wbRecoveryPrepare(job,uncertain,dst,&err) && writeString(ambiguous,@"ambiguous"),13);
        NSMutableDictionary *amb=wbRecoveryRow(job,uncertain,dst);amb[@"phase"]=@"publishing";amb[@"destination"]=@"uncertain.txt";
        OK(wbRecoveryPut(job,uncertain,dst,amb,&err),14);
        fflush(stdout); kill(getpid(),SIGKILL);return 99;
    }
    NSArray *found=wbRecoveryPending();OK(found.count==1,20);job.recovery=found.firstObject;
    OK([wbRecoveryRow(job,first,dst)[@"phase"] isEqual:@"done"],21);
    NSURL *firstTarget=[dst URLByAppendingPathComponent:@"first.txt"];
    OK(writeString(firstTarget,@"after crash"),22);
    NSMutableDictionary *record=wbRecoveryRow(job,folder,dst);NSURL *stage=wbRecStageFromRow(record,dst);
    NSURL *stagedLeaf=[[stage URLByAppendingPathComponent:@".payload"] URLByAppendingPathComponent:@"second.txt"];
    struct stat saved,finished; OK(lstat(stagedLeaf.fileSystemRepresentation,&saved)==0,23);
    NSURL *folderOut=wbRecoverableCopy(folder,dst,nil,job,NULL,&err);
    if(!folderOut)NSLog(@"RECOVERY ERROR %@",err);
    OK(folderOut,24);
    NSURL *finishedLeaf=[folderOut URLByAppendingPathComponent:@"second.txt"];
    OK(lstat(finishedLeaf.fileSystemRepresentation,&finished)==0 && saved.st_ino==finished.st_ino,25);
    OK([contents([folderOut URLByAppendingPathComponent:@"third.txt"]) isEqual:@"third"],26);
    OK([contents(firstTarget) isEqual:@"after crash"],27);
    OK([wbRecDigest(uncertain,job) isEqual:wbRecDigest(ambiguous,job)],28);
    OK(wbRecoveryDecisionDetail(job,uncertain,dst,ambiguous).length,29);
    OK(wbRecoveryFinishItem(job,uncertain,dst,&err),30);
    wbRecoveryCloseJob(job);
    OK(wbRecoveryPending().count==0,31);
    puts("PASS: abrupt crash, durable receipt, untouched prior job, reused completed staged child inode, checksum reconciliation, safe skip.");return 0;
}}
