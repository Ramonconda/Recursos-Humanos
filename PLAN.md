# Plan de trabajo: Sistema de Gestión de Recursos Humanos

**Asignatura:** Programación Declarativa
**Tecnologías:** SWI-Prolog 9.x (lógica y reglas) + Python 3.10+ (interfaz de consola) integrados mediante **Janus** (`janus-swi`)
**Repositorio:** https://github.com/Ramonconda/Recursos-Humanos

---

## 1. Descripción general

Sistema para la gestión de recursos humanos de una empresa. Administra empleados, cargos, tareas, puntuaciones de desempeño y turnos de trabajo. Su componente central es un **motor de reglas en Prolog** que planifica turnos automáticamente respetando restricciones laborales (descansos mínimos entre turnos y límites semanales por cargo).

Python se usa **solo** como capa de interfaz (menús, entrada/salida); toda la lógica de negocio vive en Prolog. Ambos lenguajes corren en el **mismo proceso** gracias a Janus: Python carga los archivos `.pl` y lanza consultas directamente, sin subprocesos ni sockets.

### Objetivo declarativo

Demostrar un uso idiomático de Prolog:

| Funcionalidad Prolog | Dónde se aplica |
|---|---|
| Hechos y base de conocimiento | Empleados, cargos, turnos, ausencias, certificaciones |
| Reglas y unificación | Clasificación de desempeño, recomendaciones |
| Recursión | Jerarquía organizacional, aprobaciones, tendencias |
| Backtracking | Generación de turnos candidatos, asignación de tareas |
| Restricciones (`clpfd`) | Planificador de turnos, límites de horas |
| Predicados de segundo orden (`findall`, `bagof`, `setof`, `aggregate_all`) | Métricas, nómina, equidad de carga |
| Negación por fallo (`\+`) | Verificar ausencia de conflictos |
| Listas y `foldl`/`maplist` | Cálculos de horas, promedios, tendencias |
| Base de datos dinámica (`assert`/`retract`) | Altas, bajas, modificaciones |
| Persistencia (`persistency` o archivos `.pl`) | Guardar/cargar estado |

---

## Estado de avance

| Fase | Estado |
|---|---|
| 0. Preparación y commit inicial | **Completada** (estructura, `README.md`, `.gitignore` y commit inicial) |
| 1. Base de conocimiento y CRUD | **Completada** (hechos, CRUD, persistencia y pruebas) |
| 2. Jerarquía organizacional | **Completada** (jefe_de, superior/2, aprobaciones y pruebas) |
| 3. Certificaciones y ausencias | **Completada** (vigencia, alertas, CRUD y persistencia; 211 pruebas en total) |
| 4. Motor de reglas de restricciones | **Completada** (turnos, disponibilidad, requisitos, motor de reglas, persistencia y cascada; 319 pruebas en total) |
| 5. Planificador de turnos | **Completada** (backtracking estricto, `clpfd` best effort, preferencias/equidad, replanificación atómica y violaciones evitadas; 415 pruebas en total tras la auditoría de las Fases 1–5) |
| 6. Evaluación de desempeño | **Completada** (CRUD de puntuaciones, parámetros, promedios/pendientes exactos, clasificación, candidato a ascenso, recomendaciones y evaluación consolidada; 514 pruebas en total) |
| 7. Asignación inteligente de tareas | **Completada** (habilidades, asignaciones, carga, exclusiones, puntaje/ranking, mejor empleado, sugerencias voraces, persistencia y cascadas; 617 pruebas en total) |
| 8. Métricas y nómina | **Completada** (horas/equidad, parámetros de nómina, nómina de empleado/semana/mes, ausentismo, cobertura, violaciones evitadas e indicadores consolidados; 725 pruebas en total) |
| 9. Interfaz de consola en Python | **Completada** (fachada `api.pl`, puente Janus, consola con 9 submenús, tablas, validación y traducción de errores; 807 pruebas Prolog + 36 pruebas Python al cerrar la fase, ampliadas a 845 y 46 en la Fase 10) |
| 10. Pruebas, documentación y entrega | **Completada** (cobertura 923/923, 7 pruebas de aceptación, 10 escenarios de demo, README, documento de diseño; 845 pruebas Prolog + 46 Python) |

