#import <AppKit/AppKit.h>
#import "LocaleEngine.h"
#import <SystemConfiguration/SystemConfiguration.h>
#import <CoreWLAN/CoreWLAN.h>
#import <arpa/inet.h>
#import <dlfcn.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <net/if_media.h>
#import <sys/ioctl.h>
#import <sys/sockio.h>

typedef NS_ENUM(NSUInteger, WBLinkState) { WBLinkUnknown, WBLinkDown, WBLinkUp };

static double WBEthernetRate(int activeMedia) {
    // Match negotiated media, not the adapter's configured or rated maximum.
    if(IFM_TYPE(activeMedia)!=IFM_ETHER)return 0;
    struct ifmedia_description media[]=IFM_SUBTYPE_ETHERNET_DESCRIPTIONS;
    for(NSUInteger i=0;i<sizeof(media)/sizeof(media[0]);i++){
        if(IFM_SUBTYPE(activeMedia)!=media[i].ifmt_word)continue;
        NSString *name=[@(media[i].ifmt_string ?: "") lowercaseString];
        if([name hasPrefix:@"pciexpress-"])name=[name substringFromIndex:@"pciexpress-".length];
        NSScanner *s=[NSScanner scannerWithString:name];
        int value=0;
        if(![s scanInt:&value] || value<=0)return 0;
        if([s scanString:@"g" intoString:NULL])return value*1000.0;
        if([s scanString:@"base" intoString:NULL])return value;
        return 0;
    }
    return 0;
}

