#include "RuntimeBridge.h"
#include "ishembed.h"
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>
#include <pthread.h>
#include <stdatomic.h>

static ish_embed_instance_t *instance;
static pthread_mutex_t execution = PTHREAD_MUTEX_INITIALIZER;
static atomic_uint_fast64_t cancelled_token;
extern int gp_kernel_mount_shared(const char *);
extern int gp_kernel_stop_tree(void);
extern int gp_kernel_active_threads(void);
int gp_ish_active_threads(void) { return gp_kernel_active_threads(); }
void gp_ish_cancel(uint64_t token) { atomic_store(&cancelled_token,token); }
int gp_ish_mount_shared(const char *path) { return gp_kernel_mount_shared(path); }
static double now_ms(void) {
    struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1000.0 + t.tv_nsec / 1000000.0;
}
int gp_ish_boot(const char *rootfs) {
    ish_embed_boot_opts_t opts = {.rootfs_path = rootfs, .workdir = "/", .kernel_log_fd = -1};
    return ish_embed_boot(&opts, &instance);
}
int gp_ish_run(const char *script, unsigned timeout_ms, char *output,
               size_t capacity, int *truncated, uint64_t token) {
    if (!token || !capacity) return -1002;
    if (pthread_mutex_trylock(&execution)) return -1003;
    if (gp_kernel_active_threads()) { pthread_mutex_unlock(&execution); return -1001; }
    const char *argv[] = {"/bin/sh", "-c", script, NULL};
    const char *env[] = {"PATH=/usr/bin:/bin:/usr/sbin:/sbin", "HOME=/root",
        "LC_ALL=C", "GIT_TERMINAL_PROMPT=0", "GIT_PAGER=cat", NULL};
    ish_embed_spawn_opts_t opts = {.argv = argv, .cwd = "/", .envp = env,
        .merge_stderr_into_stdout = 1};
    ish_embed_session_t *session = NULL;
    output[0] = 0; *truncated = 0;
    int rc = ish_embed_spawn(instance, &opts, &session);
    if (rc != ISH_OK) { pthread_mutex_unlock(&execution); return rc; }
    // No interactive stdin in this evaluation lane. EOF also prevents an
    // accidental credential prompt from holding the lease indefinitely.
    ish_embed_session_close_stdin(session);
    double deadline = now_ms() + timeout_ms;
    int expired = 0, was_cancelled = 0, exited = 0, stopping = 0;
    int result = -1001; size_t used = 0;
    while (1) {
        uint8_t *buf = NULL; size_t len = 0; int kind = 0;
        uint64_t seq = 0; int32_t code = 0, signal = 0;
        rc = ish_embed_session_read(session, 50, &buf, &len, &kind, &seq, &code, &signal);
        if (rc == ISH_OK && kind == 3) {
            exited=1; result=signal ? 128+signal : code;
            // Even successful parent exit may leave detached descendants.
            if (!stopping) { stopping=1; deadline=now_ms()+5000; }
        }
        if (rc == ISH_OK && len) {
            size_t take = len < capacity - used - 1 ? len : capacity - used - 1;
            memcpy(output + used, buf, take); used += take; output[used] = 0;
            if (take != len) *truncated = 1;
        }
        ish_embed_free(buf);
        if (rc != ISH_OK && rc != ISH_ERR_TIMEOUT) {
            ish_embed_session_close(session); pthread_mutex_unlock(&execution); return -1001;
        }
        int cancel=atomic_load(&cancelled_token)==token;
        if (!stopping && (cancel || now_ms()>=deadline)) {
            stopping=1; expired=!cancel; was_cancelled=cancel; deadline=now_ms()+5000;
        }
        if (stopping) {
            int active=gp_kernel_stop_tree();
            if (exited && active==0) {
                ish_embed_session_close(session); pthread_mutex_unlock(&execution);
                return was_cancelled ? -1004 : expired ? -1000 : result;
            }
            if (now_ms()>=deadline) {
                ish_embed_session_close(session); pthread_mutex_unlock(&execution); return -1001;
            }
        }
    }
}

