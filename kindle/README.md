# Malbec reset experiment

GPL-2.0-only in this directory. No filesystem or image interface. Default
insertion refuses with ECANCELED. jump=1 requests a one-way restart. The
only payload is a four-byte spin until the watchdog expires.

## Building on a host

From the repository root, `sh kindle/check.sh` stages the sources in
build/jump and compares each hex word with its comment assembled by Clang.
Use a Linux host with K pointing to a prepared Bellatrix 4.9.77-lab126
output tree and CROSS_COMPILE set to its ARM compiler prefix. Require
matching generated headers, configuration and toolchain, including
SMP, CPU hotplug, A32, short descriptors and MODVERSIONS.
No System.map or private addresses. With matching Module.symvers use

    make -C "$K" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" M="$PWD/build/jump" modules

Without it, use the same command to produce the linked bellatrix.o for
inspection only. Stock .ko files from the same firmware can supply CRCs.
Try hwtcon_v2.ko, hwtcon.ko and other vendor, power or wireless modules.
Coverage of uncommon imports like cpu_down is unknown.

    node kindle/crcs.js --need build/jump/bellatrix.o stock/*.ko >build/imports

Without --need the list is the one a Clang build gives with the vendor's
configuration. GCC may differ a little. With it the tool checks undefined
global symbols plus module_layout. Require no missing or conflicting CRCs.
On a private prepared tree with no existing symbol file, supply the
recovered records to modpost as a supplementary symbol file, for example

    awk '{print $2 "\t" $1 "\tvmlinux\tEXPORT_SYMBOL"}' build/imports >build/stock.symvers
    make -C "$K" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" M="$PWD/build/jump" KBUILD_EXTRA_SYMBOLS="$PWD/build/stock.symvers" modules

These records stand in for version data only. Verify each export against
the source, check modpost, modinfo vermagic and modprobe --dump-modversions
against the actual stock values. Respect signature enforcement. Never force
a load. Missing CRCs or mismatches block a device trial.

## Transition

Check model, release, TTBCR and RAM before taking CPU1 down on CPU0.
A last-registered syscore shutdown callback runs after devices and before
earlier syscore handlers. Failure before shutdown returns to Linux, failed
callback checks fall through to stock restart. A hung notifier or an
inaccessible watchdog may still strand the machine. Require verified
read-only operation including shutdown callbacks, no pending display,
quiescent DMA, independent recovery and proven reset routing before use.

kernel_restart does not sync and does not end programs, as
`reboot -f`. Data that Linux has not saved yet is lost.

The stock watchdog driver stops the watchdog early in a restart, in its
reboot notifier. A hang between there and our callback, for example in the
shutdown of a device, has no automatic way back, as in a stock restart. What
the person at the device would then do is not known here. Confirm it with
them before the first try, do not guess.

The callback is entered with interrupts on and may sleep. It masks IRQ and
FIQ, cleans by address what the jump still needs (page, tables, its own
code), arms the watchdog and reads it back. kernel_restart never returns,
so nothing in use is freed.

jump.hex takes TTBR0, physical landing stub and payload in r0–r2. The
module's live first-level entry is copied into a private, otherwise zeroed
16 KiB table. For a module it names a page table, not a section. Both work,
as both tables share the second level. The only other entry is a section for
the stub, virtual = physical, domain 0 privileged RW, normal shared WBWA.
Until the MMU is off every other address faults. The code touches none, and a
speculative access that faults is dropped without an exception. Assume
domain 0 client access and integrated A53 caches. No stack or data references
across the switch. Mask aborts too, as there are no vectors later. Turn the
data cache off first, so that no dirty line can move between levels during the loop, then walk sets
and ways of each data or unified level by CLIDR and CCSIDR up to the level of
coherency. Then turn the I-cache off, invalidate it and the predictor, change
TTBR0 and invalidate the TLB.
land.hex clears M from identity-mapped code and branches to wait.hex.

## Tests

Run `sh kindle/check-crcs.sh` for the synthetic ARM ELF fixture. Through
the emulator queue run `gtimeout 20 sh kindle/check.sh test`. QEMU virt,
one A15, 64 MiB. A fake compiles the C watchdog routine with volatile RAM
accesses. Boot enables M/C/I, stores SCTLR through a cacheable mapping and
enters the high alias of jump.hex. Only the new table maps land.hex and
neither maps the wait payload. The monitor checks the stored value,
watchdog registers, cleared control bits and final PC. QEMU does not model
dirty cache lines faithfully. This cannot establish real writeback, ATF,
SMP shutdown, linkage with the stock kernel, timer expiry or reset behavior.

The module has also run in QEMU inside an Alpine 6.18 ARM kernel,
with the board names, the watchdog address and renamed kernel calls replaced
in a copy of the source. It refuses without jump=1 and on a wrong board,
restarts normally when the watchdog does not read back, and else reaches the
payload with MMU, caches and interrupts off. The same with two CPUs, where
CPU1 goes down first. If that fails, the module returns the error, nothing
has been shut down and Linux goes on with both.
