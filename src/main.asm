; ============================================================
;  BOTTLE BEATS SMS  -  secuenciador + tracker para Sega Master System
;  Z80, VDP en modo 4 (192 lineas), PSG SN76489
;  Mapper de Sega: 32 KB fijos, slot 2 = RAM con bateria (u otro banco al cargar)
; ============================================================

; puertos
PSG = $7F
VCOUNT = $7E
VDATA = $BE
VCTRL = $BF
JOY = $DC
MAPCTL = $FFFC
MAPSLOT2 = $FFFF

; botones (mismos bits que en la version NES). A = boton 2, B = boton 1.
; SEL es la capa que se abre al mantener 1 y pulsar 2. ST = pausa, o esa capa sin usar la cruceta
B_A = $80
B_B = $40
B_SEL = $20
B_ST = $10
B_U = $08
B_D = $04
B_L = $02
B_R = $01

; colores de texto (desplazamiento de tile)
WHITE = 0
GRAY = 64
RED = 128

; efectos
FX_ARP = 1
FX_SLD = 2
FX_VIB = 3
FX_RTG = 4
FX_PRB = 5
FX_WAV = 6
FX_RND = 7
FX_CUT = 8

; NDEMOS lo pone build.py. En DEMO, cury+4: 0 a NDEMOS-1 las demos, NDEMOS la cancion vacia y NDEMOS+1 SOUND CHIP
PATSIZE = 176
ROWS = 24

.ram
SATY:      .res 128        ; y de cada sprite (64) y relleno
SATX:      .res 128        ; x, tile
LBUF:      .res 128        ; dos lineas de 32 tiles y, 64 mas adelante, sus atributos
.align 256
RBUF:      .res 512        ; carrera: dos tablas de tramos (desplazamiento, tabla de nombres)
VBUF:      .res 96         ; vumetros en cola
.align 256
tmpat:     .res 256        ; paso intermedio al copiar de ROM a la RAM con bateria
SIG:       .res 2          ; firma de la version, siempre en el mismo lugar

nmi_ready: .res 1
frame:     .res 1
pausereq:  .res 1
mapctl:    .res 1
region:    .res 1          ; 0 NTSC 60 Hz, 1 PAL 50 Hz
base:      .res 2          ; cuadros por segundo x 15
pertab:    .res 2          ; tabla de periodos para esta consola

play:      .res 1          ; 0 parado, 1 patron, 2 cancion
cur_pat:   .res 1
mute_d:    .res 1          ; silencio de las 8 filas de bateria
mute_m:    .res 1          ; silencio de bajo/synth1/synth2
mute_x:    .res 1          ; silencio de las filas de la segunda pagina
drpg:      .res 1          ; pagina de bateria que se ve en SEQ y MIX
vis_step:  .res 1
vis_pat:   .res 1
vis_pos:   .res 1

ptr:       .res 2
tmp0:      .res 1
tmp1:      .res 1
tmp2:      .res 1
tmp3:      .res 1
col:       .res 1
raw:       .res 1
rawprev:   .res 1
btap:      .res 1
selm:      .res 1          ; capa 1+2: 0 no, 1 abierta, 2 abierta y ya usada
pad:       .res 1
padprev:   .res 1
new:       .res 1
rep:       .res 1
scr:       .res 1          ; 0 SEQ 1 TRK 2 SYN 3 SONG 4 DEMO 5 GAME 6 MIX
dscan:     .res 1
line:      .res 1
lbase:     .res 2
lb0:       .res 2          ; direcciones de las lineas pendientes, 0 = nada
lb1:       .res 2
oamn:      .res 1
confirm:   .res 1
wasplay:   .res 1
helpalt:   .res 1
toolmsg:   .res 1
scrxw:     .res 2          ; desplazamiento horizontal 8.8
scrx = scrxw+1
palq:      .res 1          ; paleta pendiente, $FF ninguna
palcur:    .res 1
dirty:     .res ROWS
curx:      .res 8
cury:      .res 8
last_note: .res 3
last_inst: .res 3
clip_ok:   .res 1
dnum:      .res 1          ; patrones de esa demo
dbank:     .res 1          ; banco de la demo que se carga
trkbar:    .res 1          ; TRK: paso con la linea activa, $FF ninguno

.sram
s_magic:   .res 4
s_bpm:     .res 1
s_swing:   .res 1
s_len:     .res 1
s_pad:     .res 1
s_name:    .res 8
s_inst0:   .res 64         ; instrumentos 0-7 como vienen en la cabecera (ver s_inst)
s_plen:    .res 32         ; pasos de cada patron
s_mix:     .res 11         ; atenuacion de cada pista, 0 = volumen maximo
           .res 5
s_order:   .res 128
s_pat:     .res 5632       ; 32 patrones x 176 bytes
clip:      .res 176
.org $9912                 ; despues de los records y la opcion de sonido
i_mag:     .res 2
.org $9920
s_inst:    .res 128        ; 16 instrumentos x 8 parametros
; segunda pagina de bateria. Todo sigue en los primeros 8 KB, por si el cartucho trae solo eso
s_mix2:    .res 8          ; atenuacion de sus filas
x_mag:     .res 2          ; "P2": estos datos valen
.org $9A00
s_pat2:    .res 1024       ; 32 patrones x (16 pasos + 16 acentos)
clip2:     .res 32

.code
.org $0000
reset:
  di
  im 1
  jp start
.org $0008                 ; A = tabla HL [A]
rst8:
  add a,l
  ld l,a
  adc a,h
  sub l
  ld h,a
  ld a,(hl)
  ret
.org $0010                 ; HL = tabla de palabras HL [A] (usa A)
  add a,a
  rst $08
  inc hl
  ld h,(hl)
  ld l,a
  ret
.org $0038
  jp irq
.org $0066                 ; boton PAUSE de la consola
  push af
  ld a,1
  ld (pausereq),a
  pop af
  retn

; ------------------------------------------------------------
;  Arranque
; ------------------------------------------------------------
start:
  ld sp,$DFF0
  xor a
  ld (MAPCTL),a
  ld ($FFFD),a
  inc a
  ld ($FFFE),a
  ld a,$9F                 ; PSG en silencio
  out (PSG),a
  ld a,$BF
  out (PSG),a
  ld a,$DF
  out (PSG),a
  ld a,$FF
  out (PSG),a
  ld hl,$C000
  ld de,$C001
  ld bc,$1FEA
  ld (hl),0
  ldir
  ld a,8
  ld (mapctl),a
  ld (MAPCTL),a
  ld hl,BUILD              ; firma de esta version (ver irq)
  ld (SIG),hl
  ld hl,vdpinit
  ld bc,22*256+VCTRL
  otir
  call detect
  call fm_detect
  call splash
  call text_gfx
  ; variables
  ld a,$FF
  ld (palq),a
  ld (pv_req),a
  ld (lastnz),a
  ld (trkbar),a
  ld (g_room),a
  ld a,$D0                 ; sin sprites
  ld (SATY),a
  ld a,$5A
  ld (rng),a
  ld hl,defnote
  ld de,last_note
  ld bc,6
  ldir
  ld hl,voice_init
  ld de,V0
  ld bc,3*VSIZE
  ldir
  call race_best
  ; cancion guardada?
  ld hl,magic
  ld de,s_magic
  ld b,4
@mg:
  ld a,(de)
  cp (hl)
  jr nz,@nosong
  inc hl
  inc de
  djnz @mg
  ld hl,(i_mag)            ; guardada antes de la 1.2: solo tiene 8 instrumentos
  ld de,$3631              ; "16"
  or a
  sbc hl,de
  call nz,inst_init
  ld hl,(x_mag)            ; guardada antes de la 1.4: sin segunda pagina de bateria
  ld de,$3250              ; "P2"
  or a
  sbc hl,de
  call nz,ext_clear
  jr @ok
@nosong:
  xor a
  call load_demo
@ok:
  call all_dirty
  in a,(VCTRL)             ; descarta el aviso acumulado: si no, interrumpe a mitad de cuadro
  ld a,$A0                 ; interrupcion de cuadro, pantalla apagada hasta el primer dibujo
  out (VCTRL),a
  ld a,$81
  out (VCTRL),a
  ei
  jp main

vdpinit:
  .byte $06,$80, $80,$81, $FF,$82, $FF,$83, $FF,$84, $FF,$85, $FF,$86, $00,$87, $00,$88, $00,$89, $FF,$8A

; Mide cuanto dura un cuadro: 262 lineas en NTSC, 313 en PAL
detect:
  in a,(VCTRL)
  call @cnt                ; sincroniza
@again:
  call @cnt                ; vueltas de 33 ciclos: 1810 NTSC, 2163 PAL
  ld a,h
  cp 9                     ; leer el estado justo al cambiar puede perder un cuadro
  jr nc,@again
  ld de,1985
  or a
  sbc hl,de
  ld a,0
  ld hl,BASE_NTSC
  ld de,per_ntsc
  jr c,@set
  inc a
  ld hl,BASE_PAL
  ld de,per_pal
