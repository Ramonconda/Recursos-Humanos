:- encoding(utf8).
%% planificador_clp.pl (reglas)
%% Planificador de turnos con clpfd (Fase 5; RF-02.2, RF-02.5 y RF-02.6).
%%
%% Version "best effort optima" (D14): siempre devuelve un Plan y la lista de
%% huecos que no se pudieron cubrir. La entrada publica es planificar_semana/3;
%% planificar_clpfd/4 permite opciones (D11).
%%
%% Decisiones de diseno:
%%   - D1: el modelo es puro. No se escribe ninguna asignacion; el Plan solo se
%%     materializa tras resolver y se verifica con el motor de la Fase 4.
%%   - D2/D3: las asignaciones existentes son fijas. El prefiltro estatico llama
%%     a puede_asignarse/3 para cada celda; ademas, Faltan ya descuenta la
%%     cobertura existente. No se permite sobredotar ningun slot.
%%   - D4: las restricciones duras son las de la Fase 4. Solo se re-expresan las
%%     relaciones entre celdas del plan (descanso, un turno al dia y horas
%%     semanales); al final se verifica siempre con verificar_plan_generado/1.
%%   - D5: la semana se normaliza con inicio_semana/2.
%%   - D6: optimizacion lexicografica en tres etapas: (1) minimizar el total de
%%     huecos; (2) minimizar el maximo de horas semanales entre los empleados
%%     candidatos; (3) maximizar la suma de preferencias. Cada etapa se resuelve
%%     por busqueda binaria sobre cotas de satisfacibilidad (el optimo es
%%     monotono), reconstruyendo el modelo y fijando el optimo anterior. Se evita
%%     el branch-and-bound de clpfd, que con esta simetria entre empleados no
%%     termina. La etapa 3 es exacta salvo que se agote el presupuesto de
%%     inferencias, en cuyo caso devuelve el mejor plan factible encontrado
%%     (best effort, D14).
%%   - D11: opciones slots(Lista) y limite_segundos(N) (30 por defecto).
%%   - D15: library(clpfd) se carga SOLO en este archivo. Se comprobo que no
%%     choca con predicados del proyecto (sum/3, transpose/2, etc. no existen).
%%
%% Escala de horas: todas las horas se representan en decimas de hora para
%% trabajar con enteros (D6). Para no relajar nunca una restriccion, las
%% duraciones y las horas existentes se redondean hacia arriba y los maximos
%% semanales hacia abajo.
%%
%% Motivos de error propios: opciones_invalidas(Opciones),
%% opcion_invalida(Opcion), planificacion_excedida(Segundos).
%%   (Ademas reutiliza los de planificador.pl, restricciones.pl y turnos.pl.)
%%
%% Depende de:
%%   - reglas/planificador.pl   (normalizar_semana/2, slots_planificados/3,
%%                               verificar_plan_generado/1, ordenar_plan/2,
%%                               ordenar_huecos/2)
%%   - reglas/restricciones.pl  (puede_asignarse/3, minimo_descanso/2,
%%                               max_horas_semanales/2)
%%   - reglas/turnos.pl         (duracion_turno/2, intervalo_turno/4,
%%                               horas_asignadas/3, peso_preferencia/3)
%%   - reglas/fechas.pl         (inicio_semana/2)

:- use_module(library(clpfd)).

% ===============================================================
% Entrada publica
% ===============================================================

%% planificar_semana(+Semana, -Plan, -Huecos)
%% D14: entrada publica; equivale a planificar_clpfd/4 sin opciones.
planificar_semana(Semana, Plan, Huecos) :-
    planificar_clpfd(Semana, [], Plan, Huecos).

