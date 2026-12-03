:- encoding(utf8).
%% turnos.pl (reglas)
%% Auxiliares de turnos y CRUD de asignaciones, disponibilidad, requisitos de
%% certificacion, cobertura y preferencias (Fases 4 y 5; RF-02.1, RF-02.2,
%% RF-02.5, RF-03.2 y RF-03.5).
%%
%% Esquema de datos (datos/turnos.pl):
%%   turno(Nombre, HoraInicio, HoraFin, Nocturno)    % catalogo estatico
%%   dia_valido(DiaSemana)                           % catalogo estatico
%%   asignacion(EmpleadoId, Fecha, Turno)            % clave (Emp, Fecha)
%%   disponibilidad(EmpleadoId, DiaSemana, Turno)    % clave (Emp, Dia, Turno)
%%   requiere_cert(Objetivo, NombreCert)             % Objetivo = turno(T) | tarea(Id)
%%   cobertura_requerida(Depto, Turno, Min)          % clave (Depto, Turno); Min entero >= 1
%%   preferencia(EmpleadoId, Turno, Peso)            % clave (Emp, Turno); Peso en [-5, 5]
%%
%% Decisiones de diseno:
%%   - Horas en [0, 24); si HoraFin =< HoraInicio el turno cruza medianoche y
%%     termina al dia siguiente. HoraInicio == HoraFin no es valido.
%%   - Toda la aritmetica de descansos usa horas absolutas (D5): dias desde la
%%     epoca x 24 + hora del dia.
%%   - Una asignacion cuenta en la semana de su Fecha de inicio, aunque un
%%     turno nocturno termine al dia siguiente (D7).
%%   - agregar_asignacion/3 hace cumplir el motor de reglas (D14): si no puede
%%     asignarse lanza rrhh_error(asignacion_rechazada(Emp, Fecha, Turno, Motivos)).
%%   - El objetivo de un requisito es turno(Turno) o tarea(Id); ambos deben
%%     existir. En la Fase 4 solo se evaluan los requisitos de turno.
%%   - Cobertura y preferencia son upserts (D7, D11): establecer_* reemplaza el
%%     valor anterior y siempre valida antes de escribir.
%%
%% Convencion de errores: rrhh_error(Motivo). Motivos propios:
%%   turno_inexistente(Turno), turno_invalido(Inicio-Fin),
%%   asignacion_inexistente(Emp, Fecha),
%%   asignacion_rechazada(Emp, Fecha, Turno, Motivos),
%%   disponibilidad_duplicada(Emp, Dia, Turno),
%%   disponibilidad_inexistente(Emp, Dia, Turno), dia_invalido(Dia),
%%   requisito_duplicado(Objetivo, Cert),
%%   requisito_inexistente(Objetivo, Cert), objetivo_invalido(Objetivo),
%%   cobertura_invalida(Min), cobertura_inexistente(Depto, Turno),
%%   peso_invalido(Peso), preferencia_inexistente(Emp, Turno).
%%   (Ademas reutiliza empleado_inexistente/1, depto_inexistente/1,
%%   fecha_invalida/1, tarea_inexistente/1 y nombre_invalido/1 de gestion.pl.)
%%
%% Depende de:
%%   - datos/turnos.pl, datos/empleados.pl, datos/tareas.pl
%%   - reglas/gestion.pl        (asegurar/2, validadores, existe_tarea/1)
%%   - reglas/fechas.pl         (dias_entre/3, sumar_dias/3, inicio_semana/2)
%%   - reglas/restricciones.pl  (puede_asignarse/3, motivos_rechazo/4)

% ===============================================================
% Auxiliares de turnos
% ===============================================================

%% duracion_turno(+Turno, -Horas)
%% Duracion en horas segun D4. Lanza turno_inexistente(Turno) si no existe.
duracion_turno(Turno, Horas) :-
    asegurar((atom(Turno), turno(Turno, Inicio, Fin, _)),
             turno_inexistente(Turno)),
    duracion_entre(Inicio, Fin, Horas).

