/* RepoShell showcase — English lives in the HTML; these are the zh/ja packs. */
window.REPOSHELL_I18N = {
  meta: {
    en: {
      title: 'RepoShell — Native Git and an offline Linux shell for iPhone and iPad',
      description: 'RepoShell is a native Git client for iPhone and iPad with a persistent offline Linux shell. Review diffs, stage and commit in SwiftUI, then continue in a real PTY with Git, Vim and nano.',
      ogTitle: 'RepoShell — One repo. Two modes.',
      ogDescription: 'Native Git and a persistent offline Linux shell in one iPhone and iPad app.'
    },
    zh: {
      title: 'RepoShell — iPhone 与 iPad 上的原生 Git 与离线 Linux 终端',
      description: 'RepoShell 是面向 iPhone 和 iPad 的原生 Git 客户端，内置常驻的离线 Linux Shell。在 SwiftUI 中查看差异、暂存并提交，然后在真实 PTY 中用 Git、Vim 和 nano 继续工作。',
      ogTitle: 'RepoShell — 一个仓库，两种模式',
      ogDescription: '把原生 Git 与常驻离线 Linux Shell 放进同一个 iPhone 和 iPad 应用。'
    },
    ja: {
      title: 'RepoShell — iPhone と iPad のネイティブ Git とオフライン Linux シェル',
      description: 'RepoShell は、常駐型オフライン Linux シェルを内蔵した iPhone / iPad 向けネイティブ Git クライアントです。SwiftUI で差分を確認してステージ・コミットし、同じワークツリーを実際の PTY で Git・Vim・nano とともに開けます。',
      ogTitle: 'RepoShell — 1 つのリポジトリ、2 つのモード',
      ogDescription: 'ネイティブ Git と常駐オフライン Linux シェルを、1 つの iPhone / iPad アプリに。'
    }
  },
  en: {
    'a11y.skip': 'Skip to content',
    'a11y.home': 'RepoShell home',
    'a11y.primary': 'Primary',
    'a11y.footer': 'Footer',
    'a11y.language': 'Language',
    'a11y.themeToLight': 'Switch to light theme',
    'a11y.themeToDark': 'Switch to dark theme',
    'a11y.menuOpen': 'Open navigation',
    'a11y.menuClose': 'Close navigation',
    'install.copy': 'Copy command'
  },
  zh: {
    'a11y.skip': '跳到正文',
    'a11y.home': 'RepoShell 首页',
    'a11y.primary': '主导航',
    'a11y.footer': '页脚导航',
    'a11y.language': '语言',
    'a11y.themeToLight': '切换到亮色主题',
    'a11y.themeToDark': '切换到深色主题',
    'a11y.menuOpen': '打开导航',
    'a11y.menuClose': '关闭导航',
    'nav.features': '功能',
    'nav.modes': '双模式',
    'nav.gallery': '界面',
    'nav.install': '安装',
    'nav.evidence': '证据',
    'nav.limits': '限制',
    'nav.github': 'GitHub',
    'hero.h1a': '一个仓库。',
    'hero.h1b': '两种模式。',
    'hero.lede': 'RepoShell 是一款<strong>原生 Git 客户端</strong>，内置<strong>常驻的离线 Linux Shell</strong>。在 SwiftUI 中查看差异、暂存文件并提交，然后在真实 PTY 中用 Git、Vim 和 nano 打开同一个工作区。',
    'hero.build': '从源码构建',
    'hero.gallery': '查看界面',
    'hero.statTests': '个单元测试',
    'hero.statPlatforms': '个平台，一个应用',
    'hero.statOffline': '离线',
    'hero.statOfflineSub': '本地 Git + Shell',
    'ticker.git': '原生 Git',
    'ticker.pty': '真实 PTY',
    'ticker.shell': '离线 Shell',
    'ticker.shared': '/shared 工作区',
    'ticker.blame': '历史与追溯',
    'ticker.lfs': 'Git LFS',
    'ticker.markdown': 'Markdown 预览',
    'ticker.ssh': 'SSH 与钥匙串',
    'features.kicker': '一个工作区，全部所需',
    'features.title': '原生体验的 Git。<br>真实可用的 Shell。',
    'features.sub': '触控优先的审阅流程和你熟悉的命令行不必二选一。两种模式读取同一个仓库、运行在同一台设备上，并且可以离线使用。',
    'features.card1.title': '为触控而生的原生 Git',
    'features.card1.body': '通过 HTTPS 或 SSH 克隆、新建仓库，或导入保留历史的仓库。查看暂存区与工作区差异，逐文件暂存，并在「状态」页提交。',
    'features.card2.title': '同一工作区里的真实 Shell',
    'features.card2.body': '打开支持 ANSI、Ctrl-C 和窗口缩放的 PTY。仓库挂载在 <code>/shared</code>；Git、Vim 和 nano 已内置并可离线运行。',
    'features.card3.title': '可以追问的历史',
    'features.card3.body': '搜索提交、比较两个版本、查看文件历史并逐行追溯。合并、变基和拣选冲突会同时展示双方内容。',
    'features.card4.title': '日常 Git 全都在',
    'features.card4.body': '分支、标签、暂存记录、子模块和 Git LFS，带实时进度。联网后抓取、拉取和推送；凭据保存在钥匙串。',
    'features.card5.title': '就地查看任何文件',
    'features.card5.body': 'Markdown 源码与渲染预览，支持表格和任务列表。行号、文件内搜索、PDF、Office、iWork、音频、视频和 ZIP 列表。',
    'features.card6.title': '你的账号，你的密钥',
    'features.card6.body': 'GitHub Device Flow、多个 GitLab 账户和 SSH 密钥导入。主机密钥采用首次信任；密钥变化会被拒绝。',
    'modes.kicker': '两种模式，一个工作区',
    'modes.title': '切换模式，<br>不换仓库。',
    'modes.body': 'RepoShell 围绕活动 Shell 协调访问。命令运行时原生 Git 和「文件」App 会暂停；返回 SwiftUI 时 Shell 会话暂停，回来时从原处继续。',
    'modes.item1': '<strong>同一批文件，同一个索引。</strong> 在「状态」页提交，然后在终端里用 <code>git log</code> 验证。',
    'modes.item2': '<strong>默认离线。</strong> Linux 运行时和本地 Git 操作无需网络；远程操作等待连接。',
    'modes.item3': '<strong>可重置的环境。</strong> 重建内置 Linux 运行时，不影响仓库或已保存凭据。',
    'modes.cta': '查看两种模式',
    'modes.terminalAria': '终端会话：在 RepoShell 仓库中执行 git status，然后用 vim 打开 /shared 下的文件',
    'gallery.kicker': '运行中的应用',
    'gallery.title': '小屏幕，大工作区。',
    'gallery.sub': '截图来自运行中的应用和本地示例仓库，设备为 iPhone 16 Pro、iPhone Duo 和 iPad Pro 13 英寸模拟器。应用界面支持英文和简体中文，应用支持 iOS 17.0 及以上。',
    'gallery.ipad': '<strong>iPad Pro 13 英寸</strong> · 带仓库侧栏的逐行追溯',
    'gallery.diff': '<strong>工作区差异</strong> · 逐文件暂存',
    'gallery.markdown': '<strong>Markdown 预览</strong> · 表格、任务和脚注',
    'gallery.files': '<strong>文件操作</strong> · 复制、移动、重命名与删除',
    'alt.galleryFiles': '代码仓文件列表的操作菜单，提供复制、剪切、重命名和删除。',
    'gallery.repo': '<strong>仓库浏览器</strong> · 文件夹与文件',
    'gallery.status': '<strong>暂存与提交</strong> · 单行摘要',
    'alt.hero': 'iPhone 上的 RepoShell 状态页：已暂存和未暂存文件、单行摘要和提交输入框。',
    'alt.galleryIpad': 'iPad Pro 横屏下的 RepoShell：仓库侧栏、带行号的 README 和所选行对应的提交。',
    'alt.galleryDiff': 'iPhone 上 Routes.txt 的彩色工作区差异，显示删除和新增行。',
    'alt.galleryMarkdown': 'iPhone Duo 上渲染后的 Markdown 路线指南，包含表格、任务列表和文件操作。',
    'alt.galleryRepo': 'iPhone Duo 上的 RepoShell 仓库浏览器，列出主分支上的文件夹和文件。',
    'alt.galleryStatus': 'iPhone 上的 RepoShell「状态」页，显示已暂存与未暂存修改和提交输入框。',
    'alt.ctaIcon': 'RepoShell 应用图标：青绿色底上的白色 Git 分支和提示符。',
    'install.kicker': '下载',
    'install.release': '下载未签名 IPA',
    'install.title': '从源码构建。',
    'install.sub': 'RepoShell 以源码形式构建。两条路径：在 Xcode 中运行，或构建未签名 IPA 后自行签名。',
    'install.req1': 'iOS / iPadOS 17.0+',
    'install.req2': 'Xcode 26 或 27',
    'install.req3': 'Apple Silicon Mac',
    'install.req4': 'GPLv3',
    'install.step1.title': '打开项目',
    'install.step1.body': '选择 <code>RepoShell</code> scheme，在 iOS 17+ 模拟器或已签名设备上运行。首次构建会下载带校验值的终端运行时产物。',
    'install.step2.title': '构建未签名 IPA',
    'install.step2.body': '写入 <code>build/RepoShell.ipa</code>。安装到真机前，用自己的证书和描述文件签名。',
    'install.step3.title': '运行检查',
    'install.step3.body': '模拟器套件、macOS 主机策略回归和本地化覆盖都可从命令行运行，也会在每次推送时由 CI 执行。',
    'install.copy': '复制命令',
    'install.note': '<strong>模拟器构建无需账号。</strong> 首次构建会拉取固定版本的终端运行时；后续构建复用本地缓存并可离线进行。',
    'evidence.kicker': '证据，而不是形容词',
    'evidence.title': '在关键处验证。',
    'evidence.sub': '测试套件已入库，每次推送都会运行。以下数字来自工作树和最近一次完整验证，不是营销数据。',
    'evidence.statUnit': 'RepoShellTests 中的单元测试方法',
    'evidence.statUI': 'UI 手势与布局方法',
    'evidence.statHost': '主机策略回归',
    'evidence.statSims': '上次完整验证的模拟器',
    'evidence.quote': '<strong>最近一次完整验证 · 2026-11-17</strong> 362 个单元测试和 2 个 UI 手势测试在 iPhone 16 Pro（iOS 18.6）与 iPhone Duo（iOS 27.2）上通过，无失败或跳过。主机策略回归 11/11 通过。此后测试数量有增加；引用通过数前请先运行 <code>./scripts/test.sh</code>。<cite>模拟器检查不能替代真机或第三方文件提供器的验收。</cite>',
    'evidence.checksTitle': '每次推送',
    'evidence.check1': '在 macOS 上构建未签名 IPA',
    'evidence.check2': '模拟器测试套件',
    'evidence.check3': '缓存、凭据与 SSH 信任路径',
    'evidence.check4': '本地化覆盖',
    'limits.kicker': '需要知道',
    'limits.title': '它不做什么。',
    'limits.sub': 'RepoShell 对自己的边界很坦诚。完整列表在 README 中；下面三项是最可能遇到的边界。',
    'limits.card1.title': 'Git 范围',
    'limits.card1.body': '不支持交互式变基和自定义合并驱动；超过 256 KB 的文件在差异中按二进制处理。',
    'limits.card2.title': 'LFS 与 SSH 的边界',
    'limits.card2.body': '未实现 Git LFS 锁定和断点续传。SSH 密钥只支持导入，主机密钥采用首次信任。',
    'limits.card3.title': '预览预算',
    'limits.card3.body': '文本预览上限 256 KiB，文件上限 32 MiB。加密 PDF 不会解锁，ZIP 不会解压，GIF 只显示第一帧。',
    'cta.kicker': '准备好了',
    'cta.title': '把仓库带到终端。',
    'cta.sub': '一个应用，一个工作区，无需云端往返。三步从源码构建 RepoShell。',
    'cta.install': '安装选项',
    'cta.features': '探索功能',
    'footer.tagline': '面向 iPhone 和 iPad 的原生 Git 与离线 Linux Shell。',
    'footer.features': '功能',
    'footer.gallery': '界面',
    'footer.install': '安装',
    'footer.evidence': '证据',
    'footer.limits': '限制',
    'footer.github': '在 GitHub 上查看源码',
    'footer.built': '使用 SwiftUI、libgit2 和 iSH 运行时构建。'
  },
  ja: {
    'a11y.skip': '本文へスキップ',
    'a11y.home': 'RepoShell ホーム',
    'a11y.primary': 'メインナビゲーション',
    'a11y.footer': 'フッターナビゲーション',
    'a11y.language': '言語',
    'a11y.themeToLight': 'ライトテーマに切り替え',
    'a11y.themeToDark': 'ダークテーマに切り替え',
    'a11y.menuOpen': 'ナビゲーションを開く',
    'a11y.menuClose': 'ナビゲーションを閉じる',
    'nav.features': '機能',
    'nav.modes': '2 つのモード',
    'nav.gallery': 'ギャラリー',
    'nav.install': 'インストール',
    'nav.evidence': 'エビデンス',
    'nav.limits': '制限',
    'nav.github': 'GitHub',
    'hero.h1a': '1 つのリポジトリ。',
    'hero.h1b': '2 つのモード。',
    'hero.lede': 'RepoShell は、<strong>常駐型オフライン Linux シェル</strong>を内蔵した<strong>ネイティブ Git クライアント</strong>です。SwiftUI で差分を確認し、ファイルをステージしてコミット。その後、同じワークツリーを Git・Vim・nano が使える実際の PTY で開けます。',
    'hero.build': 'ソースからビルド',
    'hero.gallery': '画面を見る',
    'hero.statTests': 'ユニットテスト',
    'hero.statPlatforms': 'プラットフォーム、1 つのアプリ',
    'hero.statOffline': 'オフライン',
    'hero.statOfflineSub': 'ローカル Git + シェル',
    'ticker.git': 'ネイティブ Git',
    'ticker.pty': '本物の PTY',
    'ticker.shell': 'オフラインシェル',
    'ticker.shared': '/shared ワークツリー',
    'ticker.blame': '履歴と blame',
    'ticker.lfs': 'Git LFS',
    'ticker.markdown': 'Markdown プレビュー',
    'ticker.ssh': 'SSH とキーチェーン',
    'features.kicker': 'すべてを 1 つのワークスペースに',
    'features.title': 'ネイティブな Git。<br>本物のシェル。',
    'features.sub': 'タッチ優先のレビューと、使い慣れたコマンドラインを妥協なく。どちらのモードも同じリポジトリ、同じデバイス上で、オフラインでも動きます。',
    'features.card1.title': 'タッチのためのネイティブ Git',
    'features.card1.body': 'HTTPS または SSH でクローンし、リポジトリを作成。履歴を保ったまま既存のリポジトリを取り込めます。ステージ済みとワークツリーの差分を確認し、ファイル単位でステージしてステータス画面からコミット。',
    'features.card2.title': '同じワークツリー上の本物のシェル',
    'features.card2.body': 'ANSI 出力、Ctrl-C、ウィンドウサイズ変更に対応した PTY を開けます。リポジトリは <code>/shared</code> にマウントされ、Git・Vim・nano は同梱されてオフラインで動作します。',
    'features.card3.title': '問いかけられる履歴',
    'features.card3.body': 'コミットを検索し、2 つのリビジョンを比較。ファイル履歴をたどり、行単位の blame を読めます。マージ・リベース・チェリーピックの競合は両方の内容を表示します。',
    'features.card4.title': '日常の Git をすべて',
    'features.card4.body': 'ブランチ、タグ、スタッシュ、サブモジュール、Git LFS の進捗表示。再接続後に fetch / pull / push でき、認証情報はキーチェーンに保存されます。',
    'features.card5.title': 'その場で何でも確認',
    'features.card5.body': 'Markdown のソースとレンダリング表示、表とタスクリスト。行番号、ファイル内検索、PDF・Office・iWork・音声・動画・ZIP の一覧。',
    'features.card6.title': '自分のアカウントと鍵',
    'features.card6.body': 'GitHub Device Flow、複数の GitLab アカウント、SSH 鍵のインポート。ホスト鍵は初回接続時に信頼し、変更された鍵は拒否します。',
    'modes.kicker': '2 つのモード、1 つのワークツリー',
    'modes.title': 'モードを変えても、<br>リポジトリはそのまま。',
    'modes.body': 'RepoShell は実行中のシェルを中心にアクセスを調整します。コマンドの実行中はネイティブ Git と「ファイル」App が待機し、SwiftUI に戻るとシェルセッションが待機。再び開くと続きから再開します。',
    'modes.item1': '<strong>同じファイル、同じインデックス。</strong> ステータス画面でコミットし、コンソールの <code>git log</code> で確認できます。',
    'modes.item2': '<strong>デフォルトでオフライン。</strong> Linux ランタイムとローカルの Git 操作にネットワークは不要。リモート操作は接続を待ちます。',
    'modes.item3': '<strong>リセットできる環境。</strong> リポジトリや保存済み認証情報に触れずに、同梱の Linux ランタイムを再構築できます。',
    'modes.cta': '両方のモードを見る',
    'modes.terminalAria': 'ターミナルセッション：RepoShell のリポジトリで git status を実行し、vim で /shared 配下のファイルを開く',
    'gallery.kicker': '動作中のアプリ',
    'gallery.title': '小さな画面に、大きなワークツリー。',
    'gallery.sub': '実行中のアプリとローカルのサンプルリポジトリから撮影。iPhone 16 Pro、iPhone Duo、iPad Pro 13 インチのシミュレータを使用しています。アプリの UI は英語と簡体字中国語、アプリは iOS 17.0 以降に対応しています。',
    'gallery.ipad': '<strong>iPad Pro 13 インチ</strong> · リポジトリサイドバー付きの行単位 blame',
    'gallery.diff': '<strong>ワークツリーの差分</strong> · ファイル単位でステージ',
    'gallery.markdown': '<strong>Markdown プレビュー</strong> · 表、タスク、脚注',
    'gallery.files': '<strong>ファイル操作</strong> · コピー、移動、名前変更、削除',
    'alt.galleryFiles': 'リポジトリのファイル操作メニュー。コピー、カット、名前変更、削除を表示。',
    'gallery.repo': '<strong>リポジトリブラウザ</strong> · フォルダとファイル',
    'gallery.status': '<strong>ステージとコミット</strong> · 1 行のサマリー',
    'alt.hero': 'iPhone の RepoShell ステータス画面。ステージ済み・未ステージのファイル、1 行のサマリー、コミット入力欄。',
    'alt.galleryIpad': 'iPad Pro 横向きの RepoShell。リポジトリサイドバー、行番号付き README、選択行のコミット。',
    'alt.galleryDiff': 'iPhone の Routes.txt のカラー付きワークツリー差分。削除行と追加行。',
    'alt.galleryMarkdown': 'iPhone Duo の Markdown ルートガイドのプレビュー。表、タスクリスト、ファイル操作。',
    'alt.galleryRepo': 'iPhone Duo の RepoShell リポジトリブラウザ。main ブランチのフォルダとファイル。',
    'alt.galleryStatus': 'iPhone の RepoShell ステータス画面。ステージ済み・未ステージの変更とコミット入力欄。',
    'alt.ctaIcon': 'RepoShell のアプリアイコン。ティール色の背景に白い Git ブランチとプロンプト。',
    'install.kicker': 'ダウンロード',
    'install.release': '未署名 IPA をダウンロード',
    'install.title': 'ソースからビルド。',
    'install.sub': 'RepoShell はソースからビルドします。Xcode で実行するか、未署名 IPA をビルドして自分で署名するかの 2 通りです。',
    'install.req1': 'iOS / iPadOS 17.0+',
    'install.req2': 'Xcode 26 または 27',
    'install.req3': 'Apple Silicon Mac',
    'install.req4': 'GPLv3',
    'install.step1.title': 'プロジェクトを開く',
    'install.step1.body': '<code>RepoShell</code> スキームを選び、iOS 17+ のシミュレータまたは署名済みの実機で実行します。初回ビルドでチェックサム付きのターミナルランタイムを取得します。',
    'install.step2.title': '未署名 IPA をビルド',
    'install.step2.body': '<code>build/RepoShell.ipa</code> を出力します。実機にインストールする前に、自分の証明書とプロビジョニングプロファイルで署名してください。',
    'install.step3.title': 'チェックを実行',
    'install.step3.body': 'シミュレータのスイート、macOS のホストポリシー回帰、ローカライズ網羅性をコマンドラインから実行できます。CI でも毎回のプッシュで実行されます。',
    'install.copy': 'コマンドをコピー',
    'install.note': '<strong>シミュレータならアカウント不要。</strong> 初回ビルドで固定バージョンのターミナルランタイムを取得し、以降はローカルキャッシュを使ってオフラインでもビルドできます。',
    'evidence.kicker': '形容詞ではなくエビデンス',
    'evidence.title': '大事なところでテスト済み。',
    'evidence.sub': 'テストスイートはリポジトリに含まれ、プッシュのたびに実行されます。以下はワークツリーの数と最後の完全検証の記録で、マーケティングの数字ではありません。',
    'evidence.statUnit': 'RepoShellTests のユニットテストメソッド',
    'evidence.statUI': 'UI ジェスチャとレイアウトのメソッド',
    'evidence.statHost': 'ホストポリシー回帰',
    'evidence.statSims': '最後の完全検証のシミュレータ',
    'evidence.quote': '<strong>最後の完全検証 · 2026-11-17</strong> 362 個のユニットテストと 2 個の UI ジェスチャテストが iPhone 16 Pro（iOS 18.6）と iPhone Duo（iOS 27.2）で失敗・スキップなしに通過。ホストポリシー回帰は 11/11 通過。その後テストが追加されているため、通過数を引用する前に <code>./scripts/test.sh</code> を実行してください。<cite>シミュレータの確認は、実機やサードパーティ製ファイルプロバイダの受け入れテストの代わりにはなりません。</cite>',
    'evidence.checksTitle': 'プッシュのたびに',
    'evidence.check1': 'macOS で未署名 IPA をビルド',
    'evidence.check2': 'シミュレータのテストスイート',
    'evidence.check3': 'キャッシュ・認証情報・SSH 信頼の経路',
    'evidence.check4': 'ローカライズ網羅性',
    'limits.kicker': '知っておくべきこと',
    'limits.title': 'できないこと。',
    'limits.sub': 'RepoShell は自分の境界を正直に示します。完全なリストは README にあり、ここでは遭遇しやすい 3 つの境界を挙げます。',
    'limits.card1.title': 'Git の範囲',
    'limits.card1.body': 'インタラクティブリベースとカスタムマージドライバには対応せず、256 KB を超えるファイルは差分でバイナリとして扱います。',
    'limits.card2.title': 'LFS と SSH の境界',
    'limits.card2.body': 'Git LFS のロックとレジューム転送は未実装です。SSH 鍵はインポートのみで、ホスト鍵は初回接続時に信頼します。',
    'limits.card3.title': 'プレビューの上限',
    'limits.card3.body': 'テキストは 256 KiB、ファイルは 32 MiB まで。暗号化 PDF は解除せず、ZIP は展開せず、GIF は先頭フレームのみ表示します。',
    'cta.kicker': '準備はできています',
    'cta.title': 'リポジトリをターミナルへ。',
    'cta.sub': '1 つのアプリ、1 つのワークツリー、クラウドへの往復なし。3 ステップでソースからビルドできます。',
    'cta.install': 'インストール方法',
    'cta.features': '機能を見る',
    'footer.tagline': 'iPhone と iPad のためのネイティブ Git とオフライン Linux シェル。',
    'footer.features': '機能',
    'footer.gallery': 'ギャラリー',
    'footer.install': 'インストール',
    'footer.evidence': 'エビデンス',
    'footer.limits': '制限',
    'footer.github': 'GitHub でソースを見る',
    'footer.built': 'SwiftUI、libgit2、iSH ランタイムで構築。'
  }
};

