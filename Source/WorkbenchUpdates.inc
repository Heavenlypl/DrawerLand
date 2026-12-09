
#import <AppKit/AppKit.h>
#import "LocaleEngine.h"
static NSString *const WBUpdateAPI=@"https://api.github.com/repos/Heavenlypl/DrawerLand/releases";
static NSString *const WBUpdateWeb=@"https://github.com/Heavenlypl/DrawerLand/releases";
static const NSUInteger WBUpdatePages=10, WBUpdatePerPage=30, WBUpdateBytes=4*1024*1024;

static NSArray *WBUpdateVersion(id string) {
    if(![string isKindOfClass:NSString.class] || [string length]>30)return nil;
    NSString *v=string;
    if([v hasPrefix:@"v"] || [v hasPrefix:@"V"])v=[v substringFromIndex:1];
    NSArray *parts=[v componentsSeparatedByString:@"."];
    if(parts.count!=3)return nil;
    NSMutableArray *out=[NSMutableArray arrayWithCapacity:3];
    for(NSString *part in parts){
        if(!part.length || part.length>9 || (part.length>1 && [part hasPrefix:@"0"]))return nil;
        for(NSUInteger i=0;i<part.length;i++){
            unichar c=[part characterAtIndex:i];if(c<'0' || c>'9')return nil;
        }
        [out addObject:@(part.intValue)];
    }
    return out;
}
static NSString *WBUpdateText(NSArray *v) {return [NSString stringWithFormat:@"%@.%@.%@",v[0],v[1],v[2]];}
static NSComparisonResult WBUpdateCompare(NSArray *a,NSArray *b) {
    for(NSUInteger i=0;i<3;i++){NSComparisonResult r=[a[i] compare:b[i]];if(r!=NSOrderedSame)return r;}
    return NSOrderedSame;
}
static BOOL WBUpdateBool(id obj) {
    return [obj isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)obj)==CFBooleanGetTypeID();
}
static BOOL WBUpdateDMG(NSDictionary *asset,NSString *tag,NSArray *v) {
    NSString *file=[NSString stringWithFormat:@"DrawerLand-%@.dmg",WBUpdateText(v)];
    id bytes=asset[@"size"];
    return [asset[@"state"] isEqual:@"uploaded"] && [asset[@"name"] isEqual:file] &&
        [bytes isKindOfClass:NSNumber.class] && !WBUpdateBool(bytes) && [bytes longLongValue]>0 &&
        [asset[@"browser_download_url"] isEqual:[WBUpdateWeb stringByAppendingFormat:@"/download/%@/%@",tag,file]];
}
static NSDictionary *WBUpdateBestOnPage(NSArray *rows,NSDictionary *old,BOOL *valid) {
    *valid=NO;
    if(rows.count>WBUpdatePerPage)return nil;
    NSDictionary *best=old;
    for(id raw in rows){
        if(![raw isKindOfClass:NSDictionary.class])return nil;
        NSDictionary *r=raw;
        NSString *tag=r[@"tag_name"];
        if(![tag isKindOfClass:NSString.class] || !WBUpdateBool(r[@"draft"]) || !WBUpdateBool(r[@"prerelease"]))return nil;
        NSArray *v=WBUpdateVersion(tag);
        if(!v || [r[@"draft"] boolValue] || [r[@"prerelease"] boolValue])continue;
        if(![r[@"assets"] isKindOfClass:NSArray.class] || ![r[@"published_at"] isKindOfClass:NSString.class])return nil;
        for(id asset in r[@"assets"]){
            if(![asset isKindOfClass:NSDictionary.class])return nil;
            if(!WBUpdateDMG(asset,tag,v))continue;
            if(!best || WBUpdateCompare(v,best[@"version"])==NSOrderedDescending)best=@{
                @"version":v,@"release":[WBUpdateWeb stringByAppendingFormat:@"/tag/%@",tag]};
            break;
        }
    }
    *valid=YES;
    return best;
}
static BOOL WBUpdateHasNext(NSString *link,NSUInteger rows) {
    if(rows==WBUpdatePerPage)return YES;
    NSString *header=[link lowercaseString];
    return [header containsString:@"rel=\"next\""] || [header containsString:@"rel=next"];
}
static NSString *WBUpdateTimestamp(NSDate *date) {
    return [NSDateFormatter localizedStringFromDate:date dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterMediumStyle];
}

