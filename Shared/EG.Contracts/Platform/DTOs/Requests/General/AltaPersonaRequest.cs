using System.ComponentModel.DataAnnotations;

namespace EG.Domain.DTOs.Requests.General;

public sealed class AltaPersonaRequest : IValidatableObject
{
    [Required, RegularExpression("^(Usuario|UsuarioNomina|Nomina)$")]
    public string Modalidad { get; set; } = "Usuario";
    [Required, StringLength(15)] public string Clave { get; set; } = "";
    [Required, StringLength(50)] public string Nombre { get; set; } = "";
    [Required, StringLength(50)] public string Paterno { get; set; } = "";
    [StringLength(50)] public string? Materno { get; set; }
    [Required] public DateTime? Nacimiento { get; set; }
    [Required] public DateTime? Inicio { get; set; } = DateTime.Today;
    [EmailAddress, StringLength(250)] public string? Correo { get; set; }
    public string? Password { get; set; }

    public IEnumerable<ValidationResult> Validate(ValidationContext validationContext)
    {
        if (Modalidad != "Nomina" && (string.IsNullOrWhiteSpace(Correo) ||
            string.IsNullOrWhiteSpace(Password) || Password.Length < 8))
            yield return new ValidationResult("Captura un correo y una contraseña de al menos 8 caracteres.",
                [nameof(Correo), nameof(Password)]);
        if (Nacimiento.HasValue && (Nacimiento.Value.Date < new DateTime(1753, 1, 1) ||
            Nacimiento.Value.Date > DateTime.Today))
            yield return new ValidationResult("Revisa la fecha de nacimiento.", [nameof(Nacimiento)]);
        if (Inicio.HasValue && Nacimiento.HasValue && Inicio.Value.Date < Nacimiento.Value.Date)
            yield return new ValidationResult("La fecha de inicio no puede ser anterior al nacimiento.", [nameof(Inicio)]);
    }
}
