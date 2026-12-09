:- encoding(utf8).
%% test_api.pl
%% Pruebas de la fachada prolog/api.pl (Fase 9).
%%
%% Cubre, para cada grupo de predicados:
%%   - caso feliz,
%%   - un error tipico (rrhh_error) y el caso sin resultados,
%%   - la forma exacta de la salida (campos y tipos planos).
%%
%% La prueba de "salida plana" recorre el diccionario completo y falla si
%% aparece un termino compuesto (fechas, asignaciones, motivos, ...).
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_api.pl

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

% ===============================================================
% Ayudantes
% ===============================================================

api_ok(Resp, Datos) :-
    Resp = _{ok: true, datos: Datos}.

api_error(Resp, Codigo) :-
    Resp = _{ok: false, error: Error},
    get_dict(codigo, Error, Codigo).

%% plano(+Valor): solo listas, diccionarios y valores atomicos.
plano(V) :- var(V), !, fail.
plano(V) :- string(V), !.
plano(V) :- number(V), !.
plano(V) :- atom(V), !.
plano([]) :- !.
plano([H|T]) :- !, plano(H), plano(T).
plano(D) :-
    is_dict(D), !,
    dict_pairs(D, _, Pairs),
    plano_pares(Pairs).
plano(_) :- fail.

plano_pares([]).
plano_pares([_-V|T]) :- plano(V), plano_pares(T).

%% api_limpia: deja el estado de la fachada limpio entre pruebas.
api_limpia :-
    retractall(api_h_plan_pendiente(_)),
    retractall(api_sugerencias_pendientes(_, _)).

% ===============================================================
:- begin_tests(api_contrato).

test(exito) :-
    api_ver_empleado('e01', Resp),
    api_ok(Resp, Datos),
    get_dict(id, Datos, "e01"),
    get_dict(nombre, Datos, "Laura Mendez").

test(sin_resultado, [cleanup(api_limpia)]) :-
    api_ver_empleado('e99', Resp),
    api_error(Resp, 'sin_resultado').

test(error_rrhh) :-
    api_agregar_cargo('gerente', 10, 10, 1, Resp),
    api_error(Resp, cargo_duplicado),
    get_dict(detalle, Resp.error, Detalle),
    string(Detalle).

test(error_interno) :-
    api_h_ejecutar(throw(boom), _, Resp),
    api_error(Resp, error_interno).

test(salida_plana_empleados) :-
    api_listar_empleados(Resp),
    api_ok(Resp, Datos),
    plano(Datos),
    length(Datos, 12).

test(fecha_invalida) :-
    api_ver_plan_semana('2026-13-01', Resp),
    api_error(Resp, fecha_invalida).

test(periodo_invalido) :-
    api_puntuaciones('e01', Resp),
    api_ok(Resp, _),
    api_eliminar_puntuacion('e01', '2026-13', Resp2),
    api_error(Resp2, periodo_invalido).

:- end_tests(api_contrato).

% ===============================================================
:- begin_tests(api_empleados).

test(listar_forma) :-
    api_listar_empleados(Resp),
    api_ok(Resp, [E|_]),
    msort([cargo, depto, id, ingreso, nombre, salario], Claves),
    dict_pairs(E, _, Pairs),
    pairs_keys(Pairs, Keys0),
    msort(Keys0, Claves).

test(ver_empleado) :-
    api_ver_empleado('e05', Resp),
    api_ok(Resp, E),
    get_dict(cargo, E, "tecnico"),
    get_dict(ingreso, E, "2021-02-15").

test(buscar) :-
    api_buscar_empleados('ana', Resp),
    api_ok(Resp, Datos),
    maplist(get_dict(id), Datos, Ids),
    Ids == ["e05"].

test(por_depto) :-
    api_empleados_de_depto('operaciones', Resp),
    api_ok(Resp, Datos),
    maplist(get_dict(id), Datos, Ids),
    Ids == ["e02", "e07", "e08", "e09", "e10"].

