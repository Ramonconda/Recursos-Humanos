:- encoding(utf8).
%% test_datos.pl
%% Pruebas de integridad de la base de conocimiento (Fase 1.1).
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_datos.pl

:- use_module(library(plunit)).
:- ensure_loaded('../prolog/main').

:- begin_tests(datos).

% ---- Empleados ------------------------------------------------
test(ids_empleado_unicos) :-
    findall(Id, empleado(Id, _, _, _, _, _), Ids),
    sort(Ids, Unicos),
    length(Ids, N), length(Unicos, N).

test(cargo_de_empleado_existe) :-
    forall(empleado(_, _, C, _, _, _), cargo(C, _, _, _)).

test(depto_de_empleado_existe) :-
    forall(empleado(_, _, _, D, _, _), depto(D, _)).

test(salario_positivo) :-
    forall(empleado(_, _, _, _, S, _), (number(S), S > 0)).

test(fecha_ingreso_valida) :-
    forall(empleado(_, _, _, _, _, F), (F = date(A, M, D), integer(A), between(1, 12, M), between(1, 31, D))).

% ---- Cargos ---------------------------------------------------
test(cargos_unicos) :-
    findall(N, cargo(N, _, _, _), Ns),
    sort(Ns, U), length(Ns, L), length(U, L).

test(cargo_valores_validos) :-
    forall(cargo(_, H, D, N), (H > 0, H =< 60, D >= 8, between(1, 4, N))).

% ---- Departamentos --------------------------------------------
test(jefe_de_depto_existe_y_pertenece) :-
    forall(depto(D, J), empleado(J, _, _, D, _, _)).

% ---- Tareas ---------------------------------------------------
test(ids_tarea_unicos) :-
    findall(Id, tarea(Id, _, _, _, _, _), Ids),
    sort(Ids, U), length(Ids, N), length(U, N).

test(tarea_prioridad_y_estado_validos) :-
    forall(tarea(_, _, _, _, P, E), (prioridad_tarea(P, _), estado_tarea(E))).

test(tarea_horas_positivas) :-
    forall(tarea(_, _, _, H, _, _), (number(H), H > 0)).

:- end_tests(datos).
