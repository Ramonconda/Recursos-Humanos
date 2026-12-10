"""Consola de gestion de Recursos Humanos (Fase 9).

Solo contiene menus, lectura/validacion de formato y presentacion. Toda la
logica de negocio vive en Prolog y se invoca a traves de ``puente.llamar``
(D1). El cliente, la entrada y la salida son inyectables para poder probar los
menus sin teclado (D7).
"""

from __future__ import annotations

import sys
from typing import Any, Callable, Sequence

import entrada as ent
import puente
import tablas

Entrada = Callable[[], str]
Salida = Callable[[str], None]


# ===============================================================
# Traduccion de errores de negocio (D8)
# ===============================================================
MENSAJES_ERROR: dict[str, str] = {
    # Contrato y entrada
    "sin_resultado": "No hay resultados para esa consulta.",
    "error_interno": "El motor Prolog fallo de forma inesperada.",
    "valor_invalido": "El valor enviado no es valido.",
    "fecha_invalida": "La fecha no es valida (usa AAAA-MM-DD).",
    "periodo_invalido": "El periodo no es valido (usa AAAA-MM).",
    "campo_desconocido": "Ese campo no se puede modificar.",
    # Empleados, cargos y departamentos
    "id_duplicado": "Ya existe un registro con ese identificador.",
    "id_invalido": "El identificador no es valido.",
    "nombre_invalido": "El nombre no es valido.",
    "descripcion_invalida": "La descripcion no es valida.",
    "salario_invalido": "El salario debe ser un numero positivo.",
    "empleado_inexistente": "El empleado no existe.",
    "cargo_inexistente": "El cargo no existe.",
    "cargo_duplicado": "Ese cargo ya existe.",
    "cargo_en_uso": "No se puede borrar el cargo: hay empleados que lo usan.",
    "max_horas_invalido": "El maximo de horas debe estar entre 1 y 168.",
    "descanso_invalido": "El descanso debe estar entre 0 y 24 horas.",
    "nivel_invalido": "El nivel debe ser un entero entre 1 y 4.",
    "depto_inexistente": "El departamento no existe.",
    "depto_duplicado": "Ese departamento ya existe.",
    "depto_en_uso": "No se puede borrar el departamento: tiene empleados.",
    "depto_inconsistente": "El departamento no tiene un jefe coherente.",
    "jefe_de_departamento": "Ese empleado ya es jefe de otro departamento.",
    "empleado_no_pertenece_a_depto": "El empleado no pertenece a ese departamento.",
    # Jerarquia y aprobaciones
    "mismo_empleado": "Un empleado no puede ser su propio jefe.",
    "ciclo_jerarquia": "Esa asignacion crearia un ciclo en la jerarquia.",
    "nivel_jefe_insuficiente": "El jefe propuesto no tiene un nivel superior.",
    "nivel_incompatible": "El nivel del cargo es incompatible con la jerarquia.",
    "tiene_subordinados": "El empleado tiene subordinados; reasignalos antes.",
    # Certificaciones y ausencias
    "certificacion_duplicada": "El empleado ya tiene esa certificacion.",
    "certificacion_inexistente": "El empleado no tiene esa certificacion.",
    "ausencia_inexistente": "No existe una ausencia que empiece en esa fecha.",
    "ausencia_solapada": "La ausencia se solapa con otra del mismo empleado.",
    "tipo_ausencia_invalido": "El tipo de ausencia no es valido.",
    "rango_invalido": "La fecha final no puede ser anterior a la inicial.",
    # Turnos y restricciones
    "turno_inexistente": "El turno no existe.",
    "turno_invalido": "El turno no es valido.",
    "dia_invalido": "El dia de la semana no es valido.",
    "cobertura_invalida": "La cobertura minima debe ser un entero positivo.",
    "peso_invalido": "El peso de la preferencia debe estar entre -5 y 5.",
    "asignacion_inexistente": "No existe esa asignacion.",
    "asignacion_rechazada": "La asignacion no cumple las restricciones.",
    "slot_invalido": "El puesto consultado no es valido.",
    "plan_invalido": "El plan recibido no es valido.",
    "plan_inconsistente": "El plan incumple restricciones.",
    "planificacion_excedida": "La planificacion supero el limite de tiempo.",
    # Desempeno
    "puntuacion_duplicada": "Ya hay una puntuacion para ese periodo.",
    "puntuacion_inexistente": "No hay puntuacion para ese periodo.",
    "parametro_desconocido": "El parametro de desempeno no existe.",
    "parametro_invalido": "El valor del parametro no es valido.",
    "parametros_incoherentes": "Los parametros de desempeno son incoherentes.",
    "objetivo_invalido": "El objetivo de la certificacion no es valido.",
    # Tareas y asignacion inteligente
    "tarea_inexistente": "La tarea no existe.",
    "tarea_no_asignable": "La tarea no esta pendiente o ya tiene responsable.",
    "tarea_ya_asignada": "La tarea ya tiene un responsable.",
    "tarea_en_progreso": "No se puede borrar una tarea en progreso.",
    "estado_invalido": "El estado de la tarea no es valido.",
    "prioridad_invalida": "La prioridad de la tarea no es valida.",
    "n_invalido": "El numero de elementos no es valido.",
    "opcion_invalida": "Una opcion recibida no es valida.",
    "opciones_invalidas": "Las opciones recibidas no son validas.",
    "asignacion_rechazada": "La asignacion de turno no cumple las restricciones.",
    "horas_invalidas": "Las horas deben ser un numero positivo.",
    "habilidad_invalida": "La habilidad no es valida.",
    "habilidad_inexistente": "El empleado no tiene esa habilidad.",
    "nivel_habilidad_invalido": "El nivel de habilidad no es valido.",
    "asignacion_tarea_rechazada": "El empleado no puede recibir esa tarea.",
    "parametro_asignacion_desconocido": "El parametro de asignacion no existe.",
    "parametro_asignacion_invalido": "El valor del parametro de asignacion no es valido.",
    "parametros_asignacion_incoherentes": "Los parametros de asignacion son incoherentes.",
    "sugerencia_invalida": "La sugerencia de asignacion no es valida.",
    # Metricas y nomina
    "parametro_nomina_invalido": "El parametro de nomina no es valido.",
    # Persistencia
    "archivo_inexistente": "El archivo de estado no existe.",
    "archivo_ilegible": "No se pudo leer el archivo de estado.",
    "estado_corrupto": "El archivo de estado esta corrupto.",
    "clave_duplicada": "El archivo de estado tiene claves duplicadas.",
    "referencia_rota": "El archivo de estado tiene referencias rotas.",
}


def traducir_error(error: puente.ErrorRRHH) -> str:
    """Devuelve el mensaje en espanol de un error de negocio."""
    base = MENSAJES_ERROR.get(error.codigo)
    detalle = (error.detalle or "").strip()
    if base:
        return f"{base} [{detalle}]" if detalle else base
    if error.mensaje:
        return error.mensaje
    return detalle or error.codigo