**Decisiones de diseño tomadas hasta ahora**
- `empleado/6` incluye `FechaIngreso` (RF-01.1) y `tarea/6` incluye `Estado` (RF-01.3). Las fechas se representan como `date(Año, Mes, Día)`.
- Los ids son átomos (`e01`, `t01`). Los nombres y descripciones son átomos entre comillas.
- `cargo/4`, `depto/2`, `empleado/6` y `tarea/6` son dinámicos (`:- dynamic`) para permitir el CRUD.
- Cada archivo `.pl` empieza con `:- encoding(utf8).`.
- Las operaciones del CRUD validan antes de escribir y, si violan una regla, lanzan `rrhh_error(Motivo)` sin modificar la base (por ejemplo `id_duplicado(Id)`, `cargo_en_uso(Cargo, N)`, `jefe_de_departamento(Id, Depto)`).
- Departamentos y jefes se gestionan en la Fase 2; las puntuaciones (RF-01.4) en la Fase 6.
- Persistencia: el estado se guarda como hechos Prolog en `data/estado.pl` (ignorado por Git). El guardado es atómico y la carga lee el archivo como datos, lo valida por completo (campos, claves únicas, referencias) y solo entonces reemplaza la base. Al arrancar se usa `iniciar_base/0` (carga el estado si existe; si no, quedan los datos de ejemplo) y al salir `guardar_base/0`.
- Los catálogos de valores válidos (`prioridad_tarea/2`, `estado_tarea/1`) viven junto a los hechos para poder validarlos.
- **Fase 3:** la fecha de referencia de las reglas de vigencia es siempre un parámetro (`Fecha`), nunca `get_time/1`, para poder evaluarlas en la fecha del turno. `Dias = Vencimiento − Fecha`; `vencida/3` si `Dias < 0`, `por_vencer/3` si `0 ≤ Dias ≤ Umbral` (umbral configurable como hecho, por defecto 30) y `certificacion_vigente/3` si `Dias ≥ 0`. Las diferencias de días se calculan con `date_time_stamp/2` a offset UTC para evitar el horario de verano (`reglas/fechas.pl`).
- **Fase 3:** `ausencia/4` usa rangos inclusivos, clave natural `(EmpleadoId, FechaInicio)` y prohíbe solapamientos por empleado (las ausencias contiguas sí se permiten). `ausente/2` y `ausente/3` son consumidos por el motor de la Fase 4. `eliminar_empleado/1` borra en cascada jerarquía, certificaciones y ausencias.
- **Fase 3:** la persistencia incluye `certificacion/3` y `ausencia/4`; un `data/estado.pl` de una fase anterior carga sin error y deja esos hechos vacíos.
- **Fase 4 (D1):** `violacion(Emp, Fecha, Turno, Motivo)` es la **fuente única de verdad**; `puede_asignarse/3`, `motivo_rechazo/4`, `motivos_rechazo/4`, `disponible/3`, `descanso_suficiente/3` y `dentro_limite_semanal/3` se derivan de ella o de los mismos auxiliares, de modo que nunca se contradicen (RF-02.7).
- **Fase 4 (D2):** se amplía la firma original de descanso a `descanso_suficiente(Emp, Fecha, Turno)`, porque sin el turno no se conocen sus horas de inicio y fin. `dentro_limite_semanal(Emp, Semana, HorasNuevas)` se mantiene.
- **Fase 4 (D4, D5):** `turno/4` es un catálogo estático: `manana` 6→14, `tarde` 14→22 y `noche` 22→6; si `HoraFin ≤ HoraInicio` el turno cruza medianoche. Toda la aritmética de descansos usa horas absolutas (días desde la época × 24 + hora).
- **Fase 4 (D6–D8):** el descanso se compara contra **todas** las asignaciones del empleado y vale la igualdad exacta con el mínimo del cargo; la semana va de lunes a domingo y una asignación cuenta en la semana de su fecha de inicio; hay como máximo un turno por empleado y día (`ya_asignado`).
- **Fase 4 (D9–D11):** disponibilidad con semántica abierta (sin filas = disponible siempre; con filas, solo los pares declarados); un turno nocturno exige no estar ausente ni el día de inicio ni el siguiente; los requisitos `requiere_cert(turno(T), Cert)` exigen certificación vigente en la fecha de inicio.
- **Fase 4 (D12–D16):** las entradas inválidas lanzan `rrhh_error/1`; los motivos son términos planos (`ausente/1`, `no_disponible/2`, `certificacion_faltante/1`, `certificacion_vencida/1`, `descanso_insuficiente/4`, `limite_semanal/3`, `ya_asignado/1`) en orden estable; `agregar_asignacion/3` hace cumplir las restricciones; `eliminar_empleado/1` borra en cascada asignaciones y disponibilidad; la persistencia incluye `asignacion/3`, `disponibilidad/3` y `requiere_cert/2`, pero no reevalúa restricciones al cargar.
- **Fase 4 (riesgo conocido):** cuando el empleado ya tiene un turno el mismo día, `motivos_rechazo/4` puede devolver a la vez `ya_asignado(TurnoExistente)` y `descanso_insuficiente(...)`. No es una contradicción: el descanso se compara contra **todas** las asignaciones (D6), incluida la del mismo día, y un solape produce un hueco negativo menor que el mínimo; además hay como máximo un turno por día (D8). Para la interfaz y el planificador debe tratarse como **un único conflicto lógico**: mostrar `ya_asignado` como causa principal y no contar dos violaciones distintas ni intentar "arreglar" el descanso por separado.
- **Fase 5 (D1-D5):** el planificador es **puro** (no escribe asignaciones; usa `setup_call_cleanup/3` para cualquier `assertz` temporal), lo ya asignado es **fijo**, la cobertura es **exacta** (nunca sobredota), las restricciones duras son las de la Fase 4 y todo plan se verifica con `verificar_plan/2`, que evalúa el plan **sobre las asignaciones existentes** (igual que `confirmar_plan/1`; una asignación del plan que ya está en la base se da por buena sin compararla consigo misma); cualquier fecha se normaliza al lunes de su semana.
- **Fase 5 (D6-D9):** optimización **lexicográfica**: (1) minimizar huecos, (2) minimizar el máximo de horas semanales (equidad), (3) maximizar la suma de preferencias. Las preferencias (`preferencia/3`, peso en `[-5,5]`) son solo desempate. `violaciones_evitadas/3` cuenta las siete causas y, con `ya_asignado` el mismo día, no suma además el descanso de ese mismo día.
- **Fase 5 (D10-D15):** la replanificación (`registrar_ausencia_y_replanificar/5`) es **atómica** y solo retira/reasigna las asignaciones afectadas (incluido el nocturno de la víspera). Opciones `slots(Lista)` y `limite_segundos(N)`; entradas inválidas lanzan `rrhh_error/1`; salidas planas y deterministas; `library(clpfd)` se carga **solo** en `reglas/planificador_clp.pl`.
- **Fase 5 (método):** `planificar_backtracking/2` es estricto (plan completo o fallo) y `planificar_clpfd/4` es *best effort* óptimo (siempre devuelve plan y huecos). La entrada pública es `planificar_semana/3`. La optimización `clpfd` se resuelve con búsqueda binaria sobre cotas de satisfacibilidad y **testigos alcanzables**, no con branch-and-bound (la simetría entre empleados impedía terminarlo). Tiempos medidos en la semana de referencia: backtracking ≈ 0,15 s; `clpfd` sin huecos ≈ 2,6 s (42 asignaciones).
- **Auditoría Fases 1–5 (correcciones):** (a) las cotas de preferencia por slot (`cota_pref_slot/4`) admiten siempre «no asignar a nadie» (mínimo = suma de pesos negativos, máximo = suma de positivos); antes, con preferencias todas positivas o todas negativas y un slot imposible de cubrir, `planificar_semana/3` **fallaba** en vez de devolver plan parcial y huecos; (b) `verificar_plan/2` ya no retira las asignaciones existentes (daba falsos «plan válido» y contradecía a `confirmar_plan/1`); (c) `planificar_backtracking/2` falla limpiamente con una cobertura mayor que la plantilla del departamento (poda previa `slots_alcanzables/1`) en lugar de agotar la pila.
- **Convenciones de pruebas (desde la auditoría):** no usar la opción `timeout/1` de plunit (no existe en SWI-Prolog 9.0.x y la prueba deja de cargarse sin avisar en el resumen); usar `call_with_time_limit/2` dentro del cuerpo. Los ayudantes compartidos entre archivos de test van en `tests/util.pl` (todos los tests se cargan en `user`; un ayudante duplicado se redefine en silencio). Cada hallazgo debe tener prueba de regresión.
- **Fase 6 (D1-D5):** el período es `periodo(Anio, Mes)` (orden estándar cronológico), el valor está en `[0, 100]` y la clave natural es `(EmpleadoId, Periodo)`. La **ventana** son las últimas N puntuaciones **registradas** (no N meses naturales; los períodos sin dato se ignoran) y con menos de `periodos_minimos` datos los predicados base **fallan**; solo las salidas agregadas usan `sin_datos`.
- **Fase 6 (D6-D9):** los parámetros (`parametro_desempeno/2`: ventana, períodos mínimos, umbrales y antigüedad) son hechos dinámicos con validación de coherencia del conjunto y **no se persisten** (D12). El promedio se compara con `rationalize/1`/`rdiv` y la pendiente es la de mínimos cuadrados sobre posiciones `0..k−1`; los límites (85 alto inclusivo, 60 estable, ±2 de tendencia inclusivo) se evalúan con aritmética exacta y solo se devuelven flotantes cuando el resultado no es entero.
- **Fase 6 (D10-D15):** `candidato_a_ascenso/2` exige clase alta, tendencia distinta de `baja`, ventana completa, antigüedad mínima en **meses completos** (`meses_entre/3`) y un cargo de nivel superior (el cargo máximo nunca asciende). Las recomendaciones son términos planos ordenados por tipo y las de certificaciones son independientes de que haya datos. `evaluacion(Emp, Clases, Tendencia, Promedio, Recomendaciones)` y `promedio_ventana/2` son las firmas estables para las Fases 7 y 9. No se valida el período contra la fecha de ingreso (D13) ni quién registra la puntuación.
- **Fase 7 (D1-D5):** la fecha de referencia es siempre un parámetro explícito. El universo de candidatos son los empleados con `habilidad(Emp, HabilidadReq, _)`; quien no tiene la habilidad no es candidato ni excluido. El puntaje es `(wH·sH + wC·sC + wD·sD)/(wH+wC+wD)·100` con `sH = Nivel/5`, `sC = max(0, 1 − (Carga+Horas)/Capacidad)` y `sD = Promedio/100` (o `desempeno_neutro/100` sin datos). La carga suma solo tareas pendientes o en progreso; no se mezcla con las horas de turno.
- **Fase 7 (D6-D10):** los parámetros `parametro_asignacion/2` (pesos y desempeño neutro) son hechos dinámicos validados (nombre, valor y suma de pesos positiva) y **no se persisten**. Horas, niveles y promedios se operan con `rationalize/1`/`rdiv` y solo se devuelven flotantes cuando el resultado no es entero. El nivel de habilidad es entero en `1..nivel_habilidad_maximo` (catálogo estático, hoy 5).
- **Fase 7 (D11-D15):** los motivos de exclusión van en orden `ausente(Tipo)`, `certificacion_faltante(Cert)`, `certificacion_vencida(Cert)`, recorriendo los requisitos por nombre. El ranking es puntaje descendente, nivel descendente, carga ascendente e id ascendente, aplicando `sort/4` estable de menos a más significativo. Las salidas son planas: `candidato(Emp, Puntaje, H, C, D)`, `sugerencia(Tarea, Emp, Puntaje)` o `sin_candidato(Tarea)`. Las sugerencias son voraces, pliegan la carga simulada y no escriben; `confirmar_sugerencias/2` es atómica.
- **Fase 7 (punto 0):** `eliminar_tarea/1` borra también `requiere_cert(tarea(Id), _)` y `asignacion_tarea(Id, _)`; sin ello, un estado guardado con esos hechos no podía recargarse por referencias huérfanas.
- **Fase 8 (D1-D5):** la semana es cualquier fecha normalizada con `inicio_semana/2` y el mes es `periodo(Anio, Mes)` (D1). Las métricas son **solo lectura** (D3): lo único que se escribe son los parámetros de nómina, que **no se persisten**. Los agregados usan `sin_datos` cuando no hay población. La equidad usa la desviación estándar **poblacional** (divide entre N) sobre todos los empleados del ámbito, **incluidos los que tienen 0 horas** (D4, D5); media, varianza, mínimo y máximo se operan como racionales y solo se convierten a flotante al devolverlos (D2); la raíz es entera si el radicando es un cuadrado perfecto y flotante en otro caso.
- **Fase 8 (D6-D12):** la jornada es **global** (`jornada_semanal`, por defecto 40), no la del cargo: los auxiliares (máx. 36) nunca generan extras y el gerente (máx. 45) puede generar hasta 5. Las extras se deciden **por semana y en orden cronológico**, así que un turno puede quedar partido (D7); `factor_extra` es 1.5 (D9) y `recargo_nocturno` 0.25 (D8) se aplica a **todas** las horas de un turno nocturno y es **aditivo** con las extras. La nómina mensual recibe el coste de cada turno en el mes de su **fecha de inicio** (D11), sin recalcular extras al cortar el mes. Ausencias y tareas no se pagan (D10, D12).
- **Fase 8 (D13-D16):** el ausentismo usa rango inclusivo y `DiasPosibles` cuenta los pares (empleado, día) con ingreso previo (D13). La cobertura suma `min(Min, Cubiertos)` por celda, de modo que el exceso no compensa huecos (D14), y devuelve desglose por departamento y necesidades incompletas. `violaciones_evitadas_semana/2` delega en `violaciones_evitadas/3` con `Plan = []` y añade `total-Total` a las siete causas (D15). El consolidado tiene la forma estable `indicadores(Semana, Horas, Equidad, Nomina, Ausentismo, Cobertura, Violaciones)` (D16).
- **Fase 8 (desviación documentada):** el ejemplo de equidad del plan (`[36, 44]`, media 40, varianza 16, desviación 4) no es alcanzable con el catálogo de turnos de 8 h; las pruebas usan `[32, 40]`, con la misma varianza y desviación. Es el único cambio respecto a los ejemplos del plan. `indicadores_semana/2` tarda ≈1,3 ms (≈11 000 inferencias) sobre el seed con la semana completa planificada.
- **Limitaciones Fase 8:** la jornada es global y no por cargo (D6); las ausencias no descuentan horas ni nómina; el recargo nocturno se aplica al turno completo (no por horas dentro de la franja nocturna) y las tareas no se pagan; `nomina_mes/3` recorre todas las semanas con asignaciones del empleado, por lo que su coste crece con el historial. Los parámetros de nómina vuelven a sus valores por defecto al reiniciar (no se persisten).
- **Fase 9 (D1-D5):** Python es solo interfaz: no contiene reglas de negocio y **solo** llama a predicados `api_*/N` de `prolog/api.pl` (D1). Todas las funciones de la fachada **tienen éxito** y devuelven un diccionario `_{ok: true, datos: Datos}` o `_{ok: false, error: _{codigo, mensaje, detalle}}` (D2); los errores de negocio (antes `rrhh_error/1`) se traducen a ese contrato y los fallos técnicos se distinguen por `codigo`. `Datos` solo contiene listas, diccionarios, cadenas, enteros y flotantes: fechas, motivos, asignaciones y violaciones se **aplanan** en la fachada (D3). Las entradas llegan como texto (`AAAA-MM-DD`, `AAAA-MM`, ids) y la fachada valida **formato** y convierte, sin reimplementar reglas (D4). Los planes y sugerencias pendientes viven en hechos dinámicos de `api.pl` y **no se persisten**; confirmar o descartar los limpia (D5).
- **Fase 9 (D6-D8):** Janus 1.0.0 no convierte términos compuestos a Python, de ahí el aplanado total; además devuelve los booleanos Prolog como las cadenas `"true"`/`"false"`, que `puente.normalizar` reconvierte a `bool` de forma recursiva (D6). El puente fija `SWI_HOME_DIR` **antes** de importar `janus_swi` (en Windows, si no, el proceso aborta) y localiza SWI por variable de entorno, `PATH` o rutas habituales; el import es perezoso para poder probar el resto sin Prolog (D7). La consola inyecta entrada/salida (`Consola(cliente, entrada, salida)`), traduce los errores a mensajes en español, pide confirmación en operaciones destructivas y guarda el estado al salir (D8).
- **Fase 9 (rendimiento):** la planificación real de la semana de referencia (`2026-12-21`) con `clpfd` tarda ≈2,6 s y produce 42 asignaciones sin huecos; el plan se muestra como tabla semanal por departamento.
- **Limitaciones Fase 9:** la consola es de línea de comandos (sin interfaz gráfica); el plan pendiente y las sugerencias se pierden al cerrar la aplicación (no se persisten); los parámetros de desempeño, asignación y nómina vuelven a su valor por defecto al reiniciar; la planificación `clpfd` es *best effort* (hereda las limitaciones de la Fase 5); en Windows hace falta `SWI_HOME_DIR` si `swipl` no está en el `PATH`.
- **Fase 10 (bug corregido):** `guardar_base/1` calculaba el directorio con `file_directory_name/2`, que solo reconoce `/` como separador. Una ruta de Windows con `\` (la que entrega `Path.resolve()` de Python) devolvía `'.'` y, si `data/` no existía, el guardado fallaba con `existence_error(source_sink, ...)`. Ahora se normalizan los separadores antes de crear el directorio y hay una prueba de regresión (`crea_directorios_con_barras_invertidas`) que falla sin la corrección.
- **Fase 10 (D1-D6):** la cobertura se mide con `library(prolog_coverage)` y queda en **923/923 cláusulas (100 %)** (D1); los diez escenarios de demo se documentan en `docs/demo.md` y se automatizan en `tests/python/test_demo.py` con entrada/salida inyectadas (D2); `tests/test_aceptacion.pl` contiene una prueba por cada uno de los siete criterios de §9 y la matriz RF → predicados → pruebas está en `docs/diseno.md` (D3); `auditoria_fase5.patch` se retiró con `git rm` (D4); no se añadió CI (D5); el repositorio no incluye `LICENSE` ni menciones de licencia (D6). Resultado final: **845 pruebas Prolog** y **46 pruebas Python** en verde.

---

## 2. Requerimientos funcionales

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

## 3. Arquitectura propuesta

```
Recursos-Humanos/
├── README.md                    % presentación, instalación, uso, ejemplos y pruebas [implementado]
├── PLAN.md
├── .gitignore
├── prolog/
│   ├── main.pl                 % punto de entrada, carga módulos
│   ├── datos/
│   │   ├── empleados.pl        % hechos: empleado/6, cargo/4, depto/2
│   │   ├── turnos.pl           % hechos: turno/4, asignacion/3, disponibilidad/3, requiere_cert/2, cobertura_requerida/3, preferencia/3 [implementado]
│   │   ├── ausencias.pl        % hechos: ausencia/4, tipo_ausencia/1 [implementado]
│   │   ├── certificaciones.pl  % hechos: certificacion/3, umbral [implementado]
│   │   ├── tareas.pl           % hechos: tarea/6, prioridad_tarea/2, estado_tarea/1
│   │   ├── jerarquia.pl        % hechos: jefe_de/2, regla_aprobacion/3 [implementado]
│   │   ├── desempeno.pl        % hechos: puntuacion/3, parametro_desempeno/2 [implementado]
│   │   ├── asignacion_tareas.pl % hechos: habilidad/3, asignacion_tarea/2, parametro_asignacion/2 [implementado]
│   │   └── metricas.pl          % hechos: parametro_nomina/2 [implementado, no persistente]
│   ├── reglas/
│   │   ├── gestion.pl          % CRUD de empleados, cargos y tareas [implementado]
│   │   ├── jerarquia.pl        % recursión: superior/2, puede_aprobar/3 [implementado]
│   │   ├── fechas.pl           % dias_entre/3, sumar_dias/3, dia_semana/2, inicio_semana/2, meses_entre/3 [implementado]
│   │   ├── turnos.pl           % duración, intervalos, horas y CRUD [implementado]
│   │   ├── restricciones.pl    % descanso, límites semanales, disponibilidad [implementado]
│   │   ├── planificador.pl     % generación, verificación y replanificación de turnos [implementado]
│   │   ├── planificador_clp.pl % versión clpfd best effort (D14) [implementado]
│   │   ├── certificaciones.pl  % vigencia y alertas [implementado]
│   │   ├── ausencias.pl        % ausente/2, CRUD y alertas consolidadas [implementado]
│   │   ├── desempeno.pl        % puntuaciones, promedio/pendiente, clasificación, recomendaciones y evaluación [implementado]
│   │   ├── asignacion_tareas.pl % habilidades, carga, exclusiones, puntaje/ranking, mejor empleado y sugerencias [implementado]
│   │   └── metricas.pl         % horas/equidad, nómina, ausentismo, cobertura, violaciones e indicadores [implementado]
│   ├── api.pl                  % fachada api_*/N que Python llama vía Janus [implementado, Fase 9]
│   └── persistencia.pl         % guardar/cargar base dinámica [implementado]
├── python/
│   ├── consola.py              % menú principal y 9 submenús [implementado, Fase 9]
│   ├── puente.py               % envoltorio sobre janus_swi: arranque, query, errores y normalización [implementado]
│   ├── entrada.py              % validación de texto, números, fechas, períodos, opciones y confirmaciones [implementado]
│   ├── tablas.py               % tablas genéricas, plan semanal por departamento y listados [implementado]
│   └── requirements.txt        % janus-swi==1.0.0
├── tests/
│   ├── run_all.pl                 % ejecuta toda la suite [implementado]
│   ├── util.pl                    % sandbox de pruebas y ayudantes compartidos (asignaciones_actuales/1) [implementado]
│   ├── test_datos.pl              [implementado]
│   ├── test_gestion.pl            [implementado]
│   ├── test_jerarquia.pl          [implementado]
│   ├── test_fechas.pl             [implementado]
│   ├── test_certificaciones.pl    [implementado]
│   ├── test_ausencias.pl          [implementado]
│   ├── test_persistencia.pl       [implementado]
│   ├── test_turnos.pl             [implementado]
│   ├── test_restricciones.pl      [implementado]
│   ├── test_planificador.pl       [implementado]
│   ├── test_planificador_clp.pl   [implementado]
│   ├── test_desempeno.pl          [implementado]
│   ├── test_asignacion_tareas.pl  [implementado]
│   ├── test_metricas.pl           [implementado]
│   ├── test_aceptacion.pl         % una prueba por criterio de aceptación de §9 [implementado, 7 pruebas]
│   ├── test_cobertura.pl          % cláusulas no cubiertas y ramas defensivas [implementado, 30 pruebas]
│   ├── test_api.pl                % contrato de la fachada y los 9 grupos de API [implementado, 82 pruebas]
│   └── python/                    % pruebas de la consola, del puente y de la demo (unittest)
│       ├── __init__.py
│       ├── test_puente.py         % normalización, errores, arranque y planificación real [11 pruebas]
│       ├── test_consola.py        % menús, validación, errores y auditoría de arquitectura [25 pruebas]
│       └── test_demo.py           % los diez escenarios de demo con fechas fijas [10 pruebas]
└── docs/
    ├── PLAN_RESUMIDO.md           % plan versionado
    ├── demo.md                    % los 10 escenarios con salidas reales
    ├── cobertura.md               % informe de cobertura por archivo
    └── diseno.md                  % arquitectura, técnicas, decisiones y trazabilidad RF [implementado]
