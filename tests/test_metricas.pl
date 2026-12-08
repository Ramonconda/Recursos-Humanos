:- encoding(utf8).
%% test_metricas.pl
%% Pruebas de la Fase 8: parametros de nomina, horas, equidad, nomina semanal
%% y mensual, ausentismo, cobertura, violaciones evitadas y consolidado.
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_metricas.pl
%%
%% Todas las pruebas que modifican la base usan sandbox/1 (ver util.pl). Los
%% escenarios crean sus propios empleados, asignaciones y coberturas; solo la
%% prueba de aceptacion usa el seed y el planificador.

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

% ---- Ayudantes (fuera de begin_tests) ----

%% m_limpiar: escenario controlado sin asignaciones, ausencias ni cobertura.
m_limpiar :-
    retractall(asignacion(_, _, _)),
    retractall(ausencia(_, _, _, _)),
    retractall(cobertura_requerida(_, _, _)),
    retractall(disponibilidad(_, _, _)),
    retractall(certificacion(_, _, _)),
    retractall(requiere_cert(_, _)),
    retractall(preferencia(_, _, _)),
    restablecer_parametros_nomina.

%% m_escenario(+Empleados): base limpia con empleados emp(Emp, Depto, Salario, Ingreso).
m_escenario(Empleados) :-
    m_limpiar,
    retractall(empleado(_, _, _, _, _, _)),
    forall(member(emp(Emp, Depto, Salario, Ingreso), Empleados),
           assertz(empleado(Emp, 'Prueba', operario, Depto, Salario, Ingreso))).

m_asignacion(Emp, Fecha, Turno) :-
    assertz(asignacion(Emp, Fecha, Turno)).

m_ausencia(Emp, Tipo, Ini, Fin) :-
    assertz(ausencia(Emp, Tipo, Ini, Fin)).

m_cobertura(Depto, Turno, Min) :-
    assertz(cobertura_requerida(Depto, Turno, Min)).

%% m_turnos(+Emp, +Lunes, +N): asigna N turnos de manana, lunes en adelante.
m_turnos(Emp, Lunes, N) :-
    forall(between(1, N, D),
           (   D0 is D - 1,
               sumar_dias(Lunes, D0, Fecha),
               assertz(asignacion(Emp, Fecha, manana)) )).

m_cerca(A, B) :-
    Diferencia is abs(A - B),
    Diferencia < 0.005.

%% m_foto(-Foto): hechos que las metricas no deben modificar.
m_foto(foto(Asignaciones, Ausencias, Empleados)) :-
    findall(asignacion(A, B, C), asignacion(A, B, C), Asignaciones),
    findall(ausencia(A, B, C, D), ausencia(A, B, C, D), Ausencias),
    findall(empleado(A, B, C, D, E, F), empleado(A, B, C, D, E, F), Empleados).

m_lunes(date(2026, 12, 21)).
m_domingo(date(2026, 12, 27)).

%% m_sumar_horas(+Horas, -Total)
m_sumar_horas([], 0).
m_sumar_horas([horas(_, H)|Horas], Total) :-
    m_sumar_horas(Horas, Total0),
    Total is H + Total0.

%% m_nomina_independiente(+Semana, -Total): calculo manual sobre las
%% asignaciones. Asume turnos de 8 h (catalogo actual), jornada 40, factor 1.5
%% y recargo 0.25; no llama a los predicados de nomina.
m_nomina_independiente(Semana, Total) :-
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
:- begin_tests(metricas_parametros).

test(defecto_jornada) :-
    parametro_nomina(jornada_semanal, 40).

test(defecto_factor) :-
    parametro_nomina(factor_extra, 1.5).

test(defecto_recargo) :-
    parametro_nomina(recargo_nocturno, 0.25).

test(establecer_valido) :-
    sandbox(( establecer_parametro_nomina(jornada_semanal, 36),
              parametro_nomina_valor(jornada_semanal, 36) )).

test(establecer_no_duplica) :-
    sandbox(( establecer_parametro_nomina(jornada_semanal, 36),
              findall(V, parametro_nomina(jornada_semanal, V), Valores),
              Valores == [36] )).

test(nombre_desconocido,
     [throws(rrhh_error(parametro_nomina_invalido(inexistente)))]) :-
    sandbox(establecer_parametro_nomina(inexistente, 1)).

test(valor_no_numerico,
     [throws(rrhh_error(valor_parametro_invalido(jornada_semanal, cuarenta)))]) :-
    sandbox(establecer_parametro_nomina(jornada_semanal, cuarenta)).

