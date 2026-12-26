# Processes, threads and the browser on ARM64

**Status** — Design proposal for the phone. The implementation baseline is
`a67edde`. Sections 1 through 8 specify the target. Section 9 gives the order
in which to build it. Unix supplies the process, descriptor, pipe and wait
semantics. The first release uses a native Forth interface. POSIX binary
compatibility, arbitrary fork of a live threaded process and ELF loading are
outside that release.

## Baseline

| Mechanism | What runs today | Source |
|---|---|---|
| Tasks | Cooperative turns at PAUSE, shared memory, separate stacks and interpreter state | [tasks.fth](forth/tasks.fth) |
| Phone wordlists | Each task inherits a copy of the search order. The main task owns compilation. | [wordlist.fth](forth/wordlist.fth) |
| Other cores | Restricted compute jobs with shared memory | [cores.fth](forth/cores.fth) |
| Isolated pages | An EL1 host enters an EL0 Forth instance on core 0 for a bounded turn. Each instance has its own page table. | [inside.fth](forth/inside.fth), [ISOLATION.md](ISOLATION.md) |
| Browser | The viewer sends input and requests pixels through ports. Page work can delay both responses. | [pageinside.fth](web/pageinside.fth), [boxview.fth](web/boxview.fth) |

The first milestone is a renderer that can keep running while the viewer
accepts touch, shows the last completed frame and handles Back. A radio
playing in another process should continue through a renderer crash.

### Running the stage 1 prototype

[process.fth](forth/process.fth) and [procfd.fth](forth/procfd.fth) run in
the trusted core 0 supervisor on ARM64. They own fresh copies of the Forth
mould. Browser boxes keep their existing owner. The process table has 16
records including zombies, plus an implicit init with PID 1. Live children
also need one of eight box slots shared with the mould and existing users.
PIDs increase until exhausted. The supervisor has 16 generation-tagged
descriptors. This first table belongs to the supervisor. Guest descriptor
tables, a syscall ABI, code sealing and renderer migration remain future work.

At the supervisor prompt, run each line in order. The two dots after
P-WAIT print status 2A and reason 1 in hexadecimal.

    HEX VARIABLE CHILD-PID VARIABLE CHILD-FD
    S" 2A 0 0 ASK" 1 PROC-SPAWN CHILD-FD ! CHILD-PID !
    .PROCESSES
    100 CHILD-PID @ P-STEP .
    CHILD-FD @ P-WAIT SWAP . .
    CHILD-FD @ PF-CLOSE .

| Word | Current behavior |
|---|---|
| PROC-SPAWN ( addr len parent -- pid fd ) | Submit a Forth message to a fresh box. Failure returns two zeros. |
| P-STEP ( ms pid -- state ) | Run one bounded turn. Returns -1 for invalid, 0 for ready, 1 for waiting and 2 for zombie. |
| P-SEND ( addr len pid -- flag ) | Deliver another message to a waiting child. |
| P-LIMIT ( ms pid -- flag ) | Set a cumulative execution limit for a message. Zero removes the limit. Time between turns is excluded. |
| P-TURN ( -- pid ) | Run one ready child for up to 2 ms in round-robin order. Zero means none ready. |
| P-START ( -- task ) and P-STOP ( -- ) | Start or stop the optional cooperative driver. It exits when no children are ready. Start it again after sending more work. |
| PF-DUP ( fd rights -- copy ) | Restrict rights to any subset of observe 1, wait 2 and terminate 4. Zero indicates failure. |
| PF-STATUS ( fd -- status reason ) | Observe without reaping. The descriptor retains terminal status after a wait. |
| P-KILL ( fd -- flag ) | Terminate a live child. Its children pass to init. |
| P-WAIT ( fd -- status reason ) | Nonblocking. Reap a zombie once. Reasons are -1 invalid, 0 live, 1 exit, 2 fault, 3 limit and 4 killed. |
| P-WAIT-ANY ( parent -- pid status reason ) | Reap one exited child or return three zeros. |
| PF-CLOSE ( fd -- flag ) | Drop a reference. A child can outlive its last descriptor. |

