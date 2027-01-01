; ------------------------------------------------------------
; mix.asm  -  Mix-Load: a mixing desk for the tune that plays while the
; tape loads. Seven strips, a fader each: voices 1, 2 and 3 straight
; out or through the filter (voice 3 can be switched off too, where the
; tune is in SlopLoad's own player), the filter's kind (off, low, band,
; high), its cutoff and resonance, and the volume. The stick in port 2:
; left and right choose a control, up and down turn it, fire puts it
; back as it was. A SlopLoad module (MODULES.md).
;
; The desk is the SID's filter and volume registers ($d415-$d418),
; written each tick straight after the tune's own play call, so the
; desk's settings are what sounds whatever the tune wrote there itself.
; SlopLoad's own player writes them only when a song starts, and a
; voice it routes to the filter while the filter is off is silent (the
; SID's own way), so FLT at OFF mutes the voices sent to it. Nothing is
; written until the stick is first moved: until then the tune plays as
; its author had it. Once the fade begins at the load's end, the fade
; has the volume: the desk lets go (and SlopLoad's player gets every
; voice straight out again).
;
; Voice 3 off: SlopLoad's player skips voice 3 when its flags say so
; (music_flags bit 0, the effects' voice in a game). The module says it
; makes effects (g_sfx) only so that the tools tell it when the tune is
; in that player (the header's +24 = 1); it makes none, and gives voice
; 3 back to the tune.
;
; Everything on screen is characters, hi-res; what changes (a knob, a
; value's text, the pointer) is written in the vertical blank. No
; sprites.
;
; Memory (vic bank 3): characters mb+$2000-$23ff (the header is
; characters 0-3), the screen mb+$2400, code after; a second part at
; mb+$0d80 (the fade). Zero page $10-$4f.
; ------------------------------------------------------------
        incasm "abi.asm"

; ---- memory ----
mb = $c000                      ; the module's VIC bank, as built (bank 3); a tool
                                ; moves a module a bank down for a chain: every
                                ; address in the bank is mb+ (its relocations)
scra = mb+$2400                 ; one screen: the kit's two are the same
scrb = scra
d018v = $98                     ; screen mb+$2400, characters mb+$2000
chr = mb+$2000                  ; the character set

; ---- the standard parts ----
g_claim = codeend               ; end of the memory claimed
g_jitter = 48                   ; no sprites; measured: tests/jitter.py --module mix
g_border = 1                    ; it leaves the border to the loader (gk_bord)
g_sfx = 1                       ; (it makes no effects: said so that the tools tell it
                                ; when the tune is in SlopLoad's own player, whose
                                ; voice 3 it can switch: above)
g_wait = 1                      ; with -wait it stays until SPACE (the kit's)
g_count = 1                     ; with -countdown its status line counts blocks (the kit's)
g_end = 0                       ; (no game to end)
g_share = 35                    ; the most of the cpu (%) the loader may take
gk_barhalf = 0                  ; the status bar: 9 characters, 1 px a step
gk_srow = 24*40                 ; the status line: row 24

; ---- the desk ----
namerow = 3                     ; the strips' names
toprow = 5                      ; a fader's top cell (its foot 7 rows down: row 12)
footrow = 12
valrow = 14                     ; the values' texts
ptrrow = 2                      ; the pointer over the strip chosen
hintrow = 1
col0 = 3                        ; the first strip's column (5 apart; the fader a column in)

; ---- zero page ($10-$8f; $70-$7f is the music player's) ----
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
sel = $28                       ; the control chosen (0-6)
ssel = $29                      ; ... as shown ($ff: none yet)
js = $2a                        ; the stick at the last tick (up 1, down 2, left 4, right 8)
rpt = $2b                       ; ticks to the next step while up or down is held
mixon = $2c                     ; 1: the desk has the SID's filter and volume
v3ok = $2d                      ; 1: the tune is in SlopLoad's player: voice 3 can go off
hint = $2e                      ; the hint shown (0 none yet, 1 idle, 2 the desk's, 3 no tune)
cv = $30                        ; the controls' values (7): v1, v2, v3, filter, cutoff,
                                ; resonance, volume
sv = $38                        ; ... as shown ($ff: none yet)
dbg_space = $8e                 ; debug: non-zero presses space once loaded
dbg_auto = $8f                  ; debug: non-zero works the desk by itself

*=mb+$0d80                      ; a second part, past SlopLoad's player at mb: the fade
lowpart                         ; (every module's tune fades out at the end) and its
        incasm "fadekit.asm"    ; scratch (tools/build.py splits it off)
        incasm "fadescr.asm"
lowend

*=mb+$2000
mainpart
        incasm "modhead.asm"
        incasm "chars.asm"

*=mb+$2800
; ------------------------------------------------------------
; init  once, the screen off: set up, draw the desk, start the music
; ------------------------------------------------------------
init    jsr gk_musinit          ; first: the header is characters 0-3
        ldx #$3f                ; zero page $10-$4f clear
        lda #0
@z      sta $10,x
        dex
        bpl @z
        sta $d015               ; no sprites
        sta $d021               ; a black desk
        jsr gk_bord             ; (the border: gk_bord, never sta $d020)
        sta dbg_space
        sta dbg_auto
        jsr gk_bank             ; vic bank 3 (2 where a tool moved it)
        lda #d018v
        sta $d018
        lda #$08
        sta $d016               ; hi-res, 40 columns
        lda #6
        sta ntscc
        lda #$a7
        sta rnd
        sta rnd+1
        lda #$ff
        sta smode               ; (the status line: drawn at the first frame)
        sta ssel
        ldx #nctl-1             ; every control as it starts, none shown yet
@c      sta sv,x
        lda cdef,x
        sta cv,x
        lda #$ff
        dex
        bpl @c
        lda hsong               ; a tune, and in SlopLoad's player: its voice 3
        bmi @nv                 ; can be switched (with no tune the player isn't
        ldx mflags              ; there: its flags' address is someone else's)
        dex
        bne @nv
        inc v3ok
@nv     jsr gk_keep             ; (a tune playing on keeps time while this draws)
        jsr drawall
        jsr gk_keep
        jsr vbwork              ; (the knobs, the values, the pointer)
        lda gk_opt              ; the music: a tune playing on (the music first's,
        and #gk_chain           ; a chain's) keeps the SID as it has it
        bne @on
        jsr sidinit
@on     jsr musicgo
        lda v3ok                ; ... and voice 3, which the kit kept for effects
        beq @h
        lda music_flags
        and #$fe
        sta music_flags
@h      jsr showhint
        jmp gk_kend             ; (a tune playing on: a play call just now)

; ------------------------------------------------------------
; stop  silence; the core blanks the screen after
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
; vbwork  in the vertical blank: the hint, the pointer, and each control
; whose value changed: its knob (the cell it left a slot again) and its
; text
; ------------------------------------------------------------
vbwork  jsr showhint
        lda sel
        cmp ssel
        beq @ctl
        ldx ssel                ; the pointer away from the old strip, its name
        bmi @new                ; cyan again
        lda #c_space
        ldy scol,x
        sta scra+ptrrow*40+1,y
        lda #3
        jsr namecol
@new    ldx sel
        stx ssel
        lda #c_arrow
        ldy scol,x
        sta scra+ptrrow*40+1,y
        lda #1                  ; ... the new one's name white
        jsr namecol
@ctl    ldx #nctl-1
@c      lda cv,x
        cmp sv,x
        beq @nx
        stx tmp3
        lda sv,x                ; the knob's old cell: a slot again
        bmi @nk
        jsr knobat              ; (pt: its row; y its column; a its glyph)
        lda #c_track
        sta (pt),y
        lda #12
        sta (cpt),y
        ldx tmp3
@nk     lda cv,x
        sta sv,x
        jsr knobat              ; the knob where it is now
        sta (pt),y
        lda #1
        sta (cpt),y
        ldx tmp3
        lda cv,x                ; its value's text: 3 characters
        asl a
        adc cv,x                ; (carry clear: 15 at most)
        adc ctxo,x
        tay
        lda scol,x
        tax
        lda vtext,y
        sta scra+valrow*40,x
        lda vtext+1,y
        sta scra+valrow*40+1,x
        lda vtext+2,y
        sta scra+valrow*40+2,x
        ldx tmp3
@nx     dex
        bpl @c
        rts

; namecol  strip x's name in colour a
;   uses: y (a, x kept)
namecol ldy scol,x
        sta $d800+namerow*40,y
        sta $d800+namerow*40+1,y
        sta $d800+namerow*40+2,y
        rts

; knobat  control x at value a: its knob's cell: pt and cpt its row
; (the screen's and the colours'), y its column, a its glyph
;   uses: a, x, y, tmp, tmp2
knobat  clc
        adc cstp,x
        tay
        lda steps,y             ; half cells up from the foot
        lsr a
        sta tmp
        lda #c_knobl            ; (the lower half, or the upper)
        bcc @g
        lda #c_knobh
@g      sta tmp2
        lda #footrow
        sec
        sbc tmp
        tay
        lda rowlo,y
        sta pt
        sta cpt
        lda rowhi,y
        sta pt+1
        sec
        sbc #>(scra-$d800)
        sta cpt+1
        ldy scol,x
        iny                     ; (the fader: a column in)
        lda tmp2
        rts

; the strips' first columns
scol    byte col0,col0+5,col0+10,col0+15,col0+20,col0+25,col0+30

; ------------------------------------------------------------
; tick  one step: the keys, the music, the stick, the desk's settings
; to the SID
; ------------------------------------------------------------
tick    inc frm
        jsr readfire
        jsr startkey
        jsr soundkey
        lda v3ok                ; (S brings the music back with voice 3 kept for
        beq @v                  ; effects: this has none, its fader says)
        lda music_flags
        and #$fe
        ldx cv+2
        bne @w
        ora #1
@w      sta music_flags
@v      lda musicon
        beq @m
        jsr mplay               ; the music: once a tick
@m      jsr stickin
        jmp mixout

; ------------------------------------------------------------
; stickin  the stick: left and right choose a control (round the ends),
; up and down turn it (held: again after 14 ticks, then every 4), fire
; puts it back as it started. The first of any of them takes the desk
; ------------------------------------------------------------
stickin lda dbg_auto
        bne @au
        lda #$ff                ; no keyboard row: port 2's lines alone (the kit's
        sta $dc00               ; key scans since readfire chose rows of their own)
        lda $dc00
        eor #$ff
        and #$0f
        jmp @in
@au     jsr autostick
@in     tax
        eor js
        stx js
        and js                  ; what is newly held
        sta tmp2                ; (ctext, which the first move calls, takes tmp)
        ora fpress
        beq @held
        jsr takeover
@held   lda fpress              ; fire: as it started
        beq @nf
        ldx sel
        lda cdef,x
        sta cv,x
@nf     lda tmp2
        and #4                  ; left
        beq @nl
        dec sel
        bpl @nl
        lda #nctl-1
        sta sel
@nl     lda tmp2
        and #8                  ; right
        beq @nr
        inc sel
        lda sel
        cmp #nctl
        bcc @nr
        lda #0
        sta sel
@nr     lda js                  ; up or down, new or held long enough
        and #3
        beq @x
        lda tmp2
        and #3
        bne @new
        dec rpt
        bne @x
        lda #4
        bne @go
@new    lda #14
@go     sta rpt
        ldx sel
        lda js
        lsr a
        bcc @dn
        lda cv,x                ; up: the next value, if there is one
        clc
        adc #1
        cmp cmax,x
        bcs @x
        sta cv,x
        rts
@dn     lda cv,x                ; down: not below 0, and voice 3 not off unless
        beq @x                  ; the player can leave it out
        cpx #2
        bne @d
        cmp #1
        bne @d
        lda v3ok
        beq @x
        lda #1
@d      sec
        sbc #1
        sta cv,x
@x      rts

; takeover  the stick's first move: the desk has the SID from now (the
; hint says so from the next vertical blank: drawn here, after a tune's
; long play call, NTSC's beam was in its row)
takeover
        lda #1
        sta mixon
        rts

; showhint  the hint for how things stand: no tune to mix, the desk
; waiting, or the desk's keys
showhint
        ldx #3
        lda hsong
        bmi @s
        ldx #1
        lda mixon
        beq @s
        inx
@s      cpx hint
        beq @x
        stx hint
        lda hintlo-1,x
        ldy hinthi-1,x
        tax
        lda #7
        sta txc
        lda #hintrow
        jmp ctext
@x      rts
hintlo  byte <tx_idle,<tx_live,<tx_none
hinthi  byte >tx_idle,>tx_live,>tx_none

; ------------------------------------------------------------
; mixout  the desk's settings to the SID, after the tune's own play
; call: the filter's cutoff and resonance, which voices go through it,
; its kind and the volume; voice 3 on or off in SlopLoad's player. Not
; before the stick first moved, nor with the music off. Once the fade
; has begun the volume is its own: SlopLoad's player gets every voice
; straight out, another tune is left as it wrote itself
; ------------------------------------------------------------
mixout  lda mixon
        beq @x
        lda musicon
        beq @x
        lda gk_fade
        bne @fade
        lda #0
        sta $d415
        lda cv+4                ; the cutoff: its high 4 bits of 11
        asl a
        asl a
        asl a
        asl a
        ora #8
        sta $d416
        lda cv+5                ; the resonance, and the voices through the filter
        asl a
        asl a
        asl a
        asl a
        ora cv
        sta tmp
        lda cv+1
        asl a
        ora tmp
        sta tmp
        lda cv+2
        cmp #2
        bcc @r
        lda tmp
        ora #4
        sta tmp
@r      lda tmp
        sta $d417
        ldx cv+3                ; the filter's kind, and the volume
        lda fkind,x
        ora cv+6
        sta $d418
        lda v3ok                ; voice 3: the player's to play, or left out
        beq @x
        lda cv+2
        beq @off
        lda music_flags
        and #$fe
        sta music_flags
@x      rts
@off    lda music_flags
        ora #1
        sta music_flags
        lda #0
        sta $d412               ; (its gate off)
        rts
@fade   lda v3ok
        beq @x
        lda #0
        sta $d417
        rts
fkind   byte $00,$10,$20,$40    ; off, low pass, band pass, high pass

; ------------------------------------------------------------
; drawall  the whole screen (init, the screen off): the title, the
; strips' names, the faders' slots, the help
; ------------------------------------------------------------
drawall ldx #0
@c      lda #c_space
        sta scra,x
        sta scra+$100,x
        sta scra+$200,x
        sta scra+$2e8,x
        lda #1
        sta $d800,x
        sta $d900,x
        sta $da00,x
        sta $dae8,x
        inx
        bne @c
        jsr gk_keep
        ldx #nctl-1
@s      stx tmp3
        txa                     ; its name: 3 characters, cyan
        asl a
        adc tmp3                ; (carry clear)
        tay
        lda scol,x
        tax
        lda cname,y
        sta scra+namerow*40,x
        lda cname+1,y
        sta scra+namerow*40+1,x
        lda cname+2,y
        sta scra+namerow*40+2,x
        lda #3
        sta $d800+namerow*40,x
        sta $d800+namerow*40+1,x
        sta $d800+namerow*40+2,x
        lda #13                 ; its value's text: light green
        sta $d800+valrow*40,x
        sta $d800+valrow*40+1,x
        sta $d800+valrow*40+2,x
        lda #7                  ; the pointer's cell: yellow
        sta $d800+ptrrow*40+1,x
        lda #c_capt             ; its slot: the ends, and eight cells between
        sta scra+(toprow-1)*40+1,x
        lda #c_capb
        sta scra+(footrow+1)*40+1,x
        lda #12
        sta $d800+(toprow-1)*40+1,x
        sta $d800+(footrow+1)*40+1,x
        lda #c_track
        sta scra+toprow*40+1,x
        sta scra+toprow*40+41,x
        sta scra+toprow*40+81,x
        sta scra+toprow*40+121,x
        sta scra+toprow*40+161,x
        sta scra+toprow*40+201,x
        sta scra+toprow*40+241,x
        sta scra+toprow*40+281,x
        lda #12
        sta $d800+toprow*40+1,x
        sta $d800+toprow*40+41,x
        sta $d800+toprow*40+81,x
        sta $d800+toprow*40+121,x
        sta $d800+toprow*40+161,x
        sta $d800+toprow*40+201,x
        sta $d800+toprow*40+241,x
        sta $d800+toprow*40+281,x
        ldx tmp3
        dex
        bmi @sd
        jmp @s
@sd     jsr gk_keep
        lda #7                  ; the title, yellow
        sta txc
        ldx #<tx_title
        ldy #>tx_title
        lda #0
        jsr ctext
        lda #15                 ; the help, light grey
        sta txc
        ldx #<tx_fire
        ldy #>tx_fire
        lda #17
        jsr ctext
        lda #12
        sta txc
        ldx #<tx_h1
        ldy #>tx_h1
        lda #19
        jsr ctext
        ldx #<tx_h2
        ldy #>tx_h2
        lda #20
        jmp ctext

; ------------------------------------------------------------
; ctext  text x/y (length first) centred on row a, in colour txc; the
; hint's row is cleared first
; ------------------------------------------------------------
ctext   stx pt2
        sty pt2+1
        pha
        cmp #hintrow
        bne @k
        ldy #39
        lda #c_space
@c      sta scra+hintrow*40,y
        dey
        bpl @c
@k      pla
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

rowlo   byte <scra,<scra+40,<scra+80,<scra+120,<scra+160,<scra+200,<scra+240
        byte <scra+280,<scra+320,<scra+360,<scra+400,<scra+440,<scra+480
        byte <scra+520,<scra+560,<scra+600,<scra+640,<scra+680,<scra+720
        byte <scra+760,<scra+800,<scra+840,<scra+880,<scra+920,<scra+960
rowhi   byte >scra,>scra+40,>scra+80,>scra+120,>scra+160,>scra+200,>scra+240
        byte >scra+280,>scra+320,>scra+360,>scra+400,>scra+440,>scra+480
        byte >scra+520,>scra+560,>scra+600,>scra+640,>scra+680,>scra+720
        byte >scra+760,>scra+800,>scra+840,>scra+880,>scra+920,>scra+960

; ------------------------------------------------------------
; autostick  (debug) the desk worked by itself: a press of two ticks
; every eight, right, up, up, down in turn, so every control is chosen
; and turned
;   out:  a = the stick (up 1, down 2, left 4, right 8)
; autopilot  (debug, the kit's readfire) fire for two ticks in every 256
;   out:  a = 0 to press fire, $10 not
; ------------------------------------------------------------
autostick
        lda frm
        and #7
        cmp #2
        bcs @n
        lda frm
        lsr a
        lsr a
        lsr a
        and #3
        tax
        lda apat,x
        rts
@n      lda #0
        rts
apat    byte 8,1,1,2

autopilot
        lda frm
        and #$fe
        beq @p
        lda #$10
        rts
@p      lda #0
        rts

        incasm "modkit.asm"
        incasm "modinit.asm"
        incasm "tables.asm"
codeend
