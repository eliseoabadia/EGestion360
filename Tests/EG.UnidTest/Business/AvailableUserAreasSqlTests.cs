using System.Security.Claims;
using EG.Business.Services.General;
using EG.Domain.Interfaces;
using EG.Infrastructure;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;

namespace EG.UnidTest.Business;

public sealed class AvailableUserAreasSqlTests
{
    [DevelopmentSqlFact]
    [Trait("Category", "DevelopmentSql")]
    public async Task ExistingSuperAdminSeesActiveCatalogWithoutCreatingAssignments()
    {
        await using var db = CreateContext();
        var before = await db.PersonaAreas.CountAsync();
        var expected = await db.Areas.CountAsync(x => x.Activo);
        var service = new UsuarioAreaOperationsService(new Repository<VwUsuarioPersonaArea>(db), db, new Actor(true));

        var result = await service.GetAllAsync(-1);

        Assert.True(result.Success, result.Message);
        Assert.Equal(expected, result.TotalCount);
        Assert.NotEmpty(result.Items);
        Assert.All(result.Items, x => { Assert.True(x.Activo); Assert.Null(x.PkidPersonaArea); });
        Assert.Equal(before, await db.PersonaAreas.CountAsync());
    }

    [DevelopmentSqlFact]
    [Trait("Category", "DevelopmentSql")]
    public async Task UnassignedOrdinaryActorDoesNotReceiveAdministrativeCatalog()
    {
        await using var db = CreateContext();
        var service = new UsuarioAreaOperationsService(new Repository<VwUsuarioPersonaArea>(db), db, new Actor(false));
        var result = await service.GetAllAsync(-1);
        Assert.True(result.Success, result.Message);
        Assert.Empty(result.Items);
    }

    [DevelopmentSqlFact]
    [Trait("Category", "DevelopmentSql")]
    public async Task AdministratorCannotApplyItsCatalogToAnotherUserId()
    {
        await using var db = CreateContext();
        var service = new UsuarioAreaOperationsService(new Repository<VwUsuarioPersonaArea>(db), db, new Actor(true));
        var result = await service.GetAllAsync(-2);
        Assert.True(result.Success, result.Message);
        Assert.Empty(result.Items);
    }

    private static EGestionContext CreateContext() => new(new DbContextOptionsBuilder<EGestionContext>()
        .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")
            ?? "Server=.;Database=GestionEmpresarial;Integrated Security=True;TrustServerCertificate=True").Options);

    [DevelopmentSqlFact]
    [Trait("Category", "DevelopmentSql")]
    public async Task DirectSalidaCreateRejectsUnassignedOrdinaryActorWithoutWriting()
    {
        await using var db = CreateContext();
        var year = await db.Anios.AsNoTracking().FirstAsync(x => x.Activo && x.Clave == 2026);
        var area = await db.Areas.Where(x => x.Activo && x.PkidArea > 0).Select(x => x.PkidArea).FirstAsync();
        var before = await db.SolicitudSalida.CountAsync();
        var service = new EG.Business.Services.Almacen.SolicitudSalidaOperationsService(null!, null!, db, new Actor(false));
        var result = await service.CreateAsync(new EG.Domain.DTOs.Responses.Almacen.SolicitudSalidaResponse
        {
            FkidAnioSis = year.PkidAnio, FkidAreaSolicitaSis = area, FkidAreaEntregaSis = area,
            Solicitante = "Prueba sin acceso", Justificacion = "No debe guardarse",
            FechaSolicitud = new DateTime(2026, 12, 3)
        }, -1);
        Assert.False(result.Success);
        Assert.True(result.Code == "AREA_FORBIDDEN", result.Message);
        Assert.Equal(before, await db.SolicitudSalida.CountAsync());
        Assert.Empty(db.ChangeTracker.Entries());
    }

    [DevelopmentSqlFact]
    [Trait("Category", "DevelopmentSql")]
    public async Task StockValueReflectsRemainingQuantityAfterDelivery()
    {
        await using var db = CreateContext();
        var year = await db.Anios.AsNoTracking().FirstAsync(x => x.Activo && x.Clave == 2026);
        var service = new EG.Business.Services.Almacen.AlmacenOperationsService(null!, null!, db, new Actor(true));
        var request = new EG.Common.GenericModel.PagedRequest
        {
            Page = 1, PageSize = 100, Filtro = "MO00001", SortLabel = "TipoBienDescripcion",
            AdditionalFilters = new() { ["FkidAnioSis"] = year.PkidAnio, ["VistaExistencias"] = true }
        };
        var result = await service.GetAllPaginadoAsync(request);
        Assert.True(result.Success, result.Message);
        var depleted = Assert.Single(result.Items);
        Assert.Equal(0m, depleted.Cantidad);
        Assert.Equal(0m, depleted.Costo);
        Assert.Equal("Sin existencia", depleted.EstadoExistencia);
        request.Filtro = "MO00482";
        result = await service.GetAllPaginadoAsync(request);
        Assert.True(result.Success, result.Message);
        var remaining = Assert.Single(result.Items);
        Assert.Equal(40m, remaining.Cantidad);
        Assert.Equal(400m, remaining.Costo);
        Assert.Equal(10m, remaining.CostoUnitario);
    }

    private sealed class Actor(bool administrator) : IUserContextService
    {
        public int GetCurrentUserId() => -1;
        public int? TryGetCurrentUserId() => -1;
        public int GetCurrentEmpresaId() => 1;
        public int? TryGetCurrentEmpresaId() => 1;
        public int GetCurrentAnioPresupuestalId() => 2026;
        public int? TryGetCurrentAnioPresupuestalId() => 2026;
        public ClaimsPrincipal GetUserPrincipal() => new(new ClaimsIdentity(administrator
            ? [new Claim(ClaimTypes.Role, EG.Common.Security.SystemRoles.SuperAdmin)] : [], "Test"));
    }
}
