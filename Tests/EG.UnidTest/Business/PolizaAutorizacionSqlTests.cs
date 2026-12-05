using EG.Business.Services.Contabilidad;
using EG.Domain.DTOs.Responses.Contabilidad;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;

namespace EG.UnidTest.Business;

public sealed class PolizaAutorizacionSqlTests
{
    [DevelopmentSqlFact]
    public async Task ProductionRetryStrategySupportsOwnedTransactionsAndRejectedWrites()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(
            Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!, sql => sql.EnableRetryOnFailure()).Options);
        var service = new PolizaOperationsService(null!, null!, db, NullLogger<PolizaOperationsService>.Instance,
            null!, new FixedUserContext(1, 2, 2026));
        Assert.Equal("NOT_FOUND", (await service.AutorizarAsync(3038)).Code);
        Assert.Equal("LOCKED", (await service.UpdateAsync(3036, new PolizaResponse(), 1)).Code);
        Assert.Equal("LOCKED", (await service.DeleteAsync(3036)).Code);
        var details = new PolizaDetalleOperationsService(null!, null!, db);
        Assert.Equal("LOCKED", (await details.CreateAsync(new() { FkidPolizaConta = 3036, ImporteDebe = 1 }, 1)).Code);
    }

    [DevelopmentSqlFact]
    public async Task ConcurrentApprovalWaitsForTheSameHeaderWithoutPersistingTestChanges()
    {
        var options = new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options;
        await using var first = new EGestionContext(options);
        await using var second = new EGestionContext(options);
        await using var firstRollback = await first.Database.BeginTransactionAsync();
        await using var secondRollback = await second.Database.BeginTransactionAsync();
        PolizaOperationsService Service(EGestionContext db) => new(null!, null!, db, NullLogger<PolizaOperationsService>.Instance, null!, new FixedUserContext(1, 1, 2026));
        Assert.True((await Service(first).AutorizarAsync(3038)).Success);
        var concurrent = Service(second).AutorizarAsync(3038);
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
            PolizaOperationsService Service(int company = 1, int year = 2026) => new(null!, null!, db,
                NullLogger<PolizaOperationsService>.Instance, null!, new FixedUserContext(1, company, year));
            var before = await db.Polizas.AsNoTracking().SingleAsync(x => x.PkidPoliza == 3038);
            var lines = await db.PolizaDetalles.AsNoTracking().Where(x => x.FkidPolizaConta == 3038).OrderBy(x => x.PkidPolizaDetalle).ToListAsync();
            var count = await db.Polizas.CountAsync();
            Assert.Equal("NOT_FOUND", (await Service(2).AutorizarAsync(3038)).Code);
            Assert.Equal("NOT_FOUND", (await Service(1, 2025).AutorizarAsync(3038)).Code);
            if (before.Autorizado != true)
            {
                var line = lines.First(x => x.ImporteDebe > 0);
                await db.PolizaDetalles.Where(x => x.PkidPolizaDetalle == line.PkidPolizaDetalle).ExecuteUpdateAsync(s => s.SetProperty(x => x.ImporteDebe, line.ImporteDebe + 1));
                Assert.Equal("UNBALANCED", (await Service().AutorizarAsync(3038)).Code);
                Assert.NotEqual(true, (await db.Polizas.AsNoTracking().SingleAsync(x => x.PkidPoliza == 3038)).Autorizado);
                await db.PolizaDetalles.Where(x => x.PkidPolizaDetalle == line.PkidPolizaDetalle).ExecuteUpdateAsync(s => s.SetProperty(x => x.ImporteDebe, line.ImporteDebe));
            }
            var result = await Service().AutorizarAsync(3038);
            Assert.True(result.Success, result.Message);
            var approved = await db.Polizas.AsNoTracking().SingleAsync(x => x.PkidPoliza == 3038);
            Assert.True(approved.Autorizado);
            Assert.False(approved.PermitirModificar);
            Assert.NotNull(approved.FechaAutorizacion);
            Assert.Equal(before.ClavePoliza, approved.ClavePoliza);
            Assert.Equal(before.UsuarioCreacion, approved.UsuarioCreacion);
            Assert.Equal(before.FechaCreacion, approved.FechaCreacion);
            Assert.Equal("ALREADY_AUTHORIZED", (await Service().AutorizarAsync(3038)).Code);
            Assert.Equal(approved.FechaAutorizacion, (await db.Polizas.AsNoTracking().SingleAsync(x => x.PkidPoliza == 3038)).FechaAutorizacion);
            Assert.Equal("LOCKED", (await Service().UpdateAsync(3038, new PolizaResponse(), 1)).Code);
            Assert.Equal("LOCKED", (await Service().DeleteAsync(3038)).Code);
            var details = new PolizaDetalleOperationsService(null!, null!, db);
            Assert.Equal("LOCKED", (await details.DeleteAsync(lines[0].PkidPolizaDetalle, 1)).Code);
            Assert.False((await details.CreateAsync(new() { FkidPolizaConta = 3038, FkidCuentaContableConta = lines[0].FkidCuentaContableConta, ImporteDebe = 1 }, 1)).Success);
            Assert.Equal(count, await db.Polizas.CountAsync());
            var after = await db.PolizaDetalles.AsNoTracking().Where(x => x.FkidPolizaConta == 3038).OrderBy(x => x.PkidPolizaDetalle).ToListAsync();
            Assert.Equal(lines.Select(x => (x.PkidPolizaDetalle, x.ImporteDebe, x.ImporteHaber, x.Activo)), after.Select(x => (x.PkidPolizaDetalle, x.ImporteDebe, x.ImporteHaber, x.Activo)));
        }
        finally { await rollback.RollbackAsync(); }
    }
}
