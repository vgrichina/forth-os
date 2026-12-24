\ classes.fth: the common classes of Tailwind, for css.fth, see ../BROWSER.md. Many pages have no other style, and it comes from a
\ script, which we do not run. If a page names that script, these count, before its own sheets. Needs css.fth.
HEX
-1 OF-PAGE !
NATIVE-ON
: CLASSES-TEXT ( -- a u ) S" *{box-sizing:border-box;border:0 solid #e5e7eb}body,h1,h2,h3,h4,h5,h6,p,pre,dl,dd,hr,figure,blockquote{margin:0}html{line-height:1.5}
h1,h2,h3,h4,h5,h6{font-size:1em;font-weight:400}a{color:inherit;text-decoration:none}ol,ul,menu{list-style:none;margin:0;padding:0}
button,input,textarea,select{font:inherit;padding:0}button{background:none;color:inherit}img,svg,video,canvas{display:block;max-width:100%}hr{border-top-width:1px}
.block{display:block}.inline-block{display:inline-block}.inline{display:inline}.flex{display:flex}.inline-flex{display:inline-flex}.grid{display:grid}
.table{display:table}.hidden{display:none}.flex-row{flex-direction:row}.flex-col{flex-direction:column}.flex-wrap{flex-wrap:wrap}.flex-1{flex:1}.flex-auto{flex:auto}
.flex-row-reverse{flex-direction:row-reverse}.flex-col-reverse{flex-direction:column-reverse}.inline-grid{display:inline-grid}.col-span-full{grid-column:1/-1}
.self-start{align-self:flex-start}.self-center{align-self:center}.self-end{align-self:flex-end}.order-first{order:-9999}.order-last{order:9999}
.place-items-center{place-items:center}.justify-items-center{justify-items:center}.sticky{position:sticky}.top-full{top:100%}.z-10{z-index:10}.z-50{z-index:50}
.flex-none{flex:none}.grow,.flex-grow{flex-grow:1}.shrink-0,.flex-shrink-0{flex-shrink:0}.items-start{align-items:flex-start}.items-center{align-items:center}
.items-end{align-items:flex-end}.justify-start{justify-content:flex-start}.justify-center{justify-content:center}.justify-end{justify-content:flex-end}
.justify-between{justify-content:space-between}.justify-around{justify-content:space-around}.object-cover{object-fit:cover}.object-contain{object-fit:contain}.mx-auto{margin-left:auto;margin-right:auto}.mt-auto{margin-top:auto}
.ml-auto{margin-left:auto}.w-full{width:100%}.h-full{height:100%}.w-auto{width:auto}.min-w-0{min-width:0}.w-1\/2{width:50%}.max-w-sm{max-width:24rem}
.max-w-md{max-width:28rem}.max-w-lg{max-width:32rem}.max-w-xl{max-width:36rem}.max-w-2xl{max-width:42rem}.max-w-3xl{max-width:48rem}.max-w-4xl{max-width:56rem}
.max-w-5xl{max-width:64rem}.max-w-6xl{max-width:72rem}.max-w-7xl{max-width:80rem}.text-xs{font-size:.75rem;line-height:1rem}
.text-sm{font-size:.875rem;line-height:1.25rem}.text-base{font-size:1rem;line-height:1.5rem}.text-lg{font-size:1.125rem;line-height:1.75rem}
.text-xl{font-size:1.25rem;line-height:1.75rem}.text-2xl{font-size:1.5rem;line-height:2rem}.text-3xl{font-size:1.875rem;line-height:2.25rem}
.text-4xl{font-size:2.25rem;line-height:2.5rem}.text-5xl{font-size:3rem;line-height:1}.text-6xl{font-size:3.75rem;line-height:1}
.font-semibold,.font-bold,.font-extrabold{font-weight:700}.italic{font-style:italic}.underline{text-decoration:underline}.line-through{text-decoration:line-through}
.font-mono{font-family:monospace}.uppercase{text-transform:uppercase}.capitalize{text-transform:capitalize}.text-left{text-align:left}.text-center{text-align:center}
.text-right{text-align:right}.leading-tight{line-height:1.25}.leading-relaxed{line-height:1.625}.truncate{overflow:hidden;white-space:nowrap}
.whitespace-nowrap{white-space:nowrap}.overflow-hidden,.overflow-x-auto{overflow:hidden}.list-disc{list-style:disc}.list-decimal{list-style:decimal}
.relative{position:relative}.absolute{position:absolute}.fixed{position:fixed}.sr-only{display:none}.border{border-width:1px}.border-2{border-width:2px}
.border-t{border-top-width:1px}.border-b{border-bottom-width:1px}.border-l{border-left-width:1px}.border-r{border-right-width:1px}.text-white{color:#fff}
.rounded-sm{border-radius:.125rem}.rounded{border-radius:.25rem}.rounded-md{border-radius:.375rem}.rounded-lg{border-radius:.5rem}.rounded-xl{border-radius:.75rem}
.rounded-2xl{border-radius:1rem}.rounded-3xl{border-radius:1.5rem}.rounded-full{border-radius:9999px}.shadow,.shadow-sm{box-shadow:0 1px 3px rgba(0,0,0,.1)}
.shadow-md{box-shadow:0 4px 6px rgba(0,0,0,.1)}.shadow-lg,.shadow-xl{box-shadow:0 10px 15px rgba(0,0,0,.1)}.opacity-50{opacity:.5}.opacity-75{opacity:.75}
.text-black{color:#000}.bg-white{background:#fff}.bg-black{background:#000}" ;
: STEPS1    ( -- a u ) S" .p-~{padding:calc($*.25rem)}.m-~{margin:calc($*.25rem)}.gap-~{gap:calc($*.25rem)}.w-~{width:calc($*.25rem)}.h-~{height:calc($*.25rem)}" ;
: STEPS2    ( -- a u ) S" .px-~{padding-left:calc($*.25rem);padding-right:calc($*.25rem)}.py-~{padding-top:calc($*.25rem);padding-bottom:calc($*.25rem)}
.mx-~{margin-left:calc($*.25rem);margin-right:calc($*.25rem)}.my-~{margin-top:calc($*.25rem);margin-bottom:calc($*.25rem)}" ;
: STEPS3    ( -- a u ) S" .pt-~{padding-top:calc($*.25rem)}.pr-~{padding-right:calc($*.25rem)}.pb-~{padding-bottom:calc($*.25rem)}.pl-~{padding-left:calc($*.25rem)}
.mt-~{margin-top:calc($*.25rem)}.mr-~{margin-right:calc($*.25rem)}.mb-~{margin-bottom:calc($*.25rem)}.ml-~{margin-left:calc($*.25rem)}" ;
: STEPS4    ( -- a u ) S" .space-y-~>*+*{margin-top:calc($*.25rem)}.space-x-~>*+*{margin-left:calc($*.25rem)}" ;
: STEPS5    ( -- a u ) S" .gap-x-~{column-gap:calc($*.25rem)}.gap-y-~{row-gap:calc($*.25rem)}.top-~{top:calc($*.25rem)}.right-~{right:calc($*.25rem)}
.bottom-~{bottom:calc($*.25rem)}.left-~{left:calc($*.25rem)}.inset-~{inset:calc($*.25rem)}" ;
: COUNTS1   ( -- a u ) S" .grid-cols-~{grid-template-columns:repeat(~,minmax(0,1fr))}.col-span-~{grid-column:span ~/span ~}.row-span-~{grid-row:span ~/span ~}" ;
: COUNTS2   ( -- a u ) S" .col-start-~{grid-column-start:~}.order-~{order:~}" ;
: COLORS-TEXT ( -- a u ) S" .text-~-$00{color:#^}.bg-~-$00{background:#^}.border-~-$00{border-color:#^}" ;
: HUES     ( -- a u ) \ each from 50, 100, 200 to 900
  S" gray f9fafbf3f4f6e5e7ebd1d5db9ca3af6b72804b55633741511f2937111827
slate f8fafcf1f5f9e2e8f0cbd5e194a3b864748b4755693341551e293b0f172a
red fef2f2fee2e2fecacafca5a5f87171ef4444dc2626b91c1c991b1b7f1d1d
orange fff7edffedd5fed7aafdba74fb923cf97316ea580cc2410c9a34127c2d12
yellow fefce8fef9c3fef08afde047facc15eab308ca8a04a16207854d0e713f12
green f0fdf4dcfce7bbf7d086efac4ade8022c55e16a34a15803d16653414532d
blue eff6ffdbeafebfdbfe93c5fd60a5fa3b82f62563eb1d4ed81e40af1e3a8a
indigo eef2ffe0e7ffc7d2fea5b4fc818cf86366f14f46e54338ca3730a3312e81
purple faf5fff3e8ffe9d5ffd8b4fec084fca855f79333ea7e22ce6b21a8581c87
pink fdf2f8fce7f3fbcfe8f9a8d4f472b6ec4899db2777be185d9d174d831843" ;
VARIABLE FILL>   VARIABLE TILDE-A   VARIABLE TILDE-U   VARIABLE DOLLAR-A   VARIABLE DOLLAR-U   VARIABLE CARET-A
: +FILL    ( c -- ) FILL> @ C! 1 FILL> +! ;
: +FILLS   ( a u -- ) FOR COUNT DUP 2E = IF 5C +FILL THEN +FILL NEXT DROP ;        \ a point in a name needs a \
\ Generate breakpoint variants only for utilities actually requested by this
\ tree. Hash collisions can add an unused selector, never page text to CSS.
VARIABLE TW-PREFIX VARIABLE TW-LENGTH VARIABLE TW-ANY
CREATE TW-USED 1000 ALLOT
: TW-SLOT ( a u -- addr ) NAME-HASH FFF AND TW-USED + ;
: TW-MARK ( a u -- )
  DUP TW-LENGTH @ > IF OVER TW-PREFIX @ TW-LENGTH @ SAME? IF
    TW-LENGTH @ - SWAP TW-LENGTH @ + SWAP TW-SLOT -1 SWAP C! -1 TW-ANY ! EXIT THEN THEN 2DROP ;
: NEXT-WORD ( a u -- a u word u ) BEGIN DUP IF OVER C@ WHITE? ELSE 0 THEN WHILE STEP REPEAT  OVER >R BEGIN DUP IF OVER C@ WHITE? 0= ELSE 0 THEN WHILE STEP REPEAT  OVER R@ - R> SWAP ;
: TW-COLLECT ( -- )
  0 TW-ANY ! TW-USED 1000 ERASE
  #NODES @ 1- FOR R@ TAG-OF 1 > IF R@ S" class" ATTR-OF IF
    BEGIN NEXT-WORD DUP WHILE TW-MARK REPEAT 2DROP 2DROP THEN THEN NEXT ;
\ Only the flat, trusted rules in this file reach this reader. Preserve a
\ selector's sibling combinators and split comma lists before prefixing.
VARIABLE TW-BODY VARIABLE TW-END VARIABLE TW-START
: TW-COPY ( a u -- ) FOR COUNT +FILL NEXT DROP ;
: TW-VARIANT ( -- )
  ROOF @ >R 200 BORROW DUP FILL> ! >R
  2E +FILL TW-PREFIX @ TW-LENGTH @ 1- TW-COPY 5C +FILL 3A +FILL
  TW-START @ P> @ OVER - TW-COPY
  TW-BODY @ TW-END @ OVER - TW-COPY
  R> FILL> @ OVER - SHEET R> ROOF ! ;
: TW-SEEK ( c -- ) BEGIN P@ DUP IF OVER = 0= ELSE DROP 0 THEN WHILE P+ REPEAT DROP ;
: TW-SELECTORS ( -- )
  BEGIN PAST-BLANKS P@ WHILE
    P@ 2E = IF P+ P> @ TW-START ! IDENT TW-SLOT C@ ELSE 0 THEN
    2C TW-SEEK IF TW-VARIANT THEN P+
  REPEAT ;
: TW-RULES ( -- )
  BEGIN PAST-BLANKS P@ WHILE
    P> @ 7B TW-SEEK P> @ TW-BODY ! 7D TW-SEEK P+ P> @ TW-END !
    TW-BODY @ OVER - ['] TW-SELECTORS READING-IT
  REPEAT ;
: UTILITY-SHEET ( a u -- ) TW-LENGTH @ IF ['] TW-RULES READING-IT ELSE SHEET THEN ;
: FILL-IN  ( a u -- ) \ a sheet with these words in place of ~ $ and ^
  ROOF @ >R  800 BORROW DUP FILL> ! >R
  FOR COUNT DUP 7E = IF DROP TILDE-A @ TILDE-U @ +FILLS ELSE  DUP 5E = IF DROP CARET-A @ 6 FOR COUNT +FILL NEXT DROP ELSE
    DUP 24 = IF DROP DOLLAR-A @ DOLLAR-U @ FOR COUNT +FILL NEXT DROP ELSE +FILL THEN THEN THEN NEXT DROP
  R> FILL> @ OVER - UTILITY-SHEET  R> ROOF ! ;
: SHADES   ( a -- ) \ ten of 6 digits
  DUP CARET-A ! S" 5" DOLLAR-U ! DOLLAR-A !  S" .text-~-50{color:#^}.bg-~-50{background:#^}.border-~-50{border-color:#^}" FILL-IN
  1 DOLLAR-U !  9 FOR  6 +  A R@ - S" 123456789" DROP + 1- DOLLAR-A !  DUP CARET-A !  COLORS-TEXT FILL-IN NEXT DROP ;
: EACH-OF  ( xt a u -- )
  ROT >R BEGIN NEXT-WORD DUP WHILE
    2DUP TILDE-U ! TILDE-A ! DOLLAR-U ! DOLLAR-A !  R@ EXECUTE FILL-IN REPEAT 2DROP 2DROP R> DROP ;
: EACH-STEP ( xt -- ) S" 0 0.5 1 1.5 2 2.5 3 3.5 4 5 6 7 8 10 12 14 16 20 24 32 40 48 64" EACH-OF ;
: TW-BASE ( -- )
  CLASSES-TEXT UTILITY-SHEET
  ['] STEPS1 EACH-STEP ['] STEPS2 EACH-STEP ['] STEPS3 EACH-STEP ['] STEPS4 EACH-STEP ['] STEPS5 EACH-STEP
  ['] COUNTS1 S" 1 2 3 4 5 6 7 8 9 10 11 12" 2DUP >R >R EACH-OF  ['] COUNTS2 R> R> EACH-OF
  HUES BEGIN NEXT-WORD DUP WHILE TILDE-U ! TILDE-A !  NEXT-WORD DROP SHADES REPEAT 2DROP 2DROP ;
: TW-AT ( prefix u width -- )
  VW @ > IF 2DROP EXIT THEN TW-LENGTH ! TW-PREFIX ! TW-COLLECT TW-ANY @ IF TW-BASE THEN ;
: UTILITIES ( -- )
  0 TW-LENGTH ! TW-BASE
  S" sm:" 280 TW-AT S" md:" 300 TW-AT S" lg:" 400 TW-AT S" xl:" 500 TW-AT S" 2xl:" 600 TW-AT ;
' UTILITIES 'CLASSES !
NATIVE-OFF
0 OF-PAGE !
DECIMAL
