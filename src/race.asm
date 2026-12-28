; ============================================================
;  Bottle Racer: carrera en perspectiva, esquivando botellas
;
;  La pista esta dibujada recta en dos tablas de nombres ($3800 y $3000). Cada 2 lineas
;  se cambia desplazamiento y tabla (curvas y movimiento) con la interrupcion de linea del VDP.
;  Hay dos juegos de tablas RBUF: uno se muestra mientras se prepara el otro.
; ============================================================
R_OBJ = 8                  ; 0-3 botellas, 4-5 arboles, 6-7 rivales
R_CARY = 84                ; y de la pista a la altura del auto
R_TOP = 88                 ; primera linea de la pista
R_FAR = $1F                ; distancia de aparicion (byte alto)
RK_GOLD = 3
RK_TREE = 4
RK_RIVAL = 5               ; 5 auto amarillo, 6 parlante, 7 auto verde

.ram
rmode:     .res 1          ; 1 = corriendo (pantalla completa)
rshow:     .res 1          ; byte alto de la tabla que se muestra
rastp:     .res 2          ; proximo tramo de la division
r_vars:
rcam:      .res 2          ; posicion en la pista
r_pxw:     .res 2          ; posicion lateral con signo 8.8, 0 = centro
r_px = r_pxw+1
r_spw:     .res 2          ; velocidad 0-80, 8.8
r_sp = r_spw+1
r_c:       .res 1          ; curva actual con signo, -15..15
r_ct:      .res 1          ; curva a la que se tiende
r_cd:      .res 1          ; largo que le queda al tramo
r_time:    .res 1
r_fr:      .res 1
r_stage:   .res 1
r_dist:    .res 2          ; hasta el control, en unidades de 256
r_sclo:    .res 2
r_turbo:   .res 1
r_inv:     .res 1
r_gap:     .res 1
r_tgap:    .res 1
r_side:    .res 1
r_new:     .res 1
r_rgap:    .res 1
r_beat:    .res 1
r_k:       .res R_OBJ      ; objetos: campos en IX+0, +8, +16...
r_zl:      .res R_OBJ
r_zh:      .res R_OBJ
r_y:       .res R_OBJ
r_lane:    .res R_OBJ
r_done:    .res R_OBJ
r_varsend:
r_dig:     .res 5
RZL = 8
RZH = 16
RY = 24
RLANE = 32
RDONE = 40
.sram
r_bmag:    .res 2
r_best:    .res 2
.code

; ------------------------------------------------------------
; Menu de juegos y resultado (pantallas de texto)
u_gmenu:
  ld a,(new)
  ld c,a
  and B_U+B_D
  jr z,@1
  ld hl,cury+5
  ld a,(hl)
  bit 2,c                  ; abajo suma 1, arriba 2, de 3 opciones
  jr nz,@dn
  inc a
@dn:
  inc a
  cp 3
  jr c,@st
  sub 3
@st:
  ld (hl),a
@1:
  bit 7,c
  ret z
  ld a,(cury+5)
  cp 1
  jr z,race_start
  jr c,@shoot
  ld a,4
  ld (g_mode),a
  jp all_dirty
@shoot:
  inc a
  ld (g_mode),a
  jp g_reset

u_result:
  ld hl,g_cool
  ld a,(hl)
  or a
  jr z,@1
  dec (hl)
  ret
@1:
  ld a,(new)
  rla
  jr c,race_start
  and $80                  ; B_B, corrido por rla
  ret z
to_menu:
  xor a
  ld (g_mode),a
  ld (scrx),a
  jp all_dirty

race_start:
  ld hl,r_vars
  ld b,r_varsend-r_vars
  xor a
