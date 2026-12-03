:- encoding(utf8).
%% planificador.pl (reglas)
%% Nucleo del planificador de turnos (Fase 5; RF-02.2, RF-02.5, RF-02.6,
%% RF-02.7 y RF-05.3 parcial).
%%
%% El planificador es PURO (D1): calcula un Plan, lista de
%% asignacion(Emp, Fecha, Turno), sin modificar la base. Los assertz temporales
%% se deshacen siempre con setup_call_cleanup/3, tambien ante excepcion. Solo
%% confirmar_plan/1 y registrar_ausencia_y_replanificar/5 escriben asignaciones.
%%
%% Decisiones de diseno:
%%   - D2: lo ya asignado es intocable. Las asignaciones existentes cuentan para
%%     cobertura, descanso (incluida la semana anterior y la siguiente) y horas
%%     semanales; el planificador solo anade lo que falta.
%%   - D3: cobertura_requerida(Depto, Turno, Min) se exige los siete dias. Un
%%     slot es (Depto, Fecha, Turno); Faltan = max(0, Min - Cubiertos), donde
%%     Cubiertos cuenta asignaciones de empleados cuyo departamento actual es
%%     Depto. Se asignan exactamente Faltan personas: nunca hay sobredotacion.
%%   - D4: las restricciones duras son las de la Fase 4. Todo plan se verifica
%%     con verificar_plan/2 y, si discrepa, se lanza
%%     rrhh_error(plan_inconsistente(Violaciones)).
%%   - D5: Semana es cualquier fecha; se normaliza con inicio_semana/2.
%%   - D7: preferencia(Emp, Turno, Peso) es solo un desempate.
%%   - Salidas planas, ordenadas y deterministas (D12): Plan por
%%     (Fecha, hora de inicio del turno, Emp); Huecos por (Fecha, hora, Depto).
%%
%% Motivos de error propios: plan_invalido(Plan), opciones_invalidas(Opciones),
%% opcion_invalida(Opcion), slot_invalido(Slot), planificacion_excedida(Limite),
%% plan_inconsistente(Violaciones).
%%   (Ademas reutiliza empleado_inexistente/1, depto_inexistente/1,
%%   fecha_invalida/1, turno_inexistente/1, rango_invalido/2 y los motivos de
%%   agregar_asignacion/3 y agregar_ausencia/4.)
%%
%% Depende de:
%%   - datos/empleados.pl, datos/turnos.pl, datos/ausencias.pl
%%   - reglas/gestion.pl         (asegurar/2, validadores, empleados_de_depto/2)
%%   - reglas/fechas.pl          (sumar_dias/3, inicio_semana/2)
%%   - reglas/turnos.pl          (duracion_turno/2, intervalo_turno/4,
%%                                horas_asignadas/3, peso_preferencia/3,
%%                                agregar_asignacion/3)
%%   - reglas/ausencias.pl       (agregar_ausencia/4)
%%   - reglas/restricciones.pl   (puede_asignarse/3, motivos_rechazo/4)

% ===============================================================
% Utilidades de semanas, slots y opciones
% ===============================================================

%% normalizar_semana(+Semana, -Lunes)
%% D5. Valida la fecha y devuelve el lunes de su semana.
normalizar_semana(Semana, Lunes) :-
    asegurar(fecha_valida(Semana), fecha_invalida(Semana)),
    inicio_semana(Semana, Lunes).

%% fecha_de_semana(+Lunes, -Fecha)
fecha_de_semana(Lunes, Fecha) :-
    between(0, 6, Desplazamiento),
    sumar_dias(Lunes, Desplazamiento, Fecha).

%% validar_slot_consulta(+Depto, +Fecha, +Turno)
validar_slot_consulta(Depto, Fecha, Turno) :-
    asegurar((atom(Depto), depto(Depto, _)), depto_inexistente(Depto)),
    asegurar(fecha_valida(Fecha), fecha_invalida(Fecha)),
    asegurar((atom(Turno), turno(Turno, _, _, _)),
             turno_inexistente(Turno)).

%% opcion(+Opciones, +Nombre, -Valor, +Defecto)
%% Busca Nombre(Valor) en la lista de opciones; si no esta usa Defecto.
opcion(Opciones, Nombre, Valor, Defecto) :-
    (   member(Opcion, Opciones),
        compound(Opcion),
        functor(Opcion, Nombre, 1),
        arg(1, Opcion, V)
    ->  Valor = V
    ;   Valor = Defecto
    ).

tiene_opcion(Opciones, Nombre) :-
    member(Opcion, Opciones),
    compound(Opcion),
    functor(Opcion, Nombre, 1).

%% normalizar_slot(+Slot, -slot(Depto, Fecha, Turno))
%% Acepta slot(D, F, T) y D-F-T (D12/D11).
normalizar_slot(slot(Depto, Fecha, Turno), slot(Depto, Fecha, Turno)) :-
    !,
    validar_slot_consulta(Depto, Fecha, Turno).
