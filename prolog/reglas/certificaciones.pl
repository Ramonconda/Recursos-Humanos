:- encoding(utf8).
%% certificaciones.pl (reglas)
%% Vigencia, alertas y CRUD de certificaciones (Fase 3, RF-03.1).
%%
%% Esquema de datos (datos/certificaciones.pl):
%%   certificacion(EmpleadoId, NombreCert, FechaVencimiento)
%%   umbral_alerta_certificacion(Dias)
%%
%% Decisiones de diseno:
%%   - La fecha de referencia es SIEMPRE un parametro (D1): ninguna regla llama
%%     a get_time/1, asi se prueba con fechas fijas y la Fase 4 puede evaluar la
%%     vigencia en la fecha del turno.
%%   - Dias = Vencimiento - Fecha. `vencida` si Dias < 0; `por_vencer` si
%%     0 =< Dias =< Umbral; sin alerta si Dias > Umbral. Vencer justo en la
%%     fecha de referencia sigue siendo vigente (Dias = 0).
%%   - certificacion_vigente/3 equivale a Dias >= 0 (incluye las por vencer).
%%   - El umbral se lee de umbral_alerta_certificacion/1 (D4).
%%
%% Convencion de errores: rrhh_error(Motivo). Motivos propios:
%%   certificacion_duplicada(Emp, Cert), certificacion_inexistente(Emp, Cert).
%%   (Ademas reutiliza empleado_inexistente/1, nombre_invalido/1 y
%%   fecha_invalida/1 de gestion.pl.)
%%
%% Depende de:
%%   - datos/certificaciones.pl, datos/empleados.pl
%%   - reglas/gestion.pl  (asegurar/2, existe_empleado/1, texto_valido/1, fecha_valida/1)
%%   - reglas/fechas.pl   (dias_entre/3)

% ===============================================================
% Vigencia
% ===============================================================

%% dias_para_vencer(+Emp, +Cert, +Fecha, -Dias)
%% Dias que faltan para el vencimiento; negativo si ya vencio.
dias_para_vencer(Emp, Cert, Fecha, Dias) :-
    certificacion(Emp, Cert, Vencimiento),
    dias_entre(Fecha, Vencimiento, Dias).

%% certificacion_vigente(+Emp, +Cert, +Fecha)
%% Cierta si Dias >= 0 (incluye las certificaciones por vencer).
certificacion_vigente(Emp, Cert, Fecha) :-
    dias_para_vencer(Emp, Cert, Fecha, Dias),
    Dias >= 0.

%% por_vencer(+Emp, +Cert, +Fecha)
%% Cierta si 0 =< Dias =< Umbral.
por_vencer(Emp, Cert, Fecha) :-
    dias_para_vencer(Emp, Cert, Fecha, Dias),
    Dias >= 0,
    umbral_alerta_certificacion(Umbral),
    Dias =< Umbral.

%% vencida(+Emp, +Cert, +Fecha)
%% Cierta si la fecha de referencia es posterior al vencimiento.
vencida(Emp, Cert, Fecha) :-
    dias_para_vencer(Emp, Cert, Fecha, Dias),
    Dias < 0.

% ===============================================================
% Alertas
% ===============================================================

%% alertas_certificaciones(+Fecha, -Alertas)
%% Lista de alerta(Emp, Cert, Estado, Dias) con Estado en {vencida, por_vencer},
%% ordenada por Dias ascendente (vencidas primero) y luego por Emp. Nunca falla:
%% sin alertas devuelve [].
alertas_certificaciones(Fecha, Alertas) :-
    alertas_certificaciones_(Fecha, Alertas).

%% alertas_certificaciones_empleado(+Emp, +Fecha, -Alertas)
%% Igual que alertas_certificaciones/2 pero filtrada por empleado.
alertas_certificaciones_empleado(Emp, Fecha, Alertas) :-
    alertas_certificaciones_(Fecha, Todas),
    include(es_alerta_de(Emp), Todas, Alertas).

es_alerta_de(Emp, alerta(Emp, _, _, _)).

alertas_certificaciones_(Fecha, Alertas) :-
    findall(Dias-Emp-alerta(Emp, Cert, Estado, Dias),
            ( certificacion(Emp, Cert, _),
              dias_para_vencer(Emp, Cert, Fecha, Dias),
              estado_alerta_certificacion(Dias, Estado) ),
            Pares0),
    sort(Pares0, Pares),
    pares_a_alertas(Pares, Alertas).

estado_alerta_certificacion(Dias, vencida) :-
    Dias < 0.
estado_alerta_certificacion(Dias, por_vencer) :-
    Dias >= 0,
    umbral_alerta_certificacion(Umbral),
    Dias =< Umbral.

pares_a_alertas([], []).
pares_a_alertas([_-_-Alerta|Pares], [Alerta|Alertas]) :-
    pares_a_alertas(Pares, Alertas).

% ===============================================================
% CRUD de certificaciones
% ===============================================================

%% agregar_certificacion(+Emp, +Cert, +Venc)
%% Valida empleado, nombre, fecha y clave no duplicada antes de escribir.
agregar_certificacion(Emp, Cert, Vencimiento) :-
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)),
    asegurar(texto_valido(Cert), nombre_invalido(Cert)),
    asegurar(fecha_valida(Vencimiento), fecha_invalida(Vencimiento)),
    asegurar(\+ certificacion(Emp, Cert, _), certificacion_duplicada(Emp, Cert)),
    assertz(certificacion(Emp, Cert, Vencimiento)).

%% renovar_certificacion(+Emp, +Cert, +NuevoVencimiento)
%% Unico campo mutable de una certificacion (D11): su fecha de vencimiento.
renovar_certificacion(Emp, Cert, NuevoVencimiento) :-
    asegurar(existe_empleado(Emp), empleado_inexistente(Emp)),
    asegurar(certificacion(Emp, Cert, _), certificacion_inexistente(Emp, Cert)),
    asegurar(fecha_valida(NuevoVencimiento), fecha_invalida(NuevoVencimiento)),
    retract(certificacion(Emp, Cert, _)),
    assertz(certificacion(Emp, Cert, NuevoVencimiento)).

%% eliminar_certificacion(+Emp, +Cert)
eliminar_certificacion(Emp, Cert) :-
    asegurar(certificacion(Emp, Cert, _), certificacion_inexistente(Emp, Cert)),
    retract(certificacion(Emp, Cert, _)).

%% certificaciones_de(+Emp, -Lista)
%% Lista de certificacion(Cert, Vencimiento) ordenada por nombre; [] si no tiene.
certificaciones_de(Emp, Lista) :-
    findall(certificacion(Cert, Vencimiento),
            certificacion(Emp, Cert, Vencimiento),
            Certificaciones),
    sort(Certificaciones, Lista).
