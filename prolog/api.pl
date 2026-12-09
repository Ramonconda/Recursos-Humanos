:- encoding(utf8).
%% api.pl
%% Fachada que Python (a traves de Janus) usa para hablar con el motor de reglas.
%% Fase 9 (RF-06.1).
%%
%% Reglas de la fachada (Fase 9, D1-D5):
%%   - Python SOLO llama a predicados api_*/N. Nunca consulta hechos ni reglas
%%     de negocio directamente.
%%   - Todos los predicados api_* tienen EXITO y su ultimo argumento es un
%%     diccionario de respuesta (llega a Python como dict):
%%       exito:  _{ok: true, datos: Datos}
%%       error:  _{ok: false, error: _{codigo: Cadena, mensaje: Cadena,
%%                                     detalle: Cadena}}
%%   - Datos solo contiene listas, diccionarios, cadenas, enteros y flotantes.
%%     NINGUN termino compuesto (fechas, asignaciones, motivos, ...) cruza el
%%     puente: aqui se aplanan a diccionarios o a texto.
%%   - Las entradas llegan como texto (fechas AAAA-MM-DD, periodos AAAA-MM) o
%%     numeros; la fachada valida el FORMATO y convierte, pero no reimplementa
%%     ninguna regla de negocio.
%%   - Los planes y sugerencias pendientes viven en hechos dinamicos de este
%%     archivo (D5). No se persisten: se descartan al confirmar o al volver a
%%     planificar.
%%
%% Formas de salida documentadas (ver tambien tests/test_api.pl):
%%   empleado    _{id, nombre, cargo, depto, salario, ingreso}
%%   persona     _{id, nombre, cargo, depto}
%%   cargo       _{cargo, max_horas, descanso, nivel}
%%   depto       _{depto, jefe, jefe_nombre}
%%   tarea       _{id, descripcion, habilidad, horas, prioridad, estado}
%%   asignacion  _{emp, fecha, turno}
%%   hueco       _{depto, fecha, turno, faltan}
%%   violacion   _{emp, fecha, turno, motivos: [Cadena]}
%%   alerta      _{emp, tipo, nombre, estado, dias}
%%   evaluacion  _{emp, clases: [Cadena], tendencia, promedio,
%%                recomendaciones: [Cadena]}
%%   ranking     _{emp, puntaje, habilidad, carga, desempeno}
%%   nomina      _{normales, extras, nocturnas, pago_normal, pago_extra,
%%                recargo, total}
%%   indicadores _{semana, horas: [..], equidad, nomina, ausentismo,
%%                cobertura, violaciones: [..]}
%%
%% Convencion de booleanos: se devuelven los atomos true/false (Python los
%% recibe como las cadenas "true"/"false"; puente.py los normaliza).
%%
%% Depende de todos los modulos de datos y reglas, y de persistencia.pl. Se
%% carga desde main.pl DESPUES de persistencia.

:- dynamic api_h_plan_pendiente/1,
            api_sugerencias_pendientes/2.

% ===============================================================
% Contrato de respuesta (D2)
% ===============================================================

%% api_h_ejecutar(+Meta, ?Datos, -Resp)
%% Ejecuta Meta (que debe enlazar Datos). Siempre tiene exito y devuelve el
%% diccionario de respuesta con el contrato D2.
api_h_ejecutar(Meta, Datos, Resp) :-
    catch(api_h_intentar(Meta, Datos, Resp), Error, api_h_error(Error, Resp)).

api_h_intentar(Meta, Datos, Resp) :-
    (   call(Meta)
    ->  Resp = _{ok: true, datos: Datos}
    ;   Resp = _{ok: false,
                error: _{codigo: 'sin_resultado',
                         mensaje: 'No hay resultados para la consulta.',
                         detalle: ''}}
    ).

%% api_h_error(+Excepcion, -Resp)
%% Traduce rrhh_error(Motivo) al contrato; cualquier otra excepcion es
%% error_interno. Nunca lanza.
api_h_error(rrhh_error(Motivo), Resp) :- !,
    functor(Motivo, Codigo, _),
    api_h_term_txt(Motivo, Detalle),
    Resp = _{ok: false,
             error: _{codigo: Codigo, mensaje: Detalle, detalle: Detalle}}.
api_h_error(Error, Resp) :-
    (   catch(api_h_term_txt(Error, Detalle), _, Detalle = '')
    ->  true
    ;   Detalle = ''
    ),
    Resp = _{ok: false,
             error: _{codigo: 'error_interno',
                      mensaje: 'Error interno del motor Prolog.',
                      detalle: Detalle}}.

% ===============================================================
% Conversion de entradas y salidas (D3, D4)
% ===============================================================

%% api_h_txt(?Valor, -Texto): valor atomico a texto (string de SWI).
api_h_txt(V, S) :- string(V), !, S = V.
api_h_txt(V, S) :- atom(V), !, atom_string(V, S).
api_h_txt(V, S) :- number(V), !, number_string(V, S).
api_h_txt(V, S) :- api_h_term_txt(V, S).

%% api_h_term_txt(+Termino, -Texto): representacion legible y entrecomillada.
api_h_term_txt(T, S) :-
    with_output_to(string(S), write_term(T, [quoted(true)])).

%% api_h_atomo(+Texto, -Atomo): entrada de Python (string) a atomo.
api_h_atomo(V, A) :-
    (   atom(V)
    ->  A = V
    ;   string(V)
    ->  atom_string(A, V)
    ;   throw(rrhh_error(valor_invalido(V)))
    ).

%% api_h_numero(+Valor, -Numero): numero o texto numerico.
api_h_numero(V, N) :- number(V), !, N = V.
api_h_numero(V, N) :-
    (   string(V)
    ->  catch(number_string(N, V), _, fail)
    ;   atom(V)
    ->  catch(atom_number(V, N), _, fail)
    ;   fail
    ),
    !.
api_h_numero(V, _) :- throw(rrhh_error(valor_invalido(V))).

%% api_h_entero(+Valor, -Entero)
api_h_entero(V, N) :-
    api_h_numero(V, N0),
    (   integer(N0)
    ->  N = N0
    ;   throw(rrhh_error(valor_invalido(V)))
    ).

%% api_h_fecha(+Entrada, -date(A,M,D)): acepta AAAA-MM-DD o date/3.
api_h_fecha(date(A, M, D), date(A, M, D)) :- !.
api_h_fecha(Entrada, Fecha) :-
    api_h_txt(Entrada, S),
    (   atomic_list_concat(P, '-', S),
        P = [PY, PM, PD],
        api_h_txt(PY, SY), api_h_txt(PM, SM), api_h_txt(PD, SD),
        string_length(SY, 4), string_length(SM, 2), string_length(SD, 2),
        catch(number_string(A, SY), _, fail),
        catch(number_string(M, SM), _, fail),
        catch(number_string(D, SD), _, fail),
        integer(A), integer(M), integer(D),
        fecha_valida(date(A, M, D))
    ->  Fecha = date(A, M, D)
    ;   throw(rrhh_error(fecha_invalida(S)))
    ).

%% api_h_periodo(+Entrada, -periodo(A,M)): acepta AAAA-MM o periodo/2.
api_h_periodo(periodo(A, M), periodo(A, M)) :- !.
api_h_periodo(Entrada, periodo(A, M)) :-
    api_h_txt(Entrada, S),
    (   atomic_list_concat(P, '-', S),
        P = [PY, PM],
        api_h_txt(PY, SY), api_h_txt(PM, SM),
        string_length(SY, 4), string_length(SM, 2),
        catch(number_string(A, SY), _, fail),
        catch(number_string(M, SM), _, fail),
        integer(A), integer(M),
        A >= 1900, between(1, 12, M)
    ->  true
    ;   throw(rrhh_error(periodo_invalido(S)))
    ).

api_h_dos_digitos(N, S) :-
    (   N < 10
    ->  format(string(S), "0~w", [N])
    ;   format(string(S), "~w", [N])
    ).

%% api_h_fecha_txt(+date(A,M,D), -'AAAA-MM-DD')
api_h_fecha_txt(date(A, M, D), S) :-
    api_h_dos_digitos(M, SM),
    api_h_dos_digitos(D, SD),
    format(string(S), "~w-~w-~w", [A, SM, SD]).

%% api_h_periodo_txt(+periodo(A,M), -'AAAA-MM')
api_h_periodo_txt(periodo(A, M), S) :-
    api_h_dos_digitos(M, SM),
    format(string(S), "~w-~w", [A, SM]).

