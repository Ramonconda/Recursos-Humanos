"""Pruebas de los diez escenarios de demostracion (Fase 10, D2).

Cada prueba recorre los menus reales de ``consola.Consola`` con entrada y salida
inyectadas y el puente Janus real, sobre el seed del proyecto y con un archivo
de estado temporal. Las fechas son siempre fijas: 2026-12-01 para alertas,
desempeno y tareas, y la semana del 2026-12-21 para el planificador.

Las aserciones buscan fragmentos clave de la salida, no el texto completo.
Los escenarios que usan ``clpfd`` (4, 5 y 9) no imponen umbrales estrictos de
tiempo: solo un limite de seguridad para que una prueba no se cuelgue.

Si Janus o SWI-Prolog no estan disponibles, la clase se omite para que la suite
Python pueda ejecutarse en entornos sin Prolog.
"""

from __future__ import annotations

import importlib.util
import re
import shutil
import sys
import tempfile
import time
import unittest
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(RAIZ / "python"))

import consola  # noqa: E402  (tras ajustar sys.path)
import puente  # noqa: E402


def _janus_disponible() -> bool:
    if importlib.util.find_spec("janus_swi") is None:
        return False
    if sys.platform.startswith("win") and puente.localizar_swipl() is None:
        return False
    return True


class ClienteConsola:
    """Cliente que delega en el puente real sin cerrarlo al terminar.

    ``Consola.ejecutar`` llama a ``cerrar`` al salir. Aqui se guarda el estado
    (igual que la consola real) pero el puente se mantiene abierto para las
    siguientes pruebas.
    """

    def llamar(self, predicado: str, *args: object) -> object:
        return puente.llamar(predicado, *args)

    def cerrar(self) -> None:
        puente.llamar("api_guardar")


