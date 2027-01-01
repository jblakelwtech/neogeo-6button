# Neo Geo 6-Button Controller

A 6-button controller circuit for the Neo Geo that works with **every normal game as a standard 4-button stick**, and gives homebrew and patched games **two extra buttons** using one 74HCT157 chip and the console's OUT0 line.

It is possible to padhack a Sega Saturn or Sega Genesis pad with the circuit to easily have 6 face buttons, or you can make an arcade stick with a few components.  Project is currently fully compatible with Teo Tormo's port of Street Fighter II: Championship Edition/Turbo for Neo Geo CD, [here.](https://teo-tormo.itch.io/sf2ngcd)

![How the bank switching works](docs/bankswitch.gif)

---

## Features

- Plugs into a standard Neo Geo controller port (DB15): AES, MVS, and Neo Geo CD
- 100% compatible: stock games see a normal A B C D stick
- Two extra buttons (MK and HK) for games that ask for them
- One cheap chip: 74HCT157, plus a few resistors and a capacitor.
- No extra input lag: both banks are read every frame
- Includes a test ROM (cartridge `.neo` and Neo Geo CD image)

## How it works

The Neo Geo port only has four button inputs (A, B, C, D), but it also has output lines the console can drive. This controller uses **OUT0 (DB15 pin 10)** to flip a 74HCT157 multiplexer between two banks of buttons:

| OUT0 (pin 10) | Chip S pin | Bank | A | B | C | D |
|---|---|---|---|---|---|---|
| Idle, HIGH (pull-up) | 1 | **Bank 0** | LP | MP | HP | LK |
| Pulled LOW by the game | 0 | **Bank 1** | MK | HK | released | released |

Normal games never touch OUT0, so they always see bank 0. A 6-button-aware game reads bank 0, pulls OUT0 low for a few microseconds, reads bank 1, then releases it, all within the same frame.

## Hardware

### Parts
- 74HCT157 quad 2-input multiplexer (**use HCT, not HC**)
- 7 × 10kΩ resistors (1 for the S pull-up, 6 for the button inputs)
- 100 nF decoupling capacitor
- 6 buttons + joystick (or a modified pad)
- Neo Geo controller extension cable 

### Wiring

| 74HCT157 pin | Connects to |
|---|---|
| 1 (S) | DB15 pin 10 (OUT0) + 10k to +5V |
| 2 | MK button (+10k pull-up) |
| 3 | LP button (+10k pull-up) |
| 4 (1Y) | DB15 pin 13 (A) |
| 5 | HK button (+10k pull-up) |
| 6 | MP button (+10k pull-up) |
| 7 (2Y) | DB15 pin 5 (B) |
| 8 (GND) | DB15 pin 1 |
| 9 (3Y) | DB15 pin 12 (C) |
| 10 | HP button (+10k pull-up) |
| 11 | +5V (spare input) |
| 12 (4Y) | DB15 pin 4 (D) |
| 13 | LK button (+10k pull-up) |
| 14 | +5V (spare input) |
| 15 (E̅) | GND |
| 16 (VCC) | DB15 pin 8 (+5V), 100 nF to pin 8 |

The other side of every button goes to GND. Directions, Start and Select connect straight to the DB15 (Up 15, Down 7, Left 14, Right 6, Start 11, Select 3) with no resistors.

KiCad project, schematic PDF and Gerbers are in [`hardware/`](hardware/).

## For game developers

Inputs are active-low (0 = pressed). `REG_P1CNT` bits: 0 Up, 1 Down, 2 Left, 3 Right, 4 A, 5 B, 6 C, 7 D.

```asm
| Read a 6-button stick on player 1 (68000, GNU as syntax)
    move.b  #0x00, 0x380001     | REG_POUTPUT: OUT0 released -> bank 0
    move.b  0x300000, d0        | REG_P1CNT: A=LP B=MP C=HP D=LK
    move.b  #0x01, 0x380001     | P1 OUT0 on (pin 10 pulled LOW) -> bank 1
    moveq   #10, d2
1:  dbra    d2, 1b              | let the line settle (a few microseconds)
    move.b  0x300000, d1        | REG_P1CNT: A=MK B=HK (C, D unused)
    move.b  #0x00, 0x380001     | release OUT0 -> back to bank 0
```

- Player 2: use `REG_P2CNT` (0x340000) and OUT0 bit 3 (`#0x08`) in `REG_POUTPUT`.
- `REG_POUTPUT` is shared by both players' outputs. If your game uses other output bits, keep a copy in RAM and change only the bit you need.
- Always leave OUT0 released between reads, so the BIOS and the rest of your code see a normal stick.

Full details: [`docs/protocol.md`](docs/protocol.md)

## Test ROM

`stick6test` shows every input live, including MK and HK. Downloads are on the [Releases](../../releases) page:
- `stick6test.neo`: cartridge build (MiSTer and flash carts)
- `stick6test-cd.cue/.bin`: Neo Geo CD (burn the cue/bin, the ISO is not needed)

Source is in [`software/stick6test/`](software/stick6test/) and builds with [ngdevkit](https://github.com/dciabrin/ngdevkit).

## Tested on

- Neo Geo CD (top-loader)

## License

- Code: MIT, see [`LICENSE`](LICENSE)
- Hardware: CERN-OHL-P v2
- Docs and images: CC BY 4.0

No BIOS, game ROMs or SNK artwork are included in this repository.


## Credits
Hardware designed by Julian W. Blake (https://www.instagram.com/pnwtroniks)

Software support, and SF2 port by Teo Tormo (https://www.instagram.com/teotormo)