@c:
  ld (hl),a
  inc hl
  djnz @c
  ld h,a
  ld l,a
  ld (scrxw),hl
  ld (g_trig),a
  inc a
  ld (r_stage),a
  ld a,50
  ld (r_time),a
  ld (r_fr),a
  ld a,6
  ld (r_cd),a              ; empieza en recta
  ld (r_gap),a
  ld a,2
  ld (r_tgap),a
  ld (r_rgap),a
  call race_dist
  call race_digits
  ld a,(play)
  or a
  call z,toggle_play
  ld a,1
  ld (rmode),a
  ld (palcur),a
  ld a,$FF
  ld (palq),a
  ld a,hi(RBUF)
  ld (rshow),a
  ; --- cargar la pantalla con el video apagado (el audio sigue en la interrupcion)
  ld a,1
  ld e,$A0
  call vreg
  ld a,4
  call rom_on
  ld hl,$4000
  call vaddr
  ld hl,$8000
  ld bc,R_TILES*32
  call vcopy
  call sram_on
  ld hl,r_bgpal
  ld de,r_spal
  call load_pal
  ld a,6
  ld e,$FB                 ; sprites en $0000
  call vreg
  xor a
  ld e,$26                 ; tapa la columna 0, que se ensucia al desplazar
  call vreg
  ld hl,$7800
  call vaddr
  ld hl,r_sky
  ld bc,704
  call vcopy
  ld hl,r_roada
  ld bc,832
  call vcopy
  ld hl,$7000              ; el cielo va en las dos: la division empieza una linea antes
  call vaddr
  ld hl,r_sky
  ld bc,704
  call vcopy
  ld hl,r_roadb
  ld bc,832
  call vcopy
  ld a,hi(RBUF)            ; una tabla valida para el primer cuadro
  jp race_tables

race_dist:
  ld hl,480
  ld (r_dist),hl
  ret

; vuelve a la pantalla de texto
race_quit:
  xor a
  ld (rmode),a
  ld (scrx),a
  ld (palcur),a
  ld (rastp+1),a
  ld e,$06                 ; sin interrupcion de linea antes de tocar la VRAM
  call vreg
  ld a,(raw)               ; que el boton 1 apretado no cuente como un toque
  ld (rawprev),a
  xor a
  ld (btap),a
  inc a
  ld e,$A0
  call vreg
  call text_gfx
  jp all_dirty

; ------------------------------------------------------------
; Un cuadro de carrera (reemplaza al bucle normal): prepara el proximo mientras la
; interrupcion de linea divide la pantalla del actual
race_frame:
  call read_pad
  ld a,(new)
  and B_ST
  call nz,toggle_play
  ld a,(raw)               ; abajo + 1: salir
  and B_D+B_B+B_A
  cp B_D+B_B
  jr z,@quit
  call race_logic
  ld a,(rmode)
  or a
  jr z,@hide               ; se acabo el tiempo
  ld a,(rshow)
  xor 1
  call race_tables
  call race_sprites
  ld a,1
  ld (nmi_ready),a
  jp main
@quit:
  xor a
  ld (g_mode),a
  call race_quit
@hide:
  xor a
  ld (oamn),a
  call spr_end
  jp main

; ------------------------------------------------------------
; Division de pantalla: interrupciones en las lineas 42 y 85, y de ahi en mas cada 2.
; El desplazamiento vale desde la linea siguiente; la tabla de nombres, desde ese momento
line_irq:
  push hl
  ld hl,(rastp)
  ld a,l
  cp R_N*2
  jr nc,@first
  inc l
  ld a,(hl)
  out (VCTRL),a
  ld a,$82
@set:
  out (VCTRL),a
  dec l
  ld a,(hl)
  out (VCTRL),a
  ld a,$88
  out (VCTRL),a
  inc l
  inc l
@x:
  ld (rastp),hl
  pop hl
  pop af
  ei
  ret
@first:
  inc a
  inc a
  jr nz,@end               ; $FE = la de la linea 42, que ya recargo el contador con 42
  ld l,a
  inc a
  out (VCTRL),a
  ld a,$8A
  out (VCTRL),a
  jr @x