%% planificar_clpfd(+Semana, +Opciones, -Plan, -Huecos)
%% D6, D11 y D14. Semana es cualquier fecha; Opciones es una lista.
%% Plan = [asignacion(Emp, Fecha, Turno), ...] ordenado (D12).
%% Huecos = [hueco(Depto, Fecha, Turno, Faltan), ...] ordenado (D12).
planificar_clpfd(Semana0, Opciones, Plan, Huecos) :-
    (   is_list(Opciones)
    ->  true
    ;   error_rrhh(opciones_invalidas(Opciones))
    ),
    validar_opciones(Opciones),
    normalizar_semana(Semana0, Semana),
    opcion(Opciones, limite_segundos, Segundos, 30),
    PresupuestoTotal is max(1000000, round(Segundos * 1000000)),
    statistics(inferences, InferenciasIniciales),
    slots_planificados(Semana, Opciones, Slots0),
    sort(Slots0, Slots),
    presupuesto(InferenciasIniciales, PresupuestoTotal) = Presupuesto,
    catch(call_with_time_limit(
              Segundos,
              planificar_clpfd_1(Semana, Slots, Presupuesto, Plan, Huecos)),
          time_limit_exceeded,
          error_rrhh(planificacion_excedida(Segundos))).

%% validar_opciones(+Opciones)
%% D13: entradas invalidas lanzan error. No se rechazan opciones desconocidas
%% (se ignoran, como en el resto del proyecto), pero si sus valores.
validar_opciones([]).
validar_opciones([Opcion|Resto]) :-
    validar_opcion(Opcion),
    validar_opciones(Resto).

validar_opcion(slots(Lista)) :-
    !,
    (   is_list(Lista)
    ->  true
    ;   error_rrhh(opcion_invalida(slots(Lista)))
    ).
validar_opcion(limite_segundos(Segundos)) :-
    !,
    (   number(Segundos),
        Segundos > 0
    ->  true
    ;   error_rrhh(opcion_invalida(limite_segundos(Segundos)))
    ).
validar_opcion(_).

% ===============================================================
% Resolucion en tres etapas (D6)
% ===============================================================

planificar_clpfd_1(_Semana, [], _, [], []) :-
    !.
planificar_clpfd_1(Semana, Slots, Presupuesto, Plan, Huecos) :-
    construir_celdas(Slots, Celdas),
    cota_preferencia(Celdas, _, MaxPref),
    testigo_inicial(Semana, Slots, testigo(H0, M0, P0)),
    buscar_minimo_huecos(Semana, Slots, 0, H0, Presupuesto,
                         testigo(H0, M0, P0), OptHuecos, Testigo1),
    Testigo1 = testigo(_, M1, P1),
    buscar_minimo_equidad(Semana, Slots, OptHuecos, 0, M1, Presupuesto,
                          testigo(OptHuecos, M1, P1), OptMaxHoras, Testigo2),
    Testigo2 = testigo(_, _, P2),
    buscar_maximo_preferencia(Semana, Slots, OptHuecos, OptMaxHoras,
                              P2, MaxPref, Presupuesto,
                              testigo(OptHuecos, OptMaxHoras, P2),
                              OptPreferencia, _Testigo3),
    construir_modelo(Semana, Slots, Celdas, Vars,
                     TotalHuecos, MaxHoras, TotalPref),
    TotalHuecos #= OptHuecos,
    MaxHoras #= OptMaxHoras,
    TotalPref #= OptPreferencia,
    labeling([ff, down], Vars),
    plan_de_celdas(Celdas, Plan0),
    verificar_plan_generado(Plan0),
    ordenar_plan(Plan0, Plan),
    huecos_de_celdas(Slots, Celdas, Huecos0),
    ordenar_huecos(Huecos0, Huecos).

%% Las tres etapas se resuelven con busqueda binaria sobre cotas de
%% satisfacibilidad. La satisfacibilidad con una cota es monotona, de modo que
%% el optimo queda determinado con O(log rango) consultas. Se evita asi el
%% branch-and-bound de clpfd, que en esta instancia concreta no termina por la
%% gran simetria entre empleados equivalentes.
%%
%% Cada consulta devuelve, ademas de si/no, un TESTIGO con los valores que
%% alcanza realmente la solucion encontrada. Los testigos son imprescindibles:
%% una cota factible no tiene por que ser alcanzable, y fijar al final una cota
%% no alcanzable haria fallar la reconstruccion. Con testigos, la cota optima
%% que se fija al final siempre corresponde a una solucion existente.
%%
%% Cada consulta lleva ademas un presupuesto de inferencias (D11/D14): si se
%% agota, la consulta es indeterminada. En ese caso se conserva el ultimo
%% testigo alcanzable y se devuelve su valor: el plan sigue siendo valido y la
%% optimizacion es best effort (D14), exacta mientras no se agote el
%% presupuesto.

