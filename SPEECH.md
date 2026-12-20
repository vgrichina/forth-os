# Listening and speaking: a design

Nothing of this runs on the phone yet. Two small networks from late 2026, read by Forth and a few machine code words:
one writes down what it hears, one speaks. Both without a server, English only. **Measured** here means on the Mac,
with the published files and test recordings; **estimate** means nobody has seen it on the phone.

    microphone 48 kHz                                              speaker 24 kHz
         | voice.fth                                                    ^ PCM
     16 kHz samples --> LOG-MEL --> tiny-eco --> letters           Chotu-TTS
                        100 x 80    16 blocks    25 steps/s             ^
                        a second                  |                phonemes  <-- dictionary
                                                  |                     ^
                              a note  <-----------+---> one of a list   |
                              (text)                    of commands --> SAY

## Choice

| | recognizer | synthesizer |
|---|---|---|
| first | [tiny-eco](https://huggingface.co/n4ze3m/tiny-eco): 9.9 M numbers, 10 MB | [Chotu-TTS v0.3](https://huggingface.co/KingNish/Chotu-TTS-v0.3): 0.8 M, 1 MB |
| why | one pass, no loop with a decoder; blocks of plain matrices; its reader is written down for people who port it, with test data | sound comes in pieces while it computes; 8 voices; matrices and one inverse FFT |
| multiplications for a second of speech, measured | 208 million | 250 million |
| result, measured | 5.6 % words wrong, 200 recordings | 93 of 97 words come back right through tiny-eco |
| licence, code and weights | Apache 2.0 | Apache 2.0, says its card; there is no LICENSE file |
| if it is not good enough | Everyday Talk v6 from the same place: same blocks, 14.9 M, for microphones | Paradee-8M: same phonemes, better voice, 3 times the work |
| without any network | - | our own formant voice, built first |

Both are new and by single authors, so the files we use are kept by checksum.

How it does when things are not ideal (tiny-eco int8, best piece per step, 150 recordings, measured):

    as recorded                      4.7 % wrong        noise 20 dB below the voice    6.1 %
    10 times quieter                 4.7 %              noise 10 dB below             11.4 %
    100 times quieter                6.0 %              noise 5 dB below              20.0 %

That is people reading books. Of real conversation even the version for microphones, Everyday Talk v6, gets 30 % wrong,
says its author. So notes will have mistakes, and the sound is always kept beside the text.
int8 costs nothing (5.62 and 5.64 %). The small extra network of tiny-eco (its "head")
gained nothing here alone, so it comes later, with the word list and the table of word pairs (10 MB).

**Commands** are easier. We do not read and then compare, but ask which phrase of a list fits best. 400 recordings
of single words, 8 in the list, measured:

    read freely                                              87.3 % right
    best of the list                                         96.3 %
    only if it fits nearly as well as the free reading       91.8 %, wrong 0.8 %, the rest "say it again"
    a word that is not in the list is then taken for one      0.8 %

## What else there is

Words wrong, as published, percent. "7 sets" is the mean over the seven public English sets of the Open ASR Leaderboard as
[Phonon Nano's card](https://huggingface.co/FermionResearch/Phonon-Nano) and tiny-eco's give it. The others used other sets: do
not compare them closely.

| recognizer | numbers, file | wrong | live | made of | licence of the weights | |
|---|---|---|---|---|---|---|
| keyword networks ([list](https://github.com/google-research/google-research/tree/master/kws_streaming)) | 10 K to 750 K | 1.6 to 4 of 12 words | yes | conv, GRU | Apache 2.0 | fixed words only, must be trained |
| [sanoASR](https://huggingface.co/ampixa/sanoasr) 2M, 5M | 2.6, 6.7 MB | 11.3, 6.7 LibriSpeech | yes | Zipformer, transducer | Apache 2.0 | 214 M a second; only learned from audio books |
| [Phonon Nano](https://huggingface.co/FermionResearch/Phonon-Nano) | 8.4 MB | 14.6, 7 sets | no | not told | own, limits for firms | closed format |
| **tiny-eco** | 9.9 M, 14.6 MB | **11.4, 7 sets**, with its word lists | 1.2 s behind | Conformer, CTC | Apache 2.0 | |
| [Whistle](https://huggingface.co/Cactus-Compute/whistle) | 16.9 MB | 16.0, 7 sets | no | attention, decoder | Apache 2.0 | 7 languages |
| [Earlybird](https://huggingface.co/sahilmahendrakar/Earlybird-29M) | 29 M, 16.8 MB | 12.6 | yes | Moonshine, 4 bits | MIT | 2 x real time on a computer |
| [asr4all-s](https://huggingface.co/futo-org/asr4all-s) | 22.8 M + 5.3 M | 9.7 | yes | conv, attention, CTC | own, with ethical rules | commas and capitals; 2.4 x real time on one core of a Raspberry Pi 4 |
| [VoxNexus 24M](https://huggingface.co/VoxNexus/VoxNexus-ASR-en-24M) | 31 MB | 8.2, 7 sets | yes | Zipformer | own, needs an account | figures from Phonon's card, its own page is closed to us |
| [TinyASR](https://huggingface.co/TelegramMessenger/TinyASR) | 30 to 38 MB | 7.8 FLEURS | yes | Zapformer | GPL 3 | 75 languages |
| [Moonshine streaming tiny](https://huggingface.co/moonshine-ai/moonshine-streaming-tiny) | 34 M | 12.0 | yes | attention, decoder | MIT | |
| [Vosk small](https://alphacephei.com/vosk/models) | 40 MB | 9.9 LibriSpeech | yes | Kaldi, word graph | Apache 2.0 | a large program to port |
| [Whisper tiny.en](https://huggingface.co/openai/whisper-tiny.en) | 75 MB | 15.9, 7 sets | no | attention, decoder | Apache 2.0 | always computes 30 s |

| synthesizer | numbers, file | M a second | quality, as published | text goes in as | licence of the weights |
|---|---|---|---|---|---|
| formant voice, our own | 0 | under 5 | a robot | phonemes | ours |
| [sanoTTS heart-nano](https://huggingface.co/ampixa/sanoTTS) | 0.1 M, 187 KB | ? | UTMOS 3.9 | phonemes | GPL 3 |
| **Chotu v0.3** | 0.8 M, 1 MB | 250 measured | UTMOS 4.0 to 4.5 | phonemes (misaki) | Apache 2.0 |
| [PiVo](https://huggingface.co/empero-ai/PiVo-1.4M) | 1.4 M | ? | "metallic at times" | phonemes (CMU) | Apache 2.0 |
| [Pocket TTS](https://github.com/kyutai-labs/pocket-tts) small | 1.9 to 18 M | ? | the 18 M like the one of 100 M | text | needs an account |
| [kale nano](https://huggingface.co/KaleComputer/kale-tts-1-nano) | 7.5 M, 14.8 MB | ? | card says "draft" | phonemes | Apache 2.0 |
| [Paradee-8M](https://huggingface.co/sahilmahendrakar/Paradee-8M-v1.3) | 7.9 M, 8.5 MB | 794 measured | UTMOS 4.4 | phonemes (misaki) | Apache 2.0 |
| [Kitten nano](https://huggingface.co/KittenML/kitten-tts-nano-0.8-int8) | 15 M, 24 MB | ? | - | phonemes (eSpeak) | Apache 2.0 |
| [Piper low](https://huggingface.co/rhasspy/piper-voices) | 63 MB | 1950 measured | - | phonemes (eSpeak, GPL 3) | each voice its own |
| [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M) | 82 M | ? | - | phonemes (misaki) | Apache 2.0 |
| [Supertonic 3](https://huggingface.co/Supertone/supertonic-3) | 99 M | ? | 31 languages | text | OpenRAIL-M |

UTMOS is a network's guess of how natural it sounds, 1 to 5. Listen before believing it. We are MIT: GPL code is for ideas
only, and the models that need an account cannot be fetched by a tool.

## What the chip can do

A Cortex-A53 does 16 int8 multiplications in three vector instructions (SMULL, SMLAL2, SADALP), and 4 of floats in one
(FMLA). With loads, people measured 2.9 a clock for floats and reckon 3.3 for int8
([Dukhan, 2017](https://cs.utexas.edu/~flame/BLISRetreat2017/slides/Marat_BLIS_Retreat_2017.pdf)). So int8 is hardly
faster here: it saves memory, a quarter of the bytes.

We do not know the clock the bootloader leaves. The table takes 600 MHz and 2 a clock: 1.2 thousand million a second
for a core. Half as much again is added for all that is no matrix. At 1.44 GHz, the chip's full speed, all is 2.4 times faster.

| seconds of work for a second of speech, estimates | 1 core | 4 cores |
|---|---|---|
| tiny-eco | 0.26 | 0.08 |
| sanoASR-5M, without its attention | 0.27 | 0.08 |
| Chotu | 0.31 | 0.1 |
| Paradee | 1.0 | 0.3 |
| Piper low | 2.4 | 0.7 |
| Whisper tiny | about 23 s for any note | about 6 s |

So a command of 3 s takes 0.3 s after the last word, a note of 10 s about 1 s, and the first 0.7 s of speech are there
after 0.1 to 0.3 s. Both bars hold even if this is wrong by a factor of 3.

**Memory** would be the limit: int8 needs a byte for each multiplication. But all steps of a recording go through one
matrix before the next matrix is touched, and none has more than 102 KB. The second level cache of 512 KB holds it.

**GPU: no.** The driver only draws triangles, to pictures of 8 bits. We would need float pictures, shaders by hand and a wait
for each layer; with matrices this small the waiting eats the gain. **A57: later.** One did 11 thousand million int8
multiplications at 1.9 GHz ([paper](https://arxiv.org/abs/1709.04060)), so at the 600 MHz we would start it with it is worth
about three A53. But its supply and clock have never been switched on by us. Nothing here needs it.

`build/live/speech/bench.fth` has both kernels and measures clock, cache, RAM and 1 to 4 cores. Its 160 sums agree with
plain Forth on QEMU's Cortex-A53; a wrong register in it is noticed. Not run on the phone yet:

    CHECK-KERNELS   BENCH

## Weights

One file for each network, made by `tools/weights.js` from the published ONNX. The reader of ONNX is 80 lines of JavaScript
and works (`build/live/speech/onnx.js`). The file is used where it lies, nothing is unpacked:

    "FWTS" | version | how many | SHA-256 of the original
    then 32 bytes each:  name's hash | kind | rows | columns | where | where the scales are | 0 | 0
    then the numbers, each tensor at a multiple of 64

    int8 matrices   4 rows side by side, 16 columns at a time, as the kernel eats them; a float scale for each row
    the rest        float32

Weights and inputs are -127 to 127. With -128 two products would not fit in 16 bits. tiny-eco's own int8 file
keeps to that, but its inputs are 0 to 255, so we scale those ourselves, once for each matrix and recording.

**How they get there.** They do not go into git. USB with `tools/send.js` waits after every 64 bytes: minutes. Better:

    now     into the boot image, on its disk in memory: 24 MB are used, there is room for about 18 more (today's image
            is 16 MB packed; whether the bootloader takes 30 was never tried). tiny-eco, Chotu and the dictionary are 13 MB. ramfat.js writes files in one piece
            at a multiple of 512, so the file's place on the disk is the place of the tensors
    later   with the second table (10 MB) or larger networks: Wi-Fi, from a computer to free RAM behind the disk, with the
            checksum. net.fth has the one connection it takes

| memory | |
|---|---|
| tiny-eco 10 MB, Chotu 1 MB, dictionary 2 MB | on the disk in memory |
| 30 s of sound at 16 kHz, 16 bits | 1 MB |
| its log-mel, floats | 1 MB |
| the layer before and after, 30 s | 1 MB |
| what Chotu keeps between pieces | 1.5 MB |

## Words

Networks are Forth words that call tensor words. A tensor is an address, a number of steps and a width; jobs take the next
few steps or rows with CLAIM, as `new/ray.fth` takes tiles.

| word | does | in |
|---|---|---|
| DENSE | matrix times all steps, scale, add the bias | int8 code, 4 cores |
| DENSE-F | the same in floats: attention, Chotu's sensitive layers | float code |
| DEPTHWISE | 15 neighbours of each channel | float code |
| CONV2 | the start of tiny-eco, 3 x 3 | by DENSE, after laying out |
| NORM | layer norm | code |
| SWISH SIGMOID GLU SOFTMAX | through one EXP of 4 floats | code |
| ADD SCALE | | code |
| TURN | rotary positions | code, sines from a table |
| ATTEND | queries, keys, values, from the words above | Forth |
| FFT | 512 points, forward for log-mel, back for Chotu | code |

About 10 pieces of code, 350 instructions. Chotu also wants a moving cache of keys and values, voices (FiLM) and noise.
Interrupts may run Forth between two words, so no word leaves anything in a vector register.

    : HALF-STEP ( x block -- )  2DUP NORM  DUP FF1 DENSE  SWISH  DUP FF2 DENSE  ADD ;   \ about like this

**Log-mel**: 400 samples every 160, Hann, FFT of 512, 80 triangles, logarithm. **Letters**: the best of 256 pieces each 40 ms;
equal ones in a row count once, 0 is nothing. Beam search, word list and word pairs come later, for notes.
**Text to phonemes**: numbers to words, then the dictionary of [misaki](https://github.com/hexgrad/misaki) (Apache 2.0, 2 MB
packed), endings like -s and -ing, and for the rest rules or spelling it out. eSpeak is GPL: not used.

## Into the system

`forth/voice.fth` is being built by somebody else; this is what we assume: while it records, it calls a word
`( a n -- )` with new samples at 16 kHz.

    ' HEAR  is called with samples     copies them, makes log-mel for what is complete. Cheap, on core 0
    HEARD>TEXT ( -- a u )              after the end: the network on all cores, then letters
    SAY ( a u -- )                     speaks; the next piece is computed while one is heard

Live text costs more: each 0.4 s the last 8 s again, at 4 cores about the whole chip. First the text comes at the end.

**Commands never become Forth.** What was heard is not given to EVALUATE. A list says what can be said:

    SAYS open notes      NOTES ;
    SAYS how warm is it  HOTTEST SAY-NUMBER ;

- only while a finger is on the button, and the light shows that the microphone is on
- only phrases of the list, and only if they fit as well as the free reading; otherwise "say it again"
- what cannot be undone (delete, BYE, sending) asks, and wants a tap, not a spoken yes
- the phone does not listen while it speaks, or it obeys itself
- what was heard stays on the phone: not over USB, not in the log of typed text, not in git

## Tests

    the same sound --> Forth in the emulator --> every layer as a file --+
               \--> ONNX Runtime on the Mac --> the same layers ---------+--> how far apart?

| part | against | allowed |
|---|---|---|
| kernels | plain Forth, with random numbers and all 127 | nothing |
| log-mel | `mel-expected.f32` of tiny-eco | 0.001 |
| each block | ONNX Runtime's output of it | 1 % of its size; int8 looser |
| letters | `spec/vectors` of tiny-eco; the same text from 200 recordings | half a percent more words wrong |
| voice | the sound of ONNX Runtime; tiny-eco listens whether one understands it | |
| commands | Speech Commands, also words not on the list, noise, silence | at most 1 in 100 |

Recordings: [LibriSpeech dev-clean-2](https://www.openslr.org/31/) and
[Speech Commands](https://arxiv.org/abs/1804.03209), both CC BY 4.0. Never a recording of people nearby, never the Mac's
microphone. On the phone the first sound it hears is its own. What was run for this page, all in `build/live/speech`:
`eco.js` (recognizer), `orders.js` (lists), `say.js` (Chotu, then tiny-eco listens), `count.js` (work of the larger voices),
`bench.js` (kernels in the emulator). Nothing of Python; onnxruntime-node from npm, without its scripts.

## Order

| step | lines | what one has then |
|---|---|---|
| 1 `SAY` with our own formant voice, dictionary, numbers | 350 | the phone speaks, like a robot; the fallback for ever |
| 2 `BENCH` on the phone, then DENSE over the cores, weights.js, one block compared | 400 | real speeds, before more is built on them |
| 3 log-mel, all of tiny-eco, best letters | 400 | a recording on the disk becomes text |
| 4 with voice.fth: text of a note; SAYS and its list | 200 | spoken commands, notes with text |
| 5 Chotu: phonemes are there from step 1; the network, inverse FFT | 450 | a human voice |
| 6 word list and word pairs, beam search | 300 | fewer wrong words in notes |
| 7 live text, Wi-Fi for weights, commas and capitals | 400 | |

Each step is useful alone and gets its own commit and test.

## Risks, and what is open

- **The microphone.** All numbers are from clean recordings. Nobody has tried our microphone's sound with a network: noise,
  distance, level. Step 4 tells; before it, step 3 can be tested with the same recordings played by a speaker.
- **Many pieces of hex.** A network with one wrong layer still says something. Hence the comparison of every block.
- **Is the clock high enough?** BENCH tells. Below 300 MHz notes would be slow, commands still fine.
- **Other languages?** Whistle has seven with an Apache licence, but with a decoder. Not planned.
- **24 kHz for PCM-ON** was not tried; 22050 works.
