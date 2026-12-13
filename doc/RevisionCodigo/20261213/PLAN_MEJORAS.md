# Revisión e implementación propuesta

> Ejecución posterior: ver [CIERRE.md](CIERRE.md) y [MANUAL.md](MANUAL.md). El contenido siguiente conserva la planificación inicial.

Fecha: 13/12/2026. Estado: **plan preparado; mejoras de la aplicación no aplicadas en esta entrega**.

## 1. Diagnóstico general

El [índice](INDICE.md) cubre las familias de código de la solución, herramientas, scripts y pruebas. [indice-codigo.json](indice-codigo.json) permite buscar archivos, proyectos, tipos declarados, rutas Razor y objetos SQL por nombre; incluye hashes para detectar cambios. Es un índice léxico, no un motor semántico de referencias. [metricas-roslyn.json](metricas-roslyn.json) añade miembros y métricas sintácticas.

Inventario: **2,805 archivos**, **16 proyectos**, **469 declaraciones de rutas Razor** y **340 declaraciones Fact/Theory**. Las teorías pueden generar varios casos; 340 no es el número de pruebas ejecutadas. Se excluyen publicaciones, dependencias, temporales y documentos. Se distinguen modelos y otros archivos con marcas de generación: 782 en el inventario ampliado.

Roslyn examinó **2,570 archivos C#/Razor**: 2,176 C# y 394 Razor, con 781 marcados como generados. Los diferentes totales se deben al alcance: el índice ampliado incorpora SQL, herramientas, estilos y diseños de reporte. No detectó ciclos en referencias entre proyectos; esto no demuestra ausencia de dependencias indebidas entre clases. Sus cuatro comprobaciones internas de métricas pasaron. Un Razor fue analizado parcialmente: `AnteproyectoEgresosDetalleDialog.razor`. Sus diagnósticos del extractor no se presentan como errores de compilación de Blazor.

Revisión manual dirigida: contratos/remanente, póliza y detalle, historial, reporte, pruebas relacionadas, registro de dependencias, políticas y estructura de proyectos. Los demás archivos están inventariados; no se afirma revisión manual de cada línea. Los 73 grupos de cuerpos duplicados detectados son candidatos, no 73 defectos confirmados.

La solución principal usa .NET 10, Blazor WebAssembly y MudBlazor 9.6.0 según sus proyectos. No se propone migrar versiones. Los 16 proyectos inventariados incluyen utilidades fuera de los 11 proyectos declarados en `EGestion360.slnx`.

Valoración orientativa de mantenibilidad del recorrido revisado: **6/10**, estimación basada en servicios con varias responsabilidades, pruebas históricas desalineadas y diferencias entre permisos declarados. No existe una medición antes/después: esta entrega prepara el plan.

## 2. Mejoras y correcciones priorizadas

P1: integridad o permisos; P2: mantenibilidad, rendimiento por medir y aceptación funcional; P3: trabajo posterior. Todos los puntos están pendientes de implementación salvo los controles históricos indicados como conservados.

