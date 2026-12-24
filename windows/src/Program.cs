using System;
using System.Drawing;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

[assembly:AssemblyTitle("PortLamp")]
[assembly:AssemblyDescription("Local development services for Windows")]
[assembly:AssemblyProduct("PortLamp")]
[assembly:AssemblyCompany("PortLamp")]
[assembly:AssemblyVersion("0.2.0.0")]
[assembly:AssemblyFileVersion("0.2.0.0")]
[assembly:AssemblyCopyright("Copyright (c) 2026 limingyank-H")]

namespace PortLamp
{
    internal static class Program
    {
        [STAThread]
        static void Main()
        {
            bool first;
            using (var mutex=new Mutex(true,@"Local\PortLamp.Desktop.v1",out first))
            using (var wake=new EventWaitHandle(false,EventResetMode.AutoReset,@"Local\PortLamp.Show.v1"))
            {
                if (!first) { wake.Set(); return; }
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                try { using (var form=new MainForm(wake)) Application.Run(form); }
                catch (Exception e) { MessageBox.Show("无法启动 PortLamp。"+e.Message,"PortLamp",MessageBoxButtons.OK,MessageBoxIcon.Error); }
                finally { mutex.ReleaseMutex(); }
            }
        }
    }
}
