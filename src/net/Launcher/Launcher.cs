// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) Corevia Tech Solutions
using System;
using System.IO;
using System.Reflection;
using System.Diagnostics;

using System.Windows.Forms;
[assembly: AssemblyCompany("Corevia Tech Solutions")]
[assembly: AssemblyProduct("Corevia NET OPS")]
[assembly: AssemblyTitle("Corevia NET OPS")]
[assembly: AssemblyVersion("9.0.0.0")]
[assembly: AssemblyFileVersion("9.0.0.0")]
internal class NetOps {
    [System.Runtime.InteropServices.DllImport("kernel32.dll",CharSet=System.Runtime.InteropServices.CharSet.Unicode,ExactSpelling=true)]
    static extern int GetPackagesByPackageFamily(string family,ref uint count,IntPtr names,ref uint size,IntPtr buffer);
    [System.Runtime.InteropServices.DllImport("kernel32.dll",CharSet=System.Runtime.InteropServices.CharSet.Unicode,ExactSpelling=true)]
    static extern int GetPackagePathByFullName(string name,ref uint length,System.Text.StringBuilder path);
    static string PackagedShell(string programs){
        const string family="Microsoft.PowerShell_8wekyb3d8bbwe";
        IntPtr names=IntPtr.Zero,buffer=IntPtr.Zero;
        try{
            uint count=0,size=0;
            if(GetPackagesByPackageFamily(family,ref count,names,ref size,buffer)!=122 || count==0 || count>128 || size>65536)return null;
            names=System.Runtime.InteropServices.Marshal.AllocHGlobal((int)count*IntPtr.Size);
            buffer=System.Runtime.InteropServices.Marshal.AllocHGlobal((int)size*2);
            if(GetPackagesByPackageFamily(family,ref count,names,ref size,buffer)!=0)return null;
            string selected=null;
            Version best=new Version(0,0);
            for(int i=0;i<count;i++){
                string name=System.Runtime.InteropServices.Marshal.PtrToStringUni(System.Runtime.InteropServices.Marshal.ReadIntPtr(names,i*IntPtr.Size));
                string[] parts=name.Split('_');
                Version version;
                if(parts.Length!=5 || parts[0]!="Microsoft.PowerShell" || parts[4]!="8wekyb3d8bbwe" || !Version.TryParse(parts[1],out version) || version.Major!=7 || version<=best)continue;
                uint capacity=1024;
                var path=new System.Text.StringBuilder((int)capacity);
                if(GetPackagePathByFullName(name,ref capacity,path)!=0)continue;
                string trusted=Path.Combine(programs,"WindowsApps",name);
                if(!String.Equals(path.ToString(),trusted,StringComparison.OrdinalIgnoreCase))continue;
                string exe=Path.Combine(trusted,"pwsh.exe");
                if(File.Exists(exe)){selected=exe;best=version;}
            }
            return selected;
        }catch(EntryPointNotFoundException){return null;}
        finally{
            if(names!=IntPtr.Zero)System.Runtime.InteropServices.Marshal.FreeHGlobal(names);
            if(buffer!=IntPtr.Zero)System.Runtime.InteropServices.Marshal.FreeHGlobal(buffer);
        }
    }
    static string Shell() {
        // Use the system installation, not PATH or a writable per-user preference.
        string programs=Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
        if(Environment.Is64BitOperatingSystem && !Environment.Is64BitProcess){
            using(var h=Microsoft.Win32.RegistryKey.OpenBaseKey(Microsoft.Win32.RegistryHive.LocalMachine, Microsoft.Win32.RegistryView.Registry64))
            using(var key=h.OpenSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion")){
                if(key!=null) programs=(string)key.GetValue("ProgramFilesDir",programs);
            }
        }
        string stable=Path.Combine(programs,@"PowerShell\7\pwsh.exe");
        if(File.Exists(stable) && FileVersionInfo.GetVersionInfo(stable).FileMajorPart==7)return stable;
        string packaged=PackagedShell(programs);
        if(packaged!=null)return packaged;
        return Path.Combine(Environment.SystemDirectory,@"WindowsPowerShell\v1.0\powershell.exe");
    }
    [STAThread] static int Main(string[] args){
        const string edition="Lite";

        try{
            string root=AppDomain.CurrentDomain.BaseDirectory;
            string file=Path.Combine(root,"NetworkToolkit.ps1");
            if(!File.Exists(file))throw new FileNotFoundException("NetworkToolkit.ps1 is missing. Extract the complete ZIP first.");
            string shell=Shell();
            var start=new ProcessStartInfo(shell,"-NoLogo -NoProfile -STA -File \""+file+"\" -Edition "+edition);
            bool check=Array.IndexOf(args,"--self-test")>=0;
            if(check)start.Arguments+=" -SmokeTest";
            start.WorkingDirectory=root;start.UseShellExecute=false;start.CreateNoWindow=true;
            using(var child=Process.Start(start)){
                child.WaitForExit();
                if(check)return child.ExitCode;
                if(child.ExitCode!=0)throw new Exception("Startup failed ("+child.ExitCode+"). Check your PowerShell installation and script policy. Contact your administrator if PowerShell 7 is blocked.");
            }
            return 0;
        }catch(Exception e){if(Array.IndexOf(args,"--self-test")>=0)return 1;MessageBox.Show(e.Message,"Corevia NET OPS",MessageBoxButtons.OK,MessageBoxIcon.Error);return 1;}
    }
}
