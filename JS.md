# JavaScript, compiled to Forth

What is done, with numbers, is under "State" at the bottom. NATIVE-ON has to be said before the files are loaded, and it is
on after a script was compiled.

    source -> lexer, parser (one function at a time) -> tree -> cells of Forth words -> ; (NATIVE-ON) -> machine code
              js.fth                                    jsgen.fth                      stitch.fth, as for any word

    js64.fth | js86.fth jsops.fth | jsjs.fth jsops.fth    the fast words for each machine: one of the three
    jsheap.fth  memory, collector              jsnum.fth   numbers to text and back
    jsval.fth   strings, objects, properties    jslex.fth jsparse.fth    source to tree
    jsrun.fth   what code calls when it runs    jsgen.fth   tree to cells
    jslib.fth   built-ins in Forth              jspre.fth   built-ins in JavaScript
    jshost.fth  objects of the page
    jsmath.fth  Math, Number, parseInt ..       jstext.fth  String, its methods, normalize, case
    jsbytes.fth ArrayBuffer, typed arrays, DataView   jsjson.fth  JSON      jsdate.fth  Date
    jscoro.fth  generators and async functions: stopping and going on        jsasync.fth Promise, jobs, async generators
    jsmaps.fth  Map Set WeakMap WeakSet WeakRef FinalizationRegistry, Symbol.for
    jsproxy.fth Proxy, Reflect                  jsuni.fth   tables of Unicode for \p{..}
    jsregexp.fth RegExp: its own backtracking machine, steps counted against the time limit
    jsuri.fth   encodeURI and the others, escape, EvalError, URIError
    js.fth      open, run, stop                 jsmods.fth  import, export, import(), import.meta
    This is also the order to load them, all in web/. Most of the library is made only when a script first names it.

A JS function becomes a colon definition without a name. `a + b * 2` is `0 LOCAL 1 LOCAL 2 INT J* J+`. So all of Forth's
tools work on it, and only the words that make up the code have to know a CPU. A function is compiled when it is first
called; until then only its place in the source is known, and which outer variables it uses.

## Values

8 bytes, two cells, the low one first: `( lo hi )` where they are on Forth's stack. A double is itself. All else is one of
the doubles that arithmetic never makes (NaNs with FFFFFFFx on top):

    hi  -1 integer, 32 bits   -2 object   -3 string   -4 symbol   -5 something of the engine's own
        -6 boolean, lo 0 or 1   -7 null   -8 undefined   -9 hole: not there, or not initialized yet
        below FFFFFFF0: a double

Why not 31-bit integers in a cell and doubles on the heap: then each `x += vx * dt` makes garbage, 16 bytes a number. With 8
bytes doubles cost nothing but a load and a store, the collector sees only objects, and ARM64 moves a value with one
instruction. A bit pattern that comes from outside (Float64Array, DataView) is made clean before it is a value: else a script could make
its own pointers.

**Compiled code keeps values on a stack of their own**, the JS stack, which grows up, with a pointer (ARM: X26) and a frame
pointer (X28). It holds all arguments, locals and intermediate results, and nothing else. Built-ins in Forth do have addresses on
Forth's own stacks, so the collector looks there, too: whatever could be an address of a cell, or into it, keeps that cell. As
nothing moves, a wrong guess costs only memory.

## Heap

Cells of 16 to 1024 bytes in pages of 4 KB, one size a page; larger things have pages of their own. Nothing moves. Mark, then sweep
page by page when that size is needed: the stop is only the marking, and grows with what is alive, not with the garbage.

The collector runs only at **safe points**: a function's start, the head of a loop, and places where a built-in says so. Never inside
an allocation. A word in Forth may hold values on its stacks, but what is in a VARIABLE is not seen: that needs KEEP. If the
memory is full between two safe points, that is a RangeError.

Objects with the same layout and prototype can share a shape, including
objects made with `Object.create(p)`. A named property access remembers up
to two shapes and the data slot for each. Inherited reads and misses also
check the prototype epoch. Getters and transitions to a new shape use only
the first entry. The collector clears both weak shape references before
reclaiming their storage. Each cache now occupies 48 bytes, up from 32.
At the 12 MiB code limit this adds 192 KiB of cache space.

