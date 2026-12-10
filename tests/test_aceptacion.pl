:- encoding(utf8).
%% test_aceptacion.pl
%% Pruebas de aceptacion de la Fase 10 (decision D3).
%%
%% Hay exactamente una prueba por cada criterio de PLAN.md §9. Cada una usa
%% fechas fijas y, salvo la comprobacion estructural, el seed del proyecto
%% dentro de sandbox/1. No modifican ninguna regla de negocio.
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_aceptacion.pl

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

% ===============================================================
% Ayudantes locales (prefijo acep_ para no chocar con los de otros tests)
% ===============================================================

%% acep_limpiar: deja vacias las tablas que consulta el planificador.
acep_limpiar :-
    retractall(asignacion(_, _, _)),
    retractall(ausencia(_, _, _, _)),
    retractall(disponibilidad(_, _, _)),
    retractall(requiere_cert(_, _)),
    retractall(certificacion(_, _, _)),
    retractall(cobertura_requerida(_, _, _)),
    retractall(preferencia(_, _, _)).

acep_solo_cobertura(Depto, Turno, Min) :-
    retractall(cobertura_requerida(_, _, _)),
    assertz(cobertura_requerida(Depto, Turno, Min)).

acep_sumar_horas([], 0).
acep_sumar_horas([horas(_, H)|Horas], Total) :-
    acep_sumar_horas(Horas, Total0),
    Total is H + Total0.

%% acep_nomina_independiente(+Semana, -Total): calculo manual de la nomina
%% sobre las asignaciones, sin llamar a los predicados de nomina. Asume los
%% parametros por defecto: turnos de 8 h, jornada 40, factor 1.5 y recargo
%% nocturno 0.25.
acep_nomina_independiente(Semana, Total) :-
    findall(Pago,
            ( empleado(Emp, _, _, _, Salario, _),
              horas_asignadas(Emp, Semana, Horas),
              findall(8, ( asignacion(Emp, Fecha, noche),
                           inicio_semana(Fecha, Semana) ), Nocturnas),
              sum_list(Nocturnas, HorasNocturnas),
              (   Horas =< 40
              ->  PagoNormal is Salario * Horas
              ;   PagoNormal is Salario * (40 + (Horas - 40) * 1.5)
              ),
              Recargo is Salario * 0.25 * HorasNocturnas,
              Pago is PagoNormal + Recargo ),
            Pagos),
    sum_list(Pagos, Total).

% ===============================================================
:- begin_tests(aceptacion).

% §9.1: el planificador genera un plan semanal sin violar descansos,
% limites, ausencias ni certificaciones.
test(plan_semanal_sin_violaciones) :-
    sandbox((
        retractall(asignacion(_, _, _)),
        once(call_with_time_limit(60,
                 planificar_semana(date(2026, 12, 21), Plan, Huecos))),
        Huecos == [],
        length(Plan, 42),
        verificar_plan(Plan, [])
    )).

% §9.2: al registrar una ausencia se replanifica solo lo necesario.
test(replanificacion_solo_lo_necesario) :-
    sandbox((
        acep_limpiar,
        acep_solo_cobertura(mantenimiento, manana, 1),
        agregar_asignacion(e05, date(2026, 12, 21), manana),
        agregar_asignacion(e06, date(2026, 12, 22), manana),
        registrar_ausencia_y_replanificar(
            e05, vacaciones, date(2026, 12, 21), date(2026, 12, 21),
            replanificacion(Retiradas, Nuevas, [])),
        Retiradas == [asignacion(e05, date(2026, 12, 21), manana)],
        Nuevas = [asignacion(Nuevo, date(2026, 12, 21), manana)],
        memberchk(Nuevo, [e03, e06]),
        ausencia(e05, vacaciones, date(2026, 12, 21), date(2026, 12, 21)),
        \+ asignacion(e05, date(2026, 12, 21), manana),
        asignacion(Nuevo, date(2026, 12, 21), manana),
        % La asignacion no afectada sigue exactamente igual.
        asignacion(e06, date(2026, 12, 22), manana)
    )).

% §9.3: las alertas de certificaciones a 30 dias funcionan correctamente.
test(alertas_de_certificaciones_a_30_dias) :-
    sandbox((
        alertas_certificaciones(date(2026, 12, 1), Alertas),
        Alertas == [ alerta(e11, 'Vigilancia y seguridad', vencida,    -730),
                     alerta(e03, 'Trabajo en alturas',      vencida,    -386),
                     alerta(e07, 'Manejo de montacargas',   por_vencer,    1),
                     alerta(e02, 'Manejo de montacargas',   por_vencer,   19),
                     alerta(e05, 'Soldadura certificada',   por_vencer,   30) ]
    )).

