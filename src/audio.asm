; ============================================================
;  Motor de audio para el PSG SN76489: una vez por cuadro, dentro de la interrupcion
;  tono 1 = SYN1, tono 2 = SYN2, tono 3 = bajo y golpes de bateria, ruido = bateria
;  El tono no baja de 109 Hz. El bajo profundo sale por el ruido periodico, que divide
;  por 16 la frecuencia del tono 3, mientras la bateria no ocupe ese canal.
; ============================================================
; campos de cada voz (IX)
STAGE = 0                  ; 0 nada, 1 ataque, 2 caida, 3 soltar
LVL = 1
NOTE = 2
INST = 3                   ; desplazamiento en s_inst
FX = 4
PAR = 5
PERL = 6
PERH = 7
WAVE = 8                   ; 0 square, 1 pluck, 2 buzz, 3 octave. En el bajo: 0 profundo, resto square
TIME = 9
ARP = 10
RT = 11
SW = 12
VPH = 13
GATE = 14
OUTL = 15
OUTH = 16
VOL = 17
VBIT = 18                  ; fijos: bit de silencio, pista en el patron, numero de pista
VOFF = 19
TRACK = 20
KON = 21                   ; nota nueva para el FM
PATCH = 22                 ; voz del FM
VSIZE = 23

PSG_T3 = $C0

.ram
V0:        .res VSIZE
V1:        .res VSIZE
V2:        .res VSIZE
a_start:   .res 1
stop_req:  .res 1
a_step:    .res 1
a_pat:     .res 1
a_pos:     .res 1
pv_req:    .res 1          ; $FF nada, 0-7 bateria, 8-10 melodia, 11-18 segunda pagina
pv_note:   .res 1
pv_inst:   .res 1
pv_par:    .res 1
aptr:      .res 2
nptr:      .res 2
tptr:      .res 2
acc:       .res 2
thr:       .res 2
at0:       .res 1
at1:       .res 1
at_note:   .res 1
at_inst:   .res 1
at_par:    .res 1
rng:       .res 1
n_on:      .res 1
n_att:     .res 1
n_lane:    .res 1          ; fila que ocupa cada canal, para los vumetros
n_vol:     .res 1
t_on:      .res 1
t_lane:    .res 1
t_vol:     .res 1
lastnz:    .res 1          ; ultimo control de ruido escrito
led:       .res 19         ; 0-7 bateria, 8-10 melodia, 11-18 segunda pagina de bateria
d_used:    .res 1          ; canales que ya tomo este paso: bit 0 ruido, 1 tono, 2 PSG libre en FM
t_att:     .res 1          ; atenuacion del golpe sin acento (segunda pagina)
x_on:      .res 1          ; golpe agudo de la segunda pagina en FM: tono 3 del PSG
xptr:      .res 2
x_lane:    .res 1
x_att:     .res 1
x_vol:     .res 1
.code

voice_init:
  .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0, 1,32,0, 0,0
  .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0, 2,80,1, 0,0
  .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0, 4,128,2, 0,0

audio:
  ld a,(fm_want)
  ld hl,fm_on
  cp (hl)
  call nz,fm_switch
  ld a,(rng)               ; LFSR de 8 bits
  add a,a
  jr nc,@r
  xor $1D
@r:
  ld (rng),a

  ld a,(stop_req)
  or a
  jr z,@nostop
  xor a
  ld (stop_req),a
  ld ix,V0
  ld de,VSIZE
  ld b,3
@rel:
  ld a,(ix+STAGE)
  or a
  jr z,@r1
  ld (ix+STAGE),3
@r1:
  add ix,de
  djnz @rel
@nostop:

  ld a,(play)
  or a
  jr z,@idle
  ld a,(a_start)
  or a
  jr z,@tick
  xor a
  ld (a_start),a
  ld h,a
  ld l,a
  ld (acc),hl
  call set_thr0
  call do_step
  jr @idle