```

### Puente Python ↔ Prolog con Janus

**Janus** es la integración oficial de SWI-Prolog con Python. Se instala con:

```bash
pip install janus-swi
```

Requisitos: SWI-Prolog 9.x instalado y accesible (en Windows, que `swipl` esté en el `PATH`; si Python no encuentra `libswipl`, definir `SWI_HOME_DIR` con la carpeta de instalación de SWI-Prolog).

**Uso básico desde Python (`python/puente.py`):**

```python
import janus_swi as janus

janus.consult("prolog/main.pl")          # carga el programa Prolog

# La consola solo llama a la fachada api_*/N y recibe el contrato D2
r = janus.query_once("api_puede_asignarse(Emp, Fecha, Turno, Resp)",
                     {"Emp": "e1", "Fecha": "2026-12-01", "Turno": "noche"})
datos = r["Resp"]["datos"]
if datos["puede"]:
    print("Asignación válida")

# Los listados ya vienen aplanados como diccionarios
r = janus.query_once("api_listar_empleados(Resp)")
for fila in r["Resp"]["datos"]["empleados"]:
    print(fila["id"], fila["nombre"])
```

**Reglas de diseño para usar Janus bien:**
- Python **no** contiene reglas de negocio; solo llama a predicados de `prolog/api.pl`.
- `api.pl` expone predicados "fachada" que devuelven resultados simples (listas, diccionarios, números y cadenas), por ejemplo `api_alertas/2`, `api_puede_asignarse/4` o `api_ver_plan_semana/2`. Así se evita manejar términos Prolog complejos en Python.
- Conversión de tipos: enteros y flotantes pasan directamente, las listas Prolog son listas de Python, y átomos/cadenas llegan como `str`. Los términos compuestos (`turno(e1, lunes, noche)`) conviene aplanarlos en la fachada antes de devolverlos.
- Los predicados dinámicos (`assert`/`retract`) viven en el motor Prolog embebido: el estado persiste mientras el proceso Python esté activo; para conservarlo entre ejecuciones se usa `persistencia.pl` (guardar/cargar) al iniciar y al salir.
- Los errores de Prolog llegan como excepciones de Python (`janus.PrologError`); `puente.py` debe capturarlas y mostrar mensajes claros en consola.

### Cómo ejecutar la consola

Requisitos: SWI-Prolog 9.x y Python 3.10+. Instala la única dependencia Python:

```bash
pip install -r python/requirements.txt
```

En Windows, si `swipl` no está en el `PATH`, define `SWI_HOME_DIR` con la carpeta de instalación **antes** de arrancar (Janus aborta el proceso si no encuentra sus recursos):

```powershell
$env:SWI_HOME_DIR = "C:\Program Files\swipl"
```

Desde la raíz del repositorio:

```bash
python python/consola.py
```

La consola arranca el motor Prolog en el mismo proceso (Janus), carga `data/estado.pl` si existe y ofrece nueve submenús:

1. Empleados, cargos y departamentos
2. Jerarquía y aprobaciones
3. Certificaciones y ausencias
4. Turnos y restricciones
5. Planificador de turnos
6. Desempeño
7. Tareas y asignación inteligente
8. Métricas y nómina
9. Sistema y persistencia

`0` sale y guarda el estado. Las operaciones destructivas piden confirmación y los errores de negocio se muestran en español. El plan pendiente y las sugerencias se conservan solo mientras la aplicación está abierta.

Pruebas automatizadas:

```bash
# Suite Prolog completa (845 pruebas)
swipl -g run_tests -t halt tests/run_all.pl