%% duracion_entre(+HoraInicio, +HoraFin, -Horas)
%% Duracion de un turno dadas sus horas. Si HoraFin =< HoraInicio cruza
%% medianoche; HoraInicio == HoraFin no es valido (D4).
duracion_entre(Inicio, Fin, Horas) :-
    asegurar(Inicio =\= Fin, turno_invalido(Inicio-Fin)),
    (   Fin =< Inicio
    ->  Horas is 24 - Inicio + Fin
    ;   Horas is Fin - Inicio
    ).

%% intervalo_turno(+Fecha, +Turno, -Inicio, -Fin)
%% Intervalo en horas absolutas desde la epoca (D5).
intervalo_turno(Fecha, Turno, Inicio, Fin) :-
    duracion_turno(Turno, Horas),
    turno(Turno, HoraInicio, _, _),
    dias_entre(date(1970, 1, 1), Fecha, Dias),
    Inicio is Dias * 24 + HoraInicio,
    Fin is Inicio + Horas.

%% fecha_fin_turno(+Fecha, +Turno, -FinFecha)
%% Fecha en la que termina el turno. Solo los turnos que cruzan medianoche
%% terminan al dia siguiente (D10).
fecha_fin_turno(Fecha, Turno, FinFecha) :-
    asegurar((atom(Turno), turno(Turno, Inicio, Fin, _)),
             turno_inexistente(Turno)),
    (   Fin =< Inicio
    ->  sumar_dias(Fecha, 1, FinFecha)
    ;   FinFecha = Fecha
    ).

%% horas_asignadas(+Emp, +Semana, -Horas)
%% Suma de duraciones de las asignaciones del empleado cuya fecha de inicio
%% cae en la semana indicada (D7). Semana es la fecha del lunes; 0 si no hay.
horas_asignadas(Emp, Semana, Horas) :-
    aggregate_all(sum(Duracion),
                  ( asignacion(Emp, Fecha, Turno),
                    inicio_semana(Fecha, Semana),
                    duracion_turno(Turno, Duracion) ),
                  Horas).

% ===============================================================
% CRUD de asignaciones
% ===============================================================

%% agregar_asignacion(+Emp, +Fecha, +Turno)
%% Valida entradas y exige puede_asignarse/3 antes de escribir (D14).
agregar_asignacion(Emp, Fecha, Turno) :-
    (   puede_asignarse(Emp, Fecha, Turno)
    ->  assertz(asignacion(Emp, Fecha, Turno))
    ;   motivos_rechazo(Emp, Fecha, Turno, Motivos),
        error_rrhh(asignacion_rechazada(Emp, Fecha, Turno, Motivos))
    ).

%% eliminar_asignacion(+Emp, +Fecha)
eliminar_asignacion(Emp, Fecha) :-
    asegurar(asignacion(Emp, Fecha, _), asignacion_inexistente(Emp, Fecha)),
    retract(asignacion(Emp, Fecha, _)).

%% asignaciones_de(+Emp, -Lista)
%% [asignacion(Fecha, Turno), ...] ordenada por fecha; [] si no tiene.
asignaciones_de(Emp, Lista) :-
    findall(Fecha-Turno, asignacion(Emp, Fecha, Turno), Pares),
    keysort(Pares, Ordenados),
    pares_a_asignaciones(Ordenados, Lista).

pares_a_asignaciones([], []).
pares_a_asignaciones([Fecha-Turno|Pares], [asignacion(Fecha, Turno)|Lista]) :-
    pares_a_asignaciones(Pares, Lista).

%% asignaciones_en(+Fecha, -Lista)
%% [asignacion(Emp, Turno), ...] ordenada por empleado; [] si no hay.
asignaciones_en(Fecha, Lista) :-
    findall(Emp-Turno, asignacion(Emp, Fecha, Turno), Pares),
    keysort(Pares, Ordenados),
    pares_a_asignaciones_emp(Ordenados, Lista).

