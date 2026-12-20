# Two storage checks on a Nexus 5X

## Android-managed FDE

The first button checks Android's own storage policy. It requires
[ENCRYPTION_STATUS_ACTIVE](https://developer.android.com/reference/android/app/admin/DevicePolicyManager#ENCRYPTION_STATUS_ACTIVE)
for an app targeting API 35. It stops on a default-key, per-user or unknown
status and checks that the APK lives under /data/app. No new credential
prompt or test key is needed. Installing the app still changes Android storage.

This path relies on Android to encrypt the installed APK as part of /data.
The test reads the bundled synthetic GPT and ext4 image after Android startup
and checks its SHA-256 digest. The local APK and fixture contain ordinary
plaintext test data. They are not portable encrypted Android partition images.
The API cannot verify a specific cipher, on-disk byte layout or hardware provider.

Build with Node 22.2+, mke2fs and the Java/Android tools below. After the
base and fake phone builds, use the directory printed by the build script
to test the same logical image in the ARM QEMU REPL.

    node test/userdata.js --managed-fixture build/volume-probe.XXXXXX/assets/mock.img

## Independent Keystore AES-GCM check

The experiment asks whether **a new Android Keystore key** can encrypt a
4096-byte record with the device's existing secure lock screen as the
authorization policy. The probe does not open any existing volume. It
does not establish compatibility with an Android disk image.

## Where the design runs

| Environment | Credential owner | Block processing |
| --- | --- | --- |
| Installed Android 8.1 FDE | Android startup services | Android kernel block mapping |
| New Android-hosted Forth volume | Android secure lock screen and Keystore | A trusted app calls Keystore for each record and returns bytes to Forth |
| Current standalone Forth prototype | No supported hardware PIN provider | Forth AES-GCM with a disposable QEMU test key |

[AOSP FDE](https://source.android.com/docs/security/features/encryption/full-disk)
documents AES-128-CBC with ESSIV and SHA-256. That is the platform reference
design. The installed kernel's exact runtime selection was not measured.
The new volume uses [AES-128-GCM](https://csrc.nist.gov/pubs/sp/800/38/d/final)
to authenticate each record before releasing bytes. The AES key size matches.
The mode and on-disk layout differ. An exact Android format requirement
would rule out this design.

## Feasibility check

Build locally with JDK 17, Android platform 35 and build tools 35.0.1.

    bash test/android-volume/build.sh

The script runs a host-only Java test, builds a local test APK for API 27+
and verifies its signature. It uses a disposable signing identity in a
private build directory. It never contacts a phone. A host pass checks
the AES-GCM round trip only.

Running the Keystore test is a separate, **state-changing** experiment. Installation
and temporary key creation write to Android storage. Opening the app
does nothing until the user presses the confirmation button. Use a test
device only. Cancel the Android prompt if uncertain. The OS controls
credential attempts and a wrong entry may count. The app never receives
a PIN or submits a credential. It issues no automatic retry.

1. Android handles confirmation through the API 27
   [KeyguardManager](https://developer.android.com/reference/android/app/KeyguardManager#createConfirmDeviceCredentialIntent(java.lang.CharSequence,%20java.lang.CharSequence))
   dialog. The app stops on cancellation, missing support or activity recreation.
2. After success, create a fresh AES key under a unique app alias, with a
   [30-second authentication window](https://developer.android.com/reference/android/security/keystore/KeyGenParameterSpec.Builder#setUserAuthenticationValidityDurationSeconds(int)).
   This window is a prototype choice. Prior recent lock-screen authentication
   may qualify. Success does not prove a new PIN entry or PIN-only policy.
3. Require [KeyInfo](https://developer.android.com/reference/android/security/keystore/KeyInfo)
   to report both hardware key storage and hardware enforcement of the
   authentication requirement. Require the requested duration and no on-body
   extension. If any check fails, stop without a software fallback.
4. Encrypt and open one synthetic record using the opaque key reference.
   Android chooses the IV. Compare all bytes. The app requests alias deletion
   in a finally block and checks absence. A process kill can prevent cleanup.
   Uninstall the test app to clear remaining app state.

A pass is device-reported evidence for one key under Android. It is not
independent attestation, a performance benchmark, proof of timeout enforcement
or proof that another OS can access the key. The current APK is a probe only.

## Forth data path for a future host

Keep Android running for this design. The app owns the volume, key alias and
record I/O. Forth receives only a session-scoped read function and a length
through the [volume client](../../AUTH-SPEC.md). Do not pass the app
key into ED-OPEN. That word expects raw bytes for the independent synthetic
format. A Keystore-backed reader must replace ED-READ at the drive boundary.

For the first read-only snapshot, use a new key per volume, a trusted volume
descriptor binding its identity and length to that alias, and store the
provider-generated 12-byte IV, 4096 ciphertext bytes and 16-byte tag per
record. This adds 28 bytes per 4096 bytes (about 0.68%). The single-record
probe authenticates a format identifier, record count, index and block size.
A complete volume implementation also needs authenticated metadata, IV
uniqueness management, key lifecycle and recovery policy. Do not ship the
fixed test layout as a writable filesystem.

On authentication expiry, screen lock, host loss, I/O error, or tag failure,
close the grant, invalidate caches and discard partial output. A 30-second
policy applies at operation initialization. The app must independently stop
serving the session. No automatic credential prompt on a read error.
Measure per-record latency before choosing a production record size.

For standalone Forth, the same physical CPU can accelerate AES independently
of the credential service. Android's public Keystore API requires a running
Android stack. No supported standalone service with equivalent user
authentication has been established for this board. Keep standalone grants
closed until a trusted provider exists.
