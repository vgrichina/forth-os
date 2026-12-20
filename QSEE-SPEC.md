# Clean-Room MSM8992 QSEECom, Keymaster, Gatekeeper & Listener Protocol Spec

Clean-room behavioral and wire-level specification for the Qualcomm Secure Execution Environment (QSEE) Trusted Applications and normal-world listeners on the Nexus 5X (`bullhead`, MSM8992, Android 8.1).

All multi-byte integers are little-endian unless explicitly noted (JEDEC RPMB 512-byte frames and `hw_auth_token_t` fields are big-endian). Struct offsets are relative to the start of each request or response message unless noted.

---

## 1. QSEECom ARMv8 32-Bit SMC Transport

MSM8992 TrustZone accepts 32-bit yielding SMCs (`bit 30 = 0`, `bit 31 = 0`) and rejects 64-bit SMCs (`0x42...`).
- **Registers in:** `x0` = SMC Function ID, `x1` = `arginfo`, `x2..x4` = `args[0..2]`, `x5` = `args[3]` (if `nargs <= 4`) or physical address of `uint32_t extra[]` containing `args[3..nargs-1]` (if `nargs > 4`), `x6` = `0` (session ID).
- **Interrupt retry:** While `x0 == 1` (`TZ_INTERRUPTED`), re-issue `smc #0` preserving `x0` and `x6` (session ID).
- **Registers out:** `x0` = SMC status (`0` = OK), `x1` = QSEE result (`0` = `QSEOS_RESULT_SUCCESS`, `1` = `QSEOS_RESULT_INCOMPLETE` / listener request, `0xFFFFFFFF` = not found/error), `x2` = response type (`0xEE01` = `APP_ID`, `0xEE02` = `LISTENER_ID`, `0xEE03` = `APP_STATE_ID`), `x3` = payload (`app_id` when `x2 == 0xEE01`, `listener_id` when `x2 == 0xEE02`, app state `2=LOADED` when `x2 == 0xEE03`).
- **Arginfo bitfield:** `nargs` in `[3:0]`; 2-bit type for `arg[k]` in `[5+2k : 4+2k]` where `0`=`VAL`, `1`=`BUF_RO`, `2`=`BUF_RW`, `3`=`BUFVAL`.

| Call | `x0` (SMC ID) | `x1` (`arginfo`) | Arguments (live-verified on MSM8992) |
|---|---:|---:|---|
| `TZ_OS_APP_LOOKUP_ID` | `0x32000103` | `0x0022` (2: `BUF_RW`, `VAL`) | `name_phys`, `name_len` -> `x1=0, x2=0xEE01, x3=app_id` (`3` for `"keymaster"`) |
| `TZ_OS_APP_GET_STATE_ID` | `0x32000104` | `0x0001` (1: `VAL`) | `app_id` -> `x1=0, x2=0xEE03, x3=2` (`LOADED`) |
| `TZ_APP_QSAPP_SEND_DATA_ID` | `0x30000101` | `0x0885` (5: `VAL`, `BUF_RW`, `VAL`, `BUF_RW`, `VAL`) | `app_id`, `req_phys`, `req_len`, `extra = {rsp_phys, rsp_len}` |
| `TZ_OS_REGISTER_LISTENER_ID` | `0x32000201` | `0x0083` (3: `VAL`, `BUF_RW`, `VAL`) | `listener_id`, `sb_phys`, `sb_len` -> `x0=0, x1=0` |
| `TZ_OS_DEREGISTER_LISTENER_ID` | `0x32000202` | `0x0001` (1: `VAL`) | `listener_id` -> `x0=0, x1=0` |
| `TZ_OS_LISTENER_RESPONSE_HANDLER_ID` | `0x32000203` | `0x0002` (2: `VAL`, `VAL`) | `listener_id`, `status` (`0`=OK) -> resumes blocked TA (`x1=0, x2=0xEE01` or next `x1=1, x2=0xEE02`) |

