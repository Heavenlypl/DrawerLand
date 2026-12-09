#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(C,M) do { if(!(C)){fprintf(stderr,"%s at %d\n",M,__LINE__);return 1;} }while(0)
@interface WBIconSmokeDrag : NSObject
@property NSPasteboard *draggingPasteboard;
@property NSPoint draggingLocation;
@property NSInteger draggingSequenceNumber;
@property NSDragOperation draggingSourceOperationMask;
@end
@implementation WBIconSmokeDrag @end
@interface WBIconSmokeDesk : Desk
@property NSURL *revealed,*droppedInto;
@end
@implementation WBIconSmokeDesk
-(void)navigate:(NSURL *)url remember:(BOOL)remember completion:(void (^)(BOOL))done {
    self.revealed=url; self.directory=url;
    NSURL *child=[url URLByAppendingPathComponent:@"subfolder" isDirectory:YES];
    self.items=@[@{@"url":child,@"name":child.lastPathComponent,@"folder":@YES}];
    [self.table reloadData];
    if(done)done(YES);
}
-(void)queueCopies:(NSArray<NSURL *> *)files into:(NSURL *)dst {self.droppedInto=dst;}
@end

static void spin(void){[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.035]];}
int main(void) {
 @autoreleasepool {
    [NSApplication sharedApplication];
    NSURL *tmp=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
    NSFileManager *fm=NSFileManager.defaultManager;
    CHECK([fm createDirectoryAtURL:tmp withIntermediateDirectories:YES attributes:nil error:NULL],"make isolated fixture");
    NSURL *png=[tmp URLByAppendingPathComponent:@"square.png"];
    NSBitmapImageRep *bitmap=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:40 pixelsHigh:26 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    memset(bitmap.bitmapData,0xff,bitmap.bytesPerRow*bitmap.pixelsHigh);
    CHECK([[bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToURL:png atomically:YES],"write picture");
    CGImageRef check=wbCreateIconThumbnail(png);
    CHECK(check && CGImageGetWidth(check)==40 && CGImageGetHeight(check)==26,"make real thumbnail");
    CGImageRelease(check);

    WBWindow *win=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,710,510) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    WBIconSmokeDesk *d=[WBIconSmokeDesk new]; d.window=win;
    [d buildIn:win.contentView frame:NSMakeRect(0,0,680,480)];
    Desk *other=[Desk new]; other.window=win;
    [other buildIn:win.contentView frame:NSMakeRect(0,0,550,280)];
    d.directory=tmp; d.listLoaded=YES;
    NSString *full=@"A program with a very long two-line display name.app";
    NSURL *systemApp=[NSURL fileURLWithPath:@"/System/Applications/Calculator.app" isDirectory:YES];
    CHECK([fm fileExistsAtPath:systemApp.path],"installed system app fixture");
    d.items=@[@{@"url":png,@"name":@"square.png",@"size":@100},
              @{@"name":@"b.txt",@"url":[tmp URLByAppendingPathComponent:@"b.txt"],@"size":@20},
              @{@"name":@"folder",@"url":[tmp URLByAppendingPathComponent:@"folder"],@"folder":@YES},@{@"name":full,@"url":systemApp,@"package":@YES}];
    [d.table reloadData]; [d.table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    [win.contentView layoutSubtreeIfNeeded];
    NSTableColumn *date=[d.table tableColumnWithIdentifier:@"date"],*size=[d.table tableColumnWithIdentifier:@"size"];
    CHECK(!date.hidden && !size.hidden && !d.iconGrid,"start in Details without grid");
    CHECK(NSMinX(d.viewModeButton.frame)>=NSMaxX(d.roleMoveButton.frame) &&
          NSMinX(d.folderCreateButton.frame)>=NSMaxX(d.viewModeButton.frame),"button after Move");
    [d.viewModeButton performClick:nil];
    CHECK(d.listingMode==WBListingSimple && date.hidden && !size.hidden && d.table.selectedRow==1,"Simple keeps size and selection");
    CHECK(other.listingMode==WBListingDetails,"per lister state");
    [d.viewModeButton performClick:nil];
    [win.contentView layoutSubtreeIfNeeded]; spin();
    CHECK(d.listingMode==WBListingIcons && d.table.enclosingScrollView.hidden && !d.iconScroll.hidden && d.iconGrid.numberOfSections==1,"show icon grid");
    NSIndexPath *img=[NSIndexPath indexPathForItem:0 inSection:0],*text=[NSIndexPath indexPathForItem:1 inSection:0],*folder=[NSIndexPath indexPathForItem:2 inSection:0];
    CHECK([d.iconGrid.selectionIndexPaths containsObject:text],"selection stays when switching");
    WBIconTile *tile=(WBIconTile *)[d.iconGrid itemAtIndexPath:img];
    CHECK(tile && [tile.nameField.stringValue isEqual:@"square.png"],"image and filename tile");
    for(NSUInteger i=0;i<60 && tile.picture.image.template;i++)spin();
    CHECK(tile.picture.image && !tile.picture.image.template && fabs(tile.picture.image.size.width/tile.picture.image.size.height-40.0/26.0)<.1,"real thumbnail replaces placeholder");
    NSIndexPath *appIndex=[NSIndexPath indexPathForItem:3 inSection:0];
    WBIconTile *appTile=(WBIconTile *)[d.iconGrid itemAtIndexPath:appIndex];
    CHECK(appTile && appTile.nameField.maximumNumberOfLines==2 && !appTile.nameField.usesSingleLineMode &&
          [appTile.nameField.toolTip isEqual:full] && NSHeight(appTile.nameField.frame)>=32,"two readable lines and complete name on hover");
    for(NSUInteger i=0;i<80 && appTile.picture.image.template;i++)spin();
    CHECK(appTile.picture.image && !appTile.picture.image.template &&
          appTile.picture.image.representations.count>0,"macOS provides actual artwork for a real app");
    WBIconArtworkRequest *req=[WBIconArtworkRequest new];
    __block NSUInteger probes=0,downloads=0;
    WBPreviewProbe mock=^WBPreviewAvailability(NSURL *url,NSError **err){return ++probes>=3?WBPreviewLocal:WBPreviewCloudPending;};
    WBPreviewDownload materialize=^BOOL(NSURL *url,NSError **err){++downloads;return YES;};
    CHECK(wbIconCloudReady(png,req,mock,materialize,.4,.01) && downloads==1 && probes==3,"cloud image requested once then checked until ready");
    req.cancelled=YES;
    CHECK(!wbIconCloudReady(png,req,mock,materialize,.4,.01) && downloads==1,"obsolete request does not download");
    d.iconGrid.selectItem(2);
    CHECK(d.table.selectedRow==2 && [d.iconGrid.selectionIndexPaths containsObject:folder],"right-click selects tile");
    NSMenu *itemMenu=d.iconGrid.menu;
    CHECK(itemMenu.numberOfItems==d.table.menu.numberOfItems && [itemMenu itemAtIndex:0].target==d,"same file commands");
    CHECK([d collectionView:d.iconGrid pasteboardWriterForItemAtIndexPath:img]==png,"same URL when dragging");
    d.iconGrid.selectionIndexPaths=[NSSet setWithObjects:img,folder,nil];[d takeIconSelection];
    CHECK(d.selectedFileURLs.count==2,"multi-selection feeds existing commands");
    [win makeFirstResponder:d.table]; CHECK(win.firstResponder==d.iconGrid,"focus redirects to visible lister");
    [d viewModeButton].enabled=YES; [d.viewModeButton performClick:nil];
    CHECK(d.listingMode==WBListingDetails && !date.hidden && !size.hidden && d.iconScroll.hidden &&
          d.table.selectedRowIndexes.count==2,"round trip to Details, selection intact");
    [d.viewModeButton performClick:nil]; [d.viewModeButton performClick:nil];
    [win.contentView layoutSubtreeIfNeeded]; spin();
    NSCollectionViewLayoutAttributes *layout=[d.iconGrid.collectionViewLayout layoutAttributesForItemAtIndexPath:folder];
    CHECK(layout!=nil,"folder tile laid out");
    WBIconSmokeDrag *fake=[WBIconSmokeDrag new]; fake.draggingSequenceNumber=1;
    fake.draggingSourceOperationMask=NSDragOperationCopy;
    fake.draggingPasteboard=[NSPasteboard pasteboardWithUniqueName];
    CHECK([fake.draggingPasteboard writeObjects:@[png]],"put test file on unique pasteboard");
    fake.draggingLocation=[d.iconGrid convertPoint:NSMakePoint(NSMidX(layout.frame),NSMidY(layout.frame)) toView:nil];
    NSIndexPath *proposed=folder;
    NSCollectionViewDropOperation op=NSCollectionViewDropBefore;
    NSURL *folderURL=d.items[2][@"url"];
    CHECK([d collectionView:d.iconGrid validateDrop:(id)fake proposedIndexPath:&proposed dropOperation:&op]==NSDragOperationCopy &&
          op==NSCollectionViewDropOn && d.iconGrid.spring.timer!=nil,"native drop validation arms folder dwell");
    for(NSUInteger i=0;i<90 && !d.revealed;i++)spin();
    CHECK([d.revealed isEqual:folderURL] && !d.droppedInto,"hover opens folder without copying");
    spin();
    CHECK([d.iconGrid.spring holdsOpenAt:(id)fake],"keep opened folder for stationary drop");
    CHECK([d collectionView:d.iconGrid acceptDrop:(id)fake indexPath:img dropOperation:NSCollectionViewDropOn] &&
          [d.droppedInto isEqual:folderURL],"drop goes to the opened folder, not incidental child");
    [fm removeItemAtURL:tmp error:NULL];
    printf("IconListerSmoke OK\n");
    return 0;
 }
}
