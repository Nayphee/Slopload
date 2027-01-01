; ------------------------------------------------------------
; chute.asm  -  Chute-Load: a plane crosses the sky; fire jumps. He
; falls free a moment, then the canopy opens: left and right steer a
; little, up slows his fall, down sinks fast. The wind (the arrows on the score line, the
; windsock, the clouds) carries him, and changes as he comes down; the
; gulls cross in their lanes, and one touch tumbles him. Land on the
; target: its mark scores most, the rest of the pad less, the grass
; costs a man. Three safe landings and the winds rise, more gulls fly,
; the pad narrows. A SlopLoad module (MODULES.md).
;
; What crosses the sky is characters: the plane, the gulls and the
; clouds are each 12 multicolour pixels by 8 lines in four cells of a
; row of their own, and every 2-pixel step of each is in the character
; set already (mkdata.py), so moving one is four screen codes. The tick
; only changes tables; the vertical blank (vbwork) writes what changed,
; from the top row down, so nothing tears.
;
; The jumper is the one sprite (one on any raster line: g_jitter has
; the 8 cycles it costs). A gull's hit is the VIC's own sprite-to-
; background collision, read each vertical blank: a touch on the screen
; the player saw, to the pixel. A gull's pixels are the two pairs the
; VIC counts as foreground, a cloud's the one it doesn't; he never
; overlaps anything else that is (the plane: only his body shows until
; the canopy opens below it; the ground: his feet stop a line above it;
; the windsock: outside the pixels he keeps to).
;
; Memory (vic bank 3): characters mb+$2000-$27ff (256; the header is
; characters 0-3), the screen mb+$2800, the sprite's frames mb+$2c00,
; code after; a second part at mb+$0bc0 (the fade, the sound effects,
; the texts). Zero page $10-$6f.
; ------------------------------------------------------------
        incasm "abi.asm"

; ---- memory ----
mb = $c000                      ; the module's VIC bank, as built (bank 3); a tool
                                ; moves a module a bank down for a chain: every
                                ; address in the bank is mb+ (its relocations)
chr = mb+$2000                  ; the character set
scra = mb+$2800                 ; one screen: the kit's two are the same
scrb = scra
d018v = $a8                     ; screen mb+$2800, characters mb+$2000
sprblk = mb+$2c00               ; the jumper's frames (64 bytes each)
sprp0 = $b0                     ; ... their first pointer: $2c00 / 64
sprptr = scra+$3f8              ; sprite 0's pointer

; ---- the standard parts ----
g_claim = codeend               ; end of the memory claimed
g_jitter = 56                   ; 48 + 8 for the sprite (MODULES.md); measured (tests/jitter.py
                                ; --module chute --auto 2): 99.9% 51 pal and ntsc, 50 c128; max 59
