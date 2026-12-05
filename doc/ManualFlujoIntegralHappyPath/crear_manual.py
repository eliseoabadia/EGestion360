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
for name in ('Normal','Title','Heading 1','Heading 2','Caption','Header','Footer'):
    st=doc.styles[name]; st.font.name='Times New Roman'; st.font.size=Pt(12)
    st.font.color.rgb=RGBColor(0,0,0)
    st.paragraph_format.space_after=Pt(6)
    st.paragraph_format.line_spacing=1.1
doc.styles['Title'].font.size=Pt(18)
doc.styles['Heading 1'].font.size=Pt(15)
doc.styles['Caption'].font.size=Pt(10)
for border in doc.styles['Title'].element.xpath('./w:pPr/w:pBdr/w:bottom'):
    border.set(qn('w:val'),'nil')
sec.header.paragraphs[0].text='EGestion360, manual del flujo integral de desarrollo'
f=sec.footer.paragraphs[0]; f.text='Prueba de desarrollo, diciembre de 2026. Página '
field=OxmlElement('w:fldSimple'); field.set(qn('w:instr'),'PAGE'); f._p.append(field)

def p(t): doc.add_paragraph(t)
def h(t): doc.add_heading(t,1)
def new(): doc.add_page_break()
def shot(file,caption):
    path=root/file
    crops={
        '02_requisicion_antes_guardar.jpg':(400,16,1520,839),
        '03_partida_antes_guardar.jpg':(510,159,1410,697),
        '04_bien_antes_guardar.jpg':(680,24,1240,832),
        '05_cotizacion1_antes_guardar.jpg':(400,16,1520,839),
        '06_cotizacion2_antes_guardar.jpg':(400,16,1520,839),
        '07_cotizacion3_antes_guardar.jpg':(400,16,1520,839),
        '14_ampliacion_antes_guardar.jpg':(510,169,1410,687),
        '15_ampliacion_detalle_antes_guardar.jpg':(510,16,1410,839)}
    if file in crops:
        with Image.open(path) as im: cropped=im.crop(crops[file])
        path=root/(Path(file).stem+'_detalle.png'); cropped.save(path)
    with Image.open(path) as im: w,hh=im.size
    width=min(6.5, 6.1*w/hh)
    doc.add_picture(str(path),width=Inches(width))
    doc.add_paragraph(caption,style='Caption')

doc.add_heading('Compras, almacén y resguardos',0)
p('Manual de la prueba happy path ejecutada en la base de desarrollo GestionEmpresarial. Los registros indicados quedaron guardados con autorización del usuario. Las figuras de captura se tomaron antes de guardar, actualizar o autorizar la operación indicada; las figuras de resultado se identifican expresamente.')
h('Contexto y alcance')
p('Acceso: http://localhost:5242/login. Cuenta utilizada: ADMIN001. Entidad: Plataforma de Compras Integral. Sucursal: Operativa. Ejercicio: 2026. No se incluyen contraseñas. Las fechas de los documentos son 2 y 3 de diciembre de 2026.')
p('Recorrido: presupuesto autorizado, ampliación de diciembre, requisición, tres cotizaciones y precios, suficiencia y autorización, compromiso, orden de compra, recepción al almacén y consulta de pólizas. Se probó además la creación de un bien patrimonial y su asignación a resguardo.')
p('No se enviaron correos a proveedores ni se ejecutaron pagos o firmas externas. La recepción del consumible y el alta del bien patrimonial son dos casos de prueba distintos: la caja de archivo no se convirtió en silla ni en activo patrimonial.')
h('Cómo repetir la prueba')
p('Usa nuevos identificadores y revisa entidad y ejercicio antes de comenzar. Los folios de esta guía ya existen. No vuelvas a guardar las mismas altas. Al autorizar, comprueba el estado final y que los controles de edición y eliminación queden bloqueados.')