static NSArray<NSDictionary *> *WBNetworkLinks(void) {
    NSMutableDictionary *ip4=[NSMutableDictionary dictionary],*ip6=[NSMutableDictionary dictionary];
    NSMutableSet *running=[NSMutableSet set];
    struct ifaddrs *list=NULL;
    if(getifaddrs(&list)==0){
        for(const struct ifaddrs *it=list;it;it=it->ifa_next){
            if(!it->ifa_name || !(it->ifa_flags&IFF_UP) || (it->ifa_flags&IFF_LOOPBACK))continue;
            NSString *key=@(it->ifa_name);
            if(it->ifa_flags&IFF_RUNNING)[running addObject:key];
            if(!it->ifa_addr)continue;
            char text[INET6_ADDRSTRLEN];
            int family=it->ifa_addr->sa_family;
            if(family==AF_INET){
                struct in_addr a=((const struct sockaddr_in *)it->ifa_addr)->sin_addr;
                if(a.s_addr && !ip4[key] && inet_ntop(family,&a,text,sizeof(text)))ip4[key]=@(text);
            }else if(family==AF_INET6){
                struct in6_addr a=((const struct sockaddr_in6 *)it->ifa_addr)->sin6_addr;
                if(IN6_IS_ADDR_UNSPECIFIED(&a) || !inet_ntop(family,&a,text,sizeof(text)))continue;
                if(!ip6[key] || ([ip6[key] hasPrefix:@"fe80:"] && !IN6_IS_ADDR_LINKLOCAL(&a)))ip6[key]=@(text);
            }
        }
        freeifaddrs(list);
    }
    NSMutableSet *primaries=[NSMutableSet set];
    for(NSString *version in @[@"IPv4",@"IPv6"]){
        NSString *path=[@"State:/Network/Global/" stringByAppendingString:version];
        NSDictionary *global=CFBridgingRelease(SCDynamicStoreCopyValue(NULL,(__bridge CFStringRef)path));
        if([global[@"PrimaryInterface"] isKindOfClass:NSString.class])[primaries addObject:global[@"PrimaryInterface"]];
    }
    static Class wifiClass;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        if(dlopen("/System/Library/Frameworks/CoreWLAN.framework/CoreWLAN",RTLD_LAZY|RTLD_LOCAL))
            wifiClass=NSClassFromString(@"CWWiFiClient");
    });
    CWWiFiClient *wifi=[wifiClass sharedWiFiClient];
    NSArray *interfaces=CFBridgingRelease(SCNetworkInterfaceCopyAll());
    int fd=socket(AF_INET,SOCK_DGRAM,0);
    NSMutableArray *out=[NSMutableArray array];
    for(id raw in interfaces){
        SCNetworkInterfaceRef item=(__bridge SCNetworkInterfaceRef)raw;
        NSString *name=(__bridge NSString *)SCNetworkInterfaceGetBSDName(item);
        CFStringRef type=SCNetworkInterfaceGetInterfaceType(item);
        if(!name.length || !type)continue;
        BOOL wireless=CFEqual(type,kSCNetworkInterfaceTypeIEEE80211);
        if(!wireless && !CFEqual(type,kSCNetworkInterfaceTypeEthernet))continue;
        WBLinkState state=WBLinkUnknown; double rate=0;
        if(wireless){
            CWInterface *iface=[wifi interfaceWithName:name];
            rate=iface.transmitRate;
            if(rate>0 && isfinite(rate))state=WBLinkUp;
            else {rate=0;if(iface && !iface.powerOn)state=WBLinkDown;}
        }
        struct ifmediareq media={0};
        strlcpy(media.ifm_name,name.UTF8String,sizeof(media.ifm_name));
        int mediaResult=-1;
        if(fd>=0){
#ifdef SIOCGIFXMEDIA
            mediaResult=ioctl(fd,SIOCGIFXMEDIA,&media);
#endif
            if(mediaResult!=0)mediaResult=ioctl(fd,SIOCGIFMEDIA,&media);
        }
        if(mediaResult!=0)media.ifm_status=0;
        if(state==WBLinkUnknown && (media.ifm_status&IFM_AVALID))
            state=(media.ifm_status&IFM_ACTIVE)?WBLinkUp:WBLinkDown;
        if(state==WBLinkUnknown && [running containsObject:name] && (ip4[name] || ip6[name]))state=WBLinkUp;
        if(!wireless && state==WBLinkUp && (media.ifm_status&IFM_AVALID) && (media.ifm_status&IFM_ACTIVE))
            rate=WBEthernetRate(media.ifm_active);
        NSString *v4=state!=WBLinkDown?(ip4[name] ?: @""):@"";
        NSString *v6=state!=WBLinkDown?(ip6[name] ?: @""):@"";
        BOOL primary=[primaries containsObject:name] && state==WBLinkUp;
        NSInteger priority=primary?4:state==WBLinkUp?(v4.length||v6.length?3:2):state==WBLinkDown?1:0;
        [out addObject:@{@"name":name,@"wifi":@(wireless),@"link":@(state),@"rate":@(rate),
                        @"ipv4":v4,@"ipv6":v6,@"primary":@(primary),@"priority":@(priority)}];
    }
    if(fd>=0)close(fd);
    [out sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b) {
        NSComparisonResult p=[b[@"priority"] compare:a[@"priority"]];
        return p!=NSOrderedSame?p:[a[@"name"] compare:b[@"name"] options:NSNumericSearch];
    }];
    return out;
}

