; ============================================================
;  Pestana MIX: volumen, mute, solo y vumetro de cada pista
;  s_mix guarda atenuacion (0 = maximo). En el PSG todas las pistas tienen volumen
;  Cada tile junta un segmento del vumetro y un tramo del riel de volumen
; ============================================================
VQ = 6                     ; vumetros que entran en un vblank
VU_COL = 10

.ram
vin:       .res 11         ; nivel que suena ahora (0-15)
vu:        .res 11         ; nivel mostrado (0-16)
vpk:       .res 11         ; pico (0-16)
vph:       .res 11         ; cuadros de retencion del pico
vdirty:    .res 11
vscan:     .res 1
vq_n:      .res 1
vdum:      .res 1          ; nivel de las filas que no se ven
vq:        .res 12         ; direcciones en la tabla de nombres
.code

u_mix:
  ld a,(new)
  and B_U+B_D
  jr z,@a
  ld bc,0*256+10
  call lane_move
@a:
  ld a,(new)
  rla
  jp c,toggle_mute
  ld a,(cury+6)
  ld c,a
  call mix_row
  ld b,a
  ld a,(new)
  rra                      ; derecha
  jr nc,@1
  dec b
  jp m,@2
  dec (hl)
@1:
  ld a,(new)
  and B_L
  jr z,@2
  ld a,(hl)
  cp 15
  jr nc,@2
  inc (hl)
@2:
  ld a,c
  add a,a
  ld hl,dirty+2
  rst $08
  ld (hl),1
  ret

; silencia todo menos esta pista; si ya estaba asi, devuelve todas
mix_solo:
  ld de,$FF07              ; D = bateria, E = melodia, C = segunda pagina de bateria
  ld c,d
  ld a,(cury+6)
  cp 8
  jr nc,@sm
  ld hl,bits
  rst $08
  cpl
  ld d,a
  ld a,(drpg)
  or a
  jr z,@sc
  ld c,d
  ld d,$FF
  jr @sc
@sm:
  sub 8
  ld hl,bits
  rst $08
  xor 7
  ld e,a
@sc:
  ld a,(mute_d)
  cp d
  jr nz,@ss
  ld a,(mute_m)
  cp e
  jr nz,@ss
  ld a,(mute_x)
  cp c
  jr nz,@ss
  ld de,0
  ld c,d
@ss:
  ld a,d
  ld (mute_d),a
  ld a,e
  ld (mute_m),a
  ld a,c
  ld (mute_x),a
  jp all_dirty

; ------------------------------------------------------------
b_mix:
  sub 2
  ret c
  srl a
  ret c
  cp 11
  ret nc
  ld (tmp1),a
  call lane_label
  xor a
  ld (col),a
  ld a,(tmp1)
  ld c,a
  call mix_row
  xor 15
  ld b,a
  ld a,7
  call at_x
  ld a,b
  call puthex
  ld a,VU_COL
  call at_x
; 16 segmentos del vumetro C en HL
vu_put:
  push hl
  ld a,c
  call mix_row
  xor 15
  ld d,a                   ; D = columna de la perilla
  ld a,c
  ld hl,vu
  rst $08
  ld e,a                   ; E = nivel
  ld a,c
  ld hl,vpk
  rst $08
  dec a
  ld c,a                   ; C = columna del pico
  pop hl
  ld b,0
@l:
  ld a,b
  cp e
  ld a,VU_OFF
  jr nc,@off
  ld a,b                   ; 10 verdes, 4 amarillos, 2 rojos
  cp 10
  ld a,VU_OFF+1
  jr c,@st
  ld a,b
  cp 14
  ld a,VU_OFF+2
  jr c,@st
  inc a
  jr @st
@off:
  ld a,b
  cp c
  ld a,VU_OFF
  jr nz,@st
  ld a,VU_OFF+4
@st:
  ld (hl),a
  ld a,b
  cp d
  jr nz,@nk
  ld a,(hl)
  add a,5
  ld (hl),a
@nk:
  inc hl
  inc b
  bit 4,b
  jr z,@l
  ret