new(); h('Resultados guardados')
t=doc.add_table(rows=1,cols=3); t.style='Table Grid'
for c,s in zip(t.rows[0].cells,['Documento','Identificación','Resultado']): c.text=s
for row in [
 ('Ampliación','ADQ-2026-1-0001','Autorizada, diciembre $1,000.00'),
 ('Requisición','REQ-2026-002010, ID 2010','Una caja, partida 21101'),
 ('Cotizaciones','Tres proveedores','Precios $100, $110 y $120; promedio $110'),
 ('Suficiencia','Requisición 2010','Generada y autorizada'),
 ('Compromiso','HP261202-COMPRA01, ID 2014','Vigente, $110.00'),
 ('Orden de compra','OC-2026-0001, ID 2014','Autorizada, $100.00'),
 ('Entrada','ID 1009, detalle OC 2014','Una pieza recibida, pendiente cero'),
 ('Póliza ampliación','Clave 13, ID 2038','Autorizada, debe = haber = $1,000'),
 ('Póliza compromiso','CP2014, ID 3036','Autorizada, debe = haber = $110'),
 ('Bien patrimonial','43-I450400318-63008, ID 18296','Silla de prueba, valor $100'),
 ('Resguardo','RES-2026-00003, ID 3','Un bien asignado, valor $100')]:
    for c,s in zip(t.add_row().cells,row): c.text=s
p('La suficiencia usa el promedio de las tres cotizaciones ($110). La orden adjudica la cotización de $100; por eso ambos importes son distintos. La entrada conserva ese costo unitario de $100.')
p('La clave de la póliza de ampliación es 13; su identificador interno es 2038. La clave CP2014 corresponde al identificador interno 3036.')

