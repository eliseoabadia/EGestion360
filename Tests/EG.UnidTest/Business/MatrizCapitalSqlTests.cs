using EG.Application.Services.Contabilidad;
using EG.Business.Services;
using EG.Domain.DTOs.Responses.Contabilidad;
using EG.Domain.Interfaces;
using EG.Infrastructure;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;

namespace EG.UnidTest.Business;

public sealed class MatrizCapitalSqlTests
{
    private static EGestionContext CreateContext() => new(new DbContextOptionsBuilder<EGestionContext>()
        .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);

    [DevelopmentSqlFact]
    public async Task CapitalUsesAssetAccountAndRejectsCurrentExpenseOrOtherCompany()
    {
        await using var db = CreateContext();
        var request = new MatrizConversionResponse
        {
            FkidAnioSis = 2026, FkidProgramaPres = 1183, FkidPartidaSis = 51101, FkidTipoGastoPres = 2,
            FkidCuentaContableAprobado = 266814, FkidCuentaContablePorEjercer = 267161,
            FkidCuentaContableModificado = 267513, FkidCuentaContableComprometido = 267861,
            FkidCuentaContableDevengado = 268208, FkidCuentaContableEjercido = 268555,
            FkidCuentaContablePagado = 268902, FkidCuentaContableGasto = 257210
        };
        var validator = new MatrizConversionValidationService(new MatrizConversionReferences(db, new FixedUserContext(1, 1, 2026)));
        Assert.Null(await validator.ValidateAsync(request));
        request.FkidCuentaContableGasto = 260087;
        Assert.Contains("naturaleza 1 2", await validator.ValidateAsync(request));
        request.FkidTipoGastoPres = 1;
        Assert.Null(await validator.ValidateAsync(request));
        request.FkidCuentaContableGasto = 257210;
        Assert.Contains("naturaleza 5", await validator.ValidateAsync(request));
        request.FkidTipoGastoPres = 2;
        var other = new MatrizConversionValidationService(new MatrizConversionReferences(db, new FixedUserContext(1, 2, 2026)));
        Assert.NotNull(await other.ValidateAsync(request));
    }

    [DevelopmentSqlFact]
    public async Task LookupFindsPartidaByCodeAndCapitalAccountOnlyInItsCompany()
    {
        await using var db = CreateContext();
        var service = new CatalogLookupService(new CatalogLookupQueries(db), new FixedUserContext(1, 1, 2026));
        Assert.Contains((await service.GetAsync(CatalogLookupKind.Partida, 1, 100, "51101")).Items, x => x.Id == 51101);
        const string account = "1 2 4 1 0001 0001 0002 0091 0001 0001 0000";
        Assert.Contains((await service.GetAsync(CatalogLookupKind.CuentaGasto, 1, 100, account)).Items, x => x.Id == 257210);
        var other = new CatalogLookupService(new CatalogLookupQueries(db), new FixedUserContext(1, 2, 2026));
        Assert.DoesNotContain((await other.GetAsync(CatalogLookupKind.CuentaGasto, 1, 100, account)).Items, x => x.Id == 257210);
    }
}