%% testigo_inicial(+Semana, +Slots, -Testigo)
%% Primera solucion factible sin fijar objetivos; sirve de cota superior para
%% huecos/equidad e inferior para preferencias. El modelo siempre es factible
%% (basta no asignar a nadie), asi que el testigo siempre existe.
testigo_inicial(Semana, Slots, testigo(H, M, P)) :-
    construir_modelo(Semana, Slots, _Celdas, Vars,
                     TotalHuecos, MaxHoras, TotalPref),
    once(labeling([ff, down], Vars)),
    H = TotalHuecos,
    M = MaxHoras,
    P = TotalPref.

%% probar_valor(:Meta, +Cota, +Presupuesto, -Resultado)
%% Ejecuta Meta(Cota, Testigo). El presupuesto es global a toda la
%% planificacion: presupuesto(InferenciasIniciales, Total). Antes de cada
%% consulta se descuenta lo ya consumido, de modo que el trabajo total queda
%% acotado aunque se encadenen varias busquedas binarias.
%% Resultado = si(Testigo) | no | indeterminado.
probar_valor(Meta, Cota, presupuesto(Ini, Total), Resultado) :-
    statistics(inferences, Ahora),
    Usado is Ahora - Ini,
    Restante is Total - Usado,
    (   Restante =< 0
    ->  Resultado = indeterminado
    ;   (   call_with_inference_limit(
                ( call(Meta, Cota, Testigo) -> true ; fail ),
                Restante,
                Limite)
        ->  (   Limite == inference_limit_exceeded
            ->  Resultado = indeterminado
            ;   Resultado = si(Testigo)
            )
        ;   Resultado = no
        )
    ).

%% buscar_minimo_huecos(+Semana, +Slots, +Lo, +Hi, +Presupuesto,
%%                       +Testigo, -Optimo, -TestigoOptimo)
%% Invariante: Testigo es alcanzable y tiene exactamente Hi huecos.
buscar_minimo_huecos(_Semana, _Slots, Lo, Hi, _Presupuesto, Testigo,
                     Optimo, TestigoOptimo) :-
    Lo >= Hi,
    !,
    Testigo = testigo(Hi, _, _),
    Optimo = Hi,
    TestigoOptimo = Testigo.
buscar_minimo_huecos(Semana, Slots, Lo, Hi, Presupuesto, Testigo,
                     Optimo, TestigoOptimo) :-
    Medio is (Lo + Hi) // 2,
    probar_valor(huecos_bajo(Semana, Slots), Medio, Presupuesto, Resultado),
    (   Resultado = si(TestigoNuevo),
        TestigoNuevo = testigo(H, _, _)
    ->  Hi1 is max(Lo, min(Medio, H)),
        buscar_minimo_huecos(Semana, Slots, Lo, Hi1, Presupuesto,
                             TestigoNuevo, Optimo, TestigoOptimo)
    ;   Resultado == indeterminado
    ->  Optimo = Hi,
        TestigoOptimo = Testigo
    ;   Siguiente is Medio + 1,
        buscar_minimo_huecos(Semana, Slots, Siguiente, Hi, Presupuesto,
                             Testigo, Optimo, TestigoOptimo)
    ).

%% buscar_minimo_equidad(+Semana, +Slots, +OptHuecos, +Lo, +Hi,
%%                       +Presupuesto, +Testigo, -Optimo, -TestigoOptimo)
%% Invariante: Testigo es alcanzable con OptHuecos huecos y MaxHoras = Hi.
buscar_minimo_equidad(_Semana, _Slots, _, Lo, Hi, _Presupuesto, Testigo,
                      Optimo, TestigoOptimo) :-
    Lo >= Hi,
    !,
    Testigo = testigo(_, Hi, _),
    Optimo = Hi,
    TestigoOptimo = Testigo.
