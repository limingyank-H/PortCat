using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Text.RegularExpressions;

namespace PortLamp
{
    internal sealed class Endpoint
    {
        internal readonly int Pid, Port;
        internal readonly IPAddress Ip;
        internal readonly bool Listening;
        internal Endpoint(int pid, IPAddress ip, int port, bool listening)
        {
            Pid = pid; Ip = ip; Port = port; Listening = listening;
        }
        internal bool IsLocal { get { return IPAddress.IsLoopback(Ip) &&
            (Ip.AddressFamily != AddressFamily.InterNetworkV6 || Ip.ScopeId == 0); } }
        internal string Host
        {
            get {
                if (Ip.Equals(IPAddress.Any)) return "127.0.0.1";
                if (Ip.Equals(IPAddress.IPv6Any)) return "[::1]";
                if (!IsLocal) return null;
                return Ip.AddressFamily == AddressFamily.InterNetworkV6 ? "[" + Ip + "]" : Ip.ToString();
            }
        }
        public override string ToString()
        {
            return (Ip.AddressFamily == AddressFamily.InterNetworkV6 ? "["+Ip+"]" : Ip.ToString()) + ":" + Port;
        }
    }

    internal static class TcpTable
    {
        // MIB_TCPROW_OWNER_PID and MIB_TCP6ROW_OWNER_PID are arrays of
        // 4-byte-aligned rows. Addresses and the first two port bytes are big endian.
        internal static List<Endpoint> Parse(byte[] bytes, bool ipv6)
        {
            int stride = ipv6 ? 56 : 24;
            if (bytes.Length < 4) throw new InvalidOperationException("TCP 表不完整。");
            int count = BitConverter.ToInt32(bytes,0);
            if (count < 0 || count > (bytes.Length-4)/stride) throw new InvalidOperationException("TCP 表大小异常。");
            var result = new List<Endpoint>();
            for (int n=0; n<count; n++)
            {
                int offset = 4 + n*stride;
                int state = BitConverter.ToInt32(bytes,offset+(ipv6 ? 48 : 0));
                if (state != 2 && state != 5) continue; // LISTEN and ESTABLISHED
                int pid = BitConverter.ToInt32(bytes, offset+stride-4);
                int at = offset+(ipv6 ? 20 : 8);
                int port = 256*bytes[at]+bytes[at+1];
                if (pid <= 0 || port == 0) continue;
                var addr = new byte[ipv6 ? 16 : 4];
                Buffer.BlockCopy(bytes,offset+(ipv6 ? 0 : 4),addr,0,addr.Length);
                var ip = ipv6 ? new IPAddress(addr,unchecked((uint)IPAddress.NetworkToHostOrder(BitConverter.ToInt32(bytes,offset+16)))) : new IPAddress(addr);
                result.Add(new Endpoint(pid,ip,port,state == 2));
            }
            return result;
        }
    }

