:- encoding(utf8).
%% test_planificador.pl
%% Pruebas del nucleo del planificador (Fase 5): necesidades, candidatos,
%% explicacion de huecos, verificacion/confirmacion de planes, backtracking,
%% violaciones evitadas y replanificacion. Todas usan fechas fijas (la semana
%% del 2026-12-21 es lunes) y datos dentro de sandbox/1.
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_planificador.pl

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

% ---- Ayudas ---------------------------------------------------

%% lunes(-Fecha): primer dia de la semana de referencia.
lunes(date(2026, 12, 21)).

%% limpiar_fase5: deja vacias las tablas dinamicas que el planificador consulta,
%% para construir escenarios minimos y controlados.
limpiar_fase5 :-
    retractall(asignacion(_, _, _)),
    retractall(ausencia(_, _, _, _)),
    retractall(disponibilidad(_, _, _)),
    retractall(requiere_cert(_, _)),
    retractall(certificacion(_, _, _)),
    retractall(cobertura_requerida(_, _, _)),
    retractall(preferencia(_, _, _)).

solo_cobertura(Depto, Turno, Min) :-
    retractall(cobertura_requerida(_, _, _)),
    assertz(cobertura_requerida(Depto, Turno, Min)).

ausente_semana(Emp) :-
    assertz(ausencia(Emp, vacaciones, date(2026, 12, 21), date(2026, 12, 27))).

:- begin_tests(planificador).

% ---- necesidades_semana/2 -------------------------------------

test(necesidades_semana_completa) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(operaciones, manana, 1),
              necesidades_semana(date(2026, 12, 21), Necesidades),
              length(Necesidades, 7),
              Necesidades = [necesidad(operaciones, date(2026, 12, 21), manana, 1)|_],
              last(Necesidades, necesidad(operaciones, date(2026, 12, 27), manana, 1)) )).

test(necesidades_semana_normaliza_miercoles) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(operaciones, manana, 1),
              necesidades_semana(date(2026, 12, 23), Necesidades),
              Necesidades = [necesidad(operaciones, date(2026, 12, 21), manana, 1)|_],
              length(Necesidades, 7) )).

test(necesidades_semana_descuenta_asignaciones) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(operaciones, manana, 1),
              assertz(asignacion(e07, date(2026, 12, 21), manana)),
              necesidades_semana(date(2026, 12, 21), Necesidades),
              length(Necesidades, 6),
              \+ member(necesidad(operaciones, date(2026, 12, 21), manana, _),
                        Necesidades) )).

test(necesidades_semana_solo_cuenta_depto_actual) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(operaciones, manana, 1),
              assertz(asignacion(e01, date(2026, 12, 21), manana)),
              necesidades_semana(date(2026, 12, 21), Necesidades),
              memberchk(necesidad(operaciones, date(2026, 12, 21), manana, 1),
                        Necesidades) )).

test(necesidades_semana_cubierta) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(operaciones, manana, 1),
              forall(member(D, [21, 22, 23, 24, 25, 26, 27]),
                     assertz(asignacion(e10, date(2026, 12, D), manana))),
              necesidades_semana(date(2026, 12, 21), []) )).

test(necesidades_semana_no_sobredota) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(operaciones, manana, 1),
              assertz(asignacion(e09, date(2026, 12, 21), manana)),
              assertz(asignacion(e10, date(2026, 12, 21), manana)),
              necesidades_semana(date(2026, 12, 21), Necesidades),
              \+ member(necesidad(operaciones, date(2026, 12, 21), manana, _),
                        Necesidades) )).

% ---- candidatos/4 ---------------------------------------------

test(candidatos_orden_preferencia_carga_id) :-
    sandbox(( limpiar_fase5,
              assertz(preferencia(e10, manana, 3)),
              assertz(preferencia(e09, manana, 2)),
              assertz(preferencia(e08, manana, 1)),
              candidatos(operaciones, date(2026, 12, 21), manana,
                         [e10, e09, e08, e02, e07]) )).

