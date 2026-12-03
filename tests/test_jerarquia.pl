:- encoding(utf8).
%% test_jerarquia.pl
%% Pruebas de la jerarquía organizacional y de las reglas de aprobación
%% (Fase 2, RF-03.4). Las pruebas que modifican la base usan sandbox/1.
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_jerarquia.pl

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

% ===============================================================
:- begin_tests(jerarquia_superior).

test(superior_directo) :-
    once(superior(e02, e07)).

test(superior_indirecto_dos_niveles) :-
    once(superior(e01, e05)).

test(hermanos_no_son_superiores) :-
    \+ superior(e07, e08),
    \+ superior(e08, e07).

test(nadie_es_superior_de_si_mismo) :-
    forall(empleado(Id, _, _, _, _, _), \+ superior(Id, Id)).

test(gerente_es_superior_de_todos) :-
    forall(( empleado(Id, _, _, _, _, _), Id \== e01 ), superior(e01, Id)).

test(subordinados_directos_raiz) :-
    subordinados_directos(e01, Ids),
    Ids == [e02, e03, e04, e12].

test(subordinados_directos_supervisor) :-
    subordinados_directos(e02, [e07, e08, e09, e10]).

test(subordinados_todos_raiz) :-
    subordinados(e01, Ids),
    Ids == [e02, e03, e04, e05, e06, e07, e08, e09, e10, e11, e12].

test(subordinados_todos_mantenimiento) :-
    subordinados(e03, [e05, e06]).

test(cadena_de_mando_tecnico) :-
    cadena_de_mando(e05, [e03, e01]).

test(cadena_de_mando_raiz_vacia) :-
    cadena_de_mando(e01, []).

test(cadena_de_mando_auxiliar) :-
    cadena_de_mando(e12, [e01]).

test(profundidad_raiz) :- profundidad(e01, 0).
test(profundidad_nivel_1) :- profundidad(e03, 1).
test(profundidad_nivel_2) :- profundidad(e05, 2).
test(profundidad_operario) :- profundidad(e07, 2).
test(profundidad_seguridad) :- profundidad(e11, 2).

test(ancestro_comun_hermanos) :-
    ancestro_comun(e05, e06, e03).

test(ancestro_comun_ramas) :-
    ancestro_comun(e05, e07, e01).

test(ancestro_comun_con_jefe) :-
    ancestro_comun(e05, e03, e01).

test(ancestro_comun_sin_raiz_comun) :-
    sandbox(( agregar_empleado(e99, 'Sin Jefe', operario, operaciones, 10.0, date(2025, 1, 1)),
              \+ ancestro_comun(e99, e07, _) )).

% ---- Terminación con datos cíclicos ---------------------------
% Se inserta a mano un ciclo e01 -> e07 (e07 -> e02 -> e01). Los predicados
% deben terminar y no devolver a e01 como subordinado de sí mismo. El limite de
% tiempo se aplica con call_with_time_limit/2 (y no con la opcion timeout/1 de
% plunit, que no existe en SWI-Prolog 9.0.x y hacia que estas pruebas no se
% cargaran).

test(superior_termina_con_ciclo) :-
    sandbox(( assertz(jefe_de(e01, e07)),
              call_with_time_limit(5, findall(S-E, superior(S, E), _)) )).

test(subordinados_termina_con_ciclo) :-
    sandbox(( assertz(jefe_de(e01, e07)),
              call_with_time_limit(5, subordinados(e01, Ids)),
              \+ memberchk(e01, Ids),
              sort(Ids, Ordenados),
              Ids == Ordenados )).

test(cadena_termina_con_ciclo) :-
    sandbox(( assertz(jefe_de(e01, e07)),
              call_with_time_limit(5, cadena_de_mando(e05, Cadena)),
              length(Cadena, N),
              N >= 2 )).

:- end_tests(jerarquia_superior).

% ===============================================================
:- begin_tests(jerarquia_aprobacion).

test(vacaciones_jefe_directo) :-
    once(puede_aprobar(e02, e07, vacaciones)).

