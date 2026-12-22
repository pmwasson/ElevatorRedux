; Apple IIGS: the hardware, toolbox and ProDOS 16 calls that Elevators uses.

; ---------------------------------------------------------------------------
; Soft switches, in bank $E1 (long addresses, so they work in any data bank)
; ---------------------------------------------------------------------------
KBD         = $E1C000   ; the last key, bit 7 set until KBDSTRB
CLR80VID    = $E1C00C   ; 40-column text
SET80VID    = $E1C00D   ; 80-column text
SETALTCHAR  = $E1C00F   ; the alternate character set: MouseText
KBDSTRB     = $E1C010   ; clears the key's bit 7
TBCOLOR     = $E1C022   ; text color (high nibble) and background (low)
NEWVIDEO    = $E1C029   ; bit 7: Super Hi-Res on, bit 6: linear
CLOCKCTL    = $E1C034   ; low nibble: the border color
SHADOW      = $E1C035   ; bit 3 set: don't shadow Super Hi-Res

; Text page 1, in bank $E0 (the screen itself, not its shadow in bank 0)
TEXTPAGE    = $E00400
; TEXT_ROW0 to TEXT_ROW23: where each line of the screen starts
.repeat 24, row
    .ident(.sprintf("TEXT_ROW%d", row)) = TEXTPAGE + (row & 7) * $80 + (row >> 3) * 40
.endrepeat

; Super Hi-Res, in bank $E1
SHR_PIXELS  = $2000     ; 200 lines of 160 bytes
SHR_SCB     = $9D00     ; a byte for each line: mode and palette
SHR_PALETTE = $9E00     ; 16 palettes of 16 colors, $0RGB

; ---------------------------------------------------------------------------
; The toolbox: TOOL name (X = the call, then the dispatcher)
; ---------------------------------------------------------------------------
Dispatcher  = $E10000

.macro TOOL call
        ldx #call
        jsl Dispatcher
.endmacro

TLStartUp       = $0201
TLShutDown      = $0301
MMStartUp       = $0202     ; -> memory ID
MMShutDown      = $0302     ; memory ID
NewHandle       = $0902     ; size (long), ID, attributes, address (long) -> handle
MTStartUp       = $0203
MTShutDown      = $0303
ReadMouse       = $1703     ; -> status and mode, Y, X
InitMouse       = $1803     ; slot (0: find it)
SoundStartUp    = $0208     ; direct page
SoundShutDown   = $0308
IMStartUp       = $020B
IMShutDown      = $030B

; ---------------------------------------------------------------------------
; ProDOS 16: PRODOS16 call, parameters
; ---------------------------------------------------------------------------
ProDOS16    = $E100A8

.macro PRODOS16 call, params
        jsl ProDOS16
        .word call
        .dword params
.endmacro

P16_OPEN    = $10
P16_NEWLINE = $11
P16_READ    = $12
P16_CLOSE   = $14
P16_GET_EOF = $19
P16_QUIT    = $29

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