| ID | Prioridad y evidencia | Propuesta concreta | Pruebas posteriores |
|---|---|---|---|
| M01 | **P1, omisión confirmada en código.** `BackEnd/EG.ApiCoreBS/Controllers/Modules/GRP/Contabilidad/PolizaDetalleController.cs:11` exige autenticación, pero sus acciones no declaran políticas de permiso como las de `PolizaController`. `Program.cs:264` configura una política de respaldo de autenticación. Las pruebas `AccountingPermissionTests` cubren cabecera, no detalle. No se ha demostrado un acceso indebido por HTTP en esta revisión. | Alinear lectura, alta, modificación y baja del detalle con las acciones existentes de Contabilidad/Polizas. Revisar también buscar/paginar y sus consumidores. Conservar los filtros de empresa y los bloqueos de póliza general; no conceder nuevos permisos. | T01 |
| M02 | **P1, riesgo de carrera identificado; falta reproducir su efecto.** `ContratosAppServices.cs`, `LiberarRemanenteAsync`: saldo y distribución se calculan antes del bloqueo; la rama de saldo cero guarda fuera de la transacción de liberación. La consulta bloqueante comprueba estado y vínculo, pero no `Activo`. | Unificar cierre con/sin remanente en la transacción. Releer bajo bloqueo el contrato activo, saldo y datos de distribución; rechazar si cambió el estado. Mantener mismo folio general, detalles históricos y reversas. Derivar el orden de bloqueos del flujo existente. | T02 |
| M03 | **P1 para la validez de la regresión, incompatibilidad estática confirmada.** `Tests/EG.UnidTest/Business/ContratoLiberacionSqlTests.cs:21` conserva IDs de cabeceras absorbidas, espera una nueva cabecera y dos detalles en una póliza separada. Eso contradice el modelo vigente. No se ejecutó ese archivo en esta revisión. | Actualizar estas pruebas al contrato actual: misma cabecera por requisición, nueva etapa de liberación, solo sus movimientos particulares, conservación del resto y reintentos sin duplicar. Buscar otras expectativas heredadas antes de ampliar la suite SQL. No cambiar el producto para satisfacer pruebas obsoletas. | T03 |
| M04 | **P2, deuda de arquitectura observada.** Los servicios de negocio de póliza/contrato usan directamente `EGestionContext`. Hay métodos extensos: `NormalizeAndValidateAsync` del contrato ORCO, 188 líneas y complejidad sintáctica 56; `PolizaHistoryReader.ReadAsync`, 141 líneas y complejidad 37. | Separar validación, lectura del expediente y persistencia transaccional por responsabilidades. Introducir operaciones de repositorio específicas compatibles con los genéricos existentes; migrar un recorrido por entrega. Mantener modelos EF generados y contratos públicos. | T04 |
| M05 | **P2, coste potencial sin benchmark.** `PolizaRequisicionScope.cs:9` materializa IDs ajenos; los servicios los usan en `Contains`. | Evaluar un predicado de pertenencia ejecutado por SQL, manteniendo el filtro antes de conteo y paginación y el comportamiento sin empresa. Medir antes de sustituirlo. La propiedad de pólizas manuales históricas sigue sin una regla equivalente confirmada: tratarla como decisión funcional separada. | T05 |
| M06 | **P2, bloqueo síncrono confirmado; impacto por medir.** `PolizaHistoryReportConfigurator.cs:19` usa `GetAwaiter().GetResult()` para leer el historial. | Estudiar precarga asíncrona en el proveedor antes de aplicar el diseño, respetando los callbacks síncronos de DevExpress. No introducir `Task.Run` como sustituto. Medir exportaciones concurrentes y cancelación. | T06 |
| M07 | **P2, oportunidad de legibilidad confirmada.** Historial/documentos y servicios de detalle tienen expresiones compactadas, consultas y presentación mezcladas. `PolizaHistoryDocumentReader` recorre propiedades por reflexión. | Formatear y separar proyecciones con significado; centralizar códigos/estados compartidos, sin convertir todo literal en constante. Mantener la reflexión donde los metadatos sean dinámicos y optimizarla solo con evidencia. Conservar nombres, precisión y contenido original. | T04, T06 |
| M08 | **P2, aceptación visual pendiente.** `FrontEnd/EG.Web/Pages/Modules/GRP/Contabilidad/Polizas.razor` conserva un bloque `@code` grande. Las capacidades y los estados deben cotejarse con servidor. El tamaño por sí solo no prueba un bug. | Extraer coordinación a `.razor.cs` y componentes con responsabilidad propia usando GenericTable y los modales existentes. Revisar filtros, edición bloqueada, acciones durante carga, cambios rápidos de empresa y respuestas tardías. Extender el patrón por familias, no reescribir todo el frontend de una vez. | T07 |
| M09 | **P2, estructura observada; exposición no verificada.** `EG.Builder/Controllers/BuilderController.cs:22` declara `AllowAnonymous` y accede al contexto. Es una herramienta distinta de la API empresarial. | Verificar cómo se inicia/distribuye el generador. Acotar su uso a desarrollo y revisar la autenticación adecuada si se publica. No atribuir a la aplicación principal una exposición que no se ha comprobado. | T08 |
| M10 | **P2, cobertura pendiente del flujo completo.** Existen pruebas de presupuesto, compras, recepción, patrimonio y conteo, pero el éxito previo de 58 casos dirigidos no certifica todas esas familias. | Completar matriz de pruebas por etapa y reversa, incluyendo conteo, resguardo e histórico. Correlacionar documentos con la misma requisición y su póliza en cada paso. Mantener los datos de aceptación que el usuario pidió conservar y revertir los escenarios negativos temporales. | T09 |
| M11 | **P3, decisión funcional pendiente documentada.** El flujo rechaza salidas de almacén compartidas por varias requisiciones; no existe partición automática. | Conservar el rechazo mientras no se defina la distribución por requisición. Cualquier división futura debe producir detalles por origen, sin mezclar pólizas ni perder trazabilidad. No inventar el criterio de asignación. | T09 |
| M12 | **P3, Nómina al final por instrucción del usuario.** No se incluye en la corrección contable inmediata. | Después de cerrar las etapas anteriores, revisar `NOM.AltaPersonaModalidad`, sus tres modalidades, validaciones, identidad activa y pruebas del repositorio. Separar los datos persistentes autorizados de las pruebas con rollback. | T10 |

