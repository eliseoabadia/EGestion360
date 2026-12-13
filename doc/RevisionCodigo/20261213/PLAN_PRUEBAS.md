# Plan de pruebas posterior a las mejoras

> Ejecución posterior: ver [CIERRE.md](CIERRE.md) y [MANUAL.md](MANUAL.md). El contenido siguiente conserva la planificación inicial.

Fecha: 13/12/2026. Estado: **propuesto, no ejecutado en esta entrega**. Relación con mejoras: [PLAN_MEJORAS.md](PLAN_MEJORAS.md).

## Secuencia de cada entrega

1. Conservar evidencia de la línea base y cambios locales. Confirmar entorno de desarrollo, empresa, ejercicio y responsables autorizados; no guardar credenciales en archivos.
2. Para un bug, añadir y ejecutar el caso que lo reproduce antes de corregirlo. Una señal de análisis estático no se convierte en bug funcional hasta confirmarla.
3. Aplicar la mejora y ejecutar primero las pruebas específicas indicadas abajo.
4. Compilar API y frontend afectados. Ejecutar regresiones de contratos, permisos y flujo completo; luego aceptación visual cuando se cambie interfaz/reporte.
5. Comprobar integridad y auditoría después de revertir las pruebas negativas. Adjuntar resultados, fallos, omitidas y evidencias por fecha. Avanzar a la siguiente entrega solo con los casos obligatorios aprobados.

La evidencia histórica de 58 casos dirigidos es una referencia, no un resultado nuevo. No ejecutar a ciegas toda la suite SQL antes de corregir M03: hay expectativas históricas incompatibles con la póliza única.

## Casos por mejora

| ID | Mejora | Casos y forma de comprobarlos | Resultado obligatorio |
|---|---|---|---|
| T01 | M01 | Identidad con permiso, autenticada sin la acción y ajena a empresa. GET lista/ID, paginación, buscar, POST, PUT y DELETE. Verificar políticas declaradas y solicitudes HTTP reales; mantener aislamiento de datos. | Anónimo 401; autenticado sin permiso 403. Ningún rechazo altera datos. La respuesta de negocio y el estado HTTP coinciden. Un rol de consulta no escribe. |
| T02 | M02 | Dos conexiones y barreras deterministas entre lectura inicial y escritura. Casos: contrato desactivado/cerrado, saldo que cambia por factura, liberación simultánea, saldo cero y positivo, reintento tras respuesta perdida, rollback ante fallo de contabilización. | Solo un efecto confirmado; saldo recalculado dentro de la transacción; cierre y liberación atómicos; no sobreliberar ni duplicar etapa/detalles. Auditoría y póliza general conservadas. |
| T03 | M03 | Adaptar `ContratoLiberacionSqlTests` y revisar otras pruebas por nombres/expectativas de cabeceras antiguas. Resolver la póliza por requisición, no por ID absorbido. Ejecutar prueba de gasto corriente y patrimonial. | Una cabecera, etapa de liberación balanceada, todos los movimientos previos preservados y reintento sin duplicar. Pruebas compatibles con el esquema vigente. |
| T04 | M04/M07 | Comparar respuestas JSON antes/después, nulos, campos de control, FK/empresa, periodos, decimales, estados y errores. Registrar consumidores afectados, mapeos y DI. Repetir métricas Roslyn sobre todo el conjunto extraído. | Contratos y comportamiento público conservados; sin regenerar modelos EF por estilo; auditoría original intacta. La reducción de líneas de un padre no oculta código en otros archivos. |
| T05 | M05 | Empresas propia/ajena/sin empresa, filtros del cliente con IDs ajenos, búsqueda, conteo, orden y paginación; consulta individual y exportación. Comparar SQL y resultados con volúmenes crecientes. | Alcance aplicado antes de count/page; resultados y totales equivalentes; cero datos de otra empresa. Informar consultas/filas/tiempo/memoria, sin promesas de rendimiento. |
| T06 | M06/M07 | Exportación individual y concurrente; cancelación y error de lectura. Contrastar cada movimiento, cuenta, concepto, importe, estado, fecha, folio anterior y referencia de reversa contra SQL independiente. Incluir renglones inactivos y póliza inicial sin movimientos. | Todos los detalles impresos una vez; orden por fecha contable; solo activos en totales; documentos y reversas completos; cero recortes. No convertir errores en PDF vacío exitoso. |
| T07 | M08 | Navegador con API real para aceptación y simulada solo para variaciones visuales. Alta/edición/consulta bloqueada, carga/error/vacío, doble clic, pérdida de red, cambio rápido de empresa, recarga y respuestas atrasadas. Escritorio/tableta/móvil, dos temas, teclado y último control del modal. | Sin acciones incompatibles con estado; captura conservada ante error; indicadores liberados; sin datos del contexto anterior ni solapamientos; tabla, búsqueda, columnas, exportación y paginación conservadas. Capturas antes de guardar en el manual. |
| T08 | M09 | Verificar artefactos y forma de inicio de EG.Builder. Si hay publicación autorizada, probar acceso anónimo y actor permitido desde el destino real. Revisar que no quede incluido por accidente en el paquete empresarial. | Herramienta de desarrollo con acceso apropiado y destino explícito. No asumir exposición pública a partir de una anotación. No reiniciar servicios como prueba inicial. |
| T09 | M10/M11 | Ejecutar el flujo y la matriz de reversas de la sección siguiente. Incluir recepción parcial/completa/repetida, falta de presupuesto, proveedor/FK inválidos, bien asignado, conteo abierto/cerrado, resguardo e histórico. Salida con varias requisiciones conserva rechazo mientras no haya regla autorizada. | Una póliza por requisición en cada paso; ningún documento o detalle de otra requisición; reversas exactas y trazables; existencias y patrimonio consistentes. |
| T10 | M12, al final | Revisar procedimiento y contratos de `NOM.AltaPersonaModalidad`; tres modalidades con sus datos obligatorios, identidad inactiva, relaciones inválidas, duplicados, fechas y transacción revertida ante fallo. | Alta válida por modalidad y errores controlados sin escrituras parciales. No reactivar personas ni alterar disponibilidad de otros módulos para facilitar la prueba. |

