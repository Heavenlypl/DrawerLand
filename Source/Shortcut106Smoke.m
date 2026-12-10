#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define REQUIRE(x) do { if(!(x)){fprintf(stderr,"Shortcut106Smoke line %d: %s\n",__LINE__,#x);return __LINE__%250+1;} } while(0)
static NSEvent *event(unichar key,unsigned short code,NSEventModifierFlags mods){
    NSString *text=wbKeyToken(key);
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:mods timestamp:0 windowNumber:0 context:nil characters:text charactersIgnoringModifiers:text isARepeat:NO keyCode:code];
}
static BOOL spin(BOOL (^ready)(void)){
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:8];
    while(!ready() && deadline.timeIntervalSinceNow>0)[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.015]];
    return ready();
}
static NSButton *button(NSView *view,NSString *title){
    if([view isKindOfClass:NSButton.class] && [((NSButton *)view).title isEqual:title])return (NSButton *)view;
    for(NSView *child in view.subviews){NSButton *found=button(child,title);if(found)return found;}
    return nil;
}
@interface ShortcutSmokeDesk:Desk
@property NSUInteger refreshCount;
@end
@implementation ShortcutSmokeDesk
-(void)reload:(id)sender {self.refreshCount++;}
@end
int main(int argc,char **argv){@autoreleasepool {
    REQUIRE(argc==2);
    [NSApplication sharedApplication];[NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];DLStart(@"pl");
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    [ud setVolatileDomain:@{wbShortcutDefaultsKey:@{}} forName:NSArgumentDomain];
    REQUIRE([wbShortcutChoice(event(NSF2FunctionKey,120,NSEventModifierFlagFunction),@{}) isEqual:@"rename"]);
    REQUIRE([wbShortcutChoice(event(NSF5FunctionKey,96,NSEventModifierFlagFunction),@{}) isEqual:@"refresh"]);
    NSEventModifierFlags cmd=NSEventModifierFlagCommand, shift=NSEventModifierFlagShift, alt=NSEventModifierFlagOption;
    REQUIRE([wbShortcutChoice(event('G',5,cmd|shift),@{}) isEqual:@"folder"]);
    REQUIRE([wbShortcutChoice(event('>',47,cmd|shift),@{}) isEqual:@"hidden"]);
    REQUIRE([wbShortcutChoice(event('v',9,cmd|alt),@{}) isEqual:@"moveHere"]);
    REQUIRE([wbShortcutChoice(event('l',37,cmd|alt),@{}) isEqual:@"downloads"]);
    REQUIRE([wbShortcutChoice(event('d',2,cmd),@{}) isEqual:@"duplicate"]);
    REQUIRE([wbShortcutChoice(event(NSDeleteCharacter,51,0),@{}) isEqual:@"parent"]);
    REQUIRE(wbShortcutChoice(event(NSDeleteCharacter,51,cmd),@{})==nil);
    REQUIRE([wbShortcutChoice(event(NSF6FunctionKey,97,0),@{@"refresh":@[wbKeyToken(NSF6FunctionKey),@0]}) isEqual:@"refresh"]);
    REQUIRE(wbShortcutChoice(event(NSF5FunctionKey,96,0),@{@"refresh":@[@"",@0]})==nil);
    REQUIRE([wbShortcutCaption(@[wbKeyToken(NSF2FunctionKey),@0]) isEqual:@"F2"]);
    REQUIRE([DLEnglish()[@"keys.hidden"] isEqual:@"Show or Hide Hidden Files"]);
    REQUIRE([DLPolish()[@"keys.rename"] isEqual:@"Zmień nazwę"]);
    NSString *dir=[NSString stringWithUTF8String:argv[1]];
    NSFileManager *fm=NSFileManager.defaultManager;
    NSString *child=[dir stringByAppendingPathComponent:@"Środek"];
    REQUIRE([fm createDirectoryAtPath:child withIntermediateDirectories:YES attributes:nil error:nil]);
    copyQueue=dispatch_queue_create("shortcut-smoke.copy",DISPATCH_QUEUE_SERIAL);
    wbListQueue=[NSOperationQueue new]; wbListQueue.maxConcurrentOperationCount=2;
    folderCache=[NSCache new]; sizeCache=[NSCache new]; wbShareQueue=dispatch_queue_create("shortcut-smoke.share",DISPATCH_QUEUE_SERIAL);
    sizeQueue=[NSOperationQueue new]; shareSizeQueue=[NSOperationQueue new];
    WorkbenchApp *app=[WorkbenchApp new]; ShortcutSmokeDesk *desk=[ShortcutSmokeDesk new];
    WBWindow *window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,600,400) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    app.window=window;app.desktop=window.contentView;app.drawers=[NSMutableArray arrayWithObject:desk];app.active=desk;
    desk.window=window;desk.smoke=YES;
    [desk buildIn:app.desktop frame:NSMakeRect(0,0,600,390)];
    __weak WorkbenchApp *weakApp=app;
    window.configuredShortcut=^BOOL(NSEvent *e){return [weakApp dispatchShortcutEvent:e];};
    desk.table.configuredKey=window.configuredShortcut;
    NSURL *parent=[NSURL fileURLWithPath:dir isDirectory:YES],*folder=[NSURL fileURLWithPath:child isDirectory:YES];
    [desk navigate:parent remember:NO completion:nil];
    REQUIRE(spin(^BOOL{return desk.listLoaded && !desk.listingBusy;}));
    [window makeFirstResponder:desk.table];
    NSUInteger folderIndex=[desk.items indexOfObjectPassingTest:^BOOL(NSDictionary *entry,NSUInteger i,BOOL *stop){return wbSameListerURL(entry[@"url"],folder);}];
    REQUIRE(folderIndex!=NSNotFound);
    [desk.table selectRowIndexes:[NSIndexSet indexSetWithIndex:folderIndex] byExtendingSelection:NO];
    [window sendEvent:event('\r',36,0)];
    REQUIRE(wbSameListerURL(desk.directory,folder));
    REQUIRE(spin(^BOOL{return desk.listLoaded && !desk.listingBusy;}));
    [window makeFirstResponder:desk.table];
    [window sendEvent:event(NSDeleteCharacter,51,0)];
    REQUIRE(wbSameListerURL(desk.directory,parent));
    REQUIRE(spin(^BOOL{return desk.listLoaded && !desk.listingBusy;}));
    [window makeFirstResponder:desk.table];
    [window sendEvent:event(NSF5FunctionKey,96,NSEventModifierFlagFunction)];
    REQUIRE(desk.refreshCount==1);
    NSTextView *edit=[[NSTextView alloc] initWithFrame:NSMakeRect(20,40,120,31)];
    [app.desktop addSubview:edit]; [window makeFirstResponder:edit];
    REQUIRE(![app dispatchShortcutEvent:event(NSF5FunctionKey,96,NSEventModifierFlagFunction)]);
    REQUIRE(![app dispatchShortcutEvent:event('\r',36,0)]);
    [edit removeFromSuperview];
    NSString *original=[dir stringByAppendingPathComponent:@"Oryginalny.txt"];
    REQUIRE([@"sprawdzenie kopii" writeToFile:original atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    NSString *previous=[dir stringByAppendingPathComponent:@"Oryginalny kopia.txt"];
    REQUIRE([@"zachowaj" writeToFile:previous atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    [desk navigate:parent remember:NO completion:nil];
    REQUIRE(spin(^BOOL{return desk.listLoaded && !desk.listingBusy;}));
    NSUInteger fileIndex=[desk.items indexOfObjectPassingTest:^BOOL(NSDictionary *entry,NSUInteger i,BOOL *stop){return [entry[@"name"] isEqual:@"Oryginalny.txt"];}];
    REQUIRE(fileIndex!=NSNotFound);
    [desk.table selectRowIndexes:[NSIndexSet indexSetWithIndex:fileIndex] byExtendingSelection:NO];[window makeFirstResponder:desk.table];
    REQUIRE([window performKeyEquivalent:event('d',2,cmd)]);
    NSString *duplicate=[dir stringByAppendingPathComponent:@"Oryginalny kopia 2.txt"];
    REQUIRE(spin(^BOOL{return !desk.transferJob && [fm fileExistsAtPath:duplicate];}));
    REQUIRE([[NSString stringWithContentsOfFile:duplicate encoding:NSUTF8StringEncoding error:nil] isEqual:@"sprawdzenie kopii"]);
    REQUIRE([[NSString stringWithContentsOfFile:previous encoding:NSUTF8StringEncoding error:nil] isEqual:@"zachowaj"]);
    REQUIRE([[NSString stringWithContentsOfFile:original encoding:NSUTF8StringEncoding error:nil] isEqual:@"sprawdzenie kopii"]);
    BOOL renamed=NO;
    for(NSMenuItem *item in desk.table.menu.itemArray)if(item.action==@selector(renameSelected:))renamed=YES;
    REQUIRE(renamed);
    [desk cancelSizes];[desk stopFolderWatch];
    puts("PASS: default/rebound/cleared keys, PL/EN, native dispatch Enter/Backspace/F5, text isolation, rename menu and non-overwriting duplicate.");return 0;
}}

