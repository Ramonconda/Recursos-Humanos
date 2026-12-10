# Demostración de la Fase 10

Guion de los diez escenarios de demostración del sistema, con las fechas fijas,
los pasos de menú y las salidas **obtenidas al ejecutarlo**. Los mismos
escenarios están automatizados en `tests/python/test_demo.py` (10 pruebas) con
la consola real, entrada/salida inyectadas y un archivo de estado temporal.

## Cómo reproducirla

Requisitos: SWI-Prolog 9.x, Python 3.10+ y `janus-swi` (ver `python/requirements.txt`).

```bash
# Linux / macOS
python python/consola.py

# Windows (PowerShell), antes de arrancar Python
$env:SWI_HOME_DIR = "C:\Program Files\swipl"
python python/consola.py
```

Para la demostración automática, sin tocar `data/estado.pl`:

```bash
python -m unittest tests.python.test_demo -v
```

Fechas fijas usadas en todos los escenarios:

- **2026-12-01** para alertas de certificaciones, desempeño y tareas.
- **Semana del 2026-12-21** (lunes) para el planificador y las métricas.

El seed comenta sus datos como «en curso», «por vencer», etc. asumiendo esa
fecha de referencia. Ningún escenario usa la fecha real del equipo. El estado
se guarda en una ruta temporal; `data/estado.pl` no se modifica.

---

## Escenario 1 — Altas, modificación, baja, error de negocio y cascada

**Menú:** `1` Empleados → `6` Alta → `7` Modificar → (certificaciones, tareas y
turnos para crear datos dependientes) → `6` Alta duplicada → `8` Baja.

**Entradas principales:**

```text
1 6 e90 "Demo Uno" operario operaciones 20 2026-01-05
7 e90 nombre "Demo Modificado"
3 3 e90 "Cert Demo" 2027-01-01
7 6 e90 soldadura 4
4 13 e90 2026-12-21 manana
1 6 e90 "Demo Dos" operario operaciones 21 2026-01-06
8 e90 s
```

**Salida real (fragmentos):**

```text
Empleado creado:
e90 | Demo Uno | operario | operaciones |    20.0 | 2026-01-05

Empleado modificado:
e90 | Demo Modificado | operario | operaciones |    20.0 | 2026-01-05

Certificacion registrada; vence el 2027-01-01.
Habilidad soldadura fijada en nivel 4.
Asignacion agregada: e90 2026-12-21 manana.

Error: Ya existe un registro con ese identificador. [id_duplicado(e90)]
Empleado dado de baja: e90
```

Tras la baja, el empleado y sus datos dependientes desaparecen:

```text
Error: El empleado no existe. [empleado_inexistente(e90)]   # habilidades
Error: No hay resultados para esa consulta.                 # ver empleado
```

Comprobación adicional contra el motor: `api_listar_certificaciones(e90)` y
`api_asignaciones(2026-12-21)` devuelven listas vacías, y `api_habilidades(e90)`
lanza `empleado_inexistente`.

---

## Escenario 2 — Jerarquía y aprobaciones

**Menú:** `2` Jerarquía → `1` Cadena de mando, `4` Quién puede aprobar, `3`
¿Puede aprobar?

**Entradas:**

```text
2 1 e07
4 e07 vacaciones
4 e07 permiso
3 e01 e07 vacaciones
3 e01 e07 permiso
```

**Salida real (fragmentos):**

```text
--- Cadena de mando (e07) ---
e02 | Carlos Ruiz  | supervisor | operaciones
e01 | Laura Mendez | gerente    | administracion

--- Quien puede aprobar (e07, vacaciones) ---
e02 | Carlos Ruiz  | supervisor | operaciones
e01 | Laura Mendez | gerente    | administracion

--- Quien puede aprobar (e07, permiso) ---
e02 | Carlos Ruiz | supervisor | operaciones

--- Puede aprobar (e01, e07, vacaciones) ---
Puede aprobar.

--- Puede aprobar (e01, e07, permiso) ---
No puede aprobar.
Motivo: no_es_jefe_directo
```

La consulta directa confirma el orden: `api_quien_puede_aprobar(e07,
vacaciones)` devuelve `[e02, e01]`; para `permiso`, solo `[e02]`.

---

## Escenario 3 — Alertas de certificaciones a 30 días

**Menú:** `3` Certificaciones y ausencias → `1` Alertas de certificaciones
(fecha `2026-12-01`) y `2` Listar certificaciones de `e01`.

**Salida real (fragmentos):**

