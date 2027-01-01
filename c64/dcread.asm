; ------------------------------------------------------------
; dcread.asm  -  DECK-CHECK: the test tape read (tools/deckmodel.py's
; Reader, in the same whole numbers)
; ------------------------------------------------------------

logbase = $5f00                 ; the tests' log: a section's pulses, 2 bytes each
logsize = nwant * 2
seqi = $16                      ; the place in seqk's page (zero page: mi's, the marker done)
pair = $8a                      ; the pulse's pair
lastw = $8b                     ; the last wow window is done
rejrun = $8c                    ; the run at the last pulse out of bounds (2)
half = $8e                      ; a block's second half

nunk    byte 0                  ; sections that fitted no set
lastdn  byte 0                  ; the tape's last set was read
rdstop  byte 0                  ; the reading was stopped
logon   byte 0                  ; this section's pulses are kept (dbglog)
dbgj    byte 0,0                ; the kept sections' sets
bcl     byte 0                  ; the clock at a block's end (hpilot's, for doblk)
bch     byte 0
pvl     byte 0                  ; ... and at its start
pvh     byte 0
bi      byte 0                  ; the next place in the ring of block sums
blkl    byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
blkh    byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
mkl     byte 0,0,0,0,0,0,0,0,0,0,0,0     ; the marker's 12 pulses
mkh     byte 0,0,0,0,0,0,0,0,0,0,0,0
nomtl   byte 0,0,0,0,0,0,0,0,0,0,0,0,0   ; n x h, n = 0-12, rounded
nomth   byte 0,0,0,0,0,0,0,0,0,0,0,0,0
ceitl   byte 0,0,0,0,0,0,0,0,0,0,0,0,0   ; ... and rounded up
ceith   byte 0,0,0,0,0,0,0,0,0,0,0,0,0
noml    byte 0,0,0,0            ; each class's place
nomh    byte 0,0,0,0
elol    byte 0,0,0,0            ; read as that class from here
eloh    byte 0,0,0,0
ehil    byte 0,0,0,0            ; ... to under here
ehih    byte 0,0,0,0
lastq   byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0     ; flutter: the last pulse of each pair
fits    byte 0,0,0,0,0,0        ; the marker's fit to m = 2, 3, 4 (2 each)

; ------------------------------------------------------------
; capon  reading begins: the screen off, the KERNAL out and the motor on,
; this program's interrupt on the cassette's read line (hpilot), CIA 2's
; timer A the clock
; capoff  ... and ends: the motor off, the KERNAL and its interrupt back
; ------------------------------------------------------------
capon   sei
        lda #$7f
        sta $dc0d
        sta $dd0d
        lda $dc0d
        lda $dd0d
        lda #0
        sta $d01a
        lda #$0f
        sta $d019
        jsr scroff
        lda #<rtiv
        sta $fffa
        lda #>rtiv
        sta $fffb
        lda #<hpilot
        sta $fffe
        lda #>hpilot
        sta $ffff
        lda #$15                ; ram, i/o, ram; the motor on
        sta $01
        lda #$7f                ; (RUN/STOP's row of the keyboard)
        sta $dc00
        jsr pilrst
        lda #0
        sta fwr
        sta frd
        sta gotsync
        sta fpeak
        lda #$ff
        sta $dd04
        sta $dd05
        lda #$11                ; continuous, force load, start
        sta $dd0e
        lda $dd04
        sta plo
        lda $dd05
        sta phi
        lda #$90                ; the read line's interrupt
        sta $dc0d
        cli
        rts

capoff  sei
        lda #$7f
        sta $dc0d
        lda $dc0d
        lda #$37                ; the KERNAL back, the motor off
        sta $01
        lda #0
        sta $dd0e
        sta $d020
        jsr keyup               ; (RUN/STOP let go)
        lda $d011
        ora #$10
        sta $d011
        lda #$81                ; the KERNAL's clock interrupt again
        sta $dc0d
        cli
        rts

