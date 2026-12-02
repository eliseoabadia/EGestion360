-- Ejecutar después de la migración en una base de pruebas.
SET XACT_ABORT ON;
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @actor int, @empresa int;
    SELECT TOP (1) @actor=PKIdUsuario,@empresa=FKIdEmpresa_SIS
    FROM SIS.Usuario WHERE Activo=1 AND FKIdEmpresa_SIS IS NOT NULL ORDER BY PKIdUsuario;
    IF @actor IS NULL THROW 51410, 'La prueba requiere una cuenta con empresa.', 1;
    DECLARE @base varchar(12)=LEFT(REPLACE(CONVERT(varchar(36),NEWID()),'-',''),12);
    DECLARE @u varchar(15)=@base+'U', @un varchar(15)=@base+'UN', @n varchar(15)=@base+'N';
    DECLARE @correo1 varchar(60)=@u+'@example.invalid', @correo2 varchar(60)=@un+'@example.invalid';
    EXEC NOM.AltaPersonaModalidad 'Usuario',@u,'Prueba','Alta','','19900101','20260101',@correo1,'prueba',@empresa,@actor;
    EXEC NOM.AltaPersonaModalidad 'UsuarioNomina',@un,'Prueba','Alta','','19900101','20260101',@correo2,'prueba',@empresa,@actor;
    EXEC NOM.AltaPersonaModalidad 'Nomina',@n,'Prueba','Alta','','19900101','20260101',NULL,NULL,@empresa,@actor;

    IF EXISTS (
        SELECT clave, cuenta, empleado FROM (VALUES (@u,1,0),(@un,1,1),(@n,0,1)) esperado(clave,cuenta,empleado)
        EXCEPT
        SELECT p.Clave,SUM(CASE WHEN a.Id IS NULL THEN 0 ELSE 1 END),SUM(CASE WHEN e.Id IS NULL THEN 0 ELSE 1 END) FROM NOM.Persona p
        LEFT JOIN SIS.Usuario u ON u.FKIdPersona_NOM=p.PKIdPersona
        LEFT JOIN dbo.AspNetUsers a ON a.PkIdUsuario=u.PkIdUsuario AND a.Id=u.AspNetUserId
        LEFT JOIN NOM.Vw_RhEmpleado e ON e.Id=p.PKIdPersona
        WHERE p.Clave IN (@u,@un,@n) GROUP BY p.Clave
    ) THROW 51411, 'La cuenta o el catálogo de empleados difieren de la modalidad.', 1;
    IF EXISTS (SELECT 1 FROM SIS.Usuario u JOIN NOM.Persona p ON p.PKIdPersona=u.FKIdPersona_NOM WHERE p.Clave=@n)
        THROW 51412, 'Solo nómina creó un usuario.', 1;
    ROLLBACK;
    PRINT 'Tres modalidades verificadas.';
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    THROW;
END CATCH;