@end:
  pop hl
  pop af
  ei
  ret

; prepara la division del cuadro que empieza (desde la interrupcion de cuadro)
race_split:
  ld a,(rshow)
  ld h,a
  ld l,$FE
  ld (rastp),hl
  ld a,(scrx)
  neg
  out (VCTRL),a
  ld a,$88
  out (VCTRL),a
  ld a,42
  out (VCTRL),a
  ld a,$8A
  out (VCTRL),a
  ld a,$36                 ; con interrupcion de linea y la columna 0 tapada
  out (VCTRL),a
  ld a,$80
  out (VCTRL),a
  ret

; ------------------------------------------------------------
; Tablas del cuadro en la pagina A: por tramo, desplazamiento = curva - camara lateral
; y tabla de nombres segun la franja que toca a esa profundidad
race_tables:
  push af
  ld a,(r_px)              ; pendiente por tramo = px * 1.25 / 256
  ld c,a
  sra a
  sra a
  add a,c
  ld e,a
  ld a,c                   ; el signo es el de px (px * 1.25 puede pasar de 127)
  rla
  sbc a,a
  ld d,a
  ld hl,0                  ; se acumula ya con el signo cambiado
  or a
  sbc hl,de
  ex de,hl
  ld hl,0
  exx
  ld a,(r_c)
  or a
  ld c,0                   ; C = 0 curva a la derecha
  jp p,@cp
  neg
  inc c
@cp:
  ld hl,r_cur
  rst $10                  ; HL = perfil de la curva
  ex (sp),hl               ; H = pagina guardada con push af
  ld d,h
  pop hl
  ld e,0                   ; DE = tabla que se escribe
  ld a,(rcam)
  ld ixl,a
  ld ixh,R_N
  ld a,c
  or a
  ld bc,r_ztab
  jr nz,@left
@r:
  exx
  add hl,de
  ld a,h
  exx
  add a,(hl)
  inc hl
  ld (de),a
  inc e
  ld a,(bc)
  inc bc
  add a,ixl
  rlca
  rlca
  or $FD                   ; $FF = tabla en $3800, $FD = en $3000
  ld (de),a
  inc e
  dec ixh
  jr nz,@r
  ret
@left:
  exx
  add hl,de
  ld a,h
  exx
  sub (hl)
  inc hl
  ld (de),a
  inc e
  ld a,(bc)
  inc bc
  add a,ixl
  rlca
  rlca
  or $FD
  ld (de),a
  inc e
  dec ixh
  jr nz,@left
  ret

; ------------------------------------------------------------
race_logic:
  ; --- reloj
  ld hl,r_fr
  dec (hl)
  jr nz,@tok
  ld (hl),60               ; siempre 60 cuadros: a 50 Hz todo va igual de lento, auto y reloj
  ld hl,r_time
  dec (hl)
  jp z,race_end
@tok:
  ld hl,r_inv
  call dec0
  ; --- velocidad: HL = 8.8, C = maxima
  ld hl,(r_spw)
  ld c,63
  ld a,(r_turbo)
  or a
  jr z,@nt
  dec a
  ld (r_turbo),a
  ld c,80
  ld de,160
  add hl,de
@nt:
  ld a,(r_px)              ; fuera de la pista
  or a
  jp p,@ab
  neg
@ab:
  cp 68
  jr c,@onr
  ld a,h
  cp 28
  jr c,@onr
  dec h
@onr:
  ld a,(pad)
  ld b,a
  ld de,220
  bit 6,b
  jr nz,@slow
  ld de,52
  bit 7,b
  jr nz,@gas
  ld de,40
@slow:
  or a
  sbc hl,de
  jr nc,@cap
  ld hl,0
  jr @cap
@gas:
  add hl,de
@cap:
  ld a,c
  cp h
  jr nc,@spok
  dec h
