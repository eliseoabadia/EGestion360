using DevExpress.XtraReports.UI;
using EG.ApiCoreBS.Reporting;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using System.Data.Common;

namespace EG.UnidTest.Business;

[Collection(PolizaUnicaSqlCollection.Name)]
public sealed class PolizaAsyncHistorySqlTests
{
    private sealed class CancellationProbe(CancellationToken expected) : DbCommandInterceptor
    {
        public List<bool> Received { get; } = [];
        public override ValueTask<InterceptionResult<DbDataReader>> ReaderExecutingAsync(DbCommand command,
            CommandEventData eventData, InterceptionResult<DbDataReader> result, CancellationToken cancellationToken = default)
        {
            Received.Add(cancellationToken == expected);
            return ValueTask.FromResult(result);
        }
    }

    [Fact]
    public async Task CancelledHistoryStopsBeforeAccessingTheDatabase()
    {
        var cancelled = new CancellationToken(true);
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
            EG.Business.Services.Contabilidad.PolizaHistoryReader.ReadAsync(null!,11051,1,cancelled));
        using var report = new XtraReport();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
            new PolizaHistoryReportConfigurator(null!,new FixedUserContext(1,1,2026))
                .ApplyAsync(report,ReportRequest.Parse("Report_Polizas?pk=11051"),cancelled));
    }

    [DevelopmentSqlFact]
    public async Task AsyncHistoryMatchesLegacyCallbackAndRejectsForeignCompany()
    {
        using var cancellation = new CancellationTokenSource();
        var probe = new CancellationProbe(cancellation.Token);
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).AddInterceptors(probe).Options);
        var canonical = await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO=3010").SingleAsync();
        var request = ReportRequest.Parse($"Report_Polizas?pk={canonical}");
        var configurator = new PolizaHistoryReportConfigurator(db,new FixedUserContext(1,1,2026));
        using var sync = new XtraReport();
        using var asyncReport = new XtraReport();
        configurator.Apply(sync,request);
        probe.Received.Clear();
        await configurator.ApplyAsync(asyncReport,request,cancellation.Token);
        Assert.NotEmpty(probe.Received);
        Assert.All(probe.Received,received => Assert.True(received,"Every history query must receive the export cancellation token."));
        var expected = Assert.IsAssignableFrom<IEnumerable<PolizaHistoryReportConfigurator.LedgerRow>>(sync.Bands.OfType<DetailReportBand>().OrderBy(x => x.Level).First().DataSource).ToArray();
        var actual = Assert.IsAssignableFrom<IEnumerable<PolizaHistoryReportConfigurator.LedgerRow>>(asyncReport.Bands.OfType<DetailReportBand>().OrderBy(x => x.Level).First().DataSource).ToArray();
        Assert.Equal(24,actual.Length);
        Assert.Equal(expected,actual);
        using var denied = new XtraReport();
        await Assert.ThrowsAsync<UnauthorizedAccessException>(() => new PolizaHistoryReportConfigurator(db,new FixedUserContext(1,2,2026)).ApplyAsync(denied,request));
    }
}
