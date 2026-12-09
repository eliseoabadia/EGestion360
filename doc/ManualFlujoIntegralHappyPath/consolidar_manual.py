from pathlib import Path
from io import BytesIO
from pypdf import PdfReader, PdfWriter
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, Table, TableStyle, PageBreak
from reportlab.lib.styles import getSampleStyleSheet
from reportlab.lib import colors
from reportlab.lib.pagesizes import letter
from reportlab.pdfgen import canvas
import json

root = Path(__file__).resolve().parent
docroot = root.parent
sections = [
    ('Presupuesto, compra y almacén de consumibles', root/'Manual_Flujo_Integral_HappyPath.pdf'),
    ('Factura, CLC, pago y cierre de consumibles', root/'Continuacion_Factura_CLC_Pago.pdf'),
    ('Compra patrimonial, recepción y resguardo', root/'Compra_Patrimonial_Hasta_Resguardo.pdf'),
    ('Factura, CLC y pago patrimonial', root/'Pago_Compra_Patrimonial.pdf'),
    ('Cierre definitivo del compromiso patrimonial', root/'Cierre_Compra_Patrimonial.pdf'),
    ('Póliza de consumibles, historial detallado', docroot/'ReportePolizaHistorial/Poliza_CP2014_Con_Historial.pdf'),
    ('Póliza patrimonial, historial detallado final', docroot/'ReportePolizaHistorial/Poliza_Patrimonial_6049_Historial_Completo.pdf'),
    ('Nómina, alta de persona en las tres modalidades', docroot/'ManualAltaPersonaHappyPath/Manual_AltaPersona_HappyPath.pdf'),
]
styles=getSampleStyleSheet()
for n in ('Normal','Title','Heading1'):
    styles[n].fontName='Times-Roman' if n=='Normal' else 'Times-Bold'
    styles[n].textColor=colors.black
styles['Normal'].fontSize=11; styles['Normal'].leading=14
styles['Title'].fontSize=19; styles['Heading1'].fontSize=15
story=[]
def p(text):
    story.extend([Paragraph(text,styles['Normal']),Spacer(1,8)])
def table(rows,widths):
    t=Table([[Paragraph(str(v),styles['Normal']) for v in row] for row in rows],colWidths=widths,hAlign='LEFT')
    t.setStyle(TableStyle([('VALIGN',(0,0),(-1,-1),'TOP'),('GRID',(0,0),(-1,-1),.4,colors.lightgrey),('BACKGROUND',(0,0),(-1,0),colors.whitesmoke),('TOPPADDING',(0,0),(-1,-1),6),('BOTTOMPADDING',(0,0),(-1,-1),6)]))
    story.extend([t,Spacer(1,12)])
story.append(Paragraph('Manual integral del flujo probado',styles['Title']))
p('EGestion360, GestionEmpresarial de desarrollo. Empresa 1, Sucursal Operativa, ejercicio 2026. Consolidación y comprobaciones al 7 de diciembre de 2026.')
p('El documento reúne las pantallas antes de guardar, los resultados persistidos y las pólizas con sus movimientos y documentos de origen. Conserva las etapas de prueba en orden y añade el cierre final.')
story.append(Paragraph('Estado final comprobado',styles['Heading1']))
table([
    ('Expediente','Resultado'),
    ('Consumibles, HP261202-COMPRA01','Compra recibida y salida registrada. Factura, CLC y pago local documentados; compromiso cerrado con liberación de $10.'),
    ('Patrimonial, HP261207-PAT01','OC-2026-0002 recibida, bien 19296 y resguardo RES-2026-00004. Factura y pago local por $100. Contrato concluido y remanente $0.'),
    ('Pólizas patrimoniales','Seis pólizas autorizadas y balanceadas, doce movimientos. Incluye LR3014 (6055) por $10. Los importes se conservan por póliza, sin sumar etapas como gasto.'),
    ('Cobro y firmas','Los pagos permanecen registrados sin cobro bancario confirmado. Las firmas externas son independientes y no se enviaron como prueba.'),
],[145,383])
story.append(Paragraph('Altas de persona revalidadas',styles['Heading1']))
table([('Modalidad','Clave guardada','Cuenta','En nómina'),('Solo usuario','HP261202U01','Sí','No'),('Usuario + nómina','HP261202UN01','Sí','Sí'),('Solo nómina','HP261202N01','No','Sí')],[150,180,85,113])
p('Se revalidaron las tres modalidades, 20 casos de validación SQL y dos comprobaciones de transacciones sin llamador; todos pasaron con rollback. También pasaron 38 pruebas de contrato, API y arquitectura. Las tres altas previamente guardadas continúan activas; no se crearon cuentas adicionales.')
story.append(PageBreak())
story.append(Paragraph('Índice general',styles['Title']))
rows=[('Sección','Páginas')]
manifest=[]; page=3
for title,path in sections:
    reader=PdfReader(path); count=len(reader.pages)
    rows.append((title,f'{page}–{page+count-1}'))
    manifest.append({'section':title,'source':str(path),'start':page,'pages':count})
    page+=count