typedef void (^WBUpdateFinish)(NSDictionary *,NSString *,NSDate *);
@interface WBReleaseLookup:NSObject <NSURLSessionDataDelegate>
-(instancetype)initWithConfiguration:(NSURLSessionConfiguration *)configuration;
-(void)start:(WBUpdateFinish)finish;
-(void)cancel;
@end
@implementation WBReleaseLookup {
    NSURLSessionConfiguration *_configuration;
    NSURLSession *_session;
    NSURLSessionDataTask *_task;
    NSTimer *_deadline;
    WBUpdateFinish _finish;
    NSUInteger _page;
    NSMutableData *_payload;
    NSHTTPURLResponse *_response;
    NSDictionary *_best;
}
-(instancetype)initWithConfiguration:(NSURLSessionConfiguration *)configuration {
    if((self=[super init]))_configuration=configuration;
    return self;
}
-(void)start:(WBUpdateFinish)finish {
    if(!finish || _session)return;
    _finish=[finish copy];_page=1;_best=nil;
    NSURLSessionConfiguration *c=_configuration ?: NSURLSessionConfiguration.ephemeralSessionConfiguration;
    c.HTTPCookieStorage=nil;c.HTTPShouldSetCookies=NO;c.URLCredentialStorage=nil;c.URLCache=nil;
    c.timeoutIntervalForRequest=9;c.timeoutIntervalForResource=12;c.requestCachePolicy=NSURLRequestReloadIgnoringLocalCacheData;
    _session=[NSURLSession sessionWithConfiguration:c delegate:self delegateQueue:NSOperationQueue.mainQueue];
    __weak WBReleaseLookup *weakSelf=self;
    _deadline=[NSTimer timerWithTimeInterval:24 repeats:NO block:^(NSTimer *timer){[weakSelf finish:DL(@"updates.deadline")];}];
    [NSRunLoop.mainRunLoop addTimer:_deadline forMode:NSRunLoopCommonModes];
    [self requestPage];
}
-(void)cancel {_finish=nil;[self finish:nil];}
-(void)finish:(NSString *)failure {
    WBUpdateFinish callback=_finish;_finish=nil;
    [_deadline invalidate];_deadline=nil;
    [_session invalidateAndCancel];_session=nil;_task=nil;_payload=nil;_response=nil;
    if(callback)callback(failure?nil:_best,failure,NSDate.date);
}
-(void)requestPage {
    NSString *s=[WBUpdateAPI stringByAppendingFormat:@"?per_page=%lu&page=%lu",(unsigned long)WBUpdatePerPage,(unsigned long)_page];
    NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:s]];
    [r setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
    [r setValue:@"DrawerLand-ManualReleaseCheck" forHTTPHeaderField:@"User-Agent"];
    [r setValue:@"2022-11-28" forHTTPHeaderField:@"X-GitHub-Api-Version"];
    [r setValue:@"no-cache" forHTTPHeaderField:@"Cache-Control"];
    _payload=[NSMutableData data];_response=nil;
    _task=[_session dataTaskWithRequest:r];[_task resume];
}
-(void)URLSession:(NSURLSession *)s task:(NSURLSessionTask *)t willPerformHTTPRedirection:(NSHTTPURLResponse *)r
       newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))done {
    done(nil);if(t==_task)[self finish:[NSString stringWithFormat:DL(@"updates.redirect"),@(r.statusCode)]];
}
-(void)URLSession:(NSURLSession *)s task:(NSURLSessionTask *)t didReceiveChallenge:(NSURLAuthenticationChallenge *)challenge
    completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition,NSURLCredential *))done {
    done([challenge.protectionSpace.authenticationMethod isEqual:NSURLAuthenticationMethodServerTrust]?
            NSURLSessionAuthChallengePerformDefaultHandling:NSURLSessionAuthChallengeRejectProtectionSpace,nil);
}
-(void)URLSession:(NSURLSession *)s dataTask:(NSURLSessionDataTask *)t didReceiveResponse:(NSURLResponse *)r
        completionHandler:(void (^)(NSURLSessionResponseDisposition))done {
    if(t!=_task){done(NSURLSessionResponseCancel);return;}
    _response=[r isKindOfClass:NSHTTPURLResponse.class]?(NSHTTPURLResponse *)r:nil;
    NSInteger code=_response.statusCode;
    if(code!=200){
        done(NSURLSessionResponseCancel);
        BOOL limited=code==429 || (code==403 && ([[_response valueForHTTPHeaderField:@"x-ratelimit-remaining"] isEqual:@"0"] ||
                                               [_response valueForHTTPHeaderField:@"Retry-After"].length));
        if(limited){
            NSTimeInterval when=[[_response valueForHTTPHeaderField:@"x-ratelimit-reset"] doubleValue],now=NSDate.date.timeIntervalSince1970;
            NSString *retry=when>now && when<now+7*24*3600?WBUpdateTimestamp([NSDate dateWithTimeIntervalSince1970:when]):DL(@"updates.later");
            [self finish:[NSString stringWithFormat:DL(@"updates.rate_limit"),@(code),retry]];
        }else if(code==404)[self finish:DL(@"updates.not_public")];
        else if(code)[self finish:[NSString stringWithFormat:DL(@"updates.http"),@(code)]];
        else [self finish:DL(@"updates.bad_data")];
        return;
    }
    if(r.expectedContentLength>(int64_t)WBUpdateBytes){done(NSURLSessionResponseCancel);[self finish:DL(@"updates.large")];return;}
    done(NSURLSessionResponseAllow);
}
-(void)URLSession:(NSURLSession *)s dataTask:(NSURLSessionDataTask *)t didReceiveData:(NSData *)data {
    if(t!=_task)return;
    if(data.length>WBUpdateBytes-_payload.length){[self finish:DL(@"updates.large")];return;}
    [_payload appendData:data];
}
-(void)URLSession:(NSURLSession *)s task:(NSURLSessionTask *)t didCompleteWithError:(NSError *)error {
    if(t!=_task)return;
    if(error){[self finish:[NSString stringWithFormat:DL(@"updates.network_error"),error.localizedDescription,@(error.code)]];return;}
    id json=[NSJSONSerialization JSONObjectWithData:_payload options:0 error:NULL];
    if(![json isKindOfClass:NSArray.class]){[self finish:DL(@"updates.bad_data")];return;}
    BOOL valid=NO;
    _best=WBUpdateBestOnPage(json,_best,&valid);
    if(!valid){[self finish:DL(@"updates.bad_data")];return;}
    if(!WBUpdateHasNext([_response valueForHTTPHeaderField:@"Link"],[json count])){[self finish:nil];return;}
    if(_page>=WBUpdatePages){[self finish:DL(@"updates.page_limit")];return;}
    _page++;[self requestPage]; // Build the next URL; never follow a URL supplied by the feed.
}
@end

