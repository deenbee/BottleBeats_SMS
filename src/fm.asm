; ============================================================
;  Sonido FM (YM2413): Master System japonesa y accesorios FM
;  canal 0 = bajo, 1 y 2 = synths, 3 y 4 = los mismos apenas desafinados, 5 = cuerpo de KICK, SNAR, TOM y SMPL
;  6 a 8 = bateria del chip. Clap, perc y el cuerpo del snare siguen en el ruido del PSG.
;  Las envolventes, efectos y volumenes son los mismos del modo PSG: aca solo cambia la salida.
; ============================================================
FMADDR = $F0
FMDATA = $F1
FMCTRL = $F2               ; 0 = PSG, 3 = los dos
MEMCTRL = $3E

.ram
fm_det:    .res 1          ; 1 = hay YM2413
fm_want:   .res 1          ; lo que pide la interfaz
fm_on:     .res 1          ; lo que usa el motor
fm_key:    .res 1          ; bateria pulsada
fm_tkon:   .res 1
fm_tick:   .res 1
fm_new:    .res 1          ; bateria por pulsar
fm_skip:   .res 1          ; este cuadro proceso un paso
fm_dc:     .res 3          ; ultimos volumenes de bateria escritos
fm_att:    .res 6          ; atenuacion por fila de bateria (KICK a TOM)
fm_lvl:    .res 8          ; para los vumetros
fm_cache:  .res 24         ; por canal: frecuencia baja, frecuencia alta, voz y volumen, libre
.sram
.org $9910
o_mag:     .res 1          ; preferencia guardada, fuera de la cancion
o_psg:     .res 1          ; 1 = PSG aunque haya FM
.code

; Busca el chip: el registro de control devuelve lo que se le escribe.
; Hay que apagar un momento el chip de los controles, que contesta en el mismo puerto
fm_detect:
  ld a,$AF
  out (MEMCTRL),a
  ld bc,6*256
@l:
  ld a,b
  and 1
  ld d,a
  out (FMCTRL),a
  in a,(FMCTRL)
  and 1
  cp d
  jr nz,@no
  djnz @l
  inc c
@no:
  xor a
  out (FMCTRL),a
  ld a,$AB
  out (MEMCTRL),a
  ld a,c
  ld (fm_det),a
  ld a,(o_mag)
  cp 'F'
  jr nz,@new
  ld a,(o_psg)             ; un valor imposible: la marca era basura de la RAM
  cp 2
  jr c,fm_choose
@new:
  ld a,'F'
  ld (o_mag),a
  xor a
  ld (o_psg),a
; decide el chip: FM si existe y no se eligio PSG
fm_choose:
  ld a,(o_psg)
  xor 1
  ld hl,fm_det
  and (hl)
  ld (fm_want),a
  ret

; registro E = A. El chip pide 12 ciclos entre direccion y dato, y 84 hasta la escritura siguiente:
; volver, llamar otra vez y dar la direccion lleva 53 y la pausa 21, asi que quien llama gasta 10 o mas
fm_w:
  push af
  ld a,e
  out (FMADDR),a
  pop af
  nop
  out (FMDATA),a
  push hl
  pop hl
  ret

; cambia de chip (desde la interrupcion): calla los dos y prepara el que sigue
fm_switch:
  ld (fm_on),a
  push af
  ld hl,psg_off
  ld bc,4*256+PSG
  otir
  ld a,3
  out (FMCTRL),a
  ld e,$10                 ; frecuencias en 0 y notas sueltas
@k:
  xor a
  call fm_w
  inc e
  ld a,e
  cp $29
  jr c,@k
  ld e,$30                 ; volumenes al minimo
@v:
  ld a,$FF
  call fm_w
  inc e
  ld a,e
  cp $39
  jr c,@v
  ld hl,fm_init
@i:
  ld e,(hl)
  inc hl
  ld a,e
  cp $FF
  jr z,@d
  ld a,(hl)
  inc hl
  call fm_w
  jr @i
@d:
  ld hl,fm_cache
  ld b,24
@c:                         ; igual que quedo el chip: 0, 0, $FF
  ld a,b
  and 3
  cp 2
  ld a,0
  jr nz,@z
  dec a
@z:
  ld (hl),a
  inc hl
  djnz @c
  xor a
  ld (fm_key),a
  ld (fm_new),a
  ld (fm_dc),a             ; el bombo escribe $Fx: siempre distinto
  dec a
  ld (fm_dc+1),a           ; $FF es lo que quedo en el chip
  ld (fm_dc+2),a
  ld (lastnz),a
  pop af
  or a
  ret nz
  out (FMCTRL),a
  ret

psg_off:   .byte $9F,$BF,$DF,$FF
; voz propia (0) para los golpes: senoide sostenida, con un ataque brillante que se apaga enseguida.
; Despues, modo bateria y sus tonos
fm_init:   .byte $00,$01, $01,$21, $02,$18, $03,$00, $04,$F8, $05,$F0, $06,$F8, $07,$08
           .byte $16,$20, $26,$05, $17,$50, $27,$05, $18,$C0, $28,$01, $0E,$20, $FF
