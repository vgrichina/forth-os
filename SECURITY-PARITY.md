# Security Architecture Parity Spec: Android 8.1 vs. Standalone Forth OS

Gap analysis and hardening specification to achieve Android 8.1-equivalent (and, for native volumes, stronger) hardware-backed storage security on the Nexus 5X (`bullhead`, MSM8992).

Related specs: [CRYPTO-HW.md](CRYPTO-HW.md), [QSEE-SPEC.md](QSEE-SPEC.md), [FDE-SPEC.md](FDE-SPEC.md).

---

## 1. Threat-Model Parity Matrix

| Security Layer | Android 8.1 (Locked Nexus 5X) | Current Standalone Forth OS | Gap Severity & Root Cause |
|---|---|---|---|
| **1. Boot Integrity & Root of Trust** | Verified Boot 1.0 (**GREEN**): PBL -> SBL1 -> QSEE -> `aboot` verifies RSA-2048 signature on `boot`; `dm-verity` checks `system`/`vendor`. | Unlocked bootloader (`fastboot boot`, **ORANGE**); no `dm-verity` on `vendor`; GPU (`a420_*.fw`) & Wi-Fi firmware not TZ-verified (ADSP/Modem are TZ-verified). | **CRITICAL (Evil-Maid)**: Physical attacker with USB can boot a rogue RAM image before PIN entry. |
| **2. Offline Flash Extraction** | **QFPROM SHK** in TZ wraps Keymaster RSA blob in `metadata`; offline flash dump cannot be brute-forced. | **FDE (`fde.fth`+`qsee.fth`)**: **PARITY** (delegates sign to QSEE Keymaster). **`essdisk`/`essblock`**: software keys only (no TZ binding). | **PARITY** for FDE; **HIGH** for native `essdisk`/`essblock`. |
| **3. Online PIN Brute-Force** | FDE: 2× `scrypt(32768,8,2)` + stateless KM RSA sign + software `failed_decrypt_count` in `metadata`. Screen lock/Keystore: **Gatekeeper TA + RPMB** hardware failure counters & backoff. | **Zero throttling**: read-only `emmc.fth` cannot write `metadata` or RPMB; unlocked bootloader allows running unlimited guesses against stateless KM RSA sign (~1–5 guesses/sec across 6 cores). | **CRITICAL**: 4-digit PIN crackable in ~0.5–3 hrs on an unlocked device. Requires strong passphrase for Track A, or Gatekeeper+RPMB (Track B). |
| **4. Storage Confidentiality & Integrity** | `userdata`: unauthenticated `dm-crypt` AES-128-CBC-ESSIV. `system`/`vendor`: `dm-verity`. | FDE: same unauthenticated AES-128-CBC-ESSIV (`ext4.fth` ignores journal recovery). `essdisk.fth`: whole-image HMAC-SHA256 (O(N) scan, no anti-rollback). | **PARITY** on `userdata`; **GAP** on `vendor` integrity and writable AEAD + anti-rollback. |
| **5. Memory & Privilege Isolation** | EL0/EL1 split, SELinux, W^X kernel, per-process MMU. | Single flat EL1 **RWX** address space (`phone.fth` 2 MiB blocks `0x705`/`0x709`; `guard.fth` `SEAL` is x86-only). Any word can inspect keys or `REPLACE` `MMC`/`FDE-UNLOCK`. | **CRITICAL**: No boundary between apps/REPL and key material. |
| **6. USB & Remote Console** | ADB off at CryptKeeper; RSA-authorized + screen unlock required. | Always-on unauthenticated root REPL (`remote.fth` + `usb.fth` + `pull.fth`); `1 TALKING !` suppresses screen echo while running `EVALUATE` or `BULK` RAM dumps. | **CRITICAL**: Any USB host gets stealth EL1 code execution & RAM key theft while unlocked. |
| **7. Peripheral DMA & SMMU** | Per-device SMMU contexts + TZ XPU. | **FIXED for GPU/eMMC/USB/QSEE**: `QSEE-BASE` at `0x17000000`; `gpu.fth` `GPU-VIEW` shrunk to `34 6 VIEW  3B 1 VIEW` (unmapping `0x3A00000..0x3AFFFFF`) and `usb.fth` `DMA` moved to `FB+620000` (`0x3A20000`), isolating eMMC DMA, USB DMA, Wi-Fi RAM, and ADSP MDT from GPU SMMU (`test/usb.js` 16/16 passing). Wi-Fi PCIe has no SMMU; `FDE-UNLOCK` warns in Dev Mode and refuses unlock in Sealed Mode when Wi-Fi is active. | **MITIGATED**: GPU SMMU overlap eliminated; Wi-Fi PCIe blocked in Sealed Mode. |
| **8. Warm-Reboot / Cold-Boot DRAM** | Locked bootloader blocks `fastboot boot` RAM dumpers. | `phone.fth` `NOTE` configures PMIC `0x88F` so **every crash/reset/watchdog bite reboots straight into `fastboot`** without scrubbing DRAM (`DIE` drops `PS_HOLD` directly). | **HIGH**: Any crash/reset leaks unscrubbed keys & 34 MiB scrypt RAM to `fastboot boot` dumper. |
| **9. Register, Stack & Ctrl-C Scrubbing** | Kernel crypto scrubs state and runs non-preemptibly. | **Fixed in this commit:** `V-WIPE` clears `v0..v7, v16..v31` after `ESSIV-*`, `SCRYPT`, `FDE-CBC-UNWRAP`, `FDE-LOCK`; `'FDE-PET` feeds watchdog during `ROMIX`; `FDE-UNMAP` unmaps scrypt RAM. **Remaining:** `STACK-WIPE`, `SAFELY` around `FDE-TRY`/`KM-SIGN`, and `V-WIPE` in `crypto64.fth` `AES-BLOCKS`/`GHASH-BLOCKS`/`SHA-BLOCKS`. | **MEDIUM** (reduced from HIGH; close remaining gaps before real PIN use). |
| **10. Side-Channels & HW RNG** | ARMv8 CE + Linux CSPRNG seeded from HW PRNG + TZ RNG. | Constant-time ARMv8 CE + bitsliced AES + `EQUAL?`; `web/random.fth` whitens MSM8992 HW PRNG (`0xF9BFF000`). **Gaps:** `random.fth` not in `phone/build.sh`; `wlan.fth` reads PRNG raw; `pinmock.fth` uses non-constant-time `SAME?`. | **MEDIUM**. |

