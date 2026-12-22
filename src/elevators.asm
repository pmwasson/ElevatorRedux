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

; The direct page: $80 up is free under ProDOS 8
src     = $80           ; a tile (long pointer)
dst     = $84           ; the screen (long pointer)
back    = $88           ; spriteBack (long pointer)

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
        clc
        xce
        rep #$30
        .a16
        .i16
        phk
        plb

; Keep the video settings to put back when we quit, then set up a 40-column
; text screen with MouseText.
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
        rep #$20
        .a16
        ldx #$0000
showTitle:
        lda titleText,x
        sta TEXT_ROW0,x
        lda titleLine1,x
        sta TEXT_ROW1,x
        lda titleLine2,x
        sta TEXT_ROW2,x
        lda titleLine3,x
        sta TEXT_ROW6,x
        lda titleLine4,x
        sta TEXT_ROW7,x
        lda titleLine5,x
        sta TEXT_ROW8,x
        lda titleLine6,x
        sta TEXT_ROW9,x
        lda titleLine7,x
        sta TEXT_ROW10,x
        lda titleLine8,x
        sta TEXT_ROW13,x
        lda titleLine9,x
        sta TEXT_ROW14,x
        lda titleLine10,x
        sta TEXT_ROW15,x
        lda titleLine11,x
        sta TEXT_ROW16,x
        lda titleLine12,x
        sta TEXT_ROW18,x
        lda titleLine13,x
        sta TEXT_ROW23,x
        lda blankLine,x
        sta TEXT_ROW3,x
        sta TEXT_ROW4,x
        sta TEXT_ROW5,x
        sta TEXT_ROW11,x
        sta TEXT_ROW12,x
        sta TEXT_ROW17,x
        sta TEXT_ROW19,x
        sta TEXT_ROW20,x
        sta TEXT_ROW21,x
        sta TEXT_ROW22,x
        inx
        inx
        cpx #$0028
        beq waitTitleKey
        jmp showTitle

