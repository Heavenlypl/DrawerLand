#import <AppKit/AppKit.h>
#define main szufMain
#import "Workbench.m"
#undef main
#define QA(x) do { if(!(x)){fprintf(stderr,"FAIL %d: %s\n",__LINE__,#x);return 1;} } while(0)
int main(void){
 @autoreleasepool {
  [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
  DLStart(@"pl");
  WBStatusView *v=[[WBStatusView alloc] initWithFrame:NSMakeRect(0,0,600,720)];
  v.requestUnmount=^(NSString *path,NSData *identity){};
  WBNetworkStatusView *net=[[WBNetworkStatusView alloc] initWithFrame:NSZeroRect];
  [v attachNetworkStatus:net];
  CGFloat blank=NSMinY(net.frame);
  QA(blank>150 && blank<350);
  NSMutableArray *mounts=[NSMutableArray new];
  for(NSString *p in @[@"/",@"/Volumes/B",@"/Volumes/SMB1",@"/Volumes/SMB2"])
   [mounts addObject:@{@"path":p,@"name":p,@"remote":@([p containsString:@"SMB"]),@"id":[NSData data]}];
  [v setValue:mounts forKey:@"mounts"];[v attachNetworkStatus:net];
  NSDictionary *rows=[v groupedDiskRows:NSHeight(v.bounds)/WBStatusScale available:NSWidth(v.bounds)/WBStatusScale];
  CGFloat last=0;
  for(NSDictionary *row in rows[@"rows"])last=MAX(last,[row[@"y"] doubleValue]);
  QA(NSMinY(net.frame)>blank);
  QA(fabs(NSMinY(net.frame)-(last+WBStatusDiskStride+5)*WBStatusScale)<.01);
  QA(NSMaxY(net.frame)<=NSHeight(v.bounds)-WBStatusNetworkBottomMargin);
  [net layout];
  NSArray<NSView *> *views=net.subviews;
  QA(views.count==8);
  NSTextField *title=(id)views[0],*wifi=(id)views[1],*ethernet=(id)views[4];
  QA([title.stringValue isEqual:@"SIEĆ"] && title.alignment==NSTextAlignmentLeft && NSMinX(title.frame)==0);
  QA(fabs(title.font.pointSize-WBDesktopReadoutHeading)<.01);
  QA([wifi.stringValue isEqual:@"WI-FI"] && [ethernet.stringValue isEqual:@"ETHERNET"]);
  QA(NSMinY(views[3].frame)-NSMaxY(ethernet.frame)>=8);
  QA(NSMinY(views[6].frame)>=NSMaxY(views[7].frame));
  [v setFrameSize:NSMakeSize(600,380)];[v resizeSubviewsWithOldSize:NSMakeSize(600,720)];
  QA(NSMaxY(net.frame)<=NSHeight(v.bounds));
  puts("PASS: Speedtest follows last visible disk/share row; room reserved and resize bounded.");
  return 0;
 }
}
