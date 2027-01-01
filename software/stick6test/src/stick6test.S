/*
 * stick6test - Neo Geo AES/MVS 6-button stick tester
 *
 * Shows every input on both controller ports, live, with any number of
 * simultaneous presses. Each frame it scans two banks per port:
 *   bank 0: OUT0 low  -> joystick + LP MP HP LK on the A B C D lines
 *   bank 1: OUT0 high -> MK HK on the A B lines (C D are spares, tied high)
 *
 * Hardware notes
 *   REG_POUTPUT ($380001): bits 0-2 = P1 OUT0-2, bits 3-5 = P2 OUT0-2
 *   REG_P1CNT / REG_P2CNT: bit0 U, 1 D, 2 L, 3 R, 4 A, 5 B, 6 C, 7 D (0 = pressed)
 *   REG_STATUS_B: bit0 P1 start, 1 P1 select, 2 P2 start, 3 P2 select (0 = pressed)
 *
 * The cartridge header layout and security code follow ngdevkit's crt0
 * (https://github.com/dciabrin/ngdevkit).
 *
 * Build with -DTARGET_CD for the Neo Geo CD (.PRG file). Differences:
 *   - VBlank is interrupt level 2 and Timer is level 1 (swapped vs. cart)
 *   - vectors 16-24 point into the CD system ROM (CD drive interrupts)
 *   - header byte $107 = CDDA flag, word $13A = 0 (no Z80 CDDA mailbox)
 *   - no REG_CRTFIX write: the fix tiles come from the FIX file in RAM
 */

/* ---- hardware registers ---------------------------------------------- */
#define REG_P1CNT          0x300000
#define REG_WATCHDOG       0x300001
#define REG_P2CNT          0x340000
#define REG_STATUS_B       0x380000
#define REG_POUTPUT        0x380001
#define REG_CRTFIX         0x3a001b
#define REG_PALBANK0       0x3a001f
#define REG_VRAMADDR       0x3c0000
#define REG_VRAMRW         0x3c0002
#define REG_VRAMMOD        0x3c0004
#define REG_IRQACK         0x3c000c
#define PALRAM             0x400000
#define PAL_BACKDROP       0x401ffe
#define FIXMAP             0x7000

/* ---- BIOS ------------------------------------------------------------ */
#define BIOS_SYSTEM_MODE   0x10fd80
#define BIOS_USER_REQUEST  0x10fdae
#define SYSTEM_INT1        0xc00438
#define SYSTEM_RETURN      0xc00444

/* ---- configuration --------------------------------------------------- */
/* Value written to REG_POUTPUT for each bank. OUT0 is bit 0 for P1 and
 * bit 3 for P2, so bank 1 sets both at once. */
#define BANK0_SELECT       0x00
#define BANK1_SELECT       0x09
/* Busy-wait after switching banks (~30us), far longer than the mux needs */
#define SETTLE_LOOPS       40

/* Fix-layer palettes (value pre-shifted into the tile word) */
#define PAL_DIM            0x1000
#define PAL_LIT            0x2000
#define PAL_TITLE          0x3000
#define PAL_HINT           0x4000
#define PAL_FAULT          0x5000

/* ---- work RAM -------------------------------------------------------- */
#define VAR_VBLANK         0x100100   /* byte, set by the VBlank IRQ   */
#define VAR_INPUTS         0x100102   /* 5 bytes, see IN_* below      */
#define VAR_FRAME          0x100108   /* word, frame counter          */
#define IN_P1B0            0
#define IN_P1B1            1
#define IN_P2B0            2
#define IN_P2B1            3
#define IN_STATUS          4

        .text
        .global _start

