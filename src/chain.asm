; ------------------------------------------------------------
; chain.asm  -  two modules, one after the other (slopload.py -then):
; the first shows while the second's parts load, then the second
; while the program loads. The tool assembles this with the modules'
; entry points and loads it with the first module; the core's pt_init
; is the first's init, its pt_frame and pt_stop come here.
;
; The second module's last block has f_chain in its flags, which the
; core ORs into ld_ev. At the first frame after it:
;   - the core's frame vector moved to the second's frame: this isn't
;     called again;
;   - the progress begun again for the program (pt_step, the progress
;     a page: until now the second module's parts');
;   - in the vertical blank the screen black, the sprites off and back
;     to one size, in front, one colour; 40 columns and no fine scroll.
;     (Black, not off as the core leaves it for a first module's init:
;     $d011 = $7b, a mode the VIC shows as black whatever is in memory. A
;     screen that is off is the border's colour all over, and with the
;     loading lines on through the modules, -showstripes, they flashed
;     across the whole picture until the second's first frame);
;   - the second's parts that stay below $c000 and were in the first's
;     memory (a screen at $bc00 for the C64's font, a font of its own),
;     loaded beside it while the first showed, copied to their place a
;     page at a time (the tool's: stpages from stfrom's page to stto's);
;   - the second's init, then its frame.
; The first's stop is never called: its tune plays on, and the second,
; told so (header +28 bit 4: the tool's), doesn't start it again.
;
; At chainat in the tape buffer: stage 1's header part ran here and is
; done with once the core runs, and the core's exit stub ($0334-$0370)
; goes there only after the modules have stopped.
; ------------------------------------------------------------
        incasm "abi.asm"

chainat = $0378
stpages = 0                     ; the tool's: the second's staged pages, none
stfrom = $c0                    ; ... loaded at this page
stto = $c0                      ; ... and theirs
a_frame = $c003                 ; the tool's: the first module's frame and
a_stop = $c006                  ; stop, the second's init, frame and stop,
b_init = $c000                  ; the program's progress a page (8.8), and
b_frame = $c003                 ; the core's vectors (its patch area)
b_stop = $c006
pstep = $0100
pt_frame = $0407
pt_step = $040b

*=chainat
; ------------------------------------------------------------
; cframe  the core's game frame: the first module's until the second
; is in, then the switch
;   out:  the module's frame's carry (set: the program may start)
; ------------------------------------------------------------
cframe  lda ld_ev
        and #f_chain
        bne @sw
        jmp (cafr)
@sw     inc cdone
        lda cbfr                ; from now on the core calls the second's
        sta pt_frame
        lda cbfr+1
        sta pt_frame+1
        lda cpst                ; and counts the program's progress
        sta pt_step
        lda cpst+1
        sta pt_step+1
        lda #0
        sta ld_progress
@w      bit $d011               ; the vertical blank: line 251 on (the
        bmi @vb                 ; screen black with no part of a frame torn)
        lda $d012
        cmp #251
        bcc @w
@vb     lda #$7b                ; (on, and black: the loader's lines, where they
        sta $d011               ; go on through the modules, stay in the border)
        lda #0
        sta $d015               ; the first's sprites off, as the KERNAL
        sta $d017               ; leaves them
        sta $d01b
        sta $d01c
        sta $d01d
        lda #$08                ; hires, 40 columns, no fine scroll
        sta $d016
cst     ldx #stpages            ; the second's staged pages to their place
        beq csgo
        ldy #0
csl     lda stfrom*256,y
css     sta stto*256,y
        iny
        bne csl
        inc csl+2
        inc css+2
        dex
        bne csl
csgo    jsr @in
        jmp (cbfr)
@in     jmp (cbin)

; ------------------------------------------------------------
; cstop  the core's stop: the second's, or the first's if the program is
; in before the switch
; ------------------------------------------------------------
cstop   lda cdone
        bne @b
        jmp (cast)
@b      jmp (cbst)

cdone   byte 0                  ; 1: switched
; the tool's (SlopLoad 64 patches these 12 bytes in a copy): the first
; module's frame and stop, the second's init, frame and stop, and the
; program's progress a page (8.8)
cafr    word a_frame
cast    word a_stop
cbin    word b_init
cbfr    word b_frame
cbst    word b_stop
cpst    word pstep
chainend
