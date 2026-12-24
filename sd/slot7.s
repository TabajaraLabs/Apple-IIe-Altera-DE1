; slot7 - disco ProDOS (slot 7), lista de discos e partida - v1.13
; Tudo fica na flash da DE1:  $C700 em 004700, $C800-$CFFF em 005800 (driver),
; programa de partida em 006000 (copiado para $1000), lista dos discos da flash em 008000.
; Imagens na raiz do cartao FAT32, contiguas:
;   .HDV, e .PO/.IMG maiores que 140 KB  -> HD (slot 7), ate 8
;   .DSK/.DO/.PO/.IMG de 140 KB          -> disquete (slot 6), ate 24
SDDATA = $C0F0          ; W inicia troca  R recebido
SDCTL  = $C0F1          ; R bit7 ocupado  W bit0 CS, bit1 rapido
SDSEQ  = $C0F2          ; R recebido e ja inicia a proxima troca
SDSEL  = $C0F3          ; R HD do drive 1 (bits 2..0) e do drive 2 (bits 6..4)  W volta a 1 e 2
SDLED  = $C0F4          ; W bit0 le HD1, 1 grava HD1, 2 le HD2, 3 grava HD2
SDNUM  = $C0F5          ; W numero de imagens da lista (0 a 32)
SDNAD  = $C0F6          ; W imagem da tabela
SDNCH  = $C0F7          ; W byte da tabela (avanca)
FLLO   = $C0F8          ; endereco na flash
FLMD   = $C0F9
FLHI   = $C0FA
FLRD   = $C0FB          ; R dado e avanca
SDCMD  = $C0FD          ; R bit7 partir pelo disquete  W bit0 ejeta, bit1 zera o bit7
SDHC   = $C0FE          ; W bit0 cartao SDHC
TP     = $48            ; ponteiro para a ficha da imagem (so na partida)
TAB    = $0C00          ; 32 fichas de 32 bytes: cluster(4) tamanho(4) nome(11) opcoes(1)
SCANFL = $6000          ; programa de partida na flash
DIRFL  = $8000          ; lista dos discos da flash (16 x 16 bytes)
PCMD   = $42
PUNIT  = $43
PTR    = $44
PBLK   = $46
DIRBUF = $0800
FATBUF = $0A00
COUT   = $FDED
; RAM do cartao
magic  = $CF00          ; 2
type   = $CF02
nimg   = $CF03
ldrv   = $CF04          ; drive pedido (0/1), para os LEDs
drv    = $CF05          ; imagem escolhida
outn   = $CF06          ; HDs achados
idx    = $CF07
nfrag  = $CF08
shift  = $CF09
spc    = $CF0A
secn   = $CF0B
tries  = $CF0C
cnt    = $CF0D          ; 2
t0     = $CF0F
t1     = $CF10
nxts   = $CF11
lba    = $CF14          ; 4
arg    = $CF18          ; 4
part   = $CF1C          ; 4
fatlba = $CF20          ; 4
datlba = $CF24          ; 4
clus   = $CF28          ; 4
fcur   = $CF2C          ; 4  setor da FAT em FATBUF
ncl    = $CF30          ; 4
tmp    = $CF34          ; 4
dstart = $CF40          ; 8 x 4
dblk   = $CF60          ; 8 x 2

volid  = $CF70          ; 4  numero de serie do cartao
err    = $CF74
lcnt   = $CF75          ; imagens na lista
opc    = $CF76

        .segment "ROM"
; ---------------------------------------------------------------- partida
boot:   cld
        lda SDCMD               ; na partida, o ultimo disco escolhido no drive 1
        bpl b1                  ; era um disquete?
        lda #2
        sta SDCMD
        jmp $C600
b1:     lda #0
        sta magic
        sta FLLO                ; copia o programa de partida para $1000
        sta PTR
        tay
        lda #$10
        sta PTR+1
        lda #>SCANFL
        sta FLMD
        lda #0
        sta FLHI
        ldx #>(scanend-scan+255)
b2:     nop
        lda FLRD
        sta (PTR),y
        iny
        bne b2
        inc PTR+1
        dex
        bne b2
        jmp scan

; ---------------------------------------------------------------- driver ProDOS
driver: cld
        lda magic
        cmp #$A5
        bne nodev
        lda magic+1
        cmp #$5A
        bne nodev
        ldx #0
        lda PUNIT
        bpl d0
        inx
