#import <Foundation/Foundation.h>
#import "TransferQueue.inc"
#define CHECK(c) do { if(!(c)){ fprintf(stderr,"FAIL line %d: %s\n", __LINE__, #c); return 1; } } while(0)
static BOOL waitFor(dispatch_semaphore_t s,int ms) {
    return dispatch_semaphore_wait(s,dispatch_time(DISPATCH_TIME_NOW,(int64_t)ms*NSEC_PER_MSEC))==0;
}
static dispatch_semaphore_t checkpoint(WBTransferLane *lane) {
    dispatch_semaphore_t done=dispatch_semaphore_create(0);
    [NSThread detachNewThreadWithBlock:^{ @autoreleasepool {
        [lane checkpoint]; dispatch_semaphore_signal(done);
    }}];
    return done;
}
int main(void) {
    @autoreleasepool {
        WBTransferLane *a=[WBTransferLane new],*b=[WBTransferLane new],*c=[WBTransferLane new],
          *d=[WBTransferLane new],*e=[WBTransferLane new],*f=[WBTransferLane new],*p=[WBTransferLane new];
        for(WBTransferLane *lane in @[a,b,c,d,e,f,p])[lane start];
        for(WBTransferLane *lane in @[b,c,d,e,f,p])[lane setQueued:YES];
        // Unchecking is effective immediately and explicitly opts out.
        dispatch_semaphore_t parallel=checkpoint(p);
        CHECK(!waitFor(parallel,20));
        [p setQueued:NO]; CHECK(waitFor(parallel,2000));
        CHECK(!p.isQueued);
        CHECK(waitFor(checkpoint(a),2000));
        dispatch_semaphore_t rb=checkpoint(b),rc=checkpoint(c),rd=checkpoint(d),re=checkpoint(e),rf=checkpoint(f);
        CHECK(!waitFor(rb,20));
        [a waitForDecision:YES]; CHECK(waitFor(rb,2000));
        CHECK(!waitFor(rc,20));
        [b finish]; CHECK(waitFor(rc,2000));
        [c finish]; CHECK(waitFor(rd,2000));
        [d finish]; CHECK(waitFor(re,2000));
        // A's retry must not begin before E checks in at a safe boundary.
        [a waitForDecision:NO]; dispatch_semaphore_t ra=checkpoint(a);
        CHECK(!waitFor(ra,20));
        dispatch_semaphore_t re2=checkpoint(e);
        CHECK(waitFor(ra,2000));
        CHECK(!waitFor(re2,20));
        CHECK(!waitFor(rf,20));
        CHECK(waitFor(checkpoint(p),2000));
        // A remains blocked; E continues immediately and F stays in order.
        [a waitForDecision:YES]; CHECK(waitFor(re2,2000));
        CHECK(!waitFor(rf,20));
        // A is retried once more, succeeds, and E (then F) finishes.
        [a waitForDecision:NO]; ra=checkpoint(a);
        CHECK(!waitFor(ra,20));
        re2=checkpoint(e); CHECK(waitFor(ra,2000)); CHECK(!waitFor(re2,20));
        [a finish]; CHECK(waitFor(re2,2000)); CHECK(!waitFor(rf,20));
        [e finish]; CHECK(waitFor(rf,2000));
        [f finish]; [p finish];
        WBTransferLane *first=[WBTransferLane new],*second=[WBTransferLane new];
        [first start]; [second start]; [first setQueued:YES]; [second setQueued:YES];
        CHECK(waitFor(checkpoint(first),2000)); dispatch_semaphore_t waiting=checkpoint(second);
        CHECK(!waitFor(waiting,20)); [second cancel]; CHECK(waitFor(waiting,2000));
        [second finish]; [first finish];
    }
    puts("PASS: FIFO, retry preemption, retry failure, cancel, and immediate parallel opt-out");
    return 0;
}
