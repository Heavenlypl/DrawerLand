// Transfers are parallel by default. A worker joins the single opt-in queue only at a
// checkpoint, never by stopping its thread or discarding a partially copied file.
typedef NS_ENUM(NSUInteger, WBTransferQueueState) {
    WBTransferUnqueued,
    WBTransferYielding,
    WBTransferWaiting,
    WBTransferRunning,
    WBTransferWaitingDecision,
};

@interface WBTransferLane : NSObject
// Called on the main queue; order is the original job registration order.
@property(copy) void (^changed)(WBTransferQueueState state, NSUInteger position);
@property(readonly, getter=isQueued) BOOL queued;
-(void)start;
-(void)setQueued:(BOOL)queued;
-(void)checkpoint;
-(void)waitForDecision:(BOOL)waiting;
-(void)cancel;
-(void)finish;
@end

@interface WBTransferLane ()
@property BOOL registered, requested, implicitLeader, optedOut, atBoundary, blocked, cancelled;
@property WBTransferQueueState lastState;
@property NSUInteger lastPosition;
@end

// Protected by one condition. No filesystem / UI code while this lock is held.
static NSCondition *wbTransferLaneGate;
static NSMutableArray<WBTransferLane *> *wbTransferLanes;
static WBTransferLane *wbTransferLaneOwner;
static NSCondition *wbTransferQueueLock(void) {
    static dispatch_once_t once;
    dispatch_once(&once,^{
        wbTransferLaneGate=[NSCondition new];
        wbTransferLanes=[NSMutableArray array];
    });
    return wbTransferLaneGate;
}
static BOOL wbTransferLaneParticipates(WBTransferLane *lane) {
    return lane.requested || lane.implicitLeader;
}
static WBTransferLane *wbTransferQueueHead(void) {
    for(WBTransferLane *lane in wbTransferLanes)
        if(wbTransferLaneParticipates(lane) && !lane.blocked && !lane.cancelled)return lane;
    return nil;
}
static void wbTransferQueueNotify(void) {
    WBTransferLane *head=wbTransferQueueHead();
    NSUInteger waiting=0;
    for(WBTransferLane *lane in wbTransferLanes){
        WBTransferQueueState state=WBTransferUnqueued;
        NSUInteger position=0;
        if(lane.blocked && !lane.cancelled)state=WBTransferWaitingDecision;
        else if(wbTransferLaneParticipates(lane) && !lane.cancelled){
            if(wbTransferLaneOwner==lane && head==lane)state=WBTransferRunning;
            else if(!lane.atBoundary)state=WBTransferYielding;
            else state=WBTransferWaiting;
            if(lane!=wbTransferLaneOwner || head!=lane)position=++waiting;
        }
        if(state==lane.lastState && position==lane.lastPosition)continue;
        lane.lastState=state; lane.lastPosition=position;
        dispatch_async(dispatch_get_main_queue(),^{ if(lane.changed)lane.changed(state,position); });
    }
}
@implementation WBTransferLane
-(void)start {
    NSCondition *gate=wbTransferQueueLock(); [gate lock];
    if(!self.registered && !self.cancelled){self.registered=YES; [wbTransferLanes addObject:self];}
    [gate unlock];
}
-(BOOL)isQueued {
    NSCondition *gate=wbTransferQueueLock(); [gate lock];
    BOOL result=self.requested; [gate unlock]; return result;
}
-(void)setQueued:(BOOL)queued {
    NSCondition *gate=wbTransferQueueLock(); [gate lock];
    if(self.registered && !self.cancelled && self.requested!=queued){
        self.requested=queued;
        if(queued){
            // The first queued transfer waits behind the oldest still-running default
            // transfer started before it (e.g. queue B/C while leaving A untouched).
            // A transfer explicitly removed from queue must never become that leader.
            WBTransferLane *predecessor=nil;
            for(WBTransferLane *lane in wbTransferLanes){
                if(lane==self)break;
                if(lane.cancelled)continue;
                if(wbTransferLaneParticipates(lane)){predecessor=nil; break;}
                if(!predecessor && !lane.optedOut)predecessor=lane;
            }
            if(predecessor){
                predecessor.implicitLeader=YES;
                if(!wbTransferLaneOwner && !predecessor.blocked && !predecessor.atBoundary)
                    wbTransferLaneOwner=predecessor;
            }
        } else {
            self.implicitLeader=NO;
            self.optedOut=YES;
            if(wbTransferLaneOwner==self)wbTransferLaneOwner=nil;
        }
        // If nobody chose the queue any more, implicit leaders are ordinary again.
        BOOL hasQueue=NO;
        for(WBTransferLane *lane in wbTransferLanes)if(lane.requested && !lane.cancelled){hasQueue=YES;break;}
        if(!hasQueue){
            for(WBTransferLane *lane in wbTransferLanes)lane.implicitLeader=NO;
            if(!wbTransferLaneOwner.requested)wbTransferLaneOwner=nil;
        }
        wbTransferQueueNotify(); [gate broadcast];
    }
    [gate unlock];
}
-(void)checkpoint {
    NSCondition *gate=wbTransferQueueLock(); [gate lock];
    if(!self.registered){[gate unlock];return;}
    self.atBoundary=YES;
    if(wbTransferLaneOwner==self && (self.cancelled || wbTransferQueueHead()!=self))
        wbTransferLaneOwner=nil;
    wbTransferQueueNotify(); [gate broadcast];
    while(!self.cancelled && wbTransferLaneParticipates(self)){
        if(!self.blocked && wbTransferQueueHead()==self && (!wbTransferLaneOwner || wbTransferLaneOwner==self)){
            wbTransferLaneOwner=self; break;
        }
        [gate wait];
    }
    self.atBoundary=NO;
    wbTransferQueueNotify(); [gate unlock];
}
-(void)waitForDecision:(BOOL)waiting {
    NSCondition *gate=wbTransferQueueLock(); [gate lock];
    if(self.registered){
        self.blocked=waiting;
        self.atBoundary=waiting;
        if(waiting && wbTransferLaneOwner==self)wbTransferLaneOwner=nil;
        wbTransferQueueNotify(); [gate broadcast];
    }
    [gate unlock];
}
-(void)cancel {
    NSCondition *gate=wbTransferQueueLock(); [gate lock];
    self.cancelled=YES;
    // Keep an active owner's slot until its worker reaches a safe checkpoint or finishes.
    wbTransferQueueNotify(); [gate broadcast]; [gate unlock];
}
-(void)finish {
    NSCondition *gate=wbTransferQueueLock(); [gate lock];
    self.registered=NO;
    if(wbTransferLaneOwner==self)wbTransferLaneOwner=nil;
    [wbTransferLanes removeObjectIdenticalTo:self];
    BOOL hasQueue=NO;
    for(WBTransferLane *lane in wbTransferLanes)if(lane.requested && !lane.cancelled){hasQueue=YES;break;}
    if(!hasQueue){
        for(WBTransferLane *lane in wbTransferLanes)lane.implicitLeader=NO;
        if(!wbTransferLaneOwner.requested)wbTransferLaneOwner=nil;
    }
    wbTransferQueueNotify(); [gate broadcast]; [gate unlock];
}
@end