test(vacaciones_superior_indirecto) :-
    once(puede_aprobar(e01, e07, vacaciones)).

test(vacaciones_superior_indirecto_auxiliar) :-
    once(puede_aprobar(e01, e12, vacaciones)).

test(permiso_solo_jefe_directo) :-
    puede_aprobar(e02, e07, permiso),
    \+ puede_aprobar(e01, e07, permiso).

test(hora_extra_solo_jefe_directo) :-
    puede_aprobar(e02, e07, hora_extra),
    \+ puede_aprobar(e01, e07, hora_extra).

test(nadie_aprueba_su_propia_solicitud) :-
    \+ puede_aprobar(e01, e01, vacaciones),
    \+ puede_aprobar(e07, e07, permiso).

test(tipo_desconocido_no_aprueba) :-
    \+ puede_aprobar(e01, e07, licencia).

test(nivel_insuficiente_no_aprueba) :-
    sandbox(( assertz(jefe_de(e07, e05)),
              \+ puede_aprobar(e05, e07, vacaciones),
              \+ puede_aprobar(e05, e07, hora_extra),
              puede_aprobar(e05, e07, permiso) )).

test(quien_puede_aprobar_vacaciones) :-
    quien_puede_aprobar(e07, vacaciones, Ids),
    Ids == [e02, e01].

test(quien_puede_aprobar_permiso) :-
    quien_puede_aprobar(e07, permiso, Ids),
    Ids == [e02].

test(quien_puede_aprobar_hora_extra) :-
    quien_puede_aprobar(e07, hora_extra, Ids),
    Ids == [e02].

test(quien_puede_aprobar_tipo_desconocido_vacio) :-
    quien_puede_aprobar(e07, licencia, Ids),
    Ids == [].

test(quien_puede_aprobar_tecnico) :-
    quien_puede_aprobar(e05, vacaciones, Ids),
    Ids == [e03, e01].

test(escalamiento_vacaciones) :-
    aprobador_de_escalamiento(e07, vacaciones, e02).

test(escalamiento_tecnico) :-
    aprobador_de_escalamiento(e05, vacaciones, e03).

test(escalamiento_sin_jefe_falla) :-
    \+ aprobador_de_escalamiento(e01, vacaciones, _).

test(motivo_mismo_empleado) :-
    motivo_no_aprobacion(e07, e07, vacaciones, es_el_mismo).

test(motivo_tipo_desconocido) :-
    motivo_no_aprobacion(e02, e07, licencia, tipo_desconocido(licencia)).

test(motivo_no_es_superior) :-
    motivo_no_aprobacion(e07, e08, vacaciones, no_es_superior).

test(motivo_no_es_jefe_directo) :-
    motivo_no_aprobacion(e01, e07, permiso, no_es_jefe_directo).

test(motivo_nivel_insuficiente) :-
    sandbox(( assertz(jefe_de(e07, e05)),
              motivo_no_aprobacion(e05, e07, vacaciones,
                                   nivel_insuficiente(2, 3)) )).

test(motivo_no_existe_si_puede_aprobar) :-
    \+ motivo_no_aprobacion(e02, e07, vacaciones, _).

:- end_tests(jerarquia_aprobacion).

% ===============================================================
:- begin_tests(jerarquia_crud).

test(asignar_jefe_reemplaza) :-
    sandbox(( asignar_jefe(e07, e03),
              jefe_de(e07, e03),
              \+ jefe_de(e07, e02) )).

test(asignar_jefe_ciclo, [throws(rrhh_error(ciclo_jerarquia(e02, e07)))]) :-
    sandbox(asignar_jefe(e02, e07)).

test(asignar_jefe_mismo_empleado, [throws(rrhh_error(mismo_empleado(e07)))]) :-
    sandbox(asignar_jefe(e07, e07)).

test(asignar_jefe_nivel_invalido, [throws(rrhh_error(nivel_jefe_insuficiente(e05, e07)))]) :-
    sandbox(asignar_jefe(e05, e07)).

