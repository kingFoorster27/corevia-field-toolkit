// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) Corevia Tech Solutions
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("Corevia Camera Configurator LITE")]
[assembly: AssemblyDescription("CCTV discovery, ONVIF provisioning, validation and integrated device console")]
[assembly: AssemblyCompany("Corevia")]
[assembly: AssemblyProduct("Corevia Camera Configurator")]
[assembly: AssemblyVersion("8.0.0.0")]
[assembly: AssemblyFileVersion("8.0.0.0")]

internal static class Program
{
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
    [STAThread]
    private static int Main(string[] args)
    {
        string root = AppDomain.CurrentDomain.BaseDirectory;
        string script = Path.Combine(root, "CameraConfigurator.ps1");
        if (!File.Exists(script))
        {
            MessageBox.Show("CameraConfigurator.ps1 is missing. Extract the complete ZIP first.", "Corevia Camera Configurator", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 2;
        }

        string powershell = Shell();
        var start = new ProcessStartInfo
        {
            FileName = powershell,
            Arguments = "-NoLogo -NoProfile -STA -File \"" + script + "\" -Edition " + "Lite",
            WorkingDirectory = root,
            UseShellExecute = false,
            CreateNoWindow = true,
            WindowStyle = ProcessWindowStyle.Hidden
        };
        bool check=Array.IndexOf(args,"--self-test")>=0;
        if(check)start.Arguments+=" -LayoutSmokeTest";
        try {
            using(var child=Process.Start(start)){
                child.WaitForExit();
                if(!check && child.ExitCode!=0)
                    MessageBox.Show("Startup failed (code "+child.ExitCode+"). Check that the ZIP was extracted and PowerShell 7 is installed in Program Files. If scripts are blocked, contact your administrator.","Corevia Camera Configurator",MessageBoxButtons.OK,MessageBoxIcon.Error);
                return child.ExitCode;
            }
        }
        catch (Exception ex) { MessageBox.Show(ex.Message, "Unable to start the application", MessageBoxButtons.OK, MessageBoxIcon.Error); return 1; }
    }
}
