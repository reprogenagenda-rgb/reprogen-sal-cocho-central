# Cocho Central 7.6.0

## Android

[Baixar CochoCentral-7.6.0.apk](https://raw.githubusercontent.com/reprogenagenda-rgb/reprogen-sal-cocho-central/main/downloads/CochoCentral-7.6.0.apk) · [Ver SHA-256](downloads/CochoCentral-7.6.0.apk.sha256)

Android 8 ou mais recente, com WebView atualizado. Abra o APK baixado e confirme a instalação. Entre com internet no primeiro acesso e permita a localização durante o uso. A versão Android possui armazenamento separado da versão web. Envie os lançamentos pendentes no navegador antes de mudar de versão.

Para recompilar no Windows, use JDK 21 no PATH e Python 3. Defina BUILD_TOOLS com o diretório do Android Build Tools 35, ANDROID_JAR com o caminho de platforms/android-35/android.jar, COCHO_STORE com o caminho do PKCS12 (alias cocho) e COCHO_PASSWORD com o caminho de um arquivo de senha privado. Execute python android/build.py. Mantenha a chave fora do repositório e incremente versionCode antes de distribuir uma atualização.

[Abra a Central](https://reprogenagenda-rgb.github.io/reprogen-sal-cocho-central/).

No primeiro acesso, abra Primeiro acesso do administrador e use o código privado da fazenda. Cadastre seu usuário e PIN. O convite vale sete dias e só funciona uma vez. Entre com a chave da fazenda, o usuário e o PIN.

Em Usuários, crie contas individuais de campo. Em Cochos Provisórios, selecione um registro e confira o destino antes de confirmar. A transferência preserva as observações e os próximos envios do mesmo provisório seguem para o oficial.

## Implantação

As migrações em supabase/migrations são sequenciais e dependem da estrutura anterior do projeto. Os scripts em supabase/tests usam transações com rollback e exigem uma fazenda com cocho, usuário e produto ativos. Os SQL opcionais antigos não fazem parte desta atualização.

O acesso usa tokens de sete dias no cabeçalho x-cocho-session. O servidor guarda hashes dos tokens e dos PINs. Cinco erros consecutivos de PIN bloqueiam o usuário por 15 minutos. Administradores só gerenciam a própria fazenda. A criação de uma nova fazenda exige provisionamento separado no servidor.

A Central requer conexão para consultar os dados e as imagens do mapa. O cache guarda a interface, o SDK supabase-js 2.89.0 e o Leaflet 1.9.4.
O painel mostra lançamentos pela data do abastecimento em horário de Brasília. O saldo é atual e considera todas as entradas, os ajustes e as saídas da nuvem. Pontos em laranja usam a posição do cadastro quando o celular não registrou GPS.
