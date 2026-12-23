using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Runtime.InteropServices;

namespace PortCat
{
    internal static class Tray
    {
        [DllImport("user32.dll",SetLastError=true)]
        static extern bool DestroyIcon(IntPtr handle);
        internal static Icon Draw(string number,bool paused)
        {
            using (var image=new Bitmap(64,64))
            using (var g=Graphics.FromImage(image))
            using (var path=new GraphicsPath())
            using (var fill=new SolidBrush(number=="!" ? Color.FromArgb(192,71,28) :
                paused ? Color.FromArgb(81,100,119) : Color.FromArgb(5,111,108)))
            using (var edge=new Pen(Color.FromArgb(221,243,244),2.5f))
            using (var format=new StringFormat { Alignment=StringAlignment.Center,LineAlignment=StringAlignment.Center })
            using (var font=new Font("Segoe UI",number.Length==1 ? 44f : 32f,FontStyle.Bold,GraphicsUnit.Pixel))
            {
                g.SmoothingMode=SmoothingMode.AntiAlias;
                g.TextRenderingHint=TextRenderingHint.AntiAliasGridFit;
                path.AddBezier(4,24,4,10,2,-8,21,10);
                path.AddBezier(21,10,28,8,36,8,43,10);
                path.AddBezier(43,10,62,-8,60,10,60,24);
                path.AddBezier(60,24,66,53,56,61,32,61);
                path.AddBezier(32,61,8,61,-2,53,4,24);
                path.CloseFigure();
                g.FillPath(fill,path);
                g.DrawPath(edge,path);
                g.DrawString(number,font,Brushes.White,new RectangleF(-2,2,68,61),format);
                IntPtr h=image.GetHicon();
                try { using (var tmp=Icon.FromHandle(h)) return (Icon)tmp.Clone(); }
                finally { DestroyIcon(h); }
            }
        }
    }
}
