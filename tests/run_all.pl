:- encoding(utf8).
%% run_all.pl
%% Ejecuta todas las pruebas del proyecto.
%%
%% Ejecutar:  swipl -g run_tests -t halt tests/run_all.pl

:- ensure_loaded(test_datos).
:- ensure_loaded(test_gestion).
:- ensure_loaded(test_jerarquia).
:- ensure_loaded(test_fechas).
:- ensure_loaded(test_certificaciones).
:- ensure_loaded(test_ausencias).
:- ensure_loaded(test_turnos).
:- ensure_loaded(test_restricciones).
:- ensure_loaded(test_persistencia).
:- ensure_loaded(test_planificador).
:- ensure_loaded(test_planificador_clp).
:- ensure_loaded(test_desempeno).
:- ensure_loaded(test_asignacion_tareas).
:- ensure_loaded(test_metricas).
:- ensure_loaded(test_api).
:- ensure_loaded(test_cobertura).
:- ensure_loaded(test_aceptacion).
