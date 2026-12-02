:- encoding(utf8).
%% test_restricciones.pl
%% Pruebas del motor de restricciones (Fase 4): descanso, limite semanal,
%% disponibilidad, ausencias, certificaciones requeridas, coherencia de
%% puede_asignarse/3, CRUD de asignaciones y cascada.
%% Todas usan fechas fijas y datos dentro de sandbox/1.
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_restricciones.pl

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

% ---- Ayudas ---------------------------------------------------

%% base_f4(-b(Asignaciones, Disponibilidad, Requisitos)): foto de las tablas
%% nuevas para comprobar que una operacion rechazada no modifica la base.
base_f4(b(Asigs, Disp, Reqs)) :-
    findall(asignacion(A, B, C),     asignacion(A, B, C),     Asigs),
    findall(disponibilidad(A, B, C), disponibilidad(A, B, C), Disp),
    findall(requiere_cert(A, B),     requiere_cert(A, B),     Reqs).

%% rechaza_asignacion(+Emp, +Fecha, +Turno, +Motivo)
%% agregar_asignacion/3 lanza asignacion_rechazada/4 con un motivo esperado y
%% deja las tablas exactamente igual.
rechaza_asignacion(Emp, Fecha, Turno, Motivo) :-
    base_f4(Antes),
    catch(agregar_asignacion(Emp, Fecha, Turno),
          rrhh_error(asignacion_rechazada(Emp, Fecha, Turno, Motivos)),
          true),
    nonvar(Motivos),
    memberchk(Motivo, Motivos),
    base_f4(Despues),
    Antes == Despues.

% Fechas de referencia: date(2026,12,7) es lunes.
% d0=7 (lun), d1=8 (mar), d2=9 (mie), d3=10 (jue), d4=11 (vie),
% d5=12 (sab), d6=13 (dom), d7=14 (lun siguiente).

:- begin_tests(restricciones).

% ---- Descanso minimo (D6) -------------------------------------

test(descanso_tarde_a_manana_rechazado) :-
    sandbox(( assertz(asignacion(e10, date(2026, 12, 7), tarde)),
              \+ descanso_suficiente(e10, date(2026, 12, 8), manana) )).

test(descanso_tarde_a_tarde_aceptado) :-
    sandbox(( assertz(asignacion(e10, date(2026, 12, 7), tarde)),
              descanso_suficiente(e10, date(2026, 12, 8), tarde) )).

test(descanso_noche_a_manana_rechazado) :-
    sandbox(( assertz(asignacion(e10, date(2026, 12, 7), noche)),
              \+ descanso_suficiente(e10, date(2026, 12, 8), manana) )).

test(descanso_noche_a_tarde_rechazado) :-
    sandbox(( assertz(asignacion(e10, date(2026, 12, 7), noche)),
              \+ descanso_suficiente(e10, date(2026, 12, 8), tarde) )).

test(descanso_noche_a_noche_aceptado) :-
    sandbox(( assertz(asignacion(e10, date(2026, 12, 7), noche)),
              descanso_suficiente(e10, date(2026, 12, 8), noche) )).

test(descanso_igualdad_exacta_aceptada) :-
    sandbox(( modificar_cargo(auxiliar, descanso, 8),
              assertz(asignacion(e12, date(2026, 12, 7), tarde)),
              descanso_suficiente(e12, date(2026, 12, 8), manana) )).

test(descanso_igualdad_8_5_rechazada) :-
    sandbox(( modificar_cargo(auxiliar, descanso, 8.5),
              assertz(asignacion(e12, date(2026, 12, 7), tarde)),
              \+ descanso_suficiente(e12, date(2026, 12, 8), manana) )).

test(descanso_respecto_a_asignacion_posterior) :-
    sandbox(( assertz(asignacion(e10, date(2026, 12, 8), manana)),
              \+ descanso_suficiente(e10, date(2026, 12, 7), tarde) )).

test(descanso_con_varias_asignaciones) :-
    sandbox(( assertz(asignacion(e10, date(2026, 12, 7), manana)),
              assertz(asignacion(e10, date(2026, 12, 9), manana)),
              \+ descanso_suficiente(e10, date(2026, 12, 8), tarde),
              motivos_rechazo(e10, date(2026, 12, 8), tarde, Motivos),
              memberchk(descanso_insuficiente(date(2026, 12, 9), manana, 8, 12),
                        Motivos) )).

