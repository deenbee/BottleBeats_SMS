; ============================================================
;  Pestana ROL: piano roll de BASS, SYN1 y SYN2, de a una pista
;  Edita las mismas celdas que TRK. Se ven 16 notas; la vista sigue al cursor por las 5 octavas
; ============================================================
RL_ROWS = 16

.ram
rl_trk:    .res 1          ; pista: 0 bajo, 1 y 2 synths
rl_top:    .res 1          ; nota de la fila de arriba (0-59)
rl_pit:    .res 3          ; nota del cursor en cada pista
.code

u_roll:
  call set_ptr
  ld a,(new)
  ld e,a
  ld a,(pad)
  and B_B
  jr nz,@mod
  ld hl,curx+7             ; paso
  ld a,(hl)
  bit 0,e
  jr z,@1
  inc a
@1:
  bit 1,e
  jr z,@2
  dec a
@2:
  and 15
  ld (hl),a
  call roll_pit            ; nota
  bit 3,e
  jr z,@3
  cp 59
  jr nc,@3
  inc (hl)
@3:
  bit 2,e
  jr z,@4
  ld a,(hl)
  or a
  jr z,@4
  dec (hl)
@4:
  call roll_view
  call nz,roll_dirty
  ld a,1
  ld (dirty+21),a
  bit 7,e
  ret z
  ; boton 2: pone la nota; sobre la misma nota pasa a OFF, y de OFF a vacio, como en TRK
  call roll_pit
  add a,2
  ld b,a
  ld a,(rl_trk)
  ld c,a
  ld hl,last_note
  rst $08
  ld (hl),b
  call roll_cell
  call roll_dirty
  ld a,(hl)
  or a
  jp z,toggle_note
  cp 1
  jp z,toggle_note
  cp b
  ld (hl),b
  jp nz,preview_x
  ld (hl),1
  ret
@mod:
  ld a,e
  and B_L+B_R
  jr z,@inst
  ld a,(rl_trk)            ; 1 + izquierda o derecha: otra pista
  bit 0,e
  jr z,@l
  inc a
  cp 3
  jr c,@t
  xor a
  jr @t
@l:
  sub 1
  jr nc,@t
  ld a,2
@t:
  ld (rl_trk),a
  call roll_focus
  jp all_dirty
@inst:                     ; 1 + arriba o abajo: instrumento
  call delta
  ld a,b
  or a
  ret z
  call roll_cell           ; C = pista
  ld a,1
  ld (dirty+21),a
  ld a,(hl)
  cp 2
  jr c,@next               ; sin nota: el de la proxima que se ponga
  push hl
  ld de,16
  add hl,de
  ld a,(hl)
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
  pop hl
  jp preview_x
@next:
  ld hl,last_inst
  ld a,c
  rst $08
  add a,b
  and 15
  ld (hl),a
  ret

; HL = nota del cursor en la pista actual, A = su valor
roll_pit:
  ld a,(rl_trk)
  ld hl,rl_pit
  rst $08
  ret
; HL = celda bajo el cursor, C = pista. Conserva B
roll_cell:
  ld a,(rl_trk)
  ld c,a
  ld hl,voff
  rst $08
  ld hl,curx+7
  add a,(hl)
  jp pat_at

; la vista sigue al cursor. NZ si se movio. Conserva DE
roll_view:
  call roll_pit
  ld b,a
  ld hl,rl_top
  ld a,(hl)
  ld c,a
  cp b
  jr nc,@1
  ld a,b
@1:
  sub RL_ROWS-1
  jr nc,@2
  xor a
@2:
  cp b                     ; A = fila de abajo
  jr c,@3
  ld a,b
@3:
  cp 60-RL_ROWS
  jr c,@4
  ld a,60-RL_ROWS
@4:
  add a,RL_ROWS-1
  ld (hl),a
  cp c
  ret

roll_dirty:                ; la grilla y sus datos
  push hl
  push bc
  ld hl,dirty+4
  ld b,18
@l:
  ld (hl),1
  inc hl
  djnz @l
  pop bc
  pop hl
  ret

; al entrar, o al cambiar de pista o de patron: centra la vista en las notas que haya
roll_focus:
  call set_ptr
  ld a,(rl_trk)
  ld hl,voff
  rst $08
  call pat_at
  ld bc,16*256             ; C = primera nota
  ld de,$00FF              ; D = la mas alta, E = la mas baja
@l:
  ld a,(hl)
  inc hl
  cp 2
  jr c,@n
  inc c
  dec c
  jr nz,@f
  ld c,a
@f:
  cp d
  jr c,@lo
  ld d,a
@lo:
  cp e
  jr nc,@n
  ld e,a
@n:
  djnz @l
  ld a,c
  or a
  jr nz,@some
  ld a,(rl_trk)            ; vacia: la ultima nota usada
  ld hl,last_note
  rst $08
  ld c,a
  ld d,a
  ld e,a
@some:
  call roll_pit
  dec c
  dec c
  ld (hl),c
  ld a,d
  add a,e
  srl a
  add a,RL_ROWS/2-2
  ld (rl_top),a
  jp roll_view

; ------------------------------------------------------------
b_roll:
  cp 3
  jr nz,@g
  ld a,(rl_trk)
  add a,8
  ld (tmp1),a
  call lane_label
  ld a,GRAY
  ld (col),a
  ld a,8
  call at_x
  ld de,t_steps
  jp puts
