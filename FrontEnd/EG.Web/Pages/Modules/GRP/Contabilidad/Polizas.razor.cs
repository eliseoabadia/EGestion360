using System.Globalization;
using System.Net.Http.Json;
using EG.Dommain.DTOs.Responses;
using EG.Domain.DTOs.Responses.Contabilidad;
using EG.Web.Contracts;
using EG.Web.Models;
using EG.Web.Models.Platform.SoporteDocumental;
using EG.Web.Pages.Shared;
using EG.Web.Pages.Shared.Reporting;
using EG.Web.Pages.Shared.SoporteDocumental;
using EG.Web.Shared;
using MudBlazor;
using Microsoft.Extensions.Logging;
using Microsoft.JSInterop;
using EG.Web.Helpers;
using EG.Web.Pages;
using EG.Web.Models.Forms;

namespace EG.Web.Pages.Modules.GRP.Contabilidad;

public partial class Polizas
{
    private bool contextReady;
    private int _selectionVersion;
    private GenericDataGrid<PolizaResponse> table = null!;
    private GenericDataGrid<PolizaDetalleResponse> detalleTable = null!;
    private PolizaResponse? SelectedPoliza;
    private string detalleSearchString = string.Empty;
    private string _currencySymbol = "$";
    private int? _preparingFirmaPolizaId;
    private const string PolizaReportName = "Report_Polizas";

    protected override string ModuleName => "Contabilidad";
    protected override string SubModuleName => "Polizas";

    protected override Type CreateDialogType => typeof(PolizaDialog);
    protected override Type EditDialogType => typeof(PolizaDialog);
    protected override Type DeleteDialogType => typeof(DeleteDialog<PolizaResponse>);

    protected override string GetDefaultSortLabel() => "FechaPoliza";

    protected override async Task OnInitializedAsync()
    {
        await base.OnInitializedAsync();
        await LoadCurrencyAsync();
        contextReady = true;
    }

    protected override IEnumerable<object> MapToExcelData(IEnumerable<PolizaResponse> items)
    {
        return items.Select(item => new
        {
            Clave = item.ClavePoliza,
            Poliza = item.NombrePoliza,
            Fecha = item.FechaPoliza.ToString("dd/MM/yyyy"),
            Anio = item.Anio,
            Mes = item.Mes,
            Tipo = item.TipoPoliza,
            Debe = item.TotalDebe,
            Haber = item.TotalHaber,
            Diferencia = item.Diferencia ?? 0m,
            Balanceada = item.EstaBalanceado ? "Si" : "No",
            Autorizada = item.Autorizado == true ? "Si" : "No",
            UsuarioCreacion = item.UsuarioCreacion,
            FechaCreacion = item.FechaCreacion?.ToString("dd/MM/yyyy HH:mm") ?? string.Empty,
            UsuarioModificacion = item.UsuarioModificacion,
            FechaModificacion = item.FechaModificacion?.ToString("dd/MM/yyyy HH:mm") ?? string.Empty
        });
    }

    protected override async Task<string> GetItemNameForDelete(int id)
    {
        var response = await Service.GetByIdAsync(id);
        return response?.Data?.ClavePoliza ?? "la póliza";
    }

    protected override async Task ReloadData()
    {
        if (SelectedPoliza != null)
        {
            await RefreshSelectedPoliza();
            return;
        }

        if (table != null)
        {
            await table.ReloadData();
        }
    }

    private async Task SelectPoliza(PolizaResponse poliza)
    {
        _selectionVersion++;
        SelectedPoliza = poliza;
        detalleSearchString = string.Empty;
        await InvokeAsync(StateHasChanged);
    }

    private async Task BackToTable()
    {
        _selectionVersion++;
        SelectedPoliza = null;
        detalleSearchString = string.Empty;
        await InvokeAsync(StateHasChanged);

        if (table != null)
        {
            await table.ReloadData();
        }
    }

