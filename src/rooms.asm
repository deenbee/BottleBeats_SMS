; ============================================================
;  Cuartos de fondo de Bottle Shooter, uno por nivel. Sus tiles ocupan el lugar de los
;  colores de SYN y TRK: se cargan al entrar al juego y se devuelven al salir.
;  Banco 7: tiles. Banco 6, detras de la pantalla de inicio: mapas y listas de tiles
; ============================================================
.ram
g_room:    .res 1          ; cuarto cargado, $FF ninguno
wk_who:    .res 1          ; quien cruza
wk_x:      .res 2          ; su posicion, en medios puntos
wk_up:     .res 1          ; cuantos de sus tiles ya estan en la memoria de video
.code

; en cada cuadro: carga el cuarto que corresponde al nivel, o devuelve los tiles de TRK
room_check:
  ld b,$FF
  ld a,(scr)
  cp 5
  jr nz,@w
  ld a,(g_mode)
  dec a
  jr nz,@w
  ld a,(g_level)
  dec a
@m:
  cp RM_N
  jr c,@r
  sub RM_N
  jr @m
@r:
  ld b,a
@w:
  ld hl,g_room
  ld a,(hl)
  cp b
  ret z
  ld (hl),b
  inc a                    ; recien entra al juego
  call z,walk_in
  ld a,1                   ; pantalla apagada: un parpadeo de unos cuadros
  ld e,$A0
  call vreg
  ld a,(g_room)
  inc a
  jr z,@back
  add a,3                  ; paletas 4 en adelante
  call room_pal
  xor a                    ; tapa la columna 0: por ahi entra de a poco, y al temblar no se ensucia
  ld e,$26
  call vreg
  call room_tiles
  call room_map
  jr @on
@back:
  call room_pal            ; A = 0
  ld e,$06
  call vreg
  ld hl,$C010
  call vaddr
  ld hl,ui_spal
  ld bc,16
  call vcopy
  ld a,3
  call rom_on
  ld hl,WK_VRAM
  call vaddr
  ld hl,$8000+UI_BG+WK_VRAM-$6000
  ld bc,UI_SPR-WK_VRAM+$6000
  call vcopy
  ld hl,$7800              ; que no se vean las letras con los tiles cambiados
  call vaddr
  ld bc,1536
@z:
  xor a
  out (VDATA),a
  dec bc
  ld a,b
  or c
  jr nz,@z
@on:
  call sram_on
  jp all_dirty             ; la interrupcion vuelve a encender la pantalla, ya con la paleta nueva

room_pal:
  ld (palcur),a
  ld (palq),a
  ret

room_tiles:
  ld hl,RM_VRAM
  call vaddr
  ld a,6
  call rom_on
  ld a,(g_room)
  ld hl,rm_list
  rst $10
  ld de,RM_LISTS
  add hl,de
  ld b,(hl)                ; cuantos
  inc hl
@t:
  push bc
  ld a,6
  ld (MAPSLOT2),a
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,7
  ld (MAPSLOT2),a
  ex de,hl
  ld bc,32*256+VDATA
@o:
  outi
  jr nz,@o
  ex de,hl
  pop bc
  djnz @t
  ret

; HL = mapa del cuarto cargado, con su banco puesto
room_ptr:
  ld a,6
  call rom_on
  ld a,(g_room)
  ld hl,rm_ptr
  rst $10
  ret

room_map:
  call room_ptr
  push hl
  ld hl,$7900              ; fila 4
  call vaddr
  pop hl
  ld bc,576
@l:
  ld a,(hl)
  out (VDATA),a
  inc hl
  dec bc
  ld a,1
  out (VDATA),a
  ld a,b
  or c
  jr nz,@l
  ret

