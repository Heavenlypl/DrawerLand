// Experimental per-lister icon view. Existing table remains the model and command source.
typedef NS_ENUM(NSInteger, WBListingMode) { WBListingDetails, WBListingSimple, WBListingIcons };

@interface WBIconGrid : NSCollectionView
@property(copy) void (^openItem)(NSInteger);
@property(copy) void (^selectItem)(NSInteger);
@property(copy) BOOL (^handleKey)(NSEvent *);
@property(copy) NSURL *(^folderAtItem)(NSInteger);
@property(copy) void (^revealFolder)(NSURL *);
@property WBDragSpring *spring;
-(NSInteger)itemAtWindowPoint:(NSPoint)point;
-(void)updateSpring:(id<NSDraggingInfo>)drag;
@end
@implementation WBIconGrid
-(NSInteger)itemAtWindowPoint:(NSPoint)point {
    NSPoint location=[self convertPoint:point fromView:nil];
    if(!NSPointInRect(location,self.visibleRect))return -1;
    NSIndexPath *index=[self indexPathForItemAtPoint:location];
    if(index)return (NSInteger)index.item;
    // During a drag AppKit may not hit-test an item being redrawn. The layout
    // rectangle is the authority for the full tile, including the text below it.
    for(NSCollectionViewLayoutAttributes *attr in [self.collectionViewLayout layoutAttributesForElementsInRect:NSMakeRect(location.x,location.y,1,1)]){
        if(attr.representedElementCategory==NSCollectionElementCategoryItem && NSPointInRect(location,attr.frame))
            return (NSInteger)attr.indexPath.item;
    }
    return -1;
}
-(void)mouseDown:(NSEvent *)e {
    NSInteger i=[self itemAtWindowPoint:e.locationInWindow];
    if(e.clickCount==2 && i>=0 && self.openItem){self.openItem(i);return;}
    [super mouseDown:e];
}
-(NSMenu *)menuForEvent:(NSEvent *)e {if(self.selectItem)self.selectItem([self itemAtWindowPoint:e.locationInWindow]);return self.menu;}
-(void)keyDown:(NSEvent *)e {if(!self.handleKey || !self.handleKey(e))[super keyDown:e];}
-(void)updateSpring:(id<NSDraggingInfo>)drag {
    if(!self.spring)self.spring=[WBDragSpring new];
    NSURL *target=self.folderAtItem?self.folderAtItem([self itemAtWindowPoint:drag.draggingLocation]):nil;
    __weak WBIconGrid *weak=self;
    [self.spring track:drag target:target options:wbDragSpringDelay(NSUserDefaults.standardUserDefaults)
        reveal:^BOOL(NSURL *folder,NSPoint point){
            WBIconGrid *grid=weak;
            if(!grid.window || !grid.folderAtItem || ![grid.folderAtItem([grid itemAtWindowPoint:point]) isEqual:folder] || !grid.revealFolder)return NO;
            grid.revealFolder(folder);return YES;
        }];
}
-(BOOL)wantsPeriodicDraggingUpdates {return YES;}
-(NSDragOperation)draggingEntered:(id<NSDraggingInfo>)drag {NSDragOperation op=[super draggingEntered:drag];[self updateSpring:drag];return op;}
-(NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)drag {NSDragOperation op=[super draggingUpdated:drag];[self updateSpring:drag];return op;}
-(void)draggingExited:(id<NSDraggingInfo>)drag {[self.spring reset];[super draggingExited:drag];}
-(BOOL)performDragOperation:(id<NSDraggingInfo>)drag {BOOL ok=[super performDragOperation:drag];[self.spring reset];return ok;}
@end

static NSString *const wbListerIconSizeKey=@"ListerIconSize";
enum { wbListerIconMin=40, wbListerIconMax=112, wbListerIconDefault=68 };
static NSInteger wbClampIconSize(NSInteger v) {return MIN(wbListerIconMax,MAX(wbListerIconMin,v));}
static NSInteger wbListerIconSize(NSUserDefaults *d) {
    id value=[d objectForKey:wbListerIconSizeKey];
    return [value isKindOfClass:NSNumber.class]?wbClampIconSize([value integerValue]):wbListerIconDefault;
}
static NSSize wbIconTileSize(NSInteger iconSize) {
    return NSMakeSize(MAX(94,iconSize+56),iconSize+44);
}

@interface WBIconArtworkRequest : NSObject
@property(atomic) BOOL cancelled;
@property(copy) NSString *cacheKey;
@end
@implementation WBIconArtworkRequest @end

