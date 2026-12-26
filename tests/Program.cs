using Camp;
using System;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Linq;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using System.Diagnostics;
using System.Security.Cryptography;
using System.IO.Compression;
using System.Net.Http.Headers;

var folder=Path.GetFullPath("qa/Испытание "+Guid.NewGuid().ToString("N"));
var root=Path.Combine(folder,"Установка");
var data=Path.Combine(folder,"AppData","Roaming");
Directory.CreateDirectory(data);
Environment.SetEnvironmentVariable("APPDATA",data);
Environment.SetEnvironmentVariable("LOCALAPPDATA",folder);
var e=new Engine(root);
var newer=e.Local(args[0]);
void Assert(bool ok,string s){if(!ok)throw new Exception(s);Console.WriteLine("OK "+s);}
async Task Reject(string s,Func<Task> run){
 try{await run();}catch(Exception x){Console.WriteLine("REJECT "+s+" "+x.GetType().Name);return;}
 throw new Exception("Unexpected success "+s);
}
string Values()=>string.Join(",",Directory.GetFiles(Path.Combine(data,"MemeGhettoAFKAdventures","profiles")).OrderBy(f=>f).Select(Engine.Hash));
async Task Profiles(string mode){
 var log=Path.Combine(folder,mode+".log");
 using var proc=Process.Start(new ProcessStartInfo(Path.GetFullPath("tools/Godot_v4.4.1-stable_win64_console.exe")){
 Arguments="--headless --path game --log-file \""+log+"\" --quit-after 10 --script res://../tests/profiles.gd -- "+mode,CreateNoWindow=true})!;
 await proc.WaitForExitAsync();Assert(proc.ExitCode==0&&File.ReadAllText(log).Contains("PROFILES_OK"),mode+" 5 slots");
}
async Task Launch(string version,bool force){
 string path=e.Ready(),log=Path.Combine(folder,"game"+Guid.NewGuid()+".log");
 using var p=Process.Start(new ProcessStartInfo(path){WorkingDirectory=Path.GetDirectoryName(path)!,Arguments="--log-file \""+log+"\" --quit-after "+(force?900:90),WindowStyle=ProcessWindowStyle.Hidden})!;
 try{
 if(force){
  for(int i=0;i<100&&!e.Running();i++)await Task.Delay(100);
  Assert(e.Running(),"game holds guard");
  await Reject("game running",()=>e.Install(newer,null,default));
  p.Kill();
 }
 await p.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(20));
 if(!force)Assert(p.ExitCode==0&&File.ReadAllText(log).Contains("AFK_READY "+version),"EXE "+version);
 else {int ms=0;while(e.Running()&&ms<4000){await Task.Delay(50);ms+=50;}Assert(!e.Running(),"crash releases guard after "+ms+" ms");}
 }finally{if(!p.HasExited)p.Kill();}
}
var older=args.Length>1?e.Local(args[1]):newer;
await e.Install(older,null,default);
Assert(e.Ready().EndsWith("AFK.exe"),"clean install "+older.Data.game_version);
await Launch(older.Data.game_version,false);
await Profiles("create");
var initial=Values();
await Launch(older.Data.game_version,true);
var prior=e.State();
await Reject("invalid signature",()=>e.Install(newer with{Signature=new byte[64]},null,default));
await Reject("space",()=>new Engine(root,null,()=>0).Install(newer,null,default));
using(var writer=new FileStream(Path.Combine(root,"update.lock"),FileMode.OpenOrCreate,FileAccess.ReadWrite,FileShare.None))
 await Reject("parallel install",()=>e.Install(newer,null,default));
