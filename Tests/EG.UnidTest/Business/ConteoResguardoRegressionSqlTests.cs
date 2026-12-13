using EG.Business.Services.ConteoCiclico;
using EG.Business.Services.Patrimonio;
using EG.Domain.DTOs.Requests.ConteoCiclico;
using EG.Domain.DTOs.Responses.Patrimonio;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;
using System.Text.Json;

namespace EG.UnidTest.Business;

[Collection(PolizaUnicaSqlCollection.Name)]
public sealed class ConteoResguardoRegressionSqlTests
{
    private static EGestionContext Open() => new(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(
        Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);

    [DevelopmentSqlFact]
    public async Task ClosedCountCannotBeEditedOrDeletedAndPreservesAudit()
    {
        await using var db=Open();
        await using var rollback=await db.Database.BeginTransactionAsync();
        try
        {
            var period=await db.PeriodoConteos.AsNoTracking().SingleAsync(x=>x.CodigoPeriodo=="HP261208-CC01" && x.Activo);
            var status=await db.EstatusPeriodos.AsNoTracking().SingleAsync(x=>x.PkidEstatusPeriodo==period.FkidEstatusAlma);
            Assert.Equal("Cerrado",status.Nombre,StringComparer.OrdinalIgnoreCase);
            var before=JsonSerializer.Serialize(period);
            var counts=await db.Conteos.AsNoTracking().Where(x=>x.FkidPeriodoConteoAlma==period.PkidPeriodoConteo)
                .OrderBy(x=>x.PkidConteo).ToListAsync();
            var countSnapshot=JsonSerializer.Serialize(counts);
            var service=new PeriodoConteoOperationsService(null!,null!,db);
            var dto=Mapster.TypeAdapter.Adapt<PeriodoConteoDto>(period);
            dto.Nombre="Edicion que debe rechazarse";
            var edit=await Assert.ThrowsAsync<InvalidOperationException>(()=>service.UpdateAsync(period.PkidPeriodoConteo,dto,1));
            Assert.Contains("Pendiente",edit.Message);
            var delete=await Assert.ThrowsAsync<InvalidOperationException>(()=>service.DeleteAsync(period.PkidPeriodoConteo));
            Assert.Contains("Pendiente",delete.Message);
            Assert.Equal(before,JsonSerializer.Serialize(await db.PeriodoConteos.AsNoTracking().SingleAsync(x=>x.PkidPeriodoConteo==period.PkidPeriodoConteo)));
            Assert.Equal(countSnapshot,JsonSerializer.Serialize(await db.Conteos.AsNoTracking().Where(x=>x.FkidPeriodoConteoAlma==period.PkidPeriodoConteo).OrderBy(x=>x.PkidConteo).ToListAsync()));
        }
        finally { await rollback.RollbackAsync(); }
    }

    [DevelopmentSqlFact]
    public async Task ReversedInactiveAssetCannotBeAssignedAgainAndCustodyHistoryIsPreserved()
    {
        await using var db=Open();
        await using var rollback=await db.Database.BeginTransactionAsync();
        try
        {
            var asset=await db.Biens.AsNoTracking().SingleAsync(x=>x.PkidBien==19296);
            Assert.False(asset.Activo);
            var header=await db.Resguardos.AsNoTracking().FirstAsync(x=>x.Activo && x.FkidEmpresaSis==1 && x.Fecha.Year==2026);
            var history=await db.ResguardoMovimientos.AsNoTracking().Where(x=>x.FkidBienAlma==asset.PkidBien).OrderBy(x=>x.PkidResguardoMovimiento).ToListAsync();
            Assert.Contains(history,x=>x.TipoMovimiento=="ASIGNACION");
            Assert.Contains(history,x=>x.TipoMovimiento=="DEVOLUCION");
            var snapshot=JsonSerializer.Serialize(history);
            var assignments=await db.ResguardoDetalles.CountAsync();
            var service=new ResguardoDetalleOperationsService(null!,null!,db,new FixedUserContext(1,1,2026));
            var rejected=await service.CreateAsync(new ResguardoDetalleResponse { FkidBienAlma=asset.PkidBien,FkidResguardoAlma=header.PkidResguardo },1);
            Assert.False(rejected.Success);
            Assert.Equal("NOT_FOUND",rejected.Code);
            Assert.Equal(assignments,await db.ResguardoDetalles.CountAsync());
            Assert.Equal(snapshot,JsonSerializer.Serialize(await db.ResguardoMovimientos.AsNoTracking().Where(x=>x.FkidBienAlma==asset.PkidBien).OrderBy(x=>x.PkidResguardoMovimiento).ToListAsync()));
            Assert.False((await db.Biens.AsNoTracking().SingleAsync(x=>x.PkidBien==asset.PkidBien)).Activo);
        }
        finally { await rollback.RollbackAsync(); }
    }
}
