# Cocho Central 9.5.0

A busca considera cochos oficiais e provisórios. Até 30 m, escolha um dos pontos ou volte para conferir a posição. Entre 30 e 50 m, confira a distância antes de criar outro ponto.

[Manual da Central e do Campo](downloads/Manual-Cocho-9.5.pdf)

O aviso no topo do Início abre o cadastro de cochos enviados pelo Campo. Confira o produto e o peso antes de confirmar. A entrega já está no histórico.

No APK Android 9 ou superior, ative a digital no login em aparelho pessoal compatível. Bloquear mantém a entrada biométrica. Sair remove o acesso salvo. No Início, confira os cochos sem registro recente e os cadastros provisórios.

As telas de trabalho exibem avisos curtos. Os diagnósticos técnicos ficam em Gestão → Suporte.

Nos mapas, toque em **Expandir** para ocupar a tela. Use **Voltar** ou Esc para retornar sem perder o zoom ou a posição.

## Navegação da versão 9

- Início reúne o painel diário e a visão por período.
- Mapa reúne o mapa da fazenda, novos cochos, provisórios e análise de duplicidades.
- Estoque reúne saldos, entradas, ajustes e produtos.
- Lançamentos reúne registros e histórico.
- Relatórios reúne consumo por cocho, fechamento e gerencial.
- Gestão reúne propriedade, usuários, lotes e suporte. A base manual do Campo e o diagnóstico ficam em Suporte.

### Localizar por coordenadas

Em Mapa, use Localizar por coordenadas. Digite latitude e longitude em graus decimais, com ponto ou vírgula. Use o botão ± para trocar o sinal de cada valor. Sul e oeste usam sinal negativo. Confira a prévia com Ver ponto no mapa. Para pesquisar limites, selecione a UF e use Buscar CAR neste ponto. Para cadastrar, toque em Novo cocho aqui e complete o formulário. Para mudar um cocho, selecione-o, preencha as coordenadas na ficha, confira a posição e use Salvar edição.

## Computador

[Abrir a Central](https://reprogenagenda-rgb.github.io/reprogen-sal-cocho-central/index.html). No Edge ou Chrome, use Instalar no computador e confirme a instalação. A Central abre em janela própria e usa a mesma fazenda e login do celular. O acesso aos dados requer internet. Os novos lançamentos aparecem ao atualizar o painel.

## Android

[Baixar CochoCentral-9.5.0.apk](https://raw.githubusercontent.com/reprogenagenda-rgb/reprogen-sal-cocho-central/main/downloads/CochoCentral-9.5.0.apk) · [Ver SHA-256](downloads/CochoCentral-9.5.0.apk.sha256)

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

Em Mapa, escolha Importar mapa. Confira a prévia tracejada, dê um nome, escolha o tipo e use Salvar na fazenda. A Central guarda as linhas e polígonos com seus nomes em GeoJSON. O arquivo original e os demais atributos ficam fora do banco. Os pontos avulsos são ignorados. Guarde seu arquivo original.

Use KML, KMZ, GeoJSON em graus (longitude e latitude) ou ZIP contendo Shapefile e sua projeção .prj. O arquivo de entrada pode ter até 10 MB. Cada mapa aceita até mil elementos, 75 mil vértices e 4 MB de GeoJSON convertido. Verifique a posição sobre a imagem de satélite, especialmente após converter projeções. O desenho serve para manejo e não certifica divisas.

Use Ver no mapa ou marque as camadas desejadas. Para trocar um mapa, arquive a versão antiga e importe a nova. Para desfazer, marque Mostrar arquivados e restaure a versão anterior com o nome disponível. Apenas administradores da fazenda acessam os mapas. O painel diário exibe os perímetros ativos quando Mostrar limites da fazenda está marcado.

## Satélite

No painel diário e nos dois mapas de cochos, use Mapa ou Satélite no canto superior direito. O primeiro acesso usa Esri World Imagery. A preferência é salva por tela neste aparelho. A troca preserva o zoom, os pontos e os limites da fazenda. As imagens exigem internet e podem ser de datas diferentes.

## Cadastro da propriedade

Em Propriedades, o administrador completa os dados da fazenda conectada: nome, proprietário, CPF/CNPJ, município, UF, telefone, CAR, área total em hectares e coordenadas da sede. Use Capturar GPS atual na sede ou digite as coordenadas. Vírgula decimal é aceita. A chave, o status e o PIN da fazenda não mudam por esta tela. O salvamento usa cocho_salvar_propriedade, que só aceita administradores da própria fazenda.

Aplique a migração 20261217040000_cadastro_propriedade.sql antes de publicar esta versão da Central. O teste fica em supabase/tests/cadastro_propriedade.sql.

## Fazenda independente

Na tela de entrada, abra **Cadastrar nova fazenda**. Cada convite privado é válido para uma fazenda e expira em 14 dias. Informe os nomes da fazenda e do administrador, um usuário e um PIN de 6 a 12 números. Guarde a chave e entre. Em Propriedades, complete os dados. Em Usuários, crie um FUNCIONARIO_CAMPO ativo com PIN próprio. Cadastre produtos, saldo inicial, cochos e lotes. No Campo, use a chave da nova fazenda, o login do funcionário e seu PIN com internet no primeiro acesso.

A migração 20261217150000_nova_fazenda.sql complementa a anterior com convites, proteção de leitura e conferência da versão ao salvar. Execute os testes em ambiente isolado.

## Busca do CAR

Em Mapa, abra Buscar CAR por localização. Confira a UF da fazenda, escolha o raio e use o GPS ou toque no mapa. A consulta requer internet e uma sessão administrativa da fazenda. O SICAR recebe uma janela de coordenadas e a UF. Os resultados podem incluir imóveis vizinhos, sobreposições e cadastros inativos. Confira a situação e o recibo antes de usar Preparar importação e Salvar na fazenda. A consulta tem limite de 60 resultados por área e pode ser reduzida pelo tamanho do mapa. Em caso de indisponibilidade, importe o arquivo do imóvel. O perímetro salvo é uma cópia da data da consulta. Não altera o número do CAR na ficha.

## Painel Reprogen 1.1.0

[Baixar APK do Painel](https://raw.githubusercontent.com/reprogenagenda-rgb/reprogen-sal-cocho-central/main/downloads/PainelReprogen-1.1.0.apk) · [Abrir painel no navegador](https://reprogenagenda-rgb.github.io/reprogen-sal-cocho-central/painel/index.html?v=110)

Marque Ativar biometria neste aparelho e entre com a senha da Reprogen. Autorize no aparelho pessoal. Na próxima entrada use Entrar com biometria. Para remover a proteção local saia da conta e selecione Desativar neste aparelho. Para trocar a senha, remova e configure outra vez. No Android 9 ou superior é necessário ter uma biometria forte cadastrada e compatível com Android Keystore. No navegador é necessário suporte a WebAuthn PRF e verificação do usuário. O sistema pode permitir usar o PIN de desbloqueio. A credencial do painel fica cifrada no aparelho e a conta continua sendo validada online. A remoção local no navegador não apaga a chave de acesso do gerenciador do sistema.
