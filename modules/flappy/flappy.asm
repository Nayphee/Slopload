; ------------------------------------------------------------
; flappy.asm  -  Flappy-Load, a SlopLoad module
;
; Flap through the pipes while the program loads. No sprites:
; sprite DMA would add to the loader's timing jitter, so the bird
; is drawn into a 3x3 block of characters (a soft sprite). Two sets
; of bird characters alternate, so one is drawn while the other is
; on show. The loader's interrupt owns the IRQ line, so everything
; is timed by polling the raster:
;   line 251+  vertical blank: scroll, screen buffer, bird block
;   then       one game tick (5 in 6 frames on ntsc)
;   line 222+  status split: no scroll, black background (rows 21-22
;              are even dirt, so a write anywhere in them is unseen)
;
; Screens (both buffers, 40x25): rows 0-19 sky and pipes, scrolled
; 2 px a tick; 20 grass, 21-22 dirt (never change); 23 score; 24
; loading bar or messages. Messages in the sky go in three 12-cell
; spans (rows 5, 7, 12) that are hi-res white while shown.
;
; Memory (vic bank 3): charset $e000 (this module's header sits in
; characters 0-1, never shown; bird characters 2-19 at run time),
; code $e400, bird images $f000, screens $f400 and $f800 (run time).
; Claims $e000-$fbff: program bytes there load after it stops.
;
; Zero page $10-$8f. Never sei, never touch $01, the cia timers,
; or $fffa-$ffff (src/abi.asm has the rules).
; ------------------------------------------------------------
        incasm "abi.asm"

; ---- the standard parts (src/modhead.asm, src/modkit.asm) ----
mb = $c000                      ; the module's VIC bank, as built (bank 3); a tool
                                ; moves a module a bank down for a chain: every
                                ; address in the bank is mb+ (its relocations)
