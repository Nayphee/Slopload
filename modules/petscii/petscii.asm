; ------------------------------------------------------------
; petscii.asm  -  PETSCII-Load: a PETSCII screen while the program
; loads. Not a game: a module for the game mode, like OZ GOLD, that
; shows a screen drawn in Petmate or Marq's PETSCII editor, plays the
; music the tool chose, and starts the program once it is in: the
; counter at 000 and the music faded out (about 2.6 seconds, fstep;
; 1.3 with no music).
; Two things can go on the screen as well:
;   a scrolling message   on one row, smooth (1-4 pixels a frame), in
;                         that row's colours from the screen
;   a block counter       three digits counting the program's disk
;                         blocks down to 000 as it loads (U.S. Gold's
;                         Novaload had one), in the screen's colours
;   more pages           further screens the player turns to with the
;                         stick on port 2 (right or fire: the next;
;                         left: the one before), or that follow by
;                         themselves after so many seconds: a game's
;                         instructions to read while it loads. Each is
;                         drawn from its top row down in a few frames,
;                         a row written only while the beam is clear of
;                         it. Not with a scroller, nor a font of its own
; And for a sound, Novaload's screech: voice 1 a sawtooth whose pitch is
; each byte as it loads (Novaload stores each byte into $d401 too), here
; from the loader's running xor of the block's bytes (ld_chk): its new
; value against the last one seen is the byte (screech, called from the
; waits for a line, many times a byte). It has the SID: a tune isn't
; started, and one playing already (the music first's, a chain's) is cut
; off; the tools start a tune with a second module instead.
;
; This source shows the demo screen (demo.pet, with the settings in
; mkdata.py). tools/petscii.py (and the PC tool's -module screen.pet) and
; PETSCII-LM on the C64 make the same module with another screen and
; settings, writing them into fixed places:
;   the second part ($bc00)  the 1,000 screen codes
;   the main part   +32      border, background, $d018 ($f4 upper
;                            case, $f6 lower case), flags (bit 0 the
;                            counter, bit 1 the scroller)
;                   +36      the 1,000 colours
;                   +1036    the scroller's row, its pixels a frame,
;                            the counter's place (a word: row x 40 +
;                            column), the message's length (a word),
;                            the space's code (the scroller's row is
;                            cleared with it) and the digit 0's (the
;                            counter's 0-9 follow it)
;                   the end  the message (screen codes), after the code
; and the header's claim (+10) and cpu share (+14: 35 with a scroller,
; whose split needs more of each frame). The flags' bit 2: the screech
; (no tune with it: one playing is cut off). Bit 3: pages, after the
; message (which is empty then): how many (the first, the screen as
; loaded, among them), the seconds each shows before the next comes by
; itself (0: the stick alone), a word a page (where its data starts,
; from the count), then each page's data: its 25 rows in turn, a row's
; 40 codes then its 40 colours, packed in tokens (0-127: that many + 1
; bytes follow as they are; 128-255: the next byte that many - 127
; times), no token across a row's codes or colours.
;
; The screen uses the C64's own character set, which the VIC sees in
; banks 0 and 2 only, so it is at $bc00 in bank 2; $01 is the
; loader's (only the fade banks the I/O out, once the tape has stopped).
; A font of its own is a third part the tools add: only the characters
; the module shows, numbered from 0 (the screen's, the message's, the
; space and the digits as they are used), at $b800 ($d018 $fe) for 128
; or fewer, else at $b000 ($fc); the codes, the message, the space and
; the digit 0 renumbered to match.
; A tape error turns the border red (pink if it is red) until
; the loader recovers.
;
; The scroller's split: $d016 (40 columns and the fine scroll) is
; written for its row when the beam is in the row above (line 43 +
; 8 x row on), and $08 again when it is in the row below (59 + 8 x row
; on): a write the loader's interrupt holds up a few lines still lands
; in that row, which must be empty (the tools clear it). Row 0 is set in
; the vertical blank, row 24 put back there. 40 columns, not 38: the
; side borders never move (38 would move them on whichever line the
; write lands); the row's column 0 has the background's colour, so the
; message leaves there unseen. The music goes where the
; frame has the most time: before the split for a row low on the
; screen, after it for a row near the top.
;
; The fade is the kit's (src/fadekit.asm, OZ GOLD's too).
;
; Memory: $bc00-$bfe7 and $e000 to modend (and the font's part, if
; there is one: $b000 or $b800 on). Zero page $10-$32. In a chain the
; tools move the main part a VIC bank down where they must, to $a000
; (its relocations: tools/build.py builds it a second time with petbase
; $a000 to find them); the screen and the font stay in bank 2, and
; second after another screen at $bc00 its own loads aside and is copied
; in at the switch (LMFORMAT.md).
; ------------------------------------------------------------
        incasm "abi.asm"

