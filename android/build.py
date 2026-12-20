"""Build assinado com Java 21, Python 3 e Android SDK 35."""
from pathlib import Path
import os, re, subprocess, tempfile, zipfile, hashlib, shutil

root = Path(__file__).resolve().parent.parent
tools = Path(os.environ['BUILD_TOOLS'])
android = Path(os.environ['ANDROID_JAR'])
version = re.search(r'android:versionName="([^"]+)"', (root/'android/AndroidManifest.xml').read_text()).group(1)
app = 'CochoCentral-' + version + '.apk'
output = root/'downloads'
output.mkdir(exist_ok=True)

def run(*args):
    subprocess.run(list(map(str,args)),check=True)

with tempfile.TemporaryDirectory() as td:
    work = Path(td)
    icons = work/'res/drawable-xxxhdpi'
    icons.mkdir(parents=True)
    shutil.copy(root/'icons/icon-192.png',icons/'icon.png')
    run(tools/'aapt2.exe','compile','--dir',work/'res','-o',work/'res.zip')
    run(tools/'aapt2.exe','link','-I',android,'--manifest',root/'android/AndroidManifest.xml',
        '-o',work/'unsigned.apk',work/'res.zip')
    run('javac','-encoding','UTF-8','-source','8','-target','8','-Xlint:-options','-bootclasspath',str(android)+os.pathsep+str(tools/'core-lambda-stubs.jar'),
        '-d',work/'classes',root/'android/CochoActivity.java',root/'android/Biometria.java')
    run('java','-cp',tools/'lib/d8.jar','com.android.tools.r8.D8','--release','--min-api','26',
        '--lib',android,'--output',work,*sorted((work/'classes').rglob('*.class')))
    html = (root/'index.html').read_text(encoding='utf8')
    html = re.sub("if\\('serviceWorker' in navigator\\).*", "", html)
    html = html.replace('</head>',"""<script>
    // Os relatórios usam URLs de blob. Envia o arquivo ao seletor de destino do Android.
    const originalClick=HTMLAnchorElement.prototype.click;
    HTMLAnchorElement.prototype.click=async function(){
      if(!this.download||!this.href.startsWith('blob:'))return originalClick.call(this);
      try {
        const response=await fetch(this.href);
        const reader=new FileReader();
        reader.onload=()=>window.prompt('cocho-save:'+this.download,reader.result.split(',')[1]);
        reader.onerror=()=>alert('Erro na leitura do arquivo.');
        reader.readAsDataURL(await response.blob());
      }catch(e){alert('Erro ao preparar arquivo.');}
    };
    </script></head>""")
    with zipfile.ZipFile(work/'unsigned.apk','a',compression=zipfile.ZIP_DEFLATED) as z:
        z.write(work/'classes.dex','classes.dex')
        z.writestr('assets/index.html',html)
        for path in [root/'mapas.js',root/'manifest.json',root/'icons/icon-192.png',root/'icons/icon-512.png',*sorted((root/'vendor').rglob('*'))]:
            if path.is_file():z.write(path,'assets/'+path.relative_to(root).as_posix())
    run(tools/'zipalign.exe','-f','4',work/'unsigned.apk',work/'aligned.apk')
    run('java','-jar',tools/'lib/apksigner.jar','sign','--ks',os.environ['COCHO_STORE'],
        '--ks-pass','file:'+os.environ['COCHO_PASSWORD'],'--ks-key-alias','cocho',
        '--v4-signing-enabled','false','--out',work/app,work/'aligned.apk')
    run('java','-jar',tools/'lib/apksigner.jar','verify','--verbose','--print-certs',work/app)
    run(tools/'zipalign.exe','-c','4',work/app)
    shutil.copyfile(work/app,output/app)
    (output/(app+'.sha256')).write_text(hashlib.sha256((work/app).read_bytes()).hexdigest()+'  '+app+'\n',encoding='ascii')

