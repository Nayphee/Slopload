; ------------------------------------------------------------
; dcwatch.asm  -  DECK-CHECK: a tape's pulses as they come, for setting a
; head's screw (tools/deckmodel.py's watch(), in the same whole numbers)
;
; Any tape will do, and for a head it must be one a deck didn't write
; itself (a tape carries its writer's tilt: a deck reads its own tapes
; best wherever its head sits): a commercially duplicated original's
; leader is the reference. So nothing here knows what the pulses should
; be: of each 128 that come, the commonest length is found, and the
; picture is how the pulses lie around it, 2 cycles a column.
;
; The screen is on, so a bad line can hold an edge's interrupt up by 40
; cycles: only a pulse whose two edges were both taken in the border
; (raster lines 252 to 48) is kept. The interrupt comes through the
; KERNAL's vector (its entry is the same 29 cycles for every edge), the
; foreground waits in short instructions, and nothing is kept while it
; draws.
; ------------------------------------------------------------

watchn = 128                    ; pulses a picture
wok = $60                       ; the edge before was taken in the border
wpause = $61                    ; the foreground is drawing: nothing kept
wn = $62                        ; pulses kept so far
wfr = $63                       ; frames waited for them
wc0 = $64                       ; the commonest length, roughly (2)
wcen = $66                      ; ... and the mean of the pulses near it (2)
wmn = $68                       ; the least and the most within the picture (2 each)
wmx = $6a
win = $6c                       ; pulses within the picture
wsum = $6d                      ; (3)
wnr = $70

; ------------------------------------------------------------
; hwatch  the interrupt (from $0314: a, x, y are on the stack): the
; edge's stamp, as hpilot reads it; the pulse since the edge before
; kept if both were taken in the border
; ------------------------------------------------------------
hwatch  lda $dc0d
        lda $dd05
        sta chi
        lda $dd04
        sta clo
        lda $dd05
        cmp chi
        beq @s
        bit clo
        bpl @s
        sta chi
@s      lda $d012               ; lines 0-48 and 256 on, or 252-255
        cmp #49
        bcc @in
        cmp #252
        bcs @in
        lda #0
        sta wok
        beq @sv
@in     lda wok
        beq @mk
        lda wpause
        bne @mk
        ldx wn
        cpx #watchn
        bcs @mk
        sec
        lda plo
        sbc clo
        sta fifol,x
        lda phi
        sbc chi
        sta fifoh,x
        inc wn
@mk     lda #1
        sta wok
@sv     lda clo
        sta plo
        lda chi
        sta phi
        pla
        tay
        pla
        tax
        pla
        rti

; ------------------------------------------------------------
; 3  a tape's pulses watched
; ------------------------------------------------------------
awatch  ldx #<tx_wa1
        ldy #>tx_wa1
        jsr print
        ldx #<tx_pplay
        ldy #>tx_pplay
        jsr presspl
        bcc @go
        ldx #<tx_stopped
        ldy #>tx_stopped
        jsr print
        sec
        rts
@go     lda #3
        jsr ptitle
        ldx #<tx_wa2
        ldy #>tx_wa2
        jsr print
        ldy #199                ; the picture's rows: white (a cleared screen's
        lda #1                  ; colours are the background's)
@cr     sta $d8f0,y
        sta $d9b8,y
        dey
        cpy #$ff
        bne @cr
        sei
        lda #$7f
        sta $dc0d
        sta $dd0d
        lda $dc0d
        lda $dd0d
        lda #<hwatch
        sta $0314
        lda #>hwatch
        sta $0315
        lda cpu                 ; (a C128 at 1 MHz)
        cmp #1
        bne @v
        lda #0
        sta $d030
@v      lda #0
        sta wn
        sta wok
        sta wpause
        sta $dd0e
        sta $dc00               ; (every row of the keyboard: any key)
        lda #$ff
        sta $dd04
        sta $dd05
        lda #$11
        sta $dd0e
        lda $01                 ; the motor on
        and #$df
        sta $01
        lda #$90
        sta $dc0d
        cli

wloop   lda #0
        sta wfr
