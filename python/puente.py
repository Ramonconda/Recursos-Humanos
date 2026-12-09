"""Puente entre la consola Python y el motor Prolog mediante Janus.

Este modulo es la UNICA frontera con Prolog (Fase 9, D1):

- Solo se llaman predicados cuyo nombre empieza por ``api_``.
- Cada llamada devuelve el campo ``datos`` del contrato D2 o lanza
  :class:`ErrorRRHH` con el codigo, mensaje y detalle del error de negocio.
- No contiene ninguna regla de negocio: solo arranque, consulta generica,
  normalizacion de tipos y cierre.

El import de ``janus_swi`` se hace de forma perezosa dentro de :func:`iniciar`
para que el resto del programa (y las pruebas) pueda importar este modulo sin
necesidad de tener Prolog instalado.
"""

from __future__ import annotations

import os
import re
import shutil
from pathlib import Path
from typing import Any

# ---------------------------------------------------------------------------
# Rutas del proyecto (calculadas desde este archivo, no desde el directorio
# de trabajo: asi la consola funciona aunque se lance desde otra carpeta).
# ---------------------------------------------------------------------------
RAIZ_PROYECTO = Path(__file__).resolve().parent.parent
RUTA_MAIN = RAIZ_PROYECTO / "prolog" / "main.pl"
RUTA_ESTADO = RAIZ_PROYECTO / "data" / "estado.pl"

_NOMBRE_PREDICADO = re.compile(r"^[a-z][A-Za-z0-9_]*$")

_janus: Any = None
_iniciado = False
_raiz: Path = RAIZ_PROYECTO


class ErrorPuente(RuntimeError):
    """Fallo tecnico del puente (Janus, ruta, contrato incumplido)."""


class ErrorRRHH(Exception):
    """Error de negocio devuelto por Prolog con ``ok: false``."""

    def __init__(self, codigo: str, mensaje: str, detalle: str = "") -> None:
        super().__init__(mensaje)
        self.codigo = codigo
        self.mensaje = mensaje
        self.detalle = detalle

    def __str__(self) -> str:  # pragma: no cover - formato de presentacion
        return self.mensaje or self.codigo


# ---------------------------------------------------------------------------
# Localizacion de SWI-Prolog
# ---------------------------------------------------------------------------
def _es_home_swipl(ruta: Path) -> bool:
    """Comprueba que ``ruta`` parece el directorio de instalacion de SWI."""
    return (ruta / "library").is_dir() and (ruta / "boot").is_dir()


def localizar_swipl() -> Path | None:
    """Devuelve el directorio de SWI-Prolog si se puede localizar.

    En Windows, ``janus_swi`` aborta el proceso si no encuentra los recursos
    del sistema, por lo que es imprescindible fijar ``SWI_HOME_DIR`` ANTES de
    importarlo. Se prueban, por orden: la variable de entorno, el ``swipl``
    del PATH y las rutas de instalacion habituales.
    """
    candidatos: list[Path] = []

    entorno = os.environ.get("SWI_HOME_DIR")
    if entorno:
        candidatos.append(Path(entorno))

    ejecutable = shutil.which("swipl")
    if ejecutable:
        candidatos.append(Path(ejecutable).resolve().parent.parent)

    if os.name == "nt":
        candidatos.extend(
            [
                Path(r"C:\Program Files\swipl"),
                Path(r"C:\Program Files (x86)\swipl"),
            ]
        )
    else:
        candidatos.extend([Path("/usr/lib/swi-prolog"), Path("/usr/local/lib/swipl")])

    for candidato in candidatos:
        try:
            if _es_home_swipl(candidato):
                return candidato
        except OSError:
            continue
    return None


def _preparar_entorno() -> None:
    """Fija ``SWI_HOME_DIR`` solo si hace falta y apunta a una instalacion real."""
    home = localizar_swipl()
    if home is None:
        if os.name == "nt":
            raise ErrorPuente(
                "No se encontro SWI-Prolog. Instala SWI-Prolog y asegurate de "
                "que 'swipl' esta en el PATH o define SWI_HOME_DIR."
            )
        return

    actual = os.environ.get("SWI_HOME_DIR")
    if not actual or not _es_home_swipl(Path(actual)):
        os.environ["SWI_HOME_DIR"] = str(home)


# ---------------------------------------------------------------------------
# Normalizacion de valores que llegan de Janus
# ---------------------------------------------------------------------------
def normalizar(valor: Any) -> Any:
    """Convierte los atomos ``true``/``false`` en booleanos de Python.

    Janus 1.0 entrega los atomos de un diccionario como cadenas, de modo que
    ``#{ok: true}`` llega como ``{'ok': 'true'}``. El resto de valores se
    conserva tal cual (cadenas, enteros, flotantes, listas y diccionarios).
    """
    if isinstance(valor, dict):
        return {clave: normalizar(v) for clave, v in valor.items()}
    if isinstance(valor, list):
        return [normalizar(v) for v in valor]
    if valor == "true":
        return True
    if valor == "false":
        return False
    return valor