extern int gp_kernel_mount_at(const char *, const char *);
extern int gp_kernel_unmount_shares(void);
extern int gp_kernel_install_package(const char *, const char *);
static pthread_mutex_t controls = PTHREAD_MUTEX_INITIALIZER;
static ish_embed_session_t *interactive;
static atomic_uint_fast64_t interactive_token;
// Visibility must never wait for a pipe writer holding controls while the
// Guest is parked. The main thread requests resume through this independent lock.
static pthread_mutex_t visibility = PTHREAD_MUTEX_INITIALIZER;
static uint64_t visibility_token;
static int requested_suspension;
extern int gp_kernel_pause_tree(void);
extern void gp_kernel_resume_tree(void);
void gp_ish_set_suspended(uint64_t token,int paused) {
    pthread_mutex_lock(&visibility);
    if (!atomic_load(&interactive_token) || interactive_token==token) { visibility_token=token; requested_suspension=!!paused; }
    pthread_mutex_unlock(&visibility);
}
int gp_ish_install_package(const char *path, const char *name) {
    if (pthread_mutex_trylock(&execution)) return -1003;
    int rc=gp_kernel_install_package(path,name);
    pthread_mutex_unlock(&execution); return rc;
}
int gp_ish_write(uint64_t token,const uint8_t *data,size_t length) {
    // Bound each input frame, including pasted text. The app chunks pastes.
    if (length>4096) return -1002;
    pthread_mutex_lock(&controls);
    int rc=interactive && interactive_token==token ? ish_embed_session_write(interactive,data,length) : -1003;
    pthread_mutex_unlock(&controls); return rc;
}
int gp_ish_resize(uint64_t token,unsigned rows,unsigned cols) {
    if (!rows || !cols || rows>1000 || cols>1000) return -1002;
    pthread_mutex_lock(&controls);
    int rc=interactive && interactive_token==token ? ish_embed_session_resize(interactive,rows,cols,0,0) : -1003;
    pthread_mutex_unlock(&controls); return rc;
}
int gp_ish_interrupt(uint64_t token) {
    pthread_mutex_lock(&controls);
    int rc=interactive && interactive_token==token ? ish_embed_session_signal(interactive,2) : -1003;
    pthread_mutex_unlock(&controls); return rc;
}
// Filled by the Swift app. Returns 0 when username and secret are written.
extern int gp_lookup_git_credential(const char *request, char *username, size_t user_cap, char *secret, size_t secret_cap);
extern int gp_prepare_ssh_identity(const char *directory);
extern int gp_prepare_ssh_trust(char *directory, size_t capacity);

static atomic_int credential_stop;
static pthread_t credential_thread;
static int credential_started;
static char credential_dir[PATH_MAX];
static char credential_helper_env[80];
static char credential_ssh_env[80];

static const char credential_helper[] =
    "#!/bin/sh\n"
    "if [ \"$1\" != get ]; then exit 0; fi\n"
    "dir=/reposhell-cred\n"
    "[ -d \"$dir\" ] || exit 1\n"
    "i=0\n"
    "while ! mkdir \"$dir/lock\" 2>/dev/null; do\n"
    "  i=$((i+1)); [ \"$i\" -gt 100 ] && exit 1; sleep 0.05\n"
    "done\n"
    "trap 'rmdir \"$dir/lock\" 2>/dev/null' EXIT INT TERM\n"
    "rm -f \"$dir/response\" \"$dir/request\"\n"
    "cat > \"$dir/request.partial\" || exit 1\n"
    "mv \"$dir/request.partial\" \"$dir/request\" || exit 1\n"
    "i=0\n"
    "while [ ! -f \"$dir/response\" ]; do\n"
    "  i=$((i+1)); [ \"$i\" -gt 160 ] && exit 1; sleep 0.05\n"
    "done\n"
    "if [ ! -s \"$dir/response\" ]; then rm -f \"$dir/response\" \"$dir/request\"; exit 1; fi\n"
    "cat \"$dir/response\"\n"
    "rm -f \"$dir/response\" \"$dir/request\"\n";

