#import "WorkbenchTheme.inc"
#import "LocaleEngine.h"
#import <AppKit/AppKit.h>
#import <mach/mach.h>
#import <sys/mount.h>
#import <dlfcn.h>
#import <math.h>

// Read-only, optional sensor backend. Apple exposes only thermal *state* in
// its public API. Resolve the optional HID symbols at runtime; no helper,
// root access, writes to the controller, or subprocesses.
static double WBReadDieTemperature(BOOL *clusterReading) {
#if defined(__arm64__)
    static CFTypeRef (*make)(CFAllocatorRef);
    static void (*match)(CFTypeRef,CFDictionaryRef);
    static CFArrayRef (*services)(CFTypeRef);
    static CFTypeRef (*property)(CFTypeRef,CFStringRef);
    static CFTypeRef (*event)(CFTypeRef,int64_t,int32_t,int64_t);
    static double (*value)(CFTypeRef,uint32_t);
    static dispatch_once_t once;
    dispatch_once(&once,^{
        void *fw=dlopen("/System/Library/Frameworks/IOKit.framework/IOKit",RTLD_LAZY|RTLD_LOCAL);
        if(!fw)return;
        make=dlsym(fw,"IOHIDEventSystemClientCreate");
        match=dlsym(fw,"IOHIDEventSystemClientSetMatching");
        services=dlsym(fw,"IOHIDEventSystemClientCopyServices");
        property=dlsym(fw,"IOHIDServiceClientCopyProperty");
        event=dlsym(fw,"IOHIDServiceClientCopyEvent");
        value=dlsym(fw,"IOHIDEventGetFloatValue");
    });
    if(!make || !match || !services || !property || !event || !value)return NAN;
    CFTypeRef client=make(kCFAllocatorDefault);
    if(!client)return NAN;
    match(client,(__bridge CFDictionaryRef)@{@"PrimaryUsagePage":@0xff00,@"PrimaryUsage":@5});
    NSArray *rows=CFBridgingRelease(services(client));
    double cpu=NAN,soc=NAN;
    for(id item in rows) {
        CFTypeRef ref=(__bridge CFTypeRef)item;
        id raw=CFBridgingRelease(property(ref,CFSTR("Product")));
        if(![raw isKindOfClass:NSString.class])continue;
        NSString *name=[raw lowercaseString];
        BOOL isCPU=[name hasPrefix:@"pacc"] || [name hasPrefix:@"eacc"] || [name hasPrefix:@"cpu "];
        BOOL isSoC=[name hasPrefix:@"pmu tdie"] || [name hasPrefix:@"pmgr soc die temp"] || [name hasPrefix:@"soc mtr temp"];
        if(!isCPU && !isSoC)continue;
        CFTypeRef reading=event(ref,15,0,0);
        if(!reading)continue;
        double t=value(reading,15U<<16);
        CFRelease(reading);
        if(!isfinite(t) || t<12 || t>125)continue;
        if(isCPU)cpu=fmax(cpu,t);else soc=fmax(soc,t);
    }
    CFRelease(client);
    *clusterReading=isfinite(cpu);
    return *clusterReading?cpu:soc;
#else
    (void)clusterReading;
    return NAN;
#endif
}

static NSString *WBStatusBytes(uint64_t bytes) {
    return [NSByteCountFormatter stringFromByteCount:(long long)MIN(bytes,LLONG_MAX)
                                        countStyle:NSByteCountFormatterCountStyleDecimal];
}

static NSString *WBStatusThermalState(void) {
    switch(NSProcessInfo.processInfo.thermalState) {
        case NSProcessInfoThermalStateNominal:return DL(@"ui.normal");
        case NSProcessInfoThermalStateFair:return DL(@"ui.elevated");
        case NSProcessInfoThermalStateSerious:return DL(@"ui.high");
        case NSProcessInfoThermalStateCritical:return DL(@"ui.critical");
    }
    return DL(@"ui.no_reading");
}

