// Transfer progress: logical metadata totals, plus bytes actually written to staging.
typedef struct {
    unsigned long long bytes, files;
    BOOL known;
} WBTransferSize;

typedef struct {
    unsigned long long written, planned, filesDone, filesStaged, filesTotal;
    NSUInteger done, total, succeeded, skipped, failed;
    BOOL counting, known, finalizing, moving;
} WBTransferProgress;

static BOOL wbAddTransferAmount(unsigned long long *total,unsigned long long amount) {
    if(ULLONG_MAX-*total<amount)return NO;
    *total+=amount;
    return YES;
}

@interface WBSegmentedProgress : NSView
@property double fraction;
-(void)updateFraction:(double)value description:(NSString *)info;
@end
@implementation WBSegmentedProgress
-(instancetype)initWithFrame:(NSRect)frame {
    if((self=[super initWithFrame:frame])) {
        _fraction=-1;
        [self setAccessibilityElement:YES];
        [self setAccessibilityRole:NSAccessibilityProgressIndicatorRole];
        [self setAccessibilityMinValue:@0];
        [self setAccessibilityMaxValue:@100];
    }
    return self;
}
-(void)updateFraction:(double)value description:(NSString *)info {
    self.fraction=value;
    [self setAccessibilityValue:value<0?nil:@(value*100)];
    [self setAccessibilityValueDescription:info];
    self.needsDisplay=YES;
}
-(void)drawRect:(NSRect)dirty {
    CGFloat width=NSWidth(self.bounds);
    if(width<2)return;
    const CGFloat gap=2;
    NSInteger segments=MAX(1,MIN(26,(NSInteger)(width/9)));
    CGFloat span=(width+gap)/segments;
    NSColor *track=[NSColor.secondaryLabelColor colorWithAlphaComponent:.24];
    NSColor *fill=NSColor.controlAccentColor;
    for(NSInteger n=0;n<segments;n++){
        NSRect rect=NSMakeRect(floor(n*span),0,floor((n+1)*span)-floor(n*span)-gap,NSHeight(self.bounds));
        [track setFill]; NSRectFill(rect);
        CGFloat value=self.fraction*segments-n;
        if(value>0){
            rect.size.width= floor(rect.size.width*MIN(1,value));
            [fill setFill]; NSRectFill(rect);
        }
    }
}
@end

static double wbTransferFraction(WBTransferProgress p) {
    if(!p.total || p.counting)return -1;
    if(p.moving || (p.known && !p.planned))
        return (double)p.succeeded/p.total;
    if(!p.known)return -1;
    // 100% is reserved for a fully published job, not just writes to the hidden staging folder.
    if(p.written>=p.planned && p.succeeded!=p.total)return .99;
    return MIN(1,(double)p.written/(double)p.planned);
}

static NSString *wbTransferSummary(WBTransferProgress p,BOOL cancelled,BOOL discarded) {
    NSMutableString *summary;
    if(p.moving) {
        summary=[NSMutableString stringWithFormat:@"%@: %lu",
            cancelled?DL(@"ui.cancelled_completed"):DL(@"ui.moved"),(unsigned long)p.succeeded];
    } else {
        summary=[NSMutableString stringWithFormat:cancelled?DL(@"ui.transfer_cancelled_files"):DL(@"ui.transfer_copied_files"),[NSString stringWithFormat:@"%llu",p.filesDone]];
        if(!p.filesDone && p.succeeded)
            [summary appendFormat:DL(@"ui.transfer_completed_items"),(unsigned long)p.succeeded];
    }
    if(p.skipped)[summary appendFormat:DL(@"ui.skipped_lu"),(unsigned long)p.skipped];
    if(p.failed)[summary appendFormat:DL(@"ui.errors_lu"),(unsigned long)p.failed];
    if(discarded)[summary appendFormat:@" · %@",DL(@"ui.transfer_incomplete_discarded")];
    return summary;
}
