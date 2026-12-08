:- encoding(utf8).
%% test_asignacion_tareas.pl
%% Pruebas de la Fase 7: habilidades, asignaciones de tarea, carga, parametros,
%% exclusiones, puntaje, ranking, mejor empleado, sugerencias voraces y la
%% tabla de aceptacion del seed.
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_asignacion_tareas.pl
%%
%% Todas las pruebas que modifican la base usan sandbox/1 (ver util.pl) y crean
%% sus propios datos; solo la prueba de aceptacion usa el seed.

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

% ---- Ayudantes (fuera de begin_tests: se usan dentro de sandbox) ----

%% at_parametros_defecto: restaura los parametros de asignacion por defecto.
at_parametros_defecto :-
    retractall(parametro_asignacion(_, _)),
    assertz(parametro_asignacion(peso_habilidad,   50)),
    assertz(parametro_asignacion(peso_carga,       30)),
    assertz(parametro_asignacion(peso_desempeno,   20)),
    assertz(parametro_asignacion(desempeno_neutro, 50)).

%% at_limpiar_todo: escenario controlado sin datos de tareas ni desempeno.
at_limpiar_todo :-
    retractall(habilidad(_, _, _)),
    retractall(asignacion_tarea(_, _)),
    retractall(tarea(_, _, _, _, _, _)),
    retractall(ausencia(_, _, _, _)),
    retractall(certificacion(_, _, _)),
    retractall(puntuacion(_, _, _)),
    retractall(requiere_cert(_, _)),
    at_parametros_defecto.

at_tarea(Tarea, Habilidad, Horas, Prioridad, Estado) :-
    assertz(tarea(Tarea, 'Tarea de prueba', Habilidad, Horas, Prioridad, Estado)).

at_habilidad(Emp, Habilidad, Nivel) :-
    assertz(habilidad(Emp, Habilidad, Nivel)).

at_asignacion(Tarea, Emp) :-
    assertz(asignacion_tarea(Tarea, Emp)).

at_puntuacion(Emp, Periodo, Valor) :-
    assertz(puntuacion(Emp, Periodo, Valor)).

at_cert(Emp, Cert, Vencimiento) :-
    assertz(certificacion(Emp, Cert, Vencimiento)).

at_ausencia(Emp, Tipo, Inicio, Fin) :-
    assertz(ausencia(Emp, Tipo, Inicio, Fin)).

at_requisito(Tarea, Cert) :-
    assertz(requiere_cert(tarea(Tarea), Cert)).

%% at_foto(-Foto): foto de los hechos que puede tocar la Fase 7.
at_foto(foto(Habilidades, Asignaciones, Tareas, Requisitos, Parametros)) :-
    findall(habilidad(A, B, C), habilidad(A, B, C), Habilidades),
    findall(asignacion_tarea(A, B), asignacion_tarea(A, B), Asignaciones),
    findall(tarea(A, B, C, D, E, F), tarea(A, B, C, D, E, F), Tareas),
    findall(requiere_cert(A, B), requiere_cert(A, B), Requisitos),
    findall(parametro_asignacion(A, B), parametro_asignacion(A, B), Parametros).

%% at_cerca(+Obtenido, +Esperado): comparacion con tolerancia de la tabla.
at_cerca(Obtenido, Esperado) :-
    Diferencia is abs(Obtenido - Esperado),
    Diferencia < 0.005.

%% at_ranking_coincide(+Ranking, +Esperados)
%% Esperados: [Emp-Puntaje-Habilidad-Carga-Desempeno, ...] con tolerancia.
at_ranking_coincide([], []).
at_ranking_coincide([candidato(Emp, P, H, C, D)|Ranking],
                    [Emp-PE-HE-CE-DE|Esperados]) :-
    at_cerca(P, PE),
    at_cerca(H, HE),
    at_cerca(C, CE),
    at_cerca(D, DE),
    at_ranking_coincide(Ranking, Esperados).

%% at_escenario_basico: dos empleados con soldadura y tareas en varios estados.
at_escenario_basico :-
    at_limpiar_todo,
    at_habilidad(e01, soldadura, 5),
    at_habilidad(e02, soldadura, 4),
    at_tarea(t90, soldadura, 4.0, alta,   pendiente),
    at_tarea(t91, soldadura, 2.0, media,  pendiente),
    at_tarea(t92, soldadura, 3.0, media,  en_progreso),
    at_tarea(t93, soldadura, 1.0, baja,   completada).

%% at_escenario_puntaje: una tarea y dos empleados sin datos de desempeno.
at_escenario_puntaje :-
    at_limpiar_todo,
    at_habilidad(e01, soldadura, 5),
    at_habilidad(e02, soldadura, 3),
    at_tarea(t90, soldadura, 4.0, alta, pendiente).

% ===============================================================
:- begin_tests(at_habilidades).