@spok:
  ld (r_spw),hl
  ; --- avanzar
  ld a,(rcam)
  add a,h
  ld (rcam),a
  jr nc,@nwrap
  ld hl,rcam+1
  inc (hl)
  call race_unit
@nwrap:
  ; --- fuerza de la curva = |c| * velocidad / 4
  ld hl,0
  ld a,(r_sp)
  ld e,a
  ld d,0
  ld a,(r_c)
  ld c,a
  or a
  jr z,@steer
  jp p,@pp
  neg
@pp:
  ld b,a
@mu:
  add hl,de
  djnz @mu
  srl h
  rr l
  srl h
  rr l
  ex de,hl
  ld hl,(r_pxw)
  or a
  bit 7,c
  jr nz,@cl
  sbc hl,de                ; a la derecha: empuja a la izquierda, el horizonte corre
  ld (r_pxw),hl
  ld hl,(scrxw)
  add hl,de
  jr @hz
@cl:
  add hl,de
  ld (r_pxw),hl
  ld hl,(scrxw)
  or a
  sbc hl,de
@hz:
  ld (scrxw),hl
@steer:
  ld c,0
  ld a,(r_sp)
  or a
  jr z,@st0
  inc c
  cp 20
  jr c,@st0
  inc c
@st0:
  ld a,(pad)
  ld b,a
  ld a,(r_px)
  bit 0,b
  jr z,@nr
  add a,c
@nr:
  bit 1,b
  jr z,@nl
  sub c
@nl:
  or a                     ; limites -88..88
  jp m,@neg
  cp 89
  jr c,@lim
  ld a,88
  jr @lim
@neg:
  cp 168
  jr nc,@lim
  ld a,168
@lim:
  ld (r_px),a

  ; --- objetos
  ld ix,r_k
  ld b,R_OBJ
@o:
  push bc
  ld a,(ix+0)
  or a
  call nz,race_obj
  pop bc
  inc ix
  djnz @o

  ; --- aparicion de botellas, con un sonido de la cancion si esta sonando
  ld a,(r_gap)
  or a
  jr nz,@nog
  ld a,(play)
  or a
  jr z,@sp
  ld a,(g_trig)
  or a
  jr z,@nog
@sp:
  call race_spawn
@nog:
  xor a
  ld (g_trig),a
  ret

; mueve el objeto IX (tipo en A)
race_obj:
  ld l,(ix+RZL)
  ld h,(ix+RZH)
  cp RK_RIVAL
  jr c,@still
  push hl                  ; los rivales tambien avanzan
  ld hl,r_rsp-RK_RIVAL
  rst $08
  pop hl
  ld e,a
  ld d,0
  add hl,de
  ld (ix+RZL),l
  ld (ix+RZH),h
@still:
  ld de,(rcam)
  or a
  sbc hl,de                ; HL = distancia
  ld a,h
  cp $20
  jr nc,@far
  cp 8
  jr nc,@mid
  add hl,hl                ; cerca: distancia / 8
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ld a,h
  ld hl,r_near
  jr @y0
@mid:
  add hl,hl                ; lejos: distancia / 32
  add hl,hl
  add hl,hl
  ld a,h
  sub 64
  ld hl,r_far
@y0:
  rst $08
  jr @y
@far:
  cp $F0                   ; ya paso
  jr nc,@gone
  cp $28                   ; un rival que se escapo
  jr nc,@lost
  ld (ix+RY),254           ; todavia no se ve
  ret
@lost:
  ld (ix+0),0
  ret
@gone:
  ld a,255
@y:
  ld (ix+RY),a
  cp R_CARY
  jr nc,@near
  cp 72                    ; se volvio a adelantar: puede chocar de nuevo
  ret nc
  ld (ix+RDONE),0
  ret
@near:
  cp 254
  ret z
  ld a,(ix+RDONE)
  or a
  jr nz,@passed
  ld (ix+RDONE),1
  call race_touch
