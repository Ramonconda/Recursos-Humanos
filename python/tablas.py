"""Tablas de texto plano para la consola (Fase 9, D6).

Sin dependencias externas: se alinean columnas con espacios y se usan los
nombres y acentos en espanol. El plan semanal se presenta por departamento,
con una fila por turno y una columna por dia.
"""

from __future__ import annotations

from datetime import date, timedelta
from typing import Any, Iterable, Mapping, Sequence

TURNOS = ("manana", "tarde", "noche")
ETIQUETA_TURNO = {"manana": "mañana", "tarde": "tarde", "noche": "noche"}
DIAS_CORTOS = ("lun", "mar", "mié", "jue", "vie", "sáb", "dom")


def formatear_tabla(
    cabeceras: Sequence[Any],
    filas: Iterable[Sequence[Any]],
    *,
    alinear: Sequence[str] | None = None,
) -> str:
    """Devuelve una tabla de texto con columnas alineadas.

    ``alinear`` acepta ``i`` (izquierda, por defecto), ``d`` (derecha) o ``c``
    (centro) por columna.
    """
    datos = [
        ["" if valor is None else str(valor) for valor in cabecera]
        for cabecera in [cabeceras, *filas]
    ]

    if not datos or not datos[0]:
        return ""

    ancho = max(len(fila) for fila in datos)
    for fila in datos:
        fila.extend([""] * (ancho - len(fila)))

    modos = list(alinear or [])
    modos.extend(["i"] * (ancho - len(modos)))

    tamanos = [max(len(fila[col]) for fila in datos) for col in range(ancho)]

    def pintar(fila: Sequence[str]) -> str:
        celdas = []
        for col, valor in enumerate(fila):
            if modos[col] == "d":
                celdas.append(valor.rjust(tamanos[col]))
            elif modos[col] == "c":
                celdas.append(valor.center(tamanos[col]))
            else:
                celdas.append(valor.ljust(tamanos[col]))
        return " | ".join(celdas).rstrip()

    lineas = [pintar(datos[0]), "-+-".join("-" * tamano for tamano in tamanos)]
    lineas.extend(pintar(fila) for fila in datos[1:])
    return "\n".join(lineas)


def _texto_depto(depto: str) -> str:
    return depto.replace("_", " ").capitalize()


def _fechas_semana(semana: str) -> list[date]:
    inicio = date.fromisoformat(semana)
    return [inicio + timedelta(days=indice) for indice in range(7)]


def tabla_plan(
    datos: Mapping[str, Any],
    empleados: Sequence[Mapping[str, Any]],
) -> str:
    """Tabla del plan semanal por departamento.

    ``datos`` es la respuesta de ``api_planificar_semana`` / ``api_ver_plan_semana``
    (``semana``, ``plan`` y ``huecos``). ``empleados`` es la lista de
    ``api_listar_empleados`` para traducir id -> nombre y departamento.
    """
    semana = str(datos.get("semana", ""))
    plan = datos.get("plan") or []
    huecos = datos.get("huecos") or []

    if not semana:
        return "(sin semana)"

    nombres = {emp["id"]: emp.get("nombre", emp["id"]) for emp in empleados}
    depto_de = {emp["id"]: emp.get("depto", "") for emp in empleados}

    asignados: dict[tuple[str, str, str], list[str]] = {}
    for fila in plan:
        depto = depto_de.get(fila.get("emp", ""), "")
        clave = (depto, fila.get("fecha", ""), fila.get("turno", ""))
        asignados.setdefault(clave, []).append(nombres.get(fila.get("emp", ""), fila.get("emp", "")))

    faltantes: dict[tuple[str, str, str], int] = {}
    for hueco in huecos:
        clave = (hueco.get("depto", ""), hueco.get("fecha", ""), hueco.get("turno", ""))
        faltantes[clave] = faltantes.get(clave, 0) + int(hueco.get("faltan", 0))

    departamentos = sorted({clave[0] for clave in list(asignados) + list(faltantes)})
    if not departamentos:
        return f"Sin asignaciones en la semana del {semana}."

    fechas = _fechas_semana(semana)
    cabeceras = ["turno"] + [
        f"{DIAS_CORTOS[indice]} {fecha.day:02d}" for indice, fecha in enumerate(fechas)
    ]

    bloques: list[str] = []
    for depto in departamentos:
        filas: list[list[str]] = []
        for turno in TURNOS:
            fila = [ETIQUETA_TURNO[turno]]
            for fecha in fechas:
                clave = (depto, fecha.isoformat(), turno)
                personas = asignados.get(clave, [])
                faltan = faltantes.get(clave, 0)
                if personas and faltan:
                    celda = ", ".join(personas) + f" (FALTAN {faltan})"
                elif personas:
                    celda = ", ".join(personas)
                elif faltan:
                    celda = f"FALTAN {faltan}"
                else:
                    celda = "—"
                fila.append(celda)
            filas.append(fila)
        bloques.append(
            f"{_texto_depto(depto)} – semana del {semana}\n"
            + formatear_tabla(cabeceras, filas)
        )
    return "\n\n".join(bloques)


