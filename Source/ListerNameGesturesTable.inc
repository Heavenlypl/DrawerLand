-(NSRect)visibleNameRectForRow:(NSInteger)row {
    if(row<0 || row>=self.numberOfRows)return NSZeroRect;
    NSInteger col=[self columnWithIdentifier:@"name"];
    if(col<0)return NSZeroRect;
    NSRect cellRect=[self frameOfCellAtColumn:col row:row];
    NSTableCellView *view=[self viewAtColumn:col row:row makeIfNecessary:NO];
    NSTextField *field=[view isKindOfClass:NSTableCellView.class]?view.textField:nil;
    NSRect nameRect=NSZeroRect; NSString *name=nil; NSFont *font=nil;
    if(field){
        name=field.stringValue; font=field.font;
        nameRect=[self convertRect:[field.cell titleRectForBounds:field.bounds] fromView:field];
    } else if(self.listerNameAtRow && self.listerNameFontAtRow){
        // Off-screen rows can participate while the marquee autoscrolls.
        // Match the name cell geometry without creating off-screen AppKit views.
        name=self.listerNameAtRow(row); font=self.listerNameFontAtRow(row);
        const CGFloat h=ceil(font.ascender-font.descender+font.leading)+3;
        nameRect=NSMakeRect(NSMinX(cellRect)+33,NSMidY(cellRect)-h/2,MAX(0,NSWidth(cellRect)-42),h);
    }
    if(!name.length || !font || NSIsEmptyRect(nameRect))return NSZeroRect;
    CGFloat width=MIN(NSWidth(nameRect),ceil([name sizeWithAttributes:@{NSFontAttributeName:font}].width));
    if(field.alignment==NSTextAlignmentRight) nameRect.origin.x=NSMaxX(nameRect)-width;
    if(field.alignment==NSTextAlignmentCenter) nameRect.origin.x=NSMidX(nameRect)-width/2;
    nameRect.size.width=width;
    return NSIntersectionRect(nameRect,cellRect);
}
-(NSInteger)nameRowAtPoint:(NSPoint)point {
    if(!NSPointInRect(point,self.visibleRect))return -1;
    NSInteger row=[self rowAtPoint:point];
    return NSPointInRect(point,[self visibleNameRectForRow:row])?row:-1;
}
-(BOOL)canDragRowsWithIndexes:(NSIndexSet *)rows atPoint:(NSPoint)point {
    return [self nameRowAtPoint:point]>=0 && [super canDragRowsWithIndexes:rows atPoint:point];
}
-(void)setNameDropFeedbackForRow:(NSInteger)row {
    self.draggingDestinationFeedbackStyle=row<0?NSTableViewDraggingDestinationFeedbackStyleRegular:NSTableViewDraggingDestinationFeedbackStyleNone;
    self.nameDropOverlay=wbListOverlay(self,self.nameDropOverlay,[self visibleNameRectForRow:row],YES);
}
-(void)reloadData {
    ++self.nameRowsRevision;
    [self setNameDropFeedbackForRow:-1];
    [super reloadData];
}
-(void)selectNameMarqueeFrom:(NSPoint)start to:(NSPoint)point baseline:(NSIndexSet *)baseline modifiers:(NSEventModifierFlags)mods {
    NSRect box=NSMakeRect(MIN(start.x,point.x),MIN(start.y,point.y),MAX(1,fabs(point.x-start.x)),MAX(1,fabs(point.y-start.y)));
    self.nameMarqueeOverlay=wbListOverlay(self,self.nameMarqueeOverlay,box,NO);
    NSMutableIndexSet *rows=[NSMutableIndexSet indexSet];
    NSRange range=[self rowsInRect:box];
    if(range.location!=NSNotFound && range.length){
        for(NSUInteger i=range.location,end=MIN(self.numberOfRows,NSMaxRange(range));i<end;i++)
            if(NSIntersectsRect(box,[self visibleNameRectForRow:(NSInteger)i]))[rows addIndex:i];
    }
    if(mods&NSEventModifierFlagCommand){
        NSMutableIndexSet *combined=[baseline mutableCopy];
        [rows enumerateIndexesUsingBlock:^(NSUInteger i,BOOL *stop){
            if([baseline containsIndex:i])[combined removeIndex:i]; else [combined addIndex:i];
        }];
        rows=combined;
    } else if(mods&NSEventModifierFlagShift)[rows addIndexes:baseline];
    if(![self.selectedRowIndexes isEqual:rows])[self selectRowIndexes:rows byExtendingSelection:NO];
}
-(void)mouseDown:(NSEvent *)initial {
    NSPoint from=[self convertPoint:initial.locationInWindow fromView:nil];
    if([self nameRowAtPoint:from]>=0 || (initial.modifierFlags&NSEventModifierFlagControl)){
        [super mouseDown:initial]; return;
    }
    NSIndexSet *baseline=[self.selectedRowIndexes copy];
    const NSUInteger revision=self.nameRowsRevision;
    BOOL marquee=NO,cancel=NO; NSEvent *last=nil;
    for(;;){
        NSEventMask mask=NSEventMaskLeftMouseDragged|NSEventMaskLeftMouseUp|NSEventMaskKeyDown;
        NSEvent *event=[NSApp nextEventMatchingMask:mask untilDate:marquee?[NSDate dateWithTimeIntervalSinceNow:.035]:NSDate.distantFuture
            inMode:NSEventTrackingRunLoopMode dequeue:YES];
        if(!self.window || self.nameRowsRevision!=revision){cancel=YES;break;}
        if(event.type==NSEventTypeLeftMouseUp){
            if(!marquee){
                // The native click, including a double click or modifier-only selection,
                // remains unchanged. The queued up event cannot start a file drag.
                [NSApp postEvent:event atStart:YES]; [super mouseDown:initial];
            } else {
                [self selectNameMarqueeFrom:from to:[self convertPoint:event.locationInWindow fromView:nil]
                     baseline:baseline modifiers:initial.modifierFlags];
            }
            break;
        }
        if(event.type==NSEventTypeKeyDown){
            if(event.keyCode==53){cancel=YES;break;}
            continue;
        }
        if(event.type==NSEventTypeLeftMouseDragged)last=event;
        if(!last)continue;
        NSPoint point=[self convertPoint:last.locationInWindow fromView:nil];
        if(!marquee && hypot(point.x-from.x,point.y-from.y)<3)continue;
        if(!marquee){marquee=YES;[self.window makeFirstResponder:self];}
        [self autoscroll:last];
        point=[self convertPoint:last.locationInWindow fromView:nil];
        [self selectNameMarqueeFrom:from to:point baseline:baseline modifiers:initial.modifierFlags];
    }
    [self.nameMarqueeOverlay removeFromSuperview]; self.nameMarqueeOverlay=nil;
    if(cancel && marquee && revision==self.nameRowsRevision)
        [self selectRowIndexes:baseline byExtendingSelection:NO];
}
