using EG.Business.Services;
using EG.Business.Services.Configuracion.Catalogo.Presupuestales;
using EG.Domain.DTOs.Responses.Presupuestales;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;

namespace EG.UnidTest.Business;

public sealed class PresupuestoMatrizSqlTests
{
    [DevelopmentSqlFact]
    public async Task OtherExpenseTypeCannotAuthorizeOrCreateLedgerAndPreservesTransaction()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")
                ?? "Server=.;Database=GestionEmpresarial;Integrated Security=True;TrustServerCertificate=True").Options);
        await using var transaction = await db.Database.BeginTransactionAsync();
        try
        {
            // Reproduce el caso real: existe TG 1 para mobiliario, falta TG 2.
            Assert.True(await db.MatrizConversions.AnyAsync(x => x.Activo && x.FkidAnioSis == 2026 &&
                x.FkidProgramaPres == 1183 && x.FkidPartidaSis == 51101 && x.FkidTipoGastoPres == 1));
            foreach (var matrix in await db.MatrizConversions.Where(x => x.Activo && x.FkidAnioSis == 2026 &&
                         x.FkidProgramaPres == 1183 && x.FkidPartidaSis == 51101 && x.FkidTipoGastoPres == 2).ToListAsync())
                matrix.Activo = false;
            var source = await db.EgresoProyectados.AsNoTracking().SingleAsync(x => x.PkidEgresoProyectado == 1004);
            source.PkidEgresoProyectado = 0;
            source.RowVersion = null!;
            source.Descripcion = "SQLTEST matriz " + Guid.NewGuid().ToString("N");
            source.FkidProgramaPres = 1183;
            source.FkidTipoGastoPres = 2;
            db.EgresoProyectados.Add(source);
            await db.SaveChangesAsync();
            var budgets = await db.EgresoAutorizados.CountAsync();
            var ledgers = await db.Polizas.CountAsync();
            var service = new EgresoAutorizadoOperationsService(null!, null!, db,
                new FixedUserContext(1, 1, 2026), NullLogger<EgresoAutorizadoOperationsService>.Instance);
            for (var attempt = 0; attempt < 2; attempt++)
            {
                var result = await service.CreateAsync(new EgresoAutorizadoResponse
                    { FkidEgresoProyectadoPres = source.PkidEgresoProyectado }, 1);
                Assert.False(result.Success);
                Assert.Equal("INVALID_CONVERSION_MATRIX", result.Code);
                Assert.Contains("tipo de gasto 2", result.Message);
                Assert.Equal(budgets, await db.EgresoAutorizados.CountAsync());
                Assert.Equal(ledgers, await db.Polizas.CountAsync());
                Assert.Equal(1, await db.Database.SqlQueryRaw<int>("SELECT @@TRANCOUNT AS Value").SingleAsync());
            }
        }
        finally { await transaction.RollbackAsync(); }
    }
}
