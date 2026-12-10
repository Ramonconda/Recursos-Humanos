:- encoding(utf8).
%% test_persistencia.pl
%% Pruebas de guardado y carga (Fases 1.4, 1.5 y 4).
%% Usan directorios temporales y el sandbox de util.pl, así que no tocan
%% data/estado.pl ni dejan la base modificada.
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/test_persistencia.pl

:- use_module(library(plunit)).
:- use_module(library(filesex)).
:- ensure_loaded('../prolog/main').
:- ensure_loaded(util).

% ---- Ayudas ---------------------------------------------------

con_dir_temporal(Meta) :-
    tmp_file(rrhh_test, Dir),
    make_directory_path(Dir),
    setup_call_cleanup(true, once(call(Meta, Dir)), borrar_dir(Dir)).

borrar_dir(Dir) :-
    (   exists_directory(Dir) -> delete_directory_and_contents(Dir) ; true ).

ruta_en(Dir, Nombre, Ruta) :- directory_file_path(Dir, Nombre, Ruta).

base_actual(base(Cs, Ds, Es, Ts, Js, Certs, Auses, Asigs, Disp, Reqs,
                 Covs, Prefs, Puns, Habilidades, AsigsTarea)) :-
    findall(cargo(A, B, C, D),          cargo(A, B, C, D),          Cs),
    findall(depto(A, B),                depto(A, B),                Ds),
    findall(empleado(A, B, C, D, E, F), empleado(A, B, C, D, E, F), Es),
    findall(tarea(A, B, C, D, E, F),    tarea(A, B, C, D, E, F),    Ts),
    findall(jefe_de(A, B),              jefe_de(A, B),              Js),
    findall(certificacion(A, B, C),     certificacion(A, B, C),     Certs),
    findall(ausencia(A, B, C, D),       ausencia(A, B, C, D),       Auses),
    findall(asignacion(A, B, C),        asignacion(A, B, C),        Asigs),
    findall(disponibilidad(A, B, C),    disponibilidad(A, B, C),    Disp),
    findall(requiere_cert(A, B),        requiere_cert(A, B),        Reqs),
    findall(cobertura_requerida(A, B, C), cobertura_requerida(A, B, C), Covs),
    findall(preferencia(A, B, C),       preferencia(A, B, C),       Prefs),
    findall(puntuacion(A, B, C),        puntuacion(A, B, C),        Puns),
    findall(habilidad(A, B, C),         habilidad(A, B, C),         Habilidades),
    findall(asignacion_tarea(A, B),     asignacion_tarea(A, B),     AsigsTarea).

vaciar_base :-
    retractall(cargo(_, _, _, _)), retractall(depto(_, _)),
    retractall(empleado(_, _, _, _, _, _)), retractall(tarea(_, _, _, _, _, _)),
    retractall(jefe_de(_, _)),
    retractall(certificacion(_, _, _)), retractall(ausencia(_, _, _, _)),
    retractall(asignacion(_, _, _)), retractall(disponibilidad(_, _, _)),
    retractall(requiere_cert(_, _)),
    retractall(cobertura_requerida(_, _, _)),
    retractall(preferencia(_, _, _)),
    retractall(puntuacion(_, _, _)),
    retractall(habilidad(_, _, _)),
    retractall(asignacion_tarea(_, _)).

escribir_texto(Ruta, Texto) :-
    setup_call_cleanup(open(Ruta, write, S, [encoding(utf8)]), write(S, Texto), close(S)).

anexar_texto(Ruta, Texto) :-
    setup_call_cleanup(open(Ruta, append, S, [encoding(utf8)]), write(S, Texto), close(S)).

%% guardar_sin_jefe(+Origen, +Destino): copia un estado eliminando jefe_de/2,
%% simulando un archivo guardado en la Fase 1.
guardar_sin_jefe(Origen, Destino) :-
    leer_terminos(Origen, Terminos),
    sin_jefes(Terminos, SinJefes),
    escribir_terminos(Destino, SinJefes).

sin_jefes([], []).
sin_jefes([T|Ts], R) :-
    (   T = jefe_de(_, _)
    ->  R = R1
    ;   R = [T|R1]
    ),
    sin_jefes(Ts, R1).

%% guardar_sin_fase3(+Origen, +Destino): copia un estado eliminando
%% certificacion/3 y ausencia/4, simulando un archivo guardado en la Fase 2.
guardar_sin_fase3(Origen, Destino) :-
    leer_terminos(Origen, Terminos),
    sin_fase3(Terminos, SinFase3),
    escribir_terminos(Destino, SinFase3).

