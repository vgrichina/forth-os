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