g_border = 1                    ; it leaves the border to the loader (gk_bord)
g_sfx = 1                       ; it makes effects on voice 3 (beside SlopLoad's player)
g_wait = 1                      ; with -wait it plays on until SPACE (the kit's)
g_count = 1                     ; with -countdown its status line counts blocks (the kit's)
g_end = 1                       ; with -waitgame it plays on until a game ends (gk_done)
g_share = 35                    ; the most of the cpu (%) the loader may take
gk_barhalf = 0                  ; the status bar: 9 characters, 1 px a step
gk_srow = 24*40                 ; the status line: row 24

; ---- the sky ----
msgrow = 1                      ; the message row (row 0: the score line)
ground = 22                     ; the grass and the pad's row (row 23: the earth)
sockrow = 20                    ; the windsock's (its pole in column 1, rows 20-21)
nobj = 8                        ; what flies: the plane, two clouds, five gulls
skycol = 8+1                    ; the sky's colour ram: multicolour, white (the gulls)
planecol = 8+2                  ; row 2's: red (the plane)
grasscol = 8+5                  ; the ground's: green
padcol = 8+2                    ; the pad's and the windsock's: red
nmen = 3                        ; men a game
landt = 90                      ; ticks a landing shows before the next jump
lockout = 50                    ; ticks before game over takes fire
toplevel = 4                    ; the last row of the level table

; ---- states ----
st_title = 0
st_fly = 1                      ; the plane flying: fire jumps
st_over = 2
st_fall = 3                     ; he is in the air
st_land = 4                     ; down: the next jump soon

; ---- zero page ($10-$8f; $70-$7f is the music player's) ----
st = $10                        ; state
tmr = $11                       ; ticks in this state (stays at 255)
frm = $12                       ; tick counter (kit)
ntscc = $13                     ; ntsc: 5 ticks in 6 frames
fire = $14                      ; (kit) $10 while held
fpress = $15                    ; (kit) $10: pressed this tick
spc = $16                       ; (kit) space held
skey = $17                      ; (kit) s held
exitreq = $18                   ; (kit) 1: start the program
smode = $19                     ; (kit) status line drawn: mode
sprog = $1a                     ; (kit) ... and progress
musicon = $1b                   ; (kit) 1: music playing
rnd = $1c                       ; (kit) 2 bytes
tmp = $1e                       ; (kit) scratch
tmp2 = $1f
tmp3 = $20
pt2 = $21                       ; (kit) 2
sbcell = $23                    ; (kit) the bar's last filled cell
pt = $24                        ; 2
cpt = $26                       ; the colour ram (2)
level = $28                     ; 0 on
men = $29                       ; men left
safe = $2a                      ; safe landings on this level (3: the next)
jxl = $2b                       ; his sprite's left edge, 1/16 screen pixels (16 bits)
jxh = $2c
jyl = $2d                       ; ... its top line, 1/16 lines
jyh = $2e
jvx = $2f                       ; his speed across, 1/16 pixels a tick (signed)
jvy = $30                       ; ... and down
jfr = $31                       ; his frame
jon = $32                       ; 1: he shows
jph = $33                       ; 0 falling free, 1 under the canopy, 2 tumbling
jt = $34                        ; ticks since he jumped (stays at 255)
stick = $35                     ; the stick: bit 0 up, 1 down, 2 left, 3 right (1: held)
wind = $36                      ; 0-6: 3 calm, below it blowing left, above it right
windt = $37                     ; ticks to its next change
wmax = $38                      ; the level's strongest (1-3)
padc = $39                      ; the pad's middle column
padw = $3a                      ; ... and cells each side of it (2 or 1)
spadc = $3b                     ; the pad as shown ($ff: none)
spadw = $3c
ssock = $3d                     ; the wind the windsock shows ($ff: none)
scl = $3e                       ; score, bcd (shown x 10): low two digits
sch = $3f                       ; ... high two
bestl = $40                     ; the best score, bcd
besth = $41
sfxp = $42                      ; the effect: its place in sfxdat (0: none)
sfxc = $43                      ; ... its last control byte
msgt = $44                      ; ticks the message row stays (0: for good)
rj = $45                        ; the title's rows being cleared: the next (0: none)
coll = $46                      ; the sprite's touches since the last tick ($d01f)
sthm = $47                      ; the theme shown ($ff: none yet)
sxl = $48                       ; the sprite's x, as the next frame shows it
sxh = $49                       ; ... its ninth bit
sy = $4a                        ; ... and y
jpl = $4b                       ; his left edge as a screen pixel (9 bits; the
jph2 = $4c                      ; autopilot: the plane's)
oxl = $50                       ; what flies: its x, 1/16 pixels, from 32 pixels left
oxh = $58                       ; of the screen (16 bits), 8 each
ocol = $60                      ; ... its first cell's column ($80: not shown)
oidx = $68                      ; ... and its cells' place in the table
dbg_space = $8e                 ; debug: non-zero presses space once loaded
dbg_auto = $8f                  ; debug: 1 plays until the program is in, 2 never loses a man

*=mb+$0bc0                      ; a second part, past SlopLoad's player at mb (it
lowpart                         ; ends at mb+$0ae9): the fade (every module's tune
        incasm "fadekit.asm"    ; fades out at the end) and its scratch, the sound
        incasm "fadescr.asm"    ; effects, the texts (tools/build.py splits it off)

; ------------------------------------------------------------
; sound effects on voice 3 (only beside SlopLoad's own player or no
; tune: any other tune has every voice). An effect: attack/decay,
; sustain/release, then a frequency (high byte) and control a tick,
; 0 ends (the gate off)
; ------------------------------------------------------------
sfx     lda mflags
        cmp #2
        beq @x
        lda #0
        sta $d412
        lda sfxdat,x
        sta $d413
        lda sfxdat+1,x
        sta $d414
        inx
        inx
        stx sfxp
@x      rts

sfxtick ldx sfxp
        beq @x
        lda sfxdat,x
        beq @end
        sta $d40f
        lda sfxdat+1,x
        sta $d412
        sta sfxc
        inx
        inx
        stx sfxp
@x      rts
@end    lda sfxc
        and #$fe
        sta $d412
        lda #0
        sta sfxp
        rts

sfxdat  byte 0                  ; (0: no effect)
e_jump = *-sfxdat               ; out of the plane: a falling whistle
        byte $00,$a0,$58,$11,$54,$11,$50,$11,$4c,$11,$48,$11,$44,$11,$40,$11
        byte $3c,$11,$38,$11,$34,$11,0
e_open = *-sfxdat               ; the canopy opens: a puff of noise, rising
        byte $00,$70,$18,$81,$24,$81,$30,$81,$3c,$81,0
e_gust = *-sfxdat               ; the wind changes: a gust
        byte $68,$00,$10,$81,$14,$81,$18,$81,$1c,$81,$20,$81,$1c,$81,$18,$81
        byte $14,$81,$10,$81,0
e_bird = *-sfxdat               ; a gull: a squawk
        byte $00,$a0,$60,$21,$50,$21,$68,$21,$48,$21,$60,$21,$40,$21,$58,$21
        byte $38,$21,0
e_land = *-sfxdat               ; on the pad: two notes
        byte $00,$b0,$2b,$11,$2b,$11,$2b,$11,$33,$11,$33,$11,$33,$11,$33,$11,0
e_bull = *-sfxdat               ; on the mark: up and up
        byte $00,$c0,$22,$21,$22,$21,$2b,$21,$2b,$21,$33,$21,$33,$21,$44,$21
        byte $44,$21,$56,$21,$56,$21,$66,$21,$66,$21,$66,$21,0
e_miss = *-sfxdat               ; on the grass: a thud
        byte $08,$00,$12,$81,$0e,$81,$0b,$81,$09,$81,$07,$81,$06,$81,0
e_level = *-sfxdat              ; a game, or a level: three notes
        byte $00,$b0,$22,$41,$22,$41,$22,$41,$2b,$41,$2b,$41,$2b,$41,$33,$41
        byte $33,$41,$33,$41,$33,$41,0
e_over = *-sfxdat               ; the game over: down and down
        byte $00,$c0,$33,$21,$33,$21,$33,$21,$2b,$21,$2b,$21,$2b,$21,$22,$21
        byte $22,$21,$22,$21,$19,$21,$19,$21,$19,$21,$19,$21,0

        incasm "texts.asm"
lowend

*=mb+$2000
mainpart
        incasm "modhead.asm"
        incasm "chars.asm"

*=sprblk
        incasm "sprites.asm"

; ------------------------------------------------------------
; init  once, the screen off: set up, draw, start the music
; ------------------------------------------------------------
init    jsr gk_musinit          ; first: the header is characters 0-3
        ldx #$5f                ; zero page $10-$6f clear
        lda #0
@z      sta $10,x
        dex
        bpl @z
        sta $d015
        jsr gk_bord             ; (the border: gk_bord, never sta $d020)
        sta dbg_space
        sta dbg_auto
        sta $d017               ; the sprite: normal size, in front
        sta $d01d
        sta $d01b
        sta $d023               ; the characters' black
        jsr gk_bank             ; vic bank 3 (2 where a tool moved it)
        lda #d018v
        sta $d018
        lda #$18
        sta $d016               ; multicolour, 40 columns
        lda #6
        sta ntscc
        lda #$a7
        sta rnd
        sta rnd+1
        lda #$ff
        sta smode               ; (the status line: drawn at the first frame)
        sta sthm                ; (the sky's colour: at the first frame)
        sta spadc
        sta ssock
        lda #1                  ; the jumper: multicolour, yellow, white, red
        sta $d01c
        sta $d022               ; the characters' white
        sta $d026
        lda #7
        sta $d025
        lda #2
        sta $d027
        ldx #nobj-1             ; nothing flying yet, nothing shown
@ob     lda #$80
        sta scol,x
        sta ocol,x
        lda #0
        sta oon,x
        sta owait,x
        sta odir,x
        sta sidx,x
        dex
        bpl @ob
        lda #1                  ; the plane from the left, the clouds in the sky
        sta oon
        sta oon+1
        sta oon+4
        lda #6
        sta oxh+1
        lda #15
        sta oxh+4
        jsr gk_keep             ; (a tune playing on keeps time while this
        jsr drawall             ; draws: at least once a frame, gk_keep)
        lda #nmen
        sta men
        jsr setlevel
        jsr newpad
        jsr newwind
        jsr drawhud
        jsr gk_keep
        jsr world               ; (everything where it goes, before it shows)
        jsr jshow
        jsr vbwork
        jsr sidinit
        jsr musicgo
        lda #7                  ; the title, in the sky (hi-res colours)
        sta txc
        ldx #<tx_title
        ldy #>tx_title
        lda #5
        jsr ctext
        lda #1
        sta txc
        ldx #<tx_t1
        ldy #>tx_t1
        lda #6
        jsr ctext
        ldx #<tx_t2
        ldy #>tx_t2
        lda #7
        jsr ctext
        lda #3
        sta txc
        ldx #<tx_t3
        ldy #>tx_t3
        lda #8
        jsr ctext
        ldx #<tx_t4
        ldy #>tx_t4
        lda #9
        jsr ctext
        jsr gk_keep
        lda #7
        sta txc
        ldx #<tx_t5
        ldy #>tx_t5
        lda #msgrow
        jsr ctext
        jmp gk_kend             ; (a tune playing on: a play call just now)

; ------------------------------------------------------------
; stop  silence; the core blanks the screen (and the sprite) after
; ------------------------------------------------------------
stop    lda musicon
        beq @s
        jsr mstop
@s      lda #0
        sta $d418
        sta $d412
        rts

; ------------------------------------------------------------
; frame  one frame: the vertical blank, one tick, the status line
;   out:  carry set when the program should start
; ------------------------------------------------------------
frame
@w0     lda $d012               ; the last vertical blank over (line 0-250):
        cmp #251                ; the low byte first, then bit 8 (read the
        bcs @w0                 ; other way round, line 255 then 256 looks
        bit $d011               ; like line 0)
        bmi @w0
@w      bit $d011               ; then this one: line 251 on
        bmi @vb
        lda $d012
        cmp #251
        bcc @w
@vb     lda #$1b                ; screen on, 25 rows
        sta $d011
        jsr vbwork
        lda ld_state
        lsr a
        bcc @tick               ; pal: every frame
        dec ntscc
        bne @tick
        lda #6
        sta ntscc
        bne @held               ; ntsc: hold every sixth
@tick   jsr tick
@held   jsr status
        jmp gk_exit             ; (c set: end, the music faded out first)

; ------------------------------------------------------------
; vbwork  in the vertical blank: what the last tick decided, shown,
; from the top row down (the beam reaches row 2 first, at line 67).
; The sprite's touches of the frame just shown are gathered first
; ------------------------------------------------------------
vbwork  lda $d01f               ; (reading it clears it)
        ora coll
        sta coll
        lda level
        and #3
        cmp sthm
        beq @sp
        sta sthm                ; (colour registers only when they change)
        tax
        lda thsky,x
        sta $d021
@sp     lda sxl                 ; the jumper
        sta $d000
        lda sxh
        sta $d010
        lda sy
        sta $d001
        lda jfr
        clc
        adc #sprp0
        sta sprptr
        lda jon
        sta $d015
        ldx #0                  ; the plane (row 2), a cloud (row 4)
        jsr drawobj
        inx
        jsr drawobj
        jsr rowjob              ; the title's rows (5-9)
        ldx #2                  ; the rest (rows 7-19)
@o      jsr drawobj
        inx
        cpx #nobj
        bcc @o
        jsr drawsock            ; row 20
        jmp drawpad             ; row 22

; the sky, by level
thsky   byte 6,11,4,0

; ------------------------------------------------------------
; drawobj  what flies, number x: its four cells where the tick left it
; (ocol, oidx), the cells it had before blank when it moved on
;   uses: a, y, tmp, tmp2, pt (x kept)
; ------------------------------------------------------------
drawobj lda ocol,x
        cmp scol,x
        bne @mv
        lda oidx,x
        cmp sidx,x
        bne @wr
        rts                     ; as shown
@mv     ldy orow,x
        lda rowlo,y
        sta pt
        lda rowhi,y
        sta pt+1
        ldy scol,x              ; its old cells blank (a column off the
        lda #4                  ; screen, or $80 for none: 40 or more)
        sta tmp
@e      cpy #40
        bcs @en
        lda #c_space
        sta (pt),y
@en     iny
        dec tmp
        bne @e
        beq @w2
@wr     ldy orow,x
        lda rowlo,y
        sta pt
        lda rowhi,y
        sta pt+1
@w2     ldy ocol,x
        tya
        sta scol,x
        lda oidx,x
        sta sidx,x
        stx tmp2
        tax                     ; (x: its place in the cells)
        lda #4
        sta tmp
@d      cpy #40
        bcs @dn
        lda cells,x
        sta (pt),y
@dn     inx
        iny
        dec tmp
        bne @d
        ldx tmp2
        rts

; ------------------------------------------------------------
; rowjob  the title's text goes: a row of sky a frame (rows 5-9)
; ------------------------------------------------------------
rowjob  ldy rj
        beq @x
        jsr skyrow
        inc rj
        lda rj
        cmp #10
        bcc @x
        lda #0
        sta rj
@x      rts

; skyrow  row y: blank, the sky's colour ram
skyrow  lda rowlo,y
        sta pt
        sta cpt
        lda rowhi,y
        sta pt+1
        sec
        sbc #>(scra-$d800)
        sta cpt+1
        ldy #39
@c      lda #c_space
        sta (pt),y
        lda #skycol
        sta (cpt),y
        dey
        bpl @c
        rts

; ------------------------------------------------------------
; drawsock  the windsock, when the wind changes: the cell left of its
; pole or right of it
; ------------------------------------------------------------
drawsock
        ldx wind
        cpx ssock
        beq @x
        stx ssock
        lda sockl,x
        sta scra+sockrow*40
        lda sockr,x
        sta scra+sockrow*40+2
@x      rts
sockl   byte c_sockl,c_sockl,c_sockld,c_space,c_space,c_space,c_space
sockr   byte c_space,c_space,c_space,c_limp,c_sockrd,c_sockr,c_sockr

; ------------------------------------------------------------
; drawpad  the pad, when it moves: grass where it was, its cells (three
; or five) where it is
; ------------------------------------------------------------
drawpad lda padc
        cmp spadc
        bne @go
        lda padw
        cmp spadw
        beq @x
@go     lda spadc
        bmi @new                ; (none shown yet)
        sec
        sbc spadw
        tay
        lda spadw
        asl a
        tax
@e      lda #c_grass
        sta scra+ground*40,y
        lda #grasscol
        sta $d800+ground*40,y
        iny
        dex
        bpl @e
@new    lda padw
        sta spadw
        asl a
        sta tmp
        lda padc
        sta spadc
        sec
        sbc padw
        tay
        lda #2
        sec
        sbc padw
        tax
@d      lda padt,x
        sta scra+ground*40,y
        lda #padcol
        sta $d800+ground*40,y
        inx
        iny
        dec tmp
        bpl @d
@x      rts
padt    byte c_padout,c_padin,c_padmid,c_padin,c_padout

; ------------------------------------------------------------
; tick  one step of the game
; ------------------------------------------------------------
tick    inc frm
        inc tmr
        bne @t
        dec tmr                 ; stays at 255
@t      jsr readfire
        jsr readstick
        jsr startkey
        jsr soundkey
        lda musicon
        beq @m
        jsr mplay               ; the music: once a tick
@m      jsr sfxtick
        lda msgt                ; a message for a while
        beq @s
        dec msgt
        bne @s
        jsr clrmsg
@s      jsr world
        jsr @st
        lda #0                  ; (the sprite's touches: this tick has seen them)
        sta coll
        rts
@st     lda st
        cmp #st_fly
        beq t_fly
        cmp #st_over
        bne @n
        jmp t_over
@n      cmp #st_fall
        bne @n2
        jmp t_fall
@n2     cmp #st_land
        bne t_title
        jmp t_land

; ---- title: the sky as a game has it; fire starts one (the program
; starts as soon as it's in, unless -wait: the kit's startkey) ----
t_title lda fpress
        beq @x
        jmp newgame
@x      rts

; ---- the plane flying: the wind changes, fire jumps ----
t_fly   jsr windtick
        lda fpress
        beq @x
        jsr canjump
        bcc @x
        jmp jump
@x      rts

; ------------------------------------------------------------
; world  what flies, a step on: its x, then its first cell's column and
; its cells' place in the table (the picture for its heading and its
; frame, the 2-pixel step in it). One that leaves the screen comes back
; (objout); one waiting to, or off, shows nowhere
; ------------------------------------------------------------
world   ldx #nobj-1
@o      lda oon,x
        bne @on
        jmp @off
@on     lda owait,x
        beq @mv
        dec owait,x
        jmp @off
@mv     lda odir,x
        bne @lt
        lda oxl,x               ; right
        clc
        adc ospd,x
        sta oxl,x
        bcc @rc
        inc oxh,x
@rc     lda oxh,x
        cmp #>(xend*16)
        bcc @show
        jsr objout
        jmp @off
@lt     lda oxl,x               ; left
        sec
        sbc ospd,x
        sta oxl,x
        bcs @show
        dec oxh,x
        bpl @show
        jsr objout
        jmp @off
@show   ldy otype,x             ; its picture: 16 cells each
        beq @pl
        dey
        beq @gl
        lda #8*16               ; a cloud
        bne @sa
@pl     lda frm                 ; the plane: its propeller, its heading
        and #2
        asl a
        asl a
        asl a
        jmp @hd
@gl     txa                     ; a gull: its wings (each in its own time)
        asl a
        asl a
        clc
        adc frm
        and #8
        asl a
        ora #64
@hd     ldy odir,x
        beq @sa
        ora #32
@sa     sta tmp2
        lda oxl,x               ; the 2-pixel step: x / 32, 0-3
        lsr a
        lsr a
        lsr a
        and #$0c
        ora tmp2
        sta oidx,x
        lda oxh,x               ; the column: x / 128, less the 4 off screen
        sta tmp
        lda oxl,x
        asl a
        rol tmp
        lda tmp
        sec
        sbc #4
        sta ocol,x
        jmp @nx
@off    lda #$80
        sta ocol,x
@nx     dex
        bmi @wx
        jmp @o
@wx     rts

; ------------------------------------------------------------
; objout  number x has left the screen (or is new): the plane turns
; round, a gull comes back from either side after a while, a cloud
; comes round again
;   uses: a (x, y kept)
; ------------------------------------------------------------
objout  lda otype,x
        beq @plane
        cmp #2
        beq @cloud
        jsr rnd4
        and #1
        sta odir,x
        jsr rnd4
        and #63
        clc
        adc #20
        sta owait,x
        bne @edge
@plane  lda odir,x
        eor #1
        sta odir,x
        lda #30
        sta owait,x
        bne @edge
@cloud  lda #0
        sta owait,x
@edge   lda odir,x
        bne @r
        lda #0                  ; heading right: from the left
        sta oxl,x
        sta oxh,x
        rts
@r      lda #$ff                ; heading left: from the right
        sta oxl,x
        lda #>(xend*16)-1
        sta oxh,x
        rts

; ------------------------------------------------------------
; the wind: a new one for a jump, a step up or down as its time comes,
; and what shows it (the arrows; the clouds' speed and heading; the
; windsock is vbwork's)
; ------------------------------------------------------------
newwind jsr rnd4                ; 3 - wmax to 3 + wmax
        and #7
        sta tmp
        lda wmax
        asl a
        cmp tmp
        bcc newwind
        lda #3
        sec
        sbc wmax
        clc
        adc tmp
        sta wind
        jsr windtime
        jmp setwind

windtick
        dec windt
        bne wx
        jsr rnd4                ; a step: up or down, back from its limits
        and #1
        tax
        lda #3
        clc
        adc wmax
        cmp wind
        bne @a
        ldx #0
@a      lda #3
        sec
        sbc wmax
        cmp wind
        bne @b
        ldx #1
@b      txa
        beq @dn
        inc wind
        bne @set
@dn     dec wind
@set    jsr windtime
        ldx #e_gust
        jsr sfx
        jmp setwind
wx      rts

windtime
        ldx level
        cpx #toplevel
        bcc @l
        ldx #toplevel
@l      jsr rnd4
        and #63
        clc
        adc lvwt,x
        sta windt
        rts

setwind lda wind
        sec
        sbc #3
        bcs @r
        eor #$ff                ; blowing left
        adc #1
        ldx #1
        bne @c
@r      ldx #0
@c      stx odir+1
        stx odir+4
        tax                     ; (its strength, 0-3)
        lda cloudv,x
        sta ospd+1
        lda cloudw,x
        sta ospd+4
        jsr below
        ldx wind
        lda wa0,x
        sta scra+18
        lda wa1,x
        sta scra+19
        lda wa2,x
        sta scra+20
        rts
cloudv  byte 0,4,8,12           ; the clouds' speeds (1/16 pixels a tick)
cloudw  byte 0,3,6,9
wa0     byte c_arrl,c_space,c_space,c_space,c_arrr,c_arrr,c_arrr
wa1     byte c_arrl,c_arrl,c_space,c_dash,c_space,c_arrr,c_arrr
wa2     byte c_arrl,c_arrl,c_arrl,c_space,c_space,c_space,c_arrr

; ------------------------------------------------------------
; planepx  the plane's left edge as a screen pixel (jpl, jph2; it comes
; in from 32 left of the screen: negative there)
; canjump  can he jump now? c set: the plane is over the pixels he
; keeps to
; ------------------------------------------------------------
planepx lda oxh
        sta jph2
        lda oxl
        lsr jph2
        ror a
        lsr jph2
        ror a
        lsr jph2
        ror a
        lsr jph2
        ror a
        sec
        sbc #xbias
        sta jpl
        lda jph2
        sbc #0
        sta jph2
        rts

canjump lda owait
        bne @no
        jsr planepx
        lda jph2
        bmi @no
        lda jpl
        cmp #jx0
        lda jph2
        sbc #0
        bcc @no
        lda jpl
        cmp #<(jx1+1)
        lda jph2
        sbc #>(jx1+1)
        bcs @no
        sec
        rts
@no     clc
        rts

; ------------------------------------------------------------
; jump  out of the plane: under its middle, half its speed with him,
; falling free
; ------------------------------------------------------------
jump    lda oxl
        sec
        sbc #<(xbias*16)
        sta jxl
        lda oxh
        sbc #>(xbias*16)
        sta jxh
        lda #<(jtop*16)
        sta jyl
        lda #>(jtop*16)
        sta jyh
        lda ospd
        lsr a
        ldy odir
        beq @r
        eor #$ff
        clc
        adc #1
@r      sta jvx
        lda #vfree
        sta jvy
        lda #0
        sta jph
        sta jt
        sta jfr
        sta tmr
        lda #1
        sta jon
        lda #st_fall
        sta st
        jsr clrmsg
        jsr jshow
        ldx #e_jump
        jmp sfx

; ------------------------------------------------------------
; t_fall  in the air. Falling free he keeps what the plane gave him;
; then the canopy opens: his speed across goes a step a tick towards
; the wind's and the stick's, his fall towards the canopy's (the stick
; up: braking; down: sinking). A gull's touch (the frame just shown)
; tumbles him
; ------------------------------------------------------------
t_fall  inc jt
        bne @j
        dec jt
@j      lda jph
        cmp #2
        bne @n2
        lda frm                 ; tumbling: straight down, flailing
        lsr a
        lsr a
        and #1
        clc
        adc #7
        sta jfr
        jmp @move
@n2     cmp #0
        bne @open
        lda jt                  ; falling free
        cmp #freet
        bcc @mv0
        lda #1
        sta jph
        sta jfr
        ldx #e_open
        jsr sfx
@mv0    jmp @move
@open   lda coll                ; a gull?
        and #1
        beq @fly
        lda #2
        sta jph
        lda #0
        sta jvx
        lda #vtumble
        sta jvy
        ldx #<tx_bird
        ldy #>tx_bird
        lda #7
        jsr message
        lda #0
        sta msgt
        ldx #e_bird
        jsr sfx
        jmp @move
@fly    jsr windtick
        lda wind                ; the speed across he heads for
        sec
        sbc #3
        asl a                   ; (windv = 2 a step)
        sta tmp
        ldx #1                  ; ... and his frame
        lda stick
        and #4
        beq @nl
        lda tmp
        sec
        sbc #steer
        sta tmp
        ldx #2
@nl     lda stick
        and #8
        beq @nr
        lda tmp
        clc
        adc #steer
        sta tmp
        ldx #3
@nr     lda jvx
        sec
        sbc tmp                 ; (both small: no overflow)
        beq @vy
        bmi @up
        dec jvx
        jmp @vy
@up     inc jvx
@vy     ldy #vopen
        lda stick
        lsr a
        bcc @v0
        ldy #vslow              ; the stick up: braking
@v0     lsr a
        bcc @v1
        ldy #vsink              ; ... down: sinking (it wins)
        ldx #4
@v1     stx jfr
        cpy jvy
        beq @move
        bcs @vu
        dec jvy
        jmp @move
@vu     inc jvy
@move   ldx #0                  ; across
        lda jvx
        bpl @p
        dex
@p      clc
        adc jxl
        sta jxl
        txa
        adc jxh
        sta jxh
        lda jxl                 ; ... kept to his pixels
        cmp #<(jx0*16)
        lda jxh
        sbc #>(jx0*16)
        bcs @c1
        lda #<(jx0*16)
        sta jxl
        lda #>(jx0*16)
        sta jxh
        lda #0
        sta jvx
        beq @y
@c1     lda jxl
        cmp #<(jx1*16+1)
        lda jxh
        sbc #>(jx1*16+1)
        bcc @y
        lda #<(jx1*16)
        sta jxl
        lda #>(jx1*16)
        sta jxh
        lda #0
        sta jvx
@y      lda jyl                 ; down
        clc
        adc jvy
        sta jyl
        bcc @g
        inc jyh
@g      lda jyl
        cmp #<(jland*16)
        lda jyh
        sbc #>(jland*16)
        bcs @down
        jmp jshow
@down   lda #<(jland*16)        ; on the ground
        sta jyl
        lda #>(jland*16)
        sta jyh
        jsr jshow
        jmp landed

; ------------------------------------------------------------
; jshow  his sprite's registers for the next frame, and his left edge
; as a screen pixel (jpl, jph2)
; ------------------------------------------------------------
jshow   lda jxh
        sta jph2
        lda jxl
        lsr jph2
        ror a
        lsr jph2
        ror a
        lsr jph2
        ror a
        lsr jph2
        ror a
        sta jpl
        clc
        adc #24                 ; (screen pixel 0 = sprite x 24)
        sta sxl
        lda jph2
        adc #0
        sta sxh
        lda jyh
        sta tmp
        lda jyl
        lsr tmp
        ror a
        lsr tmp
        ror a
        lsr tmp
        ror a
        lsr tmp
        ror a
        clc
        adc #50                 ; (screen line 0 = sprite y 50)
        sta sy
        rts

; ------------------------------------------------------------
; dsign  how far he is from the pad's middle, in pixels (signed: tmp
; low, tmp3 high; negative left of it): his left edge + 8 - 8 x the
; pad's column. His feet's middle is 11.5 pixels from his left edge and
; the pad's 3.5 into its middle cell, so 0 is dead on: the mark (4
; pixels) is 1 either way, the middle three cells 11, all five 19
;   uses: a, x, y, tmp, tmp2, tmp3
; ------------------------------------------------------------
dsign   lda #0
        sta tmp2
        lda padc
        asl a
        asl a
        asl a
        rol tmp2
        sta tmp                 ; tmp2:tmp = 8 x the column
        lda jpl
        clc
        adc #8
        tax
        lda jph2
        adc #0
        tay
        txa
        sec
        sbc tmp
        sta tmp
        tya
        sbc tmp2
        sta tmp3
        rts

; ------------------------------------------------------------
; landed  on the ground: where? The mark, the pad, or the grass (a man
; lost: after a gull too)
; ------------------------------------------------------------
landed  lda #st_land
        sta st
        lda #0
        sta tmr
        lda jph
        cmp #2
        bne @where
        ldx #e_miss             ; (the gull's message stays)
        jsr sfx
        jmp @lost
@where  jsr dsign
        lda tmp3
        bpl @pos
        lda #0                  ; left of it: the distance
        sec
        sbc tmp
        sta tmp
        lda #0
        sbc tmp3
        sta tmp3
@pos    lda tmp3
        bne @miss
        lda tmp
        cmp #2
        bcc @bull
        cmp #12
        bcc @in
        ldx padw
        cpx #2
        bne @miss
        cmp #20
        bcc @out
@miss   ldx #<tx_miss
        ldy #>tx_miss
        lda #1
        jsr message
        lda #0
        sta msgt
        ldx #e_miss
        jsr sfx
@lost   lda #6
        sta jfr
        lda dbg_auto            ; (debug 2: he never runs out of men)
        cmp #2
        beq @x
        dec men
        jmp drawhud
@x      rts
@bull   ldx #<tx_bull
        ldy #>tx_bull
        lda #50
        bne @score
@in     ldx #<tx_in
        ldy #>tx_in
        lda #20
        bne @score
@out    ldx #<tx_out
        ldy #>tx_out
        lda #10
@score  sta tmp3
        pha
        lda #7
        jsr message
        lda #0
        sta msgt
@a      jsr addpoint
        dec tmp3
        bne @a
        jsr drawhud
        lda #5
        sta jfr
        inc safe
        pla
        cmp #50
        bne @l
        ldx #e_bull
        jmp sfx
@l      ldx #e_land
        jmp sfx

; ---- down: after a moment the next jump (a new pad, a new wind; three
; safe landings: the next level), or the game is over ----
t_land  lda tmr
        cmp #landt
        bcs @go
        rts
@go     lda men
        bne @next
        jmp over
@next   lda #0
        sta jon
        lda safe
        cmp #3
        bcc @same
        lda #0
        sta safe
        lda level
        cmp #99
        bcs @lv
        inc level
@lv     jsr setlevel
        ldx #<tx_level
        ldy #>tx_level
        lda #7
        jsr message
        lda #150
        sta msgt
        ldx #e_level
        jsr sfx
        jmp nextjump
@same   ldx #<tx_go
        ldy #>tx_go
        lda #7
        jsr message
        lda #100
        sta msgt
nextjump
        jsr newpad
        jsr newwind
        lda #st_fly
        sta st
        lda #0
        sta tmr
        rts

; ---- the game is over: a new best? ----
over    lda #st_over
        sta st
        lda #0
        sta tmr
        ldx #e_over
        jsr sfx
        lda sch
        cmp besth
        bcc @m
        bne @b
        lda scl
        cmp bestl
        bcc @m
@b      lda scl
        sta bestl
        lda sch
        sta besth
        jsr drawhud
@m      ldx #<tx_over
        ldy #>tx_over
        lda #1
        jsr message
        lda #0
        sta msgt
        rts

; ---- game over: once loaded, the program starts (gk_done: with -wait,
; SPACE alone); before, after a lockout, fire plays again ----
t_over  jsr gk_done
        lda tmr
        cmp #lockout
        bcc @x
        lda fpress
        beq @x
        jmp newgame
@x      rts

; ------------------------------------------------------------
; newgame  three men, the first level, the title's text away
; ------------------------------------------------------------
newgame lda #0
        sta scl
        sta sch
        sta level
        sta safe
        sta jon
        lda #nmen
        sta men
        jsr setlevel
        jsr drawhud
        lda #5
        sta rj
        ldx #<tx_go
        ldy #>tx_go
        lda #7
        jsr message
        lda #100
        sta msgt
        ldx #e_level
        jsr sfx
        jmp nextjump

; ------------------------------------------------------------
; setlevel  the level's plane speed, pad, strongest wind and gulls: as
; many as it has, each a little different in speed; a new one comes in
; from an edge (objout), one too many goes
; ------------------------------------------------------------
setlevel
        ldx level
        cpx #toplevel
        bcc @l
        ldx #toplevel
@l      stx tmp3
        lda lvspd,x
        sta ospd
        lda lvpad,x
        sta padw
        lda lvwind,x
        sta wmax
        lda lvgulls,x
        sta tmp2
        ldy #0
@g      ldx tmp3
        lda lvgspd,x
        ldx gorder,y            ; (x: the gull)
        cpy tmp2
        bcs @off
        clc
        adc gvar,y
        sta ospd,x
        lda oon,x
        bne @nx                 ; (flying already)
        lda #1
        sta oon,x
        jsr objout
        jmp @nx
@off    lda #0
        sta oon,x
@nx     iny
        cpy #5
        bcc @g
        rts

; the levels: the plane's speed (1/16 pixels a tick), the gulls flying
; and their speed, the pad's cells each side of its middle, the
; strongest wind, the ticks between its changes (and up to 63 more)
lvspd   byte 16,20,24,28,32
lvgulls byte 2,3,4,5,5
lvgspd  byte 10,12,14,16,20
lvpad   byte 2,2,1,1,1
lvwind  byte 1,2,3,3,3
lvwt    byte 190,150,110,80,60
gorder  byte 3,6,5,2,7          ; the gulls in the order they join: rows 10, 16, 13, 7, 19
gvar    byte 0,3,1,4,2          ; ... and what each adds to the level's speed

; what flies: its row, its kind (0 the plane, 1 a gull, 2 a cloud)
orow    byte 2,4,7,10,12,13,16,19
otype   byte 0,2,1,1,2,1,1,1
oon     byte 0,0,0,0,0,0,0,0    ; 1: flying
ospd    byte 0,0,0,0,0,0,0,0    ; its speed, 1/16 pixels a tick
odir    byte 0,0,0,0,0,0,0,0    ; 0 heading right, 1 left
owait   byte 0,0,0,0,0,0,0,0    ; ticks before it comes in
scol    byte 0,0,0,0,0,0,0,0    ; as shown: its first cell's column ($80: none)
sidx    byte 0,0,0,0,0,0,0,0    ; ... and its cells' place in the table

; newpad  the pad somewhere new: its middle in columns 6-33
newpad  jsr rnd4
        and #31
        cmp #28
        bcs newpad
        adc #6                  ; (carry clear)
        sta padc
        rts

; rnd4  the kit's random, four steps on: its low bits new (one step
; only shifts the last byte along)
rnd4    jsr random
        jsr random
        jsr random
        jmp random

