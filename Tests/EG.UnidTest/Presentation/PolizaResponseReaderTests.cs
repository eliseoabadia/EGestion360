using EG.Web.Models;
using EG.Web.Models.Forms;

namespace EG.UnidTest.Presentation;

public sealed class PolizaResponseReaderTests
{
    [Fact]
    public async Task FailedResponseCannotBecomeSuccessfulEmptyPage()
    {
        await Assert.ThrowsAsync<InvalidOperationException>(() => PolizaResponseReader.ReadAsync(
            () => Task.FromResult(new ApiResponse<string> { Success=false }), () => true));
    }

    [Fact]
    public async Task ChangedSelectionRejectsLateResponse()
    {
        var pending = new TaskCompletionSource<ApiResponse<string>>();
        var current = true;
        var read = PolizaResponseReader.ReadAsync(() => pending.Task, () => current);
        current = false;
        pending.SetResult(new() { Success=true,Items=["Old policy"] });
        await Assert.ThrowsAsync<OperationCanceledException>(() => read);
    }

    [Fact]
    public async Task CancellationBeforeFetchDoesNotSendRequest()
    {
        using var cancellation = new CancellationTokenSource();
        cancellation.Cancel();
        var sent = false;
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => PolizaResponseReader.ReadAsync(() =>
        { sent=true; return Task.FromResult(new ApiResponse<string> { Success=true }); },() => true,cancellation.Token));
        Assert.False(sent);
    }

    [Fact]
    public async Task CancellationAfterFetchDiscardsPayloadAndValidResponseKeepsCount()
    {
        using var cancellation = new CancellationTokenSource();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => PolizaResponseReader.ReadAsync(() =>
        { cancellation.Cancel(); return Task.FromResult(new ApiResponse<string> { Success=true }); },() => true,cancellation.Token));
        var expected = new ApiResponse<string> { Success=true,Items=["Current"],TotalCount=7 };
        var actual = await PolizaResponseReader.ReadAsync(() => Task.FromResult(expected),() => true);
        Assert.Same(expected,actual);
        Assert.Equal(7,actual.TotalCount);
    }
}
