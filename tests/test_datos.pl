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

% ---- Jerarquía (Fase 2) ---------------------------------------
test(jefe_de_empleado_existe) :-
    forall(jefe_de(E, J), (empleado(E, _, _, _, _, _), empleado(J, _, _, _, _, _))).

test(jefe_directo_unico) :-
    forall(empleado(Id, _, _, _, _, _),
           ( findall(J, jefe_de(Id, J), Jefes),
             length(Jefes, N),
             N =< 1 )).

test(raiz_sin_jefe) :-
    \+ jefe_de(e01, _).

test(sin_auto_jefe) :-
    forall(jefe_de(E, J), E \== J).

test(nivel_jefe_estrictamente_mayor) :-
    forall(jefe_de(E, J),
           ( nivel_empleado(E, Ne), nivel_empleado(J, Nj), Nj > Ne )).

test(jerarquia_aciclica) :-
    forall(empleado(Id, _, _, _, _, _), \+ superior(Id, Id)).

test(todos_salvo_raiz_tienen_jefe) :-
    forall(( empleado(Id, _, _, _, _, _), Id \== e01 ), jefe_de(Id, _)).

test(reglas_aprobacion_validas) :-
    forall(regla_aprobacion(T, A, N),
           ( memberchk(T, [vacaciones, permiso, hora_extra]),
             memberchk(A, [directo, cadena]),
             integer(N), between(1, 4, N) )).

:- end_tests(datos).
