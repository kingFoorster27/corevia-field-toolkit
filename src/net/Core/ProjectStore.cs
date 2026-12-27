using System;
using System.IO;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Security.Cryptography;

namespace Corevia {
 public static class ProjectStore {
    const string Lib="winsqlite3.dll";
    [DllImport(Lib,CharSet=CharSet.Unicode,CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_open16(string path,out IntPtr db);
    [DllImport(Lib,CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_close(IntPtr db);
    [DllImport(Lib,CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_busy_timeout(IntPtr db,int ms);
    [DllImport(Lib,CharSet=CharSet.Unicode,CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_prepare16_v2(IntPtr db,string sql,int bytes,out IntPtr stmt,IntPtr tail);
    [DllImport(Lib,CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_step(IntPtr stmt);
    [DllImport(Lib,CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_finalize(IntPtr stmt);
    [DllImport(Lib,CallingConvention=CallingConvention.Cdecl)] static extern IntPtr sqlite3_column_text16(IntPtr stmt,int col);
    static string Key(string project) {
        if(string.IsNullOrWhiteSpace(project)||project.Length>64)throw new ArgumentException("Project / Proiect: 1-64");
        using(var hash=SHA256.Create())return BitConverter.ToString(hash.ComputeHash(Encoding.UTF8.GetBytes(project.Trim().ToUpperInvariant()))).Replace("-","");
    }
    static void Check(int status){if(status!=0)throw new IOException("Workspace SQLite: "+status);}
    static List<string> Query(IntPtr db,string sql){
        var rows=new List<string>();
        IntPtr cmd;Check(sqlite3_prepare16_v2(db,sql,-1,out cmd,IntPtr.Zero));
        try{
            int rc;
            while((rc=sqlite3_step(cmd))==100)rows.Add(Marshal.PtrToStringUni(sqlite3_column_text16(cmd,0)));
            if(rc!=101)Check(rc);
        }finally{sqlite3_finalize(cmd);}
        return rows;
    }
    public static string[] Read(string folder,string project){return Access(folder,project,null);}
    public static System.Threading.Tasks.Task<string> CheckAsync(string folder){
        return System.Threading.Tasks.Task.Factory.StartNew(delegate{
            try{
                if(!File.Exists(Path.Combine(folder,"projects.db")))return "—";
                return CheckFile(folder)?"OK":"FAIL";
            }catch(Exception){return "FAIL";}
        },System.Threading.CancellationToken.None,System.Threading.Tasks.TaskCreationOptions.None,System.Threading.Tasks.TaskScheduler.Default);
    }
    public static bool CheckFile(string folder){
        string path=Path.Combine(folder,"projects.db");
        if(!File.Exists(path))return false;
        IntPtr db=IntPtr.Zero;
        try{
            Check(sqlite3_open16(path,out db));
            Check(sqlite3_busy_timeout(db,300));
            Query(db,"PRAGMA query_only=ON");
            var result=Query(db,"PRAGMA quick_check(1)");
            return result.Count==1 && result[0]=="ok";
        }finally{if(db!=IntPtr.Zero)sqlite3_close(db);}
    }
    public static string[] Access(string folder,string project,string message){return Fetch(folder,project,message,0,500);}
    public static System.Threading.Tasks.Task<string[]> Poll(string folder,string project,long cursor){
        return System.Threading.Tasks.Task.Factory.StartNew(()=>FetchData(folder,project,null,cursor,cursor==0?500:120,true,null),System.Threading.CancellationToken.None,System.Threading.Tasks.TaskCreationOptions.None,System.Threading.Tasks.TaskScheduler.Default);
    }
    public static string[] Aggregate(string folder,string project){
        return Fetch(folder,project,null,-1,0);
    }
    public static System.Threading.Tasks.Task<string[]> AggregateAsync(string folder,string project){
        return System.Threading.Tasks.Task.Factory.StartNew(()=>Aggregate(folder,project),System.Threading.CancellationToken.None,System.Threading.Tasks.TaskCreationOptions.None,System.Threading.Tasks.TaskScheduler.Default);
    }
    public static string[] Fetch(string folder,string project,string message,long cursor,int limit){
        return FetchData(folder,project,message,cursor,limit,limit==120,null);
    }
    public static string[] Camera(string folder,string project,string device,string message){
        return FetchData(folder,project,String.IsNullOrEmpty(message)?null:message,0,1,false,Key(device));
    }
    static string[] FetchData(string folder,string project,string message,long cursor,int limit,bool numbered,string device){
        string key=Key(project);
        byte[] entropy=Encoding.UTF8.GetBytes("Corevia.Workspace.9."+key);
        Directory.CreateDirectory(folder);
        IntPtr db=IntPtr.Zero;
        try{
            Check(sqlite3_open16(Path.Combine(folder,"projects.db"),out db));
            Check(sqlite3_busy_timeout(db,1800));
            Query(db,"CREATE TABLE IF NOT EXISTS events(id INTEGER PRIMARY KEY, project TEXT NOT NULL, payload TEXT NOT NULL)");
            Query(db,"CREATE INDEX IF NOT EXISTS byproject ON events(project,id)");
            string filter=" WHERE project='"+key+"'";
            if(device!=null){
                Query(db,"CREATE TABLE IF NOT EXISTS bindings(project TEXT,device TEXT,payload TEXT NOT NULL,PRIMARY KEY(project,device))");
                if(message==null){
                    var values=Query(db,"SELECT payload FROM bindings"+filter+" AND device='"+device+"'");
                    if(values.Count==0)return new string[0];
                    return new[]{Encoding.UTF8.GetString(ProtectedData.Unprotect(Convert.FromBase64String(values[0]),entropy,DataProtectionScope.CurrentUser))};
                }
            }
            if(cursor==-1){
                Query(db,"CREATE TABLE IF NOT EXISTS totals(project TEXT,hour TEXT,n INTEGER,PRIMARY KEY(project,hour))");
                return Query(db,"SELECT hour||' UTC   /   '||n FROM totals"+filter+" ORDER BY hour DESC LIMIT 48").ToArray();
            }
            if(message!=null){
                if(message.Length>131072)throw new ArgumentException("128K limit");
                string payload=Convert.ToBase64String(ProtectedData.Protect(Encoding.UTF8.GetBytes(message),entropy,DataProtectionScope.CurrentUser));
                Query(db,"BEGIN IMMEDIATE");
                if(device!=null)Query(db,"INSERT OR REPLACE INTO bindings VALUES('"+key+"','"+device+"','"+payload+"')");
                Query(db,"INSERT INTO events(project,payload) VALUES('"+key+"','"+payload+"')");
                Query(db,"CREATE TABLE IF NOT EXISTS totals(project TEXT,hour TEXT,n INTEGER,PRIMARY KEY(project,hour))");
                Query(db,"INSERT OR IGNORE INTO totals VALUES('"+key+"',strftime('%Y-%m-%d %H:00','now'),0)");
                Query(db,"UPDATE totals SET n=n+1"+filter+" AND hour=strftime('%Y-%m-%d %H:00','now')");
                Query(db,"DELETE FROM totals"+filter+" AND hour<datetime('now','-90 days')");
                int retention=6000;
                string file=Path.Combine(folder,"retention.txt");
                if(File.Exists(file)){
                    int n;
                    if(int.TryParse(File.ReadAllText(file),out n)&&(n==6000||n==12000||n==24000))retention=n;
                }
                Query(db,"DELETE FROM events"+filter+" AND id<=(SELECT id FROM events"+filter+" ORDER BY id DESC LIMIT 1 OFFSET "+retention+")");
                Query(db,"COMMIT");
                return new string[0];
            }
            var result=new List<string>();
            if(limit<1||limit>24000||cursor<0)throw new ArgumentOutOfRangeException();
            bool forward=numbered && cursor>0;
            foreach(string record in Query(db,"SELECT id||':'||payload FROM events"+filter+" AND id>"+cursor+" ORDER BY id "+(forward?"ASC":"DESC")+" LIMIT "+limit)){
                int split=record.IndexOf(':');
                string text=record.Substring(split+1);
                if(text.Length>800000)throw new InvalidDataException("Invalid entry");
                try{
                    string json=Encoding.UTF8.GetString(ProtectedData.Unprotect(Convert.FromBase64String(text),entropy,DataProtectionScope.CurrentUser));
                    if(numbered)json=record.Substring(0,split)+":"+json;
                    result.Add(json);
                }catch(FormatException ex){throw new InvalidDataException("Invalid project entry",ex);}
            }
            if(forward)result.Reverse();
            return result.ToArray();
        }finally{if(db!=IntPtr.Zero)sqlite3_close(db);}
    }
 }
}
