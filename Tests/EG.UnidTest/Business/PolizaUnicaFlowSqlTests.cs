using EG.Business.Services;
using EG.Business.Services.Contabilidad;
using EG.Business.Services.Contratos;
using EG.Business.Services.CuentasXPagar;
using EG.Domain.DTOs.Requests.Contratos;
using EG.Domain.DTOs.Requests.CuentasXPagar;
using EG.Domain.DTOs.Responses.Contratos;
using EG.Domain.DTOs.Responses.CuentasXPagar;
using EG.Domain.DTOs.Requests.Contabilidad;
using EG.Domain.DTOs.Responses.Contabilidad;
using EG.Infrastructure;
using EG.Infraestructure.Models;
using EG.UnidTest.Support;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;

namespace EG.UnidTest.Business;

[Collection(PolizaUnicaSqlCollection.Name)]
public sealed class PolizaUnicaFlowSqlTests
{
    private readonly FixedUserContext actor = new(1, 1, 2026);

    [DevelopmentSqlFact]
    public async Task InvalidAmountsAndReferencesAreControlledAndNeverCreateMovements()
    {
        await using var db=new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        await using var rollback=await db.Database.BeginTransactionAsync();
        try
        {
            var count=await db.PolizaDetalles.CountAsync();
            var account=await db.CuentaContables.Where(x=>x.Activo && x.FkidEmpresaSis==1).Select(x=>x.PkidCuentaContable).FirstAsync();
            var policy=new Poliza { FkidAnioSis=2026,FkidMesSis=12,FkidTipoPolizaSis=4,
                ClavePoliza="TEST-"+Guid.NewGuid().ToString("N")[..12],NombrePoliza="Validaciones sin persistencia",
                FechaPoliza=DateTime.Today,Activo=true,UsuarioCreacion=1,PermitirModificar=true,Autorizado=false };
            db.Polizas.Add(policy); await db.SaveChangesAsync();
            var service=new PolizaDetalleOperationsService(null!,null!,db,actor);
            var cases=new[] {
                new PolizaDetalleResponse { FkidPolizaConta=policy.PkidPoliza,FkidCuentaContableConta=account,ImporteDebe=-1 },
                new PolizaDetalleResponse { FkidPolizaConta=policy.PkidPoliza,FkidCuentaContableConta=account,ImporteHaber=-1 },
                new PolizaDetalleResponse { FkidPolizaConta=policy.PkidPoliza,FkidCuentaContableConta=account },
                new PolizaDetalleResponse { FkidPolizaConta=policy.PkidPoliza,FkidCuentaContableConta=account,ImporteDebe=1,ImporteHaber=1 },
                new PolizaDetalleResponse { FkidPolizaConta=0,FkidCuentaContableConta=account,ImporteDebe=1 },
                new PolizaDetalleResponse { FkidPolizaConta=int.MaxValue,FkidCuentaContableConta=account,ImporteDebe=1 },
                new PolizaDetalleResponse { FkidPolizaConta=policy.PkidPoliza,FkidCuentaContableConta=0,ImporteDebe=1 },
                new PolizaDetalleResponse { FkidPolizaConta=policy.PkidPoliza,FkidCuentaContableConta=int.MaxValue,ImporteDebe=1 },
                new PolizaDetalleResponse { FkidPolizaConta=policy.PkidPoliza,FkidCuentaContableConta=account,ImporteDebe=1,FkidTipoDetallePolizaSis=int.MaxValue }
            };
            foreach(var request in cases)
            {
                var result=await service.CreateAsync(request,1);
                Assert.False(result.Success);
                Assert.Equal(request.FkidPolizaConta==int.MaxValue ? "NOT_FOUND" : "VALIDATION",result.Code);
                Assert.False(string.IsNullOrWhiteSpace(result.Message));
                Assert.Equal(count,await db.PolizaDetalles.CountAsync());
            }
        }
        finally { await rollback.RollbackAsync(); }
    }

    private GenericService<T, D, R> Service<T, D, R>(EGestionContext db)
        where T : class where D : class where R : class => new(new Repository<T>(db), actor);

    [DevelopmentSqlFact]
    public async Task AssetDisposalAndRetryKeepGeneralPolicyAndDetailedSourceDocument()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        await using var rollback = await db.Database.BeginTransactionAsync();
        try
        {
            var token = Guid.NewGuid().ToString("N")[..12];
            var canonical = await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO=3010").SingleAsync();
            var headers = await db.Polizas.CountAsync();
            var details = await db.PolizaDetalles.CountAsync(x => x.FkidPolizaConta == canonical);
            var asset = await CloneAsync(db, "ALMA.Bien", "PKIdBien", 19296,
                new() { ["Clave"] = "PG-BAJA-" + token, ["Serie"] = token, ["Activo"] = true,
                    ["esContabilizado"] = true, ["EstaResguardado"] = false, ["Resguardo"] = null, ["ResguardoAnterior"] = null, ["FechaResguardado"] = null });
            var disposal = new SqlParameter("@Disposal", System.Data.SqlDbType.Int) { Direction = System.Data.ParameterDirection.Output };
            await db.Database.ExecuteSqlRawAsync("""
                DECLARE @Tipo int,@Estado int,@Inicial int,@Aplicada int,@Area int,@Id int,@Fecha date=CONVERT(date,GETDATE());
                SELECT TOP(1) @Tipo=PKIdTipoBaja,@Estado=FKIdEstadoBienDestino_ALMA FROM ALMA.TipoBaja
                WHERE Activo=1 AND FKIdEstadoBienDestino_ALMA IS NOT NULL ORDER BY PKIdTipoBaja;
                SELECT @Inicial=PKIdEstatusBaja FROM ALMA.EstatusBaja WHERE Activo=1 AND Descripcion=N'INICIAL';
                SELECT @Aplicada=PKIdEstatusBaja FROM ALMA.EstatusBaja WHERE Activo=1 AND Descripcion=N'APLICADA';
                SELECT @Area=FKIdArea_SIS FROM ALMA.Bien WHERE PKIdBien=@Asset;
                EXEC ALMA.SP_MantenimientoBajas @Action=1,@FKIdEmpresa_SIS=1,@FKIdArea_SIS=@Area,
                    @FKIdBien_ALMA=@Asset,@FKIdTipoBaja_ALMA=@Tipo,@FKIdEstatusBaja_ALMA=@Inicial,
                    @FKIdEstadoBienDestino_ALMA=@Estado,@FechaSolicitud=@Fecha,@Cantidad=1,
                    @Motivo=N'Prueba de baja en poliza general',@IdUser=1,@Id=@Id OUTPUT;
                UPDATE ALMA.Bajas SET FKIdAnio_SIS=2026 WHERE PKIdBaja=@Id;
                EXEC ALMA.SP_MantenimientoBajas @Action=4,@PKIdBaja=@Id,@FKIdEmpresa_SIS=1,@FKIdArea_SIS=@Area,
                    @FKIdBien_ALMA=@Asset,@FKIdTipoBaja_ALMA=@Tipo,@FKIdEstatusBaja_ALMA=@Aplicada,
                    @FKIdEstadoBienDestino_ALMA=@Estado,@FechaSolicitud=@Fecha,@FechaBaja=@Fecha,@Cantidad=1,
                    @Motivo=N'Prueba de baja en poliza general',@IdUser=1,@Id=@Id OUTPUT;
                SET @Disposal=@Id;
                """, new SqlParameter("@Asset", asset), disposal);
            var id = (int)disposal.Value;
            Assert.Equal(canonical, await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM ALMA.Bajas WHERE PKIdBaja={id}").SingleAsync());
            Assert.Equal(details + 2, await db.PolizaDetalles.CountAsync(x => x.FkidPolizaConta == canonical));
            await db.Database.ExecuteSqlInterpolatedAsync($"EXEC ALMA.SP_CREATE_PolizaSalidaPatrimonio @PKIdBaja={id}");
            Assert.Equal(details + 2, await db.PolizaDetalles.CountAsync(x => x.FkidPolizaConta == canonical));
            Assert.Equal(headers, await db.Polizas.CountAsync());
            Assert.False((await db.Biens.AsNoTracking().SingleAsync(x => x.PkidBien == asset)).Activo);
            var history = await PolizaHistoryReader.ReadAsync(db, canonical, 1);
            var document = Assert.Single(history.Documents, x => x.Stage == "Baja patrimonial");
            Assert.Equal(canonical, document.PolizaId);
            var source = Assert.Single(history.DocumentLines, x => x.Document.StartsWith("Baja patrimonial:") && x.LineId == id);
            Assert.Contains(source.Fields, x => x.Label == "Motivo" && x.Value == "Prueba de baja en poliza general");
            Assert.Equal(2, history.Entries.Single().Lines.Count(x => x.SourceDocument?.Contains("Baja patrimonial " + id) == true));
        }
        finally { await rollback.RollbackAsync(); }
    }

