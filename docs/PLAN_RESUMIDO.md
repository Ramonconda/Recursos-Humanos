# Plan resumido: Sistema de Gestión de Recursos Humanos

**Asignatura:** Programación Declarativa
**Tecnologías:** SWI-Prolog 9.x (lógica y reglas) + Python 3.10+ (consola) integrados con Janus (`janus-swi`)

Sistema que administra empleados, cargos, tareas, puntuaciones de desempeño y turnos. Su núcleo es un motor de reglas en Prolog que planifica turnos respetando descansos entre turnos y límites semanales por cargo. Python solo se usa como interfaz de consola.

---

## 1. Requerimientos funcionales

### RF-01 Gestión básica
- RF-01.1 Alta, baja, modificación y consulta de **empleados** (id, nombre, cargo, departamento, salario/hora, fecha de ingreso).
- RF-01.2 Gestión de **cargos** (nombre, horas máximas semanales, descanso mínimo entre turnos, nivel jerárquico).
- RF-01.3 Gestión de **tareas** (id, descripción, habilidad requerida, horas estimadas, prioridad, estado).
- RF-01.4 Registro de **puntuaciones de desempeño** por empleado y período.

### RF-02 Planificación automática de turnos
- RF-02.1 Definir turnos (mañana, tarde, noche) con hora de inicio y fin.
- RF-02.2 Generar el plan semanal asignando empleados a turnos con cobertura mínima requerida.
- RF-02.3 Respetar **descanso mínimo** entre turnos consecutivos (p. ej. 11 h).
- RF-02.4 Respetar **límite semanal de horas por cargo**.
- RF-02.5 Respetar **ausencias** y **disponibilidad** del empleado; considerar **preferencias** como criterio de desempate.
- RF-02.6 **Replanificar** cuando un empleado se ausenta de forma imprevista, minimizando cambios.
- RF-02.7 Explicar por qué un empleado no puede ser asignado a un turno (trazabilidad de la regla violada).

### RF-03 Gestión de personal avanzada
- RF-03.1 **Habilidades y certificaciones** con fecha de vencimiento; alerta si vence en ≤ 30 días o ya venció.
- RF-03.2 Un turno/tarea puede exigir certificación vigente; el planificador no asigna con certificación vencida.
- RF-03.3 **Ausencias**: vacaciones, incapacidades y permisos, con rango de fechas.
- RF-03.4 **Jerarquía organizacional**: departamentos, jefe directo, y reglas de aprobación (quién puede aprobar vacaciones, permisos, horas extra) mediante recursión sobre el árbol.
- RF-03.5 **Disponibilidad y preferencias** declaradas por empleado (días/turnos).

### RF-04 Evaluación de desempeño con inferencia
- RF-04.1 Clasificación por reglas: *alto desempeño*, *desempeño estable*, *en riesgo*, *candidato a ascenso*.
- RF-04.2 Recomendaciones automáticas: capacitación, ascenso, plan de mejora, bonificación.
- RF-04.3 **Tendencias**: detectar si el desempeño sube, baja o se mantiene en los últimos N períodos.
- RF-04.4 **Asignación inteligente de tareas**: sugerir el mejor empleado según habilidad, carga actual y desempeño (ranking con puntaje).

### RF-05 Análisis y métricas
- RF-05.1 **Equidad de carga**: desviación estándar de horas entre empleados.
- RF-05.2 **Costo de nómina** estimado por semana y mes (horas normales, extras, recargo nocturno).
- RF-05.3 Indicadores: **ausentismo**, **cobertura cumplida**, **violaciones evitadas**.

### RF-06 Interfaz y persistencia
- RF-06.1 Menú de consola en Python que invoque consultas Prolog a través de Janus (`janus.query`, `janus.query_once`).
- RF-06.2 Guardado y carga del estado (hechos) entre ejecuciones.
- RF-06.3 Datos de ejemplo (*seed*) para demostración.

### Requerimientos no funcionales
- Código Prolog modular y comentado (documentación estilo PlDoc).
- Pruebas unitarias con `plunit`.
- Reproducible: instrucciones claras de instalación y ejecución en el README.

