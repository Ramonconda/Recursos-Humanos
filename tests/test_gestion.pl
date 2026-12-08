:- encoding(utf8).
%% test_gestion.pl
%% Pruebas del CRUD (Fase 1.3). Cada prueba corre en un "sandbox" (ver util.pl)
%% que restaura la base de conocimiento al terminar.
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_gestion.pl

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

% ===============================================================
:- begin_tests(empleados).

test(agregar_ok) :-
    sandbox(( agregar_empleado(e99, 'Test Uno', operario, operaciones, 10.0, date(2025, 1, 31)),
              empleado(e99, 'Test Uno', operario, operaciones, 10.0, date(2025, 1, 31)) )).

test(agregar_id_duplicado, [throws(rrhh_error(id_duplicado(e01)))]) :-
    sandbox(agregar_empleado(e01, 'X', operario, operaciones, 10.0, date(2025, 1, 1))).

test(agregar_cargo_inexistente, [throws(rrhh_error(cargo_inexistente(piloto)))]) :-
    sandbox(agregar_empleado(e99, 'X', piloto, operaciones, 10.0, date(2025, 1, 1))).

test(agregar_depto_inexistente, [throws(rrhh_error(depto_inexistente(marte)))]) :-
    sandbox(agregar_empleado(e99, 'X', operario, marte, 10.0, date(2025, 1, 1))).

test(agregar_salario_invalido, [throws(rrhh_error(salario_invalido(0)))]) :-
    sandbox(agregar_empleado(e99, 'X', operario, operaciones, 0, date(2025, 1, 1))).

test(agregar_fecha_invalida, [throws(rrhh_error(fecha_invalida(date(2025, 2, 30))))]) :-
    sandbox(agregar_empleado(e99, 'X', operario, operaciones, 10.0, date(2025, 2, 30))).

test(fecha_bisiesta_valida) :-
    sandbox(agregar_empleado(e99, 'X', operario, operaciones, 10.0, date(2024, 2, 29))).

test(fecha_no_bisiesta_invalida, [throws(rrhh_error(fecha_invalida(_)))]) :-
    sandbox(agregar_empleado(e99, 'X', operario, operaciones, 10.0, date(2023, 2, 29))).

test(error_no_modifica_la_base) :-
    sandbox(( aggregate_all(count, empleado(_, _, _, _, _, _), Antes),
              catch(agregar_empleado(e99, 'X', piloto, operaciones, 10.0, date(2025, 1, 1)), _, true),
              aggregate_all(count, empleado(_, _, _, _, _, _), Antes) )).

test(eliminar_ok) :-
    sandbox(( eliminar_empleado(e12), \+ empleado(e12, _, _, _, _, _) )).

% La cascada de la Fase 6 borra tambien las puntuaciones de desempeno.
test(eliminar_limpia_puntuaciones) :-
    sandbox(( registrar_puntuacion(e12, periodo(2026, 7), 90),
              registrar_puntuacion(e12, periodo(2026, 8), 91),
              eliminar_empleado(e12),
              \+ puntuacion(e12, _, _) )).

% La cascada de la Fase 7 borra tambien habilidades y asignaciones de tarea.
test(eliminar_limpia_habilidades_y_asignaciones) :-
    sandbox(( establecer_habilidad(e12, mantenimiento_preventivo, 3),
              asignar_tarea(t01, e12, date(2026, 12, 1)),
              eliminar_empleado(e12),
              \+ habilidad(e12, _, _),
              \+ asignacion_tarea(_, e12) )).

test(eliminar_inexistente, [throws(rrhh_error(empleado_inexistente(e77)))]) :-
    sandbox(eliminar_empleado(e77)).

test(eliminar_jefe_no_permitido, [throws(rrhh_error(jefe_de_departamento(e02, operaciones)))]) :-
    sandbox(eliminar_empleado(e02)).

test(modificar_salario) :-
    sandbox(( modificar_empleado(e07, salario, 12.5),
              empleado(e07, 'Sofia Vega', operario, operaciones, 12.5, _) )).

test(modificar_cargo_y_conserva_resto) :-
    sandbox(( modificar_empleado(e07, cargo, tecnico),
              empleado(e07, 'Sofia Vega', tecnico, operaciones, 11.0, date(2022, 4, 4)) )).

test(modificar_valor_invalido, [throws(rrhh_error(cargo_inexistente(piloto)))]) :-
    sandbox(modificar_empleado(e07, cargo, piloto)).

test(modificar_campo_desconocido, [throws(rrhh_error(campo_desconocido(color)))]) :-
    sandbox(modificar_empleado(e07, color, azul)).

test(modificar_no_mueve_a_un_jefe, [throws(rrhh_error(jefe_de_departamento(e02, operaciones)))]) :-
    sandbox(modificar_empleado(e02, depto, mantenimiento)).

