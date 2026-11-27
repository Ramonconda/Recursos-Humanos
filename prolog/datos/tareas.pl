:- encoding(utf8).
%% tareas.pl
%% Base de conocimiento de tareas y catálogos asociados.
%%
%% Esquema:
%%   tarea(Id, Descripcion, HabilidadReq, Horas, Prioridad, Estado)
%%   prioridad_tarea(Prioridad, Peso)   % Peso: mayor = más urgente
%%   estado_tarea(Estado)
%%
%% Convenciones:
%%   - Ids de tarea: átomos (t01, t02, ...).
%%   - HabilidadReq: átomo que se enlazará con habilidad/3 en la Fase 3.
%%   - Horas: horas estimadas de trabajo (número).

:- dynamic tarea/6.

% Catálogos (valores válidos)
prioridad_tarea(alta,  3).
prioridad_tarea(media, 2).
prioridad_tarea(baja,  1).

estado_tarea(pendiente).
estado_tarea(en_progreso).
estado_tarea(completada).

% ---------------------------------------------------------------
% Tareas: tarea(Id, Descripcion, HabilidadReq, Horas, Prioridad, Estado)
% ---------------------------------------------------------------
tarea(t01, 'Inspeccion preventiva de maquinaria',  mantenimiento_preventivo, 4.0, alta,  pendiente).
tarea(t02, 'Reparacion de cinta transportadora',   soldadura,                6.0, alta,  en_progreso).
tarea(t03, 'Calibracion de sensores de linea',     electronica,              3.0, media, pendiente).
tarea(t04, 'Control de calidad de lote',           control_calidad,          5.0, media, pendiente).
tarea(t05, 'Empaquetado de pedidos urgentes',      empaquetado,              8.0, alta,  pendiente).
tarea(t06, 'Ronda de vigilancia nocturna',         vigilancia,               6.0, media, pendiente).
tarea(t07, 'Inventario de repuestos',              gestion_inventario,       4.0, baja,  completada).
tarea(t08, 'Informe mensual de produccion',        ofimatica,                3.0, baja,  pendiente).
