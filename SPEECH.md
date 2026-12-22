# Listening and speaking: a design

Only the two matrix kernels have run on the phone yet. Two small networks from late 2026, read by Forth and a few machine code words:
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
| if it is not good enough | Everyday Talk v6 from the same place: same blocks, 14.9 M, for microphones. For notes: parakeet, 110 MB, see [A bigger recognizer](#a-bigger-recognizer) | Paradee-8M: same phonemes, better voice, 3 times the work |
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

## A bigger recognizer

Is 10 MB too modest? Yes, for notes. **Recommendation: the Parakeet family, and first its 110 M network,
[parakeet-tdt_ctc-110m](https://huggingface.co/nvidia/parakeet-tdt_ctc-110m), int8, 110 MB.** It halves the wrong words in noise and, against
tiny-eco without its lists, in reading; in conversation it gains little. tiny-eco stays for commands. Ukrainian and Russian come later with the same code and a larger file, see below.

**Measured** on the Mac: words wrong, percent, all with the same recordings and the same rules for counting. "Read" are 200 recordings of
LibriSpeech, "noise" the same with white noise 10 dB below, "headset" and "table" 233 utterances of [AMI](https://groups.inf.ed.ac.uk/ami/corpus/) meetings (CC BY
4.0), once from a headset and once from a microphone on the table. The right columns are the work, measured from the graph, and an **estimate** for the phone.

| network | MB in int8 | read | noise | headset | table | M mult. a second | 10 s note, 4 cores |
|---|---|---|---|---|---|---|---|
| tiny-eco, best letters | 10 | 5.5 | 12.4 | 14.9 | 33.0 | 208 | 0.5 s |
| the same, word list, triples of words, beam of 16 | 21 | 4.0 | 10.1 | 12.4 | 30.0 | 208 + search | over 0.5 s |
| NeMo Conformer small, 13 M | 13 | 3.5 | 9.0 | 16.8 | 38.8 | 545 | 1.3 s |
| asr4all-s, without its correction | 23 | 4.2 | 12.0 | 14.5 | 39.5 | 892 | 2.2 s |
| asr4all-l, the same | 92 | 2.4 | 5.6 | 10.6 | 30.9 | 4078 | 10 s |
| **parakeet 110M**, best letters (CTC) | 110 | 2.9 | 5.8 | 13.2 | 29.1 | 1517 | 3.7 s |
| **the same, with its small decoder (TDT)** | 110 | **2.4** | **5.0** | **11.8** | **27.9** | 1517 | 3.7 s |
| Kirinki-110M, the same network trained further | 110 | 2.5 | 5.1 | 11.4 | 27.0 | 1517 | 3.7 s |
| TranscribePsy 250M, first version | 268 | 5.7 | 13.6 | 25.5 | 46.0 | 3200, calculated | 8 s |

- In int8 ran: tiny-eco, Kirinki, TranscribePsy and the two of NVIDIA below. For parakeet 110M only the weights were rounded, what goes in were floats (floats throughout: 2.4, 5.0,
  11.5, 27.9). The two asr4all and the 13 M are floats.
- **What is chance?** Against tiny-eco with its lists, parakeet is surely better at reading (0.9 to 2.2 points, 95 %) and in noise (3.9
  to 6.4). On the headset the 0.6 points are within chance. So real conversation stays hard: one word in eight.
- Kirinki and parakeet cannot be told apart except at the table (0.2 to 1.6 points). It has the same layers: the file can be changed later.
- TranscribePsy is far worse than its maker says. Its second version is said to be better, or our reader of it is wrong: do not judge it by this.

**What the times rest on.** Nobody ran any of these on the phone. They are multiplications divided by what `BENCH` measured
on it from L2, 6129 million a second on four cores, and half as much again for all that is no matrix, a guess. All 125 steps of a note go through
a block of weights at once, so RAM is read once for each note. `forth/matmul.fth` with its 4 x 4 kernel gives the right sums in the emulator; by the
clocks of its instructions it could do 11 to 16 thousand million. Then 3.7 s become about 2.4 s. Its speed was not measured yet.

### Ukrainian and Russian

| FLEURS, words wrong, percent | MB in int8 | English | Russian | Ukrainian | 10 s note | licence |
|---|---|---|---|---|---|---|
| *measured by us, 80 recordings each* | | | | | | |
| NVIDIA's [Russian](https://huggingface.co/nvidia/stt_ru_fastconformer_hybrid_large_pc) 115 M, int8, CTC | 115 | 100 | 9.3 | 89.7 | 3.7 s | CC BY 4.0 |
| NVIDIA's [Ukrainian](https://huggingface.co/nvidia/stt_ua_fastconformer_hybrid_large_pc) 115 M, int8, CTC | 115 | 100 | 96.8 | 27.3 | 3.7 s | CC BY 4.0 |
| parakeet 110M, floats, TDT | 110 | 6.8 | - | - | 3.7 s | CC BY 4.0 |
| tiny-eco, with its lists | 21 | 12.7 | - | - | over 0.5 s | Apache 2.0 |
| *published, the full test, 8 bits, by [transcribe.cpp](https://github.com/handy-computer/transcribe.cpp)* | | | | | | |
| parakeet 110M | 110 | 6.1 | - | - | 3.7 s | CC BY 4.0 |
| [parakeet-tdt-0.6b-v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3), 627 M, 25 languages | 630 | 4.8 | 6.5 | 6.8 | 19 s; 8 to 13 s | CC BY 4.0 |
| **[parakeet-ultra](https://huggingface.co/moondream/parakeet-ultra)**, the same network trained further | 630 | **4.3** | **5.6** | **5.7** | the same | CC BY 4.0 |
| [GigaAM-v4](https://huggingface.co/ai-sage/GigaAM-v4), Zapformer | 240 | 4.9 | 4.4 | - | ? | MIT |
| *published, by its maker* | | | | | | |
| [TinyASR](https://huggingface.co/TelegramMessenger/TinyASR) `en-ru-uk`, Zipformer, 4 bits | 33 packed | 7.8 | 5.1 | 6.5 | about 2 s, work calculated from its settings | GPL 3, weights too |

- The large parakeet needs about 7600 million multiplications a second, calculated from its sizes: 19 s for a note of 10 s today,
  8 to 13 s if the new kernel keeps its promise. It picks the language by itself. 630 MB do not fit into the first GB of memory, and are lost at each restart.
- The Russian 115 M ran in the very same program as the English one, only file and letters differ. So Russian costs nothing
  more than a download (chance alone: 7.4 to 11.3). The Ukrainian one is not usable: it has learned from 153 hours only.
- **TinyASR is the one to check before anybody writes the large parakeet.** If its maker's numbers hold, one file of 33 MB does all three languages
  about as well, ten times faster. Against it: other layers (Zipformer: six rates of steps, its own norms), worse English, a GPL file that the user would have to fetch from
  its maker. We have not run it. That needs its file once more and its library, built from source on the Mac.

### The family, and the work

| | tiny-eco | 13 M | 110 M, also Russian | 250 M | 627 M |
|---|---|---|---|---|---|
| steps a second | 25 | 25 | 12.5 | 12.5 | 12.5 |
| blocks x width | 16 | 16 x 176 | 17 x 512 | 24 x 640 | 24 x 1024 |
| log-mel | 80 | 80 | 80 | 128 | 128 |
| letters by | CTC | CTC | CTC or TDT | TDT | TDT only |

The family has no good small size of its own; tiny-eco shares the kind of block and CTC with it. To do for 110 M, beside what tiny-eco needs anyway
(DENSE, NORM, SWISH, GLU, DEPTHWISE, SOFTMAX, FFT, best letters), estimates:

| | lines |
|---|---|
| log-mel as NeMo does it: pre-emphasis, each of the 80 rows to mean 0 and spread 1 over the note | 30 |
| the start: 3 x 3 convolutions by strides, 8 steps become one | 50 |
| attention with relative positions: two biases, a shift | 60 |
| batch norm: folded into the convolution before it by `weights.js`, costs nothing | 10 |
| compare each block with ONNX Runtime | 50 |
| TDT afterwards: one LSTM of 640 and one matrix for each letter; CTC runs without it | 100 |

The matrix kernel and the file format stay as they are. Parakeet cannot give text while one speaks, it wants the whole note.

**asr4all-l** is as good as parakeet 110M and can do it live, but at nearly three times the work (its windows overlap), its layers are its own, English only, and its
licence forbids some uses. **Moonshine** (34, 123, 245 M, MIT) and **Whisper** write letter by letter with a large decoder. **Zipformer** of
[icefall](https://arxiv.org/abs/2310.11230) (23, 66, 148 M; 2.4, 2.2, 2.1 % LibriSpeech, published) learned from audio books.

**4 bits** save loading, not computing: each weight is read from RAM once for each note. Measured on parakeet 110M with TDT:

| weights | MB | read | noise | headset | table |
|---|---|---|---|---|---|
| 8 bits, a scale for each row | 110 | 2.4 | 5.0 | 11.8 | 27.9 |
| 4 bits, a scale for each row | 55 | 2.7 | **10.0** | 12.8 | 32.0 |
| 4 bits, a scale for 32 weights (Q4_K), the start and small parts in 8 and 16 bits | 90 | 2.4 | 5.0 | 12.2 | 27.6 |

So 4 bits are fine with a scale for each 32, and bad with one for each row. Such groups do not fit our kernel, but
could be a form to send in: 20 MB less, 1 s. Not worth it for 110 M.

**Getting it there.** 110 MB at each start: 4 to 6 s over USB, if that reaches 20 to 30 MB/s, or about a minute over Wi-Fi, see STORAGE.md (estimates).

**Order:** 1 tiny-eco as planned, it proves the kernels. 2 parakeet 110M with CTC, then TDT; the Russian file runs then, too. 3 TinyASR on the Mac,
with our recordings. 4 for Ukrainian the winner of TinyASR and parakeet-ultra, after one block of width 1024 was timed on the phone.

**Biggest risk:** the half "for all that is no matrix". These are floats, and nobody has timed them. The tests are in
`build/live/asr`: `run.js` (all networks), `sets.js` (recordings, counting), `quant.js` (bits), `macs.js` (work).

## A voice for Ukrainian and Russian

From the cards and settings of the files, December 2026. None was run or listened to by us.

| voice | file | letters or phonemes | its recordings | |
|---|---|---|---|---|
| **uk** [Piper ukrainian_tts medium](https://huggingface.co/rhasspy/piper-voices/tree/main/uk/uk_UA/ukrainian_tts/medium) | 77 MB, 3 voices | **letters** | CC0 | needs no eSpeak at all: first choice |
| uk [Piper lada x_low](https://huggingface.co/rhasspy/piper-voices/tree/main/uk/uk_UA/lada/x_low) | 21 MB, 16 kHz | eSpeak's phonemes | Apache 2.0 | the smallest |
| uk Piper lada medium | 63 MB | eSpeak's phonemes | Apache 2.0 | learned without stress marks |
| uk Piper mykyta, oleksa, tetiana high | 114 MB each | eSpeak's phonemes | Apache 2.0 | probably too slow for us |
| uk [StyleTTS 2, one voice](https://huggingface.co/patriotyk/styletts2_ukrainian_single) | 328 MB | - | not said | MIT; too large |
| **ru** [Piper denis, dmitri medium](https://huggingface.co/rhasspy/piper-voices/tree/main/ru/ru_RU) | 63 MB each | eSpeak's phonemes | CC0 | first choice |
| ru Piper natasha medium | 63 MB | eSpeak's phonemes | CC BY 4.0: name the source | |
| ru Piper irina, ruslan | 63 MB each | eSpeak's phonemes | unknown; not for commerce | not for us |
| ru F5-TTS and its relatives | over 1 GB | letters | mostly not for commerce | too large |
| both [Supertonic 3](https://huggingface.co/Supertone/supertonic-3) | 398 MB | letters | not said | OpenRAIL-M: rules of use go along with it |

- Nothing like Chotu (1 MB) was found for either language. Files are floats; int8 would make them about a quarter.
- Work: Piper low, measured above, takes about half a second for a second on four cores. Medium is more; measure it first.
- **eSpeak NG is GPL 3**, program, rules and dictionaries: not into our MIT code. The voices only need the same *names of
  sounds*, so rules of our own can feed them. Where ours differ from eSpeak's, the voice hears something it did not learn.

**The robot voice in these languages.** `forth/say.fth` has one table for each language: vowels, soft letters, rules. To do:

| | Ukrainian | Russian |
|---|---|---|
| letters | UTF-8 to one byte each, and the phone needs a font and a keyboard for them | the same |
| sounds | rolled r, dark l, soft consonants, `и`, `х`, `г` | the same without `г`, with `ы` and `щ` |
| rules | nearly one sound a letter; `дз`, `дж`, `ться`, soft before `і є ю я ь` | more: voiced to voiceless at the end and before others, `его`, `тся` |
| stress | only melody and length; a wrong one is odd, but understood | **needed**: `о` and `е` sound otherwise without it, and `е` may stand for `ё` |
| where stress comes from | [ukrainian-word-stress](https://github.com/lang-uk/ukrainian-word-stress), MIT, 2.9 M word forms, 98.7 % with one stress; made from the dictionary of the Academy, whose terms we did not find | [RUAccent](https://huggingface.co/ruaccent/accentuator), MIT, 21 MB packed, and a network of 0.8 MB for other words; where its list is from is not said |
| the rest | numbers, endings of numbers, names of letters and signs | the same, and words with two stresses (`замок`) |

So Ukrainian comes first: the rules without stress are useful already. Russian without a stress list is not.

## What the chip can do

**Measured on the phone** with `BENCH` of `build/live/speech/bench.fth`. The bootloader leaves the A53 cores at about 791 MHz;
all 160 test sums were right. Millions of multiplications a second, by where the weights are:

| cores | int8, L1 | L2 | RAM | float, L1 | L2 | RAM | only reading, MB/s |
|---|---|---|---|---|---|---|---|
| 1 | 1591 | 1527 | 1301 | 679 | 578 | 366 | 1310 |
| 2 | 3185 | 3065 | 2588 | | | | 3234 |
| 3 | 4625 | 4595 | 3688 | | | | 3568 |
| 4 | 6372 | 6129 | 4120 | 2715 | 1946 | 1062 | 4563 |

So int8 does 2.0 a clock and is 2.3 times as fast as floats with 0.9, besides needing a quarter of the memory: floats only
where it must be. Others got 2.9 a clock with floats on this core
([Dukhan, 2017](https://cs.utexas.edu/~flame/BLISRetreat2017/slides/Marat_BLIS_Retreat_2017.pdf)).

Four cores do four times the work from L2, but three times from RAM: there they wait for it. int8 takes a byte for each
multiplication. Hence **several steps of time for each pass over a block of weights** that fits into L2, 512 KB for all four
cores together; a step and its result are a few hundred bytes. Larger networks need this most.

The table takes int8 from L2, and half as much time again for all that is no matrix, which nobody has measured yet. At 1.44 GHz,
the chip's full speed, it would be 1.8 times faster.

| seconds of work for a second of speech, estimates | 1 core | 4 cores |
|---|---|---|
| tiny-eco | 0.20 | 0.05 |
| sanoASR-5M, without its attention | 0.21 | 0.05 |
| Chotu | 0.25 | 0.06 |
| the same, if all of it must be floats | 0.65 | 0.19 |
| Paradee | 0.8 | 0.2 |
| Piper low | 1.9 | 0.5 |
| Whisper tiny | about 18 s for any note | about 5 s |

So a command of 3 s takes 0.2 s after the last word, a note of 10 s about half a second, and the first 0.7 s of speech are
there after 0.1 to 0.2 s.

**GPU: no.** The driver only draws triangles, to pictures of 8 bits. We would need float pictures, shaders by hand and a wait
for each layer; with matrices this small the waiting eats the gain. **A57: later.** One did 11 thousand million int8
multiplications at 1.9 GHz ([paper](https://arxiv.org/abs/1709.04060)), so at the 600 MHz we would start it with it is worth
about three A53. But its supply and clock have never been switched on by us. Nothing here needs it.

## Weights

One file for each network, made by `tools/weights.js` from the published ONNX, if that has a checksum we know. Floats are
used where they lie; `LOAD-NET` packs the matrices for the kernel of `forth/matmul.fth` into free memory, once:

    "FWTS" | 2 | how many tensors | the file's size | SHA-256 of the file | name | version | languages | hear or speak
    SHA-256 of the original                                                                    192 bytes up to here
    then 32 bytes each:  name's hash | kind | rows | columns | where | where the scales are | 0 | 0
    then the numbers, each tensor at a multiple of 64

    int8 matrices   row after row, and a float scale for each row
    the rest        float32, rows filled up to a multiple of 4

A file says by itself what it is and whether it is whole, so several can lie side by side and be fetched one by one:
`weights.js check file` does what the phone will do after a download. The SHA-256 is taken with zeros in its own place.
It finds damage, not a forger: who offers the file must be trusted, or a list of checksums must come with the system.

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

| word of `forth/nn.fth` | does |
|---|---|
| DENSE | to int8, matrix times all steps (MULTIPLY of `matmul.fth`), to floats, bias |
| NORMED SWISH ADDED RELUS | layer norm; x * sigmoid(x), through one EXP of 4 floats; sums |
| FEED | half a feed forward step |
| ATTEND | queries, keys, values, turned by their place in time, softmax |
| CONVOLVE | gated, then neighbours of each channel, as many as the file says |
| HALVED | the start: 3 x 3 places become one, from one channel or each for itself |
| >MEL | window, FFT of 512 points, triangles, logarithm |
| LOAD-NET HEAR .LAPS | the only names one sees after loading |

All floats but the products. EACH gives the steps of time to the cores. Chotu also wants a moving cache of keys and values,
voices (FiLM), noise and an inverse FFT; no GRU or LSTM yet, but weights.js keeps their matrices.
Interrupts may run Forth between two words, so no word leaves anything in a vector register.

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
| each block | ONNX Runtime's output of it (`test/nn.js`) | floats 0.1 %, behind int8 2 to 6 %, at most 2.5 times what rounded weights alone do there |
| letters | `spec/vectors` of tiny-eco; the same text from 200 recordings | half a percent more words wrong |
| voice | the sound of ONNX Runtime; tiny-eco listens whether one understands it | |
| commands | Speech Commands, also words not on the list, noise, silence | at most 1 in 100 |

Recordings: [LibriSpeech dev-clean-2](https://www.openslr.org/31/) and
[Speech Commands](https://arxiv.org/abs/1804.03209), both CC BY 4.0. Never a recording of people nearby, never the Mac's
microphone. On the phone the first sound it hears is its own. What was run for this page, all in `build/live/speech`:
`eco.js` (recognizer), `orders.js` (lists), `say.js` (Chotu, then tiny-eco listens), `count.js` (work of the larger voices),
`bench.js` (kernels in the emulator), `bench.fth` (on the phone). Nothing of Python; onnxruntime-node from npm, without its scripts.

## On the phone, measured

First run of voice and recognizer on the real Nexus 5X. Cores 0 to 3 at the bootloader's clock, 42 to 47 °C.

| | 1 core | 4 cores |
|---|---|---|
| HEAR, 10 recordings of LibriSpeech, 48.8 s | 10.9 s, 22 % of the sound's length | 5.1 s, 10 % |
| the shortest, 1.5 s | 0.32 s | 0.18 s |
| the longest, 10.5 s | 2.65 s | 1.14 s |

6 of 143 words wrong, ONNX Runtime 8, the two differ in 3; one core and four give the same text. SAY begins 0.09 s after the
word, 0.5 s the first time (the sound chip starts), and computes 1.27 times as fast as it speaks (3.4 s of sound in 2.7 s): little to spare.
HEAR gets 37 of 97 words of SAY's voice wrong, 36 in the emulator: it is a robot. `INCLUDE /listen.fth` is for trying both.

## Order

| step | lines | what one has then |
|---|---|---|
| 1 `SAY` with our own formant voice, dictionary, numbers | 350 | the phone speaks, like a robot; the fallback for ever |
| 2 `BENCH` on the phone (done), then DENSE over the cores, weights.js, one block compared (done in the emulator) | 400 | real speeds, before more is built on them |
| 3 log-mel, all of a recognizer, best letters (tiny-eco runs in the emulator) | 400 | a recording on the disk becomes text |
| 4 with voice.fth: text of a note; SAYS and its list | 200 | spoken commands, notes with text |
| 5 Chotu: phonemes are there from step 1; the network, inverse FFT | 450 | a human voice |
| 6 word list and word pairs, beam search | 300 | fewer wrong words in notes |
| 7 live text, Wi-Fi for weights, commas and capitals | 400 | |

Each step is useful alone and gets its own commit and test.

## Risks, and what is open

- **The microphone.** All numbers are from clean recordings. Nobody has tried our microphone's sound with a network: noise,
  distance, level. Step 4 tells; before it, step 3 can be tested with the same recordings played by a speaker.
- **Many pieces of hex.** A network with one wrong layer still says something. Hence the comparison of every block.
- **Is the rest as cheap as we think?** Norms, attention and swish are floats, and floats are slow here. Counted in the emulator,
  tiny-eco takes 112 million instructions for a second of speech, and 64 % of them are the matrix products. Only the phone tells the time.
- **24 kHz for PCM-ON** was not tried; 22050 works.
