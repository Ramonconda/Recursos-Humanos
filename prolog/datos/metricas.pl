:- encoding(utf8).
%% metricas.pl
%% Parametros configurables de metricas y nomina (Fase 8; RF-05.1, RF-05.2).
%%
%% Esquema:
%%   parametro_nomina(Nombre, Valor)
%%
%% Convenciones:
%%   - Los parametros son hechos dinamicos con validacion de nombre y valor.
%%   - NO se persisten (mismo criterio que parametro_desempeno/2 y
%%     parametro_asignacion/2): al reiniciar vuelven a estos valores.
%%       jornada_semanal    = 40    horas normales por semana (D6)
%%       factor_extra       = 1.5   multiplicador de las horas extra (D9)
%%       recargo_nocturno   = 0.25  recargo aditivo por hora nocturna (D8)
%%   - La jornada es global y no se deriva del maximo del cargo (D6): los
%%     auxiliares (max. 36) nunca generan extras y el gerente (max. 45) puede
%%     generar hasta 5.
%%
%% Las pruebas crean sus propios escenarios dentro de sandbox/1.

:- dynamic parametro_nomina/2.

% ---------------------------------------------------------------
% Valores por defecto (D9; no persistentes)
% ---------------------------------------------------------------
parametro_nomina(jornada_semanal,  40).
parametro_nomina(factor_extra,     1.5).
parametro_nomina(recargo_nocturno, 0.25).
