:- encoding(utf8).
%% asignacion_tareas.pl (reglas)
%% Asignacion inteligente de tareas: CRUD de habilidades y asignaciones,
%% carga actual, exclusiones explicadas, puntaje, ranking, mejor empleado y
%% sugerencias voraces para todas las tareas pendientes (Fase 7; RF-04.4 y
%% RF-03.2 en su parte de tareas).
%%
%% Esquema de datos (datos/asignacion_tareas.pl):
%%   habilidad(EmpleadoId, Habilidad, Nivel)
%%   asignacion_tarea(TareaId, EmpleadoId)
%%   parametro_asignacion(Nombre, Valor)       % no persistente (D6)
%%   nivel_habilidad_maximo(NivelMaximo)       % catalogo estatico (D10)
%%
%% Decisiones y convenciones:
%%   - Fecha explicita (D1): mejor_empleado/4 y el resto de consultas reciben
%%     la fecha de referencia; nunca se usa get_time/1.
%%   - Universo de candidatos (D2): empleados con habilidad(Emp, HabilidadReq, _).
%%     Quien no tiene la habilidad no es candidato ni aparece como excluido.
%%     exclusion_tarea/4 es la fuente unica de motivos y todo lo demas se deriva
%%     de ella o de los mismos auxiliares.
%%   - Motivos de exclusion, en este orden: ausente(Tipo); despues
%%     certificacion_faltante(Cert) y certificacion_vencida(Cert) para cada
%%     requisito requiere_cert(tarea(Id), Cert), recorridos por nombre de
%%     certificacion. Un empleado puede acumular varios motivos.
%%   - Tarea asignable (D3): existe, esta pendiente y no tiene responsable.
%%   - Carga actual (D4): suma de las Horas de las tareas asignadas cuyo estado
%%     es pendiente o en_progreso; las completadas no cuentan. La capacidad de
%%     referencia es max_horas_semanales/2 del cargo. La carga de tareas no se
%%     mezcla con las horas de turno (limitacion conocida).
%%   - Puntaje (D5, 0..100):
%%       (wH*sH + wC*sC + wD*sD) / (wH + wC + wD) * 100
%%     con sH = Nivel/5, sC = max(0, 1 - (Carga+Horas)/Capacidad) y
%%     sD = Promedio/100 (o desempeno_neutro/100 si no hay datos, D7).
%%   - Parametros (D6): hechos parametro_asignacion/2, con validacion de nombre,
%%     tipo y coherencia del conjunto, y SIN persistencia. La lectura de un
%%     nombre desconocido simplemente falla; establecer_parametro_asignacion/2
%%     lanza parametro_asignacion_desconocido/1.
%%   - Aritmetica exacta (D9): horas, niveles y promedios se convierten con
%%     rationalize/1 y se opera con racionales. Los valores devueltos son
%%     enteros cuando lo son y flotantes en otro caso (racional_a_numero/2).
%%   - Ranking (D8): Puntaje descendente, luego Nivel descendente, luego carga
%%     actual ascendente y luego id ascendente. Se aplica sort/4 de menos a mas
%%     significativo (id -> carga -> nivel -> puntaje), que es estable y no
%%     elimina duplicados. Los desempates usan los valores exactos.
%%   - Salidas planas (D13): candidato(Emp, Puntaje, H, C, D) con los tres
%%     componentes en [0, 100]; sugerencia(Tarea, Emp, Puntaje) o
%%     sin_candidato(Tarea).
%%   - sugerir_asignaciones/2 (D12): voraz, en orden prioridad descendente,
%%     horas descendentes e id; pliega la carga simulada de las sugerencias ya
%%     hechas. No modifica la base. confirmar_sugerencias/2 es atomica.
%%   - Las reglas puras no modifican la base; solo el CRUD escribe.
%%
%% Motivos de error propios:
%%   habilidad_invalida(H), nivel_invalido(N),
%%   habilidad_inexistente(Emp, H),
%%   tarea_inexistente(Id), tarea_no_asignable(Id, Estado),
%%   tarea_ya_asignada(Id, Emp), empleado_inexistente(Emp), fecha_invalida(F),
%%   asignacion_tarea_rechazada(Tarea, Emp, Motivos),
%%   asignacion_tarea_inexistente(Tarea),
%%   parametro_asignacion_desconocido(Nombre),
%%   parametro_asignacion_invalido(Nombre, Valor),
%%   parametros_asignacion_incoherentes(Detalle), sugerencia_invalida(S).
%%   (Ademas reutiliza error_rrhh/1, asegurar/2, texto_valido/1, fecha_valida/1,
%%   existe_tarea/1 y validar_empleado/1.)
%%
%% Depende de:
%%   - datos/asignacion_tareas.pl, datos/tareas.pl, datos/empleados.pl,
%%     datos/turnos.pl
%%   - reglas/gestion.pl         (validaciones, existe_tarea/1)
%%   - reglas/desempeno.pl       (promedio_ventana/2, suma_racional/2,
%%                                racional_a_numero/2, validar_empleado/1,
%%                                validar_fecha/1, sustituir_parametro/4)
%%   - reglas/ausencias.pl       (ausente/3)
%%   - reglas/certificaciones.pl (vencida/3)
%%   - reglas/restricciones.pl   (max_horas_semanales/2)
%%   - reglas/turnos.pl          (requisitos_de/2)

