:- encoding(utf8).
:- use_module(library(filesex)).
%% util.pl
%% Utilidades compartidas por los archivos de pruebas.
%%
%% sandbox(+Meta): ejecuta Meta una sola vez sobre una copia de la base de
%% conocimiento y la restaura al terminar (con éxito, fallo o excepción), de modo
%% que las pruebas no se contaminan entre sí.
%%
%% La foto incluye todos los hechos dinamicos que las pruebas pueden modificar:
%% cargos, departamentos, empleados, tareas, jerarquia, certificaciones,
%% ausencias, asignaciones, disponibilidad, requisitos de certificacion,
%% cobertura requerida, preferencias, el umbral de alerta de certificaciones,
%% las puntuaciones de desempeno y sus parametros configurables (Fase 6), y las
%% habilidades, asignaciones de tarea y parametros de asignacion (Fase 7), y
%% los parametros de nomina (Fase 8).

guardar_estado :-
    findall(cargo(A, B, C, D),            cargo(A, B, C, D),            Cs),
    findall(depto(A, B),                  depto(A, B),                  Ds),
    findall(empleado(A, B, C, D, E, F),   empleado(A, B, C, D, E, F),   Es),
    findall(tarea(A, B, C, D, E, F),      tarea(A, B, C, D, E, F),      Ts),
    findall(jefe_de(A, B),                jefe_de(A, B),                Js),
    findall(certificacion(A, B, C),       certificacion(A, B, C),       Certs),
    findall(ausencia(A, B, C, D),         ausencia(A, B, C, D),         Auses),
    findall(asignacion(A, B, C),          asignacion(A, B, C),          Asigs),
    findall(disponibilidad(A, B, C),      disponibilidad(A, B, C),      Disp),
    findall(requiere_cert(A, B),          requiere_cert(A, B),          Reqs),
    findall(cobertura_requerida(A, B, C), cobertura_requerida(A, B, C), Covs),
    findall(preferencia(A, B, C),         preferencia(A, B, C),         Prefs),
    findall(umbral_alerta_certificacion(A), umbral_alerta_certificacion(A), Us),
    findall(puntuacion(A, B, C),          puntuacion(A, B, C),          Puns),
    findall(parametro_desempeno(A, B),    parametro_desempeno(A, B),    Params),
    findall(habilidad(A, B, C),           habilidad(A, B, C),           Habilidades),
    findall(asignacion_tarea(A, B),       asignacion_tarea(A, B),       AsigsTarea),
    findall(parametro_asignacion(A, B),   parametro_asignacion(A, B),   ParamsAsig),
    findall(parametro_nomina(A, B),       parametro_nomina(A, B),       ParamsNomina),
    nb_setval(snapshot_rrhh,
              snap(Cs, Ds, Es, Ts, Js, Certs, Auses, Asigs, Disp, Reqs,
                   Covs, Prefs, Us, Puns, Params,
                   Habilidades, AsigsTarea, ParamsAsig, ParamsNomina)).

restaurar_estado :-
    nb_getval(snapshot_rrhh,
              snap(Cs, Ds, Es, Ts, Js, Certs, Auses, Asigs, Disp, Reqs,
                   Covs, Prefs, Us, Puns, Params,
                   Habilidades, AsigsTarea, ParamsAsig, ParamsNomina)),
    retractall(cargo(_, _, _, _)),
    retractall(depto(_, _)),
    retractall(empleado(_, _, _, _, _, _)),
    retractall(tarea(_, _, _, _, _, _)),
    retractall(jefe_de(_, _)),
    retractall(certificacion(_, _, _)),
    retractall(ausencia(_, _, _, _)),
    retractall(asignacion(_, _, _)),
    retractall(disponibilidad(_, _, _)),
    retractall(requiere_cert(_, _)),
    retractall(cobertura_requerida(_, _, _)),
    retractall(preferencia(_, _, _)),
    retractall(umbral_alerta_certificacion(_)),
    retractall(puntuacion(_, _, _)),
    retractall(parametro_desempeno(_, _)),
    retractall(habilidad(_, _, _)),
    retractall(asignacion_tarea(_, _)),
    retractall(parametro_asignacion(_, _)),
    retractall(parametro_nomina(_, _)),
    maplist(assertz, Cs), maplist(assertz, Ds),
    maplist(assertz, Es), maplist(assertz, Ts),
    maplist(assertz, Js), maplist(assertz, Certs),
    maplist(assertz, Auses), maplist(assertz, Asigs),
    maplist(assertz, Disp), maplist(assertz, Reqs),
    maplist(assertz, Covs), maplist(assertz, Prefs),
    maplist(assertz, Us), maplist(assertz, Puns),
    maplist(assertz, Params),
    maplist(assertz, Habilidades), maplist(assertz, AsigsTarea),
    maplist(assertz, ParamsAsig), maplist(assertz, ParamsNomina).

sandbox(Goal) :-
    setup_call_cleanup(guardar_estado, once(Goal), restaurar_estado).

%% con_dir_temporal(+Meta): crea un directorio temporal, llama a Meta con su
%% ruta y lo borra al terminar. Ayudante compartido por los tests de
%% persistencia y de la fachada (antes estaba duplicado en ambos archivos y
%% plunit avisaba de una redefinicion).
con_dir_temporal(Meta) :-
    tmp_file(rrhh_test, Dir),
    make_directory_path(Dir),
    setup_call_cleanup(true, once(call(Meta, Dir)), borrar_dir(Dir)).

borrar_dir(Dir) :-
    (   exists_directory(Dir) -> delete_directory_and_contents(Dir) ; true ).

ruta_en(Dir, Nombre, Ruta) :- directory_file_path(Dir, Nombre, Ruta).

%% asignaciones_actuales(-Lista)
%% Foto de las asignaciones de la base. Ayudante compartido por los tests del
%% planificador (antes estaba duplicado en dos archivos de test y plunit avisaba
%% de una redefinicion).
asignaciones_actuales(Asignaciones) :-
    findall(asignacion(E, F, T), asignacion(E, F, T), Asignaciones).