normalizar_slot(Depto-Fecha-Turno, slot(Depto, Fecha, Turno)) :-
    !,
    validar_slot_consulta(Depto, Fecha, Turno).
normalizar_slot(Slot, _) :-
    error_rrhh(slot_invalido(Slot)).

necesidad_a_slot(necesidad(Depto, Fecha, Turno, Faltan),
                 slot(Depto, Fecha, Turno, Faltan)).

slot_esta_pedido(slot(Depto, Fecha, Turno, _), Pedidos) :-
    memberchk(slot(Depto, Fecha, Turno), Pedidos).

%% slots_planificados(+Semana, +Opciones, -Slots)
%% Slots necesarios de la semana (Faltan > 0), filtrados por slots(Lista) si
%% la opcion esta presente. Cada slot es slot(Depto, Fecha, Turno, Faltan).
slots_planificados(Semana, Opciones, Slots) :-
    necesidades_semana(Semana, Necesidades0),
    maplist(necesidad_a_slot, Necesidades0, Necesidades),
    (   tiene_opcion(Opciones, slots)
    ->  opcion(Opciones, slots, Lista, []),
        (   is_list(Lista)
        ->  true
        ;   error_rrhh(opcion_invalida(slots(Lista)))
        ),
        maplist(normalizar_slot, Lista, Pedidos0),
        sort(Pedidos0, Pedidos),
        include(slot_esta_pedido_closure(Pedidos), Necesidades, Slots)
    ;   Slots = Necesidades
    ).

slot_esta_pedido_closure(Pedidos, Slot) :-
    slot_esta_pedido(Slot, Pedidos).

% ===============================================================
% Necesidades y candidatos
% ===============================================================

%% necesidades_semana(+Semana, -Necesidades)
%% [necesidad(Depto, Fecha, Turno, Faltan), ...] con Faltan > 0, ordenada por
%% (Fecha, hora de inicio, Depto) (D12). [] si todo esta cubierto.
necesidades_semana(Semana0, Necesidades) :-
    normalizar_semana(Semana0, Semana),
    findall(Clave-Necesidad,
            ( fecha_de_semana(Semana, Fecha),
              cobertura_requerida(Depto, Turno, Min),
              turno(Turno, Hora, _, _),
              cubiertos_slot(Depto, Fecha, Turno, Cubiertos),
              Faltan is max(0, Min - Cubiertos),
              Faltan > 0,
              Clave = Fecha-Hora-Depto,
              Necesidad = necesidad(Depto, Fecha, Turno, Faltan)
            ),
            Pares),
    keysort(Pares, Ordenados),
    extraer_segundo(Ordenados, Necesidades).

%% cubiertos_slot(+Depto, +Fecha, +Turno, -N)
%% D3: solo cuentan empleados cuyo departamento actual es Depto.
cubiertos_slot(Depto, Fecha, Turno, N) :-
    aggregate_all(count,
                  ( asignacion(Emp, Fecha, Turno),
                    empleado(Emp, _, _, Depto, _, _) ),
                  N).

%% candidatos(+Depto, +Fecha, +Turno, -Empleados)
%% Empleados del depto que pueden asignarse en el estado actual, ordenados por
%% preferencia (mayor primero), horas de la semana (menor primero) e id (D6).
candidatos(Depto, Fecha, Turno, Empleados) :-
    validar_slot_consulta(Depto, Fecha, Turno),
    inicio_semana(Fecha, Semana),
    findall(Clave-Emp,
            ( empleado(Emp, _, _, Depto, _, _),
              puede_asignarse(Emp, Fecha, Turno),
              peso_preferencia(Emp, Turno, Peso),
              Negada is -Peso,
              horas_asignadas(Emp, Semana, Horas),
              Clave = Negada-Horas-Emp
            ),
            Pares),
    keysort(Pares, Ordenados),
    extraer_segundo(Ordenados, Empleados).

%% explicar_hueco(+Depto, +Fecha, +Turno, -Explicaciones)
%% [Emp-Motivos, ...] para cada empleado del depto que no puede cubrir el slot
%% (RF-02.7), ordenado por id. [] si todos pueden.
explicar_hueco(Depto, Fecha, Turno, Explicaciones) :-
    validar_slot_consulta(Depto, Fecha, Turno),
    findall(Emp-Motivos,
            ( empleado(Emp, _, _, Depto, _, _),
              \+ puede_asignarse(Emp, Fecha, Turno),
              motivos_rechazo(Emp, Fecha, Turno, Motivos)
            ),
            Pares),
    keysort(Pares, Explicaciones).

% ===============================================================
% Verificacion y confirmacion de planes
% ===============================================================