@tick:
  ld hl,(acc)
  ld a,(s_bpm)
  ld e,a
  ld d,0
  add hl,de
  ld (acc),hl
  ld de,(thr)
  or a
  sbc hl,de
  jr c,@idle
  ld (acc),hl
  call set_thr
  call do_step
@idle:
  call do_preview
  ld a,(fm_on)             ; en FM los golpes salen un cuadro despues, con el resto
  ld hl,fm_skip
  and (hl)
  call z,drums_out
  ld ix,V0
  call voice
  ld ix,V1
  call voice
  ld ix,V2
  call voice
  ld a,(fm_on)
  or a
  push af
  call z,voices_out
  pop af
  jr z,@nofm
  call x_out
  call fm_out
@nofm:
  ld a,(scr)               ; los juegos no muestran las luces y necesitan el tiempo
  cp 5
  ret z
  ld hl,led
  ld b,19
@ld:
  ld a,(hl)
  or a
  jr z,@ln
  dec (hl)
@ln:
  inc hl
  djnz @ld
  ret

; pasos/cuadro = BPM*4/60 / fps = BPM / (fps*15)
; El swing alarga los pasos impares (1,3,5...) y acorta los pares
set_thr:
  ld a,(a_step)            ; paso que esta por sonar
  rra
  jr nc,set_thr0
  call swing
  or a
  sbc hl,de
  ld (thr),hl
  ret
set_thr0:
  call swing
  add hl,de
  ld (thr),hl
  ret
; HL = base, DE = swing * 16
swing:
  ld a,(s_swing)
  add a,a
  add a,a
  add a,a
  add a,a
  ld e,a
  ld d,0
  ld hl,(base)
  ret

; ------------------------------------------------------------
do_step:
  ld a,1
  ld (fm_skip),a
  xor a
  ld (d_used),a
  ld a,(a_pat)
  ld (vis_pat),a
  call pat_addr
  ld (aptr),hl
  ld a,(a_pos)
  ld (vis_pos),a
  ld a,(a_step)
  ld (vis_step),a
  ; baterias
  ld e,a
  ld d,0
  add hl,de
  ld a,(mute_d)
  cpl
  and (hl)
  jr z,@nodr
  ld de,16
  add hl,de
  ld b,(hl)
  ld hl,g_trig             ; para los juegos
  inc (hl)
  call drum_hit
@nodr:
  ld a,(a_pat)             ; s_pat2 + patron * 32 + paso
  rrca
  rrca
  rrca
  ld l,a
  and 3
  add a,hi(s_pat2)
  ld h,a
  ld a,(vis_step)
  xor l
  and $1F
  xor l
  ld l,a
  ld a,(mute_x)
  cpl
  and (hl)
  jr z,@nox
  ld c,a
  ld de,16
  add hl,de
  ld b,(hl)                ; no cuenta para los juegos: ya caen botellas con la primera pagina
  call drum_x
@nox:
  ; melodia
  ld ix,V2
  call @mel
  ld ix,V1
  call @mel
  ld ix,V0
  call @mel
  ; avanzar
  ld a,(a_pat)
  ld hl,s_plen
  rst $08
  ld b,a
  ld hl,a_step
  inc (hl)
  ld a,(hl)
  cp b
  ret c
  ld (hl),0
  ld a,(play)
  cp 2
  jr z,@song
  ld a,(cur_pat)           ; el patron elegido entra al terminar el actual
  ld (a_pat),a
  ret
@song:
  ld a,(s_len)
  ld b,a
  ld a,(a_pos)
  inc a
  cp b
  jr c,@sp
  xor a
@sp:
  ld (a_pos),a
  ld hl,s_order
  rst $08
  ld (a_pat),a
  ret
@mel:
  ld a,(mute_m)
  and (ix+VBIT)
  ret nz
  ld a,(vis_step)
  add a,(ix+VOFF)
  ld hl,(aptr)
  ld e,a
  ld d,0
  add hl,de
  ld de,16
  ld a,(hl)
  ld (at_note),a
  add hl,de
  ld a,(hl)
  ld (at_inst),a
  add hl,de
  ld a,(hl)
  ld (at_par),a
  ld (ix+GATE),d
  jp trig

