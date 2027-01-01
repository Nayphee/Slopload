; ------------------------------------------------------------
; swap.asm  -  one whole screen for another, with nothing in between:
; for the tools that show a screen of their own (PETSCII-ED, PETSCII-LM,
; PAGES-LM), and PICTURE-LM's preview. A screen takes about a frame to put in place, and its
; colours and characters are the whole picture's at once: changed while
; it is shown, a frame or two had one screen's text in the other's font
; and colours.
;
;   dark     the screen off from the next frame on (this one stays whole),
;            and the beam into that frame: what is put in place now isn't
;            seen
;   bottom   the beam below the picture (line 256 on): where the colours
;            and $d018 change
;   lit      the screen on again: after bottom, its next frame is whole
;     uses: a
; ------------------------------------------------------------
dark    jsr bottom
        lda $d011
        and #$6f                ; (bit 7 is the beam's as it is read)
        sta $d011
@w      bit $d011
        bmi @w
        rts

bottom  bit $d011
        bpl bottom
        rts

lit     lda $d011
        and #$7f
        ora #$10
        sta $d011
        rts
