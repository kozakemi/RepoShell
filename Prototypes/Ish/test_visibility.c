// Use the actual bridge mutexes and control functions. Hold a PTY write as if
// its control pipe filled while the Guest was parked, then request resume.
#include "RuntimeBridge.c"
#include <assert.h>
#include <errno.h>

static pthread_mutex_t test_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t test_changed = PTHREAD_COND_INITIALIZER;
static int writing, release_writer, resumed;
int ish_embed_session_write(ish_embed_session_t *session, const uint8_t *bytes, size_t length) {
    pthread_mutex_lock(&test_lock);
    writing = 1; pthread_cond_broadcast(&test_changed);
    while (!release_writer) pthread_cond_wait(&test_changed, &test_lock);
    pthread_mutex_unlock(&test_lock);
    return ISH_OK;
}
static void *writer(void *unused) {
    const uint8_t byte = 'x'; assert(gp_ish_write(7, &byte, 1) == ISH_OK); return NULL;
}
static void *resume_request(void *unused) {
    gp_ish_set_suspended(7, 0);
    pthread_mutex_lock(&test_lock); resumed = 1;
    pthread_cond_broadcast(&test_changed); pthread_mutex_unlock(&test_lock); return NULL;
}
int main(void) {
    interactive = (ish_embed_session_t *)(uintptr_t)1; interactive_token = 7;
    gp_ish_set_suspended(7, 1);
    pthread_t input_thread, resume_thread;
    assert(pthread_create(&input_thread, NULL, writer, NULL) == 0);
    pthread_mutex_lock(&test_lock);
    while (!writing) pthread_cond_wait(&test_changed, &test_lock);
    pthread_mutex_unlock(&test_lock);
    assert(pthread_create(&resume_thread, NULL, resume_request, NULL) == 0);
    struct timespec deadline; clock_gettime(CLOCK_REALTIME, &deadline); deadline.tv_sec += 2;
    pthread_mutex_lock(&test_lock);
    while (!resumed && pthread_cond_timedwait(&test_changed, &test_lock, &deadline) != ETIMEDOUT) {}
    int independent = resumed;
    // Always unblock/join, including on regression, so the test cannot hang CI.
    release_writer = 1; pthread_cond_broadcast(&test_changed); pthread_mutex_unlock(&test_lock);
    pthread_join(input_thread, NULL); pthread_join(resume_thread, NULL);
    assert(independent && "Resume must not wait for paused Guest input to drain");
    assert(visibility_token == 7 && requested_suspension == 0);
    gp_ish_set_suspended(6, 1); // A late old session cannot park the current one.
    assert(visibility_token == 7 && requested_suspension == 0);
    return 0;
}
