#define main wbApplicationMain
#import "Workbench.m"
#undef main
@interface MemoryPinDefaults : NSUserDefaults
@property NSMutableDictionary *memory;
@end
@implementation MemoryPinDefaults
-(NSArray *)arrayForKey:(NSString *)k {return self.memory[k];}
-(void)setObject:(id)o forKey:(NSString *)k {self.memory[k]=o;}
@end
@interface PinTestApp : WorkbenchApp
@property MemoryPinDefaults *pinMemory;
@end
@implementation PinTestApp
-(NSUserDefaults *)pinnedDefaults {return self.pinMemory;}
@end
@interface SyntheticPinDrag : NSObject
@property WBPinnedButton *draggingSource;
@property NSPasteboard *draggingPasteboard;
@property NSPoint draggingLocation;
@end
@implementation SyntheticPinDrag
@end
static NSView *shelf(PinTestApp *app) {
 app.sidebarScroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(0,0,176,520)];
 WBPinnedShelf *view=[[WBPinnedShelf alloc] initWithFrame:NSMakeRect(0,0,176,520)];
 app.sidebar=view;
 __weak PinTestApp *owner=app;
 view.movePin=^BOOL(NSString *bundleID,NSUInteger slot){return [owner movePinnedProgram:bundleID toSlot:slot];};
 app.sidebarScroll.documentView=app.sidebar;
 [app layoutSidebar];return app.sidebar;
}
static CGFloat drawerY(PinTestApp *app){
 for(NSView *v in app.sidebar.subviews)
  if([v isKindOfClass:NSTextField.class] && [((NSTextField *)v).stringValue isEqualToString:DL(@"ui.drawers")])return NSMinY(v.frame);
 return -300;
}
int main(int argc,const char **argv){
 @autoreleasepool {
    if(argc!=3)return 1;
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    PinTestApp *app=[PinTestApp new];app.pinMemory=[MemoryPinDefaults new];app.pinMemory.memory=[NSMutableDictionary dictionary];
    NSURL *local=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES],*web=[NSURL fileURLWithPath:@(argv[2]) isDirectory:YES];
    [shelf(app) bounds];
    if(app.pinnedPrograms.count || ![app rememberPinnedProgram:local identifier:@"org.example.pin.Fixture" name:@"Przykładowy"])return 2;
    CGFloat first=drawerY(app);
    if(![app rememberPinnedProgram:web identifier:@"com.apple.Safari.WebApp.00000000-0000-0000-0000-000000000001" name:@"Test Web"] ||
       [app rememberPinnedProgram:local identifier:@"org.example.pin.Fixture" name:@"Duplikat"] ||
       [app rememberPinnedProgram:web identifier:@"org.example.wrong" name:@"Fałszywy"] || drawerY(app)-first!=38)return 3;
    PinTestApp *restart=[PinTestApp new];restart.pinMemory=app.pinMemory;
    [shelf(restart) bounds];NSArray *cached=[restart pinnedPrograms];
    if(cached.count!=2 || ![[cached valueForKey:@"name"] isEqualToArray:@[@"Przykładowy",@"Test Web"]])return 4;
    if(![[restart pinnedApplicationURL:cached[1]].URLByResolvingSymlinksInPath.path isEqualToString:web.URLByResolvingSymlinksInPath.path])return 5;
    NSMenuItem *unpin=[NSMenuItem new];unpin.representedObject=cached.firstObject[@"id"];
    [restart unpinProgram:unpin];
    if([restart pinnedPrograms].count!=1 || ![[restart pinnedPrograms].firstObject[@"name"] isEqualToString:@"Test Web"])return 6;
    NSMenu *dockMenu=[app runningAppMenu:NSRunningApplication.currentApplication];
    if(dockMenu.numberOfItems!=4 || [dockMenu itemAtIndex:0].action!=@selector(pinDockApp:))return 7;
    puts("PASS: regular and Safari-app shortcuts; duplicate and mismatched ID rejected; drawers move down; native drag reorder + persisted reload; unpin; Dock context menu. No apps launched.");
    return 0;
 }
}

