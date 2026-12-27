// Optional statistical profile of the active page. Record only offsets
// into the chosen Forth image, with the same P64 format as page-sample.js.
#include "vm.h"
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/time.h>
#include <sys/ucontext.h>

enum { MAX_SAMPLES = 131072 };
struct sample { uint32_t pc, lr, ip; };
static struct sample samples[MAX_SAMPLES];
static volatile sig_atomic_t count, armed;
static uintptr_t code, image;
static uint32_t size;
static uint64_t start, last;

static inline uint64_t ticks(void) {
    uint64_t value;
    __asm__ volatile("mrs %0,cntvct_el0" : "=r"(value));
    return value;
}

static void record(int signal, siginfo_t *info, void *context) {
    (void)signal;
    (void)info;
    if (!armed || count >= MAX_SAMPLES) return;
    const _STRUCT_ARM_THREAD_STATE64 *r = &((ucontext_t *)context)->uc_mcontext->__ss;
    // VM stubs in the prefix use negative Forth offsets, encoded modulo 2^32.
    if (r->__pc - code + PREFIX >= PREFIX + PAGE_CODE) return;
    uint32_t lr = r->__lr - code + PREFIX < PREFIX + PAGE_CODE ? r->__lr - code : 0;
    uintptr_t ip = r->__x[21];
    if (ip - image < size) ip -= image;
    samples[count++] = (struct sample){ r->__pc - code, lr, ip < size ? ip : 0 };
    last = ticks();
}

static void timer(int micros) {
    struct itimerval interval = { {0, micros}, {0, micros} };
    if (setitimer(ITIMER_REAL, &interval, NULL)) {
        perror("setitimer");
        exit(1);
    }
}

void sample_start(VM *vm) {
    if (armed) abort();
    struct sigaction sa = { .sa_sigaction = record, .sa_flags = SA_SIGINFO | SA_RESTART };
    sigemptyset(&sa.sa_mask);
    if (sigaction(SIGALRM, &sa, NULL)) {
        perror("sigaction");
        exit(1);
    }
    code = (uintptr_t)vm->code;
    image = (uintptr_t)vm->image;
    size = vm->size;
    count = 0;
    start = last = ticks();
    armed = 1;
    timer(997);
}

void sample_stop(VM *vm) {
    if (!armed || code != (uintptr_t)vm->code) abort();
    armed = 0;
    timer(0);
    uint64_t hz;
    __asm__ volatile("mrs %0,cntfrq_el0" : "=r"(hz));
    printf("N64 %X %X\n", count, (uint32_t)((last - start) * 1000 / hz));
    for (int i = 0; i < count; i++) {
        const struct sample *s = &samples[i];
        printf("P64 %X %X %X\n", s->pc, s->lr, s->ip);
    }
    if (count == MAX_SAMPLES) puts("Sample buffer full");
}
