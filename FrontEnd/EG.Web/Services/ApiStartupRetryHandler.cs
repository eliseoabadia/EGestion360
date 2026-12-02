using System.Net;

namespace EG.Web.Services;

/// <summary>
/// Gives startup reads time to recover when the browser restores a session
/// before the API has finished starting. Writes and authorization failures
/// are never retried.
/// </summary>
public class ApiStartupRetryHandler : DelegatingHandler
{
    private const int MaxRetries = 5;

    protected override async Task<HttpResponseMessage> SendAsync(
        HttpRequestMessage request, CancellationToken cancellationToken)
    {
        if (!IsStartupRead(request))
            return await base.SendAsync(request, cancellationToken);

        for (var retry = 0; ; retry++)
        {
            cancellationToken.ThrowIfCancellationRequested();
            try
            {
                var response = await base.SendAsync(request, cancellationToken);
                if (retry == MaxRetries || !IsTransient(response.StatusCode))
                    return response;

                response.Dispose();
            }
            catch (HttpRequestException) when (retry < MaxRetries && !cancellationToken.IsCancellationRequested)
            {
                // A refused connection is expected while the API is starting.
            }

            await DelayBeforeRetryAsync(retry + 1, cancellationToken);
        }
    }

    protected virtual Task DelayBeforeRetryAsync(int retry, CancellationToken cancellationToken) =>
        Task.Delay(TimeSpan.FromSeconds(retry), cancellationToken);

    private static bool IsTransient(HttpStatusCode status) => status is
        HttpStatusCode.RequestTimeout or HttpStatusCode.BadGateway or
        HttpStatusCode.ServiceUnavailable or HttpStatusCode.GatewayTimeout;

    private static bool IsStartupRead(HttpRequestMessage request)
    {
        if (request.Method != HttpMethod.Get || request.RequestUri is not { IsAbsoluteUri: true } uri)
            return false;

        var segments = uri.AbsolutePath.Split('/', StringSplitOptions.RemoveEmptyEntries);
        var apiIndex = Array.FindLastIndex(segments, segment =>
            string.Equals(segment, "api", StringComparison.OrdinalIgnoreCase));
        if (apiIndex < 0 || apiIndex + 1 >= segments.Length)
            return false;

        var resource = segments[apiIndex + 1];
        return string.Equals(resource, "Navigate", StringComparison.OrdinalIgnoreCase)
            || string.Equals(resource, "Anios", StringComparison.OrdinalIgnoreCase)
            || string.Equals(resource, "Empresa", StringComparison.OrdinalIgnoreCase);
    }
}
