:- encoding(utf8).
%% persistencia.pl
%% Guardado y carga del estado del sistema (Fase 1.4 del plan).
%%
%% El estado son los hechos dinámicos: cargo/4, depto/2, empleado/6, tarea/6,
%% jefe_de/2, certificacion/3 y ausencia/4. Se guarda como texto Prolog legible
%% (un hecho por línea) en data/estado.pl. Los catálogos estáticos
%% (prioridad_tarea/2, estado_tarea/1, tipo_ausencia/1 y
%% umbral_alerta_certificacion/1) no forman parte del estado guardado.
%%
%% Flujo previsto:
%%   - Al arrancar:  iniciar_base/0   (carga data/estado.pl si existe; si no,
%%                                      se quedan los datos de ejemplo de prolog/datos/)
%%   - Al terminar:  guardar_base/0
%%
%% Garantías:
%%   - Guardado atómico: se escribe a un archivo temporal y luego se renombra,
%%     así un fallo a mitad de escritura no corrompe el estado anterior.
%%   - Carga segura: el archivo se lee como DATOS (no se ejecuta nada) y se valida
%%     por completo antes de tocar la base. Si algo falla se lanza
%%     rrhh_error(Motivo) y la base queda exactamente como estaba.
%%
%% Motivos de error propios de este módulo:
%%   archivo_inexistente(Ruta), archivo_ilegible(Ruta, Causa),
%%   estado_corrupto(Termino), clave_duplicada(Clave),
%%   referencia_rota(Registro, Referencia), ciclo_jerarquia(Empleado),
%%   nivel_incompatible(jefe_de(Empleado), jefe(Jefe)), ausencia_solapada(Emp, Ini, Fin)
%%   (más los de validación de gestion.pl, p. ej. salario_invalido(S)).
%%
%% Compatibilidad: un archivo de la Fase 1 (sin jefe_de/2) o de la Fase 2 (sin
%% certificacion/3 ni ausencia/4) carga sin error y deja vacíos los hechos que
%% falten (la jerarquía, las certificaciones y las ausencias solo se rellenan
%% con las operaciones del CRUD o con un estado guardado posterior).
%%
%% Depende de gestion.pl (validaciones y error_rrhh/1): cargar después de él.

:- dynamic ruta_personalizada/1, ruta_estado_defecto/1.

% Ruta por defecto: <raíz del proyecto>/data/estado.pl, calculada a partir de la
% ubicación de este archivo (no depende del directorio desde el que se ejecute).
:- retractall(ruta_estado_defecto(_)),
   prolog_load_context(directory, Dir),
   directory_file_path(Dir, '../data/estado.pl', Relativa),
   absolute_file_name(Relativa, Absoluta),
   assertz(ruta_estado_defecto(Absoluta)).

%% Predicados que forman el estado (Nombre/Aridad).
predicado_persistente(cargo/4).
predicado_persistente(depto/2).
predicado_persistente(empleado/6).
predicado_persistente(tarea/6).
predicado_persistente(jefe_de/2).
predicado_persistente(certificacion/3).
predicado_persistente(ausencia/4).

% ===============================================================
% Ruta del archivo de estado
% ===============================================================

ruta_estado(Ruta) :-
    (   ruta_personalizada(R) -> Ruta = R
    ;   ruta_estado_defecto(Ruta)
    ).

establecer_ruta_estado(Ruta) :-
    retractall(ruta_personalizada(_)),
    assertz(ruta_personalizada(Ruta)).

restablecer_ruta_estado :-
    retractall(ruta_personalizada(_)).

% ===============================================================
% Guardar
% ===============================================================

guardar_base :-
    ruta_estado(Ruta),
    guardar_base(Ruta).

%% guardar_base(+Archivo): crea los directorios que falten y escribe de forma atómica.
guardar_base(Archivo) :-
    file_directory_name(Archivo, Directorio),
    make_directory_path(Directorio),
    atom_concat(Archivo, '.tmp', Temporal),
    catch(
        setup_call_cleanup(
            open(Temporal, write, Salida, [encoding(utf8)]),
            escribir_base(Salida),
            close(Salida)),
        Error,
        ( catch(delete_file(Temporal), _, true), throw(Error) )),
    rename_file(Temporal, Archivo).

escribir_base(Salida) :-
    format(Salida, "%% Estado del sistema de RRHH.~n", []),
    format(Salida, "%% Generado automaticamente por guardar_base/0; no editar a mano.~n", []),
    forall(predicado_persistente(Nombre/Aridad),
           (   functor(Hecho, Nombre, Aridad),
               forall(Hecho, portray_clause(Salida, Hecho))
           )).

