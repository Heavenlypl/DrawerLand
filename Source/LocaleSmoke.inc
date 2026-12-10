static int DLRunLocaleSmoke(NSString *directory) {
    DLStart(@"en");
    if(![DL(@"ui.view") isEqualToString:@"View"])return 210;
    if(DLEnglish().count<180 || ![[NSSet setWithArray:DLEnglish().allKeys] isEqual:[NSSet setWithArray:DLPolish().allKeys]])return 211;
    NSString *issue=nil;
    NSData *en=DLExport(NULL);
    if(![DLDecode(en,&issue) isEqual:DLEnglish()] || issue)return 212;
    NSURL *url=[NSURL fileURLWithPath:[directory stringByAppendingPathComponent:@"English-template.json"]];
    if(![en writeToURL:url options:NSDataWritingAtomic error:NULL] || ![DLReadFile(url,&issue) isEqual:DLEnglish()])return 213;
    for(NSString *k in DLEnglish()){
        NSArray *expected=DLFormatTokens(DLEnglish()[k]);
        if(expected.count && ![expected isEqualToArray:DLFormatTokens(DLPolish()[k])])return 214;
    }
    DLStart(@"pl");
    if(![DL(@"ui.view") isEqualToString:@"Widok"])return 215;
    NSData *(^document)(NSDictionary *)=^NSData *(NSDictionary *values){
        return [NSJSONSerialization dataWithJSONObject:@{@"schemaVersion":@1,@"strings":values} options:0 error:NULL]; };
    NSDictionary *custom=DLDecode(document(@{@"ui.view":@"Ansicht", @"ui.edit":@"  "}),&issue);
    if(![custom isEqual:@{@"ui.view":@"Ansicht"}])return 216;
    NSString *suite=[@"local.filelister.community.localesmoketest." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *d=[[NSUserDefaults alloc] initWithSuiteName:suite];
    NSString *id1=DLSavePack(@" Deutsch ",custom,d,&issue);
    if(!id1 || DLSavePack(@"deutsch",custom,d,&issue)!=nil || DLImports(d).count!=1)return 217;
    if(![DLPack(id1,d) isEqual:custom] || ![DLImports(d)[id1][@"name"] isEqual:@"Deutsch"])return 218;
    DLActivePack=DLPack(id1,d);
    if(![DL(@"ui.view") isEqual:@"Ansicht"] || ![DL(@"ui.edit") isEqual:@"Edit"])return 219;
    NSString *fmt=nil;
    for(NSString *k in DLEnglish())if([DLEnglish()[k] isEqual:@"Selected drives: %lu"]){fmt=k;break;}
    if(!fmt || DLDecode(document(@{fmt:@"Bad %@"}),&issue) || DLDecode(document(@{fmt:@"Bad %lu %n"}),&issue) ||
       DLDecode(document(@{@"invalid.key":@"x"}),&issue) ||
       DLDecode([@"malformed" dataUsingEncoding:NSUTF8StringEncoding],&issue) ||
       DLDecode([NSMutableData dataWithLength:DLCatalogLimit+1],&issue))return 220;
    if(DLImports(d).count!=1 || ![DL(@"ui.view") isEqual:@"Ansicht"])return 221;
    [d removePersistentDomainForName:suite];
    puts("OK: English/Polish, export/readback, named import, fallback, malformed inputs, placeholder checks");
    return 0;
}