static const char ssh_command[] =
    "#!/bin/sh\n"
    "if [ -f /reposhell-cred/pass ]; then\n"
    "  SSH_ASKPASS=/reposhell-cred/askpass SSH_ASKPASS_REQUIRE=force DISPLAY=reposhell\n"
    "  export SSH_ASKPASS SSH_ASKPASS_REQUIRE DISPLAY\n"
    "fi\n"
    "if [ -f /reposhell-cred/id ]; then\n"
    "  exec ssh -i /reposhell-cred/id -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/reposhell-ssh-trust/known_hosts \"$@\"\n"
    "fi\n"
    "exec ssh -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/reposhell-ssh-trust/known_hosts \"$@\"\n";

static const char ssh_askpass[] =
    "#!/bin/sh\n"
    "cat /reposhell-cred/pass\n";

static int credential_write(const char *path, const char *text, mode_t mode) {
    int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW | O_CLOEXEC, mode);
    if (fd < 0) return -1;
    size_t length = strlen(text), wrote = 0;
    while (wrote < length) {
        ssize_t n = write(fd, text + wrote, length - wrote);
        if (n <= 0) { close(fd); return -1; }
        wrote += (size_t)n;
    }
    close(fd);
    return 0;
}

static void credential_wipe(void *memory, size_t count) {
    volatile unsigned char *bytes = memory;
    while (count--) *bytes++ = 0;
}

static void credential_remove_dir(void) {
    if (!credential_dir[0]) return;
    char path[PATH_MAX];
    const char *names[] = {"helper", "ssh-cmd", "askpass", "id", "pass", "known_hosts", "request", "request.partial", "response", "response.partial", "lock"};
    for (size_t i = 0; i < sizeof names / sizeof names[0]; i++) {
        snprintf(path, sizeof path, "%s/%s", credential_dir, names[i]);
        unlink(path);
        rmdir(path);
    }
    rmdir(credential_dir);
    credential_dir[0] = 0;
}