test(descanso_solape_rechazado) :-
    sandbox(( assertz(asignacion(e10, date(2026, 12, 7), tarde)),
              \+ descanso_suficiente(e10, date(2026, 12, 7), noche) )).

test(descanso_motivo_exacto) :-
    sandbox(( assertz(asignacion(e10, date(2026, 12, 7), tarde)),
              motivos_rechazo(e10, date(2026, 12, 8), manana,
                  [descanso_insuficiente(date(2026, 12, 7), tarde, 8, 12)]) )).

% ---- Limite semanal (D7) --------------------------------------

test(limite_auxiliar_cuatro_mas_ocho_rechazado) :-
    sandbox(( assertz(asignacion(e12, date(2026, 12,  7), manana)),
              assertz(asignacion(e12, date(2026, 12,  8), manana)),
              assertz(asignacion(e12, date(2026, 12,  9), manana)),
              assertz(asignacion(e12, date(2026, 12, 10), manana)),
              \+ dentro_limite_semanal(e12, date(2026, 12, 7), 8) )).

test(limite_auxiliar_igualdad_36_aceptada) :-
    sandbox(( assertz(asignacion(e12, date(2026, 12,  7), manana)),
              assertz(asignacion(e12, date(2026, 12,  8), manana)),
              assertz(asignacion(e12, date(2026, 12,  9), manana)),
              assertz(asignacion(e12, date(2026, 12, 10), manana)),
              dentro_limite_semanal(e12, date(2026, 12, 7), 4) )).

test(limite_auxiliar_decimal_rechazado) :-
    sandbox(( assertz(asignacion(e12, date(2026, 12,  7), manana)),
              assertz(asignacion(e12, date(2026, 12,  8), manana)),
              assertz(asignacion(e12, date(2026, 12,  9), manana)),
              assertz(asignacion(e12, date(2026, 12, 10), manana)),
              \+ dentro_limite_semanal(e12, date(2026, 12, 7), 4.5) )).

test(limite_otra_semana_no_cuenta) :-
    sandbox(( assertz(asignacion(e12, date(2026, 12,  7), manana)),
              assertz(asignacion(e12, date(2026, 12,  8), manana)),
              assertz(asignacion(e12, date(2026, 12,  9), manana)),
              assertz(asignacion(e12, date(2026, 12, 10), manana)),
              dentro_limite_semanal(e12, date(2026, 12, 14), 8) )).

test(limite_semana_vacia) :-
    sandbox(( dentro_limite_semanal(e12, date(2026, 12, 7), 36),
              \+ dentro_limite_semanal(e12, date(2026, 12, 7), 36.5) )).

test(limite_cargo_distinto) :-
    sandbox(( assertz(asignacion(e01, date(2026, 12,  7), manana)),
              assertz(asignacion(e01, date(2026, 12,  8), manana)),
              assertz(asignacion(e01, date(2026, 12,  9), manana)),
              assertz(asignacion(e01, date(2026, 12, 10), manana)),
              assertz(asignacion(e01, date(2026, 12, 11), manana)),
              dentro_limite_semanal(e01, date(2026, 12, 7), 5),
              \+ dentro_limite_semanal(e01, date(2026, 12, 7), 5.5) )).

test(limite_nocturno_del_domingo_cuenta_en_su_semana) :-
    sandbox(( assertz(asignacion(e12, date(2026, 12, 13), noche)),
              dentro_limite_semanal(e12, date(2026, 12,  7), 28),
              \+ dentro_limite_semanal(e12, date(2026, 12,  7), 28.5),
              dentro_limite_semanal(e12, date(2026, 12, 14), 8) )).

% ---- Disponibilidad y ausencias (D9, D10) ---------------------

test(disponible_sin_filas) :-
    sandbox(disponible(e12, date(2026, 12, 7), manana)).

test(disponible_solo_pares_declarados) :-
    sandbox(( disponible(e07, date(2026, 12,  7), manana),
              disponible(e07, date(2026, 12,  7), tarde),
              \+ disponible(e07, date(2026, 12,  7), noche),
              \+ disponible(e07, date(2026, 12,  9), manana) )).

test(disponible_dia_calculado_desde_la_fecha) :-
    sandbox(( disponible(e07, date(2026, 12, 8), tarde),
              \+ disponible(e07, date(2026, 12, 8), noche) )).

