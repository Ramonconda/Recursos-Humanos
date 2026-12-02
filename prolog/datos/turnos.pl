:- encoding(utf8).
%% turnos.pl
%% Catálogo de turnos y hechos de planificación (Fase 4).
%%
%% Cubre RF-02.1 (definición de turnos), RF-02.5 (ausencias/disponibilidad) y
%% RF-03.2/RF-03.5 (certificaciones requeridas y disponibilidad declarada).
%%
%% Esquema:
%%   turno(Nombre, HoraInicio, HoraFin, Nocturno)      % catálogo estático
%%   asignacion(EmpleadoId, Fecha, Turno)              % dinámico; clave (Emp, Fecha)
%%   disponibilidad(EmpleadoId, DiaSemana, Turno)      % dinámico; clave (Emp, Dia, Turno)
%%   requiere_cert(Objetivo, NombreCert)               % dinámico; Objetivo = turno(T) | tarea(Id)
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
%%   - El catálogo turno/4 y dia_valido/1 es estático: no se persiste.
%%
%% Motivos de error propios (reglas/turnos.pl): turno_inexistente(T),
%% asignacion_inexistente(Emp, Fecha), asignacion_rechazada(Emp, Fecha, Turno, Motivos),
%% disponibilidad_duplicada(Emp, Dia, Turno), disponibilidad_inexistente(Emp, Dia, Turno),
%% dia_invalido(Dia), requisito_duplicado(Objetivo, Cert),
%% requisito_inexistente(Objetivo, Cert), objetivo_invalido(Objetivo).
%%
%% Datos de ejemplo: asignaciones y requisitos vacíos (los genera/usa la Fase 5);
%% la disponibilidad ilustra la semántica abierta. Las pruebas crean sus propios
%% datos dentro de sandbox/1.

:- dynamic asignacion/3, disponibilidad/3, requiere_cert/2.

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
% Requisitos de certificación: vacío. Un requisito global como
% requiere_cert(turno(manana), 'X') dejaría la Fase 5 sin candidatos con las
% pocas certificaciones del seed; las pruebas crean sus propios requisitos.
% ---------------------------------------------------------------