def tabla_huecos(huecos: Sequence[Mapping[str, Any]]) -> str:
    """Lista de huecos y, si vienen, sus motivos por empleado."""
    if not huecos:
        return "No hay huecos en la semana."
    cabeceras = ["depto", "fecha", "turno", "faltan"]
    filas = [
        [h.get("depto", ""), h.get("fecha", ""), ETIQUETA_TURNO.get(h.get("turno", ""), h.get("turno", "")), h.get("faltan", 0)]
        for h in huecos
    ]
    return formatear_tabla(cabeceras, filas)


def tabla_explicaciones(explicaciones: Sequence[Mapping[str, Any]]) -> str:
    """Motivos por los que cada empleado no puede cubrir un hueco."""
    if not explicaciones:
        return "Ningun empleado del departamento tiene motivos de rechazo."
    lineas = []
    for fila in explicaciones:
        motivos = ", ".join(fila.get("motivos") or [])
        lineas.append(f"- {fila.get('emp', '')}: {motivos}")
    return "\n".join(lineas)


def tabla_empleados(empleados: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["id", "nombre", "cargo", "depto", "salario", "ingreso"]
    filas = [
        [e.get("id", ""), e.get("nombre", ""), e.get("cargo", ""), e.get("depto", ""),
         e.get("salario", ""), e.get("ingreso", "")]
        for e in empleados
    ]
    return formatear_tabla(cabeceras, filas, alinear=["i", "i", "i", "i", "d", "i"])


def tabla_cargos(cargos: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["cargo", "max_horas", "descanso", "nivel"]
    filas = [[c.get("cargo", ""), c.get("max_horas", ""), c.get("descanso", ""), c.get("nivel", "")] for c in cargos]
    return formatear_tabla(cabeceras, filas, alinear=["i", "d", "d", "d"])


def tabla_deptos(deptos: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["depto", "jefe", "jefe_nombre"]
    filas = [[d.get("depto", ""), d.get("jefe", ""), d.get("jefe_nombre", "")] for d in deptos]
    return formatear_tabla(cabeceras, filas)


def tabla_personas(personas: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["id", "nombre", "cargo", "depto"]
    filas = [[p.get("id", ""), p.get("nombre", ""), p.get("cargo", ""), p.get("depto", "")] for p in personas]
    return formatear_tabla(cabeceras, filas)


def tabla_alertas(alertas: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["emp", "tipo", "nombre", "estado", "dias"]
    filas = [[a.get("emp", ""), a.get("tipo", ""), a.get("nombre", ""), a.get("estado", ""), a.get("dias", "")] for a in alertas]
    return formatear_tabla(cabeceras, filas, alinear=["i", "i", "i", "i", "d"])


def tabla_certificaciones(certs: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["certificacion", "vence"]
    filas = [[c.get("cert", ""), c.get("vence", "")] for c in certs]
    return formatear_tabla(cabeceras, filas)


def tabla_ausencias(ausencias: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["tipo", "inicio", "fin"]
    filas = [[a.get("tipo", ""), a.get("inicio", ""), a.get("fin", "")] for a in ausencias]
    return formatear_tabla(cabeceras, filas)


def tabla_cobertura(filas_datos: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["depto", "turno", "min"]
    filas = [
        [f.get("depto", ""), ETIQUETA_TURNO.get(f.get("turno", ""), f.get("turno", "")), f.get("min", "")]
        for f in filas_datos
    ]
    return formatear_tabla(cabeceras, filas, alinear=["i", "i", "d"])


def tabla_disponibilidad(filas_datos: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["dia", "turno"]
    filas = [[f.get("dia", ""), ETIQUETA_TURNO.get(f.get("turno", ""), f.get("turno", ""))] for f in filas_datos]
    return formatear_tabla(cabeceras, filas)


def tabla_preferencias(filas_datos: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["turno", "peso"]
    filas = [[ETIQUETA_TURNO.get(f.get("turno", ""), f.get("turno", "")), f.get("peso", "")] for f in filas_datos]
    return formatear_tabla(cabeceras, filas, alinear=["i", "d"])


def tabla_asignaciones(filas_datos: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["emp", "fecha", "turno"]
    filas = [
        [f.get("emp", ""), f.get("fecha", ""), ETIQUETA_TURNO.get(f.get("turno", ""), f.get("turno", ""))]
        for f in filas_datos
    ]
    return formatear_tabla(cabeceras, filas)


def tabla_tareas(tareas: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["id", "descripcion", "habilidad", "horas", "prioridad", "estado"]
    filas = [
        [t.get("id", ""), t.get("descripcion", ""), t.get("habilidad", ""), t.get("horas", ""),
         t.get("prioridad", ""), t.get("estado", "")]
        for t in tareas
    ]
    return formatear_tabla(cabeceras, filas, alinear=["i", "i", "i", "d", "i", "i"])


def tabla_habilidades(habilidades: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["habilidad", "nivel"]
    filas = [[h.get("habilidad", ""), h.get("nivel", "")] for h in habilidades]
    return formatear_tabla(cabeceras, filas, alinear=["i", "d"])


def tabla_ranking(ranking: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["emp", "puntaje", "habilidad", "carga", "desempeno"]
    filas = [
        [r.get("emp", ""), r.get("puntaje", ""), r.get("habilidad", ""), r.get("carga", ""), r.get("desempeno", "")]
        for r in ranking
    ]
    return formatear_tabla(cabeceras, filas, alinear=["i", "d", "d", "d", "d"])


def tabla_excluidos(excluidos: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["emp", "motivos"]
    filas = [[e.get("emp", ""), ", ".join(e.get("motivos") or [])] for e in excluidos]
    return formatear_tabla(cabeceras, filas)


def tabla_sugerencias(sugerencias: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["tarea", "emp", "puntaje"]
    filas = [
        [s.get("tarea", ""), s.get("emp", "") or "(sin candidato)", s.get("puntaje", "")]
        for s in sugerencias
    ]
    return formatear_tabla(cabeceras, filas, alinear=["i", "i", "d"])


def tabla_parametros(parametros: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["parametro", "valor"]
    filas = [[p.get("nombre", ""), p.get("valor", "")] for p in parametros]
    return formatear_tabla(cabeceras, filas, alinear=["i", "d"])


def tabla_nomina(filas_datos: Sequence[Mapping[str, Any]], total: Any = None) -> str:
    cabeceras = ["emp", "normales", "extras", "nocturnas", "pago_normal", "pago_extra", "recargo", "total"]
    filas = []
    for fila in filas_datos:
        nomina = fila.get("nomina") or {}
        filas.append([
            fila.get("emp", ""), nomina.get("normales", ""), nomina.get("extras", ""),
            nomina.get("nocturnas", ""), nomina.get("pago_normal", ""),
            nomina.get("pago_extra", ""), nomina.get("recargo", ""), nomina.get("total", ""),
        ])
    tabla = formatear_tabla(cabeceras, filas, alinear=["i", "d", "d", "d", "d", "d", "d", "d"])
    if total is not None:
        tabla += f"\nTotal: {total}"
    return tabla


def tabla_nomina_empleado(nomina: Mapping[str, Any]) -> str:
    return "\n".join(
        [
            f"Horas normales: {nomina.get('normales', 0)}",
            f"Horas extra: {nomina.get('extras', 0)}",
            f"Horas nocturnas: {nomina.get('nocturnas', 0)}",
            f"Pago normal: {nomina.get('pago_normal', 0)}",
            f"Pago extra: {nomina.get('pago_extra', 0)}",
            f"Recargo nocturno: {nomina.get('recargo', 0)}",
            f"Total: {nomina.get('total', 0)}",
        ]
    )


def tabla_violaciones(violaciones: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["emp", "fecha", "turno", "motivos"]
    filas = [
        [v.get("emp", ""), v.get("fecha", ""), ETIQUETA_TURNO.get(v.get("turno", ""), v.get("turno", "")),
         ", ".join(v.get("motivos") or [])]
        for v in violaciones
    ]
    return formatear_tabla(cabeceras, filas)


def tabla_conteo(conteo: Sequence[Mapping[str, Any]]) -> str:
    cabeceras = ["causa", "cantidad"]
    filas = [[c.get("causa", ""), c.get("cantidad", "")] for c in conteo]
    return formatear_tabla(cabeceras, filas, alinear=["i", "d"])


def tabla_indicadores(indicadores: Mapping[str, Any]) -> str:
    """Resumen legible de los indicadores semanales."""
    lineas = [f"Semana: {indicadores.get('semana', '')}"]
    equidad = indicadores.get("equidad") or {}
    if equidad.get("sin_datos"):
        lineas.append("Equidad: sin datos")
    else:
        lineas.append(
            "Equidad: media {media}, desviacion {desviacion}, minimo {minimo}, maximo {maximo}".format(
                media=equidad.get("media", "?"),
                desviacion=equidad.get("desviacion", "?"),
                minimo=equidad.get("minimo", "?"),
                maximo=equidad.get("maximo", "?"),
            )
        )
    nomina = indicadores.get("nomina") or {}
    lineas.append(f"Nomina semanal: total {nomina.get('total', 0)}")
    ausentismo = indicadores.get("ausentismo") or {}
    lineas.append(
        f"Ausentismo: {ausentismo.get('ausentes', 0)} de {ausentismo.get('posibles', 0)} "
        f"(tasa {ausentismo.get('tasa', 0)})"
    )
    cobertura = indicadores.get("cobertura") or {}
    lineas.append(
        f"Cobertura: {cobertura.get('cubiertas', 0)}/{cobertura.get('requeridas', 0)} "
        f"({cobertura.get('porcentaje', 0)}%)"
    )
    lineas.append("")
    lineas.append(tabla_conteo(indicadores.get("violaciones") or []))
    return "\n".join(lineas)
