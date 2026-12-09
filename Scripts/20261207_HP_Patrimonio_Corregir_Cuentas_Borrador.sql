/* Solo expediente de desarrollo HP261207-PAT01. -v Aplicar=0 prueba y revierte;
   Aplicar=1 guarda. No cambia importes ni folios. No opera pólizas autorizadas.
   Recuperación mientras siga en borrador: cuentas originales 266557 y 266890,
   conservadas también en la salida de auditoría de la ejecución. */
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
DECLARE @Aplicar int = $(Aplicar);
IF @Aplicar NOT IN (0,1) THROW 51000, 'Aplicar debe ser 0 o 1.', 1;
BEGIN TRY
 BEGIN TRANSACTION;
 IF NOT EXISTS (SELECT 1 FROM PRES.EgresoAutorizado WHERE PKIdEgresoAutorizado=1008 AND FKIdEmpresa_SIS=1 AND FKIdEgresoProyectado_PRES=1004 AND FKIdPoliza_CONTA=6042 AND FKIdPartida_CONTA=51101 AND Diciembre=1000 AND Activo=1)
    THROW 51001, 'No coincide el presupuesto de prueba.', 1;
 IF NOT EXISTS (SELECT 1 FROM CONTA.Poliza WITH(UPDLOCK,HOLDLOCK) WHERE PKIdPoliza=6042 AND ClavePoliza='15' AND FKIdAnio_SIS=2026 AND Activo=1 AND PermitirModificar=1 AND ISNULL(Autorizado,0)=0 AND FechaAutorizacion IS NULL)
    THROW 51002, 'La póliza no está en borrador editable. No se modificó.', 1;
 IF NOT EXISTS (SELECT 1 FROM CONTA.MatrizConversion WHERE FKIdAnio_SIS=2026 AND FKIdPrograma_PRES=1183 AND FKIdPartida_SIS=51101 AND FKIdTipoGasto_PRES=2 AND Activo=1 AND FKIdCuentaContableAprobado=266814 AND FKIdCuentaContablePorEjercer=267161)
    THROW 51003, 'No está configurada la matriz exacta de mobiliario.', 1;
 IF (SELECT COUNT(*) FROM CONTA.PolizaDetalle WHERE FKIdPoliza_CONTA=6042 AND Activo=1)<>2
    THROW 51004, 'Detalle distinto del esperado.', 1;
 IF NOT EXISTS (SELECT 1 FROM CONTA.PolizaDetalle WHERE PKIdPolizaDetalle=6063 AND FKIdPoliza_CONTA=6042 AND FKIdCuentaContable_CONTA IN(266557,266814) AND ImporteDebe=1000 AND ISNULL(ImporteHaber,0)=0 AND Activo=1)
 OR NOT EXISTS (SELECT 1 FROM CONTA.PolizaDetalle WHERE PKIdPolizaDetalle=6064 AND FKIdPoliza_CONTA=6042 AND FKIdCuentaContable_CONTA IN(266890,267161) AND ISNULL(ImporteDebe,0)=0 AND ImporteHaber=1000 AND Activo=1)
    THROW 51005, 'No coinciden cuentas/importes del borrador.', 1;
 DECLARE @audit TABLE(Detalle int,CuentaAnterior int,CuentaNueva int);
 UPDATE CONTA.PolizaDetalle SET FKIdCuentaContable_CONTA=CASE PKIdPolizaDetalle WHEN 6063 THEN 266814 ELSE 267161 END,
    FechaModificacion=SYSDATETIME(),UsuarioModificacion=1
 OUTPUT inserted.PKIdPolizaDetalle,deleted.FKIdCuentaContable_CONTA,inserted.FKIdCuentaContable_CONTA INTO @audit
 WHERE FKIdPoliza_CONTA=6042 AND Activo=1 AND
    ((PKIdPolizaDetalle=6063 AND FKIdCuentaContable_CONTA=266557) OR (PKIdPolizaDetalle=6064 AND FKIdCuentaContable_CONTA=266890));
 SELECT * FROM @audit;
 IF @Aplicar=1 COMMIT TRANSACTION; ELSE ROLLBACK TRANSACTION;
 SELECT @Aplicar AS CambiosGuardados;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
