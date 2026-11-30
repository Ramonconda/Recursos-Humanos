:- encoding(utf8).
%% test_persistencia.pl
%% Pruebas de guardado y carga (Fase 1.4 / 1.5).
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

base_actual(base(Cs, Ds, Es, Ts, Js)) :-
    findall(cargo(A, B, C, D),          cargo(A, B, C, D),          Cs),
    findall(depto(A, B),                depto(A, B),                Ds),
    findall(empleado(A, B, C, D, E, F), empleado(A, B, C, D, E, F), Es),
    findall(tarea(A, B, C, D, E, F),    tarea(A, B, C, D, E, F),    Ts),
    findall(jefe_de(A, B),              jefe_de(A, B),              Js).

vaciar_base :-
    retractall(cargo(_, _, _, _)), retractall(depto(_, _)),
    retractall(empleado(_, _, _, _, _, _)), retractall(tarea(_, _, _, _, _, _)),
    retractall(jefe_de(_, _)).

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

% ===============================================================
:- begin_tests(persistencia).

test(roundtrip_conserva_todo)                     :- con_dir_temporal(t_roundtrip).
test(cambios_persisten)                           :- con_dir_temporal(t_cambios_persisten).
test(cambios_no_guardados_se_descartan)           :- con_dir_temporal(t_cambios_no_guardados_se_descartan).
test(caracteres_especiales)                       :- con_dir_temporal(t_caracteres_especiales).
test(crea_directorios_que_faltan)                 :- con_dir_temporal(t_crea_directorios).
test(no_deja_archivo_temporal)                    :- con_dir_temporal(t_sin_temporal).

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

:- end_tests(carga_segura).