%% api_h_motivos(+Fecha, +Motivos, -Textos)
%% Convierte motivos a texto y aplica la regla de la Fase 4: si hay
%% ya_asignado, se muestra como causa principal y no se presenta ademas el
%% descanso insuficiente del mismo dia.
api_h_motivos(Fecha, Motivos, Textos) :-
    (   memberchk(ya_asignado(_), Motivos)
    ->  exclude(api_h_descanso_mismo_dia(Fecha), Motivos, Filtrados)
    ;   Filtrados = Motivos
    ),
    maplist(api_h_term_txt, Filtrados, Textos).

api_h_descanso_mismo_dia(Fecha,
                         descanso_insuficiente(OtraFecha, _, _, _)) :-
    OtraFecha == Fecha.

% ---- Formas planas -------------------------------------------------

api_h_empleado(Id, D) :-
    empleado(Id, Nombre, Cargo, Depto, Salario, Fecha),
    api_h_txt(Id, IdS), api_h_txt(Nombre, NombreS),
    api_h_txt(Cargo, CargoS), api_h_txt(Depto, DeptoS),
    api_h_fecha_txt(Fecha, FechaS),
    D = _{id: IdS, nombre: NombreS, cargo: CargoS, depto: DeptoS,
          salario: Salario, ingreso: FechaS}.

api_h_persona(Id, D) :-
    empleado(Id, Nombre, Cargo, Depto, _, _),
    api_h_txt(Id, IdS), api_h_txt(Nombre, NombreS),
    api_h_txt(Cargo, CargoS), api_h_txt(Depto, DeptoS),
    D = _{id: IdS, nombre: NombreS, cargo: CargoS, depto: DeptoS}.

api_h_cargo(Cargo, D) :-
    cargo(Cargo, MaxHoras, Descanso, Nivel),
    api_h_txt(Cargo, CargoS),
    D = _{cargo: CargoS, max_horas: MaxHoras, descanso: Descanso,
          nivel: Nivel}.

api_h_depto(Depto, D) :-
    depto(Depto, Jefe),
    api_h_txt(Depto, DeptoS), api_h_txt(Jefe, JefeS),
    (   empleado(Jefe, JefeNombre, _, _, _, _)
    ->  api_h_txt(JefeNombre, JefeNombreS)
    ;   JefeNombreS = ''
    ),
    D = _{depto: DeptoS, jefe: JefeS, jefe_nombre: JefeNombreS}.

api_h_tarea(Id, D) :-
    tarea(Id, Desc, Habilidad, Horas, Prioridad, Estado),
    api_h_txt(Id, IdS), api_h_txt(Desc, DescS),
    api_h_txt(Habilidad, HabilidadS), api_h_txt(Prioridad, PrioridadS),
    api_h_txt(Estado, EstadoS),
    D = _{id: IdS, descripcion: DescS, habilidad: HabilidadS,
          horas: Horas, prioridad: PrioridadS, estado: EstadoS}.

api_h_asignacion(asignacion(Emp, Fecha, Turno), D) :-
    api_h_txt(Emp, EmpS), api_h_fecha_txt(Fecha, FechaS),
    api_h_txt(Turno, TurnoS),
    D = _{emp: EmpS, fecha: FechaS, turno: TurnoS}.

api_h_hueco(hueco(Depto, Fecha, Turno, Faltan), D) :-
    api_h_txt(Depto, DeptoS), api_h_fecha_txt(Fecha, FechaS),
    api_h_txt(Turno, TurnoS),
    D = _{depto: DeptoS, fecha: FechaS, turno: TurnoS, faltan: Faltan}.

api_h_necesidad(necesidad(Depto, Fecha, Turno, Faltan), D) :-
    api_h_hueco(hueco(Depto, Fecha, Turno, Faltan), D).

api_h_violacion(violacion(Emp, Fecha, Turno, Motivos), D) :-
    api_h_txt(Emp, EmpS), api_h_fecha_txt(Fecha, FechaS),
    api_h_txt(Turno, TurnoS),
    api_h_motivos(Fecha, Motivos, MotivosS),
    D = _{emp: EmpS, fecha: FechaS, turno: TurnoS, motivos: MotivosS}.

api_h_plan_datos(Semana, Plan, Huecos, D) :-
    api_h_fecha_txt(Semana, SemanaS),
    maplist(api_h_asignacion, Plan, PlanD),
    maplist(api_h_hueco, Huecos, HuecosD),
    D = _{semana: SemanaS, plan: PlanD, huecos: HuecosD}.

api_h_nomina(nomina(N, E, No, PN, PE, R, T), D) :-
    D = _{normales: N, extras: E, nocturnas: No,
          pago_normal: PN, pago_extra: PE, recargo: R, total: T}.

api_h_equidad(sin_datos, _{sin_datos: true}) :- !.
api_h_equidad(equidad(N, Media, Varianza, Desviacion, Minimo, Maximo), D) :-
    D = _{sin_datos: false, n: N, media: Media, varianza: Varianza,
          desviacion: Desviacion, minimo: Minimo, maximo: Maximo}.

api_h_cobertura(cobertura(Requeridas, Cubiertas, Porcentaje, PorDepto,
                          Incompletos), D) :-
    maplist(api_h_cobertura_depto, PorDepto, PorDeptoD),
    maplist(api_h_necesidad, Incompletos, IncompletosD),
    D = _{requeridas: Requeridas, cubiertas: Cubiertas,
          porcentaje: Porcentaje, por_depto: PorDeptoD,
          incompletos: IncompletosD}.

api_h_cobertura_depto(depto(Depto, Requeridas, Cubiertas, Porcentaje), D) :-
    api_h_txt(Depto, DeptoS),
    D = _{depto: DeptoS, requeridas: Requeridas, cubiertas: Cubiertas,
          porcentaje: Porcentaje}.

api_h_ausentismo(ausentismo(Ausentes, Posibles, Tasa, PorTipo), D) :-
    maplist(api_h_ausentismo_tipo, PorTipo, PorTipoD),
    D = _{ausentes: Ausentes, posibles: Posibles, tasa: Tasa,
          por_tipo: PorTipoD}.

api_h_ausentismo_tipo(Tipo-Cantidad, D) :-
    api_h_txt(Tipo, TipoS),
    D = _{tipo: TipoS, cantidad: Cantidad}.

api_h_conteo(Causa-Cantidad, D) :-
    api_h_txt(Causa, CausaS),
    D = _{causa: CausaS, cantidad: Cantidad}.

api_h_nomina_lista(Lista, D) :-
    maplist(api_h_nomina_empleado_fila, Lista, Filas),
    D = Filas.

api_h_nomina_empleado_fila(Emp-Nomina, D) :-
    api_h_txt(Emp, EmpS),
    api_h_nomina(Nomina, NominaD),
    D = _{emp: EmpS, nomina: NominaD}.

%% api_h_lista_plan(+Lista, -Diccionarios): helper para listas de asignaciones.
api_h_lista_asignaciones(Asignaciones, D) :-
    maplist(api_h_asignacion, Asignaciones, D).

api_h_lista_huecos(Huecos, D) :-
    maplist(api_h_hueco, Huecos, D).

% ===============================================================
% 1. Empleados, cargos y departamentos
% ===============================================================

api_listar_empleados(Resp) :-
    api_h_ejecutar(api_listar_empleados_(D), D, Resp).

api_listar_empleados_(D) :-
    findall(Id, empleado(Id, _, _, _, _, _), Ids0),
    sort(Ids0, Ids),
    maplist(api_h_empleado, Ids, D).

api_ver_empleado(Id0, Resp) :-
    api_h_ejecutar(api_ver_empleado_(Id0, D), D, Resp).

api_ver_empleado_(Id0, D) :-
    api_h_atomo(Id0, Id),
    api_h_empleado(Id, D).

api_buscar_empleados(Fragmento0, Resp) :-
    api_h_ejecutar(api_buscar_empleados_(Fragmento0, D), D, Resp).

api_buscar_empleados_(Fragmento0, D) :-
    api_h_atomo(Fragmento0, Fragmento),
    buscar_empleados(Fragmento, Ids),
    maplist(api_h_empleado, Ids, D).

api_empleados_de_depto(Depto0, Resp) :-
    api_h_ejecutar(api_empleados_de_depto_(Depto0, D), D, Resp).

api_empleados_de_depto_(Depto0, D) :-
    api_h_atomo(Depto0, Depto),
    asegurar((atom(Depto), depto(Depto, _)), depto_inexistente(Depto)),
    empleados_de_depto(Depto, Ids),
    maplist(api_h_empleado, Ids, D).

