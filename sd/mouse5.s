; mouse5.s - programa do cartao de mouse no slot 5 (Apple IIe na DE1) - v1.17
; Codigo proprio, com a interface publica do AppleMouse II (tabela em $C512-$C519).
; Hardware: src/mouse_card.vhd ($C0D8-$C0DF).  Divide o slot com a Appli-Card.
        .setcpu "6502"
XL      = $C0D8
XH      = $C0D9
YL      = $C0DA
YH      = $C0DB
EST     = $C0DC                 ; R estado, W modo
CAUSA   = $C0DD
CMD     = $C0DF
S       = 5
HXL     = $478+S
HYL     = $4F8+S
HXH     = $578+S
HYH     = $5F8+S
T0      = $678+S
T1      = $6F8+S
HST     = $778+S
HMODO   = $7F8+S
MSLOT   = $7F8
CSW     = $36
KSW     = $38

        .segment "PAGINA"
ini:    bit $FF58               ; V = 1: chegou por PR#5 ou IN#5
        bvs partida
entra:  sec                     ; $C505
        .byte $90               ; BCC, nunca salta
sai:    clc                     ; $C507
        clv
        bvc basic               ; sempre
        .byte $01, $20          ; $C50B-0C: aparelho apontador X-Y
        .byte <perro, <perro, <perro, <perro
        .byte $00
        .byte <setm, <serve, <readm, <clearm, <posm, <clampm, <homem, <initm
        .assert * = ini+$1A, error
partida:
        pha
        lda KSW+1
        cmp #>ini
        bne psai
        lda KSW
        cmp #<ini
        bne psai
        lda #<entra
        sta KSW
        pla
        jmp entra
psai:   lda #<sai
        sta CSW
        lda #>ini
        sta CSW+1
        pla
        jmp sai

basic:  sta $CFFF               ; escolhe a ROM $C800 deste slot
        bcs bent
        jmp basout
bent:   jmp basin

perro:  ldx #3                  ; Pascal: sem essa funcao
        sec
        rts

setm:   cmp #$10
        bcs sfim
        sta EST
        sta HMODO
sfim:   rts

serve:  lda CAUSA               ; le e apaga as causas
        and #$0E
        beq naoeu
        sta HST
        clc
        rts
naoeu:  sec
        rts

readm:  lda XL                  ; o byte baixo congela o alto
        sta HXL
        lda XH
        sta HXH
        lda YL
        sta HYL
        lda YH
        sta HYH
        lda EST
        and #$E0
        sta HST
        lda #1
        bne manda

clampm: tay                     ; 0 = X, 1 = Y
        lda $478
        sta XL
        lda $578
        sta XH
        lda $4F8
        sta YL
        lda $5F8
        sta YH
        tya
        and #1
        clc
        adc #3
manda:  sta CMD
        clc
        rts

posm:   lda HXL
        sta XL
        lda HXH
        sta XH
        lda HYL
        sta YL
        lda HYH
        sta YH
        lda #2
        bne manda

homem:  lda #6
        bne manda

initm:  lda #7
        bne zera
clearm: lda #5
zera:   sta CMD
        lda #0
        sta HXL
        sta HXH
        sta HYL
        sta HYH
        sta HST
        clc
        rts
        .assert * <= $C5FB, error
        .segment "SELO"
        .byte $D6               ; $C5FB: cartao de mouse
        .res 4, $00

        .segment "ROM"
; PRINT CHR$(1) liga, CHR$(0) desliga
basout: pha
        and #$7F
        cmp #2
        bcs bo1
        sta EST
        sta HMODO
bo1:    pla
        rts

; INPUT X,Y,B: monta "+00123,+00045,+4" em $200
basin:  sta ($28),y             ; tira o cursor
        tya
        pha
        jsr readm               ; continua no $C5xx, a ROM $C800 fica
        ldx #0
        ldy #0
        jsr numero
        ldy #$80
        jsr numero
        lda #'+'|$80
        bit $C000
        bpl bi1
        lda #'-'|$80            ; ha tecla esperando
bi1:    sta $200,x
        inx
        lda HST                 ; 1 segue apertado 2 acabou de apertar 3 acabou de soltar 4 solto
        asl a
        bcs bi2
        asl a
        lda #'4'|$80
        bcc bi3
        lda #'3'|$80
        bne bi3
bi2:    asl a
        lda #'2'|$80
        bcc bi3
        lda #'1'|$80
bi3:    sta $200,x
        inx
        pla
        tay
        lda #$8D
        rts

; numero de 16 bits com sinal em HXL/HXH (Y=0) ou HYL/HYH (Y=$80)
numero: lda HXL,y
        sta T0
        lda HXH,y
        sta T1
        bpl n1
        sec
        lda #0
        sbc T0
        sta T0
        lda #0
        sbc T1
        sta T1
        lda #'-'|$80
        bne n2
n1:     lda #'+'|$80
n2:     sta $200,x
        inx
        ldy #4
n3:     lda #'0'|$80
        sta $200,x
n4:     lda T0
        cmp dezl,y
        lda T1
        sbc dezh,y
        bcc n5
        sta T1
        lda T0
        sbc dezl,y              ; carry = 1
        sta T0
        ; o emprestimo da parte baixa ja entrou na conta da alta
        inc $200,x
        bne n4
n5:     inx
        dey
        bpl n3
        lda #','|$80
        sta $200,x
        inx
        rts
dezl:   .byte <1, <10, <100, <1000, <10000
dezh:   .byte >1, >10, >100, >1000, >10000
