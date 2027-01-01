; ------------------------------------------------------------
; setup.asm  -  SlopLoad 64's module and tune, read from disk and
; checked; then what goes on the tape with the program (prepare): the
; module, or the show module placed for the tune alone; the tune placed;
; the header bytes; the claims. tools/c64model.py's setup() is the
; reference: the same rules, the same choices.
; ------------------------------------------------------------

; ---- the files chosen ----
gok     = dnum+1                ; a game read and checked ($033a)
gdev    byte 8
gnlen   byte 0
gname   byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
mok     = gok+1                 ; a tune (1), or one refused (2: mwhy)
mdev    byte 8
mnlen   byte 0
mname   byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
hpool   = mearly+1              ; the high pool holds: 0 nothing, 1 the game,
                                ; 2 the game a VIC bank down (gmove)

; ---- the game (in the high pool) ----
gnp     byte 0                  ; its parts (the main one first)
gpal    byte 0,0,0,0            ; each part's address, length, place in the pool
gpah    byte 0,0,0,0
gpll    byte 0,0,0,0
gplh    byte 0,0,0,0
gppl    byte 0,0,0,0
gpph    byte 0,0,0,0
gclml   byte 0                  ; the main part's claim's end
gclmh   byte 0
gjit    byte 0
gshr    byte 0
gbord   byte 0                  ; its header's +27: bit 0 it leaves the border
                                ; to the loader (the lines on through it), bit 1
                                ; it makes effects on voice 3 (SlopLoad's player)
gentry  word 0,0,0              ; init, frame, stop
grel    word 0                  ; its relocations' place in the pool (high 0: none)
grln    word 0                  ; ... their length
gflen   word 0                  ; its file's length
gorig   byte 0,0,0,0,0,0,0,0,0  ; its header's +16 to +24, as read
gsum    word 0                  ; its parts' bytes, summed (sumb)
fsum    word 0                  ; ... the sum while it's made

; ---- the tune (in the music pool) ----
mkind   byte 0                  ; 2: a prepared .slm
morig   word 0                  ; where it plays, as its file has it (pltune
                                ; starts there); then a .slm's bytes 4 to 51 as
mload   word 0                  ; they are (ldslm): where it plays,
mlen    word 0
minit   word 0
mplay   word 0
ma      byte 0                  ; init's a: the song - 1
mslmf   byte 0                  ; the file's flags (8: it can move)
mppal   word 0                  ; time between play calls (1/64 lines): PAL
mpntsc  word 0                  ; ... NTSC
mcyc    word 0                  ; its longest play call, cycles
mzp     byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
mnrel   = $03ee                 ; a prepared tune's relocations (at mrel): 0 can't
                                ; move (2; past c2ins)
mwhy    byte 0                  ; why it was refused (a reason number)
mwhya   word 0                  ; ... and the address in it
mpool   = mpoolp*256            ; the tune's bytes: mpool + its offset in its page

; ------------------------------------------------------------
; ldgame  the game fdev/fname read into the high pool and checked: its
; parts, entry points, claim, jitter and share, and where its
; relocations are (MODULES.md, "A module that moves")
;   out:  c set if it can't be (said); gok (as it was, and the pool, if
;         nothing of the file was read); gsum
;   note: hplen, the bytes in the pool, is only set when some of them are
;         new: the music first's player goes after them (mfirst, toshow)
; ------------------------------------------------------------
ldgame  jsr sp1
        word hpbase
        lda #<hpmax
        sta fmax
        lda #>hpmax
        sta fmax+1
        jsr fload
        bcc @r
        lda flen
        ora flen+1
        beq @x
@r      lda flen
        sta hplen
        lda flen+1
        sta hplen+1
        lda #0
        sta gok
        sta gmvd
        sta hpool
        bcc @rd
@x      rts
@rd     inc hpool

; gparse  ... the module in the pool (hplen bytes) parsed: its fields
; (gmvd 1: moved a VIC bank down, gmove's: its claim to the end $c000)
gparse  jsr sp1                 ; the parts: address, length, bytes
        word hpbase
        lda hplen               ; t4/t5: the file's end in the pool
        sta gflen
        clc
        adc #<hpbase
        sta t4
        lda hplen+1
        sta gflen+1
        adc #>hpbase
        sta t5
        lda #0
        sta gnp
        sta grel+1
@p      lda t4                  ; at the end? (under 4 bytes left: a file
        sec                     ; read to the pool's end, flong)
        sbc p1
        tax
        lda t5
        sbc p1+1
        bne @in
        cpx #4
        bcs @in
        jmp @end
@in     ldy #1                  ; at $0000: its relocations, last
        jsr hget
        dey
        sta t0
        jsr hget
        ora t0
        bne @pa
        ldy #2
        jsr hget
        sta grln
        iny
        jsr hget
        sta grln+1
        lda p1                  ; (the rest of the file: theirs)
        clc
        adc #4
        sta grel
        lda p1+1
        adc #0
        sta grel+1
        lda flong
        bne @nr
        lda grel                ; as many as it says, to the file's end? (one
        clc                     ; cut short in them was moved by what the pool
        adc grln                ; had after it)
        tax
        lda grel+1
        adc grln+1
        cmp t5
        bne @bd
        cpx t4
        beq @end
@bd     jmp @bad
@nr     lda #0                  ; (not all read: none)
        sta grel+1
        beq @end
@pa     ldx gnp
        cpx #4
        bcs @bd
        ldy #0
        jsr hget
        sta gpal,x
        iny
        jsr hget
        sta gpah,x
        iny
        jsr hget
        sta gpll,x
        iny
        jsr hget
        sta gplh,x
        lda p1                  ; its bytes
        clc
        adc #4
        sta p1
        sta gppl,x
        lda p1+1
        adc #0
        sta p1+1
        sta gpph,x
        lda p1                  ; past them
        clc
        adc gpll,x
        sta p1
        lda p1+1
        adc gplh,x
        sta p1+1
        bcs @bd
        inc gnp
        lda t4                  ; within the file?
        cmp p1
        lda t5
        sbc p1+1
        bcc @bd
        jmp @p
@end    lda gmvd                ; its parts' bytes summed (as the file has
        bne @sm                 ; them)
        sta fsum
        sta fsum+1
        lda p1
        sta t6
        lda p1+1
        sta t7
        jsr sp1
        word hpbase
        ldy #0
@su     jsr hget
        jsr sumb
        inc p1
        bne @s1
        inc p1+1
@s1     lda p1
        cmp t6
        lda p1+1
        sbc t7
        bcc @su
        lda fsum
        sta gsum
        lda fsum+1
        sta gsum+1
@sm     lda gnp                 ; the main part: PLG1, 32 bytes or more
        beq @b2
        lda gplh
        bne @l
        lda gpll
        cmp #32
        bcc @b2
@l      jsr mainp1
        ldy #3
@m      jsr hget
        cmp plgmagic,y
        beq @bq8
@b2     jmp @bad
@bq8    dey
        bpl @m
        ldy #4                  ; init, frame, stop
@e      jsr hget
        sta gentry-4,y
        iny
        cpy #10
        bcc @e
        jsr hget                ; +10: the claim's end (0: to $10000)
        sta gclml
        iny
        jsr hget
        sta gclmh
        iny
        jsr hget                ; +12: jitter (0: 48)
        bne @j
        lda #48
@j      sta gjit
        cmp #65
        bcc @bq9
        jmp @jit
@bq9
        ldy #14                 ; +14: share (0: 35)
        jsr hget
        bne @s
        lda #35
@s      sta gshr
        ldy #27                 ; +27: the border, the effects
        jsr hget
        sta gbord
        ldy #16                 ; the music fields as the file has them
@go     jsr hget
        sta gorig-16,y
        iny
        cpy #25
        bcc @go
        lda gpal                ; the claim: at least the main part's end
        clc
        adc gpll
        sta t0
        lda gpah
        adc gplh
        sta t1
        bcs @full
        lda gclml
        ora gclmh
        beq @full
        lda gclml
        cmp t0
        lda gclmh
        sbc t1
        bcs @cl
        lda t0
        sta gclml
        lda t1
        sta gclmh
        jmp @cl
@full   ldx #<$ffff             ; (to the end: past the loader's vectors;
        lda #>$ffff             ; moved a bank down, to $c000)
        ldy gmvd
        beq @f2
        ldx #0
        lda #$c0
