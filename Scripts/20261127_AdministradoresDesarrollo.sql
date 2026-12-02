-- Ejecutar mediante Tools/Configuration/New-DevelopmentAdministrators.ps1.
-- Parametros externos: @PasswordHash y @Apply. Sin contrasenas en el repositorio.
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET LOCK_TIMEOUT 5000;
IF DB_NAME()<>N'GestionEmpresarial' OR CONVERT(nvarchar(128),SERVERPROPERTY('ServerName'))<>N'DESKTOP-B2UQJB2'
 THROW 51300,'Solo se permite la base local de desarrollo autorizada.',1;
BEGIN TRY
 BEGIN TRANSACTION;
 DECLARE @lock int;
 EXEC @lock=sys.sp_getapplock @Resource=N'EGestion360.DevelopmentAdministrators',@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=5000;
 IF @lock<0 THROW 51301,'No se pudo bloquear el aprovisionamiento.',1;
 DECLARE @actor int=(SELECT PkIdUsuario FROM SIS.Usuario WHERE PayrollID=N'ADMIN001' AND Activo=1);
 IF @actor IS NULL THROW 51302,'No existe el administrador de auditoria.',1;
 IF (SELECT COUNT(*) FROM NOM.Persona WHERE PKIdPersona IN(2,3) AND EsPersonaSistema=0 AND FKIdEmpresa_SIS IS NOT NULL)<>2
 THROW 51303,'Las personas confirmadas no estan disponibles.',1;

 DECLARE @roles TABLE(Id nvarchar(128) PRIMARY KEY);
 INSERT @roles SELECT Id FROM dbo.AspNetRoles WHERE Name IN
 (N'CONFIGURATION',N'ADQUISICIONES_GERENTE',N'ALMACEN_GERENTE',N'CONTABILIDAD_GERENTE',N'NOMINA_GERENTE',N'PATRIMONIO_GERENTE',N'PBR_GERENTE',N'PRESUPUESTO_GERENTE',N'TESORERIA_GERENTE');
 IF (SELECT COUNT(*) FROM @roles)<>9 THROW 51304,'Faltan roles administrativos esperados. No se concedera SuperAdmin.',1;

 DECLARE @accounts TABLE(Login nvarchar(20) PRIMARY KEY,PersonaId int NULL,EmpresaId int NOT NULL,SucursalId int NULL,Email nvarchar(256) NOT NULL);
 INSERT @accounts SELECT N'ADMIN002',PKIdPersona,FKIdEmpresa_SIS,NULL,N'rubenortega67@gmail.com' FROM NOM.Persona WHERE PKIdPersona=2;
 INSERT @accounts SELECT N'ADMIN003',PKIdPersona,FKIdEmpresa_SIS,NULL,N'alexakgar2015@gmail.com' FROM NOM.Persona WHERE PKIdPersona=3;
 INSERT @accounts SELECT CONCAT(N'usr_admin_suc',PKIdSucursal),NULL,FKIdEmpresa_SIS,PKIdSucursal,N'eliseo.abadia@gmail.com'
 FROM SIS.Sucursal WHERE Activo=1 AND EsActiva=1;
 IF NOT EXISTS(SELECT 1 FROM @accounts WHERE SucursalId IS NOT NULL) THROW 51305,'No hay sucursales activas.',1;

 DECLARE @login nvarchar(20),@persona int,@empresa int,@sucursal int,@email nvarchar(256),@userId int,@identity nvarchar(128),@clave nvarchar(30);
 DECLARE accounts CURSOR LOCAL FAST_FORWARD FOR SELECT Login,PersonaId,EmpresaId,SucursalId,Email FROM @accounts ORDER BY Login;
 OPEN accounts;
 FETCH NEXT FROM accounts INTO @login,@persona,@empresa,@sucursal,@email;
 WHILE @@FETCH_STATUS=0
 BEGIN
  SET @userId=NULL;SET @identity=NULL;
  IF @sucursal IS NOT NULL
  BEGIN
   SET @clave=CONCAT(N'SYS-SUC-',@sucursal);
   SELECT @persona=PKIdPersona FROM NOM.Persona WITH(UPDLOCK,HOLDLOCK) WHERE Clave=@clave AND EsPersonaSistema=1;
   IF @persona IS NULL
   BEGIN
    IF EXISTS(SELECT 1 FROM NOM.Persona WHERE Clave=@clave) THROW 51306,'Clave de persona tecnica ocupada.',1;
    INSERT NOM.Persona(Clave,Iniciales,Nombre,Paterno,Materno,FechaNacimiento,RFC,Curp,CORREO_ELECTRONICO,Fecha_de_Inicio,Activo,UsuarioCreacion,FechaCreacion,EsPersonaSistema)
    VALUES(@clave,N'AS',N'Administrador',CONCAT(N'Sucursal ',@sucursal),N'',CONVERT(datetime,'19000101',112),N'',N'',@email,CONVERT(datetime,'19000101',112),0,@actor,SYSDATETIME(),1);
    SET @persona=CONVERT(int,SCOPE_IDENTITY());
   END;
  END;
  SELECT @userId=PkIdUsuario,@identity=AspNetUserId FROM SIS.Usuario WITH(UPDLOCK,HOLDLOCK) WHERE PayrollID=@login;
  IF @userId IS NULL
  BEGIN
   SET @identity=CONVERT(nvarchar(128),NEWID());
   INSERT SIS.Usuario(FKIdEmpresa_SIS,FKIdPersona_NOM,AspNetUserId,PayrollID,EsAdministrador,Activo,FechaCreacion,UsuarioCreacion)
   VALUES(@empresa,@persona,@identity,@login,1,1,SYSDATETIME(),@actor);
   SET @userId=CONVERT(int,SCOPE_IDENTITY());
   INSERT dbo.AspNetUsers(Id,Email,EmailConfirmed,PasswordHash,SecurityStamp,PhoneNumberConfirmed,TwoFactorEnabled,LockoutEnabled,AccessFailedCount,PkIdUsuario)
   VALUES(@identity,@email,0,@PasswordHash,CONVERT(nvarchar(128),NEWID()),0,0,1,0,@userId);
   INSERT dbo.AspNetUserRoles(UserId,RoleId) SELECT @identity,Id FROM @roles;
   INSERT SIS.UsuarioSucursal(FKIdUsuario_SIS,FKIdSucursal_SIS,PuedeAcceder,PuedeConfigurar,PuedeOperar,PuedeReportes,EsGerente,EsSupervisor,Activo,UsuarioCreacion)
   SELECT @userId,PKIdSucursal,1,1,1,1,1,0,1,@actor FROM SIS.Sucursal
   WHERE Activo=1 AND EsActiva=1 AND FKIdEmpresa_SIS=@empresa AND (@sucursal IS NULL OR PKIdSucursal=@sucursal);
  END
  ELSE
  BEGIN
   -- Repetir no cambia claves, relaciones o permisos de una cuenta existente.
   IF NOT EXISTS(SELECT 1 FROM SIS.Usuario u JOIN dbo.AspNetUsers a ON a.Id=u.AspNetUserId AND a.PkIdUsuario=u.PkIdUsuario
     WHERE u.PkIdUsuario=@userId AND u.FKIdPersona_NOM=@persona AND u.FKIdEmpresa_SIS=@empresa AND u.Activo=1 AND a.Email=@email)
    THROW 51307,'Un login existente tiene una identidad diferente. No se modifico.',1;
   IF EXISTS(SELECT 1 FROM dbo.AspNetUserRoles ur JOIN dbo.AspNetRoles r ON r.Id=ur.RoleId WHERE ur.UserId=@identity AND r.Name=N'SuperAdmin')
    THROW 51308,'Una cuenta solicitada ya tiene SuperAdmin. Revisar manualmente.',1;
   IF EXISTS(SELECT Id FROM @roles EXCEPT SELECT RoleId FROM dbo.AspNetUserRoles WHERE UserId=@identity)
    THROW 51310,'Una cuenta existente no conserva los roles administrativos previstos.',1;
  END;
  IF @sucursal IS NOT NULL AND EXISTS(SELECT 1 FROM SIS.UsuarioSucursal WHERE FKIdUsuario_SIS=@userId AND Activo=1 AND FKIdSucursal_SIS<>@sucursal)
   THROW 51309,'La cuenta tecnica tiene asignaciones a otras sucursales.',1;
  IF @sucursal IS NOT NULL AND NOT EXISTS(SELECT 1 FROM SIS.UsuarioSucursal WHERE FKIdUsuario_SIS=@userId AND FKIdSucursal_SIS=@sucursal AND Activo=1 AND PuedeAcceder=1 AND PuedeConfigurar=1 AND PuedeOperar=1 AND PuedeReportes=1)
   THROW 51311,'Falta la asignacion administrativa a la sucursal.',1;
  IF @sucursal IS NOT NULL AND EXISTS(SELECT 1 FROM NOM.Vw_Persona WHERE PKIdPersona=@persona)
   THROW 51312,'La persona tecnica aparecio en el catalogo operativo.',1;
  FETCH NEXT FROM accounts INTO @login,@persona,@empresa,@sucursal,@email;
 END;
 CLOSE accounts;DEALLOCATE accounts;
 SELECT u.PayrollID Login,u.PkIdUsuario UsuarioId,u.FKIdPersona_NOM PersonaId,u.FKIdEmpresa_SIS EmpresaId,a.Email,
  (SELECT COUNT(*) FROM dbo.AspNetUserRoles ur WHERE ur.UserId=a.Id) Roles,
  (SELECT COUNT(*) FROM SIS.UsuarioSucursal s WHERE s.FKIdUsuario_SIS=u.PkIdUsuario AND s.Activo=1) Sucursales
 FROM @accounts requested JOIN SIS.Usuario u ON u.PayrollID=requested.Login JOIN dbo.AspNetUsers a ON a.Id=u.AspNetUserId ORDER BY u.PayrollID;
 IF @Apply=1 COMMIT TRANSACTION; ELSE ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