test(jornada_cero,
     [throws(rrhh_error(valor_parametro_invalido(jornada_semanal, 0)))]) :-
    sandbox(establecer_parametro_nomina(jornada_semanal, 0)).

test(jornada_negativa,
     [throws(rrhh_error(valor_parametro_invalido(jornada_semanal, -1)))]) :-
    sandbox(establecer_parametro_nomina(jornada_semanal, -1)).

test(factor_menor_que_uno,
     [throws(rrhh_error(valor_parametro_invalido(factor_extra, 0.5)))]) :-
    sandbox(establecer_parametro_nomina(factor_extra, 0.5)).

test(factor_no_numerico,
     [throws(rrhh_error(valor_parametro_invalido(factor_extra, doble)))]) :-
    sandbox(establecer_parametro_nomina(factor_extra, doble)).

test(recargo_negativo,
     [throws(rrhh_error(valor_parametro_invalido(recargo_nocturno, -0.1)))]) :-
    sandbox(establecer_parametro_nomina(recargo_nocturno, -0.1)).

test(error_no_modifica_la_base) :-
    sandbox(( m_limpiar,
              catch(establecer_parametro_nomina(jornada_semanal, 0), _, true),
              parametro_nomina(jornada_semanal, 40) )).

test(restablecer) :-
    sandbox(( establecer_parametro_nomina(jornada_semanal, 36),
              establecer_parametro_nomina(factor_extra, 2),
              establecer_parametro_nomina(recargo_nocturno, 0.5),
              restablecer_parametros_nomina,
              parametro_nomina(jornada_semanal, 40),
              parametro_nomina(factor_extra, 1.5),
              parametro_nomina(recargo_nocturno, 0.25) )).

test(valor_nombre_desconocido,
     [throws(rrhh_error(parametro_nomina_invalido(otro)))]) :-
    sandbox(parametro_nomina_valor(otro, _)).

test(cambio_de_jornada_no_contamina) :-
    sandbox(( establecer_parametro_nomina(jornada_semanal, 35),
              parametro_nomina(jornada_semanal, 35) )).

test(restauracion_entre_pruebas) :-
    parametro_nomina(jornada_semanal, 40).

:- end_tests(metricas_parametros).

% ===============================================================
:- begin_tests(metricas_horas).

test(sin_asignaciones_cero) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              horas_semana(date(2026, 12, 21), [], Horas),
              memberchk(horas(e90, 0), Horas) )).

test(semana_vacia_todos_cero) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, operaciones, 10, date(2020, 1, 1))]),
              horas_semana(date(2026, 12, 21), [], Horas),
              forall(member(horas(_, H), Horas), H =:= 0) )).

test(incluye_todos_y_ordenado) :-
    sandbox(( m_escenario([emp(e91, operaciones, 10, date(2020, 1, 1)),
                           emp(e90, operaciones, 10, date(2020, 1, 1))]),
              horas_semana(date(2026, 12, 21), [], Horas),
              findall(Emp, member(horas(Emp, _), Horas), Emps),
              Emps == [e90, e91] )).

test(nocturno_cuenta_semana_de_inicio) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_asignacion(e90, date(2026, 12, 27), noche),
              horas_semana(date(2026, 12, 21), [], Horas),
              memberchk(horas(e90, 8), Horas),
              horas_semana(date(2026, 12, 28), [], Siguiente),
              memberchk(horas(e90, 0), Siguiente) )).

test(suma_varios_turnos) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_asignacion(e90, date(2026, 12, 21), manana),
              m_asignacion(e90, date(2026, 12, 22), tarde),
              horas_semana(date(2026, 12, 21), [], Horas),
              memberchk(horas(e90, 16), Horas) )).

test(ambito_departamento) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, administracion, 10, date(2020, 1, 1))]),
              m_asignacion(e90, date(2026, 12, 21), manana),
              m_asignacion(e91, date(2026, 12, 21), manana),
              horas_semana(date(2026, 12, 21), [departamento(operaciones)], Horas),
              findall(Emp, member(horas(Emp, _), Horas), Emps),
              Emps == [e90] )).

test(semana_se_normaliza) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_asignacion(e90, date(2026, 12, 21), manana),
              horas_semana(date(2026, 12, 23), [], Horas),
              memberchk(horas(e90, 8), Horas) )).

test(fecha_invalida,
     [throws(rrhh_error(fecha_invalida(date(2026, 2, 30))))]) :-
    sandbox(( m_limpiar, horas_semana(date(2026, 2, 30), [], _) )).