% §9.4: las reglas de jerarquia resuelven aprobaciones a cualquier
% profundidad.
test(aprobaciones_a_cualquier_profundidad) :-
    sandbox((
        quien_puede_aprobar(e07, vacaciones, [e02, e01]),
        puede_aprobar(e01, e07, vacaciones),
        puede_aprobar(e01, e12, vacaciones),
        % Los permisos y las horas extra solo los aprueba el jefe directo.
        puede_aprobar(e02, e07, permiso),
        \+ puede_aprobar(e01, e07, permiso),
        \+ puede_aprobar(e01, e07, hora_extra)
    )).

% §9.5: las clasificaciones y recomendaciones son consistentes con los
% umbrales definidos.
test(clasificaciones_y_recomendaciones_consistentes) :-
    sandbox((
        clasificacion(e02, date(2026, 12, 1),
                      [alto_desempeno, candidato_a_ascenso]),
        clasificacion(e05, date(2026, 12, 1), [desempeno_estable]),
        clasificacion(e12, date(2026, 12, 1), [alto_desempeno]),
        recomendaciones(e02, date(2026, 12, 1),
                        [ capacitacion(certificacion_por_vencer('Manejo de montacargas')),
                          ascenso(candidato),
                          bonificacion(alto_desempeno) ]),
        recomendaciones(e05, date(2026, 12, 1),
                        [ capacitacion(certificacion_por_vencer('Soldadura certificada')) ])
    )).

% §9.6: las metricas y la nomina coinciden con calculos manuales.
test(metricas_y_nomina_coinciden_con_calculo_manual) :-
    sandbox((
        retractall(asignacion(_, _, _)),
        planificar_backtracking(date(2026, 12, 21), Plan),
        confirmar_plan(Plan),
        cobertura_semana(date(2026, 12, 21),
                         cobertura(42, 42, 100, _, [])),
        horas_semana(date(2026, 12, 21), [], Horas),
        acep_sumar_horas(Horas, 336),
        nomina_semana(date(2026, 12, 21), [],
                      nomina_semana(_, TotalNomina)),
        acep_nomina_independiente(date(2026, 12, 21), TotalIndependiente),
        TotalNomina =:= TotalIndependiente
    )).

% §9.7: toda la logica esta en Prolog; Python solo gestiona la interfaz.
% Se comprueba que las reglas de negocio se definen en prolog/ y que, salvo
% el puente Janus, ningun archivo Python importa Prolog directamente.
test(logica_en_prolog_python_solo_interfaz) :-
    % Predicados de negocio representativos: todos viven en prolog/.
    forall(member(Meta, [ planificar_semana(_, _, _),
                          registrar_ausencia_y_replanificar(_, _, _, _, _),
                          clasificacion(_, _, _),
                          nomina_semana(_, _, _),
                          alertas_certificaciones(_, _),
                          puede_aprobar(_, _, _),
                          asignar_tarea(_, _, _) ]),
           ( predicate_property(Meta, file(Archivo)),
             sub_atom(Archivo, _, _, _, "prolog/") )),
    % La fachada api_* es el unico contrato que consume Python.
    forall(( current_predicate(F/A),
             atom_concat(api_, _, F) ),
           ( length(Argumentos, A),
             MetaApi =.. [F|Argumentos],
             (   predicate_property(MetaApi, file(ArchivoApi))
             ->  (   % Los ayudantes api_* de las propias pruebas no son fachada.
                     sub_atom(ArchivoApi, _, _, _, "tests/")
                 ->  true
                 ;   sub_atom(ArchivoApi, _, _, _, "prolog/api.pl")
                 )
             ;   % Estados dinamicos declarados en api.pl, aun sin clausulas.
                 predicate_property(MetaApi, dynamic)
             ) )),
    % Solo el puente puede importar Janus; el resto es interfaz pura.
    forall(member(Archivo, [ 'python/consola.py',
                             'python/entrada.py',
                             'python/tablas.py' ]),
           ( read_file_to_string(Archivo, Texto, []),
             \+ sub_string(Texto, _, _, _, "janus_swi"),
             \+ sub_string(Texto, _, _, _, "query_once") )).

:- end_tests(aceptacion).
