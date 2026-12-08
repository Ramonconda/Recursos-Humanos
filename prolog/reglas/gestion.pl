:- encoding(utf8).
%% gestion.pl
%% Altas, bajas, modificaciones y consultas (CRUD) sobre la base de conocimiento.
%% Fase 1.3 del plan.
%%
%% Cubre: empleados, cargos y tareas.
%% (Departamentos y jefes se tratan en la Fase 2; puntuaciones en la Fase 6.)
%%
%% Convención de errores:
%%   Toda operación que viola una regla lanza  rrhh_error(Motivo)  y NO modifica
%%   la base de conocimiento. Ejemplos de Motivo:
%%     id_duplicado(Id), empleado_inexistente(Id), cargo_inexistente(C),
%%     cargo_en_uso(C, N), jefe_de_departamento(Id, Depto), campo_desconocido(Campo)
%%   Desde Python (Janus) llegan como excepción de Prolog.
%%
%% Las operaciones validan primero y escriben al final, así nunca queda
%% un registro a medio modificar.

% ===============================================================
% Utilidades de validación
% ===============================================================

error_rrhh(Motivo) :- throw(rrhh_error(Motivo)).

%% asegurar(+Condicion, +Motivo): éxito si Condicion se cumple; si no, lanza el error.
asegurar(Condicion, Motivo) :-
    (   call(Condicion)
    ->  true
    ;   error_rrhh(Motivo)
    ).

texto_valido(T)     :- atom(T), T \== ''.
numero_positivo(N)  :- number(N), N > 0.

existe_empleado(Id) :- atom(Id), empleado(Id, _, _, _, _, _), !.
existe_cargo(C)     :- atom(C),  cargo(C, _, _, _), !.
existe_tarea(Id)    :- atom(Id), tarea(Id, _, _, _, _, _), !.

%% fecha_valida(+date(Anio, Mes, Dia)): comprueba el calendario (incluye años bisiestos).
fecha_valida(date(A, M, D)) :-
    integer(A), A >= 1900,
    integer(M), between(1, 12, M),
    integer(D), dias_del_mes(A, M, N), between(1, N, D).

dias_del_mes(A, 2, N) :- !, ( bisiesto(A) -> N = 29 ; N = 28 ).
dias_del_mes(_, M, 30) :- memberchk(M, [4, 6, 9, 11]), !.
dias_del_mes(_, _, 31).

bisiesto(A) :-
    (   A mod 400 =:= 0 -> true
    ;   A mod 100 =:= 0 -> fail
    ;   A mod 4   =:= 0
    ).

% ===============================================================
% EMPLEADOS
% ===============================================================

%% agregar_empleado(+Id, +Nombre, +Cargo, +Depto, +SalarioHora, +FechaIngreso)
agregar_empleado(Id, Nombre, Cargo, Depto, Salario, Fecha) :-
    asegurar(texto_valido(Id), id_invalido(Id)),
    asegurar(\+ empleado(Id, _, _, _, _, _), id_duplicado(Id)),
    validar_empleado(Nombre, Cargo, Depto, Salario, Fecha),
    assertz(empleado(Id, Nombre, Cargo, Depto, Salario, Fecha)).

%% eliminar_empleado(+Id)
%% No permite borrar a un jefe de departamento ni a alguien con subordinados.
%% Si se permite, elimina en cascada su fila jefe_de/2, sus certificaciones y
%% ausencias (Fase 3), sus asignaciones y disponibilidad (Fase 4), sus
%% preferencias (Fase 5), sus puntuaciones de desempeno (Fase 6) y sus
%% habilidades y asignaciones de tarea (Fase 7), para no dejar registros
%% huerfanos.
eliminar_empleado(Id) :-
    asegurar(existe_empleado(Id), empleado_inexistente(Id)),
    (   depto(Depto, Id)
    ->  error_rrhh(jefe_de_departamento(Id, Depto))
    ;   true
    ),
    (   tiene_subordinados(Id, N)
    ->  error_rrhh(tiene_subordinados(Id, N))
    ;   true
    ),
    retract(empleado(Id, _, _, _, _, _)),
    retractall(jefe_de(Id, _)),
    retractall(certificacion(Id, _, _)),
    retractall(ausencia(Id, _, _, _)),
    retractall(asignacion(Id, _, _)),
    retractall(disponibilidad(Id, _, _)),
    retractall(preferencia(Id, _, _)),
    retractall(puntuacion(Id, _, _)),
    retractall(habilidad(Id, _, _)),
    retractall(asignacion_tarea(_, Id)).

