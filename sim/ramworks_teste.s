; Teste completo da RamWorks: grava e confere $0200-$BFFF dos bancos 1..127,
; confere o banco 0 e a area $D000-$FFFF (ALTZP). Carregar em $1000, CALL 4096.
; Resultado: $06 = banco atual, $07/$08 = erros, $FC = 1o banco ruim, $09 = $AA fim
.setcpu "65C02"
bank  = $06
errl  = $07
errh  = $08
done  = $09
ptr   = $FA
first = $FC
ver   = $0100
nlog  = $1A            ; bytes usados no registro (max 80)
outros = $1B           ; erros do banco 0 / area D000-FFFF
log   = $0180          ; 16 x (banco, pagina, Y, esperado, lido)
.org $1000
      sta $C000
      stz done
      stz errl
      stz errh
      stz first
      stz nlog
      stz outros
      stz $C073
      sta $C005
      lda #$5A
      sta $2000
      sta $C004
      ldx #vlen-1
cp:   lda vimg,x
      sta ver,x
      dex
      bpl cp
      lda #1
      sta bank
wb:   lda bank
      sta $C073
      sta $0427
      sta $C005
      stz ptr
      lda #2
      sta ptr+1
      ldy #0
wl:   tya
      eor ptr+1
      eor bank
      sta (ptr),y
      iny
      bne wl
      inc ptr+1
      lda ptr+1
      cmp #$C0
      bne wl
      sta $C004
      inc bank
      bpl wb
      lda #1
      sta bank
vb:   lda bank
      sta $C073
      sta $0427
      jsr ver
      inc bank
      bpl vb
      stz $C073
      jsr ver + (r0 - vini)
      cmp #$5A
      beq b0
      jsr erro
b0:   lda $C08B
      lda $C08B
      lda #5
      sta $C073
      sta $C009
      lda #$3C
      sta $D123
      lda #$C3
      sta $F456
      sta $C008
      lda #9
      sta $C073
      sta $C009
      lda #$11
      sta $D123
      sta $C008
      lda #5
      sta $C073
      sta $C009
      lda $D123
      ldx $F456
      sta $C008
      ldy $C082
      cmp #$3C
      beq l1
      jsr erro
l1:   cpx #$C3
      beq l2
      jsr erro
l2:   stz $C073
      lda #$AA
      sta done
      rts
erro: inc outros
      rts
vimg:
.org $0100
vini: sta $C003
      stz ptr
      lda #2
      sta ptr+1
      ldy #0
vl:   tya
      eor ptr+1
      eor bank
      sta $1C              ; esperado
      lda (ptr),y
      cmp $1C
      beq ok
      sta $1D              ; lido na 1a vez
      inc errl
      bne e1
      inc errh
      bne e1
      dec errh             ; satura (antes dava a volta em 65536)
e1:   ldx nlog
      cpx #80
      beq ok
      lda $1C
      sta log+3,x
      lda $1D
      sta log+4,x
      tya
      sta log+2,x
      lda ptr+1
      sta log+1,x
      lda bank
      sta log,x
      txa
      clc
      adc #5
      sta nlog
      lda first
      bne ok
      lda bank
      sta first
ok:   iny
      bne vl
      inc ptr+1
      lda ptr+1
      cmp #$C0
      bne vl
      sta $C002
      rts
r0:   sta $C003
      lda $2000
      sta $C002
      rts
vlen = * - vini