@set:
  ld (region),a
  ld (base),hl
  ld (pertab),de
  ret
@cnt:
  ld hl,0
@w:
  inc hl
  in a,(VCTRL)
  rla
  jr nc,@w
  ret

; ------------------------------------------------------------
;  VDP
; ------------------------------------------------------------
; direccion de escritura HL (con $4000 ya sumado, $C000 para la paleta)
vaddr:
  di
  ld a,l
  out (VCTRL),a
  ld a,h
  out (VCTRL),a
  ei
  ret

; Copia BC bytes de HL a la VRAM ya direccionada. Con la pantalla apagada
vcopy:
  ld a,(hl)
  out (VDATA),a
  inc hl
  dec bc
  ld a,b
  or c
  jr nz,vcopy
  ret

; registro A con valor E
vreg:
  di
  push af
  ld a,e
  out (VCTRL),a
  pop af
  or $80
  out (VCTRL),a
  ei
  ret

; pone el banco A de ROM en el slot 2. El motor de audio lo cambia solo mientras trabaja
rom_on:
  ld (MAPSLOT2),a
  xor a
map_set:
  ld (mapctl),a
  ld (MAPCTL),a
  ret

sram_on:
  ld a,8
  jr map_set

; tiles, paletas y pantalla vacia para los modos de texto
text_gfx:
  ld a,3
  call rom_on
  ld hl,$4000
  call vaddr
  ld hl,$8000
  ld bc,UI_BG
  call vcopy
  ld hl,$6000
  call vaddr
  ld hl,$8000+UI_BG
  ld bc,UI_SPR
  call vcopy
  call sram_on
  ld hl,$7800
  call vaddr
  ld bc,1792
@nt:
  xor a
  out (VDATA),a
  dec bc
  ld a,b
  or c
  jr nz,@nt
  ld a,6
  ld e,$FF                 ; sprites en $2000
  call vreg
  xor a
  ld e,$06
  call vreg
  ld a,2
  ld e,$FF
  call vreg
  ld hl,ui_bgpal
  ld de,ui_spal
; paletas HL (fondo) y DE (sprites), con la pantalla apagada
load_pal:
  push de
  push hl
  ld hl,$C000
  call vaddr
  pop hl
  ld bc,16
  call vcopy
  pop hl
  ld bc,16
  jp vcopy

; ------------------------------------------------------------
;  Bucle principal
; ------------------------------------------------------------
main:
  ld a,(nmi_ready)
  or a
  jr nz,main
  ld a,(rmode)
  or a
  jp nz,race_frame
  ld a,(frame)             ; refresca la paleta: un estado guardado puede traer otra
  and 31
  jr nz,@np
  ld a,(palcur)
  ld (palq),a
@np:
  ld a,(frame)             ; la ayuda alterna con los atajos generales
  or a
  jr nz,@nh
  ld a,(helpalt)
  xor 1
  ld (helpalt),a
  ld a,1
  ld (dirty+23),a
@nh:
  call read_pad
  call update
  ld a,(rmode)             ; recien empieza la carrera
  or a
  jr nz,main
  call room_check
  call sprites
  call trk_bar
  call draw_lines
  call vu_frame
  ld a,1
  ld (nmi_ready),a
  jr main

; ------------------------------------------------------------
; Control: dos botones hacen de A, B, Select y Start
;  - B (boton 1) avisa en 'new' recien al soltarlo, y solo si no se uso para otra cosa
;  - mantener 1 y pulsar 2 abre la capa SEL; soltar sin tocar la cruceta es Start
read_pad:
  ld a,(raw)
  ld (rawprev),a
  ld d,a                   ; D = anterior
  in a,(JOY)
  cpl
  ld e,a
  xor a
  bit 0,e
  jr z,@1
  or B_U
@1:
  bit 1,e
  jr z,@2
  or B_D
@2:
  bit 2,e
  jr z,@3
  or B_L
@3:
  bit 3,e
  jr z,@4
  or B_R
@4:
  bit 4,e
  jr z,@5
  or B_B
@5:
  bit 5,e
  jr z,@6
  or B_A
@6:
  ld (raw),a
  ld c,a                   ; C = ahora
  ld a,(pad)
  ld (padprev),a
  ld b,0                   ; B = avisos extra para 'new'
  ld a,(selm)
  or a
  jr nz,@sel
  ld a,(rmode)
  or a
  jr nz,@norm
  bit 6,c                  ; 1 ya estaba abajo y se pulsa 2
  jr z,@tap
  bit 6,d
  jr z,@tap
  bit 7,c
  jr z,@tap
  bit 7,d
  jr nz,@tap
  ld a,1
  ld (selm),a
  xor a
  ld (btap),a
  jr @layer
@tap:
  bit 6,c
  jr z,@up
  bit 6,d
  jr nz,@held
  ld a,1
  ld (btap),a
@held:
  ld a,c
  and B_A+$0F
  jr z,@norm
  xor a
  ld (btap),a
  jr @norm
@up:
  bit 6,d
  jr z,@norm
  ld a,(btap)
  or a
  jr z,@norm
  xor a
  ld (btap),a
  ld b,B_B
@norm:
  ld a,c
  jr @have
@sel:
  bit 7,c                  ; al soltar 2 sin haber usado la cruceta: play / stop
  jr nz,@layer
  cp 1
  jr nz,@nst
  ld b,B_ST
  ld a,2
  ld (selm),a
@nst:
  ld a,c
  and B_A+B_B
  jr nz,@layer
  ld (selm),a
  ld a,c
  jr @have
@layer:
  ld a,c
  and $0F
  jr z,@l2
  ld a,2
  ld (selm),a
  ld a,c
  and $0F
@l2:
  or B_SEL
@have:
  ld (pad),a
  ld c,a
  ld a,(padprev)
  cpl
  and c
  and $FF-B_B-B_SEL
  or b
  ld b,a
  ld a,(pausereq)
  or a
  jr z,@np
  xor a
  ld (pausereq),a
  ld a,b
  or B_ST
  ld b,a
@np:
  ld a,b
  ld (new),a
  ; repeticion de la cruceta
  ld a,c
  and $0F
  jr z,@norep
  ld c,a
  ld a,(padprev)
  and $0F
  cp c
  jr nz,@norep
  ld hl,rep
  inc (hl)
  ld a,(hl)
  cp 18
  ret c
  ld (hl),14
  ld a,b
  or c
  ld (new),a
  ret
@norep:
  xor a
  ld (rep),a
  ret

; ------------------------------------------------------------
;  Logica de la interfaz
; ------------------------------------------------------------
update:
  ; el estado de reproduccion cambia el encabezado
  ld a,(play)
  ld hl,wasplay
  cp (hl)
  jr z,@same
  ld (hl),a
  call head_dirty
  call msg_dirty
@same:
  ; en modo cancion la vista sigue al patron que suena
  ld a,(play)
  cp 2
  jr nz,@nofollow
  ld a,(vis_pat)
  ld hl,cur_pat
  cp (hl)
  jr z,@nofollow
  ld (hl),a
  call pat_dirty
@nofollow:
  ld a,(new)
  and B_ST
  jp nz,toggle_play
  ld a,(pad)
  and B_SEL
  jp nz,sel_combo
  ld a,(scr)
  cp 5
  jr z,games               ; los juegos corren en todos los cuadros
  ld a,(new)
  or a
  ret z
  and B_B                  ; toque corto de 1: silenciar, o solo en el mixer
  jr z,@key
  ld a,(scr)
  cp 2
  jp c,toggle_mute
  cp 6
  jp z,mix_solo
  cp 7
  jp z,toggle_mute
  ret
@key:
  ld a,(scr)
  ld hl,scr_jmp
  rst $10
  jp (hl)

games:
  ld a,(g_mode)
  or a
  jp z,u_gmenu
  cp 3
  jp z,u_result
  ld a,(new)
  and B_B
  jp nz,to_menu
  ld a,(g_mode)
  cp 4
  ret z
  jp u_game

sel_combo:
  ld a,(new)
  ld c,a
  bit 0,c                  ; derecha
  jr z,@1
  ld hl,tab_next
  jr @tab
@1:
  bit 1,c                  ; izquierda
  jr z,@2
  ld hl,tab_prev
@tab:
  ld a,(scr)
  rst $08
  ld (scr),a
  cp 7
  call z,roll_focus
  xor a
  ld (confirm),a
  ld (toolmsg),a
  ld (scrx),a
  jp all_dirty
@2:
  ld a,(play)              ; en modo cancion el patron lo elige la cancion
  cp 2
  ret z
  ld a,(cur_pat)
  bit 3,c
  jr z,@3
  inc a
  jr @setpat
@3:
  bit 2,c
  ret z
  dec a
@setpat:
  and 31
  ld (cur_pat),a
  jp pat_dirty

