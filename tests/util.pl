:- encoding(utf8).
%% util.pl
%% Utilidades compartidas por los archivos de pruebas.
%%
%% sandbox(+Meta): ejecuta Meta una sola vez sobre una copia de la base de
%% conocimiento y la restaura al terminar (con éxito, fallo o excepción), de modo
%% que las pruebas no se contaminan entre sí.

guardar_estado :-
    findall(cargo(A, B, C, D),            cargo(A, B, C, D),            Cs),
    findall(depto(A, B),                  depto(A, B),                  Ds),
    findall(empleado(A, B, C, D, E, F),   empleado(A, B, C, D, E, F),   Es),
    findall(tarea(A, B, C, D, E, F),      tarea(A, B, C, D, E, F),      Ts),
    findall(jefe_de(A, B),                jefe_de(A, B),                Js),
    nb_setval(snapshot_rrhh, snap(Cs, Ds, Es, Ts, Js)).

restaurar_estado :-
    nb_getval(snapshot_rrhh, snap(Cs, Ds, Es, Ts, Js)),
    retractall(cargo(_, _, _, _)),
    retractall(depto(_, _)),
    retractall(empleado(_, _, _, _, _, _)),
    retractall(tarea(_, _, _, _, _, _)),
    retractall(jefe_de(_, _)),
    maplist(assertz, Cs), maplist(assertz, Ds),
    maplist(assertz, Es), maplist(assertz, Ts),
    maplist(assertz, Js).

sandbox(Goal) :-
    setup_call_cleanup(guardar_estado, once(Goal), restaurar_estado).