test(por_cargo) :-
    api_empleados_de_cargo('auxiliar', Resp),
    api_ok(Resp, Datos),
    maplist(get_dict(id), Datos, Ids),
    Ids == ["e11", "e12"].

test(depto_inexistente) :-
    api_empleados_de_depto('marte', Resp),
    api_error(Resp, depto_inexistente).

test(alta_modificacion_baja, [cleanup(api_limpia)]) :-
    sandbox((
        api_agregar_empleado('e99', 'Test Uno', 'operario', 'operaciones',
                             10.0, '2025-01-31', R1),
        api_ok(R1, _),
        api_modificar_empleado('e99', 'salario', 12.5, R2),
        api_ok(R2, E2),
        get_dict(salario, E2, 12.5),
        api_modificar_empleado('e99', 'ingreso', '2025-02-01', R3),
        api_ok(R3, E3),
        get_dict(ingreso, E3, "2025-02-01"),
        api_eliminar_empleado('e99', R4),
        api_ok(R4, _),
        \+ empleado('e99', _, _, _, _, _)
    )).

test(alta_duplicada, [cleanup(api_limpia)]) :-
    sandbox((
        api_agregar_empleado('e01', 'X', 'operario', 'operaciones',
                             10.0, '2025-01-01', Resp),
        api_error(Resp, id_duplicado)
    )).

test(cargos_forma) :-
    api_listar_cargos(Resp),
    api_ok(Resp, Datos),
    plano(Datos),
    length(Datos, 5).

test(cargo_alta_modificacion_baja, [cleanup(api_limpia)]) :-
    sandbox((
        api_agregar_cargo('piloto', 20, 10, 2, R1),
        api_ok(R1, C1),
        get_dict(cargo, C1, "piloto"),
        api_modificar_cargo('piloto', 'max_horas', 22, R2),
        api_ok(R2, C2),
        get_dict(max_horas, C2, 22),
        api_eliminar_cargo('piloto', R3),
        api_ok(R3, _),
        \+ cargo('piloto', _, _, _)
    )).

test(deptos_forma) :-
    api_listar_deptos(Resp),
    api_ok(Resp, Datos),
    plano(Datos),
    length(Datos, 4).

test(depto_alta_baja, [cleanup(api_limpia)]) :-
    sandbox((
        api_agregar_empleado('e99', 'Test Dos', 'operario', 'operaciones',
                             10.0, '2025-01-01', _),
        api_agregar_depto('logistica', 'e99', R1),
        api_ok(R1, D1),
        get_dict(depto, D1, "logistica"),
        get_dict(jefe, D1, "e99"),
        api_eliminar_depto('logistica', R2),
        api_ok(R2, _)
    )).

:- end_tests(api_empleados).

% ===============================================================
:- begin_tests(api_jerarquia).

test(cadena) :-
    api_cadena_de_mando('e07', Resp),
    api_ok(Resp, Datos),
    maplist(get_dict(id), Datos, Ids),
    Ids == ["e02", "e01"].

test(subordinados) :-
    api_subordinados('e02', Resp),
    api_ok(Resp, Datos),
    maplist(get_dict(id), Datos, Ids),
    Ids == ["e07", "e08", "e09", "e10"].

test(puede_aprobar_si) :-
    api_puede_aprobar('e02', 'e07', 'vacaciones', Resp),
    api_ok(Resp, D),
    get_dict(puede, D, true).

test(puede_aprobar_no) :-
    api_puede_aprobar('e07', 'e07', 'vacaciones', Resp),
    api_ok(Resp, D),
    get_dict(puede, D, false),
    get_dict(motivo, D, "es_el_mismo").

test(quien_puede) :-
    api_quien_puede_aprobar('e11', 'permiso', Resp),
    api_ok(Resp, Datos),
    maplist(get_dict(id), Datos, Ids),
    Ids == ["e04"].

test(asignar_y_quitar_jefe, [cleanup(api_limpia)]) :-
    sandbox((
        api_asignar_jefe('e10', 'e03', R1),
        api_ok(R1, _),
        jefe_de('e10', 'e03'),
        api_quitar_jefe('e10', R2),
        api_ok(R2, _),
        \+ jefe_de('e10', _)
    )).