; pilrst  the pilot search from nothing: no pulse fits, and the first out
; of place begins a run (interrupts off, or hpilot not the handler)
pilrst  lda #0
        sta run
        sta run+1
        sta rejrun
        sta rejrun+1
        sta newblk
        sta swap1
        sta swap2
        sta rstf
        sta half
        sta hi
        sta hi+1
        sta shi
        sta shi+1
        lda #32
        sta an
        lda #$ff
        sta lo
        sta lo+1
        sta slo
        sta slo+1
        rts

; ------------------------------------------------------------
; hpilot  the interrupt while a pilot is looked for: the pulse since the
; last edge (the clock's high byte is read before the low one and after
; it: where the two differ, the low byte says which side of its wrap the
; stamp is. A count of the cycles between two reads was one out in VICE,
; and a pulse 256 cycles off restarts the search). Within the bounds: a
; pilot pulse, counted; every 32nd is a half block: at a block's middle
; the bounds for a pilot pulse made from the block before are taken
; (swap1), at its end those for a sync (swap2) and the clock's stamp is
; left for the foreground (bcl, newblk: doblk makes the block's sum and
; the next bounds from it). Outside them: the sync, after 1,024 pilot
; pulses and within its own bounds (the handler becomes hdata; the
; foreground goes on: section); else one pulse is passed over, and a
; second with no pilot pulse between begins a new run after itself, a
; half either way of it until a block is in.
;   126 cycles a pilot pulse, of 208 at the least on a deck at the right
;   speed; the half blocks 178 and 187; a new run 222, which makes the
;   next edge's stamp a little late: the bounds allow it. The read line's
;   interrupt is acknowledged first: at the end, an edge that came
;   meanwhile was lost
; ------------------------------------------------------------
hpilot  sta hpa+1
        lda $dc0d
        lda $dd05
        sta chi
        lda $dd04
        sta clo
        sta $d020               ; (the border: the tape is heard)
        lda $dd05
        cmp chi
        beq hp1
        bit clo
        bpl hp1
        sta chi
hp1     sec
        lda plo
        sbc clo
        sta pp
        lda phi
        sbc chi
        sta pp+1
        lda clo
        sta plo
        lda chi
        sta phi
        lda pp                  ; lo <= pulse?
        cmp lo
        lda pp+1
        sbc lo+1
        bcc hpout
        lda hi                  ; pulse <= hi?
        cmp pp
        lda hi+1
        sbc pp+1
        bcc hpout
        inc run
        bne hp2
        inc run+1
hp2     dec an
        beq hphalf
hpx
hpa     lda #0
        rti
hphalf  lda #32
        sta an
        lda half
        eor #1
        sta half
        beq hpblk
        lda swap1               ; a block's middle: a pilot pulse's bounds
        beq hpx
        lda shb
        sta lo
        lda shb+1
        sta lo+1
        lda shb+2
        sta hi
        lda shb+3
        sta hi+1
        lda #0
        sta swap1
        jmp hpx
hpblk   lda clo                 ; a block's end: its stamp for the foreground,
        sta bcl                 ; and a sync's bounds
        lda chi
        sta bch
        inc newblk
        lda swap2
        beq hpx
        lda shb+4
        sta slo
        lda shb+5
        sta slo+1
        lda shb+6
        sta shi
        lda shb+7
        sta shi+1
        lda #0
        sta swap2
        jmp hpx
hpout   lda run+1               ; the sync? 1,024 pilot pulses first
        cmp #4
        bcc hprej
        lda pp
        cmp slo
        lda pp+1
        sbc slo+1
        bcc hprej
        lda pp
        cmp shi
        lda pp+1
        sbc shi+1
        bcs hprej
        lda run
        sta syncrun
        lda run+1
        sta syncrun+1
        lda #<hdata
        sta $fffe
        lda #>hdata
        sta $ffff
        inc gotsync
        jmp hpx
