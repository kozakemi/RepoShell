<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="assets/banner-ja-light.png?v=0.2.0">
    <img src="assets/banner-ja.png?v=0.2.0" alt="RepoShell — iPhone と iPad のためのネイティブ Git と常駐オフライン Linux シェル" width="100%">
  </picture>
</p>

<p align="center">
  <img alt="バージョン 0.2.0" src="https://img.shields.io/badge/version-0.2.0-248288?style=for-the-badge">
  <img alt="ライセンス GPLv3" src="https://img.shields.io/badge/license-GPLv3-15545A?style=for-the-badge">
  <img alt="対応プラットフォーム iOS 17 以降" src="https://img.shields.io/badge/platform-iOS%2017%2B-248288?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="Xcode 26 / 27" src="https://img.shields.io/badge/Xcode-26%20%2F%2027-15545A?style=for-the-badge&logo=xcode&logoColor=white">
</p>

<p align="center"><a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a> · 日本語</p>

<h1 align="center">RepoShell</h1>

**1 つのリポジトリ、2 つのモード。** RepoShell は、常駐型のオフライン Linux シェルを内蔵した iPhone / iPad 向けのネイティブ Git クライアントです。SwiftUI で差分を確認し、ファイルをステージしてコミット。その後、同じワークツリーを Git・Vim・nano が使える実際の PTY で開けます。どちらのモードも同じリポジトリを共有し、互いに処理を譲り合います。

<p align="center">
  <a href="#ギャラリー"><kbd>ギャラリー</kbd></a>&nbsp;
  <a href="#機能"><kbd>機能</kbd></a>&nbsp;
  <a href="#ダウンロード"><kbd>ダウンロード</kbd></a>&nbsp;
  <a href="#インストール"><kbd>インストール</kbd></a>&nbsp;
  <a href="#使い方"><kbd>使い方</kbd></a>&nbsp;
  <a href="#パフォーマンス"><kbd>パフォーマンス</kbd></a>&nbsp;
  <a href="#コミュニティ"><kbd>コミュニティ</kbd></a>&nbsp;
  <a href="#ライセンス"><kbd>ライセンス</kbd></a>
</p>

<p align="center">
  <strong>ソースからビルド</strong> · iOS 17+ · Xcode 26 / 27 · <a href="#インストール">3 ステップで開始 →</a>
  <br>
  <small>iOS 17 シミュレータで File Provider の登録が拒否された場合は、「ファイル」→「この iPhone 内」→ RepoShell → repositories を開いてください。</small>
</p>

## ギャラリー

| iPhone 16 Pro · ステージとコミット | iPhone 16 Pro · ワークツリーの差分 |
| --- | --- |
| <img src="docs/images/readme/iphone-status.png" width="300" alt="iPhone の RepoShell 0.2.0 ステータス画面。ブランチ切替ピル、明示的なステージボタン、件数表示、すべてステージしてコミットを表示"> | <img src="docs/images/readme/iphone-diff.png" width="300" alt="iPhone の RepoShell 0.2.0 ワークツリー差分。半透明のセマンティック背景色、折りたたまれたヘッダー、ツールバーのステージボタンを表示"> |

**iPhone 16 Pro · ファイルアイコンとパンくずナビゲーション。** 拡張子別のファイルアイコン、Git ステータスバッジ、先頭と末尾を優先表示する左揃えのクリック可能なパンくずリスト。

| ファイル一覧とステータスバッジ | サブディレクトリのパンくず表示 |
| --- | --- |
| <img src="docs/images/readme/iphone-file-actions.png" width="300" alt="ブランチ切替ピル、ファイル種別アイコン、Git ステータスバッジを備えたファイル一覧"> | <img src="docs/images/readme/iphone-file-paste.png" width="300" alt="クリック可能な左揃えパンくずリストと変更バッジを備えたサブディレクトリ画面"> |

**iPad Pro 13 インチ · 行単位の blame。** リポジトリのサイドバー、行番号、選択した行のコミットを 1 画面に表示します。

<p align="center">
  <img src="docs/images/readme/ipad-blame.png" width="860" alt="iPad Pro 横向きの RepoShell blame 画面。ファイル、行番号、作者、選択行のコミットを表示">
</p>

**iPhone Duo · リポジトリ一覧と Markdown プレビュー。** ホーム画面からリポジトリを閲覧し、表・タスクリスト・脚注を含む Markdown をそのまま読めます。

| iPhone Duo · リポジトリ | iPhone Duo · Markdown プレビュー |
| --- | --- |
| <img src="docs/images/readme/duo-repo.png" width="380" alt="iPhone Duo の RepoShell ホーム画面。ブランチ、同期状態、検索欄を含むリポジトリ一覧"> | <img src="docs/images/readme/duo-markdown.png" width="380" alt="iPhone Duo の RepoShell で Markdown のルートガイドをプレビュー。表、タスクリスト、ファイル操作を表示"> |