**Memory & lifecycle rules:**
- Shared command/response buffer must be physically contiguous uncached RAM (`709` attribute) **outside** GPU (`0x03400000..0x03BFFFFF`), Camera (`0x14000000`, `0x16000000..0x16FFFFFF`), ADSP (`0x15000000`), and Wi-Fi DMA windows (e.g. `0x17000000`, mapped by `QSEE-MAP` in `forth/qsee.fth`).
- Execute `dsb sy` before and after `smc #0`.
- **Never unload** the `keymaster` TA (the stock bullhead kernel explicitly forbids unloading it).

---

## 2. Co-Hosted Keymaster & Gatekeeper TA

On MSM8992 (`bullhead`), **Keymaster 1.0 and Gatekeeper 1.0 are co-hosted inside the single `keymaster` TA**:
- **TA Name:** `"keymaster"` (preloaded by `aboot` from GPT partitions `keymaster` + `cmnlib`; `qseecomd` also opens it as `"keymaste"`).
- **Shared Buffer Size:** `0xA000` (**40,960 bytes / 40 KiB**), zeroed before each call.
- **Shared Auth-Token Secret:** Because both services run inside the same TA, the 69-byte `hw_auth_token_t` minted by Gatekeeper `VERIFY` (`0x1002`) is verified directly by Keymaster inside TrustZone using the TA's internal HMAC key.

---

## 3. Keymaster 1.0 TA Wire Protocol

Response begins immediately at `buf + req_len` with `rsp_len = 0xA000 - req_len`.

### 3.1 Initialization & Listener Ordering
1. Lookup/open `"keymaster"` (`0xA000` shared buffer).
2. **`KEYMASTER_GET_VERSION` (`0x200`)** — does **not** require QSEE listeners:
   - Req (4B): `[+0x00] u32 0x200`
   - Rsp: `[+0x00] s32 status`, `[+0x04] u32 api_major`, `[+0x08] u32 api_minor`, `[+0x0C] u32 ta_major`, `[+0x10] u32 ta_minor`
3. **`KEYMASTER_SET_VERSION` (`0x207`)** — does **not** require QSEE listeners:
   - Req (24B): `[+0x00] 0x207`, `[+0x04] 0x100` (KM 1.0), `[+0x08] 1`, `[+0x0C] 1`, `[+0x10] 1`, `[+0x14] 1`
   - Rsp: `[+0x00] s32 status`
