; Teste da aceleracao (CALL 4096). Mede com o Timer 1 da 6522 ($C404, 1 MHz) e
; confere a RAM a 3,58 MHz.
;   $0F00/1 laco na RAM a 1 MHz   $0F02/3 rapido   $0F04/5 laco na ROM 1 MHz  $0F06/7 rapido
;   $0F08/9 gravando na RAM 1 MHz $0F0A/B rapido
;   $0F0C/D erros de memoria  $0F0E voltas  $0F0F = $AA no fim
        .setcpu "65C02"
p = $FA
        .org $1000
        sei
        ldx #15
        lda #0
lz:     sta $0F00,x
        dex
        bpl lz
        lda #1
        sta $C074
        ldx #0
        jsr mede
        lda #$80
        sta $C074
        ldx #2
        jsr mede
        ; memoria: $2000-$BFFF principal e auxiliar, e language card
        lda #0
        sta seme
volta:  jsr grava
        jsr confere
        sta $C005               ; auxiliar: codigo na principal
        jsr grava
        sta $C004
        jsr copia               ; rotina de leitura na pagina 3... (dupla)
        jsr confaux
        lda $C08B
        lda $C08B
        jsr lcg
        jsr lcc
        lda $C082
        inc $0F0E
        inc seme
        lda $0F0E
        cmp #8
        bne volta
        lda #0
        sta $C074
        lda #$AA
        sta $0F0F
        cli
        rts
; X = 0 ou 2: guarda em $0F00+X, $0F04+X, $0F08+X
mede:   ldy #0
        jsr t0
r1:     nop
        nop
        dey
        bne r1                  ; 9 ciclos x 256
        jsr t1
        sta $0F00,x
        tya
        sta $0F01,x
        jsr t0
        ldy #0
r2:     jsr $FF58               ; RTS na ROM: 6+6+2+3
        dey
        bne r2
        jsr t1
        sta $0F04,x
        tya
        sta $0F05,x
        jsr t0
        ldy #0
r3:     sta $2000,y             ; 5+2+3
        dey
        bne r3
        jsr t1
        sta $0F08,x
        tya
        sta $0F09,x
        rts
t0:     lda #$FF
        sta $C404
        sta $C405
        rts
t1:     sec                     ; A,Y = tempo
        lda #$FF
        sbc $C404
        pha
        lda #$FF
        sbc $C405
        tay
        pla
        rts
val:    tya
        eor p+1
        clc
        adc seme
        rts
grava:  lda #$20
        sta p+1
        lda #0
        sta p
        tay
g1:     tya
        eor p+1
        clc
        adc seme
        sta (p),y
        iny
        bne g1
        inc p+1
        lda p+1
        cmp #$C0
        bne g1
        rts
confere:lda #$20
        sta p+1
        ldy #0
c1:     tya
        eor p+1
        clc
        adc seme
        cmp (p),y
        beq c2
        jsr erro
c2:     iny
        bne c1
        inc p+1
        lda p+1
        cmp #$C0
        bne c1
        rts
erro:   inc $0F0C
        bne e1
        inc $0F0D
e1:     rts
copia:  ldx #cfim-cini-1        ; le a auxiliar a partir da pagina $0200 (as duas RAMs)
k1:     lda cini,x
        sta $0300,x
        sta $C005
        sta $0300,x
        sta $C004
        dex
        bpl k1
        lda seme
        sta $C005
        sta seme
        sta $C004
        rts
confaux:lda #$20
        sta p+1
        ldy #0
a1:     tya
        eor p+1
        clc
        adc seme
        jsr $0300
        beq a2
        jsr erro
a2:     iny
        bne a1
        inc p+1
        lda p+1
        cmp #$C0
        bne a1
        rts
cini:   sta $C003
        cmp (p),y
        sta $C002
        rts
cfim:
lcg:    lda #$D0
        sta p+1
        ldy #0
l1:     jsr val
        sta (p),y
        iny
        bne l1
        inc p+1
        bne l1
        rts
lcc:    lda #$D0
        sta p+1
        ldy #0
l2:     jsr val
        cmp (p),y
        beq l3
        jsr erro
l3:     iny
        bne l2
        inc p+1
        bne l2
        rts
seme:   .byte 0
