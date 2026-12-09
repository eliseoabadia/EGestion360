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

public sealed class ContratoLiberacionSqlTests
{
    [DevelopmentSqlFact]
    public Task ReleaseIsLinkedBalancedAndCannotBeRepeatedInsideRollback() =>
        VerifyReleaseInsideRollback(2014, 3036, 2010, 4038);

    [DevelopmentSqlFact]
    public Task CapitalReleaseIsLinkedBalancedAndCannotBeRepeatedInsideRollback() =>
        VerifyReleaseInsideRollback(3014, 6044, 3010, 6049);

    private static async Task VerifyReleaseInsideRollback(int contractId, int commitmentId, int requisitionId, int paymentId)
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
            var current = await db.Contratos1.SingleAsync(x=>x.PkidContrato==contractId);
            var before = await db.Polizas.CountAsync();
            var existingRelease = current.FkidPolizaLiberacionConta;
            if(current.Estatus==2)
            {
                var result = await service.LiberarRemanenteAsync(contractId,1);
                Assert.True(result.Success,result.Message);
                Assert.Equal(before+1,await db.Polizas.CountAsync());
            }
            else Assert.Equal(3,current.Estatus);
            await db.Entry(current).ReloadAsync();
            Assert.Equal(3,current.Estatus);
            Assert.NotNull(current.FkidPolizaLiberacionConta);
            Assert.Equal(commitmentId,current.FkidPolizaConta);
            var release = await db.Polizas.SingleAsync(x=>x.PkidPoliza==current.FkidPolizaLiberacionConta);
            var lines = await db.PolizaDetalles.Where(x=>x.FkidPolizaConta==release.PkidPoliza && x.Activo).ToListAsync();
            Assert.Equal(2,lines.Count);
            Assert.Equal(10m,lines.Sum(x=>x.ImporteDebe??0));
            Assert.Equal(10m,lines.Sum(x=>x.ImporteHaber??0));
            Assert.Equal(0m,(await db.VwEgreCompNoDevs.SingleAsync(x=>x.PkidContrato==contractId)).Total??0m);
            if (contractId == 3014)
            {
                Assert.True(release.Autorizado);
                Assert.Contains(lines, x => x.ImporteDebe == 10m && x.FkidTipoDetallePolizaSis == 1);
                Assert.Contains(lines, x => x.ImporteHaber == 10m && x.FkidTipoDetallePolizaSis == 2);
                Assert.Contains(lines, x => x.FkidCuentaContableConta == 267161 && x.ImporteDebe == 10m);
                Assert.Contains(lines, x => x.FkidCuentaContableConta == 267861 && x.ImporteHaber == 10m);
            }
            var history = await PolizaHistoryReader.ReadAsync(db,release.PkidPoliza,1);
            Assert.Contains(requisitionId,history.RequisitionIds);
            Assert.Contains(history.Entries,x=>x.Id==commitmentId);
            Assert.Contains(history.Entries,x=>x.Id==paymentId);
            Assert.Contains(history.Entries,x=>x.Id==release.PkidPoliza);
            var count = await db.Polizas.CountAsync();
            Assert.False((await service.LiberarRemanenteAsync(contractId,1)).Success);
            Assert.Equal(count,await db.Polizas.CountAsync());
        }
        finally { await transaction.RollbackAsync(); }
    }
}