static void *credential_server(void *unused) {
    (void)unused;
    char request[PATH_MAX], response[PATH_MAX], response_tmp[PATH_MAX];
    snprintf(request, sizeof request, "%s/request", credential_dir);
    snprintf(response, sizeof response, "%s/response", credential_dir);
    snprintf(response_tmp, sizeof response_tmp, "%s/response.partial", credential_dir);
    while (!atomic_load(&credential_stop)) {
        if (access(request, F_OK) != 0) { usleep(50000); continue; }
        int input = open(request, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
        if (input < 0) { usleep(50000); continue; }
        char body[8192];
        size_t used = 0;
        ssize_t n;
        while (used + 1 < sizeof body && (n = read(input, body + used, sizeof body - 1 - used)) > 0) used += (size_t)n;
        close(input);
        unlink(request);
        body[used] = 0;
        char username[512], secret[2048];
        username[0] = secret[0] = 0;
        int found = used > 0 && used + 1 < sizeof body
            && gp_lookup_git_credential(body, username, sizeof username, secret, sizeof secret) == 0;
        int output = open(response_tmp, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW | O_CLOEXEC, 0600);
        if (output >= 0) {
            if (found) dprintf(output, "username=%s\npassword=%s\n", username, secret);
            close(output);
            rename(response_tmp, response);
        }
        credential_wipe(username, sizeof username);
        credential_wipe(secret, sizeof secret);
        credential_wipe(body, sizeof body);
    }
    return NULL;
}

static void credential_stop_thread(void) {
    if (!credential_started) return;
    atomic_store(&credential_stop, 1);
    pthread_join(credential_thread, NULL);
    credential_started = 0;
}

// Best effort. A missing mount leaves local Git usable and remote Git unauthenticated.
static void credential_begin(void) {
    credential_stop = 0;
    credential_dir[0] = 0;
    const char *tmp = getenv("TMPDIR");
    if (!tmp || !tmp[0]) tmp = "/tmp";
    char base[PATH_MAX];
    snprintf(base, sizeof base, "%s", tmp);
    size_t base_len = strlen(base);
    while (base_len > 1 && base[base_len - 1] == '/') base[--base_len] = 0;
    if (snprintf(credential_dir, sizeof credential_dir, "%s/reposhell-cred-XXXXXX", base) >= (int)sizeof credential_dir) {
        credential_dir[0] = 0; return;
    }
    if (!mkdtemp(credential_dir)) { credential_dir[0] = 0; return; }
    chmod(credential_dir, 0700);
    // iOS TMPDIR often differs from the path F_GETPATH reports (/var versus
    // /private/var, or a trailing slash). The share check requires the exact
    // opened path, so mount the canonical one.
    int probe = open(credential_dir, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (probe >= 0) {
        char actual[PATH_MAX];
        if (fcntl(probe, F_GETPATH, actual) == 0 && actual[0] == '/' && strlen(actual) < sizeof credential_dir)
            memcpy(credential_dir, actual, strlen(actual) + 1);
        close(probe);
    }
    char helper[PATH_MAX];
    if (snprintf(helper, sizeof helper, "%s/helper", credential_dir) >= (int)sizeof helper) {
        credential_remove_dir(); return;
    }
    char command[PATH_MAX], askpass[PATH_MAX];
    if (snprintf(command, sizeof command, "%s/ssh-cmd", credential_dir) >= (int)sizeof command
        || snprintf(askpass, sizeof askpass, "%s/askpass", credential_dir) >= (int)sizeof askpass
        || credential_write(helper, credential_helper, 0755)
        || credential_write(command, ssh_command, 0755)
        || credential_write(askpass, ssh_askpass, 0755)) {
        credential_remove_dir(); return;
    }
    gp_prepare_ssh_identity(credential_dir);
    char trust[PATH_MAX];
    if (gp_prepare_ssh_trust(trust, sizeof trust) || gp_kernel_mount_at(trust, "/reposhell-ssh-trust")) {
        credential_remove_dir(); return;
    }
    if (gp_kernel_mount_at(credential_dir, "/reposhell-cred")) { credential_remove_dir(); return; }
    if (pthread_create(&credential_thread, NULL, credential_server, NULL)) return;
    credential_started = 1;
}

int gp_ish_shell_managed(const char *workspace,const char *gitdata,unsigned rows,
    unsigned cols,uint64_t token,gp_ish_output output,gp_ish_transition transition,void *context) {
    if (!token || !workspace || !output) return -1002;
    if (pthread_mutex_trylock(&execution)) return -1003;
    int rc=-1001;
    if (gp_kernel_active_threads()) goto done;
    rc=gp_kernel_unmount_shares(); if (rc) goto done;
    rc=gp_kernel_mount_at(workspace,"/shared"); if (rc) goto unmount;
    if (gitdata && *gitdata) { rc=gp_kernel_mount_at(gitdata,"/gitdata"); if (rc) goto unmount; }
    credential_begin();
    snprintf(credential_helper_env, sizeof credential_helper_env, "GIT_CONFIG_VALUE_3=%s",
        credential_started ? "!/bin/sh /reposhell-cred/helper" : "");
    snprintf(credential_ssh_env, sizeof credential_ssh_env, "GIT_SSH_COMMAND=%s",
        credential_started ? "/bin/sh /reposhell-cred/ssh-cmd" : "/bin/false");
    if (atomic_load(&cancelled_token)==token) { rc=-1004; goto unmount; }
    const char *argv[]={"/bin/sh","-i",NULL};
    const char *env[]={"PATH=/usr/bin:/bin:/usr/sbin:/sbin","HOME=/root",
        "TERM=xterm-256color","LANG=C.UTF-8","LC_ALL=C.UTF-8","GIT_PAGER=less",
        "GIT_TERMINAL_PROMPT=0",
        credential_ssh_env,
        "PS1=\\w \\$ ", "GIT_CONFIG_COUNT=5",
        "GIT_CONFIG_KEY_0=safe.directory", "GIT_CONFIG_VALUE_0=/shared",
        "GIT_CONFIG_KEY_1=safe.directory", "GIT_CONFIG_VALUE_1=/gitdata/.git",
        // Empty helper clears inherited stores. The next one asks the host.
        // Nothing is written into the repository config.
        "GIT_CONFIG_KEY_2=credential.helper", "GIT_CONFIG_VALUE_2=",
        "GIT_CONFIG_KEY_3=credential.helper", credential_helper_env,
        "GIT_CONFIG_KEY_4=credential.useHttpPath", "GIT_CONFIG_VALUE_4=true",
        gitdata && *gitdata ? "GIT_DIR=/gitdata/.git" : "GITLING_WORKSPACE=/shared",
        gitdata && *gitdata ? "GIT_WORK_TREE=/shared" : "GITLING_METADATA=/shared/.git",NULL};
    ish_embed_spawn_opts_t opts={.argv=argv,.cwd="/shared",.envp=env,.allocate_tty=1,
        .merge_stderr_into_stdout=1,.init_rows=rows ? rows : 24,.init_cols=cols ? cols : 80};
    ish_embed_session_t *session=NULL;
    rc=ish_embed_spawn(instance,&opts,&session); if (rc) goto unmount;
    pthread_mutex_lock(&controls);
    pthread_mutex_lock(&visibility);
    interactive=session; interactive_token=token;
    pthread_mutex_unlock(&visibility);
    pthread_mutex_unlock(&controls);
    int exited=0,stopping=0,pausing=0,paused=0; double deadline=0;
    for (;;) {
        uint8_t *buf=NULL; size_t len=0; int kind=0; uint64_t seq=0; int32_t code=0,sig=0;
        int read_rc=ish_embed_session_read(session,30,&buf,&len,&kind,&seq,&code,&sig);
        if (len) output(buf,len,context);
        ish_embed_free(buf);
        if (read_rc==ISH_OK && kind==3) { exited=1; rc=sig ? 128+sig : code; }
        if (!stopping && (exited || atomic_load(&cancelled_token)==token || (read_rc && read_rc!=ISH_ERR_TIMEOUT))) {
            stopping=1; deadline=now_ms()+5000;
        }
        if (transition) {
            pthread_mutex_lock(&visibility);
            int want_pause=visibility_token==token && requested_suspension;
            pthread_mutex_unlock(&visibility);
            if (!stopping && (want_pause || pausing) && !paused) {
                pausing=1;
                if (gp_kernel_pause_tree()) {
                    if (transition(1,context)==0) { paused=1; pausing=0; }
                }
            }
            if (paused && (stopping || !want_pause)) {
                if (transition(0,context)!=0) continue;
                gp_kernel_resume_tree(); paused=0;
                if (stopping) deadline=now_ms()+5000;
            }
        }
        if (stopping) {
            if (pausing) { gp_kernel_resume_tree(); pausing=0; }
            int active=gp_kernel_stop_tree();
            if (exited && !active) break;
            // Keep the repository lease on an unconfirmed exit. No new shell
            // may start until app restart, even if the leader already exited.
            if (now_ms()>=deadline) { rc=-1001; break; }
        }
    }
    pthread_mutex_lock(&controls);
    pthread_mutex_lock(&visibility);
    interactive=NULL; interactive_token=0;
    pthread_mutex_unlock(&visibility);
    pthread_mutex_unlock(&controls);
    ish_embed_session_close(session);
    credential_stop_thread();
    if (rc==-1001 || gp_kernel_active_threads()) { rc=-1001; goto done; }
unmount:
    credential_stop_thread();
    if (gp_kernel_unmount_shares()) rc=-1001;
    else credential_remove_dir();
done:
    pthread_mutex_unlock(&execution); return rc;
}

int gp_ish_shell(const char *workspace,const char *gitdata,unsigned rows,
    unsigned cols,uint64_t token,gp_ish_output output,void *context) {
    return gp_ish_shell_managed(workspace,gitdata,rows,cols,token,output,NULL,context);
}