@interface WBUpdatePanel:NSWindowController <NSWindowDelegate>
-(void)checkForUpdates:(id)sender;
@end
@implementation WBUpdatePanel {
    NSTextField *_message,*_details,*_footer;
    NSButton *_retry,*_open;
    NSProgressIndicator *_spinner;
    NSURL *_release;
    WBReleaseLookup *_lookup;
}
-(instancetype)init {
    NSPanel *panel=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,510,243)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskUtilityWindow backing:NSBackingStoreBuffered defer:NO];
    if(!(self=[super initWithWindow:panel]))return nil;
    panel.title=DL(@"updates.menu");panel.floatingPanel=YES;panel.hidesOnDeactivate=YES;panel.releasedWhenClosed=NO;panel.delegate=self;
    NSView *body=panel.contentView;
    _message=[NSTextField wrappingLabelWithString:@""];
    _message.font=[NSFont systemFontOfSize:15 weight:NSFontWeightSemibold];_message.frame=NSMakeRect(20,191,436,30);
    _details=[NSTextField wrappingLabelWithString:@""];
    _details.frame=NSMakeRect(20,75,470,107);_details.selectable=YES;
    _footer=[NSTextField wrappingLabelWithString:@""];
    _footer.frame=NSMakeRect(20,42,470,29);_footer.textColor=NSColor.secondaryLabelColor;_footer.selectable=YES;
    _spinner=[[NSProgressIndicator alloc] initWithFrame:NSMakeRect(460,199,22,22)];
    _spinner.style=NSProgressIndicatorStyleSpinning;_spinner.displayedWhenStopped=NO;
    _retry=[NSButton buttonWithTitle:DL(@"updates.retry") target:self action:@selector(checkForUpdates:)];
    _retry.frame=NSMakeRect(18,10,160,29);
    _open=[NSButton buttonWithTitle:DL(@"updates.open_release") target:self action:@selector(openRelease:)];
    _open.frame=NSMakeRect(286,10,204,29);_open.hidden=YES;
    for(NSView *view in @[_message,_details,_footer,_spinner,_retry,_open])[body addSubview:view];
    [panel center];
    return self;
}
-(void)checkForUpdates:(id)sender {
    [NSApp activateIgnoringOtherApps:YES];[self showWindow:sender];[self.window makeKeyAndOrderFront:sender];
    if(_lookup)return;
    _release=nil;_open.hidden=YES;
    NSArray *installed=WBUpdateVersion([NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"]);
    if(!installed){[self complete:nil failure:DL(@"updates.invalid_version") checked:NSDate.date installed:nil];return;}
    _message.stringValue=DL(@"updates.checking");_details.stringValue=DL(@"updates.explain");_footer.stringValue=@"";
    _retry.enabled=NO;[_spinner startAnimation:nil];
    _lookup=[[WBReleaseLookup alloc] initWithConfiguration:nil];
    __weak WBUpdatePanel *weakSelf=self;
    [_lookup start:^(NSDictionary *latest,NSString *failure,NSDate *checked){
        [weakSelf complete:latest failure:failure checked:checked installed:installed];
    }];
}
-(void)complete:(NSDictionary *)latest failure:(NSString *)failure checked:(NSDate *)checked installed:(NSArray *)installed {
    _lookup=nil;[_spinner stopAnimation:nil];_retry.enabled=YES;
    _footer.stringValue=[NSString stringWithFormat:DL(@"updates.checked_when"),WBUpdateTimestamp(checked)];
    if(failure){_message.stringValue=DL(@"updates.failed");_details.stringValue=failure;return;}
    if(!latest){_message.stringValue=DL(@"updates.none");_details.stringValue=DL(@"updates.none_details");return;}
    NSArray *version=latest[@"version"];
    NSString *found=WBUpdateText(version),*here=WBUpdateText(installed);
    if(WBUpdateCompare(version,installed)==NSOrderedDescending){
        _message.stringValue=[NSString stringWithFormat:DL(@"updates.available"),found];
        _details.stringValue=[NSString stringWithFormat:DL(@"updates.available_details"),here,found];
        _release=[NSURL URLWithString:latest[@"release"]];_open.hidden=NO;
    }else{
        _message.stringValue=DL(@"updates.no_newer");
        _details.stringValue=[NSString stringWithFormat:DL(@"updates.current_details"),here,found];
    }
}
-(void)openRelease:(id)sender {
    if(_release && ![NSWorkspace.sharedWorkspace openURL:_release])_details.stringValue=[NSString stringWithFormat:DL(@"updates.open_failed"),_release.absoluteString];
}
-(void)windowWillClose:(NSNotification *)n {[_lookup cancel];_lookup=nil;[_spinner stopAnimation:nil];_retry.enabled=YES;}
@end

@interface WBUpdateMenuTarget:NSObject
-(void)checkForUpdates:(id)sender;
@end
@implementation WBUpdateMenuTarget {
    WBUpdatePanel *_panel;
}
-(void)checkForUpdates:(id)sender {
    if(!_panel)_panel=[WBUpdatePanel new];
    [_panel checkForUpdates:sender];
}
@end
static void WBAddUpdateMenuItem(NSMenu *menu) {
    static WBUpdateMenuTarget *target;
    if(!target)target=[WBUpdateMenuTarget new];
    NSMenuItem *item=[menu addItemWithTitle:DL(@"updates.menu") action:@selector(checkForUpdates:) keyEquivalent:@""];
    item.target=target;
}

