# Selling items — quick reference

Passo a passo para anunciar uma coisa minha na página de venda (`/venda/` em pt-BR, `/en/for-sale/` em EN). Os itens vivem em `data/sale.yaml`; quem renderiza é `layouts/_default/sale.html`. Para o fluxo geral de imagens, veja [POSTING.md](POSTING.md).

Ordem: limpar metadados da foto → revisar identificadores → subir pro R2 → adicionar o item no `data/sale.yaml` → build e conferência local → publicar.

## 1. Limpar EXIF/GPS das fotos

Foto de celular carrega GPS (onde você mora), modelo do aparelho, data e às vezes o número de série. Tira tudo antes de subir.

### Com exiftool (recomendado)

```bash
brew install exiftool   # uma vez só; não vem instalado no macOS

exiftool -all= -overwrite_original minha-foto.jpg
# ou a pasta inteira:
exiftool -all= -overwrite_original static/images-source/2026/12/
```

### Alternativa sem instalar nada: sips (nativo do macOS)

O `sips` não apaga tudo de uma vez, mas reexportar a imagem descarta a maior parte do EXIF, incluindo GPS:

```bash
sips -s format jpeg minha-foto.jpg --out minha-foto-limpa.jpg
```

Se usar o `sips`, confere com o passo abaixo — e se ainda aparecer GPS, instala o exiftool.

### Confirmar que o GPS sumiu

```bash
exiftool -gps:all minha-foto.jpg
# Sem saída = sem GPS. Para ver tudo o que sobrou:
exiftool minha-foto.jpg
```

Sem exiftool, dá para olhar com o `mdls` do macOS:

```bash
mdls minha-foto.jpg | grep -i -E 'latitude|longitude|gps'
# Sem saída = sem GPS.
```

## 2. Revisar cada foto procurando identificadores

Metadado limpo não resolve o que aparece **na imagem**. Antes de subir, olha cada foto e corta/borra/refaz se aparecer:

- **IMEI** ou etiqueta com número de série (caixa, traseira do celular, bandeja do chip, fundo do notebook).
- **Tela de bloqueio** com notificações, papel de parede pessoal ou foto de alguém.
- **Nome de conta** — Apple ID, Google, usuário do Windows/macOS na tela de login, nome no "Sobre este Mac".
- Etiquetas com nome, endereço ou telefone; documentos, cartões ou correspondência no fundo.
- Reflexos (tela desligada, espelho) mostrando você ou a casa.

Na dúvida, refaz a foto com a tela desligada e o fundo neutro.

## 3. Subir as fotos para o R2

Mesmo fluxo dos posts — **nunca** commitar imagem crua.

1. Coloca o arquivo em `static/images-source/<ano>/<mês>/`, por exemplo `static/images-source/2026/12/kite-rebel-1.jpg`. A pasta é gitignored.
2. Sobe de um dos dois jeitos:

   **Local** (precisa das credenciais em `.env.r2` ou exportadas no shell):

   ```bash
   ./scripts/upload-image.sh static/images-source/2026/12/kite-rebel-1.jpg
   # Output: https://pub-51dee957ac3e4a038150048d60e57b9c.r2.dev/2026/12/kite-rebel-1.jpg
   ```

   **Via GitHub Action**: commit + push; o workflow `upload-images.yml` (**Upload new images to R2**) sobe a imagem e lista a URL pública no **Step summary** da execução.

3. Copia a URL `https://` impressa e cola na lista `photos` do item (próximo passo).

## 4. Adicionar o item em `data/sale.yaml`

Cada item é uma entrada na lista `items:`. Referência dos campos:

| Campo | Obrigatório | Valores |
| --- | --- | --- |
| `id` | sim | slug único, ex. `kite-rebel-12m`. Também vira chave interna; duplicado é pulado. |
| `category` | sim | `kitesurf` \| `phones` \| `notebooks` \| `tablets` |
| `title_pt` | sim | título na página pt-BR |
| `title_en` | recomendado | título na página EN (sem ele, usa o `title_pt` e avisa no build) |
| `desc_pt` | recomendado | descrição curta em pt-BR |
| `desc_en` | recomendado | descrição curta em EN (sem ela, usa a `desc_pt` e avisa no build) |
| `condition` | sim | `new` \| `like_new` \| `used` \| `for_parts` — aparece como Novo / Seminovo / Usado / Para peças |
| `price` | sim | preço cheio em reais inteiros, só o número: `3500` (sem centavos, sem ponto, sem `R$`) |
| `status` | sim | `available` \| `sold` |
| `photos` | sim | lista de URLs `https://` do R2 (passo 3) |

O contrato completo também está no comentário no topo de `data/sale.yaml`.

Exemplo para copiar e colar (ajusta os valores):

```yaml
items:
  - id: kite-rebel-12m
    category: kitesurf
    title_pt: Kite North Rebel 12m
    title_en: North Rebel 12m kite
    desc_pt: Pouco uso, sem reparos. Acompanha bag e bomba.
    desc_en: Lightly used, no repairs. Comes with bag and pump.
    condition: like_new
    price: 3500
    status: available
    photos:
      - https://pub-51dee957ac3e4a038150048d60e57b9c.r2.dev/2026/12/kite-rebel-1.jpg
      - https://pub-51dee957ac3e4a038150048d60e57b9c.r2.dev/2026/12/kite-rebel-2.jpg
```

Se for o primeiro item, troca `items: []` por `items:` seguido da entrada. Lembra de atualizar `updated:` no topo do arquivo (data `AAAA-MM-DD` mostrada como "Atualizado em …").

### Dado inválido não quebra o build

Categoria desconhecida, `id` duplicado, `status` fora de `available | sold`, item sem preço etc. **não** derrubam o build: o item é pulado e o Hugo imprime um `WARN` com o `id` do item e `sale.yaml`, por exemplo:

```
WARN  sale.yaml: item "kite-rebel-12m" skipped: unknown category "kite"
```

Por isso, sempre olha os `WARN` no passo 5 — item sumido da página quase sempre é isso.

## 5. Build e conferência local

```bash
hugo --gc --minify 2>&1 | grep -E 'WARN|ERROR'
# Nada com "sale.yaml" = dados OK. Qualquer ERROR precisa ser resolvido.

hugo server
```

Abre http://localhost:1313/venda/ e http://localhost:1313/en/for-sale/ e confere: título, descrição, estado, preço, fotos carregando, item na seção certa e o botão de e-mail com o assunto do item.

## 6. Marcar como vendido e remover

Vendeu? Só troca o status:

```yaml
    status: sold
```

O item fica acinzentado, ganha o selo "Vendido" / "Sold", perde o botão de contato e vai para o fim da seção da categoria. Ele continua na página até você apagar a entrada do `data/sale.yaml` na mão — não existe remoção automática. Apaga quando não fizer mais sentido mostrar (as fotos no R2 podem ficar).

## 7. Antes de publicar: testar o alias de e-mail

O endereço de contato da página **só** existe em `hugo.toml`, no param `saleEmail` (seção `[params]`). Nenhum layout tem o e-mail escrito — se o alias mudar, troca só ali.

Esse alias é um encaminhamento do domínio para a caixa pessoal, configurado fora do repo. Antes de publicar (e sempre que mexer no DNS ou no encaminhamento):

1. Manda um e-mail de teste para o endereço em `saleEmail`, de **outra** conta.
2. Confirma que ele chegou na sua caixa de entrada pessoal (olha o spam também).
3. Só depois publica.

## 8. Publicar

```bash
git add data/sale.yaml
git commit -m "venda: <item>"
git push origin main
```

Netlify deploya em ~1-2min.
