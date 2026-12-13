using EG.Infraestructure.Models;
using Microsoft.EntityFrameworkCore;

namespace EG.Business.Services.Contabilidad;

/// <summary>Reads explicit document relationships only. Shared accounts, providers and amounts are not links.</summary>
public static class PolizaHistoryReader
{
    private sealed class Link
    {
        public int PolizaId { get; set; }
        public int RequisitionId { get; set; }
    }

    public static async Task<PolizaHistory> ReadAsync(EGestionContext db, int id, int companyId, CancellationToken cancellationToken = default)
    {
        cancellationToken.ThrowIfCancellationRequested();
        if (id <= 0 || companyId <= 0) throw new ArgumentException("Selecciona una póliza y una empresa válidas.");
        var previousId = id;
        var canonicalId = await db.Database.SqlQuery<int>(
            $"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaEtapa WHERE PolizaOrigenId={previousId}").SingleOrDefaultAsync(cancellationToken);
        if (canonicalId > 0) id = canonicalId;
        if (await db.Database.SqlQuery<int>(
                $"SELECT COUNT(*) AS Value FROM CONTA.PolizaRequisicion WHERE FKIdPoliza_CONTA={id} AND FKIdEmpresa_SIS<>{companyId}").SingleAsync(cancellationToken) > 0)
            throw new UnauthorizedAccessException("La póliza general no pertenece a la empresa activa.");
        var selected = await db.Polizas.AsNoTracking().SingleOrDefaultAsync(x => x.PkidPoliza == id, cancellationToken)
            ?? throw new InvalidOperationException("La póliza consultada no existe.");
        var requisitions = db.Requisicions.AsNoTracking().Where(x => x.FkidEmpresaSis == companyId && x.FkidAnioSis == selected.FkidAnioSis);
        var requests = db.SolicitudSuficiencia.AsNoTracking().Where(x => x.FkidEmpresaSis == companyId && requisitions.Any(r => r.PkidRequisicion == x.FkidRequisicionOrco));
        var authorizations = db.AutorizacionSuficiencia.AsNoTracking().Where(x => x.FkidEmpresaSis == companyId && requests.Any(r => r.PkidSolicitudSuficiencia == x.FkidSolicitudSuficienciaPres));
        var contracts = db.Contratos1.AsNoTracking().Where(x => x.FkidEmpresaSis == companyId && authorizations.Any(a => a.PkidAutorizacionSuficiencia == x.FkidAutorizacionSuficienciaPres));
        var invoices = db.Facturas.AsNoTracking().Where(x => x.FkidEmpresaSis == companyId && contracts.Any(c => c.PkidContrato == x.FkidContratoPres));
        var clcs = db.Clcs.AsNoTracking().Where(x => x.FkidEmpresaSis == companyId && contracts.Any(c => c.PkidContrato == x.FkidContratoPres));
        var cheques = db.Cheques.AsNoTracking().Where(x => x.FkidEmpresaSis == companyId && clcs.Any(c => c.PkidClc == x.FkidClcPres));
        var orders = db.OrdenCompras.AsNoTracking().Where(x => x.FkidEmpresaSis == companyId && requisitions.Any(r => r.PkidRequisicion == x.FkidRequisicionOrco));
        var orderLines = db.OrdenCompraDetalles.AsNoTracking().Where(x => orders.Any(o => o.PkidOrdenCompra == x.FkidOrdenCompraOrco));
        var receipts = db.Almacens.AsNoTracking().Where(x => x.FkidEmpresaSis == companyId && x.FkidAnioSis == selected.FkidAnioSis && orderLines.Any(l => l.PkidOrdenCompraDetalle == x.FkidDetalleOrdenCompraOrco));
        var deliveries = db.DetalleSolicitudSalida.AsNoTracking().Where(x => receipts.Any(r => r.PkidAlmacen == x.FkidAlmacenAlma));
        var exits = db.SolicitudSalida.AsNoTracking().Where(x => x.FkidEmpresaSis == companyId && x.FkidAnioSis == selected.FkidAnioSis && deliveries.Any(d => d.FkidSolicitudSalidaAlma == x.PkidSolicitudSalida));

        // A ledger can serve several documents. Distinct IDs prevent duplicated movements.
        var links = contracts.Where(c => c.FkidPolizaConta != null).Select(c => new Link { PolizaId = c.FkidPolizaConta!.Value, RequisitionId = c.FkidAutorizacionSuficienciaPresNavigation.FkidSolicitudSuficienciaPresNavigation.FkidRequisicionOrco })
            .Concat(contracts.Where(c => c.FkidPolizaLiberacionConta != null).Select(c => new Link { PolizaId = c.FkidPolizaLiberacionConta!.Value, RequisitionId = c.FkidAutorizacionSuficienciaPresNavigation.FkidSolicitudSuficienciaPresNavigation.FkidRequisicionOrco }))
            .Concat(invoices.Select(f => new Link { PolizaId = f.FkidPolizaConta, RequisitionId = f.FkidContratoPresNavigation.FkidAutorizacionSuficienciaPresNavigation.FkidSolicitudSuficienciaPresNavigation.FkidRequisicionOrco }))
            .Concat(clcs.Select(c => new Link { PolizaId = c.FkidPolizaConta, RequisitionId = c.FkidContratoPresNavigation.FkidAutorizacionSuficienciaPresNavigation.FkidSolicitudSuficienciaPresNavigation.FkidRequisicionOrco }))
            .Concat(cheques.Select(c => new Link { PolizaId = c.FkidPolizaConta, RequisitionId = c.FkidClcPresNavigation.FkidContratoPresNavigation.FkidAutorizacionSuficienciaPresNavigation.FkidSolicitudSuficienciaPresNavigation.FkidRequisicionOrco }))
            .Concat(orders.Where(o => o.FkidPolizaConta != null).Select(o => new Link { PolizaId = o.FkidPolizaConta!.Value, RequisitionId = o.FkidRequisicionOrco }))
            .Concat(from s in exits.Where(s => s.FkidPolizaConta != null)
                    join d in deliveries on s.PkidSolicitudSalida equals d.FkidSolicitudSalidaAlma
                    join a in receipts on d.FkidAlmacenAlma equals a.PkidAlmacen
                    join l in orderLines on a.FkidDetalleOrdenCompraOrco equals l.PkidOrdenCompraDetalle
                    join o in orders on l.FkidOrdenCompraOrco equals o.PkidOrdenCompra
                    select new Link { PolizaId = s.FkidPolizaConta!.Value, RequisitionId = o.FkidRequisicionOrco });
        var reversalLinks = from reversal in db.RegresoChequeSuficienciaPolizas.AsNoTracking()
                            join link in links on reversal.FkidPolizaOriginalConta equals link.PolizaId
                            where reversal.FkidRegresoChequeSuficienciaPresNavigation.FkidEmpresaSis == companyId
                            select new Link { PolizaId = reversal.FkidPolizaReversionConta, RequisitionId = link.RequisitionId };
        links = links.Concat(reversalLinks);
        var roots = await db.Database.SqlQuery<int>(
            $"SELECT FKIdRequisicion_ORCO AS Value FROM CONTA.PolizaRequisicion WHERE FKIdPoliza_CONTA={id} AND FKIdEmpresa_SIS={companyId}").ToListAsync(cancellationToken);
        var ledgerIds = new List<int>();
        if (roots.Count == 0)
        {
            roots = await links.Where(x => x.PolizaId == id).Select(x => x.RequisitionId).Distinct().ToListAsync(cancellationToken);
            ledgerIds = await links.Where(x => roots.Contains(x.RequisitionId)).Select(x => x.PolizaId).Distinct().ToListAsync(cancellationToken);
        }
        ledgerIds.Add(id);

        // Reject an explicit foreign-company origin even when no purchase root was found.
        foreach (var ledgerId in ledgerIds.Distinct())
            if (await HasForeignOrigin(db, ledgerId, companyId, cancellationToken))
                throw new UnauthorizedAccessException("Una póliza del expediente no pertenece a la empresa activa.");

        var documents = new List<PolizaHistoryDocument>();
        foreach (var r in await requisitions.Where(x => roots.Contains(x.PkidRequisicion)).ToListAsync(cancellationToken))
            documents.Add(new("Requisición", r.Descripcion, r.FechaRequisicion, r.Activo ? "Registrada" : "Inactiva", r.Importe, null));
        foreach (var q in await db.Cotizacions.AsNoTracking().Include(x => x.FkidProveedorSisNavigation).Where(x => roots.Contains(x.FkidRequisicionOrco)).ToListAsync(cancellationToken))
            documents.Add(new("Cotización", $"Cotización {q.PkidCotizacion}, {q.FkidProveedorSisNavigation.Nombre}", q.FechaSolicitud, q.Activo ? "Registrada" : "Inactiva", null, null));
        var requestRows = await requests.Where(x => roots.Contains(x.FkidRequisicionOrco)).ToListAsync(cancellationToken);
        var requestIds = requestRows.Select(x => x.PkidSolicitudSuficiencia).ToList();
        var requestStates = await db.VwSolicitudSuficiencia.AsNoTracking().Where(x => requestIds.Contains(x.PkidSolicitudSuficiencia)).ToDictionaryAsync(x => x.PkidSolicitudSuficiencia,x => x.EstatusDescripcion, cancellationToken);
        foreach (var s in requestRows) documents.Add(new("Suficiencia", $"Solicitud {s.PkidSolicitudSuficiencia}", s.FechaSolicitud.ToDateTime(TimeOnly.MinValue), requestStates.GetValueOrDefault(s.PkidSolicitudSuficiencia, $"Estado {s.Estatus}") + (s.Activo ? "" : ", inactiva"), null, null));
        var authRows = await authorizations.Where(x => requestIds.Contains(x.FkidSolicitudSuficienciaPres)).ToListAsync(cancellationToken);
        var authIds = authRows.Select(x => x.PkidAutorizacionSuficiencia).ToList();
        foreach (var a in authRows) documents.Add(new("Autorización de suficiencia", $"Autorización {a.PkidAutorizacionSuficiencia}", a.FechaAutorizacion.ToDateTime(TimeOnly.MinValue), WithActivity(a.Activo, a.Estatus == 2 ? "Autorizada" : $"Estado {a.Estatus}"), null, null));
        var contractRows = await contracts.Where(x => authIds.Contains(x.FkidAutorizacionSuficienciaPres)).ToListAsync(cancellationToken);
        var contractIds = contractRows.Select(x => x.PkidContrato).ToList();
        foreach (var c in contractRows) documents.Add(new("Compromiso", c.NumeroContrato, c.FechaContrato.ToDateTime(TimeOnly.MinValue), WithActivity(c.Activo, c.Estatus == 2 ? "Vigente" : $"Estado {c.Estatus}"), c.MontoTotal, c.FkidPolizaConta));
        var orderRows = await orders.Include(x => x.FkidEstatusOrdenCompraOrcoNavigation).Where(x => roots.Contains(x.FkidRequisicionOrco)).ToListAsync(cancellationToken);
        var orderIds = orderRows.Select(x => x.PkidOrdenCompra).ToList();
        foreach (var o in orderRows) documents.Add(new("Orden de compra", o.NumeroOrdenCompra, o.FechaOrdenCompra.ToDateTime(TimeOnly.MinValue), WithActivity(o.Activo, o.FkidEstatusOrdenCompraOrcoNavigation.Descripcion), o.Total, o.FkidPolizaConta));
        var lineIds = await orderLines.Where(x => orderIds.Contains(x.FkidOrdenCompraOrco)).Select(x => x.PkidOrdenCompraDetalle).ToListAsync(cancellationToken);
        var receiptRows = await receipts.Where(x => lineIds.Contains(x.FkidDetalleOrdenCompraOrco!.Value)).ToListAsync(cancellationToken);
        var receiptIds = receiptRows.Select(x => x.PkidAlmacen).ToList();
        foreach (var a in receiptRows) documents.Add(new("Ingreso a almacén", a.Clave, a.FechaEntrada.ToDateTime(TimeOnly.MinValue), a.Activo ? "Registrado" : "Inactivo", a.Costo, null));
        var exitIds = await deliveries.Where(x => x.FkidAlmacenAlma.HasValue && receiptIds.Contains(x.FkidAlmacenAlma.Value)).Select(x => x.FkidSolicitudSalidaAlma).Distinct().ToListAsync(cancellationToken);
        foreach (var s in await exits.Include(x => x.FkidEstatusSolicitudSalidaAlmaNavigation).Where(x => exitIds.Contains(x.PkidSolicitudSalida)).ToListAsync(cancellationToken))
            documents.Add(new("Salida de almacén", s.Folio, s.FechaSolicitud.ToDateTime(TimeOnly.MinValue), WithActivity(s.Activo, s.FkidEstatusSolicitudSalidaAlmaNavigation.Descripcion), null, s.FkidPolizaConta));
        foreach (var f in await invoices.Where(x => contractIds.Contains(x.FkidContratoPres)).ToListAsync(cancellationToken))
            documents.Add(new("Factura / devengado", f.NumFactura, f.FechaEmision.ToDateTime(TimeOnly.MinValue), WithActivity(f.Activo, $"Estado {f.Estatus}"), f.Total, f.FkidPolizaConta));
        var clcRows = await clcs.Where(x => contractIds.Contains(x.FkidContratoPres)).ToListAsync(cancellationToken);
        var clcIds = clcRows.Select(x => x.PkidClc).ToList();
        foreach (var c in clcRows) documents.Add(new("CLC / ejercido", c.NumClc, c.FechaSolicitud.ToDateTime(TimeOnly.MinValue), WithActivity(c.Activo, $"Estado {c.Estatus}"), c.ImporteTotal, c.FkidPolizaConta));
        foreach (var c in await cheques.Where(x => clcIds.Contains(x.FkidClcPres)).ToListAsync(cancellationToken))
            documents.Add(new("Cheque", c.NumeroCheque, c.FechaEmision.ToDateTime(TimeOnly.MinValue),
                WithActivity(c.Activo, c.FechaConfirmacionCobro.HasValue ? $"Cobro confirmado {c.FechaCobro:dd/MM/yyyy}; referencia {c.ReferenciaCobro}"
                    : "Sin confirmación de cobro registrada"), c.ImporteTotal, c.FkidPolizaConta));
        // Budget amendments are independent documents; never traverse a shared budget position.
        foreach (var a in await db.EgreAdecuacions.AsNoTracking().Where(x => x.FkidEmpresaSis == companyId && x.FkidPolizaConta == id).ToListAsync(cancellationToken))
            documents.Add(new("Adecuación presupuestal", a.Clave, a.Fecha.ToDateTime(TimeOnly.MinValue), a.Autorizado == true ? "Autorizada" : "Captura", null, id));

        var assets = db.Biens.AsNoTracking().Where(x => x.FkidEmpresaSis == companyId && x.FkidDetalleOrdenCompraOrco.HasValue && lineIds.Contains(x.FkidDetalleOrdenCompraOrco.Value));
        var assetIds = await assets.Select(x => x.PkidBien).ToListAsync(cancellationToken);
        foreach (var disposal in await db.Bajas.AsNoTracking().Include(x => x.FkidEstatusBajaAlmaNavigation)
                     .Where(x => x.FkidEmpresaSis == companyId && assetIds.Contains(x.FkidBienAlma)).ToListAsync(cancellationToken))
            documents.Add(new("Baja patrimonial", disposal.Folio,
                (disposal.FechaBaja ?? disposal.FechaSolicitud).ToDateTime(TimeOnly.MinValue),
                WithActivity(disposal.Activo, disposal.FkidEstatusBajaAlmaNavigation.Descripcion),
                null, disposal.FkidPolizaConta));
        foreach (var b in await assets.ToListAsync(cancellationToken))
            if (b.FechaAdq.HasValue) documents.Add(new("Alta patrimonial", b.Clave, b.FechaAdq.Value, b.Activo ? "Registrada" : "Inactiva", b.ValorActual, null));
        foreach (var d in await db.ResguardoDetalles.AsNoTracking().Include(x => x.FkidResguardoAlmaNavigation)
            .Where(x => assetIds.Contains(x.FkidBienAlma) && x.FkidResguardoAlmaNavigation.FkidEmpresaSis == companyId).ToListAsync(cancellationToken))
            documents.Add(new("Resguardo", d.FkidResguardoAlmaNavigation.Folio, d.FechaAsignacion, d.Activo ? "Asignado" : "Liberado", null, null));
        var custodyMovements = await PolizaHistoryDocumentReader.ResguardoMovements(db, companyId, assetIds)
            .OrderBy(x => x.FechaMovimiento).ThenBy(x => x.PkidResguardoMovimiento).ToListAsync(cancellationToken);
        foreach (var movement in custodyMovements)
            documents.Add(new("Movimiento de resguardo",
                $"Movimiento {movement.PkidResguardoMovimiento}: {movement.FkidBienAlmaNavigation.Clave}",
                movement.FechaMovimiento, WithActivity(movement.Activo, movement.TipoMovimiento), null, null));

        var ledgers = await db.Polizas.AsNoTracking().Include(x => x.FkidTipoPolizaSisNavigation)
            .Where(x => ledgerIds.Contains(x.PkidPoliza) && x.FkidAnioSis == selected.FkidAnioSis).OrderBy(x => x.FechaPoliza).ThenBy(x => x.PkidPoliza).ToListAsync(cancellationToken);
        var details = await db.PolizaDetalles.AsNoTracking().Include(x => x.FkidCuentaContableContaNavigation)
            .Include(x => x.FkidTipoDetallePolizaSisNavigation)
            .Where(x => ledgerIds.Contains(x.FkidPolizaConta)).OrderBy(x => x.PkidPolizaDetalle).ToListAsync(cancellationToken);
        var stages = (await PolizaStageMetadata.Query(db).Where(x => x.PolizaId == id)
            .ToListAsync(cancellationToken)).ToDictionary(x => x.Id);
        var entries = ledgers.Select(p => new PolizaHistoryEntry(p.PkidPoliza, p.ClavePoliza, p.FechaPoliza, p.NombrePoliza,
            p.FkidTipoPolizaSisNavigation?.Descripcion ?? "", p.Autorizado == true,
            details.Where(x => x.FkidPolizaConta == p.PkidPoliza).Select(d =>
            {
                var stage = stages.GetValueOrDefault(d.PkidPolizaDetalle);
                return new PolizaHistoryLine(d.PkidPolizaDetalle,
                d.FkidCuentaContableContaNavigation?.ClaveOrd ?? "", d.FkidCuentaContableContaNavigation?.Descripcion ?? "",
                d.Descripcion, d.ImporteDebe ?? 0, d.ImporteHaber ?? 0, d.FkidReferencia,
                d.FkidTipoDetallePolizaSisNavigation?.Descripcion ?? "Sin tipo", d.Activo,
                stage?.StageId,
                stage?.StageConcept,
                stage?.AccountingDate,
                FormatSourceDocuments(stage?.SourceDocument),
                stage?.PreviousKey,
                stage?.IsReversal ?? false,
                stage?.OriginalDetailId,
                stage?.Authorized);
            }).ToList())).ToList();
        var documentLines = await PolizaHistoryDocumentReader.ReadAsync(db, companyId, id, roots, requestIds, authIds,
            contractIds, orderIds, receiptIds, exitIds, assetIds, custodyMovements, cancellationToken);
        return new(id, selected.ClavePoliza, roots, documents.OrderBy(x => x.Date.Date).ThenBy(x => StageOrder(x.Stage)).ThenBy(x => x.Date).ToList(), entries, documentLines);
    }

