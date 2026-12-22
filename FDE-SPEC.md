# Nexus 5X Android 8.1 FDE: Read-Only Decryption Spec

Read-only decryption of the owner's PIN-protected Android 8.1 full-disk encryption (FDE) `userdata` volume from standalone Forth OS on the Nexus 5X (`bullhead` / MSM8992), using TrustZone Keymaster + ARMv8 CPU crypto.

Related specs:
- [CRYPTO-HW.md](CRYPTO-HW.md) — MSM8992 crypto hardware map and unified ARMv8 CE ESSIV architecture.
- [QSEE-SPEC.md](QSEE-SPEC.md) — Clean-room QSEECom SMC, Keymaster 1.0, co-hosted Gatekeeper 1.0, and RPMB/Time/SSD listener wire protocols.
- [SECURITY-PARITY.md](SECURITY-PARITY.md) — Android 8.1 security parity gap analysis, runtime hardening (Track A), and Gatekeeper+RPMB native volume design (Track B).

**Hard invariants**
- **Read-only flash:** `emmc.fth` stays strictly read-only. Zero writes to `metadata`, `userdata`, RPMB, or any partition.
- **Dev Mode vs. Sealed Mode:** In **Dev Mode** (default on dev images), the USB Forth REPL (`remote.fth`) stays reachable at all times per `CLAUDE.md` for live probes and debugging, while PIN input stays local-touch (`0 ECHO !`, never echoed over USB or saved to `SAID`). In **Sealed Mode** (`USB-SEAL` / `phone/build.sh secure`), USB is physically disconnected (`DCTL.RunStop = 0`) while unlocked and re-enabling USB forces `FDE-LOCK` first (see [SECURITY-PARITY.md](SECURITY-PARITY.md) §2).
- **No secrets in git / disk:** Never persist or commit credentials, footers, keys, or userdata bytes.
- **Fail closed:** Any invalid magic, SMC error, Keymaster error, or bad ext4 superblock wipes all key material and refuses mount.

---

## 1. Confirmed Hardware & Firmware Facts

Verified from the December 19 backup (`vendor.img`, `modem.img`, `partitions.txt`), the live Forth probe, and disassembly of `vendor/lib64/hw/keystore.msm8992.so` and `vendor/bin/qseecomd`:

| Component | Confirmed fact |
|---|---|
| Storage layout | GPT #30 `metadata` (16 MiB), #32 `keymaster` (512 KiB), #33 `cmnlib` (512 KiB), #45 `userdata` (25.4 GiB) |
| Encryption mode | Android 8.1 block FDE (`ro.crypto.type=block`, `metadata` magic `0xD0B5B1C4`, `require_password_to_decrypt=1`) |
| Block cipher | CPU AES (`qcrypto` DTBs set `qcom,use-sw-aes-*`, no eMMC ICE binding); ARMv8 CE (`aese`/`aesd`/`sha256*`) available on MSM8992 |
| Keymaster HAL | `android.hardware.keymaster@3.0-impl.so` wraps `keystore.msm8992.so` (`keymaster1_device`, Keymaster QTI HAL) |
| Keymaster TA | Not in `modem.img`; lives in GPT partitions `keymaster` + `cmnlib` (pre-loaded by `aboot` into QSEE; looked up as `"keymaste"` / `"keymaster"`) |
| Persistent state | Android 8.1 FDE unlock uses **Keymaster RSA raw sign**, not Gatekeeper — stateless in TZ; `vold` only writes `failed_decrypt_count` in software to `metadata`, which we never write |

---

## 2. End-to-End Unlock Pipeline

