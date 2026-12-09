using EG.Business.Interfaces;
using EG.Business.Services.Adquisicion;
using EG.Business.Services;
using EG.Common.GenericModel;
using EG.Domain.DTOs.Requests.Presupuestales;
using EG.Domain.DTOs.Responses.Presupuestales;
using EG.Domain.Interfaces;
using EG.Infraestructure.Models;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using System.Data;

namespace EG.Business.Services.Configuracion.Catalogo.Presupuestales
{
    public class EgresoAutorizadoOperationsService
        : StoredProcedureCrudOperationsService<EgresoAutorizado, VwEgresoAutorizado, EgresoAutorizadoDto, EgresoAutorizadoResponse>,
            IEgresoAutorizadoOperations
    {
        private const string StoredProcedure = "PRES.SP_MantenimientoEgresoAutorizado";
        private readonly EGestionContext _context;
        private readonly IUserContextService _userContext;
        private readonly ILogger<EgresoAutorizadoOperationsService> _logger;

        public EgresoAutorizadoOperationsService(
            GenericService<EgresoAutorizado, EgresoAutorizadoDto, EgresoAutorizadoResponse> service,
            GenericService<VwEgresoAutorizado, EgresoAutorizadoDto, EgresoAutorizadoResponse> serviceView,
            EGestionContext context,
            IUserContextService userContext,
            ILogger<EgresoAutorizadoOperationsService> logger)
            : base(
                service,
                serviceView,
                context,
                "PkidEgresoAutorizado",
                "Presupuesto autorizado",
                (dto, id) => dto.PkidEgresoAutorizado = id,
                StoredProcedure,
                response => response.PkidEgresoAutorizado,
                BuildParameters)
        {
            _context = context;
            _userContext = userContext;
            _logger = logger;
        }

        public override Task<PagedResult<EgresoAutorizadoResponse>> CreateAsync(EgresoAutorizadoResponse response, int usuarioActual)
        {
            if (!response.FkidEgresoProyectadoPres.HasValue || response.FkidEgresoProyectadoPres.Value <= 0)
                return Task.FromResult(Failure("El presupuesto autorizado debe originarse en un anteproyecto activo.", "INVALID_OPERATION"));

            response.FkidEmpresaSis = _userContext.GetCurrentEmpresaId();
            response.FechaAutorizacion = DateTime.Now;
            response.UsuarioAutorizacion = usuarioActual;
            return CrearAutorizacionCapturadaAsync(response, usuarioActual);
        }

        public override async Task<PagedResult<EgresoAutorizadoResponse>> UpdateAsync(
            int id,
            EgresoAutorizadoResponse response,
            int usuarioActual)
        {
            await Task.CompletedTask;
            return Locked("El presupuesto autorizado es de solo lectura. Para corregirlo, regresalo al anteproyecto si no tiene movimientos posteriores.");
        }

        public override async Task<PagedResult<bool>> DeleteAsync(int id)
        {
            await Task.CompletedTask;
            return BoolFailure("El presupuesto autorizado no se elimina directamente. Usa regresar a anteproyecto.", "LOCKED");
        }

        public async Task<PagedResult<bool>> RegresarAProyectadoAsync(int pkidEgresoAutorizado, int usuarioActual)
        {
            try
            {
                var empresaId = _userContext.GetCurrentEmpresaId();
                var strategy = _context.Database.CreateExecutionStrategy();
                return await strategy.ExecuteAsync(async () =>
                {
                    await using var transaction = await _context.Database.BeginTransactionAsync();
                    var autorizado = await _context.EgresoAutorizados
                        .FirstOrDefaultAsync(x => x.PkidEgresoAutorizado == pkidEgresoAutorizado &&
                                                  x.FkidEmpresaSis == empresaId && x.Activo);

                    if (autorizado == null)
                        return BoolFailure($"Presupuesto autorizado no encontrado para la empresa actual.", "NOT_FOUND");

                    if (!autorizado.FkidEgresoProyectadoPres.HasValue)
                        return BoolFailure("El presupuesto autorizado no proviene de un anteproyecto.", "INVALID_OPERATION");

                    var proyectadoActivo = await _context.EgresoProyectados.AsNoTracking().AnyAsync(x =>
                        x.PkidEgresoProyectado == autorizado.FkidEgresoProyectadoPres.Value &&
                        x.FkidEmpresaSis == empresaId && x.Activo);

                    if (!proyectadoActivo)
                        return BoolFailure("El anteproyecto origen no existe o no pertenece a la empresa actual.", "NOT_FOUND");

                    if (await _context.Requisicions.AsNoTracking().AnyAsync(x =>
                            x.FkidEgresoAutorizadoPres == pkidEgresoAutorizado && x.FkidEmpresaSis == empresaId && x.Activo))
                        return BoolFailure("No se puede regresar: el presupuesto tiene requisiciones activas.", "HAS_REQUISITIONS");

                    if (await _context.EgreAdecuacionDetalles.AsNoTracking().AnyAsync(x =>
                            x.FkidEgresoAutorizadoPres == pkidEgresoAutorizado && x.Activo))
                        return BoolFailure("No se puede regresar: el presupuesto tiene adecuaciones activas.", "HAS_ADJUSTMENTS");

                    var now = DateTime.Now;
                    autorizado.Activo = false;
                    autorizado.UsuarioModificacion = usuarioActual;
                    autorizado.FechaModificacion = now;

                    if (autorizado.FkidPolizaConta.HasValue)
                    {
                        var detalles = await _context.PolizaDetalles.Where(x =>
                            x.FkidPolizaConta == autorizado.FkidPolizaConta.Value &&
                            x.FkidReferencia == pkidEgresoAutorizado && x.Activo).ToListAsync();
                        foreach (var detalle in detalles)
                        {
                            detalle.Activo = false;
                            detalle.UsuarioModificacion = usuarioActual;
                            detalle.FechaModificacion = now;
                        }
                    }

                    await _context.SaveChangesAsync();

                    if (autorizado.FkidPolizaConta.HasValue)
                    {
                        var poliza = await _context.Polizas.FirstOrDefaultAsync(x =>
                            x.PkidPoliza == autorizado.FkidPolizaConta.Value && x.Activo);
                        if (poliza != null)
                        {
                            var saldos = await _context.PolizaDetalles.AsNoTracking()
                                .Where(x => x.FkidPolizaConta == poliza.PkidPoliza && x.Activo)
                                .GroupBy(_ => 1)
                                .Select(g => new { Debe = g.Sum(x => x.ImporteDebe ?? 0m), Haber = g.Sum(x => x.ImporteHaber ?? 0m), Total = g.Count() })
                                .FirstOrDefaultAsync();
                            poliza.EstaBalanceado = saldos == null || saldos.Debe == saldos.Haber;
                            poliza.Activo = saldos is { Total: > 0 };
                            poliza.UsuarioModificacion = usuarioActual;
                            poliza.FechaModificacion = now;
                            await _context.SaveChangesAsync();
                        }
                    }

                    await transaction.CommitAsync();
                    return new PagedResult<bool>
                    {
                        Success = true,
                        Message = "Presupuesto autorizado regresado a anteproyecto correctamente.",
                        Code = "SUCCESS",
                        Data = true,
                        Items = new List<bool> { true },
                        TotalCount = 1
                    };
                });
            }
            catch (Exception ex)
            {
                return BoolFailure($"Error al regresar el presupuesto autorizado a proyectado: {ex.Message}", "ERROR");
            }
        }

        public async Task<PagedResult<EgresoAutorizadoResponse>> AutorizarProyectadoAsync(
            int pkidEgresoProyectado,
            int usuarioActual,
            int? fkidPolizaConta,
            string? descripcion)
        {
            var response = new EgresoAutorizadoResponse
            {
                FkidEgresoProyectadoPres = pkidEgresoProyectado,
                FkidPolizaConta = fkidPolizaConta,
                Descripcion = descripcion
            };

            return await CrearAutorizacionCapturadaAsync(response, usuarioActual);
        }

        private async Task<PagedResult<EgresoAutorizadoResponse>> CrearAutorizacionCapturadaAsync(
            EgresoAutorizadoResponse response,
            int usuarioActual)
        {
            try
            {
                var pkidEgresoProyectado = response.FkidEgresoProyectadoPres!.Value;
                var empresaId = _userContext.GetCurrentEmpresaId();
                var proyectado = await _context.EgresoProyectados
                    .AsNoTracking()
                    .FirstOrDefaultAsync(x => x.PkidEgresoProyectado == pkidEgresoProyectado &&
                                              x.FkidEmpresaSis == empresaId && x.Activo);

                if (proyectado == null)
                {
                    return Failure("El egreso proyectado no existe o no esta activo.", "NOT_FOUND");
                }

                var existingId = await _context.EgresoAutorizados
                    .AsNoTracking()
                    .Where(x => x.FkidEmpresaSis == empresaId && x.FkidEgresoProyectadoPres == pkidEgresoProyectado && x.Activo)
                    .Select(x => (int?)x.PkidEgresoAutorizado)
                    .FirstOrDefaultAsync();

                if (existingId.HasValue)
                {
                    return await GetByIdAsync(existingId.Value);
                }

                // La autorización y el compromiso deben resolver la misma matriz.
                // No usar la matriz de otro tipo de gasto aunque coincidan programa y partida.
                var matrices = await _context.MatrizConversions.AsNoTracking()
                    .Where(x => x.Activo && x.FkidAnioSisNavigation.Activo &&
                                x.FkidAnioSisNavigation.Clave == proyectado.Fecha.Year &&
                                x.FkidProgramaPres == proyectado.FkidProgramaPres &&
                                x.FkidPartidaSis == proyectado.FkidPartidaConta &&
                                x.FkidTipoGastoPres == proyectado.FkidTipoGastoPres)
                    .Select(x => new
                    {
                        Valida = x.FkidCuentaContableAprobadoNavigation.Activo &&
                                 x.FkidCuentaContableAprobadoNavigation.FkidEmpresaSis == empresaId &&
                                 x.FkidCuentaContablePorEjercerNavigation.Activo &&
                                 x.FkidCuentaContablePorEjercerNavigation.FkidEmpresaSis == empresaId
                    }).ToListAsync();

                if (matrices.Count != 1 || !matrices[0].Valida)
                    return Failure(
                        $"Configura una única matriz de conversión activa para el ejercicio {proyectado.Fecha.Year}, " +
                        $"programa {proyectado.FkidProgramaPres}, partida {proyectado.FkidPartidaConta} y tipo de gasto {proyectado.FkidTipoGastoPres}, " +
                        "con cuentas Aprobado/Por ejercer activas de la empresa actual. No se generó presupuesto ni póliza.",
                        "INVALID_CONVERSION_MATRIX");

                response.FkidProgramaPres = proyectado.FkidProgramaPres;
                response.FkidEmpresaSis = empresaId;
                response.FkidPartidaConta = proyectado.FkidPartidaConta;
                response.FkidAreaSis = proyectado.FkidAreaSis;
                response.FkidFuenteFinanciamientoPres = proyectado.FkidFuenteFinanciamientoPres;
                response.FkidTipoGastoPres = proyectado.FkidTipoGastoPres;
                response.FkidDigitoIdentificadorPres = proyectado.FkidDigitoIdentificadorPres;
                response.FkidDestinoGastoPres = proyectado.FkidDestinoGastoPres;
                response.FkidPyPres = proyectado.FkidPyPres;
                response.Descripcion = proyectado.Descripcion;
                response.Fecha = proyectado.Fecha;
                response.Enero = proyectado.Enero;
                response.Febrero = proyectado.Febrero;
                response.Marzo = proyectado.Marzo;
                response.Abril = proyectado.Abril;
                response.Mayo = proyectado.Mayo;
                response.Junio = proyectado.Junio;
                response.Julio = proyectado.Julio;
                response.Agosto = proyectado.Agosto;
                response.Septiembre = proyectado.Septiembre;
                response.Octubre = proyectado.Octubre;
                response.Noviembre = proyectado.Noviembre;
                response.Diciembre = proyectado.Diciembre;
                response.Total = proyectado.Total;
                response.FechaAutorizacion = DateTime.Now;
                response.UsuarioAutorizacion = usuarioActual;

                // Esta ruta debe pasar por el mismo procedimiento transaccional que
                // genera la póliza y sus movimientos contables.
                return await base.CreateAsync(response, usuarioActual);
            }
            catch (Exception ex)
            {
                return new PagedResult<EgresoAutorizadoResponse>
                {
                    Success = false,
                    Message = $"Error al autorizar el anteproyecto: {ex.Message}",
                    Code = "ERROR",
                    TotalCount = 0
                };
            }
        }

        private static PagedResult<EgresoAutorizadoResponse> Locked(string message)
        {
            return new PagedResult<EgresoAutorizadoResponse>
            {
                Success = false,
                Message = message,
                Code = "LOCKED",
                TotalCount = 0
            };
        }

        private static PagedResult<EgresoAutorizadoResponse> Failure(string message, string code)
        {
            return new PagedResult<EgresoAutorizadoResponse>
            {
                Success = false,
                Message = message,
                Code = code,
                TotalCount = 0
            };
        }

        private static PagedResult<bool> BoolFailure(string message, string code)
        {
            return new PagedResult<bool>
            {
                Success = false,
                Message = message,
                Code = code,
                Data = false,
                TotalCount = 0
            };
        }

        private static void PreserveAmounts(EgresoAutorizadoResponse response, EgresoAutorizado existing)
        {
            response.Enero = existing.Enero;
            response.Febrero = existing.Febrero;
            response.Marzo = existing.Marzo;
            response.Abril = existing.Abril;
            response.Mayo = existing.Mayo;
            response.Junio = existing.Junio;
            response.Julio = existing.Julio;
            response.Agosto = existing.Agosto;
            response.Septiembre = existing.Septiembre;
            response.Octubre = existing.Octubre;
            response.Noviembre = existing.Noviembre;
            response.Diciembre = existing.Diciembre;
            response.Total = existing.Total;
        }

        private async Task NotifyPresupuestoAutorizadoAsync(
            int pkidEgresoAutorizado,
            int? pkidEgresoProyectado,
            int usuarioActual)
        {
            try
            {
                var idNotification = new SqlParameter("@IdNotificacion", SqlDbType.BigInt)
                {
                    Direction = ParameterDirection.Output
                };

                var titulo = $"Presupuesto autorizado {pkidEgresoAutorizado}";
                var mensaje = pkidEgresoProyectado.HasValue
                    ? $"Se autorizo el anteproyecto {pkidEgresoProyectado.Value} como presupuesto autorizado."
                    : "Se creo un presupuesto autorizado.";
                var jsonData = pkidEgresoProyectado.HasValue
                    ? $"{{\"id\":{pkidEgresoAutorizado},\"egresoProyectadoId\":{pkidEgresoProyectado.Value}}}"
                    : $"{{\"id\":{pkidEgresoAutorizado}}}";

                await _context.Database.ExecuteSqlRawAsync(
                    "EXEC SIS.sp_NotificacionCrearPorPermiso @ClaveTipo, @Fk_IdUsuarioOrigen, @Modulo, @SubModulo, @Accion, @Evento, @Entidad, @Fk_IdEntidad, @Titulo, @Mensaje, @Url, @JsonData, @IdUser, @IdNotificacion OUTPUT",
                    new SqlParameter("@ClaveTipo", "AUTORIZACION_REALIZADA"),
                    new SqlParameter("@Fk_IdUsuarioOrigen", usuarioActual),
                    new SqlParameter("@Modulo", "Egreso"),
                    new SqlParameter("@SubModulo", "Presupuesto_Autorizado"),
                    new SqlParameter("@Accion", "view"),
                    new SqlParameter("@Evento", "Autorizado"),
                    new SqlParameter("@Entidad", "EgresoAutorizado"),
                    new SqlParameter("@Fk_IdEntidad", pkidEgresoAutorizado),
                    new SqlParameter("@Titulo", titulo),
                    new SqlParameter("@Mensaje", mensaje),
                    new SqlParameter("@Url", "/Presupuesto/Egreso/Presupuesto_Autorizado"),
                    new SqlParameter("@JsonData", jsonData),
                    new SqlParameter("@IdUser", usuarioActual),
                    idNotification);
            }
            catch (Exception ex)
            {
                _logger.LogWarning(
                    ex,
                    "No se pudo crear la notificacion de presupuesto autorizado {PkidEgresoAutorizado}.",
                    pkidEgresoAutorizado);
            }
        }

        private static SqlParameter[] BuildParameters(int action, int? id, EgresoAutorizadoResponse? response, int? usuarioActual)
        {
            return new[]
            {
                StoredProcedureExecutor.Param("@Action", action),
                StoredProcedureExecutor.Param("@PKIdEgresoAutorizado", id ?? response?.PkidEgresoAutorizado),
                StoredProcedureExecutor.Param("@FKIdEmpresa_SIS", response?.FkidEmpresaSis),
                StoredProcedureExecutor.Param("@FKIdPrograma_PRES", response?.FkidProgramaPres),
                StoredProcedureExecutor.Param("@FKIdFuenteFinanciamiento_PRES", response?.FkidFuenteFinanciamientoPres),
                StoredProcedureExecutor.Param("@FKIdTipoGasto_PRES", response?.FkidTipoGastoPres),
                StoredProcedureExecutor.Param("@FKIdDigitoIdentificador_PRES", response?.FkidDigitoIdentificadorPres),
                StoredProcedureExecutor.Param("@FKIdDestinoGasto_PRES", response?.FkidDestinoGastoPres),
                StoredProcedureExecutor.Param("@FKIdPY_PRES", response?.FkidPyPres),
                StoredProcedureExecutor.Param("@FKIdPartida_CONTA", response?.FkidPartidaConta),
                StoredProcedureExecutor.Param("@FKIdArea_SIS", response?.FkidAreaSis),
                StoredProcedureExecutor.Param("@Descripcion", response?.Descripcion),
                StoredProcedureExecutor.Param("@Fecha", response?.Fecha == default ? null : response?.Fecha.ToDateTime(TimeOnly.MinValue)),
                StoredProcedureExecutor.Param("@FKIdPoliza_CONTA", response?.FkidPolizaConta),
                StoredProcedureExecutor.Param("@Enero", response?.Enero),
                StoredProcedureExecutor.Param("@Febrero", response?.Febrero),
                StoredProcedureExecutor.Param("@Marzo", response?.Marzo),
                StoredProcedureExecutor.Param("@Abril", response?.Abril),
                StoredProcedureExecutor.Param("@Mayo", response?.Mayo),
                StoredProcedureExecutor.Param("@Junio", response?.Junio),
                StoredProcedureExecutor.Param("@Julio", response?.Julio),
                StoredProcedureExecutor.Param("@Agosto", response?.Agosto),
                StoredProcedureExecutor.Param("@Septiembre", response?.Septiembre),
                StoredProcedureExecutor.Param("@Octubre", response?.Octubre),
                StoredProcedureExecutor.Param("@Noviembre", response?.Noviembre),
                StoredProcedureExecutor.Param("@Diciembre", response?.Diciembre),
                StoredProcedureExecutor.Param("@IdUser", usuarioActual),
                StoredProcedureExecutor.Param("@FKIdEgresoProyectado_PRES", response?.FkidEgresoProyectadoPres)
            };
        }
    }
}