% ===============================================================
% Cargar
% ===============================================================

%% iniciar_base: carga el estado guardado si existe; si no, no hace nada.
iniciar_base :-
    ruta_estado(Ruta),
    (   exists_file(Ruta)
    ->  cargar_base(Ruta)
    ;   true
    ).

cargar_base :-
    ruta_estado(Ruta),
    cargar_base(Ruta).

%% cargar_base(+Archivo): reemplaza TODA la base por el contenido del archivo.
%% Primero lee y valida; solo si todo es correcto modifica la base.
cargar_base(Archivo) :-
    (   exists_file(Archivo)
    ->  true
    ;   error_rrhh(archivo_inexistente(Archivo))
    ),
    leer_terminos(Archivo, Terminos),
    clasificar(Terminos, Cargos, Deptos, Empleados, Tareas, Jerarquia,
               Certificaciones, Ausencias),
    maplist(claves_unicas,
            [Cargos, Deptos, Empleados, Tareas, Jerarquia, Certificaciones, Ausencias]),
    validar_referencias(Cargos, Deptos, Empleados, Jerarquia,
                        Certificaciones, Ausencias),
    reemplazar_base(Cargos, Deptos, Empleados, Tareas, Jerarquia,
                    Certificaciones, Ausencias).

leer_terminos(Archivo, Terminos) :-
    catch(
        setup_call_cleanup(
            open(Archivo, read, Entrada, [encoding(utf8)]),
            leer_todos(Entrada, Terminos),
            close(Entrada)),
        error(syntax_error(Causa), _),
        error_rrhh(archivo_ilegible(Archivo, Causa))).

leer_todos(Entrada, Terminos) :-
    read_term(Entrada, T, []),
    (   T == end_of_file
    ->  Terminos = []
    ;   Terminos = [T|Resto],
        leer_todos(Entrada, Resto)
    ).

%% clasificar(+Terminos, -Cargos, -Deptos, -Empleados, -Tareas, -Jerarquia,
%%           -Certificaciones, -Ausencias)
%% Cada término debe ser un hecho completo (sin variables) de un predicado persistente
%% y pasar la validación de sus campos.
clasificar([], [], [], [], [], [], [], []).
clasificar([T|Resto], Cs, Ds, Es, Ts, Js, Certs, Auses) :-
    clasificar(Resto, Cs0, Ds0, Es0, Ts0, Js0, Certs0, Auses0),
    (   \+ ground(T)
    ->  error_rrhh(estado_corrupto(T))
    ;   T = cargo(_, _, _, _)
    ->  validar_registro(T), Cs = [T|Cs0], Ds = Ds0, Es = Es0, Ts = Ts0, Js = Js0,
        Certs = Certs0, Auses = Auses0
    ;   T = depto(_, _)
    ->  validar_registro(T), Cs = Cs0, Ds = [T|Ds0], Es = Es0, Ts = Ts0, Js = Js0,
        Certs = Certs0, Auses = Auses0
    ;   T = empleado(_, _, _, _, _, _)
    ->  validar_registro(T), Cs = Cs0, Ds = Ds0, Es = [T|Es0], Ts = Ts0, Js = Js0,
        Certs = Certs0, Auses = Auses0
    ;   T = tarea(_, _, _, _, _, _)
    ->  validar_registro(T), Cs = Cs0, Ds = Ds0, Es = Es0, Ts = [T|Ts0], Js = Js0,
        Certs = Certs0, Auses = Auses0
    ;   T = jefe_de(_, _)
    ->  validar_registro(T), Cs = Cs0, Ds = Ds0, Es = Es0, Ts = Ts0, Js = [T|Js0],
        Certs = Certs0, Auses = Auses0
    ;   T = certificacion(_, _, _)
    ->  validar_registro(T), Cs = Cs0, Ds = Ds0, Es = Es0, Ts = Ts0, Js = Js0,
        Certs = [T|Certs0], Auses = Auses0
    ;   T = ausencia(_, _, _, _)
    ->  validar_registro(T), Cs = Cs0, Ds = Ds0, Es = Es0, Ts = Ts0, Js = Js0,
        Certs = Certs0, Auses = [T|Auses0]
    ;   error_rrhh(estado_corrupto(T))
    ).

%% validar_registro(+Hecho): validación de campos, sin consultar la base actual.
validar_registro(cargo(Nombre, MaxH, Descanso, Nivel)) :-
    asegurar(texto_valido(Nombre), nombre_invalido(Nombre)),
    validar_cargo(MaxH, Descanso, Nivel).