---

## 2. Operating Modes: Dev Mode vs. Sealed Mode

To preserve Forth OS's core workflow ([CLAUDE.md](CLAUDE.md): *"Whatever runs, the REPL stays reachable"*) while still offering full Android-parity protection when handling real secrets, runtime security is split into two explicit modes:

| Mode | USB REPL (`remote.fth`) | Hardware Protections Active | Intended Use |
|---|---|---|---|
| **Dev Mode** (`0 FDE-SEALED !`, default on dev images) | **Always reachable over USB** (live probing, `FDE-META`, `KM-VERSION`, `SOURCE-OF`, `REPLACE`) | Read-only eMMC, `QSEE-BASE` at `0x17000000` (outside `GPU-VIEW` & `REAR-RAM`), `V-WIPE` (`v0..v31`), `WIPE64` scrypt RAM, `'FDE-PET` watchdog feed, local-touch PIN input (`0 ECHO !`, never echoed over USB or logged to `SAID`) | Trusted-host development, live read-only TZ probes, interactive debugging |
| **Sealed Mode** (`USB-SEAL` or `phone/build.sh secure`) | **Physically disconnected** (`DCTL.RunStop = 0`, `remote.fth`/`pull.fth` locked out); re-enabling USB forces `FDE-LOCK` first | Everything in Dev Mode **plus** USB kill-switch, Wi-Fi/PCIe powered off, shrunk `GPU-VIEW`, SMP disabled during KDF, ARM64 MMU W^X `SEAL`, `STACK-WIPE`, `SAFELY` Ctrl-C guard, 60s idle auto-lock, and DRAM/FB scrub on `BYE`/`OOPS` | Handling real user secrets / untrusted physical environment (Android parity) |

---

## 3. Track A: Hardening Read-Only Android 8.1 FDE Access