test(asignar_jefe_invalido, [cleanup(api_limpia)]) :-
    sandbox((
        api_asignar_jefe('e02', 'e11', Resp),
        api_error(Resp, nivel_jefe_insuficiente)
    )).

:- end_tests(api_jerarquia).

% ===============================================================
:- begin_tests(api_certificaciones).

test(alertas_forma) :-
    api_alertas('2026-12-01', Resp),
    api_ok(Resp, Datos),
    plano(Datos),
    Datos \== [],
    maplist(get_dict(tipo), Datos, Tipos),
    memberchk("certificacion", Tipos).

test(listar_certificaciones) :-
    api_listar_certificaciones('e05', Resp),
    api_ok(Resp, Datos),
    maplist(get_dict(cert), Datos, Certs),
    Certs == ["Electricidad industrial", "Soldadura certificada"].

test(certificacion_crud, [cleanup(api_limpia)]) :-
    sandbox((
        api_agregar_certificacion('e12', 'Nueva', '2027-01-31', R1),
        api_ok(R1, C1),
        get_dict(vence, C1, "2027-01-31"),
        api_renovar_certificacion('e12', 'Nueva', '2028-01-31', R2),
        api_ok(R2, C2),
        get_dict(vence, C2, "2028-01-31"),
        api_eliminar_certificacion('e12', 'Nueva', R3),
        api_ok(R3, _),
        \+ certificacion('e12', 'Nueva', _)
    )).

test(certificacion_duplicada, [cleanup(api_limpia)]) :-
    sandbox((
        api_agregar_certificacion('e01', 'Gestion de proyectos',
                                  '2028-01-01', Resp),
        api_error(Resp, certificacion_duplicada)
    )).

test(ausencias_forma) :-
    api_listar_ausencias('e07', Resp),
    api_ok(Resp, [A]),
    get_dict(tipo, A, "vacaciones"),
    get_dict(inicio, A, "2026-11-28"),
    get_dict(fin, A, "2026-12-05").

test(ausencia_crud, [cleanup(api_limpia)]) :-
    sandbox((
        api_agregar_ausencia('e12', 'permiso', '2027-01-10', '2027-01-11', R1),
        api_ok(R1, A1),
        get_dict(tipo, A1, "permiso"),
        api_eliminar_ausencia('e12', '2027-01-10', R2),
        api_ok(R2, _),
        \+ ausencia('e12', _, _, _)
    )).

test(ausencia_solapada, [cleanup(api_limpia)]) :-
    sandbox((
        api_agregar_ausencia('e07', 'permiso', '2026-12-01', '2026-12-02', Resp),
        api_error(Resp, ausencia_solapada)
    )).

:- end_tests(api_certificaciones).

% ===============================================================
:- begin_tests(api_turnos).

test(catalogo) :-
    api_catalogo_turnos(Resp),
    api_ok(Resp, [M, T, N]),
    get_dict(turno, M, "manana"),
    get_dict(turno, T, "tarde"),
    get_dict(turno, N, "noche"),
    get_dict(nocturno, N, "si").

test(cobertura_forma) :-
    api_cobertura(Resp),
    api_ok(Resp, Datos),
    plano(Datos),
    length(Datos, 6).

test(cobertura_crud, [cleanup(api_limpia)]) :-
    sandbox((
        api_establecer_cobertura('operaciones', 'manana', 2, R1),
        api_ok(R1, C1),
        get_dict(min, C1, 2),
        api_eliminar_cobertura('operaciones', 'manana', R2),
        api_ok(R2, _),
        \+ cobertura_requerida('operaciones', 'manana', _)
    )).

test(disponibilidad) :-
    api_disponibilidad('e07', Resp),
    api_ok(Resp, Datos),
    length(Datos, 4),
    [D|_] = Datos,
    get_dict(dia, D, "lunes").

