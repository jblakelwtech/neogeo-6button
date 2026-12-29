# FAQ

## Using it

### Does it work with normal Neo Geo games?
Yes. Normal games never utilize OUT0 on the Neo Geo controller port, so the stick always sits in bank 0 and they see a regular A B C D stick. MK and HK do nothing in those games.

### Which games use MK and HK?
Only software that pulses OUT0 and reads the port a second time: the stick6test ROM, homebrew written for this stick, and ports of 6 button games designed with this code in mind, like Teo Tormo's port of Street Fighter II Champion Edition. No stock Neo Geo game uses the extra two buttons.

### Is the A B C D layout the same as an original Neo Geo stick?
In bank 0 the buttons map to LP = A, MP = B, HP = C, LK = D. On a 2×3 layout that gives A B C across the top and D on the bottom left. That's close to the original 4-in-a-row layout and fine for most games. SNK fighters (KOF, Fatal Fury, Samurai Shodown) usually use A = light punch, B = light kick, C = heavy punch, D = heavy kick, so fighting game players may prefer a different mapping. A layout switch is a possible add-on.

### Does it work on MiSTer?
This is still tbd.

### Does it add input lag?
No. Both banks are read in the same frame, about 40 µs (microseconds) apart. A frame is about 16.7 ms.

## How it works

### Which chip is the multiplexer?
A 74HCT157, a quad 2-input multiplexer: four 2-to-1 switches in one chip, all flipped together by its S pin (pin 1).

### Why HCT and not HC?
HCT inputs switch at TTL (5V) levels, so they read the console's signals reliably. Use the HCT version.

### Which pin is OUT0?
DB15 pin 10, confirmed with a scope. Writing a 1 to the OUT0 bit in `REG_POUTPUT` ($380001) pulls pin 10 LOW. It idles HIGH because of the pull-up.

### What are pins 2 and 9?
Probably OUT1 and OUT2, but this isn't confirmed yet. The out12test ROM pulses OUT1 for 40 µs and OUT2 for 120 µs so you can tell them apart on a scope.

### What does the S pull-up do?
OUT0 is open-collector: the console can pull it low, but it can't drive it high. When released, the line would float and the chip could flip banks randomly. The 10k resistor from pin 1 to +5V holds S high (bank 0) unless the console pulls it low. Only 0.5 mA flows when it does, so it's no strain on the console.

### Why do the button inputs have 10k pull-ups too?
Same idea: each chip input is held high (not pressed) until its button connects it to ground. Directions, Start and Select go straight to the DB15 and don't need them, because the console has its own pull-ups on those lines.

### Why is bank 1 only selected for about 40 µs?
The read itself takes less than a microsecond. The 40 µs is just a generous settle delay in the test ROM, since the chip switches in about 20 ns. The pulse is kept short so the BIOS and normal code always find the stick in bank 0.

### Are MK and HK read less often than the other buttons?
No. Every button, in both banks, is read once per frame as an instant snapshot.

### Can a very short press be missed?
Yes. A press shorter than one frame (16.7 ms) can fall between two reads. That's true of every button on every Neo Geo controller, not just this one. Real taps are usually 40–100 ms, so in practice it doesn't happen.

## Building and troubleshooting

### None of the buttons on a pad pull to 0 V.
Some cheap clone pads (especially USB Saturn clones) use a scanned button matrix where the common side isn't connected to ground. The buttons only close against a scan line, not GND. An OEM pad, or a pad with buttons wired to a common ground, works much better.

