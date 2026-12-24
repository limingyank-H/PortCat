using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
#if WINDOWS
using System.Diagnostics;
using System.IO;
using System.Threading;
#endif

namespace PortLamp {
    static class CoreTests {
        static int passed;
        static void Check(bool ok,string label) {
            if (!ok) throw new Exception("FAIL "+label);
            passed++; Console.WriteLine("PASS "+label);
        }
        static void Refuses(Action fn,string name) {
            bool denied=false;
            try { fn(); } catch (InvalidOperationException) { denied=true; }
            Check(denied,name);
        }
        static readonly long stamp=DateTime.UtcNow.AddHours(-9).ToFileTimeUtc();
        static Endpoint Ep(string addr,int port,int pid=127,bool listening=true) {
            return new Endpoint(pid,IPAddress.Parse(addr),port,listening);
        }
        static Service Known(params Endpoint[] rows) {
            return Catalog.Describe(127,stamp,2097152,@"C:\Python\python.exe",
                new[]{ "python.exe","-B","-m","http.server","--bind","127.0.0.1","--directory",@"D:\demo work\Preview" }, rows);
        }
        static void Numbers(byte[] buf,int at,int value) { Buffer.BlockCopy(BitConverter.GetBytes(value),0,buf,at,4); }
        static void ParseTables() {
            var block=new byte[4+3*24];
            Numbers(block,0,3);
            for(int i=0;i<3;i++) {
                int p=4+24*i;
                Numbers(block,p,new[]{2,5,11}[i]); Numbers(block,p+4,0x0100007f);
                block[p+8]=0x1f; block[p+9]=0x90; Numbers(block,p+20,127);
            }
            var ips=TcpTable.Parse(block,false);
            Check(ips.Count==2 && ips[0].Listening && !ips[1].Listening,"IPv4 LISTEN and ESTABLISHED only");
            Check(ips[0].Port==8080 && ips[0].Pid==127 && ips[0].Ip.Equals(IPAddress.Loopback),"IPv4 port / owner / byte order");
            var v6=new byte[4+56];
            Numbers(v6,0,1); v6[4+15]=1; v6[4+20]=0x14; v6[4+21]=0x31;
            Numbers(v6,4+48,2); Numbers(v6,4+52,128);
            var endpoint=TcpTable.Parse(v6,true).Single();
            Check(endpoint.Ip.Equals(IPAddress.IPv6Loopback) && endpoint.Pid==128 && endpoint.Port==5169,"IPv6 row layout");
            Refuses(()=>TcpTable.Parse(new byte[]{4,0,0,0},false),"truncated TCP table");
            Refuses(()=>TcpTable.Parse(new byte[2],true),"truncated TCP header");
        }
        static void Rules() {
            var ip=Ep("127.0.0.1",8100);
            var first=Known(ip);
            Check(first.CanStop && first.Url=="http://127.0.0.1:8100/" && first.Label.Contains("Preview"),"Python static preview");
            Check(first.Matches("preview 8100") && first.Matches("127") && !first.Matches("8082"),"combined search");
            Check(first.Age.TotalHours>=8 && first.MemoryText.Contains("MB"),"age and memory");
            Check(!first.Summary.Contains("Python\\") && !first.Summary.Contains("D:") && !first.Summary.Contains("127."),"summary excludes paths and IPs");
            var both=Known(ip,Ep("::1",8100),ip);
            Check(both.Ports.Length==1 && both.Addresses.Length==2 && both.CanStop,"dual-stack and duplicates");
            Check(Known(Ep("::1",8100)).Url=="http://[::1]:8100/","IPv6 URL");
            Check(Known(Ep("0.0.0.0",8100)).Url=="http://127.0.0.1:8100/" && !Known(Ep("0.0.0.0",8100)).CanStop,"wildcard read-only");
            Check(!Known(Ep("192.168.0.4",8100)).CanStop && Known(Ep("192.168.0.4",8100)).Url==null,"no browsing a LAN IP");
            Check(!Known(ip,Ep("127.0.0.1",8101)).CanStop && Known(ip,Ep("127.0.0.1",8101)).Url==null,"multiport read-only");
            var vite=Catalog.Describe(127,stamp,0,@"C:\Program Files\nodejs\node.exe",
                new[]{"node",@"D:\Apps\Coffee Shop\node_modules\vite\bin\vite.js","preview","--https","--api-key","DO_NOT_PRINT"},new[]{ip});
            Check(vite.CanStop && vite.Entry=="Vite preview" && vite.Label=="Coffee Shop" && vite.Url.StartsWith("https://"),"Vite path and flags");
            Check(!vite.Matches("DO_NOT_PRINT") && !vite.Summary.Contains("DO_NOT_PRINT"),"secret-like arguments are not retained");
            var other=Catalog.Describe(127,stamp,0,@"C:\Tools\Chat.exe",new[]{"socket","-m","http.server"},new[]{ip});
            Check(!other.Product && !other.CanStop && other.Url==null,"unrelated app cannot be stopped");
            var ide=Catalog.Describe(127,stamp,0,@"C:\Tools\node.exe",new[]{"node",@"D:\.vscode\extensions\demo\server.js"},new[]{ip});
            Check(!ide.Product && !ide.CanStop,"IDE plugin excluded");
            var missing=Catalog.Describe(127,stamp,0,"python.exe",new string[0],new[]{ip});
            Check(!missing.CanStop && missing.Url==null,"missing arguments");
            var generic=Catalog.Describe(127,stamp,0,"python.exe",new[]{"python","server.py"},new[]{ip});
            Check(generic.Product && !generic.CanStop,"custom server is read-only");
            first.VerifyStop(Known(ip),new[]{ip});
            Check(true,"unchanged preview");
            var second=Known(ip); second.Started+=1;
            Refuses(()=>first.VerifyStop(second,new[]{ip}),"reused PID with new creation time");
            Refuses(()=>first.VerifyStop(null,new[]{ip}),"exited process");
            Refuses(()=>first.VerifyStop(Known(ip),new[]{ip,Ep("::1",8100,887)}),"another listener owns same port");
            Refuses(()=>first.VerifyStop(Known(ip),new[]{ip,Ep("127.0.0.1",8000,127,false)}),"active connection");
            Refuses(()=>first.VerifyStop(vite,new[]{ip}),"different executable");
            Refuses(()=>other.VerifyStop(other,new[]{ip}),"untrusted process");
            first.SameUser=false;
            Refuses(()=>first.VerifyStop(Known(ip),new[]{ip}),"different user");
        }
#if WINDOWS
        static void Fixture(string python) {
            var path=Directory.CreateDirectory(Path.Combine(Path.GetTempPath(),"PortLamp-Test-"+Guid.NewGuid().ToString("N")));
            try {
                using(var child=Process.Start(new ProcessStartInfo(python,"-B -m http.server 0 --bind 127.0.0.1") {
                    WorkingDirectory=path.FullName,UseShellExecute=false,CreateNoWindow=true
                })) {
                    try {
                        Service record=null;
                        for(int i=0;i<30 && record==null && !child.HasExited;i++) {
                            Thread.Sleep(200);
                            record=Native.Scan().FirstOrDefault(x=>x.Pid==child.Id);
                        }
                        Check(record!=null && record.CanStop && record.Local && !child.HasExited &&
                            record.Started==child.StartTime.ToUniversalTime().ToFileTimeUtc(),"live loopback owned by the test child");
                        Native.Stop(record);
                        Check(child.WaitForExit(4000),"ended only the disposable Python process");
                    } finally { if (!child.HasExited) { child.Kill(); child.WaitForExit(4000); } }
                }
            } finally { Directory.Delete(path.FullName,false); }
        }
#endif
        static int Main(string[] args) {
            try {
                ParseTables(); Rules();
#if WINDOWS
                if (args.Length==1 && File.Exists(args[0])) Fixture(args[0]);
#endif
                Console.WriteLine(passed+" checks passed"); return 0;
            } catch(Exception error) { Console.Error.WriteLine(error); return 1; }
        }
    }
}