%% verificar_plan(+Plan, -Violaciones)
%% D9. Comprueba un plan contra el motor de la Fase 4 sin dejar rastro. El plan
%% se evalua SOBRE las asignaciones que ya hay en la base (que son fijas, D2),
%% igual que haria confirmar_plan/1: cada asignacion nueva se comprueba con
%% motivos_rechazo/4 contra la base y contra las asignaciones anteriores del
%% propio plan, y despues se anade temporalmente. Una asignacion del plan que ya
%% esta en la base (y que no repite otra del propio plan) se da por buena sin
%% compararla consigo misma. Asi verificar_plan/2 y confirmar_plan/1 nunca se
%% contradicen. Violaciones = [violacion(Emp, Fecha, Turno, Motivos), ...].
verificar_plan(Plan, Violaciones) :-
    (   is_list(Plan)
    ->  true
    ;   error_rrhh(plan_invalido(Plan))
    ),
    validar_estructura_plan(Plan),
    guardar_asignaciones(Guardadas),
    setup_call_cleanup(
        true,
        verificar_plan_1(Plan, [], Violaciones),
        restaurar_asignaciones(Guardadas)).

verificar_plan_1([], _, []).
verificar_plan_1([Asignacion|Resto], Vistas, Violaciones) :-
    Asignacion = asignacion(Emp, Fecha, Turno),
    (   \+ memberchk(Asignacion, Vistas),
        call(Asignacion)
    ->  Violaciones = Violaciones1
    ;   motivos_rechazo(Emp, Fecha, Turno, Motivos),
        (   Motivos == []
        ->  Violaciones = Violaciones1
        ;   Violaciones = [violacion(Emp, Fecha, Turno, Motivos)|Violaciones1]
        ),
        assertz(Asignacion)
    ),
    verificar_plan_1(Resto, [Asignacion|Vistas], Violaciones1).

validar_estructura_plan([]).
validar_estructura_plan([asignacion(Emp, Fecha, Turno)|Resto]) :-
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)),
    asegurar(fecha_valida(Fecha), fecha_invalida(Fecha)),
    asegurar((atom(Turno), turno(Turno, _, _, _)),
             turno_inexistente(Turno)),
    validar_estructura_plan(Resto).
validar_estructura_plan([Otro|_]) :-
    error_rrhh(plan_invalido(Otro)).

%% confirmar_plan(+Plan)
%% D1/D9. Anade el plan con agregar_asignacion/3 de forma atomica: si una
%% asignacion se rechaza se deshacen las anteriores y se relanza el error.
confirmar_plan(Plan) :-
    (   is_list(Plan)
    ->  true
    ;   error_rrhh(plan_invalido(Plan))
    ),
    validar_estructura_plan(Plan),
    confirmar_plan_1(Plan, []).

confirmar_plan_1([], _).
confirmar_plan_1([Asignacion|Resto], Hechas) :-
    Asignacion = asignacion(Emp, Fecha, Turno),
    catch(agregar_asignacion(Emp, Fecha, Turno),
          Error,
          ( retirar_lista(Hechas), throw(Error) )),
    confirmar_plan_1(Resto, [Asignacion|Hechas]).

%% verificar_plan_generado(+Plan)
%% D4: verifica el plan generado contra el motor de la Fase 4, teniendo en cuenta
%% las asignaciones existentes (que el planificador trata como fijas). Si hay
%% violaciones, falla con plan_inconsistente/1.
verificar_plan_generado(Plan) :-
    verificar_plan(Plan, Violaciones),
    (   Violaciones == []
    ->  true
    ;   error_rrhh(plan_inconsistente(Violaciones))
    ).

% ===============================================================
% Planificador por backtracking (D14)
% ===============================================================

%% planificar_backtracking(+Semana, -Plan)
%% Version estricta con opciones por defecto.
planificar_backtracking(Semana, Plan) :-
    planificar_backtracking(Semana, [], Plan).

%% planificar_backtracking(+Semana, +Opciones, -Plan)
%% Opciones: slots(Lista), limite_inferencias(N) (por defecto 2000000).
%% Plan completo o fallo; si se excede el limite lanza planificacion_excedida/1.
planificar_backtracking(Semana0, Opciones, Plan) :-
    (   is_list(Opciones)
    ->  true
    ;   error_rrhh(opciones_invalidas(Opciones))
    ),
    normalizar_semana(Semana0, Semana),
    slots_planificados(Semana, Opciones, Slots),
    slots_alcanzables(Slots),
    plazas_de_slots(Slots, Plazas),
    opcion(Opciones, limite_inferencias, Limite, 2000000),
    guardar_asignaciones(Snap),
    setup_call_cleanup(
        true,
        con_limite_inferencias(
            Limite,
            resolver_plazas(Plazas, Semana, [], Plan0)),
        restaurar_asignaciones(Snap)),
    verificar_plan_generado(Plan0),
    ordenar_plan(Plan0, Plan).

%% slots_alcanzables(+Slots)
%% Poda previa barata y exacta: un slot no puede pedir mas personas distintas
%% que empleados tiene su departamento. Si alguno lo hace no existe plan
%% completo, y se falla antes de expandir las plazas (una cobertura desmesurada
%% agotaria la pila al expandirlas).
slots_alcanzables(Slots) :-
    forall(member(slot(Depto, _, _, Faltan), Slots),
           (   empleados_de_depto(Depto, Empleados),
               length(Empleados, N),
               Faltan =< N
           )).

