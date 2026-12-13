namespace EG.Domain.Interfaces;

public sealed record ContratoRemanenteSaldo(int? FkidAnioSis, int FkidProgramaPres, decimal? Total);

public sealed record ContratoRemanenteDetalle(
    int EmpresaId, int ContratoId, int AutorizacionDetalleId, int PartidaId,
    decimal? Enero, decimal? Febrero, decimal? Marzo, decimal? Abril,
    decimal? Mayo, decimal? Junio, decimal? Julio, decimal? Agosto,
    decimal? Septiembre, decimal? Octubre, decimal? Noviembre, decimal? Diciembre);

public sealed record ContratoRemanenteSnapshot(bool Activo, int Estatus, int? PolizaLiberacionId,
    ContratoRemanenteSaldo? Saldo, IReadOnlyList<ContratoRemanenteDetalle> Detalles);

/// <summary>Reads a consistent release snapshot inside the caller's transaction.</summary>
public interface IContratoRemanenteQueries
{
    Task<ContratoRemanenteSnapshot?> ReadLockedAsync(int contratoId, int empresaId, CancellationToken cancellationToken = default);
}
