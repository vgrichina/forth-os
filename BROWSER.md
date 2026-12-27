# A web browser

One line of stages, each leaves plain data in memory. A mode is the place where one stops, and who reads the result.
Little memory, no copies, all of it Forth and short machine code. All modes work in the emulators and in web-os, with
pictures (PNG, JPEG, GIF, WebP, simple SVG), without JavaScript. [What is built](#what-is-built) comes first, then the design with its first estimates.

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

At the prompt; on the phone type `INCLUDE /web.fth` first, once, and join a network with `wifi.fth`:

    S" https://example.com" GET PARSE        1
    S" a" SELECT EACH .HREF                     all links
    360 LAYOUT .BOXES                        2
    BROWSE-TEXT  BROWSE-FB  BROWSE-GPU       3 4 5

On the phone, `S" PAGE-SIZE" WEB-RUN` calls a browser word with its arguments already
on the stack. `WEB-XT` returns the execution token instead. Both check that the browser
is loaded and the word exists in it. Call kernel words such as `KILL-INSIDE` directly.

For a live menu check, join Wi-Fi, close other apps and use an idle phone prompt.
The test fetches the public homepage on the phone, runs scripts in an isolated page,
and sends two taps at the menu button in a 360-pixel viewport. It checks the height
after rendering each state. The second tap should restore the initial page height.
The coordinates depend on the site's current design.

    node tools/phone.js lock WEB
    node tools/send.js -n WEB test/phone-menu.fth=/web/mtest.fth
    node tools/phone.js run WEB -t 90 'INCLUDE /web.fth' 'INCLUDE /web/mtest.fth'
    node tools/phone.js unlock WEB

Parsing and layout are plain Forth and run on the PC too, with saved pages. What we have: Wi-Fi, DNS, one TCP
connection, plain HTTP, an 8 x 16 font, screen, touch, keyboard, textured triangles on the GPU.

News, wikis, documentation and blogs mostly work without JavaScript, applications do not. See [Scripts](#scripts).

## Measuring animation on the phone

With the phone running the current RAM image, use the USB prompt to run the
local demos. No Wi-Fi connection is needed.

    node tools/phone.js lock WEB
    node tools/send.js -n WEB tools/browser-fps.fth=/bench.fth
    node tools/phone.js run WEB -t 35 'INCLUDE /web.fth' 'INCLUDE /bench.fth' 'BENCH-DEMOS'
    node tools/phone.js unlock WEB

To repeat one page before releasing the phone, use
`node tools/phone.js run WEB -t 35 'S" /web/plasma.htm" BENCH-PAGE'`.
Use `node tools/phone.js run WEB -t 35 'BENCH-DRAG'` to inject a drag on Cube.
The viewer must hand the gesture to the script and release it at the end.
The benchmark waits for a first presentation, warms up for one second and
counts completed presentations over the next five seconds. Divide `fps x100`
by 100. The output includes the longest frame interval in whole milliseconds,
the number of intervals over 25 ms, tiles repainted and total time in DOM
turns. A tile still waiting for paint can delay a frame. A script callback or
a cached redraw alone does not count.

## WebGL capabilities

The phone's native GPU backend implements WebGL 1 with GLSL ES 1.00 shaders,
including the `OES_vertex_array_object`, `ANGLE_instanced_arrays`,
`OES_element_index_uint`, `OES_standard_derivatives` and `EXT_blend_minmax` extensions.
The last extension enables independent minimum and maximum blending for color and alpha.
Run `node test/webgl-minmax.js` to check extension state and GPU command encoding. Vertex
array objects keep separate element bindings and attribute array state,
including instancing divisors. The phone returns null for
`getContext("webgl2")`.

In web-os, the browser can expose a separate `WebGL2RenderingContext`
using the host browser's native WebGL 2 OffscreenCanvas. The available
subset supports GLSL ES 3.00, core vertex array objects, core instanced drawing,
and the shared WebGL 1 methods. The DOM bridge still lacks the full WebGL 2
interface, including 3D textures, uniform buffers, transform feedback, multiple
render targets, and the additional query and synchronization APIs. The phone's
GPU compiler and state model would also need WebGL 2 extensions before enabling
a WebGL 2 context there.

Run `node test/domgl.js arm vao` to compare the phone's vertex-array
state and rendered output with Chrome. Run `node test/domgl.js webgl2 vao`
to test the host's WebGL 2 subset and WebGL 1 extension.

## Standalone MP3 radio on the Nexus 5X

Join Wi-Fi with `wifi.fth`, then open `radio.fth` from the file commander. Hold the phone upright.
Turn the right knob to preview station names and release to tune. Tap a number on the
dial to go straight to a station. Previous and Next wrap around the ends of the scale.
The middle key plays or stops the selected station.
The left knob controls volume. The last three steps add 2, 4 or 6 dB of digital gain during radio playback only.
With the DSP limiter these steps also select speaker amplifier levels 2, 4 and 5 of 8.
All three upper steps use the codec's 150 Hz high-pass filter. Turning the volume back down
or ending playback restores the previous filter settings. The DSP lifts quieter MP3 passages by up to 6 dB.
It limits peaks at quarter scale before doubling the signal, keeping the output ceiling at half scale (about -6 dBFS). Playback requires the limiter to start successfully.
This does not monitor speaker temperature.
The red button stops playback or exits when idle.

Edit `phone/stations.json` to change the lineup. Each entry pairs a display name
(up to 16 uppercase letters, digits, spaces, periods or hyphens) with a direct HTTPS MP3 URL.
The tuner fits 2 through 21 stations. Run `sh phone/build.sh` to regenerate both the artwork
and the Forth station table. Install them together as `/sys/radio.gz` and `/sys/stations.fth`.

The build renders the receiver face and sprites with `tools/radio.js`. On the phone the Forth code
in `phone/sys/receiver.fth` draws the needle, knob pointers, switches and playback timer.
Run `sh phone/build.sh fake` and `node test/receiver.js` for emulated dial tests and panel screenshots.
The phone connects directly to the station over HTTPS. Playback needs no computer or proxy.
As with the rest of this RAM image, booting it from the bootloader still needs a host.

For a custom HTTPS MP3 stream at the phone prompt, leave the browser viewer first.

    INCLUDE /web.fth
    INCLUDE /sys/radio.fth
    S" https://stream.radioparadise.com/mp3-128" RADIO-PLAY
    R-WHY EXECUTE TYPE

The radio accepts audio/mpeg and audio/mp3. It follows HTTPS redirects and handles HTTP chunks.
Use a direct stream URL. Playlist files, AAC and interleaved ICY metadata are unsupported.
The phone collects 16 KiB before feeding the first batch to its Qualcomm audio DSP. Subsequent
writes are 2 KiB. The DSP decodes Layer III. `RADIO-GAPS` counts empty queues observed before
a write, not audible glitches. `BAD-PIECES` counts rejected writes. `RADIO-MAX` optionally limits
a playback test in seconds, with zero for continuous listening. Run `node test/radio.js` for buffer tests.
The radio streams directly. Browser audio elements use the same limited decoder for complete files.

## Audio on the phone

Phone pages with the native media bridge can play a single source at a time.
The input limit is 1.5 MiB after base64 decoding or 1,500,000 bytes for a same-origin fetch.
The browser checks the type and media query of each child `<source>` in order.

- WAV supports 16-bit PCM, mono or stereo from 8 to 48 kHz, with pause, seek, loop, mute and volume.
  Varying playback rate changes pitch.
- MP3 supports complete MPEG-1 Layer III files at a fixed sample rate, including variable bitrates.
  An index of frame offsets gives frame-based times for seeking and resuming. Compressed playback
  uses the default volume and speed. Muting or changing volume pauses MP3. A seek can lose
  the first samples if a frame needs data from an earlier frame. Duration includes encoder padding.
  Live streams and video remain unavailable to phone pages.

Run `node test/phone-media.js --browser` for the ARM queue, parser and HTML audio tests with
a simulated audio processor. The tests exercise frame delivery and events without decoding the samples.
On the Nexus 5X, a 400 ms test WAV reached the PCM queue, resolved play() and fired ended at 0.4 s. Audible output was not measured.

## Audio and video in web-os

The web host uses the browser's media decoders. Forth handles same-origin requests and passes the resulting bytes
to the decoder. Inline data URLs also work. The bridge allows four elements per page, up to 1,500,000 fetched
bytes or a 2 MiB base64 URL per source. Decoded video frames fit within 320 by 180 pixels. Tapping a video
with controls toggles playback. Available formats and autoplay depend on the host browser.

Run `node test/media.js` for WAV audio, WebM video, playback events, video pixels and navigation cleanup.
Streaming, DRM and a full set of native controls remain unsupported. Network pages isolated in phone boxes have no media bridge.

## What is built

| file | what |
|---|---|
| `web/url.fth` `html.fth` `text.fth` | addresses; nodes, `PARSE`, `SELECT`, `EACH`; text mode, links |
| `web/letters.fth` | TrueType letters, their widths |
| `web/css.fth` `rules.fth` `classes.fth` | sheets and their values; a style for each node; the common classes of Tailwind |
| `web/layout.fth` `grid.fth` `places.fth` | boxes and lines; `display: grid`; `position`, `z-index`, clipping, the paint list |
| `web/get.fth` | `GET`, `SHEETS`, a new page beside the old one |
| `web/change.fth` | what a script can do to a page: elements, texts, attributes, HTML, and the layout after that |
| `web/png.fth` `jpeg.fth` `gif.fth` `vp8.fth` `webp.fth` `svg.fth` | pictures to pixels; vp8 is what a lossy WebP has inside |
| `web/kinds.fth` `pictures.fth` | which kind a picture is; which pictures are fetched, and where they are kept |
| `web/domjs.fth` `dom.fth` `domnet.fth` | the document, events, timers and requests for scripts; the engine is [JS.md](JS.md) |
| `web/jsmore.fth` | stand-ins for what the engine's library does not have yet; it goes when that is whole |
| `phone/web/scripts.fth` | where the memory for scripts is on the phone |
| `web/paint.fth` `paint64.fth` `view.fth` `tiles.fth` `gl.fth` | pixels by the CPU, scrolling and links, by the GPU |

They are loaded in the order gzip url html text letters css rules classes layout grid places get change png jpeg gif vp8 webp svg kinds paint pictures view, then what a machine needs, then the engine (JS.md), jsmore domjs dom and, with a network, domnet. `web-os/browser.fth`
and `phone/sys/browse.fth` do it. Without `classes.fth` all the rest works.

At the prompt, with a file or a page of the network. On the phone `INCLUDE /web.fth` brings these words, and those of the list above.
If Forth has a word of that name, as `PARSE`, a typed line gets the browser's and a file still Forth's. If the certificate is
refused, or random numbers or the time are missing, `GET` says so and gets nothing:

    S" /web/start.htm" GET PARSE       GET ( a u -- a u ) the page's text, kept in memory; or it says why not, and the text is empty
    SHEETS                             fetches the sheets the page links to, and what they @import; 16 at most
    S" a" SELECT EACH .HREF
    S" li" SELECT EACH .TEXT
    360 LAYOUT                         width in pixels of CSS
    PICTURES                           fetches the pictures of the page. Without it none is fetched at the prompt
    .BOXES                             of each element with a box: node, name, x y w h
    .LINES                             each piece of text: y x w h, and the letters
    PAGE-W . PAGE-H .
    0 280 PAINT-LIST ( a n )           what lies from y 0 on, 280 high: records of 20 bytes, hex
    x y LINK-AT-XY ( n | 0 )           the link there
    n NODE-Y ( y )                     where a node begins, for #names

CSS pixels go in, pixels of the glass come out: `ZOOM` is how many for one, 3 on the phone. `LAYOUT` can be called again for another
width without a new `PARSE`.

On the PC the dictionary below the stacks (0 to E0000) is too small for all these files beside the others: `2D00000 DP !` first.
400000 is fat.fth's, 800000 is the page's region.

A record of the paint list, the order is the order to paint in:

    0 kind  1 face  2 size, W  4 x  8 y  C w, W  10 h  14 color  18 a  1C count
    kind 1  a filled box
         2  letters: a and count are the text, face has 1 bold, 2 italic, 4 monospace
         3  a picture: 18 is its node, 14: 0 stretched, 1 object-fit: cover, 2 contain; + 8 a <canvas>: without pixels nothing is painted
         4  a line around a box, 1C thick
         5  from here on nothing is seen outside of this box, up to the next 5: what `overflow: hidden` cuts off
            and with 18 its corners are round: how much, in the upper half which ones; 1C then has room for the pixels behind them
         6  a gradient; 18 where its colors are, 1C round corners
         7  the shadow of a box; 14 color, 18 round corners, 1C how soft. The next record is the box, there it is not painted
         8  begin an opacity group, 14 opacity (0..FF), 18 scratch address, 1C scratch bytes available
         9  finish the innermost opacity group and mix its pixels with the saved backdrop
    A color has 7 bits each and 6 for how much shows through where that is not all. A picture (3) that lies behind a box is followed by a
    record of kind 0 with the place of one tile of it.
    The first record is the paper: the whole strip in the color of the page.

**What of CSS.** Selectors by name, class, id and attribute, all four ways to stand beside and in each other, `:not`, `:is`, `:where`,
`:nth-child` and its like, also `-of-type` and `-last-`, `:link`, `:root`; lists, specificity, `!important`, inheritance. `@media` by width, light not dark, no mouse;
`@import`, `@supports`, `@layer` (all layers are one). `var()` with fallbacks, of variables that stand at :root, html, body or *; `calc()`
from left to right. All units but `lh` and those of containers. Colors by name, hex, `rgb`, `hsl`, `oklch`, `oklab`, `color-mix`, `light-dark`: a color it cannot read is left
out, it never gets black.
Layout: blocks, margins that collapse, floats, lines with sub, super and inline blocks, lists, tables with spans, flex rows and columns, both
also the other way round, with `order` and `align-self`; grids: columns of px, %, fr, `auto`, `minmax()`, `repeat()` also with `auto-fill` and
`auto-fit`, spans, line numbers, gaps, both ways to fill them; `text-align`, `white-space`, `max-width`, `box-sizing`, borders.

**What has a position.** `relative` moves a box after all is laid out, `absolute` takes it out and puts it at its insets in the next box around that
has a position. `fixed` and `sticky` boxes are painted over the page and stay on the glass: in the canvas their rows are painted once more when
the page has moved, on the GPU they are pictures of their own. A tap asks the uppermost first. Sticky is only `top`, and what is higher
than half the window, in a table or in a box that cuts off goes with the page. `z-index` is the order of painting among boxes with a position in one box around them.
At most 1024 clips and layers and 64 boxes that stay; what is more is painted as if it had none.

**How a box looks.** Round corners, also of pictures and of what a box cuts off; one soft shadow; linear gradients; one picture behind a box:
`cover`, `contain`, `no-repeat`, a place; `opacity`; `::before` and `::after` with a text, also an empty one. All in Forth on the CPU, once for each strip.

**A page that a program changes.** The words are at the top of `change.fth`. The tree of `html.fth` has no gaps, so `D-ON` makes a second one of
records that point at each other, with numbers that stay. `D-UPDATE` writes the first one anew and lays it out. What only changes places in the text (an attribute that
no selector knows) costs nothing more, another text of the same element no styles; everything else makes styles and layout of the whole page again.

**Styles, faster.** A node that has the same tag, classes, id and attributes as one before, as far as selectors can tell (`TESTS` has what they ask of values, so a thousand ids are alike for `[id^=x]`), and lies in one that is just as much like its own,
gets its style without a look at the rules, unless a rule asked where it stands among its neighbours. A rule whose names around the element are not there is left out
before its selector is read (`ANCS`).

**Letters that no font has**, as little pictures and Chinese, are an empty box as wide as high. The phone uses Roboto from its own disk, web-os and the PC the letters of
the PC; ticks, hearts, stars and triangles come from there. No font of ours is added. What sites draw with fonts of their own (E000 to F8FF) gets only the room.

**classes.fth.** Some pages rely on a script to generate their Tailwind stylesheet. The native fallback also works when scripts are disabled. If a `<script src>` has "tailwind" in its address, the common classes count before
the page's own sheets: display, flex, spaces and sizes in steps (`p-4`), sizes and colors of letters, background, borders,
`max-w-..`, `grid-cols-..`, `col-span-..`, `top-..`, and responsive variants. At each active breakpoint from `sm:` through `2xl:`,
the fallback indexes the class names in the current tree and generates the matching variants
of its built-in utilities. Page styles come last. Unsupported cases include `hover:` and other
states, arbitrary bracket values, gradients, negative margins and custom configuration.
When this sheet is active, the browser skips the parser-inserted classic script at
`https://cdn.tailwindcss.com/` (including query parameters). It sends the script element
an error event because the JavaScript compiler and its plugins are unavailable.
Other scripts continue in document order.
Run `ONE=responsive WIDE=1 node test/layout.js arm boxes` for comparison with Chrome at the five breakpoints.

**Loading.** The page scrolls, zooms and takes taps while the network works, see "Tasks" in DESIGN.md. Pictures come in a task.
While a page is opened the one before stays, and the bar says `Loading 12 KB, 3 s: address`; Back, Close or another link stop it at
once, also while the new page is parsed and laid out: that says PAUSE all the time (`BREATH`), and the new page is made behind the old one
and takes its place when it is whole (`web/get.fth`). If both do not fit into the 16 MB, the old one goes, and only the bar stays. Whatever stops a load
closes its connection and wipes its keys. `LONGEST` has the longest time, in ticks, that a finger waited for its turn. On the emulated
phone, on a Mac with much other work, 8 to 25 ms, once 60, for long pages, with a strip of the page to paint in it; between two PAUSEs of the parser, the
styles and the layout lie 3 ms at most there (Wikipedia, 240 KB of sheets), on the phone about ten times that, which is not measured. A restart of the Wi-Fi chip, if the
network is lost, takes seconds without an answer.

**Pictures.** Text appears first. `view.fth` loads one picture at a time, starting with visible pictures and then looking
one window above and below. Loading can resume once a finger lifts and the glide slows to half a window per second.
The viewer waits for scrolling to stop before changing the layout. The first bytes identify the image format. All are made
in the size shown, row by row: smaller by the average, larger between four pixels. If the page gave no size it is laid out once more, and what was at the top stays there.
The pixels lie behind the page, 7.6 MB; what was unseen for longest goes first, and if that is not enough a picture is made less fine.

For `object-fit: contain`, the cache sizes the bitmap to the image within the box, excluding empty margins.
For `cover`, it keeps enough pixels for the crop. Shared pictures use the largest scale needed nearby.
Zooming in can request a higher resolution. The download size still depends on the sources the site offers.

Isolated pages get copies of decoded `img` pixels for the current document, matched by `srcset` or `src`.
This path does not yet cover CSS backgrounds, inline SVG elements or new URLs introduced only by scripts.
Run `node test/picture-fit.js` for cache sizing and `node test/boxview.js` for isolated painting.

The decoder checks lengths, checksums, sizes and palettes. Broken images, AVIF and insecure HTTP images on HTTPS pages stay gray.
Supported inline `data:` images include PNG, JPEG and SVG.
Not fetched are boxes of 1 x 1, which only count visitors. At most 128 pictures are asked for on a page, and after three failures in a row no more.
For `srcset`, the browser chooses the smallest adequate width or pixel density, or the
largest available candidate. It treats `src` as the default 1x choice for density lists.
Width selection uses the viewport. `sizes`, picture `<source>` and `loading` remain unsupported.
Run `node test/srcset.js` for selection tests.

| kind | what is read | what is not | memory while it is made |
|---|---|---|---|
| PNG | all colors and depths, interlaced ones | more than 4 million pixels, color profiles | a row; interlaced 4 bytes a pixel |
| JPEG | baseline, progressive, gray, YCbCr and RGB in any halves, restarts, turned by EXIF | CMYK, 12 bits, arithmetic coding, color profiles | a row of blocks; progressive 3 bytes a pixel (4:2:0) or 6 (4:4:4) |
| GIF | the first picture, interlaced ones, holes | the others: nothing moves | 1 byte a pixel |
| WebP | lossy, lossless, alpha, of a moving one the first | the others | lossy 1.5 bytes a pixel and 1 for alpha, lossless 4 to 8 |
| SVG | path, rect, circle, ellipse, line, polyline, polygon, g, use, symbol, viewBox, transform, fill, stroke, opacity, currentColor, `<style>` with a name, a class or an id; as a file or in the page | text, pictures in it, clip paths, masks, patterns, filters, dashes, markers, motion; a gradient is its first color | 4 bytes a pixel shown |

A JPEG that is shown small is made from the long waves of its blocks only. The page and the picture that is made share
16 MB, half a megabyte of it to paint in: a progressive JPEG or a WebP of 4000 x 3000 does not fit and stays gray, a baseline JPEG does.
All say PAUSE every row or so, and an SVG between its elements and in its rows, so the page can be moved meanwhile.
1000 x 700 on one core, the emulated phone and web-os on a Mac: JPEG 55 and 31 ms, progressive 77 and 51, WebP 112 and 78, lossless 72 and
55, a drawing of 120 shapes 62 and 77. The real phone was not measured.

**What it does not do.**

- Grids: no names of lines and areas, no heights by `grid-template-rows`, not `dense`; at most 64 columns, without sideways scrolling: too wide ones get narrower.
- A box lower than what is in it grows, unless it cuts off; what has `overflow: auto` grows too and does not scroll by itself.
- `relative` in the middle of a line moves letters only up and down. A window that covers all the glass (as a cookie question does) is left out on long pages.
- One radius for all round corners of a box; 50% makes a pill, not an ellipse. A soft shadow has square corners before it gets soft: seen at pills.
- Only the first shadow and the first picture behind a box, no `inset`, no `background-size` in pixels. Radial, conic and repeating gradients are their first color.
- `content` only as text, no `attr()` and counters. No animation; an icon made by a mask shows nothing. `opacity` composites a box and its contents together in the paint strip. Fixed or sticky descendants painted in separate passes and rounded clipping at group boundaries have limitations.
- No AVIF, no `data:` pictures, no motion in pictures; an SVG that needs text, masks or clip paths looks wrong. No colored emoji.
- More than 30 boxes in each other, hex: from there on only the text.

**How good.** `test/layout.js` asks headless Chrome for each box and each line of our pages in `test/layout`, at 360 and 500 pixels, with a font
made by the test. All are within 2 pixels, plus 1 for each 400 down the page (4 for `old.htm`, without a doctype). 455 broken pages
(cut, shuffled, with rubbish in them, thousands of levels deep) give no fault, no endless loop, an empty stack. Saved real pages, kept in
build/, have no line over another and about Chrome's height. `layout.js looks` compares the pixels of 21 boxes with Chrome's. `test/png.js` compares 555 pictures with node's pixels and tries 600 damaged ones;
`test/kinds.js` makes JPEG, GIF, WebP and SVG pictures, compares them with Chrome's pixels, and tries 700 damaged ones of each;
`test/get.js` types the lines above at the phone's prompt, with https servers of its own; `test/loading.js` scrolls, taps, goes back and closes while its server holds a picture or a page back; `test/pictures.js` says which ones a page asks for; `canvas.js` and `tiles.js` look at them on the glass.

**How fast**, milliseconds, one page after another, QEMU and Node on a Mac that had other work; the phone is not measured:

| page | nodes | arm64: parse, layout | web-os: parse, layout | behind the page |
|---|---|---|---|---|
| Hacker News | 1204 | 0.5, 9 | 13, 42 | 34 KB |
| Lobsters | 2260 | 1.1, 18 | 16, 50 | 50 KB |
| berrry.io (Tailwind) | 480 | 0.3, 12 | 8, 39 | 20 KB |
| Wikipedia, "Forth" | 5975 | 5.6, 55 | 37, 126 | 157 KB |

Positions, grids and looks came later than this table. Best of 20 layouts on arm64 in QEMU, against the browser before them: pages that use none of it
-35 to +4%, Lobsters +12%, Wikipedia +16% (it has all of it, and 150 nodes more for `::before` and `::after`).
In web-os the first page takes three to four times as long, as it is compiled on the way. On large sheets most time goes to finding the rules of
each node, else to the lines. "Behind the page" are nodes, styles, boxes and lines.

### Scripts

`SCRIPTS` is the switch: 0 no script runs, 1 those of pages on our own disk, and so it begins, 2 those of the network too, but
only in a box of `web/pageinside.fth`, behind the wall of ISOLATION.md (`web/boxview.fth`: the box paints the page, fingers and keys go in;
without it they do not run), 3 all of them here, for tests: then a fault in the engine is a fault in the system. A network form in mode 2 also gets a box so the DOM can handle its fields without a page script. Without memory
for the engine (`JS-AT JS-ROOM`, set by whoever loads the files) none runs either.

    2 SCRIPTS !                        from the next page on
    .CONSOLE                           what the scripts have said, and their errors
    S" document.title" JS-ASK          runs that in the page at hand, and says what comes out

The experimental Minesweeper and Notepad links on Start open berrry.wine.
On an HTTPS page, choose **Menu > Site login > Run app** when no login site is selected.
This runs scripts in an isolated copy of the current document with a 90-second
script budget and a 100-second CPU limit per message. It leaves the login setting
alone. Navigating away ends the selection. Ordinary pages keep the default limits.
Large programs can still take several minutes to load and many seconds to repaint.
For Run app, the viewer allows up to 64 ms for a strip of pixels. It keeps
the last image of a matching GPU tile when a repaint is late and updates
the oldest visible tiles first. Input retains its usual 16 ms deadline.
The viewer checks for requested animation frames at 60 Hz and polls idle
pages at 32 Hz. The observed frame rate depends on how much work each turn
does. Appending text to an already populated hidden log can skip layout
until the log is shown.

On phones with the GPU viewer active, Run app can use WebGL 1 on HTML
canvases. The isolated page sends commands to the phone's GPU driver.
The viewer copies rendered pixels back into the canvas for composition
and drawImage. This path has no WebGL 2 or direct display of GPU buffers.
A single upload or readback through the page port can carry up to 8 MiB.

Run app accepts same-origin fetch responses of up to 12 MiB when the host
JavaScript arena is idle and large enough. Above the usual 4 MiB buffer
minus 8 KiB, the isolated page reserves the final byte string in its heap.
The host checks the origin, page generation and destination bounds before
copying. Script downloads still use the smaller limit. Each response must
fit in available memory, including any ArrayBuffer the application creates.

Isolated pages have a 32 MiB pool for 2D canvases, backed by physical pages on demand. OffscreenCanvas uses
the same pool for detached 2D drawing surfaces. Transfer to workers is
unavailable. Run `node test/wine-height.js` to check
nested flex sizing. To test the berrry.wine desktop, run `node test/wine-home.js --capture`
once with network access. This saves the public HTML and versioned desktop scripts in
`build/wine-home.json`. Run `node test/wine-home.js` to replay them offline on ARM.
The test checks desktop icons, a portrait canvas, a 32 MiB typed array and the Start menu.

For the full Notepad launch, run `node test/wine-home.js --capture --notepad`
once, then `node test/wine-home.js --notepad` to replay it. This stores
the public page, scripts, Wasm, fonts, help files and executable in
`build/wine-notepad.json`. The site's own launcher handles the
`?app=notepad` link. The test taps the page and sends browser keys,
then reads the Windows edit buffer to check typing and Backspace.
The phone keeps up to 64 pending keys while a focused page is busy.
Closing the keyboard or leaving the page clears that queue.

For Minesweeper, run `node test/wine-home.js --capture --minesweeper`
once, then `node test/wine-home.js --minesweeper` for offline ARM replay.
The test launches the site's `?app=winmine_wep` page, counts the 64 raised
cells on the logical canvas and taps the zoomed board in phone coordinates.
It checks that cells open after the page has been busy during the tap.
The viewer queues finger events while a page is busy and combines consecutive
moves, preserving the release before the tap. Switching pages clears the queue.

### WebAssembly on ARM64

#### Standalone phone REPL

`INCLUDE /wasm.fth` loads the phone commands. Each `WASM-LOAD` starts a
fresh isolated Forth interpreter with a private dictionary and up to
512 MiB of sparse linear memory. It closes the previous instance.
The phone file reader accepts modules up to 4 MiB. Physical memory is
allocated as pages are touched. Run trusted modules only. Validation
and import handling are incomplete.

With the optional Wine and Notepad files described below, use

```forth
INCLUDE /wasm.fth
S" /web/wine.bin" WASM-LOAD
S" /web/app.exe" WINE-LOAD
WINE-EDIT
S" WASM: get_focus_hwnd get_focus_hwnd WASM-RESULT ." WASM>
S" Forth!" WINE-TYPE
S" 8 WE-KEY" WASM>
WINE-TEXT
WASM-CLOSE
```

This exercises Notepad's EDIT control through Wine. Backspace removes
the exclamation mark. The interface is text only. The small Forth host
provides window geometry, acknowledges surface operations and returns
zero for other unimplemented imports. For headless CPU tracing, use
`WINE-RUN` in place of `WINE-EDIT` for one block and then e.g.
`S" 7F WINE-STEP" WASM>` for 127 more. Both print EIP, ESP, EAX, ECX and EDX.

`WASM>` evaluates a line in the isolated REPL. For another module, send
`WASM-ARG` once for each i32 argument in order, then e.g.
`S" run" WASM-CALL` and `WASM-RESULT` for an i32 result. For repeated calls, `WASM: run`
binds the export index in a normal Forth word named `run`. This avoids
a name lookup at each call. The module's operand stack persists between commands. Use `WR-RESET` to discard it.
The host callback in `'WASM-HOST` receives the import index, address of
16-byte slots, argument count and result count. It writes results over
the arguments and must finish before another export call.

`web/waread.fth` reads signatures, exports, tables, globals and segments.
`web/wadecode.fth` decodes a function on first use. `web/warun.fth`
caches its records and eligible compiled words and routes direct calls,
indirect calls, growth and data operations in Forth. The standalone
runtime and browser share `web/waops.fth`. The standalone runtime
needs no browser or JavaScript engine. It supports one memory and one
function table, with a limit of 256 nested calls. Its instruction budget
throws `-458` on long calls. The browser still uses its own JS loader.

#### Direct i32 compiler

On ARM64, `web/wasm.fth` can compile a binary module directly into a Forth
CODE word. A trusted caller at the phone prompt can load the compiler with
`INCLUDE /web/wasm.fth`. These words work without the browser or JS engine.

```forth
WASM-WORD      ( module-address byte-count function-index -- xt )
WASM-INSTANCE  ( module-address byte-count -- instance )
WASM-FUNCTION  ( instance function-index -- xt )
WASM-RUN       ( argv argc memory byte-count xt -- i32 )
WASM-HOST-RUN  ( argv argc memory byte-count xt host-xt -- i32 )
```

Function indices start at zero and include imports. `WASM-WORD` creates a
fresh instance. To share globals between several words, call `WASM-INSTANCE`
once and `WASM-FUNCTION` for each function. Keep the module bytes unchanged
until the last function is compiled. Supply arguments as cells
and allocate linear memory in whole 64 KiB pages within the module's limits.
Use zero for both memory arguments if the module has no memory. An import
calls the supplied Forth word with `( argv argc import-index -- i32 )`.
Return zero for a void import. Each interpreter has one scratch frame, so
the callback must finish before starting another native invocation.
Unsupported input throws `-456`. A bounds trap throws `-457` and preserves
stores that completed before the trap.

Native entry points accept i32 arguments and return one i32 or void.
Inside a word the compiler handles i32 and i64 locals, integer arithmetic,
comparisons, shifts, rotates, i32 globals and checked memory operations
up to 64 bits. It also handles f32 and f64 locals, constants, loads,
stores, comparisons, addition, subtraction, multiplication, division,
abs, negation, square root, integer-to-float conversion, promotion,
demotion and reinterpretation. Operations such as i64 division and
float-to-integer truncation still use the mixed executor.

The browser compiler can inline scalar helpers with up to 61 mixed
arguments and one result, subject to the enclosing word's limits.
These helpers use full-width argument slots. The compiler preserves
all 64 bits of each live operand across imports and watchdog checks.
Control flow includes select, if/else, blocks, loops, branches and
return. The compiler lowers `br_table` to a bounds check and a
jump table with up to 256 cases plus a default. If a branch carries a
result, every target must take it in the same register as the source.
Every 1,024 loop entries it returns
to Forth. The browser checks the script watchdog there. Standalone calls
throw `-458` at 1,048,576 loop entries to bound runaway code.

The standalone reader accepts up to 256 types, 256 functions and 256
i32 globals with constant initializers. The browser passes the compiler
tables of function offsets and types for larger modules. That lets the
compiler follow direct calls without decoding unrelated functions.
The ARM64 compiler handles signed and unsigned i32 division and remainder.
It checks for zero divisors and signed division overflow before executing
the hardware divide. The remainder of INT_MIN divided by -1 is zero.
Aligned i32 atomic loads and stores use LDAR and STLR after bounds and
alignment checks. Limits include 2,048 bytes per body, 64 live local slots, 15 operand
registers and 32 nested control frames. Branches with unsupported dead
tails, recursive calls and indirect calls still need another execution path.

In an isolated ARM64 page, modules with more than 256 functions compile
on first use. The Forth dispatcher in `web/wabridge.fth` first tries
to inline the function's callees. If that fails, it can compile the
caller as a separate ARM64 word with a resumable entry after each call.
Other bodies run as decoded instructions on the same Forth stack.
The module shares code and numeric handles across instances. Each instance
supplies its own globals, memory, table and imports.

`WB-FLY` in `tools/wasm-calls.s` runs compiled direct, indirect and
tail calls. It reserves room for up to 64 nested native return pairs.
Calls and loop entries share a budget of 1,024. A loop checkpoint can
resume directly while less than four milliseconds have passed since
the last watchdog check. Cold targets, a due check or a full private
return stack transfer control to the Forth dispatcher.

The dispatcher keeps 256 validated target headers in the private page
context. Each binding gets a new tag, including after a nested export.
The table is cleared before a tag repeats. An indirect call always
reads the current function table and checks the signature first.
The browser calls JS for host imports and for storage requests such as
growing memory. A reentrant export gets a separate stack. Suspended
frames contain offsets so they survive resizing the decoded program.
The page reserves up to 4 MiB for 8,192 inline words and another 4 MiB
for 4,096 separate words.

For smaller modules the first instance runs a Forth compilation pass
over the defined functions. Each supported body gets an ARM64 word.
Compiling one function can fail independently of the others. Unresolved
functions can still compile on demand.
The browser uses JS for the WebAssembly API. For modules with function imports and no
linear memory, compiled code can invoke a JS import and resume in ARM64.
The compiler and the Forth register machine share i32 global storage.
For other functions the browser can lower i32
control flow, memory, globals and calls to a Forth register machine.
The program buffer doubles when needed, up to 16 MiB per instance.
Suspended frames keep offsets so calls can resume after a resize.
A branch table can have up to 65,535 explicit labels and one default.
Two i64 loads followed by equality or inequality can use four adjacent
i32 slots when only address arithmetic separates the loads. Each load
checks its own bounds before reading. Other mixed cases use the wide loop.

On the first internal call to an unresolved helper, the register machine
tries to compile the helper directly from the module bytes. It caches a
native handle in the instance's function table. These calls pass raw i32
arguments, linear memory and globals between Forth and ARM64 without a
JS call. Imports and unsupported helpers return to the browser for dispatch.
On ARM64, WM-BURST executes up to 31 simple operations between Forth
dispatches. The register machine checks the watchdog at least every
2,048 instructions on ARM64 and every 1,024 on other targets.

For mixed types, JS decodes bodies and packs their instructions
into fixed-size records. The Forth words in `web/waops.fth` execute them
using 16-byte slots for integers, floats and SIMD values. On ARM64,
`WX-COLON` emits Forth literals and calls to known words for eligible
straight-line bodies of up to 32 instructions including the final end.
The ordinary Forth compiler generates ARM64 code at the closing semicolon.
The page caches up to 256 such words. For longer mixed bodies, ARM64
`WX-BURST` runs up to 63 operations on the same value and control
stacks. It handles locals, constants, common integer operations and
branches to empty-signature blocks and loops. It stops before a call,
a potential trap or an unsupported instruction. The Forth loop then
dispatches one instruction and checks the watchdog after at most
2,048 instructions on ARM64 or 1,024 on other targets. The assembly
source is in `tools/wasm-wide-step.s`.

The packer can link up to eight levels of direct calls into a mixed
body, with a budget of 1,024 additional instructions. It visits direct
callees before their children so one chain cannot use up the budget
before its siblings are considered. Each linked helper
has at most 768 bytes of source and 64 parameters and locals combined.
`WX-LINK` reuses argument slots as locals, clears scratch locals and
gives the callee its own control stack. `WX-UNLINK` returns the raw
result to the caller. This keeps i64 and floating-point values in
Wasm slots across calls, including calls made inside loops.

A linked helper can call an import or a function outside the linked
tree. Only that call leaves the Forth loop. Each active invocation
stores its own parent frames as slot counts and program indices.
`WX-SUSPEND` exposes the current stack position to the browser and
`WX-CONTINUE` rebuilds the frame addresses from the current buffers.
An import can therefore reenter the instance without overwriting the
suspended caller's frames. For imports taking up to four i32 arguments
and returning i32 or nothing, the mixed and register loops pass slot
values directly to a JS call without building an argument array.

Mixed bodies also call ahead-of-time ARM64 words directly. For a direct
call the packed instruction contains a handle. For an indirect call
`WX-TARGET` checks the current table slot and signature before loading
the handle. `WX-NATIVE` copies i32 operands into the native locals and
returns the result to the mixed stack. `WX-NATIVE#` counts entries,
including calls that trap. No JS argument array is created on this path.

The i32 register machine resolves indirect calls against the current
table and checks the target signature. Direct and indirect tail calls
reuse the current frame in both the register machine and standalone
Forth. Mixed-type and unresolved tail calls use a JS trampoline to
keep call depth constant. JS also dispatches unlinked mixed-type calls
and imports and manages memory growth and data segments.

This is an experimental subset. Validation
is incomplete. Shared memory supports a single execution thread. The page
has integer Atomics operations for that thread. Blocking waits, worker
synchronization and some SIMD operations are unavailable.

Run `node test/wasm-browser.js arm` to exercise the browser API. To link an
existing compatibility binary with test imports and call a real Wine export,
set `WINE_WASM` to its path and run `ONE=responsive node test/pageinside.js`.
Add `WINE_EXE` pointing to a PE32 file to check the loader's entry point
against the executable header. The test compares the instruction pointer,
stack pointer and three general-purpose registers with Node's WebAssembly
engine after requesting one guest block and then 127 more. For longer
runs such as Minesweeper, set `WINE_LONG=1` to compare through 3,000
requested blocks in five batches. Both engines
use dummy host callbacks, so an app can exit early.

For the Notepad edit test, set `WINE_EXE` to the Windows Notepad PE32
fixture and add `WINE_NOTEPAD=1`. The host in `tools/notepad.js` keeps
window rectangles and memory-backed graphics surfaces for a 360 by 720
desktop. The test compares guest registers through 601 requested blocks,
checks that two windows were created and presents the window on a canvas.
It sends a tap through the page input port, checks for a keyboard request,
types `Fortx`, Backspace and `h`, then checks the guest text and canvas.

#### Offline Notepad on the phone

To include your local copies of the Wine module and the matching Notepad
executable in a development RAM image, build with both paths set.

```sh
WINE_WASM=/path/to/runtime.wasm NOTEPAD_EXE=/path/to/notepad.exe sh phone/build.sh
```

Boot `build/nc.img` and use the phone prompt.

```forth
INCLUDE /web.fth
INCLUDE /web/notepad.fth
NOTEPAD
```

The launcher opens an isolated page and supplies two files from the RAM
disk. Startup can take several minutes. Tap the white paper to open the
phone keyboard. Each printable key, Enter or Backspace sends a Windows
character message to the focused edit control. The host draws the title
and text over a snapshot of Wine's window surface. The guest owns the text.
The current view shows the last ten wrapped lines and reads up to 4,095
bytes. Menus, file operations, selection and mouse positioning are
unimplemented. Closing the viewer discards the document.

This is a local development launcher. The online berrry.wine desktop uses
its own host. Normal phone builds omit the launcher and the two binaries.

#### Wine OpenGL probe on the Nexus 5X

Use the same optional RAM image. To check startup with a different local
PE32 file, set `WINE_PHONE_EXE` instead of `NOTEPAD_EXE` when building.
From a fresh prompt, load the page and run the graphics probe.

```forth
INCLUDE /web.fth
INCLUDE /web/notepad.fth
INCLUDE /web/winegl.fth
NP-START
WQ-SETUP
0 WQ-DRAW WQ-READ
1 WQ-DRAW WQ-READ
WQ-TIME
WQ-RATE
NP-CLOSE
```

The two reads should print `FF0000 FF` and `FF FF0000` in hex. Wine's
OpenGL encoder consumes a client vertex array and emits either six packed
vertices or four polygon vertices. The probe copies the record from the
isolated page, checks its layout and builds an Adreno mesh. It supports
one identity-transformed quad and a 2 by 1 RGBA texture. The probe bypasses
the online desktop and its GPU stream consumer.

Both timing words print elapsed ticks and ticks per second. Multiply the
frame count by ticks per second and divide by elapsed ticks to get FPS.
`WQ-TIME` generates six fresh draws with alternating texture coordinates.
`WQ-RATE` measures 120 presentations of the last record, excluding Wine.

For a separate executable startup check, run `WQ-START` in place of
`NP-START`, then `WQ-STEP` for each additional 128 guest blocks. The
numbers are EIP, ESP, EAX, ECX, EDX and the Wine yield reason. Stop on a
yield or script error.

For the Quake II demo startup test, build with `WINE_WASM`,
`WINE_PHONE_EXE` pointing to the demo PE32 file, and `WINE_PAK` pointing
to its `baseq2/pak0.pak`. Use `WQ-PACK` instead of `WQ-START`. This mounts
the original archive header, directory and default.cfg at their file
offsets, with room for buffered reads. A read outside the staged ranges
fails with ERROR_READ_FAULT. The archive is about 48 MiB, too large to
include whole in the boot payload. This test exercises startup only.
The offline fixture lacks the remaining game data and renderer DLL loading.

For the live browser test, choose **Quake II demo** on Start and select
**Run app**. The default `https://berrry.wine/?app=quake2_demo` launch
reached the first level on the Nexus 5X with Wine's micro-op compiler
enabled. Use `&no-uop` for a diagnostic run with that tier disabled.
The [Wine engine proposals](WINE-ENGINE.md) cover the measured frame
intervals, tracing overhead and the x87 multiply path.

The live page requests the executable,
gamex86.dll, ref_soft.dll and ref_gl.dll itself. A 404 on the unsplit
`pak0.pak` is expected when the server stores parts. Check for successful
reads of `.part000` and `.part004` before diagnosing the archive as missing.
The Wine log reports scheduler slices and a window count. Measuring game
FPS requires counting presented frames after a window opens.

The optional ARM browser integration test loads the unmodified
`?app=quake2_demo` page and waits for at least 24 native WebGL snapshots.
It also checks that Quake II publishes a WebGL layer and that the site's
visible 640×480 canvas contains multiple distinct color samples over time.
The emulator uses the Forth WebGL driver with simulated Adreno hardware.

Build the virtual board image with `./build.sh`. To create a local fixture,
point `QUAKE2_DATA` at an installed copy of the Quake II demo containing
`quake2.exe`, the renderer DLLs, and `baseq2/pak0.pak`. The capture downloads
the site's HTML, versioned scripts, Wine runtimes, and support files.
It reads the game files from that local directory and stages the archive
using the site's 10 MiB part layout.

```sh
QUAKE2_DATA=/path/to/Install/Data node test/wine-home.js --quake2 --capture
node test/wine-home.js --quake2
```

The first command also runs the test. To use an existing fixture, run
`WINE_FIXTURE=/path/to/wine-quake2.json node test/wine-home.js --quake2`.
The JSON contains `app: "quake2_demo"`, the page `html`, a `files` map of
script names to source, and an `assets` map of request paths to base64
responses. Keep the fixture and generated inputs out of version control.
The default fixture is `build/wine-quake2.json`. Replay is offline and uses
a test-only copy of the virtual boot image with a 512 MiB box pool in a
1 GiB emulator. Set `VIRT_IMG` to select another virtual boot image.

Add `--play` to select **Game → Easy** with two Enter events and check
for changing pixels. The loading console can satisfy that smoke test.

Run `node test/wine-home.js --quake2 --gameplay` to verify the first
level. This mode uses the normal keyboard path to start the demo and
type `+right` and `-right` in the Quake console. It samples the center
of successive WebGL frames to confirm that the world changes while
turning and settles afterward. It uses the same offline fixture and
requires no changes to the game or page.

The demo's mip-filtered gameplay shaders use
`OES_standard_derivatives` and `EXT_shader_texture_lod`.
The boxed page presents Wine's detached WebGL canvas through a pixel
snapshot. That copy waits for drawing to finish before the 2D compositor
can use the pixels. `readPixels` also waits for rendering.
The emulator check does not measure physical Adreno frame rate.

For the ARM emulator, set `WINE_GL=1` alongside `WINE_WASM` and `WINE_EXE`
when running `ONE=responsive node test/pageinside.js`. This checks Wine's
software pixels and the packed vertex data. GPU readback requires the phone.
For the executable startup test set `WINE_PAK` with `WINE_WASM` and
`WINE_EXE`. The emulator reads the staged ranges while the reference
engine reads the full archive. `node test/winefiles.js` exercises handles
and partial reads without any external fixtures.

`web/domjs.fth` is the larger part, in JavaScript: events, timers, forms, history, URL, fetch and all that has no need of Forth.
`web/dom.fth` has what it calls: small words for the tree (which is that of `change.fth`), the layout, the clock, the keyboard. A node is a
host object with a handle; each word looks at what it is given, and a script never sees an address.

What happens when: all that a script has to hear about waits in the viewer's loop, and is told while no other script runs: fingers and keys
first, then an answer of the network, scripts of the page in their order, timers, scrolling, a frame. The engine runs in the main program, and in its PAUSEs, every
4 ms, the viewer has its turn as while a page loads: the page can be scrolled and left while a script runs. A script ends
after `SPENT` ms (10 seconds), or when somebody wants to go elsewhere. What it threw goes to the console, and the page goes on.
A finger that a page listens to (touchmove, pointermove) waits up to 200 ms for its answer before the page moves; other pages do not wait.

When a page is left, its scripts, timers and requests end, and the engine's memory is given back at once: there is nothing to look through.
A page that comes back by the back button begins again. A node lives as long as it is in the document or a script can reach any node of its tree.

Requests: one at a time, before the pictures. All that a page may ask of the world is in `ASK-NET`, whether it may see the answer in `MAY-SEE?`: what
is from elsewhere needs the header `access-control-allow-origin`. A request to elsewhere that a browser would have to ask for first (another method, own headers, JSON) is refused.
A page from the network gets nothing from `http://disk` or this machine, one that came over https asks nothing over http. Picture, script and page API requests carry no browser cookies.

### Responsive scripts and text

`matchMedia` supports range expressions, nested conditions, viewport units, aspect ratios and
resolution. Registered lists receive change events on viewport updates when their result changes.
The DOM tests include synthetic viewport transitions for direct and isolated pages.

`TextDecoder` supports chunked UTF-8, UTF-16LE, UTF-16BE and Windows-1252 with fatal error
handling and byte-order marks. `TextEncoder.encodeInto` writes complete UTF-8 characters.
`scrollWidth` and `scrollHeight` include descendant layout records, even when a
zero-height parent clips the content. They reflect the browser's fitted layout widths.
Run `node test/dom.js arm encoding media-queries media-resize overflow-size`.

The JavaScript engine supports `Uint8Array.fromHex`, `toHex` and `setFromHex`.
Run `node test/js262.js js arm test/js262-hex`.

### Phone forms and storage

The start page includes [berrry.io](https://berrry.io/). The native utility sheet avoids a compiler timeout that previously blocked the mobile menu.
Run `MENU_HTML=path/to/saved-home.html ONE=responsive node test/pageinside.js` for a saved
berrry.io homepage. This offline test omits the analytics script and checks the menu opens
with a positive height and closes on the next click.
On the phone, open an HTTPS page, choose **Menu > Site login**, check the displayed host and tap **Allow**.
In the default script mode this runs network scripts in a box only on the selected origin.
The menu supports addresses whose host and port fit in 24 characters. **Clear login** removes the selection and cookies.
The REPL also accepts a site directly.

    INCLUDE /web.fth
    S" https://berrry.io/" LOGIN-SITE .
    S" https://berrry.io/login" S" OPEN-TYPED" WEB-RUN .

A successful selection prints `-1`. Selecting a site clears the previous jar. `FORGET-LOGIN` clears it and disables submission.
This is experimental. Use test accounts. Only a boxed page of the selected origin can submit a URL-encoded POST to that same origin,
with a recent tap or key and a nonempty body shorter than 8192 bytes. A 301, 302 or 303 can continue as GET. The browser never retries the POST.
When a site can run boxed scripts, a form gets a box even if the page has no scripts.

Top-level verified HTTPS navigations can keep up to eight host-only Secure cookies with explicit Path=/.
Session cookies, Max-Age and standard GMT Expires dates from 1970 through 2099 work. Domain, Partitioned and SameSite=Strict are unsupported.
There is no document.cookie interface. This does not implement general authenticated fetch, SSO or durable login.

Web Storage survives navigation while the browser house stays in RAM. localStorage is shared by origin,
sessionStorage by origin and tab. Closing a tab releases its session. The table holds 512 KiB total
with at most 128 KiB of encoded data per record. Nothing is saved to flash. Clearing cookies leaves Web Storage untouched.

Run `node test/login.js`, `node test/boxview.js`, `node test/password-layout.js` and `node test/storage.js` for coverage.


Remaining gaps include workers, WebSocket, shadow DOM, `document.write` after loading and multitouch.

Tests: `node test/dom.js [js|arm|x86] [page ..]` runs small pages of `test/dom/pages.js` in an emulator, with a network of its own
(`test/dom/server.js`, `test/dom/net.fth`), and compares what they log and the tree at the end with what headless Chrome gave
(`test/dom/chrome.json`, made by `test/dom/chrome.js`); `test/dom/hostile.js` has pages that loop, flood, nest, and leave while
they work. What differs for a known reason is in `test/dom/known.json`. `HAND='words'` runs words of your own in place of the pages.

## Data

As first planned; built are: styles of 84 bytes, hex, rules of 14 and their settings, gone after LAYOUT, and one list of records of 14 bytes for boxes,
pieces of lines and pictures together. So a line needs not be laid out again when it is painted.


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
| pictures | headless Chrome, node's zlib | made by the tests |

Every stage can print its result as text, so no test needs a picture. Layout may differ by a few pixels: other fonts.

To read for ideas: BearSSL (TLS without allocations), TweetNaCl, stb_image, litehtml. Links and NetSurf are GPL, we are
MIT: ideas only, no code.

## Order

Steps 1 to 5, the framebuffer and the better font of 6, 7, and flexbox and tables of 8 are built.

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

### Timing a Minesweeper tap on the phone

With the phone reserved as WEB and the winmine_wep sample running in
the REPL's NEW-BOX, run `node tools/mine-tap.js WEB 54 272 202 272`.
Each pair is a tap in CSS pixels and plays the current game. The example
coordinates are for the 360 by 592 portrait page on the Nexus 5X.

The probe maps the tap through Wine's presentation transform and checks
the corresponding 16 by 16 cell on the logical canvas after release and
up to eight more page turns. The first sample runs on one REPL line.
Later samples include USB round trips. This measures the first observed
pixel change and excludes display scanout. An unchanged cell gives a
nonzero exit status, including when the cell was already open. The
quantum is Wine's block budget at the start of each tap. The probe
leaves that setting alone.

For panel timing, load `tools/mine-latency.fth` before `SHOW-APP` and
wait for the board to appear. The following test **starts a new game
for each sample**. It uses the portrait winmine_wep page at 360 by 592
CSS pixels, with the Nexus 5X panel at 1080 by 1920.

```
node tools/mine-reaction.js WEB --reset 10
node tools/mine-reaction.js WEB --reset 10 80
```

The probe taps the face and waits for the guest to return to its idle
message loop (yield reason 7). It presses the top left cell for one
viewer poll or for at least the requested number of milliseconds. The
phone times the first change to the white bevel in the display buffer.
The JSON reports elapsed milliseconds from press and from actual
release. It checks that each closed cell opened. A change while held
can give a negative release time. USB round trips, sensor acquisition,
panel scanout and completion of a group reveal are outside this measure.
Test consecutive taps on the same board separately to see the effect
of an unfinished redraw.

To include play while a new game is still settling, run
`node tools/mine-reaction.js WEB --paired 32` on the same board. This
**resets the board for every measured tap**. An initial untimed tap opens
the first cell if necessary. The phone runs groups of four trials
with minimum delays of 333, 1500, 1500 and 333 ms between scheduling reset
and scheduling the first cell. It checks for a released finger, an empty
input queue and a closed cell before each press. The JSON records the
actual delay between touch downs and gives separate statistics for the
two groups. Each sample ends at the first changed bevel on the panel.

The count must be a multiple of four from 4 to 128. Let the sequence end
before leaving the viewer. To cancel, run
`node tools/phone.js run WEB 'HEX MINE-PAIRS-STOP'`.

### Check what the phone actually displays

To show a prepared Run app page after the REPL checks, load
`tools/show-app.fth` with `node tools/phone.js run WEB tools/show-app.fth`.
Run `SHOW-APP` at the phone prompt while the current document still owns
NEW-BOX. This hands the existing page to the viewer on its first turn.
The viewer takes touch input until Close and the USB prompt remains
available. The page now belongs to VIEW-BOX, so run the NEW-BOX timing
probe before this handoff.

Use `node tools/panel.js -n WEB > build/panel.ppm` for a 180 by 320
sample of the Nexus 5X display buffer including the browser toolbar.
The tool samples every sixth pixel and sends six bits per channel.
This catches missing repaints and misplaced controls that a read of the
game canvas alone would miss.
