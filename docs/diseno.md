# Diseño del sistema de Recursos Humanos

Documento de diseño de la entrega v1.0. Explica la arquitectura, las técnicas
declarativas empleadas (con fragmentos reales), las decisiones de diseño, la
trazabilidad de los requerimientos funcionales, los resultados medidos y las
limitaciones conocidas.

Todo lo que aparece aquí se comprobó sobre el código de la rama
`fase-10-entrega` el **2026-12-09** con SWI-Prolog 9.2.9, Python 3.11.9 y
`janus-swi==1.0.0`. Los nombres de predicado y las cifras se verificaron con
`grep` y ejecutando el sistema, no copiando el plan.

---

## 1. Arquitectura

El sistema tiene cinco capas. Python es **solo interfaz**: no contiene reglas de
negocio y únicamente llama a la fachada `api_*/N`.

```text
┌──────────────────────────────────────────────────────────────┐
│ consola.py   menús, tablas.py, entrada.py                    │  Presentación
│ (validación de formato, textos y tablas; sin reglas)         │  (Python)
└───────────────────────────┬──────────────────────────────────┘
                            │  puente.llamar("api_...", args)
┌───────────────────────────▼──────────────────────────────────┐
│ puente.py   iniciar / llamar / cerrar                        │  Puente
│ Janus en el mismo proceso; normaliza booleanos y errores     │  (Python)
└───────────────────────────┬──────────────────────────────────┘
                            │  janus.query_once("api_...(A0, R)")
┌───────────────────────────▼──────────────────────────────────┐
│ api.pl   fachada api_*/N                                     │  Contrato
│ toda consulta devuelve {ok: true, datos: D} o {ok: false,    │  (Prolog)
│ error: {codigo, mensaje, detalle}}; nunca lanza al puente    │
└───────────────────────────┬──────────────────────────────────┘
                            │  llamadas Prolog
┌───────────────────────────▼──────────────────────────────────┐
│ reglas/   gestion, jerarquia, fechas, certificaciones,       │  Dominio
│ ausencias, turnos, restricciones, planificador,              │  (Prolog)
│ planificador_clp, desempeno, asignacion_tareas, metricas     │
└───────────────────────────┬──────────────────────────────────┘
                            │  hechos dinámicos
┌───────────────────────────▼──────────────────────────────────┐
│ datos/   hechos del seed (empleados, turnos, tareas, ...)    │  Datos
│ data/estado.pl   estado persistido (ignorado por Git)        │  (Prolog)
└──────────────────────────────────────────────────────────────┘
```

### Contrato de la fachada

`prolog/api.pl` envuelve cada operación con `api_h_ejecutar/3`:

```prolog
api_h_ejecutar(Meta, Datos, Resp) :-
    catch(api_h_intentar(Meta, Datos, Resp), Error, api_h_error(Error, Resp)).

api_h_intentar(Meta, Datos, Resp) :-
    (   call(Meta)
    ->  Resp = _{ok: true, datos: Datos}
    ;   Resp = _{ok: false, error: _{codigo: 'sin_resultado', ...}}
    ).
```

- **Éxito:** `_{ok: true, datos: Datos}`.
- **Error de negocio:** `rrhh_error(Motivo)` se traduce a
  `_{ok: false, error: _{codigo: Codigo, mensaje: Texto, detalle: Texto}}`,
  donde `Codigo` es el functor del motivo (`id_duplicado`, `empleado_inexistente`,
  `asignacion_rechazada`, ...).
- **Error técnico:** `codigo: 'error_interno'` y el detalle de la excepción.
- **Sin soluciones:** `codigo: 'sin_resultado'`.

`puente.llamar/2..N` devuelve el campo `datos` y lanza `puente.ErrorRRHH` con
código, mensaje y detalle cuando `ok` es `false`. `puente.normalizar/1`
reconvierte de forma recursiva las cadenas `"true"`/`"false"` que Janus entrega
como texto. `Datos` solo contiene listas, diccionarios, cadenas, enteros y
flotantes: fechas, motivos y términos compuestos se aplanan en la fachada.

---

## 2. Técnicas declarativas

Se recorren las diez técnicas de la tabla «Objetivo declarativo» de `PLAN.md`.
En cada una se indica **dónde se usa** (archivo y predicado reales), **por qué
es adecuada** y un **fragmento de código**.

