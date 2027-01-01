; ------------------------------------------------------------
; tapreader.asm  -  the SlopLoad TAP reader: a cassette to a .tap file
; on disk, on a C64 (or a C128 in C64 mode, an Ultimate 64) with an REU
; of 512 KB or more. The TAP writer's other half (c64/tapwriter.asm).
;
; LOAD"TAPREADER",8 and RUN. PRESS PLAY ON TAPE: every pulse the
; cassette's read line gives is timed (CIA 2's timer A, running free, is
; the clock; the screen is off, nothing interrupts) and put into the REU
; as a .tap's bytes, until the deck is stopped (its button comes up: at
; a tape's end by itself on most decks) or RUN/STOP is held. Then it
; says what it has, asks for a drive and a name ("$" there: the drive's
; directory, "@" its status and commands) and writes the .tap: the
; header of a version 1 file, then the REU's bytes. The disk can't keep
; up with a tape (a pulse every few hundred cycles), which is what the
; REU is for; a tape of a few minutes is more than a 1541's disk holds
; (a 1581, a CMD drive or an SD2IEC takes it).
;
; A pulse is a byte, its cycles / 8 to the nearest (1 to 255); one of
; 2,044 cycles or more is a 0 and three bytes with the exact count (a
; pause). The time before the first edge isn't kept, nor the part pulse
; when the deck stops. The cycles are the machine's own clock's: a tape
; read on an NTSC C64 has NTSC's counts.
;
; The loop: the cassette's flag polled every 11 cycles and the clock
; read at once, before anything else (so an edge is timed to 11 cycles,
; a pulse to that either side); then the clock's turns from its own flag
; (a pause may be many: one flagged with the clock near its top came
; before the reading, one with it near 0 just after and is the next
; pulse's); the byte from two tables (cycles / 8 is the low byte's part
; and the high byte's x 32). About 145 cycles a pulse: enough for the
; shortest pulse a SlopLoad tape has (168).
;
; Memory: the program $0801 on, its tables and the page buffer after
; it; zero page $02-$4f (BASIC's: it leaves through BASIC's warm start).
; ------------------------------------------------------------

; ---- KERNAL ----
chrout = $ffd2
chrin = $ffcf
getin = $ffe4
setlfs = $ffba
setnam = $ffbd
open = $ffc0
close = $ffc3
chkin = $ffc6
chkout = $ffc9
clrchn = $ffcc
readst = $ffb7
stop = $ffe1

; ---- zero page ----
t0 = $20                        ; scratch
t1 = $21
t2 = $22
t3 = $23
t4 = $24
t5 = $25
t6 = $26
t7 = $27
p1 = $28
p2 = $2a
p3 = $2c
n24 = $2e                       ; numbers to print (3)
cnt = $44                       ; wfile.asm's count (2)
xp = $46                        ; SuperRAM pointer (machine.asm's test) (3)
pl = $32                        ; the edge before: the clock then (2)
ph = $33
nl = $34                        ; this edge's (2)
nh = $35
c0 = $36                        ; the pulse's cycles (3)
c1 = $37
c2 = $38
wraps = $39                     ; the clock's turns since the edge before
tn = $3a                        ; the .tap's bytes so far: the REU's from 0 (3)
rbyte = $3d                     ; the byte put into the REU
dlong = $3e                     ; summing: bytes of a long count to come
dlc = $3f                       ; ... and the count (3)
full = $42                      ; 1: the REU filled; $80: RUN/STOP held
lastb = $43                     ; writing into the REU's last bank
pend = $49                      ; the clock turned just after the edge: the next pulse's turn

reumax = 255                    ; REU banks sized (to 16 MB)
minbanks = 8                    ; 512 KB at least

*=$0801
        byte $0b,$08,$0a,$00,$9e,$32,$30,$36,$31,$00,$00,$00
*=$080d
        jmp main

        incasm "io.asm"
prch = chrout                   ; (print's character: no words packed here)
        incasm "disk.asm"
        incasm "machine.asm"
        incasm "machdet.asm"    ; (the machine found: once, at the start)
        incasm "wfile.asm"
wold    text ".tap"             ; (wfile.asm's wname isn't used: the name is asked)
wnew    byte 4,$2e,$54,$41,$50

; ---- io.asm's variables ----
inlen   byte 0
inbuf   byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
dsbuf   byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
prgdev  byte 8                  ; the .tap's drive
prglen  byte 0
prgname byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
eof     byte 0

; ---- the tape in the REU ----
dur     byte 0,0,0,0            ; its cycles
npul    byte 0,0,0              ; its pulses
hdr     byte $43,$36,$34,$2d,$54,$41,$50,$45,$2d,$52,$41,$57,1,0,0,0   ; "C64-TAPE-RAW", version 1
hsize   byte 0,0,0,0            ; ... and its bytes
        byte $30,$30            ; (pulses more: writing a tape of a disk image's size)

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
        lda #0
        sta $d020
        sta $d021
        lda #$15                ; (upper case and graphics)
        sta $d018
        lda #5
        sta 646
        lda #147
        jsr chrout
        jsr detect              ; the machine, the REU
        ldx #<tx_head
        ldy #>tx_head
        jsr print
        lda #13
        jsr chrout
        jsr chrout
        lda cpu                 ; a SuperCPU: no way to the tape lines
        cmp #2
        bne @r
        ldx #<tx_noscpu
        ldy #>tx_noscpu
        jmp quit
@r      lda reubanks            ; an REU of 512 KB at least
        cmp #minbanks
        bcs @ok
        ldx #<tx_noreu
        ldy #>tx_noreu
        jmp quit
@ok     ldx #0                  ; the byte's two tables: (low + 4) / 8,
@t      txa                     ; and high x 32
        clc
        adc #4
        ror a                   ; (9 bits: the carry in)
        lsr a
        lsr a
        sta tablo,x
        inx
        bne @t
again   ldx #$ff
        txs
        jsr clrchn
        lda #3
        jsr close
        jsr cmdclose
        jsr presspl
        bcs asknext
        ldx #<tx_reading
        ldy #>tx_reading
        jsr print
        jsr capture
        jsr sums                ; (tests stop here: the tape is in the REU)
captd   lda npul
        ora npul+1
        ora npul+2
        bne @some
        ldx #<tx_none
        ldy #>tx_none
        jsr print
        jmp asknext
@some   lda full
        cmp #1
        bne @nf
        ldx #<tx_full
        ldy #>tx_full
        jsr print
@nf     jsr sayit
save    jsr ask                 ; the drive, the name; written
asknext ldx #<tx_next
        ldy #>tx_next
        jsr print
@g      jsr getin
        beq @g
        cmp #13
        bne @q
        lda npul                ; (again: only with a tape in the REU)
        ora npul+1
        ora npul+2
        bne save
        beq again
@q      cmp #'q'
        bne again
        ldx #<tx_bye
        ldy #>tx_bye
quit    jsr print
        lda #0                  ; c= and shift change the case again
        sta $0291
        lda #$37
        sta $01
        sei                     ; (RESTOR writes $0314/$0315 a byte at a time)
        jsr $ff8a               ; the KERNAL's vectors again, BASIC's own,
        jsr $e453               ; and its zero page: this program kept its
        jsr $e3bf               ; pointers where BASIC's are. NEW, and
        jsr $a644               ; BASIC's warm start
        cli
        jmp ($a002)
rtiv    rti

; ------------------------------------------------------------
; capture  the cassette's pulses into the REU from 0, as a .tap's bytes,
; until the deck's button is up, RUN/STOP is down or the REU is full
;   out:  tn the bytes, full 1 if the REU filled
; ------------------------------------------------------------
capture sei
        lda #0
        sta tn
        sta tn+1
        sta tn+2
        sta full
        sta wraps
        sta pend
        sta lastb
        sta $df04               ; the REU: a byte at a time from rbyte, its
        sta $df05               ; own address going up from 0
        sta $df06
        sta $df08
        sta $df09
        sta $df03
        lda #<rbyte
        sta $df02
        lda #1
        sta $df07
        lda #$80
        sta $df0a
        lda $d011               ; the screen off: no bad lines
        and #$ef
        sta $d011
        lda #$7f
        sta $dc0d               ; nothing interrupts
        sta $dd0d
        sta $dc00               ; (RUN/STOP's row)
        lda $dc0d
        lda $dd0d
        lda #$ff
        sta $dd04
        sta $dd05
        lda #$11
        sta $dd0e               ; the clock
        lda $01                 ; the motor on
        and #$df
        sta $01
        lda #$10
        ldx #0
@f      bit $dc0d               ; the first edge: where the tape starts
        bne @f1
        dex
        bne @f
        jsr idle
        bcc @f
        jmp capend
@f1     ldy $dd05
        ldx $dd04
        cpy $dd05
        beq @f2
        cpx #$80                ; (as the loop's @fix)
        bcc @f2
        dey
@f2     stx pl
        sty ph
        lda $dd0d               ; (turned as this edge was read? just after it,
        and #1                  ; the clock near 0: the first pulse's turn)
        cpy #$80
        bcc @f3
        lda #0
@f3     sta wraps
caploop lda #$10
        ldx #0
@p      bit $dc0d               ; the cassette's flag: an edge
        bne @edge
        dex
        bne @p
        jsr idle
        bcc @p
        jmp capend
@edge   ldy $dd05               ; the clock now, at once
        ldx $dd04
        cpy $dd05
        bne @fix
@fx     lda $dd0d               ; did it turn since the last look?
        lsr a
        bcs @turn
@go     stx nl
        sty nh
        sec                     ; the pulse: the clock then less the clock
        lda pl                  ; now, and a turn for each time it went
        sbc nl                  ; round (one turn and a borrow: none)
        sta c0
        tax
        lda ph
        sbc nh
        tay
        lda wraps
        sbc #0
        bne @long3
        lda pend                ; (a turn just after this edge: the next's)
        bne @pn
        sta wraps               ; (a = 0)
@pd     cpy #8
        bcs @long
        lda tablo,x             ; cycles / 8, to the nearest
        adc tab32,y
        bcs @long               ; (2,044 or more)
        bne @put
        lda #1
@put    sta rbyte
        lda #$90
        sta $df01
        lda nl
        sta pl
        lda nh
        sta ph
        inc tn
        bne caploop
        jmp @page
@fix    cpx #$80                ; the high byte went down between its two
        bcc @fx                 ; readings. The low byte read small: before
        dey                     ; that, the high byte as first read; large:
        bcs @fx                 ; after it, the high byte one down
@turn   cpy #$80                ; a turn: before the reading (the clock is
        bcs @t1                 ; near its top: this pulse's), or just
        lda #1                  ; after it (near 0: the next pulse's)
        sta pend
        bne @go
@t1     inc wraps
        bne @go
        dec wraps
        bne @go
@pn     sta wraps               ; (the next pulse starts with that turn)
        lda #0
        sta pend
        clc
        bcc @pd
@long3  ldx pend                ; over a turn: one just after this edge is the
        stx wraps               ; next pulse's
        ldx #0
        stx pend
        beq @lng
@long   lda #0                  ; a pause: a 0 and its three bytes (wraps is the
@lng    sta c2                  ; next pulse's already: @pn's, or 0)
        sty c1
        lda #0
        jsr put1
        lda c0
        jsr put1
        lda c1
        jsr put1
        lda c2
        jsr put1
        lda nl
        sta pl
        lda nh
        sta ph
        lda full
        bne capend
        jmp caploop

@page   inc tn+1                ; a page on: the key looked at (between edges
        beq @bank               ; the idle look sees it, but a tape's pulses
        lda $dc01               ; leave that no turn)
        bpl @key
        lda lastb
        bne @look
        jmp caploop
@look   ldx tn+2                ; the REU's room looked at, a page after a
        inx                     ; bank's start (at the start itself there is
        cpx reubanks            ; no time: 168 cycles a pulse) and at every
        bcs @last               ; page of its last bank
        lda #0
        sta lastb
        jmp caploop
@last   lda tn+1                ; (its last page is left: a pause is 4 bytes)
        cmp #$ff
        bcs @fullx
        jmp caploop
@bank   inc tn+2
        inc $d020               ; (every 64 KB: the border's colour on)
        lda #1
        sta lastb
        jmp caploop
@fullx  lda #1
        sta full
        jmp capend
@key    lda #$80
        sta full
        jmp capend

capend  lda $01                 ; the motor off
        ora #$20
        sta $01
        lda #0
        sta $dd0e
        sta $df0a
        lda $dd0d
        lda $d011               ; the screen on
        ora #$10
        sta $d011
        lda #$ff
        sta $dc00
        lda #$81                ; the KERNAL's timer again (cirq)
        sta $dc0d
        cli
        rts

; idle  between edges, every 256 looks (3 ms): the clock's turns counted
; (255 at the most), the deck's button and RUN/STOP looked at
;   out:  c set to stop; a = $10, x = 0
idle    lda $dd0d
        lsr a
        bcc @k
        inc wraps
        bne @k
        dec wraps
@k      lda $01
        and #$10
        bne @stop               ; the button is up
        lda $dc01
        bpl @stop               ; RUN/STOP
        lda #$10
        ldx #0
        clc
        rts
@stop   sec
        rts

; put1  a into the REU: tn one on; the REU's room looked at
put1    sta rbyte
        lda #$90
        sta $df01
        inc tn
        bne @x
        jmp tnhi
@x      rts

; tnhi  tn's low byte went round: the rest; c set with less than a page
; of the REU left (full 1) or RUN/STOP held (full $80: between edges
; the idle look sees the key, but a tape's pulses leave it no turn)
tnhi    inc tn+1
        bne @r
        inc tn+2
        inc $d020               ; (every 64 KB: the border's colour on)
@r      lda $dc01
        bpl @stop
        ldx tn+2
        inx
        cpx reubanks
        bcc @ok
        lda #1                  ; (the last bank: the loop looks every page)
        sta lastb
        lda tn+1
        cmp #$ff
        bcc @ok
        lda #1
        sta full
        sec
        rts
@stop   lda #$80
        sta full
        sec
        rts
@ok     clc
        rts
tab32   byte 0,32,64,96,128,160,192,224

; ------------------------------------------------------------
; sums  the REU's tn bytes read back a page at a time: npul the pulses,
; dur their cycles
; fetchpg  the REU's page at t4/t5 (bytes 1 and 2 of its address) to buf
; ------------------------------------------------------------
sums    lda #0
        ldx #6
@z      sta dur,x
        dex
        bpl @z
        sta dlong
        sta t4
        sta t5
        lda #0
        sta $d020
@pg     lda t5                  ; pages 0 to tn's
        cmp tn+2
        bcc @do
        lda t4
        cmp tn+1
        bcc @do
        bne @x
        lda tn                  ; (the last: tn's low byte of it)
        beq @x
@do     jsr fetchpg
        ldy #0
@b      lda t5                  ; (in the last page: to tn's low byte)
        cmp tn+2
        bne @in
        lda t4
        cmp tn+1
        bne @in
        cpy tn
        beq @x
@in     lda buf,y
        ldx dlong
        bne @more
        cmp #0
        bne @one
        lda #3                  ; a 0: three bytes of count follow
        sta dlong
        bne @nx
@one    sta t0                  ; a pulse of 8 x a
        lda #0
        asl t0
        rol a
        asl t0
        rol a
        asl t0
        rol a
        tax
        lda t0
        jsr adddur
        jsr @np
        jmp @nx
@more   sta dlc-1,x             ; (3, 2, 1: stored high byte first... low last)
        dec dlong
        bne @nx
        lda dlc+2               ; the count's bytes came low first
        ldx dlc+1
        jsr adddur
        lda dlc
        clc
        adc dur+2
        sta dur+2
        bcc @c
        inc dur+3
@c      jsr @np
@nx     iny
        bne @b
        inc t4
        bne @pg
        inc t5
        bne @pg
@x      rts
@np     inc npul
        bne @n1
        inc npul+1
        bne @n1
        inc npul+2
@n1     rts

fetchpg lda #<buf
        sta $df02
        lda #>buf
        sta $df03
        lda #0
        sta $df04
        sta $df07
        sta $df09
        sta $df0a
        lda t4
        sta $df05
        lda t5
        sta $df06
        lda #1                  ; (256)
        sta $df08
        lda #$91
        sta $df01
        rts

; adddur  a/x to dur
adddur  clc
        adc dur
        sta dur
        txa
        adc dur+1
        sta dur+1
        bcc @x
        inc dur+2
        bne @x
        inc dur+3
@x      rts

; sayit  "nnnn kb, mm:ss of tape"
sayit   lda tn+1                ; KB: tn / 1024, rounded up
        clc
        adc #3
        sta t0
        lda tn+2
        adc #0
        lsr a
        ror t0
        lsr a
        ror t0
        tax
        lda t0
        jsr prdec16
        ldx #<tx_kb
        ldy #>tx_kb
        jsr print
        jsr secs                ; seconds
        lda t0                  ; minutes: / 60
        sta t2
        lda t1
        sta t3
        lda #0
        sta t4                  ; minutes
@m      lda t2
        sec
        sbc #60
        tax
        lda t3
        sbc #0
        bcc @mx
        sta t3
        stx t2
        inc t4
        bne @m
@mx     lda t4
        ldx #0
        jsr prdec16
        lda #':'
        jsr chrout
        lda t2
        cmp #10
        bcs @s
        lda #'0'
        jsr chrout
        lda t2
@s      ldx #0
        jsr prdec16
        ldx #<tx_long
        ldy #>tx_long
        jmp print

; secs  t0/t1: dur in this machine's seconds, rounded down: / 985248, on
; NTSC / 1022727 (dur / 16 by 61578 or 63920)
secs    ldx #<61578
        ldy #>61578
        lda isntsc
        beq @pal
        ldx #<63920
        ldy #>63920
@pal    stx p2
        sty p2+1
        lda dur                 ; n = dur / 16 (28 bits)
        sta t4
        lda dur+1
        sta t5
        lda dur+2
        sta t6
        lda dur+3
        sta t7
        ldx #4
@sh     lsr t7
        ror t6
        ror t5
        ror t4
        dex
        bne @sh
        lda #0                  ; t0/t1 = n / p2 (shift-subtract)
        sta t0
        sta t1
        sta t2                  ; remainder (3 bytes)
        sta t3
        sta n24
        ldx #32
@d      asl t4
        rol t5
        rol t6
        rol t7
        rol t2
        rol t3
        rol n24
        lda t2
        sec
        sbc p2
        sta p1
        lda t3
        sbc p2+1
        sta p1+1
        lda n24
        sbc #0
        bcc @no
        sta n24
        lda p1
        sta t2
        lda p1+1
        sta t3
@no     rol t0
        rol t1
        dex
        bne @d
        rts

; ------------------------------------------------------------
; ask  the .tap's drive and name; the file written (said)
; ------------------------------------------------------------
ask     lda prgdev
        ldx #<q_drive
        ldy #>q_drive
        jsr asknum
        bcs ask
        cmp #8
        bcc ask
        cmp #31
        bcs ask
        sta prgdev
        sta ddev                ; ($ and @: disk.asm, on this drive)
        ldx #<tx_dkeys
        ldy #>tx_dkeys
        jsr print
@name   ldx #<q_file
        ldy #>q_file
        jsr print
        lda #12                 ; (".tap" goes after it)
        jsr readline
        lda inlen
        beq @name
        lda inbuf
        cmp #'$'                ; its directory
        bne @at
        jsr dirshow
        jmp @name
@at     cmp #'@'                ; its status and commands
        bne @nm
        lda inlen
        cmp #1
        bne @nm
        jsr dcmd
        jmp @name
@nm     ldx #0                  ; the name, and .tap after it unless it
@c      lda inbuf,x             ; ends so
        sta outname,x
        inx
        cpx inlen
        bcc @c
        cpx #5
        bcc @add
        ldy #3
@e      dex
        lda outname,x
        cmp wnew+1,y
        bne @add0
        dey
        bpl @e
        ldx inlen
        bne @len
@add0   ldx inlen
@add    ldy #0
@a      lda wnew+1,y
        sta outname,x
        inx
        iny
        cpy #4
        bcc @a
@len    stx outlen
        jsr nmchk               ; (a name the drive would take for more: again)
        bcs @name
        jsr wcreate
        bcc @wr
        rts
@wr
        ldx #<tx_writing
        ldy #>tx_writing
        jsr print
        lda tn                  ; the header: its bytes
        sta hsize
        lda tn+1
        sta hsize+1
        lda tn+2
        sta hsize+2
        lda #20                 ; (a tape of a disk image's size: a short
        sta t4                  ; pulse more after it)
@sz     jsr dsized
        bcc @hd
        inc t4
        inc hsize
        bne @sz
        inc hsize+1
        bne @sz
        inc hsize+2
        jmp @sz
@hd     ldx #3
        jsr chkout
        ldx #0
@h      lda hdr,x
        jsr chrout
        inx
        cpx t4
        bcc @h
        lda #0                  ; the REU's pages
        sta t4
        sta t5
@pg     lda t5
        cmp tn+2
        bcc @full
        lda t4
        cmp tn+1
        bcc @full
        bne @done
        lda tn                  ; the last, part of a page
        beq @done
        sta cnt
        ldy #0
        beq @w
@full   lda #0
        sta cnt
        ldy #1
@w      sty t6
        jsr clrchn              ; (the REU's registers aren't the drive's
        jsr fetchpg             ; business, but the KERNAL's out: no)
        ldx #3
        jsr chkout
        ldy t6
        lda #<buf
        ldx #>buf
        jsr wrblk
        jsr readst
        bne @done
        lda t6                  ; (part of a page: the last)
        beq @done
        inc t4
        bne @pg
        inc t5
        bne @pg
@done   jsr wclose
        bcs @x
        lda #13
        jsr chrout
@x      rts

; dsized  could the file (hsize and the header's 20) be a disk image, by
; its length? VICE takes any file for one that 256 divides, or 257 (a
; sector, and its byte of error info), and a .tap of that length for a
; disk (tools/taplib.py, disk_sized)
;   out:  c set if so
;   uses: a, x, t0, t1
dsized  lda hsize
        clc
        adc #20
        sta t0
        lda hsize+1
        adc #0
        sta t1
        lda hsize+2
        adc #0
        ldx t0
        beq @y                  ; the low byte 0: 256 divides it
        clc                     ; 257: the low byte and the high one come
        adc t0                  ; to the middle one, or 257 more
        eor #$ff
        adc t1
        cmp #$ff
        beq @y
        clc
        rts
@y      sec
        rts

; asknum  the question at x/y, its default a in brackets: a number in a,
; c set if not one (the default on an empty line)
asknum  sta t5
        jsr print
        lda t5
        ldx #0
        jsr prdec16
        ldx #<tx_ask
        ldy #>tx_ask
        jsr print
        lda #3
        jsr readline
        jsr innum
        bcc @x
        bne @x
        lda t5
        clc
@x      rts

; ------------------------------------------------------------
; presspl  "press play on tape": waits for the cassette's sense line
; (the cassette is this program's own: its lines read here, the KERNAL's
; tape code never used: see cirq)
;   out:  c set if RUN/STOP was pressed instead
; ------------------------------------------------------------
presspl ldx #<tx_press
        ldy #>tx_press
        jsr print
        lda $00                 ; the motor's output
        ora #$20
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

; cirq  the interrupt while this program runs: the KERNAL's clock (and the
; STOP key) and its keyboard, through the jump table; never the rest of
; the KERNAL's interrupt, whose tape motor code (where a KERNAL has it:
; JiffyDOS has none) would start the motor whenever PLAY is down
cirq    jsr $ffea
        jsr $ff9f
        lda $dc0d
        pla
        tay
        pla
        tax
        pla
        rti

; ---- texts ----
        incasm "tapreadhd.asm"
tx_noscpu text "a supercpu can't reach the cassette",13,"port: switch it off and run this",13,"with an reu.",13,0
tx_noreu text "this needs an reu of 512 kb or more.",13,0
tx_bye  text "bye.",13,0
q_drive text "drive for the .tap file [",0
q_file  text "its file name? ",0
tx_dkeys text "($: its directory, @: the disk)",13,0
tx_ask  text "]? ",0
tx_press text 13,"press play on tape",13,0
tx_reading text "reading. stop the deck at the tape's",13,"end (or hold run/stop).",13,0
tx_none text "nothing heard.",13,0
tx_full text "the reu is full: the tape so far.",13,0
tx_kb   text " kb, ",0
tx_long text " of tape",13,0
tx_writing text "writing it...",13,0
tx_next text 13,"return: save it (again)  q: quit",13,"other keys: another cassette",13,0

; ---- buffers ----
        byte 0
tablo = (* + 255) / 256 * 256   ; (low + 4) / 8, a page
buf = tablo + 256               ; a page of the REU's
reusav = buf + 256              ; the REU's banks' first bytes (sizing)
bssend = reusav + 256
