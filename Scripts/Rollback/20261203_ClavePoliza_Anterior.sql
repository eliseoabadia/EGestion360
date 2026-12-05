SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
ALTER PROCEDURE [CONTA].[SP_CREATE_ClavePoliza]
    @FK_IdAnio__SIS INT,
    @FK_IdMesConta__SIS INT,
    @FK_IdTipoPolizaConta__SIS INT,
    @CT_ModifiedBy INT,
    @ClavePoliza NVARCHAR(10) OUTPUT,
    @Error NVARCHAR(MAX) OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;

        -- Auto-registro: si no existe el consecutivo, lo crea
        IF NOT EXISTS (
            SELECT 1 FROM CONTA.ConsecutivoPoliza
            WHERE FK_IdAnio__SIS = @FK_IdAnio__SIS
              AND FK_IdMes__SIS = @FK_IdMesConta__SIS
              AND FK_IdTipoPoliza__SIS = @FK_IdTipoPolizaConta__SIS
        )
        BEGIN
            INSERT INTO CONTA.ConsecutivoPoliza (
                FK_IdAnio__SIS, FK_IdMes__SIS, FK_IdTipoPoliza__SIS,
                UltimoValor, Activo, FechaCreacion, UsuarioCreacion
            ) VALUES (
                @FK_IdAnio__SIS, @FK_IdMesConta__SIS, @FK_IdTipoPolizaConta__SIS,
                0, 1, GETDATE(), @CT_ModifiedBy
            );
        END

        SELECT @ClavePoliza = CONVERT(NVARCHAR, (CC.FK_IdMes__SIS + CC.UltimoValor + 1))
        FROM CONTA.ConsecutivoPoliza CC WITH (UPDLOCK, ROWLOCK)
        WHERE CC.FK_IdAnio__SIS = @FK_IdAnio__SIS
          AND CC.FK_IdMes__SIS = @FK_IdMesConta__SIS
          AND CC.FK_IdTipoPoliza__SIS = @FK_IdTipoPolizaConta__SIS;

        IF @ClavePoliza IS NULL
        BEGIN
            SET @Error = 'No se pudo generar la clave de p?liza';
            GOTO ERR_HANDLER;
        END

        UPDATE CP
        SET CP.UltimoValor = CP.UltimoValor + 1,
            CP.FechaModificacion = GETDATE(),
            CP.UsuarioModificacion = @CT_ModifiedBy
        FROM CONTA.ConsecutivoPoliza CP
        WHERE CP.FK_IdAnio__SIS = @FK_IdAnio__SIS
          AND CP.FK_IdMes__SIS = @FK_IdMesConta__SIS
          AND CP.FK_IdTipoPoliza__SIS = @FK_IdTipoPolizaConta__SIS;

        IF @@ERROR <> 0
        BEGIN
            SET @Error = CAST(@@ERROR AS NVARCHAR);
            GOTO ERR_HANDLER;
        END

        IF @@TRANCOUNT > 0 AND XACT_STATE() = 1
            COMMIT TRAN;
        RETURN 0;

        ERR_HANDLER:
        IF @@TRANCOUNT > 0
        BEGIN
            IF XACT_STATE() = 1
                ROLLBACK;
        END
        RETURN 1;

    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
        BEGIN
            IF XACT_STATE() = 1
                ROLLBACK;
        END
        SET @Error = CONCAT('Error: ', ERROR_MESSAGE(), ' LÝnea: ', ERROR_LINE());
        RETURN 1;
    END CATCH
END
GO
