using System.Globalization;
using System.Text.RegularExpressions;
using EG.Infraestructure.Models;
using Microsoft.EntityFrameworkCore;

namespace EG.Business.Services.Contabilidad;

/// <summary>Individual source rows, with their persisted business fields; never aggregates articles or months.</summary>
internal static class PolizaHistoryDocumentReader
{
    public static async Task<IReadOnlyList<PolizaHistoryDocumentLine>> ReadAsync(EGestionContext db, int company,
        int poliza, List<int> roots, List<int> requests, List<int> authorizations, List<int> contracts,
        List<int> orders, List<int> receipts, List<int> exits, List<int> assets,
        IReadOnlyList<ResguardoMovimiento> custodyMovements, CancellationToken cancellationToken = default)
    {
        cancellationToken.ThrowIfCancellationRequested();
        var result = new List<PolizaHistoryDocumentLine>();
        void Add<T>(IEnumerable<T> rows, Func<T,string> document, Func<T,int> line)
        {
            foreach (var row in rows.OrderBy(line)) result.Add(new(document(row), line(row), Fields(row!)));
        }
        // Operational views intentionally hide cancelled parents. An accounting
        // history must read the persisted headers and lines, including reversals.
        Add(await db.Requisicions.AsNoTracking().Where(x => x.FkidEmpresaSis == company && roots.Contains(x.PkidRequisicion)).ToListAsync(cancellationToken),
            x => $"Cabecera de requisición: {x.Descripcion}", x => x.PkidRequisicion);
        Add(await db.Cotizacions.AsNoTracking().Include(x => x.FkidProveedorSisNavigation).Where(x => roots.Contains(x.FkidRequisicionOrco)).ToListAsync(cancellationToken),
            x => $"Cabecera de cotización {x.PkidCotizacion}: {x.FkidProveedorSisNavigation.Nombre}", x => x.PkidCotizacion);
        Add(await db.SolicitudSuficiencia.AsNoTracking().Where(x => x.FkidEmpresaSis == company && requests.Contains(x.PkidSolicitudSuficiencia)).ToListAsync(cancellationToken),
            x => $"Cabecera de suficiencia {x.PkidSolicitudSuficiencia}", x => x.PkidSolicitudSuficiencia);
        Add(await db.AutorizacionSuficiencia.AsNoTracking().Where(x => x.FkidEmpresaSis == company && authorizations.Contains(x.PkidAutorizacionSuficiencia)).ToListAsync(cancellationToken),
            x => $"Cabecera de autorización de suficiencia {x.PkidAutorizacionSuficiencia}", x => x.PkidAutorizacionSuficiencia);
        Add(await db.Contratos1.AsNoTracking().Where(x => x.FkidEmpresaSis == company && contracts.Contains(x.PkidContrato)).ToListAsync(cancellationToken),
            x => $"Cabecera de compromiso: {x.NumeroContrato}", x => x.PkidContrato);
        Add(await db.OrdenCompras.AsNoTracking().Where(x => x.FkidEmpresaSis == company && orders.Contains(x.PkidOrdenCompra)).ToListAsync(cancellationToken),
            x => $"Cabecera de orden de compra: {x.NumeroOrdenCompra}", x => x.PkidOrdenCompra);
        Add(await db.Facturas.AsNoTracking().Where(x => x.FkidEmpresaSis == company && contracts.Contains(x.FkidContratoPres)).ToListAsync(cancellationToken),
            x => $"Cabecera de factura: {x.NumFactura}", x => x.PkidFactura);
        Add(await db.Clcs.AsNoTracking().Where(x => x.FkidEmpresaSis == company && contracts.Contains(x.FkidContratoPres)).ToListAsync(cancellationToken),
            x => $"Cabecera de CLC: {x.NumClc}", x => x.PkidClc);
        Add(await db.RequisicionDetalles.AsNoTracking().Include(x => x.FkidRequisicionOrcoNavigation).Include(x => x.FkidTipoBienAlmaNavigation)
            .Where(x => x.FkidEmpresaSis == company && roots.Contains(x.FkidRequisicionOrco)).ToListAsync(cancellationToken),
            x => $"Requisición: {x.FkidRequisicionOrcoNavigation.Descripcion} — {x.FkidTipoBienAlmaNavigation.Descripcion}", x => x.PkidRequisicionDetalle);
        Add(await db.RequisicionPartida.AsNoTracking().Include(x => x.FkidPartidaContaNavigation).Include(x => x.FkidEgresoAutorizadoPresNavigation)
            .Where(x => x.FkidEmpresaSis == company && roots.Contains(x.FkidRequisicionOrco)).ToListAsync(cancellationToken),
            x => $"Partidas de la requisición {x.FkidRequisicionOrco}: {x.FkidPartidaContaNavigation.Clave} {x.FkidPartidaContaNavigation.Descripcion} — presupuesto de origen: {x.FkidEgresoAutorizadoPresNavigation?.Descripcion ?? "Sin dato"}", x => x.PkidRequisicionPartida);
        Add(await db.CotizacionDetalles.AsNoTracking().Include(x => x.FkidCotizacionOrcoNavigation).ThenInclude(x => x.FkidProveedorSisNavigation)
            .Where(x => roots.Contains(x.FkidCotizacionOrcoNavigation.FkidRequisicionOrco)).ToListAsync(cancellationToken),
            x => $"Cotización {x.FkidCotizacionOrco}: {x.FkidCotizacionOrcoNavigation.FkidProveedorSisNavigation.Nombre}", x => x.PkidCotizacionDetalle);
        Add(await db.SolicitudSuficienciaDetalles.AsNoTracking().Include(x => x.FkidPartidaContaNavigation).Where(x => x.FkidEmpresaSis == company && requests.Contains(x.FkidSolicitudSuficienciaPres)).ToListAsync(cancellationToken),
            x => $"Solicitud de suficiencia {x.FkidSolicitudSuficienciaPres} — partida {x.FkidPartidaContaNavigation.Clave} {x.FkidPartidaContaNavigation.Descripcion}", x => x.PkidSolicitudSuficienciaDetalle);
        Add(await db.AutorizacionSuficienciaDetalles.AsNoTracking().Include(x => x.FkidPartidaContaNavigation).Where(x => x.FkidEmpresaSis == company && authorizations.Contains(x.FkidAutorizacionSuficienciaPres)).ToListAsync(cancellationToken),
            x => $"Autorización de suficiencia {x.FkidAutorizacionSuficienciaPres} — partida {x.FkidPartidaContaNavigation.Clave} {x.FkidPartidaContaNavigation.Descripcion}", x => x.PkidAutorizacionSuficienciaDetalle);
        Add(await db.ContratoDetalles.AsNoTracking().Include(x => x.FkidContratoPresNavigation).Where(x => x.FkidEmpresaSis == company && contracts.Contains(x.FkidContratoPres)).ToListAsync(cancellationToken),
            x => $"Compromiso: {x.FkidContratoPresNavigation.NumeroContrato}", x => x.PkidContratoDetalle);
        Add(await db.OrdenCompraDetalles.AsNoTracking().Include(x => x.FkidOrdenCompraOrcoNavigation).Where(x => orders.Contains(x.FkidOrdenCompraOrco)).ToListAsync(cancellationToken),
            x => $"Orden de compra: {x.FkidOrdenCompraOrcoNavigation.NumeroOrdenCompra}", x => x.PkidOrdenCompraDetalle);
        // Cantidad is CURRENT stock, not the original received quantity. Label it explicitly.
        Add(await db.Almacens.AsNoTracking().Include(x => x.FkidTipoBienAlmaNavigation)
            .Where(x => x.FkidEmpresaSis == company && receipts.Contains(x.PkidAlmacen)).ToListAsync(cancellationToken),
            x => $"Ingreso a almacén: {x.Clave} — {x.FkidTipoBienAlmaNavigation?.Descripcion}", x => x.PkidAlmacen);
        Add(await db.DetalleSolicitudSalida.AsNoTracking().Include(x => x.FkidSolicitudSalidaAlmaNavigation).Include(x => x.FkidTipoBienAlmaNavigation)
            .Where(x => exits.Contains(x.FkidSolicitudSalidaAlma)).ToListAsync(cancellationToken),
            x => $"Salida de almacén: {x.FkidSolicitudSalidaAlmaNavigation.Folio} — {x.FkidTipoBienAlmaNavigation.Descripcion}", x => x.PkidDetalleSolicitudSalida);
        Add(await db.FacturaDetalles.AsNoTracking().Include(x => x.FkidFacturaPresNavigation)
            .Where(x => x.FkidEmpresaSis == company && contracts.Contains(x.FkidFacturaPresNavigation.FkidContratoPres)).ToListAsync(cancellationToken),
            x => $"Factura: {x.FkidFacturaPresNavigation.NumFactura}", x => x.PkidFacturaDetalle);
        var clcs = db.Clcs.Where(x => x.FkidEmpresaSis == company && contracts.Contains(x.FkidContratoPres));
        Add(await db.Clcdetalles.AsNoTracking().Include(x => x.FkidClcPresNavigation).Include(x => x.FkidPartidaContaNavigation)
            .Where(x => x.FkidEmpresaSis == company && clcs.Any(c => c.PkidClc == x.FkidClcPres)).ToListAsync(cancellationToken),
            x => $"CLC: {x.FkidClcPresNavigation.NumClc} — partida {x.FkidPartidaContaNavigation.Clave} {x.FkidPartidaContaNavigation.Descripcion}", x => x.PkidClcdetalle);
        Add(await db.Clcfacturas.AsNoTracking().Include(x => x.FkidClcPresNavigation).Include(x => x.FkidFacturaPresNavigation)
            .Where(x => x.FkidEmpresaSis == company && clcs.Any(c => c.PkidClc == x.FkidClcPres)).ToListAsync(cancellationToken),
            x => $"Aplicación de CLC: {x.FkidClcPresNavigation.NumClc} — factura {x.FkidFacturaPresNavigation.NumFactura}, renglón {x.FkidFacturaDetallePres}", x => x.PkidClcfactura);
        var cheques = db.Cheques.Where(x => x.FkidEmpresaSis == company && clcs.Any(c => c.PkidClc == x.FkidClcPres));
        Add(await cheques.AsNoTracking().ToListAsync(cancellationToken), x => $"Registro de cheque: {x.NumeroCheque}", x => x.PkidCheque);
        Add(await db.ChequePartidas.AsNoTracking().Include(x => x.FkidChequePresNavigation).Include(x => x.FkidPartidaContaNavigation)
            .Where(x => x.FkidEmpresaSis == company && cheques.Any(c => c.PkidCheque == x.FkidChequePres)).ToListAsync(cancellationToken),
            x => $"Cheque: {x.FkidChequePresNavigation.NumeroCheque} — partida {x.FkidPartidaContaNavigation.Clave} {x.FkidPartidaContaNavigation.Descripcion}", x => x.PkidChequePartida);
        Add(await db.Biens.AsNoTracking().Where(x => x.FkidEmpresaSis == company && assets.Contains(x.PkidBien)).ToListAsync(cancellationToken),
            x => $"Bien patrimonial: {x.Clave}", x => x.PkidBien);
        Add(await db.Bajas.AsNoTracking().Where(x => x.FkidEmpresaSis == company && assets.Contains(x.FkidBienAlma)).ToListAsync(cancellationToken),
            x => $"Baja patrimonial: {x.Folio}", x => x.PkidBaja);
        Add(await db.VwResguardoDetalles.AsNoTracking().Where(x => x.FkidEmpresaSis == company && assets.Contains(x.FkidBienAlma)).ToListAsync(cancellationToken),
            x => $"Resguardo: {x.Folio}", x => x.PkidResguardoDetalle);
        foreach (var movement in custodyMovements)
            result.Add(new($"Movimiento de resguardo: {movement.FkidBienAlmaNavigation.Clave}",
                movement.PkidResguardoMovimiento, Fields(movement).Concat(new[] {
                    new PolizaHistoryField("Resguardo de origen", movement.FkidResguardoOrigenAlmaNavigation?.Folio ?? "Sin resguardo de origen"),
                    new PolizaHistoryField("Resguardo de destino", movement.FkidResguardoDestinoAlmaNavigation?.Folio ?? "Sin resguardo de destino"),
                    new PolizaHistoryField("Usuario que registró", movement.UsuarioCreacion.ToString(CultureInfo.InvariantCulture))
                }).ToList()));
        var amendments = db.EgreAdecuacions.Where(x => x.FkidEmpresaSis == company && x.FkidPolizaConta == poliza);
        Add(await db.VwEgresoAdecuacionDetalles.AsNoTracking().Where(x => x.FkidEmpresaSis == company && amendments.Any(a => a.PkidEgreAdecuacion == x.FkidEgreAdecuacionPres)).ToListAsync(cancellationToken),
            x => $"Adecuación presupuestal: {x.EgreAdecuacionClave}", x => x.PkidEgreAdecuacionDetalle);
        return result;
    }

