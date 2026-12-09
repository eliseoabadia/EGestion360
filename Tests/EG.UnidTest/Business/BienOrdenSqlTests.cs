using EG.Business.Services;
using EG.Business.Services.Patrimonio;
using EG.Common.GenericModel;
using EG.Domain.DTOs.Requests.Patrimonio;
using EG.Domain.DTOs.Responses.Patrimonio;
using EG.Infrastructure;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;

namespace EG.UnidTest.Business;

public sealed class BienOrdenSqlTests
{
    private static EGestionContext Db() => new(new DbContextOptionsBuilder<EGestionContext>()
        .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!, x => x.EnableRetryOnFailure()).Options);
    private static BienOperationsService Service(EGestionContext db, int company = 1, int year = 2026)
    {
        var actor = new FixedUserContext(1, company, year);
        return new(null!, new GenericService<VwBien, BienDto, BienResponse>(new Repository<VwBien>(db), actor), db, actor);
    }

    [DevelopmentSqlFact]
    public async Task SelectedOrderDetailReturnsOnlyItsAssetAndNoOtherCompany()
    {
        await using var db = Db();
        var request = new PagedRequest { Page = 1, PageSize = 10,
            AdditionalFilters = new() { ["FkidDetalleOrdenCompraOrco"] = 4015 } };
        var result = await Service(db).GetAllPaginadoAsync(request);
        Assert.True(result.Success, result.Message);
        Assert.Equal(1, result.TotalCount);
        Assert.Equal(19296, Assert.Single(result.Items).PkidBien);
        var other = await Service(db, 2).GetAllPaginadoAsync(request);
        Assert.True(other.Success, other.Message);
        Assert.Empty(other.Items);
        request.AdditionalFilters["FkidDetalleOrdenCompraOrco"] = -1;
        Assert.Empty((await Service(db).GetAllPaginadoAsync(request)).Items);
    }

    [DevelopmentSqlFact]
    public async Task ConcurrentGenerationRetryKeepsSingleAssetAndRejectsWrongScopeOrConsumables()
    {
        var results = await Task.WhenAll(Enumerable.Range(0, 4).Select(async _ =>
        {
            await using var db = Db();
            return await Service(db).GenerarDesdeDetalleOrdenCompraAsync(4015, 1);
        }));
        Assert.All(results, x => { Assert.True(x.Success, x.Message); Assert.Equal(1, x.TotalCount); });
        await using var check = Db();
        Assert.Equal(1, await check.Biens.CountAsync(x => x.Activo && x.FkidDetalleOrdenCompraOrco == 4015));
        Assert.Equal("NOT_FOUND", (await Service(check, 2).GenerarDesdeDetalleOrdenCompraAsync(4015, 1)).Code);
        Assert.Equal("NOT_FOUND", (await Service(check, 1, 2025).GenerarDesdeDetalleOrdenCompraAsync(4015, 1)).Code);
        Assert.Equal("INVALID_PARTIDA", (await Service(check).GenerarDesdeDetalleOrdenCompraAsync(2014, 1)).Code);
    }
}