// Enumerate cached mount data only; refresh each drive separately so an
// unresponsive share can't block the interface or CPU/RAM measurements.
static NSArray<NSDictionary *> *WBStatusMounts(void) {
    int count=getfsstat(NULL,0,MNT_NOWAIT);
    if(count<=0)return @[];
    size_t slots=(size_t)count+8;
    struct statfs *entries=calloc(slots,sizeof(*entries));
    if(!entries)return @[];
    int got=getfsstat(entries,(int)(slots*sizeof(*entries)),MNT_NOWAIT);
    NSMutableArray *out=[NSMutableArray array];
    for(int i=0;i<got && i<(int)slots;i++){
        struct statfs *row=&entries[i];
        NSString *path=@(row->f_mntonname);
        if(!path || (![path isEqualToString:@"/"] &&
            ![[path stringByDeletingLastPathComponent] isEqualToString:@"/Volumes"]))continue;
        NSString *name=[path isEqualToString:@"/"]?DL(@"ui.system_disk"):path.lastPathComponent;
        uint64_t bytes=(uint64_t)row->f_bavail*row->f_bsize;
        // A separate statfs call below reloads normally functional shares.
        [out addObject:@{@"path":path,@"name":name,@"bytes":@(bytes),@"total":@((uint64_t)row->f_blocks*row->f_bsize),
                         @"remote":@(!(row->f_flags&MNT_LOCAL)),@"id":[NSData dataWithBytes:&row->f_fsid length:sizeof(row->f_fsid)]}];
    }
    free(entries);
    [out sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){
        if([a[@"path"] isEqual:@"/"])return [b[@"path"] isEqual:@"/"]?NSOrderedSame:NSOrderedAscending;
        if([b[@"path"] isEqual:@"/"])return NSOrderedDescending;
        return [a[@"name"] localizedStandardCompare:b[@"name"]];
    }];
    return out;
}


static const CGFloat WBStatusScale=1.2;
// Point sizes at the desktop surface. The status painter applies WBStatusScale.
static const CGFloat WBDesktopReadoutBody=18;
static const CGFloat WBDesktopReadoutHeading=19.5;
static const CGFloat WBStatusColumnWidth=268;
static const CGFloat WBStatusDiskTop=157;
static const CGFloat WBStatusDiskStride=29;
static const CGFloat WBStatusShareStride=26;
static NSFont *WBDesktopReadoutFont(CGFloat size,NSFontWeight weight) {
    return [NSFont systemFontOfSize:size weight:weight];
}
static NSString *WBDesktopReadoutHeadingText(NSString *value) {
    return [value uppercaseStringWithLocale:NSLocale.currentLocale];
}

static NSUInteger WBStatusRows(CGFloat height,CGFloat stride) {
    return (NSUInteger)MAX(1,floor((height-153.0)/stride));
}
typedef struct {NSUInteger columns,rows; CGFloat stride;} WBStatusLayout;
static __attribute__((unused)) WBStatusLayout WBStatusDiskLayout(CGFloat h,CGFloat available,NSUInteger count) {
    CGFloat gap=15;
    NSUInteger maxColumns=MAX(1,(NSUInteger)floor((available+gap-8)/(165.0+gap)));
    NSUInteger tall=WBStatusRows(h,33),compact=WBStatusRows(h,22);
    CGFloat stride=count<=tall?33:count<=compact?22:tall*maxColumns>=count?33:22;
    NSUInteger perColumn=WBStatusRows(h,stride);
    NSUInteger cols=MIN(maxColumns,MAX(1,(count+perColumn-1)/perColumn));
    if(cols*perColumn<count){
        // Tighten only as much as fits. If there are still too many disks, the last slot is a summary.
        NSUInteger wanted=(count+cols-1)/cols;
        stride=MAX(17,(h-153)/wanted);
        perColumn=MIN(wanted,WBStatusRows(h,stride));
    }
    return (WBStatusLayout){cols,perColumn,stride};
}
static CGFloat WBStatusFraction(double n,double whole) {
    return isfinite(n) && isfinite(whole) && whole>0 ? fmax(0,fmin(1,n/whole)) : NAN;
}
static CGFloat WBStatusOccupiedFraction(double available,double total) {
    CGFloat free=WBStatusFraction(available,total);
    return isfinite(free)?1-free:NAN;
}
static NSDictionary *WBStatusDiskData(const struct statfs *st) {
    return @{@"bytes":@((uint64_t)st->f_bavail*st->f_bsize),@"total":@((uint64_t)st->f_blocks*st->f_bsize)};
}
@interface WBStatusView:NSView
-(void)attachNetworkStatus:(NSView *)view;
-(CGFloat)leftEdgeOfStatusContent;
@property(copy) void (^statusLayoutChanged)(void);
@property(copy) void (^requestUnmount)(NSString *,NSData *);
@end