test(opcion_invalida,
     [throws(rrhh_error(opcion_invalida(manana)))]) :-
    sandbox(( m_limpiar, horas_semana(date(2026, 12, 21), [manana], _) )).

test(depto_inexistente,
     [throws(rrhh_error(depto_inexistente(inexistente)))]) :-
    sandbox(( m_limpiar,
              horas_semana(date(2026, 12, 21), [departamento(inexistente)], _) )).

test(opciones_no_lista,
     [throws(rrhh_error(opcion_invalida(no_es_lista)))]) :-
    sandbox(( m_limpiar,
              horas_semana(date(2026, 12, 21), no_es_lista, _) )).

test(horas_deterministas) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_asignacion(e90, date(2026, 12, 21), manana),
              horas_semana(date(2026, 12, 21), [], H1),
              horas_semana(date(2026, 12, 21), [], H2),
              H1 == H2 )).

:- end_tests(metricas_horas).

% ===============================================================
:- begin_tests(metricas_equidad).

test(ejemplo_varianza_16) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 4),
              m_turnos(e91, date(2026, 12, 21), 5),
              equidad_semana(date(2026, 12, 21), [], Equidad),
              Equidad == equidad(2, 36, 16, 4, 32, 40) )).

test(ejemplo_desviacion_flotante) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, operaciones, 10, date(2020, 1, 1)),
                           emp(e92, operaciones, 10, date(2020, 1, 1)),
                           emp(e93, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              m_turnos(e91, date(2026, 12, 21), 5),
              m_turnos(e92, date(2026, 12, 21), 6),
              m_turnos(e93, date(2026, 12, 21), 4),
              equidad_semana(date(2026, 12, 21), [], equidad(4, 40, 32, Desv, 32, 48)),
              m_cerca(Desv, 5.656854) )).

test(un_solo_empleado_varianza_cero) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              equidad_semana(date(2026, 12, 21), [], Equidad),
              Equidad == equidad(1, 40, 0, 0, 40, 40) )).

test(ambito_vacio_sin_datos) :-
    sandbox(( m_escenario([]),
              equidad_semana(date(2026, 12, 21), [], sin_datos) )).

test(incluye_cero_horas) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              equidad_semana(date(2026, 12, 21), [], Equidad),
              Equidad == equidad(2, 20, 400, 20, 0, 40) )).

test(varianza_racional) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, operaciones, 10, date(2020, 1, 1))]),
              m_asignacion(e90, date(2026, 12, 21), manana),
              equidad_semana(date(2026, 12, 21), [], Equidad),
              Equidad == equidad(2, 4, 16, 4, 0, 8) )).

test(minimo_y_maximo) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 1),
              m_turnos(e91, date(2026, 12, 21), 5),
              equidad_semana(date(2026, 12, 21), [], equidad(2, 24, 256, 16, 8, 40)) )).

test(ambito_departamento) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, administracion, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              m_turnos(e91, date(2026, 12, 21), 1),
              equidad_semana(date(2026, 12, 21), [departamento(operaciones)],
                             equidad(1, 40, 0, 0, 40, 40)) )).

test(opcion_invalida,
     [throws(rrhh_error(opcion_invalida(otra)))]) :-
    sandbox(( m_limpiar,
              equidad_semana(date(2026, 12, 21), [otra], _) )).

test(fecha_invalida,
     [throws(rrhh_error(fecha_invalida(date(2026, 13, 1))))]) :-
    sandbox(( m_limpiar, equidad_semana(date(2026, 13, 1), [], _) )).

:- end_tests(metricas_equidad).

% ===============================================================
:- begin_tests(metricas_nomina_empleado).

test(sin_extras_ni_recargo) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              nomina_empleado(e90, date(2026, 12, 21), Nomina),
              Nomina == nomina(40, 0, 0, 400, 0, 0, 400) )).

test(extras_y_recargo) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              m_asignacion(e90, date(2026, 12, 26), noche),
              nomina_empleado(e90, date(2026, 12, 21), Nomina),
              Nomina == nomina(40, 8, 8, 400, 120, 20, 540) )).

test(turno_partido_jornada_36) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              establecer_parametro_nomina(jornada_semanal, 36),
              m_turnos(e90, date(2026, 12, 21), 5),
              nomina_empleado(e90, date(2026, 12, 21), Nomina),
              Nomina == nomina(36, 4, 0, 360, 60, 0, 420) )).