sin_fase3([], []).
sin_fase3([T|Ts], R) :-
    (   ( T = certificacion(_, _, _) ; T = ausencia(_, _, _, _) )
    ->  R = R1
    ;   R = [T|R1]
    ),
    sin_fase3(Ts, R1).

%% guardar_sin_fase4(+Origen, +Destino): copia un estado eliminando
%% asignacion/3, disponibilidad/3 y requiere_cert/2, simulando un archivo
%% guardado en la Fase 3.
guardar_sin_fase4(Origen, Destino) :-
    leer_terminos(Origen, Terminos),
    sin_fase4(Terminos, SinFase4),
    escribir_terminos(Destino, SinFase4).

sin_fase4([], []).
sin_fase4([T|Ts], R) :-
    (   ( T = asignacion(_, _, _)
        ; T = disponibilidad(_, _, _)
        ; T = requiere_cert(_, _) )
    ->  R = R1
    ;   R = [T|R1]
    ),
    sin_fase4(Ts, R1).

%% guardar_sin_fase5(+Origen, +Destino): copia un estado eliminando
%% cobertura_requerida/3 y preferencia/3, simulando un archivo de la Fase 4.
guardar_sin_fase5(Origen, Destino) :-
    leer_terminos(Origen, Terminos),
    sin_fase5(Terminos, SinFase5),
    escribir_terminos(Destino, SinFase5).

sin_fase5([], []).
sin_fase5([T|Ts], R) :-
    (   ( T = cobertura_requerida(_, _, _)
        ; T = preferencia(_, _, _) )
    ->  R = R1
    ;   R = [T|R1]
    ),
    sin_fase5(Ts, R1).

%% guardar_sin_fase6(+Origen, +Destino): copia un estado eliminando
%% puntuacion/3, simulando un archivo guardado en la Fase 5.
guardar_sin_fase6(Origen, Destino) :-
    leer_terminos(Origen, Terminos),
    sin_fase6(Terminos, SinFase6),
    escribir_terminos(Destino, SinFase6).

sin_fase6([], []).
sin_fase6([T|Ts], R) :-
    (   T = puntuacion(_, _, _)
    ->  R = R1
    ;   R = [T|R1]
    ),
    sin_fase6(Ts, R1).

%% guardar_sin_fase7(+Origen, +Destino): copia un estado eliminando
%% habilidad/3 y asignacion_tarea/2, simulando un archivo de la Fase 6.
guardar_sin_fase7(Origen, Destino) :-
    leer_terminos(Origen, Terminos),
    sin_fase7(Terminos, SinFase7),
    escribir_terminos(Destino, SinFase7).

sin_fase7([], []).
sin_fase7([T|Ts], R) :-
    (   ( T = habilidad(_, _, _)
        ; T = asignacion_tarea(_, _) )
    ->  R = R1
    ;   R = [T|R1]
    ),
    sin_fase7(Ts, R1).

escribir_terminos(Ruta, Terminos) :-
    setup_call_cleanup(open(Ruta, write, S, [encoding(utf8)]),
                       forall(member(T, Terminos), portray_clause(S, T)),
                       close(S)).

%% rechaza_sin_cambios(+Ruta, +Esperado): cargar_base/1 lanza un error que unifica con
%% Esperado y la base queda idéntica a como estaba.
rechaza_sin_cambios(Ruta, Esperado) :-
    base_actual(Antes),
    catch(cargar_base(Ruta), Error, true),
    nonvar(Error),
    subsumes_term(Esperado, Error),
    base_actual(Despues),
    Antes == Despues.

% ---- Metas de prueba (reciben el directorio temporal) ----------

t_roundtrip(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), base_actual(Antes),
              guardar_base(R), vaciar_base, \+ empleado(_, _, _, _, _, _),
              cargar_base(R), base_actual(Despues), Antes == Despues )).

t_cambios_persisten(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R),
              agregar_empleado(e99, 'Nuevo', operario, operaciones, 10.0, date(2025, 1, 31)),
              modificar_tarea(t01, estado, en_progreso),
              guardar_base(R), vaciar_base, cargar_base(R),
              empleado(e99, 'Nuevo', operario, operaciones, 10.0, date(2025, 1, 31)),
              tarea(t01, _, _, _, _, en_progreso) )).

t_cambios_no_guardados_se_descartan(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              agregar_empleado(e99, 'Nuevo', operario, operaciones, 10.0, date(2025, 1, 31)),
              cargar_base(R), \+ empleado(e99, _, _, _, _, _) )).