# Pruebas de la consola, del puente y de la demo (46 pruebas)
python -m unittest discover -s tests/python
```

---

## 4. Modelo de datos (hechos principales)

```prolog
% empleado(Id, Nombre, Cargo, Depto, SalarioHora, FechaIngreso).   % FechaIngreso = date(A, M, D)  [implementado]
% cargo(Nombre, MaxHorasSemana, DescansoMinHoras, Nivel).          [implementado]
% depto(Nombre, JefeId).                                           [implementado]
% jefe_de(EmpleadoId, JefeId).                                      [implementado]
% turno(Nombre, HoraInicio, HoraFin, Nocturno).                    [implementado]
% cobertura_requerida(Depto, Turno, MinEmpleados).                   [implementado]
% asignacion(EmpleadoId, Fecha, Turno).                            [implementado]
% ausencia(EmpleadoId, Tipo, FechaInicio, FechaFin).                 [implementado]
% tipo_ausencia(Tipo).                                              [implementado]
% certificacion(EmpleadoId, Nombre, FechaVencimiento).              [implementado]
% umbral_alerta_certificacion(Dias).                                [implementado]
% requiere_cert(Turno_o_Tarea, Certificacion).                    [implementado]
% disponibilidad(EmpleadoId, DiaSemana, Turno).                    [implementado]
% preferencia(EmpleadoId, Turno, Peso).                            [implementado]
% tarea(Id, Descripcion, HabilidadReq, Horas, Prioridad, Estado).  [implementado]
% prioridad_tarea(Prioridad, Peso).  estado_tarea(Estado).        [implementado]
% habilidad(EmpleadoId, Habilidad, Nivel).                          [implementado]
% asignacion_tarea(TareaId, EmpleadoId).                            [implementado]
% puntuacion(EmpleadoId, Periodo, Valor).                          [implementado]
% parametro_desempeno(Nombre, Valor).                              [implementado]
% parametro_asignacion(Nombre, Valor).                             [implementado, no persistente]
% parametro_nomina(Nombre, Valor).                                 [implementado, no persistente]
% nivel_habilidad_maximo(Nivel).                                   [implementado, catálogo estático]
```

---

## 5. Pasos a seguir (fases)

### Fase 0: Preparación y commit inicial
- [x] 1. Instalar SWI-Prolog (≥ 9.x) y Python 3.10+; crear un entorno virtual e instalar Janus (`pip install janus-swi`). Verificar con `python -c "import janus_swi as j; print(j.query_once('X is 1+1'))"`.
- [x] 2. Clonar el repositorio y crear la estructura de carpetas.
- [x] 3. Añadir `README.md` y `.gitignore` (`.gitignore` ya versionado en el repo: ignora `data/`; falta el README). `PLAN.md` se versiona en la raíz del repositorio.
- [x] 4. Hacer el **commit inicial** y subirlo (ver sección 6).

### Fase 1: Base de conocimiento y CRUD
- [x] 1. Definir hechos de empleados, cargos, departamentos y tareas (`prolog/datos/empleados.pl`, `prolog/datos/tareas.pl`).
- [x] 2. Declarar predicados dinámicos (`:- dynamic`).
- [x] 3. Implementar `agregar_empleado/…`, `eliminar_empleado/1`, `modificar_…`, consultas (`prolog/reglas/gestion.pl`: empleados, cargos y tareas).
- [x] 4. Implementar persistencia (guardar/cargar) (`prolog/persistencia.pl`).
- [x] 5. Pruebas con `plunit` (`tests/test_datos.pl`, `test_gestion.pl`, `test_persistencia.pl`; todas con `tests/run_all.pl`).

### Fase 2: Jerarquía organizacional
- [x] 1. Modelar `jefe_de/2` y departamentos.
- [x] 2. Regla recursiva `superior(X, Y)` (cierre transitivo).
- [x] 3. `puede_aprobar(Aprobador, Solicitante, Tipo)` con reglas por tipo de solicitud y nivel.
- [x] 4. Evitar ciclos (lista de visitados).

### Fase 3: Certificaciones y ausencias
- [x] 1. Hechos de certificaciones con fecha de vencimiento y umbral configurable.
- [x] 2. Reglas: `certificacion_vigente/3`, `por_vencer/3` (≤ 30 días), `vencida/3`.
- [x] 3. Hechos y reglas de ausencias: `ausente(Emp, Fecha)` (rangos de fechas).
- [x] 4. Alertas consolidadas (`alertas_certificaciones/2` y `alertas_consolidadas/2`).

### Fase 4: Motor de reglas de restricciones
- [x] 1. `descanso_suficiente(Emp, Fecha, Turno)` (firma ampliada, D2).
- [x] 2. `dentro_limite_semanal(Emp, Semana, HorasNuevas)`.
- [x] 3. `disponible(Emp, Fecha, Turno)` (disponibilidad + ausencias + certificaciones).
- [x] 4. `puede_asignarse(Emp, Fecha, Turno)` que combina todo.
- [x] 5. `motivo_rechazo(Emp, Fecha, Turno, Motivo)` para explicar violaciones.
- [x] 6. Catálogo de turnos, CRUD de asignaciones/disponibilidad/requisitos, persistencia y cascada.

### Fase 5: Planificador de turnos
- [x] 1. Backtracking estricto (`planificar_backtracking/2`): plan completo o fallo, con orden cronológico, poda global de capacidades, heurística de flexibilidad y límite de inferencias.
- [x] 2. Versión `clpfd` (`planificar_clpfd/4`) *best effort*: minimiza huecos, luego el máximo de horas y por último maximiza preferencias; entrada pública `planificar_semana/3`.
- [x] 3. Criterios de optimización (D6): equidad de carga (máximo de horas) y preferencias como desempate.
- [x] 4. Replanificación atómica (`registrar_ausencia_y_replanificar/5`): retira solo las asignaciones afectadas y reasigna solo esos slots, semana por semana.
- [x] 5. Contador de violaciones evitadas (`violaciones_evitadas/3`), con las siete causas y la regla D8 del conflicto único del mismo día.
- [x] 6. Integración: `cobertura_requerida/3` y `preferencia/3` dinámicas, CRUD, persistencia y `eliminar_empleado/1` en cascada; pruebas `test_planificador.pl` (48) y `test_planificador_clp.pl` (17).
- [x] 7. Documentación de decisiones D1-D15 y tiempos medidos (ver `docs/PLAN_RESUMIDO.md`).
- [x] 8. Auditoría de las Fases 1–5: corrección de `cota_pref_slot/4`, `verificar_plan/2` y la poda previa del backtracking, pruebas de regresión y pruebas portables (415 en total; ver `docs/PLAN_RESUMIDO.md`).

**Riesgos conocidos de la Fase 5**
- Backtracking exponencial en el peor caso: la poda global y el límite de inferencias (2 000 000 por defecto) lo acotan, pero instancias mucho mayores pueden lanzar `planificacion_excedida/1`.
- La optimización `clpfd` es *best effort*: al agotar `limite_segundos` o el presupuesto de inferencias devuelve el mejor plan parcial válido, no necesariamente el óptimo.
- `call_with_time_limit/2` es fiable bajo `-g`/`run_tests`, pero no dispara en scripts con `:- initialization(main)` en este SWI-Prolog/Windows.
- Cargar un `data/estado.pl` anterior a la Fase 5 es válido, pero reemplaza toda la base y deja `cobertura_requerida/3` y `preferencia/3` vacías (no se recupera el seed).
- `violaciones_evitadas/3` puede contar varios `descanso_insuficiente` por celda si hay asignaciones conflictivas; no equivale al número de empleados afectados.
- Horas de `clpfd` en décimas con redondeo conservador (duraciones hacia arriba, máximos hacia abajo); pesos de preferencia limitados a `[-5, 5]`.

### Fase 6: Evaluación de desempeño — **Completada**
1. Hechos y CRUD de `puntuacion/3` y parámetros configurables (`parametro_desempeno/2`), con seed y cascada al eliminar empleados.
2. Reglas de clasificación (umbrales configurables como hechos) y `candidato_a_ascenso/2` con antigüedad y cargo superior.
3. Detección de tendencias en los últimos N períodos (recursión sobre listas, mínimos cuadrados y aritmética exacta).
4. Recomendaciones: capacitación, ascenso, plan de mejora, bonificación; evaluación consolidada `evaluacion/3`.
5. Pruebas con casos límite, aceptación del seed y persistencia (514 pruebas en total).

### Fase 7: Asignación inteligente de tareas — **Completada**
1. Hechos `habilidad/3`, `asignacion_tarea/2` y parámetros configurables (`parametro_asignacion/2`), con seed que reproduce los rankings del plan.
2. CRUD de habilidades y asignaciones; `carga_actual/2` con suma exacta de horas pendientes/en progreso.
3. `exclusion_tarea/4`, `motivos_exclusion/4` y `excluidos_tarea/3` (ausencias y certificaciones faltantes/vencidas, con motivos explicados).
4. `puntaje_tarea/4`, `ranking_tarea/3` y `mejor_empleado/4` con aritmética exacta y desempates estables (`sort/4`).
5. `sugerir_asignaciones/2` voraz con carga simulada y `confirmar_sugerencias/2` atómico.
6. Cascadas en `eliminar_empleado/1` y `eliminar_tarea/1`, persistencia, pruebas con límites y aceptación del seed (617 pruebas en total).

### Fase 8: Métricas y nómina — **Completada**
1. `horas_semana/3` (incluye empleados con 0 horas) y `equidad_semana/3` con desviación estándar poblacional y aritmética exacta.
2. Parámetros `parametro_nomina/2` (jornada global, factor de extra, recargo nocturno), no persistentes y validados.
3. `turnos_pagados/3`, `nomina_empleado/3`, `nomina_semana/3` y `nomina_mes/3` con extras por semana, recargo nocturno aditivo y reparto mensual por fecha de inicio.
4. `ausentismo/4` (rango inclusivo), `cobertura_semana/2` (sin sobrecobertura), `violaciones_evitadas_semana/2` e `indicadores_semana/2,3`.
5. Pruebas de parámetros, horas, equidad, nómina, ausentismo, cobertura, violaciones, consolidado, solo lectura y aceptación del seed (725 pruebas en total).

### Fase 9: Interfaz de consola en Python — **Completada**
1. [x] Crear `prolog/api.pl` con ~150 predicados fachada `api_*/N`, contrato de respuesta común (D2), aplanado de términos (D3) y planes/sugerencias pendientes en hechos dinámicos (D5); 82 pruebas en `tests/test_api.pl`.
2. [x] Implementar `puente.py` sobre `janus_swi`: arranque controlado, localización de SWI, `SWI_HOME_DIR`, import perezoso, `query_once`, captura de `rrhh_error`, `ErrorRRHH`/`ErrorPuente`, normalización de booleanos y cierre.
3. [x] Implementar `entrada.py` (texto, enteros, números, fechas, períodos, opciones y confirmaciones con E/S inyectada) y `tablas.py` (tablas genéricas, plan semanal por departamento, huecos, explicaciones y listados).
4. [x] Construir la consola con menú principal, nueve submenús, CRUD y consultas de todos los módulos, flujo de planificación (verificar/confirmar/descartar), replanificación atómica, tabla semanal, traducción de errores al español y confirmación de operaciones destructivas.
5. [x] Pruebas de la consola y del puente (36 con `unittest`): menús, validación, errores, auditoría de arquitectura (Python no contiene reglas de negocio) y planificación real de la semana de referencia (42 asignaciones, 0 huecos, ≈2,6 s).
6. [x] Documentar la ejecución, las decisiones D1-D8 y las limitaciones (ver arriba y `docs/PLAN_RESUMIDO.md`).

### Fase 10: Pruebas, documentación y entrega — **Completada**
1. [x] Cobertura de cláusulas con `library(prolog_coverage)`: **923/923 (100 %)**; informe en `docs/cobertura.md` y `tests/test_cobertura.pl` (30 pruebas) para las cláusulas que faltaban, sin cambiar reglas de negocio (D1).
2. [x] Diez escenarios de demostración con fechas fijas en `docs/demo.md`, automatizados en `tests/python/test_demo.py` con entrada/salida inyectadas (D2); siete pruebas de aceptación, una por criterio de §9, en `tests/test_aceptacion.pl`, y matriz RF → predicados → pruebas en `docs/diseno.md` (D3).
3. [x] Completar `README.md` (requisitos, instalación, uso, ejemplos de consultas verificados, persistencia, pruebas, estructura, limitaciones y créditos).
4. [x] Escribir `docs/diseno.md` (arquitectura por capas, contrato de la fachada, las diez técnicas declarativas con código real, decisiones por fase, trazabilidad RF → pruebas, resultados medidos y limitaciones).
5. [x] Revisión final: `auditoria_fase5.patch` retirado (D4), sin CI (D5) ni licencia (D6), bug de guardado con rutas de Windows corregido con prueba de regresión; **845 pruebas Prolog + 46 Python** en verde. El *tag* `v1.0` se crea tras la aprobación explícita del usuario.

---

## 6. Commit inicial (Git)

```bash
git clone https://github.com/Ramonconda/Recursos-Humanos.git
cd Recursos-Humanos

