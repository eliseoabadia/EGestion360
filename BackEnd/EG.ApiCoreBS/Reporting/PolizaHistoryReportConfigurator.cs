using DevExpress.Drawing;
using DevExpress.Drawing.Printing;
using DevExpress.XtraPrinting;
using DevExpress.XtraReports.UI;
using EG.Business.Services.Contabilidad;
using EG.Domain.Interfaces;
using EG.Infraestructure.Models;
using System.Drawing;

namespace EG.ApiCoreBS.Reporting;

public sealed class PolizaHistoryReportConfigurator(EGestionContext db, IUserContextService userContext)
{
    public void Apply(XtraReport report, ReportRequest request)
    {
        if (!new[] { ReportKeys.Poliza, ReportKeys.PolizaSalidaAlmacen, ReportKeys.PolizaBajaPatrimonial }
                .Contains(request.Name, StringComparer.OrdinalIgnoreCase) || request.GetValue("SoloPoliza") == "true") return;
        var id = request.PrimaryKey ?? (int.TryParse(request.GetValue("PKIdPoliza"), out var value) ? value : 0);
        var history = PolizaHistoryReader.ReadAsync(db, id, userContext.GetCurrentEmpresaId()).GetAwaiter().GetResult();
        AllowFullText(report);
        var footer = report.Bands.OfType<ReportFooterBand>().FirstOrDefault();
        if (footer is null) { footer = new ReportFooterBand(); report.Bands.Add(footer); }
        var start = footer.HeightF + 10;
        var width = report.PageWidth - report.Margins.Left - report.Margins.Right;
        footer.Controls.Add(new XRSubreport
        {
            Name = "PolizaExpedienteHistory", LocationF = new PointF(0, start + 10), WidthF = width,
            GenerateOwnPages = true, ReportSource = Create(history, width * 100 / report.Dpi)
        });
        footer.HeightF = start + 50;
    }

    public static XtraReport Create(PolizaHistory history, float width = 764)
    {
        var report = new XtraReport { Name = "HistorialExpedientePoliza", DisplayName = "Historial del expediente contable",
            PaperKind = DXPaperKind.Custom, PageWidth = (int)Math.Ceiling(width + 80), PageHeight = 1100,
            Margins = new DXMargins(40, 40, 35, 35), Font = new DXFont("Arial", 9), RequestParameters = false };
        var header = new ReportHeaderBand { HeightF = 100 };
        header.Controls.Add(Label("Detalle completo del expediente contable", 0, 0, width, 28, true, 15));
        header.Controls.Add(Label($"Póliza consultada: {history.SelectedKey} (ID {history.SelectedId})", 0, 32, width, 22, true));
        header.Controls.Add(Label(history.RequisitionIds.Count == 0
            ? "No se encontró una requisición vinculada. Se muestra el origen identificado y la póliza consultada."
            : "Documentos relacionados por sus vínculos guardados. Cada póliza conserva su fecha, número y autorización.", 0, 57, width, 36));
        var pageFooter = new PageFooterBand { HeightF = 24 };
        pageFooter.Controls.Add(new XRPageInfo { BoundsF = new RectangleF(0,0,width,20), TextFormatString = "Historial — página {0} de {1}",
            TextAlignment = TextAlignment.MiddleRight, Font = new DXFont("Arial",8) });
        report.Bands.AddRange([new TopMarginBand { HeightF = 35 }, header, new DetailBand { HeightF = 0 }, pageFooter, new BottomMarginBand { HeightF = 35 }]);

        var rows = history.Entries.SelectMany(p => p.Lines.Select(l => new LedgerRow(p.Id,
            $"{p.Key} (ID {p.Id})" + (p.Id == history.SelectedId ? " — CONSULTADA" : ""), p.Date,
            p.Type + " — " + (p.Authorized ? "Autorizada" : "Sin autorizar"), p.Concept,
            l.Account + "\n" + l.AccountName,
            $"Renglón {l.Id} · {l.MovementType} · Referencia: {l.Reference?.ToString() ?? "Sin referencia"}\n" +
                (l.Active ? "" : "INACTIVO — excluido de totales\n") + l.Concept,
            l.Debit, l.Credit, l.Active))).ToList();
        var movements = new DetailReportBand { DataSource = rows, Level = 1 };
        var movementHeader = new ReportHeaderBand { HeightF = 55 };
        movementHeader.Controls.Add(Label("Pólizas y movimientos del expediente", 0, 10, width, 25, true, 11));
        movementHeader.Controls.Add(Label("Los totales son por póliza. No representan un gasto acumulado del expediente.", 0, 35, width, 20));
        var group = new GroupHeaderBand { HeightF = 100, RepeatEveryPage = true, GroupUnion = GroupUnion.WithFirstDetail };
        group.GroupFields.Add(new GroupField(nameof(LedgerRow.PolizaId)));
        group.Controls.Add(BoundLabel("[Poliza] + '   ' + FormatString('{0:dd/MM/yyyy}', [Date])",0,0,width,23,true));
        group.Controls.Add(BoundLabel("[State] + '\n' + [Concept]",0,25,width,43,false));
        group.Controls.Add(Table(width,70,["Cuenta", "Concepto del movimiento", "Debe", "Haber"],[0.36,0.36,0.14,0.14],false));
        var movementDetail = new DetailBand { HeightF = 38, KeepTogether = true };
        movementDetail.Controls.Add(Table(width,0,["[Account]","[LineConcept]","FormatString('{0:n2}', [Debit])","FormatString('{0:n2}', [Credit])"],[0.36,0.36,0.14,0.14],true));
        var totals = new GroupFooterBand { HeightF = 38, GroupUnion = GroupFooterUnion.WithLastDetail };
        totals.Controls.Add(Label("Totales de la póliza",0,0,width*0.72f,26,true));
        foreach (var (field,x) in new[] { ("Debit",0.72f),("Credit",0.86f) })
        {
            var total=BoundLabel($"sumSum(Iif([Active], [{field}], 0))",width*x,0,width*0.14f,26,true);
            total.Summary=new XRSummary { Running=SummaryRunning.Group }; total.TextFormatString="{0:n2}";
            total.TextAlignment=TextAlignment.MiddleRight; totals.Controls.Add(total);
        }
        movements.Bands.AddRange([movementHeader,group,movementDetail,totals]);
        report.Bands.Add(movements);
        AddDocumentDetails(report, history, width);
        return report;
    }