pares_a_asignaciones_emp([], []).
pares_a_asignaciones_emp([Emp-Turno|Pares], [asignacion(Emp, Turno)|Lista]) :-
    pares_a_asignaciones_emp(Pares, Lista).

% ===============================================================
% CRUD de disponibilidad (D9)
% ===============================================================

%% agregar_disponibilidad(+Emp, +Dia, +Turno)
agregar_disponibilidad(Emp, Dia, Turno) :-
    validar_disponibilidad(Emp, Dia, Turno),
    asegurar(\+ disponibilidad(Emp, Dia, Turno),
             disponibilidad_duplicada(Emp, Dia, Turno)),
    assertz(disponibilidad(Emp, Dia, Turno)).

%% eliminar_disponibilidad(+Emp, +Dia, +Turno)
eliminar_disponibilidad(Emp, Dia, Turno) :-
    validar_disponibilidad(Emp, Dia, Turno),
    asegurar(disponibilidad(Emp, Dia, Turno),
             disponibilidad_inexistente(Emp, Dia, Turno)),
    retract(disponibilidad(Emp, Dia, Turno)).

validar_disponibilidad(Emp, Dia, Turno) :-
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)),
    asegurar((atom(Dia), dia_valido(Dia)), dia_invalido(Dia)),
    asegurar((atom(Turno), turno(Turno, _, _, _)),
             turno_inexistente(Turno)).

%% disponibilidad_de(+Emp, -Lista)
%% [Dia-Turno, ...] ordenada; [] si el empleado no declaro disponibilidad.
disponibilidad_de(Emp, Lista) :-
    findall(Dia-Turno, disponibilidad(Emp, Dia, Turno), Pares),
    keysort(Pares, Lista).

%% disponibilidad_declarada(+Emp)
%% Cierto si el empleado tiene al menos una fila de disponibilidad (D9).
disponibilidad_declarada(Emp) :-
    disponibilidad(Emp, _, _),
    !.

% ===============================================================
% CRUD de requisitos de certificacion (D11)
% ===============================================================

%% agregar_requisito_cert(+Objetivo, +Cert)
agregar_requisito_cert(Objetivo, Cert) :-
    validar_requisito(Objetivo, Cert),
    asegurar(\+ requiere_cert(Objetivo, Cert),
             requisito_duplicado(Objetivo, Cert)),
    assertz(requiere_cert(Objetivo, Cert)).

%% eliminar_requisito_cert(+Objetivo, +Cert)
eliminar_requisito_cert(Objetivo, Cert) :-
    validar_requisito(Objetivo, Cert),
    asegurar(requiere_cert(Objetivo, Cert),
             requisito_inexistente(Objetivo, Cert)),
    retract(requiere_cert(Objetivo, Cert)).

validar_requisito(Objetivo, Cert) :-
    validar_objetivo(Objetivo),
    asegurar(texto_valido(Cert), nombre_invalido(Cert)).

%% validar_objetivo(+Objetivo)
%% Objetivo bien formado y existente: turno(Turno) o tarea(Id). En la Fase 4
%% solo se evaluan los de turno; los de tarea se reservan para la Fase 7.
validar_objetivo(turno(Turno)) :-
    !,
    asegurar((atom(Turno), turno(Turno, _, _, _)),
             turno_inexistente(Turno)).
validar_objetivo(tarea(Id)) :-
    !,
    asegurar(existe_tarea(Id), tarea_inexistente(Id)).
validar_objetivo(Objetivo) :-
    error_rrhh(objetivo_invalido(Objetivo)).

%% requisitos_de(+Objetivo, -Lista)
%% Lista ordenada de certificaciones exigidas por el objetivo; [] si no hay.
requisitos_de(Objetivo, Lista) :-
    findall(Cert, requiere_cert(Objetivo, Cert), Certs),
    sort(Certs, Lista).

