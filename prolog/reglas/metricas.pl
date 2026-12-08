:- encoding(utf8).
%% metricas.pl (reglas)
%% Metricas de horas, equidad, nomina, ausentismo, cobertura y violaciones
%% evitadas (Fase 8; RF-05.1, RF-05.2 y RF-05.3).
%%
%% Esquema de datos (datos/metricas.pl):
%%   parametro_nomina(Nombre, Valor)      % no persistente (D9)
%%
%% Decisiones y convenciones:
%%   - Solo lectura (D3): ningun predicado de este modulo modifica asignacion/3,
%%     ausencia/4, empleado/6 ni ningun otro hecho. Lo unico que se escribe son
%%     los parametros de nomina (parametro_nomina/2).
%%   - Fechas explicitas (D1): la semana es cualquier fecha que se normaliza al
%%     lunes con inicio_semana/2; el mes es periodo(Anio, Mes).
%%   - Aritmetica exacta (D2): se opera con rationalize/1 y rdiv y se devuelve
%%     entero cuando el resultado lo es y flotante solo si no. La raiz cuadrada
%%     devuelve entero si el radicando es un cuadrado perfecto y flotante si no.
%%   - Convencion de fallo (D3): las salidas agregadas usan sin_datos en el
%%     campo afectado. Las entradas invalidas lanzan rrhh_error/1.
%%   - Equidad (D4, D5): desviacion estandar POBLACIONAL (divide entre N) sobre
%%     los empleados del ambito, incluidos los que tienen 0 horas.
%%   - Nomina (D6-D12): jornada global (no la del cargo); las extras se deciden
%%     por semana en orden cronologico y un turno puede quedar partido; todas
%%     las horas de un turno nocturno llevan recargo; el recargo es aditivo con
%%     las extras. El mes recibe el coste de cada turno en el mes de su fecha de
%%     inicio. Las ausencias y las tareas no se pagan.
%%   - Ausentismo (D13): rango inclusivo; DiasPosibles son los pares
%%     (empleado, dia) con FechaIngreso =< dia; DiasAusentes los que ademas
%%     tienen ausente/3.
%%   - Cobertura (D14): Requeridas suma Min por fila y dia; Cubiertas suma
%%     min(Min, Cubiertos) (el exceso no suma).
%%   - Violaciones evitadas (D15): se delega en violaciones_evitadas/3 con
%%     Plan = [] sobre las asignaciones existentes; cuenta motivos, no empleados.
%%   - Consolidado (D16): forma estable indicadores(Semana, Horas, Equidad,
%%     Nomina, Ausentismo, Cobertura, ViolacionesEvitadas).
%%
%% Motivos de error propios:
%%   parametro_nomina_invalido(Nombre), valor_parametro_invalido(Nombre, Valor).
%%   (Ademas reutiliza empleado_inexistente/1, depto_inexistente/1,
%%   fecha_invalida/1, periodo_invalido/1, rango_invalido/2 y opcion_invalida/1.)
%%
%% Depende de:
%%   - datos/metricas.pl, datos/empleados.pl, datos/turnos.pl,
%%     datos/ausencias.pl
%%   - reglas/gestion.pl          (asegurar/2, fecha_valida/1)
%%   - reglas/fechas.pl           (dias_entre/3, sumar_dias/3, inicio_semana/2)
%%   - reglas/turnos.pl           (horas_asignadas/3, duracion_turno/2)
%%   - reglas/ausencias.pl        (ausente/3)
%%   - reglas/desempeno.pl        (periodo_valido/1, validar_periodo/1,
%%                                 validar_fecha/1, suma_racional/2,
%%                                 racional_a_numero/2, validar_empleado/1)
%%   - reglas/planificador.pl     (cubiertos_slot/4, necesidades_semana/2,
%%                                 violaciones_evitadas/3)

% ===============================================================
% Parametros de nomina (D9)
% ===============================================================

%% nombre_parametro_nomina(?Nombre): nombres admitidos.
nombre_parametro_nomina(jornada_semanal).
nombre_parametro_nomina(factor_extra).
nombre_parametro_nomina(recargo_nocturno).

