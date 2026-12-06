:- encoding(utf8).
%% test_desempeno.pl
%% Pruebas de evaluacion de desempeno (Fase 6; RF-01.4 y RF-04).
%% Usan fechas fijas (nunca la fecha del sistema) y el sandbox de util.pl.
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_desempeno.pl

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

% ---- Ayudantes (fuera de begin_tests: se usan dentro de sandbox) ----

%% des_limpiar: deja la base sin puntuaciones para aislar cada escenario.
des_limpiar :-
    retractall(puntuacion(_, _, _)).

%% des_empleado(+Emp, +Cargo, +Ingreso): crea/reemplaza un empleado de prueba.
des_empleado(Emp, Cargo, Ingreso) :-
    retractall(empleado(Emp, _, _, _, _, _)),
    assertz(empleado(Emp, 'Empleado Prueba', Cargo, operaciones, 10.0, Ingreso)).

%% des_serie(+Emp, +Valores): puntuaciones de enero de 2026 en adelante.
des_serie(Emp, Valores) :-
    retractall(puntuacion(Emp, _, _)),
    des_serie_(Valores, 1, Emp).

des_serie_([], _, _).
des_serie_([Valor|Valores], Mes, Emp) :-
    assertz(puntuacion(Emp, periodo(2026, Mes), Valor)),
    Mes1 is Mes + 1,
    des_serie_(Valores, Mes1, Emp).

%% des_parametros(-Lista): foto ordenada de los parametros actuales.
des_parametros(Lista) :-
    findall(N-V, parametro_desempeno(N, V), L),
    sort(L, Lista).

% ===============================================================
:- begin_tests(desempeno_crud).

test(puntuaciones_de_ordenadas_por_periodo) :-
    sandbox(( des_limpiar,
              registrar_puntuacion(e12, periodo(2026, 11), 90),
              registrar_puntuacion(e12, periodo(2025, 12), 80),
              registrar_puntuacion(e12, periodo(2026,  9), 70),
              registrar_puntuacion(e12, periodo(2026, 10), 85),
              puntuaciones_de(e12, Lista),
              Lista == [ periodo(2025, 12)-80,
                         periodo(2026,  9)-70,
                         periodo(2026, 10)-85,
                         periodo(2026, 11)-90 ] )).

test(alta_duplicada) :-
    sandbox(( des_limpiar,
              registrar_puntuacion(e12, periodo(2026, 11), 90),
              catch(registrar_puntuacion(e12, periodo(2026, 11), 95),
                    rrhh_error(puntuacion_duplicada(e12, periodo(2026, 11))),
                    true) )).

test(modificar_puntuacion) :-
    sandbox(( des_limpiar,
              registrar_puntuacion(e12, periodo(2026, 11), 90),
              modificar_puntuacion(e12, periodo(2026, 11), 95),
              puntuacion(e12, periodo(2026, 11), 95) )).

test(modificar_inexistente, [throws(rrhh_error(puntuacion_inexistente(e12, periodo(2026, 1))))]) :-
    sandbox(( des_limpiar,
              modificar_puntuacion(e12, periodo(2026, 1), 90) )).

test(eliminar_puntuacion) :-
    sandbox(( des_limpiar,
              registrar_puntuacion(e12, periodo(2026, 11), 90),
              eliminar_puntuacion(e12, periodo(2026, 11)),
              \+ puntuacion(e12, _, _) )).

test(eliminar_inexistente, [throws(rrhh_error(puntuacion_inexistente(e12, periodo(2026, 1))))]) :-
    sandbox(( des_limpiar,
              eliminar_puntuacion(e12, periodo(2026, 1)) )).