; ------------------------------------------------------------
; Prueba de un sonido con el secuenciador parado
do_preview:
  ld a,(pv_req)
  cp $FF
  ret z
  ld hl,pv_req
  ld (hl),$FF
  ld hl,d_used
  ld (hl),0
  cp 11
  jr nc,@px
  cp 8
  jr nc,@mel
  ld hl,bits
  rst $08
  ld b,$FF
  jr drum_hit
@px:
  sub 11
  ld hl,bits
  rst $08
  ld c,a
  ld b,$FF
  jp drum_x
@mel:
  sub 8
  ld ix,V0
  jr z,@v
  ld ix,V1
  dec a
  jr z,@v
  ld ix,V2
@v:
  ld hl,(pv_note)          ; nota e instrumento
  ld (at_note),hl
  ld a,(pv_par)
  ld (at_par),a
  ld (ix+GATE),24
  jp trig

; ------------------------------------------------------------
; A = mascara de filas, B = mascara de acentos
drum_hit:
  ld c,a
  ld a,(s_mix+1)           ; snare en volumen 0: tampoco tapa al resto
  cp 15
  jr nz,@sn
  res 1,c
@sn:
  ld hl,led                ; leds
  ld a,c
  ld d,8
@ld:
  rra
  jr nc,@l1
  ld (hl),6
@l1:
  inc hl
  dec d
  jr nz,@ld
  ld a,(fm_on)
  or a
  call nz,fm_drums
  ; --- ruido: SMPL con acento, y si no la primera fila de la lista
  ld a,b
  and c
  ld de,1*256+7            ; D = sonido, E = fila
  jp m,@loud
  ld hl,nz_list
@n:
  ld a,(hl)
  inc hl
  or a
  jr z,@nolist
  ld d,(hl)                ; en la lista el sonido es el numero de fila
  inc hl
  and c
  jr z,@n
  ld e,d
  and b
@loud:
  ld a,0
  jr nz,@att
  ld a,3
@att:
  ld (n_att),a
  jr @nset
@nolist:
  bit 7,c                  ; SMPL sin acento: el click del kick
  jr z,@tone
  ld d,0
  xor a
  ld (n_att),a
@nset:
  ld a,e
  ld (n_lane),a
  ld a,d
  or a                     ; el click del kick deja lugar a la segunda pagina
  ld hl,d_used
  jr z,@click
  set 0,(hl)
@click:
  ld hl,nmac
  rst $10
  ld (nptr),hl
  ld a,1
  ld (n_on),a
@tone:
  ; --- tono 3: SMPL, kick, snare, tom
  bit 7,c
  jr z,@tl
  ld de,3*256+7
  bit 7,b
  jr z,@tset
  ld d,1
  jr @tset
@tl:
  ld de,0
  bit 0,c
  jr nz,@tset
  ld de,1*256+1
  bit 1,c
  jr nz,@tset
  ld de,2*256+5
  bit 5,c
  ret z
@tset:
  ld a,e
  ld (t_lane),a
  dec a                    ; el cuerpo del snare tambien
  ld hl,d_used
  jr z,@body
  set 1,(hl)
@body:
  xor a
  ld (t_att),a
  ld a,(fm_on)
  or a
  ld a,d
  ld hl,tmac
  jr z,@tm
  ld hl,fmac               ; en FM los golpes son mas largos
@tm:
  rst $10
  ld (tptr),hl
  ld a,1
  ld (t_on),a
  ld (fm_tkon),a
  ret

; ------------------------------------------------------------
; Segunda pagina de bateria. C = filas, B = acentos. Cada golpe toma los canales que queden libres.
; Suena completa tambien dentro de los juegos; ahi solo se ahorran las luces, que no se ven
drum_x:
  ld a,(scr)
  cp 5
  jr z,@go
  ld hl,led+11
  ld a,c
  ld d,8
@ld:
  rra
  jr nc,@l1
  ld (hl),6