test(disponibilidad_crud, [cleanup(api_limpia)]) :-
    sandbox((
        api_agregar_disponibilidad('e12', 'viernes', 'noche', R1),
        api_ok(R1, _),
        api_eliminar_disponibilidad('e12', 'viernes', 'noche', R2),
        api_ok(R2, _),
        \+ disponibilidad('e12', 'viernes', 'noche')
    )).

test(preferencias) :-
    api_preferencias('e09', Resp),
    api_ok(Resp, [P]),
    get_dict(turno, P, "tarde"),
    get_dict(peso, P, 3).

test(preferencia_crud, [cleanup(api_limpia)]) :-
    sandbox((
        api_establecer_preferencia('e12', 'tarde', -2, R1),
        api_ok(R1, P1),
        get_dict(peso, P1, -2),
        api_eliminar_preferencia('e12', 'tarde', R2),
        api_ok(R2, _)
    )).

test(asignacion_crud, [cleanup(api_limpia)]) :-
    sandbox((
        retractall(asignacion(_, _, _)),
        api_agregar_asignacion('e07', '2026-12-21', 'manana', R1),
        api_ok(R1, _),
        api_asignaciones('2026-12-21', R2),
        api_ok(R2, [A]),
        get_dict(emp, A, "e07"),
        api_eliminar_asignacion('e07', '2026-12-21', 'manana', R3),
        api_ok(R3, _),
        \+ asignacion('e07', _, _)
    )).

test(puede_asignarse) :-
    sandbox((
        retractall(asignacion(_, _, _)),
        api_puede_asignarse('e07', '2026-12-21', 'manana', Resp),
        api_ok(Resp, D),
        get_dict(puede, D, true),
        get_dict(motivos, D, [])
    )).

test(rechazo_ya_asignado_unico) :-
    sandbox((
        retractall(asignacion(_, _, _)),
        agregar_asignacion('e07', date(2026, 12, 21), manana),
        api_motivos_rechazo('e07', '2026-12-21', 'tarde', Resp),
        api_ok(Resp, Motivos),
        memberchk("ya_asignado(manana)", Motivos),
        \+ memberchk("descanso_insuficiente(2026-12-21, manana, _, _)", Motivos)
    )).

:- end_tests(api_turnos).

% ===============================================================
:- begin_tests(api_planificador).

test(planificar_y_confirmar, [cleanup(api_limpia)]) :-
    sandbox((
        retractall(asignacion(_, _, _)),
        api_planificar_semana('2026-12-21', R1),
        api_ok(R1, D1),
        get_dict(semana, D1, "2026-12-21"),
        get_dict(plan, D1, Plan),
        length(Plan, 42),
        get_dict(huecos, D1, []),
        api_plan_pendiente(R2),
        api_ok(R2, D2),
        get_dict(semana, D2, "2026-12-21"),
        api_verificar_plan_pendiente(R3),
        api_ok(R3, D3),
        get_dict(valido, D3, true),
        api_confirmar_plan_pendiente(R4),
        api_ok(R4, _),
        length(Plan, 42),
        api_ver_plan_semana('2026-12-21', R5),
        api_ok(R5, D5),
        get_dict(plan, D5, PlanGuardado),
        length(PlanGuardado, 42),
        api_plan_pendiente(R6),
        api_error(R6, 'sin_resultado')
    )).

test(descartar, [cleanup(api_limpia)]) :-
    api_descartar_plan_pendiente(Resp),
    api_ok(Resp, _),
    api_plan_pendiente(R2),
    api_error(R2, 'sin_resultado').

test(explicar_hueco) :-
    api_explicar_hueco('operaciones', '2026-12-01', 'manana', Resp),
    api_ok(Resp, Datos),
    plano(Datos),
    Datos \== [],
    [E|_] = Datos,
    get_dict(motivos, E, Motivos),
    Motivos \== [].

