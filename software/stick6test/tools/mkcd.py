#!/usr/bin/env python3
"""Build a Neo Geo CD disc image for stick6test.

Usage: mkcd.py PRG S1ROM Z80BIN OUTDIR

Writes into OUTDIR:
  files/                     the files that go on the disc
  stick6test-cd.iso          plain ISO 9660 image (2048-byte sectors)
  stick6test-cd.bin/.cue     raw MODE1/2352 image with sync, headers, EDC and ECC

Disc rules (neogeodev wiki): ISO level 1, no file version numbers,
IPL.TXT lines end in CR LF and the file ends with 0x1A, and the system ROM
wants at least one PRG, FIX, SPR, Z80 and PCM file listed or it resets.
"""
import os, subprocess, sys

VOLUME = "STICK6"
NAME = "STICK6"


# ---------------------------------------------------------------------------
# Disc files
# ---------------------------------------------------------------------------
def write_files(prg, srom, z80, d):
    os.makedirs(d, exist_ok=True)
    files = {
        NAME + ".PRG": open(prg, "rb").read(),              # 68k program, not byteswapped
        NAME + ".FIX": open(srom, "rb").read()[:128 * 32],  # tiles 0-127 = ASCII font
        NAME + ".Z80": open(z80, "rb").read(),              # sound driver, loaded at Z80 $0000
        NAME + ".SPR": bytes(2048),                         # one blank sector of sprite tiles
        NAME + ".PCM": bytes([0x80]) * 2048,                # one sector of ADPCM silence
        "ABS.TXT": b"Abstracted by SNK corporation",
        "BIB.TXT": b"Bibliographiced by SNK corporation",
        "CPY.TXT": b"Copyright by SNK corporation",
    }
    assert len(files[NAME + ".Z80"]) <= 65536, "Z80 file larger than 64 KB"
    ipl = b"".join(f"{NAME}.{ext},0,0\r\n".encode() for ext in ("PRG", "FIX", "SPR", "Z80", "PCM"))
    files["IPL.TXT"] = ipl + b"\x1a"
    for name, data in files.items():
        with open(os.path.join(d, name), "wb") as f:
            f.write(data)
    return sorted(files)


def make_iso(filedir, names, iso):
    subprocess.run(["genisoimage", "-quiet", "-iso-level", "1", "-pad", "-N",
                    "-V", VOLUME, "-o", iso] + [os.path.join(filedir, n) for n in names],
                   check=True)


# ---------------------------------------------------------------------------
# CD-ROM Mode 1 sector encoding (ECMA-130): EDC + Reed-Solomon P/Q ECC
# ---------------------------------------------------------------------------
ECC_F = [0] * 256
ECC_B = [0] * 256
EDC = [0] * 256
for i in range(256):
    j = ((i << 1) ^ (0x11D if i & 0x80 else 0)) & 0xFF
    ECC_F[i] = j
    ECC_B[i ^ j] = i
    e = i
    for _ in range(8):
        e = (e >> 1) ^ (0xD8018001 if e & 1 else 0)
    EDC[i] = e


def edc(data):
    e = 0
    for b in data:
        e = (e >> 8) ^ EDC[(e ^ b) & 0xFF]
    return e


def ecc_block(src, major_count, minor_count, major_mult, minor_inc):
    size = major_count * minor_count
    out = bytearray(major_count * 2)
    for major in range(major_count):
        index = (major >> 1) * major_mult + (major & 1)
        a = b = 0
        for _ in range(minor_count):
            t = src[index]
            index += minor_inc
            if index >= size:
                index -= size
            a ^= t
            b ^= t
            a = ECC_F[a]
        a = ECC_B[ECC_F[a] ^ b]
        out[major] = a
        out[major + major_count] = a ^ b
    return out


def bcd(n):
    return ((n // 10) << 4) | (n % 10)


def mode1_sector(lba, data):
    s = bytearray(2352)
    s[0:12] = b"\x00" + b"\xff" * 10 + b"\x00"
    m, rem = divmod(lba + 150, 75 * 60)
    sec, frame = divmod(rem, 75)
    s[12:16] = bytes([bcd(m), bcd(sec), bcd(frame), 1])
    s[16:2064] = data
    s[2064:2068] = edc(s[0:2064]).to_bytes(4, "little")
    # 2068-2075 stay zero
    s[2076:2248] = ecc_block(s[12:2248], 86, 24, 2, 86)     # P parity
    s[2248:2352] = ecc_block(s[12:2352], 52, 43, 86, 88)    # Q parity
    return s


def make_bincue(iso, base):
    data = open(iso, "rb").read()
    assert len(data) % 2048 == 0
    with open(base + ".bin", "wb") as f:
        for lba in range(len(data) // 2048):
            f.write(mode1_sector(lba, data[lba * 2048:(lba + 1) * 2048]))
    name = os.path.basename(base) + ".bin"
    with open(base + ".cue", "w", newline="\r\n") as f:
        f.write(f'FILE "{name}" BINARY\n  TRACK 01 MODE1/2352\n    INDEX 01 00:00:00\n')


def main(prg, srom, z80, outdir):
    filedir = os.path.join(outdir, "files")
    names = write_files(prg, srom, z80, filedir)
    iso = os.path.join(outdir, "stick6test-cd.iso")
    make_iso(filedir, names, iso)
    make_bincue(iso, os.path.join(outdir, "stick6test-cd"))


if __name__ == "__main__":
    main(*sys.argv[1:5])