d0:     stx ldrv
        lda SDSEL               ; imagem escolhida para o drive
        cpx #0
        beq dsel
        lsr a
        lsr a
        lsr a
        lsr a
dsel:   and #7
        cmp nimg
        bcs nodev
        tax
        lda PCMD
        beq status
        cmp #3
        bcc read                ; 1 le, 2 grava
        lda #$2B                ; formatar: recusado
        sec
        rts
ledr:   .byte 1,4             ; LEDs por disco: leitura
ledw:   .byte 2,8             ; gravacao
nodev:  lda #$28
        sec
        rts
status: txa
        asl a
        tax
        lda dblk,x
        ldy dblk+1,x
        tax
        lda #0
        clc
        rts
read:   stx drv
        txa
        asl a
        tay                     ; y = drive*2
        lda PBLK                ; bloco < tamanho ?
        cmp dblk,y
        lda PBLK+1
        sbc dblk+1,y
        bcs ioerr
        tya
        asl a
        tay                     ; y = drive*4
        clc
        lda dstart,y
        adc PBLK
        sta lba
        lda dstart+1,y
        adc PBLK+1
        sta lba+1
        lda dstart+2,y
        adc #0
        sta lba+2
        lda dstart+3,y
        adc #0
        sta lba+3
        ldx ldrv
        lda PCMD
        lsr a                   ; C=1 le, C=0 grava
        lda ledr,x
        bcs rw1
        lda ledw,x
rw1:    sta SDLED
        lda PTR+1
        pha
        lda #3
        sta SDCTL
        lda PCMD
        lsr a
        bcs rw2
        jsr writeblk
        jmp rw3
rw2:    jsr readblk
rw3:    php
        lda #0
        sta SDCTL
        jsr rd
        plp
        pla
        sta PTR+1
        bcs ioerr
        lda #0
        clc
        rts
ioerr:  lda #$27
        sec
        rts

; le o bloco lba (512 bytes) para (PTR); C=1 se falhou. PTR+1 avanca 2.
; grava o bloco lba (512 bytes) de (PTR); C=1 se falhou. PTR+1 avanca 2.
writeblk:
        lda #$58
        jsr sendcmd
        cmp #0
        bne werr
        jsr rd
        lda #$FE                ; marca de inicio dos dados
        jsr wr
        ldy #0
w1:     lda (PTR),y
        jsr wr
        iny
        bne w1
        inc PTR+1
w2:     lda (PTR),y
        jsr wr
        iny
        bne w2
        inc PTR+1
        jsr rd                  ; CRC
        jsr rd
        jsr rd                  ; resposta dos dados
        and #$1F
        cmp #$05
        bne werr
        sta cnt
        sty cnt+1               ; y = 0
wb:     jsr rd                  ; ocupado enquanto nao vier $FF
        cmp #$FF
        beq wok
        iny
        bne wb
        inc cnt
        bne wb
        inc cnt+1
        lda cnt+1
        cmp #4
        bne wb
werr:   sec
        rts
wok:    clc
        rts

sendcmd:pha                     ; A = comando; arg = lba
        lda type
        cmp #3
        beq hc
        lda #0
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
        pla
        jsr wr
        ldx #0
ga:     lda arg,x
        jsr wr
        inx
        cpx #4
        bne ga
        lda #$01
        jsr wr
        jmp resp
readblk:lda #$51
        jsr sendcmd
        cmp #0
        bne rerr
        sta cnt
        sta cnt+1
wt:     jsr rd
        cmp #$FE
        beq data
        inc cnt
        bne wt
        inc cnt+1
        bne wt
rerr:   sec
        rts
data:   lda #$FF
        sta SDDATA              ; primeiro byte
        ldy #0
        nop
        nop
d1:     lda SDSEQ
        sta (PTR),y
        iny
        bne d1
        inc PTR+1
d2:     lda SDSEQ
        sta (PTR),y
        iny
        bne d2
        inc PTR+1
        jsr rd                  ; CRC (o 1o ja veio pela ultima leitura)
        clc
        rts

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
gotr:   rts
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

romend:

        .segment "PAGINA"
slot:   ldx #$20                ; assinatura $20 $00 $03 $3C
        ldx #$00
        ldx #$03
        ldx #$3C
        bit $CFFF
        jmp boot
        .res slot + $20 - *, 0
entry:  bit $CFFF               ; entrada do driver: $C720
        jmp driver
        .res slot + $FC - *, 0
        .byte 0,0,$17,<entry

        .segment "PARTIDA"
