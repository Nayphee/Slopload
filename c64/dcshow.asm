; ------------------------------------------------------------
; dcshow.asm  -  DECK-CHECK: what the test tape's numbers say
; (tools/deckmodel.py's shown(), safe(), recommend() and summary(), in
; the same whole numbers)
; ------------------------------------------------------------

hh      byte 0                  ; the set's quantum
dm      byte 0                  ; its m
hf      word 0                  ; its measured quantum x 256 (S / 16)
cv      byte 0,0,0              ; a margin (24 bits, signed, 1/256 cycle)
mgv     byte 0,0,0              ; the least of them
mabs    byte 0,0,0              ; ... without its sign
msgn    byte 0                  ; ... and its sign (bit 7)
rt      byte 0,0,0,0
fa      word 0
d_speed word 0                  ; the set's line: speed, 0.1%
d_wow   word 0                  ; wow, 0.01%
d_flut  word 0                  ; flutter, tenths of a cycle
d_marg  word 0                  ; margin, tenths of a cycle (msgn its sign)
nread   byte 0                  ; the first screen: sets read
s_speed word 0                  ; their speeds' sum, then their mean
s_wow   word 0                  ; the most wow
s_flut  word 0                  ; the most flutter
s_err   word 0                  ; pulses misread
recoff  byte 0                  ; the speed + 12 with the screen off ($ff: none)
recmod  byte 0                  ; ... and with a module
sf      byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0     ; each set safe: screen off,
        byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0     ; and with the module's jitter
pdec    byte 0
pwid    byte 0
pneg    byte 0
dg      byte 0,0,0,0,0

; ------------------------------------------------------------
; mulu  mr (4) = ma (4) x mb (2); ma and mb are used up
; divu  ma (4) = ma / mb (4); mr the remainder
; isqrt ma (2) = the square root of mr (4), rounded down; mr used up
;   use: a, x, y, t0-t5
; ------------------------------------------------------------
mulu    lda #0
        sta mr
        sta mr+1
        sta mr+2
        sta mr+3
        ldy #16
@b      lsr mb+1
        ror mb
        bcc @n
        clc
        lda mr
        adc ma
        sta mr
        lda mr+1
        adc ma+1
        sta mr+1
        lda mr+2
        adc ma+2
        sta mr+2
        lda mr+3
        adc ma+3
        sta mr+3
@n      asl ma
        rol ma+1
        rol ma+2
        rol ma+3
        dey
        bne @b
        rts

divu    lda #0
        sta mr
        sta mr+1
        sta mr+2
        sta mr+3
        ldy #32
@b      asl ma
        rol ma+1
        rol ma+2
        rol ma+3
        rol mr
        rol mr+1
        rol mr+2
        rol mr+3
        lda mr
        cmp mb
        lda mr+1
        sbc mb+1
        lda mr+2
        sbc mb+2
        lda mr+3
        sbc mb+3
        bcc @n
        lda mr
        sbc mb
        sta mr
        lda mr+1
        sbc mb+1
        sta mr+1
        lda mr+2
        sbc mb+2
        sta mr+2
        lda mr+3
        sbc mb+3
        sta mr+3
        inc ma
@n      dey
        bne @b
        rts

isqrt   lda #0
        sta ma
        sta ma+1
        sta t0
        sta t1
        sta t2
        ldx #16
@l      ldy #2                  ; the next two bits down into the remainder
@s      asl mr
        rol mr+1
        rol mr+2
        rol mr+3
        rol t0
        rol t1
        rol t2
        dey
        bne @s
        asl ma
        rol ma+1
        lda ma                  ; twice the root and one
        sec
        rol a
        sta t3
        lda ma+1
        rol a
        sta t4
        lda #0
        rol a
        sta t5
        lda t0
        cmp t3
        lda t1
        sbc t4
        lda t2
        sbc t5
        bcc @n
        lda t0
        sbc t3
        sta t0
        lda t1
        sbc t4
        sta t1
        lda t2
        sbc t5
        sta t2
        inc ma
@n      dex
        bne @l
        rts

; mr2ma  the product as the next number; mb16: mb = a (low), x (high)
; s2mb   mb = S; addhs: mr + S / 2 (for a rounded quotient)
mr2ma   lda mr
        sta ma
        lda mr+1
        sta ma+1
        lda mr+2
        sta ma+2
        lda mr+3
        sta ma+3
        rts
mb16    sta mb
        stx mb+1
        lda #0
        sta mb+2
        sta mb+3
        rts
s2mb    lda ss
        sta mb
        lda ss+1
        sta mb+1
        lda ss+2
        sta mb+2
        lda #0
        sta mb+3
        rts