## 3. Rendimiento

No se midieron tiempos de la aplicación, planes SQL ni asignaciones en esta revisión. Las complejidades citadas son sintácticas. M05 y M06 requieren línea base y comparación con los mismos expedientes y volúmenes, contando consultas y filas, además de tiempo/memoria. No se proponen índices SQL sin examinar consultas y planes. No se promete un porcentaje de aceleración.

El historial ya reutiliza los movimientos de resguardo y conserva documentos inactivos: mantener ese comportamiento durante la extracción. Evitar consultas por fila y cachés que mezclen empresas.

## 4. Arquitectura y orden de ejecución

Recorrido comprobado de póliza: `FrontEnd/EG.Web/Pages/Modules/GRP/Contabilidad/Polizas.razor` → registro CRUD en `FrontEnd/EG.Web/Extensions/ServiceRegistrationExtensions.cs` → controllers Poliza/PolizaDetalle → `BackEnd/EG.Application/Modules/GRP/Services/Contabilidad/` → Business/Contabilidad → contexto/repositorios de Infraestructure → scripts SQL. DI está en `BackEnd/EG.ApiCoreBS/Extensions/ServiceCollectionExtensions.cs:382`.

1. **Entrega A:** M01 y M03: permisos y pruebas compatibles con póliza única.
2. **Entrega B:** M02: atomicidad/revalidación del remanente. Añadir primero el escenario que reproduzca la carrera; aplicar y comprobar el arreglo.
3. **Entrega C:** M04/M07: refactorización por recorrido, con comparación de contratos y métricas de todo el conjunto extraído.
4. **Entrega D:** M05/M06: optimización basada en mediciones y exportación detallada.
5. **Entrega E:** M08/M10: aceptación visual y de presupuesto → requisición → cotización → compromiso → OC → almacén → factura → CLC → cheque → resguardo/conteo → histórico y reversas.
6. **Entrega F:** M09 según destino real del generador; M11 solo con regla funcional definida. Nómina M12 al final.

Cada entrega termina con sus pruebas de [PLAN_PRUEBAS.md](PLAN_PRUEBAS.md) antes de empezar la siguiente. No crear nuevos proyectos, frameworks ni flujos paralelos sin necesidad demostrada.

## 5. Refactorización aplicada y criterios conservados

En esta entrega **no se modificó la aplicación, SQL de negocio, datos ni permisos**. Solo se añadió el generador del índice bajo `Tools/CodeReview` y esta documentación. Los cambios locales anteriores se conservaron; no se hicieron commits ni despliegues.

No hay componentes nuevos de producto, parámetros/eventos nuevos ni comparación de código refactorizado antes/después. La estructura actual está en el índice. Como línea base histórica, el 12/12/2026 se documentaron 58 pruebas dirigidas aprobadas en `doc/PolizaUnica/pruebas-dirigidas.txt`; no se presentan como ejecutadas hoy ni como la suite completa.