    internal static string? FormatSourceDocuments(string? json)
    {
        if (string.IsNullOrWhiteSpace(json)) return null;
        using var documents = System.Text.Json.JsonDocument.Parse(json);
        return string.Join(", ", documents.RootElement.EnumerateArray().Select(x =>
            $"{DocumentLabel(x.GetProperty("Documento").GetString())} {x.GetProperty("DocumentoId").GetInt32()}"));
    }

    private static string WithActivity(bool active, string status) => active ? status : $"Inactivo; {status}";

    private static string DocumentLabel(string? type) => type switch
    {
        "Requisicion" => "Requisición",
        "Cotizacion" => "Cotización",
        "OrdenCompra" => "Orden de compra",
        "Contrato" => "Compromiso",
        "LiberacionRemanente" => "Liberación de remanente",
        "SalidaAlmacen" => "Salida de almacén",
        "BajaPatrimonial" => "Baja patrimonial",
        "ReversaCheque" => "Reversa",
        _ => type ?? "Documento"
    };

    public sealed class StageMovement
    {
        public int Id { get; set; }
        public int PolizaId { get; set; }
        public int StageId { get; set; }
        public string StageConcept { get; set; } = "";
        public DateTime AccountingDate { get; set; }
        public string SourceDocument { get; set; } = "";
        public string PreviousKey { get; set; } = "";
        public bool IsReversal { get; set; }
        public bool Authorized { get; set; }
        public int? OriginalDetailId { get; set; }
    }