buscar_minimo_equidad(Semana, Slots, OptHuecos, Lo, Hi, Presupuesto, Testigo,
                      Optimo, TestigoOptimo) :-
    Medio is (Lo + Hi) // 2,
    probar_valor(equidad_bajo(Semana, Slots, OptHuecos), Medio, Presupuesto,
                 Resultado),
    (   Resultado = si(TestigoNuevo),
        TestigoNuevo = testigo(_, M, _)
    ->  Hi1 is max(Lo, min(Medio, M)),
        buscar_minimo_equidad(Semana, Slots, OptHuecos, Lo, Hi1, Presupuesto,
                              TestigoNuevo, Optimo, TestigoOptimo)
    ;   Resultado == indeterminado
    ->  Optimo = Hi,
        TestigoOptimo = Testigo
    ;   Siguiente is Medio + 1,
        buscar_minimo_equidad(Semana, Slots, OptHuecos, Siguiente, Hi,
                              Presupuesto, Testigo, Optimo, TestigoOptimo)
    ).

%% buscar_maximo_preferencia(+Semana, +Slots, +OptHuecos, +OptMaxHoras,
%%                           +Lo, +Hi, +Presupuesto, +Testigo,
%%                           -Optimo, -TestigoOptimo)
%% Invariante: Testigo es alcanzable con huecos y equidad fijados y
%% TotalPref = Lo.
buscar_maximo_preferencia(_Semana, _Slots, _, _, Lo, Hi, _Presupuesto, Testigo,
                          Optimo, TestigoOptimo) :-
    Lo >= Hi,
    !,
    Testigo = testigo(_, _, Lo),
    Optimo = Lo,
    TestigoOptimo = Testigo.
buscar_maximo_preferencia(Semana, Slots, OptHuecos, OptMaxHoras, Lo, Hi,
                          Presupuesto, Testigo, Optimo, TestigoOptimo) :-
    Medio is (Lo + Hi + 1) // 2,
    probar_valor(preferencia_sobre(Semana, Slots, OptHuecos, OptMaxHoras),
                 Medio, Presupuesto, Resultado),
    (   Resultado = si(TestigoNuevo),
        TestigoNuevo = testigo(_, _, P)
    ->  Lo1 is min(Hi, max(Lo, P)),
        buscar_maximo_preferencia(Semana, Slots, OptHuecos, OptMaxHoras,
                                  Lo1, Hi, Presupuesto, TestigoNuevo,
                                  Optimo, TestigoOptimo)
    ;   Resultado == indeterminado
    ->  Optimo = Lo,
        TestigoOptimo = Testigo
    ;   Anterior is Medio - 1,
        buscar_maximo_preferencia(Semana, Slots, OptHuecos, OptMaxHoras,
                                  Lo, Anterior, Presupuesto, Testigo,
                                  Optimo, TestigoOptimo)
    ).

%% huecos_bajo(+Semana, +Slots, +Cota, -Testigo)
%% Solucion con TotalHuecos =< Cota; el testigo lleva los valores alcanzados.
huecos_bajo(Semana, Slots, Cota, testigo(H, M, P)) :-
    construir_modelo(Semana, Slots, _Celdas, Vars,
                     TotalHuecos, MaxHoras, TotalPref),
    TotalHuecos #=< Cota,
    once(labeling([ff, down], Vars)),
    H = TotalHuecos,
    M = MaxHoras,
    P = TotalPref.

%% equidad_bajo(+Semana, +Slots, +OptHuecos, +Cota, -Testigo)
%% Con los huecos fijados, solucion con MaxHoras =< Cota.
equidad_bajo(Semana, Slots, OptHuecos, Cota, testigo(H, M, P)) :-
    construir_modelo(Semana, Slots, _Celdas, Vars,
                     TotalHuecos, MaxHoras, TotalPref),
    TotalHuecos #= OptHuecos,
    MaxHoras #=< Cota,
    once(labeling([ff, down], Vars)),
    H = TotalHuecos,
    M = MaxHoras,
    P = TotalPref.