api_empleados_de_cargo(Cargo0, Resp) :-
    api_h_ejecutar(api_empleados_de_cargo_(Cargo0, D), D, Resp).

api_empleados_de_cargo_(Cargo0, D) :-
    api_h_atomo(Cargo0, Cargo),
    asegurar((atom(Cargo), cargo(Cargo, _, _, _)), cargo_inexistente(Cargo)),
    empleados_de_cargo(Cargo, Ids),
    maplist(api_h_empleado, Ids, D).

api_agregar_empleado(Id0, Nombre0, Cargo0, Depto0, Salario0, Fecha0, Resp) :-
    api_h_ejecutar(
        api_agregar_empleado_(Id0, Nombre0, Cargo0, Depto0, Salario0, Fecha0, D),
        D, Resp).

api_agregar_empleado_(Id0, Nombre0, Cargo0, Depto0, Salario0, Fecha0, D) :-
    api_h_atomo(Id0, Id),
    api_h_atomo(Nombre0, Nombre),
    api_h_atomo(Cargo0, Cargo),
    api_h_atomo(Depto0, Depto),
    api_h_numero(Salario0, Salario),
    api_h_fecha(Fecha0, Fecha),
    agregar_empleado(Id, Nombre, Cargo, Depto, Salario, Fecha),
    api_h_empleado(Id, D).

api_modificar_empleado(Id0, Campo0, Valor0, Resp) :-
    api_h_ejecutar(api_modificar_empleado_(Id0, Campo0, Valor0, D), D, Resp).

api_modificar_empleado_(Id0, Campo0, Valor0, D) :-
    api_h_atomo(Id0, Id),
    api_h_atomo(Campo0, Campo),
    api_h_valor_empleado(Campo, Valor0, Valor),
    modificar_empleado(Id, Campo, Valor),
    api_h_empleado(Id, D).

api_h_valor_empleado(salario, Valor0, Valor) :- !, api_h_numero(Valor0, Valor).
api_h_valor_empleado(ingreso, Valor0, Valor) :- !, api_h_fecha(Valor0, Valor).
api_h_valor_empleado(_, Valor0, Valor) :- api_h_atomo(Valor0, Valor).

api_eliminar_empleado(Id0, Resp) :-
    api_h_ejecutar(api_eliminar_empleado_(Id0, D), D, Resp).

api_eliminar_empleado_(Id0, _{eliminado: IdS}) :-
    api_h_atomo(Id0, Id),
    eliminar_empleado(Id),
    api_h_txt(Id, IdS).

api_listar_cargos(Resp) :-
    api_h_ejecutar(api_listar_cargos_(D), D, Resp).

api_listar_cargos_(D) :-
    findall(C, cargo(C, _, _, _), Cargos0),
    sort(Cargos0, Cargos),
    maplist(api_h_cargo, Cargos, D).

api_agregar_cargo(Nombre0, MaxHoras0, Descanso0, Nivel0, Resp) :-
    api_h_ejecutar(api_agregar_cargo_(Nombre0, MaxHoras0, Descanso0, Nivel0, D),
                   D, Resp).

api_agregar_cargo_(Nombre0, MaxHoras0, Descanso0, Nivel0, D) :-
    api_h_atomo(Nombre0, Nombre),
    api_h_numero(MaxHoras0, MaxHoras),
    api_h_numero(Descanso0, Descanso),
    api_h_entero(Nivel0, Nivel),
    agregar_cargo(Nombre, MaxHoras, Descanso, Nivel),
    api_h_cargo(Nombre, D).

api_modificar_cargo(Nombre0, Campo0, Valor0, Resp) :-
    api_h_ejecutar(api_modificar_cargo_(Nombre0, Campo0, Valor0, D), D, Resp).

api_modificar_cargo_(Nombre0, Campo0, Valor0, D) :-
    api_h_atomo(Nombre0, Nombre),
    api_h_atomo(Campo0, Campo),
    api_h_valor_cargo(Campo, Valor0, Valor),
    modificar_cargo(Nombre, Campo, Valor),
    api_h_cargo(Nombre, D).

api_h_valor_cargo(nivel, Valor0, Valor) :- !, api_h_entero(Valor0, Valor).
api_h_valor_cargo(_, Valor0, Valor) :- api_h_numero(Valor0, Valor).

api_eliminar_cargo(Nombre0, Resp) :-
    api_h_ejecutar(api_eliminar_cargo_(Nombre0, D), D, Resp).

api_eliminar_cargo_(Nombre0, _{eliminado: NombreS}) :-
    api_h_atomo(Nombre0, Nombre),
    eliminar_cargo(Nombre),
    api_h_txt(Nombre, NombreS).

api_listar_deptos(Resp) :-
    api_h_ejecutar(api_listar_deptos_(D), D, Resp).

api_listar_deptos_(D) :-
    findall(Depto, depto(Depto, _), Deptos0),
    sort(Deptos0, Deptos),
    maplist(api_h_depto, Deptos, D).

api_agregar_depto(Nombre0, Jefe0, Resp) :-
    api_h_ejecutar(api_agregar_depto_(Nombre0, Jefe0, D), D, Resp).

api_agregar_depto_(Nombre0, Jefe0, D) :-
    api_h_atomo(Nombre0, Nombre),
    api_h_atomo(Jefe0, Jefe),
    agregar_depto(Nombre, Jefe),
    api_h_depto(Nombre, D).

api_eliminar_depto(Nombre0, Resp) :-
    api_h_ejecutar(api_eliminar_depto_(Nombre0, D), D, Resp).

api_eliminar_depto_(Nombre0, _{eliminado: NombreS}) :-
    api_h_atomo(Nombre0, Nombre),
    eliminar_depto(Nombre),
    api_h_txt(Nombre, NombreS).

% ===============================================================
% 2. Jerarquia y aprobaciones
% ===============================================================

api_cadena_de_mando(Emp0, Resp) :-
    api_h_ejecutar(api_cadena_de_mando_(Emp0, D), D, Resp).

api_cadena_de_mando_(Emp0, D) :-
    api_h_atomo(Emp0, Emp),
    cadena_de_mando(Emp, Cadena),
    maplist(api_h_persona, Cadena, D).

api_subordinados(Emp0, Resp) :-
    api_h_ejecutar(api_subordinados_(Emp0, D), D, Resp).

api_subordinados_(Emp0, D) :-
    api_h_atomo(Emp0, Emp),
    subordinados(Emp, Ids),
    maplist(api_h_persona, Ids, D).

api_puede_aprobar(Aprobador0, Solicitante0, Tipo0, Resp) :-
    api_h_ejecutar(
        api_puede_aprobar_(Aprobador0, Solicitante0, Tipo0, D), D, Resp).

api_puede_aprobar_(Aprobador0, Solicitante0, Tipo0,
                   _{puede: Puede, motivo: MotivoS}) :-
    api_h_atomo(Aprobador0, Aprobador),
    api_h_atomo(Solicitante0, Solicitante),
    api_h_atomo(Tipo0, Tipo),
    (   puede_aprobar(Aprobador, Solicitante, Tipo)
    ->  Puede = true,
        MotivoS = ''
    ;   Puede = false,
        (   motivo_no_aprobacion(Aprobador, Solicitante, Tipo, Motivo)
        ->  api_h_txt(Motivo, MotivoS)
        ;   MotivoS = 'no_puede'
        )
    ).

api_quien_puede_aprobar(Solicitante0, Tipo0, Resp) :-
    api_h_ejecutar(api_quien_puede_aprobar_(Solicitante0, Tipo0, D), D, Resp).

api_quien_puede_aprobar_(Solicitante0, Tipo0, D) :-
    api_h_atomo(Solicitante0, Solicitante),
    api_h_atomo(Tipo0, Tipo),
    quien_puede_aprobar(Solicitante, Tipo, Ids),
    maplist(api_h_persona, Ids, D).

api_asignar_jefe(Emp0, Jefe0, Resp) :-
    api_h_ejecutar(api_asignar_jefe_(Emp0, Jefe0, D), D, Resp).

api_asignar_jefe_(Emp0, Jefe0, _{emp: EmpS, jefe: JefeS}) :-
    api_h_atomo(Emp0, Emp),
    api_h_atomo(Jefe0, Jefe),
    asignar_jefe(Emp, Jefe),
    api_h_txt(Emp, EmpS),
    api_h_txt(Jefe, JefeS).

