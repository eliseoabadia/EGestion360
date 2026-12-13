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
public sealed class ContratoRemanenteConcurrencySqlTests
{
    [DevelopmentSqlFact]
    public async Task RepositoryRequiresAndPreservesCallerTransaction()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(
            Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        var queries = new ContratoRemanenteQueries(db);
        await Assert.ThrowsAsync<InvalidOperationException>(() => queries.ReadLockedAsync(1005,1));
        await using var caller = await db.Database.BeginTransactionAsync();
        try
        {
            var snapshot = await queries.ReadLockedAsync(1005,1);
            Assert.NotNull(snapshot);
            Assert.True(snapshot.Activo);
            Assert.NotNull(snapshot.Saldo);
            Assert.NotEmpty(snapshot.Detalles);
            Assert.Same(caller,db.Database.CurrentTransaction);
            Assert.Equal(1,await db.Database.SqlQuery<int>($"SELECT @@TRANCOUNT AS Value").SingleAsync());
            Assert.All(snapshot.Detalles,x => Assert.Equal(1,x.EmpresaId));
            Assert.Null(await queries.ReadLockedAsync(1005,2));
            Assert.Same(caller,db.Database.CurrentTransaction);
        }
        finally { await caller.RollbackAsync(); }
        Assert.Null(db.Database.CurrentTransaction);
    }

    [DevelopmentSqlFact]
    public async Task InactiveContractCannotReleaseEvenWhenAlreadyTrackedAsActive()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(
            Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        await using var rollback = await db.Database.BeginTransactionAsync();
        try
        {
            var stale = await db.Contratos1.SingleAsync(x => x.PkidContrato == 3014);
            var headers = await db.Polizas.CountAsync();
            var movements = await db.PolizaDetalles.CountAsync();
            Assert.False(stale.Activo);
            stale.Activo = true;
            Assert.True(stale.Activo);
            var actor = new FixedUserContext(1,1,2026);
            var service = new EstadoContratoOperationsService(
                new GenericService<Contrato1,EstadoContratoDto,EstadoContratoResponse>(new Repository<Contrato1>(db),actor),
                new GenericService<VwContrato2,EstadoContratoDto,EstadoContratoResponse>(new Repository<VwContrato2>(db),actor),db,actor);
            var result = await service.LiberarRemanenteAsync(3014,1);
            Assert.False(result.Success);
            Assert.Equal("NOT_FOUND",result.Code);
            Assert.Equal(headers,await db.Polizas.CountAsync());
            Assert.Equal(movements,await db.PolizaDetalles.CountAsync());
        }
        finally { await rollback.RollbackAsync(); }
    }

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
    public async Task StaleReleaseWaitsForLockAndCannotReopenClosedContract()
    {
        var connection = Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!;
        var probe = new ContractLockProbe();
        await using var first = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(connection).Options);
        await using var second = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(connection).AddInterceptors(probe).Options);
        Mapster.TypeAdapterConfig.GlobalSettings.Scan(typeof(EG.Business.Mapping.General.EmpresaMappingProfile).Assembly);
        // Emulate a previously open contract tracked by a release request. Only the local
        // snapshot changes; the persisted contract remains closed throughout.
        var stale = await second.Contratos1.Include(x => x.ContratoDetalles).SingleAsync(x => x.PkidContrato == 2014);
        Assert.True(stale.Activo);
        Assert.Equal(3,stale.Estatus);
        stale.Estatus = 2;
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
            await first.Contratos1.FromSqlRaw("SELECT * FROM PRES.Contrato WITH (UPDLOCK,HOLDLOCK) WHERE PKIdContrato=2014")
                .AsNoTracking().SingleAsync();
            pending = service.LiberarRemanenteAsync(2014,1);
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
            Assert.Equal(3,(await second.Contratos1.AsNoTracking().SingleAsync(x => x.PkidContrato==2014)).Estatus);
        }
        finally
        {
            if (firstRollback.GetDbTransaction().Connection is not null) await firstRollback.RollbackAsync();
            try { if (pending is not null) await pending; }
            finally { await secondRollback.RollbackAsync(); }
        }
    }
}


