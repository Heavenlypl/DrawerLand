#import <WebKit/WebKit.h>
#import <netdb.h>
#import <arpa/inet.h>

static const NSUInteger wbWebArchiveLimit = 32 * 1024 * 1024;

static NSURL *wbBrowserPageURL(NSPasteboard *pb) {
    // Only an explicit URL representation, not selected text or HTML.
    NSString *raw=[pb stringForType:NSPasteboardTypeURL];
    if(!raw.length || raw.length>8192)return nil;
    NSURL *url=[NSURL URLWithString:raw];
    NSString *scheme=url.scheme.lowercaseString;
    return ([scheme isEqualToString:@"https"] || [scheme isEqualToString:@"http"]) && url.host.length ? url : nil;
}

static BOOL wbBrowserPublicURL(NSURL *url) {
    NSString *scheme=url.scheme.lowercaseString,*host=url.host.lowercaseString;
    if(!([scheme isEqualToString:@"https"] || [scheme isEqualToString:@"http"]) ||
       !host.length || host.length>253 || url.user!=nil || url.password!=nil) return NO;
    NSNumber *port=url.port;
    if(port && port.integerValue != ([scheme isEqualToString:@"https"]?443:80))return NO;
    if([host hasSuffix:@"."])host=[host substringToIndex:host.length-1];
    NSArray<NSString *> *parts=[host componentsSeparatedByString:@"."];
    if(parts.count<2)return NO;
    NSString *last=parts.lastObject;
    if([@[@"localhost",@"local",@"internal",@"intranet",@"lan",@"home",@"test",@"invalid",@"example",@"onion"] containsObject:last])return NO;
    if(![last hasPrefix:@"xn--"] &&
       [last rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz"].invertedSet].location!=NSNotFound)return NO;
    NSCharacterSet *invalid=[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789-"].invertedSet;
    for(NSString *part in parts){
        if(!part.length || part.length>63 || [part hasPrefix:@"-"] || [part hasSuffix:@"-"] ||
           [part rangeOfCharacterFromSet:invalid].location!=NSNotFound)return NO;
    }
    return YES;
}

static BOOL wbBrowserGlobalAddr(const struct sockaddr *sa) {
    if(sa->sa_family==AF_INET) {
        uint32_t v=ntohl(((const struct sockaddr_in *)sa)->sin_addr.s_addr);
        unsigned a=v>>24,b=(v>>16)&255,c=(v>>8)&255;
        return a!=0 && a!=10 && a!=127 && a<224 &&
           !(a==100 && b>=64 && b<=127) && !(a==169 && b==254) &&
           !(a==172 && b>=16 && b<=31) && !(a==192 && (b==0 || b==168)) &&
           !(a==192 && b==88 && c==99) && !(a==198 && (b==18 || b==19)) &&
           !(a==198 && b==51 && c==100) && !(a==203 && b==0 && c==113);
    }
    if(sa->sa_family==AF_INET6){
        const unsigned char *p=((const struct sockaddr_in6 *)sa)->sin6_addr.s6_addr;
        return (p[0]&0xe0)==0x20 && !(p[0]==0x20 && p[1]==2) &&
            !(p[0]==0x20 && p[1]==1 && ((p[2]==0xd && p[3]==0xb8) || p[2]<=1));
    }
    return NO;
}

static void wbBrowserResolveHost(NSString *host,void (^done)(BOOL,BOOL)) {
    // This is a conservative input check, not a network sandbox. WebKit resolves
    // resources separately; only the main HTTP(S) navigation is approved here.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        struct addrinfo hints={0},*result=NULL;
        hints.ai_family=AF_UNSPEC; hints.ai_socktype=SOCK_STREAM;
        int code=getaddrinfo(host.UTF8String,NULL,&hints,&result);
        BOOL good=code==0 && result!=NULL, known=good;
        for(struct addrinfo *p=result;p;p=p->ai_next)
            if(!p->ai_addr || !wbBrowserGlobalAddr(p->ai_addr)){good=NO;break;}
        if(result)freeaddrinfo(result);
        dispatch_async(dispatch_get_main_queue(),^{done(good,known);});
    });
}

static void wbBrowserResourceRules(void (^done)(WKContentRuleList *)) {
    static WKContentRuleList *compiled;
    static NSMutableArray *pending;
    if(compiled){done(compiled);return;}
    if(pending){[pending addObject:[done copy]];return;}
    pending=[NSMutableArray arrayWithObject:[done copy]];
    // Block obvious local addresses even for subresources. This deliberately
    // permits public CDN hostnames; it is not DNS pinning or a full sandbox.
    NSMutableArray *patterns=[@[
        @"^https?://[^/?#]*@",
        @"^https?://\\[",
        @"^https?://[0-9.]+[:/?#]",
        @"^https?://[a-z0-9-]+[:/?#]"
    ] mutableCopy];
    for(NSString *suffix in @[@"localhost",@"local",@"internal",@"intranet",@"lan",@"home",@"test",@"invalid",@"example",@"onion"])
        [patterns addObject:[NSString stringWithFormat:@"^https?://[^/:?#]+\\.%@\\.?[:/?#]",suffix]];
    NSMutableArray *rules=[NSMutableArray array];
    for(NSString *pattern in patterns)
        [rules addObject:@{@"trigger":@{@"url-filter":pattern},@"action":@{@"type":@"block"}}];
    NSData *encoded=[NSJSONSerialization dataWithJSONObject:rules options:0 error:NULL];
    NSString *json=[[NSString alloc] initWithData:encoded encoding:NSUTF8StringEncoding];
    [WKContentRuleListStore.defaultStore compileContentRuleListForIdentifier:@"DrawerLand.WebArchive.BlockLocal.1"
        encodedContentRuleList:json completionHandler:^(WKContentRuleList *rule,NSError *error){
            dispatch_async(dispatch_get_main_queue(),^{
                compiled=rule;
                NSArray *callbacks=pending; pending=nil;
                for(void (^callback)(WKContentRuleList *) in callbacks)callback(rule);
            });
        }];
}

static NSString *wbBrowserArchiveName(NSString *title,NSURL *url) {
    NSString *base=title.length?title:(url.host?:@"Page");
    NSMutableString *safe=[NSMutableString string];
    NSCharacterSet *odd=[NSCharacterSet characterSetWithCharactersInString:@"/\\:*?\"<>|\u202A\u202B\u202C\u202D\u202E\u2066\u2067\u2068\u2069"];
    [base enumerateSubstringsInRange:NSMakeRange(0,base.length) options:NSStringEnumerationByComposedCharacterSequences
          usingBlock:^(NSString *s,NSRange sub,NSRange enclosing,BOOL *stop){
        if(safe.length>=96 || [safe lengthOfBytesUsingEncoding:NSUTF8StringEncoding]+[s lengthOfBytesUsingEncoding:NSUTF8StringEncoding]>172){*stop=YES;return;}
        if([s rangeOfCharacterFromSet:odd].location!=NSNotFound ||
           [s rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)[safe appendString:@" "];
        else [safe appendString:s];
    }];
    NSCharacterSet *edge=[NSCharacterSet characterSetWithCharactersInString:@" .\t\n\r"];
    NSString *clean=[safe stringByTrimmingCharactersInSet:edge];
    return [(clean.length?clean:@"Page") stringByAppendingPathExtension:@"webarchive"];
}

static BOOL wbBrowserLoginURL(NSURL *url) {
    NSString *path=url.path.lowercaseString;
    for(NSString *part in [path componentsSeparatedByString:@"/"]){
        if([@[@"login",@"log-in",@"signin",@"sign-in",@"checkpoint",@"oauth",@"authorize",@"login.php",@"login.html",@"logowanie",@"logowanie.html"] containsObject:part])return YES;
    }
    return NO;
}

static NSError *wbBrowserArchiveError(NSString *key) {
    return [NSError errorWithDomain:@"DrawerLand.WebArchive" code:1 userInfo:@{NSLocalizedDescriptionKey:DL(key)}];
}

typedef void (^WBWebArchiveCompletion)(NSData *data,NSString *filename,NSError *error);

@interface WBWebArchiveCapture : NSObject <WKNavigationDelegate>
@property WKWebView *view;
@property(copy) WBWebArchiveCompletion completion;
@property NSUInteger navigationChecks;
@property BOOL hasSlot;
-(void)capture:(NSURL *)url completion:(WBWebArchiveCompletion)completion;
@end

static NSUInteger wbBrowserActiveCaptures;
@implementation WBWebArchiveCapture
-(void)finish:(NSData *)data filename:(NSString *)filename error:(NSError *)error {
    WBWebArchiveCompletion done=self.completion;
    if(!done)return;
    self.completion=nil;
    self.view.navigationDelegate=nil;
    [self.view stopLoading];
    self.view=nil;
    if(self.hasSlot){self.hasSlot=NO;wbBrowserActiveCaptures--;}
    done(data,filename,error);
}
-(void)fail:(NSString *)key { [self finish:nil filename:nil error:wbBrowserArchiveError(key)]; }
-(void)capture:(NSURL *)url completion:(WBWebArchiveCompletion)completion {
    NSAssert(NSThread.isMainThread,@"Web archive capture starts on main thread");
    self.completion=completion;
    if(!wbBrowserPublicURL(url)){[self fail:@"browser.page_public_only"];return;}
    if(wbBrowserLoginURL(url)){[self fail:@"browser.page_login"];return;}
    if(wbBrowserActiveCaptures>=2){[self fail:@"browser.page_busy"];return;}
    wbBrowserActiveCaptures++; self.hasSlot=YES;
    WKWebViewConfiguration *config=[WKWebViewConfiguration new];
    config.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;
    config.defaultWebpagePreferences.allowsContentJavaScript=NO;
    self.view=[[WKWebView alloc] initWithFrame:CGRectMake(0,0,1280,1024) configuration:config];
    self.view.navigationDelegate=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,25*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        [self fail:@"browser.page_timeout"];
    });
    wbBrowserResourceRules(^(WKContentRuleList *rule){
        if(!self.completion)return;
        if(!rule){[self fail:@"browser.page_rules"];return;}
        [self.view.configuration.userContentController addContentRuleList:rule];
        [self.view loadRequest:[NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20]];
    });
}
-(void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)action
       decisionHandler:(void (^)(WKNavigationActionPolicy))handler {
    NSURL *url=action.request.URL;
    if(!self.completion || !action.targetFrame || !action.targetFrame.isMainFrame){
        handler(WKNavigationActionPolicyCancel);return;
    }
    if(!wbBrowserPublicURL(url) || ++self.navigationChecks>8){
        handler(WKNavigationActionPolicyCancel);[self fail:@"browser.page_public_only"];return;
    }
    if(wbBrowserLoginURL(url)){handler(WKNavigationActionPolicyCancel);[self fail:@"browser.page_login"];return;}
    wbBrowserResolveHost(url.host,^(BOOL good,BOOL known){
        if(!self.completion){handler(WKNavigationActionPolicyCancel);return;}
        if(good){handler(WKNavigationActionPolicyAllow);return;}
        handler(WKNavigationActionPolicyCancel);
        [self fail:known?@"browser.page_public_only":@"browser.page_dns"];
    });
}
-(void)webView:(WKWebView *)webView decidePolicyForNavigationResponse:(WKNavigationResponse *)navigationResponse
       decisionHandler:(void (^)(WKNavigationResponsePolicy))handler {
    if(!self.completion || !navigationResponse.isForMainFrame){handler(WKNavigationResponsePolicyCancel);return;}
    NSURLResponse *response=navigationResponse.response;
    NSInteger code=[response isKindOfClass:NSHTTPURLResponse.class]?((NSHTTPURLResponse *)response).statusCode:0;
    NSError *issue=nil;
    if(!wbBrowserPublicURL(response.URL))issue=wbBrowserArchiveError(@"browser.page_public_only");
    else if(code==401 || code==403 || wbBrowserLoginURL(response.URL))issue=wbBrowserArchiveError(@"browser.page_login");
    else if(code<200 || code>=300){
        issue=[NSError errorWithDomain:@"DrawerLand.WebArchive.HTTP" code:code userInfo:
            @{NSLocalizedDescriptionKey:[NSString stringWithFormat:DL(@"browser.page_http"),(long)code]}];
    } else if(!navigationResponse.canShowMIMEType ||
              ![@[@"text/html",@"application/xhtml+xml"] containsObject:response.MIMEType.lowercaseString?:@""])
        issue=wbBrowserArchiveError(@"browser.page_not_html");
    else if(response.expectedContentLength>(long long)wbWebArchiveLimit)issue=wbBrowserArchiveError(@"browser.page_large");
    if(issue){handler(WKNavigationResponsePolicyCancel);[self finish:nil filename:nil error:issue];}
    else handler(WKNavigationResponsePolicyAllow);
}
-(void)webView:(WKWebView *)webView didReceiveAuthenticationChallenge:(NSURLAuthenticationChallenge *)challenge
       completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition,NSURLCredential *))handler {
    NSString *method=challenge.protectionSpace.authenticationMethod;
    if([method isEqualToString:NSURLAuthenticationMethodServerTrust]){
        handler(NSURLSessionAuthChallengePerformDefaultHandling,nil); return;
    }
    handler(NSURLSessionAuthChallengeCancelAuthenticationChallenge,nil);
    [self fail:@"browser.page_login"];
}
-(void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    if(!self.completion)return;
    // App-owned JS can inspect the loaded DOM even though page scripts are
    // disabled. Do not copy the Safari session or attempt to log in.
    NSString *inspect=@"(() => {"
        "const b=document.body;if(!b)return [0,false,0];"
        "const visible = e => !!(e.offsetWidth || e.offsetHeight || e.getClientRects().length);"
        "const login = Array.from(b.querySelectorAll('input[type=password]')).some(visible);"
        "const missing=Array.from(document.images).some(i=>visible(i)&&i.loading!=='lazy'&&i.currentSrc&&!i.naturalWidth);"
        "const content=(b.innerText||'').trim().length;"
        "return [content,login,missing?1:0];"
        "})()";
    [webView evaluateJavaScript:inspect completionHandler:^(id obj,NSError *error){
        if(!self.completion)return;
        NSArray *status=[obj isKindOfClass:NSArray.class]?obj:nil;
        if(error || status.count!=3){[self fail:@"browser.page_incomplete"];return;}
        NSUInteger length=[status[0] unsignedIntegerValue];
        if([status[1] boolValue] && length<1800){[self fail:@"browser.page_login"];return;}
        if(length==0 || [status[2] boolValue]){[self fail:@"browser.page_incomplete"];return;}
        [webView createWebArchiveDataWithCompletionHandler:^(NSData *data,NSError *archiveError){
            if(!self.completion)return;
            if(archiveError || !data.length){[self fail:@"browser.page_archive_failed"];return;}
            if(data.length>wbWebArchiveLimit){[self fail:@"browser.page_large"];return;}
            [self finish:data filename:wbBrowserArchiveName(webView.title,webView.URL) error:nil];
        }];
    }];
}
-(void)reportLoadFailure:(NSError *)error {
    if(!self.completion)return;
    if(error.code==NSURLErrorTimedOut){[self fail:@"browser.page_timeout"];return;}
    if(error.code==NSURLErrorUserAuthenticationRequired){[self fail:@"browser.page_login"];return;}
    NSError *issue=[NSError errorWithDomain:@"DrawerLand.WebArchive.Load" code:error.code userInfo:
        @{NSLocalizedDescriptionKey:[NSString stringWithFormat:DL(@"browser.page_load_code"),(long)error.code]}];
    [self finish:nil filename:nil error:issue];
}
-(void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {[self reportLoadFailure:error];}
-(void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {[self reportLoadFailure:error];}
-(void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {[self fail:@"browser.page_process"];}
@end
