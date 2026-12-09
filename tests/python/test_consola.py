"""Pruebas de menus y validacion de la consola (Fase 9, D7).

Usan un cliente falso, sin Janus, para comprobar el flujo de menus, la
inyeccion de entrada/salida y la traduccion de errores.
"""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(RAIZ / "python"))

import consola  # noqa: E402
import entrada  # noqa: E402
import puente  # noqa: E402
import tablas  # noqa: E402


class ClienteFalso:
    """Cliente de prueba: responde por predicado y registra las llamadas."""

    def __init__(self, respuestas: dict[str, object] | None = None, errores: dict[str, Exception] | None = None):
        self.respuestas = respuestas or {}
        self.errores = errores or {}
        self.llamadas: list[tuple[str, tuple[object, ...]]] = []
        self.cerrado = False

    def llamar(self, predicado: str, *args: object) -> object:
        self.llamadas.append((predicado, args))
        if predicado in self.errores:
            raise self.errores[predicado]
        if predicado not in self.respuestas:
            raise AssertionError(f"predicado no preparado: {predicado}")
        return self.respuestas[predicado]

    def cerrar(self, guardar: bool = True) -> None:
        self.cerrado = True


def _base() -> dict[str, object]:
    return {
        "api_version": {"swipl": "9.2.9", "anio": 2026, "mes": 12, "dia": 9},
        "api_ruta_estado": {"ruta": "/tmp/estado.pl"},
        "api_resumen": {"empleados": 12, "deptos": 4, "cargos": 5, "tareas": 8},
        "api_catalogo_turnos": [
            {"turno": "manana", "inicio": 6, "fin": 14, "nocturno": "no"},
            {"turno": "tarde", "inicio": 14, "fin": 22, "nocturno": "no"},
            {"turno": "noche", "inicio": 22, "fin": 6, "nocturno": "si"},
        ],
        "api_catalogo_dias": ["lunes", "martes", "miercoles", "jueves", "viernes", "sabado", "domingo"],
        "api_catalogo_tipos_ausencia": ["vacaciones", "permiso", "incapacidad"],
    }


class PruebasEntrada(unittest.TestCase):
    def test_fecha_reintenta_hasta_valida(self) -> None:
        respuestas = iter(["2026-13-01", "2026-02-30", "2026-12-01"])
        salida: list[str] = []
        valor = entrada.pedir_fecha(
            entrada=lambda: next(respuestas), salida=salida.append
        )
        self.assertEqual(valor, "2026-12-01")
        self.assertGreaterEqual(len(salida), 3)

    def test_entero_respeta_rango(self) -> None:
        respuestas = iter(["abc", "0", "2", "4"])
        valor = entrada.pedir_entero(
            "n:", entrada=lambda: next(respuestas), salida=lambda _: None, minimo=1, maximo=4
        )
        self.assertEqual(valor, 2)

    def test_confirmar_por_defecto_no(self) -> None:
        self.assertFalse(entrada.confirmar("?", entrada=lambda: "", salida=lambda _: None))
        self.assertTrue(entrada.confirmar("?", entrada=lambda: "s", salida=lambda _: None))

    def test_cancelar_con_vacio(self) -> None:
        with self.assertRaises(entrada.EntradaCancelada):
            entrada.pedir_texto("x:", entrada=lambda: "", salida=lambda _: None)


class PruebasTablas(unittest.TestCase):
    def test_tabla_plan_por_departamento(self) -> None:
        empleados = [
            {"id": "e07", "nombre": "Sofia Vega", "depto": "operaciones"},
            {"id": "e08", "nombre": "Diego Castro", "depto": "operaciones"},
        ]
        datos = {
            "semana": "2026-12-21",
            "plan": [
                {"emp": "e07", "fecha": "2026-12-21", "turno": "manana"},
                {"emp": "e08", "fecha": "2026-12-22", "turno": "tarde"},
            ],
            "huecos": [
                {"depto": "operaciones", "fecha": "2026-12-23", "turno": "noche", "faltan": 1}
            ],
        }
        texto = tablas.tabla_plan(datos, empleados)
        self.assertIn("Operaciones – semana del 2026-12-21", texto)
        self.assertIn("Sofia Vega", texto)
        self.assertIn("FALTAN 1", texto)
        self.assertIn("mañana", texto)
        self.assertIn("lun 21", texto)