Use `node test/isolate.js lifecycle` after building both emulator images.
For the physical phone with this kernel already running, reserve the USB
prompt with `node tools/phone.js lock WEB`, run
`PHONE=WEB node test/isolate.js lifecycle device`, then release it with
`node tools/phone.js unlock WEB`. The test requires empty process and
descriptor tables. It leaves helper words in the prompt dictionary.

## 1. Ownership and privilege

```text
 EL0     init ---- shell / REPL       browser UI ---- renderer A
            |                              |    +---- renderer B
            +---- radio                    |              |
            +---- audio mixer              |          web worker
            +---- network service <--------+
            +---- filesystem               |
            +---- compositor <-------------+---- frame queues
 ================== SVC / descriptor operations ==================
 EL1     scheduler    VM    process table    IPC    clocks
         interrupt handling    device drivers    DMA mappings
 -----------------------------------------------------------------
 ARM64   CPU cores       MMU       GPU       DSP       devices
```

Move services out of EL1 incrementally. Initially the existing privileged
viewer and drivers can implement the same service interfaces. Ordinary
apps must have no direct mapping of device registers, kernel data or other
processes' private pages.

A process owns a PID, parent, address space, descriptor table, permissions,
resource limits and exit status. It starts with one thread. A thread owns a
TID, registers including FP/SIMD state, data and return stacks, exception
state, input cursor, numeric base, search order and scheduling state.

A Forth process owns its dictionary, compiler arena and heap. Threads share
published definitions. Keep one compiler owner per process until the compiler,
allocator and lookup scratch space are safe under preemption. Publish a fully
initialized word before making its name visible. A compiled call retains its
execution token across redefinition. Unload only after users of its code and
wordlists have stopped or released their references.

**Name visibility and memory access are separate.** Wordlists resolve names.
The MMU and descriptor checks enforce access. Execution tokens are local to
their address space. IPC carries data and handles, never callable addresses.

## 2. Process lifecycle

```text
 parent              kernel                         child
   | SPAWN(image, args, fd map)                       |
   |------------------>| reserve identity and limits  |
   |                   | prepare mappings and stacks  |
   |                   | copy args and install FDs    |
   |<-- PID, proc FD --|---------- enqueue ---------->|
   |                   |                              | run
   | WAIT-PID -------->|                              |
   |  sleeps           |<--------- EXIT / fault ------|
   |                   | stop threads, close FDs      |
   |                   | keep status, release memory  |
   |<-- PID, status ---| reap                         |
```

Build children from a clean Forth image or a quiescent web engine mould.
Only explicitly selected descriptors cross spawn. On failure unwind every
reservation before returning an error. Publish a child only after setup
succeeds. PID 1 adopts orphaned children and reaps them.

Use generation-tagged identities so a delayed operation cannot refer to a
new occupant of the same slot. A PID identifies a process. Control requires
a separate right. SPAWN returns a process descriptor with observe, wait
and terminate rights. POLL reports exit on this descriptor. KILL checks
terminate rights. WAIT-PID accepts a process descriptor with wait rights,
or a child PID under the parent's wait authority. A parent can reap any
exited child with WAIT-ANY, including children inherited by PID 1. Closing
a process descriptor does not kill the child. Observers can still see exit
after reaping but cannot consume the status twice.

Exit, kill and fatal faults converge on one teardown path.
Stop every thread before freeing private mappings. Cancel waits and pending
requests, close descriptors and detach device work. Retain pages still in
use by devices until completion or reset. Publish exit after detaching those
pages to a reclamation queue. WAIT-PID never waits on a device fence.
Quarantine pages if reset cannot establish that DMA has stopped.
Keep a small zombie record until
one successful wait consumes it. Report normal exit, fault and limit
termination distinctly.

