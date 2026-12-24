; sdtest - teste de leitura do cartao SD (somente leitura) - v1.05
; CALL 16384.  Resultado em $1F00: erro(0=ok) R1 tipo(1=v1 2=SDSC 3=SDHC) OCR(4) $A5
; Setor 0 em $2000; inicio da particao 1 em $2200.
SDDATA = $C0F0
SDCTL  = $C0F1
PTR    = $06
RES    = $1F00

        .org $4000
        ldx #7
        lda #0
clr:    sta RES,x
        dex
        bpl clr
        sta type
        sta lba
        sta lba+1
        sta lba+2
        sta lba+3
        sta SDCTL          ; sem selecao, lento
        ldx #10
ini:    jsr rd
        dex
        bne ini
        lda #1
        sta SDCTL          ; seleciona

        lda #10
        sta tries
c0:     ldx #<(cmd0-cmds)
        jsr command
        cmp #1
        beq got0
        dec tries
        bne c0
        ldx #1
        jmp fail
got0:   ldx #<(cmd8-cmds)
        jsr command
        cmp #1
        bne v1
        ldx #0
r7:     jsr rd
        sta RES+3,x
        inx
        cpx #4
        bne r7
        lda RES+6
        cmp #$AA
        beq v2
        ldx #2
        jmp fail
v1:     lda #1
        bne settype
v2:     lda #2
settype:sta type
        lda #0
        sta cnt
        sta cnt+1
a41:    ldx #<(cmd55-cmds)
        jsr command
        ldx #<(cmd41v1-cmds)
        lda type
        cmp #2
        bne send41
        ldx #<(cmd41v2-cmds)
send41: jsr command
        cmp #0
        beq ready
        inc cnt
        bne a41
        inc cnt+1
        lda cnt+1
        cmp #$20
        bne a41
        ldx #3
        jmp fail
ready:  lda type
        cmp #2
        bne setblk
        ldx #<(cmd58-cmds)
        jsr command
        ldx #0
ocr:    jsr rd
        sta RES+3,x
        inx
        cpx #4
        bne ocr
        lda RES+3
        and #$40
        beq setblk
        lda #3
        sta type
        bne fast
setblk: ldx #<(cmd16-cmds)
        jsr command
fast:   lda #3
        sta SDCTL          ; selecionado, rapido

        lda #$00
        sta PTR
        lda #$20
        sta PTR+1
        jsr readblk
        lda $21FE
        cmp #$55
        bne nosig
        lda $21FF
        cmp #$AA
        beq sigok
nosig:  ldx #6
        jmp fail
sigok:  lda $2000          ; salto x86 = setor de boot sem tabela de particao
        cmp #$EB
        beq done
        cmp #$E9
        beq done
        ldx #3
cpl:    lda $21C6,x
        sta lba,x
        dex
        bpl cpl
        lda #$00
        sta PTR
        lda #$22
        sta PTR+1
        jsr readblk
done:   ldx #0
fail:   stx RES
        lda type
        sta RES+2
        lda #0
        sta SDCTL
        jsr rd
        lda #$A5
        sta RES+7
        rts

; le o bloco lba (512 bytes) para (PTR)
readblk:lda type
        cmp #3
        beq hc
        lda #0             ; SDSC: endereco em bytes = lba * 512
        sta arg+3
        lda lba
        asl a
        sta arg+2
        lda lba+1
        rol a
        sta arg+1
        lda lba+2
        rol a
        sta arg
        jmp go
hc:     lda lba+3
        sta arg
        lda lba+2
        sta arg+1
        lda lba+1
        sta arg+2
        lda lba
        sta arg+3
go:     jsr rd
        lda #$51           ; CMD17
        jsr wr
        ldx #0
ga:     lda arg,x
        jsr wr
        inx
        cpx #4
        bne ga
        lda #$01
        jsr wr
        jsr resp
        cmp #0
        beq tok
        ldx #4
        bne abort
tok:    lda #0
        sta cnt
        sta cnt+1
wt:     jsr rd
        cmp #$FE
        beq data
        inc cnt
        bne wt
        inc cnt+1
        bne wt
        ldx #5
abort:  pla                ; descarta o retorno de readblk
        pla
        jmp fail
data:   ldx #2
        ldy #0
dl:     jsr rd
        sta (PTR),y
        iny
        bne dl
        inc PTR+1
        dex
        bne dl
        jsr rd             ; CRC
        jsr rd
        rts

; X = deslocamento do comando em cmds; devolve R1 em A
command:jsr rd
        ldy #6
cl:     lda cmds,x
        jsr wr
        inx
        dey
        bne cl
resp:   ldy #16
rl:     jsr rd
        bpl gotr
        dey
        bne rl
gotr:   sta RES+1
        rts

rd:     lda #$FF
wr:     sta SDDATA
bsy:    bit SDCTL
        bmi bsy
        lda SDDATA
        rts

cmds:
cmd0:   .byte $40,0,0,0,0,$95
cmd8:   .byte $48,0,0,1,$AA,$87
cmd55:  .byte $77,0,0,0,0,$01
cmd41v1:.byte $69,0,0,0,0,$01
cmd41v2:.byte $69,$40,0,0,0,$01
cmd58:  .byte $7A,0,0,0,0,$01
cmd16:  .byte $50,0,0,2,0,$01
type:   .byte 0
tries:  .byte 0
cnt:    .byte 0,0
lba:    .byte 0,0,0,0
arg:    .byte 0,0,0,0
