static NSString *const wbDragSpringDelayKey=@"DragSpringDelay";
static NSArray<NSNumber *> *wbDragSpringDelays(void) { return @[@0.25,@0.5,@0.75,@1.0,@1.5,@2.0]; }
static NSTimeInterval wbDragSpringDelay(NSUserDefaults *defaults) {
    id saved=[defaults objectForKey:wbDragSpringDelayKey];
    return [wbDragSpringDelays() containsObject:saved ?: NSNull.null]?[saved doubleValue]:0.5;
}
static NSArray<NSURL *> *fileURLs(NSPasteboard *pb);
static BOOL wbDragAllowsFolder(NSArray<NSURL *> *files,NSURL *target) {
    if(!files.count || !target)return NO;
    if(!target.isFileURL)return YES; // The Mac icon opens the list of drives.
    NSString *destination=target.URLByStandardizingPath.path;
    for(NSURL *source in files) {
        NSString *path=source.URLByStandardizingPath.path;
        if([destination isEqualToString:path])return NO;
        NSString *prefix=[path hasSuffix:@"/"]?path:[path stringByAppendingString:@"/"];
        if(path.length && [destination hasPrefix:prefix])return NO;
    }
    return YES;
}

@interface WBDragSpring : NSObject
@property NSTimer *timer;
@property NSURL *target;
@property NSArray<NSURL *> *files;
@property NSInteger sequence;
@property BOOL hasSequence,opened;
@property NSPoint lastPoint,openPoint;
-(NSArray<NSURL *> *)filesForDrag:(id<NSDraggingInfo>)drag;
-(BOOL)holdsOpenAt:(id<NSDraggingInfo>)drag;
-(void)track:(id<NSDraggingInfo>)drag target:(NSURL *)target options:(NSTimeInterval)delay
      reveal:(BOOL (^)(NSURL *,NSPoint))reveal;
-(void)cancelPending;
-(void)reset;
@end
@implementation WBDragSpring
-(void)dealloc { [_timer invalidate]; }
-(void)cancelPending { [self.timer invalidate]; self.timer=nil; self.target=nil; }
-(void)reset {
    [self cancelPending]; self.opened=NO; self.hasSequence=NO; self.files=nil;
}
-(NSArray<NSURL *> *)filesForDrag:(id<NSDraggingInfo>)drag {
    if(!self.hasSequence || self.sequence!=drag.draggingSequenceNumber) {
        [self reset];
        self.hasSequence=YES; self.sequence=drag.draggingSequenceNumber;
        self.files=(drag.draggingSourceOperationMask&NSDragOperationCopy)?fileURLs(drag.draggingPasteboard):@[];
    }
    return self.files;
}
-(BOOL)holdsOpenAt:(id<NSDraggingInfo>)drag {
    NSPoint p=drag.draggingLocation;
    return self.opened && self.hasSequence && self.sequence==drag.draggingSequenceNumber &&
        hypot(p.x-self.openPoint.x,p.y-self.openPoint.y)<3;
}
-(void)track:(id<NSDraggingInfo>)drag target:(NSURL *)target options:(NSTimeInterval)delay
      reveal:(BOOL (^)(NSURL *,NSPoint))reveal {
    NSArray *files=[self filesForDrag:drag];
    self.lastPoint=drag.draggingLocation;
    if([self holdsOpenAt:drag])return;
    self.opened=NO;
    if(!wbDragAllowsFolder(files,target)){ [self cancelPending]; return; }
    if([self.target isEqual:target])return;
    [self cancelPending]; self.target=target;
    __weak WBDragSpring *weakSelf=self;
    self.timer=[NSTimer timerWithTimeInterval:delay repeats:NO block:^(NSTimer *timer){
        WBDragSpring *self=weakSelf;
        if(!self || self.timer!=timer)return;
        NSPoint point=self.lastPoint;
        [self cancelPending];
        // Arm the stationary-drop guard before navigation reloads the table.
        self.openPoint=point; self.opened=YES;
        if(!reveal(target,point))self.opened=NO;
    }];
    [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSRunLoopCommonModes];
    [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSEventTrackingRunLoopMode];
}
@end
