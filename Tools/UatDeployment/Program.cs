using System.Diagnostics;
using System.Reflection;
using System.Security.Cryptography.X509Certificates;

internal static class Program
{
    [STAThread]
    private static int Main(string[] args)
    {
        if (args.Contains("--verify"))
        {
            foreach (var file in new[] { "Bak.zip", "Front.zip", "UAT.settings.json", "SHA256SUMS.json" })
                if (!File.Exists(Path.Combine(AppContext.BaseDirectory, file))) return 1;
            using var resource = Assembly.GetExecutingAssembly().GetManifestResourceStream("Configurar.ps1");
            return resource is null ? 1 : 0;
        }
        ApplicationConfiguration.Initialize();
        Application.Run(new InstallerForm());
        return 0;
    }
}

internal sealed record CertificateChoice(string Thumbprint, string Label)
{
    public override string ToString() => Label;
}

internal sealed class InstallerForm : Form
{
    private readonly ComboBox certificates = new() { Dock = DockStyle.Fill, DropDownStyle = ComboBoxStyle.DropDownList };
    private readonly Button install = new() { Text = "Configurar IIS", AutoSize = true };
    private readonly Button refresh = new() { Text = "Actualizar lista", AutoSize = true };
    private readonly TextBox output = new() { Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Both, WordWrap = false, Dock = DockStyle.Fill };
    private bool running;

    public InstallerForm()
    {
        Text = "EGestion360 · Configuración UAT";
        ClientSize = new Size(960, 650);
        MinimumSize = new Size(750, 500);
        StartPosition = FormStartPosition.CenterScreen;
        var layout = new TableLayoutPanel { Dock = DockStyle.Fill, Padding = new Padding(16), ColumnCount = 1, RowCount = 6 };
        foreach (var height in new[] { 60, 25, 36, 68, 40 }) layout.RowStyles.Add(new RowStyle(SizeType.Absolute, height));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        layout.Controls.Add(new Label { AutoSize = true, Text = "Portal: https://74.208.88.178:8481   |   API: 127.0.0.1:5582\nIIS: EGestio360Front / Egestion360Back\nDestino: C:\\Desarrollo\\GestionEmpresarial" });
        layout.Controls.Add(new Label { Text = "Certificado HTTPS", AutoSize = true });
        layout.Controls.Add(certificates);
        layout.Controls.Add(new Label { Dock = DockStyle.Fill, Text = "Crear certificado UAT: vigencia de 100 años (tiene fecha de vencimiento). Se confiará únicamente en el nuevo certificado en este servidor y se exportará su parte pública. Los demás equipos deberán confiar en él para evitar advertencias. No se crean respaldos." });
        var buttons = new FlowLayoutPanel { Dock = DockStyle.Fill };
        buttons.Controls.Add(install); buttons.Controls.Add(refresh);
        layout.Controls.Add(buttons); layout.Controls.Add(output); Controls.Add(layout);
        refresh.Click += (_, _) => LoadCertificates();
        install.Click += async (_, _) => await InstallAsync();
        FormClosing += (_, e) => { if (running) { e.Cancel = true; MessageBox.Show(this, "Espere a que termine la configuración."); } };
        LoadCertificates();
    }

    private void LoadCertificates()
    {
        certificates.Items.Clear();
        try
        {
            using var store = new X509Store(StoreName.My, StoreLocation.LocalMachine);
            store.Open(OpenFlags.ReadOnly);
            foreach (var cert in store.Certificates)
            {
                if (!cert.HasPrivateKey || cert.NotBefore > DateTime.Now || cert.NotAfter <= DateTime.Now) continue;
                var san = cert.Extensions["2.5.29.17"]?.Format(false) ?? "";
                if (!cert.Subject.Contains("74.208.88.178") && !san.Contains("74.208.88.178")) continue;
                certificates.Items.Add(new CertificateChoice(cert.Thumbprint, $"{cert.Subject} | Vence {cert.NotAfter:yyyy-MM-dd} | {cert.Thumbprint}"));
            }
        }
        catch { Append("No se pudo leer el almacén. Compruebe permisos de administrador."); }
        certificates.Items.Add(new CertificateChoice("", "Crear nuevo certificado autofirmado UAT (100 años)"));
        certificates.SelectedIndex = 0;
    }

    private void Append(string line)
    {
        if (IsDisposed) return;
        if (InvokeRequired) { BeginInvoke(new Action(() => Append(line))); return; }
        output.AppendText(line + Environment.NewLine);
    }

    private async Task InstallAsync()
    {
        if (certificates.SelectedItem is not CertificateChoice choice) return;
        running = true; install.Enabled = refresh.Enabled = certificates.Enabled = false;
        var scriptPath = Path.Combine(Path.GetTempPath(), "EGestion360-UAT-" + Guid.NewGuid().ToString("N") + ".ps1");
        try
        {
            using (var input = Assembly.GetExecutingAssembly().GetManifestResourceStream("Configurar.ps1")!)
            using (var file = File.Create(scriptPath)) input.CopyTo(file);
            var start = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "WindowsPowerShell", "v1.0", "powershell.exe"))
            { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true };
            foreach (var argument in new[] { "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", scriptPath, "-PackagePath", AppContext.BaseDirectory }) start.ArgumentList.Add(argument);
            if (choice.Thumbprint.Length == 0) start.ArgumentList.Add("-CreateUatCertificate");
            else { start.ArgumentList.Add("-CertificateThumbprint"); start.ArgumentList.Add(choice.Thumbprint); }
            using var process = new Process { StartInfo = start };
            process.OutputDataReceived += (_, e) => { if (e.Data is not null) Append(e.Data); };
            process.ErrorDataReceived += (_, e) => { if (e.Data is not null) Append(e.Data); };
            process.Start(); process.BeginOutputReadLine(); process.BeginErrorReadLine();
            await process.WaitForExitAsync();
            Append(process.ExitCode == 0 ? "Configuración completada. Revise las verificaciones pendientes." : "Configuración incompleta. Revise la etapa FALLIDA y el informe.");
        }
        catch (Exception ex) { Append("No se pudo ejecutar el configurador: " + ex.GetType().Name); }
        finally
        {
            try { if (File.Exists(scriptPath)) File.Delete(scriptPath); } catch { Append("No se pudo eliminar el archivo temporal del configurador."); }
            running = false; install.Enabled = refresh.Enabled = certificates.Enabled = true;
        }
    }
}