test(empleado_inexistente, [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(registrar_puntuacion(e99, periodo(2026, 1), 90)).

test(periodo_mes_13, [throws(rrhh_error(periodo_invalido(periodo(2026, 13))))]) :-
    sandbox(registrar_puntuacion(e12, periodo(2026, 13), 90)).

test(periodo_mes_0, [throws(rrhh_error(periodo_invalido(periodo(2026, 0))))]) :-
    sandbox(registrar_puntuacion(e12, periodo(2026, 0), 90)).

test(periodo_anio_antiguo, [throws(rrhh_error(periodo_invalido(periodo(1899, 12))))]) :-
    sandbox(registrar_puntuacion(e12, periodo(1899, 12), 90)).

test(periodo_mes_no_entero, [throws(rrhh_error(periodo_invalido(periodo(2026, a))))]) :-
    sandbox(registrar_puntuacion(e12, periodo(2026, a), 90)).

test(periodo_aridad_incorrecta, [throws(rrhh_error(periodo_invalido(periodo(2026))))]) :-
    sandbox(registrar_puntuacion(e12, periodo(2026), 90)).

test(periodo_atomo, [throws(rrhh_error(periodo_invalido(noviembre)))]) :-
    sandbox(registrar_puntuacion(e12, noviembre, 90)).

test(valor_negativo, [throws(rrhh_error(valor_invalido(-0.1)))]) :-
    sandbox(registrar_puntuacion(e12, periodo(2026, 1), -0.1)).

test(valor_mayor_que_100, [throws(rrhh_error(valor_invalido(100.1)))]) :-
    sandbox(registrar_puntuacion(e12, periodo(2026, 1), 100.1)).

test(valor_no_numerico, [throws(rrhh_error(valor_invalido(abc)))]) :-
    sandbox(registrar_puntuacion(e12, periodo(2026, 1), abc)).

test(valor_texto, [throws(rrhh_error(valor_invalido("80")))]) :-
    sandbox(registrar_puntuacion(e12, periodo(2026, 1), "80")).

test(valores_limite_aceptados) :-
    sandbox(( des_limpiar,
              registrar_puntuacion(e12, periodo(2026, 1), 0),
              registrar_puntuacion(e12, periodo(2026, 2), 100),
              registrar_puntuacion(e12, periodo(2026, 3), 84.5),
              puntuaciones_de(e12, [periodo(2026, 1)-0,
                                    periodo(2026, 2)-100,
                                    periodo(2026, 3)-84.5]) )).

test(error_no_modifica_la_base) :-
    sandbox(( des_limpiar,
              findall(P-V, puntuacion(_, P, V), Antes),
              catch(registrar_puntuacion(e12, periodo(2026, 13), 90), _, true),
              catch(registrar_puntuacion(e12, periodo(2026, 1), 101), _, true),
              findall(P-V, puntuacion(_, P, V), Despues),
              Antes == Despues )).

test(ultimas_puntuaciones_ordenadas_y_limitadas) :-
    sandbox(( des_limpiar,
              registrar_puntuacion(e12, periodo(2026, 1), 10),
              registrar_puntuacion(e12, periodo(2026, 2), 20),
              registrar_puntuacion(e12, periodo(2026, 3), 30),
              ultimas_puntuaciones(e12, 2, Lista),
              Lista == [periodo(2026, 2)-20, periodo(2026, 3)-30] )).

test(ultimas_puntuaciones_n_invalido, [throws(rrhh_error(n_invalido(0)))]) :-
    sandbox(ultimas_puntuaciones(e12, 0, _)).

:- end_tests(desempeno_crud).

% ===============================================================
:- begin_tests(desempeno_parametros).

test(parametros_por_defecto) :-
    des_parametros([ antiguedad_ascenso-12,
                     periodos_minimos-2,
                     umbral_alto-85,
                     umbral_riesgo-60,
                     umbral_tendencia-2,
                     ventana-3 ]).

test(cambio_valido_altera_el_resultado) :-
    sandbox(( des_limpiar, des_serie(e12, [80, 90, 100]),
              promedio_ventana(e12, 90),
              establecer_parametro(ventana, 2),
              promedio_ventana(e12, 95) )).

test(parametro_desconocido, [throws(rrhh_error(parametro_desconocido(inexistente)))]) :-
    sandbox(establecer_parametro(inexistente, 3)).

test(parametro_tipo_erroneo, [throws(rrhh_error(parametro_invalido(ventana, tres)))]) :-
    sandbox(establecer_parametro(ventana, tres)).

test(parametro_tipo_flotante, [throws(rrhh_error(parametro_invalido(ventana, 2.5)))]) :-
    sandbox(establecer_parametro(ventana, 2.5)).

test(umbrales_incoherentes, [throws(rrhh_error(parametros_incoherentes(umbrales(85, 85))))]) :-
    sandbox(establecer_parametro(umbral_riesgo, 85)).

test(umbral_alto_fuera_de_rango, [throws(rrhh_error(parametros_incoherentes(umbrales(60, 101))))]) :-
    sandbox(establecer_parametro(umbral_alto, 101)).

test(periodos_minimos_mayor_que_ventana, [throws(rrhh_error(parametros_incoherentes(periodos_minimos(4, 3))))]) :-
    sandbox(establecer_parametro(periodos_minimos, 4)).

test(ventana_menor_que_dos, [throws(rrhh_error(parametros_incoherentes(periodos_minimos(2, 1))))]) :-
    sandbox(establecer_parametro(ventana, 1)).

test(umbral_tendencia_no_positivo, [throws(rrhh_error(parametros_incoherentes(umbral_tendencia(0))))]) :-
    sandbox(establecer_parametro(umbral_tendencia, 0)).

test(antiguedad_negativa, [throws(rrhh_error(parametros_incoherentes(antiguedad_ascenso(-1))))]) :-
    sandbox(establecer_parametro(antiguedad_ascenso, -1)).

test(umbral_decimal_aceptado) :-
    sandbox(( establecer_parametro(umbral_alto, 84.5),
              parametro(umbral_alto, 84.5),
              des_limpiar, des_serie(e12, [84, 84, 84]),
              clasificacion_base(e12, desempeno_estable) )).

test(cambio_valido_que_deja_conjunto_incoherente_no_modifica) :-
    sandbox(( establecer_parametro(ventana, 2),
              des_parametros(Antes),
              catch(establecer_parametro(periodos_minimos, 3), _, true),
              des_parametros(Despues),
              Antes == Despues,
              parametro(ventana, 2),
              parametro(periodos_minimos, 2) )).

:- end_tests(desempeno_parametros).

% ===============================================================
:- begin_tests(desempeno_inferencia).

test(promedio_85_exacto_es_alto) :-
    sandbox(( des_limpiar, des_serie(e12, [85, 85, 85]),
              promedio_ventana(e12, 85),
              clasificacion_base(e12, alto_desempeno) )).

test(promedio_84_99_es_estable) :-
    sandbox(( des_limpiar, des_serie(e12, [84.99, 84.99, 84.99]),
              clasificacion_base(e12, desempeno_estable) )).

test(promedio_60_exacto_es_estable) :-
    sandbox(( des_limpiar, des_serie(e12, [60, 60, 60]),
              clasificacion_base(e12, desempeno_estable) )).

test(promedio_59_99_es_riesgo) :-
    sandbox(( des_limpiar, des_serie(e12, [59.99, 59.99, 59.99]),
              clasificacion_base(e12, en_riesgo) )).

test(promedio_con_decimales_85_5) :-
    sandbox(( des_limpiar, des_serie(e12, [85.5, 85.5, 84.5]),
              clasificacion_base(e12, alto_desempeno) )).

test(promedio_con_decimales_84_5) :-
    sandbox(( des_limpiar, des_serie(e12, [84.5, 84.5, 85.5]),
              clasificacion_base(e12, desempeno_estable) )).

test(ventana_ignora_puntuaciones_antiguas) :-
    sandbox(( des_limpiar, des_serie(e12, [0, 100, 80, 80, 80]),
              promedio_ventana(e12, 80),
              clasificacion_base(e12, desempeno_estable) )).

test(exactamente_periodos_minimos_evalua) :-
    sandbox(( des_limpiar, des_serie(e12, [80, 90]),
              promedio_ventana(e12, 85),
              clasificacion_base(e12, alto_desempeno) )).

test(una_puntuacion_menos_que_minimos_falla) :-
    sandbox(( des_limpiar, des_serie(e12, [90]),
              \+ promedio_ventana(e12, _),
              \+ clasificacion_base(e12, _) )).

test(sin_puntuaciones_falla) :-
    sandbox(( des_limpiar,
              \+ promedio_ventana(e12, _),
              \+ pendiente_ventana(e12, _),
              \+ tendencia(e12, _) )).

test(ventana_configurada_a_dos) :-
    sandbox(( des_limpiar, des_serie(e12, [0, 100, 100]),
              establecer_parametro(ventana, 2),
              promedio_ventana(e12, 100) )).

test(ventana_configurada_a_cinco) :-
    sandbox(( des_limpiar, des_serie(e12, [80, 82, 84, 86, 88]),
              establecer_parametro(ventana, 5),
              promedio_ventana(e12, 84) )).

test(pendiente_exactamente_2_sube) :-
    sandbox(( des_limpiar, des_serie(e12, [80, 82, 84]),
              pendiente_ventana(e12, 2),
              tendencia(e12, sube) )).

test(pendiente_1_99_es_estable) :-
    sandbox(( des_limpiar, des_serie(e12, [80, 81.99, 83.98]),
              tendencia(e12, estable) )).

test(pendiente_exactamente_menos_2_baja) :-
    sandbox(( des_limpiar, des_serie(e12, [84, 82, 80]),
              pendiente_ventana(e12, -2),
              tendencia(e12, baja) )).

test(pendiente_menos_1_99_es_estable) :-
    sandbox(( des_limpiar, des_serie(e12, [84, 82.01, 80.02]),
              tendencia(e12, estable) )).

test(serie_constante_estable) :-
    sandbox(( des_limpiar, des_serie(e12, [75, 75, 75]),
              tendencia(e12, estable) )).

test(serie_zigzag_estable) :-
    sandbox(( des_limpiar, des_serie(e12, [80, 82, 80]),
              tendencia(e12, estable) )).

test(pendiente_con_dos_puntos) :-
    sandbox(( des_limpiar, des_serie(e12, [80, 82]),
              pendiente_ventana(e12, 2),
              tendencia(e12, sube) )).

test(tendencia_explicita_con_tres) :-
    sandbox(( des_limpiar, des_serie(e12, [80, 82, 84]),
              tendencia(e12, 3, sube) )).

test(tendencia_explicita_sin_suficientes_datos_falla) :-
    sandbox(( des_limpiar, des_serie(e12, [80, 82]),
              \+ tendencia(e12, 3, _) )).

test(tendencia_explicita_n_uno_invalido, [throws(rrhh_error(n_invalido(1)))]) :-
    sandbox(tendencia(e12, 1, _)).

test(umbral_de_tendencia_configurable) :-
    sandbox(( des_limpiar, des_serie(e12, [80, 82, 84]),
              tendencia(e12, sube),
              establecer_parametro(umbral_tendencia, 3),
              tendencia(e12, estable) )).

test(consultas_no_modifican_la_base) :-
    sandbox(( des_limpiar, des_serie(e12, [80, 90, 100]),
              findall(P-V, puntuacion(_, P, V), Antes),
              promedio_ventana(e12, _), pendiente_ventana(e12, _),
              tendencia(e12, _), clasificacion_base(e12, _),
              recomendaciones(e12, date(2026, 12, 1), _),
              findall(P-V, puntuacion(_, P, V), Despues),
              Antes == Despues )).

:- end_tests(desempeno_inferencia).

% ===============================================================
:- begin_tests(desempeno_clasificacion).

test(candidato_cumple_todo) :-
    sandbox(( des_limpiar, des_empleado(e90, operario, date(2025, 12, 1)),
              des_serie(e90, [86, 88, 90]),
              candidato_a_ascenso(e90, date(2026, 12, 1)),
              clasificacion(e90, date(2026, 12, 1),
                            [alto_desempeno, candidato_a_ascenso]) )).

test(candidato_falla_si_clase_no_es_alta) :-
    sandbox(( des_limpiar, des_empleado(e90, operario, date(2025, 12, 1)),
              des_serie(e90, [70, 70, 70]),
              \+ candidato_a_ascenso(e90, date(2026, 12, 1)) )).

test(candidato_falla_si_tendencia_baja) :-
    sandbox(( des_limpiar, des_empleado(e90, operario, date(2025, 12, 1)),
              des_serie(e90, [90, 86, 82]),
              clasificacion_base(e90, alto_desempeno),
              tendencia(e90, baja),
              \+ candidato_a_ascenso(e90, date(2026, 12, 1)) )).

test(candidato_falla_si_ventana_incompleta) :-
    sandbox(( des_limpiar, des_empleado(e90, operario, date(2025, 12, 1)),
              des_serie(e90, [88, 90]),
              \+ candidato_a_ascenso(e90, date(2026, 12, 1)) )).

test(candidato_falla_con_11_meses_de_antiguedad) :-
    sandbox(( des_limpiar, des_empleado(e90, operario, date(2026, 1, 1)),
              des_serie(e90, [86, 88, 90]),
              meses_entre(date(2026, 1, 1), date(2026, 12, 1), 11),
              \+ candidato_a_ascenso(e90, date(2026, 12, 1)) )).

test(candidato_antiguedad_exacta_en_el_limite) :-
    sandbox(( des_limpiar, des_empleado(e90, operario, date(2025, 12, 1)),
              des_serie(e90, [86, 88, 89]),
              candidato_a_ascenso(e90, date(2026, 12, 1)) )).

test(candidato_falla_con_cargo_maximo) :-
    sandbox(( des_limpiar, des_empleado(e90, gerente, date(2025, 12, 1)),
              des_serie(e90, [86, 88, 90]),
              \+ candidato_a_ascenso(e90, date(2026, 12, 1)) )).

test(candidato_cargo_superior_nuevo_habilita) :-
    sandbox(( des_limpiar, des_empleado(e90, gerente, date(2025, 12, 1)),
              des_serie(e90, [86, 88, 90]),
              \+ candidato_a_ascenso(e90, date(2026, 12, 1)),
              assertz(cargo(direccion, 45, 12, 5)),
              candidato_a_ascenso(e90, date(2026, 12, 1)) )).

test(candidato_acepta_tendencia_estable) :-
    sandbox(( des_limpiar, des_empleado(e90, operario, date(2025, 12, 1)),
              des_serie(e90, [90, 90, 90]),
              tendencia(e90, estable),
              candidato_a_ascenso(e90, date(2026, 12, 1)) )).

test(clasificacion_sin_datos) :-
    sandbox(( des_limpiar,
              clasificacion(e12, date(2026, 12, 1), [sin_datos]) )).

test(empleados_con_clase_ordenados) :-
    sandbox(( des_limpiar,
              des_empleado(e90, operario, date(2025, 12, 1)),
              des_empleado(e91, operario, date(2025, 12, 1)),
              des_empleado(e92, operario, date(2025, 12, 1)),
              des_serie(e90, [90, 90, 90]),
              des_serie(e91, [50, 50, 50]),
              des_serie(e92, [90, 90, 90]),
              empleados_con_clase(alto_desempeno, date(2026, 12, 1), [e90, e92]),
              empleados_con_clase(en_riesgo, date(2026, 12, 1), [e91]) )).

test(empleados_con_clase_vacio) :-
    sandbox(( des_limpiar,
              empleados_con_clase(en_riesgo, date(2026, 12, 1), []) )).

test(empleados_con_clase_sin_datos_incluye_no_evaluados) :-
    sandbox(( des_limpiar, des_serie(e01, [90, 90, 90]),
              empleados_con_clase(sin_datos, date(2026, 12, 1), Emps),
              memberchk(e12, Emps),
              \+ memberchk(e01, Emps) )).

:- end_tests(desempeno_clasificacion).

% ===============================================================
:- begin_tests(desempeno_recomendaciones).

test(riesgo_con_tendencia_baja_incluye_plan) :-
    sandbox(( des_limpiar, des_serie(e12, [60, 55, 50]),
              recomendaciones(e12, date(2026, 12, 1),
                  [ capacitacion(desempeno_bajo),
                    capacitacion(tendencia_negativa),
                    plan_de_mejora(desempeno_bajo) ]) )).

test(riesgo_con_tendencia_sube_no_incluye_plan) :-
    sandbox(( des_limpiar, des_serie(e12, [50, 55, 60]),
              recomendaciones(e12, date(2026, 12, 1),
                  [ capacitacion(desempeno_bajo) ]) )).

test(alto_con_tendencia_baja_no_incluye_bonificacion) :-
    sandbox(( des_limpiar, des_serie(e12, [92, 88, 84]),
              recomendaciones(e12, date(2026, 12, 1),
                  [ capacitacion(tendencia_negativa) ]) )).

test(alto_estable_incluye_bonificacion) :-
    %% e01 es gerente (cargo maximo), asi que no es candidato a ascenso.
    sandbox(( des_limpiar, des_serie(e01, [90, 90, 90]),
              recomendaciones(e01, date(2026, 12, 1),
                  [ bonificacion(alto_desempeno) ]) )).

test(orden_de_recomendaciones_y_sin_duplicados) :-
    sandbox(( des_limpiar, des_empleado(e90, operario, date(2025, 12, 1)),
              des_serie(e90, [90, 90, 90]),
              recomendaciones(e90, date(2026, 12, 1),
                  [ ascenso(candidato), bonificacion(alto_desempeno) ]) )).

test(certificacion_vencida_independiente_del_desempeno) :-
    sandbox(( des_limpiar, des_empleado(e90, operario, date(2025, 12, 1)),
              agregar_certificacion(e90, 'Cert vencida', date(2026, 1, 1)),
              clasificacion(e90, date(2026, 12, 1), [sin_datos]),
              recomendaciones(e90, date(2026, 12, 1),
                  [ capacitacion(certificacion_vencida('Cert vencida')) ]) )).

test(certificacion_por_vencer_limite_30_dias) :-
    sandbox(( des_limpiar, des_empleado(e90, operario, date(2025, 12, 1)),
              agregar_certificacion(e90, 'Justo 30', date(2026, 12, 31)),
              agregar_certificacion(e90, '31 dias', date(2027, 1, 1)),
              recomendaciones(e90, date(2026, 12, 1),
                  [ capacitacion(certificacion_por_vencer('Justo 30')) ]) )).

test(recomendacion_una_solucion_por_certificado) :-
    sandbox(( des_limpiar, des_empleado(e90, operario, date(2025, 12, 1)),
              agregar_certificacion(e90, 'A vencida', date(2026, 1, 1)),
              agregar_certificacion(e90, 'B vencida', date(2026, 2, 1)),
              findall(R, recomendacion(e90, date(2026, 12, 1), R), Rs),
              Rs == [ capacitacion(certificacion_vencida('A vencida')),
                      capacitacion(certificacion_vencida('B vencida')) ] )).

test(evaluacion_sin_datos_conserva_certificaciones) :-
    sandbox(( des_limpiar, des_empleado(e90, operario, date(2025, 12, 1)),
              agregar_certificacion(e90, 'Vencida', date(2026, 1, 1)),
              evaluacion(e90, date(2026, 12, 1),
                  evaluacion(e90, [sin_datos], sin_datos, sin_datos,
                             [capacitacion(certificacion_vencida('Vencida'))])) )).

test(coherencia_clasificacion_evaluacion_recomendaciones) :-
    sandbox(( des_limpiar, des_empleado(e90, operario, date(2025, 12, 1)),
              des_serie(e90, [86, 88, 90]),
              Fecha = date(2026, 12, 1),
              clasificacion(e90, Fecha, Clases),
              tendencia(e90, Tendencia),
              promedio_ventana(e90, Promedio),
              recomendaciones(e90, Fecha, Recomendaciones),
              evaluacion(e90, Fecha,
                  evaluacion(e90, Clases, Tendencia, Promedio, Recomendaciones)) )).

:- end_tests(desempeno_recomendaciones).

% ===============================================================
:- begin_tests(desempeno_seed).

%% Aceptacion (seccion 6 del plan): toda la tabla esperada del seed con los
%% parametros por defecto y Fecha = date(2026,12,1).
test(tabla_del_seed) :-
    Fecha = date(2026, 12, 1),
    Esperados = [
        e01-[alto_desempeno]-estable-(271/3)-[bonificacion(alto_desempeno)],
        e02-[alto_desempeno, candidato_a_ascenso]-sube-88-[
            capacitacion(certificacion_por_vencer('Manejo de montacargas')),
            ascenso(candidato), bonificacion(alto_desempeno)],
        e03-[desempeno_estable]-baja-72-[
            capacitacion(tendencia_negativa),
            capacitacion(certificacion_vencida('Trabajo en alturas'))],
        e04-[alto_desempeno, candidato_a_ascenso]-estable-85-[
            ascenso(candidato), bonificacion(alto_desempeno)],
        e05-[desempeno_estable]-estable-71-[
            capacitacion(certificacion_por_vencer('Soldadura certificada'))],
        e06-[en_riesgo]-baja-55-[
            capacitacion(desempeno_bajo),
            capacitacion(tendencia_negativa),
            plan_de_mejora(desempeno_bajo)],
        e07-[en_riesgo]-sube-56-[
            capacitacion(desempeno_bajo),
            capacitacion(certificacion_por_vencer('Manejo de montacargas'))],
        e08-[alto_desempeno]-baja-88-[
            capacitacion(tendencia_negativa)],
        e09-[desempeno_estable]-sube-72-[],
        e10-[desempeno_estable]-estable-60-[],
        e11-[sin_datos]-sin_datos-sin_datos-[
            capacitacion(certificacion_vencida('Vigilancia y seguridad'))],
        e12-[alto_desempeno]-sube-90-[bonificacion(alto_desempeno)]
    ],
    forall(member(Emp-Clases-Tendencia-PromedioEsperado-Esperadas, Esperados),
           ( evaluacion(Emp, Fecha,
                        evaluacion(Emp, Clases, Tendencia, Promedio, Recs)),
             Recs == Esperadas,
             (   PromedioEsperado == sin_datos
             ->  Promedio == sin_datos
             ;   Promedio =:= PromedioEsperado
             ) )).

test(seed_candidatos) :-
    Fecha = date(2026, 12, 1),
    findall(E, ( empleado(E, _, _, _, _, _),
                 candidato_a_ascenso(E, Fecha) ), Candidatos),
    msort(Candidatos, Ordenados),
    Ordenados == [e02, e04],
    \+ candidato_a_ascenso(e01, Fecha),
    \+ candidato_a_ascenso(e08, Fecha),
    \+ candidato_a_ascenso(e12, Fecha).

:- end_tests(desempeno_seed).
