# Standalone Forth read-only volume client

**Default outcome — Unavailable.** The client requires a trusted, publicly documented interface that explicitly provides authorized read-only access to the requested volume in the standalone environment. None of the Android interfaces cited here provides that capability. This specification assumes no backend.

## Android boundary

Android manages protected storage during startup. Legacy [full-disk encryption](https://source.android.com/docs/security/features/encryption/full-disk) involves a system-managed data mount. With [file-based encryption](https://source.android.com/docs/security/features/encryption/file-based), device-encrypted storage can be available before the user unlocks credential-encrypted storage. A mounted filesystem alone therefore says nothing about access to a particular protected file.

[KeyguardManager](https://developer.android.com/reference/android/app/KeyguardManager) can report successful credential confirmation to a running Android app. [Android Keystore](https://developer.android.com/privacy-and-security/keystore) supports authorized key operations. Neither result grants a standalone client a readable volume or performs startup authentication on its behalf.

## Client behavior

- **Closed** is the initial state. On explicit user request, check capability first. If the interface is absent, untrusted, undocumented, limited to confirmation or limited to key operations, return **Unavailable** and stay closed. Never prompt for a PIN. Any supported provider must own its authentication interaction.
- **Pending** permits one request. Enter **Reading** only on verified read-only access for the current request, session and volume. Ignore stale or duplicate responses. Reject malformed, mismatched or writable access.
- **Reading** permits bounded reads and close only. On cancellation, denial, invalid result, timeout, loss of access, read error or close, discard active access and return to **Closed**. Never retry automatically.

## Isolated acceptance tests

Use only synthetic events and an in-memory byte array. Keep mocks out of production. No device, real storage or credentials are needed.

1. Simulate absent, untrusted, confirmation-only and key-operation-only interfaces. Expect **Unavailable**, zero prompts and zero reads.
2. Cancel a pending request, start another and deliver the old success. Expect no access. Supply malformed, wrong-volume and writable results in separate trials. Expect **Closed** without retries.
3. Supply a valid synthetic read-only result. Verify exact bytes for an in-range read, refusal of writes and out-of-range reads, and no further access after close or simulated revocation.

## Implementation notes

The Android 8.1 r18 caller contracts for [Gatekeeper 1.0](https://android.googlesource.com/platform/hardware/interfaces/+/refs/tags/android-8.1.0_r18/gatekeeper/1.0/IGatekeeper.hal)
and [Keymaster 3.0](https://android.googlesource.com/platform/hardware/interfaces/+/refs/tags/android-8.1.0_r18/keymaster/3.0/IKeymasterDevice.hal)
expose no read-only volume grant. The state machine here is a proposed
Forth interface. It does not describe a discovered vendor protocol.

The experimental `forth/volgrant.fth` implements the client. The public
`VG-REQUEST` returns zero because no provider is installed. An eventual
trusted adapter owns the session identifier, validation, resource release,
timeouts and revocation signals. It must call `VG-CLOSE` on termination.
The client is cooperative code in a shared address space. It provides no
isolation from other Forth words or the REPL. A close stops further reads
through the client without erasing data already returned.

Run `node test/userdata.js --encrypted` after the [test build](USERDATA.md).
The ARM QEMU REPL exercises the mock in `test/grant.fth` and
passes the independently encrypted fixture through the client to the real
filesystem reader. Authentication failure closes the test grant. A new
explicit synthetic grant is required before a subsequent read.
