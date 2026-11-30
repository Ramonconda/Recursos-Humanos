:- encoding(utf8).
%% jerarquia.pl (reglas)
%% Consultas recursivas y CRUD de la jerarquía organizacional (Fase 2, RF-03.4).
%%
%% Depende de:
%%   - datos/empleados.pl  (empleado/6, cargo/4, depto/2)
%%   - datos/jerarquia.pl  (jefe_de/2, regla_aprobacion/3)
%%   - reglas/gestion.pl   (error_rrhh/1, asegurar/2, texto_valido/1, ...)
%%
%% Todas las consultas recursivas llevan una lista de visitados para terminar
%% incluso si la base llegara corrupta con ciclos. La regla de aprobación se
%% lee de regla_aprobacion/3; aquí no se duplican los tipos ni los niveles.
%%
%% Convención de errores: rrhh_error(Motivo). Motivos propios de la jerarquía:
%%   mismo_empleado(Id), nivel_jefe_insuficiente(Emp, Jefe),
%%   ciclo_jerarquia(Emp, Jefe), nivel_incompatible(Objeto, Nivel),
%%   depto_duplicado(Depto), depto_en_uso(Depto, N),
%%   empleado_no_pertenece_a_depto(Emp, Depto), depto_inconsistente(Depto).

% ===============================================================
% Niveles de cargo
% ===============================================================

%% nivel_cargo(+Cargo, -Nivel)
nivel_cargo(Cargo, Nivel) :-
    cargo(Cargo, _, _, Nivel).

%% nivel_empleado(+Emp, -Nivel)
nivel_empleado(Emp, Nivel) :-
    empleado(Emp, _, Cargo, _, _, _),
    nivel_cargo(Cargo, Nivel).

% ===============================================================
% Cierre transitivo: superior/2
% ===============================================================

%% superior(?Superior, ?Empleado)
%% Superior es jefe directo o indirecto de Empleado. La recursión asciende
%% desde Empleado y se detiene al repetir un id (lista de visitados).
superior(Superior, Empleado) :-
    jefe_de(Empleado, Jefe),
    superior_desde(Jefe, [Empleado], Superior).

superior_desde(Jefe, Visitados, Jefe) :-
    \+ memberchk(Jefe, Visitados).
superior_desde(Jefe, Visitados, Superior) :-
    \+ memberchk(Jefe, Visitados),
    jefe_de(Jefe, Siguiente),
    superior_desde(Siguiente, [Jefe|Visitados], Superior).

% ===============================================================
% Subordinados
% ===============================================================

%% subordinados_directos(+Jefe, -Ids)
%% Ids ordenados (sort/2) para que el resultado sea determinista.
subordinados_directos(Jefe, Ids) :-
    findall(Empleado, jefe_de(Empleado, Jefe), Empleados),
    sort(Empleados, Ids).

%% subordinados(+Jefe, -Ids)
%% Todos los descendientes (directos e indirectos), sin duplicados y seguros
%% ante ciclos.
subordinados(Jefe, Ids) :-
    findall(Empleado, subordinado_de(Jefe, Empleado, [Jefe]), Empleados),
    sort(Empleados, Ids).

subordinado_de(Jefe, Empleado, Visitados) :-
    jefe_de(Empleado, Jefe),
    \+ memberchk(Empleado, Visitados).
subordinado_de(Jefe, Empleado, Visitados) :-
    jefe_de(Intermedio, Jefe),
    \+ memberchk(Intermedio, Visitados),
    subordinado_de(Intermedio, Empleado, [Intermedio|Visitados]).

%% tiene_subordinados(+Emp, -N): N > 0 si Emp tiene algún subordinado.
tiene_subordinados(Emp, N) :-
    subordinados(Emp, Ids),
    length(Ids, N),
    N > 0.

% ===============================================================
% Cadena de mando y profundidad
% ===============================================================

%% cadena_de_mando(+Emp, -Lista)
%% Del jefe directo hasta la raíz. Si Emp no existe, falla. Si hay un ciclo,
%% la lista se corta al repetir un id en lugar de entrar en bucle.
cadena_de_mando(Emp, Lista) :-
    empleado(Emp, _, _, _, _, _),
    cadena_de_mando_(Emp, [Emp], Lista).

cadena_de_mando_(Emp, Visitados, Lista) :-
    (   jefe_de(Emp, Jefe),
        \+ memberchk(Jefe, Visitados)
    ->  Lista = [Jefe|Resto],
        cadena_de_mando_(Jefe, [Jefe|Visitados], Resto)
    ;   Lista = []
    ).

%% profundidad(+Emp, -N): distancia hasta la raíz (la raíz tiene 0).
profundidad(Emp, N) :-
    cadena_de_mando(Emp, Cadena),
    length(Cadena, N).

% ===============================================================
% Ancestro común más cercano
% ===============================================================