@passed:
  ld a,(ix+RY)
  cp 104
  ret c
  ld (ix+0),0
  ret

; El objeto IX llego a la altura del auto
race_touch:
  ld a,(ix+0)
  cp RK_TREE
  ret z
  ld a,(ix+RLANE)
  ld hl,r_lanecar
  rst $08
  ld hl,r_px
  sub (hl)
  jp p,@a
  neg
@a:
  ld c,a
  ld b,18                  ; ancho del choque
  ld a,(ix+0)
  cp RK_RIVAL
  jr c,@w
  ld b,22
@w:
  ld a,c
  cp b
  ld a,(ix+0)
  jr nc,@miss
  cp RK_GOLD
  jr z,@gold
  ld b,a
  ld a,(r_inv)
  or a
  ret nz
  ld a,b
  ld hl,r_sp
  cp RK_RIVAL
  jr c,@bottle
  ld a,20                  ; choque con un rival: sigue su camino y tu quedas atras
  cp (hl)
  jr nc,@hit
  ld (hl),a
  jr @hit
@bottle:
  ld (ix+0),0              ; choque: se rompe la botella y se pierde velocidad
  srl (hl)
  srl (hl)
@hit:
  xor a
  ld (r_turbo),a
  ld a,70
  ld (r_inv),a
  ld a,1
  ld (pv_req),a
  ret
@gold:
  ld (ix+0),0
  ld a,150
  ld (r_turbo),a
  ld a,6
  ld (pv_req),a
  ld a,10
  jr race_score
@miss:
  cp RK_GOLD
  ret z
  cp RK_RIVAL
  ld a,1                   ; esquivada
  jr c,race_score
  ld a,5                   ; rival adelantado
race_score:
  ld hl,(r_sclo)
  add a,l
  ld l,a
  jr nc,@n
  inc h
@n:
  ld (r_sclo),hl
; cifras del puntaje (solo cuando cambia)
race_digits:
  push ix
  ld hl,(r_sclo)
  call digits
  pop ix
  ld hl,dig
  ld de,r_dig
  ld bc,5
  ldir
  ret

; Cada 256 unidades de pista
race_unit:
  ld hl,r_gap
  call dec0
  ld hl,r_rgap
  dec (hl)
  call z,race_rival
  ld hl,r_tgap
  dec (hl)
  jr nz,@tr
  ld (hl),4
  ld a,(r_side)
  xor 1
  ld (r_side),a
  ld ix,r_k+4
  jr z,@s0
  inc ix
@s0:
  ld b,a
  ld a,(ix+0)
  or a
  jr nz,@tr
  ld (ix+0),RK_TREE
  ld a,b
  add a,5
  call race_put
@tr:
  ; la curva se acerca de a uno a su valor
  ld a,(r_ct)
  ld hl,r_c
  sub (hl)
  jr z,@seg
  jp m,@cdn
  inc (hl)
  jr @seg
@cdn:
  dec (hl)
@seg:
  ld hl,r_cd
  dec (hl)
  jr nz,@dist
  call random2
  and 15
  add a,14                 ; largo 14-29
  ld (r_cd),a
  ld a,(r_stage)           ; curvas mas cerradas en cada etapa: 6, 8, 10... 15
  add a,a
  add a,4
  cp 15
  jr c,@mx
  ld a,15
@mx:
  ld c,a
  call random2
  ld b,a
  and 15
  cp c
  jr c,@ok
  xor a                    ; las que se pasan son rectas
@ok:
  bit 6,b
  jr z,@pos
  neg
@pos:
  ld (r_ct),a
@dist:
  ld hl,(r_dist)
  dec hl
  ld (r_dist),hl
  ld a,h
  or l
  jr z,@check
  ld a,l                   ; 10 puntos cada tanto por avanzar
  and 7
  ret nz
  inc a
  jr race_score