test(salario_con_decimales) :-
    sandbox(( m_escenario([emp(e90, operaciones, 11.5, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              nomina_empleado(e90, date(2026, 12, 21), Nomina),
              Nomina == nomina(40, 0, 0, 460, 0, 0, 460) )).

test(limite_exacto_sin_extras) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              nomina_empleado(e90, date(2026, 12, 21),
                              nomina(40, 0, 0, _, 0, _, 400)) )).

test(una_hora_extra) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              establecer_parametro_nomina(jornada_semanal, 39),
              m_turnos(e90, date(2026, 12, 21), 5),
              nomina_empleado(e90, date(2026, 12, 21), Nomina),
              Nomina == nomina(39, 1, 0, 390, 15, 0, 405) )).

test(cambio_jornada_cambia_resultado) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              nomina_empleado(e90, date(2026, 12, 21), nomina(40, 0, _, _, _, _, _)),
              establecer_parametro_nomina(jornada_semanal, 36),
              nomina_empleado(e90, date(2026, 12, 21), nomina(36, 4, _, _, _, _, _)) )).

test(cambio_factor_extra) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              m_asignacion(e90, date(2026, 12, 26), noche),
              establecer_parametro_nomina(factor_extra, 2),
              nomina_empleado(e90, date(2026, 12, 21), Nomina),
              Nomina == nomina(40, 8, 8, 400, 160, 20, 580) )).

test(cambio_recargo_nocturno) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              m_asignacion(e90, date(2026, 12, 26), noche),
              establecer_parametro_nomina(recargo_nocturno, 0.5),
              nomina_empleado(e90, date(2026, 12, 21), Nomina),
              Nomina == nomina(40, 8, 8, 400, 120, 40, 560) )).

test(sin_asignaciones_cero) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              nomina_empleado(e90, date(2026, 12, 21), Nomina),
              Nomina == nomina(0, 0, 0, 0, 0, 0, 0) )).

test(empleado_inexistente,
     [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(( m_limpiar, nomina_empleado(e99, date(2026, 12, 21), _) )).

test(fecha_invalida,
     [throws(rrhh_error(fecha_invalida(date(2026, 2, 30))))]) :-
    sandbox(( m_limpiar, nomina_empleado(e01, date(2026, 2, 30), _) )).

test(semana_desde_miercoles) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              nomina_empleado(e90, date(2026, 12, 23), Nomina),
              Nomina == nomina(40, 0, 0, 400, 0, 0, 400) )).

test(turnos_pagados_cronologico) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_asignacion(e90, date(2026, 12, 22), tarde),
              m_asignacion(e90, date(2026, 12, 21), manana),
              turnos_pagados(e90, date(2026, 12, 21), Lineas),
              Lineas = [linea(date(2026, 12, 21), manana, _, _, _, _),
                        linea(date(2026, 12, 22), tarde, _, _, _, _)] )).

test(turnos_pagados_valores) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              m_asignacion(e90, date(2026, 12, 26), noche),
              turnos_pagados(e90, date(2026, 12, 21), Lineas),
              last(Lineas,
                   linea(date(2026, 12, 26), noche, 0, 8, 8, 140)) )).

test(turnos_pagados_vacio) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              turnos_pagados(e90, date(2026, 12, 21), []) )).

test(turnos_pagados_empleado_inexistente,
     [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(( m_limpiar, turnos_pagados(e99, date(2026, 12, 21), _) )).

test(nocturno_todas_las_horas) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_asignacion(e90, date(2026, 12, 21), noche),
              turnos_pagados(e90, date(2026, 12, 21),
                             [linea(date(2026, 12, 21), noche, 8, 0, 8, 100)]) )).

test(nocturno_partido_paga_ambos) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              establecer_parametro_nomina(jornada_semanal, 4),
              m_asignacion(e90, date(2026, 12, 21), noche),
              turnos_pagados(e90, date(2026, 12, 21),
                             [linea(date(2026, 12, 21), noche, 4, 4, 8, 120)]) )).

:- end_tests(metricas_nomina_empleado).

% ===============================================================
:- begin_tests(metricas_nomina_agregada).

test(semana_lista_y_total) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, operaciones, 20, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              m_turnos(e91, date(2026, 12, 21), 5),
              nomina_semana(date(2026, 12, 21), [], Resultado),
              Resultado = nomina_semana(Lista, 1200),
              Lista = [e90-nomina(40, 0, 0, 400, 0, 0, 400),
                       e91-nomina(40, 0, 0, 800, 0, 0, 800)] )).

