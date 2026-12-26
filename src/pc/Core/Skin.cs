using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Media;
using System.Runtime.CompilerServices;
using System.Windows.Interop;
namespace Corevia {
 public static class Skin {
    sealed class State {
        public Brush baseFill,baseLine,baseInk,lastFill,lastLine,lastInk;
        public Thickness padding;
        public CornerRadius radius;
        public FontFamily font;
        public int epoch;
        public bool gridSeen;
        public Style header,cell,rows;
    }
    static readonly ConditionalWeakTable<FrameworkElement,State> original=new ConditionalWeakTable<FrameworkElement,State>();
    static int epoch;
    static Look style;
    static SolidColorBrush low,mid,raised,line,bright,ink;
    static Brush band;
    static FontFamily mono=new FontFamily("Consolas");
    static bool registered;
    public static Brush Surface {get{return low??Brush(Rgb(Look.Current.Base));}}
    public static Brush Highlight {get{return bright??Brush(Rgb(Look.Current.Accent));}}
    public static Brush Banner {get{return band??Surface;}}
    public static Brush Tile {get{return mid??Surface;}}
    public static Brush LineColor {get{return line??Highlight;}}
    public static bool Active {get{return registered;}}
    public static void Navigation(Button button,bool selected){
        if(!registered)return;
        button.Background=selected?bright:mid;
        button.Foreground=selected?low:ink;
        button.BorderBrush=selected?bright:line;
    }
    static Brush dim,hover;
    public static Brush Secondary {get{return dim??Tile;}}
    public static Brush Elevated {get{return raised??Tile;}}
    public static Brush Ink {get{return ink??Brush(Colors.White);}}
    static void ThemeResources(Window w){
        var res=w.Resources;
        res["CvBase"]=low;res["CvTile"]=mid;res["CvHigh"]=raised;res["CvEdge"]=line;
        res["CvAccent"]=bright;res["CvInk"]=ink;res["CvMuted"]=dim;res["CvHover"]=hover;
    }
    static void GridStyle(DataGrid grid,State s){
        grid.Background=low;grid.Foreground=ink;grid.BorderBrush=line;
        grid.RowBackground=low;grid.AlternatingRowBackground=mid;
        grid.HorizontalGridLinesBrush=line;grid.VerticalGridLinesBrush=line;
        grid.GridLinesVisibility=DataGridGridLinesVisibility.Horizontal;
        grid.Resources[SystemColors.HighlightBrushKey]=hover;
        grid.Resources[SystemColors.HighlightTextBrushKey]=ink;
        grid.Resources[SystemColors.InactiveSelectionHighlightBrushKey]=raised;
        grid.Resources[SystemColors.InactiveSelectionHighlightTextBrushKey]=ink;
        if(!s.gridSeen){
            s.header=grid.ColumnHeaderStyle??grid.TryFindResource(typeof(DataGridColumnHeader)) as Style;
            s.cell=grid.CellStyle??grid.TryFindResource(typeof(DataGridCell)) as Style;
            s.gridSeen=true;
        }
        var header=new Style(typeof(DataGridColumnHeader),s.header);
        header.Setters.Add(new Setter(Control.BackgroundProperty,raised));
        header.Setters.Add(new Setter(Control.ForegroundProperty,bright));
        header.Setters.Add(new Setter(Control.BorderBrushProperty,line));
        header.Setters.Add(new Setter(Control.BorderThicknessProperty,new Thickness(0,0,1,1)));
        header.Setters.Add(new Setter(Control.FontWeightProperty,FontWeights.SemiBold));
        header.Setters.Add(new Setter(Control.PaddingProperty,new Thickness(9,style.Index==2?5:8,8,style.Index==2?5:8)));
        var over=new Trigger{Property=UIElement.IsMouseOverProperty,Value=true};
        over.Setters.Add(new Setter(Control.BackgroundProperty,hover));
        over.Setters.Add(new Setter(Control.ForegroundProperty,ink));
        header.Triggers.Add(over);
        grid.ColumnHeaderStyle=header;
        var cell=new Style(typeof(DataGridCell),s.cell);
        var selected=new Trigger{Property=DataGridCell.IsSelectedProperty,Value=true};
        selected.Setters.Add(new Setter(Control.BackgroundProperty,hover));
        selected.Setters.Add(new Setter(Control.ForegroundProperty,ink));
        cell.Triggers.Add(selected);
        var focus=new Trigger{Property=UIElement.IsKeyboardFocusWithinProperty,Value=true};
        focus.Setters.Add(new Setter(Control.BorderBrushProperty,bright));
        focus.Setters.Add(new Setter(Control.BorderThicknessProperty,new Thickness(1)));
        cell.Triggers.Add(focus);
        grid.CellStyle=cell;
        if((grid.Tag as string)=="FindingGrid" && grid.RowStyle!=null){
            if(s.rows==null)s.rows=grid.RowStyle;
            var rows=new Style(typeof(DataGridRow),s.rows);
            var info=new DataTrigger{Binding=new System.Windows.Data.Binding("Severitate"),Value="Informare"};
            info.Setters.Add(new Setter(Control.BackgroundProperty,mid));
            info.Setters.Add(new Setter(Control.ForegroundProperty,ink));
            rows.Triggers.Add(info);grid.RowStyle=rows;
        }
    }
    static Color Mix(Color a,Color b,double t){
        return Color.FromRgb((byte)(a.R+(b.R-a.R)*t),(byte)(a.G+(b.G-a.G)*t),(byte)(a.B+(b.B-a.B)*t));
    }
    static Color Rgb(System.Drawing.Color c){return Color.FromRgb(c.R,c.G,c.B);}
    static SolidColorBrush Brush(Color c){var b=new SolidColorBrush(c);b.Freeze();return b;}
    public static bool Edit(Window w){return Look.Edit(new Owner(new WindowInteropHelper(w).Handle));}
    class Owner:System.Windows.Forms.IWin32Window {
        public IntPtr Handle{get;private set;}
        public Owner(IntPtr h){Handle=h;}
    }
    public static bool Narrow(double width,double breakpoint){
        return width<Math.Min(970,breakpoint) || Look.Current.Nav=="Compact" || (Look.Current.Nav=="Auto" && width<breakpoint);
    }
    public static void Apply(Window w){
        style=Look.Current;epoch++;
        Color a=Rgb(style.Accent),b=Rgb(style.Base),p=Rgb(style.Panel);
        var weight=(a.R*299+a.G*587+a.B*114)/1000;
        if(weight<168)a=Mix(a,Colors.White,(168-weight)/(255.0-weight));
        a=Mix(a,Colors.LightGray,(100-style.Strength)/100.0);
        if(w.Opacity>0 && w.IsVisible)w.Opacity=style.Opacity/100.0;
        low=Brush(b);mid=Brush(p);raised=Brush(Rgb(style.High));line=Brush(Rgb(style.Edge));bright=Brush(a);
        ink=Brush(Rgb(style.Text));dim=Brush(Rgb(style.Dim));hover=Brush(Mix(p,a,.23));
        var gradient=new LinearGradientBrush(b,Mix(p,a,.30),12);
        gradient.GradientStops.Add(new GradientStop(p,.35));
        if(style.Index==3)gradient.GradientStops.Add(new GradientStop(Color.FromRgb(80,43,122),.7));
        gradient.Freeze();band=gradient;
        if(!registered){
            EventManager.RegisterClassHandler(typeof(FrameworkElement),FrameworkElement.LoadedEvent,new RoutedEventHandler(Loaded),true);
            registered=true;
        }
        ThemeResources(w);
        Visit(w);
        Scale(w);
        w.SizeChanged-=Resize;w.SizeChanged+=Resize;
    }
    public static void StyleChild(Window w){
        if(!registered)return;
        epoch++;
        ThemeResources(w);
        Visit(w);
        Scale(w);
        w.SizeChanged-=Resize;w.SizeChanged+=Resize;
    }
    static void Resize(object sender,SizeChangedEventArgs e){Scale((Window)sender);}
    static void Scale(Window w){
        var root=w.Content as FrameworkElement;if(root==null)return;
        double x=w.ActualWidth>0?w.ActualWidth:w.Width,y=w.ActualHeight>0?w.ActualHeight:w.Height;
        double z=Math.Min(style.Zoom/100.0,Math.Max(.9,Math.Min(x/720,y/465)));
        if(Double.IsNaN(z))return;
        if(Math.Abs(root.LayoutTransform.Value.M11-z)>.001)root.SetCurrentValue(FrameworkElement.LayoutTransformProperty,new ScaleTransform(z,z));
    }
    static void Visit(DependencyObject d){
        var f=d as FrameworkElement;
        if(f!=null)Paint(f);
        if(d is DataGrid || d is TextBoxBase || d is PasswordBox)return;
        foreach(object child in LogicalTreeHelper.GetChildren(d)){
            if(child is FrameworkElement)Visit((DependencyObject)child);
        }
        var c=d as ButtonBase;
        if(c!=null && VisualTreeHelper.GetChildrenCount(c)>0){
            var border=VisualTreeHelper.GetChild(c,0) as Border;if(border!=null)Paint(border);
        }
    }
    static void Loaded(object sender,RoutedEventArgs args){
        var f=sender as FrameworkElement;
        if(f==null || !Object.ReferenceEquals(sender,args.OriginalSource) || f is Window)return;
        Paint(f);
    }
    static void Tint(FrameworkElement f,DependencyProperty dp,ref Brush basis,ref Brush last,int kind){
        var value=f.GetValue(dp) as Brush;
        if(value==bright || value==low || value==mid || value==raised || value==line || value==ink || value==dim || value==hover)return;
        if(value!=last)basis=value;
        var solid=basis as SolidColorBrush;
        Brush target=basis;
        if(kind==0 && basis is DrawingBrush)target=low;
        else if(kind==0 && (f.Name=="Header" || basis is LinearGradientBrush))target=band;
        else if(solid!=null && solid.Color.A>230){
            Color c=solid.Color;
            int max=Math.Max(c.R,Math.Max(c.G,c.B));
            bool warm=c.R>c.B*1.22 && c.R>c.G*1.05;
            bool accent=c.G>155 && c.G>c.R*1.32 && c.B>125;
            if(!warm){
                if(kind==0){
                    if(max<74)target=max<34?low:mid;
                    else if(c.R<45 && c.B>175 && c.G>=90 && c.G<170)target=bright;
                    else if(max<155)target=raised;
                    else if(accent)target=bright;
                }else if(kind==1){if(max<180 || accent || c.B>c.R*1.3)target=accent?bright:line;}
                else if(accent)target=bright;
                else if(c.B>c.R*1.5 && c.B>90)target=bright;
                else if(max>=184 && c.R>=140)target=c.R<207?dim:ink;
            }
        }
        if(target!=value && target!=null)f.SetCurrentValue(dp,target);
        last=target;
    }
    static void Paint(FrameworkElement f){
        var c=f as Control;var border=f as Border;var panel=f as Panel;var text=f as TextBlock;
        var graph=f as System.Windows.Shapes.Polyline;
        if(graph!=null && graph.Name.EndsWith("Trend")){
            graph.StrokeThickness=style.Index==3?3.5:2;
            graph.Stroke=graph.Name=="CpuTrend"?bright:graph.Name=="RamTrend"?dim:Brush(Color.FromRgb(255,202,118));
            var frame=graph.Parent as Grid;
            if(frame!=null && frame.Parent is Viewbox)((Viewbox)frame.Parent).Height=style.Index==3?32:style.Index==2?20:24;
        }
        if(c==null && border==null && panel==null && text==null)return;
        if(f.TemplatedParent!=null && !(border!=null && f.TemplatedParent is ButtonBase))return;
        if(f is Window){((Window)f).Background=low;((Window)f).Foreground=ink;}
        if(c is ScrollViewer || c is ScrollBar || c is DataGridCell || c is DataGridRow)return;
        State s;
        if(!original.TryGetValue(f,out s)){
            s=new State();original.Add(f,s);
            if(border!=null)s.radius=border.CornerRadius;
            if(c!=null){s.padding=c.Padding;s.font=c.FontFamily;}
            if(text!=null)s.font=text.FontFamily;
        }
        if(s.epoch==epoch)return;
        if(f.Name=="DeskKey" || f.Name=="BtnTheme" || f.Name=="AppearanceButton")
            f.SetCurrentValue(Control.FontSizeProperty,18.0*style.IconScale/100.0);
        s.epoch=epoch;
        if(f is DataGrid){GridStyle((DataGrid)f,s);return;}
        if(border!=null){
            if(f.TemplatedParent==null){
                Tint(f,Border.BackgroundProperty,ref s.baseFill,ref s.lastFill,0);
                Tint(f,Border.BorderBrushProperty,ref s.baseLine,ref s.lastLine,1);
            }
            if(s.radius.TopLeft>0 && s.radius.TopLeft<20 && s.radius.TopLeft==s.radius.BottomRight)
                border.SetCurrentValue(Border.CornerRadiusProperty,new CornerRadius(style.Corners));
        }else if(panel!=null){
            Tint(f,Panel.BackgroundProperty,ref s.baseFill,ref s.lastFill,0);
        }else{
            if(c!=null){
                Tint(f,Control.BackgroundProperty,ref s.baseFill,ref s.lastFill,0);
                Tint(f,Control.BorderBrushProperty,ref s.baseLine,ref s.lastLine,1);
                if(c is Button && Double.IsNaN(c.Height) && s.padding.Top>=4){
                    var p=s.padding;int g=style.Gap;
                    c.SetCurrentValue(Control.PaddingProperty,new Thickness(Math.Max(2,p.Left+g),p.Top+g,Math.Max(2,p.Right+g),Math.Max(1,p.Bottom+g)));
                }
            }
            Tint(f,c==null?TextBlock.ForegroundProperty:Control.ForegroundProperty,ref s.baseInk,ref s.lastInk,2);
            if(s.lastFill==bright && c!=null){s.lastInk=low;c.SetCurrentValue(Control.ForegroundProperty,low);}
            if(s.font!=null && s.font.Source=="Segoe UI" && (c is Button || text!=null && text.FontSize>=16))
                f.SetCurrentValue(c==null?TextBlock.FontFamilyProperty:Control.FontFamilyProperty,style.Face=="Consolas"?mono:s.font);
        }
    }
 }
}