test(candidatos_ordena_por_horas) :-
    sandbox(( limpiar_fase5,
              assertz(asignacion(e07, date(2026, 12, 21), manana)),
              candidatos(operaciones, date(2026, 12, 22), manana,
                         [e02, e08, e09, e10, e07]) )).

test(candidatos_excluye_ausente) :-
    sandbox(( limpiar_fase5,
              assertz(ausencia(e10, vacaciones, date(2026, 12, 21), date(2026, 12, 21))),
              candidatos(operaciones, date(2026, 12, 21), manana,
                         [e02, e07, e08, e09]) )).

test(candidatos_excluye_no_disponible) :-
    sandbox(( limpiar_fase5,
              assertz(disponibilidad(e07, martes, manana)),
              candidatos(operaciones, date(2026, 12, 21), manana,
                         [e02, e08, e09, e10]) )).

test(candidatos_excluye_sin_certificacion) :-
    sandbox(( limpiar_fase5,
              assertz(requiere_cert(turno(manana), 'Certificado inexistente')),
              candidatos(operaciones, date(2026, 12, 21), manana, []) )).

test(candidatos_excluye_por_limite_semanal) :-
    sandbox(( limpiar_fase5,
              forall(member(D, [21, 22, 23, 24, 25]),
                     assertz(asignacion(e07, date(2026, 12, D), manana))),
              candidatos(operaciones, date(2026, 12, 26), manana,
                         [e02, e08, e09, e10]) )).

% ---- explicar_hueco/4 -----------------------------------------

test(explicar_hueco_vacio) :-
    sandbox(( limpiar_fase5,
              explicar_hueco(operaciones, date(2026, 12, 21), manana, []) )).

test(explicar_hueco_ausente) :-
    sandbox(( limpiar_fase5,
              assertz(ausencia(e10, vacaciones, date(2026, 12, 21), date(2026, 12, 21))),
              explicar_hueco(operaciones, date(2026, 12, 21), manana,
                             [e10-[ausente(vacaciones)]]) )).

test(explicar_hueco_no_disponible) :-
    sandbox(( limpiar_fase5,
              assertz(disponibilidad(e07, martes, manana)),
              explicar_hueco(operaciones, date(2026, 12, 21), manana,
                             [e07-[no_disponible(lunes, manana)]]) )).

% ---- verificar_plan/2 -----------------------------------------

test(verificar_plan_vacio) :-
    sandbox(verificar_plan([], [])).

test(verificar_plan_valido) :-
    sandbox(( limpiar_fase5,
              verificar_plan([asignacion(e10, date(2026, 12, 21), manana)], []) )).

test(verificar_plan_detecta_descanso) :-
    sandbox(( limpiar_fase5,
              Plan = [ asignacion(e10, date(2026, 12, 21), tarde),
                       asignacion(e10, date(2026, 12, 22), manana) ],
              verificar_plan(Plan,
                  [violacion(e10, date(2026, 12, 22), manana, Motivos)]),
              memberchk(descanso_insuficiente(date(2026, 12, 21), tarde, 8, 12),
                        Motivos) )).

test(verificar_plan_no_deja_rastro) :-
    sandbox(( limpiar_fase5,
              assertz(asignacion(e09, date(2026, 12, 21), tarde)),
              verificar_plan([asignacion(e10, date(2026, 12, 21), manana)], []),
              asignaciones_actuales([asignacion(e09, date(2026, 12, 21), tarde)]) )).

test(verificar_plan_no_choca_con_si_mismo) :-
    sandbox(( limpiar_fase5,
              assertz(asignacion(e10, date(2026, 12, 21), manana)),
              verificar_plan([asignacion(e10, date(2026, 12, 21), manana)], []) )).

test(verificar_plan_estructura_invalida,
     [throws(rrhh_error(plan_invalido(no_es_asignacion)))]) :-
    sandbox(verificar_plan([no_es_asignacion], _)).

test(verificar_plan_no_lista,
     [throws(rrhh_error(plan_invalido(no_es_lista)))]) :-
    sandbox(verificar_plan(no_es_lista, _)).