test(replanificar_ausencia, [cleanup(api_limpia)]) :-
    sandbox((
        retractall(asignacion(_, _, _)),
        planificar_semana(date(2026, 12, 21), Plan, []),
        confirmar_plan(Plan),
        api_registrar_ausencia_y_replanificar(
            'e07', 'incapacidad', '2026-12-21', '2026-12-21', R1),
        api_ok(R1, D1),
        get_dict(afectadas, D1, Afectadas),
        Afectadas \== [],
        get_dict(nuevas, D1, _),
        get_dict(huecos, D1, _),
        ausencia('e07', incapacidad, date(2026, 12, 21), date(2026, 12, 21)),
        api_plan_pendiente(R2),
        api_error(R2, 'sin_resultado')
    )).

:- end_tests(api_planificador).

% ===============================================================
:- begin_tests(api_desempeno).

test(evaluacion_forma) :-
    api_evaluacion('e01', '2026-12-01', Resp),
    api_ok(Resp, D),
    plano(D),
    get_dict(emp, D, "e01"),
    get_dict(clases, D, ["alto_desempeno"]),
    get_dict(tendencia, D, "estable").

test(evaluacion_sin_datos) :-
    sandbox((
        retractall(puntuacion('e04', _, _)),
        api_evaluacion('e04', '2026-12-01', Resp),
        api_ok(Resp, D),
        get_dict(clases, D, ["sin_datos"]),
        get_dict(tendencia, D, "sin_datos"),
        get_dict(promedio, D, sin_datos)
    )).

test(puntuaciones) :-
    api_puntuaciones('e01', Resp),
    api_ok(Resp, Datos),
    length(Datos, 5),
    [P|_] = Datos,
    get_dict(periodo, P, "2026-07").

test(puntuacion_crud, [cleanup(api_limpia)]) :-
    sandbox((
        api_registrar_puntuacion('e04', '2026-12', 70, R1),
        api_ok(R1, P1),
        get_dict(periodo, P1, "2026-12"),
        api_modificar_puntuacion('e04', '2026-12', 75, R2),
        api_ok(R2, P2),
        get_dict(valor, P2, 75),
        api_eliminar_puntuacion('e04', '2026-12', R3),
        api_ok(R3, _),
        \+ puntuacion('e04', periodo(2026, 12), _)
    )).

test(candidato_falso) :-
    api_candidato_a_ascenso('e06', '2026-12-01', Resp),
    api_ok(Resp, D),
    get_dict(candidato, D, false).

test(recomendaciones) :-
    api_recomendaciones('e06', '2026-12-01', Resp),
    api_ok(Resp, Datos),
    plano(Datos),
    memberchk("plan_de_mejora(desempeno_bajo)", Datos).

test(parametros) :-
    api_parametros_desempeno(Resp),
    api_ok(Resp, Datos),
    length(Datos, 6),
    maplist(get_dict(nombre), Datos, Nombres),
    memberchk("ventana", Nombres).

test(parametro_crud, [cleanup(api_limpia)]) :-
    sandbox((
        api_establecer_parametro_desempeno('umbral_alto', 90, Resp),
        api_ok(Resp, D),
        get_dict(valor, D, 90)
    )).

:- end_tests(api_desempeno).

% ===============================================================
:- begin_tests(api_tareas).

test(listar_todas) :-
    api_listar_tareas('', Resp),
    api_ok(Resp, Datos),
    plano(Datos),
    length(Datos, 8).

test(listar_por_estado) :-
    api_listar_tareas('pendiente', Resp),
    api_ok(Resp, Datos),
    length(Datos, 6).

test(tarea_crud, [cleanup(api_limpia)]) :-
    sandbox((
        api_agregar_tarea('t99', 'Tarea de prueba', 'ofimatica', 2.0, 'baja', R1),
        api_ok(R1, T1),
        get_dict(estado, T1, "pendiente"),
        api_modificar_tarea('t99', 'estado', 'en_progreso', R2),
        api_ok(R2, T2),
        get_dict(estado, T2, "en_progreso"),
        api_modificar_tarea('t99', 'estado', 'pendiente', R3),
        api_ok(R3, _),
        api_eliminar_tarea('t99', R4),
        api_ok(R4, _),
        \+ tarea('t99', _, _, _, _, _)
    )).

