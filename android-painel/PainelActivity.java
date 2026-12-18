package br.com.reprogen.painel;

import android.app.Activity;
import android.os.Bundle;
import android.net.Uri;
import android.webkit.*;
import java.io.IOException;
import java.io.ByteArrayInputStream;

public final class PainelActivity extends Activity {
    private WebView web;
    private Biometria biometria;
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        web = new WebView(this);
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
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        settings.setGeolocationEnabled(false);
        settings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        if(android.os.Build.VERSION.SDK_INT>=28){
            biometria=new Biometria(this,web);
            web.addJavascriptInterface(biometria,"PainelSeguro");
        }
        web.setWebChromeClient(new WebChromeClient());
        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
                return true;
            }
            @Override public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
                Uri u = r.getUrl();
                if ("https".equals(u.getScheme()) && !r.isForMainFrame() &&
                    "wxnsyozjiosbdwxpodbf.supabase.co".equals(u.getAuthority()) &&
                    "/rest/v1/rpc/cocho_reprogen".equals(u.getPath())) return null;
                if ("https".equals(u.getScheme()) && "appassets.androidplatform.net".equals(u.getAuthority())) {
                    String p = u.getPath();
                    if ("/index.html".equals(p) || "/reprogen.js".equals(p)) {
                        try {
                            return new WebResourceResponse(p.endsWith(".js") ? "application/javascript" : "text/html",
                                 "UTF-8",getAssets().open(p.substring(1)));
                        } catch (IOException ignored) {}
                    }
                }
                return new WebResourceResponse("text/plain","UTF-8",403,"Blocked",null,new ByteArrayInputStream(new byte[0]));
            }
        });
        web.loadUrl("https://appassets.androidplatform.net/index.html");
    }
    @Override protected void onDestroy() {
        if(biometria!=null)biometria.cancelar();
        web.destroy();
        super.onDestroy();
    }
}