test(verificar_plan_empleado_inexistente,
     [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(( limpiar_fase5,
              verificar_plan([asignacion(e99, date(2026, 12, 21), manana)], _) )).

% ---- confirmar_plan/1 -----------------------------------------

test(confirmar_plan_anade) :-
    sandbox(( limpiar_fase5,
              confirmar_plan([ asignacion(e10, date(2026, 12, 21), manana),
                               asignacion(e09, date(2026, 12, 21), tarde) ]),
              asignaciones_actuales(Asignaciones),
              msort(Asignaciones,
                    [ asignacion(e09, date(2026, 12, 21), tarde),
                      asignacion(e10, date(2026, 12, 21), manana) ]) )).

test(confirmar_plan_atomico) :-
    sandbox(( limpiar_fase5,
              assertz(ausencia(e09, vacaciones, date(2026, 12, 21), date(2026, 12, 21))),
              catch(confirmar_plan([ asignacion(e10, date(2026, 12, 21), manana),
                                     asignacion(e09, date(2026, 12, 21), manana) ]),
                    Error,
                    true),
              Error = rrhh_error(asignacion_rechazada(e09, date(2026, 12, 21),
                                                      manana, _)),
              asignaciones_actuales([]) )).

% ---- planificar_backtracking/2 --------------------------------

test(backtracking_semana_referencia) :-
    sandbox(( asignaciones_actuales(Antes),
              planificar_backtracking(date(2026, 12, 21), Plan),
              length(Plan, 42),
              verificar_plan(Plan, []),
              asignaciones_actuales(Despues),
              Antes == Despues )).

test(backtracking_normaliza_semana) :-
    sandbox(( planificar_backtracking(date(2026, 12, 23), Plan),
              length(Plan, 42),
              Plan = [asignacion(_, date(2026, 12, 21), _)|_] )).

test(backtracking_infactible_falla) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(operaciones, manana, 1),
              maplist(ausente_semana, [e02, e07, e08, e09, e10]),
              \+ planificar_backtracking(date(2026, 12, 21), _) )).

% ---- violaciones_evitadas/3 (D8) ------------------------------

test(violaciones_evitadas_todas_las_causas) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(mantenimiento, manana, 1),
              violaciones_evitadas(date(2026, 12, 21), [], Conteo),
              Conteo = [ ausente-0,
                         no_disponible-0,
                         certificacion_faltante-0,
                         certificacion_vencida-0,
                         descanso_insuficiente-0,
                         limite_semanal-0,
                         ya_asignado-0 ] )).

test(violaciones_evitadas_ausente) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(mantenimiento, manana, 1),
              assertz(ausencia(e05, permiso, date(2026, 12, 21), date(2026, 12, 21))),
              violaciones_evitadas(date(2026, 12, 21), [], Conteo),
              Conteo = [ausente-1, no_disponible-0, certificacion_faltante-0,
                        certificacion_vencida-0, descanso_insuficiente-0,
                        limite_semanal-0, ya_asignado-0] )).

test(violaciones_evitadas_no_disponible) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(mantenimiento, manana, 1),
              forall(member(D, [martes, miercoles, jueves, viernes, sabado, domingo]),
                     assertz(disponibilidad(e06, D, manana))),
              violaciones_evitadas(date(2026, 12, 21), [], Conteo),
              Conteo = [ausente-0, no_disponible-1, certificacion_faltante-0,
                        certificacion_vencida-0, descanso_insuficiente-0,
                        limite_semanal-0, ya_asignado-0] )).

test(violaciones_evitadas_certificacion_faltante) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(mantenimiento, manana, 1),
              assertz(requiere_cert(turno(manana), 'Cert X')),
              assertz(certificacion(e03, 'Cert X', date(2030, 1, 1))),
              assertz(certificacion(e06, 'Cert X', date(2030, 1, 1))),
              violaciones_evitadas(date(2026, 12, 21), [], Conteo),
              Conteo = [ausente-0, no_disponible-0, certificacion_faltante-7,
                        certificacion_vencida-0, descanso_insuficiente-0,
                        limite_semanal-0, ya_asignado-0] )).

