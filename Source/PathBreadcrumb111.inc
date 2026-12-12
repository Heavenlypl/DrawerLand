-(void)revealPathEditor {
    if(self.pathEditing)return;
    self.pathEditing=YES;
    self.pathCrumbs.hidden=YES;
    self.pathView.textColor=self.pathInk;
    self.pathView.stringValue=self.directory.isFileURL?(self.directory.path?:@""):@"";
}
-(void)resetPathPresentation {
    self.pathEditing=NO;
    BOOL file=self.directory.isFileURL;
    self.pathView.textColor=file?NSColor.clearColor:self.pathInk;
    self.pathView.stringValue=file?(self.directory.path?:@""):@"";
    self.pathView.toolTip=file?self.directory.path:nil;
    [self refreshPathBreadcrumbs];
}
-(WBPathCrumbButton *)pathButton:(NSString *)title URL:(NSURL *)url collapsed:(NSArray<NSURL *> *)folded {
    WBPathCrumbButton *button=[[WBPathCrumbButton alloc] initWithFrame:NSZeroRect];
    button.title=title; button.bordered=NO;
    button.alignment=NSTextAlignmentLeft;
    button.cell.lineBreakMode=NSLineBreakByTruncatingTail;
    button.font=self.pathView.font;
    button.contentTintColor=self.pathInk;
    button.folderURL=url; button.collapsedURLs=folded;
    button.target=self; button.action=@selector(openPathCrumb:);
    button.toolTip=url.path?:self.directory.path;
    return button;
}
-(void)addBreadcrumbButton:(WBPathCrumbButton *)button x:(CGFloat *)x width:(CGFloat)w {
    button.frame=NSMakeRect(*x,3,MAX(1,w),22);
    [self.pathCrumbs addSubview:button]; *x+=w;
}
-(CGFloat)desiredPathCrumbWidth:(NSString *)label {
    CGFloat w=[label sizeWithAttributes:@{NSFontAttributeName:self.pathView.font}].width;
    return ceil(w)+11;
}
-(void)refreshPathBreadcrumbs {
    if(!self.pathCrumbs)return;
    self.pathCrumbs.hidden=self.pathEditing || !self.directory.isFileURL;
    if(self.pathCrumbs.hidden)return;
    self.pathCrumbs.subviews=@[];
    NSArray<NSString *> *parts=self.directory.path.pathComponents;
    if(!parts.count)return;
    NSMutableArray<NSURL *> *urls=[NSMutableArray array];
    NSMutableArray<NSString *> *labels=[NSMutableArray array];
    NSString *path=@"";
    for(NSString *part in parts){
        path=[path stringByAppendingPathComponent:part];
        [urls addObject:[NSURL fileURLWithPath:path isDirectory:YES]];
        [labels addObject:[part isEqualToString:@"/"]?DL(@"ui.drive_2"):part];
    }
    CGFloat x=7, room=MAX(0,NSWidth(self.pathCrumbs.superview.bounds)-x-38);
    if(room<=0)return;
    NSMutableArray<NSNumber *> *widths=[NSMutableArray array];
    CGFloat full=0;
    for(NSUInteger i=0;i<labels.count;i++){
        NSString *label=i?[@"› " stringByAppendingString:labels[i]]:labels[i];
        CGFloat w=[self desiredPathCrumbWidth:label]; [widths addObject:@(w)]; full+=w;
    }
    if(full<=room || labels.count<=2){
        for(NSUInteger i=0;i<labels.count;i++){
            NSString *label=i?[@"› " stringByAppendingString:labels[i]]:labels[i];
            CGFloat w=full<=room?widths[i].doubleValue:(i==0&&labels.count==2?MIN(widths[i].doubleValue,room*.42):room);
            [self addBreadcrumbButton:[self pathButton:label URL:urls[i] collapsed:nil] x:&x width:w];
            room-=w;
        }
        return;
    }
    CGFloat root=MIN(widths.firstObject.doubleValue,room*.24);
    CGFloat collapsed=MIN([self desiredPathCrumbWidth:@"› …"],room*.26);
    [self addBreadcrumbButton:[self pathButton:labels.firstObject URL:urls.firstObject collapsed:nil] x:&x width:root];
    NSArray<NSURL *> *folded=[urls subarrayWithRange:NSMakeRange(1,urls.count-2)];
    [self addBreadcrumbButton:[self pathButton:@"› …" URL:nil collapsed:folded] x:&x width:collapsed];
    [self addBreadcrumbButton:[self pathButton:[@"› " stringByAppendingString:labels.lastObject] URL:urls.lastObject collapsed:nil] x:&x width:MIN(widths.lastObject.doubleValue,room-root-collapsed)];
}
-(void)openPathCrumb:(WBPathCrumbButton *)sender {
    if(sender.collapsedURLs.count){
        NSMenu *menu=[NSMenu new];
        for(NSURL *url in sender.collapsedURLs){
            NSMenuItem *item=[[NSMenuItem alloc] initWithTitle:url.lastPathComponent action:@selector(openCollapsedCrumb:) keyEquivalent:@""];
            item.representedObject=url; item.target=self; item.toolTip=url.path; [menu addItem:item];
        }
        [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,NSMinY(sender.bounds)) inView:sender];
        return;
    }
    [self openPathCrumbURL:sender.folderURL];
}
-(void)openCollapsedCrumb:(NSMenuItem *)sender { [self openPathCrumbURL:sender.representedObject]; }
-(void)openPathCrumbURL:(NSURL *)url {
    if(!url)return;
    [self.window makeFirstResponder:self.table];
    [self navigate:url remember:YES completion:nil];
}