Conservar: una cabecera por requisición, todas las etapas y detalles, reversas con vínculo al original, alias de folios antiguos, periodos originales, auditoría de creación, alcance por empresa, bloqueo de edición manual, reintentos y PDF sin resumir. Mantener la protección de firma enviada y no enviar documentos a terceros durante pruebas sin autorización explícita.

## 6. Análisis Blazor y aplicación de criterios

La aplicación es WASM; no se plantea una migración a Blazor Server. M08 debe comprobar autoridad del estado, `busy/finally`, cancelación, respuestas obsoletas, eliminación de suscripciones y uso de `OnParametersSetAsync`/`OnAfterRenderAsync` según su función. La presencia de `StateHasChanged` o `@if` no demuestra por sí misma un defecto.

Plan visual: catálogo simple y operación con muchos campos; escritorio, tableta y móvil; claro/oscuro; teclado, scroll, errores y acciones visibles. Mantener formato decimal con punto y verificar ida/vuelta del dato. La orientación de siguiente paso debe usar estado y responsable confirmados; no repetir explicaciones genéricas en cada tabla hija. No se abrió el navegador en esta revisión de planificación.

| Skill o familia | Aplicación en esta revisión |
|---|---|
| eae-arquitecto-blazor | Inventario Roslyn, dependencias, complejidad, mantenibilidad y extracción propuesta. |
| eae-estandar-aplicaciones | Recorrido completo, servicios/tabla genéricos, contexto, auditoría y reglas conservadas. |
| eae-validaciones-desarrollo | Matriz de tipos, fechas, relaciones y errores exigida en las pruebas posteriores. |
| eae-sqlserver-integridad | Atomicidad, baja lógica, conservación histórica y pruebas con rollback. Sin cambios de base hoy. |
| eae-flujos-autorizacion | Estados reales, bloqueo, reintentos, rechazo y concurrencia. |
| eae-permisos-modulos | M01, pruebas por acción y empresa. No se conceden roles. |
| eae-catalogos-blazor | Compatibilidad del CRUD, catálogos y casos de error/captura en T07. |
| eae-diseno-compacto | Modales, formularios agrupados y adaptación por familias en M08/T07. |
| eae-ux-siguiente-paso | Acciones coherentes con estado y permisos; orientación comprobable. |
| eae-modulo-completo | Matriz de la línea de ejecución y aceptación del recorrido; no se crea un módulo nuevo. |
| eae-deploy-iis | Criterios de entrega futura: paquetes separados, configuración y prueba de instalación. No se despliega ni reinicia IIS. |
| ge-uni360-entidad-a-front | No aplica su procedimiento literal: este repositorio es EGestion360, no GE.UNI360, y no se solicita alta de entidad ni regeneración EF. Se conserva el principio de separación de capas. |
| PDF, documentos y computer-use | Condicionales a exportación de artefactos o pruebas visuales posteriores. Esta entrega es Markdown/JSON y revisión estática. |
| Otras skills de imágenes, presentaciones, hojas de cálculo, sitios, vídeo, mascotas, gestión de plugins, creación/instalación de skills y documentación de OpenAI | No corresponden al índice ni al plan de este ERP; no se invocan operaciones ajenas para aparentar cobertura. |

Las copias de skills en `Skills/` y las personales no se sincronizan automáticamente. Se leyeron las instrucciones personales disponibles; no se editaron skills ni se asumió identidad entre copias.

## 7. Resultado y límites de aceptación

Se entrega índice reproducible, métricas, prioridades y plan de pruebas vinculado a cada mejora. Las declaraciones léxicas pueden incluir comentarios y las métricas no reemplazan compilación ni revisión semántica. El escáner clasifica `Tests/` como `Other` por comparación de mayúsculas; para familias se utiliza el índice ampliado basado en rutas reales.

Antes de cerrar una entrega: reproducir el defecto cuando corresponda, aplicar la corrección, pasar las pruebas asociadas y la regresión integral, comprobar integridad y registrar evidencias actuales. La publicación y la certificación de producción quedan fuera de esta planificación. La licencia de desarrollo previamente autorizada vence el 16/12/2026; planificar la validación de reportes antes del vencimiento o registrar el bloqueo si cambia su vigencia, sin ampliarla automáticamente.