@check:
  ; punto de control: tiempo extra, nuevo paisaje
  ld hl,r_stage
  inc (hl)
  call race_dist
  ld a,(r_stage)
  cp 8
  jr c,@tb
  ld a,8
@tb:
  ld hl,r_bonus-2
  rst $08
  ld hl,r_time
  add a,(hl)
  cp 99
  jr c,@t
  ld a,99
@t:
  ld (hl),a
  ld a,(r_stage)
@m3:
  cp 4
  jr c,@pl
  sub 3
  jr @m3
@pl:
  ld (palcur),a
  ld (palq),a
  ld a,4
  ld (pv_req),a
  ld a,50
  jp race_score

; un rival nuevo, si hay lugar
race_rival:
  ld (hl),12
  ld ix,r_k+6
  ld a,(ix+0)
  or a
  jr z,@put
  inc ix
  ld a,(ix+0)
  or a
  ret nz
@put:
  call random2
  and 3
  ld hl,r_rkind
  rst $08
  ld (ix+0),a
  jr rnd_lane

race_spawn:
  ld ix,r_k
  ld b,4
@f:
  ld a,(ix+0)
  or a
  jr z,@put
  inc ix
  djnz @f
  ret
@put:
  call random2
  and 15
  ld hl,r_kinds
  rst $08
  ld (ix+0),a
  ld a,(r_stage)
  cp 8
  jr c,@g
  ld a,8
@g:
  ld hl,r_gaps-1
  rst $08
  ld (r_gap),a
rnd_lane:
  call random2
  ld hl,frame
  xor (hl)
  and 7
  ld hl,r_lanes
  rst $08

; coloca el objeto IX en el carril A, al fondo
race_put:
  ld (ix+RLANE),a
  ld (ix+RDONE),0
  ld (ix+RY),254
  ld hl,(rcam)
  ld (ix+RZL),l
  ld a,h
  add a,R_FAR
  ld (ix+RZH),a
  ret

; fin: vuelve al texto con el resultado
race_end:
  ld a,3
  ld (g_mode),a
  ld a,40
  ld (g_cool),a
  call race_best
  ld hl,(r_best)
  ld de,(r_sclo)
  or a
  sbc hl,de
  jr nc,@x
  ld (r_best),de
  ld a,1
  ld (r_new),a
@x:
  jp race_quit

; inicializa el record la primera vez
race_best:
  ld hl,(r_bmag)
  ld de,$4352              ; "RC"
  or a
  sbc hl,de
  ret z
  ld (r_bmag),de
  ld hl,0
  ld (r_best),hl
  ret

; ------------------------------------------------------------
race_sprites:
  ld a,(play)              ; golpe del parlante: el primer paso de cada negra
  or a
  jr z,@nb
  ld a,(vis_step)
  and 3
  ld a,0
  jr nz,@nb
  ld a,4
@nb:
  ld (r_beat),a
  ; --- tablero, siempre en los sprites 0-13: una fila en cada cuadro
  ld a,(frame)
  rra
  ld a,8
  jr c,@row2
  xor a
  ld (oamn),a
  ld de,8*256+24
  ld c,11
  call spr_adv
  ld a,(r_time)
  call two_digits
  ld e,96
  ld a,(r_stage)           ; entran 8 sprites por linea: desde la 10, sin bandera
  cp 10
  jr nc,@s2
  ld c,12
  call spr_adv
  ld a,(r_stage)
  call digit
  jr @sp
@s2:
  call two_digits
@sp:
  ld e,200
  ld a,(r_sp)              ; km/h = velocidad x 3
  ld b,a
  add a,a
  add a,b
  ld b,$FF
@h:
  inc b
  sub 100
  jr nc,@h
  add a,100
  push af
  ld a,b
  call digit
  pop af
  call two_digits
  jr @hud
@row2:
  ld (oamn),a
  ld de,20*256+184
  ld hl,r_dig
  ld b,5
