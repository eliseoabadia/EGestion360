using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using EG.ApiCoreBS.Controllers.General;
using EG.Application.Interfaces.General;
using EG.Common.GenericModel;
using EG.Domain.DTOs.Requests.General;
using EG.Dommain.DTOs.Responses;
using EG.UnidTest.Support;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;

namespace EG.UnidTest.ApiCoreBS;

public sealed class AltaPersonaControllerTests
{
    [Theory]
    [InlineData("Usuario", false)]
    [InlineData("UsuarioNomina", true)]
    [InlineData("Nomina", true)]
    public async Task AuthorizedRequestDelegatesAuthenticatedCompanyAndActor(string modalidad, bool nominaAllowed)
    {
        var service = new Usuarios();
        var result = await Controller(service).AltaPersona(new AltaPersonaRequest { Modalidad = modalidad }, new Permissions(nominaAllowed));
        Assert.IsType<OkObjectResult>(result.Result);
        Assert.Equal((7, 42), service.Context);
        Assert.Equal(modalidad, service.Request!.Modalidad);
    }

    [Theory]
    [InlineData("UsuarioNomina")]
    [InlineData("Nomina")]
    public async Task PayrollPermissionIsRequiredBeforeCallingService(string modalidad)
    {
        var service = new Usuarios();
        var result = await Controller(service).AltaPersona(new AltaPersonaRequest { Modalidad = modalidad }, new Permissions(false));
        Assert.IsType<ForbidResult>(result.Result);
        Assert.Null(service.Request);
    }

    [Fact]
    public async Task BusinessValidationBecomesBadRequest()
    {
        var service = new Usuarios { Fail = true };
        var result = await Controller(service).AltaPersona(new AltaPersonaRequest(), new Permissions(false));
        var error = Assert.IsType<BadRequestObjectResult>(result.Result);
        var response = Assert.IsType<PagedResult<UsuarioResponse>>(error.Value);
        Assert.False(response.Success);
        Assert.Equal("La clave ya pertenece a una persona.", response.Message);
    }

    [Theory]
    [InlineData(0, 7)]
    [InlineData(42, 0)]
    public async Task InvalidContextCannotCreatePerson(int actor, int empresa)
    {
        var service = new Usuarios();
        var controller = Controller(service, actor, empresa);
        var result = await controller.AltaPersona(new AltaPersonaRequest(), new Permissions(false));
        Assert.IsType<ForbidResult>(result.Result);
        Assert.Null(service.Request);
    }

    private static UsuarioController Controller(Usuarios service, int actor = 42, int empresa = 7) =>
        new(service, new FixedUserContext(actor, empresa))
        {
            ControllerContext = new ControllerContext { HttpContext = new DefaultHttpContext() }
        };

    private sealed class Usuarios : IUsuarioAppService
    {
        public bool Fail { get; init; }
        public AltaPersonaRequest? Request { get; private set; }
        public (int Empresa, int Actor) Context { get; private set; }
        public Task AltaPersonaAsync(AltaPersonaRequest request, int empresa, int actor)
        {
            Request = request;
            Context = (empresa, actor);
            if (Fail) throw new ValidationException("La clave ya pertenece a una persona.");
            return Task.CompletedTask;
        }
        public Task<PagedResult<UsuarioResponse>> GetAllAsync() => throw new NotSupportedException();
        public Task<UsuarioResponse> GetByIdAsync(int id) => throw new NotSupportedException();
        public Task<PagedResult<UsuarioResponse>> GetAllPaginadoAsync(PagedRequest request, Func<UsuarioResponse, bool> predicate = null!) => throw new NotSupportedException();
        public Task<PagedResult<UsuarioResponse>> GetByEmpresaIdAsync(int id) => throw new NotSupportedException();
        public Task<UsuarioResponse> CreateAsync(UsuarioDto dto, int actor) => throw new NotSupportedException();
        public Task<UsuarioResponse> UpdateAsync(int id, UsuarioDto dto, int actor) => throw new NotSupportedException();
        public Task<bool> DeleteAsync(int id, int actor) => throw new NotSupportedException();
    }

    private sealed class Permissions(bool allowed) : IAuthorizationService
    {
        public Task<AuthorizationResult> AuthorizeAsync(ClaimsPrincipal user, object? resource, string policyName) =>
            Task.FromResult(allowed && policyName == "Nomina|Empleados|new" ? AuthorizationResult.Success() : AuthorizationResult.Failed());
        public Task<AuthorizationResult> AuthorizeAsync(ClaimsPrincipal user, object? resource, IEnumerable<IAuthorizationRequirement> requirements) =>
            Task.FromResult(AuthorizationResult.Failed());
    }
}