api_quitar_jefe(Emp0, Resp) :-
    api_h_ejecutar(api_quitar_jefe_(Emp0, D), D, Resp).

api_quitar_jefe_(Emp0, _{emp: EmpS, jefe: ''}) :-
    api_h_atomo(Emp0, Emp),
    quitar_jefe(Emp),
    api_h_txt(Emp, EmpS).

% ===============================================================
% 3. Certificaciones y ausencias
% ===============================================================

api_alertas(Fecha0, Resp) :-
    api_h_ejecutar(api_alertas_(Fecha0, D), D, Resp).

api_alertas_(Fecha0, D) :-
    api_h_fecha(Fecha0, Fecha),
    alertas_consolidadas(Fecha, Alertas),
    maplist(api_h_alerta, Alertas, D).

api_h_alerta(alerta(Emp, Tipo, Nombre, Estado, Dias), D) :-
    api_h_txt(Emp, EmpS), api_h_txt(Tipo, TipoS),
    api_h_txt(Nombre, NombreS), api_h_txt(Estado, EstadoS),
    D = _{emp: EmpS, tipo: TipoS, nombre: NombreS, estado: EstadoS,
          dias: Dias}.

api_listar_certificaciones(Emp0, Resp) :-
    api_h_ejecutar(api_listar_certificaciones_(Emp0, D), D, Resp).

api_listar_certificaciones_(Emp0, D) :-
    api_h_atomo(Emp0, Emp),
    certificaciones_de(Emp, Certs),
    maplist(api_h_certificacion, Certs, D).

api_h_certificacion(certificacion(Cert, Vence), D) :-
    api_h_txt(Cert, CertS),
    api_h_fecha_txt(Vence, VenceS),
    D = _{cert: CertS, vence: VenceS}.

api_agregar_certificacion(Emp0, Cert0, Vence0, Resp) :-
    api_h_ejecutar(
        api_agregar_certificacion_(Emp0, Cert0, Vence0, D), D, Resp).

