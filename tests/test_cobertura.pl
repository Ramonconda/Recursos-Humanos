:- encoding(utf8).
%% test_cobertura.pl
%% Pruebas anadidas en la Fase 10 al medir la cobertura con
%% library(prolog_coverage) (ver docs/cobertura.md).
%%
%% Cada grupo cubre clausulas que la suite original no ejecutaba:
%% catalogos, campos de modificacion poco usados, ramas de error defensivas
%% y conversiones de la fachada. No cambian ninguna regla de negocio.
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_cobertura.pl

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

cov_ok(Resp, Datos) :-
    Resp = _{ok: true, datos: Datos}.

% ===============================================================
:- begin_tests(cobertura_datos).

test(dias_restantes_del_catalogo) :-
    dia_valido(miercoles),
    dia_valido(jueves).

:- end_tests(cobertura_datos).

% ===============================================================
:- begin_tests(cobertura_gestion).

test(modificar_nombre_empleado) :-
    sandbox(( modificar_empleado(e01, nombre, 'Nombre Nuevo'),
              empleado(e01, 'Nombre Nuevo', _, _, _, _) )).

test(modificar_campos_de_tarea) :-
    sandbox(( modificar_tarea(t01, descripcion, 'Descripcion nueva'),
              modificar_tarea(t01, habilidad, pintura),
              modificar_tarea(t01, horas, 5.5),
              modificar_tarea(t01, prioridad, baja),
              tarea(t01, 'Descripcion nueva', pintura, 5.5, baja, pendiente) )).

:- end_tests(cobertura_gestion).

% ===============================================================
:- begin_tests(cobertura_desempeno).

test(empleados_con_clase_estable) :-
    sandbox(( empleados_con_clase(desempeno_estable, date(2026, 12, 1), Emps),
              memberchk(e03, Emps) )).

test(empleados_con_clase_candidato) :-
    sandbox(( empleados_con_clase(candidato_a_ascenso, date(2026, 12, 1), Emps),
              Emps == [e02, e04] )).

:- end_tests(cobertura_desempeno).

% ===============================================================
:- begin_tests(cobertura_tareas).

test(confirmar_sugerencia_invalida, [throws(rrhh_error(sugerencia_invalida(foo)))]) :-
    sandbox(confirmar_sugerencias([foo], date(2026, 12, 1))).

:- end_tests(cobertura_tareas).

% ===============================================================
:- begin_tests(cobertura_metricas).

% La API publica no permite una cobertura requerida de 0 (validar_cobertura/3
% la rechaza) y, sin filas, cobertura_semana/2 toma otra rama. Se cubre el
% ayudante directamente como rama defensiva.
test(porcentaje_con_requeridas_cero) :-
    porcentaje(0, 0, sin_datos).

:- end_tests(cobertura_metricas).

% ===============================================================
:- begin_tests(cobertura_planificador).

test(normalizar_slot_compuesto) :-
    normalizar_slot(slot(operaciones, date(2026, 12, 21), manana),
                    slot(operaciones, date(2026, 12, 21), manana)).

test(normalizar_slot_con_guiones) :-
    normalizar_slot(operaciones-date(2026, 12, 21)-manana,
                    slot(operaciones, date(2026, 12, 21), manana)).

test(normalizar_slot_invalido, [throws(rrhh_error(slot_invalido(foo)))]) :-
    normalizar_slot(foo, _).

test(anadir_plan_temporal_solo_nuevas) :-
    sandbox(( \+ asignacion(e12, date(2026, 12, 21), manana),
              violaciones_evitadas(date(2026, 12, 21),
                                   [asignacion(e12, date(2026, 12, 21), manana)],
                                   _),
              \+ asignacion(e12, date(2026, 12, 21), manana) )).

test(mismos_pares_recorre_la_semana) :-
    mismos_pares(date(2026, 12, 21),
                 [ date(2026, 12, 21)-slot(a),
                   date(2026, 12, 21)-slot(b),
                   date(2026, 12, 28)-slot(c) ],
                 Slots, Resto),
    Slots == [slot(a), slot(b)],
    Resto == [date(2026, 12, 28)-slot(c)].