t_caracteres_especiales(Dir) :-
    Nombre = 'José Núñez O\'Brien "el grande"',
    sandbox(( ruta_en(Dir, 'estado.pl', R),
              agregar_empleado(e98, Nombre, operario, operaciones, 10.0, date(2025, 1, 31)),
              guardar_base(R), vaciar_base, cargar_base(R),
              empleado(e98, Nombre, _, _, _, _) )).

t_crea_directorios(Dir) :-
    sandbox(( directory_file_path(Dir, 'a/b', Sub), ruta_en(Sub, 'estado.pl', R),
              guardar_base(R), exists_file(R) )).

t_sin_temporal(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              atom_concat(R, '.tmp', Tmp), \+ exists_file(Tmp) )).

%% En Windows, Path.resolve() de Python entrega la ruta con barras invertidas.
%% guardar_base/1 debe crear igualmente los directorios que falten.
t_ruta_con_barras_invertidas(Dir) :-
    (   current_prolog_flag(windows, true)
    ->  atomic_list_concat(Particiones, '/', Dir),
        atomic_list_concat(Particiones, '\\', DirWin),
        atomic_list_concat([DirWin, 'sub', 'anidado', 'estado.pl'], '\\', R),
        sandbox(( guardar_base(R),
                  exists_file(R),
                  directory_file_path(Dir, 'sub/anidado', Sub),
                  exists_directory(Sub) ))
    ;   true
    ).

t_archivo_inexistente(Dir) :-
    ruta_en(Dir, 'no_existe.pl', R),
    cargar_base(R).

t_sintaxis_invalida(Dir) :-
    sandbox(( ruta_en(Dir, 'malo.pl', R), escribir_texto(R, "empleado(e1, 'sin cerrar.\n"),
              rechaza_sin_cambios(R, rrhh_error(archivo_ilegible(_, _))) )).

t_termino_desconocido(Dir) :-
    sandbox(( ruta_en(Dir, 'malo.pl', R), escribir_texto(R, "foo(1).\n"),
              rechaza_sin_cambios(R, rrhh_error(estado_corrupto(foo(1)))) )).

t_directiva_no_se_ejecuta(Dir) :-
    sandbox(( ruta_en(Dir, 'malo.pl', R), escribir_texto(R, ":- assertz(intruso(1)).\n"),
              rechaza_sin_cambios(R, rrhh_error(estado_corrupto(_))),
              \+ catch(intruso(_), _, fail) )).

t_hecho_con_variables(Dir) :-
    sandbox(( ruta_en(Dir, 'malo.pl', R), escribir_texto(R, "cargo(_, 40, 12, 1).\n"),
              rechaza_sin_cambios(R, rrhh_error(estado_corrupto(_))) )).

t_referencia_rota(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "empleado(e98, 'Zed', piloto, operaciones, 10.0, date(2025,1,1)).\n"),
              rechaza_sin_cambios(R, rrhh_error(referencia_rota(_, _))) )).

t_clave_duplicada(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "empleado(e01, 'Otro', operario, operaciones, 10.0, date(2025,1,1)).\n"),
              rechaza_sin_cambios(R, rrhh_error(clave_duplicada(e01))) )).

t_campo_invalido(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "empleado(e98, 'Z', operario, operaciones, -5, date(2025,1,1)).\n"),
              rechaza_sin_cambios(R, rrhh_error(salario_invalido(-5))) )).

t_iniciar_sin_archivo(Dir) :-
    sandbox(( ruta_en(Dir, 'no_hay.pl', R), establecer_ruta_estado(R),
              base_actual(Antes), iniciar_base, base_actual(Despues),
              Antes == Despues )),
    restablecer_ruta_estado.

t_iniciar_con_archivo(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), establecer_ruta_estado(R),
              agregar_empleado(e99, 'Nuevo', operario, operaciones, 10.0, date(2025, 1, 31)),
              guardar_base, vaciar_base, iniciar_base,
              empleado(e99, _, _, _, _, _) )),
    restablecer_ruta_estado.

%% La jerarquía se conserva tras guardar y cargar.
t_jerarquia_persiste(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R),
              asignar_jefe(e07, e03),
              guardar_base(R), vaciar_base, cargar_base(R),
              jefe_de(e07, e03),
              \+ jefe_de(e07, e02) )).

%% Un archivo de la Fase 1 (sin jefe_de/2) carga sin error y deja la
%% jerarquía vacía.
t_fase1_sin_jefe(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), ruta_en(Dir, 'fase1.pl', R1),
              guardar_base(R), guardar_sin_jefe(R, R1),
              vaciar_base, cargar_base(R1),
              \+ jefe_de(_, _),
              empleado(e01, _, _, _, _, _) )).