%% modificar_empleado(+Id, +Campo, +Valor)
%% Campo: nombre | cargo | depto | salario | ingreso
modificar_empleado(Id, Campo, Valor) :-
    asegurar(existe_empleado(Id), empleado_inexistente(Id)),
    empleado(Id, N, C, D, S, F),
    (   campo_empleado(Campo, Valor, e(N, C, D, S, F), e(N1, C1, D1, S1, F1))
    ->  true
    ;   error_rrhh(campo_desconocido(Campo))
    ),
    validar_empleado(N1, C1, D1, S1, F1),
    (   D1 \== D, depto(D, Id)
    ->  error_rrhh(jefe_de_departamento(Id, D))
    ;   true
    ),
    (   C1 \== C
    ->  asegurar(nivel_compatible_con_jefe(Id, C1),
                 nivel_incompatible(Id, C1)),
        asegurar(nivel_compatible_con_subordinados(Id, C1),
                 nivel_incompatible(Id, C1))
    ;   true
    ),
    retract(empleado(Id, _, _, _, _, _)),
    assertz(empleado(Id, N1, C1, D1, S1, F1)).

campo_empleado(nombre,  V, e(_, C, D, S, F), e(V, C, D, S, F)).
campo_empleado(cargo,   V, e(N, _, D, S, F), e(N, V, D, S, F)).
campo_empleado(depto,   V, e(N, C, _, S, F), e(N, C, V, S, F)).
campo_empleado(salario, V, e(N, C, D, _, F), e(N, C, D, V, F)).
campo_empleado(ingreso, V, e(N, C, D, S, _), e(N, C, D, S, V)).

validar_empleado(Nombre, Cargo, Depto, Salario, Fecha) :-
    asegurar(texto_valido(Nombre),     nombre_invalido(Nombre)),
    asegurar(existe_cargo(Cargo),      cargo_inexistente(Cargo)),
    asegurar((atom(Depto), depto(Depto, _)), depto_inexistente(Depto)),
    asegurar(numero_positivo(Salario), salario_invalido(Salario)),
    asegurar(fecha_valida(Fecha),      fecha_invalida(Fecha)).

% ---- Consultas de empleados -----------------------------------

empleados_de_depto(Depto, Ids) :-
    findall(Id, empleado(Id, _, _, Depto, _, _), Ids).

empleados_de_cargo(Cargo, Ids) :-
    findall(Id, empleado(Id, _, Cargo, _, _, _), Ids).

%% buscar_empleados(+Fragmento, -Ids): búsqueda por nombre, sin distinguir mayúsculas.
buscar_empleados(Fragmento, Ids) :-
    downcase_atom(Fragmento, Buscado),
    findall(Id,
            ( empleado(Id, Nombre, _, _, _, _),
              downcase_atom(Nombre, Minusculas),
              sub_atom(Minusculas, _, _, _, Buscado) ),
            Ids).

% ===============================================================
% CARGOS
% ===============================================================

%% agregar_cargo(+Nombre, +MaxHorasSemana, +DescansoMinHoras, +Nivel)
agregar_cargo(Nombre, MaxH, Descanso, Nivel) :-
    asegurar(texto_valido(Nombre), nombre_invalido(Nombre)),
    asegurar(\+ cargo(Nombre, _, _, _), cargo_duplicado(Nombre)),
    validar_cargo(MaxH, Descanso, Nivel),
    assertz(cargo(Nombre, MaxH, Descanso, Nivel)).

%% eliminar_cargo(+Nombre): no permite borrar un cargo que tenga empleados.
eliminar_cargo(Nombre) :-
    asegurar(existe_cargo(Nombre), cargo_inexistente(Nombre)),
    aggregate_all(count, empleado(_, _, Nombre, _, _, _), N),
    (   N > 0
    ->  error_rrhh(cargo_en_uso(Nombre, N))
    ;   true
    ),
    retract(cargo(Nombre, _, _, _)).

%% modificar_cargo(+Nombre, +Campo, +Valor)
%% Campo: max_horas | descanso | nivel
modificar_cargo(Nombre, Campo, Valor) :-
    asegurar(existe_cargo(Nombre), cargo_inexistente(Nombre)),
    cargo(Nombre, H, D, L),
    (   campo_cargo(Campo, Valor, c(H, D, L), c(H1, D1, L1))
    ->  true
    ;   error_rrhh(campo_desconocido(Campo))
    ),
    validar_cargo(H1, D1, L1),
    (   L1 \== L
    ->  asegurar(nivel_cargo_compatible(Nombre, L1),
                 nivel_incompatible(Nombre, L1))
    ;   true
    ),
    retract(cargo(Nombre, _, _, _)),
    assertz(cargo(Nombre, H1, D1, L1)).