@l1:
  inc hl
  dec d
  jr nz,@ld
@go:
  ld ix,x_tab
  ld d,8
@l:
  ld a,(ix+0)
  and c
  jr z,@n
  push bc
  push de
  and b
  ld e,0                   ; E = atenuacion por falta de acento, D = fila
  jr nz,@ac
  ld e,3
@ac:
  ld d,(ix+1)
  ld a,d
  call mix_abs
  cp 15
  jr z,@s                  ; volumen 0: no ocupa canales
  ld a,(ix+2)
  cp $FF
  jr z,@t
  ld hl,d_used
  bit 0,(hl)
  jr nz,@t
  set 0,(hl)
  ld hl,nmac
  rst $10
  ld (nptr),hl
  ld a,d
  ld (n_lane),a
  ld a,e
  ld (n_att),a
  ld a,1
  ld (n_on),a
@t:
  ld a,(ix+3)
  cp $FF
  jr z,@s
  ld b,a
  and $7F
  ld c,a
  ld a,(fm_on)
  or a
  ld hl,tmac
  jr z,@tone
  bit 7,b
  jr nz,@x
  ld hl,fmac
@tone:
  ld a,(d_used)
  bit 1,a
  jr nz,@s
  or 2
  ld (d_used),a
  ld a,c
  rst $10
  ld (tptr),hl
  ld a,d
  ld (t_lane),a
  ld a,e
  ld (t_att),a
  ld a,1
  ld (t_on),a
  ld (fm_tkon),a
  jr @s
@x:
  ld a,(d_used)
  bit 2,a
  jr nz,@s
  or 4
  ld (d_used),a
  ld a,c
  rst $10
  ld (xptr),hl
  ld a,d
  ld (x_lane),a
  ld a,e
  ld (x_att),a
  ld a,1
  ld (x_on),a
@s:
  pop de
  pop bc
@n:
  inc ix
  inc ix
  inc ix
  inc ix
  dec d
  jr nz,@l
  ret

; golpe agudo en FM, un cuadro despues del paso como el resto de la bateria
x_out:
  ld a,(fm_skip)
  or a
  ret nz
  ld a,(x_on)
  or a
  ret z
  ld hl,(xptr)
  ld a,(hl)
  cp $FF
  jr z,@end
  ld b,a
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld (xptr),hl
  ld hl,x_att
  call soften
  ld a,(x_lane)
  call mixvol
  ld (x_vol),a
  ld b,a
  ex de,hl
  ld c,PSG_T3
  call psg_fold
  ld a,b
  ld b,$D0
  jp psg_vol
@end:
  xor a
  ld (x_on),a
  ld a,$DF
  out (PSG),a
  ret
; volumen B menos la atenuacion (HL), sin bajar de 1
soften:
  ld a,b
  sub (hl)
  jr z,@1
  ld b,a
  ret nc
@1:
  ld b,1
  ret

; ------------------------------------------------------------
; Dispara la voz IX con at_note / at_inst / at_par
trig:
  ld a,(at_inst)
  rrca
  rrca
  rrca
  rrca
  and 15
  ld b,a                   ; B = efecto
  cp FX_PRB
  jr nz,@np
  call random
  and $0F
  ld c,a
  ld a,(at_par)
  and $0F
  cp c
  ret c                    ; no salio en el sorteo
@np:
  ld a,(at_note)
  or a
  jr nz,@has
  or b                     ; solo efecto
  ret z
  ld (ix+FX),b
  ld a,(at_par)
  ld (ix+PAR),a
  ld a,b
  cp FX_WAV
  ret nz
  ld a,(at_par)
  and 3
  ld (ix+WAVE),a
  ld e,a
  jp fm_wave
@has:
  cp 1
  jr nz,@note
  ld a,(ix+STAGE)
  or a
  ret z
  ld (ix+STAGE),3
  ret