test(violaciones_evitadas_certificacion_vencida) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(mantenimiento, manana, 1),
              assertz(requiere_cert(turno(manana), 'Cert X')),
              assertz(certificacion(e03, 'Cert X', date(2030, 1, 1))),
              assertz(certificacion(e05, 'Cert X', date(2020, 1, 1))),
              assertz(certificacion(e06, 'Cert X', date(2030, 1, 1))),
              violaciones_evitadas(date(2026, 12, 21), [], Conteo),
              Conteo = [ausente-0, no_disponible-0, certificacion_faltante-0,
                        certificacion_vencida-7, descanso_insuficiente-0,
                        limite_semanal-0, ya_asignado-0] )).

%% D8: un conflicto del mismo dia cuenta como ya_asignado, pero no ademas como
%% descanso de ese mismo dia; el descanso del dia siguiente si cuenta.
test(violaciones_evitadas_conflicto_mismo_dia) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(mantenimiento, manana, 1),
              assertz(asignacion(e05, date(2026, 12, 21), tarde)),
              violaciones_evitadas(date(2026, 12, 21), [], Conteo),
              Conteo = [ausente-0, no_disponible-0, certificacion_faltante-0,
                        certificacion_vencida-0, descanso_insuficiente-1,
                        limite_semanal-0, ya_asignado-1],
              asignaciones_actuales([asignacion(e05, date(2026, 12, 21), tarde)]) )).

test(violaciones_evitadas_limite_semanal) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(mantenimiento, manana, 1),
              forall(member(D, [21, 22, 23, 24, 25]),
                     assertz(asignacion(e05, date(2026, 12, D), manana))),
              violaciones_evitadas(date(2026, 12, 21), [], Conteo),
              Conteo = [ausente-0, no_disponible-0, certificacion_faltante-0,
                        certificacion_vencida-0, descanso_insuficiente-0,
                        limite_semanal-2, ya_asignado-0] )).

% ---- asignaciones_afectadas/4 --------------------------------

test(asignaciones_afectadas_rango) :-
    sandbox(( limpiar_fase5,
              assertz(asignacion(e10, date(2026, 12, 21), manana)),
              assertz(asignacion(e10, date(2026, 12, 22), tarde)),
              assertz(asignacion(e10, date(2026, 12, 28), manana)),
              asignaciones_afectadas(e10, date(2026, 12, 21), date(2026, 12, 22),
                  [ asignacion(e10, date(2026, 12, 21), manana),
                    asignacion(e10, date(2026, 12, 22), tarde) ]) )).

test(asignaciones_afectadas_nocturno_vispera) :-
    sandbox(( limpiar_fase5,
              assertz(asignacion(e10, date(2026, 12, 20), noche)),
              asignaciones_afectadas(e10, date(2026, 12, 21), date(2026, 12, 21),
                  [asignacion(e10, date(2026, 12, 20), noche)]) )).

test(asignaciones_afectadas_sin_asignaciones) :-
    sandbox(( limpiar_fase5,
              asignaciones_afectadas(e10, date(2026, 12, 21), date(2026, 12, 27),
                                     []) )).

test(asignaciones_afectadas_rango_invalido,
     [throws(rrhh_error(rango_invalido(date(2026, 12, 22), date(2026, 12, 21))))]) :-
    sandbox(asignaciones_afectadas(e10, date(2026, 12, 22), date(2026, 12, 21), _)).

test(asignaciones_afectadas_empleado_inexistente,
     [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(asignaciones_afectadas(e99, date(2026, 12, 21), date(2026, 12, 21), _)).

% ---- registrar_ausencia_y_replanificar/5 (D10) ----------------

test(replanificar_retira_afectada_y_cubre) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(mantenimiento, manana, 1),
              agregar_asignacion(e05, date(2026, 12, 21), manana),
              registrar_ausencia_y_replanificar(
                  e05, vacaciones, date(2026, 12, 21), date(2026, 12, 21),
                  Resultado),
              Resultado = replanificacion(Retiradas, Nuevas, []),
              Retiradas == [asignacion(e05, date(2026, 12, 21), manana)],
              Nuevas = [asignacion(Nuevo, date(2026, 12, 21), manana)],
              memberchk(Nuevo, [e03, e06]),
              ausencia(e05, vacaciones, date(2026, 12, 21), date(2026, 12, 21)),
              \+ asignacion(e05, date(2026, 12, 21), manana),
              asignacion(Nuevo, date(2026, 12, 21), manana) )).