addhs   lda ss+2
        lsr a
        sta t2
        lda ss+1
        ror a
        sta t1
        lda ss
        ror a
        clc
        adc mr
        sta mr
        lda t1
        adc mr+1
        sta mr+1
        lda t2
        adc mr+2
        sta mr+2
        bcc @x
        inc mr+3
@x      rts

; ------------------------------------------------------------
; derive  set x's line from its record: d_speed, d_wow, d_flut, d_marg
; (and msgn, mabs), errs; hh, ss
;   out:  c set if the set wasn't read
; ------------------------------------------------------------
derive  clc
        lda #<rec0
        adc roff,x
        sta p1
        lda #>rec0
        adc rofh,x
        sta p1+1
        lda seth,x
        sta hh
        lda setm,x
        sta dm
        ldy #r_found
        lda (p1),y
        bne @f
        sec
        rts
@f      iny
        lda (p1),y
        sta ss
        iny
        lda (p1),y
        sta ss+1
        iny
        lda (p1),y
        sta ss+2
        ldx #0
@c      iny
        lda (p1),y
        sta maxpos,x
        inx
        cpx #15
        bne @c
        lda ss+2                ; the quantum x 256: S / 16
        sta t0
        lda ss+1
        sta hf+1
        lda ss
        ldy #4
@h      lsr t0
        ror hf+1
        ror a
        dey
        bne @h
        sta hf
        lda #$ff                ; the margin: the least of four
        sta mgv
        sta mgv+1
        lda #$7f
        sta mgv+2
        sec                     ; late, classes 0-2: h - the worst
        lda #128
        sbc maxpos
        sta t0
        lda #0
        sbc #0
        sta t1
        lda #1
        jsr cand
        sec                     ; early, classes 1-3: h + the worst
        lda minneg
        sbc #128
        sta t0
        lda #0
        sbc #0
        sta t1
        lda #1
        jsr cand
        sec                     ; a class 0 early: (m - 1) h + the worst
        lda mindev0
        sbc #128
        sta t0
        lda #0
        sbc #0
        sta t1
        ldx dm
        dex
        txa
        jsr cand
        sec                     ; a class 3 late: (6 - m) h - the worst
        lda #128
        sbc maxdev3
        sta t0
        lda #0
        sbc #0
        sta t1
        sec
        lda #6
        sbc dm
        jsr cand
        lda mgv+2
        sta msgn
        bpl @p
        sec
        lda #0
        sbc mgv
        sta mabs
        lda #0
        sbc mgv+1
        sta mabs+1
        lda #0
        sbc mgv+2
        sta mabs+2
        jmp @m
@p      lda mgv
        sta mabs
        lda mgv+1
        sta mabs+1
        lda mgv+2
        sta mabs+2
@m      jsr mabs2ma             ; in tenths of the set's own cycles:
        lda hh                  ; x h x 160 / S
        ldx #0
        jsr mb16
        jsr mulu
        jsr mr2ma
        lda #160
        ldx #0
        jsr mb16
        jsr mulu
        jsr mr2ma
        jsr s2mb
        jsr divu
        lda ma
        sta d_marg
        lda ma+1
        sta d_marg+1
        lda #$00                ; the speed: h x 4,096,000 / S, rounded
        sta ma
        sta ma+3
        lda #$80
        sta ma+1
        lda #$3e
        sta ma+2
        lda hh
        ldx #0
        jsr mb16
        jsr mulu
        jsr addhs
        jsr mr2ma
        jsr s2mb
        jsr divu
        lda ma
        sta d_speed
        lda ma+1
        sta d_speed+1
        lda #0                  ; wow: (most - least) x 10,000 / 131,072
        sta d_wow
        sta d_wow+1
        lda nwn
        beq @fl
        sec
        lda wmax
        sbc wmin
        sta ma
        lda wmax+1
        sbc wmin+1
        sta ma+1
        lda #0
        sta ma+2
        sta ma+3
        lda #<10000
        ldx #>10000
        jsr mb16
        jsr mulu
        lda mr+3
        lsr a
        sta d_wow+1
        lda mr+2
        ror a
        sta d_wow
