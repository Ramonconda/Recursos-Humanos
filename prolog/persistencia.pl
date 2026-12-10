:- encoding(utf8).
%% persistencia.pl
%% Guardado y carga del estado del sistema (Fases 1.4 y 4 a 6 del plan).
%%
%% El estado son los hechos dinámicos: cargo/4, depto/2, empleado/6, tarea/6,
%% jefe_de/2, certificacion/3, ausencia/4, asignacion/3, disponibilidad/3,
%% requiere_cert/2, cobertura_requerida/3, preferencia/3, puntuacion/3,
%% habilidad/3 y asignacion_tarea/2. Se guarda como texto Prolog legible (un
%% hecho por línea) en data/estado.pl. Los catálogos estáticos
%% (prioridad_tarea/2, estado_tarea/1, tipo_ausencia/1,
%% umbral_alerta_certificacion/1, turno/4, dia_valido/1 y
%% nivel_habilidad_maximo/1) y los parámetros de desempeño, asignación y nómina
%% (parametro_desempeno/2, parametro_asignacion/2 y parametro_nomina/2) no
%% forman parte del estado guardado: los parámetros vuelven a sus valores por
%% defecto al reiniciar.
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
%% Compatibilidad: un archivo de la Fase 1 (sin jefe_de/2), de la Fase 2 (sin
%% certificacion/3 ni ausencia/4), de la Fase 3 (sin asignacion/3,
%% disponibilidad/3 ni requiere_cert/2), de la Fase 4 (sin
%% cobertura_requerida/3 ni preferencia/3), de la Fase 5 (sin puntuacion/3) o
%% de la Fase 6 (sin habilidad/3 ni asignacion_tarea/2) carga sin error y deja
%% vacíos los hechos que falten. La carga valida estructura y referencias, pero
%% no vuelve a evaluar las restricciones de las asignaciones cargadas (D16). Al
%% cargar se reemplaza toda la base, incluidos el seed de cobertura,
%% preferencias, puntuaciones, habilidades y asignaciones de tarea; los
%% parámetros de desempeño, asignación y nómina no se persisten y no se tocan.
%%
%% Depende de gestion.pl (validaciones y error_rrhh/1) y de reglas/desempeno.pl
%% (periodo_valido/1): cargar después de ellos.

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
predicado_persistente(asignacion/3).
predicado_persistente(disponibilidad/3).
predicado_persistente(requiere_cert/2).
predicado_persistente(cobertura_requerida/3).
predicado_persistente(preferencia/3).
predicado_persistente(puntuacion/3).
predicado_persistente(habilidad/3).
predicado_persistente(asignacion_tarea/2).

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
    normalizar_separadores(Archivo, Ruta),
    file_directory_name(Ruta, Directorio),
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

%% normalizar_separadores(+Ruta, -Normalizada): file_directory_name/2 solo
%% reconoce '/' como separador. Python entrega las rutas de Windows con '\',
%% así que se normalizan antes de calcular el directorio que hay que crear.
normalizar_separadores(Ruta, Normalizada) :-
    atomic_list_concat(Particiones, '\\', Ruta),
    atomic_list_concat(Particiones, '/', Normalizada).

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
    clasificar(Terminos, Base),
    maplist(claves_unicas_grupo, Base),
    validar_referencias(Base),
    reemplazar_base(Base).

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

%% clasificar(+Terminos, -Base)
%% Base es una lista de pares Predicado-Hechos, uno por cada predicado
%% persistente (en el orden de predicado_persistente/1). Cada término debe ser
%% un hecho completo (sin variables) de un predicado persistente y pasar la
%% validación de sus campos.
clasificar(Terminos, Base) :-
    findall(Nombre/Aridad, predicado_persistente(Nombre/Aridad), Predicados),
    maplist(grupo_vacio, Predicados, Base0),
    foldl(agregar_termino, Terminos, Base0, Base).

grupo_vacio(Predicado, Predicado-[]).

agregar_termino(Termino, Base0, Base) :-
    (   ground(Termino)
    ->  true
    ;   error_rrhh(estado_corrupto(Termino))
    ),
    functor(Termino, Nombre, Aridad),
    Predicado = Nombre/Aridad,
    (   select(Predicado-Hechos0, Base0, Resto)
    ->  validar_registro(Termino),
        append(Hechos0, [Termino], Hechos),
        Base = [Predicado-Hechos|Resto]
    ;   error_rrhh(estado_corrupto(Termino))
    ).

%% claves_unicas_grupo(+Predicado-Hechos)
claves_unicas_grupo(_-Hechos) :-
    claves_unicas(Hechos).

