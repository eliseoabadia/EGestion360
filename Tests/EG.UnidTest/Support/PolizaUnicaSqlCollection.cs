namespace EG.UnidTest.Support;

// Estas pruebas modifican temporalmente los mismos expedientes históricos.
// El paralelismo entre clases provoca bloqueos ajenos al caso que se valida.
// La prueba específica de concurrencia conserva sus dos conexiones simultáneas.
[CollectionDefinition(Name, DisableParallelization = true)]
public sealed class PolizaUnicaSqlCollection
{
    public const string Name = "Poliza unica SQL";
}
