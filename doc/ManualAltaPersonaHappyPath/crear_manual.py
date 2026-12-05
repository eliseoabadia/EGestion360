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
p('Las claves de esta guía ya existen: para repetir el alta usa una clave y un correo nuevos. No pulses Crear con las claves de evidencia.')

page(); h('1. Solo usuario')
p('Selecciona Solo usuario. Captura la clave HP261202U01, segundo apellido Usuario y correo hp261202u01@example.invalid. Completa una contraseña inicial de al menos ocho caracteres.')
picture('01_usuario_antes_guardar.jpg',True)
doc.add_paragraph('Figura 1. Captura real inmediatamente anterior a pulsar Crear.',style='Caption')
p('Al guardar apareció: “Persona y cuenta creadas. Asigna el rol y la sucursal para habilitar el inicio de sesión.” El registro quedó visible en Usuarios y excluido de Empleados.')

page(); h('2. Usuario + nómina')
p('Selecciona Usuario + nómina. Captura la clave HP261202UN01, segundo apellido Ambos y correo hp261202un01@example.invalid. Completa la contraseña inicial.')
picture('02_usuario_nomina_antes_guardar.jpg',True)
doc.add_paragraph('Figura 2. Captura real inmediatamente anterior a pulsar Crear.',style='Caption')
p('Al guardar apareció la confirmación de persona y cuenta creadas. Este registro quedó visible tanto en Usuarios como en Empleados.')

page(); h('3. Solo nómina')
p('Selecciona Solo nómina. Captura la clave HP261202N01 y segundo apellido Nomina. La modalidad oculta correo de acceso y contraseña porque no crea una cuenta.')
picture('03_nomina_formulario_reconstruido.jpg',True)
doc.add_paragraph('Figura 3. Formulario reconstruido con los mismos datos después del alta inicial; se canceló sin reenviar. No es una captura histórica del instante anterior al primer guardado.',style='Caption')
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
