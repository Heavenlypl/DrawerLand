
#define main wbInlineEditorAppMain
#import "Workbench.m"
#undef main

@interface WB104FieldEditor : NSTextView
@property NSPasteboard *isolatedClipboard;
@end
@implementation WB104FieldEditor
-(void)copy:(id)sender {
    [self.isolatedClipboard declareTypes:@[NSPasteboardTypeString] owner:nil];
    [self writeSelectionToPasteboard:self.isolatedClipboard types:@[NSPasteboardTypeString]];
}
@end

@interface WB104Window : WBWindow
@property WB104FieldEditor *testFieldEditor;
@end
@implementation WB104Window
-(NSPasteboard *)pathTextClipboard { return self.testFieldEditor.isolatedClipboard; }
-(NSText *)fieldEditor:(BOOL)create forObject:(id)object {
    if(!self.testFieldEditor && create){
        self.testFieldEditor=[[WB104FieldEditor alloc] initWithFrame:NSZeroRect];
        self.testFieldEditor.fieldEditor=YES; self.testFieldEditor.richText=NO;
        self.testFieldEditor.isolatedClipboard=[NSPasteboard pasteboardWithUniqueName];
    }
    return self.testFieldEditor;
}
@end

static BOOL wb104Wait(BOOL (^condition)(void)) {
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:5];
    while(!condition() && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    return condition();
}
static NSEvent *wb104Mouse(WBWindow *w,NSEventType type,NSPoint where,NSInteger count) {
    return [NSEvent mouseEventWithType:type location:where modifierFlags:0 timestamp:0
                       windowNumber:w.windowNumber context:nil eventNumber:11 clickCount:count pressure:1];
}
static NSEvent *wb104Key(WBWindow *w,NSString *c,unsigned short code,NSEventModifierFlags mods) {
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:mods timestamp:0
                       windowNumber:w.windowNumber context:nil characters:c charactersIgnoringModifiers:c isARepeat:NO keyCode:code];
}
static BOOL wb104RunTextCommand(WB104Window *w,NSString *c,unsigned short code) {
    NSResponder *before=w.firstResponder;
    if(![before isKindOfClass:NSTextView.class])return NO;
    [(NSTextView *)before keyDown:wb104Key(w,c,code,0)];
    return YES;
}
static void wb104Type(WBInlineFolderEditor *folder,NSString *text) {
    NSTextView *editor=(NSTextView *)folder.name.currentEditor;
    [editor setSelectedRange:NSMakeRange(0,editor.string.length)];
    [editor insertText:text replacementRange:NSMakeRange(NSNotFound,0)];
}