test(semana_incluye_ceros) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              nomina_semana(date(2026, 12, 21), [], nomina_semana(Lista, 400)),
              memberchk(e91-nomina(0, 0, 0, 0, 0, 0, 0), Lista) )).

test(semana_ambito_departamento) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, administracion, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              m_turnos(e91, date(2026, 12, 21), 5),
              nomina_semana(date(2026, 12, 21), [departamento(operaciones)],
                            nomina_semana(Lista, 400)),
              findall(Emp, member(Emp-_, Lista), Emps),
              Emps == [e90] )).

test(semana_opcion_invalida,
     [throws(rrhh_error(opcion_invalida(otra)))]) :-
    sandbox(( m_limpiar,
              nomina_semana(date(2026, 12, 21), [otra], _) )).

test(mes_sin_asignaciones) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              nomina_mes(periodo(2026, 12), [],
                         nomina_mes([e90-nomina(0, 0, 0, 0, 0, 0, 0)], 0)) )).

test(mes_reparte_por_fecha_de_inicio) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 11, 30), 5),
              nomina_mes(periodo(2026, 11), [],
                         nomina_mes([e90-nomina(8, 0, 0, 80, 0, 0, 80)], 80)),
              nomina_mes(periodo(2026, 12), [],
                         nomina_mes([e90-nomina(32, 0, 0, 320, 0, 0, 320)], 320)) )).

test(mes_suma_igual_a_semana) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 11, 30), 5),
              nomina_semana(date(2026, 11, 30), [], nomina_semana(_, TotalSemana)),
              nomina_mes(periodo(2026, 11), [], nomina_mes(_, TotalNov)),
              nomina_mes(periodo(2026, 12), [], nomina_mes(_, TotalDic)),
              Suma is TotalNov + TotalDic,
              Suma =:= TotalSemana )).

test(mes_extras_decididas_por_semana) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              establecer_parametro_nomina(jornada_semanal, 8),
              m_turnos(e90, date(2026, 11, 30), 5),
              nomina_mes(periodo(2026, 11), [],
                         nomina_mes([e90-nomina(8, 0, 0, 80, 0, 0, 80)], 80)),
              nomina_mes(periodo(2026, 12), [],
                         nomina_mes([e90-nomina(0, 32, 0, 0, 480, 0, 480)], 480)) )).

test(mes_periodo_invalido,
     [throws(rrhh_error(periodo_invalido(periodo(2026, 13))))]) :-
    sandbox(( m_limpiar, nomina_mes(periodo(2026, 13), [], _) )).

test(mes_ambito_departamento) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, administracion, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              m_turnos(e91, date(2026, 12, 21), 5),
              nomina_mes(periodo(2026, 12), [departamento(operaciones)],
                         nomina_mes(Lista, 400)),
              findall(Emp, member(Emp-_, Lista), Emps),
              Emps == [e90] )).

:- end_tests(metricas_nomina_agregada).

% ===============================================================
:- begin_tests(metricas_ausentismo).

test(tasa_exacta) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_ausencia(e90, permiso, date(2026, 12, 3), date(2026, 12, 4)),
              ausentismo(date(2026, 12, 1), date(2026, 12, 10), [], Resultado),
              Resultado == ausentismo(2, 10, 20,
                                      [vacaciones-0, incapacidad-0, permiso-2]) )).

test(desglose_por_tipo) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_ausencia(e90, vacaciones, date(2026, 12, 1), date(2026, 12, 2)),
              m_ausencia(e90, incapacidad, date(2026, 12, 5), date(2026, 12, 5)),
              ausentismo(date(2026, 12, 1), date(2026, 12, 10), [], Resultado),
              Resultado == ausentismo(3, 10, 30,
                                      [vacaciones-2, incapacidad-1, permiso-0]) )).

test(ausencia_contigua_cuenta_por_dia) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_ausencia(e90, permiso, date(2026, 12, 3), date(2026, 12, 5)),
              ausentismo(date(2026, 12, 1), date(2026, 12, 10), [], Resultado),
              Resultado = ausentismo(3, 10, 30, _) )).

test(ingreso_a_mitad_de_rango) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2026, 12, 6))]),
              m_ausencia(e90, permiso, date(2026, 12, 6), date(2026, 12, 6)),
              ausentismo(date(2026, 12, 1), date(2026, 12, 10), [], Resultado),
              Resultado = ausentismo(1, 5, 20, _) )).

