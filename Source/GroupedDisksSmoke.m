#import <AppKit/AppKit.h>
#define main drawerMain
#import "Workbench.m"
#undef main
int main(void){
 @autoreleasepool {
  [NSApplication sharedApplication]; DLStart(@"pl");
  WBStatusView *v=[[WBStatusView alloc] initWithFrame:NSMakeRect(0,0,600,700)];
  v.requestUnmount=^(NSString *p,NSData *identity){};
  NSMutableArray *mounts=[NSMutableArray new];
  for(NSString *p in @[@"/",@"/Volumes/B",@"/Volumes/C",@"/Volumes/D",@"/Volumes/SMB1",@"/Volumes/SMB2"])
   [mounts addObject:@{@"path":p,@"name":p,@"remote":@([p containsString:@"SMB"]),@"id":[NSData data]}];
  [v setValue:mounts forKey:@"mounts"];
  [v attachNetworkStatus:[[NSView alloc] initWithFrame:NSZeroRect]];
  NSDictionary *l=[v groupedDiskRows:700/1.2 available:600/1.2];
  NSArray *rows=l[@"rows"];
  if(rows.count!=6 || ![rows.firstObject[@"mount"][@"path"] isEqual:@"/"]) return 1;
  double width=[rows.firstObject[@"width"] doubleValue], shareY=[l[@"shareY"] doubleValue];
  if([l[@"separatorY"] doubleValue]<=153 || shareY<=185) return 2;
  for(NSDictionary *r in rows){
    double y=[r[@"y"] doubleValue];
    if([r[@"width"] doubleValue]!=width) return 3;
    if(([r[@"mount"][@"remote"] boolValue] && y<=shareY)||(![r[@"mount"][@"remote"] boolValue] && y>=shareY)) return 4;
  }
  puts("PASS: system disk separated, 3 physical disks before 2 shares, all bars identical, share header before remote rows");
 }
}
