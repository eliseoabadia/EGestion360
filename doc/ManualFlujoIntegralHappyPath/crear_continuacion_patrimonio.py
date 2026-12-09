from pathlib import Path
from docx import Document
from docx.shared import Inches, Pt, RGBColor
from docx.oxml import OxmlElement
from docx.oxml.ns import qn

root = Path(__file__).parent
doc = Document()
s = doc.sections[0]
s.page_width, s.page_height = Inches(8.5), Inches(11)
s.top_margin = s.bottom_margin = Inches(.65)
s.left_margin = s.right_margin = Inches(.7)
for name in ('Normal', 'Title', 'Heading 1', 'Heading 2', 'Caption', 'Header', 'Footer'):
    style = doc.styles[name]
    style.font.name = 'Times New Roman'
    style.font.size = Pt(11)
    style.font.color.rgb = RGBColor(0, 0, 0)
    style.paragraph_format.space_after = Pt(7)
doc.styles['Title'].font.size = Pt(20)
doc.styles['Heading 1'].font.size = Pt(16)
for border in doc.styles['Title'].element.xpath('./w:pPr/w:pBdr'):
    border.getparent().remove(border)
s.header.paragraphs[0].text = 'EGestion360 · Happy path de compra patrimonial · Desarrollo'
s.footer.paragraphs[0].text = '7 de diciembre de 2026 · Página '
field = OxmlElement('w:fldSimple')
field.set(qn('w:instr'), 'PAGE')
s.footer.paragraphs[0]._p.append(field)
doc.add_heading('Compra patrimonial hasta resguardo', 0)
doc.add_paragraph('Happy path en GestionEmpresarial, empresa 1 Sucursal Operativa, ejercicio 2026. El expediente HP261207-PAT01 recorrió presupuesto, requisición, tres cotizaciones, suficiencia, compromiso y orden de compra hasta recibir una silla y asignarla al RES-2026-00004. Los datos de prueba están guardados. Este manual conserva las capturas previas a guardar y explica los fallos encontrados y corregidos. No se enviaron correos, solicitudes de firma ni operaciones bancarias.')
doc.add_heading('Estado comprobado', 1)
table = doc.add_table(rows=1, cols=2)
table.style = 'Table Grid'
for c, v in zip(table.rows[0].cells, ('Documento', 'Resultado persistido')): c.text = v
for values in [
    ('Anteproyecto 1004', 'Partida 51101 Mobiliario, programa 02030202, TG 2. Diciembre $1,000.00.'),
    ('Presupuesto autorizado 1008', 'Póliza 6042, folio 15, $1,000.00. Sus dos cuentas se corrigieron a Mobiliario mientras estaba sin autorizar y editable. Matriz de capital 7876.'),
    ('Requisición 3010', 'REQ-2026-003010. Una silla de metal I450400318, cantidad 1 PIEZA. Importe estimado $116.00.'),
    ('Tres cotizaciones', 'ABASTECEDOR CORPORATIVO $100.00; BFS INGENIERÍA APLICADA $110.00; BUFETE DE INFORMÁTICA COMPUTACIONAL $120.00. Sin envío de correo.'),
    ('Suficiencia', 'Generada y autorizada por $110.00 en diciembre, promedio de las tres ofertas.'),
    ('Compromiso 3014', 'HP261207-PAT01, $110.00, Vigente, póliza 6044. El primer rechazo se resolvió con matriz 7876 para TG 2.'),
    ('Orden 4015', 'OC-2026-0002, $100.00, SURTIDO TOTAL. Detalle 4015: solicitada 1, recibida 1, pendiente 0.'),
    ('Bien y resguardo', 'Bien 19296, 43-I450400318-63009, costo $100.00. Resguardo 1003, RES-2026-00004, responsable GABRIELA CORONA ESPINOSA, área 1025, fecha 07/12/2026.')]:
    for c, v in zip(table.add_row().cells, values): c.text = v
