using EG.Business.Services;
using EG.Business.Services.Contabilidad;
using EG.Business.Services.General;
using EG.Common.GenericModel;
using EG.Domain.DTOs.Requests.Contabilidad;
using EG.Domain.DTOs.Responses.Contabilidad;
using EG.Infrastructure;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;

namespace EG.UnidTest.Business;

[Collection(PolizaUnicaSqlCollection.Name)]
public sealed class PolizaUnicaScopeSqlTests
{
    [DevelopmentSqlFact]
    public async Task OwnershipRestrictionIsComposedIntoSqlInsteadOfAnIdArray()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        var foreign = PolizaOwnershipQuery.ForeignPolicyIds(db,2);
        var query = db.Polizas.Where(x => !foreign.Contains(x.PkidPoliza));
        var sql = query.ToQueryString();
        Assert.Contains("CONTA.PolizaRequisicion",sql);
        Assert.DoesNotContain("OPENJSON",sql,StringComparison.OrdinalIgnoreCase);
        var own = await PolizaOwnershipQuery.ForeignPolicyIds(db,2).ToArrayAsync();
        Assert.NotEmpty(own);
        Assert.DoesNotContain(await query.Select(x => x.PkidPoliza).ToListAsync(),id => own.Contains(id));
        var missing = PolizaOwnershipQuery.ForeignPolicyIds(db,null);
        Assert.Empty(await db.Polizas.Where(x => !missing.Contains(x.PkidPoliza)).ToListAsync());
    }

    private static GenericService<T,D,R> Generic<T,D,R>(EGestionContext db,FixedUserContext actor)
        where T:class where D:class where R:class => new(new Repository<T>(db),actor);

    private static PolizaOperationsService Headers(EGestionContext db,FixedUserContext actor) => new(
        Generic<Poliza,PolizaDto,PolizaResponse>(db,actor),Generic<VwPoliza,PolizaDto,PolizaResponse>(db,actor),
        db,NullLogger<PolizaOperationsService>.Instance,new EnvioWorkflowOperationsService(new EnvioWorkflowRepository(db)),actor);

    private static PolizaDetalleOperationsService Details(EGestionContext db,FixedUserContext actor) => new(
        Generic<PolizaDetalle,PolizaDetalleDto,PolizaDetalleResponse>(db,actor),
        Generic<VwPolizaDetalle,PolizaDetalleDto,PolizaDetalleResponse>(db,actor),db,actor);

    private static PagedRequest Page(Dictionary<string,object> filters) => new()
    { Page=1,PageSize=2,SortLabel="PkidPoliza",SortDirection="Ascending",AdditionalFilters=filters };

    [DevelopmentSqlFact]
    public async Task GeneralPoliciesAreScopedBeforePagingAndClientFiltersCannotOverrideCompany()
    {
        await using var db=new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        var ids=await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdEmpresa_SIS=1").ToArrayAsync();
        Assert.True(ids.Length>2);
        var allowed=Headers(db,new(1,1,2026));
        var foreign=Headers(db,new(1,2,2026));
        var all=await foreign.GetAllAsync();
        Assert.True(all.Success,all.Message);
        Assert.DoesNotContain(all.Items,x=>ids.Contains(x.PkidPoliza));
        var blocked=await foreign.GetAllPaginadoAsync(Page(new() { ["PkidPoliza__in"]=ids }));
        Assert.True(blocked.Success,blocked.Message);
        Assert.Equal(0,blocked.TotalCount);
        Assert.Empty(blocked.Items);
        Assert.Equal("NOT_FOUND",(await foreign.GetByIdAsync(ids[0])).Code);
        var own=await allowed.GetAllPaginadoAsync(Page(new() { ["PkidPoliza__in"]=ids }));
        Assert.True(own.Success,own.Message);
        Assert.Equal(ids.Length,own.TotalCount);
        Assert.Equal(2,own.Items.Count());
        Assert.All(own.Items,x=>Assert.Contains(x.PkidPoliza,ids));
        Assert.Empty((await Headers(db,new(1,null,2026)).GetAllAsync()).Items);
    }

    [DevelopmentSqlFact]
    public async Task ArchivedFoliosResolveToTheSamePolicyAndInvalidReadContextIsControlled()
    {
        await using var db=new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        var id=await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO=3010").SingleAsync();
        var aliases=await db.Database.SqlQuery<int>($"SELECT PolizaOrigenId AS Value FROM CONTA.PolizaEtapa WHERE FKIdPoliza_CONTA={id}").ToArrayAsync();
        Assert.NotEmpty(aliases);
        var allowed=Headers(db,new(1,1,2026));
        var foreign=Headers(db,new(1,2,2026));
        foreach (var alias in aliases.Append(id))
        {
            var result=await allowed.GetByIdAsync(alias);
            Assert.True(result.Success,result.Message);
            Assert.Equal(id,result.Data!.PkidPoliza);
            Assert.Equal("NOT_FOUND",(await foreign.GetByIdAsync(alias)).Code);
            Assert.Equal("VALIDATION",(await Headers(db,new(1,null,2026)).GetByIdAsync(alias)).Code);
        }
        var detail=await db.PolizaDetalles.Where(x=>x.FkidPolizaConta==id).Select(x=>x.PkidPolizaDetalle).FirstAsync();
        Assert.Equal("VALIDATION",(await Details(db,new(1,null,2026)).GetByIdAsync(detail)).Code);
        foreach (var invalid in new[] { 0,-1 })
        {
            Assert.Equal("VALIDATION",(await allowed.GetByIdAsync(invalid)).Code);
            Assert.Equal("VALIDATION",(await Details(db,new(1,1,2026)).GetByIdAsync(invalid)).Code);
        }
    }

    [DevelopmentSqlFact]
    public async Task GeneralPolicyDetailsCannotBeReadByIdOrEnumeratedFromAnotherCompany()
    {
        await using var db=new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        var id=await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO=3010").SingleAsync();
        var lines=await db.PolizaDetalles.AsNoTracking().Where(x=>x.FkidPolizaConta==id && x.Activo).Select(x=>x.PkidPolizaDetalle).ToArrayAsync();
        var foreign=Details(db,new(1,2,2026));
        Assert.Equal("NOT_FOUND",(await foreign.GetByIdAsync(lines[0])).Code);
        Assert.DoesNotContain((await foreign.GetAllAsync()).Items,x=>x.FkidPolizaConta==id);
        var request=Page(new() { ["FkidPolizaConta"]=id,["PkidPolizaDetalle__in"]=lines });
        request.SortLabel="PkidPolizaDetalle";
        var blocked=await foreign.GetAllPaginadoAsync(request);
        Assert.True(blocked.Success,blocked.Message);
        Assert.Equal(0,blocked.TotalCount);
        Assert.Empty(blocked.Items);
        var own=await Details(db,new(1,1,2026)).GetAllPaginadoAsync(request);
        Assert.True(own.Success,own.Message);
        Assert.Equal(lines.Length,own.TotalCount);
        Assert.Equal(2,own.Items.Count());
        Assert.All(own.Items,x=>Assert.Equal(id,x.FkidPolizaConta));
        Assert.Empty((await Details(db,new(1,null,2026)).GetAllAsync()).Items);
    }
}