```text
emp | tipo          | nombre                 | estado     | dias
e11 | certificacion | Vigilancia y seguridad | vencida    | -730
e03 | certificacion | Trabajo en alturas     | vencida    | -386
e07 | certificacion | Manejo de montacargas  | por_vencer |    1
e02 | certificacion | Manejo de montacargas  | por_vencer |   19
e05 | certificacion | Soldadura certificada  | por_vencer |   30
e07 | ausencia      | vacaciones             | en_curso   |    4
e11 | ausencia      | vacaciones             | en_curso   |   14

certificacion        | vence
Gestion de proyectos | 2027-06-30
```

La última tabla muestra una certificación **vigente** (fuera de la ventana de
30 días): no aparece en las alertas, como corresponde.

---

## Escenario 4 — Plan semanal de la semana de referencia

**Menú:** `5` Planificador → `1` Planificar una semana (`2026-12-21`) → `v`
verificar → Enter para volver.

**Salida real (fragmentos):**

```text
Administracion — semana del 2026-12-21
turno  | lun 21       | mar 22       | mié 23       | ...
mañana | Laura Mendez | Laura Mendez | Laura Mendez | ...

Mantenimiento — semana del 2026-12-21
turno  | lun 21    | mar 22    | mié 23    | ...
mañana | Marta Gil | Marta Gil | Marta Gil | ...
...
No hay huecos en la semana.

Accion: [v] verificar, [c] confirmar, [d] descartar, Enter para volver:
El plan pendiente es valido: no incumple restricciones.
```

Tiempo medido en el equipo de referencia: **≈ 2,6 s** por planificación
(`clpfd`); la prueba no lo usa como umbral estricto, solo como límite de
seguridad.

---

## Escenario 5 — Ausencia imprevista y replanificación mínima

**Menú:** `5` Planificador → `1` Planificar (`2026-12-21`) → `c` confirmar →
`8` Registrar ausencia y replanificar → `e05`, `vacaciones`, `2026-12-26`,
`2026-12-26`, confirmar.

**Salida real:**

```text
Plan confirmado y guardado en la base.

Asignaciones retiradas:
emp | fecha      | turno
----+------------+-------
e05 | 2026-12-26 | mañana

Nuevas asignaciones:
emp | fecha      | turno
----+------------+-------
e06 | 2026-12-26 | mañana

Huecos restantes:
No hay huecos en la semana.
```

Solo se retira la asignación afectada y se crea una nueva; el resto del plan
queda intacto. Tiempo medido: **≈ 2,6 s**.

---

## Escenario 6 — «¿Por qué no?»: motivos de rechazo

**Menú:** `4` Turnos → `13` Agregar asignación (`e10`, `2026-12-21`, `tarde`) →
`15` ¿Puede asignarse? y `16` Motivos de rechazo para `2026-12-21 mañana` y
`2026-12-22 mañana`.

**Salida real (fragmentos):**

```text
Asignacion agregada: e10 2026-12-21 tarde.

El empleado NO puede cubrir ese turno:
- ya_asignado(tarde)

- ya_asignado(tarde)

- descanso_insuficiente(date(2026,12,21),tarde,8,12)
```

Regla de presentación de la fachada: si hay `ya_asignado`, el descanso del
**mismo día** no se repite; se muestra como un único conflicto lógico. Al
consultar el día siguiente sí aparece el descanso insuficiente (8 h < 12 h).

---

## Escenario 7 — Desempeño: clasificación, tendencia y recomendaciones

**Menú:** `6` Desempeño → `1` Evaluación de `e02` (`2026-12-01`) → `6` ¿Es
candidato? → `1` Evaluación de `e05` → `7` Recomendaciones de `e05`.

**Salida real:**

```text
Empleado: e02
Clases: alto_desempeno, candidato_a_ascenso
Tendencia: sube
Promedio: 88
Recomendaciones:
- capacitacion(certificacion_por_vencer('Manejo de montacargas'))
- ascenso(candidato)
- bonificacion(alto_desempeno)

Es candidato a ascenso.

Empleado: e05
Clases: desempeno_estable
Tendencia: estable
Promedio: 71
Recomendaciones:
- capacitacion(certificacion_por_vencer('Soldadura certificada'))
```

---

## Escenario 8 — Tareas: ranking, exclusiones, sugerencias y confirmación

**Menú:** `7` Tareas → `8` Ranking de `t01` (`2026-12-01`) → `10` Excluidos de
`t05` → `11` Sugerir asignaciones → `12` Confirmar sugerencias.

**Salida real (fragmentos):**

