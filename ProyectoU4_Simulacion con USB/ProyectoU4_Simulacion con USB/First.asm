; ------------------------------------------------------
; Materia: Lenguajes de Interfaz / Ensamblador
; Nombre: Carrea Enriquez Luz Zuszeth y Gonzalez Beltran Josè David
; Horario: 9:00 - 10:00 hrs
; Docente: Jose Luis Medina 
; Proyecto U4: Estacion de monitoreo (simulada con USB)
; -----------------------------------------------------

INCLUDE Irvine32.inc

GetLogicalDrives PROTO
GetDriveTypeA    PROTO, lpRootPathName:PTR BYTE
SetErrorMode     PROTO, uMode:DWORD

; Colores = primer plano + fondo*16
COLOR_ESPERA   EQU 07h      ; gris claro sobre negro
COLOR_DETECT   EQU 03h      ; cian sobre negro
COLOR_LEYENDO  EQU 1Fh      ; blanco sobre azul
COLOR_VERDE    EQU 0Ah      ; verde claro sobre negro
COLOR_ROJO     EQU 0Ch      ; rojo claro sobre negro

FILA_TITULO    EQU 0
FILA_ESTADO    EQU 3        ; renglon fijo donde se muestran los estados
FILA_AYUDA     EQU 5

TAM_INI        EQU 512
TAM_CSV        EQU 16384
TAM_SALIDA     EQU 65536
MAX_LECTURAS   EQU 500

K_INVALID_HANDLE  EQU -1
K_DRIVE_REMOVABLE EQU 2

.data

estado        DWORD 0           ; 0 = esperando / 1 = sesion terminada (USB sigue conectada)
mascara       DWORD 0           ; resultado de GetLogicalDrives
indice        DWORD 0           ; bit (letra) que se esta revisando
letraUnidad   BYTE  'A'         ; letra de la unidad con sesion activa
idx           DWORD 0           ; indice de la lectura actual (0..cantidad-1)
cantidad      DWORD 0           ; total de lecturas
intervaloMs   DWORD 0
dwTotal       DWORD 0
dwLeidos      DWORD 0

; Rutas (la primera letra se cambia segun la unidad detectada)
rutaRaiz      BYTE "A:\",0
rutaIni       BYTE "A:\sensor.ini",0
rutaCsv       BYTE "A:\lecturas.csv",0
rutaRes       BYTE "A:\resultados.csv",0

; Claves del .ini
claveSitio    BYTE "SITIO=",0
claveInt      BYTE "INTERVALO_MS=",0

; mensajes a mostrar en el proyecto

szTitulo      BYTE "Estacion de monitoreo (simulada con USB)",0
szAyuda       BYTE "Presione ESC para salir del programa.",0
szEsperando   BYTE "Esperando memoria USB...",0
szDetectada   BYTE "USB detectada: ",0
szLeyendo     BYTE "Leyendo archivo...",0
szLectura     BYTE "Lectura ",0
szDosPuntos   BYTE ": ",0
szGrados      BYTE " C",0
szFin         BYTE "Proceso terminado. Puede retirar la USB.",0
szErrAbrir    BYTE "Error al abrir lecturas.csv",0
szErrVacio    BYTE "Error: lecturas.csv no contiene lecturas",0
szErrEscribir BYTE "Error al escribir resultados.csv",0

szComa        BYTE ",",0
szCRLF        BYTE 0Dh,0Ah,0
szEncSalida   BYTE "sitio,numero,temperatura_c",0Dh,0Ah,0
campoBlanco   BYTE 60 DUP(' '),0        ; para limpiar el renglon de estado

.data?
bufIni        BYTE TAM_INI+1 DUP(?)
bufCsv        BYTE TAM_CSV+1 DUP(?)
bufSalida     BYTE TAM_SALIDA DUP(?)
punteros      DWORD MAX_LECTURAS DUP(?) ; apunta al texto de cada temperatura
sitio         BYTE 32 DUP(?)
bufNum        BYTE 16 DUP(?)
bufMsg        BYTE 96 DUP(?)

.code

main PROC
    INVOKE SetErrorMode, 1              ; sin ventanas de "inserte disco"
    call Clrscr

    mov eax, COLOR_ESPERA
    call SetTextColor
    mov dh, FILA_TITULO
    mov dl, 0
    call Gotoxy
    mov edx, OFFSET szTitulo
    call WriteString
    mov dh, FILA_AYUDA
    mov dl, 0
    call Gotoxy
    mov edx, OFFSET szAyuda
    call WriteString

    mov estado, 0
    call MuestraEspera