class PruebasDemo(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        if not _janus_disponible():
            raise unittest.SkipTest("janus_swi o SWI-Prolog no disponibles")
        if puente.esta_iniciado():
            puente.cerrar(guardar=False)
        cls.dir_temporal = Path(tempfile.mkdtemp(prefix="rrhh_demo_"))
        cls.semilla = cls.dir_temporal / "semilla.pl"
        cls.trabajo = cls.dir_temporal / "estado.pl"
        try:
            puente.iniciar(ruta_estado=cls.semilla)
            # Instantanea del seed para restaurarla antes de cada escenario.
            puente.llamar("api_guardar")
        except Exception as exc:  # pragma: no cover - depende del entorno
            shutil.rmtree(cls.dir_temporal, ignore_errors=True)
            raise unittest.SkipTest(f"no se pudo iniciar el puente: {exc}") from exc

    @classmethod
    def tearDownClass(cls) -> None:
        try:
            if puente.esta_iniciado():
                puente.llamar("api_fijar_ruta_estado", str(cls.semilla))
                puente.llamar("api_cargar")
                # Los parametros no se persisten: se restauran explicitamente.
                puente.llamar("api_establecer_parametro_desempeno", "umbral_tendencia", 2)
        finally:
            try:
                puente.cerrar(guardar=False)
            except Exception:  # pragma: no cover - no debe fallar al cerrar
                pass
            shutil.rmtree(getattr(cls, "dir_temporal", ""), ignore_errors=True)

    def setUp(self) -> None:
        """Vuelve al seed y usa un archivo de trabajo temporal."""
        puente.llamar("api_fijar_ruta_estado", str(self.semilla))
        puente.llamar("api_cargar")
        puente.llamar("api_fijar_ruta_estado", str(self.trabajo))

    # ---- ayuda ---------------------------------------------------
    def _ejecutar(self, entradas: list[str]) -> str:
        salida: list[str] = []
        lector = iter(entradas)
        juego = consola.Consola(
            cliente=ClienteConsola(),
            entrada=lambda: next(lector),
            salida=salida.append,
        )
        juego.ejecutar()
        return "\n".join(salida)

    # ===============================================================
    # 1. Altas, modificacion y baja con error de negocio y cascada
    # ===============================================================
    def test_01_altas_modificacion_baja_y_cascada(self) -> None:
        texto = self._ejecutar(
            [
                # Alta y modificacion de e90.
                "1", "6", "e90", "Demo Uno", "operario", "operaciones", "20", "2026-01-05",
                "7", "e90", "nombre", "Demo Modificado",
                # Certificacion, habilidad y asignacion asociadas a e90.
                "0", "3", "3", "e90", "Cert Demo", "2027-01-01",
                "0", "7", "6", "e90", "soldadura", "4",
                "0", "4", "13", "e90", "2026-12-21", "manana",
                # Alta duplicada: error de negocio.
                "0", "1", "6", "e90", "Demo Dos", "operario", "operaciones", "21", "2026-01-06",
                # Baja en cascada y comprobacion de que no queda nada de e90.
                "8", "e90", "s",
                "0", "3", "2", "e90",
                "0", "7", "5", "e90",
                "0", "4", "12", "2026-12-21",
                "0", "1", "2", "e90",
                "0", "0",
            ]
        )
        self.assertIn("Empleado creado:", texto)
        self.assertIn("Demo Uno", texto)
        self.assertIn("Empleado modificado:", texto)
        self.assertIn("Demo Modificado", texto)
        self.assertIn("Certificacion registrada; vence el 2027-01-01.", texto)
        self.assertIn("Habilidad soldadura fijada en nivel 4.", texto)
        self.assertIn("Asignacion agregada: e90 2026-12-21 manana.", texto)
        self.assertIn(
            "Error: Ya existe un registro con ese identificador. [id_duplicado(e90)]",
            texto,
        )
        self.assertIn("Empleado dado de baja: e90", texto)
        self.assertIn("empleado_inexistente(e90)", texto)
        self.assertIn("No hay resultados para esa consulta.", texto)

        # La cascada se comprueba tambien contra el motor.
        ids = [empleado["id"] for empleado in puente.llamar("api_listar_empleados")]
        self.assertNotIn("e90", ids)
        self.assertEqual(puente.llamar("api_listar_certificaciones", "e90"), [])
        self.assertEqual(puente.llamar("api_asignaciones", "2026-12-21"), [])
        with self.assertRaises(puente.ErrorRRHH):
            puente.llamar("api_habilidades", "e90")

    # ===============================================================
    # 2. Jerarquia y aprobaciones a cualquier profundidad
    # ===============================================================
    def test_02_jerarquia_y_aprobaciones(self) -> None:
        texto = self._ejecutar(
            [
                "2", "1", "e07",
                "4", "e07", "vacaciones",
                "4", "e07", "permiso",
                "3", "e01", "e07", "vacaciones",
                "3", "e01", "e07", "permiso",
                "0", "0",
            ]
        )
        self.assertRegex(texto, r"e02\s*\|\s*Carlos Ruiz")
        self.assertRegex(texto, r"e01\s*\|\s*Laura Mendez")
        self.assertIn("Puede aprobar.", texto)
        self.assertIn("No puede aprobar.", texto)
        self.assertIn("Motivo: no_es_jefe_directo", texto)

        vacaciones = puente.llamar("api_quien_puede_aprobar", "e07", "vacaciones")
        permiso = puente.llamar("api_quien_puede_aprobar", "e07", "permiso")
        self.assertEqual([persona["id"] for persona in vacaciones], ["e02", "e01"])
        self.assertEqual([persona["id"] for persona in permiso], ["e02"])

    # ===============================================================
    # 3. Alertas de certificaciones a 30 dias con fecha fija
    # ===============================================================
    def test_03_alertas_de_certificaciones(self) -> None:
        texto = self._ejecutar(["3", "1", "2026-12-01", "2", "e01", "0", "0"])
        self.assertIn("Vigilancia y seguridad", texto)
        self.assertIn("Trabajo en alturas", texto)
        self.assertIn("Manejo de montacargas", texto)
        self.assertIn("Soldadura certificada", texto)
        self.assertIn("vencida", texto)
        self.assertIn("por_vencer", texto)
        self.assertIn("-730", texto)
        self.assertIn("-386", texto)
        self.assertRegex(texto, r"e07\s*\|\s*certificacion\s*\|[^\n]*\|\s*por_vencer\s*\|\s*1")
        self.assertRegex(texto, r"e02\s*\|\s*certificacion\s*\|[^\n]*\|\s*por_vencer\s*\|\s*19")
        self.assertRegex(texto, r"e05\s*\|\s*certificacion\s*\|[^\n]*\|\s*por_vencer\s*\|\s*30")
        # Una certificacion vigente (fuera de la ventana de 30 dias).
        self.assertIn("Gestion de proyectos", texto)
        self.assertIn("2027-06-30", texto)

    # ===============================================================
    # 4. Plan semanal de la semana de referencia
    # ===============================================================
    def test_04_plan_semanal_sin_huecos(self) -> None:
        inicio = time.monotonic()
        texto = self._ejecutar(["5", "1", "2026-12-21", "v", "", "0", "0"])
        duracion = time.monotonic() - inicio

        for depto in ("Administracion", "Mantenimiento", "Operaciones", "Seguridad"):
            self.assertIn(depto, texto)
        self.assertIn("Laura Mendez", texto)
        self.assertIn("Marta Gil", texto)
        self.assertIn("No hay huecos en la semana.", texto)
        self.assertIn(
            "El plan pendiente es valido: no incumple restricciones.", texto
        )
        self.assertLess(duracion, 60.0)

    # ===============================================================
    # 5. Ausencia imprevista y replanificacion minima
    # ===============================================================
    def test_05_ausencia_y_replanificacion(self) -> None:
        inicio = time.monotonic()
        texto = self._ejecutar(
            [
                "5", "1", "2026-12-21", "c",
                "8", "e05", "vacaciones", "2026-12-26", "2026-12-26", "s",
                "0", "0",
            ]
        )
        duracion = time.monotonic() - inicio

        self.assertIn("Plan confirmado y guardado en la base.", texto)
        self.assertIn("Asignaciones retiradas:", texto)
        self.assertIn("Nuevas asignaciones:", texto)
        self.assertIn("Huecos restantes:", texto)
        self.assertIn("No hay huecos en la semana.", texto)

        bloque = re.search(
            r"Asignaciones retiradas:(.*?)Nuevas asignaciones:(.*?)Huecos restantes:(.*)",
            texto,
            re.S,
        )
        self.assertIsNotNone(bloque)
        retiradas, nuevas, huecos = bloque.groups()
        self.assertRegex(retiradas, r"e05\s*\|\s*2026-12-26\s*\|\s*mañana")
        self.assertRegex(nuevas, r"e06\s*\|\s*2026-12-26\s*\|\s*mañana")
        self.assertIn("No hay huecos en la semana.", huecos)
        # Solo se retira una asignacion y solo se crea una nueva.
        self.assertEqual(len(re.findall(r"^e\d+\s*\|", retiradas, re.M)), 1)
        self.assertEqual(len(re.findall(r"^e\d+\s*\|", nuevas, re.M)), 1)
        self.assertLess(duracion, 60.0)

        pares = {
            (asignacion["emp"], asignacion["fecha"], asignacion["turno"])
            for asignacion in puente.llamar("api_asignaciones", "2026-12-21")
        }
        self.assertNotIn(("e05", "2026-12-26", "manana"), pares)
        self.assertIn(("e06", "2026-12-26", "manana"), pares)

    # ===============================================================
    # 6. «Por que no?»: motivos de rechazo
    # ===============================================================
    def test_06_por_que_no(self) -> None:
        texto = self._ejecutar(
            [
                "4", "13", "e10", "2026-12-21", "tarde",
                "15", "e10", "2026-12-21", "manana",
                "16", "e10", "2026-12-21", "manana",
                "16", "e10", "2026-12-22", "manana",
                "0", "0",
            ]
        )
        self.assertIn("Asignacion agregada: e10 2026-12-21 tarde.", texto)
        self.assertIn("El empleado NO puede cubrir ese turno:", texto)
        self.assertIn("- ya_asignado(tarde)", texto)
        # El descanso del mismo dia se consolida con ya_asignado (un solo
        # conflicto logico); al dia siguiente si aparece el descanso.
        self.assertIn(
            "- descanso_insuficiente(date(2026,12,21),tarde,8,12)", texto
        )
        self.assertEqual(texto.count("ya_asignado(tarde)"), 2)
        self.assertEqual(texto.count("descanso_insuficiente("), 1)

    # ===============================================================
    # 7. Desempeno: clasificacion, tendencia y recomendaciones
    # ===============================================================
    def test_07_desempeno(self) -> None:
        texto = self._ejecutar(
            [
                "6", "1", "e02", "2026-12-01",
                "6", "e02", "2026-12-01",
                "1", "e05", "2026-12-01",
                "7", "e05", "2026-12-01",
                "0", "0",
            ]
        )
        self.assertIn("Empleado: e02", texto)
        self.assertIn("Clases: alto_desempeno, candidato_a_ascenso", texto)
        self.assertIn("Tendencia: sube", texto)
        self.assertIn("Promedio: 88", texto)
        self.assertIn(
            "capacitacion(certificacion_por_vencer('Manejo de montacargas'))", texto
        )
        self.assertIn("ascenso(candidato)", texto)
        self.assertIn("bonificacion(alto_desempeno)", texto)
        self.assertIn("Es candidato a ascenso.", texto)
        self.assertIn("Empleado: e05", texto)
        self.assertIn("Clases: desempeno_estable", texto)
        self.assertIn("Tendencia: estable", texto)
        self.assertIn("Promedio: 71", texto)
        self.assertIn(
            "capacitacion(certificacion_por_vencer('Soldadura certificada'))", texto
        )

    # ===============================================================
    # 8. Tareas: ranking, exclusiones, sugerencias y confirmacion
    # ===============================================================
    def test_08_tareas(self) -> None:
        texto = self._ejecutar(
            [
                "7", "8", "t01", "2026-12-01",
                "10", "t05", "2026-12-01",
                "11", "2026-12-01",
                "12", "2026-12-01", "s",
                "0", "0",
            ]
        )
        self.assertRegex(texto, r"e03\s*\|\s*91\.67")
        self.assertRegex(texto, r"e05\s*\|\s*76\.7")
        self.assertRegex(texto, r"e06\s*\|\s*64\.25")
        self.assertRegex(texto, r"e10\s*\|\s*59")
        self.assertIn("ausente(vacaciones)", texto)
        self.assertIn("Sugerencias para 2026-12-01:", texto)
        self.assertRegex(texto, r"t05\s*\|\s*e08\s*\|\s*91\.6")
        self.assertRegex(texto, r"t06\s*\|\s*\(sin candidato\)")
        self.assertIn("Sugerencias confirmadas:", texto)

    # ===============================================================
    # 9. Metricas y nomina de la semana planificada
    # ===============================================================
    def test_09_metricas_y_nomina(self) -> None:
        inicio = time.monotonic()
        texto = self._ejecutar(
            [
                "5", "1", "2026-12-21", "c", "0",
                "8", "1", "2026-12-21",
                "2", "2026-12-21",
                "3", "2026-12-21",
                "5", "2026-12-21",
                "7", "2026-12-01", "2026-12-31",
                "8", "2026-12-21",
                "9", "2026-12-21",
                "0", "0",
            ]
        )
        duracion = time.monotonic() - inicio

        self.assertIn("Plan confirmado y guardado en la base.", texto)
        self.assertIn("Cobertura: 42/42 (100%).", texto)
        self.assertIn("Nomina semanal: total 5895", texto)
        self.assertIn("Equidad: n=12, media=28", texto)
        self.assertIn("Ausentes: 22 de 372 posibles (tasa 5.913978494623656).", texto)
        self.assertIn("Total: 5895", texto)
        self.assertRegex(texto, r"e01\s*\|\s*40")
        self.assertRegex(texto, r"limite_semanal\s*\|\s*2")
        self.assertRegex(texto, r"total\s*\|\s*2")
        self.assertLess(duracion, 60.0)

        # La nomina total coincide con un calculo independiente sobre el plan.
        total = puente.llamar("api_nomina_semana", "2026-12-21")["total"]
        self.assertEqual(total, 5895)

    # ===============================================================
    # 10. Guardar, reiniciar y cargar; parametros no persistentes
    # ===============================================================
    def test_10_persistencia_y_parametros(self) -> None:
        texto = self._ejecutar(
            [
                # e90 se guarda en disco.
                "1", "6", "e90", "Persistente", "operario", "operaciones", "20", "2026-01-05", "0",
                "9", "5", "0",
                # e91 se crea despues de guardar y desaparece al cargar.
                "1", "6", "e91", "No Persistente", "operario", "operaciones", "20", "2026-01-05", "0",
                "9", "6", "s", "0",
                "1", "2", "e90", "2", "e91", "0",
                # Parametro no persistente: se guarda, se carga y sigue cambiado.
                "6", "8", "1", "2", "umbral_tendencia", "3", "0", "0",
                "9", "5", "9", "6", "s", "0",
                "6", "8", "1", "0", "0", "0",
            ]
        )
        self.assertIn("Persistente", texto)
        self.assertIn("No Persistente", texto)
        self.assertRegex(texto, r"Estado guardado en .*estado\.pl\.")
        self.assertRegex(texto, r"Estado cargado desde .*estado\.pl\.")
        self.assertIn("No hay resultados para esa consulta.", texto)
        self.assertIn("Estos parametros NO se guardan: vuelven a su valor por defecto al reiniciar.", texto)
        self.assertRegex(texto, r"umbral_tendencia\s*\|\s*2")
        self.assertIn("Parametro umbral_tendencia = 3.0.", texto)
        self.assertRegex(texto, r"umbral_tendencia\s*\|\s*3\.0")

        self.assertEqual(puente.llamar("api_ver_empleado", "e90")["nombre"], "Persistente")
        with self.assertRaises(puente.ErrorRRHH):
            puente.llamar("api_ver_empleado", "e91")


if __name__ == "__main__":
    unittest.main()
