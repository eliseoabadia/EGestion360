from pathlib import Path
from PIL import Image
from docx import Document
from docx.shared import Inches, Pt, RGBColor
from docx.oxml import OxmlElement
from docx.oxml.ns import qn

root = Path(__file__).parent
doc = Document()
sec = doc.sections[0]
sec.page_width, sec.page_height = Inches(8.5), Inches(11)
sec.top_margin = sec.bottom_margin = sec.left_margin = sec.right_margin = Inches(1)
for name in ['Normal','Title','Heading 1','Heading 2','Caption','Header','Footer']:
    style = doc.styles[name]
    style.font.name = 'Times New Roman'
    style.font.color.rgb = RGBColor(0,0,0)
    style.font.size = Pt(12 if name == 'Normal' else 10 if name in ['Caption','Header','Footer'] else 18 if name == 'Title' else 15)
    style.paragraph_format.space_after = Pt(6)
    style.paragraph_format.line_spacing = 1.1
    rpr = style.element.find(qn('w:rPr'))
    if rpr is not None:
        fonts = rpr.find(qn('w:rFonts'))
        if fonts is not None:
            for attr in list(fonts.attrib):
                if 'Theme' in attr: del fonts.attrib[attr]
for border in doc.styles['Title'].element.xpath('./w:pPr/w:pBdr/w:bottom'):
    border.set(qn('w:val'),'nil')
sec.header.paragraphs[0].text = 'EGestion360 — Guía de alta de persona'
footer = sec.footer.paragraphs[0]
footer.text = 'Desarrollo, 2 de diciembre de 2026'
footer.add_run('   ')
field = OxmlElement('w:fldSimple'); field.set(qn('w:instr'),'PAGE'); footer._p.append(field)

def p(text): doc.add_paragraph(text)
def h(text): doc.add_heading(text,1)
def page(): doc.add_page_break()
def picture(filename, modal=False):
    path = root / filename
    if modal:
        im = Image.open(path)
        path = root / (Path(filename).stem + '_detalle.png')
        im.crop((500,50,1420,865)).save(path)
    doc.add_picture(str(path),width=Inches(6.5))

doc.add_heading('Alta de persona: manual y prueba exitosa',0)
p('Las tres modalidades se probaron desde la interfaz y quedaron guardadas en la base de desarrollo, con autorización del usuario. Esta guía muestra los datos capturados, las pantallas del formulario y la verificación posterior.')
h('Entrar y abrir el formulario')
for text in ['Abre http://localhost:5242/login e inicia sesión con tu cuenta autorizada.',
             'Selecciona Sucursal Operativa. Verifica la entidad Plataforma de Compras Integral y el ejercicio 2026.',
             'Abre Configuración > Sistema > Usuario > Alta de persona.',
             'Selecciona una modalidad, completa sus campos y revisa la información antes de pulsar Crear.']:
    doc.add_paragraph(text,style='List Number')
h('Elegir modalidad')
t=doc.add_table(rows=1, cols=3); t.style='Table Grid'
for c,txt in zip(t.rows[0].cells,['Modalidad','Cuenta','Empleado en nómina']): c.text=txt
for row in [('Solo usuario','Sí','No'),('Usuario + nómina','Sí','Sí'),('Solo nómina','No','Sí')]:
    for c,txt in zip(t.add_row().cells,row): c.text=txt
p('Nacimiento usado: 01/01/1990. Inicio: 02/12/2026. Nombre: Prueba Happy Path. Primer apellido: Desarrollo. Las contraseñas permanecen ocultas y no se incluyen en este manual.')
p('Las claves HP261202U01, HP261202UN01 y HP261202N01 ya existen. DOC26U001, DOC26UN01 y DOC26N001 aparecen únicamente en las capturas previas; sus formularios se cancelaron sin guardar. Para repetir el alta usa una clave y un correo nuevos.')

page(); h('1. Solo usuario')
p('Selecciona Solo usuario. La captura muestra el formulario lleno antes de Crear, con datos temporales DOC26U001 y correo doc26u001@example.invalid. Se canceló después de tomar la imagen; esta clave de vista previa no se guardó. En la prueba happy path, el registro persistido fue HP261202U01.')
picture('06_solo_usuario_antes_guardar.png')
doc.add_paragraph('Figura 1. Formulario capturado antes de guardar; la contraseña está enmascarada. Vista previa temporal cancelada.',style='Caption')
p('Al guardar apareció: “Persona y cuenta creadas. Asigna el rol y la sucursal para habilitar el inicio de sesión.” El registro quedó visible en Usuarios y excluido de Empleados.')