m_bucle:
    INVOKE GetLogicalDrives             ; EAX = mascara de bits
    mov mascara, eax
    cmp estado, 0
    jne m_conectada

    ; ESTADO 0: esperando una USB valida
    mov indice, 2                       ; empieza en C: (bit 2)
m_scan:
    cmp indice, 26
    jae m_dormir
    mov eax, mascara
    mov ecx, indice
    bt eax, ecx                         ; CF = 1 si la unidad existe
    jnc m_sig

    mov al, BYTE PTR indice
    add al, 'A'                         ; bit -> letra
    mov rutaRaiz, al
    INVOKE GetDriveTypeA, OFFSET rutaRaiz
    cmp eax, K_DRIVE_REMOVABLE          ; solo unidades extraibles
    jne m_sig

    mov al, BYTE PTR indice
    add al, 'A'
    call IntentarUnidad                 ; EAX=1 si se ejecuto una sesion, 0 si no hay perfil
    test eax, eax
    jz m_sig
    mov estado, 1                       ; una sola sesion por conexion
    jmp m_dormir
m_sig:
    inc indice
    jmp m_scan

    ; ESTADO 1: sesion terminada, esperar a que retiren la USB
m_conectada:
    movzx ecx, letraUnidad
    sub ecx, 'A'
    mov eax, mascara
    bt eax, ecx
    jc m_dormir                         ; sigue conectada: conserva el estado final
    mov estado, 0                       ; la retiraron: volver a esperar
    call MuestraEspera

m_dormir:
    mov eax, 300                        ; revisa unidades cada 300 ms
    call Delay
    call ReadKey                        ; ZF=1 si no hay tecla
    jz m_bucle
    cmp al, 27                          ; ESC
    jne m_bucle

    mov eax, COLOR_ESPERA
    call SetTextColor
    mov dh, 7
    mov dl, 0
    call Gotoxy
    exit
main ENDP


MuestraEspera PROC
    mov eax, COLOR_ESPERA
    call PreparaFila
    mov edx, OFFSET szEsperando
    call WriteString
    ret
MuestraEspera ENDP


PreparaFila PROC USES eax edx
    call SetTextColor
    mov dh, FILA_ESTADO
    mov dl, 0
    call Gotoxy
    mov edx, OFFSET campoBlanco         ; 60 espacios con el color nuevo
    call WriteString
    mov dh, FILA_ESTADO
    mov dl, 0
    call Gotoxy
    ret
PreparaFila ENDP


IntentarUnidad PROC
    mov letraUnidad, al
    mov rutaIni, al                     ; parchea la letra en las 3 rutas
    mov rutaCsv, al
    mov rutaRes, al

    ; Etapa 2: buscar y leer sensor.ini 
    mov edx, OFFSET rutaIni
    mov edi, OFFSET bufIni
    mov ecx, TAM_INI
    call LeerArchivo
    test eax, eax
    jle IU_sinPerfil                    ; -1 no existe o 0 bytes

    mov esi, OFFSET bufIni
    mov edi, OFFSET claveSitio
    call BuscarClave
    test eax, eax
    jz IU_sinPerfil
    mov esi, eax
    mov edi, OFFSET sitio
    mov ecx, 32
    call CopiaValor
    cmp BYTE PTR sitio, 0
    je IU_sinPerfil

    mov esi, OFFSET bufIni
    mov edi, OFFSET claveInt
    call BuscarClave
    test eax, eax
    jz IU_sinPerfil
    mov esi, eax
    mov edi, OFFSET bufNum
    mov ecx, 16
    call CopiaValor
    mov esi, OFFSET bufNum
    call LeeEntero
    test eax, eax
    jz IU_sinPerfil
    mov intervaloMs, eax

    ; Mensaje "USB detectada: <sitio>" (cian) 
    mov BYTE PTR bufMsg, 0
    mov edi, OFFSET bufMsg
    mov esi, OFFSET szDetectada
    call Agrega
    mov esi, OFFSET sitio
    call Agrega
    mov eax, COLOR_DETECT
    call PreparaFila
    mov edx, OFFSET bufMsg
    call WriteString
    mov eax, 1200
    call Delay

    ; Etapa 3: "Leyendo archivo..." (blanco sobre azul) 
    mov eax, COLOR_LEYENDO
    call PreparaFila
    mov edx, OFFSET szLeyendo
    call WriteString
    mov eax, 1500
    call Delay

    mov edx, OFFSET rutaCsv
    mov edi, OFFSET bufCsv
    mov ecx, TAM_CSV
    call LeerArchivo
    cmp eax, -1
    je IU_errAbrir

    call ParsearCsv                     ; EAX = numero de lecturas
    mov cantidad, eax
    test eax, eax
    jz IU_errVacio

    ; Etapa 4: mostrar lecturas y armar el contenido de resultados.csv 
    mov BYTE PTR bufSalida, 0
    mov edi, OFFSET bufSalida
    mov esi, OFFSET szEncSalida
    call Agrega
    mov idx, 0