; HL = silencios de la pagina de bateria que se ve
drum_mute:
  ld hl,mute_d
  ld a,(drpg)
  or a
  ret z
  ld hl,mute_x
  ret
; fila A de la pantalla (0-10) -> fila del motor (0-18). Conserva el resto
lane_ix:
  cp 8
  ret nc
  push hl
  ld hl,drpg
  bit 0,(hl)
  pop hl
  ret z
  add a,11
  ret
; HL = atenuacion de la fila A de la pantalla, A = su valor
mix_row:
  call lane_ix
; lo mismo para la fila A del motor
mix_abs:
  ld hl,s_mix
  cp 11
  jr c,@a
  ld hl,s_mix2-11
@a:
  rst $08
  ret
; HL = segunda pagina de bateria del patron A
pat2_addr:
  ld l,a
  ld h,0
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  push de
  ld de,s_pat2
  add hl,de
  pop de
  ret
; HL = pasos de la pagina de bateria que se ve
drum_ptr:
  ld hl,(ptr)
  ld a,(drpg)
  or a
  ret z
  ld a,(cur_pat)
  jr pat2_addr
; mueve el cursor en SEQ y MIX. Al pasar de la ultima fila o de la primera cambia la pagina de bateria
lane_move:
  push bc
  ld a,(scr)
  ld hl,cury
  rst $08
  pop bc
  push hl
  push af
  call move
  pop de                   ; D = fila de antes
  pop hl
  ld a,(hl)
  sub d
  cp 10
  jr z,@t
  cp $F6                   ; -10
  ret nz
@t:
  ld hl,drpg
  ld a,(hl)
  xor 1
  ld (hl),a
  jp all_dirty

toggle_mute:
  ld a,(scr)
  or a
  jr z,@seq
  cp 6
  jr z,@mx
  cp 7
  ld a,(rl_trk)
  jr z,@mel
  ld a,(curx+1)            ; pantalla TRK: pista de la columna
  call div5
  jr @mel
@mx:
  ld a,(cury+6)
  jr @lane
@seq:
  ld a,(cury)
@lane:
  cp 8
  jr nc,@m2
  ld hl,bits
  rst $08
  ld b,a
  call drum_mute
  ld a,b
  jr @x
@m2:
  sub 8
@mel:
  ld hl,bits
  rst $08
  ld hl,mute_m
@x:
  xor (hl)
  ld (hl),a
  jp all_dirty

toggle_play:
  ld a,(play)
  or a
  jr nz,stop_all
  ld (a_step),a
  ld a,(scr)
  ld b,0                   ; posicion inicial
  cp 7
  jr z,@pat
  cp 5                     ; en GAME y MIX suena la cancion desde el principio
  jr nc,@pos
  cp 3
  jr z,@song
@pat:
  ld a,(cur_pat)
  ld c,1
  jr @run
@song:
  ld a,(cury+3)
  cp 5
  jr c,@pos
  call order_idx
  ld hl,s_len
  cp (hl)
  jr nc,@pos
  ld b,a
@pos:
  ld a,b
  ld (a_pos),a
  ld (vis_pos),a
  ld hl,s_order
  rst $08
  ld c,2
@run:
  ld (a_pat),a
  ld (vis_pat),a
  ld a,1
  ld (a_start),a
  ld a,c
  ld (play),a
  ret

stop_all:
  xor a
  ld (play),a
  inc a
  ld (stop_req),a
  ret

; A = posicion de la cancion bajo el cursor
order_idx:
  ld a,(cury+3)
  sub 5
  add a,a
  add a,a
  add a,a
  ld hl,curx+3
  add a,(hl)
  ret

; A/5 -> A, resto en tmp3
div5:
  ld b,$FF
@l:
  inc b
  sub 5
  jr nc,@l
  add a,5
  ld (tmp3),a
  ld a,b
  ret

; HL = ptr = patron actual
set_ptr:
  ld a,(cur_pat)
  call pat_addr
  ld (ptr),hl
  ret
; HL = direccion del patron A
pat_addr:
  push de
  ld l,a
  ld h,0
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl                ; 16
  ld d,h
  ld e,l
  add hl,hl                ; 32
  push hl
  add hl,hl
  add hl,hl                ; 128
  add hl,de
  pop de
  add hl,de                ; 176
  ld de,s_pat
  add hl,de
  pop de
  ret
; HL = ptr + A
pat_at:
  ld hl,(ptr)
  add a,l
  ld l,a
  ret nc
  inc h
  ret

; Mueve el cursor. B = max x, C = max y. Da la vuelta en los bordes.
move:
  ld a,(scr)
  ld hl,cury
  rst $08
  ld a,(new)
  ld e,a
  bit 3,e
  jr z,@1
  dec (hl)
  bit 7,(hl)
  jr z,@1
  ld (hl),c
@1:
  bit 2,e
  jr z,@2
  inc (hl)
  ld a,c
  cp (hl)
  jr nc,@2
  ld (hl),0
@2:
  ld a,(scr)
  ld hl,curx
  rst $08
  bit 1,e
  jr z,@3
  dec (hl)
  bit 7,(hl)
  jr z,@3
  ld (hl),b
@3:
  bit 0,e
  ret z
  inc (hl)
  ld a,b
  cp (hl)
  ret nc
  ld (hl),0
  ret

; --- pantalla SEQ -------------------------------------------
u_seq:
  call set_ptr
  ld a,(pad)
  and B_B
  jr nz,@bmod
  ld bc,15*256+10
  call lane_move
  ld a,(new)
  rla
  jr c,@a
  ld a,1                   ; la nota bajo el cursor se muestra a la derecha
  ld (dirty+20),a
  ld (dirty+21),a
  ld (dirty+22),a
  ret
@a:
  ld a,(cury)
  cp 8
  jr nc,@mel
  call @cell
  ld a,(hl)
  xor c
  ld (hl),a
  and c
  jr nz,@prev
  ld de,16                 ; al quitar el paso se quita el acento
  add hl,de
  ld a,c
  cpl
  and (hl)
  ld (hl),a
  jr seq_row_dirty
@prev:
  call @listen
  jr seq_row_dirty
@listen:
  ld a,(play)
  or a
  ret nz
  ld a,(cury)
  call lane_ix
  ld (pv_req),a
  ret
@cell:                     ; HL = paso bajo el cursor, C = bit de la fila
  ld hl,bits
  rst $08
  ld c,a
  call drum_ptr
  ld a,(curx)
  add a,l
  ld l,a
  ret nc
  inc h
  ret
@mel:
  call @melcell
  call toggle_note
  jr seq_row_dirty
@melcell:                  ; C = pista, HL = celda
  sub 8
  ld c,a
  ld hl,voff
  rst $08
  ld hl,curx
  add a,(hl)
  jp pat_at
@bmod:
  ld a,(cury)
  cp 8
  jr nc,@bm
  ld b,a                   ; acento en baterias
  ld a,(new)
  and B_U+B_D
  ret z
  ld a,b
  call @cell
  ld a,(hl)
  and c
  ret z
  ld de,16
  add hl,de
  ld a,(hl)
  xor c
  ld (hl),a
  jr @prev
@bm:
  call @melcell
  call change_note

seq_row_dirty:
  ld a,(cury)
  ld hl,lane_y
  rst $08
  ld hl,dirty
  rst $08
  ld (hl),1
  inc hl
  ld (hl),1
  ret

; Pone o quita la nota. C = pista, HL = celda
toggle_note:
  ld de,16
  ld a,(hl)
  or a
  jr z,@put
  xor a
  ld (hl),a
  add hl,de
  ld (hl),a
  add hl,de
  ld (hl),a
  ret
@put:
  push hl
  ld hl,last_note
  ld a,c
  rst $08
  ld b,a
  inc hl
  inc hl
  inc hl
  ld a,(hl)                ; last_inst sigue a last_note
  pop hl
  ld (hl),b
  add hl,de
  ld (hl),a
  add hl,de
  ld (hl),0
  or a
  sbc hl,de
  sbc hl,de
; escucha la celda HL de la pista C si no esta sonando la cancion
preview_x:
  ld a,(play)
  or a
  ret nz
  ld de,16
  ld a,(hl)
  ld (pv_note),a
  add hl,de
  ld a,(hl)
  ld (pv_inst),a
  add hl,de
  ld a,(hl)
  ld (pv_par),a
  ld a,c
  add a,8
  ld (pv_req),a
  ret

; Cambia la nota con la cruceta. C = pista, HL = celda
change_note:
  ld a,(hl)
  cp 2
  ret c
  ld b,a
  ld a,(new)
  ld e,a
  ld a,b
  bit 3,e
  jr z,@1
  inc a
@1:
  bit 2,e
  jr z,@2
  dec a
@2:
  bit 0,e
  jr z,@3
  add a,12
@3:
  bit 1,e
  jr z,@4
  sub 12