%% hechos_de(+Predicado, +Base, -Hechos)
hechos_de(Predicado, Base, Hechos) :-
    memberchk(Predicado-Hechos, Base).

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
validar_registro(asignacion(Empleado, Fecha, Turno)) :-
    asegurar(texto_valido(Empleado),                id_invalido(Empleado)),
    asegurar(fecha_valida(Fecha),                   fecha_invalida(Fecha)),
    asegurar((atom(Turno), turno(Turno, _, _, _)),  turno_inexistente(Turno)).
validar_registro(disponibilidad(Empleado, Dia, Turno)) :-
    asegurar(texto_valido(Empleado),                id_invalido(Empleado)),
    asegurar((atom(Dia), dia_valido(Dia)),          dia_invalido(Dia)),
    asegurar((atom(Turno), turno(Turno, _, _, _)),  turno_inexistente(Turno)).
validar_registro(requiere_cert(turno(Turno), Cert)) :-
    asegurar((atom(Turno), turno(Turno, _, _, _)),  turno_inexistente(Turno)),
    asegurar(texto_valido(Cert),                    nombre_invalido(Cert)).
validar_registro(requiere_cert(tarea(Id), Cert)) :-
    asegurar(texto_valido(Id),                      id_invalido(Id)),
    asegurar(texto_valido(Cert),                    nombre_invalido(Cert)).
validar_registro(requiere_cert(Objetivo, _)) :-
    error_rrhh(objetivo_invalido(Objetivo)).
validar_registro(cobertura_requerida(Depto, Turno, Min)) :-
    asegurar(texto_valido(Depto),                   nombre_invalido(Depto)),
    asegurar((atom(Turno), turno(Turno, _, _, _)),  turno_inexistente(Turno)),
    asegurar((integer(Min), Min >= 1),              cobertura_invalida(Min)).
validar_registro(preferencia(Empleado, Turno, Peso)) :-
    asegurar(texto_valido(Empleado),                id_invalido(Empleado)),
    asegurar((atom(Turno), turno(Turno, _, _, _)),  turno_inexistente(Turno)),
    asegurar((integer(Peso), Peso >= -5, Peso =< 5), peso_invalido(Peso)).
validar_registro(puntuacion(Empleado, Periodo, Valor)) :-
    asegurar(texto_valido(Empleado),                id_invalido(Empleado)),
    asegurar(periodo_valido(Periodo),               periodo_invalido(Periodo)),
    asegurar((number(Valor), Valor >= 0, Valor =< 100), valor_invalido(Valor)).
validar_registro(habilidad(Empleado, Habilidad, Nivel)) :-
    asegurar(texto_valido(Empleado),                id_invalido(Empleado)),
    asegurar(texto_valido(Habilidad),               habilidad_invalida(Habilidad)),
    asegurar(( integer(Nivel),
               nivel_habilidad_maximo(Maximo),
               Nivel >= 1,
               Nivel =< Maximo ),
             nivel_invalido(Nivel)).
validar_registro(asignacion_tarea(Tarea, Empleado)) :-
    asegurar(texto_valido(Tarea),                   id_invalido(Tarea)),
    asegurar(texto_valido(Empleado),                id_invalido(Empleado)).

%% clave_de(+Hecho, -Clave): clave natural de cada hecho persistente.
%% La mayoria usa solo el primer argumento; certificaciones, ausencias,
%% asignaciones, disponibilidad y requisitos usan clave compuesta.
clave_de(cargo(Nombre, _, _, _),              Nombre).
clave_de(depto(Nombre, _),                    Nombre).
clave_de(empleado(Id, _, _, _, _, _),         Id).
clave_de(tarea(Id, _, _, _, _, _),            Id).
clave_de(jefe_de(Empleado, _),                Empleado).
clave_de(certificacion(Empleado, Cert, _),    Empleado-Cert).
clave_de(ausencia(Empleado, _, Inicio, _),    Empleado-Inicio).
clave_de(asignacion(Empleado, Fecha, _),      Empleado-Fecha).
clave_de(disponibilidad(Empleado, Dia, Turno), Empleado-Dia-Turno).
clave_de(requiere_cert(Objetivo, Cert),       Objetivo-Cert).
clave_de(cobertura_requerida(Depto, Turno, _), Depto-Turno).
clave_de(preferencia(Empleado, Turno, _),     Empleado-Turno).
clave_de(puntuacion(Empleado, Periodo, _),    Empleado-Periodo).
clave_de(habilidad(Empleado, Habilidad, _),   Empleado-Habilidad).
clave_de(asignacion_tarea(Tarea, _),          Tarea).

%% claves_unicas(+Registros): la clave natural no puede repetirse.
claves_unicas(Registros) :-
    maplist(clave_de, Registros, Claves),
    (   select(Clave, Claves, Resto), memberchk(Clave, Resto)
    ->  error_rrhh(clave_duplicada(Clave))
    ;   true
    ).

