using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Linq;
using System.Management;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Text;

namespace PortLamp
{
    // All discovery uses local OS metadata. No port probes, remote WMI or HTTP.
    internal static class Native
    {
        const uint QueryLimited = 0x1000, CanTerminate = 1, Synchronize = 0x100000;
        const int Af4 = 2, Af6 = 23, OwnerPidListeners = 3, OwnerPidAll = 5;
        const uint InsufficientBuffer = 122, Running = 259;
        [DllImport("iphlpapi.dll")]
        static extern uint GetExtendedTcpTable(IntPtr table, ref int length, bool sorted, int family, int kind, uint reserved);
        [DllImport("kernel32.dll", SetLastError=true)]
        static extern IntPtr OpenProcess(uint access,bool inherit,int pid);
        [DllImport("kernel32.dll")]
        static extern bool CloseHandle(IntPtr handle);
        [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
        static extern bool QueryFullProcessImageName(IntPtr process,int flags,StringBuilder name,ref int size);
        [DllImport("kernel32.dll")]
        static extern bool GetExitCodeProcess(IntPtr process,out uint status);
        [DllImport("kernel32.dll")]
        static extern bool GetProcessTimes(IntPtr process,out long created,out long exited,out long kernel,out long user);
        [DllImport("advapi32.dll", SetLastError=true)]
        static extern bool OpenProcessToken(IntPtr process,uint rights,out IntPtr token);
        [DllImport("kernel32.dll", SetLastError=true)]
        static extern bool TerminateProcess(IntPtr process,uint code);
        [DllImport("kernel32.dll")]
        static extern uint WaitForSingleObject(IntPtr handle,uint milliseconds);
        [DllImport("shell32.dll",CharSet=CharSet.Unicode,ExactSpelling=true)]
        static extern IntPtr CommandLineToArgvW(string command,out int count);
        [DllImport("kernel32.dll")]
        static extern IntPtr LocalFree(IntPtr memory);

        static SecurityIdentifier OurSid()
        {
            using (var user = WindowsIdentity.GetCurrent()) return user.User;
        }
        static readonly SecurityIdentifier Sid = OurSid();
        static bool OwnProcess(IntPtr process)
        {
            IntPtr token;
            if (Sid==null || !OpenProcessToken(process,8,out token)) return false;
            try { using (var owner=new WindowsIdentity(token)) return Sid.Equals(owner.User); }
            finally { CloseHandle(token); }
        }
        static bool ReadIdentity(IntPtr process,out string exe,out long started)
        {
            exe=null; started=0;
            uint status;
            if (process==IntPtr.Zero || !GetExitCodeProcess(process,out status) || status!=Running || !OwnProcess(process)) return false;
            long exit,kernel,user;
            if (!GetProcessTimes(process,out started,out exit,out kernel,out user)) return false;
            int len=32768;
            var path=new StringBuilder(len);
            if (!QueryFullProcessImageName(process,0,path,ref len)) return false;
            exe=path.ToString();
            return started>0 && exe.Length>0;
        }
        static List<Endpoint> Table(bool ipv6,bool includeActive)
        {
            int length=0;
            for (int tries=0;tries<5;tries++)
            {
                int capacity=length;
                if (capacity<0 || capacity>64*1024*1024) throw new InvalidOperationException("TCP 表过大。");
                IntPtr buffer=capacity==0 ? IntPtr.Zero : Marshal.AllocHGlobal(capacity);
                try {
                    uint result=GetExtendedTcpTable(buffer,ref length,false,ipv6?Af6:Af4,includeActive?OwnerPidAll:OwnerPidListeners,0);
                    if (result==InsufficientBuffer) continue;
                    if (result!=0) throw new Win32Exception((int)result);
                    if (length==0) return new List<Endpoint>();
                    if (buffer==IntPtr.Zero || length>capacity || length<4) throw new InvalidOperationException("未能完整读取 TCP 表。");
                    byte[] bytes=new byte[length];
                    Marshal.Copy(buffer,bytes,0,length);
                    return TcpTable.Parse(bytes,ipv6);
                } finally { if (buffer!=IntPtr.Zero) Marshal.FreeHGlobal(buffer); }
            }
            throw new InvalidOperationException("本机端口正在变化，请重新扫描。");
        }
        static List<Endpoint> Endpoints(bool withConnections)
        {
            var rows=Table(false,withConnections);
            rows.AddRange(Table(true,withConnections));
            return rows;
        }
        // Read command arguments only for a known runtime belonging to this
        // user. No arbitrary argument strings are stored or copied to the UI.
        static string[] Args(int pid)
        {
            try {
                using (var search=new ManagementObjectSearcher("SELECT CommandLine FROM Win32_Process WHERE ProcessId="+pid))
                {
                    search.Options.Timeout=TimeSpan.FromSeconds(3);
                    using (var result=search.Get()) foreach (ManagementObject row in result) using(row)
                    {
                        var command=row["CommandLine"] as string;
                        if (String.IsNullOrWhiteSpace(command)) break;
                        int count;
                        IntPtr values=CommandLineToArgvW(command,out count);
                        if (values==IntPtr.Zero) break;
                        try {
                            var list=new string[Math.Min(40,count)];
                            for(int i=0;i<list.Length;i++)
                                list[i]=Marshal.PtrToStringUni(Marshal.ReadIntPtr(values,i*IntPtr.Size)) ?? "";
                            return list;
                        } finally { LocalFree(values); }
                    }
                }
            }
            catch(ManagementException) {}
            catch(COMException) {}
            catch(UnauthorizedAccessException) {}
            return new string[0];
        }
        static Service Identify(int pid,IntPtr process,List<Endpoint> endpoints)
        {
            long start; string path;
            if (!ReadIdentity(process,out path,out start)) return null;
            long memory=-1;
            try {
                using(var p=Process.GetProcessById(pid)) memory=p.WorkingSet64;
            } catch(ArgumentException) { return null; }
              catch(InvalidOperationException) { return null; }
              catch(Win32Exception) {}
            var args=Catalog.IsRuntime(path) ? Args(pid) : new string[0];
            uint status;
            if (!GetExitCodeProcess(process,out status) || status!=Running) return null;
            return Catalog.Describe(pid,start,memory,path,args,endpoints);
        }
        internal static List<Service> Scan()
        {
            var endpoints=Endpoints(false);
            var found=new List<Service>();
            foreach(int pid in endpoints.Select(row=>row.Pid).Distinct())
            {
                IntPtr handle=OpenProcess(QueryLimited,false,pid);
                if (handle==IntPtr.Zero) continue;
                try {
                    var service=Identify(pid,handle,endpoints);
                    if (service!=null) found.Add(service);
                }
                catch(UnauthorizedAccessException) {}
                catch(System.Security.SecurityException) {}
                finally { CloseHandle(handle); }
            }
            return found;
        }
        internal static void Browse(Service service)
        {
            var current=Scan().FirstOrDefault(x=>x.Pid==service.Pid);
            if (!service.SameTarget(current) || String.IsNullOrEmpty(current.Url))
                throw new InvalidOperationException("服务已变化，请刷新后重试。");
            Uri uri;
            if (!Uri.TryCreate(current.Url,UriKind.Absolute,out uri) || !uri.IsLoopback ||
                (uri.Scheme!="http" && uri.Scheme!="https"))
                throw new InvalidOperationException("地址不是本机网页。");
            Process.Start(new ProcessStartInfo(uri.AbsoluteUri){UseShellExecute=true});
        }
        internal static void Stop(Service selected)
        {
            if (!selected.CanStop) throw new InvalidOperationException("这个进程只供查看。");
            // Pin a handle before the final checks. Never reopen the PID to kill
            // a possibly different process. No elevation and no process-tree kill.
            var handle=OpenProcess(QueryLimited | CanTerminate | Synchronize,false,selected.Pid);
            if (handle==IntPtr.Zero) throw new InvalidOperationException("服务已退出或当前账户没有操作权限。");
            try {
                var rows=Endpoints(true);
                var live=Identify(selected.Pid,handle,rows);
                selected.VerifyStop(live,rows);
                var final=Endpoints(true);
                var targets=final.Where(x=>x.Pid==selected.Pid && x.Listening)
                    .Select(x=>x.ToString()).Distinct().OrderBy(x=>x).ToArray();
                if (!targets.SequenceEqual(selected.Addresses)) throw new InvalidOperationException("监听地址已经改变，已取消操作。");
                selected.VerifyStop(live,final);
                string exe; long started;
                if (!ReadIdentity(handle,out exe,out started) || exe!=selected.Exe || started!=selected.Started)
                    throw new InvalidOperationException("进程身份已变化，已取消操作。");
                if (!TerminateProcess(handle,1)) throw new Win32Exception(Marshal.GetLastWin32Error());
                if (WaitForSingleObject(handle,4000)!=0) throw new InvalidOperationException("暂未确认退出，请稍后刷新。");
            } finally { CloseHandle(handle); }
            if (Endpoints(false).Any(x=>x.Port==selected.Ports[0]))
                throw new InvalidOperationException("原进程已退出，端口又被使用。请检查是否有自动重启的服务。");
        }
    }
}
