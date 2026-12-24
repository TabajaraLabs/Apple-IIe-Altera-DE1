; gravaflash - gravador residente da flash da DE1 (roda em $1000, dados em $2000) - v1.01
; caixa: $0F00 comando (volta a 0 no fim)  $0F01..3 endereco  $0F04 paginas  $0F05.. resultado
;   1 = identifica  2 = apaga o setor do endereco  3 = grava  4 = compara
FAL=$C0F8
FAM=$C0F9
FAH=$C0FA
FDI=$C0FB
FDS=$C0FC
CMD=$0F00
RES=$0F05
p=$06
        .org $1000
        sei
loop:   lda CMD
        beq loop
        ldx #0
        stx RES
        stx RES+1
        stx RES+2
        cmp #1
        beq ident
        cmp #2
        bne na
        jmp apaga
na:
        cmp #3
        bne ng
        jmp grava
ng:     cmp #4
        bne fim
        jmp compara
fim:    lda #0
        sta CMD
        jmp loop
; A = dado, no endereco X=medio Y=baixo do setor 0
um:     sty FAL
        stx FAM
        pha
        lda #0
        sta FAH
        pla
        sta FDI
        nop
        rts
unlock: pha
        lda #$AA
        ldx #$0A
        ldy #$AA
        jsr um
        lda #$55
        ldx #$05
        ldy #$55
        jsr um
        pla
        ldx #$0A
        ldy #$AA
        jmp um
ident:  lda #$F0
        jsr um
        lda #$90
        jsr unlock
        ldx #0
i1:     txa
        sta FAL
        lda #0
        sta FAM
        sta FAH
        nop
        nop
        lda FDI
        sta RES,x
        inx
        cpx #8
        bne i1
        lda #$F0
        jsr um
        jmp fim
setad:  lda CMD+1
        sta FAL
        lda CMD+2
        sta FAM
        lda CMD+3
        sta FAH
        rts
apaga:  lda #$80
        jsr unlock
        lda #$AA
        ldx #$0A
        ldy #$AA
        jsr um
        lda #$55
        ldx #$05
        ldy #$55
        jsr um
        jsr setad
        lda #$30
        sta FDI
        nop
        nop
        bit FDS
a1:     nop
        lda FDS
        cmp #$FF
        bne a1
        jmp fim
grava:  jsr ponta
        lda #$20                ; modo rapido (unlock bypass)
        jsr unlock
        jsr setad
        ldy #0
g1:     lda #$A0
        sta FDI
        nop
        lda (p),y
        sta FDI
        nop
        bit FDS                 ; joga fora e busca de novo
g2:     nop
        lda FDS
        cmp (p),y
        bne g2
        bit FDI                 ; avanca
        iny
        bne g1
        inc p+1
        dec CMD+4
        bne g1
        lda #$90
        sta FDI
        nop
        lda #$00
        sta FDI
        nop
        lda #$F0
        sta FDI
        jmp fim
compara:jsr ponta
        jsr setad
        ldy #0
c1:     nop
        lda FDI
        cmp (p),y
        beq c2
        inc RES
        bne c2
        inc RES+1
c2:     iny
        bne c1
        inc p+1
        dec CMD+4
        bne c1
        jmp fim
ponta:  lda #0
        sta p
        lda #$20
        sta p+1
        rts
