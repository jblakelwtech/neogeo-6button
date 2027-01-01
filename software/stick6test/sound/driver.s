;;; Minimal sound driver: nullsound (ngdevkit) with only the
;;; BIOS-required commands. This tester plays no sound.
        .include "helpers.inc"
        .area   CODE
cmd_jmptable::
        jp      snd_command_unused
        jp      snd_command_01_prepare_for_rom_switch
        jp      snd_command_unused
        jp      snd_command_03_reset_driver
        init_unused_cmd_jmptable
