:- encoding(utf8).
%% test_ausencias.pl
%% Pruebas de consultas, CRUD, alertas consolidadas y cascada de ausencias
%% (Fase 3, RF-03.3). Las pruebas que modifican la base usan sandbox/1 y crean
%% sus propios datos. Fecha de referencia fija: date(2026, 1, 10).
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_ausencias.pl

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

% ===============================================================
:- begin_tests(ausencias_consultas).

test(un_solo_dia) :-
    sandbox(( retractall(ausencia(_, _, _, _)),
              agregar_ausencia(e03, permiso, date(2026, 1, 10), date(2026, 1, 10)),
              ausente(e03, date(2026, 1, 10)),
              \+ ausente(e03, date(2026, 1, 9)),
              \+ ausente(e03, date(2026, 1, 11)) )).

test(extremos_inclusivos) :-
    sandbox(( retractall(ausencia(_, _, _, _)),
              agregar_ausencia(e03, vacaciones, date(2026, 1, 10), date(2026, 1, 12)),
              ausente(e03, date(2026, 1, 10)),
              ausente(e03, date(2026, 1, 11)),
              ausente(e03, date(2026, 1, 12)),
              \+ ausente(e03, date(2026, 1, 9)),
              \+ ausente(e03, date(2026, 1, 13)) )).

test(ausente_devuelve_tipo) :-
    sandbox(( retractall(ausencia(_, _, _, _)),
              agregar_ausencia(e03, incapacidad, date(2026, 1, 10), date(2026, 1, 12)),
              ausente(e03, date(2026, 1, 11), incapacidad) )).

test(ausente_sin_soluciones_duplicadas) :-
    sandbox(( retractall(ausencia(_, _, _, _)),
              agregar_ausencia(e03, vacaciones, date(2026, 1, 10), date(2026, 1, 12)),
              findall(x, ausente(e03, date(2026, 1, 11)), Soluciones),
              Soluciones == [x],
              findall(T, ausente(e03, date(2026, 1, 11), T), Tipos),
              Tipos == [vacaciones] )).

test(ausentes_en_varios) :-
    sandbox(( retractall(ausencia(_, _, _, _)),
              agregar_ausencia(e03, vacaciones, date(2026, 1, 10), date(2026, 1, 12)),
              agregar_ausencia(e04, permiso,    date(2026, 1, 11), date(2026, 1, 11)),
              agregar_ausencia(e05, permiso,    date(2026, 1, 12), date(2026, 1, 15)),
              ausentes_en(date(2026, 1, 11), [e03, e04]),
              ausentes_en(date(2026, 1, 14), [e05]),
              ausentes_en(date(2026, 1, 20), []) )).

test(ausencias_de_ordenadas_por_inicio) :-
    sandbox(( retractall(ausencia(_, _, _, _)),
              agregar_ausencia(e03, vacaciones, date(2026, 1, 10), date(2026, 1, 12)),
              agregar_ausencia(e03, permiso,    date(2026, 1,  1), date(2026, 1,  2)),
              ausencias_de(e03, Lista),
              Lista == [ ausencia(permiso,    date(2026, 1, 1),  date(2026, 1, 2)),
                         ausencia(vacaciones, date(2026, 1, 10), date(2026, 1, 12)) ] )).

test(ausencias_de_sin_registros) :-
    sandbox(( retractall(ausencia(_, _, _, _)),
              ausencias_de(e03, []) )).

:- end_tests(ausencias_consultas).

% ===============================================================
:- begin_tests(ausencias_crud).

test(agregar_ok) :-
    sandbox(( retractall(ausencia(_, _, _, _)),
              agregar_ausencia(e03, vacaciones, date(2026, 1, 10), date(2026, 1, 12)),
              ausencia(e03, vacaciones, date(2026, 1, 10), date(2026, 1, 12)) )).

test(contiguas_permitidas) :-
    sandbox(( retractall(ausencia(_, _, _, _)),
              agregar_ausencia(e03, vacaciones, date(2026, 1, 10), date(2026, 1, 12)),
              agregar_ausencia(e03, permiso,    date(2026, 1, 13), date(2026, 1, 15)),
              ausencia(e03, vacaciones, date(2026, 1, 10), date(2026, 1, 12)),
              ausencia(e03, permiso,    date(2026, 1, 13), date(2026, 1, 15)) )).

test(solapadas_rechazadas,
     [throws(rrhh_error(ausencia_solapada(e03, date(2026, 1, 11), date(2026, 1, 13))))]) :-
    sandbox(( retractall(ausencia(_, _, _, _)),
              agregar_ausencia(e03, vacaciones, date(2026, 1, 10), date(2026, 1, 12)),
              agregar_ausencia(e03, permiso,    date(2026, 1, 11), date(2026, 1, 13)) )).

