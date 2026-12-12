#pragma once
#import <Foundation/Foundation.h>
#import "LocaleCatalog.h"

static NSString *const DLLanguageKey=@"DrawerLandLanguage";
static NSString *const DLImportsKey=@"DrawerLandImportedLanguages";
static const NSUInteger DLCatalogLimit=384*1024;
static NSDictionary *DLActivePack;
static NSString *DLActiveID;

static NSDictionary *DLImports(NSUserDefaults *d) {
    return [d dictionaryForKey:DLImportsKey] ?: @{};
}
static NSDictionary *DLPack(NSString *identifier, NSUserDefaults *d) {
    if([identifier isEqualToString:@"pl"])return DLPolish();
    if([identifier hasPrefix:@"custom:"]) {
        NSDictionary *record=DLImports(d)[identifier];
        if([record isKindOfClass:NSDictionary.class] && [record[@"strings"] isKindOfClass:NSDictionary.class])return record[@"strings"];
    }
    return DLEnglish();
}
static void DLStart(NSString *override) {
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    DLActiveID=[override ?: [defaults stringForKey:DLLanguageKey] ?: @"en" copy];
    DLActivePack=DLPack(DLActiveID, defaults);
}
static NSString *DL(NSString *key) {
    NSString *s=DLActivePack[key];
    return [s isKindOfClass:NSString.class] ? s : (DLEnglish()[key] ?: key);
}
static NSArray *DLFormatTokens(NSString *s) {
    static NSRegularExpression *pattern;
    static dispatch_once_t once;dispatch_once(&once,^{pattern=[NSRegularExpression regularExpressionWithPattern:@"%(%|@|lu|ld|d)" options:0 error:NULL];});
    NSMutableArray *tokens=[NSMutableArray array];
    NSUInteger at=0;
    while(at<s.length) {
        NSRange pct=[s rangeOfString:@"%" options:0 range:NSMakeRange(at,s.length-at)];
        if(pct.location==NSNotFound)break;
        NSTextCheckingResult *match=[pattern firstMatchInString:s options:NSMatchingAnchored range:NSMakeRange(pct.location,s.length-pct.location)];
        if(!match)return nil;
        [tokens addObject:[s substringWithRange:match.range]];
        at=NSMaxRange(match.range);
    }
    return tokens;
}
static NSDictionary *DLDecode(NSData *data,NSString **problem) {
    if(!data.length || data.length>DLCatalogLimit) {
        if(problem)*problem=DL(@"locale.invalid_size");
        return nil;
    }
    NSJSONReadingOptions options=0;
    id doc=[NSJSONSerialization JSONObjectWithData:data options:options error:NULL];
    if(![doc isKindOfClass:NSDictionary.class]){
        if(problem)*problem=DL(@"locale.invalid_json");
        return nil;
    }
    id version=doc[@"schemaVersion"], strings=doc[@"strings"];
    if(![version isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)version)==CFBooleanGetTypeID() ||
       ![version isEqual:@1] || ![strings isKindOfClass:NSDictionary.class]){
        if(problem)*problem=DL(@"locale.invalid_schema");
        return nil;
    }
    NSDictionary *base=DLEnglish();
    NSMutableDictionary *clean=[NSMutableDictionary dictionary];
    for(NSString *key in [[strings allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
        NSString *original=base[key];
        if(!original){
            if(problem)*problem=[NSString stringWithFormat:DL(@"locale.unknown_key"),key];
            return nil;
        }
        id translated=strings[key];
        if(![translated isKindOfClass:NSString.class] || [translated length]>4096 ||
           [translated rangeOfString:[NSString stringWithCharacters:(const unichar[]){0} length:1]].location!=NSNotFound){
            if(problem)*problem=[NSString stringWithFormat:DL(@"locale.invalid_value"),key];
            return nil;
        }
        if(![[translated stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] length])continue;
        NSArray *expected=DLFormatTokens(original);
        if(expected.count && ![expected isEqualToArray:DLFormatTokens(translated)]){
            if(problem)*problem=[NSString stringWithFormat:DL(@"locale.invalid_tokens"),key];
            return nil;
        }
        clean[key]=translated;
    }
    if(!clean.count){
        if(problem)*problem=DL(@"locale.empty");
        return nil;
    }
    return [clean copy];
}
static NSData *DLExport(NSError **error) {
    return [NSJSONSerialization dataWithJSONObject:@{@"schemaVersion":@1,@"name":@"English",@"strings":DLEnglish()}
        options:NSJSONWritingPrettyPrinted|NSJSONWritingSortedKeys error:error];
}
static NSDictionary *DLReadFile(NSURL *url,NSString **problem) {
    NSNumber *regular=nil;
    [url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:NULL];
    NSError *error=nil;
    NSFileHandle *handle=regular.boolValue?[NSFileHandle fileHandleForReadingFromURL:url error:&error]:nil;
    if(!handle){if(problem)*problem=DL(@"locale.unreadable");return nil;}
    NSData *data=[handle readDataUpToLength:DLCatalogLimit+1 error:&error];
    [handle closeFile];
    if(error){if(problem)*problem=DL(@"locale.unreadable");return nil;}
    return DLDecode(data,problem);
}
static NSString *DLSavePack(NSString *name,NSDictionary *strings,NSUserDefaults *d,NSString **problem) {
    name=[name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableDictionary *all=[DLImports(d) mutableCopy];
    if(!name.length || name.length>60 || [name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound){
        if(problem)*problem=DL(@"locale.invalid_name");return nil;
    }
    if(all.count>=32){if(problem)*problem=DL(@"locale.too_many");return nil;}
    NSMutableArray *names=[NSMutableArray arrayWithArray:@[@"English",@"Polski",@"Polish"]];
    for(NSDictionary *record in all.allValues)if([record[@"name"] isKindOfClass:NSString.class])[names addObject:record[@"name"]];
    for(NSString *used in names)if([used caseInsensitiveCompare:name]==NSOrderedSame){
        if(problem)*problem=DL(@"locale.duplicate_name");return nil;
    }
    NSString *identifier=[@"custom:" stringByAppendingString:NSUUID.UUID.UUIDString];
    all[identifier]=@{@"name":name,@"strings":strings};
    [d setObject:all forKey:DLImportsKey];
    return identifier;
}

