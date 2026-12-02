:- encoding(utf8).
%% restricciones.pl (reglas)
%% Motor de reglas de restricciones (Fase 4): decide si un empleado puede ser
%% asignado a un turno en una fecha y explica por que no (RF-02.3, RF-02.4,
%% RF-02.5 parcial, RF-02.7, RF-03.2 y RF-03.5 parcial).
%%
%% Fuente unica de verdad (D1): violacion(Emp, Fecha, Turno, Motivo) tiene una
%% clausula por regla. Todo lo demas se deriva de ella o de los mismos
%% auxiliares, de modo que puede_asignarse/3 y motivos_rechazo/4 nunca se
%% contradicen.
%%
%% Reglas incluidas:
%%   - ausente(Tipo): ausencia en la fecha de inicio o, si el turno cruza
%%     medianoche, tambien en el dia siguiente (D10).
%%   - no_disponible(Dia, Turno): disponibilidad declarada con semantica
%%     abierta; sin filas el empleado esta disponible siempre (D9).
%%   - certificacion_faltante(Cert) / certificacion_vencida(Cert): requisitos
%%     de turno evaluados en la fecha de inicio del turno (D11).
%%   - descanso_insuficiente(OtraFecha, OtroTurno, Hueco, Minimo): hueco en
%%     horas absolutas contra TODAS las asignaciones del empleado (D6).
%%   - limite_semanal(HorasActuales, HorasNuevas, Maximo): semana de lunes a
%%     domingo, contando por la fecha de inicio (D7).
%%   - ya_asignado(Turno): un turno por empleado y dia (D8).
%%
%% Orden estable de motivos: ausente, no_disponible, certificacion_faltante,
%% certificacion_vencida, descanso_insuficiente, limite_semanal, ya_asignado.
%% Cada violacion se reporta una vez por causa; dentro de descanso hay una por
%% asignacion conflictiva. motivos_rechazo/4 ordena con predsort/3.
%%
%% Entradas invalidas (D12): empleado inexistente -> empleado_inexistente(Id);
%% fecha mal formada -> fecha_invalida(F); turno inexistente ->
%% turno_inexistente(T). Fallar solo significa "no cumple la restriccion".
%%
%% Depende de:
%%   - datos/empleados.pl, datos/turnos.pl
%%   - reglas/gestion.pl         (asegurar/2, existe_empleado/1, fecha_valida/1)
%%   - reglas/fechas.pl          (dia_semana/2, inicio_semana/2)
%%   - reglas/ausencias.pl       (ausente/3)
%%   - reglas/certificaciones.pl (vencida/3)
%%   - reglas/turnos.pl          (duracion_turno/2, intervalo_turno/4,
%%                                fecha_fin_turno/3, horas_asignadas/3)

% ===============================================================
% Validacion de entradas
% ===============================================================

%% validar_consulta(+Emp, +Fecha, +Turno)
%% Lanza rrhh_error/1 si alguna entrada no existe o esta mal formada (D12).
validar_consulta(Emp, Fecha, Turno) :-
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)),
    asegurar(fecha_valida(Fecha), fecha_invalida(Fecha)),
    asegurar((atom(Turno), turno(Turno, _, _, _)),
             turno_inexistente(Turno)).

% ===============================================================
% Fuente unica de verdad: violacion/4
% ===============================================================

%% violacion(+Emp, +Fecha, +Turno, -Motivo)
%% Una solucion por cada regla incumplida. El orden de las clausulas define el
%% orden documentado; motivos_rechazo/4 lo consolida con predsort/3.
violacion(Emp, Fecha, Turno, Motivo) :-
    violacion_ausencia(Emp, Fecha, Turno, Motivo).
violacion(Emp, Fecha, Turno, Motivo) :-
    violacion_disponibilidad(Emp, Fecha, Turno, Motivo).
violacion(Emp, Fecha, Turno, Motivo) :-
    violacion_certificacion(Emp, Fecha, Turno, Motivo).
violacion(Emp, Fecha, Turno, Motivo) :-
    violacion_descanso(Emp, Fecha, Turno, Motivo).
violacion(Emp, Fecha, Turno, Motivo) :-
    violacion_limite(Emp, Fecha, Turno, Motivo).
violacion(Emp, Fecha, Turno, Motivo) :-
    violacion_ya_asignado(Emp, Fecha, Turno, Motivo).

% ---- Ausencias (D10) ------------------------------------------

violacion_ausencia(Emp, Fecha, Turno, ausente(Tipo)) :-
    fecha_fin_turno(Fecha, Turno, Fin),
    (   ausente(Emp, Fecha, Tipo)
    ;   Fin \== Fecha,
        ausente(Emp, Fin, Tipo)
    ),
    !.

% ---- Disponibilidad (D9) --------------------------------------

violacion_disponibilidad(Emp, Fecha, Turno, no_disponible(Dia, Turno)) :-
    disponibilidad_declarada(Emp),
    dia_semana(Fecha, Dia),
    \+ disponibilidad(Emp, Dia, Turno).

% ---- Certificaciones requeridas (D11) -------------------------

violacion_certificacion(Emp, _, Turno, certificacion_faltante(Cert)) :-
    requiere_cert(turno(Turno), Cert),
    \+ certificacion(Emp, Cert, _).
violacion_certificacion(Emp, Fecha, Turno, certificacion_vencida(Cert)) :-
    requiere_cert(turno(Turno), Cert),
    certificacion(Emp, Cert, _),
    vencida(Emp, Cert, Fecha).