; ------------------------------------------------------------
; readstick  the stick on port 2 (after the kit's readfire, which left
; the port's lines to it), or the autopilot's
; ------------------------------------------------------------
readstick
        lda dbg_auto
        bne autostick
        lda $dc00
        eor #$ff
        and #$0f
        sta stick
        rts

; autostick  (debug) under the canopy: towards where he will be over
; the pad's middle, 16 ticks on; sinking when the wind carries him away
; from it. Given up (dbg_auto 1, the program in): sinking, away from it
autostick
        lda #0
        sta stick
        lda st
        cmp #st_fall
        bne @x
        lda jph
        cmp #1
        bne @x
        jsr dsign
        lda dbg_auto
        cmp #2
        beq @play
        bit ld_state
        bpl @play
        lda #2+8                ; given up
        ldx tmp3
        bpl @set
        lda #2+4
@set    sta stick
@x      rts
@play   ldx #0                  ; where he is 16 ticks on
        lda jvx
        bpl @p
        dex
@p      clc
        adc tmp
        sta tmp
        txa
        adc tmp3
        sta tmp3
        bmi @right
        ora tmp
        beq @x
        lda #4                  ; right of it: left
        sta stick
        lda wind                ; ... and the wind blowing right: sink
        cmp #4
        bcc @x
        lda tmp3
        bne @dn
        lda tmp
        cmp #5
        bcc @x
@dn     lda stick
        ora #2
        sta stick
        rts
@right  lda #8                  ; left of it: right
        sta stick
        lda wind
        cmp #3
        bcs @x
        lda tmp
        cmp #$fc
        bcc @dn
        rts

; ------------------------------------------------------------
; autopilot  (debug, the kit's readfire) fire now and then on the title
; and after a game over; flying, a fresh press where a jump comes down
; on the pad with nothing steered (the wind's drift and the plane's
; throw allowed for), or past that place if it is behind already. With
; dbg_auto 1 it gives up once the program has loaded (a jump well away
; from the pad: the game ends), with 2 never
;   out:  a = 0 to press fire, $10 not
; ------------------------------------------------------------
autopilot
        lda st
        cmp #st_fly
        beq @fly
        cmp #st_fall
        beq @no
        cmp #st_land
        beq @no
        lda frm
        and #16
        rts
@fly    lda fire                ; held last tick: let go first
        bne @no
        jsr planepx
        jsr dsign               ; the plane's place against the pad's
        lda dbg_auto
        cmp #2
        beq @aim
        bit ld_state
        bpl @aim
        lda tmp3                ; given up: 64 pixels or more from it
        bpl @gp
        cmp #$ff
        bne @yes
        lda tmp
        cmp #$c1
        bcc @yes
        bcs @no
@gp     bne @yes
        lda tmp
        cmp #64
        bcs @yes
@no     lda #$10
        rts
@aim    ldx wind                ; the wind's drift
        ldy #0
        lda windd,x
        bpl @w
        dey
@w      clc
        adc tmp
        sta tmp
        tya
        adc tmp3
        sta tmp3
        lda ospd                ; the plane's throw: 3/4 of its speed, less 2
        lsr a
        lsr a
        sta tmp2
        asl a
        adc tmp2                ; (carry clear)
        sbc #1                  ; (carry clear: less 2)
        ldy odir
        bne @tl
        clc                     ; heading right: thrown right
        adc tmp
        sta tmp
        bcc @t2
        inc tmp3
@t2     lda tmp3                ; ... and there, or past it: -4 on
        bpl @yes
        cmp #$ff
        bne @no
        lda tmp
        cmp #$fc
        bcs @yes
        bcc @no
@tl     sta tmp2                ; heading left: thrown left
        lda tmp
        sec
        sbc tmp2
        sta tmp
        bcs @t3
        dec tmp3
@t3     lda tmp3                ; ... there, or past it: up to 4
        bmi @yes
        bne @no
        lda tmp
        cmp #5
        bcs @no
@yes    lda #0
        rts
windd   byte $ac,$c8,$e4,0,$1c,$38,$54  ; the drift by wind: 28 pixels a step

; ------------------------------------------------------------
; drawall  the whole screen (init, the screen off): the score line and
; the message row, the sky, the windsock's pole, the ground, the status
; row blank
; ------------------------------------------------------------
drawall ldy #2
@r      sty tmp3
        jsr skyrow
        jsr gk_keep             ; (init's: a tune playing on keeps time)
        ldy tmp3
        iny
        cpy #ground
        bcc @r
        ldx #39
@c      lda #c_space
        sta scra,x
        sta scra+40,x
        sta scra+gk_srow,x
        lda #1
        sta $d800,x
        sta $d800+40,x
        sta $d800+gk_srow,x
        lda #planecol
        sta $d800+80,x
        lda #c_grass
        sta scra+ground*40,x
        lda #c_earth
        sta scra+ground*40+40,x
        lda #grasscol
        sta $d800+ground*40,x
        sta $d800+ground*40+40,x
        dex
        bpl @c
        lda #c_poletop          ; the windsock's pole, and its cells' colour
        sta scra+sockrow*40+1
        lda #c_pole
        sta scra+sockrow*40+41
        lda #padcol
        ldx #2
@p      sta $d800+sockrow*40,x
        sta $d800+sockrow*40+40,x
        dex
        bpl @p
        lda #3                  ; the score line's names cyan
        ldx #4
@n      sta $d800,x
        sta $d800+13,x
        sta $d800+23,x
        sta $d800+30,x
        dex
        bpl @n
        lda #1                  ; (the men's digit white)
        sta $d800+27
        lda #7                  ; the wind's arrows yellow
        sta $d800+18
        sta $d800+19
        sta $d800+20
        ldx #4
@hd     lda tx_score+1,x
        sta scra,x
        dex
        bpl @hd
        ldx #3
@hl     lda tx_wind+1,x
        sta scra+13,x
        lda tx_best+1,x
        sta scra+30,x
        dex
        bpl @hl
        ldx #2
@hm     lda tx_men+1,x
        sta scra+23,x
        dex
        bpl @hm
        lda #c_digit0           ; (the scores' last digit: always 0)
        sta scra+10
        sta scra+39
        rts

; drawhud  the score, the men and the best on row 0
drawhud jsr below
        lda sch
        ldx #6
        jsr bcd2
        lda scl
        ldx #8
        jsr bcd2
        lda besth
        ldx #35
        jsr bcd2
        lda bestl
        ldx #37
        jsr bcd2
        lda men
        clc
        adc #c_digit0
        sta scra+27
        rts

; bcd2  a's two bcd digits at row 0, columns x and x + 1
bcd2    pha
        lsr a
        lsr a
        lsr a
        lsr a
        clc
        adc #c_digit0
        sta scra,x
        pla
        and #15
        clc
        adc #c_digit0
        sta scra+1,x
        rts

; addpoint  ten points (the score's last digit is always 0): bcd
; without decimal mode (the loader's interrupt doesn't cld)
addpoint
        inc scl
        lda scl
        and #15
        cmp #10
        bcc @x
        lda scl
        adc #5                  ; (carry set: + 6)
        sta scl
        cmp #$a0
        bcc @x
        lda #0
        sta scl
        inc sch
        lda sch
        and #15
        cmp #10
        bcc @x
        lda sch
        adc #5
        sta sch
        cmp #$a0
        bcc @x
        lda #$99                ; (the most it shows)
        sta sch
        sta scl
@x      rts

; below  the beam below the message row (line 67 on), so that no frame has
;        rows 0-1 half written: a late tick could be there (NTSC)
;   uses: a
below   bit $d011
        bmi @x
        lda $d012
        cmp #67
        bcc below
@x      rts

; ------------------------------------------------------------
; message  text x/y (length first) centred on the message row, colour a
; ctext    text x/y centred on row a, in colour txc (hi-res: 0-7)
; clrmsg   the message row blank
; ------------------------------------------------------------
message sta txc
        lda #msgrow
ctext   stx pt2
        sty pt2+1
        pha
        jsr clrmsgr
        pla
        tay
        lda rowlo,y
        sta pt
        lda rowhi,y
        sta pt+1
        ldy #0
        lda (pt2),y
        sta tmp                 ; its length
        lda #40
        sec
        sbc tmp
        lsr a
        clc
        adc pt
        sta pt
        sta cpt                 ; (the colour ram: the same low byte)
        lda pt+1
        adc #0
        sta pt+1
        sec
        sbc #>(scra-$d800)
        sta cpt+1
        ldy tmp                 ; from its last character back
@t      lda (pt2),y
        dey
        sta (pt),y
        lda txc
        sta (cpt),y
        cpy #0
        bne @t
        rts
txc     byte 1

clrmsg  lda #msgrow
clrmsgr cmp #msgrow             ; only the message row is cleared first
        bne @x
        jsr below
        ldy #39
        lda #c_space
@c      sta scra+msgrow*40,y
        dey
        bpl @c
@x      rts

rowlo   byte <scra,<scra+40,<scra+80,<scra+120,<scra+160,<scra+200,<scra+240
        byte <scra+280,<scra+320,<scra+360,<scra+400,<scra+440,<scra+480
        byte <scra+520,<scra+560,<scra+600,<scra+640,<scra+680,<scra+720
        byte <scra+760,<scra+800,<scra+840,<scra+880,<scra+920,<scra+960
rowhi   byte >scra,>scra+40,>scra+80,>scra+120,>scra+160,>scra+200,>scra+240
        byte >scra+280,>scra+320,>scra+360,>scra+400,>scra+440,>scra+480
        byte >scra+520,>scra+560,>scra+600,>scra+640,>scra+680,>scra+720
        byte >scra+760,>scra+800,>scra+840,>scra+880,>scra+920,>scra+960

        incasm "modkit.asm"
        incasm "modinit.asm"
        incasm "tables.asm"
codeend