    private async Task<TableData<PolizaDetalleResponse>> LoadDetallesServerData(TableState state, CancellationToken cancellationToken)
    {
        if (SelectedPoliza == null)
        {
            return new TableData<PolizaDetalleResponse> { Items = new List<PolizaDetalleResponse>(), TotalItems = 0 };
        }

        var version = _selectionVersion;
        var policyId = SelectedPoliza.PkidPoliza;
        var response = await PolizaResponseReader.ReadAsync(() => DetalleService.GetAllPaginadoAsync(
            Math.Max(1, state.Page + 1),
            state.PageSize,
            detalleSearchString,
            state.SortLabel ?? "CuentaClave",
            state.SortDirection,
            new Dictionary<string, object> { ["FkidPolizaConta"] = policyId }),
            () => version == _selectionVersion && SelectedPoliza?.PkidPoliza == policyId, cancellationToken);

        return new TableData<PolizaDetalleResponse>
        {
            Items = response?.Items ?? new List<PolizaDetalleResponse>(),
            TotalItems = response?.TotalCount ?? 0
        };
    }

    private static bool CanModifyPoliza(PolizaResponse? poliza) =>
        poliza is not null && poliza.Autorizado != true && poliza.PermitirModificar != false;

    protected override async Task EditItem(int id)
    {
        if (await CanModifyCurrentPoliza(id)) await base.EditItem(id);
    }

    protected override async Task DeleteItem(int id)
    {
        if (await CanModifyCurrentPoliza(id)) await base.DeleteItem(id);
    }

    private async Task<bool> CanModifyCurrentPoliza(int id)
    {
        var response = await Service.GetByIdAsync(id);
        if (response?.Success == true && CanModifyPoliza(response.Data)) return true;
        Snackbar.Add(response?.Success == true
            ? "La póliza está autorizada o bloqueada para cambios. Puedes consultarla."
            : response?.Message ?? "No fue posible verificar el estado de la póliza.", Severity.Warning);
        return false;
    }

    private async Task EditSelectedPoliza()
    {
        if (SelectedPoliza is null || !await CanModifyCurrentPoliza(SelectedPoliza.PkidPoliza)) return;
        if (SelectedPoliza == null)
        {
            return;
        }

        if (!CanUpdate)
        {
            Snackbar.Add("No tienes permisos para editar.", Severity.Warning);
            return;
        }

        var parameters = new DialogParameters { ["Id"] = SelectedPoliza.PkidPoliza };
        var dialog = await DialogService.ShowAsync<PolizaDialog>(
            "Editar Póliza",
            parameters,
            new DialogOptions { MaxWidth = MaxWidth.Medium, FullWidth = true });

        var result = await dialog.Result;
        if (result is { Canceled: false })
        {
            await RefreshSelectedAndDetails();
        }
    }

    private async Task AddDetalle()
    {
        if (!CanCreate || SelectedPoliza is null || !await CanModifyCurrentPoliza(SelectedPoliza.PkidPoliza)) return;
        if (SelectedPoliza == null)
        {
            Snackbar.Add("Selecciona una póliza primero.", Severity.Warning);
            return;
        }

        var parameters = new DialogParameters
        {
            ["PolizaId"] = SelectedPoliza.PkidPoliza,
            ["PolizaClave"] = SelectedPoliza.ClavePoliza,
            ["PolizaNombre"] = SelectedPoliza.NombrePoliza,
            ["CurrencySymbol"] = _currencySymbol
        };

        var dialog = await DialogService.ShowAsync<PolizaDetalleDialog>(
            "Agregar Movimiento",
            parameters,
            new DialogOptions { MaxWidth = MaxWidth.Medium, FullWidth = true });

        var result = await dialog.Result;
        if (result is { Canceled: false })
        {
            await RefreshSelectedAndDetails();
        }
    }

