#include <errno.h>
#include <limits.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <time.h>
#include "quickjs.h"

extern unsigned char __heap_base[], __heap_end[];
static uintptr_t break_pointer;
static int guest_errno;
static uint64_t start_tick, frequency;
FILE *const stderr = NULL;
const char __utc[] = "UTC";

int *__errno_location(void) { return &guest_errno; }

void *sbrk(intptr_t amount)
{
    uintptr_t base = (uintptr_t)__heap_base, limit = (uintptr_t)__heap_end;
    uintptr_t old = break_pointer ? break_pointer : base;
    if (amount < 0 || (uintptr_t)amount > limit - old) {
        errno = ENOMEM;
        return (void *)-1;
    }
    break_pointer = old + (uintptr_t)amount;
    return (void *)old;
}

static uint64_t ticks(void)
{
    uint64_t tick;
    __asm__ volatile("isb; mrs %0,cntvct_el0" : "=r"(tick));
    return tick;
}

static double milliseconds(void) { return (double)(ticks() - start_tick) * 1000.0 / (double)frequency; }

int clock_gettime(clockid_t clock_id, struct timespec *out)
{
    uint64_t elapsed = ticks() - start_tick;
    out->tv_sec = elapsed / frequency;
    if (clock_id == CLOCK_REALTIME) out->tv_sec += 1700000000;
    out->tv_nsec = (elapsed % frequency) * 1000000000 / frequency;
    return 0;
}

int gettimeofday(struct timeval *restrict out, void *restrict zone)
{
    (void)zone;
    struct timespec when;
    clock_gettime(CLOCK_REALTIME, &when);
    out->tv_sec = when.tv_sec;
    out->tv_usec = when.tv_nsec / 1000;
    return 0;
}

struct tm *localtime_r(const time_t *restrict t, struct tm *restrict out) { return gmtime_r(t, out); }

int pthread_mutex_lock(pthread_mutex_t *m) { (void)m; return 0; }
int pthread_mutex_unlock(pthread_mutex_t *m) { (void)m; return 0; }
int pthread_cond_init(pthread_cond_t *c, const pthread_condattr_t *a) { (void)c; (void)a; return ENOTSUP; }
int pthread_cond_destroy(pthread_cond_t *c) { (void)c; return ENOTSUP; }
int pthread_cond_signal(pthread_cond_t *c) { (void)c; return ENOTSUP; }
int pthread_cond_wait(pthread_cond_t *c, pthread_mutex_t *m) { (void)c; (void)m; return ENOTSUP; }
int pthread_cond_timedwait(pthread_cond_t *c, pthread_mutex_t *m, const struct timespec *t)
{ (void)c; (void)m; (void)t; return ENOTSUP; }

_Noreturn void abort(void) { __builtin_trap(); }
unsigned __int128 __udivti3(unsigned __int128 n, unsigned __int128 d)
{
    if (!d) abort();
    unsigned __int128 q = 0, r = 0;
    for (int i = 127; i >= 0; i--) {
        int carry = r >> 127;
        r = (r << 1) | ((n >> i) & 1);
        if (carry || r >= d) {
            r -= d;
            q |= (unsigned __int128)1 << i;
        }
    }
    return q;
}

static JSValue now(JSContext *ctx, JSValueConst self, int count, JSValueConst *args)
{
    (void)ctx; (void)self; (void)count; (void)args;
    return JS_NewFloat64(ctx, milliseconds());
}

/* This is an embedding with an owned input buffer and result buffer. It does
   not link the QuickJS shell's std/os modules, filesystem or loader. */
