# Nexus 5X (MSM8992) Crypto & Security Hardware Support

Inventory of every cryptographic and security hardware block on the Nexus 5X (`bullhead`, Snapdragon 808 / MSM8992), how Forth OS uses it, and how our ARMv8 CE + TrustZone stack integrates with `web/crypto.fth`, `ESSDISK.md`, and `USERDATA.md`.

Related specs:
- [QSEE-SPEC.md](QSEE-SPEC.md) — Clean-room QSEECom SMC, Keymaster 1.0, co-hosted Gatekeeper 1.0, and RPMB/Time/SSD listener wire specs.
- [SECURITY-PARITY.md](SECURITY-PARITY.md) — Android 8.1 vs Forth OS threat-model matrix and hardening specs (Track A read-only FDE, Track B native Gatekeeper+RPMB+Keymaster volume).
- [FDE-SPEC.md](FDE-SPEC.md) — Android 8.1 FDE metadata, KDF, and read-only unlock pipeline.

---

## 1. MSM8992 Hardware Crypto & Security Map

| Hardware Block | Address / Interface | Capability on MSM8992 | Forth OS Support |
|---|---|---|---|
| **ARMv8.0 Crypto Extensions** (`ID_AA64ISAR0_EL1`) | CPU instructions (`aese`/`aesd`/`aesmc`/`aesimc`, `pmull`/`pmull2`, `sha256h`/`h2`/`su0`/`su1`, `sha1*`, `crc32*`) | Present on all 6 cores (4×A53 + 2×A57); constant-time, >100 MB/s | **Accelerated** in `web/crypto64.fth` (SHA-256, AES-128-CTR, GHASH, **AES-128-CBC-ESSIV:SHA256**, `V-WIPE`) and `forth/fdecryp.fth` (NEON Salsa20/8, `AES128-CBC-DEC`). SHA-1 CE unused (`wpa.fth` uses Forth SHA-1). |
| **Hardware TRNG / PRNG** | MMIO `0xF9BFF000`, GCC vote `0xFC401484` bit 13, `CBCR` `0xFC400D04` | Hardware LFSR/TRNG (`msm_rng`) | Implemented in `web/random.fth` (16-word startup check, zero/repeat reject, SHA-256 whitening, fail-closed `'RANDOM`). **Gap:** not included in `phone/build.sh`; `forth/wlan.fth` reads `0xF9BFF000` raw without whitening/timeout. |
| **Qualcomm Crypto Engine (`QCE50`)** | MMIO `0xFD440000` | Dedicated BAM-DMA crypto offload | Present in silicon, **intentionally bypassed by stock Android**: all 6 bullhead r18 DTBs set `qcom,use-sw-aes-*` so Linux uses faster CPU ARMv8 CE (`cbc-aes-ce`). Not needed in Forth OS. |
| **Inline Crypto Engine (`ICE`)** | Storage controller inline AES | **Absent on bullhead eMMC** (`0xF9824900` has no ICE DT binding or `sdhci-msm` hook despite defconfig option) | Not applicable; bullhead Android 8.1 FDE uses CPU `dm-crypt` (`aes-cbc-essiv:sha256`). |
| **TrustZone / QSEE & QFPROM SHK** | ARMv8 32-bit yielding SMC (`x6=0`, retry on `x0=1`; 64-bit SMC rejected by TZ) | SoC-fused Secondary Hardware Key (SHK) never leaves Secure World; hosts `keymaster` (with co-hosted Gatekeeper) & `cmnlib` TAs | Used in `adsp.fth`, `pcie.fth`, `smp.fth`, `gpu.fth`, and `forth/qsee.fth` (`TZ_OS_APP_LOOKUP_ID`, `TZ_APP_QSAPP_SEND_DATA_ID`, Keymaster 1.0 sign). |
| **eMMC RPMB (Partition 3)** | SDHCI `0xF9824900`, `EXT_CSD[179]` `PARTITION_ACCESS = 3`, `CMD23` Reliable Write (`0x80000001`) | HMAC-SHA256 authenticated replay-protected counter/storage shared with TZ | **Blocked by design** in `forth/emmc.fth` (`HARMLESS?` rejects `CMD6` `0xB3`, `CMD23`, `CMD25`). Required only for Track B (Gatekeeper throttling & Merkle anti-rollback; see [QSEE-SPEC.md](QSEE-SPEC.md) §2.2). |
| **IOMMU / SMMU** | GPU SMMU `0xFDB10000` (`gpu.fth`), Camera SMMU `0xFDA44000` (`camera.fth`), TZ XPU (ADSP/Modem) | Restricts peripheral DMA to allowlisted physical pages | Camera & ADSP/Modem properly isolated. **Critical gaps** in `gpu.fth` (`34 8 VIEW` overlaps `0x03800000..0x03AFFFFF`) and `pcie.fth` (Wi-Fi has zero SMMU). See [SECURITY-PARITY.md](SECURITY-PARITY.md). |

---

## 2. Unified ARMv8 CE Architecture (`web/crypto.fth` + `web/crypto64.fth` + `forth/fdecryp.fth`)

Parallel work added portable bitsliced `AES-128-CBC-ESSIV:SHA256` to `web/crypto.fth` (commit `4509d66`), `forth/essdisk.fth` (`e3fa297`), and `forth/essblock.fth` (`bb3d414`). We unified hardware acceleration directly into `web/crypto.fth` + `web/crypto64.fth` so **every** ESSIV consumer (`essdisk.fth`, `essblock.fth`, `fde.fth`, `test/crypto.js`) automatically uses ARMv8 CE with zero word-name collisions:

