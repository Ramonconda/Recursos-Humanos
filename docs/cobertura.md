# Cobertura de pruebas Prolog

**Fecha de medición:** 2026-12-09
**SWI-Prolog:** 9.2.9 (x64-win64)
**Suite ejecutada:** `tests/run_all.pl` (**845 pruebas**)
**Herramienta:** `library(prolog_coverage)` (SWI-Prolog 9.2)

## Comando exacto

Desde la raíz del repositorio:

```bash
swipl -q -g "set_prolog_flag(encoding,utf8),
             use_module(library(prolog_coverage)),
             consult('tests/run_all.pl'),
             coverage(run_tests, [dir('cov'), roots(['prolog']), ext('.cov'),
                                  color(false), show(true)]),
             halt"
```

El comando genera los archivos anotados en `cov/` (no se versionan) y escribe el
resumen por archivo en la salida estándar. La cobertura es **por cláusula**: una
cláusula cuenta como cubierta si al menos una llamada la ha ejecutado.

## Resultado por archivo

| Archivo | Cláusulas | Cubiertas | % cobertura |
|---|---:|---:|---:|
| `prolog/datos/tareas.pl` | 6 | 6 | 100,0 |
| `prolog/datos/jerarquia.pl` | 3 | 3 | 100,0 |
| `prolog/datos/ausencias.pl` | 3 | 3 | 100,0 |
| `prolog/datos/turnos.pl` | 10 | 10 | 100,0 |
| `prolog/datos/asignacion_tareas.pl` | 1 | 1 | 100,0 |
| `prolog/reglas/gestion.pl` | 42 | 42 | 100,0 |
| `prolog/reglas/jerarquia.pl` | 32 | 32 | 100,0 |
| `prolog/reglas/fechas.pl` | 13 | 13 | 100,0 |
| `prolog/reglas/certificaciones.pl` | 16 | 16 | 100,0 |
| `prolog/reglas/ausencias.pl` | 11 | 11 | 100,0 |
| `prolog/reglas/turnos.pl` | 36 | 36 | 100,0 |
| `prolog/reglas/restricciones.pl` | 32 | 32 | 100,0 |
| `prolog/reglas/planificador.pl` | 111 | 111 | 100,0 |
| `prolog/reglas/planificador_clp.pl` | 78 | 78 | 100,0 |
| `prolog/reglas/desempeno.pl` | 86 | 86 | 100,0 |
| `prolog/reglas/asignacion_tareas.pl` | 50 | 50 | 100,0 |
| `prolog/reglas/metricas.pl` | 54 | 54 | 100,0 |
| `prolog/persistencia.pl` | 73 | 73 | 100,0 |
| `prolog/api.pl` | 266 | 266 | 100,0 |
| **Total** | **923** | **923** | **100,0** |

Los porcentajes de la columna `%Fail` del informe original (por ejemplo 2,4 en
`gestion.pl` o 1,8 en `planificador.pl`) **no son huecos de cobertura**: indican
cláusulas que se ejecutaron y fallaron, algo normal en validadores y guardas.

## Tratamiento de las cláusulas no cubiertas

La primera medición (antes de la Fase 10) dejó **38 cláusulas sin ejecutar** en
nueve archivos. Todas se revisaron y se cubrieron con pruebas nuevas en
`tests/test_cobertura.pl` (30 pruebas):

- catálogos de días y de tipos de ausencia;
- campos de modificación poco usados (`nombre`, `descripcion`, `habilidad`,
  `horas`, `prioridad`, `nivel`);
- ramas de error defensivas (`slot_invalido/1`, `sugerencia_invalida/1`,
  `valor_invalido/1`) y conversiones de la fachada;
- planificación con opciones desconocidas, lista de slots vacía y plan temporal
  con asignaciones nuevas;
- ordenación de motivos cuando falta una certificación;
- clases de desempeño `desempeno_estable` y `candidato_a_ascenso` vía
  `empleados_con_clase/3`.

Dos ramas son defensivas y no tienen un camino público que las alcance:

- `porcentaje(_, 0, sin_datos)` en `reglas/metricas.pl`: la API rechaza una
  cobertura requerida de 0 y, sin filas, `cobertura_semana/2` toma otra rama.
- `planificar_clpfd_1(Semana, [], ...)` en `reglas/planificador_clp.pl`: la
  entrada pública normaliza antes la lista de slots.

Ambas se cubren directamente con una prueba unitaria sobre el ayudante; no se
modificó ninguna regla de negocio para forzar la cobertura.

La corrección del guardado con rutas de Windows añadió `normalizar_separadores/2`
en `prolog/persistencia.pl`; su cláusula queda cubierta por la prueba de regresión
`crea_directorios_con_barras_invertidas` en `tests/test_persistencia.pl`.

## Archivos de datos no listados

La herramienta no incluye en el informe los archivos que solo contienen hechos
(`datos/empleados.pl`, `datos/certificaciones.pl`, `datos/desempeno.pl` y
`datos/metricas.pl`), porque no tienen cláusulas ejecutables propias. Sus hechos
se usan de forma intensiva en toda la suite y en los escenarios de demostración.

## Conclusión

Tras las pruebas añadidas, **las 923 cláusulas ejecutables de `prolog/` están
cubiertas (100 %)**. No quedan excepciones de cobertura pendientes; las dos
ramas defensivas citadas se cubren de forma directa y están documentadas.