steps=[
('1. Revisar presupuesto','01_presupuesto_autorizado.jpg','Consulta el presupuesto autorizado y su distribución mensual. La partida usada es 21101, programa 02030203, área ALMACÉN TULTITLÁN y fuente 4, Ingresos propios.','Resultado de consulta del presupuesto previo.'),
('2. Capturar requisición','02_requisicion_antes_guardar.jpg','Abre Adquisiciones > Requisiciones y crea el encabezado con fecha 02/12/2026, área ALMACÉN TULTITLÁN y solicitante GABRIELA CORONA ESPINOSA. El folio generado fue REQ-2026-002010. Usa ese folio como referencia definitiva.','Captura real antes de crear la requisición.'),
('3. Agregar partida a la requisición','03_partida_antes_guardar.jpg','Abre la requisición y agrega la clasificación del presupuesto autorizado. Se capturó un importe de $116.00. Comprueba que coincidan programa, partida, área y fuente.','Captura antes de guardar la partida.'),
('4. Agregar bien solicitado','04_bien_antes_guardar.jpg','Agrega una pieza de MO00001, CAJA DE CARTON P/ARCHIVO T/OFICIO, unidad PIEZA. Revisa cantidad y observaciones antes de guardar.','Captura antes de guardar el detalle de requisición.'),
('5. Primera cotización','05_cotizacion1_antes_guardar.jpg','Desde la requisición crea una cotización para ABASTECEDOR CORPORATIVO, S.A. DE C.V. Mantén desactivado el envío de correo en esta prueba.','Captura antes de crear la primera cotización.'),
('6. Segunda cotización','06_cotizacion2_antes_guardar.jpg','Crea la segunda cotización para BFS INGENIERÍA APLICADA, S.A. DE C.V., con el mismo bien y cantidad.','Captura antes de crear la segunda cotización.'),
('7. Tercera cotización','07_cotizacion3_antes_guardar.jpg','Crea la tercera cotización para BUFETE DE INFORMÁTICA COMPUTACIONAL, S.A. DE C.V. Son tres proveedores distintos.','Captura antes de crear la tercera cotización.'),
('8. Recibir primer precio','08_precio1_antes_guardar.jpg','Abre Recibir precios en la primera cotización. Captura $100.00 para una pieza y guarda.','Captura antes de guardar el primer precio.'),
('9. Recibir segundo precio','09_precio2_antes_guardar.jpg','En la segunda cotización captura $110.00 para una pieza y guarda.','Captura antes de guardar el segundo precio.'),
('10. Recibir tercer precio','10_precio3_antes_guardar.jpg','En la tercera cotización captura $120.00. Verifica que los tres precios estén completos antes de solicitar suficiencia.','Captura antes de guardar el tercer precio.'),
('11. Ampliar el presupuesto del mes','14_ampliacion_antes_guardar.jpg','La primera solicitud de suficiencia se detuvo porque diciembre tenía saldo cero. Abre Presupuesto > Presupuesto modificado > Ampliaciones y registra la justificación de prueba HP261202-PRES01.','Captura antes de guardar la ampliación.'),
('12. Distribuir la ampliación','15_ampliacion_detalle_antes_guardar.jpg','Vincula el presupuesto autorizado ID 3 y captura $1,000.00 en diciembre. No distribuyas el importe en un mes distinto del documento.','Captura antes de guardar el detalle de ampliación.'),
('13. Enviar y autorizar ampliación','22_ampliacion_antes_autorizar.jpg','Solicita autorización y después autoriza la ampliación. El problema de ejercicio activo detectado en el envío quedó corregido; la operación pudo completarse.','Confirmación real anterior a autorizar la ampliación.'),
('14. Generar suficiencia','24_suficiencia_con_saldo_antes_guardar.jpg','Regresa a la requisición. Genera la suficiencia con fecha 02/12/2026 y revisa el promedio de $110.00. La validación actual exige que la fecha de solicitud no sea posterior a la de requisición.','Captura válida antes de generar la suficiencia.'),
('15. Autorizar suficiencia','25_autorizacion_suficiencia_antes_guardar.jpg','Abre Consultar autorizaciones y Nueva autorización. Selecciona REQ-2026-002010, GABRIELA CORONA ESPINOSA, fecha 03/12/2026 y estado Autorizada.','Captura antes de guardar la autorización de suficiencia.'),
('16. Capturar compromiso','27_compromiso_antes_actualizar.jpg','En Registro de Compromiso selecciona la suficiencia autorizada y el proveedor ABASTECEDOR CORPORATIVO. Usa HP261202-COMPRA01 y monto $110.00. Esta figura documenta la actualización del encabezado antes de dejarlo definitivo.','Captura real antes de actualizar la referencia del compromiso.'),
('17. Autorizar compromiso','28_compromiso_antes_autorizar.jpg','Revisa el compromiso y confirma Autorizar. Se generó la póliza CP2014 y el contrato pasó a Vigente, con cambios operativos bloqueados.','Confirmación anterior a autorizar el compromiso.'),
('18. Crear orden de compra','30_orden_antes_guardar.jpg','En Órdenes de Compra crea una orden vinculada a REQ-2026-002010. Adjudica la cotización de ABASTECEDOR CORPORATIVO por $100.00. El folio generado es OC-2026-0001.','Captura antes de crear la orden.'),
('19. Agregar bien a la orden','31_orden_bien_antes_guardar.jpg','Agrega el bien de la cotización adjudicada. Cantidad: una pieza; precio: $100.00; IVA capturado: cero. No alteres el bien ni la unidad que provienen de la cotización.','Captura antes de agregar el detalle a la orden.'),
('20. Agregar partida a la orden','32_orden_partida_antes_guardar.jpg','Selecciona partida 21101 y fuente 4, Ingresos propios. Captura $100.00 para que la distribución coincida con el total de la orden.','Captura antes de agregar la partida a la orden.'),
('21. Autorizar orden','33_orden_antes_autorizar.jpg','Verifica bien, cantidad, precio y distribución; después autoriza. La orden queda bloqueada y se habilita el seguimiento de Recepción de pedidos.','Confirmación anterior a autorizar la orden.'),
('22. Ingresar al almacén','35_entrada_antes_guardar.jpg','En Recepción de pedidos selecciona OC-2026-0001 y Recibir. En Más datos de la entrada captura área ALMACÉN TULTITLÁN y factura de prueba HP261202-COMPRA01. Cantidad uno, costo unitario $100.00, fecha 03/12/2026.','Captura antes de registrar la entrada.'),
('23. Crear resguardo','37_resguardo_antes_guardar.jpg','En Patrimonio > Resguardos crea un resguardo para GABRIELA CORONA ESPINOSA, área ALMACÉN TULTITLÁN, fecha 03/12/2026 y observación HP261202-RES01.','Captura antes de crear el resguardo.'),
('24. Crear bien patrimonial','38_bien_patrimonial_antes_guardar.jpg','Este caso es independiente del consumible recibido. Crea una silla de prueba, tipo SILLA DE METAL, valor $100.00, factura HP261202-RES01 y ubicación ALMACÉN TULTITLÁN. Déjala sin resguardo inicial para probar la asignación posterior.','Captura antes de crear el bien patrimonial.'),
('25. Asignar el bien al resguardo','40_resguardo_asignacion_antes_guardar.jpg','Abre RES-2026-00003 y Agregar bien. Selecciona 43-I450400318-63008, HP261202-RES01 Silla de prueba, y guarda. La regla corregida permite encontrar el bien disponible.','Captura antes de guardar la asignación.')]
for title,file,text,caption in steps:
    new(); h(title); p(text); shot(file,caption)

