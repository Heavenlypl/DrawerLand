// Lister-only hover hints and POSIX create-folder primitives.
static NSString *const wbListerActionHintsKey=@"ShowListerActionTooltips";
static NSString *const wbListerDriveHintsKey=@"ShowListerDriveTooltips";

static BOOL wbListerHintsEnabled(NSUserDefaults *defaults,NSString *key) {
    id value=key.length?[defaults objectForKey:key]:nil;
    return !value || [defaults boolForKey:key];
}

@interface WBToolbarHintLabel : NSTextField
@end
@implementation WBToolbarHintLabel
-(NSView *)hitTest:(NSPoint)point {return nil;}
-(BOOL)acceptsFirstResponder {return NO;}
@end

@interface WBToolbarHoverButton : NSButton
@property(copy) NSString *hoverTitle,*hoverPreferenceKey;
@property(weak) NSView *hoverHost;
@property NSTrackingArea *hoverArea;
@property NSTextField *hoverLabel;
-(void)clearHover;
@end
@implementation WBToolbarHoverButton
-(void)updateTrackingAreas {
    [super updateTrackingAreas];
    if(self.hoverArea){[self removeTrackingArea:self.hoverArea]; self.hoverArea=nil;}
    if(self.hoverTitle.length){
        self.hoverArea=[[NSTrackingArea alloc] initWithRect:NSZeroRect
            options:NSTrackingMouseEnteredAndExited|NSTrackingActiveInKeyWindow|NSTrackingInVisibleRect
            owner:self userInfo:nil];
        [self addTrackingArea:self.hoverArea];
    }
}
-(void)mouseEntered:(NSEvent *)event {
    [self clearHover];
    if(!self.hoverTitle.length || !self.superview ||
       !wbListerHintsEnabled(NSUserDefaults.standardUserDefaults,self.hoverPreferenceKey))return;
    NSView *host=self.hoverHost ?: self.enclosingScrollView.superview ?: self.superview.superview ?: self.superview;
    if(NSWidth(host.bounds)<32 || NSHeight(host.bounds)<27)return;
    NSPoint pos=[host convertPoint:event.locationInWindow fromView:nil];
    NSFont *font=[NSFont systemFontOfSize:11 weight:NSFontWeightSemibold];
    CGFloat width=MIN(NSWidth(host.bounds)-12,ceil([self.hoverTitle sizeWithAttributes:@{NSFontAttributeName:font}].width)+18);
    CGFloat y=host.isFlipped?pos.y+15:pos.y-36;
    y=MAX(4,MIN(y,NSHeight(host.bounds)-25));
    WBToolbarHintLabel *hint=[[WBToolbarHintLabel alloc] initWithFrame:
        NSMakeRect(MAX(6,MIN(pos.x-7,NSWidth(host.bounds)-width-6)),y,width,21)];
    hint.stringValue=self.hoverTitle; hint.font=font; hint.textColor=NSColor.whiteColor;
    hint.bordered=NO; hint.editable=NO; hint.selectable=NO; hint.drawsBackground=NO;
    hint.alignment=NSTextAlignmentCenter; hint.lineBreakMode=NSLineBreakByTruncatingTail;
    [hint setAccessibilityElement:NO];
    self.hoverLabel=hint;
    wbThemePaint(hint,wbThemeColor(WBThemeToolbarHint),NO);
    [host addSubview:hint positioned:NSWindowAbove relativeTo:nil];
}
-(void)clearHover {
    [self.hoverLabel removeFromSuperview]; self.hoverLabel=nil;
}
-(void)mouseExited:(NSEvent *)event {[self clearHover];}
-(void)viewWillMoveToSuperview:(NSView *)view {
    if(!view)[self clearHover];
    [super viewWillMoveToSuperview:view];
}
-(void)viewWillMoveToWindow:(NSWindow *)window {
    if(!window)[self clearHover];
    [super viewWillMoveToWindow:window];
}
@end

