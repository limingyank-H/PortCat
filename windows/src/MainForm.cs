using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using Timer = System.Windows.Forms.Timer;

namespace PortLamp
{
    internal sealed class MainForm : Form
    {
        readonly Color ink=Color.FromArgb(24,45,56), muted=Color.FromArgb(75,95,108), sea=Color.FromArgb(0,109,103);
        readonly Color pale=Color.FromArgb(241,246,247), danger=Color.FromArgb(185,44,53);
        readonly Label summary=new Label(), status=new Label();
        readonly Button refresh=new Button(), products=new Button(), other=new Button();
        readonly Button browse=new Button(),copy=new Button(),stop=new Button(),details=new Button();
        readonly TextBox search=new TextBox();
        readonly CheckBox older=new CheckBox(),auto=new CheckBox();
        readonly DataGridView grid=new DataGridView();
        readonly NotifyIcon tray=new NotifyIcon();
        readonly Timer timer=new Timer{ Interval=15000 }, wakeTimer=new Timer{ Interval=650 };
        readonly ContextMenuStrip popup=new ContextMenuStrip();
        readonly EventWaitHandle wake;
        Icon badge;
        string badgeKey="";
        List<Service> services=new List<Service>();
        bool showingOther, scanning, acting, quitting, failed;
        string order="Age";
        bool descending=true;
        DateTime? updated;
        float factor;
        int Px(int v) { return (int)Math.Round(v*factor); }
        Rectangle R(int x,int y,int w,int h) { return new Rectangle(Px(x),Px(y),Px(w),Px(h)); }
        [DllImport("user32.dll", CharSet=CharSet.Unicode)]
        static extern IntPtr SendMessage(IntPtr window,int message,IntPtr w,string text);