@f2     stx gclml
        sta gclmh
@cl     jsr gclaims             ; clear of the loader's memory?
        lda #<lmcl
        sta lov1
        lda #>lmcl
        sta lov1+1
        lda #<lldr
        sta lov2
        lda #>lldr
        sta lov2+1
        jsr lovl
        bcs @ldr
@ok     lda #1
        sta gok
        clc
        rts
@bad    jsr prsec
        word tx_notlm
@jit    jsr prsec
        word tx_gjit
@ldr    jsr prsec
        word tx_gldr
plgmagic byte $50,$4c,$47,$31   ; "PLG1"
tx_notlm text "not a module (.lm)",13,0
tx_gjit  text "its jitter is over 64: the loader can't",13,0
tx_gldr  text "it needs the loader's memory",13,0

; sumb  the byte a into fsum: turned a bit to the left, a added
;   uses: a
sumb    asl fsum
        rol fsum+1
        adc fsum
        sta fsum
        bcc @x
        inc fsum+1
@x      rts

hplen   = mnrel+2               ; (2) the high pool's bytes in use (ldgame)

; gclaims  lmcl: the game's claims, the main part to its claim's end,
; the others as they are; gcmv 1: as they would be a VIC bank down (its
; fields kept): each at $c000 or above $4000 lower (to the end, $ffff:
; $c000), gself one if one is on another
gclaims lda #0
        sta lmcl
        sta gself
        ldx #0
@p      cpx gnp
        bcs @x
        lda gpal,x
        sta t0
        lda gpah,x
        sta t1
        txa
        bne @o
        lda gclml               ; the main part
        sta t2
        lda gclmh
        sta t3
        jmp @a
@o      lda gpal,x
        clc
        adc gpll,x
        sta t2
        lda gpah,x
        adc gplh,x
        sta t3
        bcs @ff                 ; (to $10000 or past it: 0 on, clear of
        ora t2                  ; everything. $ffff: on the cpu's vectors)
        bne @a
@ff     lda #$ff
        sta t2
        sta t3
@a      lda gcmv
        beq @in
        lda t1
        cmp #$c0
        bcc @sf
        sbc #$40
        sta t1
        lda t2
        and t3
        cmp #$ff
        bne @m
        lda #0
        sta t2
        sta t3
@m      lda t3
        sec
        sbc #$40
        sta t3
@sf     lda #<lmcl
        ldy #>lmcl
        jsr rovl
        bcc @in
        inc gself
@in     stx t6
        lda #<lmcl
        ldy #>lmcl
        jsr ladd
        ldx t6
        inx
        bne @p
@x      rts

; ------------------------------------------------------------
; ldmus  the tune fdev/fname: a .sid (checked by a trial run) or a .slm
; (prepared on the pc), its bytes to the music pool
;   out:  c set if it can't be read; mok 1 (fine) or 2 (refused: mwhy,
;         said)
; ------------------------------------------------------------
ldmus   jsr sp1
        word stage
        lda #<stagemax
        sta fmax
        lda #>stagemax
        sta fmax+1
        jsr fload
        bcc @r
        lda flong               ; too long to read: refused as over 4 KB
        beq @e                  ; (not read: the one before stays)
        lda #r_long
        bne mrefuse
@e      rts
@r      lda #0
        sta mok
        sta mnrel
        sta mnrel+1
        sta mnws
        ldx #31
@z      sta mzp,x
        sta mtitle,x
        dex
        bpl @z
        ldx #2                  ; what is it?
@m      lda stage+1,x
        cmp sidmagic,x
        bne @nsd
        dex
        bpl @m
        lda stage
        ldx #r_sid              ; a .sid: SID-SLM makes it a .slm
        cmp #$50                ; "PSID"
        beq @no
        ldx #r_rsid
        cmp #$52                ; "RSID"
        beq @no
@nsd    ldx #2
@m2     lda stage,x
        cmp slmmagic,x
        bne @not
        dex
        bpl @m2
        lda stage+3
        cmp #$32
        beq ldslm
        ldx #r_slm1
        cmp #$31                ; SLM1: before play times were cycles
        beq @no
@not    ldx #r_notmus
@no     txa
        jmp mrefuse
sidmagic byte $53,$49,$44       ; "SID"
slmmagic byte $53,$4c,$4d       ; "SLM"

; mrefuse  the tune refused for reason a (mwhya: the address, if any):
; said; mok 2, c clear
mrefuse sta mwhy
        lda #2
        sta mok
        jsr prwhy
        clc
        rts

; mtoolong  c set (refused: said) if the tune is over 4096 bytes
mtoolong
        lda mlen+1
        cmp #$10
        bcc @ok
        bne @long
        lda mlen
        beq @ok
@long   lda #r_long
        jsr mrefuse
        sec
        rts
@ok     clc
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
tomusp  jsr musp1
        jmp copyn
; musp1  p1 the tune's bytes in the pool, t2/t3 their length; matmus  mat
; where it plays; mainp1  p1 the module's main part in its pool
musp1   lda mload
        sta p1
        lda #>mpool
        sta p1+1
        lda mlen
        sta t2
        lda mlen+1
        sta t3
        rts
matmus  lda mload
        sta mat
        lda mload+1
        sta mat+1
        rts
shlen   lda #<showlen          ; (t2/t3 the show module's length)
        sta t2
        lda #>showlen
        sta t3
        rts
mainp1  lda gppl
        sta p1
        lda gpph
        sta p1+1
        rts

; ------------------------------------------------------------
; ldslm  a prepared tune (.slm, version 2) at stage: its fields, its
; relocations to mrel, its bytes to the music pool
; ------------------------------------------------------------
ldslm   lda #2
        sta mkind
        ldx #47                 ; load, length, init, play, the song (a), its
@h      lda stage+4,x           ; flags, the play times, the longest call, zero
        sta mload,x             ; page
        dex
        bpl @h
        jsr mtoolong
        bcc @l
        clc
        rts
