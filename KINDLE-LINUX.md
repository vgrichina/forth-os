# Paperwhite 5 first try

Plan only. Keep the existing recovery shell open throughout. No installation.
Assume an operator has already made linux32 and kindle.sh available together
in an executable RAM filesystem. Stop if that is unavailable. Run the commands
from that directory. Leave USB and the stock processes alone. Stop at the first
unexpected result. No direct panel update ioctl in these trials.

1. Inspect only. Run `pwd`, `cat /proc/mounts`, `uname -m`,
   `cat /sys/class/graphics/fb0/name`, `cat /sys/class/input/event1/device/name`,
   `ls -l /usr/sbin/eips ./linux32 ./kindle.sh`. Expect ARM, hwtcon_v2,
   pt_mt and executable linux32 and eips. Check /tmp or /dev/shm is tmpfs
   with at least 3 MiB free using `df -k`. Nothing to undo.
2. Run `printf 'ARCH @ . 6 7 * . HZ . BYE\n' | ./linux32`.
   Expect forth-os linux32 and 4 42 1000, then the shell. No screen access.
   If it hangs, interrupt from the shell and stop testing.
3. Run `saved=$(stty -g); ./linux32; stty "$saved"`. Enter
   `: SPIN BEGIN AGAIN ; SPIN` and press Ctrl-C. Expect ^C. Enter
   `0 ORIGIN - @` and expect CPU fault. Enter `77 .` then `BYE`.
   Expect 77 and the shell. If necessary use the recovery shell to identify
   this one process with `ps`, then send TERM to its PID. The shell restores
   its terminal on return. Use `stty sane` if necessary.
4. Test the private disk with
   `printf 'DESK\nN @ . INCLUDE hello.fth\nBYE\n' | ./linux32`.
   Expect five entries (including ui.fth), a tree and Hello from a file! All disk edits disappear
   on exit. To abort use Ctrl-C then BYE.
5. Check display geometry without changing pixels.
   `printf 'MAP-PAPER STRIDE @ . BYE\n' | ./linux32` should print 1248.
   A geometry or mmap error means stop. Exit releases the mapping.
   With the stock screen on a harmless page, run
   `printf 'TOUCH-NAME 2048 OPEN TOUCH-FD ! 3000 MS TOUCH . TAP-CELL @ . BYE\n' | ./linux32`
   and tap near the centre once during the wait. Expect 271 and a cell
   near row 17. This read does not grab input. The stock UI may also respond.
   Return to the original page with its own controls.
6. Start `sh ./kindle.sh` only with the stock UI idle. Expect two panels
   above five rows of keys. Tap hello.fth once then Edit on the function
   bar. Type a letter, tap Ctl then s, then View to see the edit. Escape
   returns. Quit on the bar returns to Forth. Tap above the keys to reenter
   the panels. At Forth type bye and Ret to leave. The watcher should
   restore the old picture and the stock UI should accept touch again.
   Confirm the recovery shell still responds. The watcher ends even a
   stuck session after 120 seconds. For early recovery send TERM to the
   launcher shell from the recovery shell. Leave the watcher alive if
   killing only the child. Never kill the watcher with KILL.
7. If the saved picture is stale, use the stock power button to sleep
   and wake, then verify touch and the recovery shell again. Stop testing
   if either fails. The watcher cannot fix a wedged kernel or panel.

## Emulator check on the build host

From the repository root, `node tools/elf32.js` produces `build/linux32`.
Run `node test/linux32.js` with Alpine armv7 vmlinuz-lts and initramfs-lts
in build/. The test uses the sibling small.sh emulator queue, a single
256 MiB QEMU guest and no network. See build/linux32.log for the transcript.
The fake framebuffer checks memory and update requests. The eips stand-in
checks arguments only. Real eips chooses its own waveform and refreshes the
whole panel. The direct driver backend remains disabled after a reported
hang in an earlier device experiment.