        internal MainForm(EventWaitHandle wakeEvent)
        {
            wake=wakeEvent;
            Text="PortLamp · 还亮着";
            AutoScaleMode=AutoScaleMode.None;
            StartPosition=FormStartPosition.CenterScreen;
            Icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            Font=new Font("Microsoft YaHei UI",9.5f);
            using (var g=CreateGraphics()) factor=Math.Max(1f,g.DpiX/96f);
            BackColor=Color.White; ForeColor=ink;
            MinimumSize=new Size(Px(795),Px(425));
            ClientSize=new Size(Math.Min(Px(1000),Screen.FromControl(this).WorkingArea.Width-Px(18)),
                Math.Min(Px(614),Screen.FromControl(this).WorkingArea.Height-Px(60)));
            Padding=new Padding(Px(22),0,Px(22),0);
            KeyPreview=true;
            var top=new Panel{Dock=DockStyle.Top,Height=Px(141),Width=ClientSize.Width-Px(44)};
            var bottom=new Panel{Dock=DockStyle.Bottom,Height=Px(76),Width=ClientSize.Width-Px(44)};
            SetupGrid();
            Controls.Add(grid); Controls.Add(top); Controls.Add(bottom);
            top.Controls.Add(new PictureBox{Image=Icon.ToBitmap(),Bounds=R(0,17,52,52),SizeMode=PictureBoxSizeMode.Zoom});
            top.Controls.Add(new Label{Text="PortLamp",Font=new Font("Segoe UI",17,FontStyle.Bold),Bounds=R(61,12,200,36)});
            summary.SetBounds(Px(63),Px(48),top.Width-Px(208),Px(26));
            summary.ForeColor=muted; summary.Text="正在读取本机服务…"; summary.AutoEllipsis=true;
            summary.Anchor=AnchorStyles.Top|AnchorStyles.Left|AnchorStyles.Right;
            top.Controls.Add(summary);
            SetupButton(top,refresh,"刷新  F5",0,21,100,true);
            SetupButton(top,products,"开发服务",0,90,124,false);
            SetupButton(top,other,"其他监听",128,90,124,false);
            older.Text="超过 8 小时"; older.Bounds=R(273,90,139,36);
            top.Controls.Add(older);
            search.Width=Px(245); search.Left=top.Width-search.Width; search.Top=Px(95);
            search.Anchor=AnchorStyles.Right|AnchorStyles.Top; search.Font=new Font(Font.FontFamily,10);
            top.Controls.Add(search);
            SendMessage(search.Handle,0x1501,new IntPtr(1),"搜索名称、端口或 PID");
            status.SetBounds(0,Px(10),bottom.Width-Px(377),Px(24)); status.AutoEllipsis=true;
            status.ForeColor=muted; status.Text="关闭窗口后，PortLamp 会保留在通知区域。";
            status.Anchor=AnchorStyles.Left|AnchorStyles.Right|AnchorStyles.Top;
            bottom.Controls.Add(status);
            auto.Text="每 15 秒刷新"; auto.Checked=true; auto.Bounds=R(0,35,170,27);
            bottom.Controls.Add(auto);
            SetupButton(bottom,details,"详情",280,20,64,true);
            SetupButton(bottom,browse,"打开",200,20,72,true);
            SetupButton(bottom,copy,"复制地址",101,20,91,true);
            SetupButton(bottom,stop,"结束进程",0,20,93,true);
            browse.BackColor=sea; browse.ForeColor=Color.White;
            stop.ForeColor=danger; stop.BackColor=Color.FromArgb(255,240,240);
            products.Click+=(s,e)=>Tab(false); other.Click+=(s,e)=>Tab(true);
            refresh.Click+=(s,e)=>RefreshList(); older.CheckedChanged+=(s,e)=>Render();
            search.TextChanged+=(s,e)=>Render(); auto.CheckedChanged+=(s,e)=>{ SetBadge(); if(auto.Checked) RefreshList(); };
            details.Click+=(s,e)=>ShowDetails(Selected);
            copy.Click+=(s,e)=>CopyAddress(Selected); browse.Click+=(s,e)=>Visit(Selected); stop.Click+=(s,e)=>Confirm(Selected);
            tray.Text="PortLamp"; tray.MouseClick+=TrayClick;
            SetBadge(); tray.Visible=true;
            timer.Tick+=(s,e)=>{ if (auto.Checked) RefreshList(); };
            wakeTimer.Tick+=(s,e)=>{ if(wake.WaitOne(0)) ShowMain(); };
            Shown+=(s,e)=>{ Render(); RefreshList(); timer.Start(); wakeTimer.Start(); };
            FormClosing+=(s,e)=>{ if(!quitting && e.CloseReason==CloseReason.UserClosing) { e.Cancel=true; Hide(); } };
            FormClosed+=(s,e)=>{ tray.Visible=false; };
            KeyDown+=KeysDown;
        }