table(rows,[440,88])
story.append(Paragraph('Cómo leer las evidencias',styles['Heading1']))
p('Los folios y pantallas se conservan tal como se registraron en cada etapa. Una indicación de pendiente en una sección anterior describe ese momento: el cierre patrimonial de la sección siguiente y el último historial muestran el resultado definitivo.')
p('La numeración inferior “Integral” recorre todo el archivo. Los números originales de cada manual se conservan para identificar las capturas. Los marcadores del PDF permiten abrir directamente cada sección.')
p('En Solo nómina, el formulario incluido se reconstruyó después del alta inicial y se canceló sin reenviar. Su pie lo identifica expresamente; no es una captura histórica anterior al primer guardado.')
p('Las pruebas de alta verifican registro de persona, cuenta y participación en nómina. No equivalen al cálculo, timbrado o dispersión de una nómina. Las cuentas de prueba no tienen un inicio de sesión validado ni se les asignaron permisos adicionales.')
intro=BytesIO()
SimpleDocTemplate(intro,pagesize=letter,leftMargin=42,rightMargin=42,topMargin=36,bottomMargin=38).build(story)
intro.seek(0); front=PdfReader(intro)
assert len(front.pages)==2, f'La portada cambió: {len(front.pages)} páginas'
writer=PdfWriter(); writer.append(front)
for record,(_,path) in zip(manifest,sections):
    before=len(writer.pages); reader=PdfReader(path)
    writer.append(reader,import_outline=False)
    writer.add_outline_item(record['section'],before)
    # La consolidación debe conservar exactamente el texto de cada página fuente.
    for i,source in enumerate(reader.pages):
        assert writer.pages[before+i].extract_text()==source.extract_text(), (path,i)
total=len(writer.pages)
for i,page in enumerate(writer.pages):
    overlay=BytesIO(); c=canvas.Canvas(overlay,pagesize=(float(page.mediabox.width),float(page.mediabox.height)))
    c.setFont('Times-Roman',8); c.drawRightString(float(page.mediabox.width)-30,10,f'Integral {i+1} de {total}'); c.save(); overlay.seek(0)
    page.merge_page(PdfReader(overlay).pages[0])
writer.add_metadata({'/Title':'EGestion360 - Manual integral del flujo probado','/Subject':'Evidencias de compras, almacén, patrimonio, pólizas y alta de persona','/Author':'EGestion360'})
output=root/'Manual_Integral_Consolidado.pdf'
with output.open('wb') as f: writer.write(f)
check=PdfReader(output)
assert len(check.pages)==128
assert all(page.extract_text().strip() for page in check.pages)
(root/'Manual_Integral_Indice.json').write_text(json.dumps({'pages':total,'sections':manifest,'checks':'Texto de todas las páginas fuente conservado; numeración global añadida; todas las páginas con texto.'},ensure_ascii=False,indent=2),encoding='utf-8')
print(f'{output}: {total} páginas, {len(manifest)} secciones; integridad comprobada.')
