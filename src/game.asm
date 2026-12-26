; ============================================================
;  Bottle Shooter: las botellas caen al ritmo de la cancion
; ============================================================
NB = 8                     ; botellas en pantalla
NS = 9                     ; disparos
NP = 8                     ; chispas
K_POTION = 3               ; tipos: 1 clasica 2 vino 3 pocion 4 hielo 5 jarra 6 oro 7 bomba
K_ICE = 4
K_BOMB = 7
FIELD_TOP = 32
FLOOR = 160                ; y de una botella apoyada en el piso
MAXLEVEL = 10

.ram
g_mode:    .res 1          ; 0 menu, 1 Bottle Shooter, 3 resultado de la carrera, 4 ABOUT
g_trig:    .res 1          ; sonidos disparados (lo suma el motor de audio)
g_tmp:     .res 1
g_on:      .res 1
g_cool:    .res 1
g_vars:
g_over:    .res 1
g_combo:   .res 1
g_sclo:    .res 2          ; puntaje / 10
g_triple:  .res 1          ; en unidades de 2 cuadros
g_slow:    .res 1
g_slowc:   .res 1
g_shake:   .res 1
g_rot:     .res 1
g_new:     .res 1          ; record nuevo
b_k:       .res 8          ; botellas: campos en IX+0, +8, +16...
b_x:       .res 8
b_yl:      .res 8
b_yh:      .res 8
b_hp:      .res 8
b_fl:      .res 8
s_x:       .res 9          ; disparos: IX+0, +9, +18
s_dx:      .res 9
s_y:       .res 9
p_x:       .res 8          ; chispas: IX+0, +8...
p_vx:      .res 8
p_y:       .res 8
p_vy:      .res 8
p_t:       .res 8
g_varsend:
g_lives:   .res 1
g_level:   .res 1
g_mult:    .res 1
g_th:      .res 2          ; puntaje para el proximo nivel
g_x:       .res 1
g_lstep:   .res 1
BX = 8
BYL = 16
BYH = 24
BHP = 32
BFL = 40
.sram
.org $9900                 ; fuera de la cancion: cargar una demo no borra el record
g_bmag:    .res 2
g_best:    .res 2
.code

g_reset:
  ld hl,g_vars
  ld b,g_varsend-g_vars
  xor a
@c:
  ld (hl),a
  inc hl
  djnz @c
  ld (g_cool),a
  ld (g_trig),a
  ld (scrx),a
  inc a
  ld (g_on),a
  ld (g_level),a
  ld (g_mult),a
  ld a,3
  ld (g_lives),a
  ld hl,40                 ; nivel 2 a los 400 puntos
  ld (g_th),hl
  ld a,116
  ld (g_x),a
  ld a,(vis_step)
  ld (g_lstep),a
  ld hl,(g_bmag)
  ld de,$4247              ; "GB"
  or a
  sbc hl,de
  jr z,@ok
  ld (g_bmag),de
  ld hl,0
  ld (g_best),hl
@ok:
  jp all_dirty

hud_dirty:
  ld a,1
  ld (dirty+2),a
  ld (dirty+3),a
  ret

; ------------------------------------------------------------
; Un cuadro del juego
u_game:
  ld a,(g_on)
  or a
  jr z,g_reset
  ld a,(g_over)
  or a
  jr z,@play
  xor a
  ld (scrx),a
  call particles
  ld hl,g_cool             ; pausa corta para no reiniciar sin querer
  ld a,(hl)
  or a
  jr z,@r
  dec (hl)
  ret
@r:
  ld a,(new)
  rla
  ret nc
  jr g_reset
@play:
  ld hl,g_rot
  inc (hl)
  ; --- temblor
  ld hl,g_shake
  ld a,(hl)
  or a
  jr z,@sh
  dec (hl)
  and 1
  add a,a
@sh:
  ld (scrx),a
  ; --- canon
  ld a,(pad)
  ld c,a
  ld hl,g_x
  ld a,(hl)
  bit 0,c
  jr z,@nr
  cp 217
  jr nc,@nr
  add a,3
