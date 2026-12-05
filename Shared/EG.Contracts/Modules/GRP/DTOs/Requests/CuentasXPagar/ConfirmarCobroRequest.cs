namespace EG.Domain.DTOs.Requests.CuentasXPagar;

public sealed class ConfirmarCobroRequest
{
    public DateOnly? FechaCobro { get; set; }
    public string Referencia { get; set; } = string.Empty;
}