doc.add_paragraph('Correcciones verificadas: selección de matriz por tipo de gasto y empresa; búsqueda de partida por clave; cuenta de activo permitida para capital; textos descriptivos opcionales al crear matriz; filtro de bienes por detalle de orden; generación con bloqueo por cabecera, reintentos e idempotencia; etiquetas accesibles en recepción. Pasaron 18 pruebas. La consulta confirmó una sola silla vinculada a un solo resguardo activo. El formulario nuevo usa hoy cuando corresponde al ejercicio activo.')
doc.add_paragraph('Alcance: este tramo termina en asignación patrimonial. El compromiso conserva $110.00 frente a una orden de $100.00; no se liberó ni cerró su remanente. No se registraron factura, CLC ni pago de esta segunda compra. La firma del resguardo es una etapa independiente y no se solicitó como prueba.')

steps = [
('48 Presupuesto de mobiliario antes de guardar', '69_Presupuesto_Patrimonial_Antes_Guardar.jpg', 'Captura partida 51101, área ALMACÉN TULTITLÁN, fecha 07/12/2026 y $1,000.00 en diciembre. El primer programa 02030203 no tenía matriz activa para esa partida. La descripción escrita inicialmente no se persistió durante la captura automatizada; el paso siguiente muestra su corrección.'),
('49 Identificación del expediente', '70_Presupuesto_Patrimonial_Descripcion_Antes_Actualizar.jpg', 'Abre Editar anteproyecto y captura HP261207-PAT01 Presupuesto mobiliario para compra y resguardo. Sal del campo antes de actualizar. Se comprobó posteriormente la descripción visible en la tabla y la base.'),
('50 Programa con matriz existente', '73_Presupuesto_Programa_Configurado_Antes_Guardar.jpg', 'Cambia el programa a 02030202 antes de actualizar. Conserva TG 2 Gasto de capital diferente de obra pública. No cambia cuentas ni elimina registros.'),
('51 Autorización inicial del presupuesto', '74_Presupuesto_Valido_Antes_Autorizar.jpg', 'Revisa los $1,000.00 de diciembre y pulsa Autorizar y guardar. El sistema creó presupuesto 1008 y póliza 6042 folio 15. Este resultado permitió descubrir después que el procedimiento ignoraba TG 2 y aceptaba la matriz TG 1. La captura documenta el comportamiento previo a la corrección, no acredita una matriz contable válida.'),
('52 Requisición antes de guardar', '75_Requisicion_Patrimonial_Antes_Guardar.jpg', 'En Adquisiciones, Requisición, Nuevo: selecciona ALMACÉN TULTITLÁN, GABRIELA CORONA ESPINOSA y la posición 51101 de HP261207-PAT01. Fecha 07/12/2026, importe $116.00, oficio HP261207-PAT01. Guarda y verifica REQ-2026-003010.'),
('53 Partida antes de guardar', '76_Partida_Patrimonial_Antes_Guardar.jpg', 'Abre Agregar partida en REQ-2026-003010. Selecciona 51101 Mobiliario, disponible $1,000.00, y monto $116.00. Guarda; queda una partida.'),
('54 Bien antes de guardar', '77_Silla_Patrimonial_Antes_Guardar.jpg', 'Selecciona Agregar bien: I450400318 SILLA DE METAL, cantidad 1, unidad PIEZA. Guarda y comprueba la fila de la silla. La unidad se completa desde el catálogo.'),
('55 Primera cotización antes de guardar', '78_Cotizacion_Patrimonial_Antes_Guardar.jpg', 'Genera cotización para ABASTECEDOR CORPORATIVO. Mantén apagado Enviar solicitud por mail al crear. Guarda; el detalle del bien se genera con precio pendiente.'),
('56 Segunda cotización antes de guardar', '79_Cotizacion2_Patrimonial_Antes_Guardar.jpg', 'Genera la segunda cotización para BFS INGENIERÍA APLICADA. Conserva las fechas de prueba y no envíes correo. Guarda.'),
('57 Tercera cotización antes de guardar', '80_Cotizacion3_Patrimonial_Antes_Guardar.jpg', 'Genera la tercera cotización para BUFETE DE INFORMÁTICA COMPUTACIONAL. No envíes correo. Guarda; los tres proveedores son distintos.'),
('58 Primer precio antes de guardar', '81_Precio1_Patrimonial_Antes_Guardar.jpg', 'En Cotización, abre la oferta de ABASTECEDOR y Recibir precios. Captura $100.00, sal del campo y comprueba total recibido $100.00 antes de Guardar montos.'),
('59 Segundo precio antes de guardar', '82_Precio2_Patrimonial_Antes_Guardar.jpg', 'Abre la oferta de BFS y Recibir precios. Captura $110.00 y comprueba total recibido $110.00. Guarda; la lista mantiene el precio al recargar.'),
('60 Tercer precio antes de guardar', '83_Precio3_Patrimonial_Antes_Guardar.jpg', 'Abre la oferta de BUFETE y Recibir precios. Captura $120.00, verifica el total y guarda. Las tres cotizaciones quedan completas.'),
('61 Requisición lista para suficiencia', '84_Requisicion_Antes_Suficiencia.jpg', 'Regresa a la requisición. El asistente indica Lista para suficiencia y habilita Enviar a suficiencia. El importe estimado de requisición es $116.00; el cálculo de suficiencia usa las ofertas.'),
('62 Solicitud de suficiencia antes de generar', '85_Suficiencia_Patrimonial_Antes_Guardar.jpg', 'Verifica tres cotizaciones completas, promedio $110.00, ajuste 0 % y mes diciembre. Captura la justificación y pulsa Generar. Se comprobó el detalle de $110.00.'),
('63 Suficiencia antes de autorizar', '86_Autorizacion_Suficiencia_Antes_Guardar.jpg', 'En Autorización Suficiencia crea autorización para REQ-2026-003010, Ricardo Eliseo Abadia, fecha 07/12/2026, estatus Autorizada y justificación HP261207-PAT01. Guarda y verifica Autorizada en la lista.'),
('64 Compromiso antes de guardar', '87_Compromiso_Patrimonial_Antes_Guardar.jpg', 'En Registro de Compromiso, Nuevo compromiso: selecciona la suficiencia y proveedor ABASTECEDOR. Número HP261207-PAT01, descripción Compra silla de metal, monto heredado $110.00. Guarda: contrato 3014 en Borrador.'),
('65 Compromiso antes de autorizar', '88_Compromiso_Patrimonial_Antes_Autorizar.jpg', 'El intento de Autorizar contrato se rechazó: falta matriz Por ejercer/Comprometido para partida 51101 y TG 2. La consulta posterior confirmó estatus 1 Borrador, FK de póliza NULL y cero órdenes de esta requisición. Continúa desde aquí cuando estén configuradas las cuentas correctas; no repitas el alta del expediente.')]
for title, image, text in steps:
    doc.add_page_break()
    doc.add_heading(title, 1)
    doc.add_paragraph(text)
    doc.add_picture(str(root / image), width=Inches(7.05))
    doc.add_paragraph('Captura de la aplicación de desarrollo antes de la operación indicada.', style='Caption')