@l      lda mload
        sta morig
        lda mload+1
        sta morig+1
        lda ma                  ; (its song past 128: a module's no music)
        bmi @bad1
        lda mppal               ; no time between its calls?
        ora mppal+1
        beq @bad1
        lda mpntsc
        ora mpntsc+1
        beq @bad1
        lda mload               ; past $ffff?
        clc
        adc mlen
        tax
        lda mload+1
        adc mlen+1
        bcc @in
        bne @bad1
        txa
        bne @bad1
@in     ldx #0                  ; its init in it?
        jsr intune
        bcs @bad1
        lda stage+52            ; workspace: count, then (from, to) words
        cmp #17
        bcc @bq10
@bad1   jmp @bad
@bq10
        sta mnws
        asl a
        asl a
        tax
        beq @w0
@w      lda stage+52,x
        sta mws-1,x
        dex
        bne @w
@w0     ldx #2                  ; its play routine: in it too, or in its
        jsr intune              ; workspace (its init builds it there)
        bcc @pl
        lda mplay
        sta t0
        ldx mplay+1
        beq @zp
        stx t1
        adc #0                  ; (c set: + 1)
        sta t2
        txa
        adc #0
        sta t3
        jsr rovlw
        bcs @pl
        bcc @bad1
@zp     lsr a                   ; ... or in the zero page it lists (a bit an
        lsr a                   ; address)
        lsr a
        tax
        lda t0
        and #7
        tay
        lda mzp,x
@zb     lsr a
        dey
        bpl @zb
        bcc @bad1
@pl     lda mnws                ; p2: past them
        asl a
        asl a
        adc #<(stage+53)        ; (c clear: 16 at most)
        sta p2
        lda #>(stage+53)        ; (stage's low byte is 0)
        sta p2+1
        ldy #0                  ; relocations: a count, then words
        lda (p2),y
        sta mnrel
        iny
        lda (p2),y
        sta mnrel+1
        cmp #2                  ; (512 at most: that or none)
        bcs @nr
        lda mslmf               ; (flag 8: it can move)
        and #8
        bne @rk
@nr     lda #0                  ; (listed but not to be moved)
        sta mnrel
        sta mnrel+1
@rk     ldy #0                  ; skip the count; copy the words
        lda (p2),y
        sta t2
        iny
        lda (p2),y
        sta t3
        lda p2
        clc
        adc #2
        sta p2
        bcc @r0
        inc p2+1
@r0     lda mlen                ; more than the tune has bytes? (32,768 of
        cmp t2                  ; them are 65,536 bytes: none, as this counts:
        lda mlen+1              ; a file cut short was taken)
        sbc t3
        bcc @bad
        asl t2                  ; (bytes)
        rol t3
        lda mnrel
        ora mnrel+1
        beq @skip
        jsr mgaps
        bcc @bad
@skip   lda p2                  ; past them
        clc
        adc t2
        sta p2
        lda p2+1
        adc t3
        sta p2+1
        ldy #0                  ; its name (32), author, released
@n      lda (p2),y
        jsr asc2pet
        sta mtitle,y
        iny
        cpy #32
        bcc @n
        lda p2
        clc
        adc #96
        sta p2
        bcc @d
        inc p2+1
@d      lda p2                  ; its bytes all there? (a file cut short: what
        clc                     ; was left in the scratch went on the tape)
        adc mlen
        sta t0
        lda p2+1
        adc mlen+1
        sec                     ; (stage's low byte is 0)
        sbc #>stage
        sta t1
        lda flen
        cmp t0
        lda flen+1
        sbc t1
        bcc @bad
        lda mlen
        ora mlen+1
        beq @bad
        jsr tomusp              ; the bytes
        lda #1
        sta mok
        clc
        rts
@bad    lda #r_notmus
        jmp mrefuse

; ------------------------------------------------------------
; the reasons a tune is refused, said by prwhy
; ------------------------------------------------------------
r_notmus = 1
r_rsid  = 2
r_sid   = 3                     ; a .sid: SID-SLM makes it a .slm
r_long  = 5
r_slm1  = 6
r_zp    = 9                     ; (beside a game)
r_rate  = 10
r_cyc   = 11
r_ingame = 12
r_noroom = 13
r_ldmem = 14
r_share = 15
nwhy    = 16

; prwhy  "refused: " and mwhy's reason (and its address, where it has
; one); prwhy2 the reason alone, no new line (the menu's)
prwhy   jsr pri
        word tx_refused
        jsr prwhy2
        jmp prcr
prwhy2  ldx mwhy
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
        jsr prsp
        lda mwhya
        ldx mwhya+1
        jmp prhex4
@nl     rts
tx_refused text "refused: ",0

; ------------------------------------------------------------
; reason texts (prwhy), and whether one has an address to show
; ------------------------------------------------------------
whylo   byte <rsn0,<rsn1,<rsn2,<rsn3,<rsn0,<rsn5,<rsn6,<rsn0,<rsn0,<rsn9,<rsn10,<rsn11,<rsn12,<rsn13,<rsn14,<rsn15
whyhi   byte >rsn0,>rsn1,>rsn2,>rsn3,>rsn0,>rsn5,>rsn6,>rsn0,>rsn0,>rsn9,>rsn10,>rsn11,>rsn12,>rsn13,>rsn14,>rsn15
whyadr  byte 0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0
rsn0      text "?",0
rsn1      text "not a .slm",0
rsn2      text "rsid: takes interrupts",0
rsn3      text "a .sid: sid-slm makes the .slm",0
rsn5      text "over 4096 bytes",0
rsn6      text "old .slm: prepare again",0
rsn9      text "the module's zero page",0
rsn10     text "modules play 50 a second",0
rsn11     text "too slow beside a module",0
rsn12     text "in the module's memory",0
rsn13     text "no room beside the show module",0
rsn14     text "in the loader's memory",0
rsn15     text "too much cpu for loading",0

; ------------------------------------------------------------
; range lists: a count, then (lo, hi exclusive) word pairs
; ------------------------------------------------------------
lldr    byte 2                  ; the loader's: no game there
        word $0000,$0800,$fffa,$ffff
lbusy   byte 3                  ; ... and i/o: no tune there
        word $0000,$0800,$d000,$e000,$fffa,$ffff
lbusyws byte 5                  ; a tune's workspace: not these (tunechk:
        word $0000,$0200        ; to $0259 with a module, its scratch;
        word $0378,$0400        ; the chain's switch, with one; the loader's
        word $02f9,$0300        ; exit, stage 1's last bytes)
        word $0400,$0800,$fffa,$ffff
; the lists past the program, after a tune's relocations (lsts, files.asm;
; a count, then lo/hi pairs: 4 bytes an entry); bsave (chain.asm) after
; the KERNAL header
lban    = lsts                  ; place_show's: loader, i/o (3), the tune (17),
                                ; the modules (8): 28
lmus    = lban+1+4*28           ; the tune and its workspace (17)
lclaim  = lmus+1+4*17           ; the claims: the program there loads after (26:
maxclaim = 26                   ; the modules' 8, the tune's 17, one spare)
lmcl    = lclaim+1+4*maxclaim   ; the game's claims: a module's 4 at most, and a
                                ; chain's second module's 4 beside them (8)
lbcl    = lmcl+1+4*8            ; the chain's second's (chain.asm): 8
bhdr    = lbcl+1+4*8            ; ... and its header (32)
lstsend = bhdr+32
mnws    = lstsend               ; a tune's workspace: runs (lo, hi exclusive): 16
mws     = mnws+1
chmv    = mws+64                ; chain.asm's
blst    = chmv+1
rnext   = blst+2
rptr    = rnext+2
rpart   = rptr+2
hpwant  = rpart+1               ; (hpready's: what the pool should hold)
gmvd    = hpwant+1              ; (gparse's: the module in the pool moved)
gcmv    = gmvd+1                ; (gclaims': its claims a bank down)
mtitle  = gcmv+1                ; a tune's name (32)
bufsend = mtitle+32

; rovl  c set if the range t0/t1-t2/t3 overlaps one in the list at a/y
;   uses: a, y, p3 (the range kept)
rovl    sta p3
        sty p3+1
        ldy #0
        lda (p3),y
        sta rovn                ; entries left
        iny                     ; (y: an entry's lo)
@e      lda rovn
        beq @no
        iny                     ; t0/t1 < its hi?
        iny
        lda t0
        cmp (p3),y
        iny
        lda t1
        sbc (p3),y
        bcs @n                  ; (no: y on hi's high byte)
        dey                     ; its lo < t2/t3?
        dey
        dey
        lda (p3),y
        cmp t2
        iny
        lda (p3),y
        sbc t3
        bcc @yes
        iny
        iny
@n      iny                     ; the next entry's lo
        dec rovn
        jmp @e
@yes    sec
        rts
@no     clc
        rts
rovn    byte 0

; ladd  the range t0/t1-t2/t3 added to the list at a/y
;   uses: a, y, p3
ladd    sta p3
        sty p3+1
        ldy #0
        lda (p3),y
        clc
        adc #1
        sta (p3),y
        asl a                   ; its entry: 1 + 4 (n - 1)
        asl a
        tay
        dey
        dey
        dey
        lda t0
        sta (p3),y
        iny
        lda t1
        sta (p3),y
        iny
        lda t2
        sta (p3),y
        iny
        lda t3
        sta (p3),y
        rts

; lget  entry x of the list at a/y into t0/t1-t2/t3
;   uses: a, y, p3
lget    sta p3
        sty p3+1
        txa
        asl a
        asl a
        tay
        iny
        lda (p3),y
        sta t0
        iny
        lda (p3),y
        sta t1
        iny
        lda (p3),y
        sta t2
        iny
        lda (p3),y
        sta t3
        rts

; lcopy  the list at lcsrc appended to the list at lcdst
;   uses: a, x, y, p3, t0-t3
lcopy   lda #0
        sta lci
@c      lda lcsrc
        sta p3
        lda lcsrc+1
        sta p3+1
        ldy #0
        lda (p3),y
        cmp lci
        beq @x
        bcc @x
        ldx lci
        lda lcsrc
        ldy lcsrc+1
        jsr lget
        lda lcdst
        ldy lcdst+1
        jsr ladd
        inc lci
        bne @c
@x      rts
lcsrc   word 0
lcdst   word 0
lci     byte 0

; lovl  c set if a range in the list at lov1 overlaps one in the list at
; lov2
;   uses: a, x, y, p3, t0-t3
lovl    lda #0
        sta lovi
@c      lda lov1
        sta p3
        lda lov1+1
        sta p3+1
        ldy #0
        lda (p3),y
        cmp lovi
        beq @no
        bcc @no
        ldx lovi
        lda lov1
        ldy lov1+1
        jsr lget
        lda lov2
        ldy lov2+1
        jsr rovl
        bcs @yes
        inc lovi
        bne @c
@no     clc
@yes    rts
lov1    word 0
lov2    word 0
lovi    byte 0

; under  usum (3 bytes) += the program's bytes under t0/t1-t2/t3
;   uses: a (the range kept)
under   lda t0                  ; lo = max(t0, paddr)
        sta u0
        lda t1
        sta u1
        lda paddr
        cmp t0
        lda paddr+1
        sbc t1
        bcc @l
        lda paddr
        sta u0
        lda paddr+1
        sta u1
@l      lda t2                  ; hi = min(t2, pend)
        sta u2
        lda t3
        sta u3
        lda pend
        cmp t2
        lda pend+1
        sbc t3
        bcs @h
        lda pend
        sta u2
        lda pend+1
        sta u3
@h      lda u2                  ; hi - lo, if more than 0
        sec
        sbc u0
        sta u0
        lda u3
        sbc u1
        bcc @x
        sta u1
        ora u0
        beq @x
        lda usum
        clc
        adc u0
        sta usum
        lda usum+1
        adc u1
        sta usum+1
        bcc @x
        inc usum+2
@x      rts
u0      byte 0
u1      byte 0
u2      byte 0
u3      byte 0
usum    byte 0,0,0

; ------------------------------------------------------------
; mlist  lmus: the tune at mat (its length mlen) and its workspace
; ------------------------------------------------------------
mlist   lda #0
        sta lmus
        lda mat
        sta t0
        clc
        adc mlen
        sta t2
        lda mat+1
        sta t1
        adc mlen+1
        sta t3
        lda #<lmus
        ldy #>lmus
        jsr ladd
        ldx #0
@w      cpx mnws
        bcs @x
        stx t6
        lda #<(mws-1)
        ldy #>(mws-1)
        jsr lget
        lda #<lmus
        ldy #>lmus
        jsr ladd
        ldx t6
        inx
        bne @w
@x      rts
mat     word 0                  ; where the tune is tried

; ------------------------------------------------------------
; gameok / showok  the test place_tune tries a place (mat) with: c set
; if it fits (gameok: clear of the game's claims; showok: place_show
; finds room for the module and the picture beside it)
; ------------------------------------------------------------
gameok  jsr mlist
        lda #<lmus
        sta lov1
        lda #>lmus
        sta lov1+1
        lda #<lmcl
        sta lov2
        lda #>lmcl
        sta lov2+1
        jsr lovl
        bcs @no
        sec
        rts
@no     clc
        rts
showok  jsr mlist
        jmp plshow

; ------------------------------------------------------------
; place_tune  a tune in SlopLoad's own player (slpchk), with plsfx set,
; at $c000 if pltest passes there (mflg 1: the player's flags and stop
; where the kit has them, voice 3 for the module's effects, the ntsc
; pitch); else the tune where its file has it if pltest (gameok or
; showok) passes, else (a prepared tune that can move) the highest page,
; at the same offset, where it does: moved there (mflg 2). (Moved for
; an earlier tape, it goes back first: each tape places it as c64model
; does.)
;   in:   pltest, plsfx set
;   out:  c set if it fits nowhere; mflg
; ------------------------------------------------------------
pltune  lda mload+1             ; (moves keep the offset in the page)
        cmp morig+1
        beq @c
        lda morig
        sta mat
        lda morig+1
        sta mat+1
        jsr mmove
@c      lda #2
        sta mflg
        lda plsfx
        beq @h
        jsr slpchk
        bcc @h
        lda #0
        sta mat
        sta t0
        sta t2
        lda #$c0
        sta mat+1
        sta t1
        cmp mload+1
        beq @c0                 ; (there already)
        lda mnrel
        ora mnrel+1
        beq @h
        lda mlen                ; its end ($d000 at most: 4096 bytes)
        sta t2
        lda mlen+1
        clc
        adc #$c0
        sta t3
        lda #<lmove
        ldy #>lmove
        jsr rovl
        bcs @h
        jsr rovlw
        bcs @h
@c0     jsr pltry
        bcc @h
        lda #1
        sta mflg
        lda mload+1
        cmp #$c0
        beq @in
        jsr mmove
@in     clc
        rts
@h      lda #2
        sta mflg
        jsr matmus
        jsr pltry
        bcs @ok
        lda mnrel
        ora mnrel+1
        beq @no
        lda #$ff
        sta mat+1
@p      lda mat+1
        cmp #$08
        bcc @no
        cmp mload+1             ; (not where it is)
        beq @nx
        lda mat                 ; its end: $fffa at most
        clc
        adc mlen
        sta t2
        lda mat+1
        adc mlen+1
        sta t3
        bcs @nx
        lda t2
        cmp #<$fffb
        lda t3
        sbc #>$fffb
        bcs @nx
        lda mat
        sta t0
        lda mat+1
        sta t1
        lda #<lmove             ; clear of the loader, i/o, its workspace
        ldy #>lmove
        jsr rovl
        bcs @nx
        jsr rovlw
        bcs @nx
        jsr pltry
        bcs @mv
@nx     dec mat+1
        jmp @p
@mv     jsr mmove
@ok     clc
        rts
@no     sec
        rts
pltry   jmp (pltest)
pltest  word gameok
plsfx   byte 0                  ; a player tune may go at $c000 (flags 1)
mflg    byte 2                  ; the header's +24: 1 SlopLoad's player at $c000, 2 a sid

; slpchk  c set if the tune is in SlopLoad's own player: its jump table
; at the start of a page (init, play, stop, then the flags byte), init
; and play the first two jumps, "SLP1" after the flags
slpchk  lda mload
        bne @no
        cmp minit
        bne @no
        lda mload+1
        cmp minit+1
        bne @no
        cmp mplay+1
        bne @no
        lda mplay
        cmp #3
        bne @no
        ldx #6
@b      ldy slpo,x
        lda mpool,y
        cmp slpv,x
        bne @no
        dex
        bpl @b
        sec
        rts
@no     clc
        rts
slpo    byte 0,3,6,10,11,12,13
slpv    byte $4c,$4c,$4c,$53,$4c,$50,$31
lmove   byte 2
        word $0000,$0800,$d000,$e000

; rovlw  rovl against the tune's workspace (mws, its count mnws before it)
rovlw   lda #<(mws-1)
        ldy #>(mws-1)
        jmp rovl

; mmove  the tune moved to mat: its relocations (high bytes + the move
; in pages), init and play
mmove   lda mat+1
        sec
        sbc mload+1
        sta t6                  ; the move, in pages
        lda #<mrel
        sta p3
        lda #>mrel
        sta p3+1
        lda mload               ; p1: the tune's first byte in the pool (at
        sec                     ; mload's offset in its page), less one
        sbc #1
        sta p1
        lda #>mpool
        sbc #0
        sta p1+1
        ldy #0
@r      lda (p3),y              ; each gap (mgaps'), to 0
        beq @e
        inc p3
        bne @1
        inc p3+1
@1      cmp #255
        bne @g
        lda #254
        jsr @adv
        jmp @r
@g      jsr @adv
        lda (p1),y
        clc
        adc t6
        sta (p1),y
        jmp @r
@adv    clc
        adc p1
        sta p1
        bcc @a
        inc p1+1
@a      rts
@e      lda minit+1
        clc
        adc t6
        sta minit+1
        ldx #2                  ; (a play routine its init builds outside
        jsr intune              ; it stays there)
        bcs @s
        lda mplay+1
        adc t6
        sta mplay+1
@s      lda mat
        sta mload
        lda mat+1
        sta mload+1
        rts

; intune  c clear if init (x 0) or play (x 2) is in the tune
intune  lda minit,x
        sec
        sbc mload
        tay
        lda minit+1,x
        sbc mload+1
        cpy mlen
        sbc mlen+1
        rts

; mgaps  mrel: a prepared tune's relocations (mnrel words at p2, its
; offsets in order) as gaps, each from the last (from -1; 255: 254 on,
; none there), 0 at the end; c clear if one is past the tune, or not
; after the one before it: a damaged file
;   uses: a, x, y, p1, p3, t0, t1, t4 to t7 (p2, t2, t3 kept)
mgaps   jsr sp1
        word mrel
        lda p2
        sta p3
        lda p2+1
        sta p3+1
        lda mnrel
        sta t4
        lda mnrel+1
        sta t5
        lda #0                  ; t0/t1: the last, plus one
        sta t0
        sta t1
@r      lda t4
        ora t5
        beq @e
        ldy #0                  ; t6/t7: this one, plus one
        lda (p3),y
        clc
        adc #1
        sta t6
        iny
        lda (p3),y
        adc #0
        sta t7
        lda mlen                ; (in the tune?)
        cmp t6
        lda mlen+1
        sbc t7
        bcc @no
        clc                     ; less that: the gap, less one
        lda t6
        sbc t0
        tax
        lda t7
        sbc t1
        bcc @no                 ; (the last or before it: not in order)
@g      bne @big
        cpx #254
        bcc @sm
@big    pha                     ; 255: 254 on
        lda #255
        jsr @put
        txa
        sec
        sbc #254
        tax
        pla
        sbc #0
        jmp @g
@sm     inx
        txa
        jsr @put
        lda t6
        sta t0
        lda t7
        sta t1
        lda p3
        clc
        adc #2
        sta p3
        bcc @d
        inc p3+1
@d      lda t4
        bne @d2
        dec t5
@d2     dec t4
        jmp @r
@e      lda #0
        jsr @put
        sec
@no     rts
@put    ldy #0
        sta (p1),y
        inc p1
        bne @p
        inc p1+1
@p      rts

; ------------------------------------------------------------
; plshow  place_show: the show module's address (sbase), the tune alone
; with it (VIC bank 3): clear of the loader, I/O and the tune (lmus,
; when there is one), with the least of the program under it (the first
; found of the least)
;   in:   muse (a tune: lmus)
;   out:  c set if there's room
; ------------------------------------------------------------
sbstart = $fe00-showclaim/256*256 ; the module's highest place to try
plshow  lda #0
        sta lban
        sta sfound
        jsr slsrc               ; the loader, i/o (and the tune)
        word lbusy
        jsr sldst
        word lban
        jsr lcopy
        lda muse
        beq @nm
        jsr slsrc
        word lmus
        jsr lcopy
@nm     lda plsmc               ; (the music first: clear of the modules
        beq @nc                 ; too, whose parts load while it plays)
        jsr slsrc
        word lmcl
        jsr lcopy
@nc     lda #$ff                ; the best so far: none
        sta sbest
        sta sbest+1
        sta sbest+2
        lda #$ca                ; the module: $ca00 first, then from the top
        sta sbh
        lda #1
        sta sfirst
@base   lda #0                  ; its range: what it claims
        sta t0
        lda sbh
        sta t1
        lda #<showclaim
        sta t2
        lda sbh
        clc
        adc #>showclaim
        sta t3
        lda #<lban
        ldy #>lban
        jsr rovl
        bcs @nb
        lda #0                  ; the program under it
        sta usum
        sta usum+1
        sta usum+2
        jsr under
        lda usum                ; less than the best?
        cmp sbest
        lda usum+1
        sbc sbest+1
        lda usum+2
        sbc sbest+2
        bcs @ns
        lda usum
        sta sbest
        lda usum+1
        sta sbest+1
        lda usum+2
        sta sbest+2
        lda sbh
        sta sbase+1
        lda #0
        sta sbase
        lda #1
        sta sfound
@ns     lda sbest               ; none under: done
        ora sbest+1
        ora sbest+2
        beq @done
@nb     lda sfirst              ; the next place
        beq @dn
        lda #0
        sta sfirst
        lda #>sbstart
        sta sbh
        bne @nx
@dn     dec sbh
        lda sbh
        cmp #$08
        bcc @done
@nx     jmp @base
@done   lda sfound
        cmp #1                  ; (c set: found)
        rts
sbh     byte 0
plsmc   byte 0                  ; 1: plshow keeps clear of lmcl too (mfirst)
sfirst  byte 0
sfound  byte 0
sbest   byte 0,0,0
sbase   word 0
muse    = hplen+2               ; a tune on the tape

; ------------------------------------------------------------
; shshare  the loader's share beside a show's tune (c64model.show_share):
; calls = the most of 19968 x 256 / pal and 16832 x 256 / ntsc; need =
; cyc x calls x 13 / 2560 + 900; avail = 17095; share = 100 x
; (avail - need) / avail, 85 at most
;   out:  a; c set if under 25 (refused)
; ------------------------------------------------------------
shshare lda #<19968
        ldx #>19968
        ldy #0
        jsr c256
        lda q24
        sta t4
        lda q24+1
        sta t5
        lda #<16832
        ldx #>16832
        ldy #2
        jsr c256
        lda q24                 ; the most
        cmp t4
        lda q24+1
        sbc t5
        bcc @m
        lda q24
        sta t4
        lda q24+1
        sta t5
@m      lda t4                  ; x cyc
        sta m32a
        lda t5
        sta m32a+1
        lda mcyc
        sta m32b
        lda mcyc+1
        sta m32b+1
        jsr mul16
        lda #0                  ; x 13 (32 bits)
        sta n24
        sta n24+1
        sta n24+2
        sta n24+3
        ldx #13
@a      lda n24
        clc
        adc m32r
        sta n24
        lda n24+1
        adc m32r+1
        sta n24+1
        lda n24+2
        adc m32r+2
        sta n24+2
        lda n24+3
        adc m32r+3
        sta n24+3
        dex
        bne @a
        lda #<2560              ; / 2560
        sta dvs
        lda #>2560
        sta dvs+1
        jsr divn
        lda q24                 ; + 900: need (t4/t5)
        clc
        adc #<900
        sta t4
        lda q24+1
        adc #>900
        sta t5
        lda q24+2
        ora q24+3
        bne @no
        bcs @no
        lda #<17095             ; avail
        sta shav
        lda #>17095
        sta shav+1
        lda t4                  ; need < avail?
        cmp shav
        lda t5
        sbc shav+1
        bcs @no
        lda shav                ; 100 x (avail - need) / avail
        sec
        sbc t4
        sta m32a
        lda shav+1
        sbc t5
        sta m32a+1
        lda #100
        sta m32b
        lda #0
        sta m32b+1
        jsr mul16
        lda m32r
        sta n24
        lda m32r+1
        sta n24+1
        lda m32r+2
        sta n24+2
        lda #0
        sta n24+3
        lda shav
        sta dvs
        lda shav+1
        sta dvs+1
        jsr divn
        lda q24
        cmp #25
        bcc @no
        cmp #86
        bcc @ok
        lda #85
@ok     clc
        rts
@no     sec
        rts

shav    word 0

; c256  q24: a/x x 256 / (mppal, y = 0; mpntsc, y = 2)
c256    sta n24+1
        stx n24+2
        lda #0
        sta n24
        sta n24+3
        lda mppal,y
        sta dvs
        lda mppal+1,y
        sta dvs+1
        jmp divn

; ------------------------------------------------------------
; prepare  what goes on the tape with the program, for the show chosen
; (c64model.setup): the parts in tape order (npart: address, place,
; length, i/o), the claims (lclaim), and the module (modon: its entry
; points, jitter, share, whether the screen is on)
;   out:  c set if it can't be (said)
; ------------------------------------------------------------
npart   byte 0                  ; the parts (10 at most: the tune, a first that draws
                                ; in, its 4 parts cut at 4 places, the switch)
ptal    byte 0,0,0,0,0,0,0,0,0,0
ptah    byte 0,0,0,0,0,0,0,0,0,0
ptpl    byte 0,0,0,0,0,0,0,0,0,0
ptph    byte 0,0,0,0,0,0,0,0,0,0
ptll    byte 0,0,0,0,0,0,0,0,0,0
ptlh    byte 0,0,0,0,0,0,0,0,0,0
ptio    byte 0,0,0,0,0,0,0,0,0,0
modon   byte 0                  ; a module (the game or the show module)
mdent   word 0,0,0              ; its init, frame, stop
mdjit   byte 0,0                ; its jitter (a chain: the second's, then the first's)
mdshr   byte 0,0                ; its share (the same)
mdscr   byte 0                  ; the screen on while it runs

prepare lda opt_lines           ; a style: its patch and colours in the
        beq @p                  ; cassette buffer whole? (nothing of ours
        lda #0                  ; uses it, but a cartridge or a wedge might)
        tax
@c2     eor c2ins,x
        inx
        cpx #c2n
        bcc @c2
        cmp #c2x
        beq @p
        jsr prsec
        word tx_c2bad
@p      lda #0
        sta npart
        sta lclaim
        sta chainon
        sta mlate
        sta modon
        sta muse
        sta gdraw
        sta dnp
        sta mearly              ; (mfirst's: for the tape before, whatever this
        sta nboot               ; one shows; a tune alone started the last one's
        lda #$ff                ; player). (No picture drawn in: plan's)
        sta ndraw
        jsr shset               ; what shows: the module, music, or nothing
        bne @s
        clc
        rts
@s      cmp #1                  ; what it needs
        bne @ng
        lda gok
        bne @gm
        jsr prsec
        word tx_needg
@gm     lda bok                 ; a second module: a chain
        sta chainon
        ldx opt_mst             ; (the tune with the second: the first silent)
        cpx #2
        beq @l2
        lda #0
@l2     sta mlate
        lda opt_showl           ; the lines on through it (asked, or the
        ora opt_cyc             ; cycle's): it must leave the border alone
        beq @gb                 ; (its header's +27; a chain's second too)
        jsr lined
        bcc @gb
        lda gbord
        ldx bok
        beq @g1
        and bbord
@g1     lsr a
        bcs @gb
        jsr prsec
        word tx_gbord
@gb     lda mok                 ; a game: music if a tune is chosen
        beq @hp
        cmp #1
        bne @mref
        inc muse
        bne @hp
@ng     lda mok             ; 4: the tune alone
        cmp #1
        beq @mu
@mref   jsr pri                 ; (and why again: it was said when it
        word tx_mref            ; was read, a menu ago)
        jsr prwhyr
        jsr prsec
        word tx_mref2
@mu     inc muse
@hp     jsr hpready             ; the module in the pool
        bcc @t
        rts
@t      lda muse                ; the tune: what any tune keeps to
        beq @mod
        jsr tunechk
        bcc @mod
        rts
@mod    lda opt_show
        cmp #1
        bne @show
        jmp prgame
@show   jmp prshow
tx_needg text "choose a module (3)",13,0
tx_c2bad text "$033c was overwritten: load again",13,0
tx_gbord text "the module keeps its border: the lines",13,"can't go on through it (8)",13,0
tx_mref text "the music was refused:",13,0
tx_mref2 text "choose another, or none (5)",13,0

; shset  opt_show from the module and the tune chosen (lines 3, 4): 1 a
; module (the tune with it), 4 the tune alone, 0 nothing (z set)
shset   lda #1
        ldx gok
        bne @s
        lda #4
        ldx mok
        bne @s
        lda #0
@s      sta opt_show
        rts

; hpready  the high pool holding the module, for a module (read again
; if the show module was put over it), a VIC bank down for a chain that
; needs it (chmv 1: gmove, hpool 2); a moved second's relocations (chmv
; 2) are after it already, blmove's
;   out:  c set on an error (said)
hpready lda opt_show
        cmp #1
        bne @ok
        ldx #1
        lda bok
        beq @w
        lda chmv
        cmp #1
        bne @w
        inx
@w      stx hpwant
        cpx hpool
        beq @ok
        lda hpool
        cmp #1
        beq @mv                 ; (read: to move)
        jsr hpread
        bcs @x
        lda hpwant
        cmp #2
        bne @ok
@mv     jsr gmove
        bcs @x
        lda #2
        sta hpool
@ok     clc
@x      rts

; hpread  the module read again (gdev/gnlen); if it isn't the file it
; was, none (the choices made for it would be another's)
;   out:  c set on an error (said)
hpread  jsr getfn
        word gdev
        lda gsum
        pha
        lda gsum+1
        pha
        jsr ldgame
        pla
        tax
        pla
        bcs @x
        eor gsum
        bne @c
        cpx gsum+1
        beq @ok
@c      jsr nomod
        jsr prsec
        word tx_short
@ok     clc
        rts
@x      lda gok                 ; (some of it read, and an error)
        bne @x2
        jsr nomod
@x2     sec
        rts

; tunechk  what any tune keeps to (c64model.tune_checks): out of the
; loader's memory and I/O, its workspace out of the loader's
;   out:  c set if not (said; with another module, or none, it may do:
;         not mrefuse, which has another tune chosen first)
tunechk jsr matmus
        jsr mlist
        ldx #0
        lda #<lmus
        ldy #>lmus
        jsr lget
        lda #<lbusy
        ldy #>lbusy
        jsr rovl
        bcs @no
        lda t2                  ; (and its end: $fffa at most, no wrap)
        cmp #<$fffb
        lda t3
        sbc #>$fffb
        bcs @no
        lda t1
        cmp t3
        beq @w
        bcs @no
@w      ldy #0                  ; the workspace: a module's scratch, $0200 to
        lda opt_show            ; $0258 (MODULES.md), with one
        lsr a                   ; (1 a module, 4 the tune alone)
        bcc @ns
        ldy #$59
@ns     sty lbusyws+3
        lda chainon             ; the switch: a chain alone (else to $0300: none)
        cmp #1
        lda #3
        adc #0
        sta lbusyws+8
        lda #<(mws-1)
        sta lov1
        lda #>(mws-1)
        sta lov1+1
        lda #<lbusyws
        sta lov2
        lda #>lbusyws
        sta lov2+1
        jsr lovl
        bcs @no
        clc
        rts
@no     lda #r_ldmem
        jmp prnot

; addpart  part npart: address t0/t1, place p1, length t2/t3, i/o a
addpart ldx npart
        sta ptio,x
        lda t0
        sta ptal,x
        lda t1
        sta ptah,x
        lda p1
        sta ptpl,x
        lda p1+1
        sta ptph,x
        lda t2
        sta ptll,x
        lda t3
        sta ptlh,x
        inc npart
        rts

; tunepart  the tune as the first part
tunepart
        lda mload
        sta t0
        lda mload+1
        sta t1
        jsr musp1
        lda #0
        beq addpart

; ------------------------------------------------------------
; prgame  a module: the tune beside it (c64model.game_tune), placed
; clear of its claims; its header patched; its parts, the main one last
; ------------------------------------------------------------
prgame  jsr gclaims             ; lmcl (a chain's second's too)
        jsr chclaim
        lda muse
        bne @bq2
        jmp @hd
@bq2
        ldx #2                  ; its zero page: $10-$6f, $80-$8f are the game's
@z      lda mzp,x
        bne @zp
        inx
        cpx #14
        bcc @z
        ldx #16
        lda mzp,x
        bne @zp
        inx
        lda mzp,x
        bne @zp
        lda mppal               ; once a frame: 19968 within 399
        sec
        sbc #<19968
        sta t0
        lda mppal+1
        sbc #>19968
        bcs @pos
        eor #$ff                ; (negative: its size)
        sta t1
        lda t0
        eor #$ff
        clc
        adc #1
        sta t0
        lda t1
        adc #0
@pos    sta t1
        lda #<399
        cmp t0
        lda #>399
        sbc t1
        bcs @cy
        lda #r_rate
        jmp prnot
@cy     lda #<gameplaymax       ; its longest play call
        cmp mcyc
        lda #>gameplaymax
        sbc mcyc+1
        bcs @pl
        lda #r_cyc
        jmp prnot
@zp     ldy #0                  ; (its first: byte x, its lowest bit)
@zb     lsr a
        bcs @za
        iny
        bne @zb
@za     sty mwhya
        txa
        asl a
        asl a
        asl a
        ora mwhya
        sta mwhya
        lda #0
        sta mwhya+1
        lda #r_zp
        jmp prnot
@pl     lda #<gameok
        sta pltest
        lda #>gameok
        sta pltest+1
        lda gbord               ; its effects: SlopLoad's player at $c000
        ldx chainon             ; (a chain: the second's)
        beq @sf
        lda bbord
@sf     and #2
        sta plsfx
        jsr pltune
        bcc @hd
        lda #r_ingame
        jmp prnot
@hd     jsr drawq               ; a picture that draws in? (then it starts
        jsr mfirst              ; the tune itself) the music first? (its
                                ; player built)
        lda gppl                ; the header: song, share, music
        sta p1
        lda gpph
        sta p1+1
        ldy #13
        lda #$ff
        ldx muse
        beq @so
        ldx mlate               ; (the tune with the second: none here)
        bne @so
        lda ma
@so     jsr hput
        iny
        lda gshr
        jsr hput
        lda muse                ; the music fields: the tune's, or as the
        beq @fo                 ; file had them
        jsr mfields
        jmp @fw
@fo     ldx #8
@fc     lda gorig,x
        sta hdrmus,x
        dex
        bpl @fc
@fw     ldy #16
@mf     lda hdrmus-16,y
        jsr hput
        iny
        cpy #25
        bcc @mf
        lda mlate               ; (the tune with the second: the first's
        beq @nl                 ; fields as its file has them, hdrmus the
        ldy #16                 ; tune's, for the second: chhead)
@ml     lda gorig-16,y
        jsr hput
        iny
        cpy #25
        bcc @ml
@nl
        jsr pblocks             ; +26: the program's size in disk blocks
                                ; (liveblk: what loads while it runs)
        ldy #26
        jsr hput
        ldy #28                 ; +28. Bits 4 and 6 are each tape's own: off
        jsr hget                ; first (the header stays in the pool: a tape
        and #$af                ; made before in the session set them, and a
        pha                     ; module then never started its tune)
        lda gbord               ; the tool's options (-wait, -waitgame,
        and #$2c                ; -countdown), for a module that keeps them
        beq @k                  ; (its +27); the rest of the byte as its
        pla                     ; file has it
        and #$55                ; (bit 7 with them: the count as time)
        ldx chainon             ; (a chain's first: none of them)
        bne @c1
        ora opt_gopt
@c1     pha
@k      lda mearly              ; bit 4: the tune playing already (the music
        beq @e                  ; first's player started it), whatever the
        pla                     ; module keeps
        ora #$10
        pha
@e      lda gdraw               ; a picture drawn in: bit 6 (its screen and
        beq @d                  ; bitmap load after it starts)
        pla
        ora #$40
        pha
@d      pla
        ldy #28
        jsr hput
@pb     lda muse                ; the parts: the tune, the others, the main
        beq @o
        jsr tunepart
        lda mearly              ; (the music first: its player, the boot's
        beq @o                  ; last part; the module's load while it plays)
        lda sbase
        sta t0
        lda sbase+1
        sta t1
        jsr sp1
        word showbuf
        jsr shlen
        lda #0
        jsr addpart
        lda npart
        sta nboot
@o      ldx #1
@op     cpx gnp
        bcs @mn
        stx t6
        jsr gpart
        ldx t6
        inx
        bne @op
@mn     ldx #0
        jsr gpart
        jsr chhead              ; a chain: the second's header, the switch
        lda chainon             ; the first's last part
        beq @nc
        jsr chvecs
        lda #<chainat
        sta t0
        lda #>chainat
        sta t1
        jsr sp1
        word pl_sw
        lda #<swlen
        sta t2
        lda #>swlen
        sta t3
        lda #0
        jsr addpart
@nc     jsr drawn               ; (a picture drawn in: its screen and bitmap)
        jsr slsrc               ; the claims: the game's, the tune's
        word lmcl
        jsr toclaim
        jsr musclaim
        lda #1                  ; the module: the game
        sta modon
        sta mdscr
        ldx #5
@en     lda gentry,x
        sta mdent,x
        dex
        bpl @en
        lda gjit
        sta mdjit
        sta mdjit+1
        lda gshr
        sta mdshr
        sta mdshr+1
        lda chainon             ; a chain: the core's frame and stop the
        beq @x                  ; switch's; the program loads at the
        lda #<swframe           ; second's speed, the second at the first's
        sta mdent+2
        lda #>swframe
        sta mdent+3
        lda #<swstop
        sta mdent+4
        lda #>swstop
        sta mdent+5
        lda bjit
        sta mdjit
        lda bshr
        sta mdshr
@x      clc
        rts
gameplaymax = 3700              ; (c64model.GAME_PLAY_MAX)

; ------------------------------------------------------------
; mfirst  the music first (opt_mst 0, the default with a tune and a
; module): the show module plays the tune, the screen off, while the
; module's parts load, then hands over to it (its +78 to +86: mkcore).
; With the tune placed (lmus), if the module keeps a tune that plays on
; (+27 bit 4), leaves the show module its room in the high pool (hplen
; under showbuf), and plshow finds it a place clear of the loader, the
; tune and the modules (lmcl), at a share of 25% or more: the module
; built (showtmp, then showbuf), mearly 1, its entry points in stgent,
; its share in stgshr. Else mearly 0, and why said
; ------------------------------------------------------------
mfirst  lda muse                ; (mearly, nboot: 0, prepare's)
        beq @x
        lda opt_mst
        bne @x
        lda gdraw               ; (a picture drawn in plays it before its
        bne @x                  ; picture loads: no player needed)
        ldx #<tx_mfk            ; (keeps a tune playing on?)
        ldy #>tx_mfk
        lda gbord
        and #$10
        beq @no
        ldx #<tx_mfr            ; (room? a moved second's relocations
        ldy #>tx_mfr            ; after the module too)
        lda hplen+1
        ldx chmv
        cpx #2
        bne @r1
        lda hplen
        clc
        adc brln
        lda hplen+1
        adc brln+1
        bcc @r1
        lda #$ff                ; (past $ffff)
@r1     ldx #<tx_mfr            ; (y: still its high byte)
        cmp #>(showbuf-hpbase)
        bcs @no
        jsr mlist
        lda #1
        sta plsmc
        jsr plshow
        lda #0
        sta plsmc
        ldx #<tx_mfr            ; (ldx, ldy: the carry kept)
        ldy #>tx_mfr
        bcc @no                 ; (none: c clear)
        jsr shbuild
        ldx #<tx_mfr
        ldy #>tx_mfr
        bcs @no
        sta stgshr
        lda #0                  ; +28: no ending (it hands over)
        sta showtmp+28
        ldx #5
@en     lda showtmp+4,x
        sta stgent,x
        dex
        bpl @en
        jsr toshow
        inc mearly
@x      rts
@no     txa
        pha
        tya
        pha
        jsr pri
        word tx_mf
        pla
        tay
        pla
        tax
        jmp print
mearly  = muse+1                ; 1: the music first
nboot   byte 0                  ; ... the parts before the module's: the tune, its player
stgent  word 0,0,0              ; ... its player's init, frame, stop
stgshr  byte 0                  ; ... and the loader's share beside it
tx_mf   text "the music starts with the module: ",0
tx_mfk  text "it",13,"doesn't keep a tune playing on",13,0
tx_mfr  text "no",13,"room for its player",13,0

; pblocks  the program's size in disk blocks: (plen + 2) / 254, rounded
; up (250 at most: $0801-$fff9) for a game's header +26 (plan's liveblk
; then puts in the part that loads while it runs)
; nblocks  the same for a length in a (low) and x (high)
;   out:  a;  uses: x, y
pblocks lda plen                ; plen + 2 + 253, then 254s out of it
        ldx plen+1
nblocks clc
        adc #255
        bcc @s
        inx
@s      ldy #$ff
@l      iny
        sec
        sbc #254
        bcs @l
        dex
        cpx #$ff
        bne @l
        tya
        rts

; prnot  the tune can't play in this show (reason a): said, c set (it
; stays chosen: another show may take it)
prnot   sta mwhy
        jsr prwhy
        sec
        rts

; gpart  the game's part x
gpart   lda gpal,x
        sta t0
        lda gpah,x
        sta t1
        lda gppl,x
        sta p1
        lda gpph,x
        sta p1+1
        lda gpll,x
        sta t2
        lda gplh,x
        sta t3
        lda gdraw
        bne dpart
        jmp addpart             ; (a = 0: not colour ram)

; ------------------------------------------------------------
; a picture drawn in (c64model.plan, slopload.py's draw_split): the show
; module as a picture (+27 bit 6, +15 not $ff) in VIC bank 3 (+25 0, as
; PICTURE-LM and picturelm.py make it) starts first, with its code, its
; colours and its sprites; its screen ($cc00-$cfe7; to $cfff with
; sprites, their pointers in it) and bitmap ($e000-$ff3f) load after it,
; as the program does, so it shows them as they come
; ------------------------------------------------------------
; drawq  gdraw 1 if the module is such a picture
drawq   jsr mainp1
        ldx #0
        lda gbord
        and #$40
        beq @x
        ldy #15
        jsr hget
        cmp #$ff
        beq @x
        ldy #25
        jsr hget
        bne @x
        inx
@x      stx gdraw
        rts

; dpart  a part of it: cut at $cc00, $d000, $e000 and $ff40, the pieces
; in its screen and bitmap kept back (defer), the rest added
;   in:   as addpart's (t0/t1 address, p1 place, t2/t3 length)
dpart   lda t2
        sta drem
        lda t3
        sta drem+1
@next   lda drem
        ora drem+1
        bne @go
        rts
@go     ldx #0                  ; the first cut above its address (4: none)
@b      lda t0
        cmp dbl,x
        lda t1
        sbc dbh,x
        bcc @f
        inx
        cpx #4
        bcc @b
@f      lda drem                ; the piece: the rest, or to that cut
        sta t2
        lda drem+1
        sta t3
        cpx #4
        bcs @w
        lda dbl,x
        sec
        sbc t0
        sta dcut
        lda dbh,x
        sbc t1
        sta dcut+1
        lda dcut
        cmp drem
        lda dcut+1
        sbc drem+1
        bcs @w
        lda dcut
        sta t2
        lda dcut+1
        sta t3
@w      lda drem                ; (the rest after it)
        sec
        sbc t2
        sta drem
        lda drem+1
        sbc t3
        sta drem+1
        txa                     ; an odd cut above: in the screen or bitmap
        lsr a
        bcc @now
        ldx dnp                 ; kept back
        lda t0
        sta dal,x
        lda t1
        sta dah,x
        lda t2
        sta dll,x
        lda t3
        sta dlh,x
        lda p1
        sta dpl,x
        lda p1+1
        sta dph,x
        inc dnp
        bne @adv
@now    lda #0
        jsr addpart
@adv    lda t0                  ; on past it
        clc
        adc t2
        sta t0
        lda t1
        adc t3
        sta t1
        lda p1
        clc
        adc t2
        sta p1
        lda p1+1
        adc t3
        sta p1+1
        jmp @next
dbl     byte <$cc00,<$d000,<$e000,<$ff40
dbh     byte >$cc00,>$d000,>$e000,>$ff40

; drawn  the pieces kept back, after the module's other parts (and a
; chain's switch), the last kept back first (its screen, then its
; bitmap: the parts' order is the bitmap's first); ndraw: the first's
; number (plan's)
drawn   lda gdraw
        beq @x
        lda npart
        sta ndraw
@n      ldx dnp
        beq @x
        dex
        stx dnp
        lda dal,x
        sta t0
        lda dah,x
        sta t1
        lda dll,x
        sta t2
        lda dlh,x
        sta t3
        lda dpl,x
        sta p1
        lda dph,x
        sta p1+1
        lda #0
        jsr addpart
        jmp @n
@x      rts
gdraw   byte 0                  ; 1: the module is a picture that draws in
ndraw   byte $ff                ; ... the first part loaded after it starts
dnp     byte 0                  ; the pieces kept back: address, length,
dal     byte 0,0,0,0            ; place
dah     byte 0,0,0,0
dll     byte 0,0,0,0
dlh     byte 0,0,0,0
dpl     byte 0,0,0,0
dph     byte 0,0,0,0
drem    word 0                  ; (dpart: what is left of the part,
dcut    word 0                  ; the way to the next cut)

; toclaim  the list at lcsrc into lclaim
toclaim jsr sldst
        word lclaim
        jmp lcopy

; musclaim  the tune's ranges (lmus, as it is now) into lclaim
musclaim
        lda muse
        beq @x
        jsr matmus
        jsr mlist
        jsr slsrc
        word lmus
        jmp toclaim
@x      rts

; mfields  hdrmus: the header's music fields (+16 to +24): init, play,
; the two play times, mflg (1 SlopLoad's player at $c000, 2 a sid tune)
mfields ldx #0
@c      lda minit,x
        sta hdrmus,x
        inx
        cpx #4
        bcc @c
        ldx #0
@p      lda mppal,x
        sta hdrmus+4,x
        inx
        cpx #4
        bcc @p
        lda mflg
        sta hdrmus+8
        rts
hdrmus  = dsbuf+40             

; ------------------------------------------------------------
; prshow  the show module, for the tune alone: the tune placed, the
; module beside it, moved to its place and its header patched; the
; parts: the tune, the module
; ------------------------------------------------------------
prshow  lda #<showok
        sta pltest
        lda #>showok
        sta pltest+1
        lda #1                  ; (the show module: its ntsc pitch)
        sta plsfx
        jsr pltune
        bcc @placed
        lda #r_noroom
        jmp prnot
@placed jsr mlist               ; (lmus as placed)
        jsr shbuild             ; the module there, its share the tune's
        bcc @sok
        lda #r_share
        jmp prnot
@sok    sta mdshr
        lda #1                  ; +28: the ending: the fade (always)
        sta showtmp+28
        jsr tunepart            ; the parts
        jmp shpart

; shbuild  the show module at sbase in showtmp, its header for the tune
; alone: the song, no picture, the music, bank 3, the share (said in a)
;   out:  c set if the tune leaves too little for loading (shshare)
shbuild jsr sp1                 ; the module, moved
        word showtmp
        lda #<pl_show
        sta p2
        lda #>pl_show
        sta p2+1
        jsr shlen
        jsr copyn
        lda sbase+1
        sec
        sbc #>showbase
        sta t6
        jsr sp1                 ; (its relocations: each a gap from the
        word (showtmp-1)        ; last, 0 the end)
        ldx #0
        ldy #0
@r      lda showrel,x
        beq @hd
        clc
        adc p1
        sta p1
        bcc @n
        inc p1+1
@n      lda (p1),y
        clc
        adc t6
        sta (p1),y
        inx
        bne @r
@hd     jsr shshare             ; the share: the tune's
        bcs @x
        sta showtmp+14
        pha
        lda ma                  ; the song, no picture, the music, bank 3
        sta showtmp+13
        lda #$ff
        sta showtmp+15
        jsr mfields
        ldx #8
@mf     lda hdrmus,x
        sta showtmp+16,x
        dex
        bpl @mf
        lda #0
        sta showtmp+25
        pla
        clc
@x      rts

; shpart  the show module (showtmp) a part, its claims, to its place in
; the high pool, the module on the tape (tune alone: the screen off)
shpart  lda sbase
        sta t0
        lda sbase+1
        sta t1
        jsr sp1
        word showbuf
        jsr shlen
        lda #0
        jsr addpart
        lda #0                  ; the claims: the module's, the tune's
        sta t0
        lda sbase+1
        sta t1
        lda #<showclaim
        sta t2
        lda sbase+1
        clc
        adc #>showclaim
        sta t3
        lda #<lclaim
        ldy #>lclaim
        jsr ladd
        jsr musclaim
        jsr toshow              ; the module to its place in the high pool
        lda #1                  ; the module
        sta modon
        ldx #5
@en     lda showtmp+4,x
        sta mdent,x
        dex
        bpl @en
        lda #0                  ; the tune alone: the screen off
        sta mdscr
        sta mdjit
        clc
        rts
showtmp = $b000                 ; the module made here, then to showbuf (the tune's
                                ; file and the trial are done with $a000-$c0ff by then)

; toshow  the module from showtmp to showbuf (the high pool); a game
; reaching that far there is read again when it's wanted
toshow  lda hpool
        beq @c
        lda hplen+1
        cmp #>(showbuf-hpbase)
        bcc @c
        lda #0
        sta hpool
@c      lda #<showbuf
        sta p3
        lda #>showbuf
        sta p3+1
        lda #<showtmp
        sta p2
        lda #>showtmp
        sta p2+1
        jsr shlen
        ldy #0
@l      lda (p2),y
        jsr hput3
        inc p2
        bne @1
        inc p2+1
@1      inc p3
        bne @2
        inc p3+1
@2      lda t2
        bne @3
        dec t3
@3      dec t2
        lda t2
        ora t3
        bne @l
        rts