%% validar_nombre_parametro_nomina(+Nombre)
validar_nombre_parametro_nomina(Nombre) :-
    (   nombre_parametro_nomina(Nombre)
    ->  true
    ;   error_rrhh(parametro_nomina_invalido(Nombre))
    ).

%% validar_valor_parametro_nomina(+Nombre, +Valor)
%% jornada_semanal > 0; factor_extra >= 1; recargo_nocturno >= 0.
validar_valor_parametro_nomina(jornada_semanal, Valor) :-
    asegurar((number(Valor), Valor > 0),
             valor_parametro_invalido(jornada_semanal, Valor)).
validar_valor_parametro_nomina(factor_extra, Valor) :-
    asegurar((number(Valor), Valor >= 1),
             valor_parametro_invalido(factor_extra, Valor)).
validar_valor_parametro_nomina(recargo_nocturno, Valor) :-
    asegurar((number(Valor), Valor >= 0),
             valor_parametro_invalido(recargo_nocturno, Valor)).

%% establecer_parametro_nomina(+Nombre, +Valor)
%% Valida nombre y valor antes de escribir; ante cualquier error no modifica.
establecer_parametro_nomina(Nombre, Valor) :-
    validar_nombre_parametro_nomina(Nombre),
    validar_valor_parametro_nomina(Nombre, Valor),
    retractall(parametro_nomina(Nombre, _)),
    assertz(parametro_nomina(Nombre, Valor)).

%% parametro_nomina_valor(+Nombre, -Valor)
parametro_nomina_valor(Nombre, Valor) :-
    validar_nombre_parametro_nomina(Nombre),
    parametro_nomina(Nombre, Valor).

%% restablecer_parametros_nomina/0: vuelve a los valores por defecto (D9).
restablecer_parametros_nomina :-
    retractall(parametro_nomina(_, _)),
    assertz(parametro_nomina(jornada_semanal, 40)),
    assertz(parametro_nomina(factor_extra, 1.5)),
    assertz(parametro_nomina(recargo_nocturno, 0.25)).

% ===============================================================
% Opciones y ambito
% ===============================================================

%% validar_opciones_metricas(+Opciones)
%% Solo se admite departamento(Depto). Cualquier otra opcion lanza
%% opcion_invalida/1 y un departamento inexistente depto_inexistente/1.
validar_opciones_metricas(Opciones) :-
    (   is_list(Opciones)
    ->  true
    ;   error_rrhh(opcion_invalida(Opciones))
    ),
    forall(member(Opcion, Opciones), validar_opcion_metrica(Opcion)).

validar_opcion_metrica(departamento(Depto)) :-
    !,
    asegurar((atom(Depto), depto(Depto, _)), depto_inexistente(Depto)).
validar_opcion_metrica(Opcion) :-
    error_rrhh(opcion_invalida(Opcion)).

%% empleados_ambito(+Opciones, -Empleados)
%% Ids ordenados del ambito; por defecto todos los empleados.
empleados_ambito(Opciones, Empleados) :-
    validar_opciones_metricas(Opciones),
    findall(Emp,
            ( empleado(Emp, _, _, Depto, _, _),
              en_ambito_depto(Depto, Opciones) ),
            Empleados0),
    sort(Empleados0, Empleados).

en_ambito_depto(Depto, Opciones) :-
    (   member(departamento(D), Opciones)
    ->  Depto == D
    ;   true
    ).

%% validar_semana_metrica(+Semana, -Lunes)
validar_semana_metrica(Semana0, Lunes) :-
    asegurar(fecha_valida(Semana0), fecha_invalida(Semana0)),
    inicio_semana(Semana0, Lunes).

% ===============================================================
% RF-05.1: horas y equidad (D4, D5)
% ===============================================================

%% horas_semana(+Semana, +Opciones, -Horas)
%% [horas(Emp, H), ...] por id, incluidos los empleados con 0 horas.
horas_semana(Semana0, Opciones, Horas) :-
    validar_semana_metrica(Semana0, Semana),
    empleados_ambito(Opciones, Empleados),
    findall(horas(Emp, H),
            ( member(Emp, Empleados),
              horas_asignadas(Emp, Semana, H) ),
            Horas).