## 3. Scheduling

```text
              dispatch             block on FD, timer or fence
 RUNNABLE ----------------> RUNNING --------------------------> WAITING
    ^                          |                                  |
    +---- yield or preempt ----+                                  |
    +-------------------- ready, deadline or cancel ---------------+
              any live state ---- terminate ----> DEAD
```

Start on core 0. A hardware timer bounds each EL0 turn even if the guest
never calls PAUSE. A scheduling quantum expires by returning the thread to
the ready queue. A separate resource budget can terminate a runaway page.
Keep existing cooperative kernel tasks until their shared state is protected.

Give audio bounded deadline service, then favor input and the compositor.
Use weighted fair service for foreground and background work. Bound bursts
and age waiting threads so a continuously busy renderer cannot monopolize a
core. Charge service work to its requesting process. A blocked thread
consumes no polling turns. Register a wait and recheck readiness under the
same synchronization that protects wakeups.

Add per-core ready queues and migration only after context save, page-table
switches, TLB invalidation, kernel stacks and locking work on every eligible
core. Never run a thread on two cores. Initially keep each Forth process on
one core and parallelize independent processes. Permit concurrent threads
inside a runtime only after its shared state is safe. Respect thermal limits.

Initial admission targets for the interactive build are a 2 ms user quantum,
at most 500 us between kernel scheduling opportunities under load, and a
1 ms mixer budget per 10 ms of PCM. The mixer may split or combine periods
to match hardware buffers. Log the longest interval for each EL1 path,
including interrupt masking. Split slow copies and defer driver work before
claiming these bounds. A synchronous dependency inherits the caller's
priority only for the pending request, within the caller's remaining budget.
Remove that boost on completion, cancellation or timeout.
Tag service requests with the originating process account. Debit CPU time
spent on a single request to that account. Budget shared mixing and display
work separately, with admission limits on streams and surfaces.

## 4. Memory

```text
 private virtual addresses                backing pages
 +-----------------------+
 | guarded thread stacks |--------------> private
 | Forth heap, JS, DOM   |--------------> private
 | Wasm linear memory    |--------------> demand-zero, bounded
 | compiled code         |--------------> sealed executable
 | clean runtime image   |---+----------> shared read-only
 | frame / audio buffers |---|----------> explicit shared objects
 +-----------------------+   |
 another process image ------+
```

Reserve virtual ranges separately from physical page allocation. Enforce
per-process limits on resident pages, mappings, descriptors, shared buffers
and queued messages. Charge shared objects to an owner while any reference
exists. Keep the charge in a surviving accounting record if its creator
exits. Also cap bytes pinned by each receiver. Bound device leases and
release them on completion or reset. A failed growth must leave the previous
mapping usable. Zero pages before reuse across processes.

Start with private writable copies. Add copy-on-write for clean snapshots
after write faults, refcounts and teardown are tested. Never snapshot live
credentials, open sockets, page data or pending work into a new renderer.
Compile into writable non-executable pages, synchronize instruction caches,
then publish executable read-only mappings. Forbid writable aliases to
published code. Give the compiler a separate page arena for executable
bodies. Keep headers, variables and patchable tables in data pages. The
proposed SEAL-CODE operation takes a batch of private pages, removes write
access on all cores, completes TLB invalidation, data-cache cleaning and
instruction-cache synchronization,
then enables execution. Publish entry points only on success. Replacement
code gets fresh pages. Reuse an address-space identifier only after invalidation.

## 5. File descriptors and IPC

Process-local descriptor numbers reference kernel objects with explicit
rights. Duplicate descriptors share an open file description and offset.
Closing one drops one reference. A transfer can only reduce rights.
Descriptors 0, 1 and 2 conventionally carry standard input, output and error.

