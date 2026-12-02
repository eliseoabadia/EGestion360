-- Cada caso usa una transacción exterior y revierte sus datos incluso si falla.
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @actor int, @empresa int;
SELECT TOP (1) @actor=u.PkIdUsuario, @empresa=u.FKIdEmpresa_SIS
FROM SIS.Usuario u JOIN SIS.Empresa e ON e.PKIdEmpresa=u.FKIdEmpresa_SIS
WHERE u.Activo=1 AND e.Activo=1 ORDER BY u.PkIdUsuario;
IF @actor IS NULL THROW 51410, 'Se requiere un actor activo con empresa activa.', 1;

DECLARE @casos table (Id int IDENTITY, Caso nvarchar(80), Modalidad nvarchar(20),
    Nombre nvarchar(max), Nacimiento date, Inicio date, Correo nvarchar(250),
    Credencial nvarchar(max), Empresa int, Actor int, Esperado int);
INSERT @casos VALUES
 (N'Usuario',N'Usuario',N'Prueba','19900101','20260101',N'unico',N'credencial-prueba',@empresa,@actor,0),
 (N'UsuarioNomina',N'UsuarioNomina',N'Prueba','19900101','20260101',N'unico',N'credencial-prueba',@empresa,@actor,0),
 (N'Nomina',N'Nomina',N'Prueba','19900101','20260101',NULL,NULL,@empresa,@actor,0),
 (N'Modalidad inválida',N'Otra',N'Prueba','19900101','20260101',NULL,NULL,@empresa,@actor,51403),
 (N'Nombre vacío',N'Nomina',N'   ','19900101','20260101',NULL,NULL,@empresa,@actor,51407),
 (N'Fecha fuera de datetime',N'Nomina',N'Prueba','00010101','20260101',NULL,NULL,@empresa,@actor,51408),
 (N'Inicio anterior a nacimiento',N'Nomina',N'Prueba','19900101','19890101',NULL,NULL,@empresa,@actor,51408),
 (N'Nacimiento nulo',N'Nomina',N'Prueba',NULL,'20260101',NULL,NULL,@empresa,@actor,51408),
 (N'Empresa inexistente',N'Nomina',N'Prueba','19900101','20260101',NULL,NULL,-1,@actor,51409),
 (N'Actor inexistente',N'Nomina',N'Prueba','19900101','20260101',NULL,NULL,@empresa,-1,51409),
 (N'Credencial vacía',N'Usuario',N'Prueba','19900101','20260101',N'unico',N'   ',@empresa,@actor,51405),
 (N'Correo vacío',N'Usuario',N'Prueba','19900101','20260101',N'   ',N'credencial-prueba',@empresa,@actor,51405),
 (N'Clave duplicada',N'Nomina',N'Prueba','19900101','20260101',NULL,NULL,@empresa,@actor,51404),
 (N'Correo duplicado',N'Usuario',N'Prueba','19900101','20260101',N'unico',N'credencial-prueba',@empresa,@actor,51406),
 (N'Nombre excedido',N'Nomina',REPLICATE(N'X',51),'19900101','20260101',NULL,NULL,@empresa,@actor,51407),
 (N'Nombre límite válido',N'Nomina',REPLICATE(N'X',50),'19900101','20260101',NULL,NULL,@empresa,@actor,0),
 (N'Clave excedida',N'Nomina',N'Prueba','19900101','20260101',NULL,NULL,@empresa,@actor,51407),
 (N'Clave vacía',N'Nomina',N'Prueba','19900101','20260101',NULL,NULL,@empresa,@actor,51407),
 (N'Inicio nulo',N'Nomina',N'Prueba','19900101',NULL,NULL,NULL,@empresa,@actor,51408),
 (N'Nacimiento futuro',N'Nomina',N'Prueba',DATEADD(day,1,CONVERT(date,GETDATE())),'99991231',NULL,NULL,@empresa,@actor,51408);

DECLARE @resultados table (Caso nvarchar(80), Esperado int, Recibido int, Correcto bit,
    Personas int, Usuarios int, Cuentas int, Empleados int, Mensaje nvarchar(2048));
DECLARE @i int=1, @caso nvarchar(80), @modalidad nvarchar(20), @nombre nvarchar(max),
 @nacimiento date, @inicio date, @correo nvarchar(250), @credencial nvarchar(max),
 @empresaCaso int, @actorCaso int, @esperado int, @error int, @mensaje nvarchar(2048),
 @clave nvarchar(max), @otraClave nvarchar(15), @p int, @u int, @a int, @e int, @ok bit;