        void SetupButton(Panel parent,Button button,string text,int x,int y,int width,bool right)
        {
            button.Text=text; button.Bounds=R(x,y,width,36);
            if(right) { button.Left=parent.Width-Px(x+width); button.Anchor=AnchorStyles.Top|AnchorStyles.Right; }
            button.FlatStyle=FlatStyle.Flat; button.FlatAppearance.BorderSize=0;
            button.BackColor=pale; button.ForeColor=ink; button.Cursor=Cursors.Hand; button.UseMnemonic=false;
            parent.Controls.Add(button);
        }
        void SetupGrid()
        {
            grid.Dock=DockStyle.Fill; grid.AutoGenerateColumns=false;
            grid.BackgroundColor=Color.White; grid.BorderStyle=BorderStyle.None;
            grid.RowHeadersVisible=false; grid.AllowUserToAddRows=false;
            grid.ReadOnly=true; grid.AllowUserToDeleteRows=false; grid.AllowUserToResizeRows=false;
            grid.MultiSelect=false; grid.SelectionMode=DataGridViewSelectionMode.FullRowSelect;
            grid.EnableHeadersVisualStyles=false; grid.GridColor=Color.FromArgb(232,239,240);
            grid.CellBorderStyle=DataGridViewCellBorderStyle.SingleHorizontal;
            grid.ColumnHeadersBorderStyle=DataGridViewHeaderBorderStyle.None;
            grid.ColumnHeadersHeightSizeMode=DataGridViewColumnHeadersHeightSizeMode.DisableResizing;
            grid.ColumnHeadersHeight=Px(37); grid.RowTemplate.Height=Px(47);
            grid.ColumnHeadersDefaultCellStyle.BackColor=pale; grid.ColumnHeadersDefaultCellStyle.ForeColor=muted;
            grid.ColumnHeadersDefaultCellStyle.Padding=new Padding(Px(7),0,0,0);
            grid.DefaultCellStyle.Padding=new Padding(Px(7),0,0,0);
            grid.DefaultCellStyle.SelectionBackColor=Color.FromArgb(219,244,239);
            grid.DefaultCellStyle.SelectionForeColor=ink;
            Col("Name","服务名称",22); Col("Entry","启动入口",16); Col("Address","访问地址 / 端口",23);
            Col("Age","运行时长",16); Col("Memory","内存",12); Col("PID","PID",10);
            grid.SelectionChanged+=(s,e)=>EnableActions();
            grid.CellDoubleClick+=(s,e)=>{ if(e.RowIndex<0) return; var x=Selected; if(x!=null && x.Url!=null) Visit(x); else ShowDetails(x); };
            grid.ColumnHeaderMouseClick+=(s,e)=>{
                if (e.ColumnIndex<0) return;
                string key=grid.Columns[e.ColumnIndex].Name;
                descending=key==order ? !descending : (key=="Age" || key=="Memory");
                order=key; Render();
            };
        }
        void Col(string name,string title,int weight)
        {
            grid.Columns.Add(new DataGridViewTextBoxColumn{Name=name,HeaderText=title,
                SortMode=DataGridViewColumnSortMode.Programmatic,AutoSizeMode=DataGridViewAutoSizeColumnMode.Fill,
                FillWeight=weight, MinimumWidth=Px(62)});
        }
        Service Selected { get { return grid.SelectedRows.Count==0 ? null : grid.SelectedRows[0].Tag as Service; } }
        object KeyFor(Service s)
        {
            switch(order) {
                case "Address": return s.Ports[0]; case "Age": return -s.Started;
                case "Memory": return s.Memory; case "PID": return s.Pid;
                case "Entry": return s.Entry; default: return s.Label;
            }
        }
        void Tab(bool readOnly) { showingOther=readOnly; Render(); }
        void Render()
        {
            if(IsDisposed) return;
            int count=services.Count(s=>s.Product);
            products.Text="开发服务  "+count; other.Text="其他监听  "+(services.Count-count);
            products.BackColor=showingOther ? pale : sea; products.ForeColor=showingOther ? ink : Color.White;
            other.BackColor=showingOther ? sea : pale; other.ForeColor=showingOther ? Color.White : ink;
            older.Visible=!showingOther;
            var previous=Selected;
            int scroll=grid.FirstDisplayedScrollingRowIndex;
            var list=services.Where(x=>x.Product!=showingOther && (showingOther || !older.Checked || x.Age.TotalHours>=8) && x.Matches(search.Text));
            var sorted=descending ? list.OrderByDescending(KeyFor) : list.OrderBy(KeyFor);
            grid.SuspendLayout();
            try {
                grid.Rows.Clear();
                int selected=-1;
                foreach(var item in sorted.ThenBy(x=>x.Pid))
                {
                    int i=grid.Rows.Add(item.Label,item.Entry,item.Product?item.Address:item.PortText,item.Duration,item.MemoryText,item.Pid);
                    var row=grid.Rows[i]; row.Tag=item;
                    row.Cells[0].ToolTipText=item.Exe;
                    row.Cells[2].ToolTipText=String.Join(Environment.NewLine,item.Addresses);
                    if(item.Age.TotalHours>=8 && item.Product) row.Cells[3].Style.ForeColor=Color.FromArgb(162,78,0);
                    if(!item.Local) row.Cells[2].Style.ForeColor=Color.FromArgb(153,69,0);
                    if(previous!=null && previous.Key==item.Key) selected=i;
                }
                foreach(DataGridViewColumn col in grid.Columns) col.HeaderCell.SortGlyphDirection=col.Name!=order ? SortOrder.None :
                    (descending?SortOrder.Descending:SortOrder.Ascending);
                if(selected>=0) grid.CurrentCell=grid.Rows[selected].Cells[0];
                else if(grid.Rows.Count!=0) grid.CurrentCell=grid.Rows[0].Cells[0];
                if (scroll>0 && scroll<grid.Rows.Count) grid.FirstDisplayedScrollingRowIndex=scroll;
            } finally { grid.ResumeLayout(); }
            string time=updated.HasValue ? "   ·   "+updated.Value.ToString("HH:mm:ss")+" 更新" : "";
            summary.Text=failed ? "上次扫描失败，请重试" : (!updated.HasValue ? "正在扫描…" :
                "本机有 "+count+" 个开发服务正在运行"+time+(grid.Rows.Count==0 ? "   ·   当前列表为空" : ""));
            EnableActions();
            SetBadge();
        }
        void EnableActions()
        {
            var s=Selected;
            bool ready=!acting && !failed;
            details.Enabled=copy.Enabled=s!=null;
            stop.Enabled=ready && s!=null && s.CanStop;
            browse.Enabled=ready && s!=null && s.Url!=null;
            refresh.Enabled=!scanning && !acting;
        }
        async void RefreshList()
        {
            if(scanning || acting || IsDisposed) return;
            scanning=true; EnableActions();
            try {
                var snapshot=await Task.Run(()=>Native.Scan());
                if(IsDisposed) return;
                services=snapshot; failed=false; updated=DateTime.Now;
                status.Text="双击打开页面，关闭窗口后保留在通知区域。";
            }
            catch(Exception) { failed=true; if(!IsDisposed) status.Text="扫描失败，以下是上次结果。请按 F5 重试。"; }
            finally { scanning=false; if(!IsDisposed) Render(); }
        }
        void SetBadge()
        {
            int count=services.Count(s=>s.Product);
            string number=failed ? "!" : !updated.HasValue ? "–" : count>99 ? "99+" : count.ToString();
            string key=number+"-"+auto.Checked;
            if(badgeKey!=key) {
                var prev=badge; badge=Tray.Draw(number,!auto.Checked); tray.Icon=badge; badgeKey=key;
                if(prev!=null) prev.Dispose();
            }
            tray.Text="PortLamp · "+(failed?"扫描失败":!updated.HasValue?"正在扫描":count+" 个开发服务")+
                (auto.Checked?"":" · 已暂停")+" · 点击查看";
        }
        void KeysDown(object sender,KeyEventArgs e)
        {
            if(e.KeyCode==Keys.F5 || (e.Control && e.KeyCode==Keys.R)) RefreshList();
            else if(e.Control && e.KeyCode==Keys.F) { search.Focus(); search.SelectAll(); }
            else if(e.Control && e.KeyCode==Keys.Q) ExitApp();
            else if(e.KeyCode==Keys.Escape && search.Focused) search.Clear();
            else return;
            e.SuppressKeyPress=true;
        }
        void ShowMain()
        {
            Show(); if(WindowState==FormWindowState.Minimized) WindowState=FormWindowState.Normal;
            BringToFront(); Activate(); if(auto.Checked) RefreshList();
        }
        void ExitApp() { quitting=true; Close(); }
        protected override void Dispose(bool disposing)
        {
            if(disposing) { timer.Dispose(); wakeTimer.Dispose(); tray.Visible=false; tray.Dispose(); popup.Dispose(); if(badge!=null) badge.Dispose(); }
            base.Dispose(disposing);
        }
        void CopyText(string text)
        {
            if(String.IsNullOrEmpty(text)) return;
            try { Clipboard.SetText(text); status.Text="已复制到剪贴板。"; }
            catch(ExternalException) { Error("剪贴板正忙，请稍后重试。"); }
        }
        void CopyAddress(Service s) { if (s!=null) CopyText(s.Url ?? String.Join(Environment.NewLine,s.Addresses)); }
        void ShowDetails(Service s)
        {
            if(s==null) return;
            string text=s.Label+"   ·   PID "+s.Pid+"\n"+s.Entry+"\n\n"+String.Join("\n",s.Addresses)+
                "\n\n启动时间  "+s.StartedLocal.ToString("yyyy-MM-dd HH:mm:ss")+"\n内存  "+s.MemoryText+
                "\n程序  "+s.Exe+"\n\n"+(s.Local ? "仅监听本机地址。" : "包含非本机监听地址。");
            if(!s.CanStop) text+="\n这个进程只供查看，可在原终端或应用中关闭。";
            MessageBox.Show(text,"服务详情",MessageBoxButtons.OK,MessageBoxIcon.Information);
        }
        void Error(string message) { MessageBox.Show(message,"PortLamp",MessageBoxButtons.OK,MessageBoxIcon.Warning); }
        async void Visit(Service s)
        {
            if(s==null || s.Url==null || acting || failed) return;
            acting=true; EnableActions();
            try { await Task.Run(()=>Native.Browse(s)); }
            catch(Exception ex) { Error(ex.Message); }
            finally { acting=false; if(!IsDisposed) EnableActions(); }
        }
        async void Confirm(Service s)
        {
            if(s==null || !s.CanStop || acting || failed) return;
            acting=true; EnableActions();
            try {
                string note="结束「"+s.Label+"」？\n\n端口 "+s.PortText+"   ·   PID "+s.Pid+"   ·   已运行 "+s.Duration+
                    "\n\nWindows 将直接结束这个进程，未保存的工作可能丢失。请先确认测试已经完成。";
                if(MessageBox.Show(note,"PortLamp · 确认结束",MessageBoxButtons.YesNo,
                    MessageBoxIcon.Warning,MessageBoxDefaultButton.Button2)!=DialogResult.Yes) return;
                status.Text="正在复核进程和连接…";
                await Task.Run(()=>Native.Stop(s));
                status.Text="已结束 "+s.Label;
            }
            catch(Exception ex) { Error(ex.Message); }
            finally { acting=false; if(!IsDisposed) { EnableActions(); RefreshList(); } }
        }
        static ToolStripMenuItem Item(string title,Action click,bool enabled)
        {
            var entry=new ToolStripMenuItem(title.Replace("&","&&"));
            entry.Enabled=enabled;
            if(click!=null) entry.Click+=(s,e)=>click();
            return entry;
        }
        void TrayClick(object sender,MouseEventArgs e)
        {
            if(e.Button!=MouseButtons.Left && e.Button!=MouseButtons.Right) return;
            if (popup.Visible) { popup.Close();return; }
            while(popup.Items.Count!=0) { var old=popup.Items[0]; popup.Items.RemoveAt(0); old.Dispose(); }
            var dev=services.Where(s=>s.Product).OrderBy(x=>x.Started).ToArray();
            popup.Items.Add(Item("打开 PortLamp   ·   "+dev.Length+" 个开发服务",ShowMain,true));
            if(failed) popup.Items.Add(Item("扫描失败，显示上次结果",null,false));
            if(e.Button==MouseButtons.Left)
            {
                popup.Items.Add(new ToolStripSeparator());
                if(dev.Length==0) popup.Items.Add(Item(updated.HasValue?"没有发现开发服务":"正在扫描…",null,false));
                foreach(var row in dev)
                {
                    var x=row;
                    var group=Item(x.Summary,null,true);
                    group.DropDownItems.Add(Item("打开网页",()=>Visit(x),x.Url!=null && !acting && !failed));
                    group.DropDownItems.Add(Item("复制地址",()=>CopyAddress(x),true));
                    group.DropDownItems.Add(Item("查看详情",()=>ShowDetails(x),true));
                    group.DropDownItems.Add(Item(x.CanStop?"结束进程…":"只读",()=>Confirm(x),x.CanStop && !acting && !failed));
                    popup.Items.Add(group);
                }
            }
            popup.Items.Add(new ToolStripSeparator());
            popup.Items.Add(Item("立即刷新",RefreshList,!scanning && !acting));
            popup.Items.Add(Item("复制运行列表",()=>CopyText(String.Join(Environment.NewLine,dev.Select(x=>x.Summary))),dev.Length>0 && !failed));
            var poll=Item("每 15 秒自动刷新",()=>auto.Checked=!auto.Checked,true);
            poll.Checked=auto.Checked; popup.Items.Add(poll);
            popup.Items.Add(new ToolStripSeparator());
            popup.Items.Add(Item("退出 PortLamp",ExitApp,true));
            popup.Show(Cursor.Position,ToolStripDropDownDirection.AboveLeft);
            if(auto.Checked) RefreshList();
        }
    }
}