static const CGFloat WBStatusNetworkHeight=215;
static const CGFloat WBStatusNetworkBottomMargin=7;

@implementation WBStatusView {
    NSView *_networkStatus;
    NSTimer *_timer;
    BOOL _sampling,_scanning,_haveCPU;
    host_cpu_load_info_data_t _previousCPU;
    double _cpuFraction,_ramFraction,_temperature;
    NSString *_ramValue,*_thermalTitle,*_thermalValue;
    NSDate *_nextDiskRefresh,*_nextThermalRefresh;
    NSArray<NSDictionary *> *_mounts;
    NSMutableSet<NSString *> *_pendingMounts;
    NSMutableDictionary<NSString *,NSDictionary *> *_volumes;
    NSUInteger _diskRefreshOffset;
    NSMutableDictionary<NSString *,NSButton *> *_ejectButtons;
    NSMutableDictionary<NSString *,NSData *> *_ejectIdentity;
}

-(instancetype)initWithFrame:(NSRect)frame {
    if(!(self=[super initWithFrame:frame]))return nil;
    self.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    _cpuFraction=_ramFraction=_temperature=NAN;
    _ramValue=@"—";_thermalTitle=DL(@"ui.temperature");_thermalValue=@"—";
    _ejectButtons=[NSMutableDictionary new]; _ejectIdentity=[NSMutableDictionary new];
    _pendingMounts=[NSMutableSet set];_volumes=[NSMutableDictionary dictionary];
    [self setAccessibilityElement:YES];
    [self setAccessibilityRole:NSAccessibilityGroupRole];
    [self setAccessibilityLabel:DL(@"ui.system_status_and_free_space_on_mounted_drives")];
    return self;
}
-(BOOL)isFlipped{return YES;}
-(void)attachNetworkStatus:(NSView *)view {
    [_networkStatus removeFromSuperview];_networkStatus=view;
    if(view)[self addSubview:view];
    [self layoutNetworkStatus];
    [self setNeedsDisplay:YES];
}
-(void)layoutNetworkStatus {
    if(!_networkStatus)return;
    const CGFloat gap=5;
    CGFloat h=NSHeight(self.bounds)/WBStatusScale,available=NSWidth(self.bounds)/WBStatusScale;
    CGFloat inset=7*WBStatusScale,width=MIN(WBStatusColumnWidth,available-8)*WBStatusScale;
    _networkStatus.hidden=NSHeight(self.bounds)<WBStatusNetworkHeight+(WBStatusDiskTop+8)*WBStatusScale||available<160;
    if(_networkStatus.hidden){_networkStatus.frame=NSZeroRect;return;}
    // The disk grid reserves room for this panel; then anchor it to actual rows, not the bottom of the desktop.
    CGFloat y=WBStatusDiskTop+WBStatusDiskStride;
    if(y>0 && _mounts.count){
        NSDictionary *grid=[self groupedDiskRows:h available:available];
        for(NSDictionary *row in grid[@"rows"])y=MAX(y,[row[@"y"] doubleValue]+WBStatusDiskStride+gap);
        if([grid[@"shareY"] doubleValue]>=0)y=MAX(y,[grid[@"shareY"] doubleValue]+23+gap);
    }
    CGFloat maxY=MAX(0,NSHeight(self.bounds)-WBStatusNetworkHeight-WBStatusNetworkBottomMargin);
    _networkStatus.frame=NSMakeRect(MAX(0,NSWidth(self.bounds)-width-inset),
        MIN(y*WBStatusScale,maxY),width,WBStatusNetworkHeight);
}
-(CGFloat)heightAvailableToDisks:(CGFloat)h {
    return (_networkStatus && !_networkStatus.hidden)?fmax(0,h-(WBStatusNetworkHeight+2*WBStatusNetworkBottomMargin)/WBStatusScale):h;
}