実行中のアプリとローカルのサンプルリポジトリから取得した画面です。iPhone 16 Pro（iOS 27.2）、iPhone Duo（iOS 27.1）、iPad Pro 13 インチ M4（iPadOS 18.0）のシミュレータで撮影しました。アプリ本体の UI は英語と簡体字中国語に対応しています。アプリは iOS / iPadOS 17.0 以降に対応しています。

## 機能

<table align="center">
<tr>
  <td width="50%" valign="top"><strong>タッチ操作のためのネイティブ Git。</strong><br>HTTPS または SSH でクローンし、ローカルリポジトリを作成するか、履歴と未コミットの変更を保ったまま既存リポジトリをコピーして取り込めます。ステージ済みとワークツリーの差分を確認し、ファイル単位でステージ・ステージ解除して、ステータス画面からコミットできます。</td>
  <td width="50%" valign="top"><strong>同じワークツリー上の本物のシェル。</strong><br>ANSI 出力、Ctrl-C、ウィンドウサイズ変更に対応した PTY を開けます。リポジトリは <code>/shared</code> にマウントされ、Git・Vim・nano はオフラインで動作します。ネイティブ Git の処理中はシェルが待機し、戻るとセッションが再開します。</td>
</tr>
<tr>
  <td width="50%" valign="top"><strong>問いかけられる履歴。</strong><br>コミットを検索し、任意の 2 リビジョンを比較。ファイル履歴をたどり、行単位の blame を読めます。マージ・リベース・チェリーピックの競合は両方の内容を並べて確認できます。</td>
  <td width="50%" valign="top"><strong>日常の Git をひととおり。</strong><br>ブランチ、タグ、スタッシュ、サブモジュールを管理。Git LFS ファイルと進捗表示にも対応します。再接続後に fetch / pull / push でき、保存済みの認証情報はキーチェーンに保管されます。</td>
</tr>
<tr>
  <td width="50%" valign="top"><strong>その場で何でも確認。</strong><br>Markdown はソースとレンダリング表示を切り替えられ、表・タスクリスト・脚注に対応。行番号付きテキストとファイル内検索、画像・PDF・Office・iWork・音声・動画のプレビュー、ZIP の一覧表示も使えます。</td>
  <td width="50%" valign="top"><strong>自分のアカウントと鍵。</strong><br>GitHub Device Flow、複数の GitLab アカウント、SSH 鍵のインポートに対応。ホスト鍵は初回接続時に信頼し、鍵が変わった場合は拒否します。</td>
</tr>
</table>

## ひと目でわかる

| 項目 | 内容 |
| --- | --- |
| **プラットフォーム** | iPhone と iPad · iOS / iPadOS 17.0 以降 |
| **構成** | SwiftUI、libgit2 1.8.7、libssh2 1.11.1、OpenSSL 3.5.9 |
| **シェル** | iSH ベースの Linux ランタイム。Git・Vim・nano を含み、ワークツリーは `/shared` にマウント |
| **言語** | アプリ UI は英語と簡体字中国語。README は英語・簡体字中国語・日本語 |
| **配布** | ソースビルドと未署名 IPA |
| **ライセンス** | GPLv3 |

## ダウンロード

GitHub Releases から未署名の IPA をダウンロードするか、ソースからビルドできます。実機にインストールするには署名が必要です。