@note:
  sub 2
  ld c,a                   ; C = nota
  ld a,(ix+TRACK)
  ld hl,led+8
  rst $08
  ld (hl),6
  ld hl,g_trig
  inc (hl)
  ld a,b
  cp FX_RND
  jr nz,@nr
  ld a,(at_par)            ; nota al azar en la escala pentatonica menor
  and 7
  ld e,a
@rl:
  call random
  and 7
  cp e
  jr z,@rok
  jr nc,@rl
@rok:
  ld hl,penta
  rst $08
  add a,c
  cp 60
  jr c,@rk
  sub 12
@rk:
  ld c,a
@nr:
  ld (ix+NOTE),c
  ld a,(at_inst)
  and 15
  add a,a
  add a,a
  add a,a
  ld (ix+INST),a
  ld hl,s_inst+4
  rst $08
  push af                  ; bits 0-1 onda, 4-7 voz del FM
  and 3
  ld e,a
  ld a,(at_par)
  ld (ix+PAR),a
  ld (ix+FX),b
  ld a,b
  cp FX_WAV
  jr nz,@d
  ld a,(at_par)
  and 3
  ld e,a
@d:
  ld (ix+WAVE),e
  pop af
  call fm_patch
  ld a,b
  cp FX_SLD
  jr nz,@hard
  ld a,(ix+STAGE)          ; slide: si ya suena, no reinicia la envolvente
  or a
  jr z,@hard
  cp 3
  ret nz
@hard:
  ld a,c
  call period
  ld (ix+PERL),l
  ld (ix+PERH),h
  xor a
  ld (ix+LVL),a
  ld (ix+TIME),a
  ld (ix+RT),a
  ld (ix+SW),a
  ld (ix+VPH),a
  ld (ix+STAGE),1
  ld (ix+KON),1
  ld (ix+ARP),2            ; el arpegio empieza en la nota base
  ret

; HL = periodo de la nota A
period:
  ld hl,(pertab)
  rst $10
  ret

random:
  push hl
  ld a,(rng)
  add a,a
  jr nc,@r
  xor $1D
@r:
  ld hl,frame
  xor (hl)
  jr nz,@nz
  ld a,$A7
@nz:
  ld (rng),a
  srl a
  srl a
  pop hl
  ret

; ------------------------------------------------------------
; Actualiza la voz IX
voice:
  ld a,(ix+STAGE)
  or a
  jr nz,@on
  ld (ix+VOL),a
  ret
@on:
  ld e,(ix+INST)
  ld d,0
  ld iy,s_inst
  add iy,de                ; IY = instrumento
  ld a,(ix+GATE)
  or a
  jr z,@ng
  dec (ix+GATE)
  jr nz,@ng
  ld (ix+STAGE),3
@ng:
  ; --- efectos de tiempo
  ld a,(ix+FX)
  cp FX_CUT
  jr nz,@nocut
  ld a,(ix+TIME)
  cp (ix+PAR)
  jr c,@nort
  ld (ix+STAGE),3
  jr @nort
@nocut:
  cp FX_RTG
  jr nz,@nort
  ld a,(ix+PAR)
  or a
  jr z,@nort
  inc (ix+RT)
  cp (ix+RT)
  jr nz,@nort
  ld (ix+RT),0
  ld (ix+LVL),$FF
  ld (ix+STAGE),2
  ld (ix+KON),1
@nort:
  inc (ix+TIME)
  jr nz,@tok
  dec (ix+TIME)
@tok:
  ; --- envolvente: C = nivel nuevo
  ld a,(ix+STAGE)
  dec a
  jr nz,@nat
  ld a,(iy+0)
  ld hl,atk_rate
  rst $08
  add a,(ix+LVL)
  jr c,@full
  cp $FF
  jr nz,@env
@full:
  ld (ix+STAGE),2
  ld a,$FF
  jr @env
@nat:
  dec a
  jr nz,@rel
  ld a,(iy+2)              ; nivel de sustain x 17
  ld b,a
  add a,a
  add a,a
  add a,a
  add a,a
  or b
  ld b,a
  ld a,(iy+1)
  ld hl,dec_rate
  rst $08
  ld c,a
  ld a,(ix+LVL)
  sub c
  jr c,@sus
  cp b
  jr nc,@env