| Proposed operation | Contract |
|---|---|
| SPAWN, WAIT-PID, WAIT-ANY, EXIT, KILL | Create, join and terminate processes |
| OPEN, CLOSE, DUP-FD, SET-FLAGS | Acquire, release, duplicate with fewer rights or set nonblocking mode |
| READ, WRITE, PIPE | Byte streams with partial transfers and bounded buffering |
| CHANNEL, SEND, RECV, CANCEL | Create an endpoint pair, exchange messages and cancel requests |
| POLL | Wait for readiness, peer closure, interruption or a monotonic deadline |
| MMAP, MUNMAP | Map an authorized object or release a mapping |
| SEAL-CODE | Publish a private code batch under the rules in section 4 |

Use a common status convention with zero for success and a documented
nonzero error for failure. Keep byte counts distinct from status. A drained
pipe returns EOF after its last writer closes. Writing with no readers
reports a broken pipe. A full queue blocks or returns would-block in
nonblocking mode. Closing a peer wakes waiters. Reserve queue space and
object references before accepting a message. Reject invalid sizes or
rights without a partial transfer.

RECV reports required byte and descriptor counts on insufficient space and
leaves the message queued. Initially forbid transferring channel endpoints
through messages. Pass them at spawn to avoid cycles of queued references.
Closing a local descriptor wakes its blocked operations with a closed error.
Bind waits to an object and descriptor generation so reuse of its number
cannot redirect completion. CANCEL and completion compete for a single
terminal result. Cancellation cannot undo an already committed write.

```text
 radio network client --pipe--> MP3 decoder --PCM ring--> audio mixer
                               control FD <-------------- volume / stop
```

Use copied messages for control and explicit shared memory for bulk data.
Each request carries a channel-local ID and a generation for the document
or stream. Drop stale replies. Never wait for another process while holding
a scheduler or device lock.

## 6. Web execution and isolation

The browser UI owns navigation, trusted controls, permission prompts and
document identities. Start with one renderer process per active tab. On
cross-origin navigation replace the renderer and revoke its document
channels. Scope network, storage and cookie operations to the trusted
document identity. Use separate renderers for mutually untrusted frames
before offering cross-site frame isolation. Each worker has a separate JS
agent and event loop. Start workers as processes with explicit channels.

Until frame isolation ships, leave cross-site frames unloaded. The browser
binds each broker endpoint to an origin and document generation at navigation
commit. Derive authority from that endpoint. Recheck redirect destinations.
On navigation invalidate the old generation before exposing the new one.
Every duplicate handle, worker, pending request and frame lease refers to
the same revocable generation. Cancel old work, terminate document workers
and retire old mappings before reusing their backing pages. Discard late
results even if an FD number has since been reused.

```text
 browser UI              renderer process                 services
    |                   +------------------+                 |
    | input ----------> | JS event loop    | -- fetch -----> | network
    |                   | DOM, CSS, layout | -- storage ---> | origin store
    |                   | JS <-> Wasm      |                 |
    |                   | canvas / WebGL   | -- commands --> | GPU
    | last frame <----- | completed frame  |                 |
    |                   +------------------+                 |
```

JS and Wasm in one page communicate locally. Resolve module functions to
Forth execution tokens or compiled entry points. Ordinary Wasm calls stay
inside the runtime. Imported functions may enter JS or a browser API.
Preserve Wasm bounds checks, indirect-call type checks and traps. A worker
may share memory only through an explicitly authorized shared object with
the required atomic semantics.

Run one JS task at a time per agent, with a microtask checkpoint after each
task. OS preemption must resume the same task without reentering JS.
A blocked network request must not stop the browser UI. A crashed renderer
leaves other tabs, the shell and audio alive.

## 7. Input and presentation

```text
 touch       UI / input       renderer          GPU         compositor
   | down ------>| enqueue ------>|              |              |
   |             |                | JS / Wasm    |              |
   |             |                | submit ----->|              |
   | up -------->| enqueue ------>|              |              |
   |             |                |              | fence ------>|
   |             |                |              |     present at vsync
   |             |                |<--------- release buffer ---|
```

