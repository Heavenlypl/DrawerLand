#import "WorkbenchNetwork.inc"
static void run(NSTimeInterval seconds){
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}
static NSDictionary *runTest(NSURL *endpoint, BOOL cancelImmediately, NSString **why){
    __block BOOL done=NO;
    __block NSDictionary *summary=nil;
    __block NSString *failure=nil;
    WBNetworkTest *test=[[WBNetworkTest alloc] initWithBackend:endpoint];
    [test start:nil finish:^(NSDictionary *result,NSString *error){summary=result;failure=error;done=YES;}];
    if(cancelImmediately)[test cancel];
    for(int i=0;i<100 && !done;i++)run(.05);
    if(!done){[test cancel];return nil;}
    *why=failure;
    return summary;
}
int main(int argc,char **argv){
    @autoreleasepool {
        if(argc!=2)return 2;
        NSApplication.sharedApplication.activationPolicy=NSApplicationActivationPolicyAccessory;
        DLStart(@"en");
        if(!WBNetBackend(@"http://127.0.0.1:8080/",NO) ||
           WBNetBackend(@"http://127.0.0.1:8080/",YES) ||
           !WBNetBackend(@"https://example.test/a/backend",YES) ||
           WBNetBackend(@"https://user:pass@example.test/backend",YES) ||
           WBNetBackend(@"https://example.test/backend?account=x",YES) ||
           WBNetBackend(@"https://example.test:0/",NO) ||
           WBNetBackend(@"file:///tmp",NO) ||
           WBEthernetRate(IFM_ETHER|IFM_1000_T)!=1000 ||
           WBEthernetRate(IFM_ETHER|IFM_2500_T)!=2500 ||
           WBEthernetRate(IFM_ETHER|IFM_AUTO)!=0)return 3;
        NSArray *links=WBNetworkLinks();
        for(NSDictionary *link in links){
            if(![link[@"name"] length] || !link[@"link"] || !link[@"wifi"] || !link[@"rate"])return 4;
        }
        NSView *desktop=[[NSView alloc] initWithFrame:NSMakeRect(0,0,500,500)];
        WBNetworkStatusView *status=[[WBNetworkStatusView alloc] initWithFrame:NSMakeRect(20,50,232,126)];
        [desktop addSubview:status];
        NSButton *start=nil;
        for(NSView *view in status.subviews)if([view isKindOfClass:NSButton.class])start=(NSButton *)view;
        if(!start || [status hitTest:NSMakePoint(25,160)] || [status hitTest:NSMakePoint(30,60)]!=start)return 5;
        [start performClick:nil];run(.05);
        NSPanel *panel=nil;
        for(NSWindow *candidate in NSApp.windows)if([candidate isKindOfClass:NSPanel.class] && [candidate.title isEqual:DL(@"net.speedtest")])panel=(NSPanel *)candidate;
        if(!panel || !panel.isVisible)return 6;
        [panel close];
        NSString *base=@(argv[1]),*why=nil;
        NSDictionary *res=runTest(WBNetBackend([base stringByAppendingString:@"/backend/"],NO),NO,&why);
        if(!res || why || [res[@"ping"] doubleValue]<=0 || [res[@"download"] doubleValue]<=0 || [res[@"upload"] doubleValue]<=0){
            fprintf(stderr,"first test failed: %s\n",why.UTF8String ?: "(nil)");return 7;
        }
        printf("PASS: actual loopback ping %.2f ms, %.2f Mb/s down and %.2f Mb/s up\n",[res[@"ping"] doubleValue],[res[@"download"] doubleValue],[res[@"upload"] doubleValue]);
        res=runTest(WBNetBackend([base stringByAppendingString:@"/redirect/"],NO),NO,&why);
        if(res || ![why containsString:DL(@"net.redirect")])return 8;
        res=runTest(WBNetBackend([base stringByAppendingString:@"/cancel/"],NO),YES,&why);
        if(res || ![why isEqual:DL(@"ui.cancelled")])return 9;
        res=runTest(WBNetBackend([base stringByAppendingString:@"/wrong/"],NO),NO,&why);
        if(res || ![why containsString:DL(@"net.invalid_data")])return 10;
        DLStart(@"pl");
        if([DL(@"net.connected") isEqual:@"Connected"] || [DL(@"net.start") isEqual:@"Start Test"])return 11;
        printf("PASS: passive interface sample (%lu adapters), desktop click-through and native Speedtest button, EN/PL, URL validation, redirect refusal, immediate cancel, and bad-response reporting\n",(unsigned long)links.count);
    }
    return 0;
}
