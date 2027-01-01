; ------------------------------------------------------------
; sidslm.asm  -  SID-SLM: a tune made ready for SlopLoad 64, on the C64:
; a .sid, or a PRG tune (a music editor's: DMC, EMS, Future Composer...),
; tried out, its stores the loader can't allow taken out, written as a
; .slm, the file SlopLoad 64 reads for its music
;
; LOAD"SID-SLM",8 and RUN. A menu as SlopLoad 64's: each setting a line,
; changed by its number in any order (the screen cleared, the line's name
; in a light blue bar over its questions), the settings kept after a
; .slm is written. 1 the tune: the drive and the file ("$" for the
; drive's directory, "$:sl*" for the names starting sl, "@" for its
; status and commands: disk.asm, as SlopLoad 64's @). A PSID file is a
; .sid; any other (not named .sid) a PRG tune, its load address its first
; two bytes. 2 a .sid's song. A PRG tune is called as lines 3-6 say: 3
; init (lda #$00, jsr $1000: init's a and address, in hex), 4 play (jsr
; $1003), 5 play calls a frame (1-8), 6 the machine it was made for (PAL,
; NTSC); init its load address and play three past it unless changed, as
; most editors' players are. A .sid says those itself. RETURN tries it
; out (its init and 3,000 play calls in a 6502 emulated in memory,
; trial.asm: about two minutes on a stock C64), says what it found, asks
; for the .slm's name (the file's, ending .slm) and writes it. A tune it
; refuses gets a reason. RUN/STOP stops a trial; q quits.
;
; A tune over 4,096 bytes: asked, its song is cut down to the part it
; uses (sidcut.asm, as the PC's sidstrip.py -cut: five minutes of play
; watched, then the cut tried over the same five; about half an hour or
; more on a stock C64), then written as any other. A file longer than
; the stage (about 13 KB) is read to its end all the same: the stage
; keeps its start, ring its last 256 bytes; cut, the tune's pages the
; stage hasn't room for are read from the file again when the song first
; uses them (pgread, for sidcut.asm's pager), so the disk must stay in.
;
; The .slm is tools/sidstrip.py's format (SLM2) without relocations:
; SlopLoad 64 plays it where it was written for, as it did a .sid it
; tried itself. sidstrip.py's own .slm (five minutes of play, on a PC)
; can also move.
;
; Memory: the program $0801 on; the tune's bytes in the music pool after
; it (its offset in its page kept), the file read after that, to $9fff;
; the trial's tables at $a000-$aaff, its pages $ab-$fe (and the file's
; from $8000 once the tune is in the music pool: npool), with $01 = $34;
; the cut's tables $c000-$ceff (ring, the file's last bytes, at $cc00
; until then). A file longer than the stage, cut: its tune's pages that
; fit below $8000 in the stage, its last at $fe00. Zero page $20-$3e (BASIC's), $40-$5f
; (the trial's), $60-$72, $02, $8b-$8f and $fb-$fe (the cut's): it
; leaves through BASIC's warm start.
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
plot = $fff0

; ---- zero page ----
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
n24 = $30                       ; division: dividend (4), quotient (4),
q24 = $34                       ; remainder (2)
rem = $38
cnt = $3a                       ; bytes to go (2)
xp = $3c                        ; SuperRAM pointer (machine.asm's test)

reumax = 1                      ; (machine.asm: an REU found, not sized)
mpoolp = (bssend + 255) / 256   ; the music pool's page: 4096 + 256 bytes
mpool = mpoolp*256              ; after the program
stage = mpool + $1100           ; the file, as read: up to $9fff
stage2 = stage + 2              ; (a PRG tune's bytes: after its load address)
stagemax = $a000 - stage
ring = $cc00                    ; the file's last 256 bytes as read (rdfile;
                                ; sidcut.asm's ctdl later)
trcalls = 3000                  ; the trial's play calls
cutcalls = 15000                ; ... a cut's (five minutes, as the PC's)

*=$0801
        byte $0b,$08,$0a,$00,$9e,$32,$30,$36,$31,$00,$00,$00
*=$080d
        jmp main

        incasm "io.asm"
        incasm "iohex.asm"
prch = chrout                   ; (print's character: no words packed here)
        incasm "disk.asm"
        incasm "wfile.asm"
        incasm "machine.asm"
        incasm "machdet.asm"    ; (the machine found: once, at the start)
        incasm "math.asm"
        incasm "sidread.asm"
        incasm "trial.asm"
        incasm "sidcut.asm"

; ---- io.asm's variables ----
inlen   byte 0
inbuf   byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
dsbuf   byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
prgdev  byte 8                  ; the drive
prglen  byte 0                  ; the .sid's name
prgname byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
reusav  byte 0                  ; (machine.asm)

; ---- the tune (sidread.asm's) ----
flen    word 0                  ; the file's length
tkey    byte 0                  ; ... the chosen tune's (fkey)
mok     byte 0                  ; 1: ready, 2: refused
mwhy    byte 0                  ; why (a reason number)
mwhya   word 0                  ; ... and the address in it
mkind   byte 0
msong   byte 1                  ; the song chosen (1-; 0 is 256)
msongs  byte 1                  ; how many (0 is 256)
mload   word 0                  ; where it plays
mlen    word 0
minit   word 0
mplay   word 0
ma      byte 0                  ; init's a: the song - 1
mppal   word 0                  ; time between play calls (1/64 lines): PAL
mpntsc  word 0                  ; ... NTSC
mcyc    word 0                  ; its longest play call, cycles
mcia    byte 0                  ; 1: timed by CIA 1
mzp     byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
mnws    byte 0                  ; its workspace: runs (lo, hi exclusive)
mws     byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
mtitle  byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
mver    byte 0                  ; the header's version, flags (low byte),
mflg    byte 0                  ; speed bits (big-endian)
mspd    byte 0,0,0,0
mcut    byte 0                  ; 1: over 4096 bytes, its song cut down
mdat    word 0                  ; where its bytes start in the file (stage)
mcalls  word 0                  ; the trial's play calls
mprg    byte 0                  ; 1: a PRG tune (prghdr), 0 a .sid (sidhdr)
tok     byte 0                  ; 1: a tune chosen (line 1)
stok    byte 0                  ; 1: the stage has its file as read (a trial
                                ; takes it: return reads it again)
pinit   word 0                  ; a PRG tune: init (its address, its a),
pa      byte 0
pplay   word 0                  ; play,
pcalls  byte 1                  ; play calls a frame (1-8),
pntsc   byte 0                  ; 1: made for NTSC (0: PAL)
fdrv    byte 8                  ; (line 1: the drive asked)
irow    byte 0                  ; the menu: the row
usedc   byte 5                  ; ... its value's colour (item)
mfoff   word 0                  ; (cut: the tune's place in the file,
mhave   word 0                  ; its bytes in the stage, the stage's
pgend   byte 0                  ; first page after them,
cutsp   byte 0                  ; cutsid's s, for cutout)
pgeof   byte 0                  ; (pgread: the file's end reached)
mof     word 0                  ; (cut: the whole tune's length,
mtexts  byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
                                ; its name, author and released)

; ------------------------------------------------------------
; main
; ------------------------------------------------------------
main    lda #<rtiv              ; restore: nothing (the nmi vector)
        sta $0318
        lda #>rtiv
        sta $0319
        ldx #5                  ; ... and the RAM under the KERNAL's vectors
@v      lda rtivs,x             ; an rti too: the trial runs with the KERNAL
        sta $fffa,x             ; out, and RESTORE then went through them
        dex
        bpl @v
        lda #$80                ; c= and shift don't change the case
        sta $0291
        lda #$36                ; BASIC out (the trial puts this back)
        sta $01
        lda $ba                 ; the drive it was loaded from
        cmp #8
        bcc @d
        sta prgdev
@d      jsr detect
        jsr mknpool

; ------------------------------------------------------------
; menu  every setting on a line of its own (1-6), changed by its number
; at any time, as SlopLoad 64's: the screen cleared, its name in a light
; blue bar on the top row and its questions under it; return tries the
; tune out and writes the .slm (the settings stay), @ the disk, q quits.
; An action returns c set when it said something: "press any key"
; first, then the menu again.
; ------------------------------------------------------------
menu    ldx #$ff
        txs
        jsr clrchn
        lda #2
        jsr close
        jsr mdraw
@k      jsr getin
        beq @k
        cmp #13
        bne @q
        lda #7                  ; return: try it, write the .slm
        jsr ptitle
        jsr atry
        jmp @any
@q      cmp #'@'                ; @: the disk, its files and commands
        bne @qq
        lda #8
        jsr ptitle
        jsr adisk               ; (it ends on return alone: the menu again)
        jmp menu
@qq     cmp #'q'
        bne @n
        jsr cmdclose
        jsr look
        ldx #<tx_bye
        ldy #>tx_bye
        jsr print
        lda #0                  ; c= and shift change the case again
        sta $0291
        lda #$37
        sta $01
        sei                     ; (RESTOR writes $0314/$0315 a byte at a time)
        jsr $ff8a               ; the KERNAL's vectors again (RESTORE: not
        jsr $e453               ; this program's rti), BASIC's own, and its
        jsr $e3bf               ; zero page: this program kept its pointers
        jsr $a644               ; where BASIC's are ($2B on), and a LOAD after
        cli                     ; it went wherever they pointed. NEW, and
        jmp ($a002)             ; BASIC's warm start
@n      cmp #'1'
        bcc @k
        cmp #'7'
        bcs @k
        and #15                 ; 1-6: its line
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
@any    jsr anykey
        jmp menu
acts    word atune,asong,ainit,aplay,aspeed,aclock
rtiv    rti
rtivs   word rtiv,rtiv,rtiv       ; (the RAM under the KERNAL's vectors)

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
; mdraw  the screen cleared, the menu: the title (rows 0-1), lines 1-6
; (rows 3-8), the tune's place and name (rows 10-11), the keys (13-14).
; A line a .sid sets itself, or that has no choice, is grey
; ------------------------------------------------------------
mdraw   jsr look
        ldx #<tx_head
        ldy #>tx_head
        jsr print
        lda #1                  ; 1 the tune: d:name, what it is
        ldx #3
        jsr item
        lda tok
        bne @t1
        jsr none
        jmp @l2
@t1     lda prgdev
        ldx #0
        jsr prdec16
        lda #':'
        jsr chrout
        ldx #0
@tn     cpx prglen
        bcs @tk
        lda prgname,x
        jsr prsafe
        inx
        bne @tn
@tk     ldx #<tx_ksid
        ldy #>tx_ksid
        lda mprg
        beq @tk2
        ldx #<tx_kprg
        ldy #>tx_kprg
@tk2    jsr print
@l2     jsr grey                ; 2 the song: a .sid's of several
        lda tok
        beq @s0
        lda mprg
        bne @s0
        ldx msongs              ; (0 is 256)
        dex
        beq @s1
        jsr white
@s1     lda #2
        jsr item0
        lda msong
        jsr prsong
        ldx #<tx_of
        ldy #>tx_of
        jsr print
        lda msongs
        jsr prsong
        jmp @l3
@s0     lda #2
        jsr item0
        jsr none
@l3     jsr prgcol              ; 3 init: lda #$aa : jsr $hhhh
        lda #3
        jsr item0
        lda tok
        beq @n3
        ldx #<tx_lda
        ldy #>tx_lda
        jsr print
        lda mprg
        bne @i3
        lda msong               ; (a .sid's: its song - 1, its init)
        sec
        sbc #1
        jsr prhex2
        lda minit
        ldx minit+1
        jmp @j3
@i3     lda pa
        jsr prhex2
        lda pinit
        ldx pinit+1
@j3     pha
        txa
        pha
        ldx #<tx_jsr
        ldy #>tx_jsr
        jsr print
        pla
        tax
        pla
        jsr prhex4
        jmp @l4
@n3     jsr none
@l4     jsr prgcol              ; 4 play: jsr $hhhh
        lda #4
        jsr item0
        lda tok
        beq @n4
        ldx #<tx_jsr2
        ldy #>tx_jsr2
        jsr print
        lda mprg
        bne @p4
        lda mplay
        ldx mplay+1
        jmp @q4
@p4     lda pplay
        ldx pplay+1
@q4     jsr prhex4
        jmp @l5
@n4     jsr none
@l5     jsr prgcol              ; 5 play calls a frame
        lda #5
        jsr item0
        lda tok
        beq @n5
        lda mprg
        beq @d5
        lda pcalls
        ldx #<tx_once
        ldy #>tx_once
        cmp #2
        bcc @o5
        ora #'0'
        jsr chrout
        ldx #<tx_times
        ldy #>tx_times
@o5     jsr print
        jmp @l6
@d5     ldx #<tx_itsays
        ldy #>tx_itsays
        jsr print
        jmp @l6
@n5     jsr none
@l6     jsr prgcol              ; 6 made for: PAL or NTSC
        lda #6
        jsr item0
        lda tok
        beq @n6
        ldx #<tx_itsays
        ldy #>tx_itsays
        lda mprg
        beq @o6
        ldx #<tx_mpal
        ldy #>tx_mpal
        lda pntsc
        beq @o6
        ldx #<tx_mntsc
        ldy #>tx_mntsc
@o6     jsr print
        jmp @l7
@n6     jsr none
@l7     lda tok                 ; the tune's place and name (grey)
        beq @keys
        ldx #10
        ldy #2
        clc
        jsr plot
        lda #151
        jsr chrout
        lda mload
        ldx mload+1
        jsr prhex4
        lda #'-'
        jsr chrout
        lda mload               ; (its last byte: load + length - 1)
        clc
        adc mlen
        sta t0
        lda mload+1
        adc mlen+1
        sta t1
        lda t0
        bne @e
        dec t1
@e      dec t0
        lda t1
        tax
        lda t0
        jsr prhex4
        lda #','
        jsr chrout
        lda #' '
        jsr chrout
        lda mlen
        ldx mlen+1
        jsr prdec16
        ldx #<tx_bytes
        ldy #>tx_bytes
        jsr print
        ldx #11
        ldy #2
        clc
        jsr plot
        ldx #0
@ti     lda mtitle,x
        beq @keys
        jsr prsafe
        inx
        cpx #32
        bcc @ti
@keys   ldx #13                 ; the keys
        ldy #0
        clc
        jsr plot
        ldx #<tx_mkeys
        ldy #>tx_mkeys
        jmp print

; item  line a's number and name (green) on row x, then its value's
; colour (white, or grey: usedc); item0: on the row after the last
item0   inc irow
        ldx irow
item    stx irow
        pha
        ldy #0
        clc
        jsr plot
        lda #30                 ; green
        jsr chrout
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
        lda usedc
        jsr chrout
        lda #5                  ; (white for the next)
        sta usedc
        rts
lablo   byte <tl1,<tl2,<tl3,<tl4,<tl5,<tl6,<tl7,<tl8
labhi   byte >tl1,>tl2,>tl3,>tl4,>tl5,>tl6,>tl7,>tl8

; prgcol  the next value grey unless a PRG tune is chosen (lines 3-6 are
; a PRG tune's: a .sid says them itself); grey, white: the next value's
prgcol  lda tok
        beq grey
        lda mprg
        bne white
grey    lda #151
        sta usedc
        rts
white   lda #5
        sta usedc
        rts

; none  "-"
none    lda #'-'
        jmp chrout

; ptitle  the screen cleared, line a's name (7: return, 8: @ disk) in a
; light blue bar on the top row, the cursor under it
ptitle  pha
        ldx #<tx_ttl
        ldy #>tx_ttl
        jsr print
        pla
        cmp #7
        bcs @w
        pha
        ora #'0'
        jsr chrout
        lda #' '
        jsr chrout
        pla
@w      tax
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
        cmp #3                  ; (run/stop, still held from stopping a run:
        beq @k                  ; what it says stays to be read)
        rts

; say  the text at x/y said: c set (a key, then the menu)
say     jsr print
        sec
        rts

; adisk  @: a drive's status and commands (disk.asm), the drive asked
adisk   lda ddev
        bne @d
        lda prgdev
@d      ldx #<q_ddrive
        ldy #>q_ddrive
        jsr asknum
        bcs @x
        cmp #8
        bcc @x
        cmp #31
        bcs @x
        sta ddev
        jsr dcmd
@x      clc
        rts

; ------------------------------------------------------------
; atune  line 1: the drive and the file, read (rdfile); what it is
; (kind): a .sid's song its start song, a PRG tune's lines 3-6 its
; defaults. Return alone at the name: as it was
;   out:  c set if said (what it is, or why not)
; ------------------------------------------------------------
atune   lda fdrv
        ldx #<q_drive
        ldy #>q_drive
        jsr asknum
        bcs atune
        cmp #8
        bcc atune
        cmp #31
        bcs atune
        sta fdrv
        sta ddev                ; ($ and @: disk.asm, on this drive)
@name   ldx #<q_file
        ldy #>q_file
        jsr print
        lda #16
        jsr readline
        lda inlen
        bne @g
        clc                     ; (return alone: as it was)
        rts
@g      lda inbuf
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
@nm     jsr swapn               ; its name and drive, the tune's before kept
        lda #0
        sta stok
        jsr rdfile
        bcs @ro
        lda prgdev
        sta fdrv
        jsr fkey                ; (the file's: atry)
        sta tkey
        lda #0
        sta tok
        lda #1
        sta stok
        jsr kind
        bcs @x
        lda #1
        sta tok
        ldx #<tx_isa            ; said: what it is
        ldy #>tx_isa
        lda mprg
        beq @say
        ldx #<tx_isp
        ldy #>tx_isp
@say    jsr print
        sec
@x      rts
@ro                             ; it can't be read (said): the tune before stays
                                ; chosen, read again when it's wanted (stok); the
                                ; drive asked for next is the one typed

; swapn  inbuf's name and the drive fdrv, and prgname's and prgdev:
; exchanged (atune's @ro runs on into it)
;   out:  c set
;   uses: a, x, y
swapn   ldx #16                 ; (each length, then its 16 characters)
@c      lda inlen,x
        ldy prglen,x
        sta prglen,x
        tya
        sta inlen,x
        dex
        bpl @c
        lda fdrv
        ldy prgdev
        sta prgdev
        sty fdrv
        sec
        rts

; fkey  a = the length of the file read, as a byte (c clear): another file
; by the same name (another disk) hardly ever has the same
fkey    lda flen
        adc flen+1
        rts

; ------------------------------------------------------------
; kind  the file at stage: a PSID a .sid (sidhdr; its song the start
; song); an RSID refused; a file named .sid that is neither refused;
; else a PRG tune (prghdr; lines 3-6 its defaults: init its load address
; with a = 0, play three past it, once a frame, PAL). wold: the ending
; the .slm's name leaves out
;   out:  c set if refused (said); mprg
; ------------------------------------------------------------
kind    ldx #3
@p      lda stage,x
        cmp psidm,x
        bne @np
        dex
        bpl @p
        lda #0
        sta mprg
        jsr sidhdr
        bcs @x
        jsr sidstart
        ldx #3
@ws     lda endsid,x
        sta wold,x
        dex
        bpl @ws
        clc
@x      rts
@np     ldx #3
@r      lda stage,x
        cmp rsidm,x
        bne @nr
        dex
        bpl @r
        lda #r_rsid
        jmp hrefuse
@nr     ldx #<endsid            ; named .sid: not a PRG tune
        ldy #>endsid
        jsr nmends
        bcs @prg
        lda #r_notmus
        jmp hrefuse
@prg    lda #1
        sta mprg
        jsr prghdr
        bcs @x
        lda mload               ; its defaults
        sta pinit
        clc
        adc #3
        sta pplay
        lda mload+1
        sta pinit+1
        adc #0
        sta pplay+1
        lda #0
        sta pa
        sta pntsc
        lda #1
        sta pcalls
        ldx #3
@wp     lda endprg,x
        sta wold,x
        dex
        bpl @wp
        clc
        rts
psidm   byte $50,$53,$49,$44    ; "PSID"
rsidm   byte $52,$53,$49,$44    ; "RSID"
endsid  text ".sid"
endprg  text ".prg"

; nmends  c clear if the file's name (prgname) ends in the 4 characters
; at x/y
nmends  stx p1
        sty p1+1
        ldx prglen
        cpx #5
        bcc @no
        ldy #3
@c      dex
        lda prgname,x
        cmp (p1),y
        bne @no
        dey
        bpl @c
        clc
        rts
@no     sec
        rts

; hdr  the tune's fields from the file at stage: sidhdr or prghdr
;   out:  c set if refused (said)
hdr     lda mprg
        bne prghdr
        jmp sidhdr

; ------------------------------------------------------------
; prghdr  a PRG tune at stage: its load address (its first two bytes),
; its bytes after them (mload, mlen, mdat), its name the file's less
; .prg (mtitle)
;   out:  c set if refused (said)
; ------------------------------------------------------------
prghdr  lda #0
        sta mwhya
        sta mwhya+1
        lda #3
        sta mkind
        lda flen+1
        bne @l
        lda flen
        cmp #3
        bcs @l
        lda #r_short
        jmp hrefuse
@l      lda stage
        sta mload
        lda stage+1
        sta mload+1
        lda flen
        sec
        sbc #2
        sta mlen
        lda flen+1
        sbc #0
        sta mlen+1
        jsr pastend
        bcc @in
        jmp hrpast
@in     lda #<stage2
        sta mdat
        lda #>stage2
        sta mdat+1
        lda prglen              ; its name: the file's, less .prg
        sta t4
        ldx #<endprg
        ldy #>endprg
        jsr nmends
        bcs @n
        lda t4
        sec
        sbc #4
        sta t4
@n      ldx #0
@t      lda #0
        cpx t4
        bcs @z
        lda prgname,x
@z      sta mtitle,x
        inx
        cpx #32
        bcc @t
        clc
        rts

; ------------------------------------------------------------
; prgrate  mppal, mpntsc for a PRG tune: pcalls play calls a frame on the
; machine it was made for (pntsc: NTSC), from the tables (slmgen.asm,
; tools/c64build.py: sidstrip.py's prg_rates); mcia (the .slm's flag 4)
; when more than once a frame; mver, mflg as a PSID's clock (flags)
;   out:  c set if refused (said): more than 8 calls a PAL frame
; ------------------------------------------------------------
prgrate lda pcalls
        sec
        sbc #1
        asl a
        ldx pntsc
        beq @p
        clc
        adc #16
@p      tax
        lda prtpal,x
        sta mppal
        lda prtpal+1,x
        sta mppal+1
        lda prtnt,x
        sta mpntsc
        lda prtnt+1,x
        sta mpntsc+1
        lda #2
        sta mver
        lda #4                  ; the clock's bits: PAL 1, NTSC 2
        ldx pntsc
        beq @c
        lda #8
@c      sta mflg
        lda #0
        ldx pcalls
        cpx #2
        bcc @o
        lda #1
@o      sta mcia
        lda mppal               ; more than 8 times a PAL frame (7 or 8 calls a
        cmp #<2496              ; frame, made for NTSC)? As a .sid at that rate
        lda mppal+1             ; (sidrate) and as sidstrip.py: refused
        sbc #>2496
        bcs @ok
        lda #r_fast
        jsr mrefuse
        sec
        rts
@ok     clc
        rts

; ------------------------------------------------------------
; asong  line 2: a .sid's song (asksong)
; ------------------------------------------------------------
asong   jsr needtune
        bcs @x
        lda mprg
        bne @p
        ldx msongs
        dex
        beq @one
        jsr asksong
        clc
@x      rts
@one    ldx #<tx_one
        ldy #>tx_one
        jmp say
@p      ldx #<tx_prgs
        ldy #>tx_prgs
        jmp say

; needtune  c set if no tune is chosen (said); needprg: or it's a .sid
; (said: it says lines 3-6 itself)
needtune
        lda tok
        bne @ok
        ldx #<tx_need
        ldy #>tx_need
        jmp say
@ok     clc
        rts
needprg jsr needtune
        bcs @x
        lda mprg
        bne @x
        ldx #<tx_sidsays
        ldy #>tx_sidsays
        jmp say
@x      rts

; ------------------------------------------------------------
; ainit  line 3: a PRG tune's init, lda #$aa (pa) and jsr $hhhh (pinit)
; ------------------------------------------------------------
ainit   jsr needprg
        bcs @x
@a      lda pa
        sta t4
        lda #0
        sta t5
        lda #2
        sta t3
        ldx #<q_ia
        ldy #>q_ia
        jsr askhex
        bcs @a
        cpx #0
        bne @a
        sta pa
@i      lda pinit
        sta t4
        lda pinit+1
        sta t5
        lda #4
        sta t3
        ldx #<q_ij
        ldy #>q_ij
        jsr askhex
        bcs @i
        sta pinit
        stx pinit+1
        clc
@x      rts

; aplay  line 4: a PRG tune's play, jsr $hhhh (pplay; not 0)
aplay   jsr needprg
        bcs @x
@a      lda pplay
        sta t4
        lda pplay+1
        sta t5
        lda #4
        sta t3
        ldx #<q_pj
        ldy #>q_pj
        jsr askhex
        bcs @a
        sta t0
        stx t1
        ora t1
        beq @a
        lda t0
        sta pplay
        stx pplay+1
        clc
@x      rts

; aspeed  line 5: a PRG tune's play calls a frame, 1-8 (pcalls)
aspeed  jsr needprg
        bcs @x
@a      lda pcalls
        ldx #<q_calls
        ldy #>q_calls
        jsr asknum
        bcs @a
        cmp #1
        bcc @a
        cmp #9
        bcs @a
        sta pcalls
        clc
@x      rts

; aclock  line 6: the machine a PRG tune was made for (pntsc)
aclock  jsr needprg
        bcs @x
        lda pntsc
        ldx #<q_clock
        ldy #>q_clock
        jsr ask12
        sta pntsc
        clc
@x      rts

; ------------------------------------------------------------
; atry  return: the tune tried out (the file read again if a trial has
; taken the stage), what it found said, the .slm named and written
;   out:  c set (said)
; ------------------------------------------------------------
atry    jsr needtune
        bcc @t
        rts
@t      lda stok
        bne @in
        jsr rdfile
        bcs @x
        jsr fkey                ; the file it was? (its song and lines 2-6 are)
        eor tkey
        beq @in
        lda #0
        sta tok
        jmp needtune            ; (choose it again)
@in     lda #0                  ; (the trial takes the stage)
        sta stok
        sta mok
        sta mnws
        ldx #31
@z      sta mzp,x
        dex
        bpl @z
        jsr hdr                 ; its fields, from the file
        bcs @x
        lda mprg
        bne @p
        lda msong               ; a .sid: its song
        sec
        sbc #1
        sta ma
        jmp @go
@p      lda pa                  ; a PRG tune: as lines 3 and 4 say (its
        sta ma                  ; song init's a + 1, as a .sid's: what a
        clc                     ; cut says)
        adc #1
        sta msong
        lda pinit
        sta minit
        lda pinit+1
        sta minit+1
        lda pplay
        sta mplay
        lda pplay+1
        sta mplay+1
@go     jsr ldgo
        lda mok
        cmp #1
        bne @s
        jsr report
        jsr name
@s      sec
@x      rts

; ------------------------------------------------------------
; askhex  the question at x/y, its default t4/t5 in hex in brackets
; ($hh with t3 = 2, else $hhhh): a/x, c set if not a hex number (the
; default on an empty line)
; ------------------------------------------------------------
askhex  jsr print
        lda t3
        cmp #2
        bne @w
        lda #'$'
        jsr chrout
        lda t4
        jsr prhex2
        jmp @q
@w      lda t4
        ldx t5
        jsr prhex4
@q      ldx #<tx_ask
        ldy #>tx_ask
        jsr print
        lda #5
        jsr readline
        lda inlen
        bne @h
        lda t4
        ldx t5
        clc
        rts
@h      jmp inhex

; ask12  a choice of two, the question at x/y (it lists them as 1 and
; 2), the default a (0 or 1): a = 0 or 1 (the default if neither)
ask12   sta t4                  ; (t4: readline takes t6)
        clc
        adc #1
        jsr asknum
        bcs @d
        sec
        sbc #1
        cmp #2
        bcc @x
@d      lda t4
@x      rts

; ------------------------------------------------------------
; rdfile  prgname from prgdev to stage, its length in flen
;   out:  c set if it can't be read (said)
; ------------------------------------------------------------
rdfile  ldx #<tx_reading
        ldy #>tx_reading
        jsr print
        lda #2
        ldx prgdev
        ldy #2
        jsr setlfs
        lda prglen
        ldx #<prgname
        ldy #>prgname
        jsr setnam
        jsr open
        lda prgdev
        jsr dstat
        bcc @o
        jsr prstat
        lda #13
        jsr chrout
        lda #2
        jsr close
        sec
        rts
@o      ldx #2
        jsr chkin
        lda #<stage
        sta p1
        lda #>stage
        sta p1+1
        lda #0
        sta flen
        sta flen+1
@r      jsr chrin
        sta t0
        jsr readst
        and #$bf                ; (the end of the file is fine)
        bne @err
        lda t0                  ; (its last 256 bytes, kept aside: a tune
        ldy flen                ; page the stage hasn't room for)
        sta ring,y
        lda flen+1              ; in the stage while there's room (the
        cmp #>stagemax          ; rest counted: a tune that big is cut,
        bcs @p                  ; its pages read again as needed)
        lda t0
        ldy #0
        sta (p1),y
        inc p1
        bne @p
        inc p1+1
@p      inc flen
        bne @e
        inc flen+1
        beq @big                ; (64 KB)
@e      jsr readst
        and #$40
        beq @r
        jsr clrchn
        lda #2
        jsr close
        clc
        rts
@err    ldx #<tx_rderr
        ldy #>tx_rderr
        bne @say
@big    ldx #<tx_big
        ldy #>tx_big
@say    stx p2
        sty p2+1
        jsr clrchn
        lda #2
        jsr close
        ldx p2
        ldy p2+1
        jsr print
        sec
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
; report  what the trial found: the tune, its rate, its longest call,
; its zero page and workspace
; ------------------------------------------------------------
report  ldx #0                  ; its name
@t      lda mtitle,x
        beq @te
        jsr prsafe
        inx
        cpx #32
        bcc @t
@te     lda #13
        jsr chrout
        lda mprg                ; its rate: a PRG tune's as it was given
        beq @sd
        lda pcalls
        cmp #2
        bcc @f
        ldx #<tx_plays
        ldy #>tx_plays
        jsr print
        lda pcalls
        ora #'0'
        jsr chrout
        ldx #<tx_times2
        ldy #>tx_times2
        bne @r
@sd     lda mcia
        beq @f
        ldx #<tx_cia
        ldy #>tx_cia
        bne @r
@f      ldx #<tx_frame
        ldy #>tx_frame
@r      jsr print
        ldx #<tx_cyc            ; its longest call
        ldy #>tx_cyc
        jsr print
        lda mcyc
        ldx mcyc+1
        jsr prdec16
        ldx #<tx_cyc2
        ldy #>tx_cyc2
        jsr print
        ldx #<tx_zp             ; its zero page: runs
        ldy #>tx_zp
        jsr print
        lda #0
        sta t6                  ; (any yet)
        ldx #0
@zl     jsr zpbit
        beq @zn
        stx t4                  ; a run from x
@zr     inx
        beq @ze
        jsr zpbit
        bne @zr
@ze     stx t5                  ; ... to x - 1
        jsr comma
        lda t4
        jsr prhex2d
        lda t5
        sec
        sbc #1
        cmp t4
        beq @z1
        pha
        lda #'-'
        jsr chrout
        pla
        jsr prhex2d
@z1     ldx t5
        beq @zd
@zn     inx
        bne @zl
@zd     lda t6
        bne @zw
        ldx #<tx_none
        ldy #>tx_none
        jsr print
@zw     ldx #<tx_ws             ; its workspace
        ldy #>tx_ws
        jsr print
        lda mnws
        bne @w
        ldx #<tx_none
        ldy #>tx_none
        jsr print
        jmp @wd
@w      lda #0
        sta t6
        sta t7
@wl     jsr comma
        ldx t7
        lda mws,x
        pha
        lda mws+1,x
        tax
        pla
        jsr prhex4
        lda #'-'
        jsr chrout
        ldx t7                  ; (the last byte: hi - 1)
        lda mws+2,x
        sec
        sbc #1
        pha
        lda mws+3,x
        sbc #0
        tax
        pla
        jsr prhex4
        lda t7
        clc
        adc #4
        sta t7
        lsr a
        lsr a
        cmp mnws
        bcc @wl
@wd     lda #13
        jmp chrout

; zpbit  z clear if zero page address x is the tune's
zpbit   txa
        lsr a
        lsr a
        lsr a
        tay
        txa
        and #7
        sta t3
        lda mzp,y
@b      dec t3
        bmi @x
        lsr a
        jmp @b
@x      and #1
        rts

; comma  ", " before all but the first (t6 counts them)
comma   lda t6
        beq @f
        lda #','
        jsr chrout
        lda #' '
        jsr chrout
@f      inc t6
        rts

; prhex2d  a as $hh
prhex2d pha
        lda #'$'
        jsr chrout
        pla
        jmp prhex2

; ------------------------------------------------------------
; name  the .slm's name (the .sid's, ending .slm), and it written
; ------------------------------------------------------------
name    ldx #<q_out
        ldy #>q_out
        jsr wname
        jsr wcreate
        bcc @go
@ag     ldx #<tx_again2         ; not written (n to a name that is there, the
        ldy #>tx_again2         ; disk full or gone): its name again, or back.
        jsr print               ; The trial, hours for a cut, isn't thrown away
@k      jsr getin
        beq @k
        cmp #13
        beq name
        sec
        rts
@go     ldx #3
        jsr chkout
        ldx #0                  ; "SLM2", load, length, init, play
@h      lda slmhd,x
        jsr chrout
        inx
        cpx #4
        bcc @h
        lda mload
        jsr chrout
        lda mload+1
        jsr chrout
        lda mlen
        jsr chrout
        lda mlen+1
        jsr chrout
        lda minit
        jsr chrout
        lda minit+1
        jsr chrout
        lda mplay
        jsr chrout
        lda mplay+1
        jsr chrout
        lda ma                  ; the song, the flags
        jsr chrout
        jsr flags
        jsr chrout
        lda mppal               ; the times between play calls, the longest
        jsr chrout
        lda mppal+1
        jsr chrout
        lda mpntsc
        jsr chrout
        lda mpntsc+1
        jsr chrout
        lda mcyc
        jsr chrout
        lda mcyc+1
        jsr chrout
        lda #<mzp               ; zero page, workspace
        ldx #>mzp
        ldy #32
        sty cnt
        ldy #0
        jsr wrblk
        lda mnws
        jsr chrout
        asl a
        asl a
        sta cnt
        lda #<mws
        ldx #>mws
        ldy #0
        jsr wrblk
        lda #0                  ; no relocations
        jsr chrout
        lda #0
        jsr chrout
        lda mprg
        bne @pt
        lda #$16                ; its name, author, released (ASCII, as in the .sid)
        jsr wtext
        lda #$36
        jsr wtext
        lda #$56
        jsr wtext
        jmp @tb
@pt     ldx #0                  ; a PRG tune: its name (the file's), no
@pn     lda mtitle,x            ; author, no released
        jsr chrout
        inx
        cpx #32
        bcc @pn
        ldx #64
@pz     lda #0
        jsr chrout
        dex
        bne @pz
@tb
        lda mload               ; its bytes, as the trial left them
        ldx #>mpool
        ldy mlen
        sty cnt
        ldy mlen+1
        jsr wrblk
        jsr wclose
        bcs @ag1
        lda mcut                ; cut down: said so (one song, what five
        beq @s                  ; minutes of it use)
        ldx #<tx_cd1
        ldy #>tx_cd1
        jsr print
        lda msong
        jsr prsong
        ldx #<tx_cd2
        ldy #>tx_cd2
        jsr print
        lda mlen
        ldx mlen+1
        jsr prdec16
        ldx #<tx_cd3
        ldy #>tx_cd3
        jsr print
        lda mof
        ldx mof+1
        jsr prdec16
        ldx #<tx_cd4
        ldy #>tx_cd4
        jsr print
@s      ldx #<tx_slm
        ldy #>tx_slm
        jmp print
@ag1    jmp @ag
slmhd   byte $53,$4c,$4d,$32    ; "SLM2"

; flags  a = the .slm's flags: 1 not an NTSC tune, 2 NTSC or both, 4 CIA
; timed (sidstrip.py's; 8, can move, never)
flags   lda #0
        sta t0
        lda mver                ; the clock: in version 2 on (bits 2-3)
        cmp #2
        bcc @pal
        lda mflg
        lsr a
        lsr a
        and #3
        cmp #2
        beq @ntsc
        cmp #3
        bne @pal
        lda #2                  ; PAL and NTSC
        sta t0
@pal    lda #1
        ora t0
        sta t0
        bne @c
@ntsc   lda #2
        sta t0
@c      lda mcia
        beq @x
        lda #4
        ora t0
        sta t0
@x      lda t0
        rts

; wtext  the header's text at stage + a: to its first 0, spaces at its
; ends left out (as sidstrip.py reads it), 32 bytes padded with zeros
wtext   clc
        adc #<stage
        sta p2
        lda #>stage
        adc #0
        sta p2+1
        ldy #0                  ; its end: the first 0
@e      lda (p2),y
        beq @ee
        iny
        cpy #32
        bcc @e
@ee     sty t5                  ; ... less spaces before it
@tr     ldy t5
        beq @st
        dey
        lda (p2),y
        cmp #' '
        bne @st
        sty t5
        jmp @tr
@st     ldy #0                  ; its start: past spaces
@sp     cpy t5
        bcs @w
        lda (p2),y
        cmp #' '
        bne @w
        iny
        bne @sp
@w      lda #32                 ; (what's written: t5 - y, then zeros)
        sta t4
@wc     cpy t5
        bcs @z
        lda (p2),y
        jsr chrout
        dec t4
        iny
        bne @wc
@z      lda t4
        beq @x
        lda #0
        jsr chrout
        dec t4
        jmp @z
@x      rts

; ------------------------------------------------------------
; what sidread.asm needs: mrefuse and the reasons, mtoolong, asc2pet,
; tomusp
; ------------------------------------------------------------
r_notmus = 1
r_rsid  = 2
r_noplay = 3
r_sids  = 4
r_long  = 5
r_short = 6                     ; (a PRG tune: two bytes or fewer)
r_past  = 14                    ; (a PRG tune: past $ffff)
r_fast  = 7
r_slow  = 8
r_cutroom = 9                   ; (cutpost's 1-3: 9-11)
r_cutlong = 10
r_cutpage = 11
r_cutdiff = 12
r_cutread = 13                  ; (the file read again: not as it was)
r_song  = 15                    ; (init's a over $7f: a module's no music)
r_trial = 19                    ; + the trial's own (1-22)
nwhy    = 42

; mrefuse  the tune refused for reason a (mwhya: the address, if any):
; said; mok 2, c clear
mrefuse sta mwhy
        lda #2
        sta mok
        lda #28                 ; (red)
        jsr chrout
        ldx #<tx_refused
        ldy #>tx_refused
        jsr print
        ldx mwhy
        cpx #nwhy
        bcc @k
        ldx #0
@k      lda whylo,x
        ldy whyhi,x
        tax
        jsr print
        ldx mwhy
        lda whyadr,x
        beq @nl
        lda #' '
        jsr chrout
        lda mwhya
        ldx mwhya+1
        jsr prhex4
@nl     lda #5
        jsr chrout
        lda #13
        jsr chrout
        clc
        rts

; mtoolong  a tune over 4096 bytes: its song cut down (mcut 1), if the
; answer is y, else c set (refused: said)
mtoolong
        lda mlen+1
        cmp #$10
        bcc @ok
        bne @long
        lda mlen
        beq @ok
@long   ldx #<tx_over
        ldy #>tx_over
        jsr print
        lda mlen
        ldx mlen+1
        jsr prdec16
        ldx #<q_cut
        ldy #>q_cut
        jsr print
@k      jsr getin
        beq @k
        cmp #'y'
        bne @no
        jsr chrout
        lda #13
        jsr chrout
        lda #1
        sta mcut
@ok     clc
        rts
@no     lda #13
        jsr chrout
        lda #r_long
        jsr mrefuse
        sec
        rts

; ------------------------------------------------------------
; cutsid  one song of a tune over 4096 bytes cut down (sidcut.asm: as
;         the PC's sidstrip.py -cut), into the music pool, then tried
;         as any tune over the same play calls (trysid: it must play as
;         the whole one did)
; ------------------------------------------------------------
cutsid  tsx                     ; (cutout's way out, to mrefuse)
        stx cutsp
        ldx #95                 ; (the header's texts, for the .slm: the
@t      lda stage+$16,x         ; tune moves over them; pgread checks the
        sta mtexts,x            ; file against them)
        dex
        bpl @t
        lda mdat                ; the tune's place in the file
        sec
        sbc #<stage
        sta mfoff
        lda mdat+1
        sbc #>stage
        sta mfoff+1
        jsr cutalign            ; the tune (what the stage has of it)
        jsr cuthome             ; where each of its pages is
        jsr cutlists            ; the pages the trace may use
        lda #<pgread            ; (its pages not in memory: read again)
        sta ct_read
        lda #>pgread
        sta ct_read+1
        lda #<cutroom
        sta ct_abort
        lda #>cutroom
        sta ct_abort+1
        lda mload
        sta tr_load
        sta tr_src
        lda mload+1
        sta tr_load+1
        lda #>stage
        sta tr_src+1
        lda mlen
        sta tr_len
        sta mof
        lda mlen+1
        sta tr_len+1
        sta mof+1
        lda minit
        sta tr_init
        lda minit+1
        sta tr_init+1
        lda mplay
        sta tr_play
        lda mplay+1
        sta tr_play+1
        lda ma
        sta tr_song
        lda #<cutcalls
        sta tr_calls
        sta mcalls
        lda #>cutcalls
        sta tr_calls+1
        sta mcalls+1
        lda #<cpool
        sta tr_pool
        lda #>cpool
        sta tr_pool+1
        lda #1
        sta tr_stop
        lda #mpoolp             ; (the cut: in the music pool)
        sta ct_dst
        lda #0                  ; (the tune itself, not as init leaves it)
        sta ct_aft
        sta ct_stp
        ldx #<tx_cutting
        ldy #>tx_cutting
        jsr trcount
        jsr cuttrace
        jsr slow
        lda #13
        jsr chrout
        lda tr_err              ; refused already (as the cut would be)
        beq @post
        cmp #13
        beq @room
        clc
        adc #r_trial
        pha
        lda tr_erra
        sta mwhya
        lda tr_erra+1
        sta mwhya+1
        pla
        jmp mrefuse
@room   lda #r_cutroom
        jmp mrefuse
@post   jsr cutpost
        lda ct_err
        cmp #1
        beq @room
        cmp #3
        beq @page
        jsr prcut               ; song n: its bytes and pages
        lda ct_err
        beq @ok
        jsr aftsid              ; over 4096: again, as init leaves it
        bcc @ok
        jmp mrefuse
@page   lda #r_cutpage
        jmp mrefuse
@ok     ldx #95                 ; (the texts back)
@t2     lda mtexts,x
        sta stage+$16,x
        dex
        bpl @t2
        lda ct_first            ; the cut tune, in the music pool
        sta mload
        lda ct_first+1
        sta mload+1
        lda ct_len
        sta mlen
        lda ct_len+1
        sta mlen+1
        lda ct_init
        sta minit
        lda ct_init+1
        sta minit+1
        lda ct_play
        sta mplay
        lda ct_play+1
        sta mplay+1
        jmp trysid

; prcut  "song n: its bytes (kept of its pages)"
prcut   ldx #<tx_song
        ldy #>tx_song
        jsr print
        lda msong
        jsr prsong
        ldx #<tx_cutto
        ldy #>tx_cutto
        jsr print
        lda ct_len
        ldx ct_len+1
        jsr prdec16
        ldx #<tx_cutb
        ldy #>tx_cutb
        jsr print
        lda ct_kept
        ldx #0
        jsr prdec16
        ldx #<tx_cutof
        ldy #>tx_cutof
        jsr print
        lda ct_of
        ldx #0
        jsr prdec16
        ldx #<tx_cutp
        ldy #>tx_cutp
        jmp print

; aftsid  (cutsid's) a cut over 4096 bytes made again as the tune's init
; leaves it (sidcut.asm's cutafter, then cutpost: a tune whose init
; copies its song somewhere, such as The Last Ninja), said as the first
;   out:  c clear: the cut made (ct_first ...); else c set, a = why not
aftsid  ldx #<tx_again
        ldy #>tx_again
        jsr print
        ldx #<tx_after
        ldy #>tx_after
        jsr trcount
        jsr cutafter
        php
        jsr slow
        lda #13
        jsr chrout
        plp
        bcs @no
        jsr cutpost
        lda ct_err
        beq @pr
        cmp #2
        bne @no
@pr     jsr prcut
        lda ct_err
        bne @no
        clc
        rts
@no     lda ct_err              ; why: no room, the trial's own, else (as
        cmp #1                  ; the first) over 4096
        beq @rm
        lda tr_err
        beq @lg
        cmp #13
        beq @rm
        clc
        adc #r_trial
        sec
        rts
@lg     lda #r_cutlong
        sec
        rts
@rm     lda #r_cutroom
        sec
        rts

; cutalign  the tune's bytes (mhave of them at mdat) moved in the stage
; to where their low byte is the load address's: stage + (mload and 255).
; mhave: all of them (mlen), or for a file longer than the stage, those
; that fit below $8000 (its pages from $8000 are then the pool's)
cutalign
        lda mlen
        sta mhave
        lda mlen+1
        sta mhave+1
        lda mload               ; (past the stage's end, moved up to its load
        clc                     ; address's low byte? A file longer than the
        adc mlen                ; stage is; one that just fits can be too: its
        tax                     ; last bytes then went into the trial's tables
        lda mlen+1              ; at $a000, and a wrong cut was written)
        adc #0
        bcs @far
        cpx #<stagemax+1
        sbc #>stagemax+1
        bcc @in
@far
        lda #<$8000-stage       ; (the stage's bytes below $8000, less the
        sec                     ; load address's offset in its page)
        sbc mload
        sta mhave
        lda #>$8000-stage
        sbc #0
        sta mhave+1
@in     lda mload
        sta p1
        lda #>stage
        sta p1+1
        lda mdat
        sta p2
        lda mdat+1
        sta p2+1
        lda mhave
        sta t2
        lda mhave+1
        sta t3
        lda p1                  ; (the same page: below or above)
        cmp p2
        bcc @up
        bne @dn
        rts
@up     jmp copyn               ; lower: from the start
@dn     lda p1                  ; higher: from the end
        clc
        adc t2
        sta p1
        lda p1+1
        adc t3
        sta p1+1
        lda p2
        clc
        adc t2
        sta p2
        lda p2+1
        adc t3
        sta p2+1
        ldy #0
@c      lda t2
        ora t3
        beq @x
        lda p1
        bne @1
        dec p1+1
@1      dec p1
        lda p2
        bne @2
        dec p2+1
@2      dec p2
        lda (p2),y
        sta (p1),y
        lda t2
        bne @3
        dec t3
@3      dec t2
        jmp @c
@x      rts

; cuthome  chome (sidcut.asm's): each tune page's real page, 0 for one
;          not in memory: the stage's (page p at >stage + p - its first),
;          those it has whole; for a file longer than the stage, its last
;          page from ring, at $fe00; pgend: the stage's first page after
;          them
cuthome ldx #0
        txa
@z      sta chome,x
        inx
        bne @z
        lda mload               ; the stage's last byte of it: its page,
        clc                     ; less one if it's only part there
        adc mhave
        sta t0
        lda mload+1
        adc mhave+1
        sta t1                  ; (t0/t1: the address past it)
        lda t0                  ; ending a page: t1 - 1 the last; else t1
        beq @d                  ; when all of it is there (the tune's last
        lda mhave               ; page), else t1 - 1 (t1 only part there)
        cmp mlen
        bne @d
        lda mhave+1
        cmp mlen+1
        beq @w1
@d      dec t1
@w1     ldx mload+1             ; pages mload+1 ... t1: the stage's
        lda #>stage
@h      cpx t1
        beq @h1
        bcs @hx
@h1     sta chome,x
        clc
        adc #1
        inx
        bne @h
@hx     sta pgend
        lda mhave               ; all of it there: done
        cmp mlen
        bne @l
        lda mhave+1
        cmp mlen+1
        beq @r
@l      lda mload               ; else its last page: its bytes are the
        clc                     ; file's last n (n the end's low byte, 0:
        adc mlen                ; 256), in ring at the file's length - n
        sta t2
        lda mload+1
        adc mlen+1
        sta t3                  ; (t2/t3: past the end)
        lda t2
        bne @n
        dec t3
@n      lda flen
        sec
        sbc t2
        tax
        ldy #0
@c      lda ring,x
        sta $fe00,y
        inx
        iny
        dec t2
        bne @c
        ldx t3
        lda #$fe
        sta chome,x
@r      rts

; cutlists  the trace's pages: cpool ($80 up: the stage's after the
; tune's, $ab-$bf, $cf-$fe but $fe when the last page is there) and
; sidcut.asm's ctlow (the origins': the music pool's, the stage's below
; $80 after the tune's)
cutlists
        ldy #0                  ; (ctlow's next)
        ldx #mpoolp
@m      txa
        sta ctlow,y
        iny
        inx
        cpx #mpoolp+17
        bne @m
        ldx #0                  ; (cpool's next)
        lda pgend
@s      cmp #$a0
        bcs @h
        cmp #$80
        bcs @hi
        sta ctlow,y
        iny
        bne @sn
@hi     sta cpool,x
        inx
@sn     clc
        adc #1
        bne @s
@h      lda #$ab
@h1     sta cpool,x
        inx
        clc
        adc #1
        cmp #$c0
        bne @h1
        lda #$cf
@h2     sta cpool,x
        inx
        clc
        adc #1
        cmp #$fe
        bne @h2
        lda mhave               ; ($fe too, unless the last page is there)
        cmp mlen
        bne @e
        lda mhave+1
        cmp mlen+1
        bne @e
        lda #$fe
        sta cpool,x
        inx
@e      lda #0
        sta cpool,x
        sta ctlow,y
        rts

; pgbyte: a = the file's next byte (pgfail: an error, or past its end)
pgbyte  lda pgeof
        bne pgfail
        jsr chrin
        sta t7
        jsr readst
        sta pgeof
        and #$bf
        bne pgfail
        lda pgeof
        and #$40
        sta pgeof
        lda t7
        rts
; pgfail: the file can't be read again as it was; cutroom: sidcut.asm's
; ct_abort, no room to read a page in; cutout: refused (a), from wherever
; the cut is, through mrefuse
pgfail  lda #r_cutread
        bne cutout
cutroom lda #r_cutroom
cutout  pha
        lda #$36                ; (the KERNAL first: the trace's $01 is $34.
        sta $01                 ; $36 as everywhere here, not $37: with BASIC in,
                                ; a later cut compared its sums with the ROM's bytes)
        jsr clrchn
        lda #2
        jsr close
        lda #0
        sta tr_cut
        sta tr_home
        jsr slow
        cli
        pla
        ldx cutsp
        txs
        jmp mrefuse

; ------------------------------------------------------------
; pgread  sidcut.asm's ct_read: tune pages pgx on (pgn of them) into
;         pgfrm's pages, from the file read again: its start skipped,
;         the header's texts checked on the way (the same file?)
;   uses: a, x, y, t0-t7, p1; $01 = $36 and 1 MHz while it reads
;   note: an error, or not the same file: refused (cutout)
; ------------------------------------------------------------
pgread  lda $01
        pha
        lda #$36                ; (the KERNAL and the I/O)
        sta $01
        lda infast              ; (the speed it was at: back after)
        pha
        jsr slow
        lda #0
        sta pgeof
        lda #2
        ldx prgdev
        ldy #2
        jsr setlfs
        lda prglen
        ldx #<prgname
        ldy #>prgname
        jsr setnam
        jsr open
        bcs pgfail
        ldx #2
        jsr chkin
        bcs pgfail
        lda mfoff               ; the bytes before pgx's first: the tune's
        sta t0                  ; place in the file, and pgx * 256 - mload
        lda mfoff+1             ; past its first page
        sta t1
        lda pgx
        cmp mload+1
        beq @sk0
        lda t0
        sec
        sbc mload
        sta t0
        lda t1
        sbc mload+1
        sta t1
        lda t1
        clc
        adc pgx
        sta t1
@sk0    lda #0                  ; (t2/t3: the place in the file)
        sta t2
        sta t3
@sk     lda t0
        ora t1
        beq @pg
        jsr pgbyte
        ldx t3                  ; in the header's texts ($16-$75): as
        bne @sn                 ; they were?
        ldx t2
        cpx #$16
        bcc @sn
        cpx #$76
        bcs @sn
        cmp mtexts-$16,x
        beq @sn
        jmp pgfail
@sn     inc t2
        bne @s2
        inc t3
@s2     lda t0
        bne @s3
        dec t1
@s3     dec t0
        jmp @sk
@pg     lda #0                  ; the pages (t4: which)
        sta t4
@p      lda t4
        clc
        adc pgx
        sta t5                  ; (its number)
        ldx t4
        lda pgfrm,x
        sta p1+1
        lda #0
        sta p1
        sta t2                  ; its first byte (t2): the tune's first
        lda t5                  ; page from mload's
        cmp mload+1
        bne @f
        lda mload
        sta t2
@f      lda #$ff                ; its last: the tune's last page to its end
        sta t6
        lda mload
        clc
        adc mlen
        sta t7
        lda mload+1
        adc mlen+1
        tax
        lda t7
        bne @f2
        dex
@f2     cpx t5
        bne @b
        dec t7
        lda t7
        sta t6
@b      jsr pgbyte
        ldy t2
        sei                     ; (the page may be under the I/O)
        ldx #$34
        stx $01
        sta (p1),y
        ldx #$36
        stx $01
        cpy t6
        beq @nx
        inc t2
        bne @b
@nx     inc t4
        lda t4
        cmp pgn
        bne @p
        jsr clrchn
        lda #2
        jsr close
        pla                     ; (fast again if it was)
        beq @c
        jsr fast
@c      sei
        pla
        sta $01
        clc
        rts

; mknpool  npool, the trial's pages ($80 up): the stage's from $8000
; (the tune is in the music pool by then), $ab-$fe (sidcut.asm's tables
; are free then too)
mknpool ldx #0
        lda #$80
@a      sta npool,x
        inx
        clc
        adc #1
        cmp #$a0
        bne @a
        lda #$ab
@b      sta npool,x
        inx
        clc
        adc #1
        cmp #$ff
        bne @b
        lda #0
        sta npool,x
        rts

; asc2pet  an ASCII character as PETSCII for the screen (letters as capitals)
asc2pet cmp #$61                ; (A-Z, digits, signs as they are)
        bcc @x
        cmp #$7b
        bcs @q
        and #$df                ; a-z as A-Z: the screen's set has capitals
@x      rts                     ; only (A-Z made shifted showed as graphics)
@q      lda #'.'
        rts

; tomusp  mlen bytes from p2 to the music pool, at mload's offset in its
; page: mpool + (mload and 255)
tomusp  lda mload
        sta p1
        lda #>mpool
        sta p1+1
        lda mlen
        sta t2
        lda mlen+1
        sta t3
copyn   ldy #0                  ; t2/t3 bytes from p2 to p1
@c      lda t2
        ora t3
        beq @x
        lda (p2),y
        sta (p1),y
        inc p1
        bne @1
        inc p1+1
@1      inc p2
        bne @2
        inc p2+1
@2      lda t2
        bne @3
        dec t3
@3      dec t2
        jmp @c
@x      rts

whylo   byte <rsn0,<rsn1,<rsn2,<rsn3,<rsn4,<rsn5,<rsn6,<rsn7,<rsn8,<rsn9,<rsn10,<rsn11,<rsn12,<rsn13,<rsn14,<rsn15
        byte <rsn0,<rsn0,<rsn0,<rsn0
        byte <rst1,<rst2,<rst3,<rst4,<rst5,<rst6,<rst7,<rst8,<rst9,<rst10,<rst11,<rst12,<rst13,<rst14,<rst15
        byte <rst16,<rst17,<rst18,<rst19,<rst20,<rst21,<rst22
whyhi   byte >rsn0,>rsn1,>rsn2,>rsn3,>rsn4,>rsn5,>rsn6,>rsn7,>rsn8,>rsn9,>rsn10,>rsn11,>rsn12,>rsn13,>rsn14,>rsn15
        byte >rsn0,>rsn0,>rsn0,>rsn0
        byte >rst1,>rst2,>rst3,>rst4,>rst5,>rst6,>rst7,>rst8,>rst9,>rst10,>rst11,>rst12,>rst13,>rst14,>rst15
        byte >rst16,>rst17,>rst18,>rst19,>rst20,>rst21,>rst22
whyadr  byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        byte 0,0,0,0
        byte 1,0,1,1,1,1,1,1,1,0,0,1,0,0,0
        byte 0,1,0,1,1,1,0
rsn0      text "?",0
rsn1      text "not a .sid",0
rsn2      text "rsid: takes interrupts",0
rsn3      text "no play routine",0
rsn4      text "for more than one sid",0
rsn5      text "over 4096 bytes",0
rsn6      text "too short for a tune",0
rsn14     text "runs past $ffff",0
rsn7      text "over 8 calls a frame",0
rsn8      text "plays too slowly",0
rst1      text "runs code outside it",0
rst2      text "switches i/o out",0
rst3      text "writes a second sid",0
rst4      text "loader's zero page",0
rst5      text "writes the stack",0
rst6      text "store: i/o and ram",0
rst7      text "i/o store in new code",0
rst8      text "i/o store by pointer",0
rst9      text "odd store to i/o",0
rst10     text "init never returns",0
rst11     text "play never returns",0
rst12     text "unsupported opcode",0
rst13     text "too big to try",0
rst14     text "writes i/o or the loader",0
rst15     text "plays differently patched",0
rst16     text "stopped (run/stop)",0
rst17     text "crashes: a brk",0
rst18     text "turns interrupts off",0
rst19     text "uses decimal mode",0
rst20     text "reads $dc0d or $dd0d",0
rst21     text "moves the stack pointer",0
rst22     text "waits for the raster",0
rsn9      text "too big to cut on a c64",0
rsn10     text "cut, still over 4096 bytes",0
rsn11     text "can't be cut (its first page)",0
rsn12     text "plays differently cut",0
rsn13     text "can't read the file again",0
rsn15     text "past song 128 (init's a $7f)",0

; ---- texts ----
        incasm "slmgen.asm"     ; (tx_head and prtpal, prtnt: tools/c64build.py)
tl1     text "tune      ",0     ; (10 each: the values at column 12)
tl2     text "song      ",0
tl3     text "init      ",0
tl4     text "play      ",0
tl5     text "speed     ",0
tl6     text "made for  ",0
tl7     text "try it, write the .slm",0
tl8     text "@ disk",0
tx_mkeys text 155,"1-6: change  @: disk  q: quit",13,"return: try it out, write the .slm",30,0
tx_ttl  text 147,154,18," ",0   ; cleared; light blue, reverse
tx_ttle text 146,30,13,0        ; (off, green, the next row)
tx_anyk text 155,"press any key",30,0
tx_ksid text " (a .sid)",0
tx_kprg text " (a prg)",0
tx_of   text " of ",0
tx_lda  text "lda #$",0
tx_jsr  text " : jsr ",0
tx_jsr2 text "jsr ",0
tx_once text "once a frame",0
tx_times text " times a frame",0
tx_itsays text "the .sid's own",0
tx_mpal text "pal",0
tx_mntsc text "ntsc",0
tx_bytes text " bytes",0
tx_isa  text "a .sid: its song is line 2",13,0
tx_isp  text "a prg tune: lines 3-6 say how it is",13,"called (init its load address, play",13,"three past it, unless changed)",13,0
tx_one  text "it has one song",13,0
tx_prgs text "a prg tune: its song is what init's a",13,"picks (line 3)",13,0
tx_need text "choose a tune first (1)",13,0
tx_sidsays text "a .sid says this itself",13,0
q_ia    text "init: lda #[",0
q_ij    text "      jsr [",0
q_pj    text "play: jsr [",0
q_calls text "play calls a frame, 1-8 [",0
q_clock text "the machine it was made for:",13,"  1 pal",13,"  2 ntsc",13,"which [",0
q_ddrive text "drive [",0
tx_plays text "plays ",0
tx_times2 text " times a frame",13,0
tx_bye  text "bye.",13,0
q_drive text "drive with the tune [",0
q_file  text "its file name ($: files, @: disk,",13,"return: keep it)? ",0
tx_ask  text "]? ",0
tx_reading text "reading it...",13,0
tx_big  text "too big for a tune",13,0
tx_refused text "refused: ",0
tx_frame text "plays once a frame",13,0
tx_cia  text "plays by cia 1's timer",13,0
tx_cyc  text "longest play call: ",0
tx_cyc2 text " cycles",13,0
tx_zp   text "zero page: ",0
tx_ws   text 13,"workspace: ",0
tx_none text "none",0
tx_over text "it is ",0
q_cut   text " bytes, over 4096: cut it",13,"down to one song (to 2 hours; y/n)? ",0
tx_cutting text "cutting it: ",0
tx_again text "over 4096: again, as init leaves it",13,0
tx_after text "after init: ",0
tx_song text "song ",0
tx_cutto text ": ",0
tx_cutb text " bytes (",0
tx_cutof text " of ",0
tx_cutp text " pages)",13,0
q_out   text 13,"the .slm's name [",0
tx_again2 text "not written. return: its name again;",13,"another key: the menu",13,0
tx_cd1  text 13,"note: cut down, song ",0
tx_cd2  text " only",13,"(",0
tx_cd3  text " of the tune's ",0
tx_cd4  text " bytes: what",13,"its first 5 minutes of play use)",0
tx_slm  text 13,"choose it in slopload 64: 5, the music",13,0
wold    text ".sid"                 ; (wfile.asm: the name's ending, and the new one)
wnew    byte 4
        text ".slm"
npool                                   ; the trial's pages (mknpool): 0 at the end
        byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
cpool                                   ; the cut's trace's (cutlists)
        byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
bssend