@nr:
  bit 1,c
  jr z,@nl
  cp 17
  jr c,@nl
  sub 3
@nl:
  ld (hl),a
  ; --- duracion de los poderes
  ld a,(g_rot)
  rra
  jr c,@tm
  ld hl,g_triple
  call dec0
  inc hl                   ; g_slow
  call dec0
@tm:
  ld hl,g_cool
  call dec0
  call spawn
  ; --- disparo: al pulsar 2, o en cada corchea si se mantiene
  ld a,(new)
  rla
  jr nc,@hold
  ld a,(g_cool)
  or a
  call z,fire
@hold:
  ld a,(vis_step)
  ld hl,g_lstep
  cp (hl)
  jr z,@nofire
  ld (hl),a
  rra
  jr c,@nofire
  ld a,(play)
  or a
  jr z,@nofire
  ld a,(pad)
  rla
  jr nc,@nofire
  ld a,(g_cool)
  or a
  call z,fire
@nofire:
  call shots
  call bottles
; las chispas siguen aunque el juego haya terminado
particles:
  ld ix,p_x
  ld b,NP
@l:
  ld a,(ix+32)
  or a
  jr z,@n
  dec (ix+32)
  ld a,(ix+0)
  add a,(ix+8)
  ld (ix+0),a
  ld a,(ix+16)
  add a,(ix+24)
  ld (ix+16),a
  ld a,(ix+32)
  and 3
  jr nz,@n
  inc (ix+24)              ; gravedad
@n:
  inc ix
  djnz @l
  ret
dec0:
  ld a,(hl)
  or a
  ret z
  dec (hl)
  ret

; ------------------------------------------------------------
; Cada paso con sonidos puede soltar una botella
spawn:
  ld hl,g_trig
  ld a,(hl)
  or a
  ret z
  ld (hl),0
  add a,4
  ld c,a
  call random
  and 15
  cp c
  ret nc
  ld a,(g_level)           ; mas botellas a la vez en niveles altos
  srl a
  add a,4
  cp NB
  jr c,@m
  ld a,NB
@m:
  ld b,a
  ld ix,b_k
@f:
  ld a,(ix+0)
  or a
  jr z,@new
  inc ix
  djnz @f
  ret
@new:
  call random2
  and 127
  ld hl,kind_cum
  ld c,1
@k:
  cp (hl)
  jr c,@kk
  inc hl
  inc c
  jr @k
@kk:
  ld (ix+0),c
  ld a,c
  ld hl,kind_hp-1
  rst $08
  ld (ix+BHP),a
  call random2
  ld hl,g_x
  xor (hl)
  cp 208
  jr c,@px
  sub 104
@px:
  add a,20
  ld (ix+BX),a
  ld (ix+BYH),FIELD_TOP
  ld (ix+BYL),0
  ld (ix+BFL),0
  ret

; dos sorteos seguidos, devuelve los 8 bits
random2:
  call random
  call random
  ld a,(rng)
  ret

fire:
  ld a,8
  ld (g_cool),a
  ld c,0
  call @one
  ld a,(g_triple)
  or a
  ret z
  ld c,$FE
  call @one
  ld c,2
@one:                      ; C = desvio lateral
  ld ix,s_x
  ld b,NS
@f:
  ld a,(ix+18)
  or a
  jr z,@put
  inc ix
  djnz @f
  ret
@put:
  ld (ix+9),c
  ld a,(g_x)
  add a,8
  ld (ix+0),a
  ld (ix+18),154
  ret

; ------------------------------------------------------------
shots:
  ld ix,s_x
  ld b,NS
@l:
  push bc
  ld a,(ix+18)
  or a
  jr z,@n
  sub 5
  cp FIELD_TOP
  jr c,@kill
  ld (ix+18),a
  ld e,a                   ; E = y
  ld a,(ix+0)
  add a,(ix+9)
  ld (ix+0),a
  ld d,a                   ; D = x
  cp 12
  jr c,@kill
  cp 240
  jr nc,@kill
  ld hl,b_k
  ld b,NB