/* ===================================================================== */
/* 68k vector table                                                      */
/* ===================================================================== */
_start:
        dc.l    0x0010f300              /* initial SSP                    */
        dc.l    0x00c00402              /* initial PC (BIOS reset)        */
        dc.l    0x00c00408              /* bus error                      */
        dc.l    0x00c0040e              /* address error                  */
        dc.l    0x00c00414              /* illegal instruction            */
        dc.l    0x00c0041a              /* division by zero               */
        dc.l    0x00c0041a              /* CHK                            */
        dc.l    0x00c0041a              /* TRAPV                          */
        dc.l    0x00c0041a              /* privilege violation            */
        dc.l    0x00c00420              /* trace                          */
        dc.l    0x00c00426              /* line 1010                      */
        dc.l    0x00c00426              /* line 1111                      */
#ifdef TARGET_CD
        .fill   3, 4, 0x00c00426
        dc.l    0x00c0042c              /* uninitialized interrupt        */
        dc.l    0x00c00522, 0x00c00528, 0x00c0052e, 0x00c00534
        dc.l    0x00c0053a, 0x00c004f2, 0x00c004ec, 0x00c004e6
        dc.l    0x00c004e0              /* spurious interrupt             */
        dc.l    timer_irq               /* level 1: timer (CD)            */
        dc.l    vblank_irq              /* level 2: VBlank (CD)           */
        dc.l    irq3                    /* level 3                        */
        .fill   4, 4, 0x00c00426
#else
        .fill   3, 4, 0xffffffff
        dc.l    0x00c0042c              /* uninitialized interrupt        */
        .fill   8, 4, 0xffffffff
        dc.l    0x00c00432              /* spurious interrupt             */
        dc.l    vblank_irq              /* level 1: VBlank                */
        dc.l    timer_irq               /* level 2: timer                 */
        dc.l    0                       /* level 3                        */
        .fill   4, 4, 0
#endif
        .fill   16, 4, 0xffffffff       /* TRAP #n                        */
        .fill   16, 4, 0xffffffff       /* reserved                       */

/* ===================================================================== */
/* Cartridge header ($100)                                               */
/* ===================================================================== */
        .org    0x100
#ifdef TARGET_CD
        .ascii  "NEO-GEO\2"              /* $107 = CDDA flag               */
#else
        .ascii  "NEO-GEO\0"
#endif
        dc.w    0x1606                  /* NGH number (homebrew)          */
        dc.l    0x00100000              /* program size                   */
        dc.l    0x00100000              /* backup RAM start (unused)      */
        dc.w    0x0000                  /* backup RAM size                */
        dc.b    2                       /* eye catcher: none              */
        dc.b    0                       /* eye catcher sprite bank        */
        dc.l    soft_dip                /* JP                             */
        dc.l    soft_dip                /* US                             */
        dc.l    soft_dip                /* EU                             */

        .org    0x122
        jmp     user_entry.l            /* USER                           */
        jmp     just_return.l           /* PLAYER_START                   */
        jmp     just_return.l           /* DEMO_END                       */
        jmp     just_return.l           /* COIN_SOUND                     */
#ifdef TARGET_CD
        dc.w    0x0000                  /* $13A: no Z80 CDDA mailbox      */
        .fill   68, 1, 0xff
#else
        .fill   70, 1, 0xff
#endif
        dc.w    0x0000

        .org    0x182
        dc.l    security_code
security_code:
        dc.w    0x7600, 0x4a6d, 0x0a14, 0x6600, 0x003c, 0x206d, 0x0a04, 0x3e2d
        dc.w    0x0a08, 0x13c0, 0x0030, 0x0001, 0x3210, 0x0c01, 0x00ff, 0x671a
        dc.w    0x3028, 0x0002, 0xb02d, 0x0ace, 0x6610, 0x3028, 0x0004, 0xb02d
        dc.w    0x0acf, 0x6606, 0xb22d, 0x0ad0, 0x6708, 0x5088, 0x51cf, 0xffd4
        dc.w    0x3607, 0x4e75, 0x206d, 0x0a04, 0x3e2d, 0x0a08, 0x3210, 0xe049
        dc.w    0x0c01, 0x00ff, 0x671a, 0x3010, 0xb02d, 0x0ace, 0x6612, 0x3028
        dc.w    0x0002, 0xe048, 0xb02d, 0x0acf, 0x6606, 0xb22d, 0x0ad0, 0x6708
        dc.w    0x5888, 0x51cf, 0xffd8, 0x3607, 0x4e75

