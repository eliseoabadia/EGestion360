/* Corrige sólo clasificación cargo/abono de la liberación de prueba autorizada.
   Conserva cuentas, importes, folio, autorización y documentos. Aplicar=0 revierte.
   Recuperación: los tipos anteriores quedan en la salida de auditoría. */
SET NOCOUNT ON; SET XACT_ABORT ON;
SET ANSI_NULLS ON; SET QUOTED_IDENTIFIER ON; SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET NUMERIC_ROUNDABORT OFF;
DECLARE @Aplicar int=$(Aplicar);
IF @Aplicar NOT IN(0,1) THROW 51000,'Aplicar debe ser 0 o 1.',1;
BEGIN TRY
 BEGIN TRANSACTION;
 IF NOT EXISTS(SELECT 1 FROM PRES.Contrato WITH(UPDLOCK,HOLDLOCK) WHERE PKIdContrato=3014 AND FKIdEmpresa_SIS=1 AND NumeroContrato='HP261207-PAT01' AND Estatus=3 AND FKIdPolizaLiberacion_CONTA=6055)
  THROW 51001,'No coincide el contrato cerrado esperado.',1;
 IF NOT EXISTS(SELECT 1 FROM CONTA.Poliza WHERE PKIdPoliza=6055 AND ClavePoliza='LR3014' AND Autorizado=1 AND Activo=1)
  THROW 51002,'No coincide la poliza esperada.',1;
 IF NOT EXISTS(SELECT 1 FROM SIS.TipoDetallePoliza WHERE PKIdTipoDetallePoliza=1 AND Descripcion='Cargo Presupuestal' AND Activo=1)
 OR NOT EXISTS(SELECT 1 FROM SIS.TipoDetallePoliza WHERE PKIdTipoDetallePoliza=2 AND Descripcion='Abono Presupuestal' AND Activo=1)
  THROW 51003,'Catalogo de tipos incompatible.',1;
 IF (SELECT COUNT(*) FROM CONTA.PolizaDetalle WHERE FKIdPoliza_CONTA=6055 AND Activo=1)<>2
 OR NOT EXISTS(SELECT 1 FROM CONTA.PolizaDetalle WHERE FKIdPoliza_CONTA=6055 AND FKIdCuentaContable_CONTA=267161 AND ImporteDebe=10 AND ISNULL(ImporteHaber,0)=0 AND FKIdReferencia=3014 AND FKIdTipoDetallePoliza_SIS IN(1,2) AND Activo=1)
 OR NOT EXISTS(SELECT 1 FROM CONTA.PolizaDetalle WHERE FKIdPoliza_CONTA=6055 AND FKIdCuentaContable_CONTA=267861 AND ImporteHaber=10 AND ISNULL(ImporteDebe,0)=0 AND FKIdReferencia=3014 AND FKIdTipoDetallePoliza_SIS IN(1,2) AND Activo=1)
  THROW 51004,'No coinciden los dos movimientos esperados.',1;
 UPDATE CONTA.PolizaDetalle SET FKIdTipoDetallePoliza_SIS=CASE WHEN ImporteDebe=10 THEN 1 ELSE 2 END,
 UsuarioModificacion=1,FechaModificacion=SYSDATETIME()
 OUTPUT inserted.PKIdPolizaDetalle,deleted.FKIdTipoDetallePoliza_SIS AS TipoAnterior,inserted.FKIdTipoDetallePoliza_SIS AS TipoCorrecto
 WHERE FKIdPoliza_CONTA=6055 AND Activo=1 AND FKIdTipoDetallePoliza_SIS<>CASE WHEN ImporteDebe=10 THEN 1 ELSE 2 END;
 IF @Aplicar=1 COMMIT TRANSACTION; ELSE ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