@b:
  ld a,(hl)
  or a
  jr z,@bn
  push hl
  push bc
  ld bc,BX
  add hl,bc
  ld a,d
  sub (hl)
  add a,6
  cp 13
  jr nc,@no
  ld bc,BYH-BX
  add hl,bc
  ld a,e
  sub (hl)
  add a,6
  cp 22
@no:
  pop bc
  pop hl
  jr nc,@bn
  ld (ix+18),0
  push ix
  push hl
  pop ix
  call hit
  pop ix
  jr @n
@bn:
  inc hl
  djnz @b
  jr @n
@kill:
  ld (ix+18),0
@n:
  pop bc
  inc ix
  djnz @l
  ret

; Impacto en la botella IX
hit:
  ld (ix+BFL),6
  dec (ix+BHP)
  ld c,2
  jp nz,burst
  ld c,5
  call burst
  ld b,(ix+0)              ; B = tipo
  ld (ix+0),0
  call hud_dirty
  ld a,b
  cp K_BOMB
  jr nz,@good
  xor a
  ld (g_combo),a
  inc a
  ld (g_mult),a
  ld a,14
  ld (g_shake),a
  ld hl,g_lives
  dec (hl)
  jp z,g_end
  ret
@good:
  cp K_POTION
  jr nz,@g1
  ld hl,g_triple
  ld (hl),150
@g1:
  cp K_ICE
  jr nz,@g2
  ld hl,g_slow
  ld (hl),120
@g2:
  ld hl,g_combo
  inc (hl)
  jr nz,@cm
  dec (hl)
@cm:
  ; multiplicador = 1 + combo/5, hasta 8
  ld a,(hl)
  ld c,1
@d:
  sub 5
  jr c,@dd
  inc c
  bit 3,c
  jr z,@d
@dd:
  ld a,c
  ld (g_mult),a
  ld a,b
  ld hl,kind_pts-1
  rst $08
  ld e,a
  ld d,0
  ld hl,(g_sclo)
  ld b,c
@add:
  add hl,de
  jr nc,@nc
  ld hl,$FFFF              ; tope del puntaje
@nc:
  djnz @add
  ld (g_sclo),hl
  ; nivel: cada uno pide 400 puntos mas que el anterior
@lv:
  ld a,(g_level)
  cp MAXLEVEL
  ret nc
  ld hl,(g_sclo)
  ld de,(g_th)
  or a
  sbc hl,de
  ret c
  inc a
  ld (g_level),a
  ld b,a
  ex de,hl
  ld de,40
@th:
  add hl,de
  djnz @th
  ld (g_th),hl
  jr @lv

g_end:
  ld a,1
  ld (g_over),a
  ld a,40
  ld (g_cool),a
  xor a
  ld (scrx),a
  ld hl,(g_best)
  ld de,(g_sclo)
  or a
  sbc hl,de
  jr nc,msg_dirty
  ld (g_best),de
  inc a
  ld (g_new),a
msg_dirty:
  ld a,1
  ld (dirty+10),a
  ld (dirty+12),a
  ret

; C chispas desde la botella IX
burst:
  ld hl,p_t
  ld b,NP
@l:
  ld a,(hl)
  or a
  jr nz,@n
  ld (hl),20
  push hl
  push bc
  ld a,NP
  sub b
  ld c,a
  ld hl,spark_y
  rst $08
  ld b,a
  ld a,c
  ld hl,spark_x
  rst $08
  ld e,a
  ld a,c
  ld hl,p_x
  rst $08
  ld a,(ix+BX)
  ld (hl),a
  ld a,l
  add a,8
  ld l,a
  jr nc,@h1
  inc h