test(ausente_el_dia_del_turno) :-
    sandbox(( \+ disponible(e05, date(2026, 12, 10), manana),
              motivos_rechazo(e05, date(2026, 12, 10), manana, Motivos),
              memberchk(ausente(permiso), Motivos) )).

test(ausencia_empieza_al_dia_siguiente_y_turno_nocturno) :-
    sandbox(( \+ disponible(e05, date(2026, 12, 9), noche),
              disponible(e05, date(2026, 12, 9), manana),
              motivos_rechazo(e05, date(2026, 12, 9), noche, Motivos),
              memberchk(ausente(permiso), Motivos) )).

test(ausencia_termina_el_dia_del_turno) :-
    sandbox(( \+ disponible(e05, date(2026, 12, 11), manana),
              disponible(e05, date(2026, 12, 12), manana) )).

% ---- Certificaciones requeridas (D11) -------------------------

test(requisito_sin_certificacion_faltante) :-
    sandbox(( agregar_requisito_cert(turno(manana), 'Certificado X'),
              \+ disponible(e12, date(2026, 12, 7), manana),
              motivos_rechazo(e12, date(2026, 12, 7), manana, Motivos),
              memberchk(certificacion_faltante('Certificado X'), Motivos) )).

test(requisito_con_certificado_vencido) :-
    sandbox(( agregar_requisito_cert(turno(manana), 'Certificado X'),
              agregar_certificacion(e12, 'Certificado X', date(2026, 12, 1)),
              \+ disponible(e12, date(2026, 12, 7), manana),
              motivos_rechazo(e12, date(2026, 12, 7), manana, Motivos),
              memberchk(certificacion_vencida('Certificado X'), Motivos) )).

test(vigente_hoy_pero_vencida_en_la_fecha_del_turno) :-
    sandbox(( agregar_requisito_cert(turno(manana), 'Certificado X'),
              agregar_certificacion(e12, 'Certificado X', date(2026, 12, 5)),
              certificacion_vigente(e12, 'Certificado X', date(2026, 12, 1)),
              \+ disponible(e12, date(2026, 12, 7), manana) )).

test(certificado_vence_el_dia_del_turno) :-
    sandbox(( agregar_requisito_cert(turno(manana), 'Certificado X'),
              agregar_certificacion(e12, 'Certificado X', date(2026, 12, 7)),
              disponible(e12, date(2026, 12, 7), manana) )).

test(dos_requisitos_solo_falta_uno) :-
    sandbox(( agregar_certificacion(e12, 'Certificado X', date(2027, 1, 1)),
              agregar_requisito_cert(turno(manana), 'Certificado X'),
              agregar_requisito_cert(turno(manana), 'Certificado Y'),
              motivos_rechazo(e12, date(2026, 12, 7), manana,
                  [certificacion_faltante('Certificado Y')]) )).

test(requisito_de_tarea_no_aplica_en_fase4) :-
    sandbox(( agregar_requisito_cert(tarea(t01), 'Certificado Z'),
              disponible(e12, date(2026, 12, 7), manana) )).

% ---- puede_asignarse y motivos (D1, D13) ----------------------

test(caso_feliz) :-
    sandbox(( puede_asignarse(e12, date(2026, 12, 7), manana),
              motivos_rechazo(e12, date(2026, 12, 7), manana, []),
              \+ motivo_rechazo(e12, date(2026, 12, 7), manana, _) )).

test(ya_asignado_si_ya_hay_turno_ese_dia) :-
    sandbox(( assertz(asignacion(e12, date(2026, 12, 7), tarde)),
              \+ puede_asignarse(e12, date(2026, 12, 7), manana),
              motivos_rechazo(e12, date(2026, 12, 7), manana, Motivos),
              memberchk(ya_asignado(tarde), Motivos) )).

test(varias_violaciones_en_orden_documentado) :-
    sandbox(( agregar_certificacion(e12, 'Certificado X', date(2026, 12, 1)),
              agregar_requisito_cert(turno(manana), 'Certificado X'),
              assertz(asignacion(e12, date(2026, 12,  7), manana)),
              assertz(asignacion(e12, date(2026, 12,  8), manana)),
              assertz(asignacion(e12, date(2026, 12,  9), manana)),
              assertz(asignacion(e12, date(2026, 12, 10), manana)),
              assertz(asignacion(e12, date(2026, 12, 11), manana)),
              motivos_rechazo(e12, date(2026, 12, 7), manana,
                  [ certificacion_vencida('Certificado X'),
                    descanso_insuficiente(date(2026, 12, 7), manana, -8, 11),
                    limite_semanal(40, 8, 36),
                    ya_asignado(manana) ]) )).