int qjs_guest(const char *source, size_t length, char *output, size_t capacity, uint32_t hz)
{
    if (!hz || !capacity) return -1;
    frequency = hz;
    start_tick = ticks();
    output[0] = 0;

    JSRuntime *runtime = JS_NewRuntime();
    if (!runtime) return -2;
    JS_SetMaxStackSize(runtime, 1024 * 1024);
    JSContext *ctx = JS_NewContext(runtime);
    if (!ctx) { JS_FreeRuntime(runtime); return -3; }

    JSValue global = JS_GetGlobalObject(ctx);
    JSValue performance = JS_NewObject(ctx);
    JS_SetPropertyStr(ctx, performance, "now", JS_NewCFunction(ctx, now, "now", 0));
    JS_SetPropertyStr(ctx, global, "performance", performance);
    JS_FreeValue(ctx, global);

    JSValue answer = JS_Eval(ctx, source, length, "<benchmark>", JS_EVAL_TYPE_GLOBAL);
    int status = 0;
    if (JS_IsException(answer)) {
        answer = JS_GetException(ctx);
        status = -4;
    }
    size_t n = 0;
    const char *text = JS_ToCStringLen(ctx, &n, answer);
    if (text) {
        if (n >= capacity) {
            n = capacity - 1;
            status = -5;
        }
        memcpy(output, text, n);
        output[n] = 0;
        JS_FreeCString(ctx, text);
    } else status = -6;
    JS_FreeValue(ctx, answer);
    JS_FreeContext(ctx);
    JS_FreeRuntime(runtime);
    return status == 0 ? (int)n : status;
}

/* QuickJS diagnostics and quoted strings use these bounded forms. Leave actual
   FILE output unavailable. There is no stdio stream in a benchmark box. */
struct format_buffer { char *bytes; size_t capacity, used; };
static void format_byte(struct format_buffer *out, char ch)
{
    if (out->capacity && out->used < out->capacity - 1) out->bytes[out->used] = ch;
    ++out->used;
}

int vsnprintf(char *restrict dest, size_t length, const char *restrict format, va_list args)
{
    struct format_buffer out = { dest, length, 0 };
    while (*format) {
        char token = *format++;
        if (token != '%') { format_byte(&out, token); continue; }
        char pad = *format == '0' ? '0' : ' ';
        unsigned width = 0;
        while (*format >= '0' && *format <= '9') width = width * 10 + (*format++ - '0');
        int precision = INT_MAX;
        if (format[0] == '.' && format[1] == '*') {
            format += 2;
            int n = va_arg(args, int);
            if (n >= 0) precision = n;
        }
        token = *format++;
        if (token == 's') {
            const char *str = va_arg(args, const char *);
            if (!str) str = "(null)";
            while (precision-- > 0 && *str) format_byte(&out, *str++);
        } else if (token == 'c') {
            format_byte(&out, va_arg(args, int));
        } else if (token == '%') {
            format_byte(&out, '%');
        } else if (token == 'd' || token == 'i' || token == 'u' || token == 'x') {
            unsigned n;
            if (token == 'd' || token == 'i') {
                int i = va_arg(args, int);
                if (i < 0) format_byte(&out, '-');
                n = i < 0 ? 0u - (unsigned)i : (unsigned)i;
            } else n = va_arg(args, unsigned);
            const unsigned radix = token == 'x' ? 16 : 10;
            char chars[16];
            unsigned digits = 0;
            do { chars[digits++] = "0123456789abcdef"[n % radix]; n /= radix; } while (n);
            for (unsigned i = digits; i < width; ++i) format_byte(&out, pad);
            while (digits) format_byte(&out, chars[--digits]);
        } else {
            if (length) dest[out.used < length ? out.used : length - 1] = 0;
            return -1;
        }
    }
    if (length) dest[out.used < length ? out.used : length - 1] = 0;
    return out.used <= INT_MAX ? (int)out.used : -1;
}

int snprintf(char *restrict dest, size_t length, const char *restrict format, ...)
{
    va_list args;
    va_start(args, format);
    int result = vsnprintf(dest, length, format, args);
    va_end(args);
    return result;
}

int fprintf(FILE *restrict file, const char *restrict format, ...)
{
    (void)file;
    (void)format;
    return -1;
}

int *___errno_location(void) { return &guest_errno; }