@g:
  cp 21
  jp z,@info
  cp 20
  jp z,@offs
  sub 4
  ret c
  cp RL_ROWS
  ret nc
  ld (tmp0),a
  call set_ptr
  ld a,(tmp0)
  ld b,a
  ld a,(rl_top)
  sub b
  ld (tmp1),a              ; nota de la fila
@m:
  sub 12
  jr nc,@m
  add a,12
  ld hl,blackkey
  rst $08
  ld (tmp2),a
  ld a,3
  call at_x
  ld a,(tmp1)
  call roll_name
  ld a,(tmp2)
  add a,TK_KEY
  inc hl
  call @hi
  ld a,(tmp1)
  add a,2
  ld d,a                   ; D = nota de la fila, E = la que viene sonando
  ld e,0
  push hl
  ld a,c
  ld hl,voff
  rst $08
  call pat_at
  push hl
  pop ix
  pop hl
  ld b,e
@l:
  ld a,(ix+0)
  or a
  jr z,@hold
  ld e,a
  cp d
  jr nz,@empty
  ld a,M_NOTE
  add a,c
  jr @lo
@hold:
  ld a,e
  cp d
  jr nz,@empty
  call step_kind
  jr c,@tail
  jr nz,@dim
@tail:
  ld a,TK_TAIL
  call @hi
  jr @n
@empty:
  call step_kind
  ld a,M_OFF
  jr c,@k
  ld a,M_OFFB
  jr z,@k
@dim:
  ld a,M_DIM
  jr @lo
@k:                        ; filas de teclas negras, mas oscuras
  ld (tmp3),a
  ld a,(tmp2)
  or a
  ld a,(tmp3)
  jr z,@lo
  sub M_OFF-TK_DARK&255
  call @hi
  jr @n
@lo:
  ld (hl),a
  inc hl
@n:
  inc ix
  inc b
  ld a,b
  cp 16
  jr c,@l
  ; a la derecha, las tres pistas
  ld a,(tmp0)
  cp 3
  ret nc
  ld c,a
  ld a,RED
  ld (col),a
  ld a,25
  call at_x
  ld a,(rl_trk)
  cp c
  ld a,'>'
  jr z,@cur
  ld a,' '
@cur:
  call putc
  ex de,hl
  ld a,c
  add a,a
  add a,a
  ld hl,lane_tiles+32
  rst $08
  ld bc,4
  ldir
  ret
; tile A del segundo bloque
@hi:
  ld (hl),a
  set 6,l
  ld (hl),1
  res 6,l
  inc hl
  ret
@offs:                     ; fila de los OFF, que cortan la nota
  ld a,GRAY
  ld (col),a
  ld a,3
  call at_x
  ld de,t_notes+4
  call puts
  call set_ptr
  push hl
  ld a,(rl_trk)
  ld hl,voff
  rst $08
  call pat_at
  ex de,hl
  pop hl
  ld a,8
  call at_x
  ld b,16
@ol:
  ld a,(de)
  inc de
  dec a
  ld a,RED
  ld (col),a
  ld a,'X'
  jr z,@op
  ld a,GRAY
  ld (col),a
  ld a,'.'
@op:
  call putc
  djnz @ol
  ret
@info:                     ; nota del cursor e instrumento
  call set_ptr
  ld a,2
  call at_x
  push hl
  call roll_pit
  pop hl
  call roll_name
  ld a,GRAY
  ld (col),a
  ld de,t_rlinst
  ld a,7
  call at_x
  call puts
  push hl
  call roll_cell
  ld a,(hl)
  cp 2
  ld de,16
  add hl,de
  ld b,(hl)
  jr nc,@in
  ld a,c
  ld hl,last_inst
  rst $08
  ld b,a
@in:
  pop hl
  xor a
  ld (col),a
  ld a,b
  jp puthex

; nombre de la nota A (0-59) en HL, con un color por octava. Devuelve C = pista
roll_name:
  push af
  ex de,hl
  ld hl,octcol-2
@o:
  inc hl
  inc hl
  sub 12
  jr nc,@o
  ld a,(hl)
  ld (col),a
  inc hl
  ld b,(hl)                ; paleta
  ex de,hl
  ld a,(rl_trk)
  ld c,a
  pop af
  add a,2
  push bc
  push hl
  call putnote
  pop hl
  pop bc
  ld d,3
@a:
  bit 0,b                  ; letras amarillas: estan en el segundo bloque
  jr z,@w
  ld a,(hl)
  push hl
  ld hl,ymap
  rst $08
  pop hl
  ld (hl),a
@w:
  set 6,l
  ld (hl),b
  res 6,l
  inc hl
  dec d
  jr nz,@a
  ret
octcol:    .byte RED,0, WHITE,8, WHITE,1, WHITE,9, GRAY,8     ; rojo, verde, amarillo, violeta y celeste

blackkey:  .byte 0,1,0,1,0,0,1,0,1,0,1,0

s_roll:
  ld a,(curx+7)
  call times8
  add a,64
  ld e,a
  call roll_pit
  ld b,a
  ld a,(rl_top)
  sub b
  call times8
  add a,32
  ld d,a
  ld c,34
  call spr
  ld a,(rl_trk)
  ld hl,led+8
  rst $08
  or a
  ld de,24*256+48
  ld c,6
  call nz,spr
  ld a,(play)
  or a
  ret z
  ld a,(vis_pat)
  ld hl,cur_pat
  cp (hl)
  ret nz
  ld a,(vis_step)
  call times8
  add a,64
  ld e,a
  ld d,16
  ld c,4
  jp spr
