:- encoding(utf8).
%% test_certificaciones.pl
%% Pruebas de vigencia, alertas y CRUD de certificaciones (Fase 3, RF-03.1).
%% Las pruebas que modifican la base usan sandbox/1 y crean sus propios datos,
%% asi no dependen del seed. Fecha de referencia fija: date(2026, 1, 1).
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_certificaciones.pl

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

% ===============================================================
:- begin_tests(certificaciones_vigencia).

%% Vence en 31 dias: sin alerta, pero vigente.
test(vence_en_31_dias_sin_alerta) :-
    sandbox(( retractall(certificacion(_, _, _)),
              agregar_certificacion(e05, 'Prueba', date(2026, 2, 1)),
              dias_para_vencer(e05, 'Prueba', date(2026, 1, 1), 31),
              certificacion_vigente(e05, 'Prueba', date(2026, 1, 1)),
              \+ por_vencer(e05, 'Prueba', date(2026, 1, 1)),
              \+ vencida(e05, 'Prueba', date(2026, 1, 1)) )).

%% Vence en 30 dias: por vencer (limite del umbral).
test(vence_en_30_dias_por_vencer) :-
    sandbox(( retractall(certificacion(_, _, _)),
              agregar_certificacion(e05, 'Prueba', date(2026, 1, 31)),
              dias_para_vencer(e05, 'Prueba', date(2026, 1, 1), 30),
              por_vencer(e05, 'Prueba', date(2026, 1, 1)),
              \+ vencida(e05, 'Prueba', date(2026, 1, 1)) )).

test(vence_en_1_dia_por_vencer) :-
    sandbox(( retractall(certificacion(_, _, _)),
              agregar_certificacion(e05, 'Prueba', date(2026, 1, 2)),
              dias_para_vencer(e05, 'Prueba', date(2026, 1, 1), 1),
              por_vencer(e05, 'Prueba', date(2026, 1, 1)) )).

%% Vence justo en la fecha de referencia: Dias = 0, por vencer y vigente.
test(vence_hoy_es_por_vencer_y_vigente) :-
    sandbox(( retractall(certificacion(_, _, _)),
              agregar_certificacion(e05, 'Prueba', date(2026, 1, 1)),
              dias_para_vencer(e05, 'Prueba', date(2026, 1, 1), 0),
              por_vencer(e05, 'Prueba', date(2026, 1, 1)),
              certificacion_vigente(e05, 'Prueba', date(2026, 1, 1)),
              \+ vencida(e05, 'Prueba', date(2026, 1, 1)) )).

test(vencio_ayer_esta_vencida) :-
    sandbox(( retractall(certificacion(_, _, _)),
              agregar_certificacion(e05, 'Prueba', date(2025, 12, 31)),
              dias_para_vencer(e05, 'Prueba', date(2026, 1, 1), -1),
              vencida(e05, 'Prueba', date(2026, 1, 1)),
              \+ certificacion_vigente(e05, 'Prueba', date(2026, 1, 1)),
              \+ por_vencer(e05, 'Prueba', date(2026, 1, 1)) )).

%% El umbral es configurable: con 0 dias, una certificacion a 1 dia ya no alerta.
test(umbral_configurable) :-
    sandbox(( retractall(certificacion(_, _, _)),
              retractall(umbral_alerta_certificacion(_)),
              assertz(umbral_alerta_certificacion(0)),
              agregar_certificacion(e05, 'Prueba', date(2026, 1, 2)),
              \+ por_vencer(e05, 'Prueba', date(2026, 1, 1)),
              agregar_certificacion(e06, 'Hoy', date(2026, 1, 1)),
              por_vencer(e06, 'Hoy', date(2026, 1, 1)) )).

:- end_tests(certificaciones_vigencia).

% ===============================================================
:- begin_tests(certificaciones_alertas).

%% Orden: Dias ascendente (vencidas primero) y luego Emp.
test(alertas_ordenadas_por_dias_y_empleado) :-
    sandbox(( retractall(certificacion(_, _, _)),
              agregar_certificacion(e05, 'Vencida',     date(2025, 12,  1)),
              agregar_certificacion(e09, 'Hoy',         date(2026,  1,  1)),
              agregar_certificacion(e07, 'Nueve',       date(2026,  1, 10)),
              agregar_certificacion(e05, 'Diecinueve',  date(2026,  1, 20)),
              alertas_certificaciones(date(2026, 1, 1), Alertas),
              Alertas == [ alerta(e05, 'Vencida',    vencida,    -31),
                           alerta(e09, 'Hoy',        por_vencer,    0),
                           alerta(e07, 'Nueve',      por_vencer,    9),
                           alerta(e05, 'Diecinueve', por_vencer,   19) ] )).

