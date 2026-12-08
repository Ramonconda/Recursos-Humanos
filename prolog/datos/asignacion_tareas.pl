:- encoding(utf8).
%% asignacion_tareas.pl
%% Base de conocimiento de habilidades, asignaciones de tarea y parametros de
%% la asignacion inteligente (Fase 7; RF-03.1 y RF-04.4).
%%
%% Esquema:
%%   habilidad(EmpleadoId, Habilidad, Nivel)
%%   asignacion_tarea(TareaId, EmpleadoId)
%%   parametro_asignacion(Nombre, Valor)
%%   nivel_habilidad_maximo(NivelMaximo)              % catalogo estatico
%%
%% Convenciones:
%%   - habilidad/3: clave natural (EmpleadoId, Habilidad); Nivel entero en
%%     1..nivel_habilidad_maximo (hoy 5). La habilidad es un atomo no vacio con
%%     el mismo formato que HabilidadReq de tarea/6.
%%   - asignacion_tarea/2: clave natural TareaId (una tarea tiene un unico
%%     responsable). Las tareas completadas conservan su asignacion como
%%     historial; no suman carga.
%%   - parametro_asignacion/2: parametros configurables de la Fase 7. NO se
%%     persisten (mismo criterio que parametro_desempeno/2): al reiniciar
%%     vuelven a estos valores por defecto.
%%       peso_habilidad    = 50   peso del nivel de la habilidad requerida
%%       peso_carga        = 30   peso de la capacidad restante
%%       peso_desempeno    = 20   peso del promedio de desempeno
%%       desempeno_neutro  = 50   desempeno usado si no hay datos (D7)
%%   - nivel_habilidad_maximo/1 es estatico y no configurable: la persistencia
%%     valida el nivel y un maximo configurable podria dejar estados que ya no
%%     vuelven a cargarse.
%%
%% Datos de ejemplo (seed): las habilidades y asignaciones estan pensadas para
%% producir los rankings documentados en PLAN_FASE7.md con Fecha =
%% date(2026,12,1). Carga actual resultante: e05 = 6 h (t02 en progreso),
%% e06 = 5 h (t04 pendiente asignada); t07 esta completada y no suma.
%% Las pruebas crean sus propios datos dentro de sandbox/1.

:- dynamic habilidad/3, asignacion_tarea/2, parametro_asignacion/2.

% ---------------------------------------------------------------
% Catalogo estatico (D10)
% ---------------------------------------------------------------
nivel_habilidad_maximo(5).

% ---------------------------------------------------------------
% Parametros por defecto (D6; no persistentes)
% ---------------------------------------------------------------
parametro_asignacion(peso_habilidad,   50).
parametro_asignacion(peso_carga,       30).
parametro_asignacion(peso_desempeno,   20).
parametro_asignacion(desempeno_neutro, 50).

% ---------------------------------------------------------------
% Habilidades: habilidad(EmpleadoId, Habilidad, Nivel)
% ---------------------------------------------------------------
habilidad(e03, mantenimiento_preventivo, 5).
habilidad(e05, mantenimiento_preventivo, 4).
habilidad(e06, mantenimiento_preventivo, 3).
habilidad(e10, mantenimiento_preventivo, 2).

habilidad(e05, soldadura, 5).
habilidad(e06, soldadura, 3).
habilidad(e08, soldadura, 2).

habilidad(e03, electronica, 4).
habilidad(e05, electronica, 3).
habilidad(e06, electronica, 4).

habilidad(e02, control_calidad, 4).
habilidad(e09, control_calidad, 3).
habilidad(e12, control_calidad, 3).
habilidad(e01, control_calidad, 2).

habilidad(e08, empaquetado, 5).
habilidad(e09, empaquetado, 4).
habilidad(e10, empaquetado, 4).
habilidad(e07, empaquetado, 3).
habilidad(e12, empaquetado, 2).

habilidad(e04, vigilancia, 5).
habilidad(e11, vigilancia, 4).

habilidad(e02, gestion_inventario, 3).
habilidad(e12, gestion_inventario, 4).

habilidad(e01, ofimatica, 5).
habilidad(e12, ofimatica, 4).
habilidad(e02, ofimatica, 3).
habilidad(e04, ofimatica, 3).
habilidad(e11, ofimatica, 4).

% ---------------------------------------------------------------
% Asignaciones de tarea: asignacion_tarea(TareaId, EmpleadoId)
% ---------------------------------------------------------------
asignacion_tarea(t02, e05).   % en progreso: suma carga (6 h)
asignacion_tarea(t04, e06).   % pendiente ya asignada: suma carga (5 h)
asignacion_tarea(t07, e08).   % completada: historial, no suma carga
