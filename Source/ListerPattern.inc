// File-name pattern matching. All matching is read-only and local to the lister.
typedef BOOL (^WBPatternMatch)(NSDictionary *entry);

static NSArray<NSString *> *wbPatternUnits(NSString *value) {
    NSMutableArray *parts=[NSMutableArray array];
    [value enumerateSubstringsInRange:NSMakeRange(0,value.length)
        options:NSStringEnumerationByComposedCharacterSequences
        usingBlock:^(NSString *part,NSRange range,NSRange enclosing,BOOL *stop){
            [parts addObject:part];
        }];
    return parts;
}
static NSString *wbPatternFold(NSString *value) {
    NSStringCompareOptions options=NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch;
    return [value stringByFoldingWithOptions:options locale:[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]];
}
static NSString *wbPatternPathKey(NSDictionary *entry) {
    NSURL *url=entry[@"url"];
    return url.isFileURL?url.path:url.absoluteString;
}
static WBPatternMatch wbPatternMatcher(NSString *query) {
    if(!query.length || query.length>256)return nil;
    // Keep literal internal whitespace and use the extension shorthand only
    // for a simple dot-led suffix; .pdf is not a match for foo.pdf.tmp.
    BOOL wildcard=[query rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"*#"]].location!=NSNotFound;
    if(!wildcard){
        NSString *needle=wbPatternFold(query);
        BOOL suffix=query.length>1 && [query hasPrefix:@"."] &&
            [query rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location==NSNotFound;
        return ^BOOL(NSDictionary *entry){
            if(entry[@"volume"] || ![entry[@"name"] length])return NO;
            NSString *name=wbPatternFold(entry[@"name"]);
            return suffix ? (![entry[@"folder"] boolValue] && [name hasSuffix:needle]) :
                [name rangeOfString:needle options:NSLiteralSearch].location!=NSNotFound;
        };
    }
    // Preserve original grapheme boundaries even if case folding expands a
    // character. '#' matches one visible character, not one UTF-16 code unit.
    NSArray<NSString *> *tokens=wbPatternUnits(query);
    NSMutableArray *folded=[NSMutableArray arrayWithCapacity:tokens.count];
    for(NSString *token in tokens)[folded addObject:wbPatternFold(token)];
    NSArray<NSString *> *literalTokens=[folded copy];
    return ^BOOL(NSDictionary *entry){
        if(entry[@"volume"] || ![entry[@"name"] length])return NO;
        NSArray<NSString *> *parts=wbPatternUnits(entry[@"name"]);
        NSMutableArray *characters=[NSMutableArray arrayWithCapacity:parts.count];
        for(NSString *part in parts)[characters addObject:wbPatternFold(part)];
        NSUInteger i=0,j=0,star=NSNotFound,absorbed=0;
        while(i<characters.count){
            if(j<tokens.count && [tokens[j] isEqualToString:@"*"]){star=j++; absorbed=i;continue;}
            if(j<tokens.count &&
               ([tokens[j] isEqualToString:@"#"] || [literalTokens[j] isEqualToString:characters[i]])){i++; j++;continue;}
            if(star==NSNotFound)return NO;
            j=star+1; i=++absorbed;
        }
        while(j<tokens.count && [tokens[j] isEqualToString:@"*"])j++;
        return j==tokens.count;
    };
}