%% plazas_de_slots(+Slots, -Plazas): expande cada slot en Faltan plazas.
plazas_de_slots(Slots, Plazas) :-
    findall(plaza(Depto, Fecha, Turno),
            ( member(slot(Depto, Fecha, Turno, Faltan), Slots),
              between(1, Faltan, _)
            ),
            Plazas).

%% resolver_plazas(+Plazas, +Semana, +Acumuladas, -Plan)
%% Backtracking cronologico con forward-checking global. En cada nodo se
%% calculan una sola vez los candidatos de todas las plazas, se comprueba que
%% exista un emparejamiento plaza-empleado con las capacidades restantes y se
%% elige la plaza cronologicamente anterior (desempate por numero de candidatos,
%% hora y departamento). Los valores se ordenan por flexibilidad restante.
resolver_plazas([], _, Acumuladas, Plan) :-
    reverse(Acumuladas, Plan).

resolver_plazas(Plazas, Semana, Acumuladas, Plan) :-
    pares_candidatos(Plazas, Pares),
    poda_global(Pares, Semana),
    Pares = [Plaza-Candidatos|RestoPares],
    Candidatos = [_|_],
    Plaza = plaza(_, Fecha, Turno),
    plazas_de_pares(RestoPares, RestoPlazas),
    ordenar_por_flexibilidad(Candidatos, RestoPares, Ordenados),
    member(Emp, Ordenados),
    Asignacion = asignacion(Emp, Fecha, Turno),
    assertz(Asignacion),
    (   resolver_plazas(RestoPlazas, Semana, [Asignacion|Acumuladas], Plan)
    ->  true
    ;   retract(Asignacion),
        fail
    ).

%% ordenar_por_flexibilidad(+Candidatos, +RestoPares, -Ordenados)
%% Heuristica de valor: primero el candidato con menos plazas restantes en las
%% que aun aparece, para reservar a los empleados flexibles. Empata por el
%% orden original de candidatos/4 (D6).
ordenar_por_flexibilidad(Candidatos, RestoPares, Ordenados) :-
    findall(Flexibilidad-Posicion-Emp,
            ( nth1(Posicion, Candidatos, Emp),
              flexibilidad_restante(Emp, RestoPares, Flexibilidad)
            ),
            Pares),
    keysort(Pares, ParesOrdenados),
    extraer_tercero(ParesOrdenados, Ordenados).

flexibilidad_restante(Emp, RestoPares, Flexibilidad) :-
    aggregate_all(count,
                  ( member(_-Candidatos, RestoPares),
                    memberchk(Emp, Candidatos)
                  ),
                  Flexibilidad).

extraer_tercero([], []).
extraer_tercero([_-_-Valor|Pares], [Valor|Valores]) :-
    extraer_tercero(Pares, Valores).

%% pares_candidatos(+Plazas, -Pares)
%% [Plaza-Candidatos, ...] ordenado por fecha, numero de candidatos, hora de
%% inicio y departamento (D12). Cada candidato se calcula una sola vez por nodo.
pares_candidatos(Plazas, Pares) :-
    findall(Clave-Plaza-Candidatos,
            ( member(Plaza, Plazas),
              Plaza = plaza(Depto, Fecha, Turno),
              turno(Turno, Hora, _, _),
              candidatos(Depto, Fecha, Turno, Candidatos),
              length(Candidatos, Numero),
              Clave = [Fecha, Numero, Hora, Depto]
            ),
            Pares0),
    keysort(Pares0, Ordenados),
    extraer_pares_candidatos(Ordenados, Pares).

extraer_pares_candidatos([], []).
extraer_pares_candidatos([_-Plaza-Candidatos|Pares],
                         [Plaza-Candidatos|Resto]) :-
    extraer_pares_candidatos(Pares, Resto).

plazas_de_pares([], []).
plazas_de_pares([Plaza-_|Pares], [Plaza|Plazas]) :-
    plazas_de_pares(Pares, Plazas).

%% poda_global(+Pares, +Semana)
%% Forward-checking necesario: (a) ninguna plaza sin candidatos; (b) para cada
%% slot hay al menos tantos candidatos distintos como plazas; (c) existe un
%% emparejamiento de todas las plazas con empleados que respete las horas
%% semanales que les quedan. Si no, no hay plan completo por esta rama.
poda_global(Pares, Semana) :-
    forall(member(_-Candidatos, Pares), Candidatos \== []),
    poda_por_slot_pares(Pares),
    capacidades_restantes(Pares, Semana, Capacidades),
    nodos_de_capacidades(Capacidades, Nodos),
    once(matching_plazas(Pares, Pares, Nodos)).