api_agregar_certificacion_(Emp0, Cert0, Vence0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_atomo(Cert0, Cert),
    api_h_fecha(Vence0, Vence),
    agregar_certificacion(Emp, Cert, Vence),
    api_h_certificacion(certificacion(Cert, Vence), D).

api_renovar_certificacion(Emp0, Cert0, Vence0, Resp) :-
    api_h_ejecutar(
        api_renovar_certificacion_(Emp0, Cert0, Vence0, D), D, Resp).

api_renovar_certificacion_(Emp0, Cert0, Vence0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_atomo(Cert0, Cert),
    api_h_fecha(Vence0, Vence),
    renovar_certificacion(Emp, Cert, Vence),
    api_h_certificacion(certificacion(Cert, Vence), D).

api_eliminar_certificacion(Emp0, Cert0, Resp) :-
    api_h_ejecutar(api_eliminar_certificacion_(Emp0, Cert0, D), D, Resp).

api_eliminar_certificacion_(Emp0, Cert0, _{eliminado: CertS}) :-
    api_h_atomo(Emp0, Emp),
    api_h_atomo(Cert0, Cert),
    eliminar_certificacion(Emp, Cert),
    api_h_txt(Cert, CertS).

api_listar_ausencias(Emp0, Resp) :-
    api_h_ejecutar(api_listar_ausencias_(Emp0, D), D, Resp).

api_listar_ausencias_(Emp0, D) :-
    api_h_atomo(Emp0, Emp),
    ausencias_de(Emp, Ausencias),
    maplist(api_h_ausencia, Ausencias, D).

api_h_ausencia(ausencia(Tipo, Ini, Fin), D) :-
    api_h_txt(Tipo, TipoS),
    api_h_fecha_txt(Ini, IniS),
    api_h_fecha_txt(Fin, FinS),
    D = _{tipo: TipoS, inicio: IniS, fin: FinS}.

api_agregar_ausencia(Emp0, Tipo0, Ini0, Fin0, Resp) :-
    api_h_ejecutar(api_agregar_ausencia_(Emp0, Tipo0, Ini0, Fin0, D), D, Resp).

api_agregar_ausencia_(Emp0, Tipo0, Ini0, Fin0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_atomo(Tipo0, Tipo),
    api_h_fecha(Ini0, Ini),
    api_h_fecha(Fin0, Fin),
    agregar_ausencia(Emp, Tipo, Ini, Fin),
    api_h_ausencia(ausencia(Tipo, Ini, Fin), D).

api_eliminar_ausencia(Emp0, Ini0, Resp) :-
    api_h_ejecutar(api_eliminar_ausencia_(Emp0, Ini0, D), D, Resp).

api_eliminar_ausencia_(Emp0, Ini0, _{eliminado: IniS}) :-
    api_h_atomo(Emp0, Emp),
    api_h_fecha(Ini0, Ini),
    eliminar_ausencia(Emp, Ini),
    api_h_fecha_txt(Ini, IniS).

% ===============================================================
% 4. Turnos y restricciones
% ===============================================================

api_catalogo_turnos(Resp) :-
    api_h_ejecutar(api_catalogo_turnos_(D), D, Resp).

api_catalogo_turnos_(D) :-
    findall(Hora-D, api_h_turno(_Turno, Hora, D), Pares0),
    keysort(Pares0, Pares),
    pairs_values(Pares, D).

api_h_turno(Turno, Hora, D) :-
    turno(Turno, Hora, Fin, Nocturno),
    api_h_txt(Turno, TurnoS), api_h_txt(Nocturno, NocturnoS),
    D = _{turno: TurnoS, inicio: Hora, fin: Fin, nocturno: NocturnoS}.

api_catalogo_dias(Resp) :-
    api_h_ejecutar(api_catalogo_dias_(D), D, Resp).

api_catalogo_dias_(D) :-
    findall(Dia, dia_valido(Dia), Dias),
    maplist(api_h_txt, Dias, D).

api_catalogo_tipos_ausencia(Resp) :-
    api_h_ejecutar(api_catalogo_tipos_ausencia_(D), D, Resp).

api_catalogo_tipos_ausencia_(D) :-
    findall(Tipo, tipo_ausencia(Tipo), Tipos),
    maplist(api_h_txt, Tipos, D).

api_cobertura(Resp) :-
    api_h_ejecutar(api_cobertura_(D), D, Resp).

api_cobertura_(D) :-
    findall(Depto-Turno-Min,
            cobertura_requerida(Depto, Turno, Min), Filas0),
    sort(Filas0, Filas),
    maplist(api_h_cobertura_fila, Filas, D).

api_h_cobertura_fila(Depto-Turno-Min, D) :-
    api_h_txt(Depto, DeptoS), api_h_txt(Turno, TurnoS),
    D = _{depto: DeptoS, turno: TurnoS, min: Min}.

api_establecer_cobertura(Depto0, Turno0, Min0, Resp) :-
    api_h_ejecutar(
        api_establecer_cobertura_(Depto0, Turno0, Min0, D), D, Resp).

api_establecer_cobertura_(Depto0, Turno0, Min0, D) :-
    api_h_atomo(Depto0, Depto),
    api_h_atomo(Turno0, Turno),
    api_h_entero(Min0, Min),
    establecer_cobertura(Depto, Turno, Min),
    api_h_cobertura_fila(Depto-Turno-Min, D).

api_eliminar_cobertura(Depto0, Turno0, Resp) :-
    api_h_ejecutar(api_eliminar_cobertura_(Depto0, Turno0, D), D, Resp).

api_eliminar_cobertura_(Depto0, Turno0, _{eliminado: true, depto: DeptoS}) :-
    api_h_atomo(Depto0, Depto),
    api_h_atomo(Turno0, Turno),
    eliminar_cobertura(Depto, Turno),
    api_h_txt(Depto, DeptoS).

api_disponibilidad(Emp0, Resp) :-
    api_h_ejecutar(api_disponibilidad_(Emp0, D), D, Resp).

api_disponibilidad_(Emp0, D) :-
    api_h_atomo(Emp0, Emp),
    disponibilidad_de(Emp, Lista),
    maplist(api_h_disponibilidad, Lista, D).

api_h_disponibilidad(Dia-Turno, D) :-
    api_h_txt(Dia, DiaS), api_h_txt(Turno, TurnoS),
    D = _{dia: DiaS, turno: TurnoS}.

api_agregar_disponibilidad(Emp0, Dia0, Turno0, Resp) :-
    api_h_ejecutar(
        api_agregar_disponibilidad_(Emp0, Dia0, Turno0, D), D, Resp).

api_agregar_disponibilidad_(Emp0, Dia0, Turno0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_atomo(Dia0, Dia),
    api_h_atomo(Turno0, Turno),
    agregar_disponibilidad(Emp, Dia, Turno),
    api_h_disponibilidad(Dia-Turno, D).

api_eliminar_disponibilidad(Emp0, Dia0, Turno0, Resp) :-
    api_h_ejecutar(
        api_eliminar_disponibilidad_(Emp0, Dia0, Turno0, D), D, Resp).

api_eliminar_disponibilidad_(Emp0, Dia0, Turno0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_atomo(Dia0, Dia),
    api_h_atomo(Turno0, Turno),
    eliminar_disponibilidad(Emp, Dia, Turno),
    api_h_disponibilidad(Dia-Turno, D).

api_preferencias(Emp0, Resp) :-
    api_h_ejecutar(api_preferencias_(Emp0, D), D, Resp).

api_preferencias_(Emp0, D) :-
    api_h_atomo(Emp0, Emp),
    preferencias_de(Emp, Lista),
    maplist(api_h_preferencia, Lista, D).

api_h_preferencia(Turno-Peso, D) :-
    api_h_txt(Turno, TurnoS),
    D = _{turno: TurnoS, peso: Peso}.

api_establecer_preferencia(Emp0, Turno0, Peso0, Resp) :-
    api_h_ejecutar(
        api_establecer_preferencia_(Emp0, Turno0, Peso0, D), D, Resp).

api_establecer_preferencia_(Emp0, Turno0, Peso0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_atomo(Turno0, Turno),
    api_h_entero(Peso0, Peso),
    establecer_preferencia(Emp, Turno, Peso),
    api_h_preferencia(Turno-Peso, D).

api_eliminar_preferencia(Emp0, Turno0, Resp) :-
    api_h_ejecutar(api_eliminar_preferencia_(Emp0, Turno0, D), D, Resp).

api_eliminar_preferencia_(Emp0, Turno0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_atomo(Turno0, Turno),
    eliminar_preferencia(Emp, Turno),
    api_h_preferencia(Turno-0, D).

api_asignaciones(Semana0, Resp) :-
    api_h_ejecutar(api_asignaciones_(Semana0, D), D, Resp).

api_asignaciones_(Semana0, D) :-
    api_h_fecha(Semana0, Fecha),
    inicio_semana(Fecha, Semana),
    findall(asignacion(E, F, T),
            ( asignacion(E, F, T),
              inicio_semana(F, Semana) ),
            Asignaciones0),
    ordenar_asignaciones(Asignaciones0, Asignaciones),
    api_h_lista_asignaciones(Asignaciones, D).

api_agregar_asignacion(Emp0, Fecha0, Turno0, Resp) :-
    api_h_ejecutar(
        api_agregar_asignacion_(Emp0, Fecha0, Turno0, D), D, Resp).

api_agregar_asignacion_(Emp0, Fecha0, Turno0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_fecha(Fecha0, Fecha),
    api_h_atomo(Turno0, Turno),
    agregar_asignacion(Emp, Fecha, Turno),
    api_h_asignacion(asignacion(Emp, Fecha, Turno), D).

api_eliminar_asignacion(Emp0, Fecha0, Turno0, Resp) :-
    api_h_ejecutar(
        api_eliminar_asignacion_(Emp0, Fecha0, Turno0, D), D, Resp).

api_eliminar_asignacion_(Emp0, Fecha0, Turno0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_fecha(Fecha0, Fecha),
    api_h_atomo(Turno0, TurnoElegido),
    asegurar(asignacion(Emp, Fecha, Turno), asignacion_inexistente(Emp, Fecha)),
    asegurar(Turno == TurnoElegido, asignacion_inexistente(Emp, Fecha)),
    eliminar_asignacion(Emp, Fecha),
    api_h_asignacion(asignacion(Emp, Fecha, Turno), D).

api_puede_asignarse(Emp0, Fecha0, Turno0, Resp) :-
    api_h_ejecutar(
        api_puede_asignarse_(Emp0, Fecha0, Turno0, D), D, Resp).

api_puede_asignarse_(Emp0, Fecha0, Turno0,
                     _{puede: Puede, motivos: MotivosS}) :-
    api_h_atomo(Emp0, Emp),
    api_h_fecha(Fecha0, Fecha),
    api_h_atomo(Turno0, Turno),
    validar_consulta(Emp, Fecha, Turno),
    (   puede_asignarse(Emp, Fecha, Turno)
    ->  Puede = true,
        MotivosS = []
    ;   Puede = false,
        motivos_rechazo(Emp, Fecha, Turno, Motivos),
        api_h_motivos(Fecha, Motivos, MotivosS)
    ).

api_motivos_rechazo(Emp0, Fecha0, Turno0, Resp) :-
    api_h_ejecutar(
        api_motivos_rechazo_(Emp0, Fecha0, Turno0, D), D, Resp).

api_motivos_rechazo_(Emp0, Fecha0, Turno0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_fecha(Fecha0, Fecha),
    api_h_atomo(Turno0, Turno),
    motivos_rechazo(Emp, Fecha, Turno, Motivos),
    api_h_motivos(Fecha, Motivos, D).

% ===============================================================
% 5. Planificador
% ===============================================================

api_planificar_semana(Semana0, Resp) :-
    api_h_ejecutar(api_planificar_semana_(Semana0, D), D, Resp).

api_planificar_semana_(Semana0, D) :-
    api_h_fecha(Semana0, Fecha),
    inicio_semana(Fecha, Semana),
    retractall(api_h_plan_pendiente(_)),
    planificar_semana(Semana, Plan, Huecos),
    assertz(api_h_plan_pendiente(semana(Semana, Plan, Huecos))),
    api_h_plan_datos(Semana, Plan, Huecos, D).

api_plan_pendiente(Resp) :-
    api_h_ejecutar(api_plan_pendiente_(D), D, Resp).

api_plan_pendiente_(D) :-
    api_h_plan_pendiente(semana(Semana, Plan, Huecos)),
    api_h_plan_datos(Semana, Plan, Huecos, D).

api_verificar_plan_pendiente(Resp) :-
    api_h_ejecutar(api_verificar_plan_pendiente_(D), D, Resp).

api_verificar_plan_pendiente_(_{valido: Valido, violaciones: ViolacionesD}) :-
    api_h_plan_pendiente(semana(_, Plan, _)),
    verificar_plan(Plan, Violaciones),
    maplist(api_h_violacion, Violaciones, ViolacionesD),
    (   Violaciones == []
    ->  Valido = true
    ;   Valido = false
    ).

api_confirmar_plan_pendiente(Resp) :-
    api_h_ejecutar(api_confirmar_plan_pendiente_(D), D, Resp).

api_confirmar_plan_pendiente_(D) :-
    api_h_plan_pendiente(semana(Semana, Plan, Huecos)),
    confirmar_plan(Plan),
    retractall(api_h_plan_pendiente(_)),
    api_h_plan_datos(Semana, Plan, Huecos, D).

api_descartar_plan_pendiente(Resp) :-
    api_h_ejecutar(api_descartar_plan_pendiente_(D), D, Resp).

api_descartar_plan_pendiente_(_{descartado: true}) :-
    retractall(api_h_plan_pendiente(_)).

api_ver_plan_semana(Semana0, Resp) :-
    api_h_ejecutar(api_ver_plan_semana_(Semana0, D), D, Resp).

api_ver_plan_semana_(Semana0, D) :-
    api_h_fecha(Semana0, Fecha),
    inicio_semana(Fecha, Semana),
    findall(asignacion(E, F, T),
            ( asignacion(E, F, T),
              inicio_semana(F, Semana) ),
            Asignaciones0),
    ordenar_asignaciones(Asignaciones0, Plan),
    necesidades_semana(Semana, Necesidades),
    maplist(api_h_necesidad_hueco, Necesidades, Huecos),
    api_h_plan_datos(Semana, Plan, Huecos, D).

api_h_necesidad_hueco(necesidad(Depto, Fecha, Turno, Faltan),
                      hueco(Depto, Fecha, Turno, Faltan)).

api_explicar_hueco(Depto0, Fecha0, Turno0, Resp) :-
    api_h_ejecutar(
        api_explicar_hueco_(Depto0, Fecha0, Turno0, D), D, Resp).

api_explicar_hueco_(Depto0, Fecha0, Turno0, D) :-
    api_h_atomo(Depto0, Depto),
    api_h_fecha(Fecha0, Fecha),
    api_h_atomo(Turno0, Turno),
    explicar_hueco(Depto, Fecha, Turno, Explicaciones),
    maplist(api_h_explicacion(Fecha), Explicaciones, D).

api_h_explicacion(Fecha, Emp-Motivos, D) :-
    api_h_txt(Emp, EmpS),
    api_h_motivos(Fecha, Motivos, MotivosS),
    D = _{emp: EmpS, motivos: MotivosS}.

api_registrar_ausencia_y_replanificar(Emp0, Tipo0, Ini0, Fin0, Resp) :-
    api_h_ejecutar(
        api_registrar_ausencia_y_replanificar_(Emp0, Tipo0, Ini0, Fin0, D),
        D, Resp).

api_registrar_ausencia_y_replanificar_(Emp0, Tipo0, Ini0, Fin0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_atomo(Tipo0, Tipo),
    api_h_fecha(Ini0, Ini),
    api_h_fecha(Fin0, Fin),
    registrar_ausencia_y_replanificar(Emp, Tipo, Ini, Fin, Resultado),
    Resultado = replanificacion(Afectadas, Nuevas, Huecos),
    api_h_lista_asignaciones(Afectadas, AfectadasD),
    api_h_lista_asignaciones(Nuevas, NuevasD),
    api_h_lista_huecos(Huecos, HuecosD),
    retractall(api_h_plan_pendiente(_)),
    D = _{afectadas: AfectadasD, nuevas: NuevasD, huecos: HuecosD}.

% ===============================================================
% 6. Desempeno
% ===============================================================

api_registrar_puntuacion(Emp0, Periodo0, Valor0, Resp) :-
    api_h_ejecutar(
        api_registrar_puntuacion_(Emp0, Periodo0, Valor0, D), D, Resp).

api_registrar_puntuacion_(Emp0, Periodo0, Valor0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_periodo(Periodo0, Periodo),
    api_h_numero(Valor0, Valor),
    registrar_puntuacion(Emp, Periodo, Valor),
    api_h_puntuacion(Periodo-Valor, D).

api_modificar_puntuacion(Emp0, Periodo0, Valor0, Resp) :-
    api_h_ejecutar(
        api_modificar_puntuacion_(Emp0, Periodo0, Valor0, D), D, Resp).

api_modificar_puntuacion_(Emp0, Periodo0, Valor0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_periodo(Periodo0, Periodo),
    api_h_numero(Valor0, Valor),
    modificar_puntuacion(Emp, Periodo, Valor),
    api_h_puntuacion(Periodo-Valor, D).

api_eliminar_puntuacion(Emp0, Periodo0, Resp) :-
    api_h_ejecutar(api_eliminar_puntuacion_(Emp0, Periodo0, D), D, Resp).

api_eliminar_puntuacion_(Emp0, Periodo0, _{periodo: PeriodoS}) :-
    api_h_atomo(Emp0, Emp),
    api_h_periodo(Periodo0, Periodo),
    eliminar_puntuacion(Emp, Periodo),
    api_h_periodo_txt(Periodo, PeriodoS).

api_puntuaciones(Emp0, Resp) :-
    api_h_ejecutar(api_puntuaciones_(Emp0, D), D, Resp).

api_puntuaciones_(Emp0, D) :-
    api_h_atomo(Emp0, Emp),
    puntuaciones_de(Emp, Lista),
    maplist(api_h_puntuacion, Lista, D).

api_h_puntuacion(Periodo-Valor, D) :-
    api_h_periodo_txt(Periodo, PeriodoS),
    D = _{periodo: PeriodoS, valor: Valor}.

api_evaluacion(Emp0, Fecha0, Resp) :-
    api_h_ejecutar(api_evaluacion_(Emp0, Fecha0, D), D, Resp).

api_evaluacion_(Emp0, Fecha0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_fecha(Fecha0, Fecha),
    evaluacion(Emp, Fecha, Evaluacion),
    Evaluacion = evaluacion(EvalEmp, Clases, Tendencia, Promedio,
                            Recomendaciones),
    api_h_txt(EvalEmp, EmpS),
    maplist(api_h_txt, Clases, ClasesS),
    api_h_txt(Tendencia, TendenciaS),
    (   Promedio == sin_datos
    ->  PromedioD = sin_datos
    ;   PromedioD = Promedio
    ),
    maplist(api_h_term_txt, Recomendaciones, RecomendacionesS),
    D = _{emp: EmpS, clases: ClasesS, tendencia: TendenciaS,
          promedio: PromedioD, recomendaciones: RecomendacionesS}.

api_candidato_a_ascenso(Emp0, Fecha0, Resp) :-
    api_h_ejecutar(
        api_candidato_a_ascenso_(Emp0, Fecha0, D), D, Resp).

api_candidato_a_ascenso_(Emp0, Fecha0, _{candidato: Candidato}) :-
    api_h_atomo(Emp0, Emp),
    api_h_fecha(Fecha0, Fecha),
    validar_empleado(Emp),
    validar_fecha(Fecha),
    (   candidato_a_ascenso(Emp, Fecha)
    ->  Candidato = true
    ;   Candidato = false
    ).

api_recomendaciones(Emp0, Fecha0, Resp) :-
    api_h_ejecutar(api_recomendaciones_(Emp0, Fecha0, D), D, Resp).

api_recomendaciones_(Emp0, Fecha0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_fecha(Fecha0, Fecha),
    recomendaciones(Emp, Fecha, Recomendaciones),
    maplist(api_h_term_txt, Recomendaciones, D).

api_parametros_desempeno(Resp) :-
    api_h_ejecutar(api_parametros_desempeno_(D), D, Resp).

api_parametros_desempeno_(D) :-
    findall(Nombre-Valor, parametro_desempeno(Nombre, Valor), Pares),
    sort(Pares, Ordenados),
    maplist(api_h_parametro, Ordenados, D).

api_h_parametro(Nombre-Valor, D) :-
    api_h_txt(Nombre, NombreS),
    D = _{nombre: NombreS, valor: Valor}.

api_establecer_parametro_desempeno(Nombre0, Valor0, Resp) :-
    api_h_ejecutar(
        api_establecer_parametro_desempeno_(Nombre0, Valor0, D), D, Resp).

api_establecer_parametro_desempeno_(Nombre0, Valor0, D) :-
    api_h_atomo(Nombre0, Nombre),
    api_h_numero(Valor0, Valor),
    establecer_parametro(Nombre, Valor),
    api_h_parametro(Nombre-Valor, D).

% ===============================================================
% 7. Tareas y asignacion inteligente
% ===============================================================

api_listar_tareas(Estado0, Resp) :-
    api_h_ejecutar(api_listar_tareas_(Estado0, D), D, Resp).

api_listar_tareas_(Estado0, D) :-
    api_h_txt(Estado0, EstadoS),
    findall(Id, api_h_tarea_filtrada(EstadoS, Id), Ids0),
    sort(Ids0, Ids),
    maplist(api_h_tarea, Ids, D).

api_h_tarea_filtrada(EstadoS, Id) :-
    tarea(Id, _, _, _, _, Estado),
    (   EstadoS == ""
    ->  true
    ;   EstadoS == "todas"
    ->  true
    ;   api_h_txt(Estado, EstadoS)
    ).

api_agregar_tarea(Id0, Desc0, Habilidad0, Horas0, Prioridad0, Resp) :-
    api_h_ejecutar(
        api_agregar_tarea_(Id0, Desc0, Habilidad0, Horas0, Prioridad0, D),
        D, Resp).

api_agregar_tarea_(Id0, Desc0, Habilidad0, Horas0, Prioridad0, D) :-
    api_h_atomo(Id0, Id),
    api_h_atomo(Desc0, Desc),
    api_h_atomo(Habilidad0, Habilidad),
    api_h_numero(Horas0, Horas),
    api_h_atomo(Prioridad0, Prioridad),
    agregar_tarea(Id, Desc, Habilidad, Horas, Prioridad),
    api_h_tarea(Id, D).

api_modificar_tarea(Id0, Campo0, Valor0, Resp) :-
    api_h_ejecutar(api_modificar_tarea_(Id0, Campo0, Valor0, D), D, Resp).

api_modificar_tarea_(Id0, Campo0, Valor0, D) :-
    api_h_atomo(Id0, Id),
    api_h_atomo(Campo0, Campo),
    api_h_valor_tarea(Campo, Valor0, Valor),
    modificar_tarea(Id, Campo, Valor),
    api_h_tarea(Id, D).

api_h_valor_tarea(horas, Valor0, Valor) :- !, api_h_numero(Valor0, Valor).
api_h_valor_tarea(_, Valor0, Valor) :- api_h_atomo(Valor0, Valor).

api_eliminar_tarea(Id0, Resp) :-
    api_h_ejecutar(api_eliminar_tarea_(Id0, D), D, Resp).

api_eliminar_tarea_(Id0, _{eliminado: IdS}) :-
    api_h_atomo(Id0, Id),
    eliminar_tarea(Id),
    api_h_txt(Id, IdS).

api_habilidades(Emp0, Resp) :-
    api_h_ejecutar(api_habilidades_(Emp0, D), D, Resp).

api_habilidades_(Emp0, D) :-
    api_h_atomo(Emp0, Emp),
    habilidades_de(Emp, Lista),
    maplist(api_h_habilidad, Lista, D).

api_h_habilidad(Habilidad-Nivel, D) :-
    api_h_txt(Habilidad, HabilidadS),
    D = _{habilidad: HabilidadS, nivel: Nivel}.

api_establecer_habilidad(Emp0, Habilidad0, Nivel0, Resp) :-
    api_h_ejecutar(
        api_establecer_habilidad_(Emp0, Habilidad0, Nivel0, D), D, Resp).

api_establecer_habilidad_(Emp0, Habilidad0, Nivel0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_atomo(Habilidad0, Habilidad),
    api_h_entero(Nivel0, Nivel),
    establecer_habilidad(Emp, Habilidad, Nivel),
    api_h_habilidad(Habilidad-Nivel, D).

api_eliminar_habilidad(Emp0, Habilidad0, Resp) :-
    api_h_ejecutar(api_eliminar_habilidad_(Emp0, Habilidad0, D), D, Resp).

api_eliminar_habilidad_(Emp0, Habilidad0, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_atomo(Habilidad0, Habilidad),
    eliminar_habilidad(Emp, Habilidad),
    api_h_habilidad(Habilidad-0, D).

api_ranking_tarea(Tarea0, Fecha0, Resp) :-
    api_h_ejecutar(api_ranking_tarea_(Tarea0, Fecha0, D), D, Resp).

api_ranking_tarea_(Tarea0, Fecha0, D) :-
    api_h_atomo(Tarea0, Tarea),
    api_h_fecha(Fecha0, Fecha),
    ranking_tarea(Tarea, Fecha, Ranking),
    maplist(api_h_ranking, Ranking, D).

api_h_ranking(candidato(Emp, Puntaje, Habilidad, Carga, Desempeno), D) :-
    api_h_txt(Emp, EmpS),
    D = _{emp: EmpS, puntaje: Puntaje, habilidad: Habilidad,
          carga: Carga, desempeno: Desempeno}.

api_mejor_empleado(Tarea0, Fecha0, Resp) :-
    api_h_ejecutar(api_mejor_empleado_(Tarea0, Fecha0, D), D, Resp).

api_mejor_empleado_(Tarea0, Fecha0, _{emp: EmpS, puntaje: Puntaje}) :-
    api_h_atomo(Tarea0, Tarea),
    api_h_fecha(Fecha0, Fecha),
    mejor_empleado(Tarea, Fecha, Emp, Puntaje),
    api_h_txt(Emp, EmpS).

api_excluidos_tarea(Tarea0, Fecha0, Resp) :-
    api_h_ejecutar(api_excluidos_tarea_(Tarea0, Fecha0, D), D, Resp).

api_excluidos_tarea_(Tarea0, Fecha0, D) :-
    api_h_atomo(Tarea0, Tarea),
    api_h_fecha(Fecha0, Fecha),
    excluidos_tarea(Tarea, Fecha, Excluidos),
    maplist(api_h_excluido(Fecha), Excluidos, D).

api_h_excluido(Fecha, Emp-Motivos, D) :-
    api_h_txt(Emp, EmpS),
    api_h_motivos(Fecha, Motivos, MotivosS),
    D = _{emp: EmpS, motivos: MotivosS}.

api_sugerir_asignaciones(Fecha0, Resp) :-
    api_h_ejecutar(api_sugerir_asignaciones_(Fecha0, D), D, Resp).

api_sugerir_asignaciones_(Fecha0, D) :-
    api_h_fecha(Fecha0, Fecha),
    sugerir_asignaciones(Fecha, Sugerencias),
    retractall(api_sugerencias_pendientes(_, _)),
    assertz(api_sugerencias_pendientes(Fecha, Sugerencias)),
    maplist(api_h_sugerencia, Sugerencias, SugerenciasD),
    api_h_fecha_txt(Fecha, FechaS),
    D = _{fecha: FechaS, sugerencias: SugerenciasD}.

api_h_sugerencia(sugerencia(Tarea, Emp, Puntaje), D) :-
    api_h_txt(Tarea, TareaS), api_h_txt(Emp, EmpS),
    D = _{tarea: TareaS, emp: EmpS, puntaje: Puntaje, sin_candidato: false}.
api_h_sugerencia(sin_candidato(Tarea), D) :-
    api_h_txt(Tarea, TareaS),
    D = _{tarea: TareaS, emp: '', puntaje: sin_datos, sin_candidato: true}.

api_confirmar_sugerencias(Fecha0, Resp) :-
    api_h_ejecutar(api_confirmar_sugerencias_(Fecha0, D), D, Resp).

api_confirmar_sugerencias_(Fecha0, D) :-
    api_h_fecha(Fecha0, Fecha),
    api_sugerencias_pendientes(FechaGuardada, Sugerencias),
    FechaGuardada == Fecha,
    confirmar_sugerencias(Sugerencias, Fecha),
    retractall(api_sugerencias_pendientes(_, _)),
    maplist(api_h_sugerencia, Sugerencias, SugerenciasD),
    api_h_fecha_txt(Fecha, FechaS),
    D = _{fecha: FechaS, sugerencias: SugerenciasD}.

api_asignar_tarea(Tarea0, Emp0, Fecha0, Resp) :-
    api_h_ejecutar(api_asignar_tarea_(Tarea0, Emp0, Fecha0, D), D, Resp).

api_asignar_tarea_(Tarea0, Emp0, Fecha0,
                   _{tarea: TareaS, emp: EmpS}) :-
    api_h_atomo(Tarea0, Tarea),
    api_h_atomo(Emp0, Emp),
    api_h_fecha(Fecha0, Fecha),
    asignar_tarea(Tarea, Emp, Fecha),
    api_h_txt(Tarea, TareaS),
    api_h_txt(Emp, EmpS).

api_desasignar_tarea(Tarea0, Fecha0, Resp) :-
    api_h_ejecutar(api_desasignar_tarea_(Tarea0, Fecha0, D), D, Resp).

api_desasignar_tarea_(Tarea0, Fecha0, _{tarea: TareaS, desasignada: true}) :-
    api_h_atomo(Tarea0, Tarea),
    api_h_fecha(Fecha0, _),
    desasignar_tarea(Tarea),
    api_h_txt(Tarea, TareaS).

% ===============================================================
% 8. Metricas y nomina
% ===============================================================

api_indicadores_semana(Semana0, Resp) :-
    api_h_ejecutar(api_indicadores_semana_(Semana0, D), D, Resp).

api_indicadores_semana_(Semana0, D) :-
    api_h_fecha(Semana0, Fecha),
    indicadores_semana(Fecha, Indicadores),
    Indicadores = indicadores(Semana, Horas, Equidad, Nomina, Ausentismo,
                              Cobertura, Violaciones),
    api_h_fecha_txt(Semana, SemanaS),
    maplist(api_h_horas, Horas, HorasD),
    api_h_equidad(Equidad, EquidadD),
    api_h_nomina_semana(Nomina, NominaD),
    api_h_ausentismo(Ausentismo, AusentismoD),
    api_h_cobertura(Cobertura, CoberturaD),
    maplist(api_h_conteo, Violaciones, ViolacionesD),
    D = _{semana: SemanaS, horas: HorasD, equidad: EquidadD,
          nomina: NominaD, ausentismo: AusentismoD,
          cobertura: CoberturaD, violaciones: ViolacionesD}.

api_h_horas(horas(Emp, Horas), D) :-
    api_h_txt(Emp, EmpS),
    D = _{emp: EmpS, horas: Horas}.

api_h_nomina_semana(nomina_semana(Lista, Total), D) :-
    api_h_nomina_lista(Lista, Filas),
    D = _{empleados: Filas, total: Total}.

api_h_nomina_mes(nomina_mes(Lista, Total), D) :-
    api_h_nomina_lista(Lista, Filas),
    D = _{empleados: Filas, total: Total}.

api_horas_semana(Semana0, Resp) :-
    api_h_ejecutar(api_horas_semana_(Semana0, D), D, Resp).

api_horas_semana_(Semana0, D) :-
    api_h_fecha(Semana0, Fecha),
    horas_semana(Fecha, [], Horas),
    maplist(api_h_horas, Horas, D).

api_equidad_semana(Semana0, Resp) :-
    api_h_ejecutar(api_equidad_semana_(Semana0, D), D, Resp).

api_equidad_semana_(Semana0, D) :-
    api_h_fecha(Semana0, Fecha),
    equidad_semana(Fecha, [], Equidad),
    api_h_equidad(Equidad, D).

%% api_nomina_empleado(+Emp, +Semana, +Opciones, -Resp)
%% Opciones es una lista Prolog (normalmente []). La consola no filtra.
api_nomina_empleado(Emp0, Semana0, Opciones, Resp) :-
    api_h_ejecutar(
        api_h_nomina_empleado_(Emp0, Semana0, Opciones, D), D, Resp).

api_h_nomina_empleado_(Emp0, Semana0, _Opciones, D) :-
    api_h_atomo(Emp0, Emp),
    api_h_fecha(Semana0, Fecha),
    nomina_empleado(Emp, Fecha, Nomina),
    api_h_nomina(Nomina, D).

api_nomina_semana(Semana0, Resp) :-
    api_h_ejecutar(api_nomina_semana_(Semana0, D), D, Resp).

api_nomina_semana_(Semana0, D) :-
    api_h_fecha(Semana0, Fecha),
    nomina_semana(Fecha, [], Resultado),
    api_h_nomina_semana(Resultado, D).

api_nomina_mes(Periodo0, Resp) :-
    api_h_ejecutar(api_nomina_mes_(Periodo0, D), D, Resp).

api_nomina_mes_(Periodo0, D) :-
    api_h_periodo(Periodo0, Periodo),
    nomina_mes(Periodo, [], Resultado),
    api_h_nomina_mes(Resultado, D).

api_ausentismo(Ini0, Fin0, Resp) :-
    api_h_ejecutar(api_ausentismo_(Ini0, Fin0, D), D, Resp).

api_ausentismo_(Ini0, Fin0, D) :-
    api_h_fecha(Ini0, Ini),
    api_h_fecha(Fin0, Fin),
    ausentismo(Ini, Fin, [], Resultado),
    api_h_ausentismo(Resultado, D).

api_cobertura_semana(Semana0, Resp) :-
    api_h_ejecutar(api_cobertura_semana_(Semana0, D), D, Resp).

api_cobertura_semana_(Semana0, D) :-
    api_h_fecha(Semana0, Fecha),
    cobertura_semana(Fecha, Resultado),
    api_h_cobertura(Resultado, D).

api_violaciones_evitadas(Semana0, Resp) :-
    api_h_ejecutar(api_violaciones_evitadas_(Semana0, D), D, Resp).

api_violaciones_evitadas_(Semana0, D) :-
    api_h_fecha(Semana0, Fecha),
    violaciones_evitadas_semana(Fecha, Conteo),
    maplist(api_h_conteo, Conteo, D).

api_parametros_nomina(Resp) :-
    api_h_ejecutar(api_parametros_nomina_(D), D, Resp).

api_parametros_nomina_(D) :-
    findall(Nombre-Valor, parametro_nomina(Nombre, Valor), Pares),
    sort(Pares, Ordenados),
    maplist(api_h_parametro, Ordenados, D).

api_establecer_parametro_nomina(Nombre0, Valor0, Resp) :-
    api_h_ejecutar(
        api_establecer_parametro_nomina_(Nombre0, Valor0, D), D, Resp).

api_establecer_parametro_nomina_(Nombre0, Valor0, D) :-
    api_h_atomo(Nombre0, Nombre),
    api_h_numero(Valor0, Valor),
    establecer_parametro_nomina(Nombre, Valor),
    api_h_parametro(Nombre-Valor, D).

api_parametros_asignacion(Resp) :-
    api_h_ejecutar(api_parametros_asignacion_(D), D, Resp).

api_parametros_asignacion_(D) :-
    findall(Nombre-Valor, parametro_asignacion(Nombre, Valor), Pares),
    sort(Pares, Ordenados),
    maplist(api_h_parametro, Ordenados, D).

api_establecer_parametro_asignacion(Nombre0, Valor0, Resp) :-
    api_h_ejecutar(
        api_establecer_parametro_asignacion_(Nombre0, Valor0, D), D, Resp).

api_establecer_parametro_asignacion_(Nombre0, Valor0, D) :-
    api_h_atomo(Nombre0, Nombre),
    api_h_numero(Valor0, Valor),
    establecer_parametro_asignacion(Nombre, Valor),
    api_h_parametro(Nombre-Valor, D).

% ===============================================================
% 9. Sistema y persistencia
% ===============================================================

%% api_iniciar(+Ruta, -Resp)
%% Fija la ruta del estado y carga el archivo si existe. Es el punto de
%% entrada que usa puente.iniciar/2; no se expone en los menus.
api_iniciar(Ruta0, Resp) :-
    api_h_ejecutar(api_iniciar_(Ruta0, D), D, Resp).

api_iniciar_(Ruta0, _{ruta: RutaS, cargado: Cargado}) :-
    api_h_txt(Ruta0, RutaS),
    establecer_ruta_estado(RutaS),
    (   exists_file(RutaS)
    ->  Cargado = true
    ;   Cargado = false
    ),
    iniciar_base.

api_guardar(Resp) :-
    api_h_ejecutar(api_guardar_(D), D, Resp).

api_guardar_(_{guardado: true, ruta: RutaS}) :-
    guardar_base,
    ruta_estado(Ruta),
    api_h_txt(Ruta, RutaS).

api_cargar(Resp) :-
    api_h_ejecutar(api_cargar_(D), D, Resp).

api_cargar_(_{cargado: true, ruta: RutaS}) :-
    cargar_base,
    retractall(api_h_plan_pendiente(_)),
    retractall(api_sugerencias_pendientes(_, _)),
    ruta_estado(Ruta),
    api_h_txt(Ruta, RutaS).

api_ruta_estado(Resp) :-
    api_h_ejecutar(api_ruta_estado_(D), D, Resp).

api_ruta_estado_(_{ruta: RutaS}) :-
    ruta_estado(Ruta),
    api_h_txt(Ruta, RutaS).

api_fijar_ruta_estado(Ruta0, Resp) :-
    api_h_ejecutar(api_fijar_ruta_estado_(Ruta0, D), D, Resp).

api_fijar_ruta_estado_(Ruta0, _{ruta: RutaS}) :-
    api_h_txt(Ruta0, RutaS),
    establecer_ruta_estado(RutaS).

api_resumen(Resp) :-
    api_h_ejecutar(api_resumen_(D), D, Resp).

api_resumen_(D) :-
    aggregate_all(count, empleado(_, _, _, _, _, _), Empleados),
    aggregate_all(count, depto(_, _), Deptos),
    aggregate_all(count, cargo(_, _, _, _), Cargos),
    aggregate_all(count, tarea(_, _, _, _, _, _), Tareas),
    aggregate_all(count, asignacion(_, _, _), Asignaciones),
    aggregate_all(count, certificacion(_, _, _), Certificaciones),
    aggregate_all(count, ausencia(_, _, _, _), Ausencias),
    aggregate_all(count, puntuacion(_, _, _), Puntuaciones),
    aggregate_all(count, habilidad(_, _, _), Habilidades),
    ruta_estado(Ruta),
    api_h_txt(Ruta, RutaS),
    D = _{empleados: Empleados, deptos: Deptos, cargos: Cargos,
          tareas: Tareas, asignaciones: Asignaciones,
          certificaciones: Certificaciones, ausencias: Ausencias,
          puntuaciones: Puntuaciones, habilidades: Habilidades,
          ruta: RutaS}.

api_version(Resp) :-
    api_h_ejecutar(api_version_(D), D, Resp).

api_version_(_{swipl: VersionS, anio: Anio, mes: Mes, dia: Dia}) :-
    current_prolog_flag(version, Version),
    Major is Version // 10000,
    Minor is (Version // 100) mod 100,
    Patch is Version mod 100,
    format(string(VersionS), "~w.~w.~w", [Major, Minor, Patch]),
    get_time(Ahora),
    stamp_date_time(Ahora, date(Anio, Mes, Dia, _, _, _, _, _, _), local).

