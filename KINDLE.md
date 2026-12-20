# Malbec from RAM

Source study, no board measurements. Line numbers refer to the supplied
4.9.77 tree (Makefile:1–4). Under arch/arm/boot/dts/mediatek use M =
mt8110-malbec.dts, B = mt8110-bellatrix.dtsi, A = mt8110.dtsi, S =
mt8512.dtsi, in that include order (M:9 B:7 A:7). C =
arch/arm/configs/mt8110-bellatrix_defconfig, chosen for its release suffix
and v2 module (2–3,243–246). Check the live DT and config before trusting
any of this. Addresses and register offsets below are hex, sizes in bytes.

## Reservations

| Physical interval, end excluded | Owner | Source |
|---|---|---|
|40000000–60000000|RAM envelope|B:17–20|
|43000000–43030000|ATF|S:50–54|
|43030000–43400000|OP-TEE|B:60–64|
|43400000–43500000|TEE shared|B:65–69|
|44400000–44410000–444f0000–44500000–44600000|console, pstore, minidump, kedump|A:142–160|
|44600000–44d00000|no-map display pipeline|B:55–59 M:307–313|
|5f000000–5f400000|connectivity|A:136–140|

A:229 deletes S:56's DSP reservation. Gaps can still contain Linux, DMA,
firmware and boot-time reservations. Allocate one lowmem page through Linux,
keep it pinned and use its physical address. Never assume a free landing area.

## Entry and return

C:31–51,224,388–390 selects modules, unload, CRCs, preemption, IDME and
MEDIATEK_WATCHDOG, with kallsyms off. Expect
`4.9.77-lab126 SMP preempt mod_unload modversions ARMv7 p2v8` if SMP,
ARM kernel and patch-phys-virt are selected (include/linux/vermagic.h:4–32,
arch/arm/include/asm/module.h:41–60). Verify against a stock module.
No signature enforcement requested in C. Check the effective config and
runtime sig_enforce (kernel/module.c:273–276,2940–2965) before concluding
unsigned modules work. Need exact Module.symvers including module_layout
(kernel/module.c:1314–1330). No such file in the supplied archive.

Linux restart preparation runs notifiers, blocks helpers and shuts devices
down in reverse registration order, then migrates and shuts syscore down
(kernel/reboot.c:68–74,216–219, drivers/base/core.c:2061–2114).
kernel_restart is exported GPL (226) but finishes a reboot. cpu_down is
exported (kernel/cpu.c:975). No exports beside kernel_restart_prepare,
device_shutdown, machine_shutdown or soft_restart in these files.
For handoff use restart preparation on CPU0, freeze secondary CPUs and verify
only CPU0 remains (arch/arm/kernel/reboot.c:94–97, kernel/cpu.c:1112–1154),
then syscore shutdown and rearm watchdog. Require idle DMA and a quiescent,
read-only system first. Shutdown callbacks alone give no DMA guarantee.

