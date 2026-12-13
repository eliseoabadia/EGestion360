using EG.Business.Services.Contabilidad;
using EG.Domain.DTOs.Responses.Contabilidad;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;

namespace EG.UnidTest.Business;

[Collection(PolizaUnicaSqlCollection.Name)]
public sealed class PolizaAutorizacionSqlTests
{
    [DevelopmentSqlTheory]
    [InlineData(1, "LOCKED")]
    [InlineData(2, "NOT_FOUND")]
    [InlineData(null, "VALIDATION")]
    public async Task ManualMutationsAndTransfersCannotChangeGeneralPolicyHistory(int? company, string expected)
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(
            Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        await using var rollback = await db.Database.BeginTransactionAsync();
        try
        {
            var id = await GeneralIdAsync(db);
            var line = await db.PolizaDetalles.AsNoTracking().FirstAsync(x => x.FkidPolizaConta == id && x.Activo);
            var manual = new Poliza { FkidAnioSis = 2026, FkidMesSis = 12, FkidTipoPolizaSis = 4,
                ClavePoliza = "TEST-" + Guid.NewGuid().ToString("N")[..12], NombrePoliza = "Traslado rechazado sin persistencia",
                FechaPoliza = DateTime.Today, Activo = true, UsuarioCreacion = 1, PermitirModificar = true, Autorizado = false };
            db.Polizas.Add(manual);
            await db.SaveChangesAsync();
            var manualLine = new PolizaDetalle { FkidPolizaConta = manual.PkidPoliza,
                FkidCuentaContableConta = line.FkidCuentaContableConta, Descripcion = "Detalle temporal",
                ImporteDebe = 1, Activo = true, UsuarioCreacion = 1 };
            db.PolizaDetalles.Add(manualLine);
            await db.SaveChangesAsync();
            async Task<string[]> Snapshot() => new[] {
                await db.Database.SqlQuery<string>($"SELECT (SELECT P.* FROM CONTA.Poliza P ORDER BY P.PKIdPoliza FOR JSON PATH, INCLUDE_NULL_VALUES) AS Value").SingleAsync(),
                await db.Database.SqlQuery<string>($"SELECT (SELECT D.* FROM CONTA.PolizaDetalle D ORDER BY D.PKIdPolizaDetalle FOR JSON PATH, INCLUDE_NULL_VALUES) AS Value").SingleAsync(),
                await db.Database.SqlQuery<string>($"SELECT (SELECT E.* FROM CONTA.PolizaEtapa E ORDER BY E.PKIdPolizaEtapa FOR JSON PATH, INCLUDE_NULL_VALUES) AS Value").SingleAsync(),
                await db.Database.SqlQuery<string>($"SELECT (SELECT M.* FROM CONTA.PolizaMovimientoEtapa M ORDER BY M.FKIdPolizaDetalle_CONTA FOR JSON PATH, INCLUDE_NULL_VALUES) AS Value").SingleAsync()
            };
            var before = await Snapshot();
            var actor = new FixedUserContext(1, company, 2026);
            var headers = new PolizaOperationsService(null!, null!, db, NullLogger<PolizaOperationsService>.Instance, null!, actor);
            var details = new PolizaDetalleOperationsService(null!, null!, db, actor);
            PolizaDetalleResponse Movement(int parent) => new() { FkidPolizaConta = parent,
                FkidCuentaContableConta = line.FkidCuentaContableConta, ImporteDebe = 1, Activo = true };
            for (var retry = 0; retry < 2; retry++)
            {
                Assert.Equal(expected, (await headers.UpdateAsync(id, new(), 1)).Code);
                Assert.Equal(expected, (await headers.DeleteAsync(id, 1)).Code);
                Assert.Equal(expected, (await details.CreateAsync(Movement(id), 1)).Code);
                Assert.Equal(expected, (await details.UpdateAsync(line.PkidPolizaDetalle, Movement(manual.PkidPoliza), 1)).Code);
                Assert.Equal(expected, (await details.UpdateAsync(manualLine.PkidPolizaDetalle, Movement(id), 1)).Code);
                Assert.Equal(expected, (await details.DeleteAsync(line.PkidPolizaDetalle, 1)).Code);
                Assert.Equal(before, await Snapshot());
            }
        }
        finally { await rollback.RollbackAsync(); }
    }

