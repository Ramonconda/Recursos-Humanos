:- encoding(utf8).
%% desempeno.pl
%% Base de conocimiento de evaluacion de desempeno (Fase 6; RF-01.4, RF-04).
%%
%% Esquema:
%%   puntuacion(EmpleadoId, periodo(Anio, Mes), Valor)
%%   parametro_desempeno(Nombre, Valor)
%%
%% Convenciones:
%%   - Clave natural de puntuacion/3: (EmpleadoId, periodo(Anio, Mes)); un
%%     empleado tiene UNA puntuacion por periodo.
%%   - periodo(Anio, Mes): Anio entero >= 1900 y Mes entero en 1..12. El orden
%%     estandar de terminos ya es cronologico (periodo(2025,12) @<
%%     periodo(2026,1)), asi que no hacen falta conversiones.
%%   - Valor: numero en [0, 100], ambos extremos incluidos.
%%   - Las puntuaciones se consultan siempre ordenadas por periodo, sin
%%     importar el orden de alta.
%%   - La ventana de analisis son las ultimas N puntuaciones REGISTRADAS (no N
%%     meses naturales): los periodos sin dato se ignoran, no se rellenan.
%%
%% Parametros configurables (D6): son hechos dinamicos con estos valores por
%% defecto. NO se persisten (D12, mismo criterio que
%% umbral_alerta_certificacion/1): al reiniciar vuelven a estos valores.
%%   ventana            = 3     puntuaciones de la ventana
%%   periodos_minimos   = 2     datos minimos para evaluar
%%   umbral_alto        = 85    promedio >= alto_desempeno (inclusivo)
%%   umbral_riesgo      = 60    promedio <  en_riesgo (exclusivo)
%%   umbral_tendencia   = 2     puntos por periodo para sube/baja (inclusivo)
%%   antiguedad_ascenso = 12    meses completos para ser candidato a ascenso
%%
%% Datos de ejemplo: periodos de julio a noviembre de 2026, disenados para
%% cubrir todas las clases, tendencias y recomendaciones con los parametros
%% por defecto y Fecha = date(2026,12,1). Las pruebas crean sus propios datos.

:- dynamic puntuacion/3, parametro_desempeno/2.

% ---------------------------------------------------------------
% Parametros por defecto (D6; no persistentes, D12)
% ---------------------------------------------------------------
parametro_desempeno(ventana,            3).
parametro_desempeno(periodos_minimos,   2).
parametro_desempeno(umbral_alto,       85).
parametro_desempeno(umbral_riesgo,     60).
parametro_desempeno(umbral_tendencia,   2).
parametro_desempeno(antiguedad_ascenso, 12).

% ---------------------------------------------------------------
% Puntuaciones: puntuacion(EmpleadoId, periodo(Anio, Mes), Valor)
% ---------------------------------------------------------------
puntuacion(e01, periodo(2026,  7), 88).
puntuacion(e01, periodo(2026,  8), 91).
puntuacion(e01, periodo(2026,  9), 90).
puntuacion(e01, periodo(2026, 10), 92).
puntuacion(e01, periodo(2026, 11), 89).

puntuacion(e02, periodo(2026,  7), 70).
puntuacion(e02, periodo(2026,  8), 78).
puntuacion(e02, periodo(2026,  9), 84).
puntuacion(e02, periodo(2026, 10), 88).
puntuacion(e02, periodo(2026, 11), 92).

puntuacion(e03, periodo(2026,  7), 85).
puntuacion(e03, periodo(2026,  8), 80).
puntuacion(e03, periodo(2026,  9), 78).
puntuacion(e03, periodo(2026, 10), 72).
puntuacion(e03, periodo(2026, 11), 66).

puntuacion(e04, periodo(2026,  7), 75).
puntuacion(e04, periodo(2026,  8), 80).
puntuacion(e04, periodo(2026,  9), 85).
puntuacion(e04, periodo(2026, 10), 85).
puntuacion(e04, periodo(2026, 11), 85).

puntuacion(e05, periodo(2026,  7), 68).
puntuacion(e05, periodo(2026,  8), 73).
puntuacion(e05, periodo(2026,  9), 70).
puntuacion(e05, periodo(2026, 10), 72).
puntuacion(e05, periodo(2026, 11), 71).

puntuacion(e06, periodo(2026,  7), 75).
puntuacion(e06, periodo(2026,  8), 70).
puntuacion(e06, periodo(2026,  9), 62).
puntuacion(e06, periodo(2026, 10), 55).
puntuacion(e06, periodo(2026, 11), 48).

puntuacion(e07, periodo(2026,  7), 52).
puntuacion(e07, periodo(2026,  8), 48).
puntuacion(e07, periodo(2026,  9), 50).
puntuacion(e07, periodo(2026, 10), 56).
puntuacion(e07, periodo(2026, 11), 62).

puntuacion(e08, periodo(2026,  7), 50).
puntuacion(e08, periodo(2026,  8), 50).
puntuacion(e08, periodo(2026,  9), 92).
puntuacion(e08, periodo(2026, 10), 88).
puntuacion(e08, periodo(2026, 11), 84).

puntuacion(e09, periodo(2026,  7), 90).
puntuacion(e09, periodo(2026,  8), 40).
puntuacion(e09, periodo(2026,  9), 70).
puntuacion(e09, periodo(2026, 10), 72).
puntuacion(e09, periodo(2026, 11), 74).

puntuacion(e10, periodo(2026,  7), 60).
puntuacion(e10, periodo(2026,  8), 60).
puntuacion(e10, periodo(2026,  9), 60).
puntuacion(e10, periodo(2026, 10), 60).
puntuacion(e10, periodo(2026, 11), 60).

puntuacion(e11, periodo(2026, 11), 80).

puntuacion(e12, periodo(2026, 10), 88).
puntuacion(e12, periodo(2026, 11), 92).