/* Software DIP block: 16-char name, no time/int/enum settings */
soft_dip:
        .ascii  "STICK6 TESTER   "
        dc.b    0xff, 0xff, 0xff, 0xff  /* 2 time settings: unused       */
        dc.b    0xff, 0xff              /* 2 count settings: unused      */
        .fill   10, 1, 0                /* 10 option settings: unused    */
        .even

/* ===================================================================== */
/* BIOS entry points and interrupts                                      */
/* ===================================================================== */
user_entry:
        move.b  %d0, REG_WATCHDOG
        move.b  BIOS_USER_REQUEST, %d0
        cmp.b   #2, %d0                 /* 2 = game                       */
        beq     main
        cmp.b   #3, %d0                 /* 3 = MVS title                  */
        beq     main
        jmp     SYSTEM_RETURN           /* 0 = init, 1 = eye catcher      */

just_return:
        rts

vblank_irq:
        btst    #7, BIOS_SYSTEM_MODE    /* BIOS still in control?         */
        bne.s   1f
        jmp     SYSTEM_INT1
1:      move.w  #4, REG_IRQACK
        move.b  %d0, REG_WATCHDOG
        st      VAR_VBLANK
        rte

timer_irq:
        move.w  #2, REG_IRQACK
        rte

#ifdef TARGET_CD
irq3:
        move.w  #1, REG_IRQACK
        rte
#endif

/* ===================================================================== */
/* Main program (never returns)                                          */
/* ===================================================================== */
main:
        move    #0x2700, %sr
        move.w  #7, REG_IRQACK
        move.b  %d0, REG_WATCHDOG
        lea     0x10f300, %sp
#ifndef TARGET_CD
        move.b  #1, REG_CRTFIX          /* use the cartridge's S ROM     */
#endif
        move.b  #1, REG_PALBANK0
        move.b  #BANK0_SELECT, REG_POUTPUT

        bsr     init_palettes
        bsr     clear_fix
        bsr     draw_static
        clr.w   VAR_FRAME
        move.b  #0xff, VAR_INPUTS+IN_P1B0
        move    #0x2000, %sr            /* enable interrupts              */

main_loop:
        clr.b   VAR_VBLANK
1:      move.b  %d0, REG_WATCHDOG
        tst.b   VAR_VBLANK
        beq.s   1b
        bsr     read_inputs
        bsr     draw_items
        bsr     draw_counts
        bsr     draw_raw
        addq.w  #1, VAR_FRAME
        bra     main_loop

/* --------------------------------------------------------------------- */
/* Scan both banks on both ports                                         */
/* --------------------------------------------------------------------- */
read_inputs:
        move.b  #BANK0_SELECT, REG_POUTPUT
        bsr     settle
        move.b  REG_P1CNT, VAR_INPUTS+IN_P1B0
        move.b  REG_P2CNT, VAR_INPUTS+IN_P2B0
        move.b  #BANK1_SELECT, REG_POUTPUT
        bsr     settle
        move.b  REG_P1CNT, VAR_INPUTS+IN_P1B1
        move.b  REG_P2CNT, VAR_INPUTS+IN_P2B1
        move.b  #BANK0_SELECT, REG_POUTPUT  /* leave stick in normal mode */
        move.b  REG_STATUS_B, VAR_INPUTS+IN_STATUS
        rts

settle:
        move.w  #SETTLE_LOOPS, %d0
1:      dbra    %d0, 1b
        rts

/* --------------------------------------------------------------------- */
/* Palettes                                                              */
/* --------------------------------------------------------------------- */
init_palettes:
        lea     PALRAM, %a0
        lea     palette_data, %a1
        move.w  #(palette_end - palette_data) / 2 - 1, %d0
