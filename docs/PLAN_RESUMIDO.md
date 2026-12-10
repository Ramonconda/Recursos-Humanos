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
- [x] 1. Hechos `habilidad/3`, `asignacion_tarea/2` y parámetros configurables `parametro_asignacion/2`, con seed que reproduce los rankings de la sección 6 del plan.
- [x] 2. CRUD de habilidades (upsert, validación de nivel 1–5) y de asignaciones de tarea (solo tareas pendientes y sin responsable).
- [x] 3. `carga_actual/2` con suma exacta de horas de tareas pendientes o en progreso; las completadas no cuentan.
- [x] 4. `exclusion_tarea/4`, `motivos_exclusion/4` y `excluidos_tarea/3`: ausencias y certificaciones faltantes/vencidas, con motivos ordenados y explicados.
- [x] 5. `puntaje_tarea/4`, `ranking_tarea/3` y `mejor_empleado/4` con aritmética exacta y desempates estables (puntaje, nivel, carga, id).
- [x] 6. `sugerir_asignaciones/2` voraz con carga simulada y `confirmar_sugerencias/2` atómico.
- [x] 7. Cascadas en `eliminar_empleado/1` y `eliminar_tarea/1`, persistencia de habilidades y asignaciones, pruebas y aceptación del seed.

> **Decisiones y estado (Fase 7):** se adoptan D1–D15 del plan. La fecha de
> referencia es siempre explícita (D1). El universo de candidatos son los
> empleados con `habilidad(Emp, HabilidadReq, _)`; quien no tiene la habilidad no
> es candidato ni aparece como excluido (D2). El puntaje es
> `(wH·sH + wC·sC + wD·sD)/(wH+wC+wD)·100` con `sH = Nivel/5`,
> `sC = max(0, 1 − (Carga+Horas)/Capacidad)` y `sD = Promedio/100` (o
> `desempeno_neutro/100` sin datos). La carga suma solo tareas pendientes o en
> progreso y no se mezcla con las horas de turno. Horas, niveles y promedios se
> convierten con `rationalize/1` y se operan como racionales; el ranking usa
> `sort/4` estable de menos a más significativo (id → carga → nivel → puntaje).
> Los motivos de exclusión van en orden: `ausente(Tipo)`, luego
> `certificacion_faltante(Cert)` y `certificacion_vencida(Cert)` por nombre de
> certificación. Los parámetros **no se persisten** (D6) y el nivel máximo (5)
> es un catálogo estático (D10). Las sugerencias son voraces, pliegan la carga
> simulada y no escriben; `confirmar_sugerencias/2` restaura las asignaciones si
> una falla.
>
> **Pruebas:** `tests/test_asignacion_tareas.pl` (90), 2 de cascadas, 9 de
> persistencia y 2 de regresión del borrado de requisitos. La suite completa
> queda en **617 pruebas** en verde.
>
> **Limitaciones conocidas (Fase 7):** la carga de tareas no se suma a las horas
> de turno (limitación anotada en D4); las tareas completadas conservan su
> asignación como historial; no se valida que la habilidad requerida exista en
> el catálogo de tareas (es texto libre) ni quién confirma las sugerencias. La
> persistencia valida estructura, claves y referencias, pero no reevalúa
> restricciones al cargar.

### Fase 8: Métricas y nómina
- [x] 1. `horas_semana/3`: horas por empleado y semana (incluye a los empleados con 0 horas) y ámbito opcional por departamento.
- [x] 2. `equidad_semana/3`: media, varianza, desviación estándar poblacional, mínimo y máximo con aritmética exacta.
- [x] 3. Nómina: `parametro_nomina/2` (jornada, factor de extra y recargo nocturno), `turnos_pagados/3`, `nomina_empleado/3`, `nomina_semana/3` y `nomina_mes/3`.
- [x] 4. `ausentismo/4`, `cobertura_semana/2`, `violaciones_evitadas_semana/2` e `indicadores_semana/2,3`.

