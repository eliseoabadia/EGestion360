using EG.Common.GenericModel;
using EG.Domain.DTOs.Responses.Contabilidad;
using EG.Domain.Interfaces;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;

namespace EG.Business.Services.Contabilidad;

public partial class PolizaOperationsService
{
    private readonly IUserContextService _userContext;

    // Internal accounting approval is independent of the signature workflow.
    // This action is deliberately limited to generated purchase ledgers
    // whose company can be proven through their source document.
    public async Task<PagedResult<bool>> AutorizarAsync(int id)
    {
        if (id <= 0)
            return new() { Code = "VALIDATION", Message = "Selecciona una póliza válida." };
        if (_userContext.TryGetCurrentEmpresaId() is not > 0)
            return new() { Code = "VALIDATION", Message = "Selecciona una empresa válida antes de autorizar la póliza." };
        if (_userContext.TryGetCurrentAnioPresupuestalId() is not > 0)
            return new() { Code = "VALIDATION", Message = "Selecciona un ejercicio válido antes de autorizar la póliza." };
        if (_userContext.TryGetCurrentUserId() is not > 0)
            return new() { Code = "VALIDATION", Message = "No se pudo identificar al usuario que autoriza la póliza. Inicia sesión nuevamente." };
        try
        {
            var general = await _context.Database.SqlQuery<int>(
                $"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaEtapa WHERE PolizaOrigenId={id}").SingleOrDefaultAsync();
            if (general > 0) id = general;
            return _context.Database.CurrentTransaction != null
                ? await AutorizarCoreAsync(id)
                : await _context.Database.CreateExecutionStrategy().ExecuteAsync(() => AutorizarCoreAsync(id));
        }
        catch (UnauthorizedAccessException) { return new() { Code = "NOT_FOUND", Message = "La póliza no pertenece a la empresa activa." }; }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error al autorizar póliza {PolizaId}", id);
            return new() { Code = "ERROR", Message = "No se pudo autorizar la póliza. Recarga la información antes de reintentar." };
        }
    }

    private async Task<PagedResult<bool>> AutorizarCoreAsync(int id)
    {
        PagedResult<bool> Fail(string message, string code = "VALIDATION") => new() { Message = message, Code = code };
        if (id <= 0) return Fail("Selecciona una póliza válida.");
        var ownsTransaction = _context.Database.CurrentTransaction == null;
        await using var transaction = ownsTransaction ? await _context.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable) : null;
            var row = await _context.Polizas.FromSqlInterpolated($"SELECT * FROM CONTA.Poliza WITH (UPDLOCK,HOLDLOCK) WHERE PKIdPoliza={id}")
                .AsNoTracking().SingleOrDefaultAsync();
            if (row == null || !row.Activo || row.FkidAnioSis != _userContext.GetCurrentAnioPresupuestalId())
                return Fail("La póliza no está disponible en el ejercicio activo.", "NOT_FOUND");
            var history = await PolizaHistoryReader.ReadAsync(_context, id, _userContext.GetCurrentEmpresaId());
            if (!history.Documents.Any(x => x.PolizaId == id))
                return Fail("No se pudo acreditar el documento de origen en la empresa activa.", "NOT_FOUND");
            if (row.Autorizado == true)
                return new() { Success = true, Data = true, Code = "ALREADY_AUTHORIZED", Message = "La póliza ya está autorizada; se conserva la autorización original." };
            var lines = await _context.PolizaDetalles.AsNoTracking().Where(x => x.FkidPolizaConta == id && x.Activo).ToListAsync();
            var debit = lines.Sum(x => x.ImporteDebe ?? 0m);
            var credit = lines.Sum(x => x.ImporteHaber ?? 0m);
            if (lines.Count < 2 || debit <= 0 || debit != credit || lines.Any(x =>
                    (x.ImporteDebe ?? 0m) < 0 || (x.ImporteHaber ?? 0m) < 0 ||
                    ((x.ImporteDebe ?? 0m) > 0) == ((x.ImporteHaber ?? 0m) > 0)))
                return Fail("La póliza requiere movimientos válidos, con debe y haber iguales y mayores que cero.", "UNBALANCED");
            // Dos etapas con diferencias opuestas pueden balancear la cabecera.
            // Cada lote debe conservar por sí mismo su partida doble y trazabilidad.
            var invalidStages = await _context.Database.SqlQuery<int>($"""
                SELECT COUNT(*) AS Value FROM (
                    SELECT M.FKIdPolizaEtapa_CONTA
                    FROM CONTA.PolizaDetalle D
                    LEFT JOIN CONTA.PolizaMovimientoEtapa M ON M.FKIdPolizaDetalle_CONTA=D.PKIdPolizaDetalle
                    LEFT JOIN CONTA.PolizaEtapa E ON E.PKIdPolizaEtapa=M.FKIdPolizaEtapa_CONTA
                    WHERE D.FKIdPoliza_CONTA={id} AND D.Activo=1
                    GROUP BY M.FKIdPolizaEtapa_CONTA,E.FKIdPoliza_CONTA
                    HAVING E.FKIdPoliza_CONTA IS NULL OR E.FKIdPoliza_CONTA<>{id}
                        OR SUM(ISNULL(D.ImporteDebe,0)-ISNULL(D.ImporteHaber,0))<>0
                ) V
                WHERE EXISTS(SELECT 1 FROM CONTA.PolizaRequisicion R WHERE R.FKIdPoliza_CONTA={id})
                """).SingleAsync();
            if (invalidStages > 0)
                return Fail("Cada etapa de la póliza general debe estar balanceada y todos sus movimientos deben tener una etapa de origen. Revisa los detalles antes de autorizar.", "UNBALANCED_STAGE");
            var now = DateTime.Now;
            await _context.Polizas.Where(x => x.PkidPoliza == id && x.Autorizado != true)
                .ExecuteUpdateAsync(s => s.SetProperty(x => x.Autorizado, true)
                    .SetProperty(x => x.PermitirModificar, false).SetProperty(x => x.EstaBalanceado, true)
                    .SetProperty(x => x.FechaAutorizacion, now).SetProperty(x => x.FechaModificacion, now)
                    .SetProperty(x => x.UsuarioModificacion, _userContext.GetCurrentUserId()));
            if (transaction != null) await transaction.CommitAsync();
            return new() { Success = true, Data = true, Code = "SUCCESS", Message = "Póliza autorizada. Se conservan sus movimientos y folio originales." };
    }

    public override Task<PagedResult<PolizaResponse>> UpdateAsync(int id, PolizaResponse response, int usuarioActual) => _context.Database.CurrentTransaction != null
        ? UpdateCoreAsync(id, response, usuarioActual)
        : _context.Database.CreateExecutionStrategy().ExecuteAsync(() => UpdateCoreAsync(id, response, usuarioActual));

    private async Task<PagedResult<PolizaResponse>> UpdateCoreAsync(int id, PolizaResponse response, int usuarioActual)
    {
        var company = _userContext.TryGetCurrentEmpresaId();
        if (company is not > 0)
            return new() { Code = "VALIDATION", Message = "Selecciona una empresa válida antes de modificar la póliza." };
        await using var transaction = _context.Database.CurrentTransaction == null ? await _context.Database.BeginTransactionAsync() : null;
        if ((await PolizaRequisicionScope.ForeignPolicyIdsAsync(_context, company)).Contains(id))
            return new() { Code = "NOT_FOUND", Message = "La póliza no pertenece a la empresa activa." };
        var current = await _context.Polizas.FromSqlInterpolated($"SELECT * FROM CONTA.Poliza WITH (UPDLOCK,HOLDLOCK) WHERE PKIdPoliza={id}").AsNoTracking().SingleOrDefaultAsync();
        if (current == null) return new() { Code = "NOT_FOUND", Message = "La póliza no existe." };
        if (current.Autorizado == true || current.PermitirModificar == false || response.Autorizado != current.Autorizado)
            return new() { Code = "LOCKED", Message = "La póliza está protegida. La autorización se realiza con su acción específica." };
        var result = await base.UpdateAsync(id, response, usuarioActual);
        if (transaction != null && result.Success) await transaction.CommitAsync();
        return result;
    }

    public override Task<PagedResult<bool>> DeleteAsync(int id) => DeleteAsync(id, _userContext.GetCurrentUserId());
}
