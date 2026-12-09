:- encoding(utf8).
%% main.pl
%% Punto de entrada del sistema de RRHH. Carga los módulos de datos y reglas.
%%
%% Desde Prolog:  swipl prolog/main.pl
%% Desde Python:  janus.consult("prolog/main.pl")

:- ensure_loaded('datos/empleados').
:- ensure_loaded('datos/tareas').
:- ensure_loaded('datos/jerarquia').
:- ensure_loaded('datos/certificaciones').
:- ensure_loaded('datos/ausencias').
:- ensure_loaded('datos/turnos').
:- ensure_loaded('datos/desempeno').
:- ensure_loaded('datos/asignacion_tareas').
:- ensure_loaded('datos/metricas').
:- ensure_loaded('reglas/gestion').
:- ensure_loaded('reglas/jerarquia').
:- ensure_loaded('reglas/fechas').
:- ensure_loaded('reglas/certificaciones').
:- ensure_loaded('reglas/ausencias').
:- ensure_loaded('reglas/turnos').
:- ensure_loaded('reglas/restricciones').
:- ensure_loaded('reglas/planificador').
:- ensure_loaded('reglas/planificador_clp').
:- ensure_loaded('reglas/desempeno').
:- ensure_loaded('reglas/asignacion_tareas').
:- ensure_loaded('reglas/metricas').
:- ensure_loaded('persistencia').
:- ensure_loaded('api').