@sc:
  ld a,(hl)
  inc hl
  call digit
  djnz @sc
  xor a
  call digit
@hud:
  ld a,14
  ld (oamn),a
  ; --- auto, 4 x 3 tiles
  ld a,(r_inv)
  and 4
  jr nz,@objs
  ld a,(rshow)             ; centro = 128 + px + desplazamiento del tramo
  xor 1
  ld h,a
  ld l,R_CARY/2*2
  ld a,(r_px)
  add a,112
  add a,(hl)
  ld e,a
  ld d,154
  ld bc,3*256+R_CAR
  ld l,4
  call spr_block
@objs:
  ld ix,r_k
  ld b,R_OBJ
@o:
  push bc
  ld a,(ix+0)
  or a
  jr z,@on
  ld a,(ix+RY)
  cp 104
  call c,draw_obj
@on:
  pop bc
  inc ix
  djnz @o
  jp spr_end

two_digits:
  ld b,$FF
@t:
  inc b
  sub 10
  jr nc,@t
  add a,10
  push af
  ld a,b
  call digit
  pop af
digit:
  inc a
  ld c,a
  jp spr_adv

; objeto IX con su base en la linea A de la pista
draw_obj:
  ld b,a                   ; B = linea
  ld hl,r_szy              ; C = tamano segun la distancia
  ld c,0
@sz:
  cp (hl)
  jr c,@szok
  inc hl
  inc c
  jr @sz
@szok:
  ld a,(ix+0)
  ld hl,r_kcls-1
  rst $08
  add a,c
  ld c,a
  ld a,(ix+0)
  cp RK_RIVAL+1            ; el parlante salta con el golpe
  jr nz,@ns
  ld a,(r_beat)
  add a,c
  ld c,a
@ns:                       ; C = clase + tamano
  ; centro = 128 + carril(tramo) + desplazamiento(tramo), en 16 bits
  ld a,(ix+RLANE)
  ld hl,r_lan
  rst $10
  ld a,b
  srl a
  rst $08
  ld e,a
  rla
  sbc a,a
  ld d,a
  ld a,(rshow)
  xor 1
  ld h,a
  ld a,b
  and $FE
  ld l,a
  ld a,(hl)
  ld l,a
  rla
  sbc a,a
  ld h,a
  add hl,de
  ld de,128
  add hl,de
  ld a,h
  or a
  ret nz                   ; fuera de la pantalla
  ld a,l
  cp 12
  ret c
  cp 244
  ret nc
  ld e,a
  ld a,c
  ld hl,r_szc
  rst $08
  ld d,a
  ld a,e
  sub d                    ; mitad del ancho
  ld e,a
  ld a,c
  ld hl,r_szh
  rst $08
  ld d,a
  ld a,b
  add a,R_TOP-1
  sub d
  ld d,a
  ld a,c
  ld hl,r_szr
  rst $08
  ld b,a                   ; B = filas
  ld a,c
  ld hl,r_szw
  rst $08
  ld l,a                   ; L = columnas
  push hl
  ld a,c
  ld hl,r_objb
  rst $08
  pop hl
  ld c,a                   ; C = tile

; bloque de B filas por L columnas desde el tile C, en E,D
spr_block:
  dec d
@row:
  push bc
  push de
  ld b,l                   ; B = columnas
  ld a,(oamn)
  ld h,a
  add a,l
  cp 65
  jr nc,@full
  ld (oamn),a
  push hl
  ld l,h
  ld h,hi(SATY)
  ld a,b
@y:
  ld (hl),d
  inc l
  djnz @y
  ld b,a
  ld a,l
  sub b
  add a,a
  or $80
  ld l,a
@cl:
  ld (hl),e
  inc l
  ld (hl),c
  inc l
  inc c
  ld a,e
  add a,8
  ld e,a
  djnz @cl
  pop hl
  ld a,c
  pop de
  pop bc
  ld c,a
  ld a,d
  add a,8
  ld d,a
  djnz @row
  ret
