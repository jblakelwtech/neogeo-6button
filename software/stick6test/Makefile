# stick6test - Neo Geo 6-button stick tester
#
# Needs: m68k binutils + gcc (preprocessor only), sdcc (sdasz80/sdldz80), python3
#   Ubuntu/Debian: apt install binutils-m68k-linux-gnu gcc-m68k-linux-gnu sdcc python3
#
# Outputs (build/):
#   stick6test.neo           single-file cart for NeoSD / MiSTer / Geolith
#   stick6test/ + neogeo.xml loose ROMs + MAME software list entry
#   cd/stick6test-cd.cue/.bin, cd/stick6test-cd.iso   Neo Geo CD disc ("make cd";
#                            also needs genisoimage)

NAME     = stick6test
B        = build
R        = $(B)/$(NAME)
M68K     = m68k-linux-gnu-
PYTHON   = python3

PROM = $(R)/$(NAME)-p1.p1
SROM = $(R)/$(NAME)-s1.s1
MROM = $(R)/$(NAME)-m1.m1
VROM = $(R)/$(NAME)-v1.v1
CROM1 = $(R)/$(NAME)-c1.c1
CROM2 = $(R)/$(NAME)-c2.c2
ROMS = $(PROM) $(SROM) $(MROM) $(VROM) $(CROM1) $(CROM2)

ROMTOOL = $(PYTHON) tools/romtool.py -p $(PROM) -s $(SROM) -m $(MROM) \
          -v $(VROM) -c $(CROM1) $(CROM2) -n $(NAME) \
          -l "6-Button Stick Tester" -y 2026 --publisher Homebrew

all: $(B)/$(NAME).neo $(B)/neogeo.xml

$(R):
	mkdir -p $@

# ---- 68k program ROM (1 MB, byte-swapped as on a real P ROM) --------------
$(B)/$(NAME).o: src/$(NAME).S | $(R)
	$(M68K)gcc -m68000 -x assembler-with-cpp -c $< -o $@ -Wa,-a=$(B)/$(NAME).lst

$(B)/$(NAME).elf: $(B)/$(NAME).o src/link.ld
	$(M68K)ld -T src/link.ld $< -o $@

$(PROM): $(B)/$(NAME).elf
	$(M68K)objcopy -O binary --reverse-bytes=2 $< $@
	truncate -s 1M $@

# ---- fix layer font -------------------------------------------------------
$(SROM): tools/mkfont.py tools/font8x8_basic.h | $(R)
	$(PYTHON) tools/mkfont.py tools/font8x8_basic.h $@

# ---- Z80 sound driver (nullsound) -----------------------------------------
$(B)/driver.rel: sound/driver.s
	cd sound && sdasz80 -g -l -p -u -o ../$@ driver.s

$(B)/driver.ihx: $(B)/driver.rel sound/nullsound.lib
	sdldz80 -b DATA=0xf800 -i $@ sound/nullsound.lib $<

$(MROM): $(B)/driver.ihx | $(R)
	objcopy -I ihex -O binary $< $@ --pad-to 131072

# ---- unused sound samples and sprites (blank) -----------------------------
$(VROM): | $(R)
	truncate -s 512K $@
$(CROM1) $(CROM2): | $(R)
	truncate -s 1M $@

# ---- Neo Geo CD ------------------------------------------------------------
CD = $(B)/cd

$(CD):
	mkdir -p $@

$(CD)/$(NAME)-cd.o: src/$(NAME).S | $(CD)
	$(M68K)gcc -m68000 -DTARGET_CD -x assembler-with-cpp -c $< -o $@ -Wa,-a=$(CD)/$(NAME)-cd.lst

$(CD)/$(NAME)-cd.elf: $(CD)/$(NAME)-cd.o src/link.ld
	$(M68K)ld -T src/link.ld $< -o $@

$(CD)/$(NAME).prg: $(CD)/$(NAME)-cd.elf
	$(M68K)objcopy -O binary $< $@

$(CD)/$(NAME).z80: $(B)/driver.ihx | $(CD)
	objcopy -I ihex -O binary $< $@

$(CD)/$(NAME)-cd.cue: tools/mkcd.py $(CD)/$(NAME).prg $(SROM) $(CD)/$(NAME).z80
	$(PYTHON) tools/mkcd.py $(CD)/$(NAME).prg $(SROM) $(CD)/$(NAME).z80 $(CD)

cd: $(CD)/$(NAME)-cd.cue

# ---- packaging ------------------------------------------------------------
$(B)/$(NAME).neo: $(ROMS)
	$(ROMTOOL) -b cartridge -f neo -o $@

$(B)/neogeo.xml: $(ROMS)
	$(ROMTOOL) -b hash -f mame -o $@

# ---- run in MAME (needs your own AES BIOS in ~/mame/roms or -rp) ---------
mame: all
	mame aes -hash $(B) -rp "$(B);$(HOME)/mame/roms" -cart $(NAME) -skip_gameinfo

clean:
	rm -rf $(B)

.PHONY: all clean mame cd
