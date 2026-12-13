using EG.Infraestructure.Models;
using Microsoft.EntityFrameworkCore;

namespace EG.Business.Services.Contabilidad;

/// <summary>Conserva una sola cabecera persistida al confirmar cada etapa del expediente.</summary>
public static class PolizaRequisicionCoordinator
{
    public static async Task<int> ConsolidateAsync(
        EGestionContext context, int requisitionId, int companyId, int userId)
    {
        if (context.Database.CurrentTransaction is null)
            throw new InvalidOperationException("La póliza general requiere la transacción de la operación.");

        await context.Database.ExecuteSqlInterpolatedAsync(
            $"EXEC CONTA.SP_UnificarPolizaRequisicion @RequisicionId={requisitionId}, @EmpresaId={companyId}, @UsuarioId={userId}");
        var id = await context.Database.SqlQuery<int>(
            $"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO={requisitionId} AND FKIdEmpresa_SIS={companyId}")
            .SingleAsync();
        var previousIds = await context.Database.SqlQuery<int>(
            $"SELECT PolizaOrigenId AS Value FROM CONTA.PolizaEtapa WHERE FKIdPoliza_CONTA={id}")
            .ToListAsync();

        // Las entidades ya guardadas pueden seguir en el tracker con el ID absorbido.
        // Actualizar también OriginalValue evita volver a escribir una FK eliminada.
        foreach (var entry in context.ChangeTracker.Entries().ToArray())
        {
            if (entry.Entity is Poliza policy && previousIds.Contains(policy.PkidPoliza))
            {
                entry.State = EntityState.Detached;
                continue;
            }
            foreach (var property in entry.Properties.Where(x =>
                         x.Metadata.Name is "FkidPolizaConta" or "FkidPolizaLiberacionConta"))
            {
                if (property.CurrentValue is int oldId && previousIds.Contains(oldId))
                {
                    property.CurrentValue = id;
                    property.OriginalValue = id;
                    property.IsModified = false;
                }
            }
        }
        return id;
    }

    public static async Task<int> ConsolidatePostingAsync(
        EGestionContext context, int postingId, int userId)
    {
        var origins = await context.Database.SqlQuery<RequisitionOrigin>(
            $"SELECT DISTINCT RequisicionId,EmpresaId FROM CONTA.Vw_PolizaOrigenRequisicion WHERE PolizaId={postingId}")
            .ToListAsync();
        if (origins.Count != 1)
            throw new InvalidOperationException("La etapa debe pertenecer a una sola requisición y empresa.");
        return await ConsolidateAsync(context, origins[0].RequisicionId, origins[0].EmpresaId, userId);
    }

    public sealed class RequisitionOrigin
    {
        public int RequisicionId { get; set; }
        public int EmpresaId { get; set; }
    }
}
