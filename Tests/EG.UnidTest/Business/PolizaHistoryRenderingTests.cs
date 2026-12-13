using System.Globalization;
using System.Text;
using EG.ApiCoreBS.Reporting;
using EG.Business.Services.Contabilidad;

namespace EG.UnidTest.Business;

public sealed class PolizaHistoryRenderingTests
{
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void PolicyWithoutAccountingMovementsExplainsItsStateWithoutAnEmptyFirstPage(bool hasDocuments)
    {
        IReadOnlyList<PolizaHistoryDocumentLine> documents = hasDocuments
            ? [new("Requisición: REQ-PRUEBA",10,[new("Descripción","Detalle inicial de la requisición"),new("Registro activo","Sí")])]
            : [];
        var history = new PolizaHistory(500,"PG-INICIAL",[10],[],
            [new(500,"PG-INICIAL",new DateTime(2026,1,1),"Inicio del expediente","General",false,[])],documents);
        using var report = PolizaHistoryReportConfigurator.Create(history);
        using var output = new MemoryStream();
        report.ExportToText(output,new DevExpress.XtraPrinting.TextExportOptions { Encoding=Encoding.UTF8 });
        var text = Encoding.UTF8.GetString(output.ToArray());
        Assert.Contains("Esta póliza aún no tiene movimientos contables.",text);
        Assert.DoesNotContain("Total de movimientos de la póliza general",text);
        Assert.Single(report.Pages);
        if (hasDocuments)
        {
            Assert.Contains("REQ-PRUEBA",text);
            Assert.Contains("Detalle inicial de la requisición",text);
        }
    }

    [Fact]
    public void PrintedHistoryUsesAccountingDatesAndKeepsInactiveLinesOutsideTotals()
    {
        var previousCulture = CultureInfo.CurrentCulture;
        CultureInfo.CurrentCulture = CultureInfo.InvariantCulture;
        try
        {
            PolizaHistoryLine Line(int id, int stage, int month, string source, bool debit, bool active, bool reversal, decimal amount) =>
                new(id, "1000", "Cuenta de prueba", $"DETALLE-{id}", debit ? amount : 0, debit ? 0 : amount,
                    null, debit ? "Cargo" : "Abono", active, stage, source, new DateTime(2026, month, 1),
                    source, null, reversal, reversal ? id - 200 : null, true);
            var lines = new[] {
                Line(301,42,3,"ETAPA-MARZO",true,true,true,123.45m),
                Line(302,42,3,"ETAPA-MARZO",false,true,true,123.45m),
                Line(201,1,2,"ETAPA-FEBRERO",true,false,false,999.99m),
                Line(202,1,2,"ETAPA-FEBRERO",false,false,false,999.99m),
                Line(101,90,1,"ETAPA-ENERO",true,true,false,123.45m),
                Line(102,90,1,"ETAPA-ENERO",false,true,false,123.45m)
            };
            var history = new PolizaHistory(500, "PG-PRUEBA", [10], [],
                [new(500,"PG-PRUEBA",new DateTime(2026,1,1),"Historial de prueba","General",true,lines)], []);
            using var report = PolizaHistoryReportConfigurator.Create(history);
            using var output = new MemoryStream();
            report.ExportToText(output, new DevExpress.XtraPrinting.TextExportOptions { Encoding = Encoding.UTF8 });
            var text = Encoding.UTF8.GetString(output.ToArray());
            Assert.True(text.IndexOf("ETAPA-ENERO", StringComparison.Ordinal) >= 0);
            Assert.True(text.IndexOf("ETAPA-ENERO", StringComparison.Ordinal) < text.IndexOf("ETAPA-FEBRERO", StringComparison.Ordinal));
            Assert.True(text.IndexOf("ETAPA-FEBRERO", StringComparison.Ordinal) < text.IndexOf("ETAPA-MARZO", StringComparison.Ordinal));
            foreach (var line in lines) Assert.Contains($"DETALLE-{line.Id}", text);
            Assert.Contains("INACTIVO", text);
            Assert.Contains("Compensa el renglón 101", text);
            Assert.Contains("Compensa el renglón 102", text);
            var totals = text[text.IndexOf("Total de movimientos de la póliza general", StringComparison.Ordinal)..];
            Assert.Equal(2, System.Text.RegularExpressions.Regex.Matches(totals, @"246\.90").Count);
            Assert.DoesNotContain("999.99", totals);
        }
        finally { CultureInfo.CurrentCulture = previousCulture; }
    }
}
