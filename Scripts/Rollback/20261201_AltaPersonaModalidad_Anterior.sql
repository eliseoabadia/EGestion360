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

