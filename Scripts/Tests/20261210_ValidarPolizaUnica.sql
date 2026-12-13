/* Solo lectura. Puede ejecutarse despues de la migracion y de nuevas etapas. */
SET NOCOUNT ON;
IF EXISTS(SELECT R.PKIdRequisicion FROM ORCO.Requisicion R LEFT JOIN CONTA.PolizaRequisicion P
          ON P.FKIdRequisicion_ORCO=R.PKIdRequisicion AND P.FKIdEmpresa_SIS=R.FKIdEmpresa_SIS WHERE P.FKIdPoliza_CONTA IS NULL)
    THROW 51120,'Una requisicion no tiene su cabecera general.',1;
IF EXISTS(SELECT 1 FROM CONTA.Vw_PolizaOrigenRequisicion V JOIN CONTA.PolizaRequisicion P ON P.FKIdRequisicion_ORCO=V.RequisicionId
          WHERE V.PolizaId IS NOT NULL AND (V.PolizaId<>P.FKIdPoliza_CONTA OR V.EmpresaId<>P.FKIdEmpresa_SIS))
    THROW 51121,'Un documento apunta a otra cabecera o empresa.',1;
IF EXISTS(SELECT 1 FROM CONTA.PolizaEtapa E JOIN CONTA.Poliza P ON P.PKIdPoliza=E.PolizaOrigenId)
    THROW 51122,'Una cabecera archivada sigue persistida como otra poliza.',1;
IF EXISTS(SELECT 1 FROM CONTA.PolizaDetalle D JOIN CONTA.PolizaRequisicion P ON P.FKIdPoliza_CONTA=D.FKIdPoliza_CONTA
          LEFT JOIN CONTA.PolizaMovimientoEtapa M ON M.FKIdPolizaDetalle_CONTA=D.PKIdPolizaDetalle
          LEFT JOIN CONTA.PolizaEtapa E ON E.PKIdPolizaEtapa=M.FKIdPolizaEtapa_CONTA
          WHERE E.PKIdPolizaEtapa IS NULL OR E.FKIdPoliza_CONTA<>D.FKIdPoliza_CONTA)
    THROW 51123,'Un detalle perdio su etapa de origen.',1;
IF EXISTS(SELECT 1 FROM CONTA.PolizaEtapa WHERE TRY_CONVERT(int,JSON_VALUE(CabeceraOriginalJson,'$.PKIdPoliza'))<>PolizaOrigenId)
    THROW 51124,'Una cabecera original no coincide con su archivo.',1;
IF EXISTS(SELECT 1 FROM CONTA.PolizaDetalle R JOIN CONTA.PolizaDetalle O ON O.PKIdPolizaDetalle=R.FKIdDetalleOriginal_CONTA
          WHERE R.FKIdPoliza_CONTA<>O.FKIdPoliza_CONTA OR R.FKIdCuentaContable_CONTA<>O.FKIdCuentaContable_CONTA
             OR ISNULL(R.ImporteDebe,0)<>ISNULL(O.ImporteHaber,0) OR ISNULL(R.ImporteHaber,0)<>ISNULL(O.ImporteDebe,0)
             OR R.FKIdTipoDetallePoliza_SIS<>CASE O.FKIdTipoDetallePoliza_SIS WHEN 1 THEN 2 WHEN 2 THEN 1 WHEN 3 THEN 4 WHEN 4 THEN 3 ELSE O.FKIdTipoDetallePoliza_SIS END)
    THROW 51125,'Una reversa no compensa exactamente su movimiento original.',1;
IF EXISTS(SELECT 1 FROM CONTA.PolizaMovimientoEtapa M JOIN CONTA.PolizaEtapa E ON E.PKIdPolizaEtapa=M.FKIdPolizaEtapa_CONTA
          JOIN CONTA.PolizaDetalle D ON D.PKIdPolizaDetalle=M.FKIdPolizaDetalle_CONTA WHERE E.EsReversa=1 AND D.FKIdDetalleOriginal_CONTA IS NULL)
    THROW 51126,'Una contrapartida no identifica el movimiento que compensa.',1;
IF (SELECT COUNT(*) FROM CONTA.Vw_DetalleContabilizacion)<>(SELECT COUNT(*) FROM CONTA.PolizaDetalle)
 OR EXISTS(SELECT PKIdPolizaDetalle FROM CONTA.Vw_DetalleContabilizacion GROUP BY PKIdPolizaDetalle HAVING COUNT(*)<>1)
    THROW 51127,'Los libros contables repiten u omiten movimientos.',1;
IF EXISTS(SELECT 1 FROM CONTA.PolizaMovimientoEtapa M JOIN CONTA.PolizaEtapa E ON E.PKIdPolizaEtapa=M.FKIdPolizaEtapa_CONTA
          JOIN CONTA.Vw_PolizaContabilizacion P ON P.PKIdPoliza=E.PolizaOrigenId
          WHERE P.FechaPoliza<>E.FechaContable OR P.FKIdAnio_SIS<>E.FKIdAnio_SIS OR P.FKIdMes_SIS<>E.FKIdMes_SIS OR P.FKIdTipoPoliza_SIS<>E.FKIdTipoPoliza_SIS)
    THROW 51128,'Un libro altera la fecha, periodo o tipo del lote.',1;
IF EXISTS(SELECT E.PKIdPolizaEtapa FROM CONTA.PolizaEtapa E
          JOIN CONTA.PolizaMovimientoEtapa M ON M.FKIdPolizaEtapa_CONTA=E.PKIdPolizaEtapa
          JOIN CONTA.PolizaDetalle D ON D.PKIdPolizaDetalle=M.FKIdPolizaDetalle_CONTA
          WHERE D.Activo=1 GROUP BY E.PKIdPolizaEtapa
          HAVING SUM(ISNULL(D.ImporteDebe,0)-ISNULL(D.ImporteHaber,0))<>0)
    THROW 51129,'Una etapa no esta balanceada aunque el total general pueda cuadrar.',1;
IF EXISTS(SELECT 1 FROM CONTA.PolizaEtapa E
          JOIN CONTA.Vw_PolizaContabilizacion P ON P.PKIdPoliza=E.PolizaOrigenId
          WHERE E.FechaAutorizacionActual IS NOT NULL
            AND (P.FechaAutorizacion IS NULL OR P.FechaAutorizacion<>E.FechaAutorizacionActual))
    THROW 51130,'El libro no refleja la fecha efectiva de autorizacion de la etapa.',1;
SELECT 'PASS: una cabecera por requisicion, etapas balanceadas, historial y periodos completos, reversas exactas y autorizacion vigente' AS Resultado;
SELECT P.FKIdRequisicion_ORCO,H.PKIdPoliza,H.ClavePoliza,COUNT(D.PKIdPolizaDetalle) AS Movimientos,
       SUM(ISNULL(D.ImporteDebe,0)) AS Debe,SUM(ISNULL(D.ImporteHaber,0)) AS Haber
FROM CONTA.PolizaRequisicion P JOIN CONTA.Poliza H ON H.PKIdPoliza=P.FKIdPoliza_CONTA
LEFT JOIN CONTA.PolizaDetalle D ON D.FKIdPoliza_CONTA=H.PKIdPoliza
GROUP BY P.FKIdRequisicion_ORCO,H.PKIdPoliza,H.ClavePoliza ORDER BY P.FKIdRequisicion_ORCO;
