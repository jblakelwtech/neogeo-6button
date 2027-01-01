# stick6test: Neo Geo 6-button stick tester

A small Neo Geo ROM that shows every input on both controller ports live,
including any number of simultaneous presses. It scans two banks per port
each frame using the OUT0 line, so it can verify a 74HCT157-based 6-button
stick wired as follows:

| OUT0 | A line | B line | C line | D line |
|------|--------|--------|--------|--------|
| low (bank 0)  | LP | MP | HP | LK |
| high (bank 1) | MK | HK | spare (tie high) | spare (tie high) |

Joystick directions, Start and Select are read directly and don't depend on the bank.

## Files

- `build/stick6test.neo`: single-file cartridge for NeoSD, MiSTer or Geolith.
- `build/cd/stick6test-cd.cue` + `.bin`: Neo Geo CD disc (raw MODE1/2352).
- `build/cd/stick6test-cd.iso`: the same disc as a plain ISO.
- `build/stick6test/` + `build/neogeo.xml`: loose ROMs and a MAME software-list entry.
- `src/stick6test.S`: 68000 source (all the logic is here).
- `tools/mkfont.py`: builds the S ROM font.
- `sound/`: silent Z80 driver (ngdevkit nullsound).
- `tools/mame/mux-sim.lua`: MAME script that emulates the mux, for development.

## Reading the screen

- Labels light **yellow** while pressed. Any combination can be held.
- **HELD** counts how many inputs are down on that port.
- **B0 / B1** are the raw port bits for bank 0 and bank 1, shown as D C B A R L D U. 1 = released, 0 = pressed.
- **SPARE C\* D\*** turn **red** if a bank-1 spare line ever reads pressed.
  That should never happen with a working mux.
- **FRAME** should count up constantly. If it freezes, the program has stopped.

### What to expect

| Situation | What you'll see |
|---|---|
| Mux working | Each of the 6 buttons lights only its own label. Spares stay dark. |
| Ordinary 4-button stick (no mux) | A lights LP **and** MK, B lights MP **and** HK, C/D light the red spares. Bank 1 just repeats the same wires. |
| Mux select stuck low | MK/HK never light, and LP/MP light MK/HK as well. |
| Mux select stuck high | LP/MP/HP/LK never light. MK/HK work. |
| I0/I1 wires swapped | Punches show as kicks and vice versa. |
| Floating mux input | A label flickers or stays lit with nothing pressed. |

## Building

Ubuntu/Debian:

    sudo apt install binutils-m68k-linux-gnu gcc-m68k-linux-gnu sdcc python3
    make

## Neo Geo CD version

    sudo apt install genisoimage
    make cd

This builds the same program with `-DTARGET_CD`. The CD differences are:
VBlank is on interrupt level 2 (timer on level 1), vectors 16-24 point into
the CD system ROM, header byte $107 = 2 and word $13A = 0 (no CDDA mailbox),
and the cartridge-only fix-ROM switch is skipped.

The disc holds STICK6.PRG, .FIX, .SPR, .Z80 and .PCM (the system ROM needs
one of each), plus IPL.TXT, ABS.TXT, BIB.TXT and CPY.TXT. The sprite and
sample files are single blank sectors.

On MiSTer, load the `.cue` in the Neo Geo core with your own CD system ROM installed.
To burn a disc, burn the `.cue`/`.bin` pair (not the ISO alone) to a CD-R.
Front-loader and top-loader units read CD-Rs. CDZs are pickier with burned media.

## Running in MAME

Put your own AES BIOS set (`aes.zip`) in `~/mame/roms`, then:

    make mame

MAME's stock joystick has no mux, so it shows the "ordinary stick" behavior
above. To see the 6-button behavior in MAME, add
`-autoboot_script tools/mame/mux-sim.lua`. The script presses all six
buttons, Down-Right and Select through an emulated 74HCT157, then saves a
snapshot and exits.

## Configuration

At the top of `src/stick6test.S`:

- `BANK1_SELECT` (default `0x09`): sets OUT0 on P1 (bit 0) and P2 (bit 3). Change this if you wire the mux select to a different output line.
- `SETTLE_LOOPS`: delay after switching banks (about 30 µs by default).

## Status and caveats

- **CD version:** checked structurally only. Vectors, header bytes, IPL.TXT
  format and the ISO directory are verified, and ecm-tools confirms every
  sector of the BIN has valid EDC/ECC. It has **not** been booted, because
  there is no freely available Neo Geo CD system ROM to test with. Whether the
  CD consoles drive OUT0 on their controller ports is also unconfirmed. The
  silent sound driver (nullsound) was written for cartridges, so it's the
  most likely suspect if the disc loads but hangs.

- Verified in MAME 0.264 with the open-source nullbios. The header, vectors and boot path work, OUT0 toggles 0 → 9 → 0 once per frame, and simultaneous inputs display correctly, including through an emulated mux.
- **Not yet tested on real hardware or with an SNK BIOS.** Header byte $114 is set to 2 to skip the boot logo. If a real BIOS objects, try 0 there.
- This program does not call the BIOS input routine (SYSTEM_IO). It reads the hardware directly so the BIOS can't interfere with OUT0. As a result, BIOS soft-reset button combos won't work while it runs; use the console's reset switch.

## Credits

- Cartridge header layout, security code, nullsound and romtool.py come from
  [ngdevkit](https://github.com/dciabrin/ngdevkit) by Damien Ciabrini (LGPL-3.0).
- The 8×8 font is font8x8 by Daniel Hepper (public domain, from the IBM VGA font).