Elements 0, 1, 2.. are in a block of their own. Many names, or a deleted
one, give the object a hash table of its own. Strings have 1 or 2 bytes a
character. Adding two strings makes a rope that becomes flat when read.

### ARM64 loops over Uint32Array data

At a loop header, `web/jsarm.fth` can emit a counted loop when a local
index increases by one and each iteration maps one source element to
one destination element. The expression can use integer literals,
bitwise operations, shifts and a conditional on a cached boolean or
missing property. The compiler checks that the index and temporary are
distinct from all invariant inputs. It checks the live views, bounds,
numeric tags and optional property cache before writing anything.
Getters, short views and other failed guards run the ordinary body.

The generated loop reads and writes in program order, even for
overlapping views. It charges one safe point per iteration, stops at
the remaining budget, and stores both the current index and the last
unsigned read in the frame before returning to the header. A collection
or interrupt can then run with the same state as in the ordinary loop.
On resumption the code checks the views and property cache again.

## Calls, exceptions, limits

    JS stack:   function | this | reserved argument slots | caller's frame | locals | intermediate results
                ^ frame pointer                                                              JS stack pointer ^

Ordinary calls pass the values on the JS stack and their count to `JCALL`.
A spread call builds an array for `JAPPLY`. For simple rest parameters the
compiler reserves four slots in the frame. The garbage collector traces
the arguments there. The rest binding records the first slot and the count.
`fn.apply(receiver, rest)` can forward those slots directly when the method
is still the original built-in. Reading the array or using an overridden
`apply` materializes the array with its original length. More than four
rest arguments, captured bindings and complex parameter lists use `JREST`.

On ARM64 a strict wrapper whose entire body returns
`f.apply(receiver, args)` with a captured `f` and just a rest parameter
can reuse the incoming call. The receiver may be `this`, `undefined`
or `null`. The compiler loads the current target from the closure
and checks its tag, shape, inherited data slot, prototype epoch
and the identity of `Function.prototype.apply`. A hit replaces the
callee slot, sets the receiver and jumps to `JCALL` with the original
arguments and count. The forwarding wrapper leaves the stack before the
target runs. This also handles more than four arguments. The regular
body runs for an empty cache, a changed method, a getter or a pending
safe point. A hit still deducts one entry from the safe-point budget.

On ARM64 a small strict function returning an integer expression can
compute in registers before building a frame. The entry checks the
argument count, both stack limits and the safe-point budget. It can read
integer arguments and cached own data properties of `this`. A double
can enter a bitwise operation directly when the normal conversion fits.
For a final signed bitwise operation, intermediate sums and differences
need only the low 32 bits. The expression length bounds the exact sum
well within the precision of a JS number. Otherwise overflow or an
unsigned result above INT32_MAX takes the ordinary path. All guards
precede changes to the argument stack, so a miss can run the original
function, including any getters and object conversions, exactly once.

In a simple function that only reads `arguments[0]` through `arguments[3]`,
the compiler reserves enough argument slots to cover those reads. If all
the requested indices are present, `JARGS-READ` skips object allocation.
`JARG-AT` loads the value from the frame. A non-strict parameter uses
the same slot, so assigning to it changes the result of a subsequent read.
Strict parameters get separate locals and leave the original values intact.

A missing index may invoke an inherited getter. That case, computed
indices, escaping references, writes, calls with `arguments` as their
receiver and captured bindings take the ordinary `JARGS` object path.
That path still copies the values and does not implement full non-strict
aliasing between parameters and properties.

A built-in is a Forth word with the same frame. `throw` is THROW with a number of its own, `try` is CATCH: the
body of a try is a word that shares the frame. Ctrl-C and STOPPED go through all of it, no script can catch them.