    private async Task OpenAiImport()
    {
        if (!CanCreate)
        {
            Snackbar.Add("No tienes permisos para crear polizas.", Severity.Warning);
            return;
        }

        var parameters = new DialogParameters
        {
            ["CurrencySymbol"] = _currencySymbol
        };

        var dialog = await DialogService.ShowAsync<PolizaAiImportDialog>(
            "Ayuda IA para poliza",
            parameters,
            new DialogOptions { MaxWidth = MaxWidth.Large, FullWidth = false });

        var result = await dialog.Result;
        if (result is { Canceled: false })
        {
            if (result.Data is PolizaResponse imported)
            {
                SelectedPoliza = imported;
                await RefreshSelectedAndDetails();
                return;
            }

            await ReloadData();
        }
    }

    private async Task EditDetalle(int id)
    {
        if (SelectedPoliza is null || !await CanModifyCurrentPoliza(SelectedPoliza.PkidPoliza)) return;
        if (SelectedPoliza == null)
        {
            return;
        }

        if (!CanUpdate)
        {
            Snackbar.Add("No tienes permisos para editar.", Severity.Warning);
            return;
        }

        var parameters = new DialogParameters
        {
            ["Id"] = id,
            ["PolizaId"] = SelectedPoliza.PkidPoliza,
            ["PolizaClave"] = SelectedPoliza.ClavePoliza,
            ["PolizaNombre"] = SelectedPoliza.NombrePoliza,
            ["CurrencySymbol"] = _currencySymbol
        };

        var dialog = await DialogService.ShowAsync<PolizaDetalleDialog>(
            "Editar Movimiento",
            parameters,
            new DialogOptions { MaxWidth = MaxWidth.Medium, FullWidth = true });

        var result = await dialog.Result;
        if (result is { Canceled: false })
        {
            await RefreshSelectedAndDetails();
        }
    }

    private async Task DeleteDetalle(PolizaDetalleResponse detalle)
    {
        if (!CanDelete || SelectedPoliza is null || !await CanModifyCurrentPoliza(SelectedPoliza.PkidPoliza)) return;
        var confirm = await JsRuntime.InvokeAsync<bool>("confirm", $"Eliminar el movimiento {TextOrDash(detalle.Descripcion)}?");
        if (!confirm)
        {
            return;
        }

        try
        {
            var response = await Http.DeleteAsync($"api/PolizaDetalle/{detalle.PkidPolizaDetalle}");
            var result = await response.Content.ReadFromJsonAsync<ApiResponse<bool>>();

            if (response.IsSuccessStatusCode && result?.Success == true)
            {
                Snackbar.Add("Movimiento eliminado correctamente.", Severity.Success);
                await RefreshSelectedAndDetails();
                return;
            }

            Snackbar.Add(result?.Message ?? "Error al eliminar el movimiento.", Severity.Error);
        }
        catch (Exception ex)
        {
            Snackbar.Add($"Error: {UserFacingExceptionMessages.ForDisplay(AppLoggerFactory, ex)}", Severity.Error);
        }
    }

    private bool _authorizing;
    private bool _confirmAuthorization;

    private async Task AutorizarSeleccionada()
    {
        if (!CanAuthorize || _authorizing || SelectedPoliza == null) return;
        _authorizing = true;
        try
        {
            var response = await Http.PostAsync($"api/Poliza/{SelectedPoliza.PkidPoliza}/autorizar", null);
            var result = await response.Content.ReadFromJsonAsync<ApiResponse<bool>>();
            Snackbar.Add(result?.Message ?? "No se pudo autorizar la póliza.",
                response.IsSuccessStatusCode && result?.Success == true ? Severity.Success : Severity.Error);
            if (response.IsSuccessStatusCode && result?.Success == true)
            {
                _confirmAuthorization = false;
                await RefreshSelectedAndDetails();
            }
        }
        catch (Exception ex)
        {
            Snackbar.Add(UserFacingExceptionMessages.ForDisplay(AppLoggerFactory, ex), Severity.Error);
        }
        finally { _authorizing = false; }
    }