### 2.1 Hechos y base de conocimiento

**Dónde:** `prolog/datos/turnos.pl` (`turno/4`), `prolog/datos/empleados.pl`
(`empleado/6`, `cargo/4`, `depto/2`), y el resto de `prolog/datos/`.

**Por qué:** el catálogo de turnos y la plantilla son datos declarativos que se
consultan por unificación, sin `if` ni estructuras externas.

```prolog
turno(manana,  6, 14, no).
turno(tarde,  14, 22, no).
turno(noche,  22,  6, si).

empleado(e01, 'Laura Mendez', gerente, administracion, 28.0, date(2018, 3, 12)).
```

### 2.2 Reglas y unificación

**Dónde:** `prolog/reglas/desempeno.pl` (`clasificacion_base/2`,
`recomendaciones/3`).

**Por qué:** la clasificación es una regla sobre el promedio exacto; la
unificación enlaza el umbral y la clase sin comparaciones imperativas.

```prolog
clasificacion_base(Emp, Clase) :-
    validar_empleado(Emp),
    promedio_exacto(Emp, Promedio),
    parametro(umbral_alto, Alto0),
    parametro(umbral_riesgo, Riesgo0),
    Alto is rationalize(Alto0),
    Riesgo is rationalize(Riesgo0),
    (   Promedio >= Alto
    ->  Clase = alto_desempeno
    ;   Promedio < Riesgo
    ->  Clase = en_riesgo
    ;   Clase = desempeno_estable
    ).
```

`recomendaciones/3` combina reglas independientes (`ascenso/1`,
`bonificacion/1`, `capacitacion/1`, `plan_mejora/1`) y las ordena por tipo.

### 2.3 Recursión

**Dónde:** `prolog/reglas/jerarquia.pl` (`superior/2`, `superior_desde/3`,
`puede_aprobar/3`) y `prolog/reglas/desempeno.pl` (`sumas_pendiente/9`).

**Por qué:** la jerarquía es un árbol de profundidad arbitraria. La recursión
recorre `jefe_de/2` con una lista de visitados para cortar ciclos.

```prolog
superior(Superior, Empleado) :-
    jefe_de(Empleado, Jefe),
    superior_desde(Jefe, [Empleado], Superior).

superior_desde(Jefe, Visitados, Jefe) :-
    \+ memberchk(Jefe, Visitados).
superior_desde(Jefe, Visitados, Superior) :-
    \+ memberchk(Jefe, Visitados),
    jefe_de(Jefe, Siguiente),
    superior_desde(Siguiente, [Jefe|Visitados], Superior).
```

`puede_aprobar/3` reutiliza `superior/2` para alcances de tipo «cadena» y añade
el nivel mínimo del cargo. Las tendencias usan recursión sobre la lista de
puntuaciones (`sumas_pendiente/9`).

### 2.4 Backtracking

**Dónde:** `prolog/reglas/planificador.pl` (`planificar_backtracking/3`,
`resolver_plazas/4`).

**Por qué:** resolver una plaza es elegir un candidato y deshacer la elección si
el resto no tiene solución. Prolog implementa ese «probar y retroceder» de forma
nativa; no hace falta gestionar pilas ni índices.

```prolog
resolver_plazas(Plazas, Semana, Acumuladas, Plan) :-
    pares_candidatos(Plazas, Pares),
    poda_global(Pares, Semana),
    Pares = [Plaza-Candidatos|RestoPares],
    Candidatos = [_|_],
    Plaza = plaza(_, Fecha, Turno),
    plazas_de_pares(RestoPares, RestoPlazas),
    ordenar_por_flexibilidad(Candidatos, RestoPares, Ordenados),
    member(Emp, Ordenados),
    Asignacion = asignacion(Emp, Fecha, Turno),
    assertz(Asignacion),
    (   resolver_plazas(RestoPlazas, Semana, [Asignacion|Acumuladas], Plan)
    ->  true
    ;   retract(Asignacion),
        fail
    ).
```

La heurística `ordenar_por_flexibilidad/3` prueba primero a quien tiene menos
plazas compatibles restantes. La alternativa `clpfd` se describe en 2.5.

### 2.5 Restricciones (`clpfd`)

**Dónde:** `prolog/reglas/planificador_clp.pl` (`planificar_clpfd/4`,
`equidad_bajo/5`, `preferencia_sobre/6`).