1:      move.w  (%a1)+, (%a0)+
        dbra    %d0, 1b
        move.w  #0x0002, PAL_BACKDROP   /* dark blue background           */
        rts

/* --------------------------------------------------------------------- */
/* Fix layer helpers                                                     */
/* --------------------------------------------------------------------- */
clear_fix:
        move.w  #FIXMAP, REG_VRAMADDR
        move.w  #1, REG_VRAMMOD
        move.w  #40*32 - 1, %d0
1:      move.w  #0x0020, REG_VRAMRW     /* space tile                     */
        dbra    %d0, 1b
        rts

/* d0.w = x, d1.w = y  ->  sets VRAM pointer, horizontal auto-increment */
set_xy:
        move.w  %d0, %d3
        lsl.w   #5, %d3
        add.w   %d1, %d3
        add.w   #FIXMAP, %d3
        move.w  %d3, REG_VRAMADDR
        move.w  #32, REG_VRAMMOD
        rts

/* a0 = string, d0.w = x, d1.w = y, d2.w = palette */
print:
        bsr     set_xy
1:      moveq   #0, %d3
        move.b  (%a0)+, %d3
        beq.s   2f
        or.w    %d2, %d3
        move.w  %d3, REG_VRAMRW
        bra.s   1b
2:      rts

/* Static text table: x, y, palette, string (x = 0xffff ends) */
draw_static:
        lea     static_table, %a1
1:      move.w  (%a1)+, %d0
        cmp.w   #0xffff, %d0
        beq.s   2f
        move.w  (%a1)+, %d1
        move.w  (%a1)+, %d2
        movea.l (%a1)+, %a0
        bsr     print
        bra.s   1b
2:      rts

/* Live items: x, y, input byte, bit mask, lit palette, string */
draw_items:
        lea     item_table, %a1
        lea     VAR_INPUTS, %a2
1:      move.w  (%a1)+, %d0
        cmp.w   #0xffff, %d0
        beq.s   3f
        move.w  (%a1)+, %d1
        move.w  (%a1)+, %d4             /* input byte index               */
        move.w  (%a1)+, %d5             /* mask                           */
        move.w  (%a1)+, %d6             /* palette when pressed           */
        movea.l (%a1)+, %a0
        move.w  #PAL_DIM, %d2
        move.b  (%a2, %d4.w), %d7
        and.b   %d5, %d7
        bne.s   2f                      /* bit high = released            */
        move.w  %d6, %d2
2:      bsr     print
        bra.s   1b
3:      rts

/* --------------------------------------------------------------------- */
/* Simultaneous-press counters                                           */
/* --------------------------------------------------------------------- */
draw_counts:
        lea     VAR_INPUTS, %a2
        /* player 1 */
        moveq   #0, %d7
        move.b  IN_P1B0(%a2), %d3
        not.b   %d3
        bsr     popcount
        move.b  IN_P1B1(%a2), %d3
        not.b   %d3
        and.b   #0x30, %d3              /* MK HK only                     */
        bsr     popcount
        move.b  IN_STATUS(%a2), %d3
        not.b   %d3
        and.b   #0x03, %d3
        bsr     popcount
        move.w  #5+5, %d0
        move.w  #21, %d1
        bsr     print_dec2
        /* player 2 */
        moveq   #0, %d7
        move.b  IN_P2B0(%a2), %d3
        not.b   %d3
        bsr     popcount
        move.b  IN_P2B1(%a2), %d3
        not.b   %d3
        and.b   #0x30, %d3
        bsr     popcount
        move.b  IN_STATUS(%a2), %d3
        not.b   %d3
        and.b   #0x0c, %d3
        bsr     popcount
        move.w  #24+5, %d0
        move.w  #21, %d1
        bsr     print_dec2
        rts

/* adds the number of set bits in d3.b to d7 */
popcount:
1:      tst.b   %d3
        beq.s   2f
        move.b  %d3, %d0
        subq.b  #1, %d0
        and.b   %d0, %d3
        addq.w  #1, %d7
        bra.s   1b
2:      rts

