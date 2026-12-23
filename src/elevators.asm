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
        .include "sounds.inc"   ; build/, from sfxgen.py

        .import soundInit, soundShutdown, updateSound, startTune, toggleSound
        .import soundWanted
        .import tuneFloor, tuneBuilding, tuneGameOver, tuneHighScore, tuneWin
        .import tuneTitle

; Play a sound after the next drawing, at a frequency (sfxgen.py's name_FREQ is
; how it was made). Uses A.
.macro SOUND number, frequency
        lda #frequency
        sta soundWanted + number * 2
.endmacro

; Positions are fixed point, in a word: pixels (or lines) in the high byte and
; 256ths in the low one. Both fit: X goes up to 240 and Y to 160. They are
; unsigned, so compare them with bcc / bcs. Speeds are the same, for each refresh
; of the screen (60 a second).
FLOOR         = 32 * 256        ; from one floor to the next
TOP_FLOOR     = 32 * 256        ; where the man and the elevators are on it
BOTTOM_FLOOR  = 160 * 256
LEFT_WALL     = 16 * 256        ; as far as the man goes
RIGHT_WALL    = 240 * 256
HIT_X         = 12              ; he is hit when closer than this to an
HIT_Y         = 14              ; elevator, both ways (they are 16 x 16)
ELEVATOR_SIZE = 14              ; bytes for each in elevators
LETTERS       = 6 * ELEVATOR_SIZE ; where the title's letters start there
DYING_KEY     = 45              ; refreshes until a key brings the next man
DYING_TIME    = 150             ; and until he comes by himself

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
        jsr shiftMan
        jsr stirSeed
        jsr soundInit

; Keep the video settings to put back when we quit, then set up the border and,
; for the game over screen, 40-column text with MouseText. No shadowing: we
; draw straight to bank $E1, and it would slow down writes to our own variables,
; which are where hi-res page 1 is.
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
        rep #$20
        .a16

; The title screen: the letters of ELEVATORS on shafts of their own, going up
; and down. They start in a line in the middle, each at a speed and in a
; direction picked at random, which they keep. The speeds are 1/2, 1 and 2
; lines a refresh, and they all turn around LETTER_TRAVEL lines from the middle:
; so when the slowest has been to one end and back, the others have been 2 or 4
; times, and they are all in line in the middle again (every 320 refreshes).
LETTER_COUNT  = 9
LETTER_MIDDLE = 92              ; the line of their tops
LETTER_TRAVEL = 80              ; the beam is at the highest just after they are drawn
LETTER_X      = 12              ; the first shaft (byte), and from one to the next
LETTER_STEP   = 16
LETTER_PERIOD = LETTER_TRAVEL * 4 ; moves from one time in line to the next
LETTER_PAUSE  = 40              ; refreshes they stay in line: a beat

; Each game ends here again. Super Hi-Res memory has to be linear before it is
; drawn on; it is shown later.
title:
        sep #$20
        .a8
        lda NEWVIDEO
        ora #$40
        sta NEWVIDEO
        rep #$20
        .a16
        stz cheat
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
        jsr lineUpLetters
        jsr pickSpeeds
        lda #$0001              ; they are in line now
        sta titleChime
        stz titlePause
        stz stickTimed
        lda #$0001              ; a button has to be let go first
        sta buttonDown
        jsr drawLetters
        jsr waitVBL
        sep #$20
        .a8
        lda NEWVIDEO
        ora #$C0
        sta NEWVIDEO
        rep #$20
        .a16

