# Sistema de Gestión de Recursos Humanos (Prolog + Python)

Sistema de recursos humanos cuyo **motor de reglas está escrito en Prolog** y
cuya **interfaz de consola está escrita en Python**. Python no contiene reglas
de negocio: solo presenta menús y llama a la fachada `api_*/N` de
`prolog/api.pl` mediante Janus, en el mismo proceso.

El sistema gestiona empleados, cargos, departamentos, jerarquía y
aprobaciones, certificaciones, ausencias, turnos, restricciones laborales,
planificación semanal, desempeño, asignación inteligente de tareas, métricas y
nómina.

Técnicas declarativas usadas: hechos y reglas, unificación, recursión,
backtracking, `clpfd`, `findall`/`bagof`/`setof`, negación por fallo, listas y
`foldl`/`maplist`, base de datos dinámica y persistencia en un archivo de
hechos. El detalle está en [`docs/diseno.md`](docs/diseno.md).

Ejemplo de plan semanal generado por el planificador (semana del 2026-12-21):

```text
Mantenimiento — semana del 2026-12-21
turno  | lun 21    | mar 22    | mié 23    | jue 24    | vie 25    | sáb 26     | dom 27
-------+-----------+-----------+-----------+-----------+-----------+------------+-----------
mañana | Marta Gil | Marta Gil | Marta Gil | Marta Gil | Marta Gil | Ana Torres | Ana Torres
tarde  | ·         | ·         | ·         | ·         | ·         | ·          | ·
noche  | ·         | ·         | ·         | ·         | ·         | ·          | ·

No hay huecos en la semana.
```

## Requisitos

- **SWI-Prolog 9.x** (`swipl --version`).
- **Python 3.10+**.
- **`janus-swi==1.0.0`** (la versión de `python/requirements.txt`; incluye
  ruedas precompiladas para CPython 3.11 en Windows).

## Instalación y ejecución

```bash
git clone https://github.com/Ramonconda/Recursos-Humanos.git
cd Recursos-Humanos
pip install -r python/requirements.txt
```

### Linux y macOS

```bash
python python/consola.py
```

### Windows

Si `swipl` no está en el `PATH`, define `SWI_HOME_DIR` con la carpeta de
instalación **antes** de arrancar Python (Janus aborta el proceso si no
encuentra sus recursos):

```powershell
$env:SWI_HOME_DIR = "C:\Program Files\swipl"
python python/consola.py
```

La consola arranca el motor, carga `data/estado.pl` si existe (si no, usa el
seed de `prolog/datos/`) y guarda el estado al salir.

## Uso por submenú

| Submenú | Para qué sirve | Ejemplo |
|---|---|---|
| 1. Empleados, cargos y departamentos | Altas, modificaciones, bajas y filtros | `1` → `2` → `e01` muestra a Laura Mendez |
| 2. Jerarquía y aprobaciones | Cadena de mando y quién aprueba cada solicitud | `2` → `1` → `e07` devuelve `e02` y `e01` |
| 3. Certificaciones y ausencias | Alertas a 30 días y gestión de ausencias | `3` → `1` → `2026-12-01` |
| 4. Turnos y restricciones | Cobertura, disponibilidad, preferencias y asignaciones | `4` → `16` → `e07`, `2026-12-01`, `manana` |
| 5. Planificador de turnos | Planificar, verificar, confirmar y replanificar | `5` → `1` → `2026-12-21` |
| 6. Desempeño | Puntuaciones, tendencia, clasificación y recomendaciones | `6` → `1` → `e02`, `2026-12-01` |
| 7. Tareas y asignación inteligente | Ranking, exclusiones y sugerencias | `7` → `8` → `t01`, `2026-12-01` |
| 8. Métricas y nómina | Horas, equidad, nómina, ausentismo y cobertura | `8` → `1` → `2026-12-21` |
| 9. Sistema y persistencia | Resumen, versión, ruta de estado, guardar y cargar | `9` → `5` guarda; `9` → `6` carga |

Las fechas de ejemplo del seed son **2026-12-01** (alertas, desempeño y tareas)
y la semana del **2026-12-21** (planificación y métricas). El guion completo con
salidas reales está en [`docs/demo.md`](docs/demo.md).

## Ejemplos de consultas

### Desde SWI-Prolog

```bash
swipl -q -g "alertas_certificaciones(date(2026,12,1), A), writeln(A), halt" prolog/main.pl
```

```text
[alerta(e11,Vigilancia y seguridad,vencida,-730),alerta(e03,Trabajo en alturas,vencida,-386),alerta(e07,Manejo de montacargas,por_vencer,1),alerta(e02,Manejo de montacargas,por_vencer,19),alerta(e05,Soldadura certificada,por_vencer,30)]
```

Para ver por qué un empleado no puede cubrir un turno:

```bash
swipl -q -g "motivos_rechazo(e07, date(2026,12,1), manana, M), writeln(M), halt" prolog/main.pl
```

```text
[ausente(vacaciones)]
```

