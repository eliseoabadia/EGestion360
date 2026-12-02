using System.ComponentModel.DataAnnotations;
using EG.Domain.DTOs.Requests.General;

namespace EG.UnidTest.Application;

public sealed class AltaPersonaValidationTests
{
    [Theory]
    [InlineData("Usuario")]
    [InlineData("UsuarioNomina")]
    [InlineData("Nomina")]
    public void ValidRequestAcceptsEachModality(string modalidad)
    {
        var request = ValidRequest();
        request.Modalidad = modalidad;
        if (modalidad == "Nomina") request.Correo = request.Password = null;
        Assert.Empty(Validate(request));
    }

    [Theory]
    [InlineData("Usuario", null)]
    [InlineData("UsuarioNomina", "corta")]
    [InlineData("Usuario", "        ")]
    public void AccessRequiresPassword(string modalidad, string? password)
    {
        var request = ValidRequest();
        request.Modalidad = modalidad;
        request.Password = password;
        Assert.Contains(Validate(request), result => result.MemberNames.Contains(nameof(request.Password)));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("incorrecto")]
    [InlineData("   ")]
    public void AccessRequiresValidEmail(string? email)
    {
        var request = ValidRequest();
        request.Correo = email;
        Assert.Contains(Validate(request), result => result.MemberNames.Contains(nameof(request.Correo)));
    }

    [Theory]
    [InlineData("Nacimiento", "0001-01-01")]
    [InlineData("Nacimiento", "9999-12-31")]
    [InlineData("Inicio", "1989-12-31")]
    public void DatesRejectUnrepresentableFutureBirthAndInvertedRange(string field, string date)
    {
        var request = ValidRequest();
        typeof(AltaPersonaRequest).GetProperty(field)!.SetValue(request,
            DateTime.ParseExact(date, "yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture));
        Assert.Contains(Validate(request), result => result.MemberNames.Contains(field));
    }

    [Theory]
    [InlineData("Nacimiento")]
    [InlineData("Inicio")]
    public void DatesAreRequired(string field)
    {
        var request = ValidRequest();
        typeof(AltaPersonaRequest).GetProperty(field)!.SetValue(request, null);
        Assert.Contains(Validate(request), result => result.MemberNames.Contains(field));
    }

    [Theory]
    [InlineData("Clave", "   ")]
    [InlineData("Clave", "1234567890123456")]
    [InlineData("Nombre", "   ")]
    [InlineData("Paterno", "   ")]
    [InlineData("Modalidad", "Otra")]
    public void RequiredFieldsAndLengthsAreEnforced(string field, string value)
    {
        var request = ValidRequest();
        typeof(AltaPersonaRequest).GetProperty(field)!.SetValue(request, value);
        Assert.Contains(Validate(request), result => result.MemberNames.Contains(field));
    }

    [Fact]
    public void SameDayBirthAndStartIsAllowed()
    {
        var request = ValidRequest();
        request.Inicio = request.Nacimiento;
        Assert.Empty(Validate(request));
    }

    private static AltaPersonaRequest ValidRequest() => new()
    {
        Modalidad = "Usuario", Clave = "PRUEBA", Nombre = "Prueba", Paterno = "Alta",
        Nacimiento = new DateTime(1990, 1, 1), Inicio = new DateTime(2026, 1, 1),
        Correo = "prueba@example.invalid", Password = "Prueba-12345"
    };

    private static List<ValidationResult> Validate(AltaPersonaRequest request)
    {
        var results = new List<ValidationResult>();
        Validator.TryValidateObject(request, new ValidationContext(request), results, validateAllProperties: true);
        return results;
    }
}