1. **Schedule layout (`web/crypto.fth`, `ESSIV-SIZE = 0x4E0`):**
   - `+0x000..+0x15F`: Bitsliced packed AES-128 round keys (portable Forth fallback)
   - `+0x160..+0x33F`: Bitsliced packed AES-256 round keys (portable Forth fallback)
   - `+0x340..+0x3EF`: Raw AES-128 round keys (`176` bytes, for ARMv8 CE)
   - `+0x3F0..+0x4DF`: Raw AES-256 round keys (`240` bytes, for ARMv8 CE)
2. **Dispatch vectors (`web/crypto.fth` & `web/crypto64.fth`):**
   - `'ESSIV-ENC` and `'ESSIV-DEC` follow the exact same pattern as `'CTR`, `'GHASH`, and `'BLOCKS256`.
   - `PLAIN` selects portable bitsliced Forth (`PLAIN-ESSIV-ENC`, `PLAIN-ESSIV-DEC`).
   - `QUICK` detects `CPU-HAS F0 AND` (ARMv8 AES CE) and installs `FAST-ESSIV-ENC` (`ESSIV-ENC64`) and `FAST-ESSIV-DEC` (`ESSIV-DEC64`).
   - `ESSIV-DEC64` converts raw `K1..K9` to Equivalent Inverse Cipher keys in-register via 9× `aesimc` once per 512-byte sector, needing no extra inverse schedule memory.
   - Both kernels end with **`V-WIPE`** (clears `v0..v7` and `v16..v31`) so AES round keys and IVs never persist in NEON registers.
3. **FDE KDF & unwrap module (`forth/fdecryp.fth`):**
   - Contains only primitives not in `web/crypto.fth`: NEON diagonalized `SALSA-CORE` (Salsa20/8), `XOR-BLK`, `WIPE64`, `PBKDF2-1`, `SCRYPT` (RFC 7914, with `'FDE-PET` watchdog-petting hook every 256 `ROMIX` iterations and full `V` table wipe), and `FDE-CBC-UNWRAP` (ARMv8 CE AES-128-CBC DEK unwrap + `V-WIPE`).
   - Verified in QEMU (`node test/crypto.js arm essiv`, `node test/crypto.js arm gcm`, `node test/fde-crypto.js`, `node test/fde.js`):
     - Real Android FDE `scrypt(N=32768, r=8, p=2)` matches Node `crypto.scryptSync` bit-for-bit in ~0.9–1.9s under ARM64 HVF.
     - Full 9,001-byte ext4 file decryption via `fde.fth` -> `qsee.fth` -> `crypto64.fth` `ESSIV-DEC64` -> `ext4.fth` passes SHA-256 check byte-for-byte.

---

## 3. Load-Order & Name-Shadowing Rules

Because Forth OS binds names at compile time without warnings (`CLAUDE.md`):
- `web/crypto.fth` defines `BLOCKS` (SHA-2 blocks) and `BYTES` (memcpy), shadowing `phone.fth`'s `BLOCKS` (MMU 2 MiB mapper) and `BYTES` (bytes-per-pixel). Never call `phone.fth`'s `BLOCKS` after loading `web/crypto.fth` (`fde.fth` and `qsee.fth` write L2 page-table entries directly).
- `web/random.fth` defines `RAW`, shadowing `usb.fth`'s `RAW` parser used by `pcie.fth`. Always load `pcie.fth` before `web/random.fth` (or rename `random.fth`'s internal `RAW`).
- `QSEE-BASE` (`forth/qsee.fth`) defaults to uncached physical `0x17000000` (via `QSEE-MAP`), cleanly outside `gpu.fth`'s SMMU window (`0x03400000..0x039FFFFF` & `0x03B00000..0x03BFFFFF`), Camera (`0x14000000`, `REAR-RAM` `0x16000000..0x16FFFFFF`), and ADSP (`0x15000000`).
- `forth/hwrng.fth` implements the MSM8992 HW PRNG/TRNG driver (`0xF9BFF000`, `GCC` `0x1484` bit 13 / `0x1304` CBCR, `HW-RAND-ON`, `HW-RAND32`, `HW-RAND-BYTES`, tested via `test/secvol.js`). Live Nexus 5X probing confirmed `0xFC401304` stays `0x8000CFF0` (`CLK_OFF=1`, gated by RPM/TZ from EL1) and reading `0xF9BFF000` while gated triggers a bus abort; `HW-RAND-ON` checks `CLK_OFF` first and cleanly returns `0` without faulting.
- Live Nexus 5X verification confirmed relocated USB `DMA` (`0x3A20000`) and shrunk Adreno 418 SMMU (`GPU-VIEW` `34 6 VIEW  3B 1 VIEW`: `GPU-PAGES[0x3A] = 0`, `GPU-PAGES[0x3B] = 0x03B30C02`) both work cleanly on real silicon.
- `forth/secvol.fth` implements Track B authenticated anti-rollback volumes (ARMv8 CE AES-128-GCM + SHA-256 Merkle root + RPMB monotonic gen/root + Gatekeeper/Keymaster binding, tested 12/12 in `test/secvol.js` against RAM-backed images; zero phone flash writes).
- Live Nexus 5X verification confirmed `CPU-HAS = 0x11120` (AES+PMULL+SHA1+SHA256+CRC32), `"keymaster"` preloaded at `app_id = 3` (`x3` of `0x32000103`), `api = 1.0`, `ta = 1.10`, `SetVersion = 0`, and first-op read-only `RPMB_READ` (`0x102`, 25 frames, JEDEC `0x0004`) handled by `forth/rpmbro.fth`.
