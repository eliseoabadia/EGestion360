namespace EG.Infraestructure.Models;

public partial class Cheque
{
    public DateOnly? FechaCobro { get; set; }
    public string? ReferenciaCobro { get; set; }
    public DateTime? FechaConfirmacionCobro { get; set; }
    public int? UsuarioConfirmacionCobro { get; set; }
}