test(modificar_mueve_a_empleado_normal) :-
    sandbox(( modificar_empleado(e07, depto, mantenimiento),
              empleado(e07, _, _, mantenimiento, _, _) )).

:- end_tests(empleados).

% ===============================================================
:- begin_tests(cargos).

test(agregar_ok) :-
    sandbox(( agregar_cargo(director, 40, 12, 4), cargo(director, 40, 12, 4) )).

test(agregar_duplicado, [throws(rrhh_error(cargo_duplicado(operario)))]) :-
    sandbox(agregar_cargo(operario, 40, 12, 1)).

test(agregar_nivel_invalido, [throws(rrhh_error(nivel_invalido(9)))]) :-
    sandbox(agregar_cargo(director, 40, 12, 9)).

test(eliminar_en_uso, [throws(rrhh_error(cargo_en_uso(operario, 4)))]) :-
    sandbox(eliminar_cargo(operario)).

test(eliminar_libre) :-
    sandbox(( agregar_cargo(director, 40, 12, 4),
              eliminar_cargo(director),
              \+ cargo(director, _, _, _) )).

test(modificar_max_horas) :-
    sandbox(( modificar_cargo(operario, max_horas, 38), cargo(operario, 38, 12, 1) )).

test(modificar_max_horas_invalido, [throws(rrhh_error(max_horas_invalido(500)))]) :-
    sandbox(modificar_cargo(operario, max_horas, 500)).

:- end_tests(cargos).

% ===============================================================
:- begin_tests(tareas).

test(agregar_queda_pendiente) :-
    sandbox(( agregar_tarea(t99, 'Prueba', soldadura, 2.5, media),
              tarea(t99, 'Prueba', soldadura, 2.5, media, pendiente) )).

test(agregar_duplicada, [throws(rrhh_error(id_duplicado(t01)))]) :-
    sandbox(agregar_tarea(t01, 'X', soldadura, 1, alta)).

test(agregar_prioridad_invalida, [throws(rrhh_error(prioridad_invalida(urgentisima)))]) :-
    sandbox(agregar_tarea(t99, 'X', soldadura, 1, urgentisima)).

test(eliminar_pendiente) :-
    sandbox(( eliminar_tarea(t01), \+ tarea(t01, _, _, _, _, _) )).

test(eliminar_en_progreso_no_permitido, [throws(rrhh_error(tarea_en_progreso(t02)))]) :-
    sandbox(eliminar_tarea(t02)).

% Regresion (Fase 7, punto 0): borrar una tarea debe borrar sus requisitos de
% certificacion; si no, el estado guardado queda irrecuperable.
test(eliminar_limpia_requisitos_cert) :-
    sandbox(( agregar_requisito_cert(tarea(t01), 'Certificado X'),
              eliminar_tarea(t01),
              \+ tarea(t01, _, _, _, _, _),
              \+ requiere_cert(tarea(t01), _) )).

% La cascada de la Fase 7 tambien borra la asignacion de tarea.
test(eliminar_limpia_asignacion_tarea) :-
    sandbox(( agregar_tarea(t99, 'Temporal', mantenimiento_preventivo, 1.0, baja),
              asignar_tarea(t99, e03, date(2026, 12, 1)),
              agregar_requisito_cert(tarea(t99), 'Certificado X'),
              eliminar_tarea(t99),
              \+ tarea(t99, _, _, _, _, _),
              \+ asignacion_tarea(t99, _),
              \+ requiere_cert(tarea(t99), _) )).

test(modificar_estado) :-
    sandbox(( modificar_tarea(t01, estado, en_progreso),
              tarea(t01, _, _, _, _, en_progreso) )).

test(modificar_estado_invalido, [throws(rrhh_error(estado_invalido(perdida)))]) :-
    sandbox(modificar_tarea(t01, estado, perdida)).

:- end_tests(tareas).

% ===============================================================
:- begin_tests(consultas).

test(empleados_de_depto) :-
    empleados_de_depto(operaciones, Ids),
    Ids == [e02, e07, e08, e09, e10].

test(empleados_de_cargo) :-
    empleados_de_cargo(tecnico, Ids),
    Ids == [e05, e06].

test(buscar_por_nombre_sin_mayusculas) :-
    buscar_empleados('TORRES', Ids),
    Ids == [e05].

test(buscar_sin_resultados) :-
    buscar_empleados(zzz, Ids),
    Ids == [].

test(tareas_por_estado) :-
    tareas_por_estado(en_progreso, Ids),
    Ids == [t02].

test(pendientes_por_prioridad) :-
    tareas_pendientes_por_prioridad(Ids),
    Ids == [t01, t05, t03, t04, t06, t08].

:- end_tests(consultas).