@h1:
  ld (hl),e                ; p_vx
  ld de,8
  add hl,de
  ld a,(ix+BYH)
  add a,4
  ld (hl),a                ; p_y
  add hl,de
  ld (hl),b                ; p_vy
  pop bc
  pop hl
  dec c
  ret z
@n:
  inc hl
  djnz @l
  ret

; ------------------------------------------------------------
bottles:
  ld a,(g_slow)            ; con hielo se mueven 1 de cada 3 cuadros
  or a
  jr z,@go
  ld hl,g_slowc
  inc (hl)
  ld a,(hl)
  cp 3
  ret c
  ld (hl),0
@go:
  ld ix,b_k
  ld b,NB
@l:
  ld a,(ix+BFL)
  or a
  jr z,@nf
  dec (ix+BFL)
@nf:
  ld a,(ix+0)
  or a
  jr z,@n
  ld c,a
  cp K_POTION              ; la pocion se balancea
  jr nz,@fall
  ld a,(g_rot)
  and 3
  jr nz,@fall
  bit 4,(ix+BYH)
  jr z,@lf
  inc (ix+BX)
  jr @fall
@lf:
  dec (ix+BX)
@fall:
  ld a,c                   ; velocidad = tabla[(tipo-1)*10 + nivel-1]
  dec a
  add a,a
  ld e,a
  add a,a
  add a,a
  add a,e
  ld hl,g_level
  add a,(hl)
  dec a
  ld hl,speeds
  rst $10
  ld e,(ix+BYL)
  ld d,(ix+BYH)
  add hl,de
  ld (ix+BYL),l
  ld (ix+BYH),h
  ld a,h
  cp FLOOR
  jr c,@n
  ld (ix+0),0
  ld a,c
  cp K_BOMB
  jr z,@n
  xor a
  ld (g_combo),a           ; se escapo una botella buena
  inc a
  ld (g_mult),a
  call hud_dirty
@n:
  inc ix
  djnz @l
  ret

; ------------------------------------------------------------
; Texto
b_game:
  ld c,a
  ld a,(g_mode)
  or a
  ld a,c
  jp z,b_gmenu
  ld a,(g_mode)
  cp 4
  ld a,c
  jp z,b_about
  ld a,(g_mode)
  cp 3
  ld a,c
  jp z,b_result
  call room_line
  ld a,c
  cp 2
  jr z,@score
  cp 3
  jr z,@lives
  cp 10
  jp z,@m1
  cp 12
  jp z,@m2
  cp 22
  ret nz
  ld a,2                   ; piso
  call at_x
  ld b,28
@fl:
  ld (hl),T_LINE
  inc hl
  djnz @fl
  ret
@score:
  ld de,t_score
  ld a,2
  call at_x
  call puts
  push de
  ld de,(g_sclo)
  call putscore
  pop de
  ld a,GRAY
  ld (col),a
  ld a,19
  call at_x
  call puts
  ld de,(g_best)
  jp putscore
@lives:
  ld de,t_lives
  ld a,2
  call at_x
  call puts
  ld a,RED
  ld (col),a
  ld a,(g_lives)
  call puthex
  xor a
  ld (col),a
  ld a,11
  call at_x
  call puts
  ld a,(g_level)
  call putdec
  ld a,(g_mult)
  cp 2
  ret c
  ld a,22
  call at_x
  call puts
  ld a,(g_mult)
  jp puthex
@m1:
  ld a,(g_over)
  or a
  jr nz,@show
  ld a,(play)
  or a
  ret nz
  ld a,2
  jr @show
@m2:
  ld a,GRAY
  ld (col),a
  ld a,(g_over)
  or a
  jr z,@idle
  ld a,(g_new)
  or a
  ld a,3
  jr z,@show
  ld a,5
  jr @show
@idle:
  ld a,(play)
  or a
  ret nz
  ld a,4
@show:
  ld de,t_gmsg
  call skipstr
  ld a,3
  call at_x
@sp:                       ; las letras tapan el cuarto con un cartel negro
  inc l
  ld a,(de)
  cp ' '
  jr nz,@txt
  inc de
  jr @sp