# ===============================================================
# Consola
# ===============================================================
class Consola:
    """Bucle principal y menus de la aplicacion."""

    def __init__(
        self,
        cliente: Any = puente,
        entrada: Entrada = input,
        salida: Salida = print,
    ) -> None:
        self.cliente = cliente
        self._entrada = entrada
        self._salida = salida

    # ---- utilidades de E/S ------------------------------------
    def _decir(self, texto: str = "") -> None:
        self._salida(texto)

    def _texto(self, mensaje: str, defecto: str | None = None) -> str:
        return ent.pedir_texto(mensaje, entrada=self._entrada, salida=self._salida, defecto=defecto)

    def _entero(self, mensaje: str, minimo: int | None = None, maximo: int | None = None) -> int:
        return ent.pedir_entero(
            mensaje, entrada=self._entrada, salida=self._salida, minimo=minimo, maximo=maximo
        )

    def _numero(self, mensaje: str, minimo: float | None = None) -> float:
        return ent.pedir_numero(
            mensaje, entrada=self._entrada, salida=self._salida, minimo=minimo
        )

    def _fecha(self, mensaje: str = "Fecha (AAAA-MM-DD):") -> str:
        return ent.pedir_fecha(mensaje, entrada=self._entrada, salida=self._salida)

    def _periodo(self, mensaje: str = "Periodo (AAAA-MM):") -> str:
        return ent.pedir_periodo(mensaje, entrada=self._entrada, salida=self._salida)

    def _opcion(self, mensaje: str, opciones: Sequence[str]) -> str:
        return ent.pedir_opcion(mensaje, opciones, entrada=self._entrada, salida=self._salida)

    def _confirmar(self, mensaje: str) -> bool:
        return ent.confirmar(mensaje, entrada=self._entrada, salida=self._salida)

    def _llamar(self, predicado: str, *args: Any) -> Any:
        return self.cliente.llamar(predicado, *args)

    def _pintar(self, tabla: str) -> None:
        self._decir(tabla if tabla else "(sin datos)")

    # ---- errores ----------------------------------------------
    def _error(self, error: Exception) -> None:
        if isinstance(error, puente.ErrorRRHH):
            self._decir(f"Error: {traducir_error(error)}")
        else:
            self._decir(f"Error del puente: {error}")

    # ---- catalogos de apoyo -----------------------------------
    def _turnos(self) -> list[str]:
        return [fila["turno"] for fila in self._llamar("api_catalogo_turnos")]

    def _dias(self) -> list[str]:
        return list(self._llamar("api_catalogo_dias"))

    def _tipos_ausencia(self) -> list[str]:
        return list(self._llamar("api_catalogo_tipos_ausencia"))

    def _elegir_turno(self, mensaje: str = "Turno:") -> str:
        return self._opcion(mensaje, self._turnos())

    def _elegir_dia(self, mensaje: str = "Dia:") -> str:
        return self._opcion(mensaje, self._dias())

    # ---- arranque/cierre --------------------------------------
    def ejecutar(self) -> None:
        """Muestra la portada y entra en el bucle principal."""
        try:
            self._bienvenida()
            while True:
                try:
                    self._menu_principal()
                    break
                except ent.EntradaCancelada:
                    break
                except KeyboardInterrupt:
                    self._decir("")
                    if self._confirmar("¿Salir de la aplicacion?"):
                        break
                    self._decir("Continuando.")
        finally:
            self._cerrar()

    def _bienvenida(self) -> None:
        self._decir("=" * 60)
        self._decir("  Sistema de Gestion de Recursos Humanos")
        self._decir("=" * 60)
        try:
            version = self._llamar("api_version")
            ruta = self._llamar("api_ruta_estado")
            resumen = self._llamar("api_resumen")
        except (puente.ErrorRRHH, puente.ErrorPuente) as error:
            self._error(error)
            self._decir("No se pudo consultar el estado inicial.")
            return
        self._decir(f"SWI-Prolog {version.get('swipl', '?')}")
        self._decir(f"Estado: {ruta.get('ruta', '?')}")
        self._decir(
            "Datos: {empleados} empleados, {deptos} departamentos, {cargos} cargos, "
            "{tareas} tareas".format(**resumen)
        )
        self._decir("")

    def _cerrar(self) -> None:
        self._decir("")
        self._decir("Guardando estado...")
        try:
            self.cliente.cerrar()
        except puente.ErrorRRHH as error:
            self._decir(f"No se pudo guardar: {traducir_error(error)}")
            self._decir("Los cambios no se guardaron.")
        except puente.ErrorPuente as error:
            self._decir(f"No se pudo cerrar el puente: {error}")
        else:
            self._decir("Estado guardado. Hasta pronto.")

    # ---- menus -------------------------------------------------
    def _menu_principal(self) -> None:
        opciones = {
            "1": ("Empleados, cargos y departamentos", self._menu_empleados),
            "2": ("Jerarquia y aprobaciones", self._menu_jerarquia),
            "3": ("Certificaciones y ausencias", self._menu_certificaciones),
            "4": ("Turnos y restricciones", self._menu_turnos),
            "5": ("Planificador de turnos", self._menu_planificador),
            "6": ("Desempeno", self._menu_desempeno),
            "7": ("Tareas y asignacion inteligente", self._menu_tareas),
            "8": ("Metricas y nomina", self._menu_metricas),
            "9": ("Sistema y persistencia", self._menu_sistema),
        }
        while True:
            self._decir("")
            self._decir("--- Menu principal ---")
            for clave, (titulo, _) in opciones.items():
                self._decir(f"  {clave}. {titulo}")
            self._decir("  0. Salir")
            eleccion = self._opcion("Opcion:", list(opciones) + ["0"])
            if eleccion == "0":
                raise ent.EntradaCancelada
            self._submenu(eleccion, opciones[eleccion][1])

    def _submenu(self, clave: str, metodo: Callable[[], None]) -> None:
        """Ejecuta un submenu; los errores no rompen el bucle."""
        # Cada metodo de submenu gestiona su propio bucle. Este envoltorio
        # centraliza la captura de cancelaciones y de Ctrl+C.
        while True:
            try:
                metodo()
                return
            except ent.EntradaCancelada:
                return
            except KeyboardInterrupt:
                self._decir("")
                self._decir("Operacion cancelada.")
            except (puente.ErrorRRHH, puente.ErrorPuente) as error:
                self._error(error)
                return

    def _menu(self, titulo: str, opciones: Sequence[tuple[str, str]]) -> str:
        """Muestra un submenu y devuelve la opcion elegida (0 = volver)."""
        self._decir("")
        self._decir(f"--- {titulo} ---")
        for clave, texto in opciones:
            self._decir(f"  {clave}. {texto}")
        self._decir("  0. Volver")
        return self._opcion("Opcion:", [clave for clave, _ in opciones] + ["0"])

    def _bucle(self, titulo: str, opciones: Sequence[tuple[str, str, Callable[[], None]]]) -> None:
        mapa = {clave: accion for clave, _, accion in opciones}
        while True:
            eleccion = self._menu(titulo, [(clave, texto) for clave, texto, _ in opciones])
            if eleccion == "0":
                return
            try:
                mapa[eleccion]()
            except ent.EntradaCancelada:
                self._decir("Operacion cancelada.")
            except (puente.ErrorRRHH, puente.ErrorPuente) as error:
                self._error(error)

    # ===========================================================
    # 1. Empleados, cargos y departamentos
    # ===========================================================
    def _menu_empleados(self) -> None:
        self._bucle(
            "Empleados, cargos y departamentos",
            [
                ("1", "Listar empleados", self._empleados_listar),
                ("2", "Ver un empleado", self._empleado_ver),
                ("3", "Buscar por nombre", self._empleados_buscar),
                ("4", "Filtrar por departamento", self._empleados_depto),
                ("5", "Filtrar por cargo", self._empleados_cargo),
                ("6", "Alta de empleado", self._empleado_alta),
                ("7", "Modificar empleado", self._empleado_modificar),
                ("8", "Baja de empleado", self._empleado_baja),
                ("9", "Gestion de cargos", self._menu_cargos),
                ("10", "Gestion de departamentos", self._menu_deptos),
            ],
        )

    def _empleados_listar(self) -> None:
        self._pintar(tablas.tabla_empleados(self._llamar("api_listar_empleados")))

    def _empleado_ver(self) -> None:
        datos = self._llamar("api_ver_empleado", self._texto("Id del empleado:"))
        self._pintar(tablas.tabla_empleados([datos]))

    def _empleados_buscar(self) -> None:
        fragmento = self._texto("Texto a buscar (vacio lista todos):", defecto="")
        self._pintar(tablas.tabla_empleados(self._llamar("api_buscar_empleados", fragmento)))

    def _empleados_depto(self) -> None:
        depto = self._texto("Departamento:")
        self._pintar(tablas.tabla_empleados(self._llamar("api_empleados_de_depto", depto)))

    def _empleados_cargo(self) -> None:
        cargo = self._texto("Cargo:")
        self._pintar(tablas.tabla_empleados(self._llamar("api_empleados_de_cargo", cargo)))

    def _empleado_alta(self) -> None:
        datos = self._llamar(
            "api_agregar_empleado",
            self._texto("Id:"),
            self._texto("Nombre:"),
            self._texto("Cargo:"),
            self._texto("Departamento:"),
            self._numero("Salario:", minimo=0),
            self._fecha("Fecha de ingreso (AAAA-MM-DD):"),
        )
        self._decir("Empleado creado:")
        self._pintar(tablas.tabla_empleados([datos]))

    def _empleado_modificar(self) -> None:
        ident = self._texto("Id del empleado:")
        campo = self._opcion(
            "Campo a modificar:", ["nombre", "cargo", "depto", "salario", "ingreso"]
        )
        if campo == "salario":
            valor = str(self._numero("Nuevo salario:", minimo=0))
        elif campo == "ingreso":
            valor = self._fecha("Nueva fecha de ingreso (AAAA-MM-DD):")
        else:
            valor = self._texto("Nuevo valor:")
        datos = self._llamar("api_modificar_empleado", ident, campo, valor)
        self._decir("Empleado modificado:")
        self._pintar(tablas.tabla_empleados([datos]))

    def _empleado_baja(self) -> None:
        ident = self._texto("Id del empleado a dar de baja:")
        if not self._confirmar(f"¿Seguro que quieres dar de baja a {ident}?"):
            self._decir("Operacion cancelada.")
            return
        datos = self._llamar("api_eliminar_empleado", ident)
        self._decir(f"Empleado dado de baja: {datos.get('eliminado', ident)}")

    def _menu_cargos(self) -> None:
        self._bucle(
            "Cargos",
            [
                ("1", "Listar cargos", self._cargos_listar),
                ("2", "Alta de cargo", self._cargo_alta),
                ("3", "Modificar cargo", self._cargo_modificar),
                ("4", "Eliminar cargo", self._cargo_eliminar),
            ],
        )

    def _cargos_listar(self) -> None:
        self._pintar(tablas.tabla_cargos(self._llamar("api_listar_cargos")))

    def _cargo_alta(self) -> None:
        datos = self._llamar(
            "api_agregar_cargo",
            self._texto("Nombre del cargo:"),
            self._numero("Maximo de horas semanales:", minimo=0),
            self._numero("Horas de descanso:", minimo=0),
            self._entero("Nivel (1-4):", minimo=1, maximo=4),
        )
        self._decir("Cargo creado:")
        self._pintar(tablas.tabla_cargos([datos]))

    def _cargo_modificar(self) -> None:
        nombre = self._texto("Nombre del cargo:")
        campo = self._opcion("Campo a modificar:", ["max_horas", "descanso", "nivel"])
        if campo == "nivel":
            valor = str(self._entero("Nuevo nivel (1-4):", minimo=1, maximo=4))
        else:
            valor = str(self._numero("Nuevo valor:", minimo=0))
        datos = self._llamar("api_modificar_cargo", nombre, campo, valor)
        self._decir("Cargo modificado:")
        self._pintar(tablas.tabla_cargos([datos]))

    def _cargo_eliminar(self) -> None:
        nombre = self._texto("Nombre del cargo:")
        if not self._confirmar(f"¿Seguro que quieres eliminar el cargo {nombre}?"):
            self._decir("Operacion cancelada.")
            return
        self._llamar("api_eliminar_cargo", nombre)
        self._decir(f"Cargo eliminado: {nombre}")

    def _menu_deptos(self) -> None:
        self._bucle(
            "Departamentos",
            [
                ("1", "Listar departamentos", self._deptos_listar),
                ("2", "Alta de departamento", self._depto_alta),
                ("3", "Eliminar departamento", self._depto_eliminar),
            ],
        )

    def _deptos_listar(self) -> None:
        self._pintar(tablas.tabla_deptos(self._llamar("api_listar_deptos")))

    def _depto_alta(self) -> None:
        datos = self._llamar(
            "api_agregar_depto", self._texto("Nombre del departamento:"), self._texto("Id del jefe:")
        )
        self._decir("Departamento creado:")
        self._pintar(tablas.tabla_deptos([datos]))

    def _depto_eliminar(self) -> None:
        nombre = self._texto("Nombre del departamento:")
        if not self._confirmar(f"¿Seguro que quieres eliminar el departamento {nombre}?"):
            self._decir("Operacion cancelada.")
            return
        self._llamar("api_eliminar_depto", nombre)
        self._decir(f"Departamento eliminado: {nombre}")

    # ===========================================================
    # 2. Jerarquia y aprobaciones
    # ===========================================================
    def _menu_jerarquia(self) -> None:
        self._bucle(
            "Jerarquia y aprobaciones",
            [
                ("1", "Cadena de mando", self._jerarquia_cadena),
                ("2", "Subordinados", self._jerarquia_subordinados),
                ("3", "¿Puede aprobar?", self._jerarquia_puede),
                ("4", "Quien puede aprobar", self._jerarquia_quien),
                ("5", "Asignar jefe", self._jerarquia_asignar),
                ("6", "Quitar jefe", self._jerarquia_quitar),
            ],
        )

    def _jerarquia_cadena(self) -> None:
        self._pintar(tablas.tabla_personas(self._llamar("api_cadena_de_mando", self._texto("Id del empleado:"))))

    def _jerarquia_subordinados(self) -> None:
        self._pintar(tablas.tabla_personas(self._llamar("api_subordinados", self._texto("Id del jefe:"))))

    def _jerarquia_puede(self) -> None:
        datos = self._llamar(
            "api_puede_aprobar",
            self._texto("Id del aprobador:"),
            self._texto("Id del solicitante:"),
            self._texto("Tipo de solicitud:"),
        )
        self._decir("Puede aprobar." if datos.get("puede") else "No puede aprobar.")
        if datos.get("motivo"):
            self._decir(f"Motivo: {datos['motivo']}")

    def _jerarquia_quien(self) -> None:
        datos = self._llamar(
            "api_quien_puede_aprobar", self._texto("Id del solicitante:"), self._texto("Tipo de solicitud:")
        )
        self._pintar(tablas.tabla_personas(datos))

    def _jerarquia_asignar(self) -> None:
        datos = self._llamar(
            "api_asignar_jefe", self._texto("Id del empleado:"), self._texto("Id del nuevo jefe:")
        )
        self._decir(f"{datos.get('emp')} ahora responde ante {datos.get('jefe')}.")

    def _jerarquia_quitar(self) -> None:
        datos = self._llamar("api_quitar_jefe", self._texto("Id del empleado:"))
        self._decir(f"{datos.get('emp')} ya no tiene jefe directo.")

    # ===========================================================
    # 3. Certificaciones y ausencias
    # ===========================================================
    def _menu_certificaciones(self) -> None:
        self._bucle(
            "Certificaciones y ausencias",
            [
                ("1", "Alertas de certificaciones", self._alertas),
                ("2", "Listar certificaciones de un empleado", self._certs_listar),
                ("3", "Agregar certificacion", self._certs_agregar),
                ("4", "Renovar certificacion", self._certs_renovar),
                ("5", "Eliminar certificacion", self._certs_eliminar),
                ("6", "Listar ausencias de un empleado", self._ausencias_listar),
                ("7", "Agregar ausencia", self._ausencias_agregar),
                ("8", "Eliminar ausencia", self._ausencias_eliminar),
                ("9", "Tipos de ausencia", self._ausencias_tipos),
            ],
        )

    def _alertas(self) -> None:
        self._pintar(tablas.tabla_alertas(self._llamar("api_alertas", self._fecha("Fecha de referencia (AAAA-MM-DD):"))))

    def _certs_listar(self) -> None:
        self._pintar(tablas.tabla_certificaciones(self._llamar("api_listar_certificaciones", self._texto("Id del empleado:"))))

    def _certs_agregar(self) -> None:
        datos = self._llamar(
            "api_agregar_certificacion",
            self._texto("Id del empleado:"),
            self._texto("Nombre de la certificacion:"),
            self._fecha("Fecha de vencimiento (AAAA-MM-DD):"),
        )
        self._decir(f"Certificacion registrada; vence el {datos.get('vence')}.")

    def _certs_renovar(self) -> None:
        datos = self._llamar(
            "api_renovar_certificacion",
            self._texto("Id del empleado:"),
            self._texto("Nombre de la certificacion:"),
            self._fecha("Nueva fecha de vencimiento (AAAA-MM-DD):"),
        )
        self._decir(f"Certificacion renovada; vence el {datos.get('vence')}.")

    def _certs_eliminar(self) -> None:
        emp = self._texto("Id del empleado:")
        cert = self._texto("Nombre de la certificacion:")
        if not self._confirmar(f"¿Eliminar la certificacion {cert} de {emp}?"):
            self._decir("Operacion cancelada.")
            return
        self._llamar("api_eliminar_certificacion", emp, cert)
        self._decir("Certificacion eliminada.")

    def _ausencias_listar(self) -> None:
        self._pintar(tablas.tabla_ausencias(self._llamar("api_listar_ausencias", self._texto("Id del empleado:"))))

    def _ausencias_agregar(self) -> None:
        datos = self._llamar(
            "api_agregar_ausencia",
            self._texto("Id del empleado:"),
            self._opcion("Tipo de ausencia:", self._tipos_ausencia()),
            self._fecha("Fecha de inicio (AAAA-MM-DD):"),
            self._fecha("Fecha de fin (AAAA-MM-DD):"),
        )
        self._decir(f"Ausencia registrada: {datos.get('tipo')} ({datos.get('inicio')} a {datos.get('fin')}).")

    def _ausencias_eliminar(self) -> None:
        emp = self._texto("Id del empleado:")
        inicio = self._fecha("Fecha de inicio de la ausencia (AAAA-MM-DD):")
        if not self._confirmar(f"¿Eliminar la ausencia de {emp} que empieza el {inicio}?"):
            self._decir("Operacion cancelada.")
            return
        self._llamar("api_eliminar_ausencia", emp, inicio)
        self._decir("Ausencia eliminada.")

    def _ausencias_tipos(self) -> None:
        for tipo in self._tipos_ausencia():
            self._decir(f"- {tipo}")

    # ===========================================================
    # 4. Turnos y restricciones
    # ===========================================================
    def _menu_turnos(self) -> None:
        self._bucle(
            "Turnos y restricciones",
            [
                ("1", "Catalogo de turnos", self._turnos_catalogo),
                ("2", "Dias de la semana", self._turnos_dias),
                ("3", "Cobertura requerida", self._cobertura_listar),
                ("4", "Establecer cobertura", self._cobertura_establecer),
                ("5", "Eliminar cobertura", self._cobertura_eliminar),
                ("6", "Disponibilidad de un empleado", self._disponibilidad_listar),
                ("7", "Agregar disponibilidad", self._disponibilidad_agregar),
                ("8", "Eliminar disponibilidad", self._disponibilidad_eliminar),
                ("9", "Preferencias de un empleado", self._preferencias_listar),
                ("10", "Establecer preferencia", self._preferencia_establecer),
                ("11", "Eliminar preferencia", self._preferencia_eliminar),
                ("12", "Asignaciones de una semana", self._asignaciones_listar),
                ("13", "Agregar asignacion", self._asignacion_agregar),
                ("14", "Eliminar asignacion", self._asignacion_eliminar),
                ("15", "¿Puede asignarse?", self._puede_asignarse),
                ("16", "Motivos de rechazo", self._motivos_rechazo),
            ],
        )

    def _turnos_catalogo(self) -> None:
        filas = [
            [t.get("turno", ""), f"{t.get('inicio')}:00", f"{t.get('fin')}:00", t.get("nocturno", "")]
            for t in self._llamar("api_catalogo_turnos")
        ]
        self._pintar(tablas.formatear_tabla(["turno", "inicio", "fin", "nocturno"], filas))

    def _turnos_dias(self) -> None:
        self._decir(", ".join(self._dias()))

    def _cobertura_listar(self) -> None:
        self._pintar(tablas.tabla_cobertura(self._llamar("api_cobertura")))

    def _cobertura_establecer(self) -> None:
        datos = self._llamar(
            "api_establecer_cobertura",
            self._texto("Departamento:"),
            self._elegir_turno(),
            self._entero("Minimo de empleados:", minimo=1),
        )
        self._decir(f"Cobertura: {datos.get('depto')} / {datos.get('turno')} = {datos.get('min')}")

    def _cobertura_eliminar(self) -> None:
        depto = self._texto("Departamento:")
        turno = self._elegir_turno()
        if not self._confirmar(f"¿Eliminar la cobertura de {depto} en {turno}?"):
            self._decir("Operacion cancelada.")
            return
        self._llamar("api_eliminar_cobertura", depto, turno)
        self._decir("Cobertura eliminada.")

    def _disponibilidad_listar(self) -> None:
        self._pintar(tablas.tabla_disponibilidad(self._llamar("api_disponibilidad", self._texto("Id del empleado:"))))

    def _disponibilidad_agregar(self) -> None:
        datos = self._llamar(
            "api_agregar_disponibilidad",
            self._texto("Id del empleado:"),
            self._elegir_dia(),
            self._elegir_turno(),
        )
        self._decir(f"Disponibilidad agregada: {datos.get('dia')} / {datos.get('turno')}.")

    def _disponibilidad_eliminar(self) -> None:
        emp = self._texto("Id del empleado:")
        dia = self._elegir_dia()
        turno = self._elegir_turno()
        self._llamar("api_eliminar_disponibilidad", emp, dia, turno)
        self._decir("Disponibilidad eliminada.")

    def _preferencias_listar(self) -> None:
        self._pintar(tablas.tabla_preferencias(self._llamar("api_preferencias", self._texto("Id del empleado:"))))

    def _preferencia_establecer(self) -> None:
        datos = self._llamar(
            "api_establecer_preferencia",
            self._texto("Id del empleado:"),
            self._elegir_turno(),
            self._entero("Peso (-5 a 5):", minimo=-5, maximo=5),
        )
        self._decir(f"Preferencia guardada: {datos.get('turno')} = {datos.get('peso')}.")

    def _preferencia_eliminar(self) -> None:
        emp = self._texto("Id del empleado:")
        turno = self._elegir_turno()
        self._llamar("api_eliminar_preferencia", emp, turno)
        self._decir("Preferencia eliminada.")

    def _asignaciones_listar(self) -> None:
        self._pintar(tablas.tabla_asignaciones(self._llamar("api_asignaciones", self._fecha("Semana (cualquier dia, AAAA-MM-DD):"))))

    def _asignacion_agregar(self) -> None:
        datos = self._llamar(
            "api_agregar_asignacion",
            self._texto("Id del empleado:"),
            self._fecha("Fecha (AAAA-MM-DD):"),
            self._elegir_turno(),
        )
        self._decir(f"Asignacion agregada: {datos.get('emp')} {datos.get('fecha')} {datos.get('turno')}.")

    def _asignacion_eliminar(self) -> None:
        emp = self._texto("Id del empleado:")
        fecha = self._fecha("Fecha (AAAA-MM-DD):")
        turno = self._elegir_turno()
        if not self._confirmar(f"¿Eliminar la asignacion de {emp} el {fecha} en {turno}?"):
            self._decir("Operacion cancelada.")
            return
        self._llamar("api_eliminar_asignacion", emp, fecha, turno)
        self._decir("Asignacion eliminada.")

    def _puede_asignarse(self) -> None:
        datos = self._llamar(
            "api_puede_asignarse",
            self._texto("Id del empleado:"),
            self._fecha("Fecha (AAAA-MM-DD):"),
            self._elegir_turno(),
        )
        if datos.get("puede"):
            self._decir("El empleado puede cubrir ese turno.")
        else:
            self._decir("El empleado NO puede cubrir ese turno:")
            for motivo in datos.get("motivos") or []:
                self._decir(f"- {motivo}")

    def _motivos_rechazo(self) -> None:
        motivos = self._llamar(
            "api_motivos_rechazo",
            self._texto("Id del empleado:"),
            self._fecha("Fecha (AAAA-MM-DD):"),
            self._elegir_turno(),
        )
        if not motivos:
            self._decir("No hay motivos de rechazo.")
        else:
            for motivo in motivos:
                self._decir(f"- {motivo}")

    # ===========================================================
    # 5. Planificador
    # ===========================================================
    def _menu_planificador(self) -> None:
        self._bucle(
            "Planificador de turnos",
            [
                ("1", "Planificar una semana", self._planificar_semana),
                ("2", "Ver plan pendiente", self._ver_plan_pendiente),
                ("3", "Verificar plan pendiente", self._verificar_plan_pendiente),
                ("4", "Confirmar plan pendiente", self._confirmar_plan_pendiente),
                ("5", "Descartar plan pendiente", self._descartar_plan_pendiente),
                ("6", "Ver plan confirmado de una semana", self._ver_plan_semana),
                ("7", "Explicar un hueco", self._explicar_hueco),
                ("8", "Registrar ausencia y replanificar", self._replanificar_ausencia),
            ],
        )

    def _mostrar_plan(self, datos: dict[str, Any]) -> None:
        empleados = self._llamar("api_listar_empleados")
        self._decir(tablas.tabla_plan(datos, empleados))
        self._decir("")
        self._pintar(tablas.tabla_huecos(datos.get("huecos") or []))

    def _planificar_semana(self) -> None:
        semana = self._fecha("Semana a planificar (cualquier dia, AAAA-MM-DD):")
        self._decir("Planificando... puede tardar unos segundos.")
        datos = self._llamar("api_planificar_semana", semana)
        self._mostrar_plan(datos)
        self._acciones_plan_pendiente()

    def _acciones_plan_pendiente(self) -> None:
        while True:
            accion = self._texto(
                "Accion: [v] verificar, [c] confirmar, [d] descartar, Enter para volver:",
                defecto="",
            )
            if not accion:
                return
            accion = accion.lower()
            if accion == "v":
                self._verificar_plan_pendiente()
            elif accion == "c":
                if self._confirmar_plan_pendiente(confirmar=True):
                    return
            elif accion == "d":
                if self._descartar_plan_pendiente(confirmar=True):
                    return
            else:
                self._decir("Accion no valida.")

    def _ver_plan_pendiente(self) -> None:
        datos = self._llamar("api_plan_pendiente")
        self._mostrar_plan(datos)

    def _verificar_plan_pendiente(self) -> None:
        datos = self._llamar("api_verificar_plan_pendiente")
        if datos.get("valido"):
            self._decir("El plan pendiente es valido: no incumple restricciones.")
            return
        self._decir("El plan pendiente tiene violaciones:")
        self._pintar(tablas.tabla_violaciones(datos.get("violaciones") or []))

    def _confirmar_plan_pendiente(self, confirmar: bool = False) -> bool:
        if not confirmar and not self._confirmar("¿Confirmar el plan pendiente?"):
            self._decir("Operacion cancelada.")
            return False
        datos = self._llamar("api_confirmar_plan_pendiente")
        self._decir("Plan confirmado y guardado en la base.")
        self._mostrar_plan(datos)
        return True

    def _descartar_plan_pendiente(self, confirmar: bool = False) -> bool:
        if not confirmar and not self._confirmar("¿Descartar el plan pendiente?"):
            self._decir("Operacion cancelada.")
            return False
        self._llamar("api_descartar_plan_pendiente")
        self._decir("Plan pendiente descartado.")
        return True

    def _ver_plan_semana(self) -> None:
        semana = self._fecha("Semana a consultar (cualquier dia, AAAA-MM-DD):")
        self._mostrar_plan(self._llamar("api_ver_plan_semana", semana))

    def _explicar_hueco(self) -> None:
        datos = self._llamar(
            "api_explicar_hueco",
            self._texto("Departamento:"),
            self._fecha("Fecha (AAAA-MM-DD):"),
            self._elegir_turno(),
        )
        self._pintar(tablas.tabla_explicaciones(datos))

    def _replanificar_ausencia(self) -> None:
        emp = self._texto("Id del empleado ausente:")
        tipo = self._opcion("Tipo de ausencia:", self._tipos_ausencia())
        inicio = self._fecha("Fecha de inicio (AAAA-MM-DD):")
        fin = self._fecha("Fecha de fin (AAAA-MM-DD):")
        if not self._confirmar(
            f"¿Registrar la ausencia de {emp} y replanificar las semanas afectadas?"
        ):
            self._decir("Operacion cancelada.")
            return
        self._decir("Replanificando... puede tardar unos segundos.")
        datos = self._llamar("api_registrar_ausencia_y_replanificar", emp, tipo, inicio, fin)
        self._decir("Asignaciones retiradas:")
        self._pintar(tablas.tabla_asignaciones(datos.get("afectadas") or []))
        self._decir("")
        self._decir("Nuevas asignaciones:")
        self._pintar(tablas.tabla_asignaciones(datos.get("nuevas") or []))
        self._decir("")
        self._decir("Huecos restantes:")
        self._pintar(tablas.tabla_huecos(datos.get("huecos") or []))

    # ===========================================================
    # 6. Desempeno
    # ===========================================================
    def _menu_desempeno(self) -> None:
        self._bucle(
            "Desempeno",
            [
                ("1", "Evaluacion de un empleado", self._desempeno_evaluacion),
                ("2", "Puntuaciones de un empleado", self._desempeno_puntuaciones),
                ("3", "Registrar puntuacion", self._desempeno_registrar),
                ("4", "Modificar puntuacion", self._desempeno_modificar),
                ("5", "Eliminar puntuacion", self._desempeno_eliminar),
                ("6", "¿Es candidato a ascenso?", self._desempeno_candidato),
                ("7", "Recomendaciones", self._desempeno_recomendaciones),
                ("8", "Parametros de desempeno", self._desempeno_parametros),
            ],
        )

    def _desempeno_evaluacion(self) -> None:
        datos = self._llamar(
            "api_evaluacion", self._texto("Id del empleado:"), self._fecha("Fecha de referencia (AAAA-MM-DD):")
        )
        self._decir(f"Empleado: {datos.get('emp')}")
        self._decir(f"Clases: {', '.join(datos.get('clases') or []) or '(ninguna)'}")
        self._decir(f"Tendencia: {datos.get('tendencia')}")
        self._decir(f"Promedio: {datos.get('promedio')}")
        self._decir("Recomendaciones:")
        for recomendacion in datos.get("recomendaciones") or []:
            self._decir(f"- {recomendacion}")
        if not datos.get("recomendaciones"):
            self._decir("- (ninguna)")

    def _desempeno_puntuaciones(self) -> None:
        filas = [
            [p.get("periodo", ""), p.get("valor", "")]
            for p in self._llamar("api_puntuaciones", self._texto("Id del empleado:"))
        ]
        self._pintar(tablas.formatear_tabla(["periodo", "valor"], filas, alinear=["i", "d"]))

    def _desempeno_registrar(self) -> None:
        datos = self._llamar(
            "api_registrar_puntuacion",
            self._texto("Id del empleado:"),
            self._periodo(),
            self._entero("Puntuacion (0-100):", minimo=0, maximo=100),
        )
        self._decir(f"Puntuacion registrada en {datos.get('periodo')}: {datos.get('valor')}.")

    def _desempeno_modificar(self) -> None:
        datos = self._llamar(
            "api_modificar_puntuacion",
            self._texto("Id del empleado:"),
            self._periodo(),
            self._entero("Nueva puntuacion (0-100):", minimo=0, maximo=100),
        )
        self._decir(f"Puntuacion de {datos.get('periodo')} actualizada a {datos.get('valor')}.")

    def _desempeno_eliminar(self) -> None:
        emp = self._texto("Id del empleado:")
        periodo = self._periodo()
        if not self._confirmar(f"¿Eliminar la puntuacion de {emp} en {periodo}?"):
            self._decir("Operacion cancelada.")
            return
        self._llamar("api_eliminar_puntuacion", emp, periodo)
        self._decir("Puntuacion eliminada.")

    def _desempeno_candidato(self) -> None:
        datos = self._llamar(
            "api_candidato_a_ascenso", self._texto("Id del empleado:"),
            self._fecha("Fecha de referencia (AAAA-MM-DD):")
        )
        self._decir("Es candidato a ascenso." if datos.get("candidato") else "No es candidato a ascenso.")

    def _desempeno_recomendaciones(self) -> None:
        datos = self._llamar(
            "api_recomendaciones", self._texto("Id del empleado:"),
            self._fecha("Fecha de referencia (AAAA-MM-DD):")
        )
        if not datos:
            self._decir("No hay recomendaciones.")
        for recomendacion in datos:
            self._decir(f"- {recomendacion}")

    def _desempeno_parametros(self) -> None:
        self._menu_parametros(
            "Parametros de desempeno",
            "api_parametros_desempeno",
            "api_establecer_parametro_desempeno",
            "Estos parametros NO se guardan: vuelven a su valor por defecto al reiniciar.",
        )

    # ===========================================================
    # 7. Tareas y asignacion inteligente
    # ===========================================================
    def _menu_tareas(self) -> None:
        self._bucle(
            "Tareas y asignacion inteligente",
            [
                ("1", "Listar tareas", self._tareas_listar),
                ("2", "Alta de tarea", self._tarea_alta),
                ("3", "Modificar tarea", self._tarea_modificar),
                ("4", "Eliminar tarea", self._tarea_eliminar),
                ("5", "Habilidades de un empleado", self._habilidades_listar),
                ("6", "Establecer habilidad", self._habilidad_establecer),
                ("7", "Eliminar habilidad", self._habilidad_eliminar),
                ("8", "Ranking de candidatos para una tarea", self._tarea_ranking),
                ("9", "Mejor empleado para una tarea", self._tarea_mejor),
                ("10", "Excluidos de una tarea", self._tarea_excluidos),
                ("11", "Sugerir asignaciones", self._tareas_sugerir),
                ("12", "Confirmar sugerencias", self._tareas_confirmar_sugerencias),
                ("13", "Asignar tarea", self._tarea_asignar),
                ("14", "Desasignar tarea", self._tarea_desasignar),
                ("15", "Parametros de asignacion", self._tareas_parametros),
            ],
        )

    def _tareas_listar(self) -> None:
        estado = self._opcion("Estado:", ["todas", "pendiente", "en_progreso", "completada"])
        self._pintar(tablas.tabla_tareas(self._llamar("api_listar_tareas", estado)))

    def _tarea_alta(self) -> None:
        datos = self._llamar(
            "api_agregar_tarea",
            self._texto("Id de la tarea:"),
            self._texto("Descripcion:"),
            self._texto("Habilidad requerida:"),
            self._numero("Horas estimadas:", minimo=0),
            self._opcion("Prioridad:", ["alta", "media", "baja"]),
        )
        self._decir("Tarea creada:")
        self._pintar(tablas.tabla_tareas([datos]))

    def _tarea_modificar(self) -> None:
        ident = self._texto("Id de la tarea:")
        campo = self._opcion(
            "Campo a modificar:", ["descripcion", "habilidad", "horas", "prioridad", "estado"]
        )
        if campo == "horas":
            valor = str(self._numero("Nuevas horas:", minimo=0))
        elif campo == "prioridad":
            valor = self._opcion("Nueva prioridad:", ["alta", "media", "baja"])
        elif campo == "estado":
            valor = self._opcion("Nuevo estado:", ["pendiente", "en_progreso", "completada"])
        else:
            valor = self._texto("Nuevo valor:")
        datos = self._llamar("api_modificar_tarea", ident, campo, valor)
        self._decir("Tarea modificada:")
        self._pintar(tablas.tabla_tareas([datos]))

    def _tarea_eliminar(self) -> None:
        ident = self._texto("Id de la tarea:")
        if not self._confirmar(f"¿Eliminar la tarea {ident}?"):
            self._decir("Operacion cancelada.")
            return
        self._llamar("api_eliminar_tarea", ident)
        self._decir("Tarea eliminada.")

    def _habilidades_listar(self) -> None:
        self._pintar(tablas.tabla_habilidades(self._llamar("api_habilidades", self._texto("Id del empleado:"))))

    def _habilidad_establecer(self) -> None:
        datos = self._llamar(
            "api_establecer_habilidad",
            self._texto("Id del empleado:"),
            self._texto("Habilidad:"),
            self._entero("Nivel (1-5):", minimo=1, maximo=5),
        )
        self._decir(f"Habilidad {datos.get('habilidad')} fijada en nivel {datos.get('nivel')}.")

    def _habilidad_eliminar(self) -> None:
        emp = self._texto("Id del empleado:")
        habilidad = self._texto("Habilidad:")
        if not self._confirmar(f"¿Eliminar la habilidad {habilidad} de {emp}?"):
            self._decir("Operacion cancelada.")
            return
        self._llamar("api_eliminar_habilidad", emp, habilidad)
        self._decir("Habilidad eliminada.")

    def _tarea_ranking(self) -> None:
        datos = self._llamar(
            "api_ranking_tarea", self._texto("Id de la tarea:"), self._fecha("Fecha (AAAA-MM-DD):")
        )
        self._pintar(tablas.tabla_ranking(datos))

    def _tarea_mejor(self) -> None:
        datos = self._llamar(
            "api_mejor_empleado", self._texto("Id de la tarea:"), self._fecha("Fecha (AAAA-MM-DD):")
        )
        self._decir(f"Mejor candidato: {datos.get('emp')} (puntaje {datos.get('puntaje')}).")

    def _tarea_excluidos(self) -> None:
        datos = self._llamar(
            "api_excluidos_tarea", self._texto("Id de la tarea:"), self._fecha("Fecha (AAAA-MM-DD):")
        )
        self._pintar(tablas.tabla_excluidos(datos))

    def _tareas_sugerir(self) -> None:
        datos = self._llamar("api_sugerir_asignaciones", self._fecha("Fecha (AAAA-MM-DD):"))
        self._decir(f"Sugerencias para {datos.get('fecha')}:")
        self._pintar(tablas.tabla_sugerencias(datos.get("sugerencias") or []))
        self._decir("Usa la opcion 12 para confirmarlas.")

    def _tareas_confirmar_sugerencias(self) -> None:
        fecha = self._fecha("Fecha de las sugerencias (AAAA-MM-DD):")
        if not self._confirmar(f"¿Confirmar las sugerencias de {fecha}?"):
            self._decir("Operacion cancelada.")
            return
        datos = self._llamar("api_confirmar_sugerencias", fecha)
        self._decir("Sugerencias confirmadas:")
        self._pintar(tablas.tabla_sugerencias(datos.get("sugerencias") or []))

    def _tarea_asignar(self) -> None:
        datos = self._llamar(
            "api_asignar_tarea",
            self._texto("Id de la tarea:"),
            self._texto("Id del empleado:"),
            self._fecha("Fecha (AAAA-MM-DD):"),
        )
        self._decir(f"Tarea {datos.get('tarea')} asignada a {datos.get('emp')}.")

    def _tarea_desasignar(self) -> None:
        tarea = self._texto("Id de la tarea:")
        fecha = self._fecha("Fecha (AAAA-MM-DD):")
        if not self._confirmar(f"¿Quitar el responsable de la tarea {tarea}?"):
            self._decir("Operacion cancelada.")
            return
        self._llamar("api_desasignar_tarea", tarea, fecha)
        self._decir("Tarea desasignada.")

    def _tareas_parametros(self) -> None:
        self._menu_parametros(
            "Parametros de asignacion",
            "api_parametros_asignacion",
            "api_establecer_parametro_asignacion",
            "Estos parametros NO se guardan: vuelven a su valor por defecto al reiniciar.",
        )

    # ===========================================================
    # 8. Metricas y nomina
    # ===========================================================
    def _menu_metricas(self) -> None:
        self._bucle(
            "Metricas y nomina",
            [
                ("1", "Indicadores de una semana", self._metricas_indicadores),
                ("2", "Horas por empleado", self._metricas_horas),
                ("3", "Equidad de la semana", self._metricas_equidad),
                ("4", "Nomina de un empleado", self._metricas_nomina_empleado),
                ("5", "Nomina de una semana", self._metricas_nomina_semana),
                ("6", "Nomina de un mes", self._metricas_nomina_mes),
                ("7", "Ausentismo", self._metricas_ausentismo),
                ("8", "Cobertura de la semana", self._metricas_cobertura),
                ("9", "Violaciones evitadas", self._metricas_violaciones),
                ("10", "Parametros de nomina", self._metricas_parametros),
            ],
        )

    def _metricas_indicadores(self) -> None:
        datos = self._llamar("api_indicadores_semana", self._fecha("Semana (AAAA-MM-DD):"))
        self._decir(tablas.tabla_indicadores(datos))
        self._decir("")
        self._decir("Horas por empleado:")
        filas = [[h.get("emp", ""), h.get("horas", "")] for h in datos.get("horas") or []]
        self._pintar(tablas.formatear_tabla(["emp", "horas"], filas, alinear=["i", "d"]))

    def _metricas_horas(self) -> None:
        datos = self._llamar("api_horas_semana", self._fecha("Semana (AAAA-MM-DD):"))
        filas = [[h.get("emp", ""), h.get("horas", "")] for h in datos]
        self._pintar(tablas.formatear_tabla(["emp", "horas"], filas, alinear=["i", "d"]))

    def _metricas_equidad(self) -> None:
        datos = self._llamar("api_equidad_semana", self._fecha("Semana (AAAA-MM-DD):"))
        if datos.get("sin_datos"):
            self._decir("Sin datos para calcular la equidad.")
            return
        self._decir(
            "Equidad: n={n}, media={media}, varianza={varianza}, desviacion={desviacion}, "
            "minimo={minimo}, maximo={maximo}".format(**datos)
        )

    def _metricas_nomina_empleado(self) -> None:
        datos = self._llamar(
            "api_nomina_empleado", self._texto("Id del empleado:"),
            self._fecha("Semana (AAAA-MM-DD):"), []
        )
        self._decir(tablas.tabla_nomina_empleado(datos))

    def _metricas_nomina_semana(self) -> None:
        datos = self._llamar("api_nomina_semana", self._fecha("Semana (AAAA-MM-DD):"))
        self._pintar(tablas.tabla_nomina(datos.get("empleados") or [], datos.get("total")))

    def _metricas_nomina_mes(self) -> None:
        datos = self._llamar("api_nomina_mes", self._periodo())
        self._pintar(tablas.tabla_nomina(datos.get("empleados") or [], datos.get("total")))

    def _metricas_ausentismo(self) -> None:
        datos = self._llamar(
            "api_ausentismo", self._fecha("Desde (AAAA-MM-DD):"), self._fecha("Hasta (AAAA-MM-DD):")
        )
        self._decir(
            f"Ausentes: {datos.get('ausentes')} de {datos.get('posibles')} posibles "
            f"(tasa {datos.get('tasa')})."
        )
        filas = [[f.get("tipo", ""), f.get("cantidad", "")] for f in datos.get("por_tipo") or []]
        if filas:
            self._pintar(tablas.formatear_tabla(["tipo", "cantidad"], filas, alinear=["i", "d"]))

    def _metricas_cobertura(self) -> None:
        datos = self._llamar("api_cobertura_semana", self._fecha("Semana (AAAA-MM-DD):"))
        self._decir(
            f"Cobertura: {datos.get('cubiertas')}/{datos.get('requeridas')} "
            f"({datos.get('porcentaje')}%)."
        )
        por_depto = [
            [d.get("depto", ""), d.get("requeridas", ""), d.get("cubiertas", ""), d.get("porcentaje", "")]
            for d in datos.get("por_depto") or []
        ]
        if por_depto:
            self._decir("Por departamento:")
            self._pintar(tablas.formatear_tabla(
                ["depto", "requeridas", "cubiertas", "porcentaje"], por_depto,
                alinear=["i", "d", "d", "d"],
            ))
        incompletos = datos.get("incompletos") or []
        if incompletos:
            self._decir("Puestos incompletos:")
            self._pintar(tablas.tabla_huecos(incompletos))

    def _metricas_violaciones(self) -> None:
        datos = self._llamar("api_violaciones_evitadas", self._fecha("Semana (AAAA-MM-DD):"))
        self._pintar(tablas.tabla_conteo(datos))

    def _metricas_parametros(self) -> None:
        self._menu_parametros(
            "Parametros de nomina",
            "api_parametros_nomina",
            "api_establecer_parametro_nomina",
            "Estos parametros NO se guardan: vuelven a su valor por defecto al reiniciar.",
        )

    def _menu_parametros(self, titulo: str, listar: str, establecer: str, aviso: str) -> None:
        """Submenu comun para parametros no persistentes."""
        while True:
            eleccion = self._menu(
                titulo, [("1", "Listar parametros"), ("2", "Cambiar un parametro")]
            )
            if eleccion == "0":
                return
            try:
                if eleccion == "1":
                    self._pintar(tablas.tabla_parametros(self._llamar(listar)))
                else:
                    self._decir(aviso)
                    parametros = self._llamar(listar)
                    nombre = self._opcion(
                        "Parametro:", [p.get("nombre", "") for p in parametros]
                    )
                    valor = self._numero("Nuevo valor:")
                    datos = self._llamar(establecer, nombre, valor)
                    self._decir(f"Parametro {datos.get('nombre')} = {datos.get('valor')}.")
                    self._decir(aviso)
            except ent.EntradaCancelada:
                self._decir("Operacion cancelada.")
            except (puente.ErrorRRHH, puente.ErrorPuente) as error:
                self._error(error)

    # ===========================================================
    # 9. Sistema y persistencia
    # ===========================================================
    def _menu_sistema(self) -> None:
        self._bucle(
            "Sistema y persistencia",
            [
                ("1", "Resumen de datos", self._sistema_resumen),
                ("2", "Version de SWI-Prolog", self._sistema_version),
                ("3", "Ruta del archivo de estado", self._sistema_ruta),
                ("4", "Fijar ruta del archivo de estado", self._sistema_fijar_ruta),
                ("5", "Guardar estado ahora", self._sistema_guardar),
                ("6", "Cargar estado desde archivo", self._sistema_cargar),
            ],
        )

    def _sistema_resumen(self) -> None:
        datos = self._llamar("api_resumen")
        filas = [
            ["empleados", datos.get("empleados", 0)],
            ["departamentos", datos.get("deptos", 0)],
            ["cargos", datos.get("cargos", 0)],
            ["tareas", datos.get("tareas", 0)],
            ["asignaciones", datos.get("asignaciones", 0)],
            ["certificaciones", datos.get("certificaciones", 0)],
            ["ausencias", datos.get("ausencias", 0)],
            ["puntuaciones", datos.get("puntuaciones", 0)],
            ["habilidades", datos.get("habilidades", 0)],
        ]
        self._pintar(tablas.formatear_tabla(["dato", "cantidad"], filas, alinear=["i", "d"]))
        self._decir(f"Archivo de estado: {datos.get('ruta', '')}")

    def _sistema_version(self) -> None:
        datos = self._llamar("api_version")
        self._decir(
            f"SWI-Prolog {datos.get('swipl')} "
            f"(fecha del sistema: {datos.get('anio')}-{datos.get('mes'):02d}-{datos.get('dia'):02d})"
        )

    def _sistema_ruta(self) -> None:
        datos = self._llamar("api_ruta_estado")
        self._decir(f"Estado en: {datos.get('ruta')}")

    def _sistema_fijar_ruta(self) -> None:
        ruta = self._texto("Nueva ruta absoluta del archivo de estado:")
        if not self._confirmar(f"¿Guardar el estado en {ruta}?"):
            self._decir("Operacion cancelada.")
            return
        datos = self._llamar("api_fijar_ruta_estado", ruta)
        self._decir(f"Ruta de estado fijada en: {datos.get('ruta')}")

    def _sistema_guardar(self) -> None:
        datos = self._llamar("api_guardar")
        self._decir(f"Estado guardado en {datos.get('ruta')}.")

    def _sistema_cargar(self) -> None:
        self._decir(
            "ATENCION: cargar un estado reemplaza TODA la base actual "
            "(empleados, turnos, tareas, ...)."
        )
        if not self._confirmar("¿Cargar el archivo de estado y descartar los cambios actuales?"):
            self._decir("Operacion cancelada.")
            return
        datos = self._llamar("api_cargar")
        self._decir(f"Estado cargado desde {datos.get('ruta')}.")


def main() -> int:
    """Punto de entrada: configura UTF-8, arranca el puente y la consola."""
    for flujo in (sys.stdout, sys.stderr):
        try:
            flujo.reconfigure(encoding="utf-8")
        except (AttributeError, OSError):
            pass

    try:
        puente.iniciar()
    except puente.ErrorPuente as error:
        print(f"No se pudo iniciar el motor Prolog: {error}")
        return 1

    try:
        Consola().ejecutar()
    except KeyboardInterrupt:
        print("\nInterrumpido.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