% ===============================================================
% Validaciones de entradas
% ===============================================================

%% validar_habilidad_asignacion(+Habilidad): atomo no vacio.
validar_habilidad_asignacion(Habilidad) :-
    asegurar(texto_valido(Habilidad), habilidad_invalida(Habilidad)).

%% validar_nivel_asignacion(+Nivel): entero en 1..nivel_habilidad_maximo (D10).
validar_nivel_asignacion(Nivel) :-
    asegurar(( integer(Nivel),
               nivel_habilidad_maximo(Maximo),
               Nivel >= 1,
               Nivel =< Maximo ),
             nivel_invalido(Nivel)).

%% validar_consulta_asignacion(+Tarea, +Emp, +Fecha)
%% Valida las tres entradas de las consultas de inferencia (D14).
validar_consulta_asignacion(Tarea, Emp, Fecha) :-
    asegurar(existe_tarea(Tarea), tarea_inexistente(Tarea)),
    validar_empleado(Emp),
    validar_fecha(Fecha).

%% validar_tarea_asignable(+Tarea): D3. Lanza el error especifico.
validar_tarea_asignable(Tarea) :-
    (   tarea(Tarea, _, _, _, _, Estado)
    ->  (   Estado == pendiente
        ->  (   asignacion_tarea(Tarea, Emp)
            ->  error_rrhh(tarea_ya_asignada(Tarea, Emp))
            ;   true
            )
        ;   error_rrhh(tarea_no_asignable(Tarea, Estado))
        )
    ;   error_rrhh(tarea_inexistente(Tarea))
    ).

% ===============================================================
% CRUD de habilidades
% ===============================================================

%% establecer_habilidad(+Emp, +Habilidad, +Nivel)
%% Alta o modificacion (upsert) de la clave (Emp, Habilidad).
establecer_habilidad(Emp, Habilidad, Nivel) :-
    validar_empleado(Emp),
    validar_habilidad_asignacion(Habilidad),
    validar_nivel_asignacion(Nivel),
    retractall(habilidad(Emp, Habilidad, _)),
    assertz(habilidad(Emp, Habilidad, Nivel)).

%% eliminar_habilidad(+Emp, +Habilidad)
eliminar_habilidad(Emp, Habilidad) :-
    validar_empleado(Emp),
    asegurar(habilidad(Emp, Habilidad, _),
             habilidad_inexistente(Emp, Habilidad)),
    retract(habilidad(Emp, Habilidad, _)).

%% habilidades_de(+Emp, -Lista): [Habilidad-Nivel, ...] ordenada por habilidad.
habilidades_de(Emp, Lista) :-
    validar_empleado(Emp),
    findall(Habilidad-Nivel, habilidad(Emp, Habilidad, Nivel), Pares),
    sort(Pares, Lista).

% ===============================================================
% CRUD de asignaciones de tarea
% ===============================================================