%% preferencia_sobre(+Semana, +Slots, +OptHuecos, +OptMaxHoras, +Cota,
%%                   -Testigo)
%% Con huecos y equidad fijados, solucion con TotalPref >= Cota.
preferencia_sobre(Semana, Slots, OptHuecos, OptMaxHoras, Cota,
                  testigo(H, M, P)) :-
    construir_modelo(Semana, Slots, _Celdas, Vars,
                     TotalHuecos, MaxHoras, TotalPref),
    TotalHuecos #= OptHuecos,
    MaxHoras #= OptMaxHoras,
    TotalPref #>= Cota,
    once(labeling([ff, down], Vars)),
    H = TotalHuecos,
    M = MaxHoras,
    P = TotalPref.

% ===============================================================
% Construccion del modelo
% ===============================================================

%% construir_modelo(+Semana, +Slots, -Celdas, -Vars,
%%                  -TotalHuecos, -MaxHoras, -TotalPreferencia)
%% Crea las variables booleanas y publica todas las restricciones.
construir_modelo(Semana, Slots, Celdas, Vars,
                 TotalHuecos, MaxHoras, TotalPreferencia) :-
    construir_celdas(Slots, Celdas),
    extraer_vars(Celdas, Vars),
    cota_huecos(Slots, CotaHuecos),
    cota_horas(Celdas, CotaHoras),
    cota_preferencia(Celdas, MinPref, MaxPref),
    TotalHuecos in 0..CotaHuecos,
    MaxHoras in 0..CotaHoras,
    TotalPreferencia in MinPref..MaxPref,
    restriccion_un_turno_por_dia(Celdas),
    restriccion_descanso(Celdas),
    restriccion_horas_y_equidad(Celdas, Semana, MaxHoras),
    restriccion_cobertura(Slots, Celdas, TotalHuecos),
    restriccion_preferencia(Slots, Celdas, TotalPreferencia).

%% cota_huecos(+Slots, -Cota): numero total de plazas a cubrir.
cota_huecos(Slots, Cota) :-
    aggregate_all(sum(Faltan),
                  member(slot(_, _, _, Faltan), Slots),
                  Cota).

%% cota_horas(+Celdas, -Cota): maximo de horas semanales entre los candidatos,
%% en decimas. Acota el dominio de la variable de equidad.
cota_horas(Celdas, Cota) :-
    empleados_de_celdas(Celdas, Empleados),
    (   Empleados == []
    ->  Cota = 0
    ;   findall(Max10,
                ( member(Emp, Empleados),
                  max_horas_semanales(Emp, Maximo),
                  escalar_abajo(Maximo, Max10)
                ),
                Maximos),
        max_list(Maximos, Cota)
    ).

%% cota_preferencia(+Celdas, -Min, -Max): rango de la suma de preferencias.
cota_preferencia(Celdas, Min, Max) :-
    celdas_pesos(Celdas, Pesos),
    include(positivo, Pesos, Positivos),
    include(negativo, Pesos, Negativos),
    sum_list(Positivos, Max),
    sum_list(Negativos, Min).

positivo(P) :- P > 0.
negativo(P) :- P < 0.

celdas_pesos([], []).
celdas_pesos([Celda|Celdas], [Peso|Pesos]) :-
    Celda = celda(_, _, _, _, _, _, Peso, _, _, _),
    celdas_pesos(Celdas, Pesos).

%% construir_celdas(+Slots, -Celdas)
%% Solo crea variables para celdas (Emp, Fecha, Turno) que pasan el prefiltro
%% estatico puede_asignarse/3 en el estado actual (D2/D4). El resto se fija
%% implicitamente a 0 al no existir como variable.
construir_celdas(Slots, Celdas) :-
    findall(Base,
            ( member(slot(Depto, Fecha, Turno, _), Slots),
              empleado(Emp, _, _, Depto, _, _),
              puede_asignarse(Emp, Fecha, Turno),
              duracion_turno(Turno, Duracion),
              escalar_arriba(Duracion, Dur10),
              peso_preferencia(Emp, Turno, Peso),
              intervalo_turno(Fecha, Turno, Ini, Fin),
              minimo_descanso(Emp, Minimo),
              Base = celda_base(Depto, Emp, Fecha, Turno, Dur10, Peso,
                                Ini, Fin, Minimo)
            ),
            Bases0),
    sort(Bases0, Bases),
    crear_variables(Bases, Celdas).

