#define main wbApplicationMain
#import "Workbench.m"
#undef main
#define CHECK(condition,n) do { if(!(condition)){fprintf(stderr,"ListerPatternSmoke: case %d, line %d\n",n,__LINE__);return n;} } while(0)

static NSDictionary *entry(NSString *name,BOOL folder){
    return @{@"name":name,@"folder":@(folder),@"url":[NSURL fileURLWithPath:[@"/tmp/test-pattern-only" stringByAppendingPathComponent:name] isDirectory:folder]};
}
int main(void){
@autoreleasepool {
    [NSApplication sharedApplication]; DLStart(@"pl");
    WBPatternMatch plain=wbPatternMatcher(@"Tomek"),suffix=wbPatternMatcher(@".pdf");
    WBPatternMatch prefix=wbPatternMatcher(@"Tom*"),single=wbPatternMatcher(@"dup#");
    WBPatternMatch spaced=wbPatternMatcher(@"* dupa *");
    CHECK(plain(entry(@"ToMek Adam",NO)) && plain(entry(@"do-Tomek",NO)) && !plain(entry(@"Tom",NO)),1);
    CHECK(suffix(entry(@"dupa.PDF",NO)) && !suffix(entry(@"dupa.pdf.tmp",NO)) && !suffix(entry(@"folder.pdf",YES)),2);
    CHECK(prefix(entry(@"Tom",YES)) && prefix(entry(@"Tomeczku",NO)) && !prefix(entry(@"ATom",NO)),3);
    CHECK(single(entry(@"DUPA",NO)) && single(entry(@"dupą",NO)) && !single(entry(@"dup",NO)) && !single(entry(@"dupka",NO)) && !single(entry(@"dupą.pdf",NO)),4);
    CHECK(single(entry([@"dup" stringByAppendingString:@"👩‍🔬"],NO)) && wbPatternMatcher(@"du##")(entry(@"duet",NO)),5);
    CHECK(spaced(entry(@"wielka dupa final.pdf",NO)) && !spaced(entry(@"wielkadupa final.pdf",NO)),6);
    CHECK(wbPatternMatcher(@"*dupa")(entry(@"wielkadupa",NO)) && !wbPatternMatcher(@"*dupa")(entry(@"wielkadupa.jpg",NO)),7);
    CHECK(wbPatternMatcher(@"dup#.pdf")(entry(@"dupa.pdf",NO)) && !wbPatternMatcher(@"dup#.pdf")(entry(@"dupa.pdf.tmp",NO)),8);
    CHECK(wbPatternMatcher(@"*a#z*bb#a")(entry(@"123a0z456bb9a",NO)),9);

    NSWindow *window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,800,540)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    Desk *d=[Desk new]; d.window=window; d.smoke=YES;
    [d buildIn:window.contentView frame:NSMakeRect(0,0,510,420)];
    d.items=@[entry(@"dupa.PDF",NO),entry(@"dupa.pdf.tmp",NO),entry(@"folder.pdf",YES),entry(@"dupx.pdf",NO),entry(@"Tomek",YES)];
    [d.table reloadData];
    [d.table selectRowIndexes:[NSIndexSet indexSetWithIndex:4] byExtendingSelection:NO];
    d.patternField.stringValue=@".pdf";
    [d controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification object:d.patternField]];
    CHECK(d.table.selectedRow==4 && d.findRows.count==2,10);
    NSTextView *syntheticEditor=[NSTextView new]; syntheticEditor.string=@".pdf";
    CHECK([d control:d.patternField textView:syntheticEditor doCommandBySelector:@selector(insertNewline:)],11);
    NSMutableIndexSet *expected=[NSMutableIndexSet indexSetWithIndex:0]; [expected addIndex:3];
    CHECK([d.table.selectedRowIndexes isEqual:expected] && d.table.numberOfRows==5,12);
    [d.table selectRowIndexes:[NSIndexSet indexSetWithIndex:4] byExtendingSelection:YES];
    [d.patternClear performClick:nil];
    CHECK(d.table.selectedRowIndexes.count==1 && d.table.selectedRow==4 && !d.patternField.stringValue.length && !d.findRows.count,13);
    CHECK(NSMaxX(d.status.frame)<NSMinX(d.patternField.frame) && NSMaxX(d.patternField.frame)<NSMinX(d.patternClear.frame),14);
    d.patternField.stringValue=@"#upa*";
    [d showCopyStrip:YES];
    CHECK(d.patternField.hidden && d.patternClear.hidden,15);
    [d showCopyStrip:NO];
    CHECK(!d.patternField.hidden && !d.patternClear.hidden && [d.patternField.stringValue isEqualToString:@"#upa*"] && d.table.selectedRow==4,16);
    [d setListingMode:WBListingIcons];
    [d submitPattern:nil];
    CHECK(d.table.selectedRowIndexes.count==2 && ![d.table.selectedRowIndexes containsIndex:4],17);
    [d clearPatternFromControl:nil];
    CHECK(!d.table.selectedRowIndexes.count,18);
    puts("PASS native pattern controls + glob/extension/grapheme matcher + transfer visibility");
    return 0;
}}

