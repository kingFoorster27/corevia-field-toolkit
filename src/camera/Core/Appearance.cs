using System;
using System.IO;
using System.Drawing;
using System.Windows.Forms;
using System.Drawing.Drawing2D;
namespace Corevia {
 public sealed class Look {
    public static readonly string[] Names={"Dark","Vanguard","Relay","Pulse"};
    public static readonly string[] Accents={"62D8FF","53F0B0","C6F779","D7B5FF"};
    public int Index=0;
    public string Tint="Auto",Density="Normal",Nav="Auto";
    public int Zoom=100;
    public int Radius=-1,IconScale=100,Strength=100,Opacity=100;
    public string FontChoice="Auto";
    public int Corners {get{return Radius<0?new[]{11,5,3,20}[Index]:Radius;}}
    public static void InitializePortable(string appFolder){
        var dir=Directory.GetParent(appFolder.TrimEnd(Path.DirectorySeparatorChar,Path.AltDirectorySeparatorChar));
        if(dir!=null && File.Exists(Path.Combine(dir.FullName,"Corevia.portable")))
            AppDomain.CurrentDomain.SetData("CoreviaPortable",Path.Combine(dir.FullName,"CoreviaPreferences"));
    }
    public bool Motion=true,Remember;
    public static Look Current=new Look();
    public static Color Hex(string v){return Color.FromArgb(255,Color.FromArgb(Convert.ToInt32(v,16)));}
    public Color Base {get{return Hex(new[]{"091525","071614","151817","171328"}[Index]);}}
    public Color Panel {get{return Hex(new[]{"102238","0D211F","1B201D","231D39"}[Index]);}}
    public Color Edge {get{return Hex(new[]{"35536F","305D56","525D42","604D81"}[Index]);}}
    public Color High {get{return Hex(new[]{"18324B","13302C","262D28","33274B"}[Index]);}}
    public Color Dim {get{return Hex(new[]{"AABED2","A1BDB7","B3BEB5","C7BDDB"}[Index]);}}
    public Color Text {get{return Hex(new[]{"F0F7FF","E8FAF6","F2F6EF","F9F6FF"}[Index]);}}
    public string DisplayName {get{return Names[Index];}}
    public Color Accent {get{return Hex(Tint=="Auto"?Accents[Index]:Tint);}}
    public string Face {get{return (FontChoice=="Mono" || (FontChoice=="Auto" && Index==2))?"Consolas":"Segoe UI";}}
    public int Gap {get{return Density=="Compact"?-3:Density=="Roomy"?3:Index==2?-2:Index==3?2:0;}}
    public string Token {get{return String.Join("-",Names[Index],Tint,Zoom.ToString(),Density,Motion?"1":"0",Nav,Radius<0?"Auto":Radius.ToString(),IconScale.ToString(),Strength.ToString(),Opacity.ToString(),FontChoice);}}
    public static Look Parse(string input){
        var s=(input??"").Split('-');
        if(s.Length!=6 && s.Length!=11)return null;
        int i=Array.IndexOf(Names,s[0]);
        if(i<0 || (s[1]!="Auto" && !System.Text.RegularExpressions.Regex.IsMatch(s[1],@"\A[0-9a-fA-F]{6}\z")) ||
            Array.IndexOf(new[]{"85","90","100","110","120","130","140","150"},s[2])<0 ||
            Array.IndexOf(new[]{"Normal","Compact","Roomy"},s[3])<0 ||
            (s[4]!="1" && s[4]!="0") || Array.IndexOf(new[]{"Auto","Compact","Expanded"},s[5])<0)return null;
        var result=new Look{Index=i,Tint=s[1],Zoom=Int32.Parse(s[2]),Density=s[3],Motion=s[4]=="1",Nav=s[5]};
        if(s.Length==11){
            if(Array.IndexOf(new[]{"Auto","0","6","12","18"},s[6])<0 ||
               Array.IndexOf(new[]{"90","100","120"},s[7])<0 ||
               Array.IndexOf(new[]{"60","80","100"},s[8])<0 ||
               Array.IndexOf(new[]{"92","96","100"},s[9])<0 ||
               Array.IndexOf(new[]{"Auto","Segoe","Mono"},s[10])<0)return null;
            result.Radius=s[6]=="Auto"?-1:Int32.Parse(s[6]);result.IconScale=Int32.Parse(s[7]);
            result.Strength=Int32.Parse(s[8]);result.Opacity=Int32.Parse(s[9]);result.FontChoice=s[10];
        }
        return result;
    }
    public static string SettingsDirectory {get{return Folder;}}
    static string Folder {get{
        string folder=AppDomain.CurrentDomain.GetData("CoreviaPortable") as string;
        if(!String.IsNullOrEmpty(folder))return folder;
        return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Corevia","Field-Toolkit");}}
    public static string FileName {get{return Path.Combine(Folder,"appearance-v7.txt");}}
    public static bool Romanian {get{try{return File.ReadAllText(Path.Combine(Folder,"language.txt")).Trim()=="ro";}catch{return false;}}}
    public static Look ReadValid(string file){
        try{
            if(new FileInfo(file).Length>128)return null;
            var fields=File.ReadAllText(file).Trim().Split('|');
            if(fields.Length==2 && (fields[0]=="1" || fields[0]=="0")){
                var p=Parse(fields[1]);
                if(p!=null){p.Remember=fields[0]=="1";return p;}
            }
        }catch(IOException){}catch(UnauthorizedAccessException){}
        return null;
    }
    public static Look Load(string file){
        return ReadValid(file)??ReadValid(file+".bak")??new Look();
    }
    public void Save(string file){
        Directory.CreateDirectory(Path.GetDirectoryName(file));
        string tmp=file+"."+Guid.NewGuid().ToString("N")+".tmp";
        try{
            File.WriteAllText(tmp,(Remember?"1|":"0|")+Token);
            if(File.Exists(file))File.Replace(tmp,file,ReadValid(file)!=null?file+".bak":null);
            else File.Move(tmp,file);
        }finally{if(File.Exists(tmp))File.Delete(tmp);}
    }
    public static bool Start(string token,bool check){
        var provided=Parse(token);
        if(check){Current=provided??new Look();return true;}
        var saved=Load(FileName);
        if(provided!=null){Current=provided;Current.Remember=saved.Remember;return true;}
        if(!saved.Remember){saved.Index=0;saved.Tint="Auto";}
        Current=saved;return saved.Remember || Edit(null);
    }
    public static bool Edit(IWin32Window owner){
        using(var f=new AppearanceEditor(Current,Romanian)){
            if(f.ShowDialog(owner)!=DialogResult.OK)return false;
            Current=f.Value;
            try{Current.Save(FileName);}
            catch(Exception e){MessageBox.Show((Romanian?"Setări aplicate doar acum: ":"Applied for this session only: ")+e.Message);}
            return true;
        }
    }
 }
 public sealed class AppearanceEditor:Form {
    public Look Value;
    readonly bool ro;
    readonly Panel sheet=new Panel();
    readonly Button[] cards=new Button[4];
    readonly Button[] fields=new Button[12];
    Button apply;
    string T(string en,string romanian){return ro?romanian:en;}
    Button Add(int x,int y,int w,int h,string text,Action click){
        var b=new Button{Bounds=new Rectangle(x,y,w,h),Text=text,FlatStyle=FlatStyle.Flat,Cursor=Cursors.Hand,UseMnemonic=false,TextAlign=ContentAlignment.MiddleLeft,Padding=new Padding(8,0,0,0)};
        b.FlatAppearance.BorderSize=1;
        b.Click+=delegate{click();RefreshLook();};
        sheet.Controls.Add(b);return b;
    }
    static string Next(string now,params string[] all){return all[(Array.IndexOf(all,now)+1)%all.Length];}
    public AppearanceEditor(Look current,bool romanian){
        ro=romanian;Value=Look.Parse(current.Token);Value.Remember=current.Remember;
        Text="Corevia    /    "+T("Appearance","Aspect");
        Font=new Font("Segoe UI",13,GraphicsUnit.Pixel);
        StartPosition=FormStartPosition.CenterScreen;AutoScroll=true;
        FormBorderStyle=FormBorderStyle.FixedDialog;MaximizeBox=MinimizeBox=false;
        ShowIcon=false;KeyPreview=true;
        sheet.Size=new Size(678,542);
        Controls.Add(sheet);
        sheet.Controls.Add(new Label{Bounds=new Rectangle(20,12,630,36),Text="COREVIA    /    "+T("Choose your workspace","Alege interfața"),Font=new Font("Segoe UI Semibold",21,GraphicsUnit.Pixel)});
        for(int i=0;i<4;i++){
            int k=i;
            var b=cards[k]=Add(20+323*(k%2),55+84*(k/2),314,76,"",delegate{if(Value.Index!=k)Value.Tint="Auto";Value.Index=k;});
            b.AccessibleName=Look.Names[k];
            b.Paint+=delegate(object sender,PaintEventArgs e){DrawCard(e.Graphics,b,k);};
        }
        fields[0]=Add(20,232,210,39,"",delegate{
            using(var dlg=new ColorDialog{FullOpen=true,Color=Value.Accent}){
                if(dlg.ShowDialog(this)==DialogResult.OK)Value.Tint=(dlg.Color.ToArgb()&0xffffff).ToString("X6");
            }
        });
        fields[1]=Add(237,232,205,39,T("Use theme accent","Culoarea temei"),delegate{Value.Tint="Auto";});
        fields[2]=Add(449,232,208,39,"",delegate{Value.Zoom=Value.Zoom==150?85:Value.Zoom==85?90:Value.Zoom+10;});
        fields[3]=Add(20,279,210,39,"",delegate{Value.Density=Next(Value.Density,"Normal","Compact","Roomy");});
        fields[4]=Add(237,279,205,39,"",delegate{Value.Nav=Next(Value.Nav,"Auto","Compact","Expanded");});
        fields[5]=Add(449,279,208,39,"",delegate{Value.Motion=!Value.Motion;});
        fields[7]=Add(20,326,128,39,"",delegate{Value.Radius=Value.Radius<0?0:Value.Radius==18?-1:Value.Radius+6;});
        fields[8]=Add(155,326,118,39,"",delegate{Value.IconScale=Value.IconScale==100?120:Value.IconScale==120?90:100;});
        fields[9]=Add(280,326,117,39,"",delegate{Value.Strength=Value.Strength==100?60:Value.Strength+20;});
        fields[10]=Add(404,326,118,39,"",delegate{Value.Opacity=Value.Opacity==100?92:Value.Opacity+4;});
        fields[11]=Add(529,326,128,39,"",delegate{Value.FontChoice=Next(Value.FontChoice,"Auto","Segoe","Mono");});
        fields[6]=Add(20,381,637,42,"",delegate{Value.Remember=!Value.Remember;});
        sheet.Controls.Add(new Label{Bounds=new Rectangle(23,430,634,34),Text=T("Shared across the suite. Change anytime in Appearance (Ctrl + Shift + T).","Comun pentru toată suita. Schimbă oricând din Aspect (Ctrl + Shift + T).")});
        Add(20,477,140,41,T("Reset","Resetare"),delegate{Value=new Look();});
        CancelButton=Add(340,477,140,41,T("Cancel","Anulare"),delegate{DialogResult=DialogResult.Cancel;});
        apply=Add(490,477,167,41,T("Apply   →","Aplică   →"),delegate{DialogResult=DialogResult.OK;});
        AcceptButton=apply;
        using(var g=CreateGraphics()){
            float scale=Math.Max(1f,Math.Min(2f,g.DpiX/96f));
            if(scale>1){sheet.Scale(new SizeF(scale,scale));Font=new Font("Segoe UI",13*scale,GraphicsUnit.Pixel);}
        }
        var a=Screen.FromPoint(Cursor.Position).WorkingArea;
        ClientSize=new Size(Math.Min(sheet.Width,a.Width-48),Math.Min(sheet.Height,a.Height-86));
        RefreshLook();
    }
    void RefreshLook(){
        ForeColor=Color.White;BackColor=Value.Base;
        foreach(Control c in sheet.Controls){
            Button b=c as Button;if(b==null)continue;
            b.BackColor=Value.Panel;b.ForeColor=Color.White;
            b.FlatAppearance.BorderColor=ControlPaint.Light(Value.Panel,.16f);
            b.FlatAppearance.MouseOverBackColor=ControlPaint.Light(Value.Panel,.08f);
        }
        for(int i=0;i<4;i++){cards[i].FlatAppearance.BorderColor=i==Value.Index?Value.Accent:Value.Edge;cards[i].Invalidate();}
        fields[0].Text=T("Accent    #","Accent    #")+(Value.Accent.ToArgb()&0xffffff).ToString("X6");
        fields[0].BackColor=Value.Accent;fields[0].ForeColor=Contrast(Value.Accent);
        fields[2].Text="Text    /    "+Value.Zoom+"%";
        fields[3].Text=T("Spacing    /    ","Spațiere    /    ")+(Value.Density=="Roomy"?T("Roomy","Aerisită"):Value.Density);
        fields[4].Text=T("Menu    /    ","Meniu    /    ")+(Value.Nav=="Expanded"?T("Expanded","Extins"):Value.Nav);
        fields[5].Text=T("Motion    /    ","Animații    /    ")+(Value.Motion?T("On","Da"):T("Off","Nu"));
        fields[7].Text=T("Corners ","Colțuri ")+(Value.Radius<0?"Auto":Value.Radius.ToString());
        fields[8].Text=T("Icons ","Iconuri ")+Value.IconScale+"%";
        fields[9].Text=T("Tint ","Ton ")+Value.Strength+"%";
        fields[10].Text=T("Opacity ","Opac. ")+Value.Opacity+"%";
        fields[11].Text="Font "+Value.FontChoice;
        fields[6].Text=(Value.Remember?"☑   ":"☐   ")+T("Use as default and skip this screen at startup","Folosește implicit și nu mai întreba la pornire");
        apply.BackColor=Value.Accent;apply.ForeColor=Contrast(Value.Accent);
    }
    static Color Contrast(Color c){return c.R*299+c.G*587+c.B*114>145000?Color.Black:Color.White;}
    void DrawCard(Graphics g,Button b,int k){
        var sample=new Look{Index=k};var a=sample.Accent;
        g.ScaleTransform(b.Width/314f,b.Height/76f);g.SmoothingMode=SmoothingMode.AntiAlias;
        using(var fill=new LinearGradientBrush(new Rectangle(9,8,74,60),sample.Base,sample.Panel,30f))
        using(var pen=new Pen(a,2))
        using(var title=new Font(sample.Face,16,FontStyle.Bold,GraphicsUnit.Pixel))
        using(var sub=new Font(sample.Face,12,GraphicsUnit.Pixel)){
            g.FillRectangle(fill,9,8,74,60);
            if(k==0){for(int i=0;i<4;i++)g.DrawRectangle(pen,25+(i%2)*23,20+i/2*20,17,14);}
            if(k==1){g.DrawEllipse(pen,24,16,44,44);g.DrawEllipse(pen,35,27,22,22);g.DrawLine(pen,46,38,64,22);}
            if(k==2){for(int i=0;i<6;i++)g.DrawLine(pen,22+i*9,55,22+i*9,19+(i*17)%30);}
            if(k==3)g.DrawCurve(pen,new[]{new Point(14,39),new Point(29,39),new Point(39,18),new Point(50,56),new Point(61,39),new Point(78,39)});
            g.DrawString(b.AccessibleName,title,Brushes.White,94,15);
            g.DrawString(new[]{T("Default","Implicită"),T("Tactical","Tactic"),T("Compact console","Consolă compactă"),T("Soft edges","Forme rotunjite")}[k],sub,Brushes.LightGray,95,41);
            if(k==Value.Index)g.DrawLines(pen,new[]{new Point(278,37),new Point(284,43),new Point(296,29)});
        }
    }
    public void Check(){
        for(int i=0;i<4;i++){cards[i].PerformClick();if(Value.Index!=i)throw new Exception("Card");}
        foreach(int i in new[]{2,3,4,5,6})fields[i].PerformClick();
        if(!Value.Token.StartsWith("Pulse-Auto-110-Compact-0-Compact-") || !Value.Remember)throw new Exception("Settings");
    }
 }
}
