using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Speech.Synthesis;
using System.Speech.AudioFormat;
using System.Windows.Forms;

class Source : Form {
    [StructLayout(LayoutKind.Sequential,Pack=2)]
    struct Format { public ushort tag,channels; public uint rate,bytes; public ushort block,bits,extra; }
    [DllImport("winmm.dll")] static extern int waveInOpen(out IntPtr h,int id,ref Format f,IntPtr cb,IntPtr ctx,int flags);
    [DllImport("winmm.dll")] static extern int waveInPrepareHeader(IntPtr h,IntPtr p,int n);
    [DllImport("winmm.dll")] static extern int waveInAddBuffer(IntPtr h,IntPtr p,int n);
    [DllImport("winmm.dll")] static extern int waveInStart(IntPtr h);
    [DllImport("winmm.dll")] static extern int waveInReset(IntPtr h);
    [DllImport("winmm.dll")] static extern int waveInUnprepareHeader(IntPtr h,IntPtr p,int n);
    [DllImport("winmm.dll")] static extern int waveInClose(IntPtr h);
    [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h,IntPtr dc,uint flags);
    static void Check(int code){if(code!=0) throw new Exception("waveIn error "+code);}
    int code,cell;
    Font fontBig=new Font("Arial",38,FontStyle.Bold);
    Font fontSmall=new Font("Arial",23,FontStyle.Bold);
    protected override void OnPaint(PaintEventArgs e){
        var g=e.Graphics;
        g.Clear(Color.White);
        g.DrawString("ID "+code,fontBig,Brushes.Black,65,6);
        for(int i=0;i<4;i++){
            int x=8+i%2*174,y=80+i/2*116;
            g.FillRectangle(i==cell?Brushes.LimeGreen:Brushes.LightGray,x,y,166,108);
            g.DrawString((i+1).ToString(),fontSmall,Brushes.Black,x+68,y+34);
        }
    }
    static long Epoch(){return DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();}
    [STAThread] static int Main(string[] args){
        try{new Source().Run(args[0]=="mic",int.Parse(args[1]));return 0;}
        catch(Exception e){Console.Error.WriteLine(e.Message);return 1;}
    }
    void Run(bool mic,int seconds){
        Text="skyDiveHM | 10 FPS | "+(mic?"MIC":"Synthetic speech");
        ClientSize=new Size(356,312); FormBorderStyle=FormBorderStyle.FixedSingle;
        MaximizeBox=false;DoubleBuffered=true;
        var rng=new Random();var ids=new System.Collections.Generic.HashSet<int>();
        IntPtr h=IntPtr.Zero;var slots=new IntPtr[12];int head=0;
        byte[] audio=new byte[960],speech=null;
        if(mic){
            var f=new Format{tag=1,channels=1,rate=24000,bytes=48000,block=2,bits=16};
            Check(waveInOpen(out h,-1,ref f,IntPtr.Zero,IntPtr.Zero,0));
            for(int i=0;i<slots.Length;i++){
                var p=slots[i]=Marshal.AllocHGlobal(48+960);
                Marshal.Copy(new byte[48],0,p,48);
                Marshal.WriteIntPtr(p,IntPtr.Add(p,48));Marshal.WriteInt32(p,8,960);
                Check(waveInPrepareHeader(h,p,48));Check(waveInAddBuffer(h,p,48));
            }
        }else{
            using(var t=new SpeechSynthesizer())
            using(var stream=new MemoryStream()){
                t.SetOutputToAudioStream(stream,new SpeechAudioFormatInfo(24000,AudioBitsPerSample.Sixteen,AudioChannel.Mono));
                t.Speak("Select the green square. Follow the newest image.");
                stream.Write(new byte[14400],0,14400);speech=stream.ToArray();
            }
        }
        Show();Application.DoEvents();
        if(mic)Check(waveInStart(h));
        var clock=Stopwatch.StartNew();int next=0,a=0;
        using(var bmp=new Bitmap(356,312))
        while(Visible && clock.ElapsedMilliseconds<seconds*1000){
            Application.DoEvents();
            while(mic ? (Marshal.ReadInt32(slots[head],24)&1)!=0 : (a+1)*20<=clock.ElapsedMilliseconds){
                if(mic){
                    var p=slots[head];Marshal.Copy(IntPtr.Add(p,48),audio,0,960);
                    Check(waveInAddBuffer(h,p,48));head=(head+1)%slots.Length;
                }else for(int j=0;j<960;j++)audio[j]=speech[(a*960+j)%speech.Length];
                Console.WriteLine("A "+Convert.ToBase64String(audio));a++;
            }
            if(clock.ElapsedMilliseconds>=next){
                next=((int)clock.ElapsedMilliseconds/100+1)*100;
                do{code=rng.Next(10000,100000);}while(!ids.Add(code));
                cell=rng.Next(4);Refresh();long ts=Epoch();
                using(var g=Graphics.FromImage(bmp)){
                    var dc=g.GetHdc();bool ok=PrintWindow(Handle,dc,1);g.ReleaseHdc(dc);
                    if(!ok)throw new Exception("PrintWindow failed");
                }
                if(bmp.GetPixel(30+cell%2*174,95+cell/2*116).G<180 ||
                   bmp.GetPixel(30+cell%2*174,95+cell/2*116).R>100)throw new Exception("Invalid window pixels");
                using(var ms=new MemoryStream()){
                    bmp.Save(ms,ImageFormat.Jpeg);
                    Console.WriteLine("V "+ts+" "+code+" "+(cell+1)+" "+Convert.ToBase64String(ms.ToArray()));
                }
            }
            System.Threading.Thread.Sleep(1);
        }
        if(mic){
            waveInReset(h);
            foreach(var p in slots){waveInUnprepareHeader(h,p,48);Marshal.FreeHGlobal(p);}
            waveInClose(h);
        }
    }
}