validar_registro(depto(Nombre, Jefe)) :-
    asegurar(texto_valido(Nombre), nombre_invalido(Nombre)),
    asegurar(texto_valido(Jefe),   id_invalido(Jefe)).
validar_registro(empleado(Id, Nombre, _, _, Salario, Fecha)) :-
    asegurar(texto_valido(Id),         id_invalido(Id)),
    asegurar(texto_valido(Nombre),     nombre_invalido(Nombre)),
    asegurar(numero_positivo(Salario), salario_invalido(Salario)),
    asegurar(fecha_valida(Fecha),      fecha_invalida(Fecha)).
validar_registro(tarea(Id, Desc, Habilidad, Horas, Prioridad, Estado)) :-
    asegurar(texto_valido(Id), id_invalido(Id)),
    validar_tarea(Desc, Habilidad, Horas, Prioridad, Estado).
validar_registro(jefe_de(Empleado, Jefe)) :-
    asegurar(texto_valido(Empleado), id_invalido(Empleado)),
    asegurar(texto_valido(Jefe),     id_invalido(Jefe)).
validar_registro(certificacion(Empleado, Cert, Vencimiento)) :-
    asegurar(texto_valido(Empleado),    id_invalido(Empleado)),
    asegurar(texto_valido(Cert),        nombre_invalido(Cert)),
    asegurar(fecha_valida(Vencimiento), fecha_invalida(Vencimiento)).
validar_registro(ausencia(Empleado, Tipo, Inicio, Fin)) :-
    asegurar(texto_valido(Empleado),                id_invalido(Empleado)),
    asegurar((atom(Tipo), tipo_ausencia(Tipo)),     tipo_ausencia_invalido(Tipo)),
    asegurar(fecha_valida(Inicio),                  fecha_invalida(Inicio)),
    asegurar(fecha_valida(Fin),                     fecha_invalida(Fin)),
    asegurar(Inicio @=< Fin,                        rango_invalido(Inicio, Fin)).

%% clave_de(+Hecho, -Clave): clave natural de cada hecho persistente.
%% La mayoria usa solo el primer argumento, pero certificaciones y ausencias
%% tienen clave compuesta (Emp-Cert y Emp-Ini).
clave_de(cargo(Nombre, _, _, _),              Nombre).
clave_de(depto(Nombre, _),                    Nombre).
clave_de(empleado(Id, _, _, _, _, _),         Id).
clave_de(tarea(Id, _, _, _, _, _),            Id).
clave_de(jefe_de(Empleado, _),                Empleado).
clave_de(certificacion(Empleado, Cert, _),    Empleado-Cert).
clave_de(ausencia(Empleado, _, Inicio, _),    Empleado-Inicio).

%% claves_unicas(+Registros): la clave natural no puede repetirse.
claves_unicas(Registros) :-
    maplist(clave_de, Registros, Claves),
    (   select(Clave, Claves, Resto), memberchk(Clave, Resto)
    ->  error_rrhh(clave_duplicada(Clave))
    ;   true
    ).