crear_variables([], []).
crear_variables([Base|Bases], [Celda|Celdas]) :-
    Base = celda_base(Depto, Emp, Fecha, Turno, Dur10, Peso, Ini, Fin, Minimo),
    Var in 0..1,
    Celda = celda(Depto, Emp, Fecha, Turno, Var, Dur10, Peso,
                  Ini, Fin, Minimo),
    crear_variables(Bases, Celdas).

%% extraer_vars(+Celdas, -Vars)
extraer_vars([], []).
extraer_vars([Celda|Celdas], [Var|Vars]) :-
    celda_var(Celda, Var),
    extraer_vars(Celdas, Vars).

% ---- Restriccion: un turno por empleado y dia (D8) ------------

%% restriccion_un_turno_por_dia(+Celdas)
%% OJO: no usar forall/2 para publicar restricciones: forall/2 es
%% \+ (Cond, \+ Action) y deshace las restricciones al tener exito. Por eso se
%% recorre con recursion explicita.
restriccion_un_turno_por_dia([]).
restriccion_un_turno_por_dia([Celda|Celdas]) :-
    un_turno_por_dia_con_resto(Celda, Celdas),
    restriccion_un_turno_por_dia(Celdas).

un_turno_por_dia_con_resto(_, []).
un_turno_por_dia_con_resto(Celda, [Otra|Celdas]) :-
    un_turno_por_dia(Celda, Otra),
    un_turno_por_dia_con_resto(Celda, Celdas).

un_turno_por_dia(C1, C2) :-
    C1 = celda(_, Emp, Fecha, _, V1, _, _, _, _, _),
    C2 = celda(_, Emp, Fecha, _, V2, _, _, _, _, _),
    !,
    V1 + V2 #=< 1.
un_turno_por_dia(_, _).

% ---- Restriccion: descanso minimo entre celdas del plan ------

%% restriccion_descanso(+Celdas)
%% Reproduce el hueco en horas absolutas de restricciones.pl entre dos celdas
%% del mismo empleado. El descanso contra asignaciones existentes ya lo impone
%% el prefiltro puede_asignarse/3.
restriccion_descanso([]).
restriccion_descanso([Celda|Celdas]) :-
    descanso_con_resto(Celda, Celdas),
    restriccion_descanso(Celdas).

descanso_con_resto(_, []).
descanso_con_resto(Celda, [Otra|Celdas]) :-
    descanso_entre(Celda, Otra),
    descanso_con_resto(Celda, Celdas).

descanso_entre(C1, C2) :-
    C1 = celda(_, Emp, _, _, V1, _, _, Ini1, Fin1, _),
    C2 = celda(_, Emp, _, _, V2, _, _, Ini2, Fin2, Minimo),
    !,
    Hueco is max(Ini1 - Fin2, Ini2 - Fin1),
    (   Hueco < Minimo
    ->  V1 + V2 #=< 1
    ;   true
    ).
descanso_entre(_, _).

% ---- Restriccion: horas semanales y equidad (D6/D7) ----------

%% restriccion_horas_y_equidad(+Celdas, +Semana, -MaxHoras)
%% MaxHoras es el maximo de (horas existentes + nuevas) entre los empleados
%% candidatos. Cada empleado respeta ademas su limite semanal del cargo.
restriccion_horas_y_equidad(Celdas, Semana, MaxHoras) :-
    empleados_de_celdas(Celdas, Empleados),
    (   Empleados == []
    ->  MaxHoras #= 0
    ;   horas_de_empleados(Empleados, Celdas, Semana, Horas),
        max_de_lista(Horas, Expr),
        MaxHoras #= Expr
    ).