---

## 2. Fases

### Fase 0: Preparación y commit inicial
- [x] 1. Instalar SWI-Prolog (≥ 9.x) y Python 3.10+; crear un entorno virtual e instalar Janus (`pip install janus-swi`). Verificar con `python -c "import janus_swi as j; print(j.query_once('X is 1+1'))"`.
- [x] 2. Clonar el repositorio y crear la estructura de carpetas.
- [x] 3. Añadir `README.md`, `PLAN.md` y `.gitignore`.
- [x] 4. Hacer el **commit inicial** y subirlo.

### Fase 1: Base de conocimiento y CRUD
- [x] 1. Definir hechos de empleados, cargos, departamentos y tareas.
- [x] 2. Declarar predicados dinámicos (`:- dynamic`).
- [x] 3. Implementar `agregar_empleado/…`, `eliminar_empleado/1`, `modificar_…`, consultas.
- [x] 4. Implementar persistencia (guardar/cargar).
- [x] 5. Pruebas con `plunit`.

### Fase 2: Jerarquía organizacional
- [x] 1. Modelar `jefe_de/2` y departamentos.
- [x] 2. Regla recursiva `superior(X, Y)` (cierre transitivo).
- [x] 3. `puede_aprobar(Aprobador, Solicitante, Tipo)` con reglas por tipo de solicitud y nivel.
- [x] 4. Evitar ciclos (lista de visitados).

### Fase 3: Certificaciones y ausencias
- [x] 1. Hechos de certificaciones con fecha de vencimiento y umbral configurable.
- [x] 2. Reglas: `certificacion_vigente/3`, `por_vencer/3` (≤ 30 días), `vencida/3`.
- [x] 3. Hechos y reglas de ausencias: `ausente/2` (rangos inclusivos de fechas).
- [x] 4. Alertas consolidadas (`alertas_certificaciones/2` y `alertas_consolidadas/2`).

### Fase 4: Motor de reglas de restricciones
- [x] 1. `descanso_suficiente(Emp, Fecha, Turno)` (firma ampliada: D2).
- [x] 2. `dentro_limite_semanal(Emp, Semana, HorasNuevas)`.
- [x] 3. `disponible(Emp, Fecha, Turno)` (disponibilidad + ausencias + certificaciones).
- [x] 4. `puede_asignarse(Emp, Fecha, Turno)` que combina todo.
- [x] 5. `motivo_rechazo(Emp, Fecha, Turno, Motivo)` para explicar violaciones.

> **Nota (conflicto del mismo día):** si el empleado ya tiene un turno ese día,
> `motivos_rechazo/4` puede devolver `ya_asignado/1` y `descanso_insuficiente/4` a la vez.
> Es el mismo conflicto lógico: el descanso se compara contra todas las asignaciones.
> La interfaz debe mostrar `ya_asignado` como causa principal y no contar dos violaciones.

### Fase 5: Planificador de turnos
- [x] 1. Primera versión por **backtracking** (`planificar_backtracking/2`), estricta: plan completo o fallo, con poda global y límite de inferencias.
- [x] 2. Versión **`clpfd`** (`planificar_clpfd/4`) *best effort*: siempre devuelve plan y huecos; entrada pública `planificar_semana/3`.
- [x] 3. Optimización lexicográfica (D6): minimizar huecos, después el máximo de horas semanales (equidad) y por último maximizar preferencias. Preferencias como desempate (RF-02.5).
- [x] 4. **Replanificación** atómica (`registrar_ausencia_y_replanificar/5`): retira solo las asignaciones afectadas (incluido el nocturno de la víspera) y reasigna únicamente esos slots.
- [x] 5. Contador de violaciones evitadas (D8), con las siete causas y la regla del conflicto único del mismo día.

