using EG.Business.Interfaces;
using EG.Business.Services.Adquisicion;
using EG.Business.Services;
using EG.Common.GenericModel;
using EG.Domain.DTOs.Requests.Contabilidad;
using EG.Domain.DTOs.Responses.Contabilidad;
using EG.Infraestructure.Models;
using Mapster;
using Microsoft.EntityFrameworkCore;
using EG.Domain.Interfaces;

namespace EG.Business.Services.Contabilidad
{
    public class PolizaDetalleOperationsService
        : AdquisicionCrudOperationsService<PolizaDetalle, VwPolizaDetalle, PolizaDetalleDto, PolizaDetalleResponse>,
            IPolizaDetalleOperations
    {
        private readonly EGestionContext _context;
        private readonly IUserContextService _userContext;

        public PolizaDetalleOperationsService(
            GenericService<PolizaDetalle, PolizaDetalleDto, PolizaDetalleResponse> service,
            GenericService<VwPolizaDetalle, PolizaDetalleDto, PolizaDetalleResponse> serviceView,
            EGestionContext context,
            IUserContextService userContext)
            : base(
                service,
                serviceView,
                "PkidPolizaDetalle",
                "Detalle de poliza",
                (dto, id) => dto.PkidPolizaDetalle = id)
        {
            _context = context;
            _userContext = userContext;
        }

        public override async Task<PagedResult<PolizaDetalleResponse>> GetAllAsync()
        {
            var foreign = PolizaRequisicionScope.ForeignPolicyIdsQuery(_context, _userContext.TryGetCurrentEmpresaId());
            var items = (await _serviceView.GetQueryWithIncludes(x => !foreign.Contains(x.FkidPolizaConta)).ToListAsync()).Adapt<List<PolizaDetalleResponse>>();
            var result = new PagedResult<PolizaDetalleResponse> { Success=true,Code="SUCCESS",Items=items,TotalCount=items.Count,Message="Movimientos obtenidos correctamente." };
            await PopulateStageAsync(result);
            return result;
        }

        public override async Task<PagedResult<PolizaDetalleResponse>> GetByIdAsync(int id)
        {
            if (id <= 0)
                return new() { Code = "VALIDATION", Message = "Selecciona un movimiento válido." };
            if (_userContext.TryGetCurrentEmpresaId() is not > 0)
                return new() { Code = "VALIDATION", Message = "Selecciona una empresa válida para consultar el movimiento." };
            var foreign = PolizaRequisicionScope.ForeignPolicyIdsQuery(_context, _userContext.TryGetCurrentEmpresaId());
            if (await _context.PolizaDetalles.AnyAsync(x => x.PkidPolizaDetalle==id && foreign.Contains(x.FkidPolizaConta)))
                return new() { Code="NOT_FOUND",Message="El movimiento no pertenece a la empresa activa." };
            var result = await base.GetByIdAsync(id);
            await PopulateStageAsync(result);
            return result;
        }

        public override async Task<PagedResult<PolizaDetalleResponse>> GetAllPaginadoAsync(PagedRequest request)
        {
            var foreign = PolizaRequisicionScope.ForeignPolicyIdsQuery(_context, _userContext.TryGetCurrentEmpresaId());
            var result = await _serviceView.GetAllPaginadoAsync(request, x => !foreign.Contains(x.FkidPolizaConta));
            await PopulateStageAsync(result);
            return result;
        }

        private async Task PopulateStageAsync(PagedResult<PolizaDetalleResponse> result)
        {
            if (!result.Success) return;
            var rows = (result.Items ?? []).ToList();
            if (result.Data is not null) rows.Add(result.Data);
            var ids = rows.Select(x => x.PkidPolizaDetalle).Distinct().ToArray();
            if (ids.Length == 0) return;
            var stages = (await PolizaStageMetadata.Query(_context).Where(x => ids.Contains(x.Id)).ToListAsync())
                .ToDictionary(x => x.Id);
            foreach (var row in rows)
            {
                if (!stages.TryGetValue(row.PkidPolizaDetalle, out var stage)) continue;
                row.EtapaId = stage.StageId;
                row.Etapa = stage.StageConcept;
                row.FechaContable = stage.AccountingDate;
                row.DocumentoOrigen = PolizaHistoryReader.FormatSourceDocuments(stage.SourceDocument);
                row.FolioAnterior = stage.PreviousKey;
                row.EsReversa = stage.IsReversal;
                row.DetalleOriginalId = stage.OriginalDetailId;
                row.EtapaAutorizada = stage.Authorized;
            }
        }

        public override Task<PagedResult<PolizaDetalleResponse>> CreateAsync(PolizaDetalleResponse response, int usuarioActual) =>
            WithParentLockAsync(response.FkidPolizaConta, null, () => CreateCoreAsync(response, usuarioActual));

        public override Task<PagedResult<PolizaDetalleResponse>> UpdateAsync(int id, PolizaDetalleResponse response, int usuarioActual) =>
            WithParentLockAsync(response.FkidPolizaConta, id, () => UpdateCoreAsync(id, response, usuarioActual));

        public Task<PagedResult<bool>> DeleteAsync(int id, int usuarioActual) =>
            WithParentLockAsync(0, id, () => DeleteCoreAsync(id, usuarioActual));

        public override Task<PagedResult<bool>> DeleteAsync(int id) => DeleteAsync(id, 0);

        // Approval and detail mutations lock the same header until the write commits.
        private Task<PagedResult<T>> WithParentLockAsync<T>(int targetId, int? detailId, Func<Task<PagedResult<T>>> action) => _context.Database.CurrentTransaction != null
            ? WithParentLockCoreAsync(targetId, detailId, action)
            : _context.Database.CreateExecutionStrategy().ExecuteAsync(() => WithParentLockCoreAsync(targetId, detailId, action));

        private async Task<PagedResult<T>> WithParentLockCoreAsync<T>(int targetId, int? detailId, Func<Task<PagedResult<T>>> action)
        {
            var company = _userContext.TryGetCurrentEmpresaId();
            if (company is not > 0)
                return new() { Code = "VALIDATION", Message = "Selecciona una empresa válida antes de modificar los movimientos." };
            await using var transaction = _context.Database.CurrentTransaction == null ? await _context.Database.BeginTransactionAsync() : null;
            var ids = new List<int> { targetId };
            if (detailId.HasValue)
                ids.Add(await _context.PolizaDetalles.AsNoTracking().Where(x => x.PkidPolizaDetalle == detailId).Select(x => x.FkidPolizaConta).SingleOrDefaultAsync());
            var foreign = await PolizaRequisicionScope.ForeignPolicyIdsAsync(_context, company);
            if (ids.Any(x => foreign.Contains(x)))
                return new() { Code = "NOT_FOUND", Message = "La póliza no pertenece a la empresa activa." };
            foreach (var id in ids.Where(x => x > 0).Distinct().OrderBy(x => x))
            {
                var parent = await _context.Polizas.FromSqlInterpolated($"SELECT * FROM CONTA.Poliza WITH (UPDLOCK,HOLDLOCK) WHERE PKIdPoliza={id}").AsNoTracking().SingleOrDefaultAsync();
                if (parent == null || !parent.Activo) return new() { Code = "NOT_FOUND", Message = "La póliza no está disponible." };
                if (parent.Autorizado == true || parent.PermitirModificar == false)
                    return new() { Code = "LOCKED", Message = "La póliza está protegida y sus movimientos no pueden modificarse." };
            }
            var result = await action();
            if (transaction != null && result.Success) await transaction.CommitAsync();
            return result;
        }

        private async Task<PagedResult<PolizaDetalleResponse>> CreateCoreAsync(PolizaDetalleResponse response, int usuarioActual)
        {
            var validation = ValidateMovement(response);
            if (validation != null)
            {
                return validation;
            }

            NormalizeOptionalReferences(response);
            validation = await ValidateReferencesAsync(response);
            if (validation != null)
            {
                return validation;
            }

            try
            {
                NormalizeMovement(response);

                var entity = new PolizaDetalle
                {
                    FkidPolizaConta = response.FkidPolizaConta,
                    FkidCuentaContableConta = response.FkidCuentaContableConta,
                    FkidTipoDetallePolizaSis = response.FkidTipoDetallePolizaSis,
                    Descripcion = response.Descripcion,
                    ImporteDebe = response.ImporteDebe,
                    ImporteHaber = response.ImporteHaber,
                    FkidReferencia = response.FkidReferencia,
                    Activo = true,
                    FechaCreacion = DateTime.Now,
                    UsuarioCreacion = usuarioActual
                };

                _context.PolizaDetalles.Add(entity);
                await _context.SaveChangesAsync();
                await RecalcularBalanceAsync(entity.FkidPolizaConta, usuarioActual);

                var created = await GetDetalleResponseAsync(entity);
                return new PagedResult<PolizaDetalleResponse>
                {
                    Success = true,
                    Message = "Detalle de poliza creado correctamente",
                    Code = "SUCCESS",
                    Data = created,
                    Items = new List<PolizaDetalleResponse> { created },
                    TotalCount = 1
                };
            }
            catch (Exception ex)
            {
                return Error($"Error al crear detalle de poliza: {GetErrorMessage(ex)}");
            }
        }

        private async Task<PagedResult<PolizaDetalleResponse>> UpdateCoreAsync(int id, PolizaDetalleResponse response, int usuarioActual)
        {
            var validation = ValidateMovement(response);
            if (validation != null)
            {
                return validation;
            }

            NormalizeOptionalReferences(response);
            validation = await ValidateReferencesAsync(response);
            if (validation != null)
            {
                return validation;
            }

            try
            {
                NormalizeMovement(response);

                var entity = await _context.PolizaDetalles
                    .FirstOrDefaultAsync(x => x.PkidPolizaDetalle == id);

                if (entity == null)
                {
                    return NotFound(id);
                }

                var previousPolizaId = entity.FkidPolizaConta;
                if (await IsProtectedAsync(previousPolizaId))
                    return ValidationFailure("La póliza de origen está protegida y sus movimientos no pueden modificarse.");
                entity.FkidPolizaConta = response.FkidPolizaConta;
                entity.FkidCuentaContableConta = response.FkidCuentaContableConta;
                entity.FkidTipoDetallePolizaSis = response.FkidTipoDetallePolizaSis;
                entity.Descripcion = response.Descripcion;
                entity.ImporteDebe = response.ImporteDebe;
                entity.ImporteHaber = response.ImporteHaber;
                entity.FkidReferencia = response.FkidReferencia;
                entity.Activo = response.Activo;
                entity.UsuarioModificacion = usuarioActual;
                entity.FechaModificacion = DateTime.Now;

                await _context.SaveChangesAsync();
                await RecalcularBalanceAsync(previousPolizaId, usuarioActual);

                if (previousPolizaId != entity.FkidPolizaConta)
                {
                    await RecalcularBalanceAsync(entity.FkidPolizaConta, usuarioActual);
                }

                var updated = await GetDetalleResponseAsync(entity);
                return new PagedResult<PolizaDetalleResponse>
                {
                    Success = true,
                    Message = "Detalle de poliza actualizado correctamente",
                    Code = "SUCCESS",
                    Data = updated,
                    Items = new List<PolizaDetalleResponse> { updated },
                    TotalCount = 1
                };
            }
            catch (Exception ex)
            {
                return Error($"Error al actualizar detalle de poliza: {GetErrorMessage(ex)}");
            }
        }

        private async Task<PagedResult<bool>> DeleteCoreAsync(int id, int usuarioActual)
        {
            try
            {
                var detalle = await _context.PolizaDetalles
                    .FirstOrDefaultAsync(x => x.PkidPolizaDetalle == id && x.Activo);

                if (detalle == null)
                {
                    return new PagedResult<bool>
                    {
                        Success = false,
                        Message = $"Detalle de poliza no encontrado",
                        Code = "NOT_FOUND",
                        Data = false,
                        TotalCount = 0
                    };
                }

                var polizaId = detalle.FkidPolizaConta;
                if (await IsProtectedAsync(polizaId))
                    return new() { Code = "LOCKED", Message = "La póliza está protegida y sus movimientos no pueden eliminarse." };
                detalle.Activo = false;
                detalle.UsuarioModificacion = usuarioActual;
                detalle.FechaModificacion = DateTime.Now;

                await _context.SaveChangesAsync();
                await RecalcularBalanceAsync(polizaId, usuarioActual);

                return new PagedResult<bool>
                {
                    Success = true,
                    Message = "Detalle de poliza eliminado correctamente",
                    Code = "SUCCESS",
                    Data = true,
                    Items = new List<bool> { true },
                    TotalCount = 1
                };
            }
            catch (Exception ex)
            {
                return new PagedResult<bool>
                {
                    Success = false,
                    Message = $"Error al eliminar detalle de poliza: {ex.Message}",
                    Code = "ERROR",
                    Data = false,
                    TotalCount = 0
                };
            }
        }

        private static PagedResult<PolizaDetalleResponse>? ValidateMovement(PolizaDetalleResponse response)
        {
            var debe = response.ImporteDebe ?? 0m;
            var haber = response.ImporteHaber ?? 0m;

            if (debe < 0 || haber < 0)
            {
                return ValidationFailure("Los importes de debe y haber no pueden ser negativos.");
            }

            if (debe == 0m && haber == 0m)
            {
                return ValidationFailure("Captura un importe en debe o en haber.");
            }

            if (debe > 0m && haber > 0m)
            {
                return ValidationFailure("Un detalle no puede tener importe en debe y haber al mismo tiempo.");
            }

            return null;
        }

        private static PolizaDetalleResponse NormalizeMovement(PolizaDetalleResponse response)
        {
            response.ImporteDebe = response.ImporteDebe.GetValueOrDefault() == 0m ? null : response.ImporteDebe;
            response.ImporteHaber = response.ImporteHaber.GetValueOrDefault() == 0m ? null : response.ImporteHaber;
            return response;
        }

        private static void NormalizeOptionalReferences(PolizaDetalleResponse response)
        {
            if (response.FkidTipoDetallePolizaSis.GetValueOrDefault() <= 0)
            {
                response.FkidTipoDetallePolizaSis = null;
            }
        }

        private static PagedResult<PolizaDetalleResponse> ValidationFailure(string message) => new()
        {
            Success = false,
            Message = message,
            Code = "VALIDATION",
            TotalCount = 0
        };

        private async Task<PagedResult<PolizaDetalleResponse>?> ValidateReferencesAsync(PolizaDetalleResponse response)
        {
            if (await IsProtectedAsync(response.FkidPolizaConta))
                return ValidationFailure("La póliza está protegida y sus movimientos no pueden modificarse.");
            if (response.FkidPolizaConta <= 0)
            {
                return ValidationFailure("Debe existir una poliza seleccionada.");
            }

            if (response.FkidCuentaContableConta <= 0)
            {
                return ValidationFailure("Debe seleccionar una cuenta contable.");
            }

            var polizaExists = await _context.Polizas
                .AnyAsync(x => x.PkidPoliza == response.FkidPolizaConta && x.Activo);

            if (!polizaExists)
            {
                return ValidationFailure($"No se encontro la poliza {response.FkidPolizaConta} o esta inactiva.");
            }

            var cuentaExists = await _context.CuentaContables
                .AnyAsync(x => x.PkidCuentaContable == response.FkidCuentaContableConta && x.Activo);

            if (!cuentaExists)
            {
                return ValidationFailure($"No se encontro la cuenta contable {response.FkidCuentaContableConta} o esta inactiva.");
            }

            if (response.FkidTipoDetallePolizaSis.HasValue)
            {
                var tipoExists = await _context.TipoDetallePolizas
                    .AnyAsync(x => x.PkIdTipoDetallePoliza == response.FkidTipoDetallePolizaSis.Value && x.Activo);

                if (!tipoExists)
                {
                    return ValidationFailure($"No se encontro el tipo de detalle de poliza {response.FkidTipoDetallePolizaSis.Value} o esta inactivo.");
                }
            }

            return null;
        }

        private Task<bool> IsProtectedAsync(int id) => _context.Polizas.AnyAsync(x =>
            x.PkidPoliza == id && (x.Autorizado == true || x.PermitirModificar == false));

        private static PagedResult<PolizaDetalleResponse> NotFound(int id) => new()
        {
            Success = false,
            Message = $"Detalle de poliza no encontrado",
            Code = "NOT_FOUND",
            TotalCount = 0
        };

        private static PagedResult<PolizaDetalleResponse> Error(string message) => new()
        {
            Success = false,
            Message = message,
            Code = "ERROR",
            TotalCount = 0
        };

        private static string GetErrorMessage(Exception ex) =>
            ex.InnerException?.Message ?? ex.Message;

        private async Task<PolizaDetalleResponse> GetDetalleResponseAsync(PolizaDetalle entity)
        {
            var view = await _context.VwPolizaDetalles
                .AsNoTracking()
                .FirstOrDefaultAsync(x => x.PkidPolizaDetalle == entity.PkidPolizaDetalle && x.Activo);

            return view?.Adapt<PolizaDetalleResponse>() ?? entity.Adapt<PolizaDetalleResponse>();
        }

        private async Task RecalcularBalanceAsync(int polizaId, int usuarioActual)
        {
            var poliza = await _context.Polizas
                .FirstOrDefaultAsync(x => x.PkidPoliza == polizaId && x.Activo);

            if (poliza == null)
            {
                return;
            }

            var detalles = await _context.PolizaDetalles
                .Where(x => x.FkidPolizaConta == polizaId && x.Activo)
                .GroupBy(_ => 1)
                .Select(g => new
                {
                    TotalDebe = g.Sum(x => x.ImporteDebe ?? 0m),
                    TotalHaber = g.Sum(x => x.ImporteHaber ?? 0m),
                    TotalDetalles = g.Count()
                })
                .FirstOrDefaultAsync();

            var estaBalanceado = detalles != null
                && detalles.TotalDetalles > 0
                && decimal.Round(detalles.TotalDebe - detalles.TotalHaber, 2) == 0m;

            poliza.EstaBalanceado = estaBalanceado;
            poliza.UsuarioModificacion = usuarioActual;
            poliza.FechaModificacion = DateTime.Now;

            await _context.SaveChangesAsync();
        }
    }
}
