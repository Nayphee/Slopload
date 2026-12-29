; ------------------------------------------------------------
; ioprg.asm  -  SlopLoad 64's files: the program (read a byte at a
; time) and the .tap (written); io.asm's, for SlopLoad 64 alone (the
; other tools read and write theirs whole: wfile.asm)
; ------------------------------------------------------------

; ------------------------------------------------------------
; an address given after the call (a word: each use shorter than loading
; its two bytes; back after the word)
;   pri    the text there printed          uses: a, x, y, p3
;   sp1    p1 set to it                    uses: a, x, y, p3
;   slsrc  lcsrc set to it, sldst lcdst    uses: a, x, y, p3
; ------------------------------------------------------------
pri     jsr arg
        jmp print
sp1     jsr arg
        stx p1
        sty p1+1
        rts
slsrc   jsr arg
        stx lcsrc
        sty lcsrc+1
        rts
sldst   jsr arg
        stx lcdst
        sty lcdst+1
        rts

; arg  x/y the word after the caller's own call, the return past it
arg     tsx                     ; (1, 2: back to the caller; 3, 4: its own)
        lda $0103,x
        sta p3
        clc
        adc #2
        sta $0103,x
        lda $0104,x
        sta p3+1
        adc #0
        sta $0104,x
        ldy #1
        lda (p3),y
        tax
        iny
        lda (p3),y
        tay
        rts

; ------------------------------------------------------------
; the program file: openprg (channel 2 on prgdev, name prgname), its
; load address read into paddr; rdbyte one byte (c set at the end, or
; at a read error: rderr 1 then; z
; clear: the last byte was read); closeprg
; ------------------------------------------------------------
openprg lda #2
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
        bcs @bad
        ldx #2
        jsr chkin
        jsr chrin
        sta paddr
        jsr chrin
        sta paddr+1
        jsr readst
        tax
        and #$bf                ; (end of file: a 2-byte file is still one,
        bne @rd                 ; with nothing after its address)
        sta rderr
        txa
        sta eof
        clc
        rts
@rd     jsr closeprg
        jsr pri
        word tx_rderr
        sec
        rts
@bad    jsr closeprg
        jsr prstat
        sec
        rts

rdbyte  lda eof
        bne @end
        jsr chrin
        pha
        jsr readst
        tax
        and #$bf                ; a read error: the end, and rderr says why
        bne @er                 ; (not the end of the file: the program
        txa                     ; would be taken as shorter)
        and #$40
        sta eof
        pla
        clc
        rts
@er     lda #1
        sta rderr
        sta eof
        pla
@end    lda #0
        sec
        rts
rderr   byte 0                  ; 1: the last read stopped at an error

closeprg
        jsr clrchn
        lda #2
        jmp close

; ------------------------------------------------------------
; the .tap file: tapopen (channel 3 on tapdev, "name,p,w"), tapout (its
; chkout), taphead (the 20-byte header with the size), tapclose
;
; VICE takes a file of a disk image's size for a disk, a .tap too: one
; whose length 256 divides, or 257 (a sector, and its byte of error
; info). taphead gives such a tape a short pulse more, before its
; leader's 27,000, and looks again: two at most (tools/c64model.py,
; disk_sized and tap_bytes, does the same)
; ------------------------------------------------------------
tapopen ldx tapfnl              ; name,p,w after the typed name
        lda #','
        sta tapfname,x
        lda #'p'
        sta tapfname+1,x
        lda #','
        sta tapfname+2,x
        lda #'w'
        sta tapfname+3,x
        txa
        clc
        adc #4
        ldx #<tapfname
        ldy #>tapfname
        jsr setnam
        lda #3
        ldx tapdev
        ldy #3
        jsr setlfs
        jsr open
        lda tapdev              ; its drive's command channel kept while it
        sta cmdkeep             ; is written (dstat: closing that would
        jsr dstat               ; close the .tap)
        bcc @ok
        jsr prstat
        lda #3
        jsr close
        sec
        bcs tapfree
@ok     rts

tapout  ldx #3
        jmp chkout

taphead jsr tapout
        ldy #20                 ; (the bytes to write)
@t      lda tapn                ; the file's length, l: tapn + 20
        cmp #256-20
        beq @p                  ; l's low byte 0: 256 divides it
        lda tapn+1              ; 257: its middle byte less its high and
        sbc tapn+2              ; low ones comes to 0 (the carry from the
        sec                     ; cmp: the 20 went into the middle)
        sbc tapn
        cmp #19
        bne @n
@p      iny                     ; a pulse more
        inc tapn
        bne @t
        inc tapn+1
        bne @t
@n      ldx #0
@c      lda tx_c64tape,x
        jsr chrout
        inx
        dey
        bne @c
        jmp clrchn

tapclose
        jsr clrchn
        lda #3
        jsr close
        lda tapdev
        jsr dstat
        bcc tapfree
        jsr prstat              ; (c set: the drive's error, said)
        sec
tapfree lda #$ff                ; (the carry kept)
        sta cmdkeep
        rts

tx_c64tape
        byte $43,$36,$34,$2d,$54,$41,$50,$45,$2d,$52,$41,$57   ; "C64-TAPE-RAW"
        byte 1,0,0,0
tapn    byte 0,0,0,0            ; the size: the pulses on the whole tape (one byte each)
        byte $30,$30            ; (taphead's)