; Until a key or a joystick button is pressed, move the letters, and stir the
; random seed. L turns on the cheat (the man can't be hit) for one game, S turns
; the sound off or on, Esc quits. Each time the letters are in line there is a
; chime, and they wait for a beat.
waitTitleKey:
        inc seedLow
        dec seedHigh
        lda titlePause
        beq notPausing
        dec titlePause
        bra lettersMoved
notPausing:
        dec titleChime
        bne notInLine
        lda #LETTER_PERIOD + 1  ; (they don't move this time)
        sta titleChime
        lda #LETTER_PAUSE
        sta titlePause
        lda #tuneTitle
        jsr startTune
        bra lettersMoved
notInLine:
        jsr moveLetters
lettersMoved:
        jsr waitVBL
        jsr drawLetters
        jsr updateSound
        jsr checkButton
        bne startGame
        lda KBD
        and #$0080
        beq waitTitleKey
        lda KBD
        and #$007F
        sta KBDSTRB
        jsr checkSoundKey
        beq waitTitleKey
        cmp #KEY_ESC
        bne notEscape
        jmp quit
notEscape:
        cmp #$004C
        bne startGame
        inc cheat
startGame:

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
        lda #LEFT_WALL
        sta manX
        sta lastX
        lda #BOTTOM_FLOOR
        sta manY
        stz hit
        stz dyingTime
        stz manDrawn            ; nothing under him to put back
        stz statusChanged
        lda buildingIndex
        asl a
        tax
        lda manSpeeds,x
        sta manSpeed
        lda elevatorSpeeds,x
        sta liftSpeed
        lda parkTimes,x
        sta parkTime
        lda greenTimes,x
        sta greenTime
        jsr placeElevators
        jsr drawScene

; Once for each refresh of the screen: move the elevators, read the keyboard
; (Esc quits), move the man and see if he is hit. Then draw it all during the
; vertical blank, so that no half-drawn frame shows.
gameLoop:
        inc clock
        jsr moveElevators
        jsr readKeys
        jsr moveMan
        jsr checkHit
showStep:
        jsr waitVBL
        jsr drawScene
        jsr updateSound         ; after drawing, which can't wait
        bra gameLoop

; If the key A is S (or s), turn the sound off or on, and return with Z set.
; If not, A is still the key.
checkSoundKey:
        pha
        and #$00DF
        cmp #KEY_S
        bne notSoundKey
        jsr toggleSound
        pla
        lda #$0000              ; Z set
        rts
notSoundKey:
        pla                     ; Z clear: it is never 0
        rts

; Put the title's letters in line in the middle.
lineUpLetters:
        ldy #LETTERS
lineUpLetter:
        lda #LETTER_MIDDLE * 256
        sta elevators,y
        lda #LETTER_MIDDLE
        sta elevatorDrawn,y
        tya
        clc
        adc #ELEVATOR_SIZE
        tay
        cpy #LETTERS + LETTER_COUNT * ELEVATOR_SIZE
        bne lineUpLetter
        rts

; Pick a speed and a direction for each of the title's letters.
pickSpeeds:
        lda #LETTERS
        sta elevatorIndex
pickSpeed:
        ldx #$0003
        jsr random
        cmp #$0006              ; there are 6: try again
        bcs pickSpeed
        asl a
        tax
        lda letterSpeeds,x
        ldy elevatorIndex
        sta elevatorSpeed,y
        tya
        clc
        adc #ELEVATOR_SIZE
        sta elevatorIndex
        cmp #LETTERS + LETTER_COUNT * ELEVATOR_SIZE
        bne pickSpeed
        rts

; Move the title's letters.
moveLetters:
        ldy #LETTERS
moveLetter:
        lda elevators,y
        clc
        adc elevatorSpeed,y
        sta elevators,y
        cmp #(LETTER_MIDDLE - LETTER_TRAVEL) * 256
        beq turnLetter          ; every speed stops exactly at the ends
        cmp #(LETTER_MIDDLE + LETTER_TRAVEL) * 256
        bne letterMoved
turnLetter:
        lda #$0000
        sec
        sbc elevatorSpeed,y
        sta elevatorSpeed,y
letterMoved:
        tya
        clc
        adc #ELEVATOR_SIZE
        tay
        cmp #LETTERS + LETTER_COUNT * ELEVATOR_SIZE
        bne moveLetter
        rts

; The speeds; negative is up
letterSpeeds:
        .word $0080, $0100, $0200, .loword(-$0080), .loword(-$0100), .loword(-$0200)

; Draw the title's letters: they are elevators too, after the game's.
drawLetters:
        lda #LETTERS
        sta elevatorIndex
        lda #LETTERS + LETTER_COUNT * ELEVATOR_SIZE
        sta elevatorEnd
        jmp drawElevators

; Put the sound and video settings back as they were and quit to ProDOS.
quit:
        jsr soundShutdown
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

; Esc quits, and S turns the sound off or on, at any time. The man runs while the
; right or left arrow key is held down, and stops when it is let go; with both, the
; last one pressed counts. Without them, he runs where the joystick points. He climbs
; by himself. While he is dying, after a while a key or a button brings the next man.
readKeys:
        .a16
        .i16
        stz key
        sep #$20
        .a8
        lda KBD
        bpl noNewKey
        and #$7F
        cmp #KEY_S              ; the sound key doesn't stop him
        beq soundKeyPressed
        cmp #KEY_S + $20
        beq soundKeyPressed
        sta key
        sta heldKey
        bra noNewKey
soundKeyPressed:
        rep #$20
        .a16
        jsr toggleSound
        sep #$20
        .a8
noNewKey:
        lda KBDSTRB             ; bit 7: a key is down. Clears KBD's bit 7 too
        and #$80
        ora key                 ; (even a very short press moves him a little)
        bne keyIsDown
        stz heldKey
keyIsDown:
        rep #$20
        .a16
        stz manMoving
        jsr checkButton
        beq noButton
        lda key
        bne noButton
        lda #KEY_BUTTON
        sta key
noButton:
        lda key
        beq noKeyPressed
        cmp #KEY_ESC
        beq escapePressed
        lda dyingTime
        cmp #DYING_KEY
        bcc noKeyPressed
        pla                     ; the return address: we don't go back
        jmp nextMan
noKeyPressed:
        lda manDir
        cmp #$0004
        beq readKeysDone
        lda heldKey
        cmp #KEY_LEFT
        bne notLeft
        lda #$0002
        bra keyMoves
notLeft:
        cmp #KEY_RIGHT
        beq goRight
        lda stickFound          ; no arrow key: the joystick
        beq readKeysDone
        lda stickTaps
        cmp #$0001
        beq readKeysDone        ; in the middle
        bcs goRight
        lda #$0002
        bra keyMoves
goRight:
        lda #$0000
keyMoves:
        sta manDir
        inc manMoving
readKeysDone:
        rts
escapePressed:
        pla                     ; readKeys' return address: we don't go back
        jmp quit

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
        stz won
        lda #tuneGameOver
        jsr startTune

; The end of the game, won or not: a new high score? Then the end screen.
endGame:
        lda scoreTens
        cmp highTens
        bmi gameOver
        bne newHighScore
        lda scoreOnes
        cmp highOnes
        bmi gameOver
newHighScore:
        lda won
        bne keepTune            ; winning has its own tune
        lda #tuneHighScore
        jsr startTune
keepTune:
        lda scoreOnes
        sta highOnes
        lda scoreTens
        sta highTens
gameOver:
        jsr showGameOver
        jmp title
continueGame:
        jmp showStep

; Text screen: GAME OVER, or YOU WON, with the high score and this game's score;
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
        lda won
        bne wonLine
        lda gameOverLine6,x
        bra endLine
wonLine:
        lda youWonLine,x
endLine:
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

; He may still be running with an arrow key down, and it repeats: wait until it is
; let go, or the screen would be gone at once.
gameOverHeld:
        jsr waitVBL
        jsr updateSound
        jsr checkButton
        bne gameOverButton
        sep #$20
        .a8
        lda KBDSTRB             ; bit 7: a key is down. Clears KBD's bit 7 too
        rep #$20
        .a16
        and #$0080
        bne gameOverHeld
gameOverKey:
        jsr waitVBL
        jsr updateSound
        jsr checkButton
        bne gameOverButton
        lda KBD
        and #$0080
        beq gameOverKey
        lda KBD
        and #$007F
        jsr checkSoundKey
        bne notGameOverSound
        sta KBDSTRB
        bra gameOverKey
notGameOverSound:
        cmp #KEY_ESC
        beq gameOverEscape
        sta KBDSTRB
gameOverButton:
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

; Move the man: dying, climbing, running left or right.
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
        SOUND SOUND_HIT, HIT_FREQ
dyingStep:
        lda dyingTime
        cmp #DYING_TIME
        beq manGone
        rts
manGone:
        pla                     ; moveMan's return address: we don't go back
        jmp nextMan
notDying2:
        lda manDir
        cmp #$0004
        bne notClimbing
        jmp climbing
notClimbing:
        lda manMoving
        bne isRunning
        rts
isRunning:
        lda manX
        sta stepFrom
        lda manDir
        beq runningRight

        lda manX
        sec
        sbc manSpeed
        sta manX
        cmp #LEFT_WALL + 1
        bcs ranLeft
        lda #LEFT_WALL
        sta manX
ranLeft:
        jsr footstep
        lda manX
        cmp #LEFT_WALL
        bne moveManDone
        lda manY                ; ladders on this side: floors 2 and 4
        cmp #BOTTOM_FLOOR - FLOOR
        beq leftLadder
        cmp #BOTTOM_FLOOR - 3 * FLOOR
        beq leftLadder
        rts
leftLadder:
        jmp startClimbing

runningRight:
        lda manX
        clc
        adc manSpeed
        sta manX
        cmp #RIGHT_WALL
        bcc ranRight
        lda #RIGHT_WALL
        sta manX
ranRight:
        jsr footstep
        lda manX
        cmp #RIGHT_WALL
        bne moveManDone
        lda manY
        cmp #TOP_FLOOR
        bne buildingDoneNear
        jmp buildingDone
buildingDoneNear:
        cmp #BOTTOM_FLOOR       ; and on this side: 1 and 3
        beq startClimbing
        cmp #BOTTOM_FLOOR - 2 * FLOOR
        bne moveManDone
startClimbing:
        sec
        sbc #FLOOR
        sta climbTo
        lda manDir
        sta lastDir
        lda #$0004
        sta manDir
moveManDone:
        rts

climbing:
        lda manY
        sta stepFrom
        sec
        sbc manSpeed
        sta manY
        cmp climbTo
        beq climbed
        bcc climbed
        eor stepFrom            ; a tick for each rung (8 lines), going up
        and #$0800
        beq climbQuiet
        lda manY
        and #$1800
        xba
        lsr a
        lsr a
        tax
        lda rungFreqs,x
        sta soundWanted + SOUND_RUNG * 2
climbQuiet:
        rts
climbed:
        lda climbTo             ; he may have gone a little past it
        sta manY
        lda lastDir
        sta manDir
        lda manX
        sta lastX
        jsr addFloor
        inc statusChanged
        lda #tuneFloor
        jmp startTune

; A footstep each time he gets to his other frame, which is every 8 pixels; the two
; sound a little different. manX = where he is now, stepFrom = where he was.
footstep:
        lda manX
        eor stepFrom
        and #$0800
        beq footstepDone
        lda manX
        and #$0800
        beq otherFoot
        SOUND SOUND_STEP, STEP_FREQ
        rts
otherFoot:
        SOUND SOUND_STEP, STEP_FREQ * 5 / 4
footstepDone:
        rts
stepFrom:
        .word $0000

; The ladder's ticks, by how far he still has to go: 0 to 3 times 8 lines
rungFreqs:
        .word RUNG_FREQ * 3 / 2, RUNG_FREQ * 5 / 4, RUNG_FREQ * 9 / 8, RUNG_FREQ

; Out the top right: the next building is faster. After 8, he has won.
buildingDone:
        pla
        inc buildingIndex
        lda buildingIndex
        cmp #$0008
        beq allBuildingsDone
        jsr addFloor
        inc building
        lda #tuneBuilding
        jsr startTune
        jmp nextBuilding
allBuildingsDone:
        lda #$0001
        sta won
        lda #tuneWin
        jsr startTune
        jmp endGame

; Put each elevator on a floor picked at random, parked, going up or down.
placeElevators:
        stz elevatorIndex
placeElevator:
        ldx #$0003
        jsr random
        cmp #$0005              ; there are 5: try again
        bcs placeElevator
        inc a                   ; TOP_FLOOR is 1 * FLOOR
        xba
        asl a
        asl a
        asl a
        asl a
        asl a
        ldy elevatorIndex
        sta elevators,y
        ldx #$0001
        jsr random
        tax
        lda liftSpeed
        cpx #$0000
        beq placeDown
        eor #$FFFF
        inc a
placeDown:
        ldy elevatorIndex
        sta elevatorSpeed,y
        jsr parkElevator
        lda elevatorIndex
        clc
        adc #ELEVATOR_SIZE
        sta elevatorIndex
        cmp #LETTERS
        bne placeElevator
        rts

; Park elevator elevatorIndex for a while: parkTime and up to 63 refreshes more. At
; the top and the bottom it turns around now, so that its lamps show where it goes
; next.
parkElevator:
        ldx #$0006
        jsr random
        clc
        adc parkTime
        ldy elevatorIndex
        sta elevatorWait,y
        lda elevators,y
        cmp #TOP_FLOOR
        beq turnElevator
        cmp #BOTTOM_FLOOR
        bne elevatorTurned
        lda elevatorSpeed,y
        bmi elevatorTurned           ; at the bottom, and going up already
        bra reverseElevator
turnElevator:
        lda elevatorSpeed,y
        bpl elevatorTurned
reverseElevator:
        eor #$FFFF
        inc a
        sta elevatorSpeed,y
elevatorTurned:
        rts

; Move the 6 elevators. Each goes up and down its shaft and parks at every floor
; for a random time. Its lamps are red while it is parked and green from greenTime
; refreshes before it goes until it parks again; they are at its top if it goes up
; (next), at its bottom if down.
moveElevators:
        stz elevatorIndex
moveElevator:
        ldy elevatorIndex
        lda elevatorWait,y
        beq elevatorMoving
        dec a
        sta elevatorWait,y
        beq elevatorGoes
        jmp nextElevator

; Time to go: to the next floor.
elevatorGoes:
        lda elevatorSpeed,y
        bmi targetUp
        lda elevators,y
        clc
        adc #FLOOR
        bra targetSet
targetUp:
        lda elevators,y
        sec
        sbc #FLOOR
targetSet:
        sta elevatorTarget,y
        bra nextElevator

elevatorMoving:
        lda elevators,y
        clc
        adc elevatorSpeed,y
        sta elevators,y
        lda elevatorSpeed,y
        bmi movingUp
        lda elevators,y
        cmp elevatorTarget,y
        bcc nextElevator
        bra elevatorArrived
movingUp:
        lda elevatorTarget,y
        cmp elevators,y
        bcc nextElevator
elevatorArrived:
        lda elevatorTarget,y    ; it may have gone a little past it
        sta elevators,y
        jsr parkElevator
        jsr ringBell
nextElevator:
        lda elevatorIndex
        clc
        adc #ELEVATOR_SIZE
        sta elevatorIndex
        cmp #LETTERS
        beq elevatorsMoved
        jmp moveElevator
elevatorsMoved:
        rts

; Elevator elevatorIndex stops at a floor: a bell, but only if it is the one the man
; has to pass next (bells for more of them are too many to tell apart).
ringBell:
        jsr findNext
        cpy elevatorIndex
        bne noBell
        SOUND SOUND_DING, DING_FREQ
noBell:
        rts

; Y = the elevator the man has to pass next: the first in front of him that no part of
; him is past yet: from then on he has made it, and the next one matters. At the end of a floor there is none, so the one
; nearest to him, as he has to turn around.
findNext:
        lda manX
        xba
        and #$00FF
        sta findX
        lda manDir
        cmp #$0004
        bne findDir
        lda lastDir             ; climbing
findDir:
        cmp #$0000
        bne findLeft
        ldy #$0000
findRight:
        lda elevatorX,y         ; bytes: 2 pixels
        asl a
        cmp findX
        bcs nextFound
        cpy #LETTERS - ELEVATOR_SIZE
        beq nextFound
        tya
        clc
        adc #ELEVATOR_SIZE
        tay
        bra findRight
findLeft:
        ldy #LETTERS - ELEVATOR_SIZE
findLeftNext:
        lda elevatorX,y
        asl a
        cmp findX
        bcc nextFound
        beq nextFound
        cpy #$0000
        beq nextFound
        tya
        sec
        sbc #ELEVATOR_SIZE
        tay
        bra findLeftNext
nextFound:
        rts
findX:
        .word $0000

; hit = not 0 if an elevator, moving or not, is on the man.
checkHit:
        ldy #$0000
checkElevator:
        lda elevatorX,y         ; bytes: 2 pixels
        asl a
        sta hitTemp
        lda manX
        xba
        and #$00FF
        sec
        sbc hitTemp
        clc
        adc #HIT_X - 1
        cmp #HIT_X * 2 - 1
        bcs notHit
        lda elevators,y
        xba
        and #$00FF
        sta hitTemp
        lda manY
        xba
        and #$00FF
        sec
        sbc hitTemp
        clc
        adc #HIT_Y - 1
        cmp #HIT_Y * 2 - 1
        bcs notHit
        lda #$0001
        sta hit
notHit:
        tya
        clc
        adc #ELEVATOR_SIZE
        tay
        cmp #LETTERS
        bne checkElevator
        rts
hitTemp:
        .word $0000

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
        sta elevatorTile + 5 * ELEVATOR_SIZE
        clc
        adc #$0002
        sta elevatorTile + 2 * ELEVATOR_SIZE
        adc #$0002
        sta elevatorTile + 3 * ELEVATOR_SIZE
        adc #$0002
        sta elevatorTile + 1 * ELEVATOR_SIZE
        sta elevatorTile + 4 * ELEVATOR_SIZE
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
        jsr decorate
        jsr drawStatus
        rts

; Decorate the building: DECOR_MIN to DECOR_MAX things picked at random, each in a
; place of its own: the first on the roof, the next DECOR_INSIDE inside, and the rest
; anywhere. Pictures and tables with a vase go on the floors, between the
; shafts (never in one: the elevators would wipe them) and away from the ladders;
; aerials and chimneys go on the roof. They cost no time later: the man puts back
; whatever was behind him anyway.
DECOR_MIN    = 3
DECOR_MAX    = 10
DECOR_INSIDE = 2                ; at least; and at least 1 on the roof,
DECOR_ROOFS  = 4                ; at most
DECOR_TILE   = 11               ; a picture, a vase; from DECOR_ROOF, an aerial, a chimney
DECOR_ROOF   = 2
decorate:
        ldx #$0003
        jsr random
        cmp #DECOR_MAX - DECOR_MIN + 1
        bcs decorate            ; too many: try again
        adc #DECOR_MIN          ; (carry is clear)
        asl a
        sta decorEnd
        stz decorIndex
        stz decorRoofs
decorNext:
        ldx #$0002
        jsr random
        ldy decorIndex
        beq decorOnRoof
        cpy #(1 + DECOR_INSIDE) * 2
        bcc decorInside
        ldy decorRoofs
        cpy #DECOR_ROOFS
        bcc decorPicked
decorInside:
        and #DECOR_ROOF - 1     ; a picture or a vase
        bra decorPicked
decorOnRoof:
        ora #DECOR_ROOF         ; an aerial or a chimney
decorPicked:
        sta decorKind
        cmp #DECOR_ROOF
        bcs decorRoof
decorColumn:                    ; columns 2 to 14, the even ones
        ldx #$0003
        jsr random
        cmp #$0007
        bcs decorColumn
        inc a
        asl a
        sta decorX
decorRow:                       ; the floors: rows 2 to 10, the even ones
        ldx #$0003
        jsr random
        cmp #$0005
        bcs decorRow
        inc a
        asl a
        sta decorY
        bra decorPlace
decorRoof:                      ; columns 0 to 16 of the row above the building
        ldx #$0005
        jsr random
        cmp #$0011
        bcs decorRoof
        sta decorX
        stz decorY
decorPlace:
        lda decorY              ; is there something already?
        xba
        ora decorX
        ldx decorIndex
        sta decorPlaces,x
        ldx #$0000
decorTaken:
        cpx decorIndex
        beq decorFree
        cmp decorPlaces,x
        beq decorNext
        inx
        inx
        bra decorTaken
decorFree:
        lda decorY
        bne decorDraw
        inc decorRoofs
decorDraw:
        lda decorKind
        clc
        adc #DECOR_TILE
        ldx decorX
        ldy decorY
        jsr drawTile
        inc decorIndex
        inc decorIndex
        lda decorIndex
        cmp decorEnd
        beq decorated
        jmp decorNext
decorated:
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
youWonLine:
        TEXTLINE "              [You Won!!]               "
gameOverLine7:
        TEXTLINE "               ~~~~~~~~~                "

; Game variables
elevatorIndex:
        .word $0000

; Not 0: the game ended by finishing the last building
won:
        .word $0000

; Counts refreshes, for the elevators' two frames
clock:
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

; 6 elevators, and the title screen's letters after them, which only use the
; first 5 words
.macro ELEVATOR xbyte, line, tile
        .word line * 256        ; Y (the top)
        .word xbyte             ; X, in bytes (2 pixels)
        .word $0000             ; the speed when it moves: negative is up
        .word tile              ; the first of 2, or a letter
        .word line              ; the line it was last drawn at
        .word $0000             ; refreshes until it goes, 0 while it moves
        .word $0000             ; the Y it is going to
.endmacro
elevators:
elevatorX      = elevators + 2
elevatorSpeed  = elevators + 4
elevatorTile   = elevators + 6
elevatorDrawn  = elevators + 8
elevatorWait   = elevators + 10
elevatorTarget = elevators + 12
        ELEVATOR $18, 32, 0     ; drawBuilding sets the tiles, and
        ELEVATOR $28, 32, 0     ; placeElevators where they are
        ELEVATOR $38, 32, 0
        ELEVATOR $48, 32, 0
        ELEVATOR $58, 32, 0
        ELEVATOR $68, 32, 0

.macro LETTER number, tile
        ELEVATOR LETTER_X + number * LETTER_STEP, LETTER_MIDDLE, tile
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

; The man: his top left, fixed point
manX:
        .word $0000
manY:
        .word $0000

; 0 running right, 2 running left, 4 climbing (also the first of his 2 tiles)
manDir:
        .word $0000

; His direction before climbing, and where the next man starts
lastDir:
        .word $0000
lastX:
        .word $0000

; Not 0: an arrow key is down, so he runs
manMoving:
        .word $0000

; The last key pressed, while a key is down, or 0
heldKey:
        .word $0000

; The Y he is climbing to
climbTo:
        .word $0000

; How hard each building is. The man's speed, and the elevators':
manSpeeds:
        .word $0140, $0148, $0150, $0160, $0170, $0180, $0190, $01A0
elevatorSpeeds:
        .word $0100, $0120, $0140, $0160, $0180, $01A0, $01C0, $0200
; The least time an elevator is parked, and how long before it goes its lamp
; turns green (refreshes). To be fair, that and the time it takes to get to him
; from the next floor have to be more than he needs to run past.
parkTimes:
        .word 70, 64, 58, 52, 46, 40, 34, 28
greenTimes:
        .word 40, 37, 34, 31, 28, 25, 22, 20

; This building's
manSpeed:
        .word $0000
liftSpeed:
        .word $0000
parkTime:
        .word $0000
greenTime:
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

; Refreshes since he was hit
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

        lda manX
        xba
        and #$00FF
        lsr a                   ; 2 pixels a byte
        sta drawX
        lda manY
        xba
        and #$00FF
        jsr lineOffset
        clc
        adc drawX
        sta manAddr
        tax
        jsr saveBack
        lda #$0001
        sta manDrawn
        ldx manAddr
        lda dyingTime
        bne drawDeadMan
        lda manDir
        cmp #$0004
        beq drawClimbing
        lda manX                ; running: a new frame every 8 pixels
        and #$0800
        beq drawRunning
        lda #$0001
drawRunning:
        ora manDir
        jsr tileAddress
        tay
        lda manX
        and #$0100
        beq drawEven
        tya                     ; on an odd pixel: the shifted copy
        clc
        adc #.loword(manShifted - tiles)
        bra drawTheMan
drawEven:
        tya
        bra drawTheMan
drawClimbing:
        lda manY                ; and every 8 lines
        and #$0800
        beq drawRung
        lda #$0001
drawRung:
        ora #$0004
        jsr tileAddress
drawTheMan:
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

; Read the joystick and draw the elevators. Its position is how long its timer runs,
; and drawing an elevator takes about the same time on any IIGS, as most of it is
; writing to the slow video memory. So there is no waiting: startStick starts the
; timer, and it is looked at after STICK_TAP_1 and STICK_TAP_2 elevators. stickTaps
; = how many times it was still running: 0 left, 1 middle, 2 right.
STICK_TAP_1 = 1
STICK_TAP_2 = 3
drawElevators:
        jsr startStick

; Draw the elevators from elevatorIndex up to elevatorEnd where they are now,
; and the lines of shaft they have left.
drawElevator:
        ldy elevatorIndex
        lda elevators,y
        xba
        and #$00FF
        sta drawLine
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
        lda drawLine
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
        lda drawLine
        sta elevatorDrawn,y
        jsr lineOffset
        clc
        adc elevatorX,y
        tax
        cpy #LETTERS
        bcs drawLetter
        lda greenTime
        cmp elevatorWait,y
        bcc drawParked
        lda clock               ; green: he fidgets
        lsr a
        lsr a
        lsr a
        and #$0001
        clc
        adc elevatorTile,y
        jsr tileAddress
        jsr drawBlock
        lda #$00AA              ; color 10, green
        bra drawLamp
drawParked:
        lda elevatorTile,y
        jsr tileAddress
        jsr drawBlock
        lda #$0077              ; color 7, red

; The lamps: 2 x 2 pixels, a byte on 2 lines, in both top corners if it goes up, or
; both bottom corners
drawLamp:
        pha
        ldy elevatorIndex
        lda elevatorSpeed,y
        bmi lampsAtTop
        txa
        clc
        adc #14 * 160
        tax
lampsAtTop:
        pla
        sep #$20
        .a8
        sta SHR_BANK + SHR_PIXELS,x
        sta SHR_BANK + SHR_PIXELS + 7,x
        sta SHR_BANK + SHR_PIXELS + 160,x
        sta SHR_BANK + SHR_PIXELS + 160 + 7,x
        rep #$20
        .a16
        bra elevatorDone
drawLetter:
        lda elevatorTile,y
        jsr tileAddress
        jsr drawBlock
elevatorDone:
        lda elevatorIndex
        clc
        adc #ELEVATOR_SIZE
        sta elevatorIndex
        inc stickDrawn
        lda stickDrawn
        cmp #STICK_TAP_1
        beq tapStick
        cmp #STICK_TAP_2
        bne stickTapped
tapStick:
        sep #$20
        .a8
        lda STICKX
        bpl stickRanOut
        inc stickTaps
stickRanOut:
        rep #$20
        .a16
stickTapped:
        lda elevatorIndex
        cmp elevatorEnd
        beq elevatorsDrawn
        jmp drawElevator
elevatorsDrawn:
        rts

; Start the joystick's timer. Without a joystick it never runs out: so if it is still
; running since the last time, there is none. (stickTimed: there was a last time.)
startStick:
        stz stickDrawn
        stz stickTaps
        stz stickFound
        sep #$20
        .a8
        lda STICKX
        bmi noStick
        lda stickTimed
        sta stickFound
noStick:
        lda PTRIG
        lda #$01
        sta stickTimed
        rep #$20
        .a16
        rts

; Z clear if a button of the joystick has just been pressed. To be called once a
; refresh. Without a joystick there are no buttons (Command and Option are the same
; switches).
checkButton:
        ldx buttonDown
        stz buttonDown
        sep #$20
        .a8
        lda BUTTON0
        ora BUTTON1
        bpl buttonIsUp
        inc buttonDown
buttonIsUp:
        rep #$20
        .a16
        lda #$0000
        cpx #$0000
        bne buttonChecked       ; it was down already
        lda buttonDown
        and stickFound
buttonChecked:
        cmp #$0000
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

; Draw the knocked-out man onto what saveBack just saved. The stars take about 5
; refreshes for each of the frames, so they go around his head in about a second.
drawDead:
        lda dyingTime
        asl a
        clc
        adc dyingTime
        lsr a
        lsr a
        lsr a
        lsr a
        and #STAR_FRAMES - 1
        xba                     ; 256 bytes each
        clc
        adc #deadMan
        phd
        tcd
        SCREENBANK
        .repeat 16, row
        .repeat 4, col
        lda f:spriteBack + row * 8 + col * 2
        and z:row * 8 + col * 2
        ora z:128 + row * 8 + col * 2
        sta a:SHR_PIXELS + row * 160 + col * 2,x
        .endrepeat
        .endrepeat
        plb
        pld
        rts

; Get the knocked-out man ready to draw. He and his stars have colors, so he can't
; just be ANDed on like the running man: in his tiles, color 1 (the background's
; gray) is the part to see through. For each frame, deadMan has a mask of 128 bytes,
; $F there and 0 on him, and then an image, the opposite: 0 there and his own
; colors on him.
DEAD_TILES  = tiles + 79 * 128
STAR_FRAMES = 4                 ; a power of 2
makeDeadMan:
        ldx #$0000              ; in the tiles
        ldy #$0000              ; in deadMan
        sep #$20                ; a byte, 2 pixels, at a time
        .a8
deadPixels:
        lda #$00
        sta deadMan,y
        lda DEAD_TILES,x
        and #$F0
        cmp #$10
        bne deadRight
        lda #$F0
        sta deadMan,y
deadRight:
        lda DEAD_TILES,x
        and #$0F
        cmp #$01
        bne deadPixelsDone
        lda #$0F
        ora deadMan,y
        sta deadMan,y
deadPixelsDone:
        lda deadMan,y
        eor #$FF
        and DEAD_TILES,x
        sta deadMan + 128,y
        inx
        iny
        tya
        and #$7F
        bne deadPixels
        rep #$20                ; the next frame: skip the image
        .a16
        tya
        clc
        adc #$0080
        tay
        sep #$20
        .a8
        cpx #STAR_FRAMES * 128
        bne deadPixels
        rep #$20
        .a16
        rts

; Make the running man's tiles (0 to 3) again a pixel to the right, for when he is
; on an odd one. The last column of those tiles has to be empty.
shiftMan:
        ldx #$0000
        sep #$20                ; a byte, 2 pixels, at a time
        .a8
shiftPixels:
        txa
        and #$07
        bne shiftSame
        lda #$FF                ; a new line: nothing comes in from the left
        sta shiftLast
shiftSame:
        lda tiles,x
        lsr a
        lsr a
        lsr a
        lsr a
        sta manShifted,x
        lda shiftLast
        asl a
        asl a
        asl a
        asl a
        ora manShifted,x
        sta manShifted,x
        lda tiles,x
        sta shiftLast
        inx
        cpx #4 * 128
        bne shiftPixels
        rep #$20
        .a16
        rts
shiftLast:
        .byte $00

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
drawLine:
        .word $0000

.segment "BSS"        ; not in the file, and not cleared

; The title screen: moves until the letters are in line, and refreshes until they
; go on when they are
titleChime:
        .res 2
titlePause:
        .res 2

; The joystick: not 0 if there is one, its timer has been started before, elevators
; drawn since it was, and 0 left, 1 middle, 2 right
stickFound:
        .res 2
stickTimed:
        .res 2
stickDrawn:
        .res 2
stickTaps:
        .res 2

; Not 0: one of its buttons was down at the last refresh
buttonDown:
        .res 2

; Decorations: how many are on the roof, the next one's index (2 bytes each) and
; where to stop, which it is (0-3), its column and row, and those of all of them (row * 256 + column)
decorRoofs:
        .res 2
decorIndex:
        .res 2
decorEnd:
        .res 2
decorKind:
        .res 2
decorX:
        .res 2
decorY:
        .res 2
decorPlaces:
        .res DECOR_MAX * 2

; Where drawElevators stops
elevatorEnd:
        .res 2

; What is under the man: 16 lines of 8 bytes
spriteBack:
        .res 128

; And where it was: an offset on the screen
manAddr:
        .res 2

; The running man on odd pixels, from shiftMan
manShifted:
        .res 4 * 128

; The knocked-out man, from makeDeadMan: for each frame a mask and an image
deadMan:
        .res STAR_FRAMES * 256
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
