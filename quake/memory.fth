\ memory.fth: where things are in Quake's own image, as offsets from the base. The commander has
\ its PAK elsewhere, see phone/quake.fth.
HEX
200000  CONSTANT SCRATCH                 \ 200000 bytes for a moment
\ The words of Quake are from 400000 on. The bootloader unpacks the PAK with the kernel:
800000  CONSTANT PAK
19E0000 CONSTANT HUNK                    \ GRAB takes from here, up to
2970000 CONSTANT HUNK-END                \ the sources, at 297F000
