package br.com.reprogen.painel;

import android.app.Activity;
import android.content.SharedPreferences;
import android.hardware.biometrics.BiometricPrompt;
import android.os.Build;
import android.os.CancellationSignal;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.util.Base64;
import android.webkit.JavascriptInterface;
import android.webkit.WebView;
import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;
import org.json.JSONObject;

final class Biometria {
    private static final String ALIAS="reprogen.painel.1";
    private final Activity activity;
    private final WebView web;
    private final SharedPreferences vault;
    private CancellationSignal prompt;
    Biometria(Activity a, WebView w) {
        activity=a; web=w; vault=a.getSharedPreferences("painel",0);
    }
    @JavascriptInterface public boolean ativo(){ return vault.contains("dados"); }
    @JavascriptInterface public void esquecer(){
        vault.edit().clear().commit();
        try {
            KeyStore ks=KeyStore.getInstance("AndroidKeyStore");
            ks.load(null); ks.deleteEntry(ALIAS);
        } catch(Exception ignored){}
    }
    @JavascriptInterface public void usar(String dados){
        activity.runOnUiThread(()->iniciar(dados));
    }
    void cancelar(){if(prompt!=null)prompt.cancel();}
    private void concluir(String texto) {
        prompt=null;
        if(!activity.isDestroyed() && "https://appassets.androidplatform.net/index.html".equals(web.getUrl()))
            web.evaluateJavascript("window.retornoBiometria("+JSONObject.quote(texto)+")",null);
    }
    private void iniciar(String dados){
        if(prompt!=null||!"https://appassets.androidplatform.net/index.html".equals(web.getUrl()))return;
        final boolean salvar=!dados.isEmpty();
        try {
            KeyStore ks=KeyStore.getInstance("AndroidKeyStore");
            ks.load(null);
            SecretKey key;
            if(salvar){
                if(ativo()||dados.length()>512){concluir("");return;}
                KeyGenerator gen=KeyGenerator.getInstance("AES","AndroidKeyStore");
                KeyGenParameterSpec.Builder spec=new KeyGenParameterSpec.Builder(ALIAS,
                    KeyProperties.PURPOSE_ENCRYPT|KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256).setUserAuthenticationRequired(true)
                    .setInvalidatedByBiometricEnrollment(true);
                if(Build.VERSION.SDK_INT>=30)spec.setUserAuthenticationParameters(0,KeyProperties.AUTH_BIOMETRIC_STRONG);
                gen.init(spec.build());key=gen.generateKey();
            } else key=(SecretKey)ks.getKey(ALIAS,null);
            Cipher c=Cipher.getInstance("AES/GCM/NoPadding");
            if(salvar)c.init(Cipher.ENCRYPT_MODE,key);
            else c.init(Cipher.DECRYPT_MODE,key,new GCMParameterSpec(128,Base64.decode(vault.getString("iv",""),Base64.NO_WRAP)));
            BiometricPrompt.Builder builder=new BiometricPrompt.Builder(activity)
                .setTitle(salvar?"Ativar biometria":"Entrar no Painel Reprogen")
                .setSubtitle("Confirme sua identidade neste aparelho")
                .setNegativeButton("Cancelar",activity.getMainExecutor(),(dialog,which)->concluir(""));
            if(Build.VERSION.SDK_INT>=30)builder.setAllowedAuthenticators(android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG);
            prompt=new CancellationSignal();
            builder.build().authenticate(new BiometricPrompt.CryptoObject(c),prompt,activity.getMainExecutor(),
                new BiometricPrompt.AuthenticationCallback(){
                    @Override public void onAuthenticationError(int code,CharSequence msg){concluir("");}
                    @Override public void onAuthenticationSucceeded(BiometricPrompt.AuthenticationResult result){
                        try{
                            Cipher cipher=result.getCryptoObject().getCipher();
                            if(salvar){
                                byte[] encrypted=cipher.doFinal(dados.getBytes(StandardCharsets.UTF_8));
                                boolean ok=vault.edit().putString("dados",Base64.encodeToString(encrypted,Base64.NO_WRAP))
                                    .putString("iv",Base64.encodeToString(cipher.getIV(),Base64.NO_WRAP)).commit();
                                concluir(ok?"ok":"");
                            }else{
                                byte[] plain=cipher.doFinal(Base64.decode(vault.getString("dados",""),Base64.NO_WRAP));
                                concluir(new String(plain,StandardCharsets.UTF_8));
                            }
                        }catch(Exception e){concluir("");}
                    }
                });
        }catch(Exception e){concluir("");}
    }
}

