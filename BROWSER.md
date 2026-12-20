# A web browser: a design

Not built yet. One line of stages, each leaves plain data in memory. A mode is the place where one stops, and who
reads the result. Little memory, no copies, all of it Forth and short machine code. Sizes and line counts here are
estimates.

    URL
     |
    FETCH    cookies, cache | HTTP/1.1, gzip | TLS 1.3 | TCP, DNS
     |  bytes
    HTML parser --> nodes ------------------> 1 HEADLESS      asked at the prompt
     |
    CSS parser --> rules --> STYLE: which win for each node
     |
    LAYOUT   in pixels, or in letter cells --> 2 LAYOUT ONLY  numbers, for tests
     |                                    \--> 3 TEXT         80 x 25 with links, also over USB
    PAINT LIST   "a box here, letters there, a picture there"
     |-- the CPU draws pixels ---------------> 4 FRAMEBUFFER  works everywhere
     \-- in tiles on layers -----------------> 5 GPU          scrolling and zoom only move tiles

At the prompt:

    S" https://example.com" GET PARSE        1
    S" a" SELECT EACH .HREF                     all links
    360 LAYOUT .BOXES                        2
    BROWSE-TEXT  BROWSE-FB  BROWSE-GPU       3 4 5

Parsing and layout are plain Forth and run on the PC too, with saved pages. What we have: Wi-Fi, DNS, one TCP
connection, plain HTTP, an 8 x 16 font, screen, touch, keyboard, textured triangles on the GPU.

No JavaScript at first. News, wikis, documentation and blogs mostly work without, applications do not. Nodes are
made so that it can come later.

## Data

Nothing is copied that can be pointed at. The page's text stays as it came. Records lie in arrays, without
allocations one by one. One region for each page: to leave it is to set a pointer back.

    | source text | nodes --> | styles | rules | boxes, lines --> | free |

**Node, 12 bytes**, in the order of the source:

    tag 1 | flags 1 | style 2 | text at 4 | skip to 4

    first child     the next record
    next sibling    skip: the first node after all children
    parent          the nearest one before whose skip is beyond this node. STYLE and LAYOUT go from top to bottom
                    and have the ancestors on a stack anyway
    attributes      read from the source when asked for
    text            up to the next "<", so it needs no length; &amp; and the like are turned when shown

    : NODE    ( n -- a ) C * NODES + ;        HEX
    : CHILD   ( n -- n ) 1+ ;
    : NEXT-OF ( n -- n ) NODE 8 + @ ;

Broken HTML needs nodes that are not in the source: they have no text position. An end tag in the wrong place makes
copies of a node, which point to the same text.

**Style, about 48 bytes**, shared: a page of 10000 nodes often has only 100 to 200 different ones. A node has a number.

**Rule, 16 bytes** and its settings, found by the last part of its selector. The source of the CSS goes after reading.

**Box, 16 bytes**, only for blocks: node 4, y inside the parent 4, x 2, w 2, h 4.

**Line, 8 bytes**: y 4, where its text begins 4. The words on it are not kept. The few visible lines are laid out
again when they are drawn.

A long article, 500 KB of HTML and 200 KB of CSS:

    source 500 KB | 20000 nodes 240 KB | rules 64 KB | styles and boxes 45 KB | lines 24 KB     together 0.9 MB
    4 a screen of 8 MB more          5 tiles of 10 to 16 MB more

**Pictures** would be larger than all that. The file is kept as it came; it is decoded only when visible, to the size
shown; 16 MB at most, the one unseen for longest goes first.

**Network**: 16 KB for TLS, 32 KB for gzip, a window for each connection.

The price: to insert a node all after it must move. Fine without JavaScript. With it, changed pieces go to a small list
at the side.

## What the chip does

| job | with | state |
|---|---|---|
| random numbers | the chip's generator (PRNG) | read by `wlan.fth` for WPA2, quality unchecked: `web/random.fth` |
| AES-GCM, SHA-256 | ARM's instructions for it | used if ID_AA64ISAR0_EL1 says so, to be checked on the phone |
| X25519, RSA, P-256 | 64 bit multiplication, UMULH | there |
| finding < and & | NEON, 16 bytes at a time | there |
| gzip's check sum | CRC32 | used by emmc.fth |
| pixels of JPEG and PNG | NEON, later more cores | |
| scaling, fading, zoom, scrolling | the GPU | works |

Not worth it: the JPEG unit belongs to the camera and may only compress; the video unit wants firmware of its own.
Each fast word has a plain one in Forth beside it, for the PC, and both must give the same.

## HTTPS

TLS 1.3 only, as a client: X25519, AES-GCM, SHA-256. Then the chain of certificates: RSA and P-256, names, dates, a
list of roots in the image. Until all of that is checked the page says NOT VERIFIED in red: it is encrypted, but anyone
in between could read it. The phone starts without a date; where to get one that can be trusted is open.

Without good random numbers there is no HTTPS: no fallback to the clock.

Tests show that it works, not that it is secure. Good for reading, not for banking.

## Tests

On the computer, against known programs. Nothing of them goes into the system or into git.

    the same page --> our Forth in the emulator --> nodes as text --+
                \---> the reference -------------> nodes as text --+--> equal?

| part | reference | data |
|---|---|---|
| HTML | parse5 | html5lib-tests |
| CSS | css-tree, css-select | some of Web Platform Tests |
| layout | Chrome, asked for each box; Yoga for flexbox | pages of our own |
| gzip | Node's zlib | random and damaged data |
| encryption | Node's crypto | Wycheproof |
| HTTPS, HTTP | Node's tls and http as servers | badssl.com, cut connections, odd chunks |
| pictures | stb_image, pngjs | PngSuite |

Every stage can print its result as text, so no test needs a picture. Layout may differ by a few pixels: other fonts.

To read for ideas: BearSSL (TLS without allocations), TweetNaCl, stb_image, litehtml. Links and NetSurf are GPL, we are
MIT: ideas only, no code.

## Order

| step | lines | what one has then |
|---|---|---|
| 1 HTML parser, nodes, SELECT | 500 | headless, tested on saved pages |
| 2 text mode with links, plain HTTP | 300 | a first browser |
| 3 TLS, then certificates | 1200 | most of the web |
| 4 gzip, redirects, more connections | 300 | |
| 5 part of CSS, blocks and lines | 800 | layout only |
| 6 framebuffer, PNG, JPEG, a better font | 800 | pages with pictures |
| 7 tiles on the GPU | 300 | smooth scrolling |
| 8 flexbox, tables, forms | 800 | |
| 9 JavaScript | 3000 and more | a project of its own |

Each step is useful alone and gets its own commit and test.

Done so far, on the emulators: gzip, URLs, HTTP and 6 TCP connections (`web/gzip.fth`, `url.fth`, `http.fth`, loaded after
`net.fth` in that order, `test/http.js`); the encryption (`web/crypto.fth`, then `crypto64.fth` or `crypto86.fth`, then
`random.fth` on the phone, `test/crypto.js`).

## To decide

- **How much of broken HTML?** Proposal: the rules of the standard for what html5lib-tests has, except scripts that write
  into the page.
- **Where does the date come from?** Open.
- **Are pages kept on the phone's disk in memory?** Proposal: no, only in the page's region.
