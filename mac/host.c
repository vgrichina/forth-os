// Native macOS development host for trusted local Forth images.
// No hypervisor, guest kernel, physical device access or network services.
#include <errno.h>
#include <libkern/OSCacheControl.h>
#include <poll.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include "vm.h"

VM root, *active = &root;
extern const uint8_t mac_template[], mac_template_end[];
extern void mac_service(void);
extern _Noreturn void mac_start(uint8_t *, uint8_t *);

static void die(const char *what) {
    perror(what);
    exit(1);
}
static size_t load(const char *name, uint8_t *dest, size_t limit) {
    FILE *f = fopen(name, "rb");
    if (!f) die(name);
    size_t n = fread(dest, 1, limit, f);
    if (ferror(f)) die(name);
    if (n == limit && fgetc(f) != EOF) {
        fprintf(stderr, "File too large for guest memory: %s\n", name);
        exit(1);
    }
    fclose(f);
    return n;
}
static void publish(VM *vm, uint32_t start, uint32_t end) {
    if (start > end || end > vm->limit) {
        fprintf(stderr, "SYNC outside code buffer: %x..%x\n", start, end);
        exit(1);
    }
    // The branch at X25+0 aliases the FRTH magic in the data view.
    if (start < 4) start = 4;
    if (start >= end) return;
    pthread_jit_write_protect_np(0);
    memcpy(vm->code + start, vm->image + start, end - start);
    pthread_jit_write_protect_np(1);
    sys_icache_invalidate(vm->code + start, end - start);
    if (vm->published < end) vm->published = end;
}

uint32_t mac_call(uint32_t op, uint32_t a, uint32_t b, uint32_t top) {
    static int waiting, eof;
    switch (op) {
    case 0x18: publish(active, a, b); break;
    case 0x19: putchar(a & 255); break;
    case 0x1a: {
        struct pollfd in = { .fd = STDIN_FILENO, .events = POLLIN };
        fflush(stdout);
        // KEY can sleep briefly. INKEY must never wait, or exit the
        // process on a closed pipe while an application is running.
        if (eof) {
            if (waiting) exit(0);
            return 0;
        }
        int ready = poll(&in, 1, waiting ? 2 : 0);
        if (ready < 0 && errno != EINTR) die("poll");
        if (ready <= 0) return 0;
        uint8_t ch;
        ssize_t n = read(in.fd, &ch, 1);
        if (n < 0 && errno != EINTR) die("read");
        if (n <= 0) {
            if (n == 0) eof = 1;
            return 0;
        }
        if (waiting && ch == 4 && isatty(in.fd)) exit(0);
        waiting = 0;
        return 0x100 + ch;
    }
    case 0x1b: exit(0);
    case 0x1c:
        if (a < active->size && b <= active->size - a)
            fprintf(stderr, "Boot failed at %x: %.*s ?\n", a, (int)b, active->image + a);
        exit(1);
    case 0x1d: waiting = 1; break;
    default: abort();
    }
    return top;
}
void prepare(VM *vm, uint32_t size, uint8_t *jit, uint32_t limit, const char *source) {
    uint8_t *ram = mmap(NULL, PREFIX + size, PROT_READ | PROT_WRITE,
                        MAP_PRIVATE | MAP_ANON, -1, 0);
    if (ram == MAP_FAILED) die("Forth RAM");
    uint8_t *image = ram + PREFIX;
    vm->image = image;
    vm->size = size;
    vm->code = jit + PREFIX;
    vm->limit = limit;
    if (!source) return;           // initialized by copying a waiting VM
    if (load(source, image, 0xe0000) < 64 || memcmp(image, "FRTH", 4)) {
        fprintf(stderr, "Expected a raw Forth image\n");
        exit(1);
    }
    uint32_t *header = (void *)image;
    header[6] = 2;
    header[7] = (size >> 10) - 1024;
    if ((uintptr_t)mac_template_end - (uintptr_t)mac_template != PREFIX + 4) abort();
    memcpy(ram, mac_template, PREFIX);
    *(void (**)(void))(image - 8) = mac_service;
    *(uint8_t **)(image - 16) = vm->code;
    *(VM **)(image - 24) = vm;
    pthread_jit_write_protect_np(0);
    memcpy(jit, mac_template, PREFIX + 4);
    pthread_jit_write_protect_np(1);
    sys_icache_invalidate(jit, PREFIX + 4);
    vm->published = 4;
    vm->x[1] = (uintptr_t)image;
    vm->x[2] = header[1];
    vm->x[4] = (uintptr_t)(image + 0xf0000);
    vm->x[5] = (uintptr_t)(image + 0x100000);
    vm->x[6] = (uintptr_t)vm->code;
}

int main(int argc, char **argv) {
    if (argc != 2 && argc != 4 && argc != 5) {
        fprintf(stderr, "usage: %s image [data offset [page-image]]\n", argv[0]);
        return 2;
    }
    setvbuf(stdout, NULL, _IOLBF, 0);
    size_t bytes = PREFIX + CODE;
    if (argc == 5) bytes += PAGE_SLOTS * (PREFIX + PAGE_CODE);
    uint8_t *jit = mmap(NULL, bytes, PROT_READ | PROT_WRITE | PROT_EXEC,
                        MAP_PRIVATE | MAP_ANON | MAP_JIT, -1, 0);
    if (jit == MAP_FAILED) die("MAP_JIT");
    prepare(&root, MEMORY, jit, CODE, argv[1]);
    if (argc >= 4) {
        char *end;
        unsigned long offset = strtoul(argv[3], &end, 0);
        if (*end || offset < 0x200000 || offset >= MEMORY) return 2;
        load(argv[2], root.image + offset, MEMORY - offset);
    }
    if (argc == 5) init_pages(argv[4], jit + PREFIX + CODE);
    mac_start(root.image, root.code);
}