static const NSUInteger WBNetMiB=1048576, WBNetDownloadMiB=32, WBNetUploadMiB=4;
static NSURL *WBNetBackend(NSString *input, BOOL internet) {
    NSString *clean=[input stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if(clean.length>1024 || [clean rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)return nil;
    NSURLComponents *c=[NSURLComponents componentsWithString:clean];
    NSString *scheme=c.scheme.lowercaseString;
    if(!c.host.length || c.user!=nil || c.password!=nil || c.query!=nil || c.fragment!=nil ||
       (c.port && (c.port.longLongValue<=0 || c.port.longLongValue>65535)))return nil;
    if(![scheme isEqual:@"https"] && (internet || ![scheme isEqual:@"http"]))return nil;
    if(!c.path.length)c.path=@"/";
    else if(![c.path hasSuffix:@"/"])c.path=[c.path stringByAppendingString:@"/"];
    c.scheme=scheme;
    return c.URL.standardizedURL;
}
typedef NS_ENUM(NSUInteger, WBNetPhase) { WBNetPing, WBNetDownload, WBNetUpload };
typedef void (^WBNetProgress)(NSString *);
typedef void (^WBNetFinish)(NSDictionary *,NSString *);

@interface WBNetworkTest:NSObject <NSURLSessionDataDelegate>
-(instancetype)initWithBackend:(NSURL *)backend;
-(void)start:(WBNetProgress)progress finish:(WBNetFinish)finish;
-(void)cancel;
@end

@implementation WBNetworkTest {
    NSURL *_backend;
    NSURLSession *_session;
    NSURLSessionDataTask *_task;
    WBNetProgress _progress;
    WBNetFinish _finish;
    WBNetPhase _phase;
    NSMutableArray<NSNumber *> *_rtts;
    NSTimeInterval _t0,_elapsed;
    NSTimer *_deadline;
    uint64_t _received;
    double _down,_up;
}
-(instancetype)initWithBackend:(NSURL *)backend {
    if((self=[super init]))_backend=backend;
    return self;
}
-(void)start:(WBNetProgress)progress finish:(WBNetFinish)finish {
    if(_session || !_backend || !finish)return;
    _progress=[progress copy];_finish=[finish copy];_phase=WBNetPing;_rtts=[NSMutableArray array];
    NSDate *now=NSDate.date;
    NSURLSessionConfiguration *config=NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.timeoutIntervalForRequest=12;config.timeoutIntervalForResource=35;
    config.URLCache=nil;config.HTTPCookieStorage=nil;config.URLCredentialStorage=nil;config.HTTPShouldSetCookies=NO;
    config.requestCachePolicy=NSURLRequestReloadIgnoringLocalCacheData;
    _session=[NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:NSOperationQueue.mainQueue];
    __weak WBNetworkTest *weakSelf=self;
    _deadline=[[NSTimer alloc] initWithFireDate:[now dateByAddingTimeInterval:50] interval:0 repeats:NO block:^(NSTimer *timer){
        [weakSelf fail:DL(@"net.deadline")];
    }];
    [NSRunLoop.mainRunLoop addTimer:_deadline forMode:NSRunLoopCommonModes];
    [self next];
}
-(void)finishWith:(NSDictionary *)result error:(NSString *)error {
    if(!_finish)return;
    WBNetFinish callback=_finish;
    _finish=nil;_progress=nil;
    [_deadline invalidate];_deadline=nil;
    [_session invalidateAndCancel];_session=nil;_task=nil;
    callback(result,error);
}
-(void)fail:(NSString *)error {
    NSString *phase=DL(_phase==WBNetPing?@"net.ping":_phase==WBNetDownload?@"net.download":@"net.upload");
    [self finishWith:nil error:[NSString stringWithFormat:DL(@"net.failed"),phase,error]];
}
-(void)cancel {[self finishWith:nil error:DL(@"ui.cancelled")];}
-(void)next {
    NSURL *url=[_backend URLByAppendingPathComponent:_phase==WBNetDownload?@"garbage.php":@"empty.php"];
    NSURLComponents *c=[NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:YES];
    NSMutableArray *params=[NSMutableArray arrayWithObject:[NSURLQueryItem queryItemWithName:@"r" value:NSUUID.UUID.UUIDString]];
    if(_phase==WBNetDownload)[params addObject:[NSURLQueryItem queryItemWithName:@"ckSize" value:[@(WBNetDownloadMiB) stringValue]]];
    c.queryItems=params;
    if(!c.URL){[self fail:DL(@"net.invalid_url")];return;}
    NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:c.URL];
    [request setValue:@"no-store" forHTTPHeaderField:@"Cache-Control"];
    [request setValue:@"identity" forHTTPHeaderField:@"Accept-Encoding"];
    if(_phase==WBNetUpload){
        NSMutableData *payload=[NSMutableData dataWithLength:WBNetUploadMiB*WBNetMiB];
        arc4random_buf(payload.mutableBytes,payload.length);
        request.HTTPMethod=@"POST";request.HTTPBody=payload;
        [request setValue:@"application/octet-stream" forHTTPHeaderField:@"Content-Type"];
    }
    if(_progress)_progress(DL(_phase==WBNetPing?@"net.ping":_phase==WBNetDownload?@"net.download":@"net.upload"));
    _received=0;_elapsed=0;
    _t0=NSProcessInfo.processInfo.systemUptime;
    _task=[_session dataTaskWithRequest:request];
    [_task resume];
}
-(void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response
       newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))completionHandler {
    completionHandler(nil);
    if(task==_task)[self fail:DL(@"net.redirect")];
}
-(void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    didReceiveChallenge:(NSURLAuthenticationChallenge *)challenge
    completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition,NSURLCredential *))completionHandler {
    if([challenge.protectionSpace.authenticationMethod isEqual:NSURLAuthenticationMethodServerTrust])
        completionHandler(NSURLSessionAuthChallengePerformDefaultHandling,nil);
    else completionHandler(NSURLSessionAuthChallengeRejectProtectionSpace,nil);
}
-(void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveResponse:(NSURLResponse *)response
        completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    if(task!=_task){completionHandler(NSURLSessionResponseCancel);return;}
    NSInteger status=[response isKindOfClass:NSHTTPURLResponse.class]?[(NSHTTPURLResponse *)response statusCode]:0;
    if(status!=200 && (_phase==WBNetDownload || status!=204)){
        completionHandler(NSURLSessionResponseCancel);
        [self fail:[NSString stringWithFormat:DL(@"net.http_error"),(long)status]];
        return;
    }
    NSString *encoding=[(NSHTTPURLResponse *)response valueForHTTPHeaderField:@"Content-Encoding"];
    if(_phase==WBNetDownload && ((encoding.length && ![encoding.lowercaseString isEqual:@"identity"]) ||
                                ![response.MIMEType.lowercaseString isEqual:@"application/octet-stream"] ||
                                response.expectedContentLength>(int64_t)(WBNetDownloadMiB*WBNetMiB))){
        completionHandler(NSURLSessionResponseCancel);[self fail:DL(@"net.invalid_data")];return;
    }
    if(_phase!=WBNetDownload && response.expectedContentLength>0){
        completionHandler(NSURLSessionResponseCancel);[self fail:DL(@"net.invalid_data")];return;
    }
    completionHandler(NSURLSessionResponseAllow);
}
-(void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    if(task!=_task)return;
    _received+=data.length;
    if(_received>(_phase==WBNetDownload?WBNetDownloadMiB*WBNetMiB:0))[self fail:DL(@"net.invalid_data")];
}
-(void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didFinishCollectingMetrics:(NSURLSessionTaskMetrics *)metrics {
    if(task!=_task)return;
    NSURLSessionTaskTransactionMetrics *m=metrics.transactionMetrics.lastObject;
    NSDate *start=m.requestStartDate, *end=_phase==WBNetPing?m.responseStartDate:m.responseEndDate;
    if(start && end && [end timeIntervalSinceDate:start]>0)_elapsed=[end timeIntervalSinceDate:start];
}
-(void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if(task!=_task)return;
    _task=nil;
    if(error){[self fail:error.localizedDescription];return;}
    NSTimeInterval seconds=_elapsed>0?_elapsed:MAX(.001,NSProcessInfo.processInfo.systemUptime-_t0);
    if(_phase==WBNetPing){
        [_rtts addObject:@(seconds*1000)];
        if(_rtts.count>=4)_phase=WBNetDownload;
    }else if(_phase==WBNetDownload){
        if(_received<WBNetMiB){[self fail:DL(@"net.invalid_data")];return;}
        _down=(double)_received*8e-6/seconds;_phase=WBNetUpload;
    }else{
        if(task.countOfBytesSent!=(int64_t)(WBNetUploadMiB*WBNetMiB)){[self fail:DL(@"net.invalid_data")];return;}
        _up=(double)task.countOfBytesSent*8e-6/seconds;
        NSArray *warm=[[_rtts subarrayWithRange:NSMakeRange(1,3)] sortedArrayUsingSelector:@selector(compare:)];
        [self finishWith:@{@"ping":warm[1],@"download":@(_down),@"upload":@(_up)} error:nil];
        return;
    }
    [self next];
}
@end

static NSTextField *WBNetLabel(NSString *value, CGFloat size, NSFontWeight weight) {
    NSTextField *label=[NSTextField labelWithString:value];
    label.font=[NSFont systemFontOfSize:size weight:weight];
    label.lineBreakMode=NSLineBreakByTruncatingTail;
    return label;
}
static NSString *WBLinkDescription(NSDictionary *row) {
    if(!row)return DL(@"net.unavailable");
    WBLinkState state=[row[@"link"] unsignedIntegerValue];
    NSString *status=DL(state==WBLinkUp?@"net.connected":state==WBLinkDown?@"net.disconnected":@"net.unavailable");
    NSString *name=row[@"name"];
    return [NSString stringWithFormat:@"%@ · %@",status,name];
}
static NSString *WBLinkValues(NSDictionary *row,BOOL includeAll) {
    if(!row || [row[@"link"] unsignedIntegerValue]!=WBLinkUp)return @"";
    NSString *v4=row[@"ipv4"],*v6=row[@"ipv6"];
    NSString *ip=v4.length?v4:v6;
    if(includeAll && v4.length && v6.length)ip=[NSString stringWithFormat:@"%@ / %@",v4,v6];
    double rate=[row[@"rate"] doubleValue];
    NSString *rateText=rate>0?[NSString stringWithFormat:DL(@"net.mbps_whole"),[NSString localizedStringWithFormat:@"%.0f",rate]]:DL(@"net.link_unavailable");
    return [NSString stringWithFormat:@"%@ · %@",ip.length?ip:DL(@"net.no_ip"),rateText];
}

static NSArray<NSDictionary *> *WBNetworkPresets(void) {
    // Selected entries from the LibreSpeed project's public server list.
    // These are static choices only; never fetch or check a server until Start.
    return @[
        @{@"id":@"poznan-inea",@"title":@"net.preset_poznan",@"url":@"https://speedtest.kamilszczepanski.com/"},
        @{@"id":@"prague-cesnet",@"title":@"net.preset_prague",@"url":@"https://speedtest.cesnet.cz/backend/"},
        @{@"id":@"frankfurt-clouvider",@"title":@"net.preset_frankfurt",@"url":@"https://fra.speedtest.clouvider.net/backend/"}
    ];
}
static NSString *const WBNetworkCustom=@"custom";

@interface WBNetworkPanelController:NSWindowController <NSWindowDelegate>
@end
@implementation WBNetworkPanelController {
    NSTextField *_endpointTitle,*_endpoint,*_site,*_info,*_results;
    NSPopUpButton *_server,*_scope;
    NSButton *_start,*_cancel;
    WBNetworkTest *_test;
}

-(instancetype)init {
    NSPanel *panel=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,505,402)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskUtilityWindow backing:NSBackingStoreBuffered defer:NO];
    if(!(self=[super initWithWindow:panel]))return nil;
    panel.title=DL(@"net.speedtest");panel.releasedWhenClosed=NO;panel.delegate=self;
    panel.floatingPanel=YES;panel.hidesOnDeactivate=YES;
    NSView *body=panel.contentView;
    NSTextField *intro=[NSTextField wrappingLabelWithString:DL(@"net.preset_intro")];
    intro.frame=NSMakeRect(20,337,465,43);[body addSubview:intro];
    _server=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(20,306,465,30) pullsDown:NO];
    [_server addItemWithTitle:DL(@"net.pick_server")];
    for(NSDictionary *preset in WBNetworkPresets()){
        [_server addItemWithTitle:DL(preset[@"title"])];
        _server.lastItem.representedObject=preset[@"id"];
    }
    [_server addItemWithTitle:DL(@"net.custom_server")];_server.lastItem.representedObject=WBNetworkCustom;
    _server.accessibilityLabel=DL(@"net.server");
    _server.target=self;_server.action=@selector(changeSelection:);[body addSubview:_server];

    _endpointTitle=WBNetLabel(DL(@"net.backend"),12,NSFontWeightSemibold);
    _endpointTitle.frame=NSMakeRect(20,279,465,20);[body addSubview:_endpointTitle];
    _endpoint=[[NSTextField alloc] initWithFrame:NSMakeRect(20,250,465,24)];
    _endpoint.placeholderString=@"https://…/backend/";
    _endpoint.stringValue=[NSUserDefaults.standardUserDefaults stringForKey:@"NetworkTestEndpoint"] ?: @"";
    _endpoint.accessibilityLabel=_endpointTitle.stringValue;[body addSubview:_endpoint];
    _scope=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(20,210,465,30) pullsDown:NO];
    [_scope addItemsWithTitles:@[DL(@"net.lan"),DL(@"net.internet")]];
    [_scope selectItemAtIndex:[NSUserDefaults.standardUserDefaults boolForKey:@"NetworkTestInternet"]?1:0];
    _scope.accessibilityLabel=DL(@"net.scope");
    _scope.target=self;_scope.action=@selector(changeSelection:);[body addSubview:_scope];

    _site=[NSTextField wrappingLabelWithString:@""];_site.selectable=YES;
    _site.frame=NSMakeRect(20,258,465,40);[body addSubview:_site];
    _info=[NSTextField wrappingLabelWithString:@""];
    _info.frame=NSMakeRect(20,125,465,76);_info.textColor=NSColor.secondaryLabelColor;[body addSubview:_info];
    _results=[NSTextField wrappingLabelWithString:@""];
    _results.frame=NSMakeRect(20,43,465,68);_results.font=[NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    _results.maximumNumberOfLines=4;[body addSubview:_results];
    _start=[NSButton buttonWithTitle:DL(@"net.start") target:self action:@selector(start:)];
    _start.frame=NSMakeRect(335,14,150,28);_start.bezelStyle=NSBezelStyleRounded;[body addSubview:_start];
    _cancel=[NSButton buttonWithTitle:DL(@"net.cancel") target:self action:@selector(stop:)];
    _cancel.frame=NSMakeRect(183,14,146,28);_cancel.bezelStyle=NSBezelStyleRounded;_cancel.enabled=NO;
    _cancel.keyEquivalent=@"\e";[body addSubview:_cancel];

    NSString *saved=[NSUserDefaults.standardUserDefaults stringForKey:@"NetworkTestPreset"];
    if(!saved && _endpoint.stringValue.length)saved=WBNetworkCustom;
    for(NSMenuItem *item in _server.itemArray)if([item.representedObject isEqual:saved]){[_server selectItem:item];break;}
    panel.initialFirstResponder=_server;
    [self changeSelection:nil];
    return self;
}
-(NSDictionary *)selectedPreset {
    NSString *key=_server.selectedItem.representedObject;
    for(NSDictionary *p in WBNetworkPresets())if([p[@"id"] isEqual:key])return p;
    return nil;
}
-(void)changeSelection:(id)sender {
    BOOL custom=[_server.selectedItem.representedObject isEqual:WBNetworkCustom];
    NSDictionary *preset=[self selectedPreset];
    _endpointTitle.hidden=_endpoint.hidden=_scope.hidden=!custom;
    _site.hidden=!preset;
    _site.stringValue=preset?[NSString stringWithFormat:DL(@"net.destination"),preset[@"url"]]:@"";
    _start.enabled=!_test && (custom || preset!=nil);
    _info.frame=NSMakeRect(20,custom?125:173,465,76);
    BOOL internet=preset!=nil || _scope.indexOfSelectedItem==1;
    NSString *note=preset?DL(@"net.third_party"):DL(internet?@"net.internet_note":@"net.lan_note");
    _info.stringValue=(custom || preset)?[NSString stringWithFormat:DL(@"net.usage"),
        (unsigned long)WBNetDownloadMiB,(unsigned long)WBNetUploadMiB,note]:DL(@"net.no_server");
    if(sender)_results.stringValue=@"";
}
-(void)start:(id)sender {
    if(_test)return;
    NSString *selected=_server.selectedItem.representedObject;
    if(!selected)return;
    BOOL custom=[selected isEqual:WBNetworkCustom];
    NSDictionary *preset=[self selectedPreset];
    if(!custom && !preset)return;
    BOOL internet=!custom || _scope.indexOfSelectedItem==1;
    NSURL *url=WBNetBackend(custom?_endpoint.stringValue:preset[@"url"],internet);
    if(!url){_results.stringValue=DL(internet?@"net.invalid_internet_url":@"net.invalid_url");return;}
    [NSUserDefaults.standardUserDefaults setObject:selected forKey:@"NetworkTestPreset"];
    if(custom){
        [NSUserDefaults.standardUserDefaults setObject:url.absoluteString forKey:@"NetworkTestEndpoint"];
        [NSUserDefaults.standardUserDefaults setBool:internet forKey:@"NetworkTestInternet"];
        _endpoint.stringValue=url.absoluteString;
    }
    _server.enabled=_scope.enabled=_endpoint.enabled=_start.enabled=NO;_cancel.enabled=YES;
    _test=[[WBNetworkTest alloc] initWithBackend:url];
    __weak WBNetworkPanelController *weakSelf=self;
    [_test start:^(NSString *progress){
        [weakSelf showProgress:progress];
    } finish:^(NSDictionary *result,NSString *error){
        [weakSelf showResult:result error:error];
    }];
}
-(void)showProgress:(NSString *)progress {
    _results.stringValue=[NSString stringWithFormat:DL(@"net.running"),progress];
}
-(void)showResult:(NSDictionary *)result error:(NSString *)error {
    _test=nil;
    _server.enabled=_scope.enabled=_endpoint.enabled=YES;_cancel.enabled=NO;
    [self changeSelection:nil];
    _results.stringValue=error ?: [NSString stringWithFormat:DL(@"net.results"),
        [NSString localizedStringWithFormat:@"%.1f",[result[@"ping"] doubleValue]],
        [NSString localizedStringWithFormat:@"%.1f",[result[@"download"] doubleValue]],
        [NSString localizedStringWithFormat:@"%.1f",[result[@"upload"] doubleValue]]];
}
-(void)stop:(id)sender {[_test cancel];}
-(void)windowWillClose:(NSNotification *)notification {[_test cancel];}
@end

