/* Solo lectura. Validacion del expediente de desarrollo HP261207-PAT. */
SET NOCOUNT ON;
DECLARE @Regreso int;
IF (SELECT COUNT(*) FROM PRES.RegresoChequeSuficiencia WHERE FKIdCheque_PRES=3015) <> 1
    THROW 51000, 'Debe existir una sola reversa del cheque de prueba.', 1;
SELECT @Regreso=PKIdRegresoChequeSuficiencia FROM PRES.RegresoChequeSuficiencia WHERE FKIdCheque_PRES=3015;
IF (SELECT COUNT(*) FROM PRES.RegresoChequeSuficienciaPoliza WHERE FKIdRegresoChequeSuficiencia_PRES=@Regreso) <> 6
    THROW 51000, 'Faltan contrapartidas o existen duplicados.', 1;
IF EXISTS (
    SELECT 1 FROM PRES.RegresoChequeSuficienciaPoliza L
    LEFT JOIN CONTA.Poliza P ON P.PKIdPoliza=L.FKIdPolizaOriginal_CONTA
    LEFT JOIN CONTA.Poliza R ON R.PKIdPoliza=L.FKIdPolizaReversion_CONTA
    WHERE L.FKIdRegresoChequeSuficiencia_PRES=@Regreso
      AND (P.PKIdPoliza IS NULL OR R.PKIdPoliza IS NULL OR P.Activo<>1 OR R.Activo<>1))
    THROW 51000, 'No se conservaron las polizas originales y sus contrapartidas.', 1;
IF EXISTS (
    SELECT 1 FROM PRES.RegresoChequeSuficienciaPoliza L
    JOIN CONTA.PolizaDetalle D ON D.FKIdPoliza_CONTA IN (L.FKIdPolizaOriginal_CONTA,L.FKIdPolizaReversion_CONTA)
    WHERE L.FKIdRegresoChequeSuficiencia_PRES=@Regreso
    GROUP BY L.FKIdPolizaOriginal_CONTA,D.FKIdCuentaContable_CONTA
    HAVING SUM(ISNULL(D.ImporteDebe,0)-ISNULL(D.ImporteHaber,0))<>0)
    THROW 51000, 'Las cuentas no quedan compensadas exactamente.', 1;
IF EXISTS (
    SELECT 1 FROM PRES.RegresoChequeSuficienciaPoliza L
    CROSS APPLY (SELECT D.FKIdCuentaContable_CONTA,
                        CASE D.FKIdTipoDetallePoliza_SIS WHEN 1 THEN 2 WHEN 2 THEN 1 WHEN 3 THEN 4 WHEN 4 THEN 3 ELSE D.FKIdTipoDetallePoliza_SIS END AS TipoInverso,
                        ISNULL(D.ImporteDebe,0) AS Debe,ISNULL(D.ImporteHaber,0) AS Haber,COUNT(*) AS N
                 FROM CONTA.PolizaDetalle D WHERE D.FKIdPoliza_CONTA=L.FKIdPolizaOriginal_CONTA
                 GROUP BY D.FKIdCuentaContable_CONTA,D.FKIdTipoDetallePoliza_SIS,ISNULL(D.ImporteDebe,0),ISNULL(D.ImporteHaber,0)
                 EXCEPT
                 SELECT D.FKIdCuentaContable_CONTA,D.FKIdTipoDetallePoliza_SIS,
                        ISNULL(D.ImporteHaber,0),ISNULL(D.ImporteDebe,0),COUNT(*)
                 FROM CONTA.PolizaDetalle D WHERE D.FKIdPoliza_CONTA=L.FKIdPolizaReversion_CONTA
                 GROUP BY D.FKIdCuentaContable_CONTA,D.FKIdTipoDetallePoliza_SIS,ISNULL(D.ImporteHaber,0),ISNULL(D.ImporteDebe,0)) Missing
    WHERE L.FKIdRegresoChequeSuficiencia_PRES=@Regreso)
    THROW 51000, 'La contrapartida no conserva la cuenta y el detalle con cargo/abono invertidos.', 1;
IF EXISTS(SELECT 1 FROM PRES.RegresoChequeSuficienciaPoliza L JOIN CONTA.PolizaDetalle D ON D.FKIdPoliza_CONTA=L.FKIdPolizaReversion_CONTA
          WHERE L.FKIdRegresoChequeSuficiencia_PRES=@Regreso AND (D.FKIdReferencia IS NULL OR D.FKIdReferencia<>3015))
    THROW 51000, 'La contrapartida no referencia al cheque que origino la reversa.', 1;
IF NOT EXISTS(SELECT 1 FROM PRES.Cheque WHERE PKIdCheque=3015 AND Activo=0 AND Estatus=4)
    THROW 51000, 'El cheque no esta cancelado.', 1;
IF NOT EXISTS(SELECT 1 FROM PRES.Factura WHERE PKIdFactura=3002 AND Activo=0 AND Estatus=4)
    THROW 51000, 'La factura no esta cancelada.', 1;
IF NOT EXISTS(SELECT 1 FROM PRES.CLC WHERE PKIdCLC=3012 AND Activo=0)
    THROW 51000, 'La CLC sigue activa.', 1;
IF NOT EXISTS(SELECT 1 FROM PRES.Contrato WHERE PKIdContrato=3014 AND Activo=0)
    THROW 51000, 'El contrato sigue activo.', 1;
IF NOT EXISTS(SELECT 1 FROM ORCO.Requisicion WHERE PKIdRequisicion=3010 AND Activo=1)
    THROW 51000, 'La requisicion no se reabrio.', 1;
IF EXISTS (SELECT 1 FROM ORCO.OrdenCompra WHERE FKIdRequisicion_ORCO=3010 AND Activo=1)
    THROW 51000, 'La requisicion conserva una compra activa.', 1;
IF EXISTS (SELECT 1 FROM ALMA.Almacen A JOIN ORCO.OrdenCompraDetalle D ON D.PKIdOrdenCompraDetalle=A.FKIdDetalleOrdenCompra_ORCO
           JOIN ORCO.OrdenCompra O ON O.PKIdOrdenCompra=D.FKIdOrdenCompra_ORCO WHERE O.FKIdRequisicion_ORCO=3010 AND A.Activo=1)
    THROW 51000, 'Hay ingresos activos de la compra revertida.', 1;
IF NOT EXISTS(SELECT 1 FROM ALMA.Bien WHERE PKIdBien=19296 AND Activo=0 AND EstaResguardado=0 AND Resguardo IS NULL)
    THROW 51000, 'El bien revertido sigue activo o resguardado.', 1;
IF NOT EXISTS(SELECT 1 FROM ALMA.ResguardoMovimiento WHERE FKIdBien_ALMA=19296 AND TipoMovimiento='ASIGNACION')
 OR NOT EXISTS(SELECT 1 FROM ALMA.ResguardoMovimiento WHERE FKIdBien_ALMA=19296 AND TipoMovimiento='DEVOLUCION')
    THROW 51000, 'El historico de resguardo esta incompleto.', 1;
IF NOT EXISTS(SELECT 1 FROM ALMA.Vw_PeriodoConteo WHERE PKIdPeriodoConteo=6 AND EstatusPeriodo='Cerrado' AND ArticulosConDiferencia=0)
    THROW 51000, 'El conteo no conserva su cierre sin diferencias.', 1;
SELECT 'PASS: reversa unica, seis contrapartidas exactas, documentos conservados, requisicion reabierta y resguardo historico' AS Resultado;