%% equidad_semana(+Semana, +Opciones, -Equidad)
%% equidad(N, Media, Varianza, Desviacion, Minimo, Maximo); sin_datos si N = 0.
equidad_semana(Semana0, Opciones, Equidad) :-
    horas_semana(Semana0, Opciones, Horas),
    findall(H, member(horas(_, H), Horas), Valores),
    length(Valores, N),
    (   N =:= 0
    ->  Equidad = sin_datos
    ;   suma_racional(Valores, Suma),
        Media is Suma rdiv N,
        desviaciones_cuadradas(Valores, Media, Cuadrados),
        suma_racional(Cuadrados, SumaCuadrados),
        Varianza is SumaCuadrados rdiv N,
        raiz_cuadrada_exacta(Varianza, Desviacion),
        min_list(Valores, Minimo),
        max_list(Valores, Maximo),
        racional_a_numero(Media, MediaNumero),
        racional_a_numero(Varianza, VarianzaNumero),
        racional_a_numero(Minimo, MinimoNumero),
        racional_a_numero(Maximo, MaximoNumero),
        Equidad = equidad(N, MediaNumero, VarianzaNumero, Desviacion,
                          MinimoNumero, MaximoNumero)
    ).

%% desviaciones_cuadradas(+Valores, +Media, -Cuadrados)
desviaciones_cuadradas([], _, []).
desviaciones_cuadradas([Valor|Valores], Media, [Cuadrado|Cuadrados]) :-
    R is rationalize(Valor),
    Diferencia is R - Media,
    Cuadrado is Diferencia * Diferencia,
    desviaciones_cuadradas(Valores, Media, Cuadrados).

%% raiz_cuadrada_exacta(+Racional, -Raiz)
%% Entero si el radicando es un entero cuadrado perfecto; flotante en otro caso.
raiz_cuadrada_exacta(Racional, Raiz) :-
    (   integer(Racional)
    ->  Entera is round(sqrt(Racional)),
        (   Entera * Entera =:= Racional
        ->  Raiz = Entera
        ;   Raiz is float(sqrt(Racional))
        )
    ;   Raiz is float(sqrt(Racional))
    ).

% ===============================================================
% RF-05.2: nomina (D6-D12)
% ===============================================================

%% salario_hora(+Emp, -Salario): salario por hora como racional.
salario_hora(Emp, Salario) :-
    empleado(Emp, _, _, _, Salario0, _),
    Salario is rationalize(Salario0).

%% lineas_semana(+Emp, +Lunes, -Lineas)
%% [linea(Fecha, Turno, Normales, Extras, Nocturnas, Pago), ...] cronologico,
%% con valores exactos. Las extras se acumulan en orden de fecha (D7).
lineas_semana(Emp, Semana, Lineas) :-
    findall(Fecha-Turno,
            ( asignacion(Emp, Fecha, Turno),
              inicio_semana(Fecha, Semana) ),
            Pares0),
    keysort(Pares0, Pares),
    parametro_nomina_valor(jornada_semanal, Jornada0),
    Jornada is rationalize(Jornada0),
    parametro_nomina_valor(factor_extra, Factor0),
    Factor is rationalize(Factor0),
    parametro_nomina_valor(recargo_nocturno, Recargo0),
    Recargo is rationalize(Recargo0),
    salario_hora(Emp, Salario),
    lineas_acumuladas(Pares, Jornada, Factor, Recargo, Salario, 0, Lineas).

%% lineas_acumuladas(+Pares, +Jornada, +Factor, +Recargo, +Salario,
%%                   +Acumulado, -Lineas)
lineas_acumuladas([], _, _, _, _, _, []).
lineas_acumuladas([Fecha-Turno|Pares], Jornada, Factor, Recargo, Salario,
                  Acumulado, [Linea|Lineas]) :-
    duracion_turno(Turno, Horas0),
    Horas is rationalize(Horas0),
    Restante is Jornada - Acumulado,
    (   Restante > 0
    ->  Normales is min(Horas, Restante)
    ;   Normales = 0
    ),
    Extras is Horas - Normales,
    turno(Turno, _, _, Nocturno),
    (   Nocturno == si
    ->  Nocturnas = Horas
    ;   Nocturnas = 0
    ),
    Pago is Salario * (Normales + Extras * Factor)
            + Salario * Recargo * Nocturnas,
    Acumulado1 is Acumulado + Normales,
    Linea = linea(Fecha, Turno, Normales, Extras, Nocturnas, Pago),
    lineas_acumuladas(Pares, Jornada, Factor, Recargo, Salario, Acumulado1,
                      Lineas).

