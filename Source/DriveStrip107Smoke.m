#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define REQUIRE(x) do{if(!(x)){fprintf(stderr,"DriveStrip107Smoke: line %d: %s\n",__LINE__,#x);return 1;}}while(0)

@interface ToolbarDeskSpy : Desk
@property NSURL *navigatedTo;
@end
@implementation ToolbarDeskSpy
-(void)navigate:(NSURL *)url remember:(BOOL)remember completion:(void (^)(BOOL))completion {
    self.navigatedTo=url;
    if(completion)completion(YES);
}
@end

int main(void){
@autoreleasepool {
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory]; DLStart(@"pl");
    WBWindow *window=[[WBWindow alloc] initWithContentRect:NSMakeRect(0,0,1240,670)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    ToolbarDeskSpy *d=[ToolbarDeskSpy new]; d.window=window; d.smoke=YES;
    [d buildIn:window.contentView frame:NSMakeRect(0,0,360,470)];
    [window orderFront:nil];
    NSMutableArray *shares=[NSMutableArray new];
    for(NSUInteger i=0;i<8;i++){
        NSString *title=[NSString stringWithFormat:@"Shared %lu",(unsigned long)i];
        [shares addObject:@{@"name":title,@"url":[NSURL fileURLWithPath:[@"/tmp/test-shares" stringByAppendingPathComponent:title] isDirectory:YES]}];
    }
    for(NSNumber *value in @[@360,@410,@500,@640,@720,@1000,@1240,@360]){
        d.pane.frame=NSMakeRect(0,0,value.doubleValue,470);
        [d updateDriveStrip:shares];
        NSRect strip=d.driveStrip.frame,bounds=d.driveStrip.contentView.bounds;
        REQUIRE(!d.driveStrip.hasHorizontalScroller && !d.driveStrip.hasVerticalScroller);
        REQUIRE(NSMinX(strip)>=NSMaxX(d.compareButton.frame) && NSMaxX(strip)<=NSWidth(d.pane.bounds));
        // The native clip view may align its document origin by a fraction of a point.
        REQUIRE(fabs(NSWidth(bounds)-NSWidth(d.driveStrip.documentView.frame))<=.5);
        NSUInteger count=0;
        for(WBDriveSpringButton *button in d.driveStrip.documentView.subviews){
            if(button.isHidden)continue;
            REQUIRE(NSContainsRect(bounds,button.frame) && NSWidth(button.frame)>40 && button.springURL);
            if(!d.driveOverflowButton.hidden)
                REQUIRE(NSMaxX(d.driveOverflowButton.frame)+1<=NSMinX(strip)+NSMinX(button.frame));
            if(button.tag<0)[button performClick:nil];
            count++;
        }
        REQUIRE(count+d.driveOverflowMenu.numberOfItems==shares.count+1);
        REQUIRE(d.driveOverflowButton.hidden==(d.driveOverflowMenu.numberOfItems==0));
        if(!d.driveOverflowButton.hidden){
            REQUIRE(NSContainsRect(strip,d.driveOverflowButton.frame));
            NSMenuItem *last=d.driveOverflowMenu.itemArray.lastObject;
            REQUIRE([last.title isEqual:shares.lastObject[@"name"]]);
            REQUIRE([NSApp sendAction:last.action to:last.target from:last]);
            REQUIRE([d.navigatedTo isEqual:shares.lastObject[@"url"]]);
        }
    }
    [d updateDriveStrip:@[]];
    REQUIRE(d.driveOverflowButton.hidden && !d.driveOverflowMenu);
    WBDriveSpringButton *solo=d.driveStrip.documentView.subviews.firstObject;
    REQUIRE(!solo.hidden && NSContainsRect(d.driveStrip.contentView.bounds,solo.frame) && NSWidth(solo.frame)>=23);
    [solo performClick:nil]; REQUIRE(isComputer(d.navigatedTo));
    [window orderOut:nil];
    puts("PASS: whole drive buttons, explicit overflow, all share targets accessible, no overlay scrollbar (360–1240 pt).");
    return 0;
}}
