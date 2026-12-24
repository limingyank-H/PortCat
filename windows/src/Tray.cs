using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Runtime.InteropServices;

namespace PortLamp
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
                paused ? Color.FromArgb(81,100,119) : Color.FromArgb(255,188,61)))
            using (var edge=new Pen(Color.FromArgb(255,125,30),3f))
            using (var format=new StringFormat { Alignment=StringAlignment.Center,LineAlignment=StringAlignment.Center })
            using (var font=new Font("Segoe UI",number.Length==1 ? 37f : number.Length==2 ? 29f : 21f,FontStyle.Bold,GraphicsUnit.Pixel))
            {
                g.SmoothingMode=SmoothingMode.AntiAlias;
                g.TextRenderingHint=TextRenderingHint.AntiAliasGridFit;
                g.DrawArc(edge,21,3,22,23,180,180);
                path.AddPolygon(new[] { new Point(2,20), new Point(18,9), new Point(46,9), new Point(62,20),
                    new Point(58,22), new Point(58,52), new Point(61,60), new Point(3,60), new Point(6,52), new Point(6,22) });
                using (var enamel=new SolidBrush(Color.FromArgb(240,97,23))) g.FillPath(enamel,path);
                g.FillRectangle(fill,6,20,52,36);
                g.DrawString(number,font,number=="!" || paused ? Brushes.White : Brushes.MidnightBlue,
                    new RectangleF(2,17,60,40),format);
                IntPtr h=image.GetHicon();
                try { using (var tmp=Icon.FromHandle(h)) return (Icon)tmp.Clone(); }
                finally { DestroyIcon(h); }
            }
        }
    }
}
