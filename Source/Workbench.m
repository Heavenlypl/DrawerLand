#import <AppKit/AppKit.h>
#import <NetFS/NetFS.h>
#include <fts.h>
#import <ApplicationServices/ApplicationServices.h>
#include <copyfile.h>
#include <limits.h>
#include <sys/stat.h>
#include <sys/mount.h>
#include <errno.h>
#include <fcntl.h>
#include <dirent.h>
#include <unistd.h>
#import "LocaleEngine.h"
#import "TransferReport.inc"
#import "WorkbenchUpdates.inc"
#import "WorkbenchTheme.inc"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "WorkbenchStatus.m"
#import "WorkbenchNetwork.inc"
#import <QuartzCore/QuartzCore.h>
#import <Quartz/QuickLookUI.h>
#import <QuickLookThumbnailing/QuickLookThumbnailing.h>
#import <ImageIO/ImageIO.h>
#include <CommonCrypto/CommonDigest.h>
#import "ShareSizeHistory.inc"
#import <SystemConfiguration/SystemConfiguration.h>

static NSURL *computerURL(void) { return [NSURL URLWithString:@"filelister://computer/napedy"]; }
static BOOL isComputer(NSURL *u) { return [u.absoluteString isEqualToString:computerURL().absoluteString]; }
#import "WorkbenchSMBBrowser.inc"
static NSString *computerName(void) {
    NSString *name=CFBridgingRelease(SCDynamicStoreCopyComputerName(NULL,NULL));
    NSArray *parts=[[name ?: DL(@"ui.this_mac") componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]
                    filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    return [parts componentsJoinedByString:@" "];
}
static NSArray<NSDictionary *> *drives(void) {
    NSArray *keys=@[NSURLVolumeIsLocalKey,NSURLVolumeNameKey];
    NSArray<NSURL *> *urls=[NSFileManager.defaultManager mountedVolumeURLsIncludingResourceValuesForKeys:keys options:NSVolumeEnumerationSkipHiddenVolumes];
    NSMutableArray *out=[NSMutableArray array]; NSMutableSet *seen=[NSMutableSet set];
    for(NSURL *u in [@[[NSURL fileURLWithPath:@"/" isDirectory:YES]] arrayByAddingObjectsFromArray:urls?:@[]]) {
        if([seen containsObject:u.path]) continue; [seen addObject:u.path];
        NSDictionary *v=[u resourceValuesForKeys:keys error:nil];
        NSString *name=v[NSURLVolumeNameKey] ?: (u.lastPathComponent.length>1 ? u.lastPathComponent : DL(@"ui.startup_disk"));
        BOOL remote=v[NSURLVolumeIsLocalKey] && ![v[NSURLVolumeIsLocalKey] boolValue];
        [out addObject:@{@"url":u,@"name":name,@"folder":@YES,@"volume":@YES,@"remote":@(remote)}];
    }
    return out;
}

@interface DesktopSurface : WBThemeSurface
@property(copy) void (^openComputer)(NSPoint);
@property(copy) void (^clearLauncherStack)(void);
@property(copy) void (^desktopAppearanceChanged)(void);
@property(nonatomic) NSImage *desktopWallpaper;
@property(nonatomic) CGFloat wallpaperOpacity;
@property(nonatomic) BOOL programsOverlay;
@end
@implementation DesktopSurface
-(instancetype)initWithFrame:(NSRect)frame {
    if((self=[super initWithFrame:frame]))_wallpaperOpacity=.38;
    return self;
}
-(void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    __weak DesktopSurface *weakSelf=self;
    dispatch_async(dispatch_get_main_queue(),^{
        DesktopSurface *surface=weakSelf;
        if(surface.desktopAppearanceChanged)surface.desktopAppearanceChanged();
    });
}
-(void)setWallpaperOpacity:(CGFloat)value {
    _wallpaperOpacity=isfinite(value)?MAX(0,MIN(1,value)):.38;
    [self setNeedsDisplay:YES];
}
-(void)setDesktopWallpaper:(NSImage *)image {
    _desktopWallpaper=image; [self setNeedsDisplay:YES];
}
-(void)drawRect:(NSRect)dirty {
    [super drawRect:dirty];
    NSImage *image=self.desktopWallpaper;
    if(!image || self.wallpaperOpacity<=0 || image.size.width<=0 || image.size.height<=0)return;
    NSRect b=self.bounds;
    CGFloat fill=MAX(NSWidth(b)/image.size.width,NSHeight(b)/image.size.height);
    NSSize size=NSMakeSize(image.size.width*fill,image.size.height*fill);
    NSRect destination=NSMakeRect(NSMidX(b)-size.width/2,NSMidY(b)-size.height/2,size.width,size.height);
    [image drawInRect:destination fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
             fraction:self.wallpaperOpacity respectFlipped:YES hints:nil];
}
-(void)setFrameSize:(NSSize)size {
    [super setFrameSize:size];
    if(self.desktopWallpaper)[self setNeedsDisplay:YES];
}
-(BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
-(void)mouseDown:(NSEvent *)e {
    if(self.clearLauncherStack)self.clearLauncherStack();
    if(e.clickCount==2 && self.openComputer) self.openComputer([self convertPoint:e.locationInWindow fromView:nil]); }
@end
@interface SidebarSurface : NSView
@end
@implementation SidebarSurface
-(BOOL)isFlipped { return YES; }
@end

static NSTextField *label(NSString *s, CGFloat sz, NSFontWeight w, NSColor *c, NSRect r) {
    NSTextField *v=[NSTextField labelWithString:s];
    v.frame=r; v.font=[NSFont systemFontOfSize:sz weight:w]; v.textColor=c;
    v.lineBreakMode=NSLineBreakByTruncatingMiddle;
    return v;
}

@interface WBFindRow : NSTableRowView
@property(nonatomic) NSInteger findKind;
@property(nonatomic) BOOL compareMarked;
@end
@implementation WBFindRow
-(void)setFindKind:(NSInteger)value { if(_findKind!=value){_findKind=value; self.needsDisplay=YES;} }
-(void)setCompareMarked:(BOOL)value { if(_compareMarked!=value){_compareMarked=value; self.needsDisplay=YES;} }
-(void)drawCompareMark:(NSRect)dirty {
    if(!self.compareMarked)return;
    [wbThemeColor(WBThemeSearchAmberMarker) setFill];
    NSRectFill(NSIntersectionRect(dirty,NSMakeRect(NSMaxX(self.bounds)-5,NSMinY(self.bounds),5,NSHeight(self.bounds))));
}
-(void)drawBackgroundInRect:(NSRect)dirty {
    [super drawBackgroundInRect:dirty];
    if(self.compareMarked && !self.selected){
        [wbThemeColor(WBThemeSearchOther) setFill]; NSRectFill(NSIntersectionRect(self.bounds,dirty));
    }
    [self drawCompareMark:dirty];
    if(self.findKind && !self.selected){
        [wbThemeColor(self.findKind==1?WBThemeSearchFirst:WBThemeSearchOther) setFill];
        NSRectFill(NSIntersectionRect(self.bounds,dirty));
    }
}
-(void)drawSelectionInRect:(NSRect)dirty {
    if(!self.selected || self.selectionHighlightStyle==NSTableViewSelectionHighlightStyleNone)return;
    [wbThemeColor(self.emphasized?WBThemeSelection:WBThemeSelectionInactive) setFill];
    NSRectFill(NSIntersectionRect(self.bounds,dirty));
    [self drawCompareMark:dirty];
    if(self.findKind){
        [wbThemeColor(self.findKind==1?WBThemeSearchBlueMarker:WBThemeSearchAmberMarker) setFill];
        NSRectFill(NSIntersectionRect(dirty,NSMakeRect(NSMinX(self.bounds),NSMinY(self.bounds),4,NSHeight(self.bounds))));
    }
}
@end

static NSRect previewRect(NSRect screen,NSUserDefaults *defaults) {
    CGFloat savedW=[defaults doubleForKey:@"PreviewWidth"], savedH=[defaults doubleForKey:@"PreviewHeight"];
    CGFloat w=MIN(MAX(100,NSWidth(screen)-32), MAX(320,savedW>0?savedW:NSWidth(screen)*.6));
    CGFloat h=MIN(MAX(100,NSHeight(screen)-62), MAX(230,savedH>0?savedH:NSHeight(screen)*.6));
    return NSMakeRect(round(NSMidX(screen)-w/2),round(NSMidY(screen)-h/2),round(w),round(h));
}
static NSString *drawerName(NSString *path) {
    NSString *cloud=[NSHomeDirectory() stringByAppendingPathComponent:@"Library/Mobile Documents/com~apple~CloudDocs"];
    if([path.stringByStandardizingPath isEqualToString:cloud.stringByStandardizingPath])return @"iCloud";
    return path.lastPathComponent.length?path.lastPathComponent:path;
}
typedef NS_ENUM(NSInteger, WBPreviewAvailability) {
    WBPreviewLocal, WBPreviewCloudPending, WBPreviewCloudError
};
typedef WBPreviewAvailability (^WBPreviewProbe)(NSURL *, NSError **);
typedef BOOL (^WBPreviewDownload)(NSURL *, NSError **);

static WBPreviewAvailability wbPreviewAvailability(NSURL *url, NSError **err) {
    // Use a fresh URL: values from the directory listing can predate eviction/download.
    NSURL *fresh=[NSURL fileURLWithPath:url.path];
    NSArray *keys=@[NSURLIsUbiquitousItemKey, NSURLUbiquitousItemDownloadingStatusKey, NSURLUbiquitousItemDownloadingErrorKey];
    NSError *readError=nil;
    NSDictionary *values=[fresh resourceValuesForKeys:keys error:&readError];
    if(![values[NSURLIsUbiquitousItemKey] boolValue]){
        // A metadata failure is actionable for iCloud Drive. Leave ordinary/macOS
        // network Quick Look handling alone for non-ubiquitous items.
        if(readError && [url.path hasPrefix:[NSHomeDirectory() stringByAppendingPathComponent:
            @"Library/Mobile Documents/"]]){ if(err)*err=readError; return WBPreviewCloudError; }
        return WBPreviewLocal;
    }
    NSString *status=values[NSURLUbiquitousItemDownloadingStatusKey];
    if([status isEqual:NSURLUbiquitousItemDownloadingStatusCurrent] ||
       [status isEqual:NSURLUbiquitousItemDownloadingStatusDownloaded])return WBPreviewLocal;
    NSError *failure=values[NSURLUbiquitousItemDownloadingErrorKey];
    if(failure){ if(err)*err=failure; return WBPreviewCloudError; }
    return WBPreviewCloudPending;
}

@interface WBPreviewRequest : NSObject
@property(atomic) BOOL cancelled;
@property BOOL started;
@property BOOL waitingForCloud;
@property BOOL retrying;
@property NSTimeInterval retryAcceptedAt;
@end
@implementation WBPreviewRequest
@end

@interface WBPreviewWindow : NSPanel <NSWindowDelegate>
@property QLPreviewView *nativePreview;
@property NSView *cloudOverlay;
@property NSTextField *cloudMessage;
@property NSButton *cloudRetry;
@property NSURL *shownURL;
@property WBPreviewRequest *request;
@property(copy) WBPreviewProbe probe;
@property(copy) WBPreviewDownload download;
@property NSTimeInterval timeout;
@property NSTimeInterval pollInterval;
@property NSArray<NSURL *> *files;
@property NSUInteger currentIndex;
@property(copy) NSURL *(^stepFile)(NSInteger);
@property(weak) NSTableView *originTable;
@property(weak) NSView *returnToResponder;
-(void)configurePreview:(QLPreviewView *)view;
-(void)showURL:(NSURL *)url;
-(void)scheduleCloudProbe:(NSURL *)url request:(WBPreviewRequest *)request;
-(void)showFileAt:(NSUInteger)i;
@end
@implementation WBPreviewWindow
-(void)windowDidEndLiveResize:(NSNotification *)note {
    if(note.object!=self)return;
    NSSize size=self.contentView.frame.size;
    if(size.width<100 || size.height<100)return;
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    [d setDouble:size.width forKey:@"PreviewWidth"]; [d setDouble:size.height forKey:@"PreviewHeight"];
}
-(void)configurePreview:(QLPreviewView *)view {
    NSView *surface=[[NSView alloc] initWithFrame:self.contentView.bounds];
    view.frame=surface.bounds;
    view.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    [surface addSubview:view]; self.nativePreview=view;
    NSView *overlay=[[NSView alloc] initWithFrame:surface.bounds];
    overlay.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    overlay.hidden=YES;
    [surface addSubview:overlay]; self.cloudOverlay=overlay;
    NSTextField *message=[NSTextField wrappingLabelWithString:@""];
    message.alignment=NSTextAlignmentCenter;
    message.font=[NSFont systemFontOfSize:15 weight:NSFontWeightMedium];
    NSButton *retry=[NSButton buttonWithTitle:DL(@"ui.preview_cloud_retry") target:self action:@selector(retryCloudPreview:)];
    self.cloudMessage=message; self.cloudRetry=retry;
    NSStackView *stack=[NSStackView stackViewWithViews:@[message,retry]];
    stack.orientation=NSUserInterfaceLayoutOrientationVertical;
    stack.alignment=NSLayoutAttributeCenterX; stack.spacing=14;
    stack.translatesAutoresizingMaskIntoConstraints=NO; [overlay addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:overlay.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:overlay.centerYAnchor],
        [stack.widthAnchor constraintLessThanOrEqualToConstant:470],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:overlay.leadingAnchor constant:20],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:overlay.trailingAnchor constant:-20],
        [message.widthAnchor constraintEqualToAnchor:stack.widthAnchor]
    ]];
    self.contentView=surface;
}
-(void)stopPreviewRequest {
    self.request.cancelled=YES;
    self.request=nil;
}
-(void)presentCloudStatus:(NSString *)status error:(NSError *)error retry:(BOOL)retry {
    self.nativePreview.previewItem=nil;
    self.nativePreview.hidden=YES;
    self.cloudMessage.stringValue=error.localizedDescription.length ?
        [NSString stringWithFormat:@"%@\n%@",status,error.localizedDescription] : status;
    self.cloudRetry.hidden=!retry;
    self.cloudOverlay.hidden=NO;
}
-(void)probeURL:(NSURL *)url request:(WBPreviewRequest *)request {
    WBPreviewProbe probe=self.probe;
    WBPreviewDownload download=self.download;
    __weak WBPreviewWindow *weakSelf=self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        if(request.cancelled)return;
        NSError *probeError=nil;
        WBPreviewAvailability state=probe?probe(url,&probeError):wbPreviewAvailability(url,&probeError);
        dispatch_async(dispatch_get_main_queue(), ^{
            WBPreviewWindow *panel=weakSelf;
            if(!panel || panel.request!=request || request.cancelled)return;
            if(state==WBPreviewLocal){
                [panel stopPreviewRequest];
                panel.cloudOverlay.hidden=YES;
                panel.nativePreview.hidden=NO;
                panel.nativePreview.previewItem=(id<QLPreviewItem>)url;
                return;
            }
            if(state==WBPreviewCloudError && request.retryAcceptedAt>0 &&
               NSProcessInfo.processInfo.systemUptime-request.retryAcceptedAt<2){
                [panel scheduleCloudProbe:url request:request]; return;
            }
            if(state==WBPreviewCloudError && (!request.retrying || request.started)){
                [panel stopPreviewRequest];
                [panel presentCloudStatus:DL(@"ui.preview_cloud_failure") error:probeError retry:YES]; return;
            }
            request.waitingForCloud=YES;
            if(!request.started){
                request.started=YES;
                [panel presentCloudStatus:DL(@"ui.preview_cloud_downloading") error:nil retry:NO];
                dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
                    if(request.cancelled)return;
                    NSError *error=nil;
                    BOOL accepted=download?download(url,&error):
                        [NSFileManager.defaultManager startDownloadingUbiquitousItemAtURL:url error:&error];
                    dispatch_async(dispatch_get_main_queue(), ^{
                        WBPreviewWindow *owner=weakSelf;
                        if(!owner || owner.request!=request || request.cancelled)return;
                        if(!accepted){
                            [owner stopPreviewRequest];
                            [owner presentCloudStatus:DL(@"ui.preview_cloud_failure") error:error retry:YES]; return;
                        }
                        // File Provider may retain the prior error briefly after a retry.
                        if(request.retrying)request.retryAcceptedAt=NSProcessInfo.processInfo.systemUptime;
                        [owner scheduleCloudProbe:url request:request];
                    });
                });
            } else [panel scheduleCloudProbe:url request:request];
        });
    });
}
-(void)scheduleCloudProbe:(NSURL *)url request:(WBPreviewRequest *)request {
    NSTimeInterval interval=self.pollInterval>0?self.pollInterval:0.6;
    __weak WBPreviewWindow *weakSelf=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(interval*NSEC_PER_SEC)),dispatch_get_main_queue(), ^{
        WBPreviewWindow *panel=weakSelf;
        if(panel && panel.request==request && !request.cancelled)[panel probeURL:url request:request];
    });
}
-(void)beginPreviewURL:(NSURL *)url retrying:(BOOL)retrying {
    if(!url)return;
    [self stopPreviewRequest];
    self.shownURL=url;
    self.title=url.lastPathComponent ?: DL(@"ui.quick_look");
    self.nativePreview.previewItem=nil;
    self.nativePreview.hidden=YES;
    self.cloudOverlay.hidden=YES;
    WBPreviewRequest *request=[WBPreviewRequest new];
    request.retrying=retrying; self.request=request;
    if(retrying)[self presentCloudStatus:DL(@"ui.preview_cloud_downloading") error:nil retry:NO];
    [self probeURL:url request:request];
    NSTimeInterval timeout=self.timeout>0?self.timeout:30;
    __weak WBPreviewWindow *weakSelf=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(timeout*NSEC_PER_SEC)),dispatch_get_main_queue(), ^{
        WBPreviewWindow *panel=weakSelf;
        if(!panel || panel.request!=request || request.cancelled)return;
        [panel stopPreviewRequest];
        [panel presentCloudStatus:DL(request.waitingForCloud || request.retrying ?
            @"ui.preview_cloud_timeout" : @"ui.preview_item_timeout") error:nil retry:YES];
    });
}
-(void)showURL:(NSURL *)url { [self beginPreviewURL:url retrying:NO]; }
-(void)retryCloudPreview:(id)sender { [self beginPreviewURL:self.shownURL retrying:YES]; }
-(void)showFileAt:(NSUInteger)i {
    if(i>=self.files.count)return;
    self.currentIndex=i; [self showURL:self.files[i]];
}
-(void)windowWillClose:(NSNotification *)note {
    [self stopPreviewRequest];
    self.shownURL=nil;
    self.nativePreview.previewItem=nil;
    NSTableView *table=self.originTable;
    if(table.window && table.superview)[table.window makeFirstResponder:self.returnToResponder.window==table.window?self.returnToResponder:table];
}
-(void)windowDidResignKey:(NSNotification *)note {
    // Leaving the preview cancels its pending UI request, not the system download.
    if(self.request){ [self stopPreviewRequest]; self.shownURL=nil; [self close]; }
}
-(void)keyDown:(NSEvent *)e {
    if(!(e.modifierFlags&(NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption))){
        if(e.keyCode==49 || e.keyCode==53){ [self close]; return; }
        if(e.keyCode==125 || e.keyCode==126){
            [self showURL:self.stepFile?self.stepFile(e.keyCode==125?1:-1):nil]; return;
        }
        if(self.files.count>1 && (e.keyCode==123 || e.keyCode==124)){
            [self showFileAt:(self.currentIndex+self.files.count+(e.keyCode==124?1:-1))%self.files.count];
            return;
        }
    }
    [super keyDown:e];
}
-(void)sendEvent:(NSEvent *)e {
    if(e.type==NSEventTypeKeyDown && !(e.modifierFlags&(NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption)) &&
       (e.keyCode==49 || e.keyCode==53 || e.keyCode==125 || e.keyCode==126 ||
       (self.files.count>1 && (e.keyCode==123 || e.keyCode==124)))){[self keyDown:e];return;}
    [super sendEvent:e];
}
@end
static WBPreviewWindow *currentWBPreview;
static void wbClosePreviewForTable(NSTableView *table) {
    if(currentWBPreview.originTable==table){ [currentWBPreview close]; currentWBPreview=nil; }
}

@interface WBPathCrumbOverlay : NSView
@end
@implementation WBPathCrumbOverlay
-(NSView *)hitTest:(NSPoint)point {
    NSView *hit=[super hitTest:point];
    return hit==self?nil:hit;
}
@end
@interface WBPathCrumbButton : NSButton
@property NSURL *folderURL;
@property NSArray<NSURL *> *collapsedURLs;
@end
@implementation WBPathCrumbButton
-(BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
-(void)resetCursorRects { [self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor]; }
@end

@interface WBPathField : NSTextField
@property(copy) void (^revealPathEditor)(void);
-(BOOL)selectWholePathOnFirstClick:(NSEvent *)event;
@end
@implementation WBPathField
-(BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
-(BOOL)selectWholePathOnFirstClick:(NSEvent *)event {
    NSWindow *win=self.window;
    if(event.clickCount!=1 || !self.editable || !self.enabled || !win)return NO;
    NSText *before=self.currentEditor;
    if(before && win.firstResponder==before)return NO;  // already editing: normal caret placement
    if(!win.isKeyWindow)[win makeKeyWindow];
    if(self.revealPathEditor)self.revealPathEditor();
    [self selectText:nil];
    NSText *editor=self.currentEditor;
    if(!editor || win.firstResponder!=editor)return NO;
    [editor setSelectedRange:NSMakeRange(0,editor.string.length)];
    return YES;
}
-(void)mouseDown:(NSEvent *)event {
    if(![self selectWholePathOnFirstClick:event])[super mouseDown:event];
}
@end

#import "DragSpring.inc"
#import "ListerNameGestures.inc"

@interface WorkTable : NSTableView
@property(weak) NSView *alternateEventsView;
@property(copy) void (^activate)(void);
@property(copy) BOOL (^findKey)(NSEvent *);
@property(copy) BOOL (^configuredKey)(NSEvent *);
@property(copy) BOOL (^trashKey)(BOOL repeated);
@property(copy) NSArray<NSURL *> *(^previewFiles)(void);
@property(copy) NSURL *(^stepPreview)(NSInteger);
-(void)togglePreview:(id)sender;
@property(copy) void (^copyFiles)(void);
@property(copy) void (^pasteFiles)(void);
@property(copy) void (^cutFiles)(void);
@property WBDragSpring *dragSpring;
@property(copy) NSURL *(^dragFolderAtRow)(NSInteger);
@property(copy) NSString *(^listerNameAtRow)(NSInteger);
@property(copy) NSFont *(^listerNameFontAtRow)(NSInteger);
@property WBListGestureOverlay *nameMarqueeOverlay,*nameDropOverlay;
@property NSUInteger nameRowsRevision;
-(NSRect)visibleNameRectForRow:(NSInteger)row;
-(NSInteger)nameRowAtPoint:(NSPoint)point;
-(void)setNameDropFeedbackForRow:(NSInteger)row;
@property(copy) void (^revealDragFolder)(NSURL *);
@end
@implementation WorkTable
#import "ListerNameGesturesTable.inc"
-(NSURL *)dragFolderAtWindowPoint:(NSPoint)windowPoint {
    NSPoint point=[self convertPoint:windowPoint fromView:nil];
    if(!self.dragFolderAtRow || !NSPointInRect(point,self.visibleRect))return nil;
    return self.dragFolderAtRow([self nameRowAtPoint:point]);
}
-(void)updateDragSpring:(id<NSDraggingInfo>)drag {
    if(!self.dragSpring)self.dragSpring=[WBDragSpring new];
    NSURL *target=[self dragFolderAtWindowPoint:drag.draggingLocation];
    __weak WorkTable *weakSelf=self;
    [self.dragSpring track:drag target:target options:wbDragSpringDelay(NSUserDefaults.standardUserDefaults)
        reveal:^BOOL(NSURL *folder,NSPoint point){
            WorkTable *table=weakSelf;
            if(!table.window || !table.revealDragFolder || ![[table dragFolderAtWindowPoint:point] isEqual:folder])return NO;
            table.revealDragFolder(folder);
            return YES;
        }];
}
-(BOOL)wantsPeriodicDraggingUpdates { return YES; }
-(NSDragOperation)draggingEntered:(id<NSDraggingInfo>)drag {
    [self.dragSpring reset];
    NSDragOperation operation=[super draggingEntered:drag];
    [self updateDragSpring:drag]; return operation;
}
-(NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)drag {
    NSDragOperation operation=[super draggingUpdated:drag];
    [self updateDragSpring:drag]; return operation;
}
-(void)draggingExited:(id<NSDraggingInfo>)drag {
    [self setNameDropFeedbackForRow:-1]; [self.dragSpring reset]; [super draggingExited:drag];
}
-(void)draggingEnded:(id<NSDraggingInfo>)drag {
    [self.dragSpring reset];
    [self setNameDropFeedbackForRow:-1];
    if([NSTableView instancesRespondToSelector:_cmd])[super draggingEnded:drag];
}
-(BOOL)performDragOperation:(id<NSDraggingInfo>)drag {
    BOOL accepted=[super performDragOperation:drag];
    [self setNameDropFeedbackForRow:-1]; [self.dragSpring reset]; return accepted;
}
-(void)viewWillMoveToWindow:(NSWindow *)window {
    if(!window){[self.dragSpring reset]; [self setNameDropFeedbackForRow:-1];}
    [super viewWillMoveToWindow:window];
}
-(NSMenu *)menuForEvent:(NSEvent *)e {
    NSInteger r=[self rowAtPoint:[self convertPoint:e.locationInWindow fromView:nil]];
    if(r>=0 && ![self.selectedRowIndexes containsIndex:r])[self selectRowIndexes:[NSIndexSet indexSetWithIndex:r] byExtendingSelection:NO];
    else if(r<0)[self deselectAll:nil];
    return self.menu;
}
-(void)copy:(id)sender { if(self.copyFiles)self.copyFiles(); }
-(void)paste:(id)sender { if(self.pasteFiles)self.pasteFiles(); }
-(void)cut:(id)sender { if(self.cutFiles)self.cutFiles(); }
-(void)keyDown:(NSEvent *)e {
    if(self.configuredKey && self.configuredKey(e))return;
    if(self.findKey && self.findKey(e))return;
    NSEventModifierFlags deleteMods=e.modifierFlags &
        (NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption|NSEventModifierFlagShift);
    NSString *unmodified=e.charactersIgnoringModifiers;
    BOOL isForwardDelete=e.keyCode==117 || (unmodified.length==1 && [unmodified characterAtIndex:0]==NSDeleteFunctionKey);
    BOOL isTrash=(isForwardDelete && deleteMods==0) ||
                 (e.keyCode==51 && deleteMods==NSEventModifierFlagCommand);
    if(isTrash && self.trashKey && self.trashKey(e.isARepeat))return;
    if(e.keyCode==49 && !(e.modifierFlags & (NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption|NSEventModifierFlagShift))){
        [self togglePreview:nil]; return;
    }
    if (!self.configuredKey && (e.keyCode==36 || e.keyCode==76) && self.activate &&
         !(e.modifierFlags & (NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption))) {
        self.activate(); return;
    }
    [super keyDown:e];
}
-(void)togglePreview:(id)sender {
    if(currentWBPreview.isVisible){[currentWBPreview close];currentWBPreview=nil;return;}
    NSArray<NSURL *> *files=self.previewFiles?self.previewFiles():@[];
    if(!files.count){NSBeep();return;}
    NSRect screen=(self.window.screen ?: NSScreen.mainScreen).visibleFrame;
    NSRect bounds=previewRect(screen,NSUserDefaults.standardUserDefaults);
    WBPreviewWindow *panel=[[WBPreviewWindow alloc] initWithContentRect:bounds
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    panel.delegate=panel; panel.releasedWhenClosed=NO; panel.hidesOnDeactivate=YES; panel.level=NSFloatingWindowLevel;
    panel.animationBehavior=NSWindowAnimationBehaviorNone;
    panel.collectionBehavior=NSWindowCollectionBehaviorFullScreenAuxiliary;
    QLPreviewView *view=[[QLPreviewView alloc] initWithFrame:panel.contentView.bounds style:QLPreviewViewStyleNormal];
    view.autostarts=NO; view.shouldCloseWithWindow=YES;
    [panel configurePreview:view]; panel.files=files;
    panel.stepFile=self.stepPreview; panel.originTable=self;
    currentWBPreview=panel;
    [panel showFileAt:0];
    [panel makeKeyAndOrderFront:nil];
}
@end


static const CGFloat dockTop=9, dockRailWidth=158, dockReserve=174;
// Leave a narrow gutter for the existing right-edge hover target. Neither
// hover nor floating/embedded mode changes any listers' available space.
static const CGFloat wbProgramRevealWidth=13, wbProgramOverlayGutter=14;
static CGFloat wbListerRightReserve(NSView *desktop) {
    return [desktop isKindOfClass:DesktopSurface.class] && ((DesktopSurface *)desktop).programsOverlay
        ?wbProgramOverlayGutter:dockReserve;
}
static const CGFloat dockRowHeight=42*1.1+3, dockIconSize=32*1.1, dockLabelSize=11*1.1;
#import "ListerToolbar.inc"
#import "ListerShortcutCore.inc"
#import "IconLister.inc"
#import "ListerTextStyle.inc"

@interface WBInlineFolderEditor : NSView
@property NSURL *parentURL;
@property NSUInteger pathRevision;
@property int directoryFD;
@property BOOL finishedOpening,writing;
@property(copy) NSString *pendingEntry;
@property NSTextField *caption,*name,*status;
@property NSButton *cancelButton,*confirmButton;
@end
@implementation WBInlineFolderEditor
-(instancetype)initWithFrame:(NSRect)f {
    if((self=[super initWithFrame:f]))_directoryFD=-1;
    return self;
}
-(void)dealloc { if(_directoryFD>=0)close(_directoryFD); }
@end

static NSString *wbInlineNewFolderError(NSError *error) {
    switch(error.code){
        case EEXIST:case EINVAL:case ENAMETOOLONG:case EACCES:case EPERM:case EROFS:case ESTALE:
            return wbNewFolderErrorDetail(error);
        case ENOENT:case ENOTDIR:
            return DL(@"ui.new_folder_context_changed");
        default:
            return [NSString stringWithFormat:DL(@"ui.new_folder_inline_system_error"),(long)error.code];
    }
}


@interface CloseGadget : WBToolbarHoverButton
@end
@implementation CloseGadget
-(void)resetCursorRects { [super resetCursorRects]; [self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor]; }
@end
typedef NS_OPTIONS(NSUInteger, DrawerEdge) { EdgeLeft=1, EdgeRight=2, EdgeBottom=4, EdgeTop=8 };
@interface DrawerPane : NSView
@property NSHashTable<DrawerPane *> *groupLinks;
// Separate from magnetic links: only a fresh menu pair shares an X.
@property(weak) DrawerPane *sharedClosePartner;
-(void)invalidateSharedClose;
@property BOOL zoomed;
@property CGFloat safeBottom;
@property CGFloat compactMinimum;
@property NSRect savedFrame;
-(void)constrain;
-(void)toggleZoom;
@end
@implementation DrawerPane
-(void)invalidateSharedClose {
    DrawerPane *partner=self.sharedClosePartner;
    self.sharedClosePartner=nil;
    if(partner.sharedClosePartner==self)partner.sharedClosePartner=nil;
}
-(void)setFrame:(NSRect)frame {
    NSSize before=self.frame.size;
    [super setFrame:frame];
    // The group layout solver permits up to .01 pt at its clamp.
    NSSize actual=self.frame.size;
    if(self.sharedClosePartner && (fabs(before.width-actual.width)>.02 || fabs(before.height-actual.height)>.02))
        [self invalidateSharedClose];
}
-(void)setFrameSize:(NSSize)size {
    NSSize before=self.frame.size;
    [super setFrameSize:size];
    // The group layout solver permits up to .01 pt at its clamp.
    NSSize actual=self.frame.size;
    if(self.sharedClosePartner && (fabs(before.width-actual.width)>.02 || fabs(before.height-actual.height)>.02))
        [self invalidateSharedClose];
}
-(void)constrain {
    if (!self.superview) return;
    NSRect b=self.superview.bounds, f=self.frame;
    CGFloat floorY=MAX(dockTop,self.safeBottom);
    if(self.zoomed){ self.frame=NSMakeRect(184,floorY,NSWidth(b)-184-wbListerRightReserve(self.superview),NSHeight(b)-52-floorY); return; }
    CGFloat right=NSWidth(b)-wbListerRightReserve(self.superview),top=MAX(320,NSHeight(b)-52);
    f.size.width=MAX(self.compactMinimum?:520,MIN(f.size.width,right-184));
    f.size.height=MAX(260,MIN(f.size.height,top-floorY));
    f.origin.x=MAX(184,MIN(f.origin.x,right-f.size.width));
    f.origin.y=MAX(floorY,MIN(f.origin.y,top-f.size.height));
    self.frame=f;
}
-(void)toggleZoom {
    if(self.zoomed){ self.zoomed=NO; self.frame=self.savedFrame; }
    else { self.savedFrame=self.frame; self.zoomed=YES; }
    [self constrain];
}
@end

#import "ListerGroups.inc"

typedef NS_ENUM(NSInteger, WBMagneticYEdge) {
    WBMagneticYNone, WBMagneticYBottom, WBMagneticYTop
};
@interface WBMagneticDrag : NSObject
@property(weak) DrawerPane *sidePane;
@property BOOL movingPaneIsLeft;
@property WBMagneticYEdge yEdge;
@property CGFloat previousRawY,previousRawX;
@property BOOL hasPreviousX;
@property(weak) DrawerPane *stackPane;
@property BOOL aboveStack;
@property WBMagneticYEdge xEdge; // Minimum or maximum edge on X.
@property(weak) DrawerPane *xAlignPane,*yAlignPane;
@property BOOL contactConfirmed,contactConfirmedLast;
@end
@implementation WBMagneticDrag
@end

@interface WBMagneticResize : NSObject
@property(weak) DrawerPane *neighbor;
@property CGFloat previous;
@property BOOL hasPrevious;
@end
@implementation WBMagneticResize
@end

@interface DrawerGrip : NSView
@property(weak) DrawerPane *pane;
@property NSPoint start;
@property NSRect original;
@property BOOL resizing;
@property(strong) WBMagneticDrag *magneticDrag;
@property(strong) WBMagneticResize *resizeMagnet,*resizeWidthMagnet;
@property(copy) WBGroupResize groupResize;
@end
static NSRect wbMagneticFrame(NSRect f,NSView *pane) {
    CGFloat closestX=9,closestY=9,dx=0,dy=0;
    for(NSView *view in pane.superview.subviews){
        if(view==pane || view.hidden || ![view isKindOfClass:DrawerPane.class] || ((DrawerPane *)view).zoomed)continue;
        NSRect other=view.frame;
        CGFloat overlapY=MIN(NSMaxY(f),NSMaxY(other))-MAX(NSMinY(f),NSMinY(other));
        CGFloat overlapX=MIN(NSMaxX(f),NSMaxX(other))-MAX(NSMinX(f),NSMinX(other));
        if(overlapY>=20) {
            for(NSUInteger i=0;i<2;i++){
                CGFloat delta=i?NSMinX(other)-NSMaxX(f):NSMaxX(other)-NSMinX(f);
                if(fabs(delta)<closestX){closestX=fabs(delta);dx=delta;}
            }
        }
        if(overlapX>=20) {
            for(NSUInteger i=0;i<2;i++){
                CGFloat delta=i?NSMinY(other)-NSMaxY(f):NSMaxY(other)-NSMinY(f);
                if(fabs(delta)<closestY){closestY=fabs(delta);dy=delta;}
            }
        }
    }
    return NSOffsetRect(f,dx,dy);
}

// Work from unsnapped pointer coordinates. Once engaged, larger release
// bands keep the side and alignment from flickering during a slow drag.
static CGFloat wbVerticalOverlap(NSRect a,NSRect b) {
    return MIN(NSMaxY(a),NSMaxY(b))-MAX(NSMinY(a),NSMinY(b));
}
static CGFloat wbAlignedY(WBMagneticYEdge edge,NSRect moving,NSRect other) {
    return edge==WBMagneticYTop?NSMaxY(other)-NSHeight(moving):NSMinY(other);
}
static CGFloat wbSideX(BOOL movingIsLeft,NSRect moving,NSRect other) {
    return movingIsLeft?NSMinX(other)-NSWidth(moving):NSMaxX(other);
}
static BOOL wbCanSnapToPane(DrawerPane *pane,NSView *other) {
    return other!=pane && [other isKindOfClass:DrawerPane.class] && other.superview==pane.superview &&
        !other.hidden && !((DrawerPane *)other).zoomed;
}
// Return the fraction of this pointer step at which the edge's attraction
// band was first entered, rather than choosing whichever edge is closest at
// the end of the step (both may be close for similarly sized listers).
static CGFloat wbAlignmentEntry(CGFloat from,CGFloat to,CGFloat edge,CGFloat engage) {
    if(fabs(from-edge)<engage)return 0;
    if(to>from && from<=edge-engage && to>edge-engage)return (edge-engage-from)/(to-from);
    if(to<from && from>=edge+engage && to<edge+engage)return (edge+engage-from)/(to-from);
    return CGFLOAT_MAX;
}
static CGFloat wbHorizontalOverlap(NSRect a,NSRect b) {
    return MIN(NSMaxX(a),NSMaxX(b))-MAX(NSMinX(a),NSMinX(b));
}
static BOOL wbNearAdjacent(CGFloat previous,CGFloat current,CGFloat edge,CGFloat engage,CGFloat release) {
    CGFloat distance=fabs(current-edge);
    return distance<=engage || (distance<=release &&
        ((previous<edge && current>=edge) || (previous>edge && current<=edge)));
}
static const CGFloat wbAlignmentGap=64;
static CGFloat wbAxisMin(NSRect f,BOOL vertical){ return vertical?NSMinY(f):NSMinX(f); }
static CGFloat wbAxisMax(NSRect f,BOOL vertical){ return vertical?NSMaxY(f):NSMaxX(f); }
static CGFloat wbAxisSize(NSRect f,BOOL vertical){ return wbAxisMax(f,vertical)-wbAxisMin(f,vertical); }
static void wbSetAxisMin(NSRect *r,BOOL vertical,CGFloat value){ if(vertical)r->origin.y=value;else r->origin.x=value; }
static void wbSetAxisSize(NSRect *r,BOOL vertical,CGFloat value){ if(vertical)r->size.height=value;else r->size.width=value; }

// Matching edges can attract without closing the perpendicular gap.
static BOOL wbGappedNeighbors(NSRect f,NSRect other,BOOL matchY) {
    CGFloat gap=MAX(wbAxisMin(f,!matchY)-wbAxisMax(other,!matchY),wbAxisMin(other,!matchY)-wbAxisMax(f,!matchY));
    CGFloat overlap=MIN(wbAxisMax(f,matchY),wbAxisMax(other,matchY))-MAX(wbAxisMin(f,matchY),wbAxisMin(other,matchY));
    return gap>=-.75 && gap<=wbAlignmentGap && overlap>=20;
}
static BOOL wbApproachesSeam(CGFloat previous,CGFloat current,CGFloat edge,CGFloat tangent) {
    CGFloat normal=fabs(current-previous);
    if(normal<=.1)return NO;
    if((previous<edge && current>=edge) || (previous>edge && current<=edge))return YES;
    return normal>=.45*fabs(tangent) && fabs(current-edge)<fabs(previous-edge);
}
static DrawerPane *wbMagneticSeam(DrawerPane *pane,NSRect raw,NSRect visible,BOOL vertical,
    CGFloat previous,CGFloat tangent,CGFloat minimum,CGFloat maximum,DrawerPane *held,BOOL *after,
    BOOL directProbe,CGFloat *offset,BOOL *newContact) {
    const CGFloat engage=vertical?9:12,release=15;
    CGFloat current=wbAxisMin(raw,vertical),candidate=0,closest=CGFLOAT_MAX;
    DrawerPane *active=held; BOOL activeAfter=*after;
    for(NSView *view in pane.superview.subviews) {
        if(!wbCanSnapToPane(pane,view))continue;
        NSRect neighbor=view.frame;
        CGFloat overlap=vertical?wbHorizontalOverlap(visible,neighbor):wbVerticalOverlap(visible,neighbor);
        for(NSUInteger i=0;i<2;i++){
            CGFloat seam=i?wbAxisMax(neighbor,vertical):wbAxisMin(neighbor,vertical)-wbAxisSize(raw,vertical);
            if(seam<minimum || seam>maximum)continue;
            CGFloat distance=fabs(current-seam);
            BOOL keep=view==active && activeAfter==(i!=0) && overlap>=16 && distance<=release;
            BOOL alreadyTouching=fabs(previous-seam)<.75 && distance<=release;
            BOOL intentional=wbApproachesSeam(previous,current,seam,tangent);
            if(keep || (overlap>=20 && distance<closest &&
                (alreadyTouching || ((intentional || directProbe) && wbNearAdjacent(previous,current,seam,engage,release))))) {
                held=(DrawerPane *)view; *after=i!=0; candidate=seam; closest=distance;
                *newContact=intentional;
                if(keep){*offset=candidate;return held;}
            }
        }
    }
    if(closest==CGFLOAT_MAX)return nil;
    *offset=candidate;
    return held;
}
static CGFloat wbMagneticAlignment(DrawerPane *pane,NSRect frame,NSRect observed,BOOL vertical,
    CGFloat previous,CGFloat minimum,CGFloat maximum,DrawerPane *seamPeer,DrawerPane **held,WBMagneticYEdge *edge) {
    const CGFloat engage=9,release=15;
    CGFloat current=wbAxisMin(frame,vertical),result=current;
    CGFloat first=CGFLOAT_MAX,nearest=CGFLOAT_MAX;
    DrawerPane *next=nil; WBMagneticYEdge nextEdge=WBMagneticYNone;
    for(NSView *view in pane.superview.subviews) {
        if(!wbCanSnapToPane(pane,view) || (seamPeer && view!=seamPeer) ||
            !wbGappedNeighbors(observed,view.frame,vertical))continue;
        CGFloat anchors[]={wbAxisMin(view.frame,vertical),wbAxisMax(view.frame,vertical)-wbAxisSize(frame,vertical)};
        for(NSUInteger i=0;i<2;i++){
            CGFloat anchor=anchors[i],distance=fabs(current-anchor);
            if(anchor<minimum || anchor>maximum || distance>release)continue;
            if(view==*held && (NSUInteger)*edge==i+1)return anchor;
            CGFloat entry=wbAlignmentEntry(previous,current,anchor,engage);
            if(entry==CGFLOAT_MAX)continue;
            if(entry<first || (entry==first && distance<nearest)) {
                result=anchor; first=entry; nearest=distance; next=(DrawerPane *)view; nextEdge=(WBMagneticYEdge)(i+1);
            }
        }
    }
    *held=next; *edge=nextEdge;
    return result;
}
static NSRect wbDragMagneticFrame(NSRect raw,DrawerPane *pane,WBMagneticDrag *drag) {
    BOOL directProbe=!drag.hasPreviousX;
    CGFloat previousX=directProbe?NSMinX(raw):drag.previousRawX,previousY=drag.previousRawY;
    drag.previousRawX=NSMinX(raw); drag.hasPreviousX=YES; drag.previousRawY=NSMinY(raw);
    drag.contactConfirmed=NO;
    if(!pane.superview)return raw;
    NSRect available=pane.superview.bounds,visible=raw,result=raw;
    CGFloat maxX=NSWidth(available)-wbListerRightReserve(pane.superview)-NSWidth(raw);
    CGFloat minY=MAX(dockTop,pane.safeBottom),maxY=MAX(320,NSHeight(available)-52)-NSHeight(raw);
    visible.origin.x=MAX(184,MIN(NSMinX(raw),maxX));
    visible.origin.y=MAX(minY,MIN(NSMinY(raw),maxY));
    BOOL afterX=!drag.movingPaneIsLeft,afterY=drag.aboveStack,xContact=NO,yContact=NO;
    CGFloat x=NSMinX(raw),y=NSMinY(raw);
    CGFloat dx=NSMinX(visible)-MAX(184,MIN(previousX,maxX)),dy=NSMinY(visible)-MAX(minY,MIN(previousY,maxY));
    DrawerPane *side=wbMagneticSeam(pane,raw,visible,NO,previousX,dy,184,maxX,drag.sidePane,&afterX,directProbe,&x,&xContact);
    DrawerPane *stack=wbMagneticSeam(pane,raw,visible,YES,previousY,dx,minY,maxY,drag.stackPane,&afterY,directProbe,&y,&yContact);
    // Keep an existing hold first, otherwise use the closer of two perpendicular seams.
    if(side && stack) {
        if(drag.sidePane==side || (drag.stackPane!=stack && fabs(x-NSMinX(raw))<=fabs(y-NSMinY(raw))))stack=nil;
        else side=nil;
    }
    if(side)result.origin.x=x;
    if(stack)result.origin.y=y;
    BOOL continued=(side && drag.sidePane==side && drag.contactConfirmedLast) ||
       (stack && drag.stackPane==stack && drag.contactConfirmedLast);
    drag.contactConfirmed=(side && xContact) || (stack && yContact) || continued;
    drag.contactConfirmedLast=drag.contactConfirmed;
    drag.sidePane=side; drag.movingPaneIsLeft=!afterX;
    drag.stackPane=stack; drag.aboveStack=afterY;
    if(!side) {
        DrawerPane *held=drag.xAlignPane; WBMagneticYEdge edge=drag.xEdge;
        NSRect observed=visible;if(stack)observed.origin.y=y;
        result.origin.x=wbMagneticAlignment(pane,raw,observed,NO,previousX,184,maxX,stack,&held,&edge);
        drag.xAlignPane=held; drag.xEdge=edge;
    } else {drag.xAlignPane=nil; drag.xEdge=WBMagneticYNone;}
    if(!stack) {
        DrawerPane *held=drag.yAlignPane; WBMagneticYEdge edge=drag.yEdge;
        NSRect observed=visible;if(side)observed.origin.x=x;
        result.origin.y=wbMagneticAlignment(pane,raw,observed,YES,previousY,minY,maxY,side,&held,&edge);
        drag.yAlignPane=held; drag.yEdge=edge;
    } else {drag.yAlignPane=nil; drag.yEdge=WBMagneticYNone;}
    return result;
}
static void wbFinishMagneticMove(DrawerPane *pane,WBMagneticDrag *drag) {
    if(pane.sharedClosePartner && !wbGroupTouching(pane,pane.sharedClosePartner))[pane invalidateSharedClose];
    if(drag.contactConfirmed){ wbGroupFinishMove(pane); return; }
    // A tangent drag may preserve existing contacts, but must not join an
    // independent window solely because its frame already touches.
    for(DrawerPane *peer in pane.groupLinks.allObjects)
        if(!wbGroupTouching(pane,peer)){
            [pane.groupLinks removeObject:peer];
            [peer.groupLinks removeObject:pane];
        }
}
static NSRect wbOrdinaryMagneticResize(NSRect raw,NSRect original,DrawerPane *pane,BOOL vertical,BOOL upper,WBMagneticResize *drag) {
    if(!pane.superview)return raw;
    const CGFloat engage=9,release=15;
    CGFloat edge=upper?wbAxisMax(raw,vertical):wbAxisMin(raw,vertical);
    CGFloat fixed=upper?wbAxisMin(original,vertical):wbAxisMax(original,vertical);
    CGFloat minimumSize=vertical?260:(pane.compactMinimum?:520);
    CGFloat floor=vertical?MAX(dockTop,pane.safeBottom):184;
    CGFloat ceiling=vertical?NSHeight(pane.superview.bounds)-52:NSWidth(pane.superview.bounds)-wbListerRightReserve(pane.superview);
    CGFloat min=upper?fixed+minimumSize:floor,max=upper?ceiling:fixed-minimumSize;
    CGFloat previous=drag.hasPrevious?drag.previous:(upper?wbAxisMax(original,vertical):wbAxisMin(original,vertical));
    drag.previous=edge; drag.hasPrevious=YES;
    DrawerPane *target=nil;
    CGFloat matched=edge,closest=CGFLOAT_MAX;
    // A handle at a corner may move on one axis only. Do not silently resize the other.
    if(!drag.neighbor && fabs(previous-edge)<.1)return raw;
    for(NSView *view in pane.superview.subviews) {
        if(!wbCanSnapToPane(pane,view) ||
           !(wbGappedNeighbors(raw,view.frame,vertical) || wbGappedNeighbors(original,view.frame,vertical)))continue;
        CGFloat candidate=upper?wbAxisMax(view.frame,vertical):wbAxisMin(view.frame,vertical);
        if(candidate<min || candidate>max)continue;
        CGFloat distance=fabs(candidate-edge);
        BOOL keep=view==drag.neighbor && distance<=release;
        if(keep || (distance<closest && wbNearAdjacent(previous,edge,candidate,engage,release))){
            target=(DrawerPane *)view; closest=distance; matched=candidate;
            if(keep)break;
        }
    }
    drag.neighbor=target;
    if(upper)wbSetAxisSize(&raw,vertical,matched-fixed);
    else {wbSetAxisMin(&raw,vertical,matched);wbSetAxisSize(&raw,vertical,fixed-matched);}
    return raw;
}

@implementation DrawerGrip
-(NSView *)hitTest:(NSPoint)p {
    NSView *hit=[super hitTest:p]; return [hit isKindOfClass:NSButton.class]?hit:(hit?self:nil);
}
-(void)resetCursorRects {
    if(self.resizing) { [self addCursorRect:self.bounds cursor:NSCursor.crosshairCursor]; return; }
    NSArray<NSView *> *controls=[self.subviews sortedArrayUsingComparator:^NSComparisonResult(NSView *a,NSView *b){
        CGFloat ax=NSMinX(a.frame),bx=NSMinX(b.frame);
        return ax<bx?NSOrderedAscending:ax>bx?NSOrderedDescending:NSOrderedSame;
    }];
    CGFloat x=NSMinX(self.bounds);
    for(NSView *v in controls){
        if(![v isKindOfClass:NSButton.class] || v.hidden)continue;
        CGFloat start=MAX(x,NSMinX(v.frame)), end=MAX(start,NSMaxX(v.frame));
        if(start>x)[self addCursorRect:NSMakeRect(x,0,start-x,NSHeight(self.bounds)) cursor:NSCursor.openHandCursor];
        x=end;
    }
    if(x<NSMaxX(self.bounds))[self addCursorRect:NSMakeRect(x,0,NSMaxX(self.bounds)-x,NSHeight(self.bounds)) cursor:NSCursor.openHandCursor];
}
-(BOOL)mouseDownCanMoveWindow { return NO; }
-(void)mouseDown:(NSEvent *)e {
    self.magneticDrag=nil; self.groupResize=nil; self.resizeMagnet=nil; self.resizeWidthMagnet=nil;
    if(!self.resizing && e.clickCount==2){ [self.pane toggleZoom]; return; }
    self.start=e.locationInWindow; self.original=self.pane.frame;
    if(self.resizing)self.groupResize=wbGroupStartResize(self.pane);
}
-(void)mouseUp:(NSEvent *)e {
    if(!self.resizing && self.magneticDrag)wbFinishMagneticMove(self.pane,self.magneticDrag);
    self.magneticDrag=nil;self.groupResize=nil;
}
-(void)mouseDragged:(NSEvent *)e {
    if(self.pane.zoomed)return;
    NSPoint p=e.locationInWindow; NSRect f=self.original;
    CGFloat dx=p.x-self.start.x,dy=p.y-self.start.y;
    if(self.groupResize){self.groupResize(EdgeRight|EdgeBottom,dx,dy);return;}
    if(self.resizing) {
        if(!self.pane.superview)return;
        CGFloat minW=self.pane.compactMinimum?:520;
        CGFloat maxW=NSWidth(self.pane.superview.bounds)-wbListerRightReserve(self.pane.superview)-NSMinX(f);
        f.size.width=MAX(minW,MIN(f.size.width+dx,maxW));
        CGFloat bottom=MAX(MAX(dockTop,self.pane.safeBottom),MIN(NSMaxY(f)-260,NSMinY(f)+dy));
        f.size.height=NSMaxY(f)-bottom; f.origin.y=bottom;
        if(!self.resizeMagnet)self.resizeMagnet=[WBMagneticResize new];
        if(!self.resizeWidthMagnet)self.resizeWidthMagnet=[WBMagneticResize new];
        f=wbOrdinaryMagneticResize(f,self.original,self.pane,NO,YES,self.resizeWidthMagnet);
        f=wbOrdinaryMagneticResize(f,self.original,self.pane,YES,NO,self.resizeMagnet);
    }
    else {
        if(!self.magneticDrag) {
            self.magneticDrag=[WBMagneticDrag new];
            self.magneticDrag.previousRawY=NSMinY(self.original);
            self.magneticDrag.previousRawX=NSMinX(self.original); self.magneticDrag.hasPreviousX=YES;
        }
        f.origin.x+=dx; f.origin.y+=dy;
        f=wbDragMagneticFrame(f,self.pane,self.magneticDrag);
    }
    self.pane.frame=f; [self.pane constrain];
}
@end

@interface EdgeGrip : NSView
@property(weak) DrawerPane *pane;
@property DrawerEdge edges;
@property NSPoint start;
@property NSRect original;
@property(strong) WBMagneticResize *resizeMagnet,*resizeWidthMagnet;
@property(copy) WBGroupResize groupResize;
@end
@implementation EdgeGrip
-(void)resetCursorRects {
    BOOL horizontal=(self.edges&(EdgeLeft|EdgeRight))!=0, vertical=(self.edges&(EdgeTop|EdgeBottom))!=0;
    [self addCursorRect:self.bounds cursor:horizontal && vertical?NSCursor.crosshairCursor:
        (horizontal?NSCursor.resizeLeftRightCursor:NSCursor.resizeUpDownCursor)];
}
-(BOOL)mouseDownCanMoveWindow { return NO; }
-(void)mouseDown:(NSEvent *)e {
    self.resizeMagnet=nil; self.resizeWidthMagnet=nil;
    self.groupResize=nil;
    if(e.clickCount==2 && (self.edges&EdgeTop)){[self.pane toggleZoom];return;}
    self.start=e.locationInWindow; self.original=self.pane.frame;
    self.groupResize=wbGroupStartResize(self.pane);
}
-(void)mouseDragged:(NSEvent *)e {
    DrawerPane *pane=self.pane; if(!pane || pane.zoomed || !pane.superview)return;
    NSRect old=self.original, available=pane.superview.bounds;
    CGFloat lx=NSMinX(old),rx=NSMaxX(old),by=NSMinY(old),ty=NSMaxY(old);
    CGFloat dx=e.locationInWindow.x-self.start.x,dy=e.locationInWindow.y-self.start.y;
    if(self.groupResize){self.groupResize(self.edges,dx,dy);return;}
    CGFloat minW=pane.compactMinimum?:520;
    if(self.edges&EdgeLeft) lx=MAX(184,MIN(rx-minW,lx+dx));
    if(self.edges&EdgeRight) rx=MIN(NSWidth(available)-wbListerRightReserve(pane.superview),MAX(lx+minW,rx+dx));
    if(self.edges&EdgeBottom) by=MAX(MAX(dockTop,pane.safeBottom),MIN(ty-260,by+dy));
    if(self.edges&EdgeTop) ty=MIN(NSHeight(available)-52,MAX(by+260,ty+dy));
    NSRect frame=NSMakeRect(lx,by,rx-lx,ty-by);
    if(self.edges&(EdgeLeft|EdgeRight)) {
        if(!self.resizeWidthMagnet)self.resizeWidthMagnet=[WBMagneticResize new];
        frame=wbOrdinaryMagneticResize(frame,old,pane,NO,(self.edges&EdgeRight)!=0,self.resizeWidthMagnet);
    }
    if(self.edges&(EdgeBottom|EdgeTop)) {
        if(!self.resizeMagnet)self.resizeMagnet=[WBMagneticResize new];
        frame=wbOrdinaryMagneticResize(frame,old,pane,YES,(self.edges&EdgeTop)!=0,self.resizeMagnet);
    }
    pane.frame=frame;
}
-(void)mouseUp:(NSEvent *)e { self.resizeMagnet=nil;self.resizeWidthMagnet=nil;self.groupResize=nil; }
@end

@interface WBWindow : NSWindow
@property BOOL underDock;
@property(copy) BOOL (^configuredShortcut)(NSEvent *);
@property(weak) WBPathField *pathFieldForCopy;
@property(copy) void (^clickedPane)(DrawerPane *);
@property(copy) BOOL (^mouseNavigate)(DrawerPane *pane,BOOL forward);
@end
@implementation WBWindow
-(BOOL)makeFirstResponder:(NSResponder *)responder {
    if([responder isKindOfClass:WorkTable.class]){
        NSView *alternate=((WorkTable *)responder).alternateEventsView;
        if(alternate.window==self && !alternate.isHiddenOrHasHiddenAncestor)responder=alternate;
    }
    return [super makeFirstResponder:responder];
}
-(BOOL)canBecomeKeyWindow { return YES; }
-(BOOL)canBecomeMainWindow { return YES; }
-(NSRect)constrainFrameRect:(NSRect)frame toScreen:(NSScreen *)screen {
    if(self.underDock && screen && !(self.styleMask & NSWindowStyleMaskFullScreen))return frame;
    return [super constrainFrameRect:frame toScreen:screen];
}
-(NSPasteboard *)pathTextClipboard { return NSPasteboard.generalPasteboard; }
-(BOOL)copyActivePathTextForEvent:(NSEvent *)event {
    if(event.type!=NSEventTypeKeyDown)return NO;
    NSEventModifierFlags mods=event.modifierFlags &
        (NSEventModifierFlagCommand|NSEventModifierFlagOption|NSEventModifierFlagControl|NSEventModifierFlagShift);
    if(mods!=NSEventModifierFlagCommand ||
       ![event.charactersIgnoringModifiers.lowercaseString isEqualToString:@"c"])return NO;
    NSTextView *editor=(NSTextView *)self.pathFieldForCopy.currentEditor;
    if(!editor || editor!=self.firstResponder || ![editor isKindOfClass:NSTextView.class])return NO;
    NSString *text=editor.string; NSRange selection=editor.selectedRange;
    if(selection.length && selection.location<=text.length && selection.length<=text.length-selection.location){
        NSPasteboard *clipboard=[self pathTextClipboard];
        [clipboard clearContents];
        [clipboard setString:[text substringWithRange:selection] forType:NSPasteboardTypeString];
    }
    return YES;  // A focused path editor never falls through to file copy.
}
-(BOOL)performKeyEquivalent:(NSEvent *)event {
    return [self copyActivePathTextForEvent:event] || (self.configuredShortcut && self.configuredShortcut(event)) || [super performKeyEquivalent:event];
}
-(void)sendEvent:(NSEvent *)e {
    if([self copyActivePathTextForEvent:e] || (e.type==NSEventTypeKeyDown && self.configuredShortcut && self.configuredShortcut(e)))return;
    BOOL historyMouse=e.type==NSEventTypeOtherMouseDown && (e.buttonNumber==3 || e.buttonNumber==4);
    if(historyMouse || e.type==NSEventTypeLeftMouseDown || e.type==NSEventTypeRightMouseDown) {
        NSView *hit=[self.contentView hitTest:[self.contentView convertPoint:e.locationInWindow fromView:nil]];
        DrawerPane *pane=nil; WBPathField *path=nil;
        for(NSView *v=hit;v;v=v.superview){
            if([v isKindOfClass:WBPathField.class])path=(WBPathField *)v;
            if([v isKindOfClass:DrawerPane.class]){pane=(DrawerPane *)v;break;}
        }
        if(historyMouse && self.mouseNavigate && self.mouseNavigate(pane,e.buttonNumber==4))return;
        if(!historyMouse && pane && self.clickedPane)self.clickedPane(pane);
        // Promotion can change the view hierarchy before AppKit redispatches.
        // Use the originally hit path field, but don't intercept an existing field editor.
        if(e.type==NSEventTypeLeftMouseDown){
            if(path.window==self && [path selectWholePathOnFirstClick:e]){
                self.pathFieldForCopy=path;
                return;
            }
        }
    }
    [super sendEvent:e];
}
@end
static NSCache<NSString *,NSArray<NSDictionary *> *> *folderCache;
static BOOL wbShowHiddenFiles; // Main-thread UI preference; canonical cache retains hidden entries.
static NSCache<NSString *,NSDictionary *> *sizeCache;
static NSOperationQueue *sizeQueue,*shareSizeQueue;
static NSString *const wbMixedSortKey=@"ListerFoldersMixed";
static dispatch_queue_t copyQueue;
static NSOperationQueue *wbListQueue;
static dispatch_queue_t wbShareQueue;
static NSString *wbShareInFlight;
static NSUInteger wbShareEpoch;
static NSDictionary<NSString *,NSData *> *wbMountedShares;
static NSMutableOrderedSet<NSString *> *wbRecentPaths;

static void wbInvalidateShareWork(NSString *path) {
    if([wbShareInFlight isEqualToString:path])++wbShareEpoch;
}
static void wbRememberPath(NSString *path) {
    [wbRecentPaths removeObject:path]; [wbRecentPaths insertObject:path atIndex:0];
    if(wbRecentPaths.count>40)[wbRecentPaths removeObjectAtIndex:wbRecentPaths.count-1];
}
static NSString *wbShareForPath(NSString *path, NSDictionary *mounts) {
    NSString *match=nil;
    for(NSString *root in mounts)
        if(([path isEqualToString:root] || [path hasPrefix:[root stringByAppendingString:@"/"]]) && root.length>match.length)match=root;
    return match;
}
static NSDictionary *wbNetworkMounts(void) {
    int count=getfsstat(NULL,0,MNT_NOWAIT);
    if(count<=0)return nil;
    size_t slots=(size_t)count+8;
    struct statfs *entries=calloc(slots,sizeof(*entries));
    if(!entries)return nil;
    int seen=getfsstat(entries,(int)(slots*sizeof(*entries)),MNT_NOWAIT);
    if(seen<0){free(entries);return nil;}
    NSMutableDictionary *out=[NSMutableDictionary dictionary];
    for(int i=0;i<seen && i<(int)slots;i++){
        struct statfs *e=&entries[i];
        if(e->f_flags&MNT_LOCAL)continue;
        NSString *path=[[NSFileManager defaultManager] stringWithFileSystemRepresentation:e->f_mntonname length:strlen(e->f_mntonname)];
        if(path.length>1){
            NSMutableData *identity=[NSMutableData dataWithBytes:&e->f_fsid length:sizeof(e->f_fsid)];
            [identity appendBytes:e->f_fstypename length:strnlen(e->f_fstypename,sizeof e->f_fstypename)];
            [identity appendBytes:e->f_mntfromname length:strnlen(e->f_mntfromname,sizeof e->f_mntfromname)];
            out[path]=identity;
        }
    }
    free(entries); return out;
}
static NSArray *wbNamesSorted(NSArray *rows) {
    return [rows sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b) {
        if((a[@"networkManual"]!=nil)!=(b[@"networkManual"]!=nil))return a[@"networkManual"]?NSOrderedAscending:NSOrderedDescending;
        BOOL fa=[a[@"folder"] boolValue],fb=[b[@"folder"] boolValue];
        return fa!=fb?(fa?NSOrderedAscending:NSOrderedDescending):
            [a[@"name"] localizedStandardCompare:b[@"name"]];
    }];
}
static void wbPreviewNames(NSURL *u, BOOL (^cancelled)(void), void (^publish)(NSArray *)) {
    DIR *handle=opendir(u.fileSystemRepresentation);
    if(!handle)return; // Authoritative scan will show the actual error.
    NSFileManager *fm=NSFileManager.defaultManager;
    NSSet *packages=[NSSet setWithArray:@[@"app",@"bundle",@"framework",@"plugin",@"pkg",@"rtfd",@"pages",@"numbers",@"key",@"xcodeproj",@"xcworkspace",@"photoslibrary"]];
    NSMutableArray *rows=[NSMutableArray array];
    NSUInteger sent=0;
    struct dirent *entry;
    while(rows.count<1024 && (entry=readdir(handle))){
        if(cancelled && cancelled())break;
        if(!strcmp(entry->d_name,".") || !strcmp(entry->d_name,".."))continue;
        NSString *name=[fm stringWithFileSystemRepresentation:entry->d_name length:entry->d_namlen];
        if(!name.length)continue;
        BOOL isDir=entry->d_type==DT_DIR;
        if(entry->d_type==DT_UNKNOWN){struct stat st;if(fstatat(dirfd(handle),entry->d_name,&st,AT_SYMLINK_NOFOLLOW)!=0)continue;isDir=S_ISDIR(st.st_mode);}
        BOOL package=isDir && [packages containsObject:name.pathExtension.lowercaseString];
        NSURL *child=[u URLByAppendingPathComponent:name isDirectory:isDir];
        NSMutableDictionary *row=[@{@"url":child,@"name":name,@"folder":@(isDir && !package)} mutableCopy];
        if(package)row[@"package"]=@YES;
        NSNumber *hidden=nil;
        if(entry->d_name[0]=='.' || ([child getResourceValue:&hidden forKey:NSURLIsHiddenKey error:nil] && hidden.boolValue))row[@"hidden"]=@YES;
        [rows addObject:row];
        if(rows.count==32 || rows.count==256 || rows.count==1024){publish(wbNamesSorted(rows)); sent=rows.count;}
    }
    closedir(handle);
    if(rows.count!=sent && !(cancelled && cancelled()))publish(wbNamesSorted(rows));
}
static NSArray *wbReadListing(NSURL *u, NSError **error, BOOL (^cancelled)(void), void (^preview)(NSArray *)) {
    if(preview)wbPreviewNames(u,cancelled,preview);
    if(cancelled && cancelled())return nil;
    NSArray *keys=@[NSURLIsDirectoryKey,NSURLIsPackageKey,NSURLContentModificationDateKey,NSURLFileSizeKey,NSURLIsHiddenKey];
    NSArray<NSURL *> *children=[NSFileManager.defaultManager contentsOfDirectoryAtURL:u
        includingPropertiesForKeys:keys options:0 error:error];
    if(!children)return nil;
    NSMutableArray *rows=[NSMutableArray arrayWithCapacity:children.count];
    for(NSURL *child in children){
        if(cancelled && cancelled())return nil;
        NSDictionary *r=[child resourceValuesForKeys:keys error:nil];
        BOOL isDir=[r[NSURLIsDirectoryKey] boolValue];
        NSNumber *size=r[NSURLFileSizeKey]; NSDate *date=r[NSURLContentModificationDateKey];
        if(!r[NSURLIsDirectoryKey] || (!isDir && !size)){
            struct stat st;
            if(lstat(child.fileSystemRepresentation,&st)==0){
                isDir=S_ISDIR(st.st_mode);
                if(!size)size=@(st.st_size);
                if(!date)date=[NSDate dateWithTimeIntervalSince1970:st.st_mtimespec.tv_sec+st.st_mtimespec.tv_nsec/1e9];
            }
        }
        BOOL package=isDir && ([r[NSURLIsPackageKey] boolValue] || [child.pathExtension.lowercaseString isEqualToString:@"app"]);
        NSMutableDictionary *row=[@{@"url":child,@"name":child.lastPathComponent,@"folder":@(isDir && !package)} mutableCopy];
        if(date)row[@"date"]=date;
        if(package)row[@"package"]=@YES;
        if([child.lastPathComponent hasPrefix:@"."] || [r[NSURLIsHiddenKey] boolValue])row[@"hidden"]=@YES;
        if(!isDir && size)row[@"size"]=size;
        [rows addObject:row];
    }
    return wbNamesSorted(rows);
}

#import "ListerCompare.inc"
static NSError *copyError(NSString *message) {
    return [NSError errorWithDomain:@"FileLister.Copy" code:1 userInfo:@{NSLocalizedDescriptionKey:message}];
}
static NSArray<NSURL *> *fileURLs(NSPasteboard *pb) {
    return [pb readObjectsForClasses:@[NSURL.class]
          options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}] ?: @[];
}
#import "BrowserImageDrop.inc"
#import "BrowserPageTypes.inc"


@interface WBHoverNavigationButton : WBToolbarHoverButton <NSDraggingDestination>
@property BOOL fileDragInside;
@property NSInteger fileDragSequence;
@end
@implementation WBHoverNavigationButton
-(NSDragOperation)draggingEntered:(id<NSDraggingInfo>)info {
    NSInteger sequence=info.draggingSequenceNumber;
    if(self.fileDragInside && self.fileDragSequence==sequence)return NSDragOperationNone;
    self.fileDragInside=YES; self.fileDragSequence=sequence;
    if(self.enabled && fileURLs(info.draggingPasteboard).count)
        [NSApp sendAction:self.action to:self.target from:self];
    // This is a navigation affordance, not a transfer target; the drag remains active.
    return NSDragOperationNone;
}
-(NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)info {return NSDragOperationNone;}
-(BOOL)wantsPeriodicDraggingUpdates {return NO;}
-(void)draggingExited:(id<NSDraggingInfo>)info {self.fileDragInside=NO;}
-(void)draggingEnded:(id<NSDraggingInfo>)info {self.fileDragInside=NO;}
-(BOOL)prepareForDragOperation:(id<NSDraggingInfo>)info {return NO;}
-(BOOL)performDragOperation:(id<NSDraggingInfo>)info {return NO;}
@end

@interface WBPassiveHint : NSTextField
@end
@implementation WBPassiveHint
-(NSView *)hitTest:(NSPoint)point {return nil;}
-(BOOL)acceptsFirstResponder {return NO;}
@end

@interface WBListerVisit : NSObject
@property NSURL *url,*anchor;
@property NSSet<NSString *> *selected;
@property NSInteger row;
@property CGFloat offset,y;
@end
@implementation WBListerVisit
@end

static NSString *wbVisitItemKey(NSURL *url) {
    return url.isFileURL?url.URLByStandardizingPath.path:url.absoluteString;
}

static NSInteger cutChange=-1;
static NSArray<NSURL *> *cutItems;
static NSUInteger activeFileJobs;
#import "TransferProgress.inc"
#import "TransferQueue.inc"

#import "SMBCopyWatch111.inc"
@class WBCopyRecovery;
@interface WBCopyJob : NSObject
@property NSCondition *gate;
@property WBTransferLane *transferLane;
@property(atomic) BOOL paused,cancelled;
@property(copy) void (^cloudWaiting)(BOOL);
@property WBSMBCopyWatch *smbWatch;
@property(atomic) BOOL smbShowingWait;
@property BOOL smbUncertainCancel; // worker owned
@property unsigned long long bytes;
@property unsigned long long lastCopied;
// Worker queue owns these counters; main gets a value snapshot in -report:.
@property WBTransferProgress transfer;
@property BOOL discardedStaging;
@property WBCopyRecovery *recovery;
@property BOOL recoveryPreserve;
@property NSUInteger completed;
@property NSUInteger total;
@property CFTimeInterval lastReport;
@property(copy) void (^progress)(WBTransferProgress);
@property(copy) void (^pausedAtBoundary)(void);
-(void)waitIfPaused;
-(void)startQueueTracking;
-(BOOL)isQueued;
-(void)setQueueRequested:(BOOL)queued;
-(void)waitForQueueBoundary;
-(void)waitForQueueDecision:(BOOL)waiting;
-(void)finishQueue;
-(BOOL)togglePause;
-(void)cancelJob;
-(void)report:(BOOL)force;
@end
@implementation WBCopyJob
-(instancetype)init { if((self=[super init])){_gate=[NSCondition new]; _transferLane=[WBTransferLane new];} return self; }
-(void)startQueueTracking { [self.transferLane start]; }
-(BOOL)isQueued { return self.transferLane.isQueued; }
-(void)setQueueRequested:(BOOL)queued {
    [self.transferLane setQueued:queued];
    if(queued){
        [self.gate lock]; self.paused=NO; [self.gate broadcast]; [self.gate unlock];
    }
}
-(void)waitForQueueBoundary {
    // A cooperative pause/queue wait is not a stalled network syscall.
    BOOL watching=self.smbWatch.active && self.isQueued;
    BOOL stalled=watching?[self.smbWatch finish]:NO;
    [self.transferLane checkpoint];
    if(watching && !self.cancelled){[self.smbWatch begin];self.smbWatch.sawStall=stalled;}
}
-(void)waitForQueueDecision:(BOOL)waiting { [self.transferLane waitForDecision:waiting]; }
-(void)finishQueue { [self.transferLane finish]; }
-(void)waitIfPaused {
    [self.gate lock];
    if(self.paused && self.pausedAtBoundary)dispatch_async(dispatch_get_main_queue(),^{ if(self.paused && self.pausedAtBoundary)self.pausedAtBoundary(); });
    BOOL watching=self.smbWatch.active && self.paused;
    BOOL stalled=watching?[self.smbWatch finish]:NO;
    while(self.paused && !self.cancelled)[self.gate wait];
    if(watching && !self.cancelled){[self.smbWatch begin];self.smbWatch.sawStall=stalled;}
    [self.gate unlock];
}
-(BOOL)togglePause {
    [self.gate lock]; self.paused=!self.paused; BOOL paused=self.paused;
    if(!paused)[self.gate broadcast]; [self.gate unlock]; return paused;
}
-(void)cancelJob {
    [self.gate lock]; self.cancelled=YES; self.paused=NO; [self.gate broadcast]; [self.gate unlock];
    [self.transferLane cancel];
}
-(void)report:(BOOL)force {
    CFTimeInterval now=CACurrentMediaTime();
    if(!self.progress || (!force && now-self.lastReport<.1))return;
    self.lastReport=now;
    WBTransferProgress snapshot=self.transfer;
    snapshot.done=self.completed; snapshot.total=self.total; snapshot.written=self.bytes;
    dispatch_async(dispatch_get_main_queue(),^{ if(self.progress)self.progress(snapshot); });
}
@end

static WBTransferSize wbTransferEntrySize(NSURL *url, BOOL *isDirectory) {
    struct stat st;
    if(lstat(url.fileSystemRepresentation,&st))return (WBTransferSize){0,0,NO};
    BOOL folder=S_ISDIR(st.st_mode);
    if(isDirectory)*isDirectory=folder;
    if(folder)return (WBTransferSize){0,0,YES};
    if(S_ISLNK(st.st_mode))return (WBTransferSize){0,1,YES}; // copy the link, never its target
    if(!S_ISREG(st.st_mode) || st.st_size<0)return (WBTransferSize){0,0,NO};
    if([url.lastPathComponent hasPrefix:@"."] && [url.pathExtension isEqualToString:@"icloud"]) {
        // Old-style iCloud placeholder. No content reads or download triggers to count it.
        return (WBTransferSize){0,1,NO};
    }
    return (WBTransferSize){(unsigned long long)st.st_size,1,YES};
}

static WBTransferSize wbTransferMeasure(NSURL *url,WBCopyJob *job) {
    BOOL dir=NO;
    WBTransferSize result=wbTransferEntrySize(url,&dir);
    if(!dir || !result.known)return result;
    __block BOOL readError=NO;
    // Include dotfiles and descendants of package directories, as recursive copyfile does.
    NSDirectoryEnumerator<NSURL *> *entries=[NSFileManager.defaultManager enumeratorAtURL:url
        includingPropertiesForKeys:@[] options:0 errorHandler:^BOOL(NSURL *failedURL,NSError *error){
            readError=YES; return !job.cancelled;
        }];
    if(!entries)return (WBTransferSize){0,0,NO};
    for(NSURL *child in entries) @autoreleasepool {
        if(job.cancelled || job.paused)[job waitIfPaused];
        if(job.cancelled)return (WBTransferSize){0,0,NO};
        WBTransferSize entry=wbTransferEntrySize(child,NULL);
        BOOL bytesOK=wbAddTransferAmount(&result.bytes,entry.bytes);
        BOOL filesOK=wbAddTransferAmount(&result.files,entry.files);
        result.known=result.known && entry.known && bytesOK && filesOK;
    }
    result.known=result.known && !readError;
    return result;
}

static void wbBuildTransferPlan(NSArray<NSURL *> *sources,NSUInteger targets,WBCopyJob *job) {
    WBTransferProgress p=job.transfer;
    p.known=targets>0;
    for(NSURL *url in sources) {
        [job waitIfPaused];
        if(job.cancelled)break;
        WBTransferSize size=wbTransferMeasure(url,job);
        BOOL bytesOK=wbAddTransferAmount(&p.planned,size.bytes);
        BOOL filesOK=wbAddTransferAmount(&p.filesTotal,size.files);
        if(!size.known || !bytesOK || !filesOK)p.known=NO;
    }
    if(!targets || p.planned>ULLONG_MAX/targets || p.filesTotal>ULLONG_MAX/targets) p.known=NO;
    else {p.planned*=targets; p.filesTotal*=targets;}
    p.counting=NO;
    job.transfer=p;
}

static void wbTransferStagedFile(WBCopyJob *job) {
    [job.smbWatch progress];
    WBTransferProgress p=job.transfer;
    wbAddTransferAmount(&p.filesStaged,1);
    job.transfer=p;
    [job report:NO];
}

static void wbTransferResolved(WBCopyJob *job, NSInteger outcome) {
    WBTransferProgress p=job.transfer;
    p.finalizing=NO;
    if(outcome==1) {
        p.succeeded++;
        if(!p.moving)wbAddTransferAmount(&p.filesDone,p.filesStaged);
    } else if(outcome>1) p.skipped++;
    else if(!job.cancelled) p.failed++;
    // A folder is one atomic publish, even if its children already reached staging.
    p.filesStaged=0;
    job.transfer=p;
    if(!job.cancelled || outcome==1)job.completed++;
    [job report:YES];
}

static int wbCopyStatus(int what,int stage,copyfile_state_t state,const char *src,const char *dst,void *context) {
    WBCopyJob *job=(__bridge WBCopyJob *)context;
    if(stage==COPYFILE_ERR || what==COPYFILE_RECURSE_ERROR)return COPYFILE_QUIT;
    if(what==COPYFILE_RECURSE_FILE && stage==COPYFILE_START) {
        struct stat st; if(!src || lstat(src,&st) || (!S_ISREG(st.st_mode) && !S_ISLNK(st.st_mode))){errno=ENOTSUP;return COPYFILE_QUIT;}
        job.lastCopied=0;
    }
    if(what==COPYFILE_RECURSE_FILE && stage==COPYFILE_FINISH){
        wbTransferStagedFile(job); // includes zero-byte files and symlinks, never directories
        [job waitForQueueBoundary];
    }
    if(what==COPYFILE_COPY_DATA) {
        if(stage==COPYFILE_START)job.lastCopied=0;
        off_t n=0;
        if(!copyfile_state_get(state,COPYFILE_STATE_COPIED,&n) && n>=0) {
            unsigned long long bytes=(unsigned long long)n;
            if(bytes>=job.lastCopied){
                unsigned long long sum=job.bytes;
                if(wbAddTransferAmount(&sum,bytes-job.lastCopied))job.bytes=sum;
            }
            if(bytes>job.lastCopied)[job.smbWatch progress];
            job.lastCopied=bytes;
        }
        [job report:NO];
    }
    [job waitIfPaused];
    if(job.cancelled){errno=ECANCELED;return COPYFILE_QUIT;}
    return COPYFILE_CONTINUE;
}

static BOOL legitimateFileTarget(NSURL *src,NSURL *target,NSError **err) {
    if(!src.isFileURL || !target.isFileURL || !src.lastPathComponent.length || [src.path isEqualToString:@"/"]){
        if(err)*err=copyError(DL(@"ui.invalid_path"));return NO;
    }
    NSString *sp=src.URLByResolvingSymlinksInPath.path,*dp=target.URLByResolvingSymlinksInPath.path;
    if([sp isEqualToString:dp] || [dp hasPrefix:[sp stringByAppendingString:@"/"]]){
        if(err)*err=copyError(DL(@"ui.you_can_t_copy_or_move_a_folder_into_itself_or_one_of_its_subfolde"));return NO;
    }
    return YES;
}

static NSString *const wbRollbackName=@".poprzednia-wersja";
static BOOL wbFileExists(NSURL *url) { struct stat st; return lstat(url.fileSystemRepresentation,&st)==0; }
static BOOL wbSameIdentity(const struct stat *a,const struct stat *b) {
    return a->st_dev==b->st_dev && a->st_ino==b->st_ino && a->st_mode==b->st_mode && a->st_size==b->st_size &&
           a->st_mtimespec.tv_sec==b->st_mtimespec.tv_sec && a->st_mtimespec.tv_nsec==b->st_mtimespec.tv_nsec &&
           a->st_ctimespec.tv_sec==b->st_ctimespec.tv_sec && a->st_ctimespec.tv_nsec==b->st_ctimespec.tv_nsec;
}
static BOOL __attribute__((unused)) wbSameContents(NSURL *left,NSURL *right,WBCopyJob *job) {
    [job waitIfPaused]; if(job.cancelled)return NO;
    const char *a=left.fileSystemRepresentation,*b=right.fileSystemRepresentation;
    struct stat x,y;
    if(lstat(a,&x) || lstat(b,&y) || (x.st_mode&S_IFMT)!=(y.st_mode&S_IFMT))return NO;
    if(S_ISLNK(x.st_mode)){
        char p[PATH_MAX],q[PATH_MAX]; ssize_t n=readlink(a,p,sizeof p),m=readlink(b,q,sizeof q);
        return n>=0 && n==m && n<(ssize_t)sizeof p && !memcmp(p,q,(size_t)n);
    }
    if(S_ISDIR(x.st_mode)) {
        NSFileManager *fm=NSFileManager.defaultManager;
        NSArray<NSString *> *p=[fm contentsOfDirectoryAtPath:left.path error:nil],*q=[fm contentsOfDirectoryAtPath:right.path error:nil];
        if(!p || !q || p.count!=q.count || ![[NSSet setWithArray:p] isEqualToSet:[NSSet setWithArray:q]])return NO;
        for(NSString *name in p) if(!wbSameContents([left URLByAppendingPathComponent:name],[right URLByAppendingPathComponent:name],job))return NO;
        return YES;
    }
    if(!S_ISREG(x.st_mode) || x.st_size!=y.st_size || (x.st_mode&0111)!=(y.st_mode&0111))return NO;
    int p=open(a,O_RDONLY|O_NOFOLLOW),q=open(b,O_RDONLY|O_NOFOLLOW);
    BOOL same=p>=0 && q>=0;
    unsigned char aa[65536],bb[65536];
    for(off_t at=0;same && at<x.st_size;) {
        [job waitIfPaused]; if(job.cancelled){same=NO;break;}
        size_t want=(size_t)MIN((off_t)sizeof aa,x.st_size-at);
        ssize_t n=pread(p,aa,want,at),m=pread(q,bb,want,at);
        if(n!=(ssize_t)want || m!=n || memcmp(aa,bb,want)){same=NO;break;}
        at+=n;
    }
    struct stat xx,yy;
    if(same && (fstat(p,&xx) || fstat(q,&yy) || !wbSameIdentity(&x,&xx) || !wbSameIdentity(&y,&yy)))same=NO;
    if(p>=0)close(p); if(q>=0)close(q);
    return same;
}
static BOOL wbRenameUnavailable(int n) { return n==ENOTSUP || n==ENOSYS || n==EINVAL; }
static NSError *wbFileError(int value,NSURL *path) {
    return [NSError errorWithDomain:NSPOSIXErrorDomain code:value?:EIO userInfo:@{NSFilePathErrorKey:path.path ?: @""}];
}
static NSURL *wbTransferStage(NSURL *target,NSError **err) {
    char *tmp=strdup([target URLByAppendingPathComponent:@".workbench-copy-XXXXXX"].fileSystemRepresentation);
    if(!tmp || !mkdtemp(tmp)){if(err)*err=wbFileError(errno,target);free(tmp);return nil;}
    NSURL *stage=[NSURL fileURLWithFileSystemRepresentation:tmp isDirectory:YES relativeToURL:nil];
    free(tmp);return stage;
}
static BOOL wbRenameNew(NSURL *from,NSURL *to,NSError **err) {
    if(renamex_np(from.fileSystemRepresentation,to.fileSystemRepresentation,RENAME_EXCL)==0)return YES;
    int n=errno;
    if(wbRenameUnavailable(n)) {
        // Foundation refuses an existing destination; it is not an overwrite fallback.
        return [NSFileManager.defaultManager moveItemAtURL:from toURL:to error:err];
    }
    if(err)*err=(n==EEXIST || n==ENOTEMPTY)?copyError(DL(@"ui.an_item_appeared_at_the_destination_during_the_operation_retry_the")):wbFileError(n,to);
    return NO;
}
#import "TransferDecisionCore.inc"
static NSURL *publishFile(NSURL *staged,NSURL *src,NSURL *target,NSURL *stage,const struct stat *expected,BOOL moving,NSError **err) {
    @synchronized (WBCopyJob.class) {
    NSURL *dest=[target URLByAppendingPathComponent:src.lastPathComponent];
    if(!expected) {
        if(wbRenameNew(staged,dest,err))return dest;
        if(moving && err && [(*err).domain isEqualToString:NSPOSIXErrorDomain] && (*err).code==EXDEV)
            *err=copyError(DL(@"ui.use_copy_to_transfer_to_another_volume"));
        return nil;
    }
    struct stat current;
    if(lstat(dest.fileSystemRepresentation,&current) || !wbSameIdentity(expected,&current)){
        if(err)*err=copyError(DL(@"ui.the_destination_item_changed_after_confirmation_nothing_was_overwr"));return nil;
    }
    // Keep rollback on the destination volume. Never swap with the real source path.
    NSURL *backup=[stage URLByAppendingPathComponent:wbRollbackName];
    if(!wbRenameNew(dest,backup,err))return nil;
    // The destination may have been replaced between lstat and rename. Validate what
    // actually moved aside before publishing. RENAME_EXCL then protects a new target.
    struct stat saved;
    if(lstat(backup.fileSystemRepresentation,&saved) || saved.st_dev!=expected->st_dev ||
       saved.st_ino!=expected->st_ino || saved.st_mode!=expected->st_mode || saved.st_size!=expected->st_size ||
       saved.st_mtimespec.tv_sec!=expected->st_mtimespec.tv_sec || saved.st_mtimespec.tv_nsec!=expected->st_mtimespec.tv_nsec ||
       saved.st_birthtimespec.tv_sec!=expected->st_birthtimespec.tv_sec || saved.st_birthtimespec.tv_nsec!=expected->st_birthtimespec.tv_nsec) {
        if(wbRenameNew(backup,dest,nil)){
            if(err)*err=copyError(DL(@"ui.the_destination_item_changed_after_confirmation_nothing_was_overwr"));
        } else if(err)*err=copyError([NSString stringWithFormat:DL(@"ui.couldn_t_restore_the_previous_version_it_is_still_saved_at"),backup.path]);
        return nil;
    }
    NSError *failure=nil;
    if(!wbRenameNew(staged,dest,&failure)){
        if(!wbRenameNew(backup,dest,nil)){
            if(err)*err=copyError([NSString stringWithFormat:DL(@"ui.couldn_t_restore_the_previous_version_it_is_still_saved_at"),backup.path]);
        } else if(err)*err=failure;
        return nil;
    }
    [NSFileManager.defaultManager removeItemAtURL:backup error:nil];
    return dest;
    }
}


static NSArray<NSURLResourceKey> *cloudKeys(void) {
    return @[NSURLIsUbiquitousItemKey,NSURLUbiquitousItemDownloadingStatusKey,NSURLIsDirectoryKey,NSURLIsSymbolicLinkKey];
}
static BOOL cloudLocalData(NSURL *url) {
    // Metadata can lag behind File Provider; confirm that a real data fork is readable.
    struct stat st; const char *path=url.fileSystemRepresentation;
    if(lstat(path,&st) || !S_ISREG(st.st_mode) || (st.st_size>0 && st.st_blocks==0))return NO;
    int fd=open(path,O_RDONLY|O_NOFOLLOW|O_NONBLOCK);
    if(fd<0)return NO;
    unsigned char byte; ssize_t n=pread(fd,&byte,1,0); close(fd);
    return st.st_size ? n==1 : n==0;
}
static BOOL cloudReady(NSURL *u,NSDictionary *info,NSURL *bundle,WBCopyJob *job,NSTimeInterval *secondsLeft,NSError **err) {
    if(![info[NSURLIsUbiquitousItemKey] boolValue] || [info[NSURLIsDirectoryKey] boolValue] ||
       [info[NSURLIsSymbolicLinkKey] boolValue] ||
       [info[NSURLUbiquitousItemDownloadingStatusKey] isEqual:NSURLUbiquitousItemDownloadingStatusCurrent] || cloudLocalData(u))return YES;
    if(job.cloudWaiting)job.cloudWaiting(YES);
    NSError *downloadError=nil;
    [NSFileManager.defaultManager startDownloadingUbiquitousItemAtURL:u error:&downloadError];
    BOOL ready=cloudLocalData(u);
    // Some File Providers only accept a request for the package, not its children.
    BOOL requestedBundle=NO;
    if(!ready && downloadError && bundle && ![bundle.path isEqualToString:u.path]) {
        [bundle removeAllCachedResourceValues];
        NSError *bundleError=nil;
        requestedBundle=[NSFileManager.defaultManager startDownloadingUbiquitousItemAtURL:bundle error:&bundleError];
    }
    if(!ready && (!downloadError || requestedBundle)) {
        while(*secondsLeft>0 && !job.cancelled) {
            [job waitIfPaused]; if(job.cancelled)break;
            [u removeAllCachedResourceValues];
            NSDictionary *now=[u resourceValuesForKeys:cloudKeys() error:nil];
            if([now[NSURLUbiquitousItemDownloadingStatusKey] isEqual:NSURLUbiquitousItemDownloadingStatusCurrent] || cloudLocalData(u)){
                ready=YES;break;
            }
            [NSThread sleepForTimeInterval:.4]; *secondsLeft-=.4;
        }
    }
    if(!ready && !job.cancelled)ready=cloudLocalData(u);
    if(job.cloudWaiting)job.cloudWaiting(NO);
    if(!ready && err) *err=copyError(job.cancelled?DL(@"ui.cancelled"):
        (downloadError?[NSString stringWithFormat:DL(@"ui.icloud_couldn_t_download"),u.lastPathComponent,downloadError.localizedDescription]:
                       [NSString stringWithFormat:DL(@"ui.icloud_didn_t_make_available_within_25_seconds_download_it_locally"),u.lastPathComponent]));
    return ready;
}
static BOOL prepareCloudSource(NSURL *src,WBCopyJob *job,NSError **err) {
    if(job.cancelled){if(err)*err=copyError(DL(@"ui.cancelled"));return NO;}
    // A symlink is copied as a link and does not request the data of its target.
    NSString *prefix=[NSHomeDirectory() stringByAppendingPathComponent:@"Library/Mobile Documents/"];
    if(![src.path hasPrefix:prefix])return YES;
    NSError *readError=nil; NSArray *keys=cloudKeys();
    NSDictionary *v=[src resourceValuesForKeys:keys error:&readError];
    if(!v){if(err)*err=readError?:copyError(DL(@"ui.can_t_check_the_item_s_icloud_status"));return NO;}
    NSTimeInterval timeLeft=25;
    NSURL *bundle=[src.pathExtension.lowercaseString isEqualToString:@"app"]?src:nil;
    if(!cloudReady(src,v,bundle,job,&timeLeft,err))return NO;
    if(![v[NSURLIsDirectoryKey] boolValue] || [v[NSURLIsSymbolicLinkKey] boolValue])return YES;
    __block NSError *walkError=nil;
    NSDirectoryEnumerator<NSURL *> *en=[NSFileManager.defaultManager enumeratorAtURL:src includingPropertiesForKeys:keys
         options:0 errorHandler:^BOOL(NSURL *u,NSError *error){walkError=error;return NO;}];
    if(!en){if(err)*err=copyError(DL(@"ui.can_t_read_the_icloud_folder"));return NO;}
    for(NSURL *u in en) {
        [job waitIfPaused]; if(job.cancelled){if(err)*err=copyError(DL(@"ui.cancelled"));return NO;}
        NSDictionary *entry=[u resourceValuesForKeys:keys error:&readError];
        if(!entry){if(err)*err=readError?:copyError(DL(@"ui.can_t_read_the_icloud_folder"));return NO;}
        if([entry[NSURLIsSymbolicLinkKey] boolValue]){[en skipDescendants];continue;}
        if(!cloudReady(u,entry,bundle,job,&timeLeft,err))return NO;
    }
    if(walkError){if(err)*err=walkError;return NO;}
    return !job.cancelled;
}
#import "CopyRecovery110.inc"
#import "CopyMerge110.inc"
#import "SMBCopyRecovery111.inc"
static NSURL *copyOneNamed(NSURL *src,NSURL *target,NSString *name,WBCopyJob *job,const struct stat *replace,NSError **err) {
    if(job.recovery)return wbRecoverableCopy(src,target,name,job,replace,err);
    if(!prepareCloudSource(src,job,err))return nil;
    [job waitIfPaused];
    if(job.cancelled){if(err)*err=copyError(DL(@"ui.cancelled"));return nil;}

    if(!legitimateFileTarget(src,target,err))return nil;
    struct stat st;
    if(lstat(src.fileSystemRepresentation,&st)!=0){
        if(err)*err=[NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:nil];return nil;
    }
    if(!S_ISREG(st.st_mode) && !S_ISDIR(st.st_mode) && !S_ISLNK(st.st_mode)) {
        if(err)*err=copyError(DL(@"ui.this_type_of_file_can_t_be_copied")); return nil;
    }
    char *tmp=strdup([[target URLByAppendingPathComponent:@".workbench-copy-XXXXXX"].path fileSystemRepresentation]);
    if(!tmp || !mkdtemp(tmp)){
        if(err)*err=wbFileError(errno,target);free(tmp);return nil;
    }
    NSURL *stage=[NSURL fileURLWithFileSystemRepresentation:tmp isDirectory:YES relativeToURL:nil];
    free(tmp);
    NSURL *staged=[stage URLByAppendingPathComponent:src.lastPathComponent],*result=nil;
    copyfile_state_t state=copyfile_state_alloc();
    if(state) {
        unsigned int bs=512*1024;
        copyfile_state_set(state,COPYFILE_STATE_STATUS_CB,(const void *)wbCopyStatus);
        copyfile_state_set(state,COPYFILE_STATE_STATUS_CTX,(__bridge const void *)job);
        copyfile_state_set(state,COPYFILE_STATE_BSIZE,&bs);
        job.lastCopied=0;
        [job waitIfPaused];
        copyfile_flags_t flags=COPYFILE_ALL|COPYFILE_NOFOLLOW|COPYFILE_EXCL;
        if(S_ISDIR(st.st_mode))flags|=COPYFILE_RECURSIVE;
        int rc=copyfile(src.fileSystemRepresentation,staged.fileSystemRepresentation,state,flags);
        int failure=errno;
        copyfile_state_free(state);
        if(rc==0) {
            // Non-recursive copyfile emits no RECURSE_FILE events.
            if(!S_ISDIR(st.st_mode))wbTransferStagedFile(job);
            [job waitIfPaused];
            if(!job.cancelled) {
                WBTransferProgress progress=job.transfer; progress.finalizing=YES; job.transfer=progress;
                [job report:YES];
                result=publishFile(staged,name?[target URLByAppendingPathComponent:name]:src,target,stage,replace,NO,err);
            } else if(err)*err=copyError(DL(@"ui.cancelled"));
        }
        else if(err)*err=wbFileError(failure,src);
    } else if(err)*err=copyError(DL(@"ui.couldn_t_start_copying"));
    if(!wbFileExists([stage URLByAppendingPathComponent:wbRollbackName])){
        BOOL removed=[NSFileManager.defaultManager removeItemAtURL:stage error:nil];
        if(job.cancelled && !result && removed)job.discardedStaging=YES;
    }
    return result;
}
static NSURL *copyOneWithDecision(NSURL *src,NSURL *target,WBCopyJob *job,const struct stat *replace,NSError **err) {
    return copyOneNamed(src,target,nil,job,replace,err);
}
static NSURL *__attribute__((unused)) copyOne(NSURL *src,NSURL *target,NSError **err) {
    return copyOneWithDecision(src,target,[WBCopyJob new],NULL,err);
}
static NSURL *moveOneNamed(NSURL *src,NSURL *target,NSString *name,const struct stat *replace,NSError **err) {
    if(!legitimateFileTarget(src,target,err))return nil;
    if(!name && [src.URLByDeletingLastPathComponent.URLByResolvingSymlinksInPath.path isEqualToString:target.URLByResolvingSymlinksInPath.path])
        return src;
    struct stat from,to;
    if(lstat(src.fileSystemRepresentation,&from) || stat(target.fileSystemRepresentation,&to) || from.st_dev!=to.st_dev) {
        if(err)*err=copyError(DL(@"ui.use_copy_to_transfer_to_another_volume"));return nil;
    }
    NSURL *labelURL=name?[target URLByAppendingPathComponent:name]:src;
    if(!replace)return publishFile(src,labelURL,target,nil,NULL,YES,err);
    NSURL *stage=wbTransferStage(target,err);
    NSURL *result=stage?publishFile(src,labelURL,target,stage,replace,YES,err):nil;
    if(stage && !wbFileExists([stage URLByAppendingPathComponent:wbRollbackName]))[NSFileManager.defaultManager removeItemAtURL:stage error:nil];
    return result;
}

static NSURL *__attribute__((unused)) moveOne(NSURL *src,NSURL *target,const struct stat *replace,NSError **err) {
    return moveOneNamed(src,target,nil,replace,err);
}

// Read SMB metadata from the directory walk itself. NSURL resource-key queries
// may be incomplete on SMB and can add a round trip for every file.
static NSDictionary *measureShareFolder(NSURL *url, NSOperation *op) {
    char *root=strdup(url.fileSystemRepresentation);
    if(!root)return @{@"bytes":@0,@"partial":@YES,@"expires":@(CACurrentMediaTime()+15)};
    char *paths[]={root,NULL};
    FTS *tree=fts_open(paths,FTS_PHYSICAL|FTS_NOCHDIR|FTS_XDEV,NULL);
    unsigned long long bytes=0;
    NSUInteger seen=0;
    BOOL partial=(tree==NULL);
    CFTimeInterval until=CACurrentMediaTime()+2.5;
    while(tree && !op.cancelled) {
        if(seen>=12000 || CACurrentMediaTime()>until){partial=YES;break;}
        errno=0;
        FTSENT *e=fts_read(tree);
        if(!e){if(errno)partial=YES;break;}
        if(e->fts_info==FTS_DP)continue;
        seen++;
        if(e->fts_info==FTS_F && e->fts_statp && e->fts_statp->st_size>=0)
            bytes+=(unsigned long long)e->fts_statp->st_size;
        else if(e->fts_info==FTS_DNR || e->fts_info==FTS_ERR || e->fts_info==FTS_NS || e->fts_info==FTS_DC || e->fts_info==FTS_NSOK)
            partial=YES;
    }
    if(tree)fts_close(tree);
    free(root);
    if(op.cancelled)return nil;
    return @{@"bytes":@(bytes),@"partial":@(partial),@"expires":@(CACurrentMediaTime()+(partial?15:60))};
}
static NSDictionary *measureFolder(NSURL *url, NSOperation *op) {
    NSArray *keys=@[NSURLIsRegularFileKey,NSURLIsSymbolicLinkKey,NSURLFileSizeKey];
    __block BOOL partial=NO;
    NSDirectoryEnumerator<NSURL *> *en=[NSFileManager.defaultManager enumeratorAtURL:url includingPropertiesForKeys:keys options:0
                            errorHandler:^BOOL(NSURL *failed,NSError *error){partial=YES;return !op.cancelled;}];
    if(!en)return @{@"bytes":@0,@"partial":@YES,@"expires":@(CACurrentMediaTime()+15)};
    NSUInteger seen=0; unsigned long long bytes=0;
    CFTimeInterval until=CACurrentMediaTime()+1.8;
    for(NSURL *u in en) {
        if(op.cancelled)return nil;
        if(seen>=50000 || CACurrentMediaTime()>until){partial=YES;break;} seen++;
        NSDictionary *v=[u resourceValuesForKeys:keys error:nil];
        if(!v){partial=YES;continue;}
        if([v[NSURLIsSymbolicLinkKey] boolValue]){[en skipDescendants];continue;}
        if([v[NSURLIsRegularFileKey] boolValue]){
            NSNumber *size=v[NSURLFileSizeKey]; if(size)bytes+=size.unsignedLongLongValue;else partial=YES;
        }
    }
    if(op.cancelled)return nil;
    return @{@"bytes":@(bytes),@"partial":@(partial),@"expires":@(CACurrentMediaTime()+60)};
}

@interface WBTransferPreviewButton : NSButton
@property NSURL *fileURL;
@end
@implementation WBTransferPreviewButton
-(void)resetCursorRects { [self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor]; }
@end

@interface WBFileDecision : NSView
@property NSArray<NSButton *> *actions;
@property NSInteger chosen;
@property(copy) void (^handleChoice)(NSInteger);
-(void)selectChoice:(NSInteger)index;
-(void)performChoice:(id)sender;
@end
@implementation WBFileDecision
-(BOOL)acceptsFirstResponder { return YES; }
-(void)selectChoice:(NSInteger)index {
    if(!self.actions.count)return;
    NSInteger n=(NSInteger)self.actions.count;
    self.chosen=(index+n)%n;
    for(NSButton *b in self.actions){
        BOOL selected=b.tag==self.chosen;
        b.contentTintColor=selected?wbThemeColor(WBThemeActiveChoice):wbThemeColor(WBThemeInactiveChoice);
        b.font=selected?[NSFont boldSystemFontOfSize:13]:[NSFont systemFontOfSize:13];
        [b setState:selected?NSControlStateValueOn:NSControlStateValueOff];
    }
}
-(void)performChoice:(id)sender {
    void (^handler)(NSInteger)=[self.handleChoice copy];
    NSInteger index=[sender isKindOfClass:NSButton.class]?[(NSButton *)sender tag]:self.chosen;
    if(handler)handler(index);
}
-(BOOL)performKeyEquivalent:(NSEvent *)e {
    if(self.window.firstResponder==self && e.type==NSEventTypeKeyDown &&
       (e.keyCode==48 || e.keyCode==53 || e.keyCode==36 || e.keyCode==76)){
        [self keyDown:e];return YES;
    }
    return [super performKeyEquivalent:e];
}
-(void)keyDown:(NSEvent *)e {
    if(e.modifierFlags&(NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption)){
        [super keyDown:e];return;
    }
    switch(e.keyCode){
        case 53: { void (^handler)(NSInteger)=[self.handleChoice copy]; if(handler)handler(0);return; }
        case 48: [self selectChoice:self.chosen+((e.modifierFlags&NSEventModifierFlagShift)?-1:1)];return;
        case 123:[self selectChoice:self.chosen-1];return;
        case 124:[self selectChoice:self.chosen+1];return;
        case 36:case 76:case 49:[self performChoice:nil];return;
        default:[super keyDown:e];
    }
}
@end

// Identity is captured before offering deletion and checked again immediately before the action.
static NSDictionary *wbDeleteIdentity(NSURL *url) {
    struct stat st; struct statfs fs;
    if(!url.isFileURL || !url.lastPathComponent.length || [url.path isEqualToString:@"/"] ||
       lstat(url.fileSystemRepresentation,&st)!=0)return nil;
    NSURL *parent=url.URLByDeletingLastPathComponent;
    struct stat parentStat;
    // Refuse mounted volume roots supplied by an outside drag, as well as root.
    if(S_ISDIR(st.st_mode) && (stat(parent.fileSystemRepresentation,&parentStat)!=0 || st.st_dev!=parentStat.st_dev))return nil;
    BOOL smb=statfs(parent.fileSystemRepresentation,&fs)==0 && !strcmp(fs.f_fstypename,"smbfs");
    return @{@"url":url,@"device":@(st.st_dev),@"inode":@(st.st_ino),@"mode":@(st.st_mode),
             @"birth":@(st.st_birthtimespec.tv_sec),@"birthNS":@(st.st_birthtimespec.tv_nsec),
             @"mtime":@(st.st_mtimespec.tv_sec),@"mtimeNS":@(st.st_mtimespec.tv_nsec),
             @"ctime":@(st.st_ctimespec.tv_sec),@"ctimeNS":@(st.st_ctimespec.tv_nsec),
             @"parent":parent.URLByResolvingSymlinksInPath.path?:parent.path,@"smb":@(smb)};
}
static BOOL wbDeleteIdentityMatches(NSDictionary *wanted) {
    NSDictionary *now=wbDeleteIdentity(wanted[@"url"]);
    if(!now)return NO;
    for(NSString *key in @[@"device",@"inode",@"mode",@"birth",@"birthNS",@"mtime",@"mtimeNS",@"ctime",@"ctimeNS",@"parent",@"smb"])
        if(![wanted[key] isEqual:now[key]])return NO;
    return YES;
}
// Foundation explicitly documents NSFeatureUnsupportedError when a volume lacks Trash.
// Keep generic permission, connectivity and I/O failures non-destructive.
static BOOL wbTrashUnavailable(NSError *error) {
    return ([error.domain isEqualToString:NSCocoaErrorDomain] && error.code==NSFeatureUnsupportedError) ||
           ([error.domain isEqualToString:NSPOSIXErrorDomain] && (error.code==ENOTSUP || error.code==EOPNOTSUPP));
}
static NSString *wbDeleteNames(NSArray<NSDictionary *> *records) {
    NSMutableArray *names=[NSMutableArray array];
    for(NSDictionary *record in records){
        if(names.count==3)break;
        NSURL *url=record[@"url"];
        [names addObject:[url.lastPathComponent stringByReplacingOccurrencesOfString:@"\n" withString:@" "]];
    }
    NSString *listed=[names componentsJoinedByString:@", "];
    return records.count>names.count?
        [listed stringByAppendingFormat:DL(@"ui.and_lu_more"),(unsigned long)(records.count-names.count)]:listed;
}
@interface WBActionButton : WBToolbarHoverButton
@property SEL secondaryAction;
@property BOOL launcher;
@end
@implementation WBActionButton
-(BOOL)acceptsFirstMouse:(NSEvent *)event { return self.launcher || [super acceptsFirstMouse:event]; }
-(BOOL)shouldDelayWindowOrderingForEvent:(NSEvent *)event {
    return self.launcher || [super shouldDelayWindowOrderingForEvent:event];
}
-(void)mouseDown:(NSEvent *)e {
    if(self.launcher)[NSApp preventWindowOrdering];
    [super mouseDown:e];
}
-(void)rightMouseDown:(NSEvent *)e {
    if(self.launcher)[NSApp preventWindowOrdering];
    if(self.enabled && self.secondaryAction) [NSApp sendAction:self.secondaryAction to:self.target from:self];
    else [super rightMouseDown:e];
}

@end


static NSPasteboardType const wbPinnedPasteboardType=@"local.filelister.community.pinned-program";
@interface WBTrashButton : WBActionButton <NSDraggingDestination>
@property(copy) BOOL (^deleteDroppedFiles)(NSArray<NSURL *> *,NSPoint);
@end
@implementation WBTrashButton
-(NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)info {
    // Match the source's advertised copy operation without asking it to move/delete its selection.
    BOOL accepts=self.enabled && self.deleteDroppedFiles!=nil &&
                 (info.draggingSourceOperationMask&NSDragOperationCopy)!=0 &&
                 fileURLs(info.draggingPasteboard).count>0;
    [self highlight:accepts];
    return accepts?NSDragOperationCopy:NSDragOperationNone;
}
-(NSDragOperation)draggingEntered:(id<NSDraggingInfo>)info {return [self draggingUpdated:info];}
-(BOOL)wantsPeriodicDraggingUpdates {return NO;}
-(void)draggingExited:(id<NSDraggingInfo>)info {[self highlight:NO];}
-(void)draggingEnded:(id<NSDraggingInfo>)info {[self highlight:NO];}
-(BOOL)prepareForDragOperation:(id<NSDraggingInfo>)info {return [self draggingUpdated:info]!=NSDragOperationNone;}
-(BOOL)performDragOperation:(id<NSDraggingInfo>)info {
    BOOL valid=[self draggingUpdated:info]!=NSDragOperationNone;
    [self highlight:NO];
    // This is the only drag callback allowed to queue a deletion.
    return valid && self.deleteDroppedFiles(fileURLs(info.draggingPasteboard),info.draggingLocation);
}
-(void)concludeDragOperation:(id<NSDraggingInfo>)info {[self highlight:NO];}
@end

@interface WBDriveSpringButton : WBActionButton <NSDraggingDestination>
@property WBDragSpring *dragSpring;
@property NSURL *springURL;
@end
@implementation WBDriveSpringButton
-(instancetype)initWithFrame:(NSRect)frame {
    if((self=[super initWithFrame:frame])) {
        self.dragSpring=[WBDragSpring new];
        [self registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    }
    return self;
}
-(BOOL)wantsPeriodicDraggingUpdates { return YES; }
-(NSDragOperation)draggingEntered:(id<NSDraggingInfo>)drag {
    [self.dragSpring reset];
    return [self draggingUpdated:drag];
}
-(NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)drag {
    __weak WBDriveSpringButton *weakSelf=self;
    [self.dragSpring track:drag target:self.enabled?self.springURL:nil options:wbDragSpringDelay(NSUserDefaults.standardUserDefaults)
        reveal:^BOOL(NSURL *url,NSPoint point){
            WBDriveSpringButton *button=weakSelf;
            if(!button.window || !button.enabled || ![button.springURL isEqual:url])return NO;
            return [NSApp sendAction:button.action to:button.target from:button];
        }];
    return NSDragOperationNone;
}
-(void)draggingExited:(id<NSDraggingInfo>)drag { [self.dragSpring reset]; }
-(void)draggingEnded:(id<NSDraggingInfo>)drag { [self.dragSpring reset]; }
-(void)viewWillMoveToWindow:(NSWindow *)window {
    if(!window)[self.dragSpring reset];
    [super viewWillMoveToWindow:window];
}
@end
// Preserve the app mark in the left sidebar, but not its colors.
static NSImage *wbDesaturatePinIcon(NSImage *image) {
    if(!image)return nil;
    NSRect rect=NSMakeRect(0,0,20,20);
    CGImageRef source=[image CGImageForProposedRect:&rect context:nil hints:nil];
    if(!source)return nil;
    const size_t n=48,stride=n*4;
    unsigned char rgba[48*48*4]={0};
    CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx=CGBitmapContextCreate(rgba,n,n,8,stride,space,kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if(!ctx)return nil;
    CGContextSetInterpolationQuality(ctx,kCGInterpolationHigh);
    CGContextDrawImage(ctx,CGRectMake(0,0,n,n),source);
    for(size_t p=0;p<sizeof rgba;p+=4){
        unsigned int gray=(54*rgba[p]+183*rgba[p+1]+19*rgba[p+2]+128)/256;
        rgba[p]=rgba[p+1]=rgba[p+2]=(unsigned char)gray;
    }
    CGImageRef gray=CGBitmapContextCreateImage(ctx);
    NSImage *out=gray?[[NSImage alloc] initWithCGImage:gray size:NSMakeSize(18,18)]:nil;
    if(gray)CGImageRelease(gray);
    CGContextRelease(ctx);
    return out;
}
static void wbDecoratePinnedButton(NSButton *button,NSString *path) {
    if(!path.length)return;
    static NSCache<NSString *,NSImage *> *cache; static NSOperationQueue *queue; static dispatch_once_t once;
    dispatch_once(&once,^{cache=[NSCache new]; cache.countLimit=96; queue=[NSOperationQueue new]; queue.maxConcurrentOperationCount=2; queue.qualityOfService=NSQualityOfServiceUtility;});
    NSImage *known=[cache objectForKey:path]; if(known){button.image=known; return;}
    __weak NSButton *weak=button;
    [queue addOperationWithBlock:^{
        if(!weak || ![NSFileManager.defaultManager fileExistsAtPath:path])return;
        NSImage *icon=wbDesaturatePinIcon([NSWorkspace.sharedWorkspace iconForFile:path]);
        if(!icon)return;
        [cache setObject:icon forKey:path];
        dispatch_async(dispatch_get_main_queue(),^{NSButton *current=weak; if(current.superview)current.image=icon;});
    }];
}

@interface WBPinnedButton : WBActionButton <NSDraggingSource>
@end
@implementation WBPinnedButton
-(void)mouseDown:(NSEvent *)down {
    if(!self.enabled || !self.identifier.length || !self.window){[super mouseDown:down];return;}
    [NSApp preventWindowOrdering]; [self highlight:YES];
    NSPoint start=down.locationInWindow;
    NSEventMask mask=NSEventMaskLeftMouseDragged|NSEventMaskLeftMouseUp|NSEventMaskKeyDown;
    for(;;){
        NSEvent *event=[self.window nextEventMatchingMask:mask untilDate:NSDate.distantFuture inMode:NSEventTrackingRunLoopMode dequeue:YES];
        if(!event || event.type==NSEventTypeKeyDown){[self highlight:NO];return;}
        if(event.type==NSEventTypeLeftMouseUp){
            [self highlight:NO];
            if(NSPointInRect([self convertPoint:event.locationInWindow fromView:nil],self.bounds))[self performClick:nil];
            return;
        }
        NSPoint p=event.locationInWindow;
        if(hypot(p.x-start.x,p.y-start.y)<5)continue;
        [self highlight:NO];
        NSPasteboardItem *writer=[NSPasteboardItem new];
        [writer setString:self.identifier forType:wbPinnedPasteboardType];
        NSDraggingItem *item=[[NSDraggingItem alloc] initWithPasteboardWriter:writer];
        NSBitmapImageRep *rep=[self bitmapImageRepForCachingDisplayInRect:self.bounds];
        NSImage *ghost=nil;
        if(rep){
            [self cacheDisplayInRect:self.bounds toBitmapImageRep:rep];
            ghost=[[NSImage alloc] initWithSize:self.bounds.size];[ghost addRepresentation:rep];
        }
        [item setDraggingFrame:self.bounds contents:ghost?:self.image];
        NSDraggingSession *session=[self beginDraggingSessionWithItems:@[item] event:event source:self];
        session.animatesToStartingPositionsOnCancelOrFail=NO;
        return;
    }
}
-(NSDragOperation)draggingSession:(NSDraggingSession *)session sourceOperationMaskForDraggingContext:(NSDraggingContext)context {
    return context==NSDraggingContextWithinApplication?NSDragOperationMove:NSDragOperationNone;
}
@end

@interface WBPinnedShelf : SidebarSurface <NSDraggingDestination>
@property(copy) BOOL (^movePin)(NSString *,NSUInteger);
@property NSView *insertionLine;
@end
@implementation WBPinnedShelf
-(instancetype)initWithFrame:(NSRect)frame {
    if((self=[super initWithFrame:frame]))[self registerForDraggedTypes:@[wbPinnedPasteboardType]];
    return self;
}
-(NSArray<WBPinnedButton *> *)pinRows {
    NSMutableArray *pins=[NSMutableArray array];
    for(NSView *view in self.subviews)if([view isKindOfClass:WBPinnedButton.class])[pins addObject:view];
    [pins sortUsingComparator:^NSComparisonResult(WBPinnedButton *a,WBPinnedButton *b){
        CGFloat ay=NSMinY(a.frame),by=NSMinY(b.frame);
        return ay<by?NSOrderedAscending:ay>by?NSOrderedDescending:NSOrderedSame;
    }];
    return pins;
}
-(NSUInteger)pinSlotForPoint:(NSPoint)p {
    NSArray<WBPinnedButton *> *pins=[self pinRows];
    if(pins.count<2 || p.x<0 || p.x>NSWidth(self.bounds) ||
       p.y<NSMinY(pins.firstObject.frame)-6 || p.y>NSMaxY(pins.lastObject.frame)+8)return NSNotFound;
    NSUInteger slot=0;
    while(slot<pins.count && p.y>=NSMidY(pins[slot].frame))slot++;
    return slot;
}
-(void)clearInsertion {
    [self.insertionLine removeFromSuperview]; self.insertionLine=nil;
}
-(NSString *)pinIdentifierFromDrag:(id<NSDraggingInfo>)info {
    id src=info.draggingSource;
    if(![src isKindOfClass:WBPinnedButton.class] || [src superview]!=self)return nil;
    NSString *identifier=[info.draggingPasteboard stringForType:wbPinnedPasteboardType];
    return [identifier isEqualToString:[src identifier]]?identifier:nil;
}
-(NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)info {
    [self clearInsertion];
    if(![self pinIdentifierFromDrag:info])return NSDragOperationNone;
    NSUInteger slot=[self pinSlotForPoint:[self convertPoint:info.draggingLocation fromView:nil]];
    if(slot==NSNotFound)return NSDragOperationNone;
    NSArray<WBPinnedButton *> *rows=[self pinRows];
    CGFloat y=slot<rows.count?NSMinY(rows[slot].frame)-2:NSMaxY(rows.lastObject.frame)+1;
    self.insertionLine=[[NSView alloc] initWithFrame:NSMakeRect(10,y,153,2)];
    wbThemePaint(self.insertionLine,wbThemeColor(WBThemeAccent),NO); [self addSubview:self.insertionLine];
    return NSDragOperationMove;
}
-(NSDragOperation)draggingEntered:(id<NSDraggingInfo>)info {return [self draggingUpdated:info];}
-(void)draggingExited:(id<NSDraggingInfo>)info { [self clearInsertion]; }
-(BOOL)prepareForDragOperation:(id<NSDraggingInfo>)info {
    return [self pinIdentifierFromDrag:info]!=nil &&
           [self pinSlotForPoint:[self convertPoint:info.draggingLocation fromView:nil]]!=NSNotFound;
}
-(BOOL)performDragOperation:(id<NSDraggingInfo>)info {
    NSString *source=[self pinIdentifierFromDrag:info];
    NSUInteger slot=[self pinSlotForPoint:[self convertPoint:info.draggingLocation fromView:nil]];
    [self clearInsertion];
    return source && slot!=NSNotFound && self.movePin ? self.movePin(source,slot):NO;
}
-(void)concludeDragOperation:(id<NSDraggingInfo>)info { [self clearInsertion]; }
@end

static WBActionButton *actionButton(NSString *title,id target,SEL action,NSRect f,NSView *parent,NSAutoresizingMaskOptions mask) {
    WBActionButton *b=[[WBActionButton alloc] initWithFrame:f]; b.title=title; b.target=target; b.action=action;
    b.autoresizingMask=mask; b.bezelStyle=NSBezelStyleRounded; b.font=[NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    [parent addSubview:b]; return b;
}

static NSImage *wbJollyRoger(void) {
    NSImage *glyph=[NSImage imageWithSize:NSMakeSize(29,29) flipped:NO drawingHandler:^BOOL(NSRect rect){
        [NSColor.blackColor setFill]; [NSColor.blackColor setStroke];
        NSBezierPath *bones=[NSBezierPath bezierPath]; bones.lineWidth=3.1; bones.lineCapStyle=NSLineCapStyleRound;
        [bones moveToPoint:NSMakePoint(5,2.4)]; [bones lineToPoint:NSMakePoint(24,11)];
        [bones moveToPoint:NSMakePoint(5,11)]; [bones lineToPoint:NSMakePoint(24,2.4)]; [bones stroke];
        for(NSValue *v in @[[NSValue valueWithPoint:NSMakePoint(4,2)],[NSValue valueWithPoint:NSMakePoint(25,2)],
          [NSValue valueWithPoint:NSMakePoint(4,11)],[NSValue valueWithPoint:NSMakePoint(25,11)]])
            [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(v.pointValue.x-2,v.pointValue.y-1.6,4,3.8)] fill];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(4.5,8,20,19)] fill];
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(8,6,13,9) xRadius:2 yRadius:2] fill];
        [NSGraphicsContext saveGraphicsState];
        NSGraphicsContext.currentContext.compositingOperation=NSCompositingOperationClear;
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(8.5,14,4.4,4.7)] fill];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(16.1,14,4.4,4.7)] fill];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(13.5,11,2,2.8)] fill];
        NSRectFillUsingOperation(NSMakeRect(11.5,6.1,1.3,2.8),NSCompositingOperationClear);
        NSRectFillUsingOperation(NSMakeRect(16.2,6.1,1.3,2.8),NSCompositingOperationClear);
        [NSGraphicsContext restoreGraphicsState];
        return YES;
    }];
    glyph.template=YES;
    return glyph;
}
static const CGFloat wbToolScale=1.15;
static BOOL wbNeedsSizeScan(NSDictionary *entry) {
    return !entry[@"volume"] && !entry[@"networkBrowse"] && ([entry[@"folder"] boolValue] || [entry[@"package"] boolValue]);
}
static BOOL wbSameListerURL(NSURL *lhs,NSURL *rhs) {
    if(lhs.isFileURL && rhs.isFileURL) return [lhs.URLByStandardizingPath.path isEqualToString:rhs.URLByStandardizingPath.path];
    return [lhs.absoluteString isEqualToString:rhs.absoluteString];
}

#import "ListerPattern.inc"

#import "ListerFolderTree.inc"

@interface Desk : NSObject <NSTableViewDelegate,NSTableViewDataSource,NSTextFieldDelegate,NSCollectionViewDelegate,NSCollectionViewDataSource,NSNetServiceBrowserDelegate,NSNetServiceDelegate>
@property NSNetServiceBrowser *smbBrowser;
@property NSNetService *smbResolving;
@property NSMutableDictionary<NSURL *,NSNetService *> *smbServices;
@property NSString *smbStatus,*smbStatusDetail;
@property NSUInteger smbHandoff;
@property WBListingMode listingMode;
@property WBIconGrid *iconGrid;
@property NSScrollView *iconScroll;
@property WBActionButton *viewModeButton;
@property WBToolbarHoverButton *compareButton;
@property NSPopover *listerSizePopover;
@property NSSlider *listerSizeSlider;
@property NSTextField *listerSizeTitle,*listerSizeValue;
-(void)configureListerSizePopover;
-(void)showListerSizePopover:(id)sender;
-(void)listerSizePreferenceDidChange:(NSNotification *)note;
@property(copy) void (^requestCompare)(NSButton *);
@property(copy) void (^requestClone)(BOOL);
@property(copy) NSSet<NSString *> *compareMarks;
@property BOOL compareBusy;
@property NSUInteger compareEpoch;
-(void)applyCompareMarks:(NSSet<NSString *> *)marks;
-(BOOL)compareMarkedAtIndex:(NSInteger)i;
@property BOOL iconSyncing,iconReloadQueued;
-(void)syncIconSelection;
-(void)reloadIconGrid;
-(void)showGridSelection;
-(void)cancelIconArtwork;
-(void)applyListerIconSize;
@property(weak) NSWindow *window;
@property DrawerPane *pane;
@property NSURL *rootURL;
@property NSObject *taskLayoutOwner;
@property(copy) void (^onClose)(void);
@property(copy) BOOL (^requestGroupClose)(void);
@property(copy) void (^didCopy)(NSURL *);
@property(copy) void (^didDelete)(NSURL *,NSArray<NSURL *> *);
@property NSMutableSet<NSString *> *deletedPending;
@property(atomic) NSUInteger listRevision;
@property dispatch_source_t folderWatch;
@property NSUInteger watchRevision;
@property BOOL watchingPending, listingBusy, autoPending;
-(void)requestAutoRefresh;
-(void)acceptRows:(NSArray *)rows;
-(NSArray<NSDictionary *> *)orderedRows:(NSArray<NSDictionary *> *)rows;
-(void)replaceRowsPreservingContext:(NSArray<NSDictionary *> *)rows;
-(void)cancelSizes;
@property(copy) NSError *(^testListing)(NSURL *);
@property BOOL refreshing,listLoaded;
-(void)refreshAfterDeletion:(NSArray<NSURL *> *)urls completion:(void (^)(BOOL))done;
@property(copy) void (^didCopyItems)(NSURL *,NSArray<NSURL *> *);
@property WBCopyJob *transferJob;
@property WBCopyRecovery *pendingCopyRecovery;
@property NSView *transferStrip;
@property WBSegmentedProgress *transferProgress;
@property NSButton *queueCopyButton;
@property NSTextField *transferQueueStatus;
@property NSTextField *transferAmounts,*transferCounts;
@property NSButton *pauseButton,*cancelCopyButton;
@property BOOL copyMoving;
@property WBFileDecision *fileDecision;
@property(copy) dispatch_block_t cancelTransferDecision;
-(void)showTransferConflict:(NSArray<NSDictionary *> *)cards alternative:(NSString *)name recoveryDetail:(NSString *)detail allowSkipAll:(BOOL)allowSkipAll completion:(void (^)(NSInteger))answer;
-(void)showTransferRetry:(NSURL *)url reason:(NSString *)reason openers:(NSString *)openers allowSkip:(BOOL)allowSkip busy:(BOOL)busy completion:(void (^)(NSInteger))answer;
@property NSPopover *propertiesPopover;
@property BOOL deleteBusy,fileDecisionIsConfirmation;
@property NSPoint deleteAnchor;
-(void)closeFileDecision;
-(void)showFileIssue:(NSString *)title detail:(NSString *)detail;
-(BOOL)prepareDeletionOfURLs:(NSArray<NSURL *> *)rawURLs permanent:(BOOL)permanent anchor:(NSPoint)anchor;
-(void)showPermanentConfirmation:(NSArray<NSDictionary *> *)records noTrash:(BOOL)noTrash;
-(void)runDeletion:(NSArray<NSDictionary *> *)records permanent:(BOOL)permanent;
-(void)refreshCopiedItems:(NSArray<NSURL *> *)urls;
-(void)cutSelectedFiles;
-(void)trashSelectedFiles:(id)sender;
-(void)showSelectedProperties:(id)sender;
-(void)contextOpen:(id)sender;
-(void)contextOpenWith:(id)sender;
-(NSDictionary *)contextOpenEntry;
-(void)queueFileJob:(NSArray<NSURL *> *)src into:(NSURL *)dir moving:(BOOL)moving clipboard:(NSInteger)generation;
-(void)queueCopies:(NSArray<NSURL *> *)src into:(NSURL *)dir;
@property BOOL externalDropPending;
-(BOOL)canBeginExternalListerDrop;
-(NSDragOperation)listerDropOperation:(id<NSDraggingInfo>)info into:(NSURL *)dst;
-(BOOL)acceptListerDrop:(id<NSDraggingInfo>)info into:(NSURL *)dst;
-(BOOL)saveBrowserPage:(NSURL *)url into:(NSURL *)dst;
-(BOOL)queueStagedListerCopies:(NSArray<NSURL *> *)src into:(NSURL *)dir stage:(WBExternalDropStage *)stage;
-(NSArray<NSURL *> *)selectedFileURLs;
-(NSURL *)copyTargetForRow:(NSInteger)row operation:(NSTableViewDropOperation *)operation;
-(NSURL *)copyTargetForNameDrag:(id<NSDraggingInfo>)drag row:(NSInteger *)row;
-(void)buildIn:(NSView *)desktop frame:(NSRect)initial;
-(void)close:(id)sender;
-(void)navigate:(NSURL *)u remember:(BOOL)remember completion:(void (^)(BOOL))done;
-(void)smokeAt:(NSURL *)u;
-(void)reload:(id)sender;
-(void)chooseWork:(id)sender;
-(void)goBack:(id)sender;
-(void)goForward:(id)sender;
-(void)goUp:(id)sender;
-(void)focusPath:(id)sender;
-(void)submitPath:(id)sender;
-(NSString *)copyablePath;
@property NSMutableDictionary<NSString *,NSDictionary *> *sizes;
@property NSMutableDictionary<NSString *,NSOperation *> *sizeJobs;
@property NSUInteger pathRevision;
@property WorkTable *table;
@property BOOL fittingListColumns;
@property WBToolbarHoverButton *folderTreeButton;
@property WBFolderTree *folderTree;
@property WBFolderTreeDivider *folderTreeDivider;
@property CGFloat folderTreeWidth;
@property BOOL layingOutFolderTree;
-(void)toggleListerFolderTree:(id)sender;
@property NSFont *listNameFont,*listFolderFont,*listMetadataFont;
-(void)applyListerTextStyle;
@property NSTextField *caption,*status;
@property WBPathField *pathView;
@property WBPathCrumbOverlay *pathCrumbs;
@property NSColor *pathInk;
@property BOOL pathEditing;
-(void)refreshPathBreadcrumbs;
-(void)resetPathPresentation;
@property NSButton *roleButton;
@property WBActionButton *cloneButton;
@property NSScrollView *driveStrip;
@property WBActionButton *driveOverflowButton;
@property NSMenu *driveOverflowMenu;
@property NSUInteger firstHiddenDrive;
@property NSButton *roleCopyButton,*roleMoveButton;
@property WBToolbarHoverButton *folderCreateButton;
@property BOOL newFolderBusy;
@property BOOL shortcutRenameBusy;
-(BOOL)canRenameSelection;
-(void)renameSelected:(id)sender;
-(void)moveClipboardHere:(id)sender;
-(void)duplicateSelected:(id)sender;
-(void)queueFileJob:(NSArray<NSURL *> *)src targets:(NSArray<NSURL *> *)dirs moving:(BOOL)moving clipboard:(NSInteger)generation duplicating:(BOOL)duplicating;
@property WBInlineFolderEditor *inlineNewFolderEditor;
-(void)closeNewFolderEditor;
-(void)submitInlineNewFolder:(NSString *)entry;
-(void)layoutNewFolderEditor;
-(BOOL)canCreateNewFolder;
-(void)clearListerTooltipViews;
-(void)showNewFolderPrompt:(id)sender;
@property NSArray<NSDictionary *> *shareShortcuts;
@property(nonatomic) BOOL targetRole;
@property BOOL sortDescending;
@property(copy) void (^roleDidToggle)(BOOL target);
@property(copy) void (^requestTransfer)(BOOL moving);
-(void)queueFileJob:(NSArray<NSURL *> *)src targets:(NSArray<NSURL *> *)dirs moving:(BOOL)moving clipboard:(NSInteger)generation;
-(NSURL *)stepPreview:(NSInteger)direction;
@property NSString *sortKey;
-(void)updateDriveStrip:(NSArray<NSDictionary *> *)shares;
@property DrawerGrip *titleGrip;
@property BOOL listerAppearanceActive;
-(void)setActiveAppearance:(BOOL)active;
-(void)updateRoleAppearance;
@property NSButton *backButton,*upButton;
@property NSMutableArray<WBListerVisit *> *history,*forwardHistory;
@property WBPassiveHint *targetHint;
-(void)showMissingTargetHint;
-(void)navigate:(NSURL *)u remember:(BOOL)remember restoring:(WBListerVisit *)visit completion:(void (^)(BOOL))done;
@property NSURL *directory,*testOpened;
@property(nonatomic) NSArray<NSDictionary *> *items;
@property NSUInteger revision;
@property BOOL loading, smoke, fileSummaryUnavailable;
@property NSString *findText;
@property NSTextField *patternField;
@property NSButton *patternClear;
@property NSSet<NSString *> *patternSelectedPaths;
-(void)focusPattern:(id)sender;
-(void)submitPattern:(id)sender;
-(void)clearPatternFromControl:(id)sender;
@property NSIndexSet *findRows;
@property NSInteger primaryFindRow;
@property NSUInteger currentFolderCount,currentVolumeCount;
-(void)updateFileSummary;
-(BOOL)handleFindKey:(NSEvent *)e;
-(void)applyFind:(NSString *)q;
-(void)clearFind;
@end
@implementation Desk
@synthesize targetRole=_targetRole;
@synthesize items=_items;
#import "ListerSizing.inc"
#import "IconListerDesk.inc"
#import "ListerShortcutDesk.inc"
#import "WorkbenchSMBBrowserDesk.inc"
#import "ListerFolderTreeDesk.inc"
-(NSURL *)work {
    NSString *p=[NSUserDefaults.standardUserDefaults stringForKey:@"WorkFolder"];
    return [NSURL fileURLWithPath:p.length?p:NSHomeDirectory() isDirectory:YES];
}
-(NSButton *)button:(NSString *)name action:(SEL)action frame:(NSRect)f parent:(NSView *)parent mask:(NSAutoresizingMaskOptions)mask {
    NSButton *b=[NSButton buttonWithTitle:name target:self action:action];
    b.frame=f; b.autoresizingMask=mask; b.bezelStyle=NSBezelStyleRounded;
    b.font=[NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    [parent addSubview:b]; return b;
}
-(NSButton *)navigationButton:(NSString *)title action:(SEL)action frame:(NSRect)frame parent:(NSView *)parent {
    WBHoverNavigationButton *button=[[WBHoverNavigationButton alloc] initWithFrame:frame];
    button.title=title; button.target=self; button.action=action; button.enabled=NO;
    button.autoresizingMask=NSViewMinYMargin;
    [button registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    [parent addSubview:button]; return button;
}
-(void)cancelSizes {
    for(NSOperation *op in self.sizeJobs.allValues) [op cancel];
    [self.sizeJobs removeAllObjects]; [self.sizes removeAllObjects];
}
-(void)updateRoleAppearance {
    BOOL active=self.listerAppearanceActive;
    WBThemeRole background=self.targetRole?
        (active?WBThemeTargetTitle:WBThemeTargetTitleInactive):
        (active?WBThemeTitle:WBThemeInactiveTitle);
    if(self.titleGrip)wbThemePaint(self.titleGrip,wbThemeColor(background),NO);
    self.roleButton.title=self.targetRole?DL(@"ui.target"):DL(@"ui.source");
    self.roleButton.contentTintColor=self.targetRole?wbThemeColor(WBThemeSourceRole):NSColor.whiteColor;
    self.cloneButton.contentTintColor=self.roleButton.contentTintColor;
    [self.roleButton setAccessibilityLabel:self.roleButton.title];
}
-(void)setActiveAppearance:(BOOL)active {
    self.listerAppearanceActive=active;
    [self updateRoleAppearance];
}
-(void)setTargetRole:(BOOL)targetRole {
    if(_targetRole!=targetRole){++self.compareEpoch; [self applyCompareMarks:nil];}
    _targetRole=targetRole;
    self.compareButton.enabled=!targetRole && !self.compareBusy;
    [self updateRoleAppearance];
}
-(void)toggleRole:(id)sender {
    self.targetRole=!self.targetRole;
    if(self.roleDidToggle)self.roleDidToggle(self.targetRole);
}
-(void)openDriveShortcut:(NSButton *)sender {
    NSURL *url=sender.tag<0?computerURL():[NSURL fileURLWithPath:sender.identifier isDirectory:YES];
    [(WBActionButton *)sender clearHover];
    [self navigate:url remember:YES completion:nil];
}
-(void)updateDriveStrip:(NSArray<NSDictionary *> *)shares {
    self.shareShortcuts=shares;
    [self.folderTree reloadVolumes];
    CGFloat width=NSWidth(self.driveStrip.contentView.bounds);
    SidebarSurface *doc=[[SidebarSurface alloc] initWithFrame:NSMakeRect(0,0,width,36*wbToolScale)];
    NSMutableArray *ordered=[NSMutableArray arrayWithObject:@{@"name":computerName()}];
    [ordered addObjectsFromArray:shares?:@[]];
    [ordered enumerateObjectsUsingBlock:^(NSDictionary *row,NSUInteger i,BOOL *stop){
        WBDriveSpringButton *b=[[WBDriveSpringButton alloc] initWithFrame:NSZeroRect];
        b.title=@""; b.target=self; b.action=@selector(openDriveShortcut:);
        b.springURL=i?row[@"url"]:computerURL();
        [doc addSubview:b];
        b.bezelStyle=NSBezelStyleRegularSquare; b.imagePosition=NSImageOnly;
        b.image=[[NSImage imageWithSystemSymbolName:i?@"externaldrive.connected.to.line.below.fill":@"apple.logo" accessibilityDescription:nil]
                 imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:16*wbToolScale weight:NSFontWeightMedium]];
        wbSetListerHint(b,self.pane,row[@"name"],wbListerDriveHintsKey); b.tag=i?0:-1; b.identifier=[row[@"url"] path];
    }];
    for(WBActionButton *old in self.driveStrip.documentView.subviews) if([old isKindOfClass:WBActionButton.class])[old clearHover];
    self.driveStrip.documentView=doc; self.driveOverflowMenu=nil; [self fitDriveStrip:nil];
}
-(void)layoutTransferTools:(NSNotification *)note {
    CGFloat width=NSWidth(self.pane.bounds),start=12+4*41*wbToolScale;
    CGFloat toolH=36*wbToolScale, gap=3;
    CGFloat button=MIN(toolH,MAX(22,floor((width-start-7-5*gap-27)/5)));
    NSArray<NSButton *> *actions=@[self.roleCopyButton,self.roleMoveButton,self.viewModeButton,self.folderCreateButton,self.compareButton];
    for(NSUInteger i=0;i<actions.count;i++){
        NSRect f=actions[i].frame;
        f.origin.x=start+i*(button+gap); f.size.width=button; actions[i].frame=f;
    }
    NSRect f=self.driveStrip.frame;
    f.origin.x=start+5*(button+gap); f.size.width=MAX(1,width-7-f.origin.x); self.driveStrip.frame=f;
}
-(void)openOverflowDrive:(NSMenuItem *)item {
    NSURL *url=item.representedObject;
    if(url)[self navigate:url remember:YES completion:nil];
}
-(void)showDriveOverflow:(WBActionButton *)button {
    [button clearHover];
    [self.driveOverflowMenu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,NSMinY(button.bounds)) inView:button];
}
-(void)fitDriveStrip:(id)sender {
    NSView *doc=self.driveStrip.documentView;
    if(!doc)return;
    NSClipView *clip=self.driveStrip.contentView;
    const CGFloat width=NSWidth(clip.bounds), height=NSHeight(clip.bounds), step=38*wbToolScale;
    const CGFloat inset=2*wbToolScale, overflowWidth=MIN(height,MAX(24,floor(width)));
    [doc setFrameSize:NSMakeSize(width,height)];
    [clip setBoundsOrigin:NSZeroPoint];
    NSUInteger count=doc.subviews.count, shown=count;
    // Leave room for complete icon targets only. An explicit menu replaces
    // the overlay-scroller nub and also works on mice without horizontal scroll.
    if(count>1 && width<step*count)
        shown=(NSUInteger)MAX(0,floor((width-overflowWidth-inset)/step));
    NSUInteger slot=0;
    for(WBDriveSpringButton *button in doc.subviews){
        BOOL visible=(slot<shown);
        if(!visible && !button.hidden)[button clearHover];
        button.hidden=!visible;
        // With only the system drive, make that one target compact rather than clipping it.
        CGFloat buttonW=count==1?MIN(height,MAX(0,width-inset-1)):height;
        button.frame=visible?NSMakeRect(MAX(0,width-inset-buttonW-step*slot),.5,buttonW,MAX(0,height-1)):NSZeroRect;
        slot++;
    }
    BOOL hasOverflow=shown<count;
    if(self.driveOverflowButton.hidden!=!hasOverflow)[self.driveOverflowButton clearHover];
    self.driveOverflowButton.hidden=!hasOverflow;
    if(!hasOverflow){self.driveOverflowMenu=nil;return;}
    NSRect strip=self.driveStrip.frame;
    CGFloat menuX=MAX(0,width-shown*step-overflowWidth-inset);
    self.driveOverflowButton.frame=NSMakeRect(NSMinX(strip)+menuX,NSMinY(strip),overflowWidth,NSHeight(strip));
    if(self.driveOverflowMenu && self.firstHiddenDrive==shown)return;
    self.firstHiddenDrive=shown;
    NSMenu *menu=[[NSMenu alloc] initWithTitle:DL(@"ui.lister_drive_menu")];
    menu.autoenablesItems=NO;
    for(NSUInteger i=shown;i<count;i++){
        NSDictionary *share=i?self.shareShortcuts[i-1]:nil;
        NSURL *url=i?share[@"url"]:computerURL();
        if(!url)continue;
        NSString *title=i?share[@"name"]:computerName();
        NSMenuItem *item=[menu addItemWithTitle:title?:url.lastPathComponent action:@selector(openOverflowDrive:) keyEquivalent:@""];
        item.target=self; item.representedObject=url;
    }
    self.driveOverflowMenu=menu;
}
-(void)close:(id)sender { if(!self.pane.superview)return; if(self.externalDropPending){NSBeep();return;} if(self.requestGroupClose && self.requestGroupClose())return; if(self.transferJob){ NSBeep();return; } [self.listerSizePopover close]; wbGroupUnlink(self.pane); [self leaveSMBNetwork]; wbClosePreviewForTable(self.table); [self closeNewFolderEditor]; [self stopFolderWatch]; [self.propertiesPopover close]; [self closeFileDecision]; ++self.revision; ++self.listRevision; ++self.pathRevision; [self cancelSizes]; [self.pane removeFromSuperview]; if(self.onClose) self.onClose(); }
-(void)buildIn:(NSView *)desktop frame:(NSRect)initial {
    self.history=[NSMutableArray array]; self.forwardHistory=[NSMutableArray array]; self.deletedPending=[NSMutableSet set]; self.items=@[]; self.sizes=[NSMutableDictionary dictionary]; self.sizeJobs=[NSMutableDictionary dictionary];
    NSInteger fw=NSWidth(initial),fh=NSHeight(initial);
    NSColor *ink=wbThemeColor(WBThemeInk), *paper=wbThemeColor(WBThemePath);
    DrawerPane *frame=[[DrawerPane alloc] initWithFrame:initial];
    self.pane=frame;
    frame.layer.shadowOpacity=0.25; frame.layer.shadowRadius=7; frame.layer.shadowOffset=CGSizeMake(2,-3);
    wbThemePaint(frame,wbThemeColor(WBThemeChrome),YES); [desktop addSubview:frame];
    DrawerGrip *stripe=[[DrawerGrip alloc] initWithFrame:NSMakeRect(2,fh-34,fw-4,32)];
    stripe.autoresizingMask=NSViewWidthSizable|NSViewMinYMargin; [frame addSubview:stripe];
    stripe.pane=frame; self.titleGrip=stripe;
    self.caption=label(DL(@"ui.work"),15,NSFontWeightBold,NSColor.whiteColor,NSMakeRect(34,7,fw-44,20));
    CloseGadget *close=[[CloseGadget alloc] initWithFrame:NSMakeRect(4,4,24,24)]; close.title=@"×"; close.target=self; close.action=@selector(close:); close.bordered=NO; [stripe addSubview:close];
    close.contentTintColor=NSColor.whiteColor; wbSetListerHint(close,self.pane,DL(@"ui.close_lister"),wbListerActionHintsKey); close.font=[NSFont boldSystemFontOfSize:20];
    self.folderTreeButton=actionButton(@"",self,@selector(toggleListerFolderTree:),NSMakeRect(29,4,24,24),stripe,NSViewMaxXMargin);
    self.folderTreeButton.bordered=NO;
    [self.folderTreeButton setButtonType:NSButtonTypeToggle];
    wbMakeListerIcon(self.folderTreeButton,@"sidebar.left",@"≡");
    self.folderTreeButton.contentTintColor=NSColor.whiteColor;
    [self.folderTreeButton setAccessibilityLabel:DL(@"tree.toggle")];
    wbSetListerHint(self.folderTreeButton,self.pane,DL(@"tree.toggle"),wbListerActionHintsKey);
    NSTextField *divider=label(@"│",12,NSFontWeightRegular,[NSColor.whiteColor colorWithAlphaComponent:.33],NSMakeRect(54,8,7,18));
    [divider setAccessibilityElement:NO]; [stripe addSubview:divider];
    self.caption.frame=NSMakeRect(64,7,fw-198,20);
    self.caption.lineBreakMode=NSLineBreakByTruncatingMiddle;
    self.caption.autoresizingMask=NSViewWidthSizable; [stripe addSubview:self.caption];
    self.roleButton=actionButton(DL(@"ui.source"),self,@selector(toggleRole:),NSMakeRect(fw-96,2,86,28),stripe,NSViewMinXMargin);
    self.roleButton.bordered=NO; self.roleButton.font=[NSFont boldSystemFontOfSize:12];
    wbSetListerHint((WBToolbarHoverButton *)self.roleButton,self.pane,DL(@"ui.switch_lister_role_source_target"),wbListerActionHintsKey);
    self.cloneButton=actionButton(@"",self,@selector(cloneHere:),NSMakeRect(fw-130,2,30,28),stripe,NSViewMinXMargin);
    self.cloneButton.bezelStyle=NSBezelStyleRegularSquare; self.cloneButton.bordered=NO;
    self.cloneButton.secondaryAction=@selector(cloneParent:);
    wbMakeListerIcon(self.cloneButton,@"plus.rectangle.on.rectangle",@"⊞");
    wbSetListerHint(self.cloneButton,self.pane,DL(@"ui.clone_lister_hint"),wbListerActionHintsKey);
    [self updateRoleAppearance];

    DrawerGrip *resize=[[DrawerGrip alloc] initWithFrame:NSMakeRect(fw-19,1,18,18)];
    resize.pane=frame; resize.resizing=YES; resize.autoresizingMask=NSViewMinXMargin;
    resize.toolTip=DL(@"ui.drag_to_resize"); [frame addSubview:resize];
    [resize addSubview:label(@"◢",12,NSFontWeightMedium,wbThemeColor(WBThemeAccent),NSMakeRect(1,0,17,17))];
    CGFloat toolH=36*wbToolScale, toolY=fh-42-toolH, toolStep=41*wbToolScale;
    self.backButton=[self navigationButton:@"‹" action:@selector(goBack:) frame:NSMakeRect(7,toolY,toolH,toolH) parent:frame];
    self.upButton=[self navigationButton:@"↑" action:@selector(goUp:) frame:NSMakeRect(7+toolStep,toolY,toolH,toolH) parent:frame];
    WBActionButton *refresh=actionButton(@"↻",self,@selector(reload:),NSMakeRect(7+2*toolStep,toolY,toolH,toolH),frame,NSViewMinYMargin);
    WBTrashButton *trash=[[WBTrashButton alloc] initWithFrame:NSMakeRect(7+3*toolStep,toolY,toolH,toolH)];
    trash.target=self; trash.action=@selector(trashSelectedFiles:);
    trash.autoresizingMask=NSViewMinYMargin; trash.bezelStyle=NSBezelStyleRounded;
    trash.font=[NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    [trash registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    __weak Desk *dropDesk=self;
    trash.deleteDroppedFiles=^BOOL(NSArray<NSURL *> *urls,NSPoint location){
        Desk *owner=dropDesk;
        if(!owner)return NO;
        NSPoint anchor=[owner.pane convertPoint:location fromView:nil];
        BOOL queued=[owner prepareDeletionOfURLs:urls permanent:NO anchor:anchor];
        if(queued){
            if([owner.window isKindOfClass:WBWindow.class]){
                WBWindow *window=(WBWindow *)owner.window;
                if(window.clickedPane)window.clickedPane(owner.pane);
            }
            [owner.window makeFirstResponder:owner.table];
        }
        return queued;
    };
    [frame addSubview:trash];
    trash.secondaryAction=@selector(deletePermanently:);
    trash.title=@""; trash.contentTintColor=wbThemeColor(WBThemeInk); trash.image=wbJollyRoger(); trash.imagePosition=NSImageOnly; trash.imageScaling=NSImageScaleNone;
    CGFloat transferX=12+4*toolStep, buttonWidth=toolH;
    WBActionButton *copy=actionButton(@"",self,@selector(copyFromRole:),NSMakeRect(transferX,toolY,buttonWidth,toolH),frame,NSViewMinYMargin);
    WBActionButton *move=actionButton(@"",self,@selector(moveFromRole:),NSMakeRect(transferX+buttonWidth+3,toolY,buttonWidth,toolH),frame,NSViewMinYMargin);
    self.viewModeButton=actionButton(@"",self,@selector(cycleListingMode:),NSMakeRect(transferX+2*(buttonWidth+3),toolY,buttonWidth,toolH),frame,NSViewMinYMargin);
    WBActionButton *newFolder=actionButton(@"",self,@selector(showNewFolderPrompt:),NSMakeRect(transferX+3*(buttonWidth+3),toolY,buttonWidth,toolH),frame,NSViewMinYMargin);
    self.compareButton=actionButton(@"",self,@selector(compareFromButton:),NSMakeRect(transferX+4*(buttonWidth+3),toolY,buttonWidth,toolH),frame,NSViewMinYMargin);
    self.compareButton.bezelStyle=NSBezelStyleRegularSquare; self.compareButton.enabled=!self.targetRole;
    wbMakeListerIcon(self.compareButton,@"rectangle.split.2x1",@"≠");
    wbSetListerHint(self.compareButton,self.pane,DL(@"compare.button"),wbListerActionHintsKey);
    self.roleCopyButton=copy; self.roleMoveButton=move; self.folderCreateButton=newFolder;
    self.viewModeButton.secondaryAction=@selector(showListerSizePopover:);
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(listerSizePreferenceDidChange:)
        name:wbListerSizePreferenceNotification object:nil];
    newFolder.enabled=NO;
    copy.bezelStyle=move.bezelStyle=newFolder.bezelStyle=self.viewModeButton.bezelStyle=NSBezelStyleRegularSquare;
    [self updateViewButton];
    wbMakeListerIcon(copy,@"doc.on.doc",@"▣");
    wbMakeListerIcon(move,@"arrow.right.square",@"→");
    wbMakeListerIcon(newFolder,@"folder.badge.plus",@"+");
    wbSetListerHint(copy,self.pane,DL(@"ui.copy_selection_to_target_listers"),wbListerActionHintsKey);
    wbSetListerHint(move,self.pane,DL(@"ui.move_selection_to_one_target_lister"),wbListerActionHintsKey);
    wbSetListerHint(newFolder,self.pane,DL(@"ui.new_folder"),wbListerActionHintsKey);
    self.driveStrip=[[NSScrollView alloc] initWithFrame:NSMakeRect(transferX+5*(buttonWidth+3),toolY,MAX(1,fw-7-(transferX+5*(buttonWidth+3))),toolH)];
    self.driveStrip.autoresizingMask=NSViewWidthSizable|NSViewMinYMargin;
    self.driveStrip.drawsBackground=NO; self.driveStrip.horizontalScrollElasticity=NSScrollElasticityNone;
    self.driveStrip.hasHorizontalScroller=NO; self.driveStrip.hasVerticalScroller=NO;
    self.driveStrip.postsFrameChangedNotifications=YES;
    [frame addSubview:self.driveStrip];
    self.driveOverflowButton=actionButton(@"",self,@selector(showDriveOverflow:),NSZeroRect,frame,NSViewMinYMargin);
    self.driveOverflowButton.hidden=YES;
    self.driveOverflowButton.bezelStyle=NSBezelStyleRegularSquare;
    wbMakeListerIcon(self.driveOverflowButton,@"chevron.down",@"⌄");
    wbSetListerHint(self.driveOverflowButton,self.pane,DL(@"ui.lister_drive_menu"),wbListerDriveHintsKey);
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(fitDriveStrip:) name:NSViewFrameDidChangeNotification object:self.driveStrip];
    frame.postsFrameChangedNotifications=YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(layoutTransferTools:) name:NSViewFrameDidChangeNotification object:frame];
    [self layoutTransferTools:nil];
    NSArray *tips=@[DL(@"ui.back"),DL(@"ui.up"),DL(@"ui.refresh"),DL(@"ui.left_click_move_to_trash_right_click_delete_permanently")];
    NSArray *buttons=@[self.backButton,self.upButton,refresh,trash];
    [buttons enumerateObjectsUsingBlock:^(WBToolbarHoverButton *button, NSUInteger i, BOOL *stop){
        button.bezelStyle=NSBezelStyleRegularSquare;
        wbSetListerHint(button,self.pane,tips[i],wbListerActionHintsKey);
        button.font=[NSFont boldSystemFontOfSize:(i==0?24:19)*wbToolScale];
    }];
    NSView *crumb=[[NSView alloc] initWithFrame:NSMakeRect(7,toolY-32,fw-14,28)];
    crumb.autoresizingMask=NSViewWidthSizable|NSViewMinYMargin; wbThemePaint(crumb,paper,YES); [frame addSubview:crumb];
    self.pathView=[[WBPathField alloc] initWithFrame:NSMakeRect(7,4,fw-24,20)];
    self.pathView.editable=YES; self.pathView.selectable=YES; self.pathView.bordered=NO; self.pathView.drawsBackground=NO;
    self.pathView.font=[NSFont systemFontOfSize:13 weight:NSFontWeightMedium]; self.pathView.textColor=ink;
    self.pathView.target=self; self.pathView.action=@selector(submitPath:); self.pathView.cell.sendsActionOnEndEditing=NO;
    [self.pathView setAccessibilityLabel:DL(@"ui.folder_path")]; self.pathView.placeholderString=DL(@"ui.paste_a_path_and_press_return");
    self.pathInk=ink; self.pathView.delegate=self;
    self.pathView.autoresizingMask=NSViewWidthSizable; [crumb addSubview:self.pathView];
    self.pathCrumbs=[[WBPathCrumbOverlay alloc] initWithFrame:crumb.bounds];
    self.pathCrumbs.autoresizingMask=NSViewWidthSizable; [crumb addSubview:self.pathCrumbs];
    __weak Desk *pathOwner=self;
    self.pathView.revealPathEditor=^{ [pathOwner revealPathEditor]; };
    crumb.postsFrameChangedNotifications=YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(pathRowResized:) name:NSViewFrameDidChangeNotification object:crumb];

    NSScrollView *list=[[NSScrollView alloc] initWithFrame:NSMakeRect(7,49,fw-14,toolY-86)];
    list.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    list.hasVerticalScroller=YES; list.autohidesScrollers=YES; list.borderType=NSBezelBorder;
    self.table=[[WorkTable alloc] initWithFrame:list.contentView.bounds]; self.table.headerView=[[NSTableHeaderView alloc] initWithFrame:NSMakeRect(0,0,fw-16,22)];
    [self applyListerTextStyle];
    BOOL classicTheme=!wbThemeCurrentChoice||[wbThemeCurrentChoice isEqualToString:@"system"];
    self.table.usesAlternatingRowBackgroundColors=classicTheme;
    if(!classicTheme)self.table.backgroundColor=wbThemeColor(WBThemePath);
    self.table.allowsColumnResizing=NO;
    self.table.columnAutoresizingStyle=NSTableViewNoColumnAutoresizing;
    NSTableColumn *col=[[NSTableColumn alloc] initWithIdentifier:@"name"]; col.title=DL(@"ui.name");
    NSTableColumn *date=[[NSTableColumn alloc] initWithIdentifier:@"date"]; date.title=DL(@"ui.date_modified");
    NSTableColumn *size=[[NSTableColumn alloc] initWithIdentifier:@"size"]; size.title=DL(@"ui.size");
    for(NSTableColumn *column in @[col,date,size]){
        column.minWidth=1; column.maxWidth=10000;
        column.resizingMask=NSTableColumnNoResizing;
        [self.table addTableColumn:column];
    }
    self.table.dataSource=self; self.table.delegate=self; self.table.target=self; self.table.doubleAction=@selector(openDouble:);
    __weak Desk *weakSelf=self;
    self.table.activate=^{ [weakSelf openCurrent:nil]; };
    self.table.findKey=^BOOL(NSEvent *e){ return [weakSelf handleFindKey:e]; };
    self.table.previewFiles=^NSArray<NSURL *> *{ return [weakSelf selectedFileURLs]; };
    self.table.stepPreview=^NSURL *(NSInteger direction){return [weakSelf stepPreview:direction];};
    self.primaryFindRow=-1;
    self.table.allowsMultipleSelection=YES;
    self.table.copyFiles=^{ [weakSelf copySelectedFiles]; };
    self.table.pasteFiles=^{ [weakSelf pasteSelectedFiles]; };
    self.table.cutFiles=^{ [weakSelf cutSelectedFiles]; };
    self.table.listerNameAtRow=^NSString *(NSInteger row){
        Desk *desk=weakSelf; return row>=0 && row<(NSInteger)desk.items.count?desk.items[row][@"name"]:nil;
    };
    self.table.listerNameFontAtRow=^NSFont *(NSInteger row){
        Desk *desk=weakSelf;
        if(row<0 || row>=(NSInteger)desk.items.count)return nil;
        return [desk.items[row][@"folder"] boolValue]?desk.listFolderFont:desk.listNameFont;
    };
    self.table.dragFolderAtRow=^NSURL *(NSInteger row){
        Desk *desk=weakSelf;
        if(row<0 || row>=(NSInteger)desk.items.count || !desk.listLoaded)return nil;
        NSDictionary *entry=desk.items[row]; NSURL *url=entry[@"url"];
        if(!url.isFileURL || ![entry[@"folder"] boolValue] || [entry[@"package"] boolValue] ||
            [desk.deletedPending containsObject:url.path] || wbSameListerURL(url,desk.directory))return nil;
        return url;
    };
    self.table.revealDragFolder=^(NSURL *folder){ [weakSelf navigate:folder remember:YES completion:nil]; };
    NSMenu *ctx=[[NSMenu alloc] initWithTitle:@"Pliki"]; ctx.autoenablesItems=YES;
    for(NSArray *pair in @[@[DL(@"ui.open"),@"contextOpen:"],@[DL(@"ui.open_with"),@"contextOpenWith:"],@[DL(@"keys.rename"),@"renameSelected:"],@[DL(@"ui.copy"),@"contextCopy:"],@[DL(@"ui.cut"),@"contextCut:"],@[DL(@"ui.paste"),@"contextPaste:"],@[DL(@"ui.delete"),@"trashSelectedFiles:"],@[DL(@"ui.get_info"),@"showSelectedProperties:"]]){
        NSMenuItem *item=[ctx addItemWithTitle:pair[0] action:NSSelectorFromString(pair[1]) keyEquivalent:@""];
        item.target=self;
    }
    self.table.menu=ctx;
    [self.table registerForDraggedTypes:wbListerDropTypes()];
    [self.table setDraggingSourceOperationMask:NSDragOperationCopy forLocal:YES];
    [self.table setDraggingSourceOperationMask:NSDragOperationCopy forLocal:NO];
    list.documentView=self.table; [frame addSubview:list];
    list.contentView.postsFrameChangedNotifications=YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(fitListColumns:) name:NSViewFrameDidChangeNotification object:list.contentView];
    [self fitListColumns:nil];
    list.contentView.postsBoundsChangedNotifications=YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(visibleRowsChanged:) name:NSViewBoundsDidChangeNotification object:list.contentView];
    self.status=label(@"",12,NSFontWeightRegular,ink,NSMakeRect(10,14,fw-42,20));
    self.status.autoresizingMask=NSViewNotSizable; [frame addSubview:self.status];
    [self buildPatternControlsIn:frame];
    CGFloat edge=5,corner=12;
    for(NSUInteger i=0;i<8;i++){
        NSRect r; NSUInteger a; DrawerEdge which;
        switch(i){
            case 0:r=NSMakeRect(0,corner,edge,fh-2*corner);a=NSViewHeightSizable|NSViewMaxXMargin;which=EdgeLeft;break;
            case 1:r=NSMakeRect(fw-edge,corner,edge,fh-2*corner);a=NSViewHeightSizable|NSViewMinXMargin;which=EdgeRight;break;
            case 2:r=NSMakeRect(corner,0,fw-2*corner,edge);a=NSViewWidthSizable|NSViewMaxYMargin;which=EdgeBottom;break;
            case 3:r=NSMakeRect(corner,fh-edge,fw-2*corner,edge);a=NSViewWidthSizable|NSViewMinYMargin;which=EdgeTop;break;
            case 4:r=NSMakeRect(0,0,corner,corner);a=NSViewMaxXMargin|NSViewMaxYMargin;which=EdgeLeft|EdgeBottom;break;
            case 5:r=NSMakeRect(fw-corner,0,corner,corner);a=NSViewMinXMargin|NSViewMaxYMargin;which=EdgeRight|EdgeBottom;break;
            case 6:r=NSMakeRect(0,fh-corner,corner,corner);a=NSViewMaxXMargin|NSViewMinYMargin;which=EdgeLeft|EdgeTop;break;
            default:r=NSMakeRect(fw-corner,fh-corner,corner,corner);a=NSViewMinXMargin|NSViewMinYMargin;which=EdgeRight|EdgeTop;break;
        }
        EdgeGrip *grip=[[EdgeGrip alloc] initWithFrame:r];grip.pane=frame;grip.edges=which;grip.autoresizingMask=a;[frame addSubview:grip];
    }

}
#import "PathBreadcrumb111.inc"
-(void)pathRowResized:(NSNotification *)note { [self layoutNewFolderEditor]; [self refreshPathBreadcrumbs]; }
-(void)focusPath:(id)sender {
    [self closeNewFolderEditor];
    [self revealPathEditor];
    [self.pathView selectText:nil];
    NSText *editor=self.pathView.currentEditor;
    [editor setSelectedRange:NSMakeRange(0,editor.string.length)];
    if([self.window isKindOfClass:WBWindow.class])[(WBWindow *)self.window setPathFieldForCopy:(WBPathField *)self.pathView];
}
-(NSString *)copyablePath {
    NSInteger row=self.table.selectedRow;
    NSURL *url=row>=0 && row<(NSInteger)self.items.count?self.items[row][@"url"]:self.directory;
    return url.isFileURL?url.path:nil;
}
-(void)submitPath:(id)sender {
    NSString *p=[(self.pathView.currentEditor.string?:self.pathView.stringValue) stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet];
    NSURL *u=nil;
    if(wbIsNetworkBrowseURL(self.directory) &&
       !([p hasPrefix:@"file://"] || [p hasPrefix:@"/"] || [p hasPrefix:@"~/"] || [p isEqualToString:@"~"])){
        u=wbCheckedSMBAddress(p);
        if(!u){ [self setSMBStatus:DL(@"smb.invalid_address") detail:nil]; return; }
        [self.window makeFirstResponder:self.table];
        [self resetPathPresentation];
        [self openFinderForSMBAddress:u];
        return;
    }
    if([p hasPrefix:@"file://"]){ u=[NSURL URLWithString:p]; if(!u.isFileURL)u=nil; }
    else if([p hasPrefix:@"/"] || [p hasPrefix:@"~/"] || [p isEqualToString:@"~"])
        u=[NSURL fileURLWithPath:p.stringByExpandingTildeInPath];
    if(!u){self.status.stringValue=DL(@"ui.enter_a_local_path_e_g_volumes_archive");return;}
    u=u.URLByStandardizingPath;
    NSUInteger ticket=++self.pathRevision;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        BOOL folder=NO; BOOL exists=[NSFileManager.defaultManager fileExistsAtPath:u.path isDirectory:&folder];
        dispatch_async(dispatch_get_main_queue(), ^{
            if(ticket!=self.pathRevision || !self.pane.superview)return;
            if(!exists){self.status.stringValue=DL(@"ui.this_path_wasn_t_found");return;}
            [self.window makeFirstResponder:self.table];
            NSURL *dir=folder?u:u.URLByDeletingLastPathComponent;
            [self navigate:dir remember:YES completion:^(BOOL ok){
                if(ok && !folder) {
                    NSUInteger i=[self.items indexOfObjectPassingTest:^BOOL(NSDictionary *item,NSUInteger idx,BOOL *stop){return [item[@"name"] isEqualToString:u.lastPathComponent];}];
                    if(i!=NSNotFound){[self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:i] byExtendingSelection:NO];[self.table scrollRowToVisible:i];}
                }
            }];
        });
    });
}
-(void)applyListerTextStyle {
    NSString *family=wbListerFontFamily(NSUserDefaults.standardUserDefaults);
    CGFloat pt=wbListerFontSize(NSUserDefaults.standardUserDefaults);
    NSFont *regular=wbListerFont(family,pt,NO),*folder=wbListerFont(family,pt,YES),
           *metadata=wbListerFont(family,pt-1,NO);
    if([self.listNameFont isEqual:regular] && [self.listFolderFont isEqual:folder] &&
       [self.listMetadataFont isEqual:metadata])return;
    self.listNameFont=regular; self.listFolderFont=folder; self.listMetadataFont=metadata;
    CGFloat height=MAX(24,ceil(MAX(regular.ascender-regular.descender,folder.ascender-folder.descender))+7);
    NSScrollView *list=self.table.enclosingScrollView;
    NSClipView *clip=list.contentView;
    NSPoint pos=clip.bounds.origin;
    NSInteger top=clip?[self.table rowAtPoint:NSMakePoint(pos.x+1,pos.y)]:-1;
    CGFloat offset=top<0?0:pos.y-NSMinY([self.table rectOfRow:top]);
    NSIndexSet *selected=self.table.selectedRowIndexes;
    self.table.rowHeight=height;
    if(!list)return;
    [self fitListColumns:nil];
    [self.table reloadData];
    [self.table selectRowIndexes:selected byExtendingSelection:NO];
    if(top>=0 && top<self.table.numberOfRows){
        pos.y=NSMinY([self.table rectOfRow:top])+MIN(offset,height-1);
        NSRect bounds=clip.bounds; bounds.origin=pos;
        [clip scrollToPoint:[clip constrainBoundsRect:bounds].origin]; [list reflectScrolledClipView:clip];
    }
}
-(void)fitListColumns:(NSNotification *)note {
    if(self.fittingListColumns)return;
    NSScrollView *list=self.table.enclosingScrollView;
    if(!list || self.table.tableColumns.count!=3)return;
    // The clip view already excludes a legacy scrollbar and the document border.
    // Leave room for column spacing; reserve metadata first, then use the rest for Name.
    BOOL details=self.listingMode==WBListingDetails;
    CGFloat usable=floor(NSWidth(list.contentView.bounds)-(details?3:2)*self.table.intercellSpacing.width);
    if(usable<3)return;
    CGFloat factor=MAX(1,self.listMetadataFont.pointSize/12.0);
    CGFloat metadata=MIN(240*factor,usable-MIN(84,floor(usable*.33)));
    CGFloat date=details?MAX(1,floor(metadata*.60)):0, size=details?MAX(1,metadata-date):MIN(96*factor,MAX(1,floor(usable*.35)));
    CGFloat name=MAX(1,usable-date-size);
    self.fittingListColumns=YES;
    for(NSTableColumn *column in self.table.tableColumns){
        CGFloat target=[column.identifier isEqualToString:@"name"]?name:
                       [column.identifier isEqualToString:@"date"]?MAX(1,date):size;
        if(fabs(column.width-target)>.1)column.width=target;
    }
    self.fittingListColumns=NO;
}
-(void)visibleRowsChanged:(NSNotification *)n {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(fillSizes) object:nil];
    [self performSelector:@selector(fillSizes) withObject:nil afterDelay:.12];
}
-(void)fillSizes {
    if(self.loading || self.listingBusy || !self.directory.isFileURL || !self.pane.superview)return;
    NSRange visible=[self.table rowsInRect:self.table.visibleRect];
    if(self.listingMode==WBListingIcons)visible=NSMakeRange(0,0);
    if((visible.location==NSNotFound || !visible.length) && !self.table.selectedRowIndexes.count)return;
    if(visible.location==NSNotFound)visible=NSMakeRange(0,0);
    NSString *share=wbShareForPath(self.directory.path,wbMountedShares);
    NSData *mount=share?wbMountedShares[share]:nil;
    const NSUInteger lookAhead=share?0:10, limit=share?3:35;
    NSUInteger end=MIN(self.items.count,NSMaxRange(visible)+(visible.length?lookAhead:0)), ticket=self.revision;
    NSUInteger start=MIN(self.items.count,visible.location);
    NSIndexSet *visibleIndexes=[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(start,end-start)];
    NSMutableOrderedSet<NSNumber *> *candidates=[NSMutableOrderedSet orderedSet];
    __block NSUInteger selectedFolders=0;
    [self.table.selectedRowIndexes enumerateIndexesUsingBlock:^(NSUInteger i,BOOL *stop){
        if(i<self.items.count && wbNeedsSizeScan(self.items[i])){
            [candidates addObject:@(i)]; if(++selectedFolders>=150)*stop=YES;
        }
    }];
    [visibleIndexes enumerateIndexesUsingBlock:^(NSUInteger i,BOOL *stop){[candidates addObject:@(i)];}];
    if(share){
        // Keep only the queued work for the current viewport/selection so fast
        // scrolling never leaves a long trail of scans behind it.
        NSMutableSet *wanted=[NSMutableSet set];
        for(NSNumber *candidate in candidates){
            NSDictionary *row=self.items[candidate.unsignedIntegerValue];
            NSString *key=[row[@"url"] path];
            if(key && wbNeedsSizeScan(row))[wanted addObject:key];
        }
        for(NSString *key in self.sizeJobs.allKeys){
            NSOperation *job=self.sizeJobs[key];
            if(!job.executing && !job.finished && ![wanted containsObject:key]){
                [job cancel];[self.sizeJobs removeObjectForKey:key];
            }
        }
    }
    for(NSNumber *candidate in candidates){
        NSUInteger i=candidate.unsignedIntegerValue;
        NSDictionary *e=self.items[i];
        if(!wbNeedsSizeScan(e))continue;
        NSURL *url=e[@"url"]; NSString *key=url.path;
        if(!key || self.sizeJobs[key] || [self.deletedPending containsObject:key])continue;
        NSDictionary *shown=self.sizes[key];
        if(shown && (![shown[@"stale"] boolValue] || [shown[@"expires"] doubleValue]>CACurrentMediaTime()))continue;
        NSDate *stamp=e[@"date"];
        NSString *storeKey=share?wbShareSizeKey(key,mount):nil;
        NSDictionary *cached=[sizeCache objectForKey:key];
        if([cached[@"expires"] doubleValue]>CACurrentMediaTime() &&
           [cached[@"mount"] isEqual:mount?:NSNull.null] &&
           (!share || [cached[@"date"] isEqual:stamp?:NSNull.null])){
            self.sizes[key]=cached; [self redrawSizeRow:i]; [self noteSizeReady]; continue;
        }
        NSDictionary *history=share && !shown?wbShareSizeLookup(storeKey,stamp,mount):nil;
        if(history){
            self.sizes[key]=history; [self redrawSizeRow:i]; [self noteSizeReady];
            if(![history[@"stale"] boolValue])continue;
        }
        if(self.sizeJobs.count>=limit)continue;
        NSBlockOperation *op=[NSBlockOperation new]; __weak NSBlockOperation *weakOp=op; __weak Desk *weakSelf=self;
        BOOL selected=[self.table.selectedRowIndexes containsIndex:i];
        if(selected)op.queuePriority=NSOperationQueuePriorityHigh;
        [op addExecutionBlock:^{
            NSBlockOperation *current=weakOp;
            if(!current || current.cancelled)return;
            NSDictionary *result=share?measureShareFolder(url,current):measureFolder(url,current);
            if(!result || current.cancelled)return;
            NSMutableDictionary *r=[result mutableCopy]; r[@"mount"]=mount?:NSNull.null;
            if(share){
                r[@"date"]=stamp?:NSNull.null;
                if(![r[@"partial"] boolValue])r[@"expires"]=@(CACurrentMediaTime()+wbShareSizeFreshFor);
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                Desk *owner=weakSelf;
                if(current.cancelled || !owner || owner.revision!=ticket || !owner.pane.superview || owner.sizeJobs[key]!=current)return;
                [owner.sizeJobs removeObjectForKey:key];
                if(share && ![wbMountedShares[share] isEqual:mount])return;
                NSDictionary *prior=owner.sizes[key];
                if(share && [prior[@"stale"] boolValue] && [r[@"partial"] boolValue]){
                    // Don't replace a known older value with a failed rescan.
                    NSMutableDictionary *fallback=[prior mutableCopy];
                    fallback[@"expires"]=@(CACurrentMediaTime()+60);
                    owner.sizes[key]=fallback;
                }else{
                    [sizeCache setObject:r forKey:key]; owner.sizes[key]=r;
                    if(share)wbRememberShareSize(storeKey,stamp,r);
                }
                if(i<owner.items.count && [((NSURL *)owner.items[i][@"url"]).path isEqualToString:key]) [owner redrawSizeRow:i];
                else {
                    NSRange v=[owner.table rowsInRect:owner.table.visibleRect];
                    for(NSUInteger j=v.location;j<MIN(owner.items.count,NSMaxRange(v));j++)
                        if([[owner.items[j][@"url"] path] isEqualToString:key]){ [owner redrawSizeRow:j]; break; }
                    [owner updateFileSummary];
                }
                [owner noteSizeReady];
                if(owner.sizeJobs.count<(share?3:12))[owner visibleRowsChanged:nil];
            });
        }];
        self.sizeJobs[key]=op;
        [((share && shareSizeQueue)?shareSizeQueue:sizeQueue) addOperation:op];
        if(selected)[self updateFileSummary];
    }
}
-(void)redrawSizeRow:(NSUInteger)i {
    [self.table reloadDataForRowIndexes:[NSIndexSet indexSetWithIndex:i] columnIndexes:[NSIndexSet indexSetWithIndex:2]];
    if([self.table.selectedRowIndexes containsIndex:i])[self updateFileSummary];
}
-(void)chooseWork:(id)sender {
    NSOpenPanel *p=[NSOpenPanel openPanel]; p.canChooseDirectories=YES; p.canChooseFiles=NO;
    p.allowsMultipleSelection=NO; p.canCreateDirectories=NO; p.prompt=DL(@"ui.set_folder");
    p.message=DL(@"ui.choose_the_folder_to_open_from_the_work_drawer");
    [p beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result){
        if (result==NSModalResponseOK && p.URL) {
            [NSUserDefaults.standardUserDefaults setObject:p.URL.path forKey:@"WorkFolder"];
            self.rootURL=p.URL; [self navigate:p.URL remember:YES completion:nil];
        }
    }];
}

-(WBListerVisit *)visitSnapshot {
    WBListerVisit *state=[WBListerVisit new]; state.url=self.directory;
    NSPoint pos=self.table.enclosingScrollView.contentView.bounds.origin;
    state.y=pos.y;
    state.row=[self.table rowAtPoint:NSMakePoint(pos.x+1,pos.y)];
    if(state.row<0 && self.items.count){
        NSRange visible=[self.table rowsInRect:NSMakeRect(pos.x,pos.y,NSWidth(self.table.bounds),self.table.rowHeight+2)];
        if(visible.location!=NSNotFound && visible.length)state.row=(NSInteger)visible.location;
    }
    if(state.row>=0 && state.row<(NSInteger)self.items.count){
        state.anchor=self.items[state.row][@"url"]; state.offset=pos.y-NSMinY([self.table rectOfRow:state.row]);
    }
    NSMutableSet *selected=[NSMutableSet set];
    [self.table.selectedRowIndexes enumerateIndexesUsingBlock:^(NSUInteger i,BOOL *stop){
        if(i<self.items.count){
            NSString *key=wbVisitItemKey(self.items[i][@"url"]);
            if(key)[selected addObject:key];
        }
    }];
    state.selected=selected; return state;
}
-(BOOL)stillAtVisit:(WBListerVisit *)baseline {
    if(!baseline)return YES;
    WBListerVisit *now=[self visitSnapshot];
    BOOL sameAnchor=now.anchor && baseline.anchor?wbSameListerURL(now.anchor,baseline.anchor):
                    !now.anchor && !baseline.anchor && fabs(now.y-baseline.y)<.5;
    return sameAnchor && fabs(now.offset-baseline.offset)<.5 && [now.selected isEqualToSet:baseline.selected];
}
-(BOOL)containsSavedVisit:(WBListerVisit *)visit {
    BOOL anchorFound=visit.anchor==nil;
    NSMutableSet *remaining=[visit.selected mutableCopy];
    for(NSDictionary *item in self.items){
        NSURL *url=item[@"url"];
        if(!anchorFound && wbSameListerURL(url,visit.anchor))anchorFound=YES;
        NSString *key=wbVisitItemKey(url);
        if(key)[remaining removeObject:key];
        if(anchorFound && remaining.count==0)return YES;
    }
    return anchorFound && remaining.count==0;
}
-(void)restoreVisit:(WBListerVisit *)visit {
    if(!visit)return;
    NSMutableIndexSet *selected=[NSMutableIndexSet indexSet];
    NSInteger target=-1;
    for(NSUInteger i=0;i<self.items.count;i++){
        NSURL *url=self.items[i][@"url"]; NSString *key=wbVisitItemKey(url);
        if(key && [visit.selected containsObject:key])[selected addIndex:i];
        if(visit.anchor && wbSameListerURL(url,visit.anchor))target=(NSInteger)i;
    }
    [self.table selectRowIndexes:selected byExtendingSelection:NO];
    // Don't select an unrelated item if an old file disappeared. Keep the nearest row in view.
    if(target<0 && visit.row>=0 && self.items.count)target=MIN(visit.row,(NSInteger)self.items.count-1);
    NSClipView *clip=self.table.enclosingScrollView.contentView;
    NSRect wanted=clip.bounds;
    wanted.origin=NSMakePoint(0,target>=0?NSMinY([self.table rectOfRow:target])+visit.offset:visit.y);
    [clip scrollToPoint:[clip constrainBoundsRect:wanted].origin];
    [self.table.enclosingScrollView reflectScrolledClipView:clip];
}
-(void)rememberCurrentVisitIn:(NSMutableArray<WBListerVisit *> *)stack {
    if(!self.directory)return;
    WBListerVisit *visit=[self visitSnapshot];
    [stack addObject:visit];
    if(stack.count>128)[stack removeObjectAtIndex:0];
}
-(void)goBack:(id)sender {
    WBListerVisit *visit=self.history.lastObject;
    if(!visit.url)return;
    [self rememberCurrentVisitIn:self.forwardHistory];
    [self.history removeLastObject];
    [self navigate:visit.url remember:NO restoring:visit completion:nil];
}
-(void)goForward:(id)sender {
    WBListerVisit *visit=self.forwardHistory.lastObject;
    if(!visit.url)return;
    [self rememberCurrentVisitIn:self.history];
    [self.forwardHistory removeLastObject];
    [self navigate:visit.url remember:NO restoring:visit completion:nil];
}
static NSURL *wbListerParentURL(NSURL *url) {
    if(wbIsNetworkBrowseURL(url))return computerURL();
    if(!url.isFileURL || isComputer(url))return nil;
    NSURL *parent=url.URLByDeletingLastPathComponent;
    if([url.path isEqualToString:@"/"] || [parent.path isEqualToString:@"/Volumes"])return computerURL();
    return parent;
}
-(void)goUp:(id)sender {
    NSURL *parent=wbListerParentURL(self.directory);
    if(parent)[self navigate:parent remember:YES completion:nil];
}
-(void)reload:(id)sender { if (self.directory) [self navigate:self.directory remember:NO completion:nil]; }
-(void)stopFolderWatch {
    ++self.watchRevision; self.watchingPending=NO; self.autoPending=NO;
    if(self.folderWatch){dispatch_source_cancel(self.folderWatch); self.folderWatch=nil;}
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(runAutoRefresh) object:nil];
}
-(void)watchDirectory:(NSURL *)url {
    if(!url.isFileURL || self.folderWatch || self.watchingPending)return;
    const NSUInteger watch=++self.watchRevision; self.watchingPending=YES;
    __weak Desk *owner=self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        int fd=open(url.fileSystemRepresentation,O_EVTONLY|O_CLOEXEC);
        dispatch_async(dispatch_get_main_queue(), ^{
            Desk *d=owner;
            if(!d || d.watchRevision!=watch || !d.pane.superview){if(fd>=0)close(fd);return;}
            d.watchingPending=NO;
            if(fd<0)return;
            dispatch_source_t watcher=dispatch_source_create(DISPATCH_SOURCE_TYPE_VNODE,(uintptr_t)fd,
                DISPATCH_VNODE_WRITE|DISPATCH_VNODE_EXTEND|DISPATCH_VNODE_LINK|DISPATCH_VNODE_DELETE|DISPATCH_VNODE_RENAME|DISPATCH_VNODE_REVOKE,
                dispatch_get_main_queue());
            if(!watcher){close(fd);return;}
            d.folderWatch=watcher;
            dispatch_source_set_cancel_handler(watcher,^{close(fd);});
            dispatch_source_set_event_handler(watcher,^{
                Desk *desk=owner;
                if(!desk || desk.watchRevision!=watch || !desk.folderWatch)return;
                unsigned long flags=dispatch_source_get_data(desk.folderWatch);
                if(flags&(DISPATCH_VNODE_DELETE|DISPATCH_VNODE_RENAME|DISPATCH_VNODE_REVOKE))[desk stopFolderWatch];
                [desk requestAutoRefresh];
            });
            dispatch_resume(watcher);
        });
    });
}
-(void)requestAutoRefresh {
    if(!self.directory.isFileURL || !self.pane.superview)return;
    self.autoPending=YES;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(runAutoRefresh) object:nil];
    [self performSelector:@selector(runAutoRefresh) withObject:nil afterDelay:.27];
}
-(void)runAutoRefresh {
    if(!self.autoPending || self.listingBusy || !self.pane.superview)return;
    self.autoPending=NO;
    // Do not compete with Workbench file operations. They refresh explicitly.
    if(self.deleteBusy || self.transferJob){[self performSelector:@selector(deferredAutoRefresh) withObject:nil afterDelay:1];return;}
    [self reload:nil];
}
-(void)deferredAutoRefresh { [self requestAutoRefresh]; }

-(NSNumber *)exactSize:(NSDictionary *)entry {
    NSDictionary *computed=wbNeedsSizeScan(entry)?self.sizes[[entry[@"url"] path]]:nil;
    return computed==nil?entry[@"size"]:([computed[@"partial"] boolValue]?nil:computed[@"bytes"]);
}
// Preview, final and cached filesystem listings already use the default
// folder/name order. Do not compare every name a second time on the UI thread.
-(NSArray<NSDictionary *> *)orderedListingRows:(NSArray<NSDictionary *> *)rows {
    if(!wbShowHiddenFiles){
        NSIndexSet *hidden=[rows indexesOfObjectsPassingTest:^BOOL(NSDictionary *e,NSUInteger idx,BOOL *stop){return [e[@"hidden"] boolValue];}];
        if(hidden.count){NSMutableArray *shown=[rows mutableCopy]; [shown removeObjectsAtIndexes:hidden]; rows=shown;}
    }
    if(!self.sortKey && ![NSUserDefaults.standardUserDefaults boolForKey:wbMixedSortKey])return rows;
    return [self orderedRows:rows];
}
-(NSArray<NSDictionary *> *)orderedRows:(NSArray<NSDictionary *> *)rows {
    BOOL foldersFirst=![NSUserDefaults.standardUserDefaults boolForKey:wbMixedSortKey];
    if(!self.sortKey && foldersFirst)return wbNamesSorted(rows);
    NSString *key=self.sortKey?:@"name";
    BOOL bySize=[key isEqualToString:@"size"], byName=[key isEqualToString:@"name"], desc=self.sortKey && self.sortDescending;
    return [rows sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){
        if((a[@"networkManual"]!=nil)!=(b[@"networkManual"]!=nil))return a[@"networkManual"]?NSOrderedAscending:NSOrderedDescending;
        BOOL fa=[a[@"folder"] boolValue],fb=[b[@"folder"] boolValue];
        if(foldersFirst && fa!=fb)return fa?NSOrderedAscending:NSOrderedDescending;
        id left=bySize?[self exactSize:a]:a[key],right=bySize?[self exactSize:b]:b[key];
        if(!left && right)return NSOrderedDescending; if(left && !right)return NSOrderedAscending;
        NSComparisonResult main=left && right?(byName?[left localizedStandardCompare:right]:[left compare:right]):NSOrderedSame;
        if(main!=NSOrderedSame)return desc?(NSComparisonResult)-main:main;
        return [a[@"name"] localizedStandardCompare:b[@"name"]];
    }];
}
// AppKit can leave the clip at y=0 underneath the floating column header
// even though its real top is negative. Use its own constraints to find it.
static CGFloat wbListClipTop(NSClipView *clip) {
    NSRect probe=clip.bounds;
    probe.origin.y=NSMinY(clip.documentRect)-NSHeight(probe);
    return NSMinY([clip constrainBoundsRect:probe]);
}
-(void)replaceRowsPreservingContext:(NSArray<NSDictionary *> *)rows {
    NSClipView *clip=self.table.enclosingScrollView.contentView;
    NSPoint pos=clip.bounds.origin;
    // At the start of the list, keep the viewport at the start, not on the
    // old first item: an inserted folder may now sort ahead of that item.
    CGFloat firstY=self.items.count?NSMinY([self.table rectOfRow:0]):wbListClipTop(clip);
    BOOL stickToTop=pos.y<=MAX(wbListClipTop(clip),firstY)+.5;
    NSInteger oldTop=stickToTop?-1:[self.table rowAtPoint:pos];
    NSURL *top=oldTop>=0 && oldTop<(NSInteger)self.items.count?self.items[oldTop][@"url"]:nil;
    CGFloat offset=oldTop>=0?pos.y-NSMinY([self.table rectOfRow:oldTop]):0;
    NSMutableSet *selected=[NSMutableSet set];
    [self.table.selectedRowIndexes enumerateIndexesUsingBlock:^(NSUInteger i,BOOL *stop){
        if(i<self.items.count){NSURL *url=self.items[i][@"url"]; [selected addObject:(url.isFileURL?url.path:url.absoluteString)];}
    }];
    NSURL *primary=self.primaryFindRow>=0 && self.primaryFindRow<(NSInteger)self.items.count?self.items[self.primaryFindRow][@"url"]:nil;
    NSMutableIndexSet *indexes=[NSMutableIndexSet indexSet],*hits=self.findText.length?[NSMutableIndexSet indexSet]:nil;
    WBPatternMatch pattern=wbPatternMatcher(self.findText);
    NSInteger newTop=-1; self.primaryFindRow=-1;
    for(NSUInteger i=0;i<rows.count;i++){
        NSURL *url=rows[i][@"url"];
        if([selected containsObject:(url.isFileURL?url.path:url.absoluteString)])[indexes addIndex:i];
        if(wbSameListerURL(url,top))newTop=i;
        if(pattern && pattern(rows[i])){
            [hits addIndex:i]; if(wbSameListerURL(url,primary))self.primaryFindRow=i;
        }
    }
    self.findRows=hits;
    self.items=rows; [self summarizeItemKinds]; [self.table reloadData];
    [self.table selectRowIndexes:indexes byExtendingSelection:NO];
    if(newTop<0 && oldTop>=0 && rows.count){
        NSUInteger index=MIN((NSUInteger)oldTop,rows.count-1);
        newTop=(NSInteger)index;
    }
    if(stickToTop)pos.y=wbListClipTop(clip);
    else if(newTop>=0)pos.y=NSMinY([self.table rectOfRow:newTop])+offset;
    NSRect wanted=clip.bounds; wanted.origin=pos;
    [clip scrollToPoint:[clip constrainBoundsRect:wanted].origin]; [self.table.enclosingScrollView reflectScrolledClipView:clip];
    [self updateControls]; [self updateFileSummary]; [self visibleRowsChanged:nil];
}
-(void)tableView:(NSTableView *)t didClickTableColumn:(NSTableColumn *)col {
    self.sortDescending=[self.sortKey isEqualToString:col.identifier]?!self.sortDescending:NO;
    self.sortKey=col.identifier;
    for(NSTableColumn *c in t.tableColumns)[t setIndicatorImage:nil inTableColumn:c];
    [t setHighlightedTableColumn:col];
    [t setIndicatorImage:[NSImage imageWithSystemSymbolName:self.sortDescending?@"chevron.down":@"chevron.up" accessibilityDescription:nil] inTableColumn:col];
    [self replaceRowsPreservingContext:[self orderedRows:self.items]];
}
-(void)settleSizeOrder {
    if(self.loading || ![self.sortKey isEqualToString:@"size"] || !self.pane.superview)return;
    NSArray *rows=[self orderedRows:self.items];
    if(![rows isEqualToArray:self.items])[self replaceRowsPreservingContext:rows];
}
-(void)noteSizeReady {
    if(![self.sortKey isEqualToString:@"size"])return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(settleSizeOrder) object:nil];
    [self performSelector:@selector(settleSizeOrder) withObject:nil afterDelay:.25];
}
-(void)refreshAfterDeletion:(NSArray<NSURL *> *)urls completion:(void (^)(BOOL))done {
    for(NSURL *url in urls){
        NSString *key=url.path;
        if(!key)continue;
        [self.deletedPending addObject:key];
        [self.sizeJobs[key] cancel]; [self.sizeJobs removeObjectForKey:key];
        [self.sizes removeObjectForKey:key]; [sizeCache removeObjectForKey:key];
        NSString *share=wbShareForPath(key,wbMountedShares);
        if(share)wbForgetShareSize(key,wbMountedShares[share]);
    }
    NSMutableIndexSet *affected=[NSMutableIndexSet indexSet];
    [self.items enumerateObjectsUsingBlock:^(NSDictionary *row,NSUInteger i,BOOL *stop){
        NSString *path=[row[@"url"] path];
        if(path && [self.deletedPending containsObject:path])[affected addIndex:i];
    }];
    if(affected.count && self.listingMode==WBListingIcons)[self reloadIconGrid];
    if(affected.count)
        [self.table reloadDataForRowIndexes:affected columnIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0,self.table.numberOfColumns)]];
    [self navigate:self.directory remember:NO completion:done];
}
-(void)navigate:(NSURL *)u remember:(BOOL)remember completion:(void (^)(BOOL))done {
    [self navigate:u remember:remember restoring:nil completion:done];
}
-(void)navigate:(NSURL *)u remember:(BOOL)remember restoring:(WBListerVisit *)visit completion:(void (^)(BOOL))done {
    if(!u)return;
    if(!wbSameListerURL(u,self.directory)){
        [self cancelIconArtwork];
        [self.table.dragSpring cancelPending];
        [self.iconGrid.spring cancelPending];
        [self.iconScroll.contentView scrollToPoint:NSZeroPoint];
        wbClosePreviewForTable(self.table);
        [self.propertiesPopover close];
        [self closeNewFolderEditor];
    }
    [self.targetHint removeFromSuperview]; self.targetHint=nil;
    BOOL keep=self.listLoaded && wbSameListerURL(u,self.directory);
    if(!keep)[self closeFileDecision];
    if(remember && self.directory && !wbSameListerURL(u,self.directory)){
        [self rememberCurrentVisitIn:self.history]; [self.forwardHistory removeAllObjects];
    }
    if(!keep){
        [self stopFolderWatch];
        ++self.revision; ++self.pathRevision; [self cancelSizes]; [self clearFind];
        [self.deletedPending removeAllObjects]; self.fileSummaryUnavailable=NO; self.listLoaded=NO;
    }
    if(!wbSameListerURL(self.directory,u)){++self.compareEpoch; [self applyCompareMarks:nil];}
    self.directory=u; NSUInteger ticket=++self.listRevision;
    if(!keep || self.folderTree.showingHidden!=wbShowHiddenFiles)[self.folderTree revealURL:u];
    if(wbIsNetworkBrowseURL(u)){
        [self openSMBNetworkReplacingRows:!keep];
        if(visit)[self restoreVisit:visit];
        if(done)done(YES);
        return;
    }
    if(self.smbServices)[self leaveSMBNetwork];
    BOOL computer=isComputer(u);
    NSString *p=computer?u.absoluteString:u.path;
    self.listingBusy=YES;
    if(!computer){
        wbInvalidateShareWork(p); wbRememberPath(p);
        if(!wbShareForPath(p,wbMountedShares) && (!self.smoke || [NSProcessInfo.processInfo.arguments containsObject:@"--v18-smoke"]))[self watchDirectory:u];
    }
    if(!keep){
    self.caption.stringValue=computer?computerName():[p isEqualToString:self.work.path]?DL(@"ui.work"):
        [p isEqualToString:@"/Volumes"]?DL(@"ui.shares"):[p isEqualToString:@"/"]?DL(@"ui.drive_2"):u.lastPathComponent;
    self.pathView.placeholderString=computer?DL(@"ui.drives_and_shares_paste_a_path_to_go_directly_there"):DL(@"ui.paste_a_path_and_press_return");
    [self resetPathPresentation];
    }
    NSArray *cached=[folderCache objectForKey:p];
    self.refreshing=keep; self.loading=!keep && cached==nil;
    __block WBListerVisit *pending=visit;
    __block WBListerVisit *baseline=nil;
    if(!keep){
        self.items=[self orderedListingRows:cached?:@[]]; [self summarizeItemKinds]; [self.table deselectAll:nil]; [self.table reloadData];
        NSClipView *clip=self.table.enclosingScrollView.contentView;
        [clip scrollToPoint:NSMakePoint(0,wbListClipTop(clip))];
        [self.table.enclosingScrollView reflectScrolledClipView:clip];
        self.listLoaded=cached!=nil;
        if(pending && cached){
            [self restoreVisit:pending];
            if([self containsSavedVisit:pending])pending=nil;
        }
        if(pending)baseline=[self visitSnapshot];
    } else if(pending){
        [self restoreVisit:pending]; pending=nil;
    }
    // A cold or incomplete cache can need a later preview/final listing. In that case do
    // not apply the historical position if the user has since scrolled or selected.
    void (^checkStillWaiting)(void)=^{
        if(pending && ![self stillAtVisit:baseline])pending=nil;
    };
    void (^restoreWhenReady)(BOOL)=^(BOOL final){
        if(!pending)return;
        if(final || [self containsSavedVisit:pending]){ [self restoreVisit:pending]; pending=nil; }
        else baseline=[self visitSnapshot];
    };
    self.status.stringValue=keep?DL(@"ui.refreshing"):DL(@"ui.loading"); self.status.toolTip=self.status.stringValue;
    if(cached && !keep)[self updateFileSummary]; [self updateControls];
    NSError *(^test)(NSURL *)=self.testListing;
    [wbListQueue addOperationWithBlock:^{
        NSError *err=test?test(u):nil;
        BOOL (^cancelled)(void)=^BOOL { return self.listRevision!=ticket; };
        void (^preview)(NSArray *)=nil;
        if(!keep && !cached && !self.smoke)
            preview=^(NSArray *rows){
                dispatch_async(dispatch_get_main_queue(), ^{
                    if(cancelled())return;
                    self.loading=NO;
                    checkStillWaiting();
                    [self replaceRowsPreservingContext:[self orderedListingRows:rows]];
                    restoreWhenReady(NO);
                    if(!self.transferJob)self.status.stringValue=DL(@"ui.loading_the_list_and_details");
                });
            };
        NSArray *rows=computer?wbNamesSorted(wbComputerNetworkRows(drives())):err?nil:wbReadListing(u,&err,cancelled,preview);
        if(cancelled())return;
        dispatch_async(dispatch_get_main_queue(), ^{
            if(cancelled())return;
            self.listingBusy=NO; self.loading=NO; self.refreshing=NO;
            self.fileSummaryUnavailable=err!=nil;
            if(err){
                self.status.stringValue=(self.listLoaded || self.items.count)?DL(@"ui.couldn_t_refresh_showing_the_previous_listing"):DL(@"ui.can_t_read_this_folder_check_your_permissions_or_connection");
                self.status.toolTip=err.localizedDescription;
            } else {
                if(rows.count<=90000)[folderCache setObject:rows forKey:p cost:rows.count+1];
                checkStillWaiting();
                [self acceptRows:rows];
                restoreWhenReady(YES);
            }
            [self updateControls]; [self updateFileSummary]; [self visibleRowsChanged:nil]; if(done)done(!err);
            if(self.listRevision==ticket && self.autoPending)[self requestAutoRefresh];
        });
    }];
}
-(void)acceptRows:(NSArray *)rows {
    BOOL redraw=self.deletedPending.count>0;
    [self.deletedPending removeAllObjects]; self.listLoaded=YES; self.fileSummaryUnavailable=NO;
    if((self.sizes.count || self.sizeJobs.count) && ![self.items isEqualToArray:rows]){
        NSMutableDictionary *current=[NSMutableDictionary dictionary];
        for(NSDictionary *item in rows)if(wbNeedsSizeScan(item)){
            NSString *path=[item[@"url"] path]; if(path)current[path]=item[@"date"]?:NSNull.null;
        }
        for(NSDictionary *old in self.items)if(wbNeedsSizeScan(old)){
            NSString *path=[old[@"url"] path];
            if(path && ![current[path] isEqual:old[@"date"]?:NSNull.null]){
                [self.sizes removeObjectForKey:path]; [sizeCache removeObjectForKey:path];
                [self.sizeJobs[path] cancel]; [self.sizeJobs removeObjectForKey:path];
            }
        }
    }
    NSArray *ordered=[self orderedListingRows:rows];
    if(redraw || ![self.items isEqualToArray:ordered])[self replaceRowsPreservingContext:ordered];
    [self updateFileSummary];
}
-(void)updateControls {
    self.folderCreateButton.enabled=[self canCreateNewFolder];
    self.backButton.enabled=self.history.count>0;
    self.upButton.enabled=self.directory!=nil && !isComputer(self.directory);
}
-(void)summarizeItemKinds {
    NSUInteger folders=0,volumes=0;
    for(NSDictionary *e in self.items) {
        if(e[@"volume"])volumes++;
        else if([e[@"folder"] boolValue])folders++;
    }
    self.currentFolderCount=folders; self.currentVolumeCount=volumes;
}
-(void)updateFileSummary {
    if(self.loading || self.refreshing || self.fileSummaryUnavailable || self.transferJob)return;
    if(wbIsNetworkBrowseURL(self.directory)){
        self.status.stringValue=self.smbStatus?:[self smbResultsStatus];
        self.status.toolTip=self.smbStatusDetail?[NSString stringWithFormat:@"%@\n%@",self.status.stringValue,self.smbStatusDetail]:self.status.stringValue;
        return;
    }
    NSIndexSet *indexes=self.table.selectedRowIndexes;
    NSString *status;
    if(!indexes.count){
        NSUInteger f=self.currentFolderCount,v=self.currentVolumeCount;
        if(v)status=[NSString stringWithFormat:DL(@"ui.drives_lu"),(unsigned long)v];
        else status=[NSString stringWithFormat:DL(@"ui.folders_lu_files_lu"),(unsigned long)f,(unsigned long)(self.items.count-f)];
    } else {
        __block NSUInteger folders=0,files=0,volumes=0,known=0,pending=0; __block BOOL partial=NO,stale=NO;
        __block unsigned long long bytes=0;
        [indexes enumerateIndexesUsingBlock:^(NSUInteger i,BOOL *stop){
            if(i>=self.items.count)return;
            NSDictionary *e=self.items[i]; NSURL *u=e[@"url"];
            if(e[@"volume"]){volumes++;return;}
            if(e[@"networkBrowse"] || [self.deletedPending containsObject:u.path?:@""])return;
            if(wbNeedsSizeScan(e)){
                if([e[@"folder"] boolValue])folders++;else files++;
                NSDictionary *r=self.sizes[u.path];
                if(r){
                    bytes+=[r[@"bytes"] unsignedLongLongValue];
                    if([r[@"stale"] boolValue])stale=YES;
                    if([r[@"partial"] boolValue]){partial=YES; if([r[@"bytes"] unsignedLongLongValue]>0)known++;}
                    else known++;
                } else if(self.sizeJobs[u.path])pending++; else partial=YES;
            } else {
                files++;
                NSNumber *sz=e[@"size"];
                if(sz){bytes+=sz.unsignedLongLongValue; known++;} else partial=YES;
            }
        }];
        if(volumes && !folders && !files) status=[NSString stringWithFormat:DL(@"ui.selected_drives_lu"),(unsigned long)volumes];
        else {
            NSString *counts=[NSString stringWithFormat:DL(@"ui.selected_folders_lu_files_lu"),(unsigned long)folders,(unsigned long)files];
            static NSByteCountFormatter *ff;
            if(!ff){ff=[NSByteCountFormatter new]; ff.countStyle=NSByteCountFormatterCountStyleFile; ff.zeroPadsFractionDigits=NO;}
            NSString *size=known?[ff stringFromByteCount:(long long)MIN(bytes,(unsigned long long)LLONG_MAX)]:nil;
            if(pending || partial) {
                NSString *note=pending?DL(@"ui.calculating_size"):DL(@"ui.partial_size");
                status=size?[NSString stringWithFormat:@"%@ · %@ %@ · %@",counts,stale?@"≈":@"≥",size,note]:[NSString stringWithFormat:@"%@ · %@",counts,note];
            } else status=[NSString stringWithFormat:@"%@ · %@%@",counts,stale?@"≈ ":@"",size?:@"0 B"];
        }
    }
    if(self.findText.length>256)status=DL(@"pattern.too_long");
    else if(self.findText.length && !self.findRows.count)status=DL(@"pattern.no_matches");
    else if(self.findText.length)status=[NSString stringWithFormat:DL(@"pattern.matches"),(unsigned long)self.findRows.count,status];
    self.status.stringValue=status; self.status.toolTip=status;
}
-(void)tableViewSelectionDidChange:(NSNotification *)note { [self syncIconSelection]; [self updateControls]; [self updateFileSummary]; [self visibleRowsChanged:nil]; }
-(void)compareFromButton:(NSButton *)button { if(self.requestCompare)self.requestCompare(button); }
-(BOOL)compareMarkedAtIndex:(NSInteger)i {
    return i>=0 && i<(NSInteger)self.items.count &&
        [self.compareMarks containsObject:[self.items[i][@"name"] precomposedStringWithCanonicalMapping]];
}
-(void)applyCompareMarks:(NSSet<NSString *> *)marks {
    if(!self.compareMarks.count && !marks.count)return;
    self.compareMarks=marks;
    [self.table enumerateAvailableRowViewsUsingBlock:^(NSTableRowView *row, NSInteger i){
        if([row isKindOfClass:WBFindRow.class])((WBFindRow *)row).compareMarked=[self compareMarkedAtIndex:i];
    }];
    for(WBIconTile *tile in self.iconGrid.visibleItems) {
        NSIndexPath *index=[self.iconGrid indexPathForItem:tile];
        if([tile isKindOfClass:WBIconTile.class])tile.compareMarked=index!=nil && [self compareMarkedAtIndex:index.item];
    }
}
-(NSInteger)findKindForRow:(NSInteger)row {
    return row>=0 && [self.findRows containsIndex:(NSUInteger)row] ? (row==self.primaryFindRow?1:2):0;
}
-(NSTableRowView *)tableView:(NSTableView *)t rowViewForRow:(NSInteger)row {
    WBFindRow *v=[t makeViewWithIdentifier:@"WBFindRow" owner:self];
    if(!v){v=[WBFindRow new];v.identifier=@"WBFindRow";}
    v.findKind=[self findKindForRow:row]; v.compareMarked=[self compareMarkedAtIndex:row]; return v;
}
-(void)paintFindRows {
    [self.table enumerateAvailableRowViewsUsingBlock:^(NSTableRowView *row,NSInteger i) {
        if([row isKindOfClass:WBFindRow.class])((WBFindRow *)row).findKind=[self findKindForRow:i];
    }];
    for(WBIconTile *tile in self.iconGrid.visibleItems) {
        NSIndexPath *index=[self.iconGrid indexPathForItem:tile];
        if([tile isKindOfClass:WBIconTile.class])tile.patternCurrent=index!=nil &&
            (NSInteger)index.item==self.primaryFindRow && [self.findRows containsIndex:index.item];
    }
}
#import "ListerPatternDesk.inc"
-(NSInteger)numberOfRowsInTableView:(NSTableView *)t { return self.items.count; }
-(NSView *)tableView:(NSTableView *)t viewForTableColumn:(NSTableColumn *)col row:(NSInteger)row {
    NSDictionary *entry=self.items[row];
    BOOL folder=[entry[@"folder"] boolValue];
    if(![col.identifier isEqualToString:@"name"]) {
        NSTextField *f=[t makeViewWithIdentifier:col.identifier owner:self];
        if(!f) { f=label(@"",12,NSFontWeightRegular,wbThemeColor(WBThemeMetadata),NSMakeRect(0,0,col.width,24)); f.identifier=col.identifier; }
        static NSDateFormatter *df; static NSByteCountFormatter *bf;
        if(!df) {
            df=[NSDateFormatter new]; if([DLActiveID isEqualToString:@"pl"]){df.locale=[NSLocale localeWithLocaleIdentifier:@"pl_PL"]; df.dateFormat=@"dd.MM.yyyy HH:mm";}
            else{df.locale=NSLocale.currentLocale; df.dateStyle=NSDateFormatterShortStyle; df.timeStyle=NSDateFormatterShortStyle;}
            bf=[NSByteCountFormatter new]; bf.countStyle=NSByteCountFormatterCountStyleFile;
        }
        BOOL date=[col.identifier isEqualToString:@"date"];
        f.font=self.listMetadataFont;
        f.alignment=date?NSTextAlignmentLeft:NSTextAlignmentRight;
        f.stringValue=date?(entry[@"date"]?[df stringFromDate:entry[@"date"]]:@"–"):
                       (entry[@"size"]?[bf stringFromByteCount:[entry[@"size"] longLongValue]]:@"–");
        if(!date && wbNeedsSizeScan(entry)){
            NSURL *u=entry[@"url"]; NSDictionary *r=self.sizes[u.path];
            if(r) {
                BOOL partial=[r[@"partial"] boolValue]; long long bytes=[r[@"bytes"] longLongValue];
                f.stringValue=partial?(bytes>0?[@"≥ " stringByAppendingString:[bf stringFromByteCount:bytes]]:@"–"):[bf stringFromByteCount:bytes];
                BOOL stale=[r[@"stale"] boolValue];
                if(stale)f.stringValue=[@"≈ " stringByAppendingString:f.stringValue];
                f.toolTip=stale?DL(@"ui.cached_folder_size"):partial?DL(@"ui.partial_result_read_limit_reached_or_access_denied"):nil;
            } else { f.stringValue=@"…"; f.toolTip=nil; }
        } else f.toolTip=nil;
        return f;
    }
    NSTableCellView *cell=[t makeViewWithIdentifier:@"Entry" owner:self];
    if(!cell) {
        cell=[[NSTableCellView alloc] initWithFrame:NSMakeRect(0,0,col.width,24)]; cell.identifier=@"Entry";
        NSImageView *icon=[[NSImageView alloc] initWithFrame:NSMakeRect(8,4,17,16)]; [cell addSubview:icon]; cell.imageView=icon;
        NSTextField *name=label(@"",13,NSFontWeightRegular,wbThemeColor(WBThemeInk),NSMakeRect(31,2,MAX(col.width-38,10),19));
        name.usesSingleLineMode=YES; name.lineBreakMode=NSLineBreakByTruncatingMiddle;
        name.autoresizingMask=NSViewWidthSizable; [cell addSubview:name]; cell.textField=name;
    }
    static NSImage *drawerIcon,*fileIcon,*appIcon,*driveIcon;
    if(!drawerIcon){drawerIcon=[NSImage imageWithSystemSymbolName:@"folder.fill" accessibilityDescription:nil];fileIcon=[NSImage imageWithSystemSymbolName:@"doc" accessibilityDescription:nil];appIcon=[NSImage imageWithSystemSymbolName:@"app" accessibilityDescription:nil];driveIcon=[NSImage imageWithSystemSymbolName:@"externaldrive.fill" accessibilityDescription:nil];}
    NSURL *url=entry[@"url"];
    BOOL deleted=url.isFileURL && [self.deletedPending containsObject:url.path];
    cell.alphaValue=deleted?.42:1;
    NSString *networkGlyph=wbNetworkGlyph(entry);
    cell.imageView.image=networkGlyph?[NSImage imageWithSystemSymbolName:networkGlyph accessibilityDescription:nil]:
        entry[@"volume"]?driveIcon:folder?drawerIcon:([url.pathExtension.lowercaseString isEqualToString:@"app"]?appIcon:fileIcon);
    cell.imageView.contentTintColor=folder?wbThemeColor(WBThemeFolderGlyph):wbThemeColor(WBThemeInk);
    cell.textField.stringValue=entry[@"name"]; cell.textField.toolTip=entry[@"name"];
    cell.textField.font=folder?self.listFolderFont:self.listNameFont;
    CGFloat rowHeight=self.table.rowHeight;
    CGFloat textH=ceil(cell.textField.font.ascender-cell.textField.font.descender+cell.textField.font.leading)+3;
    cell.imageView.frame=NSMakeRect(8,floor((rowHeight-16)/2),17,16);
    cell.textField.frame=NSMakeRect(31,MAX(0,floor((rowHeight-textH)/2)),MAX(col.width-38,10),textH);
    return cell;
}
-(NSArray<NSURL *> *)selectedFileURLs {
    NSMutableArray *out=[NSMutableArray array];
    [self.table.selectedRowIndexes enumerateIndexesUsingBlock:^(NSUInteger i,BOOL *stop){
        if(i>=self.items.count)return;
        NSDictionary *e=self.items[i]; NSURL *u=e[@"url"];
        if(u.isFileURL && !e[@"volume"] && ![self.deletedPending containsObject:u.path])[out addObject:u];
    }];
    return out;
}
-(NSURL *)stepPreview:(NSInteger)direction {
    NSInteger selected=self.table.selectedRow;
    if(selected<0 || !direction)return nil;
    for(NSInteger next=selected+direction;next>=0 && next<(NSInteger)self.items.count;next+=direction){
        NSDictionary *row=self.items[next]; NSURL *url=row[@"url"];
        if(!url.isFileURL || row[@"volume"] || [self.deletedPending containsObject:url.path])continue;
        [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)next] byExtendingSelection:NO];
        [self.table scrollRowToVisible:next];
        return url;
    }
    return nil;
}

-(BOOL)canCreateNewFolder {
    return self.pane.superview && self.directory.isFileURL && self.listLoaded && !self.loading &&
        !self.newFolderBusy && !self.transferJob && !self.deleteBusy && !self.fileDecisionIsConfirmation;
}
-(BOOL)stillShowsNewFolderParent:(NSURL *)parent pathRevision:(NSUInteger)revision {
    return self.pane.superview && self.pathRevision==revision && wbSameListerURL(self.directory,parent);
}
-(void)clearListerTooltipViews {
    for(NSView *view in self.pane.subviews){
        if([view isKindOfClass:WBToolbarHoverButton.class])[(WBToolbarHoverButton *)view clearHover];
    }
    for(NSView *view in self.titleGrip.subviews){
        if([view isKindOfClass:WBToolbarHoverButton.class])[(WBToolbarHoverButton *)view clearHover];
    }
    for(NSView *view in self.driveStrip.documentView.subviews){
        if([view isKindOfClass:WBToolbarHoverButton.class])[(WBToolbarHoverButton *)view clearHover];
    }
}

-(void)layoutNewFolderEditor {
    WBInlineFolderEditor *editor=self.inlineNewFolderEditor;
    if(!editor)return;
    NSView *crumb=self.pathView.superview;
    NSRect anchor=[self.pane convertRect:crumb.bounds fromView:crumb];
    CGFloat width=NSWidth(anchor), row=NSHeight(anchor);
    NSString *status=editor.status.stringValue;
    CGFloat extra=0;
    if(status.length){
        NSRect text=[status boundingRectWithSize:NSMakeSize(MAX(100,width-22),84)
            options:NSStringDrawingUsesLineFragmentOrigin
            attributes:@{NSFontAttributeName:editor.status.font}];
        extra=MAX(22,MIN(84,ceil(NSHeight(text))+10));
    }
    editor.frame=NSMakeRect(NSMinX(anchor),NSMinY(anchor)-extra,width,row+extra);
    editor.caption.frame=NSMakeRect(8,extra+5,95,18);
    CGFloat cancelW=MIN(MAX(72,ceil([editor.cancelButton.title sizeWithAttributes:@{NSFontAttributeName:editor.cancelButton.font}].width)+24),MAX(72,width*.36));
    CGFloat right=width-5-cancelW, confirmW=46;
    editor.cancelButton.frame=NSMakeRect(right,extra+2,cancelW,row-4);
    CGFloat confirmX=right-confirmW-3;
    editor.confirmButton.frame=NSMakeRect(confirmX,extra+2,confirmW,row-4);
    CGFloat fieldX=MIN(106,MAX(52,confirmX-54));
    editor.caption.frame=NSMakeRect(8,extra+5,MAX(32,fieldX-14),18);
    editor.name.frame=NSMakeRect(fieldX,extra+3,MAX(20,confirmX-fieldX-4),22);
    editor.status.frame=NSMakeRect(8,3,MAX(35,width-16),MAX(0,extra-4));
    editor.status.hidden=extra==0;
}
-(void)setNewFolderStatus:(NSString *)status error:(BOOL)error {
    WBInlineFolderEditor *editor=self.inlineNewFolderEditor;
    if(!editor)return;
    editor.status.stringValue=status?:@"";
    editor.status.textColor=wbThemeColor(error?WBThemeSettingsError:WBThemeSettingsSecondary);
    editor.status.toolTip=status;
    [self layoutNewFolderEditor];
}
-(void)closeNewFolderEditor {
    WBInlineFolderEditor *editor=self.inlineNewFolderEditor;
    if(!editor)return;
    self.inlineNewFolderEditor=nil;
    NSText *fieldEditor=editor.name.currentEditor;
    if((fieldEditor && self.window.firstResponder==fieldEditor) || self.window.firstResponder==editor.name || self.window.firstResponder==editor.cancelButton || self.window.firstResponder==editor.confirmButton)
        [self.window makeFirstResponder:self.table];
    [editor removeFromSuperview];
}
-(void)confirmInlineNewFolder:(id)sender {
    WBInlineFolderEditor *editor=self.inlineNewFolderEditor;
    if(!editor || editor.writing || sender!=editor.confirmButton)return;
    NSText *field=editor.name.currentEditor;
    [self submitInlineNewFolder:[(field ? field.string : editor.name.stringValue) copy]];
}
-(void)cancelInlineNewFolder:(id)sender {
    WBInlineFolderEditor *editor=self.inlineNewFolderEditor;
    if(editor && !editor.writing && sender==editor.cancelButton)[self closeNewFolderEditor];
}
-(void)showNewFolderPrompt:(id)sender {
    if(![self canCreateNewFolder] || !self.window || self.window.attachedSheet)return;
    if(self.inlineNewFolderEditor){[self.inlineNewFolderEditor.name selectText:nil];return;}
    [self clearListerTooltipViews]; [self clearFind];
    WBInlineFolderEditor *editor=[[WBInlineFolderEditor alloc] initWithFrame:NSZeroRect];
    editor.parentURL=self.directory.URLByStandardizingPath; editor.pathRevision=self.pathRevision;
    editor.autoresizingMask=NSViewWidthSizable|NSViewMinYMargin;
    wbThemePaint(editor,wbThemeColor(WBThemePath),YES);
    editor.caption=label(DL(@"ui.new_folder_name"),11,NSFontWeightSemibold,wbThemeColor(WBThemeInk),NSZeroRect);
    editor.name=[[NSTextField alloc] initWithFrame:NSZeroRect]; editor.name.delegate=self;
    editor.name.cell.sendsActionOnEndEditing=NO;
    editor.name.font=[NSFont systemFontOfSize:13 weight:NSFontWeightRegular];
    editor.name.stringValue=DL(@"ui.new_folder_default_name");
    [editor.name setAccessibilityLabel:DL(@"ui.new_folder_name")];
    editor.name.autoresizingMask=NSViewWidthSizable;
    editor.status=[NSTextField wrappingLabelWithString:@""];
    editor.status.font=[NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
    editor.status.autoresizingMask=NSViewWidthSizable;
    editor.cancelButton=[NSButton buttonWithTitle:DL(@"ui.cancel") target:self action:@selector(cancelInlineNewFolder:)];
    editor.cancelButton.bezelStyle=NSBezelStyleRounded;
    editor.cancelButton.font=[NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    editor.cancelButton.autoresizingMask=NSViewMinXMargin;
    [editor addSubview:editor.caption]; [editor addSubview:editor.name]; [editor addSubview:editor.status];
    editor.confirmButton=[NSButton buttonWithTitle:@"OK" target:self action:@selector(confirmInlineNewFolder:)];
    editor.confirmButton.bezelStyle=NSBezelStyleRounded;
    editor.confirmButton.font=editor.cancelButton.font;
    [editor addSubview:editor.confirmButton]; [editor addSubview:editor.cancelButton];
    self.inlineNewFolderEditor=editor;
    [self.pane addSubview:editor positioned:NSWindowAbove relativeTo:self.pathView.superview];
    [self layoutNewFolderEditor]; [editor.name selectText:nil];

    // Bind the inline editor to the original directory before accepting a submission.
    __weak Desk *owner=self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        int fd=open(editor.parentURL.fileSystemRepresentation,O_RDONLY|O_DIRECTORY|O_CLOEXEC);
        int openError=fd<0?errno:0;
        dispatch_async(dispatch_get_main_queue(),^{
            Desk *desk=owner;
            if(desk.inlineNewFolderEditor!=editor ||
               ![desk stillShowsNewFolderParent:editor.parentURL pathRevision:editor.pathRevision]){
                if(fd>=0)close(fd);
                if(desk.inlineNewFolderEditor==editor)[desk closeNewFolderEditor];
                return;
            }
            editor.finishedOpening=YES; editor.directoryFD=fd;
            if(fd<0){
                editor.pendingEntry=nil;
                [desk setNewFolderStatus:wbInlineNewFolderError(wbNewFolderError(openError)) error:YES];
                return;
            }
            NSString *pending=editor.pendingEntry; editor.pendingEntry=nil;
            if(pending)[desk submitInlineNewFolder:pending];
        });
    });
}
-(void)submitInlineNewFolder:(NSString *)entry {
    WBInlineFolderEditor *editor=self.inlineNewFolderEditor;
    if(!editor || editor.writing || ![self canCreateNewFolder] ||
       ![self stillShowsNewFolderParent:editor.parentURL pathRevision:editor.pathRevision])return;
    if(!wbValidNewFolderName(entry)){
        [self setNewFolderStatus:DL(@"ui.new_folder_invalid_name") error:YES]; return;
    }
    if(!editor.finishedOpening){
        editor.pendingEntry=[entry copy];
        [self setNewFolderStatus:DL(@"ui.new_folder_inline_waiting") error:NO]; return;
    }
    if(editor.directoryFD<0)return;  // already explained inline; reopening the prompt retries
    editor.writing=YES; editor.cancelButton.enabled=NO; editor.confirmButton.enabled=NO; self.newFolderBusy=YES; activeFileJobs++;
    [self setNewFolderStatus:DL(@"ui.new_folder_inline_waiting") error:NO]; [self updateControls];
    __weak Desk *owner=self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSError *error=nil;
        BOOL created=wbCreateFolderAt(editor.directoryFD,editor.parentURL,entry,&error);
        dispatch_async(dispatch_get_main_queue(),^{
            activeFileJobs--;
            Desk *desk=owner;
            editor.writing=NO; editor.cancelButton.enabled=YES; editor.confirmButton.enabled=YES; desk.newFolderBusy=NO; [desk updateControls];
            BOOL stillHere=[desk stillShowsNewFolderParent:editor.parentURL pathRevision:editor.pathRevision];
            if(!created){
                if(stillHere && desk.inlineNewFolderEditor==editor)[desk setNewFolderStatus:wbInlineNewFolderError(error) error:YES];
                return;
            }
            if(desk.inlineNewFolderEditor==editor)[desk closeNewFolderEditor];
            NSURL *parent=editor.parentURL;
            wbInvalidateShareWork(parent.path); [folderCache removeObjectForKey:parent.path];
            if(desk.didCopy)desk.didCopy(parent);
            if(stillHere)[desk reload:nil];
        });
    });
}
-(void)controlTextDidEndEditing:(NSNotification *)note {
    if(note.object==self.pathView)[self resetPathPresentation];
}
-(BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)action {
    if(control==self.pathView){
        if(action==@selector(cancelOperation:)){
            ++self.pathRevision;
            [self.window makeFirstResponder:self.table];
            [self resetPathPresentation];
            return YES;
        }
        if(action==@selector(insertNewline:) || action==@selector(insertNewlineIgnoringFieldEditor:)){
            [self submitPath:control];
            return YES;
        }
        return NO;
    }
    if(control==self.patternField){
        if(action==@selector(insertNewline:) || action==@selector(insertNewlineIgnoringFieldEditor:)){
            [self submitPattern:control]; return YES;
        }
        if(action==@selector(cancelOperation:)){[self clearPatternFromControl:control]; return YES;}
        if(action==@selector(insertTab:))return [self leavePatternEditorForListing:textView];
        return NO;
    }
    WBInlineFolderEditor *editor=self.inlineNewFolderEditor;
    if(!editor || control!=editor.name)return NO;
    if(action==@selector(cancelOperation:)){
        if(!editor.writing)[self closeNewFolderEditor];
        return YES;
    }
    if(action==@selector(insertNewline:) || action==@selector(insertNewlineIgnoringFieldEditor:)){
        [self submitInlineNewFolder:[textView.string copy]];
        return YES;
    }
    return NO;
}
-(void)controlTextDidChange:(NSNotification *)note {
    if(note.object==self.patternField){
        [self applyFind:self.patternField.currentEditor.string?:self.patternField.stringValue]; return;
    }
    WBInlineFolderEditor *editor=self.inlineNewFolderEditor;
    if(!editor || note.object!=editor.name || editor.writing)return;
    editor.pendingEntry=nil;  // don't later submit old text if the name changes during open
    if(!editor.finishedOpening || editor.directoryFD>=0)[self setNewFolderStatus:nil error:NO];
}

-(void)cloneHere:(id)sender { [self.cloneButton clearHover]; if(self.requestClone)self.requestClone(NO); }
-(void)cloneParent:(id)sender { [self.cloneButton clearHover]; if(self.requestClone)self.requestClone(YES); }
-(void)copyFromRole:(id)sender { if(self.requestTransfer)self.requestTransfer(NO); }
-(void)moveFromRole:(id)sender { if(self.requestTransfer)self.requestTransfer(YES); }

-(void)copySelectedFiles {
    NSArray *urls=[self selectedFileURLs];
    if(!urls.count){NSBeep();return;}
    NSPasteboard *pb=NSPasteboard.generalPasteboard; [pb clearContents];
    if([pb writeObjects:urls]){ cutItems=nil; cutChange=-1; self.status.stringValue=[NSString stringWithFormat:DL(@"ui.on_clipboard_lu"),(unsigned long)urls.count]; }
}
-(void)cutSelectedFiles {
    NSArray *urls=[self selectedFileURLs]; if(!urls.count){NSBeep();return;}
    NSPasteboard *pb=NSPasteboard.generalPasteboard; [pb clearContents];
    if([pb writeObjects:urls]){
        cutChange=pb.changeCount; cutItems=urls;
        self.status.stringValue=[NSString stringWithFormat:DL(@"ui.cut_to_clipboard_lu"),(unsigned long)urls.count];
    }
}
-(NSDictionary *)contextOpenEntry {
    NSInteger row=self.table.selectedRow;
    if(self.loading || self.table.numberOfSelectedRows!=1 || row<0 || row>=(NSInteger)self.items.count)return nil;
    NSDictionary *entry=self.items[row];
    NSURL *url=entry[@"url"];
    return url && (!url.isFileURL || ![self.deletedPending containsObject:url.path])?entry:nil;
}
-(void)contextOpen:(id)sender {
    if([self contextOpenEntry])[self openCurrent:nil];
}
-(void)contextOpenWith:(id)sender {
    NSDictionary *entry=[self contextOpenEntry];
    NSURL *document=entry[@"url"];
    NSWindow *owner=self.window;
    if(!document.isFileURL || [entry[@"folder"] boolValue] || entry[@"volume"] || !owner || owner.attachedSheet)return;
    NSOpenPanel *chooser=[NSOpenPanel openPanel];
    chooser.title=DL(@"ui.open_with");
    chooser.message=[NSString stringWithFormat:DL(@"ui.choose_an_app_to_open"),document.lastPathComponent];
    chooser.prompt=DL(@"ui.open");
    chooser.canChooseFiles=YES;
    chooser.canChooseDirectories=NO;
    chooser.allowsMultipleSelection=NO;
    chooser.treatsFilePackagesAsDirectories=NO;
    chooser.directoryURL=[NSURL fileURLWithPath:@"/Applications" isDirectory:YES];
    // Use AppKit's extension filter; this keeps the existing macOS 13 build dependencies.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    chooser.allowedFileTypes=@[@"app"];
#pragma clang diagnostic pop
    __weak Desk *weakSelf=self;
    [chooser beginSheetModalForWindow:owner completionHandler:^(NSModalResponse result){
        if(result!=NSModalResponseOK || !chooser.URL)return;
        NSWorkspaceOpenConfiguration *config=[NSWorkspaceOpenConfiguration configuration];
        [NSWorkspace.sharedWorkspace openURLs:@[document] withApplicationAtURL:chooser.URL configuration:config
                             completionHandler:^(NSRunningApplication *application,NSError *error){
            if(!error)return;
            dispatch_async(dispatch_get_main_queue(),^{
                weakSelf.status.stringValue=[DL(@"ui.couldn_t_open") stringByAppendingString:error.localizedDescription];
            });
        }];
    }];
}
-(void)contextCopy:(id)sender { [self copySelectedFiles]; }
-(void)contextPaste:(id)sender { [self pasteSelectedFiles]; }
-(void)contextCut:(id)sender { [self cutSelectedFiles]; }
-(BOOL)validateMenuItem:(NSMenuItem *)item {
    SEL action=item.action;
    if(action==@selector(contextOpen:))return [self contextOpenEntry]!=nil;
    if(action==@selector(renameSelected:))return [self canRenameSelection];
    if(action==@selector(contextOpenWith:)){
        NSDictionary *entry=[self contextOpenEntry]; NSURL *url=entry[@"url"];
        return url.isFileURL && ![entry[@"folder"] boolValue] && !entry[@"volume"];
    }
    if(action==@selector(contextPaste:))return self.directory.isFileURL && fileURLs(NSPasteboard.generalPasteboard).count>0;
    if(action==@selector(showSelectedProperties:) || action==@selector(contextCopy:) || action==@selector(trashSelectedFiles:) || action==@selector(contextCut:))
        return self.selectedFileURLs.count>0;
    return YES;
}
-(void)pasteSelectedFiles {
    NSPasteboard *pb=NSPasteboard.generalPasteboard;
    NSInteger generation=pb.changeCount;
    BOOL moving=cutItems.count>0 && generation==cutChange;
    NSArray *urls=moving?cutItems:fileURLs(pb);
    if(!self.directory.isFileURL || !urls.count){NSBeep();return;}
    [self queueFileJob:urls into:self.directory moving:moving clipboard:generation];
}
-(id<NSPasteboardWriting>)tableView:(NSTableView *)t pasteboardWriterForRow:(NSInteger)row {
    if(row<0 || row>=(NSInteger)self.items.count)return nil;
    NSDictionary *entry=self.items[row];
    NSURL *url=entry[@"url"]; return url.isFileURL && !entry[@"volume"] && ![self.deletedPending containsObject:url.path]?url:nil;
}
#import "BrowserImageDesk.inc"
#import "BrowserPageDesk.inc"
-(NSURL *)copyTargetForRow:(NSInteger)row operation:(NSTableViewDropOperation *)operation {
    if(*operation==NSTableViewDropOn && row>=0 && row<(NSInteger)self.items.count) {
        NSDictionary *entry=self.items[row]; NSURL *u=entry[@"url"];
        if(u.isFileURL && [self.deletedPending containsObject:u.path])return nil;
        if(u.isFileURL && [entry[@"folder"] boolValue])return u;
    }
    *operation=NSTableViewDropOn;
    return self.directory.isFileURL?self.directory:nil;
}
-(NSURL *)copyTargetForNameDrag:(id<NSDraggingInfo>)drag row:(NSInteger *)row {
    if(row)*row=-1;
    if(!self.directory.isFileURL)return nil;
    if(![self.table.dragSpring holdsOpenAt:drag]){
        NSPoint point=[self.table convertPoint:drag.draggingLocation fromView:nil];
        NSInteger named=[self.table nameRowAtPoint:point];
        NSURL *folder=self.table.dragFolderAtRow?self.table.dragFolderAtRow(named):nil;
        if(folder){if(row)*row=named; return folder;}
    }
    return self.directory;
}
-(NSDragOperation)tableView:(NSTableView *)t validateDrop:(id<NSDraggingInfo>)info proposedRow:(NSInteger)row proposedDropOperation:(NSTableViewDropOperation)op {
    NSURL *dst=[self copyTargetForNameDrag:info row:&row];
    NSDragOperation operation=[self listerDropOperation:info into:dst];
    [self.table setNameDropFeedbackForRow:operation!=NSDragOperationNone?row:-1];
    if(operation==NSDragOperationNone)return operation;
    [t setDropRow:row dropOperation:NSTableViewDropOn];
    return operation;
}
-(BOOL)tableView:(NSTableView *)t acceptDrop:(id<NSDraggingInfo>)info row:(NSInteger)row dropOperation:(NSTableViewDropOperation)op {
    // AppKit's cached row can refer to a different directory after spring-opening.
    NSURL *dst=[self copyTargetForNameDrag:info row:NULL];
    return [self acceptListerDrop:info into:dst];
}

-(void)selectCopiedURLs:(NSArray<NSURL *> *)urls {
    if(!urls.count)return;
    NSSet *names=[NSSet setWithArray:[urls valueForKey:@"lastPathComponent"]];
    NSMutableIndexSet *matched=[NSMutableIndexSet indexSet];
    [self.items enumerateObjectsUsingBlock:^(NSDictionary *item,NSUInteger i,BOOL *stop){
        if([names containsObject:item[@"name"]])[matched addIndex:i];
    }];
    if(matched.count){
        [self.table selectRowIndexes:matched byExtendingSelection:NO];
        [self.table scrollRowToVisible:matched.firstIndex];
    }
}
-(void)refreshCopiedItems:(NSArray<NSURL *> *)urls {
    if(!self.pane.superview || !self.directory.isFileURL)return;
    [self navigate:self.directory remember:NO completion:^(BOOL ok){if(ok)[self selectCopiedURLs:urls];}];
}
-(void)showCopyStrip:(BOOL)show {
    NSScrollView *list=self.table.enclosingScrollView;
    const CGFloat reserved=67;
    if(!self.transferStrip && show){
        CGFloat w=NSWidth(self.pane.bounds);
        self.transferStrip=[[NSView alloc] initWithFrame:NSMakeRect(8,47,w-16,reserved)];
        self.transferStrip.autoresizingMask=NSViewWidthSizable;
        self.transferProgress=[[WBSegmentedProgress alloc] initWithFrame:NSMakeRect(4,33,w-192,12)];
        self.transferProgress.autoresizingMask=NSViewWidthSizable;
        [self.transferProgress setAccessibilityLabel:DL(@"ui.transfer_progress")];
        [self.transferStrip addSubview:self.transferProgress];
        self.transferAmounts=[NSTextField labelWithString:@""];
        self.transferCounts=[NSTextField labelWithString:@""];
        self.transferAmounts.frame=NSMakeRect(4,16,w-24,15); self.transferCounts.frame=NSMakeRect(4,1,w-188,15);
        for(NSTextField *label in @[self.transferAmounts,self.transferCounts]){
            label.font=[NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightRegular];
            label.lineBreakMode=NSLineBreakByTruncatingTail;
            label.autoresizingMask=NSViewWidthSizable;
            [self.transferStrip addSubview:label];
        }
        self.pauseButton=[self button:DL(@"ui.pause") action:@selector(toggleCopyPause:) frame:NSMakeRect(w-175,27,78,24) parent:self.transferStrip mask:NSViewMinXMargin];
        self.cancelCopyButton=[self button:DL(@"ui.cancel") action:@selector(cancelTransfer:) frame:NSMakeRect(w-94,27,73,24) parent:self.transferStrip mask:NSViewMinXMargin];
        self.queueCopyButton=[NSButton checkboxWithTitle:DL(@"ui.transfer_queue_checkbox") target:self action:@selector(toggleCopyQueue:)];
        self.queueCopyButton.frame=NSMakeRect(w-175,3,155,22);
        self.queueCopyButton.autoresizingMask=NSViewMinXMargin;
        [self.transferStrip addSubview:self.queueCopyButton];
        self.transferQueueStatus=[NSTextField labelWithString:@""];
        self.transferQueueStatus.frame=NSMakeRect(4,51,w-24,15);
        self.transferQueueStatus.font=[NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
        self.transferQueueStatus.lineBreakMode=NSLineBreakByTruncatingTail;
        self.transferQueueStatus.autoresizingMask=NSViewWidthSizable;
        [self.transferStrip addSubview:self.transferQueueStatus];
        [self.pane addSubview:self.transferStrip];
        NSRect f=list.frame; f.origin.y+=reserved; f.size.height-=reserved; list.frame=f;
    } else if(self.transferStrip && !show){
        [self.transferStrip removeFromSuperview]; self.transferStrip=nil; self.transferProgress=nil;
        self.transferAmounts=nil; self.transferCounts=nil; self.pauseButton=nil; self.cancelCopyButton=nil;
        self.queueCopyButton=nil; self.transferQueueStatus=nil;
        NSRect f=list.frame; f.origin.y-=reserved; f.size.height+=reserved; list.frame=f;
    }
    [self setPatternHiddenForTransfer:self.transferStrip!=nil];
}
-(void)displayTransferProgress:(WBTransferProgress)p {
    NSString *amountLine=nil;
    NSString *countLine=nil;
    if(p.moving) {
        amountLine=[NSString stringWithFormat:DL(@"ui.transfer_items_done"),(unsigned long)p.succeeded,(unsigned long)p.total];
    } else {
        NSString *written=[NSByteCountFormatter stringFromByteCount:(long long)MIN(p.written,(unsigned long long)LLONG_MAX) countStyle:NSByteCountFormatterCountStyleFile];
        NSString *total=p.known?[NSByteCountFormatter stringFromByteCount:(long long)MIN(p.planned,(unsigned long long)LLONG_MAX) countStyle:NSByteCountFormatterCountStyleFile]:@"?";
        amountLine=p.counting?DL(@"ui.transfer_counting"):[NSString stringWithFormat:DL(@"ui.transfer_written"),written,total];
    }
    if(p.finalizing)amountLine=[amountLine stringByAppendingFormat:@" · %@",DL(@"ui.transfer_finalizing")];
    if(p.moving) countLine=@"";
    else {
        unsigned long long finished=p.filesDone;
        wbAddTransferAmount(&finished,p.filesStaged);
        NSString *done=[NSString stringWithFormat:@"%llu",finished];
        NSString *total=p.known?[NSString stringWithFormat:@"%llu",p.filesTotal]:@"?";
        countLine=[NSString stringWithFormat:DL(@"ui.transfer_files_done"),done,total];
        if(p.filesStaged)
            countLine=[countLine stringByAppendingFormat:DL(@"ui.transfer_staged_files"),[NSString stringWithFormat:@"%llu",p.filesStaged]];
    }
    if(p.skipped || p.failed) {
        NSString *outcomes=[NSString stringWithFormat:DL(@"ui.transfer_outcomes"),(unsigned long)p.skipped,(unsigned long)p.failed];
        countLine=countLine.length?[countLine stringByAppendingFormat:@" · %@",outcomes]:outcomes;
    }
    self.transferAmounts.stringValue=amountLine;
    self.transferCounts.stringValue=countLine;
    self.transferAmounts.toolTip=amountLine;
    self.transferCounts.toolTip=countLine;
    [self.transferProgress updateFraction:wbTransferFraction(p) description:amountLine];
}
-(void)toggleCopyQueue:(NSButton *)sender {
    WBCopyJob *job=self.transferJob;
    if(!job || job.cancelled || self.copyMoving)return;
    BOOL requested=sender.state==NSControlStateValueOn;
    [job setQueueRequested:requested];
    if(job.recovery){job.recovery.requestedQueue=requested; wbRecoverySaveQueueChoice(job.recovery,requested);}
    self.pauseButton.title=DL(@"ui.pause");
    self.pauseButton.enabled=!requested;
}
-(void)cancelTransfer:(id)sender {
    if(!self.transferJob)return;
    [self.transferJob cancelJob]; if(self.cancelTransferDecision)[self closeFileDecision]; self.pauseButton.enabled=NO; self.cancelCopyButton.enabled=NO; self.queueCopyButton.enabled=NO;
    self.status.stringValue=DL(self.transferJob.smbShowingWait?@"recovery.smb_cancelling":@"ui.cancelling");
}
-(void)toggleCopyPause:(id)sender {
    if(!self.transferJob || self.transferJob.cancelled || self.transferJob.isQueued)return;
    BOOL paused=[self.transferJob togglePause];
    self.pauseButton.title=paused?DL(@"ui.resume"):DL(@"ui.pause");
    if(paused){ self.status.stringValue=DL(@"ui.pausing"); }
    else self.status.stringValue=DL(@"ui.resuming");
}
-(void)queueCopies:(NSArray<NSURL *> *)src into:(NSURL *)dir {
    [self queueFileJob:src into:dir moving:NO clipboard:-1];
}
-(void)queueFileJob:(NSArray<NSURL *> *)src into:(NSURL *)dir moving:(BOOL)moving clipboard:(NSInteger)generation {
    if(!dir.isFileURL)return;
    [self queueFileJob:src targets:@[dir] moving:moving clipboard:generation];
}
-(void)queueFileJob:(NSArray<NSURL *> *)src targets:(NSArray<NSURL *> *)dirs moving:(BOOL)moving clipboard:(NSInteger)generation {
    [self queueFileJob:src targets:dirs moving:moving clipboard:generation duplicating:NO];
}
-(BOOL)queueStagedListerCopies:(NSArray<NSURL *> *)src into:(NSURL *)dir stage:(WBExternalDropStage *)stage {
    if(!src.count || !dir.isFileURL || !stage || ![self canBeginExternalListerDrop])return NO;
    [self queueFileJob:src targets:@[dir] moving:NO clipboard:-1 duplicating:NO retainingStage:stage];
    return self.transferJob!=nil;
}
-(void)queueFileJob:(NSArray<NSURL *> *)src targets:(NSArray<NSURL *> *)dirs moving:(BOOL)moving clipboard:(NSInteger)generation duplicating:(BOOL)duplicating {
    [self queueFileJob:src targets:dirs moving:moving clipboard:generation duplicating:duplicating retainingStage:nil];
}
-(void)queueFileJob:(NSArray<NSURL *> *)src targets:(NSArray<NSURL *> *)dirs moving:(BOOL)moving clipboard:(NSInteger)generation duplicating:(BOOL)duplicating retainingStage:(WBExternalDropStage *)stage {
    if(!src.count || !dirs.count || (moving && dirs.count!=1))return;
    if(self.transferJob || self.deleteBusy || self.shortcutRenameBusy || self.fileDecisionIsConfirmation || self.externalDropPending){ NSBeep();return; }
    [self closeFileDecision];
    WBCopyRecovery *record=self.pendingCopyRecovery;
    if(!record && !moving && !duplicating && !stage && NSProcessInfo.processInfo.arguments.count==1) {
        NSError *journalError=nil;
        record=wbRecoveryNew(src,dirs,&journalError);
        if(!record){
            [self showFileIssue:DL(@"recovery.journal_error") detail:journalError.localizedDescription?:@""];
            return;
        }
    }
    WBCopyJob *job=[WBCopyJob new]; job.recovery=record; self.transferJob=job; self.copyMoving=moving;
    activeFileJobs++; job.total=src.count*dirs.count;
    [self showCopyStrip:YES];
    self.pauseButton.hidden=moving;
    self.queueCopyButton.hidden=moving;
    if(!moving)[job startQueueTracking];
    if(record.recovering && record.requestedQueue)[job setQueueRequested:YES];
    WBTransferProgress initial={.total=job.total,.counting=!moving,.moving=moving};
    job.transfer=initial; [self displayTransferProgress:initial];
    self.status.stringValue=DL(@"ui.queued");
    __weak Desk *weakSelf=self;
    __weak WBCopyJob *weakJob=job;
    NSSet *smbRoots=record && !moving?wbSMBCopyMountRoots():[NSSet set];
    if(smbRoots.count){
        job.smbWatch=[WBSMBCopyWatch new];
        job.smbWatch.changed=^(BOOL waiting){
            Desk *owner=weakSelf;WBCopyJob *live=weakJob;
            if(!owner || !live || owner.transferJob!=live)return;
            live.smbShowingWait=waiting;
            if(waiting) {
                NSString *message=DL(live.cancelled?@"recovery.smb_cancelling":@"recovery.smb_unconfirmed");
                owner.status.stringValue=message;owner.status.toolTip=message;
                owner.transferAmounts.stringValue=message;owner.transferAmounts.toolTip=message;
                [owner.transferProgress updateFraction:-1 description:message];
            } else if(!live.cancelled){
                owner.status.stringValue=DL(@"ui.copying");
                owner.status.toolTip=nil;
            }
        };
    }
    job.transferLane.changed=^(WBTransferQueueState state,NSUInteger position) {
        Desk *owner=weakSelf; WBCopyJob *live=weakJob;
        if(!owner || owner.transferJob!=live || live.cancelled)return;
        NSString *status=@"";
        switch(state){
            case WBTransferYielding: status=DL(@"ui.transfer_queue_yielding"); break;
            case WBTransferWaiting: status=[NSString stringWithFormat:DL(@"ui.transfer_queue_waiting"),(unsigned long)position]; break;
            case WBTransferRunning: if(live.isQueued)status=DL(@"ui.transfer_queue_running"); break;
            case WBTransferWaitingDecision: status=DL(@"ui.transfer_queue_decision"); break;
            case WBTransferUnqueued: break;
        }
        owner.transferQueueStatus.stringValue=status;
        owner.transferQueueStatus.toolTip=status;
        owner.queueCopyButton.state=live.isQueued?NSControlStateValueOn:NSControlStateValueOff;
        owner.pauseButton.enabled=!live.isQueued && state!=WBTransferWaitingDecision;
    };
    job.pausedAtBoundary=^{
        Desk *owner=weakSelf; WBCopyJob *live=weakJob;
        if(!owner || owner.transferJob!=live || !live.paused)return;
        owner.status.stringValue=DL(@"ui.pause");
    };
    job.cloudWaiting=^(BOOL waiting){
        dispatch_async(dispatch_get_main_queue(),^{
            Desk *owner=weakSelf; WBCopyJob *live=weakJob;
            if(!owner || owner.transferJob!=live || live.cancelled || live.paused)return;
            owner.status.stringValue=waiting?DL(@"ui.waiting_for_icloud_to_download"):DL(@"ui.copying");
        });
    };
    job.progress=^(WBTransferProgress p){
        Desk *owner=weakSelf; WBCopyJob *live=weakJob;
        if(!owner || owner.transferJob!=live || live.cancelled || live.smbShowingWait)return;
        [owner displayTransferProgress:p];
        if(!live.paused)
            owner.status.stringValue=[NSString stringWithFormat:@"%@: %lu/%lu",
                p.finalizing?DL(@"ui.transfer_finalizing"):moving?DL(@"ui.moving"):DL(@"ui.copying_2"),
                (unsigned long)p.done,(unsigned long)p.total];
    };
    [NSThread detachNewThreadWithBlock:^{ @autoreleasepool {
        if(!job.cancelled)[job report:YES];
        NSMutableDictionary<NSURL *,NSMutableArray<NSURL *> *> *byTarget=[NSMutableDictionary dictionary];
        NSMutableDictionary<NSURL *,NSMutableArray<NSURL *> *> *movedFrom=[NSMutableDictionary dictionary];
        NSMutableArray<NSURL *> *pending=[src mutableCopy];
        NSMutableSet<NSString *> *keys=[NSMutableSet set];
        NSMutableArray<NSURL *> *unique=[NSMutableArray array];
        NSString *why=nil;
        BOOL skipConflicts=NO,skipBusy=NO;
        NSMutableArray *reportRows=[NSMutableArray new];
        unsigned long long userSkippedFiles=0;
        for(NSURL *destination in dirs){
            NSString *key=destination.URLByResolvingSymlinksInPath.path ?: destination.path;
            if(!key || [keys containsObject:key])continue;
            [keys addObject:key]; [unique addObject:destination];
        }
        job.total=src.count*unique.count;
        NSError *startupError=nil;
        if(record && !record.recovering && !job.cancelled){
            NSMutableDictionary *ss=[NSMutableDictionary new],*dd=[NSMutableDictionary new];
            for(NSURL *u in src){if(job.cancelled)break; ss[u.path.stringByStandardizingPath]=wbRecoveryIdentity(u,YES);}
            for(NSURL *d in unique){if(job.cancelled)break; dd[d.path.stringByStandardizingPath]=wbRecoveryIdentity(d,NO);}
            record.state[@"sourceAnchors"]=ss;record.state[@"targetAnchors"]=dd;
            if(![record save:&startupError])job.recoveryPreserve=YES;
        }
        [job waitForQueueBoundary];
        if(!moving && !job.cancelled)wbBuildTransferPlan(src,unique.count,job);
        [job report:YES];
        for(NSURL *base in unique) {
            NSMutableArray *tasks=[NSMutableArray new];
            for(NSURL *source in src.reverseObjectEnumerator)
                [tasks addObject:@{@"source":source,@"target":base}];
            while(tasks.count) @autoreleasepool {
                NSDictionary *task=tasks.lastObject; [tasks removeLastObject];
                NSURL *u=task[@"source"],*dir=task[@"target"];
                [job waitForQueueBoundary]; [job waitIfPaused];
                if(job.cancelled)break;
                if(record && [wbRecoveryRow(job,u,dir)[@"phase"] isEqual:@"done"]){wbTransferResolved(job,2);continue;}
                NSError *error=startupError;
                if(!error)wbMergeGuardTask(job,task,&error);
                NSURL *out=nil; BOOL skipped=NO, expanded=NO;
                NSURL *reportDest=[dir URLByAppendingPathComponent:u.lastPathComponent];
                BOOL networkInterrupted=NO;
                do {
                const unsigned long long bytesBefore=job.bytes;
                if(record && !error) {
                    record.requestedQueue=job.isQueued;
                    wbRecoveryPrepare(job,u,dir,&error);
                }
                NSString *duplicateName=wbRecoveryRestoredName(job,u,dir);
                if(duplicating){
                    NSString *name=u.lastPathComponent; NSString *extension=name.pathExtension;
                    NSString *stem=extension.length?name.stringByDeletingPathExtension:name;
                    for(NSUInteger i=1;i<=10000;i++){
                        NSString *candidate=i==1?[NSString stringWithFormat:DL(@"keys.copy_name"),stem]:
                          [NSString stringWithFormat:DL(@"keys.numbered_copy_name"),stem,(unsigned long)i];
                        if(extension.length)candidate=[candidate stringByAppendingPathExtension:extension];
                        NSURL *probe=[dir URLByAppendingPathComponent:candidate];
                        struct stat occupied;
                        if(lstat(probe.fileSystemRepresentation,&occupied)==0)continue;
                        if(errno!=ENOENT){error=wbFileError(errno,probe);break;}
                        duplicateName=candidate;break;
                    }
                    if(!duplicateName && !error)error=copyError(DL(@"keys.duplicate_failed"));
                }
                NSURL *dest=[dir URLByAppendingPathComponent:duplicateName?:u.lastPathComponent];
                struct stat existing={0}, original={0};
                BOOL present=lstat(dest.fileSystemRepresentation,&existing)==0;
                int destError=present?0:errno;
                BOOL originalReady=lstat(u.fileSystemRepresentation,&original)==0;
                if(!originalReady && !error)error=wbFileError(errno,u);
                if(!present && destError!=ENOENT && !error)error=wbFileError(destError,dest);
                BOOL collision=!duplicating && present;
                reportDest=dest;
                if(!error && collision && original.st_dev==existing.st_dev && original.st_ino==existing.st_ino){
                    skipped=YES;break;
                }
                NSDictionary *receipt=wbRecoveryRow(job,u,dir);
                BOOL previouslyMerging=[receipt[@"phase"] isEqual:@"merging"];
                if(!error && previouslyMerging && !collision)error=wbRecError(@"recovery.changed");
                if(!error && !job.cancelled && collision){
                    NSString *recoveryDetail=wbRecoveryDecisionDetail(job,u,dir,dest);
                    BOOL directoryMerge=!moving && wbMergeDirectory(u,&original) && wbMergeDirectory(dest,&existing);
                    if(previouslyMerging && !directoryMerge){error=wbRecError(@"recovery.changed");break;}
                    NSString *alternative=recoveryDetail.length?nil:wbNextNumberedName(u,dir,nil);
                    __block NSInteger choice=0;
                    while(!job.cancelled){
                        if(!moving && !recoveryDetail.length && (skipConflicts || task[@"parent"] || previouslyMerging)){
                            if(directoryMerge){choice=4;break;}
                            if(wbVerifiedCopyDuplicate(u,dest,&original,&existing,job)){
                                skipped=YES;break;
                            }
                        }
                        NSArray *cards=@[wbTransferCard(u,original,YES),wbTransferCard(dest,existing,YES)];
                        dispatch_semaphore_t answer=dispatch_semaphore_create(0);
                        BOOL allowSkipAll=!moving && !skipConflicts && !task[@"parent"];
                        [job waitForQueueDecision:YES];
                        dispatch_async(dispatch_get_main_queue(),^{
                            if(job.cancelled || !self.pane.superview){dispatch_semaphore_signal(answer);return;}
                            [self showTransferConflict:cards alternative:alternative recoveryDetail:recoveryDetail allowSkipAll:allowSkipAll completion:^(NSInteger picked){ choice=picked; dispatch_semaphore_signal(answer); }];
                        });
                        while(dispatch_semaphore_wait(answer,dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC)) && !job.cancelled){}
                        [job waitForQueueDecision:NO]; [job waitForQueueBoundary]; [job waitIfPaused];
                        if(choice!=4 || moving || !allowSkipAll)break;
                        skipConflicts=YES;
                        choice=0; // Re-check this pair. A differing file still requires a decision below.
                    }
                    if(skipped)break;
                    if(job.cancelled || choice==0){[job cancelJob];break;}
                    if(choice==1){ skipped=YES;  break; }
                    if(choice==4 && directoryMerge){
                        NSArray *children=wbMergeCopyChildren(job,u,dir,dest,&error);
                        if(children){
                            for(NSDictionary *child in children.reverseObjectEnumerator)[tasks addObject:child];
                            job.total=job.total-1+children.count; expanded=YES;[job report:YES];
                        }
                        break;
                    }
                    if(choice==3){
                        if(!alternative){error=copyError(DL(@"ui.transfer_no_free_name"));break;}
                        duplicateName=alternative;
                        dest=[dir URLByAppendingPathComponent:alternative]; reportDest=dest;
                        collision=NO; present=NO;
                    }
                    if(!wbTransferPathUnchanged(u,&original) || !wbTransferPathUnchanged(dest,collision?&existing:NULL)){
                        error=copyError(DL(@"ui.the_destination_item_changed_after_confirmation_nothing_was_overwr"));
                        break;
                    }
                }
                BOOL smbRetryUsed=NO;
                BOOL onSMB=job.smbWatch && (wbSMBCopyPathOnShare(u,smbRoots) || wbSMBCopyPathOnShare(dir,smbRoots) ||
                    [receipt[@"source"][@"fs"] isEqual:@"smbfs"] || [receipt[@"volume"][@"fs"] isEqual:@"smbfs"]);
                for(;;) {
                // Crash journal should record chosen result immediately before this attempt, not
                // while the user is still deciding which destination name to use.
                BOOL observe=onSMB && !error && !job.cancelled;
                if(observe)[job.smbWatch begin];
                out=(error || job.cancelled)?nil:(moving?moveOneNamed(u,dir,duplicateName,collision?&existing:NULL,&error):
                                          copyOneNamed(u,dir,duplicateName,job,collision?&existing:NULL,&error));
                BOOL stalled=observe?[job.smbWatch finish]:NO;
                if(out)break;
                if(job.cancelled){
                    if(observe && (stalled || [wbRecoveryRow(job,u,dir)[@"phase"] isEqual:@"publishing"])){
                        job.smbUncertainCancel=YES;job.recoveryPreserve=YES;
                    }
                    break;
                }
                if(observe && error && (stalled || wbSMBCopyConnectivityError(error))){
                    networkInterrupted=YES;
                    if(smbRetryUsed){job.recoveryPreserve=YES;break;}
                    [job waitForQueueDecision:YES];
                    // If the syscall came back early with a network error, give the share the
                    // full wait interval. Cancellation only stops future worker activity.
                    if(!stalled){
                        NSString *waiting=DL(@"recovery.smb_waiting");
                        dispatch_async(dispatch_get_main_queue(),^{
                            if(self.transferJob==job && !job.cancelled){
                                job.smbShowingWait=YES;
                                self.status.stringValue=waiting; self.status.toolTip=waiting;
                                self.transferAmounts.stringValue=waiting; self.transferAmounts.toolTip=waiting;
                                [self.transferProgress updateFraction:-1 description:waiting];
                            }
                        });
                        CFTimeInterval until=CACurrentMediaTime()+wbSMBCopyWaitSeconds;
                        while(!job.cancelled && CACurrentMediaTime()<until)[NSThread sleepForTimeInterval:.10];
                    }
                    if(job.cancelled){job.smbUncertainCancel=YES;job.recoveryPreserve=YES;break;}
                    dispatch_semaphore_t response=dispatch_semaphore_create(0);
                    __block NSInteger again=0;
                    dispatch_async(dispatch_get_main_queue(),^{
                        if(job.cancelled || !self.pane.superview){dispatch_semaphore_signal(response);return;}
                        job.smbShowingWait=NO;
                        [self showTransferRetry:u reason:DL(@"recovery.smb_unconfirmed") openers:nil allowSkip:NO busy:NO
                                    completion:^(NSInteger choice){again=choice;dispatch_semaphore_signal(response);}];
                    });
                    while(dispatch_semaphore_wait(response,dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC)) && !job.cancelled){}
                    if(job.cancelled || again!=1){job.smbUncertainCancel=YES;job.recoveryPreserve=YES;[job cancelJob];break;}
                    [job waitForQueueDecision:NO]; [job waitForQueueBoundary]; [job waitIfPaused];
                    if(job.cancelled){job.smbUncertainCancel=YES;job.recoveryPreserve=YES;break;}
                    NSError *verificationError=nil;
                    [job.smbWatch begin];
                    WBSMBCopyOutcome result=wbSMBCopyCheckBeforeRetry(job,u,dir,dest,present?&existing:NULL,&verificationError);
                    [job.smbWatch finish];
                    if(job.cancelled){job.smbUncertainCancel=YES;job.recoveryPreserve=YES;break;}
                    if(result==WBSMBCopyAlreadyPublished){
                        WBTransferProgress verified=job.transfer;
                        verified.filesStaged=1;job.transfer=verified;
                        out=dest;error=nil;break;
                    }
                    if(result!=WBSMBCopyRetry){error=verificationError?:wbRecError(@"recovery.changed");break;}
                    smbRetryUsed=YES;
                    job.bytes=bytesBefore;
                    WBTransferProgress reset=job.transfer;reset.finalizing=NO;reset.filesStaged=0;job.transfer=reset;
                    [job report:YES];
                    error=nil;
                    continue;
                }
                if(!error)break;
                if(!originalReady || !wbRetryError(error,moving) ||
                   !wbTransferPathUnchanged(u,&original) || !wbTransferPathUnchanged(dest,present?&existing:NULL))break;
                // The failed attempt's bytes were written to its discarded staging area.
                job.bytes=bytesBefore;
                WBTransferProgress reset=job.transfer; reset.finalizing=NO; reset.filesStaged=0; job.transfer=reset;
                [job report:YES];
                NSString *reason=error.localizedDescription;
                BOOL busy=wbBusyError(error);
                if(!moving && busy && skipBusy){skipped=YES;break;}
                [job waitForQueueDecision:YES];
                NSString *openers=busy?wbVerifiedLocalOpeners(@[u,dest]):nil;
                dispatch_semaphore_t response=dispatch_semaphore_create(0);
                __block NSInteger tryAgain=0;
                dispatch_async(dispatch_get_main_queue(),^{
                    if(job.cancelled || !self.pane.superview){dispatch_semaphore_signal(response);return;}
                    [self showTransferRetry:u reason:reason openers:openers allowSkip:!moving busy:busy completion:^(NSInteger picked){tryAgain=picked;dispatch_semaphore_signal(response);}];
                });
                while(dispatch_semaphore_wait(response,dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC)) && !job.cancelled){}
                if(job.cancelled || !tryAgain){[job cancelJob];break;}
                [job waitForQueueDecision:NO];
                if(!moving && (tryAgain==2 || (tryAgain==3 && busy))){
                    if(tryAgain==3)skipBusy=YES;
                    skipped=YES;break;
                }
                [job waitForQueueBoundary]; [job waitIfPaused];
                if(job.cancelled)break;
                if(!wbTransferPathUnchanged(u,&original) || !wbTransferPathUnchanged(dest,present?&existing:NULL)){
                    error=copyError(DL(@"ui.the_destination_item_changed_after_confirmation_nothing_was_overwr"));
                    break;
                }
                error=nil;
                }
                } while(NO);
                if(expanded)continue;
                if(skipped){
                    NSError *persistError=nil;
                    BOOL persisted=wbRecoveryFinishItem(job,u,dir,&persistError);
                    if(!persisted && !why)why=persistError.localizedDescription;
                    if(!moving){
                        if(!persisted)wbAppendCopyReportTree(reportRows,u,reportDest,persistError.localizedDescription?:DL(@"ui.unknown"),job,0);
                        else {
                            WBTransferSize size=wbTransferMeasure(u,job);
                            wbAddTransferAmount(&userSkippedFiles,size.files);
                        }
                    }
                    wbTransferResolved(job,2);continue;
                }
                if(record && !out && !job.cancelled)job.recoveryPreserve=YES;
                if(out){
                    if(!byTarget[dir])byTarget[dir]=[NSMutableArray array];
                    [byTarget[dir] addObject:out];
                    if(moving){
                        [pending removeObject:u];
                        NSURL *from=u.URLByDeletingLastPathComponent;
                        if(![from.path isEqualToString:dir.path]){
                            if(!movedFrom[from])movedFrom[from]=[NSMutableArray array];
                            [movedFrom[from] addObject:u];
                        }
                    }
                } else if(!job.cancelled){
                    if(!why)why=[NSString stringWithFormat:@"%@: %@",drawerName(dir.path),error.localizedDescription?:DL(@"ui.couldn_t_save_the_file")];
                }
                if(!moving && !out && !job.cancelled){
                    // Don't start an unbounded walk of the disconnected share for a report.
                    if(networkInterrupted)wbAppendCopyReport(reportRows,u,reportDest,error.localizedDescription);
                    else wbAppendCopyReportTree(reportRows,u,reportDest,error.localizedDescription,job,0);
                }
                wbTransferResolved(job,out?1:0);
            }
        }
        [job finishQueue];
        wbRecoveryCloseJob(job);
        dispatch_async(dispatch_get_main_queue(),^{
            // Keep the staging owner alive through transfers and conflict decisions.
            (void)stage.directory;
            if(job.cancelled && self.fileDecisionIsConfirmation)[self closeFileDecision];
            job.progress=nil; job.pausedAtBoundary=nil; job.cloudWaiting=nil; self.transferJob=nil; activeFileJobs--; [self showCopyStrip:NO];
            if(moving && generation==cutChange && generation>=0 && generation==NSPasteboard.generalPasteboard.changeCount){
                cutItems=pending.count?[pending copy]:nil; if(!cutItems)cutChange=-1;
            }
            NSArray *localCopies=nil,*localMoves=nil;
            for(NSURL *dir in byTarget){
                wbInvalidateShareWork(dir.path); [folderCache removeObjectForKey:dir.path];
                if(self.didCopyItems)self.didCopyItems(dir,byTarget[dir]); else if(self.didCopy)self.didCopy(dir);
                if(wbSameListerURL(self.directory,dir))localCopies=byTarget[dir];
            }
            for(NSURL *from in movedFrom){
                wbInvalidateShareWork(from.path); [folderCache removeObjectForKey:from.path];
                if(self.didDelete)self.didDelete(from,movedFrom[from]);
                if(wbSameListerURL(self.directory,from))localMoves=movedFrom[from];
            }
            NSString *summary=wbTransferSummary(job.transfer,job.cancelled,job.discardedStaging);
            if(job.smbUncertainCancel)summary=[summary stringByAppendingFormat:@" · %@",DL(@"recovery.smb_unconfirmed")];
            if(!moving && (reportRows.count || userSkippedFiles)){
                NSString *(^count)(unsigned long long)=^NSString *(unsigned long long n){
                    return [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle];
                };
                NSString *reportSummary=[NSString stringWithFormat:DL(@"copy.report_counts"),
                    count(job.transfer.filesDone),count(userSkippedFiles),count(reportRows.count)];
                wbShowTransferReport(self.window,reportSummary,reportRows);
            }
            if(!self.pane.superview)return;
            void (^show)(BOOL)=^(BOOL ok){
                if(ok && localCopies.count)[self selectCopiedURLs:localCopies];
                if(ok || !self.fileSummaryUnavailable){self.status.stringValue=summary; self.status.toolTip=why;}
                if(job.transfer.failed && !job.cancelled && !self.fileDecisionIsConfirmation && (moving || !reportRows.count))
                    [self showFileIssue:summary detail:why?:DL(@"ui.couldn_t_complete_the_operation")];
            };
            if(localMoves.count)[self refreshAfterDeletion:localMoves completion:show];
            else if(localCopies.count)[self navigate:self.directory remember:NO completion:show];
            else show(YES);
        });
    }}];
}

#import "TransferDecisions.inc"

-(void)closeFileDecision {
    if(!self.fileDecision)return;
    WBFileDecision *old=self.fileDecision;
    NSResponder *responder=self.window.firstResponder;
    BOOL heldFocus=responder==old || ([responder isKindOfClass:NSView.class] && [(NSView *)responder isDescendantOf:old]);
    BOOL wasOverlay=self.fileDecisionIsConfirmation;
    dispatch_block_t abandon=self.cancelTransferDecision; self.cancelTransferDecision=nil;
    [old removeFromSuperview]; self.fileDecision=nil; self.fileDecisionIsConfirmation=NO;
    if(abandon)abandon();
    if(!wasOverlay){
        NSScrollView *list=self.table.enclosingScrollView;
        NSRect f=list.frame; f.origin.y-=66; f.size.height+=66; list.frame=f;
    }
    if(heldFocus)[self.window makeFirstResponder:self.table];
}
-(void)showFileDecision:(NSString *)title detail:(NSString *)detail buttons:(NSArray<NSString *> *)titles action:(void (^)(NSInteger))action focus:(BOOL)focus {
    NSResponder *r=self.window.firstResponder;
    BOOL focusHere=focus && (!r || r==self.window || r==self.fileDecision ||
          ([r isKindOfClass:NSView.class] && [(NSView *)r isDescendantOf:self.pane]));
    [self closeFileDecision];
    if(!self.pane.superview)return;
    self.fileDecisionIsConfirmation=focus;
    CGFloat paneW=NSWidth(self.pane.bounds), paneH=NSHeight(self.pane.bounds);
    CGFloat w=focus?MIN(420,paneW-14):paneW-14; NSPoint at=NSMakePoint(7,48);
    if(focus){
        at.x=MAX(7,MIN(self.deleteAnchor.x-8,paneW-w-7));
        at.y=MAX(7,MIN(self.deleteAnchor.y-78,paneH-73));
    }
    WBFileDecision *strip=[[WBFileDecision alloc] initWithFrame:NSMakeRect(at.x,at.y,w,66)];
    strip.autoresizingMask=focus?NSViewMinYMargin|NSViewMaxYMargin|NSViewMinXMargin|NSViewMaxXMargin:NSViewWidthSizable;
    if(focus){
        strip.wantsLayer=YES; strip.layer.shadowOpacity=0.25; strip.layer.shadowRadius=5; strip.layer.shadowOffset=CGSizeMake(0,-2);
    }
    wbThemePaint(strip,wbThemeColor(WBThemeWarning),YES);
    NSTextField *head=label(title,12,NSFontWeightBold,wbThemeColor(WBThemeWarningInk),NSMakeRect(8,45,w-16,17));
    head.autoresizingMask=NSViewWidthSizable; head.lineBreakMode=NSLineBreakByTruncatingTail;
    head.toolTip=title; [strip addSubview:head];
    if(detail.length){
        NSTextField *line=label(detail,11,NSFontWeightRegular,wbThemeColor(WBThemeWarningInk),NSMakeRect(8,27,w-16,16));
        line.autoresizingMask=NSViewWidthSizable; line.lineBreakMode=NSLineBreakByTruncatingTail;
        line.toolTip=detail; [strip addSubview:line];
    }
    NSMutableArray *actions=[NSMutableArray array];
    CGFloat right=w-8;
    for(NSInteger i=(NSInteger)titles.count-1;i>=0;i--){
        CGFloat width=MAX(85,MIN(145,titles[i].length*7.5+22));
        NSButton *btn=[NSButton buttonWithTitle:titles[i] target:strip action:@selector(performChoice:)];
        btn.tag=i; btn.bezelStyle=NSBezelStyleRounded; btn.frame=NSMakeRect(right-width,1,width,25);
        btn.autoresizingMask=NSViewMinXMargin;
        [strip addSubview:btn]; [actions insertObject:btn atIndex:0]; right-=width+7;
    }
    strip.actions=actions; strip.handleChoice=action;
    [strip selectChoice:0]; self.fileDecision=strip;
    if(!focus){
        NSScrollView *list=self.table.enclosingScrollView;
        NSRect f=list.frame; f.origin.y+=66; f.size.height=MAX(1,f.size.height-66); list.frame=f;
    }
    [self.pane addSubview:strip positioned:NSWindowAbove relativeTo:nil]; if(focusHere)[self.window makeFirstResponder:strip];
}

-(void)showMissingTargetHint {
    [self.targetHint removeFromSuperview]; self.targetHint=nil;
    if(!self.pane.superview)return;
    NSString *message=DL(@"ui.no_target_selected");
    CGFloat width=MAX(160,MIN(420,NSWidth(self.pane.bounds)-14));
    NSPoint mouse=[self.pane convertPoint:self.window.mouseLocationOutsideOfEventStream fromView:nil];
    WBPassiveHint *hint=[[WBPassiveHint alloc] initWithFrame:NSZeroRect];
    hint.stringValue=message; hint.font=[NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    hint.textColor=NSColor.whiteColor; hint.editable=NO; hint.selectable=NO; hint.bordered=NO;
    hint.drawsBackground=NO; hint.cell.wraps=YES; hint.lineBreakMode=NSLineBreakByWordWrapping;
    hint.accessibilityLabel=message;
    NSSize textSize=[hint.cell cellSizeForBounds:NSMakeRect(0,0,width-18,160)];
    CGFloat height=MAX(35,ceil(textSize.height)+12);
    CGFloat x=MAX(7,MIN(mouse.x-8,NSWidth(self.pane.bounds)-width-7));
    CGFloat y=MAX(7,MIN(mouse.y-height-9,NSHeight(self.pane.bounds)-height-7));
    hint.frame=NSMakeRect(x,y,width,height);
    wbThemePaint(hint,wbThemeColor(WBThemeToolbarHint),NO); hint.layer.cornerRadius=4;
    self.targetHint=hint; [self.pane addSubview:hint positioned:NSWindowAbove relativeTo:nil];
    __weak Desk *owner=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,4*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        if(owner.targetHint!=hint)return;
        [hint removeFromSuperview]; owner.targetHint=nil;
    });
}

-(void)showFileIssue:(NSString *)title detail:(NSString *)detail {
    if(self.fileDecisionIsConfirmation || self.transferJob)return;
    __weak Desk *weakSelf=self;
    [self showFileDecision:title detail:detail buttons:@[DL(@"ui.close")] action:^(NSInteger n){ [weakSelf closeFileDecision]; } focus:NO];
}
-(void)showPermanentConfirmation:(NSArray<NSDictionary *> *)records noTrash:(BOOL)noTrash {
    NSArray *remaining=[records copy];
    __weak Desk *weakSelf=self;
    NSString *title=DL(@"ui.delete_permanently_this_can_t_be_undone");
    NSString *names=wbDeleteNames(remaining);
    NSString *detail=noTrash?[NSString stringWithFormat:@"%@ · %@",names,DL(@"ui.couldn_t_move_to_trash_on_this_smb_share")]:names;
    [self showFileDecision:title detail:detail buttons:@[DL(@"ui.cancel"),DL(@"ui.delete_permanently_2")]
                   action:^(NSInteger choice){
        [weakSelf closeFileDecision];
        if(choice==1)[weakSelf runDeletion:remaining permanent:YES];
    } focus:YES];
}
-(void)runDeletion:(NSArray<NSDictionary *> *)records permanent:(BOOL)permanent {
    if(!records.count || self.deleteBusy || self.transferJob)return;
    self.deleteBusy=YES;
    NSURL *shown=self.directory;
    NSUInteger launchRevision=self.revision;
    self.status.stringValue=permanent?DL(@"ui.deleting"):DL(@"ui.moving_to_trash"); activeFileJobs++;
    dispatch_async(copyQueue,^{
        NSUInteger done=0; NSString *why=nil;
        NSMutableArray<NSDictionary *> *smbFailures=[NSMutableArray array];
        NSMutableDictionary<NSURL *,NSMutableArray<NSURL *> *> *changed=[NSMutableDictionary dictionary];
        for(NSDictionary *record in records) @autoreleasepool {
            NSURL *url=record[@"url"];
            if(!wbDeleteIdentityMatches(record)){
                if(!why)why=DL(@"ui.the_file_changed_after_it_was_selected_nothing_with_that_name_was");
                continue;
            }
            NSError *err=nil;
            BOOL ok=permanent?[NSFileManager.defaultManager removeItemAtURL:url error:&err]:
                             [NSFileManager.defaultManager trashItemAtURL:url resultingItemURL:nil error:&err];
            if(ok){
                done++; NSURL *parent=url.URLByDeletingLastPathComponent;
                if(!changed[parent])changed[parent]=[NSMutableArray array];
                [changed[parent] addObject:url];
            }
            else {
                if(!why)why=err.localizedDescription?:DL(@"ui.couldn_t_finish_the_operation");
                if(!permanent && [record[@"smb"] boolValue] && wbTrashUnavailable(err) && wbDeleteIdentityMatches(record))
                    [smbFailures addObject:record];
            }
        }
        dispatch_async(dispatch_get_main_queue(),^{
            self.deleteBusy=NO; activeFileJobs--;
            for(NSURL *parent in changed){
                wbInvalidateShareWork(parent.path); [folderCache removeObjectForKey:parent.path]; if(self.didDelete)self.didDelete(parent,changed[parent]);
            }
            if(!self.pane.superview)return;
            NSString *msg=[NSString stringWithFormat:DL(@"ui.lu_of_lu"),permanent?DL(@"ui.deleted_permanently"):DL(@"ui.moved_to_trash"),
                            (unsigned long)done,(unsigned long)records.count];
            BOOL stillHere=self.revision==launchRevision && [shown.path isEqualToString:self.directory.path];
            void (^result)(BOOL)=^(BOOL ok) {
                if(self.fileDecisionIsConfirmation)return;
                if(self.revision==launchRevision && ok) self.status.stringValue=msg;
                if(!permanent && stillHere && self.revision==launchRevision && smbFailures.count)
                    [self showPermanentConfirmation:smbFailures noTrash:YES];
                else if(why)[self showFileIssue:msg detail:why];
            };
            NSArray *removed=nil;
            for(NSURL *parent in changed)if(wbSameListerURL(self.directory,parent)){removed=changed[parent];break;}
            if(removed.count)[self refreshAfterDeletion:removed completion:result]; else result(YES);
        });
    });
}
-(void)trashSelectedFiles:(id)sender { [self prepareDeletion:NO]; }
-(void)deletePermanently:(id)sender {
    if(!self.fileDecisionIsConfirmation)[self.window makeFirstResponder:self.table];
    [self prepareDeletion:YES];
}
-(void)prepareDeletion:(BOOL)permanent {
    NSPoint anchor=[self.pane convertPoint:self.window.mouseLocationOutsideOfEventStream fromView:nil];
    if(![self prepareDeletionOfURLs:self.selectedFileURLs permanent:permanent anchor:anchor])NSBeep();
}
-(BOOL)prepareDeletionOfURLs:(NSArray<NSURL *> *)rawURLs permanent:(BOOL)permanent anchor:(NSPoint)anchor {
    if(!rawURLs.count || !self.pane.superview || self.deleteBusy || self.transferJob || self.fileDecisionIsConfirmation)return NO;
    NSMutableSet<NSString *> *seen=[NSMutableSet set];
    NSMutableArray<NSURL *> *exact=[NSMutableArray arrayWithCapacity:rawURLs.count];
    for(NSURL *url in rawURLs){
        NSString *path=url.path;
        if(!url.isFileURL || ![path hasPrefix:@"/"] || [path isEqualToString:@"/"])return NO;
        if([seen containsObject:path])continue;
        [seen addObject:path];
        [exact addObject:url];
    }
    NSArray<NSURL *> *urls=[exact copy];
    [self closeFileDecision];
    self.deleteAnchor=anchor;
    self.deleteBusy=YES; NSUInteger ticket=self.revision;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        NSMutableArray<NSDictionary *> *snapshot=[NSMutableArray array];
        for(NSURL *u in urls){ NSDictionary *identity=wbDeleteIdentity(u); if(identity)[snapshot addObject:identity]; }
        dispatch_async(dispatch_get_main_queue(),^{
            self.deleteBusy=NO;
            if(!self.pane.superview || self.revision!=ticket)return;
            if(snapshot.count!=urls.count){
                [self showFileIssue:DL(@"ui.can_t_access_the_selection") detail:DL(@"ui.nothing_was_deleted_refresh_the_list_and_select_the_items_again")];return;
            }
            if(permanent)[self showPermanentConfirmation:snapshot noTrash:NO];
            else [self runDeletion:snapshot permanent:NO];
        });
    });
    return YES;
}
-(void)showSelectedProperties:(id)sender {
    if(self.window.attachedSheet || !self.pane.window || !self.table.selectedRowIndexes.count){NSBeep();return;}
    [self.propertiesPopover close];
    NSMutableArray<NSDictionary *> *rows=[NSMutableArray array];
    [self.table.selectedRowIndexes enumerateIndexesUsingBlock:^(NSUInteger i,BOOL *stop){
        if(i>=self.items.count)return;
        NSDictionary *item=self.items[i]; NSURL *url=item[@"url"];
        if(url.isFileURL && [self.deletedPending containsObject:url.path])return;
        NSNumber *size=item[@"size"]; NSDictionary *computed=url.path?self.sizes[url.path]:nil;
        BOOL partial=NO;
        if(!size && computed){size=computed[@"bytes"];partial=[computed[@"partial"] boolValue];}
        NSString *sizeText=size?[NSByteCountFormatter stringFromByteCount:size.longLongValue countStyle:NSByteCountFormatterCountStyleFile]:DL(@"ui.unknown");
        if(partial)sizeText=[@"≥ " stringByAppendingString:sizeText];
        NSString *ext=url.pathExtension.lowercaseString;
        NSString *kind=nil;
        if([item[@"volume"] boolValue])kind=DL(@"ui.drive");
        else if([item[@"folder"] boolValue])kind=DL(@"ui.folder");
        else if([ext isEqualToString:@"dmg"])kind=DL(@"ui.info_disk_image");
        else if([ext isEqualToString:@"jpg"] || [ext isEqualToString:@"jpeg"])kind=DL(@"ui.info_jpeg");
        else if(ext.length){UTType *type=[UTType typeWithFilenameExtension:ext]; if(type && !type.dynamic)kind=type.localizedDescription;}
        if(!kind.length)kind=[item[@"package"] boolValue]?DL(@"ui.package"):DL(@"ui.file");
        NSMutableDictionary *row=[@{@"title":item[@"name"]?:url.lastPathComponent?:@"—",@"kind":kind,@"sizeText":sizeText,@"partial":@(partial)} mutableCopy];
        if(size)row[@"bytes"]=size;
        if(item[@"date"])row[@"date"]=item[@"date"];
        [rows addObject:row];
    }];
    if(!rows.count){NSBeep();return;}
    uint64_t total=0; BOOL exact=YES, haveSize=NO;
    NSMutableArray *lines=[NSMutableArray arrayWithCapacity:rows.count];
    for(NSDictionary *row in rows){
        NSNumber *bytes=row[@"bytes"]; uint64_t n=bytes.unsignedLongLongValue;
        if(UINT64_MAX-total<n){total=UINT64_MAX;exact=NO;}else total+=n;
        if(bytes)haveSize=YES;
        if(!bytes || [row[@"partial"] boolValue])exact=NO;
        NSMutableString *line=[NSMutableString stringWithFormat:@"%@\n%@ · %@",row[@"title"],row[@"kind"],row[@"sizeText"]];
        if(rows.count==1 && row[@"date"])[line appendFormat:@" · %@",[NSDateFormatter localizedStringFromDate:row[@"date"] dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle]];
        [lines addObject:line];
    }
    CGFloat width=380,height=MIN(284,MAX(72,rows.count*43+18));
    NSViewController *vc=[NSViewController new];
    NSView *content=[[NSView alloc] initWithFrame:NSMakeRect(0,0,width,height+65)]; vc.view=content;
    NSTextField *header=[NSTextField labelWithString:[NSString localizedStringWithFormat:DL(@"ui.info_selected_lu"),(unsigned long)rows.count]];
    header.font=[NSFont boldSystemFontOfSize:13]; header.frame=NSMakeRect(14,height+37,width-28,19); [content addSubview:header];
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(13,42,width-26,height-6)];
    scroll.drawsBackground=NO; scroll.hasVerticalScroller=YES; scroll.autohidesScrollers=YES;
    NSTextView *view=[[NSTextView alloc] initWithFrame:NSMakeRect(0,0,NSWidth(scroll.contentView.bounds),height)];
    view.drawsBackground=NO; view.editable=NO; view.selectable=YES; view.verticallyResizable=YES;
    view.autoresizingMask=NSViewWidthSizable; view.textContainer.widthTracksTextView=YES;
    view.font=[NSFont systemFontOfSize:13]; view.textColor=NSColor.labelColor;
    view.string=[lines componentsJoinedByString:@"\n\n"]; scroll.documentView=view; [content addSubview:scroll];
    NSString *number=[NSByteCountFormatter stringFromByteCount:(long long)MIN(total,(uint64_t)LLONG_MAX) countStyle:NSByteCountFormatterCountStyleFile];
    NSTextField *footer=[NSTextField wrappingLabelWithString:[NSString localizedStringWithFormat:DL(exact?@"ui.info_size_total":@"ui.info_size_known"),haveSize?number:@"—"]];
    footer.font=[NSFont systemFontOfSize:12 weight:NSFontWeightSemibold]; footer.frame=NSMakeRect(14,8,width-28,29); [content addSubview:footer];
    NSPopover *pop=[NSPopover new]; pop.behavior=NSPopoverBehaviorTransient; pop.animates=NO;
    pop.contentViewController=vc;pop.contentSize=content.frame.size; self.propertiesPopover=pop;
    NSRect anchor=[self.table rectOfRow:self.table.selectedRow];
    anchor=NSIntersectionRect(anchor,self.table.visibleRect);
    if(NSIsEmptyRect(anchor))anchor=self.table.visibleRect;
    [pop showRelativeToRect:anchor ofView:self.table preferredEdge:NSMaxXEdge];
}
-(void)openDouble:(id)sender { [self openRow:self.table.clickedRow]; }
-(void)openCurrent:(id)sender { [self openRow:self.table.selectedRow]; }
-(void)openRow:(NSInteger)row {
    if (self.loading || row<0 || row>=(NSInteger)self.items.count) return;
    NSDictionary *entry=self.items[row]; NSURL *u=entry[@"url"];
    if(u.isFileURL && [self.deletedPending containsObject:u.path])return;
    if(entry[@"networkServer"] || entry[@"networkManual"]){ [self openSMBRow:entry]; return; }
    if ([entry[@"folder"] boolValue]) { [self navigate:u remember:YES completion:nil]; return; }
    if (self.smoke) { self.testOpened=u; return; }
    if (![NSWorkspace.sharedWorkspace openURL:u]) self.status.stringValue=[DL(@"ui.couldn_t_open") stringByAppendingString:entry[@"name"]];
    else if([@[@"zip",@"rar",@"7z",@"tar",@"gz",@"bz2",@"xz",@"tgz"] containsObject:u.pathExtension.lowercaseString]){
        NSUInteger revision=self.revision;
        __weak Desk *owner=self;
        for(NSNumber *delay in @[@1,@3,@8]){
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(delay.doubleValue*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
                Desk *desk=owner;
                if(!desk || desk.revision!=revision || !desk.pane.superview)return;
                // Local listings receive a filesystem event; poll an open network lister briefly after handing off an archive.
                if(!desk.folderWatch || wbShareForPath(desk.directory.path,wbMountedShares))[desk requestAutoRefresh];
            });
        }
    }
}
-(void)finish:(BOOL)ok text:(const char *)text {
    fprintf(ok?stdout:stderr,"%s %s\n",ok?"OK":"FAIL",text); exit(ok?0:1);
}
-(void)smokeAt:(NSURL *)u {
    [self navigate:u remember:NO completion:^(BOOL ok){
        NSArray *names=[self.items valueForKey:@"name"];
        if (!ok || self.table.numberOfColumns!=3 || !self.items[1][@"date"] || !self.items[1][@"size"] || ![names isEqualToArray:@[@"Szuflada",@"Etykiety A4.pdf",@"Program.app"]] ||
            self.table.numberOfRows!=3 || !self.window.isVisible || NSHeight(self.table.enclosingScrollView.frame)<200)
            [self finish:NO text:"okno lub lista"];
        [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
        NSEvent *event=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0
                 timestamp:0 windowNumber:self.window.windowNumber context:nil
                 characters:@"\r" charactersIgnoringModifiers:@"\r" isARepeat:NO keyCode:36];
        [self.table keyDown:event];
        if (![self.testOpened.lastPathComponent isEqualToString:@"Etykiety A4.pdf"]) [self finish:NO text:"Return na PDF"];
        [self openRow:0];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC/3),dispatch_get_main_queue(),^{
            if (![self.directory.lastPathComponent isEqualToString:@"Szuflada"] || self.loading ||
                self.items.count!=0 || !self.backButton.enabled) [self finish:NO text:"wejscie do szuflady"];
            [self goBack:nil];
            if (self.items.count!=3 || self.loading) [self finish:NO text:"natychmiastowy cache RAM"];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC/3),dispatch_get_main_queue(),^{
                [self finish:(self.items.count==3 && !self.loading && !self.backButton.enabled)
                        text:"okno, lista, Return na PDF, szuflada i Wstecz"];
            });
        });
    }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,6*NSEC_PER_SEC),dispatch_get_main_queue(),^{ [self finish:NO text:"timeout"]; });
}
@end


// Do not make the main Workbench window key when the app switcher is clicked.
@interface RunningAppButton : NSButton
@property NSRunningApplication *runningApp;
@end
@implementation RunningAppButton
-(BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
-(BOOL)needsPanelToBecomeKey { return NO; }
-(void)rightMouseDown:(NSEvent *)event {
    if(self.menu){[NSMenu popUpContextMenu:self.menu withEvent:event forView:self];return;}
    [super rightMouseDown:event];
}
-(void)updateTrackingAreas {
    for(NSTrackingArea *t in self.trackingAreas.copy)[self removeTrackingArea:t];
    [super updateTrackingAreas];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
           options:NSTrackingMouseEnteredAndExited|NSTrackingActiveAlways|NSTrackingInVisibleRect owner:self userInfo:nil]];
}
-(void)mouseEntered:(NSEvent *)e { wbThemePaint(self,wbThemeColor(WBThemeRailHover),NO); }
-(void)mouseExited:(NSEvent *)e { wbThemePaint(self,wbThemeColor(WBThemeRailSlot),NO); }

@end

@interface RunningAppPanel : NSPanel
@end
@implementation RunningAppPanel
-(BOOL)canBecomeKeyWindow { return NO; }
-(BOOL)canBecomeMainWindow { return NO; }
@end

// Text is printed directly on the desktop like the disk gauges. If it
// fits, let clicks through; only an overflow list needs mouse scrolling.
@interface WBShortcutOverlay : NSScrollView
@end
@implementation WBShortcutOverlay
-(NSView *)hitTest:(NSPoint)point {
    return self.hasVerticalScroller?[super hitTest:point]:nil;
}
@end

@interface WorkbenchApp : NSObject <NSApplicationDelegate,NSWindowDelegate>
@property WBWindow *window;
@property NSView *desktop;
@property SidebarSurface *sidebar;
@property NSScrollView *sidebarScroll;
@property NSView *taskLayoutDock;
@property NSScrollView *taskLayoutScroll;
@property NSTextField *taskLayoutHeading;
@property NSTextField *taskLayoutCountField;
@property NSView *settingsDocument;
@property NSObject *currentTaskLayoutOwner,*pendingTaskLayoutProbe;
-(void)rebuildTaskLayoutDock;
-(void)layoutTaskLayoutDock;
@property NSScrollView *dockScroll;
@property RunningAppPanel *floatingDock;
@property NSMenuItem *fillDesktopMenu,*mainWindowButtonsMenu;
@property NSMenu *themeMenu,*systemPanelMenu;
@property BOOL nativeFullscreenTransition111;
@property WBThemeSurface *dockContainer;
@property NSButton *dockAutoHideCheck,*dockPinCheck;
@property BOOL fillDesktopEnabled, adjustingDesktop;
@property NSPanel *settingsPanel;
@property NSPanel *networkConnectPanel;
@property NSTextField *networkConnectAddress,*networkConnectStatus;
@property NSButton *networkConnectButton,*networkFavoriteAdd,*networkFavoriteRemove;
@property NSPopUpButton *networkConnectFavorites;
@property NSURL *networkMountURL;
@property BOOL networkConnectBusy;
@property(copy) NSString *networkConnectDraft;
@property NSPanel *appearancePanel;
@property BOOL appearanceEditingCustom;
@property NSSlider *appearanceWallpaperOpacity;
@property NSTextField *appearanceOpacityValue;
@property CGFloat appearanceOriginalOpacity;
@property NSArray<NSColorWell *> *appearanceWells;
@property NSTextField *appearanceWallpaperLabel;
@property NSString *appearanceWallpaperPath;
@property NSImage *appearanceOriginalWallpaper;
@property NSTimer *dockHoverTimer;
@property BOOL dockIsHovered;
-(NSDictionary *)displayPreferences;
-(void)layoutDisplayStatus;
@property NSMenu *shortcutCheatMenu;
@property NSScrollView *shortcutCheat;
@property(weak) WBStatusView *volumeStatus;
@property NSPopUpButton *dragSpringDelayPicker,*listerSortPicker;
@property NSPopUpButton *listerFontFamilyPicker;
@property NSButton *restoreListersCheck,*showStarterLayoutCheck,*listerActionHintsCheck,*listerDriveHintsCheck;
@property BOOL trackListerSession;
@property NSTextField *widthField,*heightField,*settingsPathLabel,*settingsHint,*drawerCountField,*languageHint;
@property NSPopUpButton *languagePicker;
@property NSString *settingsPath;
@property NSRect savedDesktopFrame;
@property NSWindowStyleMask ordinaryStyle;
@property BOOL floatingDockEnabled, dockSuspended;
@property NSView *dock;
@property NSArray<NSRunningApplication *> *dockApps;
@property NSArray<NSDictionary *> *shareRows;
@property NSMutableArray<Desk *> *drawers;
@property(weak) Desk *active;
@property(weak) Desk *pairA,*pairB;
@property NSMenuItem *pairMenu;
@property NSInteger expectedShares;
@property NSMutableSet<NSString *> *launcherWindowIDs;
@property NSUInteger shareRevision;
@property NSMutableSet<NSString *> *unmountingShares;
-(void)requestUnmountShare:(NSString *)path expectedID:(NSData *)expected;
@property NSTimer *shareScanTimer;
@property NSMutableDictionary<NSString *,NSDictionary *> *shareScanned;
@end
@implementation WorkbenchApp
#import "ListerShortcutApp.inc"
#import "Appearance111.inc"
#import "MainWindow111.inc"
-(NSURL *)work {
    NSString *p=[NSUserDefaults.standardUserDefaults stringForKey:@"WorkFolder"];
    return [NSURL fileURLWithPath:p.length?p:NSHomeDirectory() isDirectory:YES];
}
-(NSButton *)button:(NSString *)name action:(SEL)action frame:(NSRect)f parent:(NSView *)parent mask:(NSAutoresizingMaskOptions)mask {
    NSButton *b=[NSButton buttonWithTitle:name target:self action:action];
    b.frame=f; b.autoresizingMask=mask; b.bezelStyle=NSBezelStyleRounded;
    b.font=[NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    [parent addSubview:b]; return b;
}
-(void)sidebarLabel:(NSString *)title y:(CGFloat)y {
    [self.sidebar addSubview:label(title,10,NSFontWeightBold,wbThemeColor(WBThemeSidebarHeading),NSMakeRect(13,y,153,16))];
}
-(void)sidebarButton:(NSString *)name icon:(NSString *)icon color:(NSColor *)color action:(SEL)action y:(CGFloat)y tag:(NSInteger)tag path:(NSString *)path gear:(BOOL)gear {
    WBActionButton *b;
    if(action==@selector(openPinnedProgram:)){
        b=[[WBPinnedButton alloc] initWithFrame:NSMakeRect(8,y,159,34)];
        b.title=name; b.target=self; b.action=action;
        b.font=[NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
        [self.sidebar addSubview:b];
    } else b=actionButton(name,self,action,NSMakeRect(8,y,159,34),self.sidebar,0);
    b.launcher=action==@selector(openPinnedProgram:);
    if(gear)b.secondaryAction=@selector(editCustom:);
    else if(action==@selector(openPinnedProgram:))b.secondaryAction=@selector(pinnedProgramMenu:);
    else if(action==@selector(openShare:))b.secondaryAction=@selector(networkShareMenu:);
    b.bezelStyle=NSBezelStyleRegularSquare; b.alignment=NSTextAlignmentLeft; b.lineBreakMode=NSLineBreakByTruncatingMiddle;
    b.image=[[NSImage imageWithSystemSymbolName:icon accessibilityDescription:nil]
             imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:16 weight:NSFontWeightMedium]];
    b.imagePosition=NSImageLeading; b.contentTintColor=color; b.tag=tag; b.identifier=path; b.toolTip=path?:name;
    if(action==@selector(openPinnedProgram:)){
        b.toolTip=DL(@"ui.pin_reorder_tooltip");
        NSString *appPath=[self pinnedProgramForID:path][@"path"];
        if(appPath.length && !wbShareForPath(appPath,wbMountedShares))wbDecoratePinnedButton(b,appPath);
    }
    else if(gear)b.toolTip=[NSString stringWithFormat:DL(@"ui.right_click_to_assign_a_folder"),path?:name];
}
-(NSString *)pathForSlot:(NSInteger)slot {
    NSString *key=[NSString stringWithFormat:@"Drawer%ldPath",(long)slot];
    return [NSUserDefaults.standardUserDefaults stringForKey:key];
}
-(NSInteger)drawerCount {
    NSNumber *n=[[self settingsDefaults111] objectForKey:@"VisibleDrawers"];
    return n?MAX(0,MIN(64,n.integerValue)):12;
}
-(void)layoutSidebar {
    if(!self.sidebar)return;
    if([self.sidebar isKindOfClass:WBPinnedShelf.class])[(WBPinnedShelf *)self.sidebar clearInsertion];
    NSPoint pos=self.sidebarScroll.contentView.bounds.origin;
    for(NSView *v in self.sidebar.subviews.copy)[v removeFromSuperview];
    CGFloat y=10;
    [self sidebarLabel:DL(@"ui.apps") y:y]; y+=20;
    for(NSDictionary *entry in [self pinnedPrograms]){
        [self sidebarButton:entry[@"name"] icon:@"app.fill" color:wbThemeColor(WBThemeAccent)
                     action:@selector(openPinnedProgram:) y:y tag:0 path:entry[@"id"] gear:NO];
        y+=38;
    }
    if(![self pinnedPrograms].count){[self sidebarLabel:DL(@"ui.pin_from_the_right_sidebar") y:y];y+=23;}
    y+=9;
    [self sidebarLabel:DL(@"ui.drawers") y:y]; y+=20;
    [self sidebarButton:DL(@"ui.apps_2") icon:@"square.grid.2x2.fill" color:wbThemeColor(WBThemeSidebarApps) action:@selector(showApps:) y:y tag:0 path:nil gear:NO]; y+=38;
    [self sidebarButton:DL(@"ui.shares") icon:@"externaldrive.fill" color:wbThemeColor(WBThemeSidebarNetwork) action:@selector(showVolumes:) y:y tag:0 path:nil gear:NO]; y+=38;
    for(NSInteger i=1;i<=[self drawerCount];i++) {
        NSString *p=[self pathForSlot:i];
        NSString *title=p.length?drawerName(p):[NSString stringWithFormat:DL(@"ui.drawer_ld"),(long)i];
        [self sidebarButton:title icon:p.length?@"folder.fill":@"folder.badge.plus" color:wbThemeColor(WBThemeSidebarDrawers)
                    action:@selector(openCustom:) y:y tag:i path:p gear:YES]; y+=38;
    }
    [self sidebarButton:DL(@"ui.close_all_listers") icon:@"xmark.rectangle.fill" color:wbThemeColor(WBThemeSidebarClose)
                action:@selector(closeAllListers:) y:y tag:0 path:nil gear:NO]; y+=38;
    if(self.shareRows.count) {
        y+=9; [self sidebarLabel:DL(@"ui.network_shares") y:y]; y+=20;
        for(NSDictionary *v in self.shareRows) {
            NSURL *url=v[@"url"];
            [self sidebarButton:v[@"name"] icon:@"externaldrive.connected.to.line.below.fill" color:wbThemeColor(WBThemeSidebarNetwork)
                        action:@selector(openShare:) y:y tag:0 path:url.path gear:NO]; y+=38;
        }
    }
    [self.sidebar setFrameSize:NSMakeSize(176,y+8)];
    [self rebuildTaskLayoutDock];
    self.sidebarScroll.contentView.boundsOrigin= [self.sidebarScroll.contentView constrainBoundsRect:NSMakeRect(pos.x,pos.y,NSWidth(self.sidebarScroll.contentView.bounds),NSHeight(self.sidebarScroll.contentView.bounds))].origin;
}
-(void)closeAllListers:(id)sender {
    NSUInteger kept=0;
    for(Desk *d in self.drawers.copy){
        if(d.transferJob || d.deleteBusy){++kept; continue;}
        [d close:nil];
    }
    if(!kept)return;
    if(self.window.attachedSheet){NSBeep();return;}
    NSAlert *alert=[NSAlert new];
    alert.messageText=DL(@"ui.listers_with_active_operations_still_open");
    alert.informativeText=[NSString stringWithFormat:
        DL(@"ui.listers_still_open_lu_copy_move_or_delete_operations_were_not_inte"),
        (unsigned long)kept];
    [alert addButtonWithTitle:@"OK"];
    [alert beginSheetModalForWindow:self.window completionHandler:nil];
}
-(void)openCustom:(NSButton *)sender {
    NSString *p=[self pathForSlot:sender.tag];
    if(!p.length){[self editCustom:sender];return;}
    [self makeDrawer:[NSURL fileURLWithPath:p isDirectory:YES] smoke:NO];
}
-(void)editCustom:(NSButton *)sender {
    NSInteger slot=sender.tag; if(slot<1 || slot>[self drawerCount])return;
    NSOpenPanel *p=[NSOpenPanel openPanel]; p.canChooseDirectories=YES; p.canChooseFiles=NO;
    p.allowsMultipleSelection=NO; p.canCreateDirectories=NO; p.prompt=DL(@"ui.assign_folder");
    p.message=[NSString stringWithFormat:DL(@"ui.folder_for_drawer_ld"),(long)slot];
    NSString *current=[self pathForSlot:slot]; if(current.length)p.directoryURL=[NSURL fileURLWithPath:current isDirectory:YES];
    [p beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result){
        if(result!=NSModalResponseOK || !p.URL)return;
        [NSUserDefaults.standardUserDefaults setObject:p.URL.path forKey:[NSString stringWithFormat:@"Drawer%ldPath",(long)slot]];
        [self layoutSidebar];
    }];
}
static id wbAXRead(AXUIElementRef element,CFStringRef key) {
    CFTypeRef value=NULL;
    if(AXUIElementCopyAttributeValue(element,key,&value)!=kAXErrorSuccess)return nil;
    return CFBridgingRelease(value);
}
static BOOL wbFinderConnect(pid_t pid) {
    AXUIElementRef ax=AXUIElementCreateApplication(pid);
    if(!ax)return NO;
    AXUIElementSetMessagingTimeout(ax,0.5);
    id menu=wbAXRead(ax,kAXMenuBarAttribute);
    BOOL invoked=NO;
    if(menu) for(id top in wbAXRead((__bridge AXUIElementRef)menu,kAXChildrenAttribute)){
        for(id group in wbAXRead((__bridge AXUIElementRef)top,kAXChildrenAttribute)){
            for(id item in wbAXRead((__bridge AXUIElementRef)group,kAXChildrenAttribute)){
                AXUIElementRef el=(__bridge AXUIElementRef)item;
                NSString *key=wbAXRead(el,kAXMenuItemCmdCharAttribute);
                NSNumber *mod=wbAXRead(el,kAXMenuItemCmdModifiersAttribute);
                if([key.lowercaseString isEqualToString:@"k"] && mod && mod.integerValue==0){
                    invoked=AXUIElementPerformAction(el,kAXPressAction)==kAXErrorSuccess;
                    break;
                }
            }
            if(invoked)break;
        }
        if(invoked)break;
    }
    CFRelease(ax); return invoked;
}
#import "NetworkConnect111.inc"
-(void)showComputer:(id)sender { [self openDrawer:computerURL() smoke:NO]; }
-(NSURL *)defaultDrawerURL {
    NSString *path=[NSUserDefaults.standardUserDefaults stringForKey:@"DefaultDrawerFolder"];
    return path.length?[NSURL fileURLWithPath:path isDirectory:YES]:computerURL();
}
-(NSSize)defaultDrawerSize {
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    return NSMakeSize([d doubleForKey:@"DefaultDrawerWidth"], [d doubleForKey:@"DefaultDrawerHeight"]);
}
-(void)newComputer:(id)sender { [self makeDrawer:[self defaultDrawerURL] smoke:NO]; }
-(void)newDrawerUnderMouse:(NSPoint)point {
    [self makeDrawer:[self defaultDrawerURL] smoke:NO anchor:&point];
}
static NSString *const wbListerSessionKey=@"FileListerSession";
static NSString *const wbRestoreListersKey=@"RestoreListersOnLaunch";
-(NSArray<NSDictionary *> *)listerSessionSnapshot {
    NSMutableArray<NSMutableDictionary *> *out=[NSMutableArray array];
    NSMutableArray<DrawerPane *> *panes=[NSMutableArray array];
    // Order from back to front so the active lister returns on top.
    for(NSView *view in self.desktop.subviews){
        if(![view isKindOfClass:DrawerPane.class])continue;
        Desk *d=nil;
        for(Desk *candidate in self.drawers)if(candidate.pane==view){d=candidate;break;}
        if(!d.directory || out.count>=64)continue;
        // Reopening the app or recalling a layout must not start discovery automatically.
        BOOL computer=isComputer(d.directory) || wbIsNetworkBrowseURL(d.directory);
        if(!computer && !d.directory.isFileURL)continue;
        NSRect frame=d.pane.zoomed?d.pane.savedFrame:d.pane.frame;
        [panes addObject:d.pane];
        [out addObject:[@{@"computer":@(computer),@"path":computer?@"":d.directory.path,
            @"frame":NSStringFromRect(frame),@"zoomed":@(d.pane.zoomed),@"compactMinimum":@(d.pane.compactMinimum),
            @"target":@(d.targetRole),@"sort":d.sortKey?:@"",@"descending":@(d.sortDescending),
            @"view":d.listingMode==WBListingIcons?@"icons":d.listingMode==WBListingSimple?@"simple":@"details",
            @"tree":@(d.folderTree.visible),@"treeWidth":@(d.folderTreeWidth)} mutableCopy]];
    }
    // Record each actual edge once, by index in this snapshot. Merely touching
    // windows must never become one group just because a layout was restored.
    for(NSUInteger i=0;i<panes.count;i++){
        DrawerPane *pane=panes[i];
        NSMutableArray<NSNumber *> *peers=[NSMutableArray array];
        for(NSUInteger j=i+1;j<panes.count;j++){
            DrawerPane *peer=panes[j];
            if([pane.groupLinks containsObject:peer] && [peer.groupLinks containsObject:pane] &&
                wbGroupSnapshotTouching(pane,peer))[peers addObject:@(j)];
        }
        if(peers.count)out[i][@"joinedPeers"]=peers;
    }
    return out;
}
-(void)saveListerSession {
    if(!self.trackListerSession)return;
    [NSUserDefaults.standardUserDefaults setObject:[self listerSessionSnapshot] forKey:wbListerSessionKey];
}
// Parse the exact same path and geometry for session startup and task-layout recall.
static NSURL *wbListerSnapshotEntry(id raw,NSRect *frame) {
    if(![raw isKindOfClass:NSDictionary.class])return nil;
    NSDictionary *entry=raw;
    NSString *path=entry[@"path"],*shape=entry[@"frame"];
    NSNumber *computer=entry[@"computer"];
    if(![path isKindOfClass:NSString.class] || ![shape isKindOfClass:NSString.class] ||
       ![computer isKindOfClass:NSNumber.class])return nil;
    if(!computer.boolValue && (![path hasPrefix:@"/"] || path.length>4096 ||
       [path rangeOfString:[NSString stringWithFormat:@"%C",(unichar)0]].location!=NSNotFound))return nil;
    NSRect f=NSRectFromString(shape);
    if(!isfinite(f.origin.x) || !isfinite(f.origin.y) || !isfinite(f.size.width) || !isfinite(f.size.height) ||
       f.size.width<300 || f.size.height<180 || f.size.width>20000 || f.size.height>20000)return nil;
    if(frame)*frame=f;
    return computer.boolValue?computerURL():[NSURL fileURLWithPath:path isDirectory:YES];
}
-(Desk *)restoreListerSnapshotEntry:(NSDictionary *)entry URL:(NSURL *)url frame:(NSRect)f owner:(NSObject *)owner {
    Desk *desk=[self makeDrawer:url smoke:YES];
    desk.taskLayoutOwner=owner;
    desk.smoke=NO;
    id compact=entry[@"compactMinimum"];
    CGFloat compactWidth=[compact isKindOfClass:NSNumber.class]?[compact doubleValue]:0;
    if(isfinite(compactWidth) && compactWidth>=360 && compactWidth<=520 && compactWidth<=f.size.width)
        desk.pane.compactMinimum=compactWidth;
    else if(f.size.width<520)desk.pane.compactMinimum=MAX(360,f.size.width);
    desk.pane.frame=f;
    [desk.pane constrain];
    if([entry[@"zoomed"] isKindOfClass:NSNumber.class] && [entry[@"zoomed"] boolValue])[desk.pane toggleZoom];
    if([entry[@"target"] isKindOfClass:NSNumber.class] && [entry[@"target"] boolValue])[desk toggleRole:nil];
    id sort=entry[@"sort"];
    if([sort isKindOfClass:NSString.class] && [@[@"name",@"date",@"size"] containsObject:sort]){
        BOOL descending=[entry[@"descending"] isKindOfClass:NSNumber.class] && [entry[@"descending"] boolValue];
        for(NSTableColumn *col in desk.table.tableColumns)if([col.identifier isEqualToString:sort]){
            [desk tableView:desk.table didClickTableColumn:col];
            if(descending)[desk tableView:desk.table didClickTableColumn:col];
            break;
        }
    }
    id view=entry[@"view"];
    if([view isEqual:@"icons"])[desk applyListingMode:WBListingIcons];
    else if([view isEqual:@"simple"])[desk applyListingMode:WBListingSimple];
    [desk navigate:url remember:NO completion:nil];
    if([entry[@"tree"] isKindOfClass:NSNumber.class] && [entry[@"tree"] boolValue]){
        [desk toggleListerFolderTree:nil];
        id width=entry[@"treeWidth"];
        if([width isKindOfClass:NSNumber.class] && isfinite([width doubleValue]) && [width doubleValue]>=90){
            desk.folderTreeWidth=MIN([width doubleValue],MAX(90,NSWidth(desk.pane.bounds)-252));
            [desk layoutListerFolderTree:nil];
        }
    }
    return desk;
}
static void wbRestoreListerSnapshotLinks(NSArray *snapshot, NSArray *panes) {
    // A missing entry is NSNull; never reindex survivors or consult existing windows.
    for(NSUInteger i=0;i<panes.count;i++){
        if(![panes[i] isKindOfClass:DrawerPane.class])continue;
        id rawPeers=snapshot[i][@"joinedPeers"];
        if(![rawPeers isKindOfClass:NSArray.class] || [rawPeers count]>63)continue;
        DrawerPane *pane=panes[i];
        for(id peerIndex in rawPeers){
            if(![peerIndex isKindOfClass:NSNumber.class] ||
                CFGetTypeID((__bridge CFTypeRef)peerIndex)==CFBooleanGetTypeID())continue;
            double number=[peerIndex doubleValue];
            if(!isfinite(number) || number<=(double)i || number>=(double)panes.count ||
                floor(number)!=number)continue;
            id peer=panes[(NSUInteger)number];
            if(![peer isKindOfClass:DrawerPane.class])continue;
            // Keep zoomed members available when unzoomed. If a smaller workspace
            // split the physical windows, do not manufacture a working link.
            if(wbGroupSnapshotTouching(pane,peer))wbGroupRecordLink(pane,peer);
        }
    }
}
-(void)restoreListerSession:(NSArray *)snapshot {
    if(![snapshot isKindOfClass:NSArray.class] || !snapshot.count)return;
    NSMutableArray *panes=[NSMutableArray array];
    for(id raw in snapshot){
        if(panes.count>=64)break;
        NSRect frame=NSZeroRect;
        NSURL *url=wbListerSnapshotEntry(raw,&frame);
        Desk *desk=url?[self restoreListerSnapshotEntry:raw URL:url frame:frame owner:nil]:nil;
        [panes addObject:desk.pane ?: NSNull.null];
    }
    wbRestoreListerSnapshotLinks(snapshot,panes);
}
#import "TaskLayouts.inc"
#import "StarterLayout111.inc"
#import "RecoveryStartup110.inc"
-(void)restoreListerSessionIfEnabled:(NSUserDefaults *)defaults {
    if([defaults boolForKey:wbRestoreListersKey])[self restoreListerSession:[defaults arrayForKey:wbListerSessionKey]];
}
-(void)fillLanguagePicker:(NSString *)selected {
    [self.languagePicker removeAllItems];
    NSArray *fixed=@[@[@"en",@"English"],@[@"pl",@"Polski"]];
    for(NSArray *pair in fixed){
        [self.languagePicker addItemWithTitle:pair[1]];
        self.languagePicker.lastItem.representedObject=pair[0];
    }
    NSDictionary *custom=DLImports(NSUserDefaults.standardUserDefaults);
    NSArray *sorted=[custom.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a,NSString *b){
        return [custom[a][@"name"] localizedStandardCompare:custom[b][@"name"]];
    }];
    for(NSString *key in sorted){
        [self.languagePicker addItemWithTitle:custom[key][@"name"]];
        self.languagePicker.lastItem.representedObject=key;
    }
    for(NSMenuItem *item in self.languagePicker.itemArray){
        if([item.representedObject isEqual:selected]){
            [self.languagePicker selectItem:item];break;
        }
    }
}
-(void)showLocaleProblem:(NSString *)problem exporting:(BOOL)exporting {
    NSAlert *alert=[NSAlert new];
    alert.alertStyle=NSAlertStyleWarning;
    alert.messageText=DL(exporting?@"locale.export_failure":@"locale.import_failure");
    alert.informativeText=problem;
    [alert addButtonWithTitle:@"OK"];
    [alert beginSheetModalForWindow:self.settingsPanel completionHandler:nil];
}
-(void)exportLanguageTemplate:(id)sender {
    NSSavePanel *panel=NSSavePanel.savePanel;
    panel.title=DL(@"locale.export");
    panel.allowedContentTypes=@[UTTypeJSON];
    panel.nameFieldStringValue=@"DrawerLand-English.json";
    [panel beginSheetModalForWindow:self.settingsPanel completionHandler:^(NSModalResponse result){
        if(result!=NSModalResponseOK)return;
        NSError *error=nil;
        NSData *bytes=DLExport(&error);
        if(!bytes || ![bytes writeToURL:panel.URL options:NSDataWritingAtomic error:&error]){
            dispatch_async(dispatch_get_main_queue(),^{[self showLocaleProblem:error.localizedDescription?:DL(@"locale.unreadable") exporting:YES];});
        }
    }];
}
-(void)nameImportedLanguage:(NSDictionary *)strings suggestion:(NSString *)suggestion problem:(NSString *)problem {
    NSAlert *alert=[NSAlert new];
    alert.messageText=DL(@"locale.name_title");
    alert.informativeText=problem?:DL(@"locale.name_help");
    NSTextField *field=[[NSTextField alloc] initWithFrame:NSMakeRect(0,0,320,26)];
    field.placeholderString=DL(@"locale.name_placeholder");
    field.stringValue=suggestion?:@"";
    alert.accessoryView=field; alert.window.initialFirstResponder=field;
    [alert addButtonWithTitle:DL(@"locale.add")];
    [alert addButtonWithTitle:DL(@"ui.cancel")];
    [alert beginSheetModalForWindow:self.settingsPanel completionHandler:^(NSModalResponse result){
        if(result!=NSAlertFirstButtonReturn)return;
        NSString *failure=nil;
        NSString *identifier=DLSavePack(field.stringValue,strings,NSUserDefaults.standardUserDefaults,&failure);
        dispatch_async(dispatch_get_main_queue(),^{
            if(!self.settingsPanel)return;
            if(!identifier){[self nameImportedLanguage:strings suggestion:field.stringValue problem:failure];return;}
            [self fillLanguagePicker:identifier];
            self.languageHint.stringValue=DL(@"locale.imported");
        });
    }];
}
-(void)importLanguage:(id)sender {
    NSOpenPanel *panel=NSOpenPanel.openPanel;
    panel.title=DL(@"locale.import");
    panel.allowedContentTypes=@[UTTypeJSON];
    panel.canChooseDirectories=NO;panel.canChooseFiles=YES;panel.allowsMultipleSelection=NO;
    [panel beginSheetModalForWindow:self.settingsPanel completionHandler:^(NSModalResponse result){
        if(result!=NSModalResponseOK)return;
        NSString *problem=nil;
        NSDictionary *strings=DLReadFile(panel.URL,&problem);
        dispatch_async(dispatch_get_main_queue(),^{
            if(!self.settingsPanel)return;
            if(!strings){[self showLocaleProblem:problem exporting:NO];return;}
            [self nameImportedLanguage:strings suggestion:nil problem:nil];
        });
    }];
}

#import "SettingsErgonomy111.inc"
-(void)refreshSettingsPath {
    self.settingsPathLabel.stringValue=self.settingsPath.length?self.settingsPath:DL(@"ui.this_mac_s_drives");
    self.settingsPathLabel.toolTip=self.settingsPath;
}
-(void)pickDefaultDrawer:(id)sender {
    NSOpenPanel *p=[NSOpenPanel openPanel]; p.canChooseDirectories=YES; p.canChooseFiles=NO;
    p.allowsMultipleSelection=NO; p.canCreateDirectories=NO; p.prompt=DL(@"ui.choose_folder_2");
    [p beginSheetModalForWindow:self.settingsPanel completionHandler:^(NSModalResponse r){
        if(r==NSModalResponseOK && p.URL.isFileURL){ self.settingsPath=p.URL.path; [self refreshSettingsPath]; }
    }];
}
-(void)resetDefaultDrawer:(id)sender { self.settingsPath=nil; [self refreshSettingsPath]; }
-(void)cancelSettings:(id)sender { [self.window endSheet:self.settingsPanel returnCode:NSModalResponseCancel]; }
-(void)saveSettings:(id)sender {
    if(![self.settingsPanel makeFirstResponder:nil])return;
    NSInteger w=self.widthField.integerValue,h=self.heightField.integerValue;
    if(w<520||w>8000||h<260||h>8000){self.settingsHint.stringValue=DL(@"ui.min_520_260_max_8000_8000");return;}
    NSUserDefaults *d=[self settingsDefaults111];
    NSInteger slotCount=0,layoutCount=0;
    if(!wbReadSettingsCount111(self.drawerCountField.stringValue,0,64,&slotCount)){
        [self failSettingsCount111:self.drawerCountField message:DL(@"ui.drawer_count_must_be_between_0_and_64")];return;
    }
    if(!wbReadSettingsCount111(self.taskLayoutCountField.stringValue,wbTaskLayoutMin,wbTaskLayoutMax,&layoutCount)){
        [self failSettingsCount111:self.taskLayoutCountField message:DL(@"task.count_invalid111")];return;
    }
    [d setBool:self.restoreListersCheck.state==NSControlStateValueOn forKey:wbRestoreListersKey];
    [[self taskLayoutDefaults] setBool:self.showStarterLayoutCheck.state==NSControlStateValueOn forKey:wbShowStarterLayoutKey];
    [d setBool:self.listerActionHintsCheck.state==NSControlStateValueOn forKey:wbListerActionHintsKey];
    [d setBool:self.listerDriveHintsCheck.state==NSControlStateValueOn forKey:wbListerDriveHintsKey];
    [d setObject:self.dragSpringDelayPicker.selectedItem.representedObject ?: @0.5 forKey:wbDragSpringDelayKey];
    BOOL mixed=self.listerSortPicker.indexOfSelectedItem==1;
    BOOL sortChanged=[d boolForKey:wbMixedSortKey]!=mixed;
    [d setBool:mixed forKey:wbMixedSortKey];
    if(self.listerFontFamilyPicker.selectedItem)
        [d setObject:self.listerFontFamilyPicker.selectedItem.representedObject forKey:wbListerFontFamilyKey];
    for(Desk *desk in self.drawers){
        [desk clearListerTooltipViews];
        [desk applyListerTextStyle];
        if(sortChanged)[desk replaceRowsPreservingContext:[desk orderedRows:desk.items]];
    }
    [d setInteger:slotCount forKey:@"VisibleDrawers"];
    [[self taskLayoutDefaults] setInteger:layoutCount forKey:wbTaskLayoutCountKey];
    [self layoutSidebar];
    [d setInteger:w forKey:@"DefaultDrawerWidth"]; [d setInteger:h forKey:@"DefaultDrawerHeight"];
    [d setObject:self.settingsPath?:@"" forKey:@"DefaultDrawerFolder"];
    NSString *chosen=self.languagePicker.selectedItem.representedObject?:@"pl";
    [d setObject:chosen forKey:DLLanguageKey];
    [self refreshAppearanceWindows];
    [self.window endSheet:self.settingsPanel returnCode:NSModalResponseOK];
    if(![chosen isEqualToString:DLActiveID]){
        dispatch_async(dispatch_get_main_queue(),^{
            NSAlert *notice=[NSAlert new];
            notice.messageText=DL(@"locale.restart_title");
            notice.informativeText=DL(@"locale.restart_notice");
            [notice addButtonWithTitle:@"OK"];
            [notice beginSheetModalForWindow:self.window completionHandler:nil];
        });
    }
}
-(void)newFolderInActiveLister:(id)sender { [self.active showNewFolderPrompt:sender]; }
-(void)goBackActive:(id)sender { [self.active goBack:nil]; }
-(void)goForwardActive:(id)sender { [self.active goForward:nil]; }
-(void)goUpActive:(id)sender { [self.active goUp:nil]; }
-(void)showActiveProperties:(id)sender { [self.active showSelectedProperties:sender]; }
-(BOOL)trashFromKeyboardIn:(Desk *)desk repeated:(BOOL)repeated {
    if(!desk || desk!=self.active || self.window.firstResponder!=desk.table)
        return NO;
    if(!repeated)[desk trashSelectedFiles:nil];
    return YES;
}
-(BOOL)handleHistoryMouseInPane:(DrawerPane *)pane forward:(BOOL)forward {
    Desk *desk=self.active;
    for(Desk *other in self.drawers)if(other.pane==pane){desk=other;break;}
    if(!desk)return NO;
    if((forward?desk.forwardHistory:desk.history).count){
        [self promote:desk]; [self.window makeFirstResponder:desk.table];
        if(forward)[desk goForward:nil]; else [desk goBack:nil];
    }
    return YES;
}
-(void)addListerNavigationMenuItems:(NSMenu *)viewMenu {
    [viewMenu addItemWithTitle:DL(@"ui.back") action:@selector(goBackActive:) keyEquivalent:@"["].target=self;
    [viewMenu addItemWithTitle:DL(@"ui.go_forward") action:@selector(goForwardActive:) keyEquivalent:@"]"].target=self;
    unichar up=NSUpArrowFunctionKey;
    [viewMenu addItemWithTitle:DL(@"ui.up") action:@selector(goUpActive:) keyEquivalent:[NSString stringWithCharacters:&up length:1]].target=self;
    [viewMenu addItemWithTitle:DL(@"ui.go_to_path") action:@selector(focusPathActive:) keyEquivalent:@"l"].target=self;
    [self addShortcutAction:@"folder" toMenu:viewMenu];
    [viewMenu addItemWithTitle:DL(@"ui.get_info") action:@selector(showActiveProperties:) keyEquivalent:@"i"].target=self;
}
-(void)focusPathActive:(id)sender { [self.active focusPath:nil]; }
-(void)cloneActive111:(id)sender { [self.active cloneHere:sender]; }
-(void)cloneParentActive111:(id)sender { [self.active cloneParent:sender]; }
-(void)compareActive111:(id)sender { if(self.active.compareButton.enabled)[self.active compareFromButton:self.active.compareButton]; }
-(void)saveDefaultLister:(id)sender {
    Desk *d=self.active;if(!d || !d.directory){NSBeep();return;}
    NSRect f=d.pane.zoomed?d.pane.savedFrame:d.pane.frame;
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    [ud setInteger:MAX(520,NSWidth(f)) forKey:@"DefaultDrawerWidth"];
    [ud setInteger:MAX(260,NSHeight(f)) forKey:@"DefaultDrawerHeight"];
    [ud setObject:d.directory.isFileURL?d.directory.path:@"" forKey:@"DefaultDrawerFolder"];
    d.status.stringValue=DL(@"ui.default_lister_saved");
}
-(void)updateListerAppearance {
    for(Desk *d in self.drawers)[d setActiveAppearance:d==self.active];
}
-(void)endPair {
    [self.pairA.pane invalidateSharedClose];
    [self.pairB.pane invalidateSharedClose];
    self.pairA=nil; self.pairB=nil;
    self.pairMenu.state=NSControlStateValueOff;[self updateListerAppearance];
}
-(void)layoutNewPair {
    Desk *a=self.pairA,*b=self.pairB;
    if(!a || !b)return;
    CGFloat x=184,low=[self safeDesktopBottom];
    CGFloat w=NSWidth(self.desktop.bounds)-wbListerRightReserve(self.desktop)-x,h=NSHeight(self.desktop.bounds)-52-low;
    if(w>=720 && h>=260){
        CGFloat half=floor(w/2);
        a.pane.compactMinimum=b.pane.compactMinimum=360;
        a.pane.frame=NSMakeRect(x,low,half,h);b.pane.frame=NSMakeRect(x+half,low,w-half,h);
    }else if(h>=520 && w>=520){
        CGFloat half=floor(h/2);
        a.pane.compactMinimum=b.pane.compactMinimum=520;
        a.pane.frame=NSMakeRect(x,low+half,w,h-half);b.pane.frame=NSMakeRect(x,low,w,half);
    }
    wbGroupLink(a.pane,b.pane);
}
-(BOOL)canCloseMenuPairFrom:(Desk *)source {
    Desk *a=self.pairA,*b=self.pairB;
    if(!a || !b || (source!=a && source!=b) || a.pane.sharedClosePartner!=b.pane ||
       b.pane.sharedClosePartner!=a.pane)return NO;
    NSArray<DrawerPane *> *component=wbGroupMembers(source.pane);
    if(component.count!=2 || ![component containsObject:a.pane] || ![component containsObject:b.pane])return NO;
    NSRect combined=NSUnionRect(a.pane.frame,b.pane.frame);
    return fabs(NSMinX(combined)-184)<.75 && fabs(NSMinY(combined)-[self safeDesktopBottom])<.75 &&
        fabs(NSMaxX(combined)-(NSWidth(self.desktop.bounds)-wbListerRightReserve(self.desktop)))<.75 &&
        fabs(NSMaxY(combined)-(NSHeight(self.desktop.bounds)-52))<.75;
}
-(BOOL)closeLinkedListersFrom:(Desk *)source {
    if(![self canCloseMenuPairFrom:source])return NO;
    NSArray<Desk *> *members=@[self.pairA,self.pairB];
    for(Desk *desk in members)if(desk.transferJob || desk.deleteBusy || desk.newFolderBusy || desk.fileDecisionIsConfirmation || desk.externalDropPending){
        NSBeep();
        if(!source.transferJob && !source.fileDecisionIsConfirmation)source.status.stringValue=DL(@"ui.unmount_busy");
        return YES;
    }
    // Disarm reentry before Desk.close invokes the callback again.
    [source.pane invalidateSharedClose];
    for(Desk *desk in members)[desk close:nil];
    return YES;
}
-(void)togglePair:(id)sender {
    if([self closeLinkedListersFrom:self.pairA])return;
    if(self.pairA || self.pairB)[self endPair];
    CGFloat w=NSWidth(self.desktop.bounds)-wbListerRightReserve(self.desktop)-184,h=NSHeight(self.desktop.bounds)-52-[self safeDesktopBottom];
    if(!((w>=720 && h>=260)||(w>=520 && h>=520))){
        NSAlert *a=[NSAlert new];a.messageText=DL(@"ui.make_the_drawerland_window_larger");a.informativeText=DL(@"ui.two_listers_need_room_side_by_side_or_one_above_the_other");
        [a beginSheetModalForWindow:self.window completionHandler:nil];return;
    }
    NSURL *seed=self.active.directory?:[self defaultDrawerURL];
    Desk *a=[self makeDrawer:seed smoke:NO],*b=[self makeDrawer:seed smoke:NO];
    self.pairA=a;self.pairB=b;
    a.targetRole=NO;b.targetRole=YES;
    [self layoutNewPair];
    a.pane.sharedClosePartner=b.pane; b.pane.sharedClosePartner=a.pane;
    [self promote:b];[self promote:a];[self.window makeFirstResponder:a.table];
    self.pairMenu.state=NSControlStateValueOn;
}
-(void)showThreeListersNoRoom {
    if(!self.window || self.window.attachedSheet){NSBeep();return;}
    NSAlert *notice=[NSAlert new];
    notice.messageText=DL(@"ui.make_the_drawerland_window_larger");
    notice.informativeText=DL(@"ui.three_listers_need_room");
    [notice beginSheetModalForWindow:self.window completionHandler:nil];
}
-(void)openThreeListers:(id)sender {
    const CGFloat left=184, bottom=[self safeDesktopBottom], minimum=360;
    const CGFloat width=NSWidth(self.desktop.bounds)-wbListerRightReserve(self.desktop)-left;
    const CGFloat height=NSHeight(self.desktop.bounds)-52-bottom;
    if(width<3*minimum || height<260){[self showThreeListersNoRoom];return;}
    NSURL *seed=self.active.directory?:[self defaultDrawerURL];
    Desk *first=nil,*previous=nil;
    for(NSUInteger i=0;i<3;i++){
        Desk *new=[self makeDrawer:seed smoke:NO];
        const CGFloat x=left+floor(width*i/3), right=i==2?left+width:left+floor(width*(i+1)/3);
        new.pane.compactMinimum=minimum;
        new.pane.frame=NSMakeRect(x,bottom,right-x,height);
        new.targetRole=i!=0;
        if(!first)first=new;
        if(previous)wbGroupLink(previous.pane,new.pane);
        previous=new;
    }
    // This is a magnetic group, not a menu pair: closing one does not close its peers.
    [self promote:first]; [self.window makeFirstResponder:first.table];
}
-(void)openCloneFor:(Desk *)source atParent:(BOOL)parent {
    if(!source || source.pane.superview!=self.desktop)return;
    NSURL *current=source.directory;
    NSURL *destination=parent?wbListerParentURL(current):current;
    if(!destination){
        if(parent)[source showFileIssue:DL(@"ui.clone_parent_unavailable") detail:DL(@"ui.clone_parent_unavailable_detail")];
        else NSBeep();
        return;
    }
    Desk *clone=[self makeDrawer:destination smoke:NO];
    // Whenever there's room, place the new lister next to the original without moving it.
    NSRect old=source.pane.frame, next=clone.pane.frame;
    CGFloat right=NSWidth(self.desktop.bounds)-wbListerRightReserve(self.desktop);
    if(NSMaxX(old)+NSWidth(next)<=right){next.origin.x=NSMaxX(old);next.origin.y=NSMaxY(old)-NSHeight(next);}
    else if(NSMinX(old)-NSWidth(next)>=184){next.origin.x=NSMinX(old)-NSWidth(next);next.origin.y=NSMaxY(old)-NSHeight(next);}
    else if(fabs(NSMinX(old)-NSMinX(next))<2 && fabs(NSMinY(old)-NSMinY(next))<2){next.origin.x+=24;next.origin.y-=24;}
    clone.pane.frame=next; [clone.pane constrain];
    source.targetRole=NO; clone.targetRole=YES;
}
-(void)copyToPairedLister:(id)sender {
    Desk *a=self.active,*b=a==self.pairA?self.pairB:(a==self.pairB?self.pairA:nil);
    if(!a.selectedFileURLs.count || !b.directory.isFileURL || ![wbGroupMembers(a.pane) containsObject:b.pane]){NSBeep();return;}
    [b queueCopies:a.selectedFileURLs into:b.directory];
}
-(void)previewActive:(id)sender { [self.active.table togglePreview:sender]; }
-(void)copyPathActive:(id)sender {
    NSString *p=[self.active copyablePath];
    if(!p){NSBeep();return;}
    NSPasteboard *pb=NSPasteboard.generalPasteboard; [pb clearContents]; [pb setString:p forType:NSPasteboardTypeString];
    self.active.status.stringValue=DL(@"ui.path_copied");
}
-(void)reloadDock:(NSNotification *)n {
    NSArray *running=[NSWorkspace.sharedWorkspace.runningApplications filteredArrayUsingPredicate:
        [NSPredicate predicateWithBlock:^BOOL(NSRunningApplication *a,NSDictionary *bindings){
        return a.activationPolicy==NSApplicationActivationPolicyRegular && !a.terminated && a.processIdentifier!=NSProcessInfo.processInfo.processIdentifier;
    }]];
    self.dockApps=[running sortedArrayUsingComparator:^NSComparisonResult(NSRunningApplication *a,NSRunningApplication *b){
        return [(a.localizedName?:@"") localizedStandardCompare:(b.localizedName?:@"")];
    }];
    for(NSView *v in self.dock.subviews.copy)[v removeFromSuperview];
    CGFloat y=0, width=dockRailWidth-2;
    NSInteger i=0;
    for(NSRunningApplication *a in self.dockApps) {
        NSString *name=a.localizedName?:DL(@"ui.app");
        RunningAppButton *b=[[RunningAppButton alloc] initWithFrame:NSMakeRect(0,y,width,dockRowHeight)];
        b.title=name; b.target=self; b.action=@selector(activateDockApp:); b.bordered=NO; wbThemePaint(b,wbThemeColor(WBThemeRailSlot),NO);
        wbThemePaintBorder(b,WBThemeRailBorder,.5); [self.dock addSubview:b];
        b.tag=i++; b.toolTip=name; b.alignment=NSTextAlignmentLeft; b.runningApp=a;
        b.menu=[self runningAppMenu:a];
        NSImage *icon=[a.icon copy]; icon.size=NSMakeSize(dockIconSize,dockIconSize); b.image=icon;
        b.imagePosition=NSImageLeading; b.imageScaling=NSImageScaleProportionallyDown;
        b.font=[NSFont systemFontOfSize:dockLabelSize weight:NSFontWeightMedium]; b.lineBreakMode=NSLineBreakByTruncatingTail;
        y+=dockRowHeight;
    }
    [self.dock setFrameSize:NSMakeSize(dockRailWidth-2,y+2)];
    [self syncDock:nil];
}
-(void)prepareLauncherOrderForID:(NSString *)identifier {
    if(!identifier.length)return;
    if(!self.launcherWindowIDs)self.launcherWindowIDs=[NSMutableSet set];
    NSMutableSet<NSNumber *> *keep=[NSMutableSet set];
    for(NSString *bundle in self.launcherWindowIDs)
        for(NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:bundle])
            if(!app.hidden && !app.terminated)[keep addObject:@(app.processIdentifier)];
    if(keep.count){
        NSArray *rows=CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly|kCGWindowListExcludeDesktopElements,kCGNullWindowID));
        BOOL seenWorkbench=NO; NSInteger anchor=0;
        for(NSDictionary *w in rows){
            NSInteger number=[w[(__bridge NSString *)kCGWindowNumber] integerValue];
            if(number==self.window.windowNumber){seenWorkbench=YES;continue;}
            if(!seenWorkbench || [w[(__bridge NSString *)kCGWindowLayer] integerValue]!=0 ||
               ![keep containsObject:w[(__bridge NSString *)kCGWindowOwnerPID]])continue;
            CGRect size;
            if(CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)w[(__bridge NSString *)kCGWindowBounds],&size) &&
               CGRectGetWidth(size)>100 && CGRectGetHeight(size)>100)anchor=number;
        }
        if(anchor)[self.window orderWindow:NSWindowBelow relativeTo:anchor];
    }
    [self.launcherWindowIDs addObject:identifier];
}
static NSString *const wbPinnedProgramsKey=@"PinnedPrograms";
-(NSUserDefaults *)pinnedDefaults { return NSUserDefaults.standardUserDefaults; }
-(NSArray<NSDictionary *> *)pinnedPrograms {
    NSArray *saved=[[self pinnedDefaults] arrayForKey:wbPinnedProgramsKey];
    NSMutableArray *out=[NSMutableArray array];
    NSMutableSet *seen=[NSMutableSet set];
    for(id item in saved){
        if(![item isKindOfClass:NSDictionary.class] || out.count>=80)continue;
        NSString *identifier=item[@"id"],*name=item[@"name"],*path=item[@"path"];
        if(![identifier isKindOfClass:NSString.class] || !identifier.length || identifier.length>255 ||
           ![name isKindOfClass:NSString.class] || !name.length || name.length>255 ||
           ![path isKindOfClass:NSString.class] || ![path hasPrefix:@"/"] || path.length>4096 ||
           [seen containsObject:identifier])continue;
        [seen addObject:identifier]; [out addObject:item];
    }
    return out;
}
-(NSDictionary *)pinnedProgramForID:(NSString *)identifier {
    if(!identifier.length)return nil;
    for(NSDictionary *entry in [self pinnedPrograms])if([entry[@"id"] isEqualToString:identifier])return entry;
    return nil;
}
-(BOOL)rememberPinnedProgram:(NSURL *)url identifier:(NSString *)identifier name:(NSString *)name {
    if(!url.isFileURL || ![url.pathExtension.lowercaseString isEqualToString:@"app"] ||
       !identifier.length || identifier.length>255 ||
       ![[NSBundle bundleWithURL:url].bundleIdentifier isEqualToString:identifier])return NO;
    if([NSBundle.mainBundle.bundleIdentifier isEqualToString:identifier])return NO;
    NSMutableArray *pins=[[self pinnedPrograms] mutableCopy];
    if(pins.count>=80 || [self pinnedProgramForID:identifier])return NO;
    if(!name.length)name=url.lastPathComponent.stringByDeletingPathExtension;
    if(name.length>255)name=[name substringToIndex:255];
    if(!name.length)return NO;
    [pins addObject:@{@"id":identifier,@"path":url.URLByStandardizingPath.path,@"name":name}];
    [[self pinnedDefaults] setObject:pins forKey:wbPinnedProgramsKey];
    [self layoutSidebar];
    return YES;
}
-(void)pinDockApp:(NSMenuItem *)sender {
    NSRunningApplication *app=sender.representedObject;
    if(!app || app.terminated)return;
    if(![self rememberPinnedProgram:app.bundleURL identifier:app.bundleIdentifier name:app.localizedName])
        [self webAppError:app.localizedName?:DL(@"ui.app") explanation:DL(@"ui.can_t_add_the_shortcut_the_app_must_have_a_app_bundle_and_must_not")];
}
-(void)pinnedProgramMenu:(NSButton *)sender {
    NSMenu *menu=[[NSMenu alloc] initWithTitle:sender.title];
    NSMenuItem *remove=[menu addItemWithTitle:DL(@"ui.unpin_shortcut") action:@selector(unpinProgram:) keyEquivalent:@""];
    remove.target=self; remove.representedObject=sender.identifier;
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,NSHeight(sender.bounds)) inView:sender];
}
-(void)unpinProgram:(NSMenuItem *)sender {
    NSString *identifier=sender.representedObject;
    NSMutableArray *pins=[[self pinnedPrograms] mutableCopy];
    NSDictionary *entry=[self pinnedProgramForID:identifier];
    if(entry){[pins removeObject:entry]; [[self pinnedDefaults] setObject:pins forKey:wbPinnedProgramsKey]; [self layoutSidebar];}
}
-(NSURL *)pinnedApplicationURL:(NSDictionary *)entry {
    NSString *identifier=entry[@"id"];
    if(!identifier.length)return nil;
    NSURL *url=[NSURL fileURLWithPath:entry[@"path"] isDirectory:YES];
    if([[NSBundle bundleWithURL:url].bundleIdentifier isEqualToString:identifier])return url;
    url=[NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:identifier];
    if(url.isFileURL && [[NSBundle bundleWithURL:url].bundleIdentifier isEqualToString:identifier])return url;
    return nil;
}
-(void)openPinnedProgram:(NSButton *)sender {
    NSDictionary *entry=[self pinnedProgramForID:sender.identifier];
    if(!entry)return;
    NSURL *url=[self pinnedApplicationURL:entry];
    if(!url){[self webAppError:entry[@"name"] explanation:DL(@"ui.couldn_t_find_the_app_for_this_shortcut_unpin_it_and_pin_the_app_a")];return;}
    if([entry[@"id"] hasPrefix:@"com.apple.Safari.WebApp."])[self prepareLauncherOrderForID:entry[@"id"]];
    NSWorkspaceOpenConfiguration *config=NSWorkspaceOpenConfiguration.configuration;
    config.activates=YES; config.createsNewApplicationInstance=NO; config.addsToRecentItems=NO;
    [NSWorkspace.sharedWorkspace openApplicationAtURL:url configuration:config completionHandler:^(NSRunningApplication *app,NSError *error){
        if(error)dispatch_async(dispatch_get_main_queue(),^{[self webAppError:entry[@"name"] explanation:error.localizedDescription];});
    }];
}

-(BOOL)movePinnedProgram:(NSString *)identifier toSlot:(NSUInteger)slot {
    NSMutableArray *pins=[[self pinnedPrograms] mutableCopy];
    if(slot>pins.count)return NO;
    NSUInteger from=[pins indexOfObjectPassingTest:^BOOL(NSDictionary *entry,NSUInteger i,BOOL *stop){
        return [entry[@"id"] isEqualToString:identifier];
    }];
    if(from==NSNotFound)return NO;
    if(slot>from)slot--;
    if(slot==from)return YES;
    NSDictionary *entry=pins[from]; [pins removeObjectAtIndex:from]; [pins insertObject:entry atIndex:slot];
    [[self pinnedDefaults] setObject:pins forKey:wbPinnedProgramsKey]; [self layoutSidebar];
    return YES;
}
-(NSMenu *)runningAppMenu:(NSRunningApplication *)app {
    NSMenu *menu=[[NSMenu alloc] initWithTitle:app.localizedName?:DL(@"ui.app")];
    menu.autoenablesItems=YES;
    NSMenuItem *pin=[menu addItemWithTitle:DL(@"ui.pin_to_left_sidebar") action:@selector(pinDockApp:) keyEquivalent:@""];
    pin.target=self; pin.representedObject=app;
    [menu addItem:NSMenuItem.separatorItem];
    for(NSArray *pair in @[@[DL(@"ui.quit_app"),@"quitDockApp:"],@[DL(@"ui.force_quit"),@"askForceQuitDockApp:"]]){
        NSMenuItem *item=[menu addItemWithTitle:pair[0] action:NSSelectorFromString(pair[1]) keyEquivalent:@""];
        item.target=self;
        item.representedObject=app;
    }
    return menu;
}
-(BOOL)canCloseDockApp:(NSRunningApplication *)app {
    return app && !app.terminated && app.processIdentifier>1 && app.processIdentifier!=NSProcessInfo.processInfo.processIdentifier;
}
-(void)showLastTransferReport:(id)sender { wbReopenTransferReport(self.window); }
-(BOOL)validateMenuItem:(NSMenuItem *)item {
    if(item.action==@selector(showLastTransferReport:))return wbHasTransferReport();
    if(item.action==@selector(selectTheme111:) || item.action==@selector(changeSystemPanel111:))return self.window && !self.window.attachedSheet;
    if(item.action==@selector(toggleDesktopFill:) || item.action==@selector(toggleMainWindowButtons111:))
        return self.window && !self.window.attachedSheet && ![self mainWindowNativeFullscreen111] && !self.nativeFullscreenTransition111;
    if(item.action==@selector(cloneActive111:) || item.action==@selector(cloneParentActive111:))return self.active!=nil;
    if(item.action==@selector(compareActive111:))return self.active.compareButton.enabled;
    if(item.action==@selector(shortcutRequestsMenu:))return [self canUseShortcut:item.representedObject];
    if(item.action==@selector(goBackActive:))return self.active.history.count>0;
    if(item.action==@selector(goForwardActive:))return self.active.forwardHistory.count>0;
    if(item.action==@selector(goUpActive:))return self.active.upButton.enabled;
    if(item.action==@selector(focusPathActive:))return self.active!=nil;
    if(item.action==@selector(showActiveProperties:))return self.active.table.selectedRow>=0 && self.active!=nil;
    if(item.action==@selector(newFolderInActiveLister:))return [self.active canCreateNewFolder] && !self.window.attachedSheet;
    if(item.action==@selector(pinDockApp:)){
        NSRunningApplication *app=item.representedObject;
        BOOL pinned=[self pinnedProgramForID:app.bundleIdentifier]!=nil;
        item.title=pinned?DL(@"ui.already_pinned"):DL(@"ui.pin_to_left_sidebar");
        return [self canCloseDockApp:app] && app.bundleIdentifier.length && app.bundleURL.isFileURL &&
            [app.bundleURL.pathExtension.lowercaseString isEqualToString:@"app"] && !pinned;
    }
    if(item.action==@selector(quitDockApp:) || item.action==@selector(askForceQuitDockApp:)){
        return [self canCloseDockApp:item.representedObject] &&
            (item.action!=@selector(askForceQuitDockApp:) || !self.window.attachedSheet);
    }
    return YES;
}
-(void)rejectDockClose:(NSRunningApplication *)app forced:(BOOL)forced {
    if(app.terminated)return;
    NSAlert *alert=[NSAlert new];
    alert.messageText=forced?DL(@"ui.couldn_t_force_quit"):DL(@"ui.couldn_t_send_quit_request");
    alert.informativeText=[NSString stringWithFormat:DL(@"ui.is_still_running_check_the_app_or_macos_permissions"),app.localizedName?:DL(@"ui.app")];
    if(!self.window.attachedSheet && self.window){
        [self.window makeKeyAndOrderFront:nil];
        [alert beginSheetModalForWindow:self.window completionHandler:nil];
    } else NSBeep();
}
-(void)quitDockApp:(NSMenuItem *)sender {
    NSRunningApplication *app=sender.representedObject;
    if([self canCloseDockApp:app] && ![app terminate])[self rejectDockClose:app forced:NO];
}
-(void)askForceQuitDockApp:(NSMenuItem *)sender {
    NSRunningApplication *app=sender.representedObject;
    if(![self canCloseDockApp:app] || !self.window || self.window.attachedSheet)return;
    NSAlert *alert=[NSAlert new]; alert.alertStyle=NSAlertStyleWarning;
    alert.messageText=[NSString stringWithFormat:DL(@"ui.force_quit_2"),app.localizedName?:DL(@"ui.app")];
    alert.informativeText=DL(@"ui.unsaved_changes_in_this_app_may_be_lost");
    [alert addButtonWithTitle:DL(@"ui.cancel")]; NSButton *force=[alert addButtonWithTitle:DL(@"ui.force_quit_3")];
    if(@available(macOS 11.0,*))force.hasDestructiveAction=YES;
    [self.window makeKeyAndOrderFront:nil];
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result){
        if(result==NSAlertSecondButtonReturn && [self canCloseDockApp:app] && ![app forceTerminate])
            [self rejectDockClose:app forced:YES];
    }];
}
-(void)activateDockApp:(NSButton *)sender {
    if(sender.tag>=0 && sender.tag<(NSInteger)self.dockApps.count) {
        NSRunningApplication *app=self.dockApps[sender.tag];
        if(app.terminated)return;
        if([app.bundleIdentifier hasPrefix:@"com.apple.Safari.WebApp."])[self prepareLauncherOrderForID:app.bundleIdentifier];
        if(!app.bundleURL) { if(app.hidden)[app unhide]; [app activateWithOptions:NSApplicationActivateAllWindows]; return; }
        NSWorkspaceOpenConfiguration *config=[NSWorkspaceOpenConfiguration configuration];
        config.activates=YES; config.createsNewApplicationInstance=NO; config.addsToRecentItems=NO;
        [NSWorkspace.sharedWorkspace openApplicationAtURL:app.bundleURL configuration:config
                    completionHandler:^(NSRunningApplication *opened,NSError *error){
            if(error) dispatch_async(dispatch_get_main_queue(),^{ NSBeep(); });
        }];
    }
}
-(void)buildFloatingDock {
    self.floatingDock=[[RunningAppPanel alloc] initWithContentRect:NSMakeRect(0,0,dockRailWidth,300)
        styleMask:NSWindowStyleMaskBorderless|NSWindowStyleMaskNonactivatingPanel
        backing:NSBackingStoreBuffered defer:NO];
    self.floatingDock.releasedWhenClosed=NO; self.floatingDock.hidesOnDeactivate=NO;
    self.floatingDock.becomesKeyOnlyIfNeeded=YES; self.floatingDock.floatingPanel=YES;
    self.floatingDock.level=NSFloatingWindowLevel; self.floatingDock.hasShadow=YES;
    self.floatingDock.title=DL(@"ui.running_apps_drawerland");
    self.floatingDock.collectionBehavior=NSWindowCollectionBehaviorManaged|NSWindowCollectionBehaviorIgnoresCycle;
    self.floatingDock.contentView=[[WBThemeSurface alloc] initWithFrame:NSMakeRect(0,0,dockRailWidth,300)];
    wbThemePaint(self.floatingDock.contentView,wbThemeColor(WBThemeRail),YES);
}
-(CGFloat)safeDesktopBottom {
    NSScreen *screen=self.window.screen;
    if(!self.window.underDock || !screen)return dockTop;
    NSPoint origin=[self.window convertPointToScreen:NSZeroPoint];
    return MAX(dockTop,NSMinY(screen.visibleFrame)-origin.y+dockTop);
}
-(void)layoutDesktopSafety {
    if(!self.desktop || !self.sidebarScroll)return;
    CGFloat y=[self safeDesktopBottom];
    if(self.taskLayoutDock) [self layoutTaskLayoutDock];
    else self.sidebarScroll.frame=NSMakeRect(2,y,179,MAX(100,NSHeight(self.desktop.bounds)-51-y));
    [self layoutDisplayStatus];
    [self layoutShortcutCheat];
    for(Desk *d in self.drawers){d.pane.safeBottom=y; [d.pane constrain];}

}
-(void)fitDesktop {
    if(!self.fillDesktopEnabled || self.adjustingDesktop || (self.window.styleMask & NSWindowStyleMaskFullScreen)) return;
    NSScreen *screen=self.window.screen ?: NSScreen.mainScreen;
    if(!screen)return;
    self.adjustingDesktop=YES;
    NSRect screenFrame=screen.frame, safe=screen.visibleFrame;
    NSRect target=NSMakeRect(NSMinX(safe),NSMinY(screenFrame),NSWidth(safe),NSMaxY(safe)-NSMinY(screenFrame));
    self.window.underDock=YES;
    [self applyMainWindowStyle111ForFill:YES];
    if(!NSEqualRects(self.window.frame,target))[self.window setFrame:target display:YES animate:NO];
    self.adjustingDesktop=NO;
    [self layoutDesktopSafety]; [self syncDock:nil];
}
-(void)toggleDesktopFill:(id)sender {
    if([self mainWindowNativeFullscreen111] || self.nativeFullscreenTransition111 || self.window.attachedSheet)return;
    if(!self.fillDesktopEnabled)[self rememberOrdinaryFrame111];
    self.fillDesktopEnabled=!self.fillDesktopEnabled;
    [[self displaySettingsDefaults] setBool:self.fillDesktopEnabled forKey:@"FillDesktop"];
    [self updateMainWindowMenu111];
    if(self.fillDesktopEnabled)[self fitDesktop];
    else [self restoreOrdinaryWindow111];
}
-(void)screenParametersChanged:(NSNotification *)n {
    if(!self.nativeFullscreenTransition111)[self fitDesktop];
    [self layoutDesktopSafety]; [self syncDock:n];
}
#import "DockControls111.inc"
-(NSRect)dockRectInDesktop {
    CGFloat w=NSWidth(self.desktop.bounds), h=NSHeight(self.desktop.bounds);
    CGFloat avail=MAX(52,h-52-[self safeDesktopBottom]);
    CGFloat height=MIN(MAX(2*wbDockControlHeight,avail),MAX(2*wbDockControlHeight,NSHeight(self.dock.frame)+2*wbDockControlHeight));
    return NSMakeRect(w-dockRailWidth-8,h-52-height,dockRailWidth,height);
}
-(void)keepProgramsOverlayOnTop111 {
    if(self.dockContainer && !self.dockContainer.hidden && self.dockContainer.superview==self.desktop &&
       wbListerRightReserve(self.desktop)==wbProgramOverlayGutter && self.dockContainer!=self.desktop.subviews.lastObject)
        [self.desktop addSubview:self.dockContainer positioned:NSWindowAbove relativeTo:nil];
}
-(void)syncDock:(NSNotification *)n {
    if(!self.dockScroll || !self.desktop)return;
    if(!self.dockContainer)[self buildDockControls111];
    BOOL nativeFull=(self.window.styleMask & NSWindowStyleMaskFullScreen)!=0;
    BOOL floatHere=self.floatingDockEnabled && !nativeFull && !self.dockSuspended &&
                   !NSApp.hidden && self.window.isVisible && !self.window.isMiniaturized && self.window.isOnActiveSpace;
    BOOL hidden=[[self displayPreferences][@"autoHide"] boolValue] && !self.dockIsHovered;
    self.dockContainer.hidden=hidden;
    self.dockScroll.hidden=hidden;
    self.dockAutoHideCheck.state=[[self displayPreferences][@"autoHide"] boolValue]?NSControlStateValueOn:NSControlStateValueOff;
    self.dockPinCheck.state=self.floatingDockEnabled?NSControlStateValueOn:NSControlStateValueOff;
    if(floatHere && !hidden) {
        if(!self.floatingDock)[self buildFloatingDock];
        NSRect rect=[self.window convertRectToScreen:[self dockRectInDesktop]];
        CGFloat width=NSWidth(rect);
        NSScreen *screen=self.window.screen;
        if(screen) {
            NSRect live=screen.visibleFrame;
            rect.origin.x=MAX(NSMinX(live)+3,MIN(rect.origin.x,NSMaxX(live)-width-3));
            rect.origin.y=MAX(NSMinY(live)+3,MIN(rect.origin.y,NSMaxY(live)-NSHeight(rect)-3));
        }
        if(!NSEqualRects(self.floatingDock.frame,rect))[self.floatingDock setFrame:rect display:NO];
        if(self.dockContainer.superview!=self.floatingDock.contentView){
            [self.dockContainer removeFromSuperview]; [self.floatingDock.contentView addSubview:self.dockContainer];
        }
        self.dockContainer.frame=self.floatingDock.contentView.bounds;
        if(!self.floatingDock.isVisible)[self.floatingDock orderFrontRegardless];
    } else {
        if(self.floatingDock.isVisible)[self.floatingDock orderOut:nil];
        if(self.dockContainer.superview!=self.desktop){
            [self.dockContainer removeFromSuperview]; [self.desktop addSubview:self.dockContainer];
        }
        self.dockContainer.frame=[self dockRectInDesktop];
        [self keepProgramsOverlayOnTop111];
    }
    [self fitDockControls111];
}
-(void)toggleFloatingDock:(id)sender {
    self.floatingDockEnabled=[sender isKindOfClass:NSButton.class]?[(NSButton *)sender state]==NSControlStateValueOn:!self.floatingDockEnabled;
    [[self displaySettingsDefaults] setBool:self.floatingDockEnabled forKey:@"FloatingDock"];
    [self syncDock:nil];
}
-(void)windowDidMove:(NSNotification *)n { [self layoutDesktopSafety]; [self syncDock:n]; }
-(void)windowDidChangeScreen:(NSNotification *)n { [self screenParametersChanged:n]; }
-(void)windowDidMiniaturize:(NSNotification *)n { [self syncDock:n]; }
-(void)windowDidDeminiaturize:(NSNotification *)n { [self syncDock:n]; }
-(void)windowDidBecomeKey:(NSNotification *)n { [self syncDock:n]; }
-(void)windowWillEnterFullScreen:(NSNotification *)n {
    if(!self.nativeFullscreenTransition111 && !self.fillDesktopEnabled)[self rememberOrdinaryFrame111];
    self.nativeFullscreenTransition111=YES;
    self.window.underDock=NO; self.dockSuspended=YES; [self layoutDesktopSafety]; [self syncDock:n];
}
-(void)windowDidEnterFullScreen:(NSNotification *)n {
    self.nativeFullscreenTransition111=NO;
    self.dockSuspended=NO; [self syncDock:n];
}
-(void)windowWillExitFullScreen:(NSNotification *)n { self.nativeFullscreenTransition111=YES; }
-(void)windowDidExitFullScreen:(NSNotification *)n {
    self.nativeFullscreenTransition111=NO;
    self.dockSuspended=NO;
    if(!self.fillDesktopEnabled)[self restoreOrdinaryWindow111];
    [self screenParametersChanged:n];
}
-(void)windowDidFailToEnterFullScreen:(NSWindow *)window {
    self.nativeFullscreenTransition111=NO; self.dockSuspended=NO;
    if(self.fillDesktopEnabled)[self fitDesktop];else [self restoreOrdinaryWindow111];
}
-(void)windowDidFailToExitFullScreen:(NSWindow *)window { self.nativeFullscreenTransition111=NO; self.dockSuspended=NO; }
-(void)windowWillBeginSheet:(NSNotification *)n { self.dockSuspended=YES; [self syncDock:n]; }
-(void)windowDidEndSheet:(NSNotification *)n { self.dockSuspended=NO; [self syncDock:n]; }
-(void)windowWillClose:(NSNotification *)n {
    if(n.object!=self.window)return;
    [self.floatingDock orderOut:nil];
    [self.dockHoverTimer invalidate];self.dockHoverTimer=nil;
}


-(void)scanSharedFolders:(NSTimer *)timer {
    [self scanSharedFoldersIn:wbNetworkMounts()?:wbMountedShares];
}
-(void)scanSharedFoldersIn:(NSDictionary *)mounted {
    if(![mounted isEqualToDictionary:wbMountedShares]){
        NSArray *keys=[self.shareScanned.allKeys arrayByAddingObjectsFromArray:wbRecentPaths.array];
        for(NSString *path in [keys arrayByAddingObjectsFromArray:wbMountedShares.allKeys]){
            NSData *old=wbMountedShares[wbShareForPath(path,wbMountedShares)?:@""],*next=mounted[wbShareForPath(path,mounted)?:@""];
            if(old && ![old isEqual:next]){
                wbInvalidateShareWork(path); [folderCache removeObjectForKey:path]; [self.shareScanned removeObjectForKey:path];
            }
        }
        for(Desk *d in self.drawers)if(d.directory.isFileURL){
            NSString *path=d.directory.path;
            NSData *old=wbMountedShares[wbShareForPath(path,wbMountedShares)?:@""],*next=mounted[wbShareForPath(path,mounted)?:@""];
            if(old && ![old isEqual:next]){
                [d cancelSizes];
                if(!d.transferJob)[d requestAutoRefresh];
            }
        }
        wbMountedShares=mounted;
    }
    if(wbShareInFlight || !mounted.count)return;
    NSMutableSet *open=[NSMutableSet set],*busy=[NSMutableSet set];
    for(Desk *d in self.drawers)if(d.directory.isFileURL && wbShareForPath(d.directory.path,mounted)){
        [open addObject:d.directory.path];
        if(d.listingBusy || d.deleteBusy || d.transferJob)[busy addObject:d.directory.path];
    }
    NSMutableOrderedSet *choices=[NSMutableOrderedSet orderedSetWithArray:mounted.allKeys];
    [choices addObjectsFromArray:wbRecentPaths.array]; [choices addObjectsFromArray:open.allObjects];
    for(NSString *key in self.shareScanned.allKeys)
        if(![choices containsObject:key])[self.shareScanned removeObjectForKey:key];
    NSTimeInterval now=CACurrentMediaTime(),best=-1;
    NSString *pick=nil;
    for(NSString *path in choices){
        if(!wbShareForPath(path,mounted) || [busy containsObject:path])continue;
        BOOL isOpen=[open containsObject:path],isRoot=mounted[path]!=nil;
        NSTimeInterval since=now-[self.shareScanned[path][@"check"] doubleValue],base=isOpen?4:isRoot?25:50;
        double score=!self.shareScanned[path]?(isOpen?7:isRoot?4:2):since/base;
        if(score>=1 && score>best){best=score;pick=path;}
    }
    if(!pick)return;
    NSString *root=wbShareForPath(pick,mounted);
    NSData *mountID=mounted[root];
    wbShareInFlight=pick; NSUInteger token=++wbShareEpoch;
    NSDictionary *last=self.shareScanned[pick];
    BOOL needed=[folderCache objectForKey:pick]==nil && ![open containsObject:pick];
    BOOL isOpen=[open containsObject:pick];
    dispatch_async(wbShareQueue,^{
        NSURL *url=[NSURL fileURLWithPath:pick isDirectory:YES];
        struct stat st; NSError *err=nil; NSArray *rows=nil; NSString *stamp=nil;
        if(stat(url.fileSystemRepresentation,&st)!=0){
            int code=errno; err=[NSError errorWithDomain:NSPOSIXErrorDomain code:code userInfo:nil];
        } else {
            stamp=[NSString stringWithFormat:@"%lld:%ld:%llu",(long long)st.st_mtimespec.tv_sec,st.st_mtimespec.tv_nsec,(unsigned long long)st.st_ino];
            if((needed && ![last[@"oversize"] boolValue]) || ![stamp isEqual:last[@"stamp"]] || now-[last[@"full"] doubleValue]>(isOpen?50:165))
                rows=wbReadListing(url,&err,nil,nil);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            wbShareInFlight=nil;
            if(token!=wbShareEpoch || ![wbMountedShares[root] isEqual:mountID])return;
            self.shareScanned[pick]=@{@"check":@(now),@"stamp":stamp?:@"",@"full":rows?@(now):(last[@"full"]?:@0),@"oversize":rows?@(rows.count>90000):(last[@"oversize"]?:@NO)};
            if(rows && rows.count<=90000)[folderCache setObject:rows forKey:pick cost:rows.count+1];
            for(Desk *d in self.drawers)if([d.directory.path isEqualToString:pick] && !d.listingBusy && !d.deleteBusy && !d.transferJob){
                if(rows)[d acceptRows:rows];
                else if(err){d.fileSummaryUnavailable=YES; d.status.stringValue=DL(@"ui.share_unavailable_showing_the_last_known_listing"); d.status.toolTip=err.localizedDescription;}
            }
        });
    });
}
-(void)applicationDidFinishLaunching:(NSNotification *)note {
    wbThemeApplyChoice([self displaySettingsDefaults]);
    self.drawers=[NSMutableArray array]; folderCache=[NSCache new]; folderCache.countLimit=64; folderCache.totalCostLimit=90000;
    wbRecentPaths=[NSMutableOrderedSet orderedSet]; wbMountedShares=wbNetworkMounts()?:@{};
    self.shareScanned=[NSMutableDictionary dictionary];
    wbListQueue=[NSOperationQueue new]; wbListQueue.maxConcurrentOperationCount=4;
    wbListQueue.qualityOfService=NSQualityOfServiceUserInitiated;
    wbShareQueue=dispatch_queue_create("local.filelister.community.share-scan",dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL,QOS_CLASS_UTILITY,0));
    sizeCache=[NSCache new]; sizeCache.countLimit=1500;
    NSURL *userCache=[NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    if(userCache){
        NSString *appID=NSBundle.mainBundle.bundleIdentifier?:@"local.filelister.community";
        wbShareSizeCacheFile=[[userCache URLByAppendingPathComponent:appID isDirectory:YES] URLByAppendingPathComponent:@"FolderSizes-v1.plist"];
        wbPersistentShareSizes=[NSMutableDictionary dictionary];
        wbShareSizeCacheIO=dispatch_queue_create("drawerland.smb.sizes.cache",dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL,QOS_CLASS_UTILITY,0));
        NSURL *file=wbShareSizeCacheFile;
        __weak WorkbenchApp *owner=self;
        dispatch_async(wbShareSizeCacheIO,^{
            NSDictionary *saved=wbReadShareSizes(file);
            dispatch_async(dispatch_get_main_queue(),^{
                for(NSString *key in saved)if(!wbPersistentShareSizes[key])wbPersistentShareSizes[key]=saved[key];
                for(Desk *desk in owner.drawers)[desk visibleRowsChanged:nil];
            });
        });
    }
    sizeQueue=[NSOperationQueue new]; sizeQueue.maxConcurrentOperationCount=1;
    sizeQueue.qualityOfService=NSQualityOfServiceUtility;
    shareSizeQueue=[NSOperationQueue new]; shareSizeQueue.maxConcurrentOperationCount=1;
    shareSizeQueue.qualityOfService=NSQualityOfServiceUtility;
    copyQueue=dispatch_queue_create("local.filelister.community.copy",DISPATCH_QUEUE_SERIAL);
    NSNumber *dockSetting=[NSUserDefaults.standardUserDefaults objectForKey:@"FloatingDock"];
    self.floatingDockEnabled=dockSetting==nil || dockSetting.boolValue;
    NSNumber *fill=[[self displaySettingsDefaults] objectForKey:@"FillDesktop"];
    self.fillDesktopEnabled=fill==nil || fill.boolValue;
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    NSMenu *main=[NSMenu new];
    NSString *actionsTitle=DL(@"ui.actions111");
    NSMenuItem *actions=[[NSMenuItem alloc] initWithTitle:actionsTitle action:nil keyEquivalent:@""];
    actions.submenu=[[NSMenu alloc] initWithTitle:actionsTitle];
    NSMenuItem *app=[NSMenuItem new], *view=[[NSMenuItem alloc] initWithTitle:DL(@"ui.view") action:nil keyEquivalent:@""];
    [main addItem:app]; [main addItem:view]; [main addItem:actions];
    app.submenu=[[NSMenu alloc] initWithTitle:@"DrawerLand"];
    [app.submenu addItemWithTitle:DL(@"ui.settings") action:@selector(showSettings:) keyEquivalent:@","].target=self;
    WBAddUpdateMenuItem(app.submenu);
    [app.submenu addItemWithTitle:DL(@"copy.last_report") action:@selector(showLastTransferReport:) keyEquivalent:@""].target=self;
    [app.submenu addItem:[NSMenuItem separatorItem]];
    [app.submenu addItemWithTitle:DL(@"ui.quit_drawerland") action:@selector(terminate:) keyEquivalent:@"q"];
    view.submenu=[[NSMenu alloc] initWithTitle:DL(@"ui.view")];
    NSMenuItem *full=[view.submenu addItemWithTitle:DL(@"ui.full_screen") action:@selector(fullscreen:) keyEquivalent:@"f"];
    full.target=self; full.keyEquivalentModifierMask=NSEventModifierFlagCommand|NSEventModifierFlagControl;
    [self addMainWindowItems111:view.submenu];
    [self addThemeMenu111:view.submenu];
    [self addSystemMenu111:view.submenu];
    [actions.submenu addItemWithTitle:DL(@"ui.refresh") action:@selector(reload:) keyEquivalent:@"r"].target=self;
    [actions.submenu addItemWithTitle:DL(@"ui.set_work_folder") action:@selector(chooseWork:) keyEquivalent:@""].target=self;
    [actions.submenu addItemWithTitle:DL(@"ui.this_mac_s_drives") action:@selector(showComputer:) keyEquivalent:@""].target=self;
    [actions.submenu addItemWithTitle:DL(@"ui.connect_to_server") action:@selector(connectToServer:) keyEquivalent:@"k"].target=self;
    [actions.submenu addItemWithTitle:DL(@"ui.new_lister") action:@selector(newComputer:) keyEquivalent:@"n"].target=self;
    [self addListerNavigationMenuItems:actions.submenu];
    NSMenuItem *copy=[actions.submenu addItemWithTitle:DL(@"ui.copy_path") action:@selector(copyPathActive:) keyEquivalent:@"c"];
    copy.target=self; copy.keyEquivalentModifierMask=NSEventModifierFlagCommand|NSEventModifierFlagOption;
    NSMenuItem *edit=[[NSMenuItem alloc] initWithTitle:DL(@"ui.edit") action:nil keyEquivalent:@""];
    [main insertItem:edit atIndex:1]; edit.submenu=[[NSMenu alloc] initWithTitle:DL(@"ui.edit")];
    [self addShortcutAction:@"newFolder" toMenu:edit.submenu];
    [edit.submenu addItem:NSMenuItem.separatorItem];
    [edit.submenu addItemWithTitle:DL(@"ui.cut") action:@selector(cut:) keyEquivalent:@"x"];
    [edit.submenu addItemWithTitle:DL(@"ui.copy") action:@selector(copy:) keyEquivalent:@"c"];
    [edit.submenu addItemWithTitle:DL(@"ui.paste") action:@selector(paste:) keyEquivalent:@"v"];
    [edit.submenu addItemWithTitle:DL(@"ui.select_all") action:@selector(selectAll:) keyEquivalent:@"a"];
    [actions.submenu addItemWithTitle:DL(@"ui.quick_look") action:@selector(previewActive:) keyEquivalent:@"y"].target=self;
    [actions.submenu addItemWithTitle:DL(@"ui.save_as_default_lister") action:@selector(saveDefaultLister:) keyEquivalent:@""].target=self;
    self.pairMenu=[self addShortcutAction:@"pair" toMenu:actions.submenu];
    [self addShortcutAction:@"three" toMenu:actions.submenu];
    [actions.submenu addItem:NSMenuItem.separatorItem];
    [actions.submenu addItemWithTitle:DL(@"ui.clone111") action:@selector(cloneActive111:) keyEquivalent:@""].target=self;
    [actions.submenu addItemWithTitle:DL(@"ui.clone_parent111") action:@selector(cloneParentActive111:) keyEquivalent:@""].target=self;
    [actions.submenu addItemWithTitle:DL(@"ui.compare111") action:@selector(compareActive111:) keyEquivalent:@""].target=self;
    [edit.submenu addItemWithTitle:DL(@"ui.copy_to_other_lister") action:@selector(copyToPairedLister:) keyEquivalent:@""].target=self;
    [self addShortcutAction:@"downloads" toMenu:actions.submenu];
    [self addShortcutAction:@"role" toMenu:actions.submenu];
    [self addShortcutEntriesToView:view.submenu edit:edit.submenu];
    NSApp.mainMenu=main;

    NSInteger w=1070,h=650;
    NSColor *navy=wbThemeColor(WBThemeTitle), *ink=wbThemeColor(WBThemeInk);
    self.window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,w,h)
              styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable
              backing:NSBackingStoreBuffered defer:NO];
    NSString *desktopTitle=[DLActiveID isEqualToString:@"pl"]?@"Szuflandia":@"DrawerLand";
    self.ordinaryStyle=self.window.styleMask; self.window.delegate=self; self.window.title=desktopTitle; self.window.minSize=NSMakeSize(920,440);
    self.window.collectionBehavior=NSWindowCollectionBehaviorFullScreenPrimary;
    DesktopSurface *desktop=[[DesktopSurface alloc] initWithFrame:NSMakeRect(0,0,w,h)];
    self.desktop=desktop; self.window.contentView=desktop; wbThemePaint(desktop,wbThemeColor(WBThemeDesktop),NO);
    desktop.wallpaperOpacity=wbSavedWallpaperOpacity([self displayPreferences]);
    NSString *wallpaper=[self displayPreferences][@"wallpaper"];
    if([wallpaper isKindOfClass:NSString.class] && wallpaper.length)
        desktop.desktopWallpaper=wbLoadDesktopWallpaper(wallpaper);

    NSView *bar=[[NSView alloc] initWithFrame:NSMakeRect(0,h-46,w,46)];
    bar.autoresizingMask=NSViewWidthSizable|NSViewMinYMargin;
    wbThemePaint(bar,navy,NO); [desktop addSubview:bar];
    [bar addSubview:label(desktopTitle,19,NSFontWeightBold,NSColor.whiteColor,NSMakeRect(18,12,175,25))];
    NSTextField *ver=label([NSString stringWithFormat:@"%@  /  Mac",[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"]?:@"1.1.1"],12,NSFontWeightMedium,NSColor.whiteColor,NSMakeRect(w-88,15,76,16));
    ver.autoresizingMask=NSViewMinXMargin; [bar addSubview:ver];

    self.sidebarScroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(2,dockTop,179,h-51-dockTop)];
    self.sidebarScroll.autoresizingMask=NSViewHeightSizable; self.sidebarScroll.hasVerticalScroller=YES; self.sidebarScroll.autohidesScrollers=YES; self.sidebarScroll.drawsBackground=NO;
    WBPinnedShelf *pinShelf=[[WBPinnedShelf alloc] initWithFrame:NSMakeRect(0,0,176,1)];
    self.sidebar=pinShelf;
    __weak WorkbenchApp *pinOwner=self;
    pinShelf.movePin=^BOOL(NSString *program,NSUInteger slot){return [pinOwner movePinnedProgram:program toSlot:slot];};
    self.sidebarScroll.documentView=self.sidebar; [desktop addSubview:self.sidebarScroll]; [self layoutSidebar];
    __weak WorkbenchApp *weakSelf=self;
    desktop.openComputer=^(NSPoint p){[weakSelf newDrawerUnderMouse:p];};
    desktop.clearLauncherStack=^{[weakSelf.launcherWindowIDs removeAllObjects];};
    desktop.desktopAppearanceChanged=^{
        WorkbenchApp *owner=weakSelf;
        for(Desk *d in owner.drawers)[owner applyAppearanceToLister:d];
    };
    WBStatusView *volumeStatus=[[WBStatusView alloc] initWithFrame:NSMakeRect(188,dockTop,w-188-dockRailWidth-16,h-49-dockTop)];
    __weak WorkbenchApp *unmountOwner=self;
    self.volumeStatus=volumeStatus;
    volumeStatus.requestUnmount=^(NSString *path,NSData *identity){[unmountOwner requestUnmountShare:path expectedID:identity];};
    volumeStatus.statusLayoutChanged=^{[unmountOwner layoutShortcutCheat];};
    [desktop addSubview:volumeStatus];
    [volumeStatus attachNetworkStatus:[[WBNetworkStatusView alloc] initWithFrame:NSZeroRect]];
    self.dockScroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(w-dockRailWidth-8,dockTop,dockRailWidth,h-52-dockTop)];
    self.dockScroll.autoresizingMask=NSViewMinXMargin|NSViewHeightSizable; self.dockScroll.hasVerticalScroller=YES; self.dockScroll.autohidesScrollers=YES;
    self.dockScroll.drawsBackground=NO; self.dockScroll.borderType=NSBezelBorder;
    self.dock=[[SidebarSurface alloc] initWithFrame:NSMakeRect(0,0,dockRailWidth-2,48)];
    wbThemePaint(self.dock,wbThemeColor(WBThemeRail),NO); self.dockScroll.documentView=self.dock; [desktop addSubview:self.dockScroll];
    [self reloadDock:nil];
    [self configureDisplay];
    self.window.mouseNavigate=^BOOL(DrawerPane *pane,BOOL forward){
        return [weakSelf handleHistoryMouseInPane:pane forward:forward];
    };
    self.window.clickedPane=^(DrawerPane *pane){ for(Desk *d in weakSelf.drawers) if(d.pane==pane){[weakSelf promote:d];break;} };
    self.window.configuredShortcut=^BOOL(NSEvent *e){return [weakSelf dispatchShortcutEvent:e];};
    [self updateShortcutCheat];
    NSNotificationCenter *nc=NSWorkspace.sharedWorkspace.notificationCenter;
    [nc addObserver:self selector:@selector(syncDock:) name:NSWorkspaceActiveSpaceDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(screenParametersChanged:) name:NSApplicationDidChangeScreenParametersNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(syncDock:) name:NSApplicationDidUnhideNotification object:NSApp];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(syncDock:) name:NSApplicationDidHideNotification object:NSApp];
    [nc addObserver:self selector:@selector(reloadDock:) name:NSWorkspaceDidLaunchApplicationNotification object:nil];
    [nc addObserver:self selector:@selector(reloadDock:) name:NSWorkspaceDidTerminateApplicationNotification object:nil];
    [nc addObserver:self selector:@selector(volumesChanged:) name:NSWorkspaceDidMountNotification object:nil];
    [nc addObserver:self selector:@selector(volumesChanged:) name:NSWorkspaceDidUnmountNotification object:nil];
    [nc addObserver:self selector:@selector(volumesChanged:) name:NSWorkspaceDidRenameVolumeNotification object:nil];
    [self.window center]; self.savedDesktopFrame=self.window.frame;
    NSArray *args=NSProcessInfo.processInfo.arguments;
    if(args.count>1 && [args[1] hasSuffix:@"smoke"]){
        [NSUserDefaults.standardUserDefaults setVolatileDomain:@{@"DefaultDrawerFolder":@"",@"DefaultDrawerWidth":@0,@"DefaultDrawerHeight":@0}
                                                       forName:NSArgumentDomain];
    }
    self.trackListerSession=(args.count==1);
    if(args.count==1) {
        self.shareScanTimer=[NSTimer timerWithTimeInterval:1.75 target:self selector:@selector(scanSharedFolders:) userInfo:nil repeats:YES];
        self.shareScanTimer.tolerance=.25;
        [NSRunLoop.mainRunLoop addTimer:self.shareScanTimer forMode:NSRunLoopCommonModes];
    }
    if(self.trackListerSession)[self restoreMainWindowAtLaunch111];
    [self.window makeKeyAndOrderFront:nil]; [self syncDock:nil];
    if(self.trackListerSession && [[self displaySettingsDefaults] boolForKey:wbMainNativeFull111])
        dispatch_async(dispatch_get_main_queue(),^{[self fullscreen:nil];});
    if(self.trackListerSession){
        [self restoreListerSessionIfEnabled:NSUserDefaults.standardUserDefaults];
        [self openStarterLayoutIfNeeded];
        dispatch_async(dispatch_get_main_queue(),^{[self offerCopyRecovery110];});
    }
    if(args.count==3 && [args[1] isEqualToString:@"--locale-ui-smoke"]) {
        BOOL polish=[args[2] isEqualToString:@"pl"];
        if(![self.window.title isEqualToString:polish?@"Szuflandia":@"DrawerLand"] ||
           ![NSApp.mainMenu itemWithTitle:polish?@"Widok":@"View"])exit(201);
        [self showSettings:nil];
        if(![self.settingsPanel.title isEqualToString:polish?@"Ustawienia DrawerLand":@"DrawerLand Settings"] ||
           ![self.languagePicker itemWithTitle:@"English"] || ![self.languagePicker itemWithTitle:@"Polski"])exit(202);
        NSPredicate *export=[NSPredicate predicateWithBlock:^BOOL(id v,NSDictionary *bindings){
            return [v isKindOfClass:NSButton.class] && [v action]==@selector(exportLanguageTemplate:); }];
        NSPredicate *import=[NSPredicate predicateWithBlock:^BOOL(id v,NSDictionary *bindings){
            return [v isKindOfClass:NSButton.class] && [v action]==@selector(importLanguage:); }];
        if([self.settingsDocument.subviews filteredArrayUsingPredicate:export].count!=1 ||
           [self.settingsDocument.subviews filteredArrayUsingPredicate:import].count!=1)exit(203);
        puts(polish?"OK: Polish menu and Settings":"OK: English menu and Settings");exit(0);
    } else if(args.count==3 && [args[1] isEqualToString:@"--v15-smoke"]) {
        NSURL *root=[NSURL fileURLWithPath:args[2] isDirectory:YES];
        NSURL *src=[root URLByAppendingPathComponent:@"Src" isDirectory:YES];
        NSURL *dstA=[root URLByAppendingPathComponent:@"Cel A" isDirectory:YES];
        NSURL *dstB=[root URLByAppendingPathComponent:@"Cel B" isDirectory:YES];
        NSView *surface=[NSView new];
        DrawerPane *left=[[DrawerPane alloc] initWithFrame:NSMakeRect(100,100,180,180)],*right=[DrawerPane new];
        [surface addSubview:left]; [surface addSubview:right];
        if(NSMinX(wbMagneticFrame(NSMakeRect(285,140,200,120),right))!=280 ||
           NSMinY(wbMagneticFrame(NSMakeRect(200,286,150,120),right))!=280 ||
           NSMinX(wbMagneticFrame(NSMakeRect(293,140,200,120),right))!=293 ||
           NSMinX(wbMagneticFrame(NSMakeRect(285,400,200,120),right))!=285)exit(181);
        NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
        NSMutableDictionary *overrides=[[ud volatileDomainForName:NSArgumentDomain] mutableCopy] ?: [NSMutableDictionary dictionary];
        overrides[@"VisibleDrawers"]=@12; overrides[@"Drawer2Path"]=src.path;
        [ud setVolatileDomain:overrides forName:NSArgumentDomain]; [self layoutSidebar];
        WBActionButton *custom=nil; NSUInteger launchers=0;
        for(WBActionButton *x in self.sidebar.subviews){
            if(![x isKindOfClass:WBActionButton.class])continue;
            if(x.action==@selector(openCustom:) && x.tag==2)custom=x;
            if(x.launcher && [x acceptsFirstMouse:nil])launchers++;
        }
        if(!custom || launchers!=4)exit(182);
        [custom performClick:nil]; [custom performClick:nil]; [custom performClick:nil];
        if(self.drawers.count!=3 || self.drawers[0].table==self.drawers[1].table)exit(183);
        Desk *a=self.drawers[0],*b=self.drawers[1],*c=self.drawers[2];
        [b.roleButton performClick:nil]; [c.roleButton performClick:nil];
        [b navigate:dstA remember:YES completion:nil]; [c navigate:dstB remember:YES completion:nil];
        if(!wbSameListerURL(a.directory,src) || !wbSameListerURL(b.directory,dstA) || !wbSameListerURL(c.directory,dstB))exit(184);
        [self promote:a]; [self.window makeFirstResponder:a.table];
        [a navigate:src remember:NO completion:^(BOOL ok){
            if(!ok || a.items.count!=3)exit(185);
            [a.table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
            [a.table togglePreview:nil]; WBPreviewWindow *preview=currentWBPreview;
            if(!preview || ![preview.title isEqualToString:@"01.txt"])exit(186);
            NSEvent *(^key)(unsigned short)=^NSEvent *(unsigned short code){
                return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:preview.windowNumber context:nil characters:@"" charactersIgnoringModifiers:@"" isARepeat:NO keyCode:code];
            };
            [preview sendEvent:key(126)]; if(a.table.selectedRow!=0)exit(187);
            [preview sendEvent:key(125)];
            if(a.table.selectedRow!=1 || ![preview.title isEqualToString:@"02.txt"] || currentWBPreview!=preview)exit(188);
            [preview sendEvent:key(125)]; if(![preview.title isEqualToString:@"03.txt"])exit(189);
            [preview sendEvent:key(125)]; if(a.table.selectedRow!=2)exit(190);
            [preview sendEvent:key(126)]; [preview sendEvent:key(53)];
            if(preview.isVisible || a.table.selectedRow!=1 || self.window.firstResponder!=a.table)exit(191);
            [a.roleMoveButton performClick:nil]; if(a.transferJob || !a.fileDecision)exit(192);
            [a closeFileDecision];
            [a.roleCopyButton performClick:nil]; if(!a.transferJob)exit(193);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,300*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                if(!a.fileDecision || !a.fileDecisionIsConfirmation)exit(193);
                [a.fileDecision.actions[1] performClick:nil];
            });
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,700*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                NSFileManager *fm=NSFileManager.defaultManager;
                NSString *(^read)(NSURL *,NSString *)=^NSString *(NSURL *folder,NSString *name){
                    return [NSString stringWithContentsOfURL:[folder URLByAppendingPathComponent:name] encoding:NSUTF8StringEncoding error:nil];
                };
                if(a.transferJob ||
                   ![read(dstA,@"02.txt") isEqualToString:@"nie nadpisuj"] ||
                   read(dstA,@"02 (kopia).txt")!=nil ||
                   ![read(dstB,@"02.txt") isEqualToString:@"drugi"] ||
                   ![read(src,@"02.txt") isEqualToString:@"drugi"])exit(194);
                [c.roleButton performClick:nil]; [a.roleMoveButton performClick:nil];
                if(!a.transferJob)exit(195);
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,300*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                    if(!a.fileDecision || !a.fileDecisionIsConfirmation)exit(195);
                    [a.fileDecision.actions[2] performClick:nil];
                });
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,700*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                    if(a.transferJob || [fm fileExistsAtPath:[src URLByAppendingPathComponent:@"02.txt"].path] ||
                       ![read(dstA,@"02.txt") isEqualToString:@"drugi"] || a.items.count!=2)exit(196);
                    puts("OK: magnes w obu osiach i zwalnianie, trzy niezależne listery, strzałki w Quick Look, kopiowanie do dwóch celów bez nadpisania, przeniesienie do jednego celu, cztery skróty z odroczoną aktywacją");
                    exit(0);
                });
            });
        }];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,12*NSEC_PER_SEC),dispatch_get_main_queue(),^{exit(197);});
    } else if(args.count==3 && [args[1] isEqualToString:@"--v14-smoke"]) {
        NSURL *root=[NSURL fileURLWithPath:args[2] isDirectory:YES];
        NSURL *victim=[root URLByAppendingPathComponent:@"Item 010.txt"],*pkg=[root URLByAppendingPathComponent:@"Program.app" isDirectory:YES];
        Desk *a=[self makeDrawer:root smoke:YES], *b=[self makeDrawer:root smoke:YES];
        if(fabs(NSHeight(a.driveStrip.frame)-41.4)>.01 || fabs(NSHeight(a.upButton.frame)-41.4)>.01)exit(161);
        void (^after)(CGFloat,dispatch_block_t)=^(CGFloat seconds,dispatch_block_t next){
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(seconds*NSEC_PER_SEC)),dispatch_get_main_queue(),next);
        };
        [a navigate:root remember:NO completion:^(BOOL ok){
            if(!ok || a.items.count<70)exit(162);
            NSUInteger appRow=[a.items indexOfObjectPassingTest:^BOOL(NSDictionary *item,NSUInteger i,BOOL *stop){return [[item[@"url"] path] isEqualToString:pkg.path];}];
            if(appRow==NSNotFound || [a.items[appRow][@"folder"] boolValue] || ![a.items[appRow][@"package"] boolValue])exit(163);
            [a openRow:appRow]; if(![a.testOpened.path isEqualToString:pkg.path])exit(164);
            [a.table selectRowIndexes:[NSIndexSet indexSetWithIndex:appRow] byExtendingSelection:NO]; [a fillSizes];
            after(.70,^{
                if([[a exactSize:a.items[appRow]] unsignedLongLongValue]!=13)exit(165);
                [b navigate:root remember:NO completion:^(BOOL loaded){
                    if(!loaded)exit(166);
                    NSUInteger row=[a.items indexOfObjectPassingTest:^BOOL(NSDictionary *item,NSUInteger i,BOOL *stop){return [[item[@"url"] path] isEqualToString:victim.path];}];
                    if(row==NSNotFound)exit(167);
                    NSURL *survivor=a.items[row+1][@"url"]; [a.table scrollRowToVisible:row+2];
                    [a.table selectRowIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(row,2)] byExtendingSelection:NO];
                    CGFloat scrollY=a.table.enclosingScrollView.contentView.bounds.origin.y;
                    NSUInteger count=a.items.count;
                    dispatch_semaphore_t first=dispatch_semaphore_create(0), second=dispatch_semaphore_create(0);
                    a.testListing=^NSError *(NSURL *u){dispatch_semaphore_wait(first,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC));return nil;};
                    b.testListing=^NSError *(NSURL *u){dispatch_semaphore_wait(second,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC));return nil;};
                    NSDictionary *identity=wbDeleteIdentity(victim); if(!identity)exit(168);
                    [a runDeletion:@[identity] permanent:YES];
                    after(.3,^{
                        if(!a.refreshing || !b.refreshing || a.items.count!=count || b.items.count!=count ||
                           [a.selectedFileURLs containsObject:victim] || fabs(a.table.enclosingScrollView.contentView.bounds.origin.y-scrollY)>1)exit(169);
                        dispatch_semaphore_signal(first); dispatch_semaphore_signal(second);
                        after(.4,^{
                            if(a.refreshing || b.refreshing || a.items.count!=count-1 || b.items.count!=count-1 || ![a.selectedFileURLs containsObject:survivor])exit(170);
                            a.testListing=^NSError *(NSURL *u){return [NSError errorWithDomain:NSPOSIXErrorDomain code:EIO userInfo:nil];};
                            [a navigate:root remember:NO completion:^(BOOL refreshed){
                                if(refreshed || a.items.count!=count-1 || ![a.status.stringValue containsString:@"poprzednią"])exit(171);
                                a.testListing=^NSError *(NSURL *u){if(wbSameListerURL(root,u))[NSThread sleepForTimeInterval:.45];return nil;};
                                [a navigate:root remember:NO completion:^(BOOL stale){exit(172);}];
                                [a navigate:pkg remember:YES completion:^(BOOL moved){
                                    if(!moved || !wbSameListerURL(a.directory,pkg) || a.items.count!=1)exit(173);
                                    after(.65,^{
                                        if(!wbSameListerURL(a.directory,pkg) || a.items.count!=1)exit(174);
                                        puts("OK: belka +15%, pakiet 13 B otwierany jako aplikacja, lista zachowana w dwóch oknach po skasowaniu, zaznaczenie zachowane, błąd bez wyczyszczenia listy, spóźniona odpowiedź nie zmienia innego folderu");
                                        exit(0);
                                    });
                                }];
                            }];
                        });
                    });
                }];
            });
        }];
        after(10,^{exit(175);});
    } else if(args.count==3 && [args[1] isEqualToString:@"--v13-smoke"]) {
        NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
        NSMutableDictionary *overrides=[NSMutableDictionary dictionaryWithDictionary:[ud volatileDomainForName:NSArgumentDomain]];
        void (^slots)(NSInteger)=^(NSInteger n){
            overrides[@"VisibleDrawers"]=@(n); overrides[@"Drawer12Path"]=@"/tmp/test-szuflada-12";
            [ud setVolatileDomain:overrides forName:NSArgumentDomain]; [self layoutSidebar];
            NSInteger buttons=0;
            for(WBActionButton *b in self.sidebar.subviews)
                if([b isKindOfClass:WBActionButton.class] && b.action==@selector(openCustom:)){
                    if(b.secondaryAction!=@selector(editCustom:))exit(131);
                    if(b.tag==12 && ![b.identifier isEqualToString:@"/tmp/test-szuflada-12"])exit(132);
                    buttons++;
                }
            if(buttons!=n)exit(133);
        };
        slots(12); slots(2); slots(12);
        NSMenuItem *connect=[actions.submenu itemWithTitle:DL(@"ui.connect_to_server")];
        if(![connect.keyEquivalent isEqualToString:@"k"] || connect.action!=@selector(connectToServer:))exit(134);
        NSURL *root=[NSURL fileURLWithPath:args[2] isDirectory:YES];
        Desk *a=[self makeDrawer:root smoke:YES],*b=[self makeDrawer:root smoke:YES],*c=[self makeDrawer:root smoke:YES];
        [a.roleButton performClick:nil]; [c.roleButton performClick:nil]; [self promote:b];
        if(!a.targetRole || b.targetRole || !c.targetRole || ![b.roleButton.title isEqualToString:DL(@"ui.source")])exit(136);
        NSArray *share=@[@{@"url":root,@"name":@"Udział testowy"}]; [b updateDriveStrip:share];
        if(b.driveStrip.documentView.subviews.count!=2)exit(137);
        WBActionButton *mac=b.driveStrip.documentView.subviews[0],*net=b.driveStrip.documentView.subviews[1];
        if(!mac.image || !net.image || NSMinX(mac.frame)<=NSMinX(net.frame) || ![net.hoverTitle isEqualToString:@"Udział testowy"])exit(138);
        NSEvent *(^pointer)(NSEventType,NSPoint)=^NSEvent *(NSEventType type,NSPoint point){
            if(type==NSEventTypeMouseEntered || type==NSEventTypeMouseExited)return [NSEvent enterExitEventWithType:type location:point modifierFlags:0 timestamp:0 windowNumber:self.window.windowNumber context:nil eventNumber:0 trackingNumber:1 userData:NULL];
            return [NSEvent mouseEventWithType:type location:point modifierFlags:0 timestamp:0 windowNumber:self.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
        };
        [net mouseEntered:pointer(NSEventTypeMouseEntered,[net convertPoint:NSMakePoint(10,10) toView:nil])];
        if(!net.hoverLabel || net.hoverLabel.superview!=b.pane)exit(139);
        [net mouseExited:pointer(NSEventTypeMouseExited,NSZeroPoint)]; if(net.hoverLabel)exit(140);
        [mac performClick:nil]; if(!isComputer(b.directory))exit(141);
        [net performClick:nil]; if(![b.directory.path isEqualToString:root.path])exit(142);
        [b updateDriveStrip:@[]]; if(b.driveStrip.documentView.subviews.count!=1)exit(143);
        [b navigate:root remember:NO completion:^(BOOL ok){
            if(!ok || b.items.count!=3)exit(144);
            [b tableView:b.table didClickTableColumn:b.table.tableColumns[0]];
            if(![b.items.firstObject[@"name"] isEqualToString:@"A-small.txt"])exit(145);
            [b.table selectRowIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0,2)] byExtendingSelection:NO];
            [b tableView:b.table didClickTableColumn:b.table.tableColumns[0]];
            if(![b.items.firstObject[@"name"] isEqualToString:@"Z-medium.txt"] || b.table.selectedRowIndexes.count!=2 || ![b.table.selectedRowIndexes containsIndex:2])exit(146);
            [b tableView:b.table didClickTableColumn:b.table.tableColumns[1]];
            if(![b.items.firstObject[@"name"] isEqualToString:@"Z-medium.txt"])exit(147);
            [b tableView:b.table didClickTableColumn:b.table.tableColumns[2]];
            if(![b.items.firstObject[@"name"] isEqualToString:@"A-small.txt"] || ![b.items.lastObject[@"name"] isEqualToString:@"M-large.txt"])exit(148);
            [b tableView:b.table didClickTableColumn:b.table.tableColumns[2]];
            if(![b.items.firstObject[@"name"] isEqualToString:@"M-large.txt"])exit(149);
            WBActionButton *skull=nil;
            for(WBActionButton *v in b.pane.subviews) if([v isKindOfClass:WBActionButton.class] && v.action==@selector(trashSelectedFiles:))skull=v;
            if(skull.secondaryAction!=@selector(deletePermanently:))exit(150);
            [b.table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
            NSURL *victim=b.items.firstObject[@"url"];
            NSRect listBefore=b.table.enclosingScrollView.frame;
            [skull rightMouseDown:pointer(NSEventTypeRightMouseDown,[skull convertPoint:NSMakePoint(12,12) toView:nil])];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                WBFileDecision *decision=b.fileDecision;
                if(!decision || self.window.firstResponder!=decision || !NSEqualRects(listBefore,b.table.enclosingScrollView.frame) || decision.chosen!=0 || ![decision.actions.lastObject.title isEqualToString:DL(@"ui.delete_permanently_2")] ||
                   ![NSFileManager.defaultManager fileExistsAtPath:victim.path])exit(151);
                NSEvent *escape=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:self.window.windowNumber context:nil characters:@"\e" charactersIgnoringModifiers:@"\e" isARepeat:NO keyCode:53];
                [decision keyDown:escape];
                if(![NSFileManager.defaultManager fileExistsAtPath:victim.path] || b.fileDecision)exit(152);
                puts("OK: 12 → 2 → 12 (folder zachowany), trzy sortowania i zaznaczenie, role, przyciski napędów i podpis, RMB Kosza z domyślnym Anuluj, mapowanie ⌘K i Fakturowni");
                printf("Dostępność procesu testowego: %s\n",AXIsProcessTrusted()?"TAK":"NIE");
                exit(0);
            });
        }];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,8*NSEC_PER_SEC),dispatch_get_main_queue(),^{exit(153);});
    } else if(args.count==2 && [args[1] isEqualToString:@"--desktop-fill-smoke"]) {
        self.fillDesktopEnabled=YES; [self fitDesktop];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,300*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            NSScreen *screen=self.window.screen; NSRect frame=self.window.frame;
            NSRect panel=self.floatingDock.frame;
            Desk *d=[self makeDrawer:computerURL() smoke:YES]; [d.pane toggleZoom];
            BOOL actual=screen && fabs(NSMinY(frame)-NSMinY(screen.frame))<1 && fabs(NSMaxY(frame)-NSMaxY(screen.visibleFrame))<1;
            BOOL safe=NSMinY(d.pane.frame)>=[self safeDesktopBottom] && NSMinY(panel)>=NSMinY(screen.visibleFrame);
            BOOL regular=!(self.window.styleMask & NSWindowStyleMaskFullScreen) && self.window.level==NSNormalWindowLevel;
            printf("okno y=%.1f, ekran y=%.1f, obszar nad Dockiem y=%.1f; kontrolki nad Dockiem: %s; zwykłe Biurko: %s\n",
                  NSMinY(frame),NSMinY(screen.frame),NSMinY(screen.visibleFrame),safe?"TAK":"NIE",regular?"TAK":"NIE");
            exit(actual&&safe&&regular?0:81);
        });
    } else if(args.count==2 && [args[1] isEqualToString:@"--dock-smoke"]) {
        self.floatingDockEnabled=YES;
        [self syncDock:nil];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,300*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            RunningAppPanel *panel=self.floatingDock;
            if(!panel.isVisible || panel.canBecomeKeyWindow || panel.canBecomeMainWindow || panel.hidesOnDeactivate ||
              !(panel.styleMask & NSWindowStyleMaskNonactivatingPanel) || panel.level!=NSFloatingWindowLevel ||
              self.dockContainer.superview!=panel.contentView)exit(61);
            if(!self.dockApps.count || self.dockApps.count!=self.dock.subviews.count)exit(62);
            CGFloat last=-1;
            for(RunningAppButton *button in self.dock.subviews){
                if(![button acceptsFirstMouse:nil] || [button needsPanelToBecomeKey])exit(63);
                if(NSMinY(button.frame)<=last || fabs(NSHeight(button.frame)-49.2)>.01 || (last>=0 && fabs(NSMinY(button.frame)-last-49.2)>.01) ||
                    fabs(button.font.pointSize-12.1)>.01 || (button.image && fabs(button.image.size.width-35.2)>.01))exit(66);
                last=NSMinY(button.frame);
            }
            if(!self.dock.isFlipped || !self.dockScroll.hasVerticalScroller || self.dockScroll.hasHorizontalScroller ||
               NSMinX([self dockRectInDesktop])<NSWidth(self.desktop.bounds)-dockReserve)exit(67);
            self.dockSuspended=YES; [self syncDock:nil];
            if(panel.isVisible || self.dockContainer.superview!=self.desktop)exit(64);
            self.dockSuspended=NO; [self syncDock:nil];
            if(!panel.isVisible || self.dockContainer.superview!=panel.contentView)exit(65);
            puts("OK: prawa strona, pionowa lista, przewijanie, ikony i tekst +10%; panel nie przejmuje aktywacji");exit(0);
        });
    } else if(args.count==3 && [args[1] isEqualToString:@"--features-smoke"]) {
        NSURL *root=[NSURL fileURLWithPath:args[2] isDirectory:YES];
        NSEvent *dbl=[NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:NSMakePoint(500,200) modifierFlags:0 timestamp:0 windowNumber:self.window.windowNumber context:nil eventNumber:0 clickCount:2 pressure:1];
        [desktop mouseDown:dbl]; Desk *first=self.active; [desktop mouseDown:dbl]; Desk *second=self.active;
        if(self.drawers.count!=2 || first==second)exit(41);
        NSRect before=second.pane.frame;
        DrawerGrip *g=(DrawerGrip *)second.pane.subviews.firstObject;
        [g mouseDown:dbl]; if(!second.pane.zoomed || !NSEqualRects(second.pane.frame,NSMakeRect(184,dockTop,w-184-dockReserve,h-52-dockTop)))exit(42);
        [g mouseDown:dbl]; if(second.pane.zoomed || !NSEqualRects(before,second.pane.frame))exit(43);
        if(![g.subviews.firstObject isKindOfClass:CloseGadget.class])exit(44);
        if(self.dockApps.count!=self.dock.subviews.count || self.dockApps.count==0)exit(45);
        for(NSRunningApplication *a in self.dockApps)if(a.activationPolicy!=NSApplicationActivationPolicyRegular || a.terminated)exit(46);
        [second navigate:root remember:YES completion:^(BOOL ok){
            if(!ok || ![second.copyablePath isEqualToString:root.path])exit(47);
            [second fillSizes];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,650*NSEC_PER_MSEC),dispatch_get_main_queue(), ^{
                NSURL *sub=[root URLByAppendingPathComponent:@"Szuflada" isDirectory:YES];
                if([second.sizes[sub.path][@"bytes"] unsignedLongLongValue]!=7 || [second.sizes[sub.path][@"partial"] boolValue]) { NSLog(@"size test path=%@ results=%@ jobs=%@ visible=%@ rows=%@ bounds=%@",sub.path,second.sizes,second.sizeJobs,NSStringFromRect(second.table.visibleRect),NSStringFromRange([second.table rowsInRect:second.table.visibleRect]),NSStringFromRect(second.table.bounds));exit(48); }
                second.pathView.stringValue=[root URLByAppendingPathComponent:@"Etykiety A4.pdf"].path;
                [second submitPath:nil];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,450*NSEC_PER_MSEC),dispatch_get_main_queue(), ^{
                    if(second.table.selectedRow<0 || ![second.copyablePath.lastPathComponent isEqualToString:@"Etykiety A4.pdf"])exit(49);
                    CGEventRef thumb=CGEventCreateMouseEvent(NULL,kCGEventOtherMouseDown,CGPointZero,(CGMouseButton)3);
                    CGEventSetIntegerValueField(thumb,kCGMouseEventButtonNumber,3);
                    NSEvent *event=[NSEvent eventWithCGEvent:thumb]; CFRelease(thumb);
                    if(event.buttonNumber!=3)exit(52);
                    [self.window sendEvent:event];
                    if(!isComputer(second.directory))exit(50);
                    printf("OK: 2 nowe okna, zoom i powrót, kursor zamykania, pasek %lu aplikacji, pełny rozmiar folderu 7 B, ścieżka pliku, Wstecz z myszy\n",(unsigned long)self.dockApps.count);
                    exit(0);
                });
            });
        }];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,8*NSEC_PER_SEC),dispatch_get_main_queue(),^{exit(51);});
    } else if(args.count==3 && [args[1] isEqualToString:@"--smoke"]) {
        NSURL *url=[NSURL fileURLWithPath:args[2] isDirectory:YES];
        Desk *a=[self openDrawer:url smoke:YES], *b=[self openDrawer:url.URLByDeletingLastPathComponent smoke:YES];
        NSRect f=a.pane.frame; DrawerGrip *g=(DrawerGrip *)a.pane.subviews.firstObject;
        g.original=f; g.start=NSZeroPoint;
        NSEvent *e=[NSEvent mouseEventWithType:NSEventTypeLeftMouseDragged location:NSMakePoint(30,0) modifierFlags:0 timestamp:0 windowNumber:self.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
        [g mouseDragged:e];
        if (self.drawers.count!=2 || a.table==b.table || a.history==b.history || NSMinX(a.pane.frame)<=NSMinX(f) || a.pane.superview!=self.desktop) exit(4);
        [b close:nil]; if(self.drawers.count!=1)exit(5);
        NSLog(@"OK: dwa okna, niezależne listy, przesuwanie i zamykanie");
        [a smokeAt:url];
    } else if(args.count==2 && [args[1] isEqualToString:@"--desktop-smoke"]) {
        NSInteger slotButtons=0;
        for(NSView *v in self.sidebar.subviews) if([v isKindOfClass:NSButton.class] && ((NSButton *)v).action==@selector(openCustom:)) slotButtons++;
        if(slotButtons!=[self drawerCount] || !desktop.openComputer)exit(21);
        NSEvent *e=[NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:NSMakePoint(500,200) modifierFlags:0 timestamp:0 windowNumber:self.window.windowNumber context:nil eventNumber:0 clickCount:2 pressure:1];
        [desktop mouseDown:e];
        Desk *d=self.active; if(!isComputer(d.directory) || d.table.tableColumns.count!=3 || ![d.caption.stringValue isEqualToString:computerName()])exit(22);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,6*NSEC_PER_SEC),dispatch_get_main_queue(),^{
            printf("Szuflady do ustawienia: %ld; napędy: %lu; kolumny: %ld\n",(long)slotButtons,(unsigned long)d.items.count,(long)d.table.numberOfColumns);
            exit(d.loading || !d.items.count ? 23:0);
        });
    } else {
        if(args.count==3 && [args[1] isEqualToString:@"--shares"]) {
            self.expectedShares=[args[2] integerValue];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,8*NSEC_PER_SEC),dispatch_get_main_queue(),^{ exit(8); });
        } else [NSApp activateIgnoringOtherApps:YES];
        [self volumesChanged:nil];
    }
}
-(NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    if(!activeFileJobs)return NSTerminateNow;
    NSBeep(); return NSTerminateCancel;
}
-(BOOL)windowShouldClose:(NSWindow *)sender {
    if(activeFileJobs){NSBeep();return NO;}
    if(sender==self.window){ [self saveMainWindowState111]; [self saveListerSession]; }
    return YES;
}
-(void)applicationWillTerminate:(NSNotification *)note {
    if(wbShareSizeCacheDirty)wbFlushShareSizes(YES);
    if(self.window.isVisible)[self saveMainWindowState111];
    [self saveListerSession];
}
-(BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender { return activeFileJobs==0; }
-(void)fullscreen:(id)sender {
    if(self.nativeFullscreenTransition111 || self.window.attachedSheet)return;
    if(![self mainWindowNativeFullscreen111]){
        if(!self.fillDesktopEnabled)[self rememberOrdinaryFrame111];
        self.nativeFullscreenTransition111=YES;
        [self restoreOrdinaryWindow111];
    }
    [self.window toggleFullScreen:nil];
}
-(void)windowDidResize:(NSNotification *)n { [self layoutDesktopSafety]; [self syncDock:n]; }
-(void)promote:(Desk *)d {
    self.active=d; [self updateListerAppearance];
    if(d.pane!=self.desktop.subviews.lastObject) {
        [self.desktop addSubview:d.pane positioned:NSWindowAbove relativeTo:nil];
    }
    [self keepProgramsOverlayOnTop111];
}
-(Desk *)openDrawer:(NSURL *)url smoke:(BOOL)smoke {
    for(Desk *old in self.drawers) if([old.rootURL.absoluteString isEqualToString:url.absoluteString]) { [self promote:old]; [self.window makeFirstResponder:old.table]; return old; }
    return [self makeDrawer:url smoke:smoke];
}
-(Desk *)makeDrawer:(NSURL *)url smoke:(BOOL)smoke { return [self makeDrawer:url smoke:smoke anchor:NULL]; }
-(void)toggleHiddenFromMenu:(id)sender {
    wbShowHiddenFiles=!wbShowHiddenFiles;
    for(Desk *desk in self.drawers){
        if(!desk.directory.isFileURL)continue;
        NSArray *cached=[folderCache objectForKey:desk.directory.path];
        if(cached)[desk replaceRowsPreservingContext:[desk orderedListingRows:cached]];
        [desk reload:nil];
    }
}
#import "ListerCompareActions.inc"
-(void)transferFrom:(Desk *)source moving:(BOOL)moving {
    if(!source || !source.pane.superview || source.transferJob || source.deleteBusy)return;
    if(source.targetRole){[source showFileIssue:DL(@"ui.this_lister_is_a_target") detail:DL(@"ui.select_files_in_a_lister_marked_source")];return;}
    NSArray *urls=source.selectedFileURLs;
    if(!urls.count){NSBeep();return;}
    NSMutableArray *targets=[NSMutableArray array];
    BOOL excluded=NO;
    for(Desk *other in self.drawers){
        if(other==source || !other.targetRole || !other.directory.isFileURL)continue;
        if(wbSameListerURL(source.directory,other.directory)){excluded=YES;continue;}
        BOOL found=NO;
        for(NSURL *url in targets)if(wbSameListerURL(url,other.directory)){found=YES;break;}
        if(!found)[targets addObject:other.directory];
    }
    if(moving && targets.count>1){
        [source showFileIssue:DL(@"ui.moving_requires_exactly_one_target") detail:DL(@"ui.leave_only_one_folder_marked_target")];return;
    }
    if(targets.count){[source queueFileJob:urls targets:targets moving:moving clipboard:-1];return;}
    if(excluded){[source showFileIssue:DL(@"ui.the_target_is_the_same_folder_as_the_source") detail:DL(@"ui.mark_a_different_folder_as_target")];return;}
    [source showMissingTargetHint];
}
-(Desk *)makeDrawer:(NSURL *)url smoke:(BOOL)smoke anchor:(const NSPoint *)anchor {
    Desk *d=[Desk new]; d.window=self.window; d.rootURL=url; d.smoke=smoke;
    CGFloat offset=24*(self.drawers.count%6);
    NSSize preferred=[self defaultDrawerSize];
    CGFloat maxW=NSWidth(self.desktop.bounds)-184-wbListerRightReserve(self.desktop), maxH=NSHeight(self.desktop.bounds)-52-[self safeDesktopBottom];
    CGFloat width=preferred.width>0?MAX(520,MIN(preferred.width,maxW)):MAX(520,MIN(695,maxW*.88));
    CGFloat height=preferred.height>0?MAX(260,MIN(preferred.height,maxH)):MAX(260,MIN(465,maxH-28));
    NSPoint location=anchor?NSMakePoint(anchor->x-12,anchor->y-height+13):NSMakePoint(194+offset,NSHeight(self.desktop.bounds)-height-65-offset);
    [d buildIn:self.desktop frame:NSMakeRect(location.x,location.y,width,height)];
    [d updateDriveStrip:self.shareRows];
    d.pane.safeBottom=[self safeDesktopBottom]; [d.pane constrain]; [self.drawers addObject:d]; [self promote:d];
    __weak WorkbenchApp *weakSelf=self; __weak Desk *weakD=d;
    d.requestGroupClose=^BOOL{return [weakSelf closeLinkedListersFrom:weakD];};
    d.roleDidToggle=^(BOOL target){
        WorkbenchApp *owner=weakSelf;Desk *member=weakD;
        Desk *other=member==owner.pairA?owner.pairB:member==owner.pairB?owner.pairA:nil;
        NSArray *group=wbGroupMembers(member.pane);
        if(other && group.count==2 && [group containsObject:other.pane])other.targetRole=!target;
    };
    d.requestTransfer=^(BOOL moving){[weakSelf transferFrom:weakD moving:moving];};
    d.requestCompare=^(NSButton *button){[weakSelf chooseCompareTargetFrom:weakD button:button];};
    d.requestClone=^(BOOL parent){[weakSelf openCloneFor:weakD atParent:parent];};
    d.table.configuredKey=^BOOL(NSEvent *event){
        if(!weakD || weakSelf.active!=weakD)return NO;
        return [weakSelf dispatchShortcutEvent:event];
    };
    d.table.trashKey=^BOOL(BOOL repeated){return [weakSelf trashFromKeyboardIn:weakD repeated:repeated];};
    d.didCopy=^(NSURL *target) {
        for(Desk *other in weakSelf.drawers)
            if(other!=weakD && other.directory.isFileURL &&
                [other.directory.URLByStandardizingPath.path isEqualToString:target.URLByStandardizingPath.path]) [other reload:nil];
    };
    d.didDelete=^(NSURL *target,NSArray<NSURL *> *urls) {
        for(Desk *other in weakSelf.drawers)
            if(other!=weakD && wbSameListerURL(other.directory,target))[other refreshAfterDeletion:urls completion:nil];
    };
    d.didCopyItems=^(NSURL *target,NSArray<NSURL *> *urls) {
        for(Desk *other in weakSelf.drawers)
            if(other!=weakD && other.directory.isFileURL &&
                [other.directory.URLByStandardizingPath.path isEqualToString:target.URLByStandardizingPath.path])
                [other refreshCopiedItems:urls];
    };
    d.onClose=^{
        Desk *closed=weakD; WorkbenchApp *owner=weakSelf;
        if(closed==owner.pairA || closed==owner.pairB)[owner endPair];
        [owner.drawers removeObjectIdenticalTo:closed];
        if(owner.active==closed){
            owner.active=nil;
            if(owner.drawers.lastObject)[owner promote:owner.drawers.lastObject];
        }
        [owner updateListerAppearance];
    };
    [self.window makeFirstResponder:d.table];
    if(!smoke) [d navigate:url remember:NO completion:nil];
    return d;
}
-(void)reload:(id)sender { [self.active reload:nil]; [self volumesChanged:nil]; }
-(void)chooseWork:(id)sender { [[self openDrawer:self.work smoke:NO] chooseWork:nil]; }
-(void)showWork:(id)sender { [self openDrawer:self.work smoke:NO]; }
-(void)showApps:(id)sender { [self openDrawer:[NSURL fileURLWithPath:@"/Applications" isDirectory:YES] smoke:NO]; }
-(void)showVolumes:(id)sender { [self openDrawer:[NSURL fileURLWithPath:@"/Volumes" isDirectory:YES] smoke:NO]; }
-(void)webAppError:(NSString *)name explanation:(NSString *)message {
    NSString *title=[NSString stringWithFormat:DL(@"ui.couldn_t_open_2"),name];
    if(self.active && self.active.pane.superview){[self.active showFileIssue:title detail:message];return;}
    NSString *detail=[NSString stringWithFormat:@"%@. %@",title,message];
    NSTextField *notice=label(detail,13,NSFontWeightSemibold,wbThemeColor(WBThemeNoticeInk),
        NSMakeRect(194,[self safeDesktopBottom]+8,MAX(320,NSWidth(self.desktop.bounds)-dockReserve-205),25));
    notice.accessibilityLabel=detail; notice.toolTip=detail;
    notice.autoresizingMask=NSViewWidthSizable|NSViewMaxYMargin;
    [self.desktop addSubview:notice];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,6*NSEC_PER_SEC),dispatch_get_main_queue(),^{ [notice removeFromSuperview]; });
}
-(void)openShare:(NSButton *)sender { [self openDrawer:[NSURL fileURLWithPath:sender.identifier isDirectory:YES] smoke:NO]; }
-(void)networkShareMenu:(NSButton *)sender {
    if(!sender.identifier.length)return;
    NSMenu *menu=[NSMenu new];
    NSMenuItem *unmount=[menu addItemWithTitle:DL(@"ui.unmount_share") action:@selector(unmountFromMenu:) keyEquivalent:@""];
    unmount.target=self;
    NSData *identity=wbMountedShares[sender.identifier];
    unmount.representedObject=@{@"path":sender.identifier,@"id":identity?:[NSData data]};
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,NSHeight(sender.bounds)) inView:sender];
}
-(void)unmountFromMenu:(NSMenuItem *)sender {
    NSDictionary *entry=sender.representedObject;
    [self requestUnmountShare:entry[@"path"] expectedID:entry[@"id"]];
}
-(void)unmountFailure:(NSString *)path detail:(NSString *)detail {
    NSString *title=[NSString localizedStringWithFormat:DL(@"ui.unmount_failed"),path.lastPathComponent];
    NSString *message=[NSString stringWithFormat:@"%@. %@",title,detail];
    NSTextField *notice=label(message,13,NSFontWeightSemibold,NSColor.systemOrangeColor,
       NSMakeRect(194,[self safeDesktopBottom]+8,MAX(180,NSWidth(self.desktop.bounds)-dockReserve-205),30));
    notice.accessibilityLabel=message;notice.toolTip=message;notice.autoresizingMask=NSViewWidthSizable|NSViewMaxYMargin;
    [self.desktop addSubview:notice];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,7*NSEC_PER_SEC),dispatch_get_main_queue(),^{[notice removeFromSuperview];});
}
-(void)requestUnmountShare:(NSString *)path expectedID:(NSData *)expected {
    if(!path.length || [self.unmountingShares containsObject:path])return;
    if(activeFileJobs>0 || [self.drawers indexOfObjectPassingTest:^BOOL(Desk *d,NSUInteger i,BOOL *stop){return d.deleteBusy;}]!=NSNotFound){
        [self unmountFailure:path detail:DL(@"ui.unmount_busy")];return;
    }
    NSData *current=wbNetworkMounts()[path];
    if(!current || (expected.length && ![current isEqual:expected])){
        [self unmountFailure:path detail:DL(@"ui.unmount_gone")]; [self volumesChanged:nil];return;
    }
    if(!self.unmountingShares)self.unmountingShares=[NSMutableSet new];
    [self.unmountingShares addObject:path];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        NSData *mount=wbNetworkMounts()[path];
        BOOL same=[mount isEqual:current];
        NSError *error=nil;
        BOOL ok=same && [NSWorkspace.sharedWorkspace unmountAndEjectDeviceAtURL:[NSURL fileURLWithPath:path isDirectory:YES] error:&error];
        dispatch_async(dispatch_get_main_queue(),^{
            [self.unmountingShares removeObject:path];
            if(!ok){
                NSString *detail=!same?DL(@"ui.unmount_gone"):(error.localizedDescription?:DL(@"ui.unmount_occupied"));
                [self unmountFailure:path detail:detail];
            } 
            [self scanSharedFolders:nil]; [self volumesChanged:nil];
        });
    });
}
-(void)volumesChanged:(NSNotification *)n {
    NSUInteger request=++self.shareRevision;
    [folderCache removeObjectForKey:computerURL().absoluteString];
    for(Desk *d in self.drawers) if(isComputer(d.directory)) [d reload:nil];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        NSArray *shares=[[drives() filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"remote == YES"]]
           sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){return [a[@"name"] localizedStandardCompare:b[@"name"]];}];
        dispatch_async(dispatch_get_main_queue(), ^{
            if(request!=self.shareRevision) return;
            self.shareRows=shares; [self layoutSidebar];
            for(Desk *d in self.drawers)[d updateDriveStrip:shares];
            if(self.expectedShares>0) {
                NSUInteger buttons=0;
                for(NSView *v in self.sidebar.subviews) if([v isKindOfClass:NSButton.class] && ((NSButton *)v).action==@selector(openShare:) && v.identifier.length && ((NSButton *)v).image && v.frame.origin.y>290) buttons++;
                printf("Ikony sieciowe: %lu; oczekiwane co najmniej %ld\n",(unsigned long)buttons,(long)self.expectedShares);
                exit(buttons>=self.expectedShares?0:7);
            }
        });
    });
}
@end

// Opt-in regression using the shipped lister view and synthetic rows only.
static int wbColumnsSmoke(void) {
    (void)[NSApplication sharedApplication];
    NSView *host=[[NSView alloc] initWithFrame:NSMakeRect(0,0,1800,680)];
    Desk *d=[Desk new];
    [d buildIn:host frame:NSMakeRect(0,0,520,380)];
    NSScrollView *list=d.table.enclosingScrollView;
    NSString *longName=[@"" stringByPaddingToLength:220 withString:@"Zażółć gęślą jaźń " startingAtIndex:0];
    NSMutableArray *rows=[NSMutableArray array];
    for(int i=0;i<60;i++)
        [rows addObject:@{@"name":i==0?longName:[NSString stringWithFormat:@"Item %d",i],
          @"date":[NSDate dateWithTimeIntervalSince1970:1700060000],@"size":@(9000000000000LL+i),@"folder":@NO}];
    d.items=rows; [d.table reloadData];
    for(NSNumber *style in @[@(NSScrollerStyleLegacy),@(NSScrollerStyleOverlay)]){
        list.scrollerStyle=style.integerValue;
        CGFloat previousName=0;
        for(NSNumber *width in @[@360,@421,@520,@695,@1200,@390,@360]){
            [d.pane setFrameSize:NSMakeSize(width.doubleValue,380)];
            [host layoutSubtreeIfNeeded];
            CGFloat clip=NSWidth(list.contentView.bounds), name=d.table.tableColumns[0].width;
            CGFloat right=NSMaxX([d.table rectOfColumn:2]);
            CGFloat headerRight=NSMaxX([d.table.headerView headerRectOfColumn:2]);
            if(d.table.numberOfColumns!=3 || d.table.tableColumns[1].width<110 || d.table.tableColumns[2].width<72 ||
               name<72 || right>clip+.1 || headerRight>clip+.1 || right<clip-6) {
                fprintf(stderr,"column layout: scroller=%ld pane %.0f clip %.0f right %.0f header %.0f name %.0f date %.0f size %.0f\\n",
                  (long)style.integerValue,width.doubleValue,clip,right,headerRight,name,d.table.tableColumns[1].width,d.table.tableColumns[2].width);
                return 61;
            }
            if(width.intValue==1200 && name<previousName+400)return 62;
            previousName=name;
            NSTableCellView *view=(NSTableCellView *)[d tableView:d.table viewForTableColumn:d.table.tableColumns[0] row:0];
            if(!view.textField.usesSingleLineMode || view.textField.lineBreakMode!=NSLineBreakByTruncatingMiddle ||
               ![view.textField.toolTip isEqualToString:longName])return 63;
        }
    }
    [d tableView:d.table didClickTableColumn:d.table.tableColumns[2]];
    if(![d.sortKey isEqualToString:@"size"] || d.items.count!=60 ||
       [d.items.firstObject[@"size"] longLongValue]!=9000000000000LL)return 64;
    [d tableView:d.table didClickTableColumn:d.table.tableColumns[2]];
    if([d.items.firstObject[@"size"] longLongValue]!=9000000000059LL)return 65;
    puts("PASS: real lister, 360–1200 pt, vertical scroller (legacy/overlay), long names, sorting both ways");
    return 0;
}

#import "LocaleSmoke.inc"
#import "NavigationSmoke.inc"
int main(void) {
    @autoreleasepool {
        NSArray<NSString *> *args=NSProcessInfo.processInfo.arguments;
        if(args.count==3 && [args[1] isEqualToString:@"--locale-smoke"])return DLRunLocaleSmoke(args[2]);
        DLStart(args.count==3 && [args[1] isEqualToString:@"--locale-ui-smoke"]?args[2]:nil);
        if(args.count==3 && [args[1] isEqualToString:@"--v102-navigation-smoke"])return wb102NavigationSmoke(args[2]);
        if([args.lastObject isEqualToString:@"--v20-columns-smoke"])return wbColumnsSmoke();
        if([NSProcessInfo.processInfo.arguments.lastObject isEqualToString:@"--finder-probe"]) {
            pid_t pid=[NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.finder"].firstObject.processIdentifier;
            if(!pid || !AXIsProcessTrusted())return 91;
            AXUIElementRef ref=AXUIElementCreateApplication(pid);
            NSArray *old=wbAXRead(ref,kAXWindowsAttribute)?:@[];
            NSRunningApplication *finder=[NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.finder"].firstObject;
            [finder activateWithOptions:0]; [NSThread sleepForTimeInterval:.20];
            BOOL invoked=wbFinderConnect(pid); [NSThread sleepForTimeInterval:.55];
            NSArray *windows=wbAXRead(ref,kAXWindowsAttribute)?:@[];
            BOOL dialog=NO;
            for(id window in windows){
                if([old containsObject:window])continue;
                AXUIElementRef el=(__bridge AXUIElementRef)window;
                NSString *title=wbAXRead(el,kAXTitleAttribute);
                printf("Nowe okno Findera: %s\n",title.UTF8String ?: "(brak tytułu)");
                NSString *fold=[title stringByFoldingWithOptions:NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch locale:nil];
                if([fold containsString:@"server"] || [fold containsString:@"serwer"]){
                    dialog=YES; id close=wbAXRead(el,kAXCloseButtonAttribute);
                    if(close)AXUIElementPerformAction((__bridge AXUIElementRef)close,kAXPressAction);
                    else {
                        for(id child in wbAXRead(el,kAXChildrenAttribute)){
                            AXUIElementRef c=(__bridge AXUIElementRef)child;
                            NSString *label=wbAXRead(c,kAXTitleAttribute);
                            if([@[@"Cancel",@"Anuluj"] containsObject:label?:@""]) { AXUIElementPerformAction(c,kAXPressAction);break; }
                        }
                    }
                }
            }
            printf("Wywołanie menu %d; nowe okno %d\n",invoked,dialog);
            CFRelease(ref); return invoked && dialog?0:92;
        }
    NSApplication *app=NSApplication.sharedApplication;
        WorkbenchApp *desk=[WorkbenchApp new]; app.delegate=desk; [app run];
    }
    return 0;
}
