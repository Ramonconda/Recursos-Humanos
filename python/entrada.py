"""Lectura y validacion de formato de la consola (Fase 9, D7).

Aqui solo se valida el FORMATO de lo que teclea el usuario (texto no vacio,
entero, fecha AAAA-MM-DD, periodo AAAA-MM, opcion de menu). Ninguna regla de
negocio vive en este modulo: los rangos, duplicados y restricciones los valida
Prolog.

Todas las funciones reciben ``entrada`` y ``salida`` inyectables para poder
probar los menus sin teclado. Una linea vacia cancela la operacion lanzando
:class:`EntradaCancelada`.
"""

from __future__ import annotations

from datetime import date
from typing import Callable, Iterable

Entrada = Callable[[], str]
Salida = Callable[[str], None]


class EntradaCancelada(Exception):
    """El usuario pulso Enter (o 0 en una seleccion): cancelar operacion."""


def _preguntar(mensaje: str, entrada: Entrada, salida: Salida) -> str:
    salida(mensaje)
    return entrada().strip()


def pedir_texto(
    mensaje: str,
    *,
    entrada: Entrada = input,
    salida: Salida = print,
    defecto: str | None = None,
) -> str:
    """Pide un texto no vacio; con ``defecto`` una linea vacia lo devuelve."""
    while True:
        valor = _preguntar(mensaje, entrada, salida)
        if valor:
            return valor
        if defecto is not None:
            return defecto
        raise EntradaCancelada


def pedir_entero(
    mensaje: str,
    *,
    entrada: Entrada = input,
    salida: Salida = print,
    minimo: int | None = None,
    maximo: int | None = None,
) -> int:
    """Pide un entero; valida solo el formato y los limites indicados."""
    while True:
        valor = _preguntar(mensaje, entrada, salida)
        if not valor:
            raise EntradaCancelada
        try:
            numero = int(valor)
        except ValueError:
            salida("Escribe un numero entero.")
            continue
        if minimo is not None and numero < minimo:
            salida(f"El valor debe ser mayor o igual que {minimo}.")
            continue
        if maximo is not None and numero > maximo:
            salida(f"El valor debe ser menor o igual que {maximo}.")
            continue
        return numero


def pedir_numero(
    mensaje: str,
    *,
    entrada: Entrada = input,
    salida: Salida = print,
    minimo: float | None = None,
) -> float:
    """Pide un numero decimal (acepta enteros y usa punto o coma)."""
    while True:
        valor = _preguntar(mensaje, entrada, salida)
        if not valor:
            raise EntradaCancelada
        try:
            numero = float(valor.replace(",", "."))
        except ValueError:
            salida("Escribe un numero valido (por ejemplo 12.5).")
            continue
        if minimo is not None and numero < minimo:
            salida(f"El valor debe ser mayor o igual que {minimo}.")
            continue
        return numero


def pedir_fecha(
    mensaje: str = "Fecha (AAAA-MM-DD):",
    *,
    entrada: Entrada = input,
    salida: Salida = print,
) -> str:
    """Pide una fecha con forma AAAA-MM-DD y comprueba que existe."""
    while True:
        valor = _preguntar(mensaje, entrada, salida)
        if not valor:
            raise EntradaCancelada
        try:
            fecha = date.fromisoformat(valor)
        except ValueError:
            salida("Formato de fecha invalido. Usa AAAA-MM-DD.")
            continue
        if len(valor) != 10:
            salida("Formato de fecha invalido. Usa AAAA-MM-DD.")
            continue
        return fecha.isoformat()


def pedir_periodo(
    mensaje: str = "Periodo (AAAA-MM):",
    *,
    entrada: Entrada = input,
    salida: Salida = print,
) -> str:
    """Pide un periodo con forma AAAA-MM."""
    while True:
        valor = _preguntar(mensaje, entrada, salida)
        if not valor:
            raise EntradaCancelada
        partes = valor.split("-")
        if len(partes) != 2 or len(partes[0]) != 4 or len(partes[1]) != 2:
            salida("Formato de periodo invalido. Usa AAAA-MM.")
            continue
        try:
            anio = int(partes[0])
            mes = int(partes[1])
        except ValueError:
            salida("Formato de periodo invalido. Usa AAAA-MM.")
            continue
        if anio < 1900 or not 1 <= mes <= 12:
            salida("Periodo fuera de rango. Usa AAAA-MM.")
            continue
        return f"{anio:04d}-{mes:02d}"


def pedir_opcion(
    mensaje: str,
    opciones: Iterable[str],
    *,
    entrada: Entrada = input,
    salida: Salida = print,
) -> str:
    """Pide una opcion de la lista; ``0`` o vacio cancelan."""
    validas = {str(opcion) for opcion in opciones}
    while True:
        valor = _preguntar(mensaje, entrada, salida)
        if not valor or valor == "0":
            raise EntradaCancelada
        if valor not in validas:
            salida("Opcion no valida.")
            continue
        return valor


def confirmar(
    mensaje: str,
    *,
    entrada: Entrada = input,
    salida: Salida = print,
) -> bool:
    """Confirmacion s/N; una linea vacia equivale a ``no``."""
    valor = _preguntar(f"{mensaje} [s/N]:", entrada, salida).lower()
    return valor in {"s", "si", "sí", "y", "yes"}
