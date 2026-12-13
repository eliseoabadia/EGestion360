namespace EG.Builder.Commons;

public static class DevelopmentToolGuard
{
    public static void EnsureAllowed(string environmentName)
    {
        if (!string.Equals(environmentName,"Development",StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException("El constructor de código solo puede ejecutarse en el entorno Development.");
    }
}
