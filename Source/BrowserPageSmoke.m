#import <AppKit/AppKit.h>
static NSString *DL(NSString *key){return key;}
#import "BrowserPageTypes.inc"
#define CHECK(v,msg) do{if(!(v)){fprintf(stderr,"%s\n",msg);return 1;}}while(0)
int main(int argc,char **argv){
    @autoreleasepool {
        CHECK(wbBrowserPublicURL([NSURL URLWithString:@"https://example.com:443/p?q=1"]),"ordinary HTTPS");
        CHECK(wbBrowserPublicURL([NSURL URLWithString:@"http://example.com:80/"]),"ordinary HTTP");
        for(NSString *url in @[@"file:///etc/hosts",@"https://localhost/",@"https://router.local/",
            @"http://169.254.169.254/metadata",@"https://127.0.0.1",@"http://0x7f000001/",
            @"http://[::1]/",@"https://foo.internal/",@"https://example.com:8888/",
            @"https://alice:secret@example.com/",@"https://example..com/"]){
            if(wbBrowserPublicURL([NSURL URLWithString:url])){
                NSLog(@"Unexpectedly admitted %@",url);return 1;
            }
        }
        struct sockaddr_in ip={.sin_family=AF_INET};
        for(NSString *s in @[@"10.0.0.1",@"192.168.10.1",@"192.0.2.1",@"198.18.0.1",@"100.115.92.1",@"127.0.0.1",@"169.254.169.254",@"240.0.0.2"]){
            inet_pton(AF_INET,s.UTF8String,&ip.sin_addr); CHECK(!wbBrowserGlobalAddr((const struct sockaddr *)&ip),"local IPv4 admitted");
        }
        inet_pton(AF_INET,"1.1.1.1",&ip.sin_addr); CHECK(wbBrowserGlobalAddr((const struct sockaddr *)&ip),"public IPv4 rejected");
        CHECK(wbBrowserLoginURL([NSURL URLWithString:@"https://www.facebook.com/login/?next=x"]),"facebook login route");
        CHECK(!wbBrowserLoginURL([NSURL URLWithString:@"https://example.com/how-to-login"]),"ordinary article");
        CHECK([wbBrowserArchiveName(@"../../doc: outside",nil) isEqualToString:@"doc  outside.webarchive"],"unsafe page name");
        [NSApplication sharedApplication];
        NSPasteboard *p=[NSPasteboard pasteboardWithUniqueName];
        [p setString:@"https://example.com/" forType:NSPasteboardTypeString];
        CHECK(wbBrowserPageURL(p)==nil,"plain text must not be a page drag");
        [p clearContents]; [p setString:@"https://example.com/" forType:NSPasteboardTypeURL];
        CHECK([wbBrowserPageURL(p).host isEqualToString:@"example.com"],"browser URL representation");
        [[WBWebArchiveCapture new] capture:[NSURL URLWithString:@"https://foo.local/"] completion:^(NSData *data,NSString *filename,NSError *error){
            if(data || filename || ![error.localizedDescription isEqualToString:@"browser.page_public_only"])exit(6);
        }];
        if(argc>1){
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,32*NSEC_PER_SEC),dispatch_get_main_queue(),^{exit(4);});
            [[WBWebArchiveCapture new] capture:[NSURL URLWithString:@(argv[1])] completion:^(NSData *data,NSString *filename,NSError *error){
                if(error){ NSLog(@"Archive callback error: %@ (%ld)",error.localizedDescription,(long)error.code);exit(2); }
                NSDictionary *plist=[NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
                NSDictionary *main=plist[@"WebMainResource"];
                NSData *doc=main[@"WebResourceData"];
                if(!doc.length || ![filename hasSuffix:@".webarchive"]){NSLog(@"Invalid Web Archive bytes");exit(3);}
                NSLog(@"Archive validated: %@, %lu bytes",filename,(unsigned long)data.length);exit(0);
            }];
            [NSApp run];
        }
        NSLog(@"Browser archive URL, public address, file naming and pasteboard smoke passed.");
        return 0;
    }
}