    private async Task RefreshSelectedAndDetails()
    {
        await RefreshSelectedPoliza();
        await ReloadDetalles();
    }

    private async Task PrepararPolizaParaFirma(PolizaResponse poliza, bool abrirSoporte)
    {
        if (poliza.PkidPoliza <= 0)
            return;

        if (!poliza.EstaBalanceado)
        {
            Snackbar.Add("La poliza debe estar balanceada antes de enviarla a firma.", Severity.Warning);
            return;
        }

        _preparingFirmaPolizaId = poliza.PkidPoliza;
        try
        {
            var response = await Http.PostAsync($"api/FirmaDocumental/polizas/{poliza.PkidPoliza}/preparar-firma", null);
            var result = await response.Content.ReadFromJsonAsync<ApiResponse<DocumentoResponse>>();

            if (response.IsSuccessStatusCode && result?.Success == true)
            {
                Snackbar.Add("Reporte oficial generado y enviado a firma.", Severity.Success);
                if (SelectedPoliza?.PkidPoliza == poliza.PkidPoliza)
                {
                    await RefreshSelectedPoliza();
                }
                else if (table != null)
                {
                    await table.ReloadData();
                }

                if (abrirSoporte)
                {
                    await OpenPolizaSupportDialog(poliza);
                }

                return;
            }

            Snackbar.Add(result?.Message ?? "No se pudo enviar la poliza a firma.", Severity.Error);
        }
        catch (Exception ex)
        {
            Snackbar.Add($"Error al preparar firma: {UserFacingExceptionMessages.ForDisplay(AppLoggerFactory, ex)}", Severity.Error);
        }
        finally
        {
            _preparingFirmaPolizaId = null;
        }
    }

    private async Task RechazarEnvioFirma(PolizaResponse poliza)
    {
        var confirm = await JsRuntime.InvokeAsync<bool>(
            "confirm",
            "¿Rechazar el envío a firma? La acción de enviar se habilitará nuevamente.");
        if (!confirm)
        {
            return;
        }

        _preparingFirmaPolizaId = poliza.PkidPoliza;
        try
        {
            var response = await Http.PostAsJsonAsync(
                $"api/FirmaDocumental/polizas/{poliza.PkidPoliza}/rechazar-envio",
                "Rechazado desde la pantalla de pólizas");
            var result = await response.Content.ReadFromJsonAsync<ApiResponse<bool>>();
            if (response.IsSuccessStatusCode && result?.Success == true)
            {
                Snackbar.Add(result.Message ?? "Envío a firma rechazado.", Severity.Success);
                if (SelectedPoliza?.PkidPoliza == poliza.PkidPoliza)
                {
                    await RefreshSelectedPoliza();
                }
                else if (table != null)
                {
                    await table.ReloadData();
                }

                return;
            }

            Snackbar.Add(result?.Message ?? "No se pudo rechazar el envío a firma.", Severity.Error);
        }
        catch (Exception ex)
        {
            Snackbar.Add($"Error al rechazar: {UserFacingExceptionMessages.ForDisplay(AppLoggerFactory, ex)}", Severity.Error);
        }
        finally
        {
            _preparingFirmaPolizaId = null;
        }
    }

    private async Task OpenPolizaSupportDialog(PolizaResponse poliza)
    {
        var parameters = new DialogParameters
        {
            [nameof(DocumentSupportDialog.Modulo)] = "Contabilidad",
            [nameof(DocumentSupportDialog.SubModulo)] = "Polizas",
            [nameof(DocumentSupportDialog.Controlador)] = "Poliza",
            [nameof(DocumentSupportDialog.EntidadId)] = (long)poliza.PkidPoliza,
            [nameof(DocumentSupportDialog.RegistroTitulo)] = TextOrDash(poliza.ClavePoliza),
            [nameof(DocumentSupportDialog.RegistroDescripcion)] = TextOrDash(poliza.NombrePoliza),
            [nameof(DocumentSupportDialog.CanManage)] = CanUpdate || CanCreate
        };

        var dialog = await DialogService.ShowAsync<DocumentSupportDialog>(
            "Soporte documental",
            parameters,
            new DialogOptions
            {
                MaxWidth = MaxWidth.ExtraLarge,
                FullWidth = false,
                BackgroundClass = "document-support-backdrop",
                CloseOnEscapeKey = true
            });

        await dialog.Result;
    }