%% Un archivo con un ciclo se rechaza sin tocar la base.
t_archivo_con_ciclo(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), ruta_en(Dir, 'ciclo.pl', R1),
              guardar_base(R),
              copy_file(R, R1),
              anexar_texto(R1, "jefe_de(e01, e07).\n"),
              rechaza_sin_cambios(R1, rrhh_error(ciclo_jerarquia(_))) )).

%% Un archivo con el invariante de nivel roto se rechaza sin tocar la base.
t_archivo_nivel_invalido(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), ruta_en(Dir, 'nivel.pl', R1),
              guardar_base(R), guardar_sin_jefe(R, R1),
              anexar_texto(R1, "jefe_de(e06, e05).\n"),
              rechaza_sin_cambios(R1, rrhh_error(nivel_incompatible(_, _))) )).

%% Las certificaciones y ausencias se conservan tras guardar y cargar.
t_fase3_persiste(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R),
              agregar_certificacion(e12, 'Certificado prueba', date(2027, 1, 1)),
              agregar_ausencia(e12, permiso, date(2026, 12, 20), date(2026, 12, 21)),
              guardar_base(R), vaciar_base, cargar_base(R),
              certificacion(e12, 'Certificado prueba', date(2027, 1, 1)),
              ausencia(e12, permiso, date(2026, 12, 20), date(2026, 12, 21)) )).

%% Un archivo de la Fase 2 (sin certificaciones ni ausencias) carga sin error y
%% deja esos hechos vacios.
t_fase2_sin_fase3(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), ruta_en(Dir, 'fase2.pl', R1),
              guardar_base(R), guardar_sin_fase3(R, R1),
              vaciar_base, cargar_base(R1),
              \+ certificacion(_, _, _),
              \+ ausencia(_, _, _, _),
              empleado(e01, _, _, _, _, _) )).

%% Asignaciones, disponibilidad y requisitos se conservan tras guardar y cargar.
t_fase4_persiste(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R),
              agregar_certificacion(e12, 'Certificado prueba', date(2027, 1, 1)),
              agregar_requisito_cert(turno(manana), 'Certificado prueba'),
              agregar_disponibilidad(e12, lunes, manana),
              agregar_asignacion(e12, date(2026, 12, 7), manana),
              guardar_base(R), vaciar_base, cargar_base(R),
              certificacion(e12, 'Certificado prueba', date(2027, 1, 1)),
              requiere_cert(turno(manana), 'Certificado prueba'),
              disponibilidad(e12, lunes, manana),
              asignacion(e12, date(2026, 12, 7), manana) )).

%% Un archivo de la Fase 3 (sin las tablas de la Fase 4) carga sin error y deja
%% esos hechos vacios.
t_fase3_sin_fase4(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), ruta_en(Dir, 'fase3.pl', R1),
              guardar_base(R), guardar_sin_fase4(R, R1),
              vaciar_base, cargar_base(R1),
              \+ asignacion(_, _, _),
              \+ disponibilidad(_, _, _),
              \+ requiere_cert(_, _),
              empleado(e01, _, _, _, _, _) )).

%% Cobertura y preferencias se conservan tras guardar y cargar.
t_fase5_persiste(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R),
              establecer_cobertura(operaciones, tarde, 2),
              establecer_preferencia(e12, manana, -3),
              guardar_base(R), vaciar_base, cargar_base(R),
              cobertura_requerida(operaciones, tarde, 2),
              preferencia(e12, manana, -3) )).

%% Un archivo de la Fase 4 (sin cobertura ni preferencias) carga sin error y
%% deja esos hechos vacios.
t_fase4_sin_fase5(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), ruta_en(Dir, 'fase4.pl', R1),
              guardar_base(R), guardar_sin_fase5(R, R1),
              vaciar_base, cargar_base(R1),
              \+ cobertura_requerida(_, _, _),
              \+ preferencia(_, _, _),
              empleado(e01, _, _, _, _, _) )).

%% Regresion (Fase 7, punto 0): una tarea eliminada no deja requisitos de
%% certificacion huerfanos; guardar y recargar sigue siendo posible.
t_eliminar_tarea_con_requisito_recarga(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R),
              agregar_requisito_cert(tarea(t01), 'Certificado X'),
              eliminar_tarea(t01),
              guardar_base(R), vaciar_base, cargar_base(R),
              \+ tarea(t01, _, _, _, _, _),
              \+ requiere_cert(tarea(t01), _) )).

t_cobertura_referencia_rota(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "cobertura_requerida(inexistente, manana, 1).\n"),
              rechaza_sin_cambios(R, rrhh_error(referencia_rota(_, _))) )).