@txt:
  or a
  ret z
  dec l
  ld b,l
  ld (hl),0
  inc l
  call puts
  ld (hl),0
@at:
  set 6,l
  ld (hl),0
  res 6,l
  ld a,l
  cp b
  ret z
  dec l
  jr @at

; puntaje DE en decimal, mas un 0 final (se guarda dividido por 10)
putscore:
  push hl
  ex de,hl
  call digits
  pop hl
  ld de,dig
  ld b,5
@l:
  ld a,(de)
  inc de
  add a,'0'
  call putc
  djnz @l
  ld a,'0'
  jp putc

; HL -> cinco cifras en dig, la mas alta primero
digits:
  ld ix,dig
  ld iy,tens
  ld b,5
@d:
  ld e,(iy+0)
  ld d,(iy+1)
  inc iy
  inc iy
  ld a,$FF
@s:
  inc a
  or a
  sbc hl,de
  jr nc,@s
  add hl,de
  ld (ix+0),a
  inc ix
  djnz @d
  ret

; ------------------------------------------------------------
; Sprites
s_game:
  ld a,(g_mode)
  or a
  jp z,s_gmenu
  dec a
  ret nz
  ld a,(g_on)
  or a
  ret z
  ; canon
  ld a,(g_x)
  ld e,a
  ld d,164
  ld c,21
  ld a,(g_triple)
  or a
  jr z,@pc
  ld c,29
@pc:
  ld b,3
@c:
  call spr_adv
  inc c
  djnz @c
  ; botellas: el orden rota en cada cuadro porque el VDP dibuja 8 sprites por linea
  ld a,(g_rot)
  ld b,NB
@b:
  and NB-1
  push af
  ld hl,b_k
  rst $08
  push hl
  pop ix
  or a
  jr z,@bn
  bit 1,(ix+BFL)
  jr nz,@bn
  add a,a                  ; tile = 5 + tipo * 2
  add a,5
  ld c,a
  ld e,(ix+BX)
  ld d,(ix+BYH)
  call spr
  ld a,d
  add a,8
  ld d,a
  inc c
  call spr
@bn:
  pop af
  inc a
  djnz @b
  ; disparos
  ld ix,s_x
  ld bc,NS*256+24
@s:
  ld d,(ix+18)
  ld e,(ix+0)
  inc ix
  ld a,d
  or a
  call nz,spr
  djnz @s
  ; chispas
  ld ix,p_x
  ld b,NP
@p:
  ld a,(ix+32)
  or a
  jr z,@pn
  ld e,(ix+0)
  ld d,(ix+16)
  ld a,d
  cp 184                   ; Y = 208 cortaria la lista de sprites
  jr nc,@pn
  ld a,b
  and 3
  add a,25
  ld c,a
  call spr
@pn:
  inc ix
  djnz @p
  jp walker

; ------------------------------------------------------------
; Tablas.    clasica vino pocion hielo jarra oro bomba
kind_cum:  .byte 58, 78, 88, 97, 105, 109, 128
kind_hp:   .byte 1, 1, 1, 1, 3, 1, 1
kind_pts:  .byte 1, 2, 3, 2, 5, 10, 0      ; x10
spark_x:   .byte $FE, 2, $FF, 1, 0, $FE, 1, 2
spark_y:   .byte $FF, $FF, $FE, $FE, $FD, 0, $FF, $FE
tens:      .word 10000, 1000, 100, 10, 1
t_score:   .byte "SCORE ",0,"BEST ",0
t_lives:   .byte "LIVES ",0,"LEVEL ",0,"COMBO X",0
t_gmsg:    .byte 0,"       GAME OVER",0,"  PAUSE: PLAY THE SONG",0
           .byte "     2: PLAY AGAIN",0,"BOTTLES FALL TO THE BEAT",0
           .byte "NEW RECORD! 2: PLAY AGAIN",0
.ram
dig:       .res 5
.code