static int wb104Run(NSString *fixture,NSString *locale) {
    DLStart(locale);
    (void)[NSApplication sharedApplication];
    folderCache=[NSCache new]; sizeCache=[NSCache new]; sizeQueue=[NSOperationQueue new];
    wbListQueue=[NSOperationQueue new]; wbRecentPaths=[NSMutableOrderedSet orderedSet];
    NSURL *base=[NSURL fileURLWithPath:fixture isDirectory:YES].URLByStandardizingPath;
    NSURL *root=[base URLByAppendingPathComponent:@"Folder źródłowy" isDirectory:YES];
    NSURL *elsewhere=[base URLByAppendingPathComponent:@"Inny lister" isDirectory:YES];
    WorkbenchApp *app=[WorkbenchApp new];
    WB104Window *window=[[WB104Window alloc] initWithContentRect:NSMakeRect(0,0,1200,680)
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    app.window=window; app.desktop=[[DesktopSurface alloc] initWithFrame:window.contentView.bounds];
    window.contentView=app.desktop; app.drawers=[NSMutableArray array];
    Desk *a=[Desk new],*b=[Desk new];
    for(Desk *d in @[a,b]){
        d.window=window; d.smoke=YES;
        [d buildIn:app.desktop frame:NSMakeRect(d==a?0:600,0,560,380)]; [app.drawers addObject:d];
    }
    __weak WorkbenchApp *weakApp=app;
    window.clickedPane=^(DrawerPane *pane){
        for(Desk *d in weakApp.drawers)if(d.pane==pane){[weakApp promote:d];break;}
    };
    [a navigate:root remember:NO completion:nil]; [b navigate:elsewhere remember:NO completion:nil];
    if(!wb104Wait(^BOOL{return !a.listingBusy&&!b.listingBusy;}))return 151;
    [app promote:b]; [window makeFirstResponder:b.table];
    WBPathField *field=(WBPathField *)a.pathView;
    NSPoint pos=[field convertPoint:NSMakePoint(20,10) toView:nil];
    if(![field acceptsFirstMouse:nil])return 152;
    // Drive the real WBWindow hit-test, pane promotion and field editor, not just field.mouseDown.
    [window sendEvent:wb104Mouse(window,NSEventTypeLeftMouseDown,pos,1)];
    WB104FieldEditor *editor=(WB104FieldEditor *)field.currentEditor;
    if(app.active!=a || !editor || window.firstResponder!=editor ||
       !NSEqualRanges(editor.selectedRange,NSMakeRange(0,editor.string.length)))return 153;
    NSString *expected=[editor.string copy];
    // Keep the user's general pasteboard untouched. This uses the real editor selection writer.
    BOOL keyboard=[window performKeyEquivalent:wb104Key(window,@"c",8,NSEventModifierFlagCommand)];
    NSString *copied=[editor.isolatedClipboard stringForType:NSPasteboardTypeString];
    if(!keyboard || ![copied isEqualToString:expected] || [[editor.isolatedClipboard types] containsObject:NSPasteboardTypeFileURL]){
        fprintf(stderr,"copy: key=%d tracked=%d selected=%lu text=%lu copied=%lu\n",
            keyboard,window.pathFieldForCopy==field,(unsigned long)editor.selectedRange.length,
            (unsigned long)expected.length,(unsigned long)copied.length);
        return 154;
    }
    // A real field editor is retained and the first-click takeover refuses to run again.
    // The hidden run loop cannot model AppKit's physical mouse tracking for placing a caret.
    [editor setSelectedRange:NSMakeRange(MIN(2,editor.string.length),0)];
    [window sendEvent:wb104Mouse(window,NSEventTypeLeftMouseDown,pos,1)];
    if(window.firstResponder!=editor || editor.selectedRange.length==editor.string.length)return 155;
    [window makeFirstResponder:a.table];

    [a.folderCreateButton performClick:nil];
    WBInlineFolderEditor *folder=a.inlineNewFolderEditor;
    if(!folder || window.attachedSheet || folder.superview!=a.pane ||
       window.firstResponder!=folder.name.currentEditor ||
       !wb104Wait(^BOOL{return folder.finishedOpening;}) || folder.directoryFD<0)return 156;
    wb104Type(folder,@"niedozwolony/ukośnik");
    if(!wb104RunTextCommand(window,@"\r",36) ||
       ![folder.status.stringValue isEqualToString:DL(@"ui.new_folder_invalid_name")] ||
       a.inlineNewFolderEditor!=folder || window.attachedSheet)return 157;
    wb104Type(folder,@"Istniejący");
    if(!wb104RunTextCommand(window,@"\r",36) ||
       !wb104Wait(^BOOL{return !a.newFolderBusy;}) ||
       ![folder.status.stringValue isEqualToString:DL(@"ui.new_folder_exists")] ||
       a.inlineNewFolderEditor!=folder || window.attachedSheet)return 158;
    if(!wb104RunTextCommand(window,@"\e",53) || a.inlineNewFolderEditor || folder.superview ||
       window.firstResponder!=a.table)return 159;

    [a.folderCreateButton performClick:nil]; folder=a.inlineNewFolderEditor;
    if(!folder)return 160;
    wb104Type(folder,@"Anulowany przyciskiem");
    if(![folder.cancelButton.title isEqual:DL(@"ui.cancel")] || !folder.cancelButton.enabled ||
       NSMinX(folder.cancelButton.frame)<NSMaxX(folder.name.frame) ||
       NSMaxX(folder.cancelButton.frame)>NSWidth(folder.bounds))return 165;
    [folder.cancelButton performClick:nil];
    if(a.inlineNewFolderEditor || folder.superview || window.firstResponder!=a.table ||
       [NSFileManager.defaultManager fileExistsAtPath:[[root URLByAppendingPathComponent:@"Anulowany przyciskiem"] path]])return 166;
    [a.folderCreateButton performClick:nil]; folder=a.inlineNewFolderEditor;
    if(!folder)return 167;
    wb104Type(folder,@"Nowy katalog łąka");
    if(!wb104RunTextCommand(window,@"\r",36) ||
       !wb104Wait(^BOOL{return !a.inlineNewFolderEditor&&!a.listingBusy;}) || window.attachedSheet)return 161;
    BOOL isFolder=NO;
    NSString *created=[[root URLByAppendingPathComponent:@"Nowy katalog łąka" isDirectory:YES] path];
    if(![NSFileManager.defaultManager fileExistsAtPath:created isDirectory:&isFolder] || !isFolder ||
       ![[[a.items valueForKey:@"name"] valueForKey:@"precomposedStringWithCanonicalMapping"] containsObject:@"Nowy katalog łąka"])return 162;

    [a.folderCreateButton performClick:nil]; folder=a.inlineNewFolderEditor;
    if(!folder || ![folder.confirmButton.title isEqualToString:@"OK"] ||
       NSMinX(folder.confirmButton.frame)<NSMaxX(folder.name.frame) ||
       NSMaxX(folder.confirmButton.frame)>NSMinX(folder.cancelButton.frame))return 168;
    wb104Type(folder,@"Folder przyciskiem OK");
    [folder.confirmButton performClick:nil];
    if(!wb104Wait(^BOOL{return !a.inlineNewFolderEditor && !a.listingBusy;}) ||
       ![NSFileManager.defaultManager fileExistsAtPath:[[root URLByAppendingPathComponent:@"Folder przyciskiem OK"] path]])return 169;
    [a.folderCreateButton performClick:nil]; folder=a.inlineNewFolderEditor;
    if(!folder)return 163;
    wb104Type(folder,@"Nie twórz");
    [a navigate:elsewhere remember:YES completion:nil];
    if(a.inlineNewFolderEditor || !wb104Wait(^BOOL{return !a.listingBusy;}) ||
       [NSFileManager.defaultManager fileExistsAtPath:[[root URLByAppendingPathComponent:@"Nie twórz"] path]])return 164;
    puts("PASS: WBWindow first mouse on inactive lister, text copying to isolated pasteboard, second click caret, inline folder errors/Enter/Escape/nonmodal refresh/context");
    return 0;
}
int main(int argc,char **argv) {
    @autoreleasepool { return argc==3?wb104Run(@(argv[1]),@(argv[2])):2; }
}