t_preferencia_referencia_rota(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "preferencia(e98, manana, 1).\n"),
              rechaza_sin_cambios(R, rrhh_error(referencia_rota(_, _))) )).

t_cobertura_clave_duplicada(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "cobertura_requerida(operaciones, manana, 2).\n"),
              rechaza_sin_cambios(R,
                  rrhh_error(clave_duplicada(operaciones-manana))) )).

t_preferencia_clave_duplicada(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "preferencia(e10, manana, 1).\n"),
              rechaza_sin_cambios(R,
                  rrhh_error(clave_duplicada(e10-manana))) )).

t_cobertura_min_invalido(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "cobertura_requerida(mantenimiento, noche, 0).\n"),
              rechaza_sin_cambios(R, rrhh_error(cobertura_invalida(0))) )).

t_preferencia_peso_invalido(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "preferencia(e12, tarde, 9).\n"),
              rechaza_sin_cambios(R, rrhh_error(peso_invalido(9))) )).

%% Las puntuaciones de desempeno se conservan tras guardar y cargar.
t_fase6_persiste(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R),
              registrar_puntuacion(e12, periodo(2026, 12), 95),
              modificar_puntuacion(e12, periodo(2026, 11), 93),
              guardar_base(R), vaciar_base, cargar_base(R),
              puntuacion(e12, periodo(2026, 12), 95),
              puntuacion(e12, periodo(2026, 11), 93) )).

%% Un archivo de la Fase 5 (sin puntuaciones) carga sin error y deja la tabla
%% vacia.
t_fase5_sin_fase6(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), ruta_en(Dir, 'fase5.pl', R1),
              guardar_base(R), guardar_sin_fase6(R, R1),
              vaciar_base, cargar_base(R1),
              \+ puntuacion(_, _, _),
              empleado(e01, _, _, _, _, _) )).

%% Habilidades y asignaciones de tarea se conservan tras guardar y cargar.
t_fase7_persiste(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R),
              establecer_habilidad(e12, soldadura, 1),
              asignar_tarea(t01, e03, date(2026, 12, 1)),
              guardar_base(R), vaciar_base, cargar_base(R),
              habilidad(e12, soldadura, 1),
              asignacion_tarea(t01, e03) )).

%% Un archivo de la Fase 6 (sin habilidades ni asignaciones de tarea) carga sin
%% error y deja esas tablas vacias.
t_fase6_sin_fase7(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), ruta_en(Dir, 'fase6.pl', R1),
              guardar_base(R), guardar_sin_fase7(R, R1),
              vaciar_base, cargar_base(R1),
              \+ habilidad(_, _, _),
              \+ asignacion_tarea(_, _),
              empleado(e01, _, _, _, _, _) )).

%% Los parametros de asignacion no forman parte del estado guardado (D6).
t_parametros_asignacion_no_se_persisten(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R),
              establecer_parametro_asignacion(peso_habilidad, 70),
              guardar_base(R),
              leer_terminos(R, Terminos),
              \+ memberchk(parametro_asignacion(_, _), Terminos) )).

t_habilidad_referencia_rota(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "habilidad(e98, soldadura, 3).\n"),
              rechaza_sin_cambios(R, rrhh_error(referencia_rota(_, _))) )).

t_asignacion_tarea_empleado_roto(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "asignacion_tarea(t01, e98).\n"),
              rechaza_sin_cambios(R, rrhh_error(referencia_rota(_, _))) )).

t_asignacion_tarea_tarea_rota(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "asignacion_tarea(t99, e01).\n"),
              rechaza_sin_cambios(R, rrhh_error(referencia_rota(_, _))) )).

t_habilidad_clave_duplicada(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "habilidad(e03, mantenimiento_preventivo, 4).\n"),
              rechaza_sin_cambios(R,
                  rrhh_error(clave_duplicada(e03-mantenimiento_preventivo))) )).

t_asignacion_tarea_clave_duplicada(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "asignacion_tarea(t02, e03).\n"),
              rechaza_sin_cambios(R, rrhh_error(clave_duplicada(t02))) )).

t_habilidad_nivel_invalido(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "habilidad(e01, soldadura, 6).\n"),
              rechaza_sin_cambios(R, rrhh_error(nivel_invalido(6))) )).

t_puntuacion_referencia_rota(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "puntuacion(e98, periodo(2026,1), 80).\n"),
              rechaza_sin_cambios(R, rrhh_error(referencia_rota(_, _))) )).