test(habilidades) :-
    api_habilidades('e05', Resp),
    api_ok(Resp, Datos),
    length(Datos, 3),
    [H|_] = Datos,
    get_dict(habilidad, H, "electronica").

test(habilidad_crud, [cleanup(api_limpia)]) :-
    sandbox((
        api_establecer_habilidad('e12', 'ofimatica', 5, R1),
        api_ok(R1, H1),
        get_dict(nivel, H1, 5),
        api_eliminar_habilidad('e12', 'ofimatica', R2),
        api_ok(R2, _),
        \+ habilidad('e12', 'ofimatica', _)
    )).

test(ranking) :-
    api_ranking_tarea('t01', '2026-12-01', Resp),
    api_ok(Resp, Datos),
    plano(Datos),
    Datos \== [],
    [R|_] = Datos,
    get_dict(emp, R, "e03").

test(mejor_empleado) :-
    api_mejor_empleado('t01', '2026-12-01', Resp),
    api_ok(Resp, D),
    get_dict(emp, D, "e03").

test(mejor_empleado_sin_candidatos, [cleanup(api_limpia)]) :-
    sandbox((
        retractall(habilidad(_, mantenimiento_preventivo, _)),
        api_mejor_empleado('t01', '2026-12-01', Resp),
        api_error(Resp, 'sin_resultado')
    )).

test(excluidos) :-
    api_excluidos_tarea('t05', '2026-12-01', Resp),
    api_ok(Resp, Datos),
    plano(Datos),
    memberchk(_{emp: "e07", motivos: _}, Datos).

test(sugerencias, [cleanup(api_limpia)]) :-
    sandbox((
        api_sugerir_asignaciones('2026-12-01', R1),
        api_ok(R1, D1),
        get_dict(sugerencias, D1, Sugerencias),
        Sugerencias \== [],
        [S|_] = Sugerencias,
        get_dict(tarea, S, _),
        api_confirmar_sugerencias('2026-12-01', R2),
        api_ok(R2, _),
        asignacion_tarea(_, _)
    )).

test(asignar_desasignar_tarea, [cleanup(api_limpia)]) :-
    sandbox((
        api_asignar_tarea('t03', 'e05', '2026-12-01', R1),
        api_ok(R1, _),
        asignacion_tarea(t03, e05),
        api_desasignar_tarea('t03', '2026-12-01', R2),
        api_ok(R2, _),
        \+ asignacion_tarea(t03, _)
    )).

:- end_tests(api_tareas).

% ===============================================================
:- begin_tests(api_metricas).

test(horas_forma) :-
    sandbox((
        retractall(asignacion(_, _, _)),
        agregar_asignacion('e07', date(2026, 12, 21), manana),
        api_horas_semana('2026-12-21', Resp),
        api_ok(Resp, Datos),
        plano(Datos),
        memberchk(_{emp: "e07", horas: 8}, Datos)
    )).

test(equidad_forma) :-
    api_equidad_semana('2026-12-21', Resp),
    api_ok(Resp, D),
    plano(D),
    get_dict(sin_datos, D, false).

test(nomina_empleado) :-
    sandbox((
        retractall(asignacion(_, _, _)),
        agregar_asignacion('e07', date(2026, 12, 21), manana),
        api_nomina_empleado('e07', '2026-12-21', [], Resp),
        api_ok(Resp, N),
        get_dict(normales, N, 8),
        get_dict(extras, N, 0),
        get_dict(total, N, 88)
    )).

test(nomina_semana) :-
    sandbox((
        retractall(asignacion(_, _, _)),
        agregar_asignacion('e07', date(2026, 12, 21), manana),
        api_nomina_semana('2026-12-21', Resp),
        api_ok(Resp, D),
        get_dict(total, D, 88),
        get_dict(empleados, D, Filas),
        memberchk(_{emp: "e07", nomina: _}, Filas)
    )).

test(nomina_mes) :-
    api_nomina_mes('2026-12', Resp),
    api_ok(Resp, D),
    plano(D),
    get_dict(total, D, _).

