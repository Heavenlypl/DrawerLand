// Shortcut catalog and capture normalization, scoped to DrawerLand's own window.
static NSString *const wbShortcutDefaultsKey=@"WBKeyBindings106";
static NSEventModifierFlags wbShortcutModifiers(NSEventModifierFlags flags) {
    return flags&(NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption|NSEventModifierFlagShift);
}
static NSString *wbKeyToken(unichar key) {return [NSString stringWithCharacters:&key length:1];}
static NSArray<NSArray *> *wbShortcutCatalog(void) {
    static NSArray *items; static dispatch_once_t once;
    dispatch_once(&once,^{
        NSNumber *cmd=@(NSEventModifierFlagCommand),*cmdShift=@(NSEventModifierFlagCommand|NSEventModifierFlagShift);
        NSNumber *cmdOption=@(NSEventModifierFlagCommand|NSEventModifierFlagOption);
        items=@[
            @[@"rename", @"keys.files", @"keys.rename",wbKeyToken(NSF2FunctionKey),@0],
            @[@"duplicate", @"keys.files", @"keys.duplicate",@"d",cmd],
            @[@"moveHere", @"keys.files", @"keys.move_here",@"v",cmdOption],
            @[@"newFolder", @"keys.files", @"ui.new_folder",@"n",cmdShift],
            @[@"targets", @"keys.files", @"ui.copy_selection_to_target_listers",@"",@0],
            @[@"enter", @"keys.navigation", @"keys.open_selection",@"\r",@0],
            @[@"parent", @"keys.navigation", @"ui.up",wbKeyToken(NSDeleteCharacter),@0],
            @[@"folder", @"keys.navigation", @"ui.go_to_folder_shortcut",@"g",cmdShift],
            @[@"downloads", @"keys.navigation", @"keys.downloads",@"l",cmdOption],
            @[@"refresh", @"keys.view", @"ui.refresh",wbKeyToken(NSF5FunctionKey),@0],
            @[@"hidden", @"keys.view", @"keys.hidden",@".",cmdShift],
            @[@"mode", @"keys.view", @"keys.mode",@"",@0],
            @[@"role", @"keys.windows", @"keys.role",@"",@0],
            @[@"pair", @"keys.windows", @"ui.two_listers_source_and_target",@"2",cmd],
            @[@"three", @"keys.windows", @"ui.three_listers_source_and_targets",@"3",cmd],
        ];
    });
    return items;
}
static NSArray *wbShortcutMatch(NSString *identifier) {
    for(NSArray *item in wbShortcutCatalog())if([item[0] isEqual:identifier])return item;
    return nil;
}
static NSArray *wbShortcutBinding(NSArray *item, NSDictionary *stored) {
    id record=stored[item[0]];
    if([record isKindOfClass:NSArray.class] && [record count]==2 &&
        [record[0] isKindOfClass:NSString.class] && [record[0] length]<=2 &&
        [record[1] isKindOfClass:NSNumber.class])
        return @[record[0],@(wbShortcutModifiers([record[1] unsignedIntegerValue]))];
    return @[item[3],item[4]];
}
static NSArray *wbShortcutEvent(NSEvent *e) {
    if(e.type!=NSEventTypeKeyDown)return nil;
    NSEventModifierFlags mods=wbShortcutModifiers(e.modifierFlags);
    NSString *key;
    switch(e.keyCode) {
        case 36:case 76:key=@"\r";break;
        case 51:key=wbKeyToken(NSDeleteCharacter);break;
        case 117:key=wbKeyToken(NSDeleteFunctionKey);break;
        // A shifted period can appear as ">" in charactersIgnoringModifiers.
        case 47:key=(mods&NSEventModifierFlagShift)?@".":nil;break;
    }
    if(!key)key=e.charactersIgnoringModifiers.lowercaseString;
    if(key.length!=1)return nil;
    return @[key,@(mods)];
}
static NSString *wbShortcutCaption(NSArray *binding) {
    if(!binding || ![binding[0] length])return @"–";
    NSEventModifierFlags flags=[binding[1] unsignedIntegerValue];
    NSMutableString *s=[NSMutableString string];
    if(flags&NSEventModifierFlagControl)[s appendString:@"⌃"];
    if(flags&NSEventModifierFlagOption)[s appendString:@"⌥"];
    if(flags&NSEventModifierFlagShift)[s appendString:@"⇧"];
    if(flags&NSEventModifierFlagCommand)[s appendString:@"⌘"];
    unichar c=[binding[0] characterAtIndex:0];
    if(c>=NSF1FunctionKey && c<=NSF35FunctionKey)[s appendFormat:@"F%d",(int)(c-NSF1FunctionKey)+1];
    else if(c==NSDeleteCharacter || c==NSBackspaceCharacter)[s appendString:@"⌫"];
    else if(c==NSDeleteFunctionKey)[s appendString:@"⌦"];
    else if(c=='\r')[s appendString:@"↩"];
    else if(c=='\t')[s appendString:@"⇥"];
    else if(c==NSLeftArrowFunctionKey)[s appendString:@"←"];
    else if(c==NSRightArrowFunctionKey)[s appendString:@"→"];
    else if(c==NSUpArrowFunctionKey)[s appendString:@"↑"];
    else if(c==NSDownArrowFunctionKey)[s appendString:@"↓"];
    else if(c==' ')[s appendString:DL(@"keys.space")];
    else [s appendString:[binding[0] uppercaseString]];
    return s;
}
static NSString *wbShortcutChoice(NSEvent *event, NSDictionary *stored) {
    NSArray *value=wbShortcutEvent(event);
    if(!value)return nil;
    for(NSArray *item in wbShortcutCatalog())
        if([wbShortcutBinding(item,stored) isEqual:value])return item[0];
    return nil;
}
static NSDictionary *wbShortcutStored(void) {
    return [NSUserDefaults.standardUserDefaults dictionaryForKey:wbShortcutDefaultsKey]?:@{};
}
static NSString *wbShortcutConflictInMenu(NSMenu *menu,NSArray *binding) {
    for(NSMenuItem *entry in menu.itemArray) {
        if(entry.submenu){NSString *nested=wbShortcutConflictInMenu(entry.submenu,binding);if(nested)return nested;}
        if(!entry.keyEquivalent.length)continue;
        NSString *key=entry.keyEquivalent.lowercaseString;
        NSArray *candidate=@[key,@(wbShortcutModifiers(entry.keyEquivalentModifierMask))];
        if([binding isEqual:candidate])return entry.title;
    }
    return nil;
}
@interface WBShortcutSheet : NSPanel
@property(copy) BOOL (^recording)(NSEvent *);
@end
@implementation WBShortcutSheet
-(BOOL)performKeyEquivalent:(NSEvent *)e {
    if(self.recording && self.recording(e))return YES;
    return [super performKeyEquivalent:e];
}
-(void)sendEvent:(NSEvent *)e {
    if(e.type==NSEventTypeKeyDown && self.recording && self.recording(e))return;
    [super sendEvent:e];
}
@end

@interface WBShortcutButton : NSButton
@property(copy) void (^customAction)(void);
+(instancetype)shortcutButton:(NSString *)title;
@end
@implementation WBShortcutButton
+(instancetype)shortcutButton:(NSString *)title {
    WBShortcutButton *button=[[WBShortcutButton alloc] initWithFrame:NSZeroRect];
    button.title=title; button.bezelStyle=NSBezelStyleRounded;button.target=button;button.action=@selector(runCustomAction:);
    return button;
}
-(void)runCustomAction:(id)sender {if(self.customAction)self.customAction();}
@end

