:- encoding(utf8).
%% fechas.pl (reglas)
%% Aritmetica de fechas compartida por las reglas de negocio (Fases 3 a 6).
%%
%% dias_entre(+Desde, +Hasta, -Dias)
%%   Dias enteros con signo: Hasta - Desde. Mismo dia = 0, Hasta anterior a
%%   Desde produce un numero negativo.
%%
%% meses_entre(+Desde, +Hasta, -Meses)
%%   Meses COMPLETOS entre dos fechas: (AnioH-AnioD)*12 + (MesH-MesD),
%%   restando 1 si el dia de Hasta es menor que el de Desde. Negativo si Hasta
%%   es anterior a Desde. Ejemplos:
%%     2025-12-01 -> 2026-12-01 = 12
%%     2025-12-01 -> 2026-11-30 = 11
%%     2024-01-31 -> 2024-02-29 = 0
%%
%% sumar_dias(+Fecha, +N, -Nueva)
%%   Desplaza N dias (entero con signo), cruzando mes y anio, con bisiestos
%%   correctos.
%%
%% dia_semana(+Fecha, -Dia)
%%   Atom del dia de la semana: lunes, martes, miercoles, jueves, viernes,
%%   sabado o domingo.
%%
%% inicio_semana(+Fecha, -Lunes)
%%   Fecha del lunes de la semana que contiene Fecha (semana de lunes a
%%   domingo). Si Fecha ya es lunes, devuelve la misma fecha.
%%
%% Decision de diseno (D8): las diferencias y los desplazamientos se calculan
%% con date_time_stamp/2 y stamp_date_time/3 a offset UTC (sin horario de
%% verano), de modo que el resultado no depende de la zona horaria ni del
%% cambio de hora. Se asume que las fechas ya fueron validadas con
%% fecha_valida/1 (reglas/gestion.pl).
%%
%% Depende de: reglas/gestion.pl (fecha_valida/1, usada por quien llama).
%% Lo reutilizan las fases 4 y 5 para descansos, semanas y vigencias.

% ===============================================================
% Diferencia en dias
% ===============================================================

%% dias_entre(+Desde, +Hasta, -Dias)
dias_entre(Desde, Hasta, Dias) :-
    fecha_a_stamp(Desde, S1),
    fecha_a_stamp(Hasta, S2),
    Dias is round((S2 - S1) / 86400).

%% fecha_a_stamp(+date(A, M, D), -Segundos)
%% Medianoche UTC de la fecha; 'UTC' evita el desfase por horario de verano.
fecha_a_stamp(date(A, M, D), Segundos) :-
    date_time_stamp(date(A, M, D, 0, 0, 0, 0, 'UTC', -), Segundos).

% ===============================================================
% Diferencia en meses completos (Fase 6)
% ===============================================================

%% meses_entre(+Desde, +Hasta, -Meses)
%% Meses completos (D10): se cuenta un mes solo cuando se ha alcanzado el
%% mismo dia del mes de referencia. No valida las fechas: el llamador debe
%% haberlas validado con fecha_valida/1 (mismo criterio que dias_entre/3).
meses_entre(date(A1, M1, D1), date(A2, M2, D2), Meses) :-
    Brutos is (A2 - A1) * 12 + (M2 - M1),
    (   D2 < D1
    ->  Meses is Brutos - 1
    ;   Meses = Brutos
    ).

% ===============================================================
% Desplazamiento y semana
% ===============================================================

%% sumar_dias(+Fecha, +N, -Nueva)
%% N entero con signo; cruza mes y anio y respeta los bisiestos.
sumar_dias(Fecha, N, Nueva) :-
    integer(N),
    fecha_a_stamp(Fecha, Segundos),
    Nuevos is Segundos + N * 86400,
    stamp_date_time(Nuevos, date(A, M, D, _, _, _, _, _, _), 'UTC'),
    Nueva = date(A, M, D).

%% dia_semana(+Fecha, -Dia)
%% day_of_the_week/2 devuelve 1 = lunes ... 7 = domingo.
dia_semana(Fecha, Dia) :-
    day_of_the_week(Fecha, Numero),
    numero_dia(Numero, Dia).

numero_dia(1, lunes).
numero_dia(2, martes).
numero_dia(3, miercoles).
numero_dia(4, jueves).
numero_dia(5, viernes).
numero_dia(6, sabado).
numero_dia(7, domingo).

%% inicio_semana(+Fecha, -Lunes)
%% Retrocede hasta el lunes de la semana que contiene Fecha. Un domingo
%% pertenece a la semana que empezo seis dias antes.
inicio_semana(Fecha, Lunes) :-
    day_of_the_week(Fecha, Numero),
    Atras is 1 - Numero,
    sumar_dias(Fecha, Atras, Lunes).