> **Decisiones y estado (Fase 8):** se adoptan D1–D16 del plan. La semana es
> cualquier fecha normalizada con `inicio_semana/2` y el mes es
> `periodo(Anio, Mes)` (D1). Las métricas son **solo lectura** (D3): lo único que
> se escribe son los parámetros de nómina, que **no se persisten**. Los agregados
> usan `sin_datos` en el campo afectado cuando no hay población (D3).
> La equidad usa la desviación estándar **poblacional** (divide entre N) sobre
> todos los empleados del ámbito, **incluidos los que tienen 0 horas** (D4, D5);
> media, varianza, mínimo y máximo se calculan con `rationalize/1` + `rdiv` y solo
> se convierten a flotante al devolverlos (D2); la raíz es entera si el radicando
> es un cuadrado perfecto y flotante en otro caso.
>
> En nómina (D6–D12) la jornada es **global** (`jornada_semanal`, por defecto 40),
> no la del cargo, de modo que los auxiliares (máx. 36) nunca generan extras y el
> gerente (máx. 45) puede generar hasta 5. Las horas extra se deciden **por
> semana y en orden cronológico**, así que un turno puede quedar partido entre
> normales y extra (D7); el factor de extra es 1.5 (D9) y el recargo nocturno
> 0.25 (D8) se aplica a **todas** las horas de un turno nocturno y es **aditivo**
> con las extras. La nómina mensual recibe el coste de cada turno en el mes de su
> **fecha de inicio** (D11), sin recalcular las extras al cortar el mes. Las
> ausencias y las tareas no se pagan (D10, D12). La ausencia usa rango inclusivo
> y `DiasPosibles` cuenta los pares (empleado, día) con ingreso previo (D13). La
> cobertura suma `min(Min, Cubiertos)` por celda, de modo que el exceso no
> compensa huecos (D14), y devuelve el desglose por departamento y las
> necesidades incompletas. `violaciones_evitadas_semana/2` delega en
> `violaciones_evitadas/3` con `Plan = []` y añade `total-Total` a las siete
> causas (D15). El consolidado tiene la forma estable
> `indicadores(Semana, Horas, Equidad, Nomina, Ausentismo, Cobertura, Violaciones)`
> (D16).
>
> **Pruebas:** `tests/test_metricas.pl` (108): parámetros, horas, equidad,
> nómina de empleado y agregada (semana/mes), ausentismo, cobertura,
> violaciones evitadas, consolidado, solo lectura y aceptación del seed
> (planificar la semana 2026-12-21, confirmar y contrastar horas y nómina con un
> cálculo independiente). La suite completa queda en **725 pruebas** en verde.
> `indicadores_semana/2` tarda ≈1,3 ms (≈11 000 inferencias) sobre el seed con
> la semana completa planificada.
>
> **Desviación documentada:** el ejemplo de equidad del plan (`[36, 44]`, media
> 40, varianza 16, desviación 4) no es alcanzable con el catálogo actual de
> turnos de 8 h; las pruebas usan `[32, 40]`, que da la misma varianza y
> desviación. Es el único cambio respecto a los ejemplos del plan.
>
> **Limitaciones conocidas (Fase 8):** la jornada es global y no por cargo
> (D6); las ausencias no descuentan horas ni nómina; el recargo nocturno se
> aplica por turno completo (no por horas dentro de la franja nocturna) y las
> tareas no se pagan; `nomina_mes/3` recorre todas las semanas con asignaciones
> del empleado, por lo que su coste crece con el historial. Los parámetros de
> nómina vuelven a sus valores por defecto al reiniciar (no se persisten).

### Fase 9: Interfaz de consola en Python
- [x] 1. `prolog/api.pl`: fachada `api_*/N` con contrato común de respuesta, aplanado de términos y planes/sugerencias pendientes en hechos dinámicos.
- [x] 2. `python/puente.py`: arranque de Janus, localización de SWI, import perezoso, consultas, errores de negocio y normalización de tipos.
- [x] 3. `python/entrada.py` y `python/tablas.py`: validación de entrada y presentación (tablas genéricas, plan semanal, listados).
- [x] 4. `python/consola.py`: menú principal, nueve submenús, CRUD y consultas, planificación/replanificación, errores en español y confirmaciones.
- [x] 5. Pruebas: `tests/test_api.pl` (82) y `tests/python/` (36), incluida la planificación real de la semana de referencia.