g_claim = mb+$3c00                 ; end of the memory claimed
g_jitter = 48                   ; worst edge timing jitter (tests/jitter.py)
g_border = 1                    ; it leaves the border to the loader (gk_bord)
g_sfx = 1                       ; it makes effects on voice 3 (beside SlopLoad's player)
g_wait = 1                      ; with -wait it plays on until SPACE or a game's end (the kit's)
g_count = 1                     ; with -countdown its status line counts blocks (the kit's)
g_end = 1                       ; with -waitgame it plays on until a game ends (gk_done)
g_share = 35                    ; the most of the cpu (%) the loader may take
gk_barhalf = 0                  ; the status bar: 9 characters, 1 px a step
gk_srow = 24*40                 ; the status line: row 24
c_digit0 = 48                   ; (plain ascii codes: see mkdata.py)
c_pct = 37
c_colon = 58

; ---- memory ----
scra = mb+$3400
scrb = mb+$3800
d018a = $d8                     ; screen $f400, charset $e000
d018b = $e8                     ; screen $f800
chrset = mb+$2000
bset0 = 2                       ; bird characters: set 0 2-10, set 1 11-19
bset1 = 11

; ---- colours ----
col_sky = 3                     ; cyan
col_white = 1
col_yellow = 7
col_green = 5+8                 ; multicolour, cell colour green
col_bird = 7+8                  ; multicolour, cell colour yellow
col_text = 1                    ; hi-res white

; ---- play ----
birdx = 73                      ; screen x of the bird (odd: see birdpos)
gaprows = 6                     ; rows of open sky between the pipes
pipeevery = 14                  ; columns from one pipe to the next
grav = $26                      ; fall speed added each tick (1/256 px)
flaphi = $fd                    ; velocity after a flap: -2.75 px a tick
flaplo = $40
maxfall = 4                     ; px a tick
hitx0 = 2                       ; bird's box within its image
hitx1 = 16
hity0 = 1
hity1 = 10
groundy = 160                   ; top of the grass, playfield pixels
birdmax = groundy-bird_h        ; bird resting on the grass
lockout = 150                   ; ticks before game over takes fire
txcol = 14                      ; message spans: columns 14-25
txw = 12
txr1 = 5
txr2 = 7
txr3 = 12

st_title = 0
st_play = 1
st_dead = 2
st_over = 3
st_new = 4                      ; the next round's scene being drawn (newstep)

; ---- zero page ($10-$8f) ----
st = $10                        ; state
tmr = $11                       ; ticks in this state
frm = $12                       ; tick counter
ntscc = $13                     ; ntsc: 5 ticks in 6 frames
xs = $14                        ; fine scroll: 7, 5, 3, 1
front = $15                     ; buffer on show: 0 a, 1 b
nfront = $16                    ; buffer to show at the next vblank
copyrow = $17                   ; 0/10 copy rows, 20 column, 21 done, $ff wait (newstep: its row)
byl = $18                       ; bird y (8.8, image top, playfield px)
byh = $19
vyl = $1a                       ; bird velocity (8.8, signed)
vyh = $1b
bfrm = $1c                      ; image 0-2: wing up, middle, down
fire = $1d                      ; $10 while held
fpress = $1e                    ; $10: pressed this tick
scl = $1f                       ; score, bcd
sch = $20
bestl = $21
besth = $22
rnd = $23                       ; 2 bytes
gcount = $25                    ; columns to the next pipe
gk = $26                        ; pipe column 0-3 being generated, 4 none
ggap = $27
pend = $28                      ; gap of a pipe entering at the swap, $ff none
exitreq = $29                   ; 1: the player wants the program
smode = $2a                     ; status line drawn: mode
sprog = $2b                     ; ... and progress
v_d016 = $2c                    ; staged for the next vblank
v_d021 = $2d
flash = $2e
sfxtime = $2f                   ; voice 3 effect: frames left
sfxprio = $30                   ; ... its priority (1 flap, 2 point, 3 hit)
musicon = $31                   ; 1: music playing
pc4 = $32                       ; pipe columns + 4 (4 slots, $ff empty)
pgap = $36                      ; their gaps
pdone = $3a                     ; scored
newcol = $3e                    ; 20 chars: the next right-hand column
bcol = $52                      ; bird block on show: column, row
brow = $53
bset = $54                      ; character set on show (0/1)
bsave = $55                     ; 9 chars under the block
ncol = $5e                      ; bird block for the next vblank
nrow = $5f
nset = $60
nsave = $61                     ; 9
nvalid = $6a                    ; 1: a new block is waiting for the vblank
bshift = $6b                    ; image shift 0-3 (multicolour pixels)
bys = $6c                       ; image's row within the block's top row
cell = $6e
skey = $6f                      ; s key held last tick
pt = $80                        ; pointers ($70-$7f: the music player)
pt2 = $82
pt3 = $84
tmp = $86
tmp2 = $87
tmp3 = $88
mdue = $89                      ; 1: the tick wants a music step
sbcell = $8a                    ; bar: the cell the last fill ended in
spc = $8b                       ; 1: space held (start key)
dbg_space = $8e                 ; debug: non-zero presses space once loaded
dbg_auto = $8f                  ; debug: non-zero plays by itself

*=mb+$0d50                         ; the fade (every module's tune fades out at the
lowpart                         ; end) and its scratch, the effects, drawall: a second
        incasm "fadekit.asm"    ; part, past SlopLoad's player at $c000
        incasm "fadescr.asm"    ; (tools/build.py splits it off)

; effects: a = 1 flap, 2 point, 3 hit; a lower one doesn't cut a
; higher one short
sfxflap lda #1
        bne sfxgo
sfxpoint
        lda #2
        bne sfxgo
sfxhit  lda #3
sfxgo   ldx mflags
        cpx #2
        beq @x                  ; a sid tune has every voice: no effects
        ldx sfxtime
        beq @go
        cmp sfxprio
        bcc @x
@go     sta sfxprio
        tax
        lda #0
        sta $d412               ; restart the envelope
        sta $d40e
        sta $d414
        lda sfxhi-1,x
        sta $d40f
        lda sfxad-1,x
        sta $d413
        lda sfxlen-1,x
        sta sfxtime
        lda sfxwave-1,x
        sta $d412
@x      rts

sfxhi   byte $30,$45,$06
sfxad   byte $08,$09,$0a
sfxlen  byte 3,6,4
sfxwave byte $81,$41,$81

; gate off when the effect's time is up; the point sound steps up
sfxtick lda sfxtime
        beq @x
        dec sfxtime
        bne @s
        ldx sfxprio
        lda sfxwave-1,x
        and #$fe
        sta $d412
        lda #0
        sta sfxprio
@x      rts
@s      lda sfxprio
        cmp #2
        bne @x
        lda sfxtime
        cmp #3
        bne @x
        lda #$5c
        sta $d40f
        rts

; ------------------------------------------------------------
; drawall  both screens and colour ram from scratch (screen off)
; ------------------------------------------------------------
drawall ldx #0
@sky    lda #c_sky
        sta scra,x
        sta scra+$100,x
        sta scra+$200,x
        sta scrb,x
        sta scrb+$100,x
        sta scrb+$200,x
        lda #col_green
        sta $d800,x
        sta $d900,x
        sta $da00,x
        inx
        beq @d
        txa                     ; (a tune playing on keeps time: a call
        and #$3f                ; every 64 bytes, gk_keep)
        bne @sky
        jsr gk_keep
        jmp @sky
@d      jsr gk_keep
        ldx #0
@low    lda #c_sky              ; to $..e7: rows 19.2-24
        sta scra+$300,x
        sta scrb+$300,x
        lda #col_green
        sta $db00,x
        inx
        cpx #$e8
        bne @low
        ldx #39
@g      lda #c_grass
        sta scra+800,x
        sta scrb+800,x
        lda #c_dirt
        sta scra+840,x
        sta scrb+840,x
        lda #c_dirte
        sta scra+880,x
        sta scrb+880,x
        lda #col_yellow+8
        sta $d800+840,x
        sta $d800+880,x
        lda #col_text
        sta $d800+920,x
        sta $d800+960,x
        dex
        bpl @g
        lda #$ff
        sta smode
        rts

        incasm "tables.asm"     ; (the texts: here since the kit's time counter took
lowend                          ; their room before the graphics at mb+$3000)

*=mb+$2000
mainpart
        incasm "modhead.asm"
        incasm "chars.asm"

*=mb+$2400

; ------------------------------------------------------------
; init  set up screen and sound; called once
;   in:   screen off, loader interrupt running
; ------------------------------------------------------------
init    jsr gk_musinit          ; before the bird's characters (2-3) are
        lda #0                  ; drawn over the header
        sta $d015
        sta dbg_auto
        jsr gk_bank             ; vic bank 3 (2 where a tool moved it)
        lda #0
        jsr gk_bord
        sta $d023               ; black outlines
        lda #col_sky
        sta $d021
        lda #col_white
        sta $d022               ; white highlights
        lda #0
        sta bestl
        sta besth
        sta exitreq
        sta mdue
        sta spc
        sta dbg_space
        sta front
        sta nfront
        sta sfxtime             ; (no effect left over: its gate-off would
        sta sfxprio             ; land on a tune's voice 3)
        lda #6
        sta ntscc
        lda #$a7
        sta rnd
        sta rnd+1
        jsr sidinit
        jsr musicgo
        jsr gk_keep             ; (a tune playing on keeps time while this
        jsr drawall             ; draws: at least once a frame, gk_keep)
        jsr gk_keep
        lda #$ff
        sta smode
        lda #64                 ; the bird's first block, in buffer a
        sta byh
        lda #7
        sta xs
        lda #1
        sta bset                ; so the first one drawn is set 0
        sta bfrm
        jsr gk_keep
        jsr birdpos
        jsr gk_keep
        jsr adopt
        jsr gk_keep
        lda musicon             ; (the first frame plays the tune, if one
        sta mdue                ; plays: a tune playing on, a frame after
        jsr newround            ; gk_kend's)
@new    jsr newstep
        lda st                  ; (st_title: 0)
        bne @new
        jsr gk_kend             ; (a tune playing on, a play call just now)
@sp     lda $d012               ; on to the lines of a split, 222-250, so that
        cmp #222                ; the first frame starts with its vertical
        bcc @sp                 ; blank (above them, frame takes it for a late
        cmp #251                ; one): its status is all new, 100 lines of
        bcs @sp                 ; work, and begun lower it ends past its split
        ; fall through

; ------------------------------------------------------------
; mus   the music, when a tick has asked for it
;   uses: a, x, y
; ------------------------------------------------------------
mus     lda mdue
        beq @x
        dec mdue                ; (0)
        jmp mplay
@x      rts

; ------------------------------------------------------------
; stop  silence; the core blanks the screen after
; ------------------------------------------------------------
stop    lda musicon
        beq @s
        jsr mstop
@s      lda #0
        sta $d418
        sta $d404
        sta $d40b
        sta $d412
        rts

; ------------------------------------------------------------
; frame  one frame: vblank, one tick, the status split
;   out:  carry set when the player has chosen to go on (only
;         asked for once ld_state bit 7 says the load is done)
; The split is the last thing before it returns: the core, or a chain's
; switch, shows the picture this leaves to its end and calls no more (up
; to 1.0-rc27 the split came first: the last frame had the status rows in
; the sky's blue)
; ------------------------------------------------------------
frame
@w2     bit $d011               ; vertical blank: line 251 on
        bmi @vb
        lda $d012
        cmp #251
        bcs @vb
        cmp #222                ; above the split: the music ran on into this
        bcs @w2                 ; frame (NTSC's 263 lines): its vertical blank
                                ; work at once, not a frame later with the
                                ; split's colours (MODULES.md: still recover)
@vb     lda #$1b                ; (the screen on before line 48, the first
        sta $d011               ; time too)
        lda v_d016
        sta $d016
        lda v_d021
        sta $d021
        jsr show
        lda ld_state
        lsr a
        bcc @tick               ; pal: every frame
        dec ntscc
        bne @tick
        lda #6
        sta ntscc
        bne @held               ; ntsc: hold every sixth
@tick   jsr tick
@held   lda $d012               ; the status line, while there is time for it
        cmp #166                ; before the split: all new it takes up to 80
        bcs @ns                 ; lines, an error's text 60, the bar's next
        jsr status              ; cell 20. Else in the next frame
@ns     ldx #$10                ; no scroll, multicolour, 38 columns
        ldy #0
@w1     bit $d011               ; status split, lines 222-250 (the work ran
        bmi @m                  ; past them: none, the next frame at once)
        lda $d012
        cmp #251
        bcs @m
        cmp #222
        bcc @w1
        stx $d016
        sty $d021
@m      jsr gk_exit             ; (c set: end, the music faded out first:
        bcs @e                  ; before this frame's, or a sid tune's last
        jsr mus                 ; call ran on into a picture with no frame
        clc                     ; of its own, its sky the status rows' black)
@e      rts                     ; the music here, in the wait for the vblank,
                                ; not in the tick's time

; ------------------------------------------------------------
; show  (vertical blank) the staged buffer and bird block
;   uses: a, x, y, pt, pt3
; ------------------------------------------------------------
show    lda nvalid
        beq @d18
        jsr unplace             ; the old block out of the old buffer
        lda nfront
        sta front
        jsr adopt               ; the new one into the new buffer
@d18    lda front
        beq @a
        lda #d018b
        bne @b
@a      lda #d018a
@b      sta $d018
        rts

; staged block -> on show
adopt   lda ncol
        sta bcol
        lda nrow
        sta brow
        lda nset
        sta bset
        ldx #8
@c      lda nsave,x
        sta bsave,x
        dex
        bpl @c
        lda #0
        sta nvalid
        ; fall through

; ------------------------------------------------------------
; place  bird characters into the buffer on show; cells over sky
;        yellow, over anything else they keep their green
; unplace  the saved characters back, cells green
;   uses: a, x, y, pt, pt3, tmp
; ------------------------------------------------------------
place   jsr blockptr
        lda #bset0
        ldx bset
        beq @s
        lda #bset1
@s      sta tmp
        ldx #0
@p      ldy cellofs,x
        lda bsave,x
        cmp #c_sky
        bne @g
        lda #col_bird
        bne @c
@g      lda #col_green
@c      sta (pt3),y
        lda cellchr,x           ; numbered down the columns
        clc
        adc tmp
        sta (pt),y
        inx
        cpx #9
        bne @p
        rts

unplace jsr blockptr
        ldx #0
@u      ldy cellofs,x
        lda bsave,x
        sta (pt),y
        lda #col_green
        sta (pt3),y
        inx
        cpx #9
        bne @u
        rts

; pt = the block's top left in the buffer on show, pt3 = colour ram
blockptr
        ldx brow
        lda rowlo,x
        clc
        adc bcol
        sta pt
        sta pt3
        lda rowhi,x
        adc #0
        sta pt3+1
        ora #$d8
        sta pt3+1
        and #3
        ldx front
        ora scrhi,x
        sta pt+1
birdx_  rts

; ------------------------------------------------------------
; birdlate  birdpos, but not late in the picture (after rows are copied,
; with a tune whose play call takes long, on NTSC): the block takes up to
; 85 lines and would run past the split. The field and the bird then move
; in the next frame, two steps at once. Never at a swap (copyrow 0): a
; short tick
; ------------------------------------------------------------
birdlate
        lda copyrow
        beq birdpos
        lda $d012
        cmp #160
        bcs birdx_
        ; fall through

; ------------------------------------------------------------
; birdpos  stage the bird's block for the next vblank: where it
; goes in the buffer that will be on show, what is under it, and
; its characters drawn in the set not on show
;   in:   byh, bfrm, xs, nfront (as they will be at the vblank)
;   uses: a, x, y, pt, pt2, tmp-tmp3
; ------------------------------------------------------------
birdpos lda xs                  ; the field's scroll, with the bird
        ora #$10                ; (birdlate may leave both)
        sta v_d016
        lda #birdx              ; x in the buffer: always even, as xs
        sec                     ; is odd, so whole multicolour pixels
        sbc xs
        tax
        lsr a
        lsr a
        lsr a
        sta ncol
        txa
        and #7
        lsr a
        sta bshift
        lda byh
        and #7
        sta bys
        lda byh
        lsr a
        lsr a
        lsr a
        sta nrow
        tax                     ; pt = top left in buffer nfront
        lda rowlo,x
        clc
        adc ncol
        sta pt
        lda rowhi,x
        adc #0
        ldx nfront
        ora scrhi,x
        sta pt+1
        ldx #0
@g      ldy cellofs,x
        lda (pt),y
        cmp #bset0              ; a bird character: this buffer is on
        bcc @k                  ; show and the block overlaps itself;
        cmp #bset1+9            ; what is under it is in bsave
        bcs @k
        lda nrow                ; (c clear)
        adc celly3,x
        sec
        sbc brow
        sta tmp                 ; row in the old block
        asl a
        adc tmp                 ; x3
        adc ncol
        adc cellx,x
        sec
        sbc bcol
        tay
        lda bsave,y
@k      sta nsave,x
        inx
        cpx #9
        bne @g
        lda bset
        eor #1
        sta nset
        jsr render
        lda #1
        sta nvalid
        rts

; ------------------------------------------------------------
; render  the bird into the 9 characters of set nset. They are
; numbered down the columns (cellchr), so each column's three
; glyphs are 24 bytes in a row: copy the glyphs under the block in,
; then lay the image's 11 rows over each column from its row bys.
;   in:   nsave, nset, bfrm, bshift, bys
;   uses: a, x, y, pt, pt2, pt3, tmp, tmp2, cell
; ------------------------------------------------------------
render  ldx nset                ; pt2 = the set's first glyph
        lda setlo,x
        sta pt2
        lda #>chrset
        sta pt2+1
        ldx #8                  ; x = cell, down the columns
@cell   ldy cellchr,x           ; (the transpose: its nsave index)
        lda nsave,y
        ldy x8p7,x              ; y = the cell's last byte in the set
        cmp #c_sky
        bne @copy
        lda #0                  ; sky: blank
        sta (pt2),y
        dey
        sta (pt2),y
        dey
        sta (pt2),y
        dey
        sta (pt2),y
        dey
        sta (pt2),y
        dey
        sta (pt2),y
        dey
        sta (pt2),y
        dey
        sta (pt2),y
        jmp @next
@copy   sta tmp                 ; pt = glyph - 8 x cell, so that
        lsr a                   ; (pt),y reads it with the same y
        lsr a
        lsr a
        lsr a
        lsr a
        ora #>chrset
        sta pt+1
        lda tmp
        asl a
        asl a
        asl a
        sec
        sbc x8,x
        sta pt
        bcs @c8
        dec pt+1
@c8     lda (pt),y
        sta (pt2),y
        dey
        lda (pt),y
        sta (pt2),y
        dey
        lda (pt),y
        sta (pt2),y
        dey
        lda (pt),y
        sta (pt2),y
        dey
        lda (pt),y
        sta (pt2),y
        dey
        lda (pt),y
        sta (pt2),y
        dey
        lda (pt),y
        sta (pt2),y
        dey
        lda (pt),y
        sta (pt2),y
@next   dex
        bpl @cell
        lda bfrm                ; pt3 = the image's first column, less
        asl a                   ; bys: y = bys + row reads both
        asl a
        adc bshift              ; (carry clear: bfrm x 4 < 12)
        tax
        lda imglo,x
        sec
        sbc bys
        sta pt3
        lda imghi,x
        sbc #0
        sta pt3+1
        lda bys
        clc
        adc #bird_h
        sta tmp                 ; y's end
        lda #3
        sta cell                ; columns to go
@col    ldy bys
@row    lda (pt3),y
        beq @nx                 ; nothing drawn in this byte
        sta tmp2
        tax
        lda (pt2),y
        and invmask,x
        ora tmp2
        sta (pt2),y
@nx     iny
        cpy tmp
        bne @row
        dec cell
        beq @x
        lda pt2                 ; next column: glyphs +24, image +11
        clc
        adc #24
        sta pt2
        lda pt3
        clc
        adc #bird_h
        sta pt3
        bcc @col
        inc pt3+1
        bne @col
@x      rts


; ------------------------------------------------------------
; tick  one step of the game
; ------------------------------------------------------------
tick    inc frm
        inc tmr
        bne @t
        dec tmr                 ; stays at 255
@t      jsr readfire
        jsr sfxtick
        lda musicon
        pha
        jsr soundkey
        jsr startkey
        lda musicon             ; a music step at the next split (so
        sta mdue                ; at the tick's rate: 5 in 6 on ntsc)
        lda #col_sky
        ldx flash
        beq @nf
        dec flash
        lda #col_white
@nf     sta v_d021
        pla                     ; the music just turned on: its init has had this
        eor musicon             ; tick's time (NTSC: the next split was missed)
        beq @go
        rts
@go     lda st
        cmp #st_play
        beq t_play
        cmp #st_dead
        beq t_dead
        cmp #st_over
        bcc t_title             ; (0)
        beq t_over
        jmp newstep

; ---- get ready: the bird bobs, fire starts (the program starts as
; soon as it's in, unless -wait: the kit's startkey) ----
t_title lda frm
        lsr a
        lsr a
        and #15
        tax
        lda bob,x
        clc
        adc #64
        sta byh
        jsr wings
        lda fpress              ; fire plays
        bne @go
        jmp birdpos
@go     inc st                  ; st_play
        lda #0
        sta tmr
        sta copyrow             ; build the hidden buffer from now on
        ldx #txr1               ; messages away (early: before the beam)
        jsr clearspan
        ldx #txr2
        jsr clearspan
        ldx #txr3
        jsr clearspan
        jsr flap
        jmp birdpos

; ---- playing ----
t_play  lda fpress
        beq @nf
        jsr flap
@nf     jsr fall
        lda byh
        cmp #groundy-hity1
        bcc @air
        jmp die
@air    jsr scroll
        jsr pipes
        jsr wings
        jmp birdlate
tobird  jmp birdpos

; ---- hit: fall to the ground ----
t_dead  jsr fall
        lda #2
        sta bfrm
        lda byh
        cmp #birdmax
        bcc tobird
        lda #birdmax
        sta byh
        inc st                  ; st_over
        lda #0
        sta tmr
        ldx #<tx_over           ; the messages, over whatever is there
        ldy #>tx_over
        lda #txr1
        jsr span
        jmp best

; ---- game over: once loaded, the program starts (gk_done: with -wait,
; the end of a game); before, a lockout, then fire plays again ----
t_over  jsr gk_done
        bcc @nl
        jmp birdpos
@nl     lda tmr
        cmp #lockout
        bcc @x
        bne @ready
        ldx #<tx_again          ; once: "press fire"
        ldy #>tx_again
        lda #txr3
        jsr span
@ready  lda fpress
        bne @again
@x      jmp birdpos
@again  jmp newround

; debug: flap when below the middle of the next gap; once the
; program is loaded, stop flapping so the round ends
;   out:  a = 0 to flap (as if held), $10 not
autopilot
        lda st
        cmp #st_play
        beq @play
        lda frm                 ; title, game over: press now and then
        and #16
        rts
@play   bit ld_state
        bmi @no
        lda #$ff
        sta tmp                 ; nearest pipe still ahead
        tax
        ldy #3
@f      lda pc4,y
        cmp #10
        bcc @n
        cmp tmp
        bcs @n
        sta tmp
        lda pgap,y
        tax
@n      dey
        bpl @f
        txa
        bmi @mid
        asl a
        asl a
        asl a
        clc
        adc #(gaprows*8-hity1-hity0)/2
        bne @c
@mid    lda #72
@c      cmp byh
        bcs @no                 ; above the target: let it fall
        lda vyh
        bmi @no                 ; rising already
        lda #0                  ; held
        rts
@no     lda #$10
        rts

; ------------------------------------------------------------
; flap / fall / die
; ------------------------------------------------------------
flap    lda #flaplo
        sta vyl
        lda #flaphi
        sta vyh
        jmp sfxflap

fall    lda vyl
        clc
        adc #grav
        sta vyl
        lda vyh
        adc #0
        bmi @st                 ; rising: no cap
        cmp #maxfall
        bcc @st
        lda #0
        sta vyl
        lda #maxfall
@st     sta vyh
        lda byl
        clc
        adc vyl
        sta byl
        lda byh
        adc vyh
        ldx vyh
        bpl @ok
        bcs @ok                 ; rising, still on screen
        lda #0                  ; at the top: stop there
        sta byl
        sta vyl
        sta vyh
@ok     sta byh
        rts

die     lda byh                 ; (a fall may end below the grass: the block then
        cmp #birdmax            ; took row 21's dirt, and its colour for good)
        bcc @up
        lda #birdmax
        sta byh
@up     inc st                  ; st_dead (from st_play)
        lda #0
        sta tmr
        sta vyl
        sta vyh
        lda #3
        sta flash
        jsr sfxhit
        jmp birdlate            ; (rows may be copied already in this tick)

; the best score, as the bird lands
best    lda sch                 ; (not in the hit's tick: it may be one of
                                ; the longest, with rows to copy)
        cmp besth
        bcc @x
        bne @new
        lda scl
        cmp bestl
        bcc @x
@new    lda scl
        sta bestl
        lda sch
        sta besth
        jsr drawscore
@x      jmp birdpos

; wings: a frame every 4 ticks, up-mid-down-mid
wings   lda frm
        lsr a
        lsr a
        and #3
        tax
        lda wingseq,x
        sta bfrm
        rts

; ------------------------------------------------------------
; scroll  move the play field 2 px; at a whole character swap
; the buffers and start building the next one
; ------------------------------------------------------------
scroll  lda xs
        sec
        sbc #2
        bpl @nos
        adc #8                  ; (c clear)
        sta xs
        jsr swap
        jmp build
@nos    sta xs
        jmp build

; the new character column is already in the back buffer
swap    lda front
        eor #1
        sta nfront
        ldx #3                  ; pipes move one column left
@p      lda pc4,x
        bmi @n
        sec
        sbc #1
        bcs @k
        lda #$ff                ; gone off the left
@k      sta pc4,x
@n      dex
        bpl @p
        lda pend                ; a pipe entering on the right
        bmi @np
        ldx #3
@f      lda pc4,x
        bmi @put
        dex
        bpl @f
        bmi @np
@put    lda #43
        sta pc4,x
        lda pend
        sta pgap,x
        lda #0
        sta pdone,x
        lda #$ff
        sta pend
@np     jsr gencol
        lda #$ff
        sta copyrow
        rts

; ------------------------------------------------------------
; build  copy half of the play field into the back buffer, one
; character left (the bird's characters swapped for what is
; under them); then the new column. Never the buffer on show.
; ------------------------------------------------------------
build   lda copyrow
        cmp #$ff
        bne @go
        lda #0                  ; the swap shows at the next vblank:
        sta copyrow             ; start after it
        rts
@go     cmp #20
        bcs @col
        sta tmp                 ; band start: 0, 7 or 14
        ldx #0                  ; x = band + 3 if b is on show
        cmp #7
        bcc @b
        inx
        cmp #14
        bcc @b
        inx
@b      lda bandend,x
        sta copyrow
        lda front
        beq @a
        inx
        inx
        inx
@a      lda cplo,x
        sta @j+1
        lda cphi,x
        sta @j+2
@j      jsr $ffff               ; the band, one run (birdgfx.asm)
        ldx #0                  ; the bird's rows in it: what is under
@bird   txa                     ; them, one character to the left
        clc
        adc brow
        cmp tmp
        bcc @nb
        cmp copyrow
        bcs @nb
        tay
        lda rowlo,y
        sta pt2
        lda rowhi,y
        ldy front
        adc scrhi,y             ; (c clear)
        eor #$0c                ; screen a <-> b: the back buffer
        sta pt2+1
        stx tmp2
        txa
        asl a
        adc tmp2                ; x3: the row's first bsave cell
        tax
        ldy bcol
        dey                     ; one to the left in the copy
        lda bsave,x
        sta (pt2),y
        iny
        lda bsave+1,x
        sta (pt2),y
        iny
        lda bsave+2,x
        sta (pt2),y
        ldx tmp2
@nb     inx
        cpx #3
        bne @bird
        lda copyrow
        cmp #20                 ; the last band: the column too, before
        beq @col                ; the swap that the next tick may make
        rts
@col    bne @x                  ; 21: done
        lda #21
        sta copyrow
        ldy front               ; the back buffer's column 39
        lda scrhi,y
        eor #$0c                ; screen a <-> b
        sta pt+1
        lda #39
        sta pt
        ldx #0
@c      ldy #0
        lda newcol,x
        sta (pt),y
        lda pt
        clc
        adc #40
        sta pt
        bcc @nc
        inc pt+1
@nc     inx
        cpx #20
        bne @c
@x      rts

; ------------------------------------------------------------
; gencol  the next column of pipe or sky into newcol
; ------------------------------------------------------------
gencol  lda gk
        cmp #4
        bcc @pipe
        ldx #19
        lda #c_sky
@s      sta newcol,x
        dex
        bpl @s
        bmi @count
@pipe   sta tmp                 ; column 0-3 of the pipe
        cmp #0                  ; (a store sets no flags)
        bne @nr
        lda ggap
        sta pend                ; registers at the next swap
@nr     ldx #0
@r      txa                     ; row - (gap - 2): 0-9 near the gap
        sec
        sbc ggap
        clc
        adc #2
        cmp #gaprows+4
        bcs @body
        tay
        lda gapchars,y
        cmp #c_sky
        beq @put
        bne @add
@body   lda #c_body
@add    clc
        adc tmp
@put    sta newcol,x
        inx
        cpx #20
        bne @r
        inc gk
@count  dec gcount
        bne @x
        lda #pipeevery
        sta gcount
        lda #0
        sta gk
        jsr random
        and #7
        clc
        adc #4                  ; gap top row 4-11
        sta ggap
@x      rts

; chars from two rows above the gap to two below, as offsets
gapchars
        byte c_capt,c_capb,c_sky,c_sky,c_sky,c_sky,c_sky,c_sky,c_capt,c_capb

; ------------------------------------------------------------
; pipes  collisions and scoring against the pipes on show
; ------------------------------------------------------------
pipes   ldx #3
@p      lda pc4,x
        cmp #25
        bcs @n                  ; far right (or empty)
        asl a
        asl a
        asl a
        clc
        adc xs                  ; screen x + 32 of the pipe
        cmp #birdx+hitx1+32-4   ; body starts 4 px in
        bcs @n
        cmp #birdx+hitx0+32-28+1
        bcc @past
        lda pgap,x              ; level with it: in the gap?
        asl a
        asl a
        asl a
        sec
        sbc #hity0
        bcc @hit
        cmp byh
        beq @in                 ; level with the edge: not a hit
        bcs @hit                ; head above the gap
@in     clc
        adc #gaprows*8-hity1+hity0
        cmp byh
        bcc @hit                ; feet below it
        bcs @n
@past   lda pdone,x
        bne @n
        inc pdone,x
        jsr addpoint
@n      dex
        bpl @p
        rts
@hit    pla                     ; leave t_play: die
        pla
        jmp die

addpoint
        txa                     ; score + 1 in bcd, without decimal mode
        pha                     ; (the loader's interrupt doesn't cld)
        inc scl
        lda scl
        and #15
        cmp #10
        bcc @d
        lda scl
        adc #5                  ; (carry set: + 6) the next ten
        cmp #$a0
        bcc @s
        ldx sch                 ; the hundreds, up to 999
        cpx #9
        lda #$99
        bcs @s
        inc sch
        lda #0
@s      sta scl
@d
        jsr sfxpoint
        jsr drawscore
        pla
        tax
        rts

; ------------------------------------------------------------
; newround  the title scene, drawn in the hidden buffer over the next
; ticks (newstep: the old one stands still meanwhile) and shown at the
; vblank after the last. All in one tick, it ran on past the next
; frame's status split: that frame had the status rows in the sky's blue
; newstep  its next step: five rows of sky a tick, then the column to
; come, then all that is seen
; ------------------------------------------------------------
newround
        lda #st_new
        sta st
        lda #0                  ; (the row it is at)
        sta copyrow
        rts

newstep ldx copyrow
        cpx #20
        bcs @rest
        lda front               ; the hidden buffer: sky
        eor #1
        tay
        lda rowlo,x
        sta pt
        lda rowhi,x
        ora scrhi,y
        sta pt+1
        ldy #200
        lda #c_sky
@c      dey
        sta (pt),y
        bne @c
        txa                     ; (carry clear)
        adc #5
        sta copyrow
        jmp gk_keep             ; (init's: a tune playing on keeps time)
@rest   bne @last
        inc copyrow
        ldx #3
        lda #$ff
        sta pend
@p      sta pc4,x
        dex
        bpl @p
        lda #4
        sta gk
        lda #3
        sta gcount
        lda #8
        sta ggap
        jmp gencol
@last   lda front
        eor #1
        sta nfront
        ldx #<tx_title          ; the messages (first: before the beam)
        ldy #>tx_title
        lda #txr1
        jsr span
        ldx #<tx_ready
        ldy #>tx_ready
        lda #txr2
        jsr span
        ldx #<tx_again
        ldy #>tx_again
        lda #txr3
        jsr span
        lda #0
        sta st                  ; (st_title)
        sta tmr
        sta scl
        sta sch
        sta flash
        sta vyl
        sta vyh
        sta byl
        lda #7
        sta xs
        lda #$17
        sta v_d016
        lda #col_sky
        sta v_d021
        jsr drawscore
        jsr gk_keep
        lda #64
        sta byh
        jsr wings
        jmp birdpos

; ------------------------------------------------------------
; span  a message, centred in its 12-cell span, hi-res white: only
;       the text's own cells change, so a pipe beside it stays whole.
;       Into the buffer on show and the one to be shown next (nfront),
;       early in a tick (before the beam reaches the row).
;   in:   x/y = text (length first), a = row
; clearspan  span x back to sky, multicolour green
; ------------------------------------------------------------
span    stx pt2
        sty pt2+1
        tax
        ldy #0
        lda (pt2),y             ; length
        beq @x
        sta tmp
        lda #txw                ; centred
        sec
        sbc tmp
        lsr a
        clc
        adc #txcol
        adc rowlo,x
        sta tmp3                ; offset of the text's first cell
        sta pt3
        lda rowhi,x
        adc #0
        sta tmp2
        ora #$d8
        sta pt3+1
        ldy tmp                 ; hi-res white
        dey
        lda #col_text
@s      sta (pt3),y
        dey
        bpl @s
        ldx front               ; the buffer on show
        jsr @one
        ldx nfront              ; and the next one, if another
        cpx front
        beq @x
@one    lda tmp3
        sta pt
        lda tmp2
        ora scrhi,x
        sta pt+1
        ldy #0
@t      iny
        lda (pt2),y
        dey
        sta (pt),y
        iny
        cpy tmp
        bne @t
@x      rts

clearspan
        lda rowlo,x
        clc
        adc #txcol
        sta pt
        sta pt3
        lda rowhi,x
        adc #0
        sta tmp2
        ora #$d8
        sta pt3+1
        lda tmp2
        ora #>scra
        sta pt+1
        ldy #txw-1
@c      lda #c_sky
        sta (pt),y
        lda pt+1
        eor #$0c                ; screen a <-> b
        sta pt+1
        lda #c_sky
        sta (pt),y
        lda #col_green
        sta (pt3),y
        dey
        bpl @c
        rts

; ------------------------------------------------------------
; drawscore  row 23: "SCORE nnn" left, "BEST nnn" right, both
; buffers (cells already hi-res white)
; ------------------------------------------------------------
drawscore
        ldx #0
@a      lda tx_score+1,x
        sta scra+920+2,x
        sta scrb+920+2,x
        inx
        cpx #5
        bne @a
        ldx #0
@b      lda tx_best+1,x
        sta scra+920+28,x
        sta scrb+920+28,x
        inx
        cpx #4
        bne @b
        lda scl
        ldy sch
        ldx #8
        jsr bcd3
        lda bestl
        ldy besth
        ldx #33
        ; fall through

; three digits of bcd y:a at row 23, column x (no leading zeros)
bcd3    sta tmp
        sty tmp2
        lda #0
        sta pt                  ; non-zero once a digit was put
        lda tmp2
        and #15
        jsr @dig
        lda tmp
        lsr a
        lsr a
        lsr a
        lsr a
        jsr @dig
        lda #1
        sta pt                  ; the last digit always
        lda tmp
        and #15
@dig    bne @put                ; (the flags its callers' and, lsr)
        ldy pt
        bne @put
        lda #c_sky              ; leading zero: blank
        bne @w
@put    ldy #1
        sty pt
        ora #$30
@w      sta scra+920,x
        sta scrb+920,x
        inx
        rts

; ---- tables ----
bob     byte 0,1,2,3,3,4,4,4,4,4,3,3,2,1,0,0
wingseq byte 0,1,2,1
scrhi   byte >scra,>scrb
rowlo   byte <0,<40,<80,<120,<160,<200,<240,<280,<320,<360,<400,<440,<480
        byte <520,<560,<600,<640,<680,<720,<760,<800,<840,<880,<920,<960
rowhi   byte >0,>40,>80,>120,>160,>200,>240,>280,>320,>360,>400,>440,>480
        byte >520,>560,>600,>640,>680,>720,>760,>800,>840,>880,>920,>960
cellofs byte 0,1,2,40,41,42,80,81,82
cellx   byte 0,1,2,0,1,2,0,1,2
celly3  byte 0,0,0,1,1,1,2,2,2
bandend byte 7,14,20
cplo    byte <cpa0,<cpa1,<cpa2,<cpb0,<cpb1,<cpb2
cphi    byte >cpa0,>cpa1,>cpa2,>cpb0,>cpb1,>cpb2
cellchr byte 0,3,6,1,4,7,2,5,8    ; cell (row by row) -> character (down the columns), and back
x8      byte 0,8,16,24,32,40,48,56,64,72,80,88,96,104,112,120,128,136,144,152
x8p7    byte 7,15,23,31,39,47,55,63,71
setlo   byte <chrset+bset0*8,<chrset+bset1*8   ; (both in page >chrset)
imglo   byte <birdimg,<birdimg+33,<birdimg+66,<birdimg+99
        byte <birdimg+132,<birdimg+165,<birdimg+198,<birdimg+231
        byte <birdimg+264,<birdimg+297,<birdimg+330,<birdimg+363
imghi   byte >birdimg,>birdimg+33,>birdimg+66,>birdimg+99
        byte >birdimg+132,>birdimg+165,>birdimg+198,>birdimg+231
        byte >birdimg+264,>birdimg+297,>birdimg+330,>birdimg+363

        incasm "modkit.asm"
codeend
        incasm "birdgfx.asm"

runend                          ; what a tick uses ends here, below screen a (tools/build.py
                                ; checks it: a text past it was drawn over, and stext ran wild)
        incasm "modinit.asm"    ; (init only: in screen a, which drawall draws over after)
c_space = c_sky
