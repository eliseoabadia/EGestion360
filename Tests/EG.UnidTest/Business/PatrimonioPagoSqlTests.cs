using EG.ApiCoreBS.Reporting;
using EG.Business.Services.Contabilidad;
using static EG.Common.Constants;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using DevExpress.XtraReports.UI;

namespace EG.UnidTest.Business;

[Collection(PolizaUnicaSqlCollection.Name)]
public sealed class PatrimonioPagoSqlTests
{
    [DevelopmentSqlFact]
    public async Task PersistedCapitalPurchasePreservesCancelledDocumentsAndEveryReversal()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        var payment = await db.Cheques.AsNoTracking().SingleAsync(x => x.NumeroCheque == "HP261207-PAT-PAG01");
        Assert.False(payment.Activo);
        Assert.Equal(4, payment.Estatus);
        var invoice = await db.Facturas.AsNoTracking().SingleAsync(x => x.PkidFactura == 3002);
        Assert.Equal(100m, invoice.Total);
        Assert.False(invoice.Activo);
        var clc = await db.Clcs.AsNoTracking().SingleAsync(x => x.PkidClc == payment.FkidClcPres);
        Assert.Equal("HP261207-PAT-CLC01", clc.NumClc);
        Assert.False(clc.Activo);
        var canonical = await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO=3010 AND FKIdEmpresa_SIS=1").SingleAsync();
        var aliases = await db.Database.SqlQuery<int>($"SELECT PolizaOrigenId AS Value FROM CONTA.PolizaEtapa WHERE FKIdPoliza_CONTA={canonical}").ToArrayAsync();
        var contract = await db.Contratos1.AsNoTracking().SingleAsync(x => x.PkidContrato == 3014);
        Assert.Equal(canonical, contract.FkidPolizaConta);
        Assert.Equal(canonical, contract.FkidPolizaLiberacionConta);
        var expectedIds = await db.PolizaDetalles.AsNoTracking().Where(x => x.FkidPolizaConta == canonical).Select(x => x.PkidPolizaDetalle).ToArrayAsync();
        foreach (var id in aliases.Append(canonical))
        {
            var history = await PolizaHistoryReader.ReadAsync(db, id, 1);
            Assert.Equal(new[] { 3010 }, history.RequisitionIds);
            var entry = Assert.Single(history.Entries);
            Assert.Equal(canonical, entry.Id);
            Assert.Equal(expectedIds.Order(), entry.Lines.Select(x => x.Id).Order());
            Assert.Equal(24, entry.Lines.Count);
            Assert.Equal(12, entry.Lines.Count(x => x.IsReversal));
            Assert.Equal(entry.Debit, entry.Credit);
            foreach (var reversal in entry.Lines.Where(x => x.IsReversal))
            {
                var original = Assert.Single(entry.Lines,x => x.Id == reversal.OriginalDetailId);
                Assert.Equal(original.Debit,reversal.Credit);
                Assert.Equal(original.Credit,reversal.Debit);
            }
            Assert.Contains(history.Documents, x => x.Reference == "OC-2026-0002");
            Assert.Contains(history.Documents, x => x.Reference == "RES-2026-00004");
            Assert.Contains(history.Documents, x => x.Reference == "43-I450400318-63009");
            Assert.DoesNotContain(history.Documents, x => x.Reference == "RES-2026-00003");
            Assert.Contains(history.DocumentLines, x => x.Document == "Bien patrimonial: 43-I450400318-63009");
            Assert.Contains(history.DocumentLines, x => x.Document == "Resguardo: RES-2026-00004");
        }
        var root = new DirectoryInfo(Directory.GetCurrentDirectory());
        while (root is not null && !Directory.Exists(Path.Combine(root.FullName, "BackEnd", "EG.ApiCoreBS"))) root = root.Parent;
        Assert.NotNull(root);
        using var report = XtraReport.FromFile(Path.Combine(root.FullName, "BackEnd", "EG.ApiCoreBS", "Reporting", "ExportedXml", "Report_Polizas.repx"), true);
        report.Parameters["PKIdPoliza"].Value = canonical;
        report.RequestParameters = false;
        var config = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
            { ["ConnectionStrings:" + BD_CON] = db.Database.GetConnectionString() }).Build();
        new ReportConnectionConfigurator(config).Apply(report);
        new PolizaHistoryReportConfigurator(db, new FixedUserContext(1, 1, 2026)).Apply(report, ReportRequest.Parse($"Report_Polizas?pk={canonical}"));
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
            var quoteIds = new Dictionary<int,int>();
            var quoteLineIds = new Dictionary<int,int>();
            var sourceQuotes = await db.Cotizacions.AsNoTracking().Where(x => x.FkidRequisicionOrco == source.FkidRequisicionOrco).ToListAsync();
            Assert.Equal(3,sourceQuotes.Count);
            foreach (var originalQuote in sourceQuotes)
            {
                var quote = (Cotizacion)db.Entry(originalQuote).CurrentValues.ToObject();
                quote.PkidCotizacion = 0;
                quote.Activo = true;
                db.Cotizacions.Add(quote);
                await db.SaveChangesAsync();
                quoteIds[originalQuote.PkidCotizacion] = quote.PkidCotizacion;
                var sourceQuoteLines = await db.CotizacionDetalles.AsNoTracking().Where(x => x.FkidCotizacionOrco == originalQuote.PkidCotizacion).ToListAsync();
                foreach (var originalLine in sourceQuoteLines)
                {
                    var quoteLine = (CotizacionDetalle)db.Entry(originalLine).CurrentValues.ToObject();
                    quoteLine.PkidCotizacionDetalle = 0;
                    quoteLine.FkidCotizacionOrco = quote.PkidCotizacion;
                    quoteLine.Activo = true;
                    db.CotizacionDetalles.Add(quoteLine);
                    await db.SaveChangesAsync();
                    quoteLineIds[originalLine.PkidCotizacionDetalle] = quoteLine.PkidCotizacionDetalle;
                }
            }
            var order = (OrdenCompra)db.Entry(source).CurrentValues.ToObject();
            order.PkidOrdenCompra = 0; order.RowVersion = null!; order.FkidPolizaConta = null;
            order.FkidCotizacionOrco = quoteIds[source.FkidCotizacionOrco!.Value];
            order.Activo = true;
            order.FkidEstatusOrdenCompraOrco = 2;
            order.NumeroOrdenCompra = "DEVREC-" + Guid.NewGuid().ToString("N");
            db.OrdenCompras.Add(order); await db.SaveChangesAsync();
            var sourceLine = await db.OrdenCompraDetalles.AsNoTracking().SingleAsync(x => x.PkidOrdenCompraDetalle == 4015);
            var line = (OrdenCompraDetalle)db.Entry(sourceLine).CurrentValues.ToObject();
            line.PkidOrdenCompraDetalle = 0; line.FkidOrdenCompraOrco = order.PkidOrdenCompra;
            line.FkidCotizacionDetalleOrco = quoteLineIds[sourceLine.FkidCotizacionDetalleOrco!.Value];
            line.Activo = true;
            line.CantidadRecibida = line.CantidadSolicitada;
            db.OrdenCompraDetalles.Add(line); await db.SaveChangesAsync();
            var sourceAsset = await db.Biens.AsNoTracking().SingleAsync(x => x.PkidBien == 19296);
            var asset = (Bien)db.Entry(sourceAsset).CurrentValues.ToObject();
            asset.PkidBien = 0; asset.FkidDetalleOrdenCompraOrco = line.PkidOrdenCompraDetalle;
            asset.Activo = true;
            asset.Clave = "SQLTEST-" + Guid.NewGuid().ToString("N")[..16];
            asset.Resguardo = null; asset.ResguardoAnterior = null; asset.EstaResguardado = false;
            asset.FechaResguardado = null; asset.EsContabilizado = false;
            db.Biens.Add(asset); await db.SaveChangesAsync();
            var before = await db.Polizas.CountAsync();
            await db.Database.ExecuteSqlInterpolatedAsync($"EXEC ALMA.SP_CerrarRecepcionPatrimonial @DetalleOrdenCompraId={line.PkidOrdenCompraDetalle},@EmpresaId=1,@UsuarioId=1");
            var id = await db.OrdenCompras.Where(x => x.PkidOrdenCompra == order.PkidOrdenCompra).Select(x => x.FkidPolizaConta).SingleAsync();
            Assert.NotNull(id);
            var lines = await db.PolizaDetalles.Where(x => x.FkidPolizaConta == id && x.Activo && x.FkidReferencia == order.PkidOrdenCompra).ToListAsync();
            Assert.Equal(2, lines.Count);
            Assert.Contains(lines, x => x.FkidCuentaContableConta == 257210 && x.ImporteDebe == 100m);
            Assert.Contains(lines, x => x.FkidCuentaContableConta == 259036 && x.ImporteHaber == 100m);
            await db.Database.ExecuteSqlInterpolatedAsync($"EXEC ALMA.SP_CerrarRecepcionPatrimonial @DetalleOrdenCompraId={line.PkidOrdenCompraDetalle},@EmpresaId=1,@UsuarioId=1");
            Assert.Equal(before, await db.Polizas.CountAsync());
        }
        finally { await transaction.RollbackAsync(); }
    }
}
