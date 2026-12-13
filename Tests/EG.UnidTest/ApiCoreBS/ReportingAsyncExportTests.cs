using DevExpress.XtraReports.Services;
using DevExpress.XtraReports.UI;
using DevExpress.XtraReports.Web.ClientControls;
using EG.ApiCoreBS.Controllers.Reporting;
using EG.ApiCoreBS.Reporting;
using EG.UnidTest.Support;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using System.Security.Claims;

namespace EG.UnidTest.ApiCoreBS;

public sealed class ReportingAsyncExportTests
{
    private sealed class Allowed : IAuthorizationService
    {
        public Task<AuthorizationResult> AuthorizeAsync(ClaimsPrincipal user, object? resource, IEnumerable<IAuthorizationRequirement> requirements) => Task.FromResult(AuthorizationResult.Success());
        public Task<AuthorizationResult> AuthorizeAsync(ClaimsPrincipal user, object? resource, string policyName) => Task.FromResult(AuthorizationResult.Success());
    }

    private sealed class Provider : IReportProvider, IAsyncReportProvider
    {
        public string? Requested { get; private set; }
        public CancellationToken Cancellation { get; private set; }
        public XtraReport GetReport(string id, ReportProviderContext context) => throw new InvalidOperationException("The HTTP exporter must select the async path.");
        public Task<XtraReport> GetReportAsync(string id, CancellationToken cancellationToken = default)
        {
            Requested = id;
            Cancellation = cancellationToken;
            cancellationToken.ThrowIfCancellationRequested();
            var report = new XtraReport();
            var detail = new DetailBand();
            detail.Controls.Add(new XRLabel { Text="Async export" });
            report.Bands.Add(detail);
            return Task.FromResult(report);
        }
    }

    [Fact]
    public async Task HttpExporterAwaitsAsyncPreparationAndOverridesClientContext()
    {
        var provider = new Provider();
        var controller = new ReportingExportController(provider,new FixedUserContext(1,1,2026),new Allowed())
        { ControllerContext=new ControllerContext { HttpContext=new DefaultHttpContext() } };
        using var cancellation = new CancellationTokenSource();
        controller.HttpContext.RequestAborted = cancellation.Token;
        var result = Assert.IsType<FileContentResult>(await controller.ExportPdf("Report_Polizas?pk=11051&IdEmpresa=2&IdEmpleado=999"));
        Assert.Equal("application/pdf",result.ContentType);
        Assert.True(result.FileContents.AsSpan().StartsWith("%PDF"u8));
        Assert.Contains("IdEmpresa=1",provider.Requested);
        Assert.Contains("IdEmpleado=1",provider.Requested);
        Assert.DoesNotContain("IdEmpresa=2",provider.Requested);
        Assert.Equal(cancellation.Token,provider.Cancellation);
    }

    [Fact]
    public async Task CancelledExportStopsBeforeDocumentGeneration()
    {
        var provider = new Provider();
        var controller = new ReportingExportController(provider,new FixedUserContext(1,1,2026),new Allowed())
        { ControllerContext=new ControllerContext { HttpContext=new DefaultHttpContext() } };
        controller.HttpContext.RequestAborted = new CancellationToken(true);
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => controller.ExportPdf("Report_Polizas?pk=11051"));
    }
}