test(coherencia_puede_motivos) :-
    sandbox((
        findall(Id, empleado(Id, _, _, _, _, _), Emps),
        Fechas = [date(2026, 12, 6), date(2026, 12, 7),
                  date(2026, 12, 10), date(2026, 12, 13)],
        Turnos = [manana, tarde, noche],
        forall(( member(Emp, Emps), member(Fecha, Fechas), member(Turno, Turnos) ),
               (   puede_asignarse(Emp, Fecha, Turno)
               ->  motivos_rechazo(Emp, Fecha, Turno, []),
                   \+ motivo_rechazo(Emp, Fecha, Turno, _)
               ;   motivos_rechazo(Emp, Fecha, Turno, Motivos),
                   Motivos \== [],
                   motivo_rechazo(Emp, Fecha, Turno, _)
               ))
    )).

test(entrada_empleado_inexistente,
     [throws(rrhh_error(empleado_inexistente(e99)))]) :-
    puede_asignarse(e99, date(2026, 12, 7), manana).

test(entrada_turno_inexistente,
     [throws(rrhh_error(turno_inexistente(inexistente)))]) :-
    puede_asignarse(e12, date(2026, 12, 7), inexistente).

test(entrada_fecha_invalida,
     [throws(rrhh_error(fecha_invalida(date(2026, 2, 30))))]) :-
    puede_asignarse(e12, date(2026, 2, 30), manana).

test(puede_asignarse_determinista) :-
    sandbox(( puede_asignarse(e12, date(2026, 12, 7), manana),
              deterministic(true) )).

% ---- CRUD de asignaciones bajo restricciones (D14) ------------

test(alta_valida) :-
    sandbox(( agregar_asignacion(e12, date(2026, 12, 7), manana),
              asignacion(e12, date(2026, 12, 7), manana) )).

test(alta_rechazada_por_ausencia) :-
    sandbox(rechaza_asignacion(e05, date(2026, 12, 10), manana,
                               ausente(permiso))).

test(alta_rechazada_por_disponibilidad) :-
    sandbox(rechaza_asignacion(e07, date(2026, 12, 9), manana,
                               no_disponible(miercoles, manana))).

test(alta_rechazada_por_certificacion) :-
    sandbox(( agregar_requisito_cert(turno(manana), 'Certificado X'),
              rechaza_asignacion(e12, date(2026, 12, 7), manana,
                  certificacion_faltante('Certificado X')) )).

test(alta_rechazada_por_descanso) :-
    sandbox(( assertz(asignacion(e12, date(2026, 12, 7), tarde)),
              rechaza_asignacion(e12, date(2026, 12, 8), manana,
                  descanso_insuficiente(date(2026, 12, 7), tarde, 8, 11)) )).

test(alta_rechazada_por_limite_semanal) :-
    sandbox(( assertz(asignacion(e12, date(2026, 12,  7), manana)),
              assertz(asignacion(e12, date(2026, 12,  8), manana)),
              assertz(asignacion(e12, date(2026, 12,  9), manana)),
              assertz(asignacion(e12, date(2026, 12, 10), manana)),
              rechaza_asignacion(e12, date(2026, 12, 11), manana,
                  limite_semanal(32, 8, 36)) )).

test(alta_rechazada_por_ya_asignado) :-
    sandbox(( assertz(asignacion(e12, date(2026, 12, 7), tarde)),
              rechaza_asignacion(e12, date(2026, 12, 7), tarde,
                  ya_asignado(tarde)) )).

% ---- Cascada (D15) --------------------------------------------

test(cascada_elimina_asignacion_y_disponibilidad) :-
    sandbox(( assertz(asignacion(e12, date(2026, 12, 7), manana)),
              assertz(disponibilidad(e12, lunes, manana)),
              eliminar_empleado(e12),
              \+ empleado(e12, _, _, _, _, _),
              \+ asignacion(e12, _, _),
              \+ disponibilidad(e12, _, _) )).

:- end_tests(restricciones).