@interface WBNetworkStatusView:NSView
@end
@implementation WBNetworkStatusView {
    NSTextField *_title,*_labels[2],*_connections[2],*_values[2];
    NSButton *_button;
    NSTimer *_timer;
    BOOL _sampling;
    WBNetworkPanelController *_panel;
}
-(instancetype)initWithFrame:(NSRect)f {
    if(!(self=[super initWithFrame:f]))return nil;
    self.autoresizingMask=NSViewMinXMargin|NSViewMinYMargin;
    _title=WBNetLabel(WBDesktopReadoutHeadingText(DL(@"net.network")),WBDesktopReadoutHeading,NSFontWeightSemibold);
    _title.alignment=NSTextAlignmentLeft; _title.textColor=wbThemeColor(WBThemeChartInk); [self addSubview:_title];
    for(NSUInteger i=0;i<2;i++){
        _labels[i]=WBNetLabel(WBDesktopReadoutHeadingText(DL(i?@"net.ethernet":@"net.wifi")),WBDesktopReadoutHeading,NSFontWeightSemibold);
        _connections[i]=WBNetLabel(@"",WBDesktopReadoutBody,NSFontWeightRegular);
        _values[i]=WBNetLabel(@"",WBDesktopReadoutBody,NSFontWeightRegular);
        for(NSTextField *field in @[_labels[i],_connections[i],_values[i]]) {
            field.alignment=NSTextAlignmentLeft; field.textColor=wbThemeColor(WBThemeChartInk); [self addSubview:field];
        }
    }
    _button=[NSButton buttonWithTitle:DL(@"net.speedtest") target:self action:@selector(openNetworkTest:)];
    _button.frame=NSMakeRect(0,0,145,27);_button.bezelStyle=NSBezelStyleRounded;
    _button.toolTip=DL(@"net.tip");
    [self addSubview:_button];
    [self updateLinks:@[]]; [self layout];
    return self;
}
-(void)layout {
    [super layout];
    CGFloat width=NSWidth(self.bounds),top=NSHeight(self.bounds);
    _title.frame=NSMakeRect(0,top-25,width,25);
    for(NSUInteger i=0;i<2;i++){
        CGFloat headerY=top-53-77*i;
        _labels[i].frame=NSMakeRect(0,headerY,width,25);
        _connections[i].frame=NSMakeRect(0,headerY-22,width,22);
        _values[i].frame=NSMakeRect(0,headerY-44,width,22);
    }
}
-(NSView *)hitTest:(NSPoint)point {
    // All passive readouts remain desktop click-through; only Speedtest receives clicks.
    NSView *hit=[super hitTest:point];
    return hit==_button?hit:nil;
}
-(void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [_timer invalidate];_timer=nil;
    if(!self.window)return;
    __weak WBNetworkStatusView *weakSelf=self;
    _timer=[NSTimer timerWithTimeInterval:6 repeats:YES block:^(NSTimer *timer){[weakSelf sampleLinks];}];
    _timer.tolerance=1;
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSDefaultRunLoopMode];
    [self sampleLinks];
}
-(void)dealloc{[_timer invalidate];}
-(void)sampleLinks {
    if(_sampling || !self.window || self.window.isMiniaturized || NSApp.isHidden)return;
    _sampling=YES;
    __weak WBNetworkStatusView *weakSelf=self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        NSArray *links=WBNetworkLinks();
        dispatch_async(dispatch_get_main_queue(),^{[weakSelf updateLinks:links];});
    });
}
-(void)updateLinks:(NSArray<NSDictionary *> *)links {
    _sampling=NO;
    for(NSUInteger i=0;i<2;i++){
        BOOL wifi=i==0;
        NSString *name=DL(wifi?@"net.wifi":@"net.ethernet");
        NSDictionary *link=nil;
        for(NSDictionary *candidate in links)if([candidate[@"wifi"] boolValue]==wifi){link=candidate;break;}
        NSString *row=WBLinkDescription(link);
        if([link[@"primary"] boolValue])row=[row stringByAppendingFormat:@" · %@",DL(@"net.primary")];
        _connections[i].stringValue=row;
        _values[i].stringValue=WBLinkValues(link,NO);
        NSString *accessible=WBLinkValues(link,YES);
        _values[i].accessibilityLabel=[NSString stringWithFormat:@"%@: %@",name,accessible];
        _labels[i].toolTip=_connections[i].toolTip=_values[i].toolTip=accessible.length?[NSString stringWithFormat:@"%@\n%@",row,accessible]:row;
    }
}
-(void)openNetworkTest:(id)sender {
    if(!_panel){_panel=[WBNetworkPanelController new];[_panel.window center];}
    [NSApp activateIgnoringOtherApps:YES];
    [_panel showWindow:sender];
    [_panel.window makeKeyAndOrderFront:sender];
}
@end