/* d7.w (0-99) printed as two digits at d0,d1 */
print_dec2:
        bsr     set_xy
        andi.l  #0xffff, %d7
        divu    #10, %d7
        move.w  #PAL_DIM, %d2           /* zero shown dim                 */
        tst.l   %d7                     /* remainder:quotient both zero?  */
        beq.s   1f
        move.w  #PAL_LIT, %d2
1:      move.w  %d7, %d3
        add.w   #'0', %d3
        or.w    %d2, %d3
        move.w  %d3, REG_VRAMRW
        swap    %d7
        move.w  %d7, %d3
        add.w   #'0', %d3
        or.w    %d2, %d3
        move.w  %d3, REG_VRAMRW
        rts

/* --------------------------------------------------------------------- */
/* Raw register bits and frame counter                                   */
/* --------------------------------------------------------------------- */
draw_raw:
        lea     VAR_INPUTS, %a2
        move.w  #5+3, %d0
        move.w  #23, %d1
        move.b  IN_P1B0(%a2), %d4
        bsr     print_bin8
        move.w  #5+3, %d0
        move.w  #24, %d1
        move.b  IN_P1B1(%a2), %d4
        bsr     print_bin8
        move.w  #24+3, %d0
        move.w  #23, %d1
        move.b  IN_P2B0(%a2), %d4
        bsr     print_bin8
        move.w  #24+3, %d0
        move.w  #24, %d1
        move.b  IN_P2B1(%a2), %d4
        bsr     print_bin8
        /* frame counter */
        move.w  #11, %d0
        move.w  #28, %d1
        bsr     set_xy
        move.w  VAR_FRAME, %d4
        moveq   #3, %d5
1:      rol.w   #4, %d4
        move.w  %d4, %d3
        and.w   #0x000f, %d3
        lea     hex_digits, %a0
        move.b  (%a0, %d3.w), %d3
        or.w    #PAL_DIM, %d3
        move.w  %d3, REG_VRAMRW
        dbra    %d5, 1b
        rts

/* d4.b printed MSB first as 0/1 at d0,d1; zeros (pressed) are lit */
print_bin8:
        bsr     set_xy
        moveq   #7, %d5
1:      btst    %d5, %d4
        beq.s   2f
        move.w  #PAL_DIM + '1', %d3
        bra.s   3f
2:      move.w  #PAL_LIT + '0', %d3
3:      move.w  %d3, REG_VRAMRW
        dbra    %d5, 1b
        rts

/* ===================================================================== */
/* Data                                                                  */
/* ===================================================================== */
        .even
palette_data:
        /* palette 0: unused */
        .rept   16
        dc.w    0x8000
        .endr
        /* 1 dim, 2 lit, 3 title, 4 hint, 5 fault (index 1 = text color) */
        dc.w    0x8000, 0x0666
        .fill   14, 2, 0
        dc.w    0x8000, 0x0ff2
        .fill   14, 2, 0
        dc.w    0x8000, 0x0fff
        .fill   14, 2, 0
        dc.w    0x8000, 0x048c
        .fill   14, 2, 0
        dc.w    0x8000, 0x0f33
        .fill   14, 2, 0
palette_end:

hex_digits:
        .ascii  "0123456789ABCDEF"

/* x, y, palette, string */
        .macro  TEXT x, y, pal, str
        dc.w    \x, \y, \pal
        dc.l    \str
        .endm

/* x, y, input byte, mask, lit palette, string */
        .macro  ITEM x, y, src, mask, pal, str
        dc.w    \x, \y, \src, \mask, \pal
        dc.l    \str
        .endm