    [DevelopmentSqlFact]
    public async Task WarehouseCompletedDeliveryAndRetryKeepOneHeaderAndOriginalMovements()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        await using var rollback = await db.Database.BeginTransactionAsync();
        try
        {
            var canonical = await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO=2010").SingleAsync();
            var headers = await db.Polizas.CountAsync();
            var before = await db.PolizaDetalles.CountAsync(x => x.FkidPolizaConta == canonical);
            var exit = await CloneAsync(db, "ALMA.SolicitudSalida", "PKIdSolicitudSalida", 1009,
                new() { ["Folio"] = "TEST-" + Guid.NewGuid().ToString("N")[..12],
                    ["FKIdPoliza_CONTA"] = null, ["Activo"] = true, ["Autorizado"] = true });
            var line = await CloneAsync(db, "ALMA.DetalleSolicitudSalida", "PKIdDetalleSolicitudSalida", 9,
                new() { ["FKIdSolicitudSalida_ALMA"] = exit, ["Activo"] = true,
                    ["CantidadSolicitada"] = 1m, ["CantidadAutorizada"] = 1m,
                    ["CantidadEntregada"] = 1m, ["CantidadPendiente"] = 0m });

            async Task PostAsync()
            {
                var result = new SqlParameter("@Result", System.Data.SqlDbType.Int) { Direction = System.Data.ParameterDirection.Output };
                var error = new SqlParameter("@Error", System.Data.SqlDbType.NVarChar, -1) { Direction = System.Data.ParameterDirection.Output };
                var policy = new SqlParameter("@Policy", System.Data.SqlDbType.Int) { Direction = System.Data.ParameterDirection.Output };
                await db.Database.ExecuteSqlRawAsync("EXEC @Result=ALMA.SP_CREATE_PolizaSalidaAlmacen @Exit,1,@Error OUTPUT,@Policy OUTPUT",
                    new SqlParameter("@Exit", exit), result, error, policy);
                Assert.True((int)result.Value == 0, Convert.ToString(error.Value));
                Assert.Equal(canonical, (int)policy.Value);
            }

            await PostAsync();
            Assert.Equal(before + 2, await db.PolizaDetalles.CountAsync(x => x.FkidPolizaConta == canonical));
            var first = await db.PolizaDetalles.AsNoTracking()
                .Where(x => x.FkidPolizaConta == canonical && x.FkidReferencia == line).ToListAsync();
            Assert.Equal(2, first.Count);
            var firstDebit = first.Sum(x => x.ImporteDebe ?? 0m);
            Assert.True(firstDebit > 0);
            await PostAsync();
            Assert.Equal(before + 2, await db.PolizaDetalles.CountAsync(x => x.FkidPolizaConta == canonical));

            var all = await db.PolizaDetalles.AsNoTracking()
                .Where(x => x.FkidPolizaConta == canonical && x.FkidReferencia == line).ToListAsync();
            Assert.Equal(2, all.Count);
            Assert.Equal(firstDebit, all.Sum(x => x.ImporteDebe ?? 0m));
            Assert.Equal(firstDebit, all.Sum(x => x.ImporteHaber ?? 0m));
            Assert.All(first, x => Assert.Contains(all, y => y.PkidPolizaDetalle == x.PkidPolizaDetalle && y.Activo == true));
            Assert.Equal(headers, await db.Polizas.CountAsync());
            Assert.Equal(before + 2, await db.PolizaDetalles.CountAsync(x => x.FkidPolizaConta == canonical));
            Assert.Equal(canonical, await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM ALMA.SolicitudSalida WHERE PKIdSolicitudSalida={exit}").SingleAsync());
        }
        finally { await rollback.RollbackAsync(); }
    }