class PruebasConsola(unittest.TestCase):
    def _consola(self, cliente: ClienteFalso, respuestas: list[str]) -> list[str]:
        salida: list[str] = []
        it = iter(respuestas)
        juego = consola.Consola(
            cliente=cliente, entrada=lambda: next(it), salida=salida.append
        )
        juego.ejecutar()
        return salida

    def test_menu_principal_salir(self) -> None:
        cliente = ClienteFalso(_base())
        salida = self._consola(cliente, ["0"])
        texto = "\n".join(salida)
        self.assertIn("Sistema de Gestion de Recursos Humanos", texto)
        self.assertIn("SWI-Prolog 9.2.9", texto)
        self.assertTrue(cliente.cerrado)

    def test_alta_de_empleado(self) -> None:
        base = _base()
        base["api_agregar_empleado"] = {
            "id": "e99",
            "nombre": "Test Uno",
            "cargo": "operario",
            "depto": "operaciones",
            "salario": 10.0,
            "ingreso": "2026-01-01",
        }
        cliente = ClienteFalso(base)
        salida = self._consola(
            cliente,
            ["1", "6", "e99", "Test Uno", "operario", "operaciones", "10", "2026-01-01", "0", "0"],
        )
        texto = "\n".join(salida)
        self.assertIn("Empleado creado", texto)
        self.assertIn(("api_agregar_empleado", ("e99", "Test Uno", "operario", "operaciones", 10.0, "2026-01-01")), cliente.llamadas)

    def test_confirmacion_cancela_baja(self) -> None:
        cliente = ClienteFalso(_base())
        salida = self._consola(cliente, ["1", "8", "e01", "n", "0", "0"])
        self.assertIn("Operacion cancelada", "\n".join(salida))
        self.assertNotIn("api_eliminar_empleado", [p for p, _ in cliente.llamadas])

    def test_error_de_negocio_traducido(self) -> None:
        base = _base()
        cliente = ClienteFalso(
            base,
            {"api_eliminar_empleado": puente.ErrorRRHH("tiene_subordinados", "tiene_subordinados(e02, 4)")},
        )
        salida = self._consola(cliente, ["1", "8", "e02", "s", "0", "0"])
        texto = "\n".join(salida)
        self.assertIn("Error:", texto)
        self.assertIn("subordinados", texto)

    def _plan_falso(self) -> dict[str, object]:
        datos = {
            "semana": "2026-12-21",
            "plan": [{"emp": "e07", "fecha": "2026-12-21", "turno": "manana"}],
            "huecos": [{"depto": "operaciones", "fecha": "2026-12-23", "turno": "noche", "faltan": 1}],
        }
        base = _base()
        base["api_planificar_semana"] = datos
        base["api_listar_empleados"] = [
            {"id": "e07", "nombre": "Sofia Vega", "cargo": "operario", "depto": "operaciones",
             "salario": 11.0, "ingreso": "2022-04-04"}
        ]
        base["api_descartar_plan_pendiente"] = {"descartado": True}
        return base

    def test_planificar_y_descartar(self) -> None:
        cliente = ClienteFalso(self._plan_falso())
        salida = self._consola(cliente, ["5", "1", "2026-12-21", "d", "s", "0", "0"])
        texto = "\n".join(salida)
        self.assertIn("Sofia Vega", texto)
        self.assertIn("FALTAN 1", texto)
        self.assertIn("Plan pendiente descartado", texto)
        self.assertIn("api_descartar_plan_pendiente", [p for p, _ in cliente.llamadas])

    def test_verificar_plan_invalido(self) -> None:
        base = self._plan_falso()
        base["api_verificar_plan_pendiente"] = {
            "valido": False,
            "violaciones": [
                {"emp": "e07", "fecha": "2026-12-21", "turno": "manana", "motivos": ["ya_asignado(tarde)"]}
            ],
        }
        cliente = ClienteFalso(base)
        salida = self._consola(cliente, ["5", "3", "0", "0"])
        texto = "\n".join(salida)
        self.assertIn("violaciones", texto)
        self.assertIn("ya_asignado", texto)

    def test_evaluacion_de_desempeno(self) -> None:
        base = _base()
        base["api_evaluacion"] = {
            "emp": "e01",
            "clases": ["alto_desempeno"],
            "tendencia": "estable",
            "promedio": 90,
            "recomendaciones": ["mantener_ritmo"],
        }
        cliente = ClienteFalso(base)
        salida = self._consola(cliente, ["6", "1", "e01", "2026-12-01", "0", "0"])
        texto = "\n".join(salida)
        self.assertIn("alto_desempeno", texto)
        self.assertIn("mantener_ritmo", texto)

    def test_listar_tareas(self) -> None:
        base = _base()
        base["api_listar_tareas"] = [
            {"id": "t01", "descripcion": "Inspeccion", "habilidad": "mantenimiento_preventivo",
             "horas": 4.0, "prioridad": "alta", "estado": "pendiente"}
        ]
        cliente = ClienteFalso(base)
        salida = self._consola(cliente, ["7", "1", "todas", "0", "0"])
        self.assertIn("Inspeccion", "\n".join(salida))

    def test_nomina_semanal(self) -> None:
        base = _base()
        base["api_nomina_semana"] = {
            "empleados": [
                {"emp": "e07", "nomina": {"normales": 8, "extras": 0, "nocturnas": 0,
                                          "pago_normal": 88, "pago_extra": 0, "recargo": 0, "total": 88}}
            ],
            "total": 88,
        }
        cliente = ClienteFalso(base)
        salida = self._consola(cliente, ["8", "5", "2026-12-21", "0", "0"])
        texto = "\n".join(salida)
        self.assertIn("e07", texto)
        self.assertIn("Total: 88", texto)

    def test_aviso_parametros_no_persistentes(self) -> None:
        base = _base()
        base["api_parametros_desempeno"] = [{"nombre": "ventana", "valor": 3}]
        base["api_establecer_parametro_desempeno"] = {"nombre": "ventana", "valor": 3}
        cliente = ClienteFalso(base)
        salida = self._consola(cliente, ["6", "8", "2", "ventana", "3", "0", "0", "0"])
        self.assertIn("NO se guardan", "\n".join(salida))

    def test_resumen_del_sistema(self) -> None:
        base = _base()
        base["api_resumen"] = {
            "empleados": 12, "deptos": 4, "cargos": 5, "tareas": 8,
            "asignaciones": 0, "certificaciones": 3, "ausencias": 1,
            "puntuaciones": 5, "habilidades": 10, "ruta": "/tmp/estado.pl",
        }
        cliente = ClienteFalso(base)
        salida = self._consola(cliente, ["9", "1", "0", "0"])
        texto = "\n".join(salida)
        self.assertIn("empleados", texto)
        self.assertIn("/tmp/estado.pl", texto)

    def test_cargar_estado_pide_confirmacion(self) -> None:
        base = _base()
        cliente = ClienteFalso(base)
        salida = self._consola(cliente, ["9", "6", "n", "0", "0"])
        self.assertIn("Operacion cancelada", "\n".join(salida))
        self.assertNotIn("api_cargar", [p for p, _ in cliente.llamadas])

    def test_fijar_ruta_estado(self) -> None:
        base = _base()
        base["api_fijar_ruta_estado"] = {"ruta": r"C:\tmp\nuevo.pl"}
        cliente = ClienteFalso(base)
        salida = self._consola(cliente, ["9", "4", r"C:\tmp\nuevo.pl", "s", "0", "0"])
        self.assertIn(r"C:\tmp\nuevo.pl", "\n".join(salida))
        self.assertIn(
            ("api_fijar_ruta_estado", (r"C:\tmp\nuevo.pl",)),
            cliente.llamadas,
        )


if __name__ == "__main__":
    unittest.main()