fm_wav:    .byte 8,10,7,1              ; voz de cada onda en el efecto W
fm_auto:   .byte 14,13,13,15, 10,3,11,8     ; voz cuando el instrumento no elige: bajo y synths, por onda

; Voz del chip para la nota que empieza en IX. A = byte de onda del instrumento, B = efecto, E = onda
fm_patch:
  push hl
  push af
  ld a,b
  cp FX_WAV
  jr nz,@n
  pop af
  call fm_wave
  pop hl
  ret
@n:
  pop af
  rrca
  rrca
  rrca
  rrca
  and 15
  jr nz,@s
  ld a,(ix+TRACK)
  or a
  jr z,@b
  ld a,4
@b:
  add a,e
  ld hl,fm_auto
  rst $08
@s:
  ld (ix+PATCH),a
  pop hl
  ret
; efecto W: una voz por onda E
fm_wave:
  ld a,e
  ld hl,fm_wav
  rst $08
  ld (ix+PATCH),a
  ret

; ------------------------------------------------------------
; Golpes de bateria. C = filas, B = acentos. Conserva B y quita de C lo que no va al PSG
fm_drums:
  push bc
  ld d,0                   ; D = teclas a pulsar
  ld ix,fm_list
  ld e,0                   ; E = fila
@l:
  srl c
  jr nc,@n
  push bc
  ld c,b                   ; bit 0 = acento
  ld a,e
  ld hl,s_mix
  rst $08
  xor 15
  ld b,a                   ; B = nivel
  jr z,@no                 ; volumen 0: no se pulsa
  ld hl,att3
  rst $08
  bit 0,c
  ld c,a                   ; C = atenuacion
  jr nz,@acc
  inc a                    ; sin acento, 3 dB menos
  cp 15
  jr nc,@low
  ld c,a
@low:
  ld a,b
  srl a
  srl a
  neg
  add a,b
  ld b,a
  jr @key
@acc:
  ld a,e
  cp 7
  jr nz,@key
  ld a,8                   ; SMPL con acento es un snare
  ld l,1
  jr @st
@key:
  ld a,(ix+0)              ; tecla
  ld l,(ix+1)              ; fila cuyo volumen usa
  or a
  jr z,@no
@st:
  or d
  ld d,a
  ld a,l
  ld hl,fm_att
  rst $08
  ld (hl),c
@no:
  ld a,e
  ld hl,fm_lvl
  rst $08
  ld (hl),b
  pop bc
@n:
  srl b
  inc ix
  inc ix
  inc e
  bit 3,e
  jr z,@l
  ld a,d
  ld (fm_new),a            ; se escribe en fm_out, junto con las voces
  pop bc
  ld a,c
  and $F3                  ; los hats no van al ruido del PSG
  ld c,a
  ret
; por fila: tecla del chip (16 bombo, 8 caja, 4 tom, 2 platillo, 1 hat) y volumen que usa
fm_list:   .byte 16,0, 8,1, 1,2, 2,3, 0,0, 4,5, 0,0, 16,0

; pulsa la bateria D
fm_hit:
  xor a
  ld (fm_new),a
  bit 0,d                  ; el hat cerrado corta al abierto
  ld a,(fm_key)
  jr z,@nc
  and $FD
@nc:
  ld c,a
  and d
  jr z,@nr                 ; ninguna estaba pulsada: no hace falta soltar
  ld a,d
  cpl
  and c
  ld c,a
  or $20
  ld e,$0E
  call fm_w
@nr:
  ld iy,fm_dc
  ld a,(fm_att)            ; KICK
  or $F0
  ld e,$36
  call @lv
  ld hl,(fm_att+1)         ; L = SNAR, H = HATC
  ld a,h
  call @nib
  ld e,$37
  call @lv
  ld a,(fm_att+3)          ; HATO
  ld l,a
  ld a,(fm_att+5)          ; TOM
  call @nib
  ld e,$38
  call @lv
  ld a,c
  or d
  ld (fm_key),a
  or $20
  ld e,$0E
  jp fm_w
@lv:                       ; solo si cambio
  cp (iy+0)
  ld (iy+0),a
  inc iy
  ret z
  jp fm_w
@nib:
  add a,a
  add a,a
  add a,a
  add a,a
  or l
  ret