(`puede_asignarse(e07, date(2026,12,1), manana)` falla para ese mismo caso.)

### Desde Python con Janus

```python
import sys
sys.path.insert(0, "python")
import puente

puente.iniciar()
print(puente.llamar("api_alertas", "2026-12-01"))
print(puente.llamar("api_puede_asignarse", "e07", "2026-12-01", "manana"))
puente.cerrar(guardar=False)
```

Salida (resumida):

```text
[{'nombre': 'Vigilancia y seguridad', 'estado': 'vencida', 'emp': 'e11', ...}, ...]
{'motivos': ['ausente(vacaciones)'], 'puede': False}
```

`puente.llamar` devuelve el campo `datos` del contrato de la fachada o lanza
`puente.ErrorRRHH` con el código, mensaje y detalle del error de negocio.
`cerrar(guardar=False)` evita escribir el estado en una consulta de solo
lectura.

## Persistencia

- El estado se guarda en **`data/estado.pl`** (una ruta temporal en las
  pruebas). La escritura es atómica: se escribe un archivo temporal y se
  renombra; la carga valida todo el archivo antes de reemplazar la base.
- Para **volver a los datos de ejemplo**, borra el archivo y reinicia:

  ```bash
  rm data/estado.pl            # Linux / macOS
  Remove-Item data\estado.pl   # Windows PowerShell
  ```

- **No se persisten**: los parámetros de desempeño, asignación y nómina
  (`parametro_desempeno/2`, `parametro_asignacion/2`, `parametro_nomina/2`),
  el plan pendiente, las sugerencias pendientes ni los catálogos estáticos.
  Esos parámetros vuelven a su valor por defecto al reiniciar el proceso.
- `data/` está en `.gitignore`: el estado generado no se versiona.

## Pruebas

```bash
# Suite Prolog (845 pruebas, ~24 s en el equipo de referencia)
swipl -g run_tests -t halt tests/run_all.pl

# Suite Python (46 pruebas, ~13 s; incluye los 10 escenarios de demo)
python -m unittest discover -s tests/python
```

En Windows, define `SWI_HOME_DIR` antes de la suite Python si `swipl` no está
en el `PATH`. Si Janus o SWI-Prolog no están disponibles, las pruebas del
puente y de la demo se omiten con un aviso claro.

El informe de cobertura de cláusulas está en
[`docs/cobertura.md`](docs/cobertura.md): 923 cláusulas, 100 % cubiertas.

## Estructura del repositorio

```text
.
├── prolog/
│   ├── datos/          % empleados, tareas, jerarquía, certificaciones,
│   │                   % ausencias, turnos, desempeño, asignación y métricas
│   ├── reglas/         % gestión, jerarquía, fechas, turnos, restricciones,
│   │                   % planificador, planificador_clp, certificaciones,
│   │                   % ausencias, desempeño, asignación y métricas
│   ├── api.pl          % fachada api_*/N que consume Python
│   ├── persistencia.pl % guardar/cargar la base dinámica
│   └── main.pl         % punto de entrada
├── python/
│   ├── consola.py      % menús y bucle principal
│   ├── puente.py       % Janus: arranque, consultas, errores y normalización
│   ├── entrada.py      % validación de formato de la entrada
│   ├── tablas.py       % tablas de texto y plan semanal
│   └── requirements.txt
├── tests/
│   ├── run_all.pl      % suite Prolog completa
│   ├── util.pl         % sandbox y ayudantes compartidos
│   ├── test_*.pl       % pruebas por módulo + aceptación + cobertura
│   └── python/         % pruebas de consola, puente y demo
├── docs/
│   ├── demo.md         % los 10 escenarios con salidas reales
│   ├── diseno.md       % arquitectura, técnicas y trazabilidad RF
│   └── cobertura.md    % informe de cobertura por archivo
├── PLAN.md
└── README.md
```

## Limitaciones conocidas

- **Planificador (Fase 5):** `clpfd` es *best effort* (siempre devuelve plan y
  huecos, no necesariamente óptimo global); la optimización usa búsqueda binaria
  con testigos porque la simetría entre empleados impedía branch-and-bound. Lo
  ya asignado es fijo y la cobertura es exacta (no sobredota).
- **Métricas y nómina (Fase 8):** la jornada es global y no por cargo; las
  ausencias no descuentan horas ni nómina; el recargo nocturno se aplica al
  turno completo; las tareas no se pagan; `nomina_mes/3` recorre todas las
  semanas con asignaciones del empleado.
- **Interfaz (Fase 9):** consola de línea de comandos, sin interfaz gráfica;
  el plan pendiente y las sugerencias se pierden al cerrar; los parámetros
  vuelven a su valor por defecto al reiniciar; en Windows hace falta
  `SWI_HOME_DIR` si `swipl` no está en el `PATH`.

## Créditos

**Asignatura:** Programación Declarativa.
**Autor:** Ramón (Ramonconda).
**Repositorio:** https://github.com/Ramonconda/Recursos-Humanos