@4:
  cp 2                     ; validas 2..61 (al restar puede dar la vuelta)
  ret c
  cp 62
  ret nc
  ld (hl),a
  ld b,a
  push hl
  ld hl,last_note
  ld a,c
  rst $08
  ld (hl),b
  pop hl
  jr preview_x

; --- pantalla TRK (tracker) ---------------------------------
u_note:
  call set_ptr
  ld a,(pad)
  and B_B
  jr nz,@edit
  ld bc,14*256+15
  call move
  ld a,(new)
  rla
  jr nc,note_dirty
  call note_cell
  ld a,(tmp3)
  or a
  jr nz,@zero
  ld a,(hl)                ; nota -> OFF -> vacio -> nota
  cp 2
  jr c,@tg
  ld (hl),1
  jr note_dirty
@tg:
  call toggle_note
  jr note_dirty
@zero:
  ld de,16
  add hl,de
  dec a
  jr nz,@z2
  ld a,(hl)
  and $F0
  ld (hl),a
  jr note_dirty
@z2:
  ld a,(hl)
  and $0F
  ld (hl),a
  add hl,de
  ld (hl),0
  jr note_dirty
@edit:
  call note_cell
  ld a,(tmp3)
  or a
  jr nz,@f1
  call change_note
  jr note_dirty
@f1:
  call delta               ; B = +1, -1 o 0
  ld de,16
  add hl,de
  dec a
  jr nz,@f2
  ld a,(hl)                ; instrumento 0-15
  add a,b
  and 15
  ld e,a
  ld a,(hl)
  and $F0
  or e
  ld (hl),a
  ld hl,last_inst
  ld a,c
  rst $08
  ld (hl),e
  jr note_dirty
@f2:
  dec a
  jr nz,@f3
  ld a,(hl)                ; efecto 0-8
  rrca
  rrca
  rrca
  rrca
  and 15
  add a,b
  jp p,@p
  ld a,8
@p:
  cp 9
  jr c,@q
  xor a
@q:
  add a,a
  add a,a
  add a,a
  add a,a
  ld e,a
  ld a,(hl)
  and $0F
  or e
  ld (hl),a
  jr note_dirty
@f3:
  add hl,de
  dec a
  jr nz,@f4
  ld a,b                   ; nibble alto
  add a,a
  add a,a
  add a,a
  add a,a
  add a,(hl)
  ld (hl),a
  jr note_dirty
@f4:
  ld a,(hl)
  add a,b
  and $0F
  ld e,a
  ld a,(hl)
  and $F0
  or e
  ld (hl),a
note_dirty:
  ld a,(cury+1)
  ld hl,dirty+4
  rst $08
  ld (hl),1
  ld a,1
  ld (dirty+21),a
  ret

; B = +1 con arriba/derecha, -1 con abajo/izquierda. Conserva A, C, HL
delta:
  push af
  ld b,0
  ld a,(new)
  and B_U+B_R
  jr z,@1
  inc b
@1:
  ld a,(new)
  and B_D+B_L
  jr z,@2
  dec b
@2:
  pop af
  ret

; C = pista, HL = celda de nota bajo el cursor, tmp3 = campo 0-4
note_cell:
  ld a,(curx+1)
  call div5
  ld c,a
  ld hl,voff
  rst $08
  ld hl,cury+1
  add a,(hl)
  jp pat_at

; --- pantalla SYN (instrumentos) ----------------------------
u_syn:
  ld a,(pad)
  and B_B
  jr nz,@edit
  ld a,(curx+2)
  push af
  ld bc,15*256+8
  call move
  pop af
  ld hl,curx+2
  xor (hl)
  and 8
  call nz,page_dirty       ; paso a los otros 8 instrumentos
  ld a,(new)
  rla
  jr nc,@dirty
  ld a,(curx+2)
  ld (pv_inst),a
  xor a
  ld (pv_par),a
  ld a,38                  ; C-5
  ld (pv_note),a
  ld a,9
  ld (pv_req),a
  ret
@edit:
  ld a,(cury+2)
  cp 8
  jr z,@fm
  ld hl,imax
  rst $08
  ld c,a
  ld a,(curx+2)
  add a,a
  add a,a
  add a,a
  ld hl,cury+2
  add a,(hl)
  ld hl,s_inst
  rst $08
  ld d,a
  and $F0                  ; WAVE comparte el byte con la voz del FM
  ld e,a
  ld a,d
  and 15
  call delta
  add a,b
  jp m,@dirty
  cp c
  jr z,@set
  jr nc,@dirty
@set:
  or e
  ld (hl),a
@dirty:
  ld a,(cury+2)
  add a,a
  ld hl,dirty+5
  rst $08
  ld (hl),1
  ld a,1
  ld (dirty+22),a
  ret
@fm:
  ld a,(curx+2)
  call fm_inst
  call delta
  add a,b
  cp 16
  jr nc,@dirty
  add a,a
  add a,a
  add a,a
  add a,a
  ld e,a
  ld a,(hl)
  and 15
  jr @set
; A = voz del FM del instrumento A, HL = su byte
fm_inst:
  add a,a
  add a,a
  add a,a
  ld hl,s_inst+4
  rst $08
  rrca
  rrca
  rrca
  rrca
  and 15
  ret

; --- pantalla SONG ------------------------------------------
; filas del cursor: 0-3 BPM SWING LENGTH STEPS, 4 copiar/pegar, 5-20 orden
u_song:
  ld a,(pad)
  and B_B
  jr nz,@edit
  ld bc,7*256+20
  ld a,(cury+3)
  cp 4
  jr nz,@mv
  ld b,1
@mv:
  call move
  ld a,(toolmsg)           ; borra el aviso de copiado
  or a
  jr z,@nt
  xor a
  ld (toolmsg),a
  inc a
  ld (dirty+6),a
@nt:
  ld a,(cury+3)
  cp 4
  jr nz,@nc
  ld hl,curx+3
  ld a,(hl)
  cp 2
  jr c,@nc
  ld (hl),1
@nc:
  ld a,(new)
  rla
  ret nc
  ld a,(cury+3)
  cp 4
  ret c
  jr z,@tool
  call order_idx           ; la cancion termina en esa posicion
  inc a
  ld (s_len),a
  jp all_dirty
@tool:
  ld a,1
  ld (dirty+6),a
  call set_ptr
  ld de,clip
  ld bc,PATSIZE
  ld a,(curx+3)
  or a
  jr nz,@paste
  ldir
  ld a,(cur_pat)
  call pat2_addr
  ld de,clip2
  ld bc,32
  ldir
  ld a,1
  ld (clip_ok),a
  ld (toolmsg),a
  ret
@paste:
  ld a,(clip_ok)
  or a
  ret z
  ex de,hl
  ldir
  ld a,(cur_pat)
  call pat2_addr
  ex de,hl
  ld hl,clip2
  ld bc,32
  ldir
  ld a,2
  ld (toolmsg),a
  jp pat_dirty
@edit:
  ld a,(new)
  ld c,a
  ld b,0
  bit 3,c
  jr z,@1
  ld b,1
@1:
  bit 2,c
  jr z,@2
  ld b,$FF
@2:
  bit 0,c
  jr z,@3
  ld b,8
@3:
  bit 1,c
  jr z,@4
  ld b,$F8
@4:
  ld a,(cury+3)
  cp 4
  ret z
  jr nc,@order
  ld c,a
  call songp               ; HL = variable
  push hl
  ld a,c
  ld hl,songp_min
  rst $08
  ld d,a
  inc hl
  inc hl
  inc hl
  inc hl
  ld e,(hl)                ; songp_max sigue a songp_min
  pop hl
  ld a,(hl)
  add a,b
  bit 7,b
  jr nz,@neg
  jr c,@max
  cp e
  jr c,@put
@max:
  ld a,e
  jr @put
@neg:
  jr nc,@min
  cp d
  jr nc,@put
@min:
  ld a,d
@put:
  ld (hl),a
  jp all_dirty
@order:
  call order_idx
  ld hl,s_order
  rst $08
  add a,b
  and 31
  ld (hl),a
  ld a,(cury+3)
  ld hl,dirty+2
  rst $08
  ld (hl),1
  ret

; HL = variable de la fila A de SONG (STEPS es por patron)
songp:
  cp 3
  jr z,@st
  ld hl,s_bpm              ; s_bpm, s_swing, s_len seguidos
  rst $08
  ret
@st:
  ld a,(cur_pat)
  ld hl,s_plen
  rst $08
  ret

; --- pantalla DEMO ------------------------------------------
u_demo:
  ld a,(new)
  and $0F
  jr z,@a
  xor a
  ld (confirm),a
  call demo_page
  push af
  ld bc,NDEMOS+1
  call move
  pop de                   ; D = pagina de antes
  ld a,(new)
  and B_L+B_R
  jr z,@ud
  rra                      ; izquierda o derecha: la pagina de al lado, con vuelta
  ld a,d
  jr nc,@left
  inc a
  cp NDEMOS/8+1
  jr c,@pg
  xor a
  jr @pg