%% asignar_tarea(+Tarea, +Emp, +Fecha)
%% Aplica D3 y exige que el empleado sea candidato (D2). Si no lo es, lanza
%% asignacion_tarea_rechazada/3 con la lista completa de motivos.
asignar_tarea(Tarea, Emp, Fecha) :-
    validar_fecha(Fecha),
    validar_empleado(Emp),
    validar_tarea_asignable(Tarea),
    tarea(Tarea, _, HabilidadReq, _, _, _),
    (   habilidad(Emp, HabilidadReq, _)
    ->  asignar_tarea_candidato(Tarea, Emp, Fecha)
    ;   error_rrhh(asignacion_tarea_rechazada(
                      Tarea, Emp, [sin_habilidad(HabilidadReq)]))
    ).

%% asignar_tarea_candidato(+Tarea, +Emp, +Fecha): exige que no haya motivos.
asignar_tarea_candidato(Tarea, Emp, Fecha) :-
    motivos_exclusion(Tarea, Emp, Fecha, Motivos),
    (   Motivos == []
    ->  assertz(asignacion_tarea(Tarea, Emp))
    ;   error_rrhh(asignacion_tarea_rechazada(Tarea, Emp, Motivos))
    ).

%% desasignar_tarea(+Tarea)
desasignar_tarea(Tarea) :-
    asegurar(existe_tarea(Tarea), tarea_inexistente(Tarea)),
    asegurar(asignacion_tarea(Tarea, _),
             asignacion_tarea_inexistente(Tarea)),
    retract(asignacion_tarea(Tarea, _)).

%% responsable_de(+Tarea, -Emp): falla si la tarea no tiene responsable.
responsable_de(Tarea, Emp) :-
    asignacion_tarea(Tarea, Emp).

%% tareas_de(+Emp, -Lista): [Tarea, ...] ordenada; incluye las completadas.
tareas_de(Emp, Lista) :-
    validar_empleado(Emp),
    findall(Tarea, asignacion_tarea(Tarea, Emp), Tareas),
    sort(Tareas, Lista).

% ===============================================================
% Carga actual (D4, D9)
% ===============================================================

%% carga_exacta_asignacion(+Emp, -Racional)
%% Suma exacta de las horas de las tareas pendientes o en progreso asignadas.
carga_exacta_asignacion(Emp, Carga) :-
    findall(Horas,
            ( asignacion_tarea(Tarea, Emp),
              tarea(Tarea, _, _, Horas, _, Estado),
              ( Estado == pendiente ; Estado == en_progreso ) ),
            Horas),
    suma_racional(Horas, Carga).

%% carga_actual(+Emp, -Horas): entero o flotante segun D9; 0 si no tiene.
carga_actual(Emp, Horas) :-
    validar_empleado(Emp),
    carga_exacta_asignacion(Emp, Exacta),
    racional_a_numero(Exacta, Horas).

% ===============================================================
% Parametros de asignacion (D6)
% ===============================================================

%% nombre_parametro_asignacion(?Nombre): nombres admitidos.
nombre_parametro_asignacion(peso_habilidad).
nombre_parametro_asignacion(peso_carga).
nombre_parametro_asignacion(peso_desempeno).
nombre_parametro_asignacion(desempeno_neutro).

%% validar_valor_parametro_asignacion(+Nombre, +Valor): numero en [0, 100].
validar_valor_parametro_asignacion(Nombre, Valor) :-
    (   number(Valor), Valor >= 0, Valor =< 100
    ->  true
    ;   error_rrhh(parametro_asignacion_invalido(Nombre, Valor))
    ).

%% validar_coherencia_parametros_asignacion(+Lista)
%% La suma de los tres pesos debe ser estrictamente positiva.
validar_coherencia_parametros_asignacion(Parametros) :-
    memberchk(peso_habilidad-H, Parametros),
    memberchk(peso_carga-C, Parametros),
    memberchk(peso_desempeno-D, Parametros),
    Suma is H + C + D,
    (   Suma > 0
    ->  true
    ;   error_rrhh(parametros_asignacion_incoherentes(pesos_asignacion(Suma)))
    ).

%% establecer_parametro_asignacion(+Nombre, +Valor)
%% Valida nombre, valor y coherencia del conjunto resultante antes de escribir.
%% Ante cualquier error no se modifica ningun parametro.
establecer_parametro_asignacion(Nombre, Valor) :-
    (   nombre_parametro_asignacion(Nombre)
    ->  true
    ;   error_rrhh(parametro_asignacion_desconocido(Nombre))
    ),
    validar_valor_parametro_asignacion(Nombre, Valor),
    findall(N-V, parametro_asignacion(N, V), Actuales),
    sustituir_parametro(Nombre, Valor, Actuales, Propuestos),
    validar_coherencia_parametros_asignacion(Propuestos),
    retractall(parametro_asignacion(Nombre, _)),
    assertz(parametro_asignacion(Nombre, Valor)).

