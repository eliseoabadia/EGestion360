/* Solo lectura: contrato independiente para auditar el PDF del expediente persistido. */
SET NOCOUNT ON;
DECLARE @Req int=3010,@Poliza int;
SELECT @Poliza=FKIdPoliza_CONTA FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO=@Req AND FKIdEmpresa_SIS=1;
SELECT (SELECT P.ClavePoliza AS folio,
    JSON_QUERY((SELECT D.PKIdPolizaDetalle AS id,D.ImporteDebe AS debe,D.ImporteHaber AS haber,
        D.FKIdDetalleOriginal_CONTA AS original,D.Activo AS activo,E.FechaContable AS fecha
        FROM CONTA.PolizaDetalle D
        LEFT JOIN CONTA.PolizaMovimientoEtapa M ON M.FKIdPolizaDetalle_CONTA=D.PKIdPolizaDetalle
        LEFT JOIN CONTA.PolizaEtapa E ON E.PKIdPolizaEtapa=M.FKIdPolizaEtapa_CONTA
        WHERE D.FKIdPoliza_CONTA=@Poliza ORDER BY D.PKIdPolizaDetalle FOR JSON PATH)) AS movimientos,
    JSON_QUERY((SELECT * FROM (SELECT 'Cotización' AS tipo,C.PKIdCotizacion AS cabecera,D.PKIdCotizacionDetalle AS id
        FROM ORCO.Cotizacion C JOIN ORCO.CotizacionDetalle D ON D.FKIdCotizacion_ORCO=C.PKIdCotizacion WHERE C.FKIdRequisicion_ORCO=@Req
        UNION ALL SELECT 'Solicitud de suficiencia',S.PKIdSolicitudSuficiencia,D.PKIdSolicitudSuficienciaDetalle
        FROM PRES.SolicitudSuficiencia S JOIN PRES.SolicitudSuficienciaDetalle D ON D.FKIdSolicitudSuficiencia_PRES=S.PKIdSolicitudSuficiencia WHERE S.FKIdRequisicion_ORCO=@Req
        UNION ALL SELECT 'Autorización de suficiencia',A.PKIdAutorizacionSuficiencia,D.PKIdAutorizacionSuficienciaDetalle
        FROM PRES.AutorizacionSuficiencia A JOIN PRES.SolicitudSuficiencia S ON S.PKIdSolicitudSuficiencia=A.FKIdSolicitudSuficiencia_PRES
        JOIN PRES.AutorizacionSuficienciaDetalle D ON D.FKIdAutorizacionSuficiencia_PRES=A.PKIdAutorizacionSuficiencia WHERE S.FKIdRequisicion_ORCO=@Req
        UNION ALL SELECT 'Compromiso',C.PKIdContrato,D.PKIdContratoDetalle FROM PRES.Contrato C
        JOIN PRES.AutorizacionSuficiencia A ON A.PKIdAutorizacionSuficiencia=C.FKIdAutorizacionSuficiencia_PRES
        JOIN PRES.SolicitudSuficiencia S ON S.PKIdSolicitudSuficiencia=A.FKIdSolicitudSuficiencia_PRES
        JOIN PRES.ContratoDetalle D ON D.FKIdContrato_PRES=C.PKIdContrato WHERE S.FKIdRequisicion_ORCO=@Req
        UNION ALL SELECT 'Orden de compra',O.PKIdOrdenCompra,D.PKIdOrdenCompraDetalle FROM ORCO.OrdenCompra O
        JOIN ORCO.OrdenCompraDetalle D ON D.FKIdOrdenCompra_ORCO=O.PKIdOrdenCompra WHERE O.FKIdRequisicion_ORCO=@Req
        UNION ALL SELECT 'Factura',F.PKIdFactura,D.PKIdFacturaDetalle FROM PRES.Factura F
        JOIN PRES.Contrato C ON C.PKIdContrato=F.FKIdContrato_PRES JOIN PRES.AutorizacionSuficiencia A ON A.PKIdAutorizacionSuficiencia=C.FKIdAutorizacionSuficiencia_PRES
        JOIN PRES.SolicitudSuficiencia S ON S.PKIdSolicitudSuficiencia=A.FKIdSolicitudSuficiencia_PRES
        JOIN PRES.FacturaDetalle D ON D.FKIdFactura_PRES=F.PKIdFactura WHERE S.FKIdRequisicion_ORCO=@Req) AS SourceRows FOR JSON PATH)) AS documentos
    FROM CONTA.Poliza P WHERE P.PKIdPoliza=@Poliza FOR JSON PATH,WITHOUT_ARRAY_WRAPPER) AS Payload;