```text
--- Ranking de t01 ---
emp | puntaje            | habilidad | carga             | desempeno
e03 | 91.67272727272727  |       100 | 90.9090909090909  |        72
e05 | 76.7               |        80 | 75                |        71
e06 | 64.25              |        60 | 77.5              |        55
e10 | 59                 |        40 | 90                |        60

--- Excluidos de t05 ---
emp | motivos
e07 | ausente(vacaciones)

Sugerencias para 2026-12-01:
tarea | emp             | puntaje
t05   | e08             | 91.6
t01   | e03             | 91.67272727272727
t06   | (sin candidato) | sin_datos
t03   | e05             | 67.45
t08   | e01             | 96.06666666666666

Sugerencias confirmadas:
```

Las sugerencias confirmadas se asignan en la base como `asignacion_tarea/2`.

---

## Escenario 9 — Métricas y nómina de la semana planificada

**Menú:** `5` Planificar y confirmar (`2026-12-21`) → `8` Métricas:
indicadores, horas, equidad, nómina semanal, ausentismo, cobertura y
violaciones evitadas.

**Salida real (fragmentos):**

```text
Semana: 2026-12-21
Equidad: media 28, desviacion 14.787382008545888, minimo 0, maximo 40
Nomina semanal: total 5895
Ausentismo: 0 de 84 (tasa 0)
Cobertura: 42/42 (100%)
...
Horas por empleado:
emp | horas
e01 |    40
...
e05 |    16
e06 |     0
...
```

Nómina detallada (extracto; el total coincide con el cálculo manual):

```text
emp | normales | extras | nocturnas | pago_normal | pago_extra | recargo | total
e01 |       40 |      0 |         0 |        1120 |          0 |       0 |  1120
...
e04 |       40 |      0 |        40 |         780 |          0 |     195 |   975
...
Total: 5895
```

Cobertura por departamento y violaciones evitadas:

```text
Cobertura: 42/42 (100%).
depto          | requeridas | cubiertas | porcentaje
administracion |          7 |         7 |        100
mantenimiento  |          7 |         7 |        100
operaciones    |         21 |        21 |        100
seguridad      |          7 |         7 |        100

causa                  | cantidad
limite_semanal         |        2
total                  |        2
```

Tiempo medido del escenario completo: **≈ 2,8 s**.

---

## Escenario 10 — Guardar, reiniciar y cargar; parámetros no persistentes

**Menú:** `9` Sistema → `5` Guardar; alta de `e90`; `9` → `5` Guardar; alta de
`e91`; `9` → `6` Cargar; ver `e90` y `e91`; `6` Desempeño → `8` Parámetros →
cambiar `umbral_tendencia` a `3`; guardar y cargar; listar parámetros.

**Salida real (fragmentos):**

```text
Estado guardado en ...\estado.pl.

Empleado creado:
e90 | Persistente    | operario | operaciones | 20.0 | 2026-01-05

Empleado creado:
e91 | No Persistente | operario | operaciones | 20.0 | 2026-01-05

¿Cargar el archivo de estado y descartar los cambios actuales? [s/N]: s
Estado cargado desde ...\estado.pl.

e90 | Persistente | operario | operaciones | 20.0 | 2026-01-05
Error: No hay resultados para esa consulta.   # e91 no estaba guardado
```

`e90` se guardó antes de crear `e91`, así que sobrevive a la carga; `e91`
desaparece. Los **parámetros no forman parte del estado**:

```text
Estos parametros NO se guardan: vuelven a su valor por defecto al reiniciar.
umbral_tendencia | 2
Parametro umbral_tendencia = 3.0.
...
umbral_tendencia | 3.0
```

Tras guardar y cargar, `umbral_tendencia` sigue en `3.0` porque cargar solo
reemplaza los hechos persistentes; vuelve a `2` al **reiniciar el proceso**
(la prueba lo restaura explícitamente al terminar).

---

## Correspondencia con las pruebas

| Escenario | Prueba automatizada |
|---|---|
| 1 | `test_01_altas_modificacion_baja_y_cascada` |
| 2 | `test_02_jerarquia_y_aprobaciones` |
| 3 | `test_03_alertas_de_certificaciones` |
| 4 | `test_04_plan_semanal_sin_huecos` |
| 5 | `test_05_ausencia_y_replanificacion` |
| 6 | `test_06_por_que_no` |
| 7 | `test_07_desempeno` |
| 8 | `test_08_tareas` |
| 9 | `test_09_metricas_y_nomina` |
| 10 | `test_10_persistencia_y_parametros` |

Todas usan el seed del proyecto y un archivo de estado temporal; ninguna toca
`data/estado.pl`. La suite Python completa se ejecuta con:

```bash
python -m unittest discover -s tests/python
```
