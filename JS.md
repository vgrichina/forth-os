# JavaScript, compiled to Forth

Status: design, written before the code, so that others can build on the interface at the end. What is done, with numbers,
is under "State" at the bottom.

    source -> lexer, parser (one function at a time) -> tree -> cells of Forth words -> ; (NATIVE-ON) -> machine code
              js.fth                                    jsgen.fth                      stitch.fth, as for any word

    web/jsheap.fth   values, memory, collector      web/js64.fth js86.fth jsjs.fth   the fast words for each machine
    web/jsval.fth    strings, objects, properties    web/jsparse.fth jsgen.fth        source to tree, tree to cells
    web/jslib.fth    built-ins                       web/js.fth                       the interface, loads the rest

A JS function becomes a colon definition without a name. `a + b * 2` is `0 LOCAL 1 LOCAL 2 INT J* J+`. So all of Forth's
tools work on it, and only the words that make up the code have to know a CPU. A function is compiled when it is first
called; until then only its place in the source is known, and which outer variables it uses.

## Values

8 bytes, two cells, the low one first: `( lo hi )` where they are on Forth's stack. A double is itself. All else is one of
the doubles that arithmetic never makes (NaNs with FFFFFFFx on top):

    hi  -1 integer, 32 bits   -2 object   -3 string   -4 symbol   -5 boolean, lo 0 or 1   -6 null   -7 undefined
        -8 hole: not there, or not initialized yet      -9 something of the engine's own
        below FFFFFFF0: a double

Why not 31-bit integers in a cell and doubles on the heap: then each `x += vx * dt` makes garbage, 16 bytes a number. With 8
bytes doubles cost nothing but a load and a store, the collector sees only objects, and ARM64 moves a value with one
instruction. A bit pattern that comes from outside (Float64Array, DataView) is made clean before it is a value: else a script could make
its own pointers.

**Values never stay on Forth's stacks.** They have a stack of their own, the JS stack, which grows up, with a pointer
(ARM: X26) and a frame pointer (X28). It holds all arguments, locals and intermediate results, and nothing else, so it is the collector's
list of roots, exact. Forth's data stack has only plain numbers, its return stack only return addresses.

## Heap

Cells of 16 to 1024 bytes in pages of 4 KB, one size a page; larger things have pages of their own. Nothing moves. Mark, then sweep
page by page when that size is needed: the stop is only the marking, and grows with what is alive, not with the garbage.

The collector runs only at **safe points**: a function's start, the head of a loop, and places where a built-in says so. Never inside
an allocation. So a word in Forth may hold raw addresses as long as it does not call back into JS (or JS-CALL, getters,
valueOf ..). Across such a call it keeps its things on the JS stack or with KEEP. If the memory is full between two safe
points, that is a RangeError.

Objects have a shape (names, places, prototype); equal objects share it. Each place in the code where a property is used
remembers the last shape and the place found there. Elements 0, 1, 2.. are in a block of their own. Many names, or
a deleted one, give the object a hash table of its own. Strings have 1 or 2 bytes a character; + makes a rope, which becomes flat when somebody
reads it.

## Calls, exceptions, limits

    JS stack:   function | this | arguments, as many as declared | caller's frame | locals | intermediate results
                ^ frame pointer                                                              JS stack pointer ^

A built-in is a Forth word with the same frame. `throw` is THROW with a number of its own, `try` is CATCH: the
body of a try is a word that shares the frame. Ctrl-C and STOPPED go through all of it, no script can catch them.

At safe points a counter runs down. At 0: PAUSE if 4 ms are over, the time limit, a stop from outside, the collector. So a
script cannot hold the machine. Too deep recursion, a full heap, too long functions are RangeErrors; so is too deep nesting (a SyntaxError).

Generated code uses only words that check: every access looks at kind, shape and bounds, and no number from a script becomes
an address.

Left out on purpose: modules, Intl, Temporal, `with`, eval that sees local variables. `arguments` is a copy.

## What the DOM side gets

Everything is `( .. )` on Forth's stack; `v` is a value, two cells. Names are UTF-8 text `( a u )`.

    JS-OPEN    ( a n -- )       the engine takes this memory (8 MB is little, 32 good) and makes the built-ins. One at a time
    JS-CLOSE   ( -- )           forgets all of it, the code too: to be said when the page is left
    JS-RUN     ( a u -- f )     runs a script. The text is copied. 0: it threw, and the error is on the JS stack; else its result is
    JS-CALL    ( n -- f )       calls a function: before, >JS it, this, and n arguments. Same result
    JS-JOBS    ( -- )           runs what promises left to do; after each script, event and timer
    JS-LIMIT   ( ms -- )        for each JS-RUN, JS-CALL and JS-JOBS from outside; 0: none
    JS-STOP    ( -- )           from another task: ends the script that runs, at its next safe point
    JS-ERROR   ( v -- a u )     the text of an error, for the console

    >JS ( v -- )   JS> ( -- v )     the JS stack. After JS-RUN or JS-CALL take the one value off
    KEEP ( v -- h )  KEPT ( h -- v )  UNKEEP ( h -- )      a value that lives as long as you like: listeners, timers
    INT>V ( n -- v )  V>INT ( v -- n )  V>FLOAT ( v -- bits of a 32-bit float )  FLOAT>V   TEXT>V ( a u -- v )
    V>TEXT ( v -- a u )     as String(v), UTF-8; stays until the next V>TEXT but three. May call toString
    BYTES-OF ( v -- a n kind | 0 )    what a typed array or ArrayBuffer shows; good until the next call into JS
    UNDEF NULL TRUE FALSE ( -- v )

**Built-in functions.** A word `( -- v )` that finds its arguments with

    ARG ( i -- v )   undefined if there is none      ARGC ( -- n )      THIS ( -- v )
    JS-TYPEERROR ( a u -- ) and JS-RANGEERROR throw. THROW itself also passes through

    S" getElementById" 1 ' GET-BY-ID   o METHOD          o is a value: NEW-OBJECT, GLOBAL, a prototype
    S" innerHTML" ' GET-INNER ' SET-INNER   o ACCESSOR   0 for no setter; the setter has the value as ARG 0
    S" x" v o PROPERTY      S" x" o PROPERTY@ ( -- v )

**Host objects.** A class is a prototype with a number; an object of it holds one cell that is yours:

    HOST-CLASS ( parent | 0  a u -- class )     makes the prototype and the constructor's name, for instanceof
    CLASS-PROTO ( class -- v )                  for METHOD and ACCESSOR
    HOST ( n class -- v )                       the object for n: always the same one for the same n, until HOST-GONE
    THIS-HOST ( class -- n )                    n of `this`; a TypeError if it is something else. Children of the class are fine
    HOST? ( v class -- n -1 | 0 )
    HOST-GONE ( n class -- )                    n is not valid any more: its object has lost it
    HOST-INDEX ( 'get 'set class -- )           for list[3], style.color ..: get ( n key -- v -1 | 0 ), set ( v n key -- f );
                                                key is a number, or KEY-TEXT ( key -- a u ) if it is negative

Getters and setters on a prototype are fast, as places in the code remember them; HOST-INDEX is asked each time, before the properties.