hprej   lda run                 ; the second with no pilot pulse between?
        cmp rejrun
        bne @one
        lda run+1
        cmp rejrun+1
        beq @new
@one    lda run
        sta rejrun
        lda run+1
        sta rejrun+1
        jmp hpx
@new    lda #0                  ; a new run, after this pulse
        sta run
        sta run+1
        sta newblk
        sta swap1
        sta swap2
        sta half
        lda #$ff
        sta rejrun
        sta rejrun+1
        lda #32
        sta an
        lda clo
        sta bcl
        lda chi
        sta bch
        inc rstf
        lda pp+1                ; a half of it either way
        lsr a
        sta hpq+1
        lda pp
        ror a
        sta hpq
        sec
        lda pp
        sbc hpq
        sta lo
        lda pp+1
        sbc hpq+1
        sta lo+1
        clc
        lda pp
        adc hpq
        sta hi
        lda pp+1
        adc hpq+1
        sta hi+1
        jmp hpx
hpq     word 0

; ------------------------------------------------------------
; hdata  the interrupt over a section's known pulses: the edge's stamp
; into the queue (read 9 cycles later in the interrupt than hpilot
; reads it: section allows for that at the first)
;   70 cycles
; ------------------------------------------------------------
hdata   sta hda+1
        sty hdy+1
        lda $dc0d
        ldy fwr
        lda $dd05
        sta fifoh,y
        lda $dd04
        sta fifol,y
        sta $d020
        lda $dd05
        cmp fifoh,y
        beq hd1
        sta hdt+1               ; (the high byte went down meanwhile)
        lda fifol,y
        bpl hd1
hdt     lda #0
        sta fifoh,y
hd1     iny
        sty fwr
hdy     ldy #0
hda     lda #0
        rti

; ------------------------------------------------------------
; rdtape  the test tape read: until its last set is in, the deck's key
; comes up, nothing is heard for 5 seconds, or RUN/STOP
; ------------------------------------------------------------
rdtape  jsr clrres
        lda #0
        sta nunk
        sta lastdn
        sta rdstop
        sta dbgn
        sta logon
        sta quiet
        sta ticks
        sta ticks+1
        jsr capon
rloop   lda rstf                ; a new run: its first block starts at bcl
        beq @nr
        lda #0
        sta rstf
        lda bcl
        ldx bch
        ldy rstf                ; (and again meanwhile? then next time round)
        bne rloop
        sta pvl
        stx pvh
@nr     lda newblk
        beq @ns
        jsr doblk
@ns     lda gotsync
        beq @id
        jsr section
        lda lastdn
        ora rdstop
        bne rend
@id     lda $dd0d               ; the clock has turned (65,536 cycles)?
        lsr a
        bcc @k
        inc ticks
        bne @t
        inc ticks+1
@t      lda ticks+1
        cmp #8                  ; (over two minutes: enough)
        bcs rend
        ldx #3                  ; a pulse since the last turn? the last
        ldy #0                  ; edge's stamp or the run has changed (a
@q      lda plo,x               ; steady 256 cycles a pulse leaves the stamp
        cmp lastst,x            ; as it was a turn later, but not the run)
        beq @q1
        iny
@q1     sta lastst,x
        dex
        bpl @q
        lda run
        cmp lastst+4
        beq @q2
        iny
@q2     sta lastst+4
        tya
        bne @p
        inc quiet
        lda quiet
        cmp #76
        bcs rend
        bcc @k
@p      lda #0
        sta quiet
@k      lda $01                 ; the deck's key up
        and #$10
        bne rend
        lda $dc01               ; RUN/STOP
        bpl rend
        jmp rloop
rend    jmp capoff
lastst  byte 0,0,0,0,0