    private static void AddDocumentDetails(XtraReport report, PolizaHistory history, float width)
    {
        var rows = history.DocumentLines.SelectMany((line, index) => line.Fields.Chunk(2).Select(pair =>
            new SourceRow(index, $"{line.Document} — renglón {line.LineId}",
                pair[0].Label, pair[0].Value, pair.Length > 1 ? pair[1].Label : "", pair.Length > 1 ? pair[1].Value : ""))).ToList();
        if (rows.Count == 0) return;
        var sources = new DetailReportBand { Level = 2, DataSource = rows };
        var title = new ReportHeaderBand { HeightF = 62, PageBreak = PageBreak.BeforeBand };
        title.Controls.Add(Label("Desglose de los documentos relacionados", 0, 0, width, 28, true, 14));
        title.Controls.Add(Label("Cada renglón se presenta por separado, con sus valores registrados y distribución mensual cuando existe.", 0, 30, width, 30));
        var group = new GroupHeaderBand { HeightF = 40, RepeatEveryPage = true, GroupUnion = GroupUnion.WithFirstDetail };
        group.GroupFields.Add(new GroupField(nameof(SourceRow.Group)));
        group.Controls.Add(BoundLabel("[Document]", 0, 5, width, 32, true));
        var detail = new DetailBand { HeightF = 30, KeepTogether = true };
        detail.Controls.Add(Table(width, 0, ["[Label1]", "[Value1]", "[Label2]", "[Value2]"], [0.18,0.32,0.18,0.32], true, false));
        sources.Bands.AddRange([title, group, detail, new GroupFooterBand { HeightF = 16 }]);
        report.Bands.Add(sources);
    }

    private static void AllowFullText(XRControl control)
    {
        if (control is XRLabel label) { label.CanGrow = true; label.Multiline = true; label.WordWrap = true; }
        foreach (XRControl child in control.Controls) AllowFullText(child);
        if (control is XtraReport report)
            foreach (Band band in report.Bands) AllowFullText(band);
    }

    public sealed record SourceRow(int Group,string Document,string Label1,string Value1,string Label2,string Value2);
    public sealed record LedgerRow(int PolizaId,string Poliza,DateTime Date,string State,string Concept,string Account,string LineConcept,decimal Debit,decimal Credit,bool Active);
    public sealed record DocumentRow(string Stage,string Reference,DateTime Date,string Status,decimal? Amount,string Poliza);
    private static XRLabel Label(string text,float x,float y,float w,float h,bool bold=false,float size=9) => new()
    { Text=text, BoundsF=new RectangleF(x,y,w,h), CanGrow=true, Multiline=true, Font=new DXFont("Arial",size,bold?DXFontStyle.Bold:DXFontStyle.Regular) };
    private static XRLabel BoundLabel(string expression,float x,float y,float w,float h,bool bold)
    { var label=Label("",x,y,w,h,bold); label.ExpressionBindings.Add(new ExpressionBinding("BeforePrint","Text",expression)); return label; }
    private static XRTable Table(float width,float y,string[] texts,double[] weights,bool bound,bool numericTail=true)
    {
        var table=new XRTable { BoundsF=new RectangleF(0,y,width,30), Borders=BorderSide.Bottom, BorderColor=Color.LightGray };
        var row=new XRTableRow();
        for(var i=0;i<texts.Length;i++)
        {
            var cell=new XRTableCell { Weight=weights[i], CanGrow=true, Multiline=true,
                Padding=new PaddingInfo(4,4,4,4), Font=new DXFont("Arial",8,bound?DXFontStyle.Regular:DXFontStyle.Bold),
                BackColor=bound?Color.White:Color.FromArgb(232,238,246), TextAlignment=numericTail && i>=texts.Length-2?TextAlignment.TopRight:TextAlignment.TopLeft };
            if(bound) cell.ExpressionBindings.Add(new ExpressionBinding("BeforePrint","Text",texts[i])); else cell.Text=texts[i];
            row.Cells.Add(cell);
        }
        table.Rows.Add(row); return table;
    }
}
