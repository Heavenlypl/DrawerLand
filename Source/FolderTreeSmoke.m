#define main wbTreeAppMain
#import "Workbench.m"
#undef main
#define REQUIRE(x) do { if(!(x)){ fprintf(stderr,"Folder tree smoke line %d: %s\n",__LINE__,#x); return 1; } } while(0)
static void spinForTree(BOOL (^ready)(void)){
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:8];
    while(!ready() && [deadline timeIntervalSinceNow]>0)
        [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
}
int main(void){
    @autoreleasepool {
        [NSApplication sharedApplication]; DLStart(@"pl");
        NSURL *temp=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
        NSURL *child=[temp URLByAppendingPathComponent:@"Alpha" isDirectory:YES];
        NSURL *grandchild=[child URLByAppendingPathComponent:@"Beta" isDirectory:YES];
        NSURL *sibling=[temp URLByAppendingPathComponent:@"Sibling" isDirectory:YES];
        NSFileManager *fm=NSFileManager.defaultManager;
        REQUIRE([fm createDirectoryAtURL:grandchild withIntermediateDirectories:YES attributes:nil error:nil]);
        REQUIRE([fm createDirectoryAtURL:sibling withIntermediateDirectories:YES attributes:nil error:nil]);
        Desk *desk=[Desk new], *another=[Desk new];
        NSView *surface=[[NSView alloc] initWithFrame:NSMakeRect(0,0,1100,780)];
        [desk buildIn:surface frame:NSMakeRect(5,5,700,535)];
        [another buildIn:surface frame:NSMakeRect(40,20,670,530)];
        desk.directory=grandchild;
        REQUIRE(desk.folderTree==nil && another.folderTree==nil);
        CGFloat original=NSWidth(desk.table.enclosingScrollView.frame);
        [desk toggleListerFolderTree:nil]; WBFolderTree *tree=desk.folderTree;
        REQUIRE(tree.visible && another.folderTree==nil);
        spinForTree(^BOOL{return tree.installedVolumes;});
        REQUIRE(tree.installedVolumes);
        // Insert deterministic fake mount; no network credentials or access.
        ++tree.revision;
        [tree installVolumes:@[@{@"url":temp,@"name":@"Fixture", @"remote":@YES}]];
        [tree revealURL:grandchild];
        WBFolderTreeNode *mount=tree.volumes.firstObject;
        REQUIRE([tree.outline isItemExpanded:tree.computer] && [tree.outline isItemExpanded:tree.shares]);
        REQUIRE(![tree.outline isItemExpanded:tree.local] && !tree.network.loading);
        REQUIRE([[(WBFolderTreeNode *)[tree.outline itemAtRow:tree.outline.selectedRow] url].path isEqual:grandchild.path]);
        spinForTree(^BOOL{return mount.loaded && mount.children.firstObject.loaded;});
        WBFolderTreeNode *deep=mount.children.firstObject.children.firstObject;
        REQUIRE([tree.outline isItemExpanded:mount] && mount.children.count==2);
        REQUIRE(!mount.children.lastObject.loading && !mount.children.lastObject.loaded);
        REQUIRE([[(WBFolderTreeNode *)[tree.outline itemAtRow:tree.outline.selectedRow] url].path isEqual:grandchild.path]);
        REQUIRE(deep && !deep.loading && !deep.loaded);
        __block NSURL *selected=nil;
        tree.openURL=^(NSURL *u){selected=u;};
        tree.outline.openItem(tree.network);
        REQUIRE([selected.absoluteString isEqual:@"workbench://network/smb"]);
        [tree revealURL:selected];
        REQUIRE([tree.outline itemAtRow:tree.outline.selectedRow]==tree.network);
        [desk cycleListingMode:nil]; [desk cycleListingMode:nil];
        REQUIRE(NSEqualRects(desk.iconScroll.frame,desk.table.enclosingScrollView.frame));
        CGFloat before=NSWidth(tree.scroll.frame); desk.folderTreeDivider.addWidth(49);
        REQUIRE(NSWidth(tree.scroll.frame)==before+49);
        [desk showCopyStrip:YES];
        REQUIRE(NSMinY(desk.table.enclosingScrollView.frame)==NSMinY(tree.scroll.frame));
        [desk showCopyStrip:NO];
        [desk toggleListerFolderTree:nil];
        REQUIRE(!tree.visible && tree.scroll.hidden && NSWidth(desk.table.enclosingScrollView.frame)==original);
        REQUIRE([fm removeItemAtURL:temp error:nil]);
        puts("Folder tree smoke: independent toggle, lazy path reveal, network URL, icon and transfer layout, resize passed.");
        return 0;
    }
}
