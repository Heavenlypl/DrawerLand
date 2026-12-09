#define main wbApplicationMain
#import "Workbench.m"
#undef main
#include <stdatomic.h>

#define CHECK(test) do{ if(!(test)){ fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#test); exit(1); } }while(0)
static void spin(NSTimeInterval seconds) {
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}
static BOOL until(BOOL (^condition)(void), NSTimeInterval timeout){
    NSTimeInterval deadline=NSProcessInfo.processInfo.systemUptime+timeout;
    do{ if(condition())return YES; spin(0.01); }while(NSProcessInfo.processInfo.systemUptime<deadline);
    return condition();
}
static BOOL displaying(WBPreviewWindow *window, NSURL *url) {
    return window.cloudOverlay.hidden && !window.nativePreview.hidden && [(id)window.nativePreview.previewItem isEqual:url];
}
static NSError *syntheticError(void) {
    return [NSError errorWithDomain:@"WBPreviewSmoke" code:15 userInfo:@{NSLocalizedDescriptionKey:@"Synthetic provider failure"}];
}
int main(int argc, const char *argv[]) { @autoreleasepool {
    CHECK(argc==2);
    [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    NSString *dir=[NSString stringWithUTF8String:argv[1]];
    NSURL *local=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"local.txt"]];
    NSURL *a=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"a.txt"]];
    NSURL *b=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"b.txt"]];
    for(NSURL *url in @[local,a,b])CHECK([@"example\n" writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    WBPreviewWindow *p=[[WBPreviewWindow alloc] initWithContentRect:NSMakeRect(0,0,460,370)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    p.delegate=p; p.releasedWhenClosed=NO; p.pollInterval=.04; p.timeout=1.5;
    QLPreviewView *native=[[QLPreviewView alloc] initWithFrame:p.contentView.bounds style:QLPreviewViewStyleNormal];
    native.autostarts=NO; native.shouldCloseWithWindow=NO;
    [p configurePreview:native];
    [p showURL:local]; CHECK(until(^BOOL{return displaying(p,local);},1));
    atomic_int stateA, stateB, callsA, callsB; atomic_bool failA;
    atomic_init(&stateA,WBPreviewCloudPending); atomic_init(&stateB,WBPreviewCloudPending);
    atomic_init(&callsA,0); atomic_init(&callsB,0); atomic_init(&failA,false);
    atomic_int *sa=&stateA,*sb=&stateB,*ca=&callsA,*cb=&callsB;
    atomic_bool *fa=&failA;
    p.probe=^WBPreviewAvailability(NSURL *url,NSError **err){
        if([url isEqual:local])return wbPreviewAvailability(url,err);
        WBPreviewAvailability value=atomic_load(([url isEqual:a]?sa:sb));
        if(value==WBPreviewCloudError && err)*err=syntheticError();
        return value;
    };
    p.download=^BOOL(NSURL *url,NSError **err){
        if([url isEqual:a]){
            atomic_fetch_add(ca,1);
            if(atomic_load(fa)){ if(err)*err=syntheticError(); return NO; }
        } else if([url isEqual:b])atomic_fetch_add(cb,1);
        else{fprintf(stderr,"Unexpected iCloud request\n"); exit(2);}
        return YES;
    };
    [p showURL:a];
    CHECK(until(^BOOL{return !p.cloudOverlay.hidden && atomic_load(ca)==1;},1));
    CHECK(p.nativePreview.hidden && p.cloudRetry.hidden);
    CHECK([p.cloudMessage.stringValue isEqualToString:DL(@"ui.preview_cloud_downloading")]);
    CHECK(atomic_load(cb)==0);
    atomic_store(sa,WBPreviewLocal);
    CHECK(until(^BOOL{return displaying(p,a);},1));
    atomic_store(sa,WBPreviewCloudPending);
    [p showURL:a]; CHECK(until(^BOOL{return atomic_load(ca)==2;},1));
    p.stepFile=^NSURL *(NSInteger direction){return direction==1?b:local;};
    NSEvent *(^key)(unsigned short)=^NSEvent *(unsigned short code){
        return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:p.windowNumber context:nil characters:@"" charactersIgnoringModifiers:@"" isARepeat:NO keyCode:code];
    };
    [p sendEvent:key(125)];
    CHECK(until(^BOOL{return atomic_load(cb)==1;},1));
    atomic_store(sa,WBPreviewLocal); spin(.12);
    CHECK(p.shownURL==b && p.nativePreview.previewItem==nil);
    atomic_store(sb,WBPreviewLocal);
    CHECK(until(^BOOL{return displaying(p,b);},1));
    atomic_store(sb,WBPreviewCloudPending);
    [p showURL:b]; CHECK(until(^BOOL{return atomic_load(cb)==2;},1));
    [p sendEvent:key(53)];
    atomic_store(sb,WBPreviewLocal); spin(.12);
    CHECK(!p.isVisible && p.request==nil && p.shownURL==nil && p.nativePreview.previewItem==nil);
    atomic_store(sa,WBPreviewCloudPending);
    [p showURL:a]; CHECK(until(^BOOL{return atomic_load(ca)==3;},1));
    [p windowDidResignKey:[NSNotification notificationWithName:NSWindowDidResignKeyNotification object:p]];
    atomic_store(sa,WBPreviewLocal); spin(.12);
    CHECK(p.request==nil && p.shownURL==nil && p.nativePreview.previewItem==nil);
    fputs("checked close and leave\n",stderr);
    atomic_store(sa,WBPreviewCloudPending); atomic_store(fa,true);
    [p showURL:a]; CHECK(until(^BOOL{return !p.cloudOverlay.hidden && !p.cloudRetry.hidden;},1));
    CHECK(atomic_load(ca)==4 && [p.cloudMessage.stringValue containsString:@"Synthetic provider failure"]);
    atomic_store(fa,false); atomic_store(sa,WBPreviewCloudError);
    [p retryCloudPreview:nil]; CHECK(until(^BOOL{return atomic_load(ca)==5;},1));
    spin(.1); CHECK(p.cloudRetry.hidden);
    atomic_store(sa,WBPreviewLocal);
    CHECK(until(^BOOL{return displaying(p,a);},1));
    atomic_store(sa,WBPreviewCloudPending); p.timeout=.25;
    [p showURL:a]; CHECK(until(^BOOL{return atomic_load(ca)==6;},1));
    CHECK(until(^BOOL{return !p.cloudOverlay.hidden && !p.cloudRetry.hidden;},1));
    CHECK([p.cloudMessage.stringValue isEqualToString:DL(@"ui.preview_cloud_timeout")]);
    atomic_store(sa,WBPreviewLocal); spin(.12); CHECK(p.nativePreview.previewItem==nil);
    [p.cloudRetry performClick:nil]; CHECK(until(^BOOL{return displaying(p,a);},1)); CHECK(atomic_load(ca)==6);
    CHECK([DLPolish()[@"ui.preview_cloud_downloading"] isEqualToString:@"Plik jest w iCloud. Pobieranie…"]);
    CHECK([DLEnglish()[@"ui.preview_cloud_downloading"] isEqualToString:@"The file is in iCloud. Downloading…"]);
    puts("OK: local Quick Look; only selected download; cloud label and auto-preview; arrow, Escape, leave; failure, retry, timeout; PL/EN"); return 0;
} }

