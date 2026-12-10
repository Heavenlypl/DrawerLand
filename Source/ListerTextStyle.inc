static NSString *const wbListerFontFamilyKey=@"ListerListFontFamily";
static NSString *const wbListerFontSizeKey=@"ListerListFontSize";
static NSString *const wbListerSizePreferenceNotification=@"WBGlobalListerSizeChanged";
enum { wbListerFontMin=10, wbListerFontMax=24, wbListerFontDefault=13 };
static NSInteger wbListerFontSize(NSUserDefaults *d) {
    id v=[d objectForKey:wbListerFontSizeKey];
    return [v isKindOfClass:NSNumber.class]?MAX(wbListerFontMin,MIN(wbListerFontMax,[v integerValue])):wbListerFontDefault;
}
static NSString *wbListerFontFamily(NSUserDefaults *d) {
    id v=[d objectForKey:wbListerFontFamilyKey];
    return [v isKindOfClass:NSString.class]?v:@"";
}
static NSFont *wbListerFont(NSString *family,CGFloat pointSize,BOOL emphasis) {
    NSFontManager *manager=NSFontManager.sharedFontManager;
    NSFont *font=family.length?[manager fontWithFamily:family traits:0 weight:(emphasis?8:5) size:pointSize]:nil;
    return font?:[NSFont systemFontOfSize:pointSize weight:emphasis?NSFontWeightSemibold:NSFontWeightRegular];
}