test(solapada_por_un_dia,
     [throws(rrhh_error(ausencia_solapada(e03, date(2026, 1, 12), date(2026, 1, 15))))]) :-
    sandbox(( retractall(ausencia(_, _, _, _)),
              agregar_ausencia(e03, vacaciones, date(2026, 1, 10), date(2026, 1, 12)),
              agregar_ausencia(e03, permiso,    date(2026, 1, 12), date(2026, 1, 15)) )).

test(distintos_empleados_pueden_coincidir) :-
    sandbox(( retractall(ausencia(_, _, _, _)),
              agregar_ausencia(e03, vacaciones, date(2026, 1, 10), date(2026, 1, 12)),
              agregar_ausencia(e04, vacaciones, date(2026, 1, 10), date(2026, 1, 12)) )).

test(fin_menor_que_inicio,
     [throws(rrhh_error(rango_invalido(date(2026, 1, 10), date(2026, 1, 5))))]) :-
    sandbox(agregar_ausencia(e03, vacaciones, date(2026, 1, 10), date(2026, 1, 5))).

test(tipo_invalido, [throws(rrhh_error(tipo_ausencia_invalido(licencia)))]) :-
    sandbox(agregar_ausencia(e03, licencia, date(2026, 1, 10), date(2026, 1, 12))).

test(empleado_inexistente, [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(agregar_ausencia(e99, vacaciones, date(2026, 1, 10), date(2026, 1, 12))).

test(fecha_invalida, [throws(rrhh_error(fecha_invalida(date(2026, 2, 30))))]) :-
    sandbox(agregar_ausencia(e03, vacaciones, date(2026, 2, 30), date(2026, 3, 2))).

test(eliminar_ok) :-
    sandbox(( retractall(ausencia(_, _, _, _)),
              agregar_ausencia(e03, vacaciones, date(2026, 1, 10), date(2026, 1, 12)),
              eliminar_ausencia(e03, date(2026, 1, 10)),
              \+ ausencia(e03, _, _, _) )).

test(eliminar_inexistente,
     [throws(rrhh_error(ausencia_inexistente(e03, date(2026, 1, 10))))]) :-
    sandbox(eliminar_ausencia(e03, date(2026, 1, 10))).

test(error_no_modifica_la_base) :-
    sandbox(( retractall(ausencia(_, _, _, _)),
              agregar_ausencia(e03, vacaciones, date(2026, 1, 10), date(2026, 1, 12)),
              findall(ausencia(A, B, C, D), ausencia(A, B, C, D), Antes),
              catch(agregar_ausencia(e03, permiso, date(2026, 1, 12), date(2026, 1, 15)), _, true),
              findall(ausencia(A, B, C, D), ausencia(A, B, C, D), Despues),
              Antes == Despues )).

:- end_tests(ausencias_crud).

% ===============================================================
:- begin_tests(ausencias_integracion).

%% Al eliminar un empleado se borran en cascada sus certificaciones y ausencias.
test(cascada_al_eliminar_empleado) :-
    sandbox(( retractall(certificacion(_, _, _)),
              retractall(ausencia(_, _, _, _)),
              agregar_certificacion(e12, 'Cascada', date(2027, 1, 1)),
              agregar_ausencia(e12, permiso, date(2026, 1, 10), date(2026, 1, 11)),
              eliminar_empleado(e12),
              \+ empleado(e12, _, _, _, _, _),
              \+ certificacion(e12, _, _),
              \+ ausencia(e12, _, _, _) )).

test(alertas_consolidadas_combina_fuentes) :-
    sandbox(( retractall(certificacion(_, _, _)),
              retractall(ausencia(_, _, _, _)),
              agregar_certificacion(e05, 'B', date(2026, 1, 1)),
              agregar_certificacion(e03, 'A', date(2026, 1, 20)),
              agregar_ausencia(e07, vacaciones, date(2026, 1, 8),  date(2026, 1, 12)),
              agregar_ausencia(e09, permiso,    date(2026, 1, 20), date(2026, 1, 21)),
              alertas_consolidadas(date(2026, 1, 10), Alertas),
              Alertas == [ alerta(e05, certificacion, 'B', vencida,    -9),
                           alerta(e03, certificacion, 'A', por_vencer, 10),
                           alerta(e07, ausencia, vacaciones, en_curso,  2) ] )).

test(alertas_consolidadas_sin_alertas) :-
    sandbox(( retractall(certificacion(_, _, _)),
              retractall(ausencia(_, _, _, _)),
              alertas_consolidadas(date(2026, 1, 10), []) )).

:- end_tests(ausencias_integracion).