| 方法 | 得られるもの | 開始方法 |
| --- | --- | --- |
| **リリース IPA** | 未署名の `RepoShell.ipa` | [IPA をダウンロード](https://github.com/kozakemi/RepoShell/releases/latest/download/RepoShell.ipa) · [リリースノート](https://github.com/kozakemi/RepoShell/releases/latest) |
| **ソースビルド** | Xcode で実行・デバッグできるアプリ | [インストール](#インストール) |
| **未署名 IPA** | `build/RepoShell.ipa`。自分の証明書とプロビジョニングプロファイルで署名 | `./scripts/build-ipa.sh` |
| **CI 成果物** | macOS のビルドワークフローが出力する `RepoShell-unsigned-ipa` | [`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml) |

## インストール

**必要なもの**

- Apple Silicon Mac と **Xcode 26 または 27**
- **iOS / iPadOS 17.0 以降**のシミュレータ、または署名済みの実機
- リポジトリのチェック用に `python3`

**ビルドと実行**

```sh
open RepoShell.xcodeproj
```

`RepoShell` スキームを選び、シミュレータまたは署名済みの実機で実行します。初回ビルドではチェックサム付きのターミナルランタイムをダウンロードし、以降はローカルキャッシュを使います。

**未署名 IPA**

```sh
./scripts/build-ipa.sh
```

`build/RepoShell.ipa` を出力します。実機にインストールする前に署名が必要です。ランタイムのキャッシュが揃っていれば、ビルドにネットワークは不要です。

**チェック**

```sh
./scripts/test.sh                 # 承認済み iPhone でシミュレータのテストを実行
sh scripts/test-host-policies.sh  # macOS のキャッシュ・認証情報・SSH 信頼
python3 scripts/check-localizations.py
```

ランタイムと依存関係のソース：[ターミナルランタイム](Vendor/IshRuntime/README.md) · [Git ライブラリ](Vendor/git-sources/README.md)。リリース手順は [PUBLISHING.md](PUBLISHING.md) にあります。

## 使い方

1. **リポジトリを追加。** HTTPS / SSH でクローンするか、ローカルリポジトリを作成、または既存リポジトリをコピーして取り込みます。取り込みでは履歴と未コミットの状態を保持し、元のリポジトリには触れません。
2. **確認してコミット。** 「ファイル」「履歴」「ステータス」タブで変更を確認し、色付きの差分を開き、ファイル単位でステージして、コミット・fetch・pull・push を行います。
3. **コンソールを開く。** 初回選択時にシェルが起動します。`/shared` はワークツリーを指し、シェル実行中はネイティブ Git とファイル操作が待機。戻るとセッションが再開します。
4. **必要ならリセット。** 設定 → ターミナル環境をリセットすると、次回起動用のきれいなランタイムを用意します。リポジトリ、リンク済みフォルダ、コミット、保存済み認証情報は保持されます。
5. **オフラインで使う。** ローカルの Git 操作と内蔵シェルはネットワークなしで動作します。リモートの fetch / pull / push は再接続後に行えます。

## パフォーマンス

テストスイートはリポジトリに含まれ、プッシュのたびに実行されます。

| エビデンス | 現在の値 |
| --- | --- |
| ユニットテスト | `RepoShellTests/` に 416 個のテストメソッド |
| UI テスト | `RepoShellUITests/` に 34 個のジェスチャ・レイアウトテストメソッド |
| ホストポリシー回帰 | キャッシュ・認証情報・SSH 信頼の 11 項目 |
| CI | `.github/workflows/build-ipa.yml` が macOS で未署名 IPA をビルドし、チェックを実行 |
| 最後の完全検証 | 2026-11-17 — 362 個のユニットテストと 2 個の UI ジェスチャテストが iPhone 16 Pro（iOS 18.6）と iPhone Duo（iOS 27.2）で通過。ホストポリシー回帰は 11/11 通過 |

この記録の後にテストが追加されています。通過数を引用する前に `./scripts/test.sh` を実行してください。測定方法・範囲・未測定項目は [BENCHMARK.md](BENCHMARK.md) にあります。シミュレータの確認は、実機やサードパーティ製ファイルプロバイダの受け入れテストの代わりにはなりません。

## 既知の制限

- **SSH 鍵はインポートのみ**で、生成・エクスポートには対応しません。ホスト鍵は初回接続時に信頼し、known_hosts の管理画面はありません。鍵が変わると拒否されます。
- **Git LFS** はポインタのダウンロード / チェックアウト、clean / upload、進捗表示に対応しますが、ロック、レジューム可能な転送、ディスクへのダウンロードバッファリングには対応しません。
- **プレビュー**のテキスト上限は 256 KiB、ファイル上限は 32 MiB です。暗号化 PDF は解除せず、SVG と HTML はソースのまま、ZIP は展開せず、GIF は先頭フレームのみ表示します。
- **Git の範囲。** インタラクティブリベースとカスタムマージドライバには対応しません。256 KB を超えるファイルは差分ではバイナリとして扱います。
- **非公式クライアント。** ビルドを配布する前に、プロジェクト名・アイコン・商標の使用権を確認してください。

## コミュニティ

- **不具合・要望：** リポジトリの GitHub Issues に、バージョン、端末、再現手順、機密情報を除いたサンプルリポジトリを添えて投稿してください。
- **コントリビュート：** ビルド・テスト・PR のルールは [CONTRIBUTING.md](CONTRIBUTING.md)、変更履歴は [CHANGELOG.md](CHANGELOG.md) にあります。
- **プロジェクトサイト** · [RepoShell GitHub Pages](https://kozakemi.github.io/RepoShell/)

## ライセンス

[GNU General Public License v3.0](LICENSE)。RepoShell は独立したアプリです。名称、アイコン、バンドル識別子、データモデルはこのプロジェクト独自のもので、他のクライアントからデータが自動的に移行されることはありません。

<p align="center">
  <sub>RepoShell 0.2.0 · iPhone + iPad · ネイティブ Git とオフライン Linux シェル</sub>
</p>