@left:
  sub 1
  jr nc,@pg
  ld a,NDEMOS/8
@pg:
  call times8
  ld b,a
  ld hl,cury+4
  ld a,(hl)
  and 7                    ; la misma fila, o la ultima si no llega
  add a,b
  cp NDEMOS+1
  jr c,@row
  ld a,NDEMOS
@row:
  ld (hl),a
@ud:
  call demo_page
  cp d
  call nz,page_dirty
  ld a,1
  ld (dirty+13),a
  ret
@a:
  ld a,(new)
  rla
  ret nc
  ld a,(cury+4)
  cp NDEMOS+1
  jr z,@chip
  ld a,(confirm)
  cp 1
  jr z,@load
  ld a,1
  ld (confirm),a
  ld (dirty+13),a
  ret
@chip:                     ; elegir PSG o FM, si hay FM
  ld a,(fm_det)
  or a
  ret z
  ld (dirty+12),a
  ld hl,o_psg
  ld a,(hl)
  xor 1
  ld (hl),a
  jp fm_choose
@load:
  ld a,(cury+4)
  call load_demo
  ld a,2
  ld (confirm),a
  jp all_dirty

; A = pagina de la lista de demos. SOUND CHIP se ve en todas: cuenta como la ultima
demo_page:
  ld a,(cury+4)
  cp NDEMOS+1
  jr c,@1
  dec a
@1:
  rrca
  rrca
  rrca
  and 31
  ret

page_dirty:                ; redibuja las filas 3 a 22
  ld hl,dirty+3
  ld b,20
@l:
  ld (hl),1
  inc hl
  djnz @l
  ret

; segunda pagina de bateria vacia y a todo volumen
ext_clear:
  ld hl,s_pat2
  ld de,s_pat2+1
  ld bc,1023
  ld (hl),0
  ldir
  ld hl,s_mix2
  ld b,8
@l:
  ld (hl),0
  inc hl
  djnz @l
  ld hl,$3250
  ld (x_mag),hl
  ret

; los 16 instrumentos: 0-7 de la cabecera de la cancion y 8-15 de fabrica
inst_init:
  ld hl,s_inst0
  ld de,s_inst
  ld bc,64
  ldir
  ld hl,def_inst
  ld bc,64
  ldir
  ld hl,$3631
  ld (i_mag),hl
  ret

; Carga la demo A (NDEMOS = cancion vacia) en la RAM con bateria
load_demo:
  push af
  call stop_all
  xor a
  ld (s_magic),a           ; si se apaga a mitad de la carga no queda una cancion rota
  ld (mute_d),a
  ld (mute_m),a
  ld (mute_x),a
  ld (drpg),a
  ld (cur_pat),a
  ld (vis_pat),a
  ld (vis_pos),a
  ld (cury+3),a
  ld (curx+3),a
  ld hl,s_pat
  ld de,s_pat+1
  ld bc,5631
  ld (hl),a
  ldir
  call ext_clear
  pop af
  push af
  ld hl,demo_b
  rst $08
  ld (dbank),a
  pop af
  push af
  ld hl,demo_ptr
  rst $10
  ld de,s_magic            ; cabecera: 256 bytes
  ld bc,256
  call @copy
  xor a
  ld (s_magic),a
  pop af
  push hl
  ld hl,demo_n
  rst $08
  ld (dnum),a
  pop hl
  or a
  jr z,@end
@pat:
  push af
  ld bc,PATSIZE
  call @copy
  pop af
  dec a
  jr nz,@pat
@end:
  ld a,(s_pad)             ; 1 = trae la segunda pagina de bateria
  or a
  jr z,@one
  xor a
  ld (s_pad),a
  ld de,s_pat2
  ld a,(dnum)
@p2:
  push af
  ld bc,32
  call @copy
  pop af
  dec a
  jr nz,@p2
  ld de,s_mix2
  ld bc,8
  call @copy
@one:
  call inst_init
  ld hl,magic
  ld de,s_magic
  ld bc,4
  ldir
  ret
; BC bytes del banco de la demo (HL) a la RAM con bateria (DE): las dos usan el slot 2
@copy:
  push de
  push bc
  ld a,(dbank)
  call rom_on
  ld de,tmpat
  ldir
  call sram_on
  pop bc
  pop de
  push hl
  ld hl,tmpat
  ldir
  pop hl
  ret

; --- marcas de redibujado -----------------------------------
all_dirty:
  ld hl,dirty
  ld b,ROWS
@l:
  ld (hl),1
  inc hl
  djnz @l
  ret
head_dirty:
  ld a,1
  ld (dirty),a
  ld (dirty+1),a
  ret
pat_dirty:                 ; cambio de patron
  call head_dirty
  ld a,(scr)
  cp 2
  jr c,all_dirty
  cp 7
  jr nz,@s
  call roll_focus
  jp all_dirty
@s:
  cp 3
  ret nz
  ld a,1
  ld (dirty+5),a
  ret

; ------------------------------------------------------------
;  Dibujo: hasta 2 lineas de texto por cuadro
; ------------------------------------------------------------
draw_lines:
  xor a
  ld (line),a
@next:
  ld b,ROWS
  ld a,(dscan)
@find:
  inc a
  cp ROWS
  jr c,@ok
  xor a
@ok:
  ld c,a
  ld hl,dirty
  rst $08
  or a
  ld a,c
  jr nz,@draw
  djnz @find
  ld (dscan),a
  ret
@draw:
  ld (dscan),a
  ld (hl),0
  call row_addr
  ld a,(line)
  or a
  jr nz,@l1
  ld (lb0),hl
  ld hl,LBUF
  jr @clr
@l1:
  ld (lb1),hl
  ld hl,LBUF+32
@clr:
  ld (lbase),hl
  ld d,h
  ld a,l
  add a,64
  ld e,a
  xor a
  ld (col),a
  ld b,32
@cl:
  ld (hl),a
  ld (de),a
  inc l
  inc e
  djnz @cl
  ld a,(dscan)
  call build
  ld hl,line
  inc (hl)
  ld a,(hl)
  cp 2
  jr c,@next
  ret

; HL = direccion de escritura de la fila A en la tabla de nombres
row_addr:
  ld l,0
  rra
  rr l
  rra
  rr l
  and 7
  add a,$78
  ld h,a
  ret

; HL = columna A de la linea actual
at_x:
  ld hl,(lbase)
  add a,l
  ld l,a
  ret

; caracter ASCII en A. HL avanza, conserva BC y DE
putc:
  push bc
  ld b,a
  ld a,(col)
  add a,b
  sub 32
  ld (hl),a
  inc hl
  pop bc
  ret
; texto en DE terminado en 0. DE queda en el texto que sigue
puts:
  ld a,(de)
  inc de
  or a
  ret z
  call putc
  jr puts
; texto numero A de la lista DE
puts_n:
  call skipstr
  jr puts
puthex:
  and $0F
  add a,'0'
  cp '9'+1
  jr c,putc
  add a,7
  jr putc
; A en decimal, 3 cifras
putdec:
  ld c,100
  call @d
  ld c,10
  call @d
  add a,'0'
  jr putc
@d:
  ld b,'0'-1
@l:
  inc b
  sub c
  jr nc,@l
  add a,c
  push af
  ld a,b
  call putc
  pop af
  ret
; patron A como A1..D8
putpat:
  push af
  rrca
  rrca
  rrca
  and 3
  add a,'A'
  call putc
  pop af
  and 7
  add a,'1'
  jr putc
; avanza DE hasta el texto numero A
skipstr:
  or a
  ret z
  push bc
  ld b,a
@l:
  ld a,(de)
  inc de
  or a
  jr nz,@l
  djnz @l
  pop bc
  ret

; dibuja la fila A
build:
  or a
  jr z,b_title
  dec a
  jp z,b_tabs
  cp 22
  jp z,b_help
  ld a,(scr)
  ld hl,scr_draw
  rst $10
  ld a,(dscan)
  jp (hl)                  ; A = fila

b_title:
  ld a,RED
  ld (col),a
  ld a,1
  call at_x
  ld de,t_title
  call puts
  ld a,GRAY
  ld (col),a
  inc hl
  call puts                ; t_pat
  xor a
  ld (col),a
  ld a,(cur_pat)
  call putpat
  inc hl
  ld a,(s_bpm)
  call putdec
  inc hl
  ld de,t_play
  ld a,(play)
  jr puts_n

b_tabs:
  ld a,1
  call at_x
  ld de,t_tabs
  ld bc,tab_ord
@l:
  push hl
  ld a,(bc)
  ld hl,scr
  cp (hl)
  ld a,GRAY
  jr nz,@g
  ld a,RED
