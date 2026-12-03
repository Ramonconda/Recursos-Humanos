:- encoding(utf8).
%% test_turnos.pl
%% Pruebas de auxiliares de turnos y CRUD de asignaciones, disponibilidad y
%% requisitos de certificacion (Fase 4).
%% Modifican hechos dinamicos dentro de sandbox/1; usan fechas fijas.
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_turnos.pl

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

% ---- Ayudas ---------------------------------------------------

%% base_turnos(-b(Asignaciones, Disponibilidad, Requisitos, Coberturas,
%%                Preferencias)): foto de las tablas de la Fase 4/5 para
%% comprobar que un error no las modifica.
base_turnos(b(Asigs, Disp, Reqs, Covs, Prefs)) :-
    findall(asignacion(A, B, C),        asignacion(A, B, C),        Asigs),
    findall(disponibilidad(A, B, C),    disponibilidad(A, B, C),    Disp),
    findall(requiere_cert(A, B),        requiere_cert(A, B),        Reqs),
    findall(cobertura_requerida(A, B, C), cobertura_requerida(A, B, C), Covs),
    findall(preferencia(A, B, C),       preferencia(A, B, C),       Prefs).

:- begin_tests(turnos).

% ---- Duracion e intervalos ------------------------------------

test(duracion_manana) :-
    duracion_turno(manana, 8).

test(duracion_tarde) :-
    duracion_turno(tarde, 8).

test(duracion_noche) :-
    duracion_turno(noche, 8).

test(duracion_turno_inexistente,
     [throws(rrhh_error(turno_inexistente(inexistente)))]) :-
    duracion_turno(inexistente, _).

test(horas_iguales_no_es_turno,
     [throws(rrhh_error(turno_invalido(8-8)))]) :-
    duracion_entre(8, 8, _).

test(duracion_cruza_medianoche) :-
    duracion_entre(22, 6, 8).

test(intervalo_nocturno) :-
    intervalo_turno(date(2026, 12, 7), noche, Inicio, Fin),
    Fin - Inicio =:= 8,
    22 is Inicio mod 24.

test(intervalo_manana) :-
    intervalo_turno(date(2026, 12, 7), manana, Inicio, Fin),
    Fin - Inicio =:= 8,
    6 is Inicio mod 24.

% ---- Horas asignadas (D7) -------------------------------------

test(horas_asignadas_semana_vacia) :-
    sandbox(horas_asignadas(e12, date(2026, 12, 7), 0)).

test(horas_asignadas_dos_semanas) :-
    sandbox(( assertz(asignacion(e12, date(2026, 12,  7), manana)),
              assertz(asignacion(e12, date(2026, 12,  8), manana)),
              assertz(asignacion(e12, date(2026, 12, 14), manana)),
              horas_asignadas(e12, date(2026, 12,  7), 16),
              horas_asignadas(e12, date(2026, 12, 14), 8) )).

test(horas_asignadas_nocturno_del_domingo) :-
    sandbox(( assertz(asignacion(e12, date(2026, 12, 13), noche)),
              horas_asignadas(e12, date(2026, 12,  7), 8),
              horas_asignadas(e12, date(2026, 12, 14), 0) )).

% ---- Consultas de asignaciones --------------------------------

test(asignaciones_de_ordenadas) :-
    sandbox(( assertz(asignacion(e12, date(2026, 12, 9), manana)),
              assertz(asignacion(e12, date(2026, 12, 7), tarde)),
              asignaciones_de(e12,
                  [ asignacion(date(2026, 12, 7), tarde),
                    asignacion(date(2026, 12, 9), manana) ]) )).

test(asignaciones_en_ordenadas) :-
    sandbox(( assertz(asignacion(e12, date(2026, 12, 7), tarde)),
              assertz(asignacion(e05, date(2026, 12, 7), manana)),
              asignaciones_en(date(2026, 12, 7),
                  [ asignacion(e05, manana),
                    asignacion(e12, tarde) ]) )).

test(asignaciones_de_vacio) :-
    sandbox(asignaciones_de(e12, [])).

test(asignaciones_en_vacio) :-
    sandbox(asignaciones_en(date(2026, 12, 7), [])).

% ---- CRUD de asignaciones -------------------------------------

test(alta_asignacion_valida) :-
    sandbox(( agregar_asignacion(e12, date(2026, 12, 7), manana),
              asignacion(e12, date(2026, 12, 7), manana) )).

test(baja_asignacion) :-
    sandbox(( agregar_asignacion(e12, date(2026, 12, 7), manana),
              eliminar_asignacion(e12, date(2026, 12, 7)),
              \+ asignacion(e12, date(2026, 12, 7), _) )).

test(baja_asignacion_inexistente,
     [throws(rrhh_error(asignacion_inexistente(e12, date(2026, 12, 7))))]) :-
    sandbox(eliminar_asignacion(e12, date(2026, 12, 7))).

