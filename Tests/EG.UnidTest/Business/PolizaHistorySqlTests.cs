using EG.ApiCoreBS.Reporting;
using EG.Business.Services.Contabilidad;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using DevExpress.XtraReports.UI;
using DevExpress.XtraPrinting;
using System.Drawing.Imaging;

namespace EG.UnidTest.Business;

[Collection(PolizaUnicaSqlCollection.Name)]
public sealed class PolizaHistorySqlTests
{
    private static EGestionContext Open() => new(new DbContextOptionsBuilder<EGestionContext>()
        .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")
            ?? "Server=.;Database=GestionEmpresarial;Integrated Security=True;TrustServerCertificate=True").Options);

    [DevelopmentSqlFact]
    public async Task CommitmentAndExitResolveTheSamePurchaseWithoutOtherFixtures()
    {
        await using var db=Open();
        var canonical=await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO=2010").SingleAsync();
        var expected=await db.Database.SqlQuery<int>($"SELECT PolizaOrigenId AS Value FROM CONTA.PolizaEtapa WHERE FKIdPoliza_CONTA={canonical}").ToListAsync();
        foreach(var id in expected.Append(canonical))
        {
            var result=await PolizaHistoryReader.ReadAsync(db,id,1);
            Assert.Equal(new[]{2010},result.RequisitionIds);
            Assert.Equal(canonical,Assert.Single(result.Entries).Id);
            Assert.Equal(expected.Count,result.Entries.Single().Lines.Select(x=>x.StageId).Distinct().Count());
            Assert.Contains(result.Documents,x=>x.Reference=="OC-2026-0001");
            Assert.Contains(result.Documents,x=>x.Reference=="SAL-2026-00003");
            Assert.DoesNotContain(result.Documents,x=>x.Reference=="RES-2026-00003"); // Independent chair test.
            Assert.DoesNotContain(result.Entries,x=>x.Id is 2036 or 2037 or 2038);
            var lines=result.Entries.SelectMany(x=>x.Lines).ToList();
            Assert.Equal(lines.Count,lines.Select(x=>x.Id).Distinct().Count());
            Assert.All(result.Entries,x=>Assert.Equal(x.Debit,x.Credit));
        }
    }

    [DevelopmentSqlFact]
    public async Task PayableStagesResolveTheirOwnContractAndAmendmentStaysIndependent()
    {
        await using var db=Open();
        var payable=await PolizaHistoryReader.ReadAsync(db,2036,1);
        Assert.Single(payable.Entries);
        Assert.DoesNotContain(2010,payable.RequisitionIds);
        Assert.DoesNotContain(payable.Entries,x=>x.Id==2038);
        var exercised=await PolizaHistoryReader.ReadAsync(db,2037,1);
        Assert.Equal(payable.Entries.Select(x=>x.Id),exercised.Entries.Select(x=>x.Id));
        var amendment=await PolizaHistoryReader.ReadAsync(db,2038,1);
        Assert.Empty(amendment.RequisitionIds);
        Assert.Single(amendment.Entries);
        Assert.Contains(amendment.Documents,x=>x.Stage=="Adecuación presupuestal");
    }

    [DevelopmentSqlFact]
    public async Task RejectsForeignCompanyAndMissingPoliza()
    {
        await using var db=Open();
        await Assert.ThrowsAsync<UnauthorizedAccessException>(()=>PolizaHistoryReader.ReadAsync(db,3036,2));
        await Assert.ThrowsAsync<InvalidOperationException>(()=>PolizaHistoryReader.ReadAsync(db,int.MaxValue,1));
    }

    [DevelopmentSqlFact]
    public async Task SourceDetailsPreserveEveryArticleQuotationAndMonthlyValue()
    {
        await using var db=Open();
        var result=await PolizaHistoryReader.ReadAsync(db,3036,1);
        var requisition=await db.VwRequisicionDetalles.AsNoTracking().Where(x=>x.FkidRequisicionOrco==2010).ToListAsync();
        Assert.Equal(requisition.Count,result.DocumentLines.Count(x=>x.Document.StartsWith("Requisición:")));
        foreach(var row in requisition)
        {
            var line=Assert.Single(result.DocumentLines,x=>x.Document.StartsWith("Requisición:") && x.LineId==row.PkidRequisicionDetalle);
            Assert.Contains(line.Fields,x=>x.Label=="Artículo / bien" && x.Value==row.TipoBienDescripcion);
            Assert.Contains(line.Fields,x=>x.Label=="Cantidad" && decimal.Parse(x.Value,System.Globalization.CultureInfo.InvariantCulture)==row.Cantidad);
        }
        var quotes=await db.VwCotizacionDetalles.AsNoTracking().Where(x=>x.FkidRequisicionOrco==2010).ToListAsync();
        Assert.Equal(quotes.Count,result.DocumentLines.Count(x=>x.Document.StartsWith("Cotización ")));
        foreach(var row in quotes)
        {
            var line=Assert.Single(result.DocumentLines,x=>x.Document.StartsWith($"Cotización {row.FkidCotizacionOrco}:") && x.LineId==row.PkidCotizacionDetalle);
            Assert.Contains(line.Fields,x=>x.Label=="Precio unitario" && decimal.Parse(x.Value,System.Globalization.CultureInfo.InvariantCulture)==row.PrecioUnitario);
        }
        var contract=Assert.Single(result.DocumentLines,x=>x.Document=="Compromiso: HP261202-COMPRA01" && x.Fields.Any(f=>f.Label=="Total" && f.Value=="110.00"));
        Assert.Contains(contract.Fields,x=>x.Label=="Enero");
        Assert.Contains(contract.Fields,x=>x.Label=="Diciembre" && x.Value=="110.00");
        var order=Assert.Single(result.DocumentLines,x=>x.Document=="Orden de compra: OC-2026-0001");
        Assert.Contains(order.Fields,x=>x.Label=="Cantidad Recibida" && x.Value=="1.00");
        Assert.Contains(result.DocumentLines,x=>x.Document.StartsWith("Salida de almacén: SAL-2026-00003"));
        var ledgerIds=result.Entries.Select(x=>x.Id).ToArray();
        var ledgerRows=await db.PolizaDetalles.AsNoTracking().Where(x=>ledgerIds.Contains(x.FkidPolizaConta)).ToListAsync();
        Assert.Equal(ledgerRows.Select(x=>x.PkidPolizaDetalle).Order(),result.Entries.SelectMany(x=>x.Lines).Select(x=>x.Id).Order());
        foreach(var line in ledgerRows)
        {
            var actual=Assert.Single(result.Entries.SelectMany(x=>x.Lines),x=>x.Id==line.PkidPolizaDetalle);
            Assert.Equal(line.Descripcion,actual.Concept);
            Assert.Equal(line.FkidReferencia,actual.Reference);
            Assert.Equal(line.Activo,actual.Active);
        }
    }

    [DevelopmentSqlFact]
    public async Task RendersGeneralPolizaWithDetailedStageTotals()
    {
        await using var db=Open();
        var history=await PolizaHistoryReader.ReadAsync(db,3036,1);
        using var report=PolizaHistoryReportConfigurator.Create(history);
        report.CreateDocument();
        Assert.True(report.Pages.Count>0);
        var output=Environment.GetEnvironmentVariable("EG_REPORT_EVIDENCE_DIR");
        if(!string.IsNullOrWhiteSpace(output))
        {
            Directory.CreateDirectory(output);
            report.ExportToPdf(Path.Combine(output,"Historial_CP2014.pdf"));
        }
    }

    [DevelopmentSqlFact]
    public async Task ExistingPolizaLayoutIsReplacedBySingleGeneralHeader()
    {
        await using var db=Open();
        var root=new DirectoryInfo(Directory.GetCurrentDirectory());
        while(root is not null && !Directory.Exists(Path.Combine(root.FullName,"BackEnd","EG.ApiCoreBS"))) root=root.Parent;
        Assert.NotNull(root);
        using var report=XtraReport.FromFile(Path.Combine(root.FullName,"BackEnd","EG.ApiCoreBS","Reporting","ExportedXml","Report_Polizas.repx"),true);
        report.Parameters["PKIdPoliza"].Value=3036;
        report.RequestParameters=false;
        var config=new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string,string?>
        {
            ["ConnectionStrings:"+EG.Common.Constants.BD_CON]=db.Database.GetConnectionString()
        }).Build();
        new ReportConnectionConfigurator(config).Apply(report);
        new PolizaHistoryReportConfigurator(db,new FixedUserContext(1,1)).Apply(report,ReportRequest.Parse("Report_Polizas?pk=3036"));
        report.CreateDocument();
        Assert.True(report.Pages.Count>=2);
        Assert.Contains(report.Bands.OfType<ReportHeaderBand>().Single().Controls.OfType<XRLabel>(),
            x=>x.Text=="Póliza general de requisición");
        Assert.Empty(report.Bands.OfType<ReportFooterBand>());
        Assert.Equal(100,report.Dpi);
        Assert.Equal(850,report.PageWidth);
        var detailReports=report.Bands.OfType<DetailReportBand>().OrderBy(x=>x.Level).ToList();
        Assert.IsAssignableFrom<IEnumerable<PolizaHistoryReportConfigurator.LedgerRow>>(detailReports[0].DataSource);
        Assert.IsAssignableFrom<IEnumerable<PolizaHistoryReportConfigurator.SourceRow>>(detailReports[1].DataSource);
        var output=Environment.GetEnvironmentVariable("EG_REPORT_EVIDENCE_DIR");
        if(!string.IsNullOrWhiteSpace(output))
        {
            report.ExportToPdf(Path.Combine(output,"Poliza_CP2014_Con_Historial.pdf"));
            report.ExportToImage(Path.Combine(output,"Poliza_CP2014.png"),new ImageExportOptions
            { Format=ImageFormat.Png, ExportMode=ImageExportMode.SingleFilePageByPage, Resolution=110 });
            for(var page=1; page<=report.Pages.Count; page++)
                report.ExportToImage(Path.Combine(output,$"Detalle_CP2014_Pagina_{page:00}.png"),new ImageExportOptions
                { Format=ImageFormat.Png, ExportMode=ImageExportMode.SingleFilePageByPage, PageRange=page.ToString(), Resolution=100 });
        }
    }
}