@fl     lda sumsq               ; flutter: the root of 50 x the mean square
        sta ma                  ; difference (tenths of a cycle: the
        lda sumsq+1             ; difference of two is 1.41 of one), then
        sta ma+1                ; x h x 4096 / S, rounded
        lda sumsq+2
        sta ma+2
        lda sumsq+3
        sta ma+3
        lda #<nflut
        ldx #>nflut
        jsr mb16
        jsr divu
        lda ma
        sta fa
        lda ma+1
        sta fa+1
        jsr mr2ma               ; (the remainder x 50 / the count)
        lda #50
        ldx #0
        jsr mb16
        jsr mulu
        jsr mr2ma
        lda #<nflut
        ldx #>nflut
        jsr mb16
        jsr divu
        lda ma
        pha
        lda fa
        sta ma
        lda fa+1
        sta ma+1
        lda #0
        sta ma+2
        sta ma+3
        lda #50
        ldx #0
        jsr mb16
        jsr mulu
        pla
        clc
        adc mr
        sta mr
        bcc @sq
        inc mr+1
        bne @sq
        inc mr+2
@sq     jsr isqrt
        lda #0
        sta ma+2
        sta ma+3
        lda hh
        ldx #0
        jsr mb16
        jsr mulu
        jsr mr2ma
        lda #<4096
        ldx #>4096
        jsr mb16
        jsr mulu
        jsr addhs
        jsr mr2ma
        jsr s2mb
        jsr divu
        lda ma
        sta d_flut
        lda ma+1
        sta d_flut+1
        clc
        rts

mabs2ma lda mabs
        sta ma
        lda mabs+1
        sta ma+1
        lda mabs+2
        sta ma+2
        lda #0
        sta ma+3
        rts

; cand  a x hf, + 256 x the signed number in t0/t1: the least kept in mgv
cand    tax
        lda #0
        sta cv
        sta cv+1
        sta cv+2
@m      clc
        lda cv
        adc hf
        sta cv
        lda cv+1
        adc hf+1
        sta cv+1
        bcc @n
        inc cv+2
@n      dex
        bne @m
        clc
        lda cv+1
        adc t0
        sta cv+1
        lda cv+2
        adc t1
        sta cv+2
        lda cv
        cmp mgv
        lda cv+1
        sbc mgv+1
        lda cv+2
        sbc mgv+2
        bvc @v
        eor #$80
@v      bpl @x
        lda cv
        sta mgv
        lda cv+1
        sta mgv+1
        lda cv+2
        sta mgv+2
@x      rts

