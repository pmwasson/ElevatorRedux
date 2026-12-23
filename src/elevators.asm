; Elevators: a game for the Apple IIGS, by Paul Wasson, January 1991.
;
; Run right and left along each floor of a building, past the elevators, and
; climb the ladders to the top; 8 buildings, each one faster.
;
; Written in APW assembler in 1990-91 (as "Elavators"), disassembled into
; this source in 2026, and now being reworked: ElevatorRedux. The untouched
; disassembly, which builds the 1991 file byte for byte, is in the Elavators
; project.
;
; A ProDOS 8 system file, ELEVATOR.SYSTEM: ProDOS loads it at $2000 in bank 0,
; tiles and all, and starts it in emulation mode. It runs in native mode and
; uses no toolbox; the screen, in bank $E1, is reached with long addresses.

        .p816
        .include "iigs.inc"

.segment "CODE"

; The program starts here, from ProDOS: emulation mode. Check that this is a
; IIGS, then go to native mode, to stay there until we quit.
main:
        .a8
        .i8
        sec
        jsr IDROUTINE
        bcc isIIgs
        jmp notIIgs
isIIgs:
        sta KBDSTRB
        jsr MLI                 ; for stirSeed
        .byte MLI_TIME
        .addr $0000
        clc
        xce
        rep #$30
        .a16
        .i16
        phk
        plb
        jsr makeDeadMan
        jsr stirSeed

; Keep the video settings to put back when we quit, then set up the border and,
; for the game over screen, 40-column text with MouseText. No shadowing: we
; draw straight to bank $E1, and it would slow down writes to our own variables,
; which are where hi-res page 1 is. Super Hi-Res memory has to be linear before
; it is drawn on; it is shown later.
        sep #$20
        .a8
        lda CLOCKCTL
        sta oldBorder
        lda TBCOLOR
        sta oldTextColor
        lda NEWVIDEO
        sta oldVideo
        lda SHADOW
        sta oldShadow
        lda RD80VID
        sta old80Columns
        lda RDALTCHAR
        sta oldAltChar
        lda CLOCKCTL
        and #$F0
        ora #$05
        sta CLOCKCTL
        lda #$05
        sta TBCOLOR
        sta CLR80VID
        sta SETALTCHAR
        lda SHADOW
        ora #SHADOW_NONE
        sta SHADOW
        lda NEWVIDEO
        ora #$40
        sta NEWVIDEO
        rep #$20
        .a16

; The title screen: the letters of ELEVATORS on shafts of their own, going up
; and down. They start in a line in the middle, each at a speed and in a
; direction picked at random, which they keep. The speeds are 1, 2 and 4 half
; lines a refresh, and they all turn around LETTER_TRAVEL lines from the middle:
; so when the slowest has been to one end and back, the others have been 2 or 4
; times, and they are all in line in the middle again (every 320 refreshes).
LETTER_COUNT  = 9
LETTER_MIDDLE = 92              ; the line of their tops
LETTER_TRAVEL = 80              ; the beam is at the highest just after they are drawn
LETTER_X      = 12              ; the first shaft (byte), and from one to the next
LETTER_STEP   = 16

        jsr clearScreen
        lda #LETTER_X
titleShaft:
        pha
        tax
        ldy #200
        jsr drawShaft
        pla
        clc
        adc #LETTER_STEP
        cmp #LETTER_X + LETTER_COUNT * LETTER_STEP
        bne titleShaft
        ldx #LETTER_COUNT * 2 - 2
        lda #LETTER_MIDDLE * 2
titleLetter:
        sta letterPos,x
        dex
        dex
        bpl titleLetter
        jsr pickSpeeds
        stz animFrame           ; letters have only one
        jsr drawLetters
        jsr waitVBL
        sep #$20
        .a8
        lda NEWVIDEO
        ora #$C0
        sta NEWVIDEO
        rep #$20
        .a16

