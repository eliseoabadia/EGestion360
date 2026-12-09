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
for name in ('Normal', 'Title', 'Heading 1', 'Caption', 'Header', 'Footer'):
    style = doc.styles[name]
    style.font.name = 'Times New Roman'
    style.font.size = Pt(11)
    style.font.color.rgb = RGBColor(0, 0, 0)
    style.paragraph_format.space_after = Pt(7)
doc.styles['Title'].font.size = Pt(20)
doc.styles['Heading 1'].font.size = Pt(16)
for b in doc.styles['Title'].element.xpath('./w:pPr/w:pBdr'):
    b.getparent().remove(b)
s.header.paragraphs[0].text = 'EGestion360 · Compra patrimonial · Continuación de cuentas por pagar'
s.footer.paragraphs[0].text = '7 de diciembre de 2026 · Desarrollo · Página '
field = OxmlElement('w:fldSimple')
field.set(qn('w:instr'), 'PAGE')
s.footer.paragraphs[0]._p.append(field)
doc.add_heading('Factura CLC y pago de compra patrimonial', 0)
doc.add_paragraph('Continuación del expediente HP261207-PAT01 en GestionEmpresarial, empresa 1 Sucursal Operativa y ejercicio 2026. Después de la OC-2026-0002, la recepción de una silla y el RES-2026-00004, se registraron factura, CLC y pago local por $100.00. Los datos quedaron guardados. El pago permanece Registrado y no tiene confirmación de cobro. No hubo operación bancaria ni envío de correo o firma a terceros.')
doc.add_heading('Documentos persistidos', 1)
t = doc.add_table(rows=1, cols=2)
t.style = 'Table Grid'
for c, v in zip(t.rows[0].cells, ('Documento', 'Resultado')): c.text = v
for values in [
    ('Factura 3002', 'HP261207-PAT-FAC01. Devengada, $100.00, IVA y retención cero, partida 51101. Póliza 6047.'),
    ('CLC 3012', 'HP261207-PAT-CLC01. Folio independiente conservado. Pagada tras el registro local del cheque, $100.00, factura 3002 asociada. Póliza 6048.'),
    ('Cheque 3015', 'HP261207-PAT-PAG01. Registrado, $100.00. Fecha y referencia de cobro NULL. Póliza 6049.'),
    ('Entrada patrimonial 6045', 'EP4015. Cuentas corregidas y autorización contable desde pantalla. Dos movimientos de $100.00, activo contra proveedor.'),
    ('Compromiso 3014', 'Vigente por $110.00. Conserva CP3014, póliza 6044. El remanente de $10.00 no fue liberado ni se cerró el compromiso.'),
    ('Bien y resguardo', 'Bien 19296, 43-I450400318-63009. RES-2026-00004, una asignación activa. Se conserva el vínculo a la orden 4015.')]:
    for c, v in zip(t.add_row().cells, values): c.text = v
doc.add_paragraph('Las cinco pólizas relacionadas 6044, 6045, 6047, 6048 y 6049 están autorizadas y balanceadas individualmente. El reporte de la póliza 6049 incluye sus diez movimientos y el desglose de requisición, cotizaciones, suficiencia, compromiso, orden, bien, resguardo, factura, CLC y cheque. No suma etapas distintas como si fueran gasto adicional.')
doc.add_paragraph('Se corrigió el procedimiento de recepción patrimonial: antes cargaba Patrimonio y abonaba Almacén de materiales de consumo mediante cuentas especiales genéricas. Ahora toma el activo de la matriz de capital de cada renglón y la cuenta auxiliar del proveedor de la empresa. Las pruebas con documentos propios temporales verificaron generación, segunda ejecución e integridad con rollback. La prueba del historial comprueba todos los vínculos y el cobro pendiente.')

