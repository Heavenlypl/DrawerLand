#define main DrawerApplicationMain
#import "Workbench.m"
#undef main
#define OK(b) do{if(!(b)){fprintf(stderr,"FAIL line %d: %s (%s)\n",__LINE__,#b,err.localizedDescription.UTF8String ?: "no error");return 1;}}while(0)
static BOOL put(NSURL *u,NSString *s){return [s writeToURL:u atomically:YES encoding:NSUTF8StringEncoding error:nil];}
static BOOL eq(NSURL *u,NSString *s){return [[NSString stringWithContentsOfURL:u encoding:NSUTF8StringEncoding error:nil] isEqual:s];}
int main(int argc,char **argv){@autoreleasepool {
 if(argc!=3)return 2;
 DLStart(@"pl");
 NSURL *local=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES],*dst=[NSURL fileURLWithPath:@(argv[2]) isDirectory:YES];
 NSFileManager *fm=NSFileManager.defaultManager; NSError *err=nil;
 NSURL *src=[local URLByAppendingPathComponent:@"n.txt"], *dest=[dst URLByAppendingPathComponent:@"n.txt"];
 wbRecoveryHomeOverride=[local URLByAppendingPathComponent:@"journal"];
 OK(put(src,@"ORIGINAL"));
 WBCopyJob *job=[WBCopyJob new];
 job.recovery=wbRecoveryNew(@[src],@[dst],&err);
 OK(job.recovery && wbRecoveryPrepare(job,src,dst,&err));
 NSMutableDictionary *row=wbRecoveryRow(job,src,dst);
 row[@"phase"]=@"publishing";
 OK(wbRecoveryPut(job,src,dst,row,&err));
 job.recovery.recovering=YES;
 OK(put(dest,@"ORIGINAL"));
 NSString *ii=wbRecoveryDecisionDetail(job,src,dst,dest);
 OK([ii containsString:DL(@"recovery.hash_same")] && eq(dest,@"ORIGINAL"));
 puts("PASS identical contents positively verified without writing");
 OK(put(dest,@"DIFFERNT"));
 NSString *dd=wbRecoveryDecisionDetail(job,src,dst,dest);
 OK([dd containsString:DL(@"recovery.hash_different")] && eq(dest,@"DIFFERNT"));
 puts("PASS same name, same size, different bytes correctly identified");
 OK([fm removeItemAtURL:dest error:&err]);
 NSURL *target=[local URLByAppendingPathComponent:@"unrelated"];
 OK(put(target,@"ORIGINAL") && [fm createDirectoryAtURL:dest withIntermediateDirectories:NO attributes:nil error:&err]);
 NSString *uu=wbRecoveryDecisionDetail(job,src,dst,dest);
 OK([uu containsString:DL(@"recovery.hash_unknown")] && eq(target,@"ORIGINAL"));
 OK([fm removeItemAtURL:dest error:&err]);
 puts("PASS unreadable digest is not treated as identical");
 NSURL *stage=wbTransferStage(dst,&err);
 OK(stage && put(dest,@"ARRIVED"));
 NSURL *newFile=[stage URLByAppendingPathComponent:@"next"];
 OK(put(newFile,@"NEW"));
 err=nil;
 OK(!publishFile(newFile,src,dst,stage,NULL,NO,&err) && err && eq(dest,@"ARRIVED") && eq(newFile,@"NEW"));
 puts("PASS file arriving at final name wins over unapproved overwrite");
 struct stat before; OK(!lstat(dest.fileSystemRepresentation,&before));
 err=nil;
 OK(!publishFile([stage URLByAppendingPathComponent:@"missing"],src,dst,stage,&before,NO,&err) && err && eq(dest,@"ARRIVED"));
 OK(![fm fileExistsAtPath:[stage URLByAppendingPathComponent:wbRollbackName].path]);
 puts("PASS failed replacement restores previous destination");
 NSURL *backup=[stage URLByAppendingPathComponent:wbRollbackName]; OK(put(backup,@"OLD-SAVED"));
 row=wbRecoveryRow(job,src,dst); row[@"staging"]=stage.lastPathComponent; row[@"stageID"]=wbRecoveryIdentity(stage,NO); row[@"phase"]=@"publishing";
 OK(wbRecoveryPut(job,src,dst,row,&err));
 err=nil;
 OK(!wbRecoverableCopy(src,dst,nil,job,&before,&err) && err && eq(dest,@"ARRIVED") && eq(backup,@"OLD-SAVED"));
 job.cancelled=YES;
 wbRecoveryCloseJob(job);
 OK(eq(backup,@"OLD-SAVED") && eq(dest,@"ARRIVED") && eq(src,@"ORIGINAL") && [fm fileExistsAtPath:job.recovery.recordURL.path]);
 puts("PASS preserved old copy and recovery journal survive Cancel");
 return 0;
}}
