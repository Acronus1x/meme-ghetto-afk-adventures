using System;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Collections.Generic;
using System.Linq;
using System.Diagnostics;
using System.Security.Cryptography;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Reflection;

namespace Camp;
record Asset(string name,long size,string sha256);
record Manifest(int schema_version,string game_version,string launcher_version,string min_launcher_version,
 string release_tag,string platform,string entrypoint,int save_schema,string notes,Asset game,Asset launcher,Asset[] files,int profile_format=1);
record Package(Manifest Data,byte[] Bytes,byte[] Signature,string? Local=null);
record Pointer(string active,string? previous);
record Transfer(long done,long total,double rate);
class Engine {
 internal const string Repo="Acronus1x/meme-ghetto-afk-adventures", Zip="AFK-Adventures-win-x64.zip";
 internal static readonly string[] Names={"AFK.exe","AFK.pck","mga_guard.dll","README.txt","Godot.txt","OFL.txt"};
 internal static readonly string AppVersion=typeof(Engine).Assembly.GetName().Version!.ToString(3);
 readonly string root,gate;
 readonly HttpClient http;
 readonly byte[] key;
 readonly Func<long> free;
 internal string PointerFile=>Path.Combine(root,"active.json");
 internal Engine(string folder,HttpMessageHandler? mock=null,Func<long>? space=null){
  root=Path.GetFullPath(folder);
  var data=Path.Combine(Environment.GetEnvironmentVariable("APPDATA")??Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),"MemeGhettoAFKAdventures");
  if((root+"\\").StartsWith(data+"\\",StringComparison.OrdinalIgnoreCase))throw new IOException("Выберите папку вне сохранений.");
  gate=Path.Combine(data,"instance.lock");
  using var reader=new StreamReader(typeof(Engine).Assembly.GetManifestResourceStream("Public")!);
  key=Convert.FromBase64String(reader.ReadToEnd());
  free=space??(()=>new DriveInfo(Path.GetPathRoot(root)!).AvailableFreeSpace);
  http=new HttpClient(mock??new HttpClientHandler{AllowAutoRedirect=false}){Timeout=TimeSpan.FromSeconds(35)};
  http.DefaultRequestHeaders.UserAgent.ParseAdd("MemeGhetto-AFK/"+AppVersion);
 }
 static void Need(bool ok,string s="Повреждён пакет обновления."){if(!ok)throw new InvalidDataException(s);}
 static void Regular(string path){
  if(File.Exists(path)||Directory.Exists(path))Need(!File.GetAttributes(path).HasFlag(FileAttributes.ReparsePoint),"Ссылки в установке запрещены.");
 }
 static Version Sem(string v){
  Need(Regex.IsMatch(v,@"^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)\z"),"Неверная версия.");
  return Version.Parse(v);
 }
 internal static string Hash(string path){using var s=File.OpenRead(path);return Convert.ToHexString(SHA256.HashData(s));}
 static bool Good(string path,Asset a){
  Regular(path);
  return File.Exists(path)&&new FileInfo(path).Length==a.size&&Hash(path).Equals(a.sha256,StringComparison.OrdinalIgnoreCase);
 }
 #if FIXTURES
 internal void TestKey(byte[] k)=>k.CopyTo(key,0);
