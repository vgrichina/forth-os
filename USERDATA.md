# Nexus 5X read-only storage discovery

## Findings at a glance

**The tested Nexus 5X requires a PIN at startup and uses Android block
encryption.** Android mounted the real filesystem after the owner entered the
PIN. Standalone Forth has read exported files and a separately encrypted
test disk. It has never mounted this phone's encrypted Android volume.

| Question | Result | Evidence |
| --- | --- | --- |
| Does the phone require startup authentication? | Yes | Startup prompt, boot completion and Android encryption settings |
| Can the Forth reader handle the observed block size? | Yes, for the tested feature set | Clean 4 KiB ext4 fixture in ARM QEMU |
| Did actual files survive the round trip? | All 34,887 bytes matched | Three exported files on a synthetic plaintext disk in QEMU and on the physical Nexus |
| Does the independent encrypted reader work? | Yes, in QEMU | 9,001 bytes matched and four negative cases were rejected |
| Did physical touch entry work? | Yes, with a public demo code | Mismatch and match both cleared input. Neither invoked Android |
| Can bare-metal Forth use the Android startup credential? | Unresolved | No supported standalone volume provider identified in the reviewed interfaces |
| Can this handset enforce a new Keystore policy in hardware? | Untested | The Android test APK built and passed host checks. It was never installed |