%% ancestro_comun(+A, +B, -C)
%% C es el superior común más cercano de A y B. Se ordena por distancia a A
%% y se toma el primero; setof/3 elimina duplicados y falla si no hay ninguno.
ancestro_comun(A, B, C) :-
    setof(Dist-C0,
          ( superior(C0, A),
            superior(C0, B),
            distancia_hasta(A, C0, Dist) ),
          [_-C|_]).

distancia_hasta(Desde, Hasta, Dist) :-
    cadena_de_mando(Desde, Cadena),
    nth1(Dist, Cadena, Hasta).

% ===============================================================
% Reglas de aprobación
% ===============================================================

%% puede_aprobar(?Aprobador, ?Solicitante, ?Tipo)
%% Se apoya en regla_aprobacion/3 (datos). Nadie aprueba su propia solicitud.
puede_aprobar(Aprobador, Solicitante, Tipo) :-
    regla_aprobacion(Tipo, Alcance, NivelMinimo),
    Aprobador \== Solicitante,
    empleado(Aprobador, _, _, _, _, _),
    empleado(Solicitante, _, _, _, _, _),
    cumple_alcance(Alcance, Aprobador, Solicitante),
    nivel_empleado(Aprobador, Nivel),
    Nivel >= NivelMinimo.

cumple_alcance(directo, Aprobador, Solicitante) :-
    jefe_de(Solicitante, Aprobador).
cumple_alcance(cadena, Aprobador, Solicitante) :-
    superior(Aprobador, Solicitante).

%% quien_puede_aprobar(+Solicitante, +Tipo, -Ids)
%% Ids en orden de escalamiento (jefe directo primero). Un tipo desconocido
%% produce la lista vacía.
quien_puede_aprobar(Solicitante, Tipo, Ids) :-
    findall(Aprobador,
            ( cadena_de_mando(Solicitante, Cadena),
              member(Aprobador, Cadena),
              puede_aprobar(Aprobador, Solicitante, Tipo) ),
            Ids).

%% aprobador_de_escalamiento(+Solicitante, +Tipo, -Aprobador)
%% Primer eslabón de la cadena que cumple las condiciones.
aprobador_de_escalamiento(Solicitante, Tipo, Aprobador) :-
    cadena_de_mando(Solicitante, Cadena),
    primer_aprobador(Cadena, Solicitante, Tipo, Aprobador).

primer_aprobador([Candidato|Resto], Solicitante, Tipo, Aprobador) :-
    (   puede_aprobar(Candidato, Solicitante, Tipo)
    ->  Aprobador = Candidato
    ;   primer_aprobador(Resto, Solicitante, Tipo, Aprobador)
    ).

%% motivo_no_aprobacion(+Aprobador, +Solicitante, +Tipo, -Motivo)
%% Falla si el aprobador sí puede aprobar. Orden de diagnóstico:
%% mismo empleado, tipo desconocido, no superior, no jefe directo, nivel.
motivo_no_aprobacion(Aprobador, Solicitante, Tipo, Motivo) :-
    (   Aprobador == Solicitante
    ->  Motivo = es_el_mismo
    ;   \+ regla_aprobacion(Tipo, _, _)
    ->  Motivo = tipo_desconocido(Tipo)
    ;   \+ superior(Aprobador, Solicitante)
    ->  Motivo = no_es_superior
    ;   regla_aprobacion(Tipo, directo, _),
        \+ jefe_de(Solicitante, Aprobador)
    ->  Motivo = no_es_jefe_directo
    ;   regla_aprobacion(Tipo, _, NivelMinimo),
        nivel_empleado(Aprobador, Nivel),
        Nivel < NivelMinimo
    ->  Motivo = nivel_insuficiente(Nivel, NivelMinimo)
    ).

% ===============================================================
% CRUD de la jerarquía
% ===============================================================

%% asignar_jefe(+Emp, +Jefe)
%% Reemplaza el jefe anterior. Valida existencia, identidad, ciclo e invariante
%% de nivel antes de escribir.
asignar_jefe(Emp, Jefe) :-
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)),
    asegurar(existe_empleado(Jefe), empleado_inexistente(Jefe)),
    asegurar(Emp \== Jefe, mismo_empleado(Emp)),
    asegurar(\+ superior(Emp, Jefe), ciclo_jerarquia(Emp, Jefe)),
    asegurar(nivel_jefe_valido(Emp, Jefe), nivel_jefe_insuficiente(Emp, Jefe)),
    retractall(jefe_de(Emp, _)),
    assertz(jefe_de(Emp, Jefe)).

nivel_jefe_valido(Emp, Jefe) :-
    nivel_empleado(Emp, NivelEmp),
    nivel_empleado(Jefe, NivelJefe),
    NivelJefe > NivelEmp.

%% quitar_jefe(+Emp): deja a Emp sin jefe directo (idempotente).
quitar_jefe(Emp) :-
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)),
    retractall(jefe_de(Emp, _)).

% ---- Departamentos ---------------------------------------------