campo_cargo(max_horas, V, c(_, D, L), c(V, D, L)).
campo_cargo(descanso,  V, c(H, _, L), c(H, V, L)).
campo_cargo(nivel,     V, c(H, D, _), c(H, D, V)).

validar_cargo(MaxH, Descanso, Nivel) :-
    asegurar((number(MaxH), MaxH > 0, MaxH =< 168),       max_horas_invalido(MaxH)),
    asegurar((number(Descanso), Descanso >= 0, Descanso =< 24), descanso_invalido(Descanso)),
    asegurar((integer(Nivel), between(1, 4, Nivel)),      nivel_invalido(Nivel)).

% ===============================================================
% TAREAS
% ===============================================================

%% agregar_tarea(+Id, +Descripcion, +HabilidadReq, +Horas, +Prioridad)
%% Toda tarea nueva se crea en estado `pendiente`.
agregar_tarea(Id, Desc, Habilidad, Horas, Prioridad) :-
    asegurar(texto_valido(Id), id_invalido(Id)),
    asegurar(\+ tarea(Id, _, _, _, _, _), id_duplicado(Id)),
    validar_tarea(Desc, Habilidad, Horas, Prioridad, pendiente),
    assertz(tarea(Id, Desc, Habilidad, Horas, Prioridad, pendiente)).

%% eliminar_tarea(+Id): no permite borrar una tarea en progreso.
%% Borra tambien sus requisitos de certificacion (requiere_cert(tarea(Id), _))
%% y su asignacion de tarea (Fase 7), para no dejar referencias huerfanas que
%% impedirian recargar el estado guardado.
eliminar_tarea(Id) :-
    asegurar(existe_tarea(Id), tarea_inexistente(Id)),
    (   tarea(Id, _, _, _, _, en_progreso)
    ->  error_rrhh(tarea_en_progreso(Id))
    ;   true
    ),
    retract(tarea(Id, _, _, _, _, _)),
    retractall(requiere_cert(tarea(Id), _)),
    retractall(asignacion_tarea(Id, _)).

%% modificar_tarea(+Id, +Campo, +Valor)
%% Campo: descripcion | habilidad | horas | prioridad | estado
modificar_tarea(Id, Campo, Valor) :-
    asegurar(existe_tarea(Id), tarea_inexistente(Id)),
    tarea(Id, D, H, Hs, P, E),
    (   campo_tarea(Campo, Valor, t(D, H, Hs, P, E), t(D1, H1, Hs1, P1, E1))
    ->  true
    ;   error_rrhh(campo_desconocido(Campo))
    ),
    validar_tarea(D1, H1, Hs1, P1, E1),
    retract(tarea(Id, _, _, _, _, _)),
    assertz(tarea(Id, D1, H1, Hs1, P1, E1)).

campo_tarea(descripcion, V, t(_, H, Hs, P, E), t(V, H, Hs, P, E)).
campo_tarea(habilidad,   V, t(D, _, Hs, P, E), t(D, V, Hs, P, E)).
campo_tarea(horas,       V, t(D, H, _, P, E),  t(D, H, V, P, E)).
campo_tarea(prioridad,   V, t(D, H, Hs, _, E), t(D, H, Hs, V, E)).
campo_tarea(estado,      V, t(D, H, Hs, P, _), t(D, H, Hs, P, V)).

validar_tarea(Desc, Habilidad, Horas, Prioridad, Estado) :-
    asegurar(texto_valido(Desc),            descripcion_invalida(Desc)),
    asegurar(texto_valido(Habilidad),       habilidad_invalida(Habilidad)),
    asegurar(numero_positivo(Horas),        horas_invalidas(Horas)),
    asegurar((atom(Prioridad), prioridad_tarea(Prioridad, _)), prioridad_invalida(Prioridad)),
    asegurar((atom(Estado), estado_tarea(Estado)),             estado_invalido(Estado)).

% ---- Consultas de tareas --------------------------------------

tareas_por_estado(Estado, Ids) :-
    findall(Id, tarea(Id, _, _, _, _, Estado), Ids).

%% tareas_pendientes_por_prioridad(-Ids): pendientes, de mayor a menor prioridad.
%% A igual prioridad se conserva el orden de alta (sort/4 es estable).
tareas_pendientes_por_prioridad(Ids) :-
    findall(Peso-Id,
            ( tarea(Id, _, _, _, Prioridad, pendiente),
              prioridad_tarea(Prioridad, Peso) ),
            Pares),
    sort(1, @>=, Pares, Ordenados),
    pairs_values(Ordenados, Ids).
