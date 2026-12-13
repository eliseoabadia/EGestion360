using System.Data.Common;
using EG.Business.Services;
using EG.Business.Services.Contratos;
using EG.Common.GenericModel;
using EG.Domain.DTOs.Requests.Contratos;
using EG.Domain.DTOs.Responses.Contratos;
using EG.Infrastructure;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.EntityFrameworkCore.Storage;

namespace EG.UnidTest.Business;

[Collection(PolizaUnicaSqlCollection.Name)]
public sealed class ContratoPolizaConcurrencySqlTests
{
    private sealed class ContractLockProbe : DbCommandInterceptor
    {
        public TaskCompletionSource Reached { get; } = new(TaskCreationOptions.RunContinuationsAsynchronously);
        public override ValueTask<InterceptionResult<DbDataReader>> ReaderExecutingAsync(DbCommand command,
            CommandEventData eventData, InterceptionResult<DbDataReader> result, CancellationToken cancellationToken = default)
        {
            if (command.CommandText.Contains("FROM PRES.Contrato WITH (UPDLOCK, HOLDLOCK)",StringComparison.OrdinalIgnoreCase))
                Reached.TrySetResult();
            return ValueTask.FromResult(result);
        }
    }

    [DevelopmentSqlFact]
    public async Task StaleTrackedContractWaitsForLockAndCannotCreateSecondCommitment()
    {
        var connection = Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!;
        var probe = new ContractLockProbe();
        await using var first = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(connection).Options);
        await using var second = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(connection).AddInterceptors(probe).Options);
        Mapster.TypeAdapterConfig.GlobalSettings.Scan(typeof(EG.Business.Mapping.General.EmpresaMappingProfile).Assembly);
        // Emulate an earlier draft already tracked by a request. Only the local
        // snapshot changes; the persisted contract remains authorized throughout.
        var stale = await second.Contratos1.Include(x => x.ContratoDetalles).SingleAsync(x => x.PkidContrato == 1005);
        Assert.True(stale.Activo);
        Assert.Equal(2,stale.Estatus);
        stale.Estatus = 1;
        var actor = new FixedUserContext(1,1,2026);
        var service = new EstadoContratoOperationsService(
            new GenericService<Contrato1,EstadoContratoDto,EstadoContratoResponse>(new Repository<Contrato1>(second),actor),
            new GenericService<VwContrato2,EstadoContratoDto,EstadoContratoResponse>(new Repository<VwContrato2>(second),actor),second,actor);
        var headers = await first.Polizas.CountAsync();
        var movements = await first.PolizaDetalles.CountAsync();
        var stages = await first.Database.SqlQuery<int>($"SELECT COUNT(*) AS Value FROM CONTA.PolizaEtapa").SingleAsync();
        await using var firstRollback = await first.Database.BeginTransactionAsync();
        await using var secondRollback = await second.Database.BeginTransactionAsync();
        Task<PagedResult<EstadoContratoResponse>>? pending = null;
        try
        {
            await first.Contratos1.FromSqlRaw("SELECT * FROM PRES.Contrato WITH (UPDLOCK,HOLDLOCK) WHERE PKIdContrato=1005")
                .AsNoTracking().SingleAsync();
            pending = service.AutorizarAsync(1005,1);
            await probe.Reached.Task.WaitAsync(TimeSpan.FromSeconds(10));
            await Task.Delay(200);
            Assert.False(pending.IsCompleted);
            await firstRollback.RollbackAsync();
            var result = await pending;
            Assert.False(result.Success);
            Assert.Equal("LOCKED",result.Code);
            Assert.Equal(headers,await second.Polizas.CountAsync());
            Assert.Equal(movements,await second.PolizaDetalles.CountAsync());
            Assert.Equal(stages,await second.Database.SqlQuery<int>($"SELECT COUNT(*) AS Value FROM CONTA.PolizaEtapa").SingleAsync());
            Assert.Equal(2,(await second.Contratos1.AsNoTracking().SingleAsync(x => x.PkidContrato==1005)).Estatus);
        }
        finally
        {
            if (firstRollback.GetDbTransaction().Connection is not null) await firstRollback.RollbackAsync();
            try { if (pending is not null) await pending; }
            finally { await secondRollback.RollbackAsync(); }
        }
    }
}
