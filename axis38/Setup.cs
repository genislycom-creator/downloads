using System;
using System.IO;
using System.Diagnostics;
using Microsoft.Win32;
using System.Security.Cryptography;
using System.Reflection;
using System.Windows.Forms;
using System.Threading;
[assembly:AssemblyVersion("3.8.0.0")]
[assembly:AssemblyProduct("Axis")]
[assembly:AssemblyCompany("Genisly")]
class Setup {
 static string Dir(string parent,string child) {
  string p=Path.Combine(parent,child);
  Directory.CreateDirectory(p);
  if((File.GetAttributes(p)&FileAttributes.ReparsePoint)!=0) throw new IOException("Linked directory refused: "+p);
  return p;
 }
 static byte[] Read(string name) {
  using(var s=Assembly.GetExecutingAssembly().GetManifestResourceStream(name))
  using(var b=new MemoryStream()){s.CopyTo(b);return b.ToArray();}
 }
 static string Hash(byte[] data){using(var h=SHA256.Create())return BitConverter.ToString(h.ComputeHash(data));}
 static string Put(string dir,string name,string res){
  string p=Path.Combine(dir,name), t=p+"."+Guid.NewGuid()+".tmp";
  byte[] data=Read(res);
  if(!File.Exists(p)){
   try {using(var f=new FileStream(t,FileMode.CreateNew,FileAccess.Write))f.Write(data,0,data.Length);
    if(Hash(data)!=Hash(File.ReadAllBytes(t)))throw new IOException("Write verification failed: "+name);
    File.Move(t,p);
   }finally{if(File.Exists(t))File.Delete(t);}
  }
  if((File.GetAttributes(p)&FileAttributes.ReparsePoint)!=0 || new FileInfo(p).Length!=data.Length || Hash(data)!=Hash(File.ReadAllBytes(p)))throw new IOException("Existing file differs. Preserved "+p);
  return p;
 }
 static string Drive(){
  string best=null;
  foreach(var d in DriveInfo.GetDrives()){
   if(d.Name[0]<'E'||d.DriveType!=DriveType.Fixed||!d.IsReady||d.Name.Substring(0,2).Equals(Environment.GetEnvironmentVariable("SystemDrive"),StringComparison.OrdinalIgnoreCase))continue;
   if(Directory.Exists(Path.Combine(d.Name,@"Genisly\Launcher\Axis-3.8-Public")))return d.Name;
   if(best==null||Directory.Exists(Path.Combine(d.Name,@"Genisly\Launcher")))best=d.Name;
  }
  if(best==null)throw new IOException("Axis requires a local data drive E: through Z:.");
  return best;
 }
 [STAThread] static int Main(string[] args){
  bool quiet=args.Length==1&&args[0]=="/quiet";
  try{
   if(!Environment.Is64BitOperatingSystem)throw new Exception("64-bit Windows is required.");
   using(var gate=new Mutex(false,@"Local\GenislyAxis38Install")){
    if(!gate.WaitOne(0))return 2;
    string root=Dir(Dir(Drive(),"Genisly"),"Launcher");
    string state=Dir(root,"ReleaseCenter"),dir=Dir(root,"Axis-3.8-Public");
    Dir(state,"Diagnostics");Dir(dir,"Temp");
    Put(state,"trusted-public.xml","anchor");
    Put(dir,"release-engine.ps1","engine");
    string exe=Put(dir,"Axis.exe","app");
    Process app=null;
    foreach(var p in Process.GetProcessesByName("Axis")){
     try{if(p.MainModule.FileName.Equals(exe,StringComparison.OrdinalIgnoreCase)){app=p;break;}}catch(System.ComponentModel.Win32Exception){}
    }
    if(app==null)app=Process.Start(new ProcessStartInfo(exe){WorkingDirectory=dir,UseShellExecute=false});
    for(int i=0;i<100;i++){Thread.Sleep(150);app.Refresh();if(app.HasExited)throw new Exception("Axis exited with code "+app.ExitCode);if(app.MainWindowHandle!=IntPtr.Zero && app.Responding)break;}
    if(app.MainWindowHandle==IntPtr.Zero||!app.Responding)throw new Exception("Axis did not open a responsive window.");
    using(var k=Registry.CurrentUser.CreateSubKey(@"Software\Classes\genisly")){
     k.SetValue("","URL:Genisly Axis");k.SetValue("URL Protocol","");
     using(var cmd=k.CreateSubKey(@"shell\open\command"))cmd.SetValue("",(char)34+exe+(char)34);
    }
    using(var k=Registry.CurrentUser.CreateSubKey(@"Software\Microsoft\Windows\CurrentVersion\App Paths\Axis.exe"))k.SetValue("",exe);
    return 0;
   }
  }catch(Exception e){if(quiet)Console.Error.WriteLine(e.ToString());else MessageBox.Show(e.Message,"Axis 3.8 Setup");return 1;}
 }
}
