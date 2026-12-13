using EG.Business.Services.Contabilidad;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;

namespace EG.UnidTest.Business;

[Collection(PolizaUnicaSqlCollection.Name)]
public sealed class ReversaIntegralHistorySqlTests
{
    [DevelopmentSqlFact]
    public async Task OriginalAndReversalResolveEveryDetailedEntryAfterCancellation()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        var links = await db.RegresoChequeSuficienciaPolizas.AsNoTracking()
            .Where(x => x.FkidRegresoChequeSuficienciaPresNavigation.FkidChequePres == 3015)
            .ToListAsync();
        Assert.Equal(6, links.Count);
        var expected = links.SelectMany(x => new[] { x.FkidPolizaOriginalConta, x.FkidPolizaReversionConta }).Distinct().Single();
        var previous = await db.Database.SqlQuery<int>($"SELECT PolizaOrigenId AS Value FROM CONTA.PolizaEtapa WHERE FKIdPoliza_CONTA={expected}").ToListAsync();
        Assert.Equal(12, previous.Count);
        var custodyMovements = await db.ResguardoMovimientos.AsNoTracking()
            .Where(x => x.FkidBienAlma == 19296).ToListAsync();
        Assert.Contains(custodyMovements, x => x.TipoMovimiento == "ASIGNACION");
        Assert.Contains(custodyMovements, x => x.TipoMovimiento == "DEVOLUCION");
        foreach (var selected in previous.Append(expected))
        {
            var history = await PolizaHistoryReader.ReadAsync(db, selected, 1);
            Assert.Equal(new[] { 3010 }, history.RequisitionIds);
            Assert.Equal(expected, Assert.Single(history.Entries).Id);
            var lines = history.Entries.SelectMany(x => x.Lines).ToArray();
            Assert.Equal(24, lines.Length);
            Assert.Equal(24, lines.Select(x => x.Id).Distinct().Count());
            Assert.Equal(12, lines.Select(x => x.StageId).Distinct().Count());
            Assert.Equal(12, lines.Count(x => x.IsReversal && x.OriginalDetailId.HasValue));
            Assert.All(history.Entries, x => Assert.Equal(x.Debit, x.Credit));
            Assert.Contains(history.Documents, x => x.Reference == "RES-2026-00004" && x.Status == "Liberado");
            Assert.Contains(history.Documents, x => x.Reference == "43-I450400318-63009" && x.Status == "Inactiva");
            Assert.DoesNotContain(history.Documents, x => x.Reference == "RES-2026-00003");
            Assert.Equal(await db.CotizacionDetalles.CountAsync(x=>x.FkidCotizacionOrcoNavigation.FkidRequisicionOrco==3010),
                history.DocumentLines.Count(x=>x.Document.StartsWith("Cotización ")));
            Assert.Equal(await db.ContratoDetalles.CountAsync(x=>x.FkidContratoPres==3014),
                history.DocumentLines.Count(x=>x.Document.StartsWith("Compromiso:")));
            Assert.Equal(await db.OrdenCompraDetalles.CountAsync(x=>x.FkidOrdenCompraOrco==4015),
                history.DocumentLines.Count(x=>x.Document.StartsWith("Orden de compra:")));
            Assert.Equal(await db.FacturaDetalles.CountAsync(x=>x.FkidFacturaPres==3002),
                history.DocumentLines.Count(x=>x.Document.StartsWith("Factura:")));
            Assert.Contains(history.DocumentLines,x=>x.Document.StartsWith("Solicitud de suficiencia "));
            Assert.Contains(history.DocumentLines,x=>x.Document.StartsWith("Autorización de suficiencia "));
            Assert.Contains(history.DocumentLines,x=>x.Document.StartsWith("Cabecera de factura:"));
            var movementLines = history.DocumentLines.Where(x => x.Document.StartsWith("Movimiento de resguardo:")).ToList();
            Assert.Equal(custodyMovements.Select(x => x.PkidResguardoMovimiento).OrderBy(x => x), movementLines.Select(x => x.LineId).OrderBy(x => x));
            foreach (var movement in custodyMovements)
            {
                var source = Assert.Single(movementLines, x => x.LineId == movement.PkidResguardoMovimiento);
                Assert.Contains(source.Fields, x => x.Label == "Tipo Movimiento" && x.Value == movement.TipoMovimiento);
                Assert.Contains(source.Fields, x => x.Label == "Resguardo de origen");
                Assert.Contains(source.Fields, x => x.Label == "Resguardo de destino");
                Assert.Contains(history.Documents, x => x.Stage == "Movimiento de resguardo" && x.Date == movement.FechaMovimiento && x.Status.Contains(movement.TipoMovimiento));
            }
        }
    }
}
