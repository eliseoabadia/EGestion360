using EG.Business.Services;
using EG.Business.Services.Almacen;
using EG.Business.Services.Patrimonio;
using EG.Business.Services.Adquisicion;
using EG.Domain.DTOs.Requests.Almacen;
using EG.Domain.DTOs.Responses.Almacen;
using EG.Infrastructure;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;

namespace EG.UnidTest.Business;

public sealed class ReceiptStatusSqlTests
{
    [DevelopmentSqlFact]
    public async Task PartialAndCompleteReceiptsPersistTheirStatusAndRejectExtraReceiptsInsideRollback()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>().UseSqlServer(
            Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        Mapster.TypeAdapterConfig.GlobalSettings.Scan(typeof(EG.Business.Mapping.General.EmpresaMappingProfile).Assembly);
        var actor = new FixedUserContext(1, 1, 2026);
        var service = new AlmacenOperationsService(new GenericService<Almacen, AlmacenDto, AlmacenResponse>(new Repository<Almacen>(db), actor),
            new GenericService<VwAlmacen, AlmacenDto, AlmacenResponse>(new Repository<VwAlmacen>(db), actor), db, actor);
        await using var rollback = await db.Database.BeginTransactionAsync();
        try
        {
            // Own temporary documents retain valid adjudication relationships.
            // Original purchase, inventory and accounting data are unchanged.
            var source = await db.OrdenCompras.AsNoTracking().SingleAsync(x => x.PkidOrdenCompra == 2014);
            var order = (OrdenCompra)db.Entry(source).CurrentValues.ToObject();
            order.PkidOrdenCompra = 0; order.RowVersion = null!; order.FkidPolizaConta = null;
            order.NumeroOrdenCompra = "DEVREC-" + Guid.NewGuid().ToString("N");
            order.FkidEstatusOrdenCompraOrco = 2; order.FechaCreacion = DateTime.Now;
            db.OrdenCompras.Add(order); await db.SaveChangesAsync();
            var sourceLine = await db.OrdenCompraDetalles.AsNoTracking().SingleAsync(x => x.PkidOrdenCompraDetalle == 2014);
            var line = (OrdenCompraDetalle)db.Entry(sourceLine).CurrentValues.ToObject();
            line.PkidOrdenCompraDetalle = 0; line.FkidOrdenCompraOrco = order.PkidOrdenCompra;
            line.CantidadRecibida = 0; line.CantidadSolicitada = 1;
            db.OrdenCompraDetalles.Add(line); await db.SaveChangesAsync();
            var entries = await db.Almacens.CountAsync();
            var ledgers = await db.Polizas.CountAsync();
            AlmacenResponse Receipt(decimal quantity) => new()
            {
                FkidEmpresaSis = 1, FkidAnioSis = 2026, FkidDetalleOrdenCompraOrco = line.PkidOrdenCompraDetalle,
                FkidTipoBienAlma = line.FkidTipoBienAlma, FkidUnidadesAlma = line.FkidUnidadesAlma,
                Cantidad = quantity, CostoUnitario = line.PrecioUnitario, FechaEntrada = new DateTime(2026,12,5), AplicaAlmacen = true
            };
            var partial = await service.CreateAsync(Receipt(.4m), 1);
            Assert.True(partial.Success, partial.Code + ": " + partial.Message);
            Assert.Equal(3, await Status());
            var total = await service.CreateAsync(Receipt(.6m), 1);
            Assert.True(total.Success, total.Code + ": " + total.Message);
            Assert.Equal(4, await Status());
            Assert.Equal(1m, await db.OrdenCompraDetalles.AsNoTracking().Where(x => x.PkidOrdenCompraDetalle == line.PkidOrdenCompraDetalle).Select(x => x.CantidadRecibida).SingleAsync());
            Assert.Equal("OVER_RECEIPT", (await service.CreateAsync(Receipt(.1m),1)).Code);
            Assert.Equal(entries + 2, await db.Almacens.CountAsync());
            Assert.Equal(ledgers, await db.Polizas.CountAsync());
            var foreign = new BienOperationsService(null!, null!, db, new FixedUserContext(1,2,2026));
            Assert.False((await foreign.RegistrarRecepcionAsync(line.PkidOrdenCompraDetalle,1,1)).Success);
            await db.OrdenCompras.Where(x => x.PkidOrdenCompra == order.PkidOrdenCompra).ExecuteUpdateAsync(s => s.SetProperty(x => x.FkidEstatusOrdenCompraOrco,5));
            Assert.Equal("INVALID_ORDER", (await service.CreateAsync(Receipt(.1m),1)).Code);
            Assert.False((await new BienOperationsService(null!,null!,db,actor).RegistrarRecepcionAsync(line.PkidOrdenCompraDetalle,1,1)).Success);
            Assert.Equal(5, await Status());
            Assert.Equal(entries + 2, await db.Almacens.CountAsync());
            async Task<int> Status() => await db.OrdenCompras.AsNoTracking().Where(x => x.PkidOrdenCompra == order.PkidOrdenCompra).Select(x => x.FkidEstatusOrdenCompraOrco).SingleAsync();
        }
        finally { await rollback.RollbackAsync(); }
        var journey = await RequisitionJourneyReader.ReadAsync(db,2010,1,2026);
        Assert.True(Assert.Single(journey.Steps,x => x.Label == "Compromiso").Recorded);
    }
}
