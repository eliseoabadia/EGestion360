/* Sólo póliza de prueba EP4015 sin autorizar. Aplicar=0 comprueba/revierte;
   Aplicar=1 guarda. Conserva IDs, importe y referencia. Recuperación antes de
   autorizar: cuentas previas 259900 y 257075 y conceptos en salida de auditoría. */
SET NOCOUNT ON; SET XACT_ABORT ON;
SET ANSI_NULLS ON; SET QUOTED_IDENTIFIER ON; SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON; SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET NUMERIC_ROUNDABORT OFF;
DECLARE @Aplicar int=$(Aplicar);
IF @Aplicar NOT IN(0,1) THROW 51000,'Aplicar debe ser 0 o 1.',1;
BEGIN TRY
 BEGIN TRANSACTION;
 IF NOT EXISTS(SELECT 1 FROM ORCO.OrdenCompra WITH(UPDLOCK,HOLDLOCK) WHERE PKIdOrdenCompra=4015 AND NumeroOrdenCompra='OC-2026-0002' AND FKIdEmpresa_SIS=1 AND FKIdRequisicion_ORCO=3010 AND FKIdPoliza_CONTA=6045 AND Activo=1)
  THROW 51001,'No coincide la orden de prueba.',1;
 IF NOT EXISTS(SELECT 1 FROM CONTA.Poliza WITH(UPDLOCK,HOLDLOCK) WHERE PKIdPoliza=6045 AND ClavePoliza='EP4015' AND ISNULL(Autorizado,0)=0 AND FechaAutorizacion IS NULL AND Activo=1)
  THROW 51002,'La póliza ya está autorizada o no coincide.',1;
 IF (SELECT COUNT(*) FROM CONTA.PolizaDetalle WHERE FKIdPoliza_CONTA=6045 AND Activo=1)<>2
 OR NOT EXISTS(SELECT 1 FROM CONTA.PolizaDetalle WHERE FKIdPoliza_CONTA=6045 AND FKIdCuentaContable_CONTA IN(259900,257210) AND ImporteDebe=100 AND ImporteHaber=0 AND FKIdReferencia=4015 AND Activo=1)
 OR NOT EXISTS(SELECT 1 FROM CONTA.PolizaDetalle WHERE FKIdPoliza_CONTA=6045 AND FKIdCuentaContable_CONTA IN(257075,259036) AND ImporteDebe=0 AND ImporteHaber=100 AND FKIdReferencia=4015 AND Activo=1)
  THROW 51003,'No coinciden los movimientos de prueba.',1;
 IF NOT EXISTS(SELECT 1 FROM CONTA.MatrizConversion WHERE PKIdMatrizConversion=7876 AND FKIdTipoGasto_PRES=2 AND FKIdCuentaContableGasto=257210 AND Activo=1)
 OR NOT EXISTS(SELECT 1 FROM SIS.Proveedor WHERE PKIdProveedor=2 AND FKIdCuentaContable_SIS=259036 AND Activo=1)
  THROW 51004,'Cambió la configuración contable esperada.',1;
 DECLARE @audit TABLE(Detalle int,CuentaAnterior int,CuentaNueva int,ConceptoAnterior nvarchar(max));
 UPDATE CONTA.PolizaDetalle SET FKIdCuentaContable_CONTA=CASE WHEN ImporteDebe=100 THEN 257210 ELSE 259036 END,
 Descripcion=CASE WHEN ImporteDebe=100 THEN N'Activo patrimonial adquirido, OC 4015, detalle 4015' ELSE N'Obligación con proveedor por bienes patrimoniales recibidos' END,
 UsuarioModificacion=1,FechaModificacion=SYSDATETIME()
 OUTPUT inserted.PKIdPolizaDetalle,deleted.FKIdCuentaContable_CONTA,inserted.FKIdCuentaContable_CONTA,deleted.Descripcion INTO @audit
 WHERE FKIdPoliza_CONTA=6045 AND Activo=1 AND FKIdCuentaContable_CONTA IN(259900,257075);
 SELECT * FROM @audit;
 IF @Aplicar=1 COMMIT TRANSACTION; ELSE ROLLBACK TRANSACTION;
 SELECT @Aplicar AS CambiosGuardados;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
