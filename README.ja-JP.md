[English](README.md) | [简体中文](README.zh-CN.md) | 日本語 | [한국어](README.ko-KR.md) | [Deutsch](README.de-DE.md) | [Français](README.fr-FR.md) | [Español](README.es-ES.md) | [Italiano](README.it-IT.md) · [マニュアル](MANUAL.ja-JP.md)

<a id="adhoc"></a>
# AdHoc

**C# ファイル 1 つでシステム全体を記述します。AdHoc は、選択した言語で自分のプロジェクトのネットワークコードを生成します。**

AdHoc はバイナリプロトコル用のコードジェネレーターです。その記述は、メッセージだけでなく、システム全体のネットワーク層を宣言します。以下のショップには、TypeScript と C# のクライアント、Java のサーバー、ログイン、失われてはならない注文、ping があります。

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface Shop                                  // プロジェクト：1 つのシステム
    {
        /// <see cref="InTS"/>
        /// <see cref="InCS"/>
        struct Client : Host                               // TypeScript と C# で生成されるプログラム
        {
            public class Login { string token; long session; } // session：最初は 0、その後は Welcome から受け取った値

            public class Order
            {
                long                  item;
                [MinMax(1, 100)] byte quantity;            // 100 個の値：ワイヤー上で 7 ビット
                string                note;                // 省略可能（すべての文字列と同じ）
            }
        }

        /// <see cref="InJAVA"/>
        struct Server : Host                               // Java で生成されるプログラム
        {
            public class Welcome  { long session; }        // ソケットを失った後に提示する ID
            public class Accepted { long item; }
            public class Catalog  { [S(1_000_000_000), Zstd, ChaCha20] Stream photos; } // 最大 1 GB、圧縮、暗号化
        }

        class Ping { long stamp; }
        class Pong { long stamp; }

        [Resumable(30 * 60)]                               // 接続を失ったクライアントは 30 分以内に戻ることができる
        interface Link : Connects<Client, Server>          // 接続：Client が左、Server が右
        {
            [L____________<Shopping, Client.Login>]        // Start：クライアントがログインし、両側が Shopping に移る
            struct Start { }

            [l____________<Client.Order>]                  // Shopping：注文（数は任意）。状態は変わらない
            [____________r<(Server.Welcome, Server.Accepted, Server.Catalog)>] // サーバーが迎え入れ、確認し、写真を送信する
            struct Shopping { }

            (L____________, Pong) ping(Ping req);          // RPC：クライアントが要求し、サーバーが応答する

            interface Orders : Resumable<Client, Client.Order> { } // ソケットを失っても、注文は 1 回だけ順番どおりに届く
        }
    }
}
```

このファイルの各クラスは **pack**（AdHoc でメッセージを指す用語）で、各 `struct ... : Host` はプログラムです。この 1 つのファイルから、AdHoc は次のものを生成します：

- **2 つのプログラム、3 つの言語。** `Client` は TypeScript と C# で、`Server` は Java で得られます。各プログラムは、pack、それを書き込み読み取るコード、接続とその対話を受け取ります。AdHocAgent はコードを自分のプロジェクトにデプロイし、生成のたびに、自分が書いたコードを再生成されたファイルの中に保持します。
- **順序が乱れない対話。** 両端は、生成された同じ状態マシンを実行します。`Start` では、送信できるのはクライアントだけで、送信できるのは `Login` だけです。現在の状態が pack を許可しない場合、その pack は送信前に拒否されます。
- **ワイヤー上にフィールド名なし。** note のない `Order` は、ID の後に 10 バイトで、フィールド名もタグもありません。`quantity` が取りうる値は 100 個なので、7 ビットを使います。センサーの読み取り値は、テキストのリクエストと応答では 162 バイトになりますが、AdHoc では 15 バイトだけです（[ワイヤー上のバイトが少ない](#fewer-bytes-on-the-wire)）。
- **ソケットを失っても注文は失われない。** セッションは、クライアントが再び接続してログインするまで最大 30 分待ちます。サーバーの `Login` ハンドラーが `reclaim` を呼び出し、対話は `Shopping` で続きます。各 `Order` は、転送中に失われた注文であっても、1 回だけ順番どおりにサーバーに届きます。
- **メッセージ全体のバイト配列なし。** 生成されたコードは、各 pack を一部分ずつ、ソケットの送信バッファーに直接書き込み、受信バッファーから直接読み取ります。どちらの側も、シリアル化された pack 全体のためのメモリを割り当てません。このため、256 バイト（最小サイズ）のバッファーで任意のサイズの pack を運べます。`Catalog.photos` は、接続の 2 つの固定バッファーを使って、自分のデータソースから自分のデータシンクへ最大 1 GB を送信します。同時に、クライアントの注文は逆方向に送られ続けます。
- **2 つの属性で圧縮と暗号化。** `[Zstd, ChaCha20]` は写真に 2 つのステージを置きます。バイトがバッファーを通過するとき、一部分ずつ、Zstd がバイトを圧縮し、次に ChaCha20 がそれを暗号化します。受信器は両方のステージを逆の順序で実行します。暗号はセッションのキーリングから鍵を取り、自分のコードが事前に両側に同じ鍵を追加します。ChaCha20 だけではバイトを認証しないため、認証されたレコードには、`[ChaCha20]` の代わりに `[Noise]` を接続に付けます。`Order` のように最大 787 バイトの短い pack に `[Zstd]` を付けると、AdHocAgent は警告を出して圧縮ステージを削除します。このような短い pack では、圧縮はコストを増やすだけです。
- **対話と並ぶ呼び出し。** `ping` は、リクエストとその応答を 1 行で宣言します。各呼び出しは別々の Actor として実行されるため、多くの呼び出しを同時に進行できます。各 `Pong` は、リクエストを送信したコードに届きます。

記述が宣言するのは、各側が何を送信するかだけで、各側は相手側が送信できるものを受信します。受信した pack が何を意味するか、対話がある状態に入ったときに何が始まるかは、自分のコードが定義します。バイトを移動するコードは、すべて AdHoc が生成します。

次の各機能に必要なのは、記述にもう 1 行を加えることだけです：

- 配信保証付きの pack を使う UDP
- 運ぶ内容を読み取れない中継
- 解析しないバイトを保持するストア
- 多くのサービスに 1 つのポート

[もう書く必要のないコード](#the-code-you-no-longer-write)を参照してください。

AdHocAgent は、渡された記述ファイルをチェックし、記述にエラーがなくなるまで何も送信しません。ジェネレーターはクラウドサービスで、記述が各プログラムに選択した各言語で、そのプログラムのコードを書きます。言語は C++、Rust、C#、Java、Go、TypeScript、Swift、C、Dart、Python です。申請に応じて、同じジェネレーターを自分のネットワーク内のデバイスとして入手することもできます。その場合、記述と生成されたコードは自分のネットワーク内にとどまります。

**このページの内容：** [どこから始めるか](#where-to-start) · [入門](#getting-started) ·
[AdHoc が解決すること](#what-adhoc-solves) · [AdHoc の構成](#how-adhoc-is-organized) ·
[HTTP ではなくバイナリプロトコルを使う理由](#why-a-binary-protocol-not-http) · [コストがほぼゼロの pack](#packs-that-cost-almost-nothing) ·
[仮想接続](#virtual-connections-through-hosts-that-cannot-read) · [記述からコードを生成する理由](#why-generate-code-from-a-description) ·
[既製の解決策](#ready-solutions) · [機能](#capabilities) · [AdHoc が適さない場合](#when-adhoc-is-not-the-right-tool) ·
[詳細情報](#learn-more)

**マニュアル全文：** [MANUAL.md](MANUAL.ja-JP.md)。記述の書き方、ジェネレーターが記述から何を作るか、生成されたコードが実行時にどう動作するかを説明します。

<a id="where-to-start"></a>
## どこから始めるか

*経験に応じた 4 つの始め方*

<details>
<summary>ネットワークプログラミングが初めての場合</summary>

プログラムが互いに何を送信するかを記述します。C# のクラスが pack を宣言し、属性が、誰が何をいつ送信するかを宣言します。ソケットループ、パーサー、再接続のコードは書きません。書くのは、受信したデータでプログラムが何をするかだけです。下の[入門](#getting-started)では、空のフォルダーから生成されたコードまで、5 つのステップで進みます。次に、[AdHoc の構成](#how-adhoc-is-organized)で、3 つの図を使って結果を説明し、上のショップを 1 行ずつ見ていきます。

</details>

<details>
<summary>以前にネットワークコードを手で書いたことがある場合</summary>

言語ごとのシリアライザー、ディスパッチ switch、リクエスト ID、再接続と再送のためのキュー、チャンク分割、ポートの前に置くルーターは、よく知っているものです。[もう書く必要のないコード](#the-code-you-no-longer-write)は、各部分を置き換える行を示します。[ランタイム](#the-runtime-generated-code-on-two-buffers-per-connection)は、生成されたコードがどう動作するかを示します。接続ごとに 2 つの固定バッファーがあり、各方向で一度に 1 つのイベントを処理します。[HTTP ではなくバイナリプロトコルを使う理由](#why-a-binary-protocol-not-http)は、バイトをテキストプロトコルと比較します。[AdHoc が適さない場合](#when-adhoc-is-not-the-right-tool)は、AdHoc がしないことを述べます。

</details>

<details>
<summary>マイクロコントローラーのファームウェアを書いている場合</summary>

C、C++、Rust のホストは、オペレーティングシステムがなくても、マイクロコントローラー上で動作します。ホストが使うのはランタイムライブラリのシリアル化コアだけで、ネットワーク部分は含まれません。自分の UART、無線、ネットワークスタックの上で、pack、状態を持つ対話、ロールと権限を得られます。ホストが得るコードは、その記述が使うものだけです。たとえば、文字列フィールドのない pack には文字列のコードがありません。[マイクロコントローラー上のホスト](MANUAL.ja-JP.md#hosts-on-microcontrollers)では、ビルド設定、自分のトランスポート、コードサイズを説明します。[シリアル回線](#serial-links-framing-that-recovers-after-a-damaged-byte)は、破損したバイトの後に復旧するフレーミングを示します。

</details>

<details>
<summary>Protocol Buffers、Avro、OpenAPI などの schema を使っている場合</summary>

メッセージを書き直さないでください。[コンバーター](#start-from-a-schema-you-already-have)は、自分の schema を、出発点として使える AdHoc 記述に変換します。次の形式のコンバーターがあります：OpenAPI と Swagger、Protocol Buffers と gRPC、Thrift、Avro、FlatBuffers、ASN.1、FIX、ROS 2、MAVLink、DSDL、CRSF/MSP、CAN DBC、Matter、LwM2M。

</details>

AdHoc はこれらの形式を拡張するものではなく、同じ種類の形式をもう 1 つ増やすものでもありません。メッセージ schema が記述するのはメッセージだけです。メッセージに対するそれ以外の操作は、エンコードの前も後も、自分のコードか別のフレームワークに残ります。AdHoc 記述はこれらの操作も宣言し、ジェネレーターがそのコードを書きます。

| | メッセージ schema | AdHoc 記述 |
|:--|:--|:--|
| **記述するもの** | メッセージと、それを運ぶ呼び出し | システム全体：メッセージ、プログラムとその言語、プログラム間の接続、各接続上の対話、配信の規則 |
| **生成されるもの** | 各メッセージのエンコードと呼び出しスタブ | 各プログラムのネットワーク層：トランスポート、ディスパッチ、対話の状態マシン、セッション、配信保証、ストリーム、圧縮と暗号化、中継、共有ポート。<br>AdHocAgent はこのコードを自分のプロジェクトにデプロイし、自分のコードを保持します。 |
| **メッセージの順序** | schema の対象外 | 両端に共通の、生成された 1 つの状態マシン。順番外のメッセージは送信前に拒否されます。 |
| **接続の喪失** | schema の対象外 | セッションは待機し、その後続行します。選択した pack は 1 回だけ順番どおりに届きます。 |
| **ワイヤー上** | 形式で決まる：タグ付きフィールド、テキスト、または読み手が持っている必要がある schema | 値だけ（各値は、宣言された範囲に必要なビット数に入る） |
| **メッセージ用のメモリ** | メッセージ全体。送信前にバイト配列にシリアル化され、デコード前に全体が集められる | シリアル化されたメッセージ用のメモリはなし。pack はソケットのバッファーに書き込まれ、そこから一部分ずつ読み取られます。バッファーは 256 バイトまで小さくできます。 |
| **新しいバージョン** | メッセージがその場で変わる | 新しい世代は新しいホストです。古いホストは自分のプロトコルを保ち、両方のホストが 1 つのポートを使えます。 |

メモリの行は、ワイヤーの行と同じくらい重要です。Protocol Buffers などの形式では、メッセージは途中でメモリ上に 2 回存在します。1 つはオブジェクトで、もう 1 つは、オブジェクトのシリアル化先または解析元となるバイト配列全体です。AdHoc では pack オブジェクトだけが存在し、そのバイトは一部分ずつソケットバッファーを通過します（[ランタイム](#the-runtime-generated-code-on-two-buffers-per-connection)）。pack が[自分の構造体](#packs-without-implementation-straight-into-your-own-structures)から読み取る場合、pack オブジェクトはまったくありません。

メッセージ schema はメッセージしか宣言しないため、変換した schema は出発点にすぎません。そのメッセージは pack になります。次に、変換元の schema が宣言できないもの（ホストとその言語、接続、各対話の状態、セッション、変換チェーン）を追加します。

表の最後の行は制限でもあります：AdHoc は pack をその場で変更しません。新しいバージョンは新しいホストで、これが機能するのは、自分が把握しているクライアントに対してだけです。メッセージが変わる間も、把握していないクライアントが動作し続ける必要がある場合は、[AdHoc が適さない場合](#when-adhoc-is-not-the-right-tool)を参照してください。

<a id="getting-started"></a>
## 入門

次の 5 つのステップで、空のフォルダーから、自分のプロジェクト内の生成されたコードまで進みます。各ステップには、そのステップを詳しく説明するガイド `GETTING_STARTED.md` のステップへのリンクがあります。図は、そのガイドのステップ番号を使います。

![最初の実行を、番号付きのステップを U 字に並べて示します。上の行は左から右へ進みます。ステップ 2：揮発性 UUID を付けたコマンド AdHocAgent は、その UUID を PersonalVolatileUUID として、実行可能ファイルの隣にある AdHocAgent.toml に格納します。ステップ 4：記述プロジェクトのフォルダーで、引数なしで AdHocAgent を実行します。AdHocAgent はテンプレート MyProtocolDescription.cs をそのフォルダーに書き込みますが、同じ名前のファイルを上書きすることはありません。ステップ 5：プロトコルを組み立てます。IDE でそのファイルを編集します：pack とそのフィールド、ホストとその言語、接続、状態、分岐。IDE は入力中に C# をチェックします。矢印が右側を下って下の行へ進み、下の行は右から左へ進みます。ステップ 6：AdHocAgent MyProtocolDescription.cs（ファイルのフォルダー付きでも、なしでもよい）は、記述に番号テーブルを追加します。受信フォルダー MyProtocolDescription に、.description と、InCS、InJAVA、InTS 内のホストフォルダーを入れます。次に MyProtocolDescription.md を書き込み、停止します。注記には、AdHocAgent は UUID の形の引数を UUID として読み取り、それ以外の引数をファイルとして読み取る、と書かれています。AdHocAgent は見つからないファイルを報告します。ステップ 7：{projects}/server/protocol/ へのルートと、使わないホストの進入禁止マークを追加します。次に、AdHocAgent MyProtocolDescription.md が、ホストの gen、lib、LICENSE-GRANT.md をそのフォルダーにコピーします。そのフォルダーは生成されたコード専用です。](docs/img/dev-02-first-run.ja-JP.svg)

1. **インストール。** .NET 10 SDK と C# IDE をインストールします。次に、1 つのコマンドで AdHocAgent をインストールします：
   - Linux と macOS：`curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash`
   - Windows の PowerShell：`irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex`

   [リリースページ](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)からビルド済みのものをダウンロードすることも、このリポジトリから AdHocAgent をビルドすることもできます。
   → [ステップ 1](GETTING_STARTED.ja-JP.md#step-1-install-net-and-adhocagent)
2. **個人用の揮発性 UUID を取得する。** [Sign-Up Discussion](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up) にメッセージを投稿します。その後、自分のプライベートリポジトリへの招待が GitHub のメールアドレスに届き、そのリポジトリに揮発性 UUID が表示されます。UUID を 1 回だけ格納します：`AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`。
   → [ステップ 2](GETTING_STARTED.ja-JP.md#step-2-get-your-personal-volatile-uuid)
3. **記述プロジェクトを作成し、テンプレートを取得する。** AdHoc の語彙を知っている C# クラスライブラリを作成します。そのためには、[`Meta.cs`](src/Meta.cs) をライブラリに追加するか、`AdHocAgent.dll` への参照を追加します。すると、IDE が入力中に記述をチェックします。プロジェクトのフォルダーで、引数なしで `AdHocAgent` を実行します。AdHocAgent はテンプレート `MyProtocolDescription.cs` を書き込みますが、同じ名前のファイルを上書きすることはありません。テンプレートは、変更しなくてもすべてのチェックに合格します。
   → [ステップ 3](GETTING_STARTED.ja-JP.md#step-3-create-the-description-project)、[ステップ 4](GETTING_STARTED.ja-JP.md#step-4-get-the-template)
4. **プロトコルを組み立てる。** pack とそのフィールド、ホストとその言語、接続とその状態と分岐を宣言します。IDE は入力中に C# をチェックします。AdHoc の規則は、次のステップで AdHocAgent がチェックします。
   → [ステップ 5](GETTING_STARTED.ja-JP.md#step-5-compose-your-protocol)
5. **生成してデプロイする。** `AdHocAgent .\MyProtocolDescription.cs` を実行します。AdHocAgent は記述をチェックし、番号テーブルを追加し、記述をアップロードして、各ホストのコードを受け取ります。最初の実行では、指示ファイル `MyProtocolDescription.md` も書き込んで停止します。このファイルで、使う各ホストの行の末尾にルートを追加します。ルートは、自分のプロジェクトのフォルダーへの Markdown リンクです。その他のホストの行の末尾には `⛔` を追加します：

   ```markdown
   - 📁[InCS](/{work}/MyProtocolDescription/InCS)
   	- 📁[Client](/{work}/MyProtocolDescription/InCS/Client) ⛔
   	- 📁[Server](/{work}/MyProtocolDescription/InCS/Server) [](/{projects}/server/protocol/)
   ```

   次に `AdHocAgent .\MyProtocolDescription.md` を実行します。AdHocAgent は、`Server` の `gen`、`lib`、ライセンスファイルを `{projects}\server\protocol\` にコピーします。`protocol/gen` と `protocol/lib` をビルドのソースフォルダーに追加します。これ以降、生成のたびに同じルートを使ってデプロイします。→ [ステップ 6](GETTING_STARTED.ja-JP.md#step-6-generate-the-first-code)、[ステップ 7](GETTING_STARTED.ja-JP.md#step-7-deploy-the-first-code-into-your-project)

> [!IMPORTANT]
> - AdHocAgent には自分の記述ファイルだけを渡します。`Meta.cs` は渡さないでください：語彙は AdHocAgent に組み込まれています。
> - 各ホストを、生成されたコードだけを置くフォルダーにルーティングします（たとえば、ソースの隣の `protocol` フォルダー）。

<a id="start-from-a-schema-you-already-have"></a>
### 既存の schema から始める

別の schema 言語でメッセージがすでに記述されている場合は、コンバーターから始めます。AdHoc-Protocol 組織には、そのような schema を AdHoc 記述に変換する[既製のコンバーター](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol)があり、各コンバーターは独立したオープンソースのリポジトリです。ステップ 4 では、テンプレートの代わりにその結果を使います。結果は、手作業で改善していく出発点であり、完成したプロトコルではありません。コンバーターが書いたものを調べてから、変換元の schema が宣言できないもの（たとえば、ホストと言語、接続の状態、セッション、変換チェーン）を追加します。

| コンバーター | 読み取るもの | このような schema が使われる分野 |
|:--|:--|:--|
| [OpenAPI-to-AdHoc](https://github.com/AdHoc-Protocol/OpenAPI-to-AdHoc) | OpenAPI 3.x と Swagger 2.0 のドキュメント | REST API |
| [Protobuf-to-AdHoc](https://github.com/AdHoc-Protocol/Protobuf-to-AdHoc) | Protocol Buffers の `.proto` と gRPC サービス | RPC サービス |
| [Thrift-to-AdHoc](https://github.com/AdHoc-Protocol/Thrift-to-AdHoc) | Apache Thrift IDL | サービス、Hadoop スタック |
| [Avro-to-AdHoc](https://github.com/AdHoc-Protocol/Avro-to-AdHoc) | Apache Avro の schema とプロトコル（`.avsc`、`.avpr`） | データパイプライン、Kafka |
| [FlatBuffers-to-AdHoc](https://github.com/AdHoc-Protocol/FlatBuffers-to-AdHoc) | FlatBuffers の schema（`.fbs`） | ゲーム、Apache Arrow |
| [ASN1-to-AdHoc](https://github.com/AdHoc-Protocol/ASN1-to-AdHoc) | ASN.1 モジュール（X.880 の操作を含む） | 電気通信、PKI、X.500 |
| [FIX-to-AdHoc](https://github.com/AdHoc-Protocol/FIX-to-AdHoc) | FIX SBE の schema と QuickFIX の辞書 | 電子取引 |
| [ROS2-to-AdHoc](https://github.com/AdHoc-Protocol/ROS2-to-AdHoc) | ROS 2 の `.msg`、`.srv`、`.action` インターフェイス | ロボティクス |
| [MAVLink-to-AdHoc](https://github.com/AdHoc-Protocol/MAVLink-to-AdHoc) | MAVLink の方言 XML | ドローン、フライトスタック |
| [DSDL-to-AdHoc](https://github.com/AdHoc-Protocol/DSDL-to-AdHoc) | OpenCyphal と DroneCAN の DSDL | 車両バス |
| [CRSF-MSP-to-AdHoc](https://github.com/AdHoc-Protocol/CRSF-MSP-to-AdHoc) | CRSF と MSP のファームウェアヘッダー | RC 回線、フライトコントローラー |
| [DBC-to-AdHoc](https://github.com/AdHoc-Protocol/DBC-to-AdHoc) | Vector CAN データベース（`.dbc`） | 自動車の CAN バス |
| [Matter-to-AdHoc](https://github.com/AdHoc-Protocol/Matter-to-AdHoc) | Matter（CSA）のクラスター XML | スマートホームデバイス |
| [LwM2M-to-AdHoc](https://github.com/AdHoc-Protocol/LwM2M-to-AdHoc) | OMA LwM2M のオブジェクト XML | IoT デバイス管理 |

各コンバーターには、GitHub トピック [`adhoc-converter`](https://github.com/topics/adhoc-converter) が付いています。
→ MANUAL：[ほかの schema 言語からの記述](MANUAL.ja-JP.md#descriptions-from-other-schema-languages)

<a id="what-adhoc-solves"></a>
## AdHoc が解決すること

*ネットワークシステムが自身のロジックに加えて必要とするコードと、そのコードを置き換える宣言*

ネットワークシステムのコードの大部分は、ビジネスロジックではなく、データを移動するコードです：

- 各言語のシリアライザーとパーサー
- 各接続のディスパッチ switch
- メッセージが今届いてよいかのチェック
- 再接続と再送
- データを失う回線での再送
- ポートの前のルーター
- バージョンごとの条件分岐
- 解析して再びエンコードするプロキシ
- メモリに収まらないほど大きいペイロードのチャンク分割

プログラマーはこのコードをすべて手で書きます。各側で別々に、各言語で別々に書き、側どうしの整合を保つのは規律だけです。AdHoc では、必要なものを宣言すると、ジェネレーターが各側と各言語のためにこのコードを書きます。

![手で書く配管コードと AdHoc の宣言の比較。左には灰色の 11 個のブロックを積み上げた高いスタックがあり、タイトルは「手で書く：メッセージごと、側ごと、言語ごと」です。スタックの後ろには、ずらした 2 つのコピーがあります。スタックには言語ごとのタブがあります：C++、Rust、C#、Java、Go、TypeScript、Swift、C、Dart、Python。ブロックは上から順に次のとおりです。メッセージごとのエンコーダーとデコーダー。ディスパッチ switch と「今これが届いてよいか」のフラグ。相関 ID と保留中の呼び出しのマップ。再接続、セッションの復元、再送キュー。シーケンス番号、ACK、再送ウィンドウ。大きなペイロードのためのチャンク分割と一時ファイル。圧縮と暗号のラッパー。復号し、デコードし、再びエンコードするストア。解析し、鍵を保持するプロキシ。前段のルーター、またはサービスごとのポート。バージョンフィールドと if (version >= 3) の分岐。スタックの下の注記には、これらすべてが各接続の両側の分だけ増え、手で整合を保つと書かれています。右には「一度だけ宣言：記述に 1 行」というタイトルのオレンジ色のカードがあります。カードにはブロックごとに 1 行があり、矢印が各ブロックをその行につなぎます。行は次のとおりです。class Order { [MinMax(1, 100)] byte quantity; }。[L____________<Shopping, Login>] struct Start { }。(L____________, Pong) ping(Ping req)。[Resumable(30 * 60)] と Resumable<Client, Order>。[UDP<Samples>(10 * 60)]。[S(200_000)] Stream feed。[Zstd, ChaCha20]。[ToStream<FromCamera>] Snapshot snapshot。VirtuallyConnects<Operator, Fleet, Edge>。Multiplex<(Telemetry, TelemetryV2, Console)>。struct VehicleV2 : Host（新しい世代）。カードから下部の黄色の帯へ矢印が進みます。帯には次のように書かれています：各ホストのために、そのホストの各言語で生成され、ワイヤー上のバイトは同じ。pack が何を意味し、状態が何を始めるかは、スマートマージが保持する挿入ポイントの中で、自分のコードが定義します。](docs/img/readme-hand-vs-declared.ja-JP.svg)

<a id="the-code-you-no-longer-write"></a>
### もう書く必要のないコード

| システムに必要なもの | 手で書く場合 | AdHoc での宣言 | 詳細 |
|:--|:--|:--|:--|
| **あらゆる言語で、メッセージをバイトとして扱う** | メッセージと言語ごとのエンコーダーとデコーダー。テストで整合を保つ | `class Order { long item; [MinMax(1, 100)] byte quantity; }`：両端のコード（各ホストの各言語）。`quantity` はワイヤー上で 7 ビットを使います。 | [設計されたバイト](#designed-bytes-encodings-that-follow-your-declarations) |
| **ディスパッチとメッセージの順序** | 型フィールドによる switch と、各ハンドラーがチェックするフラグ（両側） | `[L____________<Shopping, Login>] struct Start { }`：両端のために生成される 1 つの状態マシン。状態が許可しない pack は拒否されます。 | [対話](#conversations-connections-actors-states-rpc) |
| **リクエストと応答** | 相関 ID、保留中の呼び出しのマップ、後始末 | `(L____________, Pong) ping(Ping req);`：応答は状態に照らしてチェックされ、リクエストを送信したコードに届く | [対話](#conversations-connections-actors-states-rpc) |
| **切断された接続** | 再接続、セッションの復元、確認応答、再送キュー、重複排除 | `[Resumable(30 * 60)]` は、失われたセッションを最大 30 分保留します。`Resumable<Client, Client.Order>` により、注文は 1 回だけ順番どおりに届きます。 | [セッション](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **損失のある無線回線** | シーケンス番号、確認応答、再送ウィンドウ | `[UDP<Samples>(10 * 60)]`：UDP 上で、サンプル以外のすべての pack が配信保証付き | [セッション](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **大きなペイロードとライブのペイロード** | メモリ上の本文全体、一時ファイル、手作業のチャンク分割 | `[S(200_000)] Stream feed;`：宣言した上限まで（ここでは 200 000 バイト）。データは、接続の 2 つの固定バッファーを通って自分のデータソースから自分のデータシンクへ進み、全体がメモリ上に置かれることはありません。 | [ストリーム](#streams-any-size-through-fixed-buffers) |
| **圧縮と暗号化** | 呼び出し箇所ごとのラッパーコード | pack、pack・文字列・`Stream` を保持するフィールド、または接続全体に付ける `[Zstd, ChaCha20]` | [変換チェーン](#transform-chains-compression-and-encryption-as-attributes) |
| **ストアとアーカイブ** | 復号、デコード、格納、そして出力時の再エンコード。その結果、ストアには schema と鍵が必要になります。 | `[ToStream<FromCamera>] Snapshot snapshot;`：ストアは、解析することのない生のバイトを受け取ります。`[FromStream<…>]` がそれを先へ送り、遠端は `Snapshot` を受け取ります。 | [trim](#trims-stores-that-keep-bytes-they-never-parse) |
| **ゲートウェイとプロキシ** | 解析して再びシリアル化し、鍵を保持し、変更のたびに再ビルドが必要なプロキシ | `VirtuallyConnects<Operator, Fleet, Edge>`：`Edge` 上の生成された中継がバイトを転送し、デコードしない | [仮想接続](#virtual-connections-and-relays-middle-tiers-that-cannot-read) |
| **1 つのポートで多くのサービス** | 前段のルーター、またはサービスごとのポート | `Multiplex<(Telemetry, TelemetryV2, Console)>`：ソケットの最初のバイトが接続を選択する。`HTTP<Host>` を含めると、同じポートがブラウザー向けのページと WebSocket も提供する | [多重化](#multiplexing-one-port-many-peers-many-generations) |
| **運用中のバージョン** | バージョンフィールドと、各ハンドラーの `if (version >= 3)` | 新しい世代は、独自の接続を持つ新しいホストです。古いホストは凍結されたままです。両方のホストが 1 つのポートを使います。 | [進化](#evolution-a-new-generation-is-a-new-host) |
| **クラスター独自のプロトコル** | クラスターのサーバー間の通信のための、2 つ目の内部プロトコル | `Connects<Fleet, Fleet>`：同じ型の 2 つのホストが、それぞれのクライアントと並ぶ | [解決策 R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) |
| **再生成後の自分のコード** | 新しいバージョンごとのコピー＆ペーストと、編集がどのプログラムを壊すかの推測 | 挿入ポイントとスマートマージが、バックアップ付きで自分のコードを保持します。`AdHocAgent .\MyProtocol.cs~` は、編集が影響するホストを示します。 | [デプロイ](#deployment-routes-smart-merge-backups) · [影響レポート](#impact-report-which-hosts-an-edit-reaches) |

自分で書くのは、ほかの誰にも書けないコードだけです：

- 受信した pack が何を意味するか
- 対話がある状態に入ったときに何が始まるか
- タイムアウトが何をするか
- 自分のデータ構造

AdHoc は、生成されたオブジェクトにコピーせずに、これらの構造から直接シリアル化することもできます（[ホスト](#hosts-generated-objects-or-your-own-structures)）。

pack はネットワークのためだけのものではありません。接続を通して pack を送信する生成されたコードは、pack を自分の保存形式で書き込み、読み戻すこともできます。

<a id="where-adhoc-pays-off"></a>
### AdHoc が効果を発揮する場面

![3 つの世界での同じ宣言。日常的な問題を並べた 3 つの列があり、各問題には既製の解決策の番号が付いています。列 1：デバイスと現場。デバイス上の言語は C、C++、Rust、Go、C#、Java。各バイトが電波占有時間を消費する（R13）。通信断でもイベントを失わない（R4）。確実なコマンド、最新のサンプル（R5）。世代があり、バージョンフィールドはない（R2）。任意のサイズの OTA 更新（R10）。アーム時だけ動く（R14）。アラートに道を譲る動画（R19）。再同期するシリアル回線（R22）。列 2：バックエンドとクラスター。サーバーは TypeScript 以外の任意の言語。1 つの公開ポート、多くのサービス（R3）。同じポートでのクラスタープロトコル（R16）。読み取れないバイトを格納する（R1）。1 回圧縮し、ファンアウトする（R11）。ペイロードを見ない監査（R17）。各ロールは自身のメッセージを見る（R12）。自分の構造体への取り込み（R15）。1 つの pack、多くの受信者（R20）。格納とブロードキャストを同時に（R21）。列 3：アプリとブラウザー。クライアントは各言語。ライブダッシュボード、双方向のプッシュ（R7）。進捗、キャンセル、期限付きのジョブ（R8）。リース付きの購読（R9）。ルーム、プレゼンス、順番交代（R18）。ゲートウェイ経由のプライベートホスト（R6）。不安定なネットワークでも注文が残る（R4）。コマンドを待たせない動画（R19）。各プレイヤーに 1 ティック（R20）。列の下では、オレンジ色のバー（1 つの記述、1 つの C# ファイル）が黄色のバー（10 言語の生成されたコード、1 つのプロトコル、同じバイト）に流れ込みます。黄色のバーは 3 つの列すべてに流れ込みます。脚注には次のように書かれています：デバイス（ファームウェア、ゲートウェイ、産業用 PC、車載コンピューター）の言語は C、C++、Rust、Go、C#、Java。TypeScript ホストは常に発信します。](docs/img/readme-domains.ja-JP.svg)

同じ小さな宣言のセットが、デバイス、バックエンド、アプリの問題を解決します。以下の各問題には[既製の解決策](#ready-solutions)があり、宣言、実行時の動作、制限を示しています：

- **デバイスと現場。** [ごく少ないバイトでのテレメトリ](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
  [セルラー通信断でもイベントを失わない](#r4-a-client-that-never-loses-an-order-or-an-event) ·
  [重要な pack を配信保証する UDP](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
  [バージョンフィールドのないファームウェアの世代](#r2-versioning-without-version-fields) ·
  [任意のサイズの OTA 更新](#r10-files-media-and-ota-updates-of-any-size-resumable) ·
  [順番外のコマンドを受け付けない](#r14-protocol-enforced-workflows-no-command-out-of-order)。デバイス側のホストは、ファームウェア、ゲートウェイ、産業用 PC、車載コンピューター、またはサービス用ノート PC です。C、C++、Rust、Go、C#、Java で書かれます。
- **バックエンドとクラスター。** [1 つの公開ポート](#r3-one-public-port-for-many-services) ·
  [同じポートでのクラスターメッシュ](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
  [読み取れないバイトを保持するオブジェクトストレージ](#r1-object-storage-that-keeps-bytes-it-cannot-read) ·
  [1 回だけ圧縮するログブローカー](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
  [ペイロードを見ない監査層](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
  [必要なことだけを知るホスト](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
  [自分の構造体への取り込み](#r15-ingest-straight-into-your-own-data-structures)。
- **アプリとブラウザー。** [ライブダッシュボード](#r7-live-dashboards-and-consoles-in-the-browser) ·
  [長時間のジョブ](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
  [ファンアウト付きの購読](#r9-fan-out-subscriptions-with-leases) ·
  [チャットと共同作業](#r18-chat-and-collaboration-rooms-presence-turn-taking) ·
  [schema の更新が決して必要ないゲートウェイ](#r6-a-gateway-that-never-needs-a-schema-update)。

AdHoc は、自分がデプロイし、一覧にできるピアの間で、大量のデータを送信するシステムのために作られています。代表的な用途分野は、取引と市場データ、ゲームサーバー、テレメトリと IoT、産業用と科学用のデータ収集です。ほかの代表的な用途分野は、リアルタイム分析、ストリーミングメディア、電気通信、バックオフィスシステム、互いに通信するサービスです。AdHoc 自身のプロトコル（AdHocAgent とジェネレーターの間の回線）も AdHoc 記述です：[`AdhocProtocol.cs`](AdhocProtocol.cs)。[AdHoc が適さない場合](#when-adhoc-is-not-the-right-tool)では、AdHoc が誤った選択となる場面を述べます。

<a id="how-adhoc-is-organized"></a>
## AdHoc の構成

*パイプライン：**記述 → AdHocAgent → ジェネレーター → ホストごとのコード → デプロイ → ランタイム** · モデル：**プロジェクト → ホスト → 接続 →
Actor → 状態 → 分岐 → pack → フィールド → バイト***

次の 3 つの図で、AdHoc の全体を説明します：

- 記述をコードに変換するパイプライン
- 記述の各部分を示すモデル
- 生成されたコードが動作するランタイム

3 つの図の後で、完全な記述を 1 行ずつ説明します。

<a id="the-pipeline-a-description-in-code-for-every-host-out"></a>
### パイプライン：記述を入力し、すべてのホストのコードを出力する

![U 字型の AdHoc パイプライン。左が自分のコンピューターで、右が AdHoc クラウドです。上の行はサーバーへ進みます。1：記述ファイル MyProtocol.cs。.NET プロジェクト内の通常の C# ファイルで、IDE がチェックします。2：AdHocAgent。Roslyn でファイルをコンパイルし、AdHoc の規則をチェックします。最初のエラーで停止し、番号テーブルをファイルに書き戻します。「アップロード：記述 + UUID」というラベルの矢印がクラウドへ進みます。その注記には「記述が合格するまで、何もマシンから出ていかない」と書かれています。3：ジェネレーター（クラウドサービス）。各ホストのコードを、そのホストの各言語で作ります。言語は C から Python までの 10 言語です。下の行は戻ってきます。4：受信フォルダー。言語ごと、ホストごとに 1 つのフォルダーがあります。ホストフォルダーには gen、lib、demo が入っています。5：デプロイ。MyProtocol.md が制御します。ファイルを自分のフォルダーにルーティングし、スマートマージで自分のコードを保持し、復元スクリプト付きのバックアップを作ります。6：自分のプロジェクト。各プロジェクトを gen、lib、自分のコードからビルドします。破線の矢印が自分のプロジェクトから記述へ戻り、次のテキストが付いています：記述を変更した？ステップ 2-5 を再び実行。下には、実行時の様子として、C# の Server と TypeScript の Client が、接続を通してバイトとして pack を互いに送信しています。色は所有者を示します：オレンジは自分のもの、灰色は AdHocAgent、紫は AdHoc サービス、黄色は生成されたものです。](docs/img/dev-01-pipeline.ja-JP.svg)

| ステップ | 場所 | 起こること |
|:--|:--|:--|
| **1. 記述** | 自分の IDE | .NET プロジェクト内の通常の C# ファイルです。[`Meta.cs`](src/Meta.cs) の AdHoc の語彙（`Host`、`Connects<L, R>`、分岐属性、フィールド属性）を使って書きます。IDE は入力中にこのファイルをコンパイルしてチェックします。 |
| **2. AdHocAgent** | 自分のコンピューター | AdHocAgent は Roslyn で記述をコンパイルし、すべての AdHoc の規則に照らしてチェックし、最初のエラーで停止します。記述にエラーがなくなるまで、コンピューターから何も送信しません。<br>AdHocAgent は、**番号テーブル**もファイルに書き戻します：pack、ホスト、接続、Actor、状態の ID です。 |
| **3. ジェネレーター** | AdHoc クラウド、または申請に応じて自分のネットワーク内のデバイス | AdHocAgent は個人用の揮発性 UUID でサインインし、記述をアップロードします。ジェネレーターは、各ホストのコードを、そのホストの各言語で書きます。<br>デバイスは同じジェネレーターを実行し、記述と生成されたコードは自分のネットワーク内にとどまります。 |
| **4. 受信フォルダー** | 自分のコンピューター | 言語ごとに 1 つのフォルダー（`InCS`、`InJAVA`、`InTS`）があり、その中に、その言語のホストごとに 1 つのフォルダーがあります。ホストフォルダーには、`gen/`（プロトコルのコード）、`lib/`（ランタイムライブラリ）、`LICENSE-GRANT.md` が入っています。 |
| **5. デプロイ** | 自分のプロジェクト | Markdown の指示ファイルが、受信したファイルをプロジェクトにルーティングします。**スマートマージ**は、**挿入ポイント**の中の自分のコードを新しいファイルに移します。デプロイがファイルを上書きまたは削除する前に、AdHocAgent はそれらのバックアップコピーを、復元スクリプト付きで作成します。 |
| **6. ランタイム** | 自分のプログラム | 各ホストは自分のプログラムです。生成されたコード、ランタイムライブラリ、自分のコードからビルドします。 |

記述が変わったら、ステップ 2 から 5 を再び実行します。その前に、`AdHocAgent .\MyProtocol.cs~` で、変更が影響するホストを知ることができます（[影響レポート](#impact-report-which-hosts-an-edit-reaches)）。

→ MANUAL：[パイプライン](MANUAL.ja-JP.md#the-pipeline-from-a-description-to-running-code) · [AdHocAgent](MANUAL.ja-JP.md#adhocagent) ·
[AdHoc が各ホストに対して生成するもの](MANUAL.ja-JP.md#what-adhoc-generates-for-each-host) ·
[デプロイとスマートマージ](MANUAL.ja-JP.md#deployment-and-smart-merge)

<a id="the-model-nine-layers-from-the-project-down-to-the-bytes"></a>
### モデル：プロジェクトからバイトまでの 9 つの層

![9 つの層のはしごとして示した AdHoc のモデル（上から下へ）。各層は、それを宣言する C# の構文要素を示します。プロジェクト：interface Telemetry、システム全体。ホスト：struct Sensor : Host、1 つのプログラムとその言語。接続：interface Link : Connects<Sensor, Collector>、2 つのホスト間のつながり。Actor：interface Name : Actor、1 つの対話（多数が同時に実行される）。状態：struct Idle { }、今誰が何を送信できるかを示すステップ。分岐：[L____________<Waiting, Sensor.Reading>]、一方の側が送信できる pack と次の状態。pack：class Reading、ワイヤーに載る単位。フィールド：[MinMax(-40, 125)] short celsius、位置で識別される型付きの値。バイト：ワイヤー ID とその後のフィールドを並べた帯。括弧は段を 3 つのグループにまとめます：トポロジー（誰が存在し、誰が通信するか）、対話（いつ何を送信できるか）、データ（何を送信するか）。紫の 2 本の破線矢印が pack の段で終わります。1 本は分岐の段から来て、「pack を選択する」というラベルが付いています。もう 1 本はホストの段から来て、「pack を宣言する（またはプロジェクトが宣言する）」というラベルが付いています。注記には次のように書かれています：分岐は pack を含みません。分岐は、プロジェクトまたはホストの中で、すべての接続の外側に宣言された pack を選択します。](docs/img/dev-01-model-layers.ja-JP.svg)

| | 層 | 宣言の方法 | 内容 |
|:--|:--|:--|:--|
| **トポロジー** | プロジェクト | 名前空間内の最上位の `interface` | システム全体と、そのすべての部分のプロトコル |
| | ホスト | `struct Server : Host`（言語はドキュメントコメントで指定） | システムの 1 つのプログラム |
| | 接続 | `interface Link : Connects<Client, Server>` | 2 つのホスト間のつながりと、そこを通して送信されるすべてのもの |
| **対話** | Actor | 接続本体の状態、または `interface Job : Actor` | 1 つの独立した対話。1 つの接続上で、多くの Actor を同時に実行できます。 |
| | 状態 | 空の `struct` | 対話の 1 ステップ：各側が今どの pack を送信できるか |
| | 分岐 | 状態に付ける属性：`[L____________<Next, Packs>]`、`[____________r<Packs>]` | その状態で一方の側が送信できる pack と、その pack の送信後に来る状態 |
| **データ** | pack | `class` | 送信、受信、または格納される単位 |
| | フィールド | インスタンスフィールド：`[MinMax(-40, 125)] short celsius;` | pack 内の型付きの値 |
| | バイト | 生成される | pack のワイヤー ID、その後にフィールド |

このはしごは、単なる層の入れ子ではありません。次の 2 つの規則も適用されます：

- **pack はデータです。** pack はプロジェクトまたはホストの中で、すべての接続の外側に宣言し、分岐はそれを参照するだけです。分岐が pack を送信する場合、その pack には**ワイヤー ID** が付きます：ワイヤー上で pack の前に置かれる番号です。どの分岐も送信しない pack でも、フィールドの型にはなれます。
- **フィールドは位置で識別され、名前は送信されません。** フィールドにはタグもありません。ジェネレーターは、フィールドの 2 つの列を保持します：
  - 単独のプリミティブ型：数値、`bool`、列挙型、Value Pack（値として扱う pack）
  - 文字列、コレクション、pack 型のフィールド、null 許容のフィールド

  各列の中のフィールドの順序がワイヤー形式で、pack とホストの ID は番号テーブルにあります。このため、IDE で pack やホストの名前を変更しても、ワイヤー上では何も変わりません：

  ```csharp
  class Position { float lat; float lon; }                 // デプロイ済み
  class Position { float lon; float lat; }                 // ✗ 別の pack：両端が互いの緯度を経度として読み取る
  class Position { float lat; string? name; float lon; }   // ✗ 別の pack：新しいフィールド（位置は問わない）
  class Place    { float lat; float lon; }                 // ✓ IDE で名前を変更：ワイヤー上では同じ pack
  ```

→ MANUAL：[モデル](MANUAL.ja-JP.md#the-model-from-the-project-down-to-the-bytes) ·
[C# の構文要素から AdHoc のエンティティへ](MANUAL.ja-JP.md#from-c-constructs-to-adhoc-entities) ·
[ワイヤーを変えるものと変えないもの](MANUAL.ja-JP.md#what-changes-the-wire-and-what-does-not) ·
[用語集](MANUAL.ja-JP.md#glossary-of-adhoc-terms)

<a id="the-runtime-generated-code-on-two-buffers-per-connection"></a>
### ランタイム：接続ごとに 2 つのバッファーで動く生成されたコード

![実行時の 1 つのホストを 3 つの層で示します。上の層では、自分のコードが send(pack) を呼び出し、自分のハンドラーを持ちます。中央の層は生成されたコードです。ここには pack の送信キュー、送信器、受信器があります。受信器は ID を pack ハンドラーに対応付け、フィールドをその場で読み取ります。生成されたコードには、現在の状態にある Actor を持つ接続もあり、自分のコード用の #region スロットがあります。下の層はランタイムライブラリです。ここには、bufferSize バイトの送信バッファーと受信バッファーを 1 つずつ持つトランスポート（TCP、WebSocket または UDP）と、ソケットがあります。送信ループはソケットから始まり、ソケットがバイトを要求します。ループは送信器を通ってソケットに戻ります。送信器は、キューの先頭の pack の ID とフィールドを送信バッファーに書き込みます。受信ループは、ソケットから受信バッファーと受信器を通って、Actor と自分のハンドラーに進みます。1 つの pack は、バッファーサイズのチャンク（チャンク 1、チャンク 2、チャンク 3）としてピアホストに送られます。1 つのバイト配列になることはありません。凡例には、各ループが一度に 1 つのイベントを処理し、そのイベントを完了すると書かれています。2 つのループは別々のスレッドで実行できます。ブロックするハンドラーは、そのループを止めます。キャプションには、このパスの常駐メモリは接続ごとに 2 つのバッファーと、シリアライザーとパーサーの小さな状態であると書かれています。これはすべての pack サイズに当てはまります。追加のメモリは、具象 pack のオブジェクト、配信保証のジャーナル、コーデックのコンテキストに使われます。](docs/img/dev-01-runtime.ja-JP.svg)

- **送信するバイトはソケットが引き出します。** `send(pack)` は pack をキューに入れるだけです。ソケットがバイトを受け取れるとき、生成された送信器が pack の ID とフィールドを送信バッファーに直接書き込みます。次の書き込みは、前回止まった位置から続きます。必要であれば、フィールドの途中から続きます。pack が 1 つのバイト配列として存在することはありません。
- **受信器は最初のバイトから処理を始めます。** 受信器は pack ID を読み取り、その pack の生成されたハンドラーを選択します。このハンドラーは、受信バッファー内のそれぞれの位置でフィールドを読み取ります。値の途中でバッファーが終わると、到着した部分は小さなパーサー状態の中で待ちます。
- **メモリは pack のサイズとともに増えません。** 接続には、送信バッファー 1 つ、受信バッファー 1 つ、小さな状態があります。バッファーのサイズは自分のコードで設定します（C# では既定値は 1024 バイトです）。64 バイトのステータスも、1 ギガバイトの `Stream` も、同じ 2 つのバッファーを通ります。pack オブジェクト、配信保証のジャーナル、圧縮ステージと暗号ステージのコンテキストは、別に計上します。
- **2 つのループ、一度に 1 つのイベント。** 各方向は、自分のイベント（pack とタイムアウト）を一度に 1 つずつ処理し、各イベントを完了してから次のイベントに進みます。1 つの方向のハンドラーが競合することはなく、ロックも必要ありません。調整が必要なのは、両方向が共有する状態だけです。
- **`send` は boolean 値を返します。必ず確認してください。** `true` は、pack が送信キューに入ったことを意味します。`false` は、pack がキューに入らず、送信されないことを意味します。多くの場合はキューがいっぱいです。接続が閉じている、または閉じようとしている場合もあります。`false` を決して無視しないでください。キューに空きスロットができるまでループで待つのが正しい場合もあります。接続が閉じたら、待つのをやめます。ただし、それは自分のスレッドでだけ行い、ハンドラーの中では決して行わないでください。多くのランタイム（Java、TypeScript、オペレーティングシステムのないホスト）では、接続のハンドラーを実行するスレッドが、その接続のバイトの送信も行います。空きスロットを待つハンドラーは自分自身を待つことになり、プロセスは止まったままになります。
- **pack の雪崩は 1 つの pack として送ります。** 送信キューのスロット数は固定です（`[SendQueue]`。既定値は 128、TypeScript と Dart では 32）。イベントによっては、一度に大量の pack が雪崩のように生まれます。プレイヤーが群衆の中へテレポートする、クライアントが千件の購読とともに再接続する、走査で多数の変更が見つかる、などです。このような雪崩を 1 つずつ `send` に渡さないでください。まれなピークのためにキューを長くすることもしないでください。プロトコルの設計時にこうしたイベントを見つけ、雪崩全体をコレクションに収める pack を宣言します。要素の種類ごとに配列を 1 つ持たせます。この pack はキューのスロットを 1 つだけ使い、ID も 1 回だけ送られます。どれほど大きくても、ほかの pack と同じように、送信バッファーを一部分ずつ通ります。

ホストのプログラムは 4 つの部分からなります：

- 生成されたコード（生成のたびに置き換えられる）
- ランタイムライブラリ（変更せずにコピーされる）
- 挿入ポイント内の自分のコード（スマートマージが保持する）
- 生成されたコードの周りにある自分のコード（自分のものとして残る）

[自分で書くものと生成されるもの](#what-you-write-and-what-is-generated)を参照してください。[その場で読み取り、メモリは一定](#read-in-place-constant-memory)では、このモデルとテキスト本体全体を扱う方式を比較します。[ランタイムエンジン](#the-runtime-engine-bytes-pulled-through-two-buffers)では、タイミングとスレッドを説明します。

→ MANUAL：[ランタイムモデル：方向ごとに 1 つのバッファー](MANUAL.ja-JP.md#the-runtime-model-one-buffer-per-direction) ·
[実行時の生成されたコードと自分のコード](MANUAL.ja-JP.md#generated-code-and-your-code-at-runtime)

<a id="what-a-description-looks-like"></a>
### 記述はどのようなものか

[このページの冒頭のショップ](#adhoc)は、AdHocAgent のすべてのチェックに合格する完全な記述です。次のリストは、各部分が何になり、実行時に何が起こるかを示します：

![Shop の記述が何になるかを示します。左側は、波かっこ、ドキュメントコメント、番号テーブルを省いた短い形の記述です。これは「Shop.cs：システム全体」というタイトルのオレンジ色のコードカードで、番号付きのマーカーが 7 つあります。1：struct Client : Host、InTS と InCS。2：struct Server : Host、InJAVA。3：class Order 内の [MinMax(1, 100)] byte quantity。4：interface Link : Connects<Client, Server> に付いた [Resumable(30 * 60)]。5：状態 Start の分岐属性 [L____________<Shopping, Client.Login>]。6：RPC の行 (L____________, Pong) ping(Ping req)。7：interface Orders : Resumable<Client, Client.Order>。右側は、生成されるものと実行時に起こることです。上部には黄色のホストカードが 3 つあります：TypeScript の Client、C# の Client、Java の Server。各カードには、pack、Link 接続、その状態マシン、ping Actor があります。中央には、両方のホストに生成される 1 つの状態マシンがあります。Start では、クライアントからの Login で Shopping に進みます。Shopping では、クライアントからの Order のループと、サーバーからの Welcome と Accepted のループが状態を保ちます。それ以外の pack はすべて、送信される前に拒否されます。その隣には ping があります：呼び出しごとにプールから取られる 1 つの Actor で、Call、Ping、Reply、Pong、End を通ります。応答は呼び出し元に届きます。その下には、note のない Order のワイヤー上の形が帯で示されています。ID、8 バイトの item、7 ビットを使う 1 バイトの quantity、null ビットの 1 バイトがあります。これは ID の後に 10 バイトで、名前もタグもありません。値のない note のコストは 1 ビットです。最下部はタイムラインです。ソケット 1 では、注文 O1 と O2 が届き、O3 は転送中に失われます。セッションは、Actor、状態、自分のオブジェクト、ジャーナルとともに、最大 30 分間保留されます。ソケット 2 では、クライアントがセッション ID を付けて Login を送信し、サーバーが reclaim を呼び出します。対話は再び Shopping になり、O3 が 1 回だけ再送信されます。サーバーのコードは、O1、O2、O3 をそれぞれ 1 回ずつ、順番どおりに受け取ります。](docs/img/readme-shop-walkthrough.ja-JP.svg)

- **プロジェクトとホスト。** `Shop` はプロジェクトです。その名前空間は、生成されたコードのルート名前空間（またはパッケージ）になります。`Client` と `Server` はホスト、つまりシステムのプログラムです。ホストのドキュメントコメントがその言語を指定します：クライアントは TypeScript と C#、サーバーは Java です。
- **pack。** ここでは各クラスが pack で、各ホストは自分が送信する pack を宣言します。`Ping` と `Pong` は例外です：これらはプロジェクト内で宣言されているので、各ホストが使える共通の pack です。`[MinMax(1, 100)]` は `quantity` に 100 通りの値を与えるので、`quantity` は 7 ビットを使います。すべての文字列と同じく、`note` は値なしにでき、値のない `note` のコストは null ビット 1 つです。note のない `Order` は、pack ID の後に 10 バイトで、フィールド名もタグもありません。内訳は、`item` に 8 バイト、`quantity` のビットに 1 バイト、null ビットに 1 バイトです。
- **接続と分岐。** `Link` は、左ホストの `Client` と右ホストの `Server` を接続します。分岐名の `L` または `l` は左ホストが送信することを、`R` または `r` は右ホストが送信することを意味します。大文字は対話を最初に指定された状態に進め、小文字は状態を保ちます。状態には次の 5 つの形を付けます：

  | 分岐 | 送信する側 | pack の後 |
  |:--|:--|:--|
  | `[l____________<Packs>]` | 左ホスト | 状態は変わらない |
  | `[L____________<Next, Packs>]` | 左ホスト | 両側が `Next` に進む |
  | `[____________r<Packs>]` | 右ホスト | 状態は変わらない |
  | `[____________R<Next, Packs>]` | 右ホスト | 両側が `Next` に進む |
  | `[_____lr_____<Packs>]` | どちらかのホスト | 状態は変わらない |

  `Packs` は 1 つの pack、またはタプル（たとえば `(Order, Cancel)`）です。`Next` には `End`（Actor のインスタンスが終了する）または `Close`（接続が閉じる）も指定できます。
- **状態。** 対話は、最初に宣言された状態 `Start` で始まります。`Start` で送信できるのはクライアントだけで、送信できる pack は `Login` だけです。`Login` は両側を `Shopping` に進めます。`Shopping` では、クライアントが注文を送信し、サーバーが `Welcome`、`Accepted`、`Catalog` を必要なだけ何度でも送信します。両方のホストがこの状態マシンを受け取り、現在の状態が許可しない pack は送信される前に拒否されます。
- **RPC。** `ping` は、リクエストとその応答を 1 行で宣言します。AdHocAgent はこれを、状態 `Call` と `Reply` を持つ独立した Actor に変換します。各呼び出しはプールから取られるインスタンスなので、ショップの対話と同時に多くの呼び出しを進行できます。各 `Pong` は、リクエストを送信したコードに届きます。
- **セッション。** `[Resumable(30 * 60)]` があると、ソケットが失われてもセッションは終了しません。識別されたセッションは、その Actor、その状態、自分のコードが関連付けたオブジェクトとともに、最大 30 分間保留されます。クライアントは再接続し、`Welcome` で受け取ったセッション ID で再びログインします。サーバーの `Login` ハンドラーが `reclaim` を呼び出し、対話は `Shopping` で続きます。
- **配信保証付きの注文。** `Resumable<Client, Client.Order>` により、クライアントは各 `Order` を、サーバーが確認するまでジャーナルに保持します。セッションを取り戻した後、クライアントは転送中に失われた注文を再送信します。サーバーのコードは、各注文を 1 回ずつ、順番どおりに受け取ります。
- **番号テーブル。** 最初の実行で、AdHocAgent は `interface Shop` の上に 2 つのテーブルを書き込みます。1 つ目のテーブルは、pack に番号を付け、分岐が送信する 7 つの pack にワイヤー ID を付けます。2 つ目のテーブルは、プロジェクト、そのホスト、その接続、その Actor に番号を付けます。上に示したコードには、2 つのテーブルも、AdHocAgent が分岐属性に追加する短いマークも示されていません。

`AdHocAgent .\Shop.cs` は 3 つのホストフォルダーを受け取ります：`InTS/Client`、`InCS/Client`、`InJAVA/Server`。各フォルダーには `gen/`、`lib/`、`LICENSE-GRANT.md` が含まれます。このファイルの各部分には、[機能](#capabilities)にそれぞれのセクションがあります。[入門](#getting-started)では、最初の実行を順を追って示します。

→ MANUAL：[記述ファイル](MANUAL.ja-JP.md#the-description-file) · [pack](MANUAL.ja-JP.md#packs) ·
[MinMax でフィールドを狭める](MANUAL.ja-JP.md#narrowing-a-primitive-field-with-minmax) ·
[分岐と分岐属性](MANUAL.ja-JP.md#branches-and-the-branch-attributes) · [RPC メソッド](MANUAL.ja-JP.md#rpc-methods) ·
[識別情報と取り戻し](MANUAL.ja-JP.md#identity-and-reclaim) · [配信保証](MANUAL.ja-JP.md#guaranteed-delivery) ·
[番号テーブル](MANUAL.ja-JP.md#numbers-tables)

<a id="why-a-binary-protocol-not-http"></a>
## HTTP ではなくバイナリプロトコルを使う理由

*2 つのアプローチの比較：テキスト本体を使うリクエスト/レスポンスと、長期間維持される接続上の AdHoc のバイナリ pack。下記の AdHoc の各数値は、[MANUAL.md](MANUAL.ja-JP.md) の規則から計算したものです。*

テキスト本体を使うリクエスト/レスポンスは読みやすく、すぐに始められます。しかし、その代わりにすべてのメッセージにコストがかかります：

- フィールド名が各メッセージに入る
- パーサーが各バイトを何度も読む
- 本体全体がメモリに置かれる
- サーバーは応答することしかできない
- 接続が切れた後、一部のリクエストの結果がわからない

AdHoc は別のアプローチを使います。pack はバイナリで、両端がそのレイアウトを事前に知っており、1 つの接続が対話全体を運びます。AdHoc は、これをテキストのアプローチと同じくらい簡単にするコードを生成します。

| | リクエスト/レスポンス、テキスト本体 | AdHoc |
|:--|:--|:--|
| ワイヤー上のフィールド | 名前と、それに続くテキストで書かれた値 | 値だけ（宣言された範囲に必要なビット数で） |
| メッセージの読み取り方 | 本体のバッファリング、トークン化、名前の照合、数字の変換、オブジェクトの構築 | 各フィールドを、到着した時点で受信バッファーから読み取る |
| メッセージ用のメモリ | メッセージとともに増える | 接続ごとに固定の 2 つのバッファー（どのサイズでも同じ） |
| 送信できる側 | クライアントが尋ね、サーバーが答える | 各側が、多くの対話で同時に |
| やり取りの規則 | 各ハンドラーで手作業で再びチェックする | 生成された 1 つの状態マシン（両端で同じ） |
| 接続の切断 | 結果が不明なリクエスト、再試行、重複 | セッションは保留され、その後続きます。選択した pack は 1 回ずつ、順番どおりに届きます。 |
| 大きなデータ、終わりのないデータ | 本体全体です。バイナリの内容はテキストとして再びエンコードされます。 | チャンクに分けた `Stream` フィールド（同じ 2 つのバッファーを通る） |
| ルーティングとバージョン | 各リクエストにホスト、パス、バージョン | 共有ポートでは、ソケットごとに 1 バイトです。専用のポートでは何もありません。 |

<a id="fewer-bytes-on-the-wire"></a>
### ワイヤー上のバイトが少ない

ワイヤー上の pack は、ID とそれに続くフィールドだけです。すき間も、名前も、タグも、長さもありません。フィールドは位置で識別され、宣言された範囲がその幅を決めます。次の `Reading` pack は、MANUAL にある実例です：

```csharp
class Reading
{
    string?                 label;
    ushort                  sensor;
    [MinMax(-11, 75)] short celsius;   // 87 通りの値：7 ビット
    bool                    alarm;     // 1 ビット
    [X(2_000, 20_000)] int  pressure;  // 20 000 を基準に測る varint
    uint?                   sequence;  // 値なし：null ビット 1 つ
    [D(16)] ushort[,]       samples;   // 最大 16 項目：1 バイトの長さ
}
```

`label = "ok"`、`sensor = 513`、`celsius = 20`、`alarm = true`、`pressure = 20 001`、`samples = [1, 2]` を設定し、`sequence` は値なしのままにします。このとき pack は、1 バイトの pack ID を含めて **15 バイト**です。同じデータをテキスト本体にすると **86 バイト**です：`{"label":"ok","sensor":513,"celsius":20,"alarm":true,"pressure":20001,"samples":[1,2]}`。このうち 56 バイトは、引用符とコロンを含むフィールド名です。この本体をリクエストとして送信すると、最小限のリクエスト行とヘッダーも必要です：`POST /r HTTP/1.1`、`Host: h`、`Content-Length: 86`（49 バイト）。このリクエストへの最小限の応答は `HTTP/1.1 204 No Content`（27 バイト）です。合計は **162 バイト**で、10 倍を超えます。

![1 つの Reading を 2 つの方法で送信した場合を、同じ縮尺で示します。上部は 162 バイトのリクエスト/レスポンスのやり取りです。49 バイトの最小限のリクエスト行とヘッダー、86 バイトのテキスト本体、27 バイトの最小限の応答からなります。テキスト本体のうち 56 バイトは、引用符とコロンを含むフィールド名です。下部は、同じ Reading を 15 バイトの AdHoc pack として、1 バイトずつ拡大して示します。pack ID、2 バイトの sensor、1 バイトのビットフィールドに入った celsius と alarm があります。次に、pressure の長さビットを持つ 2 つ目のビットフィールドのバイト、pressure のペイロード 1 バイト、null ビットのバイトがあります。最後は 3 バイトの label「ok」と 5 バイトの samples です。プロトコルが応答を宣言していなければ、AdHoc は応答を送信しません。](docs/img/readme-bytes-vs-text.ja-JP.svg)

15 バイトになるのは、次の規則によるものです：

- **プリミティブフィールドの幅を決めるのは、型ではなく範囲です。** `[MinMax]` は `value - min` を格納します。範囲の幅が 128 未満なら、数ビットのビットフィールドになり、pack のほかのビットフィールドとまとめて詰め込まれます。幅が 255 までなら 1 バイトを使います。それより広い幅では、必要なバイト数ちょうどを使います：80 000 通りの値は 3 バイトを使います。
- **varint は値が集まる点を基準に測ります。** `[A]`、`[V]`、`[X]` は、下限、上限、中心のいずれかを指定します。ワイヤーに載るのは、その点からの距離だけです。`pressure = 20 001` のコストはペイロード 1 バイトと長さビット 1 つですが、テキストの `20001` は 5 バイトです。宣言された範囲は厳格な制限です。`[X]` では、境界が先で、中心が後です：

  ```csharp
  [A(1_000, 9_000)]  short chunk_len;   // 多くは下限 1 000 の近く。value - 1 000 として送信
  [V(30_000, 0)]     int   lease;       // 多くは上限 30 000 の近く。30 000 - value として送信
  [X(2_000, 20_000)] int   pressure;    // ✓ 20 000 を中心に 18 000 … 22 000
  [X(50, 20_000)]    int   pressure;    // ✗ 19 950 … 20 050 だけで、しかも拒否される：1 バイトに収まる幅には [MinMax] を使う
  ```
- **値は本来の幅を保ちます。** `DateTime` は 6 バイトですが、テキストの `2026-10-04T20:57:49.014Z` は 24 バイトです。精度 1 秒で 50 年分の `DateTimeDef` は 4 バイトです。`[D(32)] Binary[]` に入れた SHA-256 はちょうど 32 バイトですが、16 進テキストでは 64 バイトです。値がない場合のコストは、null ビット 1 つ、またはビットフィールドの予備コード値 1 つです。
- **小さな pack は 1 つの整数になります。** pack のフィールドが 64 ビットに収まる場合、その pack は Value Pack です。ジェネレーターはこれを、オブジェクトを持たない単一のプリミティブとして実装します（TypeScript では 53 ビットに収まる間だけ）。Value Pack は、どの言語でも同じバイトを書き込みます。

→ MANUAL：[ワイヤー上の pack のレイアウト](MANUAL.ja-JP.md#the-layout-of-a-pack-on-the-wire) ·
[MinMax でフィールドを狭める](MANUAL.ja-JP.md#narrowing-a-primitive-field-with-minmax) ·
[varint](MANUAL.ja-JP.md#varint-declaring-where-values-cluster) · [時間型](MANUAL.ja-JP.md#time-types) · [Binary](MANUAL.ja-JP.md#binary) ·
[値がない場合](MANUAL.ja-JP.md#absent-values-on-the-wire) · [Value Pack](MANUAL.ja-JP.md#value-packs)

<a id="read-in-place-constant-memory"></a>
### その場で読み取り、メモリは一定

通常、受信器はテキスト本体を何度も走査して読み取ります。受信器は次のことを行います：

- 本体全体を待つ
- 本体をトークン化する
- 名前でキーを探す
- 数字を変換する
- 文字列のエスケープを解除する
- 汎用のツリーを構築する
- ツリーを型付きオブジェクトにコピーする

走査のたびに各バイトを読み直し、ほとんどの走査でメモリを割り当てます。

AdHoc の受信器の走査は 1 回だけです。受信器は pack ID を読み取り、生成されたハンドラーを選択します。ハンドラーは各フィールドを、宣言された位置で受信バッファーから直接読み取ります。デコードが pack 全体を待つことはありません。文字列は UTF-16 コード単位としてワイヤーに載り、各コード単位は小さな varint になります。このため、文字列が UTF-8 に変換され、また元に戻されることはありません。

送信器も、逆の方向に同じしくみで動きます。`send` は pack をキューに入れるだけで、ソケットがバイトを受け取れるときに、送信器が pack を送信バッファーに書き込みます。ランタイムは、送信前にも受信後にも、シリアル化された pack 全体のバイト配列を作りません。どちらの方向も、ソケットバッファーの一部分ずつ処理します。このバッファーは **256 バイト**まで小さくできます。1 GB の pack も、10 バイトの pack と同じように 256 バイトのバッファーを通ります。

抽象 pack には、生成されたオブジェクトがまったくありません。pack を送信するとき、生成されたコードは各フィールドを自分の構造体から読み取ります。pack を受信するとき、生成されたコードは各フィールドを自分の構造体に書き込みます。

![左から右へ進む 2 つの受信パスです。テキストのパスには次のステージがあります：ソケット、バッファー内の本体全体、トークナイザー、名前によるキーの照合、数字の変換とエスケープ解除。その後に、汎用のツリー、型付きオブジェクト、検証が続きます。メモリを割り当てるステージ、またはバイトを再びコピーするステージには、それぞれ赤い点があります。AdHoc のパスには次のステージがあります：ソケット、再利用される 1 つの受信バッファー、生成されたハンドラーを選択する pack ID。次に、各フィールドが宣言された位置で読み取られ、自分のオブジェクトに入るか、自分のセッターを通ります。値の途中でバッファーが終わると、到着した部分は小さなパーサー状態の中で待ちます。](docs/img/readme-parse-paths.ja-JP.svg)

このため、メモリは pack ではなく接続によって決まります。接続には送信バッファーと受信バッファーが 1 つずつあり、そのサイズは自分のコードで選択します（C# では既定値は 1024 バイトです）。ランタイムは、どちらの方向でも、pack のサイズのバッファーを割り当てることはありません。1 GB の `Stream` フィールドも、15 バイトの `Reading` と同じ 2 つのバッファーを使います。シリアル化のパスでは、1 KB のバッファーを持つ 10 000 の接続が約 20 MB を使います。

pack は、各ホストのメモリより大きくてもかまいません。これを可能にするには、pack の大部分を `Stream` フィールドに入れるか、自分のコードが少しずつ埋める抽象 pack に入れます。データシンクがそれ以上データを受け取れないとき、トランスポートはソケットからの読み取りを止めます。そのとき、読み取られていないデータは、メモリではなくネットワーク内で待ちます。

![1 つのメッセージに使うメモリを、メッセージのサイズと比べて示します。どちらの軸も 1 KB から 1 GB までの対数目盛です。テキスト本体全体は右上がりの対角線です：メモリはメッセージとともに増えます。AdHoc は、接続ごとに 2 つのバッファーの高さにある水平な線です。横のパネルには次の事実が書かれています。1 KB のバッファーを持つ 10 000 の接続は約 20 MB を使います。1 GB の Stream フィールドも同じ 2 つのバッファーを使います。データシンクがいっぱいになると読み取りが止まるので、データはネットワーク内で待ちます。pack オブジェクト、配信ジャーナル、コーデックのコンテキストは別に計上します。](docs/img/readme-constant-memory.ja-JP.svg)

一部のメモリはこのパスの外にあり、MANUAL にその一覧があります：

- 具象 pack のオブジェクト
- 配信保証のジャーナル
- 圧縮ステージと暗号ステージのコンテキスト

→ MANUAL：[ランタイムモデル：方向ごとに 1 つのバッファー](MANUAL.ja-JP.md#the-runtime-model-one-buffer-per-direction) ·
[受信](MANUAL.ja-JP.md#receiving-bytes-are-consumed-where-they-land) · [送信](MANUAL.ja-JP.md#sending-the-transport-pulls-the-bytes) ·
[シリアル化の経路上のメモリ](MANUAL.ja-JP.md#memory-on-the-serialization-path) ·
[ワイヤー上の文字列](MANUAL.ja-JP.md#strings-and-lengths-on-the-wire) ·
[抽象 pack](MANUAL.ja-JP.md#abstract---your-code-holds-the-data)

<a id="both-sides-speak-many-conversations-at-once"></a>
### 両側が送信し、多くの対話が同時に進む

リクエスト/レスポンスでは、最初に送信できるのはクライアントだけです。サーバーのイベントを受け取るには、クライアントはポーリングするか、リクエストを開いたままにするか、独自のプロトコルとログインを持つ 2 つ目のチャネルを使う必要があります。並行する操作は並行するリクエストになり、自分のコードでそれらを手作業で応答に対応付ける必要があります。

AdHoc の接続では、各分岐が送信する側を指定します。`l`/`L` は左ホスト、`r`/`R` は右ホスト、`_____lr_____` はどちらかのホストです。関数グループ Actor は、常に使える一方向の関数を各側に提供します。作成したり追跡したりする Actor のインスタンスはありません：

```csharp
interface Notify : Actor
{
    [____________r<(Note, Alert)>]   // サーバーが任意のタイミングでプッシュする
    struct Messages { }

    [l____________<Flag>]            // デバイスが任意のタイミングで送信する
    struct Flags { }
}
```

1 つの接続上の多くの Actor は、それぞれ独立した対話です。たとえば、同じソケット上で、ファイル転送を 1 つの Actor で、チャットを別の Actor で実行できます。

リクエスト/レスポンスが適している場合は、`(L____________, Pong) ping(Ping req);` のような RPC メソッドを使います。プールに準備済みのインスタンスがあれば、どちらの側も呼び出しごとに Actor オブジェクトを割り当てません。リクエストを送信する側をサーバーにすることもできます。

![2 つのタイムラインです。左はリクエスト/レスポンスです。クライアントはサーバーを何度もポーリングします。あるポーリングでは新しいものが何も見つかりません。次に、サーバーでイベントが発生し、そのイベントは次のポーリングで取得されるまで待ちます（砂時計がこれを示します）。代わりの方法は、独自のプロトコルとログインを持つ 2 つ目のチャネルです。右は、デバイスとサーバーの間の 1 つの AdHoc 接続です。pack は両方向に混在して流れ、対話ごとに色が分かれています。ログインと Reading は Actor0 にあります。サーバーからの Note と Alert、デバイスからの Flag は、Notify 関数グループにあります。Job、Progress、Done は、ステートフルなジョブにあります。ping 呼び出しには、その Pong 応答があります。これらはすべて 1 つのソケット上を流れ、ログインは 1 回で、ポーリングはありません。](docs/img/readme-push-vs-request.ja-JP.svg)

→ MANUAL：[分岐と分岐属性](MANUAL.ja-JP.md#branches-and-the-branch-attributes) ·
[関数グループ Actor](MANUAL.ja-JP.md#function-group-actor) ·
[Actor：独立した対話](MANUAL.ja-JP.md#actors-independent-conversations-on-one-connection) ·
[RPC メソッド](MANUAL.ja-JP.md#rpc-methods) · [4 種類の Actor](MANUAL.ja-JP.md#four-kinds-of-actor)

<a id="a-conversation-with-rules-not-stateless-calls"></a>
### ステートレスな呼び出しではなく、規則を持つ対話

ステートレスな呼び出しは自身のコンテキストを自分で運ぶため、各ハンドラーは同じチェックを手作業で繰り返す必要があります。このクライアントはログインしていますか？このステップは今許可されていますか？これは前のステップのコピーが遅れて届いたものではありませんか？

AdHoc では、規則は記述の一部です。状態は空の構造体です。分岐は、各側が送信できる pack と、各 pack がどの状態に進めるかを宣言します。両方のホストが同じ生成された状態マシンを受け取り、追加の pack なしで、同じ pack によって次の状態に進みます：

```csharp
interface Work : Actor
{
    int Actor.MaxActiveInstances => 4;   // 1 つの接続で同時に最大 4 つのジョブ

    [____________R<Running, Job>]        // サーバーがジョブを開始する
    struct Start { }

    [l____________<Progress>]            // デバイスが進捗を何回でも報告する
    [L____________<End, Done>]           // ... そしてジョブを終了する
    struct Running { }
}
```

現在の状態は、各 pack を送信前にチェックします。状態がその pack を許可しない場合、状態は pack を `DISCARDED_BYSTATE` として拒否します。受信側では、予期しない ID は受信器のエラーハンドラーに送られます。インスタンスを持つ Actor では、各 pack に 4 ビットの epoch があり、受信器は epoch を使って、前の状態から遅れて届いた pack を破棄します。ハンドラーは次の状態の送信器を受け取るので、次の状態が許可する pack でしか応答できません。`[Deadline]` と `[Idle]` は停滞したインスタンスを終了しますが、接続はそのまま残します。

状態を**主導する**側だけが、対話を次の状態に進められます。主導側とは、その状態で大文字の分岐を持つ側です。相手側は、その状態の据え置き pack しか送信できません。1 つの状態に主導側が 2 つあると競合が起こるため、AdHocAgent はそのような状態を拒否します：

```csharp
[l____________<Progress>]
[L____________<End, Done>]
[____________R<End, Abort>]    // ✗ "has transitions of both sides, L____________ and ____________R: one side leads a state"
struct Running { }

[l____________<Progress>]
[____________r<Abort>]         // ✓ サーバーは要求するだけ：Abort は据え置き pack
[L____________<End, Done>]     //   そして Running を主導するデバイスが状態を終了する
struct Running { }
```

![左はステートレスな呼び出しです：3 つのリクエスト（start、progress、done）があります。各リクエストは、灰色の 1 つの処理を囲んで、オレンジ色の同じ手書きの手順を行います：セッションの読み込み、ログインのチェック、段階のチェック、処理、保存。右は 1 つの AdHoc Actor です。デバイスとサーバーは、それぞれ同じ生成された状態マシン（Start、Running、End）の複製を持ちます。両側は 1 つの Job pack で Start から Running に進みます。Progress では Running にとどまります。Done では End に進み、End がこのペアを解放します。下には赤い × が 2 つあります。1 つ目：Actor がまだ Start にあるときに送信された Done は、送り出される前に DISCARDED_BYSTATE として拒否されます。2 つ目：前の状態から遅れて届いた pack は古い epoch を持つため、受信器がそれを破棄します。](docs/img/readme-conversation-vs-calls.ja-JP.svg)

→ MANUAL：[状態](MANUAL.ja-JP.md#states-the-phases-of-a-conversation) ·
[状態を主導する側](MANUAL.ja-JP.md#the-side-that-leads-a-state) ·
[ジェネレーターが Actor と状態に対して生成するもの](MANUAL.ja-JP.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline と Idle](MANUAL.ja-JP.md#per-instance-timers-deadline-and-idle)

<a id="sessions-and-delivery-that-survive-a-lost-socket"></a>
### ソケットが失われても続くセッションと配信

リクエスト/レスポンスの接続が切れると、一部のリクエストの結果がわかりません。サーバーはそれらを受信したのでしょうか？適用したのでしょうか？再試行のたびに重複が起こりうるため、サービスは冪等性キー、重複排除テーブル、再接続のたびの再ログインを追加します。

`[Resumable(seconds)]` は、セッションをそのソケットから切り離します。識別されたピアのソケットが失われ、自分のコードがそれを閉じたのでなければ、セッションは保留されます。セッションの Actor、その状態、自分のコードがそれらに関連付けたものはすべて、ソケットもバッファーもない状態で残ります。ピアは再接続し、通常どおりログインし、セッションを取り戻して、同じ状態で続けます。

`Resumable<HOST, PACKS>` は、指定した pack に配信保証を追加します：これらの pack は、ソケットが失われても、1 回ずつ順番どおりに届きます。`[UDP(seconds)]` 接続では、すべての pack が両方向で配信保証付きになり、失われてもよい pack だけを列挙します。

```csharp
[Resumable(30 * 60)]                                                // 失われたセッションはピアを 30 分間待つ
interface Link : Connects<Device, Server>
{
    // ... 状態と Actor ...
    interface FromDevice : Resumable<Device, (Reading, Done)> { }   // これらは 1 回ずつ、順番どおりに届く
}
```

生成されたコードは、自分のコードの助けなしに、失われた回線を見つけて修復します：

```csharp
[ReceiveTimeout(30)]                    // ソケット上で 30 秒間沈黙したピアはいなくなったとみなす（宣言しない場合は 60 秒）
interface Chat : Connects<Client, Server> { /* ... */ }
```

- **静かな回線は、切れた回線ではありません。** ハートビートを書く必要はありません。アイドル状態の回線では、生成されたサービス pack `Pulse_`（1 バイト）が、回線が生きていることをピアに知らせます。pack を運んでいる回線は `Pulse_` を送信しません。
- **クライアントは自動的に再接続します。** 保留中のセッションがまだ配信保証付きのバイトを送信する必要がある場合、クライアントはバックオフしながら再び発信します。セッションが回線を必要としているときに、その回線がほとんど使えないほど遅くなった場合にも、クライアントは再び発信します。

→ MANUAL：[接続のタイムアウト](MANUAL.ja-JP.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[クライアントが自分で再び発信する場合](MANUAL.ja-JP.md#when-the-client-dials-again-by-itself)

![2 つのソケットの上にあるセッションです。pack 4 と 5 の転送中に、ソケット 1 が失われます。状態 Working にある Actor を持つセッションは、宣言された秒数まで保留されます。ソケット 2 で、ピアがログインしてセッションを取り戻します。Actor は同じ状態で続きます。pack 4 と 5 は、6 と 7 より前に、送信側のジャーナルから再送信されます。自分のコードは、各 pack を 1 回ずつ、順番どおりに受け取ります。](docs/img/tldr-session.ja-JP.svg)

保証のコストは明確です。送信側は、配信保証付きの各 pack をジャーナルにコピーします。最新のバイトはメモリにあり、システムがそれらをファイルにマップします。それ以外のバイトは、`resumable_megabytes`（既定で 100 MB）を上限として、4 MB のファイルに書き込まれます。

ワイヤー上では、受信側は配信保証付き pack の 64 KiB ごとに `Confirm_` を 1 つ送信します。`Confirm_` は ID だけからなるサービス pack です：ID が 1 バイトなら 1 バイトで、約 0.002 % です。サービス pack はプロジェクト用に自動的に生成されるので、宣言する必要はありません。配信保証付き pack そのものは、保証のためのバイトを運びません。リクエスト/レスポンスでは、15 バイトの測定値の同じ 64 KiB は 4 369 回のリクエストになり、各リクエストが自身の応答を待ちます。

<details>
<summary>クラッシュや電源断の後のジャーナル</summary>

識別されたセッションでは、最初のソケットからジャーナルがファイルに置かれます。クラッシュ、強制終了、再起動の後、次のプロセスはこれらのファイルからセッションを引き継げます。その後、セッションは前のプロセスが止まった位置から続きます。`resumable_megabytes` の隣に `int resumable_sync_ms => 10;` を設定すると、電源断の後でもセッションを続けられます。このとき、ランタイムは次の場合にジャーナルをディスクに同期書き込みします：

- pack が完成し、最後の同期から 10 ms 以上経過したとき
- キューが空になったとき

NVMe ディスクでは、同期のコストは 0.3-0.5 ms で、同期を待つものはありません。`resumable_sync_ms` があれば、電源断で失われうるのは最後の 10 ms の pack だけで、受信側にはこれらの pack が失われたことが知らされます。`resumable_sync_ms` がなければ、電源断でセッションは終了します。

</details>

![15 バイトの配信保証付き pack 64 KiB を確認するコストを、160 バイトを 1 px とする同じ目盛の 2 本の棒で示します。リクエスト/レスポンス：それぞれ 27 バイト以上の応答が 4 369 回で、合計 117 963 バイトです。AdHoc：1 つの Confirm_ サービス pack で、pack ID だけです。これは 1 バイトで、データの約 0.002 パーセントです。この目盛では 1 ピクセルより細くなります。サービス pack はプロジェクト用に生成され、pack そのものは保証のためのバイトを運びません。](docs/img/readme-ack-cost.ja-JP.svg)

→ MANUAL：[セッションとは](MANUAL.ja-JP.md#what-a-session-is) · [セッションを保留する](MANUAL.ja-JP.md#parking-a-session) ·
[識別情報と取り戻し](MANUAL.ja-JP.md#identity-and-reclaim) · [配信保証](MANUAL.ja-JP.md#guaranteed-delivery) ·
[保証のコスト](MANUAL.ja-JP.md#what-the-guarantee-costs) · [UDP 接続](MANUAL.ja-JP.md#udp-connections)

<a id="streams-instead-of-whole-bodies"></a>
### 本体全体ではなくストリーム

リクエスト/レスポンスの本体は、分けられない 1 つの単位です。テキスト本体に入れるバイナリの内容は再びエンコードする必要があり、base64 では 1 GiB が約 1.33 GiB になります。終わりのないライブフィードは、そもそもリクエストに入れられません。

`Stream` フィールドは、チャンクとしてワイヤーに載ります：`[len][data] … [0x0000]`。ランタイムは、自分のデータソースからソケットバッファーに直接読み込み、自分のデータシンクに書き込みます。送信側は最初に合計サイズを知る必要がなく、ストリームはデータソースが終わったときに終わります。フレーミングだけでストリームの終わりがわかるため、中継はストリームを転送でき、ストアはストリームを保持でき、どちらも何もデコードしません。フレーミングのコストはチャンクごとに 2 バイトで、1 KB のバッファーでは約 0.2 % です。`[S(N)]` はストリームに上限を設定し、両側がその上限を適用します。

```csharp
class Upload
{
    [D(+255)]          string name;
    [S(1_000_000_000)] Stream bytes;   // 最大 1 GB、同じ 2 つのソケットバッファーを通る
}
```

![左は、テキスト本体としての 1 GiB のファイルです。base64 で再びエンコードすると、棒が 3 分の 1 長くなります。本体全体が 1 つのメモリの箱に入るか、一時ファイルに書き込まれます。右は、同じファイルを AdHoc の Stream フィールドとして示します。自分のデータソースが、固定サイズの 1 つのソケットバッファーにデータを供給します。チャンクの列が自分のデータシンクに向かい、列は 0x0000 の終端で終わります。各チャンクは、2 バイトの長さと、約 1 バッファー分のデータです。データシンクの前には、サイズ上限のゲート S(N) があります。N バイトを超えると失敗し、両側がこれをチェックします。](docs/img/readme-stream-vs-body.ja-JP.svg)

→ MANUAL：[Stream のフレーミング](MANUAL.ja-JP.md#stream-framing---chunked-and-interruptible) ·
[サイズ上限](MANUAL.ja-JP.md#the-size-cap-of-a-conduit---sn) ·
[実例：任意のサイズのアーカイブ](MANUAL.ja-JP.md#worked-example---delivering-an-archive-of-any-size)

<a id="the-checks-a-server-would-write-by-hand"></a>
### サーバーが手作業で書くはずのチェック

テキストのエンドポイントはどんな入力でも受け付けるため、そのハンドラーは多くのことをチェックする必要があります：

- メッセージの種類
- フィールドが存在し、正しい型であるか
- 文字列とリストの長さ
- 本体のサイズ
- その呼び出しが今許可されているか
- 1 つのクライアントが同時にいくつの操作を実行するか
- タイムアウト

クライアントは、これらのチェックの半分をもう一度行います。

AdHoc では、宣言がチェックになり、そのチェックは自分のハンドラーが pack を受け取る前に実行されます：

| チェック | 由来 |
|:--|:--|
| どのメッセージか | pack ID です。<br>受信器が ID をディスパッチできない場合、受信器は接続を失われた回線として閉じ、再開可能なセッションは保留されます。<br>シリアル回線では、受信器はそのフレームだけを破棄します。 |
| フィールドが存在し、正しい型であるか | レイアウトそのもの：記述が位置、型、null ビットを決める |
| 文字列とコレクションの長さ | `[D(+N)]` と `[D(N)]`（既定値は 255）です。<br>C# のランタイムは、長すぎる文字列を割り当てる前に拒否します。 |
| 生のストリームのサイズ | `[S(N)]`（両側で） |
| 今許可されているか、古くないか | 状態のガード（pack の送信時に `DISCARDED_BYSTATE`）と epoch |
| 並行性 | `MaxActiveInstances` です。<br>ピアが上限より 1 つ多くインスタンスを開くと、そのピアは敵対的とみなされ、接続は中断されます。 |
| 停滞したピアまたはステップ | 接続の `[ReceiveTimeout]`（ピアがいなくなった）と状態の `[ReceiveTimeout]`（ステップが終わらない）、`[TransmitTimeout]`、`[Deadline]`、`[Idle]` |
| 値の範囲 | `MIN` / `MAX` 定数として公開されます。<br>それでも、自分のコードはセッターの前に入力をチェックする必要があります。 |

![到着するバイトから自分のハンドラーまでの、生成されたゲートからなる簡略化した受信パイプラインを、左から右へ示します。ゲート 1：pack ID は既知ですか？ゲート 2：pack は現在の状態で許可されていますか？ゲート 3：Actor のインスタンスは MaxActiveInstances の範囲内で、現在の epoch にありますか？ゲート 4：文字列、コレクション、ストリームは宣言された制限内にありますか？各ゲートの下には赤い出口があります。出口 1：接続が失われた回線として閉じられます。再開可能なセッションは保留されます。シリアル回線では、そのフレームだけが破棄されます。出口 2：エラーハンドラーが報告を受け取ります。出口 3：接続が中断されるか、古い pack が破棄されます。出口 4：オーバーフローとして拒否されます。下にはタイマーの帯があります：ReceiveTimeout、TransmitTimeout、Deadline、Idle。最後に、自分のハンドラーが型付きの pack と次の状態の送信器を受け取ります。](docs/img/readme-checks.ja-JP.svg)

→ MANUAL：[ワイヤー ID によるディスパッチ](MANUAL.ja-JP.md#dispatch-by-wire-id-and-uniqueness) · [文字列](MANUAL.ja-JP.md#strings) ·
[コレクションの制限](MANUAL.ja-JP.md#collection-limits-_defaultmaxlengthof) ·
[Actor インスタンスを開くことと、その上限](MANUAL.ja-JP.md#opening-an-actor-instance-and-its-limit) ·
[接続のタイムアウト](MANUAL.ja-JP.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[範囲定数](MANUAL.ja-JP.md#range-constants-in-the-generated-code)

<a id="routing-paid-once-per-socket"></a>
### ルーティングのコストはソケットごとに 1 回

リクエスト/レスポンスは、各リクエストをホストとパスでルーティングし、バージョンはパスのセグメントかヘッダーに入ります。2 つのバージョンを扱うハンドラーは、バージョンによって処理を分ける必要があります。

AdHoc のマルチプレクサーは、1 つのホストの多くの接続を 1 つのポートで扱います。各ソケットは 1 バイトで始まります：発信するホストの mux id です。このバイトはソケットごとに 1 回だけ送信され、pack ごとに送信されることはありません。このバイトの後、ソケットはその接続の通常の回線になります。

ピアの新しい世代は、専用の接続を持つ新しいホストです。古い世代は凍結されたまま残り、1 つのポートが両方の世代を扱います。その結果、ハンドラーが相手側のバージョンを確認する必要はありません。

```csharp
interface Port : Multiplex<(Link, LinkV1)> { }   // Device と DeviceV1 は同じポートに発信する
```

同じポートで、ブラウザーにも対応できます。マルチプレクサーに `HTTP<Host>` を加えます。これは接続ではありません。このポートがホストのページも送信し、その WebSocket も受け付けることを示します。これで、ブラウザーとネイティブのピアが 1 つのポートを使います。

```csharp
interface LampPort : Multiplex<(Control, HTTP<Lamp>)> { }   // ブラウザー向けのページと WebSocket、Panel 向けの通常の TCP
```

![上部はリクエスト/レスポンスで、リクエストが 1 列に並びます。各リクエストは、本体の前に同じ灰色のルーティングブロック（メソッド、バージョンのセグメントを含むパス、ホスト）で始まります。下部は AdHoc です。多重化ポートは、ソケットごとに 1 バイト（発信ホストの mux id）を読み取り、そのソケットを対応する接続に渡します。Device のバイトは Link に、DeviceV1 のバイトは凍結された LinkV1 に送られます。その後、ソケットは pack だけを運びます。](docs/img/readme-route-once.ja-JP.svg)

→ MANUAL：[多重化されたソケットの最初のバイト](MANUAL.ja-JP.md#the-first-byte-of-a-multiplexed-socket) ·
[ホストの mux id](MANUAL.ja-JP.md#the-mux-id-of-a-host) ·
[多重化ポート上の HTTP](MANUAL.ja-JP.md#http-on-a-multiplexed-port) ·
[1 つのポートの背後にある複数の世代](MANUAL.ja-JP.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[新しい世代は新しいホスト](MANUAL.ja-JP.md#a-new-generation-is-a-new-host)

<a id="middle-tiers-that-carry-what-they-cannot-read"></a>
### 読み取れないものを運ぶ中間層

リクエスト/レスポンスでは、中間のプロキシは通常、トラフィックを復号し、通過するすべてのデータを読み取ります。メッセージを保持するストアは、メッセージを解析するか、テキストのまま保持して読み取りのたびに解析し直します。

AdHoc はこれを別の方法で行います：

- **1 つの属性でトランスポートを暗号化します。** 接続に `[Noise]` を付けます：`[Noise(NoiseAttribute.Pattern.NK)]`、`IK`、`XX`、`KK` のいずれかです。すると、接続の両端は Noise ハンドシェイクで鍵を取り決め、各レコードを ChaCha20-Poly1305 で封印します。静的な鍵は自分のものです：生成された region「The keys of Noise」が、ファイルまたは環境から鍵を返します。`[Noise]` がなければ、トランスポートに追加のコストはありません。TLS はトランスポートの下に入り、`[Noise]` の下にも入ります。TLS は自分のコードで接続ごとに選択します：[暗号化と認証](MANUAL.ja-JP.md#encryption-and-authentication)。
- **TLS か Noise かは、暗号技術ではなく信頼の問題です。** TLS は、両側が互いを知らないときに適しています。その場合、両側は第三者（証明書、認証局、ドメイン名）から信頼を得ます。Noise は、両端とも自分のもので、鍵を自分で配布するときに適しています。鍵はクライアントに組み込まれるか、クライアントが発信するアドレスと一緒に届きます。その場合、更新する証明書も、取り決めるバージョンや暗号アルゴリズムもありません。固定した証明書を使う TLS でも同じ種類の信頼が得られますが、保守の手間が増えます：[何を有効にするかを選ぶ](MANUAL.ja-JP.md#choosing-what-to-switch-on)。
- **内容の圧縮と暗号化は宣言です。** `[Zstd]`、`[ChaCha20]`、自分のステージは、フィールド、pack、接続に付ける属性です。pack が 1024 バイト（既定の制限）より長くなることがない場合、AdHocAgent はその圧縮ステージを削除します。
- **中継は封印されたバイトを転送します。** 仮想接続では、変換チェーンは端から端まで働きます。生成された中継は、schema も鍵も使わず、一定のメモリでバイトを転送します。
- **ストアは読み取れないものを保持します。** trim を使うと、ペイロードが圧縮され暗号化されていても、ストアはそれを生のバイトとして保持できます。遠端は、それでも型付きのオブジェクトを受け取ります。
- **コストは明確です。** pack ごとの暗号は、各 pack に暗号化されない 12 バイトを追加します。`[ChaCha20]` だけでは、機密性は得られますが、完全性は得られません。

→ MANUAL：[暗号の鍵](MANUAL.ja-JP.md#keys-of-a-cipher) · [組み込みステージ](MANUAL.ja-JP.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[組み込みステージが保証すること](MANUAL.ja-JP.md#what-the-built-in-stages-guarantee) ·
[仮想接続と中継](MANUAL.ja-JP.md#virtual-connections-and-relays) · [trim](MANUAL.ja-JP.md#trims)

<a id="where-text-and-requestresponse-still-win"></a>
### テキストとリクエスト/レスポンスが今も有利な場面

フィールドを位置で識別するバイナリプロトコルには、現実のコストがあります：

- **バイトは自分自身を説明しません。** ワイヤー上では、pack ID とフィールドの位置だけがデータを識別します。多重化ポートでは、1 バイト（ホストの mux id）がピアも識別します。記述がなければ、キャプチャしたパケットを読み取れません。
- **フィールドをその場で追加することはできません。** フィールドを追加、削除、または並べ替えると、別の pack になり、両端を一緒に再生成してデプロイする必要があります。更新できないピアは、凍結された世代にとどまります。これは列挙できるピアには有効ですが、世代の数に制限のないオープンなエコシステムには有効ではありません。
- **varint は基準を正しい位置に置く必要があります。** 基準の位置が誤っていると、varint は固定幅のフィールドよりコストが高くなることがあります。範囲全体に均等に分布する値には、varint ではなく `[MinMax]` を使います。varint が有利になるのは、値が集まる場合だけです（[ワイヤー上のバイトが少ない](#fewer-bytes-on-the-wire)に両方の例があります）。

次の場合は、テキストのリクエスト/レスポンスのほうが簡単な選択です：

- 未知のクライアント向けの公開 API
- 人が汎用ツールで調べるトラフィック
- 小さく、まれな呼び出し

[AdHoc が適さない場合](#when-adhoc-is-not-the-right-tool)を参照してください。

→ MANUAL：[ワイヤー上で pack とピアを区別するしくみ](MANUAL.ja-JP.md#how-packs-and-peers-are-told-apart-on-the-wire) ·
[フィールドの順序はワイヤー形式の一部](MANUAL.ja-JP.md#the-order-of-fields-is-part-of-the-wire-format) ·
[世代を分けることが適する場合](MANUAL.ja-JP.md#when-separate-generations-fit) · [varint が不利になる場合](MANUAL.ja-JP.md#when-varint-loses)

<a id="packs-that-cost-almost-nothing"></a>
## コストがほぼゼロの pack

*AdHoc が pack のコストを下げるしくみです。pack は ID だけにできます。小さな値はビットを共有できます。pack は数値にすることも、オブジェクトなしにすることもできます。*

通常、pack はオブジェクトです。送信側はオブジェクトを割り当て、値を設定し、シリアル化します。受信側はバイトを解析して別のオブジェクトにします。データが許す場合、AdHoc はこのコストを取り除きます。これらの判断の大部分は、ジェネレーターが代わりに行います。

| 種類 | 内容 | ワイヤー上 | メモリ上 |
|:--|:--|:--|:--|
| [空の pack](#empty-packs-a-message-that-is-only-its-id) | 分岐が送信する、フィールドのない pack | pack ID だけ | pack ごとの割り当てなし |
| [ビットフィールド](#bit-fields-small-values-share-the-packs-bits) | コード値が 7 ビットに収まる各フィールド：`bool`、`bool?`、小さな列挙型と範囲 | それぞれ 1～7 ビット、まとめて詰め込む | pack の内部にあり、通常の値として読み取る |
| [Value Pack](#value-packs-a-pack-that-is-a-number) | フィールドが 64 ビットに収まる pack | ID とそのビット、バイト単位に切り上げ | 1 つの整数：オブジェクトなし、ポインターなし |
| [ヘッダー付きの空の pack](#beyond-64-bits-an-empty-pack-with-a-header) | Value Pack には幅が大きすぎる値。空の pack のヘッダーフィールドとして単独で送信する | ID とヘッダーのビット | オブジェクトなし<br>送信キュー内の値<br>受信バッファー上のビュー |
| [実装なしの pack](#packs-without-implementation-straight-into-your-own-structures) | 自分のオブジェクトに対するインターフェイス | ほかの pack と同じバイト | 生成されたオブジェクトなし：バイトは自分の構造体に直接入る |

<a id="empty-packs-a-message-that-is-only-its-id"></a>
### 空の pack：ID だけのメッセージ

**空の pack** は、分岐が送信する、フィールドのないクラスです。多くの場合、伝える情報は「何かが起きた」ということだけです。それはイベント、コマンド、確認応答、または状態遷移です。このような場合、空の pack そのものが情報です：

```csharp
/// <see cref="InCS"/>
struct Server : Host
{
    public class Shipped { }        // 空の pack：イベントそのもの
}

interface Link : Connects<Client, Server>
{
    [L____________<Waiting, Client.Order>]
    struct Start { }

    [____________R<Start, Server.Shipped>]      // 空の pack が対話を先に進める
    struct Waiting { }
}
```

![3 つのパネルがあります。フィールドのない public class Shipped { } と、状態 Waiting 上の分岐 [____________R<Start, Server.Shipped>] を宣言します。この分岐はデータのない遷移です。ワイヤー上では、通常の pack は ID とその後に続くフィールドです。空の pack は ID だけです：接続の ID が 1 バイトに収まる間は 1 バイトです。生成された受信器は Shipped.Handler.ONE で、これが唯一のインスタンスです。読み取るものはありません。pack は状態マシンを Waiting から Start に進め、pack ごとの割り当てはありません。下段：100 万個の Shipped pack のコストは、ワイヤー上の 100 万個の ID だけで、オブジェクトはありません。フィールドの型としては、空の pack は bool（ある、またはない）になります。どの分岐も送信しない空のクラスは、pack ではなく定数セットです。](docs/img/readme-empty-pack.ja-JP.svg)

- **ワイヤーに載るのは ID だけです。** 接続のすべての pack ID は同じ固定幅です：最大の ID が 1 バイトに収まる間は 1 バイトです。空の pack は ID の後に何も追加しません。
- **何も割り当てられません。** 100 万個の `Shipped` pack のコストは、ワイヤー上の 100 万個の ID だけで、メモリ上のオブジェクトはありません。
- **空の pack は状態マシンを進めます。** 分岐では、空の pack はデータのない遷移です（上の例の `Waiting` → `Start`）。両端の生成されたコードは、ほかの pack と同じようにこれをチェックします。
- **フィールドの型としては、空の pack は `bool` になります。** 型が空の pack であるフィールドは、ある、またはないのどちらかにしかなりません。このため、AdHocAgent は型を `bool` に置き換え、警告を表示します。どの分岐も送信しない空のクラスは、pack ではなく定数セットです：定数とネストした宣言を置く場所です。

→ MANUAL：[空の pack](MANUAL.ja-JP.md#empty-packs) · [フィールド型としての空の pack](MANUAL.ja-JP.md#an-empty-pack-as-a-field-type)

<a id="bit-fields-small-values-share-the-packs-bits"></a>
### ビットフィールド：小さな値は pack のビットを共有する

**どの** pack でも、小さなフィールドは専用のバイトを持ちません。フィールドのすべての値が 7 ビットに収まるとき、そのフィールドは小さなフィールドです。省略可能なフィールドでは、「なし」も値 1 つとして数えます。小さなフィールドは pack の**ビット領域**に入り、そこでビットがまとめて詰め込まれます。合計は pack 全体に対して 1 回だけ、バイト単位に切り上げられます。

```csharp
enum Gear { Park, Drive, Reverse }

public class Status
{
    long                    at;         // 8 バイト、固定
    bool                    ignition;   // 1 ビット
    bool?                   door_open;  // 2 ビット：false、true、なし
    Gear                    gear;       // 2 ビット：3 つの値
    Gear?                   wanted;     // 2 ビット：3 つの値 + なし
    [MinMax(0, 100)] byte   fuel_pct;   // 7 ビット：101 個の値
    [MinMax(-20, 20)] sbyte tilt;       // 6 ビット：41 個の値
    [D(+32)] string         driver;     // 文字列：ビットフィールドではない
}
```

![上段：ワイヤー上の pack Status です。ID と、long フィールド at の 8 バイトがあります。その後に、3 バイトのビット領域、1 バイトの null ビット、文字列 driver が続きます。その下の拡大図は、ビット領域を 3 バイトの 24 ビットとして示します。ビット 0 が先頭で、フィールドは宣言の順に並びます。フィールド ignition：1 ビット（bool）。フィールド door_open：2 ビット（bool?：false、true、なし）。フィールド gear：2 ビット（Gear）。フィールド wanted：2 ビット（Gear?）。フィールド fuel_pct：7 ビット（0～100）で、バイト 1 に続きます。フィールド tilt：6 ビット（-20～20）で、バイト 2 に続きます。その後の 4 ビットは使われません。各フィールドはコード値を保持します。コード値は、値から min を引いたものです。「なし」は、フィールド内のもう 1 つのコード値です。下段：6 つの小さなフィールドがそれぞれ 1 バイトを使うと、6 バイトになります。ビット領域では 3 バイトで、使われるのは 20 ビットです。](docs/img/readme-bit-storage.ja-JP.svg)

- **ビットフィールドになるもの：**
  - `bool`（1 ビット）
  - `bool?`（2 ビット：false、true、なし）
  - コード値が 128 個以下の列挙型（省略可能な列挙型では、「なし」のコード値もこの 128 個に含まれます）
  - `[MinMax]` のスパン（数値が省略可能な場合は「なし」の分の 1 を加えたもの）が 128 未満の数値

  フィールドは、最大のコード値を保持できる最小のビット数を使います。
- **「なし」のコストは、バイトではなくコード値 1 つです。** 省略可能なビットフィールドは、値がないことを自身のビット内のもう 1 つのコード値として保持します。3 つの値を持つ `Gear?` も 2 ビットのままです。
- **バイト数を決めるのは、フィールドではなく pack です。** 上の 6 つの小さなフィールドは 20 ビットを使うので、合わせてワイヤー上で 3 バイトになります。
- **自分のコードには通常の型が見えます。** ゲッターとセッターは `bool`、`bool?`、`Gear`、`byte` を使います。ビットは、生成されたコードの内部とワイヤー上にとどまります。

→ MANUAL：[ビットフィールド](MANUAL.ja-JP.md#bit-fields-small-values-share-the-packs-bits) ·
[MinMax でプリミティブ型のフィールドを狭める](MANUAL.ja-JP.md#narrowing-a-primitive-field-with-minmax) ·
[ワイヤー上で値がない場合](MANUAL.ja-JP.md#absent-values-on-the-wire) ·
[ワイヤー上の pack のレイアウト](MANUAL.ja-JP.md#the-layout-of-a-pack-on-the-wire)

<a id="value-packs-a-pack-that-is-a-number"></a>
### Value Pack：数値である pack

フィールドを合わせて 64 ビットに収まる pack は **Value Pack** です。ジェネレーターはこれを 1 つの整数にします。オブジェクト、ヒープ割り当て、間接参照はありません。これは C#、Java、Rust、Go、C++、C では常に成り立ちます。TypeScript では、pack が 53 ビットに収まる間は成り立ちます。Value Pack を自分でマークする必要はありません：ジェネレーターが見つけます。

```csharp
class Position                      // 48 ビット：Value Pack
{
    float x;
    byte  layer;
    byte  flags;
}

class Status                        // 6 ビット：Value Pack
{
    [MinMax(0, 7)] byte priority;   // 3 ビット
    bool                is_leader;  // 1 ビット
    [MinMax(0, 3)] byte mode;       // 2 ビット
}

public class Order
{
    ulong              id;
    Status             status;      // Order 内の 6 ビット
    Position           at;
    [D(16)] Position[] route;       // 最大 16 個の Value Pack：16 個の数値、オブジェクトなし
}
```

![左：3 つの float を持つ通常の pack Point3 で、96 ビットです。この pack の配列は、項目ごとに 1 つの参照を保持します。各参照は、ヘッダーとフィールド x、y、z を持つ個別のオブジェクトを指します。各項目には、割り当て 1 回、ヘッダー 1 つ、たどるポインター 1 つのコストがかかります。右：float x、byte layer、byte flags を持つ Value Pack Position で、48 ビットです。この pack の配列は 64 ビットの数値の配列です。x、layer、flags は固定スロットにあり、16 ビットは使われません。各項目は 1 つの整数で、オブジェクトもポインターもなく、値としてコピーされます。下段：3 つの言語での同じ Value Pack です。ワイヤー上のバイトは同じで、pack ID と 6 バイトです。C# では、ulong Value の上の partial struct Position で、フィールドごとにプロパティがあります。Java では @Position long pos で、静的な get、set、New があり、オブジェクトは一切ありません。TypeScript では type Position = number で、53 ビットを超える場合だけクラスになります。](docs/img/readme-value-pack.ja-JP.svg)

- **数え方：**
  - `bool`：1 ビット
  - 整数、`float`、`double`：その幅、または `[MinMax]` によってそれより小さい幅
  - `char`：16 ビット
  - 列挙型：そのコード値の幅
  - `DateTime`：64 ビット
  - 別の Value Pack：その Value Pack 自身の幅

  `[MinMax]` の範囲があって初めて 64 ビットに収まる pack も、Value Pack です。文字列、コレクション、`Binary`、ストリームが Value Pack に含まれることはありません。
- **ワイヤー上。** Value Pack を単独で送信すると、ID とそのビットがワイヤーに載ります。ビットはバイト単位に切り上げられます。たとえば、AdHoc 自身の 23 ビットの `Progress` pack は、ID と 3 バイトを使います。
- **すべての言語で同じ pack、同じバイト。** たとえば：
  - C#：1 つの符号なし整数の上の `partial struct` で、フィールドごとにプロパティがあります。
  - Java：pack は、プリミティブ型に付けるアノテーション `@Position long` で、静的アクセサーを持ちます。生成されたコードは、この pack のためにオブジェクトを作りません。
  - TypeScript：pack は `number` *そのもの*です（53 ビットを超える場合だけクラス）。

  pack を使うコードは、Java と TypeScript で同じに見えます：

  ```java
  @Position long pos = Position.New.of( 1.5f, (char) 3, (char) 4 );   // フィールドは宣言の順
  pos = Position.set.x( pos, 2.5f );                                   // 値：セッターは新しい pack を返す
  float x = Position.get.x( pos );
  ```

- **型を置ける場所ならどこでも。** Value Pack は、フィールド、配列の項目、Map のキーまたは値、Set の項目にできます。Value Pack の配列は数値の配列です。null 許容の Value Pack は、範囲外の `NULL` コード値を持ちます。
- **スマートフラット化。** フィールドが 1 つだけの Value Pack を型とするフィールドは、その 1 つのフィールドの型になります。たとえば、`class Temperature { float celsius; }` を `Temperature measurement;` として使うと、ジェネレーターは `float measurement` を作ります。null 許容のフィールドは null 許容のままです。

→ MANUAL：[Value Pack](MANUAL.ja-JP.md#value-packs) · [Value Pack のレイアウト](MANUAL.ja-JP.md#how-a-value-pack-is-laid-out) ·
[スマート平坦化](MANUAL.ja-JP.md#smart-flattening) ·
[各言語で生成される Value Pack](MANUAL.ja-JP.md#the-generated-value-pack-in-each-language) ·
[Java と TypeScript での Value Pack の扱い](MANUAL.ja-JP.md#working-with-a-value-pack-in-java-and-typescript)

<a id="beyond-64-bits-an-empty-pack-with-a-header"></a>
### 64 ビットを超える場合：ヘッダー付きの空の pack

Value Pack は 64 ビットを超えられません。3 つの座標（`float x, y, z`、12 バイト）は通常の pack になり、送信する pack ごとにオブジェクトが 1 つ必要です。このコストを避けるには、値を**ヘッダー**に入れて運ぶ**空の pack** を使います。

```csharp
class Position { }                              // 空の pack：送られるのは ID だけ

interface Link : Connects<Station, Drone>
{
    class XYZ : HeaderFor<Position>             // 座標はヘッダーに載る
    {
        public float x;
        public float y;
        public float z;
    }

    [____________r<Position>]
    struct Live { }
}
```

![2 つの行があります。上段：3 つの float を持つ通常の pack Point3 です。送信側はメッセージごとに 1 つのオブジェクトを new Point3() で作り、キューは参照を保持します。ワイヤーは pack ID と x、y、z を運びます。受信側は、ハンドラーの前に別の new Point3() を作ります。下段：ヘッダー XYZ : HeaderFor<Position> を持つ空の pack Position です。ヘッダーは float x、y、z を保持します。呼び出し send(x, y, z, ...) は 3 つの数値を渡し、キューはその値を保持します。ワイヤーは同じバイトを運びます：pack ID と 12 バイトです。受信側は、受信バッファー上の XYZ ヘッダーのビューをハンドラーに渡し、ハンドラーはそこから x()、y()、z() を読み取ります。その下：どちらの側にもオブジェクトはありません。ヘッダーフィールドは null 許容でない単一のプリミティブ型で、MinMax は使用できます。次の pack がビューを上書きするので、値はハンドラー内で読み取ります。](docs/img/readme-header-trick.ja-JP.svg)

- **数値として送信。** 生成された `Position` の `send` は、`x`、`y`、`z` をパラメーターとして受け取り、値として接続の送信キューに入れます。空の pack にはオブジェクトがないので、pack オブジェクトは作られません。
- **ビューとして受信。** 受信側もオブジェクトを作りません。そのハンドラーは、受信バッファー上のビューとしてヘッダーを受け取り、そこから `x()`、`y()`、`z()` を直接読み取ります。次の pack が値を上書きするので、値はハンドラー内で読み取ります。
- **同じバイト。** ワイヤー上では、pack は ID と 12 バイトで、pack `{ float x, y, z; }` と同じコストです。ほかのフィールドと同じように、ヘッダーフィールドも `[MinMax]` で狭くできます。
- **ヘッダーの規則が適用されます。** ヘッダーフィールドは、null 許容でない単一のプリミティブ型です：`bool`、整数、`float`、`double`。文字列、配列、ネストした pack は使用できません。接続で宣言したヘッダーは、その接続の両方向で使われます。

→ MANUAL：[ヘッダー付きの空の pack](MANUAL.ja-JP.md#an-empty-pack-with-a-header-values-without-an-object) ·
[pack ヘッダー](MANUAL.ja-JP.md#pack-headers-headerfor) · [空の pack](MANUAL.ja-JP.md#empty-packs)

<a id="packs-without-implementation-straight-into-your-own-structures"></a>
### 実装なしの pack：自分の構造体に直接

各 pack は、実装**あり**でも実装**なし**でも取得できます。この選択は、ホスト、言語、pack、さらにはフィールドごとに行います。実装ありの場合（`+`、既定値）、ジェネレーターはデータを保持するクラスを作ります。実装なしの場合（`-`）、ジェネレーターはインターフェイスだけを作り、自分のオブジェクトがそれを実装します：

- pack を受信すると、パーサーはソケットバッファーからフィールドをデコードするたびに、そのフィールドに対する自分の**セッター**を 1 つ呼び出します。
- pack を送信すると、シリアライザーはフィールドをソケットバッファーに書き込むたびに、そのフィールドに対する自分の**ゲッター**を 1 つ呼び出します。

生成されたオブジェクトは割り当てられず、どちらの側も pack のコピーを保持しません。データはソケットバッファーから自分の構造体に直接入ります：自分のレコード、列、リングバッファー、コレクションです。送信時には、データはこれらの構造体から直接ソケットバッファーに戻ります。

![2 つの行があります。各行は、1 つの pack の両方向を示します。上の行、具象（+）：受信バッファーがバイトを生成されたパーサーに渡します。パーサーは生成された pack オブジェクトに値を設定し、その後、自分のコードがそれを読み取ります。送信時には、自分のコードが生成された pack オブジェクトに値を設定し、シリアライザーがそれを送信バッファーにコピーします。下の行、抽象（-）：バイトが届くと、パーサーは自分のオブジェクトのセッターをフィールドごとに呼び出します。送信時には、シリアライザーが自分のオブジェクトのゲッターをフィールドごとに呼び出します。どちらの方向でも、生成された pack オブジェクトはありません。](docs/img/dev-10-impl-modes.ja-JP.svg)

```csharp
/// <see cref='InJAVA'/>--          // Java：このホストのすべての pack を実装なしにする
struct Broker : Host { }
```

マーカーの後の 1 文字目は、誰がデータを保持するかを決めます。2 文字目は、ジェネレーターが等価メソッドとハッシュメソッドを作るかどうかを決めます。`++` と `+-` は具象、`-+` と `--` は抽象です。次に、各 pack を受け取る自分のオブジェクトを、自分のコードが生成された `_Allocator` に伝えます：

```java
Broker._Allocator.DEFAULT.new_Producer_Append = receiver -> myLog.nextSlot();   // 受信した Producer.Append は自分のオブジェクトに入る
```

- **配列はウィンドウで届きます。** 1 バイト要素の配列（`Binary`、`byte`、1 バイトの列挙型）は、受信バッファーそのもののウィンドウとして自分のコードに届きます。このため、自分のコードはブロック全体を 1 回の操作で、自分のリングバッファー、列、ファイルにコピーできます。格納形式のままワイヤーに載る、より幅の大きい要素の配列は、要素の途中で切れないウィンドウで届きます。ビット単位で詰め込まれた項目は、8 個ずつの完全なグループで届きます。
- **2 つではなく 1 つのモデル。** データベースホスト、ブローカー、クライアントライブラリは、自身の構造体をそのまま保ち、ネットワーク層を得ます。同期を保つ 2 つ目のモデルも、各方向での pack ごとの変換も必要ありません。
- **プロトコル単位ではなく、ホスト単位。** 同じ pack を、その pack を既存のシステムにつなぐホストでは抽象に、新しいクライアントでは具象にできます。ワイヤー上のバイトは、どちらの場合も同じです。

→ MANUAL：[実装修飾子](MANUAL.ja-JP.md#implementation-modifiers-who-holds-the-data) ·
[+ と - の選択](MANUAL.ja-JP.md#choosing--or---generated-objects-or-your-own-structures) ·
[実装の管理](MANUAL.ja-JP.md#implementation-management-host-pack-and-field-rules) ·
解決策 [R15. 自分のデータ構造へ直接取り込む](#r15-ingest-straight-into-your-own-data-structures)

<a id="virtual-connections-through-hosts-that-cannot-read"></a>
## 仮想接続：内容を読み取れないホストを経由する

*2 つのホストは、直接接続があるかのように通信します。しかし、そのバイトは中継を通ります。中継はバイトを解析せず、鍵も持ちません。*

一部のホストは、中間ホストを経由しないとピアに到達できません。たとえば：

- ブラウザーは、ゲートウェイを経由しないとサーバーに到達できません。
- 技術者は、バックエンドを経由しないと車両に到達できません。
- NAT の内側にあるデバイスには、ブローカーを経由しないと到達できません。

通常、中間ホストは各メッセージをデコードし、再びエンコードします。このため、中間ホストには、すべての schema、すべての鍵、最大のメッセージ分のメモリが必要です。また、プロトコルを変更するたびに、中間ホストをビルドし直す必要があります。AdHoc では、両端とその間のホストを宣言します。各中間ホストは、生成された **Relay** を得ます。Relay はバイトを転送しますが、読み取りません：

```csharp
interface ViewerToEdge : Connects<Viewer, Edge> { [_____lr_____<Beat>] struct One { } }   // 物理区間
interface EdgeToHub    : Connects<Edge, Hub>    { [_____lr_____<Beat>] struct One { } }
interface HubToServer  : Connects<Hub, Server>  { [_____lr_____<Beat>] struct One { } }

[Zstd, ChaCha20]                                                        // エンドツーエンド：中継は暗号文を運ぶ
interface ViewerToServer : VirtuallyConnects<Viewer, Server, (Edge, Hub)>
{
    [L____________<Live, WatchSub>]
    struct Start { }

    [____________r<WatchEvent>]
    [L____________<Start, WatchUnsub>]
    struct Live { }
}
```

`ADHOC_VERBOSE=1` を指定すると、AdHocAgent は見つけたルートを表示します：`The virtual connection ViewerToServer (…) is routed Viewer → Edge → Hub → Server over ViewerToEdge + EdgeToHub + HubToServer`。

![4 つのホストが横に並んでいます。Viewer：TypeScript のブラウザー。Edge：Java の公開ゲートウェイ。Hub：Java の内部ルーター。Server：非公開、Java。物理区間：Viewer から Edge へは WebSocket、Edge から Hub へと Hub から Server へは TCP です。Edge と Hub は、それぞれ生成された Relay を実行します。上では、紫の破線の弧が Viewer と Server をつないでいます。これは ViewerToServer で、端から端まで 1 つの接続です。Actor、状態マシン、RPC、セッションは直接の回線と同じです。両方のエンドポイントが Actor、状態、pack を保持し、Zstd と ChaCha20 のチェーンを実行します。区間の下：各物理区間は、多数のトンネルの封印済みチャンクを運びます。各チャンクはトンネル ID で始まります（MaxTunnels 256 では 1 バイト）。ID の後には、中継が決してデコードしないバイトが続きます。3 つの事実があります。1 つ目：中継は schema も鍵も持たず、どのサイズのペイロードにも 1 つのメモリ領域を使います。2 つ目：プロトコルを変更した後は、両方のエンドポイントをビルドし直し、中継はそのままです。3 つ目：接続上のチェーンは両端でだけ実行されます：ChaCha20 は内容を隠し、MAC は完全性を加えます。](docs/img/readme-vc-overview.ja-JP.svg)

- **端から端まで、通常の接続。** `Viewer` と `Server` は、直接接続の場合と同じ pack、Actor、状態マシン、RPC、期限、グループ、配信保証を得ます。中間ホストは対話に参加しません。
- **読み取れない中継。** `PATH` 上の各ホストは、生成された `Relay` を得ます。中継は、トンネルのチャンクを一方の接続から他方の接続へ移し、デコードしません。中継は、中にある pack の schema も、鍵も、メッセージ全体用のバッファーも持ちません。どのサイズのペイロードも、一定のメモリで通過します。遠端が遅いと近端も遅くなるので、中間ホストがデータでいっぱいになることはありません。
- **プロトコルを変更した後は、エンドポイントだけをビルドし直します。** 中継は、通過する pack について何も知りません。このため、これらの pack が変わっても、中継を生成し直したり、デプロイし直したりすることはありません。
- **エンドツーエンドの圧縮と暗号化。** 仮想接続上のチェーンは両端でだけ実行されます。このため、上の `[Zstd, ChaCha20]` では、中継は圧縮された暗号文を運びます。`ChaCha20` は内容を隠しますが、認証はしません。完全性が必要な場合は、自分の MAC ステージを追加します。
- **1 つの搬送接続上の多数のトンネル。** 2 つのホスト間の 1 つの仮想接続のバイトは**トンネル**になり、多数のトンネルが物理区間を共有します。`MaxTunnels` は、同時に開けるトンネルの数と、ワイヤー上のトンネル ID の幅を決めます：

  | `MaxTunnels` | トンネル ID |
  |:--|:--|
  | 1 | ID なし |
  | 256（既定値） | 1 バイト |
  | 65 536 | 2 バイト |

- **任意の順序での多数のホップ。** `PATH` は 1 つのホスト、またはホストのタプルで、順序は任意です。AdHocAgent は、これらのホストから `L` から `R` への唯一の物理チェーンを見つけます。チェーンが存在しない、あいまいである、または同じホストを 2 回通る場合、AdHocAgent は実行を停止します。
- **パイプだけ。** 本体が空の `VirtuallyConnects` は、自分のプロトコル用の生のバイトトンネルです。

役立つ場所：[R6. schema の更新が決して必要ないゲートウェイ](#r6-a-gateway-that-never-needs-a-schema-update) ·
[R3. 多くのサービスに 1 つの公開ポート](#r3-one-public-port-for-many-services) ·
[R17. ペイロードを見ない中間層](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing)。

→ MANUAL：[仮想接続と中継](MANUAL.ja-JP.md#virtual-connections-and-relays) ·
[仮想接続の宣言](MANUAL.ja-JP.md#declaring-a-virtual-connection) ·
[agent がルートを見つけるしくみ](MANUAL.ja-JP.md#how-the-agent-finds-the-route) ·
[MaxTunnels と MaxStream_KiloBytes](MANUAL.ja-JP.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay：中継ホスト上のランタイムプリミティブ](MANUAL.ja-JP.md#relay-the-runtime-primitive-on-a-relay-host) ·
[トンネル上の変換チェーン](MANUAL.ja-JP.md#transform-chains-over-a-tunnel)

<a id="why-generate-code-from-a-description"></a>
## 記述からコードを生成する理由

*ほかのコードジェネレーターと同じく、AdHoc はドメイン固有言語（DSL）の記述からコードを生成します。このため、この方法でよく知られた利点が当てはまります。ただし、AdHoc の記述はメッセージだけでなくシステム全体を扱うので、利点はさらに広がります。*

プロトコルを手作業で書くと、同じものを何度も書くことになります：

- 各言語での、メッセージごとのエンコーダーとデコーダー
- 接続ごとのディスパッチ switch
- 各側の状態マシン
- 再接続と再送のコード

このコードはすべて、互いに一致し続ける必要があります。記述を使うと、すべてを 1 回だけ宣言し、コードはジェネレーターが書きます。次の表は、DSL の記述から生成されたコードの 4 つの一般的な利点が、AdHoc で何を意味するかを示します：

| 一般的な利点 | AdHoc での意味 |
|:--|:--|
| 手作業で書くコードが減る | シリアライザー、パーサー、ディスパッチ、状態マシン、セッション処理を手作業で書きません。自分のコードは、マークされた挿入ポイントに入ります。 |
| バグが減る | 何かがコンピューターの外に出る前に、AdHocAgent は記述をコンパイルし、すべての AdHoc の規則に照らしてチェックします。ジェネレーターは、接続の両端を同じ宣言から作ります。 |
| どこでも同じ実装 | 1 つの記述から、各ホストのコードが、そのホストの各言語（C++、Rust、C#、Java、Go、TypeScript、Swift、C、Dart、Python）で得られます。このコードはすべて、同じバイトを書き込みます。 |
| 変更する場所は 1 つ | 記述を編集し、その編集がどのホストに影響するかを確認し、コードを生成し直してデプロイします。自分のコードは残ります。 |

![1 つの記述を左から右へ示します。オレンジのカード：MyProtocol.cs、1 つの C# ファイルです。このファイルは、pack とフィールド、ホストと言語、接続、Actor、状態と分岐、セッションと配信保証付き pack、ストリーム、チェーンと trim、仮想接続とポートを宣言します。灰色の AdHocAgent のボックス：自分のコンピューター上で、Roslyn がファイルをコンパイルします。AdHocAgent は、ファイルをすべての AdHoc の規則に照らしてチェックし、番号テーブルをファイルに書き込みます。最初のエラーで実行は停止し、何もアップロードされません。クラウド上の紫のジェネレーターのボックス：各ホストのコードを、そのホストの各言語で生成します。3 つの黄色のホストカード：C# の Device、Java の Server、TypeScript の Browser です。各カードには、同じ Reading pack、同じ MIN、MAX、STR_LEN_MAX 定数、同じ状態マシン、同じ 15 バイトの帯があります。下部では、後の変更ごとに、破線の経路が記述からホストへ戻ります。MyProtocol.cs を編集し、AdHocAgent .cs~ がその編集の影響を受けるホストを示し、コードを生成し直してデプロイします。スマートマージは自分のコードを保持します。](docs/img/readme-one-description.ja-JP.svg)

<a id="what-you-write-and-what-is-generated"></a>
### 自分で書くものと生成されるもの

ホストのコードは 3 つの部分からなります：

| 部分 | 内容 |
|:--|:--|
| 生成されたコード | シリアライザーとパーサーを持つ pack、送信器と受信器を持つ接続クラス、状態と pack のディスパッチを持つ Actor、定数 |
| ランタイムライブラリ | トランスポート（TCP、WebSocket、UDP）、バッファー、コレクション、圧縮と暗号 |
| 自分のコード | 2 か所：生成されたファイル内の挿入ポイントと、生成されたコードの周りのコード |

挿入ポイントでは、自分のコードが次のことを定義します：

- 受信した pack が何を意味するか
- Actor が状態に入ったときに何が始まるか
- タイムアウトが何をするか

生成されたコードの周りでは、自分のコードがトランスポートを作り、接続し、pack を送信し、自分のデータ構造を所有します。次の例は、AdHoc 自身のプロトコルの生成された C# コードにある挿入ポイントです：

```csharp
case Agent.AdHocProtocol.Server_.Info.__id_:
    actor.OnNewState(conn, CLOSE_.ONE);     // 生成されたコード：状態マシンが先に進んだ
#region> Info OnReceived Event
    // 自分のコード：ここで Info の受信が何を意味するか
#endregion> ĀĄÿĀĄ.OnReceivedEvent
```

`#region>` と `#endregion>` の間の行は自分のものです。次のデプロイは、`#endregion>` の後の文字を使って、これらの行を再び見つけます。

どこから始めるかを知るには、デプロイでホストの**デモ**を要求します：C# では `demo.cs`、TypeScript では `demo.ts`、Java では `demo/` フォルダーです。デモは、自分で用意する必要があるメソッド、すぐに使えるトランスポート、デモが送信する pack を示します（[AdHoc が各ホストに対して生成するもの](MANUAL.ja-JP.md#what-adhoc-generates-for-each-host)）。

生成されたオブジェクトなしで作業することもできます：ホスト、言語、pack、フィールドごとに、具象か抽象かを選択します。具象 pack はデータを保持するクラスで、抽象 pack は自分の構造体が実装するインターフェイスです。抽象 pack では、生成されたコードが自分のオブジェクトから直接読み取り、自分のオブジェクトに直接書き込みます。ワイヤー上のバイトは、どちらの場合も同じです。

![1 つのホストプログラムを、ブロックの積み重ねとして示します。上部の薄いオレンジの層：生成されたコードの周りの自分のコードです。トランスポートを作り、接続し、送信し、自分のデータ構造を保持します。大きな黄色のブロック：生成されたコードです。シリアライザーとパーサーを持つ pack、送信器と受信器を持つ接続、状態とディスパッチを持つ Actor を保持します。また、状態ガード、epoch とタイムアウト、セッションと配信保証、MIN、MAX、STR_LEN_MAX などの定数も保持します。これらの部分のうち 3 つには、小さなオレンジの切り欠きがあります。これが挿入ポイントです。自分のコードはここで、pack が何を意味するか、状態が何を始めるか、タイムアウトが何をするかを定義します。下部の灰色のブロック：TCP、WebSocket、UDP のトランスポート、バッファー、コレクション、Zstd、ChaCha20 を持つランタイムライブラリです。右側のオレンジの輪郭線の中には、AdHoc なしで手作業で書く必要があるコードがあります。このコードには、メッセージと言語ごとのエンコーダーとデコーダー、接続ごとのディスパッチ switch が含まれます。また、各側の状態マシンも含まれ、これらの状態マシンは互いに一致し続ける必要があります。リストには、再接続、再送と確認応答、長さとサイズのチェック、各ホストにコピーされた定数も含まれます。黄色の矢印が、このリストから生成ブロックへ向かいます：これらはすべて宣言になります。](docs/img/readme-who-writes-what.ja-JP.svg)

→ MANUAL：[実行時の生成されたコードと自分のコード](MANUAL.ja-JP.md#generated-code-and-your-code-at-runtime) ·
[AdHoc が各ホストに対して生成するもの](MANUAL.ja-JP.md#what-adhoc-generates-for-each-host) · [挿入ポイント](MANUAL.ja-JP.md#injection-points) ·
[生成されたオブジェクトか、自分の構造体か](MANUAL.ja-JP.md#choosing--or---generated-objects-or-your-own-structures)

<a id="errors-stopped-before-any-code-exists"></a>
### コードができる前に止められるエラー

生成されたコードが自分のプロジェクトに届く前に、記述は 2 つのゲートを通ります：

1. **C# コンパイラー。** 記述は通常の C# コードなので、入力中に IDE がコンパイルエラーを表示します。AdHocAgent は Roslyn で記述をコンパイルします。
2. **AdHoc の規則。** AdHocAgent は、渡された記述ファイルをチェックし、最初のエラーで実行を停止します。記述にエラーがなくなるまで、何もコンピューターの外に出ません。規則の一部：
   - 状態を主導できるのは、一方の側だけです。
   - 1 つの状態で、一方の側が同じ pack を指定できるのは 1 回だけです。
   - 値が 1 つだけの範囲は拒否されます。
   - スパンが 1 バイトに収まる varint は拒否され、`[MinMax]` を使うようにヒントが表示されます。
   - 配信保証区間には、セッションを保持する接続が必要です。

   これらのエラーのうち 2 つと、その修正：

   ```csharp
   [MinMax(5, 5)]         byte  level;    // ✗ "declares a range of a single value"：代わりに定数を宣言する
   [A(1_000, 1_100)]      int   offset;   // ✗ "declares a value span that fits in a single byte ... Use [MinMax(min, max)]"
   [MinMax(1_000, 1_100)] int   offset;   // ✓ 101 個の値：ワイヤー上で 7 ビット
   ```

ジェネレーターは、各接続の両端を 1 つの宣言から作ります。このため、フィールドの型がホストとそのピアで異なることはありません。

![記述から生成されたコードまでの横向きの経路で、2 つのゲートを通ります。ゲート 1：C# コンパイラー（Roslyn）です。入力中に IDE が表示するのと同じエラーを出します。たとえば、Connects 宣言の中でつづりを誤ったホスト名 Colector は、不明な型です。ゲート 2：AdHoc の規則です。AdHocAgent が自分のコンピューター上でチェックします。赤い 4 つの例が、このゲートで止まります。そのうち 2 つは、両側が主導する状態と、1 つの状態で 2 回指定された pack です。残りの 2 つは、値が 1 つだけの範囲である MinMax(5, 5) と、スパンが 1 バイトに収まる varint である A(1_000, 1_100) です。ゲート 2 の後には破線の境界があります：記述にエラーがなくなるまで、何もコンピューターの外に出ません。最後：各ホストの生成されたコードです。](docs/img/readme-gates.ja-JP.svg)

→ MANUAL：[パイプライン](MANUAL.ja-JP.md#the-pipeline-from-a-description-to-running-code) ·
[記述はコンパイルされる C#](MANUAL.ja-JP.md#a-description-is-compiled-c) ·
[Actor、状態、分岐の規則](MANUAL.ja-JP.md#actor-state-and-branch-rules-at-a-glance) · [1 バイト規則](MANUAL.ja-JP.md#the-one-byte-rule)

<a id="one-description-every-language-the-same-bytes"></a>
### 1 つの記述、すべての言語、同じバイト

ホストは、ドキュメントコメントで自分の言語を指定します。1 つの記述から、そのホストのコードがこれらの各言語で得られます：

```csharp
/// <see cref="InCS"/>
struct Device : Host { }    // C# で生成

/// <see cref="InJAVA"/>
struct Server : Host { }    // Java で生成

/// <see cref="InTS"/>
struct Browser : Host { }   // TypeScript で生成
```

その結果、C# のデバイス、Java のバックエンド、TypeScript のブラウザークライアントは、3 つの別々の実装ではなく、同じプロトコルを使います：

- 範囲と制限は、すべての言語で同じ生成された定数（`MIN`、`MAX`、`NULL`、`ZERO`、`STR_LEN_MAX`）になります。
- Value Pack は、すべての言語で同じバイトを書き込みます。
- 自分のドキュメントコメントは、生成されたコードのドキュメントになります。

C++、Rust、Go、Swift、C、Dart、Python のホストでも同じです：`InCPP`、`InRS`、`InGO`、`InSwift`、`InC`、`InDart`、`InPy`。

→ MANUAL：[ターゲット言語](MANUAL.ja-JP.md#target-languages-of-adhoc) ·
[範囲定数](MANUAL.ja-JP.md#range-constants-in-the-generated-code) ·
[各言語で生成される Value Pack](MANUAL.ja-JP.md#the-generated-value-pack-in-each-language) ·
[生成されたコード内のドキュメント](MANUAL.ja-JP.md#documentation-in-the-generated-code)

<a id="one-place-to-change-with-a-report-of-its-reach"></a>
### 変更する場所は 1 つ、影響範囲のレポート付き

手作業では、プロトコルを 1 回変更すると、それを使う各プログラムを変更することになります：デバイスのファームウェア、バックエンド、ブラウザークライアントです。また、変更を忘れたプログラムがないことを確かめるために、探す必要もあります。記述を使えば、変更は 1 回の編集です。

ジェネレーターがコードを作る前に、`AdHocAgent MyProtocol.cs~` は、記述を以前のバージョンと比較します。既定では、以前のバージョンは最後のデプロイが保存したバージョンです。レポートは、編集が影響する各ホストとその理由を示します。レポートは、自分用にはページで、パイプライン用には JSON です。パイプラインは、凍結された世代に影響する編集を拒否できます。

その後、初回と同じ手順を行います：コードを生成し直し、自分のプロジェクトにデプロイします。スマートマージは、自分の挿入ポイントのコードを新しいファイルに移します。デプロイがファイルを上書きする前に、AdHocAgent はそのファイルのバックアップコピーと、それを復元するスクリプトを作ります。

pack、ホスト、接続、Actor、状態の名前を変更したり移動したりしても、ワイヤー上では何も変わりません。識別情報は、名前ではなく番号テーブルにあります。ただし、フィールドを追加、削除、または並べ替えると、ワイヤーが変わります。その変更がどのホストに影響するかは、レポートが示します。

![1 つのプロトコル変更を 2 つの方法で示します。左、ジェネレーターなし：変更は、3 つのリポジトリでの 3 回の手作業の編集になります。リポジトリは、C# のデバイス、Java のバックエンド、TypeScript のクライアント用です。そのうち 1 つの編集が抜けていて、赤で示されています。その編集は、デバイスの古い世代を壊します。右、AdHoc あり：MyProtocol.cs の 1 回の編集です。AdHocAgent .cs~ は、編集が影響するホストを示します：Device と Server は更新する必要がありますが、編集は Browser と凍結された DeviceV1 には影響しません。ジェネレーターを新たに 1 回実行すると、影響を受ける各ホストのコードが、そのホストの各言語で得られます。デプロイは、このコードをこれらのプロジェクトに入れます。そこでは、スマートマージが自分のコードを保持し、先にバックアップが作られます。](docs/img/readme-one-place-to-change.ja-JP.svg)

→ MANUAL：[.cs~ 影響レポート](MANUAL.ja-JP.md#the-cs-impact-report) ·
[パイプラインで凍結された世代を守る](MANUAL.ja-JP.md#guarding-a-frozen-generation-in-a-pipeline) ·
[ワイヤーを変えるものと変えないもの](MANUAL.ja-JP.md#what-changes-the-wire-and-what-does-not) · [スマートマージ](MANUAL.ja-JP.md#smart-merge) ·
[自動バックアップ](MANUAL.ja-JP.md#automated-backups-and-restoration) ·
[テーブルによる同一性、pack 内の位置](MANUAL.ja-JP.md#identity-in-a-table-position-in-a-pack)

<a id="the-description-is-c-and-describes-the-whole-system"></a>
### 記述は C# で、システム全体を記述する

記述は .NET プロジェクト内の C# ファイルなので、すでに使っているツールがそのまま使えます。IDE は記述をコンパイルし、記述内を移動できるようにし、要素の名前を記述全体で変更します。このような名前の変更でも、ワイヤー ID は変わりません。番号は番号テーブルに残るからです。別の schema 言語であれば、専用のツールが必要になります。

記述が保持するのは、メッセージだけではありません：

- pack とフィールド
- ホストとその言語
- 接続、Actor、状態、分岐
- セッションと配信保証区間
- ストリーム、変換チェーン、trim
- 仮想接続とマルチプレクサー

どのホストがどのホストとどの順序で通信するか、ソケットに障害が起きたときに何が起こるかは、設計文書のテキストではなく宣言です。設計はジェネレーターの入力なので、古くなることはありません。AdHocAgent と AdHoc のジェネレーターも、この方法で記述され生成されたプロトコルで通信します（[AdHoc の構成](#how-adhoc-is-organized)を参照してください）。

コード生成はクラウドサービスとして動作し、個人用の揮発性 UUID でアクセスします。記述のチェック（`ADHOC_PARSE_ONLY=1`）と `.cs~` 影響レポートは自分のコンピューター上で実行され、何もアップロードされません。

申請に応じて、同じジェネレーターを、自分のネットワーク内に置くデバイスとしても利用できます。その場合、記述と生成されたコードは自分のネットワークの外に出ないので、外部の誰も、何を生成しているかを見ることも知ることもできません。デバイスを申請するには、[登録](GETTING_STARTED.ja-JP.md#step-2-get-your-personal-volatile-uuid)時に受け取るプライベートリポジトリで issue を作成します。

→ MANUAL：[記述はコンパイルされる C#](MANUAL.ja-JP.md#a-description-is-compiled-c) ·
[モデル：プロジェクトからバイトまで](MANUAL.ja-JP.md#the-model-from-the-project-down-to-the-bytes) ·
[UUID](MANUAL.ja-JP.md#uuid) · [AdHocAgent の環境変数](MANUAL.ja-JP.md#environment-variables-of-adhocagent)

<a id="ready-solutions"></a>
## 既製の解決策

実際の問題には、多くの機能が同時に必要です。以下の各解決策は、チームがデバイス、バックエンド、アプリで何度も手作業で解決している問題を取り上げます。そして、その問題を少数の宣言で解決します。各解決策には、次のものがあります：

- 問題
- チームが通常手作業で構築するもの
- AdHoc の宣言
- 実行時に起こること
- 制限

マップは、各解決策が 1 つのシステムのどこに当てはまるかを示します。表は、各解決策がどの機能を組み合わせるかを示します。

![3 つのゾーンに分かれた 1 つのシステムです：現場とインターネット、エッジ、プライベートネットワーク。オレンジの解決策タグ R1～R22 は、それぞれが扱うホストと回線の上にあります。2 つのファームウェア世代（3.x と凍結された 2.x）の車両と、スマートフォンアプリが、Edge ホストのポート 443 に発信します。各ソケットは、発信するホストのバイト（その mux id）で始まります。Edge 内部のマルチプレクサーがこのバイトを読み取り、接続 Telemetry、TelemetryLegacy、Shop を保持します（R2、R3、R4、R10、R13、R18）。ブラウザーコンソールは、中継ハブを経由してバックエンドに到達します。物理回線の横の紫の破線が、その仮想接続を示します（R6、R7、R14）。同じオペレーターコンソールは、そのすぐ下のドローンにも直接発信します。ドローンは、ライブ映像を持つ C# のホストです。この 1 本の回線上で、映像は上り、コマンドは下ります（R19）。センサーは、中継だけを行うゲートウェイを経由し、次にハブを経由してバックエンドに到達します。これは 2 つの中継を通る仮想接続です（R6、R13）。このゲートウェイのすぐ上では、C# または Java の現場コントローラーが、シリアル回線でゲートウェイにつながっています。RS-485 回線は 1 対の電線で、破損したバイトの後に回線が復旧するようにフレーミングを使います（R22）。ロボットまたはゲームクライアントは、UDP を使って、専用のポートを持つゲームサーバーと通信します（R5）。プライベートネットワークでは、バックエンドホストが Connects<Node, Node> で互いに接続されています（R16）。これらのホストは、ジョブ、購読、ロールで制限された対話、ワークフロー、チャットルームを実行します。1 つの pack を多数の購読者に送信し、コピーはしません（R8、R9、R12、R14、R18、R20）。その隣には、読み取れないバイトを保持するオブジェクトストア（R1）と、多数のコンシューマーに送信するログブローカー（R11）があります。さらに、自分の構造体に書き込む取り込みホスト（R15）と、ペイロードではなくヘッダーを読み取る監査層（R17）もあります。ゲームサーバーの回線は、プライベートネットワークの中の監視ホストにも続きます。このホストは、受信したものを保存し、同じ 1 回の処理で 3 つのオブザーバーにブロードキャストします（R21）。凡例：実線は TCP または WebSocket の接続、点線は UDP です。紫の破線は中継を通る仮想接続、二重線はシリアル回線（UART または RS-485）です。オレンジのタグは解決策、黄色の四角は発信するホストのバイトです。](docs/img/readme-recipes-map.ja-JP.svg)

| 解決策 | 組み合わせる機能 | 使われる場所 |
|:--|:--|:--|
| [R1. 読み取れないバイトを保持するオブジェクトストレージ](#r1-object-storage-that-keeps-bytes-it-cannot-read) | 同じチャンク分割のストリーム<br>フィールドごとの trim：オブジェクト全体またはその一部を、そのまま保持、`Zstd` で圧縮、または圧縮して自分の暗号で暗号化<br>フロー | ブラックボックスレコーダー、アーカイブ、メッセージと添付ファイルのストア、記録されたメディア |
| [R2. バージョンフィールドなしのバージョン管理](#r2-versioning-without-version-fields) | ホストとしての世代、多重化、CI での `.cs~` 影響レポート | 現場のファームウェア、アプリのバージョン、サーバーの世代 |
| [R3. 多くのサービスに 1 つの公開ポート](#r3-one-public-port-for-many-services) | 多重化、中継される接続、暗号化されたトランスポート | エッジサーバー、Web クライアントとモバイルクライアント、管理ツール |
| [R4. 注文もイベントも決して失わないクライアント](#r4-a-client-that-never-loses-an-order-or-an-event) | セッション（`[Resumable]`）、配信保証、識別情報と取り戻し | スマートフォン、セルラートラッカー、現場作業アプリ |
| [R5. 重要な所では配信保証付き、再接続後も最新](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) | `[UDP<…>]`、配信保証、pack ごとのチェーン、Value Pack | マルチプレイヤーゲーム、無線回線上のロボットとドローン |
| [R6. schema の更新が決して必要ないゲートウェイ](#r6-a-gateway-that-never-needs-a-schema-update) | 仮想接続、生成された Relay、エンドツーエンドのチェーン | IoT ゲートウェイ、NAT ブローカー、プライベートホストに到達するブラウザーとツール |
| [R7. ブラウザーで動くリアルタイムのダッシュボードとコンソール](#r7-live-dashboards-and-consoles-in-the-browser) | 関数グループ Actor、双方向の RPC、ステートフル Actor、WebSocket 上の TypeScript | オペレーターコンソール、管理 UI、監視 |
| [R8. 進捗、キャンセル、期限を備えた長時間のジョブ](#r8-long-running-jobs-with-progress-cancel-and-deadlines) | ステートフル Actor、`MaxActiveInstances`、状態、`[Deadline]` | エクスポート、ビルド、バッチ処理 |
| [R9. リース付きのファンアウト購読](#r9-fan-out-subscriptions-with-leases) | `[Grouped]` Actor、`[Idle]` リース、接続とトンネルをまたぐグループ | 市場データ、フリート全体の構成とアラート |
| [R10. 任意のサイズのファイル、メディア、OTA 更新（再開可能）](#r10-files-media-and-ota-updates-of-any-size-resumable) | `Stream` と `File` フィールド、`[S(N)]` の上限、方向ごとに 1 つのバッファー、配信保証 | 添付ファイル、ファームウェア更新、アーカイブ |
| [R11. 圧縮を 1 回で済ませてファンアウトするログブローカー](#r11-a-log-broker-that-compresses-once-and-fans-out) | チェーンの選択した深さでの trim、`[Zstd]`、`[ChaCha20]` | イベントログ、分析パイプライン |
| [R12. 最小知識のホスト](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) | 名前とタグのフィルターを持つ Pack Set、状態ごとの分岐、trim | 複数ロールのシステム、パートナー連携 |
| [R13. 1 バイトごとに電波占有時間がかかる](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) | `[MinMax]`、varint、時間型、Value Pack、カスタム属性 | 携帯回線、衛星、低消費電力無線でのテレメトリ |
| [R14. プロトコルが強制するワークフロー](#r14-protocol-enforced-workflows-no-command-out-of-order) | 状態と分岐、主導側、`[Deadline]`、`[Idle]` | ロボット、バルブ、オペレーターコンソール |
| [R15. 自分のデータ構造へ直接取り込む](#r15-ingest-straight-into-your-own-data-structures) | 抽象（`-`）pack、方向ごとに 1 つのバッファー、コンパクトなエンコード | データ収集、大きなペイロードを扱う小型ゲートウェイ |
| [R16. 内部クラスタープロトコルとサーバーメッシュを同じポートで](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) | `Connects<Node, Node>`、多重化、接続タイムアウト | ブローカー、チャットサーバーとゲームサーバーのメッシュ |
| [R17. メタデータでルーティングし、ペイロードを見ない中間層](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) | pack ヘッダー（`HeaderFor`）、trim、時間型 | 監査証跡、トレーシング |
| [R18. チャットと共同作業](#r18-chat-and-collaboration-rooms-presence-turn-taking) | `[Grouped]` のルーム Actor、`[Idle]` のプレゼンス、順番交代の状態 | チャット、共同編集、ボット |
| [R19. 緊急コマンドのために停止するライブ映像と音声](#r19-live-video-and-audio-that-stop-for-an-urgent-command) | セグメントとしての名前付き `Stream` pack、中断可能なフレーミング、一度に 1 つの pack を送る送信器、独立した方向 | 映像をストリーミングするドローンとロボット、インターホン、現場カメラ |
| [R20. 1 つの pack、多数の受信者、コピーなし](#r20-one-pack-many-recipients-no-copies) | `send` は参照をキューに入れ、各接続は同じオブジェクトを自身のカーソルでシリアル化する | 全購読者へのイベント、フリートへの設定、ゲームのティック |
| [R21. 受信、保存、ブロードキャストを 1 回のパスで](#r21-receive-store-and-broadcast-in-one-pass) | 実装なしの pack、`Receiver.BytesCopy`、`Transmitter.Broadcaster`、受信側の配信保証区間 | 監視バックエンド、市場データハブ、データを永続化するチャットサーバー |
| [R22. 破損したバイトの後に復旧するシリアル回線](#r22-serial-links-that-recover-after-a-damaged-byte) | `Receiver.Framing` と `Transmitter.Framing`：pack ごとのフレーム、CRC-32C、次のマークでの再同期 | UART と RS-485 の回線、無線モデム |
| [R23. ロールと権限：1 つのホストで誰が何を使えるか](#r23-roles-and-rights-who-may-use-what-on-one-host) | `[Role]` 列挙型、pack、Actor、RPC 上の `[Can<…>]` と `[Role(…)]`、拡張する記述での `[Modify<…>]`、挿入ポイント | スタッフコンソール、管理ツール、1 つのクライアントアプリの階層 |
| [R24. Cloudflare 経由でも直接でも到達できる 1 つのサーバー](#r24-one-server-reached-through-cloudflare-and-directly) | アドレスによる `chooseChain`、サーバー上の TLS 1.3、内側の Noise | CDN 経由の Web クライアントと、直接入る自分のホスト（1 つのポートで） |

<a id="r1-object-storage-that-keeps-bytes-it-cannot-read"></a>
### R1. 読み取れないバイトを保持するオブジェクトストレージ

*用途：アーカイブ内の車両の走行ログ · メディアストア内のチャットメッセージと添付ファイル · 監視バックエンド内のテレメトリサンプル · 録画した動画 · データベースの列に保持する任意のオブジェクト。*

**課題。** プロデューサーとコンシューマーの間にあるストアは、オブジェクトを後で使うために保持します。一般的な方法は 2 つあり、どちらにも問題があります：

- ストアが各オブジェクト型を理解します。この場合、schema を変更するたびにストアをビルドし直す必要があります。また、ストアは復号する必要があるため、鍵を持ちます。
- ストアが、プロトコルの外で手作業でシリアル化、圧縮、暗号化された blob を受け取ります。

**手作業での構築。**

- 長さ、型、バージョンを持つエンベロープ
- アプリケーションレベルの圧縮と暗号化（それぞれに独自の鍵配布が必要）
- 解析するストア、または誰もチェックできない blob を持つストア
- さらに、コンシューマー側で、各言語での、これらすべての逆の処理

**AdHoc：ストアは読み取らないストリームを保持します。** これらは、AdHoc の他のすべての場所と同じストリームです。フィールドの **trim** は、1 つの区間の生成されたコードに、選択した位置で止まるよう指示します。その位置で、生成されたコードはペイロードを生のバイトとして渡します。フレーミングは任意の `Stream` と同じです：`[len][data] … [0]`。

ストアのコードは、これらのバイトを到着するとすぐに自分のデータシンクに入れます。後で、ストアはソケットが送信できる状態になったときに、自分のデータソースからバイトを取り出します。これは、任意のサイズの blob で、一定のメモリで動作します。動画は [R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command) で、ファイルは [R10](#r10-files-media-and-ota-updates-of-any-size-resumable) で、同じように移動します。

保存される各オブジェクトは、2 つの選択で表されます：オブジェクトのどれだけが blob か、そしてストアがその blob をどの形式で保持するか。

| | **そのまま**保持 | **圧縮して**保持 | **圧縮・暗号化して**保持 |
|:--|:--|:--|:--|
| **オブジェクト全体が 1 つの blob** | `[Stream<In, Out>] Body doc;` | `[Zstd, Stream<In, Out>] Body doc;` | `[Zstd, AesCtr, Stream<In, Out>] Body doc;` |
| **オブジェクトの一部が blob**（ストアは他のフィールドを読み取る） | オブジェクトの一部のフィールドに同じ trim | 同じ | 同じ |

trim された各フィールドは個別のチェーンを持つため、1 つのオブジェクトが 3 つの形式すべてを同時に持てます。ストアは引き続きオブジェクトの通常のフィールドを読み取り、それらを使ってインデックスを作成し、フィルタリングします：

```csharp
public class AesCtrAttribute : StreamCipherStageAttribute {    // 自分の暗号ステージ
    public AesCtrAttribute() { }
    public AesCtrAttribute(Binary[,] key, Binary[,] iv) { }     // 実行時にプロデューサーとコンシューマーが挿入する
}

interface FromProducer : IfSendingFrom<Producer, ProducerToStore> { }   // ストアに入る区間
interface FromStore    : IfSendingFrom<Store,    StoreToConsumer> { }   // ストアから出る区間

public class Body      { [D(+4096)] string title; [D(1_000_000)] Binary[,] text; }
public class Thumbnail { [D(200_000)] Binary[,] png; }
public class Secret    { [D(+256)] string iban; [D(+256)] string passport; }

// オブジェクト全体を 1 つの blob として、3 つの形式のそれぞれで保持する
public class PutPlain      { ulong object_id; [Stream<FromProducer, FromStore>]               Body doc; }
public class PutCompressed { ulong object_id; [Zstd, Stream<FromProducer, FromStore>]         Body doc; }
public class PutSealed     { ulong object_id; [Zstd, AesCtr, Stream<FromProducer, FromStore>] Body doc; }

// 一部をストアが読み取るフィールドとして、一部を blob として保持するオブジェクト
public class Record
{
    ulong           object_id;                                           // ストアはこれらのフィールドを読み取り、
    long            created;                                             // これらでインデックスを作成し、フィルタリングする
    [D(+64)] string owner;
    [Stream<FromProducer, FromStore>]               Thumbnail thumbnail; // そのまま保持する blob
    [Zstd, Stream<FromProducer, FromStore>]         Body      body;      // 圧縮した blob
    [Zstd, AesCtr, Stream<FromProducer, FromStore>] Secret    secret;    // 圧縮して暗号化した blob
}
```

<details>
<summary>動作、機能する理由、制限</summary>

![3 つのホストが横に並んでいます：Producer、Store（円柱）、Consumer。Producer と Consumer は、それぞれ型付きの Document カードと、カスタム AesCtr ステージの鍵を持ちます。Store は、object_id でインデックスされたバイトのブロックの山と、×印の付いた 3 つのチップを持ちます：schema なし、鍵なし、ステージを実行しない。2 本のワイヤーレーンが、チャンク分割のフレーミングで、同じハッチングされた封印済みチャンクを運びます：Producer から Store への Put と、Store から Consumer への Found。ストアの上では、ハッチングされた 2 つのサンプルの間の等号が次のことを示します：バイト単位で同一であり、保存したものがそのまま再生されます。ストアの横の表示：データシンク、バイトは到着した時点で入り、ストアはペイロード全体を決して保持しません。データソース：バイトはソケットの準備ができた時点で出ていき、デコードも再エンコードもありません。各ホストの下には、そのチェーンがあります。Producer は完全なチェーンを実行します：Document、Zstd、AesCtr、ワイヤー。Store は自身の区間で何も実行しないため、Store のチェーンは切断点まで灰色です。切断点はワイヤーの直前にあります。Consumer は逆のチェーンを実行し、ワイヤーから型付きの Document に戻します。フッター：Document に新しいフィールドが加わっても、ストアはビルドし直しません。保存されたバイトは、切断点の左側のステージに結び付いたままです。](docs/img/readme-object-store.ja-JP.svg)


AdHocAgent は、各チェーンを自分が理解したとおりに表示します。`Record.secret` の場合：`leaf -> Zstd -> AesCtr -> |cut ToStream(Producer@ProducerToStore) FromStream(Store@StoreToConsumer)| -> wire`。

![AdHoc のストアが保持するものを示すグリッドです。3 つの列：そのまま（[Stream<In, Out>]）、圧縮（[Zstd, Stream<In, Out>]）、圧縮と暗号化（[Zstd, AesCtr, Stream<In, Out>]）。1 行目は、オブジェクト全体が 1 つの blob の場合です：型付きの object_id の横に doc blob があります。blob は、そのままの場合は幅が広く縞模様で、圧縮した場合は幅が狭く黄色で、封印した場合は同じく幅が狭く、ハッチングされ、錠が掛かっています。2 行目は、オブジェクトの一部が blob の場合です：1 つの Record が列をまたいで並びます。Record には型付きの object_id、created、owner があり、ストアはこれらを読み取って、インデックスの作成とフィルタリングに使います。次に、そのまま保持する thumbnail、圧縮して保持する body、圧縮・暗号化して保持する secret があります：1 つのオブジェクトに 3 つの形式。列の下：保存された blob をデコードできるのは誰か。1 列目では、schema を持つ任意のホスト。2 列目では、schema と解凍器を持つホスト。3 列目では、鍵を持つプロデューサーとコンシューマーだけで、ストアは読み取れません。下部の帯：同じストリーム。各 blob はチャンク（len data len data とゼロの終端）として、自分のデータシンクに入り、自分のデータソースから出ていきます。どのサイズの blob も一定のメモリで済み、受信したものと再生するものは、バイト単位で等しくなります。どの列でも、ストアはステージを実行せず、鍵を持ちません。](docs/img/readme-object-store-forms.ja-JP.svg)

実行時：

- プロデューサーは型付きのオブジェクトをシリアル化します。trim された各フィールドは、それぞれのチェーンを実行します：なし、`Zstd`、または `Zstd` の次に自分の暗号。
- 切断点は各チェーンのワイヤー側の端にあります。このため、3 つの形式のどれでも、ストアはステージを実行せず、鍵を持ちません。ストアは各 blob をワイヤーから来たバイトとして受け取り、後でまったく同じバイトを再生します。受信するものと送信するものは、バイト単位で同一です。
- コンシューマーは逆のチェーンを実行し、プロデューサーが送信した `Record` をそのまま受け取ります。`Thumbnail` は変更されずに届き、`Body` は解凍され、`Secret` は復号されて解凍されます。
- ストアは blob の型のコードを受け取らず、読み取るフィールドだけを必要とします。`Body`、`Thumbnail`、`Secret` に新しいフィールドが加わっても、ストアを変更することも、ビルドし直すこともありません。
- AdHoc 自体もこのように動作します：ジェネレーターは、AdHocAgent がアップロードする記述アーカイブを、ワイヤーから来たとおりに保存します。テレメトリストアも同じように動作します。テレメトリストアはサンプルをバイトとして保持し、`[FromStream<…>]` で送り出します。

**形式の比較。**

| ストアが保持する形式 | 保存時のサイズ | 保存された blob をデコードできるのは誰か | ストアが実行するもの、保持するもの |
|:--|:--|:--|:--|
| そのまま | シリアル化されたオブジェクト | その schema を持つ任意のホスト | なし |
| 圧縮 | より小さい：プロデューサーが 1 回だけ圧縮 | schema と解凍器を持つホスト | なし |
| 圧縮と暗号化 | 圧縮後のサイズ、封印済み | プロデューサーとコンシューマーだけ（両者が鍵を持つ） | なし、鍵もなし |

切断点を移動することもできます。切断点をチェーンの途中に置くと、ストアは圧縮されたバイトを保持でき、回線自体は暗号化されたままです。たとえば `[Zstd, Stream<In, Out>, ChaCha20]` では、バイトはワイヤー上で接続の鍵によって暗号化され、保存時は圧縮された状態で保持されます。この場合、ストアは切断点の右側のステージの逆を実行します。切断点がどこにあっても、ストアは blob の schema を必要としません。

**機能する理由。**

- ストアは読み取るフィールドだけに依存し、blob の schema には決して依存しません。
- ストアを通る経路では、デコードも、再エンコードも、再圧縮もありません。ストアのメモリが blob 全体を保持することは決してありません。
- 自分の暗号を使うと、ストアは保持するものを読み取れません。鍵を持つのはプロデューサーとコンシューマーだけです。
- オブジェクト全体か一部か、そのままか、圧縮か、封印か：どれもフィールドに対する宣言であり、別のストアではありません。

**制限。**

- trim を付けられるのは、pack 型のフィールド、`Stream` フィールド、名前付き `Stream` pack、または単一の `string` です。プリミティブ型やコレクションには付けられません。このため、そのようなデータは pack に入れ、その pack を trim します。
- 保存されたバイトは、切断点の左側のステージと、ペイロードのレイアウトに結び付いています。このため、保存するチェーンには[フロー](MANUAL.ja-JP.md#flows---a-chain-declared-once)で 1 回だけ名前を付け、このフローとアーカイブされた pack を凍結したままにします。新しい形式には、それらの横に新しいフローと新しい pack を宣言します。
- キーストリーム暗号は内容を秘匿しますが、認証はしません。完全性のためには、バイトを認証する自分のステージ（MAC）を追加します。
- 再生される切断点では、組み込みの `[ChaCha20]` を右側に置きます。`[ChaCha20]` は 1 つの接続のセッション鍵でバイトを封印するため、ペイロードを読み取ってはならないストアでは自分の暗号を使います。
  - ✗ `[ChaCha20, Stream<In, Out>]`：保存されたバイトは、コンシューマーの接続が持たない鍵で封印されます。
  - ✓ `[Zstd, AesCtr, Stream<In, Out>]` または `[Zstd, Stream<In, Out>, ChaCha20]`。

→ MANUAL：[trim](MANUAL.ja-JP.md#trims) · [保存されるペイロードに trim が必要な理由](MANUAL.ja-JP.md#why-a-stored-payload-needs-a-trim) ·
[3 つの trim と、各側が保持するもの](MANUAL.ja-JP.md#the-three-trims-and-who-holds-what) ·
[フィールドまたは pack に trim を書く](MANUAL.ja-JP.md#writing-a-trim-on-a-field-or-on-a-pack) ·
[選んだ深さでチェーンを切断する](MANUAL.ja-JP.md#cutting-a-chain-at-a-chosen-depth) ·
[深さが、ストアが実行すべきものを決める](MANUAL.ja-JP.md#the-depth-decides-what-the-store-must-run) ·
[trim による保存と再生](MANUAL.ja-JP.md#store-and-replay-with-trims) · [名前付き Stream pack の trim](MANUAL.ja-JP.md#trims-on-named-stream-packs) ·
[Stream のフレーミング](MANUAL.ja-JP.md#stream-framing---chunked-and-interruptible) · [カスタム変換ステージ](MANUAL.ja-JP.md#custom-transform-stages) ·
[フロー](MANUAL.ja-JP.md#flows---a-chain-declared-once)

</details>

<a id="r2-versioning-without-version-fields"></a>
### R2. バージョンフィールドなしのバージョン管理

*用途：現場で稼働するファームウェアの世代 · ユーザーが決して更新しないアプリのバージョン · 古いバックエンドの横に置く新しいバックエンドの世代。*

**課題。** 古いファームウェアや古いアプリは何年も使われ続けます。このため、各メッセージがバージョンを運び、各ハンドラーにはバージョンごとの分岐があります。フィールドの削除は危険なので、誰もフィールドを削除しません。サーバーの新しいバージョンは、新しいポートと、移行のための時間枠を意味します。

**手作業での構築。**

- 各メッセージのバージョンフィールドと、各ハンドラーの `switch (version)`
- 永久に「互換性のために省略可能」のままのフィールド
- バージョン付きのポートやパスと、ロードバランサーの規則
- 互換性のテストマトリックス

**AdHoc。** 更新できないデプロイ済みの世代は**編集しないでください**。新しい世代は、専用の接続を持つ**新しいホスト**です。この接続は、古い接続の横に宣言します。マルチプレクサーが、両方の世代を 1 つのポートの背後に置きます：

```csharp
class PositionV2 { float lat; float lon; }                // ファームウェア 2.x のビルドの基になったもの
class Position   { double lat; double lon; float speed; }

/// <see cref="InJAVA"/>
struct Fleet : Host { }                                    // バックエンド
/// <see cref="InCS"/>
struct VehicleLegacy : Host { }                            // ファームウェア 2.x、現場でまだ稼働中
/// <see cref="InCS"/>
struct Vehicle : Host { }                                  // ファームウェア 3.x

interface TelemetryLegacy : Connects<VehicleLegacy, Fleet> { [l____________<PositionV2>] struct Start { } }   // 凍結
interface Telemetry       : Connects<Vehicle, Fleet>       { [l____________<Position>]   struct Start { } }   // 自由に変更できる

interface FleetPort : Multiplex<(Telemetry, TelemetryLegacy)> { }   // 両方の世代、1 つのポート
```

<details>
<summary>動作、機能する理由、制限</summary>

実行時：

- ポート上の各ソケットは 1 バイトで始まります：発信するホストの mux id です。最初の pack が届く前に、生成された `FleetPort.apply(id)` が、そのソケットをその世代の接続に渡します。このバイトの後は、どの pack にも何も追加されません。
- 古いデバイスは、ビルドされたときの pack と状態マシンを使い続け、新しいデバイスは `Telemetry` のすべての変更を受け取ります。ハンドラーが、通信相手のバージョンを問い合わせることは決してありません。
- CI は古い世代を凍結したままにします。`AdHocAgent ./FleetProtocol.cs~` は、編集が影響するホストを表示し、その結果を `adhoc-impact` JSON としてレポートページに入れます。この JSON を `impact.json` に抽出した後、凍結されたホストがリストにある場合は、1 行でビルドを失敗させます：

  ```shell
  jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json || exit 1
  ```

- サーバーも同じように世代を持ちます：専用のマルチプレクサーを持つ `FleetV2` です。生成された 2 つのマルチプレクサーは、同じポートの背後で 1 つの関数にまとめられます。

![3 つのフェーズからなるタイムラインで、フェーズの間は破線で区切られています。フェーズ 1：2.x デバイス（ホスト Vehicle）が Fleet のポート 443 に発信します。そこでは、ロータリースイッチとして描かれたマルチプレクサー FleetPort.apply(id) が、デバイスを接続 Telemetry に渡します。Console がポートを共有しているため、ポートは最初の日から多重化されています。各デバイスは、ソケットを最初のバイト（発信するホストの mux id）で始めます。フェーズ 2：2.x デバイスは、今は VehicleLegacy です（IDE で名前を変更、バイトは同じ）。これらのデバイスには南京錠があります：凍結され、決して編集されません。その横には、自由な 3.x の Vehicle デバイスがあります。どちらも同じポートに発信します。Fleet の内部では、最初のバイトが各ソケットを、PositionV2 を使う TelemetryLegacy か、Position を使う Telemetry に送ります。その下では、CI ゲートが AdHocAgent FleetProtocol.cs~ を実行し、adhoc-impact JSON を読み取ります。VehicleLegacy が update または removed にあると、ゲートは失敗します。フェーズ 3：3.x の Vehicle が凍結された世代になります。4.x デバイス（新しいホスト VehicleV4）が、新しい接続 TelemetryV4 で到着します。2.x の列は淡くなります：廃止され、2.x デバイスはわずかしか残っていません。VehicleLegacy と TelemetryLegacy はポートに残るため、それらのバイトが新しいホストに与えられることはありません。ポート内の TelemetryLegacy は淡く表示され、CI は今度は Vehicle を守ります。下部を横切るリボン：どの pack にもバージョンフィールドがなく、どのハンドラーにもバージョンによる switch がありません。1 バイトはソケットごとであり、pack ごとでは決してありません。](docs/img/readme-generations-timeline.ja-JP.svg)

**機能する理由。**

- ワイヤー上にバージョンフィールドがなく、コードにバージョンの分岐もありません。最初のバイトが、ソケットごとに 1 回、答えを示します。
- 古い方言は凍結されています。新しい方言では、pack の削除、状態の名前変更、型の変更ができます。
- 世代を廃止するには、そのホスト、接続、pack を、番号テーブル内のそれらの行とともに削除します。これは、このホストのデバイスがもう発信できなくなったときに行います。他のホストのバイトは変わりません。
- 変更のたびに、自動チェックが、どの編集も凍結された世代を変更していないことを確かめます。
- クライアントとサーバーのすべての世代が、1 つのリスナー、1 つの証明書、1 つの NAT の穴を共有します。

**制限。**

- この方法は、既知のデバイス群に適しています：自分が出荷したデバイスで、廃止日を自分で管理できるものです。世代の数に制限のないオープンなエコシステムには適しません。
- 「凍結」は、文字どおりの凍結を意味します。pack にはフィールドタグがないため、どこかに追加されたフィールド、より広い型、異なるフィールドの順序は、異なる pack になります。
- このバイトはホストの mux id で、記述の番号テーブルに保持されます。ホストを追加または削除しても、他のホストのバイトは変わりません。しかし、削除したホストのバイトは空きになり、マルチプレクサーへの発信を始める新しいホストがそれを得ることがあります。現場のデバイスは、ビルドされたときのバイトを送信し続けます。このホストのデバイスが発信できる間は、廃止したホストとその接続をマルチプレクサーに残しておきます。
- AdHocAgent が mux id を与えるのは、マルチプレクサーに発信し mux id を持たないホストだけで、mux id を解放することは決してありません。互いを見ない記述の 2 つのブランチが、1 つのバイトを 2 つのホストに与えることがあります。このような衝突と、もう使われていないバイトは、自分で解決します（[ホストの mux id](MANUAL.ja-JP.md#the-mux-id-of-a-host)）。
- マルチプレクサーには、少なくとも 2 つの接続が必要です。廃止によって接続が 1 つだけになる場合は、廃止した接続をタプルに残しておきます。

→ MANUAL：[プロトコルの進化](MANUAL.ja-JP.md#evolving-a-protocol) ·
[新しい世代は新しいホスト](MANUAL.ja-JP.md#a-new-generation-is-a-new-host) ·
[ワイヤーを変えるものと変えないもの](MANUAL.ja-JP.md#what-changes-the-wire-and-what-does-not) ·
[世代を分けることが適する場合](MANUAL.ja-JP.md#when-separate-generations-fit) ·
[1 つのポートの背後にある複数の世代](MANUAL.ja-JP.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[1 つのポートの後ろにある複数のサーバー世代](MANUAL.ja-JP.md#server-generations-behind-one-port) ·
[パイプラインで凍結された世代を守る](MANUAL.ja-JP.md#guarding-a-frozen-generation-in-a-pipeline)

</details>

<a id="r3-one-public-port-for-many-services"></a>
### R3. 多くのサービスに 1 つの公開ポート

*用途：ブラウザー、モバイルアプリ、管理ツールの前に置くエッジサーバー · インターネットに決して出してはならないバックエンド。*

**課題。** 各サービスには、専用のポート、ファイアウォール規則、証明書が必要です。モバイルクライアントは、公開してはならないバックエンドに到達する必要があります。このため、バックエンドの前に置いたプロキシが、すべてのデータをデコードしてから再びエンコードします。

**手作業での構築。**

- サービスごとのポート、またはルーティングのために各リクエストを調べるプロキシ
- クライアントのプロトコルを終端し、各呼び出しをやり直すゲートウェイ
- エンドポイントごとの証明書とファイアウォール規則

**AdHoc。** マルチプレクサーに、ポートを共有する接続を列挙します。このリストには、エッジホストを含まない接続も入れられます：

```csharp
// ホストの言語マーカーは省略
struct Browser : Host { }  struct Admin : Host { }  struct Mobile : Host { }
struct Edge    : Host { }   // 公開ポートを所有する
struct Backend : Host { }   // Edge からだけ到達できる

interface Console     : Connects<Browser, Edge>    { /* 状態と分岐 */ }
interface AdminLink   : Connects<Admin,   Edge>    { /* ... */ }
interface EdgeBackend : Connects<Edge,    Backend> { /* ... */ }   // 搬送接続
interface Query       : Connects<Mobile,  Backend> { /* ... */ }   // Edge はこの接続の当事者ではない

interface EdgePort : Multiplex<(Console, AdminLink, Query)> { }
```

<details>
<summary>動作、機能する理由、制限</summary>

実行時：

- 各ソケットの最初のバイトが、発信するホストを示します。Browser と Admin は、Edge 自身が処理する接続に渡されます。
- Mobile も同じポートに発信しますが、`Query` は Mobile と Backend を結ぶ接続です。Edge は `Query` のバイトを `EdgeBackend` 上のトンネルで運び、デコードしません。Backend は決して公開されず、Mobile と Backend の間に直接の回線は必要ありません。
- 接続に `[Noise]` を付けると、この型の実行時のすべての接続が暗号化されます：まず Noise ハンドシェイク、次に ChaCha20-Poly1305 レコード。最初のバイトは暗号化されません：ハンドシェイクの前に送られます。
- デプロイ時に、1 つの共有ポートか、接続ごとに 1 つのポートかを選択します。どちらの形も、同じ生成されたコードで処理されます。混在した形では、たとえば管理用の接続を、LAN からだけ到達できるポートに置けます。

![2 つのパネル。左側（暗く表示）：サービスごとのポート。Browser と Admin は Edge の 2 つのポートに発信し、Mobile は Backend のポートに発信します。ポートが 3 つ、証明書のバッジが 3 つ、ファイアウォールのタグが 3 つあります。Backend は赤い警告の三角形の下で、インターネットに公開されています。右側：1 つのポート。Browser、Admin、Mobile は、それぞれ Edge の単一のポート 443 に発信します。各矢印の先端には、その最初のバイトを表す小さな黄色の四角があります：Browser のバイト、Admin のバイト、Mobile のバイト。ポートには錠があります。注記：Edge の X25519 鍵、Noise NK ハンドシェイク、その後は各接続で ChaCha20-Poly1305 レコード、そして最初のバイトはハンドシェイクの前に暗号化されずに送られます。Edge の内部では、ロータリースイッチとして描かれたマルチプレクサー EdgePort.apply(id) が、Browser と Admin を、Edge 自身が処理する接続 Console と AdminLink に渡します。Mobile の接続である Query は、紫の破線のトンネルとして、物理区間 EdgeBackend に沿って Backend まで続きます。Backend は「プライベートネットワーク」というラベルの壁の向こうにあり、公開されていません。Edge は Query をデコードしません。フッター：1 つのリスナー、1 つのアドレス、1 つの証明書、1 つの NAT の穴。共有ポートか別々のポートかはデプロイ時に選択し、生成されたコードは同じです。](docs/img/readme-edge-port.ja-JP.svg)

**機能する理由。**

- 1 つのリスナー、公開するアドレスが 1 つ、更新する証明書が 1 つ、NAT に開ける穴が 1 つ。
- バックエンドはプライベートなままです。エッジは `Query` を中継し、再実装はしません。
- 発信先のアドレスだけを共有するピアは、それぞれの接続、pack、状態マシンを保ちます。
- pack には何も追加されません：このバイトは、ソケットごとに 1 回だけ送信されます。

**制限。**

- 中継される接続には、搬送接続がちょうど 1 つ必要です：ポートのホストと、中継される接続の一方のホストとの間の物理接続です。搬送接続がない場合、または 2 つある場合、AdHocAgent は停止し、何を変更すべきかを示します。
- 多重化ポートは TCP または WebSocket です。リストには、`[UDP]` 接続も仮想接続も入れられません。
- ポートが多重化されていることに、両側が合意する必要があります。
- プールされた接続オブジェクトは、呼び出し元を 1 つずつ順に処理します。このため、その `Connection Release` region とクローズ時に、自分のフィールドをクリアします。

→ MANUAL：[多重化](MANUAL.ja-JP.md#multiplexing) · [マルチプレクサーを宣言する](MANUAL.ja-JP.md#declaring-a-multiplexer) ·
[多重化されたソケットの最初のバイト](MANUAL.ja-JP.md#the-first-byte-of-a-multiplexed-socket) ·
[一度宣言し、デプロイ時に選ぶ](MANUAL.ja-JP.md#declared-once-chosen-at-deployment) ·
[マルチプレクサー内の中継される接続](MANUAL.ja-JP.md#relayed-connections-in-a-multiplexer) ·
[多重化ポートの配線](MANUAL.ja-JP.md#wiring-a-multiplexed-port) · [暗号の鍵](MANUAL.ja-JP.md#keys-of-a-cipher)

</details>

<a id="r4-a-client-that-never-loses-an-order-or-an-event"></a>
### R4. 注文もイベントも決して失わないクライアント

*用途：エレベーター内で支払いをするスマートフォン · 数分ごとに切れる携帯回線上のトラッカー · 地下室で使うフィールドサービスアプリ。*

**課題。** 注文やアラームが半分だけ送信されたときに、ソケットが切れます。再送信すると、ピアが 2 回受け取ることがあります。再送信しなければ、失われます。再接続の後、両側はもう一度ログインし、どこで止まったかを探します。

**手作業での構築。**

- 送信トレイ、シーケンス番号と確認応答、再試行ループ
- 冪等キーと、サーバー上の重複排除テーブル
- 「どこまで進んだか」を確かめるハンドシェイク付きの、再接続の状態マシン

**AdHoc。** ソケットが閉じた後にセッションがどれだけの時間残るかと、各側がどの pack を配信保証付きで送信するかを宣言します：

```csharp
[Resumable(30 * 60)]
interface Shop : Connects<App, Backend> {
    [Resumable(0)] [L____________<Authorizing, App.Login>] struct Start { }       // ログイン前は保持するものがない
    [Resumable(0)] [____________R<Working, Backend.Welcome>]
                   [____________R<Close, Backend.Denied>]  struct Authorizing { }

    [Resumable(60 * 60 * 24)]                                // 作業中のセッションは、そのスマートフォンを 1 日待つ
    [l____________<(App.Order, App.Location)>]               // Location：スナップショット、次の Location が置き換える
    [____________r<(Backend.Receipt, Backend.Welcome)>]      // Welcome も：取り戻されたセッションが新しいログインに応答する
    struct Working { }

    interface FromApp     : Resumable<App, App.Order>         { int resumable_megabytes => 10; }   // 1 回だけ、順序どおりに
    interface FromBackend : Resumable<Backend, Backend.Receipt> { int resumable_megabytes => 4; }
}
```

<details>
<summary>動作、機能する理由、制限</summary>

バックエンドでは、再開は通常のログインハンドラー内の 1 回の呼び出しです（C#）：

```csharp
var ext = conn.ext_connection;
long session_id = pack.resume_token != 0 ? ext.reclaim(pack.resume_token, account_id)   // 証明済みのこのアカウントの保留中のセッションが、このソケットに移る
                                         : ext.identify(account_id);         // 最初のログイン
// ext.Internal を通して Welcome(session_id) で応答する：reclaim の後は、それが保留中のセッション
```

実行時：

1. ソケットが失われると、識別済みのセッションは**保留**されます。その Actor、Actor の状態、自分のオブジェクト、ジャーナルは残ります。ソケットとバッファーは、それぞれのプールに戻ります。
2. オフラインでも、アプリは注文の送信を続けられます。各注文はすぐにジャーナルに入り（上限 10 MB まで）、再接続の後に送り出されます。この間にアプリが送信する `Location` は破棄されます。
3. 新しいソケットでは、通常のログインが実行されます。バックエンドでは、`reclaim` が保留中のセッションを、`Working` のまま新しいソケットに移します。次に、両端で `resume` が発生します。
4. 受信側が自分の位置を報告し、送信側はそこから再送します。各注文は、**1 回だけ順序どおりに**届きます。半分まで送信されていた注文は、ソケットが止まったバイトから続きます。

コスト：

- 送信のたびに、配信保証付きの各 pack をジャーナルにコピーする
- 受信側が受け取る配信保証付き pack の 64 KiB ごとに、1 つの `Confirm_`。`Confirm_` は、pack ID だけからなるサービス pack です。

pack 自体は追加のデータを運ばず、配信保証付きでない pack はコピーされません。サービス pack は自動的に生成されるため、それらのために宣言するものはありません。

![3 本のレーンを持つタイムラインです：上に App、中央にワイヤー、下に Backend。3 つの帯があります：ソケット 1、ネットワークなし、ソケット 2。ソケット 1 では、Order 41 がチェックマーク付きで届き、Receipt 41 が返ってきます。Location のスナップショットが通過します。ソケットが切れる位置で、赤い印が Order 42 を切断します：失われました。ギャップでは、App レーンの下で、ジャーナルが 42 と 43 を保持しています。Order 43 はオフラインで送信され、ジャーナルに入ります。Order 41 は確認応答の後に解放されます。オフラインで送信された Location は破棄されます。ギャップでは、Backend レーンに保留中のセッションの箱が表示されます。この箱は、まだ Working にある Actor、自分のオブジェクト、セッションのジャーナルを保持し、ソケットもバッファーもありません。セッションは最大 Resumable(60 * 60 * 24) 秒待ちます。ソケット 2 では：トークン付きの Login、次に Backend での reclaim。保留中のセッションはソケット 2 に移り、両端で resume が発生します。Backend は Continue_ サービス pack を返します。次に、Order 42 と 43 がジャーナルから再送され、1 回だけ順序どおりにチェックマークが付きます。フッター：Resumable と Resumable<App, App.Order> を宣言し、reclaim の呼び出しを 1 つ書きます。対象外：resumable_sync_ms なしの再起動、またはジャーナルファイルを持たない送信側。この場合は resume(null) と新しい同期が発生します。](docs/img/readme-never-lose.ja-JP.svg)

**機能する理由。**

- 2 種類の宣言と 1 回の呼び出しが、送信トレイ、再送プロトコル、重複排除機構、再接続の状態マシンに代わります。
- 再開は 2 つ目のプロトコルではありません。同じログインと、1 回の `reclaim` 呼び出しです。サーバー上の対話は、以前と同じオブジェクトで続きます。
- 信頼性は pack ごとに選択します。スナップショットはジャーナルに入りません。
- ジャーナルが上限に達すると、送信キューが止まります。これはバックプレッシャーであり、無制限の増大ではありません。

**制限。**

- 保証は、送信側のジャーナルファイルがある間だけ続きます。再起動の後、セッションは `resumable_sync_ms` がある場合にだけ続きます。それ以外の場合、受信側は `resume(null)` を受け取り、再び同期します。
- ジャーナルファイルが失われても残す必要がある状態は、pack として記述し、保存します。ファイル内でもデータベースの行でも、pack はワイヤー上と同じバイトです。起動時に、これらの pack から状態を再構築します。
- アプリを含む各側は、配信保証付き pack を送信する前に、その接続を識別します。
- セッション ID は秘密ではありません。`reclaim` の前にピアを認証します。

→ MANUAL：[セッション、配信保証、UDP](MANUAL.ja-JP.md#sessions-guaranteed-delivery-udp) ·
[セッションを保留する](MANUAL.ja-JP.md#parking-a-session) · [喪失の瞬間に転送中だった pack](MANUAL.ja-JP.md#packs-in-flight-at-the-moment-of-loss) ·
[接続を受け入れた側で続ける：reclaim](MANUAL.ja-JP.md#continuing-on-the-accepting-side-reclaim) ·
[配信保証](MANUAL.ja-JP.md#guaranteed-delivery) · [ジャーナルのしくみ](MANUAL.ja-JP.md#how-the-journal-works) ·
[保証のコスト](MANUAL.ja-JP.md#what-the-guarantee-costs) ·
[送信側がジャーナルを失った場合](MANUAL.ja-JP.md#when-the-sender-has-lost-its-journal) ·
[セッションの識別情報の落とし穴](MANUAL.ja-JP.md#pitfalls-of-session-identity)

</details>

<a id="r5-guaranteed-where-it-matters-fresh-after-a-reconnect"></a>
### R5. 重要な所では配信保証付き、再接続後も最新

*用途：マルチプレイヤーゲーム · ときどき切れる無線回線やモバイル回線上のロボット、ドローン、農業機械。*

**課題。** 入力、コマンド、チャットは 1 回だけ順序どおりに届く必要がありますが、位置やバッテリーの読み取り値には、信頼性よりも新しさが必要です。TCP は損失のたびに止まり、すでに古いデータを再送します。素の UDP はコマンドを失います。回線は NAT も通り、暗号化する必要があります。

**手作業での構築。**

- セッションの復元と、再接続の経路
- コマンドのためのシーケンス番号、確認応答、再送キュー
- これらをすべて使わない、サンプル用の 2 つ目の経路
- NAT の keepalive と、両側の TLS 構成

**AdHoc。** UDP 上では、各 pack は既定で配信保証付きです。失われてもよい pack に名前を付けます：

```csharp
interface Volatile : _<(Client.PlayerPosition, Server.Telemetry)> { }   // スナップショット：次のものが前のものを置き換える

[UDP<Volatile>(30 * 60)]                          // UDP 上、保留中のセッションは最大 30 分待つ
interface GameLink : Connects<Client, Server> {   // ここには Resumable<...> がない：それ以外はすべて、すでに配信保証付き
    [l____________<(Client.Input, Client.PlayerPosition, Chat)>]
    [____________r<(Server.Score, Server.Telemetry, Chat)>]
    struct Play { }
}
```

<details>
<summary>動作、機能する理由、制限</summary>

実行時：

- AdHocAgent は、各ホストに配信保証区間を宣言します。この区間は、そのホストが送信するもののうち、`Volatile` 以外のすべてを対象とします。受信側が失われたデータグラムを見つけると、送信側は、そのデータグラムの配信保証付き pack をジャーナルから再送します。失われた位置は失われたままで、次の位置はすでに送信中です。
- 各データグラムには 9 バイトのヘッダーがかかり、このヘッダーが確認応答も運びます。
- ランタイムは、送信のない状態が 15 秒続くと ping を送り、NAT のバインディングを維持します。また、輻輳制御で速度を制御し、最大 1200 バイトのデータグラムペイロードを送信します。
- 接続に `[Noise]`（NK、IK、または KK）を付けると、各データグラムは暗号化され、認証されます（16 バイトのタグ）。
- 接続上のチェーン（`[Zstd]`、`[ChaCha20]`）は pack ごとに適用されます。このため、失われたデータグラムが、次の pack のための圧縮器や暗号を壊すことはありません。
- ピアがすべての通信を止めると、その識別済みのセッションは、TCP と同じように保留されます。その後、オフラインになったプレイヤーは同じセッションに戻れます。
- `PlayerPosition`（2 つの float、64 ビット）は Value Pack です：C# と Java では 1 つの 64 ビットの数値であり、サンプルごとのオブジェクトはありません。

![左に Client、右に Server があります。その間では、点線の UDP の線の上に 6 つのデータグラムが並んでいます。各データグラムは、番号を運ぶ短いヘッダー部分で始まります。1 つのラベルがそれを説明します：9 バイトのヘッダー、フラグ、接続 ID、シリーズ、番号を含む。データグラムの内部では、番号 1 から 5 と小さなジャーナルの記号が付いた、オレンジ色の実線の Input と Chat の pack が配信保証付きです。灰色の破線の Position の pack は配信保証付きではありません。Input 3、Chat 4、Position を含む 3 番目のデータグラムに、赤い印が当たります：失われました。Position だけを含む 4 番目のデータグラムは番号のギャップを示し、受信側は続きを要求します。1 行目、配信保証付き、Server が受信するもの：Input 3 と Chat 4 が、「ジャーナルから再送」というタグ付きで、5 番目のデータグラムで再び届きます。pack は 1 回だけ、順序どおりに届きます：1 2 3 4 5。2 行目、配信保証なし：失われた Position には×印があり、次の Position が届きます。次のものがそれを置き換え、再送はありません。左下にオレンジ色で UDP<Volatile>(30 * 60)、キャプション：TCP では、失われてはならない pack に名前を付けます。UDP では、失われてもよい pack に名前を付けます。注記：Position は、フィールド float x と float y を持つ PlayerPosition です。64 ビット、1 つの数値：Value Pack です。設定カード：NAT 用の keepalive 15 秒、idle 30 秒、mtu 1200 バイト、window 256 KiB、輻輳制御オン、X25519 鍵。各データグラムは、16 バイトのタグで暗号化され、認証されます。](docs/img/readme-udp-selective.ja-JP.svg)

**機能する理由。** 信頼性は、pack ごとに名前で指定する宣言です：

- *TCP では、失われてはならない pack を選択します。*
- *UDP では、失われてもよい pack を選択します。*

1 つのソケット、1 つの状態マシン、1 組のハンドラーが、両方の種類の pack を運びます。損失回復、NAT の keepalive、輻輳制御、暗号化はランタイムの一部であり、ランタイムの設定で調整します。これらを別の層として保守することはありません。

**制限。**

- TypeScript では使えません：ブラウザーは UDP ソケットを開けないため、ブラウザーのプレイヤーは、WebSocket 接続上の別のホストになります。
- Dart は `dart:io` に UDP を持っていますが、Web ビルドにはありません。
- `[UDP]` 接続は専用のポートを持ち、マルチプレクサーには入れられません。
- `[UDP]` 接続のジャーナルは、送信するホストごとに 100 MB の固定サイズです。
- 配信保証付き pack を送信する前に、接続を識別します。

→ MANUAL：[UDP 接続](MANUAL.ja-JP.md#udp-connections) · [すべての pack を双方向で配信保証する](MANUAL.ja-JP.md#every-pack-guaranteed-both-ways) ·
[UDP で pack を保護対象外にする](MANUAL.ja-JP.md#leaving-packs-unguarded-on-udp) · [UDP 接続の規則](MANUAL.ja-JP.md#rules-for-udp-connections) ·
[pack の配信を保証する接続での pack ごとのチェーン](MANUAL.ja-JP.md#per-pack-chains-on-connections-that-guarantee-packs) ·
[Value Pack](MANUAL.ja-JP.md#value-packs)

</details>

<a id="r6-a-gateway-that-never-needs-a-schema-update"></a>
### R6. schema の更新が決して必要ないゲートウェイ

*用途：ゲートウェイの背後にあるセンサー · ランデブーブローカーを通してクラウドに到達する、NAT の背後のデバイス · ハブを通してプライベートなサービスに到達する、ブラウザーのダッシュボード · 車両が発信したバックエンドを通して 1 台の車両に到達する、技術者のツール。*

**課題。** 中間のホストは各メッセージをデコードしてから再びエンコードするため、メッセージごとに 2 回の処理と 1 つのヒープオブジェクトのコストがかかります。中間のホストは平文も見ます。メッセージに新しいフィールドが加わると、各ゲートウェイをビルドし直して、デプロイする必要があります。

**手作業での構築。**

- 各メッセージ型の独自のコピーを持つブリッジ
- 1 本のアップリンク上で多数のデバイスを多重化する、自分の方式
- ゲートウェイで終わる暗号化
- エンドツーエンドのバックプレッシャーがないキュー

**AdHoc。** 2 つのエンドポイントホストの間に**仮想接続**を宣言し、ゲートウェイはその経路上に置くだけにします：

```csharp
interface SensorToGateway : Connects<Sensor, Gateway> { [_____lr_____<Ping>] struct One { } }   // 物理区間
interface GatewayToCloud  : Connects<Gateway, Cloud>  { [_____lr_____<Ping>] struct One { } }

[Zstd(6), ChaCha20]                                   // エンドツーエンド：1 回だけ圧縮され、ゲートウェイの先まで封印される
interface SensorToCloud : VirtuallyConnects<Sensor, Cloud, Gateway> {
    int VirtuallyConnects<Sensor, Cloud, Gateway>.MaxTunnels => 65536;   // 多数のセンサー、1 本のアップリンク：2 バイトの tunnel_id
    [l____________<(Sensor.Reading, Sensor.Alarm)>]
    [____________r<Cloud.Config>]
    struct Run { }
}
```

<details>
<summary>動作、機能する理由、制限</summary>

実行時：

- Sensor と Cloud は、トンネル上で完全な接続（pack、Actor、状態マシン）を受け取ります。ゲートウェイは、生成された **Relay** とルーターを受け取ります。ルーターの `Tunneling` region で、自分のコードが `tunnel_id` をアウトバウンド接続に対応付けます。
- 中継は各トンネルのバイトを転送しますが、デコードも組み立てもせず、schema も持ちません。1 GB のトンネルでも 64 バイトのトンネルでも、中継が使うメモリは同じです。
- アップリンクが遅いと、中継は読み取りを止め、TCP のバックプレッシャーが元の送信側に届きます。ゲートウェイ内でキューが増えることはありません。
- フレームの途中でセンサーが消えると、そのセンサーのトンネルだけが `ABORT` で終わります。アップリンクと他のトンネルは続きます。Actor、期限、`[Grouped]`、配信保証は、直接の回線と同じように、トンネルを通して動作します。
- チェーンは 2 つのエンドポイントでだけ実行されるため、ゲートウェイは圧縮・暗号化されたチャンクを転送し、鍵を持ちません。無線区間にチェーンを追加することもできます：ホップ上のチェーンは回線を保護し、トンネルのチェーンは対話を保護します。

![左に 4 つのセンサー（トンネル 1 から 4）、中央に Gateway、右に Cloud があります。センサーからゲートウェイへは短い青い無線区間が伸び、それぞれ細いスリーブの中にあります。1 つの区間には両端に鍵の記号があり、ラベルは次のとおりです：無線区間ごとの省略可能なホップチェーン、回線だけを保護。ゲートウェイから Cloud へは、太い青いアップリンクが 1 本伸びます。アップリンクは、すべてのセンサーのトンネルフレームを混在させて運び、ラベルは frame = [id][tid][len][data]…[0] です。各フレームの tunnel_id は紫で、データは封印済みを示すハッチングです。上方では、紫の破線を入れ子にした束が、各センサーからゲートウェイの上を越えて、Cloud へ直接下りていきます。そのラベルは SensorToCloud: VirtuallyConnects<Sensor, Cloud, Gateway> で、エンドツーエンドの [Zstd(6), ChaCha20] が付いています。束の上には封印された封筒があり、注記は次のとおりです：封印済みチャンク、ゲートウェイは鍵を持たない。ゲートウェイの内部には、じょうご、小さなルーターテーブル、3 つのチップだけがあります。じょうごは Relay です：pack ID と tunnel_id を読み取り、領域を転送します。ルーターテーブルは Tunneling（自分のコード）です：tunnel_id からアップリンクへ。チップ：schema なし、鍵なし、メモリ内に 1 つの領域。オレンジ色の吹き出し：Sensor.Reading に新しいフィールドが加わっても、ゲートウェイはビルドし直しません。センサー 3 の無線区間は切れています（消失）。アップリンク上のそのフレームは、終端の代わりに赤い ABORT で終わります。トンネル 3 だけが終わります。アップリンクと他のトンネルは続きます。下部では、薄いオレンジ色のバックプレッシャーの矢印が、アップリンクからゲートウェイの下を通ってセンサーに戻ります。アップリンクが遅く、中継が読み取りを止め、TCP ウィンドウが閉じ、送信側が遅くなります。これはエンドツーエンドのバックプレッシャーであり、ゲートウェイ内でキューが増えることはありません。](docs/img/readme-gateway-relay.ja-JP.svg)

**機能する理由。**

- ゲートウェイは schema を知りません。センサーの pack が変わっても、ゲートウェイを変更することも、デプロイし直すこともありません。
- 一定のメモリとエンドツーエンドのバックプレッシャーが、増え続けるキューに代わります。
- 中継はステージのコードを持たず、平文を見ないため、ペイロードはホップを通っても機密のままです。
- 1 つの宣言から、ゲートウェイのコードとエンドポイントのコードが得られます。AdHocAgent は、経路を物理区間と照らしてチェックします。

中継が正しい選択になるのは、運ぶものを中間のホストが読んではならない場合だけです。中間のホストが何をする必要があるかで選択します：

| 中間のホストが行う必要があること | 使うもの | 解決策 |
|:--|:--|:--|
| 接続の間でバイトをルーティングし、決して読み取らない | 仮想接続と、その生成された Relay | この解決策 |
| 隠されたホストの前にある唯一の公開ポートになる | マルチプレクサー内の中継される接続 | [R3](#r3-one-public-port-for-many-services) |
| ペイロードを保持し、後でその schema なしで再生する | trim | [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read)、[R11](#r11-a-log-broker-that-compresses-once-and-fans-out) |
| メタデータでルーティングし、ペイロードを不透明のままにする | pack ヘッダーと trim | [R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) |
| 呼び出しに応答するために、さらに先を呼び出す | カスケード RPC | [MANUAL](MANUAL.ja-JP.md#cascading-rpc-multi-hop-relay) |
| 内容を調べる、変換する、またはファンアウトする | ストリーム API で自分が構築するスマート中間層（Smart middle）（AdHoc は生成しない） | [MANUAL](MANUAL.ja-JP.md#choosing-what-the-middle-tier-does) |

**制限。**

- `[ChaCha20]` は秘匿しますが、認証はしません。中継はトンネルを読み取れませんが、バイトを変更でき、エンドポイントはこの変更を検出しません。完全性のためには、MAC ステージを追加します。
- トンネル上のチェーンでは、自分のコードが両方のエンドポイントで鍵を挿入し、ストリームごとに新しい鍵を使います。
- 中継が遅いアウトバウンド接続を待つ間、そのインバウンド接続は他に何も受信しません。
- 仮想接続は物理区間だけを通り、マルチプレクサーのリストに入ることは決してありません。

→ MANUAL：[仮想接続と中継](MANUAL.ja-JP.md#virtual-connections-and-relays) ·
[仮想接続を宣言する](MANUAL.ja-JP.md#declaring-a-virtual-connection) ·
[トンネルのみの仮想接続と構造化された仮想接続](MANUAL.ja-JP.md#tunnel-only-and-structured-virtual-connections) ·
[MaxTunnels](MANUAL.ja-JP.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay：ランタイムプリミティブ](MANUAL.ja-JP.md#relay-the-runtime-primitive-on-a-relay-host) · [トンネルを閉じる](MANUAL.ja-JP.md#closing-a-tunnel) ·
[トンネル上の変換チェーン](MANUAL.ja-JP.md#transform-chains-over-a-tunnel) ·
[中間層の役割を選ぶ](MANUAL.ja-JP.md#choosing-what-the-middle-tier-does)

</details>

<a id="r7-live-dashboards-and-consoles-in-the-browser"></a>
### R7. ブラウザーで動くリアルタイムのダッシュボードとコンソール

*用途：Web アプリ · オペレーターコンソール · フリート管理と監視のダッシュボード。*

**課題。** TypeScript で作るブラウザーのダッシュボードは、次のすべてを 1 つの接続で必要とします：

- サーバーがプッシュするリアルタイムのデータ
- サーバーへの型付きの呼び出し
- ときどき、サーバーからブラウザーへの問い合わせ
- タブを閉じると終了する購読

**手作業での構築。**

- クエリ用のエンドポイントと、別のプッシュ用チャネル
- 型文字列とリクエスト ID を持つテキストのエンベロープ
- タイムアウト付きの、応答待ちリクエストのマップ
- スイーパー付きの購読者テーブル
- サーバーのクラスからコピーした TypeScript のインターフェイス
- 文字列として送信する 64 ビットの ID

**AdHoc。** 接続は 1 つ、Actor の形は 3 つで、形ごとに固有のコストがあります。`Dashboard` は `InTS` ホスト、`Server` は `InJAVA` ホストです：

```csharp
class Sample { int metric; longJS at; float value; }   // longJS：±2⁵² 以内に保つ 64 ビットのフィールド。TypeScript の number で正確

interface Console : Connects<Dashboard, Server>
{
    interface Notify : Actor                            // 関数グループ：応答を待たない送信、双方向
    {
        [____________r<(Note, Alert)>] struct Messages { }
        [l____________<Flag>]          struct Flags    { }
    }

    (L____________, CpuList) getCpu(ForPeriod req);     // RPC：ブラウザーがサーバーに問い合わせる
    (____________R, Status)  status(NoArg _);           // RPC：サーバーがブラウザーに問い合わせる

    [Idle(120)]                                         // 更新をやめたタブは解放される
    interface Feed : Actor                              // ステートフル：タブごとに有効な購読は最大 16 件
    {
        int Actor.MaxActiveInstances => 16;

        [L____________<Live, Subscribe>]
        struct Start { }

        [____________r<Sample>]                         // サーバーがプッシュする
        [l____________<Subscribe>]                      // リースを更新する
        [L____________<End, Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>動作、機能する理由、制限</summary>

![TypeScript のブラウザーダッシュボード 1 つと Java サーバー 1 つが、1 本の WebSocket で接続されています。3 つの対話の形に対応する 3 本のレーンがあります。オレンジはブラウザーが送信する pack、青はサーバーが送信する pack、黄は生成されるものを示します。Notify は関数グループです：サーバーが Note と Alert をプッシュし、ブラウザーが Flag を送信します。各ホストの 1 つの共有オブジェクトがこれらを処理し、取得、追跡、解放するものは何もありません。RPC getCpu：ForPeriod が出ていき CpuList が戻る間に、ブラウザーの呼び出し元インスタンスは Call、Reply、End と進みます。サーバーは、登録しないプール済みのコンテキストを通して応答します。RPC status は同じ形で、方向が逆です：サーバーが問い合わせ、ブラウザーが応答します。Feed：Idle 120 のもとで最大 16 件のステートフルな購読があり、それぞれが固有のアドレスを持つインスタンスのペアです。Subscribe が購読を開始し、サーバーが Sample pack をプッシュします。ブラウザーからの更新が購読を有効に保ちます。サーバー上では、ブラウザーが期限内に更新しないと、砂時計がインスタンスを終了します。サーバー自身の Sample は更新とはみなされません。ソケットは pack ID と Actor アドレスでディスパッチします。南京錠は、サーバーの鍵が各レコードを封印すること（Noise NK、ChaCha20-Poly1305）と、ブラウザーがこの鍵を固定することを示します。チップには「型文字列なし、相関 ID なし、switch なし、スイーパーなし」とあります。](docs/img/readme-recipe-dashboard.ja-JP.svg)


**実行時。**

- すべてのデータは、ブラウザーが発信する 1 本の WebSocket を通ります。受信器は pack ID と Actor アドレスでディスパッチし、型文字列では決してディスパッチしません。
- `Notify` は、ホストごとに 1 つの共有オブジェクトです。ブラウザーは `Notify.Flags.send_Flag(flag, conn)` をいつでも呼び出せます。取得、追跡、解放するものは何もありません。
- `getCpu`：応答は問い合わせたコードに届き、自分のコードはリクエスト ID を送信しません。プールに空きオブジェクトがあれば、どちらの側も呼び出しのために Actor オブジェクトを割り当てません。
- `Feed`：各購読は、固有のアドレスを持つインスタンスのペアです。`[Idle(120)]` を更新するのはブラウザーからの pack だけで、サーバーの `Sample` のプッシュは更新しません。その結果、フリーズしたタブの購読は自動的に終了します。タブを閉じると、接続とそのすべてのインスタンスが閉じます。
- 接続に `[Noise(NoiseAttribute.Pattern.NK)]` を付けると、この型の実行時の接続はすべて、`ws://` でも `wss://` でも暗号化されます。まず Noise NK ハンドシェイクを行い、次に各レコードに ChaCha20-Poly1305 を使います。TypeScript クライアントは、生成された region「The keys of Noise」でサーバーの鍵を固定します。

**機能する理由。**

- 1 つの記述が、TypeScript と Java の間のコントラクトです：型、プッシュ、双方向の呼び出し、購読のライフサイクル。ジェネレーターは両端に対応するコードを生成し、コントラクトの変更は 1 か所で行います。
- 各形は、必要なものにだけコストを払います：
  - 関数グループは何も作成せず、何も追跡しません。
  - RPC にはリクエスト ID のマップが不要で、応答側は何も登録しません。
  - 購読は、プール済みのインスタンスのペア 1 つです。
- `longJS` は、2⁵² − 2 までの ID を通常の TypeScript の `number` で正確に保ちます。ワイヤー上では、ほかの `[MinMax]` フィールドと同じように幅を狭くします。

**制限。**

- TypeScript ホストは発信だけを行います。接続を受け入れることはできません。
- RPC 短縮形は、同時に行う呼び出しの数を制限しません。制限するには、`MaxActiveInstances` を持つ完全な Actor を書きます。
- ハンドラーは接続のループで実行されるため、遅いハンドラーはその方向を止めます。時間のかかる処理は別のスレッドに渡します。

→ MANUAL：[4 種類の Actor](MANUAL.ja-JP.md#four-kinds-of-actor) · [関数グループ Actor](MANUAL.ja-JP.md#function-group-actor) ·
[RPC メソッド](MANUAL.ja-JP.md#rpc-methods) · [\[Deadline\] と \[Idle\]](MANUAL.ja-JP.md#per-instance-timers-deadline-and-idle) ·
[longJS](MANUAL.ja-JP.md#longjs-and-ulongjs) · [暗号の鍵](MANUAL.ja-JP.md#keys-of-a-cipher) ·
[2 つのループ](MANUAL.ja-JP.md#the-two-loops-threads-and-actor-handlers)

</details>

<a id="r8-long-running-jobs-with-progress-cancel-and-deadlines"></a>
### R8. 進捗、キャンセル、期限を備えた長時間のジョブ

*用途：アプリでのエクスポート、レンダリング、レポート · バックエンドでの一括インポート · 現場コントローラーでのテストルーチン。*

**課題。** ジョブには数分かかります。ユーザーは進捗を見て、ジョブをキャンセルし、複数のジョブを同時に実行したいと考えます。サーバーは、クライアントごとのジョブ数を制限し、進まなくなったジョブを停止する必要があります。遅れて届いたメッセージが、終了したジョブを再び開始することは決してあってはなりません。

**手作業での構築。**

- ジョブ ID を返す開始用のエンドポイント
- 進捗用のポーリングエンドポイントまたはプッシュ用チャネル
- ステータス列を持つジョブテーブルと、キャンセル用のエンドポイント
- ジョブごとのタイマーとクライアントごとのカウンター
- 競合状態ごとの特別なコード

**AdHoc。** ジョブはステートフル Actor です：両方のホストが実行する小さな状態マシンです。

```csharp
interface Export : Actor
{
    int Actor.MaxActiveInstances => 8;                    // クライアントごとに同時に 8 ジョブ

    [L____________<Reply, ExportRequest>]
    struct Call { }

    [____________R<Running, ExportAccepted>]
    [____________R<End, ExportRejected>]
    struct Reply { }

    [Deadline(600)]                                       // ジョブごとに固有の 10 分
    [____________r<ExportProgress>]                       // サーバーが報告し、状態は変わらない
    [l____________<ExportCancel>]                         // クライアントが停止を要求する
    [____________R<End, (ExportResult, ExportCancelled)>]
    struct Running { }
}
```

<details>
<summary>動作、機能する理由、制限</summary>

![左は、両方のホストが実行する Export 状態マシンです。Call、Reply、Running、End の 4 つのボックスがあります。各矢印の色は送信側を示します。ExportRequest はクライアントから来ます。ExportAccepted または ExportRejected はサーバーから来ます。サーバーからの ExportProgress とクライアントからの ExportCancel は、Running にとどまるループです。ExportResult または ExportCancelled は、サーバーから End に進みます。Running の砂時計は Deadline 600 秒を示します。キャプションには、Running はサーバーが主導し、クライアントは要求しかできないとあります。右は 1 つの接続で、ジョブごとに 1 つ、計 3 つのインスタンスのペアがあります。その上に「8 件中 3 件」のカウンター（MaxActiveInstances）があります。各ペアは固有のアドレスと状態を持ちます。2 つのペアは Running にあり、それぞれ満ち具合の異なる固有の砂時計を持ちます。1 つのペアはまだ Reply にあります。9 番目の Acquire は灰色のボックスで終わります：null、拒否、送信なし。ピアが 9 番目のインスタンスを開くと、その接続は中断されます。下部には、epoch が解消する競合があります。epoch 2 を持つクライアントの ExportCancel が、サーバーの ExportResult と行き違います。サーバーのインスタンスはすでに解放されているため、キャンセルは 0 以外の epoch を持つ未知のインスタンス宛てに届き、サーバーはそれを破棄します。クライアントは結果を受信し、ジョブは完了します。](docs/img/readme-recipe-long-jobs.ja-JP.svg)


**実行時。**

- `Export.Acquire(conn)`（TypeScript では `acquire`）がジョブを開きます。各ジョブは固有のアドレスを持つインスタンスのペアなので、1 つのソケット上で 8 つのジョブを同時に実行できます。
- 9 番目の `Acquire` は `null`（TypeScript では `undefined`）を返し、何も送信しません。ピアが 9 番目のジョブを開くと、ホストはそのピアを敵対的とみなし、接続を中断します。自分の受け入れ規則（たとえば、アカウントごとのクォータ）は、挿入ポイント `Check limit` に入れます。
- `Running` を主導するのはサーバーだけなので、クライアントは要求しかできません：`ExportCancel` は据え置き pack です。サーバーは `ExportCancelled` または `ExportResult` で決定します。生成されたコードは、現在の状態が許可しない pack の送信を拒否します。
- 遷移のたびにインスタンスの 4 ビットの epoch が 1 増え、各 pack はこの epoch を運びます。結果と行き違ったキャンセルは、もう存在しないサーバーインスタンス宛てに届きます。キャンセルの epoch は 0 ではないので、サーバーはそれを破棄し、クライアントは通常どおり結果を受信します。
- `[Deadline(600)]` のコストは、インスタンスごとにフィールド 1 つで、タイマーオブジェクトはありません。時間が切れると、`OnDeadline` はそのジョブだけを解放し、接続とほかのジョブは続行します。
- `END OnActivate` で、対話より長く存続するオブジェクトに結果を渡します。その後、インスタンスは次のジョブのためにプールに戻ります。

**機能する理由。** ジョブのライフサイクルは、宣言された 1 つの状態マシンです。両方のホストがこれを実行し、強制します。各状態の主導側は 1 つだけで、epoch が古い pack を破棄するため、よくある競合状態は起こりません。ジョブのコストは、プールのインスタンス 1 つと期限フィールド 1 つです。ジョブテーブルも、ポーリングも、スイープも不要です。

**制限。** サーバーが主導する状態では、キャンセルはサーバーが応答する要求にすぎず、記述がこのことを示しています。`[Deadline]` と `[Idle]` は 1 つのインスタンスを終了しますが、`[ReceiveTimeout]` と `[TransmitTimeout]` は接続全体を終了します。

→ MANUAL：[RPC の短縮形では足りない場合](MANUAL.ja-JP.md#when-the-rpc-shorthand-is-not-enough) ·
[状態を主導する側](MANUAL.ja-JP.md#the-side-that-leads-a-state) ·
[インスタンスを開くこととその制限](MANUAL.ja-JP.md#opening-an-actor-instance-and-its-limit) ·
[インスタンスの終わり方](MANUAL.ja-JP.md#how-an-actor-instance-ends) ·
[\[Deadline\] と \[Idle\]](MANUAL.ja-JP.md#per-instance-timers-deadline-and-idle) ·
[自分のコードは Actor の中に置く](MANUAL.ja-JP.md#your-code-lives-in-the-actor)

</details>

<a id="r9-fan-out-subscriptions-with-leases"></a>
### R9. リース付きのファンアウト購読

*用途：トレーダーへの市場データ · あるモデルの各車両への新しい構成またはアラート · チャットルーム · リアルタイムのリストの監視者。*

**課題。** 1 つのイベントが、どの接続や中継を通っても、フィードの各購読者に届く必要があります。購読者は加わったり離れたりし、一部は購読解除なしに消えます。

**手作業での構築。**

- ロックで保護した、接続 ID ごとの購読者のマップ
- リースのタイムスタンプとスイーパースレッド
- 接続を閉じる各パスでのクリーンアップコード
- ゲートウェイ経由で来る購読者のための別のパス

**AdHoc。** 購読は `[Grouped]` 属性を持つステートフル Actor で、`[Idle]` がそのリースです：

```csharp
interface Telemetry : Connects<Vehicle, Backend>
{
    [Idle(300)]                                   // 更新をやめた車両は解放される
    [Grouped]                                     // Backend はすべての接続のインスタンスをグループにまとめる
    interface Subscription : Actor
    {
        int Actor.MaxActiveInstances => 4;

        [L____________<Live, Vehicle.Subscribe>] // 「モデル X、地域 Y」
        struct Start { }

        [____________r<(Backend.ConfigUpdate, Backend.RegionAlert)>]
        [l____________<Vehicle.Subscribe>]        // 更新がリースを延ばす
        [L____________<End, Vehicle.Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>動作、機能する理由、制限</summary>

![バックエンドのメモリには Connection.Groups があります。これは 3 つのグループのリストです：モデル X 地域 Y、モデル X 地域 Z、3 階。各グループは購読インスタンスのチェーンで、インスタンス自身の prev と next フィールドでつながっています。各チェーンの先頭にはロックがあります：グループ自体がそのロックです。ConfigUpdate が最初のグループに入り、そのチェーンをたどります。各メンバーから、そのメンバーの車両の送信キューに pack が 1 つ入るため、遅い車両がほかの車両を遅らせることはありません。右には 6 台の車両があり、それぞれがバックエンドへの固有の回線を持ちます。3 つのメンバーが自分から離れます。V4 は、Unsubscribe がインスタンスを終了した後、最初のグループから出ます。V3 は更新をやめたため、Idle 300 が切れると 2 番目のグループから消えます。V6 は、稲妻が接続を切ると 3 番目のグループから外れます。フッターには「購読者マップなし、スイーパーなし、参加と離脱は割り当てなしの O(1)、Idle は車両が送信するものだけを数える」とあります。](docs/img/readme-recipe-fanout.ja-JP.svg)


バックエンド（Java）での自分のコードです。購読はグループに参加し、プッシュはグループをたどります：

```java
// 購読が届く：インスタンスは、そのモデルと地域のグループに参加する（groupFor は自分のコード）
Subscription.State.Start.OnReceived.Vehicle_Subscribe.handlers.add(
        (pack, conn, actor, transmitter) -> actor.join(conn, groupFor(pack)));

// 1 つのグループへのプッシュ：グループ自身のロックの下でたどる。各送信はキューに入れるだけ
g.acquire();
try { for (Subscription s = g.head; s != null; s = s.next) Subscription.State.Live.ONE.transmitter.send(update, s.connection, s); }
finally { g.release(); }
```

**実行時。**

- グループへの参加と離脱のコストは O(1) で、何も割り当てません。グループは、上の例のように `acquire` と `release` を使い、グループ自身のロックの下でたどります。TypeScript はスレッドが 1 つだけなので、ロックなしでグループをたどります。
- 送信は pack をその接続のキューに入れるだけなので、たどる処理がロックを保持するのは、pack をキューに入れる間だけです。キューがいっぱいだと pack を `false` で拒否するため、遅い車両がほかの車両を遅らせることは決してありません。
- インスタンスは、自身の `Release` で自分からグループを離れます。これは、`Unsubscribe` の後、`[Idle]` または `[Deadline]` が切れたとき、またはその接続やトンネルが閉じたときに起こります。その結果、グループが、いなくなった購読者を保持することは決してありません。
- `[Idle]` は、車両から来る pack だけを数えます。消えた購読者にプッシュする更新は、その購読者を存続させません。
- 同じように、`Connection.Groups` はほかの種類のグループのリストも保持します：銘柄、モデル、地域、ルーム。
- 中継ホストの背後にいる購読者も同じように動作します。仮想接続で Actor を宣言すると、サーバーはそのすべての中継から来るインスタンスを自身のグループに入れます。トンネルが閉じると、そのメンバーはグループを離れます。
- 1 つの接続の中では、マルチキャスト Actor（`MaxActiveInstances => +4`）がワイヤー上にグループアドレスを追加します。`cast(pack, connection)` は pack を 1 回送信し、ピアがそれを各メンバーに渡します。

**機能する理由。** 対話が終わるどの経路でもメンバーシップが終わるため、購読者テーブルも、スイーパーも、リースの記録も不要です。購読者のために保持するデータはインスタンスの中にあり、各ハンドラーはそのインスタンスを受け取ります。市場データでは、`[MinMax]`、varint、最近の時刻用の `TimeSpanDef` でティックが小さくなります（[R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes)）。注文は、同じ接続上の配信保証区間を通ります（[R4](#r4-a-client-that-never-loses-an-order-or-an-event)）。

**制限。** グループは、1 つのホストプロセスのメモリ内のリストです。バックエンドに複数のプロセスがある場合は、プロセス間のルーティングを自分のコードで行う必要があります。`UNLIMITED` のスウォームは、ピアが開けるインスタンスの数を制限しません。信頼できるホストの間でだけ使います。

→ MANUAL：[多数の接続の Actor：\[Grouped\]](MANUAL.ja-JP.md#actors-of-many-connections-grouped) ·
[\[Deadline\] と \[Idle\]](MANUAL.ja-JP.md#per-instance-timers-deadline-and-idle) · [グループアドレス](MANUAL.ja-JP.md#the-group-address) ·
[インスタンスの終わり方](MANUAL.ja-JP.md#how-an-actor-instance-ends) · [並行実行モード](MANUAL.ja-JP.md#concurrency-modes)

</details>

<a id="r10-files-media-and-ota-updates-of-any-size-resumable"></a>
### R10. 任意のサイズのファイル、メディア、OTA 更新（再開可能）

*用途：車両と現場コントローラーのファームウェア · チャットや現場サービスのアプリでの動画の添付 · サービス間のアーカイブ。*

**課題。** 数百 MB のデータが、切断が起こる回線を通って、それをメモリに保持できないホストに届く必要があります。切断の後、転送はゼロからやり直してはならず、いつまでも待ってもなりません。受信器は、データを使う前にチェックする必要があります。

**手作業での構築。**

- マルチパートまたは範囲指定ダウンロードのエンドポイント
- チャンクとオフセットを使う再開プロトコル
- 各ホップでの一時ファイル
- 転送ごとのチェックサム処理とタイムアウト
- データが届いた後のサイズチェック

**AdHoc。** 転送の形でツールを選びます：

| 転送 | 宣言するもの | 得られるもの |
|:--|:--|:--|
| ファイル、または長さがわかっているアーカイブ | `[S(N)] File` フィールド | 1 つの varint の長さ、次にバイト。バイトは自分のデータソースからソケットへ、ソケットから自分のデータシンクへ進みます。<br>合計が `N` を超える場合、受信器はペイロードのバイトを読む前にそれを拒否します |
| リアルタイムのフィード、または開始時に長さがわからないデータ | `[S(N)] Stream` フィールド | チャンク `[len][data] … [0x0000]`。各長さは 2 バイトです。<br>データソースは途中で止まることも、決して止まらないこともあります。<br>両側が `[S(N)]` を強制します |
| 切断が起こる回線を通る数百 MB | ステートフル Actor 内のチャンク pack + `Resumable<Sender, Chunk>` | ソケットが失われると、セッションは保留されます。<br>再接続の後、ジャーナルは、受信器が完全には受け取らなかったデータを正確に送り直します |
| 再起動、またはセッションより長い通信断 | pack 内のオフセット。受信器はこれを永続ストレージに保持します | 新しいセッションがそのオフセットから続行します |

AdHoc は、自身のプロジェクトをこの方法で転送します：記述の各アップロードと生成されたコードの各ダウンロードは、`(path, [S(0x5_000_000)] Stream)` エントリの 1 つのリストです。AdHoc はこれらを転送中に圧縮し、アーカイブのサイズのバッファーはどこにもありません。

セルラー回線を通る OTA 更新は、最後の 2 行を組み合わせて使います：

```csharp
/**
<see cref = 'InJAVA'/>-                                  // 車両では FirmwareChunk は抽象…
<see cref = 'FirmwareChunk'/>
<see cref = 'InJAVA'/>                                   // …ほかのすべての pack は具象
*/
struct Vehicle : Host { }

class FirmwareChunk { uint offset; [D(65_536)] Binary[,] data; }   // チャンクごとに最大 64 KiB

[Resumable(60 * 60 * 24)]                                // 保留中のセッションは 1 日待つ
interface Telemetry : Connects<Vehicle, Fleet>
{
    /* ... 自分のログインの状態 ... */

    interface Update : Actor
    {
        int Actor.MaxActiveInstances => 1;               // 車両ごとに一度に 1 つの更新

        [____________R<Offered, FirmwareOffer>]          // サイズ、[D(32)] Binary[] の sha256、[D(64)] Binary[] の署名
        struct Start { }

        [L____________<Downloading, Accept>]             // Accept { uint from_offset; }
        [L____________<End, Decline>]
        struct Offered { }

        [Deadline(6 * 3600)]                             // 最大 6 時間
        [____________r<FirmwareChunk>]
        [l____________<Progress>]
        [L____________<End, (Installed, Rejected)>]
        struct Downloading { }
    }

    interface FromFleet : Resumable<Fleet, FirmwareChunk> { int resumable_megabytes => 128; }
}
```

<details>
<summary>動作、機能する理由、制限</summary>

![上段：バックエンドは 100 MB のイメージをディスクからブロック単位で読み、1 つの小さなソケットバッファーに入れます。FirmwareChunk pack の列がワイヤー上を進みます。各 pack はオフセットと最大 64 KiB のデータを持ちます。車両では、各チャンクのデータは受信バッファーのウィンドウとして届きます。データは 64 KiB の配列なしで、フラッシュに直接書き込まれます。各ホストのメモリゲージは平らです：どのサイズのデータにも、方向ごとに 1 つのバッファーです。中段：Update 状態マシンで、状態は Start、Offered、Downloading、End です。FirmwareOffer（32 バイトの sha256 と 64 バイトの署名）はバックエンドから来ます。from_offset 付きの Accept、または Decline は車両から来ます。FirmwareChunk と Progress は Downloading 上のループです。Installed または Rejected は End に進みます。Downloading には、6 時間の Deadline を示す砂時計と、「MaxActiveInstances 1、一度に 1 つの更新」のバッジがあります。下段：チャンクごとに 1 つのセルを持つ進捗バーです。稲妻のところでソケットが失われ、バックエンドはセッションを保留します。再接続、ログイン、取り戻しの後、車両は自身の位置を伝えます。この位置の後の 2 つのセルには輪郭があります：ジャーナルがこれらを、それぞれ 1 回ずつ、順番に送り直します。喪失で途切れたチャンクは、止まったバイトから続行します。電源記号のところで車両は再起動し、そのセッションは失われます。オレンジのマーカー（from_offset 付きの Accept）は、車両が保持したオフセットから続行する新しいセッションを示します。](docs/img/readme-recipe-big-transfers.ja-JP.svg)


**実行時。**

- メモリ使用量は増えません。`File` または `Stream` のコンジットは、自分のデータソースまたはデータシンクと、その方向の 1 つのソケットバッファーとの間で、バイトをブロック単位で移動します。OTA では、`FirmwareChunk` は車両上で抽象なので、各チャンクのデータは受信バッファーのウィンドウとして届きます。自分のコードは、これらのウィンドウを 64 KiB の配列なしでフラッシュに直接書き込みます。
- 短い切断：バックエンドは、`Update` が `Downloading` にある状態でセッションを保留します。車両が戻り、自分のログイン処理がセッションを取り戻します。次に車両は、データが完全である位置を伝えます。バックエンドはその位置からジャーナルを送り直します：各チャンクを 1 回ずつ、順番に。喪失によって途中で途切れたチャンクは、ソケットが止まったバイトから続行します。
- 再起動と長い通信断：ジャーナルは、保留中のセッションと同じ期間だけ存続します（ここでは 1 日）。再起動の後、車両には自身の側のジャーナルがもうありません。この場合に備えて、車両はオフセットを永続ストレージに保持し、新しいセッションで `Accept { from_offset }` と応答します。バックエンドは、イメージファイル内のその位置に移動します。`FromFleet` がなければ、このオフセットだけで、ジャーナルのない方式になります。
- `sha256` と `signature` は、長さプレフィックスのない固定サイズの `Binary` 配列です。自分のコードは、`Installed` と応答する前にこれらをチェックします。`[Deadline]` は進まなくなったダウンロードを終了します。`MaxActiveInstances => 1` は 2 つ目の更新を拒否します。

**機能する理由。** 再開は宣言するもので、構築するものではありません。切断に対しては、チャンク pack と配信保証区間が必要です。再起動に対しては、オフセットのフィールドが 1 つ必要です。更新の流れは、両側が実行する 1 つの状態マシンです：提示、受け入れまたは辞退、進捗付きのダウンロード、インストールまたは拒否。

1 GB のイメージも、64 バイトのステータス pack と同じソケットバッファーを使います。唯一の追加コストは記述で設定します：バックエンドで、車両の接続ごとに、確認応答されていないジャーナルが最大 128 MB です。このジャーナルは、最初はメモリに、その後はディスク上の 4 MB のファイルに置かれます。オフセットだけの方式には、このコストはありません。

**制限。** `Stream` または `File` は、喪失の時点で転送中のことがあります。止まったバイトから続行するのは、その pack が配信保証付きで、ジャーナルがまだ利用できる場合だけです。再起動はジャーナルを失うため、切断が起こる回線ではチャンク pack を使います：ジャーナルが失われても、そのオフセットは残ります。コンジットのデータソースは送信ループで実行され、`Read` にすばやく応答する必要があります。発信した側は、`resume` が発生したときに自身の状態を復元します。

→ MANUAL：[生のコンジット](MANUAL.ja-JP.md#raw-conduits---stream-and-file) · [サイズ上限 \[S(N)\]](MANUAL.ja-JP.md#the-size-cap-of-a-conduit---sn) ·
[任意のサイズのアーカイブを届ける](MANUAL.ja-JP.md#worked-example---delivering-an-archive-of-any-size) ·
[Binary、File、Stream の選択](MANUAL.ja-JP.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes) ·
[配信保証](MANUAL.ja-JP.md#guaranteed-delivery) · [喪失の瞬間に転送中だった pack](MANUAL.ja-JP.md#packs-in-flight-at-the-moment-of-loss) ·
[抽象 pack](MANUAL.ja-JP.md#abstract---your-code-holds-the-data) ·
[受信側の復元](MANUAL.ja-JP.md#restoring-the-state-of-a-receiving-side)

</details>

<a id="r11-a-log-broker-that-compresses-once-and-fans-out"></a>
### R11. 圧縮を 1 回で済ませてファンアウトするログブローカー

*用途：イベントログと監査ログ · テレメトリの履歴 · デバイスの走行ログ。*

**課題。** プロデューサーがイベントを送信し、ブローカーがそれをディスクに書き込んで、多数のコンシューマーに渡します。次の 2 つの問題のどちらかが起こります：

- ブローカーは各バッチを解凍し、コンシューマーごとに再び圧縮します。
- 圧縮はプロトコルの外で行われ、型付きのメッセージが失われます。

ブローカーは、各イベントの schema にも依存します。

**手作業での構築。**

- 圧縮フラグを持つバッチのエンベロープ
- レコードを追記するためにデコードし、コンシューマーごとに再びエンコードするブローカー
- ブローカーが読む schema レジストリ

**AdHoc。** 変換チェーンの中に trim を置きます：切断点の左に `Zstd`、右に `ChaCha20` です。これは MANUAL の実例です：

```csharp
interface FromProducer : IfSendingFrom<Producer, ProducerToBroker> { }
interface FromBroker   : IfSendingFrom<Broker,   BrokerToConsumer> { }

// 圧縮したまま保存：ブローカーは回線の暗号を復号し、Zstd blob を保持し、Event を決して見ない
[Zstd, Stream<FromProducer, FromBroker>, ChaCha20]
public class Event
{
    long                   at;
    string                 topic;
    [D(65_000)] Binary[,]  body;
}

interface ProducerToBroker : Connects<Producer, Broker>
{
    [l____________<Event>]
    struct Start { }
}

interface BrokerToConsumer : Connects<Broker, Consumer>
{
    [l____________<Event>]
    struct Start { }
}
```

<details>
<summary>動作、機能する理由、制限</summary>

![プロデューサーは型付きの Event を持ちます。Event を Zstd で 1 回圧縮し、自身の回線用に ChaCha20 で暗号化します。ブローカーは、その回線の鍵で逆の暗号処理だけを実行します。圧縮された blob を、z の文字が付いたレンガでできた追記専用のログに追加します。ログのラベルには「Zstd blob のみ、Event は決してない」とあります。ブローカーには schema も、圧縮器も、Event のコードもありません。出ていくときに、ブローカーは同じバイトを各コンシューマーの回線の鍵で暗号化します。4 つのコンシューマーがバイトを復号して解凍し、型付きの Event を得ます。下の表は次のとおりです：プロデューサーで 1 回圧縮、ブローカーで 0 回再圧縮、コンシューマーで N 回解凍。定規はチェーンを示します：葉、Zstd、切断点のマーカー、ChaCha20、ワイヤー。ブローカーは切断点の右側の部分だけを実行します。切断点の左側の部分は保存形式で、Zstd blob です。](docs/img/readme-recipe-log-broker.ja-JP.svg)


**実行時。**

- Producer → Broker：プロデューサーは `Event` を 1 回シリアル化して圧縮し、次にこの接続用に暗号化します。ブローカーは `ChaCha20⁻¹` だけを実行し、圧縮されたバイトを自身のログに追加します：`store(bytes)`。
- Broker → Consumer：ブローカーは同じバイトを `replay(bytes)` で返し、そのコンシューマーの接続の鍵で暗号化します。コンシューマーはバイトを復号して解凍し、型付きの `Event` を得ます。
- ブローカーでは、`Event` はバイトが入ってバイトが出るだけのものです。ブローカーは `Event` を決して構築せず、再びエンコードすることもありません。このため、ジェネレーターはブローカーに `Event` 型のコードを与えません。
- ほかのすべての区間は完全なチェーンを実行し、両端に型付きの `Event` があります。

**機能する理由。** N 個のコンシューマーのコストは、N 回ではなく 1 回の圧縮です。ディスクは小さいままで、ブローカーには圧縮器も schema もありません。イベントに新しいフィールドが加わっても、ブローカーを変更したり、再びビルドしたりする必要はありません。各回線は暗号化用に固有のセッション鍵を持ち、ログはコンパクトなままです。保持と再生には、ディスク上のバイトをそのまま使います。稼働中のコンシューマーは、`[Idle]` リースを持つ `[Grouped]` Actor として保持できます（[R9](#r9-fan-out-subscriptions-with-leases)）。

**制限。**

- 両方の回線に、暗号化されたトランスポートが必要です：pack レベルの `ChaCha20` は、各接続のセッション鍵を使います。ブローカーはそれらの鍵を保持し、圧縮された平文を見ます。
- ブローカーに平文を見せてはならない場合は、プロデューサーとコンシューマーだけが共有する鍵を持つ、自分の暗号ステージを使います。次に、ワイヤー側の端に切断点を置きます：これが [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read) の鍵のないストアです。
- 切断点の左側のチェーン（`Zstd` とそのレベル）は、ログの永続的な形式です。このチェーンには、フローで 1 回だけ名前を付けます。変更するには、古いフローの隣に新しいフローを宣言します。古いフローは編集しないでください。

→ MANUAL：[schema を見ないログブローカー](MANUAL.ja-JP.md#worked-example---a-schema-blind-log-broker) ·
[深さが、ストアが実行すべきものを決める](MANUAL.ja-JP.md#the-depth-decides-what-the-store-must-run) ·
[3 つの trim](MANUAL.ja-JP.md#the-three-trims-and-who-holds-what) · [暗号の鍵](MANUAL.ja-JP.md#keys-of-a-cipher) ·
[trim の落とし穴](MANUAL.ja-JP.md#trim-pitfalls)

</details>

<a id="r12-least-knowledge-hosts-every-role-sees-only-its-own-messages"></a>
### R12. 最小知識のホスト：各ロールは自身のメッセージだけを見る

*用途：試用と有料のクライアント層 · スタッフ用コンソール · パートナーと分析のサービス · 権限の異なるデバイスクラス。*

**課題。** 各サービスと各クライアントは、同じメッセージライブラリをリンクします。その結果、ゲストのクライアントがスタッフ用メッセージを作るコードを持ち、分析サービスが認証情報の型を持ちます。ハンドラーは「誰が、何を、いつ送信できるか」を手作業でチェックします。

**手作業での構築。**

- すべてのホストで共有するメッセージライブラリ
- ロールごとにメッセージの型を調べる認可ミドルウェア
- ハンドラー内の順序チェック（「ログインの前は不可」）
- クライアント層ごとの DTO のサブセット
- 開きすぎるピアや送りすぎるピアに対する特別な制限

**AdHoc。** 接続は、各状態で各側が送信できる pack を列挙し、タグとフィルターテンプレートがロールごとに pack を選びます：

```csharp
public class Catalog
{
    public class Item  { int sku; string title; }
    public class Price { int sku; long cents; }

    /// 🔒 スタッフ専用
    public class Margin { int sku; int percent; }
}

[SkipDoc(@"🔒")]
interface NoStaff<SCOPE> { }                    // 1 回書いて、どこにでも適用するポリシー

interface GuestLink : Connects<Shop, Guest>
{
    [l____________<NoStaff<@Catalog>>]          // Item と Price：Margin は Guest のコードにない
    [____________r<Guest.Browse>]
    struct Start { }
}

interface StaffLink : Connects<Staff, Shop>
{
    [L____________<Authorizing, Staff.Login>]   // ログインの前：Login だけで、ほかは不可
    struct Start { }

    [____________R<Working, Welcome>]
    [____________R<Close, Denied>]
    struct Authorizing { }

    [l____________<Staff.SetPrice>]
    [____________r<@Catalog>]                   // スタッフはカタログ全体を見る（Margin を含む）
    struct Working { }
}
```

<details>
<summary>動作、機能する理由、制限</summary>

![マトリックスです。行はホストです：TypeScript の Guest、C# の Staff、Java の Shop。列は pack です：Item、Price、南京錠タグ付きの Margin、Browse、Login、Welcome と Denied、SetPrice。塗りつぶされたセルは、その pack がそのホストで生成されることを意味します。空のセルは、その pack がそのホストのコードにないことを意味します。Guest には Item、Price、Browse だけがあります。Staff には Browse 以外のすべての pack があります。Shop にはすべてがあります。「SkipDoc 南京錠」のラベルが付いた漏斗が、Margin をゲスト用の回線から締め出し、Guest の Margin のセルに取り消し線を引きます。左はスタッフ用の回線の状態です。Start は Staff からの Login だけを受け入れます。Authorizing では、Shop が Welcome または Denied で応答します。Denied は Close に、Welcome は Working に進みます。Working では、Staff が SetPrice を送信し、Shop がカタログを送信します。Start 内の取り消し線付きの SetPrice は、出ていく前に拒否され、DISCARDED_BYSTATE として報告されます。右には 4 つのガードレールがあります。状態が許可しない pack は拒否され、報告されます。未知の pack ID は、回線が失われた場合と同じように接続を閉じます。MaxActiveInstances を 1 つ超えるインスタンスは、接続を中断します。S(N) の上限を超えるコンジットは例外を発生させます。](docs/img/readme-recipe-least-knowledge.ja-JP.svg)


| ホスト | 生成されたコードに含まれるもの | コードにないもの |
|:--|:--|:--|
| `Guest`（TypeScript） | `Item`、`Price`、`Browse` | `Margin`、`Login`、`SetPrice`、`Welcome`、`Denied` |
| `Staff`（C#） | `Login`、`Welcome`、`Denied`、`SetPrice`、`Item`、`Price`、`Margin` | `Browse` |
| `Shop`（Java） | 8 つの pack すべて | - |

**実行時。**

- ホストのコードには、そのホストが使う部分だけが含まれます。それは、ホストの接続、ホストが送信または受信する pack、それらの pack を構成する型です。ロールが送信も解析もしてはならない pack は、そのロールのホストのコードにありません。
- pack が出ていく前に、現在の状態がその ID をチェックします。ログイン前の `SetPrice` は拒否され、報告されます（`DISCARDED_BYSTATE`）。予期しない ID が届くと、受信器のエラーハンドラーに渡されます。
- 受信器が pack ID をまったくディスパッチできない場合、受信器は回線が失われた場合と同じように接続を閉じ、再開可能なセッションは保留されます。シリアル回線では、受信器はそのフレームだけを破棄します。ピアが `MaxActiveInstances` より 1 つ多い Actor インスタンスを開くと、その接続は中断されます。`[S(N)]` を超えるコンジットは、例外で失敗します。
- trim の背後でペイロードを保持するだけのホストは、ペイロードの型のコードを受け取りません（[R1](#r1-object-storage-that-keeps-bytes-it-cannot-read)）。

**機能する理由。** 生成されたコードの構造が、各ホストに最小権限を与えます。ホストが送信も解析もしてはならない pack は、そのホストの生成されたコードにありません。プロトコルの順序を強制するのは両側の生成された状態マシンで、自分のハンドラーのコードではありません。タグを使うと、大きな記述を管理しやすくなります：🔒 タグ付きで `Catalog` に追加した新しい pack は、自動的にゲスト用の回線から外れます。

**制限。**

- これは認証ではありません。ピアが誰かを知るには、引き続き自分のログイン処理と、トランスポートでのサーバー鍵の固定が必要です。
- 2 つの層が共有する pack は、両方の層のコードにあります。層ごとに異なる pack が必要な場合は、pack を分割します。
- フィルターのパターンは、大文字と小文字を区別し、アンカーのない正規表現です。絵文字のタグは、コードポイント単位で一致する必要があります。
- 1 つのホスト上で権限の異なる人々は、ホストではなくロールです：[R23](#r23-roles-and-rights-who-may-use-what-on-one-host) を参照してください。

→ MANUAL：[接続を宣言する](MANUAL.ja-JP.md#declaring-a-connection) · [Pack Set](MANUAL.ja-JP.md#pack-sets) ·
[名前とドキュメントによるフィルター](MANUAL.ja-JP.md#filtering-a-set-by-name-and-by-documentation) ·
[フィルターテンプレート](MANUAL.ja-JP.md#filter-templates-f) ·
[ジェネレーターが Actor と状態に対して生成するもの](MANUAL.ja-JP.md#what-the-generator-produces-for-actors-and-states) ·
[ホストが更新対象になる条件](MANUAL.ja-JP.md#what-makes-a-host-one-to-update) · [喪失と意図](MANUAL.ja-JP.md#loss-versus-intent)

</details>

<a id="r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes"></a>
### R13. 1 バイトごとに電波占有時間がかかる：数バイトで送るテレメトリ

*用途：セルラー回線や衛星回線を使うトラッカーと車両 · 低消費電力の無線 · 従量制のデータ通信を使うモバイルアプリ · 止まることのないあらゆるサンプルのストリーム。*

**課題。** 数千台のデバイスが毎秒サンプルを 1 つ送信し、各バイトに電波占有時間、バッテリー、費用がかかります。テキスト形式はフィールド名を繰り返し、数値を数字の文字列として書きます。手作業で詰めたレイアウトは、ファームウェアとバックエンドの間で一致しなくなり、生の値のオフセットやスケールを誰も覚えていません。

**手作業での構築。**

- メッセージごと、言語ごとのビットパッキング
- wiki に書かれた「値 × 10 を short に入れる」などの取り決め
- タイムスタンプ用の特別な工夫

**AdHoc。** 各値についてわかっていることを宣言します：その範囲、値が集まる位置、どのくらい最近の値か。ジェネレーターは、それに基づいてワイヤー形式を選びます。自分のコードは引き続き物理的な値（exTernal 層）を使い、コード値は生成されたコードの中とワイヤー上にとどまります。

```csharp
class SecondsADay : TimeSpanDef                       // 最近の時刻：3 バイト、6 ms 刻み
{
    public TimeSpan interval  => TimeSpan.FromDays(1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
enum Gear { P, R, N, D }                              // 4 つの値：2 ビットのコード値
class UnitAttribute : Attribute { public UnitAttribute(string symbol) { } }   // 自分のメタデータ

class Sample
{
    SecondsADay                          taken;       // DateTime の 6 バイトではなく 3 バイト
    [Unit("degC"), MinMax(-40, 125)] short coolant;   // 166 個の値：1 バイト、値 + 40 として送信
    [MinMax(0, 100)]                 byte  fuel_pct;  // 101 個の値：7 ビットのフィールド
    Gear                                   gear;      // 2 ビット
    bool                                   ignition;  // 1 ビット
    [X(1_000)]                       int   accel;     // 0 を中心に ZigZag：±127 以内なら長さビット + 1 バイト
    [V(30_000, 0)]                   int   lease;     // 通常は 30 000 付近：30 000 - 値 として送信
    ushort?                                dtc;       // 値なし：null ビット 1 つだけ
}
```

<details>
<summary>動作、機能する理由、制限</summary>

![わかっていることを宣言すると、ジェネレーターがビットを選びます。テレメトリの Sample の 8 つのフィールドが 3 列に並んでいます：宣言、それが値について述べること、ワイヤー上のコスト。直近約 28 時間の TimeSpanDef のウィンドウは 3 バイトです。MinMax(-40, 125) の温度は 1 バイトで、値 + 40 として送られます。MinMax(0, 100) のパーセント値は 7 ビットです。4 つの値を持つ列挙型は 2 ビットです。bool は 1 ビットです。これらのビットフィールドはまとめて詰められ、バイト単位に切り上げられます。X(1_000) の varint の値は、通常は小さな正または負の数です。±127 以内なら、長さビットと 1 バイトです。V(30_000, 0) の varint の値は、通常は上限の近くです。30 000 付近なら長さビットと 1 バイトで、30 000 から遠いと 2 バイトです。長さビットは、ビットフィールドのバイトに入ります。値のない null 許容の ushort は null ビット 1 つです。下の帯は 3 つの層を示します。それは、自分のコードが見る exTernal の値、生成されたオブジェクト内の inTernal のコード値、ワイヤー上の ioT のビットとバイトです。1 つの吹き出しは、カスタムの Unit 属性と範囲がすべての言語で定数になり、決してワイヤーに載らないことを示します。もう 1 つの吹き出しは、MANUAL の実例の Reading pack が、pack ID の後で 14 バイトであることを示します。](docs/img/readme-airtime-bits.ja-JP.svg)


**実行時。**

- **範囲。** `[MinMax]` は `value - min` を格納するため、幅を決めるのはスパンだけです。スパンが 128 未満なら、pack のほかのビットフィールドとバイトを共有するビットフィールドになります。スパンが 255 までなら 1 バイトを使います。それより大きいスパンは必要なバイト数だけを使うため、3、5、6、7 バイトもありえます。
- **分布。** `[A]`、`[V]`、`[X]` は、値が集まる位置を示します：下限、上限、中心の付近。ジェネレーターはその点を引くため、小さな数がワイヤーに載ります。AdHoc の varint は符号を運びません：小さな負の変化に 10 バイトかかることは決してありません。
- **時刻と小さな pack。** `DateTime` は 6 バイトです。`TimeSpanDef` は最近の時刻のウィンドウにだけ、`DateTimeDef` は宣言した範囲にだけコストを払います。フィールドが 64 ビットに収まる pack は Value Pack です：1 つの整数で、オブジェクトはありません（TypeScript では最大 53 ビット）。
- **名前もタグもない。** pack は、その ID と、位置で並ぶフィールドです。MANUAL の実例の `Reading` pack は、pack ID の後で 14 バイトです。センサー ID、範囲付きの温度、アラームビット、圧力の varint、省略可能なシーケンス番号、ラベル、2 つのサンプルを持ちます。
- **定数としての単位。** `[Unit("degC")]` はすべての言語でフィールドの定数になり、決してワイヤーに載りません。この定数と生成された `MIN` / `MAX` を使って、TypeScript のダッシュボードは、コピーした数値なしでゲージのサイズを設定します。

**機能する理由。** ジェネレーターは、すべてのホストと言語に対して 1 つのビットレイアウトを作るため、ファームウェアとダッシュボードは、オフセットとスケールについて常に一致します。ドメインの知識を 1 回書くと、それがエンコードになります。AdHocAgent はこれらの宣言をチェックし、次のものを拒否します：

- 値が 1 つしかない範囲
- 1 つのフィールドに付いた 2 つの範囲属性
- スパンが 1 バイトに収まる varint

**制限。** 宣言した範囲は厳格な制限です：範囲外の値は送信できません。フィールドの順序はワイヤー形式の一部です。`TimeSpanDef` は最近の時刻専用です。`double` の `[MinMax]` が `float` に収まる場合、そのフィールドは `float` になります。

→ MANUAL：[値がバイトになるしくみ](MANUAL.ja-JP.md#how-values-become-bytes) ·
[MinMax による幅の縮小](MANUAL.ja-JP.md#narrowing-a-primitive-field-with-minmax) ·
[varint 属性](MANUAL.ja-JP.md#the-varint-attributes-a-v-and-x) ·
[TimeSpanDef](MANUAL.ja-JP.md#timespandef-a-recent-moment) · [Value Pack](MANUAL.ja-JP.md#value-packs) ·
[ワイヤー上の pack のレイアウト](MANUAL.ja-JP.md#the-layout-of-a-pack-on-the-wire) ·
[範囲の定数](MANUAL.ja-JP.md#range-constants-in-the-generated-code) · [カスタム属性](MANUAL.ja-JP.md#custom-attributes)

</details>

<a id="r14-protocol-enforced-workflows-no-command-out-of-order"></a>
### R14. プロトコルが強制するワークフロー：順序外のコマンドを許さない

*用途：アーミングされたときだけ動くロボットアーム、AGV、クレーン · デバイス制御、決済バックオフィス、デプロイのためのオペレーターコンソール · 危険なコマンドが決まった順序に従う必要があるあらゆる場所。*

**課題。** 動作は、明示的なアーミング手順の後にだけ許可されます。ロボットは、ディスアーム状態のときに届いたジョグを拒否する必要があります。また、コンソールが何も送信しないときは停止する必要があります（デッドマンスイッチ）。回線上で 2 つ目の動作セッションが開かれることは決してあってはなりません。

**手作業での構築。**

- 各側の状態マシン（コードレビューで両側を同じに保つ）
- 各ハンドラー内のガード
- ハートビートタイマー
- ロックテーブル

**AdHoc。** 対話は記述の中の状態マシンです。状態に付けた属性がタイミングを決めます：

```csharp
interface Control : Connects<Console, Robot>
{
    interface Motion : Actor
    {
        int Actor.MaxActiveInstances => 1;                  // 回線ごとに動作セッションは 1 つ

        [L____________<Arming, Console.Arm>]                 // Safe を出られるのは Arm だけ
        struct Safe { }

        [Deadline(3)]                                        // ロボットは 3 秒以内に応答する
        [____________R<Armed, Robot.ArmedAck>]
        [____________R<End, Robot.Refused>]
        struct Arming { }

        [Idle(1)]                                            // デッドマンのリース：Robot が保持する
        [l____________<(Console.Jog, Console.Heartbeat)>]
        [____________r<Robot.Pose>]
        [L____________<End, Console.Disarm>]
        struct Armed { }
    }

    (L____________, Robot.Status) status(Console.StatusQuery q);   // ワークフローと並ぶ 1 回きりの読み取り
}
```

<details>
<summary>動作、機能する理由、制限</summary>

![Console と Robot の間の Control にある Motion の状態マシン。Console は Safe を主導し、Safe は Console.Arm で Arming に進みます。Robot は Arming を主導し、Arming は Deadline(3) で制限されます。Arming は Robot.ArmedAck で Armed に進むか、Robot.Refused で終了します。Console は Armed を主導します。Armed は Console からの Jog と Heartbeat、Robot からの Pose では同じ状態にとどまり、Console.Disarm で終了します。Robot は Armed の Idle(1) のリースを保持します。左下：Console の生成された送信器。状態が許可する pack ごとに送信メソッドが 1 つあります。Safe には Arm があり、Arming には何もなく、Armed には Jog、Heartbeat、Disarm があります。破線のカードは、Safe に Jog のメソッドがないことを示します。中央下：Safe で Jog を送信すると、出る前に DISCARDED_BYSTATE として拒否されます。ピアが開く 2 つ目の Motion は接続を中断させます。ローカルの 2 つ目の Acquire は null を返します。epoch は前の状態からの遅れた pack を破棄します。右下：Armed にある Robot のタイムライン。Jog と Heartbeat のティックが届き、その後 1 秒間の無音が続きます。次に OnDeadline が発生し、自分のコードが安全停止を行います。接続は開いたままです。受信した pack だけが数えられます。](docs/img/readme-guarded-workflow.ja-JP.svg)


**実行時。**

- **両方のホストが同じ状態マシンを実行します。** 各状態には生成された送信器があり、送信メソッドを持つのは、このホストがその状態で送信できる pack だけです。コンソールでは、`Safe` の送信器には `Arm` の送信メソッドがあり、`Jog` の送信メソッドはありません。
- **各状態が自分の pack を守ります。** それでも自分のコードが `Jog` を送信すると、生成されたコードは出る前にそれを拒否します（`DISCARDED_BYSTATE`）。想定外の ID が届くと、受信器のエラーハンドラーに渡されます。状態を次の状態に進められるのは、その状態を主導する側だけです。4 ビットの epoch が遅れた pack を破棄します。
- **インスタンスごとのタイマー。** `[Deadline(3)]` は、1 つのインスタンスが `Arming` にとどまる時間を制限します。ロボットは `Armed` を主導しないので、ロボットが `[Idle(1)]` のリースを保持します。1 秒間 `Jog` も `Heartbeat` も届かないと `OnDeadline` が発生し、自分のコードはそこで軸を停止します。接続は開いたままです。
- **1 つの数値で各回線をセッション 1 つに制限します。** `MaxActiveInstances => 1` では、ローカルの 2 つ目の `Acquire` は `null` を返します。ピアがインスタンスをもう 1 つ開くと、ホストはそのピアを敵対的とみなし、接続を中断します。この制限は接続ごとです。多数のコンソールにまたがる規則には、`Check limit` 挿入ポイントに自分のコードを書きます。

**機能する理由。** ワークフローは記述の中のレビュー済みの成果物であり、両側がそれを強制します。両方のレプリカは同じ pack で状態を変え、同期メッセージはありません。タイマーのコストはインスタンスごとにフィールド 1 つ（`[Idle]` では 2 つ）で、タイマーオブジェクトはありません。フローの変更はプロトコルの変更であり、`.cs~` 影響レポートはその変更が影響するホストを正確に示します。

**制限。**

- タイマーの単位は秒です。状態を主導しない側が `[Idle]` のリースを保持するので、どちらの側が主導するかを決めます。
- 1 つの接続上の Actor は互いに独立しています。「ログイン後のみ」のような規則には、接続自身の Actor の中にチェーンを作ります。`Check limit` 挿入ポイントに規則を書くこともできます。
- プロトコル層は、認定を受けたハードウェアの安全チェーンを補いますが、それに代わるものではありません。

→ MANUAL：[状態](MANUAL.ja-JP.md#states-the-phases-of-a-conversation) ·
[状態を主導する側](MANUAL.ja-JP.md#the-side-that-leads-a-state) ·
[ジェネレーターが Actor と状態に対して生成するもの](MANUAL.ja-JP.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline と Idle](MANUAL.ja-JP.md#per-instance-timers-deadline-and-idle) ·
[インスタンスを開くこととその制限](MANUAL.ja-JP.md#opening-an-actor-instance-and-its-limit) ·
[自分のコードは Actor の中に置く](MANUAL.ja-JP.md#your-code-lives-in-the-actor) ·
[実際の状態マシン](MANUAL.ja-JP.md#a-real-state-machine-adhocs-communication-connection)

</details>

<a id="r15-ingest-straight-into-your-own-data-structures"></a>
### R15. 自分のデータ構造へ直接取り込む

*用途：独自の行、列、ログを持つストレージエンジン、メトリクスストア、ブローカー · リングバッファーを満たすテストベンチ · 数百の接続でカメラ映像のクリップやクラッシュダンプを移動する、RAM の少ないゲートウェイ。*

**課題。** ネットワーク層は各メッセージを解析してオブジェクトにし、次に自分のコードがそのオブジェクトを、実際に使う構造体へコピーします。その結果、各メッセージは 2 回コピーされ、2 つのモデルを同じに保つ必要があります。大きなペイロードはメモリ内で丸ごと組み立てられ、小型の機器では RAM が足りません。

**手作業での構築。**

- メッセージクラスとマッパー
- チャンク分割の方式（「312 個中の 17 番目」）
- デプロイごとに調整する「最大メッセージサイズ」

**AdHoc。** ホストを抽象として指定します：言語マーカーの後に `-` を付けます（`--` は等値メソッドとハッシュメソッドも取り除きます）。すると各 pack は、自分のオブジェクトを包むインターフェイスになります：

```csharp
/// <see cref='InJAVA'/>--                       // 抽象：データは自分のコードが保持する
struct Engine : Host { }

class Block
{
    ulong                        sequence;
    [D(4096)] short[]            samples;        // ちょうど 4096 サンプル：ワイヤー上に長さはない
    [D(64), MinMax(0, 7)] byte[] channel_state;  // 8 値：項目ごとに 3 ビット、ビット単位で詰める
}

class Capture                                    // 長さが未定：開始時に長さはわからない
{
    ulong                    sequence;
    [S(500_000_000)] Stream  raw;                // 両側で上限を設ける
}
```

<details>
<summary>動作、機能する理由、制限</summary>

![2 つの行。上（淡色）：避けるべきパターン。ソケットバッファーはパーサーを通ってヒープ上のメッセージオブジェクトになります（コピー 1）。次にマッパーを通って自分の構造体に入ります（コピー 2）。この経路の横には、メッセージ全体のサイズを表すメモリバーがあります。下：抽象ホスト。Block が 1 KB の受信バッファーを通って移動します。1 回の充填には sequence と samples のウィンドウ 1 が入り、破線で示した次の充填がウィンドウ 2 を運びます。生成されたパーサーが自分のセッターを呼び出すので、データは自分のリングバッファーと列に直接入ります。取り消し線の付いた生成済みの Block オブジェクトは、このオブジェクトが決して作られないことを示します。右：Stream である Capture.raw。長さプレフィックス付きのチャンクとして示され、長さ 0 で終わります。これは自分のファイルのデータシンクに流れ込みます。その長さは開始時にわからず、両側がそのサイズ上限をチェックします。下の帯：各接続は、任意のサイズの pack に対して、1 KB の送信バッファー、1 KB の受信バッファー、小さなパーサー状態を持ちます。データシンクがいっぱいになると、ソケットの読み取りが止まります。その結果、読み取られないデータはネットワーク内で待ちます。3 ビットの状態 64 個は、64 バイトではなく 24 バイトを使います。](docs/img/readme-ingest-direct.ja-JP.svg)


**実行時。**

- **フィールドごとに自分のオブジェクトへ。** パーサーは受信バッファーをデコードしながら自分のセッターを呼び出し、シリアライザーは送信バッファーを満たしながら自分のゲッターを呼び出します。生成されたオブジェクトもコピーもありません。生成された `_Allocator` には、受信する pack ごとにファクトリがあります。このファクトリが自分のオブジェクトを選びます。
- **配列は受信バッファーのウィンドウとして届きます。** 1 バイトの要素はバッファーそのものとして届き、`samples` は要素単位で、3 ビットの状態は 8 個ずつのグループ単位で届きます。自分のコードは各ウィンドウを、自分のリングバッファー、列、ファイルに直接コピーします。
- **長さが未定のデータは Stream です。** `Capture.raw` は、長さがわかる前に開始します。ランタイムは自分のデータソースから送信バッファーの空き部分に読み込み、届いたデータを自分のデータシンクに書き込みます。
- **メモリは接続ごとに 2 つのバッファー**と小さなパーサー状態だけで、任意のサイズの pack に対応します。C# の既定のバッファーは 1024 バイトで、通常は 1-8 KB です。データシンクがいっぱいになると、ソケットの読み取りが止まります：読み取られないデータは、メモリ内ではなくネットワーク内で待ちます。

**機能する理由。** モデルは 1 つで、何も 2 回変換されません。同じ pack を、エンジンでは抽象に、新しいクライアントでは具象にでき、ワイヤー上のバイトは同じです。メモリのサイズを見積もるには、「接続数 × 2 つのバッファー」を計算します。最大のメッセージのサイズを持つバッファーはなく、チャンク分割のコードも書きません。ファイルやデータベースの列にある pack も、ワイヤー上と同じバイトを持ちます。

**制限。** ハンドラーとストリームのデータソースは接続のループ上で実行されるので、データソースは `Read` にすばやく応答する必要があります。重い処理は別のスレッドに移します。抽象の受信 pack ごとのファクトリは、その型の最初の pack が届く前に割り当てます。既定のファクトリは例外をスローするためです。

→ MANUAL：[抽象：データは自分のコードが保持する](MANUAL.ja-JP.md#abstract---your-code-holds-the-data) ·
[+ と - の選び方](MANUAL.ja-JP.md#choosing--or---generated-objects-or-your-own-structures) ·
[方向ごとに 1 つのバッファー](MANUAL.ja-JP.md#the-runtime-model-one-buffer-per-direction) ·
[シリアル化の経路上のメモリ](MANUAL.ja-JP.md#memory-on-the-serialization-path) ·
[配列](MANUAL.ja-JP.md#arrays-constant-fixed-and-dynamic-length) ·
[データソース、データシンク、ストリームの終わり](MANUAL.ja-JP.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[コンジットのサイズ上限](MANUAL.ja-JP.md#the-size-cap-of-a-conduit---sn)

</details>

<a id="r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port"></a>
### R16. 内部クラスタープロトコルとサーバーメッシュを同じポートで

*用途：ブローカーにレプリケートするブローカー · ゴシップを交換するクラスターノード · 複数のノードを使うチャットサーバーとゲームサーバー。*

**課題。** 1 つのプログラムのノード同士が通信する必要があります。ピアプロトコルは、発信するノード用と受け入れるノード用に 2 回書かれ、2 つ目のポートで動作します。1 つのソケットの両端が対話を開き、これらの対話の ID が衝突します。

**手作業での構築。**

- 人為的な「プライマリ/レプリカ」のロール
- 独自のファイアウォール規則と証明書を持つ 2 つ目のリスナー

**AdHoc。** 同じ型の 2 つのホストを接続し、クライアントとピアを 1 つのポートの後ろに置きます：

```csharp
/// <see cref='InJAVA'/>
struct Node : Host
{
    public class Append { long offset; [D(+4096)] string record; }
    public class Ack    { long offset; }
}

[ReceiveTimeout(30)]                                       // いなくなったピアは 30 秒で検出、アイドル状態の回線は維持される
interface InterNode : Connects<Node, Node>                // 異なる 2 つの Node プロセス。ノード自身との接続ではない
{
    [l____________<Node.Append>]                           // 発信したノードがレプリケートする
    [____________r<Node.Ack>]                              // 受け入れたノードが確認応答する
    struct Replicating { }
}

interface ClientNode : Connects<Client, Node> { /* クライアントプロトコル */ }
interface NodePort   : Multiplex<(ClientNode, InterNode)> { }   // Client のバイト -> ClientNode、Node のバイト -> InterNode
```

<details>
<summary>動作、機能する理由、制限</summary>

![三角形に並んだ 3 つのプロセス A、B、C。各プロセスは、ホスト Node の同じ生成モジュールです。InterNode ソケットが各プロセスの組を接続します。各ソケットで、発信する端には L（dialed）のマークがあり、受け入れる端には R（accepted）のマークがあります。A は B に発信し、C は A と B に発信しました。その結果、A はあるソケットでは Left、別のソケットでは Right です。A-B ソケットでは、Append が A から B に流れ、Ack が戻ります。Actor インスタンスの ID 空間は、A 用の半分と B 用の半分に分けられます。これはソケットの接続時に 1 回だけ起こり、各 pack には何も追加しません。A の外側では、その 1 つのポート NodePort が最初のバイトを読みます。TypeScript の Client は Client のバイトを持って来て、ClientNode に進みます。別の Node は Node のバイトを持って来て、InterNode に進みます。C では、クライアントからの RoomEvent が C のローカルなルームグループにファンアウトします。自分のコードはそれを InterNode 経由で A と B に転送し、A と B はそれぞれ独自のルームグループを持ちます。](docs/img/readme-cluster-mesh.ja-JP.svg)


**実行時。**

- **両端に 1 つのモジュール。** ジェネレーターは 1 つのホストのコードを生成し、このコードが `InterNode` のすべての pack を送受信します。発信したノードが左側、受け入れたノードが右側です。その結果、状態、RPC のロール、ヘッダーの方向はその意味を保ちます。
- **ID の衝突はありません。** 1 つのソケットの両端が開く対話は決して衝突せず、これは各 pack に何も追加しません。
- **1 つのポート。** ポート上のソケットは 1 バイト、つまり発信ホストの mux id で始まります。`Client` のバイトは `ClientNode` を選び、`Node` のバイトは `InterNode` を選びます。このコストはソケットごとに 1 回だけで、pack ごとには決してかかりません。
- **生存確認と並列処理。** 回線は自分のコードからのハートビートを必要としません：アイドル状態の回線では、生成された `Pulse_` によって、ピアは引き続き何かを受信します。その結果、接続の `[ReceiveTimeout]` が切れるのは、ピアがいなくなったときだけです。スウォーム Actor（`MaxActiveInstances => N`）は、各ピア回線上で最大 N 個の転送を同時に運び、それぞれが独自の `[Deadline]` を持ちます。

**機能する理由。** ピアプロトコルは 1 回書くだけで、ジェネレーターも 1 回生成するだけです。ロールは発信した側から決まります。クライアントとピアは 1 つのリスナーと 1 つの証明書を共有し、それぞれが独自の型付きの接続を持ちます。チャットノードはルームイベントをローカルのメンバーにファンアウトし（[R18](#r18-chat-and-collaboration-rooms-presence-turn-taking)）、次にそのイベントを `InterNode` 経由で他のノードに転送します。

**制限。** 呼び出し元としてだけ動作する 2 つ目のホスト型を作らないでください：1 つのプログラムに 2 つの生成モジュールがあると、同じクラス名を使うことになります。グループは 1 つのプロセス内にあるので、自分のコードがノード間で転送する必要があります。ノード同士が中継を通してだけ到達できる場合は、同じ形の仮想接続を使います：`VirtuallyConnects<Node, Node, Relay>`。

→ MANUAL：[同じ型の 2 つのホストを接続する](MANUAL.ja-JP.md#connecting-two-hosts-of-one-type) ·
[多重化されたソケットの最初のバイト](MANUAL.ja-JP.md#the-first-byte-of-a-multiplexed-socket) ·
[接続タイムアウト](MANUAL.ja-JP.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[並行実行モード](MANUAL.ja-JP.md#concurrency-modes) · [グループ化された Actor](MANUAL.ja-JP.md#actors-of-many-connections-grouped)

</details>

<a id="r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing"></a>
### R17. メタデータでルーティングし、ペイロードを見ない中間層：監査とトレース

*用途：監査証跡と証拠ストア · トレース · テナントごとのルーティングとアーカイブ · メッセージをメタデータで分類して保管し、送信されたとおりに正確に保持する必要があるあらゆる層。*

**課題。** 各メッセージは、トレース ID とテナントとともに監査ログに送られる必要があります。監査サービスは各メッセージを解析してテナントを見つけ、保存のためにもう一度シリアル化します。その結果、保存されたバイトは送信されたバイトと同じではありません。

**手作業での構築。**

- 監査プログラムがメッセージごとに解析するテキストのエンベロープ
- 各メッセージ型にコピーされたトレースコンテキスト
- schema が変わるたびにビルドし直す監査プログラム

**AdHoc。** 3 つの機能が連携します：

- メタデータ用の pack ヘッダー
- 監査プログラムがペイロードを生のバイトのまま保持できるようにする trim
- コンパクトな `DateTimeDef`

それぞれが MANUAL のパターンであり、この解決策はそれらを組み合わせます。

```csharp
class Seconds50Years : DateTimeDef                         // 2000-2050 年の任意の秒を 4 バイトで
{
    public DateTime min       => new(2000, 1, 1);
    public DateTime max       => new(2050, 1, 1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
interface FromService : IfSendingFrom<Service, ServiceToAuditor> { }
interface FromAuditor : IfSendingFrom<Auditor, AuditorToInvestigator> { }

public class AuditRecord { Seconds50Years at; [ToStream<FromService>]   public Payment payment; }   // 監査プログラムはバイトを保持する
public class Evidence    {                    [FromStream<FromAuditor>] public Payment payment; }   // 再生され、再び型付きになる

interface ServiceToAuditor : Connects<Service, Auditor>
{
    class AuditMeta : HeaderFor<AuditRecord>                // メタデータ。ペイロードの前に読まれる
    {
        public ulong        trace_id;
        public uint         tenant;
        [MinMax(0, 7)] byte severity;                       // 3 ビット
    }

    [l____________<AuditRecord>]
    struct Start { }
}
```

<details>
<summary>動作、機能する理由、制限</summary>

![ワイヤー上の 1 つの AuditRecord を帯で示した図。最初は pack ID です。次に AuditMeta ヘッダーが来ます。これは trace_id 64 ビット、tenant 32 ビット、severity 3 ビットとしてビット単位で詰められ、99 ビットが 13 バイトに収まります。次に 4 バイトのタイムスタンプと、null ビットの 1 バイトが来ます。最後は payment で、長さプレフィックス付きのチャンクに入ったハッチングされた不透明なバイトとして示され、長さ 0 で終わります。ヘッダーの後の破線は、ペイロードが解析される前に OnReceiving が実行される位置を示します。下には 3 つのホストがあります。Service は型付きの Payment カードを保持し、AuditRecord を送信します。Auditor には Payment 型もパーサーもありません。Auditor は自分のコードにテナントで棚を選ばせ、変更されていないハッチングされたバイトをその棚に置きます。同じバイトが Evidence（FromStream）として Investigator に送られます。その生成されたパーサーは、それらを型付きの Payment カードに戻します。括弧が 2 つのカードを結び、同じバイト、同じ Payment、バイト単位で同一の証拠であることを示します。](docs/img/readme-audit-headers.ja-JP.svg)


**実行時。**

- **pack の外にあるメタデータ。** ヘッダーフィールドは接続にあり、`send` は接続引数の前にその値を受け取ります。その結果、pack はトレースのフィールドを運ばず、1 つの pack オブジェクトを異なるメタデータで送り出せます。
- **先に読む。** ワイヤーは pack ID、次にヘッダーのビット（64 + 32 + 3 = 99 ビット、切り上げて 13 バイト）、次にペイロードを運びます。監査プログラムの `OnReceiving` フックはペイロードが解析される前に実行され、自分のコードはそこでテナントとトレース ID を読みます。
- **バイトとして保持。** payment がワイヤー上で次に来たとき、自分のコードはデータシンク（そのテナントのファイルまたは行）を返します。ランタイムはバイトが届くそばからそれをデータシンクに書き込み、チャンクのフレーミングが解析なしで終わりを示します。
- **バイトとして再生。** `Evidence` では、監査プログラムが保存済みのバイトを供給し、調査プログラムがそれから型付きの `Payment` を作ります。この `Payment` は、サービスが送信したものとまったく同じです。

**機能する理由。** 監査対象の各 pack はトレースとテナントを運び、pack の型は変わりません。ヘッダーのビットのコストは、ちょうどその幅だけです。監査層は schema を知らず、バイトをそのまま保持します：新しいエンコードで証拠が変わることはありません。監査プログラムの生成されたコードは `Payment` 型を持ちません。`Payment` に新しいフィールドが追加されても、監査プログラムを変更したりビルドし直したりしません。すでに保存されたバイトは古いレイアウトを保ちます。

**制限。**

- ヘッダーフィールドは、固定サイズのプリミティブ値 1 つです。null 許容にはできませんが、`[MinMax]` を持つことはできます。ヘッダーフィールドの名前は、すべてのヘッダーを通して一意である必要があります。
- 受信したヘッダーオブジェクトは、受信バッファー上のビューです。必要な値はコピーします。
- 監査プログラムは、`AuditRecord.payment` を運ぶ各区間で、それを生のまま受信する必要があります（ホストと方向ごとにワイヤー形式は 1 つ）。
- 保存されたバイトは、書き込みに使ったレイアウトでだけデコードできます。アーカイブを読める状態に保つ必要がある間は、`Payment` を変更しないでください。

→ MANUAL：[pack ヘッダー](MANUAL.ja-JP.md#pack-headers-headerfor) ·
[ジェネレーターがヘッダーに対して生成するもの](MANUAL.ja-JP.md#what-the-generator-produces-for-headers) ·
[ワイヤー上のヘッダー](MANUAL.ja-JP.md#headers-on-the-wire) · [ヘッダーフィールドの規則](MANUAL.ja-JP.md#rules-for-header-fields-and-names) ·
[3 つの trim](MANUAL.ja-JP.md#the-three-trims-and-who-holds-what) · [保存と再生](MANUAL.ja-JP.md#store-and-replay-with-trims) ·
[ホストと方向ごとに 1 つのワイヤー形式](MANUAL.ja-JP.md#one-wire-form-per-host-and-direction) ·
[DateTimeDef](MANUAL.ja-JP.md#datetimedef-a-moment-within-a-declared-range) · [trim の落とし穴](MANUAL.ja-JP.md#trim-pitfalls)

</details>

<a id="r18-chat-and-collaboration-rooms-presence-turn-taking"></a>
### R18. チャットと共同作業：ルーム、プレゼンス、順番交代

*用途：チャットルームとサポートデスク · レビュー手順のある共同エディター · マルチプレイヤーロビー · 人が共有スペースに参加して順番に操作するあらゆるアプリ。*

**課題。** アプリには、ルーム、プレゼンス、入力中インジケーター、両側からの編集が必要です。誰も編集できないレビュー手順も必要です。切断後、ユーザーはゴーストとしてオンラインのまま残り、再接続時にはメッセージが失われたり重複したりします。

**手作業での構築。**

- 切断時のクリーンアップを伴うメンバーシップのセット
- プレゼンスのスイーパー
- 確認応答と重複排除
- 各ハンドラー内の「レビュー中か？」のチェック

**AdHoc。** ルームはリース付きのグループ化された Actor、順番交代は状態マシンで、メッセージは配信保証区間を通ります：

```csharp
[Resumable(10 * 60)]                                       // 切断されたメンバーは削除されず、10 分間保留される
interface Talk : Connects<Member, Hub>
{
    // ログイン（接続自身の状態。そのハンドラーが identify または reclaim を呼び出す）は省略
    [Idle(60)]                                             // プレゼンス：60 秒間無言のメンバーは解放される
    [Grouped]                                              // ハブはすべての接続のメンバーをルームに集める
    interface Room : Actor
    {
        int Actor.MaxActiveInstances => 8;                 // メンバーごとに最大 8 個のルームを開ける

        [L____________<Inside, Member.Join>]
        struct Start { }

        [l____________<(Member.Say, Member.Typing, Member.Here)>]   // メンバーの pack がリースを更新する
        [____________r<(Hub.Said, Hub.Presence)>]                   // ハブのプッシュは更新しない
        [L____________<End, Member.Leave>]
        struct Inside { }
    }

    interface Edit : Actor                                 // 順番交代
    {
        int Actor.MaxActiveInstances => 5;

        [_____lr_____<(TextInsert, TextDelete, CursorMove)>]   // 両側が編集する
        [L____________<Reviewing, Member.FinalizeDoc>]         // 確定できるのはメンバーだけ
        struct Editing { }

        [____________R<Editing, (Hub.Approved, Hub.NeedsChanges)>]   // 判断するのはハブだけ
        struct Reviewing { }
    }

    interface FromMember : Resumable<Member, Member.Say> { }       // メッセージは 1 回だけ順序どおりに届く。Typing はジャーナルに記録されない
}
```

<details>
<summary>動作、機能する理由、制限</summary>

![左は Hub。Connection.Groups はルーム #general と #design を列挙します。各ルームは prev と next でつながったメンバーインスタンスのチェーンで、先頭にはグループ独自のロックがあります。#general の先頭にある 1 つの Said は、メンバーごとにキューに入った 1 つのコピーへファンアウトします。送信は pack をキューに入れるだけなので、遅いメンバーが他のメンバーの速度を決めることはありません。メンバー M3 のインスタンスは 2 つのルームを離れ、注記に向かいます。注記によると、インスタンスは終了するときに自分でルームを離れます。インスタンスは、状態マシン内の Leave によって終了するか、Say、Typing、Here のない 60 秒の後に Idle(60) によって終了します。ソケットが失われた後の保留中の待機を経て、セッションが終了したときにも終了します。注記にはさらに「Release、ゴーストなし、スイーパーなし」とあります。右：Edit の状態マシン。メンバーは Editing を主導します。Editing は両側からの TextInsert、TextDelete、CursorMove では同じ状態にとどまり、FinalizeDoc で Reviewing に進みます。ハブは Reviewing を主導し、Reviewing は Approved または NeedsChanges で戻ります。Reviewing 内の取り消し線付きの TextInsert は、出る前に DISCARDED_BYSTATE で拒否されます。下の帯：Say は配信保証区間で、ソケットが失われても 1 回だけ順序どおりに配信されます。Typing はジャーナルに入りません。Resumable(10 * 60) では、識別済みのメンバーのソケットが切れると、そのメンバーは保留され、ルームを保持します。](docs/img/readme-chat-rooms.ja-JP.svg)


**実行時。**

- **接続をまたぐルーム。** `Join` ハンドラーは、インスタンスをそのルームのグループに入れます（O(1)、割り当てなし）。`Connection.Groups` はルームを列挙します。ルームを走査すると、各メンバーのキューに `Said` が 1 つずつ入ります。送信は pack をキューに入れるだけなので、遅いメンバーが他のメンバーの速度を決めることはありません。
- **プレゼンスはリースです。** メンバーが `Inside` を主導するので、ハブが `[Idle(60)]` のリースを保持します。リースを更新するのはメンバーの pack だけなので、ハブのプッシュが、消えたメンバーを生かし続けることは決してありません。
- **ゴーストはいません。** インスタンスは終了するときに自分でグループを離れます：`Leave` の後、`[Idle]` の後、または接続が閉じたときです。識別済みのメンバーのソケットが切れると、そのメンバーは保留され、ルームを保持します。メンバーが 10 分以内に戻らないと、そのセッションは終了し、そのインスタンスはすべてのルームを離れます。
- **順番が強制されます。** `Reviewing` では、生成されたコードが `TextInsert` を出る前に拒否します（`DISCARDED_BYSTATE`）。ログインでメンバーが識別された後は、ソケットが失われても、各 `Say` は 1 回だけ順序どおりに届きます。入力中インジケーターはジャーナルに入りません。

**機能する理由。** メンバーシップとプレゼンスは、ランタイムがすでに知っているライフサイクルの事実です。その結果、Actor の横に置くメンバーシップテーブルも、スイーパーも、切断時のクリーンアップも不要です。レビューの規則は記述の中にあり、両側がそれを強制します。信頼性は pack ごとに選びます。

**制限。** グループは 1 つのプロセス内にあるので、複数のノードを使うチャットはノード間で転送する必要があります（[R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port)）。遷移は常に一方の側に属します：`_____lr_____` が両側に与えるのは据え置き pack だけです。`SwapHosts` がコピーするのは接続自身の状態だけで、名前付きの Actor はコピーしません。ボットがメンバーの役を務める場合、ボットは自身の接続で `Room` と `Edit` を宣言します。

→ MANUAL：[状態マシンの実例](MANUAL.ja-JP.md#worked-state-machine-examples) ·
[グループ化された Actor](MANUAL.ja-JP.md#actors-of-many-connections-grouped) ·
[Deadline と Idle](MANUAL.ja-JP.md#per-instance-timers-deadline-and-idle) ·
[Actor インスタンスが終了するしくみ](MANUAL.ja-JP.md#how-an-actor-instance-ends) ·
[接続が失われてもセッションを保持する](MANUAL.ja-JP.md#keeping-a-session-across-a-lost-connection) ·
[配信保証区間を宣言する](MANUAL.ja-JP.md#declaring-a-guaranteed-leg) ·
[接続の合成と SwapHosts](MANUAL.ja-JP.md#composing-connections-and-swaphosts)

</details>

<a id="r19-live-video-and-audio-that-stop-for-an-urgent-command"></a>
### R19. 緊急コマンドのために停止するライブ映像と音声

*用途：オペレーターに映像をストリーミングするドローンとロボット · インターホンとフィールドカメラ · コマンドやアラートと 1 つの回線を共有する、終わりのないあらゆるメディアフィード。*

**課題。** ドローンは 1 つの回線を通してオペレーターに映像をストリーミングします。同じ回線で、ドローンのアラート（バッテリー低下、障害物）を発生した瞬間に運び、オペレーターのコマンド（着陸、帰還）をただちに運ぶ必要があります。しかし、終わりのないストリームはその後ろのすべてのデータをブロックするので、チームは制御用に 2 つ目のチャネルを開き、2 つのチャネルの同期を保ちます。

**手作業での構築。**

- 映像をチャンクに切るフレーミング層
- チャンクの間に制御メッセージを入れる優先度の方式
- 相手側での再組み立て
- または、独自の再接続ロジックを持つ別の制御ソケット

**AdHoc。** フィードは `Stream` セグメントの列です。セグメントは、自分のデータソースが終了を指示したときに終わります：

```csharp
/// <see cref="InCS"/>
struct Drone : Host
{
    [S(64_000_000)] public class VideoSegment : Stream { }  // 終わりのないフィードの 1 セグメント、最大 64 MB

    public class Alert                                       // 緊急：2 つのセグメントの間に送出される
    {
        byte code;
        [MinMax(0, 100)] byte battery;
    }
}

/// <see cref="InTS"/>
struct Operator : Host
{
    public class Command { [MinMax(-100, 100)] sbyte pitch; [MinMax(-100, 100)] sbyte roll; }
    public class Land { }                                    // 緊急コマンド
}

interface Link : Connects<Operator, Drone>
{
    [l____________<(Operator.Command, Operator.Land)>]
    [____________r<(Drone.VideoSegment, Drone.Alert)>]
    struct Flying { }
}
```

<details>
<summary>動作、機能する理由、制限</summary>

![左の Drone（C#）と右の Operator（TypeScript）の間にある 1 つの接続のタイムライン。時間は左から右に進みます。上のレーン（Drone から Operator へ、一度に 1 つの pack）：VideoSegment pack。チャンクのセルの並びとして示されます。各並びは 0 の終端子で閉じます。2 つ目のセグメントの途中で、send(Alert) が Alert をキューに入れます。次の Read は 0 を返すので、セグメントはオレンジの終端子で早めに終わります。ソケットバッファー約 1 つ分の後に、オレンジの Alert が送出されます。次に、新しい VideoSegment がフィードを続けます。下のレーン（Operator から Drone へ、独自のループ上）：Command pack と緊急のオレンジの Land は、反対方向にまだセグメントが流れている間に送られます。注記：セグメントは [S(64_000_000)] を持つ名前付き Stream pack です。チャンク分割され、長さは開始時にわからず、任意のバイトで終われます。フィードに終わりはなく、セグメントにセグメントが続きます。切れ目は、デコーダーが続行できる位置（フレームまたはフレームグループ）です。どのような長さの飛行でも、メモリは接続ごとに 2 つのソケットバッファーのままです。](docs/img/readme-media-pause.ja-JP.svg)


**実行時。**

- **サイズが限られたセグメントで構成される、終わりのないフィード。** `VideoSegment` は名前付き `Stream` pack です。チャンク分割され、長さは開始時にわからず、1 つのセグメントは最大 64 MB です。飛行の間ずっと、セグメントにセグメントが続きます。各セグメントは同じソケットバッファーを通って移動し、セグメントがメモリ内に丸ごと保持されることは決してありません。
- **任意のバイトで停止。** `Stream` は、データソースが終了を指示したときに終わります。次の `Read` は 0 を返し、ランタイムは 2 バイトの終端子を書き込み、受信器はセグメントのすべてのバイトを保持します。送信器は一度に 1 つの pack を書き込むので、キューでセグメントの後ろにある pack（`Alert`）が次に送出されます。それはソケットバッファー約 1 つ分のバイト以内に送出され、その後、次の `VideoSegment` がフィードを続けます。
- **コマンドは映像を決して待ちません。** 受信方向と送信方向は、別々のループで実行されます。`Land` はオペレーターからドローンへ反対方向に進むので、キューでセグメントの後ろに並んで待つことは決してありません。
- **受信器は完全な単位を受け取ります。** 各セグメントは自分のデータシンク（デコーダー、レコーダー）に流れ込み、通常のストリームの終わりで閉じます。各 `Alert` は、2 つのセグメントの間に型付きの pack として、ドローンが送信した順序で届きます。

**機能する理由。** 映像、アラート、コマンドは、1 つの接続、1 つのセッション、1 つの状態マシンを共有します。2 つ目のソケットも、優先度の層も、再組み立てのコードも不要です。どのような長さの飛行でも、接続が保持するのは 2 つのソケットバッファーです。

**制限。**

- セグメントは、一時停止してから同じ pack として続行することはありません：セグメントは終わり、フィードは次のセグメントで続きます。このため、デコーダーが再開できる位置でセグメントを切ります：フレームまたはフレームグループの位置です。
- データソースはエンコーダーを待ってはなりません。待つ `Read` は送信方向全体を止めるためです。準備できたデータがないときは、セグメントを終了します。
- 映像ではなく、アラートとコマンドに配信保証を付けます。送信側は、配信保証付きの各 pack をジャーナルにコピーします。

→ MANUAL：[緊急 pack のために終わりのないストリームを一時停止する](MANUAL.ja-JP.md#pausing-an-endless-stream-for-urgent-packs) ·
[Stream のフレーミング](MANUAL.ja-JP.md#stream-framing---chunked-and-interruptible) ·
[実行時のコンジット](MANUAL.ja-JP.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[名前付きコンジット pack](MANUAL.ja-JP.md#named-conduit-packs) ·
[スレッド：受信ループと送信ループ](MANUAL.ja-JP.md#threads-the-receive-loop-and-the-transmit-loop)

</details>

<a id="r20-one-pack-many-recipients-no-copies"></a>
### R20. 1 つの pack、多数の受信者、コピーなし

*用途：購読者ごとのイベント · あるモデルの各デバイスへの設定 · 各プレイヤーへのゲームティック · ホストが 1 回作って多数のピアに送信するあらゆるメッセージ。*

**課題。** 同じメッセージが数百のピアに送られます。1 回だけバイト配列にシリアル化し、その配列を各ソケットにコピーすることもできますが、受信者ごとにメモリがかかります。受信者ごとに手作業でシリアル化することもできますが、処理とコードが重複します。

**手作業での構築。**

- 事前にエンコードされ、参照カウントを持つバッファー
- または、ピアごとのコピー

**AdHoc。** pack オブジェクトを 1 つ作り、各接続で送信します：

```java
Tick tick = new Tick();                                    // オブジェクトは 1 つ、値は 1 回だけ入れる
for( Watch w = WATCHERS.head; w != null; w = w.next )      // [Grouped] Actor がすべての接続の購読者を集める
    Watch.State.Live.ONE.transmitter.send( tick, w.connection, w );
```

<details>
<summary>動作、機能する理由、制限</summary>

![自分のコードは 1 つの Tick オブジェクトに 1 回だけ値を入れ、購読者の各接続で送信します。4 つの接続はそれぞれ、送信キューのスロットに、その 1 つのオブジェクトへの参照だけを保持します。黄色の破線がオブジェクトに戻ります。各接続の送信器は、独自のカーソルでオブジェクトを自身の送信バッファーに書き込みます。各カーソルは異なる位置にあります。バイトは Viewer 1 から Viewer 4 に送られます。オブジェクトは決してコピーされません。注記：send は参照をキューに入れるだけで、まだ何もシリアル化しません。各接続が OnSerialized に達するまで、オブジェクトを変更しないでください。Value Pack は数値なので、各キュースロットは独自のコピーを受け取ります。](docs/img/readme-fanout-one-object.ja-JP.svg)


**実行時。**

- **参照でキューに入れる。** `send` は pack への参照を各接続のキューに入れて戻ります。その時点では、何もシリアル化もコピーもされません。
- **N 回読み、決してコピーしない。** ソケットに空きがあると、その送信器は独自のカーソルで、オブジェクトから自身の送信バッファーに pack を直接書き込みます。1 つのオブジェクトが任意の数の接続に対応します。
- **遅いピアが他のピアを遅くすることはありません。** 各接続は自身のキューを自身の速度で空にします。購読者の走査は、pack をキューに入れるだけです。

**機能する理由。** 受信者ごとのメモリは、メッセージのコピーではなく、キュースロット 1 つです。コードは `send` のループです。

**制限。**

- オブジェクトは、最後の接続がそれを書き込むまで共有されます。各接続が pack の `OnSerialized` イベントに達する前に、オブジェクトを変更したり再利用したりしないでください。イベントごとに新しいオブジェクトを作ります。
- データベースのカーソルを読むゲッターを持つ pack は 1 回しか読めず、共有できません。`Stream` フィールドを持つ pack も同様です。
- Value Pack は数値です：各キューは独自のコピーを受け取り、これにコストはかかりません。

→ MANUAL：[型付き pack のファンアウト](MANUAL.ja-JP.md#fan-out-of-a-typed-pack-one-object-many-queues) ·
[送信：トランスポートがバイトを引き出す](MANUAL.ja-JP.md#sending-the-transport-pulls-the-bytes) ·
[多数の接続の Actor：Grouped](MANUAL.ja-JP.md#actors-of-many-connections-grouped)

</details>

<a id="r21-receive-store-and-broadcast-in-one-pass"></a>
### R21. 受信、保存、ブロードキャストを 1 回のパスで

*用途：イベントを記録してライブで表示する監視バックエンド · マーケットデータハブ · メッセージを保存して配信するチャットサーバー · 受信したものを保持して転送するあらゆる中継ホスト。*

**課題。** ホストは送信元からイベントを受信し、各イベントをデータベースに書き込み、ライブの購読者にプッシュします。単純な実装では、イベントをデコードしてオブジェクトにし、値をデータベースコマンドにコピーします。次に、購読者ごとに 1 回ずつ、オブジェクトを再びエンコードします。

**手作業での構築。**

- デコーダー
- データベースへのマッピング層
- エンコーダー
- 独自のメモリ管理を持つファンアウトキュー

**AdHoc。** ランタイムは受信する pack をデコードしながらそのバイトをキャプチャし、すべての購読者がこの 1 つのキャプチャを受け取ります。この例では、マーケットデータハブが取引所の約定を保存し、それをトレーダーに転送します（C#）：

```csharp
_Allocator.DEFAULT.new_Exchange_Trade = receiver =>
{
    Feed.ONE.PrepareBroadcastIfAnySubscriber(receiver, Trade.__id_);   // 誰かが購読している間だけキャプチャする
    return pool.Acquire();                                             // 抽象 pack：そのセッターが DB コマンドに値を入れる
};

// pack が届いたとき
try     { insert.ExecuteNonQuery(); }                     // 値はすでにコマンドのパラメーターにある
catch( Exception e ) { Console.WriteLine(e.Message); }
finally { Feed.ONE.Broadcast(conn.receiver); }            // 1 つのキャプチャを、すべての購読者のキューに入れる
```

<details>
<summary>動作、機能する理由、制限</summary>

![Source が配信保証区間で pack を Hub ホストに送信します。デコーダーは受信バッファーを 1 回だけ通過します。デコーダーは自分のセッターを呼び出し、セッターは値をデータベースコマンドのパラメーターに直接入れます。挿入は OnReceived で実行されます。デコーダーはさらに、読み取ったバイトを 1 回だけ、プールから取った BytesCopy.InMemory にキャプチャします。このキャプチャは pack 本体を保持し、3 つの参照を持ちます。挿入の後、Broadcast(receiver) が 1 つのキャプチャを各購読者のキューに入れます。各購読者の送信器は、独自のカーソルでそれを Subscriber 1、2、3 にコピーします。Subscriber 4 のキューはいっぱいなので、Subscriber 4 はこのイベントを取りこぼしますが、購読は続き、誰も待ちません。購読者がいなければ、キャプチャはありません。pack が再びエンコードされることは決してありません。下のタイムラインは手順を示します：pack の到着、デコードとキャプチャ、OnReceived での挿入、Broadcast、各購読者の送信。最後の購読者がキャプチャをプールに返します。保存してから転送。](docs/img/readme-store-broadcast.ja-JP.svg)


**実行時。**

- **バイトを 1 回だけ通過。** pack は[実装なし](#packs-without-implementation-straight-into-your-own-structures)です。デコーダーは、データベースコマンドのパラメーターに直接書き込むセッターを呼び出します。また、読み取った受信バッファーの各部分をキャプチャにコピーします。オブジェクトも、マッピング層も、2 回目のデコードもありません。
- **再びエンコードされることはありません。** `Broadcast` は、キャプチャしたバイトを各購読者のキューに渡します。各送信器は、独自のカーソルでそれを自身の送信バッファーにコピーします。
- **誰も聞いていなければ何も消費しません。** 購読者がいなければ、ランタイムはキャプチャを作りません。
- **遅い購読者はイベントを取りこぼしますが、誰も待ちません。** ブロードキャストは決してブロックしません。購読者のキューがいっぱいなら、その購読者はそのイベントを受け取りませんが、購読は続きます。送信元と他の購読者は処理を続けます。ストアが何も取りこぼさないように、ホスト*への*区間を配信保証区間にします。

**機能する理由。** ホストはストアへ 1 回デコードするだけで、再びエンコードすることは決してありません。購読者ごとのコストは、ソケットバッファーへのバイトのコピー 1 回です。

**制限。**

- 購読者が pack を受け取るのは、pack が完全に届き、ホストがそれを保存した後だけです：保存してから転送します。
- キャプチャは、最も遅い購読者がそれを送信するまで、プールから取った 1 つの配列に pack の本体全体を保持します。
- 購読者の接続は同じ pack を運ぶ必要があります（独自のヘッダーは許可されます）。
- `Broadcast` は `finally` で呼び出します：これはキャプチャスロットのクリアも行います。
- `Stream` フィールドまたは変換チェーンを持つ pack はキャプチャされません。Value Pack をファンアウトするには、送信のループを使います。

→ MANUAL：[受信した pack のブロードキャスト](MANUAL.ja-JP.md#broadcast-of-a-received-pack-the-bytes-captured-once) ·
[1 つの pack を多数の接続へ](MANUAL.ja-JP.md#one-pack-to-many-connections) ·
[実装修飾子](MANUAL.ja-JP.md#implementation-modifiers-who-holds-the-data) ·
[配信保証区間を宣言する](MANUAL.ja-JP.md#declaring-a-guaranteed-leg)

</details>

<a id="r22-serial-links-that-recover-after-a-damaged-byte"></a>
### R22. 破損したバイトの後に復旧するシリアル回線

*用途：コントローラーやセンサーへの UART 回線と RS-485 回線 · 無線モデム · 独自のフレーミングを持たない任意のバイトストリーム。*

**課題。** シリアル回線が届けるのはバイトであり、メッセージではありません。回線上の干渉で 1 バイトが変わったり、バッファーオーバーランで 1 バイトが失われたりします。そうなると、マーカーのないプロトコルは位置を見失います：障害の後のデータは、誰かが回線をリセットするまですべてゴミになります。

**手作業での構築。**

- 開始バイトとバイトスタッフィング
- CRC と再同期のための状態マシン
- CRC が届く前にメッセージを処理してはならないデコーダー

**AdHoc。** 生成された接続とポートの間に、2 つのランタイムクラスが入ります：

```csharp
var rx = new AdHoc.Connection.Receiver.Framing(connection.receiver);        // 生成された受信器の前段
var tx = new AdHoc.Connection.Transmitter.Framing(connection.transmitter);  // 生成された送信器の後段

int n = port.Read(inBuffer, 0, inBuffer.Length);  if (0 < n) rx.Write(inBuffer, 0, n);
int m = tx.Read(outBuffer, 0, outBuffer.Length);  if (0 < m) port.Write(outBuffer, 0, m);
```

<details>
<summary>動作、機能する理由、制限</summary>

![破損したバイトの後に復旧するシリアル回線。上段：pack ごとに 1 つのフレーム。フレームはマーク FF で始まり、その後に COBS ブロックが続きます。各ブロックはコード値 c で始まります。ブロックは pack ID、どの接続とも同じフィールド、4 バイトの CRC-32C を運びます。マークの後に 0xFF のバイトは現れません。フレームは pack より最大 6 バイト長く、さらに 254 バイトごとに最大 3 バイト長くなります。中段：回線上にフレーム Status、Command、Status、Alarm があり、それぞれ FF で始まります。稲妻が Command の 1 バイトを破損させます：CRC_ERROR、破棄。受信器は次の FF まで読み飛ばすので、次の Status は無傷で届きます：CRC ok、ディスパッチ。下段：受信パスは UART のバイト、Receiver.Framing、生成された受信器、CRC ゲート、OnReceived を通ります。COBS エンコードはその場で取り除かれ、フィールドはバイトが届くそばから 1 つずつデコードされます。ハンドラーは CRC が一致したときだけ実行されます。送信パスは send(pack)、生成された送信器、Transmitter.Framing、UART のバイトを通ります。フレームのマーク、COBS のコード値、CRC は同じバッファー内にその場で書き込まれます。TypeScript 以外のすべてのランタイムがこのフレーミングを持ちます。記述、Actor、pack は TCP の場合と同じです。](docs/img/readme-serial-framing.ja-JP.svg)


**実行時。**

- **pack ごとに 1 つのフレーム。** フレームは、マーク `0xFF`、pack のバイト、4 バイトの CRC-32C から成ります。COBS エンコードは、フレームのバイトからすべての `0xFF` を取り除きます。フレームは pack より最大 6 バイト長く、さらに 254 バイトごとに最大 3 バイト長くなります。
- **届くそばからデコードし、無傷のときだけディスパッチ。** ランタイムは、バイトが届くそばから pack をフィールドごとにデコードします。ただし、その `OnReceived` ハンドラーは CRC が一致した後にだけ実行されます。その結果、壊れた pack が自分のコードに届くことはありません。
- **次のマークで復旧。** 破損したフレームが失うのは、その pack だけです。受信器はそのフレームを破棄し、次の `0xFF` まで読み飛ばし、次の pack を通常どおり受信します。エラー（`CRC_ERROR`、`BYTES_DISTORTION`）は、置き換え可能なハンドラーに渡されます。
- **ほかは何も変わらない。** 記述、Actor、状態、pack は、ホストが TCP で使うものと同じです。異なるのは回線上のバイトだけです。フレーミングは同じバッファー内で、その場で動作します。

**機能する理由。** シリアル回線は、TCP 回線と同じプロトコル、同じ生成されたコード、同じ状態マシンを使えます。フレーミング、CRC、再同期は数行の配線で済み、1 つのプロジェクトにはなりません。

**制限。** TypeScript にはありません：TypeScript のホストは、TCP または WebSocket がバイトを運ぶ環境で動作します。CRC は破損を見つけますが、修復はしません。配信保証区間にない pack は、破棄されると失われます。各 pack は自身のフレームの分を払います：マーク、4 バイトの CRC、COBS のコード値です。

→ MANUAL：[シリアル回線と高速な復旧：フレーミング](MANUAL.ja-JP.md#serial-links-and-fast-recovery-framing) · [実行時の接続](MANUAL.ja-JP.md#the-connection-at-runtime) · [配信保証区間を宣言する](MANUAL.ja-JP.md#declaring-a-guaranteed-leg)

</details>

<a id="r23-roles-and-rights-who-may-use-what-on-one-host"></a>
### R23. ロールと権限：1 つのホストで誰が何を使えるか

*用途：スタッフ用コンソール · 管理ツール · 1 つのクライアントアプリの無料プランと有料プラン · 接続が開いている間に権限が変わるあらゆる場所。*

**課題。** 閲覧者、編集者、管理者が 1 つのコンソールを使います。接続の状態は pack を*いつ*送れるかを決めますが、*誰が*送れるかは決めません。

**手作業での構築。**

- 権限テーブルと、各ハンドラーでの照会
- 受信側のチェックと一致しなくなる送信側のチェック
- 自分のライブラリを拡張し、ロールをもう 1 つ必要とするライブラリ

**AdHoc。** ロールは記述内の列挙型で、権限は pack がある場所に書きます。残りはジェネレーターが作ります：

```csharp
[Role] enum Staff
{
    [Can<@Catalog>]                 Viewer,
    [Can<(SetPrice, Catalog.Item)>] Editor  = Viewer,           // Viewer より上位
    [Can<Finance>]                  Auditor = Viewer - Editor,  // Editor と同時に付与しない
                                    Admin   = Editor + Auditor,
                                    Writers = Editor | Admin,   // 名前付きセット
}

[Role(Staff.Admin)] (L____________, Done) wipe(Wipe req);       // Admin だけが呼び出せる RPC メソッド
```

```csharp
connection.roles_Staff = Desk.Staff.Editor;   // ログインの後。それまでは、規則の対象となるものはすべて拒否される
```

<details>
<summary>動作、機能する理由、制限</summary>

**実行時。**

- **両側からの権限。** ロールの `[Can<…>]` は任意の Pack Set 式を受け付けます：pack、スコープ、タグフィルター、または権限を取り除く `X<…>` です。`[Role(…)]` は pack、Pack Set、Actor、RPC メソッドに付けます。ロールは、下位のロールのすべての権限を持ちます。
- **早い段階で、ほぼコストなしにチェック。** 受信した pack は、ID が読まれた直後、解析や割り当ての前にチェックされます。送信する pack は、キューに入る前にチェックされます。Actor では、Actor が何かを処理する前にチェックが行われます。各チェックは定数との AND 1 回です。どの規則にも名前が挙がらない pack はチェックされません。
- **拒否はすべて報告される。** 拒否はトランスポートの障害ハンドラーに渡されます（C では、pack、その ID、ロールとともに）。ロールが受信した pack を許可しない場合、接続はすぐにリセットされます。ロールが送信を許可しない場合、送信は行われず、`send` は false を返します。ワイヤー形式は変わりません：権限が送信されることはありません。
- **AdHocAgent が権限マトリックスを書く。** 番号テーブルの pack の下に、AdHocAgent は誰が何を使えるかを書きます：`●` 付与、`↑` 上下関係による、`✎` モディファイアーによる変更、`A ⨯ B` 同時に付与しない。
- **固定の規則ではなく既定値。** 各チェックは、ホストの挿入ポイントにある生成ブロックです。条件を追加したり、反応を変えたりできます。スマートマージはその変更を保持します。
- **ライブラリはライブラリのまま。** 別の記述を拡張する記述は、ロールを追加し、権限を付与したり取り除いたりし、pack の規則を置き換えることができます。このために、`[Modify<Staff>] enum` と `[Role(…)] class M : Modify<Pack>` を使います。最上位のレイヤーが優先されます。兄弟関係にある 2 つの記述が同じ権限を編集すると、実行は停止します。

**機能する理由。** 権限は、pack の隣で 1 回だけ宣言します。両端は、すべての言語で同じ方法により、AND 1 回のコストで権限をチェックします。

**制限。** 1 つのロールファミリーが持てるロールは最大 64 です。ロールは認証ではありません：ピアが誰かは、引き続き自分のログイン処理で判別する必要があります。拒否された pack のコードは、ホスト内に残ります。クライアントがこのコードをまったく持ってはならない場合は、クライアントを別のホストにします（[R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages)）。チェックが見るのは pack ID であり、フィールドではありません。このため、内容に関する規則はハンドラーに置きます。

→ MANUAL：[ロールと権限](MANUAL.ja-JP.md#roles-and-rights) · [Pack Set](MANUAL.ja-JP.md#pack-sets) · [挿入ポイント](MANUAL.ja-JP.md#injection-points) · [記述の再利用](MANUAL.ja-JP.md#reusing-descriptions)

</details>

<a id="r24-one-server-reached-through-cloudflare-and-directly"></a>
### R24. Cloudflare 経由でも直接でも到達できる 1 つのサーバー

**課題。** ブラウザーには CDN を経由させたいとします：CDN の TLS、アドレス、保護を使うためです。自分のホストと電話は直接接続させたいとします：CDN はホップを 1 つ増やし、CDN までの回線が悪いことがあるためです。通常、これには 2 つのポート、2 つの構成、前段の TLS プロキシが必要です。

**手作業での構築。**

- 直接経路の TLS を終端する nginx（その背後のアプリケーションは TLS なしで待ち受ける）
- CDN から来るデータのための 2 つ目のリスナー

経路上で TLS が終端される各地点で、データは平文になります。

**AdHoc。** 1 つのポートが両方の経路を処理します。接続ごとに、接続元のアドレスによって TLS を使うかどうかが決まり、両方の経路で内側に Noise が動作します：

```java
final Chain tls = new Chain( ).tlsServer( certificateChainPem, keyPem );
server.chooseChain = address -> cloudflare( address ) ? null : tls; // Cloudflare は TLS を自分で終端済み。それ以外には自分の TLS
                                                                    // 接続の [Noise] は両方の経路で内側で動作する
```

```java
client.connect( URI.create( "wss://cf.example.com/" ), 5000, onConnected );          // Cloudflare 経由
client.connect( URI.create( "wss://direct.example.com:8443/" ), 5000, onConnected ); // 直接
```

<details>
<summary>動作と制限</summary>

**実行時。** サーバーは、1 バイトも読む前にチェーンを選びます。TLS なしの接続は TLS のコストをまったく払いません。TLS を使わないホストは、暗号ライブラリを読み込みません。Cloudflare は暗号化されたバイトを運び、鍵を持ちません。`[Resumable]` セッションは、次のソケットの経路（Cloudflare 経由または直接）で継続します。これはすべての言語で同じです。

**制限。**

- TLS 1.3 は接続の途中で無効にできないため、サーバーは接続が開くときに 1 回だけ選択します。
- Cloudflare のリストにあるアドレスが示すのは、接続が Cloudflare を経由して来たことだけです。また、これらのアドレスは Cloudflare のすべての顧客に使われます。このため、そこで保護するのはリストではなく Noise です。
- サーバーに見えるのは Cloudflare のアドレスで、訪問者のアドレスではありません。
- アドレスのリストは自分で管理する必要があります。
- Cloudflare を通れるのは WebSocket だけです。

→ MANUAL：[Cloudflare 経由と直接](MANUAL.ja-JP.md#through-cloudflare-and-directly) · [構成を選ぶ](MANUAL.ja-JP.md#choosing-a-configuration)

</details>

<a id="capabilities"></a>
## 機能

各機能は、記述内のいくつかの宣言か、生成されたコードが動作するランタイムの性質です。各カードは、その機能で得られるものを説明し、詳細情報へリンクします：

- その機能を示す上記のセクション
- その機能を使う[既製の解決策](#ready-solutions)
- その機能を詳しく説明する [MANUAL.md](MANUAL.ja-JP.md) の章

![各機能が作用する場所。図は横木が並ぶはしごです：パイプライン、プロジェクト、ホスト、接続、Actor・状態・分岐、pack、フィールド、ワイヤー上のバイト、ランタイム。番号付きの機能チップが、作用する横木の横にあります。パイプライン：1 1 つの記述、18 影響レポート、20 AdHocAgent、21 デプロイ、22 AdHoc Observer。プロジェクト：16 識別、19 再利用、5 合成と Pack Set。ホスト：6 ホスト、17 進化、15 多重化。接続：8 セッションと UDP、14 仮想接続、12 変換チェーン。Actor・状態・分岐：7 対話。pack：3 データ、13 trim。フィールド：4 設計されたバイト、11 ストリーム。ワイヤー上のバイト：10 シリアル回線（pack ごとのフレームと CRC、接続の横木にもある）。その横の注記には、上のすべての宣言がここで終わると書かれています：pack ID と、その後の位置で識別されるフィールドです。ランタイム（接続ごとに 2 つのバッファー）：2 ランタイムエンジン、9 ファンアウトとブロードキャスト（1 つの pack、多数の接続）。色はチップをグループに分けます：記述と生成、データとバイト、対話と転送、ランタイム。](docs/img/readme-capability-map.ja-JP.svg)

| # | 機能 | 得られるもの |
|:--|:--|:--|
| 1 | [1 つの記述](#one-description-the-whole-system-in-c) | C# で書いたシステム全体と、各ホストの、そのすべての言語でのコード |
| 2 | [ランタイムエンジン](#the-runtime-engine-bytes-pulled-through-two-buffers) | 接続ごとに 2 つの固定バッファー、ソケットが引き出すバイト、一方向ではロックなし |
| 3 | [データ](#data-packs-types-constants-your-own-metadata) | 実データのための型（それぞれに宣言された最大値がある）と、送信されることのない定数とメタデータ |
| 4 | [設計されたバイト](#designed-bytes-encodings-that-follow-your-declarations) | 範囲、分布、列挙型は最小のビット数になり、小さな pack は 1 つの整数になる |
| 5 | [pack の合成と Pack Set](#composing-packs-and-pack-sets-define-once-select-by-rule) | どこで使っても 1 回だけ定義するフィールドと、すべての規則に共通の 1 つの選択言語 |
| 6 | [ホスト](#hosts-generated-objects-or-your-own-structures) | ホスト、言語、pack、フィールドごとに、生成されたオブジェクトか自分の構造体か |
| 7 | [対話](#conversations-connections-actors-states-rpc) | 両端で同じ状態マシン、1 行の RPC、1 つのソケット上の多数の対話 |
| 8 | [セッション、配信保証、UDP](#sessions-that-outlive-sockets-guaranteed-delivery-udp) | ソケットより長く生きるセッション、1 回だけ順番どおりに配信される選択した pack、配信保証付きの UDP |
| 9 | [ファンアウトとブロードキャスト](#fan-out-and-broadcast-one-pack-many-connections) | ピアごとのコピーなしで 1 つの pack を多数の接続へ、受信した pack を再エンコードなしで転送 |
| 10 | [シリアル回線](#serial-links-framing-that-recovers-after-a-damaged-byte) | UART、RS-485、無線の回線：pack ごとのフレーム、CRC、次のマークでの復旧 |
| 11 | [ストリーム](#streams-any-size-through-fixed-buffers) | 任意のサイズのペイロード（終わりのないものも）を同じ 2 つのバッファーで |
| 12 | [変換チェーン](#transform-chains-compression-and-encryption-as-attributes) | 属性としての圧縮と暗号化：フィールド、pack、接続、またはエンドツーエンド |
| 13 | [trim](#trims-stores-that-keep-bytes-they-never-parse) | 解析しないバイトを保持して再生するストア |
| 14 | [仮想接続と中継](#virtual-connections-and-relays-middle-tiers-that-cannot-read) | 内容を読み取れない中継を通して、直接接続しているかのように通信するホスト |
| 15 | [多重化](#multiplexing-one-port-many-peers-many-generations) | 1 つのポートの背後に多種のピアと多数の世代、ソケットごとに 1 バイト |
| 16 | [識別](#identity-numbers-instead-of-field-tags) | 名前の変更も移動も自由：エンティティは名前ではなく番号で識別される |
| 17 | [進化](#evolution-a-new-generation-is-a-new-host) | 新しい世代は新しいホストであり、古い世代は凍結されたまま |
| 18 | [影響レポート](#impact-report-which-hosts-an-edit-reaches) | 何かを生成する前に、編集がどのホストに波及するか |
| 19 | [再利用](#reuse-extend-import-modify) | 別の記述を、フォークせずに自分の記述の基底にする |
| 20 | [AdHocAgent](#adhocagent-one-command-line-tool-for-every-task) | 1 つのコマンドラインツール：ローカルのチェック、生成、パイプライン |
| 21 | [デプロイ](#deployment-routes-smart-merge-backups) | 生成されたファイルはルートに従って自分のプロジェクトに入り、自分のコードは残り、すべてがバックアップされる |
| 22 | [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | クリックできるライブ図としての記述 |
| 23 | [ロールと権限](#roles-and-rights-who-may-use-a-pack-an-actor-an-rpc) | 誰が pack、Actor、RPC を使えるか：pack ごとに AND 1 回、両端で |
| 24 | [ネットワーク構成](#network-configurations-every-way-in-chosen-per-connection) | TCP、WebSocket、UDP、TLS、Noise の 4 パターン、Multiplex：すべての言語で同じで、接続ごとに選択 |

<a id="one-description-the-whole-system-in-c"></a>
### 1 つの記述：C# でシステム全体を

C# の記述は、データ、プログラムとその言語、対話、転送の規則を保持します。記述は 1 つのファイル、または互いに拡張し合う複数のファイルです。

各 C# の構文要素は、1 つの AdHoc エンティティに対応します：

- 名前空間の最上位にある `interface` は、プロジェクトです。
- `struct Server : Host` は、プログラムです。
- `class` は、pack です。
- `interface Link : Connects<Client, Server>` は、接続です。
- 分岐属性を持つ空の `struct` は、状態です。

IDE は入力中にファイルをチェックし、AdHocAgent は何かをアップロードする前に AdHoc のすべての規則をチェックします。ジェネレーターは、ホストと言語ごとに 1 つのフォルダーを返します。各フォルダーには次のものが含まれます：

- `gen/`（生成のたびに置き換えられる）
- `lib/`（ランタイムライブラリ）
- `LICENSE-GRANT.md`

![対話全体のための 1 つのモデル。C# のプロトコル記述には 4 枚のカードがあります。データ：pack、フィールド、型、制限。参加者：ホスト、言語、接続。振る舞い：Actor、RPC、状態、分岐。転送の規則：セッション、ストリーム、トンネル、共有ポート。AdHocAgent とクラウドジェネレーターが、記述を生成されたプロトコルコードに変えます。コードは、Java の Device、C# の Backend、TypeScript の Browser 用です。自分のアプリケーションが、認証、ビジネスロジック、ルーティングを追加します。](docs/img/tldr-overview.ja-JP.svg)

→ 上記：[AdHoc の構成](#how-adhoc-is-organized) · MANUAL：[記述はコンパイルされる C#](MANUAL.ja-JP.md#a-description-is-compiled-c) · [C# の構文要素から AdHoc のエンティティへ](MANUAL.ja-JP.md#from-c-constructs-to-adhoc-entities) · [1 つの記述内の複数のプロジェクト](MANUAL.ja-JP.md#several-projects-in-one-description) · [AdHoc が各ホストに対して生成するもの](MANUAL.ja-JP.md#what-adhoc-generates-for-each-host)

<a id="the-runtime-engine-bytes-pulled-through-two-buffers"></a>
### ランタイムエンジン：2 つのバッファーを通して引き出されるバイト

各接続は、送信バッファーと受信バッファーを 1 つずつ持ちます。そのサイズは自分のコードが選びます。C# では、既定のサイズは 1024 バイトです。最小サイズは 256 バイトです。すべての pack は、これらのバッファーを一部分ずつ通ります：

- `send` は pack をキューに入れるだけです。pack がキューに入らなかったときは `false` を返します。必ず確認し、pack の雪崩は 1 つの pack として送ってください（[ランタイム](#the-runtime-generated-code-on-two-buffers-per-connection)）。
- ソケットは、受け取れるときにバイトを引き出します。
- それ以上バイトを受け取れないデータシンクは、ソケットからの読み取りを止めます。その結果、未読のデータはメモリではなくネットワーク内で待ちます。

各方向はイベントを 1 つずつ実行するため、一方の側のハンドラーにロックは不要です。ただし、ブロックするハンドラーは、その方向のすべての処理を止めます。

トランスポートは TCP、WebSocket、UDP です。UDP は TypeScript 以外のすべてのランタイムにあります。Dart では、UDP は `dart:io` 上でだけ使えます。

**小型マシン。** ランタイムライブラリは、ネットワーク部分をシリアル化コアから分けています。マイクロコントローラー上の C、C++、Rust のホストは、コアだけを使います：Cortex-M4 でコードは約 53 から 92 KB です。自分のコードは、`External` インターフェイスを通して、接続を自身の UART、無線、ネットワークスタックに載せます。pack、Actor とその状態、ロールと権限は、変更なしで動作します。シリアル化だけが必要なホストは、接続なしで pack をバイト配列に書き込み、それを読み戻します。

![上段：レーンを持つタイムライン。レーンは、自分のコード、送信キュー、送信器、1024 バイトの送信バッファー、ソケットです。send(A) と send(B) の呼び出しはすぐに戻り、pack をキューに入れるだけです。ソケットに空きができるたびに、送信器は同じバッファーを再び満たします。充填 1 は A のフィールドの途中で止まります。充填 2 は A を終えて B を始めます。充填 3 は B を終えます。各充填は 1 つのチャンクとして出ていきます：pack A が 1 つのバイト配列になったことは一度もありません。下段：接続の受信ループと送信ループ。各ループは、pack とタイムアウトを 1 つずつ、完了まで処理します。両方のループが触れる状態が、調整の必要な唯一の場所です。満杯のデータシンクは、ソケットの読み取りを一時停止します。](docs/img/readme-pull-and-loops.ja-JP.svg)

→ 上記：[ランタイム](#the-runtime-generated-code-on-two-buffers-per-connection) · [その場で読み取り、メモリは一定](#read-in-place-constant-memory) · MANUAL：[ランタイムモデル](MANUAL.ja-JP.md#the-runtime-model-one-buffer-per-direction) · [ソケットバッファーのサイズ](MANUAL.ja-JP.md#the-socket-buffer-size) · [スレッド](MANUAL.ja-JP.md#threads-the-receive-loop-and-the-transmit-loop)

<a id="data-packs-types-constants-your-own-metadata"></a>
### データ：pack、型、定数、自分のメタデータ

フィールドの型は次のとおりです：

- `decimal` を除くすべての C# 数値型、および `bool` と `char`
- 省略可能な値
- 文字列
- 定数長、固定長、動的長の配列
- `Map` と `Set`
- 多次元配列
- `Binary`
- pack と列挙型
- 名前付きエイリアス（`TYPEDEF`）
- 4 つの時間型
- `longJS` と `ulongJS`（TypeScript の `number` が正確に保持できる 64 ビット値用）

![フィールドがワイヤー上で占めるコスト。16 枚のカードが、値の種類、その宣言、そのコストを示します。bool：1 ビット。MinMax(-40, 125) の short：1 バイト。値のない uint?：1 ビット。3 つの値を持つ列挙型：2 ビット。文字列：varint の個数と、UTF-16 コード単位ごとに 1 から 3 バイト、宣言どおり最大 64 コード単位。D(32) Binary[]：長さなしで正確に 32 バイト。最大 100 個の pack のリスト：1 バイトの長さと項目。最大 16 項目のセット（またはマップ）：個数と項目。入れ子の pack：その場に、ID なし。複数の選択肢のうちの 1 つ：設定されていない選択肢ごとに 1 ビット。空のイベント pack：ID だけ。DateTime：6 バイト。2000 年から 2050 年を 1 秒単位で表す DateTimeDef：4 バイト。19 ms のステップで最大 30 000 ステップの Duration：2 バイト。Stream：一定のメモリを通してチャンク単位で、上限は両側で強制。定数とカスタム属性：0 バイト、各ホストにコンパイルされる。オレンジのバッジは、宣言された最大値を示します。](docs/img/readme-type-palette.ja-JP.svg)

```csharp
enum Payment { Card, Cash, Voucher }                          // 2 ビットのコード値として送られる

class RetentionAttribute : Attribute { public RetentionAttribute(int days) { } }   // 自分のメタデータ

struct Limits { public const byte MAX_ITEMS = 100; }          // 定数セット：コンパイル時に組み込まれ、送信されない

class Item { uint sku; ushort qty; }                          // フィールドの型として使う pack

[Retention(30)]                                               // Purchase の定数 Retention = 30 になる
class Purchase
{
    [D(Limits.MAX_ITEMS)] Item[,,] items;                     // 最大 100 項目のリスト
    Payment                        payment;
    [D(+64)] string                note;                      // 最大 64 文字
    [D(32)] Binary[]               signature;                 // 正確に 32 バイトの生データ：ワイヤー上に長さなし
    [D(+16)] Map<string, string>   tags;                      // 最大 16 エントリ
    DateTime                       placed;                    // 6 バイト
    ulong?                         voucher_id;                // 省略可能：値がないときは 1 ビット

    static string[] PAYMENT_TEXT = { "card", "cash", "voucher" };   // 各ホストにコンパイルされる参照テーブル
}

class Shipped { }                                             // 分岐が送る空の pack：イベント。ID だけが送られる
```

配列の角かっこ内のコンマは、書式ではありません。コンマは配列の形を選び、`[D(N)]` の意味は形ごとに異なります。`+N` は、文字列の文字数、または `Set` や `Map` の項目数を制限します：

| 宣言 | 保持するもの | ワイヤー上の長さ |
|:--|:--|:--|
| `[D(32)] Binary[] hash;` | 正確に 32 項目 | 送信されない |
| `[D(16)] ushort[,] samples;` | 最大 16 項目、長さはフィールドの作成時に設定 | 1 回だけ送信 |
| `[D(100)] Item[,,] items;` | リスト：各値が独自の長さ（最大 100）を持つ | 値ごとに送信 |
| `[D(+64)] string note;` · `[D(+16)] Set<int> ids;` | 最大 64 文字 · 最大 16 項目 | 送信 |

すべての文字列とすべてのコレクションには、最大値があります。`[D(...)]` が別の値を設定しない場合、最大値は 255 です。定数と `static` テーブルはすべてのホストにコンパイルされ、送信されることはありません。自分の属性クラスは、それが付けられたエンティティの定数になります。

→ MANUAL：[pack](MANUAL.ja-JP.md#packs) · [フィールド型の一覧](MANUAL.ja-JP.md#the-field-types-at-a-glance) · [選択肢：複数のうち 1 つだけ](MANUAL.ja-JP.md#alternatives-exactly-one-of-several) · [時間型](MANUAL.ja-JP.md#time-types) · [コレクションの制限](MANUAL.ja-JP.md#collection-limits-_defaultmaxlengthof) · [定数と列挙型](MANUAL.ja-JP.md#constants-and-enums) · [カスタム属性](MANUAL.ja-JP.md#custom-attributes)

<a id="designed-bytes-encodings-that-follow-your-declarations"></a>
### 設計されたバイト：宣言に従うエンコード

フィールドのワイヤー形式は、C# の型ではなく宣言に従います：

- `[MinMax]` は、範囲の広さから幅を選びます：
  - 広さが 128 未満の場合はビットフィールドになり、pack のほかの小さな値と共有されます。
  - 広さが 255 までの場合は 1 バイトです。
  - それより広い場合は、必要なバイト数だけを正確に使います（3、5、6、7 バイトの場合もあります）。
- `[A]`、`[V]`、`[X]` は、下限、上限、中心を基準とする varint を作ります。
- 列挙型は、コード値として送信されます。
- null は、予備コード値または 1 ビットとして送信されます。
- フィールドが 64 ビットに収まる pack は、1 つの整数になります：Value Pack です。

自分のコードは、`MIN`、`MAX`、`NULL` 定数を受け取ります。宣言された範囲は厳格な制限です：範囲外の値は送信できません。

![値の範囲が 40 000 000 000 から 40 000 000 093 までのプリミティブ型のフィールドと、その 3 つの層。exT（自分のコードが見る型）では、フィールドは 8 バイトの long です。inT（格納）と ioT（ワイヤー）では、0 から 93 です。exT から inT への変換は自分のコードがフィールドに触れたときに実行され、格納を小さくするだけです。inT から ioT への変換は、送信と受信のたびに実行されます。](docs/img/value-layers-transform.ja-JP.svg)

<details>
<summary>その他の図</summary>

![列挙型がコード値になるしくみを 3 行で示します。連続した列挙型 MID（1001 から 1008）は値から 1001 を引いて送信されるため、1004 は 3 ビットの 011 です。疎な列挙型は LOW = -7、MID = 0、HIGH = 300 を持ちます。この列挙型はインデックス 0、1、2 として、9 ビットではなく 2 ビットで送信されます。フラグ列挙型 B4 = 16、B5 = 32、B6 = 64 は、4 だけ下にシフトしたマスクとして送信されます。たとえば、B4 または B6 は 3 ビットの 101 です。斜線のバーは、こうしない場合に各列挙型が占める幅を示します。その幅は、int として 32 ビット、-7 からのオフセットとして 9 ビット、シフトなしで 7 ビットです。生成されたアクセサーは両方向に変換するため、自分のコードには宣言された値だけが見えます。](docs/img/readme-enum-codes.ja-JP.svg)

![AdHoc 自身のプロトコルにある 23 ビットの Progress Value Pack。6 つの MinMax フィールドが、1 つの 32 ビットの搬送用整数の固定ビットスロットに、幅の広い順に入ります。ワイヤー上には pack ID と 3 バイトがあります。3 つのレーンが同じバイトを指します：uint 上の C# 構造体、@Progress タグ付きの Java の int、TypeScript の number。1 つの整数で、オブジェクトはありません。](docs/img/dev-07-value-pack-bits.ja-JP.svg)

</details>

→ 上記：[ワイヤー上のバイトが少ない](#fewer-bytes-on-the-wire) · [コストがほぼゼロの pack](#packs-that-cost-almost-nothing) · 解決策：[R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) · MANUAL：[値がバイトになるしくみ](MANUAL.ja-JP.md#how-values-become-bytes) · [varint 属性](MANUAL.ja-JP.md#the-varint-attributes-a-v-and-x) · [Value Pack](MANUAL.ja-JP.md#value-packs)

<a id="composing-packs-and-pack-sets-define-once-select-by-rule"></a>
### pack の合成と Pack Set：1 回定義し、規則で選択する

**合成**は、pack から pack を組み立てます。フィールドは 1 か所で宣言され、任意の数の pack がそのフィールドを運べます：

| 目的 | 書き方 |
|:--|:--|
| 別の pack のフィールドを継承する | C# の継承 `class Order : Tracing`、または基底リストの `_<(...)>` |
| 1 つのフィールドをインポートまたは除外する | pack のドキュメントコメント内の `/// <see cref="Pack.field"/>+` または `-` |
| pack のファミリー全体にフィールドを追加する | `class Stamp : FieldsInjectInto<...>` |
| pack ID とペイロードの間にメタデータを追加する | `class Meta : HeaderFor<...>` |

**Pack Set** は、名前、スコープ（`@`：入れ子のものすべて）、タグ、コメントによって、1 つの式言語で pack を選択します。すべての規則がこの言語を使います：分岐、RPC、ヘッダー、インジェクター、配信保証、UDP の除外、ホストの構成です。AdHocAgent は記述を読むときに Pack Set を解決するため、実行時には Pack Set は残りません。

![AdHocAgent が pack のフィールドリストを組み立てる 4 つのステップ。1：ネイティブのフィールド version と note。2：フィールド挿入が stamp を追加します。3：ドキュメントコメント内の XML ディレクティブが id を追加します。同じ名前では最初のフィールドが優先されるため、ディレクティブは 2 つ目の version を読み飛ばします。4：基底リストが trace_id を追加します。基底リストは、C# の基底クラス、次に _<(A, B)> の項目、そして削除の X<C> です。別のプロジェクトの Modify<Pack> は、後でこのリストを変更できます。最終的なリスト（出どころ別に色分け）：version、note、stamp、id、trace_id。](docs/img/dev-08-field-composition.ja-JP.svg)

```csharp
class Tracing { ulong trace_id; }                             // 1 回だけ定義したフィールド...
class Order : Tracing { long id; public class Line { int sku; int qty; } }   // ...をここで継承

class Stamp : FieldsInjectInto<(Order, @Order)> { uint request_id; }         // Order とその中のすべての pack に追加される

[SkipDoc(@"⛔")] interface ActiveOnly<SCOPE> { }              // フィルターテンプレート：1 回だけ書くポリシー
```

<details>
<summary>その他の図</summary>

![1 つの選択言語と 7 つの利用先。左：Pack Set 式の部品。部品は、pack、入れ子のものすべてを表す @ 付きのスコープ、_<...> と X<...>、名前付きセット、フィルターテンプレートです。フィルターテンプレートは、完全なパス（KeepName、SkipName）、またはコメントとタグ（KeepDoc、SkipDoc）に一致します。部品は、和、積、差として組み合わされます。中央：AdHocAgent は、記述を読むときに ActiveOnly<(Order, @Order)> を解決します。結果はリスト Order、Order.Line、Order.Cancel です。legacy タグ付きの LineV1 は除外されます。右：同じ種類の式が、分岐、RPC メソッド、HeaderFor、FieldsInjectInto に渡されます。また、Resumable<HOST, PACKS>、UDP の除外リスト、ホストの実装グループにも渡されます。生成されたコードは、その結果のリストだけを保持します。](docs/img/readme-packset-hub.ja-JP.svg)

</details>

→ 解決策：[R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) · [R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) · MANUAL：[pack から pack を組み立てる](MANUAL.ja-JP.md#building-packs-from-packs) · [pack ヘッダー](MANUAL.ja-JP.md#pack-headers-headerfor) · [Pack Set](MANUAL.ja-JP.md#pack-sets) · [フィルターテンプレート](MANUAL.ja-JP.md#filter-templates-f)

<a id="hosts-generated-objects-or-your-own-structures"></a>
### ホスト：生成されたオブジェクトか自分の構造体か

ホストはプログラムの型であり、実行中の任意の数のプログラムが 1 つのホストのインスタンスになれます。ホストが扱う pack ごとに、データを誰が保持するかを選びます：

- **具象**（`+`）：自分で値を入れて送信する、生成されたクラス。
- **抽象**（`-`）：自分の型が実装するインターフェイス。パーサーは、バイトが届くとフィールドごとにセッターを呼び出します。シリアライザーは、書き込むときにゲッターを呼び出します。生成されたオブジェクトもコピーもありません。

この選択は、ホスト、言語、pack、または個々のフィールドごとに行います。バイトはどちらのモードでも同じです：

![データを誰が保持するかを、pack Frame についてのマトリックスで示します。列は Frame、timestamp、channel、samples です。Java の Broker（-- 指定）は送信側です：すべてのセルが紫色で、ブローカー自身のオブジェクトから読み取られます。C# の Router は受信側です：黄色の生成されたオブジェクトが Frame、timestamp、channel を格納しますが、samples は紫色で、届いたときに自分のコードに渡されます。TypeScript の Dashboard は受信側です：すべてのセルが黄色で、通常の生成されたオブジェクトです。マトリックスの下に、Frame のワイヤー上の帯が 1 本あります：pack ID、timestamp 8 バイト、channel 4 バイト、null ビット、samples。samples は、3 バイトの長さと項目ごとに 4 バイトです。3 行すべてにかかる括弧がこの帯を指します：どの行でも同じバイトです。フィールドの規則は pack の規則より優先され、pack の規則はホストの既定値より優先されます。](docs/img/readme-impl-matrix.ja-JP.svg)

```csharp
/// <see cref='InJAVA'/>--          // ブローカー：すべての pack は、自身のオブジェクトの上のインターフェイス
struct Broker : Host { }

/// <see cref='InTS'/>              // 新しいダッシュボード：通常の生成されたオブジェクト
struct Dashboard : Host { }
```

受信した抽象 pack は、自分のコードが用意するオブジェクトに入ります。既定のファクトリは例外をスローします。このため、そのような最初の pack が届く前に、生成された `_Allocator` でファクトリ `new_<Pack>` を設定します。

Rust、C++、C、Swift にはガベージコレクターがないため、これらの言語では `_Allocator` に `free_<Pack>` もあります。この関数は、pack での作業が終わったときにメモリを引き取ります。メモリを解放する、arena に返す、次の pack のために保持する、のいずれかができます。

<details>
<summary>その他の図</summary>

![具象（+）、上段：受信バッファーが生成されたパーサーにバイトを渡し、パーサーが生成された pack オブジェクトを満たします。自分のコードはこのオブジェクトを読みます。送信するときは、自分のコードが生成されたオブジェクトを満たし、シリアライザーがそれを送信バッファーにコピーします。抽象（-）、下段：パーサーは、バイトが届くと、フィールドごとにセッターを呼び出して自分の構造体に直接書き込みます。シリアライザーは、自分のオブジェクトのフィールドごとにゲッターを呼び出します。どちらの方向にも生成されたオブジェクトはありません。ワイヤー上のバイトは両方のモードで同じです。](docs/img/dev-10-impl-modes.ja-JP.svg)

</details>

→ 上記：[実装のない pack](#packs-without-implementation-straight-into-your-own-structures) · 解決策：[R15](#r15-ingest-straight-into-your-own-data-structures) · MANUAL：[実装修飾子](MANUAL.ja-JP.md#implementation-modifiers-who-holds-the-data) · [+ か - かを選ぶ](MANUAL.ja-JP.md#choosing--or---generated-objects-or-your-own-structures)

<a id="conversations-connections-actors-states-rpc"></a>
### 対話：接続、Actor、状態、RPC

接続は、2 つのホストの間の型付きの経路です。Actor は接続上の 1 つの対話であり、独自の状態マシンを持ちます。状態は空の `struct` です。その分岐属性は、どちらの側がどの pack を送れるか、各 pack がどの状態に導くかを示します。両方のホストのコードは、同じ状態マシンから生成されます：

![Client と Server の間の 1 つの接続が 4 つの対話を運び、対話ごとに 1 つのレーンがあります。Actor0 は Login と Welcome で Start、Authorizing、Ready と進み、Beat のループがあります。Notify は関数グループで、Server はこれを通していつでも Note と Alert をプッシュします。RPC の ping は Ping と Pong で Call、Reply、End と進みます。Job は最大 8 組のインスタンスペアのスウォーム（3 組を表示）で、各組が独自の Deadline 時計を持ちます。下にワイヤー上の帯が 1 本あり、4 つの対話すべての pack が Actor ごとに色分けされて交互に並びます。キャプション：すべての pack は自身の Actor を運び、インスタンスを持つ Actor の場合はそのインスタンスも運びます。どの対話もほかの対話を待ちません。](docs/img/readme-conversations.ja-JP.svg)

| 宣言するもの | 生成されたコードが両方のホストで行うこと |
|:--|:--|
| 状態上の分岐 | 現在の状態が許可する pack だけを送信し、受け付ける。<br>ハンドラーは次の状態の送信器を受け取るため、その状態が許可する pack でしか応答できない |
| 一方の側の遷移分岐 | その側が状態を主導し、状態を進められる唯一の側になるため、両側が同時に状態を進めることはない。<br>インスタンスを持つ Actor の pack にある 4 ビットの epoch が、前の状態からの遅れた pack を破棄する |
| 複数の Actor | 1 つのソケット上の独立した対話：ある Actor ではファイル転送、別の Actor ではチャット |
| RPC メソッド | 応答は、要求したコードに届く。<br>ウォームプールがあれば、呼び出しごとに Actor オブジェクトは割り当てられない。<br>方向マーカーがなければ、どちらの側も、決して衝突しない 2 つの Actor で呼び出せる |
| `MaxActiveInstances` | `1`、`N`、`UNLIMITED`、またはマルチキャストの `+N`。<br>上限に達すると、`Acquire` は `null` を返す。<br>ピアが上限を 1 つ超えてインスタンスを開くと、生成されたコードはそのピアの接続を中止する |
| `[Deadline]`、`[Idle]` | 動かなくなった 1 つのインスタンスを終了させ、接続とそのほかの Actor は継続する。<br>`[Idle]` は、ピアから受信した pack だけが更新するリース |
| `[Grouped]` | すべての接続のインスタンスをグループに入れる。自分のコードはそのグループをたどり、イベントをファンアウトする。<br>参加と離脱は O(1) で、インスタンスは終了すると自動的に離脱する |
| 接続上の `[ReceiveTimeout]` | 回線の制限：ピアがソケット上で沈黙できる時間。<br>`Pulse_` はアイドル状態の回線を維持する |
| 状態上の `[TransmitTimeout]`、`[ReceiveTimeout]` | 接続全体に対するステージの制限で、状態に入るときに設定される。<br>`[ReceiveTimeout]` は、ピアの次の pack を待つ時間を制限する。<br>`[TransmitTimeout]` は、書き込んだバイトをピアが受け取るのを待つ時間を制限する |

RPC メソッドは、接続本体の 1 行です。戻り値のタプル内のマーカーが要求する側を示し、相手側が応答します：

```csharp
(L____________, Pong)               ping(Ping req);                        // 左ホストが要求し、右ホストが応答する
(____________R, Status)             status(NoArg _);                       // 右ホストが要求する。NoArg は空の pack
(L____________, FileData, NotFound) FetchFile((FileName, FileId) query);   // 2 つのリクエストのうち正確に 1 つ、2 つの応答のうち 1 つ
(Found, Nope)                       lookup(Query q);                       // マーカーなし：どちらの側も要求できる。2 つの Actor、lookupL と lookupR
```

<details>
<summary>その他の図</summary>

![各 Actor の種類について、各ホストに何が存在するか（左が Client、右が Server）。Actor0：接続全体に 1 組。関数グループ Actor：ホストごとに 1 つの共有静的オブジェクト Notify.one で、すべての接続に対応します。対話ごとのインスタンスはありません。RPC Actor：登録された ping インスタンスが呼び出し元で Reply を待ち、プール済みの未登録コンテキストが応答側にあります。Ping は呼び出し元のアドレスを運び、Pong はそのアドレスへ戻ります。ステートフルなスウォーム、MaxActiveInstances => 8：Job #1 から #3 の組で、各組が独自のアドレスを持ちます。マルチキャスト、+4：Room の組と 1 つのグループアドレスで、一斉送信は 1 つの pack でこのアドレスに届きます。](docs/img/dev-13-actor-kinds.ja-JP.svg)

![Upload Actor（Start、Sending、Review、End）は両方のホストで動作します。図は、これを Client のライフラインと Server のライフラインの間のシーケンスとして示します。1：Begin が両方のレプリカを Sending、epoch 1 に進めます。2：据え置き pack の Chunk。状態はそのままです。3：Sending を主導する Server が Done を送信し、Review（epoch 2）に進みます。同時に、epoch 1 が刻印された Chunk が Done とすれ違います。Server は、この Chunk を到着時に古いものとして破棄します。4：Review で、Client のコードが Chunk を送信しようとします。生成されたコードは、送り出す前に DISCARDED_BYSTATE としてそれを拒否します。フッター：状態を進めるのは主導側だけで、両端は 1 つの生成された状態マシンを実行します。](docs/img/readme-state-guard.ja-JP.svg)

</details>

→ 上記：[両側が話す](#both-sides-speak-many-conversations-at-once) · [規則のある対話](#a-conversation-with-rules-not-stateless-calls) · 解決策：[R7](#r7-live-dashboards-and-consoles-in-the-browser) · [R8](#r8-long-running-jobs-with-progress-cancel-and-deadlines) · [R14](#r14-protocol-enforced-workflows-no-command-out-of-order) · MANUAL：[Actor、状態、分岐](MANUAL.ja-JP.md#actors-states-branches) · [RPC メソッド](MANUAL.ja-JP.md#rpc-methods) · [並行実行モード](MANUAL.ja-JP.md#concurrency-modes)

<a id="sessions-that-outlive-sockets-guaranteed-delivery-udp"></a>
### ソケットより長く生きるセッション、配信保証、UDP

**セッション**は、接続の稼働中のインスタンスです：その Actor、Actor の状態、自分のコードがそれらに付けたものから成ります。ソケットはセッションを運ぶだけです。3 つの宣言が、セッションをソケットから独立させます：

![2 つのソケットの上にあるセッション。ソケット 1 では、Actor は状態 Working にあり、pack 1 から 5 が送信されます。pack 4 と 5 の送信中にソケットが失われます。セッションは保留中となり、最大 [Resumable(seconds)] の間待ちます。新しいソケット 2 で、ピアはログインし、reclaim(session_id) を呼び出します。同じ Actor が同じ状態で継続します。pack 4 と 5 は、pack 6 と 7 の前に送信側のジャーナルから再生されます。フッター：TCP では、失ってはならない pack に配信保証を付けます。UDP では、すべての pack が配信保証付きで、失ってもよい pack を除外します。](docs/img/tldr-session.ja-JP.svg)

| 宣言 | 得られるもの |
|:--|:--|
| 接続または状態上の `[Resumable(seconds)]` | ソケットが失われると、セッションは**保留**される。<br>時間内に戻り、自分が誰かを証明したピアは、セッションを継続する：同じ状態にある同じ Actor |
| 接続本体の `Resumable<HOST, PACKS>` | `HOST` がそこで送信する pack は、ソケットが失われても**1 回だけ、順番どおりに**届く |
| 接続上の `[UDP(seconds)]` | 接続は UDP 上で動作し、**すべての** pack が両方向で配信保証付きになる。<br>`[UDP<EXCLUDE_PACKS_SET>(seconds)]` は、指定した pack を保証なしにする |

識別は自分のログインで行います：ピアを認識したハンドラーが `reclaim` または `identify` を呼び出し、その後ランタイムが失われたものを再生します。3 行の C# は [R4](#r4-a-client-that-never-loses-an-order-or-an-event) にあります。

「どこまで進んだか」を伝えるサービス pack はプロジェクト用に生成されるため、自分で宣言しません。セッション ID は秘密ではありません。このため、`reclaim` を呼び出す前にピアを認証します。

<details>
<summary>その他の図</summary>

![Resumable<Client, (Order, Cancel)> のコスト。Client から Server へのワイヤー上では、配信保証付きの pack Order と Cancel（G の印）が通常の pack の間を流れます。吹き出し：pack 内は 0 バイト増。Client の下では、ジャーナルが配信保証付きの各 pack を送り出すときにそのコピーを保持します。最初はメモリ内、次に 4 MB のファイルに保持します。上限は resumable_megabytes（既定値 100）です。通常の pack はジャーナルに入りません。Server からは、配信保証付き pack の 64 KiB ごとに 1 つの Confirm_ サービス pack（pack ID だけ）が戻り、その段階より前のジャーナルを解放します。再接続後は、Continue_(position) が再生を開始します。](docs/img/readme-guarantee-cost.ja-JP.svg)

![すべての pack が配信保証付きの UDP を、Client から Server へのシーケンスで示します。データグラム 41 は Input 101 と Position を運びます。Input 102 と Position を運ぶデータグラム 42 は失われます。データグラム 43 は Input 103 を運びます。受信器はデータグラム番号から欠落に気づき、自分の位置からの継続を要求します。送信側はジャーナルから Input 102 と 103 を再生します。失われた Position は Volatile セットにあります：ジャーナルには入らず、再生されず、次の Position がそれを置き換えます。受信側のコードは、Input 101、102、103 を 1 回だけ、順番どおりに受け取ります。帯は 9 バイトのデータグラムヘッダーを示します：フラグ、接続 ID、シリーズ、データグラム番号。](docs/img/readme-udp-gap-replay.ja-JP.svg)

</details>

→ 上記：[ソケットが失われても続くセッションと配信](#sessions-and-delivery-that-survive-a-lost-socket) · 解決策：[R4](#r4-a-client-that-never-loses-an-order-or-an-event) · [R5](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) · MANUAL：[セッション、配信保証、UDP](MANUAL.ja-JP.md#sessions-guaranteed-delivery-udp) · [識別情報と取り戻し](MANUAL.ja-JP.md#identity-and-reclaim) · [保証のコスト](MANUAL.ja-JP.md#what-the-guarantee-costs)

<a id="fan-out-and-broadcast-one-pack-many-connections"></a>
### ファンアウトとブロードキャスト：1 つの pack、多数の接続

同じ pack を数百のピアに送信する場合でも、ピアごとのコピーも 2 回目のエンコードも不要です。`send` は、各接続のキューに pack への参照を入れます。各送信器は、それぞれ自身のカーソルで、オブジェクトから pack を書き込みます。

ホストは、受信したものを転送することもできます。ホストは、受信 pack をデコードしながらそのバイトをキャプチャーし（`Connection.Receiver.BytesCopy`）、この 1 つのキャプチャーをすべての購読者に渡します（`Connection.Transmitter.Broadcaster`）。その結果、pack のデコードは 1 回だけで、再エンコードは一度も行われません。

→ 解決策：[R20](#r20-one-pack-many-recipients-no-copies) · [R21](#r21-receive-store-and-broadcast-in-one-pass) · MANUAL：[1 つの pack を多数の接続へ](MANUAL.ja-JP.md#one-pack-to-many-connections)

<a id="serial-links-framing-that-recovers-after-a-damaged-byte"></a>
### シリアル回線：破損したバイトの後に復旧するフレーミング

`Connection.Receiver.Framing` と `Connection.Transmitter.Framing` は、すべての pack をフレームに入れます。フレームは、マーク `0xFF`、pack のバイト、4 バイトの CRC-32C で構成されます。COBS エンコードは、フレームのバイトからすべての `0xFF` を取り除きます。その結果、UART、RS-485 バス、無線モデムでも TCP と同じプロトコルを伝送できます。

受信器は、CRC が正しい場合にだけ pack をディスパッチします。破損したバイトの後、受信器は次のマークまで読み飛ばします。この障害で失われるのは、その 1 つの pack だけです。フレーミングは、C#、Java、Rust、Go、C++、C、Swift、Dart のランタイムにあります。Python ホストは、その C 部分のフレーミングを使います。TypeScript にはフレーミングがありません。TypeScript は TCP と WebSocket の上で動作するためです。

→ 解決策：[R22](#r22-serial-links-that-recover-after-a-damaged-byte) · MANUAL：[シリアル回線と高速な復旧：フレーミング](MANUAL.ja-JP.md#serial-links-and-fast-recovery-framing)

<a id="streams-any-size-through-fixed-buffers"></a>
### ストリーム：固定バッファーで任意のサイズを送る

`Stream` または `File` のフィールドは、コンジットを追加します。ランタイムは、データソースから送信バッファーへ直接読み込み、受信したバイトをデータシンクへ直接書き込みます。その結果、1 ギガバイトのデータでも、ステータス pack と同じ 2 つのバッファーを使います：

- `Stream` は、開始前に全体の長さを必要とせず、終わりのないストリームにもできます。チャンクごとに 2 バイトかかります。
- `File` は、最初に長さを 1 つ送信します。
- `[S(N)]` は、両方に対して、両側で上限を設定します。

チャンク分割されたストリームの終わりは、フレーミングだけでわかります。中継と trim は、この性質の上に構築されています。コンジットはコレクションに入れられません。`Read` が待機するデータソースは、その接続の送信ループを止めます。

![コンジットのフレーミングのバイトレイアウト。Stream：リトルエンディアンの 2 バイトの長さ。各長さの後に最大 65 534 バイトのデータが続き、0x0000 で終了するか、0xFFFF（ABORT）で無効化されます。全体の長さは開始前にはわからず、ストリームは中断できます。File：varint の全体の長さが 1 つあり、その後にちょうどその数のバイトが続きます。全体の長さは、最初のデータバイトの前に S(N) と照合されます。全体の長さは必須で、ファイルは中断できません。trim された pack は Stream としてチャンク分割されますが、中断できません。trim された文字列は、UTF-8 のバイトで File のレイアウトを使います。](docs/img/dev-15-conduit-framing.ja-JP.svg)

<details>
<summary>その他の図</summary>

![任意のサイズのアーカイブが、一定のメモリでディスクからディスクへ移動します。AdHocAgent が生成されたコードを受信するときと同じです。送信側：各ファイルは、エントリごとに、ブロック単位でディスクから読み込まれます。固定のステージングバッファーを持つ SrcZip フローの Zstd ステージが、固定の送信バッファーへ移動中のブロックを圧縮します。ブロックは、長さを前に付けたチャンクとしてワイヤーに載り、0x0000 で終了します。受信側：固定の受信バッファー、逆 Zstd、再利用される 1 つの FileEntry（パスと Stream）。Stream のデータシンクである FileStream が、各エントリをディスクに書き込みます。両側の間にグラフがあります。各側が保持するメモリ（バッファーとコーデックのコンテキスト）は一定のままで、アーカイブのサイズは制限なく増加します。キャプション：FileEntry はパスと [S(0x5_000_000)] の Stream で、エントリごとに最大 80 MiB、エントリ数は最大 65 535 です。上限は両側でチェックされます。](docs/img/readme-archive-stream.ja-JP.svg)

![データからソケットまでの、AdHoc のストリーミングのレイヤー構成。pack のフィールド：ホスト、言語、pack、フィールドごとに具象または抽象。Stream と File のコンジット：上限は S(N) で設定。変換チェーン：フィールド、pack、または接続のシリアル化されたバイトをラップします。trim：1 つのエンドポイントのために、チェーンを 1 つの深さで切断します。接続：Connects 上のチェーンは 1 ホップをラップし、中継を伴う VirtuallyConnects は対話をエンドツーエンドで運びます。最下層：方向ごとに 1 つの再利用可能なソケットバッファー。サイズは、どのペイロードでも固定です。](docs/img/dev-15-streaming-layers.ja-JP.svg)

</details>

→ 上記：[本体全体ではなくストリーム](#streams-instead-of-whole-bodies) · 解決策：[R10](#r10-files-media-and-ota-updates-of-any-size-resumable) · [R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command) · MANUAL：[ストリーム](MANUAL.ja-JP.md#streams) · [サイズ上限 `[S(N)]`](MANUAL.ja-JP.md#the-size-cap-of-a-conduit---sn) · [Binary、File、Stream のどれを使うか](MANUAL.ja-JP.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes)

<a id="transform-chains-compression-and-encryption-as-attributes"></a>
### 変換チェーン：属性として書く圧縮と暗号化

チェーンは、バイトからバイトへのステージのリストで、データの流れの順に属性として書きます。`[Zstd, ChaCha20]` は圧縮してから暗号化し、受信器は逆のステージを逆の順序で実行します。対象は元の型を保ちます。

チェーンは、フィールド、pack、接続に付けられます。仮想接続にエンドツーエンドで付けることもできます。チェーンには、自分のステージを入れることもできます。チェーンを複数の場所で使う場合は、**フロー**として 1 回だけ名前を付けます：

```csharp
[Zstd(6), ChaCha20]
public class CipherAndFastCompress : StreamFlowAttribute { }   // フロー：チェーンに付ける 1 つの名前

class Orders {
    [CipherAndFastCompress] Order payload;   // 型は Order のまま：葉 → Zstd(6) → ChaCha20 → ワイヤー
}
```

保存データがフローに依存する場合、そのフローは形式です。フローを編集しないでください。その横に新しいフローを宣言します。既定で、AdHocAgent は、1024 バイトより長くなることのない pack から `[Zstd]` を削除します。

`[ChaCha20]` はデータを隠しますが、データを認証しません。接続に `[Noise]` を付けると、その接続は暗号化され認証されたトランスポートになります：Noise ハンドシェイクの後、すべてのレコードに ChaCha20-Poly1305 を使います。

![1 行の属性 [Zstd(6), ChaCha20] Order secured; の説明。Zstd(6) は圧縮で、データに近い側にあります。ChaCha20 は暗号で、ワイヤーに近い側にあります。送信の行：型付きの Order がシリアル化され、Zstd(6)、次に ChaCha20、次にチャンク分割のフレーミングを通って、ワイヤーに載ります。受信の行（右から左へ）：フレーム解除、逆 ChaCha20、逆 Zstd、解析を経て、再び型付きの Order になります。言語ごとのバッジは、同じチェーンが各言語向けに生成され、書くべきコーデックのコードがないことを示します。言語は C++、Rust、C#、Java、Go、Swift、C、Dart、Python、TypeScript です。フッター：Zstd は可逆です。ChaCha20 はバイトを隠しますが、改ざんを検出しません。1024 バイトより長くなることのない pack 上のチェーンは、Zstd ステージを自動的に失います。フィールド上のチェーンは、書いたとおりのままです。](docs/img/readme-chain-line.ja-JP.svg)

<details>
<summary>その他の図</summary>

![チェーンがバイトをラップできる 4 つの場所。フィールドまたは pack 上：ステージは、Host A から Host B へのストリーム内の 1 つの値をラップします。各物理 Connects 上：Device から Gateway、Gateway から Cloud がそれぞれ独自のチェーンを実行します。その結果、Gateway は両方の鍵を持ち、平文を見ます。VirtuallyConnects<Device, Cloud, Broker> 上：チェーンは 2 つのエンドポイントだけで実行され、中継の Broker は、schema も鍵も持たずに封印済みチャンクを転送します。[UDP] または Resumable の接続上：チェーンは pack ごとに適用され、その前に鍵 ID とシーケンスの平文 12 バイトが付きます。](docs/img/dev-16-chain-scope.ja-JP.svg)

</details>

→ 上記：[冒頭のショップ](#adhoc) · [読み取れないものを運ぶ中間層](#middle-tiers-that-carry-what-they-cannot-read) · 解決策：[R11](#r11-a-log-broker-that-compresses-once-and-fans-out) · MANUAL：[変換チェーン](MANUAL.ja-JP.md#transform-chains) · [組み込みステージが保証すること](MANUAL.ja-JP.md#what-the-built-in-stages-guarantee) · [暗号の鍵](MANUAL.ja-JP.md#keys-of-a-cipher)

<a id="trims-stores-that-keep-bytes-they-never-parse"></a>
### trim：解析しないバイトを保持するストア

trim は、接続の 1 つの区間でペイロードを生のバイトとして保持させます。ペイロードの終わりはフレーミングでわかるので、側はペイロードを解析せずにその終わりを見つけられます：

![trim は 1 つの区間を指定します。区間とは、1 つの接続上の 1 つの送信ホストです。ToStream が付いた区間 IfSendingFrom<Camera, CameraToRecorder> では、Camera は型付きの Snapshot を持ち、Recorder は生のバイトを持ちます。FromStream が付いた区間 IfSendingFrom<Recorder, RecorderToViewer> では、Recorder は生のバイトを持ち、Viewer は型付きの Snapshot を持ちます。逆方向の区間は指定されず、両端で型付きの Snapshot を運びます。すべての区間で同じバイトが送られます。Recorder は、一度も解析しないバイトを保存して再生します。trim された文字列は、切断区間では UTF-8 で送られます。](docs/img/dev-17-trim-legs.ja-JP.svg)

| trim | `E` が指す区間での動作 |
|:--|:--|
| `[ToStream<E>]` | 送信側は型付きの値をシリアル化し、受信側は生のバイトを受け取る |
| `[FromStream<E>]` | 送信側は生のバイト（ディスクやデータベースから）を渡し、受信側は型付きの値を受け取る |
| `[Stream<To, From>]` | 1 つの深さで両方：ストアが受信するものは、ストアが再生するものとバイト単位で同一 |

trim はチェーンのステージの間に書くことができます。この場合、trim はバイトをどの深さまでアンラップするかを示します。たとえば、ブローカーは、一度も解凍しない圧縮済みのバイトを保持できます。ストアには schema が不要で、ペイロードが変わってもストアを再ビルドする必要はありません。ワイヤー上のバイトは、すべての区間で同じです。

<details>
<summary>その他の図</summary>

![葉からワイヤーへ読む 3 つのチェーンについて、trim マーカーの位置がストアで実行するものを決めます。葉で切断 [Stream<To,From>, Zstd, ChaCha20]：ストアはシリアル化されたそのままの pack を保持し、逆 ChaCha20 と逆 Zstd を実行します。ストアは鍵と両方のステージを持ちます。ステージの間で切断 [Zstd, Stream<To,From>, ChaCha20]：ストアは圧縮済みの blob を保持し、逆 ChaCha20 だけを実行し、鍵を持ちます。ワイヤーで切断 [Zstd, ToStream<E>]（AdHoc 自身の Project.source）：ストアはワイヤー上のバイトを保持し、何も実行せず、何も持ちません。フッター：ほかのすべての区間はチェーン全体を実行します。バイトが再生される切断点の右側に、組み込みの ChaCha20 を置きます。](docs/img/dev-17-trim-depth.ja-JP.svg)

</details>

→ 解決策：[R1](#r1-object-storage-that-keeps-bytes-it-cannot-read) · [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) · MANUAL：[trim](MANUAL.ja-JP.md#trims) · [3 つの trim](MANUAL.ja-JP.md#the-three-trims-and-who-holds-what) · [深さが、ストアが実行すべきものを決める](MANUAL.ja-JP.md#the-depth-decides-what-the-store-must-run)

<a id="virtual-connections-and-relays-middle-tiers-that-cannot-read"></a>
### 仮想接続と中継：内容を読み取れない中間層

`VirtuallyConnects<L, R, PATH>` は、直接の接続を持たない 2 つのホストをつなぎます。2 つのホストは、直接の接続があるかのように pack、Actor、RPC を使います。そのバイトは、`PATH` 上の中継ホストを経由して、物理接続を通ります。

生成された **Relay** は、一定のメモリで、schema なしで各トンネルを転送します。エンドツーエンドのチェーンを使うと、Relay は鍵も持ちません。最大 `MaxTunnels` 個（既定で 256）のトンネルが 1 つの物理接続を共有し、ルートは AdHocAgent が見つけます。`[ChaCha20]` は、中継がデータを読むことを防ぎますが、データを変更することは防ぎません。

![ブラウザー内の TypeScript の Viewer と Java の Server が、破線の弧 VirtuallyConnects<Viewer, Server, Hub> でつながっています。両者は、配線されているかのように通信します：pack、Actor、状態マシン、RPC。物理区間 ViewerToHub と HubToServer は Hub を経由します。Hub の生成された Relay は、schema も鍵も持たず、メモリ領域を 1 つだけ持ちます。この領域は、64 バイトでも 1 GB でも同じです。両方の区間を封印済みチャンクが通ります。[Zstd(6), ChaCha20] は Viewer で実行され、その逆は Server で実行されます。Hub の下：フレームはワイヤー ID、tunnel_id、チャンクで、回線ごとに最大 256 のトンネルがあります。フッター：pack を変更しても、Hub を再ビルドする必要はありません。バックプレッシャーはエンドツーエンドで働きます。ABORT が終了させるのは 1 つのトンネルで、回線ではありません。ChaCha20 は、中継が読むことを防ぎますが、変更することは防ぎません。](docs/img/readme-virtual-connection.ja-JP.svg)

<details>
<summary>その他の図</summary>

![中間のホストのための判断カード。4 行あります。中継：バイトをルーティングし、決して読みません。schema も鍵も持たず、メモリ領域を 1 つだけ持ちます。方法：VirtuallyConnects<L, R, PATH> と生成された Relay。trim：ペイロードを保持し、後で再生します。選んだ深さでバイトを持ち、schema は持ちません。方法：ToStream、FromStream、Stream<To, From>。スマート中間層：1 つのストリームを検査、変換、フィルター、またはファンアウトします。schema、1 つのミラーバッファー、購読者ごとのスライサーを持ちます。方法：ストリーム API から自分で構築します。カスケード RPC：呼び出しに、さらに別の呼び出しで応答します。呼び出しごとに、応答側のコンテキストと呼び出し元のインスタンスを持ちます。方法：両方の接続で宣言した 1 つの RPC メソッド。](docs/img/readme-middle-roles.ja-JP.svg)

</details>

→ 上記：[仮想接続](#virtual-connections-through-hosts-that-cannot-read) · 解決策：[R6](#r6-a-gateway-that-never-needs-a-schema-update) · MANUAL：[仮想接続と中継](MANUAL.ja-JP.md#virtual-connections-and-relays) · [中間層の役割を選ぶ](MANUAL.ja-JP.md#choosing-what-the-middle-tier-does)

<a id="multiplexing-one-port-many-peers-many-generations"></a>
### 多重化：1 つのポート、多数のピア、多数の世代

`Multiplex<(C1, C2, ...)>` を使うと、ホストはその複数の接続を 1 つのポートで提供できます。すべてのソケットは 1 バイトで始まります：発信ホストの mux id です。これは、記述の番号テーブルがそのホストのために保持する番号です。このバイトのコストはソケットごとに 1 回だけで、pack ごとにかかることはありません。`[Noise]` では、このバイトは暗号化されません：ハンドシェイクの前に送られます。

マルチプレクサーを使うと、次のことができます：

- すべての種類のピアに対して、1 つのアドレス、1 つの証明書、1 つのファイアウォール規則
- 1 つのポートの背後に、デバイスの古い世代と新しい世代
- 接続をトンネルでプライベートなバックエンドへ送る公開エッジ

ポートを多重化するかどうかについて、両側の設定が一致している必要があります。多重化ポートは TCP または WebSocket です。ポートのすべてのホストを、マルチプレクサーを見るプロジェクトから生成します。他のホストを追加または削除しても、各ホストは自身の mux id を保ちます（[ホストの mux id](MANUAL.ja-JP.md#the-mux-id-of-a-host)）。

![4 つのピアホストが、1 つのポート 443 を通じて 1 つのホスト Fleet に発信します。ファームウェア 3.x の Vehicle とファームウェア 2.x の VehicleLegacy は、2 つの世代、2 つのホスト、2 つの接続です。Dashboard はオペレーターコンソールで、Service は診断ツールです。ポートの背後では、1 つの TCP/WebSocket サーバーがすべてのソケットを FleetPort に渡します。FleetPort は最初のバイト（発信ホストの mux id）を読み、そのソケットをプール済みの Telemetry、TelemetryLegacy、Console、Diagnostics のいずれかの接続に割り当てます。](docs/img/multiplex-one-port.ja-JP.svg)

<details>
<summary>その他の図</summary>

![1 つのホスト Fleet を 3 つの方法でデプロイした例。1 つ目：マルチプレクサーなしで、接続ごとにポートとサーバーインスタンスを 1 つずつ使います。2 つ目：多重化された 1 つのポート 443 で、FleetPort が最初のバイトを読み、Telemetry または Console を選択します。3 つ目：組み合わせで、公開の Vehicle と Dashboard がポート 443 を共有し、Service は Diagnostics 用にポート 8443 を保持します。Diagnostics に到達できるのはサービス LAN だけです。](docs/img/multiplex-shapes.ja-JP.svg)

![マルチプレクサーの中継の例。Browser と Admin は Edge のポート 443 に発信し、Edge 自身が提供する Console と AdminLink に到達します。Mobile は、Mobile と Backend の間の接続 Query のために、Mobile のバイトを付けて同じポートに発信します。Edge は、Backend への唯一の物理接続 EdgeBackend 上のトンネルで、Query のバイトを運びます。Backend に到達できるのは Edge だけです。](docs/img/dev-19-mux-relayed.ja-JP.svg)

</details>

→ 上記：[ルーティングのコストはソケットごとに 1 回](#routing-paid-once-per-socket) · 解決策：[R2](#r2-versioning-without-version-fields) · [R3](#r3-one-public-port-for-many-services) · [R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) · MANUAL：[多重化](MANUAL.ja-JP.md#multiplexing) · [多重化ポートの配線](MANUAL.ja-JP.md#wiring-a-multiplexed-port)

<a id="identity-numbers-instead-of-field-tags"></a>
### 識別：フィールドタグではなく番号

すべてのエンティティ（プロジェクト、ホスト、接続、Actor、状態、分岐、pack）は、AdHocAgent が最初に見つけたときに番号を受け取ります。AdHocAgent は、これらの番号をファイルの先頭にある 2 つの**番号テーブル**に保持します。

IDE で pack の名前を変更したり、ホストを移動したりできます。ワイヤー ID、多重化ポート上のホストのバイト、自分のコードを保持する region は変わりません。フィールドはその pack 内の位置で識別されるため、割り当てたり廃止したりするフィールドタグはありません。このため、同じ型の 2 つのフィールドを入れ替えると、別の pack になります。

- ✓ IDE の名前変更コマンドで名前を変更します。このコマンドは、テーブルの行にある参照の名前も変更します。
- ✗ 手で名前を変更します。この場合、次に AdHocAgent を実行すると、テーブルの行を修正するまで停止します。
- ✗ 番号や、分岐属性の後にある `/*Ā*/` などの短いマークを編集します。これらは AdHocAgent のものです。自分のものは、pack の番号の後にあるテキスト（その pack のタグ）だけです。分岐は、これらのタグで pack を選択できます。ホストの番号の後にある mux id も自分のものです：AdHocAgent はそれを 1 回だけ与え、決して変更しません（[ホストの mux id](MANUAL.ja-JP.md#the-mux-id-of-a-host)）。

![2 列の図。左の列は「番号付き - 識別」という題で、プロジェクト、ホスト、接続、Actor、状態、分岐、pack を並べています。それぞれに小さな番号バッジがあります。注記によると、これらの宣言の名前を変更しても、移動しても、並べ替えても、何も変わりません。バッジから、その番号がキーとなっている対象へ矢印が出ています。対象は、多重化ポート上のホストのバイト、生成ファイル内のカスタムコード region、pack のワイヤー ID です。右の列は「位置 - 順序」という題で、フィールド float lat と float lon を持つ pack PositionV2 を示しています。矢印は、同じ順序のワイヤー上のバイト列 id、lat、lon へ向かいます。2 つのフィールドを入れ替えると、バイト列は id、lon、lat になり、ワイヤー上では別の pack として示されます。](docs/img/dev-20-identity-vs-order.ja-JP.svg)

→ MANUAL：[番号テーブル](MANUAL.ja-JP.md#numbers-tables) · [テーブルによる同一性、pack 内の位置](MANUAL.ja-JP.md#identity-in-a-table-position-in-a-pack) · [番号テーブルの落とし穴](MANUAL.ja-JP.md#pitfalls-of-the-numbers-tables)

<a id="evolution-a-new-generation-is-a-new-host"></a>
### 進化：新しい世代は新しいホスト

AdHoc は、新しいバージョンを作るために pack をその場で変更することはしません。デプロイ済みで更新できない世代は**凍結**されています。次の世代は、独自の接続を持つ新しいホストで、凍結された世代の横に宣言します。マルチプレクサーは、両方を 1 つのポートに置きます。

バージョンフィールドもバージョン分岐もありません。ハンドラーは、接続、または共有ポートの最初のバイトによって、どの世代と通信しているかを知ります。世代を廃止するには、その世代を削除します。この方法は、列挙できるピアに適しています。オープンなエコシステムには適しません。

![1 つの記述の中の 2 列。左は凍結された世代です：mux id 1 のホスト VehicleLegacy、接続 TelemetryLegacy、pack PositionV2。錠前と「デプロイ済み、編集しない - ここを編集すると現場のデバイスに波及する」という注記があります。右は自由な世代です：mux id 2 のホスト Vehicle、接続 Telemetry、pack Position と Alarm。その注記は「自由に変更できる：フィールドの追加、型の変更、状態の追加」です。両方の接続は、バックエンドのホスト Fleet で終わります。そこでは、マルチプレクサー FleetPort を持つ 1 つのポートが各ソケットの最初のバイトを読み、ソケットを TelemetryLegacy または Telemetry に渡します。凍結された列を囲む破線の枠には、「AdHocAgent .cs~ の一覧に VehicleLegacy があってはならない」というラベルがあります。](docs/img/dev-21-generations.ja-JP.svg)

<details>
<summary>その他の図</summary>

![どの編集がワイヤー上の形式を変えるかを示す 2 列の図。その上の 1 行：ワイヤー上の pack は、ワイヤー ID と、宣言順のフィールドです。エンティティには番号があり、フィールドには位置があります。左（緑）：ワイヤー上の形式は変わらず、古いピアと新しいピアは引き続き互いを理解できます。該当する編集：IDE で pack、ホスト、接続、Actor、状態の名前を変更する。型と位置を保ったままフィールドの名前を変更する。ファイル内の宣言を並べ替える。コメントを編集する（どのホストにも波及しない）。カスタム属性を変更する（コード内の定数になる）。ホストに言語を追加する。プリミティブ型のフィールドを文字列の後ろへ移動する（両方のシーケンスは変わらない）。右（オレンジ）：ワイヤー上の形式が変わるため、両端を再生成して一緒にデプロイします。該当する編集：任意の位置でフィールドを追加または削除する。フィールドの型、範囲、エンコードを変更する。lat と lon のような、1 つのシーケンスの 2 つのフィールドを入れ替える。この 3 つの編集はそれぞれ別の pack を作ります。pack の変換チェーンを変更する：別のバイト。分岐が pack の送信を始める、または送信をやめる：別のワイヤー ID。列挙型または定数セットを変更する：別の値。接続の状態または分岐を変更する：別の流れ。下部の青い帯：AdHocAgent .\FleetProtocol.cs~ は、何かを生成する前に、編集が波及するすべてのホストを一覧にします。錠前の横：凍結された世代が一覧にあってはなりません。](docs/img/readme-edit-impact.ja-JP.svg)

</details>

→ 解決策：[R2](#r2-versioning-without-version-fields) · MANUAL：[プロトコルの進化](MANUAL.ja-JP.md#evolving-a-protocol) · [ワイヤーを変えるものと変えないもの](MANUAL.ja-JP.md#what-changes-the-wire-and-what-does-not) · [新しい世代は新しいホスト](MANUAL.ja-JP.md#a-new-generation-is-a-new-host)

<a id="impact-report-which-hosts-an-edit-reaches"></a>
### 影響レポート：編集が波及するホスト

`AdHocAgent .\MyProtocol.cs~` は、記述をその前のバージョンと比較します。既定で、前のバージョンは、最後のデプロイが保存したものです。このコマンドは、どのホストを更新する必要があるか、その理由は何かを示す HTML ページを 1 つ書き出します。名前の変更は番号テーブルを通じて見つけます。このコマンドは自分のマシンで実行され、アップロードも揮発性 UUID も不要です。

このページには、同じ回答を 1 行の JSON にしたものも含まれます。その結果、編集が凍結された世代に影響する場合に、パイプラインでビルドを失敗させることができます：

![左から右への流れ。記述のボックスが 2 つあります。1 つ目は「現在：FleetProtocol.cs とそのインポート」です。2 つ目は「前回：ファイル、フォルダー、または内容が異なる最新のデプロイのバックアップの .description フォルダー」です。両方が 1 つのボックスに入ります：「AdHocAgent .cs~：.cs タスクのパーサー、ローカル、アップロードなし、どちらのファイルも書き込まない、UUID 不要」。そこから 2 つの出力が出ます。コンソールのボックスには「have to be updated (3): Fleet, Vehicle, VehicleLegacy」と表示されます。ページのボックス「FleetProtocol.changes.html」には、update、new、removed、not reached というラベルの 4 つのタイルと、折りたたまれたセクションがあります。ページのボックスの下部には隠れた帯があり、「script id adhoc-impact：1 行の JSON」というラベルが付いています。そこから矢印が「CI スクリプト：jq / ConvertFrom-Json - 凍結されたホストが update または removed にあれば失敗させる」というボックスへ向かいます。](docs/img/dev-21-impact-report.ja-JP.svg)

```shell
AdHocAgent ./FleetProtocol.cs~ > impact.log    # リダイレクト：ブラウザーは開かない
grep -o '<script type="application/json" id="adhoc-impact">.*</script>' FleetProtocol.changes.html \
  | sed 's/<[^>]*>//g' > impact.json
jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json \
  || { echo "the frozen generation VehicleLegacy is reached"; exit 1; }
```

→ MANUAL：[.cs~ の影響レポート](MANUAL.ja-JP.md#the-cs-impact-report) · [パイプラインで凍結された世代を守る](MANUAL.ja-JP.md#guarding-a-frozen-generation-in-a-pipeline)

<a id="reuse-extend-import-modify"></a>
### 再利用：拡張、インポート、変更

記述は、別の記述をコピーせずに、その記述を基底として使えます。基底には、pack の共有ライブラリ、ベンダーのプロトコル、自分のサービスの公開プロトコルを使えます：

![ライブラリプロジェクトと、それを拡張するプロジェクト。下部には、Library.cs の interface Library があります。これは他者の記述で、その宣言は編集しません。ホスト Server（番号 0）と Client（番号 1）、接続 Link を持ちます。pack は Hello（id 0）、Stamp（id 1）、Info（id 2）、Zstd が付いた Trace です。太い青い矢印が上へ向かい、「拡張：すべてが入ってくる」（ホスト、接続、pack、列挙型、その番号とワイヤー ID）というラベルが付いています。矢印は、自分のものとして描かれた MyProject.cs の interface MyProject : Library へ向かいます。MyProject には、自身のプロジェクトで番号 0 の新しいホスト Metrics と、id 2 の新しい pack Sample があります。さらに、Server から Metrics への新しい接続 ServerToMetrics と、2 つのモディファイアーがあります。モディファイアーは、hops を削除する TraceCut : Modify<Trace> と、Zstd(9) を付ける TraceChain : Modify<Trace> です。「Modify<> はその場で編集する」というラベルの破線の矢印が、2 つのモディファイアーから右の、生成されたとおりの合成プロジェクトへ向かいます。合成プロジェクトは、ホスト Server、Client、Metrics と、接続 Link、ServerToMetrics を持ちます。pack は Hello 0、Stamp 1、Info 2、Sample 2 で、新しいものは緑です。Trace にはフィールド origin だけがあり、hops は取り消し線で消されています。Trace は、Library の Client と Server も含め、すべてのホストで Zstd(9) で圧縮されます。その下：フィールドはマージされ、属性は置き換えられ、最上位のレイヤーが優先されます。AdHocAgent は、Zstd から Zstd(9) への置き換えなど、すべての置き換えをログに出力します。下部に沿って 3 つのバッジがあります。「: Library」はプロジェクト全体を拡張します。「_<X>」は 1 つの接続をインポートするか、列挙型または定数セットをブロードキャストします。「Modify<T>」は、インポートした pack、列挙型、定数セット、またはホストを編集します。](docs/img/readme-reuse.ja-JP.svg)

| 仕組み | 宣言方法 | 動作 |
|:--|:--|:--|
| プロジェクトを**拡張**する | `interface MyProject : Library` | `Library` と、`Library` が拡張するプロジェクトのすべてのホスト、接続、マルチプレクサー、pack、列挙型、定数セットを取り入れる |
| 1 つの宣言を**インポート**する | プロジェクトの基底リスト内の `_<...>` | 1 つの接続を追加する、または列挙型や定数セットをすべてのホストにブロードキャストする |
| インポートした宣言を**変更**する | `class M : Modify<Target> { }` | pack のフィールドを編集し、属性を置き換える<br>列挙型または定数セットのメンバーを削除する<br>ホストに言語を追加する<br>接続に Actor と状態を追加する |

インポートしたホストと pack は、番号とワイヤー ID を保ちます。自分のプロジェクトは、自身のホストに 0 から番号を付けます。自分の pack は、出会うインポート済み pack より上で、空いている最も小さいワイヤー ID を受け取ります。AdHoc 自身のジェネレーターサービスも、この方法で [`AdhocProtocol.cs`](AdhocProtocol.cs) を拡張しています。

→ MANUAL：[記述の再利用](MANUAL.ja-JP.md#reusing-descriptions) · [プロジェクトの拡張](MANUAL.ja-JP.md#extending-a-project) · [インポートした宣言を変更する：`Modify<>`](MANUAL.ja-JP.md#modifying-imported-declarations-modify)

<a id="adhocagent-one-command-line-tool-for-every-task"></a>
### AdHocAgent：あらゆるタスクのための 1 つのコマンドラインツール

![AdHocAgent の最初の引数がタスクを選択します。左側のターミナルの列には 6 つのコマンドラインがあり、それぞれから結果へ矢印が出ています。引数なしの AdHocAgent は、ヘルプを表示し、テンプレート MyProtocolDescription.cs を書き出します。揮発性 UUID を続けた AdHocAgent は、PersonalVolatileUUID を AdHocAgent.toml に保存します。青で描かれた AdHocAgent .\MyProtocol.cs は、記述をローカルでチェックしてアップロードし、コードは受信フォルダーに届いてデプロイされます。AdHocAgent .\MyProtocol.cs~ は、影響レポート MyProtocol.changes.html と、スクリプト用の JSON を書き出します。AdHocAgent .\MyProtocol.md は、ルートを編集した後に受信フォルダーを再びデプロイします。AdHocAgent .\MyProtocol.cs? は、localhost:4321 の対話型の図である AdHoc Observer を起動します。.cs 以外のすべての結果には、緑の「ローカル」バッジがあります。破線の境界が「自分のマシン」と「ネットワーク」を分けています。境界を越える線は、.cs の結果と黄色のボックス（クラウドサービスであるジェネレーター）をつなぐ線だけです。記述が出ていき、生成されたコードが戻ってきます。この境界を越えるのは .cs タスクだけで、ローカルチェックの後に越えます。下部の注記：AdHocAgent MyProtocol.cs は、フォルダー付きでもフォルダーなしでもファイル名を受け付けます。AdHocAgent は UUID をその形式で識別し、ファイルがなければ報告します。小さな注記：CI で ADHOC_PARSE_ONLY=1 を使うと、アップロードせずにプルリクエストをチェックします。](docs/img/readme-agent-tasks.ja-JP.svg)

| コマンド | タスク | 自分のマシンの外に出るもの |
|:--|:--|:--|
| `AdHocAgent` | ヘルプを表示し、テンプレート `MyProtocolDescription.cs` を書き出す | - |
| `AdHocAgent <your-volatile-uuid>` | 個人用の揮発性 UUID を `AdHocAgent.toml` に保存する | - |
| `AdHocAgent .\MyProtocol.cs` | 記述をチェックしてアップロードし、生成されたコードを受信してデプロイする | ローカルチェックに合格した後の**記述** |
| `AdHocAgent .\MyProtocol.cs~` | [影響レポート](#impact-report-which-hosts-an-edit-reaches) | - |
| `AdHocAgent .\MyProtocol.md` | ルートを変更した後、受信したコードを再びデプロイする | - |
| `AdHocAgent .\MyProtocol.cs?` | [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | - |

パイプラインでは、`ADHOC_PARSE_ONLY=1` は記述をチェックし、アップロードしません。`NO_COLOR` は出力から色を取り除きます。

→ 上記：[入門](#getting-started) · MANUAL：[AdHocAgent](MANUAL.ja-JP.md#adhocagent) · [パイプラインで AdHocAgent を実行する](MANUAL.ja-JP.md#running-adhocagent-in-a-pipeline) · [UUID](MANUAL.ja-JP.md#uuid)

<a id="deployment-routes-smart-merge-backups"></a>
### デプロイ：ルート、スマートマージ、バックアップ

生成のたびに、AdHocAgent は、デプロイ指示ファイルの指定どおりに受信したコードをデプロイします。AdHocAgent はこの Markdown ファイルを 1 回だけ書き出し、その後は自分で編集します：

- 各ホストの行の末尾にルートを書きます。
- 使わないホストに `⛔` を付けます。

自分のコードは生成ファイルの**挿入ポイント**にあり、**スマートマージ**が自分のコードを新しいバージョンごとに移します。region が消えた場合、デプロイは何かを書き込む前に停止します。デプロイがファイルを上書きまたは削除する前に、AdHocAgent はそのファイルのバックアップを復元スクリプトとともに作成します。

![再生成のループ。時計回りに、番号付きの 5 つのステーションがあります。1：自分の記述 MyProtocol.cs を編集します。2：AdHocAgent .\MyProtocol.cs~ が、編集の波及するホストをローカルで示します。3：AdHocAgent .\MyProtocol.cs がチェックしてアップロードし、ジェネレーターが生成します。4：デプロイ：MyProtocol.md のルート、フォーマッターなどの処理ステップ、自分のファイルへのスマートマージ、バックアップと復元スクリプト。5：自分のプロジェクト（gen、lib、自分のコード）をビルドして実行し、編集に戻ります。ループの中央には、生成ファイルの 1 つの挿入ポイントがあります。そこには #region> Actor、自分のコード、そしてエンティティの番号 Āÿÿ と .Actor が続く #endregion> が示されています。そのラベルによると、エンティティの番号がキーなので、挿入ポイントは再生成と名前の変更の後も残ります。編集された生成ブロックは保持され、ジェネレーターがそのブロックを変更した場合は todo の注記が付きます。破線が挿入ポイントからスマートマージのステップへ向かいます。デプロイのステーションの下の赤い吹き出し：自分のコードを含む region が新しいファイルからなくなっています。デプロイは書き込む前に停止し、「Remove it and go on? (y/N)」と尋ねます。紫の吹き出しはバックアップのステップにつながっています：バックアップフォルダー MyProtocol_5 には、restore.bat、restore.ps1、restore.sh と、元の記述である .description があります。色の凡例：自分のもの、ローカルチェック、ジェネレーター、デプロイ、バックアップ、停止時の確認。](docs/img/readme-regenerate-loop.ja-JP.svg)

> [!WARNING]
> 各ホストのルートは、生成されたコードだけを置くフォルダー（たとえば、ソースの横の `protocol` フォルダー）に設定します。ホストのルートをプロジェクトのルートフォルダーに設定しないでください。デプロイ先のフォルダーはジェネレーターのものです。以前のデプロイがこのフォルダーに書き込んだファイルを今回のデプロイが書き込まない場合、AdHocAgent はそのファイルをバックアップしてから削除します。最初のデプロイでは、これはフォルダー内の各ファイルに適用されます。

<details>
<summary>スマートマージによる挿入ポイントの各ブロックの扱い</summary>

![デプロイの前後での 1 つの挿入ポイント。3 列：受信したバージョン、変更前の自分のファイル、変更後の自分のファイル。手を加えていない生成ブロックは、ジェネレーターからの新しいバージョンに置き換えられます。自分が編集したブロックは保持され、そのタグに鉛筆のマークが付きます。さらに、ジェネレーターからの新しいバージョンを含む todo の注記が付きます。自分が削除したブロックは、自分の最後のブロックの後に戻ってきます。ジェネレーターが削除し、自分のコードを含むブロックは、コメントアウトされて todo の注記の下に残ります。ブロックの間にある自分の行は、変更されずにそのまま残ります。下部：ID が受信ファイルからなくなった region は、孤立したコードの確認「Remove it and go on? (y/N)」につながります。](docs/img/dev-25-smart-merge.ja-JP.svg)

</details>

→ MANUAL：[デプロイとスマートマージ](MANUAL.ja-JP.md#deployment-and-smart-merge) · [スマートマージ](MANUAL.ja-JP.md#smart-merge) · [挿入ポイント](MANUAL.ja-JP.md#injection-points) · [自動バックアップと復元](MANUAL.ja-JP.md#automated-backups-and-restoration)

<a id="adhoc-observer-the-description-as-live-diagrams"></a>
### AdHoc Observer：記述をライブの図で見る

`AdHocAgent .\MyProtocol.cs?` は、ブラウザーの `http://localhost:4321/` に、記述を対話型の図として描画します。図には次のものが表示されます：

- ホストとホスト間の接続
- すべての pack のフィールド
- すべての接続の状態マシン

図は編集に追従し、宣言の位置で IDE を開き、エンティティの名前を変更してもレイアウトを保ちます。Observer は自分のマシンで動作します：何もアップロードせず、揮発性 UUID も不要です。完全なガイドは [OBSERVER.md](OBSERVER.md) です。

![動作中の AdHoc Observer。左側には、記述ファイル MyProtocol.cs とそのインポート、そしてコマンド AdHocAgent .\MyProtocol.cs? があり、コマンドには 3 つの緑のバッジ（ローカル、アップロードなし、UUID 不要）があります。その下の注記：ブラウザーは、解析されたモデル（ジェネレーターが受け取るものと同じ Project pack）を受信します。「WebSocket - AdHoc の pack」というラベルの青い両方向矢印が、コマンドと localhost:4321 のブラウザーウィンドウをつないでいます。ファイルからブラウザーへのオレンジの矢印には「保存 → 再描画」、ファイルへ戻る青い矢印には「IDE で開く」と書かれています。ウィンドウ内には、検索フィールド、ホスト、pack、接続の折りたたみ可能なツリー、Save Diagram ボタンを持つサイドバーがあります。キャンバスには、C# で生成されたホスト Vehicle と VehicleLegacy、Java で生成された Fleet が、pack を一覧にしたボックスとして表示されています。接続 Telemetry と TelemetryLegacy がそれらをつないでいます。ポップアップ「接続を右クリック：その状態マシン」は、「l: Position, Alarm」というラベルのループを持つ状態 Start を示しています。ポップアップ「pack を左クリック：そのフィールド」は、Position：double lat、double lon、float speed を一覧にしています。さらに、黄色のステッカー「背景をダブルクリック」があります。下部に 3 つの吹き出しがあります。1 つ目：ファイルを保存すると、図が追従します。ページが要求し、AdHocAgent がファイルを再び読み込み、ページが解析エラーを表示します。2 つ目：ソースへジャンプします。IDE が行と文字の位置で開きます。これは show_code_exe と show_code_args で設定します。3 つ目（フォルダーのアイコン付き）：出力フォルダーは、エンティティの番号をキーとしてレイアウトとステッカーを保持するため、名前を変更してもレイアウトが保たれます。](docs/img/readme-observer.ja-JP.svg)

<details>
<summary>AdHoc Observer のスクリーンショット</summary>

![localhost:4321 のブラウザーに表示された AdHoc Observer のスクリーンショット。最小限の記述を示しています：TypeScript で生成されたホスト Server と Java で生成されたホスト Client が、Channel という名前の接続でつながったボックスとして描かれています。各ホストには、pack PacketToClient、PacketToServer、SharedPack が一覧にされています。矢印は、そのホストが pack を送信するか、受信するか、その両方かを示し、「transmittable」、「receivable」、「transmittable and receivable」と注記されています。右側のペインには pack が一覧にされています。](https://github.com/AdHoc-Protocol/AdHoc-protocol/assets/29354319/acc420a1-b2bf-4579-9ee6-5336ad155d4f)

</details>

<a id="roles-and-rights-who-may-use-a-pack-an-actor-an-rpc"></a>
### ロールと権限：pack、Actor、RPC を使えるのは誰か

ロールファミリーは `[Role]` 列挙型です：

- `Editor = Viewer` は `Viewer` より上位です。
- `Auditor = Viewer - Editor` は、`Editor` と同時に付与されることはありません。
- `Writers = Editor | Admin` は名前付きセットです。

権限は 2 か所に書きます：

- ロールに：`[Can<Pack Set>]`
- 権限が保護する対象に：pack、Pack Set、Actor、または RPC メソッドに付ける `[Role(Staff.Editor)]`

AdHocAgent は、権限マトリックスを番号テーブルに書き込みます。生成されたコードは、pack を解析する前と送信する前に、1 回の AND で pack をチェックします。拒否はすべて障害ハンドラーに送られます：

- ロールが許可しない pack を受信すると、接続がリセットされます。
- ロールが許可しない送信は行われず、`send` は false を返します。

別の記述を拡張する記述は、`[Modify<Staff>]` でロールを編集します。各ホストは、挿入ポイントで任意のチェックをオーバーライドできます。

→ 解決策：[R23](#r23-roles-and-rights-who-may-use-what-on-one-host) · MANUAL：[ロールと権限](MANUAL.ja-JP.md#roles-and-rights)

<a id="network-configurations-every-way-in-chosen-per-connection"></a>
### ネットワーク構成：接続ごとに選ぶ、あらゆる入口

接続は、次のものの上で動作できます：

- **トランスポート：** TCP、WebSocket、UDP。
- **暗号化：**
  - クライアントとサーバーでの TLS 1.3
  - ピアの鍵を証明する Noise NK、IK、XX、KK
  - 単独で封印され署名された pack

  TLS、WebSocket のフレーム、Noise は、データをコピーせずに、ソケットバッファー上でその場で動作します。
- そのいずれの下でも使える **Multiplex**。

自分のものでない側には TLS を使います。この場合、証明機関がサーバーを確認します。両端とも自分のもので、鍵がクライアントと一緒に配布される場合は、Noise を使います。Noise には証明書が不要で、接続の開始時に取り決めるものは何もありません。

サーバーは、接続元のアドレスによって、接続ごとに選択します。その結果、1 つのポートで、TLS を使う直接のクライアントと、TLS を自身で終端した CDN の両方に対応できます。[R24](#r24-one-server-reached-through-cloudflare-and-directly) に、その 3 行を示します。これらの構成は、すべての言語で同じで、ワイヤー上でも同じです。暗号化しないホストは、暗号化のコストを一切払いません。

→ 解決策：[R24](#r24-one-server-reached-through-cloudflare-and-directly) · MANUAL：[ネットワーク構成](MANUAL.ja-JP.md#network-configurations)

<a id="when-adhoc-is-not-the-right-tool"></a>
## AdHoc が適さない場合

AdHoc は、既知のピアを持つシステムのためのものです。そのピアは自分でデプロイし、列挙できます。そして、バイトとバッファーの 1 つ 1 つのコストが重要です。それ以外のシステムでは、単純なテキストのリクエスト/レスポンス設計のほうが適していることがよくあります。これを早く知れば、時間を節約できます。

![AdHoc が適する場面を示す、横に並んだ 2 枚のカード。左のカードは「AdHoc が適する」で、チェックマークが付いています。項目：自分でデプロイし、列挙できるピア（サービス、デバイス、アプリ、コンソール）。バイトと CPU が重要な高いメッセージレート。大きなペイロードまたはライブのペイロード（ファイル、メディア、ストリーム）。両側からのプッシュを伴う、フェーズのある対話。データを読んではならないが、schema なしでデータをルーティングまたは保存する中間層。複数の言語（C++、Rust、C#、Java、Go、TypeScript、Swift、C、Dart、Python）で使う 1 つのプロトコル。右のカードは「テキストのリクエスト/レスポンスのほうが適する」で、ページのアイコンが付いています。項目：決して会うことのないクライアントを持つ、オープンな公開 API。世代に制限がなく、いつまでも独立して変わり続けるピア。人が目で読むトラフィック、または汎用の仲介者が解析するトラフィック。バイトが重要でない、まれで小さな呼び出し。2 枚のカードの下の帯：AdHoc は世代を別々のホストとして保持します。これは、既知のピアの集団には適切ですが、制限のないエコシステムには適切ではありません。](docs/img/readme-fit.ja-JP.svg)

<a id="where-adhoc-does-not-fit"></a>
### AdHoc が合わない場面

- **オープンなエコシステム。** AdHoc は pack をその場で変更しません：どの位置にフィールドを追加しても、別の pack になります。AdHoc は、凍結された世代を別のホストとして保持します。これは、出荷したデバイスや、自分が管理するクライアントには有効です。決して会うことのないクライアントを持ち、世代に制限のない公開 API には有効ではありません。
- **目で読むトラフィック。** ワイヤー上の pack は、その ID と、位置で並んだフィールドで構成されます。名前もタグもなく、前に長さも付きません。記述がなければ、キャプチャーしたパケットには意味がなく、汎用のプロキシはその中身を調べられません。
- **まれで小さな呼び出し。** 1 分間に数回の小さな呼び出ししか行わないシステムもあります。そのようなシステムでは、バイト、メモリ、解析時間の削減量が小さすぎて、記述、ジェネレーター、生成されたコードのコストに見合いません。

<a id="limits-of-adhoc-today"></a>
### AdHoc の現在の制限

| 制限 | 自分にとっての意味 |
|:--|:--|
| **TypeScript は発信のみ** | TypeScript ホスト（たとえば、ブラウザーのダッシュボード）にはサーバー側も UDP トランスポートもないため、常に自分から接続を開きます。<br>ほかの言語には、待ち受けポートと UDP があります（Dart の UDP は `dart:io` 上だけです）。 |
| **ジェネレーターはクラウドサービス** | コードを生成するには、ネットワーク接続と個人用の揮発性 UUID が必要です。<br>次の操作は自分のコンピューターで実行されます：記述のチェック（`ADHOC_PARSE_ONLY=1`）、影響レポート、再デプロイ。<br>申請に応じて、同じジェネレーターを自分のネットワーク内のデバイスとして使うこともできます。 |
| **フィールドの順序がワイヤー形式** | 同じ型の 2 つのフィールドの順序を変えたり、フィールドを追加したりすると、プロトコルが変わります。その場合、pack の両端を再生成し、一緒にデプロイする必要があります。 |
| **`[ChaCha20]` は隠すが、認証しない** | 暗号文が変更されても、受信側はそれを検出しません。<br>暗号化されたトランスポートは各レコードを認証しますが、それは物理接続ごとに別々に行われます。その結果、中継を通るエンドツーエンドの暗号は、中継がデータを読むことを防ぎますが、データを変更することは防ぎません。<br>完全性が必要な場合は、接続に `[Noise]` を書きます。中継を通るトンネルの場合は、仮想接続に書きます。自分の MAC ステージでもかまいません。 |
| **配信保証にはコストがある** | 送信側は、受信側が確認するまで、配信保証付き pack ごとにコピーを保持します：最初はメモリに、次にディスクに保持し、上限は既定で 100 MB です。<br>保証が続くのは、送信側のセッションが続く間だけです。送信側がクラッシュしてジャーナルを失った場合、受信側は再同期する必要があります。 |
| **ハンドラーはブロックしてはならない** | ハンドラーは受信ループと送信ループで実行されます。ブロックするハンドラーは、その方向全体を止め、そのスレッドを共有するほかの接続も止めます。時間のかかる処理は別のスレッドに渡します。 |
| **中継は決して読まない** | 生成された中継は、読めないバイトを転送します。内容を計測、フィルター、またはトランスコードする必要がある中間ホストは、自分のコードでストリームを消費する必要があります。AdHoc はそのようなホストを生成しません。 |
| **オペレーティングシステムがなければ組み込みステージはない** | `[Zstd]`、`[ChaCha20]`、`[Envelope]`、`[Noise]` は、ランタイムがオペレーティングシステムを通じて読み込むネイティブライブラリを使います。オペレーティングシステムのないマイクロコントローラー上のホストでは、これらを使えません。<br>そのようなホストでは、自分のコードがトランスポートを提供します。Rust と C++ では、メモリアロケーターも提供します。クロックが必要なのは、タイムアウトと期限のためだけです。 |

バイナリの pack とテキストのペイロードの長所と短所については、[HTTP ではなくバイナリプロトコルを使う理由](#why-a-binary-protocol-not-http)を参照してください。

→ MANUAL：[世代を分けることが適する場合](MANUAL.ja-JP.md#when-separate-generations-fit) · [AdHoc のターゲット言語](MANUAL.ja-JP.md#target-languages-of-adhoc) · [UDP 接続](MANUAL.ja-JP.md#udp-connections) · [フィールドの順序はワイヤー形式の一部](MANUAL.ja-JP.md#the-order-of-fields-is-part-of-the-wire-format) · [組み込みステージ：Zstd、ChaCha20、Envelope、Noise](MANUAL.ja-JP.md#built-in-stages---zstd-chacha20-envelope-and-noise) · [配信保証](MANUAL.ja-JP.md#guaranteed-delivery) · [スレッド：受信ループと送信ループ](MANUAL.ja-JP.md#threads-the-receive-loop-and-the-transmit-loop) · [中間層の役割を選ぶ](MANUAL.ja-JP.md#choosing-what-the-middle-tier-does)

<a id="learn-more"></a>
## 詳細情報

<a id="manualmd-part-by-part"></a>
### MANUAL.md の各部

[MANUAL.md](MANUAL.ja-JP.md) は、開発者向けの完全なマニュアルです。次のことを説明しています：

- 記述の書き方
- ジェネレーターが記述から作るもの
- 生成されたコードの実行時の動作

このマニュアルは、このページと同じモデルとパイプラインを使います。

![MANUAL.md の地図。上部はパイプラインで、左から右へ 6 つのボックスが並んでいます：記述、AdHocAgent、ジェネレーター、ホストごとのコード、デプロイ、ランタイム。各ボックスには、それを説明する章の番号があります。記述：2 と 22。AdHocAgent：23。ジェネレーター：1 と 23。ホストごとのコード：9。デプロイ：24。ランタイム：1、12、26。その下はモデルで、プロジェクトからバイトまでの帯の積み重ねです。各帯にはその章があります。プロジェクト：2 記述ファイル、19 番号テーブル、20 進化、21 再利用。ホスト：9 ホスト、言語。接続：10 接続、13 セッションと UDP、17 仮想接続、18 多重化。Actor、状態、分岐：11 Actor、状態、分岐、12 Actor の種類、25 ロールと権限。pack：3 pack、7 pack の組み立て、8 Pack Set、16 trim。フィールド：4 フィールドと型、5 定数と列挙型。バイト：6 値からバイトへ、14 ストリーム、15 変換チェーン、27 暗号化。右側には「ここから始める」というパネルがあります。そこには、1 AdHoc のしくみ、別のガイドである入門への矢印、その次に必要な部が示されています。リファレンスとして、22 属性（カタログ）、1 AdHoc 用語集、23 AdHocAgent のすべてのオプションが示されています。](docs/img/readme-manual-map.ja-JP.svg)

| 部 | 章 | 読む目的 |
|:--|:--|:--|
| **I. 導入** | [AdHoc のしくみ](MANUAL.ja-JP.md#how-adhoc-works) · [入門](GETTING_STARTED.ja-JP.md) · [記述ファイル](MANUAL.ja-JP.md#the-description-file) | パイプライン、モデル、方向ごとに 1 つのバッファーを持つランタイム、最初の実行、[用語集](MANUAL.ja-JP.md#glossary-of-adhoc-terms) |
| **II. データ** | [pack](MANUAL.ja-JP.md#packs) · [フィールドと型](MANUAL.ja-JP.md#fields-and-types) · [定数と列挙型](MANUAL.ja-JP.md#constants-and-enums) · [値がバイトになるしくみ](MANUAL.ja-JP.md#how-values-become-bytes) | pack が運べるもの、ワイヤー上の正確なバイト |
| **III. データの組み立て** | [pack から pack を組み立てる](MANUAL.ja-JP.md#building-packs-from-packs) · [Pack Set](MANUAL.ja-JP.md#pack-sets) | 共有フィールド、ヘッダー、名前、タグ、スコープによる pack の選択 |
| **IV. ホスト** | [ホスト、言語、生成されたコード](MANUAL.ja-JP.md#hosts-languages-generated-code) | 言語、生成されたオブジェクトまたは自分の構造体 |
| **V. 対話** | [接続](MANUAL.ja-JP.md#connections) · [Actor、状態、分岐](MANUAL.ja-JP.md#actors-states-branches) · [Actor の種類と実行時の Actor](MANUAL.ja-JP.md#actor-kinds-and-the-actor-at-runtime) | 状態マシン、RPC、タイマー、グループ、スレッド |
| **VI. 配信とトランスポート** | [セッション、配信保証、UDP](MANUAL.ja-JP.md#sessions-guaranteed-delivery-udp) · [ストリーム](MANUAL.ja-JP.md#streams) · [変換チェーン](MANUAL.ja-JP.md#transform-chains) · [trim](MANUAL.ja-JP.md#trims) · [仮想接続と中継](MANUAL.ja-JP.md#virtual-connections-and-relays) · [多重化](MANUAL.ja-JP.md#multiplexing) | 失われたソケットをまたぐ配信、任意のサイズのペイロード、圧縮と暗号化、ストア、中継、共有ポート |
| **VII. 識別、進化、再利用** | [番号テーブル](MANUAL.ja-JP.md#numbers-tables) · [プロトコルの進化](MANUAL.ja-JP.md#evolving-a-protocol) · [記述の再利用](MANUAL.ja-JP.md#reusing-descriptions) | 識別、世代、影響レポート、プロジェクトの拡張 |
| **VIII. リファレンスとツール** | [属性](MANUAL.ja-JP.md#attributes) · [AdHocAgent](MANUAL.ja-JP.md#adhocagent) · [デプロイとスマートマージ](MANUAL.ja-JP.md#deployment-and-smart-merge) | すべての属性、すべてのコマンドとオプション、デプロイ |
| **IX. アクセス制御** | [ロールと権限](MANUAL.ja-JP.md#roles-and-rights) | ロール、その権限、モディファイアー、権限マトリックス、生成されたチェック |
| **X. ネットワーク** | [ネットワーク構成](MANUAL.ja-JP.md#network-configurations) · [暗号化と認証](MANUAL.ja-JP.md#encryption-and-authentication) | トランスポート、接続の設定、暗号化と認証 |

**AI.md（AI アシスタント向け）。** [AI.md](AI.md) には、MANUAL.md の事実が AI モデル向けの簡潔な形でまとめられています。AdHoc で AI アシスタントを使う場合は、AI.md を読むようにアシスタントに指示します。AI.md の索引により、アシスタントは必要なセクションだけを読めます。

<a id="code-releases-and-forums"></a>
### コード、リリース、フォーラム

- [`AdhocProtocol.cs`](AdhocProtocol.cs)：AdHoc の記述として書かれた、AdHoc 自身のプロトコルです。AdHocAgent からジェネレーターへの接続と、AdHocAgent のほかの接続が含まれています。読むことのできる、実際の完全な記述です。
- [`src/Meta.cs`](src/Meta.cs)：記述の語彙です。使用できるすべてのインターフェイスと属性が含まれています。
- [リリース](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)：AdHocAgent のダウンロード
- [Sign-Up Discussion](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up)：ここで個人用の揮発性 UUID を取得します。
- [AdHoc プロトコルへのコンバーター](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol)：ほかの言語の schema を AdHoc の記述に変換します。完全な一覧は[入門](#start-from-a-schema-you-already-have)にあります。
- 質問とアイデアのためのフォーラム：[AdHocAgent と全般](https://github.com/AdHoc-Protocol/AdHoc-protocol/discussions) · [TypeScript ジェネレーター](https://github.com/AdHoc-Protocol/InTS/discussions) · [Java ジェネレーター](https://github.com/AdHoc-Protocol/InJAVA/discussions) · [C# ジェネレーター](https://github.com/AdHoc-Protocol/InCS/discussions)