# Copiar PLAN.md a la raíz y crear la estructura
mkdir -p prolog/datos prolog/reglas python tests docs
touch prolog/datos/.gitkeep prolog/reglas/.gitkeep python/.gitkeep tests/.gitkeep docs/.gitkeep

git add .
git commit -m "chore: commit inicial con plan de trabajo y estructura del proyecto"
git branch -M main
git push -u origin main
```

Si el repositorio ya existe localmente y solo hay que enlazarlo:

```bash
git init
git remote add origin https://github.com/Ramonconda/Recursos-Humanos.git
git add .
git commit -m "chore: commit inicial con plan de trabajo y estructura del proyecto"
git branch -M main
git push -u origin main
```

### Convención de commits sugerida
`feat:` nueva funcionalidad · `fix:` corrección · `test:` pruebas · `docs:` documentación · `refactor:` reestructuración · `chore:` tareas de mantenimiento.

### Flujo de ramas sugerido
`main` estable, una rama por fase (`fase-2-jerarquia`, `fase-5-planificador`, …) y *merge* al terminar cada una.

---

## 7. Cronograma orientativo

| Fase | Contenido | Estimación |
|---|---|---|
| 0 | Preparación y commit inicial | 0,5 día |
| 1 | Base de conocimiento y CRUD | 2 días |
| 2 | Jerarquía | 1 día |
| 3 | Certificaciones y ausencias | 1,5 días |
| 4 | Restricciones | 2 días |
| 5 | Planificador | 4 días |
| 6 | Desempeño | 2 días |
| 7 | Asignación de tareas | 1,5 días |
| 8 | Métricas y nómina | 2 días |
| 9 | Interfaz Python | 2 días |
| 10 | Pruebas y entrega | 2 días |

---

## 8. Riesgos y mitigación

| Riesgo | Mitigación |
|---|---|
| Explosión combinatoria en el planificador | Usar `clpfd`, heurísticas de etiquetado y planificar por semana |
| Instalación de Janus (versión de SWI-Prolog, `PATH`, `libswipl`) | Probar la integración en la Fase 0; documentar pasos en el README; plan B: ejecutar `swipl` por subproceso |
| Conversión de tipos Prolog ↔ Python | Fachada `api.pl` que devuelva solo listas, números y cadenas |
| Manejo de fechas | Usar `date_time_stamp/2` y `format_time/3` de SWI-Prolog |
| Reglas contradictorias | Pruebas con casos límite y `motivo_rechazo/4` |

---

## 9. Criterios de aceptación

- El planificador genera un plan semanal sin violar descansos, límites, ausencias ni certificaciones.
- Al registrar una ausencia, se replanifica solo lo necesario.
- Las alertas de certificaciones a 30 días funcionan correctamente.
- Las reglas de jerarquía resuelven aprobaciones a cualquier profundidad.
- Las clasificaciones y recomendaciones son consistentes con los umbrales definidos.
- Las métricas y la nómina coinciden con cálculos manuales de prueba.
- Toda la lógica está en Prolog; Python solo gestiona la interfaz.
