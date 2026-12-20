package br.com.reprogen.cocho;

import android.Manifest;
import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.webkit.*;
import android.widget.Toast;
import java.io.*;
import java.util.*;

public final class CochoActivity extends Activity {
    private static final String HOST = "appassets.androidplatform.net";
    private static final String HOME = "https://" + HOST + "/index.html";
    private static final int GPS = 10, OPEN = 11, SAVE = 12;
    private WebView web;
    private Biometria biometria;
    private GeolocationPermissions.Callback location;
    private String origin;
    private ValueCallback<Uri[]> picker;
    private byte[] export;

    private boolean local(Uri uri) {
        return "https".equals(uri.getScheme()) && HOST.equals(uri.getAuthority());
    }

    private WebResourceResponse blocked() {
        return new WebResourceResponse("text/plain", "utf-8", 403, "Forbidden",
            Collections.emptyMap(), new ByteArrayInputStream(new byte[0]));
    }

    private boolean gpsGranted() {
        return checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
            || checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED;
    }

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        web = new WebView(this);
        web.setBackgroundColor(Color.rgb(243,246,243));
        setContentView(web);
        if (android.os.Build.VERSION.SDK_INT >= 35) {
            web.setOnApplyWindowInsetsListener((v, insets) -> {
                android.graphics.Insets bars = insets.getInsets(android.view.WindowInsets.Type.systemBars()
                    | android.view.WindowInsets.Type.displayCutout() | android.view.WindowInsets.Type.ime());
                v.setPadding(bars.left, bars.top, bars.right, bars.bottom);
                return android.view.WindowInsets.CONSUMED;
            });
        }
        WebSettings settings = web.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setGeolocationEnabled(true);
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        settings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        settings.setUserAgentString(settings.getUserAgentString()+" ReprogenCocho/"+getPackageName());
        if(android.os.Build.VERSION.SDK_INT>=28){
            biometria=new Biometria(this,web);
            web.addJavascriptInterface(biometria,"CentralSegura");
        }
        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest req) {
                return !local(req.getUrl());
            }
            @Override public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest req) {
                Uri u = req.getUrl();
                if (!local(u)) {
                    String h = u.getHost();
                    if ("https".equals(u.getScheme()) && !req.isForMainFrame() && h != null &&
                       (h.equals("wxnsyozjiosbdwxpodbf.supabase.co") || h.equals("server.arcgisonline.com")
                        || h.equals("tile.openstreetmap.org") || h.endsWith(".tile.openstreetmap.org"))) return null;
                    return blocked();
                }
                String p = u.getPath();
                if (p==null || !p.matches("/[A-Za-z0-9_./-]+") || p.contains("..")) return blocked();
                String mime = p.endsWith(".js") ? "application/javascript" : p.endsWith(".css") ? "text/css" :
                    p.endsWith(".png") ? "image/png" : p.endsWith(".json") ? "application/json" : "text/html";
                try {
                    Map<String,String> headers = new HashMap<>();
                    headers.put("Cache-Control","no-store");
                    headers.put("Content-Security-Policy","default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' blob: data: https://*.tile.openstreetmap.org https://tile.openstreetmap.org https://server.arcgisonline.com; connect-src 'self' blob: https://wxnsyozjiosbdwxpodbf.supabase.co; frame-src 'none'; object-src 'none'; base-uri 'none'");
                    return new WebResourceResponse(mime, p.endsWith(".png")?null:"utf-8", 200, "OK", headers, getAssets().open(p.substring(1)));
                } catch (IOException e) { return blocked(); }
            }
        });
        web.setWebChromeClient(new WebChromeClient() {
            @Override public void onGeolocationPermissionsShowPrompt(String site, GeolocationPermissions.Callback cb) {
                if (!local(Uri.parse(site)) || location!=null) {cb.invoke(site,false,false);return;}
                if (gpsGranted()) {cb.invoke(site,true,false);return;}
                location=cb; origin=site;
                requestPermissions(new String[]{Manifest.permission.ACCESS_FINE_LOCATION,Manifest.permission.ACCESS_COARSE_LOCATION}, GPS);
            }
            @Override public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> callback, FileChooserParams params) {
                if (picker!=null) picker.onReceiveValue(null);
                picker=callback;
                Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*");
                try {startActivityForResult(intent, OPEN);} catch (RuntimeException e) {picker.onReceiveValue(null);picker=null;}
                return true;
            }
            @Override public boolean onJsPrompt(WebView v,String url,String msg,String data,JsPromptResult result) {
                if (!local(Uri.parse(url)) || !msg.startsWith("cocho-save:")) return false;
                try {
                    if (export!=null || data==null || data.length()>24000000) throw new IOException();
                    String name=msg.substring(11).replaceAll("[^a-zA-Z0-9_.-]","_");
                    if (!name.matches(".+\\.(csv|json)")) throw new IOException();
                    export=android.util.Base64.decode(data,android.util.Base64.DEFAULT);
                    Intent intent = new Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                        .setType(name.endsWith(".csv")?"text/csv":"application/json").putExtra(Intent.EXTRA_TITLE,name);
                    startActivityForResult(intent,SAVE);
                    result.confirm("ok");
                } catch (Exception e) {export=null; result.cancel(); toast("Não foi possível iniciar a exportação.");}
                return true;
            }
        });
        web.loadUrl(HOME);
    }
    private void toast(String s){Toast.makeText(this,s,Toast.LENGTH_LONG).show();}
    @Override public void onRequestPermissionsResult(int request,String[] permissions,int[] results) {
        super.onRequestPermissionsResult(request,permissions,results);
        if (request==GPS && location!=null) {location.invoke(origin,gpsGranted(),false);location=null;}
    }
    @Override protected void onActivityResult(int request,int status,Intent data) {
        super.onActivityResult(request,status,data);
        Uri uri=status==RESULT_OK && data!=null?data.getData():null;
        if (request==OPEN && picker!=null) {
            picker.onReceiveValue(uri!=null && "content".equals(uri.getScheme())?new Uri[]{uri}:null);
            picker=null;
        }
        if (request==SAVE) {
            byte[] content=export; export=null;
            if (uri==null || content==null || !"content".equals(uri.getScheme()))return;
            new Thread(()->{
                try(OutputStream stream=getContentResolver().openOutputStream(uri,"wt")){
                    stream.write(content);
                    runOnUiThread(()->toast("Arquivo salvo"));
                }catch(Exception e){runOnUiThread(()->toast("Falha ao salvar arquivo"));}
            }).start();
        }
    }
    @Override protected void onDestroy() {
        if (picker!=null) picker.onReceiveValue(null);
        if(biometria!=null)biometria.cancelar();
        web.destroy();
        super.onDestroy();
    }
}

