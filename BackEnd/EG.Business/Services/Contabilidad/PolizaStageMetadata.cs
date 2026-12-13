using EG.Infraestructure.Models;
using Microsoft.EntityFrameworkCore;

namespace EG.Business.Services.Contabilidad;

public static class PolizaStageMetadata
{
    public static IQueryable<PolizaHistoryReader.StageMovement> Query(EGestionContext context) =>
        context.Database.SqlQueryRaw<PolizaHistoryReader.StageMovement>("""
            SELECT M.FKIdPolizaDetalle_CONTA AS Id,E.FKIdPoliza_CONTA AS PolizaId,
                   E.PKIdPolizaEtapa AS StageId,E.Concepto AS StageConcept,
                   E.FechaContable AS AccountingDate,E.DocumentosJson AS SourceDocument,
                   E.ClaveOrigen AS PreviousKey,E.EsReversa AS IsReversal,E.Autorizado AS Authorized,
                   D.FKIdDetalleOriginal_CONTA AS OriginalDetailId
            FROM CONTA.PolizaMovimientoEtapa M
            JOIN CONTA.PolizaEtapa E ON E.PKIdPolizaEtapa=M.FKIdPolizaEtapa_CONTA
            JOIN CONTA.PolizaDetalle D ON D.PKIdPolizaDetalle=M.FKIdPolizaDetalle_CONTA
            """);
}
