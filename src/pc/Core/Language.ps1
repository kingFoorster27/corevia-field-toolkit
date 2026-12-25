# Localize WPF text presenters without changing command IDs, source data or input values.
if (-not ('Corevia.FieldLanguage' -as [type])) {
    $refs = @('WindowsBase','PresentationCore','PresentationFramework','System.Xaml')
    if ($PSVersionTable.PSEdition -eq 'Core') {
        $refs = @([AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { !$_.IsDynamic -and $_.Location -and $_.GetName().Name -in $refs } | ForEach-Object Location)
        $refs += 'System.Runtime','System.Collections','System.ObjectModel','System.ComponentModel','System.Threading','System.Runtime.Extensions'
    } else { $refs += 'System','System.Core' }
    Add-Type -ErrorAction Stop -ReferencedAssemblies $refs -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.CompilerServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;

namespace Corevia {
 public static class FieldLanguage {
    sealed class State { public State(){} public string Source, Shown; }
    static ConditionalWeakTable<DependencyObject,State> cache = new ConditionalWeakTable<DependencyObject,State>();
    static Dictionary<string,string> words = new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
    static List<KeyValuePair<string,string>> phrases = new List<KeyValuePair<string,string>>();
    static Window root;
    static ConditionalWeakTable<DependencyObject,State> tips=new ConditionalWeakTable<DependencyObject,State>();
    static bool english;
    public static bool English {get{return english;}}
    static DispatcherTimer timer;
    static bool dirty;
    public static void Start(Window owner, string catalog, bool en) {
        english = en;
        foreach (string line in catalog.Split('\n')) {
            int p=line.IndexOf('|');
            if (p<=0) continue;
            string key=line.Substring(0,p), val=line.Substring(p+1).TrimEnd('\r');
            if(key.StartsWith("~")) phrases.Add(new KeyValuePair<string,string>(key.Substring(1),val));
            else if(key.Contains("{}")) AddTemplate(key,val);
            else words[key]=val;
        }
        root=owner;
        timer=new DispatcherTimer(DispatcherPriority.Background,owner.Dispatcher);
        timer.Interval=TimeSpan.FromMilliseconds(220);
        timer.Tick+=delegate { if(dirty) Refresh(); };
        owner.LayoutUpdated+=delegate { dirty=true; };
        owner.Closed+=delegate { timer.Stop(); root=null; };
        timer.Start();
    }
    // Templates contain literal sections separated by {}. Insert captured values
    // unchanged and in order; no format expressions or user text are evaluated.
    sealed class Template {
        public string[] Keys, Values;
        public string Anchor;
        public string Match(string input) {
            if(!input.StartsWith(Keys[0],StringComparison.Ordinal) ||
               !input.EndsWith(Keys[Keys.Length-1],StringComparison.Ordinal)) return null;
            int pos=Keys[0].Length;
            string result=Values[0];
            for(int i=1;i<Keys.Length;i++){
                int next=i==Keys.Length-1 ? input.Length-Keys[i].Length :
                    input.IndexOf(Keys[i],pos,StringComparison.Ordinal);
                if(next<pos) return null;
                result+=input.Substring(pos,next-pos)+Values[i];
                pos=next+Keys[i].Length;
            }
            return result;
        }
    }
    static Dictionary<char,List<Template>> templates=new Dictionary<char,List<Template>>();
    static void AddTemplate(string key,string val) {
        var separator=new string[]{"{}"};
        var t=new Template{Keys=key.Split(separator,StringSplitOptions.None),Values=val.Split(separator,StringSplitOptions.None),Anchor=""};
        if(t.Keys.Length!=t.Values.Length)return;
        foreach(string s in t.Keys) if(s.Length>t.Anchor.Length)t.Anchor=s;
        if(t.Anchor.Length<4)return;
        char first=t.Keys[0].Length>0?key[0]:'\0';
        List<Template> list;
        if(!templates.TryGetValue(first,out list)) templates[first]=list=new List<Template>();
        list.Insert(0,t);
    }
    static string Lookup(string key,char first) {
        List<Template> list;
        if(templates.TryGetValue(first,out list))foreach(var t in list){
            if(key.IndexOf(t.Anchor,StringComparison.Ordinal)<0)continue;
            string result=t.Match(key);
            if(result!=null)return result;
        }
        return null;
    }
    static string Line(string input) {
        string key=input.Trim(),result;
        if(key.Length<2 || key.Length>4096)return input;
        if(!words.TryGetValue(key,out result)) {
            result=Lookup(key,key[0])??Lookup(key,'\0');
            if(result==null) {
                result=key;
                foreach(var pair in phrases) result=result.Replace(pair.Key,pair.Value);
            }
        }
        return key==result?input:input.Replace(key,result);
    }
    public static string Translate(string value) {
        if(!english || String.IsNullOrWhiteSpace(value))return value;
        if(value.IndexOf('\n')<0)return Line(value);
        var lines=value.Split('\n');
        for(int i=0;i<lines.Length;i++)lines[i]=Line(lines[i]);
        return String.Join("\n",lines);
    }
    public static MessageBoxResult Show(string message){return MessageBox.Show(Translate(message));}
    public static MessageBoxResult Show(string message,string title,MessageBoxButton buttons=MessageBoxButton.OK,MessageBoxImage icon=MessageBoxImage.None,MessageBoxResult selected=MessageBoxResult.None){
        return MessageBox.Show(Translate(message),Translate(title),buttons,icon,selected);
    }
    public static MessageBoxResult Show(Window owner,string message,string title,MessageBoxButton buttons=MessageBoxButton.OK,MessageBoxImage icon=MessageBoxImage.None,MessageBoxResult selected=MessageBoxResult.None){
        return MessageBox.Show(owner,Translate(message),Translate(title),buttons,icon,selected);
    }
    public static string Html(string html) {
        if(!english)return html;
        var output=new System.Text.StringBuilder();
        bool skip=false;
        for(int i=0;i<html.Length;){
            int end=html.IndexOf('<',i);
            if(end<0){output.Append(html.Substring(i));break;}
            string text=html.Substring(i,end-i);
            string label=skip?text:Translate(text);
            output.Append(label==text?text:label.Replace("&","&amp;").Replace("<","&lt;").Replace(">","&gt;"));
            int close=html.IndexOf('>',end);
            if(close<0){output.Append(html.Substring(end));break;}
            string tag=html.Substring(end,close-end+1);
            if(tag.StartsWith("<script")||tag.StartsWith("<style"))skip=true;
            if(tag=="</style>"||tag=="</script>")skip=false;
            output.Append(tag.Replace("lang=\"ro\"","lang=\"en\"").Replace("lang='ro'","lang='en'"));
            i=close+1;
        }
        return output.ToString();
    }
    static void Localize(DependencyObject target,DependencyProperty prop,string text,bool reset) {
        State v=cache.GetOrCreateValue(target);
        if(text==v.Shown) {
            if(!reset) return;
            text=v.Source;
        }
        v.Source=text;
        v.Shown=Translate(text);
        if((string)target.GetValue(prop)!=v.Shown) target.SetCurrentValue(prop,v.Shown);
    }
    static void Walk(DependencyObject o,bool reset) {
        var el=o as FrameworkElement;
        if(el!=null && el.ToolTip is string) {
            var tip=tips.GetOrCreateValue(el);
            string value=(string)el.ToolTip;
            if(value!=tip.Shown)tip.Source=value;
            if(reset || value!=tip.Shown){
                tip.Shown=Translate(tip.Source);
                if(value!=tip.Shown)el.SetCurrentValue(FrameworkElement.ToolTipProperty,tip.Shown);
            }
        }
        var wnd=o as Window;
        if(wnd!=null)Localize(wnd,Window.TitleProperty,wnd.Title,reset);
        var combo=o as ComboBox;
        if(combo!=null && combo.IsDropDownOpen){
            for(int j=0;j<combo.Items.Count;j++){
                var item=combo.ItemContainerGenerator.ContainerFromIndex(j);
                if(item!=null)Walk(item,reset);
            }
        }
        TextBlock t=o as TextBlock;
        if(t!=null) {
            if(t.Inlines.Count>1) {
                State block=cache.GetOrCreateValue(t);
                if(!reset && block.Shown==t.Text) return;
                var runs=new List<System.Windows.Documents.Inline>(t.Inlines);
                foreach(var inline in runs) {
                    var r=inline as System.Windows.Documents.Run;
                    if(r!=null) Localize(r,System.Windows.Documents.Run.TextProperty,r.Text,reset);
                }
                block.Shown=t.Text;
            } else Localize(t,TextBlock.TextProperty,t.Text,reset);
            return;
        }
        if(o is System.Windows.Controls.Primitives.Popup) return;
        if(o is TextBox || o is PasswordBox || o is RichTextBox) return;
        for(int i=VisualTreeHelper.GetChildrenCount(o)-1;i>=0;i--) Walk(VisualTreeHelper.GetChild(o,i),reset);
    }
    static void Display(bool reset) {
        dirty=false;
        if(root!=null && root.IsLoaded) {
            if(reset || root.WindowState!=WindowState.Minimized) Walk(root,reset);
            foreach(Window w in root.OwnedWindows) Walk(w,reset);
        }
    }
    public static void Refresh() { Display(false); }
    public static void Switch(bool en) { english=en; Display(true); }
 }
}
'@
}
function Initialize-FieldLanguage($Owner,[switch]$Preview) {
    $pref=Join-Path ([Corevia.Look]::SettingsDirectory) 'language.txt'
    $english=$true
    if($Preview){$english=$env:COREVIA_TEST_LANG -ne 'ro'}
    elseif([IO.File]::Exists($pref)){try{$english=[IO.File]::ReadAllText($pref).Trim() -ne 'ro'}catch{}}
    $catalog=@'
Caută în catalog|Search catalog
Alege ediția din ISO|Select an edition from an ISO
Montează în Explorer un ISO oficial și verificat. Selectează o ediție pentru instalarea interactivă. Nu este necesară activarea curentă.|Mount a verified official ISO in Explorer. Select an edition for interactive setup. The current system does not need to be activated.
Citește imaginile|Read images
Deschide Windows Setup|Open Windows Setup
Windows Setup verifică compatibilitatea și poate cere o cheie.|Windows Setup checks compatibility and may ask for a product key.
Se verifică imaginea…|Checking the image…
Nu s-a găsit nicio imagine compatibilă. Verifică ISO-ul și semnătura Windows Setup.|No suitable image found. Check the ISO and the Windows Setup signature.
Continuă în Windows Setup.|Continue in Windows Setup.
Alege ediția. Nu se pornește nimic automat.|Select an edition. Nothing starts automatically.
Licențiere|Licensing
Autori și licențe|Credits & licenses
Administrare Windows|Windows management
Deschide WinUtil|Open WinUtil
WinUtil rulează separat, ca administrator. Verifică selecția înainte de instalare.|WinUtil runs in its own admin workspace. Review your selection before installing.
Caută după nume sau descriere|Search by name or description
Doar selecția|Selected only
Golește selecția|Clear selection
Bifează opțiunile, apoi deschide WinUtil pentru a le revizui.|Make your selection, then open WinUtil to review it.
Nu există rezultate.|No matches.
Caută în catalog sau selectează aplicații pentru instalare.|Search the catalog and select apps for installation.
Personalizează Windows și aplică profiluri.|Customize Windows and apply presets.
Verifică opțiunile înainte de aplicare. Comutatoarele pot avea efect imediat. Creează un punct de restaurare.|Review the settings first. Some switches take effect immediately. Create a restore point before making changes.
Funcții opționale și instrumente de reparare.|Optional features and repair tools.
Gestionează componentele Windows, repară fișierele de sistem sau deschide panourile clasice.|Manage Windows components, repair system files or open classic Control Panel tools.
Alege politica de actualizare.|Choose an update policy.
Verifică regulile organizației. Dezactivarea actualizărilor poate opri remedierile de securitate.|Check your organization's policy. Disabling updates can prevent security fixes from reaching this PC.
Pregătește o imagine Windows 11.|Prepare a Windows 11 image.
Folosește o imagine oficială Microsoft. Scrierea pe USB poate șterge toate datele de pe unitatea aleasă.|Use an official Microsoft image. Writing to USB may erase everything on the selected drive.
Aplicații integrate în Windows.|Built-in Windows apps.
Verifică lista de pachete înainte de eliminare. Unele aplicații depind de componente comune.|Check the package list before removal. Some apps depend on shared components.
Mod offline. Dezactivează modul offline pentru instalări.|Offline mode is on. Turn it off to install apps.
Pornirea este blocată în modul sigur sau în timpul unei operații.|Unavailable in safe mode or while another operation is running.
Fișiere WinUtil lipsă sau modificate. Extrage din nou pachetul complet.|WinUtil files are missing or have changed. Extract a fresh copy of the complete package.
WinUtil este deschis. Închide-l pentru a reveni.|WinUtil is open. Close it to return.
WinUtil a fost închis.|WinUtil closed.
WinUtil s-a oprit. Verifică politica PowerShell și jurnalul WinUtil.|WinUtil stopped. Check PowerShell policy and the WinUtil log.
Licențe și ediții|Licenses and editions
Verificarea este locală. Cheile și adresele de e-mail nu se afișează și nu se salvează.|The check runs locally. Corevia does not display or save keys or email addresses.
Verifică licențele|Check licenses
Activare Windows|Windows activation
Activare Office|Office activation
Erori de activare|Activation errors
Verificarea nu modifică starea activării.|This check does not change activation.
Schimbă ediția|Change edition
De exemplu, Home → Pro. Windows poate solicita o cheie pentru ediția țintă înainte de upgrade. Introdu cheia numai în setările Microsoft.|For example, Home → Pro. Windows may require a key for the new edition before upgrading. Enter your key only in Microsoft Settings.
Verifică licențele în FULL pentru a vedea edițiile raportate de Windows.|Run the check in FULL to see the target editions reported by Windows.
Schimbă cheia de produs|Change product key
Ediții compatibile|Supported editions
Instalează acum, activează ulterior|Install now, activate later
Pentru o altă versiune, verifică Windows Update sau pregătește un ISO. În Windows Setup, dacă apare opțiunea, alege „Nu am o cheie de produs”, apoi ediția dorită. Activează ulterior din Setări.|For a different version, check Windows Update or prepare an ISO. If Windows Setup offers “I don’t have a product key”, select it and choose your edition. Activate later in Settings.
Unele imagini sau chei din firmware selectează automat ediția. O instalare curată poate șterge datele și aplicațiile. Fă o copie de siguranță înainte.|Some images or firmware keys determine the edition automatically. A clean install can erase files and apps. Back up your data first.
ISO Microsoft|Microsoft ISO
Windows nu raportează nicio ediție țintă.|Windows did not report any target editions.
Lista edițiilor nu este disponibilă. Consultă documentația Microsoft.|Edition list unavailable. Check Microsoft's documentation.
Verificare finalizată. Starea necunoscută nu înseamnă că produsul nu este activat.|Check complete. Unknown status does not mean the product is unlicensed.
Se verifică licențele…|Checking licenses…
Verificarea nu este disponibilă.|License check unavailable.
Toate categoriile|All categories
Pe categorii|By category
Resetează filtrele|Reset filters
Nu există rezultate. Schimbă filtrele sau resetează căutarea.|No matches. Change your filters or reset the search.
Verificări limitate: BitLocker și SMBv1|Limited checks: BitLocker and SMBv1
Starea acestor componente nu a fost verificată.|These components were not checked.
Rulează PC Toolkit FULL ca administrator pentru aceste verificări.|Run PC Toolkit FULL as administrator to check these components.
Personalizează|Customize
~Personalizează|Customize
~EXEMPLU OFFLINE|OFFLINE DEMO
DEMONSTRAȚIE|DEMO
Exemplu offline|Offline demo
Audit rapid|Quick audit
Detectare rapidă|Quick discovery
~Neinițializat|Not checked
~Integritate:|Integrity:
~Diferențe detectate|Changes detected
~Exemplu offline|Offline demo
~Rezumat|Overview
REZUMAT|Overview
STAȚIE|WORKSTATION
Intervenție|Service
Triere rapidă|Quick triage
Diagnostic zilnic|Daily checks
Mentenanță ghidată|Guided maintenance
ANALIZĂ|ANALYSIS
Constatări|Findings
Diagnostice|Diagnostics
Diagnostic avansat|Advanced diagnostics
~RAPORT|REPORT
~UTILITARE|UTILITIES
~COMENZI RAPIDE|QUICK COMMANDS
~Comenzi|Commands
Sănătate PC|PC health
Intervenție rapidă|Quick service
~Audit rapid|Quick audit
Alte audituri|More audits
Profil PC:|PC profile:
Automat|Automatic
Alege auditul sau intră fără scanare.|Choose an audit or continue without scanning.
Fără audit|No audit
SCOR GENERAL|OVERALL SCORE
CRITICE|CRITICAL
AVERTIZĂRI|WARNINGS
ACTUALIZĂRI|UPDATES
DISC LIBER|FREE SPACE
RAM ACUM|RAM IN USE
PROFIL|PROFILE
DISC|DISK
PRIMII PAȘI|GETTING STARTED
Începe cu un audit rapid pentru a vedea ce necesită atenție.|Run a quick audit to see what needs attention.
Pentru o comandă anume, apasă Ctrl + K și scrie numele ei.|Press Ctrl + K to find a command by name.
DESCHIDE|Open
SYSTEM // AȘTEAPTĂ SELECTAREA AUDITULUI|SYSTEM // READY FOR AUDIT
INTERFAȚA ESTE DISPONIBILĂ // NICIUN AUDIT NU PORNEȘTE FĂRĂ ALEGERE|READY // SELECT AN AUDIT TO START
~OPREȘTE|STOP
~Oprește|Stop
Dispozitive|Devices
~Detectare rapidă|Quick discovery
~Scanează /24|Scan /24
Caută IP, MAC, model sau producător|Search by IP, MAC, model or manufacturer
~Deschide IP|Open IP
Adresă IP|IP address
Producător|Manufacturer
Stare|Status
Adaptor|Adapter
Adresă implicită|Default address
Detectat|Detected
~Instrumente|Tools
~Ctrl + clic pentru selecție multiplă|Ctrl + click to select multiple devices
Asistent instalare|Setup wizard
Live și arhivă|Live & playback
Autonomie UPS|UPS runtime
Dimensionare NVR   /   stocare, trafic și PoE|NVR sizing   /   storage, bandwidth and PoE
Proiect|Project
Inventar|Inventory
Profiluri|Profiles
Captură|Snapshot
Canale NVR|NVR channels
Capabilități|Capabilities
Comparație|Compare
Validare|Validate
Raport|Report
Demonstrație  /  inventar simulat|Demo  /  simulated inventory
CONFIGURARE|SETUP
~  ·  Detectat|  ·  Detected
~Deschide interfața web|Open web console
~Producător:|Manufacturer:
~Adresă IP:|IP address:
~Adresă MAC:|MAC address:
~Servicii detectate:|Detected services:
~Model / serie / firmware: introdu parola și apasă «Citește datele».|Model, serial and firmware: sign in and select Read device info.
Utilizator|Username
Parolă|Password
~Citește datele|Read device info
Capabilități: autentifică-te și folosește «Capabilități» pentru testarea ONVIF.|Sign in and select Capabilities to check ONVIF support.
Rețea|Network
Adresă IP nouă|New IP address
Mască|Subnet mask
~Aplică setările de rețea|Apply network settings
Fără internet|Offline
~Meniu|Menu
Stație locală|Local computer
Audit și teste|Audit & tests
Rezultate|Results
Ghid Rețea|Network guide
SIMULARE|DEMO
~Acces doar pentru citire|Read-only access
~REST prin HTTPS, cu certificat de încredere. Se contactează numai adresa introdusă.|REST over HTTPS with a trusted certificate. Only the specified host is contacted.
IP sau DNS|IP or DNS
Conectare|Connect
Deconectare|Disconnect
Preia gateway-ul local|Use local gateway
Actualizează|Refresh
Reîmprospătare|Refresh interval
~ secunde| seconds
Evoluție 8 h|8 h history
Sunet|Sound
Alte mărci  /  SNMP|Other vendors  /  SNMP
~Date simulate. Nicio conexiune.|Simulated data. Not connected.
~MikroTik virtual|Virtual MikroTik
~Stocare:|Storage:
RAM FOLOSITĂ / TOTAL|RAM USED / TOTAL
TIMP DE FUNCȚIONARE|UPTIME
INTERFEȚE ACTIVE|ACTIVE INTERFACES
~porturi alimentate:|powered ports:
~consum raportat:|reported power:
~porturi măsurate:|measured ports:
Fără schimbări detectate între citiri.|No changes since the last reading.
Porturi și interfețe|Ports and interfaces
Adaugă în raport|Add to report
O interfață are erori cumulative. Verifică evoluția contoarelor.|One interface has recorded errors. Check whether the counters are increasing.
~Date simulate, fără conexiune la router.|Simulated data. No router connected.
Introdu datele unui cont cu acces de citire. Parola nu se salvează pe disc.|Use a read-only account. The password is not saved to disk.
Caută o comandă…|Find a command…
Toate|All
Analiză pornire|Startup analysis
Laptop · autonomie|Laptop battery
Windows Update · stare|Windows Update status
Copie înainte de reinstalare|Preinstall backup
De ce merge greu?|Why is it slow?
Temperaturi live|Live temperatures
RAM · SSD · inventar GPU|RAM, SSD & GPU inventory
MONITORIZARE|MONITORING
Înregistrează local CPU, RAM, disc și numele proceselor la circa 10 s. FULL: și senzorii disponibili. Oprește pentru a păstra seria parțială.|Records CPU, memory, disk and process names locally every 10 seconds. FULL also logs available sensors. Stop to keep a partial recording.
Verifică și confirmă|Review and confirm
~Exemplu demonstrativ|Sample recording
~ citiri| readings
~  maxim|  peak
Rezultatele rămân în această fereastră. Selectează un rând înainte unei acțiuni care îl folosește.|Results stay in this window. Select a row before using an action that requires one.
~Minute:|Minutes:
~Rezultatele rămân în această fereastră.|Results stay in this window.
~Selectează un rând înaintea unei acțiuni care îl folosește.|Select a row before using an action that requires one.
1 · Activare web|1 · Web activation
1 oră|1 hour
1. Stare SSD și HDD|1. SSD and HDD health
2 · Profil și NTP|2 · Profile and NTP
2. Test rapid RAM|2. Quick RAM test
4 · Verifică IP|4 · Verify IP
8 ore|8 hours
Adaugă temporar|Add temporarily
Analizează și dumpurile|Include crash dumps
Anulează|Cancel
Aplică planul|Apply plan
Aplică profilul Corevia|Apply Corevia profile
Audit final|Final audit
Audit inițial|Initial audit
Avertizare|Warning
Backup verificat manual|Backup verified manually
Baterie|Battery
BSOD · 60 zile|BSOD · 60 days
Calculează autonomia|Estimate runtime
Calculează|Calculate
Cameră Windows|Windows Camera
Centru CCTV · Ctrl+K|CCTV desk · Ctrl+K
Citește adaptoarele|Read adapters
Compară cu prima citire|Compare with baseline
Copiază diferențele|Copy changes
Copiază estimarea|Copy estimate
Copiază rezultatul|Copy result
Copiază seria|Copy serial number
Critic|Critical
Deschide în aplicație|Open in app
Deschide jurnalul tehnic|Open technical log
Deschide proiect|Open project
Deschide rapoartele|Open reports
Diagnostic Windows…|Windows diagnostics…
Dimensionare NVR|NVR sizing
Doar disponibile|Available only
Drivere și BIOS|Drivers and BIOS
Este deja configurat|Already configured
Exportă HTML|Export HTML
Exportă inventarul CSV|Export inventory CSV
Exportă PDF final|Export final PDF
Exportă sesiunea HTML|Export HTML session
Extinde|Expand
Fereastră de mentenanță aprobată|Maintenance window approved
Fixează referința|Set baseline
Folder rapoarte|Reports folder
Garanție|Warranty
Generează plan|Create plan
Grilă|Grid
Implicit|Default
Importă CSV|Import CSV
Închide sesiunea|End session
Închide|Close
Informare|Information
Inițializare cameră nouă|Initialize new camera
Intervenție nouă|New service session
IP în lot|Batch IP
Istoric și alerte|History & alerts
Microfon și ieșiri|Microphone and outputs
Monitor • culori|Monitor • colors
Monitorizează °C|Monitor °C
Pagina oficială|Official website
Pornește HWiNFO|Start HWiNFO
Pornește local|Start locally
Pornește|Start
Predare cu semnături|Signed handover
Previzualizează copia anonimizată|Preview redacted copy
Reconectare|Reconnect
Reîmprospătează|Refresh
Renunță|Cancel
Resetează|Reset
Restabilește|Restore
Reverifică VSS acum|Check VSS again
Reverifică|Recheck
Rulează diagnosticul Server|Run server diagnostics
Rulează|Run
Salvează proiectul|Save project
Salvează|Save
Simulează modificări|Simulate changes
SMART detaliat · FULL|SMART details · FULL
Șterge referința|Clear baseline
Utilitar local|Local utility
Verifică arhiva|Check archive
Verifică simptomul|Check symptom
Verifică stația|Check workstation
Verifică|Check
Vezi dovezile|View evidence
Acțiuni|Actions
Acum|Now
Categorie|Category
Constatare|Finding
Detalii|Details
Disc liber %|Free disk %
Disponibilitate|Availability
Ediție|Edition
Element|Item
Evoluție|Trend
Înainte|Before
Inițial|Initial
Instrument|Tool
Istoric și schimbări|History & changes
Portabil|Portable
Rapoarte|Reports
Recomandare|Recommendation
Severitate|Severity
Spațiu|Space
Ultimul audit|Last audit
Ghid PC|PC guide
Integritate|Integrity
Utilitare|Utilities
Setări|Settings
Alege backup|Select backup
Aplică pe destinație|Apply to target
Aplicații la pornire|Startup apps
Arhivă pe canal|Channel recordings
Autonomie HDD|Disk retention
Backup driver|Back up driver
Buget PoE și stocare|PoE and storage budget
Calitate conexiune|Connection quality
Compară configurația|Compare settings
Compară video|Compare video
Diagnostic după simptom|Check a symptom
Diagnostic ghidat|Guided diagnostics
Drivere|Drivers
Flux ONVIF|ONVIF stream
Găsește dispozitiv|Find device
GPU · randare 15 s|GPU · 15 s render
Hartă grafică|Visual map
Hartă VLAN|VLAN map
Imagine · codare|Image encoding
Imagine ONVIF|ONVIF image
Încadrare · JPEG|Framing · JPEG
Inițializare ghidată|Guided setup
Instalare|Installation
Inventar startup|Startup inventory
Manager dispozitive|Device Manager
Modifică parametrul|Change setting
Monitor multiplu|Multiple monitors
NVR · HDD și canale|NVR · HDD and channels
Optimizare bitrate|Bitrate tuning
Opțiuni Windows|Windows options
Periferice|Peripherals
Plan IP · /24|IP plan · /24
Pregătește clonare|Prepare cloning
Profiluri video|Video profiles
Recuperare|Recovery
Reparare Windows|Repair Windows
Restaurează driver|Restore driver
Restaurează parametru|Restore setting
Rețea temporară|Temporary network
Salvează configurația|Save configuration
Sănătate cameră|Camera health
Sincronizare UTC|UTC sync
Spațiu pe disc|Disk space
Test cablu · MikroTik|Cable test · MikroTik
Test CPU · senzori|CPU test · sensors
Top trafic|Top traffic
Topologie pe porturi|Port topology
Unde e problema?|Find the problem
Verifică backup|Verify backup
Verifică ora|Check time
Selectează un dispozitiv din listă|Select a device from the list
~Adresă implicită|Default address
~IP implicit detectat:|Default IP detected:
~inițializarea este acțiunea recomandată.|initial setup recommended.
~Dispozitiv selectat:|Selected device:
~Conectat|Connected
~  /  Nicio conexiune|  /  Not connected
~Închide|Close
~Minimizează|Minimize
~Maximizează|Maximize
Alege o cameră sau un recorder din listă pentru a-i vedea detaliile.|Choose a camera or recorder to see its details.
Identitatea, resursele și porturile vor apărea aici după conectare.|Connect to view device information, resources and ports.
Echipament neconectat|Device not connected
DECONECTAT|DISCONNECTED
Pornește detectarea sau introdu un IP.|Start discovery or enter an IP address.
Selectează un port pentru detalii. Viteza linkului este distinctă de traficul RX / TX.|Select a port for details. Link speed differs from actual RX / TX traffic.
Senzori   /   —|Sensors   /   —
Selectează un dispozitiv|Select a device
Pregătit|Ready
Pregătit   /   Nicio verificare pornită|Ready   /   No checks started
Nicio citire. Nu se trimit pachete de test.|No readings. No test packets sent.
Regiune|Region
Email recuperare|Recovery email
Standard video|Video standard
Fus orar|Time zone
Server NTP|NTP server
Parolă după activare|Password after activation
Utilizator după activare|Username after activation
Adresa este cea implicită. Dacă dispozitivul are deja o parolă, continuă cu setările existente.|Default address detected. If the device already has a password, use its existing settings.
Ai deja adresa IP?|Already know the IP address?
Scrie adresa în câmpul de căutare și apasă Enter. Poți specifica și portul, de exemplu 192.168.1.20:8080.|Type the address in the search box and press Enter. You can include a port, for example 192.0.2.10:8080.
~CONFIGURAȚIE LOCALĂ|LOCAL CONFIGURATION
~CALCULATOR IPv4|IPv4 CALCULATOR
~Măsurători înainte și după|Before and after
~Verificare înainte de predare|Pre-handover check
~Verifică SSD și RAM|Check SSD and RAM
~Baterie laptop|Laptop battery
~Incidente BSOD|BSOD events
Activare în firmware  →  Profil și oră  →  Video  →  IP și reconectare|Firmware activation  →  Profile and time  →  Video  →  IP and reconnect
Adaptoare și conectivitate|Adapters and connectivity
Adresă IP finală|Final IP address
Adresă și prefix CIDR|Address and CIDR prefix
Alege BSOD pentru verificare.|Select BSOD to check for crashes.
Apasă tastele, mișcă mouse-ul, rotește rotița sau fă clic în zona de test.|Press keys, move the mouse, scroll or click in the test area.
ARHIVĂ    /    ONVIF SEARCH|PLAYBACK    /    ONVIF SEARCH
Bifează ce vrei să vezi și mută elementele cu săgețile. Modificările se aplică numai după salvare.|Select items to show and use the arrows to reorder them. Save to apply changes.
Bifele sunt manuale și se păstrează doar în sesiunea curentă, pe adresa IP selectată.|Manual checks are kept only for this IP address during the current session.
Buget PoE disponibil (W)|Available PoE budget (W)
Cadre JPEG periodice, fără salvare. Dahua și Hikvision: canal selectabil. Alte modele: primul profil ONVIF.|Periodic JPEG preview, not saved. Choose a Dahua or Hikvision channel. Other models use the first ONVIF profile.
Camere|Cameras
Canal|Channel
Capacitate intrare NVR (Mbps)|NVR input capacity (Mbps)
Caută|Search
Citește configurația locală. După reconectare, compară adresele, gateway-ul și DNS-ul.|Read local settings. After reconnecting, compare addresses, gateway and DNS.
Claritate centrală · compară aceeași scenă la lumină constantă.|Center sharpness · compare the same scene under constant lighting.
Clic pe o adresă neobservată pentru rezervare. Repetă pentru eliberare. Nicio comandă nu este trimisă.|Click an unseen address to reserve it. Click again to release. No commands are sent.
Compară energia la încărcare completă cu cea proiectată.|Compare full charge with design capacity.
Constatări prioritare|Priority findings
~DIMENSIONARE NVR|NVR SIZING
~DATE PROIECT|PROJECT DETAILS
~INIȚIALIZARE DISPOZITIV|DEVICE SETUP
Dashboard PC-uri din istoricul SSD-ului|Workstation history on this SSD
Datele de uzură nu sunt disponibile pe toate controllerele.|Not all controllers report wear.
Dimensionare orientativă|Sizing estimate
Disponibilitate ICMP   /   1–8 echipamente|ICMP availability   /   1–8 devices
Doar fișiere locale. Fără instalare sau descărcare. Programele externe au propriile setări de rețea.|Local files only. No installation or download. External tools use their own network settings.
Eliminare la închiderea aplicației. După o oprire forțată verifică manual sau repornește Windows.|Removed when the app closes. After a forced exit, check manually or restart Windows.
Enter sau dublu clic pentru detalii|Press Enter or double-click for details
HWiNFO opțional|Optional HWiNFO
IP secundar temporar|Temporary secondary IP
Jurnalul operațiilor curente|Session log
Locație / obiectiv|Site / location
Marjă suplimentară (%)|Extra margin (%)
Mbps / cameră|Mbps per camera
Monitorizare performanță|Performance monitor
Nume în plan|Plan name
Observații|Notes
Ore înregistrate / zi|Recording hours per day
Primul IP|First IP
PROFIL ANONIMIZARE EXPORT|EXPORT PRIVACY PROFILE
Reverificare VSS|VSS recheck
Rezultatele verificărilor vor apărea aici.|Check results will appear here.
Roluri Windows Server|Windows Server roles
Schimbări față de auditul precedent|Changes since last audit
~Severitate:|Severity:
Simulare rețea   /   nu modifică echipamentul|Network simulation   /   no changes to device
Stocare utilă (TB)|Usable storage (TB)
Suport producător|Manufacturer support
Taste apăsate în această fereastră (nu se salvează)|Keys pressed in this window (not saved)
Tehnician|Technician
Temperaturi   /   senzori disponibili|Temperatures   /   available sensors
Vizualizare, HTML și PDF|Preview, HTML and PDF
Zile dorite|Days required
Zonă de test|Test area
Compară două adrese autorizate și rezoluția DNS opțională. Păstrează înregistrarea locală. ICMP poate fi filtrat.|Compare two authorized addresses and optional DNS resolution. Data stays local. ICMP may be filtered.
Înregistrează schimbările rutelor IPv4 implicite din tabela main. Nu forțează failover.|Log changes to the default IPv4 routes in the main table without forcing failover.
Compară vizual porturile pe fiecare VLAN și PVID.|Compare ports across VLANs and PVIDs.
Ordonează porturile după viteza RX+TX și corelează clienții vizibili.|Rank ports by combined RX and TX rate and match visible clients.
Salvează în clar interfețe, bridge, VLAN, IP și rute statice în Backups. Nu include secrete sau alte secțiuni.|Save interfaces, bridges, VLANs, IPs and static routes in plain text under Backups. Excludes secrets and other sections.
Diferențe față de ultima copie locală pentru acest router.|Compare against the last local backup for this router.
Corelează tabelele MAC, ARP și DHCP ale routerului conectat. Nu scanează subrețeaua.|Match MAC, ARP and DHCP tables on the connected router without scanning the subnet.
Recitește legăturile bridge și clienții observați de RouterOS.|Refresh bridge links and clients observed by RouterOS.
Consultă configurarea bridge-ului, porturile tagged și untagged și PVID.|Review the bridge, tagged and untagged ports and PVIDs.
Verifică lease-urile și rezervările de pe routerul conectat.|Review leases and reservations on the connected router.
Calculează rezerva pentru un buget introdus manual, folosind ultima citire.|Use the latest reading and a manual budget to calculate spare power.
Verifică semnalele de pe porturi, erorile și alimentarea.|Check link signals, errors and power.
Deconectează celălalt capăt. Test fizic doar pe porturi etherN fără link și doar pe echipamente compatibile. Poate perturba legătura.|Disconnect the far end. Test only supported etherN ports with no link. Testing can interrupt connectivity.
Rețele vizibile prin adaptorul local, canal și semnal.|View networks visible to the local adapter, channel and signal strength.
Compară disponibilitatea și pierderile ICMP pe 1–8 adrese explicite.|Compare availability and ICMP loss for 1 to 8 specified addresses.
Alege ținta și durata monitorizării gateway / internet.|Choose the target and duration for gateway and internet monitoring.
Alege simptomul și verificările potrivite.|Select a symptom and the appropriate checks.
Deschide harta și inventarul din OPS LAB.|Open the map and inventory in OPS LAB.
Pornirile recente și întârzierile asociate aplicațiilor, serviciilor sau driverelor.|Review recent boots and delays related to apps, services or drivers.
Stare, temperaturi, uzură, erori și scrieri NVMe unde există smartctl în FULL.|Health, temperatures, wear, errors and NVMe writes where smartctl is available in FULL.
Uzură, cicluri, minute rămase și limitări raportate de firmware.|Wear, cycles, minutes remaining and limitations reported by firmware.
Dispozitive, viteza raportată și evenimente PnP din ultimele 7 zile.|Devices, reported speed and PnP events from the past 7 days.
Verifică serviciile de actualizare și reparare, fără modificare.|Check update and repair services without making changes.
Copiază în clar în folder nou, pe un suport propriu. Opțiuni: Desktop, Documente, Downloads, Favorite, Terminal (settings.json). Omite legături, fișiere offline și criptate. Nu copia pe discul ce va fi șters.|Copy unencrypted files to a new folder on your own media. Choose Desktop, Documents, Downloads, Favorites or Terminal settings. Links, offline and encrypted files are skipped. Never use a drive you will erase.
Verifică CPU, RAM, activitatea discului, spațiul liber și procesele în momentul încetinirii.|Check CPU, memory, disk usage, free space and processes during a slowdown.
Grafic, baterie, SSD și BSOD.|View graphs, battery, SSD and crash information.
Verifică 32 MiB de memorie, starea discurilor și a adaptorului grafic.|Check a 32 MiB memory buffer, disks and graphics adapter.
Tastatură, mouse, monitor, audio și cameră.|Keyboard, mouse, display, audio and camera.
Compară directoare locale, fără ștergere. Maxim 65.000 de elemente.|Compare local folders without deleting files. Limit: 65,000 items.
Inventar PnP, erori de dispozitiv și pachete OEM.|PnP inventory, device errors and OEM packages.
Selectează copia din Documente și completează automat calea de verificare.|Choose a backup in Documents to fill in the verification path.
Pornește manual o sarcină OpenGL pe placa implicită. Necesită senzor GPU unic. Se oprește la prag sau la pierderea citirii.|Start an OpenGL workload on the default GPU. Requires a single GPU sensor. Stops at the threshold or if readings are lost.
Introdu folderul Corevia-Driver din Documente. Folosește numai copii de încredere.|Enter the Corevia-Driver folder in Documents. Use only trusted backups.
Selectează copia verificată. Windows va instala pachetul pe toate dispozitivele compatibile eligibile. Conexiunile pot fi întrerupte. Nu repornește automat.|Select a verified backup. Windows will install the package on all eligible devices. Connections may drop. No automatic reboot.
Selectează un rând din Drivere. Exportă pachetul în Documente.|Select a row in Drivers to export the package to Documents.
15 secunde. Sarcină CPU intermitentă, temperaturi, ventilatoare, frecvențe și consum, dacă sunt disponibile.|Intermittent CPU load for 15 seconds. Shows temperatures, fan speeds, clocks and power when available.
Selectează dispozitivul → Actualizare driver → Răsfoire → folderul copiei.|Select the device, then Update driver, Browse and the backup folder.
SFC, DISM și CHKDSK. Repetă verificarea după intervenție.|SFC, DISM and CHKDSK. Repeat checks after servicing.
Verifică ce programe sunt înregistrate pentru pornire.|Check which programs are registered to start automatically.
Activează sau dezactivează individual în Windows.|Enable or disable individual apps in Windows.
Verifică volumele, spațiul disponibil și opțiunile de recuperare.|Check volumes, free space and recovery options.
Deschide opțiunile Windows fără repornire automată.|Open Windows options without restarting automatically.
Alege simptomul în Intervenție.|Choose a symptom in Service.
Adrese observate, rezervări manuale și conflicte MAC.|Observed addresses, manual reservations and MAC conflicts.
Activare, profil, NTP, video și configurare IP cu confirmări separate.|Confirm activation, profile, NTP, video and IP settings separately.
Rezoluție în megapixeli. Introdu Kbps măsurat la final pentru precizie.|Enter resolution in megapixels. Include measured Kbps for a more precise estimate.
Identificare, firmware, sincronizare și profiluri media ONVIF.|Device ID, firmware, clock and ONVIF media profiles.
Selectează un profil ONVIF. Salvează numai parametrii de imagine și flux disponibili, fără parole.|Choose an ONVIF profile. Save only available imaging and streaming settings, without passwords.
Selectează un profil video și introdu numele copiei locale.|Choose a video profile and enter the name of the local backup.
Aplică valoarea din Copie pe profilul selectat. Poate întrerupe înregistrarea.|Apply the backup value to the selected profile. Recording may be interrupted.
Copiază numai parametrul selectat. Verifică IP-ul și profilul. Poate întrerupe înregistrarea.|Copy only the selected setting. Check the IP and profile. Recording may be interrupted.
Imagine, grilă, zoom și arhivă globală ONVIF.|Image, grid, zoom and global ONVIF playback.
Folosește selecția din listă. Canalele separate prin virgulă. Implicit subflux Dahua/Hikvision. Pentru alte modele: 1 /cale. Necesită VLC 3 x64.|Use the selected devices. Separate channels with commas. Dahua and Hikvision default to substreams. For other models: 1 /path. Requires VLC 3 x64.
Păstrează progresul pe MAC când acesta există.|Track progress by MAC address when available.
Citește inventarul de canale și starea stocării, dacă este publicată de recorder.|Read channels and storage health when the recorder provides them.
Hikvision ISAPI • până la 100 de segmente pe fluxul principal. Orele sunt relative la ceasul PC.|Hikvision ISAPI: up to 100 main stream segments. Times use the PC clock.
Compară ora UTC ONVIF cu ora laptopului.|Compare ONVIF UTC time with the computer clock.
Compară consumul la patru rate de codare, pentru înregistrare continuă.|Compare continuous recording storage at four bitrates.
Identifică sursele și codoarele ONVIF Media 1.|Identify ONVIF Media 1 sources and encoders.
Selectează un profil video pentru a citi luminozitatea, contrastul, saturația și claritatea.|Select a video profile to read brightness, contrast, saturation and sharpness.
Selectează un profil video pentru a verifica limitele FPS și bitrate.|Select a video profile to check FPS and bitrate limits.
Valoare nouă|New value
Deschide configurarea nativă pentru IR, WDR, expunere, rezoluție și codec.|Open native settings for IR, WDR, exposure, resolution and codec.
Calculează necesarul sistemului.|Estimate system requirements.
IP secundar pe adaptor static. Nu dezactivează DHCP.|Add a secondary IP to a static adapter. Does not disable DHCP.
Da|Yes
Nu|No
Înapoi|Back
Continuă|Continue
Continui?|Continue?
Acceptă|Accept
Anulează|Cancel
Revino|Back
Revenire|Rollback
Aplică|Apply
Selectează|Select
Înainte|Before
Înainte:|Before:
După|After
Șterge|Delete
Adaugă|Add
Elimină|Remove
Pornire|Startup
Pornire:|Starting:
Oprit|Stopped
Oprită|Stopped
Indisponibil|Unavailable
Indisponibil:|Unavailable:
Indisponibilă|Unavailable
Disponibil|Available
Disponibilă|Available
Inaccesibil|Unreachable
Accesibil|Reachable
Reușit|Successful
Reușită|Successful
Eșuat|Failed
Eșuată|Failed
Eroare|Error
Eroare:|Error:
Eroare: {}|Error: {}
Eroare la detectare: {}|Discovery failed: {}
Atenție|Caution
Avertisment|Warning
Avertizări|Warnings
Blocată|Blocked
Conectat|Connected
Conectat la {}|Connected to {}
Conectare…|Connecting…
Fără date|No data
Fără rezultate|No results
Niciuna|None
Niciunul|None
Nedetectat|Not detected
Nesemnat|Unsigned
Semnat|Signed
Necunoscut|Unknown
Necunoscută|Unknown
Acces refuzat|Access denied
Niciun dispozitiv selectat|No device selected
Selectează un dispozitiv.|Select a device.
Selectează mai întâi un dispozitiv.|Select a device first.
Selectează mai întâi o cameră.|Select a camera first.
Introdu parola camerei.|Enter the camera password.
Introdu parola dispozitivului.|Enter the device password.
Introdu parola recorderului.|Enter the recorder password.
Adresa de email nu este validă.|Enter a valid email address.
Confirmă profilul|Confirm profile
Confirmare IP|Confirm IP change
Rezultat profil|Profile result
Date invalide|Invalid settings
Configurare eșuată|Configuration failed
Confirmare modificare rețea|Confirm network changes
Modifici rețeaua dispozitivului {} la:|Change network settings for {} to:
Se va crea automat un snapshot de configurare și conexiunea se poate întrerupe imediat.|A configuration snapshot will be saved automatically. The connection may drop immediately.
Aplici planul pe {} dispozitive? Conexiunile se vor întrerupe. {}|Apply this plan to {} devices? Connections will be interrupted. {}
IP-ul {} răspunde deja în rețea. Alege altă adresă.|IP address {} is already responding. Choose another address.
Nu pot elimina adresa temporară: {} Închizi oricum?|Could not remove the temporary address: {} Close anyway?
Aplici {} pe {}? Nume: {}. NTP: {}. Dezactivare UPnP: {}, P2P: {}, unde sunt acceptate. Regiunea și emailul se configurează în firmware. IP-ul se confirmă separat.|Apply {} to {}? Name: {}. NTP: {}. Disable UPnP: {}, P2P: {}, where supported. Set the region and email in the firmware. Confirm IP changes separately.
Adaugi {}/{} pe {}? Confirmă că IP-ul este liber.|Add {}/{} to {}? Confirm that this address is unused.
Audit implicit|Default audit
Audit nesalvat|Unsaved audit
Audit extins|Extended audit
Audit PC rapid|Quick PC audit
Audit complet|Full audit
Cont|Account
Domeniu|Domain
Date|Data
Calculator|Computer
Model|Model
Nume|Name
Nume:|Name:
Versiune|Version
Serviciu|Service
Tip|Type
Severitate|Severity
Semnal|Signal
Date și oră|Date and time
Stocare|Storage
Înapoi la meniu|Back to menu
Risc|Risk
Activ|Active
Inactiv|Inactive
Activat|Enabled
Dezactivat|Disabled
Aplicații|Applications
Proces|Process
Viteză|Speed
Driver|Driver
Descriere|Description
Concluzie|Conclusion
Cauză|Cause
Ultima citire|Last reading
Locație|Location
Nume utilizator|Username
Versiune firmware|Firmware version
Stare: {}|Status: {}
Selectează dispozitivul în listă.|Select the device in the list.
Folosești același cont pe aceste fluxuri?|Use the same account for these streams?
Selectează dispozitivul și completează datele de conectare în Configurare.|Select the device and enter its credentials under Setup.
Închide|Close
Restaurează|Restore
Maximizează|Maximize
Minimizează|Minimize
Comenzi rapide|Quick commands
Căutare|Search
Ultima actualizare|Last update
Stare SSD|SSD health
Stație|Workstation
Raport final|Final report
Operator nesetat|No operator selected
~Pornire:|Starting:
~Eroare:|Error:
~Eroare la|Error during
~Sunt necesare drepturi de administrator.|Administrator privileges are required.
GRAFICE LIVE|LIVE CHARTS
INDICATORI AUDIT|AUDIT METRICS
Memorie RAM|Memory
Disc de sistem|System drive
Instrumente CCTV|CCTV tools
Resurse router|Router resources
Timp de funcționare|Uptime
Interfețe active|Active interfaces
Acces rapid|Quick access
Cameră|Camera
Cameră / recorder|Camera / recorder
Camere   •   Kbps per cameră   •   zile|Cameras   •   Kbps per camera   •   days
Corevia // Detalii dispozitiv|Corevia // Device details
Corevia Camera Configurator|Corevia Camera Configurator
Corevia Camera Configurator.exe|Corevia Camera Configurator.exe
/  Camera Configurator|/  Camera Configurator
Exemplu demonstrativ  /  CPU|Sample recording  /  CPU
Raportat|Reported
AVERTIZĂRI|WARNINGS
STAȚIE|WORKSTATION
Oprește|Stop
Opriți|Stop
~GRAFICE LIVE|LIVE CHARTS
~INDICATORI AUDIT|AUDIT METRICS
~Raportat •|Reported •
Deschide interfața web|Open web console
Corevia 3.6 · Instalare|Corevia 3.6 · Setup
{}  /  {}    Se pregătește consola…|{}  /  {}    Preparing the console…
Corevia Camera Configurator 3.6|Corevia Camera Configurator 3.6
~  ·  Adresă implicită|  ·  Default address
Adresă implicită|Default address
Centru CCTV · Ctrl+K|CCTV desk · Ctrl+K
Selectează un port|Select a port
TIMP DE FUNCȚIONARE|UPTIME
INTERFEȚE ACTIVE|ACTIVE INTERFACES
Inițializare dispozitiv|Device setup
Acces SMART incorect.|Unable to read SMART data.
Adaptor restartat|Adapter restarted
Inițializare|Initialization
Nu se aplică|Not applicable
Temperatură|Temperature
Temperaturi|Temperatures
Repornește|Restart
Imprimante|Printers
Stare sistem|System status
Verificare rapidă|Quick check
Fișier|File
Verifică din nou|Check again
Alege fișierul|Choose file
Sunt necesare drepturi de administrator.|Administrator privileges are required.
Număr de serie|Serial number
Secțiune|Section
Titlu|Title
Soluție|Solution
Conectare în curs…|Connecting…
Verificare în curs…|Checking…
Alege profilul|Choose profile
~Raport de intervenție -|Service report -
~Raport de intervenție|Service report
~Raport instalare|Installation report
~Rezumat audit|Audit overview
Personalizează dashboardul|Customize dashboard
Personalizează tabloul de bord|Customize dashboard
Rețea și acces|Network and access
Salvarea a eșuat.|Save failed.
Dispozitivul a reapărut la {} pe portul {}.|Device reconnected at {} on port {}.
Șterge istoricul|Clear history
Sursa actualizărilor|Update source
Mod sigur: modificările se aplică numai în sesiunea curentă.|Safe mode: changes only apply to this session.
'@
    . (Join-Path $PSScriptRoot 'English.ps1')
    [Corevia.FieldLanguage]::Start($Owner,($coreviaEnglish+[System.Environment]::NewLine+$catalog),$english)
    $btn=[Windows.Controls.Button]::new()
    $edit=$Owner.FindName('EditBoard')
    $btn.Style=$edit.Style
    $btn.Content=if($english){'EN / ro'}else{'RO / en'}
    $btn.ToolTip='English / Română  ·  Ctrl+Shift+L'
    $btn.Background=$edit.Background
    $btn.Foreground=$edit.Foreground
    $btn.Margin='3,0,6,4'
    $btn.Padding='8,3'
    $panel=$edit.Parent
    if ($panel -is [Windows.Controls.DockPanel]){[Windows.Controls.DockPanel]::SetDock($btn,'Right')}
    if ($panel -is [Windows.Controls.Primitives.UniformGrid]){$panel.Columns=3}
    $panel.Children.Insert($panel.Children.IndexOf($edit),$btn)
    $save=-not [bool]$Preview
    $btn.Add_Click({
        $en=$btn.Content -eq 'RO / en'
        [Corevia.FieldLanguage]::Switch($en)
        $btn.Content=if($en){'EN / ro'}else{'RO / en'}
        if($save){
            try{
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($pref))
                [IO.File]::WriteAllText($pref,$(if($en){'en'}else{'ro'}))
            }catch{$btn.ToolTip=if($en){'Language changed for this session only.'}else{'Limba s-a schimbat doar pentru această sesiune.'}}
        }
    }.GetNewClosure())
    $Owner.Add_PreviewKeyDown({
        param($sender,$eventArgs)
        if($eventArgs.Key -eq 'L' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control, Shift'){
            $eventArgs.Handled=$true
            $btn.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        }
    }.GetNewClosure())
}