test(ausencia_fuera_del_rango) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_ausencia(e90, vacaciones, date(2026, 12, 20), date(2026, 12, 21)),
              ausentismo(date(2026, 12, 1), date(2026, 12, 10), [], Resultado),
              Resultado = ausentismo(0, 10, 0, _) )).

test(ausencia_antes_del_ingreso_no_cuenta) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2026, 12, 5))]),
              m_ausencia(e90, permiso, date(2026, 12, 1), date(2026, 12, 1)),
              ausentismo(date(2026, 12, 1), date(2026, 12, 10), [], Resultado),
              Resultado = ausentismo(0, 6, 0, _) )).

test(rango_de_un_dia) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_ausencia(e90, permiso, date(2026, 12, 1), date(2026, 12, 1)),
              ausentismo(date(2026, 12, 1), date(2026, 12, 1), [], Resultado),
              Resultado = ausentismo(1, 1, 100, _) )).

test(rango_invertido,
     [throws(rrhh_error(rango_invalido(date(2026, 12, 10), date(2026, 12, 1))))]) :-
    sandbox(( m_limpiar,
              ausentismo(date(2026, 12, 10), date(2026, 12, 1), [], _) )).

test(fecha_invalida,
     [throws(rrhh_error(fecha_invalida(date(2026, 2, 30))))]) :-
    sandbox(( m_limpiar,
              ausentismo(date(2026, 2, 30), date(2026, 3, 1), [], _) )).

test(ambito_departamento) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, administracion, 10, date(2020, 1, 1))]),
              m_ausencia(e90, permiso, date(2026, 12, 1), date(2026, 12, 1)),
              m_ausencia(e91, permiso, date(2026, 12, 1), date(2026, 12, 1)),
              ausentismo(date(2026, 12, 1), date(2026, 12, 10),
                         [departamento(operaciones)], Resultado),
              Resultado = ausentismo(1, 10, 10, _) )).

test(sin_ausencias) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              ausentismo(date(2026, 12, 1), date(2026, 12, 10), [], Resultado),
              Resultado = ausentismo(0, 10, 0, _) )).

test(ambito_vacio_sin_datos) :-
    sandbox(( m_escenario([]),
              ausentismo(date(2026, 12, 1), date(2026, 12, 10), [], Resultado),
              Resultado = ausentismo(0, 0, sin_datos, _) )).

test(opcion_invalida,
     [throws(rrhh_error(opcion_invalida(otra)))]) :-
    sandbox(( m_limpiar,
              ausentismo(date(2026, 12, 1), date(2026, 12, 10), [otra], _) )).

:- end_tests(metricas_ausentismo).

% ===============================================================
:- begin_tests(metricas_cobertura).

test(sin_cobertura_sin_datos) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              cobertura_semana(date(2026, 12, 21),
                               cobertura(0, 0, sin_datos, [], [])) )).

test(cobertura_parcial) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_cobertura(operaciones, manana, 1),
              m_asignacion(e90, date(2026, 12, 21), manana),
              m_asignacion(e90, date(2026, 12, 22), manana),
              m_asignacion(e90, date(2026, 12, 23), manana),
              cobertura_semana(date(2026, 12, 21),
                               cobertura(7, 3, Porcentaje, _, Incompletos)),
              m_cerca(Porcentaje, 42.857143),
              length(Incompletos, 4) )).

test(exceso_no_suma) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, operaciones, 10, date(2020, 1, 1))]),
              m_cobertura(operaciones, manana, 1),
              forall(between(0, 6, D),
                     ( sumar_dias(date(2026, 12, 21), D, F),
                       m_asignacion(e90, F, manana),
                       m_asignacion(e91, F, manana) )),
              cobertura_semana(date(2026, 12, 21),
                               cobertura(7, 7, 100, _, [])) )).

test(cobertura_completa) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_cobertura(operaciones, manana, 1),
              forall(between(0, 6, D),
                     ( sumar_dias(date(2026, 12, 21), D, F),
                       m_asignacion(e90, F, manana) )),
              cobertura_semana(date(2026, 12, 21),
                               cobertura(7, 7, 100, [depto(operaciones, 7, 7, 100)], [])) )).

test(desglose_por_departamento) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, administracion, 10, date(2020, 1, 1))]),
              m_cobertura(operaciones, manana, 1),
              m_cobertura(administracion, manana, 1),
              forall(between(0, 6, D),
                     ( sumar_dias(date(2026, 12, 21), D, F),
                       m_asignacion(e90, F, manana) )),
              cobertura_semana(date(2026, 12, 21),
                               cobertura(14, 7, 50, PorDepto, _)),
              PorDepto == [depto(administracion, 7, 0, 0),
                           depto(operaciones, 7, 7, 100)] )).

