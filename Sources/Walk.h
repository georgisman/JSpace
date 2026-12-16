#ifndef JSPACE_WALK_H
#define JSPACE_WALK_H

#include <stdint.h>

// name is borrowed until the visitor returns. A zero linkID means no
// deduplication is needed. A visitor returning zero stops enumeration.
enum { JSPACE_FILE = 1, JSPACE_DIR = 2, JSPACE_UNREADABLE = 3 };
typedef int (*JSpaceVisitor)(void *context, const char *name, int type,
                            int64_t allocation, uint64_t linkID);
int jspace_list(const char *path, int32_t volume, void *context, JSpaceVisitor visitor);

#endif
