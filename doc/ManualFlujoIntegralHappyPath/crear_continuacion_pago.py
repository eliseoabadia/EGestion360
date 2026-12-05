from pathlib import Path
from docx import Document
from docx.shared import Inches, Pt, RGBColor
from docx.oxml import OxmlElement
from docx.oxml.ns import qn

root = Path(__file__).parent
doc = Document()
section = doc.sections[0]
section.page_width, section.page_height = Inches(8.5), Inches(11)
section.top_margin = section.bottom_margin = Inches(.7)
section.left_margin = section.right_margin = Inches(.75)
for name in ('Normal', 'Title', 'Heading 1', 'Heading 2', 'Caption', 'Header', 'Footer'):
    style = doc.styles[name]
    style.font.name = 'Times New Roman'
    style.font.size = Pt(11)
    style.font.color.rgb = RGBColor(0, 0, 0)
    style.paragraph_format.space_after = Pt(7)
    style.paragraph_format.line_spacing = 1.1
doc.styles['Title'].font.size = Pt(20)
doc.styles['Heading 1'].font.size = Pt(16)
doc.styles['Caption'].font.size = Pt(10)
for border in doc.styles['Title'].element.xpath('./w:pPr/w:pBdr'):
    border.getparent().remove(border)
section.header.paragraphs[0].text = 'EGestion360 · Continuación del flujo integral de desarrollo'
footer = section.footer.paragraphs[0]
footer.text = 'Factura, CLC y pago de prueba · Página '
field = OxmlElement('w:fldSimple')
field.set(qn('w:instr'), 'PAGE')
footer._p.append(field)

doc.add_heading('Factura, CLC y pago de prueba', 0)
doc.add_paragraph('Continuación del manual de compras, almacén y resguardos. Factura y pago fechados el 4 de diciembre de 2026; cierre ejecutado el 5 de diciembre de 2026. Datos guardados con autorización del usuario en GestionEmpresarial, empresa 1, Sucursal Operativa, ejercicio 2026. No hubo operación bancaria ni envío a terceros.')
doc.add_heading('Resultado persistido', 1)
for text in [
    'Factura 2002, HP261204-FAC01: devengada, total $100.00, una partida 21101 por $100.00. Póliza 4036 de devengado.',
    'CLC 2012, HP261204-FAC01: autorizada al crear y pagada después del registro de cheque. Una partida de diciembre por $100.00 y asociación a la factura 2002. Póliza 4037 de ejercido.',
    'Cheque 1012, HP261204-PAG01: registrado por $100.00, una partida y póliza 4038 de pagado. Se corrigió su estado automático a Registrado; queda pendiente la confirmación de cobro bancario.',
    'Las pólizas 4036, 4037 y 4038 tienen dos movimientos cada una, debe $100.00 y haber $100.00; todas autorizadas. Se conservaron CP2014 por $110.00 y la póliza 14 de salida por $100.00, autorizada desde pantalla el 5 de diciembre.',
    'Cierre autorizado: compromiso HP261202-COMPRA01 concluido, remanente $0.00. Póliza LR2014, ID 4043, autorizada y balanceada por $10.00. Las seis pólizas quedan relacionadas en el historial.',
    'Orden OC-2026-0001 conciliada: SURTIDO TOTAL, solicitada 1, recibida 1 y pendiente 0. Se conservó la única entrada existente, sin generar otra póliza.',
]: doc.add_paragraph(text, style='List Bullet')
doc.add_heading('Correcciones y límites comprobados', 1)
doc.add_paragraph('El primer intento de factura fue rechazado por diferencia entre cabecera y detalle; no dejó factura ni póliza. Se corrigió la captura inmediata de montos y textos, la conservación de contrato/CLC al abrir formularios derivados y la validación del total antes del envío. El guardado posterior confirmó la partida de $100.00.')
doc.add_paragraph('La CLC conservó el folio propuesto HP261204-FAC01 aunque se intentó capturar HP261204-CLC01. Se corrigió la actualización del campo para futuras capturas y se conservó intacto el documento autorizado. La captura previa muestra el intento; el resultado persistido se identifica en la página siguiente correspondiente.')
doc.add_paragraph('Del compromiso original de $110.00 se devengaron $100.00 y se liberaron $10.00 al concluirlo. Las seis pólizas del expediente están autorizadas y conservan sus movimientos individuales. La autorización contable de la salida se guardó desde pantalla; después de actualizar siguen bloqueadas la edición y eliminación. No se ejecutaron devoluciones, borrados ni firmas externas.')
doc.add_paragraph('Guardar un cheque ya no lo marca Cobrado. Confirmar cobro requiere fecha y referencia y registra al usuario; no genera otra póliza. La comprobación de cobro se probó con transacción revertida y el cheque guardado sigue pendiente. El cierre y el bloqueo de una segunda liberación también se verificaron con reversión antes de ejecutar el cierre autorizado.')