var bad=Path.Combine(folder,"bad"); Directory.CreateDirectory(bad);
var bz=Path.Combine(bad,Engine.Zip);
File.Copy(Path.Combine(args[0],Engine.Zip),bz);
using(var f=File.OpenWrite(bz))f.WriteByte(0);
if(args.Length>1)await Reject("bad hash",()=>e.Install(newer with{Local=bad},null,default));
var unpack=Path.Combine(folder,"unpack");Directory.CreateDirectory(unpack);
await Reject("cancel extraction",()=>Task.Run(()=>Engine.Extract(Path.Combine(args[0],Engine.Zip),unpack,newer.Data,new CancellationToken(true))));
File.WriteAllText(bz,"broken");
await Reject("corrupt ZIP",()=>Task.Run(()=>Engine.Extract(bz,unpack,newer.Data,default)));
using(var zip=ZipFile.Open(bz+".zip",ZipArchiveMode.Create)){
 foreach(var n in Engine.Names)zip.CreateEntry(n=="AFK.exe"?"../AFK.exe":n);
}
await Reject("Zip Slip",()=>Task.Run(()=>Engine.Extract(bz+".zip",unpack,newer.Data,default)));
using(var signer=ECDsa.Create(ECCurve.NamedCurves.nistP256)){
 var t=new Engine(root);t.TestKey(signer.ExportSubjectPublicKeyInfo());
 var invalid=JsonSerializer.SerializeToUtf8Bytes(newer.Data with{schema_version=5});
 var sig=signer.SignData(invalid,HashAlgorithmName.SHA256);
 await Reject("signed wrong schema",()=>Task.Run(()=>t.Parse(invalid,sig)));
}
var handler=new Sim(args[0],newer);
var remote=new Engine(root,handler);
await Reject("offline",async()=>{await remote.Latest(default);});
Assert(remote.Ready()==e.Ready(),"offline play");
handler.Online=true;
var r=await remote.Latest(default);
if(args.Length>1){
 await Reject("interrupted download",()=>remote.Install(r,null,default));
 Assert(e.State()==prior&&initial==Values(),"old version and saves unchanged");
}
await remote.Install(r,null,default);
if(args.Length>1)Assert(handler.Resumed,"range resume");
Assert(initial==Values(),"all profile hashes unchanged");
await Launch(newer.Data.game_version,false);
File.WriteAllText(Path.Combine(e.Active(),"README.txt"),"corrupt");
await Reject("damaged installation",()=>Task.Run(()=>e.Ready()));
await e.Install(newer,null,default);
Assert(e.Ready()!=null,"offline repair");
if(args.Length>1){
 await Reject("downgrade",()=>e.Install(older,null,default));
 if(older.Data.profile_format<newer.Data.profile_format){await Reject("incompatible rollback",()=>Task.Run(()=>e.Rollback()));Assert(e.Installed()!.Data.game_version==newer.Data.game_version,"new version retained");}
 else {e.Rollback();Assert(e.Installed()!.Data.game_version==older.Data.game_version,"rollback");e.Rollback();}
}
Assert(initial==Values(),"unchanged before offline simulation");
await Profiles("check");
Console.WriteLine("ACCEPTANCE_PASS");

class Sim(string dir,Package p):HttpMessageHandler{
 public bool Online,Resumed;
 protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage req,CancellationToken ct){
  if(!Online)throw new HttpRequestException();
  var m=p.Data;var n=req.RequestUri!.Segments.Last();
  var res=new HttpResponseMessage(HttpStatusCode.OK);
  if(n=="latest"){
   var assets=new[]{Engine.Zip,m.launcher.name,"manifest.json","manifest.sig"}.Select(name=>new{name,browser_download_url="https://github.com/"+Engine.Repo+"/releases/download/"+m.release_tag+"/"+name});
   res.Content=new ByteArrayContent(JsonSerializer.SerializeToUtf8Bytes(new{draft=false,prerelease=false,tag_name=m.release_tag,assets}));
  }else if(n==Engine.Zip){
   var f=File.OpenRead(Path.Combine(dir,n));
   if(req.Headers.Range is {} range){
    var start=range.Ranges.Single().From!.Value;
    res.StatusCode=HttpStatusCode.PartialContent;f.Position=start;
    res.Content=new StreamContent(f);res.Content.Headers.ContentRange=new ContentRangeHeaderValue(start,f.Length-1,f.Length);Resumed=true;
   }else{using(f){var buf=new byte[1048576];f.ReadExactly(buf);res.Content=new ByteArrayContent(buf);}}
  }else res.Content=new ByteArrayContent(File.ReadAllBytes(Path.Combine(dir,n)));
  return Task.FromResult(res);
 }
}