At safe points a counter runs down. At 0: PAUSE if 4 ms are over, the time limit, a stop from outside, the collector. So a
script cannot hold the machine. Too deep recursion, a full heap, too long functions are RangeErrors, too deep nesting is a
SyntaxError. An iterator is closed when a throw leaves its loop: the body needs no CATCH for that, the frame knows its open ones.

Generated code uses only words that check: every access looks at kind, shape and bounds, and no number from a script becomes
an address.

Each error has a hidden list of the functions that ran when it was made (a SyntaxError: its script and place); `e.stack` and
JS-ERROR show them as url:line:column of the function's start; past a built-in function only the innermost JS function is known.
A function body with more than 6 KB of source is cut into words of about 2 KB of source each (as if they were `try { } finally { }`),
64 of those again into one word and so on, as one word holds 40000 bytes of code. A generator's word lists the pieces it can go
on in, not each place inside them.

**Modules.** A module is read once for its list of imports and exports, its texts are loaded, all are linked, then run, the
deepest first. Each exported or imported variable is a cell among the constants: the code of the exporter and of each importer
reads that very cell, so bindings are live and cost no more than another variable; a read checks for "not yet" only while the
cell still is empty at compile time. A module's body is an async generator: next() runs it, await at the top level waits.
Namespace objects have getters; not as the standard says: getOwnPropertyDescriptor shows get, not value.

**RegExp** is compiled to a small program for a machine in Forth (jsregexp.fth: 28 operations, a backtracking stack of up to 4 MB,
then RangeError). Each step counts against the time limit, so `/^(a+)+$/` on a long text ends in "the script was stopped", not in
a hang. All flags (dgimsuyv), named groups, lookbehind, \p{..} with General_Category, Script and the binary properties that pages
use; v without strings in classes.

Intl is small and English only (jsintl.fth): NumberFormat (decimal, percent, currency, compact), DateTimeFormat (in UTC), Collator,
PluralRules, RelativeTimeFormat, ListFormat. BigInt (jsbig.fth) is an object of kind %BIGINT with its value as hex text; jsval.fth hands
its operations to jsbig.fth by a code. Iterator helpers, Iterator.from, concat, zip and zipKeyed (jsiter.fth) are
generators inside, so they are lazy. Left out on purpose: Temporal, `with`, eval that sees local variables, HTML comments, tail calls, arrays longer than
2^31-1. A few syntax errors (break without a loop, `{a = 1}`) come only when the function is first called.

## What the DOM side gets