    [DevelopmentSqlFact]
    public async Task InvalidApprovalContextIsControlledAndDoesNotChangeTheLedger()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(
            Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        var id = await GeneralIdAsync(db);
        var before = await db.Polizas.AsNoTracking().SingleAsync(x => x.PkidPoliza == id);
        var contexts = new[]
        {
            new FixedUserContext(1, null, 2026), new(1, 0, 2026), new(1, -1, 2026),
            new(1, 1, null), new(1, 1, 0), new(1, 1, -1),
            new(null, 1, 2026), new(0, 1, 2026), new(-1, 1, 2026)
        };
        foreach (var actor in contexts)
        {
            var service = new PolizaOperationsService(null!, null!, db,
                NullLogger<PolizaOperationsService>.Instance, null!, actor);
            var rejected = await service.AutorizarAsync(id);
            Assert.False(rejected.Success);
            Assert.Equal("VALIDATION", rejected.Code);
            Assert.False(string.IsNullOrWhiteSpace(rejected.Message));
        }
        var valid = new PolizaOperationsService(null!, null!, db,
            NullLogger<PolizaOperationsService>.Instance, null!, new FixedUserContext(1, 1, 2026));
        foreach (var invalid in new[] { 0, -1 })
            Assert.Equal("VALIDATION", (await valid.AutorizarAsync(invalid)).Code);
        var after = await db.Polizas.AsNoTracking().SingleAsync(x => x.PkidPoliza == id);
        Assert.Equal(System.Text.Json.JsonSerializer.Serialize(before), System.Text.Json.JsonSerializer.Serialize(after));
        Assert.Null(db.Database.CurrentTransaction);
    }

    [DevelopmentSqlFact]
    public async Task ApprovalThroughArchivedFolioKeepsCanonicalAuditAndRetryIsIdempotent()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(
            Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        await using var rollback = await db.Database.BeginTransactionAsync();
        try
        {
            var id = await GeneralIdAsync(db);
            var alias = await db.Database.SqlQuery<int>($"SELECT MIN(PolizaOrigenId) AS Value FROM CONTA.PolizaEtapa WHERE FKIdPoliza_CONTA={id}").SingleAsync();
            await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE CONTA.Poliza SET Autorizado=0 WHERE PKIdPoliza={id}");
            PolizaOperationsService Service(int company) => new(null!, null!, db,
                NullLogger<PolizaOperationsService>.Instance, null!, new FixedUserContext(1, company, 2026));
            var lines = await db.PolizaDetalles.AsNoTracking().Where(x => x.FkidPolizaConta == id)
                .OrderBy(x => x.PkidPolizaDetalle).ToListAsync();
            var count = await db.Polizas.CountAsync();
            Assert.Equal("NOT_FOUND", (await Service(2).AutorizarAsync(alias)).Code);
            var result = await Service(1).AutorizarAsync(alias);
            Assert.True(result.Success, result.Message);
            var approved = await db.Polizas.AsNoTracking().SingleAsync(x => x.PkidPoliza == id);
            Assert.True(approved.Autorizado);
            Assert.Equal("ALREADY_AUTHORIZED", (await Service(1).AutorizarAsync(id)).Code);
            Assert.Equal("ALREADY_AUTHORIZED", (await Service(1).AutorizarAsync(alias)).Code);
            var after = await db.Polizas.AsNoTracking().SingleAsync(x => x.PkidPoliza == id);
            Assert.Equal(approved.FechaAutorizacion, after.FechaAutorizacion);
            Assert.Equal(approved.UsuarioModificacion, after.UsuarioModificacion);
            Assert.Equal(count, await db.Polizas.CountAsync());
            var unchanged = await db.PolizaDetalles.AsNoTracking().Where(x => x.FkidPolizaConta == id)
                .OrderBy(x => x.PkidPolizaDetalle).ToListAsync();
            Assert.Equal(lines.Select(x => System.Text.Json.JsonSerializer.Serialize(x)),
                unchanged.Select(x => System.Text.Json.JsonSerializer.Serialize(x)));
        }
        finally { await rollback.RollbackAsync(); }
    }