**Por qué:** el plan semanal es un problema de restricciones sobre variables
enteras (una por celda). `clpfd` declara las restricciones de cobertura,
descanso, límite semanal y equidad, y deja la búsqueda al motor.

```prolog
equidad_bajo(Semana, Slots, OptHuecos, Cota, testigo(H, M, P)) :-
    construir_modelo(Semana, Slots, _Celdas, Vars,
                     TotalHuecos, MaxHoras, TotalPref),
    TotalHuecos #= OptHuecos,
    MaxHoras #=< Cota,
    once(labeling([ff, down], Vars)),
    H = TotalHuecos,
    M = MaxHoras,
    P = TotalPref.
```

La optimización es **lexicográfica** (huecos, después máximo de horas, después
preferencias) y se resuelve con **búsqueda binaria sobre cotas de
satisfacibilidad** con **testigos**. Se descartó `branch-and-bound` porque la
simetría entre empleados equivalentes impedía terminarlo; con testigos, la cota
óptima que se fija al final siempre corresponde a una solución alcanzable. Si se
agota el presupuesto de inferencias, devuelve el mejor plan factible encontrado
(*best effort*, D14 de la Fase 5).

### 2.6 Predicados de segundo orden

**Dónde:** `prolog/reglas/metricas.pl` (`horas_semana/3`, `equidad_semana/3`,
`nomina_semana/3`), `prolog/reglas/desempeno.pl` (`setof/3` en
`recomendaciones/3`) y `prolog/reglas/planificador.pl` (`aggregate_all/3`).

**Por qué:** las métricas necesitan «todas las soluciones» y no una a una;
`findall`/`setof`/`aggregate_all` evitan recursiones manuales y preservan el
orden o eliminan duplicados cuando corresponde.

```prolog
horas_semana(Semana0, Opciones, Horas) :-
    validar_semana_metrica(Semana0, Semana),
    empleados_ambito(Opciones, Empleados),
    findall(horas(Emp, H),
            ( member(Emp, Empleados),
              horas_asignadas(Emp, Semana, H) ),
            Horas).
```

`equidad_semana/3` reutiliza `horas_semana/3` y calcula media, varianza y
desviación con aritmética exacta. `aggregate_all(count, ...)` se usa para
resúmenes y conteos.

### 2.7 Negación por fallo

**Dónde:** `prolog/reglas/restricciones.pl` (`disponible/3`,
`puede_asignarse/3`, `dentro_limite_semanal/3`) y `prolog/reglas/turnos.pl`
(`agregar_disponibilidad/3`).

**Por qué:** la ausencia de un hecho (`disponibilidad/3`, `certificacion/3`) es
una condición negativa del mundo cerrado; `\+` la expresa directamente.

```prolog
disponible(Emp, Fecha, Turno) :-
    validar_consulta(Emp, Fecha, Turno),
    \+ (   violacion_ausencia(Emp, Fecha, Turno, _)
       ;   violacion_disponibilidad(Emp, Fecha, Turno, _)
       ;   violacion_certificacion(Emp, Fecha, Turno, _)
       ).
```

La semántica es **abierta**: sin filas de disponibilidad el empleado está
disponible siempre; con filas, solo los pares declarados.

### 2.8 Listas y `foldl`/`maplist`

**Dónde:** `prolog/persistencia.pl` (`foldl(agregar_termino, ...)`),
`prolog/reglas/planificador.pl` (`maplist(necesidad_a_slot, ...)`) y
`prolog/reglas/desempeno.pl` (recursión sobre listas en `sumas_pendiente/9`).

**Por qué:** las horas, los promedios y los planes son listas; `foldl`/`maplist`
expresan el recorrido sin índices ni bucles.

```prolog
clasificar(Terminos, Base) :-
    findall(Nombre/Aridad, predicado_persistente(Nombre/Aridad), Predicados),
    maplist(grupo_vacio, Predicados, Base0),
    foldl(agregar_termino, Terminos, Base0, Base).
```

`maplist/2..N` se usa para convertir necesidades en slots, aplicar
`assertz/1` a un plan ya validado y contar causas.

### 2.9 Base de datos dinámica

**Dónde:** `prolog/reglas/gestion.pl` (`agregar_empleado/6`,
`modificar_empleado/3`, `eliminar_empleado/1`), `prolog/reglas/turnos.pl` y
`prolog/reglas/asignacion_tareas.pl`.

