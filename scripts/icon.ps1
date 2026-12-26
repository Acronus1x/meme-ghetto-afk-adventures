param([string]$Executable = "$PSScriptRoot/../build/AFK.exe")
$ErrorActionPreference='Stop'
Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.ComponentModel;
public static class AfkIcon {
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr BeginUpdateResource(string file,bool clear);
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool UpdateResource(IntPtr h,IntPtr type,IntPtr name,ushort lang,byte[] bytes,uint size);
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool EndUpdateResource(IntPtr h,bool discard);
 public static void Set(string file,string ico){
  byte[] bytes=File.ReadAllBytes(ico);
  int n=BitConverter.ToUInt16(bytes,4);
  var group=new byte[6+n*14];
  Array.Copy(bytes,group,6);
  var h=BeginUpdateResource(file,false);
  if(h==IntPtr.Zero) throw new Win32Exception();
  try{
   for(int i=0;i<n;i++){
    int p=6+16*i;
    var img=new byte[BitConverter.ToInt32(bytes,p+8)];
    Array.Copy(bytes,BitConverter.ToInt32(bytes,p+12),img,0,img.Length);
    Array.Copy(bytes,p,group,6+14*i,12);
    group[18+14*i]=(byte)(i+1);
    if(!UpdateResource(h,(IntPtr)3,(IntPtr)(i+1),0,img,(uint)img.Length))throw new Win32Exception();
   }
   if(!UpdateResource(h,(IntPtr)14,(IntPtr)1,0,group,(uint)group.Length))throw new Win32Exception();
  } catch { EndUpdateResource(h,true); throw; }
  if(!EndUpdateResource(h,false))throw new Win32Exception();
 }
}
"@
[AfkIcon]::Set((Resolve-Path -LiteralPath $Executable).Path,"$PSScriptRoot/../game/emblem.ico")
