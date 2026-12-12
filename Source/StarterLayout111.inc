-(NSArray *)starterLayoutURLs {
    NSFileManager *fm=NSFileManager.defaultManager;
    NSURL *apps=[NSURL fileURLWithPath:@"/Applications" isDirectory:YES];
    NSURL *docs=[fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *desktop=[fm URLsForDirectory:NSDesktopDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *cloud=[fm.homeDirectoryForCurrentUser URLByAppendingPathComponent:@"Library/Mobile Documents/com~apple~CloudDocs" isDirectory:YES];
    return @[apps,docs?:NSNull.null,desktop?:NSNull.null,cloud];
}
-(void)openStarterLayoutIfNeeded{
    if(!self.desktop || self.drawers.count || ![self showStarterLayoutEnabled])return;
    const CGFloat x=184,b=[self safeDesktopBottom],w=NSWidth(self.desktop.bounds)-wbListerRightReserve(self.desktop)-x,h=NSHeight(self.desktop.bounds)-52-b;
    if(w<360 || h<260)return;
    const BOOL stacked=h>=520, three=w>=1080, two=w>=720;
    const NSUInteger cols=three?3:two?2:1;
    const CGFloat gap=cols>1?MIN(10,floor((w-cols*360)/(cols-1))):0;
    const CGFloat col=cols>1?floor((w-gap*(cols-1))/cols):MIN(w,MAX(360,MIN(620,w*.75)));
    const CGFloat bot=stacked?floor(h/2):0, top=b+h, row=stacked?h-bot:MIN(440,h);
    NSArray *urls=[self starterLayoutURLs];
    NSMutableArray *out=[NSMutableArray arrayWithCapacity:4];
    NSUInteger appsIndex=NSNotFound;
    for(NSUInteger i=0;i<urls.count;i++){
        NSURL *url=[urls[i] isKindOfClass:NSURL.class]?urls[i]:nil;
        BOOL dir=NO;
        if(!url.isFileURL || ![NSFileManager.defaultManager fileExistsAtPath:url.path isDirectory:&dir] || !dir)continue;
        CGFloat left=x,y=top-row,ww=col,hh=row;
        if(i==1 && stacked){y=b;hh=bot;}
        else if(i==2 && two){left=x+col+gap;ww=three?col:w-col-gap;}
        else if(i==3 && three){left=x+2*(col+gap);ww=w-2*(col+gap);}
        else if(i==3 && two && stacked){left=x+col+gap;y=b;ww=w-col-gap;hh=bot;}
        else if(i!=0){
            // Preserve a reachable titlebar even when four non-overlapping listers won't fit.
            left=x+MIN(i*33,w-col);y=MAX(b,y-i*30);
        }
        NSMutableDictionary *entry=[@{@"computer":@NO,@"path":url.path,
            @"frame":NSStringFromRect(NSMakeRect(left,y,ww,hh)),@"compactMinimum":@360,
            @"view":i==0?@"icons":@"details",@"tree":@(i==2)} mutableCopy];
        if(i==0)appsIndex=out.count;
        if(i==1 && stacked && appsIndex!=NSNotFound){
            NSMutableDictionary *apps=out[appsIndex];apps[@"joinedPeers"]=@[@(out.count)];
        }
        [out addObject:entry];
    }
    [self restoreListerSession:out];
}
