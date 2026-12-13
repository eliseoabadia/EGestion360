using EG.Builder.Commons;

namespace EG.UnidTest.ApiCoreBS;

public sealed class DevelopmentToolGuardTests
{
    [Theory]
    [InlineData("Production")]
    [InlineData("Staging")]
    [InlineData("")]
    public void CodeGeneratorCannotStartOutsideDevelopment(string environment) =>
        Assert.Throws<InvalidOperationException>(() => DevelopmentToolGuard.EnsureAllowed(environment));

    [Theory]
    [InlineData("Development")]
    [InlineData("development")]
    public void ExplicitDevelopmentIsAllowed(string environment) => DevelopmentToolGuard.EnsureAllowed(environment);
}
