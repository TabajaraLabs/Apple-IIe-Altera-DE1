; Teste da Uthernet II (slot 3) sem rede: CALL 4096.  $0F00 = $AA no fim
;   $0F01/2 erros nos buffers de 16 KB (8 voltas)  $0F03.. registradores depois do reset
;   $0F10 leituras de $C060 em 1, de 256 (entrada de cassete)
        .setcpu "65C02"
MODO=$C0B4
ENH=$C0B5
ENL=$C0B6
DAD=$C0B7
p=$FA
        .org $1000
        ldx #31
        lda #0
la:     sta $0F00,x
        dex
        bpl la
        lda #$80
        sta MODO
        lda #3
        sta MODO
        lda MODO
        sta $0F03
        ldx #0
lb:     lda tab,x
        sta ENH
        lda tab+1,x
        sta ENL
        lda DAD
        pha
        txa
        lsr a
        tay
        pla
        sta $0F04,y
        inx
        inx
        cpx #16
        bne lb
        stz p
volta:  jsr ini
lc:     tya
        eor p+1
        clc
        adc p
        sta DAD
        iny
        bne lc
        inc p+1
        ldx p+1
        cpx #$60
        bne lj
        lda #$60
        sta ENH
        stz ENL
lj:     cpx #$80
        bne lc
        jsr ini
ld:     tya
        eor p+1
        clc
        adc p
        cmp DAD
        beq le
        inc $0F01
        bne le
        inc $0F02
le:     iny
        bne ld
        inc p+1
        ldx p+1
        cpx #$60
        bne lf
        lda #$60                ; o buffer de TX da a volta: aponta o de RX
        sta ENH
        stz ENL
lf:     cpx #$80
        bne ld
        inc p
        lda p
        cmp #8
        bne volta
        ldx #0
lg:     lda $C060
        bpl lh
        inc $0F10
lh:     inx
        bne lg
        lda #$AA
        sta $0F00
        rts
ini:    lda #$40
        sta p+1
        sta ENH
        stz ENL
        ldy #0
        rts
tab:    .byte 0,$17, 0,$18, 0,$1A, 7,$2F, 4,$20, 4,$21, 4,$26, 0,$28
