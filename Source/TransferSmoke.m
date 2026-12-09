#define main workbenchRealMain
#import "Workbench.m"
#undef main
#define TEST(c,m) do { if(!(c)){fprintf(stderr,"%s: %s\n",m,e.localizedDescription.UTF8String ?: "—");return 1;} } while(0)
int main(int argc,char **argv){
  @autoreleasepool {
    if(argc!=2)return 2;
    NSURL *root=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
    NSFileManager *fm=NSFileManager.defaultManager;
    NSError *e=nil;
    NSURL *a=[root URLByAppendingPathComponent:@"a"],*b=[root URLByAppendingPathComponent:@"b"],*c=[root URLByAppendingPathComponent:@"c"];
    for(NSURL *d in @[a,b,c])TEST([fm createDirectoryAtURL:d withIntermediateDirectories:YES attributes:nil error:&e],"fixture");
    NSURL *x=[a URLByAppendingPathComponent:@"test.txt"],*y=[b URLByAppendingPathComponent:@"test.txt"];
    TEST([@"abc" writeToURL:x atomically:YES encoding:NSUTF8StringEncoding error:&e],"write source");
    TEST([@"xyz" writeToURL:y atomically:YES encoding:NSUTF8StringEncoding error:&e],"write dest");
    WBCopyJob *job=[WBCopyJob new];
    TEST(!wbSameContents(x,y,job),"same size is not identical");
    TEST(copyOne(x,b,&e)==nil,"unapproved conflict must not copy");
    TEST(!wbFileExists([b URLByAppendingPathComponent:@"test (kopia).txt"]), "no numbered duplicate");
    TEST([[NSString stringWithContentsOfURL:y encoding:NSUTF8StringEncoding error:nil] isEqualToString:@"xyz"],"old destination preserved");
    struct stat approval;
    TEST(lstat(y.fileSystemRepresentation,&approval)==0,"lstat");
    TEST([@"def" writeToURL:y atomically:YES encoding:NSUTF8StringEncoding error:&e],"changed destination");
    TEST(!copyOneWithDecision(x,b,[WBCopyJob new],&approval,&e),"stale approval must not overwrite");
    TEST([[NSString stringWithContentsOfURL:y encoding:NSUTF8StringEncoding error:nil] isEqualToString:@"def"],"new contents not lost");
    TEST(lstat(y.fileSystemRepresentation,&approval)==0,"renewed approval");
    TEST(copyOneWithDecision(x,b,[WBCopyJob new],&approval,&e)!=nil,"approved replacement");
    TEST(wbSameContents(x,y,job),"duplicate matches bytes");
    NSDictionary *staleCloud=@{NSURLIsUbiquitousItemKey:@YES,NSURLUbiquitousItemDownloadingStatusKey:NSURLUbiquitousItemDownloadingStatusNotDownloaded};
    NSTimeInterval timeLeft=0;
    TEST(cloudReady(x,staleCloud,nil,job,&timeLeft,&e),"readable data wins over stale iCloud status");
    NSURL *app=[NSURL fileURLWithPath:[NSFileManager.defaultManager.currentDirectoryPath stringByAppendingPathComponent:@"File Lister.app"]];
    NSURL *out=copyOne(app,c,&e);
    TEST(out,"signed app copy");
    TEST(wbSameContents(app,out,job),"all signed bundle data matches");
    TEST(wbFileExists([out URLByAppendingPathComponent:@"Contents/_CodeSignature/CodeResources"]),"CodeResources copied");
    TEST(lstat(y.fileSystemRepresentation,&approval)==0,"move overwrite snapshot");
    TEST(moveOne(x,b,&approval,&e)!=nil,"same volume move with confirmation");
    TEST(!wbFileExists(x) && wbFileExists(y),"move result");
    puts("PASS: file conflicts, no new suffix, verified content, stale approval, local data with stale cloud status, signed .app copy, same-volume move.");
  }
  return 0;
}
