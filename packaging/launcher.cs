using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Text;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("大肥鱼桌宠")]
[assembly: AssemblyDescription("DSH 像素看板娘桌宠 · 聊天与 API 设置")]
[assembly: AssemblyProduct("大肥鱼桌宠")]
[assembly: AssemblyCompany("Blue Fat Fish Table Fridge")]
[assembly: AssemblyCopyright("Fan project. Character artwork belongs to the original authors.")]
[assembly: AssemblyVersion("1.4.1.0")]
[assembly: AssemblyFileVersion("1.4.1.0")]
[assembly: AssemblyInformationalVersion("1.4.1")]

namespace DafeiyuPetLauncher
{
    internal static class Program
    {
        private const string AppName = "大肥鱼桌宠";
        private const string AppVersion = "1.4.1";
        private const string PayloadResource = "payload.zip";
        private const string VersionResource = "payload.version";

        [STAThread]
        private static int Main(string[] args)
        {
            try
            {
                Application.EnableVisualStyles();

                string exePath = Assembly.GetExecutingAssembly().Location;
                string exeDir = Path.GetDirectoryName(exePath);
                if (string.IsNullOrEmpty(exeDir))
                {
                    throw new InvalidOperationException("找不到程序所在的文件夹。");
                }

                string appDir = exeDir;
                if (!File.Exists(Path.Combine(appDir, "pet.ps1")))
                {
                    appDir = EnsureEmbeddedApp();
                }

                bool openChat = false;
                if (args != null)
                {
                    foreach (string arg in args)
                    {
                        if (string.Equals(arg, "--chat", StringComparison.OrdinalIgnoreCase) ||
                            string.Equals(arg, "-chat", StringComparison.OrdinalIgnoreCase))
                        {
                            openChat = true;
                        }
                    }
                }

                string windowsDir = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
                string shell = Path.Combine(windowsDir, "System32", "WindowsPowerShell", "v1.0", "powershell.exe");
                if (!File.Exists(shell))
                {
                    shell = "powershell.exe";
                }

                string script = Path.Combine(appDir, "pet.ps1");
                if (!File.Exists(script))
                {
                    throw new FileNotFoundException("找不到 pet.ps1，安装包可能不完整。", script);
                }

                string arguments = "-NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\"";
                if (openChat)
                {
                    arguments += " -OpenChat";
                }

                ProcessStartInfo psi = new ProcessStartInfo();
                psi.FileName = shell;
                psi.Arguments = arguments;
                psi.WorkingDirectory = exeDir;
                psi.UseShellExecute = false;
                psi.CreateNoWindow = true;
                psi.EnvironmentVariables["DAFEIYU_INSTALL_DIR"] = exeDir;
                psi.EnvironmentVariables["DAFEIYU_LAUNCHER_VERSION"] = AppVersion;
                Process.Start(psi);
                return 0;
            }
            catch (Exception ex)
            {
                MessageBox.Show(
                    "启动大肥鱼失败了：\n\n" + ex.Message,
                    AppName,
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Error);
                return 1;
            }
        }

        private static string EnsureEmbeddedApp()
        {
            Assembly assembly = Assembly.GetExecutingAssembly();
            string version = ReadResourceText(assembly, VersionResource).Trim();
            if (string.IsNullOrEmpty(version))
            {
                version = "app";
            }

            StringBuilder safeVersion = new StringBuilder();
            foreach (char c in version)
            {
                if (char.IsLetterOrDigit(c) || c == '.' || c == '-' || c == '_')
                {
                    safeVersion.Append(c);
                }
            }
            if (safeVersion.Length == 0)
            {
                safeVersion.Append("app");
            }
            version = safeVersion.ToString();

            string localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            string root = Path.Combine(localAppData, "DafeiyuPet", "app");
            string target = Path.Combine(root, version);
            string marker = Path.Combine(target, ".ready");
            string appScript = Path.Combine(target, "pet.ps1");

            using (Mutex mutex = new Mutex(false, @"Local\DafeiyuPet.Extract"))
            {
                bool acquired = false;
                try
                {
                    try
                    {
                        acquired = mutex.WaitOne(TimeSpan.FromSeconds(30));
                    }
                    catch (AbandonedMutexException)
                    {
                        acquired = true;
                    }
                    if (!acquired)
                    {
                        throw new InvalidOperationException("另一个大肥鱼正在准备启动，请稍等一下再试。");
                    }

                    if (File.Exists(marker) && File.Exists(appScript))
                    {
                        return target;
                    }

                    Directory.CreateDirectory(root);
                    string temp = Path.Combine(root, "extract-" + Guid.NewGuid().ToString("N"));
                    Directory.CreateDirectory(temp);
                    try
                    {
                        using (Stream stream = assembly.GetManifestResourceStream(PayloadResource))
                        {
                            if (stream == null)
                            {
                                throw new InvalidOperationException("安装包里的资源不完整（payload.zip 丢失）。");
                            }
                            using (ZipArchive archive = new ZipArchive(stream, ZipArchiveMode.Read))
                            {
                                archive.ExtractToDirectory(temp);
                            }
                        }

                        if (Directory.Exists(target))
                        {
                            Directory.Delete(target, true);
                        }
                        Directory.Move(temp, target);
                        File.WriteAllText(marker, DateTime.UtcNow.ToString("o"), Encoding.UTF8);
                    }
                    catch
                    {
                        try
                        {
                            if (Directory.Exists(temp))
                            {
                                Directory.Delete(temp, true);
                            }
                        }
                        catch
                        {
                        }
                        throw;
                    }

                    if (!File.Exists(appScript))
                    {
                        throw new InvalidOperationException("解压完成，但找不到 pet.ps1。");
                    }
                    return target;
                }
                finally
                {
                    if (acquired)
                    {
                        try { mutex.ReleaseMutex(); } catch { }
                    }
                }
            }
        }

        private static string ReadResourceText(Assembly assembly, string name)
        {
            using (Stream stream = assembly.GetManifestResourceStream(name))
            {
                if (stream == null)
                {
                    return string.Empty;
                }
                using (StreamReader reader = new StreamReader(stream, Encoding.UTF8, true))
                {
                    return reader.ReadToEnd();
                }
            }
        }
    }
}
