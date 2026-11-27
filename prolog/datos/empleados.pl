:- encoding(utf8).
%% empleados.pl
%% Base de conocimiento de personal: cargos, departamentos y empleados.
%%
%% Esquema:
%%   cargo(Nombre, MaxHorasSemana, DescansoMinHoras, Nivel)
%%   depto(Nombre, JefeId)
%%   empleado(Id, Nombre, Cargo, Depto, SalarioHora, FechaIngreso)
%%
%% Convenciones:
%%   - Los ids son átomos (e01, e02, ...).
%%   - Las fechas se representan como date(Anio, Mes, Dia).
%%   - Nivel jerárquico: 1 (más bajo) a 4 (más alto).
%%   - SalarioHora en la moneda de la empresa (valor numérico).

:- dynamic cargo/4, depto/2, empleado/6.

% ---------------------------------------------------------------
% Cargos: cargo(Nombre, MaxHorasSemana, DescansoMinHoras, Nivel)
% ---------------------------------------------------------------
cargo(gerente,    45, 12, 4).
cargo(supervisor, 44, 11, 3).
cargo(tecnico,    40, 11, 2).
cargo(operario,   40, 12, 1).
cargo(auxiliar,   36, 11, 1).

% ---------------------------------------------------------------
% Departamentos: depto(Nombre, JefeId)
% ---------------------------------------------------------------
depto(administracion, e01).
depto(operaciones,    e02).
depto(mantenimiento,  e03).
depto(seguridad,      e04).

% ---------------------------------------------------------------
% Empleados: empleado(Id, Nombre, Cargo, Depto, SalarioHora, FechaIngreso)
% ---------------------------------------------------------------
empleado(e01, 'Laura Mendez',    gerente,    administracion, 28.0, date(2018, 3, 12)).
empleado(e02, 'Carlos Ruiz',     supervisor, operaciones,    20.0, date(2019, 6,  1)).
empleado(e03, 'Marta Gil',       supervisor, mantenimiento,  20.0, date(2020, 1, 20)).
empleado(e04, 'Jorge Salas',     supervisor, seguridad,      19.5, date(2020, 9,  7)).
empleado(e05, 'Ana Torres',      tecnico,    mantenimiento,  15.0, date(2021, 2, 15)).
empleado(e06, 'Luis Pardo',      tecnico,    mantenimiento,  15.5, date(2021, 8, 30)).
empleado(e07, 'Sofia Vega',      operario,   operaciones,    11.0, date(2022, 4,  4)).
empleado(e08, 'Diego Castro',    operario,   operaciones,    11.0, date(2022, 4,  4)).
empleado(e09, 'Elena Ortiz',     operario,   operaciones,    11.5, date(2023, 1, 16)).
empleado(e10, 'Pablo Nieto',     operario,   operaciones,    11.0, date(2023, 5, 22)).
empleado(e11, 'Raquel Lara',     auxiliar,   seguridad,       9.5, date(2024, 2, 12)).
empleado(e12, 'Tomas Herrera',   auxiliar,   administracion,  9.5, date(2024, 10, 1)).
