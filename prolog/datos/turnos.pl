:- encoding(utf8).
%% turnos.pl
%% Catálogo de turnos y hechos de planificación (Fases 4 y 5).
%%
%% Cubre RF-02.1 (definición de turnos), RF-02.2 (cobertura mínima),
%% RF-02.5 (preferencias, ausencias y disponibilidad) y RF-03.2/RF-03.5
%% (certificaciones requeridas y disponibilidad declarada).
%%
%% Esquema:
%%   turno(Nombre, HoraInicio, HoraFin, Nocturno)      % catálogo estático
%%   asignacion(EmpleadoId, Fecha, Turno)              % dinámico; clave (Emp, Fecha)
%%   disponibilidad(EmpleadoId, DiaSemana, Turno)      % dinámico; clave (Emp, Dia, Turno)
%%   requiere_cert(Objetivo, NombreCert)               % dinámico; Objetivo = turno(T) | tarea(Id)
%%   cobertura_requerida(Depto, Turno, MinEmpleados)   % dinámico; clave (Depto, Turno)
%%   preferencia(EmpleadoId, Turno, Peso)              % dinámico; clave (Emp, Turno)
%%   dia_valido(DiaSemana)                             % catálogo estático
%%
%% Convenciones:
%%   - Horas en [0, 24); si HoraFin =< HoraInicio el turno cruza medianoche y
%%     termina al día siguiente. HoraInicio == HoraFin no es válido.
%%   - Nocturno = si | no.
%%   - Días en minúsculas y sin tildes: lunes ... domingo.
%%   - La semana va de lunes a domingo. Una asignación cuenta en la semana de su
%%     Fecha (el día en que empieza), aunque un turno nocturno acabe al día
%%     siguiente.
%%   - Disponibilidad abierta (D9): si un empleado no declara ninguna fila está
%%     disponible siempre; si declara alguna, solo en los pares declarados.
%%   - Cobertura (D3): MinEmpleados es un entero >= 1 y se exige en los siete
%%     días de la semana para el par (Depto, Turno). Solo cubren empleados cuyo
%%     departamento actual es Depto. No hay sobredotación.
%%   - Preferencia (D7): Peso entero en [-5, 5]; positivo = prefiere el turno,
%%     negativo = lo evita y sin hecho vale 0 (neutral).
%%   - Los catálogos turno/4 y dia_valido/1 son estáticos: no se persisten.
%%
%% Motivos de error propios (reglas/turnos.pl): turno_inexistente(T),
%% asignacion_inexistente(Emp, Fecha), asignacion_rechazada(Emp, Fecha, Turno, Motivos),
%% disponibilidad_duplicada(Emp, Dia, Turno), disponibilidad_inexistente(Emp, Dia, Turno),
%% dia_invalido(Dia), requisito_duplicado(Objetivo, Cert),
%% requisito_inexistente(Objetivo, Cert), objetivo_invalido(Objetivo),
%% cobertura_invalida(Min), cobertura_inexistente(Depto, Turno),
%% peso_invalido(Peso), preferencia_inexistente(Emp, Turno).
%%
%% Datos de ejemplo: asignaciones y requisitos vacíos (los genera/usa el
%% planificador); la disponibilidad ilustra la semántica abierta y la cobertura
%% y las preferencias forman un escenario factible para la semana del
%% 2026-12-21 (ver PLAN_FASE5). Las pruebas crean sus propios datos dentro de
%% sandbox/1.

:- dynamic asignacion/3, disponibilidad/3, requiere_cert/2,
            cobertura_requerida/3, preferencia/3.

% ---------------------------------------------------------------
% Catálogo estático de turnos
% ---------------------------------------------------------------
turno(manana,  6, 14, no).
turno(tarde,  14, 22, no).
turno(noche,  22,  6, si).

% ---------------------------------------------------------------
% Catálogo estático de días (D9)
% ---------------------------------------------------------------
dia_valido(lunes).
dia_valido(martes).
dia_valido(miercoles).
dia_valido(jueves).
dia_valido(viernes).
dia_valido(sabado).
dia_valido(domingo).

% ---------------------------------------------------------------
% Disponibilidad de ejemplo (semántica abierta):
%   e07 solo trabaja mañana/tarde los lunes y martes.
%   e11 solo trabaja noches de sábado y domingo.
% ---------------------------------------------------------------
disponibilidad(e07, lunes,   manana).
disponibilidad(e07, lunes,   tarde).
disponibilidad(e07, martes,  manana).
disponibilidad(e07, martes,  tarde).
disponibilidad(e11, sabado,  noche).
disponibilidad(e11, domingo, noche).

% ---------------------------------------------------------------
% Asignaciones: vacío (las genera el planificador de la Fase 5).
%
% Requisitos de certificación: no hay requisitos de TURNO en el seed. Un
% requisito global como requiere_cert(turno(manana), 'X') dejaría la Fase 5 sin
% candidatos con las pocas certificaciones del seed. Sí hay tres requisitos
% sobre TAREAS (Fase 7): el planificador de turnos no los evalúa, solo la
% asignación inteligente de tareas. Las pruebas crean los suyos en sandbox/1.
% ---------------------------------------------------------------
requiere_cert(tarea(t02), 'Soldadura certificada').
requiere_cert(tarea(t03), 'Electricidad industrial').
requiere_cert(tarea(t06), 'Vigilancia y seguridad').

% ---------------------------------------------------------------
% Cobertura mínima de ejemplo (D3).
% Escenario factible para la semana que empieza el 2026-12-21:
%   seguridad noche: e04 de lunes a viernes y e11 sábado/domingo.
%   administración mañana: e01 de lunes a viernes y e12 sábado/domingo.
%   mantenimiento mañana: e05 de lunes a viernes y e06 sábado/domingo.
%   operaciones: mañana e07 (lun/mar) + e10 (mié/dom);
%                tarde e09 (lun/vie) + e02 (sáb/dom);
%                noche e02 (lun/mar) + e08 (mié/dom).
% ---------------------------------------------------------------
cobertura_requerida(administracion, manana, 1).
cobertura_requerida(operaciones,    manana, 1).
cobertura_requerida(operaciones,    tarde,  1).
cobertura_requerida(operaciones,    noche,  1).
cobertura_requerida(mantenimiento,  manana, 1).
cobertura_requerida(seguridad,      noche,  1).

% ---------------------------------------------------------------
% Preferencias de ejemplo (D7): suaves y coherentes con la solución
% factible anterior. Sin otras filas = preferencia neutral (0).
% ---------------------------------------------------------------
preferencia(e10, manana, 3).
preferencia(e09, tarde,  3).
preferencia(e08, noche,  3).
preferencia(e12, manana, 2).
