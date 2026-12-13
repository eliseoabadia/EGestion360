using EG.Business.Services;
using EG.Business.Services.ConteoCiclico;
using EG.Business.Services.Patrimonio;
using EG.Domain.DTOs.Requests.ConteoCiclico;
using EG.Domain.DTOs.Responses.ConteoCiclico;
using EG.Domain.DTOs.Responses.Patrimonio;
using EG.Infrastructure;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;

namespace EG.UnidTest.Business;

[Collection(PolizaUnicaSqlCollection.Name)]
public sealed class ConteoResguardoPositiveSqlTests
{
    [DevelopmentSqlFact]
    public async Task CountLifecycleAndCustodyAssignmentReturnParticipateInCallerRollback()
    {
        await using var db=new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(
            Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        Mapster.TypeAdapterConfig.GlobalSettings.Scan(typeof(EG.Business.Mapping.General.EmpresaMappingProfile).Assembly);
        await using var rollback=await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable);
        var token="CC-"+Guid.NewGuid().ToString("N")[..12];
        try
        {
            var template=await db.PeriodoConteos.AsNoTracking().SingleAsync(x=>x.CodigoPeriodo=="HP261208-CC01");
            var user=await db.Usuarios.AsNoTracking().Include(x=>x.FkidPersonaNomNavigation)
                .SingleAsync(x=>x.PkIdUsuario==template.FkidResponsableSis && x.Activo && x.FkidPersonaNomNavigation.Activo);
            Assert.NotNull(user.FkidPersonaNom);
            var actor=new FixedUserContext(user.PkIdUsuario,1,2026);
            var service=new PeriodoConteoOperationsService(
                new GenericService<PeriodoConteo,PeriodoConteoDto,PeriodoConteoResponse>(new Repository<PeriodoConteo>(db),actor),
                new GenericService<VwPeriodoConteo,PeriodoConteoDto,PeriodoConteoResponse>(new Repository<VwPeriodoConteo>(db),actor),db);
            var pending=await db.EstatusPeriodos.Where(x=>x.Activo && x.Nombre=="Pendiente").Select(x=>x.PkidEstatusPeriodo).SingleAsync();
            var dto=new PeriodoConteoDto { CodigoPeriodo=token,Nombre="Conteo de prueba reversible",Descripcion=token,
                FkidSucursalSis=template.FkidSucursalSis,FkidTipoConteoAlma=template.FkidTipoConteoAlma,FkidEstatusAlma=pending,
                FechaInicio=DateOnly.FromDateTime(DateTime.Today),FechaFin=DateOnly.FromDateTime(DateTime.Today),
                MaximoConteosPorArticulo=1,FkidResponsableSis=user.PkIdUsuario,Activo=true };
            var created=await service.CreateAsync(dto,user.PkIdUsuario);
            Assert.NotNull(created);
            var periodId=created.PkidPeriodoConteo;
            var source=await db.Biens.AsNoTracking().FirstAsync(x=>x.Activo && x.FkidEmpresaSis==1);
            var asset=(Bien)db.Entry(source).CurrentValues.Clone().ToObject();
            asset.PkidBien=0; asset.Clave=token; asset.Serie=token; asset.Resguardo=null; asset.ResguardoAnterior=null;
            asset.EstaResguardado=false; asset.FechaResguardado=null; asset.FechaCreacion=DateTime.Now; asset.UsuarioCreacion=user.PkIdUsuario;
            db.Biens.Add(asset); await db.SaveChangesAsync();
            var count=new Conteo { FkidPeriodoConteoAlma=periodId,FkidTipoBienAlma=asset.FkidTipoBienAlma,
                CantidadInventario=1,Descripcion=token,FechaInicio=DateTime.Now,Activo=true,UsuarioCreacion=user.PkIdUsuario };
            db.Conteos.Add(count); await db.SaveChangesAsync();
            await service.IniciarAsync(periodId,user.PkIdUsuario);
            var missing=await Assert.ThrowsAsync<InvalidOperationException>(()=>service.CompletarAsync(periodId,user.PkIdUsuario));
            Assert.Contains("sin lecturas",missing.Message);
            Assert.Same(rollback,db.Database.CurrentTransaction);
            // The scan is a persisted fixture. Scanner identity/validation is
            // tested separately; lifecycle below uses the real business service.
            db.ConteoDetalleEscaneos.Add(new ConteoDetalleEscaneo { FkidConteoAlma=count.PkidConteo,
                FkidPersonaNom=user.FkidPersonaNom.Value,FkidTipoBienAlma=asset.FkidTipoBienAlma,FkidBienAlma=asset.PkidBien,
                CodigoBarras=asset.Clave,FechaEscaneo=DateTime.Now,Activo=true,UsuarioCreacion=user.PkIdUsuario });
            await db.SaveChangesAsync();
            await service.CompletarAsync(periodId,user.PkIdUsuario);
            var closed=await service.CerrarAsync(periodId,user.PkIdUsuario);
            Assert.NotNull(closed.FechaCierre);
            var saved=await db.PeriodoConteos.AsNoTracking().SingleAsync(x=>x.PkidPeriodoConteo==periodId);
            Assert.Equal(1,saved.ArticulosConcluidos); Assert.Equal(0,saved.ArticulosConDiferencia);
            var custody=new Resguardo { FkidEmpresaSis=1,FkidAreaSis=asset.FkidAreaSis,Responsable=user.FkidPersonaNomNavigation.Nombre,
                Folio=token,Fecha=DateOnly.FromDateTime(DateTime.Today),Observaciones=token,Activo=true,
                FechaCreacion=DateTime.Now,UsuarioCreacion=user.PkIdUsuario };
            db.Resguardos.Add(custody); await db.SaveChangesAsync();
            var custodyService=new ResguardoDetalleOperationsService(null!,
                new GenericService<VwResguardoDetalle,EG.Domain.DTOs.Requests.Patrimonio.ResguardoDetalleDto,ResguardoDetalleResponse>(new Repository<VwResguardoDetalle>(db),actor),db,actor);
            var assigned=await custodyService.CreateAsync(new() { FkidResguardoAlma=custody.PkidResguardo,FkidBienAlma=asset.PkidBien,Observaciones=token },user.PkIdUsuario);
            Assert.True(assigned.Success,assigned.Message);
            Assert.True((await db.Biens.AsNoTracking().SingleAsync(x=>x.PkidBien==asset.PkidBien)).EstaResguardado);
            var returned=await custodyService.DeleteAsync(assigned.Data!.PkidResguardoDetalle);
            Assert.True(returned.Success,returned.Message);
            var returnedAsset=await db.Biens.AsNoTracking().SingleAsync(x=>x.PkidBien==asset.PkidBien);
            Assert.False(returnedAsset.EstaResguardado); Assert.Null(returnedAsset.Resguardo);
            var events=await db.ResguardoMovimientos.AsNoTracking().Where(x=>x.FkidBienAlma==asset.PkidBien).OrderBy(x=>x.PkidResguardoMovimiento).ToListAsync();
            Assert.Equal(new[]{"ASIGNACION","DEVOLUCION"},events.Select(x=>x.TipoMovimiento));
            Assert.All(events,x=>Assert.Equal(user.PkIdUsuario,x.UsuarioCreacion));
            Assert.Equal("NOT_FOUND",(await custodyService.DeleteAsync(assigned.Data.PkidResguardoDetalle)).Code);
            Assert.Equal(2,await db.ResguardoMovimientos.CountAsync(x=>x.FkidBienAlma==asset.PkidBien));
            Assert.Same(rollback,db.Database.CurrentTransaction);
        }
        finally { await rollback.RollbackAsync(); }
        db.ChangeTracker.Clear();
        Assert.False(await db.PeriodoConteos.AnyAsync(x=>x.CodigoPeriodo==token));
        Assert.False(await db.Biens.AnyAsync(x=>x.Clave==token));
        Assert.False(await db.Resguardos.AnyAsync(x=>x.Folio==token));
    }
}
