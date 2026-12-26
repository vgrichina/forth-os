forth-os on a Nexus 5X

  Tap a file to select it, tap it again to open it. The F keys in the bottom
  line work, too. The volume keys show and hide the keyboard. A long press
  of the power key restarts the phone into its bootloader.

  guide.fth     how this system works, in nine chapters, each with a demo
  beer.fth      a beer: tip the phone and drink
  vader.fth     the Imperial March, on the speaker and the vibration motor
  tracker.fth   music tracker with a demo song, a tap leaves
  radio.fth     live MP3 radio over Wi-Fi, turn the dials or use the station keys
  ball.fth      a ball that rolls as you tilt the phone
  compass.fth   a compass: turn it in a figure of eight first, so it learns
  hardware.fth  every part of the phone, what works, and buttons to try it; also
                the brightness of the display and the volume
  say.fth       type something, the phone says it, like a robot
  core.fth      full-screen assistant. Rotate the phone for portrait or landscape.
                Key sets the API key. Tap the orb to start and again to send.
                The keyboard rotates too. Laying the phone flat keeps the last view.
  assist.fth    push to talk, or type a question; verified HTTPS, answers spoken aloud
                Key enters the API key for this session. Leave erases the dialogue.
  voice.fth     voice notes: the red button records and stops, a tap on a note plays
                it, DEL twice deletes it. A restart loses them: fetch them before
                with tools/get.js
  sensors.fth   all the phone feels: tilt, magnetism, height, light, battery
  cube.fth      drawn by the GPU
  doom.fth      left half walks, right half fires, buttons at the right edge
  quake.fth     left half walks, right half turns, jump and fire at the right edge;
                menu at the top right, with Quit in it
  games         cogward, asteroid and embers: the left half is a stick for the arrow
                keys, the right half fires, keys at the right edge. Snake and
                rogue need the keyboard
  teapot.fth    the same stick turns it; mandel.fth: the stick moves
  paint.fth     draw with a finger
  orbs.fth      a ray tracer at work
  wifi.fth      choose a network, type its password, read web pages as text
  browser.fth   web pages as text, over https too: a tap opens a link, a drag scrolls,
                Back, Address and Close are in the bottom line
  pixels.fth    web pages with their colors and fonts; two fingers zoom
  tiles.fth     the same, shown by the GPU; not yet tried with fingers on a phone
  web.fth       pages at the prompt: type INCLUDE /web.fth, then S" https://example.com" GET PARSE
  time.fth      gets the date and time from three servers on the net. Then the clock at
                the top and new files have it. 60 TIME-ZONE: one hour east of UTC

  Not tried on a real phone before this disk was made. If one hangs, the
  phone restarts into its bootloader after some seconds; nothing is stored:

  bt.fth        Bluetooth devices nearby and their names; asks, never connects
  new           camera, nfc, torch, nap (until power or volume is pressed)
  new/cores.fth: one picture by 1, 2, 3 and 4 CPU cores; from the prompt: 1 CORE-ON
  new/ray.fth: mirror balls, ray traced by 1 to 4 CPU cores: a tap adds a core, on the bottom line it leaves

  10Quit leads to the prompt, a tap there leads back here.

Type any Forth below the panels or, after F10, at the prompt:

  2 3 + .
  ACCEL . . .              how the phone is held, in 1/1000 g (hex)
  200 BUZZ                 vibrate
  SOUND-ON . TUNE          a little tune; SOUND-OFF afterwards
  SEE SPACES               show a compiled word
  INCLUDE hello.fth        run a file and keep its words
  WRITE a.txt any text     create a file

This disk is in memory: what you write is gone after a restart. Android and
its storage are not touched. In this viewer, a tap leaves.
