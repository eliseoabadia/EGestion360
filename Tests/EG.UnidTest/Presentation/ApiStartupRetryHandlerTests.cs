using System.Net;
using System.Net.Http.Headers;
using EG.Web.Services;

namespace EG.UnidTest.Presentation;

public sealed class ApiStartupRetryHandlerTests
{
    [Theory]
    [InlineData("api/Navigate/42")]
    [InlineData("api/Navigate/claims/42")]
    [InlineData("api/Navigate/version")]
    [InlineData("api/Anios/paginado?page=1")]
    [InlineData("api/Empresa/7")]
    [InlineData("egestion/api/navigate/42")]
    public async Task RestoredSessionReadsRecoverWhenApiStartsLate(string endpoint)
    {
        var transport = new Transport((request, attempt) =>
        {
            Assert.Equal("saved-session", request.Headers.Authorization?.Parameter);
            Assert.Equal("7", Assert.Single(request.Headers.GetValues("X-Empresa-Id")));
            Assert.Equal("3", Assert.Single(request.Headers.GetValues("X-Anio-Presupuestal-Id")));
            if (attempt < 3) throw new HttpRequestException("Connection refused");
            return new(HttpStatusCode.OK);
        });
        var retries = new ImmediateRetries { InnerHandler = transport };
        using var client = new HttpClient(retries) { BaseAddress = new("http://localhost/") };
        using var request = new HttpRequestMessage(HttpMethod.Get, endpoint);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", "saved-session");
        request.Headers.Add("X-Empresa-Id", "7");
        request.Headers.Add("X-Anio-Presupuestal-Id", "3");

        using var response = await client.SendAsync(request);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal(3, transport.Attempts);
        Assert.Equal(new[] { 1, 2 }, retries.Delays);
        Assert.Equal(new Uri(client.BaseAddress, endpoint), request.RequestUri);
    }

    [Theory]
    [InlineData(408)]
    [InlineData(502)]
    [InlineData(503)]
    [InlineData(504)]
    public async Task TemporaryServerFailureIsDisposedBeforeRetry(int status)
    {
        var content = new TrackedContent();
        var transport = new Transport((_, attempt) => attempt == 1
            ? new((HttpStatusCode)status) { Content = content }
            : new(HttpStatusCode.OK));
        using var client = new HttpClient(new ImmediateRetries { InnerHandler = transport });

        using var response = await client.GetAsync("http://localhost/api/Navigate/42");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.True(content.IsDisposed);
        Assert.Equal(2, transport.Attempts);
    }

    [Theory]
    [InlineData(400)]
    [InlineData(401)]
    [InlineData(403)]
    [InlineData(404)]
    [InlineData(429)]
    [InlineData(500)]
    public async Task AuthorizationAndOtherNonTransientFailuresAreReturnedWithoutRetry(int status)
    {
        var transport = new Transport((_, _) => new((HttpStatusCode)status));
        var retries = new ImmediateRetries { InnerHandler = transport };
        using var client = new HttpClient(retries);

        using var response = await client.GetAsync("http://localhost/api/Navigate/42");

        Assert.Equal((HttpStatusCode)status, response.StatusCode);
        Assert.Equal(1, transport.Attempts);
        Assert.Empty(retries.Delays);
    }

    [Theory]
    [InlineData("POST", "api/Navigate/ping")]
    [InlineData("PUT", "api/Empresa/7")]
    [InlineData("DELETE", "api/Anios/3")]
    [InlineData("GET", "api/Requisicion")]
    [InlineData("GET", "api/NavigateOther")]
    public async Task WritesAndUnrelatedReadsAreNeverRetried(string method, string endpoint)
    {
        var transport = new Transport((_, _) => throw new HttpRequestException("offline"));
        var retries = new ImmediateRetries { InnerHandler = transport };
        using var client = new HttpClient(retries);
        using var request = new HttpRequestMessage(new HttpMethod(method), "http://localhost/" + endpoint);

        await Assert.ThrowsAsync<HttpRequestException>(() => client.SendAsync(request));

        Assert.Equal(1, transport.Attempts);
        Assert.Empty(retries.Delays);
    }

    [Fact]
    public async Task OfflineApiStopsAfterBoundedRetriesAndPreservesFailure()
    {
        var failure = new HttpRequestException("API unavailable");
        var transport = new Transport((_, _) => throw failure);
        var retries = new ImmediateRetries { InnerHandler = transport };
        using var client = new HttpClient(retries);

        var actual = await Assert.ThrowsAsync<HttpRequestException>(() => client.GetAsync("http://localhost/api/Navigate/42"));

        Assert.Same(failure, actual);
        Assert.Equal(6, transport.Attempts);
        Assert.Equal(new[] { 1, 2, 3, 4, 5 }, retries.Delays);
    }

    [Fact]
    public async Task ExhaustedRetriesReturnLastServerResponseToCaller()
    {
        var transport = new Transport((_, _) => new(HttpStatusCode.ServiceUnavailable));
        using var client = new HttpClient(new ImmediateRetries { InnerHandler = transport });

        using var response = await client.GetAsync("http://localhost/api/Navigate/42");

        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
        Assert.Equal(6, transport.Attempts);
    }

    [Fact]
    public async Task CancellationStopsRetriesImmediately()
    {
        using var cancellation = new CancellationTokenSource();
        var transport = new Transport((_, _) =>
        {
            cancellation.Cancel();
            return new(HttpStatusCode.ServiceUnavailable);
        });
        using var client = new HttpClient(new ImmediateRetries { InnerHandler = transport });

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
            client.GetAsync("http://localhost/api/Navigate/42", cancellation.Token));

        Assert.Equal(1, transport.Attempts);
    }

    private sealed class ImmediateRetries : ApiStartupRetryHandler
    {
        public List<int> Delays { get; } = [];
        protected override Task DelayBeforeRetryAsync(int retry, CancellationToken cancellationToken)
        {
            cancellationToken.ThrowIfCancellationRequested();
            Delays.Add(retry);
            return Task.CompletedTask;
        }
    }

    private sealed class Transport(Func<HttpRequestMessage, int, HttpResponseMessage> respond) : HttpMessageHandler
    {
        public int Attempts { get; private set; }
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken) =>
            Task.FromResult(respond(request, ++Attempts));
    }

    private sealed class TrackedContent() : StringContent("API starting")
    {
        public bool IsDisposed { get; private set; }
        protected override void Dispose(bool disposing)
        {
            IsDisposed = true;
            base.Dispose(disposing);
        }
    }
}
