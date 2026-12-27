#!/usr/bin/env python3
"""Cross-compile local QuickJS sources and generate the Forth benchmark pair."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import shutil
from string import Template
import struct
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
VERSION = "2026-06-04"
TEXT = 0x01000000
DATA = 0x03000000
SOURCE = 0x03200000
TEXT_STAGE = 0x06100000
RELOC_STAGE = 0x06300000

# Only pure math, string, and UTC conversion routines from Zig's bundled musl.
# Use the generic memset so the image never attempts AArch64 DC ZVA.
MUSL_FILES = """
math/aarch64/ceil.c math/aarch64/fabs.c math/aarch64/floor.c math/aarch64/fmax.c
math/aarch64/fmin.c math/aarch64/lrint.c math/aarch64/round.c math/aarch64/sqrt.c
math/aarch64/trunc.c
math/acos.c math/acosh.c math/asin.c math/asinh.c math/atan.c math/atan2.c math/atanh.c
math/cbrt.c math/cos.c math/cosh.c math/exp.c math/expm1.c math/fmod.c math/hypot.c
math/log.c math/log10.c math/log1p.c math/log2.c math/modf.c math/pow.c math/sin.c
math/sinh.c math/tan.c math/tanh.c stdlib/abs.c string/aarch64/memcpy.S
string/memchr.c string/memcmp.c string/memmove.c string/memset.c string/strchr.c
string/strcmp.c string/strlen.c string/strrchr.c time/gmtime_r.c
math/__cos.c math/__expo2.c math/__math_divzero.c math/__math_invalid.c
math/__math_oflow.c math/__math_uflow.c math/__rem_pio2.c math/__sin.c math/__tan.c
math/exp_data.c math/log2_data.c math/log_data.c math/pow_data.c
string/memrchr.c string/strchrnul.c time/__secs_to_tm.c
math/__math_xflow.c math/__rem_pio2_large.c math/scalbn.c
""".split()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def elf_sections(file, expected_type):
    """Read a cross-compiler output. No ELF loader or dynamic linker runs in the box."""
    raw = file.read_bytes()
    require(raw[:6] == b"\x7fELF\x02\x01", f"{file.name} is not little-endian ELF64")
    kind, machine, _, entry, _, table, _, _, _, _, width, count, names = struct.unpack_from(
        "<HHIQQQIHHHHHH", raw, 16)
    require((kind, machine, width) == (expected_type, 183, 64), f"Unexpected ELF type in {file.name}")
    headers = [struct.unpack_from("<IIQQQQIIQQ", raw, table + i * width) for i in range(count)]
    strings = headers[names][4]
    sections = {}
    for name, kind, _, address, offset, length, *_ in headers:
        start = strings + name
        name = raw[start:raw.index(b"\0", start)].decode("ascii")
        data = raw[offset:offset + length] if kind != 8 else b""  # SHT_NOBITS
        sections[name] = address, length, data
    return entry, sections


def build_binary(args, zig, out, temp, env):
    qjs = args.source.resolve()
    require((qjs / "VERSION").read_text().strip() == VERSION, f"Supply QuickJS {VERSION} source")
    zig_info = json.loads(subprocess.check_output([zig, "env"], env=env))
    library = Path(zig_info["lib_dir"])
    musl = library / "libc/musl"
    emmalloc = library / "libc/wasi/emmalloc/emmalloc.c"
    engine = ["quickjs", "libregexp", "libunicode", "cutils", "dtoa"]
    sources = [
        *(qjs / (name + ".c") for name in engine), HERE / "guest.c", emmalloc,
        *(musl / "src" / item for item in MUSL_FILES),
    ]
    for source in sources:
        require(source.is_file(), f"Missing {source}. Use QuickJS {VERSION} and Zig 0.13.0.")

    compiler = [
        zig, "cc", "-target", "aarch64-linux-musl", "-mcpu=cortex_a53", "-O2", "-fPIE",
        "-ffreestanding", "-fwrapv", "-ffunction-sections", "-fdata-sections",
        "-fno-stack-protector", "-fno-unwind-tables", "-fno-asynchronous-unwind-tables",
        "-D_GNU_SOURCE", f'-DCONFIG_VERSION="{VERSION}"', "-DNDEBUG",
        "-I" + str(qjs), "-I" + str(musl / "src/internal"),
        "-I" + str(musl / "arch/aarch64"), "-I" + str(musl / "arch/generic"),
    ]

    def compile_one(source):
        flags = []
        if source == emmalloc:
            flags = ["-DPAGE_SIZE=4096"]
        elif musl in source.parents:
            flags = ["-I" + str(musl / "src/include")]
        dest = temp / (source.stem + ".o")
        subprocess.run([*compiler, *flags, "-c", str(source), "-o", str(dest)], env=env, check=True)
        return str(dest)

    print(f"Cross-compiling QuickJS {VERSION} with Zig {zig_info['version']}", flush=True)
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        objects = list(pool.map(compile_one, sources))

    image = out / "quickjs.elf"
    subprocess.run([
        zig, "ld.lld", "-pie", "--no-dynamic-linker", "--gc-sections", "--no-undefined",
        "-T", str(HERE / "link.ld"), "-Map", str(out / "quickjs.map"),
        *objects, "-o", str(image),
    ], env=env, check=True)
    entry, sections = elf_sections(image, 3)  # ET_DYN
    wrapper = temp / "wrapper.o"
    subprocess.run([
        zig, "cc", "-target", "aarch64-linux-musl", f"-DQJS_ENTRY={entry:#x}",
        "-c", str(HERE / "wrapper.S"), "-o", str(wrapper),
    ], env=env, check=True)
    _, wrappers = elf_sections(wrapper, 1)  # ET_REL
    return entry, sections, wrappers


def pack(entry, sections, wrappers, out, quick):
    text_address, text_size, instructions = sections[".text"]
    rodata, rodata_size, constants = sections[".rodata"]
    data_address, data_size, data = sections[".data"]
    bss, bss_size, _ = sections[".bss"]
    heap, heap_size, _ = sections[".heap"]
    require(text_address == TEXT and TEXT <= entry < TEXT + text_size <= rodata,
            "Unexpected executable layout")
    require(rodata + rodata_size <= 0x02000000 and data_address == DATA, "Unexpected data layout")
    require(DATA + data_size <= bss <= bss + bss_size <= SOURCE, "Unexpected BSS layout")
    require(heap == 0x04000000 and heap_size == 0x02000000, "Unexpected heap layout")
    require(not sections.get(".plt", (0, 0))[1], "Unexpected PLT in standalone image")
    for tag, _ in struct.iter_unpack("<QQ", sections.get(".dynamic", (0, 0, b""))[2]):
        require(tag != 1, "Unexpected dynamic library import")

    text = instructions.ljust(rodata - TEXT, b"\0") + constants
    relocations = bytearray()
    valid_targets = [(sections[name][0], sections[name][1])
                     for name in (".text", ".rodata", ".data", ".bss")]
    for where, kind, addend in struct.iter_unpack("<QQq", sections[".rela.dyn"][2]):
        require(kind == 1027 and DATA <= where <= DATA + data_size - 8 and where % 8 == 0,
                f"Unexpected relative relocation at {where:#x}")
        require(any(base <= addend < base + length for base, length in valid_targets)
                or heap <= addend <= heap + heap_size, f"Unexpected relocation target {addend:#x}")
        relocations.extend(struct.pack("<II", where, addend))

    source = (HERE.parent / "kernels.js").read_bytes()
    if quick:
        source = b"globalThis.JS_BENCH_OPTIONS={samples:3,minMs:5};\n" + source
    require(len(text) <= 0x200000 and len(relocations) < 0x100000 and len(source) < 0x100000,
            "A benchmark section exceeds its reserved guest span")

    payload = bytearray()
    staging = []
    for destination, octets in [(TEXT_STAGE, text), (DATA, data), (RELOC_STAGE, relocations),
                                (SOURCE, source + b"\0")]:
        if octets:
            staging.append(f"  {len(payload):X} {destination:X} {len(octets):X} NQ-STAGE")
            payload.extend(octets)
    require(len(payload) <= 0x100000, "The emulator payload would overlap the loader")

    def code(word, section):
        ops = " ".join(f"{op:08X}" for (op,) in struct.iter_unpack("<I", wrappers[section][2]))
        return f"CODE {word} {ops} ;"

    loader = Template((HERE / "load.fth.in").read_text()).substitute(
        payload_size=f"{len(payload):X}", staging="\n".join(staging),
        text_size=f"{len(text):X}", reloc_count=f"{len(relocations) // 8:X}",
        source_size=f"{len(source):X}", qjs_reloc=code("QJS-RELOC", ".text.qjs_reloc"),
        qjs_eval=code("QJS-EVAL", ".text.qjs_eval"))
    (out / "payload.bin").write_bytes(payload)
    (out / "load.fth").write_text(loader)
    print(f"{out}: {len(payload):,} bytes, {len(relocations) // 8:,} relative relocations")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help=f"Unmodified QuickJS {VERSION} source directory")
    parser.add_argument("--out", type=Path, default=ROOT / "build/js-bench/phone-qjs")
    parser.add_argument("--zig", default=os.environ.get("ZIG", "zig"), help="Zig 0.13.0 executable")
    parser.add_argument("--jobs", type=int, default=3)
    parser.add_argument("--quick", action="store_true", help="Use shorter samples for emulator validation")
    args = parser.parse_args()
    out = args.out.resolve()
    try:
        require(args.jobs > 0, "--jobs must be positive")
        zig = shutil.which(args.zig)
        require(zig, f"Cannot find Zig at {args.zig}")
        out.mkdir(parents=True, exist_ok=True)
        env = dict(os.environ, ZIG_GLOBAL_CACHE_DIR=str(out / "zig-cache"),
                   ZIG_LOCAL_CACHE_DIR=str(out / "zig-local"))
        with tempfile.TemporaryDirectory(prefix="objects-", dir=out) as work:
            pack(*build_binary(args, zig, out, Path(work), env), out, args.quick)
    except (KeyError, OSError, ValueError, struct.error, subprocess.CalledProcessError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
