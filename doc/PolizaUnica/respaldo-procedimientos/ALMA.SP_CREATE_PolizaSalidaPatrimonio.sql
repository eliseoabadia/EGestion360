CREATE   PROCEDURE ALMA.SP_CREATE_PolizaSalidaPatrimonio
    @PKIdBaja INT,
    @Error NVARCHAR(MAX) = NULL OUTPUT,
    @PKIdPoliza INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE
        @FechaPoliza DATETIME,
        @Anio INT,
        @FKIdAnio_SIS INT,
        @FKIdMes_SIS INT,
        @FKIdTipoPoliza_SIS INT = 1,
        @NombrePoliza NVARCHAR(1000),
        @ClavePoliza NVARCHAR(10),
        @ErrorClave NVARCHAR(MAX),
        @ErrorBalance NVARCHAR(MAX),
        @IdUser INT,
        @Folio NVARCHAR(30),
        @BienClave NVARCHAR(50),
        @BienDescripcion NVARCHAR(1000),
        @Importe DECIMAL(20,4),
        @CuentaCargo INT,
        @CuentaAbono INT,
        @DescripcionDetalle NVARCHAR(600),
        @StartedTran BIT = 0;

    BEGIN TRY
        SET @Error = NULL;
        SET @PKIdPoliza = NULL;

        SELECT
            @FechaPoliza = CONVERT(DATETIME, COALESCE(b.FechaBaja, b.FechaSolicitud, CONVERT(date, GETDATE()))),
            @PKIdPoliza = b.FKIdPoliza_CONTA,
            @IdUser = COALESCE(b.UsuarioModificacion, b.UsuarioCreacion, 1),
            @Folio = b.Folio,
            @BienClave = bn.Clave,
            @BienDescripcion = bn.Descripcion,
            @Importe = COALESCE(bn.ValorActual, bn.Costo, 0)
        FROM ALMA.Bajas b
        INNER JOIN ALMA.Bien bn ON b.FKIdBien_ALMA = bn.PKIdBien
        WHERE b.PKIdBaja = @PKIdBaja
          AND b.Activo = 1;

        IF @FechaPoliza IS NULL
            THROW 54100, N'La baja no existe o esta inactiva.', 1;

        IF ISNULL(@PKIdPoliza, 0) > 0
            RETURN 0;

        IF ISNULL(@Importe, 0) <= 0
            THROW 54101, N'El bien no tiene ValorActual/Costo para generar la poliza de baja.', 1;

        IF OBJECT_ID(N'CONTA.CuentaEspecial', N'U') IS NULL
            THROW 54102, N'No existe CONTA.CuentaEspecial para configurar las cuentas de salida patrimonial.', 1;

        IF COL_LENGTH(N'CONTA.CuentaEspecial', N'FKIdCuentaContable_CONTA') IS NULL
            THROW 54103, N'CONTA.CuentaEspecial debe usar FKIdCuentaContable_CONTA, Activo y campos de control nuevos.', 1;

        SELECT @CuentaCargo = FKIdCuentaContable_CONTA
        FROM CONTA.CuentaEspecial
        WHERE Clave = N'SALIDA_PATRIMONIO_CUENTA_CARGO'
          AND Activo = 1;

        SELECT @CuentaAbono = FKIdCuentaContable_CONTA
        FROM CONTA.CuentaEspecial
        WHERE Clave = N'SALIDA_PATRIMONIO_CUENTA_ABONO'
          AND Activo = 1;

        IF @CuentaCargo IS NULL OR @CuentaAbono IS NULL
            THROW 54104, N'No se han configurado las cuentas de cargo y abono para salida patrimonial.', 1;

        SET @Anio = YEAR(@FechaPoliza);
        SET @FKIdMes_SIS = MONTH(@FechaPoliza);

        SELECT @FKIdAnio_SIS = PKIdAnio
        FROM SIS.Anio
        WHERE Clave = @Anio
          AND Activo = 1;

        IF @FKIdAnio_SIS IS NULL
            THROW 54105, N'No existe el anio contable activo para la fecha de baja.', 1;

        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRAN;
            SET @StartedTran = 1;
        END

        EXEC CONTA.SP_CREATE_ClavePoliza
            @FK_IdAnio__SIS = @FKIdAnio_SIS,
            @FK_IdMesConta__SIS = @FKIdMes_SIS,
            @FK_IdTipoPolizaConta__SIS = @FKIdTipoPoliza_SIS,
            @CT_ModifiedBy = @IdUser,
            @ClavePoliza = @ClavePoliza OUTPUT,
            @Error = @ErrorClave OUTPUT;

        IF ISNULL(@ClavePoliza, N'') = N''
            THROW 54106, N'No se pudo generar la clave de poliza para la baja patrimonial.', 1;

        SET @NombrePoliza = CONCAT(N'Baja de bien solicitud: ', @Anio, N' / ', @Folio);

        INSERT INTO CONTA.Poliza (
            FKIdAnio_SIS, FKIdMes_SIS, FKIdTipoPoliza_SIS, ClavePoliza,
            NombrePoliza, FechaPoliza, EstaBalanceado, PermitirModificar,
            FKIdAccionAutorizar_SIS, Autorizado, FechaSolicitud, FechaAutorizacion,
            Activo, FechaCreacion, UsuarioCreacion
        )
        VALUES (
            @FKIdAnio_SIS, @FKIdMes_SIS, @FKIdTipoPoliza_SIS, @ClavePoliza,
            @NombrePoliza, @FechaPoliza, 0, 1,
            NULL, 0, SYSDATETIME(), NULL,
            1, SYSDATETIME(), @IdUser
        );

        SET @PKIdPoliza = CONVERT(INT, SCOPE_IDENTITY());
        SET @DescripcionDetalle = LEFT(CONCAT(N'Baja del bien: ', ISNULL(@BienClave, N''), N' ', ISNULL(@BienDescripcion, N'')), 600);

        INSERT INTO CONTA.PolizaDetalle (
            FKIdCuentaContable_CONTA, FKIdPoliza_CONTA, Descripcion,
            ImporteDebe, ImporteHaber, FKIdReferencia, FKIdTipoDetallePoliza_SIS,
            Activo, FechaCreacion, UsuarioCreacion
        )
        VALUES
            (@CuentaCargo, @PKIdPoliza, @DescripcionDetalle, @Importe, 0, @PKIdBaja, 1, 1, SYSDATETIME(), @IdUser),
            (@CuentaAbono, @PKIdPoliza, @DescripcionDetalle, 0, @Importe, @PKIdBaja, 1, 1, SYSDATETIME(), @IdUser);

        EXEC CONTA.SP_UPDATE_PolizaBalanceada
            @PKIdPoliza = @PKIdPoliza,
            @IdUser = @IdUser,
            @Error = @ErrorBalance OUTPUT;

        IF NULLIF(LTRIM(RTRIM(ISNULL(@ErrorBalance, N''))), N'') IS NOT NULL
            THROW 54107, N'Error al balancear la poliza de baja patrimonial.', 1;

        UPDATE ALMA.Bajas
        SET FKIdPoliza_CONTA = @PKIdPoliza,
            FechaModificacion = SYSDATETIME(),
            UsuarioModificacion = @IdUser
        WHERE PKIdBaja = @PKIdBaja;

        IF @StartedTran = 1 AND XACT_STATE() = 1
            COMMIT;

        RETURN 0;
    END TRY
    BEGIN CATCH
        IF @StartedTran = 1 AND @@TRANCOUNT > 0
            ROLLBACK;

        SET @Error = CONCAT(N'Error al generar poliza de baja patrimonial: ', ERROR_MESSAGE(), N' Linea: ', ERROR_LINE());
        SET @PKIdPoliza = NULL;
        RETURN 1;
    END CATCH
END;