    [DevelopmentSqlFact]
    public async Task WarehouseIncompleteDeliveryReportsBusinessErrorAndLeavesNoPostingAfterRollback()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        var headers = await db.Polizas.CountAsync();
        var details = await db.PolizaDetalles.CountAsync();
        await using (var rollback = await db.Database.BeginTransactionAsync())
        {
            try
            {
                var exit = await CloneAsync(db, "ALMA.SolicitudSalida", "PKIdSolicitudSalida", 1009,
                    new() { ["Folio"] = "TEST-" + Guid.NewGuid().ToString("N")[..12],
                        ["FKIdPoliza_CONTA"] = null, ["Activo"] = true, ["Autorizado"] = true });
                await CloneAsync(db, "ALMA.DetalleSolicitudSalida", "PKIdDetalleSolicitudSalida", 9,
                    new() { ["FKIdSolicitudSalida_ALMA"] = exit, ["Activo"] = true,
                        ["CantidadSolicitada"] = 2m, ["CantidadAutorizada"] = 2m,
                        ["CantidadEntregada"] = 1m, ["CantidadPendiente"] = 1m });
                var error = await Assert.ThrowsAsync<SqlException>(() => db.Database.ExecuteSqlInterpolatedAsync(
                    $"EXEC ALMA.SP_CREATE_PolizaSalidaAlmacen @PKIdSolicitudSalida={exit},@IdUser=1"));
                Assert.Contains("surtidos", error.Message);
                Assert.DoesNotContain("Transaction count", error.Message);
            }
            finally { await rollback.RollbackAsync(); }
        }
        Assert.Equal(headers, await db.Polizas.CountAsync());
        Assert.Equal(details, await db.PolizaDetalles.CountAsync());
    }

    [DevelopmentSqlFact]
    public async Task ApprovalRejectsOffsettingStageErrorsAndMissingOriginBeforeAuthorizing()
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        await using var rollback = await db.Database.BeginTransactionAsync();
        try
        {
            var id = await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO=3010").SingleAsync();
            var history = await PolizaHistoryReader.ReadAsync(db, id, 1);
            var candidates = history.Entries.Single().Lines.Where(x => x.Active && x.Debit > 1)
                .GroupBy(x => x.StageId).Take(2).Select(x => x.First()).ToArray();
            Assert.Equal(2, candidates.Length);
            var first = candidates[0];
            var second = candidates[1];
            await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE CONTA.Poliza SET Autorizado=0 WHERE PKIdPoliza={id}; UPDATE CONTA.PolizaDetalle SET ImporteDebe=ImporteDebe+1 WHERE PKIdPolizaDetalle={first.Id}; UPDATE CONTA.PolizaDetalle SET ImporteDebe=ImporteDebe-1 WHERE PKIdPolizaDetalle={second.Id};");
            var service = new PolizaOperationsService(null!, null!, db,
                Microsoft.Extensions.Logging.Abstractions.NullLogger<PolizaOperationsService>.Instance, null!, actor);
            var invalid = await service.AutorizarAsync(id);
            Assert.Equal("UNBALANCED_STAGE", invalid.Code);
            Assert.False(invalid.Success);
            Assert.NotEqual(true, (await db.Polizas.AsNoTracking().SingleAsync(x => x.PkidPoliza == id)).Autorizado);

            await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE CONTA.PolizaDetalle SET ImporteDebe=ImporteDebe-1 WHERE PKIdPolizaDetalle={first.Id}; UPDATE CONTA.PolizaDetalle SET ImporteDebe=ImporteDebe+1 WHERE PKIdPolizaDetalle={second.Id}; DELETE CONTA.PolizaMovimientoEtapa WHERE FKIdPolizaDetalle_CONTA={first.Id};");
            var missingOrigin = await service.AutorizarAsync(id);
            Assert.Equal("UNBALANCED_STAGE", missingOrigin.Code);
            Assert.False(missingOrigin.Success);
            await db.Database.ExecuteSqlInterpolatedAsync($"INSERT CONTA.PolizaMovimientoEtapa(FKIdPolizaDetalle_CONTA,FKIdPolizaEtapa_CONTA) VALUES({first.Id},{first.StageId});");
            Assert.True((await service.AutorizarAsync(id)).Success);
            Assert.Equal("ALREADY_AUTHORIZED", (await service.AutorizarAsync(id)).Code);
        }
        finally { await rollback.RollbackAsync(); }
    }

    [DevelopmentSqlFact]
    public async Task SentGeneralPolicyRejectsNewStageWithoutChangingSignedContent()
    {
        await using var db=new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        await using var rollback=await db.Database.BeginTransactionAsync();
        try
        {
            var canonical=await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO=3010").SingleAsync();
            await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE SIS.EnvioWorkflow SET Estado='ENVIADO',FechaActualizacion=SYSDATETIME() WHERE Proceso='POLIZA_FIRMA' AND EntidadId={canonical}; IF @@ROWCOUNT=0 INSERT SIS.EnvioWorkflow(Proceso,EntidadId,Estado,FechaActualizacion) VALUES('POLIZA_FIRMA',{canonical},'ENVIADO',SYSDATETIME());");
            var stage=new Poliza { FkidAnioSis=2026,FkidMesSis=12,FkidTipoPolizaSis=4,
                ClavePoliza="TEST-FIRMA-"+Guid.NewGuid().ToString("N")[..8],NombrePoliza="Etapa de prueba rechazada",
                FechaPoliza=new DateTime(2026,12,10),Activo=true,UsuarioCreacion=1 };
            db.Polizas.Add(stage);
            await db.SaveChangesAsync();
            await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE PRES.Factura SET FKIdPoliza_CONTA={stage.PkidPoliza} WHERE PKIdFactura=3002");
            var error=await Assert.ThrowsAsync<SqlException>(()=>db.Database.ExecuteSqlInterpolatedAsync($"EXEC CONTA.SP_UnificarPolizaRequisicion 3010,1,1"));
            Assert.Equal(51116,error.Number);
        }
        finally { await rollback.RollbackAsync(); }
    }

    [DevelopmentSqlFact]
    public Task RequestQuotationOrderReceiptInvoiceClcPaymentAndReversalKeepOneHeaderInsideRollback() => RunPurchaseFlowAsync();

    private sealed record PurchaseCase(EGestionContext Db, int Request, int Canonical, int Payment, int Contract,
        int Clc, int Authorization, int Sufficiency, int Order, int OrderLine, int Asset,
        int OriginalHeaders, int OriginalDetails);

    [DevelopmentSqlTheory]
    [InlineData(110)]
    [InlineData(105)]
    public Task ReleaseRechecksCurrentBalanceAndClosesZeroWithoutAccountingStage(int invoicedAmount) =>
        RunPurchaseFlowAsync(releaseInvoiceAmount: invoicedAmount);

    private async Task RunPurchaseFlowAsync(Func<PurchaseCase,Task>? rejectedCase = null, decimal? releaseInvoiceAmount = null)
    {
        await using var db = new EGestionContext(new DbContextOptionsBuilder<EGestionContext>()
            .UseSqlServer(Environment.GetEnvironmentVariable("EG_DEV_SQL_TEST_CONNECTION")!).Options);
        Mapster.TypeAdapterConfig.GlobalSettings.Scan(typeof(EG.Business.Mapping.General.EmpresaMappingProfile).Assembly);
        await using var rollback = await db.Database.BeginTransactionAsync();
        try
        {
            var token = Guid.NewGuid().ToString("N")[..12];
            var headerCount=await db.Polizas.CountAsync();
            var originalDetailCount=await db.PolizaDetalles.CountAsync();
            var sourceAuthorization=await db.Database.SqlQuery<int>($"SELECT FKIdAutorizacionSuficiencia_PRES AS Value FROM PRES.Contrato WHERE PKIdContrato=3014").SingleAsync();
            var sourceSufficiency=await db.Database.SqlQuery<int>($"SELECT FKIdSolicitudSuficiencia_PRES AS Value FROM PRES.AutorizacionSuficiencia WHERE PKIdAutorizacionSuficiencia={sourceAuthorization}").SingleAsync();
            var request = await CloneAsync(db, "ORCO.Requisicion", "PKIdRequisicion", 3010,
                new() { ["FKIdPoliza_CONTA"] = null, ["Descripcion"] = "Prueba PG " + token, ["Activo"] = true,
                    ["FechaRequisicion"]=new DateTime(2026,11,7) });
            var canonical = await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO={request}").SingleAsync();
            var other = await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO=3010").SingleAsync();
            Assert.NotEqual(other, canonical);
            await CloneChildAsync(db,"ORCO.RequisicionPartida","PKIdRequisicionPartida","FKIdRequisicion_ORCO",3010,request);
            var requestLine=await CloneChildAsync(db,"ORCO.RequisicionDetalle","PKIdRequisicionDetalle","FKIdRequisicion_ORCO",3010,request);
            var quotations=new Dictionary<int,int>();
            var quotationLines=new Dictionary<int,int>();
            foreach (var oldQuotation in new[] {3022,3023,3024})
            {
                var quotation=await CloneAsync(db,"ORCO.Cotizacion","PKIdCotizacion",oldQuotation,
                    new() { ["FKIdRequisicion_ORCO"]=request,["FKIdPoliza_CONTA"]=null,["Activo"]=true });
                var oldLine=await db.Database.SqlQuery<int>($"SELECT MIN(PKIdCotizacionDetalle) AS Value FROM ORCO.CotizacionDetalle WHERE FKIdCotizacion_ORCO={oldQuotation}").SingleAsync();
                var quotationLine=await CloneAsync(db,"ORCO.CotizacionDetalle","PKIdCotizacionDetalle",oldLine,
                    new() { ["FKIdCotizacion_ORCO"]=quotation,["FKIdRequisicionDetalle_ORCO"]=requestLine,["Activo"]=true });
                quotations[oldQuotation]=quotation;
                quotationLines[oldQuotation]=quotationLine;
                Assert.Equal(canonical,await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM ORCO.Cotizacion WHERE PKIdCotizacion={quotation}").SingleAsync());
            }
            if (rejectedCase is null)
            {
                var initial = await PolizaHistoryReader.ReadAsync(db,canonical,1);
                Assert.Empty(initial.Entries.SelectMany(x => x.Lines));
                Assert.Contains(initial.DocumentLines,x => x.Document.StartsWith("Requisición:"));
                foreach (var quotation in quotations.Values)
                    Assert.Contains(initial.DocumentLines,x => x.Document.StartsWith($"Cotización {quotation}:"));
                using var report = EG.ApiCoreBS.Reporting.PolizaHistoryReportConfigurator.Create(initial);
                using var output = new MemoryStream();
                report.ExportToText(output,new DevExpress.XtraPrinting.TextExportOptions { Encoding=System.Text.Encoding.UTF8 });
                var text = System.Text.Encoding.UTF8.GetString(output.ToArray());
                Assert.Contains("Esta póliza aún no tiene movimientos contables.",text);
                foreach (var quotation in quotations.Values) Assert.Contains($"Cotización {quotation}:",text);
                var evidence = Environment.GetEnvironmentVariable("EG_INITIAL_POLIZA_EVIDENCE_DIR");
                if (!string.IsNullOrWhiteSpace(evidence))
                {
                    Directory.CreateDirectory(evidence);
                    report.ExportToPdf(Path.Combine(evidence,"Poliza_Inicial_Prueba_Revertida.pdf"));
                }
            }
            var suff = await CloneAsync(db, "PRES.SolicitudSuficiencia", "PKIdSolicitudSuficiencia", sourceSufficiency,
                new() { ["FKIdRequisicion_ORCO"] = request, ["FechaSolicitud"] = new DateTime(2026,11,7), ["Activo"] = true, ["Estatus"] = 1 });
            var suffLine=await CloneChildAsync(db, "PRES.SolicitudSuficienciaDetalle", "PKIdSolicitudSuficienciaDetalle", "FKIdSolicitudSuficiencia_PRES", sourceSufficiency, suff,
                new() { ["FKIdRequisicionDetalle_ORCO"]=requestLine });
            await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE PRES.SolicitudSuficiencia SET Estatus=2 WHERE PKIdSolicitudSuficiencia={suff}");
            var authorization = await CloneAsync(db, "PRES.AutorizacionSuficiencia", "PKIdAutorizacionSuficiencia", sourceAuthorization,
                new() { ["FKIdSolicitudSuficiencia_PRES"] = suff, ["FechaAutorizacion"] = new DateTime(2026,11,7), ["Activo"] = true, ["Estatus"] = 1 });
            var authorizationLine=await CloneChildAsync(db, "PRES.AutorizacionSuficienciaDetalle", "PKIdAutorizacionSuficienciaDetalle", "FKIdAutorizacionSuficiencia_PRES", sourceAuthorization, authorization,
                new() { ["FKIdSolicitudSuficienciaDetalle_PRES"]=suffLine });
            await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE PRES.AutorizacionSuficiencia SET Estatus=2 WHERE PKIdAutorizacionSuficiencia={authorization}");
            var contract = await CloneAsync(db, "PRES.Contrato", "PKIdContrato", 3014,
                new() { ["FKIdAutorizacionSuficiencia_PRES"] = authorization, ["NumeroContrato"] = "PG-" + token,
                    ["FechaContrato"] = new DateTime(2026,11,7), ["FechaInicioVigencia"] = new DateTime(2026,11,7), ["FechaFinVigencia"] = new DateTime(2026,11,30),
                    ["FKIdPoliza_CONTA"] = null, ["FKIdPolizaLiberacion_CONTA"] = null, ["Activo"] = true, ["Estatus"] = 1 });
            var contractLine = await CloneChildAsync(db, "PRES.ContratoDetalle", "PKIdContratoDetalle", "FKIdContrato_PRES", 3014, contract,
                new() { ["FKIdAutorizacionSuficienciaDetalle_PRES"]=authorizationLine });
            var contractService = new EstadoContratoOperationsService(Service<Contrato1, EstadoContratoDto, EstadoContratoResponse>(db),
                Service<VwContrato2, EstadoContratoDto, EstadoContratoResponse>(db), db, actor);
            var commitment = await contractService.AutorizarAsync(contract, 1);
            Assert.True(commitment.Success, commitment.Message);
            Assert.Equal(canonical, (await db.Contratos1.AsNoTracking().SingleAsync(x => x.PkidContrato == contract)).FkidPolizaConta);
            if (rejectedCase is null)
            {
                var committedRows = await db.PolizaDetalles.CountAsync(x => x.FkidPolizaConta == canonical);
                Assert.Equal("LOCKED",(await contractService.AutorizarAsync(contract,1)).Code);
                Assert.Equal(committedRows,await db.PolizaDetalles.CountAsync(x => x.FkidPolizaConta == canonical));
            }
            var order=await CloneAsync(db,"ORCO.OrdenCompra","PKIdOrdenCompra",4015,
                new() { ["FKIdRequisicion_ORCO"]=request,["FKIdCotizacion_ORCO"]=quotations[3022],
                    ["FKIdPoliza_CONTA"]=null,["NumeroOrdenCompra"]="PG-OC-"+token,["FKIdEstatusOrdenCompra_ORCO"]=1,["Activo"]=true });
            var orderLine=await CloneChildAsync(db,"ORCO.OrdenCompraDetalle","PKIdOrdenCompraDetalle","FKIdOrdenCompra_ORCO",4015,order,
                new() { ["FKIdCotizacionDetalle_ORCO"]=quotationLines[3022],["FKIdRequisicionDetalle_ORCO"]=requestLine,["CantidadRecibida"]=0m });
            await CloneChildAsync(db,"ORCO.OrdenCompraPartida","PKIdOrdenCompraPartida","FKIdOrdenCompra_ORCO",4015,order);
            await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE ORCO.OrdenCompra SET FKIdEstatusOrdenCompra_ORCO=2 WHERE PKIdOrdenCompra={order}");
            var asset=await CloneAsync(db,"ALMA.Bien","PKIdBien",19296,
                new() { ["FKIdDetalleOrdenCompra_ORCO"]=orderLine,["Clave"]="PG-"+token,["Serie"]="PG-S-"+token,
                    ["Activo"]=true,["esContabilizado"]=false,["EstaResguardado"]=false,["Resguardo"]=null,["ResguardoAnterior"]=null,["FechaResguardado"]=null });
            await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE ORCO.OrdenCompraDetalle SET CantidadRecibida=CantidadSolicitada WHERE PKIdOrdenCompraDetalle={orderLine}");
            await db.Database.ExecuteSqlInterpolatedAsync($"EXEC ALMA.SP_CerrarRecepcionPatrimonial @DetalleOrdenCompraId={orderLine},@EmpresaId=1,@UsuarioId=1");
            var receiptCount=await db.PolizaDetalles.CountAsync(x=>x.FkidPolizaConta==canonical);
            await db.Database.ExecuteSqlInterpolatedAsync($"EXEC ALMA.SP_CerrarRecepcionPatrimonial @DetalleOrdenCompraId={orderLine},@EmpresaId=1,@UsuarioId=1");
            Assert.Equal(receiptCount,await db.PolizaDetalles.CountAsync(x=>x.FkidPolizaConta==canonical));
            Assert.Equal(canonical,await db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM ORCO.OrdenCompra WHERE PKIdOrdenCompra={order}").SingleAsync());
            var approvalService=new PolizaOperationsService(null!,null!,db,
                Microsoft.Extensions.Logging.Abstractions.NullLogger<PolizaOperationsService>.Instance,null!,actor);
            var approval=await approvalService.AutorizarAsync(canonical);
            Assert.True(approval.Success,approval.Message);
            Assert.Equal(0,await db.Database.SqlQuery<int>($"SELECT COUNT(*) AS Value FROM CONTA.PolizaEtapa WHERE FKIdPoliza_CONTA={canonical} AND Autorizado=0").SingleAsync());
            Assert.Equal(0, await db.Database.SqlQuery<int>($"SELECT COUNT(*) AS Value FROM CONTA.PolizaEtapa E JOIN CONTA.Vw_PolizaContabilizacion P ON P.PKIdPoliza=E.PolizaOrigenId WHERE E.FKIdPoliza_CONTA={canonical} AND E.FechaAutorizacionActual IS NOT NULL AND (P.FechaAutorizacion IS NULL OR P.FechaAutorizacion<>E.FechaAutorizacionActual)").SingleAsync());
            var line = await db.ContratoDetalles.AsNoTracking().SingleAsync(x => x.PkidContratoDetalle == contractLine);
            var originalInvoice = await db.Facturas.AsNoTracking().SingleAsync(x => x.PkidFactura == 3002);
            var supplier = await db.Contratos1.Where(x => x.PkidContrato == contract).Select(x => x.FkidProveedorSis).SingleAsync();
            var invoiceService = new FacturaOperationsService(Service<Factura, FacturaDto, FacturaResponse>(db),
                Service<VwFactura, FacturaDto, FacturaResponse>(db), db, actor);
            var billedAmount = releaseInvoiceAmount ?? 100m;
            var balanceBeforeInvoice = await db.VwEgreCompNoDevs.AsNoTracking().SingleAsync(x => x.PkidContrato == contract);
            var invoice = await invoiceService.CreateAsync(new FacturaResponse {
                FkidEmpresaSis=1,FkidContratoPres=contract,FkidProveedorSis=supplier,
                NumFactura="PG-F-"+token,FechaEmision=originalInvoice.FechaEmision,Total=billedAmount,Subtotal=billedAmount,
                Detalles=[new() { FkidContratoDetallePres=contractLine,FkidPartidaConta=line.FkidPartidaConta,MontoAplicado=billedAmount }]
            },1);
            Assert.True(invoice.Success,invoice.Message);
            var invoiceId=invoice.Data?.PkidFactura ?? invoice.Items!.Single().PkidFactura;
            var invoiceLine=await db.FacturaDetalles.AsNoTracking().SingleAsync(x=>x.FkidFacturaPres==invoiceId);
            var clcService=new CLCOperationsService(Service<Clc,CLCDto,CLCResponse>(db),Service<VwClc,CLCDto,CLCResponse>(db),db,actor);
            var clc=await clcService.CreateAsync(new CLCResponse {
                FkidEmpresaSis=1,FkidContratoPres=contract,FkidProveedorSis=supplier,
                NumClc="PG-C-"+token,FechaSolicitud=originalInvoice.FechaEmision,ImporteTotal=billedAmount,
                Detalles=[new() { FkidContratoDetallePres=contractLine,FkidPartidaConta=line.FkidPartidaConta,Diciembre=billedAmount }],
                Facturas=[new() { FkidFacturaPres=invoiceId,FkidFacturaDetallePres=invoiceLine.PkidFacturaDetalle,MontoAplicado=billedAmount }]
            },1);
            Assert.True(clc.Success,clc.Message);
            var clcId=clc.Data?.PkidClc ?? clc.Items!.Single().PkidClc;
            var clcLine=await db.Clcdetalles.AsNoTracking().SingleAsync(x=>x.FkidClcPres==clcId);
            var originalPayment=await db.Cheques.AsNoTracking().SingleAsync(x=>x.PkidCheque==3015);
            var paymentService=new ChequeOperationsService(Service<Cheque,ChequeDto,ChequeResponse>(db),Service<VwCheque,ChequeDto,ChequeResponse>(db),db,actor);
            var payment=await paymentService.CreateAsync(new ChequeResponse {
                FkidEmpresaSis=1,FkidClcPres=clcId,FkidCuentaBancariaTes=originalPayment.FkidCuentaBancariaTes,
                NumeroCheque="PG-P-"+token,FechaEmision=originalInvoice.FechaEmision,ImporteTotal=billedAmount,Concepto="Prueba PG",
                Partidas=[new() { FkidClcdetallePres=clcLine.PkidClcdetalle,FkidPartidaConta=line.FkidPartidaConta,MontoPagado=billedAmount }]
            },1);
            Assert.True(payment.Success,payment.Message);
            var paymentId=payment.Data?.PkidCheque ?? payment.Items!.Single().PkidCheque;
            Assert.Equal(canonical,(await db.Facturas.AsNoTracking().SingleAsync(x=>x.PkidFactura==invoiceId)).FkidPolizaConta);
            Assert.Equal(canonical,(await db.Clcs.AsNoTracking().SingleAsync(x=>x.PkidClc==clcId)).FkidPolizaConta);
            Assert.Equal(canonical,(await db.Cheques.AsNoTracking().SingleAsync(x=>x.PkidCheque==paymentId)).FkidPolizaConta);
            if (rejectedCase is not null)
            {
                await rejectedCase(new(db, request, canonical, paymentId, contract, clcId, authorization, suff, order, orderLine, asset, headerCount, originalDetailCount));
                return;
            }
            var paymentRowsBefore = await db.PolizaDetalles.AsNoTracking().Where(x => x.FkidPolizaConta == canonical)
                .OrderBy(x => x.PkidPolizaDetalle).Select(x => new { x.PkidPolizaDetalle, x.ImporteDebe, x.ImporteHaber, x.Activo }).ToListAsync();
            var collection = new ConfirmarCobroRequest { FechaCobro = originalInvoice.FechaEmision, Referencia = "PG-COBRO-" + token };
            var foreignPaymentService = new ChequeOperationsService(null!, null!, db, new FixedUserContext(1, 2, 2026));
            Assert.Equal("NOT_FOUND", (await foreignPaymentService.ConfirmarCobroAsync(paymentId, collection)).Code);
            Assert.Equal("VALIDATION", (await paymentService.ConfirmarCobroAsync(paymentId, new())).Code);
            Assert.Equal("INVALID_DATE", (await paymentService.ConfirmarCobroAsync(paymentId, new() { FechaCobro = originalInvoice.FechaEmision.AddDays(-1), Referencia = "Prueba" })).Code);
            Assert.True((await paymentService.ConfirmarCobroAsync(paymentId, collection)).Success);
            var collected = await db.Cheques.AsNoTracking().SingleAsync(x => x.PkidCheque == paymentId);
            Assert.Equal(3, collected.Estatus);
            Assert.Equal(collection.FechaCobro, collected.FechaCobro);
            Assert.Equal(collection.Referencia, collected.ReferenciaCobro);
            Assert.Equal(1, collected.UsuarioConfirmacionCobro);
            Assert.NotNull(collected.FechaConfirmacionCobro);
            Assert.True((await paymentService.ConfirmarCobroAsync(paymentId, collection)).Success);
            Assert.Equal("INVALID_STATUS", (await paymentService.ConfirmarCobroAsync(paymentId, new() { FechaCobro = collection.FechaCobro, Referencia = "Otra referencia" })).Code);
            Assert.Equal(paymentRowsBefore, await db.PolizaDetalles.AsNoTracking().Where(x => x.FkidPolizaConta == canonical)
                .OrderBy(x => x.PkidPolizaDetalle).Select(x => new { x.PkidPolizaDetalle, x.ImporteDebe, x.ImporteHaber, x.Activo }).ToListAsync());
            var rowsBeforeRelease = await db.PolizaDetalles.CountAsync(x => x.FkidPolizaConta == canonical);
            var release=await contractService.LiberarRemanenteAsync(contract,1);
            Assert.True(release.Success,release.Message);
            var releasedRows = await db.PolizaDetalles.CountAsync(x => x.FkidPolizaConta == canonical);
            var releasedHeader = await db.Contratos1.AsNoTracking().SingleAsync(x => x.PkidContrato == contract);
            Assert.False((await contractService.LiberarRemanenteAsync(contract,1)).Success);
            Assert.Equal(releasedRows,await db.PolizaDetalles.CountAsync(x => x.FkidPolizaConta == canonical));
            var repeatedHeader = await db.Contratos1.AsNoTracking().SingleAsync(x => x.PkidContrato == contract);
            Assert.Equal(releasedHeader.FkidPolizaLiberacionConta,repeatedHeader.FkidPolizaLiberacionConta);
            Assert.Equal(releasedHeader.FechaModificacion,repeatedHeader.FechaModificacion);
            Assert.Equal(releasedHeader.Observaciones,repeatedHeader.Observaciones);
            if (releaseInvoiceAmount.HasValue)
            {
                Assert.Equal(110m,balanceBeforeInvoice.Total);
                var remaining = 110m - billedAmount;
                Assert.Equal(rowsBeforeRelease + (remaining == 0 ? 0 : 2), releasedRows);
                var releaseStage = await db.PolizaDetalles.AsNoTracking().Where(x => x.FkidPolizaConta == canonical)
                    .OrderByDescending(x => x.PkidPolizaDetalle).Take(2).ToListAsync();
                if (remaining == 0) Assert.Null(releasedHeader.FkidPolizaLiberacionConta);
                else
                {
                    Assert.Equal(canonical,releasedHeader.FkidPolizaLiberacionConta);
                    Assert.Equal(remaining,releaseStage.Sum(x => x.ImporteDebe ?? 0));
                    Assert.Equal(remaining,releaseStage.Sum(x => x.ImporteHaber ?? 0));
                }
                Assert.Equal(3,releasedHeader.Estatus);
                Assert.Equal(headerCount+1,await db.Polizas.CountAsync());
                return;
            }
            var before=await PolizaHistoryReader.ReadAsync(db,canonical,1);
            Assert.Equal(12,Assert.Single(before.Entries).Lines.Count);
            var reversal=await paymentService.RegresarASolicitudSuficienciaAsync(paymentId,"Prueba integral de reversa de la poliza general");
            Assert.True(reversal.Success,reversal.Message);
            var after=await PolizaHistoryReader.ReadAsync(db,canonical,1);
            Assert.Equal(24,Assert.Single(after.Entries).Lines.Count);
            Assert.Equal(12,after.Entries.Single().Lines.Count(x=>x.IsReversal && x.OriginalDetailId.HasValue));
            var reversedPayment = await db.Cheques.AsNoTracking().SingleAsync(x => x.PkidCheque == paymentId);
            Assert.False(reversedPayment.Activo);
            Assert.Equal(4, reversedPayment.Estatus);
            Assert.Equal(collected.FechaConfirmacionCobro, reversedPayment.FechaConfirmacionCobro);
            Assert.Equal(collected.ReferenciaCobro, reversedPayment.ReferenciaCobro);
            Assert.Equal(collected.FechaCobro, reversedPayment.FechaCobro);
            Assert.Equal(collected.UsuarioConfirmacionCobro, reversedPayment.UsuarioConfirmacionCobro);
            var paymentHistory = Assert.Single(after.Documents, x => x.Stage == "Cheque");
            Assert.Contains("inactivo", paymentHistory.Status, StringComparison.OrdinalIgnoreCase);
            Assert.Contains(collection.Referencia, paymentHistory.Status);
            foreach (var stage in new[] { "Autorización de suficiencia", "Compromiso", "Orden de compra", "Factura / devengado", "CLC / ejercido" })
                Assert.Contains("inactivo", Assert.Single(after.Documents, x => x.Stage == stage).Status, StringComparison.OrdinalIgnoreCase);
            Assert.Equal("NOT_FOUND", (await paymentService.ConfirmarCobroAsync(paymentId, collection)).Code);
            var repeat=await paymentService.RegresarASolicitudSuficienciaAsync(paymentId,"Reintento de la prueba de reversa sin duplicados");
            Assert.True(repeat.Success,repeat.Message);
            Assert.Equal(24,await db.PolizaDetalles.CountAsync(x=>x.FkidPolizaConta==canonical));
            Assert.Equal(headerCount+1,await db.Polizas.CountAsync());
            Assert.False((await db.Biens.AsNoTracking().SingleAsync(x=>x.PkidBien==asset)).Activo);
            Assert.Equal(11,(await db.Polizas.AsNoTracking().SingleAsync(x=>x.PkidPoliza==canonical)).FkidMesSis);
            var periodLines=await db.Database.SqlQuery<int>($"SELECT COUNT(*) AS Value FROM CONTA.Vw_DetalleContabilizacion D JOIN CONTA.Vw_PolizaContabilizacion P ON P.PKIdPoliza=D.FKIdPoliza_CONTA JOIN CONTA.PolizaDetalle Original ON Original.PKIdPolizaDetalle=D.PKIdPolizaDetalle WHERE Original.FKIdPoliza_CONTA={canonical} AND P.FKIdMes_SIS=12 AND P.Autorizado=1").SingleAsync();
            Assert.Equal(24,periodLines);
            var capitalLines=await db.Database.SqlQuery<int>($"SELECT COUNT(*) AS Value FROM CONTA.Vw_DetalleContabilizacion D JOIN CONTA.Vw_PolizaContabilizacion P ON P.PKIdPoliza=D.FKIdPoliza_CONTA JOIN CONTA.PolizaDetalle Original ON Original.PKIdPolizaDetalle=D.PKIdPolizaDetalle WHERE Original.FKIdPoliza_CONTA={canonical} AND P.FKIdTipoPoliza_SIS=1").SingleAsync();
            Assert.Equal(4,capitalLines);
            var detailsService=new PolizaDetalleOperationsService(Service<PolizaDetalle,PolizaDetalleDto,PolizaDetalleResponse>(db),
                Service<VwPolizaDetalle,PolizaDetalleDto,PolizaDetalleResponse>(db),db,actor);
            var reversedLine=after.Entries.Single().Lines.First(x=>x.IsReversal);
            var presented=await detailsService.GetByIdAsync(reversedLine.Id);
            Assert.True(presented.Success,presented.Message);
            Assert.True(presented.Data!.EsReversa);
            Assert.Equal(reversedLine.OriginalDetailId,presented.Data.DetalleOriginalId);
            Assert.StartsWith("Reversa",presented.Data.DocumentoOrigen);
            Assert.Equal("LOCKED",(await detailsService.CreateAsync(new() { FkidPolizaConta=canonical,ImporteDebe=1 },1)).Code);
            Assert.Equal("LOCKED",(await approvalService.UpdateAsync(canonical,new(),1)).Code);
            Assert.Equal("LOCKED",(await approvalService.DeleteAsync(canonical)).Code);
            Assert.Single(await db.Polizas.Where(x=>x.PkidPoliza==canonical).ToListAsync());
            Assert.True((await db.Requisicions.AsNoTracking().SingleAsync(x=>x.PkidRequisicion==request)).Activo);
        }
        finally { if (rollback.GetDbTransaction().Connection is not null) await rollback.RollbackAsync(); }
    }

    [DevelopmentSqlFact]
    public Task ReversalServiceReportsReadableMissingChainWithoutPartialWrites() => RunPurchaseFlowAsync(async f =>
    {
        await f.Db.Database.ExecuteSqlInterpolatedAsync($"UPDATE PRES.CLC SET Activo=0 WHERE PKIdCLC={f.Clc}");
        var service=new ChequeOperationsService(null!,null!,f.Db,actor);
        var result=await service.RegresarASolicitudSuficienciaAsync(f.Payment,"Prueba controlada de cadena incompleta");
        Assert.False(result.Success);
        Assert.Equal("BUSINESS_RULE",result.Code);
        Assert.Contains("cadena",result.Message,StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("\u00c3\u00b3",result.Message);
        Assert.Equal(f.OriginalHeaders,await f.Db.Polizas.CountAsync());
        Assert.Equal(f.OriginalDetails,await f.Db.PolizaDetalles.CountAsync());
    });

    [DevelopmentSqlTheory]
    [InlineData("invalid-id",51000)]
    [InlineData("invalid-user",51000)]
    [InlineData("short-reason",51001)]
    [InlineData("foreign-company",51002)]
    [InlineData("inactive-payment",51002)]
    [InlineData("unapproved-payment",51002)]
    [InlineData("inactive-request",51015)]
    [InlineData("missing-chain",51003)]
    [InlineData("multiple-orders",51014)]
    [InlineData("shared-payment",51005)]
    [InlineData("shared-clc",51006)]
    [InlineData("shared-contract",2601)]
    [InlineData("shared-authorization",51008)]
    [InlineData("closed-stock",51015)]
    [InlineData("no-movements",51009)]
    [InlineData("unbalanced-stage",51010)]
    [InlineData("missing-year",51012)]
    [InlineData("assigned-asset",51016)]
    [InlineData("signature-pending",51116)]
    public Task ReversalRejectsControlledErrorsWithoutPersistingPartialChanges(string scenario, int expected) =>
        RunPurchaseFlowAsync(async f =>
        {
            var db=f.Db;
            switch(scenario)
            {
                case "inactive-payment": await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE PRES.Cheque SET Activo=0 WHERE PKIdCheque={f.Payment}"); break;
                case "unapproved-payment": await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE CONTA.PolizaEtapa SET Autorizado=0 WHERE FKIdPoliza_CONTA={f.Canonical}"); break;
                case "inactive-request":
                    var lockedRequest = await Assert.ThrowsAsync<SqlException>(()=>db.Database.ExecuteSqlInterpolatedAsync($"UPDATE ORCO.Requisicion SET Activo=0 WHERE PKIdRequisicion={f.Request}"));
                    Assert.Equal(expected,lockedRequest.Number);
                    return;
                case "missing-chain": await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE PRES.CLC SET Activo=0 WHERE PKIdCLC={f.Clc}"); break;
                case "multiple-orders": await CloneAsync(db,"ORCO.OrdenCompra","PKIdOrdenCompra",f.Order,new() { ["NumeroOrdenCompra"]="TEST-"+Guid.NewGuid().ToString("N")[..10] }); break;
                case "shared-payment": await CloneAsync(db,"PRES.Cheque","PKIdCheque",f.Payment,new() { ["NumeroCheque"]="TEST-"+Guid.NewGuid().ToString("N")[..10] }); break;
                case "shared-clc": await CloneAsync(db,"PRES.CLC","PKIdCLC",f.Clc,new() { ["NumCLC"]="TEST-"+Guid.NewGuid().ToString("N")[..10] }); break;
                case "shared-contract":
                    var contractsBefore=await db.Contratos1.CountAsync();
                    var duplicateContract=await Assert.ThrowsAsync<SqlException>(()=>CloneAsync(db,"PRES.Contrato","PKIdContrato",f.Contract,new() { ["NumeroContrato"]="TEST-"+Guid.NewGuid().ToString("N")[..10] }));
                    Assert.Equal(expected,duplicateContract.Number);
                    Assert.Equal(contractsBefore,await db.Contratos1.CountAsync());
                    return;
                case "shared-authorization":
                    var additionalAuth=await CloneAsync(db,"PRES.AutorizacionSuficiencia","PKIdAutorizacionSuficiencia",f.Authorization,new() { ["Estatus"]=1 });
                    await CloneChildAsync(db,"PRES.AutorizacionSuficienciaDetalle","PKIdAutorizacionSuficienciaDetalle","FKIdAutorizacionSuficiencia_PRES",f.Authorization,additionalAuth);
                    break;
                case "closed-stock": await CloneAsync(db,"ALMA.Almacen","PKIdAlmacen",1009,new() { ["FKIdDetalleOrdenCompra_ORCO"]=f.OrderLine,["InventarioCerrado"]=true,["Activo"]=true,["Clave"]="TEST-"+Guid.NewGuid().ToString("N")[..10] }); break;
                case "no-movements": await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE CONTA.PolizaDetalle SET Activo=0 WHERE FKIdPoliza_CONTA={f.Canonical}"); break;
                case "unbalanced-stage": await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE CONTA.PolizaDetalle SET ImporteDebe=ImporteDebe+1 WHERE PKIdPolizaDetalle=(SELECT MIN(PKIdPolizaDetalle) FROM CONTA.PolizaDetalle WHERE FKIdPoliza_CONTA={f.Canonical} AND ImporteDebe>0)"); break;
                case "missing-year": await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE SIS.Anio SET Activo=0 WHERE Clave=YEAR(GETDATE())"); break;
                case "assigned-asset": await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE ALMA.Bien SET EstaResguardado=1,Resguardo=1003 WHERE PKIdBien={f.Asset}"); break;
                case "signature-pending": await db.Database.ExecuteSqlInterpolatedAsync($"INSERT SIS.EnvioWorkflow(Proceso,EntidadId,Estado,FechaActualizacion) VALUES('POLIZA_FIRMA',{f.Canonical},'ENVIADO',SYSDATETIME())"); break;
            }
            var before = await db.PolizaDetalles.AsNoTracking().Where(x=>x.FkidPolizaConta==f.Canonical)
                .OrderBy(x=>x.PkidPolizaDetalle).Select(x=>new { x.PkidPolizaDetalle,x.ImporteDebe,x.ImporteHaber,x.Activo }).ToListAsync();
            var payment = scenario=="invalid-id" ? 0 : f.Payment;
            var company = scenario=="foreign-company" ? 2 : 1;
            var user = scenario=="invalid-user" ? 0 : 1;
            var reason = scenario=="short-reason" ? "corto" : "Prueba controlada de rechazo sin efectos parciales";
            var error=await Assert.ThrowsAsync<SqlException>(()=>db.Database.ExecuteSqlInterpolatedAsync(
                $"EXEC PRES.SP_RegresarChequeASolicitudSuficiencia {payment},{company},{reason},{user}"));
            Assert.Equal(expected,error.Number);
            if(await db.Polizas.AsNoTracking().AnyAsync(x=>x.PkidPoliza==f.Canonical))
            {
                Assert.Equal(before,await db.PolizaDetalles.AsNoTracking().Where(x=>x.FkidPolizaConta==f.Canonical)
                    .OrderBy(x=>x.PkidPolizaDetalle).Select(x=>new { x.PkidPolizaDetalle,x.ImporteDebe,x.ImporteHaber,x.Activo }).ToListAsync());
                Assert.Equal(0,await db.Database.SqlQuery<int>($"SELECT COUNT(*) AS Value FROM PRES.RegresoChequeSuficiencia WHERE FKIdCheque_PRES={f.Payment}").SingleAsync());
            }
            else
            {
                Assert.Equal(f.OriginalHeaders,await db.Polizas.CountAsync());
                Assert.Equal(f.OriginalDetails,await db.PolizaDetalles.CountAsync());
            }
        });

    private static async Task<int> CloneChildAsync(EGestionContext db,string table,string key,string parent,int oldParent,int newParent,Dictionary<string,object?>? overrides=null)
    {
        var query=$"SELECT MIN([{key}]) AS Value FROM {table} WHERE [{parent}]=@Parent";
        var source=await db.Database.SqlQueryRaw<int>(query,new SqlParameter("@Parent",oldParent)).SingleAsync();
        var values=overrides??new Dictionary<string,object?>();
        values[parent]=newParent;
        values["Activo"]=true;
        return await CloneAsync(db,table,key,source,values);
    }

    private static async Task<int> CloneAsync(EGestionContext db,string table,string key,int source,Dictionary<string,object?> changes)
    {
        var columns=await db.Database.SqlQueryRaw<string>("SELECT name AS Value FROM sys.columns WHERE object_id=OBJECT_ID(@Table) AND is_identity=0 AND is_computed=0 AND system_type_id<>189 ORDER BY column_id",new SqlParameter("@Table",table)).ToListAsync();
        Assert.All(changes.Keys,x=>Assert.Contains(x,columns));
        var args=new List<object> { new SqlParameter("@Source",source) };
        var selects=columns.Select(c=> {
            if(!changes.TryGetValue(c,out var value)) return "["+c+"]";
            var name="@P"+args.Count; args.Add(new SqlParameter(name,value??DBNull.Value)); return name;
        }).ToArray();
        var sql=$"DECLARE @Id TABLE(Id int); INSERT {table} ({string.Join(',',columns.Select(c=>'['+c+']'))}) OUTPUT INSERTED.[{key}] INTO @Id SELECT {string.Join(',',selects)} FROM {table} WHERE [{key}]=@Source; SELECT Id AS Value FROM @Id;";
        var result=await db.Database.SqlQueryRaw<int>(sql,args.ToArray()).ToListAsync();
        Assert.True(result.Count==1,$"No se clono {table} con origen {source}.");
        return result.Single();
    }
}
