// SPDX-License-Identifier: GPL-2.0-only
#include <linux/module.h>
#include <linux/cpu.h>
#include <linux/io.h>
#include <linux/mm.h>
#include <linux/of.h>
#include <linux/reboot.h>
#include <linux/sched.h>
#include <linux/syscore_ops.h>
#include <linux/utsname.h>
#include <asm/idmap.h>

#if defined(CONFIG_ARM_LPAE) || defined(CONFIG_THUMB2_KERNEL)
#error Requires A32 short descriptors
#endif

static bool jump;
module_param(jump, bool, 0);
extern void leave_linux(u32 table, u32 identity, u32 entry);
extern void leave_linux_end(void);
static u32 *table, *live;
static void *page;
static void __iomem *wdt;
static const u32 image[] = {
#include "land.inc"
#include "wait.inc"
};

static int arm_reset(void __iomem *base)
{
	u32 mode = readl(base);

	writel((8 << 11) | 8, base + 4);
	writel(0x1971, base + 8);
	writel((mode & ~0x6a) | 0x22000005, base);
	writel(0x1971, base + 8);
	return (readl(base) & 0x6f) == 5;
}

static bool short_table(void)
{
	u32 control;
	asm volatile("mrc p15,0,%0,c2,c0,2" : "=r"(control));
	return !(control & 0x80000037); /* EAE, PD0/1, N */
}

static bool ram(u32 a)
{
	return a >= 0x40000000 && a < 0x60000000 &&
		(a < 0x43000000 || a >= 0x43500000) &&
		(a < 0x44400000 || a >= 0x44d00000) &&
		(a < 0x5f000000 || a >= 0x5f400000);
}

/* To memory by address. jump.hex turns the data cache off before its loop
 * over sets and ways, and from then on is fetched and walked from here. */
static void clean(const void *start, u32 size)
{
	u32 a = (u32)start & ~31, end = (u32)start + size;

	for (; a < end; a += 32)
		asm volatile("mcr p15,0,%0,c7,c14,1" : : "r"(a) : "memory");
	asm volatile("dsb sy" : : : "memory");
}

static void handoff(void)
{
	unsigned long flags;
	u32 p = virt_to_phys(page), slot = (u32)leave_linux >> 20;

	if (num_online_cpus() != 1 || smp_processor_id() || !short_table())
		return;
	raw_local_irq_save(flags);
	local_fiq_disable();
	clean(page, sizeof(image));
	clean(table, 16384);
	clean(leave_linux, (u32)leave_linux_end - (u32)leave_linux);
	clean(&live[slot], 4);
	if ((table[slot] & 3) == 1) /* 4 KB pages, as for all modules */
		clean(phys_to_virt(table[slot] & ~0x3ff), 1024);
	if (arm_reset(wdt))
		leave_linux(virt_to_phys(table), p, p + sizeof(image) - 4);
	raw_local_irq_restore(flags);
}

static struct syscore_ops hook = { .shutdown = handoff };

static int __init malbec_init(void)
{
	const char *model;
	u32 p, slot = (unsigned long)leave_linux >> 20;
	int err;

	if (!jump)
		return -ECANCELED;
	if (!of_machine_is_compatible("mediatek,mt8110") ||
	    of_property_read_string(of_root, "model", &model) ||
	    strcmp(model, "MT8110 Bellatrix device") ||
	    strcmp(init_utsname()->release, "4.9.77-lab126"))
		return -ENODEV;
	/* Ours in full: the loader wrote this module through the same tables. */
	live = (u32 *)current->active_mm->pgd;
	if (!idmap_pgd || !short_table() || !live[slot] ||
	    ((unsigned long)leave_linux & 0xfffff) > 0xff000)
		return -EINVAL;
	BUILD_BUG_ON(sizeof(image) > PAGE_SIZE);
	page = (void *)get_zeroed_page(GFP_KERNEL);
	table = (u32 *)__get_free_pages(GFP_KERNEL, 2);
	wdt = ioremap(0x10007000, 0x1000);
	err = -ENOMEM;
	if (!page || !table || !wdt)
		goto out;
	p = virt_to_phys(page);
	err = -EINVAL;
	if (!ram(p) || !ram(virt_to_phys(table)) || slot == (p >> 20) ||
	    p >= TASK_SIZE || (virt_to_phys(table) & 0x3fff))
		goto out;
	memcpy(page, image, sizeof(image));
	memcpy(table, idmap_pgd, 16384);
	/* The early idmap predates module allocation. Keep the live
	 * module entry, section or page table, until bx r1. No stack or
	 * data after TTBR0. */
	table[slot] = live[slot];
	if (table[p >> 20])
		goto out;
	table[p >> 20] = (p & 0xfff00000) | 0x1140e;

	err = set_cpus_allowed_ptr(current, cpumask_of(0));
	if (err)
		goto out;
	if (cpu_online(1)) {
		err = cpu_down(1);
		if (err)
			goto out;
	}
	err = -EBUSY;
	if (num_online_cpus() != 1)
		goto out;
	register_syscore_ops(&hook);
	kernel_restart(NULL);
	unregister_syscore_ops(&hook);
	err = -EIO;
out:
	if (wdt)
		iounmap(wdt);
	free_pages((unsigned long)table, 2);
	free_page((unsigned long)page);
	return err;
}
module_init(malbec_init);
MODULE_LICENSE("GPL v2");
