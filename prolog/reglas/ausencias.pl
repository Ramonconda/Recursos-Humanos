:- encoding(utf8).
%% ausencias.pl (reglas)
%% Consultas, alertas y CRUD de ausencias (Fase 3, RF-03.3).
%%
%% Esquema de datos (datos/ausencias.pl):
%%   ausencia(EmpleadoId, Tipo, FechaInicio, FechaFin)
%%   tipo_ausencia(Tipo)
%%
%% Decisiones de diseno:
%%   - Rangos inclusivos en ambos extremos (D7). Las fechas ya estan validadas
%%     con fecha_valida/1, asi que se comparan con el orden estandar de terminos
%%     (@=<, @<) sin riesgo.
%%   - Clave natural (Emp, FechaInicio) y sin solapamientos para un mismo
%%     empleado (D6). Las ausencias contiguas (10-12 y 13-15) si se permiten.
%%   - La fecha de referencia es siempre un parametro (D1).
%%
%% Convencion de errores: rrhh_error(Motivo). Motivos propios:
%%   ausencia_inexistente(Emp, Ini), tipo_ausencia_invalido(Tipo),
%%   rango_invalido(Ini, Fin), ausencia_solapada(Emp, Ini, Fin).
%%   (Ademas reutiliza empleado_inexistente/1 y fecha_invalida/1 de gestion.pl.)
%%
%% Depende de:
%%   - datos/ausencias.pl, datos/empleados.pl
%%   - reglas/gestion.pl        (asegurar/2, existe_empleado/1, fecha_valida/1)
%%   - reglas/fechas.pl         (dias_entre/3)
%%   - reglas/certificaciones.pl (alertas_certificaciones/2, para consolidarlas)

% ===============================================================
% Consultas
% ===============================================================

%% ausente(+Emp, +Fecha)
%% Cierta si existe una ausencia de Emp con Inicio =< Fecha =< Fin. Con Emp y
%% Fecha instanciados es determinista (no deja puntos de eleccion).
ausente(Emp, Fecha) :-
    ausencia(Emp, _, Inicio, Fin),
    en_rango(Fecha, Inicio, Fin),
    !.

%% ausente(+Emp, +Fecha, -Tipo)
%% Variante de ausente/2 que devuelve el tipo de la ausencia.
ausente(Emp, Fecha, Tipo) :-
    ausencia(Emp, Tipo, Inicio, Fin),
    en_rango(Fecha, Inicio, Fin),
    !.

%% ausentes_en(+Fecha, -Emps)
%% Lista ordenada y sin duplicados de empleados ausentes ese dia; [] si no hay.
ausentes_en(Fecha, Emps) :-
    findall(Emp, ausencia_en_fecha(Emp, Fecha, _), Empleados),
    sort(Empleados, Emps).

ausencia_en_fecha(Emp, Fecha, Tipo) :-
    ausencia(Emp, Tipo, Inicio, Fin),
    en_rango(Fecha, Inicio, Fin).

%% en_rango(+Fecha, +Inicio, +Fin): rango inclusivo.
en_rango(Fecha, Inicio, Fin) :-
    Fecha @>= Inicio,
    Fecha @=< Fin.

% ===============================================================
% CRUD de ausencias
% ===============================================================

%% agregar_ausencia(+Emp, +Tipo, +Ini, +Fin)
%% Valida empleado, tipo, ambas fechas, Ini =< Fin y ausencia de solapamiento.
agregar_ausencia(Emp, Tipo, Ini, Fin) :-
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)),
    asegurar((atom(Tipo), tipo_ausencia(Tipo)), tipo_ausencia_invalido(Tipo)),
    asegurar(fecha_valida(Ini), fecha_invalida(Ini)),
    asegurar(fecha_valida(Fin), fecha_invalida(Fin)),
    asegurar(Ini @=< Fin, rango_invalido(Ini, Fin)),
    asegurar(\+ tiene_solapamiento(Emp, Ini, Fin), ausencia_solapada(Emp, Ini, Fin)),
    assertz(ausencia(Emp, Tipo, Ini, Fin)).

%% eliminar_ausencia(+Emp, +Ini)
eliminar_ausencia(Emp, Ini) :-
    asegurar(ausencia(Emp, _, Ini, _), ausencia_inexistente(Emp, Ini)),
    retract(ausencia(Emp, _, Ini, _)).

%% ausencias_de(+Emp, -Lista)
%% Lista de ausencia(Tipo, Ini, Fin) ordenada por fecha de inicio; [] si no tiene.
ausencias_de(Emp, Lista) :-
    findall(Ini-ausencia(Tipo, Ini, Fin),
            ausencia(Emp, Tipo, Ini, Fin),
            Pares),
    keysort(Pares, Ordenados),
    pairs_values(Ordenados, Lista).

% ===============================================================
% Solapamientos
% ===============================================================

%% tiene_solapamiento(+Emp, +Ini, +Fin): existe otra ausencia del empleado que
%% comparte al menos un dia con el rango propuesto.
tiene_solapamiento(Emp, Ini, Fin) :-
    ausencia(Emp, _, Ini0, Fin0),
    rangos_solapan(Ini, Fin, Ini0, Fin0).

%% rangos_solapan(+Ini1, +Fin1, +Ini2, +Fin2)
%% Dos rangos inclusivos se solapan si cada inicio cae antes del fin del otro.
rangos_solapan(Ini1, Fin1, Ini2, Fin2) :-
    Ini1 @=< Fin2,
    Ini2 @=< Fin1.

% ===============================================================
% Alertas consolidadas
% ===============================================================

%% alertas_consolidadas(+Fecha, -Alertas)
%% Combina las alertas de certificaciones y las ausencias en curso en Fecha,
%% como terminos planos alerta(Emp, Tipo, Detalle, Estado, Dias):
%%   - Certificaciones: alerta(Emp, certificacion, Cert, Estado, Dias), con
%%     Estado en {vencida, por_vencer} y Dias = dias para vencer (negativo si
%%     ya vencio).
%%   - Ausencias: alerta(Emp, ausencia, TipoAusencia, en_curso, Dias), con Dias
%%     = dias que restan hasta el fin (0 el ultimo dia).
%% Orden estable y documentado: primero las certificaciones (por Dias ascendente,
%% vencidas primero, y luego por Emp) y despues las ausencias (por Emp y tipo).
%% Nunca falla: sin alertas devuelve [].
alertas_consolidadas(Fecha, Alertas) :-
    alertas_certificaciones(Fecha, AlertasCert),
    findall(alerta(Emp, certificacion, Cert, Estado, Dias),
            member(alerta(Emp, Cert, Estado, Dias), AlertasCert),
            AlertasCertificaciones),
    findall(alerta(Emp, ausencia, Tipo, en_curso, Dias),
            ( ausencia(Emp, Tipo, Inicio, Fin),
              en_rango(Fecha, Inicio, Fin),
              dias_entre(Fecha, Fin, Dias) ),
            Ausencias0),
    sort(Ausencias0, Ausencias),
    append(AlertasCertificaciones, Ausencias, Alertas).