> **Decisiones y estado (Fase 5):** se adoptan D1–D15 del plan. El planificador es puro
> (D1), lo ya asignado es fijo (D2), la cobertura es exacta (D3) y las restricciones duras
> son las de la Fase 4, verificadas con `verificar_plan/2` (D4). Se normaliza cualquier
> fecha al lunes de su semana (D5) y las salidas son planas y deterministas (D12).
> `clpfd` se carga solo en `reglas/planificador_clp.pl` (D15).
>
> **Tiempos medidos** (semana de referencia `date(2026,12,21)`, 42 asignaciones):
> backtracking ≈ 0,15 s; `clpfd` sin huecos ≈ 2,6 s con el límite por defecto de 30 s.
> Con `limite_segundos` muy bajo lanza `rrhh_error(planificacion_excedida/1)`; con
> límites intermedios devuelve el mejor plan parcial encontrado (D14).
>
> **Pruebas:** `tests/test_planificador.pl` (48) y `tests/test_planificador_clp.pl` (17).
> La suite completa queda en **415 pruebas** en verde (tras la auditoría de abajo).

> **Riesgos conocidos (Fase 5):**
> - El **backtracking** sigue siendo exponencial en el peor caso. La poda global y el
>   límite de inferencias (2 000 000 por defecto) lo acotan, pero una instancia mucho
>   mayor podría lanzar `rrhh_error(planificacion_excedida/1)`.
> - La optimización **`clpfd`** es *best effort*: si se agota `limite_segundos` o el
>   presupuesto de inferencias, devuelve el mejor plan parcial válido encontrado, no
>   necesariamente el óptimo.
> - `call_with_time_limit/2` se comporta de forma fiable bajo `-g` y `run_tests`, pero
>   en este SWI-Prolog/Windows **no dispara** en scripts con `:- initialization(main)`.
>   La planificación con límite debe ejecutarse desde el flujo normal de pruebas o con `-g`.
> - Cargar un `data/estado.pl` antiguo (sin `cobertura_requerida/3` ni `preferencia/3`)
>   es válido, pero **reemplaza toda la base** y deja esas tablas vacías; no se
>   recuperan los valores del seed.
> - `violaciones_evitadas/3` puede contar más de un `descanso_insuficiente` por celda
>   cuando hay varias asignaciones conflictivas; es coherente con el motor de la Fase 4,
>   pero el total no debe interpretarse como “número de empleados afectados”.
> - Las horas de `clpfd` se escalan a décimas redondeando duraciones hacia arriba y
>   máximos hacia abajo: nunca relaja restricciones, pero puede ser conservador con
>   valores fraccionarios. Los pesos de preferencia están limitados a `[-5, 5]`.

> **Auditoría de las Fases 1–5 (correcciones aplicadas):**
> - **`planificar_semana/3` fallaba** (en lugar de devolver plan parcial y huecos) cuando
>   había preferencias todas positivas o todas negativas y algún slot no podía cubrirse:
>   las cotas de `cota_pref_slot/4` suponían que siempre se asigna a `Faltan` personas y
>   excluían el «no asignar a nadie». Ahora el mínimo suma solo pesos negativos y el
>   máximo solo positivos.
> - **`verificar_plan/2` daba falsos «plan válido»** cuando el plan chocaba con asignaciones
>   ya existentes de la misma semana (las retiraba temporalmente) y entraba en
>   contradicción con `confirmar_plan/1`. Ahora comprueba contra la base real.
> - **`planificar_backtracking/2` agotaba la pila** con una cobertura desmesurada: ahora
>   falla limpiamente con una poda previa (`slots_alcanzables/1`).
> - **Pruebas portables:** los tres tests con `timeout(5)` de `test_jerarquia.pl` no se
>   cargaban en SWI-Prolog 9.0.x (la opción de plunit es posterior); se usa
>   `call_with_time_limit/2`. El ayudante `asignaciones_actuales/1` estaba duplicado en
>   dos archivos de test y pasa a `tests/util.pl`.
> - Se elimina un BOM de `planificador.pl` (único archivo que lo tenía) y se añade
>   `.gitignore` (`data/` es un artefacto de ejecución).
> - Cada hallazgo tiene prueba de regresión; sin el parche, 5 de ellas fallan.