@g:
  ld (col),a
  pop hl
  call puts
  inc hl
  inc bc
  ld a,c
  cp lo(tab_ord+8)
  jr nz,@l
  ret

b_help:
  ld a,GRAY
  ld (col),a
  ld a,(scr)
  cp 7
  jr nz,@nr
  ld a,11
  jr @h
@nr:
  cp 5
  jr nz,@h
  ld a,(g_mode)
  ld hl,help_game
  rst $08
@h:
  ld b,a
  ld a,(helpalt)           ; atajos generales, cada tanto
  or a
  ld a,b
  jr z,@n
  ld a,9
@n:
  ld de,t_help
  call skipstr
  ld a,1
  call at_x
  jp puts

; --- SEQ -----------------------------------------------------
b_seq:
  cp 3
  jr nz,@lanes
  ld a,GRAY
  ld (col),a
  ld a,8
  call at_x
  ld de,t_steps
  call puts
  ld a,2                   ; pagina de bateria
  call at_x
  ld de,t_drpg
  ld a,(drpg)
  jp puts_n
@lanes:
  sub 4
  ret c
  cp 16
  jr nc,@melrow
  ld b,a                   ; baterias: dos filas de tiles cada una
  and 1
  ld (tmp2),a
  ld a,b
  srl a
  ld (tmp1),a
  call set_ptr
  ld a,(tmp2)
  or a
  call z,lane_label
  ld a,8
  call at_x
  ld a,(tmp1)
  push hl
  ld hl,bits
  rst $08
  ld c,a                   ; C = bit de la fila
  call drum_ptr
  push hl
  pop ix
  pop hl
  ld b,0                   ; B = paso
@dl:
  ld a,(ix+0)
  and c
  jr z,@off
  ld a,(ix+16)
  and c
  ld a,T_ON
  jr z,@put
  ld a,T_ACC
  jr @put
@off:
  call step_kind
  ld a,T_OFF
  jr c,@put
  ld a,T_OFFB
  jr z,@put
  ld a,T_DIM
@put:
  ld de,tmp2
  ex de,hl
  add a,(hl)
  ex de,hl
  ld (hl),a
  inc hl
  inc ix
  inc b
  ld a,b
  cp 16
  jr c,@dl
  ret
@melrow:
  sub 16
  cp 3
  ret nc
  add a,8
  ld (tmp1),a
  call set_ptr
  call lane_label
  ld a,8
  call at_x
  ld a,(tmp1)
  sub 8
  ld c,a                   ; C = pista
  push hl
  ld hl,voff
  rst $08
  call pat_at
  push hl
  pop ix
  pop hl
  ld b,0
@ml:
  ld a,(ix+0)
  or a
  jr z,@moff
  ld a,M_NOTE
  add a,c
  jr @mput
@moff:
  call step_kind
  ld a,M_OFF
  jr c,@mput
  ld a,M_OFFB
  jr z,@mput
  ld a,M_DIM
@mput:
  ld (hl),a
  inc hl
  inc ix
  inc b
  ld a,b
  cp 16
  jr c,@ml
  ; nota bajo el cursor
  ld a,(tmp1)
  ld b,a
  ld a,(cury)
  cp b
  ret nz
  ld a,b
  call is_muted
  ret nz
  ld (col),a
  ld a,c
  ld hl,voff
  rst $08
  ld hl,curx
  add a,(hl)
  call pat_at
  ld b,(hl)
  ld a,25
  call at_x
  ld a,b
  jr putnote

; tipo de celda vacia del paso B: C = normal, Z = segundo grupo de 4, ninguno = fuera del patron
step_kind:
  push hl
  ld a,(cur_pat)
  ld hl,s_plen
  rst $08
  pop hl
  dec a
  cp b
  jr c,@dim
  bit 2,b
  scf
  ret z
  xor a
  ret
@dim:
  or 1
  ret

; nombre de la fila tmp1 en la columna 2, con su color, o gris y con aviso si esta en silencio
lane_label:
  ld a,(tmp1)
  call is_muted
  jr nz,@w
  ld (col),a               ; lo que siga en la linea va en blanco
  ld a,(tmp1)
  call lane_ix
  add a,a
  add a,a
  ld hl,lane_tiles
  rst $08
  ex de,hl
  ld a,2
  call at_x
  ex de,hl
  ld bc,4
  ldir
  ex de,hl
  ret
@w:
  ld a,GRAY
  ld (col),a
  ld a,(tmp1)
  call lane_ix
  add a,a
  add a,a
  ld hl,lane_names
  rst $08
  ex de,hl
  ld a,2
  call at_x
  ld b,4
@nm:
  ld a,(de)
  inc de
  call putc
  djnz @nm
  ld a,RED
  ld (col),a
  ld a,27
  call at_x
  ld de,t_mute
  jp puts

; A = fila 0-10. Devuelve A=0 y Z si suena
is_muted:
  push hl
  push bc
  ld b,a
  call drum_mute
  ld a,b
  ld b,h
  ld c,l
  cp 8
  jr c,@d
  sub 8
  ld bc,mute_m
@d:
  ld hl,bits
  rst $08
  ld l,a
  ld a,(bc)
  and l
  pop bc
  pop hl
  ret

; escribe la nota A (0 vacio, 1 OFF); C = pista (0 = bajo, una octava menos)
putnote:
  ld de,t_notes
  cp 2
  jp c,puts_n
  sub 2
  ld b,'1'
  inc c
  dec c
  jr z,@o
  inc b
@o:
  cp 12
  jr c,@d
  sub 12
  inc b
  jr @o
@d:
  push hl
  add a,a
  ld hl,notes
  rst $08
  ex de,hl
  pop hl
  call putc
  inc de
  ld a,(de)
  call putc
  ld a,b
  jp putc

; --- TRK -----------------------------------------------------
b_note:
  cp 3
  jr nz,@1
  ld a,4                   ; titulos: cada uno con su color, o gris si esta en silencio, y el led apagado
  call at_x
  ld c,0
@ti:
  push bc
  ld a,c
  add a,8
  call is_muted
  ld de,lane_tiles+32
  ld b,0
  jr z,@tc
  ld de,lane_names+32
  ld b,GRAY-32
@tc:
  ld a,c
  add a,a
  add a,a
  add a,e
  ld e,a
  jr nc,@te
  inc d
@te:
  ld c,4
@t4:
  ld a,(de)
  add a,b
  ld (hl),a
  inc de
  inc hl
  dec c
  jr nz,@t4
  ld (hl),TK_LED
  set 6,l
  ld (hl),1
  res 6,l
  ld bc,5
  add hl,bc
  pop bc
  inc c
  ld a,c
  cp 3
  jr c,@ti
  ret
@1:
  cp 21
  jr nz,@2
  ; explicacion del campo
  call set_ptr
  call note_cell
  ld a,(tmp3)
  ld de,t_f0
  cp 2
  jr c,@say
  ld de,16
  add hl,de
  ld a,(hl)
  rrca
  rrca
  rrca
  rrca
  and 15
  ld de,t_fx
@say:
  call skipstr
  ld a,2
  call at_x
  jp puts
@2:
  sub 4
  ret c
  cp 16
  ret nc
  ld (tmp0),a              ; paso
  call set_ptr
  ld a,(tmp0)
  ld b,WHITE
  and 3
  jr z,@c
  ld b,GRAY
@c:
  ld a,b
  ld (col),a
  ld a,1
  call at_x
  ld a,(tmp0)
  inc a
  ld b,'0'
  cp 10
  jr c,@nn
  sub 10
  inc b
@nn:
  ld c,a
  ld a,b
  call putc
  ld a,c
  add a,'0'
  call putc
  ld c,0                   ; pista
@trk:
  inc hl
  push hl
  ld a,c
  ld hl,voff
  rst $08
  ld hl,tmp0
  add a,(hl)
  call pat_at
  push hl
  pop ix
  pop hl
  ld a,c
  add a,8
  call is_muted
  jr z,@nm
  ld a,GRAY
@nm:
  ld b,a
  ld a,(ix+0)
  or a
  jr nz,@full
  ld b,GRAY
@full:
  ld a,b
  ld (col),a
  ld a,(ix+0)
  call putnote
  inc hl
  ld a,(ix+16)
  call puthex
  ld a,(col)               ; suena y tiene nota: amarilla, y el instrumento con su color
  or a
  call z,note_color
  ld a,(ix+16)
  rrca
  rrca
  rrca
  rrca
  and 15
  jr z,@nofx
  ld b,a
  ld a,RED
  ld (col),a
  ld a,b
@nofx:
  push hl
  ld hl,fxchr
  rst $08
  pop hl
  call putc
  ld a,(ix+32)
  rrca
  rrca
  rrca
  rrca
  call puthex
  ld a,(ix+32)
  call puthex
  inc c
  ld a,c
  cp 3
  jr c,@trk
  ld a,(tmp0)
  ld hl,trkbar
  cp (hl)
  ret nz
  ; linea activa: cambia cada tile por el mismo con fondo
  ld hl,(lbase)
  ld b,32