poda_por_slot_pares(Pares) :-
    findall(plaza(Depto, Fecha, Turno),
            member(plaza(Depto, Fecha, Turno)-_, Pares),
            Todas),
    sort(Todas, SlotsUnicos),
    forall(member(plaza(Depto, Fecha, Turno), SlotsUnicos),
           (   aggregate_all(count,
                             member(plaza(Depto, Fecha, Turno)-_, Pares),
                             Pendientes),
               memberchk(plaza(Depto, Fecha, Turno)-Candidatos, Pares),
               length(Candidatos, Disponibles),
               Disponibles >= Pendientes
           )).

%% capacidades_restantes(+Pares, +Semana, -Capacidades)
%% [Emp-MaxPlazas, ...]: cota superior de plazas adicionales que cada empleado
%% podria cubrir segun sus horas restantes y la duracion minima de las plazas
%% que aun le admiten.
capacidades_restantes(Pares, Semana, Capacidades) :-
    findall(Emp,
            ( member(_-Candidatos, Pares),
              member(Emp, Candidatos)
            ),
            Emps0),
    sort(Emps0, Empleados),
    findall(Emp-Capacidad,
            ( member(Emp, Empleados),
              capacidad_restante(Emp, Pares, Semana, Capacidad)
            ),
            Capacidades).

capacidad_restante(Emp, Pares, Semana, Capacidad) :-
    findall(Duracion,
            ( member(Plaza-Candidatos, Pares),
              memberchk(Emp, Candidatos),
              Plaza = plaza(_, _, Turno),
              duracion_turno(Turno, Duracion)
            ),
            Duraciones),
    (   Duraciones == []
    ->  Capacidad = 0
    ;   min_list(Duraciones, Minima),
        max_horas_semanales(Emp, Maximo),
        horas_asignadas(Emp, Semana, Actuales),
        Restantes is Maximo - Actuales,
        PorHoras is floor(Restantes / Minima),
        capacidad_por_descanso(Emp, Pares, Semana, PorDescanso),
        Capacidad is max(0, min(PorHoras, PorDescanso))
    ).

%% capacidad_por_descanso(+Emp, +Pares, +Semana, -Maximo)
%% Maximo de plazas adicionales que el empleado podria cubrir respetando un
%% turno por dia y el descanso minimo entre dias consecutivos. Se calcula con
%% una DP sobre los siete dias; es una cota superior porque ignora que otras
%% plazas puedan necesitar a otros empleados.
capacidad_por_descanso(Emp, Pares, Semana, Maximo) :-
    shifts_por_dia(Emp, Pares, Semana, Mapa),
    minimo_descanso(Emp, Minimo),
    dp_descanso(Mapa, Minimo, Maximo).

%% shifts_por_dia(+Emp, +Pares, +Semana, -Mapa)
%% [Dia-[Hora-Turno, ...], ...] con los turnos que el empleado aun puede hacer
%% cada dia (ya filtrados por puede_asignarse/3).
shifts_por_dia(Emp, Pares, Semana, Mapa) :-
    findall([Dia, Hora, Turno]-Turno,
            ( member(Plaza-Candidatos, Pares),
              memberchk(Emp, Candidatos),
              Plaza = plaza(_, Fecha, Turno),
              dias_entre(Semana, Fecha, Desplazamiento),
              Dia is Desplazamiento + 1,
              turno(Turno, Hora, _, _)
            ),
            Pares0),
    keysort(Pares0, Ordenados),
    agrupar_dias(Ordenados, Mapa).

agrupar_dias([], []).
agrupar_dias([Clave-Turno|Pares], [Dia-Turnos|Mapa]) :-
    Clave = [Dia|_],
    mismos_dias(Dia, Pares, Turnos0, Resto),
    Turnos = [Turno|Turnos0],
    agrupar_dias(Resto, Mapa).

mismos_dias(Dia, [Clave-Turno|Pares], [Turno|Turnos], Resto) :-
    Clave = [Dia|_],
    !,
    mismos_dias(Dia, Pares, Turnos, Resto).
mismos_dias(_, Pares, [], Pares).

%% dp_descanso(+Mapa, +Minimo, -Maximo)
%% DP bottom-up sobre los siete dias. El estado es TurnoPrevio-Cantidad; solo
%% hay cuatro estados por dia (none, manana, tarde, noche), no 4^7 caminos.
dp_descanso(Mapa, Minimo, Maximo) :-
    dp_dias(Mapa, 1, [none-0], Minimo, Finales),
    max_pares(Finales, Maximo).

dp_dias(_, Dia, Estados, _, Estados) :-
    Dia > 7,
    !.
dp_dias(Mapa, Dia, Estados, Minimo, Finales) :-
    (   memberchk(Dia-Shifts, Mapa)
    ->  true
    ;   Shifts = []
    ),
    findall(Siguiente-Cantidad1,
            ( member(Previo-Cantidad, Estados),
              opcion_dia(Shifts, Previo, Minimo, Siguiente, Suma),
              Cantidad1 is Cantidad + Suma
            ),
            Nuevos0),
    msort(Nuevos0, Nuevos1),
    agrupar_max(Nuevos1, Nuevos),
    Dia1 is Dia + 1,
    dp_dias(Mapa, Dia1, Nuevos, Minimo, Finales).

