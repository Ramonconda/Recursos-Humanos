:- encoding(utf8).
%% desempeno.pl (reglas)
%% Evaluacion de desempeno: CRUD, parametros, promedio, tendencia,
%% clasificacion, candidato a ascenso, recomendaciones y evaluacion consolidada
%% (Fase 6; RF-01.4, RF-04.1, RF-04.2 y RF-04.3).
%%
%% Esquema de datos (datos/desempeno.pl):
%%   puntuacion(EmpleadoId, periodo(Anio, Mes), Valor)
%%   parametro_desempeno(Nombre, Valor)
%%
%% Convenciones y decisiones:
%%   - Periodo (D1): periodo(Anio, Mes), Anio >= 1900 y Mes en 1..12. El orden
%%     estandar de terminos es cronologico; no se convierte a otra unidad.
%%   - Valor (D2): numero en [0, 100], ambos extremos incluidos.
%%   - Clave natural (D3): (EmpleadoId, Periodo); una puntuacion por periodo.
%%   - Ventana (D4): las ultimas N puntuaciones REGISTRADAS, ordenadas por
%%     periodo; los meses sin dato no se rellenan.
%%   - Datos minimos (D5): con menos de periodos_minimos puntuaciones, los
%%     predicados base (promedio, pendiente, tendencia y clasificacion base)
%%     FALLAN. Solo las salidas agregadas traducen ese fallo a sin_datos.
%%   - Parametros (D6/D12): hechos dinamicos configurables, con validacion de
%%     coherencia del conjunto y SIN persistencia (vuelven a los valores por
%%     defecto al reiniciar).
%%   - Clase base (D7): alto_desempeno si promedio >= umbral_alto; en_riesgo si
%%     promedio < umbral_riesgo; desempeno_estable en otro caso.
%%   - Pendiente (D8): minimos cuadrados sobre posiciones 0..k-1 de la ventana.
%%     Tendencia inclusiva: pendiente >= umbral => sube; <= -umbral => baja.
%%   - Aritmetica exacta (D9): los calculos internos usan racionales
%%     (rationalize/1 y rdiv). Los valores devueltos son enteros cuando lo son
%%     y flotantes en otro caso. Nunca se comparan flotantes en los limites.
%%   - Candidato a ascenso (D10): clase alto, tendencia distinta de baja,
%%     ventana completa, antiguedad minima en meses completos y existencia de
%%     un cargo de nivel superior.
%%   - Recomendaciones (D11): terminos planos recomendacion(Tipo, Motivo),
%%     ordenados por Tipo y sin duplicados. Las de certificaciones son
%%     independientes de que el empleado tenga datos de desempeno.
%%   - Salidas planas y deterministas (D14). evaluacion(Emp, Clases, Tendencia,
%%     Promedio, Recomendaciones).
%%   - Las reglas puras no modifican la base; solo el CRUD escribe.
%%
%% Motivos de error propios:
%%   periodo_invalido(P), valor_invalido(V), puntuacion_duplicada(Emp, P),
%%   puntuacion_inexistente(Emp, P), n_invalido(N),
%%   parametro_desconocido(Nombre), parametro_invalido(Nombre, Valor),
%%   parametros_incoherentes(Detalle).
%%   (Ademas reutiliza empleado_inexistente/1 y fecha_invalida/1 de gestion.pl.)
%%
%% Depende de:
%%   - datos/desempeno.pl, datos/empleados.pl, datos/certificaciones.pl
%%   - reglas/gestion.pl (error_rrhh/1, asegurar/2, existe_empleado/1,
%%     fecha_valida/1)
%%   - reglas/fechas.pl (meses_entre/3)
%%   - reglas/certificaciones.pl (vencida/3, por_vencer/3)
%%
%% Firma estable para fases posteriores: promedio_ventana/2 (Fase 7) y
%% evaluacion/3 (Fase 9).

% ===============================================================
% Utilidades de validacion
% ===============================================================

%% validar_empleado(+Emp): lanza empleado_inexistente/1 si no existe.
validar_empleado(Emp) :-
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)).

%% validar_fecha(+Fecha): lanza fecha_invalida/1 si no es date(A, M, D) valida.
validar_fecha(Fecha) :-
    asegurar(fecha_valida(Fecha), fecha_invalida(Fecha)).

