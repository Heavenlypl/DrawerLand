#import "WorkbenchUpdates.inc"
static NSInteger fixtureMode, requests;
static BOOL unsafe;
static NSDictionary *build(NSString *tag, BOOL pre, BOOL draft, NSUInteger kind) {
    NSString *number=[tag hasPrefix:@"v"]?[tag substringFromIndex:1]:tag;
    NSString *name=[NSString stringWithFormat:@"DrawerLand-%@.dmg",number];
    if(kind==5)name=@"Szuflandia.dmg";
    NSString *u=[WBUpdateWeb stringByAppendingFormat:@"/download/%@/%@",tag,name];
    if(kind==4)u=@"https://example.invalid/evil.dmg";
    NSDictionary *file=@{@"name":name,@"size":kind==2?@0:@234158,@"state":kind==3?@"starter":@"uploaded",@"browser_download_url":u};
    return @{@"tag_name":tag,@"draft":@(draft),@"prerelease":@(pre),@"published_at":@"2026-12-09T17:00:00Z",
             @"assets":kind==1?@[]:@[file],@"html_url":@"https://example.invalid/phishing"};
}
@interface WBUpdateFixture:NSURLProtocol
@end
@implementation WBUpdateFixture
+(BOOL)canInitWithRequest:(NSURLRequest *)r{return YES;}
+(NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)r{return r;}
-(void)startLoading {
    requests++;
    NSURL *url=self.request.URL;
    NSURLComponents *c=[NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    NSInteger page=0,per=0;
    for(NSURLQueryItem *i in c.queryItems){
        if([i.name isEqual:@"page"])page=i.value.integerValue;
        if([i.name isEqual:@"per_page"])per=i.value.integerValue;
    }
    if(![url.host isEqual:@"api.github.com"] || ![url.scheme isEqual:@"https"] ||
       ![url.path isEqual:@"/repos/Heavenlypl/DrawerLand/releases"] || per!=30 || page!=requests ||
       [self.request valueForHTTPHeaderField:@"Authorization"] || [self.request valueForHTTPHeaderField:@"Cookie"])unsafe=YES;
    NSInteger code=200;
    NSMutableDictionary *headers=[@{@"Content-Type":@"application/json"} mutableCopy];
    id payload=nil;
    switch(fixtureMode){
        case 0:
            if(page==1){
                headers[@"Link"]=@"<https://do-not-follow.invalid/fake>; rel=\"next\"";
                payload=@[build(@"v1.0.9",NO,NO,0),build(@"v99.0.0-rc1",NO,NO,0),build(@"v98.0.0",YES,NO,0),
                    build(@"v97.0.0",NO,YES,0),build(@"v96.0.0",NO,NO,1),build(@"v95.0.0",NO,NO,2),
                    build(@"v94.0.0",NO,NO,3),build(@"v93.0.0",NO,NO,4),build(@"v92.0.0",NO,NO,5)];
            }else payload=@[build(@"v1.0.10",NO,NO,0),build(@"v1.0.2",NO,NO,0)];
            break;
        case 1:payload=@[build(@"v2.0.0",NO,NO,1)];break;
        case 2:payload=@{@"message":@"bad schema"};break;
        case 3:code=404;payload=@{};break;
        case 4:code=403;headers[@"x-ratelimit-remaining"]=@"0";payload=@{};break;
        case 5:headers[@"Link"]=@"<https://do-not-follow.invalid/fake>; rel=\"next\"";payload=@[build(@"v1.0.9",NO,NO,0)];break;
        case 6:headers[@"Content-Length"]=@"4194305";payload=@[];break;
        case 7:[self.client URLProtocol:self didFailWithError:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorNotConnectedToInternet userInfo:nil]]; return;
        default:abort();
    }
    NSHTTPURLResponse *rsp=[[NSHTTPURLResponse alloc] initWithURL:url statusCode:code HTTPVersion:@"HTTP/1.1" headerFields:headers];
    [self.client URLProtocol:self didReceiveResponse:rsp cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    NSData *body=[NSJSONSerialization dataWithJSONObject:payload options:0 error:NULL];
    [self.client URLProtocol:self didLoadData:body];[self.client URLProtocolDidFinishLoading:self];
}
-(void)stopLoading{}
@end

@interface WBUpdatePanel (Testing)
-(void)complete:(NSDictionary *)latest failure:(NSString *)failure checked:(NSDate *)checked installed:(NSArray *)installed;
@end
static NSDictionary *run(NSInteger mode,NSString **failure) {
    fixtureMode=mode;requests=0;
    NSURLSessionConfiguration *c=NSURLSessionConfiguration.ephemeralSessionConfiguration;
    c.protocolClasses=@[WBUpdateFixture.class];
    WBReleaseLookup *lookup=[[WBReleaseLookup alloc] initWithConfiguration:c];
    __block BOOL done=NO;__block NSDictionary *latest=nil;__block NSString *why=nil;
    [lookup start:^(NSDictionary *result,NSString *failure,NSDate *when){latest=result;why=failure;done=when!=nil;}];
    for(int i=0;i<100 && !done;i++)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.035]];
    if(!done){[lookup cancel];exit(71);}
    *failure=why;return latest;
}