; ------------------------------------------------------------
; doblk  a block of 64 pilot pulses is in: its sum (the clock at its
; start less the clock at its end, bcl) into the ring of the last 16,
; and from its mean the bounds for hpilot to take: a pilot pulse within
; 5/32 of it, a sync 2 1/8 to 2 7/8 of it
;   uses: a, x, y, t0-t5
; ------------------------------------------------------------
doblk   lda #0
        sta newblk
        lda bcl
        ldx bch
        ldy newblk              ; (the next one already, or a new run: this
        bne @no                 ; stamp may be half the next: let it go)
        ldy rstf
        beq @go
@no     rts
@go     sta t3
        stx t4
        sec
        lda pvl
        sbc t3
        sta t0
        lda pvh
        sbc t4
        sta t1
        lda t3
        sta pvl
        lda t4
        sta pvh
        ldx bi
        lda t0
        sta blkl,x
        lda t1
        sta blkh,x
        inx
        txa
        and #15
        sta bi
        lda #0                  ; the mean: the sum / 64
        sta t2
        asl t0
        rol t1
        rol t2
        asl t0
        rol t1
        rol t2                  ; t1/t2
        lda t2                  ; an eighth: t3/t4
        lsr a
        sta t4
        lda t1
        ror a
        lsr t4
        ror a
        lsr t4
        ror a
        sta t3
        lda t4                  ; a 32nd: t5/t0
        lsr a
        sta t0
        lda t3
        ror a
        lsr t0
        ror a
        sta t5
        sec                     ; lo = mean - 1/8 - 1/32
        lda t1
        sbc t3
        sta shb
        lda t2
        sbc t4
        sta shb+1
        sec
        lda shb
        sbc t5
        sta shb
        lda shb+1
        sbc t0
        sta shb+1
        clc                     ; hi = mean + 1/8 + 1/32
        lda t1
        adc t3
        sta shb+2
        lda t2
        adc t4
        sta shb+3
        clc
        lda shb+2
        adc t5
        sta shb+2
        lda shb+3
        adc t0
        sta shb+3
        lda t1                  ; slo = 2 x mean + 1/8
        asl a
        sta shb+4
        lda t2
        rol a
        sta shb+5
        clc
        lda shb+4
        adc t3
        sta shb+4
        lda shb+5
        adc t4
        sta shb+5
        clc                     ; shi = 3 x mean - 1/8
        lda shb+4
        adc t1
        sta shb+6
        lda shb+5
        adc t2
        sta shb+7
        sec
        lda shb+6
        sbc t3
        sta shb+6
        lda shb+7
        sbc t4
        sta shb+7
        sec
        lda shb+6
        sbc t3
        sta shb+6
        lda shb+7
        sbc t4
        sta shb+7
        lda rstf                ; (unless a new run began meanwhile, or
        bne @c                  ; begins just now: then taken back, long
        inc swap1               ; before hpilot looks, 32 pulses on. No sei:
        inc swap2               ; an edge kept waiting is timed late)
        lda rstf
        beq @c
        lda #0
        sta swap1
        sta swap2
@c      rts

; ------------------------------------------------------------
; topilot  back to looking for a pilot: what the queue still holds is
; dropped (the next pulse hpilot sees is then too long: passed over)
; ------------------------------------------------------------
topilot sei
        jsr pilrst
        lda #<hpilot
        sta $fffe
        lda #>hpilot
        sta $ffff
        lda fwr
        sta frd
        cli
        rts

; ------------------------------------------------------------
; popw  the next pulse from the queue (pp), waited for
;   out:  c set if it never came (the deck's key up, 5 seconds of
;         nothing, RUN/STOP)
;   uses: a, y
; ------------------------------------------------------------
popw    ldy frd
        cpy fwr
        bne @got
        lda $dd0d
        lsr a
        bcc @k
        lda fwr
        cmp lastc
        sta lastc
        bne @p
        inc quiet
        lda quiet
        cmp #76
        bcs @ab
        bcc @k
@p      lda #0
        sta quiet
@k      lda $01
        and #$10
        bne @ab
        lda $dc01
        bmi popw