new(); h('Comprobar recepción y resguardo')
p('La recepción muestra una pieza solicitada, una recibida, pendiente cero y avance del 100 %. La acción Recibir queda deshabilitada para impedir una segunda entrada del mismo saldo.')
shot('36_entrada_recibida_completa.jpg','Resultado posterior a guardar: recepción completa.')
new(); h('Comprobar custodia del bien')
p('RES-2026-00003 muestra un bien y valor $100.00. En la base, el bien 18296 tiene EstaResguardado = 1 y Resguardo = 3; existe un detalle activo de asignación.')
shot('41_resguardo_con_bien_asignado.jpg','Resultado posterior a guardar: bien asignado al responsable.')
new(); h('Comprobar póliza y bloqueos')
p('CP2014 contiene dos movimientos: cargo y abono por $110.00. Está autorizada, balanceada y con diferencia cero. La pantalla permite consulta y conserva el flujo de firma; oculta cambios de encabezado, altas, edición y eliminación de movimientos de la póliza bloqueada.')
shot('42_poliza_compromiso_balanceada.jpg','Resultado consultado: póliza del compromiso balanceada.')

new(); h('Incoherencias corregidas y pruebas')
for text in [
 'Acciones visibles: se corrigieron 385 usos de visibilidad de botones en 144 pantallas. El control anterior ignoraba esa propiedad. Ahora las condiciones de permisos y estado se aplican desde el renderizado.',
 'Anteproyecto autorizado: se ocultan Autorizar, Editar y Eliminar; se ofrece consulta de solo lectura. La prueba visual sobre cuatro registros autorizados mostró cero botones de autorizar, editar o eliminar y cuatro consultas.',
 'Ejercicio en acciones de proceso: los envíos que usaban el cliente HTTP directo ya conservan el año presupuestal seleccionado. Se pudo enviar y autorizar la ampliación.',
 'Pólizas autorizadas o bloqueadas: se ocultan las operaciones de modificación del encabezado y los movimientos. Antes de abrir cambios se vuelve a consultar su estado.',
 'Recepción: no se exige cantidad cuando no hay un bien seleccionado. Se reinicia el control al cambiar de renglón, evitando conservar el error del formulario vacío después de recibir.',
 'Orden autorizada: el título cambia a Consulta y recepción de la orden, de acuerdo con el estado de solo consulta.',
 'Bien localizado: se corrigió el procedimiento que usaba Localizado para determinar EstaResguardado. Estar físicamente localizado ya no implica tener un resguardo.',
 'Verificación: compilación del frontend sin errores ni advertencias; cinco pruebas de visibilidad aprobadas; diecinueve pruebas de contexto de ejercicio y sesión aprobadas; dos casos SQL de estado del bien aprobados dentro de una transacción revertida.'
]: doc.add_paragraph(text,style='List Bullet')
h('Observaciones del recorrido')
p('La creación inicial de un anteproyecto nuevo se canceló porque el selector de áreas estaba vacío; se usó una ampliación del presupuesto autorizado existente. En la continuación se corrigió la consulta de áreas del rol SuperAdmin ya existente y se verificó al crear la salida. No se crearon asignaciones de áreas ni roles. El mensaje de seguimiento de la requisición se comprobó actualizado tras recargar. No se realizaron firmas externas ni pruebas de pago.')
p('La regla de fechas de suficiencia se documenta tal como opera actualmente; no se cambió. No se borraron datos existentes. La única reparación de estado en datos fue la del bien 18296 recién creado para esta prueba, antes de asignarlo al resguardo.')

