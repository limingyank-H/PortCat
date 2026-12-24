using System;
using System.Drawing;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

[assembly:AssemblyTitle("PortCat")]
[assembly:AssemblyDescription("Local development services for Windows")]
[assembly:AssemblyProduct("PortCat")]
[assembly:AssemblyCompany("PortCat")]
[assembly:AssemblyVersion("0.1.1.0")]
[assembly:AssemblyFileVersion("0.1.1.0")]
[assembly:AssemblyCopyright("Copyright (c) 2026 limingyank-H")]

namespace PortCat
{
    internal static class Program
    {
        [STAThread]
        static void Main()
        {
            bool first;
            using (var mutex=new Mutex(true,@"Local\PortCat.Desktop.v1",out first))
            using (var wake=new EventWaitHandle(false,EventResetMode.AutoReset,@"Local\PortCat.Show.v1"))
            {
                if (!first) { wake.Set(); return; }
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                try { using (var form=new MainForm(wake)) Application.Run(form); }
                catch (Exception e) { MessageBox.Show("无法启动 PortCat。"+e.Message,"PortCat",MessageBoxButtons.OK,MessageBoxIcon.Error); }
                finally { mutex.ReleaseMutex(); }
            }
        }
    }
}
