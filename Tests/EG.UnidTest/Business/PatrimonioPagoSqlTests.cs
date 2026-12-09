using EG.ApiCoreBS.Reporting;
using EG.Business.Services.Contabilidad;
using static EG.Common.Constants;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using DevExpress.XtraReports.UI;

namespace EG.UnidTest.Business;

public sealed class PatrimonioPagoSqlTests
{
    [DevelopmentSqlFact]
    public async Task PersistedCapitalPurchaseHasCompleteHistoryAndPaymentRemainsUncollected()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        var payment = await db.Cheques.AsNoTracking().SingleAsync(x => x.NumeroCheque == "HP261207-PAT-PAG01" && x.Activo);
        Assert.Equal(1, payment.Estatus);
        Assert.Null(payment.FechaCobro);
        Assert.Null(payment.ReferenciaCobro);
        var invoice = await db.Facturas.AsNoTracking().SingleAsync(x => x.PkidFactura == 3002);
        Assert.Equal(100m, invoice.Total);
        Assert.Equal(3, invoice.Estatus);
        var clc = await db.Clcs.AsNoTracking().SingleAsync(x => x.PkidClc == payment.FkidClcPres);
        Assert.Equal("HP261207-PAT-CLC01", clc.NumClc);
        Assert.Equal(4, clc.Estatus);
        var contract = await db.Contratos1.AsNoTracking().SingleAsync(x => x.PkidContrato == 3014);
        var expected = new[] { 6044, 6045, 6047, 6048, 6049 }
            .Concat(contract.FkidPolizaLiberacionConta.HasValue ? new[] { contract.FkidPolizaLiberacionConta.Value } : Array.Empty<int>())
            .Order().ToArray();
        foreach (var id in expected)
        {
            var history = await PolizaHistoryReader.ReadAsync(db, id, 1);
            Assert.Equal(new[] { 3010 }, history.RequisitionIds);
            Assert.Equal(expected, history.Entries.Select(x => x.Id).Order());
            Assert.Contains(history.Documents, x => x.Reference == "OC-2026-0002");
            Assert.Contains(history.Documents, x => x.Reference == "RES-2026-00004");
            Assert.Contains(history.Documents, x => x.Reference == "43-I450400318-63009");
            Assert.DoesNotContain(history.Documents, x => x.Reference == "RES-2026-00003");
            Assert.Contains(history.DocumentLines, x => x.Document == "Bien patrimonial: 43-I450400318-63009");
            Assert.Contains(history.DocumentLines, x => x.Document == "Resguardo: RES-2026-00004");
            Assert.All(history.Entries, x =>
            {
                Assert.True(x.Authorized);
                Assert.Equal(2, x.Lines.Count);
                Assert.Equal(x.Debit, x.Credit);
                if (x.Id != 6045) Assert.All(x.Lines, line => Assert.Equal("MOBILIARIO", line.AccountName.Trim()));
                else
                {
                    Assert.Contains(x.Lines, line => line.Account.StartsWith("1 2 4 1") && line.Debit == 100m);
                    Assert.Contains(x.Lines, line => line.Account.StartsWith("2 1 1 2") && line.Credit == 100m);
                }
            });
        }
        var root = new DirectoryInfo(Directory.GetCurrentDirectory());
        while (root is not null && !Directory.Exists(Path.Combine(root.FullName, "BackEnd", "EG.ApiCoreBS"))) root = root.Parent;
        Assert.NotNull(root);
        using var report = XtraReport.FromFile(Path.Combine(root.FullName, "BackEnd", "EG.ApiCoreBS", "Reporting", "ExportedXml", "Report_Polizas.repx"), true);
        report.Parameters["PKIdPoliza"].Value = 6049;
        report.RequestParameters = false;
        var config = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
            { ["ConnectionStrings:" + BD_CON] = db.Database.GetConnectionString() }).Build();
        new ReportConnectionConfigurator(config).Apply(report);
        new PolizaHistoryReportConfigurator(db, new FixedUserContext(1, 1, 2026)).Apply(report, ReportRequest.Parse("Report_Polizas?pk=6049"));
        report.CreateDocument();
        Assert.True(report.Pages.Count > 2);
        var output = Environment.GetEnvironmentVariable("EG_REPORT_EVIDENCE_DIR");
        if (!string.IsNullOrWhiteSpace(output))
        {
            Directory.CreateDirectory(output);
            report.ExportToPdf(Path.Combine(output, "Poliza_Patrimonial_6049_Historial_Completo.pdf"));
        }
    }

    [DevelopmentSqlFact]
    public async Task CapitalReceiptProcedureUsesAssetAndSupplierAndIsIdempotentInsideRollback()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        await using var transaction = await db.Database.BeginTransactionAsync();
        try
        {
            // Documentos propios temporales: nunca cambia una póliza ya autorizada.
            var source = await db.OrdenCompras.AsNoTracking().SingleAsync(x => x.PkidOrdenCompra == 4015);
            var order = (OrdenCompra)db.Entry(source).CurrentValues.ToObject();
            order.PkidOrdenCompra = 0; order.RowVersion = null!; order.FkidPolizaConta = null;
            order.NumeroOrdenCompra = "DEVREC-" + Guid.NewGuid().ToString("N");
            db.OrdenCompras.Add(order); await db.SaveChangesAsync();
            var sourceLine = await db.OrdenCompraDetalles.AsNoTracking().SingleAsync(x => x.PkidOrdenCompraDetalle == 4015);
            var line = (OrdenCompraDetalle)db.Entry(sourceLine).CurrentValues.ToObject();
            line.PkidOrdenCompraDetalle = 0; line.FkidOrdenCompraOrco = order.PkidOrdenCompra;
            db.OrdenCompraDetalles.Add(line); await db.SaveChangesAsync();
            var sourceAsset = await db.Biens.AsNoTracking().SingleAsync(x => x.PkidBien == 19296);
            var asset = (Bien)db.Entry(sourceAsset).CurrentValues.ToObject();
            asset.PkidBien = 0; asset.FkidDetalleOrdenCompraOrco = line.PkidOrdenCompraDetalle;
            asset.Clave = "SQLTEST-" + Guid.NewGuid().ToString("N")[..16];
            asset.Resguardo = null; asset.ResguardoAnterior = null; asset.EstaResguardado = false;
            asset.FechaResguardado = null; asset.EsContabilizado = false;
            db.Biens.Add(asset); await db.SaveChangesAsync();
            var before = await db.Polizas.CountAsync();
            await db.Database.ExecuteSqlInterpolatedAsync($"EXEC ALMA.SP_CerrarRecepcionPatrimonial @DetalleOrdenCompraId={line.PkidOrdenCompraDetalle},@EmpresaId=1,@UsuarioId=1");
            var id = await db.OrdenCompras.Where(x => x.PkidOrdenCompra == order.PkidOrdenCompra).Select(x => x.FkidPolizaConta).SingleAsync();
            Assert.NotNull(id);
            var lines = await db.PolizaDetalles.Where(x => x.FkidPolizaConta == id && x.Activo).ToListAsync();
            Assert.Equal(2, lines.Count);
            Assert.Contains(lines, x => x.FkidCuentaContableConta == 257210 && x.ImporteDebe == 100m);
            Assert.Contains(lines, x => x.FkidCuentaContableConta == 259036 && x.ImporteHaber == 100m);
            await db.Database.ExecuteSqlInterpolatedAsync($"EXEC ALMA.SP_CerrarRecepcionPatrimonial @DetalleOrdenCompraId={line.PkidOrdenCompraDetalle},@EmpresaId=1,@UsuarioId=1");
            Assert.Equal(before + 1, await db.Polizas.CountAsync());
        }
        finally { await transaction.RollbackAsync(); }
    }
}
