using EG.Domain.Interfaces;
using EG.Infraestructure.Models;
using Microsoft.EntityFrameworkCore;

namespace EG.Infrastructure;

public sealed class ContratoRemanenteQueries(EGestionContext context) : IContratoRemanenteQueries
{
    public async Task<ContratoRemanenteSnapshot?> ReadLockedAsync(int contratoId, int empresaId, CancellationToken cancellationToken = default)
    {
        if (context.Database.CurrentTransaction is null)
            throw new InvalidOperationException("La lectura del remanente requiere la transacción del llamador.");
        var header = await context.Contratos1.FromSqlInterpolated($"SELECT * FROM PRES.Contrato WITH (UPDLOCK, HOLDLOCK) WHERE PKIdContrato={contratoId} AND FKIdEmpresa_SIS={empresaId}")
            .AsNoTracking().SingleOrDefaultAsync(cancellationToken);
        if (header is null) return null;
        var balance = await context.VwEgreCompNoDevs.FromSqlInterpolated($"SELECT * FROM PRES.VW_EgreCompNoDev WITH (HOLDLOCK) WHERE PKIdContrato={contratoId} AND FKIdEmpresa_SIS={empresaId}")
            .AsNoTracking().Select(x => new ContratoRemanenteSaldo(x.FkidAnioSis,x.FkidProgramaPres,x.Total))
            .FirstOrDefaultAsync(cancellationToken);
        var details = await context.ContratoDetalles.FromSqlInterpolated($"SELECT * FROM PRES.ContratoDetalle WITH (HOLDLOCK) WHERE FKIdContrato_PRES={contratoId} AND FKIdEmpresa_SIS={empresaId} AND Activo=1")
            .AsNoTracking().Select(x => new ContratoRemanenteDetalle(x.FkidEmpresaSis,x.FkidContratoPres,x.FkidAutorizacionSuficienciaDetallePres,x.FkidPartidaConta,
                x.Enero,x.Febrero,x.Marzo,x.Abril,x.Mayo,x.Junio,x.Julio,x.Agosto,x.Septiembre,x.Octubre,x.Noviembre,x.Diciembre))
            .ToListAsync(cancellationToken);
        return new(header.Activo,header.Estatus,header.FkidPolizaLiberacionConta,balance,details);
    }
}
