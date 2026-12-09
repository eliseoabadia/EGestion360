# Validación de NOM.AltaPersonaModalidad

Fecha: 2026-12-01. Destino: `tcp:127.0.0.1,1433`, base de desarrollo
`GestionEmpresarial`, usuario `app_gestion`. Se utilizó `sqlcmd -N -C`.

## Resultado de las modalidades

Cada caso se ejecutó dentro de una transacción exterior que terminó en `ROLLBACK`.
Las cifras corresponden al estado observado antes de revertir.

| Modalidad | NOM.Persona | SIS.Usuario | AspNetUsers vinculado | Empleado visible |
|---|---:|---:|---:|---:|
| Usuario | 1 | 1 | 1 | 0 |
| UsuarioNomina | 1 | 1 | 1 | 1 |
| Nomina | 1 | 0 | 0 | 1 |

Se comprobó empresa, actor/fecha de creación, estado activo, `ParticipaNomina`,
vínculo `AspNetUserId`/`PkIdUsuario` y coincidencia entre `Vw_RhEmpleado`,
`Vw_OperacionNomina` (empleados) y `Vw_RhEntidadNomina` (Persona).
Después de cada rollback se verificó que no quedaran personas, usuarios ni
cuentas de las claves/correos únicos generados por la prueba.

## Fallos reproducidos y corrección aplicada

La prueba original del repositorio pasó antes y después de la corrección.
La revisión ampliada reprodujo seis fallos: nombre vacío e inicio anterior al
nacimiento aceptados; nacimiento fuera del rango de `datetime`, nacimiento nulo,
empresa inexistente y actor inexistente devolvían errores técnicos (242, 515 o 547).
Una llamada con modalidad inválida y sin transacción exterior dejó
`@@TRANCOUNT=1`, `XACT_STATE()=-1` en el manejador del llamador.

Se aplicó `Scripts/20261201_AltaPersonaModalidad_Validacion.sql` en desarrollo:

- Validaciones de campos, longitudes sin truncamiento silencioso, fechas,
  credenciales obligatorias y empresa/actor activos, con errores 51403–51409.
- Comprobación de duplicados antes de insertar, conservando bloqueos de rango.
- Transacción propia con rollback al fallar; si existe una transacción exterior,
  se conserva su propiedad y se usa un savepoint. Una transacción exterior no
  confirmable debe ser revertida por su llamador.
- No se modificaron tablas ni registros existentes.

En el repositorio, la API delega al servicio de aplicación y al servicio de negocio;
la validación compartida incluye fechas y requisitos de cuenta. Los errores del
procedimiento se traducen a una respuesta de validación. Se conserva el mecanismo
de credenciales y los permisos existentes. Estos cambios de aplicación quedaron
en código y compilados; no se reinició ni desplegó una instancia de la API.

## Verificaciones finales

- `AltaPersonaModalidad.validation.sql`: 20 casos correctos y 2 comprobaciones
  adicionales sin transacción exterior, antes y después de abrir la transacción
  propia. Incluye las tres modalidades, duplicados, vacíos, fechas, longitudes,
  empresa/actor, auditoría, vistas y rollback.
- `AltaPersonaModalidad.integration.sql`: tres modalidades verificadas. Se corrigió
  la agregación que emitía la advertencia de eliminación de valores NULL.
- `dotnet test Tests/EG.UnidTest/EG.UnidTest.csproj --no-restore --filter
  "FullyQualifiedName~AltaPersona|FullyQualifiedName~ControllerLayerTests" --verbosity quiet`:
  38 pruebas correctas (20 de contrato, 8 de controller y 10 de arquitectura).
- `dotnet build FrontEnd/EG.Web/EG.Web.csproj --no-restore --verbosity quiet`:
  sin errores ni advertencias. La ejecución de pruebas también compiló el backend.

Las pruebas de controller usan un servicio simulado: verifican delegación,
contexto autenticado, permiso adicional de nómina y respuesta de error. No se
ejecutó una sesión de navegador ni un alta mediante HTTP; las escrituras reales
se probaron directamente con el procedimiento. No se asignaron roles ni sucursales,
ni se validó el inicio de sesión de las cuentas temporales.

## Repetición y recuperación

Con `SQLCMDPASSWORD` configurada en el proceso, ejecutar ambos archivos de prueba:

```powershell
sqlcmd -S tcp:127.0.0.1,1433 -d GestionEmpresarial -U app_gestion -N -C -b -f 65001 -i Tests/Sql/AltaPersonaModalidad.validation.sql
sqlcmd -S tcp:127.0.0.1,1433 -d GestionEmpresarial -U app_gestion -N -C -b -f 65001 -i Tests/Sql/AltaPersonaModalidad.integration.sql
```

Para una instalación nueva, aplicar primero la migración del 20261130 y después
la corrección del 20261201. La definición anterior exacta se guardó antes del cambio
en `Scripts/Rollback/20261201_AltaPersonaModalidad_Anterior.sql`; ejecutarla restaura
la lógica anterior, incluidos sus fallos, sin transformar datos.

No se borraron datos existentes ni se realizaron limpiezas o reseeds. Los rollbacks
revierten filas; SQL Server puede consumir valores IDENTITY durante las pruebas.

## Revalidación del 7 de diciembre de 2026

Se repitieron ambos scripts con `sqlcmd -N -C -b -f 65001` en la misma base de
desarrollo. Pasaron las tres modalidades, los 20 casos de validación y las dos
comprobaciones sin transacción exterior; los datos temporales se revirtieron.
También pasaron nuevamente las 38 pruebas de alta y arquitectura.

Una consulta de lectura confirmó que siguen guardadas las altas del happy path:
`HP261202U01` (persona 1081, usuario 38, fuera de nómina), `HP261202UN01`
(persona 1082, usuario 39, en nómina) y `HP261202N01` (persona 1080, sin cuenta,
en nómina). Pertenecen a empresa 1 y continúan activas. No se duplicaron las altas
ni se asignaron roles o sucursales. El manual existente identifica que la captura
del formulario Solo nómina fue reconstruida después del alta y cancelada.

Evidencia actual en `doc/ManualAltaPersonaHappyPath/revalidacion_20261207_*.txt`,
`revalidacion_20261207_dotnet.log` y `persistencia_revalidada_20261207.txt`.

Se actualizaron las tres figuras del manual con capturas tomadas antes de pulsar
Crear. Usan claves de vista previa `DOC26U001`, `DOC26UN01` y `DOC26N001`; el
formulario se canceló en cada caso. Una consulta posterior confirma que esas
claves temporales no se guardaron y las tres claves `HP261202*` originales siguen
siendo los únicos registros de esa evidencia.
