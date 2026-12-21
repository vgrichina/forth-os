# Read-only encrypted volumes

Create a volume from a sector-aligned disk image. For use with the phone file
reader, supply a GPT disk with supported ext4 partitions.

```sh
node tools/essdisk.js disk.img volume.bin volume.key
```

The creator generates a fresh 32-byte binary key and creates both files with
owner-only permissions. Existing files are never overwritten. Keep the key
separate from the volume and out of the boot image. The input stays plaintext.
The creator buffers both images in memory.

## Reading in Forth

Load `web/crypto.fth` after the phone storage words, then `forth/essdisk.fth`.
Provide the immutable volume bytes in RAM and the key in a separate buffer.
With the image address, byte count and key address on the stack, run
`' MY-READER EV-WITH`. The execution token must consume and return nothing.
It can use the normal GPT/ext4 file words. EV-WITH restores DRIVE, resets the
partition cache and clears its schedule on return or THROW. The caller owns
and must wipe the input key and any plaintext it keeps.

For direct reads, use `EV-OPEN ( image bytes key -- )`,
`EV-READ ( sector dst bytes -- )` and `EV-CLOSE ( -- )`. Keep the destination
separate from the image. One volume and one caller at a time. Errors are
-740 for invalid size, -741 for failed authentication and -742 for a closed
volume or out-of-range read.

## Format v1

The payload is a nonempty sequence of 512-byte AES-128-CBC sectors without
padding, followed by a 32-byte HMAC-SHA256 over the complete ciphertext.
The total size must be less than 2,147,483,647 bytes. Derive two values with
HMAC-SHA256 keyed by the volume key over the ASCII strings
`forth-volume-v1/aes` and `forth-volume-v1/mac`. Use the first 16 bytes of the
first value as the AES key and the entire second value as the MAC key.
ESSIV encrypts the zero-based little-endian 64-bit sector index followed by
eight zero bytes under AES-256 with SHA-256 of the AES key.

Authentication scans the entire image once at open. Changes after open and
rollback to an older image are outside this format's protection. To update
the contents, create a new volume with a fresh key.

Run `phone/build.sh fake` after the base build, then `TCG=1 node test/essdisk.js`
with Node 22+ and mke2fs on PATH for the ARM QEMU integration test.

## Writable raw external volumes

