/* Proyeccion de eventos contables para libros, auxiliares y saldos.
   No crea cabeceras adicionales: cada evento conserva su fecha y periodo,
   pero muestra el folio unico de la requisicion. */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER VIEW CONTA.Vw_PolizaContabilizacion AS
    SELECT P.PKIdPoliza,P.FKIdAnio_SIS,P.FKIdMes_SIS,P.FKIdTipoPoliza_SIS,P.ClavePoliza,P.NombrePoliza,
           P.FechaPoliza,P.EstaBalanceado,P.Activo,P.FechaCreacion,P.UsuarioCreacion,P.FechaModificacion,
           P.UsuarioModificacion,P.PermitirModificar,P.FKIdAccionAutorizar_SIS,P.Autorizado,P.FechaSolicitud,P.FechaAutorizacion,P.RowVersion
    FROM CONTA.Poliza P WHERE NOT EXISTS(SELECT 1 FROM CONTA.PolizaRequisicion R WHERE R.FKIdPoliza_CONTA=P.PKIdPoliza)
        AND NOT EXISTS(SELECT 1 FROM CONTA.PolizaEtapa E WHERE E.PolizaOrigenId=P.PKIdPoliza)
    UNION ALL
    SELECT E.PolizaOrigenId,E.FKIdAnio_SIS,E.FKIdMes_SIS,E.FKIdTipoPoliza_SIS,P.ClavePoliza,
           CONVERT(nvarchar(2000),E.Concepto),E.FechaContable,
           CONVERT(bit,CASE WHEN ABS(ISNULL((SELECT SUM(ISNULL(D.ImporteDebe,0)-ISNULL(D.ImporteHaber,0))
               FROM CONTA.PolizaDetalle D JOIN CONTA.PolizaMovimientoEtapa M ON M.FKIdPolizaDetalle_CONTA=D.PKIdPolizaDetalle
               WHERE M.FKIdPolizaEtapa_CONTA=E.PKIdPolizaEtapa AND D.Activo=1),0))<0.005 THEN 1 ELSE 0 END),
           COALESCE(TRY_CONVERT(bit,JSON_VALUE(E.CabeceraOriginalJson,'$.Activo')),1),
           TRY_CONVERT(datetime,JSON_VALUE(E.CabeceraOriginalJson,'$.FechaCreacion')),
           COALESCE(TRY_CONVERT(int,JSON_VALUE(E.CabeceraOriginalJson,'$.UsuarioCreacion')),E.UsuarioMigracion),
           TRY_CONVERT(datetime,JSON_VALUE(E.CabeceraOriginalJson,'$.FechaModificacion')),
           TRY_CONVERT(int,JSON_VALUE(E.CabeceraOriginalJson,'$.UsuarioModificacion')),
           CONVERT(bit,0),TRY_CONVERT(int,JSON_VALUE(E.CabeceraOriginalJson,'$.FKIdAccionAutorizar_SIS')),
           E.Autorizado,TRY_CONVERT(datetime,JSON_VALUE(E.CabeceraOriginalJson,'$.FechaSolicitud')),
           COALESCE(E.FechaAutorizacionActual,
               TRY_CONVERT(datetime2,JSON_VALUE(E.CabeceraOriginalJson,'$.FechaAutorizacion'))),P.RowVersion
    FROM CONTA.PolizaEtapa E JOIN CONTA.Poliza P ON P.PKIdPoliza=E.FKIdPoliza_CONTA;
GO
CREATE OR ALTER VIEW CONTA.Vw_DetalleContabilizacion AS
    SELECT D.PKIdPolizaDetalle,D.FKIdCuentaContable_CONTA,COALESCE(E.PolizaOrigenId,D.FKIdPoliza_CONTA) AS FKIdPoliza_CONTA,
           D.Descripcion,D.ImporteDebe,D.ImporteHaber,D.FKIdReferencia,D.FKIdTipoDetallePoliza_SIS,D.Activo,
           D.FechaCreacion,D.UsuarioCreacion,D.FechaModificacion,D.UsuarioModificacion,D.FKIdDetalleOriginal_CONTA
    FROM CONTA.PolizaDetalle D
    LEFT JOIN CONTA.PolizaMovimientoEtapa M ON M.FKIdPolizaDetalle_CONTA=D.PKIdPolizaDetalle
    LEFT JOIN CONTA.PolizaEtapa E ON E.PKIdPolizaEtapa=M.FKIdPolizaEtapa_CONTA;
GO
