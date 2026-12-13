using DevExpress.XtraReports.UI;

namespace EG.ApiCoreBS.Reporting;

/// <summary>Async preparation for HTTP exports; DevExpress retains its synchronous provider callback.</summary>
public interface IAsyncReportProvider
{
    Task<XtraReport> GetReportAsync(string id, CancellationToken cancellationToken = default);
}
