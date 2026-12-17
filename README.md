# Cocho Central 7.8.0

## Computador

[Abrir a Central](https://reprogenagenda-rgb.github.io/reprogen-sal-cocho-central/index.html). No Edge ou Chrome, use Instalar no computador e confirme a instalação. A Central abre em janela própria e usa a mesma fazenda e login do celular. O acesso aos dados requer internet. Os novos lançamentos aparecem ao atualizar o painel.

## Android

[Baixar CochoCentral-7.8.0.apk](https://raw.githubusercontent.com/reprogenagenda-rgb/reprogen-sal-cocho-central/main/downloads/CochoCentral-7.8.0.apk) · [Ver SHA-256](downloads/CochoCentral-7.8.0.apk.sha256)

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

## Mapas da fazenda

Em Cochos / Mapa, escolha Importar mapa. Confira a prévia tracejada, dê um nome, escolha o tipo e use Salvar na fazenda. A Central guarda as linhas e polígonos com seus nomes em GeoJSON. O arquivo original e os demais atributos ficam fora do banco. Os pontos avulsos são ignorados. Guarde seu arquivo original.

Use KML, KMZ, GeoJSON em graus (longitude e latitude) ou ZIP contendo Shapefile e sua projeção .prj. O arquivo de entrada pode ter até 10 MB. Cada mapa aceita até mil elementos, 75 mil vértices e 4 MB de GeoJSON convertido. Verifique a posição sobre a imagem de satélite, especialmente após converter projeções. O desenho serve para manejo e não certifica divisas.

Use Ver no mapa ou marque as camadas desejadas. Para trocar um mapa, arquive a versão antiga e importe a nova. Para desfazer, marque Mostrar arquivados e restaure a versão anterior com o nome disponível. Apenas administradores da fazenda acessam os mapas. O painel diário exibe os perímetros ativos quando Mostrar limites da fazenda está marcado.

## Satélite

No painel diário e nos dois mapas de cochos, use Mapa ou Satélite no canto superior direito. O primeiro acesso usa Esri World Imagery. A preferência é salva por tela neste aparelho. A troca preserva o zoom, os pontos e os limites da fazenda. As imagens exigem internet e podem ser de datas diferentes.