    private async Task RefreshSelectedPoliza()
    {
        if (SelectedPoliza == null)
        {
            return;
        }

        var version = _selectionVersion;
        var policyId = SelectedPoliza.PkidPoliza;
        try
        {
            var response = await PolizaResponseReader.ReadAsync(() => Service.GetByIdAsync(policyId),
                () => version == _selectionVersion && SelectedPoliza?.PkidPoliza == policyId);
            if (response.Data is null) throw new InvalidOperationException("La póliza ya no está disponible.");
            SelectedPoliza = response.Data;
            StateHasChanged();
        }
        catch (OperationCanceledException) { }
        catch (Exception ex)
        {
            if (version != _selectionVersion) return;
            SelectedPoliza = null;
            detalleTable = null!;
            _selectionVersion++;
            Snackbar.Add(UserFacingExceptionMessages.ForDisplay(AppLoggerFactory, ex), Severity.Error);
            StateHasChanged();
        }
    }

    private async Task ReloadDetalles()
    {
        if (detalleTable != null)
        {
            await detalleTable.ReloadData();
        }
    }

    private static string TextOrDash(string? value) =>
        string.IsNullOrWhiteSpace(value) ? "-" : EG.Common.Util.LegacyTextDisplay.Normalize(value);

    private static readonly CultureInfo NumberCulture = CultureInfo.InvariantCulture;

    private string Money(decimal value) => $"{_currencySymbol}{value.ToString("0.00", NumberCulture)}";

    private static Color DiferenciaColor(decimal? diferencia) =>
        decimal.Round(diferencia ?? 0m, 2) == 0m ? Color.Success : Color.Warning;

    private static string FirmaTooltip(PolizaResponse item) =>
        item.PuedeEnviarFirma
            ? "Generar reporte oficial y enviarlo a firma"
            : $"Envío bloqueado: estado {WorkflowStatusText(item.EstadoFirma)}";

    private static string WorkflowStatusText(string? status) => status?.ToUpperInvariant() switch
    {
        "PROCESANDO" => "Procesando",
        "ENVIADO" => "Enviado",
        "RECHAZADO" => "Rechazado",
        _ => "Pendiente"
    };

    private static Color WorkflowStatusColor(string? status) => status?.ToUpperInvariant() switch
    {
        "PROCESANDO" => Color.Info,
        "ENVIADO" => Color.Success,
        "RECHAZADO" => Color.Warning,
        _ => Color.Default
    };

    private async Task LoadCurrencyAsync()
    {
        try
        {
            var userIdString = await JsRuntime.InvokeAsync<string>("localStorage.getItem", "userId");
            if (int.TryParse(userIdString, out var userId) && userId > 0)
            {
                var response = await UsuarioService.GetByIdAsync(userId);
                if (response?.Success == true && response.Data != null)
                {
                    _currencySymbol = string.IsNullOrWhiteSpace(response.Data.SimboloMonedaBase) ? "$" : response.Data.SimboloMonedaBase;
                }
            }
        }
        catch (Exception ex)
        {
            AppLoggerFactory.CreateLogger("Polizas")
                .LogWarning(ex, "No se pudo cargar la moneda configurada para polizas.");
            AppSnackbar.Add("No se pudo confirmar la moneda de la empresa; se mostrara la moneda predeterminada.", Severity.Warning);
        }
    }
}