agrupar_max([], []).
agrupar_max([Previo-Cantidad|Pares], [Previo-Maximo|Resto]) :-
    mismos_previos(Previo, Pares, Cantidades, Resto0),
    max_list([Cantidad|Cantidades], Maximo),
    agrupar_max(Resto0, Resto).

mismos_previos(Previo, [Previo-Cantidad|Pares], [Cantidad|Cantidades], Resto) :-
    !,
    mismos_previos(Previo, Pares, Cantidades, Resto).
mismos_previos(_, Pares, [], Pares).

max_pares([], 0).
max_pares([_-Cantidad|Pares], Maximo) :-
    max_pares(Pares, Resto),
    Maximo is max(Cantidad, Resto).

opcion_dia(_, _, _, none, 0).
opcion_dia(Shifts, Previo, Minimo, Turno, 1) :-
    member(Turno, Shifts),
    transicion_descanso(Previo, Turno, Minimo).

transicion_descanso(none, _, _) :-
    !.
transicion_descanso(Previo, Turno, Minimo) :-
    turno(Previo, HoraPrevio, _, _),
    duracion_turno(Previo, DuracionPrevio),
    turno(Turno, HoraTurno, _, _),
    Hueco is 24 + HoraTurno - HoraPrevio - DuracionPrevio,
    Hueco >= Minimo.

%% nodos_de_capacidades(+Capacidades, -Nodos)
%% Expande cada empleado en tantos nodos como plazas adicionales admite.
nodos_de_capacidades([], []).
nodos_de_capacidades([Emp-Capacidad|Capacidades], Nodos) :-
    findall(Emp-K, between(1, Capacidad, K), NodosEmp),
    append(NodosEmp, NodosResto, Nodos),
    nodos_de_capacidades(Capacidades, NodosResto).

%% matching_plazas(+Pendientes, +Todas, +Nodos)
%% Kuhn con capacidades: cada plaza debe quedar emparejada con un nodo de un
%% empleado candidato. Es una relajacion (no mira descansos futuros), pero poda
%% todas las ramas en las que ya no quedan horas suficientes. Cada aumento toma
%% un unico camino de aumento (suficiente para Kuhn), de modo que probar que no
%% hay emparejamiento es polinomico.
matching_plazas(Pendientes, Todas, Nodos) :-
    matching_plazas_1(Pendientes, Todas, Nodos, [], _).

matching_plazas_1([], _, _, Matching, Matching).
matching_plazas_1([Plaza-Candidatos|Pares], Todas, Nodos, Matching, MatchingOut) :-
    nb_setval(matching_visitados, []),
    once(aumentar(Plaza, Candidatos, Nodos, Todas, Matching, Matching1)),
    matching_plazas_1(Pares, Todas, Nodos, Matching1, MatchingOut).

aumentar(Plaza, Candidatos, Nodos, Todas, Matching, MatchingOut) :-
    member(Nodo, Nodos),
    Nodo = Emp-_,
    memberchk(Emp, Candidatos),
    \+ nodo_visitado(Nodo),
    marcar_visitado(Nodo),
    (   select(Nodo-Plaza0, Matching, RestoMatching)
    ->  memberchk(Plaza0-Candidatos0, Todas),
        aumentar(Plaza0, Candidatos0, Nodos, Todas,
                 RestoMatching, RestoMatching1),
        MatchingOut = [Nodo-Plaza|RestoMatching1]
    ;   MatchingOut = [Nodo-Plaza|Matching]
    ).

nodo_visitado(Nodo) :-
    nb_getval(matching_visitados, Visitados),
    memberchk(Nodo, Visitados).

marcar_visitado(Nodo) :-
    nb_getval(matching_visitados, Visitados),
    nb_setval(matching_visitados, [Nodo|Visitados]).

%% con_limite_inferencias(+Limite, :Meta)
%% SWI devuelve `!` cuando Meta tiene exito determinista, `true` cuando deja
%% puntos de eleccion y `inference_limit_exceeded` al agotar el limite.
con_limite_inferencias(Limite, Meta) :-
    call_with_inference_limit(Meta, Limite, Resultado),
    (   Resultado == inference_limit_exceeded
    ->  error_rrhh(planificacion_excedida(Limite))
    ;   true
    ).

% ===============================================================
% Violaciones evitadas (D8)
% ===============================================================