Everything is `( .. )` on Forth's stack; `v` is a value, two cells. Names are UTF-8 text `( a u )`.

    JS-OPEN    ( a n -- )       the engine takes this memory (8 MB is little, 32 good) and makes the built-ins. One at a time.
                                It must lie above the dictionary and within 128 MB of it (code calls words), and code must run there
    JS-CLOSE   ( -- )           forgets all of it, the code too: to be said when the page is left
    JS-RUN     ( a u -- f )     runs a script. The text is copied. 0: it threw, and the error is on the JS stack; else its result is
    JS-CALL    ( n -- f )       calls a function: before, >JS it, this, and n arguments. Same result
    JS-JOBS    ( -- )           runs what promises left to do; after each script, event and timer
    JS-LIMIT   ( ms -- )        for each JS-RUN, JS-CALL and JS-JOBS from outside; 0: none
    JS-STOP    ( -- )           from another task: ends the script that runs, at its next safe point
    JS-ERROR   ( v -- a u )     the text of an error, for the console.   JS-SAY ( v -- ) shows it
    JS-GLOBAL  ( -- v )         globalThis.   JS-OBJECT ( -- v ) a new {}
    'JS-PAUSE                   a variable with what a long script says every 4 ms: put PAUSE there if there are tasks
    INSIDE?                     a variable, 1 before JS-OPEN in forth/inside.fth: then no register of the CPU's own is touched

    >JS ( v -- )   JS> ( -- v )     the JS stack. After JS-RUN or JS-CALL take the one value off
    KEEP ( v -- h )  KEPT ( h -- v )  UNKEEP ( h -- )      a value that lives as long as you like: listeners, timers
    INT>V ( n -- v )  V>INT ( v -- n )  V>FLOAT ( v -- bits of a 32-bit float )  FLOAT>V   TEXT>V ( a u -- v )
    V>TEXT ( v -- a u )     as String(v), UTF-8; stays until the next V>TEXT but three. May call toString
    BYTES-OF ( v -- a n kind | 0 )    what a typed array or ArrayBuffer shows; good until the next call into JS
    UNDEF NULL TRUE FALSE ( -- v )
    NEW-TYPED ( n kind -- v )   a typed array of n elements, kind as BYTES-OF gives it

    JS-JOBS                     after each JS-RUN, JS-CALL and event from outside: promises and async functions go on
    'JS-REJECTED ( promise reason -- )   a variable: called when a rejected promise has nobody listening (both values)
    'JS-THREW ( v -- )          a job threw this
    'JS-CLOCK ( -- minutes )    minutes since 2000-01-01 00:00 UTC, or 0 if not known: Date.now() is the time of the engine's
                                start plus ticks since
    'JS-ZONE ( d -- minutes )   difference of the local time to UTC at the time d (a double, ms since 1970); 0 if not set
    JS-MODULE ( a u url-a url-u -- f )   runs the text of a module that has this address: -> a promise, as JS-RUN
    JS-IMPORT ( url-a url-u -- f )       loads and runs the module at this address: -> a promise
    'JS-RESOLVE ( spec base -- url )     values; base undefined for a classic script. Undefined: ./ ../ / against the base
    'JS-FETCH ( url n -- )      url a value: start loading it; when it is there say  JS-LOADED ( a u n -- )  with the text, or
                                JS-NOT-LOADED ( a u n -- ) with the reason. Both may come at once, or later from outside

**Built-in functions.** A word `( -- v )` that finds its arguments with

    ARG ( i -- v )   undefined if there is none      ARGC ( -- n )      THIS ( -- v )
    JS-TYPEERROR ( a u -- ) and JS-RANGEERROR throw. THROW itself also passes through

    S" getElementById" 1 ' GET-BY-ID   o METHOD          o is a value: JS-OBJECT, JS-GLOBAL, a prototype. for-in sees it
    S" innerHTML" ' GET-INNER ' SET-INNER   o ACCESSOR   0 for no setter; the setter has the value as ARG 0
    S" x" v o PROPERTY      S" x" o PROPERTY@ ( -- v )

**Host objects.** A class is a prototype with a number; an object of it holds one cell that is yours:

    HOST-CLASS ( parent | 0  a u -- class )     makes the prototype and the constructor's name, for instanceof
    CLASS-PROTO ( class -- v )                  for METHOD and ACCESSOR
    HOST ( n class -- v )                       the object for n: always the same one for the same n, until HOST-GONE
    THIS-HOST ( class -- n )                    n of `this`; a TypeError if it is something else. Children of the class are fine
    HOST? ( v class -- n -1 | 0 )
    HOST-GONE ( n class -- )                    n is not valid any more: its object has lost it
    CLASS-LIFE ( 'more 'gone class -- )         'more ( n -- ) when the collector finds the object of n: say HOST-LIVE for what must
                                                live with it. 'gone ( n -- ) after marking, for each object that goes. No JS in both
    HOST-LIVE ( n class -- )                    'HOST-ROOTS: a variable with a word ( -- ) that says it at the start of marking
    HOST-INDEX ( 'get 'set class -- )           for list[3], style.color ..: get ( n key -- v -1 | 0 ), set ( v n key -- f );
                                                key is a number, or KEY-TEXT ( key -- a u ) if it is negative

Getters and setters on a prototype are fast, as places in the code remember them; HOST-INDEX is asked each time, before the properties.

## State

