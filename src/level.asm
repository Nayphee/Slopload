; ------------------------------------------------------------
; level.asm  -  SlopLoad's level loader: the files a game loads later
;
; slopload.py -levels FILE,... -levelsat ADDR puts this code at ADDR
; (assembled there: it loads with the program, as -also's files do) and
; the files after the program on the tape, each with a pilot of its own.
; The game, when it wants one:
;
;         lda #n                  ; the file: 0 the first of -levels
;         jsr ADDR
;
; and it is back with the file in memory where its load address puts it,
; the carry clear, x/y the address after its last byte. The loader starts
; the motor, finds the file, stops the motor. It reads the tape as stage
; 1 does (src/stage1.asm): polled, no interrupts, the screen off, each
; file's pilot measured for the deck's speed; 2 bits a pulse of pulse set
; 4, every byte xor the file's key. A file is:
;   pilot (class 0), sync (class 3)
;   9 bytes: lv_magic, the file's number, its address, its length (low,
;            then (length + 255) / 256), its key, a spare 0, a check (all
;            nine xor to lv_seed: never a block's header of the main
;            load's, whose nine xor to hseed, nor that one of these)
;   the data, a check byte (as a block's: src/core.asm's b_data)
; A file before the one wanted is passed over. A tape error (a bad check
; byte, or a gap in the file: the tape stopped) or a file past the one
; wanted turns the border red (lverr) and
; the loader goes on looking: the player rewinds a little, or to the
; file. It never gives up.
;
; What it uses, and how it leaves things:
;   - no zero page; its variables are its own bytes
;   - interrupts off while it runs (the i flag comes back as it was);
;     RESTORE's NMI goes where it goes in the game: the KERNAL's handler,
;     with the KERNAL in, comes back, too late for the tape (a tape error)
;   - $01 comes back as it was, the motor off, whatever it was (all ram
;     too); while it loads the ROMs are as the game has them, the i/o in,
;     and under $d000-$dfff nothing can load
;   - the screen off while it loads: $d011 comes back as it was with bit 7
;     clear, $d015 and $d020 as they were, at the bottom of a frame
;   - CIA 2's timers and interrupt mask, and CIA 1's timer B, are the
;     loader's while it runs: stopped, CIA 2's interrupts off, when it
;     is back. CIA 1's timer A and mask are not touched (interrupts it
;     flagged meanwhile are lost)
; ------------------------------------------------------------
        incasm "abi.asm"