@ab     sec
        rts
@got    lda fifol,y
        sta clo
        lda fifoh,y
        sta chi
        iny
        sty frd
        sec
        lda plo
        sbc clo
        sta pp
        lda phi
        sbc chi
        sta pp+1
        lda clo
        sta plo
        lda chi
        sta phi
        clc
        rts

; ------------------------------------------------------------
; mktab  n x h for n = 1-12 from S (h = S / 4096): nomt rounded, ceit
; rounded up
;   uses: a, x, t0-t5
; ------------------------------------------------------------
mktab   lda #0
        sta t0
        sta t1
        sta t2
        ldx #1
@n      clc
        lda t0
        adc ss
        sta t0
        lda t1
        adc ss+1
        sta t1
        lda t2
        adc ss+2
        sta t2
        clc                     ; + 2048, / 4096
        lda t1
        adc #$08
        sta t3
        lda t2
        adc #0
        jsr @sh
        sta nomtl,x
        lda t4
        sta nomth,x
        clc                     ; + 4095, / 4096
        lda t0
        adc #$ff
        lda t1
        adc #$0f
        sta t3
        lda t2
        adc #0
        jsr @sh
        sta ceitl,x
        lda t4
        sta ceith,x
        inx
        cpx #13
        bne @n
        rts
@sh     sta t4                  ; t3 (low), a (high) / 16: a low, t4 high
        lda t3
        lsr t4
        ror a
        lsr t4
        ror a
        lsr t4
        ror a
        lsr t4
        ror a
        rts