; ------------------------------------------------------------
; Salida de las voces, una vez por cuadro menos en el que empieza un paso: ese ya carga con el
; secuenciador y la bateria, y las notas nuevas suenan un cuadro despues
fm_out:
  ld hl,fm_skip
  ld a,(hl)
  ld (hl),0
  or a
  ret nz
  ld hl,fm_tick
  inc (hl)
  ld a,(fm_new)
  ld d,a
  or a
  call nz,fm_hit
  ; bajo, una octava por debajo de los synths
  ld ix,V0
  ld iy,fm_cache
  ld c,0
  ld l,(ix+OUTL)
  ld h,(ix+OUTH)
  add hl,hl
  call @voice
  ld (ix+KON),0
  ld ix,V1
  ld iy,fm_cache+4
  ld c,1
  call @syn
  ld ix,V2
  ld iy,fm_cache+8
  ld c,2
  call @syn
  ; golpe grave de SMPL
  ld iy,fm_cache+20
  ld c,5
  ld a,(t_on)
  or a
  jp z,fm_off
  ld hl,(tptr)
  ld a,(hl)
  cp $FF
  jr z,@tend
  ld b,a
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld (tptr),hl
  ld hl,t_att
  call soften
  ld a,(t_lane)
  push de
  call mixvol
  ld (t_vol),a
  pop hl
  or a
  jp z,fm_off
  ld de,att3
  add a,e
  ld e,a
  ld a,(de)
                           ; voz propia: los golpes ya traen la caida de tono y de volumen
  ld b,a
  call fm_freq
  ld a,(fm_tkon)
  ld hl,fm_tkon
  ld (hl),0
  jp fm_put
@tend:
  xor a
  ld (t_on),a
  jp fm_off
@syn:
  ld l,(ix+OUTL)
  ld h,(ix+OUTH)
  call @voice
  push af                  ; Z = callada
  ld de,8                  ; el doble va dos canales mas arriba
  add iy,de
  inc c
  inc c
  pop af
  jp z,fm_off
  ld e,(iy-8)              ; misma frecuencia + 1 y 3 dB menos
  ld a,(iy-7)
  and $0F
  ld d,a
  inc e
  jr nz,@e
  dec e
@e:
  ld a,b
  and 15
  inc a
  cp 15
  jr c,@a
  ld a,15
@a:
  ld h,a
  ld a,b
  and $F0
  or h
  ld b,a
  ld a,(ix+KON)
  or a
  jr nz,@k
  ld a,(fm_tick)           ; el volumen del doble va cuadro por medio, alternando los dos canales
  xor c
  rra
  ld a,0
  jr c,@k
  ld b,(iy+2)
@k:
  ld (ix+KON),0
  jr fm_put
; voz IX con periodo HL en el canal C. Devuelve Z si esta callada, y B = voz y volumen
@voice:
  ld a,(ix+VOL)
  or a
  jr nz,@on
  call fm_off
  xor a
  ret
@on:
  push hl
  ld hl,att3
  rst $08
  ld b,a
  ld a,(ix+TRACK)          ; los synths, 6 dB mas: sus voces son mas suaves que la onda cuadrada
  or a
  jr z,@lv
  ld a,b
  sub 2
  jr nc,@s
  xor a
@s:
  ld b,a
@lv:
  ld a,(ix+PATCH)
  add a,a
  add a,a
  add a,a
  add a,a
  or b
  ld b,a
  pop hl
  call fm_freq
  ld a,(ix+KON)
  call fm_put
  or 1
  ret

; escribe en el canal C lo que cambio: DE frecuencia, B voz y volumen, A distinto de 0 = nota nueva
fm_put:
  or a
  jr z,@nk
  ld l,e
  ld a,$20
  add a,c
  ld e,a
  ld a,d
  call fm_w
  ld e,l
  ld (iy+1),0
@nk:
  ld a,e
  cp (iy+0)
  jr z,@1
  ld (iy+0),a
  ld l,a
  ld a,$10
  add a,c
  ld e,a
  ld a,l
  call fm_w
@1:
  ld a,b
  cp (iy+2)
  jr z,@2
  ld (iy+2),a
  ld a,$30
  add a,c
  ld e,a
  ld a,b
  call fm_w
@2:
  ld a,d
  or $10
  cp (iy+1)
  ret z
  ld (iy+1),a
  ld l,a
  ld a,$20
  add a,c
  ld e,a
  ld a,l
  jp fm_w

; suelta el canal C
fm_off:
  bit 4,(iy+1)
  ret z
  res 4,(iy+1)
  ld a,$20
  add a,c
  ld e,a
  ld a,(iy+1)
  jp fm_w

; periodo del PSG HL -> DE = octava y frecuencia del chip. Conserva B y C
fm_freq:
  push bc
  ld b,0
  ld a,h
  or l
  jr nz,@up
  inc l
@up:
  ld a,h
  cp 4
  jr c,@lo
  srl h
  rr l
  dec b
  jr @up
@lo:
  ld a,h
  cp 2
  jr nc,@ok
  add hl,hl
  inc b
  jr @lo
@ok:                       ; 512 a 1023: tabla
  add hl,hl
  ld de,fmtab-1024
  add hl,de
  ld e,(hl)
  inc hl
  ld a,b
  add a,a
  add a,(hl)
  jp p,@p
  and 1                    ; mas grave que el chip: octava 0
@p:
  cp 16
  jr c,@h
  and 1
  or 14
@h:
  ld d,a
  pop bc
  ret