test(sin_alertas_devuelve_lista_vacia) :-
    sandbox(( retractall(certificacion(_, _, _)),
              alertas_certificaciones(date(2026, 1, 1), []) )).

test(alertas_por_empleado) :-
    sandbox(( retractall(certificacion(_, _, _)),
              agregar_certificacion(e05, 'A', date(2026, 1, 10)),
              agregar_certificacion(e05, 'B', date(2025, 12, 1)),
              agregar_certificacion(e07, 'C', date(2026, 1, 5)),
              alertas_certificaciones_empleado(e05, date(2026, 1, 1), Alertas),
              Alertas == [ alerta(e05, 'B', vencida, -31),
                           alerta(e05, 'A', por_vencer, 9) ] )).

test(certificaciones_de_ordenadas_por_nombre) :-
    sandbox(( retractall(certificacion(_, _, _)),
              agregar_certificacion(e05, 'Zeta', date(2027, 1, 1)),
              agregar_certificacion(e05, 'Alfa', date(2026, 1, 1)),
              certificaciones_de(e05, Lista),
              Lista == [ certificacion('Alfa', date(2026, 1, 1)),
                         certificacion('Zeta', date(2027, 1, 1)) ] )).

test(certificaciones_de_sin_registros) :-
    sandbox(( retractall(certificacion(_, _, _)),
              certificaciones_de(e05, []) )).

:- end_tests(certificaciones_alertas).

% ===============================================================
:- begin_tests(certificaciones_crud).

test(agregar_ok) :-
    sandbox(( retractall(certificacion(_, _, _)),
              agregar_certificacion(e05, 'Nueva', date(2027, 5, 1)),
              certificacion(e05, 'Nueva', date(2027, 5, 1)) )).

test(agregar_duplicada, [throws(rrhh_error(certificacion_duplicada(e05, 'Nueva')))]) :-
    sandbox(( agregar_certificacion(e05, 'Nueva', date(2027, 5, 1)),
              agregar_certificacion(e05, 'Nueva', date(2028, 5, 1)) )).

test(agregar_empleado_inexistente, [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(agregar_certificacion(e99, 'Nueva', date(2027, 5, 1))).

test(agregar_nombre_vacio, [throws(rrhh_error(nombre_invalido('')))]) :-
    sandbox(agregar_certificacion(e05, '', date(2027, 5, 1))).

test(agregar_fecha_invalida, [throws(rrhh_error(fecha_invalida(date(2026, 2, 30))))]) :-
    sandbox(agregar_certificacion(e05, 'Nueva', date(2026, 2, 30))).

test(renovar_ok) :-
    sandbox(( retractall(certificacion(_, _, _)),
              agregar_certificacion(e05, 'Nueva', date(2026, 1, 1)),
              renovar_certificacion(e05, 'Nueva', date(2028, 1, 1)),
              certificacion(e05, 'Nueva', date(2028, 1, 1)),
              \+ certificacion(e05, 'Nueva', date(2026, 1, 1)) )).

test(renovar_inexistente, [throws(rrhh_error(certificacion_inexistente(e05, 'Nueva')))]) :-
    sandbox(renovar_certificacion(e05, 'Nueva', date(2028, 1, 1))).

test(renovar_fecha_invalida, [throws(rrhh_error(fecha_invalida(date(2026, 4, 31))))]) :-
    sandbox(( agregar_certificacion(e05, 'Nueva', date(2026, 1, 1)),
              renovar_certificacion(e05, 'Nueva', date(2026, 4, 31)) )).

test(eliminar_ok) :-
    sandbox(( agregar_certificacion(e05, 'Nueva', date(2027, 5, 1)),
              eliminar_certificacion(e05, 'Nueva'),
              \+ certificacion(e05, 'Nueva', _) )).

test(eliminar_inexistente, [throws(rrhh_error(certificacion_inexistente(e05, 'Nueva')))]) :-
    sandbox(eliminar_certificacion(e05, 'Nueva')).

test(error_no_modifica_la_base) :-
    sandbox(( retractall(certificacion(_, _, _)),
              agregar_certificacion(e05, 'Base', date(2026, 1, 1)),
              findall(certificacion(A, B, C), certificacion(A, B, C), Antes),
              catch(agregar_certificacion(e05, 'Base', date(2027, 1, 1)), _, true),
              findall(certificacion(A, B, C), certificacion(A, B, C), Despues),
              Antes == Despues )).

:- end_tests(certificaciones_crud).