; ---------------------------------------------------------------- partida (em $1000)
scan:   jmp inicio
sair:   ldx savesp              ; erro no cartao: segue so com os discos da flash
        txs
        sta err
        lda #0
        sta SDCTL
        jmp flista
inicio: tsx
        stx savesp
        ldx #0
        stx err
        stx nfrag
        stx outn
        stx lcnt
        stx SDNUM
        txa
bt0:    sta TAB,x
        sta TAB+$100,x
        sta TAB+$200,x
        sta TAB+$300,x
        inx
        bne bt0
        lda #2
        sta nxts
        lda #8
        sta nxtf
        jsr sdinit
        ldx #0
        lda type
        cmp #3
        bne hc0
        inx
hc0:    stx SDHC
        jsr mount
flista: lda #0                  ; discos gravados na flash
        sta FLLO
        sta secn
        lda #>DIRFL
        sta FLMD
        lda #0
        sta FLHI
fl1:    ldy #0
fl2:    lda FLRD
        sta DIRBUF,y
        iny
        cpy #16
        bne fl2
        lda DIRBUF
        beq fl4
        cmp #$FF
        beq fl4
        lda DIRBUF+11
        bpl fl4
        lda lcnt
        cmp #32
        bcs fl4
        sta SDNAD
        ldy #0
fl3:    lda DIRBUF,y
        sta SDNCH
        iny
        cpy #16
        bne fl3
        inc lcnt
fl4:    inc secn
        lda secn
        cmp #16
        bne fl1
        lda lcnt
        sta SDNUM
        lda outn
        sta nimg
        lda SDSEL               ; o HD escolhido ainda existe?
        and #7
        cmp nimg
        bcs volta1
        lda SDSEL
        lsr a
        lsr a
        lsr a
        lsr a
        cmp nimg
        bcc sok
        cmp #1
        beq sok
volta1: sta SDSEL
sok:    lda err
        bne semhd
        lda nimg
        bne have
        lda #'6'                ; so imagens fragmentadas
        ldx nfrag
        bne semhd
        lda #'7'                ; nenhuma imagem de HD
semhd:  jmp fail
have:   lda #$A5
        sta magic
        lda #$5A
        sta magic+1
        lda #1                  ; le o bloco 0 do HD 1 em $800
        sta PCMD
        lda #$70
        sta PUNIT
        lda #0
        sta PTR
        sta PBLK
        sta PBLK+1
        lda #$08
        sta PTR+1
        jsr driver
        bcs bad
        lda $0801
        beq bad
        ldx #$70
        jmp $0801
bad:    lda #'8'
        jmp fail

sdinit: jsr drain
        lda #0
        sta type
        sta SDCTL
        ldx #10
ini:    jsr rd
        dex
        bne ini
        lda #1
        sta SDCTL
        lda #10
        sta tries
c0:     ldx #<(cmd0-cmds)
        jsr command
        cmp #1
        beq got0
        dec tries
        bne c0
        lda #'1'
        jmp sair
got0:   ldx #<(cmd8-cmds)
        jsr command
        cmp #1
        bne v1
        ldx #0
r7:     jsr rd
        sta tmp,x
        inx
        cpx #4
        bne r7
        lda tmp+3
        cmp #$AA
        beq v2
        lda #'2'
        jmp sair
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
        lda #'3'
        jmp sair
ready:  lda type
        cmp #2
        bne setblk
        ldx #<(cmd58-cmds)
        jsr command
        ldx #0
ocr:    jsr rd
        sta tmp,x
        inx
        cpx #4
        bne ocr
        lda tmp
        and #$40
        beq setblk
        lda #3
        sta type
        bne fast
setblk: ldx #<(cmd16-cmds)
        jsr command
fast:   lda #3
        sta SDCTL
        rts

; ---------------------------------------------------------------- FAT32
; le o setor lba em DIRBUF
rddir:  lda #<DIRBUF
        sta PTR
        lda #>DIRBUF
        sta PTR+1
        jsr readblk
        bcs mer
        rts
mer:    lda #'4'
        jmp sair

mount:  ldx #3
        lda #0
m0:     sta lba,x
        sta part,x
        dex
        bpl m0
        jsr rddir
        lda DIRBUF+$1FE
        cmp #$55
        bne nofs
        lda DIRBUF+$1FF
        cmp #$AA
        bne nofs
        lda DIRBUF
        cmp #$EB
        beq vbr
        cmp #$E9
        beq vbr
        ldx #3