% ===============================================================
% CRUD de cobertura requerida (D3)
% ===============================================================

%% establecer_cobertura(+Depto, +Turno, +Min)
%% Alta o modificacion (upsert) de la cobertura minima de un slot.
establecer_cobertura(Depto, Turno, Min) :-
    validar_cobertura(Depto, Turno, Min),
    retractall(cobertura_requerida(Depto, Turno, _)),
    assertz(cobertura_requerida(Depto, Turno, Min)).

%% eliminar_cobertura(+Depto, +Turno)
eliminar_cobertura(Depto, Turno) :-
    asegurar((atom(Depto), depto(Depto, _)), depto_inexistente(Depto)),
    asegurar((atom(Turno), turno(Turno, _, _, _)),
             turno_inexistente(Turno)),
    asegurar(cobertura_requerida(Depto, Turno, _),
             cobertura_inexistente(Depto, Turno)),
    retract(cobertura_requerida(Depto, Turno, _)).

validar_cobertura(Depto, Turno, Min) :-
    asegurar((atom(Depto), depto(Depto, _)), depto_inexistente(Depto)),
    asegurar((atom(Turno), turno(Turno, _, _, _)),
             turno_inexistente(Turno)),
    asegurar((integer(Min), Min >= 1), cobertura_invalida(Min)).

%% cobertura_de(+Depto, -Lista)
%% [Turno-Min, ...] ordenada por hora de inicio del turno; [] si no hay.
cobertura_de(Depto, Lista) :-
    asegurar((atom(Depto), depto(Depto, _)), depto_inexistente(Depto)),
    findall(Hora-(Turno-Min),
            ( cobertura_requerida(Depto, Turno, Min),
              turno(Turno, Hora, _, _) ),
            Pares),
    keysort(Pares, Ordenados),
    pares_a_turno_valor(Ordenados, Lista).

pares_a_turno_valor([], []).
pares_a_turno_valor([_-(Turno-Valor)|Pares],
                    [Turno-Valor|Lista]) :-
    pares_a_turno_valor(Pares, Lista).

% ===============================================================
% CRUD de preferencias (D7)
% ===============================================================

%% establecer_preferencia(+Emp, +Turno, +Peso)
%% Alta o modificacion (upsert). Peso entero en [-5, 5].
establecer_preferencia(Emp, Turno, Peso) :-
    validar_preferencia(Emp, Turno, Peso),
    retractall(preferencia(Emp, Turno, _)),
    assertz(preferencia(Emp, Turno, Peso)).

%% eliminar_preferencia(+Emp, +Turno)
eliminar_preferencia(Emp, Turno) :-
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)),
    asegurar((atom(Turno), turno(Turno, _, _, _)),
             turno_inexistente(Turno)),
    asegurar(preferencia(Emp, Turno, _),
             preferencia_inexistente(Emp, Turno)),
    retract(preferencia(Emp, Turno, _)).

validar_preferencia(Emp, Turno, Peso) :-
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)),
    asegurar((atom(Turno), turno(Turno, _, _, _)),
             turno_inexistente(Turno)),
    asegurar((integer(Peso), Peso >= -5, Peso =< 5), peso_invalido(Peso)).

%% preferencias_de(+Emp, -Lista)
%% [Turno-Peso, ...] ordenada por hora de inicio; [] si no hay.
preferencias_de(Emp, Lista) :-
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)),
    findall(Hora-(Turno-Peso),
            ( preferencia(Emp, Turno, Peso),
              turno(Turno, Hora, _, _) ),
            Pares),
    keysort(Pares, Ordenados),
    pares_a_turno_valor(Ordenados, Lista).

%% peso_preferencia(+Emp, +Turno, -Peso)
%% Peso declarado o 0 si no hay hecho (D7).
peso_preferencia(Emp, Turno, Peso) :-
    (   preferencia(Emp, Turno, P)
    ->  Peso = P
    ;   Peso = 0
    ).