WHILE @i <= (SELECT COUNT(*) FROM @casos)
BEGIN
 SELECT @caso=Caso,@modalidad=Modalidad,@nombre=Nombre,@nacimiento=Nacimiento,@inicio=Inicio,
  @correo=Correo,@credencial=Credencial,@empresaCaso=Empresa,@actorCaso=Actor,@esperado=Esperado
 FROM @casos WHERE Id=@i;
 SELECT @clave=N'VT'+LEFT(REPLACE(CONVERT(nvarchar(36),NEWID()),'-',''),13),
  @otraClave=N'VT'+LEFT(REPLACE(CONVERT(nvarchar(36),NEWID()),'-',''),13),
  @error=0,@mensaje=N'OK',@p=0,@u=0,@a=0,@e=0;
 IF @caso=N'Clave excedida' SET @clave+=N'X';
 IF @caso=N'Clave vacía' SET @clave=N'   ';
 IF @correo=N'unico' SET @correo=@clave+N'@example.invalid';
 BEGIN TRY
  BEGIN TRANSACTION;
  IF @caso=N'Clave duplicada'
   EXEC NOM.AltaPersonaModalidad N'Nomina',@clave,N'Prueba',N'Alta',N'','19900101','20260101',NULL,NULL,@empresa,@actor;
  IF @caso=N'Correo duplicado'
   EXEC NOM.AltaPersonaModalidad N'Usuario',@otraClave,N'Prueba',N'Alta',N'','19900101','20260101',@correo,N'credencial-prueba',@empresa,@actor;
  EXEC NOM.AltaPersonaModalidad @modalidad,@clave,@nombre,N'Alta',N'',@nacimiento,@inicio,@correo,@credencial,@empresaCaso,@actorCaso;
  IF @@TRANCOUNT<>1 THROW 51415, 'El procedimiento alteró la transacción exterior.', 1;
  SELECT @p=COUNT(*) FROM NOM.Persona WHERE Clave=@clave;
  SELECT @u=COUNT(*) FROM SIS.Usuario u JOIN NOM.Persona p ON p.PKIdPersona=u.FKIdPersona_NOM WHERE p.Clave=@clave;
  SELECT @a=COUNT(*) FROM dbo.AspNetUsers a JOIN SIS.Usuario u ON u.PkIdUsuario=a.PkIdUsuario AND u.AspNetUserId=a.Id
   JOIN NOM.Persona p ON p.PKIdPersona=u.FKIdPersona_NOM WHERE p.Clave=@clave;
  SELECT @e=COUNT(*) FROM NOM.Vw_RhEmpleado WHERE Empleado=@clave;
  IF EXISTS (SELECT 1 FROM NOM.Persona WHERE Clave=@clave AND
      (FKIdEmpresa_SIS<>@empresa OR UsuarioCreacion<>@actor OR FechaCreacion IS NULL OR Activo<>1
       OR ParticipaNomina<>CASE WHEN @modalidad=N'Usuario' THEN 0 ELSE 1 END))
   THROW 51416, 'Empresa, auditoría o participación de nómina incorrectas.', 1;
  IF (SELECT COUNT(*) FROM NOM.Vw_OperacionNomina WHERE Operacion=N'empleados' AND Clave=@clave)<>@e
   OR (SELECT COUNT(*) FROM NOM.Vw_RhEntidadNomina WHERE Entidad=N'Persona' AND Clave=@clave)<>@e
   THROW 51417, 'Las vistas de nómina no coinciden con la modalidad.', 1;
 END TRY
 BEGIN CATCH
  SELECT @error=ERROR_NUMBER(),@mensaje=ERROR_MESSAGE();
 END CATCH;
 IF XACT_STATE()<>0 ROLLBACK;
 SET @ok=CASE WHEN @error=@esperado AND (@esperado<>0 OR
  (@p=1 AND @u=CASE WHEN @modalidad=N'Nomina' THEN 0 ELSE 1 END AND
   @a=CASE WHEN @modalidad=N'Nomina' THEN 0 ELSE 1 END AND
   @e=CASE WHEN @modalidad=N'Usuario' THEN 0 ELSE 1 END)) THEN 1 ELSE 0 END;
 IF EXISTS (SELECT 1 FROM NOM.Persona WHERE Clave IN (@clave,@otraClave))
  OR EXISTS (SELECT 1 FROM SIS.Usuario WHERE PayrollID IN (@clave,@otraClave))
  OR EXISTS (SELECT 1 FROM dbo.AspNetUsers WHERE Email=@correo) AND @correo LIKE N'%@example.invalid'
  THROW 51413, 'Quedaron datos de prueba después del rollback.', 1;
 INSERT @resultados VALUES (@caso,@esperado,@error,@ok,@p,@u,@a,@e,@mensaje);
 SET @i+=1;
END;
SELECT * FROM @resultados;
IF EXISTS (SELECT 1 FROM @resultados WHERE Correcto=0)
 THROW 51414, 'Falló la validación de modalidades o reglas de integridad.', 1;
-- Sin transacción exterior, un error tampoco debe dejar una transacción abierta.
DECLARE @errorSinTransaccion int=0, @transaccionesAlError int=0;
BEGIN TRY
 EXEC NOM.AltaPersonaModalidad N'Otra',N'NOINSERT',N'Prueba',N'Alta',N'','19900101','20260101',NULL,NULL,@empresa,@actor;
END TRY
BEGIN CATCH
 SELECT @errorSinTransaccion=ERROR_NUMBER(),@transaccionesAlError=@@TRANCOUNT;
 IF XACT_STATE()<>0 ROLLBACK;
END CATCH;
IF @errorSinTransaccion<>51403 OR @transaccionesAlError<>0
 THROW 51418, 'Un error dejó una transacción abierta.', 1;
BEGIN TRY
 EXEC NOM.AltaPersonaModalidad N'Nomina',N'NOINSERT',N'Prueba',N'Alta',N'','19900101','20260101',NULL,NULL,@empresa,-1;
END TRY
BEGIN CATCH
 SELECT @errorSinTransaccion=ERROR_NUMBER(),@transaccionesAlError=@@TRANCOUNT;
 IF XACT_STATE()<>0 ROLLBACK;
END CATCH;
IF @errorSinTransaccion<>51409 OR @transaccionesAlError<>0
 THROW 51418, 'Un error de contexto dejó una transacción abierta.', 1;
PRINT 'Todas las pruebas pasaron; todos los datos de prueba se revirtieron.';