steps = [
('80 Factura antes de guardar', '105_Factura_Patrimonial_Antes_Guardar.png', 'En Registro Comprometido abre HP261207-PAT01 y Registrar factura. Folio HP261207-PAT-FAC01, fechas 07/12/2026, subtotal y total $100.00, IVA y retención cero. La única partida de factura es 51101 por $100.00. Identifica la prueba local en observaciones antes de Guardar factura. La captura muestra importes y observaciones en la sección desplazada del formulario.'),
('81 Factura devengada guardada', '106_Factura_Patrimonial_Devengada.png', 'En Recepción de Facturas abre HP261207-PAT-FAC01. Se conserva HP261207-PAT01, estado Devengada y una partida 51101 Mobiliario por $100.00. Enviar a autorización abre la CLC. La etiqueta no implica una firma externa.'),
('82 CLC antes de guardar', '107_CLC_Patrimonial_Antes_Guardar.png', 'Desde la factura, captura folio HP261207-PAT-CLC01, fecha 07/12/2026 e importe $100.00. Conserva el compromiso heredado y la factura de origen. Guardar CLC registra autorización y póliza de ejercido; se comprobó que el folio escrito quedó persistido.'),
('83 CLC autorizada y relacionada', '108_CLC_Patrimonial_Autorizada.png', 'En Provisión del Pago abre HP261207-PAT-CLC01. Verifica Autorizada, partida 51101 por $100.00 y factura HP261207-PAT-FAC01 asociada por el mismo importe. Preparar cheque o transferencia abre el siguiente formulario. Después de guardar el pago local la CLC pasó a Pagada.'),
('84 Pago local antes de guardar', '109_Pago_Patrimonial_Antes_Guardar.png', 'Selecciona la cuenta disponible de Sucursal Operativa. Folio HP261207-PAT-PAG01, fecha 07/12/2026, importe $100.00 y concepto PRUEBA LOCAL pago mobiliario OC-2026-0002. Las observaciones aclaran que no hay operación bancaria. Guardar pago sólo registra el documento y sus partidas en este ambiente de desarrollo.'),
('85 Pago registrado con cobro pendiente', '110_Pago_Patrimonial_Registrado.png', 'HP261207-PAT-PAG01 aparece Registrado, conserva la CLC HP261207-PAT-CLC01 y una partida 51101 por $100.00. El aviso confirma que no existe cobro bancario registrado. No se utilizó Confirmar cobro. La base mantiene NULL en fecha y referencia de cobro.'),
('86 Error encontrado en la entrada patrimonial', '111_Entrada_Patrimonial_Antes_Corregir.png', 'Al revisar todas las pólizas del expediente apareció EP4015 sin autorizar: cargo a Patrimonio y abono a Almacén de materiales y suministros de consumo. Aunque cuadraba por $100.00, las cuentas no correspondían a esta compra de activo. Se conservó esta evidencia y se detuvo su autorización hasta corregir el procedimiento.'),
('87 Cuentas corregidas antes de autorizar', '112_Entrada_Patrimonial_Corregida_Antes_Autorizar.png', 'Después de probar la corrección con reversión, se actualizaron sólo los dos movimientos de EP4015. Cargo $100.00 a 257210 Muebles de oficina y estantería valor histórico; abono $100.00 a 259036 auxiliar de ABASTECEDOR CORPORATIVO. Se conservaron ID, folio EP4015, fecha y referencia OC 4015. La corrección exige que no esté autorizada y repetirla no vuelve a cambiar las cuentas.'),
('88 Entrada patrimonial autorizada', '113_Entrada_Patrimonial_Autorizada.png', 'En EP4015 pulsa Autorizar póliza y Confirmar autorización. El sistema verifica empresa, ejercicio y balance. Quedó Autorizada, dos movimientos, debe $100.00, haber $100.00 y diferencia cero. La autorización conservó el folio y retiró la acción de autorizar. Firma sigue Pendiente y es independiente.')]
for title, image, text in steps:
    doc.add_page_break()
    doc.add_heading(title, 1)
    doc.add_paragraph(text)
    doc.add_picture(str(root / image), width=Inches(7.05))
    doc.add_paragraph('Captura de desarrollo del expediente patrimonial de prueba.', style='Caption')
doc.add_page_break()
doc.add_heading('Movimientos contables comprobados', 1)
doc.add_paragraph('Las cuentas presupuestales terminan en 5000 1101 0000 y corresponden a Mobiliario. Cada fila siguiente representa una póliza distinta con sus propios movimientos. El importe del compromiso no se reemplaza por el de la factura.')
t = doc.add_table(rows=1, cols=4)
t.style = 'Table Grid'
for c, v in zip(t.rows[0].cells, ('Póliza', 'Cargo', 'Abono', 'Importe')): c.text = v
for values in [
    ('6044 CP3014', 'Comprometido 267861', 'Por ejercer 267161', '$110.00'),
    ('6045 EP4015', 'Activo mobiliario 257210', 'Proveedor 259036', '$100.00'),
    ('6047 Devengado', 'Devengado 268208', 'Comprometido 267861', '$100.00'),
    ('6048 Ejercido', 'Ejercido 268555', 'Devengado 268208', '$100.00'),
    ('6049 Pagado', 'Pagado 268902', 'Ejercido 268555', '$100.00')]:
    for c, v in zip(t.add_row().cells, values): c.text = v
doc.add_paragraph('Reporte adjunto: Poliza_Patrimonial_6049_Historial_Completo.pdf. Contiene la póliza consultada y todos los renglones de los documentos relacionados, sin resumir artículos, cantidades, cuentas ni distribución mensual. El presupuesto de origen 1008 se identifica en las partidas; su póliza 15 permanece como documento presupuestal de origen, fuera de las cinco pólizas de esta operación de compra.')
doc.add_paragraph('Pendientes al terminar este tramo: confirmación bancaria cuando exista comprobante real, firma independiente si el proceso la requiere y eventual liberación/cierre del remanente del compromiso. No se ejecutaron esas acciones como prueba.')
doc.save(root / 'Pago_Compra_Patrimonial.docx')
