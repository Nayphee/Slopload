; ------------------------------------------------------------
; align.asm  -  SlopLoad ALIGN: a deck's head set to the tape in it
;
; slopload.py -align puts this program first on a tape, at the slowest
; speed, then a signal: the pulses of the tape's own tightest pulse set
; (four lengths, 2h apart), every three in a row there are, over and
; over. The program shows them as the deck reads them: a picture of
; where each pulse falls about its place, and the margin, how much of
; the way to the next length the worst pulse of each 128 still has. A
; head tilted against the tape's dulls the short pulses and pushes each
; pulse towards its neighbours' lengths: the peaks widen and the margin
; falls. The player turns the head's screw for narrow peaks and the
; greatest margin; when the signal ends (nothing heard for a second and
; more, the deck still playing) the program leaves as a C64 just
; switched on, with LOAD typed: the tape's program follows.
;
; The pulses are timed as DECK-CHECK's live view times them (c64/
; dcwatch.asm): the cassette's read line interrupts through the KERNAL's
; vector, CIA 2's timer A runs free as the clock, and only a pulse whose
; two edges were both taken in the border (lines 252 to 48: no bad
; lines) is kept. A deck's speed is taken out first: the kept pulses'
; sum against their places' sum scales the places (the loader measures
; each block's pilot for the same). Nothing is kept while the picture is
; worked out, and it is made off the screen and copied on from line 190,
; a row at a time from the top (the numbers after it): the beam is never
; in a row as it changes.
;
; The numbers are tools/slopload.py's align_model() too, in the same
; whole numbers: tests/aligncheck.py compares the two.
;
; Zero page $10-$5f and $fb-$fe (BASIC's: it leaves through BASIC's
; cold start).
; ------------------------------------------------------------

chrout = $ffd2