**Por qué:** el CRUD necesita mutar hechos en tiempo de ejecución. Se declara
`:- dynamic` para cada predicado persistente y se usa `assertz/1`/`retract/1`
con validación previa; si la validación falla se lanza `rrhh_error/1` **antes**
de tocar la base.

```prolog
agregar_empleado(Id, Nombre, Cargo, Depto, Salario, Fecha) :-
    validar_alta_empleado(Id, Nombre, Cargo, Depto, Salario, Fecha),
    assertz(empleado(Id, Nombre, Cargo, Depto, Salario, Fecha)).
```

`eliminar_empleado/1` borra en cascada jerarquía, certificaciones, ausencias,
asignaciones, disponibilidad, preferencias, puntuaciones, habilidades y
asignaciones de tarea.

### 2.10 Persistencia en archivo de hechos

**Dónde:** `prolog/persistencia.pl` (`guardar_base/1`, `cargar_base/1`,
`iniciar_base/0`).

**Por qué:** el estado son hechos Prolog; guardarlos con `portray_clause/2`
produce un archivo legible y recargable sin formato intermedio. El guardado es
**atómico** (temporal + `rename_file/2`) y la carga **valida todo** antes de
reemplazar la base: sintaxis, términos conocidos, claves únicas, referencias,
rangos y solapamientos.

```prolog
guardar_base(Archivo) :-
    normalizar_separadores(Archivo, Ruta),
    file_directory_name(Ruta, Directorio),
    make_directory_path(Directorio),
    atom_concat(Archivo, '.tmp', Temporal),
    catch(
        setup_call_cleanup(
            open(Temporal, write, Salida, [encoding(utf8)]),
            escribir_base(Salida),
            close(Salida)),
        Error,
        ( catch(delete_file(Temporal), _, true), throw(Error) )),
    rename_file(Temporal, Archivo).
```

