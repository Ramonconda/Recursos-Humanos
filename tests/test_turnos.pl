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

%% base_turnos(-b(Asignaciones, Disponibilidad, Requisitos)): foto de las tres
%% tablas nuevas para comprobar que un error no las modifica.
base_turnos(b(Asigs, Disp, Reqs)) :-
    findall(asignacion(A, B, C),     asignacion(A, B, C),     Asigs),
    findall(disponibilidad(A, B, C), disponibilidad(A, B, C), Disp),
    findall(requiere_cert(A, B),     requiere_cert(A, B),     Reqs).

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

:- end_tests(turnos).
