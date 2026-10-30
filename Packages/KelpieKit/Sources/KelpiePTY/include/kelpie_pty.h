#ifndef KELPIE_PTY_H
#define KELPIE_PTY_H

#include <sys/types.h>

/// Returns 0, or the errno of the failed step, also from the child before exec. `cwd` may be NULL.
int kelpie_pty_spawn(const char *path, char *const argv[], char *const envp[], const char *cwd,
                     unsigned short cols, unsigned short rows, int *master, pid_t *pid);

#endif