% ===============================================================
% Exclusiones (D2)
% ===============================================================

%% exclusion_tarea(+Tarea, +Emp, +Fecha, -Motivo)
%% Una solucion por motivo. Exige que Emp tenga la habilidad requerida; si no
%% la tiene, falla (no es candidato ni excluido).
exclusion_tarea(Tarea, Emp, Fecha, Motivo) :-
    validar_consulta_asignacion(Tarea, Emp, Fecha),
    tarea(Tarea, _, HabilidadReq, _, _, _),
    habilidad(Emp, HabilidadReq, _),
    motivo_exclusion(Tarea, Emp, Fecha, Motivo).

%% motivo_exclusion(+Tarea, +Emp, +Fecha, -Motivo)
%% Clausulas en el orden documentado: ausencia, faltantes y vencidas.
motivo_exclusion(_Tarea, Emp, Fecha, ausente(Tipo)) :-
    ausente(Emp, Fecha, Tipo).
motivo_exclusion(Tarea, Emp, _, certificacion_faltante(Cert)) :-
    requisitos_de(tarea(Tarea), Certs),
    member(Cert, Certs),
    \+ certificacion(Emp, Cert, _).
motivo_exclusion(Tarea, Emp, Fecha, certificacion_vencida(Cert)) :-
    requisitos_de(tarea(Tarea), Certs),
    member(Cert, Certs),
    certificacion(Emp, Cert, _),
    vencida(Emp, Cert, Fecha).

%% motivos_exclusion(+Tarea, +Emp, +Fecha, -Motivos)
%% Lista completa; [] si es candidato. Falla si Emp no tiene la habilidad.
motivos_exclusion(Tarea, Emp, Fecha, Motivos) :-
    validar_consulta_asignacion(Tarea, Emp, Fecha),
    tarea(Tarea, _, HabilidadReq, _, _, _),
    habilidad(Emp, HabilidadReq, _),
    findall(Motivo, motivo_exclusion(Tarea, Emp, Fecha, Motivo), Motivos).

%% excluidos_tarea(+Tarea, +Fecha, -Excluidos)
%% [Emp-Motivos, ...] ordenada por empleado; solo quienes tienen la habilidad
%% requerida y al menos un motivo.
excluidos_tarea(Tarea, Fecha, Excluidos) :-
    asegurar(existe_tarea(Tarea), tarea_inexistente(Tarea)),
    validar_fecha(Fecha),
    tarea(Tarea, _, HabilidadReq, _, _, _),
    findall(Emp-Motivos,
            ( habilidad(Emp, HabilidadReq, _),
              findall(Motivo, motivo_exclusion(Tarea, Emp, Fecha, Motivo),
                      Motivos),
              Motivos \== [] ),
            Pares),
    sort(Pares, Excluidos).

% ===============================================================
% Puntaje (D5, D7, D9, D13)
% ===============================================================

%% puntaje_candidato(+Emp, +Fecha, +Nivel, +HorasTarea, +CargaExtra,
%%                   -Candidato, -PuntajeExacto, -CargaTotalExacta)
%% Calculo interno con racionales. CargaTotal incluye la carga real y la
%% simulada de las sugerencias ya hechas (CargaExtra).
puntaje_candidato(Emp, _Fecha, Nivel, HorasTarea, CargaExtra,
                  candidato(Emp, Puntaje, HabilidadNumero,
                            CargaNumero, DesempenoNumero),
                  PuntajeExacto, CargaTotal) :-
    carga_exacta_asignacion(Emp, Carga0),
    Extra is rationalize(CargaExtra),
    CargaTotal is Carga0 + Extra,
    Horas is rationalize(HorasTarea),
    max_horas_semanales(Emp, Capacidad0),
    Capacidad is rationalize(Capacidad0),
    Usado is CargaTotal + Horas,
    Restante is 1 - Usado rdiv Capacidad,
    (   Restante < 0
    ->  SC = 0
    ;   SC = Restante
    ),
    SH is rationalize(Nivel) rdiv 5,
    (   promedio_ventana(Emp, Promedio0)
    ->  SD is rationalize(Promedio0) rdiv 100
    ;   parametro_asignacion(desempeno_neutro, Neutro0),
        SD is rationalize(Neutro0) rdiv 100
    ),
    parametro_asignacion(peso_habilidad, WH0),
    parametro_asignacion(peso_carga, WC0),
    parametro_asignacion(peso_desempeno, WD0),
    WH is rationalize(WH0),
    WC is rationalize(WC0),
    WD is rationalize(WD0),
    SumaPesos is WH + WC + WD,
    PuntajeExacto is (WH * SH + WC * SC + WD * SD) rdiv SumaPesos * 100,
    Habilidad is SH * 100,
    Carga is SC * 100,
    Desempeno is SD * 100,
    racional_a_numero(PuntajeExacto, Puntaje),
    racional_a_numero(Habilidad, HabilidadNumero),
    racional_a_numero(Carga, CargaNumero),
    racional_a_numero(Desempeno, DesempenoNumero).

