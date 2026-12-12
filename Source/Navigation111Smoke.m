#define main wbNavigationAppMain
#import "Workbench.m"
#undef main
@interface WBNavigation111App : WorkbenchApp
@property NSUserDefaults *testDefaults;
@property NSURL *attempt;
@property NSURL *opened;
@property int mountStatus;
@end
@implementation WBNavigation111App
-(NSUserDefaults *)networkConnectDefaults { return self.testDefaults; }
-(void)mountNetworkAddress:(NSURL *)url completion:(void (^)(int,NSArray<NSString *> *))completion {
    self.attempt=url;
    completion(self.mountStatus,self.mountStatus==0?@[@"/Volumes/Synthetic111"]:@[]);
}
-(void)openDrawer:(NSURL *)u smoke:(BOOL)smoke { self.opened=u; }
@end
@interface WBPath111Editor : NSTextView
@property NSPasteboard *testClipboard;
@end
@implementation WBPath111Editor
-(void)paste:(id)sender { [self readSelectionFromPasteboard:self.testClipboard type:NSPasteboardTypeString]; }
-(void)copy:(id)sender {
    [self.testClipboard declareTypes:@[NSPasteboardTypeString] owner:nil];
    [self writeSelectionToPasteboard:self.testClipboard types:@[NSPasteboardTypeString]];
}
@end
@interface WBPath111Window : WBWindow
@property WBPath111Editor *testEditor;
@end
@implementation WBPath111Window
-(NSPasteboard *)pathTextClipboard { return self.testEditor.testClipboard; }
-(NSText *)fieldEditor:(BOOL)create forObject:(id)object {
    if(!self.testEditor && create){
        self.testEditor=[[WBPath111Editor alloc] initWithFrame:NSZeroRect];
        self.testEditor.fieldEditor=YES; self.testEditor.richText=NO;
        self.testEditor.testClipboard=[NSPasteboard pasteboardWithUniqueName];
    }
    return self.testEditor;
}
@end
static BOOL wb111Wait(BOOL (^condition)(void)) {
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:5];
    while(!condition() && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    return condition();
}
static NSEvent *wb111Key(WBWindow *w,NSString *c,unsigned short code,NSEventModifierFlags mods) {
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:mods timestamp:0
                       windowNumber:w.windowNumber context:nil characters:c charactersIgnoringModifiers:c isARepeat:NO keyCode:code];
}
static void wb111EnterAddress(WBNavigation111App *app,NSString *text) {
    [app.networkConnectPanel makeFirstResponder:nil];
    app.networkConnectAddress.stringValue=text;
}
#define CHECK(c) do { if(!(c)){ fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#c);return 1; } } while(0)
static int run111(NSString *fixture,NSString *locale) {
    DLStart(locale);
    (void)[NSApplication sharedApplication];
    folderCache=[NSCache new]; sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    wbListQueue=[NSOperationQueue new]; wbRecentPaths=[NSMutableOrderedSet orderedSet];
    NSURL *base=[NSURL fileURLWithPath:fixture isDirectory:YES].URLByStandardizingPath;
    NSURL *deep=[base URLByAppendingPathComponent:@"Ścieżka długa 111/jedna długa część/inna część ścieżki/Trzeci katalog" isDirectory:YES];
    NSURL *other=[base URLByAppendingPathComponent:@"Inny katalog" isDirectory:YES];
    for(NSURL *u in @[deep,other]) CHECK([NSFileManager.defaultManager createDirectoryAtURL:u withIntermediateDirectories:YES attributes:nil error:nil]);
    WBNavigation111App *app=[WBNavigation111App new];
    app.testDefaults=[[NSUserDefaults alloc] initWithSuiteName:[@"Navigation111-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    WBPath111Window *window=[[WBPath111Window alloc] initWithContentRect:NSMakeRect(0,0,1100,650)
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    app.window=window; app.desktop=[[DesktopSurface alloc] initWithFrame:window.contentView.bounds];
    window.contentView=app.desktop; app.drawers=[NSMutableArray array];
    Desk *d=[Desk new]; d.window=window; d.smoke=YES;
    [d buildIn:app.desktop frame:NSMakeRect(0,0,400,380)]; [app.drawers addObject:d];
    [d navigate:deep remember:NO completion:nil];
    CHECK(wb111Wait(^BOOL{return !d.listingBusy;}));
    CHECK(d.pathCrumbs.subviews.count==3);
    WBPathCrumbButton *fold=(WBPathCrumbButton *)d.pathCrumbs.subviews[1];
    CHECK(fold.collapsedURLs.count>2);
    CHECK([fold.collapsedURLs.lastObject.path isEqualToString:deep.URLByDeletingLastPathComponent.path]);
    NSPoint pos=[d.pathView convertPoint:NSMakePoint(NSWidth(d.pathView.bounds)-8,10) toView:nil];
    NSView *hit=[window.contentView hitTest:[window.contentView convertPoint:pos fromView:nil]];
    CHECK(hit==d.pathView);
    [window sendEvent:[NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:pos modifierFlags:0 timestamp:0
                     windowNumber:window.windowNumber context:nil eventNumber:11 clickCount:1 pressure:1]];
    WBPath111Editor *editor=(WBPath111Editor *)d.pathView.currentEditor;
    CHECK(editor && d.pathCrumbs.hidden && [editor.string isEqualToString:deep.path]);
    CHECK(NSEqualRanges(editor.selectedRange,NSMakeRange(0,deep.path.length)));
    [editor.testClipboard declareTypes:@[NSPasteboardTypeString] owner:nil];
    [editor.testClipboard setString:other.path forType:NSPasteboardTypeString];
    [editor paste:nil];
    CHECK([editor.string isEqualToString:other.path]);
    [editor keyDown:wb111Key(window,@"\r",36,0)];
    CHECK(wb111Wait(^BOOL{return !d.listingBusy && [d.directory.path isEqualToString:other.path];}));
    CHECK(!d.pathEditing && !d.pathCrumbs.hidden);
    [d focusPath:nil]; editor=(WBPath111Editor *)d.pathView.currentEditor;
    CHECK(NSEqualRanges(editor.selectedRange,NSMakeRange(0,other.path.length)));
    [editor insertText:@"unsubmitted" replacementRange:NSMakeRange(NSNotFound,0)];
    [editor keyDown:wb111Key(window,@"\e",53,0)];
    CHECK(!d.pathEditing && [d.directory.path isEqualToString:other.path]);
    NSRect w=d.pane.frame; w.size.width=1000; d.pane.frame=w;
    [d refreshPathBreadcrumbs];
    WBPathCrumbButton *ancestor=nil;
    for(WBPathCrumbButton *button in d.pathCrumbs.subviews) if([button.folderURL.path isEqualToString:base.path])ancestor=button;
    CHECK(ancestor);
    [ancestor performClick:nil];
    CHECK(wb111Wait(^BOOL{return !d.listingBusy && [d.directory.path isEqualToString:base.path];}));

    [app connectToServer:nil];
    CHECK(app.networkConnectPanel && app.networkConnectButton);
    wb111EnterAddress(app,@"smb://user:secret@example.invalid/share");
    [app addNetworkFavorite:nil];
    CHECK([app networkFavoriteAddresses].count==0);
    wb111EnterAddress(app,@"smb://example.invalid/share");
    [app addNetworkFavorite:nil]; [app addNetworkFavorite:nil];
    CHECK([app networkFavoriteAddresses].count==1);
    wb111EnterAddress(app,@"smb://another.invalid/share");
    [app selectedNetworkFavorite:nil];
    CHECK([[app liveNetworkConnectAddress] isEqualToString:@"smb://example.invalid/share"]);
    app.mountStatus=EIO;
    [app requestNetworkConnect:nil];
    CHECK(app.attempt && !app.networkConnectBusy && app.networkConnectStatus.stringValue.length);
    CHECK([[app liveNetworkConnectAddress] isEqualToString:@"smb://example.invalid/share"]);
    [app dismissNetworkConnect:nil];
    [app connectToServer:nil];
    CHECK([[app liveNetworkConnectAddress] isEqualToString:@"smb://example.invalid/share"]);
    [app.networkConnectFavorites selectItemAtIndex:1];
    [app removeNetworkFavorite:nil];
    CHECK([app networkFavoriteAddresses].count==0);
    app.mountStatus=0;
    [app requestNetworkConnect:nil];
    CHECK(!app.networkConnectPanel && [app.opened.path isEqualToString:@"/Volumes/Synthetic111"]);
    puts("PASS: breadcrumbs, narrow edit target, paste/Return/Escape, ancestor, SMB favorites, failure/retry/reopen and system-mount handoff (mock)");
    return 0;
}
int main(int argc,char **argv) {
    @autoreleasepool { return argc==3?run111(@(argv[1]),@(argv[2])):2; }
}