/* All static labels for one player, column c */
        .macro  PLAYER_STATIC c, name
        TEXT    \c+1, 5, PAL_TITLE, \name
        TEXT    \c, 12, PAL_HINT, s_hint_a
        TEXT    \c+4, 12, PAL_HINT, s_hint_b
        TEXT    \c+8, 12, PAL_HINT, s_hint_c
        TEXT    \c, 15, PAL_HINT, s_hint_d
        TEXT    \c+4, 15, PAL_HINT, s_hint_a2
        TEXT    \c+8, 15, PAL_HINT, s_hint_b2
        TEXT    \c, 19, PAL_HINT, s_spare
        TEXT    \c, 21, PAL_DIM, s_held
        TEXT    \c, 23, PAL_DIM, s_b0
        TEXT    \c, 24, PAL_DIM, s_b1
        .endm

/* All live items for one player: column c, bank-0 byte b0, bank-1 byte b1,
 * start and select masks in REG_STATUS_B */
        .macro  PLAYER_ITEMS c, b0, b1, st, sel
        ITEM    \c+4, 7, \b0, 0x01, PAL_LIT, s_up
        ITEM    \c, 8, \b0, 0x04, PAL_LIT, s_left
        ITEM    \c+6, 8, \b0, 0x08, PAL_LIT, s_right
        ITEM    \c+3, 9, \b0, 0x02, PAL_LIT, s_down
        ITEM    \c, 11, \b0, 0x10, PAL_LIT, s_lp
        ITEM    \c+4, 11, \b0, 0x20, PAL_LIT, s_mp
        ITEM    \c+8, 11, \b0, 0x40, PAL_LIT, s_hp
        ITEM    \c, 14, \b0, 0x80, PAL_LIT, s_lk
        ITEM    \c+4, 14, \b1, 0x10, PAL_LIT, s_mk
        ITEM    \c+8, 14, \b1, 0x20, PAL_LIT, s_hk
        ITEM    \c, 17, IN_STATUS, \st, PAL_LIT, s_start
        ITEM    \c+6, 17, IN_STATUS, \sel, PAL_LIT, s_select
        ITEM    \c+6, 19, \b1, 0x40, PAL_FAULT, s_x1
        ITEM    \c+9, 19, \b1, 0x80, PAL_FAULT, s_x2
        .endm

static_table:
        TEXT    6, 3, PAL_TITLE, s_title
        PLAYER_STATIC 5, s_p1
        PLAYER_STATIC 24, s_p2
        TEXT    5, 26, PAL_HINT, s_legend1
        TEXT    5, 27, PAL_HINT, s_legend2
        TEXT    5, 28, PAL_DIM, s_frame
        dc.w    0xffff

item_table:
        PLAYER_ITEMS 5, IN_P1B0, IN_P1B1, 0x01, 0x02
        PLAYER_ITEMS 24, IN_P2B0, IN_P2B1, 0x04, 0x08
        dc.w    0xffff

s_title:        .asciz  "NEO GEO 6-BUTTON STICK TEST"
s_p1:           .asciz  "PLAYER 1"
s_p2:           .asciz  "PLAYER 2"
s_up:           .asciz  "UP"
s_down:         .asciz  "DOWN"
s_left:         .asciz  "LEFT"
s_right:        .asciz  "RIGHT"
s_lp:           .asciz  "LP"
s_mp:           .asciz  "MP"
s_hp:           .asciz  "HP"
s_lk:           .asciz  "LK"
s_mk:           .asciz  "MK"
s_hk:           .asciz  "HK"
s_hint_a:       .asciz  "A"
s_hint_b:       .asciz  "B"
s_hint_c:       .asciz  "C"
s_hint_d:       .asciz  "D"
s_hint_a2:      .asciz  "A*"
s_hint_b2:      .asciz  "B*"
s_start:        .asciz  "START"
s_select:       .asciz  "SELECT"
s_spare:        .asciz  "SPARE"
s_x1:           .asciz  "C*"
s_x2:           .asciz  "D*"
s_held:         .asciz  "HELD"
s_b0:           .asciz  "B0"
s_b1:           .asciz  "B1"
s_legend1:      .asciz  "RAW BITS: D C B A R L D U"
s_legend2:      .asciz  "0=PRESSED  *=BANK 1 (OUT0 HIGH)"
s_frame:        .asciz  "FRAME"
        .even
