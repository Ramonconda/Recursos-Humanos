:- encoding(utf8).
%% jerarquia.pl
%% Hechos de la jerarquía organizacional (Fase 2, RF-03.4).
%%
%% Esquema:
%%   jefe_de(EmpleadoId, JefeDirectoId)
%%   regla_aprobacion(Tipo, Alcance, NivelMinimoAprobador)
%%
%% Convenciones:
%%   - Cada empleado tiene como máximo un jefe directo.
%%   - El gerente (e01) es la raíz y no tiene jefe.
%%   - Alcance: directo (solo el jefe directo) | cadena (cualquier superior).
%%
%% INVARIANTE DE NIVEL
%%   El cargo del jefe tiene un Nivel ESTRICTAMENTE MAYOR que el del
%%   subordinado. Como el nivel no puede crecer indefinidamente, la jerarquía
%%   es acíclica por construcción. Aun así, las consultas usan listas de
%%   visitados para tolerar datos corruptos (ver reglas/jerarquia.pl).

:- dynamic jefe_de/2.

% ---------------------------------------------------------------
% Jerarquía de ejemplo coherente con los departamentos:
%   e02, e03, e04 y e12 dependen del gerente e01.
%   e05 y e06 dependen de e03 (mantenimiento).
%   e07..e10 dependen de e02 (operaciones).
%   e11 depende de e04 (seguridad).
% ---------------------------------------------------------------
jefe_de(e02, e01).
jefe_de(e03, e01).
jefe_de(e04, e01).
jefe_de(e12, e01).

jefe_de(e05, e03).
jefe_de(e06, e03).

jefe_de(e07, e02).
jefe_de(e08, e02).
jefe_de(e09, e02).
jefe_de(e10, e02).

jefe_de(e11, e04).

% ---------------------------------------------------------------
% Reglas de aprobación (datos, no código disperso).
%
% Justificación de los valores elegidos:
%   - vacaciones: cualquier superior de nivel >= 3. Es una decisión de mayor
%     impacto y conviene que pueda resolverla un supervisor o el gerente.
%   - permiso: solo el jefe directo y con nivel >= 2. El jefe inmediato conoce
%     la carga de trabajo diaria; no se escala salvo que no exista jefe directo.
%   - hora_extra: solo el jefe directo y con nivel >= 3. Autorizar sobretiempo
%     compromete presupuesto, por eso se exige un mando con nivel de supervisor.
% ---------------------------------------------------------------
regla_aprobacion(vacaciones, cadena,  3).
regla_aprobacion(permiso,    directo, 2).
regla_aprobacion(hora_extra, directo, 3).
