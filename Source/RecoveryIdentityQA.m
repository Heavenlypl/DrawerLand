#define main DrawerApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(c,n) do { if(!(c)){fprintf(stderr,"%d %s\n",n,#c);return n;} }while(0)
int main(int argc,char **argv){@autoreleasepool {
 if(argc!=4)return 2;
 DLStart(@"pl");
 NSString *mode=@(argv[1]); NSURL *root=[NSURL fileURLWithPath:@(argv[2]) isDirectory:YES],*dst=[NSURL fileURLWithPath:@(argv[3]) isDirectory:YES];
 NSFileManager *fm=NSFileManager.defaultManager; NSError *err=nil;
 NSURL *src=[root URLByAppendingPathComponent:@"from.txt"]; wbRecoveryHomeOverride=[root URLByAppendingPathComponent:@"journal"];
 NSURL *out=[dst URLByAppendingPathComponent:@"from.txt"];
 WBCopyJob *job=[WBCopyJob new];
 if([mode isEqual:@"init"]){
  CHECK([fm fileExistsAtPath:src.path] || [@"original contents" writeToURL:src atomically:YES encoding:NSUTF8StringEncoding error:&err],10);
  job.recovery=wbRecoveryNew(@[src],@[dst],&err);
  CHECK(job.recovery && wbRecoveryPrepare(job,src,dst,&err),11);
  puts("prepared transfer bound to target");return 0;
 }
 NSArray *pending=wbRecoveryPending(); CHECK(pending.count==1,12); job.recovery=pending.firstObject;
 NSURL *result=wbRecoverableCopy(src,dst,nil,job,NULL,&err);
 if([mode isEqual:@"wrong"]){
  CHECK(!result && err && ![fm fileExistsAtPath:out.path],13);
  printf("PASS: missing or replaced destination rejected; no published output\n");return 0;
 }
 if(!result){fprintf(stderr,"retry refused: %s\n",err.localizedDescription.UTF8String);return 14;}
 CHECK([fm contentsEqualAtPath:out.path andPath:src.path],15);
 puts("PASS: exact target restored; bytes match");return 0;
}}