#endif
 internal Package Parse(byte[] bytes,byte[] signature,string? local=null){
  using var ec=ECDsa.Create(); ec.ImportSubjectPublicKeyInfo(key,out _);
  Need(bytes.Length<=65536 && signature.Length==64 && ec.VerifyData(bytes,signature,HashAlgorithmName.SHA256,DSASignatureFormat.IeeeP1363FixedFieldConcatenation),"Подпись манифеста недействительна.");
  var m=JsonSerializer.Deserialize<Manifest>(bytes)!;
  Need(m.schema_version==1&&m.save_schema==1&&(m.profile_format is 1 or 2)&&m.platform=="win-x64"&&m.entrypoint=="AFK.exe"&&m.release_tag=="v"+m.game_version,"Неподдерживаемая версия манифеста или сохранений.");
  Sem(m.game_version); Sem(m.launcher_version);
  Need(Sem(m.min_launcher_version)<=Sem(AppVersion),"Обновите лаунчер вручную из GitHub Releases.");
  Need(m.game.name==Zip&&m.launcher.name=="AFK-Launcher-win-x64.zip");
  Need(m.files.Length==Names.Length&&Names.All(n=>m.files.Count(a=>a.name==n)==1));
  foreach(var a in m.files.Append(m.game).Append(m.launcher))
    Need(a.size>0&&a.size<=536870912&&Regex.IsMatch(a.sha256,@"^[a-fA-F0-9]{64}\z"));
  Need(m.files.Sum(a=>a.size)<=1073741824);
  return new(m,bytes,signature,local);
 }
 internal Package Local(string dir)=>Parse(File.ReadAllBytes(Path.Combine(dir,"manifest.json")),File.ReadAllBytes(Path.Combine(dir,"manifest.sig")),dir);
 async Task<HttpResponseMessage> Get(string url,CancellationToken ct,long offset=0){
  var uri=new Uri(url);
  for(int n=0;n<6;n++){
   Need(uri.Scheme=="https"&&uri.IsDefaultPort&&uri.UserInfo==""&&(uri.Host is "github.com" or "api.github.com" or "release-assets.githubusercontent.com" or "objects.githubusercontent.com"),"Недопустимый источник.");
   using var req=new HttpRequestMessage(HttpMethod.Get,uri);
   if(offset>0)req.Headers.Range=new RangeHeaderValue(offset,null);
   var r=await http.SendAsync(req,HttpCompletionOption.ResponseHeadersRead,ct);
   if((int)r.StatusCode is 301 or 302 or 303 or 307 or 308){
    var next=r.Headers.Location; r.Dispose();uri=new Uri(uri,next!);continue;
   }
   if(!r.IsSuccessStatusCode){var status=r.StatusCode;r.Dispose();throw new HttpRequestException("GitHub • "+(int)status);}
   return r;
  }
  throw new IOException("Слишком много перенаправлений.");
 }
 async Task<byte[]> Small(string url,CancellationToken ct){
  using var r=await Get(url,ct);
  await r.Content.LoadIntoBufferAsync(262144).WaitAsync(ct);
  return await r.Content.ReadAsByteArrayAsync(ct);
 }
 static string Url(string tag,string name)=>"https://github.com/"+Repo+"/releases/download/"+tag+"/"+name;
 internal async Task<Package> Latest(CancellationToken token){
  using var timeout=CancellationTokenSource.CreateLinkedTokenSource(token);
  timeout.CancelAfter(TimeSpan.FromSeconds(15));var ct=timeout.Token;
  using var doc=JsonDocument.Parse(await Small("https://api.github.com/repos/"+Repo+"/releases/latest",ct));
  var j=doc.RootElement;
  Need(!j.GetProperty("draft").GetBoolean()&&!j.GetProperty("prerelease").GetBoolean());
  var tag=j.GetProperty("tag_name").GetString()!;
  Need(tag.StartsWith('v'));Sem(tag[1..]);
  var assets=j.GetProperty("assets").EnumerateArray().ToArray();
  foreach(var name in new[]{Zip,"manifest.json","manifest.sig","AFK-Launcher-win-x64.zip"})
    Need(assets.Count(a=>a.GetProperty("name").GetString()==name&&a.GetProperty("browser_download_url").GetString()==Url(tag,name))==1);
  var p=Parse(await Small(Url(tag,"manifest.json"),ct),await Small(Url(tag,"manifest.sig"),ct));
  Need(p.Data.release_tag==tag);
  return p;
 }
 string Dir(string id){
  Need(Regex.IsMatch(id,@"^\d+\.\d+\.\d+-[a-f0-9]{32}\z"));
  var path=Path.Combine(root,id);Regular(path);return path;
 }
 internal Pointer? State(){
  Regular(root);Regular(PointerFile);
  return File.Exists(PointerFile)?JsonSerializer.Deserialize<Pointer>(File.ReadAllBytes(PointerFile)):null;
 }
 internal Package? Installed()=>State() is {} s?Local(Dir(s.active)):null;
 internal string Active()=>Dir(State()!.active);
 void Atomic(Pointer p){
  var tmp=PointerFile+"."+Guid.NewGuid().ToString("N");
  using(var f=new FileStream(tmp,FileMode.CreateNew)){JsonSerializer.Serialize(f,p);f.Flush(true);}
  File.Move(tmp,PointerFile,true);
 }
 internal void Verify(string dir,Manifest m){
  Need(Directory.GetFileSystemEntries(dir).Length==Names.Length+2,"В папке игры есть лишние или отсутствующие файлы.");
  foreach(var a in m.files)Need(Good(Path.Combine(dir,a.name),a),"Восстановите файл "+a.name);
 }
 internal string Ready(){
  var dir=Active(); Verify(dir,Local(dir).Data);return Path.Combine(dir,"AFK.exe");
 }
 FileStream Lease(){
  Directory.CreateDirectory(Path.GetDirectoryName(gate)!);
  try{return new FileStream(gate,FileMode.OpenOrCreate,FileAccess.ReadWrite,FileShare.None);}
  catch(IOException e) when((e.HResult&65535)==32){throw new IOException("Игра запущена. Закройте её и повторите.");}
 }
 internal bool Running(){try{using var f=Lease();return false;}catch(IOException){return true;}}
 internal void Rollback(){
  var lockPath=Path.Combine(root,"update.lock");Regular(lockPath);
  using var writer=new FileStream(lockPath,FileMode.OpenOrCreate,FileAccess.ReadWrite,FileShare.None);
  using var lease=Lease();var state=State()!;
  Need(state.previous!=null,"Нет предыдущей версии.");
  var path=Dir(state.previous!);var old=Local(path);
  Need(old.Data.save_schema==Installed()!.Data.save_schema && old.Data.profile_format>=Installed()!.Data.profile_format,"Версия до 0.4 не поддерживает новые профили. Откат заблокирован.");
  Verify(path,old.Data);Atomic(new(state.previous!,state.active));
 }
 async Task Fetch(Package p,string path,IProgress<Transfer>? progress,CancellationToken ct){
  var a=p.Data.game;
  Regular(path);
  if(Good(path,a))return;
  long offset=File.Exists(path)?new FileInfo(path).Length:0;
  if(offset>=a.size||p.Local!=null)offset=0;
  using var response=p.Local==null?await Get(Url(p.Data.release_tag,Zip),ct,offset):null;
  if(response?.StatusCode!=HttpStatusCode.PartialContent)offset=0;
  else Need(response.Content.Headers.ContentRange?.From==offset&&response.Content.Headers.ContentRange?.Length==a.size);
  using Stream input=response==null?File.OpenRead(Path.Combine(p.Local!,Zip)):await response.Content.ReadAsStreamAsync(ct);
  var clock=Stopwatch.StartNew();
  using(var output=new FileStream(path,offset==0?FileMode.Create:FileMode.Append,FileAccess.Write,FileShare.None)){
   var buffer=new byte[131072];long count=offset;
   while(true){
    using var timeout=CancellationTokenSource.CreateLinkedTokenSource(ct);
    timeout.CancelAfter(TimeSpan.FromSeconds(30));
    int n=await input.ReadAsync(buffer.AsMemory(),timeout.Token);
    if(n==0)break;
    count+=n;Need(count<=a.size);
    await output.WriteAsync(buffer.AsMemory(0,n),ct);
    progress?.Report(new(count,a.size,(count-offset)/Math.Max(clock.Elapsed.TotalSeconds,.01)));
   }
   output.Flush(true);
  }
  if(!Good(path,a)){
   if(new FileInfo(path).Length>=a.size)File.Delete(path);
   throw new InvalidDataException("Загрузка неполна или SHA-256 не совпадает. Повторите.");
  }
 }
 internal static void Extract(string archive,string dir,Manifest m,CancellationToken token){
  using var zip=ZipFile.OpenRead(archive);
  var remaining=m.files.ToDictionary(a=>a.name,StringComparer.Ordinal);
  Need(zip.Entries.Count==remaining.Count);
  foreach(var e in zip.Entries){
   token.ThrowIfCancellationRequested();
   Need(Names.Contains(e.FullName)&&remaining.ContainsKey(e.FullName));
   var meta=remaining[e.FullName];remaining.Remove(e.FullName);
   int mode=(e.ExternalAttributes>>16)&0xf000;
   Need((mode==0||mode==0x8000)&&(e.ExternalAttributes&0x410)==0&&e.Length==meta.size);
   using var input=e.Open();
   using var output=new FileStream(Path.Combine(dir,e.FullName),FileMode.CreateNew,FileAccess.Write,FileShare.None);
   var buffer=new byte[131072];long size=0;
   while(true){
    token.ThrowIfCancellationRequested();
    int n=input.Read(buffer);if(n==0)break;
    size+=n;Need(size<=meta.size);output.Write(buffer,0,n);
   }
   Need(size==meta.size);output.Flush(true);
  }
 }
 internal async Task Install(Package offer,IProgress<Transfer>? progress,CancellationToken ct){
  var p=Parse(offer.Bytes,offer.Signature,offer.Local);
  var m=p.Data;
  Directory.CreateDirectory(root);Regular(root);
  var guard=Path.Combine(root,"update.lock");Regular(guard);
  using var writer=new FileStream(guard,FileMode.OpenOrCreate,FileAccess.ReadWrite,FileShare.None);
  using(Lease()){}
  var before=State();
  if(before!=null)Need(Sem(m.game_version)>=Sem(before.active.Split('-')[0]),"Понижение версии заблокировано.");
  Need(free()>m.files.Sum(a=>a.size)+m.game.size+33554432,"Недостаточно места на диске.");
  var downloads=Path.GetFullPath(root).Equals(Path.Combine(AppContext.BaseDirectory,"Game"),StringComparison.OrdinalIgnoreCase)?Path.Combine(AppContext.BaseDirectory,"Downloads"):root;
  Directory.CreateDirectory(downloads);Regular(downloads);
  var cache=Path.Combine(downloads,m.game.sha256+".part");
  await Fetch(p,cache,progress,ct);
  var id=m.game_version+"-"+Guid.NewGuid().ToString("N");
  var dir=Dir(id);
  Directory.CreateDirectory(dir);
  try{
   Extract(cache,dir,m,ct);
   File.WriteAllBytes(Path.Combine(dir,"manifest.json"),p.Bytes);
   File.WriteAllBytes(Path.Combine(dir,"manifest.sig"),p.Signature);
   Verify(dir,m);ct.ThrowIfCancellationRequested();
   using var lease=Lease();
   Need(State()==before,"Установка уже изменилась.");
   Atomic(new(id,before?.active.StartsWith(m.game_version+"-")==true?before.previous:before?.active));
  }catch{
   foreach(var name in Names.Append("manifest.json").Append("manifest.sig"))
    try{File.Delete(Path.Combine(dir,name));}catch(IOException){}
   try{Directory.Delete(dir);}catch(IOException){}
   throw;
  }
  try{File.Delete(cache);}catch(IOException){}catch(UnauthorizedAccessException){}
 }
}