test(ausentismo_forma) :-
    api_ausentismo('2026-11-28', '2026-12-05', Resp),
    api_ok(Resp, D),
    plano(D),
    get_dict(ausentes, D, Ausentes),
    Ausentes >= 2.

test(cobertura_semana_forma) :-
    api_cobertura_semana('2026-12-21', Resp),
    api_ok(Resp, D),
    plano(D),
    get_dict(requeridas, D, Requeridas),
    Requeridas > 0.

test(violaciones_forma) :-
    api_violaciones_evitadas('2026-12-21', Resp),
    api_ok(Resp, Datos),
    length(Datos, 8),
    last(Datos, Ultimo),
    get_dict(causa, Ultimo, "total").

test(parametros_nomina) :-
    api_parametros_nomina(Resp),
    api_ok(Resp, Datos),
    length(Datos, 3).

test(parametro_nomina_crud, [cleanup(api_limpia)]) :-
    sandbox((
        api_establecer_parametro_nomina('jornada_semanal', 38, Resp),
        api_ok(Resp, D),
        get_dict(valor, D, 38)
    )).

test(indicadores_forma) :-
    api_indicadores_semana('2026-12-21', Resp),
    api_ok(Resp, D),
    plano(D),
    get_dict(semana, D, "2026-12-21"),
    get_dict(horas, D, _),
    get_dict(equidad, D, _),
    get_dict(nomina, D, _),
    get_dict(ausentismo, D, _),
    get_dict(cobertura, D, _),
    get_dict(violaciones, D, _).

:- end_tests(api_metricas).

% ===============================================================
:- begin_tests(api_sistema).

test(version) :-
    api_version(Resp),
    api_ok(Resp, D),
    get_dict(swipl, D, Version),
    string(Version).

test(resumen) :-
    api_resumen(Resp),
    api_ok(Resp, D),
    get_dict(empleados, D, 12),
    get_dict(deptos, D, 4),
    get_dict(cargos, D, 5),
    get_dict(tareas, D, 8).

test(ruta_estado) :-
    api_ruta_estado(Resp),
    api_ok(Resp, D),
    get_dict(ruta, D, Ruta),
    string(Ruta).

test(guardar_cargar_temporal) :-
    con_dir_temporal(api_guardar_cargar).

test(iniciar_temporal) :-
    con_dir_temporal(api_iniciar_temporal).

:- end_tests(api_sistema).

% ---- Ayudantes de sistema -------------------------------------

api_iniciar_temporal(Dir) :-
    ruta_en(Dir, 'estado_inicio.pl', Ruta),
    setup_call_cleanup(
        true,
        sandbox((
            api_iniciar(Ruta, R1),
            api_ok(R1, D1),
            get_dict(cargado, D1, false),
            api_guardar(_),
            api_iniciar(Ruta, R2),
            api_ok(R2, D2),
            get_dict(cargado, D2, true)
        )),
        restablecer_ruta_estado).

api_guardar_cargar(Dir) :-
    ruta_en(Dir, 'estado_api.pl', Ruta),
    setup_call_cleanup(
        true,
        sandbox((
            api_fijar_ruta_estado(Ruta, _),
            api_guardar(R1),
            api_ok(R1, _),
            exists_file(Ruta),
            agregar_empleado(e99, 'Temporal', operario, operaciones, 10.0,
                             date(2025, 1, 1)),
            api_cargar(R2),
            api_ok(R2, _),
            \+ empleado(e99, _, _, _, _, _)
        )),
        restablecer_ruta_estado).

con_dir_temporal(Meta) :-
    tmp_file(rrhh_api_test, Dir),
    make_directory_path(Dir),
    setup_call_cleanup(true, once(call(Meta, Dir)), borrar_dir(Dir)).

borrar_dir(Dir) :-
    (   exists_directory(Dir) -> delete_directory_and_contents(Dir) ; true ).

ruta_en(Dir, Nombre, Ruta) :- directory_file_path(Dir, Nombre, Ruta).