@sus:
  ld a,b
  jr @env
@rel:
  ld a,(ix+LVL)
  sub $30
  jr nc,@env
  xor a
  ld (ix+STAGE),a
@env:
  ld (ix+LVL),a
  ; volumen final = nivel * VOLUME * volumen del mixer
  rrca
  rrca
  rrca
  rrca
  and 15
  ld b,(iy+3)
  call mul
  ld b,a
  ld a,(ix+TRACK)
  add a,8
  call mixvol
  ld (ix+VOL),a
  ; --- barrido de onda
  ld a,(iy+5)
  or a
  jr z,@nosw
  inc (ix+SW)
  cp (ix+SW)
  jr nc,@nosw
  ld (ix+SW),0
  ld a,(ix+WAVE)
  inc a
  and 3
  ld (ix+WAVE),a
@nosw:
  ; --- altura
  ld c,(ix+NOTE)
  ld a,(ix+FX)
  cp FX_ARP
  jr nz,@noarp
  ld a,(ix+ARP)
  inc a
  cp 3
  jr c,@a1
  xor a
@a1:
  ld (ix+ARP),a
  ld b,a
  or a
  jr z,@noarp
  ld a,(ix+PAR)
  dec b
  jr nz,@alo
  rrca
  rrca
  rrca
  rrca
@alo:
  and 15
  add a,c
  ld c,a
@noarp:
  ld a,c
  call period
  ld a,(ix+FX)
  cp FX_SLD
  call z,slide
  ld (ix+PERL),l
  ld (ix+PERH),h
  ex de,hl                 ; DE = periodo
  ; --- vibrato: B = profundidad, C = velocidad
  ld b,(iy+6)
  ld c,3
  ld a,(ix+FX)
  cp FX_VIB
  jr nz,@iv
  ld a,(ix+PAR)
  and 15
  ld b,a
  ld a,(ix+PAR)
  rrca
  rrca
  rrca
  rrca
  and 15
  ld c,a
  jr @vgo
@iv:
  ld a,(ix+TIME)           ; el vibrato del instrumento entra con retardo
  cp 12
  jr nc,@vgo
  ld b,0
@vgo:
  ld a,c
  add a,a
  add a,a
  add a,a
  add a,(ix+VPH)
  ld (ix+VPH),a
  and $F0
  or b
  rrca
  rrca
  rrca
  rrca                     ; profundidad * 16 + fase
  ld l,a
  ld h,hi(vibtab)
  ld a,(hl)
  ld l,a
  rla
  sbc a,a
  ld h,a
  add hl,de
  ld e,(iy+7)              ; desafinado
  ld d,0
  or a
  sbc hl,de
  ld (ix+OUTL),l
  ld (ix+OUTH),h
  ret

; A * B / 15, los dos de 0 a 15
mul:
  add a,a
  add a,a
  add a,a
  add a,a
  or b
  ld l,a
  ld h,hi(multab)
  ld a,(hl)
  ret
; volumen B por la fila A del mixer (0-18)
mixvol:
  ld hl,s_mix
  cp 11
  jr c,@a
  ld hl,s_mix2-11
@a:
  rst $08
  xor 15
  jr mul

; acerca el periodo de la voz IX al objetivo HL, a PAR por cuadro. Devuelve HL
slide:
  ex de,hl                 ; DE = objetivo
  ld l,(ix+PERL)
  ld h,(ix+PERH)
  ld c,(ix+PAR)
  ld b,0
  or a
  sbc hl,de                ; HL = diferencia
  jr c,@up
  sbc hl,bc
  jr c,@snap
  add hl,de
  ret
@up:
  add hl,bc
  jr c,@snap
  add hl,de
  ret
@snap:
  ex de,hl
  ret