doc.add_page_break()
doc.add_heading('66 Bloqueo comprobado después de recargar', 1)
doc.add_paragraph('Evidencia del bloqueo inicial: el compromiso seguía Borrador por falta de matriz para TG 2. Los pasos siguientes muestran cómo se resolvió con las cuentas de Mobiliario ya existentes en el catálogo y se continuó hasta resguardo. Esta imagen corresponde al estado anterior a la corrección.')
doc.add_picture(str(root / '89_Compromiso_Bloqueo_Matriz.jpg'), width=Inches(7.05))
next_steps = [
('67 Matriz de capital antes de guardar', '90_Matriz_Capital_Antes_Guardar.jpg', 'En Matriz de Conversión, Nuevo: programa 02030202, partida 51101, TG 2. Selecciona las cuentas MOBILIARIO de los siete momentos, terminación 5000 1101 0000. En cuenta final, Muebles de oficina y estantería valor histórico, ID 257210. Guarda: matriz 7876. Se corrigió el selector que excluía activos y la exigencia errónea de textos de consulta en el servidor.'),
('68 Póliza antes de corregir cuentas', '91_Poliza_Presupuesto_Antes_Corregir.jpg', 'La póliza 15 seguía sin autorizar y editable. Sus líneas apuntaban a Aguinaldo y Sueldos. Se probó con reversión y luego se guardó exclusivamente el cambio de cuentas: detalle 6063 a 266814 Aprobado Mobiliario y 6064 a 267161 Por ejercer Mobiliario. Folio, movimientos e importes $1,000.00 se conservaron. Repetir el script no produce más cambios.'),
('69 Compromiso antes de autorizar con matriz válida', '93_Compromiso_Capital_Antes_Autorizar.jpg', 'Regresa a HP261207-PAT01 y Autorizar contrato. Con matriz de capital disponible, la autorización se completa: estado Vigente y póliza 6044, CP3014, por $110.00. No genera una segunda requisición.'),
('70 Orden patrimonial antes de guardar', '94_Orden_Patrimonial_Antes_Guardar.jpg', 'En Orden de Compra, Nueva orden, selecciona REQ-2026-003010 y la cotización de ABASTECEDOR por $100.00. Descripción HP261207-PAT01 Compra silla de metal, fecha 07/12/2026. Guarda: OC-2026-0002, ID 4015, inicialmente sin renglones.'),
('71 Silla de la orden antes de guardar', '95_Detalle_Orden_Antes_Guardar.jpg', 'Abre la orden y Agregar bien. Selecciona la silla de la cotización adjudicada. Verifica 1 PIEZA, precio $100.00, recibido 0 e IVA 0. Guarda; detalle 4015, total $100.00.'),
('72 Partida de la orden antes de guardar', '96_Partida_Orden_Antes_Guardar.jpg', 'Agrega partida 51101 Mobiliario, fuente 4 Ingresos propios e importe $100.00. Guarda y comprueba que el total de partidas coincide con el total de la orden.'),
('73 Orden antes de autorizar', '97_Orden_Patrimonial_Antes_Autorizar.jpg', 'Revisa la orden de una silla y $100.00, abre Autorizar orden y confirma. Queda POR SURTIR y se bloquea edición operativa. No se envió la orden al proveedor.'),
('74 Recepción patrimonial antes de guardar', '98_Recepcion_Patrimonial_Antes_Guardar.jpg', 'En Clasificación de Bienes Muebles, selecciona OC-2026-0002 y Registrar recepción del renglón. Captura cantidad recibida acumulada 1, máximo 1. Guarda: recepción 1 de 1 y estado SURTIDO TOTAL.'),
('75 Generación patrimonial antes de guardar', '99_Generacion_Bien_Antes_Guardar.jpg', 'Con recepción completa, pulsa Generar bienes desde este detalle. Se creó un solo bien: ID 19296, clave 43-I450400318-63009, costo $100.00, FK al detalle 4015. Cuatro solicitudes concurrentes de reintento conservaron ese único bien.'),
('76 Recepción clasificada', '100_Bien_Orden_Filtro_Corregido.png', 'La cabecera confirma una orden, un bien generado y cero pendiente. La tabla de bienes ahora filtra por detalle de orden: sólo devuelve 43-I450400318-63009, en lugar de los bienes de software ajenos que aparecían antes.'),
('77 Resguardo antes de guardar', '102_Resguardo_Antes_Guardar.png', 'En Resguardos, Nuevo: responsable GABRIELA CORONA ESPINOSA, área ALMACÉN TULTITLÁN, fecha 07/12/2026 y observación HP261207-PAT01 con referencia a OC-2026-0002. Guarda: RES-2026-00004, ID 1003. La cabecera todavía no asigna el bien.'),
('78 Asignación del bien antes de guardar', '103_Bien_Resguardo_Antes_Guardar.png', 'Abre RES-2026-00004 y Agregar bien. Busca 63009, selecciona 43-I450400318-63009 SILLA DE METAL y captura la referencia al expediente. Comprueba el resguardo destino antes de Agregar bien.'),
('79 Resguardo con la silla asignada', '104_Resguardo_Asignado.png', 'Resultado: 1 bien, valor $100.00, responsable y área correctos, fecha 07/12/2026. La consulta SQL confirmó FK de compra 4015, EstaResguardado 1, Resguardo 1003 y un detalle activo sin fecha de liberación. Se conserva la trazabilidad desde compra hasta custodia. No se solicitó firma externa.')]
for title, image, text in next_steps:
    doc.add_page_break()
    doc.add_heading(title, 1)
    doc.add_paragraph(text)
    doc.add_picture(str(root / image), width=Inches(7.05))
    doc.add_paragraph('Aplicación de desarrollo y datos de prueba persistidos.', style='Caption')
doc.save(root / 'Continuacion_Compra_Patrimonial.docx')