; la fila C (4 a 21) del cuarto en la linea que se esta armando. Conserva C
room_line:
  ld a,(g_room)
  inc a
  ret z
  ld a,c
  sub 4
  ret c
  cp 18
  ret nc
  push bc
  ld l,a                   ; * 32
  ld h,0
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  push hl
  call room_ptr
  pop de
  add hl,de
  ld de,(lbase)
  push de
  ld bc,32
  ldir
  pop hl
  set 6,l
  ld b,32
@a:
  ld (hl),1
  inc l
  djnz @a
  call sram_on
  pop bc
  ret

; Los que cruzan el cuarto, por turno: wk_tab da direccion de los tiles, cantidad y velocidad. Van ultimos en la
; lista de sprites: quedan detras de todo y, si una linea junta mas de 8, se recortan ellos y no una botella
walk_in:                   ; el proximo, unos segundos antes de asomar
  xor a
  ld (wk_up),a
  ld hl,-296
  ld (wk_x),hl
  ret

walker:
  ld a,(g_room)
  inc a
  ret z
  ld a,(wk_who)
  add a,a
  add a,a
  ld e,a
  ld d,0
  ld ix,wk_tab
  add ix,de
  ld a,(wk_up)
  cp (ix+2)
  jr c,walk_load           ; todavia esta afuera: un tile por cuadro
@move:
  ld hl,(wk_x)
  ld e,(ix+3)
  ld d,0
  add hl,de
  ld (wk_x),hl
  bit 7,h
  jr nz,@draw
  ld a,h
  cp 2
  jr c,@draw
  ld a,(wk_who)            ; salio por la derecha
  inc a
  cp WK_N
  jr c,@who
  xor a
@who:
  ld (wk_who),a
  jr walk_in
@draw:
  ld a,l                   ; un paso cada 8 puntos
  and 16
  ld c,a
  sra h
  rr l                     ; HL = x, con signo
  ld a,c
  or a
  ld c,WK_TILE
  ld d,112
  jr z,@b
  inc d                    ; con las piernas abiertas el cuerpo baja 1 punto
@b:
  push af
  ld b,4
  call @part
  pop af
  ld d,144
  ld b,2
  push af
  jr nz,@legs              ; abiertas: 12 a 17; juntas: 18 a 23
  ld c,WK_TILE+18
@legs:
  call @part
  pop af
  ld b,a
  ld a,(ix+2)
  cp 25
  ret c
  ld de,24                 ; el perro va adelante: 24 a 29 y 30 a 35
  add hl,de
  ld a,b
  or a
  ld bc,2*256+WK_TILE+24
  ld d,144
  jr nz,@part
  ld c,WK_TILE+30
; B filas de 3 tiles desde C, en x = HL, y = D. Conserva HL
@part:
  push bc
  push hl
  ld b,3
@c:
  ld a,h
  or a
  ld e,l
  call z,spr
  push bc
  ld bc,8
  add hl,bc
  pop bc
  inc c
  djnz @c
  pop hl
  ld a,c
  pop bc
  ld c,a
  ld a,d
  add a,8
  ld d,a
  djnz @part
  ret

; carga el tile A del que viene, y con el primero sus colores. La interrupcion no toca la VRAM hasta que el cuadro este listo
walk_load:
  ld c,a
  inc a
  ld (wk_up),a
  ld l,c
  ld h,0
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  push hl
  ld de,WK_VRAM
  add hl,de
  call vaddr
  ld a,4
  call rom_on
  pop hl
  ld e,(ix+0)
  ld d,(ix+1)
  add hl,de
  push bc
  ld bc,32
  call vcopy
  pop bc
  call sram_on
  ld a,c
  or a
  ret nz
  ld a,(wk_who)
  add a,a
  add a,a
  ld c,a
  add a,a
  add a,c                  ; * 12
  ld e,a
  ld d,0
  ld hl,wk_pal
  add hl,de
  ld b,6
@wp:
  ld e,(hl)
  inc hl
  ld a,(hl)
  inc hl
  push hl
  push af
  ld l,e
  ld h,$C0
  call vaddr
  pop af
  out (VDATA),a
  pop hl
  djnz @wp
  ret