steps = [
 ('33. Factura: antes de guardar', '54_factura_antes_guardar.jpg',
  'Desde Registro Comprometido, abre HP261202-COMPRA01 y Registrar factura. Captura HP261204-FAC01, fechas 04/12/2026, subtotal y total $100.00, IVA y retención cero, y monto aplicado $100.00 en la partida 21101. La captura muestra la sección de importes antes de guardar. El contrato se conserva correctamente en el formulario corregido.'),
 ('34. Factura: resultado guardado', '55_factura_devengada.jpg',
  'Consulta Recepción de Facturas y abre HP261204-FAC01. Verifica Devengada, total $100.00 y edición de partidas bloqueada. La partida persistida es 21101 por $100.00. Enviar a autorización prepara la CLC; no realiza una firma externa.'),
 ('35. CLC: antes de guardar', '56_clc_antes_guardar.jpg',
  'Selecciona HP261202-COMPRA01 y revisa la partida y factura asociada por $100.00. Esta captura muestra el intento de folio HP261204-CLC01. Por el defecto de actualización identificado, el documento quedó con HP261204-FAC01. El código del formulario ya se corrigió para próximas capturas; no se alteró la CLC autorizada.'),
 ('36. CLC: autorización y vínculo', '57_clc_autorizada.jpg',
  'En Provisión del Pago, abre la CLC HP261204-FAC01 del compromiso HP261202-COMPRA01. Verifica Autorizada, una partida presupuestal de diciembre por $100.00 y factura HP261204-FAC01 asociada. Preparar cheque o transferencia abre el formulario siguiente.'),
 ('37. Pago de prueba: antes de guardar', '58_pago_prueba_antes_guardar.jpg',
  'Desde la CLC autorizada, captura HP261204-PAG01, fecha 04/12/2026, importe $100.00 y concepto PRUEBA LOCAL. Selecciona la cuenta disponible de la empresa 1. Las observaciones identifican expresamente la prueba de desarrollo. Guardar pago solo se utilizó para registrar los datos contables locales.'),
 ('38. Pago: resultado inicial conservado', '59_pago_prueba_guardado.jpg',
  'Esta captura conserva el resultado inicial, cuando el servidor marcaba automáticamente Cobrado. Permitió identificar el fallo; no demuestra cobro real. La partida 21101 por $100.00 y la póliza PAG-20261204-712444c20edb4e628 se conservaron. La página siguiente muestra el estado corregido del mismo registro, sin duplicarlo.'),
 ('39. Pago registrado, cobro pendiente', '60_pago_cobro_pendiente.jpg',
  'Después de corregir el servidor y recargar, HP261204-PAG01 aparece Registrado. El aviso aclara que no hay confirmación bancaria. Conserva su póliza e importe $100.00, y Agregar partida y edición siguen bloqueados. Confirmar cobro está disponible para el usuario con permiso de autorización.'),
 ('40. Confirmación con comprobación', '61_confirmar_cobro_validacion.jpg',
  'Abre Confirmar cobro. El formulario exige fecha de cobro y referencia bancaria; una fecha debe estar entre la emisión y hoy. La captura muestra la validación de un intento vacío: no envía ni guarda una confirmación. Se canceló el formulario para dejar pendiente el cobro de esta prueba. Cuando exista comprobación real, el usuario autorizado podrá confirmar; se registra fecha, referencia y usuario sin crear otra póliza.'),
 ('41. Liberación: antes de confirmar', '62_cierre_antes_liberar.jpg',
  'Después de verificar comprometido original $110.00, devengado $100.00 y remanente $10.00, se obtuvo autorización del usuario para el cierre. En Estado de Contratos, identifica HP261202-COMPRA01 y abre Liberar remanente y cerrar. La captura muestra la confirmación previa a ejecutar Liberar.'),
 ('42. Compromiso concluido', '63_compromiso_concluido.jpg',
  'El sistema liberó $10.00 y generó LR2014, ID 4043: dos movimientos, debe y haber $10.00, autorizada. El compromiso quedó Concluido y el remanente calculado en cero; después de recargar se conserva el estado y Liberar queda deshabilitado. Consultar cualquiera de las seis pólizas relacionadas recupera también la liberación. El cobro bancario sigue pendiente y no se confirmó con este cierre.'),
 ('43. Póliza de salida antes de autorizar', '64_poliza_antes_autorizar.jpg',
  'En Contabilidad, Autorización de Pólizas, busca SAL-2026-00003 y abre la póliza 14. Comprueba empresa Sucursal Operativa, año 2026, dos movimientos, debe $100.00, haber $100.00 y diferencia cero. Pulsa Autorizar póliza. La captura conserva la confirmación antes de guardar. Esta acción valida el documento de origen, empresa, ejercicio y balance; no envía a firma ni genera otra póliza.'),
 ('44. Póliza autorizada y protegida', '65_poliza_autorizada.jpg',
  'Confirma la autorización y actualiza la consulta. La póliza 14, ID 3038, quedó autorizada el 05/12/2026, con folio, dos movimientos e importes intactos. Desaparecen Autorizar, Agregar movimiento, Editar y Eliminar. Firma sigue Pendiente porque es un proceso independiente. Las 11 pruebas integrales pasaron, incluyendo concurrencia, reintento y rechazo de balance incorrecto; sus cambios se revirtieron. Se corrigió además el fallo de transacción detectado al probar la pantalla con la configuración real de reintentos.'),
 ('45. Movimientos completos de la salida', '66_poliza_movimientos_completos.jpg',
  'Desplaza la misma consulta para revisar ambos movimientos completos. Abono de $100.00 a Almacén de materiales y suministros de consumo y cargo de $100.00 a Disminución de almacén materiales y suministros de consumo. Cada línea conserva su cuenta y el concepto de SAL-2026-00003, artículo MO00001, cantidad 1.0000. El balance muestra debe y haber de $100.00, diferencia cero y dos movimientos. El reporte del expediente conserva además el detalle individual de las otras cinco pólizas relacionadas.'),
 ('46. Orden antes de conciliar el estado', '67_oc_antes_conciliar.jpg',
  'En Almacén, Recepción de pedidos, abre Cambiar orden y selecciona OC-2026-0001. La captura previa conserva la incoherencia detectada: POR SURTIR aunque se había recibido 1 de 1, pendiente cero y avance 100 %. No se debe registrar otra entrada para corregir esta etiqueta. Se comprobó la corrección del estado dentro de una transacción revertida antes de guardarla exclusivamente para esta orden de desarrollo.'),
 ('47. Orden con recepción completa', '68_oc_surtido_total.jpg',
  'La misma orden quedó SURTIDO TOTAL. Después de actualizar se mantienen solicitada 1, recibida 1, pendiente 0, avance 100 % y Recibido deshabilitado. Conserva la entrada 1009 y sus seis pólizas autorizadas. Las próximas recepciones sincronizan cantidades y estado en una transacción. Pasaron 13 pruebas integrales; los documentos temporales se revirtieron. Se corrigieron el encabezado superpuesto y el formato decimal. Opera un usuario con permiso de recepción en la empresa y ejercicio activos.'),
]
for title, file, text in steps:
    doc.add_page_break()
    doc.add_heading(title, 1)
    doc.add_paragraph(text)
    if title.startswith('47.'):
        table = doc.add_table(rows=1, cols=3)
        table.style = 'Table Grid'
        for cell, label in zip(table.rows[0].cells, ('Estado previo', 'Condición del registro', 'Resultado')):
            cell.text = label
        for values in (
            ('Por surtir', 'Entrega menor al pendiente', 'Surtido parcial'),
            ('Por surtir o parcial', 'Completa todos los renglones', 'Surtido total'),
            ('Surtido total', 'Intento de otra entrada', 'Rechazado por saldo cero'),
            ('Cerrado', 'Intento de recepción', 'Rechazado sin cambios'),
        ):
            for cell, value in zip(table.add_row().cells, values): cell.text = value
        for row in table.rows:
            for cell in row.cells:
                for paragraph in cell.paragraphs:
                    paragraph.paragraph_format.space_after = Pt(3)
                    for run in paragraph.runs: run.font.size = Pt(9)
        doc.add_paragraph()
    doc.add_picture(str(root / file), width=Inches(7))
    doc.add_paragraph('Captura real de la aplicación de desarrollo. ' + ('Anterior al guardado.' if 'antes' in file else 'Resultado de consulta.'), style='Caption')

doc.save(root / 'Continuacion_Factura_CLC_Pago.docx')
print('Continuación creada')