%% linea_a_numero(+LineaExacta, -Linea)
linea_a_numero(linea(Fecha, Turno, Normales, Extras, Nocturnas, Pago),
               linea(Fecha, Turno, N, E, No, P)) :-
    racional_a_numero(Normales, N),
    racional_a_numero(Extras, E),
    racional_a_numero(Nocturnas, No),
    racional_a_numero(Pago, P).

%% turnos_pagados(+Emp, +Semana, -Lineas)
%% Lineas de la semana en orden cronologico, con el reparto normal/extra.
turnos_pagados(Emp, Semana0, Lineas) :-
    validar_empleado(Emp),
    validar_semana_metrica(Semana0, Semana),
    lineas_semana(Emp, Semana, Exactas),
    maplist(linea_a_numero, Exactas, Lineas).

%% nomina_empleado(+Emp, +Semana, -Nomina)
%% nomina(Normales, Extras, Nocturnas, PagoNormal, PagoExtra, Recargo, Total).
nomina_empleado(Emp, Semana0, Nomina) :-
    validar_empleado(Emp),
    validar_semana_metrica(Semana0, Semana),
    lineas_semana(Emp, Semana, Lineas),
    nomina_de_lineas(Emp, Lineas, Nomina).

%% nomina_de_lineas(+Emp, +Lineas, -Nomina)
nomina_de_lineas(Emp, Lineas, Nomina) :-
    salario_hora(Emp, Salario),
    parametro_nomina_valor(factor_extra, Factor0),
    Factor is rationalize(Factor0),
    parametro_nomina_valor(recargo_nocturno, Recargo0),
    Recargo is rationalize(Recargo0),
    sumar_horas_lineas(Lineas, Normales, Extras, Nocturnas),
    PagoNormal is Salario * Normales,
    PagoExtra is Salario * Extras * Factor,
    RecargoTotal is Salario * Recargo * Nocturnas,
    Total is PagoNormal + PagoExtra + RecargoTotal,
    racional_a_numero(Normales, NormalesNumero),
    racional_a_numero(Extras, ExtrasNumero),
    racional_a_numero(Nocturnas, NocturnasNumero),
    racional_a_numero(PagoNormal, PagoNormalNumero),
    racional_a_numero(PagoExtra, PagoExtraNumero),
    racional_a_numero(RecargoTotal, RecargoNumero),
    racional_a_numero(Total, TotalNumero),
    Nomina = nomina(NormalesNumero, ExtrasNumero, NocturnasNumero,
                    PagoNormalNumero, PagoExtraNumero, RecargoNumero,
                    TotalNumero).

%% sumar_horas_lineas(+Lineas, -Normales, -Extras, -Nocturnas)
sumar_horas_lineas([], 0, 0, 0).
sumar_horas_lineas([linea(_, _, N, E, No, _)|Lineas], Normales, Extras,
                   Nocturnas) :-
    sumar_horas_lineas(Lineas, N0, E0, No0),
    Normales is N + N0,
    Extras is E + E0,
    Nocturnas is No + No0.

%% nomina_semana(+Semana, +Opciones, -Resultado)
%% nomina_semana([Emp-Nomina, ...], Total); incluye a los empleados sin horas.
nomina_semana(Semana0, Opciones, Resultado) :-
    validar_semana_metrica(Semana0, Semana),
    empleados_ambito(Opciones, Empleados),
    findall(Emp-Nomina,
            ( member(Emp, Empleados),
              nomina_empleado(Emp, Semana, Nomina) ),
            Lista),
    sumar_totales(Lista, Total),
    Resultado = nomina_semana(Lista, Total).

%% nomina_mes(+Periodo, +Opciones, -Resultado)
%% D11: cada turno aporta su coste al mes de su fecha de inicio; las extras se
%% deciden por semana (no se recalculan al cortar el mes).
nomina_mes(Periodo, Opciones, Resultado) :-
    validar_periodo(Periodo),
    empleados_ambito(Opciones, Empleados),
    findall(Emp-Nomina,
            ( member(Emp, Empleados),
              nomina_mes_empleado(Emp, Periodo, Nomina) ),
            Lista),
    sumar_totales(Lista, Total),
    Resultado = nomina_mes(Lista, Total).

