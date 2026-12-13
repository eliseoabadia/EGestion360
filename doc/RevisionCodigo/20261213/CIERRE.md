# Aplicación del plan y resultados

Fecha: 13/12/2026. Trabajo coordinado con tres agentes; cambios integrados en el workspace, sin commit ni despliegue.

## 1. Diagnóstico y alcance

Se aplicaron las correcciones y mejoras del recorrido revisado: permisos, remanente, pruebas históricas, lectura de pertenencia, historial/exportación, pantalla de pólizas, generador, conteo/resguardo y validación final de Nómina. La división de salidas compartidas conserva el rechazo existente: no se inventó una regla de reparto.

El índice actualizado contiene 2,821 archivos y 16 proyectos. El inventario anterior se conserva en `indice-codigo-antes.json`; las métricas iniciales en `metricas-roslyn.json` y las posteriores en `metricas-despues.json`. Se revisaron los cambios de los agentes antes de integrarlos. El trabajo previo del usuario se conservó.

## 2. Trazabilidad del plan

| Mejora | Aplicación y comprobación |
|---|---|
| M01 | PolizaDetalle declara las siete políticas de acción coherentes con la cabecera. Pruebas de declaraciones y autorizador aprobadas. No se concedieron roles ni se crearon usuarios para probar permisos. |
| M02 | Liberación y cierre con saldo cero dentro de la transacción; contrato activo/estado, saldo y distribución releídos bajo bloqueo. Casos de saldo cero y actualizado a 5, copia desactualizada, contrato inactivo y dos conexiones aprobados. |
| M03 | Liberación y patrimonio usan cabecera general, etapas y reversas. Se corrigieron fixtures incompatibles con guardas vigentes, sin debilitar el producto. Recepción completa e idempotencia aprobadas. |
| M04 | Nueva interfaz Domain `IContratoRemanenteQueries`, snapshots sin EF y repositorio Infrastructure sobre el mismo contexto/transacción. Se exige transacción del llamador; aislamiento de empresa y propiedad transaccional probados. Extracción acotada, no reescritura de todos los servicios heredados. |
| M05 | Las lecturas de pertenencia usan subconsulta SQL componible en Infrastructure. Prueba de SQL generado y ejecución real demuestra que no se transporta un array de IDs para filtrar listados; count/paginación y empresa conservados. No se midió aceleración de tiempo/memoria. |
| M06 | Exportador oficial prepara el historial con `await`, propaga cancelación a consultas EF y dispone el reporte. Se conserva la interfaz síncrona requerida por el visor DevExpress. Equivalencia del historial, cancelación y exportación HTTP aprobadas. |
| M07 | Modelos del historial separados, una consulta al diccionario por detalle en lugar de varias; presentación y acceso a datos acotados con responsabilidades más claras. Se mantuvo la reflexión documental existente: no se sustituyó sin medición. |
| M08 | `Polizas.razor.cs`, manejo explícito de fallos, cancelación y respuestas tardías; selección obsoleta descartada. Resumen con rejilla adaptable corregido tras observar solape. Compilación, pruebas del lector de respuestas y navegador a 1020 y 390 px; temas claro/oscuro revisados. |
| M09 | EG.Builder no inicia fuera de Development y comprueba el entorno antes de configurar DB. Cinco casos del guard aprobados. No se publicó el generador ni se alteró IIS. |
| M10 | Conteo Iniciar/Completar/Cerrar y resguardo Crear/Devolver admiten transacción del llamador con savepoints, o propia cuando corresponde. Prueba positiva real con responsable existente, cierre, asignación/devolución, histórico y reintentos; negativas de conteo cerrado y bien inactivo. Todo con rollback. Las lecturas escaneadas son fixtures: no se certifica el dispositivo o la UI del escáner. |
| M11 | Se conserva y documenta el rechazo de salidas de varias requisiciones. El reparto automático necesita una decisión funcional; no se mezclaron pólizas para simular su soporte. |
| M12 | Ejecutado al final: tres modalidades de NOM.AltaPersonaModalidad, 20 validaciones SQL y dos rechazos adicionales sin transacción; 28 pruebas de contrato/controller. Procedimiento y conteos originales conservados. Sin alta HTTP/login de los usuarios temporales ni prueba visual de Nómina. |

Se aplicaron los criterios pertinentes de los skills de arquitectura, estándares, validación, SQL, autorizaciones, permisos, CRUD, diseño compacto, orientación operativa y recorrido completo. Los criterios de despliegue se respetaron manteniendo esta entrega en desarrollo. No se instalaron skills, no se crearon módulos ajenos ni se ejecutaron acciones de plugins sin relación con el ERP.

## 3. Rendimiento y métricas

