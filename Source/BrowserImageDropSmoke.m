#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(C,N) do { if(!(C)) { fprintf(stderr,"BrowserImageDropSmoke: %s (%d)\n",N,__LINE__);return 1; } } while(0)
@interface WBImageTestDrag : NSObject
@property NSPasteboard *draggingPasteboard;
@property NSPoint draggingLocation;
@property NSInteger draggingSequenceNumber;
@property NSDragOperation draggingSourceOperationMask;
@end
@implementation WBImageTestDrag
@end
@interface WBImageTestDesk : Desk
@property NSString *issue;
@end
@implementation WBImageTestDesk
-(void)showFileIssue:(NSString *)title detail:(NSString *)detail{ self.issue=[NSString stringWithFormat:@"%@: %@",title,detail]; }
@end
@interface WBImageTestProvider : NSObject <NSFilePromiseProviderDelegate>
@property NSData *image;
@end
@implementation WBImageTestProvider
-(NSString *)filePromiseProvider:(NSFilePromiseProvider *)p fileNameForType:(NSString *)type{return @"promised.png";}
-(void)filePromiseProvider:(NSFilePromiseProvider *)p writePromiseToURL:(NSURL *)u completionHandler:(void (^)(NSError *))reply {
    NSError *err=nil;[self.image writeToURL:u options:0 error:&err];reply(err);
}
@end
@interface WBImageTestReceiver : NSFilePromiseReceiver
@property NSData *image;
@property BOOL failHandoff;
@end
@implementation WBImageTestReceiver
-(NSArray<NSString *> *)fileTypes{return @[@"public.png"];}
-(NSArray<NSString *> *)fileNames{return @[@"promised.png"];}
-(void)receivePromisedFilesAtDestination:(NSURL *)dir options:(NSDictionary *)options operationQueue:(NSOperationQueue *)q reader:(void (^)(NSURL *,NSError *))reader{
    [q addOperationWithBlock:^{
        NSURL *u=[dir URLByAppendingPathComponent:@"promised.png"];
        NSError *err=nil;
        if(self.failHandoff)err=[NSError errorWithDomain:@"test.handoff" code:1 userInfo:nil];
        else [self.image writeToURL:u options:0 error:&err];
        reader(u,err);
    }];
}
@end
@interface WBImageTestPasteboard : NSObject
@property WBImageTestReceiver *receiver;
@property NSArray<NSURL *> *localURLs;
@property NSData *bytes;
@end
@implementation WBImageTestPasteboard
-(NSPasteboardType)availableTypeFromArray:(NSArray<NSPasteboardType> *)types{
    if([types isEqualToArray:NSFilePromiseReceiver.readableDraggedTypes])return types.firstObject;
    if(self.bytes && [types containsObject:@"public.png"])return @"public.png";
    return nil;
}
-(NSArray *)readObjectsForClasses:(NSArray *)classes options:(NSDictionary *)options{
    if([classes containsObject:NSFilePromiseReceiver.class] && self.receiver)return @[self.receiver];
    return self.localURLs?:@[];
}
-(NSData *)dataForType:(NSPasteboardType)type{return self.bytes;}
-(NSString *)stringForType:(NSPasteboardType)type{return nil;}
-(id)propertyListForType:(NSPasteboardType)type{return nil;}
@end
static BOOL spin(BOOL (^finished)(void)) {
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:8];
    while(!finished() && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.025]];
    return finished();
}
static BOOL drop(WBImageTestDesk *desk,WBImageTestDrag *fake) {
    id<NSDraggingInfo> drag=(id)fake;
    if(desk.listingMode==WBListingIcons){
        NSIndexPath *index=[NSIndexPath indexPathForItem:0 inSection:0];
        NSCollectionViewDropOperation op=NSCollectionViewDropBefore;
        return [desk collectionView:desk.iconGrid validateDrop:drag proposedIndexPath:&index dropOperation:&op]==NSDragOperationCopy &&
            [desk collectionView:desk.iconGrid acceptDrop:drag indexPath:index dropOperation:op];
    }
    return [desk tableView:desk.table validateDrop:drag proposedRow:-1 proposedDropOperation:NSTableViewDropOn]==NSDragOperationCopy &&
        [desk tableView:desk.table acceptDrop:drag row:-1 dropOperation:NSTableViewDropOn];
}
int main(void) {
 @autoreleasepool {
    DLStart(@"en");
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    NSData *sample=[[NSData alloc] initWithBase64EncodedString:@"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a0uUAAAAASUVORK5CYII=" options:0];
    CHECK(sample.length>0,"PNG fixture");
    CHECK([wbListerDropTypes() containsObject:@"public.png"] && [wbListerDropTypes() containsObject:NSPasteboardTypeFileURL],
          "register image and local file");
    for(NSString *type in NSFilePromiseReceiver.readableDraggedTypes)
        CHECK([wbListerDropTypes() containsObject:type],"register all File Promise types");
    WBExternalDropStage *sandbox=[WBExternalDropStage create:NULL];
    CHECK(sandbox.directory!=nil,"private test folder");
    NSURL *target=[sandbox.directory URLByAppendingPathComponent:@"target" isDirectory:YES];
    NSURL *sub=[target URLByAppendingPathComponent:@"sub" isDirectory:YES];
    CHECK([NSFileManager.defaultManager createDirectoryAtURL:sub withIntermediateDirectories:YES attributes:nil error:nil],"create test target/sub");
    copyQueue=dispatch_queue_create("szuf107.test.copy",DISPATCH_QUEUE_SERIAL);
    NSWindow *window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,850,590) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    WBImageTestDesk *desk=[WBImageTestDesk new];desk.window=window; desk.smoke=YES;
    [desk buildIn:window.contentView frame:NSMakeRect(0,0,850,590)];
    desk.directory=target;desk.items=@[];desk.listLoaded=YES; [desk.table reloadData];
    WBImageTestDrag *fake=[WBImageTestDrag new];
    fake.draggingSourceOperationMask=NSDragOperationCopy;
    for(NSUInteger mode=0;mode<3;mode++){
        if(mode)[desk cycleListingMode:nil];
        CHECK(desk.listingMode==(WBListingMode)mode,"try details, simple and icons");
        NSString *name=[NSString stringWithFormat:@"photo-%lu.png",(unsigned long)mode];
        NSURL *source=[NSURL URLWithString:[@"https://example.test/" stringByAppendingString:name]];
        fake.draggingPasteboard=[NSPasteboard pasteboardWithUniqueName];
        NSURL *local=[target URLByAppendingPathComponent:name];
        NSPasteboardItem *item=[NSPasteboardItem new];
        [item setData:sample forType:@"public.png"];
        [item setString:source.absoluteString forType:NSPasteboardTypeURL];
        CHECK([fake.draggingPasteboard writeObjects:@[item]],"write image to drag pasteboard");
        fake.draggingLocation=NSMakePoint(650,270);
        fake.draggingSequenceNumber=100+(NSInteger)mode;
        CHECK(drop(desk,fake),"synthetic AppKit image drop accepted through the view's delegate");
        CHECK(spin(^BOOL{return !desk.externalDropPending && !desk.transferJob;}),"async staging and normal transfer completed");
        CHECK([[NSData dataWithContentsOfURL:local] isEqualToData:sample],"image bytes and extension preserved");
    }
    [desk cycleListingMode:nil];CHECK(desk.listingMode==WBListingDetails,"return to details");
    fake.draggingPasteboard=[NSPasteboard pasteboardWithUniqueName];
    NSPasteboardItem *bad=[NSPasteboardItem new];
    [bad setData:[@"<html>not an image</html>" dataUsingEncoding:NSUTF8StringEncoding] forType:@"public.png"];
    [bad setString:@"https://example.test/failure.png" forType:NSPasteboardTypeURL];
    [fake.draggingPasteboard writeObjects:@[bad]];
    CHECK(drop(desk,fake) && spin(^BOOL{return desk.issue.length>0;}),"invalid image reports a useful error");
    CHECK(![NSFileManager.defaultManager fileExistsAtPath:[target URLByAppendingPathComponent:@"failure.png"].path],
          "an HTML payload is never saved as an image");
    fake.draggingPasteboard=[NSPasteboard pasteboardWithUniqueName];
    [fake.draggingPasteboard setString:@"https://example.test/post" forType:NSPasteboardTypeString];
    CHECK([desk listerDropOperation:(id)fake into:target]==NSDragOperationNone,"plain text is never treated as a browser page drop");
    if(getenv("SZUF107_PUBLIC_SMOKE")){
        fake.draggingPasteboard=[NSPasteboard pasteboardWithUniqueName];
        [fake.draggingPasteboard setString:@"https://example.org/" forType:NSPasteboardTypeURL];
        desk.issue=nil;
        CHECK(drop(desk,fake) && desk.externalDropPending,"address drag starts archive without a saved link");
        CHECK(spin(^BOOL{return !desk.externalDropPending && !desk.transferJob;}),"archive copy completes");
        NSURL *arch=[target URLByAppendingPathComponent:@"Example Domain.webarchive"];
        NSData *bytes=[NSData dataWithContentsOfURL:arch];
        if(!bytes.length)NSLog(@"Archive import reported %@",desk.issue);
        CHECK(bytes.length>0,"page drop writes archive into the lister's destination");
        NSDictionary *pl=[NSPropertyListSerialization propertyListWithData:bytes options:0 format:NULL error:NULL];
        CHECK([pl[@"WebMainResource"][@"WebResourceData"] length]>0,"saved file contains actual HTML");
        CHECK(desk.issue.length==0 && activeFileJobs==0,"archive clears busy state");
    }
    fake.draggingPasteboard=[NSPasteboard pasteboardWithUniqueName];
    NSPasteboardItem *collision=[NSPasteboardItem new];
    [collision setData:sample forType:@"public.png"];
    [collision setString:@"https://example.test/photo-0.png" forType:NSPasteboardTypeURL];
    [fake.draggingPasteboard writeObjects:@[collision]];
    CHECK(drop(desk,fake) && spin(^BOOL{return desk.fileDecisionIsConfirmation;}),"existing image triggers normal confirmation");
    [desk.fileDecision.actions.firstObject performClick:nil];
    CHECK(spin(^BOOL{return !desk.transferJob;}),"cancel completes");
    CHECK([[NSData dataWithContentsOfURL:[target URLByAppendingPathComponent:@"photo-0.png"]] isEqualToData:sample],
          "cancel retains original");
    fake.draggingPasteboard=[NSPasteboard pasteboardWithUniqueName];
    WBImageTestProvider *delegate=[WBImageTestProvider new];delegate.image=sample;
    NSFilePromiseProvider *promiser=[[NSFilePromiseProvider alloc] initWithFileType:@"public.png" delegate:delegate];
    if([fake.draggingPasteboard writeObjects:@[promiser]])
        CHECK(wbPromisedImageReceivers(fake.draggingPasteboard).count>0,"recognize real AppKit file-promise pasteboard representation");
    WBImageTestPasteboard *mock=[WBImageTestPasteboard new];mock.receiver=[WBImageTestReceiver new];
    mock.receiver.image=sample;
    mock.localURLs=@[[sandbox.directory URLByAppendingPathComponent:@"phantom.png"]];
    fake.draggingPasteboard=(id)mock;
    CHECK(wbListerFileURLs((id)mock).count==0,"a nonexistent placeholder cannot shadow the image promise");
    CHECK(drop(desk,fake) && spin(^BOOL{return !desk.externalDropPending && !desk.transferJob;}),"asynchronous promise fixture through lister drop");
    CHECK([[NSData dataWithContentsOfURL:[target URLByAppendingPathComponent:@"promised.png"]] isEqualToData:sample],
          "fixture receiving a promise works");
    mock.localURLs=nil;mock.bytes=sample;mock.receiver.failHandoff=YES;
    CHECK(drop(desk,fake) && spin(^BOOL{return !desk.externalDropPending && !desk.transferJob;}),"failed promise falls back to actual image bytes");
    CHECK([[NSData dataWithContentsOfURL:[target URLByAppendingPathComponent:@"Image.png"]] isEqualToData:sample],
          "fallback image materialized");
    NSURL *outside=[target URLByAppendingPathComponent:@"photo-0.png"];
    CHECK(!wbValidatedPromisedImage(outside,sandbox,NULL),"promise cannot return a path outside staging");
    puts("BrowserImageDropSmoke: native lister drop delegates, all three views, photo bytes, conflicts, invalid/HTML, promise storage");
    return 0;
 }
}
