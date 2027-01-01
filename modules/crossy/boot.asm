; ------------------------------------------------------------
; boot.asm  -  Crossy-Load's setting up, run once: in screen a's rows
; 6-24 (crossy.asm puts it at scra+256), which the game doesn't use
; until it has run (init draws the play field in buffer b; screen a is
; built after, a row at a time). inidone (low.asm) clears them, then
; the title. The room it left in the low part holds copyrow.
; ------------------------------------------------------------

; ------------------------------------------------------------
; init  set up screen and sound; called once
;   in:   screen off, loader interrupt running
;   note: runs from screen a's rows 6-24 (boot.asm), which nothing
;         writes until it ends: inidone (low.asm) clears them
; ------------------------------------------------------------
init    jsr gk_musinit          ; the music's addresses from the header
        lda #0
        sta $d015
        ldx #$7f                ; zero page $10-$8f clear (but the music's)
@z      cpx #$70-$10
        bcc @zc
        cpx #$80-$10
        bcc @zn
@zc     sta $10,x
@zn     dex
        bpl @z
        jsr gk_bord             ; (a 0)
        sta $d021
        jsr gk_bank             ; vic bank 3 (2 where a tool moved it)
        lda #1
        sta $d022               ; white
        lda #2
        sta $d023               ; red-brown
        lda #$18
        sta $d016               ; multicolour, 40 columns
        lda #$a7
        sta rnd
        sta rnd+1
        jsr sidinit
        jsr musicgo
        jsr gk_keep             ; (a tune playing on keeps time: at least
        jsr clrall              ; once a frame, gk_keep)
        jsr gk_keep
        jsr newworld
@g      jsr genlane
        jsr gk_keep
        lda lgen
        cmp #16
        bne @g
@b      lda cprow               ; the play field, all of it, in buffer b
        jsr regenrow
        jsr gk_keep
        inc cprow
        lda cprow
        cmp #lastrow+1
        bne @b
        lda #1
        sta front
        sta nfront
        lda #0                  ; next: buffer a, a row on (bready 0:
        sta pmode               ; newworld)
        sta tlate               ; no train's draw owed
        lda ld_state            ; drawlane on NTSC: a pixel a step (a 3 px
        and #1                  ; step can take 97 lines with the loader
        sta vb1                 ; busy; NTSC's frame has 263)
        lda #251                ; the raster latch's line (no interrupt:
        sta $d012               ; split clears it, bgtail reads it)
        lda #$ff                ; no lane picked for the first vertical blank
        sta vbpick              ; (lanevb, before any tick; its memory isn't
                                ; loaded: a module before this one had it)
        sta hlate               ; the hen's block: owed, as good as any
        ldx crow
        stx crowd
        inx
        stx crowx
        lda #6
        sta cprow
        sta ntscc
        sta mntsc
        jsr gk_keep
        jsr colall
        jsr gk_keep
        lda #d018b
        sta $d018
        jsr drawscore
        jsr gk_keep
        lda #$ff
        sta smode
        jmp inidone             ; (screen a, where this was, blank: the title)

; ------------------------------------------------------------
; clrall  both screens blank, colour ram black (the screen is off);
;         screen a's rows 6-24 later (this code is there: inidone)
; ------------------------------------------------------------
clrall  ldx #0
@c      lda #c_space
        sta scra,x
        sta scrb,x
        sta scrb+$100,x
        sta scrb+$200,x
        sta scrb+$2e8,x
        lda #0
        sta $d800,x
        sta $d900,x
        sta $da00,x
        sta $dae8,x
        inx
        txa                     ; (a tune playing on keeps time: a call
        and #$3f                ; every 64, gk_keep)
        bne @k
        jsr gk_keep
@k      txa
        bne @c
        rts

; the kit's routines that only init calls: here, drawn over once init
; has run (they used to fill the low part)
        incasm "modinit.asm"