test(alta) :-
    sandbox(( at_limpiar_todo,
              establecer_habilidad(e01, soldadura, 3),
              habilidad(e01, soldadura, 3) )).

test(upsert_modifica_nivel) :-
    sandbox(( at_limpiar_todo,
              establecer_habilidad(e01, soldadura, 2),
              establecer_habilidad(e01, soldadura, 4),
              findall(N, habilidad(e01, soldadura, N), Niveles),
              Niveles == [4] )).

test(baja) :-
    sandbox(( at_limpiar_todo,
              establecer_habilidad(e01, soldadura, 3),
              eliminar_habilidad(e01, soldadura),
              \+ habilidad(e01, soldadura, _) )).

test(empleado_inexistente, [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(( at_limpiar_todo, establecer_habilidad(e99, soldadura, 3) )).

test(habilidad_vacia, [throws(rrhh_error(habilidad_invalida('')))]) :-
    sandbox(( at_limpiar_todo, establecer_habilidad(e01, '', 3) )).

test(habilidad_no_atomo, [throws(rrhh_error(habilidad_invalida(123)))]) :-
    sandbox(( at_limpiar_todo, establecer_habilidad(e01, 123, 3) )).

test(nivel_cero, [throws(rrhh_error(nivel_invalido(0)))]) :-
    sandbox(( at_limpiar_todo, establecer_habilidad(e01, soldadura, 0) )).

test(nivel_seis, [throws(rrhh_error(nivel_invalido(6)))]) :-
    sandbox(( at_limpiar_todo, establecer_habilidad(e01, soldadura, 6) )).

test(nivel_decimal, [throws(rrhh_error(nivel_invalido(3.5)))]) :-
    sandbox(( at_limpiar_todo, establecer_habilidad(e01, soldadura, 3.5) )).

test(nivel_texto, [throws(rrhh_error(nivel_invalido('3')))]) :-
    sandbox(( at_limpiar_todo, establecer_habilidad(e01, soldadura, '3') )).

test(niveles_limite_aceptados) :-
    sandbox(( at_limpiar_todo,
              establecer_habilidad(e01, soldadura, 1),
              establecer_habilidad(e02, soldadura, 5),
              habilidad(e01, soldadura, 1),
              habilidad(e02, soldadura, 5) )).

test(baja_inexistente, [throws(rrhh_error(habilidad_inexistente(e01, soldadura)))]) :-
    sandbox(( at_limpiar_todo, eliminar_habilidad(e01, soldadura) )).

test(habilidades_de_ordenada) :-
    sandbox(( at_limpiar_todo,
              establecer_habilidad(e01, soldadura, 3),
              establecer_habilidad(e01, electronica, 4),
              habilidades_de(e01, Lista),
              Lista == [electronica-4, soldadura-3] )).

test(habilidades_de_vacio) :-
    sandbox(( at_limpiar_todo, habilidades_de(e01, []) )).

test(error_no_modifica_base) :-
    sandbox(( at_limpiar_todo, at_foto(Antes),
              catch(establecer_habilidad(e01, soldadura, 9), _, true),
              at_foto(Despues), Antes == Despues )).

:- end_tests(at_habilidades).

% ===============================================================
:- begin_tests(at_asignaciones_crud).

test(asignar_ok) :-
    sandbox(( at_escenario_basico,
              asignar_tarea(t90, e01, date(2026, 12, 1)),
              asignacion_tarea(t90, e01) )).

test(reasignar_rechazado,
     [throws(rrhh_error(tarea_ya_asignada(t90, e01)))]) :-
    sandbox(( at_escenario_basico,
              asignar_tarea(t90, e01, date(2026, 12, 1)),
              asignar_tarea(t90, e02, date(2026, 12, 1)) )).

test(desasignar_ok) :-
    sandbox(( at_escenario_basico,
              asignar_tarea(t90, e01, date(2026, 12, 1)),
              desasignar_tarea(t90),
              \+ asignacion_tarea(t90, _) )).

test(desasignar_sin_responsable,
     [throws(rrhh_error(asignacion_tarea_inexistente(t90)))]) :-
    sandbox(( at_escenario_basico, desasignar_tarea(t90) )).

test(tarea_inexistente,
     [throws(rrhh_error(tarea_inexistente(t99)))]) :-
    sandbox(( at_escenario_basico,
              asignar_tarea(t99, e01, date(2026, 12, 1)) )).

test(tarea_en_progreso,
     [throws(rrhh_error(tarea_no_asignable(t92, en_progreso)))]) :-
    sandbox(( at_escenario_basico,
              asignar_tarea(t92, e01, date(2026, 12, 1)) )).

test(tarea_completada,
     [throws(rrhh_error(tarea_no_asignable(t93, completada)))]) :-
    sandbox(( at_escenario_basico,
              asignar_tarea(t93, e01, date(2026, 12, 1)) )).

test(empleado_inexistente,
     [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(( at_escenario_basico,
              asignar_tarea(t90, e99, date(2026, 12, 1)) )).

test(rechazo_sin_habilidad,
     [throws(rrhh_error(asignacion_tarea_rechazada(
                            t90, e03, [sin_habilidad(soldadura)])))]) :-
    sandbox(( at_escenario_basico,
              asignar_tarea(t90, e03, date(2026, 12, 1)) )).

test(rechazo_ausente,
     [throws(rrhh_error(asignacion_tarea_rechazada(
                            t90, e01, [ausente(vacaciones)])))]) :-
    sandbox(( at_escenario_basico,
              at_ausencia(e01, vacaciones, date(2026, 12, 1), date(2026, 12, 1)),
              asignar_tarea(t90, e01, date(2026, 12, 1)) )).

test(rechazo_certificacion_faltante,
     [throws(rrhh_error(asignacion_tarea_rechazada(
                            t90, e01, [certificacion_faltante('Cert X')])))]) :-
    sandbox(( at_escenario_basico,
              at_requisito(t90, 'Cert X'),
              asignar_tarea(t90, e01, date(2026, 12, 1)) )).

test(rechazo_certificacion_vencida,
     [throws(rrhh_error(asignacion_tarea_rechazada(
                            t90, e01, [certificacion_vencida('Cert X')])))]) :-
    sandbox(( at_escenario_basico,
              at_requisito(t90, 'Cert X'),
              at_cert(e01, 'Cert X', date(2026, 11, 30)),
              asignar_tarea(t90, e01, date(2026, 12, 1)) )).

test(rechazo_varios_motivos_completos,
     [throws(rrhh_error(asignacion_tarea_rechazada(
                            t90, e01,
                            [ausente(vacaciones),
                             certificacion_faltante('Cert X')])))]) :-
    sandbox(( at_escenario_basico,
              at_ausencia(e01, vacaciones, date(2026, 12, 1), date(2026, 12, 1)),
              at_requisito(t90, 'Cert X'),
              asignar_tarea(t90, e01, date(2026, 12, 1)) )).

test(error_no_modifica_base) :-
    sandbox(( at_escenario_basico,
              at_ausencia(e01, vacaciones, date(2026, 12, 1), date(2026, 12, 1)),
              at_foto(Antes),
              catch(asignar_tarea(t90, e01, date(2026, 12, 1)), _, true),
              at_foto(Despues),
              Antes == Despues )).

test(responsable_de) :-
    sandbox(( at_escenario_basico,
              asignar_tarea(t90, e01, date(2026, 12, 1)),
              responsable_de(t90, e01) )).

test(tareas_de_ordenada_e_incluye_completadas) :-
    sandbox(( at_escenario_basico,
              asignar_tarea(t90, e01, date(2026, 12, 1)),
              at_asignacion(t93, e01),
              tareas_de(e01, Lista),
              Lista == [t90, t93] )).

:- end_tests(at_asignaciones_crud).

% ===============================================================
:- begin_tests(at_carga).

test(suma_exacta_con_decimales) :-
    sandbox(( at_escenario_basico,
              at_asignacion(t90, e01),
              at_asignacion(t91, e01),
              at_asignacion(t92, e01),
              carga_actual(e01, 9) )).

test(completada_no_cuenta) :-
    sandbox(( at_escenario_basico,
              at_asignacion(t93, e01),
              carga_actual(e01, 0) )).

test(sin_tareas_es_cero) :-
    sandbox(( at_escenario_basico, carga_actual(e01, 0) )).

test(cuatro_tareas) :-
    sandbox(( at_escenario_basico,
              at_tarea(t94, soldadura, 1.5, baja, pendiente),
              at_asignacion(t90, e01),
              at_asignacion(t91, e01),
              at_asignacion(t92, e01),
              at_asignacion(t94, e01),
              carga_actual(e01, 10.5) )).

test(reasignar_cambia_ambas_cargas) :-
    sandbox(( at_escenario_basico,
              asignar_tarea(t90, e01, date(2026, 12, 1)),
              asignar_tarea(t91, e01, date(2026, 12, 1)),
              carga_actual(e01, 6),
              carga_actual(e02, 0),
              desasignar_tarea(t91),
              asignar_tarea(t91, e02, date(2026, 12, 1)),
              carga_actual(e01, 4),
              carga_actual(e02, 2) )).

test(empleado_inexistente,
     [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(( at_escenario_basico, carga_actual(e99, _) )).

:- end_tests(at_carga).

% ===============================================================
:- begin_tests(at_parametros).

test(valores_por_defecto) :-
    sandbox(( at_limpiar_todo,
              parametro_asignacion(peso_habilidad, 50),
              parametro_asignacion(peso_carga, 30),
              parametro_asignacion(peso_desempeno, 20),
              parametro_asignacion(desempeno_neutro, 50) )).

test(cambio_valido_altera_el_ranking) :-
    sandbox(( at_escenario_puntaje,
              at_puntuacion(e02, periodo(2026, 7), 100),
              at_puntuacion(e02, periodo(2026, 8), 100),
              establecer_parametro_asignacion(peso_carga, 0),
              establecer_parametro_asignacion(peso_desempeno, 0),
              ranking_tarea(t90, date(2026, 12, 1),
                            [candidato(e01, _, _, _, _)|_]),
              at_parametros_defecto,
              establecer_parametro_asignacion(peso_habilidad, 0),
              establecer_parametro_asignacion(peso_carga, 0),
              ranking_tarea(t90, date(2026, 12, 1),
                            [candidato(e02, _, _, _, _)|_]) )).

test(nombre_desconocido,
     [throws(rrhh_error(parametro_asignacion_desconocido(inexistente)))]) :-
    sandbox(( at_limpiar_todo,
              establecer_parametro_asignacion(inexistente, 3) )).

test(valor_no_numerico,
     [throws(rrhh_error(parametro_asignacion_invalido(peso_carga, tres)))]) :-
    sandbox(( at_limpiar_todo,
              establecer_parametro_asignacion(peso_carga, tres) )).

test(valor_negativo,
     [throws(rrhh_error(parametro_asignacion_invalido(peso_carga, -1)))]) :-
    sandbox(( at_limpiar_todo,
              establecer_parametro_asignacion(peso_carga, -1) )).

test(valor_mayor_que_100,
     [throws(rrhh_error(parametro_asignacion_invalido(peso_carga, 101)))]) :-
    sandbox(( at_limpiar_todo,
              establecer_parametro_asignacion(peso_carga, 101) )).

test(todos_los_pesos_a_cero_se_rechaza_sin_modificar) :-
    sandbox(( at_limpiar_todo,
              establecer_parametro_asignacion(peso_habilidad, 0),
              establecer_parametro_asignacion(peso_carga, 0),
              catch(establecer_parametro_asignacion(peso_desempeno, 0), _, true),
              parametro_asignacion(peso_habilidad, 0),
              parametro_asignacion(peso_carga, 0),
              parametro_asignacion(peso_desempeno, 20) )).

test(solo_peso_habilidad_manda_el_ranking) :-
    sandbox(( at_escenario_puntaje,
              establecer_parametro_asignacion(peso_carga, 0),
              establecer_parametro_asignacion(peso_desempeno, 0),
              ranking_tarea(t90, date(2026, 12, 1),
                            [candidato(e01, 100, 100, _, _),
                             candidato(e02, 60, 60, _, _)]) )).

:- end_tests(at_parametros).

% ===============================================================
:- begin_tests(at_exclusiones).

test(ausente_inicio_y_fin_inclusivos) :-
    sandbox(( at_escenario_puntaje,
              at_ausencia(e01, vacaciones, date(2026, 12, 1), date(2026, 12, 2)),
              exclusion_tarea(t90, e01, date(2026, 12, 1), ausente(vacaciones)),
              exclusion_tarea(t90, e01, date(2026, 12, 2), ausente(vacaciones)) )).

test(dia_siguiente_no_ausente) :-
    sandbox(( at_escenario_puntaje,
              at_ausencia(e01, vacaciones, date(2026, 12, 1), date(2026, 12, 2)),
              motivos_exclusion(t90, e01, date(2026, 12, 3), []) )).

test(certificacion_vigente_no_excluye) :-
    sandbox(( at_escenario_puntaje,
              at_requisito(t90, 'Cert A'),
              at_cert(e01, 'Cert A', date(2026, 12, 10)),
              motivos_exclusion(t90, e01, date(2026, 12, 1), []) )).

test(certificacion_vence_en_la_fecha_es_vigente) :-
    sandbox(( at_escenario_puntaje,
              at_requisito(t90, 'Cert A'),
              at_cert(e01, 'Cert A', date(2026, 12, 1)),
              motivos_exclusion(t90, e01, date(2026, 12, 1), []) )).

test(certificacion_vencida_el_dia_anterior) :-
    sandbox(( at_escenario_puntaje,
              at_requisito(t90, 'Cert A'),
              at_cert(e01, 'Cert A', date(2026, 11, 30)),
              motivos_exclusion(t90, e01, date(2026, 12, 1),
                                [certificacion_vencida('Cert A')]) )).

test(certificacion_faltante) :-
    sandbox(( at_escenario_puntaje,
              at_requisito(t90, 'Cert A'),
              motivos_exclusion(t90, e01, date(2026, 12, 1),
                                [certificacion_faltante('Cert A')]) )).

test(varios_requisitos_uno_cumplido) :-
    sandbox(( at_escenario_puntaje,
              at_requisito(t90, 'Cert A'),
              at_requisito(t90, 'Cert B'),
              at_cert(e01, 'Cert A', date(2027, 1, 1)),
              motivos_exclusion(t90, e01, date(2026, 12, 1),
                                [certificacion_faltante('Cert B')]) )).

test(vigente_hoy_vencida_en_la_fecha_consultada) :-
    sandbox(( at_escenario_puntaje,
              at_requisito(t90, 'Cert A'),
              at_cert(e01, 'Cert A', date(2026, 12, 5)),
              motivos_exclusion(t90, e01, date(2026, 12, 1), []),
              motivos_exclusion(t90, e01, date(2026, 12, 10),
                                [certificacion_vencida('Cert A')]) )).

test(varios_motivos_orden_documentado) :-
    sandbox(( at_escenario_puntaje,
              at_ausencia(e01, vacaciones, date(2026, 12, 1), date(2026, 12, 1)),
              at_requisito(t90, 'Cert A'),
              at_requisito(t90, 'Cert B'),
              at_cert(e01, 'Cert B', date(2026, 11, 30)),
              motivos_exclusion(t90, e01, date(2026, 12, 1),
                                [ausente(vacaciones),
                                 certificacion_faltante('Cert A'),
                                 certificacion_vencida('Cert B')]) )).

test(sin_habilidad_no_es_candidato_ni_excluido) :-
    sandbox(( at_escenario_puntaje,
              \+ exclusion_tarea(t90, e03, date(2026, 12, 1), _),
              excluidos_tarea(t90, date(2026, 12, 1), Excluidos),
              \+ memberchk(e03-_, Excluidos),
              ranking_tarea(t90, date(2026, 12, 1), Ranking),
              \+ memberchk(candidato(e03, _, _, _, _), Ranking) )).

test(candidatos_y_excluidos_particionan) :-
    sandbox(( at_escenario_puntaje,
              at_habilidad(e03, soldadura, 2),
              at_ausencia(e01, vacaciones, date(2026, 12, 1), date(2026, 12, 1)),
              at_requisito(t90, 'Cert A'),
              at_cert(e02, 'Cert A', date(2026, 11, 30)),
              at_cert(e03, 'Cert A', date(2027, 1, 1)),
              excluidos_tarea(t90, date(2026, 12, 1),
                              [e01-[ausente(vacaciones),
                                    certificacion_faltante('Cert A')],
                               e02-[certificacion_vencida('Cert A')]]),
              ranking_tarea(t90, date(2026, 12, 1),
                            [candidato(e03, _, _, _, _)]) )).

test(excluidos_ordenados_por_empleado) :-
    sandbox(( at_escenario_puntaje,
              at_habilidad(e03, soldadura, 2),
              at_ausencia(e01, vacaciones, date(2026, 12, 1), date(2026, 12, 1)),
              at_ausencia(e03, permiso, date(2026, 12, 1), date(2026, 12, 1)),
              excluidos_tarea(t90, date(2026, 12, 1),
                              [e01-[ausente(vacaciones)],
                               e03-[ausente(permiso)]]) )).

:- end_tests(at_exclusiones).

% ===============================================================
:- begin_tests(at_puntaje_ranking).

test(componentes_en_rango) :-
    sandbox(( at_escenario_puntaje,
              puntaje_tarea(t90, e01, date(2026, 12, 1),
                            candidato(e01, P, H, C, D)),
              P >= 0, P =< 100, H >= 0, H =< 100,
              C >= 0, C =< 100, D >= 0, D =< 100 )).

test(solo_habilidad) :-
    sandbox(( at_escenario_puntaje,
              establecer_parametro_asignacion(peso_carga, 0),
              establecer_parametro_asignacion(peso_desempeno, 0),
              puntaje_tarea(t90, e01, date(2026, 12, 1),
                            candidato(e01, 100, 100, _, _)),
              puntaje_tarea(t90, e02, date(2026, 12, 1),
                            candidato(e02, 60, 60, _, _)) )).

test(solo_carga) :-
    sandbox(( at_escenario_puntaje,
              establecer_parametro_asignacion(peso_habilidad, 0),
              establecer_parametro_asignacion(peso_desempeno, 0),
              puntaje_tarea(t90, e01, date(2026, 12, 1),
                            candidato(e01, P1, _, C1, _)),
              at_cerca(P1, 91.111111),
              at_cerca(C1, 91.111111),
              puntaje_tarea(t90, e02, date(2026, 12, 1),
                            candidato(e02, P2, _, C2, _)),
              at_cerca(P2, 90.909091),
              at_cerca(C2, 90.909091) )).

test(solo_desempeno_usa_neutro) :-
    sandbox(( at_escenario_puntaje,
              establecer_parametro_asignacion(peso_habilidad, 0),
              establecer_parametro_asignacion(peso_carga, 0),
              puntaje_tarea(t90, e01, date(2026, 12, 1),
                            candidato(e01, 50, _, _, 50)),
              establecer_parametro_asignacion(desempeno_neutro, 80),
              puntaje_tarea(t90, e01, date(2026, 12, 1),
                            candidato(e01, 80, _, _, 80)) )).

test(capacidad_excedida_carga_cero) :-
    sandbox(( at_escenario_puntaje,
              retractall(tarea(t90, _, _, _, _, _)),
              at_tarea(t90, soldadura, 50.0, alta, pendiente),
              establecer_parametro_asignacion(peso_habilidad, 0),
              establecer_parametro_asignacion(peso_desempeno, 0),
              puntaje_tarea(t90, e01, date(2026, 12, 1),
                            candidato(e01, 0, _, 0, _)) )).

test(capacidad_exactamente_consumida_carga_cero) :-
    sandbox(( at_escenario_puntaje,
              retractall(tarea(t90, _, _, _, _, _)),
              at_tarea(t90, soldadura, 45.0, alta, pendiente),
              establecer_parametro_asignacion(peso_habilidad, 0),
              establecer_parametro_asignacion(peso_desempeno, 0),
              puntaje_tarea(t90, e01, date(2026, 12, 1),
                            candidato(e01, 0, _, 0, _)) )).

test(niveles_limite) :-
    sandbox(( at_escenario_puntaje,
              retractall(habilidad(_, _, _)),
              at_habilidad(e01, soldadura, 1),
              at_habilidad(e02, soldadura, 5),
              establecer_parametro_asignacion(peso_carga, 0),
              establecer_parametro_asignacion(peso_desempeno, 0),
              puntaje_tarea(t90, e01, date(2026, 12, 1),
                            candidato(e01, 20, 20, _, _)),
              puntaje_tarea(t90, e02, date(2026, 12, 1),
                            candidato(e02, 100, 100, _, _)) )).

test(promedio_0_y_100) :-
    sandbox(( at_escenario_puntaje,
              at_puntuacion(e01, periodo(2026, 7), 0),
              at_puntuacion(e01, periodo(2026, 8), 0),
              at_puntuacion(e02, periodo(2026, 7), 100),
              at_puntuacion(e02, periodo(2026, 8), 100),
              establecer_parametro_asignacion(peso_habilidad, 0),
              establecer_parametro_asignacion(peso_carga, 0),
              puntaje_tarea(t90, e01, date(2026, 12, 1),
                            candidato(e01, 0, _, _, 0)),
              puntaje_tarea(t90, e02, date(2026, 12, 1),
                            candidato(e02, 100, _, _, 100)) )).

test(promedio_con_decimales) :-
    sandbox(( at_escenario_puntaje,
              at_puntuacion(e01, periodo(2026, 7), 80),
              at_puntuacion(e01, periodo(2026, 8), 81),
              establecer_parametro_asignacion(peso_habilidad, 0),
              establecer_parametro_asignacion(peso_carga, 0),
              puntaje_tarea(t90, e01, date(2026, 12, 1),
                            candidato(e01, 80.5, _, _, 80.5)) )).

test(sin_datos_usa_neutro) :-
    sandbox(( at_escenario_puntaje,
              establecer_parametro_asignacion(peso_habilidad, 0),
              establecer_parametro_asignacion(peso_carga, 0),
              puntaje_tarea(t90, e01, date(2026, 12, 1),
                            candidato(e01, 50, _, _, 50)) )).

test(empate_por_nivel) :-
    sandbox(( at_escenario_puntaje,
              at_puntuacion(e01, periodo(2026, 7), 80),
              at_puntuacion(e01, periodo(2026, 8), 80),
              at_puntuacion(e02, periodo(2026, 7), 80),
              at_puntuacion(e02, periodo(2026, 8), 80),
              establecer_parametro_asignacion(peso_habilidad, 0),
              establecer_parametro_asignacion(peso_carga, 0),
              ranking_tarea(t90, date(2026, 12, 1),
                            [candidato(e01, _, _, _, _),
                             candidato(e02, _, _, _, _)]) )).

test(empate_por_carga) :-
    sandbox(( at_escenario_puntaje,
              at_puntuacion(e01, periodo(2026, 7), 80),
              at_puntuacion(e01, periodo(2026, 8), 80),
              at_puntuacion(e02, periodo(2026, 7), 80),
              at_puntuacion(e02, periodo(2026, 8), 80),
              retractall(habilidad(_, _, _)),
              at_habilidad(e01, soldadura, 3),
              at_habilidad(e02, soldadura, 3),
              at_tarea(t91, soldadura, 10.0, baja, pendiente),
              at_asignacion(t91, e02),
              establecer_parametro_asignacion(peso_habilidad, 0),
              establecer_parametro_asignacion(peso_carga, 0),
              ranking_tarea(t90, date(2026, 12, 1),
                            [candidato(e01, _, _, _, _),
                             candidato(e02, _, _, _, _)]) )).

test(empate_por_id) :-
    sandbox(( at_escenario_puntaje,
              at_puntuacion(e01, periodo(2026, 7), 80),
              at_puntuacion(e01, periodo(2026, 8), 80),
              at_puntuacion(e02, periodo(2026, 7), 80),
              at_puntuacion(e02, periodo(2026, 8), 80),
              retractall(habilidad(_, _, _)),
              at_habilidad(e01, soldadura, 3),
              at_habilidad(e02, soldadura, 3),
              establecer_parametro_asignacion(peso_habilidad, 0),
              establecer_parametro_asignacion(peso_carga, 0),
              ranking_tarea(t90, date(2026, 12, 1),
                            [candidato(e01, _, _, _, _),
                             candidato(e02, _, _, _, _)]) )).

test(ranking_un_candidato) :-
    sandbox(( at_escenario_puntaje,
              retractall(habilidad(_, _, _)),
              at_habilidad(e01, soldadura, 5),
              ranking_tarea(t90, date(2026, 12, 1),
                            [candidato(e01, _, _, _, _)]) )).

test(ranking_vacio) :-
    sandbox(( at_escenario_puntaje,
              retractall(habilidad(_, _, _)),
              ranking_tarea(t90, date(2026, 12, 1), []) )).

test(mejor_empleado_falla_sin_candidatos) :-
    sandbox(( at_escenario_puntaje,
              retractall(habilidad(_, _, _)),
              \+ mejor_empleado(t90, date(2026, 12, 1), _, _) )).

test(mejor_empleado_devuelve_el_primero) :-
    sandbox(( at_escenario_puntaje,
              mejor_empleado(t90, date(2026, 12, 1), e01, P),
              at_cerca(P, 87.333333) )).

test(determinismo_y_sin_rastro) :-
    sandbox(( at_escenario_puntaje,
              at_foto(Antes),
              ranking_tarea(t90, date(2026, 12, 1), R1),
              ranking_tarea(t90, date(2026, 12, 1), R2),
              R1 == R2,
              at_foto(Despues),
              Antes == Despues )).

test(puntaje_empleado_inexistente,
     [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(( at_escenario_puntaje,
              puntaje_tarea(t90, e99, date(2026, 12, 1), _) )).

test(puntaje_sin_habilidad_falla) :-
    sandbox(( at_escenario_puntaje,
              \+ puntaje_tarea(t90, e03, date(2026, 12, 1), _) )).

test(puntaje_no_comprueba_exclusiones) :-
    sandbox(( at_escenario_puntaje,
              at_ausencia(e01, vacaciones, date(2026, 12, 1), date(2026, 12, 1)),
              puntaje_tarea(t90, e01, date(2026, 12, 1),
                            candidato(e01, _, _, _, _)) )).

test(ranking_tarea_no_asignable,
     [throws(rrhh_error(tarea_ya_asignada(t90, e01)))]) :-
    sandbox(( at_escenario_puntaje,
              at_asignacion(t90, e01),
              ranking_tarea(t90, date(2026, 12, 1), _) )).

:- end_tests(at_puntaje_ranking).

% ===============================================================
%% at_escenario_sugerencias: tareas en varios estados y prioridades.
at_escenario_sugerencias :-
    at_limpiar_todo,
    at_habilidad(e01, soldadura, 5),
    at_habilidad(e02, soldadura, 1),
    at_tarea(t90, soldadura, 10.0, alta,  pendiente),
    at_tarea(t91, soldadura, 5.0,  alta,  pendiente),
    at_tarea(t92, soldadura, 3.0,  media, pendiente),
    at_tarea(t93, soldadura, 2.0,  baja,  completada),
    at_tarea(t94, soldadura, 1.0,  baja,  pendiente),
    at_asignacion(t94, e01).

:- begin_tests(at_sugerencias).

test(orden_de_procesamiento) :-
    sandbox(( at_escenario_sugerencias,
              sugerir_asignaciones(date(2026, 12, 1),
                                   [sugerencia(t90, _, _),
                                    sugerencia(t91, _, _),
                                    sugerencia(t92, _, _)]) )).

test(no_incluye_asignadas_ni_no_pendientes) :-
    sandbox(( at_escenario_sugerencias,
              sugerir_asignaciones(date(2026, 12, 1), Sugerencias),
              \+ memberchk(sugerencia(t93, _, _), Sugerencias),
              \+ memberchk(sugerencia(t94, _, _), Sugerencias) )).

test(sin_candidato) :-
    sandbox(( at_escenario_sugerencias,
              at_tarea(t95, electronica, 1.0, baja, pendiente),
              sugerir_asignaciones(date(2026, 12, 1), Sugerencias),
              memberchk(sin_candidato(t95), Sugerencias) )).

test(carga_simulada_cambia_el_reparto) :-
    sandbox(( at_limpiar_todo,
              at_habilidad(e01, soldadura, 5),
              at_habilidad(e02, soldadura, 5),
              at_tarea(t90, soldadura, 40.0, alta, pendiente),
              at_tarea(t91, soldadura, 40.0, alta, pendiente),
              sugerir_asignaciones(date(2026, 12, 1),
                                   [sugerencia(t90, e01, _),
                                    sugerencia(t91, e02, _)]) )).

test(base_sin_tareas_devuelve_vacio) :-
    sandbox(( at_limpiar_todo,
              sugerir_asignaciones(date(2026, 12, 1), []) )).

test(no_modifica_la_base) :-
    sandbox(( at_escenario_sugerencias,
              at_foto(Antes),
              sugerir_asignaciones(date(2026, 12, 1), _),
              at_foto(Despues),
              Antes == Despues )).

test(confirmar_aplica_todo) :-
    sandbox(( at_escenario_sugerencias,
              sugerir_asignaciones(date(2026, 12, 1), Sugerencias),
              confirmar_sugerencias(Sugerencias, date(2026, 12, 1)),
              asignacion_tarea(t90, e01),
              asignacion_tarea(t91, e01),
              asignacion_tarea(t92, e01) )).

test(confirmar_es_atomica) :-
    sandbox(( at_escenario_sugerencias,
              at_foto(Antes),
              catch(confirmar_sugerencias(
                        [sugerencia(t90, e01, 90),
                         sugerencia(t99, e01, 80),
                         sugerencia(t91, e02, 70)],
                        date(2026, 12, 1)),
                    _, true),
              at_foto(Despues),
              Antes == Despues )).

test(confirmar_ignora_sin_candidato) :-
    sandbox(( at_escenario_sugerencias,
              confirmar_sugerencias([sin_candidato(t95)], date(2026, 12, 1)),
              \+ asignacion_tarea(t95, _) )).

test(fecha_invalida,
     [throws(rrhh_error(fecha_invalida(date(2026, 2, 30))))]) :-
    sandbox(( at_escenario_sugerencias,
              sugerir_asignaciones(date(2026, 2, 30), _) )).

:- end_tests(at_sugerencias).

% ===============================================================
:- begin_tests(at_seed).

%% Tabla de aceptacion de la seccion 6 de PLAN_FASE7.md.
test(tabla_del_seed) :-
    Fecha = date(2026, 12, 1),
    sandbox((
        ranking_tarea(t01, Fecha, R01),
        at_ranking_coincide(R01,
            [ e03-91.67-100-90.91-72,
              e05-76.70-80-75-71,
              e06-64.25-60-77.5-55,
              e10-59.00-40-90-60 ]),
        excluidos_tarea(t01, Fecha, []),

        ranking_tarea(t03, Fecha, R03),
        at_ranking_coincide(R03, [e05-67.45-60-77.5-71]),
        excluidos_tarea(t03, Fecha,
            [ e03-[certificacion_faltante('Electricidad industrial')],
              e06-[certificacion_faltante('Electricidad industrial')] ]),

        ranking_tarea(t05, Fecha, R05),
        at_ranking_coincide(R05,
            [ e08-91.60-100-80-88,
              e09-78.40-80-80-72,
              e10-76.00-80-80-60,
              e12-61.33-40-77.78-90 ]),
        excluidos_tarea(t05, Fecha, [e07-[ausente(vacaciones)]]),

        ranking_tarea(t06, Fecha, []),
        excluidos_tarea(t06, Fecha,
            [ e04-[certificacion_faltante('Vigilancia y seguridad')],
              e11-[ausente(vacaciones),
                   certificacion_vencida('Vigilancia y seguridad')] ]),

        ranking_tarea(t08, Fecha, R08),
        at_ranking_coincide(R08,
            [ e01-96.07-100-93.33-90.33,
              e12-85.50-80-91.67-90,
              e02-75.55-60-93.18-88,
              e04-74.95-60-93.18-85 ]),
        excluidos_tarea(t08, Fecha, [e11-[ausente(vacaciones)]]),

        sugerir_asignaciones(Fecha,
            [ sugerencia(t05, e08, P05),
              sugerencia(t01, e03, P01),
              sin_candidato(t06),
              sugerencia(t03, e05, P03),
              sugerencia(t08, e01, P08) ]),
        at_cerca(P05, 91.60),
        at_cerca(P01, 91.67),
        at_cerca(P03, 67.45),
        at_cerca(P08, 96.07)
    )).

:- end_tests(at_seed).