@interface WBIconTile : NSCollectionViewItem
@property WBIconArtworkRequest *artwork;
@property(nonatomic) BOOL compareMarked,patternCurrent;
-(void)cancelArtwork;
-(void)fitArtworkSize:(NSInteger)iconSize;
@property NSTextField *nameField;
@property NSImageView *picture;
@end
@implementation WBIconTile
-(void)loadView {
    self.view=[[NSView alloc] initWithFrame:(NSRect){NSZeroPoint,wbIconTileSize(wbListerIconDefault)}];
    self.view.wantsLayer=YES; self.view.layer.cornerRadius=5;
    self.picture=[[NSImageView alloc] initWithFrame:NSZeroRect];
    self.picture.imageScaling=NSImageScaleProportionallyUpOrDown;
    [self.view addSubview:self.picture];
    self.nameField=[NSTextField wrappingLabelWithString:@""];
    self.nameField.frame=NSZeroRect;
    self.nameField.alignment=NSTextAlignmentCenter;
    self.nameField.font=[NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    self.nameField.textColor=wbThemeColor(WBThemeInk);
    self.nameField.maximumNumberOfLines=2;
    self.nameField.lineBreakMode=NSLineBreakByTruncatingTail;
    [self.view addSubview:self.nameField];
    [self fitArtworkSize:wbListerIconDefault];
}
-(void)fitArtworkSize:(NSInteger)iconSize {
    CGFloat width=wbIconTileSize(iconSize).width;
    self.picture.frame=NSMakeRect((width-iconSize)/2,42,iconSize,iconSize-5);
    self.nameField.frame=NSMakeRect(4,4,width-8,34);
}
-(void)updateMarker {
    self.view.layer.borderWidth=(self.compareMarked || self.patternCurrent)?2:0;
    self.view.layer.borderColor=wbThemeColor(self.patternCurrent?WBThemeSearchBlueMarker:WBThemeSearchAmberMarker).CGColor;
}
-(void)setCompareMarked:(BOOL)value {_compareMarked=value;[self updateMarker];}
-(void)setPatternCurrent:(BOOL)value {_patternCurrent=value;[self updateMarker];}
-(void)setSelected:(BOOL)selected {
    [super setSelected:selected];
    self.view.layer.backgroundColor=selected?NSColor.selectedContentBackgroundColor.CGColor:NSColor.clearColor.CGColor;
    self.nameField.textColor=selected?NSColor.whiteColor:wbThemeColor(WBThemeInk);
}
-(void)cancelArtwork {self.artwork.cancelled=YES; self.artwork=nil;}
-(void)prepareForReuse {[super prepareForReuse]; [self cancelArtwork]; self.picture.image=nil;}
-(void)dealloc {_artwork.cancelled=YES;}
@end

static BOOL wbMayThumbnail(NSDictionary *entry) {
    NSURL *url=entry[@"url"]; if(!url.isFileURL || entry[@"volume"] || [entry[@"folder"] boolValue] || [entry[@"package"] boolValue])return NO;
    static NSSet *suffixes; static dispatch_once_t once;
    dispatch_once(&once,^{suffixes=[NSSet setWithArray:@[@"jpg",@"jpeg",@"png",@"gif",@"tif",@"tiff",@"heic",@"heif",@"avif",@"webp",@"bmp",@"dng",@"nef",@"arw",@"cr2",@"cr3",@"ico",@"icns",@"psd",@"jp2"]];});
    return [suffixes containsObject:url.pathExtension.lowercaseString];
}
static CGImageRef wbCreateIconThumbnail(NSURL *url) CF_RETURNS_RETAINED {
    struct stat status;
    if(lstat(url.fileSystemRepresentation,&status)!=0 || !S_ISREG(status.st_mode) || status.st_size<=0 || status.st_size>80*1024*1024)return NULL;
#ifdef SF_DATALESS
    if(status.st_flags & SF_DATALESS)return NULL;
#endif
    CGImageSourceRef src=CGImageSourceCreateWithURL((__bridge CFURLRef)url,(__bridge CFDictionaryRef)@{(__bridge NSString *)kCGImageSourceShouldCache:@NO});
    if(!src)return NULL;
    NSDictionary *properties=CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src,0,NULL));
    double width=[properties[(__bridge NSString *)kCGImagePropertyPixelWidth] doubleValue];
    double height=[properties[(__bridge NSString *)kCGImagePropertyPixelHeight] doubleValue];
    if(width<=0 || height<=0 || width*height>200000000){CFRelease(src);return NULL;}
    NSDictionary *options=@{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
                            (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@YES,
                            (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@256,
                            (__bridge NSString *)kCGImageSourceShouldCacheImmediately:@YES};
    CGImageRef image=CGImageSourceCreateThumbnailAtIndex(src,0,(__bridge CFDictionaryRef)options);
    CFRelease(src);return image;
}


static BOOL wbIconIsApp(NSURL *url) {
    return url.isFileURL && [url.pathExtension.lowercaseString isEqualToString:@"app"];
}
static WBPreviewAvailability wbIconAvailability(NSURL *url,NSError **err) {
    WBPreviewAvailability state=wbPreviewAvailability(url,err);
#ifdef SF_DATALESS
    if(state==WBPreviewLocal && [url.path hasPrefix:[NSHomeDirectory() stringByAppendingPathComponent:@"Library/Mobile Documents/"]]){
        struct stat st;
        if(!lstat(url.fileSystemRepresentation,&st) && (st.st_flags&SF_DATALESS))return WBPreviewCloudPending;
    }
#endif
    return state;
}
static BOOL wbIconCloudReady(NSURL *url,WBIconArtworkRequest *request,WBPreviewProbe probe,WBPreviewDownload download,
                             NSTimeInterval timeout,NSTimeInterval interval) {
    if(request.cancelled)return NO;
    NSError *issue=nil;
    if(probe(url,&issue)==WBPreviewLocal)return YES;
    NSURL *fresh=[NSURL fileURLWithPath:url.path];
    // The system is asked for only a visible, supported image. Never download an
    // app bundle. A read failure stays an icon, not an alert or an empty cell.
    if(request.cancelled || !download(fresh,&issue))return NO;
    NSTimeInterval end=NSProcessInfo.processInfo.systemUptime+timeout;
    do{
        if(request.cancelled)return NO;
        if(probe(fresh,&issue)==WBPreviewLocal)return YES;
        [NSThread sleepForTimeInterval:interval];
    }while(NSProcessInfo.processInfo.systemUptime<end);
    return NO;
}