; ---- memory ----
petbase = $e000                 ; the main part (tools/build.py: $a000 a bank lower,
                                ; to find its relocations)
scr = $bc00                     ; the screen: vic bank 2, beside the rom font
lowat = scr                     ; (its part, which stays: the lower build puts a
                                ; copy lower, to assemble in order)
scra = scr                      ; (the kit's names for it)
scrb = scr

; ---- the standard parts (g_share: colours.asm, as the settings) ----
g_claim = modend                ; end of the memory claimed
g_jitter = 49                   ; measured: tests/jitter.py --module petscii (48)
g_border = 1                    ; it leaves the border to the loader (gk_bord)
g_sfx = 0                       ; no sound effects: the music keeps all three voices
g_wait = 1                      ; with -wait it holds at 000 until SPACE (then the fade)
g_count = 0                     ; (no status line: its own counter, always)
g_end = 0                       ; (no game to end: -waitgame isn't for it)
gk_barhalf = 0                  ; (the kit's status line: not used)
gk_srow = 24*40

; ---- zero page ($10-$8f; $70-$7f is the music's) ----
frm = $10                       ; tick counter (kit)
ntscc = $11                     ; ntsc: 5 ticks in 6 frames
fire = $12                      ; (kit)
fpress = $13                    ; (kit)
spc = $14                       ; (kit)
skey = $15                      ; (kit) s held
exitreq = $16                   ; (kit) 1: start the program
smode = $17                     ; (kit)
sprog = $18                     ; (kit)
musicon = $19                   ; (kit) 1: music playing
rnd = $1a                       ; (kit) 2 bytes
tmp = $1c                       ; (kit) scratch
tmp2 = $1d
tmp3 = $1e
pt2 = $1f                       ; (kit) 2
sbcell = $21                    ; (kit)
errcol = $22                    ; the border during a tape error
xs = $23                        ; the scroller's fine scroll (7-0)
mptr = $24                      ; the message's next character (2)
mend = $26                      ; ... its end (2)
rowp = $28                      ; the scroller's row on screen (2)
cntp = $2a                      ; the counter's first digit (2)
l1 = $2c                        ; the line the scroll is set from
l2 = $2d                        ; ... and put back from
slotc = $2e                     ; 1: the music after the split
shown = $2f                     ; the blocks on the counter ($ff: none yet)
son = $30                       ; the screech: bit 7 on (sndinit), then off once loaded
schk = $31                      ; ... the loader's ld_chk last seen
scnt = $32                      ; ... and its ld_cnt (a byte stored: it moves)
ps = $33                        ; pages: the packed data being drawn (2)
pt = $35                        ; ... the row it goes to (2)
pg = $37                        ; ... the page shown, or being drawn
pgrow = $38                     ; ... its rows drawn (25: all)
pgj = $39                       ; ... the stick at the last look (left 4, right 8, fire 16)
pgfrm = $3a                     ; ... the tick count then
pgs = $3b                       ; ... seconds until the next by itself (0: never)
pgk = $3c                       ; ... ticks left of this one
pgb = $3d                       ; ... the pages' data (2)
dbg_space = $8e                 ; debug: (no use here: the program starts by itself)
dbg_auto = $8f

; ---- characters (the kit's names: its status line isn't used) ----
c_space = $20
c_digit0 = $30
c_bar = $20
c_barl = $20
c_barr = $20
c_pct = $25
c_colon = $3a

; ------------------------------------------------------------
; the second part: the screen, where the vic shows it
; ------------------------------------------------------------
*=lowat
lowpart
        incasm "screen.asm"
lowend

*=petbase
mainpart
        incasm "modhead.asm"
*=petbase+32                    ; (the header is 32 bytes)
        incasm "colours.asm"    ; +32 the settings, +36 the colours, +1036 the rest

; ------------------------------------------------------------
; init  once, the screen off: vic bank 2, the colours, the scroller
; and the counter, the music
; ------------------------------------------------------------
init    jsr gk_musinit          ; the header's music (the tool's choice)
        lda pflags              ; the screech: no tune (it has the SID)
        and #4
        beq @tn
        lda #0
        sta gk_kon              ; (none kept in time)
        lda hsong
        bmi @tn                 ; (none on the tape)
        lda gk_opt              ; one playing already (the music first's, a
        and #gk_chain           ; chain's): cut off
        beq @tf
        jsr mstop
@tf     lda #$ff                ; (and musicgo starts none)
        sta hsong
@tn     lda #$0b
        sta $d011               ; (screen off: frame turns it on)
        ldx #$1f                ; zero page $10-$2f clear
        lda #0
@z      sta $10,x
        dex
        bpl @z
        sta $d015               ; no sprites
        sta dbg_space
        sta dbg_auto
        lda pborder
        and #15
        jsr gk_bord             ; (keeps a)
        ldx #2                  ; a tape error: red, or pink on a red border
        cmp #2                  ; (the file's colour, not $d020: the vic's colour
        bne @e                  ; registers read with their high bits set, never
        ldx #10                 ; as 2)
@e      stx errcol
        lda pbg
        sta $d021
        lda #6
        sta ntscc
        lda $dd02
        ora #3
        sta $dd02
        lda $dd00
        and #$fc
        ora #1                  ; vic bank 2: $8000-$bfff, the rom font at $9000
        sta $dd00
        lda pd018
        sta $d018
        lda #$08
        sta $d016               ; hi-res, 40 columns
        ldx #0                  ; the colours
@c      lda coldata,x
        sta $d800,x
        lda coldata+$100,x
        sta $d900,x
        lda coldata+$200,x
        sta $da00,x
        lda coldata+$2e8,x
        sta $dae8,x
        inx
        bne @c
        jsr gk_keep             ; (a tune playing on keeps time: gk_keep)
        lda #$ff
        sta shown
        lda pflags
        and #2
        beq @ns
        jsr scrinit
@ns     lda pflags
        lsr a
        bcc @nc
        lda pcount              ; the counter: its place, the count now
        sta cntp
        lda pcount+1
        clc
        adc #>scr
        sta cntp+1
        jsr count
@nc     lda pflags
        and #8
        beq @np
        jsr pginit              ; more pages than this one
@np     jsr sidinit
        jsr musicgo
        jsr sndinit             ; (no tune: the screech, if it's chosen)
        jmp gk_kend             ; (a tune playing on: a play call just now)

; sndinit  the screech (the flags' bit 2; init has seen to it that no
; tune plays): voice 1 a sawtooth held at full sustain, the volume up, as
; Novaload sets it; screech then gives it each loaded byte's pitch
;   uses: a
sndinit lda #0
        sta son
        lda pflags
        and #4
        beq @x
        lda #$f0                ; frequency low $f0 (the high byte: the bytes)
        sta $d400
        sta $d406               ; sustain 15, release 0
        lda #0
        sta $d405               ; attack and decay 0
        lda #$0f
        sta $d418
        lda #$21                ; sawtooth, the gate on
        sta $d404
        lda ld_cnt
        sta scnt
        lda ld_chk
        sta schk
        lda #$80
        sta son
@x      rts

; screech  (from the waits) a byte stored since the last look (ld_cnt
; moved): voice 1's pitch the byte, the block's running xor (ld_chk)
; against the one seen last (two bytes since: the two xor-ed, as noisy).
; Once the program is in, the gate off
;   uses: a
screech bit son
        bpl @x
        bit ld_state
        bmi @off
        lda ld_cnt
        cmp scnt
        beq @x
        sta scnt
        lda ld_chk
        eor schk
        sta $d401
        eor schk
        sta schk
@x      rts
@off    lda #$20                ; loaded: the gate off
        sta $d404
        lsr son                 ; (bit 7 off: no more)
        rts

; scrinit  the scroller: its row's address and lines, the music's slot,
; the row emptied, the message from its start
scrinit lda prow                ; 8 x row
        asl a
        asl a
        asl a
        sta tmp
        clc
        adc #43                 ; the row above's first line
        sta l1
        adc #16                 ; (no carry: 235 at most) the row below's
        sta l2
        lda #0                  ; 40 x row = 32 x row + 8 x row
        sta rowp+1
        lda tmp
        asl a
        rol rowp+1
        asl a
        rol rowp+1
        clc
        adc tmp
        sta rowp
        lda rowp+1
        adc #>scr
        sta rowp+1
        ldx #6                  ; the music: after the split for a row
        lda ld_state            ; above this one (8 on ntsc), else before
        lsr a
        bcc @p
        ldx #8
@p      stx tmp
        lda prow
        cmp tmp
        lda #0
        rol a                   ; (c: row >= the slot's row)
        eor #1
        sta slotc
        lda pspace              ; the row empty: the message comes in
        ldy #39                 ; from the right
@cl     sta (rowp),y
        dey
        bpl @cl
        lda rowp                ; its column 0 in the background's colour:
        sta pt2                 ; the message leaves there a character at a
        lda rowp+1              ; time, unseen (40 columns kept: the side
        sec                     ; borders never change while it scrolls,
        sbc #>scr               ; where 38 would, on a line the loader's
        clc                     ; interrupts move)
        adc #$d8
        sta pt2+1
        lda pbg
        ldy #0
        sta (pt2),y
        lda #7
        sta xs
        lda #<msgdata
        sta mptr
        clc
        adc pmsglen
        sta mend
        lda #>msgdata
        sta mptr+1
        adc pmsglen+1
        sta mend+1
        rts

; ------------------------------------------------------------
; stop  silence; 40 columns again; the core blanks the screen after.
; With -autorun the load has only just ended and the counter isn't at
; 000 yet: two frames more first
; ------------------------------------------------------------
stop    lda musicon
        beq @s
        jsr mstop
        lda #0
        sta musicon
@s      lda #0
        sta $d418
        lda pflags              ; a counter not at 000 yet (-autorun: the
        lsr a                   ; load has only just ended): two frames
        bcc @v                  ; more, no music, the second showing 000
        lda shown               ; whole
        beq @v
        jsr frame
        jsr frame
@v      jsr vbwait              ; then, in the vertical blank (no tear in
        lda #$08                ; the scroller's row): 40 columns, no scroll
        sta $d016
        rts

; ------------------------------------------------------------
; frame  one frame: the vertical blank (once a frame): the border,
; the scroller's step, the counter; the split; the music (a tick, 5 in
; 6 frames on NTSC)
;   out:  carry set when the program should start
; ------------------------------------------------------------
frame   jsr vbwait
@vb     lda #$1b                ; screen on, 25 rows
        sta $d011
        lda #$20                ; (the loader's: -showstripes)
        bit ld_state
        bne @nb
        lda pborder             ; the border: the screen's, or the error's,
        bit ld_state            ; written only when it changes (on a newer
        bvc @b                  ; VIC-II, 8565, a write to a colour register
        lda errcol              ; leaves a grey dot on the screen)
@b      tax
        eor $d020
        and #15
        beq @nb
        stx $d020
@nb
        lda pflags
        and #2
        beq @ns
        lda prow
        cmp #24
        bne @n24
        lda #$08                ; row 24: its scroll ends with the picture
@f24    sta $d016
@n24    jsr step
        lda prow
        bne @ns
        lda xs                  ; row 0: its scroll from here (40 columns)
        ora #$08
@f0     sta $d016
@ns     lda pflags
        lsr a
        bcc @nc
        jsr count
@nc     lda slotc
        bne @sp
        jsr tickt               ; the music here: before the split
@sp     lda pflags
        and #2
        beq @x
        lda prow
        beq @r                  ; (row 0: set already)
        lda l1
        jsr waitl
        lda xs                  ; the row's scroll, 40 columns
        ora #$08
@f1     sta $d016
@r      lda prow
        cmp #24
        beq @c                  ; (row 24: put back in the vertical blank)
        lda l2
        jsr waitl
        lda #$08                ; 40 columns, no scroll
@f2     sta $d016
@c      lda slotc
        beq @x
        jsr tickt               ; the music here: after the split
@x      lda pflags
        and #8
        beq @np
        jsr pages               ; the stick, a page being drawn
@np     lda exitreq
        cmp #1
        rts

; vbwait  the next vertical blank: the last one over (line 0-250), then
; line 251 on
;   uses: a
vbwait
@w0     jsr screech             ; (the screech: a byte loaded since?)
        lda $d012               ; the last vertical blank over (line 0-250):
        cmp #251                ; the low byte first, then bit 8 (read the
        bcs @w0                 ; other way round, line 255 then 256 looks
        bit $d011               ; like line 0)
        bmi @w0
@w      jsr screech
        bit $d011               ; then this one: line 251 on
        bmi @x
        lda $d012
        cmp #251
        bcc @w
@x      rts

; waitl  until line a (0-250) of the picture: its low byte (a to 250:
; 251-255 are the vertical blank), then bit 8
waitl   sta tmp
@w      jsr screech
        lda $d012
        cmp tmp
        bcc @w
        cmp #251
        bcs @w
        bit $d011
        bmi @w
        rts

; tickt  a tick, except every sixth frame on NTSC (the music at PAL speed)
tickt   lda ld_state
        lsr a
        bcc tick
        dec ntscc
        bne tick
        lda #6
        sta ntscc
        rts

; ------------------------------------------------------------
; tick  the music; once loaded, the fade (then the program starts).
; With -wait (header +28 bit 1) it holds at 000 first, the music on,
; until SPACE
; ------------------------------------------------------------
tick    inc frm
        bit ld_state
        bpl @p
        lda gk_opt
        and #2
        beq @f                  ; no -wait (or SPACE pressed): the fade
        jsr startkey            ; SPACE: exitreq
        lda exitreq
        bne @go
        jmp @p
@go     lda #0                  ; (exitreq is the fade's end)
        sta exitreq
        lda gk_opt                ; the hold over
        and #$fd
        sta gk_opt
@f      jmp fade
@p      jsr soundkey
        lda musicon
        beq @x
        jmp mplay
@x      rts

; the fade's scratch (fadekit.asm): the colours' bytes, in colour RAM
; since init
fsh = coldata                   ; (25) the tune's SID registers
fkn = coldata+32                ; (25) 1: written
fsv = coldata+64                ; (34) the RAM under $d400-$d41f; $d41b, $d41c

; ------------------------------------------------------------
; step  the scroller, a frame on: pspeed pixels; past a character, the
; row moved one left and the message's next character in at the right
;   uses: a, y
; ------------------------------------------------------------
step    lda xs
        sec
        sbc pspeed
        bcc @c
        sta xs
        rts
@c      adc #8                  ; (carry clear)
        sta xs
        ldy #1
@sh     lda (rowp),y
        dey
        sta (rowp),y
        iny
        iny
        cpy #40
        bne @sh
        ldy #0
        lda (mptr),y
        ldy #39
        sta (rowp),y
        inc mptr
        bne @e
        inc mptr+1
@e      lda mptr                ; past its end: from its start
        cmp mend
        lda mptr+1
        sbc mend+1
        bcc @x
        lda #<msgdata
        sta mptr
        lda #>msgdata
        sta mptr+1
@x      rts

; ------------------------------------------------------------
; count  the blocks left: the program's blocks (header +26) less its
; share loaded, 000 once it is in, or the progress at its top ($ff: in
; a chain, the next module's last page or two; the digits from pdigit0
; on)
;   uses: a, x, y, tmp, tmp2
; ------------------------------------------------------------
count   lda ld_state
        bmi @none
        lda ld_progress
        cmp #$ff
        beq @none
        lda hblocks
        bne @b
        lda #100                ; (no size in the header: 100 down)
@b      sta tmp
        lda ld_progress         ; blocks loaded = blocks x progress / 256
        sta tmp2
        lda #0
        ldx #8
        lsr tmp2
@m      bcc @s
        clc
        adc tmp
@s      ror a
        ror tmp2
        dex
        bne @m
        sta tmp2
        lda tmp
        sec
        sbc tmp2
        jmp @d
@none   lda #0
@d      cmp shown               ; (down only: a block's start can put the
        bcs @x                  ; progress back a hair)
        sta shown
        ldx #$ff                ; three digits (pdigit0: the font's 0)
        sec
@h      inx
        sbc #100
        bcs @h
        adc #100
        pha
        txa
        clc
        adc pdigit0
        ldy #0
        sta (cntp),y
        pla
        ldx #$ff
        sec
@tn     inx
        sbc #10
        bcs @tn
        adc #10                 ; (carry clear: the units, carry set)
        clc
        adc pdigit0
        ldy #2
        sta (cntp),y
        txa
        clc
        adc pdigit0
        dey
        sta (cntp),y
@x      rts

; ------------------------------------------------------------
; pages  (the flags' bit 3) more screens than one. The stick on port 2
; turns them: right or fire the next (after the last, the first), left
; the one before; or the next comes by itself after its seconds. A page
; being drawn goes on first (pgdraw)
;   uses: a, x, y, tmp, tmp2, tmp3
; ------------------------------------------------------------
pages   lda pgrow
        cmp #25
        bcs @st
        jmp pgdraw
@st     lda #$ff                ; the stick (no keyboard row: port 2 alone)
        sta $dc00
        lda $dc00
        eor #$ff
        and #$1c
        tax
        eor pgj                 ; what changed ...
        stx pgj
        and pgj                 ; ... and is held now: a fresh press
        beq @time
        and #4
        beq @next
        ldx pg                  ; left: the one before, or the last
        bne @b
        ldy #0
        lda (pgb),y
        tax
@b      dex
        txa
        jmp @show
@time   lda frm                 ; a tick gone by? Its seconds counted
        cmp pgfrm
        beq @x
        sta pgfrm
        lda pgs
        beq @x                  ; (the stick alone)
        dec pgk
        bne @x
        lda #50
        sta pgk
        dec pgs
        bne @x
@next   ldx pg                  ; the next, or the first again
        inx
        txa
        ldy #0
        cmp (pgb),y
        bcc @show
        tya
@show   sta pg                  ; its data: where the table's word says
        asl a
        adc #2                  ; (carry clear: 127 pages at most)
        tay
        lda (pgb),y
        clc
        adc pgb
        sta ps
        iny
        lda (pgb),y
        adc pgb+1
        sta ps+1
        lda #<scr
        sta pt
        lda #>scr
        sta pt+1
        lda #0
        sta pgrow
        jmp pgtime              ; (its seconds from now; its rows from the next frame)
@x      rts

; pginit  the pages' data (after the message), the first page shown
pginit  lda #<msgdata
        clc
        adc pmsglen
        sta pgb
        lda #>msgdata
        adc pmsglen+1
        sta pgb+1
        lda #0
        sta pg
        sta pgj
        lda #25
        sta pgrow
        lda frm
        sta pgfrm
        ldx #156                ; the frame's lines / 2: pal, or ntsc's 131
        lda ld_state
        lsr a
        bcc @p
        ldx #131
@p      stx pgln
        txa
        sec
        sbc #5
        sta pglm
pgtime  ldy #1                  ; the seconds a page shows (0: the stick alone)
        lda (pgb),y
        sta pgs
        lda #50
        sta pgk
        rts
pgln    byte 156                ; the frame's lines / 2
pglm    byte 151                ; ... less 5: nearer than that, the beam is in the row
pgclear = 30                    ; half lines the beam must be away for a row to be
                                ; written before it comes (60 lines: a row took 40 at
                                ; most with the loader let take 60% of the cpu, and
                                ; with pages the tools let it take 35%)

; ------------------------------------------------------------
; pgdraw  the page's next rows (from the top down: its data comes in
; that order), each written only while the beam is clear of it: not in
; the row, and not within 60 lines above it, so the row is never shown
; half old and half new. Rows are written until the frame's time is up
; (a row begun by line 179 is done before the vertical blank): about
; five a frame, a page in five or six
;   uses: a, x, y, tmp, tmp2, tmp3
; ------------------------------------------------------------
pgdraw  jsr rline               ; (a: the beam's line / 2)
        cmp #90
        bcc @go                 ; lines 0-179: time for a row
        cmp #126
        bcc @x                  ; 180-251: none left in this frame
@go     sta tmp3
        lda pgrow               ; half lines until the beam reaches the row's
        asl a                   ; top (line 50 + 8 x row), round the frame's
        asl a                   ; end if it is past it
        adc #25                 ; (carry clear)
        sec
        sbc tmp3
        bcs @p
        adc pgln                ; (carry clear)
@p      cmp #pgclear
        bcc @wait               ; too near to write the row first
        cmp pglm
        bcs @wait               ; in the row now
        jsr unrow               ; its codes
        lda pt+1
        clc
        adc #$1c                ; (the colour ram: $d800 - $bc00 on)
        sta pt+1
        jsr unrow               ; its colours
        lda pt+1
        sec
        sbc #$1c
        sta pt+1
        lda pflags              ; the counter in this row: drawn again at once
        lsr a
        bcc @nc
        lda cntp
        sec
        sbc pt
        tax
        lda cntp+1
        sbc pt+1
        bne @nc
        cpx #40
        bcs @nc
        lda #$ff
        sta shown
        jsr count
@nc     lda pt
        clc
        adc #40
        sta pt
        bcc @n
        inc pt+1
@n      inc pgrow
        lda pgrow
        cmp #25
        bcc pgdraw
@x      rts
@wait   jsr screech             ; (the screech: a byte loaded since?)
        jmp pgdraw

; rline  the beam's line / 2 (0-155): the low byte read the same before
; and after bit 8, so the two belong together
;   uses: a, x
rline   ldx $d012
        lda $d011
        cpx $d012
        bne rline
        asl a
        txa
        ror a
        rts

; ------------------------------------------------------------
; unrow  the next 40 bytes of the page's packed data to (pt), columns
; 0-39. (ps),y is the next packed byte all through, y the column: bytes
; copied as they are move both on together, a token read moves ps on
; one, and a run moves it back by its length
;   uses: a, x, y, tmp, tmp2
; ------------------------------------------------------------
unrow   ldy #0
@tok    lda (ps),y              ; a token
        inc ps
        bne @t
        inc ps+1
@t      tax
        bmi @run
@lit    lda (ps),y              ; 0-127: that many + 1 bytes as they are
        sta (pt),y
        iny
        dex
        bpl @lit
        bmi @nx
@run    and #$7f                ; 128-255: the next byte that many - 127 times
        sta tmp2
        tax
        lda (ps),y
        inc ps
        bne @r
        inc ps+1
@r      sta (pt),y
        iny
        dex
        bpl @r
        lda ps                  ; (ps back by the run's length: tmp2 + 1)
        clc
        sbc tmp2
        sta ps
        bcs @nx
        dec ps+1
@nx     cpy #40
        bcc @tok
        lda ps                  ; the row done: (ps),0 the next byte again
        clc
        adc #40
        sta ps
        bcc @x
        inc ps+1
@x      rts

; ------------------------------------------------------------
; the kit's needs
; ------------------------------------------------------------
autopilot
        lda #$10                ; (nothing to play)
        rts
tx_loading
tx_loaded
tx_error
        byte 0

        incasm "modkit.asm"
        incasm "modinit.asm"
        incasm "fadekit.asm"
msgdata                         ; the message: the tools put theirs here
        incasm "message.asm"
modend