    [DevelopmentSqlFact]
    public async Task ProductionRetryStrategySupportsOwnedTransactionsAndRejectedWrites()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(
            Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!, sql => sql.EnableRetryOnFailure()).Options);
        var id = await GeneralIdAsync(db);
        var service = new PolizaOperationsService(null!, null!, db, NullLogger<PolizaOperationsService>.Instance,
            null!, new FixedUserContext(1, 2, 2026));
        Assert.Equal("NOT_FOUND", (await service.AutorizarAsync(id)).Code);
        Assert.Equal("NOT_FOUND", (await service.UpdateAsync(id, new PolizaResponse(), 1)).Code);
        Assert.Equal("NOT_FOUND", (await service.DeleteAsync(id)).Code);
        var details = new PolizaDetalleOperationsService(null!, null!, db, new FixedUserContext(1,2,2026));
        Assert.Equal("NOT_FOUND", (await details.CreateAsync(new() { FkidPolizaConta = id, ImporteDebe = 1 }, 1)).Code);
    }

    [DevelopmentSqlFact]
    public async Task ConcurrentApprovalWaitsForTheSameHeaderWithoutPersistingTestChanges()
    {
        var options = new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options;
        await using var first = new EGestionContext(options);
        await using var second = new EGestionContext(options);
        await using var firstRollback = await first.Database.BeginTransactionAsync();
        await using var secondRollback = await second.Database.BeginTransactionAsync();
        var id = await GeneralIdAsync(first);
        PolizaOperationsService Service(EGestionContext db) => new(null!, null!, db, NullLogger<PolizaOperationsService>.Instance, null!, new FixedUserContext(1, 1, 2026));
        Assert.True((await Service(first).AutorizarAsync(id)).Success);
        var concurrent = Service(second).AutorizarAsync(id);
        await Task.Delay(300);
        Assert.False(concurrent.IsCompleted);
        await firstRollback.RollbackAsync();
        try { Assert.True((await concurrent).Success); }
        finally { await secondRollback.RollbackAsync(); }
    }

    [DevelopmentSqlFact]
    public async Task GeneratedLedgerApprovalIsScopedAuditedIdempotentAndLocked()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(
            Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        await using var rollback = await db.Database.BeginTransactionAsync();
        try
        {
            var id = await GeneralIdAsync(db);
            // Exercise approval rather than taking the already-authorized path
            // of the migrated development fixture. The outer rollback restores it.
            await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE CONTA.Poliza SET Autorizado=0 WHERE PKIdPoliza={id}");
            PolizaOperationsService Service(int company = 1, int year = 2026) => new(null!, null!, db,
                NullLogger<PolizaOperationsService>.Instance, null!, new FixedUserContext(1, company, year));
            var before = await db.Polizas.AsNoTracking().SingleAsync(x => x.PkidPoliza == id);
            var lines = await db.PolizaDetalles.AsNoTracking().Where(x => x.FkidPolizaConta == id).OrderBy(x => x.PkidPolizaDetalle).ToListAsync();
            var count = await db.Polizas.CountAsync();
            Assert.Equal("NOT_FOUND", (await Service(2).AutorizarAsync(id)).Code);
            Assert.Equal("NOT_FOUND", (await Service(1, 2025).AutorizarAsync(id)).Code);
            if (before.Autorizado != true)
            {
                var line = lines.First(x => x.ImporteDebe > 0);
                await db.PolizaDetalles.Where(x => x.PkidPolizaDetalle == line.PkidPolizaDetalle).ExecuteUpdateAsync(s => s.SetProperty(x => x.ImporteDebe, line.ImporteDebe + 1));
                Assert.Equal("UNBALANCED", (await Service().AutorizarAsync(id)).Code);
                Assert.NotEqual(true, (await db.Polizas.AsNoTracking().SingleAsync(x => x.PkidPoliza == id)).Autorizado);
                await db.PolizaDetalles.Where(x => x.PkidPolizaDetalle == line.PkidPolizaDetalle).ExecuteUpdateAsync(s => s.SetProperty(x => x.ImporteDebe, line.ImporteDebe));
            }
            var result = await Service().AutorizarAsync(id);
            Assert.True(result.Success, result.Message);
            var approved = await db.Polizas.AsNoTracking().SingleAsync(x => x.PkidPoliza == id);
            Assert.True(approved.Autorizado);
            Assert.False(approved.PermitirModificar);
            Assert.NotNull(approved.FechaAutorizacion);
            Assert.Equal(before.ClavePoliza, approved.ClavePoliza);
            Assert.Equal(before.UsuarioCreacion, approved.UsuarioCreacion);
            Assert.Equal(before.FechaCreacion, approved.FechaCreacion);
            Assert.Equal("ALREADY_AUTHORIZED", (await Service().AutorizarAsync(id)).Code);
            Assert.Equal(approved.FechaAutorizacion, (await db.Polizas.AsNoTracking().SingleAsync(x => x.PkidPoliza == id)).FechaAutorizacion);
            Assert.Equal("LOCKED", (await Service().UpdateAsync(id, new PolizaResponse(), 1)).Code);
            Assert.Equal("LOCKED", (await Service().DeleteAsync(id)).Code);
            var details = new PolizaDetalleOperationsService(null!, null!, db, new FixedUserContext(1,1,2026));
            Assert.Equal("LOCKED", (await details.DeleteAsync(lines[0].PkidPolizaDetalle, 1)).Code);
            Assert.False((await details.CreateAsync(new() { FkidPolizaConta = id, FkidCuentaContableConta = lines[0].FkidCuentaContableConta, ImporteDebe = 1 }, 1)).Success);
            Assert.Equal(count, await db.Polizas.CountAsync());
            var after = await db.PolizaDetalles.AsNoTracking().Where(x => x.FkidPolizaConta == id).OrderBy(x => x.PkidPolizaDetalle).ToListAsync();
            Assert.Equal(lines.Select(x => (x.PkidPolizaDetalle, x.ImporteDebe, x.ImporteHaber, x.Activo)), after.Select(x => (x.PkidPolizaDetalle, x.ImporteDebe, x.ImporteHaber, x.Activo)));
        }
        finally { await rollback.RollbackAsync(); }
    }

    private static Task<int> GeneralIdAsync(EGestionContext db) => db.Database.SqlQuery<int>(
        $"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO=2010").SingleAsync();
}
