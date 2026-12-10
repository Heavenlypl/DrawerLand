
static NSDictionary *wbCompareListings(NSArray *source,NSArray *target,BOOL showHidden) {
    NSMutableDictionary *a=[NSMutableDictionary dictionary],*b=[NSMutableDictionary dictionary];
    for(NSDictionary *e in source)if(showHidden || ![e[@"hidden"] boolValue])
        a[[e[@"name"] precomposedStringWithCanonicalMapping]]=e;
    for(NSDictionary *e in target)if(showHidden || ![e[@"hidden"] boolValue])
        b[[e[@"name"] precomposedStringWithCanonicalMapping]]=e;
    NSMutableArray *onlyA=[NSMutableArray array],*onlyB=[NSMutableArray array],*changed=[NSMutableArray array],*unknown=[NSMutableArray array];
    NSMutableSet *marks=[NSMutableSet set];
    for(NSString *key in a){
        NSDictionary *x=a[key],*y=b[key];
        if(!y){[onlyA addObject:x[@"name"]];continue;}
        BOOL xf=[x[@"folder"] boolValue],yf=[y[@"folder"] boolValue];
        BOOL xp=[x[@"package"] boolValue],yp=[y[@"package"] boolValue];
        BOOL sizeCheck=!xf && !yf && !xp && !yp;
        BOOL diff=xf!=yf || xp!=yp || (sizeCheck && x[@"size"] && y[@"size"] && ![x[@"size"] isEqual:y[@"size"]]) ||
                  (x[@"date"] && y[@"date"] && ![x[@"date"] isEqual:y[@"date"]]);
        if(diff){[changed addObject:y[@"name"]]; [marks addObject:key];}
        else if(!x[@"date"] || !y[@"date"] || (sizeCheck && (!x[@"size"] || !y[@"size"]))) [unknown addObject:y[@"name"]];
    }
    for(NSString *key in b)if(!a[key]){[onlyB addObject:b[key][@"name"]];[marks addObject:key];}
    for(NSMutableArray *group in @[onlyA,onlyB,changed,unknown]) [group sortUsingSelector:@selector(localizedStandardCompare:)];
    return @{@"compare.source_only":onlyA,@"compare.target_only":onlyB,@"compare.changed":changed,@"compare.unknown":unknown,@"marks":marks};
}