-(NSView *)hitTest:(NSPoint)point{NSView *hit=[super hitTest:point];return hit==self?nil:hit;}
-(void)ejectShareButton:(NSButton *)sender {
    NSString *path=sender.identifier;
    if(self.requestUnmount && path.length)self.requestUnmount(path,_ejectIdentity[path]);
}
-(NSDictionary *)groupedDiskRows:(CGFloat)h available:(CGFloat)available {
    NSDictionary *system=nil;
    NSMutableArray *physical=[NSMutableArray new],*shares=[NSMutableArray new],*placed=[NSMutableArray new];
    for(NSDictionary *mount in _mounts){
        if([mount[@"path"] isEqual:@"/"]){system=mount;continue;}
        [([mount[@"remote"] boolValue]?shares:physical) addObject:mount];
    }
    const CGFloat top=WBStatusDiskTop,gap=15,stride=WBStatusDiskStride,reserved=22,shareHeadingHeight=23;
    CGFloat bottom=[self heightAvailableToDisks:h],start=top+(system?stride+6:0);
    NSUInteger maxCols=MAX(1,(NSUInteger)floor((available+gap-8)/180.0));
    NSUInteger slots=(NSUInteger)MAX(0,floor((bottom-start-(shares.count?shareHeadingHeight:0))/stride));
    NSUInteger cols=MIN(maxCols,MAX(1,(physical.count+shares.count+MAX(slots,1)-1)/MAX(slots,1)));
    CGFloat width=MIN(WBStatusColumnWidth,floor((available-8-gap*(cols-1))/cols));
    CGFloat systemX=available-7-width;
    if(system && bottom>=top+stride)
        [placed addObject:@{@"mount":system,@"x":@(systemX),@"y":@(top),@"width":@(width-(self.requestUnmount?reserved:0))}];
    NSUInteger physWanted=(physical.count+cols-1)/cols,shareWanted=(shares.count+cols-1)/cols;
    NSUInteger physRows=MIN(physWanted,(shares.count&&slots)?slots-1:slots);
    NSUInteger shareSlots=(NSUInteger)MAX(0,floor((bottom-start-physRows*stride-shareHeadingHeight)/WBStatusShareStride));
    NSUInteger shareRows=MIN(shareWanted,shareSlots);
    CGFloat sharesY=start+physRows*stride;
    void (^place)(NSArray *,NSUInteger,CGFloat,CGFloat)=^(NSArray *mounts,NSUInteger rows,CGFloat rowStart,CGFloat rowStride){
        if(!rows)return;
        NSUInteger capped=MIN(mounts.count,rows*cols);
        for(NSUInteger i=0;i<capped;i++){
            CGFloat x=available-7-width-(i/rows)*(width+gap),y=rowStart+(i%rows)*rowStride;
            if(i+1==capped && capped<mounts.count && capped>1)
                [placed addObject:@{@"more":@(mounts.count-i),@"x":@(x),@"y":@(y),@"width":@(width)}];
            else [placed addObject:@{@"mount":mounts[i],@"x":@(x),@"y":@(y),@"width":@(width-(self.requestUnmount?reserved:0))}];
        }
    };
    place(physical,physRows,start,stride); place(shares,shareRows,sharesY+shareHeadingHeight,WBStatusShareStride);
    return @{@"rows":placed,@"x":@(systemX),@"width":@(width),
        @"shareY":@(shareRows?sharesY:-1),@"separatorY":@(system&&(physRows||shareRows)?top+stride+1:-1)};
}
-(CGFloat)leftEdgeOfStatusContent {
    CGFloat h=NSHeight(self.bounds)/WBStatusScale,available=NSWidth(self.bounds)/WBStatusScale;
    CGFloat left=NSWidth(self.bounds);
    if(_networkStatus && !_networkStatus.hidden)left=MIN(left,NSMinX(_networkStatus.frame));
    if(h<160 || available<160)return left;
    left=MIN(left,(available-MIN(WBStatusColumnWidth,available-8)-7)*WBStatusScale);
    for(NSDictionary *row in [self groupedDiskRows:h available:available][@"rows"])
        left=MIN(left,[row[@"x"] doubleValue]*WBStatusScale);
    return left;
}
-(void)syncEjectButtons {
    CGFloat h=NSHeight(self.bounds)/WBStatusScale,available=NSWidth(self.bounds)/WBStatusScale;
    NSMutableSet *visible=[NSMutableSet new];
    if(self.requestUnmount && h>=160 && available>=160 && _mounts.count){
        NSArray *rows=[self groupedDiskRows:h available:available][@"rows"];
        for(NSDictionary *entry in rows){
            NSDictionary *row=entry[@"mount"]; if(![row[@"remote"] boolValue])continue;
            NSString *path=row[@"path"]; [visible addObject:path]; _ejectIdentity[path]=row[@"id"];
            NSButton *btn=_ejectButtons[path];
            if(!btn){
                NSImage *symbol=[NSImage imageWithSystemSymbolName:@"eject" accessibilityDescription:DL(@"ui.unmount_share")];
                btn=[NSButton buttonWithImage:symbol target:self action:@selector(ejectShareButton:)];
                btn.bordered=NO;btn.imagePosition=NSImageOnly;btn.identifier=path;btn.toolTip=DL(@"ui.unmount_share");
                [btn setAccessibilityLabel:[NSString stringWithFormat:@"%@: %@",DL(@"ui.unmount_share"),row[@"name"]]];
                [self addSubview:btn]; _ejectButtons[path]=btn;
            }
            CGFloat x=[entry[@"x"] doubleValue]+[entry[@"width"] doubleValue]+2,y=[entry[@"y"] doubleValue];
            btn.frame=NSMakeRect(x*WBStatusScale,y*WBStatusScale,19*WBStatusScale,19*WBStatusScale);
        }
    }
    for(NSString *path in _ejectButtons.allKeys)if(![visible containsObject:path]){
        [_ejectButtons[path] removeFromSuperview]; [_ejectButtons removeObjectForKey:path]; [_ejectIdentity removeObjectForKey:path];
    }
}
-(void)resizeSubviewsWithOldSize:(NSSize)oldSize{[super resizeSubviewsWithOldSize:oldSize];[self layoutNetworkStatus];[self syncEjectButtons];[self setNeedsDisplay:YES];}

