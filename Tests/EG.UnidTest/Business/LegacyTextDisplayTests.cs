using EG.Common.Util;

namespace EG.UnidTest.Business;

public sealed class LegacyTextDisplayTests
{
    [Theory]
    [InlineData("ReversiÃ³n de obligación", "Reversión de obligación")]
    [InlineData("ObligaciÃ³n con proveedor", "Obligación con proveedor")]
    [InlineData("José · factura 100.00", "José · factura 100.00")]
    [InlineData("Ã", "Ã")]
    [InlineData(null, "")]
    public void RepairsDisplayWithoutChangingCorrectUnicode(string? source,string expected) =>
        Assert.Equal(expected,LegacyTextDisplay.Normalize(source));
}
