:- encoding(utf8).
%% main.pl
%% Punto de entrada del sistema de RRHH. Carga los módulos de datos y reglas.
%%
%% Desde Prolog:  swipl prolog/main.pl
%% Desde Python:  janus.consult("prolog/main.pl")

:- ensure_loaded('datos/empleados').
:- ensure_loaded('datos/tareas').
:- ensure_loaded('datos/jerarquia').
:- ensure_loaded('reglas/gestion').
:- ensure_loaded('reglas/jerarquia').
:- ensure_loaded('persistencia').