See the [startup sequence](#startup-pin-and-storage-on-bullhead), the
[read-only client specification](AUTH-SPEC.md) and the
[Android test design](test/android-volume/README.md). Paths and commands
for the experimental tools refer to the investigation workspace. This
documentation commit does not include the prototype sources or binaries.

### Safety and scope

The phone tests booted Forth images into RAM. No partitions were flashed,
erased or reformatted. The Android boot mounted the filesystem read-write
as usual. No automated PIN attempts were made and no device keys were
extracted. The private file samples and the local images containing them
were removed after testing. A reboot loses unsaved Forth RAM state.

### Format compatibility

Android's [reference full-disk encryption design](https://source.android.com/docs/security/features/encryption/full-disk)
documents AES-128-CBC with ESSIV and SHA-256. The system properties confirmed
block encryption but did not identify the exact cipher or provider on this
installation. The independent AES-128-GCM prototype stores a tag after each
block. It cannot read an Android FDE image. A shared AES key size and a
working ext4 reader do not establish binary compatibility.

The Android-managed test checks policy and reads a packaged logical disk
through Android. It does not read raw encrypted sectors. The host verified
the digest of all 16,448 logical sectors and rejected a changed copy.
The same packaged image passed the Forth reader test in QEMU. A separate
Java AES-GCM round trip matched 4,096 bytes on the Mac. Neither host result
establishes hardware enforcement on the Nexus.

## What we observed

The live Forth OS probe in `phone/userdata.fth` found an
Android full-disk encryption (FDE) signature in metadata and no ext signature at
the expected userdata superblock location. This is consistent with FDE.
It does not establish which credential Android uses at boot, whether the
metadata is current, or whether the filesystem is healthy.

The subsequent normal Android boot prompted for a PIN before startup continued.
After startup, authorized ADB reported `sys.boot_completed=1`,
`ro.crypto.state=encrypted`, `ro.crypto.type=block` and the global setting
`require_password_to_decrypt=1`. These confirm PIN-protected full-disk
encryption on this installation. The Android 8.1.0 build fingerprint matched
the vendor backup. The PIN was entered on the phone. These ADB queries
read settings without submitting credentials.

Run the offline inventory with Node and 7-Zip from the repository root.

    node tools/auth-inventory.js ../nexus5x-backup

The tool reads partitions.txt and vendor.img. It lists paths and reads the
vendor build properties and manifest in memory. It needs no USB connection.
The December 19 backup showed the following.

| Evidence | Observed |
| --- | --- |
| GPT labels | tz, cmnlib, keymaster, their backups, and keystore |
| Vendor build | bullhead Android 8.1.0 OPM1.171019.022.A1 userdebug/dev-keys |
| Android HAL libraries | Keymaster 3.0 and Gatekeeper 1.0, 32-bit and 64-bit |
| Vendor components | MSM8992 gatekeeper and keystore modules, qseecomd and libQSEEComAPI |
| Vendor manifest | Neither HAL named in this file |

An empty vendorManifest array means no matching names in that file. A null
value means no manifest was available. The vendor image alone cannot establish
which services Android starts or which operations the secure firmware permits.

## Live Android assessment

After the owner unlocked Android, the authorized ADB shell reported the following.

| Read-only source | Result |
| --- | --- |
| `/proc/mounts` and `stat -f /data` | Android mounted /data on /dev/block/dm-2 as ext4, read-write, 4096-byte blocks |
| `/proc/fs/ext4/dm-2/options` | Ordered journaling, barriers, delayed allocation, user extended attributes |
| `lshal` | android.hardware.gatekeeper@1.0::IGatekeeper/default and android.hardware.keymaster@3.0::IKeymasterDevice/default |
| `service list` and `ps -A` | Gatekeeper, Keystore and storage manager services, gatekeeperd, keystore, vold, storaged and qseecomd processes |

The device-mapper number belongs to this boot. The shell could not read the
block device's superblock. Mount options do not identify every on-disk feature.
No permission changes, remounts or credential checks were performed.

The HALs above are Android interfaces. Their presence confirms the installed
Android stack can use them. The inventory does not establish a standalone
interface for Forth OS or show which services handled the startup PIN.

## Reader compatibility

[ext4.fth](forth/ext4.fth) handles 4 KiB blocks and extent-backed files.
It uses 32-bit block numbers and the low 32 bits of file sizes. Its feature
mask accepts file types, recovery, extents, 64-bit descriptors and flex_bg.
It does not handle all high fields of a 64-bit filesystem or verify metadata
checksums. The [ext4 superblock specification](https://www.kernel.org/doc/html/latest/filesystems/ext4/super.html)
defines the recovery bit as requiring journal recovery. The reader accepts
that bit without replay. Only use clean synthetic images for these tests.

Run after the base build with Node 22.2+ and the Android SDK's mke2fs on PATH.

    bash phone/build.sh fake
    TCG=1 node test/userdata.js --ext4

The test creates an 8 MiB ext4 filesystem in a fresh build directory. It uses
4096-byte blocks and a journal. The 256-byte inodes, clean journal, extent
layout, file types and lack of 64-bit descriptors and metadata checksums are
fixture choices. The tested incompatibility mask was 0x42. A synthetic primary
GPT and a RAM-backed drive exercise the original partition and file readers
before loading the other mocks. QEMU verified a nested 9001-byte file byte
for byte, rejected a short destination and reported a missing path. This test
does not exercise decryption or read any Android files.

## Independent encrypted disk test

Run `node test/userdata.js --encrypted` after the same base and fake phone
builds. The fixture generator in `test/encdisk.js` uses Node AES-128-GCM and
a random disposable key per immutable image. Each 4096-byte block including
the GPT has a 16-byte authentication tag. The nonce encodes the block index
and authenticated data records the block count. Never reuse a key for another
image or for rewriting a block.

Only the encrypted disk enters the QEMU RAM disk. The harness supplies the
temporary key through emulator memory. The host build directory retains the
synthetic source data. The read adapter in `forth/encdisk.fth` authenticates
each block before copying its bytes. Discard the entire output on any error,
since earlier authenticated blocks in the same request may have been copied.
This single-caller prototype provides no key provisioning or PIN handling.

The ARM QEMU test verified all 9001 bytes through the existing GPT and ext4
reader. It rejected a wrong key, changed ciphertext, a damaged tag and a
corrupted ext4 superblock. No Android data or phone keys were used.

## Startup PIN and storage on bullhead

The owner saw a PIN prompt before Android finished starting. The diagram
shows the public Android 8.1 architecture for that case. The TEE interaction
is a documented design role, not an observed call trace from this handset.
The PIN prompt and the later lock screen are separate events.

```mermaid
sequenceDiagram
    actor Owner
    participant UI as Android startup UI
    participant OS as Android storage services
    participant TEE as Trusted hardware
    participant Kernel as Linux block layer and ext4
    participant Flash as eMMC
    OS->>UI: Start minimal Android while real /data is unavailable
    Owner->>UI: Enter startup PIN locally
    UI->>OS: Request volume unlock through privileged Android service
    opt Hardware-backed protection in the Android FDE design
        OS->>TEE: Request hardware-backed cryptographic operation
        TEE-->>OS: Operation result
    end
    alt Unlock fails
        OS-->>UI: Report failure under Android policy
    else Unlock succeeds
        OS->>Kernel: Activate protected block mapping and mount /data
        Kernel-->>OS: Filesystem available
        OS-->>UI: Continue normal startup
        Note over OS,Flash: Later file reads are independent of PIN entry
        OS->>Kernel: Read an authorized file
        Kernel->>Flash: Request stored blocks
        Flash-->>Kernel: Return data through storage path
        Kernel-->>OS: Return file bytes to authorized caller
    end
```

The [Android FDE design](https://source.android.com/docs/security/features/encryption/full-disk)
places the startup UI in a minimal framework with temporary storage.
The normal-world UI handles the credential. Do not assume the keypad has a
direct connection to a trusted processor or that firmware checks the PIN
itself. Hardware assistance during unlock and inline encryption during
subsequent disk I/O are separate capabilities. The latter is optional in
this diagram. Neither Gatekeeper nor a specific trusted application is
identified here as the startup PIN verifier.

### Evidence from the published kernel and vendor binaries

* Google's [r18 kernel image](https://android.googlesource.com/device/lge/bullhead-kernel/+/refs/tags/android-8.1.0_r18/)
  reports Linux 3.10.73-g9a1b43ed0b83. It has six appended device trees.
  All six describe the eMMC controller at f9824900. No explicit ICE binding
  was identified. This comparison image is not a dump of the phone's kernel.
* The matching [kernel defaults](https://android.googlesource.com/kernel/msm/+/9a1b43ed0b83/arch/arm64/configs/bullhead_defconfig)
  select DM_CRYPT, DM_REQ_CRYPT and CRYPTO_DEV_QCOM_ICE. The
  [driver description](https://android.googlesource.com/kernel/msm/+/9a1b43ed0b83/drivers/crypto/Kconfig)
  describes storage acceleration. No explicit ICE connection was found in
  the [eMMC host driver](https://android.googlesource.com/kernel/msm/+/9a1b43ed0b83/drivers/mmc/host/sdhci-msm.c).
  Build defaults alone cannot establish which path handled a live I/O request.
* Run `python3 tools/bullhead-crypto.py Image.gz-dtb` on the public r18
  kernel with dtc installed. All six qcrypto nodes request software AES
  for CBC/ECB/CTR, XTS and CCM. The [QCE driver](https://android.googlesource.com/kernel/msm/+/9a1b43ed0b83/drivers/crypto/msm/qce50.c#5169)
  reads these flags. The [qcrypto registration code](https://android.googlesource.com/kernel/msm/+/9a1b43ed0b83/drivers/crypto/msm/qcrypto.c#4598)
  then prefixes the Qualcomm algorithm names. This favors CPU implementations
  for generic AES requests, including [ARM AES instructions](https://android.googlesource.com/kernel/msm/+/9a1b43ed0b83/arch/arm64/crypto/aes-glue.c#22)
  where available. A specifically selected accelerator is still possible.
  These flags say nothing about startup credential verification.
* The vendor backup's qseecomd ELF dependency list includes libQSEEComAPI.so.
  This establishes a library dependency only. No credential trace or private
  firmware protocol was obtained. The live /data mount was on dm-2, which
  does not identify the cryptographic implementation behind the mapping.

**Design consequence.** Keep the authenticated volume provider separate
from the read-only filesystem. The filesystem should receive bounded reads
and explicit failures. It needs neither a PIN nor a credential retry loop.
For the stock Android volume, the verified provider is running Android
with user-authorized file access. A standalone Forth provider for that
volume remains unverified.

## Shared file comparison

The sample run used three files copied twice via authorized ADB after normal
Android startup. Both exports agreed. The files were renamed for the fixture.
The Forth reader verified 10,048, 11,136 and 13,703 bytes in ARM QEMU and on
the Nexus 5X using the same test kernel and RAM disk. Both detected a changed
byte in a scratch copy. The comparison uses exact bytes because SAME? ignores
ASCII case. This verifies exported content on a synthetic filesystem. It
does not access the phone's encrypted partition from Forth OS.

To repeat in QEMU after the base build and `bash phone/build.sh fake`, use
three nonempty local files of at most 65,536 bytes each.

    node test/userdata.js --samples path1 path2 path3

The printed private build directory includes the reference files, an ext4
image, and a bootable test bundle containing those files in plaintext. Keep
it local and remove it once testing is complete. The test suite itself never
calls ADB or fastboot. The physical run used a temporary RAM boot and the
same INCLUDE and test commands as QEMU.

## Compatibility and persistent state

Android 8 exposes [Keymaster 3 through HIDL](https://source.android.com/docs/security/features/keystore).
The ARM port has secure monitor calls for other devices in forth/adsp.fth,
forth/gpu.fth, forth/pcie.fth and forth/smp.fth. No compatible Android HAL
client or documented independent Forth OS authentication interface was found
in the port. The library version alone does not identify the trusted firmware version.

[Gatekeeper](https://source.android.com/docs/security/features/authentication/gatekeeper)
requires a failure counter write before verification, even on a successful
attempt. A read-only eMMC driver cannot guarantee that secure firmware leaves
its state unchanged. Keep verification and enrollment disabled for this stage.

[Android FDE](https://source.android.com/docs/security/features/encryption/full-disk)
and screen unlock are distinct. The inventory does not show that this phone
uses Gatekeeper for disk unlock. No state-preserving PIN check was established.

### Android 8.1 source comparison

The observed fingerprint is for bullhead and ends in userdebug/dev-keys.
Google's [build table](https://source.android.com/docs/setup/reference/build-numbers)
lists OPM1.171019.022.A1 under Pixel C (android-8.1.0_r16) and OPM5.171019.017
under Nexus 5X and 6P (android-8.1.0_r18). Both are March 2018 releases.
All seven files below matched byte for byte between those tags. This comparison
does not establish an exact source match to the installed binaries.

* The [bullhead mount configuration](https://android.googlesource.com/device/lge/bullhead/+/refs/tags/android-8.1.0_r18/fstab.bullhead#8)
  allows either file or block encryption. The running system reported block.
* The [startup screen](https://android.googlesource.com/platform/packages/apps/Settings/+/refs/tags/android-8.1.0_r18/src/com/android/settings/CryptKeeper.java#185)
  delegates to Android's [internal storage service](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-8.1.0_r18/core/java/android/os/storage/IStorageManager.aidl#35).
  The [service](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-8.1.0_r18/services/core/java/com/android/server/StorageManagerService.java#2624)
  enforces CRYPT_KEEPER. The [platform manifest](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-8.1.0_r18/core/res/AndroidManifest.xml#3165)
  restricts that permission to signature or privileged callers.
* [KeyguardManager](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-8.1.0_r18/core/java/android/app/KeyguardManager.java#120)
  can request system credential confirmation after startup. A successful
  activity result does not grant filesystem permissions.
  [UserManager](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-8.1.0_r18/core/java/android/os/UserManager.java#1183)
  describes user storage availability. Its unlocked flag cannot prove a fresh PIN entry.

For an Android-hosted Forth runtime, request a document with the
[system picker](https://developer.android.com/training/data-storage/shared/documents-files)
and open its URI read-only. Keep imported data out of the browser's persistent
virtual disk in web-os/disk.fth unless the user explicitly chooses to save it.

### Can the demo authenticate the Android volume?

Android 8.1 [full-disk encryption](https://source.android.com/docs/security/features/encryption/full-disk)
uses the kernel's dm-crypt block layer. Trusted firmware assistance with key
protection does not imply a standalone firmware disk reader. Android added
[hardware-wrapped storage keys](https://source.android.com/docs/security/features/encryption/hw-wrapped-keys)
in Android 11 on supported hardware. That later feature cannot be assumed
for bullhead. The authorized route that keeps all Android keys out of Forth
is for Android to handle startup and provide selected file contents.

The published [Gatekeeper 1.0 interface](https://android.googlesource.com/platform/hardware/interfaces/%2B/master/gatekeeper/1.0/IGatekeeper.hal)
describes an authentication token on successful verification. The
[Keymaster 3.0 interface](https://android.googlesource.com/platform/hardware/interfaces/%2B/master/keymaster/3.0/IKeymasterDevice.hal)
describes key management and cryptographic operations. Neither interface
defines a call that accepts a PIN and supplies a mounted Android volume to
another operating system. These are interface specifications. They do not
document the private implementation on this handset.

For this installation the verified route is Android's startup prompt, followed
by authorized export of selected files while Android has the volume mounted.
The temporary Forth boot starts a separate OS session. It cannot use Android's
live mount. Keep the demo on synthetic input and never pass a device PIN
through the USB console.

## Offline keypad demo

Open pindemo.fth in the phone commander on an image built with phone/build.sh.
Use only the displayed sample 8026. This is a UI exercise with a public test
value. Never enter a real credential. A match grants no access.

Tap four digits, then Check. Delete removes one digit. Cancel or Esc exits.
After 30 seconds of inactivity or one completed check, the session ends.
The demo clears its four-byte buffer on exit and on caught input errors.
It has no hardware authentication backend, fallback or automatic retries.
It does not provide secure input isolation from other programs.

Run the ARM QEMU tests from the repository root after the normal base build.

    bash phone/build.sh fake
    TCG=1 node test/userdata.js

The test fixtures replace partition reads and touch input in the emulator.
The simulated read failure is intentional. The keypad tests exercise the
sample, mismatch, extra digits, repeated submissions, invalid taps, deletion,
cancellation, timer wraparound, input errors and console restoration.