m1:     lda DIRBUF+$1C6,x
        sta lba,x
        sta part,x
        dex
        bpl m1
        jsr rddir
vbr:    lda DIRBUF+$0B          ; 512 bytes/setor
        bne nofs
        lda DIRBUF+$0C
        cmp #2
        bne nofs
        lda DIRBUF+$16          ; FAT32: setores por FAT de 16 bits = 0
        ora DIRBUF+$17
        beq isf32
nofs:   lda #'5'
        jmp sair
isf32:  ldx #3                  ; outro cartao? tira os disquetes do anterior
        ldy #0
vi1:    lda DIRBUF+$43,x
        cmp volid,x
        beq vi2
        iny
        sta volid,x
vi2:    dex
        bpl vi1
        tya
        beq vi3
        lda #1
        sta SDCMD
vi3:    lda DIRBUF+$0D
        sta spc
        ldx #0
sh:     lsr a
        beq shd
        inx
        bne sh
shd:    stx shift
        clc                     ; fatlba = part + reservados
        lda part
        adc DIRBUF+$0E
        sta fatlba
        lda part+1
        adc DIRBUF+$0F
        sta fatlba+1
        lda part+2
        adc #0
        sta fatlba+2
        lda part+3
        adc #0
        sta fatlba+3
        ldx #3
m2:     lda fatlba,x
        sta datlba,x
        lda DIRBUF+$2C,x
        sta clus,x
        lda #$FF
        sta fcur,x
        dex
        bpl m2
        ldy DIRBUF+$10          ; + nfats * tamanho
m3:     clc
        ldx #0
        lda datlba
        adc DIRBUF+$24
        sta datlba
        lda datlba+1
        adc DIRBUF+$25
        sta datlba+1
        lda datlba+2
        adc DIRBUF+$26
        sta datlba+2
        lda datlba+3
        adc DIRBUF+$27
        sta datlba+3
        dey
        bne m3
dirc:   jsr c2lba
        lda #0
        sta secn
dirs:   jsr rddir
        lda #<DIRBUF
        sta PTR
        lda #>DIRBUF
        sta PTR+1
ent:    ldy #0
        lda (PTR),y
        bne e1
        jmp dire                ; fim do diretorio
e1:
        ldy #11
        lda (PTR),y
        and #$18                ; volume, nome longo ou pasta
        beq j1
        jmp nxt
j1:
        ldy #0
        lda (PTR),y
        cmp #$E5                ; apagado
        bne j2
        jmp nxt
j2:
        cmp #'_'                ; restos do macOS
        bne j3
        jmp nxt
j3:
        ldx #0                  ; extensao conhecida?
ex0:    ldy #8
        lda exts+3,x
        sta opc
ex1:    lda (PTR),y
        cmp exts,x
        bne ex2
        inx
        iny
        cpy #11
        bne ex1
        beq exok
ex2:    txa                     ; proxima extensao
        and #$FC
        clc
        adc #4
        tax
        cpx #20
        bne ex0
        jmp nxt
exok:
        ldy #$1D                ; 143360 bytes ($00023000) = disquete
        lda (PTR),y
        eor #$30
        sta t1
        ldy #$1C
        lda (PTR),y
        ora t1
        sta t1
        ldy #$1E
        lda (PTR),y
        eor #$02
        ora t1
        iny
        ora (PTR),y
        beq ehfd
        lda opc
        and #$40                ; .DSK e .DO de outro tamanho: fora
        beq j9
        jmp nxt
j9:     lda #0
        sta opc
        ldy #$1D                ; menor que 1 KB?
        lda (PTR),y
        and #$FC
        iny
        ora (PTR),y
        iny
        ora (PTR),y
        bne j5
        jmp nxt
ehfd:   lda opc
        bmi fd1                 ; .HDV e sempre HD
        lda #0
        sta opc
        beq j5
fd1:    and #$A0
        sta opc
        ldy #11                 ; so leitura
        lda (PTR),y
        and #1
        beq fd2
        lda opc
        ora #$10
        sta opc
fd2:    ldx nxtf
        cpx #32
        bcc fd3
        jmp nxt
fd3:    inc nxtf
        jmp keep
j5:     ldy #0                  ; DISCO1 e DISCO2 tem lugar fixo
cm:     lda (PTR),y
        cmp name,y
        bne other
        iny
        cpy #5
        bne cm
        lda (PTR),y
        sec
        sbc #'1'
        cmp #2
        bcs other
        tax
        iny
