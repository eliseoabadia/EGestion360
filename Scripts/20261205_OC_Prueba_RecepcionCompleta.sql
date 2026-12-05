/* Reconciliación exclusiva del expediente de desarrollo HP261202-COMPRA01.
   sqlcmd debe recibir -v Aplicar=0 (comprobación con ROLLBACK) o Aplicar=1.
   No cambia cantidades, entradas, documentos ni pólizas. No cierra la orden.
   Precondiciones: empresa 1, requisición 2010, orden 2014 OC-2026-0001,
   un renglón activo de una unidad solicitada y una recibida.
   Un error revierte la transacción completa. Tras COMMIT, conservar la salida
   de auditoría; cualquier reversión posterior requiere el flujo vigente de
   la aplicación. No deshabilitar disparadores ni forzar regresiones de estado.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
DECLARE @Aplicar bit = TRY_CONVERT(bit, N'$(Aplicar)');
IF @Aplicar IS NULL THROW 51000, 'Indica Aplicar=0 o Aplicar=1.', 1;
IF DB_NAME() <> N'GestionEmpresarial' THROW 51000, 'Base de desarrollo incorrecta.', 1;
DECLARE @Auditoria TABLE (Orden int, EstadoAnterior int, EstadoNuevo int,
    FechaModificacionAnterior datetime2, UsuarioModificacionAnterior int,
    FechaModificacionNueva datetime2, UsuarioModificacionNuevo int);
BEGIN TRY
    BEGIN TRANSACTION;
    IF NOT EXISTS (SELECT 1 FROM ORCO.OrdenCompra WITH (UPDLOCK,HOLDLOCK)
        WHERE PKIdOrdenCompra=2014 AND NumeroOrdenCompra=N'OC-2026-0001'
          AND FKIdEmpresa_SIS=1 AND FKIdRequisicion_ORCO=2010 AND Activo=1
          AND FKIdEstatusOrdenCompra_ORCO IN (2,3,4))
        THROW 51000, 'La orden no coincide con el expediente de prueba esperado.', 1;
    IF (SELECT COUNT(*) FROM ORCO.OrdenCompraDetalle WITH (UPDLOCK,HOLDLOCK)
        WHERE FKIdOrdenCompra_ORCO=2014 AND Activo=1) <> 1
        THROW 51000, 'Cambió la composición de la orden; revisar antes de conciliar.', 1;
    IF NOT EXISTS (SELECT 1 FROM ORCO.OrdenCompraDetalle
        WHERE PKIdOrdenCompraDetalle=2014 AND FKIdOrdenCompra_ORCO=2014
          AND Activo=1 AND CantidadSolicitada=1 AND CantidadRecibida=1)
        THROW 51000, 'Las cantidades no acreditan recepción completa.', 1;
    UPDATE ORCO.OrdenCompra
       SET FKIdEstatusOrdenCompra_ORCO=4, FechaModificacion=SYSDATETIME(), UsuarioModificacion=1
    OUTPUT inserted.PKIdOrdenCompra,deleted.FKIdEstatusOrdenCompra_ORCO,inserted.FKIdEstatusOrdenCompra_ORCO,
        deleted.FechaModificacion,deleted.UsuarioModificacion,inserted.FechaModificacion,inserted.UsuarioModificacion
        INTO @Auditoria
     WHERE PKIdOrdenCompra=2014 AND FKIdEstatusOrdenCompra_ORCO IN (2,3);
    SELECT @Aplicar AS Aplicado, * FROM @Auditoria;
    IF NOT EXISTS (SELECT 1 FROM @Auditoria) PRINT 'La orden ya está SURTIDO TOTAL. Sin cambios.';
    IF @Aplicar=1 COMMIT TRANSACTION;
    ELSE BEGIN ROLLBACK TRANSACTION; PRINT 'Comprobación revertida. No se guardaron cambios.'; END;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
