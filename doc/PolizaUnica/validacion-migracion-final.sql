:on error exit
/* Ejecutar desde la raiz del repositorio. Toda la instalacion y migracion
   forman una transaccion; cualquier validacion fallida revierte el conjunto. */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
SELECT PKIdPolizaDetalle,FKIdCuentaContable_CONTA,Descripcion,ImporteDebe,ImporteHaber,FKIdReferencia,
       FKIdTipoDetallePoliza_SIS,Activo,FechaCreacion,UsuarioCreacion,FechaModificacion,UsuarioModificacion
INTO #DetallesAntes FROM CONTA.PolizaDetalle;
GO
:r Scripts/20261210_PolizaUnicaRequisicion.sql
:r Scripts/20261210_PolizaUnica_Generadores.sql
:r Scripts/20261210_PolizaUnica_Periodos.sql
:r Scripts/20261210_PolizaUnica_ReportesPeriodo.sql
GO
DECLARE @Req int,@Empresa int,@Usuario int;
DECLARE Expedientes CURSOR LOCAL FAST_FORWARD FOR
    SELECT PKIdRequisicion,FKIdEmpresa_SIS,UsuarioCreacion FROM ORCO.Requisicion ORDER BY PKIdRequisicion;
OPEN Expedientes; FETCH NEXT FROM Expedientes INTO @Req,@Empresa,@Usuario;
WHILE @@FETCH_STATUS=0
BEGIN
    EXEC CONTA.SP_UnificarPolizaRequisicion @Req,@Empresa,@Usuario;
    FETCH NEXT FROM Expedientes INTO @Req,@Empresa,@Usuario;
END;
CLOSE Expedientes; DEALLOCATE Expedientes;
IF EXISTS(SELECT * FROM #DetallesAntes EXCEPT
    SELECT PKIdPolizaDetalle,FKIdCuentaContable_CONTA,Descripcion,ImporteDebe,ImporteHaber,FKIdReferencia,
           FKIdTipoDetallePoliza_SIS,Activo,FechaCreacion,UsuarioCreacion,FechaModificacion,UsuarioModificacion FROM CONTA.PolizaDetalle)
 OR EXISTS(SELECT PKIdPolizaDetalle,FKIdCuentaContable_CONTA,Descripcion,ImporteDebe,ImporteHaber,FKIdReferencia,
           FKIdTipoDetallePoliza_SIS,Activo,FechaCreacion,UsuarioCreacion,FechaModificacion,UsuarioModificacion FROM CONTA.PolizaDetalle
           EXCEPT SELECT * FROM #DetallesAntes)
    THROW 51110,'La migracion altero, agrego o elimino movimientos originales.',1;
IF EXISTS(SELECT 1 FROM CONTA.Vw_PolizaOrigenRequisicion V JOIN CONTA.PolizaRequisicion P ON P.FKIdRequisicion_ORCO=V.RequisicionId
          WHERE V.PolizaId IS NOT NULL AND (V.PolizaId<>P.FKIdPoliza_CONTA OR V.EmpresaId<>P.FKIdEmpresa_SIS))
    THROW 51111,'Un documento no comparte la poliza general de su requisicion.',1;
IF EXISTS(SELECT 1 FROM CONTA.PolizaDetalle D JOIN CONTA.PolizaRequisicion P ON P.FKIdPoliza_CONTA=D.FKIdPoliza_CONTA
          LEFT JOIN CONTA.PolizaMovimientoEtapa M ON M.FKIdPolizaDetalle_CONTA=D.PKIdPolizaDetalle WHERE M.FKIdPolizaDetalle_CONTA IS NULL)
    THROW 51112,'Un movimiento no conserva su lote y cabecera original.',1;
IF EXISTS(SELECT 1 FROM CONTA.PolizaEtapa E JOIN CONTA.Poliza P ON P.PKIdPoliza=E.PolizaOrigenId)
    THROW 51113,'Una cabecera absorbida sigue en el libro de polizas.',1;
IF NOT EXISTS(SELECT 1 FROM sys.foreign_keys WHERE name='FK_Requisicion_PolizaGeneral')
    ALTER TABLE ORCO.Requisicion WITH CHECK ADD CONSTRAINT FK_Requisicion_PolizaGeneral FOREIGN KEY(FKIdPoliza_CONTA) REFERENCES CONTA.Poliza(PKIdPoliza);
IF NOT EXISTS(SELECT 1 FROM sys.foreign_keys WHERE name='FK_Cotizacion_PolizaGeneral')
    ALTER TABLE ORCO.Cotizacion WITH CHECK ADD CONSTRAINT FK_Cotizacion_PolizaGeneral FOREIGN KEY(FKIdPoliza_CONTA) REFERENCES CONTA.Poliza(PKIdPoliza);
-- rollback al terminar esta validacion
SELECT P.FKIdRequisicion_ORCO,P.FKIdPoliza_CONTA,H.ClavePoliza,COUNT(D.PKIdPolizaDetalle) AS Movimientos
FROM CONTA.PolizaRequisicion P JOIN CONTA.Poliza H ON H.PKIdPoliza=P.FKIdPoliza_CONTA
LEFT JOIN CONTA.PolizaDetalle D ON D.FKIdPoliza_CONTA=P.FKIdPoliza_CONTA
GROUP BY P.FKIdRequisicion_ORCO,P.FKIdPoliza_CONTA,H.ClavePoliza ORDER BY P.FKIdRequisicion_ORCO;

ROLLBACK TRANSACTION;
