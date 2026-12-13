using EG.Business.Services;
using EG.Business.Services.Contratos;
using EG.Business.Services.Contabilidad;
using EG.Domain.DTOs.Requests.Contratos;
using EG.Domain.DTOs.Responses.Contratos;
using EG.Infrastructure;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;

namespace EG.UnidTest.Business;

[Collection(PolizaUnicaSqlCollection.Name)]
public sealed class ContratoLiberacionSqlTests
{
    [DevelopmentSqlFact]
    public Task ReleaseIsLinkedBalancedAndCannotBeRepeatedInsideRollback() =>
        VerifyReleaseInsideRollback(2014, 2010);

    [DevelopmentSqlFact]
    public Task CapitalReleaseIsLinkedBalancedAndCannotBeRepeatedInsideRollback() =>
        VerifyReleaseInsideRollback(3014, 3010);

    private static async Task VerifyReleaseInsideRollback(int contractId, int requisitionId)
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(
            Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION") ?? "Server=.;Database=GestionEmpresarial;Integrated Security=True;TrustServerCertificate=True").Options);
        Mapster.TypeAdapterConfig.GlobalSettings.Scan(typeof(EG.Business.Mapping.General.EmpresaMappingProfile).Assembly);
        var actor = new FixedUserContext(1,1,2026);
        var service = new EstadoContratoOperationsService(
            new GenericService<Contrato1,EstadoContratoDto,EstadoContratoResponse>(new Repository<Contrato1>(db),actor),
            new GenericService<VwContrato2,EstadoContratoDto,EstadoContratoResponse>(new Repository<VwContrato2>(db),actor),db,actor);
        await using var transaction = await db.Database.BeginTransactionAsync();
        try
        {
            var canonical = await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO={requisitionId} AND FKIdEmpresa_SIS=1").SingleAsync();
            var current = await db.Contratos1.SingleAsync(x => x.PkidContrato == contractId);
            var headers = await db.Polizas.CountAsync();
            if (current.Activo && current.Estatus == 2)
            {
                var result = await service.LiberarRemanenteAsync(contractId, 1);
                Assert.True(result.Success, result.Message);
            }
            await db.Entry(current).ReloadAsync();
            // Cancelled historical contracts remain readable; do not reactivate
            // them merely to satisfy an old pre-reversal fixture expectation.
            Assert.Contains(current.Estatus, new[] { 3, 4 });
            Assert.Equal(canonical, current.FkidPolizaConta);
            Assert.Equal(canonical, current.FkidPolizaLiberacionConta);
            Assert.Equal(headers, await db.Polizas.CountAsync());
            var releaseIds = await db.Database.SqlQuery<int>($"""
                SELECT M.FKIdPolizaDetalle_CONTA AS Value
                FROM CONTA.PolizaEtapa E
                JOIN CONTA.PolizaMovimientoEtapa M ON M.FKIdPolizaEtapa_CONTA=E.PKIdPolizaEtapa
                CROSS APPLY OPENJSON(E.DocumentosJson) WITH (Documento nvarchar(40),DocumentoId int) J
                WHERE E.FKIdPoliza_CONTA={canonical} AND E.EsReversa=0
                    AND J.Documento='LiberacionRemanente' AND J.DocumentoId={contractId}
                """).ToArrayAsync();
            Assert.Equal(2, releaseIds.Length);
            var lines = await db.PolizaDetalles.AsNoTracking().Where(x => releaseIds.Contains(x.PkidPolizaDetalle)).ToListAsync();
            Assert.All(lines, x => Assert.Equal(canonical, x.FkidPolizaConta));
            Assert.Equal(10m, lines.Sum(x => x.ImporteDebe ?? 0));
            Assert.Equal(10m, lines.Sum(x => x.ImporteHaber ?? 0));
            var history = await PolizaHistoryReader.ReadAsync(db, canonical, 1);
            Assert.Equal(new[] { requisitionId }, history.RequisitionIds);
            var entry = Assert.Single(history.Entries);
            Assert.Equal(canonical, entry.Id);
            Assert.All(releaseIds, id => Assert.Single(entry.Lines, x => x.Id == id));
            Assert.Equal(entry.Debit, entry.Credit);
            if (current.Estatus == 4)
                foreach (var original in releaseIds)
                    Assert.Single(entry.Lines, x => x.IsReversal && x.OriginalDetailId == original);
            var before = await db.PolizaDetalles.AsNoTracking().Where(x => x.FkidPolizaConta == canonical)
                .OrderBy(x => x.PkidPolizaDetalle).ToListAsync();
            var auditBefore = (current.FechaModificacion, current.UsuarioModificacion, current.Observaciones);
            Assert.False((await service.LiberarRemanenteAsync(contractId, 1)).Success);
            Assert.Equal(headers, await db.Polizas.CountAsync());
            await db.Entry(current).ReloadAsync();
            Assert.Equal(auditBefore, (current.FechaModificacion, current.UsuarioModificacion, current.Observaciones));
            var after = await db.PolizaDetalles.AsNoTracking().Where(x => x.FkidPolizaConta == canonical)
                .OrderBy(x => x.PkidPolizaDetalle).ToListAsync();
            Assert.Equal(before.Select(x => System.Text.Json.JsonSerializer.Serialize(x)),
                after.Select(x => System.Text.Json.JsonSerializer.Serialize(x)));
        }
        finally { await transaction.RollbackAsync(); }
    }
}
