static const NSUInteger wbExternalImageMaxBytes=128*1024*1024;
static NSArray<NSPasteboardType> *wbRawImageDropTypes(void) {
    return @[@"public.png",@"public.jpeg",@"org.webmproject.webp",@"com.compuserve.gif",
             @"public.heic",@"public.heif",@"public.tiff",@"com.microsoft.bmp",@"public.avif"];
}
static NSArray<NSPasteboardType> *wbListerDropTypes(void) {
    NSMutableOrderedSet *types=[NSMutableOrderedSet orderedSetWithObject:NSPasteboardTypeFileURL];
    [types addObjectsFromArray:NSFilePromiseReceiver.readableDraggedTypes];
    [types addObjectsFromArray:wbRawImageDropTypes()];
    [types addObject:NSPasteboardTypeURL];
    return types.array;
}
static NSArray<NSFilePromiseReceiver *> *wbPromisedImageReceivers(NSPasteboard *pb) {
    if(![pb availableTypeFromArray:NSFilePromiseReceiver.readableDraggedTypes])return @[];
    NSArray<NSFilePromiseReceiver *> *all=[pb readObjectsForClasses:@[NSFilePromiseReceiver.class] options:@{}];
    NSMutableArray *images=[NSMutableArray array];
    for(NSFilePromiseReceiver *receiver in all){
        if(!receiver.fileTypes.count)continue;
        BOOL image=YES;
        for(NSString *type in receiver.fileTypes){
            UTType *kind=[UTType typeWithIdentifier:type];
            if(!kind || ![kind conformsToType:UTTypeImage]){image=NO;break;}
        }
        if(image)[images addObject:receiver];
    }
    return images;
}
static BOOL wbHasImageDrag(NSPasteboard *pb) {
    return [pb availableTypeFromArray:wbRawImageDropTypes()]!=nil || wbPromisedImageReceivers(pb).count!=0;
}
static NSArray<NSURL *> *wbListerFileURLs(NSPasteboard *pb) {
    NSArray<NSURL *> *urls=fileURLs(pb);
    if(!urls.count || !wbHasImageDrag(pb))return urls;
    NSMutableArray *actual=[NSMutableArray array];
    // Browsers can advertise a placeholder file URL next to a usable image
    // promise. Only a real file takes precedence in this mixed case.
    for(NSURL *u in urls){
        struct stat st;
        if(lstat(u.fileSystemRepresentation,&st)==0 || errno!=ENOENT)[actual addObject:u];
    }
    return actual;
}
static NSError *wbImageDropError(NSString *key) {
    return [NSError errorWithDomain:@"DrawerLand.ImageDrop" code:1 userInfo:@{NSLocalizedDescriptionKey:DL(key)}];
}
@interface WBExternalDropStage : NSObject
@property(readonly) NSURL *directory;
+(instancetype)create:(NSError **)error;
@end
@implementation WBExternalDropStage
+(instancetype)create:(NSError **)error {
    NSString *base=[NSTemporaryDirectory() stringByAppendingPathComponent:@"drawerland-import.XXXXXX"];
    char *path=strdup(base.fileSystemRepresentation);
    if(!path || !mkdtemp(path)){
        if(error)*error=[NSError errorWithDomain:NSPOSIXErrorDomain code:(path?errno:ENOMEM) userInfo:nil];
        free(path);return nil;
    }
    WBExternalDropStage *stage=[self new];
    stage->_directory=[NSURL fileURLWithFileSystemRepresentation:path isDirectory:YES relativeToURL:nil];
    free(path);
    if(!stage.directory){
        if(error)*error=wbImageDropError(@"browser.image_temp_failure");
        return nil;
    }
    return stage;
}
-(void)dealloc {
    if(_directory)[NSFileManager.defaultManager removeItemAtURL:_directory error:nil];
}
@end
static NSString *wbDraggedImageExtension(CGImageSourceRef src) {
    if(!src || !CGImageSourceGetCount(src) || CGImageSourceGetStatus(src)!=kCGImageStatusComplete ||
       CGImageSourceGetStatusAtIndex(src,0)!=kCGImageStatusComplete)return nil;
    NSString *identifier=(__bridge NSString *)CGImageSourceGetType(src);
    UTType *kind=identifier?[UTType typeWithIdentifier:identifier]:nil;
    if(!kind || ![kind conformsToType:UTTypeImage])return nil;
    return kind.preferredFilenameExtension ?: @"";
}
static NSURL *wbValidatedPromisedImage(NSURL *u,WBExternalDropStage *stage,NSError **error) {
    NSString *parent=u.URLByDeletingLastPathComponent.URLByResolvingSymlinksInPath.path;
    NSString *root=stage.directory.URLByResolvingSymlinksInPath.path;
    struct stat st;
    if(!u.isFileURL || ![parent isEqualToString:root] || lstat(u.fileSystemRepresentation,&st)!=0 ||
       !S_ISREG(st.st_mode) || st.st_size<=0){
        if(error)*error=wbImageDropError(@"browser.image_not_received");
        return nil;
    }
    if((unsigned long long)st.st_size>wbExternalImageMaxBytes){
        if(error)*error=wbImageDropError(@"browser.image_too_large");
        return nil;
    }
    CGImageSourceRef src=CGImageSourceCreateWithURL((__bridge CFURLRef)u,NULL);
    NSString *ext=wbDraggedImageExtension(src);if(src)CFRelease(src);
    if(!ext){
        if(error)*error=wbImageDropError(@"browser.image_invalid");
        return nil;
    }
    // Preserve Safari's filename and original file bytes.
    return u;
}
static NSString *wbBrowserImageStem(NSURL *sourceURL) {
    NSString *name=sourceURL.lastPathComponent.stringByDeletingPathExtension;
    NSArray *safeParts=[name componentsSeparatedByCharactersInSet:
                       [NSCharacterSet characterSetWithCharactersInString:@"/\\:"]];
    name=[safeParts componentsJoinedByString:@"-"];
    name=[[name componentsSeparatedByCharactersInSet:NSCharacterSet.controlCharacterSet] componentsJoinedByString:@""];
    name=[name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    while([name hasPrefix:@"."])name=[name substringFromIndex:1];
    if(name.length>60)name=[name substringWithRange:[name rangeOfComposedCharacterSequencesForRange:NSMakeRange(0,60)]];
    return name.length?name:DL(@"browser.image_default_name");
}
static NSURL *wbStageRawBrowserImage(NSData *data, NSURL *sourceURL,WBExternalDropStage *stage,NSError **error) {
    if(!data.length){if(error)*error=wbImageDropError(@"browser.image_not_received");return nil;}
    if(data.length>wbExternalImageMaxBytes){if(error)*error=wbImageDropError(@"browser.image_too_large");return nil;}
    CGImageSourceRef src=CGImageSourceCreateWithData((__bridge CFDataRef)data,NULL);
    NSString *ext=wbDraggedImageExtension(src);if(src)CFRelease(src);
    if(!ext.length){if(error)*error=wbImageDropError(@"browser.image_invalid");return nil;}
    NSString *name=[wbBrowserImageStem(sourceURL) stringByAppendingPathExtension:ext];
    NSURL *file=[stage.directory URLByAppendingPathComponent:name];
    return [data writeToURL:file options:NSDataWritingWithoutOverwriting error:error]?file:nil;
}