test(incompletos_son_necesidades) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_cobertura(operaciones, manana, 1),
              m_asignacion(e90, date(2026, 12, 21), manana),
              cobertura_semana(date(2026, 12, 21), cobertura(_, _, _, _, Incompletos)),
              Incompletos = [necesidad(operaciones, date(2026, 12, 22), manana, 1)|_] )).

test(varias_filas) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_cobertura(operaciones, manana, 1),
              m_cobertura(operaciones, tarde, 2),
              cobertura_semana(date(2026, 12, 21), cobertura(21, 0, 0, _, _)) )).

test(solo_cuenta_mismo_departamento) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, administracion, 10, date(2020, 1, 1))]),
              m_cobertura(operaciones, manana, 1),
              m_asignacion(e90, date(2026, 12, 21), manana),
              m_asignacion(e91, date(2026, 12, 21), manana),
              cobertura_semana(date(2026, 12, 21), cobertura(7, 1, _, _, _)) )).

test(fecha_invalida,
     [throws(rrhh_error(fecha_invalida(date(2026, 2, 30))))]) :-
    sandbox(( m_limpiar, cobertura_semana(date(2026, 2, 30), _) )).

test(determinista) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_cobertura(operaciones, manana, 1),
              cobertura_semana(date(2026, 12, 21), C1),
              cobertura_semana(date(2026, 12, 21), C2),
              C1 == C2 )).

:- end_tests(metricas_cobertura).

% ===============================================================
:- begin_tests(metricas_violaciones).

test(coincide_con_violaciones_evitadas) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_cobertura(operaciones, manana, 1),
              violaciones_evitadas_semana(date(2026, 12, 21), Conteo),
              violaciones_evitadas(date(2026, 12, 21), [], Causas),
              append(Causas, [total-Total], Conteo),
              Total >= 0 )).

test(incluye_siete_causas) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_cobertura(operaciones, manana, 1),
              violaciones_evitadas_semana(date(2026, 12, 21), Conteo),
              length(Conteo, 8),
              memberchk(ausente-_, Conteo),
              memberchk(no_disponible-_, Conteo),
              memberchk(certificacion_faltante-_, Conteo),
              memberchk(certificacion_vencida-_, Conteo),
              memberchk(descanso_insuficiente-_, Conteo),
              memberchk(limite_semanal-_, Conteo),
              memberchk(ya_asignado-_, Conteo),
              memberchk(total-_, Conteo) )).

test(total_es_la_suma) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_cobertura(operaciones, manana, 1),
              violaciones_evitadas_semana(date(2026, 12, 21), Conteo),
              append(Causas, [total-Total], Conteo),
              findall(N, member(_-N, Causas), Cantidades),
              sum_list(Cantidades, Suma),
              Suma =:= Total )).

test(sin_cobertura_todo_cero) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              violaciones_evitadas_semana(date(2026, 12, 21), Conteo),
              forall(member(_-N, Conteo), N =:= 0) )).

test(fecha_invalida,
     [throws(rrhh_error(fecha_invalida(date(2026, 2, 30))))]) :-
    sandbox(( m_limpiar, violaciones_evitadas_semana(date(2026, 2, 30), _) )).

:- end_tests(metricas_violaciones).

% ===============================================================
:- begin_tests(metricas_consolidado).

test(forma_estable) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_cobertura(operaciones, manana, 1),
              indicadores_semana(date(2026, 12, 21), Indicadores),
              Indicadores = indicadores(date(2026, 12, 21),
                                        Horas, Equidad, Nomina, Ausentismo,
                                        Cobertura, Violaciones),
              is_list(Horas),
              Equidad = equidad(_, _, _, _, _, _),
              Nomina = nomina_semana(_, _),
              Ausentismo = ausentismo(_, _, _, _),
              Cobertura = cobertura(_, _, _, _, _),
              Violaciones = [_|_] )).

test(horas_coherentes) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              m_cobertura(operaciones, manana, 1),
              indicadores_semana(date(2026, 12, 21),
                                 indicadores(_, Horas, _, _, _, _, _)),
              horas_semana(date(2026, 12, 21), [], Horas) )).