    internal sealed class Service
    {
        internal int Pid;
        internal long Started, Memory;
        internal string Exe, ProcessName, Label, Entry, Address, Url;
        internal string[] Addresses;
        internal int[] Ports;
        internal bool Product, Trusted, Local, SameUser;
        internal string PortText { get { return String.Join("、",Ports); } }
        internal string Key { get { return Pid + "/" + Started; } }
        internal bool CanStop { get {
            return Product && Trusted && SameUser && Pid > 4 && Started > 0 && Local &&
                !String.IsNullOrEmpty(Exe) && Ports.Length == 1;
        } }
        internal DateTime StartedLocal { get { return DateTime.FromFileTimeUtc(Started).ToLocalTime(); } }
        internal TimeSpan Age {
            get { var t = DateTime.UtcNow - DateTime.FromFileTimeUtc(Started); return t < TimeSpan.Zero ? TimeSpan.Zero : t; }
        }
        internal string Duration {
            get {
                var t=Age;
                if (t.Days > 0) return t.Days+" 天 "+t.Hours+" 小时";
                if (t.Hours > 0) return t.Hours+" 小时 "+t.Minutes+" 分";
                return t.Minutes > 0 ? t.Minutes+" 分钟" : "不足 1 分钟";
            }
        }
        internal string MemoryText { get {
            if (Memory < 0) return "—";
            double mb = Memory / 1048576.0;
            return mb >= 1024 ? (mb/1024).ToString("F1")+" GB" : mb.ToString("F1")+" MB";
        } }
        internal string Summary { get { return Label+" · "+PortText+" · "+Duration; } }
        internal bool Matches(string query)
        {
            var text=String.Join(" ",Label,ProcessName,Entry,Pid.ToString(),PortText,Address,Url,Exe,String.Join(" ",Addresses));
            return query.Split(new[]{' ','\t'},StringSplitOptions.RemoveEmptyEntries)
                .All(q=>text.IndexOf(q,StringComparison.OrdinalIgnoreCase) >= 0);
        }
        internal bool SameTarget(Service other)
        {
            return other != null && Pid == other.Pid && Started == other.Started && SameUser && other.SameUser &&
                Exe == other.Exe && Entry == other.Entry && Label == other.Label && Url == other.Url &&
                Trusted == other.Trusted && Addresses.SequenceEqual(other.Addresses);
        }
        internal void VerifyStop(Service live, IEnumerable<Endpoint> rows)
        {
            if (!CanStop || !SameTarget(live) || !live.CanStop)
                throw new InvalidOperationException("服务已退出、身份改变或仅供查看。已取消操作。");
            if (rows.Any(r=>r.Listening && r.Pid != Pid && r.Port == Ports[0]))
                throw new InvalidOperationException("端口由多个进程共用，已取消操作。");
            if (rows.Any(r=>r.Pid==Pid && !r.Listening))
                throw new InvalidOperationException("进程还有活动连接。请关闭预览页面或等待传输结束后重试。");
        }
    }

