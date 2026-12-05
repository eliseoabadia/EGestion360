using EG.Common.GenericModel;
using EG.Domain.DTOs.Requests.CuentasXPagar;
using EG.Domain.DTOs.Responses.CuentasXPagar;
using Microsoft.EntityFrameworkCore;

namespace EG.Business.Services.CuentasXPagar;

public partial class ChequeOperationsService
{
    public async Task<PagedResult<ChequeResponse>> ConfirmarCobroAsync(int id, ConfirmarCobroRequest request)
    {
        var reference = request?.Referencia?.Trim() ?? string.Empty;
        if (request?.FechaCobro is not DateOnly date || string.IsNullOrWhiteSpace(reference) || reference.Length > 200)
            return Failure<ChequeResponse>("Indica la fecha de cobro y una referencia bancaria de hasta 200 caracteres.", "VALIDATION");
        var company = _userContext.GetCurrentEmpresaId();
        var user = _userContext.GetCurrentUserId();
        var allowed = CurrentIds();
        var cheque = await _context.Cheques.AsNoTracking()
            .FirstOrDefaultAsync(x => x.PkidCheque == id && x.Activo && x.FkidEmpresaSis == company && allowed.Contains(x.PkidCheque));
        if (cheque == null) return Failure<ChequeResponse>("Cheque no encontrado en la empresa y ejercicio activos.", "NOT_FOUND");
        if (date < cheque.FechaEmision || date > DateOnly.FromDateTime(DateTime.Today))
            return Failure<ChequeResponse>("La fecha de cobro debe estar entre la fecha de emisión y hoy.", "INVALID_DATE");
        if (cheque.Estatus == 3 && cheque.FechaCobro == date && cheque.ReferenciaCobro == reference)
            return await GetByIdAsync(id); // Idempotent retry of the same confirmation.
        if (cheque.Estatus is not (1 or 2) || cheque.FkidPolizaConta <= 0 || cheque.FechaConfirmacionCobro != null)
            return Failure<ChequeResponse>("El cheque ya fue cobrado, cancelado o no tiene su registro contable. No se modificó.", "INVALID_STATUS");
        var now = DateTime.Now;
        var count = await _context.Cheques.Where(x => x.PkidCheque == id && x.FkidEmpresaSis == company && x.Activo
                && (x.Estatus == 1 || x.Estatus == 2) && x.FechaConfirmacionCobro == null && x.FkidPolizaConta == cheque.FkidPolizaConta)
            .ExecuteUpdateAsync(set => set.SetProperty(x => x.Estatus, 3)
                .SetProperty(x => x.FechaCobro, date).SetProperty(x => x.ReferenciaCobro, reference)
                .SetProperty(x => x.FechaConfirmacionCobro, now).SetProperty(x => x.UsuarioConfirmacionCobro, user)
                .SetProperty(x => x.FechaModificacion, now).SetProperty(x => x.UsuarioModificacion, user));
        if (count != 1) return Failure<ChequeResponse>("El cheque cambió mientras confirmabas. Recarga antes de continuar.", "CONFLICT");
        // Confirmation never creates another journal or rewrites its lines.
        return await GetByIdAsync(id);
    }

    private async Task HydrateCobroAsync(PagedResult<ChequeResponse> result)
    {
        if (!result.Success) return;
        var rows = (result.Items ?? []).Concat(result.Data is null ? [] : new[] { result.Data }).ToList();
        var ids = rows.Select(x => x.PkidCheque).Distinct().ToArray();
        var values = await _context.Cheques.AsNoTracking().Where(x => ids.Contains(x.PkidCheque)
            && x.FkidEmpresaSis == _userContext.GetCurrentEmpresaId()).ToDictionaryAsync(x => x.PkidCheque);
        foreach (var row in rows)
            if (values.TryGetValue(row.PkidCheque, out var value))
            {
                row.FechaCobro = value.FechaCobro;
                row.ReferenciaCobro = value.ReferenciaCobro;
                row.FechaConfirmacionCobro = value.FechaConfirmacionCobro;
                row.UsuarioConfirmacionCobro = value.UsuarioConfirmacionCobro;
            }
    }
}