test(nomina_coherente) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              m_cobertura(operaciones, manana, 1),
              indicadores_semana(date(2026, 12, 21),
                                 indicadores(_, _, _, Nomina, _, _, _)),
              Nomina = nomina_semana(_, Total),
              Total =:= 400 )).

test(ausentismo_sobre_la_semana) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_ausencia(e90, permiso, date(2026, 12, 21), date(2026, 12, 21)),
              m_cobertura(operaciones, manana, 1),
              indicadores_semana(date(2026, 12, 21),
                                 indicadores(_, _, _, _, Ausentismo, _, _)),
              Ausentismo = ausentismo(1, 7, _, _) )).

test(opciones_respetadas) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1)),
                           emp(e91, administracion, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              m_turnos(e91, date(2026, 12, 21), 1),
              m_cobertura(operaciones, manana, 1),
              indicadores_semana(date(2026, 12, 21), [departamento(operaciones)],
                                 indicadores(_, Horas, _, _, _, _, _)),
              findall(Emp, member(horas(Emp, _), Horas), Emps),
              Emps == [e90] )).

test(opcion_invalida,
     [throws(rrhh_error(opcion_invalida(otra)))]) :-
    sandbox(( m_limpiar,
              indicadores_semana(date(2026, 12, 21), [otra], _) )).

test(fecha_invalida,
     [throws(rrhh_error(fecha_invalida(date(2026, 2, 30))))]) :-
    sandbox(( m_limpiar, indicadores_semana(date(2026, 2, 30), _) )).

test(determinista) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_cobertura(operaciones, manana, 1),
              indicadores_semana(date(2026, 12, 21), I1),
              indicadores_semana(date(2026, 12, 21), I2),
              I1 == I2 )).

:- end_tests(metricas_consolidado).

% ===============================================================
:- begin_tests(metricas_solo_lectura).

test(consultas_no_modifican_la_base) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_turnos(e90, date(2026, 12, 21), 5),
              m_ausencia(e90, permiso, date(2026, 12, 22), date(2026, 12, 22)),
              m_cobertura(operaciones, manana, 1),
              m_foto(Antes),
              horas_semana(date(2026, 12, 21), [], _),
              equidad_semana(date(2026, 12, 21), [], _),
              turnos_pagados(e90, date(2026, 12, 21), _),
              nomina_empleado(e90, date(2026, 12, 21), _),
              nomina_semana(date(2026, 12, 21), [], _),
              nomina_mes(periodo(2026, 12), [], _),
              ausentismo(date(2026, 12, 21), date(2026, 12, 27), [], _),
              cobertura_semana(date(2026, 12, 21), _),
              violaciones_evitadas_semana(date(2026, 12, 21), _),
              indicadores_semana(date(2026, 12, 21), _),
              m_foto(Despues),
              Antes == Despues )).

test(parametros_es_la_unica_escritura) :-
    sandbox(( m_escenario([emp(e90, operaciones, 10, date(2020, 1, 1))]),
              m_foto(Antes),
              establecer_parametro_nomina(jornada_semanal, 36),
              m_foto(Despues),
              Antes == Despues )).

:- end_tests(metricas_solo_lectura).

% ===============================================================
:- begin_tests(metricas_seed).

%% Aceptacion del seed: planificar la semana 2026-12-21, confirmar y comprobar
%% cobertura total, horas y nomina con un calculo independiente.
test(aceptacion_seed) :-
    sandbox((
        retractall(asignacion(_, _, _)),
        once(planificar_semana(date(2026, 12, 21), Plan, Huecos)),
        Huecos == [],
        confirmar_plan(Plan),
        cobertura_semana(date(2026, 12, 21), cobertura(42, 42, 100, _, [])),
        horas_semana(date(2026, 12, 21), [], Horas),
        m_sumar_horas(Horas, TotalHoras),
        TotalHoras =:= 336,
        nomina_semana(date(2026, 12, 21), [], nomina_semana(_, TotalNomina)),
        m_nomina_independiente(date(2026, 12, 21), TotalIndependiente),
        TotalNomina =:= TotalIndependiente
    )).

test(consolidado_seed) :-
    sandbox((
        retractall(asignacion(_, _, _)),
        planificar_semana(date(2026, 12, 21), Plan, []),
        confirmar_plan(Plan),
        indicadores_semana(date(2026, 12, 21), Indicadores),
        Indicadores = indicadores(date(2026, 12, 21), _, _, _,
                                  ausentismo(0, 84, 0, _),
                                  cobertura(42, 42, 100, _, _), _)
    )).

:- end_tests(metricas_seed).
