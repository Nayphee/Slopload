; ------------------------------------------------------------
; scron.asm  -  the screen on while the loader's own parts load
; (slopload.py -screenon): what goes round a module's init
;
; With -screenon stage 1 and the core's final phase have the screen on
; in a mode the VIC shows as black whatever is in memory ($d011 = $7b:
; the extended colour and bitmap bits both set), so the loading lines
; are in the border alone. The tool changes those two bytes on the tape
; it makes; the core's code is as it always is. A module's init is still
; promised the screen off (MODULES.md), so the tool assembles this with
; the tape's addresses, loads it with the module, and points the core's
; pt_init here (scinit) and, with the music first, the show module's
; hand-over (schand). Round an init:
;   - before it the screen off, at the bottom of a frame (line 251 on:
;     switched off in mid-picture, the rest of that frame would show the
;     background colour and a row of whatever the screen memory holds).
;     With the lines on through the module (-showstripes) they stop
;     first and the border goes black, as the core does it without: the
;     screen off shows the border all over, and the lines would flash
;     across the whole picture. -cycle's step (the core's cycle: inc
;     $d020) is a bit $d020 meanwhile;
;   - the init;
;   - the lines back only once a screen is up again. A module's init
;     leaves the screen off and its first frame turns it on, so they come
;     back after that frame (scframe: the core's pt_frame, or the
;     hand-over's, for one call; then it is a jump to the module's
;     frame). A tune alone never turns the screen on: with the lines on
;     through it, the screen on and black again at a frame's bottom
;     straight after its init (sc_tail), then the lines, to the end.
;     They come back as at a block's end (the core's errshow: a tape
;     error showing stays).
; Without the lines on through the module the core has stopped them and
; made the border black already; what is done here again changes nothing
; (the same bytes stored), the border is left as it is (sc_bord: at the
; music first's hand-over it is the tune's) and scframe isn't used.
;
; And round the module's stop (scstop: the core's pt_stop, or what the
; hand-over makes it): after it the screen off at the bottom of a frame,
; so the module's last picture ends whole, and 40 columns again ($d016 =
; $c8) before the core's final phase turns the screen on and black: a
; module that scrolled left 38, and the window would be narrower at the
; end than at the start. In mid-picture that store can keep the border
; shut for a line.
;
; Two places, both the loader's and free from the core's start to the
; program's: the tape buffer (scat, $0334-$0377: stage 1's header part
; ran there and is done with once the core runs, the core's exit stub
; goes there only after the modules have stopped, and a chain's switch,
; src/chain.asm, starts at $0378), and the bytes from $02a7 (scat2,
; to $02c0: stage 1, whose low part starts there, has finished by then).
; ------------------------------------------------------------
scat = $0334
scat2 = $02a7
sc_init = $c000                 ; the tool's: the init the core calls (the module's, or
                                ; the music first's player's)
sc_hand = $c000                 ; ... the module's, handed over to after the music first
sc_frame = $c000                ; ... the frame the core calls (the module's, or a chain's)
sc_stop = $c000                 ; ... the stop the core calls at the end (the same)
sc_strs = 0                     ; $20: the lines on through the module (the core's pt_strs)
sc_bord = $2c                   ; $8c (sty): the border black for an init; $2c (bit): as it is
sc_tail = $60                   ; after sc_init: $60 (rts), or $ea (nop): a tune alone, the
                                ; lines on: on to scblk
sc_cyoff = $d0                  ; the core's cycle byte for an init ($2c with -cycle) and
sc_cyon = $d0                   ; after it ($ee); without -cycle the byte as it is
sc_last = $078e                 ; the lines back: the core's errshow; or its stroff (they
                                ; stay off)
strph = $0668                   ; the core's (its symbols, by the core the tape has)
stroff = $078e
cycle = $0628

*=scat2
; ------------------------------------------------------------
; scstop   the core's pt_stop (the hand-over's, +83): the module's stop
; scframe  the core's pt_frame (the hand-over's, +81), where the lines
;          go on through the module: its first frame, then the lines
;          back; a jump to the frame from then on
;   out:   the frame's carry
;   uses:  as the routine called; a, x, y
; ------------------------------------------------------------
scstop  jsr sc_stop
        jsr scw                 ; the screen off at the frame's bottom
        lda #$c8
        sta $d016               ; 40 columns, no fine scroll (the core: the screen on)
        rts

scframe jsr sc_frame            ; (the jsr a jmp after the first call)
        php
        lda #$4c
        sta scframe
        jsr scon
        plp
        rts
scend2

*=scat
; ------------------------------------------------------------
; scinit  the core's pt_init: the first init
; schand  the show module's hand-over (+79): the module's init, after
;         the music first
;   uses: as the init called; a, x, y
; ------------------------------------------------------------
scinit  jsr scpre
        jsr sc_init
        byte sc_tail            ; rts, or nop
scblk   jsr scw                 ; a tune alone, the lines on: at the frame's bottom
        lda #$7b                ; the screen on and black for good
        sta $d011
scon    lda #sc_strs
        sta strph               ; the border the loader's again, or not
        lda #sc_cyon
        sta cycle
        jmp sc_last             ; the lines on (or a tape error showing), or off still

schand  jsr scpre
        jmp sc_hand

; scpre  the lines and the border's step off, the screen off from the
; next frame on
; scw    the screen off at the bottom of this frame (line 251 on)
;   uses: a, y (x: the effects core's stroff)
scpre   ldy #0
        sty strph               ; (no block's end turns the lines on meanwhile)
        jsr stroff
        lda #sc_cyoff
        sta cycle
        byte sc_bord,$20,$d0    ; sty $d020, or bit $d020
scw     bit $d011
        bmi scv
        lda $d012
        cmp #251
        bcc scw
scv     lda #$0b
        sta $d011
        rts
scend