arch/arm/kernel/reboot.c:35–83 masks IRQ and FIQ, disables outer cache for
one CPU, changes stack, installs reboot mappings, flushes around CPU finish
and calls identity-mapped reset. arch/arm/mm/proc-v7.S:31–62 clears I/C
then M and branches. Expect privileged A32 at an even physical entry,
no usable stack, arguments or exception vectors assumed. Verify actual CPU
dispatch and firmware routing. The [Scribe experiment](https://github.com/SolAstrius/kexec-kindle-mt8512)
reports a surviving watchdog and has different firmware CRCs. Do not infer
either for Malbec.

S:215–221 TOPRGU 10007000 SPI57 registered in ATF. B:25 requests early
watchdog. drivers/watchdog/Makefile:78 selects drivers/watchdog/mtk_wdt.c
(lines 51–77,249–270,321–331,520–530). Linux uses dual interrupt/reset
and shutdown can stop it. Proposed reset-only variant follows the inactive
branch at 325–329. Set +4 to (seconds << 11) | 8 for 1..31 s, preserve
unrelated mode bits at +0, clear bits 1,3,5,6, set enable and external
reset bits 0,2 with key 22000000. Feed +8 with 1971. Read back mode,
then simply stop feeding. Reset polarity, secure access, timer operation
after shutdown and return to normal boot all require independent verification.

## Peripherals

* S:567–575 B:14,22,510–512 put ttyS0 at 11002000, SPI24, 26 MHz
  and infra bus gate, 921600n1. Try inherited settings, polling only.
* S:101–111,121–127 gives ARMv8 timer PPIs 13/14/11/10 and GICv3
  distributor 0c000000, redistributors 0c080000. Start with counter reads,
  then inspect nonsecure Group 1 access before enabling a single interrupt.
* S:302–308,355–361 M:18,90–111,166–203,247–255 put FITI at I2C0:18
  (11007000), Parade at I2C2:24 (1001e000), falling GPIO0, reset GPIO1,
  HID descriptor register 1. Check bound client as Goodix 5d also appears.
  drivers/input/touchscreen/pt5/pt_i2c.c:249–305 reads two bytes LE length,
  ignores 0, 2 and FFxx, bounds length and rereads whole packet.
* S:660–675 B:492–512 give MTU3 MAC 11211000, IPPC 11213e00, SPI16,
  USB domain, sys/ref/mcu/xhci gates, OTG with two USB2 PHYs.
  No guaranteed inherited clocks. drivers/usb/mtu3/mtu3_plat.c:145–160,512–514
  and H/hwtcon_driver.c:434–476 show gating paths. Treat DRAM and CPU
  as necessary survivors, every peripheral as unknown. Compare live
  clk_summary and domain status before shutdown with a later instrumented run.
* USB plan (drivers/usb/mtu3/mtu3_core.c:90–180,263–282,
  mtu3_qmu.c:282–340). Verify VBUS/device role and PHY, clocks and power,
  disconnect, enable IPPC device port, reset MAC, configure EP0 and poll
  reset/setup before soft connect. Serve descriptors, address, configuration,
  line coding and control lines. Then allocate FIFOs, bulk IN/OUT plus
  notification endpoint, physical GPD rings, barriers, completion and
  disconnect recovery. Estimate a new controller backend and enumeration
  tests. Reuse CDC protocol ideas from forth/usb.fth.

## First picture

H = drivers/misc/mediatek/hwtcon_v2, F = drivers/misc/mediatek/pmic/fiti/fiti_core.c
and FH its header. S:841–880 lists six SPIs, 14000000 and 15000000 windows,
pipeline and DPI clocks, vcore and M4U. H/Makefile:13–16 enables M4U and
CMDQ LUT release. H/hwtcon_fb.c:873–980 allocates coherent framebuffer,
scratch, image, working and waveform buffers. Preserve DMA mappings or
rebuild them before use. H/hal/hwtcon_hal.c:130–176 can issue masked
physical stores via GCE. A CPU store alone cannot replace event waits.

1. First prove the stock path. M:317–334 describes 1648 by 1236, rotation
   3, 60 MHz, six timing vectors, waveform type 4, output_8bit zero.
   For bare bring-up capture stock timings, pin state, mappings, initial
   working buffer and exact waveform identity before attempting a full INIT.
2. H/hwtcon_driver.c:1356–1373 defaults to /data/init_bin/wf_lut.gz
   with module override. H/hal/hwtcon_wf_lut_config.h:40–43 and .c:451–515
   describe big-endian relative offsets at c0 and lengths at 8c0,
   both indexed by 40 hex per temperature and four bytes per mode.
   Hardware lengths count 256-byte units. Validate decompressed bounds,
   temperature count and thresholds, mode and panel match. H/hwtcon_core.c:427–428
   and F:385–405 also consume rail and XON settings from this data.
3. F:221–256 FH:47 enable TS, wait 40 ms, read signed temperature and
   disable TS. F:727–763,511–567,485–503,710–715 queue power work.
   For 9930 activate pins, program settings for version zero, enable 1.8 V
   (F:360–371), assert EN then TS for version zero. Wait for power good
   (F:71,308,748–759, 1000 ms). Abort on timeout even though Linux warns.
   The 10 and 21 ms delays at F:474–477 belong to 9929.
4. Convert a full white image, run pipeline into working memory, wait for
   power good before waveform output, release completed LUTs and drain
   before power down (H/hwtcon_core.c:1185–1225,2191–2210,
   H/hwtcon_driver.c:700). For 9930 drop TS then EN then idle pins
   (F:496–502). Avoid any transition while power-on is pending.

Hazard assessment from F:200–210,313–356,677–680 and FH:38–47,113–122.
9930 registers 04/05, 0a/09, 07/06, 02 and 01 govern gate extensions,
XON, night gate, ±15 V and VCOM. XON length clamps to 2500 before /10,
night ratio subtracts five with floor zero, VCOM magnitude scales by
255/5000 with IDME calibration. These conversions do not establish safe
operating ranges. Wrong polarity, timing, stale LUT data or sustained DC
could damage the panel. Never substitute DT defaults for calibration.

## While Linux runs

H/hwtcon_fb.c:211–225,255–280,355–407,544–586 accepts DU, A2, DU4,
GC16, GL16 and AUTO among others. Try black/white DU or A2 dirty rectangles
with partial mode and unique markers, coalesce strokes, occasionally clean
with full GC16. SEND_UPDATE submits separately from WAIT_FOR_UPDATE_SUBMISSION
and WAIT_FOR_UPDATE_COMPLETE. Skip waits on the drawing path, retain pixels
until consumed and bound outstanding work. No hard latency promise.
SET_WAVEFORM_MODES just breaks. Debug reload accepts a file path
(H/hwtcon_debug.c:465–488), hence custom tables are technically possible
but unsafe without panel validation. H/hwtcon_debug_read.h:27–33 and
H/hwtcon_debug.c:1916–1962 place human_version under /proc/eink/waveform,
record, error, fiti, lut_info, temp and reserved_buf under /proc/hwtcon,
with cmd there too. Check actual nodes and permissions.