; ------------------------------------------------------------
; section  a sync was found: S from the ring, the marker's 12 pulses,
; which m they fit and which set the pilot's length says; then the known
; pulses' numbers (stat) and the set's results (its record)
; ------------------------------------------------------------
section lda #0
        sta gotsync
        sec                     ; the sync's end as hdata would have stamped
        lda plo                 ; it, 9 cycles later than hpilot did (the
        sbc #9                  ; first wow window starts here)
        sta plo
        sta wst
        lda phi
        sbc #0
        sta phi
        sta wst+1
        lda newblk
        beq @s0
        jsr doblk
@s0     lda #0
        sta ss
        sta ss+1
        sta ss+2
        ldx #15
@s      clc
        lda ss
        adc blkl,x
        sta ss
        lda ss+1
        adc blkh,x
        sta ss+1
        bcc @s1
        inc ss+2
@s1     dex
        bpl @s
        jsr mktab
        lda #0
        sta mi
@m      jsr popw
        bcc @m1
        jmp secstop
@m1     ldx mi
        lda pp
        sta mkl,x
        lda pp+1
        sta mkh,x
        inx
        stx mi
        cpx #12
        bne @m
        ldx #0                  ; the fit to m = 2, 3, 4
        stx t6
@f      lda #0
        sta t4
        sta t5
        ldy #0
@fi     lda mkcls,y
        asl a
        clc
        adc t6
        adc #2
        tax                     ; n = m + 2k
        sec
        lda mkl,y
        sbc nomtl,x
        sta t0
        lda mkh,y
        sbc nomth,x
        bcs @fp
        eor #$ff
        sta t1
        lda t0
        eor #$ff
        adc #1
        sta t0
        bcc @fa
        inc t1
        jmp @fa
@fp     sta t1
@fa     clc
        lda t4
        adc t0
        sta t4
        lda t5
        adc t1
        sta t5
        bcc @fn
        lda #$ff
        sta t4
        sta t5
@fn     iny
        cpy #12
        bne @fi
        lda t6
        asl a
        tax
        lda t4
        sta fits,x
        lda t5
        sta fits+1,x
        inc t6
        lda t6
        cmp #3
        bne @f
        ldx #0                  ; the least (the first of equals)
        ldy #2
@b      lda fits,y
        cmp fits,x
        lda fits+1,y
        sbc fits+1,x
        bcs @b1
        tya
        tax
@b1     iny
        iny
        cpy #6
        bne @b
        txa
        lsr a
        clc
        adc #2
        sta mm
        lda fits,x
        sta t4
        lda fits+1,x
        sta t5
        clc                     ; a marker's fit is under 3S / 2048
        lda ss
        adc ss
        sta t0
        lda ss+1
        adc ss+1
        sta t1
        lda ss+2
        adc ss+2
        sta t2
        clc
        lda t0
        adc ss
        lda t1
        adc ss+1
        sta t1
        lda t2
        adc ss+2
        lsr a
        ror t1
        lsr a
        ror t1
        lsr a
        ror t1                  ; t1 low, a high
        sta t2
        lda t4
        cmp t1
        lda t5
        sbc t2
        bcs @unk
        sec                     ; the set: (run - pilot0) / 16
        lda syncrun
        sbc #<pilot0
        sta t0
        lda syncrun+1
        sbc #>pilot0
        bcc @unk
        lsr a
        ror t0
        lsr a
        ror t0
        lsr a
        ror t0
        lsr a
        ror t0
        cmp #0
        bne @unk
        ldx t0
        cpx #nsets
        bcs @unk
        lda setm,x
        cmp mm
        beq secgo
@unk    inc nunk
        jmp topilot

secgo   stx jj
        clc                     ; its record
        lda #<rec0
        adc roff,x
        sta p1
        lda #>rec0
        adc rofh,x
        sta p1+1
        ldx #0                  ; each class's place and bounds
        ldy mm
@c      lda nomtl,y
        sta noml,x
        lda nomth,y
        sta nomh,x
        lda ceitl-1,y
        sta elol,x
        lda ceith-1,y
        sta eloh,x
        lda ceitl+1,y
        sta ehil,x
        lda ceith+1,y
        sta ehih,x
        iny
        iny
        inx
        cpx #4
        bne @c
        lda ceitl+1             ; (class 0 from h on, class 3 to 12h)
        sta elol
        lda ceith+1
        sta eloh
        lda ceitl+12
        sta ehil+3
        lda ceith+12
        sta ehih+3
        lda #0
        sta maxpos
        sta maxdev3
        sta errs
        sta errs+1
        sta sumsq
        sta sumsq+1
        sta sumsq+2
        sta sumsq+3
        sta wix
        sta nwn
        sta wmax                ; the most -32,768, the least 32,767
        lda #$80
        sta wmax+1
        lda #$7f
        sta wmin+1
        lda #$ff
        sta wmin
        sta minneg
        sta mindev0
        ldx #15                 ; flutter: each pair's last pulse as if in place
        lda #128
@z      sta lastq,x
        dex
        bpl @z
        lda dbglog              ; (the tests: two sections' pulses kept, the
        beq @nl                 ; first from set dbglog - 1 on: keeping them
        sec                     ; takes 50 cycles a pulse more, which the
        sbc #1                  ; two quickest sets haven't)
        cmp jj
        beq @lg
        bcs @nl
@lg     lda dbgn
        cmp #2
        bcs @nl
        tax
        lda jj
        sta dbgj,x
        lda #<logbase
        sta p2
        lda #>logbase
        sta p2+1
        cpx #0
        beq @l1
        clc
        lda p2
        adc #<logsize
        sta p2
        lda p2+1
        adc #>logsize
        sta p2+1
@l1     lda #1
        sta logon
@nl     sec                     ; the marker's pulses again, from the queue
        lda frd                 ; (they are still in it: 12 back)
        sbc #12
        sta frd
        lda wst
        sta plo
        lda wst+1
        sta phi
        lda #<seqk              ; (its first pulse has the sync before it)
        sta rbp
        lda #>seqk
        sta rbp+1
        lda #0
        sta seqi
        sta lastw
        lda #128
        sta wc

; ---- the known pulses, as they come: its class and the pair it makes
; from seqk; how far it is from its place (clamped to -128..127, kept
; + 128), whether it would be misread; the worst so far for its class;
; the square of its difference from the last pulse of the same pair
; (flutter). Every 128 pulses: winend. 205 cycles a pulse, and hdata's 82,
; of 364 on the mean for the quickest set ----
dloop   ldy frd
        cpy fwr
        bne @got
        jmp dwait
@got    lda fifol,y
        sta clo
        lda fifoh,y
        sta chi
        iny
        sty frd
        sec
        lda plo
        sbc clo
        sta pp
        lda phi
        sbc chi
        sta pp+1
        lda clo
        sta plo
        lda chi
        sta phi
        lda logon
        beq @nl
        jsr logpp
@nl     ldy seqi                ; the pair: the class before x 4 + its class
        lda (rbp),y
        sta pair
        and #3
        tax
        iny
        sty seqi
        bne @np
        inc rbp+1
@np     sec
        lda pp
        sbc noml,x
        sta dev
        lda pp+1
        sbc nomh,x
        beq @late
        cmp #$ff
        beq @early
        bmi @lowc               ; further than fits a byte: clamped
@highc  lda #$ff
        bne @chk
@lowc   lda #0
        beq @chk
@late   lda dev
        bmi @highc
        cmp #32
        eor #$80
        bcs @chk
        bcc dput
@early  lda dev
        bpl @lowc
        cmp #$e0
        eor #$80
        bcs dput
@chk    sta dq                  ; 32 or more off: misread?
        jsr miss
        lda dq
dput    sta dq
        cpx #0
        beq dk0
        cpx #3
        beq dk3
        cmp maxpos
        bcc @a
        sta maxpos
@a      cmp minneg
        bcs dflut
        sta minneg
        bcc dflut
dk0     cmp maxpos
        bcc @a
        sta maxpos
@a      cmp mindev0
        bcs dflut
        sta mindev0
        bcc dflut
dk3     cmp minneg
        bcs @a
        sta minneg
@a      cmp maxdev3
        bcc dflut
        sta maxdev3
dflut   ldy pair
        sec
        sbc lastq,y
        bcs @p
        eor #$ff
        adc #1
@p      tax
        clc
        lda sumsq
        adc sql,x
        sta sumsq
        lda sumsq+1
        adc sqh,x
        sta sumsq+1
        bcc @n
        inc sumsq+2
        bne @n
        inc sumsq+3
@n      lda dq
        sta lastq,y
        dec wc
        beq @w
        jmp dloop
@w      lda lastw               ; (the 12 after the last window: the end)
        bne secend
        jsr winend
        jmp dloop
dwait   lda $dd0d               ; none waiting: the tape stopped?
        lsr a
        bcc @k
        lda fwr
        cmp lastc
        sta lastc
        bne @p
        inc quiet
        lda quiet
        cmp #76
        bcs secstop
        bcc @k
@p      lda #0
        sta quiet
@k      lda $01
        and #$10
        bne secstop
        lda $dc01
        bpl secstop
        jmp dloop
secstop lda #1
        sta rdstop
        rts

; ---- the section's results into its record ----
secend  ldy #r_found
        lda #1
        sta (p1),y
        iny
        lda ss
        sta (p1),y
        iny
        lda ss+1
        sta (p1),y
        iny
        lda ss+2
        sta (p1),y
        ldx #0
@r      iny
        lda maxpos,x            ; (maxpos to nwn: in a row, in the record's order)
        sta (p1),y
        inx
        cpx #15
        bne @r
        lda logon
        beq @n
        lda #0
        sta logon
        inc dbgn
@n      lda jj
        cmp #nsets-1
        bne @x
        lda #1
        sta lastdn
@x      jmp topilot

; miss  the pulse pp of class x: counted if it would be misread (65,535
; at most)
;   keeps: x
miss    lda pp
        cmp elol,x
        lda pp+1
        sbc eloh,x
        bcc @err
        lda pp
        cmp ehil,x
        lda pp+1
        sbc ehih,x
        bcc @ok
@err    inc errs
        bne @ok
        inc errs+1
        bne @ok
        dec errs
        dec errs+1
@ok     rts

; logpp  (the tests) the pulse pp kept, if this section's are
;   keeps: x
logpp   lda logon
        beq @x
        ldy #0
        lda pp
        sta (p2),y
        iny
        lda pp+1
        sta (p2),y
        clc
        lda p2
        adc #2
        sta p2
        bcc @x
        inc p2+1
@x      rts

; ------------------------------------------------------------
; winend  128 known pulses went by: their time (the clock then and now)
; against what their classes come to at the pilot's h, as a share of it
; in 1/65,536 (-32,767..32,767): the fastest and slowest window kept
;   uses: a, x, y, t0-t1, ma, mb, mr, sgn
; ------------------------------------------------------------
winend  lda #128
        sta wc
        ldx wix                 ; (after the last whole window: 12 pulses more)
        cpx #nwin-1
        bne @go
        lda #nwant-nwin*128
        sta wc
        inc lastw
@go     sec                     ; the time, its low 16 bits
        lda wst
        sbc plo
        sta t0
        lda wst+1
        sbc phi
        sta t1
        lda plo
        sta wst
        lda phi
        sta wst+1
        ldx wix                 ; the quanta: 128 m + 2 x the classes' sum
        inc wix
        lda wksum,x
        asl a
        sta mb
        lda #0
        rol a
        sta mb+1
        lda mm
        lsr a
        tay
        lda #0
        ror a
        clc
        adc mb
        sta mb
        tya
        adc mb+1
        sta mb+1
        lda ss                  ; x S, + 2048, / 4096: the cycles expected
        sta ma
        lda ss+1
        sta ma+1
        lda ss+2
        sta ma+2
        lda #0
        sta ma+3
        jsr mulu
        clc
        lda mr+1
        adc #$08
        sta mr+1
        bcc @e
        inc mr+2
        bne @e
        inc mr+3
@e      ldy #4
@e4     lsr mr+3
        ror mr+2
        ror mr+1
        dey
        bne @e4                 ; mr+1..mr+3
        sec                     ; the time less that: 16 bits, signed
        lda t0
        sbc mr+1
        sta t0
        lda t1
        sbc mr+2
        sta t1
        sta sgn
        bpl @pos
        sec
        lda #0
        sbc t0
        sta t0
        lda #0
        sbc t1
        sta t1
@pos    lda #0                  ; x 65,536, / the cycles expected
        sta ma
        sta ma+1
        sta mb+3
        lda t0
        sta ma+2
        lda t1
        sta ma+3
        lda mr+1
        sta mb
        lda mr+2
        sta mb+1
        lda mr+3
        sta mb+2
        jsr divu
        lda ma+2                ; 32,767 at most
        ora ma+3
        bne @cl
        lda ma+1
        bpl @q
@cl     lda #$ff
        sta ma
        lda #$7f
        sta ma+1
@q      bit sgn
        bpl @sg
        sec
        lda #0
        sbc ma
        sta ma
        lda #0
        sbc ma+1
        sta ma+1
@sg     lda ma                  ; more than the most?
        cmp wmax
        lda ma+1
        sbc wmax+1
        bvc @v1
        eor #$80
@v1     bmi @nmax
        lda ma
        sta wmax
        lda ma+1
        sta wmax+1
@nmax   lda ma                  ; less than the least?
        cmp wmin
        lda ma+1
        sbc wmin+1
        bvc @v2
        eor #$80
@v2     bpl @nmin
        lda ma
        sta wmin
        lda ma+1
        sta wmin+1
@nmin   inc nwn
        sec                     ; the queue's most (the tests look)
        lda fwr
        sbc frd
        cmp fpeak
        bcc @x
        sta fpeak
@x      rts
