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
        List<int> orders, List<int> receipts, List<int> exits, List<int> assets)
    {
        var result = new List<PolizaHistoryDocumentLine>();
        void Add<T>(IEnumerable<T> rows, Func<T,string> document, Func<T,int> line)
        {
            foreach (var row in rows.OrderBy(line)) result.Add(new(document(row), line(row), Fields(row!)));
        }
        Add(await db.VwRequisicionDetalles.AsNoTracking().Where(x => x.FkidEmpresaSis == company && roots.Contains(x.FkidRequisicionOrco)).ToListAsync(),
            x => $"Requisición: {x.RequisicionDescripcion}", x => x.PkidRequisicionDetalle);
        Add(await db.RequisicionPartida.AsNoTracking().Include(x => x.FkidPartidaContaNavigation).Include(x => x.FkidEgresoAutorizadoPresNavigation)
            .Where(x => x.FkidEmpresaSis == company && roots.Contains(x.FkidRequisicionOrco)).ToListAsync(),
            x => $"Partidas de la requisición {x.FkidRequisicionOrco}: {x.FkidPartidaContaNavigation.Clave} {x.FkidPartidaContaNavigation.Descripcion} — presupuesto de origen: {x.FkidEgresoAutorizadoPresNavigation?.Descripcion ?? "Sin dato"}", x => x.PkidRequisicionPartida);
        Add(await db.VwCotizacionDetalles.AsNoTracking().Where(x => roots.Contains(x.FkidRequisicionOrco)).ToListAsync(),
            x => $"Cotización {x.FkidCotizacionOrco}: {x.ProveedorNombre}", x => x.PkidCotizacionDetalle);
        Add(await db.VwSolicitudSuficienciaDetalles.AsNoTracking().Where(x => x.FkidEmpresaSis == company && requests.Contains(x.FkidSolicitudSuficienciaPres)).ToListAsync(),
            x => $"Solicitud de suficiencia {x.FkidSolicitudSuficienciaPres}", x => x.PkidSolicitudSuficienciaDetalle);
        Add(await db.VwAutorizacionSuficienciaDetalles.AsNoTracking().Where(x => x.FkidEmpresaSis == company && authorizations.Contains(x.FkidAutorizacionSuficienciaPres)).ToListAsync(),
            x => $"Autorización de suficiencia {x.FkidAutorizacionSuficienciaPres}", x => x.PkidAutorizacionSuficienciaDetalle);
        Add(await db.VwContratoDetalles.AsNoTracking().Where(x => x.FkidEmpresaSis == company && contracts.Contains(x.FkidContratoPres)).ToListAsync(),
            x => $"Compromiso: {x.NumeroContrato}", x => x.PkidContratoDetalle);
        Add(await db.VwOrdenCompraDetalles.AsNoTracking().Where(x => orders.Contains(x.FkidOrdenCompraOrco)).ToListAsync(),
            x => $"Orden de compra: {x.NumeroOrdenCompra}", x => x.PkidOrdenCompraDetalle);
        // Cantidad is CURRENT stock, not the original received quantity. Label it explicitly.
        Add(await db.Almacens.AsNoTracking().Include(x => x.FkidTipoBienAlmaNavigation)
            .Where(x => x.FkidEmpresaSis == company && receipts.Contains(x.PkidAlmacen)).ToListAsync(),
            x => $"Ingreso a almacén: {x.Clave} — {x.FkidTipoBienAlmaNavigation?.Descripcion}", x => x.PkidAlmacen);
        Add(await db.VwDetalleSolicitudSalida.AsNoTracking().Where(x => exits.Contains(x.FkidSolicitudSalidaAlma)).ToListAsync(),
            x => $"Salida de almacén: {x.SolicitudFolio}", x => x.PkidDetalleSolicitudSalida);
        Add(await db.VwFacturaDetalles.AsNoTracking().Where(x => x.FkidEmpresaSis == company && contracts.Contains(x.FkidContratoPres)).ToListAsync(),
            x => $"Factura: {x.NumFactura}", x => x.PkidFacturaDetalle);
        var clcs = db.Clcs.Where(x => x.FkidEmpresaSis == company && contracts.Contains(x.FkidContratoPres));
        Add(await db.Clcdetalles.AsNoTracking().Include(x => x.FkidClcPresNavigation).Include(x => x.FkidPartidaContaNavigation)
            .Where(x => x.FkidEmpresaSis == company && clcs.Any(c => c.PkidClc == x.FkidClcPres)).ToListAsync(),
            x => $"CLC: {x.FkidClcPresNavigation.NumClc} — partida {x.FkidPartidaContaNavigation.Clave} {x.FkidPartidaContaNavigation.Descripcion}", x => x.PkidClcdetalle);
        Add(await db.Clcfacturas.AsNoTracking().Include(x => x.FkidClcPresNavigation).Include(x => x.FkidFacturaPresNavigation)
            .Where(x => x.FkidEmpresaSis == company && clcs.Any(c => c.PkidClc == x.FkidClcPres)).ToListAsync(),
            x => $"Aplicación de CLC: {x.FkidClcPresNavigation.NumClc} — factura {x.FkidFacturaPresNavigation.NumFactura}, renglón {x.FkidFacturaDetallePres}", x => x.PkidClcfactura);
        var cheques = db.Cheques.Where(x => x.FkidEmpresaSis == company && clcs.Any(c => c.PkidClc == x.FkidClcPres));
        Add(await cheques.AsNoTracking().ToListAsync(), x => $"Registro de cheque: {x.NumeroCheque}", x => x.PkidCheque);
        Add(await db.ChequePartidas.AsNoTracking().Include(x => x.FkidChequePresNavigation).Include(x => x.FkidPartidaContaNavigation)
            .Where(x => x.FkidEmpresaSis == company && cheques.Any(c => c.PkidCheque == x.FkidChequePres)).ToListAsync(),
            x => $"Cheque: {x.FkidChequePresNavigation.NumeroCheque} — partida {x.FkidPartidaContaNavigation.Clave} {x.FkidPartidaContaNavigation.Descripcion}", x => x.PkidChequePartida);
        Add(await db.Biens.AsNoTracking().Where(x => x.FkidEmpresaSis == company && assets.Contains(x.PkidBien)).ToListAsync(),
            x => $"Bien patrimonial: {x.Clave}", x => x.PkidBien);
        Add(await db.VwResguardoDetalles.AsNoTracking().Where(x => x.FkidEmpresaSis == company && assets.Contains(x.FkidBienAlma)).ToListAsync(),
            x => $"Resguardo: {x.Folio}", x => x.PkidResguardoDetalle);
        var amendments = db.EgreAdecuacions.Where(x => x.FkidEmpresaSis == company && x.FkidPolizaConta == poliza);
        Add(await db.VwEgresoAdecuacionDetalles.AsNoTracking().Where(x => x.FkidEmpresaSis == company && amendments.Any(a => a.PkidEgreAdecuacion == x.FkidEgreAdecuacionPres)).ToListAsync(),
            x => $"Adecuación presupuestal: {x.EgreAdecuacionClave}", x => x.PkidEgreAdecuacionDetalle);
        return result;
    }

    // These source views contain business columns and descriptions. Skip navigation properties and
    // duplicated technical IDs/audit columns; retain every business value, including zero and null.
    private static IReadOnlyList<PolizaHistoryField> Fields(object row) => row.GetType().GetProperties()
        .Where(p => !p.Name.StartsWith("Fkid") && !p.Name.StartsWith("Pkid") &&
            p.Name is not ("FechaCreacion" or "UsuarioCreacion" or "FechaModificacion" or "UsuarioModificacion") &&
            IsScalar(Nullable.GetUnderlyingType(p.PropertyType) ?? p.PropertyType))
        .Select(p => new PolizaHistoryField(row is EG.Infraestructure.Models.Almacen && p.Name == "Cantidad" ? "Existencia actual" : Caption(p.Name), Format(p.GetValue(row))))
        .ToList();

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