static void wbSetListerHint(WBToolbarHoverButton *button,NSView *host,NSString *title,NSString *preference) {
    button.toolTip=nil; // Do not show a second delayed system tooltip.
    button.hoverHost=host; button.hoverTitle=title; button.hoverPreferenceKey=preference;
    [button setAccessibilityLabel:title]; [button updateTrackingAreas];
}

static void wbMakeListerIcon(NSButton *button,NSString *symbol,NSString *fallback) {
    NSImage *image=[[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil]
        imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:18 weight:NSFontWeightSemibold]];
    if(!image)image=[NSImage imageWithSize:NSMakeSize(20,20) flipped:NO drawingHandler:^BOOL(NSRect rect){
        [fallback drawInRect:rect withAttributes:@{NSFontAttributeName:[NSFont boldSystemFontOfSize:17],
                                                  NSForegroundColorAttributeName:NSColor.controlTextColor}];
        return YES;
    }];
    button.title=@""; button.image=image; button.imagePosition=NSImageOnly; button.imageScaling=NSImageScaleNone;
}

static BOOL wbValidNewFolderName(NSString *name) {
    if(!name.length || name.length>255 || [name isEqualToString:@"."] || [name isEqualToString:@".."])return NO;
    if(![name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length)return NO;
    if([name rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/:"]].location!=NSNotFound)return NO;
    if([name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)return NO;
    return name.fileSystemRepresentation!=NULL;
}

static NSError *wbNewFolderError(int code) {
    return [NSError errorWithDomain:NSPOSIXErrorDomain code:code userInfo:nil];
}

// Keep the original open directory through the prompt. mkdirat never
// replaces a file or directory; stat checks the original pathname still
// addresses that same directory instead of silently creating elsewhere.
static BOOL wbCreateFolderAt(int fd,NSURL *parent,NSString *name,NSError **error) {
    if(error)*error=nil;
    if(fd<0 || !parent.isFileURL || !wbValidNewFolderName(name)){
        if(error)*error=wbNewFolderError(EINVAL); return NO;
    }
    const char *entry=name.fileSystemRepresentation;
    long limit=fpathconf(fd,_PC_NAME_MAX);
    if(limit>0 && strlen(entry)>(size_t)limit){
        if(error)*error=wbNewFolderError(ENAMETOOLONG); return NO;
    }
    struct stat expected,actual;
    if(fstat(fd,&expected)<0){if(error)*error=wbNewFolderError(errno); return NO;}
    if(stat(parent.fileSystemRepresentation,&actual)<0){
        if(error)*error=wbNewFolderError(errno==ENOENT || errno==ENOTDIR?ESTALE:errno); return NO;
    }
    if(!S_ISDIR(actual.st_mode) || actual.st_dev!=expected.st_dev || actual.st_ino!=expected.st_ino){
        if(error)*error=wbNewFolderError(ESTALE); return NO;
    }
    if(mkdirat(fd,entry,0777)<0){
        if(error)*error=wbNewFolderError(errno); return NO;
    }
    return YES;
}

static NSString *wbNewFolderErrorDetail(NSError *error) {
    switch(error.code){
        case EEXIST:return DL(@"ui.new_folder_exists");
        case EINVAL:case ENAMETOOLONG:return DL(@"ui.new_folder_invalid_name");
        case EACCES:case EPERM:case EROFS:return DL(@"ui.new_folder_not_writable");
        case ESTALE:return DL(@"ui.new_folder_context_changed");
        default:return error.localizedDescription;
    }
}

static NSMenuItem *wbNewFolderMenuItem(id target) {
    NSMenuItem *item=[[NSMenuItem alloc] initWithTitle:DL(@"ui.new_folder")
        action:NSSelectorFromString(@"newFolderInActiveLister:") keyEquivalent:@"N"];
    item.target=target;
    item.keyEquivalentModifierMask=NSEventModifierFlagCommand|NSEventModifierFlagShift;
    return item;
}
