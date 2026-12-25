; Elevators' sound: the Ensoniq, driven directly, without interrupts. Mono.
;
; The game only notes what it wants to hear (the SOUND macro, startTune); then,
; once for each refresh, after drawing, updateSound starts it. Each sound has
; an oscillator of its own and plays to its end by itself.
;
; All the routines: native mode, 16-bit registers, data bank 0. The registers of
; the sound chip are always accessed 8 bits wide.

        .p816
        .include "iigs.inc"
        .include "sounds.inc"   ; build/, from sfxgen.py

        .export soundInit, soundShutdown, updateSound, startTune, toggleSound
        .export soundWanted, tuneNext
        .export tuneFloor, tuneBuilding, tuneGameOver, tuneHighScore, tuneWin

.segment "BSS"

; For each sound: the frequency to play it at, or 0
soundWanted:
        .res SOUND_COUNT * 2

; The tune's next note, or 0, and refreshes until then
tuneNext:
        .res 2
tuneWait:
        .res 2

; Not 0: silent (S)
soundOff:
        .res 2

; SOUNDCTL for the chip's registers, with the user's volume
glueRegs:
        .res 2

; The chip's oscillator count when we started
savedEnable:
        .res 2
sampleCount:
        .res 2

.segment "CODE"
        .a16
        .i16

; The tunes: the frequency of each note, and refreshes until the next. 0 ends.
.macro NOTE num, den, time
        .word CHIME_FREQ * num / den, time
.endmacro
tuneFloor:                      ; G C
        NOTE 3, 2, 5
        NOTE 2, 1, 5
        .word 0
tuneBuilding:                   ; C E G C E
        NOTE 1, 1, 6
        NOTE 5, 4, 6
        NOTE 3, 2, 6
        NOTE 2, 1, 6
        NOTE 5, 2, 6
        .word 0
tuneGameOver:                   ; C A F C, going down
        NOTE 2, 1, 11
        NOTE 5, 3, 11
        NOTE 4, 3, 11
        NOTE 1, 1, 11
        .word 0
tuneHighScore:                  ; C E G C, G C
        NOTE 1, 1, 7
        NOTE 5, 4, 7
        NOTE 3, 2, 7
        NOTE 2, 1, 14
        NOTE 3, 2, 7
        NOTE 2, 1, 14
        .word 0
tuneWin:                        ; C E G C E G, up two octaves
        NOTE 1, 1, 7
        NOTE 5, 4, 7
        NOTE 3, 2, 7
        NOTE 2, 1, 7
        NOTE 5, 2, 7
        NOTE 3, 1, 30
        .word 0

; Keep the user's volume, halt the oscillators, and copy the samples to sound
; RAM. The oscillators then keep their volume, table and size.
soundInit:
        lda CONTROL_VOLUME      ; (not from SOUNDCTL: that always reads as the loudest)
        and #$000F
        sta glueRegs
        php
        sei
        ldy #DOC_OSC_ENABLE_REG
        jsr docRead
        sta savedEnable
        lda #DOC_OSC_ENABLE
        jsr setOscillators
        plp

        jsr soundBusy
        sep #$20
        .a8
        lda glueRegs
        ora #GLU_RAM | GLU_AUTOINC
        sta SOUNDCTL
        lda #$00
        sta SOUNDADRL
        sta SOUNDADRH
        ldx #$0000
copySample:
        lda SOUNDCTL
        bmi copySample
        lda samples,x
        sta SOUNDDATA
        inx
        cpx #SOUND_BYTES
        bne copySample
        rep #$20
        .a16

        stz tuneNext
        stz soundOff
        ldx #$0000
setSound:
        phx
        txa
        asl a
        tax
        stz soundWanted,x
        plx
        txa
        clc
        adc #DOC_VOLUME
        tay
        lda #$00FF
        jsr docWrite
        txa
        clc
        adc #DOC_POINTER
        tay
        lda soundPages,x
        jsr docWrite
        txa
        clc
        adc #DOC_SIZE_RES
        tay
        lda soundSizes,x
        jsr docWrite
        inx
        cpx #SOUND_COUNT
        bne setSound
        rts

