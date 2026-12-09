#import "WorkbenchStatus.m"
int main(void){
    @autoreleasepool {
        WBStatusLayout small=WBStatusDiskLayout(382/WBStatusScale,558/WBStatusScale,8);
        WBStatusLayout tall=WBStatusDiskLayout(750/WBStatusScale,558/WBStatusScale,8);
        WBStatusLayout many=WBStatusDiskLayout(382/WBStatusScale,558/WBStatusScale,20);
        if(WBStatusScale!=1.2 || small.columns<2 || small.columns*small.rows<8 ||
           tall.columns!=1 || tall.stride!=33 || many.stride<17 ||
           153+small.rows*small.stride>382/WBStatusScale ||
           153+many.rows*many.stride>382/WBStatusScale ||
           chdir("/")!=0 || WBStatusFraction(250,500)!=.5 || !isnan(WBStatusFraction(7,0)) ||
           WBStatusFraction(140,100)!=1 ||
           WBStatusOccupiedFraction(75,100)!=.25 || WBStatusOccupiedFraction(100,100)!=0 ||
           WBStatusOccupiedFraction(0,100)!=1 || !isnan(WBStatusOccupiedFraction(0,0)))return 1;
        NSArray *mounts=WBStatusMounts();
        NSDictionary *root=[mounts firstObject];
        if(![root[@"path"] isEqual:@"/"] || [root[@"total"] unsignedLongLongValue]==0 ||
           [root[@"total"] unsignedLongLongValue]<[root[@"bytes"] unsignedLongLongValue])return 2;
        puts("PASS: +20% layout, compact columns and fit bounds, disk-only used/free fractions, system capacity.");
    }
    return 0;
}