%% puntaje_tarea(+Tarea, +Emp, +Fecha, -Candidato)
%% No comprueba exclusiones; es solo el calculo. Lanza error si la tarea o el
%% empleado no existen y falla si el empleado no tiene la habilidad.
puntaje_tarea(Tarea, Emp, Fecha, Candidato) :-
    validar_consulta_asignacion(Tarea, Emp, Fecha),
    tarea(Tarea, _, HabilidadReq, Horas, _, _),
    habilidad(Emp, HabilidadReq, Nivel),
    puntaje_candidato(Emp, Fecha, Nivel, Horas, 0, Candidato, _, _).

% ===============================================================
% Ranking y mejor empleado (D8)
% ===============================================================

%% ranking_con_carga(+Tarea, +Fecha, +Extras, -Ranking)
%% Igual que ranking_tarea/3 pero suma las horas simuladas de Extras
%% ([Emp-Horas, ...]) a la carga actual. Uso interno de las sugerencias.
ranking_con_carga(Tarea, Fecha, Extras, Ranking) :-
    validar_tarea_asignable(Tarea),
    validar_fecha(Fecha),
    tarea(Tarea, _, HabilidadReq, Horas, _, _),
    findall(fila(Emp, PuntajeExacto, Nivel, Carga, Candidato),
            ( habilidad(Emp, HabilidadReq, Nivel),
              \+ motivo_exclusion(Tarea, Emp, Fecha, _),
              extra_de(Emp, Extras, Extra),
              puntaje_candidato(Emp, Fecha, Nivel, Horas, Extra,
                                Candidato, PuntajeExacto, Carga) ),
            Filas),
    ordenar_ranking(Filas, Ranking).

%% ranking_tarea(+Tarea, +Fecha, -Ranking)
%% Solo candidatos no excluidos, en el orden de D8; [] si no hay.
ranking_tarea(Tarea, Fecha, Ranking) :-
    ranking_con_carga(Tarea, Fecha, [], Ranking).

%% ordenar_ranking(+Filas, -Ranking)
%% sort/4 estable de menos a mas significativo: id, carga, nivel y puntaje.
ordenar_ranking(Filas, Ranking) :-
    sort(1, @=<, Filas, PorId),
    sort(4, @=<, PorId, PorCarga),
    sort(3, @>=, PorCarga, PorNivel),
    sort(2, @>=, PorNivel, PorPuntaje),
    filas_a_candidatos(PorPuntaje, Ranking).

filas_a_candidatos([], []).
filas_a_candidatos([fila(_, _, _, _, Candidato)|Filas],
                   [Candidato|Candidatos]) :-
    filas_a_candidatos(Filas, Candidatos).

%% mejor_empleado(+Tarea, +Fecha, -Emp, -Puntaje): falla sin candidatos.
mejor_empleado(Tarea, Fecha, Emp, Puntaje) :-
    ranking_tarea(Tarea, Fecha, [candidato(Emp, Puntaje, _, _, _)|_]).

% ===============================================================
% Sugerencias voraces (D12)
% ===============================================================