@bar:
  ld e,(hl)
  set 6,l
  ld a,(hl)
  or a
  jr nz,@hi                ; amarillos e instrumentos: la copia esta TK_BAR mas adelante
  ld (hl),1
  res 6,l
  ld a,e
  push hl
  ld hl,barmap
  rst $08
  pop hl
  jr @st
@hi:
  res 6,l
  ld a,e
  add a,TK_BAR
@st:
  ld (hl),a
  inc l
  djnz @bar
  ret

; HL = detras del numero de instrumento: colorea la nota y ese numero. Conserva HL y BC
note_color:
  push hl
  push bc
  dec hl
  ld a,(ix+16)
  and 15
  ld c,a
  add a,TK_INST
  ld (hl),a
  ld a,c
  push hl
  ld hl,instattr
  rst $08
  pop hl
  set 6,l
  ld (hl),a
  res 6,l
  dec hl
  ld b,3
@l:
  dec hl
  push hl
  ld a,(hl)
  ld hl,ymap
  rst $08
  pop hl
  ld (hl),a
  set 6,l
  ld (hl),1
  res 6,l
  djnz @l
  pop bc
  pop hl
  ret

; sigue al paso que suena: marca para dibujar la fila que deja y la que toma
trk_bar:
  ld c,$FF
  ld a,(scr)
  dec a
  jr nz,@set
  ld a,(play)
  or a
  jr z,@set
  ld a,(vis_pat)
  ld hl,cur_pat
  cp (hl)
  jr nz,@set
  ld a,(vis_step)
  ld c,a
@set:
  ld hl,trkbar
  ld a,(hl)
  cp c
  ret z
  ld (hl),c
  ld b,a
  ld a,(scr)
  dec a
  ret nz
  ld a,b
  call @row
  ld a,c
@row:
  cp 16
  ret nc
  ld hl,dirty+4
  rst $08
  ld (hl),1
  ret

; --- SYN -----------------------------------------------------
b_syn:
  cp 3
  jr nz,@1
  ld a,GRAY
  ld (col),a
  ld a,1
  call at_x
  ld de,t_inst
  ld a,(curx+2)
  rrca
  rrca
  rrca
  and 1
  jp puts_n
@1:
  cp 22
  jr nz,@2
  ld de,t_syn
  ld a,(cury+2)
  cp 8
  jr nz,@inf
  ld a,(curx+2)            ; nombre de la voz bajo el cursor
  call fm_inst
  ld de,t_fmv
@inf:
  call skipstr
  ld a,2
  call at_x
  jp puts
@2:
  sub 5
  ret c
  srl a
  ret c
  ld c,a                   ; parametro
  add a,a                  ; nombre con su color: atributo y 6 tiles
  add a,a
  add a,a
  sub c
  ld hl,synlab
  rst $08                  ; A = atributo
  ex de,hl
  push af
  ld a,1
  call at_x
  pop af
  ld b,6
@nm:
  push af
  inc de
  ld a,(de)
  or a
  jr z,@nx
  ld (hl),a
  pop af
  push af
  set 6,l
  ld (hl),a
  res 6,l
@nx:
  inc l
  pop af
  djnz @nm
  ld a,RED
  ld (col),a
  ld a,8
  call at_x
  ex de,hl
  ld a,c
  cp 8
  jr nz,@p
  ld a,4
@p:
  ld b,a
  ld a,(curx+2)            ; pagina: instrumentos 0-7 o 8-15
  and 8
  add a,a
  add a,a
  add a,a
  add a,b
  ld hl,s_inst
  rst $08
  ex de,hl
  ld b,8
@v:
  ld a,(de)
  bit 3,c
  jr z,@low
  rrca
  rrca
  rrca
  rrca
@low:
  call puthex
  inc hl
  inc hl
  ld a,e
  add a,8
  ld e,a
  djnz @v
  ret

; --- SONG ----------------------------------------------------
b_song:
  sub 2
  cp 4
  jr nc,@tool
  ld c,a
  ld a,1
  call at_x
  ld a,c
  ld de,t_song
  call puts_n
  ld a,RED
  ld (col),a
  ld a,c
  call songp
  ld b,a
  ld a,8
  call at_x
  ld a,b
  push bc
  call putdec
  pop bc
  inc hl
  ld a,GRAY
  ld (col),a
  ld a,c
  or a
  jr nz,@nohz
  ld de,t_hz               ; junto al BPM: frecuencia detectada
  ld a,(region)
  jp puts_n
@nohz:
  cp 3
  ret nz
  ld de,t_inpat
  call puts
  ld a,(cur_pat)
  jp putpat
@tool:
  jr nz,@ord
  ld a,GRAY
  ld (col),a
  ld a,1
  call at_x
  ld de,t_tool
  call puts
  xor a
  ld (col),a
  call puts
  ld a,RED
  ld (col),a
  ld de,t_tmsg
  ld a,(toolmsg)
  jp puts_n
@ord:
  sub 5
  cp 16
  ret nc
  add a,a
  add a,a
  add a,a
  ld c,a                   ; primera posicion de la fila
  ld a,GRAY
  ld (col),a
  ld a,1
  call at_x
  ld a,c
  inc a
  push bc
  call putdec
  pop bc
  inc hl
  ld b,8
@l:
  ld a,(s_len)
  ld e,a
  ld a,c
  cp e
  ld a,WHITE
  jr c,@in
  ld a,GRAY
@in:
  ld (col),a
  jr nc,@dash
  push hl
  ld a,c
  ld hl,s_order
  rst $08
  pop hl
  call putpat
  jr @n
@dash:
  ld a,'-'
  call putc
  ld a,'-'
  call putc
@n:
  inc hl
  inc c
  djnz @l
  ret

; --- DEMO ----------------------------------------------------
b_demo:
  sub 3
  ret c
  cp 8
  jr c,@name
  jr nz,@msg
  ld a,GRAY
  ld (col),a
  ld de,t_page             ; PAGE x OF y
  ld a,3
  call at_x
  call puts
  call demo_page
  inc a
  call puthex
  call puts
  ld a,NDEMOS/8+1
  call puthex
  jp puts
@name:
  ld b,a
  call demo_page
  call times8
  add a,b
  cp NDEMOS+1
  ret nc
  ld hl,demo_t
  rst $10
  ex de,hl
  ld a,3
  call at_x
  jp puts
@msg:
  cp 9
  jr nz,@msg2
  ld de,t_chip
  ld a,3
  call at_x
  call puts
  ld a,RED
  ld (col),a
  ld a,(fm_want)
  ld b,a
  call puts_n
  ld a,GRAY
  ld (col),a
  ld de,t_chipd
  ld a,(fm_det)
  jp puts_n
@msg2:
  cp 10
  jr nz,@info
  ld a,RED
  ld (col),a
  ld de,t_conf
  ld a,(confirm)
@one:
  call skipstr
  ld a,1
  call at_x
  jp puts
@info:
  sub 11
  ret c
  cp 8
  ret nc
  ld b,a
  ld a,GRAY
  ld (col),a
  ld de,t_info
  ld a,b
  jr @one

; ------------------------------------------------------------
;  Sprites: cursor, cabezal, leds y botella
; ------------------------------------------------------------
; D = y, E = x, C = tile. Conserva todo menos A
spr:
  ld a,(oamn)
  cp 64
  ret nc
  push hl
  ld h,hi(SATY)
  ld l,a
  inc a
  ld (oamn),a
  ld (hl),d
  dec (hl)
  ld a,l
  add a,a
  or $80
  ld l,a
  ld (hl),e
  inc l
  ld (hl),c
  pop hl
  ret
; igual, y avanza 8 puntos
spr_adv:
  call spr
  ld a,e
  add a,8
  ld e,a
  ret
; cierra la lista
spr_end:
  ld a,(oamn)
  cp 64
  ret nc
  ld l,a
  ld h,hi(SATY)
  ld (hl),$D0
  ret

sprites:
  xor a
  ld (oamn),a
  call @all
  jr spr_end
@all:
  ; botella: salta con cada negra en la esquina de abajo, o arriba dentro de Bottle Shooter
  ld de,174*256+242
  ld a,(scr)
  cp 5
  jr nz,@pos
  ld a,(g_mode)
  and 3
  jr z,@pos
  ld de,20*256+247
@pos:
  ld a,(play)
  or a
  jr z,@still
  ld a,(vis_step)
  and 3
  jr nz,@still
  ld a,d
  xor 5                    ; 174 -> 171, 20 -> 17
  ld d,a
@still:
  ld c,7
  call spr
  ld a,d
  add a,8
  ld d,a
  inc c
  call spr
  ld a,(scr)
  ld hl,scr_spr
  rst $10
  jp (hl)

; A*8
times8:
  add a,a
  add a,a
  add a,a
  ret

