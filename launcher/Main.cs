using System;
using System.IO;
using System.Diagnostics;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media.Imaging;
using System.Threading;
using System.Threading.Tasks;
using System.Text.Json;
using System.Net.Http;
using System.Windows.Threading;

namespace Camp;
public partial class Main:Window {
 static readonly string Home=Path.Combine(AppContext.BaseDirectory,"LauncherData");
 readonly string config=Path.Combine(Home,"settings.json");
 string root=Path.Combine(AppContext.BaseDirectory,"Game");
 Engine engine=null!;
 Package? active,offer;
 CancellationTokenSource? job;
 bool checking,damaged,playing;
 readonly DispatcherTimer timer=new(){Interval=TimeSpan.FromSeconds(2)};
 record Options(string folder,bool auto);
 [STAThread] public static void MainEntry(){new Application().Run(new Main());}
 public Main(){
  InitializeComponent();
  VersionText.Text="Лаунчер  "+Engine.AppVersion+"   /   Windows x64";
  var cuts=JsonSerializer.Deserialize<int[][][]>(Application.GetResourceStream(new Uri("regions.json",UriKind.Relative)).Stream)!;
  var heroes=new BitmapImage(new Uri("pack://application:,,,/trail.png"));
  var shaman=new BitmapImage(new Uri("pack://application:,,,/acronus.png"));
  int[] order={5,3,4,0,1,2};
  for(int i=0;i<6;i++){
   int id=order[i];var r=cuts[id==5?6:0][id==5?0:id*6];
   if(id==5)r=new[]{56,18,214,267};
   if(i==0)Icon=new BitmapImage(new Uri("pack://application:,,,/emblem.png"));
   var img=new Image{Source=new CroppedBitmap(id==5?shaman:heroes,new Int32Rect(r[0],r[1],r[2],r[3])),Height=88};
   Canvas.SetLeft(img,394+i*89-44.0*r[2]/r[3]);Canvas.SetBottom(img,22); Cast.Children.Add(img);
  }
  try{var o=JsonSerializer.Deserialize<Options>(File.ReadAllText(config))!;root=Path.GetFullPath(o.folder,AppContext.BaseDirectory);Auto.IsChecked=o.auto;}catch{}
  Loaded+=async (_,_)=>{Setup();await Scan(true);};
  timer.Tick+=(_,_)=>{if(job==null&&engine!=null&&playing!=engine.Running())Display();};timer.Start();
  Closing+=(_,_)=>job?.Cancel();
 }
 void Setup(){
  try{
   Directory.CreateDirectory(Home);
   Directory.CreateDirectory(Path.Combine(AppContext.BaseDirectory,"Downloads"));
  }catch(IOException){Say("Нет доступа к папке. Перенесите лаунчер в доступную для записи папку.");}
   catch(UnauthorizedAccessException){Say("Выберите доступную для записи папку.");}
  try{engine=new Engine(root);}catch(IOException x){Say(x.Message);root=Path.Combine(AppContext.BaseDirectory,"Game");engine=new Engine(root);}
  Folder.Text=root;Folder.ToolTip=root;offer=null;Read();
  try{offer=engine.Local(Path.Combine(AppContext.BaseDirectory,"packages"));}catch{}
  Display();
 }
 void Read(){
  active=null;damaged=false;
  try{active=engine.Installed();}catch{damaged=true;}
 }
 bool Upgrade=>offer!=null&&(active==null||Version.Parse(offer.Data.game_version)>Version.Parse(active.Data.game_version));
 void Display(){
  playing=engine.Running();
  var latest=Upgrade?offer:active??offer;
  Installed.Text=active?.Data.game_version??(damaged?"Нужен ремонт":"Нет");
  Available.Text=latest==null?"—":latest.Data.game_version+"   ·   "+(latest.Data.game.size/1048576d).ToString("F1")+" МБ";
  Notes.Text=latest?.Data.notes??"Здесь появятся новости первой доступной версии. Для установки без сети положите подписанный комплект в папку packages рядом с лаунчером.";
  PatchTag.Text=latest?.Data.release_tag??"";
  Action.Content=job!=null&&!checking?"Отменить":playing?"Игра запущена":damaged?"Восстановить":active==null?"Установить":Upgrade?"Обновить":"Играть";
  Action.IsEnabled=job!=null?!checking||(active!=null&&!Upgrade&&!damaged&&!playing):!playing&&(active!=null||offer!=null);
  Check.IsEnabled=Choose.IsEnabled=job==null;
  Repair.IsEnabled=job==null&&!playing&&(active!=null||offer!=null);
  PlayLocal.Visibility=active!=null&&Upgrade&&!damaged?Visibility.Visible:Visibility.Collapsed;
  PlayLocal.IsEnabled=!playing&&job==null;
  Back.IsEnabled=false;
  try{Back.IsEnabled=job==null&&!playing&&engine.State()?.previous!=null;}catch{}
 }
 void Say(string s){Info.Text=s;Info.ToolTip=s;}
 void SaveOptions(object? sender,RoutedEventArgs? e){
  try{Directory.CreateDirectory(Home);File.WriteAllText(config,JsonSerializer.Serialize(new Options(root==Path.Combine(AppContext.BaseDirectory,"Game")?"Game":root,Auto.IsChecked==true)));}catch(Exception x){Say(x.Message);}
 }
 async void Refresh(object s,RoutedEventArgs e)=>await Scan(false);
 async Task Scan(bool startup){
  if(job!=null)return;
  checking=true;job=new();Display();Say("Проверяем GitHub Releases…");
  try{
   var result=await engine.Latest(job.Token);
   if(offer==null||Version.Parse(result.Data.game_version)>Version.Parse(offer.Data.game_version))offer=result;
   Say(Upgrade?"Новая версия готова к загрузке.":"Установлена актуальная версия.");
  }catch(Exception x){
   Say(offer?.Local!=null?"Доступен локальный комплект.":x is HttpRequestException or OperationCanceledException?"GitHub недоступен. "+(active!=null?"Можно играть без сети.":"Повторите проверку позже."):x.Message);
  }finally{job.Dispose();job=null;checking=false;Display();}
  if(IsVisible&&startup&&Upgrade&&active!=null&&Auto.IsChecked==true&&!playing)await Update(false);
 }
 async void Go(object s,RoutedEventArgs e){
  if(job!=null&&!checking){job.Cancel();return;}
  if(checking&&(Upgrade||damaged||active==null))return;
  if(!checking&&(Upgrade||damaged||active==null)){await Update(damaged);return;}
  Play(s,e);
 }
 void Play(object s,RoutedEventArgs e){
  if(playing||engine.Running()){Display();return;}
  if(checking)job?.Cancel();
  try{
   var exe=engine.Ready();
   Process.Start(new ProcessStartInfo(exe){WorkingDirectory=Path.GetDirectoryName(exe)!,UseShellExecute=false});
   Close();
  }catch(Exception x){damaged=true;Display();Say(x.Message);}
 }
 async void Fix(object s,RoutedEventArgs e)=>await Update(true);
 async Task Update(bool fix){
  if(job!=null)return;
  job=new();Display();Bar.Value=0;
  try{
   var p=fix&&active!=null&&offer?.Data.game_version!=active.Data.game_version?active:offer??active!;
   if(p==active)p=p with {Local=null};
   Say("Проверяем пакет…");
   var progress=new Progress<Transfer>(x=>{
    Bar.Value=100d*x.done/x.total;Say($"{x.done/1048576d:F1} / {x.total/1048576d:F1} МБ    •    {x.rate/1048576d:F1} МБ/с");
   });
   var token=job.Token;
   await Task.Run(()=>engine.Install(p,progress,token));
   Read();Bar.Value=100;Say(fix?"Файлы восстановлены.":"Игра готова к запуску.");
  }catch(OperationCanceledException){Say("Загрузка отменена.");}
   catch(Exception x){Say(x.Message);}
  finally{job.Dispose();job=null;Display();}
 }
 void Browse(object s,RoutedEventArgs e){
  using var f=new System.Windows.Forms.FolderBrowserDialog{Description="Выберите папку для установки"};
  if(f.ShowDialog()!=System.Windows.Forms.DialogResult.OK)return;
  root=Path.Combine(f.SelectedPath,"AFKAdventures");Setup();SaveOptions(null,null);Refresh(s,e);
 }
 void Open(object s,RoutedEventArgs e){
  try{Directory.CreateDirectory(root);Process.Start(new ProcessStartInfo(active==null?root:engine.Active()){UseShellExecute=true});}catch(Exception x){Say(x.Message);}
 }
 void Undo(object s,RoutedEventArgs e){
  if(MessageBox.Show("Вернуться к предыдущей версии? Сохранения останутся текущими. Автообновление будет выключено.","Откат",MessageBoxButton.YesNo)!=MessageBoxResult.Yes)return;
  try{engine.Rollback();Auto.IsChecked=false;SaveOptions(null,null);Read();offer=null;Display();Say("Откат выполнен. Для обновления нажмите «Проверить обновления».");}catch(Exception x){Say(x.Message);}
 }
}
class Entry{[STAThread] public static void Main()=>Camp.Main.MainEntry();}
