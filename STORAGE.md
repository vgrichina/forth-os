# Storage, and models to download: a design

Stage A is built and tested on the emulator, not yet on the phone: `forth/store.fth` keeps the files, 190 MB from physical
34000000, `tools/put.js` brings them over USB, `web/models.fth` over Wi-Fi by plain HTTP, `tools/models.js serve` gives them
from the Mac, `test/store.js` tests it. The commander shows them in `C:\store`, not as a drive D:. Still to do: the speeds on the phone,
HTTPS, the PC and the browser. Nothing of stage B is built. The aim: speech models of 10 to 120 MB, also Ukrainian and Russian ones, that are fetched by
name, checked, and used where they lie. **Measured**: seen by us. **Published**: the maker's figure or source. **Estimate**:
nobody has seen it. MB here are millions of bytes, MiB are 1048576.

    index: name, size, SHA-256, where                                     in the image
        |
    GET-MODEL --> Mac over USB | Mac over Wi-Fi | HTTPS --> store in RAM --> SHA-256 right? --> used in place
                                                                |                |
                                                        stage A, up to here      no: forgotten
                                                                |
                                                        stage B, the same bytes in flash. Needs the user's yes,
                                                        which does not exist. The driver only reads until then

**What decides it:** each start of the phone is a `fastboot boot`, so the Mac and its cable are there anyway. If the cable
brings 120 MB in some seconds, flash saves only those seconds. It starts to pay when the phone starts without the Mac.

## 1A. Nothing written to flash

The disk in memory stays as it is, 64 MB with files up to 4 MB. Models get a region of their own beside it, the
**store**. Free physical memory as far as our sources and Google's device tree show: behind the disk, from 34000000. 190 MiB
of it lie in the first GB, which `MAP` can show with a few more blocks; a second GB would need another table. The
place belongs to whoever builds the 16 MB for programs (`build/live/room`); their notes do not name it yet.
`phone/listen.fth` works at the end of that place, 3C000000 to 3FE00000: more than 128 MB of models would reach it.

Time for 120 MB:

| way | speed | 120 MB | |
|---|---|---|---|
| `tools/send.js` as it is | below 64 KB/s, estimate: it waits a millisecond or more after each 64 bytes | over 30 min | no |
| USB in pieces of 128 KB, as `pull.fth` does the other way | 20 to 30 MB/s, estimate | 4 to 6 s | **first** |
| Wi-Fi from the Mac, 54 Mbit/s at most | 2 to 3 MB/s, estimate | 40 to 60 s | |
| Wi-Fi from a server 20 to 50 ms away | 0.7 to 2.5 MB/s, measured in the emulator: our window is 64 KB | 50 to 170 s | |
| flash, for comparison | 90 MB/s, measured, reading | 1.3 s | |
| in the boot image | room for some 18 MB more, untried | - | small ones only |

The speed of USB towards the phone and of our Wi-Fi was never measured. `pull.js` once reported 55 MB/s, but nearly all of
that was zeros, which it does not send. Measure both before more is built on them.

| step | Forth | test | what one has then |
|---|---|---|---|
| A1 the store in RAM: header, MODELS, REMOVE, check | 120 | 80 | models that are more than files |
| A2 USB in large pieces, `tools/put.js` | 40 | 60 | a model in seconds |
| A3 GET-MODEL over HTTP and HTTPS, goes on after a break | 110 | 120 | the phone fetches by itself |
| A4 is the store still there after a restart? | 15 | 30 | perhaps nothing to fetch at all |
| A5 drive D: in the commander, Cyrillic letters | 130 | 40 | |

A4 costs nothing to try: RAM may keep its contents through a restart. `phone.fth` asks the power chip for a full one, so
perhaps not. The checksum decides, not hope; SAFE-MODE.md wants the same experiment for its note.

## 1B. Kept in flash

