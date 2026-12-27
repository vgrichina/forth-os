// Shared host state for one cooperative Forth VM.
#pragma once
#include <stdint.h>
#include <stddef.h>

enum { PREFIX = 4096, MEMORY = 512 << 20, CODE = 128 << 20,
       PAGE_SLOTS = 8, PAGE_CODE = 32 << 20, PAGE_MAX = 1024 << 20 };
typedef struct {
    uint64_t x[11];                  // X19..X29, see mac/vm.S
    uint8_t *image, *code;
    uint32_t size, limit, published;
    uint32_t mailbox;
    int started;
} VM;

extern VM root;
extern VM *active;
void prepare(VM *vm, uint32_t size, uint8_t *jit, uint32_t limit, const char *source);
void init_pages(const char *file, uint8_t *jit);
void sample_start(VM *vm);
void sample_stop(VM *vm);
VM *mac_switch(uint32_t port, uint32_t y, uint32_t x);