page(); h('2. Usuario + nómina')
p('Selecciona Usuario + nómina. La captura muestra la vista previa DOC26UN01 y correo doc26un01@example.invalid antes de Crear. Se canceló sin guardar; la clave de pantalla no se persistió. La prueba happy path guardada corresponde a HP261202UN01.')
picture('07_usuario_nomina_antes_guardar.png')
doc.add_paragraph('Figura 2. Formulario capturado antes de guardar; la contraseña está enmascarada. Vista previa temporal cancelada.',style='Caption')
p('Al guardar apareció la confirmación de persona y cuenta creadas. Este registro quedó visible tanto en Usuarios como en Empleados.')

page(); h('3. Solo nómina')
p('Selecciona Solo nómina. La captura muestra la vista previa DOC26N001 antes de Crear. Correo y contraseña no aparecen porque esta modalidad no crea cuenta. Se canceló sin guardar. El registro de nómina persistido en la prueba happy path es HP261202N01.')
picture('08_solo_nomina_antes_guardar.png')
doc.add_paragraph('Figura 3. Formulario capturado antes de guardar. Vista previa temporal cancelada.',style='Caption')
p('La primera alta se confirmó con “Persona registrada en nómina.” El registro quedó visible en Empleados y sin cuenta de usuario.')

page(); h('4. Verificar las cuentas guardadas')
p('En Configuración > Sistema > Usuario busca HP261202 y pulsa Buscar. Deben aparecer exactamente los dos registros con cuenta.')
picture('04_usuarios_guardados.jpg')
doc.add_paragraph('Figura 4. Listado real filtrado después de guardar las modalidades con cuenta.',style='Caption')
for text in ['HP261202U01: Prueba Happy Path Desarrollo Usuario.', 'HP261202UN01: Prueba Happy Path Desarrollo Ambos.']:
    doc.add_paragraph(text,style='List Bullet')
p('Solo nómina no aparece en este listado. Las cuentas nuevas requieren asignar rol y sucursal para habilitar su acceso; no se realizaron esas asignaciones ni se probó el login de estas cuentas.')

page(); h('5. Verificar los empleados guardados')
p('Abre Nómina > Recursos Humanos > Empleados. Busca HP261202 y pulsa Buscar. Deben aparecer exactamente las dos modalidades que participan en nómina.')
picture('05_nomina_guardada.jpg')
doc.add_paragraph('Figura 5. Listado real de empleados filtrado después de guardar.',style='Caption')
h('Resultado confirmado en SQL Server')
t=doc.add_table(rows=1,cols=4); t.style='Table Grid'
for c,txt in zip(t.rows[0].cells,['Clave','Persona ID','Usuario ID','En nómina']): c.text=txt
for row in [('HP261202U01','1081','38','No'),('HP261202UN01','1082','39','Sí'),('HP261202N01','1080','Sin cuenta','Sí')]:
    for c,txt in zip(t.add_row().cells,row): c.text=txt
p('Consulta de lectura sobre GestionEmpresarial con app_gestion: las tres personas están activas, pertenecen a la empresa 1 y fueron creadas por el actor 1. Las dos cuentas están vinculadas correctamente. Los tres registros quedaron guardados; no se eliminaron ni se revirtieron.')
p('Alcance: happy path de autenticación administrativa, alta desde interfaz, confirmación, consulta en ambos listados y comprobación de persistencia. No incluye contratación, cálculo de nómina, asignación de permisos ni acceso de los usuarios creados.')

for table in doc.tables:
    table.autofit = False
    for cell in table.rows[0].cells:
        for run in cell.paragraphs[0].runs: run.bold=True
    for row in table.rows:
        for cell in row.cells:
            for para in cell.paragraphs:
                para.paragraph_format.space_after=Pt(4)
                for run in para.runs: run.font.size=Pt(10)
doc.save(root/'Manual_AltaPersona_HappyPath.docx')
print(root/'Manual_AltaPersona_HappyPath.docx')
