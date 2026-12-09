#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <sys/mount.h>
#include <stdatomic.h>
#include <string.h>

static const char remotePath[]="/Volumes/WB-ONLY-MOCK-SMOKE";
static _Atomic int remoteID=71, unmounts=0, failUnmount=0;
static int wbSmokeGetFSStat(struct statfs *entries,int capacity,int flags){
    if(!entries)return 2;
    if(capacity<(int)(2*sizeof(*entries)))return -1;
    memset(entries,0,2*sizeof(*entries));
    entries[0].f_flags=MNT_LOCAL;
    strlcpy(entries[0].f_mntonname,"/",sizeof(entries[0].f_mntonname));
    entries[1].f_fsid.val[0]=atomic_load(&remoteID);
    strlcpy(entries[1].f_mntonname,remotePath,sizeof(entries[1].f_mntonname));
    return 2;
}
#define getfsstat wbSmokeGetFSStat
#define main wbRealMain
#import "Workbench.m"
#undef main
#undef getfsstat

static NSUInteger shownPopovers;
static NSMenu *openedMenu;
static NSView *positioningView;
static void stubShowPopover(id self,SEL cmd,NSRect rect,NSView *view,NSRectEdge edge) {
    shownPopovers++; positioningView=view;
}
static BOOL stubShowMenu(NSMenu *self,SEL cmd,NSMenuItem *item,NSPoint loc,NSView *anchor) {
    openedMenu=self;return YES;
}
static BOOL stubUnmount(id self,SEL cmd,NSURL *url,NSError **err) {
    if(strcmp(url.fileSystemRepresentation,remotePath)!=0)abort();
    atomic_fetch_add(&unmounts,1);
    if(atomic_load(&failUnmount)){
        if(err)*err=[NSError errorWithDomain:NSPOSIXErrorDomain code:EBUSY userInfo:@{NSLocalizedDescriptionKey:@"Mock EBUSY detail"}];
        return NO;
    }
    return YES;
}
@interface WBQAApp : WorkbenchApp
@property NSUInteger refreshes, rescans;
@property NSString *errorDetail;
@end
@implementation WBQAApp
-(void)volumesChanged:(NSNotification *)n { self.refreshes++; }
-(void)scanSharedFolders:(NSTimer *)timer { self.rescans++; }
-(void)unmountFailure:(NSString *)path detail:(NSString *)detail {
    self.errorDetail=detail;
    [super unmountFailure:path detail:detail];
}
@end
#define REQUIRE(...) do { if(!(__VA_ARGS__)){ fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#__VA_ARGS__);return 1;} } while(0)
static BOOL spin(BOOL (^ready)(void)){
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:3];
    while(!ready() && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    return ready();
}
static NSString *fmt(long long n){
    return [NSByteCountFormatter stringFromByteCount:n countStyle:NSByteCountFormatterCountStyleFile];
}
int main(int argc,char **argv) {
 @autoreleasepool {
    if(argc!=2)return 2;
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    method_setImplementation(class_getInstanceMethod(NSPopover.class,@selector(showRelativeToRect:ofView:preferredEdge:)),(IMP)stubShowPopover);
    method_setImplementation(class_getInstanceMethod(NSMenu.class,@selector(popUpMenuPositioningItem:atLocation:inView:)),(IMP)stubShowMenu);
    Method eject=class_getInstanceMethod(object_getClass(NSWorkspace.sharedWorkspace),@selector(unmountAndEjectDeviceAtURL:error:));
    REQUIRE(eject!=NULL);
    method_setImplementation(eject,(IMP)stubUnmount);
    folderCache=[NSCache new]; wbRecentPaths=[NSMutableOrderedSet orderedSet];
    wbListQueue=[NSOperationQueue new]; wbListQueue.maxConcurrentOperationCount=3;
    sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    wbShareQueue=dispatch_queue_create("drawerland.safe.qa.props.shares",DISPATCH_QUEUE_SERIAL);
    NSURL *directory=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES].URLByStandardizingPath;
    NSURL *small=[directory URLByAppendingPathComponent:@"Only Picture.jpg"],*large=[directory URLByAppendingPathComponent:@"Only Archive.dmg"];
    NSError *error=nil;
    REQUIRE([[NSMutableData dataWithLength:1024] writeToURL:small options:0 error:&error]);
    REQUIRE([[NSMutableData dataWithLength:2049] writeToURL:large options:0 error:&error]);
    WBQAApp *app=[WBQAApp new];
    app.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,820,540) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    app.desktop=[[NSView alloc] initWithFrame:app.window.contentView.bounds];
    app.window.contentView=app.desktop;
    Desk *desk=[Desk new]; app.drawers=[NSMutableArray arrayWithObject:desk]; app.active=desk;
    desk.window=app.window; desk.smoke=YES;
    DLStart(@"en");
    [desk buildIn:app.desktop frame:NSMakeRect(0,0,530,465)];
    [desk navigate:directory remember:NO completion:nil];
    REQUIRE(spin(^BOOL{return desk.listLoaded && !desk.listingBusy;}) && desk.items.count==2);
    NSMutableDictionary *sizes=[NSMutableDictionary dictionary];
    for(NSDictionary *item in desk.items)sizes[item[@"name"]]=item[@"size"];
    REQUIRE([sizes[@"Only Picture.jpg"] isEqual:@1024] && [sizes[@"Only Archive.dmg"] isEqual:@2049]);
    [desk.table selectRowIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0,2)] byExtendingSelection:NO];
    REQUIRE([(id<NSMenuItemValidation>)app validateMenuItem:[[NSMenuItem alloc] initWithTitle:@"x" action:@selector(showActiveProperties:) keyEquivalent:@"i"]]);
    for(NSString *language in @[@"en",@"pl"]) {
        DLStart(language);
        [app showActiveProperties:nil];
        NSPopover *pop=desk.propertiesPopover;
        REQUIRE(pop && pop.behavior==NSPopoverBehaviorTransient && positioningView==desk.table && !app.window.attachedSheet);
        NSArray *views=pop.contentViewController.view.subviews;
        REQUIRE(views.count==3 && [views[1] isKindOfClass:NSScrollView.class]);
        NSString *body=[[(NSScrollView *)views[1] documentView] string];
        NSString *footer=[(NSTextField *)views[2] stringValue];
        REQUIRE([body containsString:@"Only Picture.jpg"] && [body containsString:@"Only Archive.dmg"] &&
                [body containsString:DL(@"ui.info_disk_image")] && [body containsString:DL(@"ui.info_jpeg")] &&
                [body containsString:fmt(1024)] && [body containsString:fmt(2049)] &&
                ![body containsString:directory.path] && ![body containsString:@"file://"]);
        REQUIRE([footer isEqualToString:[NSString localizedStringWithFormat:DL(@"ui.info_size_total"),fmt(3073)]]);
        printf("Properties %s: %s | %s\n",language.UTF8String,body.UTF8String,footer.UTF8String);
    }
    NSString *path=@(remotePath);
    wbMountedShares=wbNetworkMounts();
    NSButton *button=[NSButton new];button.identifier=path;
    [app networkShareMenu:button];
    REQUIRE(openedMenu.itemArray.count==1 && openedMenu.itemArray[0].action==@selector(unmountFromMenu:));
    NSMenuItem *menuItem=openedMenu.itemArray[0];
    REQUIRE([menuItem.title isEqualToString:DL(@"ui.unmount_share")]);
    REQUIRE([menuItem.representedObject[@"path"] isEqualToString:path]);
    [app unmountFromMenu:menuItem];
    REQUIRE(spin(^BOOL{return app.rescans==1 && app.refreshes==1;}) && atomic_load(&unmounts)==1 && !app.errorDetail);
    atomic_store(&remoteID,72);
    [app unmountFromMenu:menuItem];
    REQUIRE(app.refreshes==2 && [app.errorDetail isEqualToString:DL(@"ui.unmount_gone")] && atomic_load(&unmounts)==1);
    activeFileJobs=1;
    [app unmountFromMenu:menuItem];
    REQUIRE([app.errorDetail isEqualToString:DL(@"ui.unmount_busy")] && atomic_load(&unmounts)==1);
    activeFileJobs=0;
    wbMountedShares=wbNetworkMounts();
    [app networkShareMenu:button];
    atomic_store(&failUnmount,1);
    [app unmountFromMenu:openedMenu.itemArray[0]];
    REQUIRE(spin(^BOOL{return app.rescans==2 && app.refreshes==3;}) && atomic_load(&unmounts)==2 &&
            [app.errorDetail isEqualToString:@"Mock EBUSY detail"]);
    BOOL notice=NO;
    for(NSView *view in app.desktop.subviews)
        if([view isKindOfClass:NSTextField.class] && [[(NSTextField *)view stringValue] containsString:@"Mock EBUSY detail"])
            notice=YES;
    REQUIRE(notice);
    REQUIRE(!app.window.isVisible);
    puts("PASS: AppKit multi-selection Properties, exact source bytes, formatter total, nonmodal popover/eject menu, safely mocked unmount, stale/busy guards, failure detail and refresh.");
 }
 return 0;
}