; ------------------------------------------------------------
; HL = nivel de la fila A del motor en la pantalla, o vdum si esta en la otra pagina
vin_at:
  ld hl,drpg
  cp 11
  jr c,@a
  sub 11
  bit 0,(hl)
  jr nz,@in
@no:
  ld hl,vdum
  ret
@a:
  bit 0,(hl)
  jr nz,@no
@in:
  ld hl,vin
  add a,l
  ld l,a
  ret nc
  inc h
  ret

; Balistica y cola de dibujo, una vez por cuadro
vu_frame:
  ld a,(scr)
  cp 6
  ret nz
  ld hl,vin
  ld b,11
  xor a
@c:
  ld (hl),a
  inc hl
  djnz @c
  ld a,(fm_on)
  or a
  jr nz,@fm
  call @nt
  ld a,(t_on)
  or a
  jr z,@bass
  jr @syn                  ; la bateria le quita el tono 3 al bajo
@nt:                       ; canales de ruido y de tono
  ld a,(n_on)
  or a
  jr z,@tt
  ld a,(n_lane)
  call vin_at
  ld a,(n_vol)
  ld (hl),a
@tt:
  ld a,(t_on)
  or a
  ret z
  ld a,(t_lane)
  call vin_at
  ld a,(t_vol)
@max:
  cp (hl)
  ret c
  ld (hl),a
  ret
@fm:                       ; en FM cada golpe tiene su canal: nivel del golpe, que cae solo
  ld hl,fm_lvl
  ld de,vin
  ld b,8
@d:
  ld a,(hl)
  ld (de),a
  or a
  jr z,@d0
  dec (hl)
@d0:
  inc hl
  inc de
  djnz @d
  ld a,(drpg)
  or a
  jr z,@bass
  ld hl,vin                ; la segunda pagina suena por los canales comunes
  ld b,8
@d1:
  ld (hl),0
  inc hl
  djnz @d1
  call @nt
  ld a,(x_on)
  or a
  jr z,@bass
  ld a,(x_lane)
  call vin_at
  ld a,(x_vol)
  call @max
@bass:
  ld a,(V0+VOL)
  ld (vin+8),a
@syn:
  ld a,(V1+VOL)
  ld (vin+9),a
  ld a,(V2+VOL)
  ld (vin+10),a
  ld ix,vin
  ld b,11
@l:
  ld a,(ix+0)
  or a
  jr z,@z
  inc a
@z:
  cp (ix+11)               ; vu
  jr z,@pk
  jr c,@fall
  ld (ix+11),a
  jr @ch
@fall:
  ld a,(frame)
  rra
  jr c,@pk
  dec (ix+11)
@ch:
  ld (ix+44),1             ; vdirty
@pk:
  ld a,(ix+11)
  cp (ix+22)               ; vpk
  jr c,@hold
  ld (ix+22),a
  ld (ix+33),30            ; vph
  jr @n
@hold:
  ld a,(ix+33)
  or a
  jr z,@drop
  dec (ix+33)
  jr @n
@drop:
  ld (ix+33),4             ; despues de la retencion baja un segmento cada 4 cuadros
  dec (ix+22)
  ld (ix+44),1
@n:
  inc ix
  djnz @l
  ; si este cuadro ya lleva lineas de texto, los vumetros esperan
  ld a,(lb0+1)
  ld hl,lb1+1
  or (hl)
  ret nz
  ld ix,vq
  ld iy,VBUF
  ld b,11
@q:
  ld hl,vscan
  dec (hl)
  jp p,@s
  ld (hl),10
@s:
  ld a,(hl)
  ld c,a
  ld hl,vdirty
  rst $08
  or a
  jr z,@nq
  ld (hl),0
  push bc
  ld a,c
  add a,a
  add a,2
  call row_addr
  ld a,l
  add a,VU_COL*2
  ld (ix+0),a
  ld (ix+1),h
  inc ix
  inc ix
  push iy
  pop hl
  call vu_put
  push hl
  pop iy
  pop bc
  ld hl,vq_n
  inc (hl)
  ld a,(hl)
  cp VQ
  ret nc
@nq:
  djnz @q
  ret

s_mixer:
  ld a,(cury+6)
  add a,a
  call times8
  add a,16
  ld d,a
  ld e,6
  ld c,5
  jp spr