new(); h('Continuación: salida y entrega del material')
p('La entrada 1009, recibida desde OC-2026-0001, se entregó mediante SAL-2026-00003, solicitud interna 1009. La salida quedó SURTIDA, autorizada, con una pieza entregada y pendiente cero. El estado persistió después de recargar y Registrar entrega quedó bloqueado.')
p('Se generó la póliza de diario 14, identificador interno 3038, con debe y haber por $100.00 y diferencia cero. Está balanceada y sin autorizar; no se envió a firma. La autorización de la solicitud de salida y la autorización contable de la póliza son estados distintos.')
p('Durante el primer intento, una colisión del consecutivo contable revirtió la entrega. Se corrigió el generador y se reintentó la misma solicitud pendiente. No se creó una segunda salida ni se renumeraron pólizas existentes.')
h('Verificación adicional')
for text in [
 'Cuatro casos de acceso a áreas aprobados: administrador, cuenta ordinaria sin áreas, consulta de otro usuario y rechazo de una creación directa sin área autorizada, sin escritura.',
 'Caso de existencias aprobado: MO00001 queda en cero piezas y valor cero; MO00482 conserva 40 piezas por $400.00 a costo unitario $10.00.',
 'Generador contable: prueba con contador atrasado omitió la clave 13 ocupada y reservó 14 y 15; se revirtió el contador de prueba.',
 'Corrección de consulta: el valor disponible usa la cantidad restante y costo unitario; se quitaron las columnas de fecha y factura del saldo agrupado, que antes mostraban una fecha inexistente.'
]: doc.add_paragraph(text,style='List Bullet')

continuation=[
 ('26. Crear solicitud de salida','43_salida_antes_guardar.jpg','Abre Almacén > Solicitudes de Salida > Nueva solicitud. Selecciona ALMACÉN TULTITLÁN como área solicitante y de entrega, solicitante ADMIN001, fecha 03/12/2026 y justificación HP261203-SAL01 Entrega material de prueba.','Captura real antes de crear la solicitud.'),
 ('27. Solicitar la existencia recibida','44_salida_bien_antes_guardar.jpg','Abre SAL-2026-00003, Ver bienes y Agregar bien. Selecciona la existencia MO00001-162CCA84A419482C895966, procedente de la entrada 1009. Solicitada una, autorizada una, entregada cero.','Captura real antes de guardar el bien solicitado.'),
 ('28. Autorizar solicitud de salida','45_salida_antes_autorizar.jpg','Revisa la solicitud y pulsa Autorizar solicitud. La confirmación deja la solicitud lista para surtirse.','Confirmación anterior a autorizar la solicitud.'),
 ('29. Registrar la entrega','49_entrega_reintento_antes_guardar.jpg','Abre Suministros de salida, selecciona SAL-2026-00003 y Registrar entrega. Captura entregada una y observación HP261203-SAL01 Entrega completa. Esta captura corresponde al reintento después de corregir el consecutivo contable.','Captura antes de guardar la entrega definitiva.'),
 ('30. Verificar entrega completa','50_salida_surtida_confirmada.jpg','Comprueba estado SURTIDA, una pieza entregada y pendiente cero. Registrar entrega queda deshabilitado. Recarga y verifica que el estado se mantenga.','Resultado posterior a guardar: salida surtida.'),
 ('31. Consultar póliza de salida','51_poliza_salida_balanceada.jpg','Busca SAL-2026-00003 en Contabilidad > Pólizas. Abre la póliza 14 y revisa sus dos movimientos por $100.00. Su autorización contable sigue pendiente.','Resultado de consulta: balanceada, sin autorizar.'),
 ('32. Consultar saldo disponible','53_existencia_corregida.jpg','Abre Almacén > Existencias Registradas y busca MO00001. El bien entregado debe mostrar cero piezas, valor cero y estado Sin existencia.','Consulta final posterior a la corrección del saldo.')]
for title,file,text,caption in continuation:
    new(); h(title); p(text); shot(file,caption)

doc.save(root/'Manual_Flujo_Integral_HappyPath.docx')
print('Manual DOCX creado')