%% periodo_valido(+Periodo)
periodo_valido(periodo(Anio, Mes)) :-
    integer(Anio), Anio >= 1900,
    integer(Mes), between(1, 12, Mes).

%% validar_periodo(+Periodo)
validar_periodo(Periodo) :-
    (   periodo_valido(Periodo)
    ->  true
    ;   error_rrhh(periodo_invalido(Periodo))
    ).

%% validar_valor(+Valor): numero en [0, 100] (D2).
validar_valor(Valor) :-
    (   number(Valor), Valor >= 0, Valor =< 100
    ->  true
    ;   error_rrhh(valor_invalido(Valor))
    ).

% ===============================================================
% CRUD de puntuaciones
% ===============================================================

%% registrar_puntuacion(+Emp, +Periodo, +Valor)
%% Valida empleado, periodo, valor y clave no duplicada antes de escribir.
registrar_puntuacion(Emp, Periodo, Valor) :-
    validar_empleado(Emp),
    validar_periodo(Periodo),
    validar_valor(Valor),
    (   puntuacion(Emp, Periodo, _)
    ->  error_rrhh(puntuacion_duplicada(Emp, Periodo))
    ;   true
    ),
    assertz(puntuacion(Emp, Periodo, Valor)).

%% modificar_puntuacion(+Emp, +Periodo, +NuevoValor)
%% Unico campo mutable: el valor. La clave no cambia.
modificar_puntuacion(Emp, Periodo, NuevoValor) :-
    validar_empleado(Emp),
    validar_periodo(Periodo),
    validar_valor(NuevoValor),
    (   puntuacion(Emp, Periodo, _)
    ->  true
    ;   error_rrhh(puntuacion_inexistente(Emp, Periodo))
    ),
    retract(puntuacion(Emp, Periodo, _)),
    assertz(puntuacion(Emp, Periodo, NuevoValor)).

%% eliminar_puntuacion(+Emp, +Periodo)
eliminar_puntuacion(Emp, Periodo) :-
    validar_empleado(Emp),
    validar_periodo(Periodo),
    (   puntuacion(Emp, Periodo, _)
    ->  true
    ;   error_rrhh(puntuacion_inexistente(Emp, Periodo))
    ),
    retract(puntuacion(Emp, Periodo, _)).

% ===============================================================
% Consultas de puntuaciones
% ===============================================================

%% puntuaciones_de(+Emp, -Lista): [Periodo-Valor, ...] ordenada por periodo.
puntuaciones_de(Emp, Lista) :-
    validar_empleado(Emp),
    findall(Periodo-Valor, puntuacion(Emp, Periodo, Valor), Pares),
    msort(Pares, Lista).

%% ultimas_puntuaciones(+Emp, +N, -Lista)
%% Las ultimas N registradas (o todas si hay menos), ordenadas por periodo.
ultimas_puntuaciones(Emp, N, Lista) :-
    validar_n(N),
    validar_empleado(Emp),
    puntuaciones_de(Emp, Todas),
    invertir(Todas, Invertidas),
    tomar(N, Invertidas, Tomadas),
    invertir(Tomadas, Lista).

%% validar_n(+N): N entero >= 1.
validar_n(N) :-
    (   integer(N), N >= 1
    ->  true
    ;   error_rrhh(n_invalido(N))
    ).

invertir(Lista, Invertida) :-
    invertir(Lista, [], Invertida).

invertir([], Acumulada, Acumulada).
invertir([X|Xs], Acc, Invertida) :-
    invertir(Xs, [X|Acc], Invertida).

tomar(0, _, []) :- !.
tomar(_, [], []) :- !.
tomar(N, [X|Xs], [X|Ys]) :-
    N1 is N - 1,
    tomar(N1, Xs, Ys).

% ===============================================================
% Parametros configurables (D6)
% ===============================================================

%% parametro_valido(?Nombre): nombres admitidos.
parametro_valido(ventana).
parametro_valido(periodos_minimos).
parametro_valido(umbral_alto).
parametro_valido(umbral_riesgo).
parametro_valido(umbral_tendencia).
parametro_valido(antiguedad_ascenso).

