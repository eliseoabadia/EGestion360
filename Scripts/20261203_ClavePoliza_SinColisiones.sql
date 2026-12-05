-- Mantiene el formato numérico existente y omite claves ya ocupadas en el año/tipo.
-- No renumera pólizas. Respaldo: Scripts/Rollback/20261203_ClavePoliza_Anterior.sql.
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE CONTA.SP_CREATE_ClavePoliza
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
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    DECLARE @lockResult int, @last bigint, @candidate bigint;
    DECLARE @resource nvarchar(255) = CONCAT(N'CONTA.ClavePoliza:',@FK_IdAnio__SIS,N':',@FK_IdTipoPolizaConta__SIS);
    SET @ClavePoliza = NULL;
    SET @Error = NULL;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        ELSE SAVE TRANSACTION ClavePolizaSave;

        -- El índice único es por año/tipo/clave, no por mes.
        EXEC @lockResult = sys.sp_getapplock @Resource=@resource,
            @LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=15000;
        IF @lockResult < 0 THROW 51000,'No fue posible reservar el consecutivo de póliza.',1;

        IF NOT EXISTS(SELECT 1 FROM CONTA.ConsecutivoPoliza WITH(UPDLOCK,HOLDLOCK)
            WHERE FK_IdAnio__SIS=@FK_IdAnio__SIS AND FK_IdMes__SIS=@FK_IdMesConta__SIS
              AND FK_IdTipoPoliza__SIS=@FK_IdTipoPolizaConta__SIS)
            INSERT CONTA.ConsecutivoPoliza(FK_IdAnio__SIS,FK_IdMes__SIS,FK_IdTipoPoliza__SIS,
                UltimoValor,Activo,FechaCreacion,UsuarioCreacion)
            VALUES(@FK_IdAnio__SIS,@FK_IdMesConta__SIS,@FK_IdTipoPolizaConta__SIS,0,1,GETDATE(),@CT_ModifiedBy);

        SELECT @last=MAX(CONVERT(bigint,UltimoValor))
        FROM CONTA.ConsecutivoPoliza WITH(UPDLOCK,HOLDLOCK)
        WHERE FK_IdAnio__SIS=@FK_IdAnio__SIS AND FK_IdMes__SIS=@FK_IdMesConta__SIS
          AND FK_IdTipoPoliza__SIS=@FK_IdTipoPolizaConta__SIS;
        SET @candidate=CONVERT(bigint,@FK_IdMesConta__SIS)+@last+1;
        WHILE EXISTS(SELECT 1 FROM CONTA.Poliza WITH(UPDLOCK,HOLDLOCK)
            WHERE FKIdAnio_SIS=@FK_IdAnio__SIS AND FKIdTipoPoliza_SIS=@FK_IdTipoPolizaConta__SIS
              AND ClavePoliza=CONVERT(nvarchar(20),@candidate))
            SET @candidate=@candidate+1;
        IF @candidate IS NULL OR @candidate<0 OR @candidate>2147483647
            THROW 51000,'El consecutivo de póliza excede el rango permitido.',1;

        UPDATE CONTA.ConsecutivoPoliza
        SET UltimoValor=@candidate-@FK_IdMesConta__SIS,FechaModificacion=GETDATE(),UsuarioModificacion=@CT_ModifiedBy
        WHERE FK_IdAnio__SIS=@FK_IdAnio__SIS AND FK_IdMes__SIS=@FK_IdMesConta__SIS
          AND FK_IdTipoPoliza__SIS=@FK_IdTipoPolizaConta__SIS;
        SET @ClavePoliza=CONVERT(nvarchar(10),@candidate);
        IF @own=1 COMMIT;
        RETURN 0;
    END TRY
    BEGIN CATCH
        SET @ClavePoliza=NULL;
        SET @Error=ERROR_MESSAGE();
        IF @own=1 AND XACT_STATE()<>0 ROLLBACK;
        ELSE IF @own=0 AND XACT_STATE()=1 ROLLBACK TRANSACTION ClavePolizaSave;
        RETURN 1;
    END CATCH;
END;
GO