lvbase = $c000                  ; set by slopload.py (-levelsat)
lvstripe = $8e                  ; stx $d020: the border's lines ($2c, bit: a flat border's tape)
lverr = 2                       ; the border after an error (10 where red is the border's own)
lv_magic = $a7
lv_seed = $96                   ; ($5a up to 1.0-rc29, whose check byte was the data's xor)

*=lvbase
level   php
        sei
        cld
        sta lvwant
        lda #lvstripe
        sta lvstr
        lda $01
        sta lvs01
        and #3                  ; the i/o in, the motor on; the ROMs as the game
        bne @io                 ; has them (the KERNAL in, RESTORE's nmi is its),
        lda #1                  ; or neither ($34 or $30: all ram)
@io     ora #$14
        sta $01
        lda $d011
        and #$7f
        sta lvs11
        and #$ef                ; the screen off (no bad lines) from the next
        sta $d011               ; frame on, the rest of this one in its own mode
        lda $d015
        sta lvs15
        lda $d020
        sta lvs20
        lda #0
        sta $d015
        sta $dd05               ; cia 2's timers: the quantum, and the count of them
        sta $dd07
        lda #$7f
        sta $dc06               ; cia 1's timer b: the stopwatch ($ff7f)
        sta $dd0d               ; cia 2: no interrupts
        lda $dd0d
        lda #tb_start
        sta $dd06
        lda #$ff
        sta $dc07

; ---- find a pilot, measure it, wait for the sync pulse (stage 1's) ----
lvsync  lda #h_def-1
        sta $dd04               ; wide window until measured
        ldy #0                  ; y = pilot pulses so far
        sty lvcal
@p      jsr lvgetp
        cpx #7
        bcc @nc0                ; not class 0
        cpx #tb_start
        bcs lvsync              ; gap or glitch
        iny
        cpy #cal_start
        bne @n1
        lda #cia_ta_run
        sta $dc0f               ; stopwatch from $ff7f
@n1     cpy #cal_end
        bne @p
        lda #$fe                ; 64 pulses of 4h = 256h cycles: the high byte
        sec                     ; gone by is h rounded, less 1: the latch for
        sbc $dc07               ; a period of h
        sta $dd04
        sta lvcal               ; non-zero: measured
        bne @p                  ; (always)
@nc0    cpx #3
        bcs lvsync              ; class 1 or 2 inside a pilot: noise
        lda lvcal
        beq lvsync              ; class 3 before the measurement

; ---- synced: the nine bytes, then the file if it is the one ----
        ldy #0
        lda #lv_seed
        sta lvchk
@h      jsr lvgetb
        bcc lvsync              ; a gap: no header
        sta lvhdr,y
        eor lvchk
        sta lvchk
        iny
        cpy #9
        bne @h
        lda lvchk               ; (data that looked like a pilot, or a
        bne lvsync              ; damaged header: not known to be ours)
        lda lvhdr
        cmp #lv_magic
        bne lvsync
        lda lvhdr+1
        cmp lvwant
        beq @ours
        bcc lvsync              ; one before it: passed over
        bcs lvbad               ; past it: the tape must go back
@ours   lda #lvstripe           ; (the lines on again after an error)
        sta lvstr
        lda lvhdr+2
        sta lvdst+1
        lda lvhdr+3
        sta lvdst+2
        lda #chkseed
        sta lvchk
@ld     jsr lvgetb
        bcc lvbad               ; a gap: the tape stopped in the file
        eor lvhdr+6
lvdst   = *
        sta $ffff
        adc lvchk               ; (and 1: lvgetb leaves the carry set)
        sta lvchk
        inc lvdst+1
        bne @n
        inc lvdst+2
@n      dec lvhdr+4
        bne @ld
        dec lvhdr+5
        bne @ld
        jsr lvgetb
        bcc lvbad
        cmp lvchk
        beq lvdone
lvbad   lda #$2c                ; the lines off, the border the error's
        sta lvstr
        lda #lverr
        sta $d020
        jmp lvsync

lvdone  lda #0                  ; (tests stop here: the file is in)
        sta $dd0e
        sta $dd0f
        sta $dc0f
        lda lvs20
        sta $d020
lvbot   bit $d011               ; the screen on at a frame's bottom (line 256
        bpl lvbot               ; on): just above the picture, a frame of bars
        lda lvs15
        sta $d015
        lda lvs11
        sta $d011
        lda lvs01               ; (last: the i/o may be out in it)
        ora #$20                ; the motor off
        sta $01
        ldx lvdst+1
        ldy lvdst+2
        plp
        clc
        rts

; ------------------------------------------------------------
; lvgetb  read one byte (4 pulses of 2 bits, msb first)
;   out:  a = byte, c set; c clear: a gap or a glitch, no byte
;   uses: a, x
; lvgetp  wait for the next tape edge and measure the pulse
;   out:  x = cia2 timer b (11 - quanta since the last edge)
;   uses: a, x
; ------------------------------------------------------------
lvgetb  lda #1                  ; marker bit, shifted out after 4 pulses
@pl     sta lvsr
        jsr lvgetp
        cpx #tb_start
        bcs @gap
        lda lvsr
        asl a
        asl a
        ora lvdtab,x
        bcc @pl
        rts
@gap    clc
        rts

lvgetp  lda #$10
@w      bit $dc0d               ; flag: an edge from the tape
        beq @w
        lda #cia_ta_run
        sta $dd0e               ; quantum timer back to phase 0
        ldx $dd06               ; quanta left
        lda #cia_tb_count
        sta $dd0f               ; count quanta again from 11
lvstr   stx $d020               ; the border's lines (bit: off)
        rts

; timer b value (0 to 10) -> 2 bits
lvdtab  byte 3,3,3,2,2,1,1,0,0,0,0

lvwant  byte 0                  ; the file wanted
lvcal   byte 0                  ; non-zero once the pilot has been measured
lvchk   byte 0
lvsr    byte 0                  ; the byte being put together
lvhdr   byte 0,0,0,0,0,0,0,0,0
lvs01   byte 0                  ; as they were
lvs11   byte 0
lvs15   byte 0
lvs20   byte 0
lvend