Keep ordered input separate from paint requests. Preserve down, up and
cancel. Coalesce only adjacent moves for the same pointer and document.
Reserve capacity for terminal events. Cancel an active gesture on handoff
or overflow. Sequence events so retry cannot replay an accepted tap.

Use a bounded buffer pool. A buffer moves through free, writing, submitted,
displayed and released states. A producer cannot reuse it until release.
Validate dimensions, stride, damage bounds and ownership before use.
Freeze metadata and revoke producer CPU writes across all aliases before
accepting submission. Complete TLB invalidation and wait for authorized
GPU writes to finish before reading. Use a private copy when exclusive
ownership cannot be enforced. At vsync the compositor
selects the newest completed frame, retains the
previous frame if none is ready, and releases skipped buffers after their
fences signal. Input and Back must never wait for a frame.

A trusted GPU service resolves typed resource handles, checks ranges and
command sizes, compiles validated shaders and builds device commands from
an immutable copy. Restrict GPU mappings to the submitting context. Keep
untrusted workloads on the CPU path until device isolation and recovery are
available. A missed GPU deadline triggers context recovery or device reset.
Signal affected fences with an error and discard incomplete frames.

## 8. REPL and measurement

Expose process and thread listings, wait reasons, CPU time, resident and
shared bytes, queue depth and frame timing. An authorized debug attachment
uses a dedicated descriptor, has a visible target identity and expires on
exit or detach. Evaluate in the target at a runtime safe point. A normal
website cannot acquire a debug descriptor.

Trace a gesture from hardware sample through enqueue, JS dispatch, guest
consumption, frame submission, fence and presentation using a common
monotonic clock. Report median, p95, worst delay and dropped frames.
At 60 Hz the frame interval is 16.67 ms. Initial goals on the real phone
are p95 under 100 ms from tap to visible response for a warm Minesweeper
board and sustained 60 fps for a specified WebGL workload. Record the
workload, resolution, thermal state, run duration and input count.
Count distinct presented frames. Report cold start separately.

## 9. Delivery and acceptance

| Stage | Work | Required evidence |
|---|---|---|
| 0 | Phone wordlists and task search order | Shadowing, inherited order and browser lookup tests in [get.js](test/get.js) |
| 1 | Wrap existing boxes in a process table on one core with process descriptors and code sealing | Spawn, fault, kill, orphan, wait, PID reuse and repeated teardown return resources to baseline. Verify mutable variables, redefinition and rejection of writable code aliases |
| 2 | General descriptor table, pipes, messages and polling | Partial IO, backpressure, short receives, close during wait, rights reduction and cancellation with no leaked references |
| 3 | Independently scheduled renderer and asynchronous input | A tap arrives once. Test origin checks, redirects, cookie and storage separation, and navigation during fetch. Run the responsiveness test below |
| 4 | Shared frame buffers, GPU service and compositor | Test writes after submission, retained leases, invalid ranges, delayed fences and reset during navigation. No early reuse or presentation of failed frames. Measure touch to display on the phone |
| 5 | Multicore scheduling and service migration | Stress migration, simultaneous faults, cancellation and thermal fallback. Verify progress and memory accounting on each core |

For the stage 3 responsiveness test, play local PCM for ten minutes while
one renderer spins and another saturates its IPC queue. Exercise Back at
least 100 times across repeated launches. Require zero audio underruns,
p99 below 100 ms from Back input to the first visible UI response, and
continued progress of a third tab. Record actual kernel scheduling gaps
and thermal throttling. These thresholds are proposed acceptance criteria.

Run regressions in the ARM emulator and repeat device-sensitive tests on
the phone through the REPL. Keep the synchronous viewer available until the
new path passes the same browser fixtures. A deployed phone must boot, play
audio and browse without a development host.
