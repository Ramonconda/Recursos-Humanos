:- encoding(utf8).
%% certificaciones.pl
%% Base de conocimiento de certificaciones del personal (Fase 3, RF-03.1).
%%
%% Esquema:
%%   certificacion(EmpleadoId, NombreCert, FechaVencimiento)
%%   umbral_alerta_certificacion(Dias)
%%
%% Convenciones:
%%   - Clave natural: (EmpleadoId, NombreCert).
%%   - Las fechas se representan como date(Anio, Mes, Dia).
%%   - Una certificacion esta "por vencer" si faltan entre 0 y `Dias` dias
%%     para su vencimiento (ambos inclusive); "vencida" si la fecha de
%%     referencia es posterior al vencimiento.
%%   - El umbral es un hecho editable para poder ajustarlo sin tocar las
%%     reglas (ver reglas/certificaciones.pl).
%%
%% Datos de ejemplo: estados distintos tomando como referencia date(2026,12,1)
%% (vigente, por vencer y vencida). Las pruebas crean sus propios datos.

:- dynamic certificacion/3, umbral_alerta_certificacion/1.

%% Umbral de aviso por defecto: 30 dias (RF-03.1).
umbral_alerta_certificacion(30).

% ---------------------------------------------------------------
% Certificaciones: certificacion(EmpleadoId, NombreCert, Vencimiento)
% ---------------------------------------------------------------
certificacion(e01, 'Gestion de proyectos',     date(2027,  6, 30)).  % vigente
certificacion(e02, 'Manejo de montacargas',    date(2026, 12, 20)).  % por vencer
certificacion(e03, 'Trabajo en alturas',       date(2025, 11, 10)).  % vencida
certificacion(e05, 'Soldadura certificada',    date(2026, 12, 31)).  % por vencer
certificacion(e05, 'Electricidad industrial',  date(2027,  3, 15)).  % vigente
certificacion(e06, 'Soldadura certificada',    date(2028,  1, 31)).  % vigente
certificacion(e07, 'Manejo de montacargas',    date(2026, 12,  2)).  % por vencer
certificacion(e09, 'Primeros auxilios',        date(2027,  1, 15)).  % vigente
certificacion(e11, 'Vigilancia y seguridad',   date(2024, 12,  1)).  % vencida
certificacion(e12, 'Ofimatica avanzada',       date(2027,  5, 10)).  % vigente