```
metadata (eMMC, read-only)
  └─► 1. Parse crypt_mnt_ftr (0x000..0x92C)
           magic = 0xD0B5B1C4, keysize = 16, cipher = "aes-cbc-essiv:sha256"
           salt[16], N/r/p, kdf_type, master_key[16], keymaster_blob[blob_size]

PIN (touch keypad, local RAM)
  └─► 2. scrypt #1: ik1[32] = scrypt(PIN, salt, N=1<<N_f, r=1<<r_f, p=1<<p_f)
         Wipe PIN immediately.

QSEE TrustZone (EL1 -> EL3 SMC)
  └─► 3. Keymaster TA RSA-2048 raw sign:
           to_sign[256] = pad(ik1, kdf_type)
           sig[256] = KM_BEGIN(SIGN, DIGEST_NONE, PAD_NONE, keymaster_blob)
                   -> KM_UPDATE(op_handle, to_sign)
                   -> KM_FINISH(op_handle)

CPU Crypto (RAM-only)
  └─► 4. scrypt #2 & DEK unwrap:
           ik2[32] = scrypt(sig, salt, N, r', p)      (kek = ik2[0..15], iv = ik2[16..31])
           dek[16] = AES-128-CBC-DEC(kek, iv, master_key[0..15])
           essiv_key[32] = SHA-256(dek)
           Wipe ik1, to_sign, sig, ik2.

Verification & Read-Only Block Adapter
  └─► 5. Decrypt userdata sector 2 (ext4 superblock, 1024B):
           For each 512B sector s (relative to userdata start):
             iv[16] = AES-256-ECB-ENC(essiv_key, LE64(s) || 0x00*8)
             plain[s] = AES-128-CBC-DEC(dek, iv, cipher[s])
         Verify ext4 magic == 0xEF53 and s_blocks_count fits fs_size.
         Install adapter into DRIVE for ext4.fth / files.fth (read-only).
```

---

## 3. Binary Formats & Wire Protocols

### 3.1 `struct crypt_mnt_ftr` (`metadata` offset 0, little-endian)

| Offset | Size | Field | Notes |
|---|---:|---|---|
| `0x000` | 4 | `magic` | Must be `0xD0B5B1C4` |
| `0x004` | 2 | `major_version` | Expected `1` |
| `0x006` | 2 | `minor_version` | Expected `3` |
| `0x008` | 4 | `ftr_size` | Struct size in bytes |
| `0x00C` | 4 | `flags` | Reject if `CRYPT_ENCRYPTION_IN_PROGRESS` (`0x01`) |
| `0x010` | 4 | `keysize` | Expected `16` (AES-128) |
| `0x014` | 4 | `crypt_type` | Deprecated |
| `0x018` | 8 | `fs_size` | Encrypted volume size in 512-byte sectors |
| `0x020` | 4 | `failed_decrypt_count` | Read-only (never modified) |
| `0x024` | 64 | `crypto_type_name` | NUL-terminated, e.g. `"aes-cbc-essiv:sha256"` |
| `0x064` | 4 | `spare2` | Alignment padding |
| `0x068` | 48 | `master_key` | Encrypted DEK (first `keysize` bytes) |
| `0x098` | 16 | `salt` | Scrypt salt |
| `0x0A8` | 16 | `persist_data_offset[2]` | Unused |
| `0x0B8` | 4 | `persist_data_size` | Unused |
| `0x0BC` | 1 | `kdf_type` | `1`=PBKDF2, `2`=scrypt, `3`=KM_UNPADDED, `4`=KM_BAD_PAD, `5`=KM_BAD_PAD_SLOW_R1, `6`=KM_GOOD (`KDF_SCRYPT_KEYMASTER`) — verify live value on `metadata` |
| `0x0BD` | 1 | `N_factor` | `N = 1 << N_factor` (typically `15` -> 32768) |
| `0x0BE` | 1 | `r_factor` | `r = 1 << r_factor` (typically `3` -> 8) |
| `0x0BF` | 1 | `p_factor` | `p = 1 << p_factor` (typically `1` -> 2) |
| `0x0C0` | 8 | `encrypted_upto` | Must be ignored unless in-progress flag set |
| `0x0C8` | 32 | `hash_first_block` | In-progress check only |
| `0x0E8` | 2048 | `keymaster_blob` | Hardware-wrapped Keymaster RSA key blob |
| `0x8E8` | 4 | `keymaster_blob_size` | Actual byte length of `keymaster_blob` (`<= 2048`) |
| `0x8EC` | 32 | `scrypted_intermediate_hash` | Optional intermediate verification hash |

**KDF padding for `to_sign` (RSA-2048, 256 bytes):**
- `KDF_SCRYPT_KEYMASTER` (`kdf_type = 5` in Oreo `cryptfs.h` — verify exact enum): `0x00 || ik1[0..31] || 0x00 * 223`.
- Second `scrypt` uses `sig[0..255]` as password with the same `salt`, `N`, `r`, `p` (except `SLOW_R1` which uses `r = 1`).

### 3.2 Qualcomm QSEECom SMC Interface (MSM8992, ARMv8 32-bit SMC)

Uses the same ARMv8 yielding SMC convention already proven in `forth/adsp.fth` (`x0` = function ID, `x1` = `arginfo`, `x2..x4` = args 0..2, `x5` = arg 3 or physical address of `u32 extra[]` when `nargs > 4`, `x6` = session ID `0`, retry while `x0 == 1` `TZ_INTERRUPTED`).

