:- encoding(utf8).
%% test_planificador_clp.pl
%% Pruebas del planificador con clpfd (Fase 5): plan completo de la semana de
%% referencia, determinismo, ausencia de efectos sobre la base, huecos exactos,
%% optimizacion lexicografica D6, ausencia de sobredotacion, opcion slots/1 y
%% limite de tiempo. Los escenarios pequenos usan un departamento propio con dos
%% empleados para controlar horas y preferencias.
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_planificador_clp.pl

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

% ---- Ayudas ---------------------------------------------------

limpiar_todo :-
    retractall(asignacion(_, _, _)),
    retractall(ausencia(_, _, _, _)),
    retractall(disponibilidad(_, _, _)),
    retractall(requiere_cert(_, _)),
    retractall(certificacion(_, _, _)),
    retractall(cobertura_requerida(_, _, _)),
    retractall(preferencia(_, _, _)).

%% preparar_empleados: deja un unico departamento con dos operarios
%% intercambiables (mismo cargo, 40 h y 12 h de descanso).
preparar_empleados :-
    retractall(depto(_, _)),
    retractall(empleado(_, _, _, _, _, _)),
    assertz(depto(pruebas, e90)),
    assertz(empleado(e90, 'Prueba 90', operario, pruebas, 10.0, date(2020, 1, 1))),
    assertz(empleado(e91, 'Prueba 91', operario, pruebas, 10.0, date(2020, 1, 1))).

escenario(Min) :-
    limpiar_todo,
    preparar_empleados,
    assertz(cobertura_requerida(pruebas, manana, Min)).

slot_lunes(slot(pruebas, date(2026, 12, 21), manana)).

empleados_del_plan(Plan, Empleados) :-
    findall(E, member(asignacion(E, _, _), Plan), Empleados0),
    msort(Empleados0, Empleados).

%% huecos_totales(+Huecos, -Total): plazas sin cubrir en total.
huecos_totales(Huecos, Total) :-
    findall(F, member(hueco(_, _, _, F), Huecos), Fs),
    sum_list(Fs, Total).

:- begin_tests(planificador_clp).

% ---- Semana de referencia -------------------------------------

test(seed_semana_completa_y_valida) :-
    sandbox(( asignaciones_actuales(Antes),
              planificar_semana(date(2026, 12, 21), Plan, Huecos),
              Huecos == [],
              length(Plan, 42),
              verificar_plan(Plan, []),
              asignaciones_actuales(Despues),
              Antes == Despues )).

test(seed_normaliza_miercoles) :-
    sandbox(( planificar_semana(date(2026, 12, 23), Plan, Huecos),
              Huecos == [],
              length(Plan, 42),
              Plan = [asignacion(_, date(2026, 12, 21), _)|_] )).

% ---- Pureza y determinismo ------------------------------------

test(determinista_y_puro) :-
    sandbox(( escenario(1),
              slot_lunes(S),
              Opciones = [slots([S]), limite_segundos(10)],
              planificar_clpfd(date(2026, 12, 21), Opciones, Plan1, Huecos1),
              planificar_clpfd(date(2026, 12, 21), Opciones, Plan2, Huecos2),
              Plan1 == Plan2,
              Huecos1 == Huecos2,
              Huecos1 == [],
              length(Plan1, 1),
              asignaciones_actuales([]) )).

% ---- Optimizacion lexicografica D6 ----------------------------

%% Con huecos y equidad empatados, decide la preferencia.
test(prefiere_la_preferencia) :-
    sandbox(( escenario(1),
              assertz(preferencia(e90, manana, 4)),
              assertz(preferencia(e91, manana, -2)),
              slot_lunes(S),
              planificar_clpfd(date(2026, 12, 21),
                               [slots([S]), limite_segundos(10)],
                               [asignacion(e90, date(2026, 12, 21), manana)],
                               []) )).

%% La equidad pesa mas que la preferencia: reparte las dos plazas aunque el
%% empleado preferido pudiera cubrir las dos.
test(equidad_antes_que_preferencia) :-
    sandbox(( escenario(1),
              assertz(preferencia(e90, manana, 5)),
              Slots = [slot(pruebas, date(2026, 12, 21), manana),
                       slot(pruebas, date(2026, 12, 22), manana)],
              planificar_clpfd(date(2026, 12, 21),
                               [slots(Slots), limite_segundos(10)],
                               Plan, Huecos),
              Huecos == [],
              length(Plan, 2),
              empleados_del_plan(Plan, [e90, e91]) )).

