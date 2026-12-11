# 🚀 masaistudio-site-generator.el
## Non-destructive Sitemap-driven Static Site Generator for Emacs ✨

# 📖 概要 / Overview

「ブログやポータルサイトを運営したいけれど、記事ごとに複雑なフロントマター（TOML/YAML）を書き足して、大切な **Org-roam のメモ帳（第二の脳）** をWeb出力用のゴミだらけにしたくない……！」🤯

*masaistudio-site-generator.el* は、そんな全 Emacser の悩みを解決するために生まれた **「完全非破壊・サイトマップ駆動型」の静的サイトジェネレーター（SSG）ビルダー** です 🛠️✨

使い方は拍子抜けするほどシンプル。
あなたの頭脳（Org-roam や原稿フォルダ）には一切手を加えず、**たった1枚の「構造化目次ファイル（サイトマップOrg）」** に公開したい見出しと `#+INCLUDE:` を並べてコマンドを叩くだけ！あとは魔法のように、高速SSGである *Zola* 向けの Markdown、TOML フロントマター、さらには画像アセットまでが一瞬で錬成されます 🧙‍♂️⚡

**「執筆と知識管理は Org-roam で自由に。Web 公開はサイトマップ1枚でスマートに。」** 🌐✒️

---

# ✨ 主な特徴 / Key Features

🗺️ **たった1枚の「構造化目次ファイル」でサイト全体を統治**
- どの記事を、どのURL（カテゴリ）で、いつ公開・更新するかは、すべて1つの「公開コンテンツ管理用 Org ファイル」のアウトライン構造とプロパティ（`:EXPORT_FILE_NAME:` など）だけで完結します。
- 記事を非公開に戻したければ、見出しに `:noexport:` タグをポンッと付けるだけ！元原稿を消す必要はゼロです 🙈

🛡️ **元原稿（Org-roam ノード）への完全非破壊アプローチ**
- 元原稿ファイルには `#+HUGO_...` や `#+ZOLA_...` のような Web 専用のメタデータを1行も書き込む必要がありません。
- `#+INCLUDE: "~/path/to/note.org::*見出し名"` のように、巨大なノートの「特定の章だけ」を切り出して1本の Web 記事に仕立てることも自由自在です ✂️📄

📦 **Zola 標準「Page Bundle」方式による画像自動同梱**
- 元原稿に貼り付けたローカル画像（`[[file:./diagram.png]]`）を自動検出し、記事専用のバンドルフォルダ（`content/カテゴリ/記事スラッグ/`）へ自動コピー！
- 画像が1つのフォルダに混ざって迷子になる悲劇を防ぎ、記事を削除するときもフォルダごと綺麗に片付きます 🧹✨

🔗 **`[[id:...]]` リンクのスマート自動解決（リンク切れゼロ保証）**
- Org-roam 特有の `[[id:UUID][リンク文字]]` をビルド時に自動スキャン！
- リンク先も公開対象に含まれていれば適切な Web URL（`/games/soccer-dokkan/` など）へ自動変換し、**まだ非公開の個人メモへのリンクだった場合は、自動的にリンクを外して「普通の文字」へフォールバック**します。これで「404 Not Found」のリンク切れが絶対に発生しません 🔗🛡️

