using EG.Domain.Interfaces;
using EG.Infraestructure.Models;
using Microsoft.EntityFrameworkCore;

namespace EG.Business.Services.Almacen;

public static class OrderReceiptWriter
{
    public static async Task ApplyAsync(EGestionContext context, IUserContextService userContext,
        int detailId, decimal delta, int actor, CancellationToken cancellationToken = default)
    {
        var orderId = await LockAsync(context, userContext, detailId, cancellationToken);
        var company = userContext.GetCurrentEmpresaId();
        var year = userContext.GetCurrentAnioPresupuestalId();
        var now = DateTime.Now;
        var order = context.OrdenCompras.Where(x => x.PkidOrdenCompra == orderId);
        var affected = await context.OrdenCompraDetalles.Where(detail =>
                detail.PkidOrdenCompraDetalle == detailId && detail.Activo &&
                detail.FkidOrdenCompraOrcoNavigation.Activo &&
                (detail.FkidOrdenCompraOrcoNavigation.FkidEstatusOrdenCompraOrco == 2 ||
                 detail.FkidOrdenCompraOrcoNavigation.FkidEstatusOrdenCompraOrco == 3 ||
                 detail.FkidOrdenCompraOrcoNavigation.FkidEstatusOrdenCompraOrco == 4) &&
                detail.FkidOrdenCompraOrcoNavigation.FkidEmpresaSis == company &&
                detail.FkidOrdenCompraOrcoNavigation.FkidRequisicionOrcoNavigation.FkidAnioSis == year &&
                detail.CantidadRecibida + delta >= 0 &&
                detail.CantidadRecibida + delta <= detail.CantidadSolicitada)
            .ExecuteUpdateAsync(setters => setters
                .SetProperty(detail => detail.CantidadRecibida, detail => detail.CantidadRecibida + delta)
                .SetProperty(detail => detail.FechaModificacion, now)
                .SetProperty(detail => detail.UsuarioModificacion, actor), cancellationToken);
        if (affected != 1)
            throw new InvalidOperationException(EG.Common.ApplicationText.Validation.ReceiptRejected);

        var lines = context.OrdenCompraDetalles.Where(x => x.FkidOrdenCompraOrco == orderId && x.Activo);
        var received = await lines.AnyAsync(x => x.CantidadRecibida > 0, cancellationToken);
        var pending = await lines.AnyAsync(x => x.CantidadRecibida < x.CantidadSolicitada, cancellationToken);
        var status = !received ? 2 : pending ? 3 : 4;
        await order.Where(x => x.FkidEstatusOrdenCompraOrco != status).ExecuteUpdateAsync(s => s
            .SetProperty(x => x.FkidEstatusOrdenCompraOrco, status)
            .SetProperty(x => x.FechaModificacion, now).SetProperty(x => x.UsuarioModificacion, actor), cancellationToken);
    }

    public static async Task<int> LockAsync(EGestionContext context, IUserContextService userContext,
        int detailId, CancellationToken cancellationToken = default)
    {
        if (context.Database.CurrentTransaction is null)
            throw new InvalidOperationException("La recepción requiere una transacción compartida con el movimiento.");
        var company = userContext.GetCurrentEmpresaId();
        var year = userContext.GetCurrentAnioPresupuestalId();
        var orderId = await context.OrdenCompraDetalles.Where(detail => detail.PkidOrdenCompraDetalle == detailId && detail.Activo)
            .Select(detail => detail.FkidOrdenCompraOrco).SingleOrDefaultAsync(cancellationToken);
        // Serialize receipts of different lines against the same header. The
        // harmless self assignment acquires the update lock through the EF model.
        var order = context.OrdenCompras.Where(x => x.PkidOrdenCompra == orderId && x.Activo && x.FkidEmpresaSis == company
            && x.FkidRequisicionOrcoNavigation.FkidAnioSis == year
            && (x.FkidEstatusOrdenCompraOrco == 2 || x.FkidEstatusOrdenCompraOrco == 3 || x.FkidEstatusOrdenCompraOrco == 4));
        if (await order.ExecuteUpdateAsync(s => s.SetProperty(x => x.FkidEstatusOrdenCompraOrco, x => x.FkidEstatusOrdenCompraOrco), cancellationToken) != 1)
            throw new InvalidOperationException(EG.Common.ApplicationText.Validation.ReceiptRejected);
        return orderId;
    }
}