> **Decisiones y estado (Fase 9):** se adopta D1–D8 del plan. Python es solo interfaz
> y **solo** llama a predicados `api_*/N` (D1). Todas las funciones de la fachada
> tienen éxito y devuelven `_{ok: true, datos: Datos}` o
> `_{ok: false, error: _{codigo, mensaje, detalle}}` (D2); los errores de negocio
> (`rrhh_error/1`) se traducen a ese contrato. `Datos` solo contiene listas,
> diccionarios, cadenas, enteros y flotantes: los términos compuestos se aplanan
> en la fachada (D3). Las entradas llegan como texto (`AAAA-MM-DD`, `AAAA-MM`, ids)
> y la fachada valida **formato** y convierte sin reimplementar reglas (D4). Los
> planes y sugerencias pendientes viven en hechos dinámicos y **no se persisten**;
> confirmar o descartar los limpia (D5).
>
> Janus 1.0.0 no convierte términos compuestos a Python, de ahí el aplanado total;
> además devuelve los booleanos Prolog como las cadenas `"true"`/`"false"`, que
> `puente.normalizar` reconvierte a `bool` de forma recursiva (D6). El puente fija
> `SWI_HOME_DIR` **antes** de importar `janus_swi` (en Windows, si no, el proceso
> aborta) y localiza SWI por variable de entorno, `PATH` o rutas habituales; el
> import es perezoso para poder probar el resto sin Prolog (D7). La consola inyecta
> entrada/salida (`Consola(cliente, entrada, salida)`), traduce los errores al
> español, pide confirmación en operaciones destructivas y guarda el estado al
> salir (D8).
>
> **Pruebas:** `tests/test_api.pl` (82), `tests/python/test_puente.py` (11) y
> `tests/python/test_consola.py` (25). Al cerrar la fase, la suite Prolog quedó en
> **807 pruebas** en verde y las pruebas Python en **36**; las pruebas añadidas en
> la Fase 10 las amplían a **845** y **46**. La planificación real de la
> semana `2026-12-21` produce 42 asignaciones sin huecos en ≈2,6 s.
>
> **Limitaciones conocidas (Fase 9):** consola de línea de comandos (sin interfaz
> gráfica); el plan pendiente y las sugerencias se pierden al cerrar; los
> parámetros de desempeño, asignación y nómina vuelven a su valor por defecto al
> reiniciar; la planificación `clpfd` sigue siendo *best effort*; en Windows hace
> falta `SWI_HOME_DIR` si `swipl` no está en el `PATH`.

### Fase 10: Pruebas, documentación y entrega
- [x] 1. Cobertura de cláusulas con `library(prolog_coverage)`: **923/923 (100 %)**, informe en `docs/cobertura.md` y `tests/test_cobertura.pl` (30 pruebas) (D1).
- [x] 2. Diez escenarios de demostración con fechas fijas en `docs/demo.md`, automatizados en `tests/python/test_demo.py` (D2); siete pruebas de aceptación en `tests/test_aceptacion.pl` y matriz RF → predicados → pruebas en `docs/diseno.md` (D3).
- [x] 3. `README.md` completo: requisitos, instalación, uso, ejemplos de consultas verificados, persistencia, pruebas, estructura y limitaciones.
- [x] 4. `docs/diseno.md`: arquitectura por capas, contrato de la fachada, las diez técnicas declarativas con fragmentos reales, decisiones por fase, trazabilidad RF → pruebas y resultados medidos.
- [x] 5. Revisión final: `auditoria_fase5.patch` retirado (D4), sin CI (D5) ni licencia (D6), bug de guardado con rutas de Windows corregido con regresión; **845 pruebas Prolog + 46 Python** en verde. El *tag* `v1.0` se crea tras la aprobación explícita.

> **Decisiones y estado (Fase 10):** se adoptan D1–D6 del plan. La cobertura se
> mide por cláusula con `library(prolog_coverage)` y queda en **923/923 (100 %)**;
> las cláusulas que faltaban se cubren con `tests/test_cobertura.pl` sin tocar las
> reglas de negocio (D1). Los diez escenarios de demo usan fechas fijas, rutas
> temporales y E/S inyectada, y se ejecutan también en `tests/python/test_demo.py`
> (D2). Cada uno de los siete criterios de aceptación de §9 tiene una prueba en
> `tests/test_aceptacion.pl`, y `docs/diseno.md` mantiene la matriz
> RF → predicados → pruebas (D3). Se retiró `auditoria_fase5.patch` (D4), no se
> añadió CI (D5) y el repositorio no incluye `LICENSE` ni menciones de licencia
> (D6). La revisión encontró y corrigió un bug: `guardar_base/1` no creaba `data/`
> cuando la ruta llegaba con `\` de Windows; la prueba
> `crea_directorios_con_barras_invertidas` falla sin la corrección.
>
> **Resultado final:** **845 pruebas Prolog** y **46 pruebas Python** en verde;
> cobertura **923/923**; 10 escenarios de demo; `README.md`, `docs/diseno.md`,
> `docs/demo.md` y `docs/cobertura.md` completos. Pendiente solo el *tag* `v1.0`,
> que se crea tras la aprobación explícita del usuario.