%% violaciones_evitadas(+Semana, +Plan, -Conteo)
%% Aplica el Plan temporalmente y cuenta, por causa, las razones por las que
%% cada celda no asignada de la semana no podria cubrirse. Incluye las siete
%% causas con N = 0. Un conflicto del mismo dia cuenta solo como ya_asignado
%% (no suma tambien el descanso de ese mismo dia).
violaciones_evitadas(Semana0, Plan, Conteo) :-
    normalizar_semana(Semana0, Semana),
    (   is_list(Plan)
    ->  true
    ;   error_rrhh(plan_invalido(Plan))
    ),
    validar_estructura_plan(Plan),
    anadir_plan_temporal(Plan, Anadidas),
    setup_call_cleanup(
        true,
        contar_violaciones(Semana, Conteo),
        retirar_lista(Anadidas)).

anadir_plan_temporal([], []).
anadir_plan_temporal([Asignacion|Resto], Anadidas) :-
    (   call(Asignacion)
    ->  Anadidas = Anadidas1
    ;   assertz(Asignacion),
        Anadidas = [Asignacion|Anadidas1]
    ),
    anadir_plan_temporal(Resto, Anadidas1).

contar_violaciones(Semana, Conteo) :-
    causas(Causas),
    findall(Motivo,
            ( departamento_con_cobertura(Depto),
              empleado(Emp, _, _, Depto, _, _),
              fecha_de_semana(Semana, Fecha),
              turno_con_cobertura(Depto, Turno),
              \+ asignacion(Emp, Fecha, Turno),
              motivos_rechazo(Emp, Fecha, Turno, Motivos),
              filtrar_conflicto_unico(Fecha, Motivos, Filtrados),
              member(Motivo, Filtrados)
            ),
            Motivos),
    maplist(causa_conteo(Motivos), Causas, Conteo).

departamento_con_cobertura(Depto) :-
    cobertura_requerida(Depto, _, _),
    !.

turno_con_cobertura(Depto, Turno) :-
    cobertura_requerida(Depto, Turno, _),
    !.

causas([ausente, no_disponible, certificacion_faltante, certificacion_vencida,
        descanso_insuficiente, limite_semanal, ya_asignado]).

causa_conteo(Motivos, Causa, Causa-N) :-
    include(es_causa(Causa), Motivos, DeCausa),
    length(DeCausa, N).

es_causa(Causa, Motivo) :-
    functor(Motivo, Causa, _).

%% filtrar_conflicto_unico(+Fecha, +Motivos, -Filtrados)
%% D8: con ya_asignado, descarta los descansos que apuntan a una asignacion del
%% mismo dia; el resto de descansos (otro dia) si cuenta.
filtrar_conflicto_unico(Fecha, Motivos, Filtrados) :-
    (   memberchk(ya_asignado(_), Motivos)
    ->  exclude(descanso_en_fecha(Fecha), Motivos, Filtrados)
    ;   Filtrados = Motivos
    ).

descanso_en_fecha(Fecha, descanso_insuficiente(OtraFecha, _, _, _)) :-
    OtraFecha == Fecha.

% ===============================================================
% Replanificacion (D10)
% ===============================================================

%% asignaciones_afectadas(+Emp, +Ini, +Fin, -Afectadas)
%% Asignaciones del empleado que incumplirian ausente(_) con una ausencia en
%% [Ini, Fin], incluido el turno nocturno que empieza la vispera.
asignaciones_afectadas(Emp, Ini, Fin, Afectadas) :-
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)),
    asegurar(fecha_valida(Ini), fecha_invalida(Ini)),
    asegurar(fecha_valida(Fin), fecha_invalida(Fin)),
    asegurar(Ini @=< Fin, rango_invalido(Ini, Fin)),
    findall(Asignacion,
            ( asignacion(Emp, Fecha, Turno),
              afecta_ausencia(Fecha, Turno, Ini, Fin),
              Asignacion = asignacion(Emp, Fecha, Turno)
            ),
            Afectadas0),
    ordenar_asignaciones(Afectadas0, Afectadas).

afecta_ausencia(Fecha, _Turno, Ini, Fin) :-
    fecha_en_rango(Fecha, Ini, Fin).
afecta_ausencia(Fecha, Turno, Ini, Fin) :-
    fecha_fin_turno(Fecha, Turno, FinTurno),
    FinTurno \== Fecha,
    fecha_en_rango(FinTurno, Ini, Fin).

fecha_en_rango(Fecha, Ini, Fin) :-
    Fecha @>= Ini,
    Fecha @=< Fin.

%% registrar_ausencia_y_replanificar(+Emp, +Tipo, +Ini, +Fin, -Resultado)
%% D10. Anade la ausencia, retira solo las asignaciones afectadas, planifica los
%% slots vacantes y confirma. Atomica: ante cualquier error restaura la base,
%% incluida la ausencia.
registrar_ausencia_y_replanificar(Emp, Tipo, Ini, Fin, Resultado) :-
    guardar_replan(Snap),
    catch(replanificar_1(Emp, Tipo, Ini, Fin, Resultado),
          Error,
          ( restaurar_replan(Snap),
            throw(Error) )).