horas_de_empleados([], _, _, []).
horas_de_empleados([Emp|Empleados], Celdas, Semana, [HorasEmp|Horas]) :-
    include(celda_de(Emp), Celdas, DeEmp),
    celdas_dur_y_vars(DeEmp, Duraciones, Vars),
    (   Vars == []
    ->  Suma = 0
    ;   scalar_product(Duraciones, Vars, #=, Suma)
    ),
    escalar_existente_arriba(Emp, Semana, Existente10),
    max_horas_semanales(Emp, Maximo),
    escalar_abajo(Maximo, Maximo10),
    Suma + Existente10 #=< Maximo10,
    HorasEmp #= Suma + Existente10,
    horas_de_empleados(Empleados, Celdas, Semana, Horas).

%% max_de_lista(+Lista, -Expr): expresion max/2 anidada (clpfd).
max_de_lista([Expr], Expr) :-
    !.
max_de_lista([Expr|Exprs], max(Expr, Resto)) :-
    max_de_lista(Exprs, Resto).

% ---- Restriccion: cobertura y huecos (D3) --------------------

%% restriccion_cobertura(+Slots, +Celdas, -TotalHuecos)
restriccion_cobertura(Slots, Celdas, TotalHuecos) :-
    huecos_de_slots(Slots, Celdas, Huecos),
    (   Huecos == []
    ->  TotalHuecos #= 0
    ;   sum(Huecos, #=, TotalHuecos)
    ).

huecos_de_slots([], _, []).
huecos_de_slots([slot(Depto, Fecha, Turno, Faltan)|Slots], Celdas,
                [Hueco|Huecos]) :-
    include(celda_de_slot(Depto, Fecha, Turno), Celdas, DeSlot),
    celdas_vars(DeSlot, Vars),
    (   Vars == []
    ->  Suma = 0
    ;   sum(Vars, #=, Suma)
    ),
    Suma #=< Faltan,
    Hueco #= Faltan - Suma,
    huecos_de_slots(Slots, Celdas, Huecos).

% ---- Restriccion: preferencias (D7) --------------------------

%% restriccion_preferencia(+Slots, +Celdas, -TotalPreferencia)
%% Se descompone por slot: cada slot aporta su propia suma de preferencias con
%% un dominio ajustado a las Faltan mejores/peores opciones. Esto refuerza la
%% propagacion del objetivo global y evita la explosion simetrica al optimizar.
restriccion_preferencia(Slots, Celdas, TotalPreferencia) :-
    preferencias_de_slots(Slots, Celdas, PrefSlots),
    (   PrefSlots == []
    ->  TotalPreferencia #= 0
    ;   sum(PrefSlots, #=, TotalPreferencia)
    ).

preferencias_de_slots([], _, []).
preferencias_de_slots([slot(Depto, Fecha, Turno, Faltan)|Slots], Celdas,
                      [PrefSlot|Prefs]) :-
    include(celda_de_slot(Depto, Fecha, Turno), Celdas, DeSlot),
    celdas_pesos_y_vars(DeSlot, Pesos, Vars),
    (   Vars == []
    ->  PrefSlot #= 0
    ;   cota_pref_slot(Pesos, Faltan, MinSlot, MaxSlot),
        PrefSlot in MinSlot..MaxSlot,
        scalar_product(Pesos, Vars, #=, PrefSlot)
    ),
    preferencias_de_slots(Slots, Celdas, Prefs).

%% cota_pref_slot(+Pesos, +Faltan, -Min, -Max)
%% Cotas del aporte de un slot. Como la cobertura admite dejar plazas sin cubrir
%% (Suma #=< Faltan), el minimo solo suma los pesos NEGATIVOS entre los Faltan
%% menores y el maximo solo los POSITIVOS entre los Faltan mayores. Asi el
%% dominio siempre admite el caso "no asignar a nadie" (aporte 0) y el modelo
%% es factible aunque el slot no pueda cubrirse.
cota_pref_slot(Pesos, Faltan, Min, Max) :-
    msort(Pesos, Ascendente),
    reverse(Ascendente, Descendente),
    length(Pesos, Total),
    Tomar is min(Faltan, Total),
    length(Menores, Tomar),
    append(Menores, _, Ascendente),
    include(negativo, Menores, Negativos),
    sum_list(Negativos, Min),
    length(Mayores, Tomar),
    append(Mayores, _, Descendente),
    include(positivo, Mayores, Positivos),
    sum_list(Positivos, Max).

% ===============================================================
% Extraccion de la solucion y salida (D12)
% ===============================================================

%% plan_de_celdas(+Celdas, -Plan)
plan_de_celdas([], []).
plan_de_celdas([Celda|Celdas], Plan) :-
    Celda = celda(_, Emp, Fecha, Turno, Var, _, _, _, _, _),
    (   Var == 1
    ->  Plan = [asignacion(Emp, Fecha, Turno)|Resto]
    ;   Plan = Resto
    ),
    plan_de_celdas(Celdas, Resto).

%% huecos_de_celdas(+Slots, +Celdas, -Huecos)
%% Hueco exacto que queda en cada slot tras la solucion.
huecos_de_celdas([], _, []).
huecos_de_celdas([slot(Depto, Fecha, Turno, Faltan)|Slots], Celdas,
                 Huecos) :-
    include(celda_de_slot(Depto, Fecha, Turno), Celdas, DeSlot),
    include(celda_asignada, DeSlot, Asignadas),
    length(Asignadas, Cubiertas),
    Restantes is Faltan - Cubiertas,
    (   Restantes > 0
    ->  Huecos = [hueco(Depto, Fecha, Turno, Restantes)|Resto]
    ;   Huecos = Resto
    ),
    huecos_de_celdas(Slots, Celdas, Resto).

% ===============================================================
% Accesores y utilidades
% ===============================================================

celda_var(celda(_, _, _, _, Var, _, _, _, _, _), Var).
celda_asignada(celda(_, _, _, _, 1, _, _, _, _, _)).
celda_de(Emp, celda(_, Emp, _, _, _, _, _, _, _, _)).
celda_de_slot(Depto, Fecha, Turno,
              celda(Depto, _, Fecha, Turno, _, _, _, _, _, _)).

celdas_vars(Celdas, Vars) :-
    celdas_vars_1(Celdas, Vars).

celdas_vars_1([], []).
celdas_vars_1([Celda|Celdas], [Var|Vars]) :-
    celda_var(Celda, Var),
    celdas_vars_1(Celdas, Vars).

celdas_dur_y_vars(Celdas, Duraciones, Vars) :-
    celdas_dur_y_vars_1(Celdas, Duraciones, Vars).

celdas_dur_y_vars_1([], [], []).
celdas_dur_y_vars_1([Celda|Celdas], [Dur|Duraciones], [Var|Vars]) :-
    Celda = celda(_, _, _, _, Var, Dur, _, _, _, _),
    celdas_dur_y_vars_1(Celdas, Duraciones, Vars).

celdas_pesos_y_vars(Celdas, Pesos, Vars) :-
    celdas_pesos_y_vars_1(Celdas, Pesos, Vars).

celdas_pesos_y_vars_1([], [], []).
celdas_pesos_y_vars_1([Celda|Celdas], [Peso|Pesos], [Var|Vars]) :-
    Celda = celda(_, _, _, _, Var, _, Peso, _, _, _),
    celdas_pesos_y_vars_1(Celdas, Pesos, Vars).

%% empleados_de_celdas(+Celdas, -Empleados): ids unicos y ordenados.
empleados_de_celdas(Celdas, Empleados) :-
    findall(Emp,
            ( member(Celda, Celdas),
              Celda = celda(_, Emp, _, _, _, _, _, _, _, _) ),
            Emps0),
    sort(Emps0, Empleados).

%% escalar_arriba(+Horas, -Decimas): decimas de hora redondeando hacia arriba.
escalar_arriba(Horas, Decimas) :-
    Decimas is ceiling(Horas * 10).

%% escalar_abajo(+Horas, -Decimas): decimas de hora redondeando hacia abajo.
escalar_abajo(Horas, Decimas) :-
    Decimas is floor(Horas * 10).

escalar_existente_arriba(Emp, Semana, Decimas) :-
    horas_asignadas(Emp, Semana, Horas),
    escalar_arriba(Horas, Decimas).