-(void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [_timer invalidate];_timer=nil;
    if(!self.window)return;
    __weak WBStatusView *weakSelf=self;
    _timer=[NSTimer timerWithTimeInterval:3 repeats:YES block:^(NSTimer *t){[weakSelf sample];}];
    _timer.tolerance=.4;
    [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSDefaultRunLoopMode];
    [self sample];
}
-(void)dealloc{[_timer invalidate];}
-(void)sample {
    if(!self.window || self.window.isMiniaturized || NSApp.isHidden)return;
    NSDate *now=NSDate.date;
    BOOL wantTemp=!_nextThermalRefresh || [_nextThermalRefresh compare:now]!=NSOrderedDescending;
    if(!_sampling){
        _sampling=YES;
        if(wantTemp)_nextThermalRefresh=[now dateByAddingTimeInterval:12];
        __weak WBStatusView *weakSelf=self;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
            mach_port_t host=mach_host_self();
            host_cpu_load_info_data_t cpu={0};mach_msg_type_number_t nr=HOST_CPU_LOAD_INFO_COUNT;
            BOOL haveCPU=host_statistics(host,HOST_CPU_LOAD_INFO,(host_info_t)&cpu,&nr)==KERN_SUCCESS;
            vm_statistics64_data_t vm={0};nr=HOST_VM_INFO64_COUNT;
            BOOL haveRAM=host_statistics64(host,HOST_VM_INFO64,(host_info64_t)&vm,&nr)==KERN_SUCCESS;
            mach_port_deallocate(mach_task_self(),host);
            uint64_t ram=((uint64_t)vm.free_count+vm.inactive_count)*vm_kernel_page_size;
            BOOL cluster=NO;
            double temp=wantTemp?WBReadDieTemperature(&cluster):NAN;
            NSString *heat=wantTemp?(isfinite(temp)?[NSString localizedStringWithFormat:@"%.0f °C",temp]:WBStatusThermalState()):nil;
            NSString *title=isfinite(temp)?(cluster?DL(@"ui.cpu_temp"):DL(@"ui.soc_temp")):DL(@"ui.thermal_state");
            dispatch_async(dispatch_get_main_queue(),^{[weakSelf consumeCPU:cpu valid:haveCPU ram:ram valid:haveRAM temperature:temp title:title thermal:heat];});
        });
    }
    if(!_scanning && (!_nextDiskRefresh || [_nextDiskRefresh compare:now]!=NSOrderedDescending)){
        _scanning=YES;
        _nextDiskRefresh=[now dateByAddingTimeInterval:15];
        __weak WBStatusView *weakSelf=self;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
            NSArray *mounts=WBStatusMounts();
            dispatch_async(dispatch_get_main_queue(),^{[weakSelf consumeMounts:mounts];});
        });
    }
}
-(void)consumeCPU:(host_cpu_load_info_data_t)cpu valid:(BOOL)haveCPU ram:(uint64_t)ram valid:(BOOL)haveRAM temperature:(double)temp title:(NSString *)title thermal:(NSString *)heat {
    _sampling=NO;
    if(haveCPU && _haveCPU){
        uint64_t busy=0,total=0;
        for(int i=0;i<CPU_STATE_MAX;i++){
            uint32_t delta=(uint32_t)(cpu.cpu_ticks[i]-_previousCPU.cpu_ticks[i]);
            total+=delta;if(i!=CPU_STATE_IDLE)busy+=delta;
        }
        if(total)_cpuFraction=WBStatusFraction(busy,total);
    }else if(!haveCPU)_cpuFraction=NAN;
    if(haveCPU)_previousCPU=cpu;
    _haveCPU=haveCPU;
    _ramFraction=haveRAM?WBStatusFraction(ram,NSProcessInfo.processInfo.physicalMemory):NAN;
    _ramValue=haveRAM?WBStatusBytes(ram):@"—";
    if(heat){_temperature=temp;_thermalTitle=title;_thermalValue=heat;}
    [self setNeedsDisplay:YES];
}
-(void)consumeMounts:(NSArray<NSDictionary *> *)mounts {
    _scanning=NO;_mounts=mounts;[self layoutNetworkStatus];[self syncEjectButtons];
    if(self.statusLayoutChanged)self.statusLayoutChanged();
    NSMutableSet *live=[NSMutableSet set];
    for(NSDictionary *m in mounts) [live addObject:m[@"path"]];
    for(NSString *p in _volumes.allKeys)if(![live containsObject:p])[_volumes removeObjectForKey:p];
    [self setNeedsDisplay:YES];
    NSUInteger count=mounts.count, start=count?(_diskRefreshOffset%count):0;
    for(NSUInteger i=0;i<count;i++){
        NSUInteger index=(start+i)%count;
        NSDictionary *m=mounts[index];
        NSString *path=m[@"path"];
        if([_pendingMounts containsObject:path])continue;
        if(_pendingMounts.count>=8)break;
        [_pendingMounts addObject:path];_diskRefreshOffset=index+1;
        __weak WBStatusView *weakSelf=self;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
            struct statfs st;NSData *idValue=m[@"id"];
            BOOL ok=statfs(path.fileSystemRepresentation,&st)==0 &&
                [idValue isEqual:[NSData dataWithBytes:&st.f_fsid length:sizeof(st.f_fsid)]];
            NSDictionary *capacity=ok?WBStatusDiskData(&st):nil;
            dispatch_async(dispatch_get_main_queue(),^{[weakSelf consumeDrive:path idValue:idValue capacity:capacity];});
        });
    }
}
-(void)consumeDrive:(NSString *)path idValue:(NSData *)idValue capacity:(NSDictionary *)capacity {
    [_pendingMounts removeObject:path];
    for(NSDictionary *row in _mounts)if([row[@"path"] isEqual:path] && [row[@"id"] isEqual:idValue]){
        NSDictionary *newValues=capacity?@{@"id":idValue,@"capacity":capacity}:nil;
        if(newValues && ![newValues isEqual:_volumes[path]]){_volumes[path]=newValues;[self setNeedsDisplay:YES];}
        break;
    }
}