%% nomina_mes_empleado(+Emp, +Periodo, -Nomina)
nomina_mes_empleado(Emp, Periodo, Nomina) :-
    findall(Semana,
            ( asignacion(Emp, Fecha, _),
              inicio_semana(Fecha, Semana) ),
            Semanas0),
    sort(Semanas0, Semanas),
    findall(Linea,
            ( member(Semana, Semanas),
              lineas_semana(Emp, Semana, Lineas),
              member(Linea, Lineas),
              fecha_en_periodo(Linea, Periodo) ),
            LineasMes),
    nomina_de_lineas(Emp, LineasMes, Nomina).

%% fecha_en_periodo(+Linea, +Periodo)
fecha_en_periodo(linea(Fecha, _, _, _, _, _), periodo(Anio, Mes)) :-
    Fecha = date(Anio, Mes, _).

%% sumar_totales(+Lista, -Total): suma los Total de [Emp-Nomina, ...].
sumar_totales([], 0).
sumar_totales([_-nomina(_, _, _, _, _, _, Total)|Lista], Suma) :-
    sumar_totales(Lista, Suma0),
    Suma is Total + Suma0.

% ===============================================================
% RF-05.3: ausentismo (D13)
% ===============================================================

%% ausentismo(+Ini, +Fin, +Opciones, -Resultado)
%% ausentismo(Ausentes, Posibles, Tasa, PorTipo); rango inclusivo.
ausentismo(Ini, Fin, Opciones, Resultado) :-
    validar_fecha(Ini),
    validar_fecha(Fin),
    asegurar(Ini @=< Fin, rango_invalido(Ini, Fin)),
    empleados_ambito(Opciones, Empleados),
    dias_entre(Ini, Fin, Dias),
    findall(Emp-Fecha,
            ( member(Emp, Empleados),
              between(0, Dias, Desplazamiento),
              sumar_dias(Ini, Desplazamiento, Fecha),
              fecha_ingresada(Emp, Fecha) ),
            PosiblesPares),
    length(PosiblesPares, Posibles),
    findall(Emp-Fecha-Tipo,
            ( member(Emp, Empleados),
              between(0, Dias, Desplazamiento),
              sumar_dias(Ini, Desplazamiento, Fecha),
              fecha_ingresada(Emp, Fecha),
              ausente(Emp, Fecha, Tipo) ),
            Ausencias),
    length(Ausencias, Ausentes),
    (   Posibles =:= 0
    ->  Tasa = sin_datos
    ;   TasaExacta is Ausentes rdiv Posibles * 100,
        racional_a_numero(TasaExacta, Tasa)
    ),
    findall(Tipo-Cantidad,
            ( tipo_ausencia(Tipo),
              include(es_tipo_ausencia(Tipo), Ausencias, DelTipo),
              length(DelTipo, Cantidad) ),
            PorTipo),
    Resultado = ausentismo(Ausentes, Posibles, Tasa, PorTipo).

%% fecha_ingresada(+Emp, +Fecha): el empleado ya habia ingresado ese dia.
fecha_ingresada(Emp, Fecha) :-
    empleado(Emp, _, _, _, _, Ingreso),
    Ingreso @=< Fecha.

%% es_tipo_ausencia(+Tipo, +Ausencia)
es_tipo_ausencia(Tipo, _-_-T) :-
    T == Tipo.

% ===============================================================
% RF-05.3: cobertura (D14)
% ===============================================================

%% cobertura_semana(+Semana, -Resultado)
%% cobertura(Requeridas, Cubiertas, Porcentaje, PorDepto, Incompletos).
cobertura_semana(Semana0, Resultado) :-
    validar_semana_metrica(Semana0, Semana),
    findall(Depto-Turno-Min,
            cobertura_requerida(Depto, Turno, Min),
            Filas),
    (   Filas == []
    ->  Resultado = cobertura(0, 0, sin_datos, [], [])
    ;   datos_cobertura(Semana, Filas, Datos),
        sumar_requeridas(Datos, Requeridas),
        sumar_cubiertas(Datos, Cubiertas),
        porcentaje(Cubiertas, Requeridas, Porcentaje),
        departamentos_cobertura(Datos, PorDepto),
        necesidades_semana(Semana, Incompletos),
        Resultado = cobertura(Requeridas, Cubiertas, Porcentaje, PorDepto,
                              Incompletos)
    ).