IU_mostrar:
    mov eax, idx
    cmp eax, cantidad
    jae IU_guardar

    mov eax, COLOR_VERDE
    call PreparaFila
    mov edx, OFFSET szLectura
    call WriteString
    mov eax, idx
    inc eax
    call WriteDec
    mov edx, OFFSET szDosPuntos
    call WriteString
    mov ebx, idx
    mov edx, punteros[ebx*4]
    call WriteString
    mov edx, OFFSET szGrados
    call WriteString

    ; archivo: "sitio,numero,temperatura"
    mov edi, OFFSET bufSalida
    mov esi, OFFSET sitio
    call Agrega
    mov esi, OFFSET szComa
    call Agrega
    mov eax, idx
    inc eax
    call AgregaNumero
    mov esi, OFFSET szComa
    call Agrega
    mov ebx, idx
    mov esi, punteros[ebx*4]
    call Agrega
    mov esi, OFFSET szCRLF
    call Agrega

    ; espera el intervalo (tambien tras la ultima, para que se alcance a ver)
    mov eax, intervaloMs
    call Delay
    inc idx
    jmp IU_mostrar

    ; Etapa 5: guardar resultados.csv
IU_guardar:
    INVOKE Str_length, ADDR bufSalida
    mov ecx, eax                        ; bytes a escribir
    mov edx, OFFSET rutaRes
    mov esi, OFFSET bufSalida
    call EscribirArchivo
    test eax, eax
    jz IU_errEscribir
    mov eax, COLOR_VERDE
    call PreparaFila
    mov edx, OFFSET szFin
    call WriteString
    jmp IU_hecho

IU_errAbrir:
    mov edx, OFFSET szErrAbrir
    jmp IU_error
IU_errVacio:
    mov edx, OFFSET szErrVacio
    jmp IU_error
IU_errEscribir:
    mov edx, OFFSET szErrEscribir
IU_error:
    mov eax, COLOR_ROJO
    call PreparaFila                    ; conserva EDX (USES)
    call WriteString
IU_hecho:
    mov eax, 1
    ret
IU_sinPerfil:
    xor eax, eax
    ret
IntentarUnidad ENDP


LeerArchivo PROC USES ebx ecx esi edi
    mov esi, ecx                        ; capacidad
    call OpenInputFile                  ; Irvine32: EDX = ruta EAX = handle
    cmp eax, K_INVALID_HANDLE
    je LA_error
    mov ebx, eax                        ; handle
    mov dwTotal, 0
LA_leer:
    mov eax, esi
    sub eax, dwTotal                    ; espacio libre
    jz LA_cerrar
    mov ecx, edi
    add ecx, dwTotal                    ; donde seguir escribiendo
    mov dwLeidos, 0
    INVOKE ReadFile, ebx, ecx, eax, OFFSET dwLeidos, 0
    test eax, eax
    jz LA_errLectura
    cmp dwLeidos, 0
    je LA_cerrar                        ; fin de archivo
    mov eax, dwLeidos
    add dwTotal, eax
    jmp LA_leer
LA_cerrar:
    INVOKE CloseHandle, ebx
    mov eax, dwTotal
    mov BYTE PTR [edi+eax], 0
    ret
LA_errLectura:
    INVOKE CloseHandle, ebx
LA_error:
    mov eax, -1
    ret
LeerArchivo ENDP

EscribirArchivo PROC USES ebx ecx esi
    mov dwTotal, ecx
    mov dwLeidos, 0
    call CreateOutputFile               ; Irvine32: EDX = ruta -> EAX = handle
    cmp eax, K_INVALID_HANDLE
    je EA_fallo
    mov ebx, eax
    INVOKE WriteFile, ebx, esi, dwTotal, OFFSET dwLeidos, 0
    test eax, eax
    jz EA_cierraFallo
    mov eax, dwLeidos
    cmp eax, dwTotal                    ; se guardaron los bytes previstos?
    jne EA_cierraFallo
    INVOKE CloseHandle, ebx
    test eax, eax
    jz EA_fallo
    mov eax, 1
    ret
EA_cierraFallo:
    INVOKE CloseHandle, ebx
EA_fallo:
    xor eax, eax
    ret
EscribirArchivo ENDP


BuscarClave PROC USES ebx ecx edx esi edi
    mov ebx, edi                        ; EBX = clave