Under `CLAUDE.md` constraints (unlocked bootloader, strictly read-only eMMC), offline flash theft is already at Android parity via QSEE Keymaster. Two inherent limits remain: evil-maid `fastboot boot` (unlocked ORANGE) and unthrottled online guesses against stateless Keymaster RSA sign (mitigate by requiring a **strong passphrase / ≥10-digit PIN**, never a 4-digit PIN, on an unlocked handset).

### Mandatory Runtime Guards (Dev Mode vs. Sealed Mode)

1. **P0 — USB Mode Gate (`usb.fth`, `remote.fth`):**
   - **Dev Mode (default):** USB REPL stays reachable at all times (`FDE-SEALED = 0`). Local touch PIN entry still sets `0 ECHO !`, suppresses `SAID` capture for PIN keystrokes, and never prints secrets or DEK bytes to USB.
   - **Sealed Mode (`USB-SEAL`, required before real PIN on untrusted host/cable):** Clear DWC3 `DCTL.RunStop` (`C704 U@` bit 31), disable endpoints, zero `PLUGGED`/`LINKED`/`OPEN`, lock out `remote.fth` `DO-LINE`/`EVALUATE`, wipe `SAID` (4 KB) and USB `DMA` (4 KB), and refuse `FDE-UNLOCK` while USB is connected. Re-enabling USB (`PLUG`) automatically invokes `FDE-LOCK` + framebuffer wipe first.

2. **P0 — Peripheral DMA & SMMU Containment (`gpu.fth`, `usb.fth`, `pcie.fth`, `qsee.fth`, `fde.fth`):**
   - **DONE:** `QSEE-BASE` relocated to `0x17000000` (`QSEE-MAP`), outside `GPU-VIEW` and `REAR-RAM`.
   - **DONE (live-verified on Nexus 5X):** `gpu.fth` `GPU-VIEW` shrunk from `34 8 VIEW` to `34 6 VIEW  3B 1 VIEW` (`GPU-PAGES[0x3A] = 0` live on Adreno 418) and `usb.fth` `DMA` moved from `FB+5F0000` (`0x39F0000`) to `FB+620000` (`0x3A20000`, live on DWC3 + `test/usb.js` 16/16), isolating eMMC `DMA-AT`, USB `DMA`, `WIFI-RAM`, and ADSP `MDT` from the GPU SMMU.
   - **DONE:** `usb.fth` adds `UNPLUG` (`DCTL.RunStop = 0`, disables endpoints, wipes `SAID` + `DMA`), invoked by opt-in `USB-SEAL`/`FDE-SEAL` and `phone/build.sh secure` (`build/secure.img`); default `phone/build.sh` (`build/nc.img`) keeps Dev Mode USB REPL always on and bakes `/fde.fth` + `/sys/{crypto,crypto64,fdecryp,qsee,rpmbro,fde,fdepin,hwrng,secvol}.fth`.
   - **DONE:** `fde.fth` checks `'FDE-WIFI?` (warns in Dev Mode, refuses `FDE-UNLOCK` in Sealed Mode), adds `FDE-TIMEOUT`/`FDE-TICK` idle auto-lock, and `FDE-BYE` key + Sealed-Mode framebuffer scrub; `fdepin.fth` adds a masked 3×4 touchscreen/keyboard PIN pad (live-verified `PIN-SHOW`, `test/fde.js` 22/22); `hwrng.fth` + `secvol.fth` implement fault-safe MSM8992 HW TRNG probe + Track B AES-128-GCM/Merkle/RPMB anti-rollback volumes (`test/secvol.js` 12/12).
   - Next: disallow secondary SMP cores during `SCRYPT`/`FDE-UNLOCK` and add ARM64 4 KiB L3 W^X `SEAL`.

3. **P0 — Deterministic Zeroization & Reset Scrubbing:**
   - Wrap `FDE-TRY`, `KM-SIGN`, and `FDE-DRIVE` in `SAFELY` (`1 HOLD +! ... RELEASE`) + `CATCH` so Ctrl-C cannot leak `FDE-WORK`, `QSEE-BUF`, or open TZ `op_handle` (always call `KM-ABORT` if handle nonzero).
   - Add `STACK-WIPE` (scrub unused data/return stack frames), call `FDE-UNMAP` right after `FDE-KDF`, set `['] PET 'FDE-PET !` on the phone, and add a 60s idle auto-lock timer.
   - Hook `BYE` and `OOPS` (`phone.fth`/`trap.fth`) to invoke `FDE-LOCK` + `V-WIPE` + `STACK-WIPE` + `FB` erase + `dc civac` before `DIE` drops `PS_HOLD`.