% ---- CRUD de disponibilidad -----------------------------------

test(disponibilidad_vacia) :-
    sandbox(disponibilidad_de(e12, [])).

test(alta_y_listado_disponibilidad) :-
    sandbox(( agregar_disponibilidad(e12, lunes,  manana),
              agregar_disponibilidad(e12, martes, tarde),
              disponibilidad_de(e12, [lunes-manana, martes-tarde]) )).

test(disponibilidad_duplicada,
     [throws(rrhh_error(disponibilidad_duplicada(e12, lunes, manana)))]) :-
    sandbox(( agregar_disponibilidad(e12, lunes, manana),
              agregar_disponibilidad(e12, lunes, manana) )).

test(disponibilidad_dia_invalido,
     [throws(rrhh_error(dia_invalido(festivo)))]) :-
    sandbox(agregar_disponibilidad(e12, festivo, manana)).

test(disponibilidad_turno_inexistente,
     [throws(rrhh_error(turno_inexistente(inexistente)))]) :-
    sandbox(agregar_disponibilidad(e12, lunes, inexistente)).

test(disponibilidad_empleado_inexistente,
     [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(agregar_disponibilidad(e99, lunes, manana)).

test(baja_disponibilidad) :-
    sandbox(( agregar_disponibilidad(e12, lunes, manana),
              eliminar_disponibilidad(e12, lunes, manana),
              disponibilidad_de(e12, []) )).

test(baja_disponibilidad_inexistente,
     [throws(rrhh_error(disponibilidad_inexistente(e12, lunes, manana)))]) :-
    sandbox(eliminar_disponibilidad(e12, lunes, manana)).

test(disponibilidad_error_no_modifica_base) :-
    sandbox(( agregar_disponibilidad(e12, lunes, manana),
              base_turnos(Antes),
              catch(agregar_disponibilidad(e12, lunes, manana), _, true),
              base_turnos(Despues),
              Antes == Despues )).

% ---- CRUD de requisitos de certificacion ----------------------

test(alta_y_listado_requisito) :-
    sandbox(( agregar_requisito_cert(turno(manana), 'Certificado X'),
              agregar_requisito_cert(tarea(t01),    'Certificado Y'),
              requisitos_de(turno(manana), ['Certificado X']),
              requisitos_de(tarea(t01),    ['Certificado Y']) )).

test(requisito_duplicado,
     [throws(rrhh_error(requisito_duplicado(turno(manana), 'Certificado X')))]) :-
    sandbox(( agregar_requisito_cert(turno(manana), 'Certificado X'),
              agregar_requisito_cert(turno(manana), 'Certificado X') )).

test(requisito_objetivo_invalido,
     [throws(rrhh_error(objetivo_invalido(foo(bar))))]) :-
    sandbox(agregar_requisito_cert(foo(bar), 'Certificado X')).

test(requisito_turno_inexistente,
     [throws(rrhh_error(turno_inexistente(inexistente)))]) :-
    sandbox(agregar_requisito_cert(turno(inexistente), 'Certificado X')).

test(requisito_tarea_inexistente,
     [throws(rrhh_error(tarea_inexistente(t99)))]) :-
    sandbox(agregar_requisito_cert(tarea(t99), 'Certificado X')).

test(requisito_cert_invalido,
     [throws(rrhh_error(nombre_invalido('')))]) :-
    sandbox(agregar_requisito_cert(turno(manana), '')).

test(baja_requisito) :-
    sandbox(( agregar_requisito_cert(turno(manana), 'Certificado X'),
              eliminar_requisito_cert(turno(manana), 'Certificado X'),
              requisitos_de(turno(manana), []) )).

test(baja_requisito_inexistente,
     [throws(rrhh_error(requisito_inexistente(turno(manana), 'Certificado X')))]) :-
    sandbox(eliminar_requisito_cert(turno(manana), 'Certificado X')).

test(requisito_error_no_modifica_base) :-
    sandbox(( agregar_requisito_cert(turno(manana), 'Certificado X'),
              base_turnos(Antes),
              catch(agregar_requisito_cert(turno(manana), 'Certificado X'), _, true),
              base_turnos(Despues),
              Antes == Despues )).

% ---- CRUD de cobertura requerida (D3) -------------------------

test(cobertura_vacia) :-
    sandbox(( retractall(cobertura_requerida(_, _, _)),
              cobertura_de(operaciones, []) )).

test(alta_y_listado_cobertura) :-
    sandbox(( retractall(cobertura_requerida(_, _, _)),
              establecer_cobertura(operaciones, noche,  2),
              establecer_cobertura(operaciones, manana, 1),
              establecer_cobertura(operaciones, tarde,  3),
              cobertura_de(operaciones, [manana-1, tarde-3, noche-2]) )).

test(cobertura_upsert) :-
    sandbox(( retractall(cobertura_requerida(_, _, _)),
              establecer_cobertura(operaciones, manana, 1),
              establecer_cobertura(operaciones, manana, 4),
              findall(Min, cobertura_requerida(operaciones, manana, Min), [4]),
              cobertura_de(operaciones, [manana-4]) )).

test(cobertura_depto_inexistente,
     [throws(rrhh_error(depto_inexistente(inexistente)))]) :-
    sandbox(establecer_cobertura(inexistente, manana, 1)).

test(cobertura_turno_inexistente,
     [throws(rrhh_error(turno_inexistente(inexistente)))]) :-
    sandbox(establecer_cobertura(operaciones, inexistente, 1)).

test(cobertura_min_cero,
     [throws(rrhh_error(cobertura_invalida(0)))]) :-
    sandbox(establecer_cobertura(operaciones, manana, 0)).

test(cobertura_min_negativo,
     [throws(rrhh_error(cobertura_invalida(-1)))]) :-
    sandbox(establecer_cobertura(operaciones, manana, -1)).

test(cobertura_min_no_entero,
     [throws(rrhh_error(cobertura_invalida(1.5)))]) :-
    sandbox(establecer_cobertura(operaciones, manana, 1.5)).

test(baja_cobertura) :-
    sandbox(( retractall(cobertura_requerida(_, _, _)),
              establecer_cobertura(operaciones, manana, 2),
              eliminar_cobertura(operaciones, manana),
              cobertura_de(operaciones, []) )).

test(baja_cobertura_inexistente,
     [throws(rrhh_error(cobertura_inexistente(operaciones, manana)))]) :-
    sandbox(( retractall(cobertura_requerida(_, _, _)),
              eliminar_cobertura(operaciones, manana) )).

test(cobertura_error_no_modifica_base) :-
    sandbox(( retractall(cobertura_requerida(_, _, _)),
              establecer_cobertura(operaciones, manana, 1),
              base_turnos(Antes),
              catch(establecer_cobertura(operaciones, manana, 0), _, true),
              base_turnos(Despues),
              Antes == Despues )).

% ---- CRUD de preferencias (D7) --------------------------------

test(preferencias_vacias) :-
    sandbox(( retractall(preferencia(_, _, _)),
              preferencias_de(e12, []) )).

test(alta_y_listado_preferencia) :-
    sandbox(( retractall(preferencia(_, _, _)),
              establecer_preferencia(e12, noche,  4),
              establecer_preferencia(e12, manana, 2),
              establecer_preferencia(e12, tarde,  -1),
              preferencias_de(e12, [manana-2, tarde-(-1), noche-4]) )).

test(preferencia_upsert) :-
    sandbox(( retractall(preferencia(_, _, _)),
              establecer_preferencia(e12, manana, 2),
              establecer_preferencia(e12, manana, -3),
              findall(P, preferencia(e12, manana, P), [-3]),
              preferencias_de(e12, [manana-(-3)]) )).

test(peso_preferencia_neutral) :-
    sandbox(( retractall(preferencia(_, _, _)),
              peso_preferencia(e12, manana, 0) )).

test(preferencia_empleado_inexistente,
     [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    sandbox(establecer_preferencia(e99, manana, 1)).

test(preferencia_turno_inexistente,
     [throws(rrhh_error(turno_inexistente(inexistente)))]) :-
    sandbox(establecer_preferencia(e12, inexistente, 1)).

test(preferencia_peso_demasiado_alto,
     [throws(rrhh_error(peso_invalido(6)))]) :-
    sandbox(establecer_preferencia(e12, manana, 6)).

test(preferencia_peso_demasiado_bajo,
     [throws(rrhh_error(peso_invalido(-6)))]) :-
    sandbox(establecer_preferencia(e12, manana, -6)).

test(preferencia_peso_no_entero,
     [throws(rrhh_error(peso_invalido(1.5)))]) :-
    sandbox(establecer_preferencia(e12, manana, 1.5)).

test(baja_preferencia) :-
    sandbox(( retractall(preferencia(_, _, _)),
              establecer_preferencia(e12, manana, 2),
              eliminar_preferencia(e12, manana),
              preferencias_de(e12, []) )).

test(baja_preferencia_inexistente,
     [throws(rrhh_error(preferencia_inexistente(e12, manana)))]) :-
    sandbox(( retractall(preferencia(_, _, _)),
              eliminar_preferencia(e12, manana) )).

test(preferencia_error_no_modifica_base) :-
    sandbox(( retractall(preferencia(_, _, _)),
              establecer_preferencia(e12, manana, 2),
              base_turnos(Antes),
              catch(establecer_preferencia(e12, manana, 9), _, true),
              base_turnos(Despues),
              Antes == Despues )).

:- end_tests(turnos).
