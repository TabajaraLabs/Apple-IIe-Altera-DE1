; Teste da Appli-Card (slot 5) na DE1. Carregar em $1000, CALL 4096.
; O Z80 grava e confere os 6 bancos (0000-DFFF) 8 vezes enquanto o 6502 grava e
; confere $4000-$5FFF. Resultado: $06 etapa ($AA = fim), $07-$08 erros do Z80,
; $09 = Z80 teve erro, $FC = 6502 teve erro, $FD-$FE voltas do 6502,
; $1F00-$1F07 = identificacao da ROM
.setcpu "65C02"
D = $C0D0
etapa = $06
ptr = $FA
.org $1000
      stz etapa
      stz $FC
      stz $FD
      stz $FE
      lda D+5
      ldx #40
:     dex
      bne :-
w1:   jsr rec
      cmp #'Z'
      bne w1
      inc etapa
      lda #0
      jsr env
      ldx #0
:     jsr rec
      sta $1F00,x
      inx
      cpx #8
      bne :-
      inc etapa
      lda #2              ; cmd 2: grava o programa em E100h
      jsr env
      lda #$00
      jsr env
      lda #$E1
      jsr env
      lda #<zlen
      jsr env
      lda #>zlen
      jsr env
      ldx #0
:     lda zprog,x
      jsr env
      inx
      cpx #<zlen
      bne :-
      lda #3
      jsr env
      lda #$00
      jsr env
      lda #$E1
      jsr env
      inc etapa
; 6502 trabalha enquanto espera
volta: stz ptr
      lda #$40
      sta ptr+1
      ldy #0
g:    tya
      eor ptr+1
      eor $FD
      sta (ptr),y
      iny
      bne g
      inc ptr+1
      lda ptr+1
      cmp #$60
      bne g
      lda #$40
      sta ptr+1
c:    tya
      eor ptr+1
      eor $FD
      cmp (ptr),y
      beq :+
      sta $FC
      lda #$FF
      sta $FC
:     iny
      bne c
      inc ptr+1
      lda ptr+1
      cmp #$60
      bne c
      inc $FD
      bne :+
      inc $FE
:     bit D+3
      bpl volta
      jsr rec
      sta $07
      jsr rec
      sta $08
      jsr rec
      sta $09
      lda #$AA
      sta etapa
      rts
env:  bit D+2
      bmi env
      sta D+1
      rts
rec:  bit D+3
      bpl rec
      lda D
      rts
zprog: .incbin "/tmp/zt.bin"
zlen = * - zprog