%% validar_referencias(+Cargos, +Deptos, +Empleados, +Jerarquia,
%%                     +Certificaciones, +Ausencias)
%% Integridad referencial y, para jefe_de/2, también nivel e inexistencia de
%% ciclos. Los ciclos se comprueban antes que el nivel para dar un diagnóstico
%% más específico (un ciclo siempre acaba violando el nivel). Las
%% certificaciones y ausencias deben referir empleados de la lista cargada y un
%% mismo empleado no puede tener ausencias solapadas. Todo se valida sobre las
%% listas candidatas, nunca sobre la base actual.
validar_referencias(Cargos, Deptos, Empleados, Jerarquia,
                    Certificaciones, Ausencias) :-
    forall(member(empleado(Id, _, Cargo, Depto, _, _), Empleados),
           (   (   member(cargo(Cargo, _, _, _), Cargos)
               ->  true
               ;   error_rrhh(referencia_rota(empleado(Id), cargo(Cargo)))
               ),
               (   member(depto(Depto, _), Deptos)
               ->  true
               ;   error_rrhh(referencia_rota(empleado(Id), depto(Depto)))
               )
           )),
    forall(member(depto(Depto, Jefe), Deptos),
           (   member(empleado(Jefe, _, _, Depto, _, _), Empleados)
           ->  true
           ;   error_rrhh(referencia_rota(depto(Depto), jefe(Jefe)))
           )),
    forall(member(jefe_de(Empleado, Jefe), Jerarquia),
           (   member(empleado(Empleado, _, _, _, _, _), Empleados)
           ->  true
           ;   error_rrhh(referencia_rota(jefe_de(Empleado), empleado(Empleado)))
           )),
    forall(member(jefe_de(Empleado, Jefe), Jerarquia),
           (   member(empleado(Jefe, _, _, _, _, _), Empleados)
           ->  true
           ;   error_rrhh(referencia_rota(jefe_de(Empleado), empleado(Jefe)))
           )),
    forall(member(jefe_de(Empleado, _), Jerarquia),
           (   ciclo_en_jerarquia(Empleado, Jerarquia)
           ->  error_rrhh(ciclo_jerarquia(Empleado))
           ;   true
           )),
    forall(member(jefe_de(Empleado, Jefe), Jerarquia),
           (   nivel_jefe_valido_en_listas(Empleado, Jefe, Empleados, Cargos)
           ->  true
           ;   error_rrhh(nivel_incompatible(jefe_de(Empleado), jefe(Jefe)))
           )),
    forall(member(certificacion(Empleado, _, _), Certificaciones),
           (   member(empleado(Empleado, _, _, _, _, _), Empleados)
           ->  true
           ;   error_rrhh(referencia_rota(certificacion(Empleado), empleado(Empleado)))
           )),
    forall(member(ausencia(Empleado, _, _, _), Ausencias),
           (   member(empleado(Empleado, _, _, _, _, _), Empleados)
           ->  true
           ;   error_rrhh(referencia_rota(ausencia(Empleado), empleado(Empleado)))
           )),
    sin_solapamientos(Ausencias).

%% sin_solapamientos(+Ausencias): ningun empleado puede tener dos ausencias que
%% compartan dias. Se comparan todos los pares sobre la lista candidata.
sin_solapamientos(Ausencias) :-
    forall(select(ausencia(Empleado, _, Inicio, Fin), Ausencias, Resto),
           forall(member(ausencia(Empleado, _, Inicio2, Fin2), Resto),
                  (   rangos_solapan(Inicio, Fin, Inicio2, Fin2)
                  ->  error_rrhh(ausencia_solapada(Empleado, Inicio2, Fin2))
                  ;   true
                  ))).

%% ciclo_en_jerarquia(+Empleado, +Jerarquia): ¿se vuelve a Empleado siguiendo
%% la cadena de jefes? Recorre solo la lista candidata (no la base actual).
ciclo_en_jerarquia(Empleado, Jerarquia) :-
    jefe_en_lista(Empleado, Jerarquia, Jefe),
    alcanza_en_lista(Jefe, Empleado, Jerarquia, [Empleado]).

alcanza_en_lista(Objetivo, Objetivo, _, _).
alcanza_en_lista(Actual, Objetivo, Jerarquia, Visitados) :-
    \+ memberchk(Actual, Visitados),
    jefe_en_lista(Actual, Jerarquia, Siguiente),
    alcanza_en_lista(Siguiente, Objetivo, Jerarquia, [Actual|Visitados]).

jefe_en_lista(Empleado, Jerarquia, Jefe) :-
    member(jefe_de(Empleado, Jefe), Jerarquia).

nivel_jefe_valido_en_listas(Empleado, Jefe, Empleados, Cargos) :-
    member(empleado(Empleado, _, CargoEmpleado, _, _, _), Empleados),
    member(empleado(Jefe, _, CargoJefe, _, _, _), Empleados),
    member(cargo(CargoEmpleado, _, _, NivelEmpleado), Cargos),
    member(cargo(CargoJefe, _, _, NivelJefe), Cargos),
    NivelJefe > NivelEmpleado.

reemplazar_base(Cargos, Deptos, Empleados, Tareas, Jerarquia,
                Certificaciones, Ausencias) :-
    retractall(cargo(_, _, _, _)),
    retractall(depto(_, _)),
    retractall(empleado(_, _, _, _, _, _)),
    retractall(tarea(_, _, _, _, _, _)),
    retractall(jefe_de(_, _)),
    retractall(certificacion(_, _, _)),
    retractall(ausencia(_, _, _, _)),
    maplist(assertz, Cargos),
    maplist(assertz, Deptos),
    maplist(assertz, Empleados),
    maplist(assertz, Tareas),
    maplist(assertz, Jerarquia),
    maplist(assertz, Certificaciones),
    maplist(assertz, Ausencias).