; A byte for each (docWrite only uses the low byte)
soundPages:
        .byte SOUND_PAGES
soundSizes:
        .byte SOUND_SIZES
        .byte 0

; Silence, and the oscillator count as it was.
soundShutdown:
        php
        sei
        lda savedEnable
        jsr setOscillators
        plp
        rts

; Enable as many oscillators as A says (for DOC_OSC_ENABLE_REG), with interrupts off. All
; 32 are halted, before and after, and no interrupt is left waiting: an oscillator that
; isn't enabled loses its registers after a second or so, and they come back as $FF, which
; asks for an interrupt. ProDOS would stop with "Unclaimed Sound Interrupt" after we quit.
setOscillators:
        pha
        jsr haltEvery
        pla
        ldy #DOC_OSC_ENABLE_REG
        jsr docWrite
        jsr haltEvery
        ldx #64                 ; more than there can be
        ldy #DOC_OSC_IRQ
clearInterrupt:
        jsr docRead
        and #$0080
        bne noInterrupt
        dex
        bne clearInterrupt
noInterrupt:
        rts

; Halt all 32 oscillators, enabled or not, with their interrupts off.
haltEvery:
        ldy #DOC_CONTROL + 31
        bra haltNext

; Halt the ones we use.
haltAll:
        ldy #DOC_CONTROL + DOC_OSCILLATORS - 1
haltNext:
        lda #DOC_HALT
        jsr docWrite
        dey
        cpy #DOC_CONTROL - 1
        bne haltNext
        rts

; S: sound off, or on again.
toggleSound:
        lda soundOff
        eor #$0001
        sta soundOff
        beq soundToggled
        jmp haltAll
soundToggled:
        rts

; Play the tune at A, instead of one that is still playing.
startTune:
        sta tuneNext
        stz tuneWait
        rts

; Once for each refresh: the tune's next note when it is time, then start what is
; wanted.
updateSound:
        ldx tuneNext
        beq tuneDone
        lda tuneWait
        beq playNote
        dec tuneWait
        bne tuneDone
playNote:
        lda a:0,x
        beq tuneEnd
        sta soundWanted + SOUND_CHIME * 2
        lda a:2,x
        sta tuneWait
        inx
        inx
        inx
        inx
        stx tuneNext
        bra tuneDone
tuneEnd:
        stz tuneNext
tuneDone:
        ldx #$0000
startSound:
        txa
        asl a
        tay
        lda soundWanted,y
        beq nextSound
        pha
        lda #$0000
        sta soundWanted,y
        lda soundOff
        beq soundIsOn
        pla
        bra nextSound
soundIsOn:
        txa
        clc
        adc #DOC_CONTROL
        tay
        lda #DOC_HALT           ; so that it starts at its beginning
        jsr docWrite
        txa
        clc
        adc #DOC_FREQ_LO
        tay
        lda 1,s
        jsr docWrite
        txa
        clc
        adc #DOC_FREQ_HI
        tay
        pla
        xba
        jsr docWrite
        txa
        clc
        adc #DOC_CONTROL
        tay
        lda #DOC_ONE_SHOT
        jsr docWrite
nextSound:
        inx
        cpx #SOUND_COUNT
        bne startSound
        rts

; Wait until the chip can be used. Keeps everything but A.
soundBusy:
        sep #$20
        .a8
soundIsBusy:
        lda SOUNDCTL
        bmi soundIsBusy
        rep #$20
        .a16
        rts

; Write the low byte of A to register Y of the chip. Keeps X and Y.
docWrite:
        pha
        jsr soundBusy
        sep #$20
        .a8
        lda glueRegs
        sta SOUNDCTL
        tya
        sta SOUNDADRL
        lda 1,s
        sta SOUNDDATA
        rep #$20
        .a16
        pla
        rts

; A = register Y of the chip. Keeps X and Y.
docRead:
        jsr soundBusy
        sep #$20
        .a8
        lda glueRegs
        sta SOUNDCTL
        tya
        sta SOUNDADRL
        lda SOUNDDATA           ; the first read is stale
        lda SOUNDDATA
        rep #$20
        .a16
        and #$00FF
        rts

samples:
        .incbin "sounds.bin"