:- end_tests(cobertura_planificador).

% ===============================================================
:- begin_tests(cobertura_planificador_clp).

test(opcion_desconocida_es_ignorada) :-
    validar_opcion(desconocida).

test(planificar_sin_slots) :-
    planificar_clpfd_1(date(2026, 12, 21), [], _, [], []).

:- end_tests(cobertura_planificador_clp).

% ===============================================================
:- begin_tests(cobertura_restricciones).

test(orden_con_certificacion_faltante) :-
    sandbox(( agregar_requisito_cert(turno(manana), 'Certificado X'),
              agregar_requisito_cert(turno(manana), 'Certificado Y'),
              motivos_rechazo(e12, date(2026, 12, 7), manana, Motivos),
              Motivos == [ certificacion_faltante('Certificado X'),
                           certificacion_faltante('Certificado Y') ] )).

:- end_tests(cobertura_restricciones).

% ===============================================================
:- begin_tests(cobertura_api).

test(helper_texto_numero_y_termino) :-
    api_h_txt(42, "42"),
    api_h_txt(foo(bar), Texto),
    string(Texto).

test(helper_numero_desde_texto) :-
    api_h_numero("12.5", 12.5),
    api_h_numero('7', 7).

test(helper_fecha_y_periodo_compuestos) :-
    api_h_fecha(date(2026, 12, 21), date(2026, 12, 21)),
    api_h_periodo(periodo(2026, 12), periodo(2026, 12)).

test(helper_violacion) :-
    api_h_violacion(violacion(e01, date(2026, 12, 21), manana, []), D),
    get_dict(emp, D, "e01"),
    get_dict(motivos, D, []).

test(helper_equidad_sin_datos) :-
    api_h_equidad(sin_datos, D),
    get_dict(sin_datos, D, true).

test(catalogo_dias) :-
    api_catalogo_dias(Resp),
    cov_ok(Resp, Dias),
    length(Dias, 7),
    memberchk("miercoles", Dias).

test(catalogo_tipos_ausencia) :-
    api_catalogo_tipos_ausencia(Resp),
    cov_ok(Resp, Tipos),
    Tipos \== [].

test(parametros_de_asignacion) :-
    api_parametros_asignacion(Resp),
    cov_ok(Resp, Pares),
    length(Pares, 4).

test(establecer_parametro_asignacion) :-
    sandbox(( api_establecer_parametro_asignacion("peso_habilidad", 40, Resp),
              cov_ok(Resp, D),
              get_dict(nombre, D, "peso_habilidad") )).

test(modificar_nombre_empleado) :-
    sandbox(( api_modificar_empleado('e01', 'nombre', 'Nombre API', Resp),
              cov_ok(Resp, D),
              get_dict(nombre, D, "Nombre API") )).

test(modificar_salario_desde_texto) :-
    sandbox(( api_modificar_empleado('e01', 'salario', "12.5", Resp),
              cov_ok(Resp, D),
              get_dict(salario, D, 12.5) )).

test(salario_no_numerico, [throws(rrhh_error(valor_invalido("abc")))]) :-
    sandbox(api_h_numero("abc", _)).

test(modificar_nivel_de_cargo) :-
    sandbox(( api_modificar_cargo('auxiliar', 'nivel', 2, Resp),
              cov_ok(Resp, D),
              get_dict(nivel, D, 2) )).

test(modificar_horas_de_tarea) :-
    sandbox(( api_modificar_tarea('t01', 'horas', 5, Resp),
              cov_ok(Resp, D),
              get_dict(horas, D, 5) )).

test(plan_semanal_con_huecos) :-
    api_ver_plan_semana('2026-12-21', Resp),
    cov_ok(Resp, D),
    get_dict(huecos, D, Huecos),
    Huecos \== [].

:- end_tests(cobertura_api).
