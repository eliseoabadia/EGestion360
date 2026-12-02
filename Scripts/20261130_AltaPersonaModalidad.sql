SET XACT_ABORT ON;
BEGIN TRANSACTION;
IF COL_LENGTH('NOM.Persona','ParticipaNomina') IS NULL
    ALTER TABLE NOM.Persona ADD ParticipaNomina bit NOT NULL
        CONSTRAINT DF_Persona_ParticipaNomina DEFAULT (1) WITH VALUES;

-- Aplicar el filtro al origen de personas de cada vista y conservar sus filtros vigentes.
DECLARE @vista sysname, @sql nvarchar(max), @inicio int;
DECLARE vistas CURSOR LOCAL FAST_FORWARD FOR SELECT nombre FROM (VALUES
    ('NOM.Vw_RhEmpleado'), ('NOM.Vw_OperacionNomina'), ('NOM.Vw_RhEntidadNomina')) v(nombre);
OPEN vistas;
FETCH NEXT FROM vistas INTO @vista;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = OBJECT_DEFINITION(OBJECT_ID(@vista));
    IF @sql IS NULL THROW 51400, 'Falta una vista de nómina.', 1;
    IF CHARINDEX('ParticipaNomina', @sql) = 0
    BEGIN
        IF CHARINDEX('[NOM].[Persona]', @sql) = 0 THROW 51401, 'Revisar el origen de la vista de nómina.', 1;
        SET @inicio = CHARINDEX('VIEW ', UPPER(@sql));
        IF @inicio = 0 THROW 51402, 'Definición de vista inesperada.', 1;
        SET @sql = 'ALTER ' + SUBSTRING(@sql,@inicio,LEN(@sql));
        -- Una migración anterior puede haber envuelto el origen en una tabla derivada.
        SET @sql = REPLACE(@sql,'FROM [NOM].[Persona] WHERE [EsPersonaSistema]=0',
            'FROM [NOM].[Persona] WHERE [EsPersonaSistema]=0 AND [ParticipaNomina]=1');
        IF CHARINDEX('ParticipaNomina', @sql) = 0
            SET @sql = REPLACE(@sql,'[NOM].[Persona]', '(SELECT * FROM [NOM].[Persona] WHERE ParticipaNomina=1)');
        EXEC sys.sp_executesql @sql;
    END;
    FETCH NEXT FROM vistas INTO @vista;
END;
CLOSE vistas;
DEALLOCATE vistas;
COMMIT;
GO
CREATE OR ALTER PROCEDURE NOM.AltaPersonaModalidad
    @Modalidad nvarchar(20), @Clave nvarchar(15), @Nombre nvarchar(50),
    @Paterno nvarchar(50), @Materno nvarchar(50), @Nacimiento date, @Inicio date,
    @Correo nvarchar(250), @Credencial nvarchar(max), @Empresa int, @Actor int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;
    IF @Modalidad NOT IN ('Usuario','UsuarioNomina','Nomina') OR @Modalidad IS NULL
        THROW 51403, 'Selecciona una modalidad válida.', 1;
    IF EXISTS (SELECT 1 FROM NOM.Persona WITH (UPDLOCK,HOLDLOCK) WHERE Clave=@Clave)
        THROW 51404, 'La clave ya pertenece a una persona.', 1;
    INSERT NOM.Persona (Clave,Nombre,Paterno,Materno,FechaNacimiento,Fecha_de_Inicio,
        RFC,Curp,CORREO_ELECTRONICO,FKIdEmpresa_SIS,Activo,UsuarioCreacion,FechaCreacion,ParticipaNomina)
    VALUES (@Clave,@Nombre,@Paterno,COALESCE(@Materno,''),@Nacimiento,@Inicio,'','',@Correo,@Empresa,1,@Actor,
        SYSDATETIME(),CASE WHEN @Modalidad='Usuario' THEN 0 ELSE 1 END);
    DECLARE @persona int=CONVERT(int,SCOPE_IDENTITY());
    IF @Modalidad <> 'Nomina'
    BEGIN
        IF NULLIF(@Credencial,'') IS NULL OR NULLIF(@Correo,'') IS NULL
            THROW 51405, 'La cuenta requiere correo y contraseña.', 1;
        IF EXISTS (SELECT 1 FROM SIS.Usuario WITH (UPDLOCK,HOLDLOCK) WHERE PayrollID=@Clave)
            OR EXISTS (SELECT 1 FROM dbo.AspNetUsers WITH (UPDLOCK,HOLDLOCK) WHERE Email=@Correo)
            THROW 51406, 'La clave de acceso o el correo ya están registrados.', 1;
        DECLARE @identity nvarchar(128)=CONVERT(nvarchar(128),NEWID());
        INSERT SIS.Usuario (FKIdEmpresa_SIS,FKIdPersona_NOM,AspNetUserId,PayrollID,EsAdministrador,Activo,FechaCreacion,UsuarioCreacion)
        VALUES (@Empresa,@persona,@identity,@Clave,0,1,SYSDATETIME(),@Actor);
        DECLARE @usuario int=CONVERT(int,SCOPE_IDENTITY());
        INSERT dbo.AspNetUsers (Id,Email,EmailConfirmed,PasswordHash,SecurityStamp,PhoneNumberConfirmed,
            TwoFactorEnabled,LockoutEnabled,AccessFailedCount,PkIdUsuario)
        VALUES (@identity,@Correo,0,@Credencial,CONVERT(nvarchar(128),NEWID()),0,0,1,0,@usuario);
    END;
    COMMIT;
END;