    internal static IQueryable<ResguardoMovimiento> ResguardoMovements(EGestionContext db, int company, List<int> assets) =>
        db.ResguardoMovimientos.AsNoTracking().Include(x => x.FkidBienAlmaNavigation)
            .Include(x => x.FkidResguardoOrigenAlmaNavigation).Include(x => x.FkidResguardoDestinoAlmaNavigation)
            .Where(x => assets.Contains(x.FkidBienAlma) && x.FkidBienAlmaNavigation.FkidEmpresaSis == company
                && (x.FkidResguardoOrigenAlma == null || x.FkidResguardoOrigenAlmaNavigation.FkidEmpresaSis == company)
                && (x.FkidResguardoDestinoAlma == null || x.FkidResguardoDestinoAlmaNavigation.FkidEmpresaSis == company));

    // These source views contain business columns and descriptions. Skip navigation properties and
    // duplicated technical IDs/audit columns; retain every business value, including zero and null.
    private static IReadOnlyList<PolizaHistoryField> Fields(object row)
    {
        var fields = row.GetType().GetProperties()
        .Where(p => !p.Name.StartsWith("Fkid") && !p.Name.StartsWith("Pkid") &&
            p.Name is not ("FechaCreacion" or "UsuarioCreacion" or "FechaModificacion" or "UsuarioModificacion") &&
            IsScalar(Nullable.GetUnderlyingType(p.PropertyType) ?? p.PropertyType))
        .Select(p => new PolizaHistoryField(row is EG.Infraestructure.Models.Almacen && p.Name == "Cantidad" ? "Existencia actual" : Caption(p.Name), Format(p.GetValue(row))))
        .ToList();
        if (row is RequisicionDetalle request && request.FkidTipoBienAlmaNavigation is not null)
            fields.Add(new("Artículo / bien", request.FkidTipoBienAlmaNavigation.Descripcion));
        return fields;
    }

    private static bool IsScalar(Type type) => type.IsPrimitive || type == typeof(string) || type == typeof(decimal)
        || type == typeof(DateTime) || type == typeof(DateOnly) || type == typeof(Guid);
    private static string Caption(string name) => name switch
    {
        "Iva" => "IVA (importe)", "PrecioUnitario" => "Precio unitario", "CostoUnitario" => "Costo unitario",
        "TipoBienDescripcion" => "Artículo / bien", "PartidaClaveNombre" => "Partida presupuestal",
        "Observaciones" => "Observaciones", "Descripcion" => "Descripción", "Activo" => "Registro activo",
        _ => Regex.Replace(name, "(?<=[a-z0-9])([A-Z])", " $1")
    };
    private static string Format(object? value) => value switch
    {
        null => "Sin dato", string s => string.IsNullOrWhiteSpace(s) ? "Sin dato" : s,
        bool b => b ? "Sí" : "No", decimal n => n.ToString("0.00##", CultureInfo.InvariantCulture),
        DateOnly d => d.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture),
        DateTime d => d.ToString("dd/MM/yyyy HH:mm", CultureInfo.InvariantCulture),
        _ => Convert.ToString(value, CultureInfo.InvariantCulture) ?? "Sin dato"
    };
}