; ---- zero page ----
clo = $10                       ; this edge's stamp (2)
chi = $11
plo = $12                       ; the edge's before (2)
phi = $13
wok = $14                       ; the edge before was taken in the border
wn = $15                        ; pulses kept so far
wfr = $16                       ; frames waited for them
quiet = $17                     ; half seconds with nothing heard, the deck playing
armed = $18                     ; the signal was heard (or a key pressed): leave at its end
t0 = $1a
t1 = $1b
t2 = $1c
ma = $20                        ; a product, a dividend, a quotient (4)
mb = $24                        ; a multiplier, a divisor (2)
mr = $26                        ; a remainder (2)
s1 = $28                        ; the kept pulses' sum (3)
s2 = $2b                        ; their places' sum (3)
cen = $30                       ; the four places, as this deck plays them (words)
bnd = $38                       ; below the first, between each two, past the last (5 words)
hh = $42                        ; h as this deck plays it
dmax = $43                      ; the worst pulse: how far off its place
used = $44                      ; pulses within the picture
marg = $45                      ; the margin, per cent
best = $46                      ; ... and the best there was
bestx = $47                     ; its mark's column
nomc = $48                      ; the places as the tape has them (words; NTSC: its clock's)
nomh = $50
cb = $51                        ; a place's nine columns: where 2 to 9 begin (8)
pl = $59                        ; the pulse in hand (2)
ph = $5a
cls = $5b                       ; its class x 2
ntsc = $5c
msgn = $5d                      ; the bottom line's message shown
p1 = $fb
p2 = $fd

watchn = 128                    ; pulses a picture
scr = $0400
hrow0 = scr+280                 ; the picture: rows 7 to 16
rmark = scr+680                 ; the places' marks: row 17
rmarg = scr+732                 ; row 18, column 12
rbar = scr+760                  ; row 19
rbest = scr+800                 ; row 20
rbestn = scr+852                ; row 21, column 12
roth = scr+892                  ; row 22, column 12
rsig = scr+932                  ; row 23, column 12
rmsg = scr+960                  ; row 24
cpic = $d800+280

*=$0801
        byte $0b,$08,$0a,$00,$9e,$32,$30,$36,$31,$00,$00,$00
*=$080d
        jmp start

; ---- the tool's numbers (slopload.py -align) ----
al_c0   word 168                ; the shortest pulse (cycles: m x h)
al_h    byte 56                 ; h: the lengths are 2h apart
al_secs word 30                 ; the signal, seconds

; ------------------------------------------------------------
; hedge  the interrupt (from $0314: a, x, y are on the stack): the edge's
; stamp; the pulse since the edge before kept if both were taken in the
; border (c64/dcwatch.asm's hwatch)
; ------------------------------------------------------------
hedge   lda $dc0d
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
; start
; ------------------------------------------------------------
start   sei
        cld
        lda #0
        sta $d020
        sta $d021
        sta $d030               ; (a C128, an Ultimate: 1 MHz)
        sta quiet
        sta armed
        sta best
        sta bestx
        lda #$ff                ; (no message yet)
        sta msgn
        ldx #0
@tx     lda tx_scr,x
        beq @txe
        jsr chrout
        inx
        bne @tx
@txe    ldx #0
@tx2    lda tx_scr2,x
        beq @txf
        jsr chrout
        inx
        bne @tx2
@txf    ldy #0                  ; the picture's rows: white (a cleared screen's
        lda #1                  ; colours are the background's)
@cr     sta cpic,y
        sta cpic+200,y
        iny
        cpy #200
        bne @cr
        ldy #38                 ; the bar, the best's mark, the bottom line
@cb     lda #5
        sta rbar+$d400,y
        lda #7
        sta rbest+$d400,y
        sta rmsg+$d400,y
        dey
        bpl @cb
        ldx #0                  ; between the places: a line, the rows down
@ln     lda lnlo,x
        sta p1
        lda lnhi,x
        sta p1+1
        ldy #9
@l1     lda #$5d
        sta (p1),y
        tya
        clc
        adc #10
        tay
        cpy #39
        bcc @l1
        lda p1+1                ; (its colour: grey)
        pha
        clc
        adc #$d4
        sta p1+1
        ldy #9
@l2     lda #11
        sta (p1),y
        tya
        clc
        adc #10
        tay
        cpy #39
        bcc @l2
        pla
        sta p1+1
        inx
        cpx #10
        bne @ln
        ldy #34                 ; each place's mark
@mk     lda #$1e
        sta rmark,y
        lda #15
        sta rmark+$d400,y
        tya
        sec
        sbc #10
        tay
        bpl @mk
        lda #0
        jsr msg

; PAL or NTSC: the last line's low byte ($37, or 6 and less)
@v1     bit $d011
        bpl @v1
@v2     lda $d012
        bit $d011
        bpl @v3
        sta t0
        jmp @v2
@v3     ldx #0
        lda t0
        cmp #$10
        bcs @pal
        inx
@pal    stx ntsc

; the places as the tape has them: c0, then 2h on; NTSC's clock counts
; 3.8% more cycles in each (1/32 + 1/128 more)
        lda al_c0
        sta ma
        lda al_c0+1
        sta ma+1
        jsr stretch
        lda ma
        sta nomc
        lda ma+1
        sta nomc+1
        lda al_h
        asl a
        sta ma
        lda #0
        rol a
        sta ma+1
        jsr stretch
        lda ma+1                ; (h)
        lsr a
        lda ma
        ror a
        sta nomh
        ldx #0
@np     clc
        lda nomc,x
        adc ma
        sta nomc+2,x
        lda nomc+1,x
        adc ma+1
        sta nomc+3,x
        inx
        inx
        cpx #6
        bne @np
        jsr setnom

; the cassette's line: its interrupt alone, CIA 2's timer A the clock,
; its timer B counting A's turns (15 a second: the signal's time)
        lda #$7f
        sta $dc0d
        sta $dd0d
        lda $dc0d
        lda $dd0d
        lda #<hedge
        sta $0314
        lda #>hedge
        sta $0315
        lda #0
        sta wn
        sta wok
        sta $dd0e
        sta $dd0f
        sta $dc00               ; (every row of the keyboard: any key)
        lda #$ff
        sta $dd04
        sta $dd05
        sta $dd06
        sta $dd07
        lda #$11
        sta $dd0e
        lda #$51
        sta $dd0f
        lda $01                 ; the motor on
        and #$df
        sta $01
        lda #$90
        sta $dc0d
        cli

; ------------------------------------------------------------
; the loop: 128 pulses, or what half a second brought
; ------------------------------------------------------------
wloop   lda #0
        sta wfr
@w      lda wn
        cmp #watchn
        bcs wshow
        lda $dc01               ; a key: leave at the signal's end
        cmp #$ff
        beq @nk
        lda #1
        sta armed
@nk     lda $d012               ; a frame gone by?
        cmp #250
        bne @w
@f      lda $d012
        cmp #250
        beq @f
        inc wfr
        lda wfr
        cmp #25
        bcc @w
wshow   lda #$10                ; nothing kept from here: the cassette's
        sta $dc0d               ; interrupt off
        lda wn
        cmp #8
        bcs wsome
        jsr wnone               ; nothing heard
        lda $01
        and #$10
wplayq  beq wplay               ; (tests: the deck's button, as they have it)
        lda #0                  ; the deck stopped: it says so, and waits
        sta quiet
        lda #1
        jsr msg
        jmp wnext
wplay   lda #0
        jsr msg
        inc quiet
        lda armed
        beq wnext
        lda quiet
        cmp #3
        bcc wnext
        jmp leave
wsome   lda #0
        sta quiet
        jsr wcount
        jsr wbuild
        jsr wline
        jsr wcopy
        jsr wnums
        lda #0
        jsr msg
wnext   jsr wtime
wdone   lda #0                  ; (tests stop here: the pulses and the picture)
        sta wn
        sta wok
        lda $dc0d
        lda #$90
        sta $dc0d
        jmp wloop

; ------------------------------------------------------------
; leave  the signal is over: the machine as it is switched on, LOAD
; typed (the tape's program is next)
; ------------------------------------------------------------
leave   sei
        jsr $ff84               ; ioinit
        jsr $ff8a               ; restor
        jsr $ff81               ; cint
        ldx #4
@k      lda tx_load,x
        sta $0277,x
        dex
        bpl @k
        lda #5
        sta $c6
        cli                     ; (as the reset does before it)
        jmp ($a000)             ; BASIC's cold start
tx_load text "load",13

; ------------------------------------------------------------
; stretch  ma (2) as NTSC's clock counts it: 1/32 + 1/128 more; a PAL
; machine's as it is
;   uses: a, x, t0, t1
; ------------------------------------------------------------
stretch lda ntsc
        beq @x
        lda ma
        sta t0
        lda ma+1
        sta t1
        ldx #5
@a      lsr t1
        ror t0
        dex
        bne @a
        jsr @add
        lsr t1
        ror t0
        lsr t1
        ror t0
@add    clc
        lda ma
        adc t0
        sta ma
        lda ma+1
        adc t1
        sta ma+1
@x      rts

; ------------------------------------------------------------
; setnom  the places and h as the tape has them
; mkbnd   from the places and h: the bounds (below the first place by h,
;         halfway between each two, past the last by h) and where a
;         place's columns begin (h x j / 9, j 1 to 8: a column is 2h/9
;         cycles, counted in halves)
;   uses: a, x, y, ma, mb, mr
; ------------------------------------------------------------
setnom  ldx #7
@c      lda nomc,x
        sta cen,x
        dex
        bpl @c
        lda nomh
        sta hh
mkbnd   sec
        lda cen
        sbc hh
        sta bnd
        lda cen+1
        sbc #0
        sta bnd+1
        ldx #0
@m      clc
        lda cen,x
        adc cen+2,x
        sta bnd+2,x
        lda cen+1,x
        adc cen+3,x
        ror a
        sta bnd+3,x
        ror bnd+2,x
        inx
        inx
        cpx #6
        bne @m
        clc
        lda cen+6
        adc hh
        sta bnd+8
        lda cen+7
        adc #0
        sta bnd+9
        lda #0                  ; h x 256 / 9: a column, in 1/256s
        sta ma
        sta ma+2
        sta ma+3
        lda hh
        sta ma+1
        lda #9
        sta mb
        lda #0
        sta mb+1
        jsr div32
        ldx #0
        lda #0
        sta t0
        sta t1
@b      clc
        lda t0
        adc ma
        sta t0
        lda t1
        adc ma+1
        sta t1
        sta cb,x
        inx
        cpx #8
        bne @b
        rts

; ------------------------------------------------------------
; class  the pulse pl/ph: its class x 2 in x and cls; the carry set if
; it is outside the picture
;   uses: a, x
; ------------------------------------------------------------
class   ldx #0
@c      lda pl
        cmp bnd,x
        lda ph
        sbc bnd+1,x
        bcc @f
        inx
        inx
        cpx #10
        bne @c
        sec                     ; past the last
        rts
@f      txa
        beq @low
        dex
        dex
        stx cls
        clc
        rts
@low    sec
        rts

; ------------------------------------------------------------
; wcount  the wn pulses kept. First the deck's speed: each pulse within
; the picture (by the places as they were) added up, and its place as
; the tape has it; with half the pulses or more within, the places and h
; become the tape's x the first sum / the second (the sums / 4: 16 bits),
; else the tape's own. Then, by the new places: each pulse's column
; (wcols: 10 a place, the tenth never used), the worst pulse (dmax), the
; pulses within (used), the margin: (h - dmax) x 100 / h
;   uses: a, x, y, t0-t2, ma, mb, mr
; ------------------------------------------------------------
wcount  lda #0
        ldx #5
@z      sta s1,x
        dex
        bpl @z
        sta used
        ldy #0
@p1     lda fifol,y
        sta pl
        lda fifoh,y
        sta ph
        jsr class
        bcs @n1
        inc used
        clc
        lda s1
        adc pl
        sta s1
        lda s1+1
        adc ph
        sta s1+1
        bcc @a2
        inc s1+2
@a2     clc
        lda s2
        adc nomc,x
        sta s2
        lda s2+1
        adc nomc+1,x
        sta s2+1
        bcc @n1
        inc s2+2
@n1     iny
        cpy wn
        bne @p1
        lda used                ; half of them, or more?
        asl a
        bcs @sc
        cmp wn
        bcs @sc
        jsr setnom
        jmp @p2
@sc     ldx #2                  ; the sums / 4
@q      lsr s1+2
        ror s1+1
        ror s1
        lsr s2+2
        ror s2+1
        ror s2
        dex
        bne @q
        ldx #6
@k      lda nomc,x
        sta ma
        lda nomc+1,x
        sta ma+1
        jsr scale
        lda ma
        sta cen,x
        lda ma+1
        sta cen+1,x
        dex
        dex
        bpl @k
        lda nomh
        sta ma
        lda #0
        sta ma+1
        jsr scale
        lda ma
        sta hh
        jsr mkbnd
@p2     ldx #39
        lda #0
@zc     sta wcols,x
        dex
        bpl @zc
        sta used
        sta dmax
        ldy #0
@p      lda fifol,y
        sta pl
        lda fifoh,y
        sta ph
        jsr class
        bcs @nx
        inc used
        sec                     ; how far off its place (-h-1 to h+1)
        lda pl
        sbc cen,x
        sta t0
        lda ph
        sbc cen+1,x
        sta t1                  ; (0, or $ff: short of it)
        lda t0
        bit t1
        bpl @pos
        eor #$ff
        clc
        adc #1
@pos    cmp dmax
        bcc @d1
        sta dmax
@d1     clc                     ; (that + h) / 2: 0 to h
        lda t0
        adc hh
        sta t0
        lda t1
        adc #0
        sta t1
        bmi @zero               ; (a cycle below the lowest: column 0)
        lsr t1
        lda t0
        ror a
        jmp @col
@zero   lda #0
@col    ldx #0
@cl     cmp cb,x
        bcc @cf
        inx
        cpx #8
        bne @cl
@cf     stx t0
        lda cls                 ; class x 10 + the column
        asl a
        asl a
        adc cls
        adc t0
        tax
        inc wcols,x
@nx     iny
        cpy wn
        bne @p
        lda #0                  ; the margin
        sta marg
        sec
        lda hh
        sbc dmax
        bcc @mx
        beq @mx
        sta ma
        lda #0
        sta ma+1
        lda #100
        sta mb
        lda #0
        sta mb+1
        jsr mul16
        lda hh
        sta mb
        jsr div32
        lda ma
        sta marg
@mx     lda used                ; (a picture of noise is no margin)
        asl a
        bcs @ok
        cmp wn
        bcs @ok
        lda #0
        sta marg
@ok     lda marg
        cmp best
        bcc @nb
        sta best
@nb     lda used                ; a good picture: the signal is here
        cmp #96
        bcc @na
        lda #1
        sta armed
@na     rts

; scale  ma (2) x the pulses' sum / their places' sum, rounded: ma (2)
;   uses: a, y, mb, mr; keeps x
scale   lda s1
        sta mb
        lda s1+1
        sta mb+1
        jsr mul16
        lda s2+1                ; + half the divisor
        lsr a
        sta t1
        lda s2
        ror a
        clc
        adc ma
        sta ma
        lda t1
        adc ma+1
        sta ma+1
        bcc @d
        inc ma+2
        bne @d
        inc ma+3
@d      lda s2
        sta mb
        lda s2+1
        sta mb+1
        jmp div32

; ------------------------------------------------------------
; mul16  ma (2) x mb (2): ma (4)
; div32  ma (4) / mb (2): ma (4), the remainder mr (2)
;   uses: a, y; keeps x
; ------------------------------------------------------------
mul16   lda ma
        sta mr
        lda ma+1
        sta mr+1
        lda #0
        sta ma
        sta ma+1
        sta ma+2
        sta ma+3
        ldy #16
@l      asl ma
        rol ma+1
        rol ma+2
        rol ma+3
        asl mr
        rol mr+1
        bcc @n
        clc
        lda ma
        adc mb
        sta ma
        lda ma+1
        adc mb+1
        sta ma+1
        bcc @n
        inc ma+2
        bne @n
        inc ma+3
@n      dey
        bne @l
        rts

div32   lda #0
        sta mr
        sta mr+1
        ldy #32
@l      asl ma
        rol ma+1
        rol ma+2
        rol ma+3
        rol mr
        rol mr+1
        bcs @s                  ; (17 bits: it goes)
        lda mr
        cmp mb
        lda mr+1
        sbc mb+1
        bcc @n
@s      lda mr
        sbc mb
        sta mr
        lda mr+1
        sbc mb+1
        sta mr+1
        inc ma
@n      dey
        bne @l
        rts

; ------------------------------------------------------------
; wline  wait for line 190: the picture's rows are behind the beam
; ------------------------------------------------------------
wline   lda $d012
        cmp #190
        bne wline
        rts

; ------------------------------------------------------------
; wbuild  the picture, made where it isn't seen (pbuf: 10 rows of 40):
;         each column a bar of two eighths of a row a pulse, 10 rows at
;         the most; between the places, the lines
; wcopy   ... and put on the screen, a row at a time from the top: 10
;         lines of the beam's a row, begun at line 190 (wline), so the
;         beam is never in a row as it changes
; wnone   nothing heard: the picture blank, the numbers a dash
;   uses: a, x, y, t0, t1, p1, p2
; ------------------------------------------------------------
wbuild  ldx #39                 ; eighths: two a pulse, 80 at most
@e      lda wcols,x
        cmp #40
        bcc @e1
        lda #40
@e1     asl a
        sta wcols,x
        dex
        bpl @e
        lda #<pbuf
        sta p1
        lda #>pbuf
        sta p1+1
        lda #72                 ; the row's floor, in eighths: 72 down to 0
        sta t0
@row    ldy #38
@col    lda wcols,y
        sec
        sbc t0
        bcc @sp
        beq @sp
        cmp #8
        bcs @full
        tax
        lda wbar,x
        bne @put
@full   lda #$a0
        bne @put
@sp     lda #$20
@put    sta (p1),y
        dey
        bpl @col
        lda #$5d                ; (between the places: the line)
        ldy #9
        sta (p1),y
        ldy #19
        sta (p1),y
        ldy #29
        sta (p1),y
        clc
        lda p1
        adc #40
        sta p1
        bcc @r1
        inc p1+1
@r1     sec
        lda t0
        sbc #8
        sta t0
        bcs @row
        rts
wbar    byte $20,$64,$6f,$79,$62,$f8,$f7,$e3

wcopy   lda #<pbuf
        sta p2
        lda #>pbuf
        sta p2+1
        lda #<hrow0
        sta p1
        lda #>hrow0
        sta p1+1
        ldx #10
@row    ldy #38
@c      lda (p2),y
        sta (p1),y
        dey
        bpl @c
        clc
        lda p1
        adc #40
        sta p1
        bcc @r1
        inc p1+1
@r1     clc
        lda p2
        adc #40
        sta p2
        bcc @r2
        inc p2+1
@r2     dex
        bne @row
        rts

wnone   ldx #39
        lda #0
@z      sta wcols,x
        dex
        bpl @z
        jsr wbuild
        jsr wline
        jsr wcopy
        ldx #2
        lda #$2d
@d      sta rmarg,x
        sta roth,x
        dex
        bpl @d
        ldy #38
        lda #$20
@b      sta rbar,y
        dey
        bpl @b
        rts

; ------------------------------------------------------------
; wnums  the margin and its bar (three eighths of a column a per cent),
; the best and its mark, the pulses outside the picture
; ------------------------------------------------------------
wnums   lda marg
        ldx #<rmarg
        ldy #>rmarg
        jsr num3
        lda best
        ldx #<rbestn
        ldy #>rbestn
        jsr num3
        sec
        lda wn
        sbc used
        ldx #<roth
        ldy #>roth
        jsr num3
        lda marg                ; x 3: eighths
        sta t0
        lda #0
        sta t1
        lda marg
        asl a
        rol t1
        clc
        adc t0
        sta t0
        bcc @b0
        inc t1
@b0     ldy #0
@fl     lda t1
        bne @f1
        lda t0
        cmp #8
        bcc @part
@f1     sec
        lda t0
        sbc #8
        sta t0
        bcs @f2
        dec t1
@f2     lda #$a0
        sta rbar,y
        iny
        bne @fl
@part   ldx t0
        lda hbar,x
        sta rbar,y
        iny
@sp     cpy #39
        bcs @bm
        lda #$20
        sta rbar,y
        iny
        bne @sp
@bm     ldy bestx               ; the best's mark: best x 3 / 8
        lda #$20
        sta rbest,y
        lda best
        sta t0
        asl a
        clc
        adc t0                  ; (to 300: nine bits)
        ror a
        lsr a
        lsr a
        tay
        sty bestx
        lda #$1e
        sta rbest,y
        rts
hbar    byte $20,$65,$74,$75,$61,$f6,$ea,$e7

; ------------------------------------------------------------
; wtime  the signal's time still to come: al_secs less timer B's turns
; / 15 (a turn is 65,536 cycles), as M:SS
; ------------------------------------------------------------
wtime   lda $dd07
        sta t1
        lda $dd06
        sta t0
        lda $dd07
        cmp t1
        beq @s
        sta t1
        lda #$ff
        sta t0
@s      lda t0
        eor #$ff
        sta ma
        lda t1
        eor #$ff
        sta ma+1
        lda #0
        sta ma+2
        sta ma+3
        sta mb+1
        lda #15
        sta mb
        jsr div32
        sec                     ; what is left (none below 0)
        lda al_secs
        sbc ma
        sta ma
        lda al_secs+1
        sbc ma+1
        sta ma+1
        bcs @p
        lda #0
        sta ma
        sta ma+1
@p      lda #0
        sta ma+2
        sta ma+3
        lda #60
        sta mb
        jsr div32               ; minutes (10 at the most), seconds
        lda ma
        ldx #<rsig
        ldy #>rsig
        jsr num3
        lda #$3a
        ldy #3
        sta (p1),y
        lda mr
        ldx #$30
@t      cmp #10
        bcc @u
        sbc #10
        inx
        bne @t
@u      ora #$30
        ldy #5
        sta (p1),y
        dey
        txa
        sta (p1),y
        rts

; ------------------------------------------------------------
; num3  the number a in three columns (blanks before it) at x/y
;   uses: a, x, y, t0, p1
; ------------------------------------------------------------
num3    stx p1
        sty p1+1
        ldx #$20
        ldy #0
        sty t0
@h      cmp #100
        bcc @hd
        sbc #100
        inc t0
        bne @h
@hd     pha
        lda t0
        beq @h0
        ora #$30
        tax
@h0     txa
        sta (p1),y
        pla
        ldx #0
@t      cmp #10
        bcc @td
        sbc #10
        inx
        bne @t
@td     pha
        txa
        bne @t1
        lda t0
        beq @t0
        txa
@t1     ora #$30
        bne @t2
@t0     lda #$20
@t2     iny
        sta (p1),y
        pla
        ora #$30
        iny
        sta (p1),y
        rts

; ------------------------------------------------------------
; msg  the bottom line: message a (0: the program loads next, 1: press
; play), written when it changes
;   uses: a, x, y
; ------------------------------------------------------------
msg     cmp msgn
        beq @x
        sta msgn
        tax
        ldy #0
        cpx #1
        beq @m1
@m0     lda tx_m0,y
        sta rmsg,y
        iny
        cpy #39
        bne @m0
        rts
@m1     lda tx_m1,y
        sta rmsg,y
        iny
        cpy #39
        bne @m1
@x      rts

        incasm "alignhd.asm"

lnlo    byte <hrow0,<hrow0+40,<hrow0+80,<hrow0+120,<hrow0+160,<hrow0+200,<hrow0+240,<hrow0+280,<hrow0+320,<hrow0+360
lnhi    byte >hrow0,>hrow0+40,>hrow0+80,>hrow0+120,>hrow0+160,>hrow0+200,>hrow0+240,>hrow0+280,>hrow0+320,>hrow0+360

; ---- buffers (after the file) ----
bss
fifol   = bss
fifoh   = bss+128
wcols   = bss+256               ; (40)
pbuf    = bss+296               ; the picture, before it is shown (400)
bssend  = bss+696
