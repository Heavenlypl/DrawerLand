#pragma once

// A completed report remains available from the menu after closing its panel.
// Only the last generated report is stored, in memory, and never written to disk.
static NSString *wbLastTransferReportText;

static NSString *wbReportLabel(NSString *english,NSString *polish) {
    return [DLActiveID isEqualToString:@"pl"]?polish:english;
}
static NSString *wbTransferReportText(NSString *summary,NSArray<NSDictionary *> *rows) {
    if(!summary.length && !rows.count)return nil;
    NSMutableString *text=[NSMutableString stringWithFormat:@"%@\n\n",summary?:@""];
    NSString *source=wbReportLabel(@"Source",@"Źródło"), *destination=wbReportLabel(@"Destination",@"Cel");
    NSString *reason=wbReportLabel(@"Reason",@"Powód"), *unknown=DL(@"ui.unknown");
    [rows enumerateObjectsUsingBlock:^(NSDictionary *row,NSUInteger index,BOOL *stop){
        [text appendFormat:@"%lu. %@\n%@\n%@: %@\n%@: %@\n\n",(unsigned long)index+1,source,
         row[@"source"]?:unknown,destination,row[@"destination"]?:unknown,reason,row[@"reason"]?:unknown];
    }];
    return [text copy];
}

@interface WBTransferReportPanel : NSPanel
@property NSTextView *report;
-(void)copyWholeReport:(id)sender;
@end
@implementation WBTransferReportPanel
-(void)copyWholeReport:(id)sender {
    if(!self.report.string.length)return;
    NSPasteboard *pb=NSPasteboard.generalPasteboard;
    [pb clearContents]; [pb setString:self.report.string forType:NSPasteboardTypeString];
}
-(BOOL)performKeyEquivalent:(NSEvent *)event {
    NSEventModifierFlags mods=event.modifierFlags & (NSEventModifierFlagCommand|NSEventModifierFlagOption|NSEventModifierFlagControl|NSEventModifierFlagShift);
    if(mods==NSEventModifierFlagCommand && [event.charactersIgnoringModifiers.lowercaseString isEqualToString:@"c"]){
        if(self.report.selectedRange.length)[self.report copy:nil]; else [self copyWholeReport:nil];
        return YES;
    }
    return [super performKeyEquivalent:event];
}
@end
static WBTransferReportPanel *wbTransferReportPanel;
static BOOL wbHasTransferReport(void) {return wbLastTransferReportText.length>0;}
static void wbReopenTransferReport(NSWindow *parent) {
    if(!wbHasTransferReport())return;
    if(!wbTransferReportPanel){
        NSRect screen=(parent.screen?:NSScreen.mainScreen).visibleFrame;
        CGFloat w=MIN(740,NSWidth(screen)-28), h=MIN(475,NSHeight(screen)-28);
        w=MAX(420,w); h=MAX(290,h);
        WBTransferReportPanel *panel=[[WBTransferReportPanel alloc] initWithContentRect:NSMakeRect(
            NSMidX(screen)-w/2,NSMidY(screen)-h/2,w,h)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable
            backing:NSBackingStoreBuffered defer:NO];
        panel.title=wbReportLabel(@"Transfer report",@"Raport operacji na plikach"); panel.minSize=NSMakeSize(400,280);
        panel.releasedWhenClosed=NO; panel.animationBehavior=NSWindowAnimationBehaviorNone;
        panel.hidesOnDeactivate=NO; panel.floatingPanel=NO; panel.becomesKeyOnlyIfNeeded=NO;
        NSTextView *report=[[NSTextView alloc] initWithFrame:NSMakeRect(0,0,w-32,h-66)];
        report.editable=NO; report.selectable=YES; report.richText=NO;
        report.font=[NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
        report.textContainerInset=NSMakeSize(8,8);
        report.minSize=NSMakeSize(0,0); report.maxSize=NSMakeSize(CGFLOAT_MAX,CGFLOAT_MAX);
        report.verticallyResizable=YES; report.horizontallyResizable=NO;
        report.autoresizingMask=NSViewWidthSizable;
        report.textContainer.widthTracksTextView=YES;
        report.textContainer.lineBreakMode=NSLineBreakByCharWrapping;
        panel.report=report;
        NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(16,54,w-32,h-66)];
        scroll.borderType=NSBezelBorder; scroll.hasVerticalScroller=YES; scroll.autohidesScrollers=NO;
        scroll.documentView=report; scroll.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
        [panel.contentView addSubview:scroll];
        NSButton *copy=[NSButton buttonWithTitle:wbReportLabel(@"Copy Report",@"Kopiuj raport") target:panel action:@selector(copyWholeReport:)];
        copy.bezelStyle=NSBezelStyleRounded; copy.frame=NSMakeRect(w-237,12,126,30); copy.autoresizingMask=NSViewMinXMargin;
        [panel.contentView addSubview:copy];
        NSButton *ok=[NSButton buttonWithTitle:wbReportLabel(@"Close",@"Zamknij") target:panel action:@selector(performClose:)];
        ok.bezelStyle=NSBezelStyleRounded; ok.keyEquivalent=@"\r"; ok.frame=NSMakeRect(w-104,12,88,30); ok.autoresizingMask=NSViewMinXMargin;
        [panel.contentView addSubview:ok];
        wbTransferReportPanel=panel;
    }
    WBTransferReportPanel *panel=wbTransferReportPanel;
    if(![panel.report.string isEqualToString:wbLastTransferReportText]){
        panel.report.string=wbLastTransferReportText;
        [panel.report setSelectedRange:NSMakeRange(0,0)]; [panel.report scrollRangeToVisible:NSMakeRange(0,0)];
    }
    [panel makeKeyAndOrderFront:nil];
}
static void wbShowTransferReport(NSWindow *parent,NSString *summary,NSArray<NSDictionary *> *rows) {
    NSString *text=wbTransferReportText(summary,rows);
    if(!text.length)return;
    wbLastTransferReportText=text;
    wbReopenTransferReport(parent);
}
