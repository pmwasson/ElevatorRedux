; Apple IIGS: the hardware, ROM and ProDOS 8 calls that Elevators uses.

; ---------------------------------------------------------------------------
; Soft switches, in bank $E1 (long addresses, so they work in any data bank).
; A byte each: use an 8-bit accumulator, or the next one is touched too.
; ---------------------------------------------------------------------------
KBD         = $E1C000   ; the last key, bit 7 set until KBDSTRB
CLR80VID    = $E1C00C   ; 40-column text
SET80VID    = $E1C00D   ; 80-column text
CLRALTCHAR  = $E1C00E   ; the normal character set
SETALTCHAR  = $E1C00F   ; the alternate character set: MouseText
KBDSTRB     = $E1C010   ; clears the key's bit 7. Read, bit 7: a key is down
KEY_LEFT    = $08
KEY_RIGHT   = $15
KEY_ESC     = $1B
KEY_S       = $53
KEY_BUTTON  = $20       ; a joystick button is like the space bar
RDVBLBAR    = $E1C019   ; bit 7: in the vertical blank
RDALTCHAR   = $E1C01E   ; bit 7: the alternate character set is on
RD80VID     = $E1C01F   ; bit 7: 80-column text is on
TBCOLOR     = $E1C022   ; text color (high nibble) and background (low)
NEWVIDEO    = $E1C029   ; bit 7: Super Hi-Res on, bit 6: linear
VERTCNT     = $E1C02E   ; where the beam is: the line,
HORIZCNT    = $E1C02F   ; and across it
CLOCKCTL    = $E1C034   ; low nibble: the border color
SHADOW      = $E1C035   ; what not to shadow, a bit each
SPEED       = $E1C036   ; bit 7: 2.8 MHz, bits 0-3: slow down while a disk motor is on
SHADOW_NONE = $1E       ; no hi-res or Super Hi-Res page (text still is)

; The joystick: reading PTRIG starts its timers. STICKX's bit 7 is set until the
; horizontal one runs out: at once at the left, after about 2.8 ms at the right
BUTTON0     = $E1C061   ; bit 7: pressed (also Command)
BUTTON1     = $E1C062   ; (also Option)
STICKX      = $E1C064
PTRIG       = $E1C070

; The Ensoniq sound chip (DOC): SOUNDCTL picks its registers or its 64K of RAM
SOUNDCTL    = $E1C03C   ; bit 7: busy, 6: RAM, 5: auto-increment, 0-3: volume (a real
                        ; IIGS reads those as 1s, whatever the volume is)
CONTROL_VOLUME = $E100CA ; the volume in the Control Panel (low 4 bits)
SOUNDDATA   = $E1C03D   ; (read it twice: the first is stale)
SOUNDADRL   = $E1C03E   ; the register, or the address in RAM
SOUNDADRH   = $E1C03F
GLU_RAM     = $40
GLU_AUTOINC = $20
DOC_FREQ_LO = $00       ; the registers: + the oscillator's number
DOC_FREQ_HI = $20
DOC_VOLUME  = $40
DOC_POINTER = $80       ; the page of its samples in RAM
DOC_CONTROL = $A0
DOC_SIZE_RES = $C0
DOC_OSC_IRQ = $E0       ; bit 7 clear: an interrupt was waiting (reading clears it)
DOC_OSC_ENABLE_REG = $E1 ; (oscillators - 1) * 2
DOC_HALT    = $01       ; in DOC_CONTROL
DOC_ONE_SHOT = $02      ; play once, then halt

; Text page 1, in bank $E0 (the screen itself, not its shadow in bank 0)
TEXTPAGE    = $E00400
; TEXT_ROW0 to TEXT_ROW23: where each line of the screen starts
.repeat 24, row
    .ident(.sprintf("TEXT_ROW%d", row)) = TEXTPAGE + (row & 7) * $80 + (row >> 3) * 40
.endrepeat

; Super Hi-Res, in bank $E1
SHR_BANK    = $E10000
SHR_PIXELS  = $2000     ; 200 lines of 160 bytes
SHR_SCB     = $9D00     ; a byte for each line: mode and palette
SHR_PALETTE = $9E00     ; 16 palettes of 16 colors, $0RGB

; ---------------------------------------------------------------------------
; ROM routines and ProDOS 8 (emulation mode only)
; ---------------------------------------------------------------------------
IDROUTINE   = $FE1F     ; called with carry set: a IIGS clears it
HOME        = $FC58     ; clear the text screen
COUT        = $FDED     ; print A (bit 7 set)

MLI         = $BF00     ; jsr MLI / .byte call / .addr parameters
MLI_QUIT    = $65
MLI_TIME    = $82       ; GET_TIME: no parameters
PRODOS_TIME = $BF92     ; the time then: minute, hour

; ---------------------------------------------------------------------------
; TEXTLINE "...": a 40-column line of the text screen, in the alternate
; character set: normal characters, and these for MouseText:
;   [  $5A, a line at the right of the cell (a box's left side)
;   ]  $5F, a line at the left of the cell (a box's right side)
;   ~  $4C, a line at the top of the cell (a box's bottom)
;   =  $53, a line across the middle
;   #  $5C, lines at the top and the bottom
; ---------------------------------------------------------------------------
.macro TEXTLINE text
    .if .strlen(text) <> 40
        .error "TEXTLINE: not 40 characters"
    .endif
    .repeat 40, i
        .if .strat(text, i) = '['
            .byte $5A
        .elseif .strat(text, i) = ']'
            .byte $5F
        .elseif .strat(text, i) = '~'
            .byte $4C
        .elseif .strat(text, i) = '='
            .byte $53
        .elseif .strat(text, i) = '#'
            .byte $5C
        .else
            .byte .strat(text, i) | $80
        .endif
    .endrepeat
.endmacro
