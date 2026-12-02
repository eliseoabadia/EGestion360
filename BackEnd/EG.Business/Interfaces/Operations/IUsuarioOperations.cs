namespace EG.Business.Interfaces.Operations;
public interface IUsuarioOperations

{
    Task AltaPersonaAsync(EG.Domain.DTOs.Requests.General.AltaPersonaRequest request, int empresa, int actor);
    global::System.Threading.Tasks.Task<global::EG.Common.GenericModel.PagedResult<global::EG.Dommain.DTOs.Responses.UsuarioResponse>> GetAllAsync();
    global::System.Threading.Tasks.Task<global::EG.Dommain.DTOs.Responses.UsuarioResponse> GetByIdAsync(global::System.Int32 id);
    global::System.Threading.Tasks.Task<global::EG.Common.GenericModel.PagedResult<global::EG.Dommain.DTOs.Responses.UsuarioResponse>> GetAllPaginadoAsync(global::EG.Common.GenericModel.PagedRequest pageRequest, global::System.Func<global::EG.Dommain.DTOs.Responses.UsuarioResponse,global::System.Boolean> predicate = default);
    global::System.Threading.Tasks.Task<global::EG.Common.GenericModel.PagedResult<global::EG.Dommain.DTOs.Responses.UsuarioResponse>> GetByEmpresaIdAsync(global::System.Int32 empresaId);
    global::System.Threading.Tasks.Task<global::EG.Dommain.DTOs.Responses.UsuarioResponse> CreateAsync(global::EG.Domain.DTOs.Requests.General.UsuarioDto dto, global::System.Int32 usuarioActual);
    global::System.Threading.Tasks.Task<global::EG.Dommain.DTOs.Responses.UsuarioResponse> UpdateAsync(global::System.Int32 id, global::EG.Domain.DTOs.Requests.General.UsuarioDto dto, global::System.Int32 usuarioActual);
    global::System.Threading.Tasks.Task<global::System.Boolean> DeleteAsync(global::System.Int32 id, global::System.Int32 usuarioActual);
}
