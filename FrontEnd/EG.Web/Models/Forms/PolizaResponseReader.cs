using EG.Web.Models;

namespace EG.Web.Models.Forms;

public static class PolizaResponseReader
{
    public static async Task<ApiResponse<T>> ReadAsync<T>(Func<Task<ApiResponse<T>>> fetch,
        Func<bool> isCurrent, CancellationToken cancellationToken = default)
    {
        void EnsureCurrent()
        {
            cancellationToken.ThrowIfCancellationRequested();
            if (!isCurrent()) throw new OperationCanceledException("La póliza seleccionada cambió.");
        }
        EnsureCurrent();
        var response = await fetch();
        EnsureCurrent();
        if (response?.Success != true)
            throw new InvalidOperationException("No fue posible cargar la información de la póliza. Actualiza e intenta nuevamente.");
        return response;
    }
}