t_puntuacion_clave_duplicada(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "puntuacion(e01, periodo(2026,7), 80).\n"),
              rechaza_sin_cambios(R,
                  rrhh_error(clave_duplicada(e01-periodo(2026, 7)))) )).

t_puntuacion_periodo_invalido(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "puntuacion(e01, periodo(2026,13), 80).\n"),
              rechaza_sin_cambios(R,
                  rrhh_error(periodo_invalido(periodo(2026, 13)))) )).

t_puntuacion_valor_invalido(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "puntuacion(e01, periodo(2026,1), 101).\n"),
              rechaza_sin_cambios(R, rrhh_error(valor_invalido(101))) )).

%% Los parametros de desempeno no forman parte del estado guardado (D12).
t_parametros_no_se_persisten(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R),
              establecer_parametro(ventana, 4),
              guardar_base(R),
              leer_terminos(R, Terminos),
              \+ memberchk(parametro_desempeno(_, _), Terminos) )).


t_fase4_no_reevalua_restricciones(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "asignacion(e12, date(2026,12,7), tarde).\n"),
              anexar_texto(R, "asignacion(e12, date(2026,12,8), manana).\n"),
              vaciar_base, cargar_base(R),
              asignacion(e12, date(2026, 12, 7), tarde),
              asignacion(e12, date(2026, 12, 8), manana) )).

t_asignacion_referencia_rota(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "asignacion(e98, date(2026,12,7), manana).\n"),
              rechaza_sin_cambios(R, rrhh_error(referencia_rota(_, _))) )).

t_disponibilidad_referencia_rota(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "disponibilidad(e98, lunes, manana).\n"),
              rechaza_sin_cambios(R, rrhh_error(referencia_rota(_, _))) )).

t_requisito_tarea_referencia_rota(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "requiere_cert(tarea(t99), 'Certificado X').\n"),
              rechaza_sin_cambios(R, rrhh_error(referencia_rota(_, _))) )).

t_asignacion_clave_duplicada(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R),
              agregar_asignacion(e12, date(2026, 12, 7), manana),
              guardar_base(R),
              anexar_texto(R, "asignacion(e12, date(2026,12,7), manana).\n"),
              rechaza_sin_cambios(R,
                  rrhh_error(clave_duplicada(e12-date(2026, 12, 7)))) )).

t_disponibilidad_clave_duplicada(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "disponibilidad(e07, lunes, manana).\n"),
              rechaza_sin_cambios(R,
                  rrhh_error(clave_duplicada(e07-lunes-manana))) )).

t_requisito_clave_duplicada(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R),
              agregar_requisito_cert(turno(manana), 'Certificado X'),
              guardar_base(R),
              anexar_texto(R,
                  "requiere_cert(turno(manana), 'Certificado X').\n"),
              rechaza_sin_cambios(R,
                  rrhh_error(clave_duplicada(turno(manana)-'Certificado X'))) )).

t_dia_invalido_persistencia(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "disponibilidad(e12, festivo, manana).\n"),
              rechaza_sin_cambios(R, rrhh_error(dia_invalido(festivo))) )).

t_turno_invalido_persistencia(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "asignacion(e12, date(2026,12,7), inexistente).\n"),
              rechaza_sin_cambios(R,
                  rrhh_error(turno_inexistente(inexistente))) )).

t_objetivo_invalido_persistencia(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "requiere_cert(foo(bar), 'Certificado X').\n"),
              rechaza_sin_cambios(R,
                  rrhh_error(objetivo_invalido(foo(bar)))) )).

t_cert_invalido_requisito(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "requiere_cert(turno(manana), '').\n"),
              rechaza_sin_cambios(R, rrhh_error(nombre_invalido(''))) )).

t_cert_referencia_rota(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "certificacion(e98, 'Fantasma', date(2027,1,1)).\n"),
              rechaza_sin_cambios(R, rrhh_error(referencia_rota(_, _))) )).

t_ausencia_referencia_rota(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "ausencia(e98, permiso, date(2027,1,1), date(2027,1,2)).\n"),
              rechaza_sin_cambios(R, rrhh_error(referencia_rota(_, _))) )).

t_cert_clave_duplicada(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "certificacion(e01, 'Gestion de proyectos', date(2030,1,1)).\n"),
              rechaza_sin_cambios(R, rrhh_error(clave_duplicada(e01-'Gestion de proyectos'))) )).

t_ausencia_clave_duplicada(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "ausencia(e07, vacaciones, date(2026,11,28), date(2026,12,5)).\n"),
              rechaza_sin_cambios(R, rrhh_error(clave_duplicada(e07-date(2026,11,28)))) )).