s_seq:
  ld a,(curx)
  call times8
  add a,64
  ld e,a
  ld a,(cury)
  ld hl,lane_y
  rst $08
  call times8
  ld d,a
  ld a,(cury)
  cp 8
  jr c,@tall
  ld c,34
  call spr
  jr @head
@tall:
  ld c,1
  call spr
  ld a,d
  add a,8
  ld d,a
  inc c
  call spr
@head:                     ; cabezal
  ld a,(play)
  or a
  jr z,@leds
  ld a,(vis_pat)
  ld hl,cur_pat
  cp (hl)
  jr nz,@leds
  ld a,(vis_step)
  call times8
  add a,64
  ld e,a
  ld d,16
  ld c,4
  call spr
@leds:
  ld hl,led
  ld a,(drpg)
  or a
  jr z,@p1
  ld hl,led+11
@p1:
  ld bc,11*256+6
  ld e,48
@l:
  ld a,b
  cp 3
  jr nz,@dr
  ld hl,led+8              ; bajo y synths, iguales en las dos paginas
@dr:
  ld a,(hl)
  inc hl
  or a
  jr z,@n
  push hl
  ld a,11
  sub b
  ld hl,lane_y
  rst $08
  pop hl
  call times8
  ld d,a
  call spr
@n:
  djnz @l
  ret

s_note:
  ld a,(curx+1)
  call div5
  ld b,a
  add a,a                  ; pista * 9
  add a,a
  add a,a
  add a,b
  ld b,a
  ld a,(tmp3)
  ld hl,fld_x
  rst $08
  add a,b
  call times8
  ld e,a
  ld a,(cury+1)
  call times8
  add a,33
  ld d,a
  ld b,3
  ld a,(tmp3)
  or a
  jr z,@u
  ld b,1
@u:
  ld c,3
  call under
  ld hl,led+8              ; leds de las columnas
  ld b,3
  ld de,24*256+64
  ld c,35
@led:
  ld a,(hl)
  or a
  call nz,spr
  inc hl
  ld a,e
  add a,72
  ld e,a
  djnz @led
  ld a,(play)
  or a
  ret z
  ld a,(vis_pat)
  ld hl,cur_pat
  cp (hl)
  ret nz
  ld a,(vis_step)
  call times8
  add a,32
  ld d,a
  ld e,0
  ld c,33
  jp spr

; B tiles C desde E,D
under:
  call spr_adv
  djnz under
  ret

s_syn:
  ld a,(curx+2)
  and 7
  ld b,a
  add a,a
  add a,b
  add a,8
  call times8
  ld e,a
  ld a,(cury+2)
  add a,a
  call times8
  add a,41
  ld d,a
  ld bc,1*256+3
  jr under

s_song:
  ld c,3
  ld a,(cury+3)
  call times8
  add a,17
  ld d,a
  ld a,(cury+3)
  cp 4
  jr z,@tool
  jr nc,@ord
  ld e,64
  ld b,3
  call under
  jr @play
@tool:
  ld e,72
  ld b,4
  ld a,(curx+3)
  or a
  jr z,@t1
  ld e,112
  inc b
@t1:
  call under
  jr @play
@ord:
  ld a,(curx+3)
  call @x
  ld b,2
  call under
@play:
  ld a,(play)
  cp 2
  ret nz
  ld a,(vis_pos)           ; marca en la posicion que suena
  and $78
  add a,57
  ld d,a
  ld a,(vis_pos)
  and 7
  call @x
  ld bc,2*256+32
  jr under
@x:
  ld b,a
  add a,a
  add a,b
  add a,5
  call times8
  ld e,a
  ret

s_demo:
  ld a,(cury+4)
  cp NDEMOS+1
  ld b,9                   ; la opcion de sonido
  jr z,@y
  and 7
  ld b,a
@y:
  ld a,b
  call times8
  add a,24
  ld d,a
  ld e,12
  ld c,5
  jp spr

; ------------------------------------------------------------
;  Interrupcion de cuadro: video primero, audio siempre
; ------------------------------------------------------------
irq:
  push af
  in a,(VCTRL)
  rla
  jp nc,line_irq           ; solo en la carrera
  push bc
  push de
  push hl
  push ix
  push iy
  ld hl,(SIG)              ; un estado guardado con otra version del ROM trae la memoria
  ld de,BUILD              ; ordenada de otra forma: arrancar de nuevo
  or a
  sbc hl,de
  jp nz,reset
  ld a,(nmi_ready)
  or a
  jp z,@novid
  ld c,VDATA
  ; sprites
  xor a
  out (VCTRL),a
  ld a,$7F
  out (VCTRL),a
  ld hl,SATY
  ld b,64
  call vburst
  ld a,$80
  out (VCTRL),a
  ld a,$7F
  out (VCTRL),a
  ld l,$80
  ld b,128
  call vburst
  ; paleta de fondo
  ld a,(palq)
  cp $FF
  jr z,@nopal
  add a,a
  add a,a
  add a,a
  add a,a
  ld hl,ui_bgpal           ; las tres de la carrera
  jr z,@ui
  ld hl,r_bgpal-16
  rst $08
@ui:
  xor a
  out (VCTRL),a
  ld a,$C0
  out (VCTRL),a
  ld b,16
  otir
  ld a,$FF
  ld (palq),a
@nopal:
  ; trama del fondo: se ve en las pestanas y queda negra dentro de los juegos
  ld a,(rmode)
  or a
  jr nz,@nowv              ; la carrera usa ese color para otra cosa
  ld a,15
  out (VCTRL),a
  ld a,$C0
  out (VCTRL),a
  ld a,(scr)
  cp 5
  ld a,$10
  jr nz,@wv
  ld a,(g_mode)            ; el menu de GAME (0) y ABOUT (4) cuentan como pestanas
  and 3
  ld a,$10
  jr z,@wv
  xor a
@wv:
  out (VDATA),a
@nowv:
  ; lineas de texto
  ld de,(lb0)
  ld a,d
  or a
  jr z,@l2
  ld hl,LBUF
  call tline
@l2:
  ld de,(lb1)
  ld a,d
  or a
  jr z,@done
  ld hl,LBUF+32
  call tline
@done:
  ; vumetros
  ld a,(vq_n)
  or a
  jr z,@novu
  ld ix,vq
  ld hl,VBUF
@vu:
  push af
  ld e,(ix+0)
  ld d,(ix+1)
  inc ix
  inc ix
  ld b,16
  call vline
  pop af
  dec a
  jr nz,@vu
  ld (vq_n),a
@novu:
  ld l,a
  ld h,a
  ld (lb0),hl
  ld (lb1),hl
  ld a,(scrx)
  neg
  out (VCTRL),a
  ld a,$88
  out (VCTRL),a
  ld a,$FF
  out (VCTRL),a
  ld a,$82
  out (VCTRL),a
  ld a,$E0
  out (VCTRL),a
  ld a,$81
  out (VCTRL),a
  xor a
  ld (nmi_ready),a
  ld a,(rmode)             ; desde este cuadro se ve la tabla recien preparada
  or a
  jr z,@audio
  ld hl,rshow
  ld a,(hl)
  xor 1
  ld (hl),a
  call race_split
  jr @audio
@novid:
  ld a,(rastp+1)           ; carrera sin cuadro nuevo a tiempo: se repite la division
  or a
  call nz,race_split
@audio:
  ld hl,frame
  inc (hl)
  ld a,8                   ; el motor lee la cancion: RAM con bateria en el slot 2
  ld (MAPCTL),a
  call audio
  ld a,(mapctl)
  ld (MAPCTL),a
  pop iy
  pop ix
  pop hl
  pop de
  pop bc
  pop af
  ei
  ret

; B bytes (multiplo de 16) de HL al puerto C, solo en el borde
vburst:
  outi
  outi
  outi
  outi
  outi
  outi
  outi
  outi
  outi
  outi
  outi
  outi
  outi
  outi
  outi
  outi
  jr nz,vburst
  ret

; linea de 32 tiles de HL, con sus atributos en HL+64, en la direccion DE
tline:
  ld a,e
  out (VCTRL),a
  ld a,d
  out (VCTRL),a
  ld d,h
  ld a,l
  add a,64
  ld e,a
  ld b,32
@l:
  ld a,(hl)
  out (VDATA),a
  inc l
  ld a,(de)
  out (VDATA),a
  inc e
  djnz @l
  ret

; B tiles de HL en la direccion DE
vline:
  ld a,e
  out (VCTRL),a
  ld a,d
  out (VCTRL),a
@l:
  ld a,(hl)
  out (VDATA),a
  inc hl
  xor a
  nop
  out (VDATA),a
  djnz @l
  ret

.include "audio.asm"
.include "fm.asm"
.include "game.asm"
.include "race.asm"
.include "splash.asm"
.include "rooms.asm"
.include "mixer.asm"
.include "roll.asm"
.include "data.asm"
.include "../build/gen.asm"