; Until a key is pressed, move the letters, and stir the random seed. L turns on
; the cheat (the man can't be hit), Esc quits.
waitTitleKey:
        inc seedLow
        dec seedHigh
        jsr moveLetters
        jsr waitVBL
        jsr drawLetters
        lda KBD
        and #$0080
        beq waitTitleKey
        lda KBD
        and #$007F
        sta KBDSTRB
        cmp #KEY_ESC
        bne notEscape
        jmp quit
notEscape:
        cmp #$004C
        bne startGame
        inc cheat
startGame:
        lda #$0001
        sta animFrame

; A new game: Super Hi-Res on (it is off after a game over), building 1,
; three men.
newGame:
        sep #$20
        .a8
        lda NEWVIDEO
        ora #$C0
        sta NEWVIDEO
        rep #$20
        .a16
        stz buildingIndex
        lda #$0001
        sta building
        sta scoreOnes
        stz scoreTens
        lda #$0003
        sta menLeft

; Draw the building, its status and the man at the bottom left.
nextBuilding:
        jsr clearScreen
        jsr drawBuilding
        lda #$0002
        sta manDir
        sta lastDir
        lda #$0008
        sta manX
        sta lastX
        lda #$00A0
        sta manY
        stz hit
        stz dyingTime
        stz manDrawn            ; nothing under him to put back
        stz statusChanged
        jsr drawScene

; Each step of the game: elevators, keyboard (Esc quits) and the man, then
; draw it all during the vertical blank, so that no half-drawn frame shows.
; stepSpeeds has how often: the part of a step to do each time the screen is
; refreshed. The steps are worked out just before they are drawn.
gameLoop:
        lda buildingIndex
        asl a
        tax
        lda stepTime
        clc
        adc stepSpeeds,x
        sta stepTime
        bcc noStep
        jsr moveElevators
        jsr readKeys
        jsr moveMan
showStep:
        jsr waitVBL
        jsr drawScene
        bra gameLoop
noStep:
        jsr waitVBL
        bra gameLoop

; Pick a speed and a direction for each of the title's letters.
pickSpeeds:
        stz letterIndex
pickSpeed:
        ldx #$0003
        jsr random
        cmp #$0006              ; there are 6: try again
        bcs pickSpeed
        asl a
        tay
        lda letterSpeeds,y
        ldx letterIndex
        sta letterSpeed,x
        inx
        inx
        stx letterIndex
        cpx #LETTER_COUNT * 2
        bne pickSpeed
        rts

; Move the title's letters.
moveLetters:
        ldx #$0000
        ldy #LETTERS
moveLetter:
        lda letterPos,x
        clc
        adc letterSpeed,x
        sta letterPos,x
        cmp #(LETTER_MIDDLE - LETTER_TRAVEL) * 2
        beq turnLetter          ; every speed stops exactly at the ends
        cmp #(LETTER_MIDDLE + LETTER_TRAVEL) * 2
        bne letterMoved
turnLetter:
        lda #$0000
        sec
        sbc letterSpeed,x
        sta letterSpeed,x
        lda letterPos,x
letterMoved:
        lsr a
        sta elevators,y
        tya
        clc
        adc #ELEVATOR_SIZE
        tay
        inx
        inx
        cpx #LETTER_COUNT * 2
        bne moveLetter
        rts

; The speeds, in half lines a refresh; negative is up
letterSpeeds:
        .word 1, 2, 4, .loword(-1), .loword(-2), .loword(-4)

; Draw the title's letters: they are elevators too, after the game's.
drawLetters:
        lda #LETTERS
        sta elevatorIndex
        lda #LETTERS + LETTER_COUNT * ELEVATOR_SIZE
        sta elevatorEnd
        jmp drawElevators

; Put the video settings back as they were and quit to ProDOS.
quit:
        sep #$20
        .a8
        lda old80Columns
        bpl restoreAltChar      ; it was 40 columns, as it is now
        sta SET80VID
restoreAltChar:
        lda oldAltChar
        bmi restoreVideo        ; MouseText was on, as it is now
        sta CLRALTCHAR
restoreVideo:
        lda oldVideo
        sta NEWVIDEO
        lda oldShadow
        sta SHADOW
        lda oldBorder
        sta CLOCKCTL
        lda oldTextColor
        sta TBCOLOR
        rep #$20
        .a16
        sta KBDSTRB
        sec
        xce                     ; emulation mode, for ProDOS
        .a8
        .i8
quitProDOS:
        jsr MLI
        .byte MLI_QUIT
        .addr quitParams
        brk                     ; QUIT doesn't return
quitParams:                     ; 4 parameters, all 0
        .byte 4, 0
        .word $0000
        .byte 0
        .word $0000

; Not a IIGS: say so, wait for a key and quit. Still in emulation mode, and
; only 6502 instructions.
notIIgs:
        .a8
        .i8
        jsr HOME
        ldx #$00
notIIgsLoop:
        lda notIIgsText,x
        beq notIIgsKey
        ora #$80
        jsr COUT
        inx
        bne notIIgsLoop
notIIgsKey:
        lda a:.loword(KBD)
        bpl notIIgsKey
        sta a:.loword(KBDSTRB)
        jmp quitProDOS
notIIgsText:
        .byte "ELEVATORS NEEDS AN APPLE IIGS.", $0D
        .byte "PRESS ANY KEY TO EXIT", 0

; Esc quits, at any time. The arrow keys turn the man around (not while he
; climbs: the key waits until he is up). While he is dying, after a while any
; other key brings the next man.
readKeys:
        .a16
        .i16
        lda KBD
        sta key
        and #$0080
        beq readKeysDone
        lda key
        and #$007F
        cmp #KEY_ESC
        beq escapePressed
        lda manDir
        cmp #$0004
        bne keyPressed
readKeysDone:
        rts
escapePressed:
        pla                     ; readKeys' return address: we don't go back
        jmp quit
keyPressed:
        sta KBDSTRB
        lda dyingTime
        cmp #$0032
        bmi notDying
        pla
        jmp nextMan
notDying:
        lda key
        and #$007F
        cmp #KEY_LEFT
        bne notLeft
        lda #$0002
        sta manDir
        rts
notLeft:
        cmp #KEY_RIGHT
        bne notRight
        lda #$0000
        sta manDir
        rts
notRight:
        rts

; The dead man is gone: put the next one where the last
; one was standing, and end the game if there are none left.
nextMan:
        lda lastX
        sta manX
        lda lastDir
        sta manDir
        stz hit
        stz dyingTime
        lda menLeft
        bne continueGame
        lda scoreTens
        cmp highTens
        bmi gameOver
        bne newHighScore
        lda scoreOnes
        cmp highOnes
        bmi gameOver
newHighScore:
        lda scoreOnes
        sta highOnes
        lda scoreTens
        sta highTens
gameOver:
        jsr showGameOver
        jmp newGame
continueGame:
        jmp showStep

; Text screen: GAME OVER with the high score and this game's score;
; waits for a key (Esc quits).
showGameOver:
        ldx #$0000              ; clear the text screen first
clearText:
        lda blankLine,x
        sta TEXT_ROW0,x
        sta TEXT_ROW1,x
        sta TEXT_ROW2,x
        sta TEXT_ROW3,x
        sta TEXT_ROW4,x
        sta TEXT_ROW5,x
        sta TEXT_ROW6,x
        sta TEXT_ROW7,x
        sta TEXT_ROW8,x
        sta TEXT_ROW9,x
        sta TEXT_ROW10,x
        sta TEXT_ROW11,x
        sta TEXT_ROW12,x
        sta TEXT_ROW13,x
        sta TEXT_ROW14,x
        sta TEXT_ROW15,x
        sta TEXT_ROW16,x
        sta TEXT_ROW17,x
        sta TEXT_ROW18,x
        sta TEXT_ROW19,x
        sta TEXT_ROW20,x
        sta TEXT_ROW21,x
        sta TEXT_ROW22,x
        sta TEXT_ROW23,x
        inx
        inx
        cpx #$0028
        bne clearText
        sep #$20
        .a8
        lda NEWVIDEO
        and #$3F
        sta NEWVIDEO
        rep #$20
        .a16
        ldx #$0000
gameOverLine:
        lda gameOverText,x
        sta TEXT_ROW6,x
        lda gameOverLine1,x
        sta TEXT_ROW7,x
        lda gameOverLine2,x
        sta TEXT_ROW8,x
        lda gameOverLine3,x
        sta TEXT_ROW9,x
        lda gameOverLine4,x
        sta TEXT_ROW10,x
        lda gameOverLine5,x
        sta TEXT_ROW14,x
        lda gameOverLine6,x
        sta TEXT_ROW15,x
        lda gameOverLine7,x
        sta TEXT_ROW16,x
        inx
        inx
        cpx #$0028
        bne gameOverLine
        clc
        lda TEXT_ROW8+24
        and #$FF00
        adc #$00B0
        adc highTens
        sta TEXT_ROW8+24
        lda TEXT_ROW8+25
        and #$FF00
        adc #$00B0
        adc highOnes
        sta TEXT_ROW8+25
        lda TEXT_ROW9+24
        and #$FF00
        adc #$00B0
        adc scoreTens
        sta TEXT_ROW9+24
        lda TEXT_ROW9+25
        and #$FF00
        adc #$00B0
        adc scoreOnes
        sta TEXT_ROW9+25
gameOverKey:
        lda KBD
        and #$0080
        beq gameOverKey
        lda KBD
        and #$007F
        cmp #KEY_ESC
        beq gameOverEscape
        sta KBDSTRB
        rts
gameOverEscape:
        pla                     ; the return address: we don't go back
        jmp quit

; One more floor climbed: the score is two digits, scoreTens:scoreOnes.
addFloor:
        inc scoreOnes
        lda scoreOnes
        cmp #$000A
        bne addFloorDone
        inc scoreTens
        stz scoreOnes
addFloorDone:
        rts

; Move the man one step: dying, climbing, running left or right.
moveMan:
        lda cheat
        bne notDying2
        lda hit
        beq notDying2
        inc dyingTime
        lda dyingTime
        cmp #$0001
        bne dyingStep
        dec menLeft
        inc statusChanged
dyingStep:
        lda dyingTime
        cmp #$00C8
        beq manGone
        rts
manGone:
        pla                     ; moveMan's return address: we don't go back
        jmp nextMan
notDying2:
        lda manDir
        beq runningRight
        cmp #$0002
        beq runningLeft
        lda manY
        dec a
        dec a
        sta manY
        and #$FFE0
        cmp manY
        bne climbDone
        lda lastDir
        sta manDir
        lda manX
        sta lastX
        jsr addFloor
        inc statusChanged
climbDone:
        rts
runningLeft:
        lda manX
        cmp #$000A
        bpl stepLeft
        lda #$0008
        sta manX
        lda manY
        cmp #$0080
        beq leftLadder
        cmp #$0040
        bne moveManDone
leftLadder:
        lda manDir
        sta lastDir
        lda #$0004
        sta manDir
        bra moveManDone
stepLeft:
        lda manX
        sec
        sbc #$0001
        sta manX
        bra moveManDone
runningRight:
        lda manX
        cmp #$0076
        bmi stepRight
        lda #$0078
        sta manX
        lda manY
        cmp #$0020
        beq buildingDone
        cmp #$00A0
        beq rightLadder
        cmp #$0060
        bne moveManDone
rightLadder:
        lda manDir
        sta lastDir
        lda #$0004
        sta manDir
        bra moveManDone
stepRight:
        lda manX
        clc
        adc #$0001
        sta manX
moveManDone:
        rts

; Out the top right: the next building is faster. After 8, quit.
buildingDone:
        pla
        inc buildingIndex
        lda buildingIndex
        cmp #$0008
        beq allBuildingsDone
        jsr addFloor
        inc building
        jmp nextBuilding
allBuildingsDone:
        jmp quit

; Move the 6 elevators, which go up and down at random speeds (0 to 3
; lines a frame), and see if one hits the man.
moveElevators:
        lda animFrame
        eor #$0001
        sta animFrame
        stz elevatorIndex
elevatorLoop:
        ldy elevatorIndex
        lda elevators,y
        cmp #$00A0
        beq atBottom
        cmp #$0020
        bne moveElevator
        ldx #$0002
        jsr random
        ldy elevatorIndex
        sta elevatorSpeed,y
        bra moveElevator
atBottom:
        ldx #$0002
        jsr random
        eor #$FFFF
        inc a
        ldy elevatorIndex
        sta elevatorSpeed,y
moveElevator:
        ldy elevatorIndex
        lda elevators,y
        clc
        adc elevatorSpeed,y
        sta elevators,y
        cmp #$0021
        bmi clampTop
        cmp #$00A0
        bpl clampBottom
        bra checkHit
clampTop:
        lda #$0020
        sta elevators,y
        bra checkHit
clampBottom:
        lda #$00A0
        sta elevators,y
checkHit:
        lda elevators,y
        clc
        adc #$000F
        cmp manY
        bmi nextElevator
        lda elevators,y
        sec
        sbc #$000F
        cmp manY
        bpl nextElevator
        lda elevatorX,y
        sec
        sbc #$0007
        cmp manX
        bpl nextElevator
        lda elevatorX,y
        clc
        adc #$0007
        cmp manX
        bmi nextElevator
        inc hit
nextElevator:
        clc
        lda elevatorIndex
        adc #ELEVATOR_SIZE
        sta elevatorIndex
        cmp #ELEVATOR_SIZE * 6
        beq elevatorsDone
        jmp elevatorLoop
elevatorsDone:
        rts

; Draw building number buildingIndex: the walls and floors, the
; elevator shafts, the ladders and the status labels.
drawBuilding:
        lda buildingIndex
        asl a
        tay
        lda wallTiles,y
        sta wallTile
        lda ladderTiles,y
        sta ladderTile
        lda elevatorTiles,y
        sta elevatorTile
        sta elevator5Tile
        clc
        adc #$0002
        sta elevator2Tile
        adc #$0002
        sta elevator3Tile
        adc #$0002
        sta elevator1Tile
        sta elevator4Tile
        stz loopX
        lda #$0001
        sta loopY
wallLoop:
        ldx loopX
        beq drawWall
        cpx #$0010
        beq drawWall
        lda loopY
        and #$0001
        beq nextWall
drawWall:
        ldy loopY
        lda wallTile
        jsr drawTile
nextWall:
        inc loopX
        lda loopX
        cmp #$0011
        bne wallLoop
        stz loopX
        inc loopY
        lda loopY
        cmp #$000C
        bne wallLoop
        lda #$0002
        sta loopY
        lda #$0003
        sta loopX
shaftLoop:
        ldx loopX
        ldy loopY
        lda #$0007
        jsr drawTile
        lda loopX
        clc
        adc #$0002
        sta loopX
        cmp #$000F
        bne shaftLoop
        lda #$0003
        sta loopX
        inc loopY
        lda loopY
        cmp #$000B
        bne shaftLoop
        ldx #$0001
        ldy #$0003
        lda ladderTile
        jsr drawTile
        ldx #$0001
        ldy #$0004
        lda #$0008
        jsr drawTile
        ldx #$0001
        ldy #$0007
        lda ladderTile
        jsr drawTile
        ldx #$0001
        ldy #$0008
        lda #$0008
        jsr drawTile
        ldx #$000F
        ldy #$0005
        lda ladderTile
        jsr drawTile
        ldx #$000F
        ldy #$0006
        lda #$0008
        jsr drawTile
        ldx #$000F
        ldy #$0009
        lda ladderTile
        jsr drawTile
        ldx #$000F
        ldy #$000A
        lda #$0008
        jsr drawTile
        ldx #$0012
        ldy #$0000
        lda #$003A
        jsr drawTile
        ldx #$0013
        ldy #$0000
        lda #$003B
        jsr drawTile
        ldx #$0013
        ldy #$0002
        lda #$003C
        jsr drawTile
        ldx #$0013
        ldy #$0004
        lda #$003D
        jsr drawTile
        jsr drawStatus
        rts

; The building, the score and the men left, at the right of the screen.
drawStatus:
        ldx #$0012
        ldy #$0001
        lda #$0030
        jsr drawTile
        ldx #$0013
        ldy #$0001
        lda building
        clc
        adc #$0030
        jsr drawTile
        ldx #$0013
        ldy #$0003
        lda scoreOnes
        clc
        adc #$0030
        jsr drawTile
        ldx #$0012
        ldy #$0003
        lda scoreTens
        clc
        adc #$0030
        jsr drawTile
        ldx #$0012
        ldy #$0005
        lda #$0030
        jsr drawTile
        ldx #$0013
        ldy #$0005
        lda menLeft
        clc
        adc #$0030
        jsr drawTile
        rts

loopX:
        .word $0000
loopY:
        .word $0000

; The video soft switches when we started, to put back: a byte each
oldBorder:
        .byte $00
oldTextColor:
        .byte $00
oldVideo:
        .byte $00
oldShadow:
        .byte $00
old80Columns:                   ; bit 7: on
        .byte $00
oldAltChar:                     ; bit 7: on
        .byte $00

; The game over screen: lines of 40-column text, in the alternate character
; set (so $40-$5F are MouseText: see TEXTLINE).
blankLine:
        TEXTLINE "                                        "

; The game over box
gameOverText:
        TEXTLINE "            _______________             "
gameOverLine1:
        TEXTLINE "           [               ]            "
gameOverLine2:
        TEXTLINE "           [ High Score:00 ]            "
gameOverLine3:
        TEXTLINE "           [ Your Score:00 ]            "
gameOverLine4:
        TEXTLINE "           [_______________]            "
gameOverLine5:
        TEXTLINE "               _________                "
gameOverLine6:
        TEXTLINE "              [Game Over]               "
gameOverLine7:
        TEXTLINE "               ~~~~~~~~~                "

; Game variables
elevatorIndex:
        .word $0000

; 0 or 1: the man's and the elevators' two frames
animFrame:
        .word $0001
; 1 to 8, as shown
building:
        .word $0000

; The score: floors climbed
scoreOnes:
        .word $0000
scoreTens:
        .word $0000
menLeft:
        .word $0000
highOnes:
        .word $0000
highTens:
        .word $0000

; Not 0: the man can't be hit (L on the title screen)
cheat:
        .word $0000

; 6 elevators of 10 bytes: Y (line of the top), X (byte), the speed (lines a
; step, up is negative), the tile (+animFrame) and the Y it was last drawn at
ELEVATOR_SIZE = 10
elevators:
        .word $0020
elevatorX:
        .word $0018
elevatorSpeed:
        .word $0000
elevatorTile:
        .word $0010
elevatorDrawn:
        .word $0020
        .word $0020,$0028,$0000
elevator1Tile:
        .word $0016,$0020
        .word $0020,$0038,$0000
elevator2Tile:
        .word $0012,$0020
        .word $0020,$0048,$0000
elevator3Tile:
        .word $0014,$0020
        .word $0020,$0058,$0000
elevator4Tile:
        .word $0016,$0020
        .word $0020,$0068,$0000
elevator5Tile:
        .word $0010,$0020

; After them, the title screen's letters: the same, with no speed there
LETTERS = * - elevators
.macro LETTER number, tile
        .word LETTER_MIDDLE, LETTER_X + number * LETTER_STEP, $0000, tile, LETTER_MIDDLE
.endmacro
        LETTER 0, 72            ; E
        LETTER 1, 73            ; L
        LETTER 2, 72            ; E
        LETTER 3, 78            ; V
        LETTER 4, 71            ; A
        LETTER 5, 77            ; T
        LETTER 6, 74            ; O
        LETTER 7, 75            ; R
        LETTER 8, 76            ; S

; The man: X in bytes (2 pixels), Y the line of his top
manX:
        .word $0000
manY:
        .word $0000

; 0 running right, 2 running left, 4 climbing (also his tile, +animFrame)
manDir:
        .word $0000

; His direction before climbing, and where the next man starts
lastDir:
        .word $0000
lastX:
        .word $0000

; The speed of each building: 65536ths of a step for each refresh of the
; screen (60 a second), from the 1991 delay loop's timing on a 2.8 MHz IIGS:
; 471, 440, 409, 377, 346, 315, 284 and 252 screen lines a step, and a
; refresh is 262. The last was a little faster than one a refresh.
stepSpeeds:
        .word 262 * 65536 / 471, 262 * 65536 / 440, 262 * 65536 / 409
        .word 262 * 65536 / 377, 262 * 65536 / 346, 262 * 65536 / 315
        .word 262 * 65536 / 284, $FFFF

; The part of a step that has gone by
stepTime:
        .word $0000

; Not 0: the score or the men left have to be drawn again
statusChanged:
        .word $0000

; Not 0: the man is on the screen, at manAddr, and spriteBack is under him
manDrawn:
        .word $0000
key:
        .word $0000

; Not 0: an elevator hit him
hit:
        .word $0000

; Frames since he was hit
dyingTime:
        .word $0000

; 0 to 7
buildingIndex:
        .word $0000
wallTile:
        .word $0000
ladderTile:
        .word $0000

; For each building: the wall tile, the ladder's top tile and the first
; elevator tile
wallTiles:
        .word $0006,$003E,$0040,$0042,$0044,$003E,$0006,$0044
ladderTiles:
        .word $0009,$003F,$0041,$0043,$0045,$003F,$0009,$0045
elevatorTiles:
        .word $0010,$0018,$0020,$0028,$0018,$0010,$0020,$0028

; Wait for the start of the next vertical blank.
waitVBL:
        .a16
        .i16
        sep #$20
        .a8
waitBlankEnd:
        lda RDVBLBAR
        bmi waitBlankEnd
waitBlankStart:
        lda RDVBLBAR
        bpl waitBlankStart
        rep #$20
        .a16
        rts

; Draw the elevators and the man where they are now. Called at the start of
; the vertical blank, and done before the beam gets to the top floor, so the
; screen is never seen with the man off it. He is taken off first and put
; back last, on top of the elevators.
drawScene:
        lda manDrawn
        beq drawGameElevators
        ldx manAddr
        lda #spriteBack
        jsr drawBlock
drawGameElevators:
        stz elevatorIndex
        lda #ELEVATOR_SIZE * 6
        sta elevatorEnd
        jsr drawElevators

        lda manY
        jsr lineOffset
        clc
        adc manX
        sta manAddr
        tax
        jsr saveBack
        lda #$0001
        sta manDrawn
        ldx manAddr
        lda dyingTime
        bne drawDeadMan
        lda animFrame
        clc
        adc manDir
        jsr tileAddress
        jsr drawMasked
        bra manDone
drawDeadMan:
        jsr drawDead
manDone:
        lda statusChanged
        beq statusDone
        stz statusChanged
        jsr drawStatus
statusDone:
        rts

; Draw the elevators from elevatorIndex up to elevatorEnd where they are now,
; and the lines of shaft they have left.
drawElevators:
        ldy elevatorIndex
        lda elevators,y
        sec
        sbc elevatorDrawn,y
        beq shaftDone
        bmi movedUp
        sta shaftLines          ; down: the lines above it, from its old top
        lda elevatorDrawn,y
        bra fixShaft
movedUp:
        eor #$FFFF
        inc a
        sta shaftLines          ; up: the lines below it
        lda elevators,y
        clc
        adc #$0010
fixShaft:
        jsr lineOffset
        clc
        adc elevatorX,y
        tax
        ldy shaftLines
        jsr drawShaft
        ldy elevatorIndex
shaftDone:
        lda elevators,y
        sta elevatorDrawn,y
        jsr lineOffset
        clc
        adc elevatorX,y
        tax
        lda animFrame
        clc
        adc elevatorTile,y
        jsr tileAddress
        jsr drawBlock
        lda elevatorIndex
        clc
        adc #ELEVATOR_SIZE
        sta elevatorIndex
        cmp elevatorEnd
        bne drawElevators
        rts

; A = the offset of line A on the screen: * 160. Keeps X and Y.
lineOffset:
        asl a
        asl a
        asl a
        asl a
        asl a
        sta drawTemp
        asl a
        asl a
        clc
        adc drawTemp
        rts

; A = the address of tile A: * 128. Keeps X and Y.
tileAddress:
        and #$00FF
        xba
        lsr a
        clc
        adc #tiles
        rts

; Draw tile A (0 to 78, 16 x 16 pixels) at column X, row Y (16 pixels each).
drawTile:
        pha
        txa
        asl a
        asl a
        asl a
        sta drawX
        tya
        asl a
        asl a
        asl a
        asl a
        jsr lineOffset
        clc
        adc drawX
        tax
        pla
        jsr tileAddress         ; and on to drawBlock

; The routines that draw: 16 lines of 8 bytes, at offset X on the screen, with
; the loops unrolled for speed. The direct page is on the picture and the data
; bank is the screen's, so our variables are out of reach (but for f:).
.macro SCREENBANK
        phb
        pea $E1E1
        plb
        plb
.endmacro

; Copy the 128 bytes at A (a tile, or spriteBack) to the screen.
drawBlock:
        phd
        tcd
        SCREENBANK
        .repeat 16, row
        .repeat 4, col
        lda z:row * 8 + col * 2
        sta a:SHR_PIXELS + row * 160 + col * 2,x
        .endrepeat
        .endrepeat
        plb
        pld
        rts

; Copy the screen to spriteBack.
saveBack:
        SCREENBANK
        .repeat 16, row
        .repeat 4, col
        lda a:SHR_PIXELS + row * 160 + col * 2,x
        sta f:spriteBack + row * 8 + col * 2
        .endrepeat
        .endrepeat
        plb
        rts

; AND the tile at A onto what saveBack just saved: black pixels in the tile
; are drawn, white ones ($F) let the background through.
drawMasked:
        phd
        tcd
        SCREENBANK
        .repeat 16, row
        .repeat 4, col
        lda f:spriteBack + row * 8 + col * 2
        and z:row * 8 + col * 2
        sta a:SHR_PIXELS + row * 160 + col * 2,x
        .endrepeat
        .endrepeat
        plb
        pld
        rts

; Draw the squashed man onto what saveBack just saved.
drawDead:
        SCREENBANK
        .repeat 16, row
        .repeat 4, col
        lda f:spriteBack + row * 8 + col * 2
        and f:deadMask + row * 8 + col * 2
        ora f:deadImage + row * 8 + col * 2
        sta a:SHR_PIXELS + row * 160 + col * 2,x
        .endrepeat
        .endrepeat
        plb
        rts

; Get the squashed man ready to draw. He is red, so he can't just be ANDed on
; like the running man: in his tile, color 1 (the background's gray) is the
; part to see through. deadMask is $F there and 0 on him, deadImage the
; opposite: 0 there and his own colors on him.
DEAD_TILE = tiles + 10 * 128
makeDeadMan:
        ldx #$007F
        sep #$20                ; a byte, 2 pixels, at a time
        .a8
deadPixels:
        stz deadMask,x
        lda DEAD_TILE,x
        and #$F0
        cmp #$10
        bne deadRight
        lda #$F0
        sta deadMask,x
deadRight:
        lda DEAD_TILE,x
        and #$0F
        cmp #$01
        bne deadPixelsDone
        lda #$0F
        ora deadMask,x
        sta deadMask,x
deadPixelsDone:
        lda deadMask,x
        eor #$FF
        and DEAD_TILE,x
        sta deadImage,x
        dex
        bpl deadPixels
        rep #$20
        .a16
        rts

; Draw Y lines of an elevator shaft: the lines of its tile are all the same.
drawShaft:
        phd
        lda #tiles + 7 * 128
        tcd
        SCREENBANK
drawShaftLine:
        .repeat 4, col
        lda z:col * 2
        sta a:SHR_PIXELS + col * 2,x
        .endrepeat
        txa
        clc
        adc #160
        tax
        dey
        bne drawShaftLine
        plb
        pld
        rts
drawTemp:
        .word $0000
drawX:
        .word $0000
shaftLines:
        .word $0000

.segment "BSS"        ; not in the file, and not cleared

; Where drawElevators stops
elevatorEnd:
        .res 2

; The title's letters: where they are and their speeds, in half lines
letterPos:
        .res LETTER_COUNT * 2
letterSpeed:
        .res LETTER_COUNT * 2
letterIndex:
        .res 2

; What is under the man: 16 lines of 8 bytes
spriteBack:
        .res 128

; And where it was: an offset on the screen
manAddr:
        .res 2

; The squashed man, from makeDeadMan
deadMask:
        .res 128
deadImage:
        .res 128
.segment "CODE"

; Fill the screen with color 1, SCBs 0 (320 mode, palette 0), and set
; palette 0.
clearScreen:
        lda #$1111
        ldx #$0000
fillPixels:
        sta SHR_BANK + SHR_PIXELS,x
        inx
        inx
        cpx #200 * 160
        bne fillPixels
        lda #$0000
        ldx #$0000
fillSCBs:
        sta SHR_BANK + SHR_SCB,x
        inx
        inx
        cpx #200
        bne fillSCBs
        ldx #$0000
setPalette:
        lda palette,x
        sta SHR_BANK + SHR_PALETTE,x
        inx
        inx
        cpx #32
        bne setPalette
        rts

; Palette 0: $0RGB
palette:
        .word $0000,$0555,$0777,$0AAA,$0CCC,$0B63,$0846,$0D00
        .word $000F,$0FF0,$00F0,$0070,$0520,$0630,$00DF,$0FFF

; The random number generator: a 32-bit shift register
seedHigh:
        .word $3877
seedLow:
        .word $2093

; A = a random number of X bits.
random:
        .a16
        .i16
        stz randomMask
randomBits:
        jsr randomStep
        sec
        rol randomMask
        dex
        bne randomBits
        lda seedLow
        and randomMask
        rts

; One step of the shift register.
randomStep:
        lda seedHigh
        and #$4800
        asl a
        sta randomTemp
        asl a
        asl a
        asl a
        eor randomTemp
        asl a
        rol seedLow
        rol seedHigh
        rts

; Start the random numbers somewhere new each time the program runs: from the
; clock (ProDOS has the time, to the minute) and where the beam is.
stirSeed:
        lda PRODOS_TIME
        eor seedLow
        sta seedLow
        sep #$20
        .a8
        lda VERTCNT
        eor seedHigh
        sta seedHigh
        lda HORIZCNT
        eor seedHigh+1
        sta seedHigh+1
        rep #$20
        .a16
        lda seedHigh            ; all 0 would stay 0
        ora #$0001
        sta seedHigh
        ldy #$0040              ; mix it well: 1024 steps
stirMore:
        ldx #$0010
        jsr random
        dey
        bne stirMore
        rts

; Unused: seed the random numbers with X and Y.
setSeed:
        stx seedLow
        sty seedHigh
        rts
randomTemp:
        .word $0000
randomMask:
        .word $0000

; The tiles, 128 bytes each, from images/tiles.png (scripts/tilesgen.py)
tiles:
        .incbin "tiles.bin"
