// Cooperative, local browser test VMs. They share a process and run only
// trusted fixtures. There is no emulation of address translation or EL1.
#include "vm.h"
#include <libkern/OSCacheControl.h>
#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>

static VM pages[PAGE_SLOTS + 1];
static const char *page_file;
static uint8_t *page_jit;

void init_pages(const char *file, uint8_t *jit) {
    page_file = file;
    page_jit = jit;
}

static VM *slot(uint32_t id) {
    return id && id <= PAGE_SLOTS && pages[id].image ? &pages[id] : NULL;
}

static int span(VM *vm, uint32_t start, uint32_t size) {
    return start <= vm->size && size <= vm->size - start;
}

// A copy is taken only between messages. Forth stacks and dictionaries
// contain offsets. The live stack pointers in the register file are absolute.
static void copy_page(VM *vm, VM *old) {
    kern_return_t result = mach_vm_copy(mach_task_self(),
        (mach_vm_address_t)(old->image - PREFIX), PREFIX + old->size,
        (mach_vm_address_t)(vm->image - PREFIX));
    if (result != KERN_SUCCESS) {
        fprintf(stderr, "Cannot copy page RAM (%d)\n", result);
        exit(1);
    }
    *(VM **)(vm->image - 24) = vm;
    *(uint8_t **)(vm->image - 16) = vm->code;
    vm->published = old->published;
    pthread_jit_write_protect_np(0);
    memcpy(vm->code - PREFIX, old->code - PREFIX, PREFIX + vm->published);
    pthread_jit_write_protect_np(1);
    sys_icache_invalidate(vm->code - PREFIX, PREFIX + vm->published);
    for (int i = 0; i < 11; i++) {
        uintptr_t value = old->x[i], offset = value - (uintptr_t)old->image;
        if (offset < old->size) value = (uintptr_t)vm->image + offset;
        vm->x[i] = value;
    }
    vm->x[6] = (uintptr_t)vm->code;
    vm->started = 1;
}

static uint32_t make_page(uint32_t old_id, uint32_t size) {
    VM *old = slot(old_id);
    if (old_id && !old) return 0;
    if (old && size < old->size) size = old->size;
    if (size < PAGE_CODE || size > PAGE_MAX || size % 4096) return 0;
    uint32_t id = 1;
    while (slot(id)) id++;
    if (id > PAGE_SLOTS) return 0;
    VM *vm = &pages[id];
    uint8_t *jit = page_jit + (id - 1) * (PREFIX + PAGE_CODE);
    prepare(vm, size, jit, PAGE_CODE, old ? NULL : page_file);
    if (old) copy_page(vm, old);
    uint32_t *bounds = (void *)(vm->image + 0x110000);
    bounds[0] = size;
    bounds[1] = PAGE_CODE;  // MEMORY, same dictionary end as BROWSER-INSIDE
    return id;
}

// Parent stack ( arg id op -- result ). A child uses ( x y port -- result ).
// mac/inside.fth owns the port table and delivers the result when resumed.
VM *mac_switch(uint32_t op, uint32_t id, uint32_t arg) {
    if (!page_file) {
        fprintf(stderr, "Page service needs a page image\n");
        exit(1);
    }
    if (active != &root) {
        uint32_t *box = (void *)(root.image + active->mailbox);
        box[0] = arg;
        box[2] = id;
        box[16] = op;
        root.x[3] = 0;
        return active = &root;
    }
    VM *vm = slot(id);
    root.x[3] = 0;
    if (op == 0) {
        root.x[3] = make_page(id, arg);
        return &root;
    }
    if (!vm) return &root;
    switch (op) {
    case 1: // resume through a Forth I# record
        if ((arg & 3) || !span(&root, arg, 0x500)) abort();
        vm->mailbox = arg;
        if (vm->started) vm->x[3] = *(uint32_t *)(root.image + arg);
        vm->started = 1;
        return active = vm;
    case 2: // release
        munmap(vm->image - PREFIX, PREFIX + vm->size);
        memset(vm, 0, sizeof(*vm));
        break;
    case 3: // BOX>
    case 4: // >BOX
    case 5: { // DISCARD-INSIDE
        if ((arg & 3) || !span(&root, arg, 12)) break;
        const uint32_t *request = (void *)(root.image + arg);
        uint32_t a = request[0], b = request[1], n = request[2];
        if (!span(vm, a, n) || (op != 5 && !span(&root, b, n))) break;
        if (op == 3) memcpy(root.image + b, vm->image + a, n);
        if (op == 4) memcpy(vm->image + a, root.image + b, n);
        if (op == 5) memset(vm->image + a, 0, n);
        root.x[3] = UINT32_MAX;
        break;
    }
    case 6: sample_start(vm); break;
    case 7: sample_stop(vm); break;
    default: abort();
    }
    return &root;
}