### Fase 6: Evaluación de desempeño
- [x] 1. Hechos y CRUD de `puntuacion/3` (clave `Empleado-Periodo`) y parámetros configurables `parametro_desempeno/2`, con seed de julio a noviembre de 2026.
- [x] 2. `meses_entre/3` (meses completos) en `reglas/fechas.pl`.
- [x] 3. `promedio_ventana/2`, `pendiente_ventana/2` y `tendencia/2,3` con ventana de las últimas N puntuaciones registradas y aritmética exacta.
- [x] 4. `clasificacion_base/2` (alto, estable, en riesgo), `candidato_a_ascenso/2`, `clasificacion/3` y `empleados_con_clase/3`.
- [x] 5. `recomendacion/3`, `recomendaciones/3` y `evaluacion/3` derivados de los mismos predicados base.
- [x] 6. Cascada en `eliminar_empleado/1`, persistencia de puntuaciones, pruebas de límites y aceptación del seed.

> **Decisiones y estado (Fase 6):** se adoptan D1–D15 del plan. El período es
> `periodo(Anio, Mes)` (orden estándar cronológico), el valor está en `[0, 100]` y la
> ventana son las últimas N puntuaciones **registradas** (no meses naturales). Los
> promedios y pendientes se calculan con racionales (`rationalize/1` + `rdiv`) y solo
> se convierten a flotante al devolverlos, de modo que los límites 85, 60, ±2 son
> exactos. Candidato a ascenso exige clase alta, tendencia no decreciente, ventana
> completa, 12 meses de antigüedad y un cargo de nivel superior; el cargo máximo
> (hoy `gerente`) nunca asciende. Las recomendaciones son términos planos ordenados
> por tipo y las de certificaciones son independientes de los datos de desempeño.
> Los parámetros **no se persisten** (D12) y no se valida el período contra la fecha
> de ingreso (D13).
>
> **Pruebas:** `tests/test_desempeno.pl` (83), 8 de `meses_entre/3`, 1 de cascada y
> 7 de persistencia. La suite completa queda en **514 pruebas** en verde.
>
> **Limitaciones conocidas (Fase 6):** al cargar un `data/estado.pl` antiguo se
> reemplaza toda la base persistente y `puntuacion/3` queda vacía (no se recupera el
> seed); los parámetros vuelven a sus valores por defecto al reiniciar. No se
> restringe quién registra una puntuación (evaluador = superior jerárquico): queda
> anotado como mejora futura. Las salidas `evaluacion/3` y `promedio_ventana/2` son
> las firmas estables para las Fases 7 y 9.

### Fase 7: Asignación inteligente de tareas
1. Puntaje = f(habilidad, carga actual, desempeño) con pesos configurables.
2. `mejor_empleado(Tarea, Emp, Puntaje)` y ranking con `sort/4`.
3. Excluir empleados ausentes o sin certificación requerida.

### Fase 8: Métricas y nómina
1. Horas por empleado/semana con `aggregate_all(sum, …)`.
2. Equidad de carga: media y desviación estándar.
3. Nómina: horas normales, extras (> jornada), recargo nocturno.
4. Ausentismo, cobertura cumplida y violaciones evitadas.

### Fase 9: Interfaz de consola en Python
1. Implementar `puente.py` sobre `janus_swi` (`consult` al arrancar, funciones auxiliares para `query`/`query_once` y captura de `PrologError`).
2. Crear `prolog/api.pl` con los predicados fachada que usa la consola.
3. Menú principal con submenús por módulo.
4. Mostrar planes de turnos en formato tabla.
5. Manejo de errores y validación de entrada.

### Fase 10: Pruebas, documentación y entrega
1. Cobertura de pruebas `plunit` por módulo.
2. Datos de ejemplo y casos de demostración.
3. Completar README (instalación, uso, ejemplos de consultas).
4. Documento de diseño con justificación del uso de cada técnica declarativa.
5. Revisión final y *tag* de entrega (`v1.0`).