% ---- Descanso minimo (D6) -------------------------------------

violacion_descanso(Emp, Fecha, Turno,
                   descanso_insuficiente(OtraFecha, OtroTurno, Hueco, Minimo)) :-
    intervalo_turno(Fecha, Turno, IniNuevo, FinNuevo),
    minimo_descanso(Emp, Minimo),
    asignacion(Emp, OtraFecha, OtroTurno),
    intervalo_turno(OtraFecha, OtroTurno, IniOtro, FinOtro),
    Hueco is max(IniNuevo - FinOtro, IniOtro - FinNuevo),
    Hueco < Minimo.

%% minimo_descanso(+Emp, -Minimo)
minimo_descanso(Emp, Minimo) :-
    empleado(Emp, _, Cargo, _, _, _),
    cargo(Cargo, _, Minimo, _).

% ---- Limite semanal (D7) --------------------------------------

violacion_limite(Emp, Fecha, Turno,
                 limite_semanal(Actuales, Nuevas, Maximo)) :-
    inicio_semana(Fecha, Semana),
    duracion_turno(Turno, Nuevas),
    horas_asignadas(Emp, Semana, Actuales),
    max_horas_semanales(Emp, Maximo),
    Actuales + Nuevas > Maximo.

%% max_horas_semanales(+Emp, -Maximo)
max_horas_semanales(Emp, Maximo) :-
    empleado(Emp, _, Cargo, _, _, _),
    cargo(Cargo, Maximo, _, _).

% ---- Un turno por dia (D8) ------------------------------------

violacion_ya_asignado(Emp, Fecha, _, ya_asignado(OtroTurno)) :-
    asignacion(Emp, Fecha, OtroTurno).

% ===============================================================
% Reglas publicas derivadas
% ===============================================================

%% descanso_suficiente(+Emp, +Fecha, +Turno)
%% D6. Cierto si no hay ninguna asignacion conflictiva.
descanso_suficiente(Emp, Fecha, Turno) :-
    validar_consulta(Emp, Fecha, Turno),
    \+ violacion_descanso(Emp, Fecha, Turno, _).

%% dentro_limite_semanal(+Emp, +Semana, +HorasNuevas)
%% D7. Semana es la fecha del lunes (se normaliza por comodidad).
dentro_limite_semanal(Emp, Semana, HorasNuevas) :-
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)),
    asegurar(fecha_valida(Semana), fecha_invalida(Semana)),
    inicio_semana(Semana, Lunes),
    horas_asignadas(Emp, Lunes, Actuales),
    max_horas_semanales(Emp, Maximo),
    Actuales + HorasNuevas =< Maximo.

%% disponible(+Emp, +Fecha, +Turno)
%% Ausencias + disponibilidad declarada + certificaciones requeridas.
%% No incluye descanso ni limite semanal.
disponible(Emp, Fecha, Turno) :-
    validar_consulta(Emp, Fecha, Turno),
    \+ (   violacion_ausencia(Emp, Fecha, Turno, _)
       ;   violacion_disponibilidad(Emp, Fecha, Turno, _)
       ;   violacion_certificacion(Emp, Fecha, Turno, _)
       ).

%% puede_asignarse(+Emp, +Fecha, +Turno)
%% D1: ninguna violacion, incluidas ya_asignado, descanso y limite semanal.
puede_asignarse(Emp, Fecha, Turno) :-
    validar_consulta(Emp, Fecha, Turno),
    \+ violacion(Emp, Fecha, Turno, _),
    !.

%% motivo_rechazo(+Emp, +Fecha, +Turno, -Motivo)
%% Una solucion por violacion, en el orden documentado. Falla si puede asignarse.
motivo_rechazo(Emp, Fecha, Turno, Motivo) :-
    validar_consulta(Emp, Fecha, Turno),
    motivos_ordenados(Emp, Fecha, Turno, Motivos),
    Motivos \== [],
    member(Motivo, Motivos).

%% motivos_rechazo(+Emp, +Fecha, +Turno, -Motivos)
%% Lista completa y ordenada; [] si puede asignarse. Nunca falla con entradas
%% validas.
motivos_rechazo(Emp, Fecha, Turno, Motivos) :-
    validar_consulta(Emp, Fecha, Turno),
    motivos_ordenados(Emp, Fecha, Turno, Motivos).

motivos_ordenados(Emp, Fecha, Turno, Motivos) :-
    findall(Motivo,
            violacion(Emp, Fecha, Turno, Motivo),
            Crudos),
    predsort(comparar_motivos, Crudos, Motivos).

%% comparar_motivos(-Orden, +M1, +M2)
%% Prioriza por causa (orden documentado) y desempata por orden estandar.
comparar_motivos(Orden, M1, M2) :-
    prioridad_motivo(M1, P1),
    prioridad_motivo(M2, P2),
    (   P1 < P2
    ->  Orden = '<'
    ;   P1 > P2
    ->  Orden = '>'
    ;   compare(Orden, M1, M2)
    ).

prioridad_motivo(Motivo, Prioridad) :-
    functor(Motivo, Causa, _),
    prioridad_causa(Causa, Prioridad).

prioridad_causa(ausente,                 1).
prioridad_causa(no_disponible,           2).
prioridad_causa(certificacion_faltante,  3).
prioridad_causa(certificacion_vencida,   4).
prioridad_causa(descanso_insuficiente,   5).
prioridad_causa(limite_semanal,          6).
prioridad_causa(ya_asignado,             7).