%% validar_referencias(+Base)
%% Integridad referencial y, para jefe_de/2, también nivel e inexistencia de
%% ciclos. Los ciclos se comprueban antes que el nivel para dar un diagnóstico
%% más específico (un ciclo siempre acaba violando el nivel). Certificaciones,
%% ausencias, asignaciones, disponibilidad, preferencias y puntuaciones deben
%% referir empleados de la lista cargada; los requisitos sobre tarea(Id) deben
%% referir una tarea cargada y cada cobertura, un departamento cargado. Un mismo
%% empleado no puede tener ausencias solapadas. Todo se valida sobre las listas
%% candidatas, nunca sobre la base actual.
validar_referencias(Base) :-
    hechos_de(cargo/4, Base, Cargos),
    hechos_de(depto/2, Base, Deptos),
    hechos_de(empleado/6, Base, Empleados),
    hechos_de(tarea/6, Base, Tareas),
    hechos_de(jefe_de/2, Base, Jerarquia),
    hechos_de(certificacion/3, Base, Certificaciones),
    hechos_de(ausencia/4, Base, Ausencias),
    hechos_de(asignacion/3, Base, Asignaciones),
    hechos_de(disponibilidad/3, Base, Disponibilidades),
    hechos_de(requiere_cert/2, Base, Requisitos),
    hechos_de(cobertura_requerida/3, Base, Coberturas),
    hechos_de(preferencia/3, Base, Preferencias),
    hechos_de(puntuacion/3, Base, Puntuaciones),
    hechos_de(habilidad/3, Base, Habilidades),
    hechos_de(asignacion_tarea/2, Base, AsignacionesTarea),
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
    forall(member(asignacion(Empleado, _, _), Asignaciones),
           (   member(empleado(Empleado, _, _, _, _, _), Empleados)
           ->  true
           ;   error_rrhh(referencia_rota(asignacion(Empleado), empleado(Empleado)))
           )),
    forall(member(disponibilidad(Empleado, _, _), Disponibilidades),
           (   member(empleado(Empleado, _, _, _, _, _), Empleados)
           ->  true
           ;   error_rrhh(referencia_rota(disponibilidad(Empleado),
                                          empleado(Empleado)))
           )),
    forall(member(requiere_cert(tarea(Id), _), Requisitos),
           (   member(tarea(Id, _, _, _, _, _), Tareas)
           ->  true
           ;   error_rrhh(referencia_rota(requiere_cert(tarea(Id)), tarea(Id)))
           )),
    forall(member(cobertura_requerida(Depto, _, _), Coberturas),
           (   member(depto(Depto, _), Deptos)
           ->  true
           ;   error_rrhh(referencia_rota(cobertura_requerida(Depto),
                                          depto(Depto)))
           )),
    forall(member(preferencia(Empleado, _, _), Preferencias),
           (   member(empleado(Empleado, _, _, _, _, _), Empleados)
           ->  true
           ;   error_rrhh(referencia_rota(preferencia(Empleado),
                                          empleado(Empleado)))
           )),
    forall(member(puntuacion(Empleado, _, _), Puntuaciones),
           (   member(empleado(Empleado, _, _, _, _, _), Empleados)
           ->  true
           ;   error_rrhh(referencia_rota(puntuacion(Empleado),
                                          empleado(Empleado)))
           )),
    forall(member(habilidad(Empleado, _, _), Habilidades),
           (   member(empleado(Empleado, _, _, _, _, _), Empleados)
           ->  true
           ;   error_rrhh(referencia_rota(habilidad(Empleado),
                                          empleado(Empleado)))
           )),
    forall(member(asignacion_tarea(Tarea, Empleado), AsignacionesTarea),
           (   member(empleado(Empleado, _, _, _, _, _), Empleados)
           ->  true
           ;   error_rrhh(referencia_rota(asignacion_tarea(Tarea),
                                          empleado(Empleado)))
           )),
    forall(member(asignacion_tarea(Tarea, _), AsignacionesTarea),
           (   member(tarea(Tarea, _, _, _, _, _), Tareas)
           ->  true
           ;   error_rrhh(referencia_rota(asignacion_tarea(Tarea),
                                          tarea(Tarea)))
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

%% reemplazar_base(+Base): vacía todos los predicados persistentes y carga los
%% hechos de Base. Se ejecuta solo después de validar por completo el archivo.
reemplazar_base(Base) :-
    forall(member(Predicado-_, Base),
           (   Predicado = Nombre/Aridad,
               functor(Termino, Nombre, Aridad),
               retractall(Termino)
           )),
    forall(member(_-Hechos, Base),
           maplist(assertz, Hechos)).