; ------------------------------------------------------------
; safe  the set just derived, after a cycles of the loader's own timing:
; its margin, as cycles of its own quantum, less a is 15% of the quantum
; or more (realtape.py's safe_at): margin x h x 320 >= (20 a + 3 h) x S
;   out:  c set if it is
; ------------------------------------------------------------
safe    sta t6
        lda msgn
        bpl @go
        clc                     ; (misread: not safe)
        rts
@go     lda #0                  ; 20 a
        sta t1
        lda t6
        asl a
        rol t1
        asl a
        rol t1
        sta t0
        sta t2
        lda t1
        sta t3
        asl t0
        rol t1
        asl t0
        rol t1
        clc
        lda t0
        adc t2
        sta t0
        lda t1
        adc t3
        sta t1
        lda hh                  ; + 3 h
        asl a
        sta t2
        lda #0
        rol a
        sta t3
        clc
        lda t2
        adc hh
        sta t2
        bcc @h
        inc t3
@h      clc
        lda t0
        adc t2
        sta mb
        lda t1
        adc t3
        sta mb+1
        lda ss
        sta ma
        lda ss+1
        sta ma+1
        lda ss+2
        sta ma+2
        lda #0
        sta ma+3
        jsr mulu
        ldx #3
@r      lda mr,x
        sta rt,x
        dex
        bpl @r
        jsr mabs2ma
        lda hh
        ldx #0
        jsr mb16
        jsr mulu
        jsr mr2ma
        lda #<320
        ldx #>320
        jsr mb16
        jsr mulu
        lda mr
        cmp rt
        lda mr+1
        sbc rt+1
        lda mr+2
        sbc rt+2
        lda mr+3
        sbc rt+3
        rts

; ------------------------------------------------------------
; sumup  every set's line worked out: how many were read, their mean
; speed, the most wow and flutter, the pulses misread; which sets are
; safe (sf); then the fastest speed whose sets all are (recomm)
; ------------------------------------------------------------
sumup   lda #0
        sta nread
        ldx #7
@z      sta s_speed,x
        dex
        bpl @z
        ldx #0
@j      stx t7
        lda #0
        sta sf,x
        sta sf+nsets,x
        jsr derive
        bcs @n
        inc nread
        clc
        lda s_speed
        adc d_speed
        sta s_speed
        lda s_speed+1
        adc d_speed+1
        sta s_speed+1
        lda d_wow
        cmp s_wow
        lda d_wow+1
        sbc s_wow+1
        bcc @w
        lda d_wow
        sta s_wow
        lda d_wow+1
        sta s_wow+1
@w      lda d_flut
        cmp s_flut
        lda d_flut+1
        sbc s_flut+1
        bcc @f
        lda d_flut
        sta s_flut
        lda d_flut+1
        sta s_flut+1
@f      clc
        lda s_err
        adc errs
        sta s_err
        lda s_err+1
        adc errs+1
        sta s_err+1
        bcc @e
        lda #$ff
        sta s_err
        sta s_err+1
@e      lda #8
        jsr safe
        ldx t7
        rol sf,x
        lda jitter
        jsr safe
        ldx t7
        rol sf+nsets,x
@n      ldx t7
        inx
        cpx #nsets
        beq @all
        jmp @j
@all    lda nread               ; the mean speed, rounded
        beq recomm
        lsr a
        clc
        adc s_speed
        sta ma
        lda #0
        sta ma+2
        sta ma+3
        adc s_speed+1
        sta ma+1
        lda nread
        ldx #0
        jsr mb16
        jsr divu
        lda ma
        sta s_speed
        lda ma+1
        sta s_speed+1

; recomm  SlopLoad 64's speeds from 13 down (speed + 12 in t7): its
; quantum (19 - speed) x 4, 52 at least with the screen off; with a
; module that and its jitter, rounded up to 4, 124 at most. A quantum's
; sets (chk3): its own, and those the other pulse sets start at
recomm  lda #$ff
        sta recoff
        sta recmod
        ldx #25
@n      stx t7
        sec
        lda #31
        sbc t7
        asl a
        asl a
        sta t6
        cmp #52
        bcs @b
        lda #52
@b      ldy #0
        jsr chk3
        bcc @next
        lda recoff
        cmp #$ff
        bne @m
        lda t7
        sta recoff
@m      clc
        lda t6
        adc jitter
        adc #3
        and #$fc
        cmp #124
        bcc @c
        lda #124
@c      cmp #52
        bcs @d
        lda #52
@d      ldy #nsets
        jsr chk3
        bcc @next
        lda t7
        sta recmod
        rts
@next   ldx t7
        dex
        bpl @n
        rts

; chk3  the sets a quantum a (52-124) may be written in, all safe? y: 0
; with the screen off, nsets with the module
;   out:  c set if they are
chk3    sta t0
        sty t1
        sec
        sbc #52
        lsr a
        lsr a
        clc
        adc t1
        tax
        lda sf,x
        beq @no
        lda t0
        cmp #104
        bcs @yes
        ldx t1
        lda sf+13,x             ; (104, 2)
        beq @no
        lda t0
        cmp #72
        bcs @yes
        lda sf+5,x              ; (72, 3)
        beq @no
@yes    sec
        rts
@no     clc
        rts

; ------------------------------------------------------------
; prfix  the number in t0/t1 with a decimals, right in x columns (a minus
; before it if pneg is)
;   uses: a, x, y, t0-t1
; ------------------------------------------------------------
prfix   sta pdec
        stx pwid
        ldx #0
@d      lda #0                  ; / 10, the remainder a digit
        ldy #16
@b      asl t0
        rol t1
        rol a
        cmp #10
        bcc @n
        sbc #10
        inc t0
@n      dey
        bne @b
        sta dg,x
        inx
        cpx #5
        bne @d
        ldx #4                  ; its first digit: one before the point at least
@s      cpx pdec
        beq @g
        lda dg,x
        bne @g
        dex
        bne @s
@g      stx t0
        lda #0                  ; (nothing but noughts: no minus)
@z      ora dg,x
        dex
        bpl @z
        tax
        bne @nz
        stx pneg
@nz     ldx t0
        inx                     ; the columns it takes
        lda pdec
        beq @w
        inx
@w      lda pneg
        bpl @w2
        inx
@w2     stx t1
@sp     lda t1
        cmp pwid
        bcs @go
        lda #' '
        jsr chrout
        inc t1
        bne @sp
@go     lda pneg
        bpl @dd
        lda #'-'
        jsr chrout
@dd     ldx t0
@o      lda dg,x
        ora #'0'
        jsr chrout
        cpx pdec
        bne @o2
        txa
        beq @o2
        lda #'.'
        jsr chrout
@o2     dex
        bpl @o
        lda #0
        sta pneg
        rts

; prw  the word at a/x printed with y decimals, no padding
prw     sta t0
        stx t1
        tya
        ldx #0
        jmp prfix

; prspd  a speed (+ 12; $ff: none is safe)
prspd   cmp #$ff
        bne @s
        ldx #<tx_none
        ldy #>tx_none
        jmp print
@s      sec
        sbc #12
        bcs @p
        eor #$ff
        adc #1
        pha
        lda #'-'
        jsr chrout
        pla
@p      ldx #0
        ldy #0
        jmp prw

; ------------------------------------------------------------
; 2  the test tape read, and what it says
; ------------------------------------------------------------
aread   ldx #<tx_r1
        ldy #>tx_r1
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
@go     ldx #<tx_reading
        ldy #>tx_reading
        jsr print
        lda $01                 ; the motor on
        and #$df
        sta $01
        jsr rdtape
        jsr sumup
rdone   lda #2                  ; (tests stop here)
        jsr ptitle
        lda nread
        bne showsum
        ldx #<tx_nothing
        ldy #>tx_nothing
        jsr print
        sec
        rts

showsum ldx #<tx_s1             ; sets read
        ldy #>tx_s1
        jsr print
        lda nread
        ldx #0
        ldy #0
        jsr prw
        ldx #<tx_s1b
        ldy #>tx_s1b
        jsr print
        lda s_speed             ; tape speed
        ldx s_speed+1
        ldy #1
        jsr prw
        ldx #<tx_s2
        ldy #>tx_s2
        jsr print
        lda s_wow               ; wow
        ldx s_wow+1
        ldy #2
        jsr prw
        ldx #<tx_s3
        ldy #>tx_s3
        jsr print
        lda s_flut              ; flutter
        ldx s_flut+1
        ldy #1
        jsr prw
        ldx #<tx_s4
        ldy #>tx_s4
        jsr print
        lda s_err               ; misread
        ldx s_err+1
        ldy #0
        jsr prw
        ldx #<tx_s5
        ldy #>tx_s5
        jsr print
        lda recmod
        jsr prspd
        ldx #<tx_s6
        ldy #>tx_s6
        jsr print
        lda jitter
        ldx #0
        ldy #0
        jsr prw
        ldx #<tx_s7
        ldy #>tx_s7
        jsr print
        lda recoff
        jsr prspd
        lda nread
        cmp #nsets
        beq @all
        ldx #<tx_part
        ldy #>tx_part
        jsr print
@all    ldx #<tx_skeys
        ldy #>tx_skeys
        jsr print
@k      jsr getin
        beq @k
        cmp #'1'
        beq table
        clc
        rts

; table  every set's line
table   lda #2
        jsr ptitle
        ldx #<tx_thead
        ldy #>tx_thead
        jsr print
        ldx #0
@j      stx t7
        lda seth,x
        sta t0
        lda #0
        sta t1
        ldx #3
        jsr prfix
        lda #' '
        jsr chrout
        ldx t7
        lda setm,x
        ora #'0'
        jsr chrout
        ldx t7
        jsr derive
        bcc @r
        ldx #<tx_notrd
        ldy #>tx_notrd
        jsr print
        jmp @n
@r      lda d_speed
        sta t0
        lda d_speed+1
        sta t1
        lda #1
        ldx #7
        jsr prfix
        lda d_wow
        sta t0
        lda d_wow+1
        sta t1
        lda #2
        ldx #6
        jsr prfix
        lda d_flut
        sta t0
        lda d_flut+1
        sta t1
        lda #1
        ldx #6
        jsr prfix
        lda d_marg
        sta t0
        lda d_marg+1
        sta t1
        lda msgn
        sta pneg
        lda #1
        ldx #7
        jsr prfix
        lda errs
        sta t0
        lda errs+1
        sta t1
        lda #0
        ldx #5
        jsr prfix
        lda #13
        jsr chrout
@n      ldx t7
        inx
        cpx #nsets
        beq @all
        jmp @j
@all    sec
        rts

tx_r1   text "the test tape, rewound to its start.",13,0
tx_reading text "reading it... (run/stop stops it)",13,0
tx_nothing text "no test tape was heard.",13,0
tx_s1   text "sets read   ",0
tx_s1b  text " of 19",13,"tape speed  ",0
tx_s2   text "%",13,"wow         +-",0
tx_s3   text "%",13,"flutter     ",0
tx_s4   text " cycles",13,"misread     ",0
tx_s5   text " pulses",13,13,"slopload 64's speed (line 6) for tapes",13,"written and loaded on this deck:",13
        text 13,"with a module ",5,0
tx_s6   text 30," (its jitter ",0
tx_s7   text ")",13,"screen off    ",5,0
tx_skeys text 30,13,13,155,"1: every set  other keys: the menu",30,0
tx_none text "none",0
tx_part text 30,13,13,"(a set not read counts as not safe)",0
tx_thead text 155,"  h m  speed   wow  flut margin  bad",30,13,0
tx_notrd text "  not read",13,0
