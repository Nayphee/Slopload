; ------------------------------------------------------------
; dcblock.asm  -  DECK-CHECK: a SlopLoad tape's blocks read as the loader
; reads them, and checked: nothing is stored
;
; birq is src/core.asm's interrupt (its pilot's measure, its sync, its two
; decoders with their speed vote, its header and check: the same code but
; for where a byte goes), with the screen off as in the loader's boot
; phase. The tape's first turbo block is the loader's own (stage 1 loads
; it: 4 pages and a check byte, no header): a first block whose 9 bytes
; are no header is taken as that. Each block's end leaves a line in bk..
; for the foreground to show after the tape.
; ------------------------------------------------------------

; ---- zero page (the reader's, which isn't running) ----
ld_sa = $50
ld_sx = $51
ld_sr = $52                     ; the byte coming in, over a marker bit
ld_pcount = $53                 ; pilot pulses; the speed vote's count
ld_cal = $54                    ; the quantum measured (0: not yet)
ld_key = $55
ld_chk = $56
ld_cnt = $57                    ; bytes to come (2: low, pages rounded up)
hidx = $59
hchk = $5a
bvec = $5b                      ; where a completed byte goes (2)
hbuf = $5d                      ; the header (9)
bkn = $66                       ; blocks ended
bkdone = $67                    ; the tape's last block was read, and good
iscore = $68                    ; this block is the loader's own
hdrbad = $69                    ; headers that didn't check (not the first)
bh_def = 122                    ; (src/abi.asm's h_def, tb_start, cal_start, cal_len)
btb = 11
bcal0 = 16
bcaln = 64
bkmax = 160                     ; blocks kept (their lines; the counts are of all)
alslow = 112                    ; an alignment program's quantum is over this (speed -12)

birq    sta ld_sa
        stx ld_sx
        lda #$11                ; cra: start, continuous, force load
        ldx #$59                ; crb: start, one-shot, force load, count ta
        sta $dd0e               ; quantum timer back to phase 0
        lda $dd06               ; quanta left (11 - quanta)
        stx $dd0f               ; count again from 11
        tax
        lda $dc0d
        stx $d020               ; border stripes
bmode   jmp bl_pilot            ; bl_pilot, bl_dib or bl_pfx

; ---- a data pulse: speed vote, then its bits ----
bl_dib  lda ld_pcount
        clc
bvote1  = *
        adc bptab4,x
        sta ld_pcount
        bvc bd_dib
        bmi @late
        dec ld_cal
        bne @set
@late   inc ld_cal
@set    lda ld_cal
        sta $dd04
        lda #0
        sta ld_pcount
        clv
bd_dib  lda ld_sr
        asl a
        asl a
bdclass = *
        ora bctab4,x
        bcs bd_done
        sta ld_sr
birqx   lda ld_sa
        ldx ld_sx
        rti
bd_done ldx #1
        stx ld_sr
        jmp (bvec)

bl_pfx  lda ld_pcount
        clc
bvote2  = *
        adc bptab4,x
        sta ld_pcount
        bvc bd_pfx
        bmi @late
        dec ld_cal
        bne @set
@late   inc ld_cal
@set    lda ld_cal
        sta $dd04
        lda #0
        sta ld_pcount
        clv
; ---- prefix code: class 0 = 1, 1 = 01, 2 = 001, 3 = 000 ----
bd_pfx
bpclass = *
        lda bctab4,x
        beq @c0
        cmp #2
        bcc @c1
        beq @c2
        asl ld_sr               ; 3: 0 0 0
        bcs bpf00
        asl ld_sr
        bcs @f0
        asl ld_sr
        bcs @fn
        jmp birqx
@c2     asl ld_sr               ; 2: 0 0 1
        bcs bpf01
        asl ld_sr
        bcs @f1
@c0     sec                     ; 0: 1
        rol ld_sr
        bcs @fn
        jmp birqx
@c1     asl ld_sr               ; 1: 0 1
        bcs @f1
        sec
        rol ld_sr
        bcs @fn
        jmp birqx
@fn     ldx #%1
        bne @fx
@f1     ldx #%11
        bne @fx
@f0     ldx #%10
@fx     lda ld_sr
        stx ld_sr
        jmp (bvec)
bpf00   lda ld_sr
        ldx #%100
        stx ld_sr
        jmp (bvec)
bpf01   lda ld_sr
        ldx #%101
        stx ld_sr
        jmp (bvec)

; ---- pilot: count class 0 pulses, measure, wait for the sync ----
bl_pilot
        cpx #7
        bcc @nc0
        cpx #btb
        bcs bplrst              ; gap or glitch
        inc ld_pcount
        lda ld_pcount
        cmp #bcal0
        beq @go
        cmp #bcal0+bcaln
        bne @x
        lda $dc07               ; 64 pulses of 4h = 256h cycles; counting
        eor #$ff                ; from $ff7f, the high byte is h rounded
        sbc #1
        sta $dd04
        sta ld_cal
        lda #bcal0
        sta ld_pcount
@go     lda #$11
        sta $dc0f               ; stopwatch from $ff7f
@x      jmp birqx
@nc0    cpx #3
        bcs bplrst              ; class 1 or 2: noise
        lda ld_cal
        beq bplrst              ; class 3 before the measurement
        bit $dd0d               ; sync: timer b's flag cleared, for b_head
        lda #<bl_dib            ; the header follows, 2 bits a pulse in
        sta bmode+1             ; the (4 + 2k)h pulse set
        lda #>bl_dib
        sta bmode+2
        ldx #2
        jsr bsetm
        lda #<b_head
        sta bvec
        lda #>b_head
        sta bvec+1
        lda #0
        sta hidx
        sta ld_pcount
        lda #$a5
        sta hchk
        lda #1
        sta ld_sr
        jmp birqx

; ---- back to looking for a pilot ----
bplrst  lda #<bl_pilot
        sta bmode+1
        lda #>bl_pilot
        sta bmode+2
        lda #0
        sta ld_pcount
        sta ld_cal
        lda #bh_def-1
        sta $dd04
        jmp birqx

; bsetm  the class and vote tables for pulse set m = x + 2 (their low
; bytes: neither table crosses a page, tools/deckgen.py checks)
bsetm   txa
        clc
        adc #<bcbase
        sta bdclass+1
        sta bpclass+1
        txa
        adc #<bpbase
        sta bvote1+1
        sta bvote2+1
        rts

; ---- header byte ----
b_head  ldx hidx
        sta hbuf,x
        eor hchk
        sta hchk
        inx
        stx hidx
        cpx #9
        bcs @full
        jmp birqx
@full   lda hchk
        beq @old                ; ($a5: a tape up to 1.0-rc29)
        cmp #$cc                ; ($a5 xor $69)
        beq @new
        lda bfst                ; no header: a program's first block is the
        beq @bad                ; loader's own, 4 pages (1,015 bytes more)
        lda #1                  ; and its check
        sta iscore
        lda hchk
        eor #$a5
        sta ld_chk
        lda #$45                ; (eor: its check is an xor)
        sta bcop
        lda #0
        sta ld_key
        lda #$f7
        sta ld_cnt
        lda #4
        sta ld_cnt+1
        bne @data               ; (always)
@bad    inc hdrbad
        jmp bplrst
@new    lda #$65                ; the check byte a sum: adc, from chkseed
        ldx #$1b                ; (src/core.asm, b_data)
        bne @ok                 ; (always)
@old    lda #$45                ; an xor: eor, from 0
        ldx #0
@ok     sta bcop
        stx ld_chk
        lda #2                  ; a gap in it: the loader takes nothing it
        bit $dd0d               ; says, whatever its check byte
        bne @bad
        lda hbuf+2
        sta ld_cnt
        lda hbuf+3
        sta ld_cnt+1
        lda hbuf+4
        sta ld_key
        lda #0
        sta iscore
        lda hbuf+5              ; flags bits 4-5: pulse set m - 2,
        lsr a                   ; bit 6: prefix code
        lsr a
        lsr a
        lsr a
        and #3
        tax
        jsr bsetm
        bit hbuf+5
        bvc @d
        lda #<bl_pfx
        sta bmode+1
        lda #>bl_pfx
        sta bmode+2
@d      lda #<b_pad
        sta bvec
        lda #>b_pad
        sta bvec+1
        jmp birqx
@data   lda #<b_data
        sta bvec
        lda #>b_data
        sta bvec+1
        jmp birqx

; ---- the pad byte after the header: thrown away ----
b_pad   lda #<b_data
        sta bvec
        lda #>b_data
        sta bvec+1
        jmp birqx

; ---- data byte: into the check only ----
b_data  eor ld_key
bcop    adc ld_chk              ; (adc: the carry is set; or eor)
        sta ld_chk
        dec ld_cnt
        bne @x
        dec ld_cnt+1
        bne @x
        lda #<b_check
        sta bvec
        lda #>b_check
        sta bvec+1
@x      jmp birqx

; ---- check byte: the block counted, and its line ----
; What the verdict needs is counted here, whatever the lines hold (bkmax
; of them): a tape of more blocks was told it wouldn't load. A program's
; numbers start at 0, after the loader's own block: one that starts later,
; or without it, is a tape begun late. An alignment section's program
; (slopload.py -align: SlopLoad ALIGN, known by its place, its length and
; the slowest speed) isn't the tape's last: the program comes after it
; A gap since the header (timer b run out: the tape stopped, or edges
; lost) is bad whatever the check byte says, as the loader has it
b_check ldy #1                  ; y: 1 good, 2 bad
        cmp ld_chk
        bne @ng
        lda #2
        bit $dd0d
        beq @st
@ng     iny
        inc bbad
        bne @st
        inc bbad+1
@st     inc bknt
        bne @t
        inc bknt+1
@t      lda #0
        sta bfst
        lda iscore
        beq @num
        iny                     ; 5, 6: the loader's own
        iny
        iny
        iny
        lda #0
        sta bexp
        lda #1
        sta bcor
        bne @rec
@num    lda hbuf+6              ; this number less the one expected
        sec
        sbc bexp
        clc
        adc bmis
        sta bmis
        bcc @m
        inc bmis+1
@m      ldx hbuf+6
        inx
        stx bexp
@rec    ldx bkn
        cpx #bkmax
        bcs @k
        tya
        sta bkst,x
        lda hbuf
        sta bkal,x
        lda hbuf+1
        sta bkah,x
        lda hbuf+2
        sta bkll,x
        lda hbuf+3
        sta bklh,x
        lda hbuf+5
        sta bkfl,x
        lda hbuf+6
        sta bksq,x
        inc bkn
@k      cpy #1                  ; the program's last block, and good: done,
        bne @full               ; unless it is the alignment's
        lda hbuf+5
        bpl @full
        lda baln
        ora hbuf+6
        bne @done
        ldx #3
@al     lda hbuf,x
        cmp alhead,x
        bne @done
        dex
        bpl @al
        lda ld_cal
        cmp #alslow
        bcc @done
        inc baln
        inc bfst                ; (a program's first block to come again)
        lda #0
        sta bcor
        sta bexp
        beq @full
@done   lda #1
        sta bkdone
@full   lda #0
        sta iscore
        jmp bplrst

; (bcbase and bpbase, the class and vote tables: at the program's start,
; in one page)

; ------------------------------------------------------------
; chktape  a SlopLoad tape's blocks read: until its last block is in
; and good, the deck's key comes up, nothing changes for 5 seconds, or
; RUN/STOP
; ------------------------------------------------------------
chktape lda #0
        ldx #bcntn-1
@z      sta bcnt,x
        dex
        bpl @z
        sta bkn
        sta bkdone
        sta iscore
        sta hdrbad
        sta quiet
        inc bfst
        sei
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
        lda #<birq
        sta $fffe
        lda #>birq
        sta $ffff
        lda #<bl_pilot
        sta bmode+1
        lda #>bl_pilot
        sta bmode+2
        lda #0
        sta ld_pcount
        sta ld_cal
        sta $dd05
        sta $dd07
        lda #bh_def-1
        sta $dd04
        lda #btb
        sta $dd06
        lda #$7f                ; the stopwatch counts from $ff7f
        sta $dc06
        lda #$ff
        sta $dc07
        lda #$15                ; ram, i/o, ram; the motor on
        sta $01
        lda #$7f                ; (RUN/STOP's row of the keyboard)
        sta $dc00
        lda #$90
        sta $dc0d
        lda $dc0d
        cli
@loop   lda bkdone
        bne @end
        lda $01                 ; the deck's key up
        and #$10
        bne @end
        lda $dc01               ; RUN/STOP
        bpl @end
@f      lda $d012               ; a frame gone by?
        cmp #250
        bne @loop
@f2     lda $d012
        cmp #250
        beq @f2
        clc                     ; anything heard since the last? (the
        lda ld_pcount           ; decoder's state moved)
        adc ld_sr
        adc hidx
        adc ld_cnt
        cmp lastc
        sta lastc
        bne @p
        inc quiet
        lda quiet
        cmp #250
        bcc @loop
        bcs @end
@p      lda #0
        sta quiet
        beq @loop
@end    sei
        lda #$7f
        sta $dc0d
        lda $dc0d
        lda #$37                ; the KERNAL back, the motor off
        sta $01
        lda #0
        sta $dd0e
        sta $dd0f
        sta $dc0f
        sta $d020
        jsr keyup               ; (RUN/STOP let go)
        lda $d011
        ora #$10
        sta $d011
        lda #$81                ; the KERNAL's clock interrupt again
        sta $dc0d
        cli
        rts

; ------------------------------------------------------------
; 4  a SlopLoad tape's blocks checked
; ------------------------------------------------------------
ablock  ldx #<tx_b1
        ldy #>tx_b1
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
        jsr chktape
bdone   lda #4                  ; (tests stop here)
        jsr ptitle
        lda bkn
        bne bsum
        ldx #<tx_bnone
        ldy #>tx_bnone
        jsr print
        sec
        rts

; bsum  how many blocks, how many bad, which went missing: numbers passed
; over (from 0), or headers that didn't check if there were more of those;
; and the loader's own, if it wasn't heard
bsum    lda bmis+1
        bne @c
        lda bmis
        cmp hdrbad
        bcs @c
        lda hdrbad
        sta bmis
@c      lda bcor
        bne @p
        inc bmis
        bne @p
        inc bmis+1
@p
        ldx #<tx_bs1
        ldy #>tx_bs1
        jsr print
        lda bknt
        ldx bknt+1
        ldy #0
        jsr prw
        ldx #<tx_bs2
        ldy #>tx_bs2
        jsr print
        lda bbad
        ldx bbad+1
        ldy #0
        jsr prw
        ldx #<tx_bs3
        ldy #>tx_bs3
        jsr print
        lda bmis
        ldx bmis+1
        ldy #0
        jsr prw
        ldx #<tx_bs4
        ldy #>tx_bs4
        jsr print
        ldx #<tx_yes
        ldy #>tx_yes
        lda bkdone
        bne @e
        ldx #<tx_no
        ldy #>tx_no
@e      jsr print
        lda bbad                ; the verdict: nothing bad or missing, and
        ora bbad+1              ; its end read
        ora bmis
        ora bmis+1
        bne @bd
        lda bkdone
        beq @bd
        ldx #<tx_bgood
        ldy #>tx_bgood
        bne @v
@bd     ldx #<tx_bbad
        ldy #>tx_bbad
@v      jsr print
        ldx #<tx_bkeys
        ldy #>tx_bkeys
        jsr print
@k      jsr getin
        beq @k
        cmp #'1'
        beq blist
        clc
        rts

; blist  every block's line, 20 a page
blist   lda #0
        sta t7
@page   lda #4
        jsr ptitle
        ldx #<tx_bhead
        ldy #>tx_bhead
        jsr print
        lda #20
        sta t6
@l      ldx t7
        cpx bkn
        bcc @row
        jmp @end
@row    lda bkst,x
        and #4
        beq @blk
        ldx #<tx_bcore
        ldy #>tx_bcore
        jsr print
        jmp @st
@blk    lda bksq,x
        sta t0
        lda #0
        sta t1
        ldx #5
        jsr prfix
        lda #' '
        jsr chrout
        lda #'$'
        jsr chrout
        ldx t7
        lda bkah,x
        jsr bhex
        ldx t7
        lda bkal,x
        jsr bhex
        ldx t7                  ; its length: the pages rounded up, less one
        lda bkll,x              ; unless the low byte is 0
        sta t0
        lda bklh,x
        ldy t0
        beq @z
        sec
        sbc #1
@z      sta t1
        lda #0
        ldx #6
        jsr prfix
        ldx t7
        lda bkfl,x
        and #$40
        beq @2
        ldx #<tx_bpfx
        ldy #>tx_bpfx
        bne @c
@2      ldx #<tx_bdib
        ldy #>tx_bdib
@c      jsr print
@st     ldx t7
        lda bkst,x
        and #3
        cmp #1
        beq @ok
        ldx #<tx_bbd
        ldy #>tx_bbd
        bne @o
@ok     ldx #<tx_bok
        ldy #>tx_bok
@o      jsr print
        inc t7
        dec t6
        beq @full
        jmp @l
@full   lda t7
        cmp bkn
        bcs @end
        jsr anykey
        jmp @page
@end    sec
        rts

; the counts (made 0 as a check starts)
bcnt
bknt    word 0                  ; blocks ended
bbad    word 0                  ; ... bad
bmis    word 0                  ; numbers passed over
bexp    byte 0                  ; the next number expected
bcor    byte 0                  ; the loader's own block was heard
baln    byte 0                  ; an alignment section's program went before
bfst    byte 0                  ; a program's first block is still to come
bcntn   = 10

; bhex  a as two hexadecimal digits
bhex    pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr @d
        pla
        and #15
@d      cmp #10
        bcc @n
        adc #6
@n      adc #'0'
        jmp chrout

tx_b1   text "a slopload tape, rewound to its start:",13,"its blocks are read as the loader",13
        text "reads them.",13,0
tx_bnone text "no slopload block was heard.",13,0
tx_bs1  text "blocks read ",0
tx_bs2  text 13,"bad         ",0
tx_bs3  text 13,"missing     ",0
tx_bs4  text 13,"its end     ",0
tx_yes  text "read",13,13,0
tx_no   text "not read",13,13,0
tx_bgood text 5,"every block reads with the screen off.",30,13,13
        text "(this program's: later programs, and",13,"-levels files, on the tape aren't read)",13,0
tx_bbad text 5,"this tape will not load as it is.",30,13,0
tx_bkeys text 13,155,"1: every block  other keys: the menu",30,0
tx_bhead text 155,"block at    bytes coded    ",30,13,0
tx_bcore text "the loader's own (1024)   ",0
tx_bpfx text " prefix  ",0
tx_bdib text " 2 bits  ",0
tx_bok  text "ok",13,0
tx_bbd  text "bad",13,0