📖 **`#+SETUPFILE:` 相対パス継承 ＆ `my-ebook.el` ルビ辞書との完全連携**
- 元原稿の先頭にある相対パスの `#+SETUPFILE: ./ルビ辞書.org` などを自動解決して隔離バッファへ引き継ぎます。
- 電子書籍ビルダー [my-ebook.el](https://github.com) と組み合わせれば、同じ原稿から「美しい縦書き/横書き PDF」と「`<ruby>` タグ付きの Web ページ」を完全ワンソースで同時に生み出せます 📚🌐

🖥️ **ワンコマンドのローカルプレビューサーバー統合**
- わざわざターミナルを開いて `zola serve` を叩く必要はありません。
- `M-x masaistudio-site-generator/preview` でサーバー起動からブラウザ表示まで一発、`preview-stop` でスマートに停止できます 🚦

---

# 🏗️ 仕組みとディレクトリ構成 / Architecture

```text
  【あなたの執筆環境（一切汚さない）】
  ├── org-roam/
  │   ├── CODE_公開コンテンツ管理.org  🗺️ 【マスター目次】公開構成・日付・INCLUDE一覧
  │   └── MANUSCRIPT/
  │       ├── novel.org                ✍️ 【元原稿】純粋なOrg文書（Web用メタデータ不要）
  │       ├── novel_ルビ辞書.org       📖 【ルビ辞書】相対パス指定でも自動継承！
  │       └── figure.png               🖼️ 【元画像】元原稿と同じフォルダに置くだけ
  │
  │   ⚡ M-x masaistudio-site-generator ⚡
  ▼
  【Zola プロジェクト出力先（自動生成）】
  ~/repos/masaistudio/content/
  ├── games/
  │   ├── _index.md                    📂 カテゴリセクション（+++ TOML +++ 自動生成）
  │   └── soccer-dokkan/               📦 Page Bundle フォルダ
  │       ├── index.md                 📄 変換済み Markdown ＋ フロントマター
  │       └── figure.png               🖼️ 自動コピーされた同梱画像！
```

---

# ⚙️ インストールと設定 / Installation

1. `masaistudio-site-generator.el` をロードパスの通ったディレクトリ（例: `~/.emacs.d/user-lisp/`）に配置します。
2. `init.el`（または `init.org`）に以下を追記します。

```emacs-lisp
(require 'masaistudio-site-generator)

;; Zola サイトのルートディレクトリ
(setq masaistudio-site-generator/site-root "~/repos/masaistudio/")

;; 構造化目次ファイル（公開コンテンツ管理Org）のパス
;; （nil のままなら、現在開いている Org バッファを目次としてビルドします）
(setq masaistudio-site-generator/sitemap-file
      "~/Dropbox/Org/org-roam/CODE_MasaiStudio_公開コンテンツ管理.org")
```
# 📦 依存関係 / Dependencies

- **Emacs Lisp パッケージ**: 外部の 3rd パーティー製パッケージへの依存はありません（Emacs 28.1 以降に標準付属の `org`, `ox-md`, `cl-lib`, `seq` のみで動作します）。
- **外部ツール**: 静的サイトの生成・プレビュー用に [Zola](https://getzola.org) がインストールされている必要があります。
- **任意連携プラグイン**: ルビ記法 `{{{r(...)}}}` を全ファイルで展開したい場合は、共通ルビプラグイン [chi-ruby-plugin.el](https://github.com) との併用をおすすめします。

---

# 📖 ルビ機能（`{{{r(...)}}}`）を使う場合の設定

本パッケージには初期セットアップ自動生成コマンド（`initialize`）がないため、ルビ記法 `{{{r(親文字_よみ)}}}` を利用する場合は次のいずれかの方法を選択してください。

### 方法A：共通プラグイン `chi-ruby-plugin.el` を導入する（推奨）
[chi-ruby-plugin.el](https://github.com) を導入しておくと、`#+SETUPFILE:` を書いていない単発記事でも自動的に `{{{r(...)}}}` が有効になり、未登録単語も `親文字(よみ)` へ安全にフォールバックします。

### 方法B：同梱テンプレート `msg-setup-template.org` を使う（プラグインなし簡易運用）
プラグインを導入せず単体で動かしたい場合は、リポジトリ同梱の `msg-setup-template.org` を元原稿の先頭で `#+SETUPFILE:` として読み込んでください（簡易フォールバックとして `親文字(よみ)` 形式で出力されます。HTML の `<ruby>` タグやルビ辞書連携を使いたい場合は方法Aのプラグインを導入してください）。

---

# 🚀 使い方 / Usage

## 1. 構造化目次ファイル（サイトマップOrg）を書く 🗺️

見出しに `:EXPORT_FILE_NAME:` プロパティを付け、直下に `#+INCLUDE:`（または直接本文）を書きます。末尾が `_index` ならカテゴリセクションとして、それ以外なら記事ページとして出力されます。

```org
* 🎮 Games（ゲーム・ルールブック）
:PROPERTIES:
:EXPORT_FILE_NAME: games/_index
:EXPORT_SORT_BY: update_date
:EXPORT_DESCRIPTION: 自作ゲームや公式ルールブックの一覧
:END:

** “サッカーどっかん”ルール・ブック
:PROPERTIES:
:EXPORT_FILE_NAME: games/soccer-dokkan-rulebook
:EXPORT_DATE: 2026-11-20
:EXPORT_UPDATED: 2026-12-11
:EXPORT_TEMPLATE: rulebook.html
:EXPORT_DESCRIPTION: 1980年代に遊ばれていた屋外スポーツの公式ルールブック
:END:
#+INCLUDE: "~/org-roam/MANUSCRIPT/soccer-dokkan.org::*本編見出し"
```

## 2. サイトを一括ビルドする 🔨

Emacs 上で以下のコマンドを実行するだけです（どちらでも同じ動作をします）。

- `M-x masaistudio-site-generator`（または `M-x masaistudio-site-generator/build`）

## 3. ローカルブラウザでプレビューする 👀

- `M-x masaistudio-site-generator/preview` ： `zola serve` をバックグラウンド起動し、ブラウザで `http://127.0.0.1:1111` を開きます。
- `M-x masaistudio-site-generator/preview-stop` ： 起動中のプレビューサーバーを停止します。

---

# 🕹️ コマンド一覧 / Commands

- `masaistudio-site-generator`（エイリアス） / `masaistudio-site-generator/build`
  - 構造化目次ファイルからサイト全体のコンテンツ・フロントマター・画像を自動生成します。
- `masaistudio-site-generator/preview`
  - ローカルプレビューサーバーを起動し、デフォルトブラウザで開きます。
- `masaistudio-site-generator/preview-stop`
  - バックグラウンドで動いているプレビューサーバーを停止します。

---

# 🗺️ ロードマップ / Roadmap

- [X] **v0.1.0-alpha**: 構造化目次ファイルからの Zola 一括ビルド、相対パス `#+SETUPFILE:` 自動継承、Page Bundle 画像自動同梱、`[[id:...]]` 内部リンク解決、ローカルプレビュー統合の基本実装。
- [ ] **差分ビルド（Incremental Build）対応**: 更新日時やハッシュを比較し、変更があった記事だけを再生成して大規模サイトでも爆速ビルドを実現。
- [ ] **削除記事の自動クリーンアップ**: 目次ファイルから削除・`:noexport:` 化された古い出力フォルダを安全に掃除するオプション。
- [ ] **マルチバックエンド対応（`org-publish` 等）**: Zola 以外の静的サイトジェネレーターや純粋な HTML 出力への対応。
- [ ] **Markdown（`README.md`）ダイレクト取り込みの強化**: 外部リポジトリの Markdown ドキュメントもアンカーやテンプレート構文を自動正規化してシームレスに取り込める機能。
- [ ] **Org-Publishへの対応**

---

# 📄 ライセンス / License

GNU General Public License v3.0 (GPL-3.0)