%% tareas_sugeribles(-Tareas)
%% Pendientes sin responsable, ordenadas por prioridad descendente, horas
%% descendentes e id ascendente (con horas exactas, D9).
tareas_sugeribles(Tareas) :-
    findall(fila_tarea(Tarea, Peso, Horas),
            ( tarea(Tarea, _, _, Horas0, Prioridad, pendiente),
              \+ asignacion_tarea(Tarea, _),
              prioridad_tarea(Prioridad, Peso),
              Horas is rationalize(Horas0) ),
            Filas0),
    sort(1, @=<, Filas0, PorId),
    sort(3, @>=, PorId, PorHoras),
    sort(2, @>=, PorHoras, PorPrioridad),
    filas_tarea_a_ids(PorPrioridad, Tareas).

filas_tarea_a_ids([], []).
filas_tarea_a_ids([fila_tarea(Tarea, _, _)|Filas], [Tarea|Tareas]) :-
    filas_tarea_a_ids(Filas, Tareas).

%% sugerir_asignaciones(+Fecha, -Sugerencias)
%% No modifica la base. Resultado en el orden de procesamiento:
%% sugerencia(Tarea, Emp, Puntaje) o sin_candidato(Tarea).
sugerir_asignaciones(Fecha, Sugerencias) :-
    validar_fecha(Fecha),
    tareas_sugeribles(Tareas),
    sugerir_lista(Tareas, Fecha, [], Sugerencias).

sugerir_lista([], _, _, []).
sugerir_lista([Tarea|Tareas], Fecha, Extras,
              [Sugerencia|Sugerencias]) :-
    (   mejor_con_carga(Tarea, Fecha, Extras, Emp, Puntaje)
    ->  Sugerencia = sugerencia(Tarea, Emp, Puntaje),
        tarea(Tarea, _, _, Horas, _, _),
        sumar_extra(Emp, Horas, Extras, Extras1)
    ;   Sugerencia = sin_candidato(Tarea),
        Extras1 = Extras
    ),
    sugerir_lista(Tareas, Fecha, Extras1, Sugerencias).

%% mejor_con_carga(+Tarea, +Fecha, +Extras, -Emp, -Puntaje): falla sin candidatos.
mejor_con_carga(Tarea, Fecha, Extras, Emp, Puntaje) :-
    ranking_con_carga(Tarea, Fecha, Extras,
                      [candidato(Emp, Puntaje, _, _, _)|_]).

%% extra_de(+Emp, +Extras, -Horas): carga simulada acumulada (0 si no hay).
extra_de(Emp, Extras, Horas) :-
    (   memberchk(Emp-Horas0, Extras)
    ->  Horas = Horas0
    ;   Horas = 0
    ).

%% sumar_extra(+Emp, +Horas, +Extras, -Extras1): suma exacta de horas.
sumar_extra(Emp, Horas, Extras, Extras1) :-
    H is rationalize(Horas),
    (   select(Emp-Actual, Extras, Resto)
    ->  Nueva is Actual + H,
        Extras1 = [Emp-Nueva|Resto]
    ;   Extras1 = [Emp-H|Extras]
    ).

%% confirmar_sugerencias(+Sugerencias, +Fecha)
%% Aplica las sugerencias con asignar_tarea/3 de forma atomica: si una falla,
%% restaura las asignaciones de tarea y relanza el error. sin_candidato/1 se
%% ignora (no hay nada que asignar).
confirmar_sugerencias(Sugerencias, Fecha) :-
    validar_fecha(Fecha),
    findall(asignacion_tarea(Tarea, Emp),
            asignacion_tarea(Tarea, Emp), Antes),
    catch(confirmar_lista(Sugerencias, Fecha),
          Error,
          ( restaurar_asignaciones_tarea(Antes), throw(Error) )).

confirmar_lista([], _).
confirmar_lista([sugerencia(Tarea, Emp, _)|Sugerencias], Fecha) :-
    asignar_tarea(Tarea, Emp, Fecha),
    confirmar_lista(Sugerencias, Fecha).
confirmar_lista([sin_candidato(_)|Sugerencias], Fecha) :-
    confirmar_lista(Sugerencias, Fecha).
confirmar_lista([Sugerencia|_], _) :-
    error_rrhh(sugerencia_invalida(Sugerencia)).

restaurar_asignaciones_tarea(Asignaciones) :-
    retractall(asignacion_tarea(_, _)),
    maplist(assertz, Asignaciones).
