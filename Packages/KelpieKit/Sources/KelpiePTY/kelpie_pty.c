#include "kelpie_pty.h"

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <unistd.h>
#include <util.h>

static int close_on_exec(int fd) {
    int flags = fcntl(fd, F_GETFD);
    return flags < 0 ? -1 : fcntl(fd, F_SETFD, flags | FD_CLOEXEC);
}

static void close_all(int count, int *fds) {
    for (int i = 0; i < count; i++) close(fds[i]);
}

/// Runs in the child, so it calls only async-signal-safe functions and never returns.
static void child_exec(int slave, int error_pipe, int table_size, const char *path, char *const argv[],
                       char *const envp[], const char *cwd) {
    struct sigaction action = { .sa_handler = SIG_DFL };
    sigemptyset(&action.sa_mask);
    for (int sig = 1; sig < NSIG; sig++) {
        if (sig != SIGKILL && sig != SIGSTOP) sigaction(sig, &action, NULL);
    }
    if (setsid() < 0) goto fail;
    if (ioctl(slave, TIOCSCTTY, 0) < 0) goto fail;
    if (dup2(slave, 0) < 0 || dup2(slave, 1) < 0 || dup2(slave, 2) < 0) goto fail;
    for (int fd = 3; fd < table_size; fd++) {
        if (fd != error_pipe) close(fd);
    }
    if (cwd && chdir(cwd) < 0) goto fail;
    sigset_t none;
    sigemptyset(&none);
    sigprocmask(SIG_SETMASK, &none, NULL);
    execve(path, argv, envp);
fail:;
    int error = errno;
    write(error_pipe, &error, sizeof error);
    _exit(127);
}

int kelpie_pty_spawn(const char *path, char *const argv[], char *const envp[], const char *cwd,
                     unsigned short cols, unsigned short rows, int *master, pid_t *pid) {
    struct winsize size = { .ws_row = rows, .ws_col = cols };
    int primary, slave;
    if (openpty(&primary, &slave, NULL, NULL, &size) < 0) return errno;
    int pipe_fds[2];
    if (pipe(pipe_fds) < 0) {
        int error = errno;
        close_all(2, (int[]){ primary, slave });
        return error;
    }
    int all[] = { primary, slave, pipe_fds[0], pipe_fds[1] };
    if (close_on_exec(primary) < 0 || close_on_exec(pipe_fds[0]) < 0 || close_on_exec(pipe_fds[1]) < 0) {
        int error = errno;
        close_all(4, all);
        return error;
    }

    int table_size = getdtablesize();
    sigset_t everything, previous;
    sigfillset(&everything);
    sigprocmask(SIG_SETMASK, &everything, &previous);
    pid_t child = fork();
    if (child == 0) child_exec(slave, pipe_fds[1], table_size, path, argv, envp, cwd);
    int fork_error = errno;
    sigprocmask(SIG_SETMASK, &previous, NULL);
    if (child < 0) {
        close_all(4, all);
        return fork_error;
    }

    close(slave);
    close(pipe_fds[1]);
    int child_error = 0;
    ssize_t count;
    do {
        count = read(pipe_fds[0], &child_error, sizeof child_error);
    } while (count < 0 && errno == EINTR);
    close(pipe_fds[0]);
    if (count > 0) {
        while (waitpid(child, NULL, 0) < 0 && errno == EINTR) {}
        close(primary);
        return child_error;
    }
    *master = primary;
    *pid = child;
    return 0;
}
