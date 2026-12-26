; ============================================================
;  Pantalla de inicio: la botella vierte pads que se apilan. Dura unos 3 segundos;
;  cualquier boton la salta. Corre sin interrupciones, antes de preparar la interfaz.
;  Banco 6: 4 niveles de paletas (32 bytes), tabla de nombres, pads e imagen
; ============================================================
sp_t = tmpat               ; cuadro
sp_lv = tmpat+1            ; nivel de brillo 0-3
sp_p = tmpat+2             ; punto del primer pad
sp_k = tmpat+3             ; pads ya apilados
sp_wait = tmpat+4          ; cuadros hasta el proximo
sp_out = tmpat+5           ; apagandose
sp_top = tmpat+6           ; altura de la pila
sp_new = tmpat+7           ; hay un pad de la pila para dibujar

SP_FRAMES = 220

splash:
  ld a,6
  call rom_on
  ld hl,$7800              ; tabla de nombres
  call vaddr
  di
  ld hl,$8080
  ld bc,1536
  call vcopy
  ld hl,SP_PADV
  call sp_addr
  ld hl,$8680
  ld bc,SP_PADS
  call vcopy
  ld hl,$4000
  call sp_addr
  ld hl,$8680+SP_PADS
  ld bc,SP_IMG
  call vcopy
  ld a,184
  ld (sp_top),a
  ld a,58
  ld (sp_wait),a
  xor a
  call sp_pal
  ld a,$D0
  ld (SATY),a
  call sp_sat
  ld a,$C0                 ; pantalla encendida, sin interrupcion de cuadro
  out (VCTRL),a
  ld a,$81
  out (VCTRL),a
  in a,(VCTRL)
@frame:
  in a,(VCTRL)
  rla
  jr nc,@frame
  call sp_sat
  ld a,(sp_lv)
  call sp_pal
  ld a,(sp_new)
  or a
  call nz,sp_put
  call sp_step
  ; brillo: un nivel cada 4 cuadros
  ld hl,sp_t
  inc (hl)
  ld a,(hl)
  and 3
  jr nz,@keys
  ld hl,sp_lv
  ld a,(sp_out)
  or a
  jr nz,@down
  ld a,(hl)
  cp 3
  jr z,@keys
  inc (hl)
  jr @keys
@down:
  ld a,(hl)
  or a
  jr z,@end
  dec (hl)
@keys:
  ld a,(sp_t)
  cp SP_FRAMES
  jr nc,@bye
  in a,(JOY)
  cpl
  and $30
  jr nz,@bye
  ld a,(pausereq)
  or a
  jr z,@frame
@bye:
  ld a,1
  ld (sp_out),a
  jr @frame
@end:
  ld a,$80
  out (VCTRL),a
  ld a,$81
  out (VCTRL),a
  ld bc,0                  ; el boton que la salto no cuenta en el programa: espera a que se suelte, 1 segundo como mucho
@rel:
  in a,(JOY)
  cpl
  and $30
  jr z,@done
  dec bc
  ex (sp),hl
  ex (sp),hl
  ld a,b
  or c
  jr nz,@rel
@done:
  xor a
  ld (pausereq),a
  jp sram_on

sp_addr:
  ld a,l
  out (VCTRL),a
  ld a,h
  out (VCTRL),a
  ret

; paletas del nivel A
sp_pal:
  rrca
  rrca
  rrca
  ld l,a
  ld h,$80
  xor a
  out (VCTRL),a
  ld a,$C0
  out (VCTRL),a
  ld bc,32*256+VDATA
  otir
  ret

sp_sat:
  ld hl,$7F00
  call sp_addr
  ld hl,SATY
  ld bc,64*256+VDATA
  call vburst
  ld hl,$7F80
  call sp_addr
  ld hl,SATX
  ld b,128
  jp vburst

; dibuja en el fondo el pad recien apilado
sp_put:
  xor a
  ld (sp_new),a
  ld a,(sp_k)
  dec a
  call sp_pad
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,e
  out (VCTRL),a
  ld a,d
  out (VCTRL),a
  ld a,(hl)
  out (VDATA),a
  inc hl
  ld a,$09                 ; tiles 256 en adelante, paleta de los sprites
  out (VDATA),a
  ld a,(hl)
  ld (sp_top),a
  ret
; HL = datos del pad A de la pila
sp_pad:
  ld l,a
  ld h,0
  add hl,hl
  add hl,hl
  ld de,sp_pile
  add hl,de
  ret

; un cuadro: avanza los pads que caen y cuenta los de la pila
sp_step:
  ld hl,sp_wait
  dec (hl)
  jr nz,@fall
  ld (hl),3
  ld hl,sp_k
  ld a,(hl)
  cp SP_PILE
  jr nc,@fall
  inc (hl)
  ld a,1
  ld (sp_new),a
@fall:
  ld hl,sp_p
  ld a,(hl)
  add a,2
  cp SP_PTS
  jr c,@p
  sub SP_PTS
@p:
  ld (hl),a
  ld c,a                   ; C = punto de este pad
  ld ix,sp_drops
  ld de,SATY
  ld b,SP_N
@l:
  push bc
  ld a,(sp_t)              ; al principio salen de a uno: todavia no llego
  add a,a
  jr c,@go
  cp c
  jr c,@hide
@go:
  ld l,c
  ld h,0
  ld b,h
  add hl,hl
  add hl,bc
  ld bc,sp_path
  add hl,bc
  ld b,(hl)                ; x
  inc hl
  ld a,(sp_top)            ; llego a la pila
  cp (hl)
  jr c,@hide
  ld a,(hl)
  jr @y
@hide:
  ld a,$E0
@y:
  ld (de),a
  inc hl
  ld c,(hl)                ; tile
  ld h,d
  ld a,e
  add a,a
  or $80
  ld l,a
  ld a,b
  add a,(ix+0)
  ld (hl),a
  inc l
  ld a,c
  add a,(ix+1)
  ld (hl),a
  inc ix
  inc ix
  inc e
  pop bc
  ld a,c
  add a,SP_GAP
  cp SP_PTS
  jr c,@n
  sub SP_PTS
@n:
  ld c,a
  djnz @l
  ld a,$D0
  ld (de),a
  ret
