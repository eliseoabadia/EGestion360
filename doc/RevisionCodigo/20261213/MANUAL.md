# Póliza única: consulta y revisión antes de guardar

Capturas reales del entorno de desarrollo, 13/12/2026. En esta revisión visual no se guardó ninguna póliza ni se envió a firma. Los datos persistidos de aceptación se conservaron; los casos temporales SQL se revirtieron.

## Consultar el expediente

1. Entrar al sistema con la cuenta asignada y seleccionar la sucursal autorizada. Confirmar el ejercicio.
2. Abrir **Contabilidad → Pólizas**, localizar el folio general de la requisición y pulsar **Abrir póliza**.
3. Revisar estado, debe, haber, diferencia y número de movimientos. En el caso comprobado, PG-2026-3010 contiene 24 movimientos y diferencia cero.
4. Consultar todas las páginas del detalle: etapa/documento, fecha contable, cuenta, concepto, cargo/abono y referencia del movimiento revertido. Los movimientos históricos no se sustituyen por un total resumido.

![Detalle de la póliza y resumen corregido](pantallas/poliza-detalle-escritorio.jpg)

El resumen se adapta al ancho del panel. La tabla conserva desplazamiento y paginación para consultar todas sus columnas y movimientos.

![Consulta en móvil](pantallas/poliza-detalle-movil.jpg)

![Consulta con tema claro](pantallas/poliza-detalle-claro.jpg)

## Antes de crear o guardar

**La póliza general del flujo se vincula a la requisición automáticamente.** No crear una póliza manual para cada cotización, orden, factura o reversa.

El botón **Nueva póliza** corresponde a una captura manual independiente cuando exista ese caso y se cuente con permiso. Antes de confirmar, revisar periodo/tipo, clave, fecha, concepto y controles. El siguiente formulario se abrió únicamente para comprobar los campos y tomar la captura; se canceló sin guardar.

![Formulario real antes de guardar, sin datos capturados](pantallas/formulario-antes-guardar.jpg)

Una póliza general protegida conserva la consulta de sus movimientos; no permite crear, trasladar, editar ni eliminar detalles manualmente. La corrección de un documento del flujo debe realizarse con su acción de negocio y sus prerrequisitos, preservando el historial.

## Reintentos y reversas

- Si una operación queda pendiente por red o tiempo de espera, consultar su resultado persistido antes de repetirla.
- La autorización del compromiso revalida el contrato bajo bloqueo; repetirla no genera otro compromiso.
- Liberar remanente relee el saldo y la distribución. Si no queda saldo, cierra sin fabricar una etapa contable; si existe, registra la liberación en la misma póliza.
- La reversa de cheque hasta requisición conserva documentos, evidencia de cobro y contrapartidas con referencia al movimiento original. No equivale a borrar el expediente.
- Devolver un bien conserva asignación y devolución en el histórico del resguardo. El conteo cerrado no admite edición o baja desde una captura anterior.

No se ejecuta **Enviar a firma** como parte de la prueba visual: esa acción pertenece al proceso autorizado y no es necesaria para consultar el historial.

## Verificar el PDF

Consultar [el PDF completo auditado](../../../output/pdf/Poliza_PG-2026-3010_Historial.pdf): 11 páginas, 24 movimientos, 12 reversas y desglose documental. Comprobar que cada contrapartida identifica el renglón que compensa y que los importes cuadran. Los renglones inactivos, cuando existen, permanecen visibles y se excluyen de los totales.

Si la póliza recién creada aún no tiene asientos, el reporte lo explica y muestra requisición/cotizaciones desde la primera página; no presenta totales vacíos como si hubiese contabilización.

Los casos negativos probados y sus evidencias están en [CIERRE.md](CIERRE.md). Las capturas no certifican la UI del escáner ni las altas visuales de Nómina; esas modalidades se comprobaron mediante SQL real y pruebas de contrato/controller.
