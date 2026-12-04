[English](GETTING_STARTED.md) | [简体中文](GETTING_STARTED.zh-CN.md) | 日本語 | [한국어](GETTING_STARTED.ko-KR.md) | [Deutsch](GETTING_STARTED.de-DE.md) | [Français](GETTING_STARTED.fr-FR.md) | [Español](GETTING_STARTED.es-ES.md) | [Italiano](GETTING_STARTED.it-IT.md) · [README](README.ja-JP.md) · [マニュアル](MANUAL.ja-JP.md)

<a id="getting-started-with-adhoc"></a>
# AdHoc 入門

*パイプライン：**記述 → AdHocAgent → ジェネレーター → 受信フォルダー → デプロイ**。本ガイドでは、各ステップを最初に 1 回通して行う流れを示します。*

本ガイドは空のフォルダーから始まり、生成されたコードが自分のプロジェクトに入った状態で終わります。次の作業を行います：

- ツールをインストールする
- ジェネレーターへのアクセスを取得する
- テンプレートを取得する
- プロトコルを組み立てる
- コードを生成する
- コードをデプロイする

各ステップには、詳しい情報がある章へのリンクがあります。

![本ガイドで実行する、または行うステップを U 字形に描いた図で、番号は本文と同じです。上の行は左から右へ進みます。ステップ 2：揮発性 UUID を後ろに付けて AdHocAgent を実行すると、AdHocAgent はその UUID を、実行可能ファイルの近くにある AdHocAgent.toml に PersonalVolatileUUID として保存します。ステップ 4：記述プロジェクトのフォルダーで、引数なしで AdHocAgent を実行します。AdHocAgent はそこにテンプレート MyProtocolDescription.cs を書き込みますが、同じ名前のファイルを上書きすることはありません。ステップ 5：IDE でそのファイルを編集して、プロトコルを組み立てます。pack とそのフィールド、ホストとその言語、接続、状態、分岐を追加します。入力中に IDE が C# をチェックします。矢印が右側を下って下の行へ進みます。下の行は右から左へ進みます。ステップ 6：ファイルのフォルダーを付けて、または付けずに、AdHocAgent MyProtocolDescription.cs を実行します。AdHocAgent は記述に番号テーブルを追加し、受信フォルダー MyProtocolDescription に .description と、InCS、InJAVA、InTS の下のホストフォルダーを入れます。次に MyProtocolDescription.md を書き込んで停止します。このステップの下の注記には、AdHocAgent は UUID をその形式で見分け、その他の引数はすべてファイルとして扱う、と書かれています。ファイルがない場合は、AdHocAgent がそのことを知らせます。ステップ 7：.md ファイルで、/D:/Projects/server/protocol/ へのルートを追加し、使わないホストには進入禁止マークを付けます。次に、コマンド AdHocAgent MyProtocolDescription.md が、ホストの gen、lib、LICENSE-GRANT.md を、生成されたコード専用のフォルダー D:/Projects/server/protocol にコピーします。](docs/img/dev-02-first-run.ja-JP.svg)

<a id="what-you-need-for-adhoc"></a>
## AdHoc に必要なもの

| 必要なもの                    | 理由                                                                                   | 入手先                                                                                                                                                             |
|:------------------------------|:---------------------------------------------------------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| .NET 10                       | AdHocAgent は .NET 10 上で動作します。SDK は記述プロジェクトのビルドも行います。       | .NET 10 SDK をインストールする                                                                                                                                     |
| C# IDE                        | 入力中に記述をチェックします：構文、型、AdHoc の語彙への参照。                        | [Rider](https://www.jetbrains.com/rider/)、[Visual Studio Code](https://code.visualstudio.com/)、[Visual Studio](https://visualstudio.microsoft.com/vs/community/) |
| AdHocAgent                    | チェック、アップロード、受信、デプロイを行うコマンドラインユーティリティ               | [リリース](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)                                                                                              |
| `Meta.cs` または `AdHocAgent.dll` | IDE 用の AdHoc の語彙（`Host`、`Connects<L, R>`、属性）                            | [`Meta.cs`](https://github.com/AdHoc-Protocol/AdHoc-protocol/blob/main/src/Meta.cs)、またはリリースの `AdHocAgent.dll`                                             |
| 個人用の揮発性 UUID           | AdHocAgent が、クラウドサービスであるジェネレーターにアクセスできるようにします。      | 下記の登録                                                                                                                                                         |

> [!NOTE]
> 申請に応じて、同じジェネレーターを自分のネットワーク内のデバイスとしても利用できます。このデバイスを使うと、記述と生成されたコードは自分のネットワーク内にとどまります。デバイスを申請するには、[ステップ 2](#step-2-get-your-personal-volatile-uuid) で取得する自分のプライベートリポジトリで issue を作成します。

<a id="step-1-install-net-and-adhocagent"></a>
## ステップ 1：.NET と AdHocAgent をインストールする

1. .NET 10 SDK をインストールします。
2. AdHocAgent を入手します。次の 3 つの方法のいずれかを使います：
   
   - 1 つのコマンドでインストールする
   - 既製のビルドをダウンロードする
   - 自分でビルドする
   
   **1 つのコマンドでインストールする。** Linux と macOS では、次を実行します：
   
   ```shell
   curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash
   ```
   
   Windows では、PowerShell で次を実行します：
   
   ```powershell
   irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex
   ```
   
   スクリプトは次のステップを実行します：
   
   - 最新のリリースから、システムと CPU に合ったビルドを選択します。
   - リリースの `SHA256SUMS.txt` ファイルと照らし合わせて、ビルドをチェックします。
   - `AdHocAgent` コマンドを PATH に追加します。
   
   Linux と macOS では、agent は `~/.local/share/adhoc-agent` に、コマンドは `~/.local/bin` に置かれます。Windows では、どちらも `%LOCALAPPDATA%\Programs\AdHocAgent` に置かれます。AdHocAgent を更新するには、同じコマンドをもう一度実行します。
   
   AdHocAgent は、構成ファイル `AdHocAgent.toml` を実行可能ファイルの近くに置きます。このファイルは、AdHocAgent が個人用の揮発性 UUID を保存したときに作成されます。更新はこのファイルを変更しないため、揮発性 UUID はそのまま残ります。
   
   スクリプトの動作を変えるには、スクリプトを実行する前に次の環境変数を設定します：
   
   | 変数                     | 変わる内容                                                          |
   |:-------------------------|:--------------------------------------------------------------------|
   | `ADHOC_VERSION`          | インストールするリリース。たとえば `v1.2.3`（既定では最新のリリース） |
   | `ADHOC_INSTALL_DIR`      | agent のフォルダー                                                  |
   | `ADHOC_BIN_DIR`          | Linux と macOS：`AdHocAgent` コマンドのフォルダー                   |
   | `ADHOC_DOWNLOAD_URL`     | リリースファイルを保持するミラー                                    |
   | `ADHOC_NO_MODIFY_PATH=1` | Windows：PATH を変更しない                                          |
   
   **既製のビルドをダウンロードする。** [リリースページ](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)には、システムと CPU ごとに、最新バージョンのアーカイブ `AdHocAgent-<win|linux|osx>-<x64|arm64>.zip` があります。アーカイブの隣には `SHA256SUMS.txt` ファイルがあります。アーカイブを別のフォルダーに展開し、そのフォルダーから `AdHocAgent` を実行します。
   
   **自分でビルドする。** リポジトリには、ビルドに必要なものがすべて含まれています。次を実行します：
   
   ```shell
   git clone https://github.com/AdHoc-Protocol/AdHoc-protocol
   cd AdHoc-protocol
   dotnet publish AdHocAgent.csproj -c Release --use-current-runtime --self-contained false -o publish
   ```
   
   ビルドは agent を `publish` フォルダーに置きます。バージョンタグごとに、リポジトリのワークフローが各システム向けに同じビルドを行い、結果をリリースページに置きます。
3. C# IDE がない場合は、インストールします。

<a id="step-2-get-your-personal-volatile-uuid"></a>
## ステップ 2：個人用の揮発性 UUID を取得する

ジェネレーターはサーバー上で動作します。AdHocAgent は、ログイン名とパスワードの代わりに個人用の揮発性 UUID を使って、このサーバーに本人を識別させます。揮発性 UUID には対話的なサインインが不要なため、人がいないビルドパイプラインでも AdHocAgent を実行できます。

1. GitHub にサインインします。
2. [Sign-Up Discussion](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up) にメッセージを投稿します。
3. 2-3 分待ちます。

   投稿が消え、AdHoc-Protocol Organization 内の自分のプライベートリポジトリへの招待が、GitHub のメールアドレスに届きます。
4. 招待を承諾します。

   リポジトリが開き、揮発性 UUID が表示されます。
5. 揮発性 UUID を付けて、AdHocAgent を 1 回実行します：
   
   ```shell
   AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f
   ```

AdHocAgent は UUID を、`AdHocAgent.toml` に `PersonalVolatileUUID` として保存します。この UUID は*揮発性*です：サーバーは生成中にこの UUID を置き換えることがあり、その場合、AdHocAgent は新しい UUID を同じファイルに保存します。このファイルを保管します。サーバーが揮発性 UUID を受け入れない場合は、[AdHocAgent](MANUAL.ja-JP.md#adhocagent) を参照してください。

<a id="step-3-create-the-description-project"></a>
## ステップ 3：記述プロジェクトを作成する

記述は C# のソースファイルです。IDE は、AdHoc の語彙を知っている C# プロジェクトの中でだけ記述をチェックします。このプロジェクトを実行することはありません：IDE のためだけに存在します。

1. IDE で C# プロジェクトを作成します。クラスライブラリで十分です。
2. IDE の通常のツールを使い、次の 2 つの方法のいずれかで語彙をプロジェクトに追加します：
	- [`Meta.cs`](https://github.com/AdHoc-Protocol/AdHoc-protocol/blob/main/src/Meta.cs) を、既存のファイルとして（または保管している場所へのリンクとして）プロジェクトに追加する
	- AdHocAgent に付属している `AdHocAgent.dll` への参照を追加する

<details>
<summary>プロジェクトファイルでの同じ設定（スクリプトと AI ツール向け）</summary>

プロジェクトの近くのフォルダーにある `Meta.cs` へのリンクを使う場合：

```xml

<Project Sdk="Microsoft.NET.Sdk">
    <PropertyGroup>
        <TargetFramework>net10.0</TargetFramework>
    </PropertyGroup>
    <ItemGroup>
        <Compile Include="..\AdHoc\Meta.cs" Link="Meta.cs"/>
    </ItemGroup>
</Project>
```

`AdHocAgent.dll` への参照を使う場合：

```xml

<Project Sdk="Microsoft.NET.Sdk">
    <PropertyGroup>
        <TargetFramework>net10.0</TargetFramework>
    </PropertyGroup>
    <ItemGroup>
        <Reference Include="AdHocAgent">
            <HintPath>..\AdHocAgent\AdHocAgent.dll</HintPath>
        </Reference>
    </ItemGroup>
</Project>
```

</details>

語彙はジェネリック属性（たとえば `[l____________<PACKS>]`）を使います。ジェネリック属性には C# 11 以降が必要です。.NET 7 以降向けのプロジェクトでは、すでに C# 11 以降を使えます。

> [!IMPORTANT]
> AdHocAgent には自分の記述ファイルだけを渡します。`Meta.cs` や、`Meta.cs` をコンパイルする `.csproj` は決して渡さないでください。AdHocAgent はすでに語彙を含んでおり、受け取った各ファイルを記述の一部としてコンパイルします。`Meta.cs` を受け取ると、AdHocAgent は `Meta.cs` を記述の一部としてチェックし、実行は `Meta.cs` 内の名前に関するエラーで停止します。

<a id="step-4-get-the-template"></a>
## ステップ 4：テンプレートを取得する

記述プロジェクトのフォルダーで、引数なしで AdHocAgent を実行します：

```shell
AdHocAgent
```

AdHocAgent は次のステップを実行します：

1. ヘルプを表示します。
2. テンプレート `MyProtocolDescription.cs` を現在のフォルダーに書き込みます。
3. Enter キーを待ちます。

その名前のファイルがすでにある場合、AdHocAgent はそのファイルを残し、テンプレートを書き込みません。SDK 形式のプロジェクトはフォルダー内のすべての `.cs` ファイルを含むため、IDE は新しいファイルをすぐに認識します。

テンプレートは標準の最初の記述で、変更なしで AdHocAgent のチェックに合格します。以下はそのコードです（コメントはテンプレートより短くしています）：

```csharp
using org.unirail.Meta; // AdHoc の語彙

namespace com.my.company // 必須
{
    public interface MyProject // プロジェクト
    {
        enum Mood : byte { Calm, Happy, Angry } // 列挙型：ワイヤー上で 2 ビット

        class Style // Value Pack：8 ビット、1 つの整数として保持
        {
            Mood                 mood;
            bool                 bold;
            bool                 italic;
            [MinMax(0, 15)] byte color;  // 4 ビット
        }

        class Message // プロジェクトで宣言：すべてのホストに共通
        {
            public const int MAX_TEXT = 1000;

            string?                author; // 省略可能
            [D(+MAX_TEXT)] string  text;   // 最大 MAX_TEXT 文字
            Style                  style;  // フィールドとしての Value Pack
            long                   time;
        }

        /// <see cref="InCS"/>   C#：具象コード
        /// <see cref="InJAVA"/> Java：具象コード
        /// <see cref="InTS"/>-  TypeScript：抽象コード
        struct Server : Host // ホスト
        {
            public class Welcome
            {
                [D(100)] Message[,,] recent; // 最大 100 件のメッセージ
            }

            public class Refused
            {
                string reason;
            }

            public class Online // 単独で送信される Value Pack
            {
                [MinMax(0, 10_000)] ushort people; // 宣言された範囲：14 ビット
                [MinMax(0, 10_000)] ushort typing;
            }

            public class Accepted { }

            public class History
            {
                [D(100)] Message[,,] older;
            }
        }

        /// <see cref="InTS"/>   TypeScript：具象コード
        /// <see cref="InCS"/>-  C#：抽象コード
        /// <see cref="InJAVA"/> Java：具象コード
        struct Client : Host // ホスト
        {
            public class SignIn
            {
                [D(+32)] string name;
                string?         password;
            }

            public class SignOut{ } // 空の pack

            public class FileOffer
            {
                [D(+255)]                      string name;
                [MinMax(1, FileData.MAX_SIZE)] int    size;
            }

            public class FileData
            {
                public const int MAX_SIZE = 1_000_000;

                [D(MAX_SIZE)] Binary[,] bytes; // 生のバイト
            }

            public class HistoryRequest
            {
                long before;
            }
        }

        // 接続：Client は左ホスト、Server は右ホスト。
        interface Chat : Connects<Client, Server>
        {
            // Actor0：接続に直接書かれた状態
            [L____________<Answer, Client.SignIn>]
            struct Start { }

            [ReceiveTimeout(10)]
            [____________R<Talk, Server.Welcome>]
            [____________R<Close, Server.Refused>]
            struct Answer { }

            [l____________<Message>]
            [____________r<(Message, Server.Online)>]
            [L____________<Close, Client.SignOut>]
            struct Talk { }

            interface Upload : Actor // 名前付き Actor
            {
                int Actor.MaxActiveInstances => 4;

                [L____________<Offered, Client.FileOffer>]
                struct Start { }

                [____________R<Sending, Server.Accepted>]
                [____________R<End, Server.Refused>]
                struct Offered { }

                [L____________<End, Client.FileData>]
                struct Sending { }
            }

            // RPC メソッド
            (L____________, Server.History) history(Client.HistoryRequest request);
        }
    }
}
```

テンプレートは小さなチャットです：

- `Client` がサインインします。
- `Server` は最近のメッセージを送って `Client` を迎えるか、`Client` を拒否します。
- 次に、`Client` がサインアウトするまで、両ホストが対話します。
- チャットと並行して、同じ接続上で、`Client` はファイルをアップロードし（同時に複数）、古いメッセージを要求します。

テンプレートの各部分は次のように機能します：

- `using org.unirail.Meta;` は語彙を追加します。名前空間は必須です：AdHocAgent は、名前空間の外にあるプロジェクトを受け入れません。プロジェクトはトップレベルのインターフェイス `MyProject` です。[記述ファイル](MANUAL.ja-JP.md#the-description-file)を参照してください。
- `Message`、`Style`、列挙型 `Mood` はプロジェクトで宣言されているため、すべてのホストが使えます。その他の各 pack はホストで宣言され、そのホストに属します。`SignOut` と `Accepted` は空の pack です：フィールドがありません。`FileOffer` は、`size` の制限を定数 `FileData.MAX_SIZE` から得ます。[pack](MANUAL.ja-JP.md#packs)、[フィールドと型](MANUAL.ja-JP.md#fields-and-types)、[定数と列挙型](MANUAL.ja-JP.md#constants-and-enums)を参照してください。
- `Style` は Value Pack（値として扱う pack）です：すべてのフィールドを合わせて 64 ビットに収まります（ここでは 8 ビット）。このため、生成されたコードはこれをオブジェクトなしで 1 つの整数として保持します。ジェネレーターがフィールドから判断するため、Value Pack であることを明示する必要はありません。`Online` も Value Pack で、単独で送信されます：ワイヤー ID と 4 バイトです。[Value Pack](MANUAL.ja-JP.md#value-packs) を参照してください。
- `Server` と `Client` はホストです。ドキュメントコメントの各行は、マーカーで言語を指定します。マーカーの直後に `-` を付けると、その言語のコードは*抽象*コードになり、付けないと*具象*コードになります。その結果：
  - `Server` には抽象 TypeScript、具象 C#、具象 Java のコードが生成されます。
  - `Client` には具象 TypeScript、抽象 C#、具象 Java のコードが生成されます。
  
  具象 pack は、値を保持するクラスです。抽象 pack は、自分の型が実装するインターフェイスです。[ホスト、言語、生成されたコード](MANUAL.ja-JP.md#hosts-languages-generated-code)を参照してください。
- `Chat` は、左ホストである `Client` と、右ホストである `Server` を接続します。[接続](MANUAL.ja-JP.md#connections)を参照してください。
- `Start`、`Answer`、`Talk` は対話の状態です。分岐属性では、`l` は左ホスト、`r` は右ホストです：
  - 大文字は、分岐が最初に挙げる状態へ対話を移します。たとえば、`SignIn` は対話を `Start` から `Answer` へ移し、`Close` は接続を終了します。
  - 小文字は、対話を同じ状態にとどめます。`Talk` では、両側が `Message` を何回でも送信します。
  
  大文字の側がその状態を主導します：この側だけが、対話を別の状態へ移します。`Answer` の `[ReceiveTimeout(10)]` は、`Client` が応答を最大 10 秒待つことを意味します。この時間内に応答が来ない場合、接続は閉じます。[Actor、状態、分岐](MANUAL.ja-JP.md#actors-states-branches)と[接続](MANUAL.ja-JP.md#connections)を参照してください。
- これら 3 つの状態は `Actor0` に属します。`Actor0` は接続自身の対話で、最初に宣言された状態から始まります。`Upload` は名前付き Actor です：`Actor0` と並行する別の対話です。1 つの接続は、最大 4 つの `Upload` Actor を同時に実行できます。`Client` は `Start` と `Sending` を主導し、`Server` は `Offered` を主導します。`End` はこのアップロードだけを終了しますが、`Close` は接続全体を終了します。
- `history` は RPC メソッドです：1 つのリクエストと 1 つの応答です。ジェネレーターは、これを Actor `Call → Reply → End` にもします。名前付き Actor と RPC メソッドは、`Actor0` でのサインインを待ちません。サインインまでこれらを閉じておくには、ロールの下に置きます。[Actor の種類と実行時の Actor](MANUAL.ja-JP.md#actor-kinds-and-the-actor-at-runtime)と[ロールと権限](MANUAL.ja-JP.md#roles-and-rights)を参照してください。

テンプレートのコメントには、これらすべてを図として見る方法も書かれています：`AdHocAgent MyProtocolDescription.cs?` は、`http://localhost:4321/` で [Observer](OBSERVER.md) を起動します。

<a id="step-5-compose-your-protocol"></a>
## ステップ 5：プロトコルを組み立てる

テンプレートは出発点です。自分のプロトコルを組み立てるには、IDE で `MyProtocolDescription.cs` を編集します：

1. プロジェクトと名前空間の名前を変更します。
2. プログラムが互いに送信する pack と、そのフィールドを宣言します。
3. ホストと、各ホストの言語を宣言します。
4. 接続を、その状態と分岐とともに宣言します。

IDE は入力中に C# をチェックします：構文、型、AdHoc の語彙への参照。AdHocAgent は、次のステップで AdHoc の規則をチェックします。

最初の変更として、`Client` に新しい pack を追加し、`Talk` の分岐に挙げます：

```csharp
struct Client : Host
{
    // SignIn と SignOut はそのまま

    public class Typing                 // Client ホストの新しい pack
    {
        [MinMax(1, 100)] int room;      // 範囲を宣言したフィールド
    }
}

// また、Chat の状態 Talk では：
[l____________<(Message, Client.Typing)>]
```

どの分岐にも挙げられていない pack は単独で送信されることがないため、新しい pack は、分岐がその名前を挙げたときにだけ効果を持ちます。

次の表は、宣言できるものと、それを説明する章を示します：

| 宣言するもの                             | 章                                                                                                                                                                                                                                 |
|:-----------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| pack、そのフィールドとフィールドの型     | [pack](MANUAL.ja-JP.md#packs)、[フィールドと型](MANUAL.ja-JP.md#fields-and-types)                                                                                                                                                 |
| 定数と列挙型                             | [定数と列挙型](MANUAL.ja-JP.md#constants-and-enums)                                                                                                                                                                                |
| ホストとその言語                         | [ホスト、言語、生成されたコード](MANUAL.ja-JP.md#hosts-languages-generated-code)                                                                                                                                                   |
| 接続、Actor、状態、分岐                  | [接続](MANUAL.ja-JP.md#connections)、[Actor、状態、分岐](MANUAL.ja-JP.md#actors-states-branches)                                                                                                                                   |
| セッション、ストリーム、トンネル、共有ポート | [セッション、配信保証、UDP](MANUAL.ja-JP.md#sessions-guaranteed-delivery-udp)、[ストリーム](MANUAL.ja-JP.md#streams)、[仮想接続と中継](MANUAL.ja-JP.md#virtual-connections-and-relays)、[多重化](MANUAL.ja-JP.md#multiplexing) |

次のステップは、どの記述でも同じです。例では、テンプレートのファイル名を使います。

<a id="step-6-generate-the-first-code"></a>
## ステップ 6：最初のコードを生成する

記述ファイルを指定して AdHocAgent を実行します。ファイルは、フォルダー付きでもフォルダーなしでも書けます：

```shell
AdHocAgent MyProtocolDescription.cs
AdHocAgent .\MyProtocolDescription.cs        # 同じ内容（フォルダー付き）
```

フルパスも使えます。

AdHocAgent は揮発性 UUID を、ファイル名には決してない形式（たとえば `100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`）で見分けます。ファイルが存在しない場合、AdHocAgent のメッセージにそのファイルのフルパスが表示されます。

実行では、次のステップが行われます：

1. AdHocAgent は記述をコンパイルし、チェックします。エラーが見つかると実行は停止し、メッセージにファイル、行、修正すべき内容が表示されます。記述がチェックに合格するまで、AdHocAgent は何も送信しません。
2. AdHocAgent は、記述ファイルに番号テーブルを書き込みます。これらのテーブルは、pack、ホスト、接続、Actor、状態の識別番号を保持します。AdHocAgent は、分岐の後ろに短い `/*…*/` マークも書き込みます。テンプレートの場合、ファイルは次のように始まるようになります（プロジェクト自体の番号は、プロジェクトごとに異なります）：
   
   ```csharp
   namespace com.my.company // 必須
   {
       /** packs
           <see cref='Client.FileData'/>ĉ          8
           <see cref='Client.FileOffer'/>Ĉ         6
           <see cref='Client.HistoryRequest'/>Ċ    9
           <see cref='Client.SignIn'/>Ć            0
           <see cref='Client.SignOut'/>ć           4
           <see cref='Message'/>Ā                  3
           <see cref='Mood'/>ċ
           <see cref='Server.Accepted'/>Ą          7
           <see cref='Server.History'/>ą           10
           <see cref='Server.Online'/>ă            5
           <see cref='Server.Refused'/>Ă           2
           <see cref='Server.Welcome'/>ā           1
           <see cref='Style'/>ÿ
       */
       /** project
           <see cref='MyProject'/>ĞĽƌĔĎ

           hosts
           <see cref='Server'/>ÿ
           <see cref='Client'/>Ā

           connections
           <see cref='Chat'/>ÿ

           actors
           <see cref='Chat.Upload'/>Ā
           <see cref='Chat.history'/>ā

           states
           <see cref='Chat.Answer'/>Ā
           <see cref='Chat.Start'/>ÿ
           <see cref='Chat.Talk'/>ā
           <see cref='Chat.Upload.Offered'/>Ā
           <see cref='Chat.Upload.Sending'/>ā
           <see cref='Chat.Upload.Start'/>ÿ
       */
       public interface MyProject // プロジェクト
   ```
   
   分岐は `[l____________<Message>/*Ā*/]` のようになります。10 進数の列は、各 pack のワイヤー ID です。`Mood` と `Style` は単独で送信されることがないため、ワイヤー ID を持ちません。これらの番号は自分のエンティティを識別します。このため、変更されたファイルをバージョン管理下に置き、番号やマークを決して編集しないでください。[番号テーブル](MANUAL.ja-JP.md#numbers-tables)を参照してください。
3. AdHocAgent はプロジェクトをアップロードし、ジェネレーターの進行状況を表示します。ジェネレーターは、サーバー上でコードを作成します。
4. 生成されたファイルは、記述ファイルの名前を持つ**受信フォルダー** `MyProtocolDescription` に入ります。AdHocAgent は、このフォルダーを出力フォルダーに作成します。出力フォルダーは、最後の引数が指定するフォルダーで、それ以外の場合は現在のフォルダーです。各生成の開始時に、AdHocAgent は受信フォルダー内のすべてのファイルを削除します。このため、そこにあるファイルは決して編集しないでください。
5. 最初の実行では、デプロイ指示ファイルはまだありません。AdHocAgent は受信フォルダーの近くに `MyProtocolDescription.md` を書き込み、そのことを知らせて、停止します。

アップロードせずに記述をチェックする方法と、その他すべての引数とオプションについては、[AdHocAgent](MANUAL.ja-JP.md#adhocagent) を参照してください。

<a id="what-comes-back-from-the-generator"></a>
## ジェネレーターから返ってくるもの

テンプレートの場合、出力フォルダーには次の主な項目があります：

```text
MyProtocolDescription.cs           記述（番号テーブル付き）
MyProtocolDescription.md           デプロイ指示（最初の実行で書き込まれる）
MyProtocolDescription/             受信フォルダー
├─ .description/                   この生成の記述ファイルのコピー
├─ InCS/
│  ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo.cs, Project.csproj
│  └─ Server/                      Server ホストについても同じ
├─ InJAVA/
│  ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo/
│  └─ Server/
└─ InTS/
   ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo.ts, package.json, tsconfig.json
   └─ Server/
```

- `gen` は、ホストの生成されたコードです。
- `lib` は、AdHoc のランタイムライブラリです。
- `demo` は、ホストのスケルトンです。出発点として使えます。

各部分の目的については、[AdHoc が各ホストに対して生成するもの](MANUAL.ja-JP.md#what-adhoc-generates-for-each-host)を参照してください。

<a id="step-7-deploy-the-first-code-into-your-project"></a>
## ステップ 7：最初のコードをプロジェクトにデプロイする

1. `MyProtocolDescription.md` を開きます。

   このファイルには、言語フォルダーと、各言語フォルダー内のホストフォルダーが一覧表示されます。ファイル内のクイックスタートに、このファイルの使い方が説明されています。
2. ホストをデプロイするには、その行の末尾に**ルート**を書きます。ルートは、自分のプロジェクトのフォルダーへの Markdown リンクです。
3. 使わない各ホストの行の末尾に、`⛔` を置きます：

```markdown
- 📁[InCS](/D:/Work/MyProtocolDescription/InCS)
	- 📁[Client](/D:/Work/MyProtocolDescription/InCS/Client) ⛔
	- 📁[Server](/D:/Work/MyProtocolDescription/InCS/Server) [](/D:/Projects/server/protocol/)
```

4. 受信したファイルをデプロイします：

```shell
AdHocAgent .\MyProtocolDescription.md
```

AdHocAgent は、これから行う内容を表示します。次の 2 つの場合、AdHocAgent は何かを書き込む前に `y` の入力を求めます：

- 受信ファイルの一覧が変わった
- デプロイ先に、AdHocAgent が削除するファイルがある

次に、ホストの `gen` フォルダー、`lib` フォルダー、ライセンスファイルが `D:\Projects\server\protocol\` に入ります。

5. `protocol/gen` と `protocol/lib` を、ビルドのソースフォルダーに追加します。

この後は、この記述の各生成が、同じルートでデプロイされます。

> [!WARNING]
> 各ホストのルートは、生成されたコード用のフォルダー（たとえば、ソースの近くの `protocol` フォルダー）だけに向けます。プロジェクトの最上位フォルダーには、決してルートを向けないでください。デプロイ先フォルダーはジェネレーターに属します。デプロイがこのフォルダーにファイルを書き込まない場合、AdHocAgent はそのファイルのバックアップコピーを作成してから、そのファイルを削除します。

AdHoc 自体のサービスも、このレイアウトを使います：各サービスには、`gen`、`lib`、`LICENSE-GRANT.md` だけを保持する `protocol` フォルダーがあります。次のトピックについては、[デプロイとスマートマージ](MANUAL.ja-JP.md#deployment-and-smart-merge)を参照してください：

- `demo` やプロジェクトファイルもデプロイする方法
- フィルター付きのルート
- スマートマージ
- バックアップ

<a id="where-to-go-next-with-adhoc"></a>
## AdHoc で次に読むもの

- 記述ファイル（プロジェクト、C# の構文要素、名前の規則）：[記述ファイル](MANUAL.ja-JP.md#the-description-file)。
- データ（pack、フィールドとその型、定数、ワイヤー上のバイト）：[pack](MANUAL.ja-JP.md#packs)、[フィールドと型](MANUAL.ja-JP.md#fields-and-types)、[定数と列挙型](MANUAL.ja-JP.md#constants-and-enums)、[値がバイトになるしくみ](MANUAL.ja-JP.md#how-values-become-bytes)。
- ホストとその言語：[ホスト、言語、生成されたコード](MANUAL.ja-JP.md#hosts-languages-generated-code)。
- 対話（接続、Actor、状態、分岐）：[接続](MANUAL.ja-JP.md#connections)、[Actor、状態、分岐](MANUAL.ja-JP.md#actors-states-branches)。
- コマンドラインユーティリティのすべてのタスクとオプション：[AdHocAgent](MANUAL.ja-JP.md#adhocagent)。