test(asignar_jefe_empleado_inexistente, [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(asignar_jefe(e99, e01)).

test(quitar_jefe) :-
    sandbox(( quitar_jefe(e07), \+ jefe_de(e07, _) )).

test(quitar_jefe_raiz_es_idempotente) :-
    sandbox(quitar_jefe(e01)).

test(eliminar_empleado_con_subordinados,
     [throws(rrhh_error(tiene_subordinados(e05, 1)))]) :-
    sandbox(( asignar_jefe(e07, e05),
              eliminar_empleado(e05) )).

test(eliminar_empleado_limpia_jefe_de) :-
    sandbox(( eliminar_empleado(e12),
              \+ empleado(e12, _, _, _, _, _),
              \+ jefe_de(e12, _) )).

test(modificar_cargo_rompe_nivel_con_jefe,
     [throws(rrhh_error(nivel_incompatible(e07, supervisor)))]) :-
    sandbox(modificar_empleado(e07, cargo, supervisor)).

test(modificar_cargo_rompe_nivel_con_subordinados,
     [throws(rrhh_error(nivel_incompatible(e02, operario)))]) :-
    sandbox(modificar_empleado(e02, cargo, operario)).

test(modificar_cargo_valido) :-
    sandbox(( modificar_empleado(e07, cargo, tecnico),
              empleado(e07, _, tecnico, _, _, _) )).

test(modificar_cargo_nivel_rompe_invariante,
     [throws(rrhh_error(nivel_incompatible(supervisor, 1)))]) :-
    sandbox(modificar_cargo(supervisor, nivel, 1)).

test(modificar_cargo_nivel_valido) :-
    sandbox(( modificar_cargo(operario, nivel, 2),
              cargo(operario, _, _, 2) )).

test(agregar_depto_nuevo_traslada_jefe) :-
    sandbox(( agregar_depto(logistica, e07),
              depto(logistica, e07),
              empleado(e07, _, _, logistica, _, _) )).

test(agregar_depto_duplicado, [throws(rrhh_error(depto_duplicado(operaciones)))]) :-
    sandbox(agregar_depto(operaciones, e07)).

test(agregar_depto_jefe_inexistente, [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(agregar_depto(logistica, e99)).

test(agregar_depto_jefe_ya_es_jefe,
     [throws(rrhh_error(jefe_de_departamento(e02, operaciones)))]) :-
    sandbox(agregar_depto(logistica, e02)).

test(eliminar_depto_con_empleados,
     [throws(rrhh_error(depto_en_uso(operaciones, 5)))]) :-
    sandbox(eliminar_depto(operaciones)).

test(eliminar_depto_inexistente, [throws(rrhh_error(depto_inexistente(marte)))]) :-
    sandbox(eliminar_depto(marte)).

test(eliminar_depto_solo_jefe) :-
    sandbox(( agregar_depto(logistica, e07),
              eliminar_depto(logistica),
              \+ depto(logistica, _),
              \+ empleado(e07, _, _, _, _, _),
              \+ jefe_de(e07, _) )).

test(eliminar_depto_jefe_con_subordinados,
     [throws(rrhh_error(tiene_subordinados(e05, 1)))]) :-
    sandbox(( asignar_jefe(e07, e05),
              agregar_depto(logistica, e05),
              eliminar_depto(logistica) )).

test(asignar_jefe_depto_ok) :-
    sandbox(( asignar_jefe_depto(operaciones, e07),
              depto(operaciones, e07) )).

test(asignar_jefe_depto_no_pertenece,
     [throws(rrhh_error(empleado_no_pertenece_a_depto(e05, operaciones)))]) :-
    sandbox(asignar_jefe_depto(operaciones, e05)).

test(asignar_jefe_depto_inexistente,
     [throws(rrhh_error(depto_inexistente(marte)))]) :-
    sandbox(asignar_jefe_depto(marte, e07)).

:- end_tests(jerarquia_crud).
