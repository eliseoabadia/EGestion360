using EG.Business.Services.Contabilidad;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;

namespace EG.UnidTest.Business;

[Collection(PolizaUnicaSqlCollection.Name)]
public sealed class PolizaUnicaIntegritySqlTests
{
    private static EGestionContext Open() => new(new DbContextOptionsBuilder<EGestionContext>()
        .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);

    public sealed class GeneralRoot
    {
        public int ReqId { get; set; }
        public int PolicyId { get; set; }
    }

    [DevelopmentSqlFact]
    public async Task EveryRequisitionPreservesEachMovementQuotationAndCustodyDetailExactlyOnce()
    {
        await using var db=Open();
        var roots=await db.Database.SqlQueryRaw<GeneralRoot>("SELECT FKIdRequisicion_ORCO AS ReqId,FKIdPoliza_CONTA AS PolicyId FROM CONTA.PolizaRequisicion WHERE FKIdEmpresa_SIS=1").ToListAsync();
        Assert.NotEmpty(roots);
        foreach(var root in roots)
        {
            var history=await PolizaHistoryReader.ReadAsync(db,root.PolicyId,1);
            var entry=Assert.Single(history.Entries);
            Assert.Equal(root.PolicyId,entry.Id);
            var ids=await db.PolizaDetalles.Where(x=>x.FkidPolizaConta==root.PolicyId).Select(x=>x.PkidPolizaDetalle).ToListAsync();
            Assert.Equal(ids.Order(),entry.Lines.Select(x=>x.Id).Order());
            Assert.Equal(history.DocumentLines.Count,history.DocumentLines.Select(x=>(x.Document,x.LineId)).Distinct().Count());
            var quoteIds=await db.CotizacionDetalles.Where(x=>x.FkidCotizacionOrcoNavigation.FkidRequisicionOrco==root.ReqId)
                .Select(x=>x.PkidCotizacionDetalle).ToListAsync();
            Assert.Equal(quoteIds.Order(),history.DocumentLines.Where(x=>x.Document.StartsWith("Cotización ")).Select(x=>x.LineId).Order());
            var orderLines=db.OrdenCompraDetalles.Where(x=>x.FkidOrdenCompraOrcoNavigation.FkidRequisicionOrco==root.ReqId)
                .Select(x=>x.PkidOrdenCompraDetalle);
            var assets=await db.Biens.Where(x=>x.FkidEmpresaSis==1 && x.FkidDetalleOrdenCompraOrco!=null
                    && orderLines.Contains(x.FkidDetalleOrdenCompraOrco.Value))
                .Select(x=>x.PkidBien).ToListAsync();
            var custodyIds=await db.ResguardoDetalles.Where(x=>assets.Contains(x.FkidBienAlma) && x.FkidResguardoAlmaNavigation.FkidEmpresaSis==1)
                .Select(x=>x.PkidResguardoDetalle).ToListAsync();
            Assert.Equal(custodyIds.Order(),history.DocumentLines.Where(x=>x.Document.StartsWith("Resguardo:")).Select(x=>x.LineId).Order());
        }
    }

    [DevelopmentSqlFact]
    public async Task ConsolidationRequiresCallerTransaction()
    {
        await using var db=Open();
        await Assert.ThrowsAsync<InvalidOperationException>(()=>PolizaRequisicionCoordinator.ConsolidateAsync(db,3010,1,1));
    }

    [DevelopmentSqlTheory]
    [InlineData("foreign-company",51100)]
    [InlineData("shared-policy",51101)]
    public async Task ConsolidationRejectsForeignCompanyOrAnotherRequisitionsPolicy(string scenario,int code)
    {
        await using var db=Open();
        var original=await db.PolizaDetalles.AsNoTracking().OrderBy(x=>x.PkidPolizaDetalle)
            .Select(x=>new { x.PkidPolizaDetalle,x.FkidPolizaConta,x.ImporteDebe,x.ImporteHaber }).ToListAsync();
        await using(var tx=await db.Database.BeginTransactionAsync())
        {
            try
            {
                if(scenario=="shared-policy")
                    await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE PRES.Factura SET FKIdPoliza_CONTA=(SELECT FKIdPoliza_CONTA FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO=2010) WHERE PKIdFactura=3002");
                var company=scenario=="foreign-company" ? 2 : 1;
                var error=await Assert.ThrowsAsync<SqlException>(()=>db.Database.ExecuteSqlInterpolatedAsync(
                    $"EXEC CONTA.SP_UnificarPolizaRequisicion 3010,{company},1"));
                Assert.Equal(code,error.Number);
            }
            finally { await tx.RollbackAsync(); }
        }
        Assert.Equal(original,await db.PolizaDetalles.AsNoTracking().OrderBy(x=>x.PkidPolizaDetalle)
            .Select(x=>new { x.PkidPolizaDetalle,x.FkidPolizaConta,x.ImporteDebe,x.ImporteHaber }).ToListAsync());
    }
}