4. Android's Keymaster HAL waits for `sys.listeners.registered == "true"` **only after** `GetVersion` and `SetVersion`, and **live Nexus 5X testing confirmed why**:
   - Even for `KM_TAG_NO_AUTH_REQUIRED` FDE keys (raw 1,408-byte QCOM KM1 blob; Android 8.1's `android.hardware.keymaster@3.0-impl.so` bridges via `SoftKeymasterDevice::SetHardwareDevice(keymaster1_device*)` without re-wrapping the blob), the **very first** key-blob operation (`0x109` `get_key_characteristics` or `0x10F` `begin`) triggers a read-only **`RPMB_READ` (`0x102`, 25 frames, JEDEC `req_type = 0x0004` `AUTH_DATA_READ`)** via listener `0x2000` (`r1=1, r2=0xEE02, r3=0x2000`).
   - If listener `0x2000` is **not** registered before that first key op, the TA fails the first op with `-8` and caches the failure, returning `-24` (`-0x18`) on all subsequent key ops (even if `0x2000` is registered later), while still verifying key-blob integrity (`-33` / `-0x21` on any 1-bit flip).
   - Register the strictly read-only listeners (`QSEE-LISTEN-ON` in `forth/rpmbro.fth`: `0x000B` Time, `0x2000` RPMB read-only, `0x3000` SSD read-only) **after** `KM-VERSION`/`KM-SET-VER` and **before** the first `KM-BEGIN` or `get_key_characteristics`.
   - Auth-bound keys (`KM_TAG_USER_SECURE_ID` + `KM_TAG_AUTH_TOKEN` `0x900003EA`) and key deletion (`0x10D`/`0x10E`) additionally require writable RPMB (`0x103`) and Time (`0x000B`) listeners (Track B).

### 3.2 Command Table
| `cmd_id` | Operation | Notes |
|---:|---|---|
| `0x101..0x106` | `get_supported_{algs,modes,pads,digests,import,export}` | Capability queries |
| `0x108` | `generate_key` | Hardware-bound key creation inside TZ |
| `0x109` | `get_key_characteristics` | Inspect key blob tags |
| `0x10B` / `0x10C` | `import_key` / `export_key` | EC import requires `ta_ver >= 1.2` |
| `0x10D` / `0x10E` | `delete_key` / `delete_all_keys` | Uses RPMB for invalidation state |
| `0x10F` | `begin` | Start crypto op -> returns 64-bit `op_handle` |
| `0x111` | `update` | Feed input (max `0x4000` = 16 KiB per call) |
| `0x112` | `finish` | Finalize op -> returns output / signature |
| `0x113` | `abort` | Release `op_handle` on error |
| `0x200` / `0x207` | `get_version` / `set_version` | Init handshake |

*(Note: `add_rng_entropy` is a no-op; no KM2/KM3 `upgrade_key`/`configure`/`attest_key` commands exist in this HAL. Verified Boot Root of Trust is supplied directly to TZ by `aboot` before HLOS starts.)*

### 3.3 Packed Parameter Array (12 bytes per entry)
Used by `begin`, `update`, `finish`, `generate_key`, etc.:
- `+0x00` (`u32`): `tag` (top 4 bits encode type; `0x00000000` is invalid)
- `+0x04..+0x0B` (8 bytes):
  - `ENUM` (`0x10000000`), `ENUM_REP` (`0x20000000`), `UINT` (`0x30000000`), `UINT_REP` (`0x40000000`): `u32 value` at `+0x04`, `0` at `+0x08`
  - `ULONG` (`0x50000000`), `DATE` (`0x60000000`), `ULONG_REP` (`0xA0000000`): `u64 value` at `+0x04`
  - `BOOL` (`0x70000000`): `u8 value` at `+0x04`
  - `BIGNUM` (`0x80000000`), `BYTES` (`0x90000000`): `u32 data_offset` (relative to start of param array) at `+0x04`, `u32 data_len` at `+0x08`; raw bytes appended after `count * 12`.

### 3.4 `BEGIN` / `UPDATE` / `FINISH` / `ABORT` Layouts (RSA Sign)
- **`BEGIN` (`0x10F`):**
  - Req (24B + blob + params): `[+0x00] 0x10F`, `[+0x04] purpose (2=SIGN)`, `[+0x08] blob_off (0x18)`, `[+0x0C] blob_len`, `[+0x10] params_off (0x18+blob_len)`, `[+0x14] params_cnt`.
    - For FDE RSA raw sign: 2 params = `{ 0x20000005 (DIGEST), 0 (NONE), 0 }` and `{ 0x20000006 (PADDING), 1 (NONE), 0 }`.
  - Rsp: `[+0x00] s32 status`, `[+0x08] out_params_off`, `[+0x0C] out_params_cnt`, `[+0x10] u64 op_handle`, `[+0x18] u32 alg (1=RSA, 3=EC)`.
- **`UPDATE` (`0x111`):**
  - Req (28B + input): `[+0x00] 0x111`, `[+0x04] u64 op_handle` *(unaligned)*, `[+0x0C] params_off (0)`, `[+0x10] params_cnt (0)`, `[+0x14] in_off (0x1C)`, `[+0x18] in_len (<= 0x4000)`.
  - **Caller pre-fills rsp before SMC:** `[rsp+0x08] = 0x14`, `[rsp+0x0C] = 0x9FEC - req_len`.
  - Rsp: `[+0x00] s32 status`, `[+0x08] out_off`, `[+0x0C] out_len`, `[+0x10] u32 input_consumed`.
- **`FINISH` (`0x112`):**
  - Req (28B): `[+0x00] 0x112`, `[+0x04] u64 op_handle` *(unaligned)*, `[+0x0C..+0x1B] 0, 0, 0, 0`.
  - **Caller pre-fills rsp before SMC:** `[rsp+0x08] = 0x10`, `[rsp+0x0C] = 0x9FF0 - req_len`.
  - Rsp: `[+0x00] s32 status`, `[+0x08] out_off`, `[+0x0C] out_len` (256B for RSA-2048); output bytes at `rsp + out_off`.
- **`ABORT` (`0x113`):**
  - Req (12B): `[+0x00] 0x113`, `[+0x04] u64 op_handle`. Rsp: `[+0x00] s32 status`.

---

## 4. Gatekeeper 1.0 TA Wire Protocol (Co-Hosted in `"keymaster"`)

No init/version handshake is sent. Request length is rounded up to a 64-byte boundary: `req_len = (raw_req_len + 0x40) & ~0x3F` (min `0x40`). Response starts at `buf + req_len`.

| `cmd_id` | Operation | Request Header (32B / fixed) | Response Header |
|---:|---|---|---|
| `0x1001` | `ENROLL` | `[+0x00] 0x1001`, `[+0x04] u32 uid`, `[+0x08] cur_handle_off`, `[+0x0C] cur_handle_len`, `[+0x10] cur_pw_off`, `[+0x14] cur_pw_len`, `[+0x18] desired_pw_off`, `[+0x1C] desired_pw_len`; payloads at `+0x20` | `[+0x00] s32 status`, `[+0x04] handle_off`, `[+0x08] handle_len` |
| `0x1002` | `VERIFY` | `[+0x00] 0x1002`, `[+0x04] u32 uid`, `[+0x08] u64 challenge`, `[+0x10] handle_off (0x20)`, `[+0x14] handle_len`, `[+0x18] pw_off`, `[+0x1C] pw_len`; payloads at `+0x20` | `[+0x00] s32 status`, `[+0x04] token_off`, `[+0x08] token_len` (`0x45` = 69B `hw_auth_token_t`) |
| `0x1003` | `DELETE_USER` | `[+0x00] 0x1003`, `[+0x04] u32 uid` (`req_len = 0x40`) | `[+0x00] s32 status` |
| `0x1004` | `DELETE_ALL_USERS` | `[+0x00] 0x1004` (`req_len = 0x40`) | `[+0x00] s32 status` |

**Throttling & status semantics:**
- `status == 0`: success (payload valid).
- `status > 0`: hardware-enforced retry timeout in **milliseconds** (payload ignored).
- `status < 0`: failure/mismatch.
- Failure counters and lockout timestamps are maintained inside TrustZone using the **RPMB (`0x2000`)** and **Time (`0x000B`)** listeners.
- Implemented in `forth/qsee.fth` as `GK-VERIFY ( uid chal-lo chal-hi handle hu pw pu tok-out -- st tok-len )`, verified in `test/fde.js` and live on Nexus 5X (`app_id=3`, `0x1002` returns cleanly with `smc=0 r1=0 r2=0xEE01 r3=3`).

---

## 5. QSEE Listener Services

Android's `qseecomd` registers 7 listeners in strict order (`0x2000` RPMB, `0x3000` SSD, `0x4000` Secure UI, `0x000B` Time, `0x000A` File, `0x6000` MDTP, `0x7000` GPFile), then sets `sys.listeners.registered = "true"` and preloads `"keymaste"`.

### 5.1 RPMB Listener (`ID = 0x2000`, 20 KiB shared buffer)
In-place request/response buffer (`0x5000` bytes). Required for Gatekeeper failure counters, Keymaster key invalidation, and Track B anti-rollback roots.

| `cmd_id` | Operation | Request | Response |
|---:|---|---|---|
| `0x101` | `RPMB_INIT` | `[+0] 0x101`, `[+4] version` | `v1` (20B): `{ 0x101, 1, status, rpmb_size, rel_wr_count }`; `v2` (40B): adds `dev_type=3 (eMMC)` + 16B reserved. `rpmb_size = EXT_CSD[168] << 9`, `rel_wr_count = EXT_CSD[222]`. |
| `0x102` | `RPMB_READ` | `[+0] 0x102`, `[+4] num_frames`, `[+8] req_len`, `[+C] req_off` (TZ-built 512B JEDEC frame for Read `0x0004` or GetWriteCounter `0x0002`) | `[+0] 0x102`, `[+4] status`, `[+8] num_frames*512`, `[+C] 0x10`, `[+10..]` raw 512B response frame(s) |
| `0x103` | `RPMB_WRITE` | `[+0] 0x103`, `[+4] num_frames`, `[+8] req_len`, `[+C] req_off` (TZ-built 512B frame(s) for Write `0x0003` or KeyProvision `0x0001`) | `[+0] 0x103`, `[+4] status`, `[+8] 512`, `[+C] 0x10`, `[+10..]` 512B result frame |
| `0x104` | `RPMB_PART_CFG` | `[+0] 0x104`, `[+4] version (>= 0x200)`, `[+8] dev_id` | Return `status = -1, num_partitions = 0` to use TZ default partition layout |

**Bare-metal eMMC hardware sequence for `0x102` / `0x103`:**
1. Switch partition: `CMD6` (`SWITCH`) setting `EXT_CSD[179]` (`PARTITION_CONFIG`) bits `[2:0] = 3` (RPMB), preserving bits `[7:3]`; wait for R1b busy clear.
2. **For `0x102` (Read / Get Write Counter):**
   - `CMD23` (arg = `1`) -> `CMD25` (arg = `0`, 1× 512B request frame from `buf + req_off`).
   - `CMD23` (arg = `num_frames`) -> `CMD18` (arg = `0`, `num_frames` × 512B into `buf + 0x10`).
3. **For `0x103` (Authenticated Write / Key Provision):** For each frame `i = 0 .. num_frames - 1`:
   - `CMD23` (arg = **`0x80000001`** — bit 31 = **Reliable Write**, count = `1`) -> `CMD25` (arg = `0`, frame `i`).
   - `CMD23` (arg = `1`) -> `CMD25` (arg = `0`, 512B **Result Read Request** frame: zeros with big-endian `0x0005` at bytes `510..511`).
   - `CMD23` (arg = `1`) -> `CMD18` (arg = `0`, 1× 512B result frame into `buf + 0x10`). Stop early if result byte `0x1FC == 0x80` (counter expired) or byte `0x1FD != 0`.
4. **Always restore User Data Area:** `CMD6` setting `EXT_CSD[179]` bits `[2:0] = 0` inside a `SAFELY`/`CATCH` cleanup path so User Data Area can never receive `CMD25`.

### 5.2 Time Listener (`ID = 0x000B`, 20 KiB shared buffer)
- `0x302` (`TIME_GET_UTC_SEC`): 16B rsp `{ 0, u32 tv_sec, u32 0, s32 0 }`
- `0x303` (`TIME_GET_SYSTIME`): 44B rsp `{ 0, 9×s32 utc_tm, s32 0 }`
- `0x304` (`TIME_GET_TIME_MS`): 12B rsp `{ 0, u64 utc_ms }` *(unaligned at `+4`)*
- `0x305` (`TIME_GET_HLOS_UTC`): 16B rsp `{ 0, u32 tv_sec, u32 tv_nsec, s32 0 }`
- `0x306` (`TIME_END`): 8B rsp `{ 0, s32 0 }`

### 5.3 SSD Listener (`ID = 0x3000`, 20 KiB shared buffer)
Operates on fixed 8 KiB (`0x2000`) at offset `0` of GPT partition `ssd`:
- `0x202` (`SSD_READ`): rsp (`0x200C` B) `{ 0x202, s32 status, u32 bytes_read (8192), u8 data[8192] }`
- `0x203` (`SSD_WRITE`): req (`0x2008` B) `{ 0x203, u32 reserved, u8 data[8192] }` -> rsp (12B) `{ 0x203, s32 status, u32 bytes_written }`