| Call | `x0` (SMC ID) | `x1` (`arginfo`) | Arguments | Return (`x0..x3`) |
|---|---:|---:|---|---|
| `TZ_OS_APP_LOOKUP_ID` | `0x32000103` | `0x0022` (2: `BUF_RW`, `VAL`) | `x2` = `name_phys`, `x3` = `name_len` | `x0`=0, `x1`=`app_id`, `x2`=`resp_type` (`0xEE01`) |
| `TZ_APP_QSAPP_SEND_DATA_ID` | `0x30000101` | `0x0885` (5: `VAL`, `BUF_RW`, `VAL`, `BUF_RW`, `VAL`) | `x2`=`app_id`, `x3`=`req_phys`, `x4`=`req_len`, `x5`=`&extra` (`u32[2] = {rsp_phys, rsp_len}`) | `x0`=0, `x1`=`result` (`0`=OK, `1`=listener), `x2`=`resp_type`, `x3`=`data` |

- Shared command/response buffer: `0xA000` (40 KiB) physically contiguous uncached RAM (`0x17000000` via `QSEE-MAP`, PTE `0xF09` with ARMv8 `nG` bit for `ISOLATE`, cleanly outside `gpu.fth`'s SMMU window `0x03400000..0x03BFFFFF`, `REAR-RAM` `0x16000000..0x16FFFFFF`, Camera `0x14000000`, and ADSP `0x15000000`).
- Scrypt scratch RAM: 34 MiB cached RAM at `0x38000000..0x3A1FFFFF` (`FDE-MAP`/`FDE-UNMAP`, PTE `0xF05` with `nG` bit), clear of ramdisk (`0x30..0x33`) and `SPEECH` (`0x34..0x35`, `0x3C..0x3F`).
- Read-only QSEE listeners (`forth/rpmbro.fth`, `QSEE-LISTEN-ON`): registers `0x000B` (Time), `0x2000` (RPMB read-only), and `0x3000` (SSD read-only) **before** the first Keymaster key-blob op (`KM-BEGIN`), because live MSM8992 TZ issues a read-only `RPMB_READ` (`0x102`, 25 frames, JEDEC `0x0004` `AUTH_DATA_READ`) on the first key op. `RPMB_WRITE` (`0x103`) and `SSD_WRITE` (`0x203`) are unconditionally rejected, and `EXT_CSD[179]` is verified `== 3` before any RPMB transfer and unconditionally restored to `0` (User Data Area) in `CATCH`.
- **Never unload** the `keymaster` TA (the stock bullhead kernel explicitly forbids unloading it).

### 3.3 Keymaster 1 QTI TA Wire Protocol

Decoded directly from `vendor/lib64/hw/keystore.msm8992.so` (`0x2a5c`–`0x4308`). All fields are little-endian. Response starts immediately at `buf + req_len` with `rsp_len = 0xA000 - req_len`.

1. **`KEYMASTER_GET_VERSION` (`0x200`)**
   - Req (4B): `[+0] u32 0x200`
   - Rsp (`buf+4`): `[+0] s32 status`, `[+4] u32 api_major`, `[+8] u32 api_minor`, `[+12] u32 ta_major`, `[+16] u32 ta_minor`

2. **`KEYMASTER_SET_VERSION` (`0x207`)** *(call once if required by TA)*
   - Req (24B): `[+0] 0x207`, `[+4] 0x100`, `[+8] 1`, `[+12] 1`, `[+16] 1`, `[+20] 1`
   - Rsp (`buf+24`): `[+0] s32 status`

3. **`KEYMASTER_BEGIN` (`0x10F`)**
   - Req header (24B):
     - `[+0x00] u32 0x10F`
     - `[+0x04] u32 purpose` (`2` = `KM_PURPOSE_SIGN`)
     - `[+0x08] u32 key_blob_offset` (`0x18`)
     - `[+0x0C] u32 key_blob_len` (`keymaster_blob_size`)
     - `[+0x10] u32 in_params_offset` (`0x18 + key_blob_len`)
     - `[+0x14] u32 in_params_count` (`2`)
   - Payload at `+0x18`: `keymaster_blob[key_blob_len]`
   - Payload at `+0x18 + key_blob_len`: two 12-byte packed params (`24B` total):
     - `{ u32 0x20000005 (KM_TAG_DIGEST),  u32 0 (KM_DIGEST_NONE), u32 0 }`
     - `{ u32 0x20000006 (KM_TAG_PADDING), u32 1 (KM_PAD_NONE),    u32 0 }`
   - Rsp (`buf + req_len`): `[+0x00] s32 status`, `[+0x08] u32 out_params_off`, `[+0x0C] u32 out_params_cnt`, `[+0x10] u64 op_handle`, `[+0x18] u32 alg`

4. **`KEYMASTER_UPDATE` (`0x111`)**
   - Req header (28B):
     - `[+0x00] u32 0x111`
     - `[+0x04] u64 op_handle` *(unaligned at +4)*
     - `[+0x0C] u32 in_params_offset` (`0`)
     - `[+0x10] u32 in_params_count` (`0`)
     - `[+0x14] u32 input_offset` (`0x1C`)
     - `[+0x18] u32 input_len` (`256`)
   - Payload at `+0x1C`: `to_sign[256]`
   - **Pre-fill response header before SMC:** `[rsp+0x08] = 0x14`, `[rsp+0x0C] = 0x9FEC - req_len`
   - Rsp: `[+0x00] s32 status`, `[+0x08] u32 out_off`, `[+0x0C] u32 out_len`, `[+0x10] u32 input_consumed` (`256`)

5. **`KEYMASTER_FINISH` (`0x112`)**
   - Req header (28B):
     - `[+0x00] u32 0x112`
     - `[+0x04] u64 op_handle` *(unaligned at +4)*
     - `[+0x0C..0x1B] u32 0, 0, 0, 0`
   - **Pre-fill response header before SMC:** `[rsp+0x08] = 0x10`, `[rsp+0x0C] = 0x9FF0 - req_len`
   - Rsp: `[+0x00] s32 status`, `[+0x08] u32 out_off`, `[+0x0C] u32 out_len` (`256`), signature bytes at `rsp + out_off`

6. **`KEYMASTER_ABORT` (`0x113`)** *(error cleanup)*
   - Req (12B): `[+0x00] u32 0x113`, `[+0x04] u64 op_handle`

---

## 4. Implementation & Test Plan

| Module | Contents | Verification |
|---|---|---|
| `web/crypto.fth` + `web/crypto64.fth` | Unified `ESSIV-KEY` / `ESSIV-ENCRYPT` / `ESSIV-DECRYPT` (`ESSIV-SIZE = 0x4E0`) with ARMv8 CE `ESSIV-ENC64`/`ESSIV-DEC64` + `V-WIPE` | `node test/crypto.js arm essiv`, `node test/crypto.js arm gcm`, `node test/essblock.js` |
| `forth/fdecryp.fth` | `PBKDF2-1`, `SCRYPT` (NEON `SALSA-CORE` + `XOR-BLK` + `WIPE64` + `'FDE-PET`), `FDE-CBC-UNWRAP` (ARMv8 CE AES-128-CBC + `V-WIPE`) | `node test/fde-crypto.js` (NIST AES-128-CBC, RFC 7914 scrypt, Android `N=32768 r=8 p=2`) |
| `forth/qsee.fth` | `QSEE-SMC` (5-arg indirect SMC returning `x0..x3`), `QSEE-MAP` (`0x17000000`, `nG` `0xF09`), `QSEE-LOOKUP` (`x3=app_id`), `QSEE-REG`/`QSEE-UNREG`/`QSEE-CONT`, `QSEE-SEND` listener loop, `KM-VERSION`, `KM-SET-VER`, `HOLD`-guarded `KM-SIGN` (with `KM-ABORT-IF` unwind), `KM-ABORT`, `HOLD`-guarded co-hosted `GK-VERIFY` (`0x1002`) | `node test/fde.js` (31/31 incl. RPMB callback, `KM-ABORT` unwind, & Gatekeeper `0x1002`) + live Nexus 5X hardware RSA-2048 sign (`0x100`B) & Gatekeeper `0x1002` probe |
| `forth/rpmbro.fth` | Strictly read-only QSEE listeners (`RPMB 0x2000` read-only with `req_type` & `EXT_CSD[179]` interlocks, `Time 0x000B`, `SSD 0x3000` read-only, auto-hooked via `'QSEE-LST-ON`) | Live Nexus 5X Keymaster `RPMB_READ` (`0x102`, 25 frames, `req_type=0x0004`) serviced read-only; `EXT_CSD[179]` verified restored to `0` |
| `forth/armseal.fth` | ARM64 4 KiB L3 MMU W^X `ARM-SEAL` (`RO+RX` VM/core/`VECTORS`/`SEAL-RANGE`, `RW+NX` stacks/sysvars/`VGA`, unmapped `0xE0000`/`0xF1000` stack guard pages, `REPLACE` lockout, `SEAL-TABLES`) | `node test/armseal.js` (15/15 fault & W^X verification in ARM64 QEMU) |
| `forth/fde.fth` | `FDE-INIT`, `FDE-STATUS`, `FDE-META`, `FDE-MAP`/`FDE-UNMAP` (`0x38000000..0x3A1FFFFF`, `nG` `0xF05`), `CODE STACK-WIPE`, `FDE-SMP-OFF`, `HOLD`-guarded `FDE-UNLOCK`/`FDE-DRIVE`, ext4 superblock + root inode 2 (`S_IFDIR`) verify, `FDE-LOCK`, `FDE-TIMEOUT`/`FDE-TICK`, Wi-Fi PCIe guard, `FDE-BYE`, opt-in `FDE-SEAL` (`USB-SEAL` + `ARM-SEAL`) | `node test/fde.js` (31/31) + live Nexus 5X cold-boot unlock on stock `build/nc.img` (`11.56 s` full unlock, `64.4 MB/s` eMMC+CE ESSIV read, live `userdata` ext4 `FILES`/`FILE-SIZE`, repeated lock/unlock cycles) |
| `forth/fdepin.fth` + `phone/fde.fth` | Local masked 3×4 touchscreen & keyboard PIN pad (`FDE-PROMPT`) + interactive read-only decrypted `userdata` browser (`FDE-BROWSE`, text/hex preview, `[Up]`/`[/media/0]`/`[Lock]`, idle auto-lock) | `node test/fde.js` (31/31 incl. browser navigation/preview/wipe) + `node test/names.js` |
| `forth/hwrng.fth` + `forth/secvol.fth` | MSM8992 HW TRNG (`0xF9BFF000`) + Track B AES-128-GCM / SHA-256 Merkle / RPMB anti-rollback / Gatekeeper+Keymaster volume (pluggable hooks, zero phone flash writes) | `node test/secvol.js` (12/12: format, write/read, ciphertext flip, tag flip, block swap, Gatekeeper throttle, snapshot rollback reject) |

---

## 5. Live Nexus 5X Verification Results (Read-Only, Zero Flash Writes)

Verified end-to-end on stock unmodified `build/nc.img` (`fastboot boot` into RAM only, Dev Mode USB REPL active throughout):
1. **Hardware crypto (`CPU-HAS = 0x11120`):** ARMv8 AES + PMULL + SHA-1 + SHA-256 + CRC32 active; combined eMMC HS200 read + ARMv8 CE ESSIV decryption measured at **64.4 MB/s** (`1 MiB` in `15.53 ms`).
2. **Metadata (`FDE-META`):** `FDE v1.3`, `size=0x930`, `flags=0`, `keysize=16`, `cipher=aes-cbc-essiv:sha256`, `kdf=5` (`KDF_SCRYPT_KEYMASTER`), `N=32768`, `r=8`, `p=2`, `km_blob=0x580` (1,408 bytes), `fs_sectors=53,288,924`.
3. **QSEE Keymaster 1.0 + Gatekeeper 1.0:** `"keymaster"` preloaded at `app_id = 3` (`x3` of `0x32000103`), `api = 1.0`, `ta = 1.10`, `KM-SET-VER = 0`, `RPMB_READ` (`0x102`, 25 frames, JEDEC `0x0004`) serviced read-only with `EXT_CSD[179]` restored to `0`, `KM-SIGN` returned 256-byte (`0x100`) hardware RSA-2048 signature, and co-hosted Gatekeeper `0x1002` (`GK-VERIFY`) responded cleanly inside `app_id = 3`.
4. **End-to-end FDE unlock & lock:** Cold-boot single-word `S" <pin>" FDE-UNLOCK` auto-initialized via `FDE-INIT` and unlocked in **11.56 s** (2× `scrypt` + TrustZone RSA-2048 sign + DEK unwrap + ext4 superblock `0xEF53` verify: 6,661,115 × 4 KiB blocks = 25.41 GiB); wrong PIN cleanly rejected and wiped; standard `forth/files.fth` (`FILES`, `FILE-SIZE`) read decrypted `userdata`; `FDE-LOCK` wiped all keys and restored raw ciphertext; repeated unlock/lock cycles verified cleanly.