t_ausencia_solapada(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "ausencia(e07, permiso, date(2026,12,4), date(2026,12,7)).\n"),
              rechaza_sin_cambios(R, rrhh_error(ausencia_solapada(_, _, _))) )).

t_tipo_ausencia_invalido(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "ausencia(e12, licencia, date(2027,1,1), date(2027,1,2)).\n"),
              rechaza_sin_cambios(R, rrhh_error(tipo_ausencia_invalido(licencia))) )).

t_rango_ausencia_invalido(Dir) :-
    sandbox(( ruta_en(Dir, 'estado.pl', R), guardar_base(R),
              anexar_texto(R, "ausencia(e12, permiso, date(2027,1,5), date(2027,1,1)).\n"),
              rechaza_sin_cambios(R, rrhh_error(rango_invalido(_, _))) )).

% ===============================================================
:- begin_tests(persistencia).

test(roundtrip_conserva_todo)                     :- con_dir_temporal(t_roundtrip).
test(cambios_persisten)                           :- con_dir_temporal(t_cambios_persisten).
test(cambios_no_guardados_se_descartan)           :- con_dir_temporal(t_cambios_no_guardados_se_descartan).
test(caracteres_especiales)                       :- con_dir_temporal(t_caracteres_especiales).
test(crea_directorios_que_faltan)                 :- con_dir_temporal(t_crea_directorios).
test(no_deja_archivo_temporal)                    :- con_dir_temporal(t_sin_temporal).
test(crea_directorios_con_barras_invertidas)      :- con_dir_temporal(t_ruta_con_barras_invertidas).

test(ruta_por_defecto_es_data_estado) :-
    ruta_estado(R),
    file_base_name(R, 'estado.pl'),
    file_directory_name(R, D), file_base_name(D, data).

test(archivo_inexistente, [throws(rrhh_error(archivo_inexistente(_)))]) :-
    con_dir_temporal(t_archivo_inexistente).

test(iniciar_sin_archivo_no_cambia_nada)          :- con_dir_temporal(t_iniciar_sin_archivo).
test(iniciar_con_archivo_carga)                   :- con_dir_temporal(t_iniciar_con_archivo).
test(jerarquia_se_conserva)                       :- con_dir_temporal(t_jerarquia_persiste).
test(archivo_fase1_sin_jefe_carga)                :- con_dir_temporal(t_fase1_sin_jefe).
test(archivo_con_ciclo_se_rechaza)                :- con_dir_temporal(t_archivo_con_ciclo).
test(archivo_con_nivel_invalido_se_rechaza)       :- con_dir_temporal(t_archivo_nivel_invalido).
test(certificaciones_y_ausencias_persisten)       :- con_dir_temporal(t_fase3_persiste).
test(archivo_fase2_sin_fase3_carga)               :- con_dir_temporal(t_fase2_sin_fase3).
test(asignaciones_disponibilidad_y_requisitos_persisten) :-
    con_dir_temporal(t_fase4_persiste).
test(archivo_fase3_sin_fase4_carga)               :- con_dir_temporal(t_fase3_sin_fase4).
test(cobertura_y_preferencias_persisten)          :- con_dir_temporal(t_fase5_persiste).
test(archivo_fase4_sin_fase5_carga)               :- con_dir_temporal(t_fase4_sin_fase5).
test(puntuaciones_persisten)                      :- con_dir_temporal(t_fase6_persiste).
test(archivo_fase5_sin_fase6_carga)               :- con_dir_temporal(t_fase5_sin_fase6).
test(parametros_no_se_persisten)                  :- con_dir_temporal(t_parametros_no_se_persisten).
test(habilidades_y_asignaciones_persisten)        :- con_dir_temporal(t_fase7_persiste).
test(archivo_fase6_sin_fase7_carga)               :- con_dir_temporal(t_fase6_sin_fase7).
test(parametros_asignacion_no_se_persisten)       :- con_dir_temporal(t_parametros_asignacion_no_se_persisten).
test(eliminar_tarea_con_requisito_recarga)        :- con_dir_temporal(t_eliminar_tarea_con_requisito_recarga).
test(carga_no_reevalua_restricciones)             :- con_dir_temporal(t_fase4_no_reevalua_restricciones).

:- end_tests(persistencia).

% ===============================================================
:- begin_tests(carga_segura).