%% La cobertura pesa mas que la equidad: si solo un empleado puede cubrir las
%% dos plazas, se le asignan las dos y no se deja ningun hueco.
test(cobertura_antes_que_equidad) :-
    sandbox(( escenario(1),
              assertz(disponibilidad(e91, domingo, manana)),
              Slots = [slot(pruebas, date(2026, 12, 21), manana),
                       slot(pruebas, date(2026, 12, 22), manana)],
              planificar_clpfd(date(2026, 12, 21),
                               [slots(Slots), limite_segundos(10)],
                               Plan, Huecos),
              Huecos == [],
              length(Plan, 2),
              empleados_del_plan(Plan, [e90, e90]) )).

% ---- Cobertura exacta y opciones ------------------------------

test(sin_sobredotacion) :-
    sandbox(( escenario(1),
              planificar_clpfd(date(2026, 12, 21), [limite_segundos(10)],
                               Plan, Huecos),
              Huecos == [],
              length(Plan, 7),
              findall(F, member(asignacion(_, F, manana), Plan), Fechas),
              sort(Fechas, Unicas),
              length(Unicas, 7) )).

test(opcion_slots_limita_la_planificacion) :-
    sandbox(( escenario(1),
              slot_lunes(S),
              planificar_clpfd(date(2026, 12, 21),
                               [slots([S]), limite_segundos(10)],
                               [asignacion(_, date(2026, 12, 21), manana)],
                               []) )).

%% Sin candidato valido, el slot queda como hueco exacto y el plan sigue siendo
%% valido (D14 best effort).
test(huecos_exactos_si_no_hay_candidatos) :-
    sandbox(( escenario(1),
              assertz(ausencia(e90, vacaciones, date(2026, 12, 21), date(2026, 12, 21))),
              assertz(ausencia(e91, vacaciones, date(2026, 12, 21), date(2026, 12, 21))),
              slot_lunes(S),
              planificar_clpfd(date(2026, 12, 21),
                               [slots([S]), limite_segundos(10)],
                               [], [hueco(pruebas, date(2026, 12, 21), manana, 1)]) )).

% ---- Limite de tiempo y validacion de opciones ----------------

test(limite_de_tiempo_excedido,
     [throws(rrhh_error(planificacion_excedida(0.0001)))]) :-
    sandbox(( escenario(1),
              planificar_clpfd(date(2026, 12, 21),
                               [limite_segundos(0.0001)], _, _) )).

test(opciones_invalidas,
     [throws(rrhh_error(opciones_invalidas(no_es_lista)))]) :-
    sandbox(planificar_clpfd(date(2026, 12, 21), no_es_lista, _, _)).

test(slots_invalido,
     [throws(rrhh_error(opcion_invalida(slots(no_es_lista))))]) :-
    sandbox(planificar_clpfd(date(2026, 12, 21), [slots(no_es_lista)], _, _)).

test(limite_invalido,
     [throws(rrhh_error(opcion_invalida(limite_segundos(0))))]) :-
    sandbox(planificar_clpfd(date(2026, 12, 21), [limite_segundos(0)], _, _)).

% ---- Regresiones de la auditoria ------------------------------

% Con preferencias todas positivas (o todas negativas) y un slot imposible de
% cubrir, el modelo exigia cubrirlo (las cotas de la preferencia excluian el
% "no asignar a nadie") y planificar_semana/3 FALLABA en vez de devolver un
% plan parcial. Dos operarios de 40 h (10 turnos como maximo) frente a una
% necesidad de 14 turnos: deben quedar exactamente 4 plazas sin cubrir.
test(preferencias_positivas_con_huecos_no_hacen_fallar) :-
    sandbox(( escenario(2),
              establecer_preferencia(e90, manana, 3),
              establecer_preferencia(e91, manana, 3),
              planificar_semana(date(2026, 12, 21), Plan, Huecos),
              length(Plan, 10),
              huecos_totales(Huecos, 4),
              verificar_plan(Plan, []) )).

test(preferencias_negativas_con_huecos_no_hacen_fallar) :-
    sandbox(( escenario(2),
              establecer_preferencia(e90, manana, -2),
              establecer_preferencia(e91, manana, -2),
              planificar_semana(date(2026, 12, 21), Plan, Huecos),
              length(Plan, 10),
              huecos_totales(Huecos, 4),
              verificar_plan(Plan, []) )).

test(preferencia_negativa_no_impide_cubrir) :-
    sandbox(( escenario(1),
              establecer_preferencia(e90, manana, -5),
              establecer_preferencia(e91, manana, -5),
              planificar_semana(date(2026, 12, 21), Plan, Huecos),
              Huecos == [],
              length(Plan, 7) )).

test(cobertura_desmesurada_devuelve_huecos) :-
    sandbox(( escenario(1000000000),
              planificar_semana(date(2026, 12, 21), Plan, Huecos),
              length(Plan, 10),
              huecos_totales(Huecos, Total),
              Total =:= 7 * 1000000000 - 10 )).

:- end_tests(planificador_clp).