For a dedicated disk or partition you control, use the raw format with a
separate 16-byte random key. This follows the payload layout of Android 8.1
[`cryptfs_setup_ext_volume`](https://android.googlesource.com/platform/system/vold/+/android-8.1.0_r1/cryptfs.cpp#1706).
The payload has exactly the input length. Each sector uses the ESSIV rule
above with the supplied AES key directly. Sector numbering starts at zero
within the extent. There is no header, footer, HMAC or key derivation.

**Raw mode cannot detect wrong keys or corruption.** A write with a wrong
key will damage data. Keep a backup and use a dedicated, unmounted image.
The authenticated EV reader and raw EB reader use different formats.
Neither one implements Android startup authentication, internal userdata
metadata, or the Android service that provisions external storage keys.

```sh
node tools/essblock.js plain.img volume.raw volume.key
```

The creator streams a regular file to a new image. It generates a fresh key
for each image. Keep the key file separate and private. For random access
from Node, use the following API. Writes require explicit opt-in, whole
sectors and a Buffer. The host calls fsync after each write. Multi-sector
writes are not atomic.

```js
const volume = require('./tools/essblock.js').open('volume.raw', 'volume.key', true);
try {
  const bytes = volume.read(0, 2); // first two 512-byte sectors
  // After editing bytes, call volume.write(0, bytes) to persist them.
} finally {
  volume.close();
}
```

### Forth block interface

Load `forth/essblock.fth` after the generic crypto library. Use one caller
and one open volume. The caller wipes its own input key and plaintext.

| Word | Stack inputs | Behavior |
|---|---|---|
| EB-OPEN | sectors key16 get-xt put-xt | Open with a 16-byte key address. A zero put-xt selects read-only mode. |
| EB-READ | sector dst bytes | Read from a sector boundary with an optional partial last sector. |
| EB-WRITE | sector src bytes | Write whole sectors without changing the source. |
| EB-CLOSE | | Invalidate callbacks and wipe the expanded key and scratch block. |

Each backend word takes `( relative-sector buffer -- )` and transfers exactly
512 bytes or throws. Backend exceptions close the volume. Errors -750,
-751, -752 and -753 indicate invalid configuration, invalid range, disabled
writes and partial writes respectively. The sector count is an unsigned
32-bit cell. Each request has a nonnegative signed byte count.

On PC, load `forth/esside.fth` after the IDE driver, `sys/write.fth` and
`essblock.fth`. Use `EB-IDE ( first sectors key16 writable? -- )` to open
an extent on the primary master. The caller must check actual disk capacity
and ownership of the extent. The adapter checks the 28-bit ATA address limit.
The phone eMMC driver stays read-only. Block writes do not add ext4 file
editing support.

### Verification

Run these commands from the repository root after the base build and
`phone/build.sh fake`. All writes target generated fixtures.

```sh
node test/essblock.js
node test/esside.js
TCG=1 node test/essdisk.js --raw
TCG=1 node test/essdisk.js
```

The raw tests compare against the SHA-256 digest of ciphertext produced by
Linux 6.12.123 dm-crypt in QEMU using aes-cbc-essiv:sha256, a zero 128-bit
test key, IV offset zero and four consecutive all-zero sectors. The IDE
test boots twice and checks both neighboring sectors. The ARM test also
reads a synthetic GPT/ext4 image using a fresh random key.

## GPT disk with one encrypted ext4 partition

Use a standalone ext4 filesystem image as input. The creator generates a new
disk image and a separate 16-byte key named after the expansion partition GUID.

```sh
node tools/essgpt.js ext4.img disk.img private-keys
```

Keep the printed PARTUUID with the trusted configuration for the volume.
The key file is `private-keys/<lowercase-guid>.key`. Never put the key
directory on the disk. The input remains plaintext.

The image contains a protective MBR, primary and backup GPTs, a zero-filled
16 MiB `android_meta` partition and an `android_expand` partition containing
the raw encrypted filesystem. Its ESSIV numbering starts at zero at the
beginning of the expansion partition. The type GUIDs follow
[Android vold](https://android.googlesource.com/platform/system/vold/+/master/model/Disk.cpp).
The key directory belongs to this tool. Android does not automatically
register its contents or adopt the image.

### Reading by ID

Load `forth/essgpt.fth` after the phone storage words, `web/crypto.fth`
and `forth/essblock.fth`. Set DRIVE to the disk reader and call GPT-LOAD
with the disk's sector count. Use the following words with trusted images.

- `EG-META?` and `EG-EXPAND?` take a valid GPT entry address and check its
  partition type, independent of its label.
- `EG-BY-ID ( guid u provider body -- )` selects a partition by its 36-character
  GUID without the PARTUUID= prefix. `EG-WITH ( slot provider body -- )`
  uses a zero-based GPT slot.
- The provider is a Forth execution token with stack effect
  `( guid u dst -- ok? )`. Match the lowercase GUID against trusted keys.
  Copy exactly 16 bytes into dst on success. Return false for an unknown ID.
  The application supplies this provider and owns any source key buffers.
- The body is a stack-neutral execution token. It can use FILE-SIZE,
  LOAD-FILE and FILES with label, PARTUUID= or UUID= paths. Only reads inside
  the selected span are decrypted. The original drive is restored and the
  working key cleared on normal return or THROW.

A missing or unsuitable partition throws -760, unavailable key -761,
invalid ext superblock geometry or magic -762, and a busy reader -763.
The superblock check can catch mistakes. It cannot authenticate the key,
GPT or contents. Only one raw volume can be open at a time.

Run `node test/gpt.js --encrypted` for the synthetic disk and key-provider
example. It uses the Node Forth runtime, Node 22+ and mke2fs.