test(sintaxis_invalida_no_modifica)               :- con_dir_temporal(t_sintaxis_invalida).
test(termino_desconocido_no_modifica)             :- con_dir_temporal(t_termino_desconocido).
test(directivas_no_se_ejecutan)                   :- con_dir_temporal(t_directiva_no_se_ejecuta).
test(hecho_con_variables_se_rechaza)              :- con_dir_temporal(t_hecho_con_variables).
test(referencia_rota_se_rechaza)                  :- con_dir_temporal(t_referencia_rota).
test(clave_duplicada_se_rechaza)                  :- con_dir_temporal(t_clave_duplicada).
test(campo_invalido_se_rechaza)                   :- con_dir_temporal(t_campo_invalido).
test(cert_referencia_rota_se_rechaza)             :- con_dir_temporal(t_cert_referencia_rota).
test(ausencia_referencia_rota_se_rechaza)         :- con_dir_temporal(t_ausencia_referencia_rota).
test(cert_clave_duplicada_se_rechaza)             :- con_dir_temporal(t_cert_clave_duplicada).
test(ausencia_clave_duplicada_se_rechaza)         :- con_dir_temporal(t_ausencia_clave_duplicada).
test(ausencia_solapada_se_rechaza)                :- con_dir_temporal(t_ausencia_solapada).
test(tipo_ausencia_invalido_se_rechaza)           :- con_dir_temporal(t_tipo_ausencia_invalido).
test(rango_ausencia_invalido_se_rechaza)          :- con_dir_temporal(t_rango_ausencia_invalido).
test(asignacion_referencia_rota_se_rechaza)       :- con_dir_temporal(t_asignacion_referencia_rota).
test(disponibilidad_referencia_rota_se_rechaza)   :- con_dir_temporal(t_disponibilidad_referencia_rota).
test(requisito_tarea_referencia_rota_se_rechaza)  :- con_dir_temporal(t_requisito_tarea_referencia_rota).
test(asignacion_clave_duplicada_se_rechaza)       :- con_dir_temporal(t_asignacion_clave_duplicada).
test(disponibilidad_clave_duplicada_se_rechaza)   :- con_dir_temporal(t_disponibilidad_clave_duplicada).
test(requisito_clave_duplicada_se_rechaza)        :- con_dir_temporal(t_requisito_clave_duplicada).
test(dia_invalido_se_rechaza)                     :- con_dir_temporal(t_dia_invalido_persistencia).
test(turno_invalido_se_rechaza)                   :- con_dir_temporal(t_turno_invalido_persistencia).
test(objetivo_invalido_se_rechaza)                :- con_dir_temporal(t_objetivo_invalido_persistencia).
test(cert_invalido_requisito_se_rechaza)          :- con_dir_temporal(t_cert_invalido_requisito).
test(cobertura_referencia_rota_se_rechaza)        :- con_dir_temporal(t_cobertura_referencia_rota).
test(preferencia_referencia_rota_se_rechaza)      :- con_dir_temporal(t_preferencia_referencia_rota).
test(cobertura_clave_duplicada_se_rechaza)        :- con_dir_temporal(t_cobertura_clave_duplicada).
test(preferencia_clave_duplicada_se_rechaza)      :- con_dir_temporal(t_preferencia_clave_duplicada).
test(cobertura_min_invalido_se_rechaza)           :- con_dir_temporal(t_cobertura_min_invalido).
test(preferencia_peso_invalido_se_rechaza)        :- con_dir_temporal(t_preferencia_peso_invalido).
test(puntuacion_referencia_rota_se_rechaza)       :- con_dir_temporal(t_puntuacion_referencia_rota).
test(puntuacion_clave_duplicada_se_rechaza)       :- con_dir_temporal(t_puntuacion_clave_duplicada).
test(puntuacion_periodo_invalido_se_rechaza)      :- con_dir_temporal(t_puntuacion_periodo_invalido).
test(puntuacion_valor_invalido_se_rechaza)        :- con_dir_temporal(t_puntuacion_valor_invalido).
test(habilidad_referencia_rota_se_rechaza)        :- con_dir_temporal(t_habilidad_referencia_rota).
test(asignacion_tarea_empleado_roto_se_rechaza)   :- con_dir_temporal(t_asignacion_tarea_empleado_roto).
test(asignacion_tarea_tarea_rota_se_rechaza)      :- con_dir_temporal(t_asignacion_tarea_tarea_rota).
test(habilidad_clave_duplicada_se_rechaza)        :- con_dir_temporal(t_habilidad_clave_duplicada).
test(asignacion_tarea_clave_duplicada_se_rechaza) :- con_dir_temporal(t_asignacion_tarea_clave_duplicada).
test(habilidad_nivel_invalido_se_rechaza)         :- con_dir_temporal(t_habilidad_nivel_invalido).

:- end_tests(carga_segura).
