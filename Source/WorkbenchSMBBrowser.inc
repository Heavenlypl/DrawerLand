// Virtual Computer → Network. Bonjour advertises SMB servers, not share names.
static NSURL *wbNetworkBrowseURL(void) {
    return [NSURL URLWithString:@"workbench://network/smb"];
}
static BOOL wbIsNetworkBrowseURL(NSURL *url) {
    return [url.absoluteString isEqualToString:wbNetworkBrowseURL().absoluteString];
}
static NSURL *wbSMBManualRowURL(void) {
    return [NSURL URLWithString:@"workbench://network/address"];
}
static NSURL *wbSMBServiceRowURL(NSNetService *service) {
    NSString *type=[service.type.lowercaseString stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"."]];
    NSString *domain=[service.domain.lowercaseString stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"."]];
    if(!service.name.length || [service.name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound ||
       ![type isEqualToString:@"_smb._tcp"] || ![domain isEqualToString:@"local"])return nil;
    NSURLComponents *parts=[NSURLComponents componentsWithString:@"workbench://network/server"];
    parts.queryItems=@[[NSURLQueryItem queryItemWithName:@"name" value:service.name]];
    return parts.URL;
}
static NSArray<NSDictionary *> *wbComputerNetworkRows(NSArray<NSDictionary *> *volumes) {
    return [volumes arrayByAddingObject:@{@"name":DL(@"net.network"),@"url":wbNetworkBrowseURL(),@"folder":@YES,@"networkBrowse":@YES}];
}
static NSString *wbNetworkGlyph(NSDictionary *entry) {
    if(entry[@"networkBrowse"])return @"network";
    if(entry[@"networkServer"])return @"server.rack";
    if(entry[@"networkManual"])return @"link";
    return nil;
}
static NSURL *wbCheckedSMBAddress(NSString *text) {
    // An address only. Authentication belongs to Finder; do not retain credentials,
    // pass through other schemes, query/fragment parameters, or allow encoded controls.
    NSString *clean=[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if(!clean.length || clean.length>4096 || [clean rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)return nil;
    NSURLComponents *parts=[NSURLComponents componentsWithString:clean];
    NSString *host=parts.host;
    if(![parts.scheme.lowercaseString isEqualToString:@"smb"] || !host.length ||
       parts.user!=nil || parts.password!=nil || parts.query!=nil || parts.fragment!=nil ||
       (parts.port && (parts.port.integerValue<1 || parts.port.integerValue>65535)))return nil;
    NSMutableCharacterSet *unsafe=[NSCharacterSet.controlCharacterSet mutableCopy];
    [unsafe formUnionWithCharacterSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    [unsafe addCharactersInString:@"/\\@?#"];
    if([host rangeOfCharacterFromSet:unsafe].location!=NSNotFound)return nil;
    if(parts.percentEncodedPath.length) {
        NSString *path=parts.path;
        if(!path || ![path hasPrefix:@"/"] || [path rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound ||
           [path containsString:@"\\"])return nil;
    }
    parts.scheme=@"smb";
    return parts.URL;
}
static NSURL *wbSMBServiceAddress(NSString *host, NSInteger port) {
    if(!host.length || port<1 || port>65535 ||
       !([host.lowercaseString hasSuffix:@".local."] || [host.lowercaseString hasSuffix:@".local"]))return nil;
    // DNS-SD returns fully qualified names, so keep its trailing dot and do not
    // accidentally search another DNS domain. The common SMB port is implicit.
    NSURLComponents *parts=[NSURLComponents new];
    parts.scheme=@"smb"; parts.host=host;
    if(port!=445)parts.port=@(port);
    return wbCheckedSMBAddress(parts.string);
}
static NSString *wbSMBErrorDetail(NSDictionary<NSString *,NSNumber *> *errorInfo) {
    NSNumber *code=errorInfo[NSNetServicesErrorCode];
    if(!code)return nil;
    return [NSString stringWithFormat:DL(@"smb.error_code"),code];
}
