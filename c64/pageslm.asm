; ------------------------------------------------------------
; pageslm.asm  -  PAGES-LM: pages to read while a program loads, made
; into a loader module (.lm) for SlopLoad 64: PETSCII-Load with more
; screens than one, which the player turns with the stick in port 2. A
; game's instructions, typed on a C64.
;
; LOAD"PAGES-LM",8 and RUN. A menu, each setting on a line of its own
; and changed by its number at any time:
;   1 module    a PETSCII screen's module to build on (PETSCII-LOAD's:
;               PETSCII.LM on the assets disk, or one PETSCII-LM
;               made): its code is used, its own screen and message
;               are not
;   2 pages     a file of pages, added after those there are: a
;               PETSCII screen (a .pet file, as PETSCII-ED saves one)
;               or a text file (below), which may be several pages
;   3 counter   a block counter's place on every page, or none
;   4 seconds   each page gives way to the next after so many, or the
;               stick alone turns them
; S shows the pages, C clears them, return writes the module (named
; after the first file, ending .lm), q quits. The same file
; tools/petscii.py makes on a PC from the same files.
;
; A text file (PETSCII, as an editor on a C64 saves one): a line a
; row, 40 columns kept and the rest of a line dropped; a colour code
; colours what follows (light green until one); RVS ON and OFF, off
; again at a line's end; CLR, or a 26th line, starts a new page; the
; rest of a row has the colour that held at its end, a row never
; reached the colour that held as the page began. Lower and upper case,
; a black border and background.
;
; Every page is shown in the first one's character set, border and
; background: a page in the other character set is refused.
;
; A page's data in the module: its 25 rows in turn, a row's 40 codes
; then its 40 colours, in tokens: 128-255, the next byte that many -
; 127 times (a run of three or more alike); 0-127, that many + 1 bytes
; as they are. The module's main part ends in them: how many pages, the
; seconds, a word a page (its data's place from the count), the data.
;
; Memory: the program from $0801; the module's main part read at $2400
; (to $3bff), its relocations at $3c00 (as in its file), a page being
; read at $4000 (codes) and $4400 (colours), the first page kept at
; $4800 and $4c00, the pages packed from $5000 (to $6fff). Zero page
; $20-$3d (BASIC's: it leaves through BASIC's warm start).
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
n24 = $30                       ; numbers to print (3)
cnt = $34                       ; bytes to go (2)
src = $36                       ; a row being packed, a page being shown (2)
pk = $38                        ; where the next packed byte goes (2)
plp = $3a                       ; a token of bytes as they are: its place (2)
rp = $3c                        ; a text page's row: its codes (its colours $400 on) (2)

; ---- the buffers ----
mbuf = $2400                    ; the module's main part, as read
mmax = $1800                    ; ... the most of it
rbuf = $3c00                    ; its relocations: the block as in its file
rmax = $0400
pgc = $4000                     ; a page being read: its 1,000 codes
pgk = $4400                     ; ... its colours ($400 on)
p0c = $4800                     ; the first page's codes: the module's screen
p0k = $4c00                     ; ... and colours
pbuf = $5000                    ; the pages, packed
pbend = $7000
maxpg = 64                      ; pages
; the module's fixed places (tools/petscii.py: SET_AT, COL_AT, EXT_AT)
m_set = mbuf+32                 ; border, background, $d018, flags
m_col = mbuf+36                 ; the 1,000 colours
m_ext = mbuf+1036               ; the scroller's row and speed, the counter's place, the
                                ; message's length (words), the space's and digit 0's codes
m_pgs = mbuf+1044               ; "P": this PETSCII-Load shows pages

*=$0801
        byte $0b,$08,$0a,$00,$9e,$32,$30,$36,$31,$00,$00,$00
*=$080d
        jmp main

        incasm "io.asm"
        incasm "disk.asm"       ; ($ and @: a drive's files and commands)
prch = chrout                   ; (print's character: no words packed here)
        incasm "wfile.asm"
        incasm "swap.asm"

; ---- io.asm's variables ----
inlen   byte 0
inbuf   byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
dsbuf   byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
prgdev  byte 8                  ; the first page's file: its drive (the module goes there)
prglen  byte 0                  ; ... its name (the module's, with its ending changed)
prgname byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

; ---- this program's ----
mok     byte 0                  ; a module read (1)
mdev    byte 8                  ; its drive
mnlen   byte 10                 ; its name
mname   text "petscii.lm"
        byte 0,0,0,0,0,0
maddr   word 0                  ; its main part's address
mlen    word 0                  ; ... its length in the file
clen    word 0                  ; ... less its message: where the pages go
room    word 0                  ; bytes the pages may take (to $fff9)
rlen    word 0                  ; its relocation block's bytes at rbuf (0: none)
mscr    byte 0                  ; 1: its screen's part seen
npg     byte 0                  ; the pages
ptl     byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0     ; each one's place
        byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0     ; in pbuf
pth     byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
pd018   byte 0                  ; the pages' $d018: $f4 upper case, $f6 lower (0: none yet)
pbord   byte 0                  ; ... their border and background (the first page's)
pbgc    byte 0
crow    byte $ff                ; the counter's row ($ff: none)
ccol    byte 0                  ; ... its column
secs    byte 0                  ; the seconds a page (0: the stick alone)
pdev    byte 8                  ; a page file's drive
hdr     byte 0,0,0,0,0          ; its first bytes
hn      byte 0                  ; ... how many of them there were
feof    byte 0                  ; no more of it to read
want    byte 0                  ; its character set ($d018)
added   byte 0                  ; pages it gave
full    byte 0                  ; 1: no room for its next page
tcol    byte 13                 ; text: the colour now
trvs    byte 0                  ; ... $80 while RVS is on
trow    byte 0                  ; ... the row and column
tcl     byte 0
tused   byte 0                  ; ... 1: something on this page
pi      byte 0                  ; packrow: the column
plit    byte 0                  ; ... bytes in the token of bytes as they are (0: none open)
pks     word 0                  ; pgdone: pk before the page
irow    byte 0                  ; the menu: the line's row

; ------------------------------------------------------------
; main
; ------------------------------------------------------------
main    lda #<rtiv              ; restore: nothing (the nmi vector)
        sta $0318
        lda #>rtiv
        sta $0319
        lda #$80                ; c= and shift don't change the case
        sta $0291
        lda $ba                 ; the drive it was loaded from
        cmp #8
        bcc @d
        sta mdev
        sta pdev
        sta prgdev
        sta ddev
@d      jsr pclear

; ------------------------------------------------------------
; menu  every setting on a line of its own, changed by its number at
; any time, as SlopLoad 64's: the screen cleared, its name in a light
; blue bar on the top row and its questions under it. An action returns
; c set when it said something: "press any key" first, then the menu.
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
        lda #5                  ; return: write the module
        jsr ptitle
        jsr awrite
        jmp @any
@q      cmp #'@'                ; @: the disk, its files and commands
        bne @qq
        lda #7
        jsr ptitle
        jsr adisk               ; (it ends on return alone: the menu again)
        jmp menu
@qq     cmp #'q'
        bne @s
        jsr cmdclose
        jsr look
        ldx #<tx_bye
        ldy #>tx_bye
        jmp quit
@s      cmp #'s'
        bne @c
        jsr ashow               ; s: the pages (said, if there are none)
        bcc menu
        jmp @any
@c      cmp #'c'
        bne @n
        jsr pclear              ; c: no pages
        jmp menu
@n      cmp #'1'
        bcc @k
        cmp #'4'+1
        bcs @k
        and #15                 ; 1-4: its line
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
acts    word amod,apages,acount,asecs

; adisk  @: a drive [8], then its status and commands, and $ its files
; (disk.asm, as SlopLoad 64's @)
adisk   lda ddev
        ldx #<q_ddrive
        ldy #>q_ddrive
        jsr asknum
        bcs @x
        cmp #8
        bcc @x
        cmp #31
        bcs @x
        sta ddev
        jsr dcmd
@x      rts

; diskkey  a file name typed as $ (the drive's files) or @ alone (its
; status and commands): done, c set (ask again); else c clear
diskkey lda inlen
        beq @no
        lda inbuf
        cmp #'$'
        bne @at
        jsr dirshow
        sec
        rts
@at     cmp #'@'
        bne @no
        lda inlen
        cmp #1
        bne @no
        jsr dcmd
        sec
        rts
@no     clc
        rts

quit    jsr print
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
rtiv    rti

; look  the screen cleared, its colours and character set the tool's
look    jsr dark                ; (off while it changes: swap.asm)
        jsr bottom
        lda #0
        sta $d020
        sta $d021
        lda #$15
        sta $d018
        lda #5
        sta 646
        lda #147
        jsr chrout
        jmp lit

; ------------------------------------------------------------
; mdraw  the screen cleared, the menu: the title (rows 0-1), lines 1-4
; (rows 3-6), the keys
; ------------------------------------------------------------
mdraw   jsr look
        ldx #<tx_head
        ldy #>tx_head
        jsr print
        lda #1                  ; 1 module
        ldx #3
        jsr item
        lda mok
        beq @m0
        lda mdev
        ldx #<mnlen
        ldy #>mnlen
        jsr prfile
        jmp @m1
@m0     jsr none
@m1     lda #2                  ; 2 pages: how many, and their bytes of the room
        jsr item0
        lda npg
        bne @p
        jsr none
        jmp @p1
@p      ldx #0
        jsr prdec16
        ldx #<tx_pgs
        ldy #>tx_pgs
        jsr print
        jsr usage               ; (a/x)
        jsr prdec16
        ldx #<tx_of
        ldy #>tx_of
        jsr print
        lda room
        ldx room+1
        jsr prdec16
        ldx #<tx_bytes
        ldy #>tx_bytes
        jsr print
@p1     lda #3                  ; 3 counter
        jsr item0
        lda crow
        bpl @cn
        jsr none
        jmp @c1
@cn     ldx #<tx_crow
        ldy #>tx_crow
        jsr print
        lda crow
        ldx #0
        jsr prdec16
        ldx #<tx_ccol
        ldy #>tx_ccol
        jsr print
        lda ccol
        ldx #0
        jsr prdec16
@c1     lda #4                  ; 4 seconds
        jsr item0
        lda secs
        bne @sc
        ldx #<tx_stick
        ldy #>tx_stick
        jsr print
        jmp @k
@sc     ldx #0
        jsr prdec16
        ldx #<tx_apage
        ldy #>tx_apage
        jsr print
@k      ldx #9                  ; the keys
        ldy #0
        clc
        jsr plot
        ldx #<tx_mkeys
        ldy #>tx_mkeys
        jmp print

; item  line a's number and name (green) on row x, then white for its
; value; item0: on the row after the last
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
        lda #5                  ; white
        jmp chrout
lablo   byte <tl1,<tl2,<tl3,<tl4,<tl5,<tl6,<tl7
labhi   byte >tl1,>tl2,>tl3,>tl4,>tl5,>tl6,>tl7

; none  "-"
none    lda #'-'
        jmp chrout

; prfile  "d:name" for drive a, the length and name at x/y
prfile  stx p1
        sty p1+1
        ldx #0
        jsr prdec16
        lda #':'
        jsr chrout
        ldy #0
        lda (p1),y
        sta t0
@c      cpy t0
        bcs @x
        iny
        lda (p1),y
        jsr chrout
        jmp @c
@x      rts

; ptitle  the screen cleared, line a's name (5: write it, 6: show them,
; 7: @ disk) in a light blue bar on the top row, the cursor under it
ptitle  pha
        ldx #<tx_ttl
        ldy #>tx_ttl
        jsr print
        pla
        cmp #5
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
        rts

; say  the text at x/y, c set
say     jsr print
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

; askfile  a drive (the question at x/y, its default a) and a file's
; name ($: its files, @: its commands): the drive in a and ddev, the
; name in inbuf; c set if return alone was the name
askfile stx p2
        sty p2+1
        sta t4
@d      lda t4
        ldx p2
        ldy p2+1
        jsr asknum
        bcs @d
        cmp #8
        bcc @d
        cmp #31
        bcs @d
        sta t4
        sta ddev
@n      ldx #<q_file
        ldy #>q_file
        jsr print
        lda t4                  ; (readline and the directory take t4-t7: kept)
        pha
        lda #16
        jsr readline
        jsr diskkey
        pla
        sta t4
        bcs @n
        lda inlen
        cmp #1                  ; (c set: a name; clear: return alone)
        lda t4
        bcs @ok
        sec
        rts
@ok     clc
        rts

; fopen  the file named in inbuf on drive a, for reading (lfn 2): c set
; if it isn't there (the drive's status said)
fopen   sta t4
        lda #2
        ldx t4
        ldy #2
        jsr setlfs
        lda inlen
        ldx #<inbuf
        ldy #>inbuf
        jsr setnam
        jsr open
        lda t4
        jsr dstat
        bcc @o
        jsr prstat
        jsr fclose
        sec
        rts
@o      ldx #2
        jsr chkin
        lda #0
        sta feof
        clc
        rts

fclose  jsr clrchn
        lda #2
        jmp close

; rdb  the file's next byte in a (c clear), or c set: no more
;   uses: a
rdb     lda feof
        bne @e
        jsr chrin
        pha
        jsr readst
        and #$c2                ; its end (or the drive gone)
        sta feof
        pla
        clc
        rts
@e      sec
        rts

; rdn  cnt bytes of the file to p1 on: c set if it ended first
;   uses: a, y, p1, cnt
rdn     ldy #0
@r      lda cnt
        ora cnt+1
        beq @ok
        jsr rdb
        bcs @x
        sta (p1),y
        inc p1
        bne @n
        inc p1+1
@n      lda cnt
        bne @l
        dec cnt+1
@l      dec cnt
        jmp @r
@ok     clc
@x      rts

; ------------------------------------------------------------
; amod  1: the module to build on: its drive and name, read. Its main
; part to mbuf (a PETSCII-Load that shows pages, with none yet), its
; screen's part passed over, its relocations kept as they are; its
; counter's place taken as the pages'
;   out:  c set: something said
; ------------------------------------------------------------
amod    lda mdev
        ldx #<q_mdrive
        ldy #>q_mdrive
        jsr askfile
        bcc @nm
        ldx mok                 ; return alone: the one there is, kept; or
        bne @keep               ; the name there is, tried (on the drive typed)
        sta mdev
        lda mnlen
        sta inlen
        tax
@c0     dex
        lda mname,x
        sta inbuf,x
        txa
        bne @c0
        beq @rd
@keep   clc
        rts
@nm     sta mdev
@rd     lda #0                  ; (its name is kept once it is read: mname stays
        sta mok                 ; the last that was, or PETSCII.LM)
        sta mscr
        sta rlen
        sta rlen+1
        ldx #<tx_reading
        ldy #>tx_reading
        jsr print
        lda mdev
        jsr fopen
        bcc @o
        rts
@o      jsr rd4                 ; the main part: its address and length
        bcs @not
        lda hdr
        sta maddr
        lda hdr+1
        sta maddr+1
        lda hdr+2
        sta mlen
        sta cnt
        lda hdr+3
        sta mlen+1
        sta cnt+1
        cmp #>1046              ; (1,045 bytes at least: to its marker)
        bcc @not
        cmp #>mmax
        bcs @not
        lda #<mbuf
        sta p1
        lda #>mbuf
        sta p1+1
        jsr rdn
        bcs @not
        ldx #3
@pl     lda mbuf,x
        cmp tx_plg1,x
        bne @not
        dex
        bpl @pl
        lda m_pgs
        cmp #'p'
        beq @parts
        ldx #<tx_old
        ldy #>tx_old
        jmp @say
@not    ldx #<tx_notlm
        ldy #>tx_notlm
@say    stx p2
        sty p2+1
        jsr fclose
        ldx p2
        ldy p2+1
        jmp say
@parts  jsr rd4                 ; its other parts
        bcs @end
        lda hdr+1
        cmp #$bc                ; the screen: 1,000 bytes at $bc00, passed over
        bne @rel
        lda hdr
        bne @not
        lda hdr+2
        cmp #<1000
        bne @not
        lda hdr+3
        cmp #>1000
        bne @not
        sta cnt+1
        lda #<1000
        sta cnt
@sk     jsr rdb
        bcs @not
        lda cnt
        bne @s1
        dec cnt+1
@s1     dec cnt
        lda cnt
        ora cnt+1
        bne @sk
        inc mscr
        bne @parts
@rel    ora hdr                 ; its relocations: a block at address 0, kept
        beq @r1
        ldx #<tx_font           ; another part: a font of its own
        ldy #>tx_font
        bne @say
@r1     lda hdr+3
        cmp #>(rmax-4)
        bcs @not
        sta cnt+1
        lda hdr+2
        sta cnt
        clc
        adc #4
        sta rlen
        lda hdr+3
        adc #0
        sta rlen+1
        ldx #3
@rh     lda hdr,x
        sta rbuf,x
        dex
        bpl @rh
        lda #<(rbuf+4)
        sta p1
        lda #>(rbuf+4)
        sta p1+1
        jsr rdn
        bcc @r2
        jmp @not
@r2
@end    lda feof                ; (a read error isn't its end)
        and #$82
        beq @e1
        ldx #<tx_rderr
        ldy #>tx_rderr
        jmp @say
@e1     jsr fclose
        lda mscr
        beq @notx
        lda m_set+3             ; pages already: its code's end can't be told
        and #8
        beq @fine
        ldx #<tx_haspg
        ldy #>tx_haspg
        jmp say
@notx   ldx #<tx_notlm
        ldy #>tx_notlm
        jmp say
@fine   lda mlen                ; where the pages go: its length less its message
        sec
        sbc m_ext+4
        sta clen
        lda mlen+1
        sbc m_ext+5
        sta clen+1
        lda #<$fffa             ; ... and the room there: to $fff9
        sec
        sbc maddr
        tax
        lda #>$fffa
        sbc maddr+1
        tay
        txa
        sec
        sbc clen
        sta room
        tya
        sbc clen+1
        sta room+1
        lda m_set+3             ; its counter's place, if it has one and none is set
        lsr a
        bcc @nc
        lda crow
        bpl @nc
        lda m_ext+2
        sta t0
        lda m_ext+3
        sta t1
        ldx #0                  ; row = place / 40, column the rest
@dv     lda t0
        sec
        sbc #40
        tay
        lda t1
        sbc #0
        bcc @dd
        sta t1
        sty t0
        inx
        bne @dv
@dd     cpx #25
        bcs @nc
        stx crow
        lda t0
        sta ccol
@nc     lda #1
        sta mok
        lda inlen               ; its name, now it is read
        sta mnlen
        tax
@c1     dex
        lda inbuf,x
        sta mname,x
        txa
        bne @c1
        jsr fits                ; (pages there already: do they still fit?)
        bcc @ok
        jsr pclear
        ldx #<tx_gone
        ldy #>tx_gone
        jmp say
@ok     ldx #<tx_mok
        ldy #>tx_mok
        jmp say
tx_plg1 byte $50,$4c,$47,$31    ; "PLG1"

; rd4  four bytes of the file to hdr: c set if it has ended
rd4     ldx #0
@r      jsr rdb
        bcs @x
        sta hdr,x
        inx
        cpx #4
        bcc @r
        clc
@x      rts

; ------------------------------------------------------------
; apages  2: a file of pages, added after those there are: a .pet file
; (40, 25, border, background, case, 1,000 codes, 1,000 colours: one
; page) or a text file (txbyte: as many pages as it runs to)
;   out:  c set: something said
; ------------------------------------------------------------
apages  lda mok
        bne @go
        ldx #<tx_needm
        ldy #>tx_needm
        jmp say
@go     lda pdev
        ldx #<q_pdrive
        ldy #>q_pdrive
        jsr askfile
        bcc @nm
        clc                     ; return alone: nothing added
        rts
@nm     sta pdev
        ldx #<tx_reading
        ldy #>tx_reading
        jsr print
        lda pdev
        jsr fopen
        bcc @o
        rts
@o      lda #0
        sta added
        sta full
        sta hn
@h      jsr rdb                 ; its first five bytes: a .pet's header?
        bcs @hd
        ldx hn
        sta hdr,x
        inc hn
        lda hn
        cmp #5
        bcc @h
@hd     lda hn
        cmp #5
        beq @fx0
        jmp @text
@fx0
        lda hdr
        cmp #40
        beq @fx1
@fx     jmp @text
@fx1
        lda hdr+1
        cmp #25
        bne @fx
        lda hdr+4
        cmp #2
        bcs @fx
        ldx #$f6                ; a .pet: lower case, or upper
        lda hdr+4
        beq @lc
        ldx #$f4
@lc     stx want
        jsr setok
        bcs @set
        lda #<pgc
        sta p1
        lda #>pgc
        sta p1+1
        lda #<1000              ; (pgk follows pgc's 1,000 by 24: read apart)
        sta cnt
        lda #>1000
        sta cnt+1
        jsr rdn
        bcs @short
        lda #<pgk
        sta p1
        lda #>pgk
        sta p1+1
        lda #<1000
        sta cnt
        lda #>1000
        sta cnt+1
        jsr rdn
        bcs @short
        lda feof
        beq @short              ; (more after it: not a .pet)
        jsr colmask
        lda npg
        bne @p1
        lda hdr+2               ; the first page: its border and background
        and #15
        sta pbord
        lda hdr+3
        and #15
        sta pbgc
@p1     jsr pgdone
        jmp @done
@short  lda feof                ; (its end, or a read error?)
        and #$82
        beq @end
        ldx #<tx_rderr
        ldy #>tx_rderr
        bne @bad
@end    ldx #<tx_short
        ldy #>tx_short
        bne @bad
@set    ldx #<tx_set
        ldy #>tx_set
@bad    stx p2
        sty p2+1
        jsr fclose
        ldx p2
        ldy p2+1
        jmp say
@text   lda #$f6                ; text: lower and upper case
        sta want
        jsr setok
        bcs @set
        lda npg
        bne @t0
        sta pbord               ; (the first page: black)
        sta pbgc
@t0     lda #13
        sta tcol
        lda #0
        sta trvs
        jsr txnew
        ldx #0                  ; the bytes read already, then the rest
@tb     cpx hn
        bcs @tr
        stx t5
        lda hdr,x
        jsr txbyte
        ldx t5
        inx
        bne @tb
@tr     lda full
        bne @te
        jsr stop                ; (run/stop: no more of it)
        beq @te
        jsr rdb
        bcs @te
        jsr txbyte
        jmp @tr
@te     lda full                ; (a page left out: what came after it is
        bne @done               ; left out too, not a page of its own)
        jsr txclose
@done   jsr fclose
        lda feof                ; a read error: what is there is kept, and it
        and #$82                ; is said
        beq @dn
        ldx #<tx_rderr
        ldy #>tx_rderr
        jsr print
@dn
        ldx #<tx_added
        ldy #>tx_added
        jsr print
        lda added
        ldx #0
        jsr prdec16
        lda #13
        jsr chrout
        lda full
        beq @x
        ldx #<tx_full
        ldy #>tx_full
        jsr print
@x      sec
        rts

; setok  can a page in the character set want join the others? c set
; if not (the first page sets it)
setok   lda pd018
        beq @first
        cmp want
        beq @ok
        sec
        rts
@first  lda npg
        bne @ok
@ok     clc
        rts

; colmask  the page's colours' low four bits alone (tools/petscii.py's)
colmask lda #<pgk
        sta p1
        lda #>pgk
        sta p1+1
        ldx #4                  ; (1,024: the 24 past them too)
        ldy #0
@m      lda (p1),y
        and #15
        sta (p1),y
        iny
        bne @m
        inc p1+1
        dex
        bne @m
        rts

; ------------------------------------------------------------
; a text file's bytes, a page at a time (the rules: the top of this
; file, and tools/petscii.py's seq_screens the same)
;   txnew    a page begun: spaces, in the colour now
;   txbyte   a byte of the file
;   txclose  the page ended: added, if anything is on it
; ------------------------------------------------------------
txnew   lda #<pgc
        sta p1
        sta rp
        lda #>pgc
        sta p1+1
        sta rp+1
        ldx #4                  ; (the codes' 1,024: spaces)
        ldy #0
        lda #$20
@c      sta (p1),y
        iny
        bne @c
        inc p1+1
        dex
        bne @c
        ldx #4                  ; (the colours': pgk follows)
        lda tcol
@k      sta (p1),y
        iny
        bne @k
        inc p1+1
        dex
        bne @k
        stx trow
        stx tcl
        stx tused
        rts

txclose lda tused
        beq @x
        jsr pgdone
@x      rts

txbyte  cmp #13
        bne @n13
        lda trow                ; a line's end: a 26th starts the next page
        cmp #25
        bcc @cr
        jsr txclose
        jsr txnew
@cr     jsr txcolp              ; the rest of the row in the colour now
        ldy tcl
        lda tcol
@f      cpy #40
        bcs @fe
        sta (p1),y
        iny
        bne @f
@fe     lda rp                  ; the next row
        clc
        adc #40
        sta rp
        bcc @r1
        inc rp+1
@r1     inc trow
        lda #0
        sta tcl
        sta trvs
        lda #1
        sta tused
        rts
@n13    cmp #$93                ; CLR: the next page
        bne @n93
        jsr txclose
        jmp txnew
@n93    cmp #$12                ; RVS ON and OFF
        bne @n12
        lda #$80
        sta trvs
        rts
@n12    cmp #$92
        bne @n92
        lda #0
        sta trvs
        rts
@n92    ldx #15                 ; a colour's code
@ck     cmp ckeys,x
        beq @col
        dex
        bpl @ck
        cmp #$20                ; a character, as a screen code
        bcc @x                  ; (another control code: nothing)
        cmp #$40
        bcc @ch                 ; $20-$3f as they are
        cmp #$60
        bcs @c6
        sec
        sbc #$40                ; $40-$5f: less $40
        bcs @ch
@c6     cmp #$80
        bcs @c8
        sec
        sbc #$20                ; $60-$7f: less $20
        bcs @ch
@c8     cmp #$a0
        bcc @x                  ; ($80-$9f: control codes)
        cmp #$c0
        bcs @cc
        sec
        sbc #$40                ; $a0-$bf: less $40
        bcs @ch
@cc     cmp #$ff
        bne @cf
        lda #$5e
        bne @ch
@cf     sec
        sbc #$80                ; $c0-$fe: less $80
@ch     ora trvs
        pha
        lda trow                ; on a 26th row: the next page first
        cmp #25
        bcc @pl
        jsr txclose
        jsr txnew
@pl     ldy tcl
        cpy #40
        bcs @drop               ; (past column 39: dropped)
        pla
        sta (rp),y
        jsr txcolp
        ldy tcl
        lda tcol
        sta (p1),y
        inc tcl
        lda #1
        sta tused
        rts
@drop   pla
        lda #1
        sta tused
@x      rts
@col    txa
        sta tcol
        rts
; PETSCII's colour codes, in the order of the colours they give (0-15)
ckeys   byte $90,$05,$1c,$9f,$9c,$1e,$1f,$9e,$81,$95,$96,$97,$98,$99,$9a,$9b

; txcolp  p1: the row's colours (its codes' $400 on)
txcolp  lda rp
        sta p1
        lda rp+1
        clc
        adc #4
        sta p1+1
        rts

; ------------------------------------------------------------
; pgdone  the page at pgc and pgk added: the first one kept as the
; module's screen; packed after the others (a row's codes, then its
; colours, 25 times)
;   out:  c set, full 1: no room for it (not added)
; ------------------------------------------------------------
pgdone  lda npg
        cmp #maxpg
        bcc @fx2
        jmp @full
@fx2
        lda pk
        sta pks
        sec
        sbc #<pbuf
        ldx npg
        sta ptl,x
        lda pk+1
        sta pks+1
        sbc #>pbuf
        sta pth,x
        lda #<pgc
        sta src
        lda #>pgc
        sta src+1
        lda #25
        sta t7
@r      jsr packrow             ; the row's codes
        lda src+1
        pha
        clc
        adc #4                  ; ... and its colours
        sta src+1
        jsr packrow
        pla
        sta src+1
        lda src
        clc
        adc #40
        sta src
        bcc @n
        inc src+1
@n      dec t7
        bne @r
        lda npg
        bne @add
        ldx #0                  ; the first page: the module's screen (its
@c      lda pgc,x               ; codes its screen part, its colours in its
        sta p0c,x               ; main part), and the others' character set
        lda pgc+$100,x
        sta p0c+$100,x
        lda pgc+$200,x
        sta p0c+$200,x
        lda pgc+$300,x
        sta p0c+$300,x
        lda pgk,x
        sta p0k,x
        lda pgk+$100,x
        sta p0k+$100,x
        lda pgk+$200,x
        sta p0k+$200,x
        lda pgk+$300,x
        sta p0k+$300,x
        inx
        bne @c
        lda want
        sta pd018
        lda inlen               ; ... and its file's name the module's
        sta prglen
        tax
@nm     dex
        lda inbuf,x
        sta prgname,x
        txa
        bne @nm
        lda pdev
        sta prgdev
@add    inc npg
        jsr fits
        bcc @ok
        dec npg                 ; no room: not this one
        lda pks
        sta pk
        lda pks+1
        sta pk+1
        lda npg
        bne @full
        sta pd018
@full   lda #1
        sta full
        sec
        rts
@ok     inc added
        clc
        rts

; usage  the bytes the pages take in the module: 2, a word a page, their
; packed data (a low, x high)
usage   lda pk
        sec
        sbc #<pbuf
        sta t0
        lda pk+1
        sbc #>pbuf
        sta t1
        lda npg
        asl a                   ; (64 at most: no carry)
        adc #2
        adc t0
        tay
        lda t1
        adc #0
        tax
        tya
        rts

; fits  c set if the pages take more than the room there is
fits    jsr usage
        sta t0
        lda room
        cmp t0
        txa
        sta t1
        lda room+1
        sbc t1
        bcc @no
        clc
        rts
@no     sec
        rts

; pclear  no pages
pclear  lda #0
        sta npg
        sta pd018
        sta prglen
        lda #<pbuf
        sta pk
        lda #>pbuf
        sta pk+1
        rts

; ------------------------------------------------------------
; packrow  the 40 bytes at src packed to pk on: a run of three or more
; alike as 128 + its length - 1 and the byte; what lies between runs as
; its length - 1 and the bytes as they are (tools/petscii.py's pack_row)
;   uses: a, x, y, t0, t1, pi, plit, plp
; ------------------------------------------------------------
packrow lda #0
        sta pi
        sta plit
@lp     ldy pi
        cpy #40
        bcs pflush
        lda (src),y
        sta t0                  ; the byte, and how many of it follow on
        ldx #0
@rn     iny
        inx
        cpy #40
        bcs @re
        lda (src),y
        cmp t0
        beq @rn
@re     cpx #3
        bcc @lit
        sty pi                  ; a run: past it
        stx t1
        jsr pflush
        lda t1
        clc
        adc #$7f
        jsr pput
        lda t0
        jsr pput
        jmp @lp
@lit    lda plit                ; a byte as it is: in the token open, or a new one
        bne @l1
        lda pk
        sta plp
        lda pk+1
        sta plp+1
        lda #0                  ; (its length: filled in at its end)
        jsr pput
@l1     lda t0
        jsr pput
        inc plit
        inc pi
        jmp @lp

; pflush  the token of bytes as they are, if one is open, ended
pflush  lda plit
        beq @x
        sec
        sbc #1
        ldy #0
        sta (plp),y
        sty plit
@x      rts

; pput  a to the packed data (not past the buffer's end: fits says no
; long before)
pput    ldy pk+1
        cpy #>pbend
        bcs @x
        ldy #0
        sta (pk),y
        inc pk
        bne @x
        inc pk+1
@x      rts

; ------------------------------------------------------------
; acount  3: the counter's place on every page: its row (return: none)
; and its first digit's column
; ------------------------------------------------------------
acount  lda #$ff
        sta crow
        ldx #<q_crow
        ldy #>q_crow
        jsr print
        lda #3
        jsr readline
        lda inlen
        beq @x
        jsr innum
        bcs acount
        cmp #25
        bcs acount
        sta crow
@col    lda ccol
        ldx #<q_ccol
        ldy #>q_ccol
        jsr asknum
        bcs @col
        cmp #38
        bcs @col
        sta ccol
@x      clc
        rts

; asecs  4: the seconds a page shows before the next comes by itself
asecs   lda secs
        ldx #<q_secs
        ldy #>q_secs
        jsr asknum
        bcs asecs
        sta secs
        clc
        rts

; ------------------------------------------------------------
; ashow  s: the pages as the module shows them, one after another: a
; key for the next, the back arrow or after the last: the menu
;   out:  c set: something said (no pages)
; ------------------------------------------------------------
ashow   lda npg
        bne @go
        lda #6
        jsr ptitle
        ldx #<tx_nopg
        ldy #>tx_nopg
        jmp say
@go     lda #0
        sta t6
@pg     jsr dark                ; a page: its packed data, unpacked to the
        ldx t6                  ; screen, off while it goes in (swap.asm)
        lda ptl,x
        clc
        adc #<pbuf
        sta src
        lda pth,x
        adc #>pbuf
        sta src+1
        lda #<$0400
        sta p1
        lda #>$0400
        sta p1+1
        lda #25
        sta t7
@r      jsr unrow               ; a row's codes
        lda p1+1
        clc
        adc #$d4                ; ... its colours ($d800 - $0400 on)
        sta p1+1
        jsr unrow
        lda p1+1
        sec
        sbc #$d4
        sta p1+1
        lda p1
        clc
        adc #40
        sta p1
        bcc @n
        inc p1+1
@n      dec t7
        bne @r
        jsr bottom
        lda pbord
        sta $d020
        lda pbgc
        sta $d021
        ldx #$15                ; upper case, or lower
        lda pd018
        cmp #$f4
        beq @u
        ldx #$17
@u      stx $d018
        jsr lit
@k      jsr getin
        beq @k
        cmp #$5f                ; the back arrow: enough
        beq @x
        inc t6
        lda t6
        cmp npg
        bcc @pg
@x      clc
        rts

; unrow  the next 40 bytes of the packed data at src to (p1), columns
; 0-39, as the module unpacks them: (src),y is the next packed byte all
; through, y the column
;   uses: a, x, y, t0
unrow   ldy #0
@tok    lda (src),y
        inc src
        bne @t
        inc src+1
@t      tax
        bmi @run
@lit    lda (src),y
        sta (p1),y
        iny
        dex
        bpl @lit
        bmi @nx
@run    and #$7f
        sta t0
        tax
        lda (src),y
        inc src
        bne @r
        inc src+1
@r      sta (p1),y
        iny
        dex
        bpl @r
        lda src
        clc
        sbc t0
        sta src
        bcs @nx
        dec src+1
@nx     cpy #40
        bcc @tok
        lda src
        clc
        adc #40
        sta src
        bcc @x
        inc src+1
@x      rts

; ------------------------------------------------------------
; awrite  return: the module, written: its main part with the pages'
; settings in it (the first page's border, background, character set
; and colours; the counter; no message) and the pages after its code,
; the first page's codes as its screen's part, its relocations as they
; were
;   out:  c set (something said)
; ------------------------------------------------------------
awrite  lda mok
        bne @m
        ldx #<tx_needm
        ldy #>tx_needm
        jmp say
@m      lda npg
        cmp #2
        bcs @go
        ldx #<tx_two
        ldy #>tx_two
        jmp say
@go     lda pbord               ; the settings
        sta m_set
        lda pbgc
        sta m_set+1
        lda pd018
        sta m_set+2
        lda m_set+3             ; the flags: the screech as it was, pages, the counter
        and #4
        ora #8
        ldx crow
        bmi @nf
        ora #1
@nf     sta m_set+3
        ldx #0                  ; the first page's colours
@c      lda p0k,x
        sta m_col,x
        lda p0k+$100,x
        sta m_col+$100,x
        lda p0k+$200,x
        sta m_col+$200,x
        inx
        bne @c
@c3     lda p0k+$300,x
        sta m_col+$300,x
        inx
        cpx #$e8
        bcc @c3
        lda #24                 ; no message: row 24, 2 pixels a frame
        sta m_ext
        lda #2
        sta m_ext+1
        lda #0                  ; the counter's place: 40 x row + column
        sta m_ext+2
        sta m_ext+3
        sta m_ext+4             ; (the message's length)
        sta m_ext+5
        ldx crow
        bmi @np
        lda ccol
        sta m_ext+2
@pm     cpx #0
        beq @np
        lda m_ext+2
        clc
        adc #40
        sta m_ext+2
        bcc @p1
        inc m_ext+3
@p1     dex
        jmp @pm
@np     lda #$20                ; the space, the digit 0
        sta m_ext+6
        lda #$30
        sta m_ext+7
        lda #35                 ; the loader's share of the cpu
        sta mbuf+14
        jsr usage               ; the main part's length now: its code, the pages
        clc
        adc clen
        sta mlen
        txa
        adc clen+1
        sta mlen+1
        lda mlen                ; ... and its end: the memory it claims
        clc
        adc maddr
        sta mbuf+10
        lda mlen+1
        adc maddr+1
        sta mbuf+11
        ldy #2                  ; the first page's name: its own ending off,
        ldx prglen              ; a .pet's or a .seq's
        cpx #5
        bcc @wo
        lda prgname-3,x
        cmp #'p'
        bne @wo
@wp     lda tx_pet,y
        sta wold+1,y
        dey
        bpl @wp
        bmi @wq
@wo     lda tx_seq,y
        sta wold+1,y
        dey
        bpl @wo
@wq     ldx #<q_out
        ldy #>q_out
        jsr wname
        jsr wcreate
        bcc @w
        rts
@w      ldx #3
        jsr chkout
        lda maddr               ; the main part: its address and length
        jsr chrout
        lda maddr+1
        jsr chrout
        lda mlen
        jsr chrout
        lda mlen+1
        jsr chrout
        lda clen                ; its bytes up to the pages
        sta cnt
        lda #<mbuf
        ldx #>mbuf
        ldy clen+1
        jsr wrblk
        lda npg                 ; the pages: how many, the seconds
        jsr chrout
        lda secs
        jsr chrout
        lda npg                 ; a word a page: 2 + 2 a page + its place
        asl a
        adc #2
        sta t2
        ldx #0
@t      stx t3
        lda ptl,x
        clc
        adc t2
        php
        jsr chrout
        plp
        ldx t3
        lda pth,x
        adc #0
        jsr chrout
        ldx t3
        inx
        cpx npg
        bcc @t
        lda pk                  ; their packed data
        sec
        sbc #<pbuf
        sta cnt
        lda pk+1
        sbc #>pbuf
        tay
        lda #<pbuf
        ldx #>pbuf
        jsr wrblk
        lda #$00                ; the screen's part: $bc00, 1,000 bytes
        jsr chrout
        lda #$bc
        jsr chrout
        lda #<1000
        jsr chrout
        lda #>1000
        jsr chrout
        lda #<1000
        sta cnt
        lda #<p0c
        ldx #>p0c
        ldy #>1000
        jsr wrblk
        lda rlen                ; its relocations, as they were
        sta cnt
        lda #<rbuf
        ldx #>rbuf
        ldy rlen+1
        jsr wrblk
        jsr wclose
        sec
        rts

; ---- texts ----
        incasm "pageshd.asm"    ; (tx_head: tools/c64build.py)
tx_bye  text "bye.",13,0
tl1     text "module    ",0
tl2     text "pages     ",0
tl3     text "counter   ",0
tl4     text "seconds   ",0
tl5     text "write the module",0
tl6     text "show the pages",0
tl7     text "@ disk",0
tx_pgs  text ": ",0
tx_of   text " of ",0
tx_bytes text " bytes",0
tx_crow text "row ",0
tx_ccol text ", column ",0
tx_stick text "the stick alone",0
tx_apage text " a page",0
tx_mkeys text 155,"1-4: change  s: show  c: clear pages",13,"@: disk  q: quit",13,"return: write the module",30,0
tx_ttl  text 147,154,18," ",0   ; cleared; light blue, reverse
tx_ttle text 146,30,13,0        ; (off, green, the next row)
tx_anyk text 155,"press any key",30,0
q_ddrive text "drive [",0
tx_ask  text "]? ",0
q_file  text "its file name ($: files, @: disk)? ",0
q_mdrive text "a petscii screen's module to build on",13,"(petscii.lm, or one petscii-lm made).",13,"its drive [",0
q_pdrive text "a file of pages to add: a .pet screen",13,"or a text file. its drive [",0
tx_reading text "reading it...",13,0
tx_notlm text "not a petscii screen's module (.lm)",13,0
tx_old  text "that petscii-load can't show pages:",13,"it is from before this release",13,0
tx_font text "it has a font of its own: pages are",13,"in the c64's own",13,0
tx_haspg text "it has pages already: build on the",13,"module it was made from",13,0
tx_mok  text "a petscii-load that shows pages: ok",13,0
tx_gone text "ok. the pages don't fit it: cleared",13,0
tx_needm text "choose the module first (1)",13,0
tx_short text "the file ended early, or runs on:",13,"not a .pet file",13,0
tx_set  text "it is in the other character set",13,"(upper case, or lower and upper):",13,"every page is in the first one's",13,0
tx_added text "pages added: ",0
tx_full text "no room for more: the rest left out",13,0
tx_two  text "two pages at least (2)",13,0
tx_nopg text "no pages yet (2)",13,0
q_crow  text "a block counter's row (return: no)? ",0
q_ccol  text "its first digit's column [",0
q_secs  text "seconds a page shows before the next",13,"comes by itself (0: the stick alone)",13,"[",0
q_out   text "the module's name [",0
tx_pet  text "pet"
tx_seq  text "seq"
wold    text ".seq"                 ; (wfile.asm: the name's ending (or .pet: awrite), and the new one)
wnew    byte 3
        text ".lm"
codeend