Done: M1 and M2, that is the language itself, objects, classes, exceptions, the collector, host objects. M3 and M4: generators,
async functions and generators, for await, Promise and its jobs, modules with import(), import.meta, top-level await; Math, Number,
String (normalize, case for all of Unicode), Array, typed arrays, ArrayBuffer, DataView, JSON, Date (with 'JS-CLOCK and 'JS-ZONE),
Map, Set, WeakMap, WeakSet, WeakRef, Symbol.for, Reflect, Proxy, RegExp, BigInt, Intl (small), Iterator helpers. Errors know where they were made. Not yet:
BigInt64Array, the rest of tagged templates; eval and Function from text are left out.

    node test/js262.js [js] [arm] [x86] [own] [lib] [host] [folder/ ..] [stress=N] [damage=N seed=N] [v]

`own` is in test/js262-own.js, `host` in test/js262.js itself, `lib` in test/js262-lib.txt (one script a line; node gives what is right). A folder has x.js with x.js.expected, or test262's own files; it says so if the folder is
missing. stress=N collects at each Nth safe point and spoils what was freed. damage=N runs N scripts that were cut or mixed by chance.

### Running the JS tests on a phone

Start at the USB prompt of Forth OS. The runner uses the device's ARM64
engine and the same cases, expected results and heap checks as the
emulator. Each batch opens a private process, yields to the OS while it
runs, and closes the process on completion or error.

```sh
node tools/phone.js lock WEB
node test/js262.js phone=WEB own lib host
node test/jsspeed.js phone=WEB calls arguments strictArgs
node tools/phone.js unlock WEB
```

For a change in progress, select the local engine sources by basename.
For example, while holding the lock, run
`PHONE_JS_LOCAL=jsparse,jsrun,jsgen,jsarm node test/js262.js phone=WEB own`.
The runner sends the selected files as `/web/jt-*.fth` on the phone RAM disk.
It leaves the installed sources in place. The test harness also reuses
`/web/jstest.dat` and `/web/jstest.fth`. The host drives the tests over
USB. JS execution, garbage collection and timing run on the phone.

To test the DOM, load `/web.fth` once on the phone and use
`node tools/phone-js-test.js WEB tree events validity canvas` with the same
lock. Run `node tools/phone-js-test.js --list` for the available pages.
These pages use the installed browser.

The three call benchmarks each run 20,000 four-argument JS calls with
the add and XOR from the [Wasm arithmetic loop](tools/wasm-bench/README.md).
On a Nexus 5X, alternating the `6e13437` compiler and the ARM64 entry
sequence with an inlined argument-count check gave the times below.
We ran original, inlined, inlined, original. Each timing is the best of
five after warmup and excludes script loading and compilation.

| 20,000 calls | Original (ms) | Inlined check (ms) |
| --- | --- | --- |
| Named parameters | 9.716, 9.716 | 9.716, 9.716 |
| Read `arguments[i]` | 11.443, 11.459 | 10.732, 10.731 |
| Strict indexed reads | 11.808, 11.808 | 11.095, 11.105 |

No collection occurred. Indexed reads took about 6% less time. Named
calls showed no timing change. Missing arguments still use `JARGS-READ`.

### Emulator timings

Times on ARM64, in QEMU on a fast Mac; the phone takes about 10 times as long. JS-OPEN 10 ms, fib(25) 3.5 ms, loop of 1e6 14 ms,
nbody of 1e4 steps 36 ms, 1e5 objects with an array each 19 ms with 6 collections, the longest 0.2 ms; with 4e5 cells alive a
collection takes up to 11 ms: marking is not split yet. node's compiler is 4 to 35 times faster.

Memory: 500 KB of code for the engine on ARM64 (230 KB of cells on the js machine), 512 KB of stacks, 70 KB of built-in objects. 1 KB of source
becomes 15 to 30 KB of machine code on ARM64 (straight code; a function is compiled when it is first called); a quarter of the
memory is for code, and it is only given back by JS-CLOSE. With 32 MB that is 8 MB: about 300 KB of source run at once
(bbc.co.uk runs more than 4 MB of code). A literal of 16 constants or more is data: built once when its function is compiled, copied each time it runs (CLONE);
another literal in a word that is long already gets a word of its own. Past half
of their room, places in the code with the same property name share one cache.
