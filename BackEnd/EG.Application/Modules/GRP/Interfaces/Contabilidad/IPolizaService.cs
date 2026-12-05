using EG.Application.Interfaces.Adquisicion;
using EG.Common.GenericModel;
using EG.Domain.DTOs.Requests.Contabilidad;
using EG.Domain.DTOs.Responses.Contabilidad;

namespace EG.Application.Interfaces.Contabilidad
{
    public interface IPolizaService : IAdquisicionCrudAppService<PolizaResponse>
    {
        Task<PagedResult<bool>> AutorizarAsync(int id);
        Task<PagedResult<bool>> DeleteAsync(int id, int usuarioActual);
        Task<PagedResult<PolizaAiImportPreviewResponse>> PreviewAiImportAsync(PolizaAiImportUploadRequest request, int usuarioActual);
        Task<PagedResult<PolizaAiImportPreviewResponse>> ConfirmAiImportAsync(PolizaAiImportConfirmRequest request, int usuarioActual);
    }
}
