"""Pruebas del puente Python-ProLog (Fase 9, paso 2).

Se ejecutan con ``python -m unittest discover -s tests/python``. Si Janus o
SWI-Prolog no estan disponibles, la clase se omite (skip) para que la suite
pueda correr en entornos sin Prolog.
"""

from __future__ import annotations

import importlib.util
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(RAIZ / "python"))

import puente  # noqa: E402  (tras ajustar sys.path)


def _janus_disponible() -> bool:
    if importlib.util.find_spec("janus_swi") is None:
        return False
    if sys.platform.startswith("win") and puente.localizar_swipl() is None:
        return False
    return True


class PruebasPuente(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        if not _janus_disponible():
            raise unittest.SkipTest("janus_swi o SWI-Prolog no disponibles")
        cls.dir_temporal = Path(tempfile.mkdtemp(prefix="rrhh_puente_"))
        cls.ruta_estado = cls.dir_temporal / "estado.pl"
        try:
            puente.iniciar(ruta_estado=cls.ruta_estado)
        except Exception as exc:  # pragma: no cover - depende del entorno
            shutil.rmtree(cls.dir_temporal, ignore_errors=True)
            raise unittest.SkipTest(f"no se pudo iniciar el puente: {exc}") from exc

    @classmethod
    def tearDownClass(cls) -> None:
        shutil.rmtree(getattr(cls, "dir_temporal", ""), ignore_errors=True)

    def test_iniciado(self) -> None:
        self.assertTrue(puente.esta_iniciado())
        self.assertEqual(puente.raiz(), RAIZ)

    def test_ver_empleado(self) -> None:
        datos = puente.llamar("api_ver_empleado", "e01")
        self.assertEqual(datos["id"], "e01")
        self.assertEqual(datos["nombre"], "Laura Mendez")
        self.assertIsInstance(datos["salario"], float)

    def test_lista_de_empleados(self) -> None:
        datos = puente.llamar("api_listar_empleados")
        self.assertIsInstance(datos, list)
        self.assertGreaterEqual(len(datos), 12)
        self.assertIn("id", datos[0])

    def test_booleanos_normalizados(self) -> None:
        datos = puente.llamar("api_puede_aprobar", "e02", "e07", "vacaciones")
        self.assertIs(datos["puede"], True)

    def test_error_rrhh(self) -> None:
        with self.assertRaises(puente.ErrorRRHH) as ctx:
            puente.llamar("api_ver_empleado", "e99")
        self.assertEqual(ctx.exception.codigo, "sin_resultado")
        self.assertTrue(ctx.exception.mensaje)

    def test_rechaza_predicados_no_api(self) -> None:
        with self.assertRaises(puente.ErrorPuente):
            puente.llamar("empleado", "e01")
        with self.assertRaises(puente.ErrorPuente):
            puente.llamar("api_ver_empleado; halt", "e01")

    def test_ruta_estado_temporal(self) -> None:
        datos = puente.llamar("api_ruta_estado")
        self.assertEqual(Path(datos["ruta"]), self.ruta_estado)

    def test_guardar_y_cargar(self) -> None:
        puente.llamar("api_guardar")
        self.assertTrue(self.ruta_estado.is_file())
        puente.llamar(
            "api_agregar_empleado",
            "e98",
            "Temporal",
            "operario",
            "operaciones",
            10.0,
            "2026-01-01",
        )
        self.assertTrue(puente.llamar("api_ver_empleado", "e98")["id"] == "e98")
        puente.llamar("api_cargar")
        with self.assertRaises(puente.ErrorRRHH):
            puente.llamar("api_ver_empleado", "e98")

    def test_normalizar(self) -> None:
        self.assertEqual(
            puente.normalizar({"a": "true", "b": ["false", {"c": "true"}]}),
            {"a": True, "b": [False, {"c": True}]},
        )
        self.assertEqual(puente.normalizar("sin_datos"), "sin_datos")

    def test_planificar_semana(self) -> None:
        import time

        inicio = time.monotonic()
        datos = puente.llamar("api_planificar_semana", "2026-12-21")
        duracion = time.monotonic() - inicio
        self.assertEqual(datos["semana"], "2026-12-21")
        self.assertEqual(len(datos["plan"]), 42)
        self.assertEqual(datos["huecos"], [])
        self.assertLess(duracion, 20.0)
        puente.llamar("api_descartar_plan_pendiente")

    def test_cerrar_sin_guardar(self) -> None:
        janus = puente._janus  # noqa: SLF001 - restauracion controlada
        puente.cerrar(guardar=False)
        self.assertFalse(puente.esta_iniciado())
        with self.assertRaises(puente.ErrorPuente):
            puente.llamar("api_version")
        # Dejar el puente listo para el resto de pruebas de la clase.
        puente._janus = janus  # noqa: SLF001
        puente._iniciado = True  # noqa: SLF001
        self.assertTrue(puente.esta_iniciado())


if __name__ == "__main__":
    unittest.main()