4. **P1 — Strict Footer & Superblock Validation (`fde.fth`):**
   - Already enforced: reject `kdf_type < 3` (no unassisted software KDF downgrade), verify `"aes-cbc-essiv:sha256"` byte-for-byte, check `s_magic == 0xEF53`, `s_log_block_size <= 2`, `s_inodes_count > 0`.
   - Next: verify `scrypted_intermediate_hash` (`crypt_mnt_ftr` @ `0x8EC`, 256-bit check) once confirmed populated by live `FDE-META`, and verify root inode 2 is `S_IFDIR`.

5. **P2 — ARM64 MMU W^X & `SEAL` (`phone.fth`):**
   - Map base Forth/VM/crypto/eMMC/QSEE code as 4 KiB L3 pages (`AP = EL1 RO`, `UXN = 1`), data/stacks/MMIO as `RW + PXN + UXN`, with unmapped stack guard pages; disable `REPLACE` once sealed.

6. **P3 — Firmware Pinning & RNG Hygiene:**
   - Verify SHA-256 of `vendor/firmware/a420_{pm4,pfp}.fw` before GPU load; include `web/random.fth` in `phone/build.sh` with SP 800-90B health tests and wipe `RNG-POOL` on `FDE-LOCK`/`BYE`.

---

## 4. Track B: Native Forth OS Hardware-Backed Encrypted Volume (Full Android Parity+)

To close Track A's two fundamental limits (online brute-force throttling and unauthenticated storage), a native Forth encrypted volume uses all four MSM8992 hardware security pillars:

```
[Local Touch PIN]  (USB disconnected, MMU W^X sealed, Wi-Fi/GPU off)
        │
        ▼
[1. Co-Hosted Gatekeeper TA (0x1001/0x1002 in "keymaster")]
   ◄──► QSEECom RPMB Listener (0x2000) ◄──► eMMC Partition 3 (RPMB)
   ◄──► QSEECom Time Listener (0x000B)
   • Hardware HMAC-authenticated failure counter & exponential backoff in RPMB
   • Dedicated Forth UID namespace (does not touch Android user 0)
   • Mints 69-byte TZ-HMAC-signed hw_auth_token_t
        │
        ▼
[2. Keymaster 1.0 TA (0x108/0x10F..0x112 in "keymaster")]
   • Unwraps 256-bit Volume Master Key (VMK) bound to QFPROM SHK +
     KM_TAG_USER_SECURE_ID + KM_TAG_USER_AUTH_TYPE(PASSWORD) + KM_TAG_AUTH_TIMEOUT
   • Verifies hw_auth_token_t (KM_TAG_AUTH_TOKEN = 0x900003EA) inside TrustZone
   • Normal-world bypass of Gatekeeper is cryptographically impossible
        │
        ▼
[3. Subkeys via HKDF-SHA256 (ARMv8 CE)] -> wipe VMK & auth token + V-WIPE
        │
        ▼
[4. Authenticated Anti-Rollback Volume (ARMv8 CE AES-GCM + PMULL)]
   • Per-4KiB block AEAD; nonce = LE64(write_gen) || HW-TRNG-32 (safe for rewrites)
   • AAD = (magic || vol_uuid || block_idx || block_gen)
   • SHA-256 Merkle tree over block (nonce||tag) pairs -> 32B root + 64-bit gen
     pinned in RPMB (defeats sector tampering AND whole-volume rollback — stronger than Android FDE)
```

### Production Locked-Boot Tier (Optional, Dedicated Device)
- **Dev Tier (`fastboot boot`, unlocked ORANGE):** Protects against offline flash extraction and (with Track B) online PIN brute-force, but not against an evil-maid replacing the RAM image before PIN entry.
- **Production Tier (locked custom Verified Boot):** Build stripped `phone/build.sh secure` (omitting `remote.fth`, `pull.fth`, `wifi.fth`, `pcie.fth`, `bt.fth`), sign with owner's RSA-2048 Verified Boot key, flash to `boot`, and lock the bootloader so `aboot` enforces signature verification and disables `fastboot boot` RAM injection.
