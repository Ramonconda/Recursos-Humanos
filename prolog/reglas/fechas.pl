:- encoding(utf8).
%% fechas.pl (reglas)
%% Aritmetica de fechas compartida por las reglas de negocio (Fase 3).
%%
%% dias_entre(+Desde, +Hasta, -Dias)
%%   Dias enteros con signo: Hasta - Desde. Mismo dia = 0, Hasta anterior a
%%   Desde produce un numero negativo.
%%
%% Decision de diseno (D8): la diferencia se calcula con date_time_stamp/2 a
%% offset 0 (UTC, sin horario de verano) y round/1, de modo que el resultado no
%% depende de la zona horaria ni del cambio de hora. Se asume que las fechas ya
%% fueron validadas con fecha_valida/1 (reglas/gestion.pl).
%%
%% Depende de: reglas/gestion.pl (fecha_valida/1, usada por quien llama).
%% Lo reutilizaran las fases 4 y 5 para evaluar vigencias en la fecha del turno.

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