`normalizar_separadores/2` se añadió en la Fase 10: `file_directory_name/2`
solo reconoce `/`, y `Path.resolve()` de Python entrega las rutas de Windows con
`\`. Sin la normalización, un `data/` inexistente hacía fallar el guardado con
`existence_error(source_sink, ...)`.

No se persisten los parámetros de desempeño, asignación ni nómina, ni el plan o
las sugerencias pendientes. Al arrancar, `iniciar_base/0` carga el archivo si
existe; si no, quedan los hechos del seed.

---

## 3. Decisiones de diseño

Resumen por fase. El detalle y la justificación completa están en `PLAN.md`
(apartado «Estado de avance»); aquí solo se referencian.

| Fase | Decisiones clave |
|---|---|
| 1–2 | Hechos dinámicos con clave natural, fechas `date(A, M, D)`, ids átomo, validación antes de escribir, borrado en cascada y persistencia temprana. |
| 3 | La fecha de referencia es siempre un parámetro; `ausencia/4` inclusiva y sin solapamientos; umbral de alerta configurable. |
| 4 | `violacion/4` es la **fuente única de verdad**; `puede_asignarse/3` y `motivos_rechazo/4` se derivan de ella. Motivos planos y orden estable. |
| 5 | Planificador **puro** (no escribe asignaciones), lo ya asignado es fijo, cobertura exacta; optimización lexicográfica; `clpfd` con búsqueda binaria y testigos; replanificación atómica. |
| 6 | Ventana de las últimas N puntuaciones registradas; aritmética exacta (`rationalize/1`, `rdiv`); parámetros no persistentes; candidato a ascenso con todas las condiciones a la vez. |
| 7 | Puntaje racional con pesos configurables; ranking estable con `sort/4`; exclusión por ausencia/certificación; sugerencias voraces que no escriben hasta confirmar. |
| 8 | Semana normalizada al lunes; métricas de solo lectura; jornada global; extras por semana y en orden cronológico; noches con recargo sobre el turno completo. |
| 9 | Python solo interfaz; fachada con contrato `ok`/`datos`/`error`; aplanado total de términos; booleanos normalizados; `SWI_HOME_DIR` antes de importar Janus. |
| 10 | Cobertura con `library(prolog_coverage)` (D1); demos documentadas y automatizadas (D2); una prueba por criterio de aceptación (D3); parche de auditoría retirado (D4); CI opcional no implementada (D5); sin licencia (D6). |

Las decisiones transversales más importantes:

- **`violacion/4` como fuente única de verdad** (Fase 4, D1): evita que la
  explicación y la decisión discrepen.
- **Planificador puro** (Fase 5, D1–D5): planificar no modifica la base; la
  confirmación es un paso separado y explícito.
- **Aritmética exacta** (Fases 6–8): promedios, varianzas y nómina se calculan
  con racionales y solo se convierten a flotante al devolver.
- **Parámetros no persistentes** (Fases 6–9): los umbrales y pesos vuelven a su
  valor por defecto al reiniciar el proceso; el estado persistido son solo los
  hechos del dominio.
- **Python sin reglas de negocio** (Fase 9, D1): la consola valida formato,
  presenta tablas y traduce errores; toda decisión vive en Prolog.

---

## 4. Matriz de trazabilidad RF → predicados → pruebas

Cada fila se comprobó con `grep` en `prolog/` y con la suite correspondiente.
La fachada `api_*` de `prolog/api.pl` es la vía que usa la consola.

| RF | Predicados principales | Fachada | Pruebas |
|---|---|---|---|
| RF-01.1 Empleados | `empleado/6`, `agregar_empleado/6`, `modificar_empleado/3`, `eliminar_empleado/1` | `api_listar_empleados`, `api_ver_empleado`, `api_agregar_empleado`, `api_modificar_empleado`, `api_eliminar_empleado` | `test_gestion.pl`, `test_api.pl`, `test_aceptacion.pl` |
| RF-01.2 Cargos | `cargo/4`, `agregar_cargo/4`, `modificar_cargo/4`, `eliminar_cargo/1` | `api_listar_cargos`, `api_agregar_cargo`, `api_modificar_cargo`, `api_eliminar_cargo` | `test_gestion.pl`, `test_api.pl` |
| RF-01.3 Tareas | `tarea/6`, `agregar_tarea/5`, `modificar_tarea/3`, `eliminar_tarea/1` | `api_listar_tareas`, `api_agregar_tarea`, `api_modificar_tarea`, `api_eliminar_tarea` | `test_gestion.pl`, `test_api.pl` |
| RF-01.4 Puntuaciones | `puntuacion/3`, `registrar_puntuacion/3`, `modificar_puntuacion/3`, `eliminar_puntuacion/2` | `api_puntuaciones`, `api_registrar_puntuacion`, `api_modificar_puntuacion`, `api_eliminar_puntuacion` | `test_desempeno.pl`, `test_api.pl` |
| RF-02.1 Turnos | `turno/4` | `api_catalogo_turnos` | `test_turnos.pl` |
| RF-02.2 Plan semanal | `planificar_semana/3`, `planificar_clpfd/4`, `verificar_plan/2`, `confirmar_plan/1` | `api_planificar_semana`, `api_confirmar_plan_pendiente`, `api_ver_plan_semana` | `test_planificador.pl`, `test_planificador_clp.pl`, `test_aceptacion.pl` |
| RF-02.3 Descanso mínimo | `descanso_suficiente/3`, `violacion/4` | `api_puede_asignarse`, `api_motivos_rechazo` | `test_restricciones.pl` |
| RF-02.4 Límite semanal | `dentro_limite_semanal/3`, `horas_asignadas/3` | `api_puede_asignarse`, `api_horas_semana` | `test_restricciones.pl`, `test_metricas.pl` |
| RF-02.5 Ausencias, disponibilidad y preferencias | `ausente/3`, `disponible/3`, `preferencia/3` | `api_catalogo_turnos`, `api_disponibilidad`, `api_preferencias` | `test_restricciones.pl`, `test_turnos.pl`, `test_ausencias.pl` |
| RF-02.6 Replanificación | `registrar_ausencia_y_replanificar/5` | `api_registrar_ausencia_y_replanificar` | `test_planificador.pl`, `test_demo.py` |
| RF-02.7 Explicar rechazos | `violacion/4`, `motivo_rechazo/4`, `motivos_rechazo/4` | `api_motivos_rechazo` | `test_restricciones.pl`, `test_api.pl` |
| RF-03.1 Certificaciones y alertas | `certificacion/3`, `vencida/3`, `por_vencer/3`, `alertas_certificaciones/2` | `api_alertas`, `api_listar_certificaciones` | `test_certificaciones.pl`, `test_aceptacion.pl` |
| RF-03.2 Certificación exigida | `requiere_cert/2`, `certificacion_vigente/3`, `disponible/3` | `api_puede_asignarse` | `test_certificaciones.pl`, `test_restricciones.pl` |
| RF-03.3 Ausencias | `ausencia/4`, `ausente/2`, `ausente/3`, `agregar_ausencia/4` | `api_listar_ausencias`, `api_agregar_ausencia` | `test_ausencias.pl`, `test_api.pl` |
| RF-03.4 Jerarquía y aprobaciones | `jefe_de/2`, `superior/2`, `puede_aprobar/3`, `quien_puede_aprobar/3` | `api_cadena_de_mando`, `api_puede_aprobar`, `api_quien_puede_aprobar` | `test_jerarquia.pl`, `test_aceptacion.pl` |
| RF-03.5 Disponibilidad y preferencias | `agregar_disponibilidad/3`, `establecer_preferencia/3` | `api_agregar_disponibilidad`, `api_establecer_preferencia` | `test_turnos.pl` |
| RF-04.1 Clasificación | `clasificacion/3`, `clasificacion_base/2`, `evaluacion/3` | `api_evaluacion`, `api_candidato_a_ascenso` | `test_desempeno.pl`, `test_aceptacion.pl` |
| RF-04.2 Recomendaciones | `recomendaciones/3`, `recomendacion_/3` | `api_recomendaciones` | `test_desempeno.pl` |
| RF-04.3 Tendencias | `tendencia/2`, `tendencia/3`, `pendiente_de_valores/2` | `api_evaluacion` | `test_desempeno.pl` |
| RF-04.4 Asignación inteligente | `ranking_tarea/3`, `mejor_empleado/3`, `sugerir_asignaciones/2`, `confirmar_sugerencias/2` | `api_ranking_tarea`, `api_mejor_empleado`, `api_sugerir_asignaciones`, `api_confirmar_sugerencias` | `test_asignacion_tareas.pl`, `test_api.pl` |
| RF-05.1 Equidad | `horas_semana/3`, `equidad_semana/3` | `api_horas_semana`, `api_equidad_semana` | `test_metricas.pl`, `test_aceptacion.pl` |
| RF-05.2 Nómina | `nomina_empleado/3`, `nomina_semana/3`, `nomina_mes/3` | `api_nomina_empleado`, `api_nomina_semana`, `api_nomina_mes` | `test_metricas.pl`, `test_aceptacion.pl` |
| RF-05.3 Indicadores | `ausentismo/4`, `cobertura_semana/2`, `violaciones_evitadas/3`, `indicadores_semana/2` | `api_ausentismo`, `api_cobertura_semana`, `api_violaciones_evitadas`, `api_indicadores_semana` | `test_metricas.pl`, `test_aceptacion.pl` |
| RF-06.1 Consola y Janus | `api_*/N`, `puente.iniciar/llamar/cerrar`, `Consola` | `api_*` | `test_consola.py`, `test_puente.py`, `test_demo.py` |
| RF-06.2 Persistencia | `guardar_base/1`, `cargar_base/1`, `iniciar_base/0` | `api_guardar`, `api_cargar`, `api_ruta_estado`, `api_fijar_ruta_estado` | `test_persistencia.pl`, `test_api.pl` |
| RF-06.3 Datos de ejemplo | hechos de `prolog/datos/*.pl` | `api_resumen` | `test_datos.pl`, `test_aceptacion.pl` |

### Criterios de aceptación (§9 de `PLAN.md`)

`tests/test_aceptacion.pl` contiene exactamente **7 pruebas**, una por criterio:

| Criterio de §9 | Prueba en `tests/test_aceptacion.pl` |
|---|---|
| El planificador genera un plan semanal sin violar descansos, límites, ausencias ni certificaciones. | `plan_semanal_sin_violaciones` |
| Al registrar una ausencia, se replanifica solo lo necesario. | `replanificacion_solo_lo_necesario` |
| Las alertas de certificaciones a 30 días funcionan correctamente. | `alertas_de_certificaciones_a_30_dias` |
| Las reglas de jerarquía resuelven aprobaciones a cualquier profundidad. | `aprobaciones_a_cualquier_profundidad` |
| Las clasificaciones y recomendaciones son consistentes con los umbrales definidos. | `clasificaciones_y_recomendaciones_consistentes` |
| Las métricas y la nómina coinciden con cálculos manuales de prueba. | `metricas_y_nomina_coinciden_con_calculo_manual` |
| Toda la lógica está en Prolog; Python solo gestiona la interfaz. | `logica_en_prolog_python_solo_interfaz` |

La correspondencia con la demostración está en `docs/demo.md`.

---

## 5. Resultados medidos

Mediciones del **2026-12-09** en el equipo de referencia (Windows, SWI-Prolog
9.2.9, Python 3.11.9). Los tiempos son de CPU y pueden variar entre equipos.

### Tiempos

| Operación | Comando / predicado | Tiempo | Inferencias |
|---|---|---:|---:|
| Planificación con backtracking | `planificar_backtracking(date(2026,12,21), _)` | **0,141 s** | 1 538 277 |
| Planificación con `clpfd` | `planificar_semana(date(2026,12,21), Plan, Huecos)` | **2,641 s** | 47 844 460 |
| Indicadores de la semana | `indicadores_semana/2` sobre el plan confirmado | **1,41 ms** | 11 093 |

El plan de `clpfd` produce **42 asignaciones y 0 huecos** en la semana del
`2026-12-21`. La nómina semanal de esa semana es **5895** y la cobertura es
**42/42 (100 %)**; ambos valores se comprobaron también en
`tests/test_aceptacion.pl`.

Comando usado para los tiempos (script temporal, sin tocar `data/estado.pl`):
`planificar_backtracking/2`, `planificar_semana/3`, `confirmar_plan/1` y
`statistics/2` de SWI-Prolog.

### Tamaño

| Componente | Archivos | Líneas |
|---|---:|---:|
| `prolog/` (código y datos) | 24 | 6 141 |
| `python/` (interfaz) | 4 | 1 794 |
| `tests/` Prolog (17 pruebas + `run_all.pl` + `util.pl`) | 19 | 5 368 |
| `tests/python/` (3 pruebas + `__init__.py`) | 4 | 790 |
| **Total** | **51** | **14 093** |

Las líneas incluyen comentarios y líneas en blanco.

### Pruebas y cobertura

- Suite Prolog: **845 pruebas**, 0 fallos (≈24 s).
- Suite Python: **46 pruebas**, 0 fallos (≈13 s), incluidas las 10 de demo.
- Cobertura de cláusulas: **923/923 (100 %)**, medida con
  `library(prolog_coverage)`; el informe por archivo está en
  `docs/cobertura.md`.
- Escenarios de demostración: **10**, documentados en `docs/demo.md` y
  automatizados en `tests/python/test_demo.py`.

---

## 6. Limitaciones y trabajo futuro

Limitaciones vigentes (heredadas de las fases 5, 8 y 9):

- **Jornada global**: la jornada semanal (40 h por defecto) no es por cargo; los
  auxiliares (máx. 36) nunca generan extras y el gerente (máx. 45) puede generar
  hasta 5.
- **Recargo nocturno completo**: se aplica a todas las horas del turno de noche,
  no solo a las que caen dentro de la franja nocturna; es aditivo con las extras.
- **`clpfd` *best effort***: si se agota el presupuesto de inferencias devuelve
  el mejor plan factible encontrado, no necesariamente el óptimo global.
- **`call_with_time_limit/2` en scripts**: en Windows, dentro de un script con
  `initialization(main)`, la interrupción puede no ser fiable; las pruebas lo
  usan como cota de seguridad y no imponen umbrales estrictos de tiempo.
- **Estado pendiente no persistente**: el plan pendiente y las sugerencias se
  pierden al cerrar la aplicación; los parámetros de desempeño, asignación y
  nómina vuelven a su valor por defecto al reiniciar el proceso.
- **Consola solo de texto**: no hay interfaz gráfica ni web, autenticación ni
  empaquetado como paquete `pip`.
- **Ausencias y tareas no se pagan**: la nómina solo considera turnos; las
  ausencias no descuentan horas y las tareas asignadas no generan coste.

Trabajo futuro posible: persistir el plan pendiente y los parámetros, añadir una
jornada por cargo, calcular el recargo nocturno por tramos y ofrecer una
interfaz web sobre la misma fachada `api_*`.
