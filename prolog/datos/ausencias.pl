:- encoding(utf8).
%% ausencias.pl
%% Base de conocimiento de ausencias del personal (Fase 3, RF-03.3).
%%
%% Esquema:
%%   ausencia(EmpleadoId, Tipo, FechaInicio, FechaFin)
%%   tipo_ausencia(Tipo)
%%
%% Convenciones:
%%   - Clave natural: (EmpleadoId, FechaInicio).
%%   - Las fechas se representan como date(Anio, Mes, Dia) y los rangos son
%%     INCLUSIVOS en ambos extremos: una ausencia del 10 al 12 cubre los dias
%%     10, 11 y 12.
%%   - Un empleado no puede tener dos ausencias solapadas; si puede tener
%%     ausencias contiguas (p. ej. 10-12 y 13-15).
%%   - El catalogo tipo_ausencia/1 es estatico (no se persiste).
%%
%% Datos de ejemplo: tomando como referencia date(2026,12,1) hay ausencias
%% pasadas, en curso y futuras. Las pruebas crean sus propios datos.

:- dynamic ausencia/4.

% Catalogo (valores validos)
tipo_ausencia(vacaciones).
tipo_ausencia(incapacidad).
tipo_ausencia(permiso).

% ---------------------------------------------------------------
% Ausencias: ausencia(EmpleadoId, Tipo, FechaInicio, FechaFin)
% ---------------------------------------------------------------
ausencia(e07, vacaciones,   date(2026, 11, 28), date(2026, 12,  5)).  % en curso
ausencia(e09, incapacidad,  date(2026, 10,  1), date(2026, 10, 15)).  % pasada
ausencia(e05, permiso,      date(2026, 12, 10), date(2026, 12, 11)).  % futura
ausencia(e11, vacaciones,   date(2026, 12,  1), date(2026, 12, 15)).  % en curso
ausencia(e02, permiso,      date(2026,  9,  3), date(2026,  9,  3)).  % un dia