%% datos_cobertura(+Semana, +Filas, -Datos)
%% Una fila por (Depto, Turno, dia) con los cubiertos reales.
datos_cobertura(Semana, Filas, Datos) :-
    findall(fila(Depto, Fecha, Turno, Min, Cubiertos),
            ( member(Depto-Turno-Min, Filas),
              between(0, 6, Desplazamiento),
              sumar_dias(Semana, Desplazamiento, Fecha),
              cubiertos_slot(Depto, Fecha, Turno, Cubiertos) ),
            Datos).

sumar_requeridas([], 0).
sumar_requeridas([fila(_, _, _, Min, _)|Datos], Suma) :-
    sumar_requeridas(Datos, Suma0),
    Suma is Min + Suma0.

sumar_cubiertas([], 0).
sumar_cubiertas([fila(_, _, _, Min, Cubiertos)|Datos], Suma) :-
    Cubre is min(Min, Cubiertos),
    sumar_cubiertas(Datos, Suma0),
    Suma is Cubre + Suma0.

porcentaje(_, 0, sin_datos) :-
    !.
porcentaje(Cubiertas, Requeridas, Porcentaje) :-
    Exacto is Cubiertas rdiv Requeridas * 100,
    racional_a_numero(Exacto, Porcentaje).

%% departamentos_cobertura(+Datos, -PorDepto)
%% [depto(Depto, Requeridas, Cubiertas, Porcentaje), ...] ordenado por depto.
departamentos_cobertura(Datos, PorDepto) :-
    findall(Depto, member(fila(Depto, _, _, _, _), Datos), Deptos0),
    sort(Deptos0, Deptos),
    findall(depto(Depto, Requeridas, Cubiertas, Porcentaje),
            ( member(Depto, Deptos),
              findall(fila(Depto, Fecha, Turno, Min, Cubiertos),
                      member(fila(Depto, Fecha, Turno, Min, Cubiertos), Datos),
                      FilasDepto),
              sumar_requeridas(FilasDepto, Requeridas),
              sumar_cubiertas(FilasDepto, Cubiertas),
              porcentaje(Cubiertas, Requeridas, Porcentaje) ),
            PorDepto).

% ===============================================================
% RF-05.3: violaciones evitadas (D15)
% ===============================================================

%% violaciones_evitadas_semana(+Semana, -Conteo)
%% Las siete causas (con N = 0) mas total-Total, en el orden de la Fase 5.
violaciones_evitadas_semana(Semana, Conteo) :-
    violaciones_evitadas(Semana, [], Causas),
    sumar_conteo(Causas, Total),
    append(Causas, [total-Total], Conteo).

sumar_conteo([], 0).
sumar_conteo([_-Cantidad|Conteo], Suma) :-
    sumar_conteo(Conteo, Suma0),
    Suma is Cantidad + Suma0.

% ===============================================================
% Consolidado (D16)
% ===============================================================

%% indicadores_semana(+Semana, -Indicadores)
indicadores_semana(Semana, Indicadores) :-
    indicadores_semana(Semana, [], Indicadores).

%% indicadores_semana(+Semana, +Opciones, -Indicadores)
%% indicadores(Semana, Horas, Equidad, Nomina, Ausentismo, Cobertura,
%%             ViolacionesEvitadas).
indicadores_semana(Semana0, Opciones, Indicadores) :-
    validar_semana_metrica(Semana0, Semana),
    validar_opciones_metricas(Opciones),
    horas_semana(Semana, Opciones, Horas),
    equidad_semana(Semana, Opciones, Equidad),
    nomina_semana(Semana, Opciones, Nomina),
    sumar_dias(Semana, 6, Fin),
    ausentismo(Semana, Fin, Opciones, Ausentismo),
    cobertura_semana(Semana, Cobertura),
    violaciones_evitadas_semana(Semana, Violaciones),
    Indicadores = indicadores(Semana, Horas, Equidad, Nomina, Ausentismo,
                              Cobertura, Violaciones).