%% agregar_depto(+Nombre, +JefeId)
%% Decisión de diseño (huevo y gallina): el jefe debe pertenecer al
%% departamento. Para crear un departamento nuevo con un jefe que aún está en
%% otro, se traslada al empleado al departamento nuevo en la misma operación.
%% Se rechaza si ya es jefe de otro departamento.
agregar_depto(Nombre, Jefe) :-
    asegurar(texto_valido(Nombre), nombre_invalido(Nombre)),
    asegurar(\+ depto(Nombre, _), depto_duplicado(Nombre)),
    asegurar(existe_empleado(Jefe), empleado_inexistente(Jefe)),
    (   depto(Otro, Jefe)
    ->  error_rrhh(jefe_de_departamento(Jefe, Otro))
    ;   true
    ),
    (   empleado(Jefe, _, _, Nombre, _, _)
    ->  true
    ;   empleado(Jefe, N, C, _, S, F),
        retract(empleado(Jefe, _, _, _, _, _)),
        assertz(empleado(Jefe, N, C, Nombre, S, F))
    ),
    assertz(depto(Nombre, Jefe)).

%% eliminar_depto(+Nombre)
%% Decisión de diseño: un departamento siempre tiene un jefe que pertenece a
%% él, así que "no si tiene empleados" se interpreta como "no si tiene
%% empleados además del jefe". Si solo queda el jefe, se disuelve el
%% departamento y se elimina también su ficha (antes se comprueba que no tenga
%% subordinados y que no sea jefe de otro departamento).
eliminar_depto(Nombre) :-
    asegurar((atom(Nombre), depto(Nombre, _)), depto_inexistente(Nombre)),
    depto(Nombre, Jefe),
    asegurar(empleado(Jefe, _, _, Nombre, _, _), depto_inconsistente(Nombre)),
    aggregate_all(count, empleado(_, _, _, Nombre, _, _), Total),
    (   Total > 1
    ->  error_rrhh(depto_en_uso(Nombre, Total))
    ;   (   depto(Otro, Jefe), Otro \== Nombre
        ->  error_rrhh(jefe_de_departamento(Jefe, Otro))
        ;   tiene_subordinados(Jefe, N)
        ->  error_rrhh(tiene_subordinados(Jefe, N))
        ;   retract(depto(Nombre, _)),
            retractall(jefe_de(Jefe, _)),
            retract(empleado(Jefe, _, _, _, _, _))
        )
    ).

%% asignar_jefe_depto(+Depto, +Emp)
%% El nuevo jefe debe pertenecer ya al departamento (invariante existente).
asignar_jefe_depto(Depto, Emp) :-
    asegurar((atom(Depto), depto(Depto, _)), depto_inexistente(Depto)),
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)),
    asegurar(empleado(Emp, _, _, Depto, _, _),
             empleado_no_pertenece_a_depto(Emp, Depto)),
    (   depto(Otro, Emp), Otro \== Depto
    ->  error_rrhh(jefe_de_departamento(Emp, Otro))
    ;   true
    ),
    retract(depto(Depto, _)),
    assertz(depto(Depto, Emp)).

% ===============================================================
% Comprobaciones de nivel para el CRUD de empleados y cargos
% ===============================================================

%% nivel_compatible_con_jefe(+Emp, +CargoNuevo)
nivel_compatible_con_jefe(Emp, CargoNuevo) :-
    (   jefe_de(Emp, Jefe)
    ->  nivel_cargo(CargoNuevo, NivelNuevo),
        nivel_empleado(Jefe, NivelJefe),
        NivelJefe > NivelNuevo
    ;   true
    ).

%% nivel_compatible_con_subordinados(+Emp, +CargoNuevo)
nivel_compatible_con_subordinados(Emp, CargoNuevo) :-
    nivel_cargo(CargoNuevo, NivelNuevo),
    forall(jefe_de(Subordinado, Emp),
           ( nivel_empleado(Subordinado, NivelSubordinado),
             NivelSubordinado < NivelNuevo )).

%% nivel_cargo_compatible(+Cargo, +NivelNuevo)
%% Recorre todas las aristas jefe-subordinado sustituyendo el nivel del cargo
%% modificado cuando aparece en cada lado de la arista.
nivel_cargo_compatible(Cargo, NivelNuevo) :-
    forall(jefe_de(Subordinado, Jefe),
           nivel_arista_compatible(Cargo, NivelNuevo, Subordinado, Jefe)).

nivel_arista_compatible(Cargo, NivelNuevo, Subordinado, Jefe) :-
    nivel_empleado(Jefe, NivelJefe0),
    nivel_empleado(Subordinado, NivelSubordinado0),
    (   empleado(Jefe, _, Cargo, _, _, _)
    ->  NivelJefe = NivelNuevo
    ;   NivelJefe = NivelJefe0
    ),
    (   empleado(Subordinado, _, Cargo, _, _, _)
    ->  NivelSubordinado = NivelNuevo
    ;   NivelSubordinado = NivelSubordinado0
    ),
    NivelJefe > NivelSubordinado.