BC_linea:
BC_sp:
    mov al, [esi]
    cmp al, ' '
    je BC_avanza
    cmp al, 9
    jne BC_comparar
BC_avanza:
    inc esi
    jmp BC_sp
BC_comparar:
    mov edi, ebx
    mov edx, esi
BC_cmp:
    mov al, [edi]
    test al, al
    jz BC_ok                            ; toda la clave coincidio
    mov cl, [edx]
    cmp cl, 'a'
    jb BC_mayus
    cmp cl, 'z'
    ja BC_mayus
    sub cl, 32                          ; a mayuscula
BC_mayus:
    cmp al, cl
    jne BC_siguiente
    inc edi
    inc edx
    jmp BC_cmp
BC_ok:
    mov eax, edx
    ret
BC_siguiente:                           ; avanzar al inicio de la siguiente linea
    mov al, [esi]
    test al, al
    jz BC_nohay
    inc esi
    cmp al, 10
    jne BC_siguiente
    jmp BC_linea
BC_nohay:
    xor eax, eax
    ret
BuscarClave ENDP


CopiaValor PROC USES eax ebx ecx esi edi
    mov ebx, edi                        ; inicio del destino
    dec ecx                             ; reserva el 0 final
CV_salta:
    cmp BYTE PTR [esi], ' '
    jne CV_copia
    inc esi
    jmp CV_salta
CV_copia:
    mov al, [esi]
    cmp al, 32
    jb CV_fin                           ; CR, LF, tab o fin de texto
    cmp ecx, 0
    je CV_fin
    mov [edi], al
    inc esi
    inc edi
    dec ecx
    jmp CV_copia
CV_fin:
CV_recorta:
    cmp edi, ebx
    jbe CV_term
    cmp BYTE PTR [edi-1], ' '
    jne CV_term
    dec edi
    jmp CV_recorta
CV_term:
    mov BYTE PTR [edi], 0
    ret
CopiaValor ENDP


LeeEntero PROC USES ebx ecx edx esi
    xor eax, eax
LE_sig:
    movzx ebx, BYTE PTR [esi]
    sub ebx, '0'
    cmp ebx, 9
    ja LE_fin                           ; no es digito
    mov ecx, 10
    mul ecx
    add eax, ebx
    inc esi
    jmp LE_sig
LE_fin:
    ret
LeeEntero ENDP


ParsearCsv PROC USES ebx edx esi
    mov esi, OFFSET bufCsv
    xor ebx, ebx                        ; contador de lecturas
PC_enc:                                 ; saltar la primera linea (encabezado)
    mov al, [esi]
    test al, al
    jz PC_fin
    inc esi
    cmp al, 10
    jne PC_enc
PC_linea:
    mov al, [esi]
    test al, al
    jz PC_fin
    cmp al, ' '
    je PC_salta
    cmp al, 13
    je PC_salta
    cmp al, 10
    je PC_salta
    cmp al, 9
    jne PC_inicio
PC_salta:
    inc esi
    jmp PC_linea
PC_inicio:
    cmp ebx, MAX_LECTURAS
    jae PC_fin
    mov punteros[ebx*4], esi
    inc ebx
PC_finlinea:
    mov al, [esi]
    cmp al, 32
    jb PC_corta                         ; CR, LF o fin de buffer
    inc esi
    jmp PC_finlinea
PC_corta:
    mov edx, esi
PC_trim:                                ; quitar espacios finales
    cmp BYTE PTR [edx-1], ' '
    jne PC_term
    dec edx
    jmp PC_trim
PC_term:
    mov al, [esi]
    mov BYTE PTR [edx], 0
    test al, al
    jz PC_fin
    inc esi
    jmp PC_linea
PC_fin:
    mov eax, ebx
    ret
ParsearCsv ENDP


Agrega PROC USES eax esi edi
Ag_fin:
    cmp BYTE PTR [edi], 0
    je Ag_copia
    inc edi
    jmp Ag_fin
Ag_copia:
    mov al, [esi]
    mov [edi], al
    inc esi
    inc edi
    test al, al
    jnz Ag_copia
    ret
Agrega ENDP


AgregaNumero PROC USES eax ebx ecx edx edi
An_fin:
    cmp BYTE PTR [edi], 0
    je An_conv
    inc edi
    jmp An_fin
An_conv:
    mov ebx, 10
    xor ecx, ecx
An_div:
    xor edx, edx
    div ebx
    add dl, '0'
    push edx
    inc ecx
    test eax, eax
    jnz An_div
An_sale:
    pop edx
    mov [edi], dl
    inc edi
    loop An_sale
    mov BYTE PTR [edi], 0
    ret
AgregaNumero ENDP

END main