Las métricas son sintácticas, no benchmarks. No se afirma mejora porcentual de velocidad ni cobertura completa del repositorio.

| Conjunto completo | Líneas antes/después | Suma de complejidad antes/después | Máximo antes/después |
|---|---|---|---|
| Polizas.razor + Polizas.razor.cs | 927 / 968 | 125 / 126 | 10 / 10 |
| PolizaHistoryReader + PolizaHistoryModels | 229 / 237 | 103 / 103 | 37 / 37 |

La separación hace explícitas responsabilidades; no se presenta el traslado de código como reducción de complejidad. El análisis posterior incluye 2,585 archivos C#/Razor, cero ciclos de proyectos y cuatro autocomprobaciones aprobadas. Persiste un archivo Razor parcialmente analizado por el extractor, no demostrado como error de compilación.

## 4. Arquitectura y compatibilidad

Se conservaron rutas públicas, DTOs, PagedResult, nombres de estados, precisión monetaria, periodos y auditoría. El repositorio del remanente reutiliza la conexión y la transacción del llamador; no crea una segunda unidad transaccional aparente. La consulta de pertenencia se compone con los genéricos existentes.

La arquitectura heredada conserva accesos directos a contexto en otros recorridos; esta entrega no certifica una migración total a repositorios. El callback síncrono del visor sigue existiendo por contrato del proveedor; la exportación HTTP usa la nueva ruta asíncrona.

## 5. Refactorización, compilación y pruebas

- **116 pruebas dirigidas de integración aprobadas**, ninguna fallida u omitida: `pruebas-aplicacion.txt`.
- **28 pruebas de Nómina aprobadas**, ninguna fallida u omitida: `nomina-pruebas-contrato-controller.txt`. En conjunto, 144 casos .NET dirigidos; no la suite completa del repositorio.
- Nómina SQL: Usuario crea persona/usuario/cuenta; UsuarioNomina añade empleado; Nomina crea persona/empleado sin usuario/cuenta. Las tres modalidades se revirtieron.
- Validación SQL de Nómina: 20 casos (4 válidos, 16 rechazos) más dos rechazos sin transacción. No confundirlo con 22 rechazos.
- API y frontend Release compilan con cero advertencias y errores al cierre.
- Integridad SQL final: una cabecera por requisición, etapas balanceadas, periodos y reversas exactos. Personas/usuarios/cuentas: 17/16/16 y hash del procedimiento sin cambios.

Se corrigieron dos fallos de preparación de fixtures encontrados en las primeras integraciones: intentar desactivar un contrato autorizado y representar una recepción como completa conservando cantidad recibida cero. Las guardas legítimas se mantuvieron. Los datos temporales se revirtieron; no se borraron datos existentes ni se reactivaron personas/cuentas.

Se actualizaron dos dependencias a su parche compatible 10.0.16 tras verificar los avisos publicados: [Microsoft.Bcl.Cryptography](https://github.com/advisories/GHSA-jhxf-6qff-p2jg) y [Microsoft.Extensions.Validation](https://github.com/advisories/GHSA-rqwp-67g9-2w53). No se cambió la versión principal de .NET.

## 6. UI, PDF y manual

La pantalla real mostró PG-2026-3010 con 24 movimientos, debe/haber 1040.00 y diferencia cero. Se contrastó la fecha contable con SQL; no se reinterpretaron las fechas históricas. El resumen no invade columnas vecinas; en móvil se apila. Se restauraron viewport y tema original al acabar la revisión. El formulario se abrió y se canceló sin guardar.

El PDF oficial se exportó por HTTP usando la ruta asíncrona y se auditó contra una consulta SQL actual: 11 páginas, 24 movimientos verificados individualmente, 12 reversas, nueve renglones documentales, orden por fecha y totales 1040.00/1040.00. Evidencia: `doc/PolizaUnica/validacion-pdf.json`.

[Manual con capturas antes del guardado](MANUAL.md). [PDF completo](../../../output/pdf/Poliza_PG-2026-3010_Historial.pdf).

## 7. Resultado y límites

Cambios aplicados e integrados en desarrollo. Se conservaron las pruebas y el historial. No se hicieron commits, publicación en IIS, firmas externas, pagos reales ni ampliación de licencia. Los casos de permisos usan pruebas del autorizador y políticas declaradas; la navegación real se realizó con ADMIN001. No se afirma una prueba HTTP con credenciales de un actor real sin permiso.

Pendientes de decisiones o aceptación fuera de esta entrega: reparto automático entre varias requisiciones, medición de rendimiento a escala, aceptación con roles reales distintos del administrador, dispositivo/UI de escaneo y publicación en el destino final. Estas limitaciones no se ocultan detrás del resultado de compilación.