test(replanificar_no_mueve_no_afectadas) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(mantenimiento, manana, 1),
              agregar_asignacion(e05, date(2026, 12, 21), manana),
              agregar_asignacion(e06, date(2026, 12, 22), manana),
              registrar_ausencia_y_replanificar(
                  e05, vacaciones, date(2026, 12, 21), date(2026, 12, 21),
                  replanificacion(_, _, _)),
              asignacion(e06, date(2026, 12, 22), manana) )).

test(replanificar_sin_asignaciones_afectadas) :-
    sandbox(( limpiar_fase5,
              registrar_ausencia_y_replanificar(
                  e10, permiso, date(2026, 12, 21), date(2026, 12, 21),
                  replanificacion([], [], [])),
              ausencia(e10, permiso, date(2026, 12, 21), date(2026, 12, 21)) )).

test(replanificar_atomico) :-
    sandbox(( limpiar_fase5,
              solo_cobertura(mantenimiento, manana, 1),
              agregar_asignacion(e05, date(2026, 12, 21), manana),
              catch(registrar_ausencia_y_replanificar(
                        e05, tipo_invalido, date(2026, 12, 21),
                        date(2026, 12, 21), _),
                    Error,
                    true),
              Error = rrhh_error(tipo_ausencia_invalido(tipo_invalido)),
              asignacion(e05, date(2026, 12, 21), manana),
              \+ ausencia(_, _, _, _) )).

% ---- Regresiones de la auditoria ------------------------------

% verificar_plan/2 evalua el plan SOBRE lo que ya hay en la base (D2), igual
% que confirmar_plan/1. Antes retiraba las asignaciones existentes de la semana
% y daba un falso "plan valido".
test(verificar_plan_detecta_choque_con_existente) :-
    sandbox(( limpiar_fase5,
              assertz(asignacion(e09, date(2026, 12, 21), tarde)),
              asignaciones_actuales(Antes),
              verificar_plan([asignacion(e09, date(2026, 12, 22), manana)],
                             [violacion(e09, date(2026, 12, 22), manana, Motivos)]),
              memberchk(descanso_insuficiente(date(2026, 12, 21), tarde, 8, 12),
                        Motivos),
              asignaciones_actuales(Despues),
              Antes == Despues )).

test(verificar_plan_y_confirmar_plan_coinciden) :-
    sandbox(( limpiar_fase5,
              assertz(asignacion(e09, date(2026, 12, 21), tarde)),
              Plan = [asignacion(e09, date(2026, 12, 22), manana)],
              verificar_plan(Plan, [_|_]),
              catch(( confirmar_plan(Plan), Resultado = aceptado ),
                    rrhh_error(asignacion_rechazada(_, _, _, _)),
                    Resultado = rechazado),
              Resultado == rechazado )).

test(verificar_plan_marca_asignacion_repetida) :-
    sandbox(( limpiar_fase5,
              A = asignacion(e10, date(2026, 12, 21), manana),
              verificar_plan([A, A], [violacion(e10, date(2026, 12, 21), manana, M)]),
              memberchk(ya_asignado(manana), M) )).

% Una cobertura desmesurada no debe agotar la pila: no existe plan completo y
% planificar_backtracking/2 falla limpiamente.
test(backtracking_cobertura_desmesurada_falla_limpio) :-
    sandbox(( limpiar_fase5,
              establecer_cobertura(operaciones, manana, 1000000000),
              \+ planificar_backtracking(date(2026, 12, 21), _) )).

:- end_tests(planificador).