# ---------------------------------------------------------------------------
# Arranque y cierre
# ---------------------------------------------------------------------------
def iniciar(
    raiz: str | Path | None = None,
    ruta_estado: str | Path | None = None,
) -> None:
    """Importa Janus, carga ``main.pl`` y deja la base lista.

    ``raiz`` permite usar otra copia del proyecto (por defecto, la del archivo).
    ``ruta_estado`` permite usar un archivo de estado temporal en las pruebas;
    por defecto se usa ``data/estado.pl`` del proyecto.
    """
    global _janus, _iniciado, _raiz

    if _iniciado:
        return

    _raiz = Path(raiz).resolve() if raiz is not None else RAIZ_PROYECTO
    main = _raiz / "prolog" / "main.pl"
    estado = (
        Path(ruta_estado).resolve()
        if ruta_estado is not None
        else _raiz / "data" / "estado.pl"
    )

    if not main.is_file():
        raise ErrorPuente(f"No se encontro el punto de entrada de Prolog: {main}")

    _preparar_entorno()

    try:
        import janus_swi as janus  # noqa: PLC0415 - import perezoso a proposito
    except Exception as exc:  # pragma: no cover - depende del entorno
        raise ErrorPuente(
            "No se pudo importar janus_swi. Instala la dependencia con "
            "'pip install janus-swi'."
        ) from exc

    try:
        janus.consult(str(main))
    except Exception as exc:
        raise ErrorPuente(f"No se pudo cargar {main}: {exc}") from exc

    _janus = janus
    _iniciado = True

    # La ruta y la carga inicial pasan por la fachada (D1).
    try:
        llamar("api_iniciar", str(estado))
    except Exception:
        _iniciado = False
        _janus = None
        raise


def esta_iniciado() -> bool:
    """Indica si el puente esta listo para recibir llamadas."""
    return _iniciado


def raiz() -> Path:
    """Raiz del proyecto usada por el puente."""
    return _raiz


# ---------------------------------------------------------------------------
# Llamada generica
# ---------------------------------------------------------------------------
def llamar(predicado: str, *args: Any) -> Any:
    """Llama a ``predicado(Args..., R)`` y devuelve ``datos`` o lanza error.

    Los argumentos se pasan como variables enlazadas de Janus; nunca se
    interpolan en el texto de la consulta. El nombre del predicado se valida y
    debe empezar por ``api_`` (D1).
    """
    if not _iniciado or _janus is None:
        raise ErrorPuente("El puente no esta iniciado. Llama antes a iniciar().")

    if not isinstance(predicado, str) or not _NOMBRE_PREDICADO.match(predicado):
        raise ErrorPuente(f"Nombre de predicado invalido: {predicado!r}")
    if not predicado.startswith("api_"):
        raise ErrorPuente(
            f"Solo se permite llamar a predicados api_* (recibido {predicado!r})."
        )

    variables = [f"A{i}" for i in range(len(args))]
    enlaces = {variable: valor for variable, valor in zip(variables, args)}
    consulta = f"{predicado}({', '.join(variables + ['R'])})"

    try:
        resultado = _janus.query_once(consulta, enlaces)
    except Exception as exc:
        raise ErrorPuente(
            f"Fallo al ejecutar {predicado}: {exc}"
        ) from exc

    if not resultado.get("truth", True) or "R" not in resultado:
        raise ErrorPuente(f"{predicado} no devolvio un resultado.")

    respuesta = normalizar(resultado["R"])
    if not isinstance(respuesta, dict) or "ok" not in respuesta:
        raise ErrorPuente(f"{predicado} incumplio el contrato de respuesta (D2).")

    if not respuesta["ok"]:
        error = respuesta.get("error") or {}
        raise ErrorRRHH(
            error.get("codigo", "error_desconocido"),
            error.get("mensaje", "Error de negocio sin mensaje."),
            error.get("detalle", ""),
        )

    return respuesta.get("datos")


def cerrar(guardar: bool = True) -> None:
    """Cierra el puente guardando el estado (salvo ``guardar=False``).

    Si el guardado falla, se propaga :class:`ErrorRRHH` para que la consola
    avise; no se cierra en silencio perdiendo cambios.
    """
    global _iniciado, _janus

    if not _iniciado:
        return

    if guardar:
        llamar("api_guardar")

    _iniciado = False
    _janus = None