%% tipo_parametro(+Nombre, -Tipo): entero para contadores/ventanas y numero
%% (entero o decimal) para los umbrales de comparacion.
tipo_parametro(ventana,            entero).
tipo_parametro(periodos_minimos,   entero).
tipo_parametro(umbral_alto,        numero).
tipo_parametro(umbral_riesgo,      numero).
tipo_parametro(umbral_tendencia,   numero).
tipo_parametro(antiguedad_ascenso, entero).

%% valor_de_tipo(+Tipo, +Valor)
valor_de_tipo(entero, Valor) :- !, integer(Valor).
valor_de_tipo(numero, Valor) :- number(Valor).

%% parametro(+Nombre, -Valor): lectura; error si el nombre no existe.
parametro(Nombre, Valor) :-
    (   parametro_valido(Nombre)
    ->  true
    ;   error_rrhh(parametro_desconocido(Nombre))
    ),
    (   parametro_desempeno(Nombre, Valor0)
    ->  Valor = Valor0
    ;   error_rrhh(parametro_desconocido(Nombre))
    ).

%% establecer_parametro(+Nombre, +Valor)
%% Valida nombre, tipo (entero o numero segun el parametro) y coherencia del
%% conjunto resultante antes de escribir. Ante cualquier error no se modifica
%% ningun parametro.
establecer_parametro(Nombre, Valor) :-
    (   parametro_valido(Nombre)
    ->  true
    ;   error_rrhh(parametro_desconocido(Nombre))
    ),
    tipo_parametro(Nombre, Tipo),
    (   valor_de_tipo(Tipo, Valor)
    ->  true
    ;   error_rrhh(parametro_invalido(Nombre, Valor))
    ),
    findall(N-V, parametro_desempeno(N, V), Actuales),
    sustituir_parametro(Nombre, Valor, Actuales, Propuestos),
    validar_coherencia_parametros(Propuestos),
    retractall(parametro_desempeno(Nombre, _)),
    assertz(parametro_desempeno(Nombre, Valor)).

%% sustituir_parametro(+Nombre, +Valor, +Actuales, -Propuestos)
sustituir_parametro(Nombre, Valor, Actuales, Propuestos) :-
    quitar_parametro(Nombre, Actuales, Resto),
    Propuestos = [Nombre-Valor|Resto].

quitar_parametro(_, [], []).
quitar_parametro(Nombre, [N-_|Resto], Resultado) :-
    N == Nombre,
    !,
    quitar_parametro(Nombre, Resto, Resultado).
quitar_parametro(Nombre, [Par|Resto], [Par|Resultado]) :-
    quitar_parametro(Nombre, Resto, Resultado).

%% validar_coherencia_parametros(+Lista)
%% Comprueba D6 sobre el conjunto completo: 2 <= periodos_minimos <= ventana;
%% 0 <= umbral_riesgo < umbral_alto <= 100; umbral_tendencia > 0;
%% antiguedad_ascenso >= 0.
validar_coherencia_parametros(Parametros) :-
    memberchk(periodos_minimos-Minimos, Parametros),
    memberchk(ventana-Ventana, Parametros),
    (   2 =< Minimos, Minimos =< Ventana
    ->  true
    ;   error_rrhh(parametros_incoherentes(periodos_minimos(Minimos, Ventana)))
    ),
    memberchk(umbral_riesgo-Riesgo, Parametros),
    memberchk(umbral_alto-Alto, Parametros),
    (   0 =< Riesgo, Riesgo < Alto, Alto =< 100
    ->  true
    ;   error_rrhh(parametros_incoherentes(umbrales(Riesgo, Alto)))
    ),
    memberchk(umbral_tendencia-Tendencia, Parametros),
    (   Tendencia > 0
    ->  true
    ;   error_rrhh(parametros_incoherentes(umbral_tendencia(Tendencia)))
    ),
    memberchk(antiguedad_ascenso-Antiguedad, Parametros),
    (   Antiguedad >= 0
    ->  true
    ;   error_rrhh(parametros_incoherentes(antiguedad_ascenso(Antiguedad)))
    ).

% ===============================================================
% Aritmetica exacta y ventana
% ===============================================================

%% valores_de(+Pares, -Valores): extrae los valores de [Periodo-Valor, ...].
valores_de([], []).
valores_de([_-Valor|Pares], [Valor|Valores]) :-
    valores_de(Pares, Valores).

