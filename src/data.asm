; ============================================================
;  Textos y tablas fijas
; ============================================================
magic:   .byte "BBS1"
defnote: .byte 14, 26, 26, 0, 1, 2           ; ultimas notas y ultimos instrumentos
bits:    .byte 1,2,4,8,16,32,64,128
voff:    .byte 32,80,128          ; inicio de cada pista melodica en el patron
lane_y:  .byte 4,6,8,10,12,14,16,18,20,21,22
fld_x:   .byte 4,8,9,10,11
scr_jmp:  .word u_seq, u_note, u_syn, u_song, u_demo, u_gmenu, u_mix, u_roll
scr_draw: .word b_seq, b_note, b_syn, b_song, b_demo, b_game, b_mix, b_roll
scr_spr:  .word s_seq, s_note, s_syn, s_song, s_demo, s_game, s_mixer, s_roll
imax:    .byte 15,15,15,15,3,15,15,15
songp_min: .byte 40,0,1,1
songp_max: .byte 250,15,128,16
; orden de las pestanas: SEQ TRK ROL SYN MIX SONG DEMO GAME
tab_ord:   .byte 0,1,7,2,6,3,4,5
tab_next:  .byte 1,7,6,4,5,0,3,2
tab_prev:  .byte 5,0,7,6,3,4,2,1

; prioridad del canal de ruido: snare, clap, perc, hat abierto, hat cerrado, kick (bit, fila)
nz_list: .byte 2,1, 16,4, 64,6, 8,3, 4,2, 1,0, 0

; segunda pagina de bateria, por prioridad: bit, fila del motor, ruido y tono ($FF ninguno).
; El bit 7 del tono marca los que en FM usan el PSG, que ahi esta libre
x_tab:   .byte 32,16,10,$FF, 4,13,$FF,4, 8,14,$FF,5, 2,12,$FF,$86, 1,11,7,$88, 128,18,$FF,$87, 64,17,9,$89, 16,15,8,$FF

; envolventes: suma/resta por cuadro
atk_rate: .byte 255,128,85,64,50,42,32,25,20,16,12,10,8,6,4,3
dec_rate: .byte 128,80,56,40,30,24,19,15,12,9,7,5,4,3,2,1
penta:    .byte 0,3,5,7,10,12,15,17

fxchr:   .byte "-ASVRPWNC"
notes:   .byte "C-C#D-D#E-F-F#G-G#A-A#B-"
lane_names: .byte "KICKSNARHATCHATOCLAPTOM PERCSMPLBASSSYN1SYN2RIM COWBCONHCONLSHAKCRSHRIDECLAV"

t_title: .byte "BOTTLE BEATS",0,"PAT ",0
t_tabs:  .byte "SEQ",0,"TRK",0,"ROL",0,"SYN",0,"MIX",0,"SNG",0,"DEM",0,"GAM",0
t_play:  .byte "STOP",0,"PLAY",0,"SONG",0
t_drpg:  .byte "1/2",0,"2/2",0
t_steps: .byte "1   5   9   13",0
t_mute:  .byte "MUTE",0
t_notes: .byte "---",0,"OFF",0
t_help:  .byte "2:STEP  1+UP:ACCENT  1:MUTE",0
         .byte "2:NOTE  1+DPAD:EDIT  1:MUTE",0
         .byte "2:LISTEN  1+DPAD:EDIT",0
         .byte "2:END OF SONG  1+DPAD:EDIT",0
         .byte "2:LOAD",0
         .byte "2:SHOOT  PAUSE:MUSIC  1:MENU",0
         .byte "L/R:VOLUME  2:MUTE  1:SOLO",0
         .byte "2:PLAY  UP/DOWN:CHOOSE",0
         .byte "2:RACE AGAIN  1:MENU",0
         .byte "1+2:PLAY  HOLD 1+2 L/R:TABS",0
         .byte "1:BACK TO MENU",0
         .byte "2:NOTE 1+U/D:INST L/R:TRACK",0
t_rlinst: .byte "INST ",0
help_game: .byte 7,5,7,8,10
t_f0:    .byte "NOTE",0,"INSTRUMENT 0-F",0
t_fx:    .byte "NO EFFECT",0
         .byte "A ARPEGGIO  XY=SEMITONES",0
         .byte "S SLIDE  XY=SPEED",0
         .byte "V VIBRATO  X=SPEED Y=DEPTH",0
         .byte "R RETRIGGER  XY=FRAMES",0
         .byte "P PROBABILITY  Y=0-F",0
         .byte "W WAVE  Y=0-3",0
         .byte "N RANDOM NOTE  Y=RANGE 0-7",0
         .byte "C CUT  XY=FRAMES",0
t_inst:  .byte "INST   0  1  2  3  4  5  6  7",0,"INST   8  9  A  B  C  D  E  F",0
t_syn:   .byte "0=FAST  F=SLOW",0,"0=FAST  F=SLOW",0,"LEVEL AFTER DECAY",0
         .byte "INSTRUMENT VOLUME",0,"0=SQR 1=PLUCK 2=BUZZ 3=OCT",0
         .byte "WAVE CHANGE EVERY N FRAMES",0,"VIBRATO DEPTH",0,"FINE TUNE UP",0
t_fmv:   .byte "AUTO: BY TRACK AND WAVE",0,"VIOLIN",0,"GUITAR",0,"PIANO",0,"FLUTE",0,"CLARINET",0,"OBOE",0
         .byte "TRUMPET",0,"ORGAN",0,"HORN",0,"SYNTHESIZER",0,"HARPSICHORD",0,"VIBRAPHONE",0,"SYNTH BASS",0
         .byte "ACOUSTIC BASS",0,"ELECTRIC GUITAR",0
t_chip:  .byte "SOUND CHIP: ",0,"PSG",0,"FM",0
t_chipd: .byte "  (NO FM FOUND)",0,"  2: CHANGE",0
t_song:  .byte "BPM",0,"SWING",0,"LENGTH",0,"STEPS",0
t_inpat: .byte "IN PAT ",0
t_tool:  .byte "PATTERN ",0,"COPY PASTE ",0
t_tmsg:  .byte 0,"COPIED",0,"PASTED",0
t_hz:    .byte "60 HZ",0,"50 HZ",0
t_page:  .byte "PAGE ",0," OF ",0,"  L/R: CHANGE",0
t_conf:  .byte "THE SONG IN MEMORY IS REPLACED",0
         .byte "SURE? PRESS 2 AGAIN",0
         .byte "LOADED! PRESS PAUSE TO PLAY",0
t_info:  .byte "HOLD 1, THEN PRESS 2:",0
         .byte "  RELEASE       PLAY / STOP",0
         .byte "  LEFT/RIGHT    CHANGE TAB",0
         .byte "  UP/DOWN       CHANGE PATTERN",0
         .byte "PAUSE BUTTON    PLAY / STOP",0
         .byte "TAP 1           MUTE TRACK",0
         .byte "COPY / PASTE    IN SONG TAB",0
         .byte "SAVED AUTOMATICALLY",0