-(void)text:(NSString *)value x:(CGFloat)x y:(CGFloat)y width:(CGFloat)w size:(CGFloat)size weight:(NSFontWeight)weight alignment:(NSTextAlignment)alignment {
    if(!value.length || w<=0)return;
    NSMutableParagraphStyle *ps=[NSMutableParagraphStyle new];ps.alignment=alignment;ps.lineBreakMode=NSLineBreakByTruncatingTail;
    [value drawWithRect:NSMakeRect(x,y,w,22) options:NSStringDrawingUsesLineFragmentOrigin|NSStringDrawingTruncatesLastVisibleLine
             attributes:@{NSFontAttributeName:WBDesktopReadoutFont(size,weight),NSForegroundColorAttributeName:wbThemeColor(WBThemeChartInk),NSParagraphStyleAttributeName:ps}];
}
-(void)row:(NSString *)title value:(NSString *)value fraction:(double)fraction x:(CGFloat)x y:(CGFloat)y width:(CGFloat)w stride:(CGFloat)stride amber:(BOOL)amber disk:(BOOL)disk {
    CGFloat font=(WBDesktopReadoutBody/WBStatusScale)*(disk && stride==WBStatusShareStride?.90:1);
    CGFloat measured=[value sizeWithAttributes:@{NSFontAttributeName:WBDesktopReadoutFont(font,NSFontWeightMedium)}].width;
    CGFloat valueWidth=MIN(w*.60,ceil(measured)+4);
    [self text:title x:x y:y width:w-valueWidth-4 size:font weight:NSFontWeightRegular alignment:NSTextAlignmentLeft];
    [self text:value x:x+w-valueWidth y:y width:valueWidth size:font weight:NSFontWeightMedium alignment:NSTextAlignmentRight];
    CGFloat barY=y+(disk && stride==WBStatusShareStride?17:19),barH=disk?4:6;
    [wbThemeColor(WBThemeChartFrame) setFill];
    NSRectFill(NSMakeRect(x,barY,w,barH));
    [(disk && isfinite(fraction)?NSColor.whiteColor:
        wbThemeColor(WBThemeChartTrack)) setFill];
    NSRectFill(NSMakeRect(x+1,barY+1,w-2,barH-2));
    if(isfinite(fraction) && fraction>0){
        [wbThemeColor(amber?WBThemeChartThermal:disk?WBThemeChartDiskFill:WBThemeChartFill) setFill];
        NSRectFill(NSMakeRect(x+1,barY+1,round((w-2)*fraction),barH-2));
    }
}
-(void)drawRect:(NSRect)dirty {
    [super drawRect:dirty];
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *scale=[NSAffineTransform transform];
    [scale scaleBy:WBStatusScale];
    [scale concat];
    [self drawStatusWithHeight:NSHeight(self.bounds)/WBStatusScale available:NSWidth(self.bounds)/WBStatusScale];
    [NSGraphicsContext restoreGraphicsState];
}
-(void)drawStatusWithHeight:(CGFloat)h available:(CGFloat)available {
    if(available<160 || h<160)return;
    CGFloat w=MIN(WBStatusColumnWidth,available-8),x=available-w-7;
    CGFloat heading=WBDesktopReadoutHeading/WBStatusScale;
    [self text:WBDesktopReadoutHeadingText(DL(@"ui.system")) x:x y:3 width:w size:heading weight:NSFontWeightSemibold alignment:NSTextAlignmentLeft];
    [self row:DL(@"ui.cpu") value:isfinite(_cpuFraction)?[NSString localizedStringWithFormat:@"%.0f%%",100*_cpuFraction]:@"—"
        fraction:_cpuFraction x:x y:26 width:w stride:33 amber:NO disk:NO];
    [self row:DL(@"ui.available_ram") value:_ramValue fraction:_ramFraction x:x y:59 width:w stride:33 amber:NO disk:NO];
    [self row:_thermalTitle value:_thermalValue fraction:WBStatusFraction(_temperature,100) x:x y:92 width:w stride:33 amber:YES disk:NO];
    [wbThemeColor(WBThemeChartDivider) setFill];NSRectFill(NSMakeRect(x,125,w,1));
    [self text:WBDesktopReadoutHeadingText(DL(@"ui.disks_free_space")) x:x y:134 width:w size:heading weight:NSFontWeightSemibold alignment:NSTextAlignmentLeft];
    if(!_mounts.count){[self text:DL(@"ui.no_data") x:x y:WBStatusDiskTop width:w size:WBDesktopReadoutBody/WBStatusScale weight:NSFontWeightRegular alignment:NSTextAlignmentLeft];return;}
    NSDictionary *layout=[self groupedDiskRows:h available:available];
    CGFloat diskX=[layout[@"x"] doubleValue],diskWidth=[layout[@"width"] doubleValue];
    CGFloat separator=[layout[@"separatorY"] doubleValue],sharesY=[layout[@"shareY"] doubleValue];
    if(separator>=0){[wbThemeColor(WBThemeChartDivider) setFill];NSRectFill(NSMakeRect(diskX,separator,diskWidth,1));}
    if(sharesY>=0)[self text:WBDesktopReadoutHeadingText(DL(@"ui.shares")) x:diskX y:sharesY width:diskWidth size:heading weight:NSFontWeightSemibold alignment:NSTextAlignmentLeft];
    for(NSDictionary *entry in layout[@"rows"]){
        CGFloat sx=[entry[@"x"] doubleValue],sy=[entry[@"y"] doubleValue],width=[entry[@"width"] doubleValue];
        if(entry[@"more"]){
            [self text:[NSString localizedStringWithFormat:DL(@"ui.lu_more_disks"),[entry[@"more"] unsignedLongValue]] x:sx y:sy width:width size:WBDesktopReadoutBody/WBStatusScale weight:NSFontWeightRegular alignment:NSTextAlignmentLeft];
            continue;
        }
        NSDictionary *m=entry[@"mount"],*local=_volumes[m[@"path"]];
        NSDictionary *capacity=[local[@"id"] isEqual:m[@"id"]]?local[@"capacity"]:m;
        NSNumber *bytes=capacity[@"bytes"],*total=capacity[@"total"];
        [self row:m[@"name"] value:total.unsignedLongLongValue?WBStatusBytes(bytes.unsignedLongLongValue):@"—"
            fraction:WBStatusOccupiedFraction(bytes.doubleValue,total.doubleValue) x:sx y:sy width:width stride:[m[@"remote"] boolValue]?WBStatusShareStride:WBStatusDiskStride amber:NO disk:YES];
    }
}
@end