; Wait for a key on the title screen, stirring the random seed.
; L turns on the cheat (the man can't be hit).
waitTitleKey:
        inc seedLow
        dec seedHigh
        lda KBD
        and #$0080
        beq waitTitleKey
        sta KBDSTRB
        lda KBD
        and #$007F
        cmp #KEY_ESC
        bne notEscape
        jmp quit
notEscape:
        cmp #$004C
        bne startGame
        inc cheat

; No shadowing: we draw straight to bank $E1, and it would slow down writes to
; our own variables, which are where hi-res page 1 is.
startGame:
        sep #$20
        .a8
        lda SHADOW
        ora #SHADOW_NONE
        sta SHADOW
        rep #$20
        .a16

; A new game: Super Hi-Res on, building 1, three men.
newGame:
        sep #$20
        .a8
        lda NEWVIDEO
        ora #$C0
        sta NEWVIDEO
        rep #$20
        .a16
        stz buildingIndex
        lda #$2328
        sta delay
        lda #$0001
        sta building
        sta scoreOnes
        stz scoreTens
        lda #$0003
        sta menLeft

; Draw the building, its status and the man at the bottom left.
nextBuilding:
        jsr clearScreen
        stz offsetX
        stz offsetY
        jsr drawBuilding
        lda #$0002
        sta manDir
        sta lastDir
        lda #$0008
        sta manX
        sta lastX
        sta offsetX
        lda #$00A0
        sta manY
        sta offsetY
        ldx #$0000
        ldy #$0000
        lda #$0003
        jsr drawSprite
        stz hit
        stz dyingTime

; Each frame: elevators, keyboard (Esc quits), the man, then a delay loop
; that sets the speed.
gameLoop:
        jsr moveElevators
        jsr readKeys
        jsr moveMan
        ldx delay
delayLoop:
        dex
        bne delayLoop
        bra gameLoop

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

; The dead man is gone: erase him, put the next one where the last
; one was standing, and end the game if there are none left.
nextMan:
        lda manX
        sta offsetX
        lda manY
        sta offsetY
        ldx #$0000
        ldy #$0000
        lda #$000F
        jsr drawTile
        stz offsetX
        stz offsetY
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
        jmp gameLoop

; Text screen: GAME OVER with the high score and this game's score;
; waits for a key (Esc quits).
showGameOver:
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
        lda blankLine,x
        sta TEXT_ROW13,x
        sta TEXT_ROW18,x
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
        jsr drawStatus
dyingStep:
        cmp #$00C8
        bne drawDeadMan
        pla                     ; moveMan's return address: we don't go back
        jmp nextMan
drawDeadMan:
        lda manX
        sta offsetX
        lda manY
        sta offsetY
        ldx #$0000
        ldy #$0000
        lda #$000A
        jsr drawTile
        stz offsetX
        stz offsetY
        rts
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
        jsr drawStatus
climbDone:
        bra drawMan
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
        bne drawMan
leftLadder:
        lda manDir
        sta lastDir
        lda #$0004
        sta manDir
        bra drawMan
stepLeft:
        lda manX
        sec
        sbc #$0001
        sta manX
        bra drawMan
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
        bne drawMan
rightLadder:
        lda manDir
        sta lastDir
        lda #$0004
        sta manDir
        bra drawMan
stepRight:
        lda manX
        clc
        adc #$0001
        sta manX
drawMan:
        jsr eraseSprite
        lda manX
        sta offsetX
        lda manY
        sta offsetY
        ldx #$0000
        ldy #$0000
        lda animFrame
        clc
        adc manDir
        jsr drawSprite
        stz offsetX
        stz offsetY
        rts

; Out the top right: the next building is faster. After 8, quit.
buildingDone:
        pla
        lda delay
        sec
        sbc #$0400
        sta delay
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
        sta oldElevatorY
        clc
        adc elevatorSpeed,y
        sta elevators,y
        cmp #$0021
        bmi clampTop
        cmp #$00A0
        bpl clampBottom
        bra drawElevator
clampTop:
        lda #$0020
        sta elevators,y
        bra drawElevator
clampBottom:
        lda #$00A0
        sta elevators,y
drawElevator:
        lda elevatorX,y
        sta offsetX
        lda oldElevatorY
        sta offsetY
        ldx #$0000
        ldy #$0000
        lda #$0007
        jsr drawTile
        ldy elevatorIndex
        lda elevators,y
        sta offsetY
        clc
        lda animFrame
        adc elevatorTile,y
        ldx #$0000
        ldy #$0000
        jsr drawTile
        ldy elevatorIndex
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
        jsr eraseSprite
nextElevator:
        clc
        lda elevatorIndex
        adc #$0008
        sta elevatorIndex
        cmp #$0030
        beq elevatorsDone
        jmp elevatorLoop
elevatorsDone:
        stz offsetX
        stz offsetY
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

; The title screen, 40 x 24 text, in the alternate character set (so
; $40-$5F are MouseText: Z and _ are the box's sides, L the bottom, S a
; check mark, \ the bar). Each line is 40 bytes; showTitle copies them to the screen.
titleText:
        TEXTLINE " ______________________________________ "
titleLine1:
        TEXTLINE "[Elevators: by Paul Wasson, 1/91 ver1.0]"
titleLine2:
        TEXTLINE " ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ "
titleLine3:
        TEXTLINE " Elevators is a ShareWare game.  Give   "
titleLine4:
        TEXTLINE " copies to everyone you know.  If you   "
titleLine5:
        TEXTLINE " like it, send *** to Paul Wasson,      "
titleLine6:
        TEXTLINE "            **** ********** *****       "
titleLine7:
        TEXTLINE "              ********, **  *****       "
titleLine8:
        TEXTLINE " Use the right and left arrow keys to   "
titleLine9:
        TEXTLINE " move your man.  You get three men to   "
titleLine10:
        TEXTLINE " try and ascend 8 buildings.  To exit   "
titleLine11:
        TEXTLINE " the program, press Esc.                "
titleLine12:
        TEXTLINE "           === Good Luck ===            "
titleLine13:
        TEXTLINE "[########Press any key to begin########]"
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
oldElevatorY:
        .word $0000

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

; 6 elevators of 8 bytes: Y (line of the top), X (byte), the speed
; (lines a frame, up is negative) and the tile (+animFrame)
elevators:
        .word $0020
elevatorX:
        .word $0018
elevatorSpeed:
        .word $0000
elevatorTile:
        .word $0010,$0020,$0028,$0000
elevator1Tile:
        .word $0016,$0020,$0038,$0000
elevator2Tile:
        .word $0012,$0020,$0048,$0000
elevator3Tile:
        .word $0014,$0020,$0058,$0000
elevator4Tile:
        .word $0016,$0020,$0068,$0000
elevator5Tile:
        .word $0010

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

; The delay loop's count: the speed of the game
delay:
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

; Draw tile A (0 to 70, 16 x 16 pixels) at column X, row Y (16 pixels
; each), moved by offsetX bytes and offsetY lines. Copies it over the screen.
drawTile:
        .a16
        .i16
        and #$00FF
        stx drawX
        sty drawY
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #tiles
        sta src
        lda #^tiles
        sta src+2
        lda screenBank
        sta dst+2
        lda drawX
        asl a
        asl a
        asl a
        clc
        adc offsetX
        adc screen
        sta dst
        lda drawY
        asl a
        asl a
        asl a
        asl a
        clc
        adc offsetY
        asl a
        asl a
        asl a
        asl a
        asl a
        sta drawTemp
        clc
        adc dst
        sta dst
        lda drawTemp
        asl a
        asl a
        clc
        adc dst
        sta dst
        ldx #$0010
drawTileLine:
        ldy #$0000
        lda [src],y
        sta [dst],y
        iny
        iny
        lda [src],y
        sta [dst],y
        iny
        iny
        lda [src],y
        sta [dst],y
        iny
        iny
        lda [src],y
        sta [dst],y
        clc
        lda #$0008
        adc src
        sta src
        clc
        lda #$00A0
        adc dst
        sta dst
        dex
        bne drawTileLine
        rts

; Draw tile A like drawTile, but ANDed onto the screen, keeping what was
; there in spriteBack so that eraseSprite can put it back.
drawSprite:
        pha
        lda #.loword(spriteBack)
        sta back
        lda #^spriteBack
        sta back+2
        pla
        and #$00FF
        stx drawX
        sty drawY
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #tiles
        sta src
        lda #^tiles
        sta src+2
        lda screenBank
        sta dst+2
        lda drawX
        asl a
        asl a
        asl a
        clc
        adc offsetX
        adc screen
        sta dst
        lda drawY
        asl a
        asl a
        asl a
        asl a
        clc
        adc offsetY
        asl a
        asl a
        asl a
        asl a
        asl a
        sta drawTemp
        clc
        adc dst
        sta dst
        lda drawTemp
        asl a
        asl a
        clc
        adc dst
        sta dst
        sta spriteAddr
        ldx #$0010
drawSpriteLine:
        ldy #$0000
        lda [dst],y
        sta [back],y
        and [src],y
        sta [dst],y
        iny
        iny
        lda [dst],y
        sta [back],y
        and [src],y
        sta [dst],y
        iny
        iny
        lda [dst],y
        sta [back],y
        and [src],y
        sta [dst],y
        iny
        iny
        lda [dst],y
        sta [back],y
        and [src],y
        sta [dst],y
        clc
        lda #$0008
        adc src
        sta src
        clc
        lda #$0008
        adc back
        sta back
        clc
        lda #$00A0
        adc dst
        sta dst
        dex
        bne drawSpriteLine
        rts

; Put back what drawSprite drew over.
eraseSprite:
        lda #.loword(spriteBack)
        sta back
        lda #^spriteBack
        sta back+2
        lda spriteAddr
        sta dst
        ldx #$0010
eraseSpriteLine:
        ldy #$0000
        lda [back],y
        sta [dst],y
        iny
        iny
        lda [back],y
        sta [dst],y
        iny
        iny
        lda [back],y
        sta [dst],y
        iny
        iny
        lda [back],y
        sta [dst],y
        clc
        lda #$0008
        adc back
        sta back
        clc
        lda #$00A0
        adc dst
        sta dst
        dex
        bne eraseSpriteLine
        rts
drawTemp:
        .word $0000
drawX:
        .word $0000
drawY:
        .word $0000

; The Super Hi-Res screen: $E1/2000
screen:
        .word $2000
screenBank:
        .word $00E1

.segment "BSS"        ; not in the file, and not cleared

; What is under the man: 16 lines of 8 bytes
spriteBack:
        .res 128

; And where it was
spriteAddr:
        .res 2
.segment "CODE"

; Fill the screen with color 1, SCBs 0 (320 mode, palette 0), and set
; palette 0.
clearScreen:
        .a16
        .i16
        lda screen
        sta dst
        lda screenBank
        sta dst+2
        lda #$1111
        ldy #$0000
fillPixels:
        sta [dst],y
        iny
        iny
        cpy #$7D00
        bne fillPixels
        lda #$0000
fillSCBs:
        sta [dst],y
        iny
        iny
        cpy #$7DC8
        bne fillSCBs
        ldy #$7E00
        ldx #$0000
setPalette:
        lda palette,x
        sta [dst],y
        inx
        inx
        iny
        iny
        cpy #$7E20
        bne setPalette
        rts

; Palette 0: $0RGB
palette:
        .word $0000,$0555,$0777,$0AAA,$0CCC,$0B63,$0846,$0D00
        .word $000F,$0FF0,$00F0,$0070,$0520,$0630,$00DF,$0FFF

; Added to drawTile's position: bytes and lines
offsetX:
        .word $0000
offsetY:
        .word $0008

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