%% suma_racional(+Valores, -Suma): suma exacta de los valores.
suma_racional([], 0).
suma_racional([Valor|Valores], Suma) :-
    R is rationalize(Valor),
    suma_racional(Valores, Suma0),
    Suma is Suma0 + R.

%% racional_a_numero(+Racional, -Numero): entero si lo es, flotante si no (D9).
racional_a_numero(Racional, Numero) :-
    (   integer(Racional)
    ->  Numero = Racional
    ;   Numero is float(Racional)
    ).

%% promedio_exacto(+Emp, -Racional): promedio de la ventana como racional.
promedio_exacto(Emp, Promedio) :-
    parametro(ventana, Ventana),
    parametro(periodos_minimos, Minimos),
    ultimas_puntuaciones(Emp, Ventana, Ultimas),
    length(Ultimas, K),
    K >= Minimos,
    valores_de(Ultimas, Valores),
    suma_racional(Valores, Suma),
    Promedio is Suma rdiv K.

%% promedio_ventana(+Emp, -Promedio)
%% Media de la ventana configurada (D4, D5, D7, D9). Falla con datos
%% insuficientes. Firma estable para la Fase 7.
promedio_ventana(Emp, Promedio) :-
    validar_empleado(Emp),
    promedio_exacto(Emp, Exacto),
    racional_a_numero(Exacto, Promedio).

%% sumas_pendiente(+Valores, -Sx, -Sy, -Sxx, -Sxy)
%% Sumas de minimos cuadrados sobre las posiciones 0..k-1 (D8).
sumas_pendiente(Valores, Sx, Sy, Sxx, Sxy) :-
    sumas_pendiente(Valores, 0, 0, 0, 0, 0, Sx, Sy, Sxx, Sxy).

sumas_pendiente([], _, Sx, Sy, Sxx, Sxy, Sx, Sy, Sxx, Sxy).
sumas_pendiente([Valor|Valores], I, Sx0, Sy0, Sxx0, Sxy0, Sx, Sy, Sxx, Sxy) :-
    R is rationalize(Valor),
    Sx1 is Sx0 + I,
    Sy1 is Sy0 + R,
    Sxx1 is Sxx0 + I * I,
    Sxy1 is Sxy0 + I * R,
    I1 is I + 1,
    sumas_pendiente(Valores, I1, Sx1, Sy1, Sxx1, Sxy1, Sx, Sy, Sxx, Sxy).

%% pendiente_de_valores(+Valores, -Pendiente): racional exacto.
pendiente_de_valores(Valores, Pendiente) :-
    length(Valores, K),
    K >= 2,
    sumas_pendiente(Valores, Sx, Sy, Sxx, Sxy),
    Numerador is K * Sxy - Sx * Sy,
    Denominador is K * Sxx - Sx * Sx,
    Pendiente is Numerador rdiv Denominador.

%% pendiente_exacta(+Emp, -Pendiente): pendiente de la ventana configurada.
pendiente_exacta(Emp, Pendiente) :-
    parametro(ventana, Ventana),
    parametro(periodos_minimos, Minimos),
    ultimas_puntuaciones(Emp, Ventana, Ultimas),
    length(Ultimas, K),
    K >= Minimos,
    valores_de(Ultimas, Valores),
    pendiente_de_valores(Valores, Pendiente).

%% pendiente_ventana(+Emp, -Pendiente): version numerica de la pendiente.
pendiente_ventana(Emp, Pendiente) :-
    validar_empleado(Emp),
    pendiente_exacta(Emp, Exacta),
    racional_a_numero(Exacta, Pendiente).

%% comparar_tendencia(+Pendiente, -Tendencia)
%% Umbral inclusivo en ambos extremos (D8).
comparar_tendencia(Pendiente, Tendencia) :-
    parametro(umbral_tendencia, Umbral0),
    Umbral is rationalize(Umbral0),
    (   Pendiente >= Umbral
    ->  Tendencia = sube
    ;   Pendiente =< -Umbral
    ->  Tendencia = baja
    ;   Tendencia = estable
    ).

%% tendencia(+Emp, -Tendencia): con la ventana configurada.
tendencia(Emp, Tendencia) :-
    validar_empleado(Emp),
    pendiente_exacta(Emp, Pendiente),
    comparar_tendencia(Pendiente, Tendencia).