From the source of Android 8.1 for this phone (published:
[fstab](https://android.googlesource.com/device/lge/bullhead/+/refs/heads/oreo-mr1-release/fstab.bullhead),
[sizes](https://android.googlesource.com/device/lge/bullhead/+/refs/heads/oreo-mr1-release/BoardConfig.mk),
[mounting](https://android.googlesource.com/platform/system/core/+/refs/heads/oreo-mr1-release/fs_mgr/fs_mgr.cpp),
[init](https://android.googlesource.com/platform/system/core/+/refs/heads/oreo-mr1-release/init/builtins.cpp)). Which version this phone has,
and its real table, `PARTITIONS` can say without writing.

**`cache` is ext4, 96 MiB.** Recovery keeps its logs and commands there, the updater the blocks it is about to change, and some
system services a little. "Wipe cache partition" and a factory reset make it anew. No A/B slots. Google's last update was in December 2018
(from memory), so the updater is unlikely to come again.

**Trap: Android needs a valid ext4 there.** Without one, mounting counts an error, `init` gets a number it does not know
(255), and starts neither decryption nor the main services. Android would hang at its logo until `cache` is formatted. Read in the source,
by both reviewers too; not tried.

| place | what can go wrong | what Android loses | undone by | verdict |
|---|---|---|---|---|
| `cache`, raw | the trap above | it does not start | formatting `cache` | no |
| **one big file in `cache`'s ext4** | room for about 72 MiB, so never a model of 120 MB; gone after a wipe | some 70 MiB for updates | recovery: wipe cache | **the only candidate** |
| a file in `userdata`, by our own ext4 writing | encrypted as a whole, see below; a bug costs the user's data | possibly all | only from a full copy | no |
| a file there that Android made, we write its sectors | we cannot see when Android deletes it and gives the sectors to a photo | silently other files | not at all | no |
| `userdata` smaller, or a new partition table | everything | everything | - | no |
| `system`, `vendor` | checked by dm-verity; we read firmware from `vendor` | it does not start | factory image | no |
| a USB stick | USB host is not built | nothing | unplug it | later, for large ones |

`userdata` says `forcefdeorfbe`: this source encrypts it as a whole (FDE) unless somebody chose file encryption in the
developer options, which erases the phone. Its key depends on the small partition `metadata`. So under FDE we cannot even read
its directories.

**How the file in `cache` would work.** The Mac makes an ext4 with one file, all in one piece and written to its end, and only
features that the phone's kernel 3.10 knows (no `metadata_csum`, no `64bit`). It goes to `cache` once. From then on Forth
never changes ext4 itself. At each start it reads: is the file system clean, with no journal waiting? Is the file there,
one extent, the expected size, our header at its start? Only then may those sectors be written. The file lies directly in `/cache`, where
the updater may delete it if it needs room: Android goes first, models can be fetched again.

**Guards**, all in the lowest word, the one that sends commands:

- CMD25 with a counted number of blocks is the only new way to write. No erase, trim, or write protection, no settings that outlive a restart
- one window, first and last sector, taken from the partition table (both checksums right) **and** from the file's extent. Checked
  before each command, without overflow: `first <= start`, `n <= last + 1 - start`. The single write of the file system itself gets the window of
  `cache`
- zero at the start: no window, no writing. It opens only when the user types a word, for one session. Safe mode loads the driver
  without the word
- after each piece: the card's status, then read back and compare. The first error closes the window
- the card's own write cache stays off; if it is on, flush it before the read back counts. The present driver refuses that command

Write protection by the card (CMD28, until power is lost) sounds good and is not: its groups do not match partitions, and if it
outlives our restart, Android cannot write `userdata`. Both reviewers advise against it.

**Before the first write:** a copy, read twice, of everything that no factory image brings back: `userdata`, `metadata`, `persist`,
the modem's own partitions, `persistent`, `misc`, the other small ones, both partition tables, and `cache` itself. Whether the existing backup has all
of these was not looked at; whoever made it has to say. Without `metadata` a copy of `userdata` is worthless.

| step | Forth | test |
|---|---|---|
| B1 writing, only against a pretended card that counts each sector outside the window as failure | 100 | 150 |
| B2 the file in `cache`: finding and checking it; the tool that makes it | 50 | 100 |
| B3 on the phone: one sector, read back, Android starts; then a model | - | by hand |

## 2. Layout

The same bytes in RAM, in the file in `cache`, on the PC and in the browser:

    0        header A, 4 KB  \  magic, version, generation, number of entries, 31 entries of 128 bytes, checksum
    1 MiB    header B, 4 KB  /  the valid one with the higher generation counts
    2 MiB    packages, each in one piece, each from a multiple of 1 MiB

    entry    name 32 | kind, language, version 16 | start, size 8 | SHA-256 32 | licence 16 | free 24

    install  data into free space > flush > read back, SHA-256 > the older header, generation + 1 > flush
    remove   the older header without the entry > flush; only then is its space free

| the power goes while | what is there afterwards |
|---|---|
| data is written | the old header, so the old packages. The data lies in free space |
| a header is written | its checksum is wrong: the other one counts |
| removing | the package is there or it is not |

A half file can never have a name. This holds if the card keeps its word about "flushed", and it says nothing of a flash chip that
breaks. Pieces that do not fit together: REMOVE, then fetch again; no tidying up.

Why not FAT32: each new file changes both tables and a directory, so a power cut can damage all; it does not keep files in
one piece; nobody would read it from outside. A log that only grows is as safe, but 72 MiB are full after two models.

**In place.** A package starts at a sector and at a multiple of 64, so `FWTS` tensors lie where the kernels want them.
In RAM nothing is copied. From flash `MMC-READ` brings whole blocks by DMA to their place, 120 MB in 1.3 s.

**The commander** shows D: as it shows C:\rom today: directory entries made up from the header, with the top bit of the cluster
set. F5 from D: copies up to 4 MB, Enter shows the entry, not the megabytes; F8, which does nothing yet, can be REMOVE.

**Names.** A package is named in plain letters, `stt-uk-1`. Its title is UTF-8, 'Українська', and is shown.
The screen has 256 letters of the PC; code page 1125 keeps the frames of the commander and has both Russian and
Ukrainian letters (from memory). 66 pictures are to be drawn or taken from a free font. Long FAT names already survive as
UTF-16; today the commander shows `?` for each of their Cyrillic letters.

## 3. Packages

`models.txt` in the repository and in the image, a line each:

    name      version  language  kind  size      sha256  licence   url
    stt-uk-1  1        en,ru,uk  stt   33400935  5215..  GPL-3.0   https://huggingface.co/...

    MODELS               what there is, what is here, size, licence
    GET-MODEL stt-uk-1   asks if it is larger than 20 MB
    REMOVE stt-uk-1
    S" stt-uk-1" MODEL ( -- a n | 0 0 )      for programs: only what has passed the check

- **Trust** comes from the hash in the image. Then it does not matter who sends the file: the Mac, plain HTTP, a CDN. A newer index
  may come over HTTPS, but only with a verified certificate, and it says so; never over anything else
- **A break**: `Range: bytes=n-` with `If-Range`. 206 with the right `Content-Range` goes on, 200 starts again, within one session. The
  signed address behind the redirect holds an hour, so ask the first address again. `http.fth` needs some 15 lines: today only GET
  follows redirects and only `]HTTP` takes extra lines for the head
- **The check** comes after the last byte, over the place where the file will be used, as `crypto.fth` does one thing at a time.
  120 MB in about half a second, estimate, with the chip's instructions for it, which were not tried on the phone yet
- **On the screen**: name, MB of MB, MB/s, seconds left; Ctrl-C keeps what is there for going on

**Where from**

| | |
|---|---|
| the Mac, USB or local network | first: fast, no certificates, no date. `tools/put.js` fetches and checks for it |
| Hugging Face | one redirect to its CDN, 1 KB long, fits. Range works, the hash is in the answer's head. Browsers may fetch |
| releases on GitHub | one redirect, Range works; browsers may not fetch. Needed for files we have converted. Publishing is the user's decision |

Does our TLS reach them? Asked with `openssl s_client`: huggingface.co, its CDN, github.com and its file server all take TLS 1.3 with
X25519, AES-128-GCM and http/1.1, and their chains end in roots of `tools/roots.js`. **Open: nobody has tried `tls.fth` itself** there,
and the phone still has no date, without which no certificate counts.

**What is there for Ukrainian and Russian** (published; sizes asked for today)

| | | size | licence |
|---|---|---|---|
| listening | [TinyASR](https://huggingface.co/TelegramMessenger/TinyASR) `en-ru-uk`, one model for all three | 33 MB | GPL 3 |
| | [Vosk](https://alphacephei.com/vosk/models) small, Russian; Ukrainian nano | 45; 73 MB | Apache 2.0 |
| speaking | [Piper](https://huggingface.co/rhasspy/piper-voices) `uk_UA-lada-x_low` | 21 MB | its recordings: Apache 2.0 |
| | Piper `ru_RU-denis-medium` | 63 MB | its recordings: CC0 |
| | Piper `ru_RU-irina-medium` | 63 MB | unknown: leave out |

TinyASR, lada, tiny-eco and Chotu together are 65 MB and would fit into the 72 MiB of 1B. Whether we can run the first two is a question for
SPEECH.md: formats, and for Piper the phonemes, which come from eSpeak (GPL). To let a user fetch a GPL file from
its maker is not the same as to ship it; we ship no such file, and no converted one, before that is settled. The licence shows before the download.

## 4. PC and browser

Four words differ, all else is the same file: `STORE-READ STORE-WRITE ( at a n -- )  STORE-FLUSH  STORE-SIZE`.

| | the store is | to do |
|---|---|---|
| phone, stage A | the region in RAM | flush does nothing |
| PC | a second disk, `models.img`, 256 MB, on the host | `ide.fth` knows only the first drive, one sector at a time: 15 lines |
| browser | IndexedDB in pieces of 1 MB, as `web-os/disk.fth` keeps the disk; OPFS later | 60 lines. The page fetches. Its memory is 128 MB, half of it disk: models up to about 30 MB until that grows. The browser may delete it all |

The PC has no network of its own yet; `tools/put.js` writes into `models.img`. So the layout, power cuts and REMOVE are tested there first:
a test ends the write after each sector in turn and looks whether the old packages are all there.

## 5. Recommendation

**Stage A, and no writing to flash for now.** The Mac is there at each start. If USB does 20 MB/s, a set of
65 MB takes about 3 s, and nothing can break.

1. measure USB and Wi-Fi towards the phone, and whether RAM survives a restart
2. A1 on the PC and in RAM, with the power cut test; A2
3. A3 from the Mac, then HTTPS once its review is done and there is a date
4. A5, the browser
5. B only if the phone is to start without the Mac, and after an explicit yes. B1 may be built and tested without the phone

Voice notes are a case of their own: private, and `cache` is not encrypted. Until there is something better, `tools/get.js` takes
them to the Mac before a restart.

## To decide

- **May Forth ever write to flash, to one file in `cache`?** Proposal: not now. It would end the promise in README.md and CLAUDE.md that
  the driver only reads, so both would have to change first.
- **May models come under the GPL, fetched from their maker by the user?** Proposal: yes, with the licence shown; none in our
  image or releases.
- **May we publish converted models as a release on GitHub?** Proposal: only Apache, MIT and CC0 ones, when the first works. Until then
  from the Mac.
