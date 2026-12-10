#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define REQUIRE(x) do { if(!(x)) { fprintf(stderr,"SMBBrowserSmoke: line %d: %s\n",__LINE__,#x); return 1; } } while(0)

@interface WBSyntheticSMBService : NSNetService
@end
@implementation WBSyntheticSMBService
-(NSString *)hostName { return @"fixture-mac.local."; }
-(NSInteger)port { return 1445; }
@end

int main(void) {
@autoreleasepool {
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
    DLStart(@"pl");
    NSArray *rows=wbComputerNetworkRows(@[@{@"url":[NSURL fileURLWithPath:@"/"],@"name":@"Disk",@"volume":@YES}]);
    REQUIRE(rows.count==2 && isComputer(computerURL()));
    NSURL *network=rows.lastObject[@"url"];
    REQUIRE(wbIsNetworkBrowseURL(network) && !isComputer(network) && !network.isFileURL);
    REQUIRE([rows.lastObject[@"name"] isEqual:@"Sieć"] && !wbNeedsSizeScan(rows.lastObject));

    REQUIRE([wbCheckedSMBAddress(@" smb://fixtures.local/Share%20Name ").path isEqual:@"/Share Name"]);
    REQUIRE([wbCheckedSMBAddress(@"SMB://fixtures.local/Zamówienia").path isEqual:@"/Zamówienia"]);
    REQUIRE([wbCheckedSMBAddress(@"smb://[fd00::7]/Fixture").host isEqual:@"[fd00::7]"] ||
            [wbCheckedSMBAddress(@"smb://[fd00::7]/Fixture").host isEqual:@"fd00::7"]);
    for(NSString *bad in @[@"",@"smb:///private",@"file:///etc/hosts",@"https://fixture.local/share",
       @"smb://user@fixture.local",@"smb://user:password@fixture.local",@"smb://fixture.local:0/share",
       @"smb://fixture.local:65536/share",@"smb://fixture.local/a%00b",@"smb://fixture.local/x%5cY",
       @"smb://fixture.local/q?token=x",@"smb://fixture.local/q#look",@"smb://fixture%2fother.local/share",
       @"smb://fixture%0alocal/share"]) REQUIRE(!wbCheckedSMBAddress(bad));
    REQUIRE([wbSMBServiceAddress(@"fixtures.local.",445).absoluteString isEqual:@"smb://fixtures.local."]);
    REQUIRE([wbSMBServiceAddress(@"fixtures.local.",1445).absoluteString isEqual:@"smb://fixtures.local.:1445"]);
    REQUIRE(!wbSMBServiceAddress(@"not-local.example.org",445));

    WorkbenchApp *app=[WorkbenchApp new];
    WBWindow *window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,800,550) styleMask:NSWindowStyleMaskTitled
                       backing:NSBackingStoreBuffered defer:NO];
    app.window=window; app.desktop=window.contentView;
    Desk *desk=[Desk new]; desk.window=window; desk.smoke=YES;
    app.drawers=[NSMutableArray arrayWithObject:desk];
    [desk buildIn:app.desktop frame:NSMakeRect(0,0,560,450)];
    [desk navigate:computerURL() remember:NO completion:nil];
    REQUIRE(!desk.smbBrowser && !desk.smbServices);
    desk.loading=NO; desk.listingBusy=NO; // Computer is supplied by the fixture.
    [desk acceptRows:rows];
    NSUInteger hit=[desk.items indexOfObject:rows.lastObject];
    REQUIRE(hit!=NSNotFound);
    [desk openRow:hit];
    REQUIRE(wbIsNetworkBrowseURL(desk.directory) && desk.items.count==1 && !desk.smbBrowser);
    REQUIRE([desk.caption.stringValue isEqual:@"Sieć"] && desk.upButton.isEnabled);
    REQUIRE([desk.status.stringValue isEqual:DL(@"smb.none_found")]);
    REQUIRE(desk.items.firstObject[@"networkManual"] && !desk.selectedFileURLs.count);
    REQUIRE([app listerSessionSnapshot].count==1 &&
            [[app listerSessionSnapshot].firstObject[@"computer"] boolValue]);

    NSNetServiceBrowser *fakeBrowser=[NSNetServiceBrowser new]; // never opened
    desk.smbBrowser=fakeBrowser;
    NSNetService *first=[[NSNetService alloc] initWithDomain:@"local." type:@"_smb._tcp." name:@"Zed & #"];
    NSNetService *second=[[NSNetService alloc] initWithDomain:@"local." type:@"_smb._tcp." name:@"Alpha"];
    NSNetService *ignored=[[NSNetService alloc] initWithDomain:@"local." type:@"_http._tcp." name:@"Ignore"];
    [desk netServiceBrowser:fakeBrowser didFindService:first moreComing:YES];
    [desk netServiceBrowser:fakeBrowser didFindService:second moreComing:YES];
    [desk netServiceBrowser:fakeBrowser didFindService:ignored moreComing:NO];
    REQUIRE(desk.items.count==3 && desk.items.firstObject[@"networkManual"]);
    REQUIRE([desk.items[1][@"name"] isEqual:@"Alpha"] && [desk.items[2][@"name"] isEqual:@"Zed & #"]);
    [desk netServiceBrowser:fakeBrowser didFindService:first moreComing:NO];
    REQUIRE(desk.items.count==3);
    [desk tableView:desk.table didClickTableColumn:[desk.table tableColumnWithIdentifier:@"name"]];
    [desk tableView:desk.table didClickTableColumn:[desk.table tableColumnWithIdentifier:@"name"]];
    REQUIRE(desk.items.firstObject[@"networkManual"] && [desk.items[1][@"name"] isEqual:@"Zed & #"]);
    [desk netServiceBrowser:fakeBrowser didRemoveService:first moreComing:NO];
    REQUIRE(desk.items.count==2 && [desk.items[1][@"name"] isEqual:@"Alpha"]);
    REQUIRE(!desk.testOpened);
    [desk netServiceBrowser:fakeBrowser didNotSearch:@{NSNetServicesErrorCode:@(-65570)}];
    REQUIRE(!desk.smbBrowser && [desk.status.stringValue isEqual:DL(@"smb.browse_failed")] &&
            [desk.status.toolTip containsString:@"-65570"]);
    [desk netServiceBrowser:fakeBrowser didFindService:first moreComing:NO];
    REQUIRE(desk.items.count==2);

    desk.pathView.stringValue=@"smb://someone:password@fixtures.local/share";
    [desk submitPath:nil];
    REQUIRE(!desk.testOpened && [desk.status.stringValue isEqual:DL(@"smb.invalid_address")]);
    desk.pathView.stringValue=@"smb://fixtures.local/Fixture";
    [desk submitPath:nil];
    REQUIRE([desk.testOpened.absoluteString isEqual:@"smb://fixtures.local/Fixture"]);
    REQUIRE(!desk.pathView.stringValue.length && !desk.copyablePath);

    WBSyntheticSMBService *fakeResolver=[[WBSyntheticSMBService alloc] initWithDomain:@"local." type:@"_smb._tcp." name:@"Fixture"];
    desk.smbResolving=fakeResolver;
    [desk netServiceDidResolveAddress:fakeResolver];
    REQUIRE(!desk.smbResolving && [desk.testOpened.absoluteString isEqual:@"smb://fixture-mac.local.:1445"]);
    [desk goUp:nil];
    REQUIRE(isComputer(desk.directory) && !desk.smbBrowser && !desk.smbServices);
    [desk goBack:nil];
    REQUIRE(wbIsNetworkBrowseURL(desk.directory) && desk.items.count==1);
    [desk close:nil];
    REQUIRE(!desk.smbServices && !desk.smbBrowser && !desk.smbResolving);
    DLStart(@"en");
    REQUIRE([wbComputerNetworkRows(@[]).firstObject[@"name"] isEqual:@"Network"]);
    puts("PASS: virtual Network, manual SMB safety, Bonjour row dedup/removal/error, explicit Finder handoff, navigate up/back and lifecycle; no live LAN traffic.");
    return 0;
}}