replanificar_1(Emp, Tipo, Ini, Fin, Resultado) :-
    agregar_ausencia(Emp, Tipo, Ini, Fin),
    asignaciones_afectadas(Emp, Ini, Fin, Afectadas),
    retirar_lista(Afectadas),
    slots_de_asignaciones(Afectadas, Slots0),
    sort(Slots0, Slots),
    agrupar_slots_por_semana(Slots, Grupos),
    planificar_huecos(Grupos, Nuevas0, Huecos0),
    ordenar_plan(Nuevas0, Nuevas),
    ordenar_huecos(Huecos0, Huecos),
    Resultado = replanificacion(Afectadas, Nuevas, Huecos).

slots_de_asignaciones([], []).
slots_de_asignaciones([asignacion(Emp, Fecha, Turno)|Resto],
                      [slot(Depto, Fecha, Turno)|Slots]) :-
    empleado(Emp, _, _, Depto, _, _),
    slots_de_asignaciones(Resto, Slots).

%% agrupar_slots_por_semana(+Slots, -Grupos): Grupos es [Semana-Slots, ...]
%% ordenado por semana.
agrupar_slots_por_semana([], []).
agrupar_slots_por_semana(Slots, Grupos) :-
    findall(Semana-Slot,
            ( member(Slot, Slots),
              Slot = slot(_, Fecha, _),
              inicio_semana(Fecha, Semana)
            ),
            Pares),
    keysort(Pares, Ordenados),
    agrupar_pares(Ordenados, Grupos).

agrupar_pares([], []).
agrupar_pares([Semana-Slot|Pares], [Semana-Slots|Grupos]) :-
    mismos_pares(Semana, Pares, Slots0, Resto),
    Slots = [Slot|Slots0],
    agrupar_pares(Resto, Grupos).

mismos_pares(Semana, [Semana-Slot|Pares], [Slot|Slots], Resto) :-
    !,
    mismos_pares(Semana, Pares, Slots, Resto).
mismos_pares(_, Pares, [], Pares).

planificar_huecos([], [], []).
planificar_huecos([Semana-Slots|Grupos], Nuevas, Huecos) :-
    planificar_clpfd(Semana, [slots(Slots)], PlanSemana, HuecosSemana),
    confirmar_plan(PlanSemana),
    planificar_huecos(Grupos, Nuevas1, Huecos1),
    append(PlanSemana, Nuevas1, Nuevas),
    append(HuecosSemana, Huecos1, Huecos).

% ===============================================================
% Utilidades de orden y estado temporal
% ===============================================================

ordenar_plan(Plan0, Plan) :-
    findall(Clave-Asignacion,
            ( member(Asignacion, Plan0),
              Asignacion = asignacion(Emp, Fecha, Turno),
              turno(Turno, Hora, _, _),
              Clave = Fecha-Hora-Emp
            ),
            Pares),
    keysort(Pares, Ordenados),
    extraer_segundo(Ordenados, Plan).

ordenar_asignaciones(Asignaciones0, Asignaciones) :-
    findall(Clave-Asignacion,
            ( member(Asignacion, Asignaciones0),
              Asignacion = asignacion(Emp, Fecha, Turno),
              turno(Turno, Hora, _, _),
              Clave = Fecha-Hora-Emp
            ),
            Pares),
    keysort(Pares, Ordenados),
    extraer_segundo(Ordenados, Asignaciones).

ordenar_huecos(Huecos0, Huecos) :-
    findall(Clave-Hueco,
            ( member(Hueco, Huecos0),
              Hueco = hueco(Depto, Fecha, Turno, _),
              turno(Turno, Hora, _, _),
              Clave = Fecha-Hora-Depto
            ),
            Pares),
    keysort(Pares, Ordenados),
    extraer_segundo(Ordenados, Huecos).

extraer_segundo([], []).
extraer_segundo([_-Valor|Pares], [Valor|Valores]) :-
    extraer_segundo(Pares, Valores).

guardar_asignaciones(snap_asigs(Asignaciones)) :-
    findall(asignacion(Emp, Fecha, Turno),
            asignacion(Emp, Fecha, Turno),
            Asignaciones).

restaurar_asignaciones(snap_asigs(Asignaciones)) :-
    retractall(asignacion(_, _, _)),
    maplist(assertz, Asignaciones).

retirar_lista([]).
retirar_lista([Hecho|Hechos]) :-
    retractall(Hecho),
    retirar_lista(Hechos).

guardar_replan(snap_replan(Asignaciones, Ausencias)) :-
    findall(asignacion(Emp, Fecha, Turno),
            asignacion(Emp, Fecha, Turno),
            Asignaciones),
    findall(ausencia(Emp, Tipo, Ini, Fin),
            ausencia(Emp, Tipo, Ini, Fin),
            Ausencias).

restaurar_replan(snap_replan(Asignaciones, Ausencias)) :-
    retractall(asignacion(_, _, _)),
    retractall(ausencia(_, _, _, _)),
    maplist(assertz, Asignaciones),
    maplist(assertz, Ausencias).