; ------------------------------------------------------------
; Macros de bateria (ruido). El tono se resuelve en voices_out
drums_out:
  ld a,(n_on)
  or a
  ret z
  ld hl,(nptr)
  ld a,(hl)
  cp $FF
  jr z,@end
  inc hl
  ld c,(hl)                ; control
  inc hl
  ld (nptr),hl
  ld hl,n_att
  sub (hl)
  jr z,@one
  jr nc,@v
@one:
  ld a,1
@v:
  ld b,a
  ld a,(n_lane)
  call mixvol
  ld (n_vol),a
  ld b,$F0
  call psg_vol
  ld a,c
  jr psg_noise
@end:
  xor a
  ld (n_on),a
  ld a,(fm_on)             ; en PSG lo calla voices_out, que comparte el canal con el bajo
  or a
  ret z
  ld a,$FF
  out (PSG),a
  ret

; volumen A (0-15 lineal) en el registro B
psg_vol:
  ld hl,attab
  rst $08
  or b
  out (PSG),a
  ret
; control de ruido A. Escribirlo reinicia el registro: solo si cambia
psg_noise:
  ld hl,lastnz
  cp (hl)
  ret z
  ld (hl),a
  out (PSG),a
  ret
; periodo HL en el registro C, plegado por octavas hasta que entre
psg_fold:
  ld a,h
  cp 4
  jr c,psg_tone
  srl h
  rr l
  jr psg_fold
psg_tone:
  ld a,l
  and 15
  or c
  out (PSG),a
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ld a,h
  out (PSG),a
  ret

voices_out:
  ; --- tono 3: la bateria le gana al bajo
  ld a,(t_on)
  or a
  jr z,@bass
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
  call mixvol
  ld (t_vol),a
  ld b,a
  ex de,hl
  ld a,h
  cp 4
  jr c,@high
  ld a,(n_on)
  or a
  jr z,@deep
  ld hl,1023               ; sin el canal de ruido, el golpe se queda en el limite
  jr @high
@tend:
  xor a
  ld (t_on),a
@bass:
  ld a,(V0+VOL)
  ld b,a
  or a
  jr z,@high0
  ld hl,(V0+OUTL)          ; el bajo suena una octava por debajo de los synths
  add hl,hl
  ld a,h
  cp 4
  jr c,@high
  ld a,(V0+WAVE)
  or a
  jr nz,@high
  ld a,(n_on)
  or a
  jr nz,@high
@deep:                     ; ruido periodico: tono 3 mudo, frecuencia / 16
  ld de,8
  add hl,de
  srl h
  rr l
  srl h
  rr l
  srl h
  rr l
  srl h
  rr l
  ld c,PSG_T3
  call psg_tone
  ld a,$DF
  out (PSG),a
  ld a,b
  ld b,$F0
  call psg_vol
  ld a,$E3
  call psg_noise
  jr @pulses
@high0:
  ld hl,1
@high:
  ld c,PSG_T3
  call psg_fold
  ld a,b
  ld b,$D0
  call psg_vol
  ld a,(n_on)
  or a
  jr nz,@pulses
  ld a,$FF
  out (PSG),a
@pulses:
  ld ix,V1
  ld c,$80
  call @syn
  ld ix,V2
  ld c,$A0
@syn:
  ld l,(ix+OUTL)
  ld h,(ix+OUTH)
  ld b,(ix+VOL)
  ld a,(ix+WAVE)
  or a
  jr z,@w
  dec a
  jr z,@pluck
  dec a
  jr z,@buzz
  ld a,(frame)             ; 3 octave: alterna con la octava de arriba
  rra
  jr nc,@w
  jr @oct
@pluck:                    ; 1: ataque una octava arriba
  ld a,(ix+TIME)
  cp 3
  jr nc,@w
@oct:
  srl h
  rr l
  jr @w
@buzz:                     ; 2: el volumen tiembla en cada cuadro
  ld a,(frame)
  rra
  jr nc,@w
  srl b
@w:
  push bc
  call psg_fold
  pop bc
  ld a,b
  push af
  ld a,c
  or $10
  ld b,a
  pop af
  jr psg_vol