    private static async Task<bool> HasForeignOrigin(EGestionContext db, int id, int company, CancellationToken cancellationToken) =>
        await db.Contratos1.AnyAsync(x => (x.FkidPolizaConta == id || x.FkidPolizaLiberacionConta == id) && x.FkidEmpresaSis != company, cancellationToken) ||
        await db.Facturas.AnyAsync(x => x.FkidPolizaConta == id && x.FkidEmpresaSis != company, cancellationToken) ||
        await db.Clcs.AnyAsync(x => x.FkidPolizaConta == id && x.FkidEmpresaSis != company, cancellationToken) ||
        await db.Cheques.AnyAsync(x => x.FkidPolizaConta == id && x.FkidEmpresaSis != company, cancellationToken) ||
        await db.OrdenCompras.AnyAsync(x => x.FkidPolizaConta == id && x.FkidEmpresaSis != company, cancellationToken) ||
        await db.SolicitudSalida.AnyAsync(x => x.FkidPolizaConta == id && x.FkidEmpresaSis != company, cancellationToken) ||
        await db.EgreAdecuacions.AnyAsync(x => x.FkidPolizaConta == id && x.FkidEmpresaSis != company, cancellationToken) ||
        await db.EgresoAutorizados.AnyAsync(x => x.FkidPolizaConta == id && x.FkidEmpresaSis != company, cancellationToken) ||
        await db.Bajas.AnyAsync(x => x.FkidPolizaConta == id && x.FkidEmpresaSis != company, cancellationToken) ||
        await db.RegresoChequeSuficienciaPolizas.AnyAsync(x => x.FkidPolizaReversionConta == id && x.FkidRegresoChequeSuficienciaPresNavigation.FkidEmpresaSis != company, cancellationToken);

    private static int StageOrder(string stage) => stage switch
    { "Requisición" => 1, "Cotización" => 2, "Suficiencia" => 3, "Autorización de suficiencia" => 4,
      "Compromiso" => 5, "Orden de compra" => 6, "Ingreso a almacén" => 7, "Alta patrimonial" => 8,
      "Resguardo" => 9, "Movimiento de resguardo" => 9, "Salida de almacén" => 10, "Factura / devengado" => 11, "CLC / ejercido" => 12, "Cheque" => 13, "Baja patrimonial" => 14, _ => 0 };
}