@full:
  pop de
  pop bc
  ret

; ------------------------------------------------------------
; Texto del menu y del resultado
b_gmenu:
  ld hl,gm_row
  ld de,t_gmenu
  jr rows_text
b_about:
  ld hl,ab_row
  ld de,t_about
; textos en la columna 5: HL = pares (fila, color) terminados en 0, DE = textos
rows_text:
  ld c,a
  ld b,0
@f:
  ld a,(hl)
  inc hl
  or a
  ret z
  cp c
  jr z,@t
  inc hl
  inc b
  jr @f
@t:
  ld a,(hl)
  ld (col),a
  ld a,b
  call skipstr
  ld a,5
  call at_x
  jp puts

b_result:
  ld de,t_result
  sub 5
  ret c
  jr z,@over
  sub 3
  jr z,@score
  sub 2
  jr z,@best
  sub 2
  jr z,@stage
  sub 3
  ret nz
  ld a,(r_new)
  or a
  ret z
  ld a,RED
  ld (col),a
  ld a,4
  call skipstr
  ld a,10
  call at_x
  jp puts
@over:
  ld a,RED
  ld (col),a
  ld a,11
  call at_x
  jp puts
@score:
  ld a,1
  call @lab
  ld de,(r_sclo)
  jp putscore
@best:
  ld a,2
  call @lab
  ld de,(r_best)
  jp putscore
@stage:
  ld a,3
  call @lab
  ld a,(r_stage)
  jp putdec
@lab:
  call skipstr
  ld a,8
  call at_x
  jp puts

s_gmenu:
  ld a,(cury+5)
  rrca
  rrca
  rrca                     ; * 32
  add a,56
  ld d,a
  ld e,24
  ld c,5
  jp spr

; ------------------------------------------------------------
r_bonus:   .byte 42, 40, 38, 37, 36, 35, 34
r_gaps:    .byte 7, 6, 5, 5, 4, 4, 3, 3
r_kinds:   .byte 1,2,1,2,1,2,1,2,1,2,1,2,1,2,3,3
r_lanes:   .byte 0,1,2,3,4,1,2,3
r_lanecar: .byte $D2, $E9, 0, 23, 46, 0, 0       ; posicion lateral de cada carril junto al auto
r_kcls:    .byte 0, 4, 8, 12, 16, 20, 28         ; verde, vino, oro, arbol, auto, parlante, auto verde
r_rsp:     .byte 44, 36, 40           ; el auto va a 63
r_rkind:   .byte 5, 6, 7, 6
r_szy:     .byte 14, 34, 62, 255
gm_row:    .byte 4,GRAY, 7,WHITE, 8,GRAY, 11,WHITE, 12,GRAY, 15,WHITE, 16,GRAY, 0
ab_row:    .byte 5,RED, 6,GRAY, 8,WHITE, 9,GRAY, 12,RED, 13,WHITE, 14,WHITE, 17,RED, 18,WHITE, 19,WHITE, 0
t_about:   .byte "BOTTLE BEATS",0,"SMS EDITION 1.4",0,"DANUBIO RODRIGUEZ",0,"2026",0
           .byte "DONATE",0,"PAYPAL.COM/PAYPALME/",0,"DNBSTARTREK",0,"GITHUB",0,"GITHUB.COM/DEENBEE/",0,"BOTTLEBEATS_SMS",0
t_gmenu:   .byte "CHOOSE A GAME",0,"BOTTLE SHOOTER",0,"SHOOT TO THE BEAT",0
           .byte "BOTTLE RACER",0,"DODGE THE BOTTLES",0,"ABOUT",0,"CREDITS, DONATE AND GITHUB",0
t_result:  .byte "TIME UP",0,"SCORE  ",0,"BEST   ",0,"STAGE  ",0,"NEW RECORD!",0