int main(void){
    @autoreleasepool {
        NSApplication.sharedApplication.activationPolicy=NSApplicationActivationPolicyAccessory;
        DLStart(@"pl");
        NSMenu *m=[[NSMenu alloc] initWithTitle:@"Fixture"];
        WBAddUpdateMenuItem(m);
        NSMenuItem *item=m.itemArray.firstObject;
        if(item==nil || ![item.title isEqual:@"Sprawdź aktualizacje…"] || requests)return 2;
        [m performActionForItemAtIndex:0]; // Actual native menu action; this CLI fixture has no installed bundle version.
        NSPanel *panel=nil;
        for(NSWindow *w in NSApp.windows)if([w isKindOfClass:NSPanel.class] && [w.title isEqual:item.title])panel=(NSPanel *)w;
        if(!panel || !panel.visible || requests)return 3;
        [panel close];
        DLStart(@"en");
        if(WBUpdateVersion(@"v1.0.05") || WBUpdateVersion(@"1.0.5+abc") ||
           WBUpdateVersion(@"1.0.5-rc.3") || WBUpdateVersion(@"1.0.٥") ||
           WBUpdateCompare(WBUpdateVersion(@"1.0.9"),WBUpdateVersion(@"v1.0.10"))!=NSOrderedAscending)return 4;
        if(!WBUpdateHasNext(nil,30) || WBUpdateHasNext(nil,29) || !WBUpdateHasNext(@"<https://example.invalid>; rel=\"next\"",1))return 5;
        NSString *error=nil;
        NSDictionary *r=run(0,&error);
        if(unsafe || error || requests!=2 || ![r[@"release"] isEqual:@"https://github.com/Heavenlypl/DrawerLand/releases/tag/v1.0.10"])return 6;
        WBUpdatePanel *view=[WBUpdatePanel new];
        [view complete:r failure:nil checked:NSDate.date installed:WBUpdateVersion(@"1.0.5")];
        if([[view valueForKey:@"open"] isHidden] || ![[[view valueForKey:@"details"] stringValue] containsString:@"Szuflandia is not replaced"])return 7;
        [view complete:r failure:nil checked:NSDate.date installed:WBUpdateVersion(@"1.0.99")];
        if(![[[view valueForKey:@"message"] stringValue] isEqual:DL(@"updates.no_newer")])return 8;
        if(run(1,&error) || error ||
           run(2,&error) || ![error isEqual:DL(@"updates.bad_data")] ||
           run(3,&error) || ![error containsString:@"404"] ||
           run(4,&error) || ![error containsString:@"403"] ||
           run(5,&error) || ![error isEqual:DL(@"updates.page_limit")] || requests!=10 ||
           run(6,&error) || ![error isEqual:DL(@"updates.large")] ||
           run(7,&error) || ![error containsString:@"-1009"] || unsafe)return 9;
        puts("PASS: localized native menu action, no checks on creation, pagination and canonical safe release page, stable uploaded DMG filtering, numeric versions, empty feeds, partial scan failure, body cap, HTTP/rate-limit and connection errors");
    }
    return 0;
}
