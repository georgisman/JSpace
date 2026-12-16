// Directory metadata only. File contents are never opened.
#include "Walk.h"
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <stddef.h>
#include <stdlib.h>
#include <limits.h>
#include <stdio.h>
#include <string.h>
#include <sys/attr.h>
#include <sys/stat.h>
#include <sys/vnode.h>
#include <unistd.h>

static int dot(const char *name) {
    return name[0] == '.' && (!name[1] || (name[1] == '.' && !name[2]));
}

static int single(int fd, const char *name, int32_t volume, void *ctx, JSpaceVisitor visit) {
    struct stat s;
    if (fstatat(fd, name, &s, AT_SYMLINK_NOFOLLOW)) {
        return errno == ENOENT || visit(ctx, name, JSPACE_UNREADABLE, 0, 0);
    }
    if (s.st_dev != volume) return 1;
    if (S_ISDIR(s.st_mode)) {
        return visit(ctx, name, (s.st_flags & SF_DATALESS) ? JSPACE_UNREADABLE : JSPACE_DIR, 0, 0);
    }
    if (!S_ISREG(s.st_mode)) return 1;
    return visit(ctx, name, JSPACE_FILE, s.st_blocks > 0 ? s.st_blocks * 512 : 0,
                 s.st_nlink > 1 ? s.st_ino : 0);
}

// Older filesystems may not support bulk attributes. Use a fresh descriptor
// because getattrlistbulk and readdir cannot be mixed on the same descriptor.
static int fallback(int fd, int32_t volume, void *ctx, JSpaceVisitor visit) {
    int copy = openat(fd, ".", O_DIRECTORY | O_RDONLY | O_CLOEXEC);
    if (copy == -1) return errno;
    DIR *dir = fdopendir(copy);
    if (!dir) { int err = errno; close(copy); return err; }
    int result = 0;
    for (;;) {
        errno = 0;
        struct dirent *entry = readdir(dir);
        if (!entry) { result = errno; break; }
        if (!dot(entry->d_name) && !single(copy, entry->d_name, volume, ctx, visit)) {
            result = ECANCELED;
            break;
        }
    }
    closedir(dir);
    return result;
}

// Attributes are packed to 4-byte alignment, even for 64-bit quantities.
// Unsupported fields are omitted. Inspect the returned mask for every record.
static int decode(const char *p, const char *end, int fd, int32_t volume,
                  void *ctx, JSpaceVisitor visit) {
#define GET(field) do { \
    if ((size_t)(end - p) < sizeof(field)) return -1; \
    memcpy(&(field), p, sizeof(field)); p += sizeof(field); \
} while(0)
    attribute_set_t a;
    GET(a);
    uint32_t err = 0, kind = 0, flags = 0, mount = 0, links = 0;
    uint64_t inode = 0;
    int64_t bytes = 0;
    if (a.commonattr & ATTR_CMN_ERROR) GET(err);
    if (!(a.commonattr & ATTR_CMN_NAME)) return visit(ctx, "", JSPACE_UNREADABLE, 0, 0);
    const char *ref = p;
    attrreference_t nameRef;
    GET(nameRef);
    if (nameRef.attr_dataoffset < 0 ||
        (size_t)nameRef.attr_dataoffset > (size_t)(end - ref)) return -1;
    const char *name = ref + nameRef.attr_dataoffset;
    if (!nameRef.attr_length || nameRef.attr_length > (size_t)(end - name) ||
        name[nameRef.attr_length - 1] != 0 || !*name) return -1;
    if (dot(name)) return 1;
    if (err || !(a.commonattr & ATTR_CMN_OBJTYPE)) return single(fd, name, volume, ctx, visit);

    GET(kind);
    if (kind != VREG && kind != VDIR) return 1;
    if (a.commonattr & ATTR_CMN_FLAGS) GET(flags);
    if (a.commonattr & ATTR_CMN_FILEID) GET(inode);
    if (a.dirattr & ATTR_DIR_MOUNTSTATUS) GET(mount);
    if (kind == VDIR) {
        if (mount & (DIR_MNTSTATUS_MNTPOINT | DIR_MNTSTATUS_TRIGGER)) return 1;
        return visit(ctx, name, (flags & SF_DATALESS) ? JSPACE_UNREADABLE : JSPACE_DIR, 0, 0);
    }
    if (!(a.fileattr & ATTR_FILE_LINKCOUNT) || !(a.fileattr & ATTR_FILE_ALLOCSIZE)) {
        return single(fd, name, volume, ctx, visit);
    }
    GET(links);
    GET(bytes);
    if (links > 1 && !inode) return single(fd, name, volume, ctx, visit);
    return visit(ctx, name, JSPACE_FILE, bytes > 0 ? bytes : 0, links > 1 ? inode : 0);
#undef GET
}

int jspace_list(const char *path, int32_t volume, void *ctx, JSpaceVisitor visit) {
    // Foundation can standardize /private/var back to /var. Expand the
    // canonical system aliases explicitly to keep O_NOFOLLOW_ANY intact.
    char real[PATH_MAX];
    if (!strncmp(path, "/var/", 5) || !strncmp(path, "/tmp/", 5) ||
        !strncmp(path, "/etc/", 5) || !strcmp(path, "/var") ||
        !strcmp(path, "/tmp") || !strcmp(path, "/etc")) {
        int n = snprintf(real, sizeof(real), "/private%s", path);
        if (n < 0 || (size_t)n >= sizeof(real)) return ENAMETOOLONG;
        path = real;
    }
    int fd = open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW_ANY);
    if (fd < 0) return errno;
    struct stat directory;
    if (fstat(fd, &directory)) { int err = errno; close(fd); return err; }
    if (directory.st_dev != volume) { close(fd); return EXDEV; }

    struct attrlist attrs = {
        .bitmapcount = ATTR_BIT_MAP_COUNT,
        .commonattr = ATTR_CMN_RETURNED_ATTRS | ATTR_CMN_ERROR | ATTR_CMN_NAME |
                      ATTR_CMN_OBJTYPE | ATTR_CMN_FLAGS | ATTR_CMN_FILEID,
        .dirattr = ATTR_DIR_MOUNTSTATUS,
        .fileattr = ATTR_FILE_LINKCOUNT | ATTR_FILE_ALLOCSIZE
    };
    _Alignas(8) char buffer[32768];
    int result = 0, first = 1;
    for (;;) {
        int n = getattrlistbulk(fd, &attrs, buffer, sizeof(buffer), 0);
        if (n == 0) break;
        if (n == -1) {
            if (errno == EINTR) continue;
            result = first ? fallback(fd, volume, ctx, visit) : errno;
            break;
        }
        first = 0;
        const char *p = buffer, *end = buffer + sizeof(buffer);
        for (int i = 0; i < n; ++i) {
            uint32_t size;
            if ((size_t)(end - p) < sizeof(size)) { result = EIO; break; }
            memcpy(&size, p, sizeof(size));
            if (size < sizeof(size) || size > (size_t)(end - p)) { result = EIO; break; }
            int more = decode(p + sizeof(size), p + size, fd, volume, ctx, visit);
            if (more <= 0) { result = more == 0 ? ECANCELED : EIO; break; }
            p += size;
        }
        if (result) break;
    }
    close(fd);
    return result;
}
