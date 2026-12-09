from pathlib import Path
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, Image, PageBreak, Table, TableStyle
from reportlab.lib.styles import getSampleStyleSheet
from reportlab.lib import colors
from reportlab.lib.pagesizes import letter
from PIL import Image as PILImage

root = Path(__file__).parent
styles = getSampleStyleSheet()
for name in ('Normal', 'Title', 'Heading1', 'Heading2'):
    styles[name].fontName = 'Times-Roman' if name == 'Normal' else 'Times-Bold'
    styles[name].textColor = colors.black
styles['Normal'].fontSize = 11
styles['Normal'].leading = 14
styles['Title'].fontSize = 19
styles['Heading1'].fontSize = 15
story = []
def p(text):
    story.append(Paragraph(text, styles['Normal']))
    story.append(Spacer(1, 9))
def picture(name):
    w, h = PILImage.open(root / name).size
    story.append(Image(str(root / name), width=510, height=510*h/w))
def footer(canvas, doc):
    canvas.setFont('Times-Roman', 9)
    canvas.drawString(42, 27, 'EGestion360, desarrollo, Sucursal Operativa, ejercicio 2026')
    canvas.drawRightString(570, 27, str(doc.page))

story.append(Paragraph('Cierre del compromiso patrimonial', styles['Title']))
p('El contrato HP261207-PAT01 (3014) quedó Concluido después de la autorización expresa del usuario. Se liberaron $10.00 y el remanente quedó en $0.00. Esta continuación sustituye el pendiente de cierre señalado en el manual de factura, CLC y pago.')
story.append(Paragraph('Resultado guardado', styles['Heading1']))
for text in [
    'Contrato original por $110.00; factura y pago local por $100.00; liberación presupuestal por $10.00.',
    'Póliza LR3014, ID 6055, autorizada y balanceada. Cargo de $10.00 a Por ejercer (267161) y abono de $10.00 a Comprometido (267861), partida 51101 Mobiliario.',
    'Se conservó la póliza de compromiso CP3014, ID 6044. La liberación añade su propia póliza y queda vinculada al mismo expediente.',
    'Se corrigió la clasificación de los dos renglones de LR3014: debe corresponde a Cargo Presupuestal y haber a Abono Presupuestal. El generador también quedó corregido para futuras liberaciones. Las cuentas y los importes se conservaron.',
    'El historial de la póliza 6049 contiene seis pólizas y doce movimientos individuales. Cada póliza conserva sus importes y totales; las etapas no se suman como gasto adicional.',
    'El cheque HP261207-PAT-PAG01 permanece Registrado y sin confirmación de cobro. No se hizo una operación bancaria ni se envió documentación a terceros.',
]: p(text)
story.append(PageBreak())
story.append(Paragraph('89 Antes de confirmar el cierre', styles['Heading1']))
p('En Adquisiciones, Contratos, Estado de Contratos, filtra HP261207-PAT01 y abre Liberar remanente. La captura se guardó antes de ejecutar. El cierre sólo se aplicó después de recibir la respuesta «aplica» del usuario, porque no existe reapertura en el flujo revisado.')
picture('114_Cierre_Patrimonial_Antes_Confirmar.png')
story.append(PageBreak())
story.append(Paragraph('90 Contrato concluido', styles['Heading1']))
p('Al confirmar Liberar, la fila cambió a Concluido y la acción quedó deshabilitada. La consulta posterior confirmó saldo cero y la póliza LR3014 con dos movimientos balanceados por $10.00. Se conserva la captura del resultado guardado.')
picture('115_Cierre_Patrimonial_Aplicado.png')
p('Pendiente operativo: confirmar cobro únicamente cuando exista un comprobante bancario real. La firma externa, si corresponde, también es independiente del cierre presupuestal.')
SimpleDocTemplate(str(root/'Cierre_Compra_Patrimonial.pdf'), pagesize=letter,
    rightMargin=42, leftMargin=42, topMargin=42, bottomMargin=42).build(story, onFirstPage=footer, onLaterPages=footer)