## Flujo completo y matriz de reversas

Preparar expedientes independientes cuando los estados o dependencias lo requieran. No suponer que todas las etapas admiten una reversa aislada; derivar el orden de dependencias de servicios/SP y registrar el rechazo cuando corresponde.

| Etapa | Comprobar al avanzar | Comprobar al revertir o rechazar |
|---|---|---|
| Presupuesto/anteproyecto | Partida, programa, área, mensualización, suficiencia y acciones según autorización. | No duplicar autorización ni permitir edición bloqueada; conservar historial presupuestal. |
| Requisición/cotizaciones | Misma cabecera general desde el inicio; artículos, cantidades y cada oferta completos. | Referencias cruzadas y cambios de raíz rechazados; documentos históricos consultables. |
| Suficiencia/autorización | Importe disponible, distribución, empresa y estado. | Dependencias vigentes impiden reversa indebida; el regreso autorizado conserva la historia. |
| Contrato/compromiso | Una etapa de compromiso; autorización y concurrencia; montos por partida y mes. | Reintento sin nuevo compromiso; estado bajo bloqueo y auditoría intacta. |
| Orden/recepción/almacén | Misma requisición y póliza, cantidades ordenadas/recibidas, ingreso y reintento. | Rechazar exceso o etapa incompatible; movimientos/contrapartidas según regla existente; no perder historial ni stock. |
| Factura/CLC/cheque/cobro | Detalles y aplicaciones individuales, importes, fecha de cobro y referencia. | Regreso integral hasta requisición con contrapartidas por original; referencia y evidencia del cobro conservadas. |
| Remanente | Cálculo actualizado, distribución y una sola liberación. | Fallo revierte cierre, detalles y contabilidad juntos; reintento conserva auditoría. |
| Conteo cíclico | Responsable válido, captura, diferencias y cierre. | Ajustes con autorización real; cambios de estado inválidos rechazados; histórico no borrado. |
| Resguardo/histórico | Asignación, responsable, bien y ubicación; consulta de cada evento. | Devolución/reversa conserva asignación y devolución, fecha/actor y vínculos de origen/destino. |
| PDF final | Folio general y aliases, cada movimiento/documento y totales contrastados con SQL. | Incluir todos los documentos inactivos y cada reversa, sin sustituirlos por un resumen. |

## Ejecución y evidencias

Usar el proyecto `Tests/EG.UnidTest/EG.UnidTest.csproj`. Las clases relevantes están en el índice y en `Tests/EG.UnidTest/Business/`, `ApiCoreBS/` y `Presentation/`.

Comandos de compilación propuestos, desde la raíz:

```powershell
dotnet build BackEnd/EG.ApiCoreBS/EG.ApiCoreBS.csproj -c Release --no-restore
dotnet build FrontEnd/EG.Web/EG.Web.csproj -c Release --no-restore
```

Para una prueba específica, usar `dotnet test` con filtro por clase/método y guardar TRX/log. Las pruebas SQL requieren `EG_RUN_DEV_SQL_TESTS=1` y `EG_DEV_SQL_TEST_CONNECTION` configurada por un mecanismo local seguro; no escribir su valor en el manual ni reutilizar una conexión de producción. El filtro debe incorporar las clases nuevas y las antiguas ya adaptadas; no congelar para siempre un filtro que solo cubra las 58 pruebas históricas.

Después de cada cambio contable: `Scripts/Tests/20261210_ValidarPolizaUnica.sql` en modo lectura. Para PDF: exportador oficial, contrato de `Scripts/Tests/20261211_PolizaUnicaPdfExpected.sql`, auditoría `Tools/PolizaUnica/validate_pdf.py`, renderizado y revisión visual. Conservar archivos y checksum por ejecución, distinguiendo un documento persistido de un PDF de datos temporales revertidos.

La colección SQL existente evita paralelismo accidental entre expedientes compartidos; las pruebas de concurrencia mantienen dos conexiones expresas y sincronización verificable. No usar pausas largas como única prueba de bloqueo. Para pérdidas de red, comprobar resultado persistido antes de reintentar una escritura.

## Criterio de salida

- Casos específicos y regresiones aplicables aprobados, sin omisiones injustificadas; fallos y pruebas pendientes explícitos.
- Una cabecera por requisición; IDs y contenido de cada detalle, periodos, referencias, auditoría y reversas preservados.
- Permisos por acción y empresa verificados por servidor; ningún rechazo deja cambios parciales.
- PDF completo y UI modificada revisados; manual con capturas antes de guardar y secuencia de reversa.
- Escenarios negativos y fixtures temporales revertidos. Datos del happy path que el usuario autorizó conservar, identificados por folio. Antes de borrar existentes o hacer cambios irreversibles, pedir la confirmación solicitada por el usuario.
- No equiparar aprobación de desarrollo con instalación o aceptación en producción. La licencia temporal de Contabilidad no se amplía automáticamente.
