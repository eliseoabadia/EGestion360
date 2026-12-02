-- Corrección reversible de lógica; no modifica tablas ni datos existentes.
-- Requiere la migración 20261130_AltaPersonaModalidad.sql.
CREATE OR ALTER PROCEDURE NOM.AltaPersonaModalidad
    @Modalidad nvarchar(max), @Clave nvarchar(max), @Nombre nvarchar(max),
    @Paterno nvarchar(max), @Materno nvarchar(max), @Nacimiento date, @Inicio date,
    @Correo nvarchar(max), @Credencial nvarchar(max), @Empresa int, @Actor int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @transaccionesIniciales int=@@TRANCOUNT, @savepoint bit=0;
    BEGIN TRY
        SELECT @Clave=LTRIM(RTRIM(@Clave)), @Nombre=LTRIM(RTRIM(@Nombre)),
            @Paterno=LTRIM(RTRIM(@Paterno)), @Materno=COALESCE(LTRIM(RTRIM(@Materno)),N''),
            @Correo=NULLIF(LTRIM(RTRIM(@Correo)),N'');
        IF @Modalidad IS NULL OR @Modalidad NOT IN (N'Usuario',N'UsuarioNomina',N'Nomina')
            THROW 51403, N'Selecciona una modalidad válida.', 1;
        IF NULLIF(@Clave,N'') IS NULL OR NULLIF(@Nombre,N'') IS NULL OR NULLIF(@Paterno,N'') IS NULL
            OR DATALENGTH(@Clave)>30 OR DATALENGTH(@Nombre)>100 OR DATALENGTH(@Paterno)>100
            OR DATALENGTH(@Materno)>100 OR DATALENGTH(@Correo)>500
            THROW 51407, N'Captura clave (máximo 15), nombre y primer apellido (máximo 50); revisa las longitudes del segundo apellido y correo.', 1;
        IF @Nacimiento IS NULL OR @Inicio IS NULL OR @Nacimiento<'17530101'
            OR @Nacimiento>CONVERT(date,GETDATE()) OR @Inicio<@Nacimiento
            THROW 51408, N'Revisa las fechas de nacimiento e inicio.', 1;
        IF @Modalidad<>N'Nomina' AND (@Correo IS NULL OR NULLIF(LTRIM(RTRIM(@Credencial)),N'') IS NULL)
            THROW 51405, N'La cuenta requiere correo y contraseña.', 1;

        IF @transaccionesIniciales=0 BEGIN TRANSACTION;
        ELSE
        BEGIN
            SAVE TRANSACTION AltaPersonaModalidad;
            SET @savepoint=1;
        END;
        IF @Empresa IS NULL OR @Actor IS NULL
            OR NOT EXISTS (SELECT 1 FROM SIS.Empresa WITH (HOLDLOCK) WHERE PKIdEmpresa=@Empresa AND Activo=1)
            OR NOT EXISTS (SELECT 1 FROM SIS.Usuario WITH (HOLDLOCK) WHERE PkIdUsuario=@Actor AND Activo=1)
            THROW 51409, N'Se requieren una empresa y un usuario de creación activos.', 1;
        IF EXISTS (SELECT 1 FROM NOM.Persona WITH (UPDLOCK,HOLDLOCK) WHERE Clave=@Clave)
            THROW 51404, N'La clave ya pertenece a una persona.', 1;
        IF @Modalidad<>N'Nomina' AND (
            EXISTS (SELECT 1 FROM SIS.Usuario WITH (UPDLOCK,HOLDLOCK) WHERE PayrollID=@Clave)
            OR EXISTS (SELECT 1 FROM dbo.AspNetUsers WITH (UPDLOCK,HOLDLOCK) WHERE Email=@Correo))
            THROW 51406, N'La clave de acceso o el correo ya están registrados.', 1;

        INSERT NOM.Persona (Clave,Nombre,Paterno,Materno,FechaNacimiento,Fecha_de_Inicio,
            RFC,Curp,CORREO_ELECTRONICO,FKIdEmpresa_SIS,Activo,UsuarioCreacion,FechaCreacion,ParticipaNomina)
        VALUES (@Clave,@Nombre,@Paterno,@Materno,@Nacimiento,@Inicio,N'',N'',@Correo,@Empresa,1,@Actor,
            SYSDATETIME(),CASE WHEN @Modalidad=N'Usuario' THEN 0 ELSE 1 END);
        DECLARE @persona int=CONVERT(int,SCOPE_IDENTITY());
        IF @Modalidad<>N'Nomina'
        BEGIN
            DECLARE @identity nvarchar(128)=CONVERT(nvarchar(128),NEWID());
            INSERT SIS.Usuario (FKIdEmpresa_SIS,FKIdPersona_NOM,AspNetUserId,PayrollID,EsAdministrador,Activo,FechaCreacion,UsuarioCreacion)
            VALUES (@Empresa,@persona,@identity,@Clave,0,1,SYSDATETIME(),@Actor);
            DECLARE @usuario int=CONVERT(int,SCOPE_IDENTITY());
            INSERT dbo.AspNetUsers (Id,Email,EmailConfirmed,PasswordHash,SecurityStamp,PhoneNumberConfirmed,
                TwoFactorEnabled,LockoutEnabled,AccessFailedCount,PkIdUsuario)
            VALUES (@identity,@Correo,0,@Credencial,CONVERT(nvarchar(128),NEWID()),0,0,1,0,@usuario);
        END;
        IF @transaccionesIniciales=0 COMMIT;
    END TRY
    BEGIN CATCH
        IF @transaccionesIniciales=0 AND XACT_STATE()<>0 ROLLBACK;
        ELSE IF @savepoint=1 AND XACT_STATE()=1 ROLLBACK TRANSACTION AltaPersonaModalidad;
        -- Una transacción exterior no confirmable debe ser revertida por su propietario.
        THROW;
    END CATCH;
END;
