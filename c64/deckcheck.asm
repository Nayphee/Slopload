; ------------------------------------------------------------
; deckcheck.asm  -  DECK-CHECK: which speed a deck can take, found on
; the C64 itself (a C128 in C64 mode, an Ultimate 64), with the
; datasette alone
;
; LOAD"DECK-CHECK",8 and RUN. A menu as SlopLoad 64's:
;   1 write   a test tape to a cassette: every pulse set SlopLoad 64
;             writes (19), 6,156 known pulses of each after a pilot
;             (tools/deckmodel.py's tape(), realtape.py's calibration
;             tape in its form); a minute and a half
;   2 read    that tape back, each pulse timed by this program's own
;             interrupt on the cassette's read line: for each set its
;             quantum as the pilot gives it, the worst pulse's margin,
;             pulses misread, wow and flutter; then the fastest speed of
;             SlopLoad 64's whose sets are all safe on this deck, with a
;             module and with the screen off (realtape.py's rule)
;   3 watch   any tape's pulses as they come: the commonest length of
;             each 128 and how the others lie about it, for setting a
;             head's screw against a tape another machine wrote (the test
;             tape says nothing of a head's alignment: a deck reads its
;             own tapes best wherever its head sits)
;   4 check   a SlopLoad tape's blocks, each read as the loader reads
;             it (its own interrupt, src/core.asm's, but nothing stored)
;             and its check byte tried: which are good, bad or missing
;   5 jitter  the module's edge jitter that speed is judged for (48)
; The numbers and the whole numbers they are worked out in are
; tools/deckmodel.py's: the tests compare the two.
;
; The cassette is this program's own, as the TAP writer's: its lines
; driven here, the KERNAL's tape code never used (any KERNAL will do),
; cirq in place of the KERNAL's interrupt so that PLAY held down at the
; menu doesn't start the motor.
;
; Reading (capon to capoff): the screen off (no bad lines), the KERNAL
; out ($01 = $15, the motor on), the interrupt's vector at $fffe, CIA 2's
; timer A running free from $ffff as the clock. hpilot (in the interrupt:
; a pilot pulse every 208 cycles leaves the foreground too little) looks
; for a pilot and its sync; then hdata only stamps each edge into a queue
; of 256 and the foreground works the known pulses' numbers out (stat),
; with short instructions: an edge waits for the instruction under way,
; 5 cycles at most.
;
; Memory: the program $0801 on, its buffers after it (bss); the tests'
; log of a section's pulses from $5f00 (dbglog). Zero page $02-$8f
; (BASIC's: it leaves through BASIC's warm start).
; ------------------------------------------------------------

; ---- KERNAL ----
chrout = $ffd2
getin = $ffe4
clrchn = $ffcc
stop = $ffe1
plot = $fff0

; ---- zero page ----
rbp = $04                       ; reader: the known pulses' pairs, this page (2)
dq = $0a                        ; how far off its place a pulse is, + 128
wc = $0b                        ; pulses left in the wow window
wix = $0c                       ; the window's number
wst = $0d                       ; the clock at the window's start (2)
mm = $0f                        ; the section's pulse set m
jj = $10                        ; its set (0-18)
fpeak = $11                     ; the queue's most
quiet = $12                     ; clock turns with no pulse
lastc = $13                     ; the last pulse's stamp seen, at a turn
ticks = $14                     ; clock turns (2)
mi = $16                        ; marker pulses got
t0 = $20                        ; scratch
t1 = $21
t2 = $22
t3 = $23
t4 = $24
t5 = $25
t6 = $26
t7 = $27
p1 = $28                        ; pointers (2 each)
p2 = $2a
p3 = $2c
wcnt = $40                      ; writer: pulses left in the step (2)
wcur = $42                      ; ... a run's half-pulse latch (2)
wmode = $44                     ; ... 0 a run, $ff the known classes (not begun), $40 (begun)
wsr = $45                       ; ... their byte, shifted
wdc = $46                       ; ... classes left in it
wtsel = $47                     ; ... the set's place in symlo/symhi
wbp = $48                       ; ... the next byte (2)
wstep = $4a
wnlo = $4b                      ; ... the next pulse's half
wnhi = $4c
porth = $4d                     ; $01, the write line high
portl = $4e                     ; ... and low
fwr = $50                       ; the queue: where the interrupt writes
frd = $51                       ; ... where the foreground reads
plo = $52                       ; the last edge's stamp (2)
phi = $53
clo = $54                       ; this edge's
chi = $55
pp = $56                        ; the pulse between them (2)
lo = $58                        ; a pilot pulse's bounds (2 each)
hi = $5a
slo = $5c                       ; a sync's
shi = $5e
an = $62                        ; pilot pulses the half block still takes
run = $63                       ; pilot pulses in a row (2)
newblk = $66                    ; a block is in (bcl)
swap1 = $67                     ; the next bounds are ready (shb): a pilot pulse's
swap2 = $68                     ; ... a sync's
rstf = $69                      ; a new run began
gotsync = $6b
syncrun = $6c                   ; the run at the sync (2)
shb = $6e                       ; the bounds to come: lo, hi, slo, shi (8)
ss = $76                        ; the pilot's last 1,024 pulses: S (3)
dev = $79                       ; a pulse less its place (2)
maxpos = $7b                    ; the worst ones, + 128: late (classes 0-2)
minneg = $7c                    ; ... early (classes 1-3)
mindev0 = $7d                   ; ... a class 0 early
maxdev3 = $7e                   ; ... a class 3 late
errs = $7f                      ; pulses misread (2)
sumsq = $81                     ; flutter: differences squared, summed (4)
wmax = $85                      ; wow: the fastest and slowest window (2 each)
wmin = $87
nwn = $89                       ; windows measured
ma = $17                        ; sums: one number, the quotient (4)
mb = $1b                        ; ... the other, the divisor (4)
mr = $33                        ; ... the product, the remainder (4)
sgn = $1f                       ; ... a sign

; ---- a set's results (20 bytes at rec0 + roff) ----
r_found = 0
r_s = 1                         ; S (3)
r_maxpos = 4
r_minneg = 5
r_mindev0 = 6
r_maxdev3 = 7
r_errs = 8                      ; (2)
r_sumsq = 10                    ; (4)
r_wmax = 14                     ; (2)
r_wmin = 16                     ; (2)
r_nwin = 18

*=$0801
        byte $0b,$08,$0a,$00,$9e,$32,$30,$36,$31,$00,$00,$00
*=$080d
        jmp main

; ---- for the tests: fixed places ----
dbglog  byte 0                  ; not 0: two sections' pulses kept from $5f00, from set dbglog - 1 on
dbgn    byte 0                  ; sections kept
jitter  byte defjit             ; line 5
; the block check's tables, here so that neither crosses a page (bsetm):
; timer b's value (11 - quanta) -> class, for pulse sets m = 2, 3, 4, and
; the speed vote (src/core.asm's cbase and pbase)
bcbase  byte 3,3,3,3,3,2,2,1,1,0,0,0,0,0
bpbase  byte 4,4,4,4,$fc,4,$fc,4,$fc,4,$fc,$fc,$fc,0
bctab4 = bcbase+2
bptab4 = bpbase+2

cpu     byte 0                  ; 0 C64, 1 C128, 2 SuperCPU, 3 Ultimate (machine.asm's numbers)

        incasm "dcgen.asm"      ; (tx_head, the tables: tools/deckgen.py)

; ------------------------------------------------------------
; print  the text at x/y (lo/hi) up to a 0
;   uses: a, y, p3
; ------------------------------------------------------------
print   stx p3
        sty p3+1
        ldy #0
@c      lda (p3),y
        beq @x
        jsr chrout
        iny
        bne @c
        inc p3+1
        bne @c
@x      rts

; ------------------------------------------------------------
; detect  the machine, as machdet.asm tells them apart: a 65816 with a
; SuperCPU's registers; an Ultimate's turbo registers; a C128's $d030
; (left at 1 MHz)
; ------------------------------------------------------------
detect  lda #0
        sta cpu
        lda #1                  ; a 65816 takes $3a as dec a
        byte $3a
        bne @n816
        lda $d0bc               ; ... and a SuperCPU has bit 7 clear here
        bmi @n816
        lda #2
        sta cpu
        rts
@n816   lda $d031
        cmp #$ff
        beq @n64
        lda #3
        sta cpu
        rts
@n64    lda $d030               ; a C128: bit 0 follows writes
        eor #1
        sta $d030
        cmp $d030
        bne @x
        lda #0
        sta $d030
        inc cpu
@x      rts

; ------------------------------------------------------------
; rdnum  a number of up to two digits typed (del takes one back, return
; ends it): a, c set if none was typed
;   uses: a, x, y, t0-t2
; ------------------------------------------------------------
rdnum   lda #0
        sta t2                  ; digits typed (getin leaves no register alone)
@k      jsr getin
        beq @k
        ldx t2
        cmp #13
        beq @e
        cmp #20
        bne @d
        txa
        beq @k
        lda #20
        jsr chrout
        dec t2
        bpl @k
@d      cmp #'0'
        bcc @k
        cmp #'9'+1
        bcs @k
        cpx #2
        bcs @k
        sta t0,x
        jsr chrout
        inc t2
        bne @k
@e      lda #13
        jsr chrout
        txa
        beq @none
        lda t0
        and #15
        dex
        beq @one
        asl a                   ; the first x 10, and the second
        sta t0
        asl a
        asl a
        adc t0
        sta t0
        lda t1
        and #15
        adc t0
@one    clc
        rts
@none   sec
        rts

; ------------------------------------------------------------
; main
; ------------------------------------------------------------
main    lda #<rtiv              ; restore: nothing (the nmi vector)
        sta $0318
        lda #>rtiv
        sta $0319
        lda #$80                ; c= and shift don't change the case
        sta $0291
        sei                     ; this program's interrupt (cirq; the
        lda #<cirq              ; KERNAL's again at the end: quit)
        sta $0314
        lda #>cirq
        sta $0315
        cli
        lda $01                 ; the motor off (a KERNAL's interrupt may
        ora #$20                ; have started it, PLAY down at READY)
        sta $01
        jsr look
        jsr detect              ; the machine
        lda cpu                 ; a SuperCPU: no way to the tape lines
        cmp #2
        bne @ok
        ldx #<tx_head
        ldy #>tx_head
        jsr print
        ldx #<tx_noscpu
        ldy #>tx_noscpu
        jsr print
        jmp leave
@ok     jsr mkseq
        jsr mksq
        jsr mksteps
        jsr clrres

; ------------------------------------------------------------
; menu  lines 1-5 by their numbers, q quits. An action returns c set
; when it said something: "press any key" first, then the menu again
; ------------------------------------------------------------
menu    ldx #$ff
        txs
        jsr clrchn
        jsr mdraw
@k      jsr getin
        beq @k
        cmp #'q'
        bne @n
        jsr look
        ldx #<tx_bye
        ldy #>tx_bye
        jsr print
        jmp leave
@n      cmp #'1'
        bcc @k
        cmp #'6'
        bcs @k
        and #15
        pha
        jsr ptitle
        pla
        asl a
        tax
        lda acts-2,x
        sta @j+1
        lda acts-1,x
        sta @j+2
@j      jsr @j                  ; (patched: the line's action)
        bcc menu
        jsr anykey
        jmp menu
acts    word awrite,aread,awatch,ablock,ajit

leave   lda #0                  ; c= and shift change the case again
        sta $0291
        lda #$37
        sta $01
        sei                     ; (RESTOR writes $0314/$0315 a byte at a time)
        jsr $ff8a               ; the KERNAL's vectors again (RESTORE: not
        jsr $e453               ; this program's rti), BASIC's own, and its
        jsr $e3bf               ; zero page: this program kept its numbers
        jsr $a644               ; where BASIC's pointers are. NEW, and
        cli                     ; BASIC's warm start
        jmp ($a002)
rtiv    rti

; cirq  the interrupt while this program runs: the KERNAL's clock (and the
; STOP key) and its keyboard, through the jump table; never the rest of
; the KERNAL's interrupt, whose tape motor code (where a KERNAL has it)
; would start the motor whenever PLAY is down
cirq    jsr $ffea
        jsr $ff9f
        lda $dc0d
        pla
        tay
        pla
        tax
        pla
        rti

; look  the screen cleared, its colours the tool's
look    lda #0
        sta $d020
        sta $d021
        lda #$15                ; (upper case and graphics)
        sta $d018
        lda #5
        sta 646
        lda #147
        jmp chrout

; ------------------------------------------------------------
; mdraw  the menu: the title (rows 0-1), lines 1-5 (rows 3-7), the keys
; ------------------------------------------------------------
mdraw   jsr look
        ldx #<tx_head
        ldy #>tx_head
        jsr print
        ldx #<tx_menu
        ldy #>tx_menu
        jsr print
        lda jitter
        ldx #0
        ldy #0
        jsr prw
        ldx #<tx_mkeys
        ldy #>tx_mkeys
        jmp print

; ptitle  the screen cleared, line a's name in a light blue bar on the top
; row, the cursor under it
ptitle  pha
        ldx #<tx_ttl
        ldy #>tx_ttl
        jsr print
        pla
        pha
        ora #'0'
        jsr chrout
        lda #' '
        jsr chrout
        pla
        tax
        lda lablo-1,x
        ldy labhi-1,x
        tax
        jsr print
@sp     sec                     ; the bar to column 38
        jsr plot
        cpy #39
        bcs @e
        lda #' '
        jsr chrout
        jmp @sp
@e      ldx #<tx_ttle
        ldy #>tx_ttle
        jmp print
lablo   byte <tt1,<tt2,<tt3,<tt4,<tt5
labhi   byte >tt1,>tt2,>tt3,>tt4,>tt5

; anykey  "press any key" under what was said; a key
anykey  sec                     ; (on a new line, unless at its start)
        jsr plot
        tya
        beq @p
        lda #13
        jsr chrout
@p      ldx #<tx_anyk
        ldy #>tx_anyk
        jsr print
@k      jsr getin
        beq @k
        rts

; ------------------------------------------------------------
; presspl  the text at x/y ("press play on tape"), then waits for the
; cassette's sense line
;   out:  c set if RUN/STOP was pressed instead
; ------------------------------------------------------------
presspl jsr print
        lda $00                 ; the write line and the motor outputs
        ora #$28
        sta $00
@pr     jsr stop
        beq @abort
        lda $01
        and #$10
        bne @pr
        clc
        rts
@abort  sec
        rts

; ------------------------------------------------------------
; 5  the module's jitter
; ------------------------------------------------------------
ajit    ldx #<q_jit
        ldy #>q_jit
        jsr print
        lda jitter
        ldx #0
        ldy #0
        jsr prw
        ldx #<tx_ask
        ldy #>tx_ask
        jsr print
        jsr rdnum
        bcs @x                  ; (nothing typed: as it was)
        cmp #65
        bcs @x
        sta jitter
@x      clc
        rts

; ------------------------------------------------------------
; 1  the test tape written
; ------------------------------------------------------------
awrite  ldx #<tx_w1
        ldy #>tx_w1
        jsr print
        ldx #<tx_precp
        ldy #>tx_precp
        jsr presspl
        bcs wstopd
        ldx #<tx_writing
        ldy #>tx_writing
        jsr print
        jsr wtest
        bcs wstopd
wdone   ldx #<tx_written        ; (tests stop here)
        ldy #>tx_written
        jsr print
        sec
        rts
wstopd  ldx #<tx_stopped
        ldy #>tx_stopped
        jsr print
        sec
        rts

; ------------------------------------------------------------
; keyup  the key that stopped it let go (none down for 3 ms), and out of
; the KERNAL's buffer: the next "press any key" would take it, and what
; was found so far went before it was seen. Interrupts off, the rows of
; the keyboard to look at chosen in $dc00 (all of them after it: $ff)
;   uses: a, x
; ------------------------------------------------------------
keyup   ldx #0
@u      lda $dc01
        cmp #$ff
        bne keyup
        dex
        bne @u
        stx $c6
        sta $dc00
        rts

; ------------------------------------------------------------
; scroff  the screen off, and a whole frame without it (no bad lines
; after); a C128 at 1 MHz
; ------------------------------------------------------------
scroff  lda cpu
        cmp #1
        bne @v
        lda #0
        sta $d030
@v      lda $d011
        and #$ef
        sta $d011
@w      bit $d011
        bpl @w
@w2     bit $d011
        bmi @w2
@w3     bit $d011
        bpl @w3
        rts

; ------------------------------------------------------------
; wtest  the test tape to the cassette: the steps of stcl.. in order
; (runs of one pulse length, and the known classes: the marker's 3 bytes
; and the 1,536 after it, four classes a byte), interrupts off, the
; screen off, the motor on. CIA 2's timer A times each half pulse; a
; pulse starts with the write line going high (where the read side times
; it).
;
; Each pulse: at its start the line goes high and the next pulse's half
; is found (the step's, or the next class's); at its middle the line
; goes low, that half goes into the latch (used from the next start on)
; and the step is counted down: the next step, or the next byte of
; classes. The shortest half is 104 cycles: the first part takes 60 of
; them at most, the second 75. A step of known classes takes its first
; byte in its first pulse's first half (the pulse before it is a sync,
; five times as long).
;   out:  c set if RUN/STOP stopped it
;   uses: everything
; ------------------------------------------------------------
wtest   lda $01                 ; the motor on, getting up to speed over
        and #$df                ; the frame the screen takes to go blank
        sta $01
        jsr scroff
        sei
        lda $01
        and #$df
        ora #$08
        sta porth
        and #$f7
        sta portl
        sta $01                 ; the line low
        lda #$7f
        sta $dd0d               ; no cia2 interrupts (nmis)
        sta $dc00               ; (RUN/STOP's row of the keyboard)
        lda #0
        sta $dd0e
        ldx #0                  ; the first step
        stx wstep
        jsr wldx
        jsr wgen                ; the first pulse
        sta $dd04
        stx $dd05
        jsr wbook
        lda $dd0d
        lda #$11                ; continuous, force load, start
        sta $dd0e
@loop
@w1     lda $dd0d               ; a pulse begins
        lsr a
        bcc @w1
        lda porth
        sta $01
        jsr wgen                ; the next pulse's half
        bcs @fin
        sta wnlo
        stx wnhi
@w2     lda $dd0d               ; its middle
        lsr a
        bcc @w2
        lda portl
        sta $01
        lda wnlo
        sta $dd04
        lda wnhi
        sta $dd05
        jsr wbook
        jmp @loop
@fin    php                     ; (z set: RUN/STOP)
@w3     lda $dd0d               ; the last pulse's middle
        lsr a
        bcc @w3
        lda portl
        sta $01
@w4     lda $dd0d               ; and its end
        lsr a
        bcc @w4
        lda porth
        sta $01
        lda #0
        sta $dd0e
        lda $dd0d
        lda $01                 ; the motor off
        ora #$20
        sta $01
        lda $d011
        ora #$10
        sta $d011
        jsr keyup
        plp
        cli
        beq @st
        clc
        rts
@st     sec
        rts

; wgen  the next pulse's half: a/x its latch, c clear; c set at the end
; (z clear) or on RUN/STOP (z set)
wgen    lda wmode
        bne @dib
        lda wcnt
        ora wcnt+1
        beq @end
        bit $dc01               ; RUN/STOP (its row is selected)
        bpl @stop
        lda wcur
        ldx wcur+1
        clc
        rts
@end    lda #1                  ; (z clear)
        sec
        rts
@stop   lda #0
        sec
        rts
@dib    bpl @go                 ; ($ff: its first byte now, in a sync's half)
        lda #<mkb
        sta wbp
        lda #>mkb
        sta wbp+1
        lda #$40
        sta wmode
        jsr wfetch
@go     lda #0
        asl wsr
        rol a
        asl wsr
        rol a
        ora wtsel
        tay
        dec wdc
        lda symlo,y
        ldx symhi,y
        clc
        rts

; wbook  a pulse taken: the step counted down; at its end the next step,
; else the next byte of classes when this one is used up
wbook   lda wcnt
        bne @d
        dec wcnt+1
@d      dec wcnt
        bne wbmore
        lda wcnt+1
        bne wbmore
        ldx wstep
        inx
        stx wstep
wldx    lda stcl,x
        sta wcnt
        lda stch,x
        sta wcnt+1
        lda stll,x
        sta wcur
        sta wtsel
        lda stlh,x
        sta wcur+1
        cmp #$ff
        beq @dib
        lda #0
@dib    sta wmode
        rts
wbmore  lda wmode
        beq wbx
        lda wdc
        bne wbx
wfetch  ldy #0
        lda (wbp),y
        sta wsr
        lda #4
        sta wdc
        inc wbp
        bne wbx
        inc wbp+1
wbx     rts

; ------------------------------------------------------------
; mkseq  the known classes after the marker: a 16-bit shift register
; (seed lfseed, taps lftaps * 256), two steps a class, four classes a
; byte, the first in bits 7-6; the marker's bytes before them
; mksq   the squares of 0-255 (sql, sqh)
; ------------------------------------------------------------
mkseq   ldx #2
@m      lda mkbytes,x
        sta mkb,x
        dex
        bpl @m
        lda #<seq
        sta p1
        lda #>seq
        sta p1+1
        lda #<lfseed
        sta t0
        lda #>lfseed
        sta t1
        lda #<nseq
        sta t2
        lda #>nseq
        sta t3
@by     ldx #8
@bit    lsr t1
        ror t0
        php
        bcc @n
        lda t1
        eor #lftaps
        sta t1
@n      plp
        rol t4
        dex
        bne @bit
        ldy #0
        lda t4
        sta (p1),y
        inc p1
        bne @c
        inc p1+1
@c      lda t2
        bne @d
        dec t3
@d      dec t2
        lda t2
        ora t3
        bne @by
        lda #<mkb               ; the same, a pulse a byte: the class before
        sta p1                  ; x 4 + its class (seqk, the reader's)
        lda #>mkb
        sta p1+1
        lda #<seqk
        sta p2
        lda #>seqk
        sta p2+1
        lda #<nwant
        sta t2
        lda #>nwant
        sta t3
        lda #3                  ; the class before (the sync's, first)
        sta t0
        lda #0
        sta t5                  ; classes left in the byte
@k      lda t5
        bne @k1
        ldy #0
        lda (p1),y
        sta t4
        inc p1
        bne @k0
        inc p1+1
@k0     lda #4
        sta t5
@k1     dec t5
        lda t0
        asl t4
        rol a
        asl t4
        rol a
        and #15
        ldy #0
        sta (p2),y
        and #3
        sta t0
        inc p2
        bne @k2
        inc p2+1
@k2     lda t2
        bne @k3
        dec t3
@k3     dec t2
        lda t2
        ora t3
        bne @k
        rts

mksq    ldx #0                  ; n squared = the sum of the first n odd numbers
        stx t0
        stx t1                  ; t0/t1 the square so far
        stx t2                  ; t2/t3 the next odd number
        stx t3
        inc t2
@s      lda t0
        sta sql,x
        lda t1
        sta sqh,x
        clc
        lda t0
        adc t2
        sta t0
        lda t1
        adc t3
        sta t1
        clc
        lda t2
        adc #2
        sta t2
        bcc @n
        inc t3
@n      inx
        bne @s
        rts

; ------------------------------------------------------------
; mksteps  the writer's steps (stcl/stch pulses; stll/stlh a run's half-
; pulse latch, or $ff and the set's place in symlo/symhi for the known
; classes): the leader, then for each set its pilot (2,000 pulses and 16
; more a set), sync, known classes, trailer and the two long pulses; the
; end's pilot; a 0. And each set's four pulses as half-pulse latches:
; (m + 2k) x h / 2 - 1 (symlo/symhi)
;   uses: a, x, y, t0-t7
; ------------------------------------------------------------
mksteps ldx #0
        lda #<nlead             ; the leader: 256 cycles a pulse
        ldy #>nlead
        jsr @ld
        lda #<npilot
        sta t4                  ; t4/t5 the pilot's pulses
        lda #>npilot
        sta t5
        lda #0
        sta t6                  ; t6 the set
@set    ldy t6
        lda seth,y
        asl a                   ; 2h - 1: the pilot's and the trailer's half
        sec
        sbc #1
        sta t0
        lda #0
        sta t1
        lda t4
        ldy t5
        jsr @put                ; the pilot
        ldy t6                  ; 5h - 1: the sync's
        lda seth,y
        sta t2
        lda #0
        sta t3
        asl t2
        rol t3
        asl t2
        rol t3                  ; 4h
        clc
        lda t2
        adc seth,y
        sta t0
        lda t3
        adc #0
        sta t1
        jsr @dec
        lda #1
        ldy #0
        jsr @put
        lda t6                  ; the known classes: the set's place x 4
        asl a
        asl a
        sta t0
        lda #$ff
        sta t1
        lda #<nwant
        ldy #>nwant
        jsr @put
        ldy t6                  ; the trailer
        lda seth,y
        asl a
        sec
        sbc #1
        sta t0
        lda #0
        sta t1
        lda #<ntrail
        ldy #>ntrail
        jsr @put
        asl t2                  ; 8h - 1: the two long pulses'
        rol t3
        lda t2
        sta t0
        lda t3
        sta t1
        jsr @dec
        lda #2
        ldy #0
        jsr @put
        clc                     ; the next set's pilot: 16 pulses more
        lda t4
        adc #16
        sta t4
        bcc @n
        inc t5
@n      inc t6
        lda t6
        cmp #nsets
        beq @sets
        jmp @set
@sets   lda #<nend
        ldy #>nend
        jsr @ld
        lda #0
        tay
        jsr @put
        ldx #0                  ; each set's four pulses
        ldy #0
@sy     lda seth,y
        lsr a
        sta t2                  ; h / 2
        lda #0
        sta t0
        sta t1
        lda setm,y
        sta t3
@m      clc                     ; m x h / 2
        lda t0
        adc t2
        sta t0
        bcc @m1
        inc t1
@m1     dec t3
        bne @m
        lda #4
        sta t3
@k      sec                     ; less 1; then h more for each class
        lda t0
        sbc #1
        sta symlo,x
        lda t1
        sbc #0
        sta symhi,x
        clc
        lda t0
        adc seth,y
        sta t0
        bcc @k1
        inc t1
@k1     inx
        dec t3
        bne @k
        iny
        cpy #nsets
        bne @sy
        rts
@ld     pha                     ; a run of 256-cycle pulses: a/y of them
        lda #127
        sta t0
        lda #0
        sta t1
        pla
@put    sta stcl,x              ; a step: a/y pulses, t0/t1 its latch
        tya
        sta stch,x
        lda t0
        sta stll,x
        lda t1
        sta stlh,x
        inx
        rts
@dec    lda t0                  ; t0/t1 less 1
        bne @d1
        dec t1
@d1     dec t0
        rts

; clrres  no set read
clrres  ldx #0
        txa
@c      sta rec0,x
        sta rec0+256,x
        inx
        bne @c
        rts

        incasm "dcread.asm"     ; 2: the tape read
        incasm "dcshow.asm"     ; ... and what it says
        incasm "dcwatch.asm"    ; 3: a tape's pulses watched
        incasm "dcblock.asm"    ; 4: a SlopLoad tape's blocks

; ---- texts ----
tt1     text "write the test tape",0
tt2     text "read the test tape",0
tt3     text "watch a tape's pulses",0
tt4     text "check a slopload tape",0
tt5     text "a module's jitter",0
tx_menu text 13,13,30,"1 write     ",5,"a test tape",13
        text 30,"2 read      ",5,"it back: this deck's speed",13
        text 30,"3 watch     ",5,"any tape's pulses, live",13
        text 30,"4 check     ",5,"a slopload tape's blocks",13
        text 30,"5 jitter    ",5,0
tx_mkeys text 13,13,155,"1-5: choose  q: quit",30,0
tx_ttl  text 147,154,18," ",0   ; cleared; light blue, reverse
tx_ttle text 146,30,13,0        ; (off, green, the next row)
tx_anyk text 155,"press any key",30,0
tx_ask  text "]? ",0
tx_bye  text "bye.",13,0
tx_noscpu text 13,13,"a supercpu can't reach the cassette",13,"port.",13,0
q_jit   text "the module's edge jitter: 48 for most,",13,"56 or 64 for a picture with one or",13
        text "two loading sprites",13,13,"jitter 0-64 [",0
tx_w1   text "a cassette you can write over, wound",13,"past its clear leader. the test tape",13
        text "takes a minute and a half.",13,0
tx_precp text 13,"press record and play on tape",13,0
tx_pplay text 13,"press play on tape",13,0
tx_writing text "writing...",13,0
tx_written text "written. rewind it: 2 reads it.",13,0
tx_stopped text "stopped.",13,0

; ---- buffers ----
        byte 0
bss = (* + 255) / 256 * 256
sql = bss                       ; squares, low and high
sqh = sql + 256
fifol = sqh + 256               ; the queue of edges' stamps
fifoh = fifol + 256
rec0 = fifoh + 256              ; the sets' results (19 x 20: 2 pages)
mkb = rec0 + 512                ; the marker's bytes (3), then
seq = mkb + 3                   ; the known classes (1,536 bytes)
seqk = seq + 1536               ; the known pulses' pairs (6,156 bytes)
stcl = seqk + nwant             ; the writer's steps (100 each: mksteps)
stch = stcl + 100
stll = stch + 100
stlh = stll + 100
symlo = stlh + 100              ; each set's four pulses as half-pulse latches
symhi = symlo + 80
whist = symhi + 80              ; the watched pulses' lengths, 8 cycles a bin
wcols = whist + 256             ; ... and the picture's columns (39)
bkst = wcols + 40               ; a checked tape's blocks (bkmax each): 1 good, 2
bkal = bkst + bkmax             ; bad, + 4 the loader's own; address, length
bkah = bkal + bkmax             ; (as its header has it), flags, number
bkll = bkah + bkmax
bklh = bkll + bkmax
bkfl = bklh + bkmax
bksq = bkfl + bkmax
bssend = bksq + bkmax