(() => {
  const data = window.REPOSHELL_I18N
  if (!data) return

  const supported = ['en', 'zh', 'ja']
  const state = { lang: 'en' }
  const textNodes = Array.from(document.querySelectorAll('[data-i18n]'))
  const ariaNodes = Array.from(document.querySelectorAll('[data-i18n-aria]'))
  const altNodes = Array.from(document.querySelectorAll('[data-i18n-alt]'))
  const themeButton = document.getElementById('theme-toggle')
  const menuButton = document.getElementById('menu-toggle')

  textNodes.forEach((el) => { el.dataset.enHtml = el.innerHTML })
  altNodes.forEach((el) => { el.dataset.enAlt = el.alt })
  ariaNodes.forEach((el) => { el.dataset.enAria = el.getAttribute('aria-label') || '' })

  const t = (key) => {
    const pack = state.lang === 'en' ? data.en : data[state.lang]
    return (pack && pack[key]) || (data.en && data.en[key]) || ''
  }

  function setMetaContent(attribute, name, value) {
    const el = document.querySelector(`meta[${attribute}="${name}"]`)
    if (el) el.setAttribute('content', value)
  }

  function setMeta(lang) {
    const meta = data.meta[lang] || data.meta.en
    document.title = meta.title
    setMetaContent('name', 'description', meta.description)
    setMetaContent('property', 'og:title', meta.ogTitle)
    setMetaContent('property', 'og:description', meta.ogDescription)
    setMetaContent('name', 'twitter:title', meta.ogTitle)
    setMetaContent('name', 'twitter:description', meta.ogDescription)
  }

  function refreshA11y() {
    if (themeButton) {
      const label = t(document.documentElement.dataset.theme === 'light' ? 'a11y.themeToDark' : 'a11y.themeToLight')
      themeButton.setAttribute('aria-label', label)
      themeButton.setAttribute('title', label)
    }
    if (menuButton) {
      const label = t(menuButton.getAttribute('aria-expanded') === 'true' ? 'a11y.menuClose' : 'a11y.menuOpen')
      menuButton.setAttribute('aria-label', label)
      menuButton.setAttribute('title', label)
    }
  }

  function applyLang(lang) {
    if (!supported.includes(lang)) lang = 'en'
    state.lang = lang
    const pack = data[lang] || {}
    const isEnglish = lang === 'en'

    textNodes.forEach((el) => {
      const key = el.dataset.i18n
      const value = isEnglish ? el.dataset.enHtml : pack[key]
      el.innerHTML = value === undefined ? el.dataset.enHtml : value
    })

    ariaNodes.forEach((el) => {
      const value = isEnglish ? el.dataset.enAria : t(el.dataset.i18nAria)
      if (value) el.setAttribute('aria-label', value)
    })

    altNodes.forEach((el) => {
      const value = isEnglish ? el.dataset.enAlt : pack[el.dataset.i18nAlt]
      if (value) el.setAttribute('alt', value)
    })

    document.documentElement.lang = lang === 'zh' ? 'zh-Hans' : lang
    document.documentElement.dataset.lang = lang
    setMeta(lang)
    refreshA11y()

    document.querySelectorAll('[data-set-lang]').forEach((button) => {
      button.setAttribute('aria-pressed', String(button.dataset.setLang === lang))
    })

    try {
      localStorage.setItem('reposhell-lang', lang)
    } catch (error) {
      /* storage can be unavailable; the page still works */
    }

    try {
      const url = new URL(window.location.href)
      if (lang === 'en') url.searchParams.delete('lang')
      else url.searchParams.set('lang', lang)
      window.history.replaceState(null, '', url)
    } catch (error) {
      /* file:// and sandboxed contexts can reject history updates */
    }
  }

  function detectLang() {
    const fromQuery = new URLSearchParams(window.location.search).get('lang')
    if (supported.includes(fromQuery)) return fromQuery
    try {
      const saved = localStorage.getItem('reposhell-lang')
      if (supported.includes(saved)) return saved
    } catch (error) {
      /* ignore */
    }
    const browser = (navigator.language || '').toLowerCase()
    if (browser.startsWith('zh')) return 'zh'
    if (browser.startsWith('ja')) return 'ja'
    return 'en'
  }

  window.reposhellRefreshA11y = refreshA11y
  window.reposhellApplyLang = applyLang

  document.querySelectorAll('[data-set-lang]').forEach((button) => {
    button.addEventListener('click', () => {
      applyLang(button.dataset.setLang)
      const menu = document.getElementById('menu-toggle')
      if (menu && menu.getAttribute('aria-expanded') === 'true') menu.click()
    })
  })

  applyLang(detectLang())
})()
