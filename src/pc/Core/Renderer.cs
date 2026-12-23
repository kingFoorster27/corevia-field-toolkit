using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using System.Diagnostics;
namespace Corevia {
    // Owned by the calling diagnostic worker. No message loop or visible window.
    public sealed class Renderer : IDisposable {
        [StructLayout(LayoutKind.Sequential)]
        struct Format {
            public ushort size, version;
            public uint flags;
            public byte pixelType,colorBits,redBits,redShift,greenBits,greenShift,blueBits,blueShift,alphaBits,alphaShift;
            public byte accumBits,accumRedBits,accumGreenBits,accumBlueBits,accumAlphaBits,depthBits,stencilBits,auxBuffers,layerType,reserved;
            public uint layerMask,visibleMask,damageMask;
        }
        [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr w);
        [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr w,IntPtr dc);
        [DllImport("gdi32.dll")] static extern int ChoosePixelFormat(IntPtr dc,ref Format f);
        [DllImport("gdi32.dll")] static extern bool SetPixelFormat(IntPtr dc,int id,ref Format f);
        [DllImport("opengl32.dll")] static extern IntPtr wglCreateContext(IntPtr dc);
        [DllImport("opengl32.dll")] static extern bool wglMakeCurrent(IntPtr dc,IntPtr context);
        [DllImport("opengl32.dll")] static extern bool wglDeleteContext(IntPtr context);
        [DllImport("opengl32.dll")] static extern IntPtr glGetString(uint id);
        [DllImport("opengl32.dll")] static extern void glViewport(int x,int y,int w,int h);
        [DllImport("opengl32.dll")] static extern void glBegin(uint type);
        [DllImport("opengl32.dll")] static extern void glEnd();
        [DllImport("opengl32.dll")] static extern void glColor3f(float r,float g,float b);
        [DllImport("opengl32.dll")] static extern void glVertex2f(float x,float y);
        [DllImport("opengl32.dll")] static extern void glFinish();
        [DllImport("opengl32.dll")] static extern uint glGetError();
        private Form surface;
        private IntPtr dc,context;
        public string Name { get; private set; }
        public string Vendor { get; private set; }
        public Renderer(){
            try {
                surface=new Form{ShowInTaskbar=false, Width=860,Height=560};
                dc=GetDC(surface.Handle);
                var f=new Format{size=(ushort)Marshal.SizeOf(typeof(Format)),version=1,flags=0x25,colorBits=24};
                int id=ChoosePixelFormat(dc,ref f);
                if(id==0||!SetPixelFormat(dc,id,ref f))throw new InvalidOperationException("Format OpenGL indisponibil.");
                context=wglCreateContext(dc);
                if(context==IntPtr.Zero||!wglMakeCurrent(dc,context))throw new InvalidOperationException("Context OpenGL indisponibil.");
                Vendor=Marshal.PtrToStringAnsi(glGetString(0x1F00))??"";
                Name=Marshal.PtrToStringAnsi(glGetString(0x1F01))??"";
                if(Name==""||Vendor.Contains("Microsoft")||Name.Contains("GDI Generic")||Name.Contains("llvmpipe"))
                    throw new InvalidOperationException("Accelerare hardware indisponibilă.");
                glViewport(0,0,800,480);
            }catch{Dispose();throw;}
        }
        public int Pulse(){
            var time=Stopwatch.StartNew();
            int frames=0;
            while(time.ElapsedMilliseconds<180 && frames<600){
                glBegin(4);
                for(int i=0;i<24;i++){
                    float a=((frames+i)%32)/32f;
                    glColor3f(a,.1f,.6f);glVertex2f(-1,-1);
                    glColor3f(.2f,a,.3f);glVertex2f(1,-1);
                    glColor3f(.9f,.3f,a);glVertex2f(0,1);
                }
                glEnd();glFinish();
                if(glGetError()!=0)throw new InvalidOperationException("Eroare de randare OpenGL.");
                frames++;
            }
            return frames;
        }
        public void Dispose(){
            if(context!=IntPtr.Zero){wglMakeCurrent(IntPtr.Zero,IntPtr.Zero);wglDeleteContext(context);context=IntPtr.Zero;}
            if(dc!=IntPtr.Zero){ReleaseDC(surface.Handle,dc);dc=IntPtr.Zero;}
            if(surface!=null){surface.Dispose();surface=null;}
        }
    }
}