    internal static class Catalog
    {
        static readonly Regex Python = new Regex(@"^pythonw?([0-9.]+)?$",RegexOptions.CultureInvariant);
        static readonly string[] Known = { "node","nodejs","bun","deno","php","ruby","dotnet","java","javaw","uvicorn","flask","streamlit","vite","next-server" };
        static readonly string[] Tools = { "/.vscode/","/.cursor/","/.codex/","/.claude/","/microsoft vs code/","/windows/system32/","/resources/app/" };
        static readonly string[] PythonFlags = { "-B","-u","-O","-OO","-s","-E","-I","-S","-q" };
        static readonly string[] NodeFlags = { "--watch","--enable-source-maps","--preserve-symlinks","--no-warnings" };
        static string Normalize(string s) { return (s ?? "").Replace('\\','/'); }
        static string Leaf(string s) { return Normalize(s).TrimEnd('/').Split('/').Last(); }
        static string Clean(string s) { return new String(s.Where(c=>!Char.IsControl(c)).Take(120).ToArray()); }
        internal static string ProcessName(string exe)
        {
            string name=Leaf(exe);
            return name.EndsWith(".exe",StringComparison.OrdinalIgnoreCase) ? name.Substring(0,name.Length-4) : name;
        }
        internal static bool IsRuntime(string exe)
        {
            var n=ProcessName(exe).ToLowerInvariant();
            return Python.IsMatch(n) || Known.Contains(n);
        }
        internal static Service Describe(int pid, long started, long memory, string exe, string[] argv, IEnumerable<Endpoint> rows)
        {
            var endpoints=rows.Where(e=>e.Listening && e.Pid == pid).ToArray();
            if (endpoints.Length==0) return null;
            var name=ProcessName(exe);
            var n=name.ToLowerInvariant();
            var item=new Service{Pid=pid,Started=started,Memory=memory,Exe=exe,ProcessName=name,Entry=name,Label=name,
                SameUser=true,Local=endpoints.All(e=>e.IsLocal),
                Addresses=endpoints.Select(e=>e.ToString()).Distinct().OrderBy(v=>v).ToArray(),
                Ports=endpoints.Select(e=>e.Port).Distinct().OrderBy(v=>v).ToArray()};
            item.Address=String.Join("  ",item.Addresses);
            if (!IsRuntime(exe)) return item;
            bool py=Python.IsMatch(n), node=n=="node" || n=="nodejs";
            var flags=py ? PythonFlags : NodeFlags;
            var args=argv.Skip(1).SkipWhile(x=>flags.Contains(x)).ToArray();
            string raw=args.Length==0 ? "" : Normalize(args[0]);
            string path=raw.ToLowerInvariant();
            string script=Leaf(path);
            string module=raw=="-m" && args.Length>1 ? args[1] : "";
            if (Tools.Any(x=>path.Contains(x) || Normalize(exe).ToLowerInvariant().Contains(x))) return item;
            string label=null;
            bool trusted=false, web=true;
            if (py && module=="http.server")
            {
                label="Python 网页预览";
                int i=Array.FindIndex(args,a=>a=="--directory" || a=="-d");
                if (i>=0 && i+1<args.Length && !new[]{"",".",".."}.Contains(Leaf(args[i+1])))
                    label=Leaf(args[i+1])+" · 网页预览";
                item.Entry="Python http.server";
                trusted=!args.Contains("--cgi");
            }
            else if (node && (path.EndsWith("/vite/bin/vite.js") || path.EndsWith("/.bin/vite") ||
                    path.EndsWith("/http-server/bin/http-server") || path.EndsWith("/serve/build/main.js") ||
                    path.EndsWith("/.bin/serve") || path.EndsWith("/.bin/http-server")))
            {
                var cut=path.IndexOf("/node_modules/",StringComparison.Ordinal);
                string project=cut>0 ? Leaf(raw.Substring(0,cut)) : "";
                item.Entry=script=="vite.js" || script=="vite" ? (args.Contains("preview") ? "Vite preview" : "Vite") : "Node 静态预览";
                label=String.IsNullOrEmpty(project) || project=="." ? item.Entry : project;
                trusted=true;
            }
            else if (py && new[]{"uvicorn","flask","gunicorn","streamlit","gradio","django","jupyter","jupyterlab","nicegui"}.Contains(module))
                label=item.Entry=module;
            else if (n=="php" && raw=="-S") { label=item.Entry="PHP 本地服务器"; trusted=true; }
            else if ((py || node || n=="bun" || n=="deno") && !raw.StartsWith("-") && Regex.IsMatch(script,@"\.(py|js|mjs|cjs|ts)$"))
            {
                item.Entry=Leaf(raw);
                label=name+" · "+item.Entry;
                web=Regex.IsMatch(script,@"server|demo|preview|app\.|main\.|index\.|dev\.|vite|backend|frontend");
            }
            else if ((node || n=="bun") && new[]{"next","vite","serve","astro","nuxt","http-server","parcel","live-server"}.Contains(script))
                label=item.Entry=script;
            else if (new[]{"uvicorn","flask","streamlit","vite","next-server"}.Contains(n)) label=name;
            else if (n=="dotnet" || n=="java" || n=="javaw")
            {
                if (path.EndsWith(".dll") || raw=="-jar" || raw=="run") { label=name; web=false; }
            }
            else if (py || node || n=="bun" || n=="deno") { label=name+" 服务"; web=false; }
            if (label==null) return item;
            item.Label=Clean(label);
            item.Entry=Clean(item.Entry);
            item.Product=true;
            item.Trusted=trusted;
            string host=endpoints.Select(e=>e.Host).Where(h=>h!=null).OrderBy(h=>h.Contains(":")).FirstOrDefault();
            if (web && item.Ports.Length==1 && host!=null)
            {
                bool https=args.Contains("--https") || args.Contains("--ssl-certfile") || args.Contains("--tls-cert");
                item.Address=host+":"+item.Ports[0];
                item.Url=(https ? "https://" : "http://")+item.Address+"/";
            }
            return item;
        }
    }
}
