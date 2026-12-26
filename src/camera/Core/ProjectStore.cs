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
    public static string[] Access(string folder,string project,string message){
        string key=Key(project);
        byte[] entropy=Encoding.UTF8.GetBytes("Corevia.Workspace.9."+key);
        Directory.CreateDirectory(folder);
        IntPtr db=IntPtr.Zero;
        try{
            Check(sqlite3_open16(Path.Combine(folder,"projects.db"),out db));
            Check(sqlite3_busy_timeout(db,500));
            Query(db,"CREATE TABLE IF NOT EXISTS events(id INTEGER PRIMARY KEY, project TEXT NOT NULL, payload TEXT NOT NULL)");
            Query(db,"CREATE INDEX IF NOT EXISTS byproject ON events(project,id)");
            string filter=" WHERE project='"+key+"'";
            if(message!=null){
                if(message.Length>131072)throw new ArgumentException("128K limit");
                string payload=Convert.ToBase64String(ProtectedData.Protect(Encoding.UTF8.GetBytes(message),entropy,DataProtectionScope.CurrentUser));
                Query(db,"BEGIN IMMEDIATE");
                Query(db,"INSERT INTO events(project,payload) VALUES('"+key+"','"+payload+"')");
                Query(db,"DELETE FROM events"+filter+" AND id NOT IN (SELECT id FROM events"+filter+" ORDER BY id DESC LIMIT 500)");
                Query(db,"COMMIT");
                return new string[0];
            }
            var result=new List<string>();
            foreach(string text in Query(db,"SELECT payload FROM events"+filter+" ORDER BY id DESC LIMIT 500")){
                if(text.Length>800000)throw new InvalidDataException("Invalid entry");
                result.Add(Encoding.UTF8.GetString(ProtectedData.Unprotect(Convert.FromBase64String(text),entropy,DataProtectionScope.CurrentUser)));
            }
            return result.ToArray();
        }finally{if(db!=IntPtr.Zero)sqlite3_close(db);}
    }
 }
}
