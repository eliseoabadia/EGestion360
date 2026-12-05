using EG.Business.Services;
using EG.Business.Services.CuentasXPagar;
using EG.Domain.DTOs.Requests.CuentasXPagar;
using EG.Domain.DTOs.Responses.CuentasXPagar;
using EG.Infrastructure;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.EntityFrameworkCore;

namespace EG.UnidTest.Business;

public sealed class ChequeCobroSqlTests
{
    private static EGestionContext Open() => new(new DbContextOptionsBuilder<EGestionContext>()
        .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")
            ?? "Server=.;Database=GestionEmpresarial;Integrated Security=True;TrustServerCertificate=True").Options);

    private static ChequeOperationsService Service(EGestionContext db, int company = 1)
    {
        Mapster.TypeAdapterConfig.GlobalSettings.Scan(typeof(EG.Business.Mapping.General.EmpresaMappingProfile).Assembly);
        var actor = new FixedUserContext(1, company, 2026);
        return new(new GenericService<Cheque, ChequeDto, ChequeResponse>(new Repository<Cheque>(db), actor),
            new GenericService<VwCheque, ChequeDto, ChequeResponse>(new Repository<VwCheque>(db), actor), db, actor);
    }

    [DevelopmentSqlFact]
    public async Task PostedCreationStaysRegisteredAndConfirmationIsAuditedWithoutAnotherJournal()
    {
        await using var db = Open();
        await using var rollback = await db.Database.BeginTransactionAsync();
        try
        {
            // Use an existing eligible CLC without reopening the completed purchase fixture.
            var existing = await db.Cheques.SingleAsync(x => x.PkidCheque == 1012 && x.NumeroCheque == "HP261204-PAG01");
            var clc = await db.Clcs.FirstAsync(x => x.Activo && x.FkidEmpresaSis == 1 && x.Estatus == 3
                && x.FkidContratoPresNavigation.Estatus == 2
                && x.FkidContratoPresNavigation.FkidAutorizacionSuficienciaPresNavigation.FkidSolicitudSuficienciaPresNavigation.FkidRequisicionOrcoNavigation.FkidAnioSis == 2026
                && !db.Cheques.Any(c => c.Activo && c.FkidClcPres == x.PkidClc));
            var lines = await db.Clcdetalles.AsNoTracking().Where(x => x.FkidClcPres == clc.PkidClc && x.Activo).ToListAsync();
            var service = Service(db);
            var before = await db.Polizas.CountAsync();
            var create = await service.CreateAsync(new ChequeResponse
            {
                FkidEmpresaSis = 1, FkidClcPres = clc.PkidClc, FkidCuentaBancariaTes = existing.FkidCuentaBancariaTes,
                NumeroCheque = "DEVCOBRO-" + Guid.NewGuid().ToString("N"), FechaEmision = existing.FechaEmision,
                Concepto = "Prueba de cobro con reversión de transacción", ImporteTotal = clc.ImporteTotal,
                Estatus = 3, Activo = true,
                Partidas = lines.Select(x => new ChequePartidaResponse { FkidClcdetallePres = x.PkidClcdetalle,
                    FkidPartidaConta = x.FkidPartidaConta, MontoPagado = x.Total ?? 0, Activo = true }).ToList()
            }, 1);
            Assert.True(create.Success, create.Message);
            var row = create.Data ?? Assert.Single(create.Items);
            Assert.Equal(1, row.Estatus); // Even when the caller submitted Cobrado.
            Assert.Null(row.FechaCobro);
            Assert.Equal(before + 1, await db.Polizas.CountAsync());
            Assert.Equal("INVALID_STATUS", (await service.CreateAsync(row, 1)).Code);
            Assert.Equal("LOCKED", (await service.UpdateAsync(row.PkidCheque, row, 1)).Code);
            Assert.Equal("LOCKED", (await service.DeleteAsync(row.PkidCheque)).Code);
            var detailService = new ChequePartidaOperationsService(null!, null!, db, new FixedUserContext(1,1,2026));
            var part = await db.ChequePartidas.AsNoTracking().FirstAsync(x => x.FkidChequePres == row.PkidCheque);
            Assert.Equal("LOCKED", (await detailService.DeleteAsync(part.PkidChequePartida)).Code);
            Assert.Equal("VALIDATION", (await service.ConfirmarCobroAsync(row.PkidCheque, new())).Code);
            Assert.Equal("INVALID_DATE", (await service.ConfirmarCobroAsync(row.PkidCheque, new() { FechaCobro = row.FechaEmision.AddDays(-1), Referencia = "Prueba" })).Code);
            Assert.Equal("NOT_FOUND", (await Service(db,2).ConfirmarCobroAsync(row.PkidCheque, new() { FechaCobro = row.FechaEmision, Referencia = "Prueba" })).Code);
            var request = new ConfirmarCobroRequest { FechaCobro = row.FechaEmision, Referencia = "DEVTEST-COMPROBANTE" };
            var confirmed = await service.ConfirmarCobroAsync(row.PkidCheque, request);
            Assert.True(confirmed.Success, confirmed.Message);
            var persisted = await db.Cheques.AsNoTracking().SingleAsync(x => x.PkidCheque == row.PkidCheque);
            Assert.Equal(3, persisted.Estatus);
            Assert.Equal(request.FechaCobro, persisted.FechaCobro);
            Assert.Equal(request.Referencia, persisted.ReferenciaCobro);
            Assert.Equal(1, persisted.UsuarioConfirmacionCobro);
            Assert.NotNull(persisted.FechaConfirmacionCobro);
            Assert.Equal(row.FkidPolizaConta, persisted.FkidPolizaConta);
            Assert.True((await service.ConfirmarCobroAsync(row.PkidCheque, request)).Success);
            Assert.Equal("INVALID_STATUS", (await service.ConfirmarCobroAsync(row.PkidCheque, new() { FechaCobro = row.FechaEmision, Referencia = "Otra referencia" })).Code);
            Assert.Equal(before + 1, await db.Polizas.CountAsync());
        }
        finally { await rollback.RollbackAsync(); }
    }
}