@w      lda wn
        cmp #watchn
        bcs wshow
        lda $dc01               ; a key: the menu
        cmp #$ff
        bne wleave
        lda $d012               ; a frame gone by? (half a second: what
        cmp #250                ; there is, if anything)
        bne @w
@f      lda $d012
        cmp #250
        beq @f
        inc wfr
        lda wfr
        cmp #25
        bcc @w
wshow   lda #1
        sta wpause
        lda wn
        cmp #8
        bcs @some
        jsr wnone
        jmp wdrawn
@some   jsr wcount
        jsr wdraw
wdrawn  lda #0                  ; (tests stop here: the pulses and the picture)
        sta wn
        sta wok
        sta wpause
        jmp wloop

wleave  sei
        lda #$7f
        sta $dc0d
        lda $dc0d
        lda #<cirq
        sta $0314
        lda #>cirq
        sta $0315
        lda #0
        sta $dd0e
        lda $01                 ; the motor off
        ora #$20
        sta $01
@up     lda $dc01               ; the key let go (the menu would take it)
        cmp #$ff
        bne @up
        lda #$ff
        sta $dc00
        lda #$81
        sta $dc0d
        cli
        lda #0
        sta $c6
        clc
        rts

; ------------------------------------------------------------
; wcount  the wn pulses kept: the commonest length to 8 cycles (wc0, the
; middle of the fullest of 256 bins); the mean of the pulses within 40
; of it, rounded (wcen); then the picture's 39 columns, 2 cycles each
; about wcen (wcols), the least and most of the pulses in it, and how
; many (win)
;   uses: a, x, y, t0-t3, ma, mb, mr
; ------------------------------------------------------------
wcount  ldx #0
        txa
@z      sta whist,x
        inx
        bne @z
        ldx #0
@h      lda fifoh,x             ; its bin: the length / 8, 255 at most
        cmp #8
        bcs @top
        sta t1
        lda fifol,x
        lsr t1
        ror a
        lsr t1
        ror a
        lsr t1
        ror a
        tay
        jmp @hi
@top    ldy #255
@hi     lda whist,y
        clc
        adc #1
        sta whist,y
        inx
        cpx wn
        bne @h
        ldx #0                  ; the fullest (the first of equals)
        ldy #0
        lda #0
        sta t0
@m      lda whist,x
        cmp t0
        bcc @m1
        beq @m1
        sta t0
        txa
        tay
@m1     inx
        bne @m
        sty wc0                 ; x 8, + 4
        lda #0
        sta wc0+1
        asl wc0
        rol wc0+1
        asl wc0
        rol wc0+1
        asl wc0
        rol wc0+1
        lda wc0
        ora #4
        sta wc0
        lda #0                  ; the mean of those within 40 of it
        sta wsum
        sta wsum+1
        sta wsum+2
        sta wnr
        ldx #0
@n      sec
        lda fifol,x
        sbc wc0
        sta t0
        lda fifoh,x
        sbc wc0+1
        jsr wnear
        cmp #41
        bcs @n1
        clc
        lda wsum
        adc fifol,x
        sta wsum
        lda wsum+1
        adc fifoh,x
        sta wsum+1
        bcc @n0
        inc wsum+2
@n0     inc wnr
@n1     inx
        cpx wn
        bne @n
        lda wnr
        lsr a
        clc
        adc wsum
        sta ma
        lda wsum+1
        adc #0
        sta ma+1
        lda wsum+2
        adc #0
        sta ma+2
        lda #0
        sta ma+3
        lda wnr
        ldx #0
        jsr mb16
        jsr divu
        lda ma
        sta wcen
        lda ma+1
        sta wcen+1
        ldx #38                 ; the picture
        lda #0
@c      sta wcols,x
        dex
        bpl @c
        sta win
        sta wmx
        sta wmx+1
        lda #$ff
        sta wmn
        sta wmn+1
        ldx #0
@p      sec
        lda fifol,x
        sbc wcen
        sta t0
        lda fifoh,x
        sbc wcen+1
        sta t2                  ; (its sign)
        jsr wnear
        cmp #39
        bcs @p1
        bit t2                  ; the column: (the difference + 38) / 2
        bpl @pp
        eor #$ff
        clc
        adc #1
@pp     clc
        adc #38
        lsr a
        tay
        lda wcols,y
        clc
        adc #1
        sta wcols,y
        inc win
        lda fifol,x             ; the least and the most
        cmp wmn
        lda fifoh,x
        sbc wmn+1
        bcs @p2
        lda fifol,x
        sta wmn
        lda fifoh,x
        sta wmn+1
@p2     lda wmx
        cmp fifol,x
        lda wmx+1
        sbc fifoh,x
        bcs @p1
        lda fifol,x
        sta wmx
        lda fifoh,x
        sta wmx+1
@p1     inx
        cpx wn
        bne @p
        rts

; wnear  the difference in t0 (low) and a (high) without its sign, 255 at
; the most: a
wnear   bpl @pos
        eor #$ff
        sta t1
        lda t0
        eor #$ff
        clc
        adc #1
        sta t0
        lda t1
        adc #0
@pos    beq @small
        lda #$ff
        rts
@small  lda t0
        rts

; ------------------------------------------------------------
; wdraw  the numbers (the pulse, the spread, the pulses outside the
; picture) and the picture: each column a bar of two eighths of a row a
; pulse, 10 rows at the most
; wnone  nothing heard: the numbers and the picture blank
; ------------------------------------------------------------
wdraw   lda wcen
        ldx wcen+1
        ldy #2
        jsr wnum
        lda #0
        tax
        ldy win
        beq @s
        sec
        lda wmx
        sbc wmn
        pha
        lda wmx+1
        sbc wmn+1
        tax
        pla
@s      ldy #3
        jsr wnum
        sec
        lda wn
        sbc win
        ldx #0
        ldy #4
        jsr wnum
        ldx #<tx_wof
        ldy #>tx_wof
        jsr print
        lda wn
        sta t0
        lda #0
        sta t1
        ldx #3
        jsr prfix
        ldy #38
@col    lda wcols,y             ; eighths: two a pulse, 80 at most
        cmp #40
        bcc @e
        lda #40
@e      asl a
        ldx #9
@row    pha
        lda wrl,x
        sta p1
        lda wrh,x
        sta p1+1
        pla
        cmp #8
        bcc @part
        sbc #8
        pha
        lda #$a0
        sta (p1),y
        pla
        jmp @nx
@part   stx t0
        tax
        lda wbar,x
        sta (p1),y
        ldx t0
        lda #0
@nx     dex
        bpl @row
        dey
        bpl @col
        rts
wbar    byte $20,$64,$6f,$79,$62,$f8,$f7,$e3
wrl     byte <$04f0,<$0518,<$0540,<$0568,<$0590,<$05b8,<$05e0,<$0608,<$0630,<$0658
wrh     byte >$04f0,>$0518,>$0540,>$0568,>$0590,>$05b8,>$05e0,>$0608,>$0630,>$0658

wnone   ldx #<tx_wno
        ldy #>tx_wno
        jsr print
        ldy #38
        lda #$20
@c      sta $04f0,y
        sta $0518,y
        sta $0540,y
        sta $0568,y
        sta $0590,y
        sta $05b8,y
        sta $05e0,y
        sta $0608,y
        sta $0630,y
        sta $0658,y
        dey
        bpl @c
        rts

; wnum  the number a/x in 4 columns at row y, column 12
wnum    sta t0
        stx t1
        tya
        tax
        ldy #12
        clc
        jsr plot
        lda #0
        ldx #4
        jmp prfix

tx_wa1  text "the pulses of any tape, as they come.",13,"for a head's screw, play a tape made",13
        text "in a factory: a deck reads its own",13,"tapes well wherever its head sits.",13,0
tx_wa2  text 13,"pulse            cycles",13,"spread           cycles",13,"others",13,13
        text 13,13,13,13,13,13,13,13,13,13,155,"-38                0               +38",13,13
        text 30,"the commonest pulse of each 128, and",13,"how the others lie about it. turn the",13
        text "screw for the narrowest peak.",13,13,155,"any key: the menu",30,0
tx_wof  text " of ",0
tx_wno  text 19,13,13,"pulse          - cycles",13,"spread         - cycles",13,"others         -       ",0