cm2:    lda (PTR),y
        cmp #' '
        bne other
        iny
        cpy #8
        bne cm2
        beq keep
other:  ldx nxts
        cpx #8
        bcc j6
        jmp nxt
j6:     inc nxts
keep:   jsr ficha
        ldx #0
cm3:    ldy campo,x             ; cluster, tamanho, nome e opcoes
        lda (PTR),y
        pha
        txa
        tay
        pla
        sta (TP),y
        inx
        cpx #19
        bne cm3
        ldy #19
        lda opc
        sta (TP),y
nxt:    clc
        lda PTR
        adc #32
        sta PTR
        bcs j7
        jmp ent
j7:
        inc PTR+1
        lda PTR+1
        cmp #>(DIRBUF+$200)
        beq j8
        jmp ent
j8:
        inc lba
        bne n1
        inc lba+1
        bne n1
        inc lba+2
        bne n1
        inc lba+3
n1:     inc secn
        lda secn
        cmp spc
        beq e2
        jmp dirs
e2:
        jsr nextcl
        lda clus+3
        cmp #$0F
        beq e3
        jmp dirc
e3:
        lda clus+2
        cmp #$FF
        beq e4
        jmp dirc
e4:
dire:   lda #0                  ; confere cada imagem, na ordem da tabela
        sta idx
dl0:    jsr chkfile
        inc idx
        lda idx
        cmp #32
        bne dl0
        rts


; lba = datlba + (clus-2) << shift
c2lba:  sec
        lda clus
        sbc #2
        sta lba
        lda clus+1
        sbc #0
        sta lba+1
        lda clus+2
        sbc #0
        sta lba+2
        lda clus+3
        sbc #0
        sta lba+3
        ldy shift
        beq c2a
c2s:    asl lba
        rol lba+1
        rol lba+2
        rol lba+3
        dey
        bne c2s
c2a:    ldx #0
        ldy #4
        clc
c2b:    lda lba,x
        adc datlba,x
        sta lba,x
        inx
        dey
        bne c2b
        rts

; clus = proximo cluster segundo a FAT (usa FATBUF; muda lba e PTR)
nextcl: lda clus                ; setor = clus >> 7
        asl a
        lda clus+1
        rol a
        sta tmp
        lda clus+2
        rol a
        sta tmp+1
        lda clus+3
        rol a
        sta tmp+2
        lda #0
        rol a
        sta tmp+3
        ldx #0
        ldy #4
        clc
n2:     lda tmp,x
        adc fatlba,x
        sta lba,x
        inx
        dey
        bne n2
        ldx #3
n3:     lda lba,x
        cmp fcur,x
        bne load
        dex
        bpl n3
        bmi have_s
load:   ldx #3
n4:     lda lba,x
        sta fcur,x
        dex
        bpl n4
        lda PTR
        pha
        lda PTR+1
        pha
        lda #<FATBUF
        sta PTR
        lda #>FATBUF
        sta PTR+1
        jsr readblk
        bcs n5
        pla
        sta PTR+1
        pla
        sta PTR
have_s: lda clus                ; deslocamento = (clus & 127) * 4
        asl a
        asl a
        tay
        lda clus
        and #$40
        bne hi
        ldx #0
g1:     lda FATBUF,y
        sta clus,x
        iny
        inx
        cpx #4
        bne g1
        beq mask
hi:     ldx #0
g2:     lda FATBUF+$100,y
        sta clus,x
        iny
        inx
        cpx #4
        bne g2
mask:   lda clus+3
        and #$0F
        sta clus+3
        rts
n5:     jmp mer

; confere se a imagem idx e contigua; se for, ela entra na lista
chkfile:ldx idx
        jsr ficha
        ldy #4
        lda (TP),y
        iny
        ora (TP),y
        iny
        ora (TP),y
        iny
        ora (TP),y
        bne ck0
        rts
ck0:    ldy #0
ck1:    lda (TP),y
        sta clus,y
        iny
        iny
        iny
        iny
        lda (TP),y
        dey
        dey
        dey
        sta ncl-1,y
        cpy #4
        bne ck1
        lda ncl+3               ; o ProDOS so usa 32 MB: confere so ate ai
        cmp #2
        bcc ck8
        lda #1
        sta ncl+3
        lda #$FF
        sta ncl
        sta ncl+1
        sta ncl+2
ck8:    jsr c2lba               ; guarda o inicio
        ldx #3