%% tendencia(+Emp, +N, -Tendencia)
%% Con una ventana explicita N >= 2 y al menos N puntuaciones registradas.
tendencia(Emp, N, Tendencia) :-
    (   integer(N), N >= 2
    ->  true
    ;   error_rrhh(n_invalido(N))
    ),
    validar_empleado(Emp),
    ultimas_puntuaciones(Emp, N, Ultimas),
    length(Ultimas, K),
    K >= N,
    valores_de(Ultimas, Valores),
    pendiente_de_valores(Valores, Pendiente),
    comparar_tendencia(Pendiente, Tendencia).

% ===============================================================
% Clasificacion y candidato a ascenso
% ===============================================================

%% clasificacion_base(+Emp, -Clase): alto_desempeno | desempeno_estable |
%% en_riesgo. Limites: alto inclusivo, riesgo exclusivo (D7). Falla sin datos.
clasificacion_base(Emp, Clase) :-
    validar_empleado(Emp),
    promedio_exacto(Emp, Promedio),
    parametro(umbral_alto, Alto0),
    parametro(umbral_riesgo, Riesgo0),
    Alto is rationalize(Alto0),
    Riesgo is rationalize(Riesgo0),
    (   Promedio >= Alto
    ->  Clase = alto_desempeno
    ;   Promedio < Riesgo
    ->  Clase = en_riesgo
    ;   Clase = desempeno_estable
    ).

%% candidato_a_ascenso(+Emp, +Fecha)
%% D10: todas las condiciones a la vez. Falla (no lanza) si no cumple.
candidato_a_ascenso(Emp, Fecha) :-
    validar_empleado(Emp),
    validar_fecha(Fecha),
    clasificacion_base(Emp, alto_desempeno),
    tendencia(Emp, Tendencia),
    Tendencia \== baja,
    parametro(ventana, Ventana),
    puntuaciones_de(Emp, Todas),
    length(Todas, Registradas),
    Registradas >= Ventana,
    empleado(Emp, _, Cargo, _, _, Ingreso),
    meses_entre(Ingreso, Fecha, Meses),
    parametro(antiguedad_ascenso, Minimos),
    Meses >= Minimos,
    cargo(Cargo, _, _, Nivel),
    existe_cargo_superior(Nivel).

%% existe_cargo_superior(+Nivel): hay algun cargo con nivel estrictamente mayor.
existe_cargo_superior(Nivel) :-
    cargo(_, _, _, OtroNivel),
    OtroNivel > Nivel,
    !.

%% clasificacion(+Emp, +Fecha, -Clases)
%% Clase base y, si procede, candidato_a_ascenso; [sin_datos] si no hay datos.
clasificacion(Emp, Fecha, Clases) :-
    validar_empleado(Emp),
    validar_fecha(Fecha),
    (   clasificacion_base(Emp, Base)
    ->  (   candidato_a_ascenso(Emp, Fecha)
        ->  Clases = [Base, candidato_a_ascenso]
        ;   Clases = [Base]
        )
    ;   Clases = [sin_datos]
    ).

%% clase_base_valida(?Clase)
clase_base_valida(alto_desempeno).
clase_base_valida(desempeno_estable).
clase_base_valida(en_riesgo).

%% empleados_con_clase(+Clase, +Fecha, -Emps): ids ordenados; [] si ninguno.
empleados_con_clase(Clase, Fecha, Emps) :-
    validar_fecha(Fecha),
    findall(Emp,
            ( empleado(Emp, _, _, _, _, _),
              tiene_clase(Clase, Emp, Fecha) ),
            Emps0),
    sort(Emps0, Emps).

tiene_clase(sin_datos, Emp, _) :-
    \+ clasificacion_base(Emp, _).
tiene_clase(candidato_a_ascenso, Emp, Fecha) :-
    candidato_a_ascenso(Emp, Fecha).
tiene_clase(Clase, Emp, _) :-
    clase_base_valida(Clase),
    clasificacion_base(Emp, Clase).

% ===============================================================
% Recomendaciones (D11)
% ===============================================================

