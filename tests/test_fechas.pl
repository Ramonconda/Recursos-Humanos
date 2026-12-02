:- encoding(utf8).
%% test_fechas.pl
%% Pruebas de la aritmetica de fechas (Fase 3: reglas/fechas.pl).
%% Se usan fechas fijas: nunca la fecha del sistema.
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_fechas.pl

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').

:- begin_tests(fechas).

test(mismo_dia) :-
    dias_entre(date(2026, 5, 10), date(2026, 5, 10), 0).

test(mes_siguiente) :-
    dias_entre(date(2026, 1, 1), date(2026, 2, 1), 31).

test(cruce_de_anio) :-
    dias_entre(date(2026, 12, 31), date(2027, 1, 1), 1).

test(anio_completo_no_bisiesto) :-
    dias_entre(date(2026, 1, 1), date(2027, 1, 1), 365).

test(anio_completo_bisiesto) :-
    dias_entre(date(2028, 1, 1), date(2029, 1, 1), 366).

test(bisiesto_29_febrero) :-
    dias_entre(date(2028, 2, 28), date(2028, 3, 1), 2).

test(signo_negativo) :-
    dias_entre(date(2026, 2, 1), date(2026, 1, 1), -31).

% Cambios de hora en Europa (ultimo domingo de marzo y de octubre): el conteo
% debe seguir siendo exacto gracias al offset UTC.
test(sin_desvio_horario_verano_marzo) :-
    dias_entre(date(2026, 3, 28), date(2026, 3, 30), 2).

test(sin_desvio_horario_verano_octubre) :-
    dias_entre(date(2026, 10, 24), date(2026, 10, 26), 2).

% ---- sumar_dias/3 (Fase 4) ------------------------------------
test(sumar_dias_cruce_de_mes) :-
    sumar_dias(date(2026, 1, 31), 1, date(2026, 2, 1)).

test(sumar_dias_cruce_de_anio) :-
    sumar_dias(date(2026, 12, 31), 1, date(2027, 1, 1)).

test(sumar_dias_bisiesto) :-
    sumar_dias(date(2028, 2, 28), 1, date(2028, 2, 29)).

test(sumar_dias_negativo) :-
    sumar_dias(date(2026, 1, 1), -1, date(2025, 12, 31)).

test(sumar_dias_sin_desvio_marzo) :-
    sumar_dias(date(2026, 3, 28), 2, date(2026, 3, 30)).

test(sumar_dias_sin_desvio_octubre) :-
    sumar_dias(date(2026, 10, 24), 2, date(2026, 10, 26)).

% ---- dia_semana/2 ---------------------------------------------
test(dia_semana_lunes) :-
    dia_semana(date(2026, 12, 7), lunes).

test(dia_semana_domingo) :-
    dia_semana(date(2026, 12, 6), domingo).

test(dia_semana_viernes) :-
    dia_semana(date(2027, 1, 1), viernes).

% ---- inicio_semana/2 ------------------------------------------
test(inicio_semana_lunes_es_ella_misma) :-
    inicio_semana(date(2026, 12, 7), date(2026, 12, 7)).

test(inicio_semana_domingo) :-
    inicio_semana(date(2026, 12, 6), date(2026, 11, 30)).

test(inicio_semana_dia_intermedio) :-
    inicio_semana(date(2026, 12, 9), date(2026, 12, 7)).

test(inicio_semana_cruce_de_anio) :-
    inicio_semana(date(2027, 1, 1), date(2026, 12, 28)).

:- end_tests(fechas).
