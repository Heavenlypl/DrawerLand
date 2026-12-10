#import <libproc.h>
#import <sys/proc_info.h>
#import <sys/mount.h>

static NSString *wbNextNumberedName(NSURL *url,NSURL *dir,NSError **err) {
    NSString *name=url.lastPathComponent,*extension=name.pathExtension;
    NSString *stem=extension.length?name.stringByDeletingPathExtension:name;
    for(NSUInteger i=1;i<=10000;i++) {
        NSString *candidate=[NSString stringWithFormat:@"%@ %lu",stem,(unsigned long)i];
        if(extension.length)candidate=[candidate stringByAppendingPathExtension:extension];
        NSURL *probe=[dir URLByAppendingPathComponent:candidate];
        struct stat occupied;
        if(lstat(probe.fileSystemRepresentation,&occupied)==0)continue;
        if(errno==ENOENT)return candidate;
        if(err)*err=wbFileError(errno,probe);
        return nil;
    }
    if(err)*err=copyError(DL(@"ui.transfer_no_free_name"));
    return nil;
}
static NSDictionary *wbTransferCard(NSURL *url,struct stat st,BOOL reported) {
    BOOL file=reported && S_ISREG(st.st_mode);
    UTType *type=file && url.pathExtension.length?[UTType typeWithFilenameExtension:url.pathExtension]:nil;
    BOOL preview=[type conformsToType:UTTypeImage] || [type conformsToType:UTTypePDF] ||
        [type conformsToType:UTTypeText] || [type conformsToType:UTTypeMovie] || [type conformsToType:UTTypeAudio];
    id date=reported?[NSDate dateWithTimeIntervalSince1970:st.st_mtimespec.tv_sec]:NSNull.null;
    id size=file && st.st_size>=0?@(st.st_size):NSNull.null;
    return @{@"url":url,@"date":date,@"size":size,@"preview":@(preview)};
}
static BOOL wbTransferPathUnchanged(NSURL *url,const struct stat *before) {
    struct stat now;
    if(lstat(url.fileSystemRepresentation,&now)!=0)return !before && errno==ENOENT;
    return before && wbSameIdentity(before,&now);
}
static NSError *wbUnderlyingPOSIX(NSError *error) {
    for(NSUInteger i=0;i<5 && error;i++) {
        if([error.domain isEqualToString:NSPOSIXErrorDomain])return error;
        id under=error.userInfo[NSUnderlyingErrorKey];
        error=[under isKindOfClass:NSError.class]?under:nil;
    }
    return nil;
}
static BOOL wbBusyError(NSError *error) {
    NSInteger code=wbUnderlyingPOSIX(error).code;
    return code==EBUSY || code==ETXTBSY || code==EAGAIN || code==EWOULDBLOCK;
}
static BOOL wbRetryError(NSError *error,BOOL moving) {
    NSInteger code=wbUnderlyingPOSIX(error).code;
    if(wbBusyError(error) || code==EINTR || code==ENOSPC || code==EDQUOT ||
       code==EACCES || code==EPERM || code==EROFS)return YES;
    if(moving)return NO; // an uncertain remote rename is never retried
    return code==ENETDOWN || code==ENETUNREACH || code==ETIMEDOUT || code==ECONNRESET ||
           code==ENOTCONN || code==ESTALE;
}
// Prove which local process has an open descriptor for this exact device+inode.
// An open descriptor is not evidence that the process caused the failure.
static NSString *wbVerifiedLocalOpeners(NSArray<NSURL *> *urls) {
    struct stat candidates[2]; NSUInteger count=0;
    for(NSURL *url in urls) {
        struct statfs fs; struct stat st;
        if(count==2)break;
        if(lstat(url.fileSystemRepresentation,&st)!=0 || !S_ISREG(st.st_mode) ||
           statfs(url.fileSystemRepresentation,&fs)!=0 || !(fs.f_flags&MNT_LOCAL) || !strcmp(fs.f_fstypename,"smbfs"))continue;
        candidates[count++]=st;
    }
    if(!count)return nil;
    int want=proc_listpids(PROC_UID_ONLY,getuid(),NULL,0);
    if(want<=0 || want>1<<20)return nil;
    NSMutableData *procs=[NSMutableData dataWithLength:(NSUInteger)want+64*sizeof(pid_t)];
    int got=proc_listpids(PROC_UID_ONLY,getuid(),procs.mutableBytes,(int)procs.length);
    pid_t *pids=procs.mutableBytes; NSMutableOrderedSet<NSString *> *verified=[NSMutableOrderedSet orderedSet];
    CFTimeInterval until=CACurrentMediaTime()+.30;
    for(int i=0;i<got/(int)sizeof(pid_t) && verified.count<4 && CACurrentMediaTime()<until;i++) {
        pid_t pid=pids[i]; if(pid<=0 || pid==getpid())continue;
        int need=proc_pidinfo(pid,PROC_PIDLISTFDS,0,NULL,0); if(need<=0 || need>1<<20)continue;
        NSMutableData *fdData=[NSMutableData dataWithLength:(NSUInteger)need];
        int nfd=proc_pidinfo(pid,PROC_PIDLISTFDS,0,fdData.mutableBytes,need);
        struct proc_fdinfo *fds=fdData.mutableBytes;
        BOOL hit=NO;
        for(int j=0;j<nfd/(int)sizeof(struct proc_fdinfo) && !hit && CACurrentMediaTime()<until;j++) {
            if(fds[j].proc_fdtype!=PROX_FDTYPE_VNODE)continue;
            struct vnode_fdinfo vnode;
            if(proc_pidfdinfo(pid,fds[j].proc_fd,PROC_PIDFDVNODEINFO,&vnode,sizeof vnode)!=sizeof vnode)continue;
            struct vinfo_stat v=vnode.pvi.vi_stat;
            for(NSUInteger k=0;k<count;k++) {
                struct stat st=candidates[k];
                if(v.vst_dev==(uint32_t)st.st_dev && v.vst_ino==st.st_ino &&
                   v.vst_birthtime==st.st_birthtimespec.tv_sec && v.vst_birthtimensec==st.st_birthtimespec.tv_nsec){hit=YES;break;}
            }
        }
        if(hit) {
            char name[256]={0};
            NSString *process=proc_name(pid,name,sizeof name)>0?[NSString stringWithUTF8String:name]:nil;
            if(process.length)[verified addObject:[NSString stringWithFormat:@"%@ (PID %ld)",process,(long)pid]];
        }
    }
    return verified.count?[verified.array componentsJoinedByString:@", "]:nil;
}