%% recomendacion(+Emp, +Fecha, -Recomendacion)
%% Una solucion por recomendacion. Las de certificaciones son independientes de
%% que el empleado tenga datos de desempeno.
recomendacion(Emp, Fecha, Recomendacion) :-
    validar_empleado(Emp),
    validar_fecha(Fecha),
    recomendacion_(Emp, Fecha, Recomendacion).

recomendacion_(Emp, _, capacitacion(desempeno_bajo)) :-
    clasificacion_base(Emp, en_riesgo).
recomendacion_(Emp, _, capacitacion(tendencia_negativa)) :-
    tendencia(Emp, baja).
recomendacion_(Emp, Fecha, capacitacion(certificacion_vencida(Cert))) :-
    setof(C, vencida(Emp, C, Fecha), Certs),
    member(Cert, Certs).
recomendacion_(Emp, Fecha, capacitacion(certificacion_por_vencer(Cert))) :-
    setof(C, por_vencer(Emp, C, Fecha), Certs),
    member(Cert, Certs).
recomendacion_(Emp, _, plan_de_mejora(desempeno_bajo)) :-
    clasificacion_base(Emp, en_riesgo),
    tendencia(Emp, Tendencia),
    Tendencia \== sube.
recomendacion_(Emp, Fecha, ascenso(candidato)) :-
    candidato_a_ascenso(Emp, Fecha).
recomendacion_(Emp, _, bonificacion(alto_desempeno)) :-
    clasificacion_base(Emp, alto_desempeno),
    tendencia(Emp, Tendencia),
    Tendencia \== baja.

%% recomendaciones(+Emp, +Fecha, -Lista)
%% Lista ordenada y sin duplicados. Nunca falla para un empleado y fecha validos.
recomendaciones(Emp, Fecha, Lista) :-
    validar_empleado(Emp),
    validar_fecha(Fecha),
    findall(Recomendacion, recomendacion_(Emp, Fecha, Recomendacion), Todas),
    pares_con_clave(Todas, Pares),
    keysort(Pares, Ordenados),
    valores_de_pares(Ordenados, Lista).

pares_con_clave([], []).
pares_con_clave([Recomendacion|Resto], [Clave-Recomendacion|Pares]) :-
    clave_recomendacion(Recomendacion, Clave),
    pares_con_clave(Resto, Pares).

%% clave_recomendacion(+Recomendacion, -Clave)
%% Orden D11: capacitacion, plan_de_mejora, ascenso y bonificacion. Dentro de
%% capacitacion: desempeno bajo, tendencia negativa, vencidas y por vencer.
clave_recomendacion(capacitacion(desempeno_bajo),                 1-1-'').
clave_recomendacion(capacitacion(tendencia_negativa),             1-2-'').
clave_recomendacion(capacitacion(certificacion_vencida(Cert)),    1-3-Cert).
clave_recomendacion(capacitacion(certificacion_por_vencer(Cert)), 1-4-Cert).
clave_recomendacion(plan_de_mejora(_),                            2-0-'').
clave_recomendacion(ascenso(_),                                   3-0-'').
clave_recomendacion(bonificacion(_),                              4-0-'').

valores_de_pares([], []).
valores_de_pares([_-Valor|Pares], [Valor|Valores]) :-
    valores_de_pares(Pares, Valores).

% ===============================================================
% Evaluacion consolidada (D14)
% ===============================================================

%% evaluacion(+Emp, +Fecha, -Evaluacion)
%% evaluacion(Emp, Clases, Tendencia, Promedio, Recomendaciones). Nunca falla
%% para un empleado y fecha validos; sin datos usa sin_datos en los campos
%% base pero mantiene las recomendaciones de certificaciones.
evaluacion(Emp, Fecha, Evaluacion) :-
    validar_empleado(Emp),
    validar_fecha(Fecha),
    clasificacion(Emp, Fecha, Clases),
    (   tendencia(Emp, Tendencia0)
    ->  Tendencia = Tendencia0
    ;   Tendencia = sin_datos
    ),
    (   promedio_ventana(Emp, Promedio0)
    ->  Promedio = Promedio0
    ;   Promedio = sin_datos
    ),
    recomendaciones(Emp, Fecha, Recomendaciones),
    Evaluacion = evaluacion(Emp, Clases, Tendencia, Promedio, Recomendaciones).