ck2:    lda lba,x
        sta comeco,x
        dex
        bpl ck2
        ; ncl = (tamanho-1) >> (9+shift) = passos a conferir na FAT
        ldx #0
        ldy #4
        sec
ck6:    lda ncl,x
        sbc one,x
        sta ncl,x
        inx
        dey
        bne ck6
        lda shift
        clc
        adc #9
        tay
ck3:    lsr ncl+3
        ror ncl+2
        ror ncl+1
        ror ncl
        dey
        bne ck3
ckl:    lda ncl
        ora ncl+1
        ora ncl+2
        beq ckok
        lda clus                ; t = clus+1
        clc
        adc #1
        sta t0
        lda clus+1
        adc #0
        sta t1
        lda clus+2
        adc #0
        sta secn
        jsr nextcl
        lda clus
        cmp t0
        bne frag
        lda clus+1
        cmp t1
        bne frag
        lda clus+2
        cmp secn
        bne frag
        lda ncl
        bne ck4
        lda ncl+1
        bne ck5
        dec ncl+2
ck5:    dec ncl+1
ck4:    dec ncl
        jmp ckl
frag:   inc nfrag
        rts
ckok:   lda lcnt                ; tabela: nome, opcoes e inicio
        sta SDNAD
        ldy #8
cn:     lda (TP),y
        sta SDNCH
        iny
        cpy #19
        bne cn
        lda (TP),y
        bmi cn1
        ora outn                ; HD: numero dele
cn1:    sta SDNCH
        ldx #0
cn2:    lda comeco,x
        sta SDNCH
        inx
        cpx #4
        bne cn2
        inc lcnt
        ldy #19
        lda (TP),y
        bpl cn3
        rts
cn3:    lda outn                ; HD: inicio e tamanho para o driver
        asl a
        asl a
        tax
        ldy #0
cn4:    lda comeco,y
        sta dstart,x
        inx
        iny
        cpy #4
        bne cn4
        lda outn                ; blocos = tamanho >> 9 (max 65535)
        asl a
        tax
        ldy #7
        lda (TP),y
        lsr a
        bne big
        dey
        lda (TP),y
        ror a
        sta dblk+1,x
        dey
        lda (TP),y
        ror a
        sta dblk,x
        jmp ckp
big:    lda #$FF
        sta dblk,x
        sta dblk+1,x
ckp:    inc outn
        rts
; TP = ficha X
ficha:  txa
        lsr a
        lsr a
        lsr a
        clc
        adc #>TAB
        sta TP+1
        txa
        asl a
        asl a
        asl a
        asl a
        asl a
        sta TP
        rts
campo:  .byte $1A,$1B,$14,$15,$1C,$1D,$1E,$1F,0,1,2,3,4,5,6,7,8,9,10

; ---------------------------------------------------------------- sem partida
fail:   pha
        lda #0
        sta magic
        sta SDCTL
        jsr $FB2F               ; texto
        jsr $FC58               ; limpa
        jsr $FE93               ; saida na tela
        jsr $FE89               ; entrada no teclado
        ldx #0
f1:     lda msg,x
        beq f2
        jsr COUT
        inx
        bne f1
f2:     pla
        ora #$80
        jsr COUT
        lda #$8D
        jsr COUT
        lda lcnt
        beq f4
        ldx #0
f3:     lda msg2,x
        beq f4
        jsr COUT
        inx
        bne f3
f4:     jmp $E000
        .macro texto s
        .repeat .strlen(s), i
        .byte .strat(s, i) | $80
        .endrepeat
        .endmacro
msg:    texto "CARTAO SD, ERRO "
        .byte 0
msg2:   texto "DISQUETES: KEY3, ESCOLHA E APERTE KEY1"
        .byte $8D,0
name:   .byte "DISCO"
; extensao e tipo: 7 pode ser disquete, 6 so disquete, 5 ordem ProDOS
exts:   .byte "HDV",$00,"PO ",$A0,"IMG",$80,"DSK",$C0,"DO ",$C0
one:    .byte 1,0,0,0
; um reset no meio de uma leitura deixa o cartao devendo ate 514 bytes:
; escoa 768 com o cartao selecionado antes de inicializar
drain:  lda #1
        sta SDCTL
        ldy #3
        ldx #0
dr:     jsr rd
        dex
        bne dr
        dey
        bne dr
        sty SDCTL
        rts

savesp: .byte 0
nxtf:   .byte 0
comeco: .res 4
        .res 16
scanend:
