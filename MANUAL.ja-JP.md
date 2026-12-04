[English](MANUAL.md) | [简体中文](MANUAL.zh-CN.md) | 日本語 | [한국어](MANUAL.ko-KR.md) | [Deutsch](MANUAL.de-DE.md) | [Français](MANUAL.fr-FR.md) | [Español](MANUAL.es-ES.md) | [Italiano](MANUAL.it-IT.md) · [README](README.ja-JP.md)

<a id="adhoc-protocol---manual"></a>
# AdHoc プロトコル マニュアル

本マニュアルでは、プロトコル記述の書き方、ジェネレーターがその記述から作るコード、そのコードが実行時にどのように動作するかを説明します。AdHoc とその機能の短い概要については、[README](README.ja-JP.md) を参照してください。AdHoc を初めて使う場合は、[入門](GETTING_STARTED.ja-JP.md)から始めます。入門では、空のフォルダーから始めて、自分のプロジェクトに生成されたコードが入るところまで進みます。

AI アシスタントを使って記述を書く場合、または生成されたコードを扱う場合は、[AI.md](AI.md) を読むように AI アシスタントに指示します。AI.md には、本マニュアルの事実が AI モデル向けの簡潔な形で入っています。また、各セクションへ移動できる索引もあります。

<a id="contents"></a>
## 目次

**I. 全体像**

1. [AdHoc のしくみ](#how-adhoc-works)
2. [記述ファイル](#the-description-file)

**II. データ**

3. [pack](#packs)
4. [フィールドと型](#fields-and-types)
5. [定数と列挙型](#constants-and-enums)
6. [値がバイトになるしくみ](#how-values-become-bytes)

**III. データの組み立て**

7. [pack から pack を組み立てる](#building-packs-from-packs)
8. [Pack Set](#pack-sets)

**IV. ホスト**

9. [ホスト、言語、生成されたコード](#hosts-languages-generated-code)

**V. 対話**

10. [接続](#connections)
11. [Actor、状態、分岐](#actors-states-branches)
12. [Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime)

**VI. 配信とトランスポート**

13. [セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp)
14. [ストリーム](#streams)
15. [変換チェーン](#transform-chains)
16. [trim](#trims)
17. [仮想接続と中継](#virtual-connections-and-relays)
18. [多重化](#multiplexing)

**VII. 識別、進化、再利用**

19. [番号テーブル](#numbers-tables)
20. [プロトコルの進化](#evolving-a-protocol)
21. [記述の再利用](#reusing-descriptions)

**VIII. リファレンスとツール**

22. [属性](#attributes)
23. [AdHocAgent](#adhocagent)
24. [デプロイとスマートマージ](#deployment-and-smart-merge)

**IX. アクセス制御**

25. [ロールと権限](#roles-and-rights)

**X. ネットワーク**

26. [ネットワーク構成](#network-configurations)
27. [暗号化と認証](#encryption-and-authentication)

---

<a id="how-adhoc-works"></a>
## AdHoc のしくみ

*全体像：パイプライン（**記述 → AdHocAgent → ジェネレーター → ホストごとのコード → デプロイ → 実行時**）とモデル（**プロジェクト → ホスト → 接続 → Actor → 状態 → 分岐 → pack → フィールド → バイト**）*

AdHoc はバイナリプロトコル用のコードジェネレーターで、多くの言語でコードを生成します。

システムは、C# のソースファイルで 1 回だけ記述します。記述には次のものが入ります：

- システムのプログラム
- これらのプログラムが互いに送信するデータ
- プログラム間の対話

AdHoc はこの記述から、各プログラムのコードを、そのプログラムの各言語で生成します。生成されたコードは、自分のデータをバイトとして書き込み、宣言した規則に従って接続を通じて送信します。相手側では、生成されたコードがバイトを読み取り、同じデータを再び組み立てます。

AdHoc が書き込み、読み取るデータの単位は **pack** です。pack は、型付きのフィールドを持つ構造化オブジェクトです。pack はネットワーク専用ではありません。接続を通じて pack を送信するのと同じ生成されたコードで、自分の保存形式で pack を書き込み、読み戻すこともできます。

> [!NOTE]
> AdHoc の短い視覚的な概要については、[README](README.ja-JP.md) を参照してください。README には、システムモデル、対話の規則、ストリーミングアーキテクチャの図があります。

この章では、AdHoc の各部分がどのように連携して動作するかを示します：

- 記述を実行中のコードに変えるパイプライン
- 記述を書くために使うモデル
- 実行時に pack に起こること

トピックごとに専用の章があり、この章のリンクからそれらの章に移動できます。

<a id="the-pipeline-from-a-description-to-running-code"></a>
### パイプライン：記述から実行中のコードまで

![U 字形の AdHoc パイプライン。左側が自分のコンピューター、右側が AdHoc クラウドです。上段は左から右へ、サーバーに向かって進みます。最初は記述ファイル MyProtocol.cs で、自分が IDE で書きます。次に AdHocAgent がファイルをコンパイルしてチェックし、番号テーブルをファイルに書き戻し、揮発性 UUID とともに記述をアップロードします。右側はクラウドサービスであるジェネレーターです。ジェネレーターは、各ホストのコードをそのホストの各言語で作ります。下段は右から左へ、サーバーから戻る方向に進みます。最初は受信フォルダーで、言語ごと、ホストごとに 1 つのフォルダーがあります。次にデプロイが、コードを自分のプロジェクトにコピーし、スマートマージで自分のコードを保持します。最後が自分のプロジェクトで、生成されたコード、ランタイムライブラリ、自分のコードからビルドします。破線の矢印が、自分のプロジェクトから記述へ戻ります。この矢印は、記述を変更するたびにステップ 2 から 5 を再び行うことを示します。その下では、実行時に、ホストが接続を通じてバイトとして pack を互いに送信します。色は各部分の所有者を示します：オレンジは自分のもの、グレーは AdHocAgent、紫はジェネレーター、黄色は生成されたものです。](docs/img/dev-01-pipeline.ja-JP.svg)

1. **記述。** プロトコル記述は、.NET プロジェクト内の通常の C# ファイルとして書きます。IDE は、ほかの C# コードと同じように記述をコンパイルしてチェックします。記述は AdHoc の語彙を使います。この語彙はファイル `Meta.cs` が宣言しています：`Host`、`Connects<L, R>`、分岐属性、フィールド属性。[記述ファイル](#the-description-file)を参照してください。
2. **自分のコンピューター上の AdHocAgent。** AdHocAgent は、自分で実行するコマンドラインユーティリティです。AdHocAgent は C# コンパイラー（Roslyn）で記述ファイルをコンパイルし、次に AdHoc のすべての規則に照らして記述をチェックします。最初のエラーでメッセージを表示して停止します。このため、記述にエラーがある間は、何もコンピューターの外に出ません。AdHocAgent は、ファイルの先頭にある**番号テーブル**も更新します。これらのテーブルは、pack、ホスト、接続、Actor、状態の識別情報を保持します。このため、AdHocAgent は記述ファイルに変更を書き込みます。[AdHocAgent](#adhocagent) と[番号テーブル](#numbers-tables)を参照してください。
3. **クラウド上のジェネレーター。** ジェネレーターはクラウドサービスで、自分のコンピューター上では実行されません。AdHocAgent は個人用の揮発性 UUID でサインインし、チェック済みのプロジェクトをアップロードします。次に、ジェネレーターが各ホストのコードを、そのホストの各言語で作ります。申請に応じて、同じジェネレーターを自分のネットワーク内のデバイスとして利用することもできます。このデバイスを使うと、記述と生成されたコードは自分のネットワーク内にとどまります。デバイスを申請するには、[登録](GETTING_STARTED.ja-JP.md#step-2-get-your-personal-volatile-uuid)時に受け取るプライベートリポジトリで issue を作成します。
4. **受信フォルダー。** AdHocAgent は、生成されたファイルをディスクの `<output folder>/<description name>/` に直接書き込みます。このフォルダーの名前は、記述ファイルの名前から `.cs` を除いたものです。このフォルダーには、言語ごとに 1 つのフォルダー（`InCS`、`InJAVA`、`InTS`）があります。各言語フォルダーには、ホストごとに 1 つのフォルダーがあります。[入門](GETTING_STARTED.ja-JP.md)を参照してください。
5. **デプロイとスマートマージ。** AdHocAgent は、受信したファイルを自分のプロジェクトにコピーします。Markdown ファイルである*デプロイ指示ファイル*が、各ファイルの置き場所を AdHocAgent に指示します。生成されたファイルには**挿入ポイント**があります。挿入ポイントは、自分のコードを保持する、マークの付いた region です。デプロイのたびに、**スマートマージ**が自分のコードをファイルの新しいバージョンに移します。デプロイがファイルを上書きまたは削除する前に、AdHocAgent はそれらのファイルをバックアップし、それらを元に戻す復元スクリプトを書き出します。[デプロイとスマートマージ](#deployment-and-smart-merge)を参照してください。
6. **実行時。** 各ホストは、自分のプログラムの 1 つです。ホストは、生成されたコード、AdHoc ランタイムライブラリ、自分のコードからビルドします。ホストは、接続を通じて pack を互いに送信します。[ランタイムモデル：方向ごとに 1 つのバッファー](#the-runtime-model-one-buffer-per-direction)を参照してください。

記述が変更されたら、ステップ 2 から 5 を再び行います。変更をデプロイする前に、その変更が影響するホストを確認できます：AdHocAgent が記述の 2 つのバージョンを比較し、影響レポートを書き出します。[プロトコルの進化](#evolving-a-protocol)を参照してください。

<a id="the-model-from-the-project-down-to-the-bytes"></a>
### モデル：プロジェクトからバイトまで

1 つの記述は、次の 2 つのものを保持します：

- データ構造：pack とそのフィールド
- ネットワークトポロジ全体：ホストと、ホスト間の接続

記述のエンティティは層を作ります。各層は C# の構文要素として書きます。

![9 つの層からなるはしごとして示した AdHoc モデル。上から下へ、層はプロジェクト、ホスト、接続、Actor、状態、分岐、pack、フィールド、バイトです。各段は、その層が何であるかと、その層を宣言する C# の構文要素を示します。ほとんどの構文要素は、下の Telemetry の例から取っています。それらは interface Telemetry、struct Sensor : Host、interface Link : Connects<Sensor, Collector>、interface Name : Actor、struct Idle { } です。分岐の段は、次の状態 Waiting と pack Sensor.Reading を指定する分岐属性を示します。その下の段は、class Reading と、MinMax (-40, 125) を持つフィールド short celsius を示します。バイトの段は帯です：ワイヤー ID、次にフィールド。括弧が段を 3 つのグループに分けます：トポロジ（プロジェクト、ホスト、接続）、対話（Actor、状態、分岐）、データ（pack、フィールド、バイト）。分岐の段と pack の段をつなぐ線はありません。代わりに、2 本の破線の矢印が pack の段で終わります。1 本は分岐の段から来る矢印で、ラベルは「pack を選択する」です。もう 1 本はホストの段から来る矢印で、ラベルは「pack を宣言する（またはプロジェクトが宣言する）」です。](docs/img/dev-01-model-layers.ja-JP.svg)

| 層 | 内容 | 宣言のしかた | 章 |
|:--|:--|:--|:--|
| プロジェクト | 記述全体：1 つのシステムと、そのすべての部分のプロトコル | 名前空間内の最上位の `interface` | [記述ファイル](#the-description-file) |
| ホスト | システムの 1 つのプログラムと、そのコードを生成する言語 | プロジェクト内に直接置く `struct Name : Host` | [ホスト、言語、生成されたコード](#hosts-languages-generated-code) |
| 接続 | 2 つのホスト（左ホストと右ホスト）を結ぶ回線と、ホストがその回線を通じて伝えるすべてのこと | プロジェクト内に直接置く `interface Name : Connects<Left, Right>` | [接続](#connections) |
| Actor | 接続上の 1 つの独立した対話（自身の状態マシンを持つ）。多数の Actor を同時に実行できます。 | 接続本体に書いた状態（接続自身の Actor）、または `interface Name : Actor` | [Actor、状態、分岐](#actors-states-branches)、[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) |
| 状態 | 対話の 1 つのステップ：このステップで各側が送信できる pack | 分岐属性を持つ空の `struct` | [Actor、状態、分岐](#actors-states-branches) |
| 分岐 | 状態内で、一方の側が送信できる pack と、それらを送信した後の次の状態 | 状態に付ける属性：`[L____________<Next, Packs>]`、`[____________r<Packs>]`、... | [Actor、状態、分岐](#actors-states-branches) |
| pack | 送信および受信される単位 | プロジェクト内、ホスト内、または別の pack 内の `class` | [pack](#packs) |
| フィールド | pack 内の型付きの値 | クラスのインスタンスフィールド | [フィールドと型](#fields-and-types) |
| バイト | pack のワイヤー形式：ID、次にフィールド。フィールドの種類と宣言順序が、その位置を決めます。 | 生成される | [値がバイトになるしくみ](#how-values-become-bytes) |

このはしごは、単なる入れ子ではありません。pack はデータで、プロジェクト内またはホスト内、すべての接続の外側に宣言します。分岐はそれらを*参照*します：

- 分岐が送信する pack は**送信可能**です。その pack は**ワイヤー ID** を受け取ります。ワイヤー ID は、ワイヤー上で pack の前に置かれる番号です。
- どの分岐も送信しない pack は、単独では送信されません。ただし、別の pack のフィールドの型にすることはできます：

```csharp
class Address { string city; }               // どの分岐も Address を挙げていない：ワイヤー ID なし、単独では送信されない
class Order   { Address ship_to; }           // …ただし、すべての Order の中に入って送られる

// 接続内：
[L____________<Paying, Order>]               // Order は分岐に挙げられている：ワイヤー ID を受け取る
struct Open { }
```

次の完全な記述には、すべての層があります：

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface Telemetry                         // プロジェクト
    {
        /// <see cref="InCS"/>
        struct Sensor : Host                           // ホスト
        {
            public class Reading                       // pack（Sensor ホストで宣言）
            {
                [MinMax(-40, 125)] short celsius;      // フィールド
                ulong                    time;         // フィールド
            }
        }

        /// <see cref="InJAVA"/>
        /// <see cref="InTS"/>
        struct Collector : Host                        // ホスト
        {
            public class Ack { }                       // フィールドのない pack
        }

        interface Link : Connects<Sensor, Collector>   // 接続：Sensor が左ホスト、Collector が右ホスト
        {
            [L____________<Waiting, Sensor.Reading>]   // 分岐：左ホストが Reading を送信し、Waiting に移る
            struct Idle { }                            // 状態：最初に宣言した状態が初期状態

            [____________R<Idle, Collector.Ack>]       // 分岐：右ホストが Ack を送信し、Idle に戻る
            struct Waiting { }
        }
    }
}
```

- `Telemetry` はプロジェクトです。
- `Sensor` と `Collector` はホストです。ホストのドキュメントコメントは、そのホストの言語を指定します。`Sensor` のコードは C# で生成されます。`Collector` のコードは Java と TypeScript で生成されます。
- `Reading` と `Ack` は pack で、それぞれ、その pack を送信するホスト内で宣言されています。`Reading` には 2 つのフィールドがあります。`Ack` にはフィールドがありません：空の pack が持つ唯一の情報は、その到着です。
- `Link` は接続です。左ホストは最初の型引数である `Sensor`、右ホストは `Collector` です。
- `Idle` と `Waiting` は状態です。接続本体に直接書いた状態は、接続自身の Actor に属します。対話は、最初に宣言した状態 `Idle` から始まります。
- 状態に付いた属性は分岐です。アンダースコアの隣の文字が側を示します：`L` は左ホスト、`R` は右ホストです。大文字は、送信によって対話が別の状態に移ることを意味します。その状態は、最初の型引数が指定します。小文字は、状態が変わらないことを意味します。
- `Idle` では、`Sensor` が `Reading` を送信でき、対話は `Waiting` に移ります。`Waiting` では、`Collector` が `Ack` を送信でき、対話は `Idle` に戻ります。両方のホストが、この 1 つの状態マシンに従います。分岐は、一方の側が送信するものだけを宣言します。各状態で、一方の側は、相手側がその状態で送信できる pack を受信できます。
- ワイヤー上では、`Reading` はワイヤー ID と、それに続く 2 つのフィールドです。フィールドには番号もタグもありません。位置がフィールドを識別するからです。`celsius` の範囲は -40..125、つまり 166 個の値なので、1 バイトに収まります。
- 位置がフィールドを識別するため、同じ種類のフィールドの順序はワイヤー形式の一部です。デプロイ済みの pack で `float lat; float lon;` を `float lon; float lat;` に変更すると、古い記述からビルドしたホストは経度を緯度として読み取ります。AdHoc が位置を割り当てるしくみについては、[値がバイトになるしくみ](#how-values-become-bytes)を参照してください。

AdHocAgent は、このファイルを初めて処理するときに、`interface Telemetry` の上に番号テーブルを書き込みます。また、`Reading` と `Ack` にワイヤー ID を与えます（[番号テーブル](#numbers-tables)）。

<a id="the-runtime-model-one-buffer-per-direction"></a>
### ランタイムモデル：方向ごとに 1 つのバッファー

実行時に、ホストは AdHoc ランタイムライブラリのトランスポート（TCP、WebSocket、または UDP）を通じて接続を開きます。各接続には 2 つのバッファーがあります。1 つは送信用、1 つは受信用です。そのサイズは、自分のコードがトランスポートを作成するときに設定します。すべての pack のすべてのバイトが、この 2 つのバッファーを通ります。ランタイムは、送信でも受信でも、pack のサイズのバッファーを割り当てることはありません。唯一の例外は、受信した pack をブロードキャスト用にキャプチャするようにランタイムに指示した場合です（[1 つの pack を多数の接続へ](#one-pack-to-many-connections)）。

![実行時の 1 つのホストを 3 つの層で示した図。最上部では、自分のコードが pack を指定して send を呼び出し、挿入ポイントにコードを書きます。挿入ポイントは、生成された Actor クラスと状態クラス内の小さなスロットです。中央は生成されたコードです：Actor と状態を持つ接続、送信キュー、送信器、受信器。最下部はランタイムライブラリです：ソケットと、それぞれ bufferSize バイトの送信バッファー 1 つと受信バッファー 1 つを持つトランスポート。送信ループはソケットから始まり、ソケットがバイトを要求します。ループは送信器を通り、ソケットに戻ります。送信器は、先頭の pack の ID とフィールドを送信バッファーに書き込みます。受信ループは、ソケットから受信バッファーへ進み、次に受信器を通って Actor の状態と自分のコードへ進みます。受信器は、フィールドをその場で消費します。ピアホストへのワイヤー上では、1 つの大きな pack がバッファーサイズのチャンクに分割されます。注記には、この経路の常駐メモリは、すべてのサイズの pack について、接続ごとに 2 つのバッファーと小さな状態であると書かれています。pack オブジェクト、配信ジャーナル、コーデックのコンテキストは、これとは別に必要です。](docs/img/dev-01-runtime.ja-JP.svg)

<a id="sending-the-transport-pulls-the-bytes"></a>
#### 送信：トランスポートがバイトを引き出す

`send` の呼び出しは、pack をシリアル化しません。pack を接続の送信キューに入れて戻るだけです：

- `true`：pack はキューに入っています。
- `false`：接続が閉じているか閉じようとしている、またはキューがいっぱいです。pack は送信されません。

バイトが作られるのは後で、ソケットがバイトを受け取れるときです。そのとき、接続の**送信器**が、pack の ID とフィールドを送信バッファーに直接書き込みます。一度に 1 バッファー分ずつ書き込みます。それまでは、キューはコピーではなく、自分のオブジェクトそのものを保持します：

```csharp
// AdHoc 自身のプロトコルの Login pack。送信器を受け取ったハンドラーから送信する
var login = new Agent_.Login { uuid_hi = hi, uuid_lo = lo };
if( !transmitter.send(login, conn) ) { /* キューに入らなかった：接続が閉じようとしているか、キューがいっぱい */ }

// ✗ 悪い例：login.uuid_lo = 0;  - バイトがまだ書き込まれていない可能性があり、変更後の値が送出されることがある
// ✓ 良い例：次の送信では新しい pack オブジェクトを作成する
```

送信したオブジェクトを変更または再利用できるタイミングについては、[型付き pack のファンアウト](#fan-out-of-a-typed-pack-one-object-many-queues)を参照してください。

<a id="receiving-bytes-are-consumed-where-they-land"></a>
#### 受信：バイトは届いた場所で消費される

受信側も、逆方向に同じように動作します。接続の**受信器**は、バイトが届くと受信バッファーから直接フィールドをデコードし、pack 全体を待ちません。pack がバッファーより長い場合、受信器は複数回の読み取りで pack をデコードし、各読み取りで同じバッファーを再利用します。

宛先（たとえば、いっぱいになったストリームのデータシンク）は、それ以上バイトを受け取れないことを通知できます。そのとき、トランスポートは、宛先が再びバイトを受け取れるようになるまでソケットから読み取りません。読み取られていないデータは、メモリ内ではなくネットワーク内で待機します。

<a id="memory-on-the-serialization-path"></a>
#### シリアル化の経路上のメモリ

自分の pack からソケットへの経路上、およびソケットから自分の pack への経路上で、接続の常駐メモリは次のとおりです：

- 送信バッファー 1 つ
- 受信バッファー 1 つ
- シリアライザーとパーサーの小さな状態

pack の長さはこれを変えません。サイズ制限のない `Stream` フィールドでも同じです。1 GB の blob、終わりのないライブフィード、中間ホストが中継する動画は、すべて同じ 2 つのバッファーを通ります（[ストリーム](#streams)）。その結果、pack は、どちらのホストのメモリよりも大きくなることができます。これが成り立つのは、pack の大部分が `Stream` フィールドまたは抽象 pack に入る場合だけです。抽象 pack では、自分のコードが値を少しずつ作り、少しずつ消費します。

この経路の外側のメモリは、自分で計算する必要があります：

- クラスとして生成された pack（*具象*実装）はオブジェクトです。このオブジェクトは、フィールドの値を保持します。
- 配信保証付きの接続は、ピアが確認するまで、送信した pack のジャーナルを保持します。ジャーナルは `resumable_megabytes`（既定値は 100 MB）まで大きくなることがあります。[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) を参照してください。
- 圧縮ステージと暗号ステージは、それぞれ独自のコンテキストを保持します。[変換チェーン](#transform-chains)を参照してください。
- ブロードキャスト用にキャプチャした受信 pack は、最も遅い購読者がそれを送信するまで、1 つの配列としてメモリに残ります。[1 つの pack を多数の接続へ](#one-pack-to-many-connections)を参照してください。

ランタイムはソケットバッファーを再利用し、pack のサイズの配列を割り当てません。その結果、ガベージコレクターが回収する、pack ごとの大きな割り当てはありません。

<a id="the-socket-buffer-size"></a>
#### ソケットバッファーのサイズ

バッファーサイズはトランスポートのコンストラクターの引数で、C# ランタイムでの既定値は 1024 バイトです。1 つの値で、トランスポートが開く各接続の両方のバッファーを設定します。どのサイズの pack も、これらのバッファーを一部分ずつ通ります。

> [!WARNING]
> **256 バイトより小さいバッファーを設定しないでください。トランスポートはこの制限をチェックしません。** 一部の値は、バッファーの 1 回の充填に収まる必要があります。たとえば、null 許容の `Int128` のコレクションは、一度に 129 バイトを書き込みます。✗ `bufferSize` が `128` · ✓ `256` 以上（1024 は C# の既定値）。

生成された C# のデモは、次のようにトランスポートを作成します：

```csharp
// 待ち受け側：受け入れた接続ごとに 512 バイトの送信バッファーと受信バッファー
var server = new Network.TCP.Server("Server name",
                                    CommunicationChannel.Connection.NewWebSocketConnection,
                                    Network.TCP.onFailurePrintConsole,
                                    512,                                // bufferSize
                                    100,                                // 受け入れ待ちの接続のバックログ
                                    null,                               // 既定の待ち受けソケット
                                    IPEndPoint.Parse("127.0.0.1:1234"));

// 発信した側：1024 バイトのバッファー
var client = new Network.TCP.WebSocket.Client<CommunicationChannel.Connection>("My Client Name",
                                    connection => new CommunicationChannel.Connection(connection),
                                    Network.TCP.onFailurePrintConsole,
                                    1024);                              // bufferSize
```

バッファーが大きいほど、1 回のシステムコールで多くのバイトを移動するため、カーネルへの呼び出しが減ります。バッファーサイズは、pack が保持できる内容を変えません。小さいバッファー（256 バイトまで）は、メモリの少ないホストや、接続の多いホストに適しています。1 GB の pack でも、そのバッファーを通ります。通常の範囲は数キロバイト（1-8 KB）です。AdHocAgent 自身は、ジェネレーターへの接続に 1024 バイトを使います。

<a id="threads-the-receive-loop-and-the-transmit-loop"></a>
#### スレッド：受信ループと送信ループ

ランタイムは、接続の各方向を一連のイベントとして処理します：

- 受信側は、届いた pack と受信タイムアウトを処理します。
- 送信側は、送り出す pack と送信タイムアウトを処理します。

1 つの方向では、ランタイムはイベントを 1 つずつ処理し、各イベントは次のイベントが始まる前に最後まで実行されます。このため、同じ側のハンドラーが競合することはなく、ハンドラーが所有する状態にロックは必要ありません。両方の方向は、異なるスレッドで同時に実行できます。その結果、調整する必要があるのは、受信ハンドラーと送信ハンドラーが共有する状態だけです。

ハンドラーはこれらのループ上で実行されます。このため、ブロックするハンドラーは、その方向全体を停止させます。トランスポートの接続は、ループを実行するスレッドを共有します。このため、ブロックしたハンドラーは、ほかの接続も遅らせます。長い処理は別のスレッドに渡し、結果を新しい pack として送信します：

```csharp
// 受信した pack のハンドラー（AdHocAgent 自身のハンドラーの形）
Actor0.State.Project.OnReceiveD.Server_Progress.handlers += (pack, conn, actor) =>
{
    // ✗ 悪い例：Thread.Sleep(5000)、データベースクエリ、ファイルの読み取り - 受信方向全体が待たされる
    // ✓ 良い例：TaskProgress.show(pack);                  - 短い処理だけ
    //           Task.Run(() => { /* 長い処理を行い、結果を新しい pack として送信する */ });
};
```

Java ランタイムでは、これらのスレッドは `Engine` のループです：各ループは、1 つの selector を持つ 1 つのスレッドです。自分の `Engine` がない場合、TCP または WebSocket のトランスポートは、待ち受けるときは CPU ごとに 1 つのループを、発信するときは 1 つのループを使います。スレッドモデル全体については、[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください。

<a id="generated-code-and-your-code-at-runtime"></a>
#### 実行時の生成されたコードと自分のコード

ホストのプログラムは、次の 4 つの部分からなります：

| 部分 | 保持するもの | 書く人 |
|:--|:--|:--|
| 生成されたコード（`gen`） | pack とそのシリアライザーとパーサー、送信器と受信器を持つ接続クラス、状態と pack のディスパッチを持つ Actor、定数 | ジェネレーター。生成のたびに置き換えられます。 |
| ランタイムライブラリ（`lib`） | ホストが使うランタイムライブラリの部分：たとえば TCP トランスポート、バッファー、コレクション、圧縮、暗号。ホストが使わない部分は `lib` に入りません。 | AdHoc。変更なしでコピーされます。 |
| 挿入ポイント内の自分のコード | 生成されたファイルのマークの付いた region 内：受信した pack がこの Actor にとって何を意味するか、Actor が状態に入ったときに何を開始するか、タイムアウトで何をするか | 自分。スマートマージが保持します。 |
| 生成されたコードの周りの自分のコード | トランスポートを作成し、接続し、pack を送信するコードと、自分のデータ構造 | 自分 |

挿入ポイントは、生成されたファイル内の、自分に属する region です。AdHoc 自身のプロトコルの生成された C# コードから取った次の例では、AdHocAgent がサーバーから `Info` pack を受信します：

```csharp
case Agent.Server_.Info.__id_:
    actor.OnNewState(conn, CLOSE_.ONE);     // 生成されたコード：状態マシンは次の状態に移った
#region> Info OnReceived Event
    // 自分のコード：ここで Info を受信することの意味
#endregion> ĀĄÿĀĄ.OnReceivedEvent
    // … 生成されたコードが続く
```

自分のコードが実行される前に、生成されたディスパッチが Actor を次の状態に移します。`#region>` と `#endregion>` の間の行は自分のものです。`#endregion>` の後の文字が region を識別します。このため、デプロイは、ファイルの次のバージョンで自分のコードを再び見つけることができます。挿入ポイント、生成ブロック、バックアップのしくみについては、[デプロイとスマートマージ](#deployment-and-smart-merge)を参照してください。

<a id="what-adhoc-generates-for-each-host"></a>
### AdHoc が各ホストに対して生成するもの

AdHoc は、ホストごとに、そのホストが宣言する言語ごとに 1 つのフォルダーを生成します。たとえば、上の `Telemetry` 記述では、受信フォルダーに `InCS/Sensor/`、`InJAVA/Collector/`、`InTS/Collector/` があります。各ホストフォルダーには、次のものがあります：

| ホストフォルダー内 | 内容 | デプロイ |
|:--|:--|:--|
| `gen/` | このホストの生成されたプロトコルコード | 常に、ホストフォルダーとともに |
| `lib/` | このホストが使う AdHoc ランタイムライブラリの部分（ホストの言語） | 常に、ホストフォルダーとともに |
| `LICENSE-GRANT.md` | 生成されたコードとライブラリのライセンス条項 | 常に、ホストフォルダーとともに |
| `demo` | ホストのスケルトン：自分で書く必要があるメソッド、構成済みのトランスポート、pack を送信するコード。C# では `demo.cs`、TypeScript では `demo.ts`、Java では `demo/` フォルダー、Python では `demo.py`、Dart では `demo.dart`、Rust では `demo.rs`、Go では `main.go`、C++ では `demo.cpp`、C では `demo.c`、Swift では `app/demo.swift` です。 | 要求した場合だけ |
| プロジェクトファイル | ホストフォルダーを独立したプロジェクトとしてビルドするファイル：`Project.csproj`、`package.json`、`tsconfig.json` | 要求した場合だけ |

デモは、生成されたコードの使い方を示します。デモはコンパイルできますが、最後まで実行できる必要はありません。デモは、実行できない呼び出しも示します。特別なケースが 2 つあります：

- **仮想接続の搬送接続に発信するホスト。** このホストのデモは、搬送接続のトンネルを通じて、仮想接続上で送信します。デモはこれを、搬送接続が確立したときにその接続を受け取るハンドラー内で行います。仮想接続のトンネルが 1 つの場合、そのトンネルは搬送接続のメンバーである `connection.<V>` です。Python では `send_ViewerToServer( connection.ViewerToServer )` です。
- **中継ホスト。** このホストのデモは、region `Tunneling` にルートの例を示します（Python では、`route( handler )` が設定するルート）。

「デプロイされる」の意味と、省略可能な項目の要求方法については、[デプロイとスマートマージ](#deployment-and-smart-merge)を参照してください。

ジェネレーターは、ホストと言語ごとに、次の 2 つの形式のいずれかで pack を作ります：

- **具象** pack は、フィールドの値を保持するクラスです。オブジェクトを作成し、値を入れて送信します。
- **抽象** pack は、自分の型が実装するインターフェイスです。シリアル化では、生成されたコードが自分のオブジェクトからフィールドごとに値を読み取ります。解析では、生成されたコードが受信した値を自分のオブジェクトに書き込みます。生成されたコードは、独自の中間オブジェクトを作りません。

形式は、ホスト、言語、pack ごとに選択します（[ホスト、言語、生成されたコード](#hosts-languages-generated-code)）。

AdHocAgent 自身も、両方の形式を使います。AdHocAgent の生成された C# コードでは、サーバーに送信する `Login` pack はクラスです。記述の解析済みモデルをジェネレーターに運ぶ `Project` pack は、AdHocAgent のモデルクラスが実装するインターフェイスです。

<a id="target-languages-of-adhoc"></a>
### AdHoc のターゲット言語

ホストは、ドキュメントコメント内の**言語マーカー**で、そのホストの言語を指定します。ジェネレーターは、マーカーがある各言語でコードを作ります：

| マーカー | 言語 |
|:----------|:-----------|
| `InCPP`   | C++        |
| `InRS`    | Rust       |
| `InCS`    | C#         |
| `InJAVA`  | Java       |
| `InGO`    | Go         |
| `InTS`    | TypeScript |
| `InSwift` | Swift      |
| `InC`     | C          |
| `InDart`  | Dart       |
| `InPy`    | Python     |

マーカーの構文とその実装修飾子については、[ホスト、言語、生成されたコード](#hosts-languages-generated-code)を参照してください。

<a id="glossary-of-adhoc-terms"></a>
### AdHoc の用語集

| 用語 | 意味 | 章 |
|:--|:--|:--|
| 記述 | プロジェクトを宣言する C# ソースファイル（1 つまたは複数） | [記述ファイル](#the-description-file) |
| プロジェクト | 名前空間内の最上位の C# インターフェイス（ファイルごとに 1 つ）。最初のファイルがルートプロジェクトを保持します。 | [記述ファイル](#the-description-file) |
| ホスト | システムの 1 つのプログラム：`struct Name : Host` | [ホスト、言語、生成されたコード](#hosts-languages-generated-code) |
| 言語マーカー | ホストのドキュメントコメント内の `<see cref="InCS"/>` とその他のマーカー。各マーカーは、ホストのコードを生成する言語を 1 つ指定します。 | [ホスト、言語、生成されたコード](#hosts-languages-generated-code) |
| 具象 / 抽象 | 生成されたコードでの pack の 2 つの形式：フィールド値を持つクラス、または自分のコードが実装する抽象型 | [ホスト、言語、生成されたコード](#hosts-languages-generated-code) |
| pack | 送信、受信、または保存されるデータの単位：記述内の `class` | [pack](#packs) |
| フィールド | pack の型付きの値。ワイヤー上では、番号ではなく位置がフィールドを識別します。同じ種類の 2 つのフィールドを入れ替えると、ワイヤー形式が変わります。 | [フィールドと型](#fields-and-types) |
| 定数セット | 定数だけを保持し、送信されることのない宣言 | [定数と列挙型](#constants-and-enums) |
| Value Pack（値として扱う pack） | フィールドが 64 ビットに収まり、単一のプリミティブ値として生成される pack | [値がバイトになるしくみ](#how-values-become-bytes) |
| Pack Set | pack、スコープ、フィルター、除外から組み立てた pack のセット：`_<...>`、`X<...>` | [Pack Set](#pack-sets) |
| 接続 | 2 つのホストを結ぶ型付きの回線：`interface Name : Connects<Left, Right>` | [接続](#connections) |
| 左ホスト / 右ホスト | 接続の 1 番目と 2 番目のホスト。分岐の文字 `L`/`l` と `R`/`r` が、これらのホストを指します。 | [接続](#connections) |
| Actor | 接続上の 1 つの独立した対話（自身の状態マシンを持つ） | [Actor、状態、分岐](#actors-states-branches) |
| 状態 | 分岐属性を持つ空の構造体：対話の 1 つのステップ | [Actor、状態、分岐](#actors-states-branches) |
| 分岐 | 状態に付ける属性：その状態で一方の側が送信できる pack と、次の状態 | [Actor、状態、分岐](#actors-states-branches) |
| 送信可能な pack / ワイヤー ID | 分岐が送信する pack / ワイヤー上でその pack の前に置かれる番号 | [番号テーブル](#numbers-tables) |
| 番号テーブル | AdHocAgent がプロジェクトのインターフェイスの上に保持する 2 つのドキュメントコメント。エンティティの識別番号を保持します。 | [番号テーブル](#numbers-tables) |
| 送信器 / 受信器 | 接続の生成されたオブジェクト：送信器は送信するバイトを送信バッファーに書き込み、受信器は受信したバイトを受信バッファーから読み取ります。 | [ランタイムモデル](#the-runtime-model-one-buffer-per-direction) |
| ソケットバッファー | 接続ごとに送信バッファー 1 つと受信バッファー 1 つ。サイズは自分で選択します。 | [ランタイムモデル](#the-runtime-model-one-buffer-per-direction) |
| セッション | ソケットを失ったときに、新しいソケットで続く対話 | [セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) |
| `Stream`、`File` | 任意の長さの生のバイトを、ソケットバッファーを通じて運ぶフィールド型 | [ストリーム](#streams) |
| 変換チェーン | pack、フィールド、または接続のバイトが通るステージ（圧縮、暗号、自分のステージ） | [変換チェーン](#transform-chains) |
| trim | 1 つの接続の一方の側に、ペイロードを型付きオブジェクトではなく生のバイトとして保持させる属性（`ToStream`、`FromStream`、`Stream<To, From>`） | [trim](#trims) |
| 仮想接続 / 中継 | 直接の回線がないホスト間の接続。中継ホストがこの接続を運びます：中継ホストは接続のバイトを先へ送り、読み取りません。 | [仮想接続と中継](#virtual-connections-and-relays) |
| マルチプレクサー | 複数の接続を処理する 1 つの待ち受けポート。各ソケットの最初のバイト（発信ホストの番号）が接続を識別します。 | [多重化](#multiplexing) |
| AdHocAgent | コマンドラインユーティリティ：チェック、アップロード、受信、デプロイを行う | [AdHocAgent](#adhocagent) |
| 受信フォルダー | `<output folder>/<description name>/`（`.cs` を除いたファイル名）：生成されたファイルが届く場所 | [AdHocAgent](#adhocagent) |
| デプロイ指示ファイル | 受信したファイルを自分のプロジェクトのどこに置くかを AdHocAgent に指示する Markdown ファイル | [デプロイとスマートマージ](#deployment-and-smart-merge) |
| 挿入ポイント | 自分のコードを保持する、生成されたファイル内のマークの付いた region | [デプロイとスマートマージ](#deployment-and-smart-merge) |
| スマートマージ | 挿入ポイント内の自分のコードを、新しく生成されたファイルに移すデプロイのステップ | [デプロイとスマートマージ](#deployment-and-smart-merge) |

---

<a id="the-description-file"></a>
## 記述ファイル

*パイプライン：**記述** → AdHocAgent → ジェネレーター → 生成されたコード → デプロイ · モデル：**プロジェクト** → ホスト → 接続 → Actor → 状態 → 分岐 → pack → フィールド*

プロトコル記述は、.NET プロジェクト内の通常の C# ソースファイルです。C# が記述言語です。IDE と C# コンパイラーが構文と AdHoc 型へのすべての参照をチェックし、次に AdHocAgent が AdHoc の規則をチェックします。

この章では、ファイルそのものについて次の内容を説明します：

- プロジェクトを宣言する方法
- C# の構文要素が AdHoc のエンティティになるしくみ
- 使用できる名前
- コメントの扱い
- AdHocAgent がファイルの先頭に保持する番号テーブル

エンティティにはそれぞれ専用の章があり、下の対応表にはこれらの章へのリンクがあります。

![1 つの記述ファイルの構造を入れ子のボックスで示した図です。ファイルは using org.unirail.Meta で始まり、名前空間を含みます。名前空間は必須です。名前空間の中では、破線の帯が、AdHocAgent がプロジェクトの前に書き込む番号テーブルを示します。帯の下では、プロジェクトのインターフェイスが上から順に 4 つの領域を含みます。1 つ目の領域はクラスを含み、これらは pack です。そのクラスの 1 つは別のクラスの中にあります。2 つ目の領域は Host を実装する 2 つの構造体を含み、これらはホストです。各ホストには言語マーカーがあり、1 つのホストはホスト自身の pack を持ちます。3 つ目の領域は、インターフェイスのない構造体と列挙型を含み、これらは定数を保持します。4 つ目の領域は、2 つのホストの Connects を実装するインターフェイスを含み、これは接続です。接続は、分岐属性を持つ 2 つの状態の構造体と、Actor 自身の状態を持つ Actor のインターフェイスを含みます。「選択する」というラベルの付いた破線の矢印が、各状態の分岐から接続の外にある pack へ向かいます。1 つ目の状態からの矢印は、プロジェクト内の pack へ向かいます。2 つ目の状態からの矢印は、ホスト内の pack へ向かいます。横のラベルは、各領域の章の名前を示します。](docs/img/dev-03-description-anatomy.ja-JP.svg)

<a id="a-description-is-compiled-c"></a>
### 記述はコンパイルされる C#

各記述ファイルは次の行で始まります。

```csharp
using org.unirail.Meta;
```

この行は AdHoc の語彙をインポートします。語彙は、`Host`、`Connects<L, R>`、分岐属性、言語マーカー `InCS`、`InJAVA`、`InTS`、フィールド属性、組み込み型です。AdHocAgent はこれらの型を完全名で見つけます。このため、これらの型は `org.unirail.Meta` 名前空間から取得する必要があります：

- IDE では、`Meta.cs` または `AdHocAgent.dll` から
- AdHocAgent の実行時は、AdHocAgent 自身のコピーから（[入門](GETTING_STARTED.ja-JP.md)）

AdHocAgent は、渡されたすべての記述ファイルを C# コンパイラー（Roslyn）でまとめてコンパイルします。このとき警告はオフです。C# のコンパイルエラーがあると、AdHocAgent が AdHoc の規則をチェックする前に、コンパイラーのメッセージとともに実行が停止します。IDE は入力中に同じエラーを表示します。コンパイルにエラーがなければ、AdHocAgent はコンパイル済みの宣言を AdHoc のエンティティとして読み取り、各エンティティの規則をチェックします。これらの規則のエラーは、エンティティごとのセクションに一覧があります。

C# のアクセス修飾子は、記述では意味を持ちません。C# がアクセス修飾子を受け入れる場所でも、AdHocAgent はそれを無視します。`public ulong timestamp;`、`private float x;`、`ulong timestamp;` は同じ種類のフィールドを宣言します。`public class` は `class` と同じ pack を宣言します。

<a id="the-project-interface"></a>
### プロジェクトのインターフェイス

**プロジェクト**は、名前空間の最上位にある C# の `interface` です。名前空間は必須です。名前空間は、生成されたコードのルート名前空間（またはパッケージ）になります。

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface MyProject
    {
        // 記述：pack、ホスト、接続、...
    }
}
```

ファイルスコープの名前空間も同じように動作します。この形では、中かっことインデントが 1 段減ります。

```csharp
using org.unirail.Meta;

namespace com.my.company;

public interface MyProject
{
    // 記述：pack、ホスト、接続、...
}
```

この 2 つのスケルトンは、ファイルの形を示します。これらは有効な C# ですが、まだコードを生成する記述ではありません。プロジェクトには少なくとも 1 つの接続が必要で、接続には少なくとも 1 つの状態が必要です。変更しないと、どちらのスケルトンも「The description declares no connection, so there is nothing to generate.」（終了コード 45）で実行を停止します。

最小の完全なプロジェクトは、1 つの pack、2 つのホスト、1 つの状態を持つ接続から成ります。

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface Endianness
    {
        class Sample
        {
            [MinMax(0, 12345)]  ulong field_u2;
            [MinMax(-12345, 0)] long  field_uq;
            float                     field_f;
            double                    field_d;
        }

        ///<see cref='InTS'/>
        ///<see cref='InJAVA'/>
        ///<see cref='InCS'/>
        struct Server : Host { }

        ///<see cref='InTS'/>
        ///<see cref='InJAVA'/>
        ///<see cref='InCS'/>
        struct Client : Host { }

        interface Channel : Connects<Client, Server>
        {
            [_____lr_____<Sample>]
            struct Start { }
        }
    }
}
```

`_____lr_____` は、両側をまとめた分岐です。`Start` では、各ホストが `Sample` を送信でき、状態は変わりません。pack の名前は `Sample` であり、`Endianness` ではありません。pack はプロジェクトと同じ名前を持つことができます。その場合、生成されたコードでは pack の名前が変更されます（[記述エンティティの命名規則](#naming-rules-for-description-entities)を参照してください）。[入門](GETTING_STARTED.ja-JP.md)の init テンプレートも、完全な最初のプロジェクトです。

AdHocAgent は、プロジェクト自体について次のエラーを報告します。

| 状況                                | 結果                                                                                                                               |
|:------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------|
| ファイルに最上位のインターフェイスがない | 停止：「… declares no project. A project is a top-level interface in a namespace … Run AdHocAgent without arguments in an empty folder to get a template to start from.」                   |
| 名前空間の外にあるプロジェクト      | 停止：「A project is declared inside a namespace, and these are not: …」、次に「Put each of them into a namespace - the namespace of its generated code」 |
| 接続のないルートプロジェクト        | 停止：「The description declares no connection, so there is nothing to generate.」（終了コード 45）                                                       |

AdHocAgent は、名前空間のドキュメントコメントを保持します。AdHocAgent はこのコメントをプロジェクトのドキュメントの前に置き、両方が生成されたコードに入ります。

<a id="several-projects-in-one-description"></a>
### 1 つの記述内の複数のプロジェクト

最上位のインターフェイスは、それぞれ 1 つのプロジェクトです。コマンドラインの最初のファイルのプロジェクトが**ルートプロジェクト**であり、そのホストだけが生成されたコードを受け取ります。その他のプロジェクトはライブラリです。ルートプロジェクトは、それらの 1 つ以上を拡張し（`MyProject : Shared1, Shared2`）、そこからエンティティを取得できます。

```csharp
// MyProject.cs - ルートプロジェクト
using org.unirail.Meta;

namespace com.my.company
{
    public interface MyProject : Shared
    {
        /// <see cref="InCS"/>
        struct Sensor : Host { }

        /// <see cref="InJAVA"/>
        struct Collector : Host { }

        interface Link : Connects<Sensor, Collector>
        {
            [l____________<Shared.Reading>]
            struct Start { }
        }
    }
}
```

```csharp
// Shared.cs - ライブラリプロジェクト
using org.unirail.Meta;

namespace com.my.company
{
    public interface Shared
    {
        class Reading { float value; }
    }
}
```

ファイルは `AdHocAgent MyProject.cs Shared.cs` の形で AdHocAgent に渡します。最初の引数の後には、AdHocAgent はさらに `.cs` ファイルまたは `.csproj` を受け入れます。`.csproj` からは、その `<Compile Include="…"/>` 項目にあるファイルだけを読み取ります。SDK 形式のプロジェクトが既定でコンパイルするファイルは読み取りません（[AdHocAgent](#adhocagent)）。ファイルの順序は重要です。

```shell
AdHocAgent MyProject.cs Shared.cs     # ✓ MyProject がルート：そのホストのコードが生成される
AdHocAgent Shared.cs MyProject.cs     # ✗ Shared がルート。接続がないため、実行は終了コード 45 で停止する
```

1 つのファイルは 1 つのプロジェクトを保持します。ファイルが複数のプロジェクトを宣言すると、実行は終了コード 2 で停止し、そのファイルとプロジェクトを示すメッセージが表示されます。プロジェクトが他のプロジェクトを拡張する方法、選択したエンティティをインポートする方法、それらを変更する方法については、[記述の再利用](#reusing-descriptions)を参照してください。

<a id="from-c-constructs-to-adhoc-entities"></a>
### C# の構文要素から AdHoc のエンティティへ

AdHocAgent は、宣言が何であるかを 3 つの点から判断します。3 つの点とは、C# での種類、位置、実装するものです。ほとんどの AdHoc エンティティは `org.unirail.Meta` の型を拡張し、AdHocAgent はそれ以外のエンティティを位置で識別します。

| C# の構文要素                                                                           | 場所                                                      | AdHoc エンティティ                                           | 章                                                                                                     |
|:------------------------------------------------------------------------------------|:----------------------------------------------------------|:-------------------------------------------------------------|:-------------------------------------------------------------------------------------------------------|
| 名前空間の最上位にある `interface`                                                   | ファイル                                                  | プロジェクト。`interface P : Other` はプロジェクト `Other` を拡張します。 | この章、[記述の再利用](#reusing-descriptions)                                                          |
| `class`                                                                             | プロジェクト、ホスト、別の pack                           | pack                                                         | [pack](#packs)                                                                                         |
| フィールドがなく、どの分岐も送信しない `class`                                      | pack を置ける任意の場所                                   | 定数セット（pack ではない）                                  | [定数と列挙型](#constants-and-enums)                                                                   |
| 唯一のフィールドの名前が `TYPEDEF` である `class`                                   | pack を置ける任意の場所                                   | 型エイリアス：属性付きのフィールド型を再利用するためのもの   | [フィールドと型](#fields-and-types)                                                                    |
| `class X : HeaderFor<…>` / `: FieldsInjectInto<…>`                                  | プロジェクト、ホスト。ヘッダーは接続内にも置けます。      | pack ヘッダー / フィールドインジェクター                     | [pack から pack を組み立てる](#building-packs-from-packs)                                              |
| `class X : Stream` / `: File`                                                       | pack を置ける任意の場所                                   | 名前付きコンジット：フィールド型としての生のバイトストリーム | [ストリーム](#streams)                                                                                 |
| `class X : DateTimeDef` / `: TimeSpanDef` / `: Duration`                            | pack を置ける任意の場所                                   | 時間型                                                       | [フィールドと型](#fields-and-types)                                                                    |
| `class X : Modify<P>`                                                               | プロジェクト                                              | pack または pack ヘッダーのモディファイアー                  | [pack から pack を組み立てる](#building-packs-from-packs)、[記述の再利用](#reusing-descriptions)       |
| `interface X : Modify<C>`（`C` は接続）                                             | プロジェクト                                              | 接続モディファイアー：Actor、RPC メソッド、状態を追加し、状態を削除し、属性を置き換えます。 | [接続の Modify<>](#modify-for-connections)                                                           |
| `struct X : Host`                                                                   | プロジェクトの直下                                        | ホスト                                                       | [ホスト、言語、生成されたコード](#hosts-languages-generated-code)                                      |
| `struct X : Modify<H>`（`H` はホスト）                                              | プロジェクトの直下                                        | ホストモディファイアー                                       | [ホスト、言語、生成されたコード](#hosts-languages-generated-code)                                      |
| 分岐属性を持つ `struct`                                                             | 接続本体または Actor 本体                                 | 状態                                                         | [Actor、状態、分岐](#actors-states-branches)                                                           |
| インターフェイスを実装しない `struct`                                               | 接続本体の外                                              | 定数セット                                                   | [定数と列挙型](#constants-and-enums)                                                                   |
| `enum`                                                                              | 接続本体の外                                              | 列挙型（名前付き定数のセット）。`[Flags]` を付けるとビットフラグになります。 | [定数と列挙型](#constants-and-enums)                                                                   |
| `enum _DefaultMaxLengthOf`                                                          | プロジェクト                                              | プロジェクトの既定の長さ制限（列挙型ではない）               | [フィールドと型](#fields-and-types)                                                                    |
| `interface X : Connects<L, R>`                                                      | プロジェクトの直下                                        | 接続                                                         | [接続](#connections)                                                                                   |
| `interface X : VirtuallyConnects<L, R, PATH>`                                       | プロジェクトの直下                                        | 仮想接続                                                     | [仮想接続と中継](#virtual-connections-and-relays)                                                      |
| `interface X : Multiplex<(…)>`                                                      | プロジェクトの直下                                        | マルチプレクサー                                             | [多重化](#multiplexing)                                                                                |
| `interface X : Actor`                                                               | 接続本体、または接続本体の中で Actor をまとめるインターフェイス | Actor                                                  | [Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime)                                  |
| AdHoc の基底を持たない `interface`                                                  | 接続本体                                                  | Actor のグループ                                             | [Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime)                                  |
| AdHoc の基底を持たない `interface`                                                  | プロジェクト内のその他の場所                              | 定数セット                                                   | [定数と列挙型](#constants-and-enums)                                                                   |
| タプルを返すメソッド（たとえば `(L____________, Pong) Ping(PingReq r);`）           | 接続本体                                                  | RPC Actor                                                    | [Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime)                                  |
| `interface X : _<…>`                                                                | プロジェクト、ホスト、接続                                | Named Pack Set                                               | [Pack Set](#pack-sets)                                                                                 |
| ジェネリックの `interface F<SCOPE>`（型パラメーターは 1 つ）。通常はフィルター属性付き | プロジェクト、ホスト、接続                             | フィルターテンプレート                                       | [Pack Set](#pack-sets)                                                                                 |
| `interface X : IfSendingFrom<H, C>`、または項目がエンドポイントである `interface X : _<…>` | プロジェクト                                       | エンドポイント（1 つの接続を通じて送信する 1 つのホスト）、またはエンドポイントセット | [trim](#trims)                                                                                         |
| `interface X : Resumable<HOST, PACKS>`                                              | 接続本体                                                  | `HOST` が送信する `PACKS` の配信保証                         | [セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp)                                         |
| インスタンスフィールド                                                              | クラス                                                    | フィールド                                                   | [フィールドと型](#fields-and-types)                                                                    |
| `const` または `static` フィールド                                                  | クラス、構造体、またはインターフェイス                    | 定数                                                         | [定数と列挙型](#constants-and-enums)                                                                   |
| `/// <see cref="InCS"/>` とその他のマーカー                                         | ホストのドキュメントコメント                              | ホストの言語と実装設定                                       | [ホスト、言語、生成されたコード](#hosts-languages-generated-code)                                      |

<details>
<summary>例：この表を使う記述</summary>

次の有効な記述は、表のいくつかの行を使います。

```csharp
using org.unirail.Meta;

/// ショップの注文サービス。
namespace com.my.company
{
    public interface Shop                                  // プロジェクト
    {
        struct Limits                                      // 定数セット
        {
            public const byte MAX_ITEMS = 100;
        }

        enum Payment { Card, Cash }                        // 列挙型

        class Order                                        // pack
        {
            [MinMax(1, Limits.MAX_ITEMS)] byte items;      // フィールド（定数で制限）
            Payment                            payment;    // 列挙型を型とするフィールド
        }

        /// <see cref="InJAVA"/>
        struct Store : Host                                // ホスト
        {
            public class Receipt { ulong serial; }         // Store ホストの pack
        }

        /// <see cref="InTS"/>
        struct Browser : Host { }                          // ホスト

        interface Session : Connects<Browser, Store>       // 接続
        {
            [L____________<Paying, Order>]                 // 分岐
            struct Open { }                                // 状態

            [____________R<Open, Store.Receipt>]           // 分岐
            struct Paying { }                              // 状態
        }
    }
}
```

</details>

<a id="what-a-connection-body-may-hold"></a>
#### 接続本体に含められるもの

接続本体は、データではなく対話を記述します。接続本体には次のものを含められます：

- 状態、Actor、Actor をまとめるインターフェイス
- RPC メソッド
- 分岐が使う Named Pack Set とフィルターテンプレート
- pack ヘッダー（`HeaderFor`）
- 配信保証の宣言（`Resumable<…>`）

pack、列挙型、定数セットは、接続本体の外で宣言します。接続本体に次のいずれかがあると、実行は終了コード 22 で停止します：

- `HeaderFor` ではない `class`：「The class '…' (…) is declared inside the connection …. Inside a connection a class is a header only (`class X : HeaderFor<Pack>`): …」
- `enum`：「The enum '…' (…) is declared inside the connection …. Move it out of the connection body.」
- 分岐属性のない `struct`：「'…' (…) is declared inside the connection …: a connection body holds its actors, states and RPC methods only」

[接続](#connections)を参照してください。

```csharp
// ✗ 悪い例：接続内の pack - 終了コード 22
interface Chat : Connects<Client, Server>
{
    class Message { string text; }
    [l____________<Message>]
    struct Talk { }
}

// ✓ 良い例：pack はプロジェクト内（またはホスト内）に置き、接続は名前を示すだけ
class Message { string text; }

interface Chat : Connects<Client, Server>
{
    [l____________<Message>]
    struct Talk { }
}
```

<a id="the-four-roles-of-a-struct"></a>
### 構造体の 4 つの役割

pack は常に `class` であり、`struct` になることはありません。構造体は 4 つの役割のうち正確に 1 つを持ち、AdHocAgent は次のように役割を識別します。

| 役割                | AdHocAgent が識別する方法                      | 置ける場所                         | 制約                                                                       |
|:--------------------|:-----------------------------------------------|:-----------------------------------|:---------------------------------------------------------------------------|
| 状態                | 分岐属性を 1 つ以上持つ                        | 接続本体または Actor 本体          | 空である必要がある：フィールド、メソッド、入れ子の型を持たない（持つ場合は終了コード 22） |
| ホスト              | `Host` を実装する                              | プロジェクトのインターフェイスの直下 | -                                                                        |
| ホストモディファイアー | `Modify<H>` を実装する（`H` はホスト）      | プロジェクトのインターフェイスの直下 | -                                                                        |
| 定数セット          | インターフェイスを実装しない                   | 接続本体の外の任意の場所           | `const` フィールドと `static` フィールドのみ                               |

1 つの例で 3 つの役割を示します。

```csharp
public interface Shop
{
    struct Limits { public const byte MAX_ITEMS = 100; }   // 定数セット：インターフェイスなし
    struct Store : Host { }                                // ホスト：Host を実装し、プロジェクトの直下にある

    interface Session : Connects<Browser, Store>
    {
        [L____________<Paying, Order>]                     // 状態：分岐属性を持つ
        struct Open { }                                    // ...かつ空である
        // ...
    }
}
```

pack は決して構造体ではありません：✗ `struct Reading { float value; }` · ✓ `class Reading { float value; }`。

構造体のその他の使い方は、すべてエラーです：

- 接続本体または Actor 本体の外にある、分岐属性を持つ構造体：「The State '…' (line …) must be declared inside a Connection/Actor body.」（終了コード 22）。
- 接続本体の中にある、分岐属性を持たない構造体：「… is declared inside the connection …」（終了コード 22）。
- 別のインターフェイスを実装する構造体、または `Host` を実装するがプロジェクトの直下にない構造体：「The struct … (…) implements interfaces, so it is not a constants set, and it is not a host either. A host is declared directly in the project: `struct X : Host { }`; a modifier of a host: `struct X : Modify<OtherHost> { }`.」
- ホストは常に構造体です。`interface X : Host` はホストを宣言しません。AdHocAgent はこれを無視し、メッセージを表示しません。

時間型にも同じ規則が適用されます。`DateTimeDef`、`TimeSpanDef`、`Duration` を実装するのは `class` だけです。構造体がこれらを実装すると、AdHocAgent は同じ方法でその構造体を拒否します（「The struct … implements interfaces, so it is not a constants set, and it is not a host either」）。

<a id="naming-rules-for-description-entities"></a>
### 記述エンティティの命名規則

記述内の名前は、各ターゲット言語のコードの名前になります。このため、名前はこれらすべての言語で有効である必要があります。

| 規則                                                                                                                                        | AdHocAgent の動作                                                                                                                                                                                                        |
|:--------------------------------------------------------------------------------------------------------------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 名前の先頭と末尾には `_` を使えません（`key_`、`_id`）。唯一の例外は、特別な `enum _DefaultMaxLengthOf` です。                             | 停止：「A name cannot start or end with `_`: rename … (line …).」                                                                                                     |
| 名前には、C#、C++、Java、TypeScript、Rust、Go のキーワード、および `arguments`、`eval`、`undefined` を使えません。チェックでは大文字と小文字を区別します。 | 停止：「The name … (…) is a keyword in a language AdHoc generates code in. Rename it, for example to ….」 |
| メンバーには、それを囲むクラスまたは構造体の名前を使えません。                                                                              | C# コンパイラーが実行を停止：エラー CS0542、「member names cannot be the same as their enclosing type」                                                                                                                  |
| 同じ親を持つ pack は、大文字と小文字の違い以外でも異なる必要があります（`Status` と `STATUS`）。                                           | 停止：「Cross-platform naming conflict」。大文字と小文字を区別しないファイルシステムでは、2 つの pack の Java クラスが互いを上書きします。 |
| プロジェクトの直下または接続内で宣言した pack には、親の名前を付けないでください。                                                          | 警告：「The pack … (…) has the name of the pack … it is nested in, which Java does not allow: the generated code names it …」。最初の小文字が大文字になります（`Endianness` は `ENdianness` になります）。 |
| 入れ子の pack または列挙型には、外側のスコープにある型の名前を付けないでください。                                                          | 警告：「… (…) hides …: inside … the name … now means …, so a field there typed … gets …, not …. Rename one of them.」                                                                                                     |
| Actor には予約名があります（`Actor0`、`Connection`、`OnReceived`、...）。                                                                  | [Actor、状態、分岐](#actors-states-branches)を参照してください                                                                                                                                                          |

キーワードの一覧には 6 つの言語のキーワードが含まれるため、一部の一般的な単語は使えません：`type`、`number`、`function`、`var`、`let`、`final`、`native`、`transient`、`declare`、`match`、`loop`、`fn`、`chan`、`select`。このような単語を使い続けるには、1 文字の大文字と小文字を変えます。たとえば、AdHoc 自身のプロトコルは、`Type tYpe;` と `string namespacE;` というフィールドを宣言しています。

```csharp
class Item
{
    // ✗ 悪い例                           ✓ 良い例
    // int _id;    （先頭の _）           int id;
    // int key_;   （末尾の _）           int key;
    // int type;   （TS のキーワード）    int tYpe;     または  int kind;
    // int match;  （Rust のキーワード）  int mAtch;    または  int found;
}

// ✗ 悪い例：大文字と小文字だけが異なる 2 つの pack を並べて置く - Java ファイルが衝突する
// class Status { … }   class STATUS { … }
```

<a id="comments-in-a-description"></a>
### 記述内のコメント

エンティティについて書いたテキストは、そのエンティティとともに各言語の生成されたコードに入ります：

- 宣言の前のコメント（`///`、`/** */`、または `//`）は、生成されたクラス、フィールド、または定数のドキュメントになります。C# では XML ドキュメント、Java では Javadoc、TypeScript では JSDoc になります。
- 宣言行の末尾にある `//` コメントは、生成された行の末尾のコメントになります。
- 名前空間のドキュメントコメントは、プロジェクトのドキュメントの前に置かれます。
- 言語マーカー（`<see cref="InCS"/>`）または番号テーブルを含むドキュメントコメントのブロックは、ドキュメントではなく構成です。ホストについてのテキストは、別のブロックに書きます。

各コメントが置かれる場所と、各言語でのエスケープの方法については、[pack](#packs) を参照してください。

<a id="doc-comment-directives--with--or--"></a>
#### ドキュメントコメントのディレクティブ：`+` または `-` 付きの `<see cref="…"/>`

pack、ホスト、または接続のドキュメントコメントでは、`<see cref="…"/>` は参照ではなく指示になることがあります。`/>` の直後にある `+` または `-` は、その指示を変えます。

| ドキュメントコメントの場所 | `<see cref="…"/>` の意味                                                                                                                                                                | 章                                                                  |
|:----------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|:--------------------------------------------------------------------|
| pack                  | 直後に `+`：参照先の pack またはフィールドのフィールドを、この pack に追加します。<br>`-`：これらのフィールドを削除します。<br>マークなし：通常の参照 | [pack から pack を組み立てる](#building-packs-from-packs)           |
| ホスト                | 言語マーカー。<br>その後の最大 2 文字の `+`/`-` で、具象コードか抽象コードか、およびハッシュと等価性のオンかオフかを選択します。<br>マーカーの後の参照は、その設定を適用するエンティティを示します。 | [ホスト、言語、生成されたコード](#hosts-languages-generated-code)   |
| 接続                  | `+` の有無にかかわらず：参照先の接続の状態、または 1 つの状態を、この接続にコピーします。<br>`SwapHosts{…}`：両側を入れ替えてコピーします。<br>`-`：コピーした状態を含めません。 | [接続](#connections)                                                |

それぞれの例を示します。

```csharp
/// <see cref="UserTier"/>+          pack：UserTier のフィールドを Account に加える
class Account { string login; }

/// <see cref="InCS"/>               ホスト：具象の C#
/// <see cref="InTS"/>-              ...と抽象の TypeScript
struct Server : Host { }

/// <see cref='SwapHosts{Chat.Talk}'/>   接続：Chat.Talk の状態を、両側を入れ替えてコピーする
interface BotTalk : Connects<Chat.Hub, Bot> { /* ... */ }
```

pack の先頭のドキュメントコメントでは、`<see cref>` がフィールドのディレクティブになるのは、`/>` の直後に `+` または `-` がある場合だけです。マークがなければ、それは通常の参照、つまりドキュメントです。次の行は両方のケースを示します。各行は、pack のドキュメントコメントの唯一の行であるとします。

```text
/// Fields of <see cref="UserTier"/> plus a login.     参照：ドキュメントは「Fields of UserTier plus a login.」になる
/// <see cref="UserTier"/>+                            ディレクティブ：UserTier のフィールドが pack に入る
/// <see cref="UserTier"/>- the tier                   ✗ これもディレクティブ：UserTier のフィールドが削除される
/// <see cref="UserTier"/> - the tier                  ✓ - の前に空白がある：再び通常の参照になる
```

プロジェクトのインターフェイスのドキュメントコメントは、3 つ目のケースです。ここは参照を置く場所ではありません。

> [!WARNING]
> プロジェクトのインターフェイスのドキュメントコメントには、通常のテキストだけを書きます。AdHocAgent は、プロジェクトのインターフェイスの直前にある `<see cref>` を含むブロックを、古い形式の番号テーブルとして読み取ります。ファイルを書き直すとき、AdHocAgent はこのブロックを削除します。別のプロジェクトから個々の宣言を取得するには、プロジェクトの基底リストに `_<…>` を置きます（[記述の再利用](#reusing-descriptions)）。
>
> `public interface Shop : Shared` の直上のドキュメントコメントについて、2 つの書き方を示します。
>
> ```text
> /// The order service. Uses <see cref="Shared"/>.     ✗ 次の実行でブロックが削除される
> /// The order service. Uses the Shared project.       ✓ 通常のテキストは残る
> ```

<a id="the-numbers-tables-at-the-top-of-the-file"></a>
### ファイル先頭の番号テーブル

最初の実行で、AdHocAgent はプロジェクトのインターフェイスの直前に 2 つのドキュメントコメント（`/** packs` と `/** project`）を書き込みます。その後は、実行のたびにこれらを更新します。テーブルには次のものが含まれます：

- 実行から次の実行まで同一性を保つ必要がある各エンティティの番号：プロジェクト、そのホスト、接続、Actor、状態、pack
- 送信可能な各 pack のワイヤー ID

テーブルの下のコードには番号がないため、宣言を移動、並べ替え、名前変更しても、ワイヤー上では何も変わりません。pack テーブルの 1 行を示します。

```csharp
    /** packs
        <see cref='Client.SignIn'/>Ć            0     client | auth
    */
```

ここで、`<see cref='Client.SignIn'/>` は pack を示します。`Ć` はその識別番号、`0` はワイヤー ID、`client | auth` はタグです。

テーブルについて、できることとできないことは次のとおりです：

- ✓ IDE の名前変更コマンドで、エンティティの**名前を変更**します。このコマンドは、テーブル行の参照の名前も変更します。✗ エンティティの名前を手で変更すると、その行を修正するまで次の実行は停止します。
- ✓ pack の番号の後に**タグを書きます**。タグは、分岐が pack を選択するために使える単語です。このテキストは、テーブルの中で自分のものである唯一の部分です。
- ✗ **番号は決して編集しないでください。** 分岐属性の後にある `/*Ā*/` などの短いブロックコメントも、決して編集しないでください。これらのコメントは分岐を識別し、コード内に残る唯一のマークです。

フィールドには番号がありません。フィールドの位置が、ワイヤー上でそのフィールドを識別するからです。その結果、同じ種類の 2 つのフィールドを入れ替えると、pack のワイヤー形式が変わります（[値がバイトになるしくみ](#how-values-become-bytes)）。テーブル、タグ、テーブルが正しく保たれるしくみについては、[番号テーブル](#numbers-tables)を参照してください。

---

<a id="packs"></a>
## pack

*モデル：プロジェクト → ホスト → 接続 → Actor → 状態 → 分岐 → **pack** → フィールド → バイト*

**pack** は、AdHoc があるホストから別のホストへ送信するデータの単位です。ホストが送信または受信するデータは、すべて pack です。pack は記述の中で C# の `class` として宣言し、そのクラスのインスタンスフィールドが、pack が運ぶデータになります。

pack を送信または受信する各ホストについて、ジェネレーターは、そのホストの各言語で pack の型を作成します。また、pack をソケットバッファーに書き込み、そこから読み戻すコードも作成します。

この章では、pack そのものについて次の内容を説明します：

- pack を宣言できる場所
- pack の入れ子のしくみ
- 記述のどのクラスがワイヤー上の pack で、どのクラスがジェネレーターを補助するだけなのか
- 空の pack
- 自分のドキュメントが生成されたコードに入るしくみ

フィールドとその型は、[フィールドと型](#fields-and-types)で説明しています。pack 内の定数と列挙型は、[定数と列挙型](#constants-and-enums)で説明しています。pack のバイトレイアウトは、[値がバイトになるしくみ](#how-values-become-bytes)で説明しています。

<a id="what-a-pack-contains"></a>
### pack の内容

pack クラスには、4 種類のメンバーを含めることができます。

| メンバー                  | 内容                                                                                                                               | 詳細                                        |
|:--------------------------|:-----------------------------------------------------------------------------------------------------------------------------------|:--------------------------------------------|
| インスタンスフィールド：`int x;` | データ。pack の各インスタンスとともにワイヤーに載ります。                                                                   | [フィールドと型](#fields-and-types)         |
| `const` または `static` フィールド | 生成された pack 型の定数。送信されることはありません。                                                                    | [定数と列挙型](#constants-and-enums)        |
| 入れ子の `class`          | 別の pack、または別の種類のクラス（[pack になるクラス](#which-classes-are-packs)を参照してください）。完全名は、この pack の名前で始まります。 | [入れ子の pack](#nested-packs)              |
| 入れ子の `enum`           | 列挙型。この pack でも他のどの場所でも、フィールドの型として使えます。                                                             | [定数と列挙型](#constants-and-enums)        |

データになるのは、インスタンスフィールドだけです。定数と入れ子の宣言だけを含む pack には、データがありません。そのような pack は[空の pack](#empty-packs) です。

> [!IMPORTANT]
> **フィールドの順序は pack の一部です。** ワイヤー上のフィールドには番号もタグもないため、受信側は位置でフィールドを識別します。フィールドは種類ごとのグループにまとめられ、グループ内では、同じ幅のフィールドが宣言の順序を保ちます。デプロイ済みの pack でこのようなフィールドの順序を変えると、その pack を送信または受信するすべてのホストで pack が変わります。
>
> ```csharp
> class Position { float lat; float lon; }   // デプロイ済み
> class Position { float lon; float lat; }   // ✗ 古いホストは lon を lat として読む
> ```
>
> 新しいフィールドも pack を変えます。詳細については、次を参照してください。
>
> - [値がバイトになるしくみ](#how-values-become-bytes)：レイアウト
> - [pack から pack を組み立てる](#building-packs-from-packs)：他の pack から作成した pack における、フィールドの最終的な順序
> - [プロトコルの進化](#evolving-a-protocol)：デプロイ済みの pack を変更する方法

<a id="where-a-pack-may-be-declared"></a>
### pack を宣言できる場所

プロジェクト内の次の場所で、pack を宣言できます。

| 場所                                                                  | 意味                                                                                                                                                                                                                                                            |
|:----------------------------------------------------------------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| プロジェクトのインターフェイスの直下                                  | 共通の pack：すべてのホストが送信または受信できます。                                                                                                                                                                                                           |
| ホスト内（`struct Server : Host`）                                    | そのホストの pack。ホストの生成されたコードへの影響については、[ホスト、言語、生成されたコード](#hosts-languages-generated-code)を参照してください。                                                                                                            |
| 別の pack 内                                                          | 入れ子の pack（次のセクション）                                                                                                                                                                                                                                 |
| 定数セット内（基底を持たない `struct` または `interface`）             | 名前付きグループ内の pack。[定数と列挙型](#constants-and-enums)を参照してください。                                                                                                                                                                            |
| 接続内（`interface X : Connects<…>`）                                 | **許可されていません。** 接続本体で許可されるクラスは、pack ヘッダー（`HeaderFor`、[pack から pack を組み立てる](#building-packs-from-packs)を参照してください）だけです。その他のクラスや列挙型があると、AdHocAgent は終了コード 22 で停止します（[接続](#connections)を参照してください）。 |

`AdHocAgent` が新しいユーザー向けに書き出すプロジェクトは、最初の 2 つの場所を示しています：

- `Message` は共通の pack です。
- `Welcome` は `Server` の pack です。
- `SignIn` は `Client` の pack です。

接続は、各側が送信する pack を宣言します。

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface MyProject
    {
        class Message{ }                // 共通の pack。すべてのホストが使える

        /// <see cref="InCS"/>
        struct Server : Host
        {
            public class Welcome{ }     // Server に属する
        }

        /// <see cref="InTS"/>
        struct Client : Host
        {
            public class SignIn{ }      // Client に属する
        }

        interface Chat : Connects<Client, Server>
        {
            [L____________<Talk, Client.SignIn>]
            struct Start { }

            [l____________<Message>]
            [____________r<(Message, Server.Welcome)>]
            struct Talk { }
        }
    }
}
```

C# コンパイラーは記述を通常の C# コードとしてコンパイルするため、C# のアクセス規則が適用されます：

- プロジェクトのインターフェイスのメンバーは、既定で public です。
- `struct` または `class` のメンバーは、既定で private です。

接続または別のホストが `struct` または `class` 内の pack を参照する場合は、上の `Server.Welcome` のように、その pack を `public` にします。

```csharp
struct Server : Host
{
    class Welcome { }           // ✗ private：接続内の [____________r<Server.Welcome>] はコンパイルされない（CS0122）
    public class Welcome { }    // ✓
}
```

名前は[記述ファイル](#the-description-file)の規則に従います。たとえば、pack には pack と同じ名前のメンバーを含めることはできず、一部の単語は予約されています。

フィールドを持つ pack については、ジェネレーターがクラスを作成します。このクラスには次のものが含まれます：

- pack のワイヤー ID
- フィールドごとに 1 つのプロパティ
- ランタイムのシリアライザーとパーサーのインターフェイス

<details>
<summary>C# で生成されるクラス</summary>

C# での短縮した例を示します。

```csharp
public partial class TeamCoordination : IEquatable<TeamCoordination>,
                                         AdHoc.Connection.Receiver.BytesDst,     // 受信バッファーから解析される
                                         AdHoc.Connection.Transmitter.BytesSrc   // 送信バッファーにシリアル化される
{
    public int __id => __id_;
    public const int __id_ = 4;                     // ワイヤー上の pack の ID

    public uint team_id { get; set; } = (uint) 0;
    public string? objective { get; set; } = null;
    // ... その他のフィールド、等価性、ハッシュ、シリアライザー、パーサー
}
```

</details>

pack のフィールドデータが 8 バイトに収まる場合、ジェネレーターはクラスではなく値型を作成します。[値がバイトになるしくみ](#how-values-become-bytes)の Value Pack を参照してください。

ホストと言語ごとに、具象クラスか、自分のコードが実装する抽象型かを選択します（[ホスト、言語、生成されたコード](#hosts-languages-generated-code)）。完全に抽象的な pack は、C# と Java ではインターフェイス、TypeScript と Dart では抽象クラスになります。一部のフィールドが具象である pack は、抽象クラスになります。

<a id="nested-packs"></a>
### 入れ子の pack

pack の中で宣言したクラスは、別の pack です。入れ子が与えるのは修飾名だけで、それ以外のすべての点で、入れ子の pack は独立しています：

- 入れ子の pack は、自身のフィールドを持ちます。
- 分岐が入れ子の pack を選択する場合、入れ子の pack は自身のワイヤー ID を受け取ります。
- 入れ子の pack が親のデータの一部になることはありません。

データが入れ子になるのは、フィールドを通じてだけです。フィールドの型が pack の場合、そのフィールドは親の中でその pack の完全なインスタンスを運びます（[フィールドと型](#fields-and-types)を参照）。

```csharp
// ✗ 悪い例：これで住所が Order と一緒に送信されると考えないこと。Address は Order 内で宣言されているだけ
class Order
{
    uint id;
    class Address { string city; }
}

// ✓ 良い例：この pack の型のフィールドが、すべての Order の中でそれを運ぶ
class Order
{
    uint    id;
    Address ship_to;
    public class Address { string city; }   // 入れ子が与えるのは Order.Address という名前だけ
}
```

![2 つの列があります。左の列は宣言の入れ子を示します：クラス PlayerAction はクラス StateUpdate の宣言を含みます。これらは ID 1 と ID 2 を持つ 2 つの別々の pack になり、各 pack は別々に送信されます。右の列はフィールドへの埋め込みを示します：クラス Order はフィールド Address ship_to を持ちます。ワイヤーに載る pack は 1 つで、Order のバイトの中に Address のバイトがあります。](docs/img/dev-04-nesting-vs-embedding.ja-JP.svg)

<details>
<summary>例：入れ子の pack と入れ子の列挙型</summary>

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface Game
    {
        /// <see cref="InCS"/>
        struct Server : Host
        {
            public class PlayerAction
            {
                byte action_type;
                int  action_id;
                Kind kind;                         // フィールド型として使う入れ子の列挙型

                public enum Kind : byte { Move, Attack, Chat }

                public class StateUpdate           // PlayerAction.StateUpdate という名前の独立した pack
                {
                    ushort state_id;
                    bool   is_active;
                }
            }
        }

        /// <see cref="InTS"/>
        struct Client : Host { }

        interface Channel : Connects<Client, Server>
        {
            [____________r<(Server.PlayerAction, Server.PlayerAction.StateUpdate)>]
            struct Start { }
        }
    }
}
```

</details>

pack は任意の深さまで入れ子にでき、列挙型も同じ方法で pack の中に入れ子にできます。生成されたコードは入れ子を保ちます：C# では、`PlayerAction.StateUpdate` は `PlayerAction` 内の partial クラスです。

各 pack のコードは別々のファイルに入り、ファイル名は名前の間に `_` を入れた pack のパスです。たとえば、プロジェクトレベルの pack `PlayerAction` 内にある `GameStateUpdate` 内の pack `ChatMessage` は、ファイル `PlayerAction_GameStateUpdate_ChatMessage.cs` になります。

pack は**スコープ**でもあります：分岐または Pack Set は、pack をその入れ子の pack すべてと一緒に選択できます。その結果、自分の pack の入れ子によって、このような選択に含まれるものが決まります。[Pack Set](#pack-sets) を参照してください。

<a id="which-classes-are-packs"></a>
### pack になるクラス

記述内のすべてのクラスが、ワイヤー上の pack になるわけではありません。AdHocAgent は、各クラスの種類を、そのクラスが実装するものと含むものから決めます。分岐が送信できるのは**送信可能**な pack だけです。その他の種類はコンパイル時の構文要素です：一部はフィールド型にできますが、単独では送信できません。

![左にクラス宣言があり、矢印が可能な結果を指しています。インスタンスフィールドを持つ通常のクラスは、送信可能な pack になります。インスタンスフィールドのないクラスは、分岐が送信する場合は空の pack になり、どの分岐も送信しない場合は定数セットになります。TYPEDEF という名前のフィールドを 1 つだけ持つクラスは、型エイリアスになります。DateTimeDef、TimeSpanDef または Duration を実装するクラスは、時間型になります。FieldsInjectInto、HeaderFor または Modify を実装するクラスは、合成の構文要素になります。送信可能な結果はオレンジ色です。コンパイル時の結果は灰色です。](docs/img/dev-04-class-kinds.ja-JP.svg)

| `class` の条件                                        | 種類                           | 分岐が送信できる     | フィールド型にできる                             | 詳細                                                    |
|:------------------------------------------------------|:-------------------------------|:---------------------|:-------------------------------------------------|:--------------------------------------------------------|
| インスタンスフィールドを持つ                          | pack                           | はい                 | はい                                             | この章、[フィールドと型](#fields-and-types)             |
| インスタンスフィールドを持たず、分岐が送信する        | 空の pack                      | はい                 | はい（`bool` として）                            | [空の pack](#empty-packs)                               |
| インスタンスフィールドを持たず、どの分岐も送信しない  | 定数セット                     | いいえ               | `bool` としてのみ（[空の pack](#empty-packs) を参照） | [定数と列挙型](#constants-and-enums)               |
| `TYPEDEF` という名前のフィールドをちょうど 1 つ持つ   | 型エイリアス（TYPEDEF）        | いいえ               | はい                                             | [フィールドと型](#fields-and-types)                     |
| `DateTimeDef`、`TimeSpanDef` または `Duration` を実装する | 時間型                     | いいえ               | はい                                             | [フィールドと型](#fields-and-types)                     |
| `FieldsInjectInto<…>` を実装する                      | フィールドテンプレート         | いいえ               | いいえ                                           | [pack から pack を組み立てる](#building-packs-from-packs) |
| `HeaderFor<…>` を実装する                             | pack ヘッダー                  | いいえ               | いいえ                                           | [pack から pack を組み立てる](#building-packs-from-packs) |
| `Modify<…>` を実装する                                | 既存エンティティのモディファイアー | いいえ           | いいえ                                           | [記述の再利用](#reusing-descriptions)                   |

名前付き `Stream` pack と名前付き `File` pack（`class X : Stream { }`）は別のケースで、[ストリーム](#streams)で説明します。

この表から次の規則が導かれます：

- 分岐が送信可能でない型を挙げると、AdHocAgent はメッセージを出して停止します。TYPEDEF の場合、メッセージは次のとおりです：「*… is a TYPEDEF, not a pack: it cannot be sent by itself. Send a pack with a field of this type.*」同じチェックは、decimal 定義、時間型、フィールドテンプレート、ヘッダー、定数セット、列挙型、モディファイアーにも適用されます。メッセージは型の種類を示します：

  ```csharp
  class Money { [Decimal(19, 4)] decimal TYPEDEF; }   // 型エイリアス

  class Price { Money amount; }                       // ✓ エイリアスはフィールド型になる

  [l____________<Money>]                              // ✗ 停止：Money は pack ではないため、単独では送信できない
  [l____________<Price>]                              // ✓ Money を保持する pack を送信する
  ```
- スコープによる選択（`@Project`、`@Host`、pack スコープ、Pack Set のフィルター）は送信可能な pack だけを集め、その他のクラスはメッセージなしでスキップします。[Pack Set](#pack-sets) を参照してください。
- 送信可能な pack がワイヤー ID を受け取るのは、分岐がその pack を選択する場合だけです。フィールド型としてだけ使う pack は親の中に入り、自身の ID を必要としません。番号付けについては、[番号テーブル](#numbers-tables)を参照してください。

<a id="empty-packs"></a>
### 空の pack

**空の pack** は、インスタンスフィールドを持たない送信可能な pack です。ただし、定数と入れ子の宣言を含むことはできます。空の pack はデータを運ばず、届いたこと自体が唯一の情報です。このため、空の pack は、イベントや、ある状態から別の状態への変化を知らせる通常の方法です。

```csharp
/// <see cref="InCS"/>
struct Server : Host
{
    /// クライアントを対話の次の状態に招待します。
    public class Invitation { }     // 空の pack：接続の分岐がこれを送信する
}
```

**生成されたコード。** ワイヤーに載るのはワイヤー ID だけで、オブジェクトは作成しません。空の pack は pack 引数なしで送信および受信します。AdHoc 自身のプロトコルから取った次の例では、`Server.Invitation` が空の pack です：

```java
// サーバーが送信する（Java）
transmitter.send_Server_Invitation(conn);
```

```csharp
// agent が受信する（C#）：ハンドラーは pack を受け取らない
Actor0.State.VersionMatching.OnReceiveD.Server_Invitation.handlers += (conn, actor, transmitter) => { /* ... */ };
```

インスタンスフィールドのないクラスが空の pack になるのは、分岐がそれを送信する場合だけです。どの分岐も空のクラスを送信しない場合、AdHocAgent はそのクラスを自動的に定数セットにします。このようなクラスには、ワイヤー ID も生成された pack もありません（[定数と列挙型](#constants-and-enums)を参照）。送信しないグループに入れ子の宣言をまとめておくには、意図的に定数セットを宣言します。

<a id="an-empty-pack-as-a-field-type"></a>
#### フィールド型としての空の pack

フィールドの型が空の pack の場合、そのフィールドが運べるのは「あり」か「なし」だけです。このため、AdHocAgent は型を `bool`（`true` = あり）に置き換え、警告を表示します：

```text
WRN  Empty pack used as field datatype – replaced with `bool`
```

置き換えてもフィールドの形は保たれます：

```csharp
class Empty { }

class Degenerate
{
    Empty                empty;          // bool
    Empty?               empty_Q;        // null 許容 bool：null、false、true
    [D(3)] Empty[]       arr3_empty;     // 3 つの bool の配列
    Map<int, Empty>      map_int_empty;  // Map<int, bool>
}
```

| 空の pack の使い方                     | 結果                                                                                                                                                                                                                         |
|:---------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| フィールド型、配列の要素、`Map` の値   | `bool` に置き換え、上記の警告を表示                                                                                                                                                                                          |
| `Map` のキー                           | エラー：「*The Map field … is keyed by …, a pack without fields: all its values are equal, so it cannot tell keys apart. Give the map another key type.*」                                                                   |
| `Set` の要素                           | エラー：「*The Set field … holds …, a pack without fields: all its values are equal, so the Set can hold one item and the null only - it is a Set of `bool`. Use a bool field instead.*」AdHocAgent は `Set<bool>` も拒否します |

分岐がそのクラスを送信する必要はありません。どの分岐も空のクラスを送信しない場合、そのクラスは定数セットになり、ジェネレーターは通常どおりその定数を生成します。その場合でも、この型のフィールドは `bool` のままです。`struct` または `interface` の定数セットは、フィールド型にできません。[定数と列挙型](#constants-and-enums)を参照してください。

pack ヘッダー、フィールドテンプレート、時間型、名前付き `Stream`/`File` pack にも、自身のフィールドはありません。これらは空の pack ではなく、`bool` への置き換えは適用されません。

<a id="documentation-in-the-generated-code"></a>
### 生成されたコード内のドキュメント

記述内でエンティティについて書いたテキストは、そのエンティティと一緒に、すべての言語の生成されたコードに入ります。テキストは C# のコメントとして 1 回だけ書きます。AdHocAgent はそれを対象の各言語向けにレンダリングします：

- Java 向けの javadoc
- TypeScript 向けの JSDoc
- C# 向けの XML ドキュメント

![記述内の pack の上にあるドキュメントコメントが AdHocAgent に入ります。AdHocAgent はそれを 3 回レンダリングします：Java 向けの javadoc、TypeScript 向けの JSDoc、C# 向けの XML ドキュメントとしてです。3 つのレンダリング結果はそれぞれ、その言語の生成されたクラスの上にあります。](docs/img/dev-04-doc-flow.ja-JP.svg)

<a id="which-comments-are-documentation"></a>
#### ドキュメントになるコメント

| 記述内のコメント                                                                       | 結果                                                     |
|:---------------------------------------------------------------------------------------|:---------------------------------------------------------|
| 宣言の直上にある `///` 行または `/** … */` ブロック                                    | 生成された宣言のドキュメント                             |
| 宣言の上にある通常の `//` 行（前の宣言より後）                                         | これもドキュメント（行ごとに結合）                       |
| 宣言自身の行末にある `//` コメント                                                     | 生成された行の末尾のコメント                             |
| 言語マーカー（`<see cref="InCS"/>` …）または番号テーブルを含むドキュメントブロック     | ドキュメントではない：構成であり、コピーされない         |

```csharp
/// <summary>プレイヤーのルーム参加リクエスト。</summary>
/// <remarks>サーバーは <c>JoinReply</c> で応答します。</remarks>
public class JoinRoom
{
    /// 参加するルーム。0 は空いている任意のルームを意味します。
    uint    room_id;
    string? password;   // 省略可能、最大 255 文字
}
```

<details>
<summary>C# と Java で生成されたドキュメント</summary>

生成された C# のコードには、両方のコメントが入ります。（この例では、生成されたコードのマーカーコメントは示していません。）

```csharp
/// <summary>
/// プレイヤーのルーム参加リクエスト。
/// </summary>
/// <remarks>
/// サーバーは <c>JoinReply</c> で応答します。
/// </remarks>
public partial class JoinRoom : IEquatable<JoinRoom>, AdHoc.Connection.Receiver.BytesDst, AdHoc.Connection.Transmitter.BytesSrc
{
    /// <summary>
    /// 参加するルーム。0 は空いている任意のルームを意味します。
    /// </summary>
    public uint room_id { get; set; } = (uint) 0;

    public string? password { get; set; } = null;  //省略可能、最大 255 文字
```

生成された Java のコードには、同じテキストが javadoc として入ります：

```java
/**
 * プレイヤーのルーム参加リクエスト。
 * <p>
 * サーバーは <code>JoinReply</code> で応答します。
 */
```

</details>

<a id="where-the-documentation-of-each-entity-goes"></a>
#### 各エンティティのドキュメントの行き先

| 記述内                                    | 生成されたコード内                                                                                                                                                    |
|:------------------------------------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| pack                                      | そのクラス（Value Pack の場合：その型、pack の呼び出し、`Pack.Nullable`）。<br>状態内の pack のハンドラー：`OnReceived.Pack` と `OnSerialized.Pack`                  |
| フィールド                                | そのプロパティと、そのフィールドを読み取り、書き込み、記述するすべての生成メンバー（`Pack.field__` とその定数も含む）                                                 |
| 列挙型とそのメンバー                      | 列挙型とその定数                                                                                                                                                      |
| ホスト、プロジェクト                      | ホストのファイル                                                                                                                                                      |
| 接続、Actor、状態                         | `Connection` クラス、Actor クラス、状態クラス                                                                                                                         |
| RPC メソッドをまとめるだけのインターフェイス | どこにも入らない：生成されたコードに自身のクラスがない                                                                                                             |

<a id="how-the-text-is-rendered"></a>
#### テキストのレンダリング方法

- **エスケープ。** AdHocAgent は各言語向けにテキストをエスケープします。このため、テキストに `<`、`&`、`*/`、`@`、`\u` を書くことができます。これらの文字は、生成されたコメントやその周りのコードを壊しません。
- **構造。** `<summary>` と `<remarks>` は位置を保ちます：
  - C# では、最初のセクションが summary になり、その後のセクションは remarks になります。
  - Java と TypeScript では、セクションは段落になります。

  `<para>` は段落になります。`<c>` と `<code>` はコードになります：C# では `<c>`、Java では `<code>`、TypeScript ではバッククォートです。
- **参照。** `<see cref="UserTier"/>` のようなテキスト内の参照は、その参照先の名前になり、コードフォントで表示されます。エンティティの名前の付け方は言語ごとに異なるため、名前は書いたとおりのまま残ります。
- **ディレクティブ。** 合成ディレクティブは、マークの付いた参照です：`<see cref="Pack.field"/>+` または `<see cref="Pack.field"/>-`。ディレクティブとその行の残りは、ドキュメントに入りません。マークは `/>` の直後に置く必要があります：

  ```csharp
  /// ユーザーのアカウント。
  /// <see cref="UserTier"/>+ ティアのフィールドを追加     ← この行全体が生成されたドキュメントから消える
  class Account { string login; }
  ```
- **フィルター。** Pack Set の `[KeepDoc]` フィルターと `[SkipDoc]` フィルターは、このテキストで pack を選択します。このため、pack のドキュメントコメント内の 1 つの単語が、どの分岐がその pack を送信するかを決めることがあります。[Pack Set](#pack-sets) を参照してください。

<a id="pitfalls-of-documentation-comments"></a>
#### ドキュメントコメントの落とし穴

> [!WARNING]
> **pack のドキュメントでは、誤って `/>` の直後に `+` や `-` を置かないでください。** このマークは参照を合成ディレクティブにします：
>
> - `<see cref="UserTier"/>` は通常の参照です。名前になります。
> - `<see cref="UserTier"/>+` は `UserTier` のフィールドを pack にインポートします。
> - `<see cref="UserTier"/>-` はこれらのフィールドを削除します。
>
> 参照の直後のダッシュもディレクティブになります。たとえば `<see cref="UserTier"/>- the tier` です。ダッシュの前にはスペースを入れます。[pack から pack を組み立てる](#building-packs-from-packs)を参照してください。

- **ホストのドキュメントは、その構成と分けておきます。** ドキュメントブロックに言語マーカーが含まれる場合、ブロック全体が構成になり、AdHocAgent はそのテキストをコピーしません。ホストについてのテキストは、別のドキュメントブロックに書きます：
  
  ```csharp
  /// プレイヤーの接続を受け入れ、ゲームのルームを実行します。
  /**
      <see cref="InCS"/>
      <see cref="InJAVA"/>-
  */
  struct Server : Host { }
  ```

- **独立した `//` のメモもドキュメントになります。** 前の宣言とこの宣言の間にあるすべての `//` 行は、空行をはさんでいても、この宣言のドキュメントになります。その結果、`// ==== Headers ====` のような pack の上のセクションバナーは、その pack の生成されたドキュメントに入ります。このようなバナーは `#region` 名として書きます：region 名はコメントではなく、ドキュメントになることはありません。

  ```csharp
  // ✗ 悪い例：このバナーは Header のドキュメントになる
  // ==== Headers ====

  class Header { uint seq; }

  // ✓ 良い例：region 名はドキュメントではない
  #region Headers
  class Header { uint seq; }
  #endregion
  ```
- **ドキュメントを変更しても、プロトコルは変わりません。** 変わるのは生成されたコメントだけで、ホストの動作は変わりません。ワイヤーに影響する変更については、[プロトコルの進化](#evolving-a-protocol)を参照してください。

---

<a id="fields-and-types"></a>
## フィールドと型

*モデル：プロジェクト → ホスト → 接続 → Actor → 状態 → 分岐 → pack → **フィールド** → バイト*

**フィールド**は pack クラスのインスタンスフィールドで、pack のフィールドがその pack のデータです。フィールドの C# の型は、AdHoc のデータ型の 1 つを選択します。フィールドの属性はその型を絞り込みます：長さ、範囲、または分布を設定します。ワイヤー上のフィールドの位置は、その種類と宣言の順序によって決まります（[値がバイトになるしくみ](#how-values-become-bytes)を参照）。

この章では、フィールドが持てる各型について次のことを説明します：

- 型の意味
- 宣言の方法
- ジェネレーターがその型に対して生成するもの
- AdHocAgent が拒否するもの

各値がバイトになるしくみ、および範囲、ビットパッキング、varint については、[値がバイトになるしくみ](#how-values-become-bytes)を参照してください。バイトのコンジット `Stream` と `File` には、専用の章[ストリーム](#streams)があります。

<a id="the-field-types-at-a-glance"></a>
### フィールド型の一覧

| 値の種類                                                           | 宣言                                                 | セクション                                                                              |
|:-------------------------------------------------------------------|:-----------------------------------------------------|:----------------------------------------------------------------------------------------|
| 整数、浮動小数点数、`bool`、`char`                                 | `int count;` `double ratio;` `bool on;`              | [数値型とその他のプリミティブ型](#numeric-and-other-primitive-types)                    |
| TypeScript のホストが通常の number として保持できる 64 ビット整数  | `longJS id;` `ulongJS size;`                         | [longJS と ulongJS](#longjs-and-ulongjs)                                                |
| 128 ビット整数                                                     | `Int128 hash;` `UInt128 counter;`                    | [Int128 と UInt128](#int128-and-uint128)                                                |
| UUID                                                               | `Guid id;` `Guid? parent;`                           | [UUID](#uuid)                                                                           |
| 存在しないことがある値                                             | `int? count;`（参照型は常に省略可能）                | [省略可能なフィールド](#optional-fields)                                                |
| テキスト                                                           | `string name;` `[D(+N)] string name;`                | [文字列](#strings)                                                                      |
| 配列                                                               | `[D(N)]` 付きの `T[]`、`T[,]`、`T[,,]`               | [配列：定数長、固定長、動的長](#arrays-constant-fixed-and-dynamic-length)               |
| マップ、セット                                                     | `[D(+N)]` 付きの `Map<K, V>`、`Set<K>`               | [Map と Set](#map-and-set)                                                              |
| 多次元配列                                                         | `[D(-2, ~3)] T name;`                                | [多次元配列](#multidimensional-arrays)                                                  |
| 配列、マップ、セットの配列                                         | `T[][,,]`、`Map<K, V>[]`                             | [コレクションの配列](#arrays-of-collections)                                            |
| 入れ子の pack、列挙型                                              | `Point origin;` `Mode mode;`                         | [フィールドの型としての pack と列挙型](#packs-and-enums-as-field-types)                   |
| 長さが既知の生バイト                                               | `[D(32)] Binary[] hash;`                             | [Binary](#binary)                                                                       |
| 型の名前付きエイリアス                                             | `TYPEDEF` という名前のフィールドを 1 つ持つクラス    | [TYPEDEF](#typedef)                                                                     |
| 複数の選択肢のうちの 1 つの値                                      | 省略可能なフィールドから成る pack                    | [選択肢：複数のうち 1 つだけ](#alternatives-exactly-one-of-several)                 |
| 時点、最近の時点、期間                                             | `DateTime`、`DateTimeDef`、`TimeSpanDef`、`Duration` | [時間型](#time-types)                                                                   |
| 接続を通じてストリーミングされるバイト                             | `[S(N)] Stream`、`[S(N)] File`                       | [ストリーム](#streams)                                                                  |

<a id="numeric-and-other-primitive-types"></a>
### 数値型とその他のプリミティブ型

C# のすべての数値プリミティブ型はフィールド型にできます。ただし、`decimal` には精度とスケールが必要です（[Decimal](#decimal)）。

| 型       | 範囲                                                    |
|:---------|:--------------------------------------------------------|
| `sbyte`  | −128 ～ 127                                             |
| `byte`   | 0 ～ 255                                                |
| `short`  | −32,768 ～ 32,767                                       |
| `ushort` | 0 ～ 65,535                                             |
| `int`    | −2,147,483,648 ～ 2,147,483,647                         |
| `uint`   | 0 ～ 4,294,967,295                                      |
| `long`   | −9,223,372,036,854,775,808 ～ 9,223,372,036,854,775,807 |
| `ulong`  | 0 ～ 18,446,744,073,709,551,615                         |
| `Int128` | −2¹²⁷ ～ 2¹²⁷ − 1                                       |
| `UInt128`| 0 ～ 2¹²⁸ − 1                                           |
| `float`  | ±1.5 × 10⁻⁴⁵ ～ ±3.4 × 10³⁸                             |
| `double` | ±5.0 × 10⁻³²⁴ ～ ±1.7 × 10³⁰⁸                           |

さらに 2 つのプリミティブ型で、全体がそろいます：

- `char` は 16 ビットの符号なし値（UTF-16 コード単位）です。
- `bool` は 1 ビットを使います。`bool?` は 2 ビットを使い、3 つのコード値を持ちます：0 は false、1 は true、2 は null です。

プリミティブ型のフィールドでは、宣言した型は出発点にすぎません：

- `[MinMax]` は範囲を狭めます。
- `[A]`、`[V]`、`[X]` は、偏った分布に対して varint エンコードを選択します。

これらの属性は値が使うビット数を変えますが、使用する API の型は変えません：

```csharp
class Reading
{
    [MinMax(0, 1000)] int  level;    // 0 … 1000 のみ：int 全体より少ないビットを使う。API では int のまま
    [A]               uint count;    // ほとんどが小さく、まれに大きい：varint
    [X]               int  delta;    // ほとんどが 0 付近で、符号は正負どちらもある：ZigZag varint
}
```

フィールドに付けられるのは、これら 4 つの属性のうち 1 つだけです。varint に範囲を与えるには、varint 属性に範囲を入れます：

```csharp
[MinMax(0, 1000)] [X] int x;   // ✗ エラー：「has more than one of [MinMax], [A], [V], [X]」
[A(0, 1000)]          int x;   // ✓ varint、値は 0 … 1000
```

[値がバイトになるしくみ](#how-values-become-bytes)を参照してください。

<a id="int128-and-uint128"></a>
### Int128 と UInt128

`Int128` と `UInt128` は C# の 128 ビット整数です（.NET 7 以降）。`long` と同じ方法で宣言します：

```csharp
class Account{
    Int128   balance;
    UInt128  id;
    UInt128? parent;   // 省略可能：long? と同様に、null は pack の 1 ビット
    int      version;
}
```

ワイヤー上では、これらの型のフィールドは常に 16 バイトを使い、範囲や varint を持てません。このようなフィールドに `[MinMax]`、`[A]`、`[V]`、`[X]` があると、AdHocAgent は停止します。値が小さい場合は、より狭い型を宣言します：

```csharp
[A] Int128 counter;   // ✗ エラー：Int128 / UInt128 / Guid は常に 16 バイトで送られる
[A] long   counter;   // ✓ 値が 64 ビットに収まる場合は varint の long
```

その他の形式はすべて `long` と同じように動作します：

- 3 つの形式の配列
- 省略可能な項目
- `Set`
- `Map` のキーと値
- `[D]` の次元
- コレクションの配列
- TYPEDEF
- これらの型のフィールドを 1 つだけ持つ pack

各項目は 16 バイトを使います。

<details>
<summary>各言語での Int128 と UInt128</summary>

各言語でのフィールドの型：

| 言語       | フィールド                                                                                                                                              |
|:-----------|:--------------------------------------------------------------------------------------------------------------------------------------------------------|
| C#         | `System.Int128` / `System.UInt128`                                                                                                                      |
| Rust       | `i128` / `u128`                                                                                                                                         |
| Go         | ライブラリの `AdHoc.Int128` / `AdHoc.UInt128`：算術演算、比較、テキスト、バイト、`math/big` との変換を備えた `struct{ Hi, Lo uint64 }`                 |
| C++        | ライブラリの `org::unirail::AdHoc::Int128` / `UInt128`：`lo` と `hi` の半分、`==`、`<=>`、ハッシュ、テキスト（`to_chars` / `from_chars`）              |
| C          | ライブラリの `adhoc·Int128` / `adhoc·UInt128`：`lo` と `hi` の半分と、関数 `·eq`、`·cmp`、`·hash`、`·to_chars`                                         |
| Java       | 2 つの `long`：`x()` は下位 64 ビット、`x_()` は上位 64 ビットで、`x( hi, lo )` は両方を設定します。<br>演算：`AdHoc.Int128` クラス、`Int128.p().set( x_(), x() )` |
| TypeScript | `bigint` を使わない 3 つの `number`：`x` はビット 0–47、`x_` はビット 48–95、`x___` はビット 96–127。<br>演算：`Int128` クラス、`Int128.p.set( x, x_, x___ )` |
| Swift      | Swift 標準ライブラリの `Int128` / `UInt128`（その算術演算、比較、テキストを含む）。ライブラリは、自身のコレクションが使うハッシュを追加します |
| Dart       | 2 つの `int`：`x` は下位 64 ビット、`x_` は上位 64 ビット（省略可能なフィールドでは `int?`）。<br>演算：`AdHoc.Int128` クラス、`AdHoc.Int128.p.set( x_, x )` |
| Python     | `int`。型の範囲外の値は `OverflowError` を発生させます                                                                                                  |

省略可能なフィールドは、次の場合に値を持ちません：

- TypeScript では、`x___` が `undefined` のとき
- Dart では、`x_` が `null` のとき

コレクション内では、値は上の表にあるその言語の形式を保ち、値ごとのオブジェクトはありません。128 ビットのプリミティブ型がない言語には、ライブラリがその言語用のコレクションを用意しています：

| 言語       | `T[]` / `T[,,]`                                   | `Set`、`Map`                                                                   |
|:-----------|:--------------------------------------------------|:-------------------------------------------------------------------------------|
| C#、Rust、Go、C++、Swift | `long` と同じコレクション           | `long` と同じコレクション                                                      |
| C          | `adhoc·Int128` の配列、`adhoc·Vec_i128`、`Int128List`、`Int128NullList` | `Int128Set`、`Int128<V>Map`、`<K>Int128Map` とその `Null` 形式 |
| Java       | 2 倍の長さの `long[]`：項目 `i` は `[2i]` が下位、`[2i + 1]` が上位。`Int128List`、`Int128NullList` もあります | `Int128Set`、`Int128<V>Map`、`<K>Int128Map`、`Int128ObjectMap`、`ObjectInt128Map` とその `Null` 形式。キーまたは値の上位半分を読み取るには、`key_` / `value_` を使います |
| TypeScript | `Array<bigint>`、null ありでは `Array<bigint \| undefined>` | `Set<bigint>`、`Map<bigint, V>`、`Map<K, bigint>`                     |
| Dart       | `List<(int, int)>`、null ありでは `List<(int, int)?>`：レコードは `( hi, lo )` | `Set<(int, int)>`、`Map<(int, int), V>`、`Map<K, (int, int)>`  |
| Python     | `int` の項目：`org.unirail.collections` の `Array[int]`（`[D(N)] T[]`、`T[,]`）と `List[int]`（`T[,,]`、null 許容の項目） | `org.unirail.collections` の `Set[int]`、`Map[int, V]`、`Map[K, int]` |

`Int128` / `UInt128` 型のフィールドを 1 つだけ持つ pack は特別なケースです：

- TypeScript では、このフィールドも `bigint` です。他のフィールドを持つ pack では、フィールドは 3 つの `number` 値のままです。
- Dart では、このフィールドはコレクションと同じくレコード `(int, int)` です。省略可能なフィールドは `(int, int)?` です。

</details>

<a id="uuid"></a>
### UUID

UUID（RFC 9562）は `System.Guid` として宣言します：

```csharp
class Order{
    Guid             id;
    Guid?            parent;
    [D(+100)] Set<Guid> tags;
}
```

ワイヤー上では、UUID はまさに `UInt128` であり、16 バイトを使います：

- RFC のバイトは、128 ビットの数値のビッグエンディアンのバイトです。
- ワイヤーにはこの数値のリトルエンディアンのバイトが載るため、ワイヤー上の最初のバイトは RFC のバイト 15 です。

このようなフィールドに `[MinMax]`、`[A]`、`[V]`、`[X]` があると、AdHocAgent は停止します。その他の形式はすべて `UInt128` と同じように動作します。これらの形式とは、配列、省略可能な項目、`Set`、`Map` のキーと値、`[D]` の次元、TYPEDEF、1 つのフィールドから成る pack です。

言語が UUID を並べ替える場合、順序は RFC のバイトの符号なし 128 ビット順序であり、C# の `Guid.CompareTo` の順序ではありません。この順序では、v7 の UUID は時刻順に並びます。UUID のテキスト形式は RFC の形式です：36 文字の `8-4-4-4-12`、小文字の 16 進数です。

<details>
<summary>各言語での UUID</summary>

| 言語       | フィールド                                                                                                                                  |
|:-----------|:--------------------------------------------------------------------------------------------------------------------------------------------|
| C#         | `System.Guid`。RFC のバイトとの相互変換：`TryWriteBytes( span, bigEndian: true )` / `new Guid( span, bigEndian: true )`                  |
| Rust       | RFC の順序の `u128`（`uuid::Uuid::from_u128` / `as_u128` と同じ）。テキスト、バイト、v4、v7：ライブラリのモジュール `uuid` 内             |
| Go         | `AdHoc.UUID`：RFC の順序の `[16]byte`（google/uuid の `uuid.UUID` と同じ）。テキスト、解析、`Cmp`、v4、v7：ライブラリ内                   |
| C++        | ライブラリの `org::unirail::AdHoc::Uuid`：`hi`（RFC のバイト 0-7）と `lo`、`==`、`<=>`、ハッシュ、`to_chars` / `from_chars`、`bytes()`   |
| C          | `adhoc·Uuid`：`adhoc·UInt128` のレイアウトで、`hi` は RFC のバイト 0-7。関数：`adhoc·Uuid·to_chars` / `from_chars`、`to_bytes` / `from_bytes`、`version` |
| Java       | `UInt128` と同じ：`x_()` は RFC のバイト 0-7、`x()` はバイト 8-15。<br>演算：`AdHoc.Uuid` クラス、`Uuid.p().set( x_(), x() )`、`toUUID()` |
| TypeScript | `UInt128` と同じ：複数のフィールドを持つ pack では 3 つの `number`、コレクションと 1 つのフィールドから成る pack では `bigint`。<br>演算：`Uuid` クラス |
| Swift      | RFC の順序の `UInt128`（Rust と同じ）。テキスト（`to_chars` / `from_chars`、`Text`）、バイト、`version`、v4、v7：`org.unirail.AdHoc.helpers.uuid` 内 |
| Dart       | `UInt128` と同じ：複数のフィールドを持つ pack では `x_` が RFC のバイト 0-7、`x` がバイト 8-15、コレクションと 1 つのフィールドから成る pack ではレコード `( hi, lo )`。<br>演算：`AdHoc.Uuid` クラス、`AdHoc.Uuid.p.set( x_, x )` |
| Python     | `uuid.UUID`：その `.int` はワイヤーの `UInt128` で、そのビッグエンディアンのバイトが RFC のバイトです                                    |

</details>

<a id="decimal"></a>
### Decimal

正確な 10 進数は、`[Decimal(precision, scale)]` 属性を付けた `decimal` です：

- `precision` は有効桁数で、1 ～ 38 です。
- `scale` はそのうち小数点以下の桁数で、0 ～ `precision` です。

この属性は必須です：属性のない `decimal` があると、AdHocAgent は停止します。

```csharp
class Money { [Decimal(19, 4)] decimal TYPEDEF; }   // 独自の名前を持つ独立した decimal 型

class Invoice{
    [Decimal(5, 2)]  decimal  rate;      // -999.99 … 999.99
    [Decimal(5, 2)]  decimal? discount;
    Money                     total;
    [D(+50), Decimal(9, 2)]   Set<decimal> prices;
    [D(+50), Decimal(10, 2)][Val: Decimal(30, 8)] Map<decimal, decimal> rates;
}
```

ワイヤー上では、decimal は 10^-scale を単位とする整数です：たとえば、スケール 2 の 19.99 は 1999 です。範囲は ±(10^precision − 1) 単位で、幅を決めるのは範囲だけです：

| 精度         | 幅                       |
|:-------------|:-------------------------|
| 2 以下       | 1 バイト                 |
| 4 以下       | 2 バイト                 |
| 9 以下       | 4 バイト                 |
| 18 以下      | 8 バイト                 |
| 19 ～ 38     | 16 バイト（`Int128` として） |

decimal には `[MinMax]` と varint 属性 `[A]`、`[V]`、`[X]` を付けられません。範囲を狭めるには、精度を下げます。その他の形式はすべて整数と同じように動作します：省略可能なフィールド、配列、`Set`、`Map` のキーと値、`[D]` の次元、1 つのフィールドから成る pack です。

生成されたコードでは、各 decimal 定義は別々の型です：

- TYPEDEF は、その名前の型（`Money`）になります。
- エイリアスのないフィールドには、（precision、scale）の組ごとに 1 つの型が作られ、`Decimal_<precision>_<scale>`（`Decimal_5_2`）という名前が付きます。

型は単位数を保持します。型には定数 `PRECISION`、`SCALE`、`MIN`、`MAX`（単位数で表す）があり、型は値をテキストに変換し、テキストから値を解析します：

- テキストの小数点以下は、ちょうど `SCALE` 桁です（`-0.05`、`12.30`）。スケール 0 では、テキストに小数点はありません。
- 解析は正確です。スケールを超える位置のゼロは受け入れられます：スケール 2 の `1.230` は 123 単位です。スケールを超える位置にゼロ以外の数字があるとエラーになり、範囲外の値もエラーになります。
- 値は単位数から明示的に作ります（`new Money( 50000 )`、`Money( 50000 )`）。C# と C++ では `Money m = 5;` はコンパイルされないため、5 単位が誤って 5.0000 と読まれることはありません。

C# で、上の `Money`（`[Decimal(19, 4)]`）を使う場合：

```csharp
Money price = Money.Parse( "19.99" );      // 199900 単位：19.9900
Money fee   = new Money( 50000 );          // 5.0000：値は単位数から作る
Money total = price + fee;                 // 24.9900
Money half  = total.DivideBy( 2, AdHoc.RoundingMode.HALF_EVEN );   // 12.4950：除算には丸めモードを指定する
string text = total.ToString();            // "24.9900"：小数点以下は常に SCALE 桁

Money m = 5;                               // ✗ コンパイルされない：5 単位か、5.0000 か？
Money.Parse( "19.99999" );                 // ✗ エラー：スケールを超える位置にゼロ以外の数字がある
```

<details>
<summary>各言語での decimal 型</summary>

| 言語       | 型                                                                                                                                            |
|:-----------|:----------------------------------------------------------------------------------------------------------------------------------------------|
| C#         | `Units`（範囲に応じて `sbyte` … `long`、18 桁を超えると `Int128`）、`ToString`、`TryFormat( Span<char> )`、`Parse` / `TryParse` を持つ `readonly struct Money`。<br>28 桁まで：`System.Decimal` との相互変換 |
| Java       | TYPE_USE `@Money` を付けた単位数のフィールド（`byte` … `long`、18 桁を超えると `Int128` として 2 つの `long`）。アノテーションは、定数と、`AdHoc.Decimal` と `AdHoc.Int128` を基盤とする `Money.Units.str` / `chars` / `parse` を持ちます |
| TypeScript | 15 桁までは `type Money = number`、それより多い桁では `bigint`。`Decimal` クラスを基盤とする、定数、`toString`、`toAscii`、`parse` を持つ名前空間 `Money` |
| Rust       | `Display`、`FromStr`、`to_chars`、`from_chars` を持つ `#[repr(transparent)] pub struct Money(pub i64)`（範囲に応じて `i8` … `i64`、18 桁を超えると `i128`） |
| Go         | `String`、`AppendText`、`ParseMoney` を持つ `type Money int64`（18 桁を超えると `AdHoc.Int128`）。`map` のキーとして使えます                   |
| C++        | `units`、`==`、`<=>`、ハッシュ、`to_chars` / `from_chars`、`ToString`、`Parse` を持つ `struct Money final`                                   |
| C          | 定数と `·to_chars` / `·from_chars` を持つ `typedef int64_t <prefix>Money`（18 桁を超えると `adhoc·Int128`）                               |
| Swift      | ホストの名前空間内の `public struct Money`。`units`（範囲に応じて `Int8` … `Int64`、18 桁を超えると `Int128`）、定数、`to_chars` / `from_chars`、`description`、`init?( String )`、`parse`（`throws( ParseError )`）を持ちます。<br>`org.unirail.AdHoc.helpers.decimal.Decimal` に準拠します |
| Dart       | 18 桁までは `extension type const Money( int v ) implements int`、18 桁を超えると `extension type const Money( (int, int) v )`（レコード `( hi, lo )`）。<br>フィールドは単位数を保持します。<br>静的定数、`toString_`、`toAscii`、`parse`（18 桁を超える場合は `AdHoc.Int128` を基盤とする `parse_` も） |
| Python     | `units`（Python の `int`。±(10^precision − 1) に対してチェックされる）を基盤とする不変の `class Money( org.unirail.Decimal )`。<br>型内：`PRECISION`、`SCALE`、`MIN`、`MAX`、正確な `parse`、小数点以下 `SCALE` 桁の `str`、`==`、ハッシュ、順序。<br>pack は単位数を保持し、ゲッターがオブジェクトを作ります |

コレクション内の項目の型は、言語によって異なります：

- 言語のコレクションがジェネリックの場合、項目は decimal 型です。これは C#、Rust、Go、C++、Swift、Python と、TypeScript の `Set` と `Map` に当てはまります。
- Java、C、Dart と、TypeScript の型付き配列では、項目は単位数の整数のままです。Dart では、18 桁を超えると、項目はレコード `( hi, lo )` です。

</details>

算術演算は正確で、すべての言語で同じです：

- 加算、減算、符号反転、絶対値は 1 つのスケールで演算し、丸めは行いません。
- 一部の演算には、明示的な丸めモードが必要です：
  - 別の decimal による乗算と除算（その decimal 自身のスケールで、結果はレシーバーのスケールになる）
  - 整数または 10^n による乗算と除算
  - スケールの変更
  - 整数への変換と、`double` からの変換
- 丸めモードは、`java.math.RoundingMode` の 8 つのモードです：`UP`、`DOWN`、`CEILING`、`FLOOR`、`HALF_UP`、`HALF_DOWN`、`HALF_EVEN`、`UNNECESSARY`。丸めが必要な場合、`UNNECESSARY` はエラーになります。
- オーバーフローはエラーになり、型の範囲 ±(10^precision − 1) の外の結果もエラーになります。値が黙ってラップアラウンドすることはありません。

<details>
<summary>各言語での decimal の算術演算</summary>

C#、Go、C++、Rust、Swift、Python では、1 つの decimal フィールドから成る pack は、decimal 型のアクセサーを持ちます。Swift と Rust では、フィールド `v` のアクセサーは `v()` と `set_v( … )` です。Swift は単位数を `value` に保持し、Rust は `v` に保持します。

| 言語       | 算術演算                                                                                                                   |
|:-----------|:---------------------------------------------------------------------------------------------------------------------------|
| C#         | 範囲チェック付きの演算子 `+ - unary-`、`Multiply` / `Divide( other, AdHoc.RoundingMode )`、整数による `MultiplyBy( n )` と `DivideBy( n, mode )`、`Rescale`、`ToLong`、`FromDouble`。<br>エラー：`OverflowException`、`ArithmeticException` |
| Java       | `AdHoc.Decimal` を基盤とする、範囲チェック付きの `Money.Units.add` / `multiply( a, b, RoundingMode )` / `divide` …（18 桁を超えると `…128` メソッド） |
| TypeScript | 型の名前空間の関数：`Money.add`、`multiply( a, b, mode )`、`divide`、`rescale`、`toInteger`。オーバーフロー時は `RangeError` |
| Rust       | トレイト `Decimal`：`checked_add`、`checked_mul( o, RoundingMode )`、`checked_div`、`rescale`、`convert` → `Option`。`+ -` はオーバーフロー時に panic します |
| Go         | メソッド `Add`、`Sub`、`Mul( o, mode )`、`Div( o, mode )`、`Rescale`、`ToLong` → `( T, error )`                            |
| C++        | 演算子 `+ - += -=`、`mul` / `div( o, RoundingMode )`、`rescale`、`to_long`。<br>エラー：`std::overflow_error`、`std::domain_error` |
| C          | 関数 `…Money·add( a, b, &out )`、`·mul( a, b, mode, &out )`、`·div`、`·rescale` → `bool`                                   |
| Swift      | プロトコル `org.unirail.AdHoc.helpers.decimal.Decimal`：`checked_add`、`checked_sub`、`checked_neg`、`checked_mul( o, mode )`、`checked_div( o, mode )`、`checked_mul_int`、`checked_div_int`、`checked_mul_pow10`、`checked_div_pow10`、`rescale`、`convert`、`to_i64`、`from_f64` → オーバーフロー時は `nil`。<br>演算子 `+ - <` と単項 `-`。`+ -` はオーバーフロー時にトラップします。<br>モード `.Up` … `.HalfEven`、`.Unnecessary` |
| Dart       | 単位数に対する型の静的関数：`Money.add`、`subtract`、`multiply( a, b, mode )`、`divide`、`multiplyDecimal`、`rescale`、`toInteger`、`fromNumber` …。18 桁を超える場合：`AdHoc.Int128` を基盤とする `add_`、`multiply_` …。モード：`AdHoc.RoundingMode`。エラー：`RangeError` |
| Python     | 演算子 `+ - unary- abs`（`OverflowError`）、`multiply` / `divide( other, mode )`（`other` は任意の型の decimal、または `scale =` を指定した単位数の `int`）、`scale_by_power_of_10`、`rescale`、`to_int`、`from_float`、`from_decimal` / `to_decimal`（`decimal.Decimal`）。<br>結果が丸められる可能性がある場合、`org.unirail.RoundingMode` は必須です。`UNNECESSARY` で丸めが必要になると、`ArithmeticError` を発生させます |

</details>

<a id="longjs-and-ulongjs"></a>
### longJS と ulongJS

TypeScript の `number` が整数を正確に保持できるのは、− (2⁵³ − 1) から 2⁵³ − 1 までの範囲だけです。この範囲の外では、TypeScript の 64 ビットフィールドに `BigInt` が必要になり、`BigInt` を使う計算は遅くなります。これは、TypeScript ホストが送信または受信する 64 ビットフィールドで重要です。このようなフィールドの値がこの範囲に収まる場合は、`long` や `ulong` ではなく、`longJS` または `ulongJS` として宣言します。

`org.unirail.Meta` は、この 2 つの型を、範囲付きの `long` に対する [TYPEDEF](#typedef) として宣言しています：

```csharp
public class longJS {  [MinMax(-0x10000000000000, 0xFFFFFFFFFFFFE)] long TYPEDEF; }   // −2⁵² … 2⁵² − 2
public class ulongJS { [MinMax(0, 0x1FFFFFFFFFFFFE)]                long TYPEDEF; }   // 0 … 2⁵³ − 2
```

どちらの範囲も「値なし」用に予備コード値を 1 つ残しており、そのコード値も 53 ビットに収まります。このため、TypeScript は `longJS?` または `ulongJS?` フィールドに `number` を使います。これらの型の配列、`Map`、`Set` の項目にも `number` を使います。TypeScript ホストでは：

```csharp
long    id;       // ✗ フィールドは bigint になる
longJS  id;       // ✓ 通常の number
longJS? parent;   // ✓ これも number、省略可能
```

自分で指定した範囲も、その値と null のコード値が 2⁵³ 以内に収まれば `number` になります。たとえば、`[A(0, 0x1FFFFFFFFFFFFE)] long?` は `number` になりますが、`[A(0, 0x1FFFFFFFFFFFFF)] long?` はなりません。

**この保証は格納値にだけ適用されます。** TypeScript ホストは、`longJS` または `ulongJS` フィールドを `number` に格納し、`BigInt` には決して格納しません。（格納値は[値の層](#value-layers-ext-int-iot)の inT です。）オフセットがない場合、ゲッターとセッターはその同じ `number` を返し、受け取ります。格納値にオフセットがある場合、ゲッターはオフセットを加え戻します。その結果は安全な範囲を外れ、`BigInt` になることがあります。

これらの型は範囲なので、他のすべての `[MinMax]` フィールドと同じく、ワイヤー上で幅が狭くなります（[値がバイトになるしくみ](#how-values-become-bytes)を参照してください）。型を使える場所ならどこでも使えます：

```csharp
class Ledger
{
    longJS                   balance;
    ulongJS?                 last_tx;             // 省略可能
    [D(10)] longJS[]         recent_balances;     // ちょうど 10 項目
    [D(10)] ulongJS?[,,]     sizes;               // null 許容の項目が最大 10 個
    Map<longJS, ulongJS?>    totals;
}
```

<a id="optional-fields"></a>
### 省略可能なフィールド

値を持たないことがあるフィールドは**省略可能**です。省略可能な値型を宣言するには、型の後に `?` を付けます（`int?`、`byte?`、`MyEnum?`）。pack に直接置いた参照型（文字列、pack、配列、マップ、セット）は常に省略可能で、`?` は不要です。コレクションでは、項目の型に付けた `?` によって項目が省略可能になります：

```csharp
class Packet
{
    string    user;            // 省略可能：参照型は常に省略可能
    string[]  tags;            // フィールドは省略可能、項目は省略可能ではない
    string?[] emails;          // フィールドも項目も省略可能
    uint?     optional_field;  // 省略可能な uint
}
```

| 宣言                            | フィールドが値を持たないことがある | 項目が null になることがある |
|:--------------------------------|:-----------------------------------|:-----------------------------|
| `int count;`                    | いいえ                             | -                            |
| `int? count;`                   | はい                               | -                            |
| `string name;`、`Point origin;` | はい                               | -                            |
| `int[] ids;`、`Set<int> ids;`   | はい                               | いいえ                       |
| `int?[] ids;`、`Set<int?> ids;` | はい                               | はい                         |
| `Map<string?, int?> scores;`    | はい                               | null キー 1 つと null 値     |

<details>
<summary>例：省略可能な列挙型、pack、varint</summary>

省略可能な列挙型、pack、varint 整数の例：

```csharp
public class QuitRoomResponse
{
    MID?     mid;           // 省略可能な列挙型
    [X] int? result;        // 省略可能な varint
    [X] int? rid;
}

public class RoomChangeResponse
{
    MID?      mid;
    RoomInfo? roomInfo;     // ? は使えるが何も変わらない：pack フィールドは常に省略可能
}
```

</details>

**ジェネレーターが生成するもの。** 参照型のフィールドに値がない場合、そのフィールドは `null` です。省略可能なプリミティブ型は、API では通常の型のままで、メンバーが 2 つ追加されます。C# では、pack `PlayerEvent` の `[X] long? event_id;` に対して次のようになります：

```csharp
public long event_id { get; set; } = PlayerEvent.event_id__.NULL;            // 値
public bool event_id_hasValue => event_id != PlayerEvent.event_id__.NULL;    // 値があるか？
public void event_id_to_null() => event_id = PlayerEvent.event_id__.NULL;    // 値なしにする
```

`event_id__.NULL` は値型のコード値で、フィールドに値がないときにフィールドはこのコード値を保持します。フィールドに値があるかどうかをチェックするには `_hasValue` を使い、値を削除するには `_to_null()` を使います：

```csharp
if( ev.event_id == 0 ) …                          // ✗ 推測：値なしは予約されたコード値で、「0」ではない
if( ev.event_id_hasValue ) use( ev.event_id );    // ✓
ev.event_id_to_null();                            // ✓ フィールドは再び値なしになる
```

ワイヤー上では、値のないフィールドは 1 ビット、またはビットフィールドの予備コード値 1 つを使います。[値がバイトになるしくみ](#how-values-become-bytes)を参照してください。

<a id="strings"></a>
### 文字列

`string` フィールドは変更できない文字の並びで、最大長の既定値は 255 文字です。制限を変更するには：

- `[D(+N)]` は、1 つのフィールドの制限を設定します。
- `_DefaultMaxLengthOf.Strings` は、プロジェクト全体の既定値を設定します（[コレクションの制限](#collection-limits-_defaultmaxlengthof)を参照してください）。

```csharp
class Packet
{
    string             string_field_with_max_255_chars;
    [D(+6)]    string  string_field_with_max_6_chars;
    [D(+7000)] string  string_field_with_max_7000_chars;
}
```

制限は UTF-16 コード単位で数えます。これは C#、Java、JavaScript の文字列の単位です。基本多言語面の外にある文字（たとえば絵文字）は、2 単位として数えます。`[D(+6)] string` フィールドの場合：

- `"Привет"` は 6 単位で、収まります。
- `"hi 👋👋"` は 3 + 2 + 2 = 7 単位で、収まりません。

1 つの文字列型を多くのフィールドで使う場合は、その型を [TYPEDEF](#typedef) として 1 回だけ宣言します：

```csharp
class max_6_chars_string { [D(+6)] string TYPEDEF; }

class Packet
{
    string             string_field_with_max_255_chars;
    max_6_chars_string string_field_with_max_6_chars;
}
```

**ジェネレーターが生成するもの。** ジェネレーターは null 許容の文字列プロパティを作り、その隣に制限を持つ定数を作ります。C# では：

```csharp
public string? objective { get; set; } = null;
public partial struct objective__ { public const int STR_LEN_MAX = 100; }
```

文字列のエンコードについては、[値がバイトになるしくみ](#how-values-become-bytes)を参照してください。一方の側が文字列を解析せずに格納または中継するために、生の UTF-8 バイトとして受信する必要がある場合、その文字列は trim されたフィールドです（[trim](#trims)）。

<a id="arrays-constant-fixed-and-dynamic-length"></a>
### 配列：定数長、固定長、動的長

配列フィールドは 1 つの型の項目を保持し、その角かっこで 3 つの形式から 1 つを選びます。カンマは飾りではありません：カンマが形式を決めます。

| 宣言        | 形式           | 値の長さ                                                                          | ワイヤー上の長さ |
|:------------|:---------------|:----------------------------------------------------------------------------------|:-----------------|
| `T[]`       | 定数長         | 宣言した長さちょうど                                                              | 送信しない       |
| `T[,]`      | 作成時に固定   | フィールドの作成時に設定し、最大で宣言した長さ。フィールドに 1 つの長さ           | 1 回だけ送信     |
| `T[,,]`     | 動的           | 値ごとに個別の長さを持ち、最大で宣言した長さ（リスト）                            | 値ごとに送信     |

`[D(N)]` は宣言する長さを設定します。これがない場合、長さは 255 です（`_DefaultMaxLengthOf.Arrays`）。配列内の `string` は個別の制限を持ち、その制限は同じ属性の `+N` で設定します：

```csharp
class Dim_forms
{
    [D(10)] int[]     arr10_ints;     // ちょうど 10 個の int、ワイヤー上に長さなし
    [D(10)] int[,]    fix10_ints;     // 最大 10、フィールドの作成時に固定
    [D(10)] int[,,]   list10_ints;    // 最大 10、値ごとに個別の長さ

    [D(10)] int?[]    arr10_ints_Q;   // 省略可能な int が 10 個

    string?[]               strs;           // 最大 255 文字の文字列が 255 個
    [D(100, +10)] string?[] arr100_strs10;  // それぞれ最大 10 文字の文字列が 100 個
}
```

すべてのコレクションで長さは項目数ですが、配列とセットでは書き方が異なります：

```csharp
[D(300)]  int[]    reply;   // ちょうど 300 個の int
[D(+300)] Set<int> reply;   // 互いに異なる int が最大 300 個
```

<details>
<summary>ジェネレーターが生成するもの</summary>

3 つの形式は API でも異なります。C# では：

| 形式    | フィールドの型 | 作成                        | 長さ                                        | 長さの異なる値を代入した場合                 |
|:--------|:---------------|:----------------------------|:--------------------------------------------|:---------------------------------------------|
| `T[]`   | `int[]`        | `arr10_ints_new()`          | `arr10_ints_len` = `arr10_ints__.ARRAY_LEN` | `ARRAY_LEN` まで切り詰めるか、ゼロで埋める   |
| `T[,]`  | `int[]`        | `fix10_ints_new(int size)`  | `fix10_ints_len`                            | `fix10_ints__.ARRAY_LEN_MAX` まで切り詰める  |
| `T[,,]` | `List<int>`    | `list10_ints_new(int size)` | `list10_ints_len()`                         | `list10_ints__.ARRAY_LEN_MAX` まで切り詰める |

一部の項目には、ランタイムライブラリのコレクションを使います：

- null になることがある項目（たとえば C# の `NullablePrimitiveList<int>.RW`）
- `[MinMax]` によって幅が狭くなり、ビットに詰め込まれる項目（`BitsList<byte>.RW`）

値を代入すると、最後の列のとおり、フィールドのセッター（`fix10_ints(int[] src)`）が値を宣言した長さに合わせます。

</details>

<a id="-or--whose-length-is-it"></a>
#### `[,]` か `[,,]` か：長さは誰のものか

`[,]` の長さは**フィールド**のものです。長さは 1 回だけ設定し、フィールドのどの値もちょうどその長さを持ちます。`[,,]` の長さは**各値**のもので、値と一緒にワイヤーに載ります。

通常の pack フィールドでは、2 つの形式は同じに見えます。フィールドは 1 つの長さを持つ配列を 1 つだけ保持するからです。配列がコレクションの中にある場合に、形式の違いが出ます：

- `Map` のキーまたは値として
- `Set` の項目として
- 別の配列の要素として

![配列の形式ごとに 1 行で、全部で 3 行です。各行は Map の 3 つのキーの値を示します。T[] は項目の箱が並んだ行で、長さの箱はありません。コレクション内の T[,]：フィールド全体で 1 回だけ書かれる長さの箱が 1 つあり、その後に同じ長さの値が並びます。コレクション内の T[,,]：各値の前にそれぞれの長さの箱があり、値の長さはそれぞれ異なります。](docs/img/dev-05-array-forms.ja-JP.svg)

| 宣言                           | 長さ                                                                          |
|:-------------------------------|:------------------------------------------------------------------------------|
| `Map<string, string[,,]> tags` | 各キーが個別の長さのリストを持つ                                              |
| `Map<string, string[,]> tags`  | マップ内のすべてのリストが**同じ**長さを持つ。長さはマップの作成時に設定      |
| `string[][,,] rows`            | 行数は定数で、各行が個別の長さを持つ                                          |
| `string[][,] rows`             | 行数は定数で、すべての行が同じ長さ                                            |

（`string[][,,]` のどちらの角かっこの組が外側の配列かについては、[コレクションの配列](#arrays-of-collections)を参照してください。）

> [!WARNING]
> コレクションでは、行列の行や固定サイズのハッシュのように、1 つの長さの値にだけ `[,]` を使います。生成されたコードは、長さの異なる値をエラーで拒否しません：値をフィールドの長さに合わせます。マルチマップやタグのリストのように値の長さが異なることがある場合は、`[,,]` を使います：
>
> ```csharp
> [Val: D(20)] Map<string, string[,]>  tags_by_user;   // ✗ すべてのユーザーが同じ数のタグを持つ
> [Val: D(20)] Map<string, string[,,]> tags_by_user;   // ✓ 各ユーザーが個別の長さのリストを持つ（最大 20）
> [Val: D(32)] Map<string, byte[,]>    hash_by_file;   // ✓ すべてのハッシュが実際に同じサイズ
> ```

<a id="the-d-attribute"></a>
### `[D]` 属性

`[D(...)]` は、フィールドのすべての長さと次元を宣言します。引数は数値、`const` の名前、または `[ValueFor]` 定数です（[定数と列挙型](#constants-and-enums)を参照してください）。各数値の前のプレフィックスが、その数値の意味を示します：

| 引数     | 意味                                                                                                                                                                                                   | 使える対象                                           |
|:---------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|:-----------------------------------------------------|
| `N`      | 配列の長さ：`[]` ではちょうど `N`、`[,]` と `[,,]` では最大 `N`。<br>[コレクションの配列](#arrays-of-collections)では：項目（またはマップやセットのキー）が配列なら内側の配列の長さ、そうでなければ外側の配列の長さ | `[]`、`[,]`、`[,,]` で宣言したフィールド             |
| `+N`     | 固有の長さ：`string` では最大 `N` 文字、`Set` や `Map` では最大 `N` 項目                                                                                                                               | `string`、`Set`、`Map`（配列の項目としても使える）   |
| `-N`     | 定数長 `N` の次元                                                                                                                                                                                      | [多次元配列](#multidimensional-arrays)               |
| `~N`     | 最大 `N` で、フィールドの作成時に固定される次元                                                                                                                                                        | [多次元配列](#multidimensional-arrays)               |

<details>
<summary>AdHocAgent が引数でチェックすること</summary>

AdHocAgent は引数をチェックします：

| 宣言                                                   | 結果                                                                                                                                                         |
|:-------------------------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 引数なしの `[D()]`                                     | エラー、終了コード 2                                                                                                                                         |
| `[]`、`[,]`、`[,,]` のないフィールドに付けた `N`       | エラー：「*… a number without a sign is the length of an array, and the field is not one. Declare it an array - `int[]`, `int[,]` - or write the length of a string or a collection as `+N`.*」 |
| `string`、`Set`、`Map` 以外に付けた `+N`               | エラー                                                                                                                                                       |
| 配列に付けた 1 つの `-N` または `~N`                   | 外側の配列の長さとして受け入れます。AdHocAgent はプレフィックスを無視します：形式は角かっこが決めます。`[D(-3)] float[,]` は、作成時に固定される最大 3 の配列です。 |
| 角かっこのない `Map` または `Set` に付けた 1 つの `-N` または `~N` | エラー                                                                                                                                           |
| 2 つ以上の `-N` / `~N`                                 | 多次元配列                                                                                                                                                   |
| `[Key: D(...)]` または `[Val: D(...)]` 内の `-N` または `~N` | エラー：キーと値は多次元にできない                                                                                                                     |
| pack ヘッダーのフィールドに付けた `[D]`                | エラー：ヘッダーのサイズは固定（[pack から pack を組み立てる](#building-packs-from-packs)を参照してください）                                                |

</details>

> [!TIP]
> 通常の配列では、長さを符号なしの数値で書きます。形式は角かっこが選ぶからです。単独の `-N` や `~N` は形式のように見えますが、形式を選びません：
>
> ```csharp
> [D(-3)]   float[,]   waypoints;   // ✗ 「定数 3」に見えるが、[,] により「最大 3、作成時に固定」になる
> [D(3)]    float[,]   waypoints;   // ✓ 同じフィールドを素直に書いたもの
> [D(+3)]   float[,]   waypoints;   // ✗ エラー：+N は string、Set、Map 用
> [D(+100)] string     name;        // ✓ string に +N
> [D(100)]  string     name;        // ✗ エラー：符号なしの数値は配列の長さだが、フィールドは配列ではない
> ```

<a id="collection-limits-_defaultmaxlengthof"></a>
### コレクションの制限：`_DefaultMaxLengthOf`

配列、マップ、セット、文字列に明示的な長さがない場合、制限は 255 項目です（文字列では 255 文字）。プロジェクト全体でこれらの既定値を変更するには、`_DefaultMaxLengthOf` という名前の列挙型を宣言し、変更したいメンバーをその中に書きます：

```csharp
enum _DefaultMaxLengthOf
{
    Arrays  = 255,
    Maps    = 255,
    Sets    = 255,
    Strings = 255,
}
```

| メンバー       | 既定値  | 適用対象                                                                                                                                                                    |
|:---------------|:--------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `Arrays`       | 255     | 長さ `N` のない配列                                                                                                                                                         |
| `Maps`         | 255     | `+N` のないマップ                                                                                                                                                           |
| `Sets`         | 255     | `+N` のないセット                                                                                                                                                           |
| `Strings`      | 255     | `+N` のない文字列                                                                                                                                                           |
| `Uncompressed` | 1024    | このバイト数より長くなることがない pack は、チェーンの圧縮ステージを失います。<br>0 にすると、すべての pack で圧縮を維持します。<br>[変換チェーン](#transform-chains)を参照してください。 |

- 宣言しないメンバーは既定値のままです。AdHocAgent は名前の異なるメンバーを無視し、メッセージも表示しません。このため、スペルが正しいことを確認します：

  ```csharp
  enum _DefaultMaxLengthOf { Strings = 1000 }   // ✓ 文字列だけが変わり、配列、マップ、セットは 255 のまま
  enum _DefaultMaxLengthOf { String  = 1000 }   // ✗ スペルミス：無視され、文字列は 255 のまま
  ```
- インポートしたプロジェクトは、独自の `_DefaultMaxLengthOf` を宣言できます。インポートした設定が先に適用され、ルートプロジェクトの設定が最後に適用されます。その結果、ルートプロジェクトが優先されます（[記述の再利用](#reusing-descriptions)を参照してください）。
- この列挙型は AdHocAgent だけを構成します。生成されたコードには含まれません。

<a id="map-and-set"></a>
### Map と Set

`org.unirail.Meta` は `Map<K, V>` と `Set<K>` を宣言しています。既定では、マップやセットが保持できる項目は最大 255 個で、`[D(+N)]` は 1 つのフィールドの制限を設定します。

```csharp
using org.unirail.Meta;

class Inventory
{
    [D(+20)] Set<uint>          max_20_uints_set;
    [D(+20)] Map<Point, uint>   map_of_max_20_items;
}
```

キー、項目、値には、プリミティブ型、文字列、列挙型、pack、`DateTime`、`DateTimeDef` 型、配列を使えます：

- キーの型に付けた `?` は、null キーを 1 つ許可します。
- 値の型または項目の型に付けた `?` は、null 値を許可します。

```csharp
class Collections
{
    Set<byte?>           bytes_or_null;     // 項目は null でもよい
    Set<Point3>          points;            // 項目として pack
    Set<int[]>           arrays;            // 項目として配列
    Map<string?, int>    by_name;           // null キーを 1 つ許可
    Map<Point2, Point3>  pack_to_pack;      // 両側に pack
    Map<Mode?, Mode?>    enum_to_enum;      // 列挙型、両側とも null 許容
    Map<DateTime, int>   by_time;
    Map<int, bool>       flags;             // 「値」としての bool は問題ない
}
```

キーまたは値としての配列は、通常 `[,,]` です：各項目が個別の長さを持ちます。`[,]` では、マップのすべてのキー（またはすべての値）が同じ長さになります。[長さは誰のものか](#-or--whose-length-is-it)を参照してください。

一部のキーは、役に立つには情報が少なすぎます。AdHocAgent はこのようなキーを拒否します：

| 宣言                                     | 結果                                                                                                                                           |
|:-----------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------|
| `Set<bool>`、`Set<bool?>`                | エラー：「*The field `…` (…) is a Set of `bool`: it can hold only true and false. Use two bool fields, or a [Flags] enum.*」                     |
| `Map<bool, V>`                           | エラー：「*The field `…` (…) is a Map keyed by `bool`: it can hold two entries only. Use two fields, one for each key.*」                        |
| 空の pack である `Map` のキー            | エラー。空の pack は、存在しているという情報だけを運びます（[pack](#packs) を参照してください）。                                              |
| 空の pack である `Set` の項目            | エラー。理由は `Set<bool>` と同じです（[フィールド型としての空の pack](#an-empty-pack-as-a-field-type) を参照してください）。                 |
| `Map` または `Set` の中の `Map` または `Set` | サポートされていません。AdHocAgent は「*The field … (…) has the type …, which is not a type AdHoc knows*」で停止します（終了コード 23）。値として pack を使います。 |

代わりに宣言するもの：

```csharp
Set<bool>              seen;      // ✗ 項目は 2 通りしかない
bool                   seen_yes;  // ✓ 2 つの bool フィールド、または [Flags] 列挙型
bool                   seen_no;

Map<int, Map<int, int>> grid;     // ✗ Map の中の Map
class Row { [D(+100)] Map<int, int> cells; }
Map<int, Row>           grid;     // ✓ 値の pack が内側のマップを保持する
```

<details>
<summary>ジェネレーターが生成するもの</summary>

C# では、マップは `Dictionary<K, V>`、セットは `HashSet<K>` です。どちらにも、それを作成するメソッド、項目を追加するメソッド、定数としての制限があります：

```csharp
public Dictionary<string, int>? _event_data;
public Dictionary<string, int>? event_data_new(int _items) { ... }
public bool event_data(string key, int value) { ... }   // キーが新しい場合は true
public interface event_data__
{
    public const int TYPE_LEN_MAX = 50;                    // [D(+50)]
    public struct Key { public const int STR_LEN_MAX = 100; }
}
```

</details>

<a id="key-and-val-attribute-targets"></a>
### `[Key:]` と `[Val:]` の属性ターゲット

`Map` または `Set` フィールドに付けた属性は、コレクション自体に適用されます。キーの型または値の型に属性を適用するには、C# の属性ターゲットを使います：

- `[Key: ...]`：`Map` のキーまたは `Set` の項目用
- `[Val: ...]`：`Map` の値用

```csharp
[Key: D(+30)]               // 各文字列キー：最大 30 文字
[Val: D(100), X]            // 各値：最大 100 個の int のリスト、ZigZag varint
Map<string, int[,,]> MAP;

[D(+70)]                    // セット：最大 70 項目
[Key: D(30)]                // 各項目：最大 30 個の double のリスト
Set<double[,,]> SET;
```

| 規則                                                             | 違反した場合                                                                                                                   |
|:-----------------------------------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------|
| `[Val:]` は `Map` フィールドにだけ                               | エラー、終了コード 2                                                                                                           |
| `[Key:]` は `Map` または `Set` フィールドにだけ                  | エラー、終了コード 2                                                                                                           |
| ターゲット内の `[D]` は `N` と `+N` だけを使う                   | エラー：キーと値は多次元にできない                                                                                             |
| `[Key: D(+N)]` は文字列のキーまたは項目にだけ                    | エラー：AdHocAgent は `[Key: D(+30)] Set<double[,,]>` を拒否します。リストのキーには `[Key: D(30)]` を使います。               |
| `[Val: D(+N)]` は文字列の値にだけ                                | エラー：`+N` は文字列、Map、Set の長さです。`[Val: D(+100)] Map<int, string>` は問題ありません。                               |

varint 属性も、同じ方法で要素に適用します（[値がバイトになるしくみ](#how-values-become-bytes)を参照してください）：

```csharp
class Counters
{
    [Val: X]          Map<uint, int>           deltas;      // ZigZag varint の値
    [Key: V] [Val: V] Map<uint, uint>          both;        // varint のキーと値
    [Key: X]          Set<int>                 ids;         // varint の項目
    [D(-3, ~3, +200)] [Val: D(100), X] Map<Str30, int[,]>[] grids;   // 最大 200 項目のマップが 3 × (≤3) 個。各値は
                                                                       // 最大 100 個の varint int の配列、長さはマップごとに 1 つ
}                                                                      // （Str30 は TYPEDEF、下記を参照）
```

> [!TIP]
> 各属性リストは、それぞれのターゲットにだけ適用されます。リストの順序は関係ありません：
>
> - ターゲットのないリストは、フィールドに適用されます。
> - `[Key: ...]` は、キーまたは項目に適用されます。
> - `[Val: ...]` は、値に適用されます。
>
> `[D(+50)] [Val: X] Map<uint, int>` と `[Val: X] [D(+50)] Map<uint, int>` は同じフィールドです。多くのマップが 1 つの文字列の制限を使う場合は、値として文字列の [TYPEDEF](#typedef) を使うほうがわかりやすくなります（`Map<int, max_100_chars_string>`）。

多くのフィールドが複雑なキーと値の型を使う場合は、TYPEDEF でわかりやすくなります：

```csharp
class string_max_30_chars   { [D(+30)] string TYPEDEF; }
class list_of_max_100_ints  { [D(100), X] int[,,] TYPEDEF; }

class Lookup
{
    Map<string_max_30_chars, list_of_max_100_ints>[,,] MAP;    // このようなマップのリスト
}
```

<a id="multidimensional-arrays"></a>
### 多次元配列

**多次元配列**は、2 つ以上の次元を持つフィールドです。各次元は、定数長、またはフィールドの作成時に固定される長さを持ちます。宣言するには、プレフィックス付きの `[D]` 引数を次元ごとに 1 つ、合計 2 つ以上使います。フィールドに角かっこは不要です：

| 引数     | 次元                                         |
|:---------|:---------------------------------------------|
| `-N`     | 定数長 `N`                                   |
| `~N`     | 最大 `N`、フィールドの作成時に固定           |

```csharp
class Pack
{
    [D(-2, -3, -4)] int     ints;                         // 2 × 3 × 4 個の int
    [D(-2, ~3, ~4)] Point   points;                       // 2 × (≤3) × (≤4) 個の Point
    [D(-2, -3, -4)] string  strings_with_max_255_chars;   // 2 × 3 × 4 個の文字列
    [D(-5, -12, +40)] string? labels;                     // 最大 40 文字の null 許容文字列が 5 × 12 個
}
```

> [!CAUTION]
> プレフィックスを書きます：`[D(2, 3)]` は 2 × 3 の配列ではありません。プレフィックスのない数値は配列の長さで、角かっこが必要です。
>
> ```csharp
> [D(2, 3)]   int grid;   // ✗ エラー：符号なしの数値は配列の長さだが、フィールドは配列ではない
> [D(-2, -3)] int grid;   // ✓ 2 × 3 個の int
> ```

フィールドの次元は最大 32 です。それより多い場合、AdHocAgent は停止します（終了コード 2）：「[D] on the field … (…) declares … dimensions. A field has at most 32.」

**ジェネレーターが生成するもの。** 次元は宣言の順序を保ちます：

- `-N` 次元は、常にちょうど `N` 個のセルを持ちます。
- `~N` 次元は、自分のコードがフィールドを作成するときに最大 `N` の長さを得て、その後はこの長さを保ちます。

セルにアクセスするには、次元ごとに 1 つのインデックスを使います。メンバー名は、生成されたコードからコピーします。

フィールドに `~N` 次元が 1 つある場合、その次元の長さは、格納領域の長さを `-N` 次元の長さで割った値です。格納領域に直接代入でき、長さもそれに合わせて変わります。フィールドに `~N` 次元が 2 つ以上ある場合、格納領域からそれらの長さはわかりません。このため、格納領域は `<field>_new( d0, d1, … )` でだけ作成できます。pack の外では、格納領域は読み取り専用です：

```csharp
[D(-2, ~3)] int grid;   // grid = new int[ 2 * 5 ] ✓ - grid_d1 は 5
[D(~3, ~4)] int both;   // both_new( 2, 4 ) ✓ - 外部から both に代入するとコンパイルできない
```

**コレクションであるセル。** 角かっこを付けると、各セルがコレクションになります：

- 角かっこが 1 組の場合、各セルはその配列です。`[D(-7, -34)] string?[] blocks;` は 7 × 34 の配列で、各セルは 255 個の null 許容文字列の配列です。
- 角かっこが 2 組の場合、次元が外側の組に代わり、各セルは内側の配列です。`[D(-5, ~12, 6)] string[,][] grid;` は 5 × (≤12) の配列で、各セルはちょうど 6 個の文字列の配列です。
- 角かっこ付きのマップまたはセットは、マップまたはセットの多次元配列になり、次元が角かっこに代わります。

```csharp
class Grids
{
    [D(-3, ~3)]       Map<int[], byte?>[]  maps;          // 3 × (≤3) 個のマップ、それぞれ最大 255 項目
    [D(+100, -3, ~3)] Map<int, string>[]   maps_100;      // 3 × (≤3) 個のマップ、それぞれ最大 100 項目
    [D(-3, ~69, +10)] [Key: D(+100)] Set<string?>[] sets; // 最大 100 文字の文字列を最大 10 個持つセットが 3 × (≤69) 個
}
```

<a id="arrays-of-collections"></a>
### コレクションの配列

**コレクションの配列**は、項目が配列、マップ、またはセットである配列です。宣言するには、2 組目の角かっこを使います。AdHoc は型を C# とまったく同じように読み取ります。C# には、どの角かっこの組が外側の配列かを決める規則が 2 つあります：

1. **組の間に `?` がない場合、左の組が外側の配列です。** `string[][,,]` は、文字列のリスト（`[,,]`）の配列（`[]`）です。これはジャグ配列に関する C# の規則です。
2. **組の間の `?` は要素型を閉じます。** `string?[]?[,,]` では、要素は null 許容配列 `string?[]?` です。`?` の後の組が外側の配列です：null 許容の定数長配列のリスト（`[,,]`）です。

![色分けした 2 つの宣言です。上：[D (-100, 20, +50)] string?[][,,] a;。同じ色で -100 と左の角かっこの組を示します：外側の配列で、ちょうど 100 要素です。2 つ目の色で 20 と右の角かっこの組を示します：内側の各リストは最大 20 を保持します。3 つ目の色で +50 と string を示します：最大 50 文字です。4 つ目の色で ? を示します：文字列は null になることがあります。小さな図は外側の配列を 100 個のスロットとして示し、各スロットには個別の長さのリストがあります。下：string?[]?[,,] d;。枠で string?[]? を要素（null 許容の定数長配列）として示します。マークで、? の後の [,,] が外側のリストであることを示します。](docs/img/dev-05-nested-declaration.ja-JP.svg)

`[D]` の引数も、同じ部分に対応します：

- 符号なしの `N` は、要素（内側）の配列の長さです。
- 単独の `-N` または `~N` は外側の配列の長さで、その形式は角かっこが決めます。
- `+N` は、文字列の長さ、またはマップとセットの長さです。

| 宣言                                | 外側の配列                          | 要素                                                                         |
|:------------------------------------|:------------------------------------|:-----------------------------------------------------------------------------|
| `[D(-100)] string?[][,,] a;`        | `[]`：ちょうど 100                  | `[,,]`：最大 255 個の null 許容文字列のリスト                                |
| `[D(+50, -100)] string?[,,][,] b;`  | `[,,]`：最大 100                    | `[,]`：作成時に設定される 1 つの長さの配列。文字列は最大 50 文字             |
| `[D(~11, 12, +13)] string?[,][] c;` | `[,]`：最大 11、作成時に固定        | `[]`：最大 13 文字の null 許容文字列をちょうど 12 個持つ配列                 |
| `string?[]?[,,] d;`                 | `[,,]`：最大 255                    | `[]?`：null 許容文字列をちょうど 255 個持つ null 許容配列                    |
| `Map<int[,,], int[,,]>[,] e;`       | `[,]`：最大 255、作成時に固定       | マップ                                                                       |
| `[D(3)] Set<Item>[] f;`             | `[]`：ちょうど 3                    | 最大 255 個の `Item` pack のセット                                           |
| `Map<int[,,]?, byte[,]>?[]? g;`     | `[]`：ちょうど 255                  | null 許容のマップ。キーは null 許容の int リスト、値は 1 つの長さの byte 配列 |

各レベルは、それぞれ独自の null 許容性を持ちます：

- フィールド（常に省略可能）
- 内側のコレクション（`Set<int>?[]`、`T[]?[,,]`）
- 項目（`T?`）
- マップのキーと値（`Map<K?, V?>`）

**ジェネレーターが生成するもの。** 生成されたコードでも、外側の配列と内側のコレクションはそれぞれの形式を保ちます。上の `b` の場合：

- 外側の `[,,]` は、最大 100 要素を保持します。
- 各要素は 1 つの長さを持つ配列で、その長さはフィールドの作成時に設定されます。
- 各文字列は、最大 50 文字を保持します。

各レベルの制限は、通常の配列と同じく、フィールドの定数です（`ARRAY_LEN_MAX`、`STR_LEN_MAX`、...）。メンバー名は、生成されたコードからコピーします。

<a id="packs-and-enums-as-field-types"></a>
### フィールドの型としての pack と列挙型

型が pack であるフィールドは、その pack の完全なインスタンスを親の中に持ちます。型が列挙型であるフィールドは、列挙型の定数を 1 つ持ちます。pack フィールドは常に省略可能ですが、列挙型フィールドは `?` を付けた場合にだけ省略可能です。

<details>
<summary>例：フィールドの型としての pack と列挙型</summary>

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface MyProject3
    {
        /// <see cref="InJAVA"/>
        struct Server : Host
        {
            public class QuitRoomResponse
            {
                MID?     mid;           // 省略可能な列挙型
                [X] int? result;
            }
        }

        public class RoomInfo
        {
            [X] long  id;
            [X] int?  rank;
        }

        enum RoomType { CLASSICS = 1, ARENA = 2, }

        enum MID { ServerRegisterReq = 1001, ServerRegisterRes = 1002, ServerListReq = 1003, ServerListRes = 1004, }

        /// <see cref="InTS"/>
        struct Client : Host
        {
            public class RoomChangeResponse
            {
                MID?      mid;
                RoomInfo? roomInfo;     // プロジェクトレベルで宣言した pack

                public class EnterRoomRequest
                {
                    MID?     mid;
                    RoomType tYpe;      // `type` はターゲット言語の予約語
                    [X] int  rank;
                }
            }
        }

        // @MyProject3：ホストや他の pack の中で宣言したものを含む、プロジェクトのすべての pack（Pack Set を参照）
        interface MainConnection : Connects<Server, Client>{ [_____lr_____<@MyProject3>] struct Start { } }
    }
}
```

</details>

**再帰的な pack。** pack は、直接または他の pack を経由して、自分自身を参照できます。ツリーは、自分自身のコレクションを持つ pack です：

```csharp
class Folder
{
    string                    name;
    [D(65535)] Folder[,,]     folders;   // サブフォルダー：pack が自分自身を参照する
    [D(65535)] FileEntry[,,]  files;
}

class FileEntry
{
    string                    name;
    ulong                     size;
    [D(32)] Binary[]          sha256;
}
```

複数の pack を経由する循環も許可されます（`A` が `B` を持ち、`B` が `A` を持つ）。AdHocAgent が循環を見つけるので、循環のために他に何かを宣言する必要はありません。

1 つの pack だけが列挙型を使う場合は、その列挙型をその pack の中で宣言できます（[pack](#packs) の入れ子の pack を参照してください）。

フィールドの型としての列挙型の規則は、[定数と列挙型](#constants-and-enums)にあります：

- 列挙型には、少なくとも 2 つの定数が必要です。`[Role]` 列挙型には 1 つ必要です。
- 列挙型のすべての定数が 1 つの同じ値を持つ場合、その列挙型は `bool` になります。
- `struct` または `interface` の定数セットは、フィールドの型にできません。

フィールドの型として使うと、インスタンスフィールドのないクラスは `bool` になります。これは、分岐が送信する空の pack にも、どの分岐も送信しない定数セットにも当てはまります。[pack](#packs) の空の pack を参照してください。

この章の型は、1 つの pack の中で一緒に使えます：

```csharp
class max_100_chars_string { [D(+100)] string TYPEDEF; }

class TeamCoordination
{
    public uint                        team_id;
    [D(-3)]   float[,]                 waypoints;   // 最大 3、作成時に固定
    max_100_chars_string               objective;
    [D(+10)]  Set<max_100_chars_string> members;    // 最大 10 個の名前
    [D(100)]  Binary[,]                raw_data;    // 最大 100 バイト
    [D(+50)]  Map<max_100_chars_string, int> scores;
}
```

<a id="binary"></a>
### Binary

`Binary`（`org.unirail.Meta` の型）は生のバイトです。`Binary` の配列は、AdHoc が送信および受信するものの、解釈はしないバイトの並びです。`Binary` は各言語で、その言語の通常のバイト型になります：Java では符号付きの `byte`、C# では符号なしの `byte` です。

| 言語       | `[D(N)] Binary[]`                 | `Binary[,]`                     | `Binary[,,]`                    |
|:-----------|:----------------------------------|:--------------------------------|:--------------------------------|
| C#         | `byte[]`                          | `byte[]`                        | `List<byte>`                    |
| Java       | `byte[]`（符号付き）              | `byte[]`（符号付き）            | `ByteList.RW`                   |
| TypeScript | `Uint8Array`                      | `Uint8Array`                    | `Uint8List.RW`                  |
| Rust       | `[u8; N]`                         | `Vec<u8>`                       | `Vec<u8>`                       |
| Go         | `[]uint8`                         | `[]uint8`                       | `[]uint8`                       |
| C++        | `std::array< std::uint8_t, N >`   | `std::vector< std::uint8_t >`   | `std::vector< std::uint8_t >`   |
| C          | `uint8_t [N]`                     | `adhoc·Vec_u8`                  | `adhoc·collections·UByteList`   |
| Swift      | `InlineArray< N, UInt8 >`         | `[UInt8]`                       | `[UInt8]`                       |
| Dart       | `Uint8List`                       | `Uint8List`                     | `Uint8List_RW`                  |
| Python     | `Array[int]`。`bytes`、`bytearray`、`memoryview`、または任意のバッファーから設定 | `[D(N)] Binary[]` と同じ | `List[int]`   |

配列フィールドは、値を持たないことがあります。値のない配列の表し方は、言語ごとに異なります：

- Rust：`Option<…>`
- C++：`std::optional< … >`
- Swift：オプショナル（`nil`）
- C：配列に `bool` フラグ `<field>_some` があります。
- Python：`None`
- その他の言語：`null`（Go では `nil`）

Python では、`Array` と `List`（`org.unirail.collections`）はフィールドのビューで、自分のコードはそれらをその場で読み取ります。

`Binary` 配列は、**長さが形式の一部である**バイトに使います：ハッシュ、署名、固定サイズのタグです。定数長の配列は長さを送信せず、バイトだけを送信します：

```csharp
using org.unirail.Meta;

class Result
{
    [D(32)] Binary[] sha256;   // ちょうど 32 バイト、長さのプレフィックスなし
    [D(4)]  Binary[] tag;      // ちょうど 4 バイト
}
```

長さが値に属する場合（blob、シリアル化されたオブジェクト、ファイル）は、通常 `File` または `Stream` フィールドのほうが適しています。このようなフィールドは、ソケットバッファーとチャネルの間でバイトを移動し、バイトを配列に保持しません。`Binary`、`File`、`Stream` の選び方については、[ストリーム](#streams)を参照してください。

<details>
<summary>抽象 pack の Binary フィールド</summary>

**抽象 pack の `Binary` フィールド。** ホストは pack を自分で実装できます（抽象実装。[ホスト、言語、生成されたコード](#hosts-languages-generated-code)を参照してください）。このような pack には、埋める配列がありません。代わりに C#、Java、TypeScript、Go、C++、Dart では、pack はソケットバッファーへのウィンドウを受け取ります。ウィンドウは要素 `item` から始まり、次のものを含みます：

- ホストが受信するとき：バッファーのこの一部分が保持する、フィールドのバイト
- ホストが送信するとき：バッファーのこの一部分にある、フィールドのバイト用の領域

自分のコードは、必要に応じてウィンドウを読み取るか、埋めます。バイトは、配列、別のバッファー、またはファイルとの間で直接やり取りできます。コーデックは、一部分ごとにウィンドウメソッドを 1 回呼び出します。その後、自分のコードがウィンドウで何をしたかに関係なく、ウィンドウの先へ進みます。フィールド `data` のウィンドウメソッドは次のとおりです：

| 言語       | 受信                                                                                            | 送信                                                                                                  |
|:-----------|:------------------------------------------------------------------------------------------------|:------------------------------------------------------------------------------------------------------|
| C#         | `void _data(Base_.Receiver ctx, Base_.Receiver.Slot __slot, int item, ReadOnlySpan<byte> src)`  | `void _data(Base_.Transmitter ctx, Base_.Transmitter.Slot __slot, int item, Span<byte> dst)`          |
| Java       | `void _data(Base_.Receiver ctx, Base_.Receiver.Slot __slot, int item, java.nio.ByteBuffer src)` | `void _data(Base_.Transmitter ctx, Base_.Transmitter.Slot __slot, int item, java.nio.ByteBuffer dst)` |
| TypeScript | `_dataˎ(ctx: Base_.Receiver, __slot: Base_.Receiver.Slot, item: number, src: Uint8Array): void` | `_data̍(ctx: Base_.Transmitter, __slot: Base_.Transmitter.Slot, item: number, dst: Uint8Array): void`  |
| Go         | `Data_Set(ctx *Receiver_.Receiver, __slot *Receiver_.Slot, item int, src []byte)`               | `Data_Get(ctx *Transmitter_.Transmitter, __slot *Transmitter_.Slot, item int, dst []byte)`            |
| C++        | `void _data(rx::Rx& _src, std::int32_t item, org::unirail::AdHoc::Bytes src)`                   | `void _data(tx::Tx& _dst, std::int32_t item, org::unirail::AdHoc::MutableBytes dst) const`            |
| Rust       | ウィンドウなし：`fn _data_new(&mut self, len: usize) -> &mut [u8]` が、コーデックがバイトをコピーする先の格納領域を返す | ウィンドウなし：`fn _data(&self) -> Option<&[u8]>` が、コーデックがコピーして取り出すバイトを返す |
| C          | ウィンドウなし：`gen·__·Pack·data_new(self, n)` が、コーデックがバイトをコピーする先の格納領域を返す | ウィンドウなし：コーデックは、フィールドのアクセサー関数が返す格納領域からバイトをコピーして取り出す |
| Dart       | `void $data$g(Base_.Receiver ctx, Base_.Receiver_Slot __slot, int item, Uint8List src)`         | `void $data$v(Base_.Transmitter ctx, Base_.Transmitter_Slot __slot, int item, Uint8List dst)`         |
| Swift      | ウィンドウなし：`mutating func _data_mut(_ body: (inout [UInt8]?) …)` が、コーデックがバイトをコピーする先の格納領域を貸し出す | ウィンドウなし：`func _data(_ body: (borrowing [UInt8]?) …)` が、コーデックがコピーして取り出すバイトを貸し出す |
| Python     | 抽象 pack は、C と同じく、ホストの C の部分で実装する                                           | C と同じ                                                                                              |

TypeScript の名前は修飾文字で終わります：受信用は U+02CE、送信用は U+030D です。これらの名前は、生成されたコードからコピーします。

他のメソッドも、ウィンドウメソッドと一緒に動作します：

- **受信。** 最初のウィンドウの前に、コーデックは `_data_new(ctx, slot)`（Go では `Data_new`）を呼び出してフィールドを割り当てます。長さが送信される場合（`[,]`、`[,,]`）、このメソッドは `items_count` も受け取ります。`[,,]` フィールドの場合、C# と Go には `_data_done(ctx, slot, recent, total)`（`Data_done`）もあります。コーデックは、最後の項目を受信したときにこのメソッドを呼び出します。
- **送信。** `_data()`（Go では `Data()`）は、フィールドに値があるかどうかを示します。`_data_len`（`Data_len()`）は、送信する項目数を返します。

Rust、Swift、C では、抽象 pack はフィールドの格納領域をコーデックに渡します。コーデックは、生成された pack の場合と同じく、ソケットバッファーのブロック全体をこの格納領域との間でコピーします。

同じウィンドウは、通常のフィールドにある、1 バイトの要素のすべての配列に適用されます。ただし、要素が格納されたままの形で送信される場合（`sbyte`、`byte`、1 バイトの列挙型）に限ります。このような配列でも、多次元配列の中、および `Map` や `Set` のキーまたは値としては、要素ごとのメソッドを保ちます。

</details>

<a id="typedef"></a>
### TYPEDEF

**TYPEDEF** は、フィールドの型に名前を付けます。これは新しい型ではなく、エイリアスです。この型のフィールドは、元の型のフィールドとまったく同じで、その制約もすべて同じです。複数のフィールドが同じ制約で同じ型を使う場合は、TYPEDEF を宣言します。こうすると、型を 1 か所だけで変更できます。

TYPEDEF は、`TYPEDEF` という名前のフィールドを 1 つ持つクラスです。クラスの名前が、このフィールドの型のエイリアスになります。

```csharp
class max_6_chars_string    { [D(+6)]     string TYPEDEF; }
class max_7000_chars_string { [D(+7_000)] string TYPEDEF; }

class Packet
{
    max_6_chars_string                     string_field_with_max_6_chars;
    max_7000_chars_string                  string_field_with_max_7000_chars;
    [D(100)] max_7000_chars_string[]       array_of_100_strings_with_max_7000_chars;
}
```

TYPEDEF は、型を置けるすべての場所で使用できます：

- フィールド
- 配列の項目（角かっこはフィールド側に残ります：`max_7000_chars_string[]`）
- マップのキーまたはマップの値
- セットの項目

TYPEDEF に付けたドキュメントコメントは、エイリアスを説明します。

```csharp
/// 長いテキスト用に、文字列の既定の制限（255 文字）を上書きします。
class max_65_000_chars { [D(+65_000)] string TYPEDEF; }

/// 最大 30 文字の文字列キー。
class Str30 { [D(+30)] string? TYPEDEF; }

/// 最大 100 個の varint int からなる可変長リスト。
class List100_intsX { [D(100), X] int[,,] TYPEDEF; }

class Lookup
{
    [D(-3, ~3, +200)] Map<Str30, List100_intsX>[] tables;
}
```

**エイリアスと一緒に伝わるもの。** エイリアスは、`TYPEDEF` フィールドの次の特性を、それを使う各フィールドに渡します：

- 型とその null 許容性
- `[D]` の長さと次元
- `[S]` と `[MinMax]`
- varint 属性 `[A]`、`[V]`、`[X]`

varint 属性は、TYPEDEF を使うフィールドではなく、TYPEDEF に宣言します。

```csharp
class my_varint_int_type { [X] int TYPEDEF; }   // 分布は、エイリアスを使うすべての場所に伝わる
```

各制約は、TYPEDEF またはフィールドのどちらか 1 か所だけに宣言します。

```csharp
class Name30 { [D(+30)] string TYPEDEF; }

[X] my_varint_int_type v;     // ✗ 終了コード 2：varint 属性は TYPEDEF に付ける
my_varint_int_type     v;     // ✓ [X] はエイリアスと一緒に伝わる
[D(+50)] Name30 name;         // ✗ エラー：TYPEDEF がすでに文字列の制限を設定している
Name30          name;         // ✓ 最大 30 文字
[D(10)] Name30[] names;       // ✓ 配列の長さはフィールドのもの、文字列の制限はエイリアスのもの
```

組み込み型 `longJS` と `ulongJS` は、この種類の TYPEDEF です。どちらも `[MinMax]` の範囲を持ちます。

エイリアスの後の `?` はフィールドに適用されます。エイリアス内部の項目には決して適用されません。項目が値を持たない可能性がある場合は、そのことを TYPEDEF に宣言します。

```csharp
class Age  { [MinMax(0, 150)] byte TYPEDEF; }
class Key  { [D(32)] Binary[] TYPEDEF; }
class NKey { [D(32)] Binary?[] TYPEDEF; }

Age?  age;      // ✓ 年齢を持たないことがある
Key?  key;      // ✓ Key key と同じ：配列フィールドは常に省略可能で、その 32 バイトはただのバイト
NKey  bytes;    // ✓ 32 バイトで、各バイトは存在しないことがある（TYPEDEF がそう宣言している）
```

**規則。**

| 宣言 | 結果 |
|:--|:--|
| TYPEDEF とフィールドの両方が、マップまたはセットの長さ、外側の配列、要素の配列、または文字列の制限を宣言する | エラー：「*… and the TYPEDEF … it uses both declare a collection length, an array or a string cap. Declare it in one of them.*」 |
| `Map` または `Set` を宣言する TYPEDEF を、`Map` のキーまたは `Set` の項目として使う | エラー：「*… This nested Map/Set declaration is not supported*」 |
| `Map` の値として使う TYPEDEF が、`Map` または `Set`、マップまたはセットの長さ、外側の配列、または次元を宣言する | サポートされていません。agent はまだこのエラーを検出しません。このように宣言しないでください。 |
| 分岐に列挙された TYPEDEF | エラー：TYPEDEF は送信可能な pack ではなく、フィールドの型にすぎません（[pack](#packs) を参照） |

TYPEDEF は番号テーブルに行を持ちません（[番号テーブル](#numbers-tables)を参照）。

> [!WARNING]
> **TYPEDEF に変換チェーンや trim を書かないでください。** `TYPEDEF` フィールドに付けた[変換チェーン](#transform-chains)や [trim](#trims) は、エイリアスを使うフィールドには伝わりません。agent は警告を出しません。
>
> ```csharp
> class CutPayload  { [ToStream<FromProducer>] Payload TYPEDEF; }   // trim はどこにも伝わらない
> class ZstdPayload { [Zstd]                   Payload TYPEDEF; }   // チェーンはどこにも伝わらない
> ```
>
> チェーンと trim は、エイリアスを使うフィールドに書きます。または、それらをフローに入れます。フローは伝わります。フレーミングとチェーンに 1 つの名前を付けるには、TYPEDEF の代わりに名前付き `Stream` pack を使います。その pack 型のフィールドは、pack のチェーンと trim を受け取ります。[変換チェーン](#transform-chains)と[ストリーム](#streams)を参照してください。

<a id="alternatives-exactly-one-of-several"></a>
### 選択肢：複数のうち 1 つだけ

AdHoc には共用体型がありません。共用体が表すデータの形は、どれも pack と省略可能なフィールドで表せます。

| データ | 宣言 |
|:--|:--|
| 複数の選択肢のうち 1 つだけ | 選択肢ごとに省略可能なフィールドを 1 つ持つ pack。受信側は、どのフィールドが設定されているかを調べます。 |
| 同時に 1 つ以上の選択肢 | 同じ pack（変更なし） |
| フィールドを共有する選択肢 | 基底 pack と、継承またはミックスイン。こうすると、共有するフィールドを 1 回だけ宣言します。<br>各選択肢は、それぞれ独立した pack です（[pack から pack を組み立てる](#building-packs-from-packs)を参照）。 |
| 複数の種類のうちの 1 つである pack 全体 | 複数の pack。どの pack が届いたかは、ワイヤー ID が示します。<br>分岐は、ある側が送信できる pack を列挙します（[Actor、状態、分岐](#actors-states-branches)を参照）。<br>ほとんどのイベント型と応答型は、フィールドではなく、ここに当てはまります。 |
| コレクションの要素ごとの選択 | 要素ごとの pack。選択肢を省略可能なフィールドにします：`class Item { A? a; B? b; }` を使った `Item[] items` |

```csharp
class Value                     // 3 つのうち 1 つだけ
{
    string?   text;
    ulong?    amount;
    Response? response;
}
```

（フィールドの名前を、`number`、`type`、またはターゲット言語の他のキーワードにすることはできません。[記述ファイル](#the-description-file)を参照してください。）

設定されていない選択肢のコストは 1 ビットです（[値がバイトになるしくみ](#how-values-become-bytes)を参照）。共用体型は、選択肢がちょうど 1 つだけ設定されていることも保証します。AdHoc では、pack に値を入れるコード自身が、これを保証する必要があります：

1. pack のドキュメントに規則を書きます。
2. pack を作るコードが規則に従っていることを確かめます。
3. 受信側では、決まった順序で選択肢を読みます。

C# では、上記の `Value` に対して次のように書きます。

```csharp
if( v.text != null )            show( v.text );       // 文字列：存在しないときは null
else if( v.amount_hasValue )    pay( v.amount );      // 省略可能なプリミティブ型：_hasValue で調べる
else if( v.response != null )   handle( v.response ); // pack：存在しないときは null
else                            reject();             // どれも設定されていない：送信側が規則を破った
```

**型が決まっていない値。** AdHoc には `Object` 型もありません。値についてわかっていることに応じて、宣言を選びます。

| わかっていること | 宣言 |
|:--|:--|
| 取り得る型の集合 | 上記と同じ、省略可能な選択肢からなる pack |
| 固定サイズのシリアル化されたバイトであること | `[D(N)] Binary[]` |
| 可変サイズのシリアル化されたバイトであること | `[S(N)] File` フィールド（[ストリーム](#streams)を参照） |

<a id="time-types"></a>
### 時間型

AdHoc には、最も単純なものから最もコンパクトなものまで、4 つの時間型があります。どの型も、数値（ミリ秒の数、または宣言した精度のステップ数）として送信されます。

| 型 | 値の意味 | アンカー | サイズ | 余剰容量の使い道 |
|:--|:--|:--|:--|:--|
| `DateTime` | ある時点 | Unix エポック | 6 バイト | - |
| `DateTimeDef` | 宣言した範囲内の時点 | 固定の `min` | 宣言した精度で範囲を表せる最小の整数バイト数 | `max` を延ばす。または `@precision` で `precision` を細かくする |
| `TimeSpanDef` | 現在で終わるウィンドウ内の、最近の時点 | 受信側の現在時刻 | ウィンドウと 1 分のマージンを表せる最小の整数バイト数 | `precision` を細かくする |
| `Duration` | 何かにかかった時間（0 から宣言した最大値まで） | 0 | 1～7 バイト | `max` を引き上げる |

![上下に並んだ 3 つのパネルです。DateTimeDef パネル：min 2000-01-01 から始まるタイムラインです。実線は、要求した 2050-01-01 までの範囲を示します。破線は、拡張後の max 2136-02-07 までの延長を示します。タイムラインの横に 4 つの整数バイトのボックスがあり、31 ビットが使われ、1 ビットが余っています。TimeSpanDef パネル：約 27.96 時間の 1 周期のリングで、受信側の現在時刻に印があります。使える履歴は現在時刻で終わり、その後に 1 分のマージンの区間が続きます。値は、現在時刻の 1 分後に終わる周期にデコードされます。3 つの整数バイトのボックスは、すべてのビットが使われていることを示します。Duration パネル：0 から始まる線です。実線は、要求した max 30,000 ステップを示します。破線は、引き上げ後の max 65,535 ステップを示します。線の横に 2 つの整数バイトのボックスがあります。](docs/img/dev-05-time-types.ja-JP.svg)

> [!IMPORTANT]
> `DateTimeDef`、`TimeSpanDef`、`Duration` の型は、**`class`** として宣言します。`struct` として宣言しないでください。agent は、`Host`（またはホストの `Modify`）以外のインターフェイスを実装する `struct` を拒否します。メッセージは「The struct … implements interfaces, so it is not a constants set, and it is not a host either」です。agent は、時間型のプロパティが `public` でなくても読み取ります。
>
> ```csharp
> struct Day : DateTimeDef { public TimeSpan precision => TimeSpan.FromDays(1); }   // ✗ 拒否される：struct
> class  Day : DateTimeDef { TimeSpan precision => TimeSpan.FromDays(1); }          // ✓ public でない：agent はこれも読み取る
> class  Day : DateTimeDef { public TimeSpan precision => TimeSpan.FromDays(1); }   // ✓
> ```

時間型はフィールドの型にすぎません。分岐に入れると、エラーになります。

<a id="datetime"></a>
#### `DateTime`

通常の `DateTime` フィールドは、時点を Unix エポックからのミリ秒数として保持します。範囲は 1970-01-01 から 9999-12-31 までなので、それより前の日付は保持できません。値はワイヤー上で 6 バイトを使います。null 許容の `DateTime?` は、範囲の最大値を null として使います。

```csharp
class Pack
{
    DateTime  createdAt;
    DateTime? deletedAt;
}
```

C# では、このフィールドは `DateTime` です。Java では、アノテーション `@AdHoc.DateTime` を付けたミリ秒の `long` です。agent は、`DateTime` フィールドの `[MinMax]` を拒否します（[値がバイトになるしくみ](#how-values-become-bytes)を参照）。日付の範囲を小さくするには、`DateTimeDef` を使います。

<a id="datetimedef-a-moment-within-a-declared-range"></a>
#### `DateTimeDef`：宣言した範囲内の時点

歴史上の固定した点から始まる時点（生年月日、登録日時、監査記録）には、`org.unirail.Meta.DateTimeDef` を使います。値は、`min` からの `precision` ステップの数です。

`value = (time − min) / precision`

`DateTimeDef` を実装するクラスを宣言し、必要なメンバーをオーバーライドします。

| メンバー | 意味 | 既定値 |
|:--|:--|:--|
| `min` | アンカー：最も早い時点 | `DateTime.MinValue`（0001-01-01） |
| `max` | 必要な最も遅い時点 | `DateTime.MaxValue`（9999-12-31） |
| `precision` | 1 ステップ | `TimeSpan.FromMinutes(1)` |

```csharp
class Seconds50Years : DateTimeDef
{
    public DateTime min       => new(2000, 1, 1);
    public DateTime max       => new(2050, 1, 1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}

class UserProfile
{
    Seconds50Years joinedAt;
}
```

**サイズの決定。** agent は、`min` と `max` の間のステップ数を数え、そのステップ数に必要なビット数を求め、そのビット数を整数バイトに切り上げます。秒単位の 50 年は約 1.58 · 10⁹ ステップで、31 ビット、つまり 4 バイトになります。その結果、4 バイト目に余剰容量が残ります。agent は、これを次の 2 つの方法のどちらかで使います：

- **範囲の拡張（既定）。** 精度は宣言どおりのままで、バイトがいっぱいになるまで `max` が先に進みます。`Seconds50Years` では、`max` は 2136-02-07 06:28:15（`min` の 2³² − 1 秒後）になります。拡張は `DateTime.MaxValue` で止まります。
- **精度の向上（`@precision`）。** プロパティの名前の前（`public TimeSpan @precision => ...`）、またはその型の前（`public @TimeSpan precision => ...`）に `@` を書きます。すると、次のようになります。
  - 範囲は要求した範囲の近くに留まり、余剰ビットによってステップが細かくなります。
  - agent は、余剰ビット 1 つごとに精度を 2 で割ります。下限は 1 ms です（マイクロ秒型では 1 µs）。
  - `max` は、`min` に、新しいステップでのバイトの全容量を足した値になります。これは要求した範囲の最大約 2 倍です。ステップが下限で止まった場合は、それより大きくなります。
  - 範囲の拡張と同様に、`max` は `DateTime.MaxValue` で止まります。

```csharp
class Decade : DateTimeDef
{
    public DateTime min        => new(2020, 1, 1);
    public DateTime max        => new(2030, 1, 1);
    public TimeSpan @precision => TimeSpan.FromMinutes(1);   // 必要なのは 23 ビット、割り当ては 24 ビット
}
```

`Decade` は 23 ビットを必要とし、3 バイトを得ます。`@precision` を使うと、余剰ビットによってステップが半分（30 秒）になり、`max` は 2035 年 12 月ごろに移ります。`@` がない場合、ステップは 1 分のままで、`max` は 2051 年 11 月ごろに移ります。

`max` を宣言します。その既定値は 9999 年の末だからです。2020 年から 1 分の精度では、約 4.2 · 10⁹ ステップで、4 バイトになります。`max => new(2050, 1, 1)` とすると、同じ型が 3 バイトで済み、範囲の拡張によって `max` は 2051 年後半に移ります。サイズの他の例を示します：

- 1 日の精度で 50 年は 15 ビット、つまり 2 バイトです。
- ミリ秒の精度で 1 日は 27 ビット、つまり 4 バイトです。

`DateTimeDef` が変えるのは、時点が使うバイト数だけです。これは、すべてのホストで、両方向に同じように働きます。両側のコードは、通常の日時の値を扱います。

**規則。**

| 宣言 | 結果 |
|:--|:--|
| `max` が `min` より前 | エラー |
| `precision` が 0 または負 | エラー：「*precision must be a positive time span*」 |

生成された型には、最終的な `min` と `max`（拡張後の値、Unix エポックからのミリ秒）と、`precision`（ミリ秒）が入ります。

> [!WARNING]
> - **`min` には、1 年以降の任意の時点を指定できます（1970 年より前でも可能）。** `DateTimeDef` は、常に `min` からの線形な範囲です。周期的なウィンドウは `TimeSpanDef` だけです。既定の `min`（1 年）はビットを消費するので、必要な `min` を宣言します。
> - **日単位の `precision` は、暦の日付になります。** この日付の年、月、日は UTC で、ローカルのタイムゾーンを含みません。このため、午前 0 時が前日にずれることはありません。
> - **1 ミリ秒より細かい `precision` は、マイクロ秒型になります。** ステップが整数ミリ秒の場合、型はミリ秒のままです。それ以外のすべてのステップ（`TimeSpan.FromTicks(10)` は 1 µs）では、`min`、`max`、`precision` はマイクロ秒になります。このような範囲が保持できるのは最大 2⁵³ − 2 ステップ（1 µs で約 285 年）なので、TypeScript はこれを number に保持できます。agent は 1 µs より細かいステップを拒否します。そのような値は通常の `long` に保持します。
> - **エンコーダーは、`min` … `max` の範囲外の値を拒否しません。** 生成されたエンコーダーは、範囲を法としてそれらの値を折り返します。このため、範囲は自分のコードでチェックします。

<a id="timespandef-a-recent-moment"></a>
#### `TimeSpanDef`：最近の時点

値が常に最近のもので、日付よりもどれだけ前の時点かが重要な場合（テレメトリのサンプル、センサーのリングバッファー、セッションのアクティビティ）は、`org.unirail.Meta.TimeSpanDef` を使います。値は、周期内の位置をエンコードします。受信側は、この位置を自身のタイムライン上の、受信側の現在時刻の 1 分後に終わる 1 周期分のウィンドウに置きます。バイトを消費するのは、この最近の時点のウィンドウだけです。暦全体がバイトを消費することはありません。

| メンバー | 意味 | 既定値 |
|:--|:--|:--|
| `interval` | 必要な履歴のウィンドウ | `TimeSpan.FromDays(1)` |
| `precision` | 少なくとも必要なステップ | `TimeSpan.FromSeconds(1)` |

```csharp
class SecondsADay : TimeSpanDef
{
    public TimeSpan interval  => TimeSpan.FromDays(1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}

class Sample
{
    SecondsADay taken;
}
```

**サイズの決定。** agent は、`interval / precision` ステップと 1 分のマージンを保持できる最小のバイト数（最大 8）を選びます。次に、`interval` + 1 分を、これらのバイトの全容量で分割します。その結果、次のようになります：

- 実際のステップは、通常、要求したステップより細かくなります：`(interval + 1 minute) / capacity` を整数ミリ秒に切り上げた値です。
- 周期（`capacity × step`）は、`interval` より少し長くなります。

整数ミリ秒でない `precision` は、マイクロ秒単位で数えるマイクロ秒型になります。agent は、1 µs より細かいステップと、0 または負の `interval` や `precision` に対してエラーを報告します。

たとえば、モニターが直近 27 時間を 1 秒の精度で保持するとします。必要なのは 97,200 ステップなので 3 バイト（16,777,216 ステップ）になり、1 分のマージンも収まります。精度は ⌈97,260,000 ms / 16,777,216⌉ = 6 ms になります。周期は 16,777,216 × 6 ms = 100,663,296 ms で、約 27.96 時間です。上記の `SecondsADay` も同じ結果になります：3 バイト、6 ms のステップ、約 27.96 時間の周期です。

**マージンが必要な理由。** 送信側の時計が受信側の時計より少し進んでいると、送信側は、受信側にとって未来の時点を送信します。1 分のマージンは、このような時点を受け入れます。このような値も現在の周期にデコードされ、1 周期分過去にはデコードされません。

**使用規則。** 現在と、生成されたコードが示す有効な最も古い時点（現在 −（周期 − 1 分））の間の時点だけを使います。それより古い値は、後の周期にデコードされるため、あいまいになります。C# では、フィールドを設定する前に次のチェックを行います。

```csharp
if( when < SecondsADay.EarliestValidDate ) store_elsewhere( when );   // 古すぎる：約 28 時間後の時点として戻ってくる
else                                       sample.taken = when;
```

<details>
<summary>各言語での有効な最も古い時点</summary>

| 言語 | 有効な最も古い時点 |
|:--|:--|
| C# | `SecondsADay.EarliestValidDate`（`DateTime`） |
| Java | `SecondsADay.DT.getEarliestValidMillis()`（ミリ秒）、`getEarliestValidDateTime()`（エンコードされた値） |
| TypeScript | `SecondsADay.DT.EarliestValidMillis`（ミリ秒）、`EarliestValidDateTime`（エンコードされた値） |
| Rust | `SecondsADay::earliest_valid_date()`（`std::time::SystemTime`） |
| Go | `SecondsADay_EarliestValidDate()`（`time.Time`） |
| C++ | `SecondsADay::EarliestValidDate()`（`SecondsADay::DateTime`、型の単位の `std::chrono::sys_time`） |
| C | `gen·__·SecondsADay·EarliestValidDate()`（Unix エポックからのミリ秒、`int64_t`。マイクロ秒型では `EarliestValidDate_micros()`） |
| Swift | `SecondsADay.earliest_valid_date()`（ライブラリの `std.SystemTime`） |
| Dart | `SecondsADay.DT.EarliestValidMillis`（ミリ秒）、`EarliestValidDateTime`（エンコードされた値） |
| Python | 専用のメンバーはありません。フィールドのセッターは、有効な最も古い時点からその 1 周期後までの `datetime` を受け付け、そのウィンドウの外では `ValueError` を発生させます。 |

</details>

<a id="duration-how-long-something-took"></a>
#### `Duration`：何かにかかった時間

経過時間（リクエストのレイテンシ、タスクの実行時間、タイムアウト、ハートビートの間隔）には、`org.unirail.Meta.Duration` を使います。`DateTimeDef` と異なり、`Duration` には暦上のアンカーがありません。`TimeSpanDef` と異なり、新しい周期を始めることがないため、マージンは必要ありません。値は、0 からのステップ数です。

`value = elapsed / precision`（`[0, max]` の範囲）

| メンバー | 意味 | 既定値 |
|:--|:--|:--|
| `max` | 必要な最大の時間（ステップ数） | 許される最大値：2⁵³ − 2 ステップ |
| `precision` | 1 ステップ：整数ミリ秒。整数ミリ秒でない場合はマイクロ秒 | `TimeSpan.FromSeconds(1)` |

**サイズの決定。** agent は、`max` ステップを保持できる最小の整数バイト数（1～7）を選び、`max` を、これらのバイトが保持できる最大値まで引き上げます。精度は変わりません。`max` に 7 バイト以上が必要な場合、agent は `max` を 2⁵³ − 2 に設定します。すべての言語は、この値を正確な整数として保持します（TypeScript では通常の `number`）。

```csharp
class RequestLatency : Duration
{
    public long     max       => 30_000;                          // 15 ビット：2 バイト。max は 65,535 になる
    public TimeSpan precision => TimeSpan.FromMilliseconds(19);   // 65,535 × 19 ms ≈ 20.75 分
}

class Duration3days : Duration
{
    public long     max       => 99;                              // 1 バイト。max は 255 ステップになる
    public TimeSpan precision => TimeSpan.FromDays(3);            // 255 × 3 日 = 765 日
}

class OneSecond : Duration { }                                    // 既定値：7 バイト、1 秒のステップ

class ApiCall
{
    RequestLatency latency;
    OneSecond      uptime;
}
```

最大 1 時間かかるタスクを 1 秒の精度で表すと 3,600 ステップで、12 ビット、つまり 2 バイトです。agent は、追加のコストなしで `max` を 65,535 ステップ（約 18.2 時間）に引き上げます。

| 宣言 | 結果 |
|:--|:--|
| `max` が 0 または負 | エラー：「*max must be a positive step count*」 |
| `precision` が 0 または負 | エラー：「*precision must be a positive time span*」 |
| `max` が 2⁵³ − 2 を超える | 2⁵³ − 2 に制限される |
| ミリ秒の端数を含む `precision` | マイクロ秒型：ステップはマイクロ秒で扱われる |
| 1 µs より細かい `precision` | エラー：「*finer than a microsecond … keep such a value in a plain long*」 |

<a id="what-the-generator-produces-for-time-types"></a>
#### ジェネレーターが時間型に対して生成するもの

Python を除くすべての言語で、各 `DateTimeDef`、`TimeSpanDef`、`Duration` は、それぞれ専用の型になります。フィールドはこの型を使います。

<details>
<summary>各言語で生成される時間型</summary>

| 言語 | 生成される型 |
|:--|:--|
| C# | 生の値をラップする `readonly struct`。生の値、および `DateTime`（`DateTimeDef`、`TimeSpanDef`）または `TimeSpan`（`Duration`）との間で、暗黙的に相互変換されます。<br>定数：`MIN_DATE`、`MAX_DATE`、`PRECISION`。<br>`Duration` の場合：`PRECISION` と `MAX` |
| Java | プリミティブ型のフィールドに付けるアノテーション（`@SecondsADay int taken`）。<br>`DateTimeDef` または `TimeSpanDef` の場合、アノテーションはコーデック `DT` と、定数 `MIN_DATE`、`MAX_DATE`、`PRECISION` を持ちます。<br>`Duration` の場合は、定数 `PRECISION` と `MAX`、およびヘルパー `Value.Millis(...)`、`Value.Seconds(...)` を持ちます。 |
| TypeScript | 同じ名前の名前空間を持つ、ブランド付きの `number` 型。<br>名前空間は、コーデック `DT` と、定数 `MIN_DATE`、`MAX_DATE`、`PRECISION` を持ちます。<br>`Duration` の場合は、定数 `PRECISION`（ミリ秒）と `MAX`、およびステップ数をミリ秒に変換するヘルパー `Value(...)` を持ちます。 |
| Rust | 生の値を保持し、`Copy`、`Ord`、`Hash` を持つ `#[repr(transparent)] pub struct SecondsADay { pub _value: u32 }`。<br>メンバー：`new(raw)`、`of(…)`、`value()`、生の値および `std::time::SystemTime`（`DateTimeDef`、`TimeSpanDef`）または `std::time::Duration`（`Duration`）との双方向の `From`、`std::time::Duration` との `+` / `-`。<br>さらに `PRECISION`、`min()`、`max()`。<br>`Duration` の場合：`PRECISION` と `MAX` |
| Go | 名前付きの整数型 `type SecondsADay uint32`。<br>`SecondsADay_of(…)` とメソッド `Value()` が、`time.Time`（`DateTimeDef`、`TimeSpanDef`）または `time.Duration`（`Duration`）との間で相互に変換します。<br>定数：`SecondsADay_MIN_DATE`、`SecondsADay_MAX_DATE`、`SecondsADay_PRECISION`。<br>`Duration` の場合：`_PRECISION` と `_MAX` |
| C++ | `_value` を包む `struct SecondsADay final`。<br>生の値からの明示的なコンストラクターと、`DateTime`（ミリ秒の `std::chrono::sys_time`。マイクロ秒型ではマイクロ秒の `std::chrono::sys_time`）または `std::chrono::milliseconds` / `microseconds`（`Duration`）からの明示的なコンストラクター。<br>さらに `Value()`、`==`、`<=>`、ハッシュ。<br>定数：`MIN_DATE`、`MAX_DATE`、`PRECISION`。<br>`Duration` の場合：`PRECISION` と `MAX` |
| C | `typedef struct { uint32_t _value; } gen·__·SecondsADay`。<br>関数：`·new(raw)`、`·of(millis)`、`·value(&d)`（Unix エポックからのミリ秒、または `Duration` のミリ秒）、`·eq`、`·hash`、`·add`、`·sub`（日付では `·cmp` も）。<br>マクロ：`·MIN_DATE`、`·MAX_DATE`、`·PRECISION`。<br>`Duration` の場合：`·PrecisionMillis` と `·MAX` |
| Swift | `_value` を包む `public struct SecondsADay`（`Hashable`、`Comparable`）。<br>メンバー：`init( raw )`、およびライブラリの `std.SystemTime`（`DateTimeDef`、`TimeSpanDef`）または Swift の `Duration`（`Duration`）との間で相互に変換する `of(…)` と `value()`。<br>さらに `inc()`、`dec()`、`Duration` との `+` / `-`、`PRECISION`（`Duration`）、`min()`、`max()`、`earliest_valid_date()`。<br>`Duration` の場合：`PRECISION` と `MAX` |
| Dart | `extension type const SecondsADay( int v ) implements int`（生の値）。<br>その静的メンバーは、コーデック `DT` と、定数 `MIN_DATE`、`MAX_DATE`（Dart の `DateTime`）、`PRECISION`、`MAX` を持ちます。<br>`Duration` の場合は、`PRECISION`、`MAX`、およびステップ数をミリ秒に変換するヘルパー `Value(...)` を持ちます。 |
| Python | 専用の型はありません。フィールドは `datetime`（`DateTimeDef`、`TimeSpanDef`）または `timedelta`（`Duration`）を読み書きします。<br>`datetime` は UTC で返され、naive な値は UTC として扱われます。<br>セッターは、値を型の範囲と照合します：範囲外では `ValueError`（負の `timedelta` も同様）、`Duration` の `MAX` を超えると `OverflowError` になります。 |

</details>

```csharp
// C#：DateTimeDef 型のフィールドは DateTime として読み書きする
profile.joinedAt = DateTime.UtcNow;
DateTime when    = profile.joinedAt;
```

時間型は省略可能にでき（`RequestLatency?`）、配列の項目にもできます（`[D(10)] RequestLatency[,]`）。`DateTimeDef` 型は、セットの項目やマップのキーにもできます（`Map<Seconds50Years, int?>`）。

<a id="stream-and-file-fields"></a>
### Stream フィールドと File フィールド

さらに 2 つのフィールド型が、ソケットのバッファーと自分のコード内のチャネルとの間でバイトを移動します。これらはペイロードをメモリに保持しません：

- `[S(N)] Stream`：チャンク単位で送信され、終わりの前に停止できます。
- `[S(N)] File`：1 つの長さの後に、バイトが続きます。

コンジットフィールドは、その pack を抽象 pack にします。また、コンジットフィールドはコレクションに入れられません。両方の型の詳細は、[ストリーム](#streams)で説明しています。

---

<a id="constants-and-enums"></a>
## 定数と列挙型

*モデル：プロジェクト → ホスト → 接続 → Actor → 状態 → 分岐 → pack → フィールド · **定数と列挙型**：必要とする各ホストのコードにコンパイルされ、送信されることはない*

定数は名前付きの値で、ジェネレーターはこれをリテラルとして生成されたコードに書き込みます。列挙型は、1 つの型の整数定数からなる名前付きのセットです。定数と列挙型は送信されません。定数を必要とするホストは、自分のコードにコンパイルされた専用のコピーを持ちます。このため、ピアが接続から定数を読むことはありません。列挙型のフィールドは送信されますが、定数としてではなく、小さなコード値として送信されます（[値がバイトになるしくみ](#how-values-become-bytes)を参照）。

定数には 3 つの目的があります：

* 記述で 1 回だけ宣言した同じ数値、文字列、ビットマスク、参照テーブルを、すべてのホストに与えます。
* フィールド属性のパラメーターになります：`const` は、`[D(...)]` の長さや `[MinMax(...)]` の境界にできます。
* 列挙型は、フィールドに閉じた値の集合を与えます。ジェネレーターは、この集合を、それを保持できる最小のビット数でエンコードします。

<a id="declaring-a-constant-const-and-static"></a>
### 定数の宣言：const と static

定数は、サポートされている型の `const` フィールドまたは `static` フィールドです。定数は、次のどのエンティティの本体にも置けます：プロジェクトのインターフェイス、ホスト、pack、定数セット、接続、マルチプレクサー。定数は、それを宣言したエンティティに属し、そのエンティティの生成された型のメンバーになります。

| 定数の型 | 注記 |
|:--|:--|
| `bool`、`sbyte`、`byte`、`short`、`ushort`、`int`、`uint`、`long`、`ulong`、`char`、`float`、`double` | その型の任意の値。`NaN`、`±Infinity`、`-0.0`、および `long.MaxValue` を超える `ulong` の値も含む |
| `string` | 最大 5460 文字 |
| `Binary`、`longJS`、`ulongJS` | [フィールドと型](#fields-and-types)の AdHoc 型 |
| 上記のいずれかの配列 | `static` のみ（C# は `const` の配列を許可しません）。<br>要素は最大 8000 個で、文字列の要素は最大 5460 文字です。<br>agent は `null` の要素を拒否します。 |

定数がそれ以外の型を持つ場合、agent は次のメッセージで停止します：「Constant field '...' cannot have ... type. Supported: bool, byte/sbyte, short/ushort, int/uint, long/ulong, char, float, double, string, binary, longJS, ulongJS.」

2 つのキーワードの違いは、どのツールが値を計算するかです。

| | `const` | `static` |
|:--|:--|:--|
| 計算するもの | C# コンパイラー | 生成時の agent：C# の初期化子を実行する |
| 初期化子 | C# のコンパイル時の式（メソッド呼び出しなし） | 任意の C# の式：`Math.Sin(23)`、`string.Join(...)`、`nameof(...)`、他の static |
| 属性の引数として使用可能 | はい | いいえ（C# の規則） |
| 配列 | いいえ | はい |

agent は、各 `static` フィールドを、テキストの順に 1 回だけ計算します。このため、別の static を読む static は、その static の後に置く必要があります。計算にはインバリアントカルチャを使うので、`$"{1.5}"` はすべてのコンピューターで `"1.5"` になります。各定数には初期化子が必要です。

```csharp
class Settings
{
    const  int    MAX_RETRY = 7;               // コンパイル時：属性の引数として使える
    static double HALF_TURN = Math.PI;         // 生成時に agent が計算する

    [D(MAX_RETRY)] int[,] attempts;            // const がフィールドのパラメーターになる

    static int ROWS  = 8;
    static int CELLS = ROWS * 8;               // ✓ ROWS は上で宣言されているので、すでに計算済み
    static int TOTAL = PAGES * CELLS;          // ✗ PAGES は下で宣言されている：TOTAL は 0 になり、警告は出ない
    static int PAGES = 3;
}
```

初期化子が、自分より下で宣言された static を読むと、C# と同様に、その static は `0`（または `null`、`false`）として扱われます。上の例では、生成されたコードは `TOTAL = 0` になります。これを修正するには、`PAGES` を `TOTAL` の上に移動します。

生成されたコードには、式ではなく、計算された値が入ります：

- `static` のスカラーは、ターゲット言語の通常の定数になります。
- `static` の配列は、読み取り専用の配列リテラルになります。

<details>
<summary>例：AdHoc 自身のプロトコルの文字列テーブル</summary>

AdHoc 自身のプロトコルは、static テーブルを使って、文字列の代わりに小さな数値を送信します。文字列は各ホストのコードに残ります。`Progress` は 23 ビットの [Value Pack](#how-values-become-bytes) で、そのフィールド `what`、`lang`、`level` は文字列テーブルのインデックスです。

```csharp
public class Progress {
    [MinMax(0, 15)]  byte what;    // TEXT 内のテキストのインデックス
    [MinMax(0, 31)]  byte lang;    // LANG 内の名前のインデックス
    [MinMax(1, 4)]   byte pass;
    [MinMax(1, 4)]   byte passes;
    [MinMax(0, 100)] byte percent;
    [MinMax(0, 4)]   byte level;   // LEVEL 内のテキストのインデックス

    static string[] TEXT  = { "accepted", "generating code", "compiling", "running tests", "done", "delivering the result" };
    static string[] LANG  = { "C++", "Rust", "C#", "Java", "Go", "TS", "Swift", "C", "Dart", "Python" };
    static string[] LEVEL = { "none", "delivered code compiled", "compiled", "all stages compiled", "full" };
}
```

生成された C# では、テーブルは pack の隣に置かれ、送信されるのは pack の 23 ビットだけです。

```csharp
public static readonly string[] LANG  = new string[] { "C++", "Rust", "C#", "Java", "Go", "TS", "Swift", "C", "Dart", "Python" };
public static readonly string[] LEVEL = new string[] { "none", "delivered code compiled", "compiled", "all stages compiled", "full" };
public static readonly string[] TEXT  = new string[] { "accepted", "generating code", "compiling", "running tests", "done", "delivering the result" };
```

</details>

一部の定数は、フィールドとして宣言されません：

- 適用した各カスタム属性は、その属性を持つエンティティの定数になります。
- ジェネレーターは、一部の組み込み属性（`TransmitTimeout`、`Resumable`、...）を、それぞれの状態、Actor、接続の定数として書き込みます。

[属性](#attributes)を参照してください。

<a id="computed-constants-valuefor"></a>
### 計算された定数：[ValueFor]

`const` が保持できるのは、C# コンパイラーが計算する値だけです。また、属性の引数にできるのは `const` だけです。それ以外の計算された値を属性や定数に入れるには、次のようにします：

1. `static` のプロキシフィールドで値を計算します。
2. プロキシに `[ValueFor(TARGET)]` を付けます。

生成時に、agent はプロキシの値**と型**を `const` `TARGET` にコピーします。記述では、`const` はプレースホルダーの値を保持し、C# にはこのプレースホルダーしか見えません。

```csharp
class Login
{
    [ValueFor(NAME_CAP)] static int name_cap = "anonymous".Length * 4;          // 36
    [ValueFor(MAX_IDS)]  static int max_ids  = (int)Math.Pow(2, 5);             // 32
    [ValueFor(TEMP_LO)]  static int temp_lo  = -(int)Math.Round(Math.PI * 100); // -314
    [ValueFor(TEMP_HI)]  static int temp_hi  = 1000 + 1;                        // 1001
    const int NAME_CAP = 1;                    // プレースホルダー：C# にはこれらしか見えない
    const int MAX_IDS  = 1;
    const int TEMP_LO  = 0;
    const int TEMP_HI  = 1;
    const int PLAIN    = 16;                   // 通常の const：C# 自身が畳み込む

    [D(+NAME_CAP)]             string?   nick;        // 最大 36 文字
    [D(MAX_IDS)]               int[]?    ids;         // 32 項目
    [D(Login.MAX_IDS)]         ushort[]? codes;       // pack を通した名前：これも可
    [D(+(PLAIN * 2))]          string?   note;        // 通常の const の式：C# が計算する
    [MinMax(TEMP_LO, TEMP_HI)] int       temperature; // -314 … 1001
}
```

`[ValueFor]` の引数はターゲットの名前を示すだけで、agent はその値を決して使いません。この属性には、`long`、`ulong`、`double`、`bool`、`string` のオーバーロードがあります。その結果、ターゲットには、キャストなしでこれらの型のいずれかに変換できる任意の型の `const` を使えます。すべてのプリミティブ型と `string` は、このように変換できます。ターゲットはプロキシの型を受け取ります。たとえば、`[ValueFor(VF_WIDER)] static long vf_wider = int.MaxValue + 1L;` とすると、`const int VF_WIDER` は生成されたコードで `long` になります。

**[ValueFor] の const を使える場所。** C# は、`const` の各使用箇所をプレースホルダーでコンパイルします。agent がプレースホルダーを置き換えるのは、フィールド属性の中で、定数を名前で全体として読む場所だけです。

| 受け入れられる使い方 | 例 |
|:--|:--|
| `[D]` の長さ（`+`、`-`、`~` 付きも可） | `[D(MAX)]`、`[D(+MAX)]`、`[D(-MAX)]`、`[D(~MAX)]` |
| コンジットの上限 | `[S(MAX)]` |
| 範囲または varint の境界 | `[MinMax(LO, HI)]`、`[A(LO, ...)]`、`[V(...)]`、`[X(...)]` |
| pack の名前を通した、上記のいずれか | `[D(Login.MAX_IDS)]` |

agent は、それ以外のすべての使い方を拒否します。それらの場所では、C# が何も知らせずにプレースホルダーを使うからです：

- 定数を含む式（`[D(MAX_IDS * 2)]`、`-MAX_IDS`）
- 定数から初期値を得る、別の `const` または `static`
- 列挙型のメンバー
- その他のすべての属性

agent は、その行と、考えられる 3 つの修正方法を示します：

1. 上記の属性のいずれかで、定数を名前で使います。
2. 必要な値を、専用の `[ValueFor]` を持つ別の static で計算します。
3. C# が計算する場所では、定数の代わりに static のプロキシを読みます。

上記の `Login` での例を示します。

```csharp
[D(MAX_IDS * 2)] int[] pairs;      // ✗ C# はプレースホルダー 1 から [D(2)] に畳み込む（64 ではない）：拒否される
static int twice = MAX_IDS * 2;    // ✗ 64 ではなく 2：拒否される

[ValueFor(MAX_PAIRS)] static int max_pairs = max_ids * 2;   // ✓ プロキシ max_ids（32）を読む：64
const int MAX_PAIRS = 1;
[D(MAX_PAIRS)] int[] pairs;        // ✓ 64 項目
```

| 規則 | agent の動作 |
|:--|:--|
| ターゲットごとに 1 つのプロキシ | 同じ `const` を指定する 2 つ目の `[ValueFor]` はエラー |
| スコープ | プロジェクト、ホスト、pack、定数セットで動作する |
| 特殊な値 | `NaN`、`±Infinity`、`-0.0`、`double.Epsilon`、`ulong.MaxValue - 5`、および引用符、バックスラッシュ、`\u` シーケンス、制御文字、CR/LF、サロゲートペア、U+2028/U+2029、`${...}` を含む文字列は、C#、Java、TypeScript のそれぞれが正確な値を再現するように書き込まれる |

<details>
<summary>例：ホストのスコープでの ValueFor</summary>

ここでは、プロキシはホストのスコープにあり、値は列挙型のメンバーと列挙型の名前から得られます。

```csharp
/// <see cref="InCS"/>
struct Server : Host
{
    public enum MAV_BATTERY_FUNCTION : byte
    {
        MAV_BATTERY_FUNCTION_UNKNOWN,
        MAV_BATTERY_FUNCTION_ALL,
        MAV_BATTERY_FUNCTION_PROPULSION,
        MAV_BATTERY_FUNCTION_AVIONICS,
        MAV_BATTERY_TYPE_PAYLOAD,
    }

    [ValueFor(HOST_BATTERY)] static byte host_battery = (byte)(MAV_BATTERY_FUNCTION.MAV_BATTERY_FUNCTION_ALL + 2); // 3
    const byte HOST_BATTERY = 0;

    [ValueFor(HOST_NAME)] static string host_name = nameof(MAV_BATTERY_FUNCTION) + "::" + MAV_BATTERY_FUNCTION.MAV_BATTERY_TYPE_PAYLOAD;
    const string HOST_NAME = "";
}
```

</details>

> [!WARNING]
> 列挙型のメンバーには、すべてに値を与えるか、どれにも与えないかのどちらかにします。`static` の初期化子は C# として実行されるので、列挙型の C# の番号を使います。列挙型が明示的な値と暗黙的な値を混在させると、AdHoc は暗黙的な値に C# とは異なる番号を付けます（[列挙型メンバーの番号付け](#numbering-of-enum-members)を参照）。その結果、計算された定数は、生成された列挙型と一致しません。

<a id="constants-sets"></a>
### 定数セット

**定数セット**は、定数と入れ子の宣言を保持する型です。AdHoc は定数セットを送信しません。定数セットは、定数（単位、制限、マスク）に場所と名前を与え、入れ子の宣言を階層にまとめます。生成されたコードも同じ階層を持ちます。

定数セットを宣言する方法は 3 つあります。

| 宣言 | 定数セットになる理由 |
|:--|:--|
| インターフェイスを実装しない `struct Name { ... }` | インターフェイスを持たない構造体は、宣言された場所にかかわらず定数セットです |
| 最初の基底が AdHoc のインターフェイスではない、入れ子の `interface Name { ... }` | この種類のインターフェイスは、Actor の階層の名前空間としても使われます。[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください |
| インスタンスフィールドを持たず、どの分岐も参照しない `class Name { ... }` | agent は、このような空の pack を自動的に定数セットに変えます |

`struct` の形は明示的な選択です。この形は送信可能な pack に決してなりません。これに対して、空の `class` は、分岐がそれを送信する場合は pack（シングルトンのシグナル）のままです（[pack](#packs) を参照してください）。

```csharp
struct SI_Unit                       // 定数セット
{
    struct time                      // 入れ子の定数セット：SI_Unit.time
    {
        const string s  = "s";       // 秒
        const string ms = "ms";      // ミリ秒
        const string us = "us";      // マイクロ秒
        const string Hz = "Hz";      // ヘルツ
    }

    struct distance
    {
        const string km  = "km";     // キロメートル
        const string m   = "m";      // メートル
        const string m_s = "m/s";    // メートル毎秒
    }

    struct derived                   // [ValueFor] は定数セットの中でも同じように動作する
    {
        [ValueFor(km_in_m)]        static long   src_km_in_m = 1000L * 1;
        [ValueFor(speed_of_light)] static double src_c       = 299_792_458.0;
        [ValueFor(label)]          static string src_label   = string.Concat("k", "m", "/", "s"); // "km/s"
        const long   km_in_m        = 0;
        const double speed_of_light = 0;
        const string label          = "";
    }
}
```

規則：

* `struct` または `interface` の定数セットは送信する値を持たないため、フィールドの型として使わないでください。値の閉じた集合には、列挙型（下記）を使います。フィールドの型として使った空の `class` は、定数セットであっても `bool` になります（[pack](#packs) を参照してください）。

  ```csharp
  SI_Unit.time unit;                 // ✗ 定数セット：送信する値がない
  enum TimeUnit { s, ms, us, Hz }
  TimeUnit     unit;                 // ✓ 列挙型：閉じた集合の中の 1 つの値
  ```
* `struct` と `class` の形を接続本体の中で宣言しないでください。agent は、状態ではないクラス、列挙型、構造体をそこでは拒否します。接続の中のインターフェイスは、Actor の名前空間です。
* インターフェイスを実装しているが、ホスト（またはホストモディファイアー）ではない構造体は、定数セットではありません。agent はエラー「The struct ... implements interfaces, so it is not a constants set, and it is not a host either」を表示します。[記述ファイル](#the-description-file)を参照してください。
* 定数セットの中でインスタンスフィールドを宣言しないでください。agent はこれらを拒否しませんが、AdHoc は定数セットを決して送信しないため、これらのフィールドには意味がありません。

<a id="enums-and-flags-enums"></a>
### 列挙型とフラグ列挙型

記述の中の列挙型は C# の `enum` で、1 つの型を持つ名前付きの整数定数です。列挙型は、プロジェクト、ホスト、pack、定数セットの中で宣言できますが、接続本体の中では宣言できません。フィールドの型として使うと、列挙型はフィールドに値の閉じた集合を与えます。列挙型のフィールドについては、[フィールドと型](#fields-and-types)を参照してください。

```csharp
[Flags]                              // ビットの集合：メンバーは | で組み合わせる
enum GIMBAL_DEVICE_FLAGS
{
    GIMBAL_DEVICE_FLAGS_RETRACT    = 1,
    GIMBAL_DEVICE_FLAGS_NEUTRAL    = 2,
    GIMBAL_DEVICE_FLAGS_ROLL_LOCK  = 4,
    GIMBAL_DEVICE_FLAGS_PITCH_LOCK = 8,
    GIMBAL_DEVICE_FLAGS_YAW_LOCK   = 16,
}

enum MID                             // 明示的なメッセージコード値
{
    ServerRegisterReq   = 1001,
    ServerRegisterRes   = 1002,
    ServerListReq       = 1003,
    ServerListRes       = 1004,
    ChangeRoleServerReq = 1005,
    ChangeRoleServerRes = 1006,
    ServerEventReq      = 1007,
    ServerEventRes      = 1008,
}
```

種類は 2 つあります：

* **標準の列挙型**：フィールドはメンバーのうちちょうど 1 つを保持します。
* `[Flags]`（`System.FlagsAttribute`）を付けた**フラグ列挙型**：フィールドはメンバーの任意の組み合わせを保持します。各メンバーは 1 ビット以上です。agent は `[Flags]` を列挙型の種類として読み取るため、`[Flags]` はカスタムメタデータになりません。

AdHoc は、各種類をワイヤー上で異なる方法でエンコードします：

- 連続した列挙型：オフセットとして
- 疎な列挙型：インデックスとして
- フラグ列挙型：マスクとして

上記の列挙型 `MID` は 1001 から始まる 8 つの連続したコード値を持つため、3 ビットで送られます。詳細については、[値がバイトになるしくみ](#how-values-become-bytes)を参照してください。

<a id="numbering-of-enum-members"></a>
#### 列挙型メンバーの番号付け

明示的な値は省略可能です。agent は、値を持たないメンバーに次のように番号を付けます。

| 列挙型 | 値を持たないメンバーが受け取る値 |
|:--|:--|
| `[Flags]` | どの明示的な値も使っていない最小の 2 のべき乗（宣言順） |
| 標準、明示的な値なし | 宣言順に 0、1、2、… |
| 標準、一部に明示的な値あり | 最初に、明示的な値の間の空き（最小のものから順に上へ）<br>次に、最小の明示的な値より小さい値（0 に向かって下へ）<br>次に、最大の明示的な値より大きい値 |

混在する場合、番号は C# の番号と異なります。

```csharp
enum E { A = 5, B, C }            // C#: B = 6, C = 7          AdHoc: B = 4, C = 3（5 より下、下へ数える）
enum F { A = 2, B, C = 5, D, G }  // C#: B = 3, D = 6, G = 7   AdHoc: B = 3, D = 4（空き 3-4）、G = 1（2 より下）
```

生成された列挙型は AdHoc の値を持ちますが、記述の中の C# コード（`(int)E.B` のような `static` 初期化子）は C# の値で計算します。このため、すべてのメンバーに値を与えるか、どのメンバーにも与えないでください。

```csharp
enum E { A = 5, B, C }            // ✗ 生成されたコードと記述の C# で B と C の値が一致しない
enum E { A = 5, B = 6, C = 7 }    // ✓
enum E { A, B, C }                // ✓ 両方で 0、1、2
```

<a id="what-the-agent-checks-and-does-with-an-enum"></a>
#### agent が列挙型に対してチェックし、行うこと

| 状況 | 結果 |
|:--|:--|
| メンバーが 2 つ未満の列挙型 | エラー「The enum … (…) has 1 member(s): one value carries no information. Add members, or delete the enum.」 |
| メンバーが 1 つの `[Role]` 列挙型、またはそれを変更する列挙型 | 受け入れ：ロールは権限の 1 ビットであり、1 つのロールでも、誰がそれを持ち誰が持たないかを示します。<br>メンバーがない場合：エラー「The enum … (…) has no members. Add members, or delete the enum.」 |
| 2 つ以上のメンバーがすべて 1 つの値を共有し、フィールドの型として使われている | 警告「All members of the enum … (…) have one value, so a field of its type carries no information: such fields are sent as bool.」<br>このようなフィールドは `bool` になります |
| 値を共有する標準の列挙型のメンバー（エイリアス） | 1 つのコード値が、その値を持つ最初のメンバーの名前で送られます。agent はこれをログに書き込みます |
| 明示的な基になる型がない | 列挙型は、C# の既定の `int` ではなく、すべての値を保持できる最も狭い整数型を受け取ります |
| 明示的な基になる型（`enum E : byte`） | 宣言どおりに保持 |
| 0 以外の値が 3 つ以上あり、すべて 2 のべき乗で、負の値がなく、`[Flags]` がない | 情報メッセージ「The values of the enum E (…) are all powers of two: if they are combined, mark it [Flags].」 |

C# が明示的な基になる型を必要とする場合は、それでも型を指定する必要があります。たとえば、ビット 31 を使うフラグ列挙型は `: uint` として宣言します。`2147483648` は C# の既定の `int` に収まらないためです。

生成されたコードは、各言語の列挙型を含み、すべての値が書き出されます。C# では、明示的な値を持つ `enum` です。

```csharp
public enum Type : byte
{
    Actor = 6,
    Connection = 5,
    Constant = 4,
    Field = 3,
    Host = 1,
    Pack = 2,
    Project = 0,
    State = 7,
}
```

Java では、列挙型は type-use の `@interface` です。これは値をプリミティブ型の定数として保持し、これらの値を保持するプリミティブ型の変数にタグを付けます。SlimEnum プラグインは、このようなタグを型付きのコード補完に変えます（[値がバイトになるしくみ](#how-values-become-bytes)を参照してください）。

<a id="where-constants-and-enums-end-up"></a>
### 定数と列挙型の行き先

pack の中で宣言された定数はその pack に属します。このため、ホストの生成されたコードがその pack を含む場合は、常にその定数も含みます。定数セットと列挙型は、別にホストへ届きます。これらは 6 つのルートのいずれかを通ってホストの生成されたコードに入り、ルートの効果は合算されます。

| # | ルート | 届く先 |
|:--|:--|:--|
| 1 | ホストの本体の中で、任意の深さで宣言されている（そこにある pack の中に入れ子になっていても） | そのホスト |
| 2 | プロジェクトの中で、すべてのホストの本体の外側で宣言されている（プロジェクトの直下、またはそこにある pack の中に入れ子） | プロジェクトのすべてのホスト |
| 3 | プロジェクトのインターフェイスの `_<T>` に列挙されている | プロジェクトのすべてのホスト |
| 4 | ホストが送信または受信する pack のフィールド（または Map の値）の型である（`TYPEDEF` の背後にあっても） | そのホスト |
| 5 | ホストのスコープにある pack の定数初期化子から参照されている | そのホスト |
| 6 | ホストの `_<T>` に列挙されている：`struct Server : Host, _<Codes>` | そのホスト |

ルート 1、2、3 は、列挙型と、1 つ以上の定数を保持する定数セットにだけ適用されます。ほかの宣言だけを保持する定数セット（名前空間の殻）は、それ自体はホストに届きません。すべてのルートで、ジェネレーターは定数をホストの生成されたコードに静的メンバーとして書き込み、AdHoc はそれらを決してシリアル化しません。

![左側は 5 つの宣言を持つプロジェクトです。右側は 3 つの生成されたホストです。ホスト A の本体で宣言された定数セットは、ホスト A にだけ届きます。プロジェクトレベルで宣言された定数セットは、3 つのホストすべてに届きます。プロジェクトの _<T> に列挙された列挙型は、3 つのホストすべてに届きます。A が B に送信する pack のフィールドの型として使われる列挙型は、B に届きます。pack の定数初期化子が名前を挙げるマスクは、B に届きます。B がこの pack を受信するためです。ホスト C はこれらの pack をどれも送信せず、受信もしないため、すべてのホストに届く宣言だけを受け取ります。ホスト A とホスト B の間の接続は、フィールドだけを運びます。接続の横にある、線で消された const のチップは、定数が送られないことを示します。](docs/img/dev-06-const-distribution.ja-JP.svg)

ルート 3 は、ほかのどのルートも届かない場所から定数セットまたは列挙型を取り出します。そのような場所は、ホストの本体や別のプロジェクトです。AdHoc 自身のプロトコルは、ルート 3 を使って、pack の奥深くで宣言された列挙型 `DataType` をすべてのホストに与えます。

```csharp
public interface AdHocProtocol :
    _<
        AdHocProtocol.Agent.Project.Host.Pack.Field.DataType // 列挙型 DataType をすべてのホストに広げる
    >
{
    // ...
}
```

定数セットまたは列挙型をすべてのホストに与えるのは、プロジェクトの `_<...>` だけです。ホストにある同じリスト（ルート 6）は、そのホストにだけ与えます。

```csharp
public interface MyProject : _<Codes> { … }            // ルート 3：Codes はすべてのホストに届く
struct Server : Host, _<Codes> { … }                   // ルート 6：Codes は Server にだけ届く
```

[記述の再利用](#reusing-descriptions)では、次の作業の方法を説明します：

- ほかのプロジェクトからのインポート
- `X<>` によるインポートの削除
- `Modify<>` によるインポートした列挙型と定数の変更

<a id="cross-pack-constant-references"></a>
#### pack をまたぐ定数参照

pack の定数は、別の定数セットの定数から値を得ることができます。その場合、その pack を持つ各ホストは、その定数セットも持つ必要があります。そうでなければ、ホストの生成されたコードはコンパイルできません。ルート 5 がこれを自動的に処理します。pack の定数初期化子が定数セットまたは列挙型の名前を挙げると、agent はその型を、その pack を持つ各ホストに追加します。

```csharp
/// <see cref="InCS"/>
struct Monitor : Host
{
    public class Event
    {
        uint id;                                   // Mask と Action から組み立てる複合イベント ID

        public struct Mask   { public const uint REMOTE  = 1u << 31; public const uint THIS  = 0; }
        public struct Action { public const uint CONNECT = 1;        public const uint CLOSE = 2; }

        static uint REMOTE_CONNECT = Mask.REMOTE | Action.CONNECT;
        static uint THIS_CONNECT   = Mask.THIS   | Action.CONNECT;
    }
}
```

`Mask` と `Action` は `Monitor` の本体で宣言されているため、ルート 1 がこれらを `Monitor` に与えます。`Event` を受信するホストは、ルート 5 でこれらを受け取ります。`REMOTE_CONNECT` と `THIS_CONNECT` の初期化子がこれらの名前を挙げるためです。`Event` を送信も受信もしないホストは、これらを受け取りません。生成された `Event` は、計算済みの値 `REMOTE_CONNECT = 2147483649U` と `THIS_CONNECT = 1U` を含みます。生成された `Mask` と `Action` は、`REMOTE`、`CONNECT` とその他の定数を含みます。

ルート 5 の詳細：

* **スコープ。** ホストが pack を送信または受信する場合、その pack はホストのスコープにあります。ホストで言語構成を持つ pack（[ホスト、言語、生成されたコード](#hosts-languages-generated-code)を参照してください）も、スコープにあります。
* **参照による判定。** この規則は、記述の構造ではなく識別子を使います。式が名前を挙げる定数セットは、兄弟の型、入れ子の型、またはほかの任意の場所で宣言された型のどれでもかまいません。式の種類は問いません：ビット演算、算術演算、入れ子の式、メンバーアクセスの連鎖。
* **重複なし。** 式は、ホストがすでに送信または受信する pack の名前を挙げることがあります。agent はそのような pack を定数のリストに再び追加しません。ホストのコードは、それをすでに pack として持っているためです。

---

<a id="how-values-become-bytes"></a>
## 値がバイトになるしくみ

*モデル：プロジェクト → ホスト → 接続 → Actor → 状態 → 分岐 → pack → **フィールド → ワイヤー上のバイト***

この章では、宣言した型からワイヤー上のバイトまで、値をたどります。この章で示す内容：

- プリミティブ型のフィールドの値の 3 つの層
- 宣言した範囲によって、フィールドを数ビットまで小さくする方法
- varint 圧縮を宣言する方法と、agent がそれをチェックする方法
- AdHoc が文字列と長さを書き込む方法
- 小さな pack が 1 つの整数（Value Pack）になる方法
- AdHoc が pack のフィールドを書き込む順序

章全体に 2 つの事実が適用されます：

- AdHoc は、複数バイトの値を**リトルエンディアン**で書き込みます。
- 自分のコードは、このエンコードを決して見ません。生成された API は、宣言した値を受け取り、返します。

<a id="value-layers-ext-int-iot"></a>
### 値の層：exT、inT、ioT

プリミティブ型のフィールドの値には 3 つの表現があり、ジェネレーターは値をそれらの間で変換します。

| 層 | 名前 | 内容 |
|:--|:--|:--|
| `exT` | exTernal 型 | 自分のコードが見るもの：ゲッターの戻り値の型とセッターのパラメーター（言語の型） |
| `inT` | inTernal 型 | 生成されたオブジェクトが値を格納する方法（言語の型） |
| `ioT` | IO ワイヤー型 | 値がワイヤーに載る方法：任意の長さのバイト列またはビット列（言語の型のサイズに限らない） |

たとえば、プリミティブ型のフィールドが 40,000,000,000 から 40,000,000,093 までの値を持つとします。exT では、自分のコードはこのフィールドを `long` で保持する必要がありますが、フィールドが保持する値は 94 種類だけです。AdHoc がこれを `value - 40,000,000,000` として格納し送信すると、必要なのは 7 ビットだけです。

![40 000 000 000 から 40 000 000 093 までの値を持つプリミティブ型のフィールドです。exTernal 型は long である必要があります。inTernal 型と IO 型は 0 から 93 を保持します。exT から inT への段階は、自分のコードがフィールドを読み書きするときに起こり、格納サイズを小さくするだけです。inT から ioT への段階は、送信と受信のたびに起こります。](docs/img/value-layers-transform.ja-JP.svg)

3 つの層には、次の効果があります。

* **ワイヤー上で重要なのは型ではなくスパンです。** `[MinMax(1_000_000, 1_080_000)] int` のスパンは 80,000 値です。自分のコードはこれを `int` で保持しますが、ワイヤー上では 3 バイトを使います。フィールドのスパンが 3、5、6、7 バイトを必要とする場合、フィールドはワイヤー上でちょうどそのバイト数を使います。
  
  ![3 つの層にある同じプリミティブ型のフィールドです。exT では 1 000 000 から 1 080 000 を保持します。inT では、0 から 80 000 を保持する int のままです。言語には固定の型サイズが少ししかないためです。ioT では、0 から 80 000 を 3 バイトで保持します。](docs/img/value-layers-quantization.ja-JP.svg)

* **メモリ上で範囲が領域を節約するのは、プリミティブ型のコレクションの中だけです。** 単一のフィールドは言語の型を保ちますが、コレクションの各項目は、そのスパンに必要な領域だけを使います。

  ```csharp
  [MinMax(1_000_000, 1_000_004)]     int[] a; // 5 値：項目あたり 4 バイトではなく 3 ビット
  [MinMax(-5, 5)]                    int[] b; // 11 値：項目あたり 4 ビット
  [MinMax(400_000_000, 400_000_193)] int[] c; // 194 値：項目あたり 1 バイト
  ```

* **AdHoc は、領域を節約できる場所でだけオフセットを引きます。** 各段階には独自の尺度があります。

  * `exT ↔ inT` は、格納時のメモリを節約できる場合にだけ `min` を引きます。
  * `inT ↔ ioT` は、ワイヤー上のビットまたはバイトを節約できる場合にだけそれを引きます。

  生の値がオフセット後の値と同じビット数またはバイト数を使う場合、AdHoc はどちらの側でもオフセットを引きません。その場合、引き算はアクセスのたびに処理を増やすだけで、何も節約しません。AdHoc はオフセットを 2 回適用することは決してありません。領域を節約できる 1 つの段階でだけオフセットを適用します。

  | フィールド | 生の値 | オフセット後の値 | オフセットを引くか |
  |:--|:--|:--|:--|
  | `[MinMax(1, 24)] byte`（ビット単位） | 24 → 5 ビット | 23 → 5 ビット | いいえ |
  | `[MinMax(1000, 1031)] int`（ビット単位） | 1031 → 11 ビット | 31 → 5 ビット | はい |
  | `[MinMax(-5, 5)] sbyte`（ビット単位） | 負の値：符号なしのスロットがない | 10 → 4 ビット | はい |
  | `[MinMax(5, 100)] int`（ビット単位） | 100 → 7 ビット | 95 → 7 ビット | いいえ |
  | `[MinMax(1_000_000, 1_080_000)] int`（ワイヤー上、バイト単位） | 1,080,000 → 3 バイト | 80,000 → 3 バイト | いいえ（バイト） |

* **格納されたビットが変更なしでワイヤーに載る場合、尺度はビットであり、判定はすべての言語で同じです。** これは次のものに適用されます。

  * pack のビット領域にあるフィールド
  * ビットパックされたコレクションの項目
  * [Value Pack](#value-packs) のフィールド（pack 全体が最大 8 バイトの 1 つの整数）
  * [pack のヘッダー](#pack-headers-headerfor)のフィールド

  これらの各フィールドは、ちょうどそのスパンの幅を持つスロットを持ちます。AdHoc がオフセットを引くのは、生の値がスロットに収まらない場合だけです。これは 2 つの場合に起こります：最小値が負の場合、または生の最大値がスロットのビット数より多くのビットを必要とする場合です。スロットがワイヤーそのものであるため、フィールドの言語の型は影響しません。

  たとえば、ヘッダーの中では、`[MinMax(1_000_000, 1_080_000)] int` は 17 ビットのスロットを持ち、生の値は 21 ビットを必要とします。このため、AdHoc はオフセットを引きます。しかし、バイト単位のワイヤー上にある pack のフィールドでは、AdHoc はオフセットを引きません。どちらの場合も値が 3 バイトを使うためです。

**プリミティブ型のフィールドの生成された API は `exT` だけを使います。** そのゲッター、セッター、フィールド定数（[`MIN`、`MAX`、`NULL`、`ZERO`](#range-constants-in-the-generated-code)）はすべて、宣言した値を使います。

<a id="narrowing-a-primitive-field-with-minmax"></a>
### [MinMax] でプリミティブ型のフィールドを狭める

`[MinMax(min, max)]` は、数値のプリミティブ型のフィールドの範囲（両端を含む）を宣言します。コレクションに付けると、プリミティブ型の項目の範囲を宣言します。ジェネレーターは、その範囲を保持できる最小のビット数またはバイト数で値を格納し、送信します。

```csharp
[MinMax(400_000_000, 400_000_193)] int ranged_field;  // 194 値：1 バイト、オフセット 400 000 000
[MinMax(-5, 5)]                    int trim;          // 11 値：4 ビット
[MinMax(1_000, 1_010)]             int level;         // 11 値：これも 4 ビット
[MinMax(1_000, 1_009)]             int? setting;      // 10 値 + null = 11 コード値：4 ビット
```

**幅を決めるのは大きさではなくスパンです。** `[MinMax(-5, 5)]` と `[MinMax(1_000, 1_010)]` はどちらも 11 値を保持するため、どちらも 4 ビットを使います。生の値がその幅に収まらない場合、AdHoc は `min` からのオフセット、つまり `value - min` を格納します。AdHoc は、領域を節約できる場所でだけオフセットを引きます（[値の層](#value-layers-ext-int-iot)を参照してください）。次の表は、スパンごとのコストを示します。null 許容のフィールドでは、値を 1 つ多く数えます。

| スパン（`max - min`、null 許容の場合は +1） | 格納 |
|:--|:--|
| 128 未満 | **ビットフィールド**：最大のコード値を保持できる最小のビット数。pack のほかのビットフィールドと一緒に詰められる |
| 255 まで | 1 バイト |
| それより大きい | ちょうどスパンが必要とするバイト数 |

AdHoc は `min` を引くため、範囲は負の値と正の値を含むことができます。そのような範囲は、その幅の符号付き型や符号なし型では保持できなくても、1 つの幅に収まることがあります。たとえば、`[MinMax(-100, 150)] int` は 251 値を持ち、1 バイトを使います。

ビット数を求めるには、値を数え、null の分として 1 を足し、その数のコード値を保持できるビット数を求めます：

- `[MinMax(0, 7)] byte` は 8 値を持ちます：3 ビット。
- `[MinMax(-11, 75)] short` は 87 値を持ちます：7 ビット。
- `[MinMax(1, 8)] int?` は 8 値 + null = 9 を持ちます：4 ビット。

**範囲が exTernal 型を決めます。** 生成されたゲッターとセッターは、`min … max` を保持できる最も狭い整数型を使います。この型は、宣言した型より広いことも狭いこともあります。

```csharp
[MinMax(-1128, 873)] byte altitude_offset;  // 範囲が byte を超える：生成されるフィールドは short
[MinMax(20, 120)]    int  temperature;      // 範囲が byte に収まる：生成されるフィールドは byte
[MinMax(40_000_000_000, 40_000_000_093)] long ranged_long; // 自分のコードには long のまま、内部は 7 ビット
```

`[MinMax]` の規則：

* **agent は 1 つの値だけの範囲を拒否します。** `[MinMax(5, 5)]` では可能な値が 1 つしか残らないため、フィールドは情報を運びません。agent は次のメッセージで停止します：「... declares a range of a single value ... Widen the range, or declare the value as a constant instead of a field.」
* **1 つのフィールドに範囲属性は 1 つ。** フィールドは、属性リストが別々であっても、`[MinMax]`、`[A]`、`[V]`、`[X]` のうち 1 つだけを持つことができます。フィールドがそれより多く持つ場合、agent は次のメッセージで停止します：「The field … (…) has more than one of [MinMax], [A], [V], [X]: a field takes one of them. A varint attribute takes the range as its arguments: [A(min, max)].」属性クラスは `AllowMultiple = true` を宣言しているため、C# は 2 つ目の属性をコンパイルしますが、agent はそれを拒否します。
* **数値だけ。** agent は、`bool`、`string`、`DateTime`、pack 型のフィールドに付けた `[MinMax]` を拒否します。コレクションでは、`[MinMax]` は項目に適用されます。`[Key: MinMax(...)]` は Map のキーに、`[Val: MinMax(...)]` はその値に適用されます。
* **境界には計算値を使えます。** [`[ValueFor]` 定数](#constants-and-enums)を使い、定数の名前だけを境界全体として書きます。
* **コンストラクター。** `MinMax(long, long)`、`MinMax(ulong, ulong)`、`MinMax(double, double)` は、整数と浮動小数点数の範囲を宣言します。属性クラスは日付のコンストラクターも宣言し、メソッドをターゲットとして許可します。しかし、agent は範囲を数値のフィールドにだけ適用し、`DateTime` フィールドに付けた `[MinMax]` を拒否します。数値のフィールドでは、agent は日付のコンストラクターも拒否します：「[MinMax(…)] on the field … takes two bounds, the min and the max」。日付の境界を設定するには、`DateTimeDef` を使います（[フィールドと型](#fields-and-types)を参照してください）。

`float` または `double` のフィールドでは、ジェネレーターは範囲を記録し、`MIN`/`MAX` として公開します。両方の境界が `float` の範囲内にある場合、生成されるフィールドは `float` です。そうでない場合は `double` です。

```csharp
[D(10), MinMax(-0.7, 0.7)] float[]   gains;    // float、範囲 -0.7 … 0.7
[MinMax(-1.5, 1.5)]        double    weight;   // 境界が float に収まる：フィールドは float になる
```

> [!WARNING]
> 完全な精度が必要な場合は、`double` に `[MinMax]` を付けないでください。範囲が `float` に収まると、フィールドは `float` になり、仮数部は 53 ビットではなく 24 ビットだけになります。

`longJS` と `ulongJS` は `long` に対する `[MinMax]` の TYPEDEF であり、ほかの範囲と同じ方法でフィールドを狭めます。[フィールドと型](#fields-and-types)を参照してください。

<a id="bit-fields-small-values-share-the-packs-bits"></a>
### ビットフィールド：小さな値は pack のビットを共有する

各 pack で、コード値が 7 ビットに収まるプリミティブ型のフィールドは**ビットフィールド**です。コード値とは、フィールドの値に、フィールドが null 許容の場合は「なし」を表すコード値 1 つを加えたものです。ビットフィールドが持てるコード値は最大 128 です。

ビットフィールドは、自分専用のバイトを受け取りません。代わりに、pack のすべてのビットフィールドがバイトを共有し、AdHoc はその合計を pack 全体で 1 回だけ、バイト単位に切り上げます。ワイヤー上では、ビットフィールドは [pack のレイアウト](#the-layout-of-a-pack-on-the-wire)のグループ 2 です。

| フィールド | コード値 | ビット |
|:--|:--|:--|
| `bool` | 2 | 1 |
| `bool?` | 3：false、true、なし | 2 |
| 3 つの値を持つ列挙型 | 3 | 2 |
| 同じ列挙型（null 許容） | 4 | 2 |
| `[MinMax(0, 7)] byte` | 8 | 3 |
| `[MinMax(1, 8)] int?` | 9 | 4 |
| `[MinMax(-20, 20)] sbyte` | 41 | 6 |
| `[MinMax(0, 100)] byte` | 101 | 7 |
| `[MinMax(0, 127)] byte` | 128 | 7 |
| `[MinMax(0, 127)] byte?` | 129 | ビットフィールドではない：1 バイト |

```csharp
public class Status
{
    long                    at;         // 8 バイト、固定：ビットフィールドではない
    bool                    ignition;   // 1 ビット
    bool?                   door_open;  // 2 ビット
    Gear                    gear;       // 2 ビット - enum Gear { Park, Drive, Reverse }
    Gear?                   wanted;     // 2 ビット
    [MinMax(0, 100)] byte   fuel_pct;   // 7 ビット
    [MinMax(-20, 20)] sbyte tilt;       // 6 ビット
    [D(+32)] string         driver;     // 参照型のフィールド：グループ 4 の null ビット
}
```

6 つのビットフィールドは 20 ビットを使うため、`Status` は `at` の 8 バイトの後に 3 バイトのビット領域を書き込みます。自分のコードには、引き続き `bool?`、`Gear`、`byte` が見えます。pack に varint フィールドもある場合、その長さビットも同じ領域に入ります（[varint の書き込み方](#how-a-varint-is-written)を参照してください）。pack のすべてのフィールドが 64 ビットに収まる場合、pack は単一の整数、つまり [Value Pack](#value-packs) になります。

<a id="enums-on-the-wire"></a>
### ワイヤー上の列挙型

列挙型のフィールドは、定数の数値ではなく、小さな**コード値**としてワイヤーに載ります。その結果、ビット単位のコストは、値の大きさではなく、列挙型が持つ値の数で決まります。自分のコードには、常に列挙型の値が見えます。

| 列挙型 | ワイヤー上のコスト | 例 |
|:--|:--|:--|
| 標準、値が近い | 値のスパンに必要なビット | `enum Shifted { P = 10, Q = 11, R = 12 }`：2 ビット |
| 標準、値が離れている | 値の数に必要なビット | `enum Sparse { LOW = -7, MID = 0, HIGH = 300 }`：9 ビットではなく 2 ビット |
| `[Flags]` | 最下位のフラグから最上位のフラグまで、位置ごとに 1 ビット | `[Flags] enum AccessHigh { B4 = 16, B5 = 32, B6 = 64 }`：3 ビット |

null 許容の列挙型は、値を 1 つ多く必要とします。`enum Collide { A = -1, B = 3, C = 7 }` は 2 ビットを使い、`Collide?` も 2 ビットを使います（3 値 + null = 4）。`enum MID { ServerRegisterReq = 1001, … ServerEventRes = 1008 }` は 8 つの近い値を持ち、3 ビットを使います。

フラグ列挙型の幅は、そのマスクの幅と同じです。8 つのフラグ `1 … 128` は 1 バイトを満たし、16 のフラグは 2 バイトを満たします。16 のフラグを持つ null 許容のフィールドは 17 ビットを使います。番号付け、基になる型、エイリアス、`bool` への置き換えについては、[定数と列挙型](#constants-and-enums)を参照してください。

<a id="absent-values-on-the-wire"></a>
### ワイヤー上で値がない場合

`?` を付けて宣言したフィールドは null 許容です。参照型のフィールド（文字列、pack 型のフィールド、コレクション）も null 許容です（[フィールドと型](#fields-and-types)を参照してください）。null 許容のフィールドが値を保持しない場合、そのコストは次の 2 つのどちらかです。

| フィールド | 「値なし」の送り方 |
|:--|:--|
| ビットフィールド（スパンが 128 未満）：`bool?`、小さな `[MinMax]` の範囲、小さな列挙型 | フィールドのビットの中の**コード値**が 1 つ増える：`bool?` は 2 ビットを使い（0 false、1 true、2 null）、`[MinMax(1_000, 1_009)] int?` は 4 ビットに 11 のコード値を持つ |
| ほかのすべての null 許容のフィールド：より広い数値、文字列、pack、コレクション | pack の null ビットの中の 1 **ビット**（1 = 存在する）。存在しないフィールドは、それ以上何も送信しない |

8 つの null ビットが 1 バイトを共有します（[ワイヤー上の pack のレイアウト](#the-layout-of-a-pack-on-the-wire)を参照してください）。範囲の狭いフィールドは、null を予備コード値で示すことができます。その場合、生成されたコードはそのコード値をフィールドの `NULL` 定数として公開します。たとえば、`[MinMax(0, 254)] byte?` では `NULL = 0xFF` です。null 許容の `DateTime` は、最上位の値を予約します（[フィールドと型](#fields-and-types)を参照してください）。

null 許容のコレクションの項目でも、問題は同じです：null は項目の幅にまだ収まるか？

```csharp
[D(100)] bool?[,]                  answers;  // 2 値 + null：null は項目のコード値が 1 つ増えたもの
[D(100)] [MinMax(0, 254)] byte?[,] levels;   // 255 値 + null = 256：null はコード値、項目は 1 バイトのまま
[D(100)] byte?[,]                  raw;      // 256 値 + null は 8 ビットに収まらない：項目は byte のまま、null は項目ごとに 1 ビット
[D(100)] int?[,]                   readings; // 32 + 1 ビットでも同じ：項目は int のまま、null は項目ごとに 1 ビット
```

null が項目ごとに 1 ビットを使うのは、null によって 8、16、32、64 ビットの項目が 1 ビット広くなる場合だけです。このようなコレクションは、独自の呼び出し（`set1(i, null)`、`putNullKey`、`Add(null)`）で null を設定し、テストします。番兵値をまだ使う呼び出しは 1 つだけです：より広い型の通常の配列からこのようなリストを埋める一括セッターです。その配列では、`NULL` はデータ範囲の外の値です。

[Value Pack](#value-packs) では、各フィールドはビットのスロットです。ここでも、null 許容のフィールドの null がスロットの予備コード値になるか、1 ビット増えるかは、同じ問題で決まります。次の 3 つのフィールドは、3 つの場合を示します。

```csharp
[MinMax(2_000_000, 2_000_510)] int? null_fits_9bit;       // 511 値 + null = 512 コード値：null は 9 ビットに収まる
[MinMax(2_000_000, 2_000_511)] int? null_needs_10th_bit;  // 512 値で 9 ビットが埋まる：null は 10 番目のビットを使う
[MinMax(2_000_000, 2_000_512)] int? null_is_spare_code;   // 513 値は 10 ビットを必要とする：null はその中の予備コード値
```

<a id="varint-declaring-where-values-cluster"></a>
### varint：値が集まる場所を宣言する

<a id="how-a-varint-is-written"></a>
#### varint の書き込み方

varint は、数値を 7 ビットのグループで、最下位のグループから順に書き込みます。各バイトは数値の 7 ビットを運び、バイトの最上位ビットは、次のバイトが続くかどうかを示します。0 だけを含む先頭のグループは送信されません。

その結果、**コストは、宣言した型の幅ではなく、送信する数値の大きさで決まります**。`3` を運ぶ `long` のコストは 1 バイトですが、同じ `long` が `3,000,000,000` を運ぶとコストは 5 バイトです。

| バイト | 送信する数値（基準値からの距離） |
|:--|:--|
| 1 | 0 … 127 |
| 2 | 128 … 16,383 |
| 3 | 16,384 … 2,097,151 |
| 4 | 2,097,152 … 268,435,455 |
| 5 | 268,435,456 … 34,359,738,367 |

このため、圧縮は型の性質ではなく**分布**の性質です。値が範囲全体に均等に広がっている場合、varint は何も節約せず、継続ビットを追加するだけです。値が集まっている場合、ジェネレーターは値が集まる点を引きます。その結果、大きな数値の代わりに小さな数値がワイヤーに載り、varint が領域を節約します。

その点がどこにあるかを示せるのは記述だけです。たとえば、温度の差分は小さく、単調増加カウンターは制限なく増え、リースの残り時間は上限より少し下にあります。AdHoc は送信前のトラフィックを測定できないため、分布を宣言させ、agent がその宣言をチェックします。

**pack にビットフィールドがあるか、varint フィールドが 4 つより多い場合**、AdHoc はその pack の単独の varint フィールドを 2 つ目の形式で書き込みます。1 から 3 の**長さビット**がビットフィールドの間に入り、後に続くバイト数を示します。ほかの pack と [Value Pack](#value-packs) は 7 ビットのグループを使います。

2 つ目の形式では、スパンが 16 ビット以下のフィールドのコストは、長さビット 1 つと 1 または 2 バイトです。32 ビットのスパンのコストは、2 ビットと 1 から 4 バイトです。コストは、やはり送信する数値の大きさで決まります。[ワイヤー上の pack のレイアウト](#the-layout-of-a-pack-on-the-wire)の `Reading` の例がバイトを示します。

<a id="the-varint-attributes-a-v-and-x"></a>
#### varint 属性 [A]、[V]、[X]

3 つの属性が、整数のプリミティブ型のフィールドの分布を宣言します。コレクションに付けると、整数の項目の分布を宣言します。各属性は集中点を指定し、ジェネレーターはこの点を引きます。

| 属性 | 値が集まる場所 | ワイヤー上で送信するもの |
|:--|:--|:--|
| `[A(minMostProbableValue = 0, max = 0)]` | **最小値**の近く、まれに上へ外れる | `value - minMostProbableValue` |
| `[V(maxMostProbableValue = 0, min = 0)]` | **最大値**の近く、まれに下へ外れる | `maxMostProbableValue - value` |
| `[X(amplitude = 0, zero = 0)]` | **中心**の近く、両方向に外れる | `ZigZag(value - zero)` |

3 つの属性すべてで、**宣言した範囲はヒントではなく厳格な制限です**。範囲の外の値は送信できません。属性は、範囲のどこにほとんどの値があるかも示すため、ジェネレーターはどちらの端を引くかがわかります。

`[A]` と `[V]` は、最初に集中点を、2 番目に遠い側の境界を指定します。**`[X]` は逆の順序です**：`[X(amplitude, zero)]` は最初に境界を指定します。既定の中心は 0 であり、この引数を省略することが最も多いためです。`amplitude` は `ulong`、`zero` は `long` で、ほかの引数は `long` です。

次の各図は、送信される値のストリームを示します：

- 時間は左から右へ進みます。
- 値の軸は縦です。
- 雲の濃い部分は、より頻繁に現れる値を示します。
- ラベル付きの線は、宣言する集中点です。

ワイヤーは、その線からの縦の距離を運びます。密な帯のコストは 1 バイトで、コストが増えるのはまばらな縁だけです。このため、線は雲のある場所に置きます。

![値のストリームです。ほとんどの値はグラフの下部にある min の線の近くにあり、max に向かって上へ行くほど値は少なくなります。典型的な値のコストは 1 バイトで、まれな値のコストはそれより大きくなります。](docs/img/varint-a.ja-JP.svg)

```csharp
[A]               uint? bytes_received; // 0 … uint.MaxValue - 遠い側の境界は型から導出される
[A(1_000, 9_000)] short chunk_len;      // 1 000 … 9 000 - 1 000 はヒントではなく下限
```

![値のストリームです。ほとんどの値はグラフの上部にある max の線の近くにあり、min に向かって下へ行くほど値は少なくなります。典型的な値のコストは 1 バイトで、まれな値のコストはそれより大きくなります。](docs/img/varint-v.ja-JP.svg)

```csharp
[V]            short? charge_deficit; // -32 768 … 0 - 遠い側の境界は型から導出される
[V(30_000, 0)] int    lease_seconds;  // 0 … 30 000 - 通常はリースの満期に近い
```

![中心が 0 の線上にある値のストリームです。0 から離れるほど値は少なくなり、両方向で同じです。目盛りが、0 からグラフの端までの振幅を示します。](docs/img/varint-x.ja-JP.svg)

`[X]` では、振幅は典型的な偏差ではなく**最大**偏差です。フィールドの範囲はちょうど `zero ± amplitude` であり、この範囲の外の値は送信できません。`[X]` で最も多い誤りは、振幅を典型的な偏差に設定することです。引数の順序もチェックしてください：`[X(50, 20_000)]` は 20,000 を中心とする ±50 の窓であり、50 を中心とする ±20,000 の窓ではありません。

ZigZag は、どちらの符号の小さな偏差も小さな数値に変えます：`0, -1, 1, -2, 2, …` は `0, 1, 2, 3, 4, …` としてワイヤーに載ります。その結果、中心より 3 小さい値のコストは、3 大きい値と同じ 1 バイトです。

```csharp
[X]        short? temperature_delta; // 0 を中心に -32 767 … 32 767 - 振幅は型から導出される
[X(1_000)] int    cursor_shift;      // -1 000 … 1 000 - どちら向きでも小さなシフトのコストは 1 バイト
```

AdHoc の varint は符号を決して運びません。基準値の引き算は常に負でない数値を与え、両側の場合は `[X]` が明示的に扱います。このため、小さな負の値のコストが、符号拡張された 64 ビットの varint の 10 バイト全体になることは決してありません。

次の表を使って属性を選びます。

| 値の性質 | 宣言 | ワイヤー上 |
|:--|:--|:--|
| 範囲全体に均等に広がる | `[MinMax(min, max)]`、varint なし | 固定のビット数またはバイト数 |
| ほとんどが下限の近く、ときどきずっと大きい | `[A(floor, max)]` | `value - floor` |
| ほとんどが上限の近く、ときどきずっと小さい | `[V(ceiling, min)]` | `ceiling - value` |
| ほとんどが中心の近く、両方向に偏差がある | `[X(maximum deviation, center)]` | `ZigZag(value - center)` |
| 1 バイトに収まるスパン | `[MinMax]`：agent は varint を拒否する（[1 バイト規則](#the-one-byte-rule)を参照してください） | ビットフィールドまたは 1 バイト |

<a id="derived-bounds-and-named-arguments"></a>
#### 導出される境界と名前付き引数

通常は、遠い側の境界（`[A]`/`[V]` の 2 番目の引数、または `[X]` の最初の引数）を省略します。その場合、ジェネレーターは宣言した型から、**集中点を基準にして**遠い側の境界を導出します。その結果、範囲は型の範囲からずれます。

| 宣言した型 | `[A]` が導出する `max` | `[V]` が導出する `min` | `[X]` が導出する範囲 |
|:-----------------|:------------------------|:-------------------------|:---------------------------|
| `short`          | `short.MaxValue + min`  | `short.MinValue + max`   | `zero ± short.MaxValue`    |
| `ushort`, `char` | `ushort.MaxValue + min` | `-ushort.MaxValue + max` | `zero ± ushort.MaxValue`   |
| `int`            | `int.MaxValue + min`    | `int.MinValue + max`     | `zero ± int.MaxValue`      |
| `uint`           | `uint.MaxValue + min`   | `-uint.MaxValue + max`   | `zero ± uint.MaxValue`     |
| `long`           | `long.MaxValue + min`   | `long.MinValue + max`    | `zero ± long.MaxValue`     |
| `ulong`          | `ulong.MaxValue + min`  | `long.MinValue + max`    | `zero ± long.MaxValue`     |

ジェネレーターが境界を導出するのは、引数を**省略した**場合だけです。明示的な `0` は、ほかの値と同じく境界です：`[V(30_000, 0)] int` は 0 … 30,000 です。2 つの引数を書いた場合、AdHoc は書いたとおりに使いますが、遠い側の境界が逆の側にある場合は 2 つを入れ替えます。

宣言した型が与えるのは、最終的な範囲ではなく、使用できる**幅**です。`[A(1000)] short q;` は 1,000 … 33,767 です。ずらすときに負の半分を使うためです。

値が集中点より下になることもある場合は、正しい方向の属性を選びます。`[A]` では最初の引数が集中点*そのもの*であるため、`[A(-500, 1000)]` の集中点は -500 です。集中点が 1,000 で両方向に外れる場合は、`[X(amplitude, zero: 1_000)]` と書きます。下へだけ外れる場合は、`[V(1_000, min)]` と書きます。

導出される範囲は 64 ビットに収まる必要があります。`n > 0` の `[A(n)] ulong`、および `n < 0` の `[V(n)] long` または `ulong` は、この制限を超えます。その場合、agent は次のメッセージで停止します：「The field … gets the range …, which no 64-bit integer holds.」この場合は、両方の境界を指定します。

次の例は、1,000 の近くにあり、ときどきそれより下になる値を示します。

```csharp
[A(1_000)]        short level; // ✗ 1 000 … 33 767：950 の測定値は送信できない
[X(5_000, 1_000)] short level; // ✓ 1 000 を中心に -4 000 … 6 000：950 も 1 050 もコストは 1 バイト
```

**ジェネレーターは、結果の範囲から exTernal 型を再計算します。** 型は広くなることも狭くなることもあります：

- `[X] uint u;` の範囲は ±`uint.MaxValue` で、`uint` に収まらないため、生成されるフィールドは符号付き 64 ビット整数です。
- `[X(1_000)] int i;` に必要なのは -1,000 … 1,000 だけであるため、生成されるフィールドの幅は 16 ビットになります。
- 符号付きの型に付けた引数なしの `[X]` は、型を保ちます：0 を中心とする ±`short.MaxValue` は -32,767 … 32,767 で、`short` にまだ収まります。範囲は対称であるため `short.MinValue` は範囲に含まれず、null 許容のフィールドでは、この予備コード値が「値なし」のマーカーを保持します。
- `ulong` に付けた引数なしの `[X]` は、フィールドを符号付きの `long` にします。その結果、`long.MaxValue` より大きい値は送信できません。

最後ではない引数を省略するには、残す引数を C# の名前付き引数として名前で指定します：`minMostProbableValue` / `max`、`maxMostProbableValue` / `min`、`amplitude` / `zero`。

```csharp
[A(max: 5_000)]  int   queue_depth; //       0 …  5 000 - 集中点は 0 のまま
[V(min: -5_000)] int   headroom;    //  -5 000 …      0
[X(zero: 1_000)] short level;       // -31 767 … 33 767 - 振幅は導出される：1 000 ± short.MaxValue
```

最後の行は、規則の 2 つの部分を示します。まず、振幅は**宣言した**型（`short.MaxValue`）から得られます。次に、33,767 は `short` に収まらないため、生成されるフィールドは `int` です。中心と、より広い振幅を一緒に使うこともできます：`[X(ushort.MaxValue + 7, 4)] int?` は `4 ± 65,542` で、`int` のままです。

<a id="when-varint-loses"></a>
#### varint が不利になる場合

7 ビットのグループでは、varint は 8 ビットごとに 1 ビットを継続フラグに使います。その結果、型の幅全体を必要とする数値は、固定幅のフィールドより**長く**なります。（以下の数値はこの形式のものです。ビットフィールドの形式では、代わりに長さビットのコストがかかります。）

固定の 4 バイトのフィールドと比べると、varint は：

- 基準値からの距離が 2,097,152 未満の間は領域を節約します。
- 268,435,455 までは同じコストです。
- それを超えるとコストが大きくなります。

基準値が 0 のまま（決して小さくならない値に引数なしの `[A]` を付けた場合）だと、次の一般的なフィールドは各 pack でコストが大きくなります。

| フィールド | 固定 | varint |
|:--|:--|:--|
| 一様に分布する `uint`（ハッシュ、チェックサム、UUID の半分） | 4 | ほとんどの値で 5（+25 %） |
| 一様に分布する `ulong` | 8 | 9 または 10：値の約半分が 10 を使う |
| 32 ビットのフィールドにある秒単位の Unix 時間（約 17 億） | 4 | 常に 5 |
| 10⁷ 倍した緯度の大きさ（55.75° は 557,500,000） | 4 | 赤道から 26.8° より離れたすべての緯度で 5 |
| 268,435,455 を超えた単調増加 ID | 4 | それ以降ずっと 5 |

```csharp
[A] uint request_id;                            // ✗ 268 435 455 を超えたカウンター：すべてのパケットで 5 バイト
    uint request_id;                            // ✓ 4 バイト、固定

[A] int  reading;                               // ✗ 値 400 000 000 … 400 000 193：すべてのパケットで 5 バイト
[MinMax(400_000_000, 400_000_193)] int reading; // ✓ 1 バイト
```

まれな大きい値（ファットテール）は問題ではありません。典型的な値が本当に小さければ、そのコストは 1 バイトで、まれな大きい値のコストは 5 バイトです。この場合、varint のコストが固定の 32 ビットのフィールドより大きくなるのは、まれな値がトラフィックの 4 分の 3 を超える場合だけです。varint が不利になるのは、基準値が誤った場所にあり、**どの**値も小さくならない場合です。

たとえば、400,000,000 の周りに 200 の幅で集まる値は、8 ビットの情報を持ちます。しかし、基準値が 0 の場合、varint は各 pack で大きさ全体を 5 バイトで書き込みます。上記の最初の `[MinMax]` の例は、同じフィールドを 1 バイトで宣言します。

![0 の線よりずっと上にある値の狭い帯です。0 から測ると、各値のコストは 5 バイトです。帯のすぐ下にある基準値から測ると、各値のコストは 1 バイトです。varint は広がりではなく距離を送信します。](docs/img/varint-base-trap.ja-JP.svg)

varint が領域を節約するかどうかは、4 つの条件で決まります。4 つすべてを、推測ではなく、わかっていることから宣言します：

1. **基準値が、ほとんどの値がある場所にあること。** そうでなければ、「値が集まっている」ことは何ももたらしません。
2. **方向が裾と一致すること**：上（`[A]`）、下（`[V]`）、または両方（`[X]`）。上端の近くの値に `[A]` を付けると、各値は基準値からスパン全体の距離だけ離れます。
3. **引き算の後の典型的な距離が 1 から 3 バイトに収まること。** 4 バイトでは何も節約できず、5 バイトでは損になります。
4. **スパンが 1 バイトより大きいこと。** そうでなければ、ビットパッキングが常に有利です。agent はこの条件をチェックします。

条件 2 の例：リースの長さは最大 30,000 秒です。通常、リースは終了の少し前に更新されるため、ほとんどの値は 29,900 から 30,000 の間にあります。

```csharp
[A(0, 30_000)] int lease_seconds; // ✗ 基準値が逆の端にある：29 900 は 29 900 として送られ、3 バイト
[V(30_000, 0)] int lease_seconds; // ✓ 29 900 は 30 000 - 29 900 = 100 として送られ、1 バイト
```

<a id="the-one-byte-rule"></a>
#### 1 バイト規則

varint が領域を節約するのは、先頭の 0 のバイトを送信しないためです。このため、varint には省く先頭の 0 のバイトが必要です。

重要な値は、送信する数値のスパンです：`[A]`/`[V]` では `max - min`、`[X]` では `2 × amplitude`。このスパンは、宣言した型ではなく `inT` の層にあります。スパンが 1 バイトに収まる場合、agent はフィールドを**拒否し**、「... declares a value span that fits in a single byte, so varint has no leading zero bytes to skip ... Use `[MinMax(min, max)]` for a range this narrow」を表示します。`[X]` では、これは振幅が 127 以下であることを意味します。

```csharp
[A(1_000, 1_100)] int offset;          // 厳格な範囲 1 000 … 1 100、スパン 100 - 拒否される
[X(50, 20_000)]   int sensor_reading;  // 厳格な範囲 19 950 … 20 050、スパン 100 - 拒否される
```

このような宣言は 2 つの異なる誤りから生じることがあり、それぞれ逆の修正が必要です。

**範囲が本当にそれだけ狭い場合。** オフセットとビットパッキングを使います。

```csharp
[MinMax(1_000, 1_100)] int offset;     // 101 値：ワイヤー上で 7 ビット
```

**または、最大値の代わりに典型的な偏差を書いた場合。** `[X(50, 20_000)]` は、測定値が常に 19,950 … 20,050 の中にあることを示すため、20,100 は送信できません。`[MinMax]` に変えても、この制限が固定されるだけです。代わりに、実際の境界を宣言し、中心を保ちます。

```csharp
[X(2_000, 20_000)] int sensor_reading; // 20 000 を中心に 18 000 … 22 000：典型的な測定値のコストは 1 バイト、まれな振れは 2
```

<a id="restrictions-on-varint-attributes"></a>
#### varint 属性の制限

| 規則 | 詳細 |
|:--|:--|
| 1 バイトより広い整数だけ | `short`、`ushort`、`char`、`int`、`uint`、`long`、`ulong`。<br>`byte`、`sbyte`、`bool` では、inTernal 型のスパンが 1 バイトであるため、agent は属性を拒否します。<br>`float`、`double`、`string`、`Binary`、`DateTime`、`Stream`/`File` では、varint には整数が必要であるため、agent は属性を拒否します |
| 1 つのフィールドに範囲属性は 1 つ | `[A]`、`[V]`、`[X]`、`[MinMax]` は互いに排他的です。<br>`[MinMax]` は、圧縮なしの均等な分布を宣言します。<br>varint 属性は、独自の境界を持つ偏った分布を宣言します |
| ヘッダーのフィールドには付けない | ヘッダーはワイヤー上で固定サイズを持ちます（[pack から pack を組み立てる](#building-packs-from-packs)を参照してください） |
| コレクション | 属性は項目に適用されます。<br>`[Key: …]` / `[Val: …]` は、Map/Set のキーまたは Map の値に適用されます：`[Val: X] Map<uint, int> deltas;` は値に ZigZag を適用します。<br>ほかの例：`[A, D(5)] uint[]`、`[X, D(5)] int?[,]` |
| `TYPEDEF` | 属性は、それを使うフィールドではなく TYPEDEF に宣言します。<br>エイリアスは、それを使う各フィールドに分布を与えます |
| 計算された境界 | 境界には、全体として名前を書いた [`[ValueFor]` 定数](#constants-and-enums)を使えます |

```csharp
[A]                  uint?  bytes_received;  // 下に偏る、varint
[V]                  short? charge_deficit;  // 上に偏る、varint
[X]                  short? temperature;     // 両側、varint
[MinMax(-11, 75)]    short  celsius;         // 範囲内で一様：varint なし、7 ビットのフィールド
[MinMax(-1128, 873)] byte   altitude_offset; // 範囲が byte を超える：生成されるフィールドは short
```

<a id="range-constants-in-the-generated-code"></a>
### 生成されたコードの範囲定数

プリミティブ型フィールドの範囲は、自分のコードからも使えます。ジェネレーターは範囲をヘルパー型の定数として出力します。この型の名前は、フィールド名の末尾に下線を 2 つ付けたもの（`<field>__`）です。Map には、キー用の定数セットと値用の定数セットが 1 つずつあります：

| 定数     | 意味                                                                                                                                 |
|:-------------|:----------------------------------------------------------------------------------------------------------------------------------------|
| `MIN`、`MAX` | フィールドの範囲（両端を含む）：宣言された範囲、導出された範囲、または型の全範囲                                                      |
| `NULL`       | （C++ では `Null`）：「値なし」を表す格納コード値。<br>これはフィールドの値ではありません。このため、セッターに渡さないでください。          |
| `ZERO`       | varint フィールド：集中点。つまり、ワイヤー上で 0 として送られる値（`[A]` では `min`、`[V]` では `max`、`[X]` では `zero`） |

```csharp
[A(1_000)]      short chunk_len; // MIN = 1 000   MAX = 33 767   ZERO =  1 000
[V(30_000, 0)]  int   lease;     // MIN =     0   MAX = 30 000   ZERO = 30 000
[X(1_000, 50)]  int   drift;     // MIN =  -950   MAX =  1 050   ZERO =     50
[MinMax(-5, 5)] int   trim;      // MIN =    -5   MAX =      5
[MinMax(1, 7)]  byte? bits;      // MIN =     1   MAX =      7
```

`MIN`、`MAX`、`ZERO` は **exTernal（`exT`）の値**です。つまり、自分のコードがセッターに渡し、ゲッターから受け取る数値です。自分のコードには、シフトされた形式、ZigZag 形式、ビットパック形式は見えません。たとえば、引数なしの `[V] uint` では `MIN = -4,294,967,295`、`MAX = 0` になります。格納される 0 … 4,294,967,295 にはなりません。

セッターを呼び出す前に、これらの定数で入力を検証します。`MIN … MAX` の外の値は送信できないためです。これらの定数でスライダーの範囲を設定することもできます。そうすれば、数値を各ホストにコピーする必要がありません。

<details>
<summary>各言語の範囲定数</summary>

10 言語すべてで、整数フィールドには必ず `MIN` と `MAX` があります。範囲が型の全範囲であっても同じです。C#、Java、Rust、Go、C++、C、Swift では、`float` または `double` のフィールドにこれらがあるのは `[MinMax]` がある場合だけです。TypeScript と Dart では常にあり、Python では決してありません。定数の名前は次のとおりです：

| 言語   | 定数の名前                                  |
|:-----------|:------------------------------------------------------|
| C#         | `Pack.field__.MIN`                                    |
| Java       | `Pack.field__.Val.MIN`：C# より 1 段深い   |
| TypeScript | `Pack.field__.MIN`                                    |
| Rust       | `field__::MIN`（pack のファイルのモジュール内）   |
| Go         | `Pack_Field___MIN`                                    |
| C++        | `Pack::field_::MIN`                                   |
| C          | マクロ `gen·__·Pack·field·MIN`                     |
| Swift      | `Pack.field__.MIN`                                    |
| Dart       | `Pack_field__.MIN`（トップレベルのクラス）                |
| Python     | `Pack.field__.MIN`                                    |

AdHoc 自身のプロトコルの `Login` pack は、通常の `ulong` に対する C# の形式を示しています：

```csharp
public partial struct uuid_hi__
{
    public const ulong MIN = 0x0;
    public const ulong MAX = 0xFFFF_FFFF_FFFF_FFFFUL;
}
```

</details>

<a id="strings-and-lengths-on-the-wire"></a>
### ワイヤー上の文字列と長さ

AdHoc は `string` を、UTF-16 コード単位の個数を表す varint として送信します。次に、各コード単位を 1 ～ 3 バイトの varint として送信します。pack の中では、AdHoc はテキストを UTF-8 に変換しません。送信側は言語のネイティブ文字列を書き込み、受信側は途中のデコード手順なしで文字列を再構築します。1 文字のコストは次のとおりです：

| 文字                                                                     | AdHoc でのバイト数                   | UTF-8 でのバイト数     |
|:-------------------------------------------------------------------------------|:---------------------------------|:-------------------|
| U+0000 … U+007F（ASCII）                                                        | 1                                | 1（同じバイト） |
| U+0080 … U+07FF（ラテン文字補助、ギリシャ文字、キリル文字、ヘブライ文字、アラビア文字）           | 2                                | 2                  |
| U+0800 … U+3FFF（デーヴァナーガリー文字、タイ文字、かな、...）                                  | 2                                | 3                  |
| U+4000 … U+FFFF（CJK 統合漢字、ハングル、...）                                  | 3                                | 3                  |
| U+FFFF より上（絵文字と、基本多言語面の外にあるその他の文字） | 6（2 コード単位、各 3 バイト） | 4                  |

各 pack は 1 つのフレームです。受信側は pack のバイトを正確に読み取り、1 バイトでも失われるとフレームは無効になります。このため、pack 内の文字列には自己同期型のエンコーディングは必要ありません。制限 `[D(+N)]` は UTF-16 コード単位を数えます。このため、絵文字は 2 として数えます（[フィールドと型](#fields-and-types)を参照してください）。

受信側が文字列ではなく、UTF-8 の生のバイトを受け取る必要がある場合があります。たとえば、そのバイトを保存する、中継する、またはファイルに書き込む場合です。この場合は、trim がその区間でフィールドを UTF-8 として送信します（[trim](#trims) を参照してください）。

コレクションは項目の前に長さを送信します。例外は長さが一定の配列（`[D]` 付きの `T[]`）で、その長さは決して送信されません。コレクションの形式については、[フィールドと型](#fields-and-types)を参照してください。配列またはリストの長さは固定幅のフィールドで、宣言された最大値がそのサイズを決めます：

| 宣言された最大長 | 長さフィールド |
|:------------------------|:-------------|
| 255 まで               | 1 バイト       |
| 65,535 まで            | 2 バイト      |
| 16,777,215 まで        | 3 バイト      |

空のコレクションは長さ 0 を送信し、存在しないコレクションは null ビットだけを送信します。`[D]` のないフィールドでは、既定の最大値は `_DefaultMaxLengthOf` から決まります。変更しない限り、この値は 255 です（[フィールドと型](#fields-and-types)を参照してください）。

<a id="value-packs"></a>
### Value Pack

**Value Pack** は、フィールドが合計 64 ビットに収まる pack です。ジェネレーターはこれを 1 つの整数にします。オブジェクト、ヒープ割り当て、間接参照はありません。これは C#、Java、Rust、Go、C++、C では常に成り立ち、TypeScript では pack が 53 ビットに収まる間だけ成り立ちます。Value Pack はマーカーで宣言しません。ジェネレーターがそれを見つけるためです。

```csharp
class PositionPack      // 48 ビット：Value Pack
{
    float x;            // 32 ビット
    byte  layer;        //  8 ビット
    byte  flags;        //  8 ビット
}

class StatusFlags       // 6 ビット：Value Pack
{
    [MinMax(0, 7)] byte priority;  // 3 ビット
    bool                is_leader; // 1 ビット
    [MinMax(0, 3)] byte mode;      // 2 ビット
}
```

<a id="what-makes-a-pack-a-value-pack"></a>
#### pack が Value Pack になる条件

pack のすべてのフィールドが次の種類で、その合計幅が 64 ビット以下のとき、その pack は Value Pack です：

| フィールドの種類                  | 幅                                        |
|:----------------------------|:---------------------------------------------|
| `bool`                      | 1 ビット                                        |
| 整数、`float`、`double` | 型の幅。`[MinMax]` がある場合はそれより少ない幅 |
| `char`                      | 16 ビット                                      |
| 列挙型                     | そのコード値の幅                        |
| `DateTime`                  | 64 ビット                                      |
| 別の Value Pack          | その Value Pack 自身の幅                                |

null 許容フィールドには、null を表す余地が必要です。ビット内に予備コード値があればそれを使い、なければ 1 ビットを追加します。文字列、配列、その他のコレクション、`Binary`、`Stream`/`File` のフィールドを持つ pack は、決して Value Pack になりません。自分自身を含む pack も、決して Value Pack になりません。

agent は独自に見積もります。各フィールドを宣言された幅で数え、null 許容フィールドごとに 1 ビットを加えます。最終的な判断は、ジェネレーターが絞り込んだ幅で行います。その結果、`[MinMax]` 属性だけで 65 ビット未満になる pack も Value Pack になります。

```csharp
class Point2 { float x; float y; }           // 64 ビット：Value Pack。配列の項目としては 1 つの数値
class Point3 { float x; float y; float z; }  // 96 ビット：通常の pack。項目としては入れ子のオブジェクト
class Over_64bit_by_one { float? f32; int i32; } // 33 + 32 = 65 ビット：Value Pack ではない
class Narrowed { [MinMax(0, 1_000)] long a; int b; } // 宣言では 64 + 32、絞り込み後は 10 + 32：Value Pack
```

Value Pack には幅が大きすぎる値もあります。たとえば、3 つの `float` 座標です。これらを単独で送信する場合は、オブジェクトなしでワイヤーに載せることができます。その場合は、空の pack のヘッダーフィールドとして送ります（[ヘッダー付きの空の pack](#an-empty-pack-with-a-header-values-without-an-object)）。

他の型と同じように、Value Pack はフィールド、配列の項目、Map のキーまたは値、Set の項目にできます。Value Pack に挿入したフィールド（[pack から pack を組み立てる](#building-packs-from-packs)を参照してください）は、そのビットを pack に加えます。pack は、まだ収まる間は Value Pack のままです。

<a id="how-a-value-pack-is-laid-out"></a>
#### Value Pack のレイアウト

キャリア整数の中で、各フィールドは固定されたビットのスロットを持ちます。AdHoc 自身のプロトコルの `Progress` pack は 23 ビットです：

![32 ビットの符号なしキャリアに入った 23 ビットの Progress Value Pack です。フィールド percent はビット 0 ～ 6、lang はビット 7 ～ 11 にあります。フィールド what はビット 12 ～ 15、level はビット 16 ～ 18 にあります。フィールド pass はビット 19 ～ 20、passes はビット 21 ～ 22 にあります。pass と passes はどちらも「値 - 1」として格納されます。ビット 23 ～ 31 は使われません。キャリアの下はワイヤーです。ワイヤー ID の 1 バイトと、その後の 3 バイトがあります。ワイヤーの下には 3 つのレーンがあります。1 つ目のレーンは、uint Value とプロパティを持つ C# の partial struct です。2 つ目のレーンは、@Progress タグと静的な get と set のグループを持つ Java の int です。3 つ目のレーンは、マージされた名前空間を持つ TypeScript の number です。3 つのレーンはすべて同じバイトを指しています。](docs/img/dev-07-value-pack-bits.ja-JP.svg)

Value Pack を単独で送信する場合は、最初にそのワイヤー ID が送られます。次に固定ビットが、バイト単位に切り上げて続きます（`Progress`：3 バイト）。Value Pack の varint フィールドは固定ビットの後に、それぞれ独立した varint として続きます。たとえば、`[X] short event_code` を挿入した `StatusFlags` では、6 つの固定ビットが 1 バイトを使い、`event_code` が ZigZag varint として続きます。

<a id="smart-flattening"></a>
#### スマート平坦化

Value Pack のフィールドが 1 つだけの場合、pack はそれを使うフィールドの中に消え、そのフィールドが内部の値を直接保持します。

```csharp
class Temperature   { float celsius; }
class SensorReading { Temperature measurement; }   // 生成結果：float measurement

class Pressure       { float kilopascals; }
class PressureSensor { Pressure? reading; }        // 生成結果：float? reading - null は保たれる

class Voltage      { float volts; }
class PowerLevel   { Voltage? level; }
class DeviceStatus { PowerLevel? power; }          // チェーンも平坦化される：power は null 許容の float
```

平坦化は null 許容性を保ちます。チェーンのいずれかの段が null 許容なら、平坦化されたフィールドも null 許容です。null 許容の各段は、フィールドのビット内にそれぞれ独自の null コード値を持ちます。その結果、`DeviceStatus.power` では、「電力レベルなし」と「電圧のない電力レベル」はワイヤー上で異なる値のままです。

Set の項目にも同じことが当てはまります。`class FloatWrapper { float v; }` と `class FloatWrapperNullable { float? v; }` がある場合、フィールド `Set<FloatWrapper?>`、`Set<FloatWrapperNullable>`、`Set<FloatWrapperNullable?>` はすべて `Set<float?>` になります。

<a id="the-generated-value-pack-in-each-language"></a>
#### 各言語で生成される Value Pack

| ターゲット     | 表現                                                                                                                       | 割り当て                       |
|:-----------|:-------------------------------------------------------------------------------------------------------------------------------------|:---------------------------------|
| C#         | 1 つの符号なし整数 `Value` を包む変更可能な `partial struct`。フィールドごとにプロパティを持つ                                              | なし：値型               |
| Java       | キャリアのプリミティブ型に付ける型使用 `@interface`。入れ子のインターフェイスに静的なアクセサーメソッドを持つ                           | なし：プリミティブ型だけが存在する      |
| TypeScript | アクセサー関数の `namespace Pack { ... }` とマージされた `type Pack = number`                                                      | pack が 53 ビットに収まる間はなし |
| Rust       | `#[repr(transparent)] pub struct Pack { pub Value: u32 }`（`Copy`）。フィールドごとにゲッター `field()` とセッター `set_field(v)` を持つ   | なし：`Copy` の値             |
| Go         | `type Pack struct { Value uint32 }`。フィールドごとにメソッド `Field()` と `SetField(v)` を持つ                                         | なし：値型               |
| C++        | `Value` を包む `struct Pack final`。フィールドごとにオーバーロードされた `field()` / `field(v)` を持つ（`constexpr`）                                | なし：値型               |
| C          | `struct gen·__·Pack { uint32_t Value; }`。インライン関数 `gen·__·Pack·field(&p)` と `gen·__·Pack·set_field(&p, v)` を持つ      | なし：値型               |
| Swift      | `public struct Pack { public var value: UInt32 }`（`Hashable`、`BitwiseCopyable`）。フィールドごとにゲッター `field()` とセッター `set_field(v)` を持つ。<br>`Pack.Nullable` は、存在しないことがある pack の形式 | なし：値型 |
| Dart       | `extension type const Pack.raw( int _v ) implements int`。フィールドごとのゲッター、変更後の pack を返す `with_field(v)`、コンストラクター `Pack( field: … )` を持つ。<br>`Pack_Nullable` は、存在しないことがある pack の形式 | なし：`int` |
| Python     | C の値を包む不変オブジェクト。フィールドごとに読み取り専用プロパティを持つ。<br>`copy.replace( v, field = … )` で別の pack を作る | Python オブジェクト（整数は C のコアが保持する） |

これらの形式はすべて、ワイヤー上に同じバイトを書き込みます。

<details>
<summary>各言語の詳細</summary>

**C#。** 構造体には、そのビットに十分な幅の符号なし整数 `Value` があります。23 ビットの `Progress` では `uint Value`、64 ビットの pack では `ulong Value` です。構造体には次のものがあります：

- キャリアからのコンストラクター（`new Progress(bits)`）
- キャリアとの間の暗黙の変換
- `IEquatable<T>` の実装
- `Progress?` にも使える `==`/`!=` 演算子

フィールドはプロパティです：

```csharp
var progress = new Progress();
progress.what    = 2;                 // "compiling"
progress.percent = 40;
progress.pass    = 1;
uint bits = progress;                 // キャリアへの暗黙の変換
string text = Progress.TEXT[progress.what];
```

**Java。** Java にはユーザー定義の値型がありません。このため、コードはインスタンスを作りません。pack は、それを保持するプリミティブ型に付けるアノテーションです：`@Progress int`。キャリアは、収まる最小の Java プリミティブ型（`boolean`、`byte`、`char`、`int`、`long`）です。符号なしの 8 ビットと 16 ビットのフィールドは `char` に対応します。各フィールドは、アノテーションの入れ子のインターフェイスに静的メソッドを持ちます。グループは `get`、`set`、`hasValue`、`to_null`、`New`、`jso` です。

[SlimEnum IntelliJ プラグイン](https://github.com/cheblin/SlimEnum)（[JetBrains Marketplace](https://plugins.jetbrains.com/plugin/10316-slimenum)）は、Value Pack と列挙型に付いたこれらの `@interface` タグを読み取ります。このプラグインがあると、IDE は通常の `long` を型付きの列挙型またはフラグのセットとして扱います。プラグインは次の機能を提供します：

- コンテキストに応じた補完
- switch-case での絞り込み
- OR で組み合わせたフラグのサポート
- 無効な値の検出

**TypeScript。** pack は数値*そのもの*です：`type Pack = number`。マージされた `namespace Pack` は、グループ `get`、`set`、`hasValue`、`to_null`、`New`、`jso` を保持します。各グループはフィールドごとに 1 つの関数を持ち、これらの関数がビット演算を行います。53 ビットより広い pack は `number` に収まらないため、クラスのインスタンスになります。pack 全体の「値なし」は範囲外の番兵値で、リテラル型として書かれます。このため、TypeScript はこれを自動的に絞り込みます。

**Rust、Go、C++、C。** pack は、C# と同じく 1 つの符号なし整数 `Value` の構造体で、コードはこれを値でコピーします。各フィールドはゲッターとセッターを持ちます。pack は、ワイヤー上のコード値との間の変換も行います：

| 言語 | フィールドのゲッター / セッター                                           | コード値との間の変換        |
|:---------|:---------------------------------------------------------------------|:---------------------------------------|
| Rust     | `percent()` / `set_percent(v)`                                       | キャリアおよび `u64` との `From`      |
| Go       | `Percent()` / `SetPercent(v)`                                        | `p.Ulong()` と `Progress_Ulong(code)` |
| C++      | `percent()` / `percent(v)`                                           | `explicit` の変換                 |
| C        | `gen·__·Progress·percent(&p)` / `gen·__·Progress·set_percent(&p, v)` | `·to_u64` / `·from_u64`                |

null 許容フィールドには `percent_hasValue()` と `percent_to_null()` が加わります（Go では `Percent_hasValue()`、`Percent_to_null()`）。

全体として存在しないことがある pack は `Progress::Nullable` です（Go では `Progress_Nullable`、C では `gen·__·Progress·Nullable`）。これは同じ数値で、「値なし」用に予約されたコード値が 1 つあります。`hasValue()` がそれを判定し、`to_null()` が「値なし」に設定します（Go では `HasValue()` と `To_null()`）。

**Swift。** pack は 1 つの符号なし整数 `value`（小文字）の構造体で、コードはこれを値でコピーします。各フィールドは `field()` / `set_field(v)` を持ち、`init(from: UInt64)` がコード値から pack を作ります。全体として存在しないことがある pack は `Pack.Nullable` です。これは `Pack.Nullable.of( pack )`、`Value()`、`hasValue()`、`to_null()`、そして `Pack?` として返す `optional` を持ちます。

**Dart。** pack は `int` です：`extension type const Pack.raw( int _v ) implements int`。

- フィールドは C# の構造体のプロパティと同じように読み取ります。`progress.percent` がフィールドを読み取ります。
- Dart の pack は不変です。このため、書き込みは変更後の pack を返します：`progress = progress.with_percent( 40 )`。
- `Progress( what: 2, percent: 40, pass: 1 )` が pack を作ります。`Progress.EMPTY_PACK` は出発点となる pack です。
- null 許容フィールドには `percent_hasValue` と `percent_to_null()` が加わります。
- `toJSON()` は pack を JSON テキストとして返します。
- フィールドが 1 つで、そのフィールドが Dart の `null` を保持する pack は `typedef Pack = Pack_?` です。そのメンバーは `extension Pack$ on Pack` にあり、`Pack_( field: … )` がそれを作ります。
- Dart には入れ子の型がありません。このため、全体として存在しないことがある pack は `Pack_Nullable` です。使い方は C# の `Pack.Nullable` と同じです：`Pack_Nullable( pack )`、`maybe.hasValue`、`maybe.Value`、pack なしには `Pack_Nullable.NULL`。

**Python。** pack は C の値を包む不変オブジェクトで、各フィールドは読み取り専用プロパティです。フィールドはコンストラクターのキーワードでもあり、`__match_args__` に含まれます。`copy.replace( pack, field = value )` が変更後の pack を作ります。

範囲を持つ 1 フィールドの pack、たとえば `[MinMax(400_000_000, 400_000_193)] int` を考えます。TypeScript のコレクションは、これを**コード値**（`value - MIN`）として保持し、AdHoc はこのコード値（この例では 1 バイト）を送信します。`Pack.Nullable.get( code )` が値を返し、`Pack.Nullable.set( value )` がコード値を返します。範囲が `long` の端に近い場合、値は `number` の 53 ビットに収まらないため `bigint` になります。しかし、コード値は `number` のままです。

**抽象**（`-`）pack では、自分のコードが実装するアクセサーは、このようなフィールドをコード値として返し、受け取ります。このコード値は `number` で、ワイヤーに載るものそのものです。シフトは行われず、項目ごとに `bigint` が作られることもありません。値が必要な箇所では、`Pack.Nullable.get`/`set` が変換します。C# と Java では、これらのアクセサーは pack そのものを返し、受け取ります。これらの言語では pack は値型で、シフトのコストがかからないためです。

</details>

<a id="working-with-a-value-pack-in-java-and-typescript"></a>
#### Java と TypeScript での Value Pack の扱い

どちらの言語でも、呼び出しは同じ方法で、pack、グループ、フィールドの順に書きます：

| 目的                            | 呼び出し                                          |
|:--------------------------------|:--------------------------------------------------|
| フィールドを読み取る                    | `Pack.get.field( pack )`                          |
| フィールドに書き込む                   | `pack = Pack.set.field( pack, value )`            |
| フィールドが値を保持しているか     | `Pack.hasValue.field( pack )`                     |
| フィールドを値なしにする        | `pack = Pack.to_null.field( pack )`               |
| pack を作る                     | `Pack.New.of( field, field, ... )`                |
| 空の pack から始める（Java） | `Pack.EMPTY_PACK`                                 |
| pack を JSON テキストにする           | `Pack.jso.n( pack )`、または `Pack.New.str( pack )` |

```java
@PositionPack long pack = PositionPack.New.of( 1.5f, (char) 3, (char) 4 ); // x, layer, flags：記述の順序
pack = PositionPack.set.x( pack, 2.5f );
float x = PositionPack.get.x( pack );
System.out.println( PositionPack.jso.n( pack ) );
```

```typescript
let pack = PositionPack.New.of( 1.5, 3, 4 );
pack     = PositionPack.set.x( pack, 2.5 );
const x  = PositionPack.get.x( pack );
console.log( PositionPack.jso.n( pack ) );
```

* **pack は第 1 引数、値は第 2 引数です。セッターは pack を返します。** pack は値なので、呼び出しはその場で pack を変更しません。`pack =` なしで `Pack.set.field( pack, value )` と書くと、変更は失われます。例外は、53 ビットより広い TypeScript の pack で、これはオブジェクトです。セッターはこのオブジェクトを変更して返します。このため、同じコード行がどちらの場合にも動作します。
* **`Pack.New.of` はフィールドを宣言の順序で受け取ります。** ビットの順序ではありません。`Progress` では `percent` はビット 0 にありますが、5 番目の引数です。フィールドを値なしにするには、`Pack.New.of` の後に `Pack.to_null.field( pack )` を呼び出します。
* **`hasValue` と `to_null` は、pack に null 許容フィールドがある場合にだけ存在します。**
* **1 フィールドの pack にも同じグループがあります。** その結果、pack に 2 つ目のフィールドが加わっても、自分のコードは変わりません。1 フィールドの pack のセッターは値だけを受け取ります：`Pack.set.field( value )`。
* **JSON。** Java ではランタイムの `JsonWriter` がテキストを作り、TypeScript では `JSON.stringify` が作ります。`bigint` は、`AdHoc.JSON_EXT()` が書くのと同じく、数字の後に `n` を付けて書かれます。自分のコードが `JSON_EXT()` を呼び出さない場合も同じです。
* **生成されたコードには独自のドキュメントがあります。** 各 Value Pack のドキュメントコメントには、pack とそのフィールドの名前を使ったこれらの呼び出しが、そのままコピーできる形で並んでいます。pack の作成、読み取り、書き込みの方法、JSON の取得方法、存在しない pack の形式を示しています。

> [!NOTE]
> ジェネレーターは、古いアクセサー `Pack.field__.Val.get( pack )`（Java）と `Pack.field__.get( pack )`（TypeScript）をもう生成しません。ヘルパー `Pack.field__` は、フィールドの定数 `MIN`、`MAX`、`NULL` だけを保持します。

<a id="a-value-pack-that-may-be-absent"></a>
#### 存在しないことがある Value Pack

null 許容の Value Pack 型のフィールドには、「pack なし」を表す値が必要です。ジェネレーターはキャリアの範囲外のコード値を 1 つ選び、`NULL` として出力します：

* **C#**：入れ子の構造体 `Pack.Nullable` がキャリア（`value`）を保持し、pack（`Value`）に変換します。`hasValue`、`to_null()`、定数 `NULL` を持ちます。
* **Java**：アノテーション `@Pack.Nullable` が、pack を保持しないことがあるプリミティブ型に付きます。そのグループ `Pack.Nullable.value` は `set( pack )`、`to_null()`、`hasValue( maybe )`、`get( maybe )` を持ちます。定数 `Pack.Nullable.NULL` はこのグループの隣にあります。null 許容の形式では、pack より広いプリミティブ型が必要になることがあります。たとえば、`int` に入る 32 ビットの pack は、null 許容の場合は `long` になり、`NULL = 0x1_0000_0000L` です。
* **TypeScript**：リテラル型の番兵値です。上記の TypeScript の段落で説明したとおりです。

<a id="the-layout-of-a-pack-on-the-wire"></a>
### ワイヤー上の pack のレイアウト

ワイヤー上で、pack は次のもので構成されます：

1. ワイヤー ID（[番号テーブル](#numbers-tables)を参照してください）
2. ヘッダーフィールド（ある場合。[pack から pack を組み立てる](#building-packs-from-packs)を参照してください）
3. フィールド（1 つずつ順に）

別の pack のフィールドである pack は、ワイヤー ID なしでその場所に書き込まれます。pack の前に長さは置かれません。受信側の生成されたコードが、次に何が来るかを知っているためです。フィールドには番号もタグもありません。このため、受信側はフィールドをその位置だけで識別します。

ジェネレーターはフィールドをグループごとに書き込みます。各グループの中で、フィールドは記述の順序を保ちます：

| グループ                            | フィールド                                                                            | 書き込み方                                                                                                                                                                             |
|:---------------------------------|:----------------------------------------------------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 1. 固定幅のプリミティブ型        | ビットフィールドではない、null 非許容の数値と `char`                          | そのバイト（リトルエンディアン）                                                                                                                                                             |
| 2. ビットフィールド                    | `bool`、小さい `[MinMax]` 範囲、小さい列挙型、およびそれらの null 許容形式           | まとめてパックし、下位ビットから詰め、バイト単位に切り上げる                                                                                                                          |
| 3. varint フィールド                 | `[A]`、`[V]`、`[X]` のフィールド                                                        | それぞれ 1 つの varint。<br>pack にビットフィールドがあるか、varint フィールドが 4 つより多い場合、varint の長さビットはビットフィールドのバイトに続けて書かれ、その後にペイロードバイトが続く（[varint の書き込み方](#how-a-varint-is-written)を参照してください） |
| 4. null 許容フィールドと参照フィールド | 文字列、pack 型のフィールド、コレクション、null がコード値で表されない null 許容フィールド | 8 つごとにその前に null ビットの 1 バイト、次に存在する各フィールド                                                                                                                |
| 5. コンジット                      | `Stream` と `File` のフィールド                                                        | 他のすべての後                                                                                                                                                                  |

グループ 1 ～ 3 は、単一のプリミティブ型フィールドを保持します。つまり、数値、ブール値、文字、列挙型、フィールドである Value Pack です。プリミティブ型フィールドだけを持つ pack では、AdHoc は固定幅のフィールドを幅の広い順に書き込み、同じ幅のフィールドは宣言の順序を保ちます。他の pack から pack を作る場合は、その pack 自身のフィールドが最初に来ます。継承されたフィールドと挿入されたフィールドは、その後に [pack から pack を組み立てる](#building-packs-from-packs)で説明する順序で続きます。

例：

```csharp
class Reading
{
    string?                 label;     // グループ 4：null ビット、次に varint の個数 + 文字
    ushort                  sensor;    // グループ 1：2 バイト
    [MinMax(-11, 75)] short celsius;   // グループ 2：87 個の値、7 ビット
    bool                    alarm;     // グループ 2：1 ビット
    [X(2_000, 20_000)] int  pressure;  // グループ 3：ZigZag(value - 20 000)、ビットフィールドの中に長さビット、次にそのバイト
    uint?                   sequence;  // グループ 4：null ビット、次に 4 バイト
    [D(16)] ushort[,]       samples;   // グループ 4：null ビット、次に 1 バイトの長さと項目ごとに 2 バイト
}
```

次の値を考えます：

- `label = "ok"`、`sensor = 513`、`celsius = 20`、`alarm = true`、`pressure = 20 001`
- `sequence` は存在しない
- `samples = [1, 2]`

この場合、ワイヤー ID の後のバイトは次のとおりです：

| バイト            | フィールド                   | 理由                                                                                        |
|:-----------------|:------------------------|:-------------------------------------------------------------------------------------------|
| `01 02`          | `sensor`                | 513 = 0x0201、リトルエンディアン                                                                |
| `9F`             | `celsius`、`alarm`      | celsius のコード値 20 - (-11) = 31 がビット 0-6、alarm がビット 7                                   |
| `00`             | `pressure` の長さ  | ビットフィールドが 2 バイト目に続く：pressure の長さビットは 0 なので、ペイロードバイトが 1 つ続く |
| `02`             | `pressure` のペイロード | 20 001 - 20 000 = 1、ZigZag(1) = 2                                                         |
| `05`             | null ビット               | label は存在する（ビット 0）、sequence は存在しない（ビット 1）、samples は存在する（ビット 2）                    |
| `02 6F 6B`       | `label`                 | 2 コード単位、次に `o` と `k`                                                             |
| `02 01 00 02 00` | `samples`               | 1 バイトの長さ 2（最大値は 16）、次に 2 つの `ushort`                               |

この pack は 14 バイトを使い、`sequence` のコストは null ビットだけです。`celsius` と `alarm` の 8 ビットが 1 つ目のビットフィールドのバイトを埋めるため、`pressure` の長さビットは 2 つ目のバイトから始まります。`celsius` が 6 ビットだけを使うなら、3 つのフィールドすべてが 1 バイトを共有します。

![宣言どおりの Reading pack をフィールドごとに示し、その下に変換後のバイトを示しています。最初はワイヤー ID です。次に sensor がリトルエンディアンの 2 バイトにあり、celsius と alarm が 1 つのビットフィールドのバイトにあります。2 つ目のビットフィールドのバイトが pressure の長さビットを保持し、次のバイトが pressure の 1 つのペイロードバイトです。次に null ビットのバイトが label、sequence、samples のビットを保持します。最後に label と samples が来ます。矢印は宣言された各フィールドからその位置へ向かい、グループの順序を示します。固定幅のフィールドが最初で、次に varint の長さビットを含むビットフィールド、次に varint のペイロードです。null 許容フィールドと参照フィールドが最後です。各グループは宣言の順序を保ちます。コンジットは他のすべてのフィールドの後に来ます。](docs/img/dev-07-pack-wire-layout.ja-JP.svg)

<a id="why-reordering-fields-changes-the-protocol"></a>
#### フィールドの並べ替えがプロトコルを変える理由

フィールドには番号がありません。このため、フィールドの順序は、型と同じくワイヤー形式の一部です。

ワイヤー上で、各フィールドは上の表の 5 つのグループのいずれかに入ります。ジェネレーターはフィールドをそのグループの外へ移動することはありません。プリミティブ型フィールドだけを持つ pack では、フィールドを幅の順にも並べます。ジェネレーターはフィールドを名前で並べ替えることはありません。同じグループで同じ幅のフィールドは記述の順序を保ち、これはプリミティブ型フィールドにも当てはまります。これには 2 つの結果があります：

* **同じグループの 2 つのフィールドの位置を入れ替えると、ワイヤー上の pack は別のものになります。** たとえば、AdHoc 自身のプロトコルの `Login` pack で `ulong uuid_hi;` と `ulong uuid_lo;` を入れ替えます。すると、ホストは 2 つの半分を誤った位置で読み取ります。その pack を送信または受信するすべてのホストを、同時に生成し直してデプロイし直す必要があります。
* **フィールドが別のグループのフィールドを越えて移動しても、何も変わりません。** 文字列を越えて移動したプリミティブ型フィールドは、そのグループの同じ位置にとどまります。

```csharp
class Span { int from; int to; }       // デプロイ済みの形
class Span { int to; int from; }       // ✗ 同じグループの 2 つのフィールドを入れ替えた：古い行からビルドされたホストは `to` を `from` として読み取る

class Note { string? text; int id; }   // デプロイ済みの形
class Note { int id; string? text; }   // ✓ id はグループ 1、text はグループ 4 のまま：同じバイト
```

宣言全体（pack、ホスト、接続）を移動しても、やはり何も変わりません。AdHoc はこれらを位置ではなく番号で識別するためです（[番号テーブル](#numbers-tables)を参照してください）。しかし、pack のフィールドを名前で並べ替えたり、意味でグループにまとめたりすると、プロトコルが変わります。

[プロトコルの進化](#evolving-a-protocol)では、次のトピックを説明しています：

- どの編集がワイヤーを変えるか
- プロトコルの新しい世代をどのように始めるか
- 編集が影響する各ホストを示す `.cs~` レポート

---

<a id="building-packs-from-packs"></a>
## pack から pack を組み立てる

*モデル：プロジェクト → ホスト → 接続 → Actor → 状態 → 分岐 → **pack → フィールド** → ワイヤー上のバイト*

pack は、すべてのフィールドを自分で宣言する必要はありません。他の pack からフィールドを取り込み、その一部を取り除くことができます。また、プロジェクトは 1 つの宣言で多くの pack にフィールドを追加できます。これらのフィールドには 2 種類あり、それぞれ別の場所に入ります：

- **ペイロードフィールド**は pack の一部になります。これらは生成された pack クラスに含まれ、クラス本体で宣言したフィールドと同じように、pack のペイロードに入って送られます。次の方法で取得します：
  - C# の継承または `_<(...)>` で継承する
  - XML ディレクティブ（`<see cref="..."/>+` と `-`）でインポートまたは削除する
  - `FieldsInjectInto` テンプレートで pack のセット全体に挿入する
- **ヘッダーフィールド**は `HeaderFor` で宣言するプロトコルのメタデータで、pack クラスの一部ではありません。接続はこれらをワイヤー ID とペイロードの間で送信しますが、それは pack を単独で送信する場合だけです。

この章の前半はペイロードフィールドについてです。つまり、AdHocAgent が pack のフィールドリストをどのように、どの順序で作るかを説明します。後半は pack のヘッダーについてです。

<a id="how-a-packs-field-list-is-assembled"></a>
### pack のフィールドリストの組み立て方

AdHocAgent は、各 pack のフィールドリストを 4 つのステップで、常に同じ順序で作ります。各ステップには 2 つの規則が適用されます。

**名前の占有。** ある名前を持つ最初のフィールドが、その名前を占有します。後のステップで同じ名前のフィールドが来た場合、AdHocAgent はその型にかかわらず、そのフィールドをスキップします。唯一の例外はフィールドの挿入です。挿入されたフィールドは、すでにあるフィールドを置き換えます。

**コピーではなく共有フィールド。** インポートしたフィールドや継承したフィールドはコピーではありません。取り込み元の pack と同じフィールド定義です。フィールドが定義されている場所は取り込み元の pack だけです。このため、そこから組み立てたすべての pack が、その変更に従います：

- 取り込み元でフィールドの型、属性、ドキュメントを変更すると、そのフィールドを取り込んだすべての pack も変わります。
- IDE のリファクタリングツールでフィールドの名前を変更すると、IDE はそのフィールドを指す `cref` の名前も変更します。

| ステップ | 取り込み元                                                                                          | 名前がすでにリストにあるフィールド |
|------|-------------------------------------------------------------------------------------------------|-------------------------------------------|
| 1    | **ネイティブフィールド**：クラス本体で宣言されたフィールド                                        | -（最初に来る）                       |
| 2    | **フィールドの挿入**：対象セットにその pack を含む各 `FieldsInjectInto` テンプレート        | 挿入されたフィールドがそれを**置き換える**        |
| 3    | pack のドキュメントコメント内の **XML ディレクティブ**（上から下へ）：`+` は追加、`-` は削除    | 追加時にスキップされる                     |
| 4    | **基底リスト**（左から右へ）：C# の基底クラス、次に `_<...>` の項目。`X<...>` は削除 | スキップされる                                |

![Order の例での 4 つのステップを示すパイプライン図です。ステップ 1 はネイティブフィールドで、version と note です。ステップ 2 は FieldsInjectInto で、末尾に stamp を追加し、同じ名前のフィールドがあれば置き換えます。ステップ 3 は XML の see-cref ディレクティブを上から下へ読み、プラスは追加、マイナスは削除です。Common は id を追加しますが、その version は名前が使用済みのためスキップされます。ステップ 4 は基底リストを左から右へ処理し（C# の基底クラス、次に _<(A,B)> の項目、X<C> は削除）、Tracing が trace_id を追加します。ステップ 4 の後の破線の枠は、別のプロジェクトの Modify<Pack> が後でリストを変更できることを示します。バナーは規則を示します：ある名前を持つ最初のフィールドが優先されますが、挿入されたフィールドは置き換えます。出力バーは最終リスト version、note、stamp、id、trace_id を、取り込み元ごとの色で示します。ジェネレーターはこの順序を使います。ワイヤー上では、フィールドは種類ごとのグループに分かれ、この順序は各グループの中で保たれます。](docs/img/dev-08-field-composition.ja-JP.svg)

4 つのステップの後でも、別のプロジェクトの `Modify<Pack>` がリストを変更できます。これは、再利用する pack を新しいプロジェクトに合わせるために使います（[記述の再利用](#reusing-descriptions)を参照してください）。

合成の参照は循環を作ることがあります。たとえば、pack `A` が `B` のフィールドをインポートし、`B` が `A` を継承する場合です。循環はエラーではありません。AdHocAgent はそれを見つけ、2 回目のパスで pack を解決します。

<a id="importing-and-removing-fields-with-xml-directives"></a>
### XML ディレクティブによるフィールドのインポートと削除

**XML ディレクティブ**は、pack の直上のドキュメントコメントにある `<see cref="..."/>` 要素で、`/>` の直後に記号が付いたものです：

- `+` は追加します。
- `-` は削除します。

記号のない参照、または記号の前に空白がある参照は、通常の参照です。これはドキュメントであり、フィールドを変更しません。生成されるドキュメントも、記号を同じように読み取ります（下の警告を参照してください）。ディレクティブはステップ 3 で、ネイティブフィールドと挿入されたフィールドの後、基底リストの前に実行されます。

| ディレクティブ                                    | 効果                                                           |
|----------------------------------------------|------------------------------------------------------------------|
| `/// <see cref="Pack.field"/>+`              | このフィールドを追加する（名前が使用済みでない場合）                        |
| `/// <see cref="Pack"/>+`                    | `Pack` のすべてのフィールドと定数を追加する（それぞれ名前が使用済みでない場合） |
| `/// <see cref="Pack.field"/>-`              | このフィールドを削除する（その時点でリストにある場合）            |
| `/// <see cref="Pack"/>-`                    | その時点でリストにある `Pack` のすべてのフィールドを削除する    |

ディレクティブは上から下へ実行され、名前が最初に現れたものが優先されます。AdHocAgent は同じ行の記号より後のテキストを無視します。このため、`/// <see cref="Player.id"/>+ // the key` は正しい書き方です。

典型的な使い方は、大きな pack の一部のフィールドを運ぶ、小さな更新用 pack です：

```csharp
class Player
{
    /// <summary>一意の ID</summary>
    public int id;

    /// <summary>現在のゲームスコア</summary>
    public int score;

    /// <see cref="Player.id"/>+
    /// <see cref="Player.score"/>+
    class Update_score { }
}
```

生成される `Update_score` は `{ int id; int score; }` で、両方のフィールドがそのドキュメントも一緒に持ってきます。次に、IDE で `score` の名前を `experience` に変更し、その型を `long` に変更します：

```csharp
class Player
{
    public int  id;
    public long experience;

    /// <see cref="Player.id"/>+
    /// <see cref="Player.experience"/>+
    class Update_score { }
}
```

`Update_score` 自体は変更していませんが、IDE がその `cref` の名前を変更し、`cref` が指すフィールドは今は `long` です。生成される `Update_score` は `{ int id; long experience; }` になります。

<a id="--removes-a-field-that-is-already-in-the-list"></a>
#### `-` はすでにリストにあるフィールドを削除する

`-` は名前をブロックしません。名前を指定したフィールド定義を削除しますが、それはディレクティブの実行時にリストにそのフィールドがある場合だけです。これには 3 つの結果があります：

- `-` は、そのフィールドを持ち込んだ `+` の**後に**置きます。その上にある `-` は何も削除せず、その後で `+` がフィールドを追加します。
- `-` は基底リストのフィールドを締め出すことはできません。基底リストのフィールドは、すべての XML ディレクティブの後のステップ 4 で来るためです。継承したフィールドを削除するには、基底リストで `X<...>` を使います。または、継承せずに、必要なフィールドだけを `+` でインポートします。
- `-` は、名前を指定したフィールドだけを同一性に基づいて削除します。別の pack から来た同じ名前のフィールドは残ります。

フィールドを削除してから、別の pack から同じ名前のフィールドをインポートできます。この場合、新しいフィールドが古いフィールドを置き換えます：

```csharp
class Common
{
    public int    id;
    public int    version;
    public string debug_tag;
}

class WideId
{
    public long id;
}

/// <see cref="Common"/>+
/// <see cref="Common.id"/>-
/// <see cref="WideId.id"/>+
class Ticket { }               // { int version; string debug_tag; long id; }
```

`-` の行は、`Common` のすべてのフィールドが入った後で `Common.id` を削除します。これで名前が `WideId.id` のために空き、`WideId.id` はリストの末尾に入ります。

行の順序が結果を決め、`-` が基底リストに届くことはありません：

```csharp
/// <see cref="Common.debug_tag"/>-    // ✗ 最初に実行される：まだ削除するものがない
/// <see cref="Common"/>+              //   次に debug_tag が残りと一緒に入る
class TicketWrong { }                  // { id, version, debug_tag }

/// <see cref="Common"/>+
/// <see cref="Common.debug_tag"/>-    // ✓ 上の行が持ち込んだものを削除する
class TicketRight { }                  // { id, version }

class Tracing { long trace_id; long span_id; }

/// <see cref="Tracing.span_id"/>-     // ✗ 何も削除しない：span_id は後で基底リストから来る
class JobWrong : Tracing { }           // { trace_id, span_id }

/// <see cref="Tracing.trace_id"/>+    // ✓ 継承する代わりに、必要なフィールドだけをインポートする
class JobRight { }                     // { trace_id }
```

<details>
<summary>ディレクティブのよくある 3 つのパターン</summary>

これらのパターンでは、上の `Common` と、もう 1 つの取り込み元 pack を使います：

```csharp
class SessionInfo
{
    public string token;
    public long   expires;
}

// ネイティブフィールドが優先される：型が異なっても、Common.version はスキップされる。
/// <see cref="Common"/>+
class Release
{
    public string version;     // { string version; int id; string debug_tag; }
}

// pack をインポートし、そのフィールドの 1 つを取り除き、別の pack をインポートする。
/// <see cref="Common"/>+
/// <see cref="Common.debug_tag"/>-
/// <see cref="SessionInfo"/>+
class LoginPacket { }          // { int id; int version; string token; long expires; }

// インポートしたフィールドの型を変える：ネイティブに宣言する。
/// <see cref="Common"/>+
class BigIdPacket
{
    public long id;            // { long id; int version; string debug_tag; }
}
```

`BigIdPacket` では、`<see cref="Common.id"/>-` は何も変えません。ネイティブの `long id` が名前を占有し、`Common.id` は決してリストに入らないためです。

</details>

> [!WARNING]
> 記号は `/>` の直後に置きます。空白があると、`<see cref="Common.id"/> -` は通常の参照になり、何も削除しません。
>
> ```csharp
> /// <see cref="Common.id"/> -    // ✗ 通常の参照：Common.id は残る
> /// <see cref="Common.id"/>-     // ✓ Common.id を削除する
> ```
>
> ディレクティブがホストまたは接続を指定すると、実行は「The pack … (…) takes …, which is neither a pack, nor a field, nor a constant: a pack takes or removes only those.」で停止します。生成されるドキュメントでディレクティブと通常の参照がどのように表示されるかについては、[pack](#packs) を参照してください。

<a id="inheriting-fields-c-inheritance-and-_"></a>
### フィールドの継承：C# の継承と `_<(...)>`

継承は、ステップ 4 で別の pack のすべてのフィールドを取り込みます。多くの pack に同じフィールドのグループを与える、最も短い方法です。

C# の基底クラスでは、単一継承ができます：

```csharp
class Root                     // 共有フィールド：Root 自体を送信する分岐はない
{
    long id;
    long hash;
    long order;
}

/// <see cref='InCS'/>
struct BackendServer : Host
{
    public class ReplyInts : Root
    {
        [D(300)] int[] reply;
    }
}
```

`ReplyInts` のフィールドリストは `{ reply, id, hash, order }` です。基底リストはステップ 4 なので、ネイティブフィールドが先に来て、基底のフィールドはその後に来ます。

> [!NOTE]
> 継承されたフィールドは、pack 自身のフィールドの後に来ます。AdHoc 自体のプロトコルがその例です：`class Constants : Entity { [MinMax(0, 0xFFFF - 1)] ushort? parent; [D(65_000)] int[,] constants; }` と `class Entity { string name; max_65_000_chars doc; string inline_doc; }` からは、`parent, constants, name, doc, inline_doc` の順にフィールドが生成されます。

フィールドの取り込み元が複数ある場合は、pack のタプルを持つ Meta インターフェイス `_<...>` を追加します。C# の基底クラスがある場合は、それが最初に来ます：

```csharp
class Tracing  { long trace_id; long span_id; }
class Audit    { long user_id;  long stamp; }
class Envelope { long stamp;    int  hops; }

class Transfer : Tracing, _<(Audit, Envelope)>
{
    long amount;
}
// { amount, trace_id, span_id, user_id, stamp, hops }  - stamp は Audit のもの：最も左の取り込み元が優先される
```

基底リストは左から右へ処理されます。このため、複数の取り込み元が同じ名前を定義すると、最も左の取り込み元が優先されます。この例では、`Envelope.stamp` はスキップされます。

基底リスト内の `X<...>` は、指定した pack のフィールドのうち、その時点でリストにあるものをすべて削除します。継承されたフィールドはコピーされずに共有されるため、`X<...>` は階層をまたいで機能します：

```csharp
class TransferLite : Transfer, X<Tracing> { }      // { amount, user_id, stamp, hops }
```

`TransferLite` は、`Transfer` を通して `trace_id` と `span_id` を継承します。これらは `Tracing` と同じフィールドなので、`X<Tracing>` はこれらを削除します。

継承された名前を持つネイティブフィールドは、継承されたフィールドを置き換えます。AdHoc 自体のプロトコルは、この方法で基底 pack の座標を再度宣言しています：`class View : XY { int x; int y; int w; int h; ... }`。

**ジェネレーターが生成するもの。** 派生 pack の生成された型は、合成されたすべてのフィールドを持ちます。自分のコードは、それらをネイティブフィールドと同じように読み書きします。C# の基底クラスも、派生 pack に付随します。派生 pack を送信または受信する各ホストの生成されたコードには、基底クラスが含まれます。基底クラスは通常の pack なので、分岐はそれを単独で送信することもできます。`_<...>` 内の pack はフィールドの取り込み元にすぎず、このようには派生 pack に付随しません。たとえば、上記の `Transfer` を扱うホストのコードには pack `Tracing` も含まれますが、`Audit` と `Envelope` は含まれません。

<a id="the-final-field-order-of-a-composed-pack"></a>
### 合成された pack の最終的なフィールド順序

フィールドの順序はワイヤー形式の一部です（[値がバイトになるしくみ](#how-values-become-bytes)を参照してください）。このため、合成された各フィールドの位置は重要です。順序は次の 4 つのステップに従います：

1. ネイティブフィールド（ただし、インジェクターが置き換えたフィールドを除く）
2. 挿入されたフィールド（宣言の順序：インジェクターの順序と、各インジェクター内のフィールドの順序）
3. XML ディレクティブが追加するフィールド（上から下へ）
4. 基底リストのフィールド（左から右へ）

インジェクターがネイティブフィールドと同じ名前のフィールドを宣言すると、挿入されたフィールドがネイティブフィールドを置き換えます。そのフィールドは、挿入されたフィールドの中に、インジェクターの順序で入ります。同じように、ヘッダーモディファイアーが置き換えたフィールドは、ほかのヘッダーフィールドの後に、モディファイアーの順序で入ります。次の例は、すべてのステップを示します：

```csharp
class Tracing { long trace_id; }
class Common  { int id; int version; }

class Stamp : FieldsInjectInto<Order>
{
    long stamp;
}

/// <see cref="Common"/>+
class Order : Tracing
{
    int    version;
    string note;
}
// Order: { version, note, stamp, id, trace_id }
```

`version` と `note` はネイティブフィールドで、`stamp` は挿入されたフィールドです。`Common` は `id` を追加しますが、`version` はその名前が使用済みなのでスキップします。次に、`Tracing` が `trace_id` を追加します。`Stamp` が `long stamp;` の後に `int version;` も宣言すると、挿入された `version` がネイティブフィールドを置き換えます。このフィールドは、挿入されたフィールドの中で `note` と `stamp` の後に入ります：`{ note, stamp, version, id, trace_id }`。

ジェネレーターは、このリストを使います。ワイヤー上では、ジェネレーターはフィールドを種類ごとのグループに分けますが、各グループの中ではこの順序が保たれます（[値がバイトになるしくみ](#how-values-become-bytes)を参照してください）。その結果、次のいずれかを行うと、プロトコルが変わります：

- ディレクティブを移動する
- 基底リストの順序を変える
- インジェクターを追加する

<a id="field-injection-fieldsinjectinto"></a>
### フィールドの挿入：`FieldsInjectInto`

**フィールドインジェクター**は、`FieldsInjectInto<PackSet>` を実装するクラスです。これはテンプレートです：AdHocAgent はそのフィールドを `PackSet` 内の各データ pack に追加し、インジェクター自体は pack ではありません。ファミリーのすべての pack がペイロードに持つ必要があるフィールド（たとえば、リクエスト ID やイベントのコード値）に使います。

```csharp
class CommonFields : FieldsInjectInto<_<(MyProject, X<Point2d>)>>
{
    string name;
    int    length;
}

class Point2d { float X; float Y; }
class Point3d { float X; float Y; float Z; }
```

ターゲットセットは、`MyProject` のホストの外にあるすべてのデータ pack から `Point2d` を除いたものです。`Point2d` は `{ X, Y }` のままです。AdHocAgent は挿入されたフィールドをネイティブフィールドの後の**末尾**に追加するため、`Point3d` は `{ X, Y, Z, name, length }` になります。

`PackSet` は [Pack Set](#pack-sets) の式です。次の項目のいずれか、またはそれらのタプルを指定できます：

- pack
- Named Pack Set
- プロジェクト、ホスト、または pack のスコープ（`@` の有無は問わない）
- `_<...>` または `X<...>`
- フィルターテンプレート

タプルは `_<...>` ラッパーなしで機能します。実際の記述では、次のインジェクターがプロジェクト `Headers` の各 pack に varint フィールドを追加します：

```csharp
class CommonPayloadFields : FieldsInjectInto<Headers>
{
    [X] short event_code;
}
```

挿入されたフィールドは通常のペイロードフィールドなので、すべてのフィールド型と属性を使用できます（この例では `[X]`）。後述のヘッダーフィールドには、はるかに厳しい規則があります。

**ターゲットになる pack。** 挿入は、セット内の各データ pack に届きます。これには、Value Pack と、ほかの pack のフィールド型としてだけ使われる pack も含まれます。たとえば、Value Pack `StatusFlags` も `event_code` を受け取ります。次のエンティティは、ターゲットになりません：列挙型、定数セット、typedef、`DateTimeDef`、`TimeSpanDef`、`Duration` の定義、ヘッダー、ヘッダーモディファイアー、ほかのインジェクター。

**名前の衝突。** 挿入される名前のフィールドがターゲットにすでにある場合は、インジェクターの定義（型、属性、ドキュメント）がそのフィールドを置き換えます。このフィールドは、挿入されたフィールドの中で、残りのネイティブフィールドの後に入ります。挿入は XML ディレクティブと基底リストより前に実行されます（ステップ 2）。このため、挿入された名前はそれらよりも優先されます。

**規則**

| 規則                       | 結果                                                                                                                                                                       |
|----------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| インジェクターは pack ではない | ワイヤー ID も、生成されたクラスもありません。<br>分岐がそれをペイロードとして指定すると、実行が停止します：「...: ... is a FieldsInjectInto template, not a pack: it cannot be sent by itself. Send a pack with a field of this type.」 |
| インジェクター自身のフィールド | AdHocAgent は、本体で宣言されたフィールドだけを挿入します。<br>基底リストとドキュメントコメント内の `<see cref>` 参照は、ターゲットセットを変えますが、フィールドは変えません。 |

**落とし穴**

- インジェクターは、各ターゲットのワイヤー形式を変えます。これには、入れ子のサブ pack と、どの分岐も直接送信しない Value Pack も含まれます。
- `@` のないプロジェクトスコープはホストの外にある pack だけを含むため、`FieldsInjectInto<MyProject>` はホスト内で宣言された pack に届きません。それらに届かせるには、`FieldsInjectInto<@MyProject>` と書きます（[Pack Set](#pack-sets) を参照してください）。

  ```csharp
  class RequestId : FieldsInjectInto<MyProject>  { long request_id; }  // ✗ ホスト内の pack は request_id を受け取らない
  class RequestId : FieldsInjectInto<@MyProject> { long request_id; }  // ✓ プロジェクトのすべての pack
  ```

<a id="pack-headers-headerfor"></a>
### pack ヘッダー：`HeaderFor`

**pack ヘッダー**は、プロトコルのメタデータ（たとえば、ルーティングデータ、シーケンス番号、セッション ID、タイムスタンプ）を持つフィールドのグループです。ヘッダーは pack のペイロードの前に付いて送られますが、pack の一部ではありません。ヘッダーは、pack のセットに対して 1 回だけ宣言します。接続はヘッダーフィールドをワイヤー ID の後、ペイロードの前に送信します。このため、自分のコードは、ペイロードが解析される前にヘッダーフィールドを読み取れます。

ヘッダーは pack ではなく、接続に属します。生成された pack クラスにはヘッダーフィールドがありません。同じ pack オブジェクトを、異なるヘッダー値で送信できます。

<a id="declaring-a-header-and-where-its-declaration-sits"></a>
#### ヘッダーの宣言と宣言の位置

ヘッダーを宣言するには、`HeaderFor<PackSet>` を実装するクラスを作成し、その本体にヘッダーフィールドを置きます。`PackSet` は [Pack Set](#pack-sets) の式です。その結果、ヘッダーは 1 つの pack、タプル、`@` 付きの再帰スコープ、Named Pack Set、またはフィルターテンプレートをターゲットにできます。`X<...>` による除外も使用できます。

**ヘッダークラスを宣言する場所が、そのスコープを決めます**。つまり、ヘッダーが載る送信を決めます：

| 宣言する場所            | ヘッダーがターゲット pack に載る範囲                           |
|-------------------------|---------------------------------------------------------------|
| プロジェクトの直下      | 両方向、その pack を運ぶすべての接続上                         |
| ホスト `H` の内部       | `H` **へ**向かう方向だけ：`H` が受信側の場合                   |
| 接続の内部              | 両方向、その接続上だけ                                         |

ホストスコープのヘッダーは、そのホストが受信する pack の前に何を期待するかを記述します。たとえば、`NodeA` で宣言されたヘッダーは、`NodeB` が `NodeA` へ送信する pack に載りますが、`NodeA` が送信する pack には載りません。接続本体には、`HeaderFor` ヘッダー以外のクラスは置けません（[接続](#connections)を参照してください）。

<a id="header-fields-and-their-bits"></a>
#### ヘッダーフィールドとそのビット

ヘッダーのフィールドはビットに詰められ、そのビットは変更なしでワイヤーに載ります。各フィールドは、値の範囲に必要な幅のスロットを使います：`[MinMax(1, 24)] byte` は 5 ビット、`[MinMax(1_000_000, 1_080_000)] int` は 17 ビットを使います。

値がスロットに収まる場合、スロットは値をそのまま保持します。収まらない場合（負の最小値、またはスロットより幅の広い生の最大値）、スロットは `value - min` を保持します。これは[値の層](#value-layers-ext-int-iot)の規則に従います：AdHoc は、利点がある場合にだけオフセットを使います。この規則はすべての言語で同じなので、ある言語が書き込んだヘッダーは、ほかのすべての言語で同じように読み取れます。ヘッダーのアクセサーは、宣言された値を受け取り、宣言された値を返します。

<a id="several-headers-on-one-pack"></a>
#### 1 つの pack に複数のヘッダー

ヘッダーは互いを上書きしません：ヘッダーのスコープが送信に一致し、そのターゲットセットに pack が含まれていれば、ヘッダーは送られます。各ヘッダーは、それぞれ独立したフィールドのグループとして送られます。その結果、同じ pack に付くプロジェクトのヘッダー、ホストのヘッダー、接続のヘッダーは、すべて一緒に送られます。

<details>
<summary>例のプロジェクトの記述</summary>

次の記述は、3 つのスコープすべてでヘッダーを宣言します：

```csharp
using org.unirail.Meta;

namespace com.company.demo
{
    public interface Headers
    {
        class max_100_chars_string
        {
            [D(+100)] string TYPEDEF;
        }

        // プロジェクトスコープ：ホストの外にあるプロジェクトのすべての pack（ServerStatus を除く）。
        class ProjectScopeHeader : HeaderFor<(Headers, X<ServerStatus>)>
        {
            public ulong timestamp;
            public uint  session_id;
        }

        // プロジェクトスコープ：PlayerAction に入れ子の pack（PlayerAction 自体は含まない）から ChatMessage を除いたもの。
        class RecursiveHeader : HeaderFor<(@PlayerAction, X<PlayerAction.GameStateUpdate.ChatMessage>)>
        {
            public uint transaction_id;
        }

        class Notice           { max_100_chars_string text; }
        class TeamCoordination { public uint team_id; }
        class PlayerEvent      { public byte event_type; }
        class ServerStatus     { public uint uptime; }

        class PlayerAction
        {
            public byte action_type;

            public class GameStateUpdate
            {
                public ushort state_id;

                public class ChatMessage
                {
                    public ulong timestamp;

                    public class AuthRequest
                    {
                        [D(32)] byte[] auth_token;
                    }
                }
            }
        }

        /// <see cref = 'InCS'/>
        struct NodeA : Host
        {
            // ホストスコープ：これらの pack が NodeA へ送信されるとき。
            class NodeAHeader : HeaderFor<(PlayerEvent, Notice)>
            {
                public          uint host_specific_id;
                [MinMax(0, 31)] byte flags;            // 5 ビット
            }
        }

        /// <see cref = 'InJAVA'/>
        struct NodeB : Host
        {
            // ホストスコープ：PlayerEvent が NodeB へ送信されるとき。
            class NodeBHeader : HeaderFor<PlayerEvent>
            {
                public uint sequence_id;
                bool        is_urgent;
            }
        }

        interface CommunicationChannel : Connects<NodeA, NodeB>
        {
            // 接続スコープ：両方向、この接続上だけ。
            class ChannelScopeHeader : HeaderFor<(TeamCoordination, Notice)>
            {
                public uint   sequence_num;
                public ushort priority;
                bool          flag_bit;
            }

            interface Actor2 : Actor
            {
                [_____lr_____<@Headers>]       // どちらの側もプロジェクトのすべての pack を送信できる
                struct Start { }
            }
        }
    }
}
```

</details>

両ホストの生成されたコードは、各 pack に次のヘッダーを正確に付けます：

| pack                             | NodeA → NodeB                          | NodeB → NodeA                                       |
|----------------------------------|----------------------------------------|-----------------------------------------------------|
| `Notice`                         | ProjectScopeHeader, ChannelScopeHeader | ProjectScopeHeader, NodeAHeader, ChannelScopeHeader |
| `PlayerEvent`                    | ProjectScopeHeader, NodeBHeader        | ProjectScopeHeader, NodeAHeader                     |
| `TeamCoordination`               | ProjectScopeHeader, ChannelScopeHeader | ProjectScopeHeader, ChannelScopeHeader              |
| `PlayerAction`                   | ProjectScopeHeader                     | ProjectScopeHeader                                  |
| `PlayerAction.GameStateUpdate`   | ProjectScopeHeader, RecursiveHeader    | ProjectScopeHeader, RecursiveHeader                 |
| `...GameStateUpdate.ChatMessage` | ProjectScopeHeader                     | ProjectScopeHeader                                  |
| `...ChatMessage.AuthRequest`     | ProjectScopeHeader, RecursiveHeader    | ProjectScopeHeader, RecursiveHeader                 |
| `ServerStatus`                   | なし                                   | なし                                                |

表と宣言を比べます：

- `ProjectScopeHeader` は、`ServerStatus` を除くすべての pack に付きます。
- `RecursiveHeader` は `PlayerAction` 自体には付きません。`@PlayerAction` は、`PlayerAction` に入れ子の pack を選択しますが、外側の pack は選択しないためです。
- `RecursiveHeader` は `ChatMessage` にも付きません。`X<...>` がその pack を削除するためです。ただし、`ChatMessage` の中に入れ子の `AuthRequest` には付きます。`X<ChatMessage>` は `ChatMessage` 自体だけを削除するためです。
- `NodeAHeader` は `NodeA` へだけ送られ、`NodeBHeader` は `NodeB` へだけ送られます。
- `NodeA` へ送信される `Notice` には、3 つのヘッダーが重なります。

![プロジェクト Headers、ホスト NodeA、ホスト NodeB、接続 CommunicationChannel を表す入れ子のボックス。各ボックスには、それぞれの HeaderFor クラスがあります。ホストの間には 2 本のワイヤーレーンがあります：上が NodeB へのレーン、下が NodeA へのレーンです。破線のコネクターが、各ヘッダーのレーンを示します。ProjectScopeHeader と ChannelScopeHeader は両方のレーンに載ります。NodeAHeader は NodeA へのレーンにだけ載ります。NodeBHeader は NodeB へのレーンにだけ載ります（PlayerEvent に載り、Notice には載りません）。NodeB へ送られる Notice は、ID、ProjectScopeHeader、ChannelScopeHeader、ペイロードを運びます。NodeA へ送られる Notice は、ID、ProjectScopeHeader、NodeAHeader、ChannelScopeHeader、ペイロードを運びます：3 つのヘッダーグループが重なります。凡例には、一致する各ヘッダーが送られ、どのヘッダーもほかのヘッダーを上書きしないと書かれています。](docs/img/dev-08-header-scopes.ja-JP.svg)

<a id="what-the-generator-produces-for-headers"></a>
#### ジェネレーターがヘッダーに対して生成するもの

ヘッダーは接続の中にあるため、生成された pack クラスにはヘッダーフィールドがありません：

- `Connection.Transmitter.Header` と `Connection.Receiver.Header` は、その方向に送られる可能性がある各ヘッダーに対して、入れ子のインターフェイスを 1 つずつ持ちます。各入れ子のインターフェイスには、フィールドごとにゲッターメソッドとセッターメソッドがあります。各ヘッダーには `getXxxHeader()` メソッドもあり、現在の pack にそのヘッダーが付いていない場合は `null` を返します。ヘッダーフィールドの行末コメントは、そのアクセサーに付きます。
- `send` メソッドは、その方向で pack が運ぶ各ヘッダーの値をパラメーターとして受け取ります。値はヘッダーごとに並び、接続の引数の前に来ます。
- 受信ハンドラーは、pack の後に、pack が運ぶヘッダーごとに 1 つのヘッダーオブジェクトを受け取ります。
- 各 Actor には、ヘッダーを受け取るフックがあります：送信側には `OnSerializing` / `OnSerialized`、受信側には `OnReceiving` / `OnReceived` があります。`OnReceiving` は、ワイヤー ID とヘッダーのビットが届いたとき、ペイロードが解析される**前**に実行されます。このため、ルーティングやセッションのフィールドを先に調べることができます。[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください。

<details>
<summary>例の NodeA の C# コード</summary>

上記の例では、`NodeA` の C# 側は次のようになります：

```csharp
// Connection.Receiver.Header（形）
public interface Header
{
    interface ChannelScopeHeader
    {
        uint   sequence_num();  void sequence_num(uint src);
        ushort priority();      void priority(ushort src);
        bool   flag_bit();      void flag_bit(bool src);
    }
    ChannelScopeHeader getChannelScopeHeader();   // 現在の pack に ChannelScopeHeader がなければ null
    // ... ProjectScopeHeader、NodeAHeader、RecursiveHeader も同じ
}
```

```csharp
// NodeB への送信：ProjectScopeHeader + ChannelScopeHeader
Actor2.Start.send(packet,
                  timestamp, sessionId,             // ProjectScopeHeader
                  sequenceNum, priority, flagBit,   // ChannelScopeHeader
                  conn);

// NodeB からの受信：3 つのヘッダー
Actor2.Start.OnReceiveD.Notice.handlers += (pack, project, nodeA, channel, conn, actor) =>
{
    ulong ts    = project.timestamp();
    byte  flags = nodeA.flags();
    uint  seq   = channel.sequence_num();
};
```

</details>

受信側では、ヘッダーオブジェクトは、接続の再利用される受信バッファーの上のビューです。値はハンドラーの中で読み取り、参照は保持しないでください。次の pack がそれらを上書きするためです。

<a id="headers-on-the-wire"></a>
#### ワイヤー上のヘッダー

単独の pack は、次の順序で送出されます：

1. ワイヤー ID
2. Actor のアドレス（複数の Actor をアドレス指定する接続上だけ）
3. ヘッダーのビット
4. ペイロード

pack に付くすべてのヘッダーのヘッダーフィールドは、グループごとに、順にビット単位で詰められます。ジェネレーターはその順序を接続ごとに決めます。これは、`send` メソッドがそれらを並べる順序と同じです。`bool` は 1 ビット、`[MinMax(0, 31)]` を持つフィールドは 5 ビットを使い、その他のプリミティブ型は全幅を使います。合計は、バイト単位に切り上げられます。pack に付いていないヘッダーは、領域を使いません。この例では、`NodeA` が受信する `Notice` は 96 + 37 + 49 = 182 ビットのヘッダーを運びます。

ほかの pack のフィールドである pack（サブ pack）は、ヘッダーを運びません：ヘッダーは pack ではなく送信に属します。pack が単独で送信され、フィールドでもある場合、その pack は単独で送信されるときにだけヘッダーを持ちます。

![2 つの行。上の行は、NodeB から NodeA へ単独で送信される Notice を示します。そのレイアウトは、ワイヤー ID と Actor のアドレス（複数の Actor をアドレス指定する接続上）で始まります。次に、ヘッダーグループがすき間なく続きます。ProjectScopeHeader は 96 ビット（timestamp 64、session_id 32）です。NodeAHeader は 37 ビット（host_specific_id 32、flags 5）です。ChannelScopeHeader は 49 ビット（sequence_num 32、priority 16、flag_bit 1）です。その後に、2 ビットのパディングとペイロードのテキストが来ます。中かっこには次のように書かれています：ヘッダーは 182 ビットで、グループごとにビット単位で詰められ、23 バイトに切り上げられ、ペイロードが解析される前に OnReceiving で使用できます。下の行は、同じ pack をほかの pack のフィールドとして示します。ペイロードだけが示され、ヘッダーグループには取り消し線が付いています：サブ pack にはヘッダーがありません。横の注記は、使用できるヘッダーフィールドの型を示します：MinMax で幅を狭くできる、単一の固定幅のプリミティブ型です。使用できないもの：null 許容、string、Binary、pack、配列、Map/Set、D、A、V、X。](docs/img/dev-08-header-wire-layout.ja-JP.svg)

<a id="which-packs-carry-headers"></a>
#### ヘッダーを運ぶ pack

ヘッダーは、分岐が送信する pack にだけ付きます。つまり、[番号テーブル](#numbers-tables)でワイヤー ID を受け取る pack です。どの分岐も送信しないターゲットにはヘッダーが付かず、そのようなターゲットを持たないヘッダーは、生成されたコードに含まれません。

ヘッダーは、送信されるあらゆる種類の pack に付きます。これには次のものが含まれます：

- Value Pack
- 空の pack（空の pack では、ワイヤー ID の後に続くのはヘッダーだけです）
- `Stream` / `File` のコンジット pack（ヘッダーはワイヤー ID の後、フレーミングの前に来ます。[ストリーム](#streams)を参照してください）

接続スコープのヘッダーは、Value Pack と空の pack に付けることができます：

```csharp
class Flags                        // Value Pack
{
    [MinMax(0, 15)] byte kind;
    bool                urgent;
}

class Nop { }                      // 空の pack

// Flags と Nop を送信する接続の内部
class Route : HeaderFor<(Flags, Nop)>
{
    [MinMax(0, 7)] byte hop;       // 3 ビット
}
```

プロジェクトには、次のヘッダーも持たせることができます：

- 1 つの pack を除外するプロジェクトのヘッダー（`HeaderFor<(MyProject, X<Telemetry>)>`）
- ホストのヘッダー
- 別の接続上のヘッダー

これらのうち複数が 1 つの送信に一致する場合は、前述のとおり重なります。

配信保証も同じしくみを使います：`Resumable<HOST, PACKS>` と `[UDP]` は、フィールドのないヘッダーを与えます。AdHocAgent はこれらのヘッダーを作成し、ほかのヘッダーと同じようにバインドします（[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) を参照してください）。

<a id="an-empty-pack-with-a-header-values-without-an-object"></a>
#### ヘッダー付きの空の pack：オブジェクトなしで値を送る

64 ビットより大きい pack は、[Value Pack](#value-packs) ではありません。たとえば、3 つの `float` 座標は 12 バイトの pack になり、具象 pack は送信ごとに 1 つのオブジェクトです。このような値を単独で送信するには、ヘッダー付きの空の pack に運ばせます。そうすると、どちらの側もオブジェクトを作成しません：

```csharp
class Position { }                              // 空の pack：ID だけが送られる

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

- 送信側：`Position` の生成された `send` は、`x`、`y`、`z` をヘッダーごとにパラメーターとして受け取ります。ほかのヘッダーと同じように、値は接続の送信キューのスロットに入ります。空の pack には、作成するオブジェクトがありません。
- 受信側：ハンドラーは `XYZ` ヘッダーを受信バッファーの上のビューとして受け取り、そこから `x()`、`y()`、`z()` を読み取ります。次の pack がビューを上書きするため、これらはハンドラーの中で読み取ります。
- ワイヤー上では、この pack は ID と、それに続く 96 ビット（12 バイト）のヘッダーです。コストは pack `{ float x, y, z; }` と同じです。

何が収まるかは、ヘッダーの規則（後述）で決まります：`[MinMax]` で幅を狭くできる、単一の null 非許容のプリミティブ型です。文字列、配列、入れ子の pack には、通常の pack が必要です。別の選択肢は、自分の構造体から読み取り、自分の構造体に書き込む抽象 pack です（[ホスト、言語、生成されたコード](#hosts-languages-generated-code)）。

<a id="rules-for-header-fields-and-names"></a>
#### ヘッダーフィールドと名前の規則

受信器は、ペイロードを知らなくてもヘッダーを読み取れる必要があります。このため、各ヘッダーフィールドのサイズは固定です。

| 規則                                                                                                                                              | 規則に違反したときの AdHocAgent の動作                                                                                                                                                                   |
|---------------------------------------------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| ヘッダーフィールドは、単一の null 非許容のプリミティブ型です：`bool`、`byte`、`sbyte`、`short`、`ushort`、`int`、`uint`、`long`、`ulong`、`float`、`double` | 「The header field \`F\` (…) of \`Path\` has a type a header cannot carry. A header field is one primitive value: not nullable, not a string, not an array or a collection.」                                                                     |
| 文字列、`Binary`、pack、配列、`Map`、`Set` のフィールドは使用できません                                                                           | 同じメッセージ                                                                                                                                                                                           |
| `[D]`、`[A]`、`[V]`、`[X]` は使用できません                                                                                                       | 同じメッセージ                                                                                                                                                                                           |
| null 許容のフィールド（`int?`）は使用できません                                                                                                   | 同じメッセージ。<br>後のチェックが、最初のチェックを通過した null 許容のヘッダーフィールドを一覧にします：「A header field cannot be nullable (`T?`). Make these fields non-nullable:」 |
| `[MinMax(min, max)]` は使用でき、フィールドの幅をその範囲に必要なビット数まで狭くします                                                           | -                                                                                                                                                                                                        |
| ヘッダーの名前は一意です。<br>ヘッダーフィールドの名前は、プロジェクトの**すべて**のヘッダーの中で一意であり、そのフィールドを持つヘッダーの名前とも異なります | 衝突ごとに、警告が空いている名前（`name_1`、`name_2`、...）を示します。<br>その後、実行が停止します：「The names of headers and header fields above are taken. Rename them in the description - the names above are free - and run again.」 |
| 接続本体の内部で使用できるクラスは、`HeaderFor` だけです                                                                                          | 「The class '...' (...) is declared inside the connection .... Inside a connection a class is a header only ...」（終了コード 22）                                                                                                    |
| ヘッダーはペイロードではありません                                                                                                                | 分岐がヘッダーを指定すると、実行が停止します：「...: ... is a header, not a pack: it cannot be sent by itself. Send a pack with a field of this type.」                                                             |

名前の規則があるのは、生成された接続が、すべてのヘッダーのフィールドを 1 つのオブジェクト上に示すためです。このオブジェクト上では、フィールド `timestamp` を持つ 2 つのヘッダーが衝突します。ヘッダーは pack の外にあるため、ヘッダーの名前がペイロードのフィールド名と衝突することはありません。

```csharp
class Trace : HeaderFor<Order>
{
    uint?                session;   // ✗ null 許容
    string               route;     // ✗ 文字列
    [A] uint             seq;       // ✗ varint 属性
    [D(4)] byte[]        tag;       // ✗ 配列
}

class Trace : HeaderFor<Order>
{
    uint                 session;   // ✓ 32 ビット
    [MinMax(0, 31)] byte hop;       // ✓ 5 ビット
    bool                 urgent;    // ✓ 1 ビット
}

// 同じプロジェクトに ProjectScopeHeader { ulong timestamp; ... } がある場合：
class Audit : HeaderFor<Invoice> { ulong timestamp; }  // ✗ 警告が timestamp_1 を提案し、その後実行が停止する
class Audit : HeaderFor<Invoice> { ulong audit_at;  }  // ✓ ほかのどのヘッダーも使わない名前
```

インジェクターと同じように、ヘッダーは本体で宣言されたフィールドだけを運びます。基底リストとドキュメントコメント内の `<see cref>` 参照は、ターゲットセットを変えますが、フィールドは変えません。

<a id="modifying-a-header-modify"></a>
### ヘッダーの変更：`Modify<Header>`

**ヘッダーモディファイアー**は、宣言済みのヘッダー（通常はインポートしたプロジェクトのヘッダー）を、ヘッダーを書き直さずに変更します。ヘッダーモディファイアーを作成するには、型引数がちょうど 1 つの `Modify<Header>` を実装するクラスを、すべての接続本体の外で宣言します。モディファイアーは、次の 3 つのことを行います：

1. **フィールドを追加します。** AdHocAgent は、モディファイアーが宣言する各フィールドをヘッダーに追加します。
2. **フィールドを上書きします。** モディファイアーのフィールドがヘッダーフィールドと同じ名前を持つ場合、そのフィールドを置き換えます。モディファイアーのフィールドはヘッダーの末尾に移動し、これによってヘッダーのビットレイアウトが変わります。
3. **ターゲットセットを変更します。** モディファイアーの基底リストにある `_<...>` 内の pack または Pack Set が、ヘッダーのターゲットになります。同じ基底リスト内の `X<...>` は、ターゲットを削除します。

```csharp
class SessionHeader : HeaderFor<Point2d>
{
    int plain_id;
    int session;
}

class SessionHeaderModifier : Modify<SessionHeader>, _<Point3d>, X<Point2d>
{
    long routing_hash;     // 追加される
    uint session;          // int session を置き換える
}
// SessionHeader：ターゲット { Point3d }、フィールド { plain_id, routing_hash, session (uint) }
```

基底リストでは、各 pack を `_<...>` の中に置きます：C# では基底クラスが最初に来る必要があるため、`Modify<...>` の後の pack はこのラッパーに入れる必要があります。次の例は、実際のストリーミングプロジェクトのものです：

```csharp
class StreamSequenceHeader : HeaderFor<(NamedStream, NamedStreamZstd, NamedFile, UniversalStreamPack)>
{
    public uint sequence_num;
    public long timestamp_ns;
}

class StreamSequenceHeaderModifier : Modify<StreamSequenceHeader>, _<SmallNamedFile>, X<NamedFile>
{
    public short routing_priority;
    public uint  sequence_num;
}
// ターゲット：NamedStream, NamedStreamZstd, UniversalStreamPack, SmallNamedFile
// フィールド：timestamp_ns, routing_priority, sequence_num（モディファイアーのもの）
```

AdHocAgent は、ヘッダーを pack にバインドする前に、モディファイアーをヘッダーにマージします。このため、変更されたヘッダーは、元のヘッダーが送られるすべての場所で送られます。モディファイアーのフィールドは、ヘッダーフィールドと同じ規則に従います。規則に違反すると同じメッセージが出ますが、メッセージには「header modifier field」と示されます。pack、ホスト、接続、その他のエンティティに対する `Modify<>` については、[記述の再利用](#reusing-descriptions)を参照してください。

> [!WARNING]
> ヘッダーモディファイアーには、引数が 1 つの形だけを使います。Meta は引数が 2 つの `Modify<Target, Modifications>` も宣言していますが、AdHocAgent はクラス `Modify<SomeHeader, (PackA, PackB)>` を `SomeHeader` にマージしません。AdHocAgent は 2 番目の引数を無視し、クラスのフィールドをヘッダーに追加しません。すべてのモディファイアーと同じように、このクラスはどのスコープ（たとえば `@MyProject`）にも含まれず、送信されることはありません。ヘッダーモディファイアーは、そのヘッダーのすべてのターゲットに対してヘッダーを変更します。pack を追加するには、モディファイアーの基底リストにある `_<...>` にそれらを入れます。
>
> ```csharp
> class AddPacks : Modify<SomeHeader, (PackA, PackB)> { long hop; }    // ✗ マージされない：SomeHeader は hop も pack も受け取らない
> class AddPacks : Modify<SomeHeader>, _<(PackA, PackB)> { long hop; } // ✓ hop と 2 つの pack を SomeHeader に追加する
> ```

<a id="related-composition-and-headers"></a>
### 関連項目：合成とヘッダー

- [pack](#packs)：入れ子の pack、空の pack、生成されたドキュメントでのディレクティブの見え方。
- [値がバイトになるしくみ](#how-values-become-bytes)：ジェネレーターがワイヤー上でフィールドをグループに分ける方法。
- [Pack Set](#pack-sets)：`FieldsInjectInto<>`、`HeaderFor<>`、`_<>` が受け付けるすべての式。
- [接続](#connections)と [Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime)：ヘッダーのアクセサーとフックの場所。
- [記述の再利用](#reusing-descriptions)：`Modify<>` と、再利用する pack を適合させる方法。

---

<a id="pack-sets"></a>
## Pack Set

*モデル：プロジェクト → ホスト → 接続 → Actor → 状態 → 分岐 → **pack** → フィールド。Pack Set は、上位のレベルのために pack を選択します。*

**Pack Set** は、pack のグループを指定する式です。規則が「これらの pack」に適用される場合は、その規則に Pack Set を渡します。Pack Set は次のものを選択します：

- 分岐が送信する pack
- RPC 呼び出しが受け取り、返す pack
- ヘッダーまたはインジェクターがターゲットにする pack
- ホストが構成する pack
- 配信保証の規則がジャーナルに保持する pack

これらの利用側はすべて、同じ式の言語を受け付け、同じ方法で解決します：

| 利用側                                               | 説明の場所                                                                    |
|------------------------------------------------------|-------------------------------------------------------------------------------|
| 状態の分岐の `PACKS`                                 | [Actor、状態、分岐](#actors-states-branches)                                  |
| RPC メソッドの引数と応答                             | [Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime)         |
| `HeaderFor<PackSet>`、`FieldsInjectInto<PackSet>`    | [pack から pack を組み立てる](#building-packs-from-packs)                     |
| `Resumable<HOST, PACKS>`、`[UDP<EXCLUDE_PACKS_SET>]`    | [セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp)                |
| ホストの構成グループ                                 | [ホスト、言語、生成されたコード](#hosts-languages-generated-code)             |

AdHocAgent は、記述を読み取るときに Pack Set を解決します。Pack Set は生成されたコードに何も残しません：残るのは、各利用側について得られた pack のリストだけです。

![AdHocAgent が Pack Set の式を評価する方法を示す図。AdHocAgent は、_<(ReportTraffic, CriticalAlerts<@Server>, X<ActiveOnly<@Order>>)> の要素を左から右へ処理します。最初の 2 つの要素は作業セットに pack を追加し、X<> はその前に来たものだけを削除します。1 つのフィルターテンプレートの呼び出しを拡大した部分が、次のステップを示します。まず、引数はテンプレートの基底リストを通ります（タプルは最初にマージされます：和集合）。次に、引数はフィルターステージを KeepName、KeepDoc、SkipName、SkipDoc の順に通ります。pack の完全なパスは、名前のステージに渡されます。統合されたドキュメントプール（コメント行と pack テーブルのタグ）は、ドキュメントのステージに渡されます。通過した pack は、外側のセットに戻ります。同じ種類のパターンは OR で組み合わされ、異なる種類のパターンは AND で組み合わされます。パターンは、大文字と小文字を区別する、アンカーのない .NET 正規表現です。挿入図は、別のテンプレートの中にあるフィルターテンプレート（積集合）を示します：OnlyOrders<ActiveOnly<@Shop>> は内側から外側へ読みます。](docs/img/dev-09-packset-evaluation.ja-JP.svg)

<a id="the-parts-of-a-pack-set-expression"></a>
### Pack Set の式の構成要素

この章の例では、次のプロジェクトを使います：

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface Shop
    {
        /// 📈 サーバーのパフォーマンスメトリック。
        class CpuStats { float load; }

        /// ⛔ 旧形式のペイロード。
        class V1Payload { int value; }

        class Order
        {
            long id;

            public class Line   { int sku; int qty; }
            public class Cancel { long order_id; }
        }

        /// <see cref = 'InCS'/>
        struct Server : Host
        {
            /// 🔒 ユーザーの資格情報。
            public class Credentials { string login; string password; }

            public class Report
            {
                string title;

                public class Subscribe   { int period_s; }
                public class Unsubscribe { int reason; }
            }
        }

        /// <see cref = 'InTS'/>
        struct Client : Host { }

        interface Link : Connects<Server, Client>
        {
            [_____lr_____<@Shop>]
            struct Start { }
        }
    }
}
```

Pack Set の式は、次の構成要素からなります：

| 構成要素               | 書き方                | 寄与するもの                                                            |
|------------------------|-----------------------|-------------------------------------------------------------------------|
| pack                   | `Order`               | その pack                                                               |
| pack の再帰スコープ    | `@Order`              | `Order` に入れ子のすべての pack（深さは問わない）。ただし `Order` 自体は含まない |
| ホストスコープ         | `Server`、`@Server`   | ホストの直下で宣言された pack。`@` 付きでは、ホスト内のすべての pack     |
| プロジェクトスコープ   | `Shop`、`@Shop`       | ホストの外にある pack。`@` 付きでは、プロジェクトのすべての pack         |
| Named Pack Set         | `Reports`、`@Reports` | その pack。`@` 付きでは、その pack に入れ子の pack                      |
| その場で作るセット     | `_<...>`              | 内側の式が寄与するもの                                                  |
| 除外                   | `X<...>`              | 内側の式が寄与するものを削除する                                        |
| フィルターテンプレート | `ActiveOnly<@Shop>`   | 引数の pack のうち、フィルターを通過したもの                            |
| タプル                 | `(A, B, X<C>)`        | その要素（左から右へ）                                                  |

Meta は `_<TYPES>` と `X<TYPES>` を宣言しており、それぞれ型パラメーターを 1 つ持ちます。C# には可変長のジェネリックがないため、複数の型はタプルに入れます：`_<(A, B, C)>`。型が 1 つの場合は、かっこは不要です：`_<A>`。同じ `_<>` ラッパーは、pack のフィールドの合成（[pack から pack を組み立てる](#building-packs-from-packs)を参照してください）と、エンドポイントのグループ作成（[trim](#trims) を参照してください）にも使われます。その意味は、置かれた位置によって決まります。

Pack Set が選択するのは、データ pack だけです。すべてのスコープは、次のエンティティをスキップします：列挙型、定数セット、typedef、ヘッダー、フィールドインジェクター、`DateTimeDef`、`TimeSpanDef`、`Duration` の定義。分岐の `PACKS` がこのようなエンティティを直接指定すると、実行が停止します（[Actor、状態、分岐](#actors-states-branches)を参照してください）。

<a id="in-place-pack-sets-_-tuples-and-x"></a>
### その場で作る Pack Set：`_<>`、タプル、`X<>`

`_<...>` はその場でセットを作り、`X<...>` はそのセットから pack を削除します：

```csharp
interface OrderTraffic : _<(Order, @Order, X<Order.Cancel>)> { }    // Order, Order.Line
```

`Order` は pack 自体を追加し、`@Order` はその中に入れ子の pack を追加し、`X<Order.Cancel>` はそれらの入れ子の pack の 1 つを削除します。

**要素は左から右へ適用されます。** AdHocAgent は、インターフェイスの基底リストを左から右へ処理します。各基底の中では、各タプルの要素を書かれた順序で処理します。`X<...>` は、その前に追加されたものだけを削除します。`_<(X<Order.Cancel>, @Order)>` では、除外が最初に来て何も削除せず、その後 `@Order` が `Order.Cancel` を追加します。このため、除外は最後に置きます。

```csharp
interface LinesWrong : _<(X<Order.Cancel>, @Order)> { }   // ✗ Order.Line, Order.Cancel
interface LinesRight : _<(@Order, X<Order.Cancel>)> { }   // ✓ Order.Line
```

**`X<Pack>` は、その pack だけを削除します。** その中に入れ子の pack は残ります。入れ子の pack を削除するには `X<@Pack>` と書き、pack とその入れ子の pack の両方を削除するには `X<(Order, @Order)>` と書きます。

```csharp
interface NoOrder  : _<(Shop, X<Order>)> { }             // CpuStats, V1Payload, Order.Line, Order.Cancel
interface NoOrders : _<(Shop, X<(Order, @Order)>)> { }   // CpuStats, V1Payload
```

<a id="named-pack-sets"></a>
### Named Pack Set

**Named Pack Set** は、**最初の**基底インターフェイスが `_<...>` である入れ子のインターフェイスです。その名前は、Pack Set を受け付けるすべての場所でそのセットを意味します。後ろに別の基底（`X<...>` を含む）を続けることができ、それらはタプルの要素と同じように左から右へ適用されます。

```csharp
interface Reports    : _<@Server.Report> { }               // Server.Report.Subscribe, Server.Report.Unsubscribe
interface Everything : _<@Shop>, X<V1Payload> { }          // V1Payload を除く Shop のすべての pack
interface Readable   : _<(Everything, X<Server.Credentials>)> { }
```

プロジェクトは、接続の pack を 1 回だけ列挙し、最初のセットから 2 番目のセットを作ることができます：

```csharp
interface Everything : _<(Tick, Flags, Nop, Note, Bulk, Order, Telemetry, Blob, Frame, FrameZstd, Thumb, Capture, Attachment, Album, Archive, Vault)> { }

interface Guaranteed : _<(Everything, X<Telemetry>)> { }
```

**規則**

- Named Pack Set は、プロジェクト内のどこにでも宣言できます。それを使う接続の内部にも宣言できます。
- セットは、ファイル内で自分より後に宣言された別のセットを指定できます：AdHocAgent はそのセットを先に組み立てます。2 つのセットが互いを指定しても、実行は停止しません：AdHocAgent は 2 回目のパスで循環を解決します。
- 最初の基底が `X<...>` であるインターフェイスは Pack Set ではないため、`_<...>` から始めます。`interface Current : X<V1Payload>, _<@Shop> { }` はセットではありませんが、`interface Current : _<@Shop>, X<V1Payload> { }` はセットです。
- 要素が `IfSendingFrom<...>` エンドポイントである `_<...>` は Endpoint Set であり、Pack Set ではありません（[trim](#trims) を参照してください）。
- 要素が pack、Pack Set、ホスト、プロジェクトのいずれでもない場合、実行は停止します：「... (...) is used as a Pack Set, and it is neither a pack, a Pack Set, a host nor a project.」

AdHocAgent は、Named Pack Set の上にあるドキュメントコメント内の参照を、pack の場合と同じ方法で読み取ります。`<see cref="Sensor.Minus"/>+` は pack をセットに追加し、`<see cref="Sensor.Minus"/>-` は pack を削除します。記号のない参照はドキュメントです。それでも、pack は基底リストにも列挙します。読み手は基底リストで pack を探すからです。

<a id="project-host-and-pack-scopes-and-"></a>
### プロジェクト、ホスト、pack のスコープと `@`

**スコープ**とは、内部の pack のセットとして使うプロジェクト、ホスト、または pack です。`@` がない場合、スコープは浅く、接頭辞 `@` がある場合は再帰的です。pack に `@` を付けると、中身を取り、コンテナーを除外します。

| 式 | `Shop` で選択されるもの                                                                             |
|------------|-----------------------------------------------------------------------------------------------|
| `Order`    | `Order`                                                                                       |
| `@Order`   | `Order.Line`、`Order.Cancel`                                                                  |
| `Server`   | `Server.Credentials`、`Server.Report`                                                         |
| `@Server`  | `Server.Credentials`、`Server.Report`、`Server.Report.Subscribe`、`Server.Report.Unsubscribe` |
| `Shop`     | `CpuStats`、`V1Payload`、`Order`、`Order.Line`、`Order.Cancel`                                |
| `@Shop`    | 9 個すべての pack                                                                                |

正確な規則：

- `@` のない **pack**：その pack 自身。`@` がある場合：任意の深さでその中に入れ子になったすべての pack（その pack 自身は含まない）。両方を得るには `(Order, @Order)` と記述します。
- `@` のない**ホスト**：ホストの直下に宣言された pack。`@` がある場合：任意の深さでホスト内にあるすべての pack。
- `@` のない**プロジェクト**：ホストの内部にないプロジェクトのすべての pack（入れ子の深さは**任意**で、`Order.Line` も含む）。`@` がある場合：ホスト内の pack も含めた、プロジェクトのすべての pack。プロジェクトスコープには、そのプロジェクト自身の pack だけが入ります：インポートしたプロジェクトは別のスコープです。
- `@` のない **Named Pack Set**：その pack。`@` がある場合：その各 pack に入れ子になった pack（それらの pack 自身は含まない）。この意味は、Pack Set、ヘッダー、インジェクター、ホスト構成で適用されます。たとえば `interface Orders : _<Order> { }` の場合、`Orders` は `Order` であり、`@Orders` は `Order.Line`、`Order.Cancel` です。分岐の `PACKS` では、Named Pack Set に付けた `@` の意味は異なります：その pack は分岐のフィルター引数に渡ります。[Actor、状態、分岐](#actors-states-branches)を参照してください。

![左はプロジェクト Shop のツリーです。最上位の pack である CpuStats と V1Payload、入れ子の Line と Cancel を持つ pack Order があります。さらに、Credentials と Report（入れ子の Subscribe と Unsubscribe を持つ）を保持するホスト Server と、空のホスト Client があります。右は選択マトリックスで、Order、@Order、Server、@Server、Shop、@Shop の列と、pack ごとに 1 行があります。各スコープがどの pack を選択するかを示します。@Order では Order 自身が除外として示されます。Shop では Server のすべての pack が印なしのままです。@Shop では 9 個すべての pack に印があります。](docs/img/dev-09-packset-scopes.ja-JP.svg)

**`@` の書き方。** `@` は C# の逐語的識別子の接頭辞であり、C# はこれを無視するため、`@Shop` は `Shop` としてコンパイルされます。しかし AdHocAgent はソーステキストを読み取ります：式の最初のトークンが `@` で始まる場合、その式は再帰的です。ドット区切りの名前では、接頭辞を最初のセグメントの前に置きます。接頭辞は参照全体に適用されます：`@Server.Report` は `Server.Report` の再帰的スコープです。

**スコープではないもの。** 接続はスコープではありません。Named Pack Set、ヘッダー、またはインジェクターに `@Link` が含まれる場合、実行は「... (...) is used as a Pack Set, and it is neither a pack, a Pack Set, a host nor a project.」で停止します。分岐の `PACKS` では、実行は「A branch of ... names ... (...) among its packs, and it is neither a pack, a Pack Set, a host nor a project.」で停止します。`Project` と `Host` もキーワードではありません：`using org.unirail.Meta;` の下では、名前 `Host` は Meta の `Host` インターフェイスに解決されます。このインターフェイスはエンティティではないため、実行は同じように停止します。自分のプロジェクトとホストの名前を使います。

> [!IMPORTANT]
> `@` のないプロジェクトは、ホストの内部に宣言されたすべての pack を除外します。`[_____lr_____<Shop>]` の場合、接続は `CpuStats`、`V1Payload`、`Order` の pack を運びますが、`Server.Credentials` やレポートの pack は運びません。ホストの pack をセットに含める必要がある場合は、`@Shop` と記述します。分岐では、`@` のないプロジェクトやホストが、自身の pack を持たずに、入れ子のスコープには pack を持つことがあります。この場合、AdHocAgent は警告を表示します。

<a id="filtering-a-set-by-name-and-by-documentation"></a>
### 名前とドキュメントによるセットのフィルター

4 つの Meta 属性が、正規表現でセットを小さくします：

| 属性           | 効果                          | 照合対象      |
|---------------------|---------------------------------|----------------------|
| `[KeepName(regex)]` | 一致する pack だけを残す | pack の完全パス |
| `[SkipName(regex)]` | 一致する pack を削除する    | pack の完全パス |
| `[KeepDoc(regex)]`  | 一致する pack だけを残す | pack のドキュメントプール  |
| `[SkipDoc(regex)]`  | 一致する pack を削除する    | pack のドキュメントプール  |

各属性は、Named Pack Set またはフィルターテンプレート（後述）に複数回付けることができます：

- **Named Pack Set** に付けた場合、セットが `_<...>` と `X<...>` で集めたすべての pack と、セットが直接列挙する pack をフィルターします。
- **フィルターテンプレート**に付けた場合、その引数と基底リストが与えるすべての pack をフィルターします。

分岐属性は、同じ 4 つのフィルターをコンストラクター引数として受け取ります。ただし、そこでは `@` スコープの pack にだけ適用されます（[Actor、状態、分岐](#actors-states-branches)を参照してください）。

**フィルターの組み合わせ方。** 同じ種類のパターンは OR で結合されます：`[KeepDoc]` 属性が 2 つある場合、pack はそのいずれかに一致すれば残ります。4 つの種類は順に適用されるため、異なる種類は AND で組み合わされます。pack は、次の条件がすべて真のときに残ります：

- `[KeepName]` がない、または pack がそのいずれかに一致する、**かつ**
- `[KeepDoc]` がない、または pack がそのいずれかに一致する、**かつ**
- pack がどの `[SkipName]` にも一致しない、**かつ**
- pack がどの `[SkipDoc]` にも一致しない。

`[KeepName]` と `[KeepDoc]` の両方がある場合、pack はそれぞれの 1 つに一致する必要があります。AdHocAgent はステージを KeepName、KeepDoc、SkipName、SkipDoc の順に実行します。各ステージは pack を削除するだけなので、結果は順序に依存しません。

**パターンの一致のしかた。** パターンは .NET の正規表現であり、AdHocAgent は `IgnoreCase` なしで、その他の一致オプションもなしでコンパイルします。このため：

- パターンは大文字と小文字を区別する
- パターン内のスペースは文字どおりのスペースである
- `^` または `$` でアンカーしない限り、テキストのどこにでも一致する

AdHocAgent は、分岐属性のフィルター引数も同じ方法でコンパイルします。大文字と小文字、スペース、アンカーの規則と、下記の最初の 3 つの落とし穴は、フィルター引数にも適用されます。

<a id="the-name-a-filter-sees-the-full-path"></a>
#### フィルターが見る名前：完全パス

`KeepName` と `SkipName` は、pack の**完全パス**に照合します。完全パスとは、ルートプロジェクトより下にある外側のエンティティの名前をドットで連結したものです。完全パスには名前空間もルートプロジェクトの名前も含まれないため、`^com\.` のようなパターンは決して一致しません。`Shop` では、完全パスは `CpuStats`、`Order.Line`、`Server.Report.Subscribe` などです。インポートしたプロジェクトの pack の完全パスは、そのプロジェクトの名前で始まります。

照合はアンカーされないため、単独の名前はより長い名前にも一致します。パターンをアンカーします。また、ルートプロジェクトの最上位にある pack は、名前の前にドットがないことに注意します：

| パターン                          | 一致する                                                | 一致しない                                      |
|----------------------------------|--------------------------------------------------------|-----------------------------------------------------|
| `"Line"`                         | `Order.Line`、`Order.LineV2`、`Order.Outline`          | -（範囲が広すぎる）                                       |
| `"\.Line$"`                      | `Order.Line`                                           | `Order.LineV2`、`Order.Outline`、最上位の `Line` |
| `"(^\|\.)Line$"`                 | `Order.Line`、最上位の `Line`                       | `Order.LineV2`、`Order.Outline`                     |
| `"\.Subscribe$\|\.Unsubscribe$"` | `Server.Report.Subscribe`、`Server.Report.Unsubscribe` | `Server.Subscriber`、`Server.Unsubscribed`          |

名前フィルターは、並べて宣言された多数のプロトコル世代から 1 つの世代を選ぶために使います。たとえば、`V1` コンテナーの下にあるすべての pack を選びます。[多重化](#multiplexing)に、世代の一般的な形を示します。

```csharp
[KeepName(@"(^|\.)V1\.")]                     // V1 という名前の任意のコンテナー内の pack（最上位も含む）
interface Generation1<SCOPE> { }

[SkipName(@"(^|\.)Draft$")]                   // Draft という名前の pack を除外する
interface NoDrafts<SCOPE> { }

[KeepName(@"\.Subscribe$|\.Unsubscribe$")]    // Server.Report.Subscribe, Server.Report.Unsubscribe
interface SubsUnsubs<SCOPE> { }
```

<a id="the-doc-pool-comments-and-tags"></a>
#### ドキュメントプール：コメントとタグ

`KeepDoc` と `SkipDoc` は、pack の**統合ドキュメントプール**に照合します。これは 2 つの部分からなる 1 つのテキストです：

1. pack のクラスの直上にあるコメント行：`///` ドキュメントと通常の `//` 行。`<see cref>` ディレクティブ行と `/* ... */` ブロックコメントはプールに入りません。
2. pack の**タグ**：pack テーブル内のその行で、番号の後にあるテキスト（[番号テーブル](#numbers-tables)を参照してください）。読み込まれた**すべての**プロジェクトの pack テーブルが対象です。その結果、インポートした pack について自分のテーブルに書いたタグも検索に含まれます。

AdHocAgent は両方の出所を同じように扱います：`<see cref='CpuStats'/>ÿ   0 📈 metrics` のような pack テーブルの行は、`/// 📈 metrics` コメントとまったく同じように、`CpuStats` のプールに `📈 metrics` を追加します。タグには絵文字やキーワードを使えます。分岐は、コメントと同じ方法でタグによって pack を選択します。

```csharp
[KeepDoc(@"📈")]
interface MetricsOnly<SCOPE> { }      // @Shop から：CpuStats

[SkipDoc(@"⛔|🙈")]
interface NoLegacy<SCOPE> { }         // @Shop から：V1Payload 以外のすべて

[KeepDoc(@"📈")]
[SkipDoc(@"⛔")]
interface ActiveMetrics<SCOPE> { }    // @Shop から：CpuStats
```

より大きな記述では、タグだけで pack を振り分けます：

- pack は、pack テーブル内で `🖥️👉` や `🖥️👈` などの方向タグを持ちます。
- Named Pack Set `[KeepDoc(@"🖥️👉|🖥️👈")] interface ... : _<@SomeHost>, X<...> { }` が両方向を集めます。
- 各分岐は 1 つのタグを残します。

**正規表現パターンの落とし穴**

- **短い単語は、より長い単語の内部に一致します。** プール内のどこでも一致します。
  - ✗ `[KeepDoc("base")]` は、ドキュメント `/// Reads the database` を持つ pack も残します。
  - ✓ `[KeepDoc(@"\bbase\b")]` はその単語だけに一致します。通常の文章に現れないタグのほうが適しています。
- **スペースは文字どおりに扱われます。** `"common | 🔑"` の選択肢は `common␠` と `␠🔑` です。
  - ✗ `[KeepDoc("common | 🔑")]` は、プール `Shared settings, common`（`common` の後に何もない）とプール `🔑 session key`（`🔑` の前に何もない）を取りこぼします。
  - ✓ `[KeepDoc("common|🔑")]`。
- **絵文字には、目に見えない異体字セレクター（U+FE0F）が含まれることがあります。** たとえば `👁️`、`🛡️`、`🖥️` です。パターンには、テキストとまったく同じコードポイントが含まれている必要があります。
  - ✗ U+FE0F なしで 🖥 と 👉 を続けて入力したパターンは、タグ `🖥️👉` に一致しません。
  - ✓ 絵文字をコメントまたはタグからパターンにコピーします。または、2 つの形を受け付けます：`[KeepDoc(@"🖥\uFE0F?👉")]`。
- **大文字と小文字は区別されます。**
  - ✗ `[KeepName("report")]` は `Server.Report` に一致しません。
  - ✓ `[KeepName("Report")]` とします。または、パターン内で大文字と小文字の区別をオフにします：`[KeepName("(?i)report")]`。
- 空のパターンは実行を停止します（「[KeepName] has an empty or null regex pattern.」）。`"("` のような無効なパターンも実行を停止します（「... contains an invalid regex: ...」）。AdHocAgent はどちらのエラーも宣言の位置で報告します。

<a id="filter-templates-f"></a>
### フィルターテンプレート：`F<SCOPE>`

**フィルターテンプレート**は、型パラメーターをちょうど 1 つ持つジェネリックな入れ子のインターフェイスです。テンプレートは*どのように*フィルターするかを定め、それを使う場所が*何を*フィルターするかを型引数として与えます：

```csharp
[SkipDoc(@"⛔|Deprecated")]
interface ActiveOnly<SCOPE> { }

[KeepName(@"(^|\.)Order\.")]
interface OnlyOrders<SCOPE> { }

// interface Link : Connects<Server, Client> の状態。Start の代わりに記述する
[l____________<ActiveOnly<@Shop>>]         // サーバーはプロジェクトのアクティブな pack をすべて送信できる
struct ActiveState { }
```

`ActiveOnly<@Shop>` は `@Shop` を評価し、テンプレートのフィルターを通過した pack を残します。引数には、タプルを含む任意の Pack Set 式を使えます。分岐の構文については、[Actor、状態、分岐](#actors-states-branches)を参照してください。

AdHoc プロトコル自身も、ドキュメントにタグを持つ pack を選択するために、フィルターテンプレートをそれを使う接続の内部に宣言しています：

```csharp
interface SaveLayout : Connects<Agent, LayoutFile>
{
    [KeepDoc("🔠")] interface LayoutFilter<SCOPE> { }

    [_____lr_____<LayoutFilter<@AdHocProtocol>>]
    struct Start { }
}
```

この接続の pack は、ドキュメントコメントに `///🔠` 行を持っています。

**基底リストを持つテンプレート。** テンプレートは独自の基底リストを持つことができます。そこでは `SCOPE` が引数を意味します：

```csharp
interface WithoutLegacy<SCOPE> : _<SCOPE>, X<V1Payload> { }     // 引数から V1Payload を除いたもの
```

AdHocAgent は基底リストを順に処理し、`SCOPE` の位置に引数を入れます。次に、テンプレートのフィルターがあれば、それを適用します。基底リストを持つテンプレートは `_<SCOPE>` を含む必要があります。含まない場合、引数はセットに入りません。基底リストを持たないテンプレートは、引数を評価するだけです。

```csharp
interface Broken<SCOPE>        : X<V1Payload> { }             // ✗ _<SCOPE> がない：引数がセットに入らない
interface WithoutLegacy<SCOPE> : _<SCOPE>, X<V1Payload> { }   // ✓ WithoutLegacy<@Shop>：V1Payload を除く Shop のすべての pack
```

**規則**

| 規則                                                                                   | 規則に違反したときの AdHocAgent の動作                                                                                                                                                                                                                                                                                               |
|----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| ジェネリックな入れ子のインターフェイスはすべてフィルターテンプレートであり、型パラメーターをちょうど 1 つ持つ  | 「Filter template '...' (...) declares K generic parameters, but a filter template must have exactly ONE generic parameter – the scope placeholder.」<br>複数のスコープを与えるには、使用箇所でタプルを使います。                                                                                                                              |
| テンプレートは常に引数とともに使う                                             | 単独の `ActiveOnly` はそれだけで C# のエラー（CS0305）であり、AdHocAgent はコンパイルエラーで停止します：「The description does not compile as C#: ... error CS0305: Using the generic type '...' requires 1 type arguments」。<br>AdHocAgent は同じ誤りを独自にもチェックします：「Filter template '...' cannot be used without a scope argument.」 |
| テンプレートはエンティティではない                                                            | 番号テーブルにも生成されたコードにも決して現れない                                                                                                                                                                                                                                                                                 |

**テンプレートか Named Pack Set か。** 同じフィルターを異なるスコープに適用する場合は、フィルターテンプレートを使います。フィルターした 1 つの部分集合がそれ自体で 1 つの概念である場合は、Named Pack Set を使います：Named Pack Set はフィルターとスコープを結び付けます。属性はインターフェイスに付け、`_<...>` と `X<...>` が集めたものをフィルターします：

```csharp
[KeepName(@"\.Report\.")]
interface ReportTraffic : _<@Shop>, X<Server.Report.Unsubscribe> { }    // Server.Report.Subscribe

// interface Link : Connects<Server, Client> の状態。Start の代わりに記述する
[l____________<ReportTraffic>]
struct Reporting { }
```

フィルターを置く 3 番目の場所は、分岐属性のコンストラクター引数です（[Actor、状態、分岐](#actors-states-branches)を参照してください）。

<a id="combining-sets-union-intersection-difference"></a>
### セットの組み合わせ：和集合、積集合、差集合

フィルター、スコープ、セットはすべて C# のインターフェイスなので、組み合わせることができます。

**和集合。** テンプレートにタプルを与えると、AdHocAgent はまずタプルを結合し、次にそれをフィルターします：

```csharp
[KeepDoc(@"👁️Public")]
interface PublicView<SCOPE> { }

interface PublicFeed : _<PublicView<(@Order, @Server.Report)>> { }
```

**積集合。** フィルターしたセットを別のテンプレートの引数にすると、セットは段階的に小さくなります。このため、式は内側から外側へ読みます：

```csharp
interface ActiveOrders : _<OnlyOrders<ActiveOnly<@Shop>>> { }
// 1. Shop のすべての pack、2. ⛔ / Deprecated を除く、3. Order 内の pack だけ
```

2 つのロールテンプレートの場合、`PublicView<AdminView<@Shop>>` は両方のテンプレートを通過した pack だけを残します。

**差集合。** テンプレートを囲む `X<...>` は、そのテンプレートを通過した pack を削除します。

この 3 つは、Named Pack Set や通常の pack と一緒に、1 つの式の中で組み合わせることができます：

```csharp
[KeepDoc(@"🚨")]
interface CriticalAlerts<SCOPE> { }

interface AdminDashboard : _<(ReportTraffic,                  // Named Pack Set
                              CriticalAlerts<@Server>,        // さらに Server ホストのすべての 🚨 pack を加える
                              X<ActiveOnly<@Order>>)> { }     // Order に入れ子になったアクティブな pack を除く
```

ここでも順序は重要です：`X<...>` は、最初の 2 つの要素が追加したものを削除します。

<details>
<summary>例：ロールごとに 1 つのセット</summary>

pack のコメントまたはタグに `👁️Public` または `🛡️Admin` を付けます。すると、各クライアントホストの接続は、そのホスト用のビューをそのまま受け取ります：

```csharp
// PublicView は上で宣言したとおり
[KeepDoc(@"🛡️Admin")]
interface AdminView<SCOPE> { }

/// <see cref = 'InTS'/>
struct GuestApp : Host { }

/// <see cref = 'InTS'/>
struct AdminApp : Host { }

interface GuestLink : Connects<Server, GuestApp>
{
    [l____________<PublicView<@Shop>>]                          // Public の pack だけ
    struct Start { }
}

interface AdminLink : Connects<Server, AdminApp>
{
    [l____________<(PublicView<@Shop>, AdminView<@Shop>)>]      // 和集合：Public または Admin
    struct Start { }
}
```

</details>

<a id="rules-for-pack-sets-at-a-glance"></a>
### Pack Set の規則の一覧

| 状況                                                                       | 結果                                                                                                                            |
|---------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------|
| pack、Pack Set、ホスト、プロジェクトのいずれでもない要素（接続、単独の `Host`） | 「... (...) is used as a Pack Set, and it is neither a pack, a Pack Set, a host nor a project.」<br>分岐の `PACKS` では：「A branch of ... names ... (...) among its packs, and it is neither a pack, a Pack Set, a host nor a project.」 |
| 名前の入力ミス                                                              | AdHocAgent が記述を読み取る前に報告する C# のコンパイルエラー                                                      |
| 型パラメーターを複数持つジェネリックな入れ子のインターフェイス                    | 「Filter template '...' (...) declares K generic parameters ...」                                                                   |
| 引数なしで使ったフィルターテンプレート                                      | AdHocAgent が記述を読み取る前に報告する C# のエラー CS0305                                                         |
| 空または無効なフィルターパターン                                              | 宣言の位置で実行を停止する                                                                                                  |
| 最初の基底が `_<...>` でないインターフェイス                                   | Named Pack Set ではない                                                                                                              |
| エンドポイントの `_<...>`                                                         | Endpoint Set（[trim](#trims) を参照してください）                                                                                              |
| 互いを指定する Pack Set                                                  | 2 回目のパスで解決される                                                                                                         |
| pack を追加する要素より前にある `X<...>`                                  | 何も削除しない                                                                                                                   |

<a id="related-pack-sets"></a>
### 関連項目：Pack Set

- [Actor、状態、分岐](#actors-states-branches)：分岐の `PACKS`、分岐のフィルター引数、分岐内で Named Pack Set に付けた `@`。
- [pack から pack を組み立てる](#building-packs-from-packs)：Pack Set を対象とするヘッダーとインジェクター。
- [ホスト、言語、生成されたコード](#hosts-languages-generated-code)：ホスト構成で、ホストの名前をその pack のセットとして使うこと。
- [番号テーブル](#numbers-tables)：タグの場所。

---

<a id="hosts-languages-generated-code"></a>
## ホスト、言語、生成されたコード

*モデル：プロジェクト → **ホスト** → 接続 → Actor → 状態 → 分岐 → pack → フィールド。パイプライン：記述 → AdHocAgent → ジェネレーター → **ホストと言語ごとのコード** → デプロイ → ランタイム*

**ホスト**は通信のエンドポイントであり、pack を送信および受信するプログラムです。ジェネレーターは、ホストごとに個別に、そのホストに指定した各言語でコードを生成します。ホストの各 pack について、データをどのコードが保持するかを決めます：生成されたコードか、自分の構造体かです。

この章では次のことを示します：

- ホストの宣言方法
- ホストの言語の選択方法
- 生成されたオブジェクトと自分の構造体の選び方（すべての pack、1 つの pack、1 つのフィールドについて）
- ジェネレーターがホストに対して提供するもの

<a id="declaring-a-host"></a>
### ホストの宣言

ホストは、マーカーインターフェイス `org.unirail.Meta.Host` を実装する C# の `struct` です。ホストはプロジェクトインターフェイスの**直下**に宣言し、言語マーカーをそのドキュメントコメントに記述します：

```csharp
using org.unirail.Meta;

namespace com.example.shop
{
    public interface Shop
    {
        class Order
        {
            long              id;
            [D(+64)] string   customer;
        }

        /// <summary>注文サービス。</summary>
        /**
        <see cref="InCS"/>
        <see cref="InJAVA"/>--
        */
        struct Server : Host
        {
            public class Receipt
            {
                long id;
                long total_cents;
            }

            public class OutOfStock
            {
                long id;
            }
        }

        /// <see cref="InTS"/>
        struct Client : Host { }

        interface Session : Connects<Client, Server>
        {
            [l____________<Order>]
            [____________r<Server>]
            struct Open { }
        }
    }
}
```

この例では、ジェネレーターは `Server` を C# と Java で、`Client` を TypeScript で生成します。AdHocAgent が書き出すプロジェクトテンプレートも、このように言語を混在させています（[入門](GETTING_STARTED.ja-JP.md)を参照してください）。

ホストの本体に宣言した pack（たとえば `Server.Receipt`）は、ほかと同じ [pack](#packs) です。入れ子は、その pack を送信または受信するホストを制限しません：どの接続も `Server.Receipt` を運ぶことができます。ただし、入れ子には 2 つの効果があります：

- ホストの名前が pack のパスに含まれます。
- pack がホストの Pack Set（[名前付き Pack Set としてのホスト](#a-host-as-a-named-pack-set)を参照してください）に含まれます。上の分岐 `[____________r<Server>]` はこの Pack Set を使っています。

ホストの本体には、定数セットや列挙型も宣言できます。これは、そのような宣言をそのホストの生成されたコードに入れる方法の 1 つです。[定数と列挙型](#constants-and-enums)を参照してください。

ホストは 1 つのプロセスではなく、プログラムの*種類*です：実行中の任意の数のプログラムが 1 つのホストのインスタンスになれます。また、各ホストは番号（`uid`）を受け取り、プロジェクトの[番号テーブル](#numbers-tables)がそれを保持します。

パーサーは次の状況をチェックします：

| 状況                                                                   | 結果                                                                                   |
|:----------------------------------------------------------------------------|:-----------------------------------------------------------------------------------------|
| プロジェクトインターフェイスの直下にある `struct X : Host`                         | ホスト                                                                                   |
| それ以外の場所（pack、ホスト、入れ子のインターフェイスの内部）にある `struct X : Host` | エラー：「The struct ... implements interfaces, so it is not a constants set, and it is not a host either. A host is declared directly in the project」    |
| `interface X : Host`                                                        | ホストではありません：AdHocAgent はこれを無視し、メッセージを表示しません。<br>ホストは常に `struct` として宣言します。 |
| 言語マーカーをまったく持たないホスト                                       | エラー（終了コード 45）：「The host ... (...) names no language to generate it in.」           |
| インポート後に同じ名前を持つ 2 つのホスト                                | エラー（[記述の再利用](#reusing-descriptions)を参照してください）                                |

```csharp
public interface Shop
{
    class Order
    {
        struct Node : Host { }        // ✗ pack の内部：エラー
    }

    /// <see cref="InCS"/>
    interface Worker : Host { }       // ✗ インターフェイス：メッセージなしでホストにならず、コードも生成されない

    struct Client : Host { }          // ✗ 言語マーカーがない：エラー（終了コード 45）

    /// <see cref="InCS"/>
    struct Server : Host { }          // ✓ プロジェクトの直下にあり、マーカーを持つ struct
}
```

ホストがどの列挙型と定数セットを持つかは、[定数と列挙型](#constants-and-enums)で説明します。この目的では、ホストの言語構成で指定された pack もホストのスコープに含まれます。AdHocAgent が記述の各 `struct` の種類をどのように判別するかは、[記述ファイル](#the-description-file)で説明します。

<a id="language-markers"></a>
### 言語マーカー

**言語マーカー**は、ホストのドキュメントコメントに記述する、`Meta.cs` の言語インターフェイスの 1 つへの `<see cref="..."/>` 参照です。マーカーは 2 つのことを行います：

- そのホストでその言語を有効にします。
- [実装修飾子](#implementation-modifiers-who-holds-the-data)を設定します（たとえば、上の `InJAVA` の後にある `--`）。

**マーカーがなければコードもない**：ホストは、そのコメントが指定する言語でのみコードを受け取ります。

| マーカー    | 言語   | マーカー    | 言語   |
|:----------|:-----------|:----------|:-----------|
| `InCPP`   | C++        | `InTS`    | TypeScript |
| `InRS`    | Rust       | `InSwift` | Swift      |
| `InCS`    | C#         | `InC`     | C          |
| `InJAVA`  | Java       | `InDart`  | Dart       |
| `InGO`    | Go         | `InPy`    | Python     |

ジェネレーターは、これらすべての言語でコードを生成します。言語の違いは UDP トランスポートだけです：

- TypeScript のランタイムには UDP トランスポートがありません。
- Dart のランタイムは、`dart:io` でのみ UDP トランスポートを持ち、Web ビルドでは持ちません。

[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp)を参照してください。

ホストは多くの言語を指定できます。1 行に 1 つのマーカーを記述します：

```csharp
///<see cref = 'InTS'/>   TypeScript で実装する
///<see cref = 'InCS'/>   C# で実装する
///<see cref = 'InJAVA'/> JAVA で実装する
///<see cref = 'InCPP'/>  C++ で実装する
///<see cref = 'InRS'/>   RUST で実装する
///<see cref = 'InGO'/>   GO で実装する
///<see cref = 'InSwift'/> Swift で実装する
///<see cref = 'InC'/>    C で実装する
///<see cref = 'InDart'/> Dart で実装する
///<see cref = 'InPy'/>   Python で実装する
struct FreeClient : Host{ }
```

`Meta.cs` はインターフェイス `All` も宣言していますが、これは言語マーカーでは**ありません**。ホストのコメント内では、AdHocAgent はこのインターフェイスを通常の参照として読み取り、警告付きで無視するか、拒否します。各言語を明示的に指定します。

コメントの形式は 2 つあります：`///` 行と `/** ... */` ブロックです。言語マーカーを含むドキュメントコメントブロックは、**ドキュメントではなく構成**です。AdHocAgent は、このブロックもその中のテキストも、生成されたコードのコメントにコピーしません。連続する `///` 行は 1 つのブロックです。このため、`/// <see cref="InCS"/>` 行の直上に書いた `/// <summary>` 行も、AdHocAgent は削除します：

```csharp
/// <summary>注文サービス。</summary>    ✗ 下のマーカーと 1 つのブロックになる：このテキストは生成されたコードに届かない
/// <see cref="InCS"/>
struct Server : Host { }

/// <summary>注文サービス。</summary>    ✓ 独立したブロック：生成されたコードのドキュメントコメントになる
/** <see cref="InCS"/> */
struct Server : Host { }
```

ホストの説明は独立した `/// <summary>` ブロックに、構成は `/** ... */` ブロックに記述します。上の `Shop.Server` はこのようにしており、AdHoc プロトコル自身も同じです：

<details>
<summary>例：AdHoc プロトコルの Server ホスト</summary>

```csharp
/// <summary>
/// Server ホストを定義する。プロトコル記述を受信し、
/// ソースコードを生成し、結果またはエラーを返送する役割を持つ。
/// Communication 接続の分岐が、Server がどの pack をどの状態で送信するかを宣言する。
/// Server は Agent が送信できる pack を受信する。このホストに入れ子になった pack は、Server が送信する pack である。
/// </summary>
/**
<see cref = 'InJAVA'/> `Server` ホストの次の pack は、JAVA で完全に実装され、生成される。
<see cref = 'Result'/>
<see cref = 'Progress'/>
<see cref = 'Agent.Login'/>
<see cref = 'Agent.Version'/>
<see cref = 'Server.Invitation'/>
<see cref = 'Server.InvitationUpdate'/>
<see cref = 'Agent.Project.Connection.Actor.State.Branch'/>
<see cref = 'InJAVA'/>-- 残りの pack は、JAVA で抽象として（実装なしで）生成される。
*/
struct Server : Host{
    // ... Server ホストの pack
}
```

</details>

AdHocAgent は、この例の文のような、マーカーの後にある自由なテキストを無視します。

> [!NOTE]
> TypeScript で生成されるホストは、`[UDP]` 接続に置くことができません：TypeScript のランタイムには UDP トランスポートがありません。[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp)を参照してください。

<a id="implementation-modifiers-who-holds-the-data"></a>
### 実装修飾子：データを保持するのは誰か

**実装修飾子**は、マーカーの直後にある 1 文字または 2 文字です。1 文字目は pack のデータをどのコードが保持するかを設定し、2 文字目はジェネレーターが等価性メソッドとハッシュメソッドを生成するかどうかを設定します。

| 修飾子 | 例                | 実装                              | 等価性とハッシュ |
|:--------:|:-----------------------|:--------------------------------------------|:------------------|
|   `++`   | `<see cref='InCS'/>++` | 具象：生成された pack がデータを保持する | 生成する         |
|   `+-`   | `<see cref='InCS'/>+-` | 具象：生成された pack がデータを保持する | 生成しない     |
|   `-+`   | `<see cref='InCS'/>-+` | 抽象：自分のコードがデータを保持する          | 生成する         |
|   `--`   | `<see cref='InCS'/>--` | 抽象：自分のコードがデータを保持する          | 生成しない     |

AdHocAgent が修飾子を読み取る方法：

* 修飾子は、マーカーの直後にある 1 つまたは 2 つの `+`/`-` 文字です。マーカーとこれらの文字の間の空白は許可されます。行内のその他のテキスト（たとえば行末の `//` コメントや文）は、修飾子の一部ではありません。
* 修飾子のないマーカーは `++` を意味します。
* 1 文字の場合は実装を設定し、等価性とハッシュは `+` のままにします：`<see cref='InCS'/>-` は `-+` を意味します。

| 記述                                 | 解釈 |
|:----------------------------------------|:-------:|
| `<see cref='InCS'/>`                    |  `++`   |
| `<see cref='InCS'/>-`                   |  `-+`   |
| `<see cref='InCS'/> --`                 |  `--`   |
| `<see cref='InCS'/>+- // the C# client` |  `+-`   |

言語の**最後の**マーカーの修飾子が、その言語の**ホストの既定値**です。一部の pack やフィールドに別の設定を与えるには、その修飾子を付けた同じ言語のマーカーをもう 1 つ記述します。それらの pack やフィールドは、そのマーカーの下の行に列挙します。最後のマーカーが既定値を設定するため、このマーカーは最後のマーカーより上に置きます。[実装の管理：ホスト、pack、フィールドの規則](#implementation-management-host-pack-and-field-rules)を参照してください。

![2 つの行があります。各行は 1 つの pack の両方向を示します。上の行は具象（+）です：受信バッファーがバイトを生成されたパーサーに渡します。パーサーは生成された pack オブジェクトを埋め、次に自分のコードがこのオブジェクトを読み取ります。送信するときは、自分のコードが生成された pack オブジェクトを埋め、シリアライザーがそれを送信バッファーにコピーします。下の行は抽象（-）です：バイトが届くと、パーサーは自分のオブジェクトのセッターをフィールドごとに呼び出します。送信するときは、シリアライザーが自分のオブジェクトのゲッターをフィールドごとに呼び出します。どちらの方向にも、生成された pack オブジェクトはありません。](docs/img/dev-10-impl-modes.ja-JP.svg)

<a id="concrete--the-generated-pack-holds-the-data"></a>
#### 具象（`+`）：生成された pack がデータを保持する

ジェネレーターは、pack の各フィールドに対応する格納フィールドを持つ完全なクラスを生成します。

- **受信するとき**、パーサーは pack 全体をソケットバッファーからこのオブジェクトに読み込み、自分のコードが pack を受け取る前にすべてのフィールドをデコードします。その後、自分のコードはすべてのフィールドにランダムアクセスできます。
- **送信するとき**、自分のコードがオブジェクトを埋め、生成された `send` メソッドに渡します。

pack が自分のデータモデル*そのもの*である場合、つまりメソッドに渡して保持する通常のオブジェクトである場合は、`+` を使います。

<a id="abstract---your-code-holds-the-data"></a>
#### 抽象（`-`）：自分のコードがデータを保持する

ジェネレーターは抽象型を生成し、**自分の**クラスがそれを実装します。この型は、フィールドごとに 1 つのアクセサーを持ちます：

* このホストが pack を**受信する**場合は、フィールドごとにセッターがあります。パーサーは、バッファーからフィールドをデコードするときにセッターを呼び出します。
* このホストが pack を**送信する**場合は、フィールドごとにゲッターがあります。シリアライザーは、フィールドをバッファーに書き込むときにゲッターを呼び出します。

生成されたオブジェクトは割り当てられず、どちらの側にも pack のコピーはありません。データはソケットバッファーから自分の構造体へ直接入り、自分の構造体からソケットバッファーへ直接出ていきます。このため、`-` は次の用途にも適しています：

- その pack のために使いたいメモリより大きい pack
- データを受信して先へ送信するだけのホスト

<details>
<summary>各言語の具象 pack と抽象 pack</summary>

| 言語   | 具象 pack                             | 抽象 pack                                                                |
|:-----------|:------------------------------------------|:-----------------------------------------------------------------------------|
| C#         | フィールドごとにプロパティを持つ `partial class` | `partial interface`：送信用の `_field { get; }`、受信用の `_field { set; }` |
| Java       | pack のフィールドごとにフィールドを持つ `class`       | フィールドごとにアクセサーメソッドを持つ `interface`                                |
| TypeScript | `class`                                   | `protected abstract get _field()` / `set _field(...)` を持つ `abstract class`  |
| Rust       | pack のフィールドごとに `pub` フィールドを持つ `pub struct` | 送信用の `fn _field(&self) -> T` と受信用の `fn set__field(&mut self, value: T)` を持つ `pub trait`。<br>コレクションは `_field_new(...)` と `_field_mut()` を通ります。 |
| Go         | pack のフィールドごとにエクスポートされたフィールドを持つ `struct` | `type Pack struct{ Pack_Fields }` がラップする（`NewPack(fields)`）、送信用の `Field()` と受信用の `SetField(v)` を持つ `interface Pack_Fields` |
| C++        | フィールドごとにメンバーを持つ `struct Pack final` | 自分のクラスが実装する、送信用の純粋仮想 `_field() const` と受信用の `_field(value)` を持つ `struct Pack` |
| C          | フィールドごとにメンバーを持つ `struct gen·__·Pack`（省略可能なフィールドには `_some` フラグも持つ） | 自分のコードの型 `gen·<Host>·_allocator·<Pack>` と、コーデックが呼び出すアクセサー関数 `gen·__·Pack·_field(self)` および `gen·__·Pack·set__field(self, value)` |
| Swift      | フィールドごとに `public var` を持つ `public struct Pack` | 送信用の `_field()` と受信用の `set__field( v )` を持つ `protocol Pack.Fields`。<br>コレクションまたは入れ子の pack は、その格納領域に対するクロージャー `_field { … }` と `_field_mut { … }` を通ります。<br>既定の実装は `Pack.Impl` であり、ホストファイルの `_allocator` がこれを指定します。 |
| Dart       | pack のフィールドごとにフィールドを持つ `class`         | 自分のクラスが継承する（デモの `PackImpl`）、送信用の `T get $field` と受信用の `set $field( T src )` を持つ `abstract class` |
| Python     | C の値の上に、フィールドごとにプロパティを持つクラス | 独自のものはありません：pack はホストの C 部分で抽象であり、C と同じようにそこで実装されます。<br>Python は具象 pack だけを送信および受信します。<br>入れ子の抽象 pack は不透明オブジェクトです。 |

</details>

<details>
<summary>例：AdHocAgent 自身の抽象 pack</summary>

AdHocAgent 自身が実例です：AdHocAgent 自身のホスト `Agent` では、自分のプロジェクトを記述する pack が C# で抽象になっています。記述は pack を次のように宣言します（短縮版）：

```csharp
struct Agent : Host
{
    public class Project
    {
        public class Host
        {
            byte uid;
            uint default_impl_hash_equal;
            // ... その他のフィールド
        }
    }
}
```

ジェネレーターは、フィールドごとにゲッターを持つインターフェイスを生成します（短縮版）：

```csharp
public partial interface Host : AdHoc.Connection.Transmitter.BytesSrc
{
    public byte _uid { get; }
    public uint _default_impl_hash_equal { get; }
    // ... シリアライザー（既定のインターフェイスメソッド）は、これらのゲッターを通してフィールドを取り出す
}
```

AdHocAgent のモデルクラスがこのインターフェイスを実装するため、シリアライザーは AdHocAgent の構造体を直接読み取ります：

```csharp
public class HostImpl : Entity, Project.Host
{
    public byte _uid => (byte)uid;
    public uint _default_impl_hash_equal { get; set; }
    // ...
}
```

</details>

**受信した抽象 pack の行き先。** 受信器は、届く pack ごとにオブジェクトを必要とします。このため、生成されたホストファイルには、受信する pack ごとに 1 つのファクトリを持つ `_Allocator` があります。ファクトリの名前は、`new_` に pack のパスを続け、ドットを `_` に置き換えたものです：`Collector.Telemetry` の場合は `new_Collector_Telemetry` です。インポートしたプロジェクトの pack も、ルートプロジェクトの pack と同じ方法で名前を得ます（たとえば `new_Server_Info`）。[生成されたコードでのインポートした宣言の名前](#names-of-imported-declarations-in-the-generated-code)を参照してください。

具象 pack の場合、既定のファクトリは生成されたオブジェクトを新しく作りますが、抽象 pack の場合は「The producer of ... is not assigned」をスローします。そのような最初の pack が届く前に、自分のファクトリを割り当てます。たとえば、下の例の Java ホスト `Collector` の場合は次のとおりです：

```java
Collector._Allocator.DEFAULT.new_Collector_Telemetry = receiver -> mySink;
```

生成された C# と TypeScript のコードにも、同じファクトリ名を持つ同じ `_Allocator` があります。C# では `_Allocator.DEFAULT.new_... = receiver => ...;` と記述します。Go には、受信する pack ごとにファクトリ `New_<Pack>` を持つ `Allocator_DEFAULT` があります。

<details>
<summary>Rust、C++、C、Swift の詳細</summary>

Rust、C++、C、Swift にも同じ `_Allocator` がありますが、各 `new_<Pack>` の隣に 2 番目のフィールド `free_<Pack>` があります。領域を解放するガベージコレクターはありません。このため、両方のフィールドを一緒に割り当てます：

- `new_<Pack>` は接続（その `scope`）を受け取り、pack のバイト用に初期化された領域への参照を返します。この領域は pack 自身、または pack で始まる自分の型です。領域はヒープ上、arena 内、または毎回同じ領域でもかまいません。
- `free_<Pack>` は、pack が不要になったときにその領域を受け取ります。この領域にとって「完了」が意味する処理を行います：領域を解放するか、arena に返すか、何もしません。

```rust
let a = &crate::gen::collector::_Allocator::DEFAULT;
a.new_Collector_Telemetry.set( |scope| arena_next() );   // pack への NonNull
a.free_Collector_Telemetry.set( |pack| { } );            // arena がそれを保持する
```
```cpp
_Allocator::DEFAULT.new_Collector_Telemetry = []( const void* scope ) { return arena_next( ); };
_Allocator::DEFAULT.free_Collector_Telemetry = []( Collector_Telemetry* pack ) { };
```
```c
gen·Collector·_Allocator·DEFAULT.new_Collector_Telemetry = arena_next;   /* gen·__·Collector_Telemetry *( const void *scope ) */
gen·Collector·_Allocator·DEFAULT.free_Collector_Telemetry = arena_end;   /* void ( gen·__·Collector_Telemetry *pack ) */
```
```swift
Collector._Allocator.DEFAULT.new_Collector_Telemetry = { scope in arenaNext() }   // pack への UnsafeMutablePointer
Collector._Allocator.DEFAULT.free_Collector_Telemetry = { pack in }
```

- 既定では、領域は `_Allocator` のフィールドである `arena_<Pack>` から来ます。次の pack は、終了した pack の領域とメモリを使います。pack はどのスレッドでも終了できます。この既定値は出発点にすぎません：アプリケーションには、スレッドごと、または pack のバッチごとに、独自の arena が必要になるでしょう。
- 受信器は、受信した pack ごとにファクトリを 1 回呼び出します：`OnReceiving` の後、pack 本体の最初のバイトの前です。どのコードも受け取らない pack については、受信器はファクトリを呼び出しません：
  - ロールが pack を拒否した場合、接続はリセットされます（[ロールと権限](#roles-and-rights)）。
  - Actor の状態が pack を拒否した場合、受信器はその pack をライブラリの領域に読み込み、自分のコードには問い合わせません。
- `OnReceived` の後、pack をどうするかは自分のコードが決めます。pack を保持するには、`OnReceived` の region 内で pack を取り出します：
  - Rust：そのスロットの `take()`
  - C++：その `Place` の `take( )`
  - Swift：`take_<Pack>()`
  - C：`as` からポインターを取り出し、それを `NULL` に設定する

  どのコードも pack を取り出さない場合、pack は `OnReceived` の直後に `free_<Pack>` に渡ります。接続が途中で失った pack もそこに渡ります。ただし、セッションが Resumable で、その pack を続行する場合は渡りません。
- フィールド内の pack とコレクションの項目は、受信した pack の内部に値として含まれます。これらにはファクトリがありません。
- 値である pack とフィールドのない pack には、渡す領域がありません。ファイル pack またはストリーム pack の場合、`new_<Pack>` は、そのバイトを受け取るデータシンクのプロデューサーです。このプロデューサーも `_Allocator` のフィールドであり、pack のファクトリと同じように、ストリームの接続（その `scope`）を受け取ります：
  - Rust：`new_F.set( |scope| … )`（`scope.downcast_ref::<Connection>()`）
  - Swift：`new_F.set { scope in … }`（`AnyObject`）
  - C++：`new_F.set( []( const void* scope ) { … } )`
  - C：`adhoc·connection·receiver·chunked·Producer·set( &new_F, make, ctx )` と `make( ctx, scope )`

  トンネル専用の仮想接続のストリーム `new_<Tunnel>` についても同じです。
- 抽象 pack の型は、コンパイル時にも名前を持ちます：
  - Rust：ホストファイルの `_allocator` モジュール内の `pub type Telemetry = …TelemetryImpl;`
  - C：`gen/<Host>/_allocator/<Pack>.h` 内の `gen·<Host>·_allocator·<Pack>`
  - Swift：`_allocator` 内のエイリアス

  `new_<Pack>` は、その型の領域を与えます。C++ では、`new_<Pack>` は pack から派生した自分のクラスを与えます。

</details>

各接続の状態をどこに保持するかは、[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) で説明します。受信ループと送信ループが自分のコードをどのように呼び出すかも、そこで説明します。

**抽象 pack 内の配列。** 配列フィールドについてアクセサーが受け取る呼び出しは、配列の要素によって異なります：

| 配列の要素                                                        | C#、Java、TypeScript、Go、C++、Dart                                                                                              | Rust、Swift、C                                                                 |
|:----------------------------------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------|:-------------------------------------------------------------------------------|
| 1 バイトの要素（`Binary`、`sbyte`、`byte`、1 バイトの列挙型）  | 受信バッファーの一部分ごとに 1 回の呼び出し。一部分は、バッファー自体のウィンドウです。<br>`item` 引数は、その一部分が始まる配列内の位置を示します。 | 自分の pack が配列の格納領域を与えます（`_field_new`、Swift では `_field_mut`）。<br>パーサーはそれをブロックごとに埋めます。 |
| その他の要素（`int`、`long`、ビットパックされた項目、...）       | 要素ごとに要素メソッドを 1 回呼び出す                                                                                   | 同じ                                                                       |

指定したすべての言語で、抽象 pack だけを持つホスト：

```csharp
/**
        <see cref = 'InTS'/>--
        <see cref = 'InJAVA'/>--
        <see cref = 'InCS'/>--
        <see cref = 'InRS'/>--
        <see cref = 'InGO'/>--
        */
struct BlockEcho : Host{ }
```

1 つの `Binary` フィールドのバイトウィンドウ API については、[フィールドと型](#fields-and-types)で説明します。

`Stream` または `File` フィールドを持つ pack は、修飾子にかかわらず、常に自分のコードを必要とします。コンジットのデータソースとデータシンクを与えられるのは、自分のコードだけです。

- pack を具象として構成した場合、その他のフィールドは具象のままで、pack は抽象クラスになります。そのコンジットメソッドは自分で実装します。
- pack を抽象として構成した場合、pack は通常どおりインターフェイスです。

[ストリーム](#streams)を参照してください。

<a id="equality-and-hash-second-position"></a>
#### 等価性とハッシュ（2 文字目）

2 文字目が `+` の場合、ジェネレーターは pack の等価性メソッドとハッシュメソッドを生成します。これにより、pack をハッシュベースのコレクションのキーにできます：

- C#：`IEquatable<T>.Equals` と `GetHashCode`
- Java：`equals` と `hashCode`
- TypeScript：静的な `equals(a, b)` と `hash(hash, pack)`

抽象 pack では、これらのメソッドは自分の実装のために宣言されます。`-` の場合、ジェネレーターはこれらのメソッドを 1 つも生成しません。その結果、生成されるコードが減り、そのようなコレクションに入らない pack ではハッシュ計算がなくなります。

<a id="choosing--or---generated-objects-or-your-own-structures"></a>
### `+` か `-` かを選ぶ：生成されたオブジェクトか、自分の構造体か

pack の大きさではなく、**データがホストのどこにあるか**を考えます。

* **pack がホストのデータである。** 新しいアプリケーションで、そのモデルがプロトコル*そのもの*である場合です。`+` を使います。pack は通常のオブジェクトで、他のオブジェクトと同じように作成し、保持し、他のコードに渡します。
* **ホストがすでに自分のモデルを持っている。** すでに動作しているシステムに、新しくネットワーク層を加える場合です。たとえば：
  - 自分のクエリ構造体と結果構造体を持つデータベースノード
  - 自分のリクエストオブジェクトとログを持つメッセージブローカー
  - 自分のレコードを持つクライアントライブラリ

  **ホスト全体**に `-` を使います：
  
  ```csharp
  /// <see cref='InJAVA'/>--
  struct Broker : Host { }
  ```
  
  各 pack は、システムのオブジェクトの上のインターフェイスになります。受信したデータはフィールドごとにこれらのオブジェクトに入り、送信するデータはフィールドごとにこれらのオブジェクトから出ます。2 回変換されるものはなく、同期を保つ必要がある第 2 のモデルもありません。

  `+` では、各 pack がメモリに 2 回存在します。生成されたオブジェクトとして、そしてシステムのオブジェクトとしてです。これには、各方向で pack ごとに 1 回のコピーのコストがかかります。すべての pack を 1 つずつ並べた `-` のリストでも同じ結果になりますが、テキストが多くなり、pack を追加すると古くなります。
* **混在。** モデルはおおむねプロトコルです。しかし、一部の pack は大きすぎて一度にメモリに保持できないか、ホストがすでに持つ構造体に対応します。ホストの既定値として `+` を保ち、それらの pack だけ、またはそれらのフィールドだけを抽象にします（次のセクションを参照）。大きすぎて 1 つのオブジェクトとして保持できない pack については、[ストリーム](#streams)を参照してください。

選択はホストごとに行います。同じ pack を、それを既存のシステムに接続するホストでは抽象にできます。自分のモデルを持たない新しいクライアントでは具象にできます。どちらの場合も、ワイヤー上のバイトは同じです。

<a id="implementation-management-host-pack-and-field-rules"></a>
### 実装の管理：ホスト、pack、フィールドの規則

実装の種類（具象または抽象）は、pack のプロパティではありません。AdHocAgent は、組み合わせ（**ホスト、言語、エンティティ**）ごとに別々に設定します。エンティティは pack または 1 つのフィールドです。自分で書く規則は、このような組み合わせをちょうど 1 つ設定します。このため、次のものはそれぞれ独自の設定を保ちます：

- 別のホスト上の同じ pack
- 別の言語での同じ pack
- 他のすべての pack

実装は**ホストのドキュメントコメントの中だけ**で構成します（`struct ... : Host`、または `struct ... : Modify<Host>`）。pack やフィールド自体には決して構成しません。このコメントの中で言語スコープを開き、対象を*参照*します：

```csharp
/**
<see cref='InCS'/>-                 // C# のマーカー：抽象実装…
<see cref='Telemetry'/>             // …pack 全体に対して（代わりに入れ子の pack を対象にするには先頭に @ を付ける）
<see cref='Frame.samples'/>         // …または 1 つのフィールドに対して
*/
```

フィールドの参照は pack の参照と同じ形です。AdHocAgent は `cref` の対象によってこれらを区別します。

> [!NOTE]
> **pack** のコメント内の `<see cref='Pack.field'/>+` または `-` は別の機能です。フィールドをインポートまたは削除する XML ディレクティブです。[pack から pack を組み立てる](#building-packs-from-packs)を参照してください。AdHocAgent は、実装の構成をホストからだけ読み取ります。

<a id="implementation-levels-and-their-precedence"></a>
#### 実装のレベルとその優先順位

1 つの（ホスト、言語）の中で、pack またはフィールドの設定は、それを指定する最も具体的なレベルから決まります：

| レベル | 宣言するもの | 適用対象 |
|:----------------|:------------------------------------------------------------------------------------------------------|:--------------------------------------|
| フィールド | マーカーの後に続く**フィールド**の参照 `<see cref='Pack.field'/>` | そのフィールドだけ（実装だけ） |
| pack / Pack Set | マーカーの後に続く**型**の参照：pack、Pack Set、ホスト、プロジェクト（`@` の有無を問わない） | そのスコープ内の pack |
| ホストの既定値 | その言語の**最後の**マーカー（参照の有無を問わない） | 上のレベルで指定されていないすべての pack |

フィールドの規則は pack の規則より強くなります。抽象フィールドを 1 つ持つ具象 pack では、そのフィールドだけが抽象になり、pack の残りは通常の格納オブジェクトのままです。フィールドでは、実装修飾子の最初の文字だけが効果を持ちます（`+` は具象、`-` は抽象）。等価性とハッシュは pack 全体に適用されるからです。

<a id="how-the-agent-reads-a-host-comment"></a>
#### agent がホストのコメントを読み取るしくみ

3 つの規則が結果を決めます：

1. **参照を下に持つマーカーは、その設定をそれらの参照と、その下のすべての参照に与えます。** これは、同じ言語の次のマーカーまで続きます。マーカーを閉じるものは他になく、間にある他の言語のマーカーもそれを止めません。
2. **参照のないマーカーは、その下の参照に何も与えません。** その言語の既定値を提案するだけです。
3. **言語の既定値は、コメント内のその言語の最後のマーカーです。** 下に参照があってもなくても同じです。既定値は、その言語の参照から設定を受けない各 pack に適用されます。

参照は、次のいずれかを指定します：

- pack：その pack 自体
- Pack Set：その pack
- ホストまたはプロジェクト：それらの pack（`@` を付けると、入れ子の pack も）
- フィールド

フィールドは、その pack の設定から始まり、実装の文字だけを受け取ります。ある言語のマーカーが、ホストのコメントにもそのモディファイアーのコメントにも 1 つもない場合、ホストはその言語のコードを受け取りません。

**1 つの言語。** ほとんどのホストは 1 行で足ります：

```csharp
/// <see cref='InJAVA'/>--       // このホストの Java を生成する。すべての pack は抽象、等価性とハッシュなし
struct Node : Host { }
```

一部の pack に別の設定が必要な場合は、例外を先に、既定値を最後に書きます：

```csharp
/**
<see cref='InJAVA'/>--          // 例外…
<see cref='RowsResult'/>
<see cref='Row'/>
<see cref='Cell'/>
<see cref='InJAVA'/>+-          // …そして既定値：最後の Java マーカー
*/
struct Driver : Host { }
```

`RowsResult`、`Row`、`Cell` は Java で抽象です。`Driver` の他のすべての pack は具象で、等価性とハッシュはありません。

> [!WARNING]
> **既定値は最後に書きます。** 先に書くと、それは既定値になりません。その場合は例外のマーカーが最後のマーカーになるので、そのマーカーが既定値になります。
>
> ```csharp
> /**
> <see cref='InJAVA'/>+-          // 下のマーカーで置き換えられる：何も変えない
> <see cref='InJAVA'/>--
> <see cref='RowsResult'/>        // 他のすべての pack と同じく -- を受け取る：何も変えない
> */
> ```
>
> ここでは、ホストのすべての pack が `--` です。AdHocAgent は両方の行に警告を表示します。どちらの行も何も変えないからです。

AdHoc プロトコル自体もこのパターンを使います：

- その `Server` ホスト（上に示したもの）は、Java で具象の pack を 7 つ並べ、`<see cref = 'InJAVA'/>--` で終わります。
- その `Agent` ホストは、具象の C# pack を 12 個並べ、`<see cref = 'InCS'/>--` で終わります。

<details>
<summary>1 つのホストで 1 つの pack を抽象にする</summary>

```csharp
/**
    <see cref='InJAVA'/>-
    <see cref='Telemetry'/>

    <see cref='InJAVA'/>
*/
struct Collector : Host
{
    public class Telemetry
    {
        long  sensorId;
        int   sequence;
        float value;
    }

    public class Heartbeat
    {
        long timestamp;
    }
}
```

パーサーは、抽象の `Telemetry` をフィールドごとにハンドラーに渡し、`Telemetry` を 1 つのオブジェクトとして割り当てることはありません。`Heartbeat` と他のすべての pack は、最後のマーカーの既定値 `++` を受け取り、通常の格納オブジェクトのままです。他のすべてのホストでは、`Telemetry` はそのホストの構成に従います。

</details>

<details>
<summary>具象 pack の中で 1 つのフィールドを抽象にする</summary>

```csharp
/**
    <see cref='InCS'/>-
    <see cref='Frame.samples'/>

    <see cref='InCS'/>
*/
struct Router : Host
{
    public class Frame
    {
        long                       timestamp;
        int                        channel;
        [D(1_000_000)] int[,,]     samples;
    }
}
```

C# では、`Frame` は通常のオブジェクトです。`timestamp` と `channel` は格納され、ランダムアクセスできます。`samples` は抽象です。自分のコードは、最大 100 万個の項目を届いた時点で受け取り、`Frame` オブジェクトはそれらを決して保持しません。フィールドレベルの抽象実装は、*どの*フィールドでも格納型ではなくイベント駆動型にする一般的な方法です。ただし、ペイロードに制限がない場合、または送信側が最後まで送る前にそれを止める必要がある場合は、別の [`Stream`](#streams) フィールドのほうが適しています。

</details>

**`@` でサブツリー全体を対象にする。** `Target` がフィールドでない場合、`<see cref='@Target'/>` は `Target` のスコープ内のすべての送信可能な pack を再帰的に対象にします。`Target` には pack、ホスト、プロジェクト、Pack Set を指定できます。コンテナー自体は含まれません。`@` は、コンテナー pack ではなく、その子を対象にします。

```csharp
class Dashboard
{
    public class Cpu    { float load; }
    public class Memory { long used; }
}

/**
<see cref="InTS"/>--
<see cref="@Dashboard"/>
<see cref="InTS"/>+-
*/
struct Panel : Host { }
```

`Panel` では、`Dashboard.Cpu` と `Dashboard.Memory` は等価性とハッシュのない抽象です。他のすべての pack は具象で、これも等価性とハッシュはありません。`@` のない参照が何を対象にするかは、[Pack Set](#pack-sets) が正確に説明しています：

- pack：その pack 自体
- ホスト：その中に直接宣言された pack
- プロジェクト：そのホストの外にあるすべての pack（深さを問わない）

その章では、`@` が Pack Set をどう読み取るかも説明しています。`@` は各メンバーの子を対象にします。

<a id="implementation-rules-in-a-host-with-several-languages"></a>
#### 複数の言語を持つホストでの実装の規則

3 つの規則は、すべての言語に同時に適用されます。最も簡単な配置では、各言語に独自のブロックを与え、その例外を先に、その既定値を最後に書きます：

```csharp
/**
<see cref='InCS'/>-         // C#：例外
<see cref='Payload'/>
<see cref='InCS'/>+-        // C#：既定値。参照がないので、何も引き継がない
<see cref='InJAVA'/>--      // Java：例外
<see cref='RowsResult'/>
<see cref='Row'/>
<see cref='InJAVA'/>+-      // Java：既定値
*/
struct Driver : Host { }
```

| pack | C# | Java | 理由 |
|:--|:--|:--|:--|
| `Payload` | `-+` | `+-` | C# は 1 行目から。<br>上に Java マーカーがないので、Java の既定値を受け取ります。 |
| `RowsResult`、`Row` | `+-` | `--` | Java は 4 行目から。<br>上にある C# マーカー（3 行目）は参照を持たず、何も与えないので、C# の既定値を受け取ります。 |
| 他のすべての pack | `+-` | `+-` | 既定値：最後の C# マーカー（3 行目）と最後の Java マーカー（7 行目）。 |

ブロックは互いに影響しません。C# ブロックは参照のないマーカーで終わるので、Java の例外は C# の既定値を保ちます。

**2 つの言語で pack のセットに 1 つの設定を与える。** 参照を持つマーカーは、他の言語のブロックの中でも、その下の参照に設定を与え続けます。この方法で、1 つの pack のセットが 2 つの言語で設定を受け取ります：

```csharp
/**
<see cref='InTS'/>+-
<see cref='DashboardPacks'/>   // TS +-                 Java：既定値
<see cref='InJAVA'/>+-
<see cref='SystemInfo'/>       // TS +-（1 行目が続く）  Java +-
<see cref='InJAVA'/>--
<see cref='Signup'/>           // TS +-                 Java --
<see cref='InTS'/>--
*/
```

どの参照にも指定されない各 pack は、両方の言語で `--` です。最後の TS マーカーと最後の Java マーカーを受け取るからです。

ある行でマーカーの設定を止めるには、その行に同じ言語の参照のないマーカーを書きます。たとえば、`DashboardPacks` と Java ブロックの間に `<see cref='InTS'/>` があると、`SystemInfo` と `Signup` は TS の既定値を受け取ります。

![上から下へ読むホストのドキュメントコメントです。左の列には、2 つの言語を持つ Driver の例のコメント行があります。C# の行は、Payload を伴う InCS- と、参照のない InCS+- です。Java の行は、RowsResult と Row を伴う InJAVA-- と、参照のない InJAVA+- です。中央の列：各参照が C# と Java で受け取るもの。参照を持つマーカーは、その下の参照に設定を与えます。参照のないマーカーは何も与えず、既定値を提案するだけです。右の列：結果の表。Payload は C# で抽象、Java で具象です。RowsResult と Row は C# で具象、Java で抽象です。他のすべての pack は、両方の言語で等価性とハッシュのない具象です。既定値は各言語の最後のマーカーから来ます。C# は 3 行目、Java は 7 行目です。下部の帯：既定値は最後に書きます。InJAVA の後に Telemetry を伴う InJAVA- を書くと、Java ですべての pack が抽象になります。Telemetry を伴う InJAVA- を先に、InJAVA を最後に書きます。](docs/img/dev-10-host-config-resolution.ja-JP.svg)

<a id="host-configuration-targets-warnings-and-errors"></a>
#### ホストの構成：対象、警告、エラー

<details>
<summary>ホストの構成の警告とエラー</summary>

| 状況 | 結果 |
|:------------------------------------------------------------------------------------------------------------------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| マーカーの後にある、pack、Pack Set、ホスト、プロジェクト、フィールドへの参照 | 構成の対象 |
| マーカーの後にある、列挙型、定数セット、定数、または決して送信されない他の pack（ヘッダー、`TYPEDEF` など）への参照 | 実装の種類を持たないので、AdHocAgent はそれを無視し、メッセージを表示しない |
| マーカーの後にある、他のエンティティ（接続、Actor、状態、`All` など）への参照 | エラー（終了コード 45）：「The host ... (...) configures `...` in a language section. A language section lists packs, Pack Sets, hosts, projects and fields only.」 |
| 解決できない参照 | エラー：「`...` (...) refers to `...`, which the description does not declare.」 |
| 最初のマーカーより前にある参照 | 警告：「The host ...: <see cref='...'/> (...) comes before any language marker such as <see cref='InCS'/>, so it configures no language and is ignored.」 |
| ホストが送信も受信もしない、構成された pack | 警告：「The host ... (...) configures packs it neither sends nor receives - a typo? The settings have no effect and are dropped:」と pack のリスト。<br>実行は続きます。 |
| その参照がなくても、既定値または他の参照から同じ設定を受け取る pack を指す参照 | 警告：「The host ...: <see cref='...'/> (...) under <see cref='InJAVA'/>+- changes nothing - what it names gets that setting anyway: the default, or another line.」<br>実行は続きます。 |
| 何も変えないマーカー：参照を持たず、同じ言語の後のマーカーが既定値を与える | 警告：「The host ...: <see cref='InJAVA'/>+- (...) changes nothing - a later marker of its language gives the default, and no reference under it takes this one.」<br>実行は続きます。 |
| 1 つのコメントの 2 つの参照が異なる設定を与える pack | 警告：「The host ...: Order is set twice in one comment - by <see cref='...'/> (...) and by <see cref='...'/> (...). The later one holds: InJAVA -- gives way to InJAVA +-. Keep one of them.」<br>実行は続きます。 |
| 構成がまったく何も変えないホストのモディファイアー | 警告：「The host ...: the language configuration of ... (...) changes nothing - every pack and field of the host gets what it gets without it.」<br>実行は続きます。 |

</details>

ある行が自身のコメント内の各 pack とフィールドに、その行があってもなくても同じ設定を与える場合、その行は「何も変えない」行です：

```csharp
/**
<see cref='InJAVA'/>--
<see cref='Order'/>          // 警告：何も変えない。下の既定値がいずれにしても Order に -- を与える
<see cref='InJAVA'/>--
*/
```

2 つの行が同じことを言う場合、警告は後の行を示します。

`Modify<Host>` のコメントは、そのホストの設定を繰り返すことができます。モディファイアーはホストを上書きするためにあるので、AdHocAgent はこのような行ごとに警告を表示しません。ただし、AdHocAgent は、まったく何も変えないモディファイアーには警告を表示します。

広いスコープ（たとえば `<see cref='@MyProject'/>`）は、プロジェクトのすべての pack を指定します。その場合、警告は、ホストが使わない各 pack を冗長なものとして並べます。スコープを狭くするか、フィルターした [Pack Set](#pack-sets) を使います。

> [!WARNING]
> 通常のテキスト行を `+` または `-` で始めないでください。始める場合は、実装修飾子を常に書きます。`/** */` ブロックでは、同じ行でその後ろに何もないマーカーは、次の行の先頭から実装修飾子を受け取ります。その行が `+` または `-` で始まる場合（たとえば箇条書きの記号）、その文字が実装修飾子になります。
>
> ```csharp
> /**
> <see cref='InJAVA'/>
> - Java サーバー用に生成     ✗ 「-」が実装修飾子として扱われる：<see cref='InJAVA'/>- 、抽象
> */
>
> /**
> <see cref='InJAVA'/>++
> - Java サーバー用に生成     ✓ 実装修飾子が書かれている：この行は通常のテキスト
> */
> ```

<a id="modifying-an-imported-host"></a>
### インポートしたホストを変更する

別のプロジェクトのホストの言語構成を変更するには、自分のプロジェクトに直接 `struct` を宣言し、その**最初の**基底を `Modify<ImportedHost>` にします。そのコメントに、通常どおり構成の行を書きます：

```csharp
// Deploy.cs
public interface Deploy : Platform
{
    /**
    <see cref='InJAVA'/>
    <see cref='Platform.Order'/>

    <see cref='InJAVA'/>--
    */
    struct ServerTuning : Modify<Platform.Server> { }
}

// Platform.cs
public interface Platform
{
    class Order   { long id; }
    class Receipt { long id; long total; }

    /**
    <see cref='InCS'/>--
    <see cref='InJAVA'/>+-
    */
    struct Server : Host { }

    /// <see cref='InTS'/>
    struct Client : Host { }

    interface Session : Connects<Client, Server>
    {
        [l____________<Order>]
        [____________r<Receipt>]
        struct Open { }
    }
}
```

AdHocAgent は、各コメントを 3 つの規則によって、そのコメント自身の最初の行から別々に読み取ります。ホストのコメントと、各モディファイアーのコメントです。モディファイアーは、ホストのコメントから何も受け取りません。次に、AdHocAgent は、言語ごとにホストの上にモディファイアーを適用します：

* モディファイアーが指定する言語は、モディファイアーの既定値を受け取ります。他の言語は、ホストの既定値を保ちます。たとえば、`ServerTuning` は C# を指定しないので、C# は `--` のままです。
* モディファイアーの参照が指定する pack は、それらの参照の言語で、モディファイアーの設定を受け取ります。
* ホストのコメントだけが指定する pack は、ホストの設定を保ちます。参照は既定値より強いからです。
* AdHocAgent は、モディファイアーの言語をホストの言語に追加します。このため、モディファイアーは新しい言語をオンにできます。
* ジェネレーターは、モディファイアー自体のコードを生成しません。

上の例の結果：`Server` は、両方の言語で等価性とハッシュのない抽象です。C# はこれを `Server` のコメントから、Java は `ServerTuning` の最後のマーカーから受け取ります。例外は `Order` で、Java で等価性とハッシュを持つ具象です。`<see cref='InJAVA'/>--` の行がないと、`ServerTuning` の最後の Java マーカーは `<see cref='InJAVA'/>` になり、`Server` の他のすべての pack は Java で `++` になります。

他の種類の `Modify<>` と、`X<Host>` でインポートしたホストを削除する方法は、[記述の再利用](#reusing-descriptions)で説明しています。

<a id="a-host-as-a-named-pack-set"></a>
### 名前付き Pack Set としてのホスト

ホストの名前は [Pack Set](#pack-sets) も意味します。ホストの本体に**直接**宣言されたすべての送信可能な pack です。上の `Shop` では、分岐 `[____________r<Server>]` によって、サーバーは `Server.Receipt` と `Server.OutOfStock` を送信できます。後で `Server` に pack を追加すると、分岐はこの pack を自動的に受け取ります。`@` を付けると（`<see cref='@Server'/>`、`[____________r<@Server>]`）、名前はすべての深さの入れ子の pack を対象にします。ホストの構成コメントでも同じ規則が適用されます。

<a id="what-the-generator-produces-for-a-host"></a>
### ジェネレーターがホストに対して生成するもの

ジェネレーターは、各ホストと、そのホストが指定する各言語に対して、別々のソースツリーを返します：

- 生成されたコード（`gen`）
- ランタイムライブラリ（`lib`）
- デモ
- その言語のプロジェクトファイル

各部分がどう配置され、どのように自分のプロジェクトに入るかは、[AdHoc のしくみ](#how-adhoc-works)と[デプロイとスマートマージ](#deployment-and-smart-merge)で説明しています。

**名前空間。** `gen` のコードは自分のプロジェクトの名前空間を使います。しかし、`lib` のコードは、自分の名前空間に関係なく、常に `org.unirail`（と `org.unirail.collections`）にあります。別々に生成された 2 つのプロジェクトを 1 つのプロセスに読み込むことができます。1 つの JVM、1 つの .NET プロセス、または 1 つの JavaScript バンドルです。その場合、プロセスは `org.unirail` ライブラリの型のコピーを 2 つ持ち、これらのコピーは競合します。各プロセスには 1 つのプロジェクトの生成されたコードだけを置くか、1 つのプロジェクトの `lib` に独自の名前空間を与えます。

<details>
<summary>TypeScript の詳細</summary>

**TypeScript。** 生成された TypeScript プロジェクトには、`package.json` と `tsconfig.json` があります。`tsconfig.json` は `strict` より厳格です：

- `noImplicitOverride`、`noImplicitReturns`、`exactOptionalPropertyTypes`、`noPropertyAccessFromIndexSignature`、`noUncheckedSideEffectImports`、`isolatedModules` もオンにします。
- 到達できないコードと使われないラベルをエラーにします。

`npm start` は最初に型をチェックします。npm は `prestart` スクリプト `tsc --noEmit -p .` を実行し、型が正しい場合にだけデモを開始します。デモ自体は `tsx` を通して実行されます。`tsx` は TypeScript を実行しますが、型をチェックしません。その結果、`tsx`（または `node --import tsx`）で直接デモを開始すると、型チェックは行われません。`typecheck` スクリプトは型チェックだけを実行します。

生成されたコードとランタイムライブラリは、「値なし」を `undefined` として書き、`null` として書くことは決してありません。その結果、それらに渡す `null` はコンパイルできません。

</details>

<a id="reflection-the-description-at-runtime"></a>
### リフレクション：実行時の記述

生成されたコードはプログラマー向けです。コードを開き、pack とそのフィールドを見つけ、名前で呼び出します。事前に知らない pack を扱う必要があるプログラムには、これができません。このようなプログラムの例：

- フォームビルダー
- 受信した pack のインスペクター
- デバッグビューアー
- テストデータのジェネレーター
- 管理パネル
- データベースまたはメッセージバスへのブリッジ

このようなプログラムは、実行中に次の質問をする必要があります：どの pack があるか？それらのフィールドは何か？どの型か？どの範囲か？作成者はそれらにどの属性を付けたか？

組み込みのリフレクションは、これらの質問に答えません。TypeScript、C、Rust、Go には、リフレクションがほとんどありません。C# と Java では、リフレクションは記述ではなく、生成されたクラスを示します。フィールドの `[MinMax]` の範囲、Map の値の型、対話の状態、カスタム属性は示しません。

このため、ジェネレーターは、各ホストのコードの隣に、**このホストから見たプロトコルの記述**を書きます。これはパッケージ `Meta_` にある読み取り専用のオブジェクトモデルで、自分のコードは他のデータ構造と同じようにそれをたどります。モデルは、ホストの pack と対話について記述が伝えるすべてを、カスタム属性も含めて保持します。カスタム属性によって、記述はアプリケーションのメタデータを運びます。たとえば、フォームでのフィールドのタイトル、その単位、そのウィジェット、そのグループ、ルーティングタグ、保持期間です。

このパッケージの内容は何もワイヤーに載らず、プロトコルの生成されたコードはそれを使いません。このパッケージを使わないプログラムは何も失いません。

**含まれるもの。** このホストに関するデータだけです。その接続、ホストが送信および受信する pack、それらの中に入れ子になった pack です。

| エンティティ | 伝える内容 |
|:--|:--|
| `Host` | 名前、番号、プロジェクトとその定数、ホストの定数、接続<br>その pack（ワイヤー上の ID、パスまたは名前による pack）と列挙型（パスまたは名前による）<br>番号による pack または列挙型<br>属性を持つ各エンティティ |
| `Connection` | 名前、番号、そのホスト、相手側の端のホスト、このホストが左のホストかどうか、UDP、定数、Actor、ドキュメント |
| `Actor` | 名前、番号、同時にアクティブにできるインスタンスの数（0：制限なし、-1：関数のグループ）、RPC メソッドかどうか、定数、状態、ドキュメント |
| `State` | 名前、番号、その Actor、`[ReceiveTimeout]`、`[TransmitTimeout]`、`[Deadline]`、`[Idle]`、定数、分岐<br>この状態でこのホストが主導するかどうか |
| `Branch` | このホストがその pack を送信するか受信するか、pack、次の状態（または `End` / `Close`） |
| `Pack` | 名前、パス（`Server.Welcome`）、ワイヤー上の ID、番号、Value Pack かどうか、そのホスト、拡張する pack、定数、記述の順のフィールド（名前によるフィールド）、ドキュメント |
| `Field` | 名前、位置、その pack、宣言されている pack、宣言に使われたエイリアス（TYPEDEF）、ドキュメント<br>型、null になりうるかどうか、`[MinMax]` の範囲（整数または浮動小数点値の）<br>文字列の最大文字数、decimal の桁数<br>コレクション（配列、Map、Set）とその最大項目数、次元<br>その型の pack または列挙型、Map の値、定数 |
| `Enum` | 名前、パス、番号、基になる型、`[Flags]` かどうか、項目（名前または値による項目）、定数としてのカスタム属性（`constant( name )`）、ドキュメント |
| `Constant` | 名前、型、値（数値、文字列、配列）<br>複数の値を持つ定数は、それらを自身の定数として保持する<br>列挙型の項目は、ドキュメントとカスタム属性（`attribute( name )`）も持つ |

**番号**は、[番号テーブル](#numbers-tables)の番号です。pack の名前を変えたり移動したりしても、pack は番号を保ちますが、ID は変わることがあります。名前の変更後も残す必要があるすべてのデータは、番号に結び付けます。フィールドとプロジェクトには番号がありません。

**定数とカスタム属性。** モデルには、エンティティのすべての定数が含まれます：

- 記述に書かれた定数
- [カスタム属性](#custom-attributes)。ジェネレーターは、これを適用先のエンティティの定数に変えます。

引数が 1 つの属性は、属性の名前を持つ定数を 1 つ与えます。引数が複数の属性は、引数ごとに 1 つの定数を保持する定数を与えます。繰り返された属性は、使用ごとに 1 つずつ、`_0`、`_1`、... を保持します。定数は名前で見つけます。定数は自身の値の型を保ちます。

列挙型とその項目も、自身のカスタム属性を持ちます。列挙型の属性はその定数で、項目の属性はその属性（`attribute( name )`）です。

```csharp
public enum Stage : byte
{
    [Title("in transit"), Lang("zh", "运输中")] in_transit,   // Lang("zh", …) をもう 1 回付けると、Lang は _0, _1 を保持する
    delivered
}

var item  = M.Server.Stage.item( "in_transit" )!;
var title = item.attribute( "Title" )?.asString ?? item.name;                        // "in transit"
var zh    = item.attribute( "Lang" ) is { } lang ? lang.constant( "texts" )!.strings[ 0 ] : null; // "运输中"
```

```csharp
class Message
{
    [Title("Text")] [D(+1000)] string text;
    [Unit("ms")]               long   time;
}

class TitleAttribute : System.Attribute { public TitleAttribute(string text) { } }
class UnitAttribute  : System.Attribute { public UnitAttribute(string name) { } }
```

<details>
<summary>例：任意の pack のフォーム（C#）</summary>

次の C# コードは、ホストの任意の pack のフォームを組み立てます：

```csharp
using M = com.my.company.Meta_;

foreach( var pack in M.Server.host.packs )
    foreach( var field in pack.fields )
    {
        var label = field.constant( "Title" )?.asString ?? field.name;   // [Title]、またはフィールドの名前
        var unit  = field.constant( "Unit" )?.asString;                  // [Unit("ms")] -> "ms"
        switch( field.type )
        {
            case M.Type.Enum:   AddChoice( label, field.@enum!.items );  break; // 列挙型の項目
            case M.Type.String: AddText( label, field.chars );            break; // [D(+1000)] -> 最大 1000 文字
            default:            AddNumber( label, field.min, field.max, unit ); break; // [MinMax] または型の範囲
        }
    }

var message = M.Server.Message;          // 名前による pack。コンパイラーがチェックする
var byId    = M.Server.host.pack( 3 );   // ワイヤー上の ID による pack：検索なし、ID がインデックス
var byPath  = M.Server.host.pack( "Server.Welcome" ); // パスによる。名前だけの場合は、その名前の最初の pack を見つける

foreach( var carrier in M.Server.host.carrying( "Title" ) ) // [Title] を持つすべてのエンティティ：ここではフィールド text
    if( carrier is M.Field f ) Console.WriteLine( $"{f.owner.path}.{f.name}: {f.constant( "Title" )!.asString}" );
```

</details>

**ナビゲーション。** 各検索は直接行われます。ID による pack はインデックスで、次の検索は一度だけ作成されるテーブルを使います：

- パスまたは名前による pack
- 番号による pack または列挙型
- 名前によるフィールド
- 名前または値による列挙型の項目
- 属性を持つエンティティ

プログラムが開始時に記述を組み立てる場合、これらのテーブルはマップです。記述が定数初期化される場合（Rust、C++、C）、ジェネレーターがこれらのテーブルをソートし、検索は二分探索を使います。

ツリーの上方向について、各エンティティは自身の位置を知っています：

- フィールドは自身の pack（`owner`）を知っています。
- pack と接続は、自身のホストを知っています。
- Actor は、自身の接続を知っています。
- 状態は、自身の Actor を知っています。

`carrying` は、その属性を持つすべてのエンティティを返します。順序は、プロジェクト、ホスト、pack とそのフィールド、接続とその Actor と状態です。`constant`、`actor`、`state` は短いリストをたどります。エンティティの定数、接続の Actor、Actor の状態です。少数の項目をたどるほうが、ハッシュによる検索より高速です。

**継承、エイリアス、ドキュメント。** 生成されたコードは記述が組み立てるものを平坦化しますが、モデルはそれを保ちます：

```csharp
class Record { uint time; Key author; }        // Key はエイリアス：class Key { [D(32)] Binary[] TYPEDEF; }
/// 他の人がある人物について知っていること。
class Profile : Record { [D(+64)] string name; // フォームに表示される
}
```

- `Profile.base` は `Record` です。pack がどの pack も拡張しない場合、またはこの記述に含まれない pack を拡張する場合、その pack には基底がありません。
- `Profile.field( "time" ).declared` は `Record` ですが、その `owner` は `Profile` です。これにより、ユーザーインターフェイスは、レコードがどのフィールドを継承し、どのフィールドが自分のものかを表示できます。
- `Profile.field( "author" ).alias` は `"Key"` です。これは、フィールドの宣言に使われたエイリアスのパスです。フィールドはすでにエイリアスの属性を持っており、エイリアスの名前はそのフィールドが何であるかを示します。
- pack、フィールド、列挙型とその項目、接続、Actor の `doc` は、記述のドキュメントをプレーンテキストにしたものです。コメント記号はなく、コードはバッククォートの間に残ります。これは、宣言の上の `///`、または宣言の行末のコメントから来ます。このようなコメントの下で、同じ列にある `//` 行は、そのコメントの続きです。`doc` は、フォームのヒントやビューアーの行として使います。

**場所。** パッケージ `Meta_` は、ホストの生成されたコードの `gen/Meta_` にあります。モデルの型と、ホストの名前の下にあるホストの記述を含みます。各言語は、その言語で一般的な形を受け取ります。

<details>
<summary>各言語での記述</summary>

| 言語 | ホスト `Server` の記述 | 保持の方法 |
|:--|:--|:--|
| C# | `com.my.company.Meta_.Server.host`、`.Message` | 読み取り専用メンバーを持つクラス、リストは `ReadOnlySpan`。最初のアクセス時に一度だけ組み立てる |
| Java | `com.my.company.Meta_.Server.host`、`.Message` | final クラス、変更できないリスト。クラスの読み込み時に一度だけ組み立てる |
| TypeScript | `gen/Meta_/Server.ts`：`Server.host`、`Server.Message` | `readonly` メンバー、数値は `number`（2^53 を超える 64 ビットの境界値は、最も近い `number`）。<br>モジュールの読み込み時に組み立てる。それをインポートしないバンドルには含まれない |
| Rust | `gen::Meta_::Server::host`、`::Message` | `static` テーブル：プログラムのイメージ内にあり、ヒープなし、開始時のコードなし |
| Go | `Meta_.Server.Host`、`Meta_.Server.Message` | `init()` で組み立てる構造体。型 `TypeInt32`、`CollectionMap`、… |
| C++ | `com::my::company::Meta_::Server::host` | 定数初期化されたオブジェクト、リストは `std::span`：開始時のコードなし |
| C | `gen·Meta_·Server·host`、`gen·Meta_·Server·Message` | `const` 構造体、リストはポインターと個数：開始時のコードなし |
| Swift | `com.my.company.Meta_.Server.host` | 不変の `Sendable` クラス、遅延で一度だけ組み立てる |
| Dart | `lib/gen/Meta_/Server.dart`：`host`、`Message` | 不変のクラス、遅延で組み立てる |
| Python | `com.my.company.Meta_.Server`：`host`、`Message` | 読み取り専用プロパティ、リストはタプル。snake_case の名前（`fixed_length`、`max_instances`） |

</details>

ジェネレーターは、モデルの型をモデルと一緒に生成します。それらはランタイムライブラリから来るものではありません。ライブラリにはランタイムだけが含まれます。

関連項目：[pack](#packs)、[Pack Set](#pack-sets)、[接続](#connections)、[ストリーム](#streams)、[記述の再利用](#reusing-descriptions)、[番号テーブル](#numbers-tables)、[カスタム属性](#custom-attributes)。

<a id="hosts-on-microcontrollers"></a>
### マイクロコントローラー上のホスト

C、C++、Rust のホストは、メモリの少ないマシン（たとえばオペレーティングシステムのないマイクロコントローラー）で実行できます。ランタイムライブラリは、ネットワーク部分をシリアル化コアから分けています。その結果、小型ホストはコアだけを使います。自分のコードは、独自の回線でバイトを運びます。UART、無線、または自分のネットワークスタックです。

<a id="the-core-and-the-network-part"></a>
#### コアとネットワーク部分

| 部分 | 含まれるもの | 必要とするもの |
|:-------------|:--------------------------------------------------------------------------------------------------------------------------------------------------|:-----------------------------------------------|
| コア | 受信器と送信器、文字列、コレクション、生成されたコードのハンドラー、トランスポートの `External` インターフェイス | すべてのホスト |
| ネットワーク部分 | イベントループ、TCP とそのサーバーとクライアント、UDP、WebSocket、中継、アドレスの禁止 | ライブラリのトランスポートを使うホストだけ |

対話のロジックには、ネットワーク部分は必要ありません。ロジックは、生成されたコードとコアの中にあります：

- 受信した各 pack の、ワイヤー ID によるディスパッチ
- Actor、その状態と分岐、現在の状態が許可しない pack の拒否
- [ロールと権限](#roles-and-rights)のチェック

生成されたコードは、`External` を通してだけトランスポートにアクセスします。トランスポートが開いているかを問い合わせ、送信側を起こし、障害または中止をそこに報告します。このため、自分のコードが `External` の後ろに置くどの回線の上でも、完全なプロトコルが動作します。

<a id="you-pay-only-for-what-the-description-uses"></a>
#### 記述が使うものにだけコストを払う

ジェネレーターは、記述が宣言するものに対してだけコードを書き、ホストは、ランタイムライブラリのうち自分が使う部分だけを受け取ります：

- pack の生成されたコードには、pack が文字列フィールドを持つ場合にだけ、文字列のコードが含まれます。
- ライブラリのコレクションのうち、ホストは、自分のフィールドの型のコレクションと、すべての接続が使う少数のコレクションを受け取ります。
- 組み込みのステージと暗号、配信保証、Actor グループ、トンネルは、記述がそれらを使う場合にだけ含まれます。
- 状態、Actor インスタンス、RPC インスタンス、関数グループ、ステージのタイマーは、それらを宣言した場合にだけ含まれます。状態を宣言していない接続は、最小限の既定の Actor `Actor0` だけを受け取ります。

<a id="three-ways-to-use-adhoc-on-a-small-host"></a>
#### 小型ホストで AdHoc を使う 3 つの方法

1. **シリアル化だけ。** 接続をまったく使わずに、pack をバイト配列に書き込み、バイト配列から pack を読み取ります。この方法は、pack を保存するため、またはすでに持っているフレーム形式に pack を入れるために使います。
2. **自分の回線の上の接続。** 生成された接続を、自分のコードが実装する `External` の上に置きます。完全な対話のロジック、ロールと権限、送信キューを利用できます。
3. **ランタイムライブラリのトランスポート。** ライブラリの TCP、UDP、WebSocket を使います。この方法には、ソケットを持つオペレーティングシステムが必要です。

<a id="only-serialization-a-pack-to-bytes-and-back"></a>
#### シリアル化だけ：pack をバイトにし、元に戻す

コアには、仮想送信器と仮想受信器があります。これらは、1 つの pack のバイトを pack とバイト配列の間で移動し、接続は必要ありません。バイトは、pack のワイヤー ID、次にそのフィールドです。

| 言語 | バイトへ | バイトから |
|:---------|:--------------------------------------------------------------------------------------------------|:-----------------------------------------------------------------------------------------------------------------|
| C        | `adhoc·connection·transmitter·Virtual`: `Virtual·new`, `set_bytes_src( pack·as_bytes_src )`, `Virtual·read` | `adhoc·connection·receiver·Virtual`: `Virtual·new( id_bytes )`, `set_bytes_dst( pack·as_bytes_dst, id )`, `Virtual·write`, `Virtual·error` |
| C++      | `transmitter::Virtual<S>`: `set_bytes_src( pack )`, `read( MutableBytes )`                         | `receiver::Virtual<D>`: `Virtual( id_bytes )`, `set_bytes_dst( pack, id )`, `write( Bytes )`, `take( )`, `error( )` |
| Rust     | `transmitter::Virtual`: `new( )`, `set_bytes_src( pack )`, `read( &mut [u8] )`, `is_idle( )`, `reset( )` | `receiver::Virtual`: `new( id_bytes )`, `set_bytes_dst( pack, id )`, `write( &[u8] )`, `take( )`, `error( )` |

単独で送られる pack は、ワイヤー ID を 1 バイトで書きます。このため、`id_bytes` には `1` を渡します。接続の受信器の `ID_BYTES` は使わないでください。Actor またはヘッダーを持つ接続では、ID がそれらのビットも運ぶので、この定数は大きくなります。

`read` の呼び出しは、自分の配列に収まるだけのバイトを書き込みます。配列は、pack の最大の固定フィールドグループを保持できる必要があります。そうすれば、任意の大きさの pack がその配列を通ります。

<a id="a-connection-over-your-own-link"></a>
#### 自分の回線の上の接続

生成された接続は、何が自分のバイトを運ぶかを知りません。自分のトランスポートが `External` を実装し、自分のループがバイトを移動します：

1. 生成された接続を作成します。
2. 自分の回線に対して `External` を実装します。7 つのメンバーが必要で、他のメンバーには既定値があります。
3. 接続を自分の `External` の上に置きます。
4. 回線からバイトが届いたら、それを接続の受信器に渡します。
5. `External` が `wake_transmit` の呼び出しを受けたら、送信器からバイトを読み取り、回線で送信します。
6. 回線のオープンとクローズを接続に報告します。

`External` の 7 つの必要なメンバーは、`is_open`、`wake_transmit`、`abort`、`receive_timeout`、`set_receive_timeout`、`transmit_timeout`、`set_transmit_timeout` です。`is_open` が false を返している間、接続は各送信を拒否します。C では、`External` のテーブルには、トランスポートの有効期間を管理するスロットもあり、ヘッダーはそれらを必須として示しています。

新しい接続の引数は、2 のべき乗として表した送信キューの大きさです。たとえば、`[SendQueue(8)]` には `3` です。C と Rust では、自分の回線でこの値を自分で渡します。C++ では、コンストラクターは既定で `[SendQueue]` の値を使います。

送信器での `read` の呼び出しは、次を返します：

- 正の数：書き込んだバイト数
- `0`：pack が開始され、さらに空きを待っている
- 負の数：送信するものがない

`External` の既定の `deadline` は `0` を返します。その場合、接続はステージの待ち時間も Actor インスタンスの期限も計時しません。記述が [`[ReceiveTimeout]`](#connection-timeouts-transmittimeout-and-receivetimeout)、`[Deadline]`、`[Idle]` を使う場合は、`deadline` をオーバーライドし、自分のタイマーから接続の `on_deadline( now )` を呼び出します。

シリアル回線では、接続と回線の間にフレーミング層も置きます。破損したバイトの後、失われる pack は 1 つだけです（[シリアル回線と高速な復旧：フレーミング](#serial-links-and-fast-recovery-framing)）。

<details>
<summary>C、C++、Rust での自分のトランスポートの呼び出し</summary>

| ステップ | C | C++ | Rust |
|:----------------------------|:------------------------------------------------------------------------------------------|:--------------------------------------------------------------------------------------|:----------------------------------------------------------------------|
| 接続を作成する | `Connection·new( power_of_2 )`、または自分のプログラムのメモリ上で `Connection·init` | `Connection( power_of_2 )`、既定では `[SendQueue]` の値 | `Connection::new( power_of_2 )`、`Arc<Connection>` |
| インターフェイス | `adhoc·Connection·External`：テーブル `adhoc·Connection·External·Vtbl` と自分のコンテキスト。ヘッダーが必須と示していないスロットは `NULL` にできる | `org::unirail::AdHoc::Connection::External`：7 つの純粋仮想メソッド | トレイト `External`：既定の実装のない 7 つのメソッド |
| 接続をその上に置く | `Connection·set_ext_connection( conn, ext )`。以前のトランスポートを返すので、それを解放する | `conn->External( transport )`、`std::optional` の中の `std::shared_ptr< const External >`。以前のトランスポートを返す | `conn.set_ext_connection( Some( ext ) )` |
| 受信器と送信器 | 自分のプログラムが作成する：生成された `Receiver·init_host( conn )` から得たホストと `ID_BYTES` で `adhoc·connection·receiver·Receiver·init` または `boxed`、そして `adhoc·connection·transmitter·Transmitter·boxed( Connection·as_txhost( conn ) )`。次に `as_bytes_dst` と `as_bytes_src` | 接続の `rx::Receiver` と `tx::Transmitter` | `conn.attach_bytes( keys )` が両方を返す |
| 受信したバイト | `adhoc·BytesDst·on_bytes( dst, bytes, len )` | `on_bytes( Bytes )` | `on_bytes( &[u8] )` |
| 送信するバイト | `adhoc·BytesSrc·read( src, buf, len )` | `read( MutableBytes )` | `read( &mut [u8] )` |
| オープン、クローズ、イベント | `Connection·on_open`、`Connection·on_close`、`Connection·on_external_event( conn, event )` | `OnOpen( )`、`OnClose( )`、`OnExternalEvent( event )` | `on_open( )`、`on_close( )`、`on_external_event( event )` |

C++ と Rust では、生成された接続ファイルが、これらのステップをコメントで説明しています。C では、生成された `ConnectionTCP.c` が、`attach` の中で TCP に対して同じステップを実行します。

</details>

<a id="the-size-of-the-sending-queue-sendqueue"></a>
#### 送信キューの大きさ：`[SendQueue]`

送信キューの各スロットは 1 つの pack を保持するので、接続のメモリはスロットの数とともに増えます。小型ホストでは、接続に小さいキューを宣言します：

```csharp
[SendQueue(8)]
interface Link : Connects<Sensor, Gateway> { … }
```

- ジェネレーターは、数を次の 2 のべき乗に切り上げます。制限は 2 と 1 048 576 です。
- `[SendQueue]` がない場合、キューは 128 個の pack を保持します（TypeScript と Dart では 32 個）。
- キューがいっぱいのとき、`send` は false を返します。
- `[SendQueue]` は接続に属します。AdHocAgent は、Actor に付いた `[SendQueue]` を拒否します。

<a id="build-settings-for-a-small-target"></a>
#### 小型ターゲットのビルド設定

**C。** `network/failure.c` を除き、`lib/network` の `.c` ファイルを使わずにコアをコンパイルします。生成されたコードは、このフォルダーから 2 つのヘッダーをインクルードします：

- `network/failure.h`（そのコードは `network/failure.c` にある）
- `network/TCP/external_connection/event.h`（型、定数、インライン関数だけ）

生成された `ConnectionTCP` ファイルとデモは除外します。ライブラリの CMake ファイルはフォルダー全体をコンパイルし、スレッドを必要とします。このため、自分のファイルのリストを使います。

| マクロ | 既定値 | 変わること |
|:-----------------------|:-----------------------------------------|:----------------------------------------------------------------------------------------------------|
| `ADHOC_SINGLE_THREAD`  | `0` | `1`：ロックなし、アトミック操作の代わりに通常のメモリアクセス、スレッドローカルデータなし |
| `ADHOC_CACHE_LINE`     | `64` | `0`：キャッシュラインへのパディングなし |
| `ADHOC_SMALL_CODE`     | `0` | `1`：強制インライン関数なし、コードが小さくなる |
| `ADHOC_PANIC_ABORT`    | `0` | `1`：panic でプログラムが終了する。`setjmp` と `longjmp` はリンクされない |
| `ADHOC_STDIO`          | オペレーティングシステムがある場合は `1`、それ以外は `0` | `0`：ランタイムは、フック `adhoc·set_print_hook` を通してだけ出力する |
| `ADHOC_OS_SYNC_PORT`   | なし | 自分の RTOS のロックのヘッダー。オペレーティングシステムがない場合は、`ADHOC_SINGLE_THREAD` またはこのマクロを設定する |
| `ADHOC_IRQ_OFF( )`, `ADHOC_IRQ_ON( m )` | Cortex-M では PRIMASK マスク | ハードウェアのサポートなしでアトミック操作を実現する割り込みマスク。2 つ目のコアは保護しない |

コアは、`malloc`、`calloc`、`aligned_alloc`、`free`、`abort`、`memcpy`、`memmove`、`strlen` を使います。`printf` もクロックも必要ありません。

**C++。** `lib/network`、`lib/adhoc/thread.cpp`、生成された `ConnectionTCP` ファイル、デモを使わずにコンパイルします。ライブラリの CMake ファイルは、`ADHOC_SINGLE_THREAD` があってもスレッドを必要とします。このため、自分のファイルのリストを使います。ライブラリには、C++23 と、クロック `std::chrono::steady_clock` と `std::chrono::system_clock` が必要です。

| CMake オプション | 既定値 | 変わること |
|:--------------------------|:--------|:------------------------------------------------------------------------------------------------------|
| `ADHOC_SINGLE_THREAD=ON`  | `OFF` | ロックなし、スレッドローカルデータなし、アトミック操作なし。ライブラリのイベントループを使わないホスト専用 |
| `ADHOC_NO_EXCEPTIONS=ON`  | `OFF` | `-fno-exceptions -fno-rtti`：エラーは panic になる。ネットワークエンジン、配信保証、トンネル、ファイルは使用できない |
| `ADHOC_STACKTRACE=ON`     | `OFF` | 障害の出力に含まれる呼び出しのトレース：`std::stacktrace`、約 70 KB のコード |

ライブラリは、`operator new` を通してメモリを取得します。`ADHOC_NO_EXCEPTIONS` では、自分のグローバルな `operator new` と `operator delete` を用意します。たとえば `malloc` の上に作り、メモリがないときは `AdHoc::panic` を使います。libstdc++ の `operator new` は例外をスローし、スタックアンワインダーをリンクします。ランタイムの出力は、`set_print_hook` と `set_panic_hook` で設定します。panic は常に `std::abort` で終わります。

**Rust。** ターゲット `target_os = "none"` では、ライブラリは次のモジュールを自動的に除外します：ネットワーク、ステージと暗号、配信保証、Actor グループ、トンネル。ライブラリは `core` と `alloc` を使います。自分のプログラムは次を用意します：

- `#![no_std]`、`extern crate alloc;`、`#[global_allocator]`、`#[panic_handler]`
- `adhoc::sys::set_clock` を通したクロック、`adhoc::sys::set_print` を通した出力

ライブラリのロックはスピンロックで、割り込みをマスクしません。接続は、一度に 1 つのコンテキストから使います。アトミックなコンペアアンドスワップを持たない Cortex-M0 では、`atomic-cas` を持つターゲットを使い、`__sync_*` 関数を自分で用意します。このようなターゲットは、JSON で書いた自分のターゲット記述で、nightly Rust が必要です。ホストの生成された `README.md` には、小型ターゲット用のビルドプロファイルがあります：`opt-level = "z"`、`lto = "fat"`、`codegen-units = 1`、`panic = "abort"`。

**3 つの言語すべてで**、組み込みのステージ（`[Zstd]`、`[ChaCha20]`、`[Envelope]`、`[Noise]`）は、ランタイムがオペレーティングシステムを通して読み込むネイティブライブラリを使います。オペレーティングシステムのないホストでは、これらのステージは使用できません。

<a id="memory-and-code-size"></a>
#### メモリとコードサイズ

ランタイムは、接続を設定するときと、最初の pack がその接続を通るときに、少数の割り当てを行います。その後は、64 バイトより大きい pack でも、送信と受信で割り当ては行われません。自分のコードは、引き続きメモリを割り当てることがあります。たとえば、自分が作成する文字列のためです。C では、接続を自分のプログラムのメモリに置くこともできます。静的ブロック上の `Connection·init` です。その場合、割り当てられるのは送信キューだけです。

<details>
<summary>Cortex-M での最小ホストのサイズ</summary>

ホストは、独自のトランスポートと `[SendQueue(8)]` を持つ接続を 1 つ持ちます。その pack には、文字列、配列、`Set` と `Map` のフィールド、pack ヘッダーがあり、ホストは状態を持つ 10 個の Actor（RPC を含む）を持ちます。コードは、AdHoc と、バイトを移動する小さいループの `.text` セクションです。C ライブラリと C++ ライブラリは含みません。1 KB は 1 000 バイトです。すべての C ビルドは `ADHOC_SINGLE_THREAD=1` と `ADHOC_CACHE_LINE=0` を使います。C のスタックは、C ライブラリのヘッダーを使ったビルドの値です。`-ffreestanding` では、受信パスは 992 バイト、`ADHOC_PANIC_ABORT=1` では 744 バイトを使います。

| 言語 | ビルド | Cortex-M4 でのコード | Cortex-M0 でのコード | 受信パスのスタック | 送信パスのスタック |
|:---------|:--------------------------------------------------------|:------------------|:------------------|:--------------------------|:---------------------------|
| C        | `-Os`                                                   | 60.4 KB           | 58.3 KB           | 808 バイト | 444 バイト |
| C        | `-Os`, `ADHOC_PANIC_ABORT=1`                            | 60.2 KB           |                   | 560 バイト |                            |
| C        | `-Oz`, `ADHOC_SMALL_CODE=1`, `ADHOC_PANIC_ABORT=1`      | 52.8 KB           |                   |                           |                            |
| C++      | `ADHOC_SINGLE_THREAD`, `ADHOC_NO_EXCEPTIONS`            | 91.6 KB           | 97.8 KB           | 736 バイト | 488 バイト |
| Rust     | `opt-level = "z"`                                       | 53.9 KB           | 61.3 KB           | 712 バイト | 560 バイト |

Rust の接続 1 つのメモリは約 2.1 KB です。C の接続の受信器のメモリは 688 バイト、送信器のメモリは 288 バイトです。

</details>

---

<a id="connections"></a>
## 接続

*モデル：プロジェクト → ホスト → **接続** → Actor → 状態 → 分岐 → pack → フィールド*

**接続**は、2 つのホストの間の通信を静的に定義したものです。つまり、2 つのホストが互いに送信するすべてのデータのための型付きの経路です。pack のやり取り、状態遷移、RPC 呼び出しは、すべて接続の中で宣言します。

この章では、次のことを説明します：

- 接続の宣言方法
- 接続をホストのペアに結び付ける規則
- 他の接続から接続を合成する方法
- 実行時に接続が何であるか
- 接続の 2 つのタイムアウト

接続の*内部*にあるものは、[Actor、状態、分岐](#actors-states-branches)で説明します。

![上段は記述です。左にホスト Client、右にホスト Server があり、「interface Session : Connects<Client, Server>」という 1 つのボックスで結ばれています。ラベル L と R は、1 番目と 2 番目の型引数を示します。接続のボックスには横方向のレーンがあり、本体の状態を持つ接続自身の Actor（Actor0）、名前付きの Actor、RPC Actor を表します。各レーンには小さな状態のボックスがあります。二重矢印には「両方向の pack」というラベルがあります。下段は、1 つのホストでの実行時の様子です。External というラベルのトランスポートのボックスには、TCP、WebSocket、トンネルエンドポイント、Close ()、Abort ()、2 つのタイムアウトが並んでいます。External (ext) / External (null) は、トランスポートを、Internal というラベルの生成された Connection のボックスに結び付けます。このボックスは送信器、受信器、Actor を持ちます。矢印は、トランスポートのイベントを OnExternalEvent (connection, event) に運びます。OnExternalEvent は、各イベントを最初に Actor に渡し（1）、次に自分のコードである Connection.OnEvent.handlers に渡します（2）。OnOpen () と OnClose () は、ネットワーク接続ごとに 1 回ずつ発生します。補足：接続がどのポートまたはソケットを使うかは、デプロイで決まります。](docs/img/dev-11-connection-anatomy.ja-JP.svg)

<a id="what-a-connection-is"></a>
### 接続とは

接続インターフェイスの本体は、その接続の**プロトコルフロー**を定義します。フローは、各状態で各側が送信できる pack と、対話を別の状態に移す pack を宣言します。フローは [Actor、状態、分岐](#actors-states-branches)から組み立てます。これらが合わさって、Actor ごとに 1 つの状態マシンになります。本体が宣言するのは、各側が送信するものだけです。ある側は、現在の状態で相手側が送信できる pack を受信できます。

接続はソケットについて何も定めません。接続が自分専用のポートを持つか、ホストの他の接続とポートを共有するかは、デプロイで決まります。[多重化](#multiplexing)を参照してください。

<a id="declaring-a-connection"></a>
### 接続を宣言する

接続は、プロジェクトのインターフェイスの中に直接宣言する C# のインターフェイスで、最初の基底は `org.unirail.Meta.Connects<L, R>` です。1 番目の型引数が**左**ホスト、2 番目が**右**ホストです。どちらもホスト（`Host` を実装する `struct` 型）である必要があります。分岐はこの役割を使います。各分岐は、その pack を送信するのが左ホストか右ホストかを示します。

```csharp
using org.unirail.Meta;

namespace com.example.shop
{
    public interface Shop
    {
        class Order { long id; }

        /// <see cref="InCS"/>
        struct Server : Host
        {
            public class Receipt { long id; long total_cents; }
        }

        /// <see cref="InTS"/>
        struct Client : Host { }

        interface Session : Connects<Client, Server>
        {
            [l____________<Order>]
            [____________r<Server.Receipt>]
            struct Open { }
        }
    }
}
```

この例では、`Client`（左）が `Order` を送信し、`Server`（右）が `Receipt` を送信します。ホストは、必要なだけ多くの接続に参加できます。接続は、プロジェクトのどこで宣言された pack でも運べます。別のホストの本体で宣言された pack も運べます。次の実例は、多くの接続に参加する 1 つのホストを示します。各接続は状態を 1 つだけ持ち、遷移はありません。

<details>
<summary>例：多くの接続を持つ 1 つのホスト</summary>

```csharp
interface TrialCommunicationActor : Connects<FrontendServer, TrialClient>{
    // FrontendServer → TrialClient
    [l____________<(Point3,
                         Root,
                         TrialClient.TrialClientPack)>]
    // TrialClient → FrontendServer
    [____________r<(Point3,
                         TrialClient.TrialClientPack)>]
    struct Start { }
}

interface CommunicationActor : Connects<FrontendServer, FullFeaturedClient>{
    // FrontendServer → FullFeaturedClient
    [l____________<(Point3,
                         Root,
                         TrialClient.TrialClientPack,
                         FullFeaturedClient.Login,
                         FullFeaturedClient.FullFeaturedClientPack)>]
    // FullFeaturedClient → FrontendServer
    [____________r<(Point3,
                         TrialClient.TrialClientPack,
                         FullFeaturedClient.FullFeaturedClientPack)>]
    struct Start { }
}
```

`TrialClient.TrialClientPack` は `TrialClient` ホストで宣言されていますが、`FrontendServer`-`FullFeaturedClient` の接続でも運ばれます。

</details>

<a id="rules-for-declaring-a-connection"></a>
#### 接続を宣言する規則

| 規則 | 守られない場合の AdHocAgent の動作 |
|:--|:--|
| 接続はプロジェクトのインターフェイスの中に直接宣言する | エラー：「The connection ... (...) is declared inside another declaration: declare it directly in the project.」 |
| `Connects<L, R>`（または `VirtuallyConnects<L, R, PATH>`）が**最初の**基底インターフェイスである | エラー：「The connection ... (...) has `Connects<…>` after other bases: it goes first, the bases it is composed from follow it」 |
| `L` と `R` はホストである | C# コンパイラーが型引数を拒否する |
| 接続（仮想接続を除く）は、少なくとも 1 つの状態を持つ Actor を少なくとも 1 つ持つ | エラー：「The connection ... (...) has no state: declare at least one in its body.」[Actor、状態、分岐](#actors-states-branches)を参照してください。 |
| ルートプロジェクトは少なくとも 1 つの接続を持つ | エラー（終了コード 45）：「The description declares no connection, so there is nothing to generate.」 |
| 2 つのホストを結ぶ接続は、物理接続 1 つと仮想接続 1 つまで | エラー。次のセクションを参照してください。 |

```csharp
public interface Shop
{
    struct Server : Host
    {
        interface Admin : Connects<Client, Server> { }            // ✗ ホストの中：エラー
    }

    interface Session : Chat.Talk, Connects<Client, Server> { }    // ✗ 別の基底の後に Connects<>：エラー

    interface Session : Connects<Client, Server>, Chat.Talk { }    // ✓ Connects<> が最初で、プロジェクトの中に直接ある
}
```

接続の本体には、次のものを含めることができます：

* 状態：分岐属性を持つ空の `struct`
* Actor と RPC メソッド。[Actor、状態、分岐](#actors-states-branches)と [Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください。
* ヘッダー pack：`HeaderFor<...>` を実装するクラス。[pack から pack を組み立てる](#building-packs-from-packs)を参照してください。
* `Resumable<HOST, PACKS>` インターフェイス。これはここで**だけ**宣言できます（[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) を参照してください）。
* 状態と Actor のモディファイアー。インターフェイスとして宣言します。

接続の本体にあるその他の宣言は、AdHocAgent がすべて拒否します（終了コード 22）。

| 宣言 | エラー |
|:--|:--|
| ヘッダーではないクラス（たとえば通常の pack、`class X : Modify<SomeHeader>`） | 「The class '...' (...) is declared inside the connection .... Inside a connection a class is a header only (`class X : HeaderFor<Pack>`): move '...' out of the connection body.」 |
| 列挙型 | 「The enum '...' (...) is declared inside the connection .... Move it out of the connection body.」 |
| 状態ではない構造体 | 「'...' (...) is declared inside the connection ...: a connection body holds its actors, states and RPC methods only. Move '...' out of it.」 |

pack は接続の外で宣言し、接続の分岐から参照します。

```csharp
interface Session : Connects<Client, Server>
{
    class Order { long id; }       // ✗ 接続の本体にある pack：エラー（終了コード 22）

    [l____________<Order>]
    struct Open { }
}

class Order { long id; }           // ✓ pack はプロジェクトの中（またはホストの中）に置き…

interface Session : Connects<Client, Server>
{
    [l____________<Order>]         // …分岐からは参照するだけ
    struct Open { }
}
```

<a id="one-connection-per-pair-of-hosts"></a>
### ホストのペアごとに 1 つの接続

2 つのホストの間に置けるのは、物理接続の `Connects<>` が**最大 1 つ**、仮想接続の [`VirtuallyConnects<>`](#virtual-connections-and-relays) が**最大 1 つ**です。ホストの順序は問いません。`Connects<A, B>` と `Connects<B, A>` は同じペアを結びます。同じペアの間に同じ種類の接続を 2 つ置くと、エラーになります。

> The hosts A and B are joined by more than one physical connection: ... A pair of hosts may be joined by at most one physical and one virtual connection, in either host order.

各種類の接続は、常に 1 つで足ります：

- 接続は**両方向**の pack を運びます。
- 任意の数の Actor が、同時にその接続上で独立した対話を行えます。
- 仮想接続は、その経路上で最大 `MaxTunnels` 個の同時トンネルをすでに運びます。そのため、同じ 2 つのホストの間で並列のトンネル宣言は必要ありません。[仮想接続と中継](#virtual-connections-and-relays)を参照してください。

```csharp
interface Orders   : Connects<Client, Server> { /* ... */ }
interface Payments : Connects<Server, Client> { /* ... */ }   // ✗ 同じペアを逆の順序で結ぶ：エラー

interface Session : Connects<Client, Server>                  // ✓ 接続は 1 つ、対話ごとに 1 つの Actor
{
    interface Orders   : Actor { /* ... */ }
    interface Payments : Actor { /* ... */ }
}
```

1 つのペアの物理接続と仮想接続は、2 つの異なる経路であり、重複ではありません。2 つの参加者は、直接対話するか、3 番目の参加者を経由して対話します（[ルート上の複数の位置にある 1 つのホスト型](#a-host-type-at-several-places-of-the-route)）。

```csharp
interface Link    : Connects<Participant, Participant> { /* ... */ }                       // ✓ 直接
interface Relayed : VirtuallyConnects<Participant, Participant, Participant> { /* ... */ } // ✓ 中継する参加者を経由
```

<a id="connecting-two-hosts-of-one-type"></a>
### 同じ型の 2 つのホストを接続する

ホストはプログラムの**型**であり、1 つのプロセスではありません。同じ型の 2 つのホストが互いに対話する必要がある場合があります。典型的な例は、他のブローカーのデータをコピーするブローカー、ゴシッププロトコルを使うクラスターのノード、メッシュ内のピアです。この場合は、両側にその型を持つ接続を宣言します。

```csharp
/// <see cref='InJAVA'/>
struct Broker : Host
{
    public class Append { long offset; [D(+4096)] string record; }
    public class Ack    { long offset; }
}

[ReceiveTimeout(30)]
interface InterBroker : Connects<Broker, Broker>
{
    [l____________<Broker.Append>]
    [____________r<Broker.Ack>]
    struct Replicating { }
}
```

ジェネレーターはその型のコードを 1 回だけ生成し、このコードが接続の**両端**を持ちます：

- コードは、接続が運ぶすべての pack を送信し、受信します。
- 各状態マシンは、左の分岐と右の分岐の両方を実行します。
- コードは、すべての RPC を呼び出し、応答します。

それでも、各ソケットには呼び出し元と受け入れ側があります。**発信した**ホストが**左**側、**受け入れた**ホストが**右**側です。呼び出し元は宣言が左側に割り当てた pack を送信し、受け入れ側は右側の pack を送信します。これにより、状態マシン、RPC の役割、ヘッダーの方向の意味が保たれます。この例では、発信したブローカーが `Append` を送信し、受け入れたブローカーが `Ack` で応答します。

実行時に生成されたコードが知るのは、Actor インスタンス ID 空間のどちらの半分が自分のものか、という 1 つのことだけです。発信したホストは左半分を使い、受け入れたホストは右半分を使います。その結果、1 つのソケットの両端が同時に作ったインスタンスが同じ ID を得ることはありません。分割はソケットが接続したときに 1 回だけ決まり、各 pack には何も追加しません。

![2 つのプロセスのボックスが、ホスト Broker の同じ生成モジュールを実行しています。左のプロセスには「発信した → 左側」、右のプロセスには「受け入れた → 右側」というラベルがあります。1 つのソケットが両者を結びます。Append は左のプロセスから右のプロセスへ送られ、Ack が戻ります。各プロセスの下のバーは、Actor インスタンス ID 空間を 2 つの半分に分けて示します。左のプロセスは左半分を使い、右のプロセスは右半分を使います。注記：これはソケットが接続したときに 1 回だけ決まり、各 pack には何も追加されません。](docs/img/dev-11-two-hosts-one-type.ja-JP.svg)

規則と結果：

* `Connects<X, X>` は、プログラムが自分自身に接続することでは**ありません**。ホスト型 `X` の 2 つの**異なるインスタンス**をソケットで結びます。つまり、同じ生成されたコードを実行する 2 つのプロセスで、通常は 2 台のコンピューター上にあります。
* `Connects<X, X>` は、ペア `(X, X)` の唯一の接続です。
* 発信する側のためだけに 2 つ目のホスト型（`BrokerPeer`）を作ら**ないでください**。1 つのプログラムに 2 つの生成モジュールができ、それらの生成されたクラスは同じ名前を持つので、両方を一緒に読み込むことができません。
* 仮想接続も、同じ型の 2 つのホストを結べます。`VirtuallyConnects<Peer, Peer, Relay>` は、中継を経由しなければ互いに到達できないピアを接続します。トンネルは、同じ種類の 2 つの物理区間を通って、あるホストから同じ型の別のホストへ向かいます：`Peer → Relay → Peer`、つまり `PeerToRelay` を 2 回通ります。この場合も、トンネルを開いた側が左側です。[仮想接続と中継](#virtual-connections-and-relays)を参照してください。
* **両方のホストが同時に 1 つのトンネルを開くことがあります。** この場合、両方のホストが `THIS_CONNECT` を受け取り、Actor インスタンス ID の左半分を使います。そのため、2 つの異なるインスタンスが同じ ID を得ることがあります。ランタイムには、どちらの端がどちらかを判別できません。アプリケーションは、両端が知っている情報から判別できます。その情報とは、自身のアドレスと、相手側の端のアドレスである `tunnel_id` です。`MaxTunnels` が 1 より大きい、同じ型の 2 つのホストの仮想接続では、起動時に生成された `Tunnel` 型に関数 `side( tunnel_id, carrier )` を設定します。この関数はトンネルの `remote` を返します。左側なら `false`、右側なら `true` です。関数は、2 つの端で異なる答えを返す必要があります。

  ```java
  // Java、C#：静的フィールド。小さいアドレスが左側
  Connection.Tunnel.side = ( tunnel_id, carrier ) -> my_address > tunnel_id;
  ```

  関数は、新しいトンネルごとに 1 回実行されます。実行されるのは、この側がトンネルを開いたとき、または遠端からのフレームが先に到着したときです。どちらの場合も、規則が左とするホストは左のままです。関数は各 pack に処理を追加しません。関数を設定しない場合は、接続イベントが側を選びます。

  ルーターが `dst.here()` を返す場合、**トンネルは中継ホスト自身で終わることがあります**（[中継ホスト上：Relay とそのルーター](#on-a-relay-host-the-relay-and-its-router)を参照してください）。このようなトンネルはキーを付け替える中継を通らないので、両端は同じ `tunnel_id` を見ます。両端で、中継ホストのルーターが自分用に確保している番号をトンネルに与えます。たとえば、中継 `R` が `Tunnel.of( R, link_to_B )` を開き、`B` が `R` で応答します。このとき `R` では、`tunnel_id` は遠端のアドレスではなく、`R` 自身のアドレスです。このため、上の規則は遠端を搬送接続から取得する必要があります。

  ```java
  // ✗ R では tunnel_id == my_address：両端とも false を返し、両方が左になる
  Connection.Tunnel.side = ( tunnel_id, carrier ) -> my_address > tunnel_id;
  // ✓ 中継するホストへのトンネルの遠端は、搬送接続の反対側の端にあるホスト
  Connection.Tunnel.side = ( tunnel_id, carrier ) -> my_address > ( tunnel_id == my_address ? peer_of( carrier ) : tunnel_id );
  ```

  `peer_of` は自分で用意する検索処理です。搬送接続の反対側の端にあるホストが、その接続上で（たとえば hello pack で）報告したアドレスを返します。`B` の番号でトンネルを開くと（`Tunnel.of( B, link_to_B )`）、トンネルは壊れます。`B` は `B` の番号で応答し、`R` のルーターはその応答を、応答が届いた接続を通って `B` に送り返します。

  | 言語 | 設定方法 |
  |:--|:--|
  | C#、Java | 静的フィールド `Connection.Tunnel.side`。`null`：未設定 |
  | TypeScript | 静的フィールド `Tunnel.side`。`undefined`：未設定 |
  | Dart | 静的フィールド `Connection_Tunnel.side`。`null`：未設定 |
  | Go | `Connection_Tunnel_side( fn )`。`nil`：未設定。`carrier` は接続の `Tunnels_<VirtualConnection>` |
  | Rust | `Tunnel::side( f )`：最初の接続の前に 1 回だけ。2 回目の呼び出しは何も変更しない |
  | Swift | `Tunnel.side( f )`。`nil`：未設定 |
  | C++ | `Tunnel::side( fn )`。空：未設定 |
  | C | `gen·<VirtualConnection>·Tunnel·side( fn, ctx )`、最初の接続の前に設定。`fn( tunnel_id, carrier, ctx )`。`NULL`：未設定 |
  | Python | `Tunnel.side( fn )`。`None`：未設定。`fn` が例外をスローすると、ランタイムがそれを報告し、トンネルは左側になる |
* 同じ型の 2 つのホストの接続では、trim エンドポイント `IfSendingFrom<Host, Connection>` が 2 つの区間を指定します。[trim](#trims) を参照してください。多重化ポートでは、このような接続は共有ホストの型の uid で開きます。[多重化](#multiplexing)を参照してください。
* **状態内の各 pack には 1 つの意味だけを持たせます。** 各端は両側が送信するものを受信し、pack を送信側ではなく ID だけで識別します。その結果、1 つの状態の中で、ある pack を左側からの遷移と右側からの据え置きの両方にすることはできません。AdHocAgent はこのような状態を拒否し、その pack の名前を示します。意味ごとに別の pack を用意します。つまり、状態にとどまるリクエストと、状態を終わらせる pack です。

```csharp
interface Mesh : Connects<Node, Node>
{
    interface Call : Actor
    {
        int Actor.MaxActiveInstances => 1;

        [L____________<Talking, Node.Ring>]
        struct Start { }

        [____________r<Node.HangupRequest>]   // 右側が要求する
        [L____________<End, Node.Hangup>]     // 左側が終わらせる。ここに [____________r<Node.Hangup>] を置くと拒否される
        struct Talking { }
    }
}
```

<a id="composing-connections-and-swaphosts"></a>
### 接続の合成と SwapHosts

接続は別の接続の状態を取り込めるので、状態を書き直す必要はありません。通常、取り込み元はインポートしたプロジェクトの接続です。プロジェクトのインポート方法は、[記述の再利用](#reusing-descriptions)で説明します。

```csharp
// Office.cs
using org.unirail.Meta;

namespace com.example.office
{
    public interface Office : Chat
    {
        class Command { [D(+100)] string text; }

        /// <see cref='InCS'/>
        struct Guest : Host { }

        /// <see cref='InJAVA'/>
        struct Bot : Host { }

        // Guest は Member の役割を担う。Talk での Member と同じく、左ホストである。
        interface GuestTalk : Connects<Guest, Chat.Hub>, Chat.Talk
        {
            [l____________<Command>]
            struct Commands { }
        }

        // ここではハブが「左」ホスト：SwapHosts が Talk を反転させるので、Hub は引き続き応答し、Bot が Member の役割を担う。
        /// <see cref='SwapHosts{Chat.Talk}'/>
        interface BotTalk : Connects<Chat.Hub, Bot>
        {
            [____________r<Command>]
            struct Commands { }
        }
    }
}
```

<details>
<summary>インポートされるプロジェクト Chat.cs</summary>

```csharp
// Chat.cs
using org.unirail.Meta;

namespace com.example.office
{
    public interface Chat
    {
        class Say  { [D(+500)] string text; }
        class Seen { long message_id; }

        /// <see cref='InTS'/>
        struct Member : Host { }

        /// <see cref='InJAVA'/>
        struct Hub : Host { }

        interface Talk : Connects<Member, Hub>
        {
            [l____________<Say>]
            [____________r<Seen>]
            struct Chatting { }
        }
    }
}
```

</details>

`GuestTalk` は、自身の状態 `Commands` に加えて、`Talk` の状態 `Chatting` のコピーを得ます。`Guest` は `Say` と `Command` を送信し、`Hub` は `Seen` を送信します。`BotTalk` は、側を入れ替えた同じ状態を得ます。`Hub`（今度は左）が `Seen` を送信し、`Bot`（右）が `Say` と `Command` を送信します。

合成の形式：

| 形式 | 書く場所 | 効果 |
|:--|:--|:--|
| 基底接続 `interface C : Connects<L, R>, Base` | 基底リストの `Connects<>` の後 | `Base` 自身の Actor の状態（その本体に直接宣言された状態）が、`C` 自身の Actor にコピーされる |
| `SwapHosts<Base>` | 接続のドキュメントコメントに `<see cref='SwapHosts{Base}'/>` として | 同じコピーだが、コピーされた各状態の左右の分岐が入れ替わる |
| 別の接続の 1 つの状態 | 接続のドキュメントコメントに `<see cref='Base.State'/>` として | その状態だけがコピーされる |
| `X<Base.State>` | 基底リストの、状態を取り除く対象の基底の後 | そのコピーされた状態が除外される |
| `<see cref='Base.State'/>-` | 接続のドキュメントコメント | そのコピーされた状態がやはり除外される。ドキュメントコメントは基底リストの後に読まれる |

規則：

* `Connects<>` は最初の基底のままです。接続の合成元の基底は、その後に置きます。それらの後に `Connects<>` を書くと、AdHocAgent は停止します：「The connection … has `Connects<…>` after other bases: it goes first」。
* AdHocAgent がコピーするのは、基底自身の Actor の状態だけです。基底の名前付きの Actor と RPC メソッドはコピーしません。これらは、合成した接続自体に宣言します。
* 合成した接続は、自身の状態を必要としません。コピーされた状態がその接続の状態です。基底はどこに宣言してもかまいません。このプロジェクトの中で合成した接続の前でも後でもよく、拡張したプロジェクトの中でもかまいません。
* コピーされた状態と接続自身の状態は、1 つの Actor になります。このため、これらは合わせて 1 つの有効な状態マシンになる必要があります。つまり、すべての状態が独立しているか、連結した状態の 1 つのチェーンです。[Actor、状態、分岐](#actors-states-branches)を参照してください。
* ホストのペアごとに 1 つの接続という規則も適用されます。合成した接続は、他のどの接続も結んでいないペアを結びます。

合成は、別のホストのペアの間に別の接続を作ります。既存の接続そのものを変更するには、接続モディファイアー `Modify<Connection>` または `Modify<TargetConnection, L, R>` を書きます（[接続の Modify<>](#modify-for-connections) を参照してください）。接続モディファイアーは、次の変更を行えます：

- Actor、RPC メソッド、状態を追加する
- 状態を削除する
- 接続の属性を置き換える
- 接続に別のホストを与える

接続の状態マシンを別のホストの間でも使うには、上のように、その接続から自分の接続を合成します。インポートした接続全体をプロジェクトの `_<Connection>` で追加する方法は、[記述の再利用](#reusing-descriptions)で説明します。

<a id="the-connection-at-runtime"></a>
### 実行時の接続

接続ごとに、その接続の各ホストは生成された `Connection` クラスを得ます。このクラスはすべての言語で同じです。このクラスの名前空間は接続の名前を持ちます。上の `Session` なら `com.example.shop.Session.Connection` です。**セッション**は、このクラスの稼働中のインスタンス 1 つです。つまり、実行中の 2 つのホストの間の 1 つの対話です。セッションの下にあるネットワーク接続は、セッションのトランスポートにすぎません。[`[Resumable]`](#sessions-guaranteed-delivery-udp) を使うと、セッションはソケットを失った後も継続します。

ランタイムは、稼働中の接続を 2 つの半分に分けます。

| 半分 | 提供するもの | 内容 |
|:--|:--|:--|
| **External** | トランスポート：TCP または WebSocket の接続、トンネルエンドポイント、または自分の回線（[マイクロコントローラー上のホスト](#hosts-on-microcontrollers)） | バイトを運ぶ。`IsOpen`、`Close()`、`Abort()`、2 つのタイムアウトを知っている |
| **Internal** | 生成された `Connection` | 送信するバイトを渡し（送信器）、受信したバイトを受け取る（受信器）。<br>Actor を所有し、イベントを受け取る |

生成された `Connection` は、パラメーターなしのコンストラクターを持ちます。`External(ext)` は接続をトランスポートに載せ、以前のトランスポートを返します。`External(null)` は接続をトランスポートから外します。マルチプレクサーの共有ホストでは、さらに接続をプールに戻します。各言語でサーバー、クライアント、多重化ポートを接続する方法は、[多重化](#multiplexing)で説明します。

**イベント。** トランスポートは、イベントを `OnExternalEvent(connection, event)` で報告します。生成されたコードは、各イベントを最初に Actor に渡し、次に自分のハンドラーに渡します。接続イベントは Actor を開始状態に置くので、ハンドラーが送信する pack は、Actor をそこから先に進めます。C# では、次のように購読します。

```csharp
com.example.shop.Session.Connection.OnEvent.handlers += (conn, e) =>
    org.unirail.Network.TCP.onEventPrintConsole(conn.ext_connection, e);
```

詳細なイベントに加えて、`OnOpen()` と `OnClose()` が、セッションのネットワーク接続ごとにちょうど 1 回ずつ発生します。この 2 つは必ず交互に発生します：

- `OnOpen` は、接続が使用可能になったとき（WebSocket ではアップグレードの後）に発生します。
- `OnClose` は、何が原因で終わったかに関係なく、セッションが接続を離れたときに発生します。

`[Resumable]` がない場合、セッションはネットワーク接続を 1 つだけ持つので、このペアはセッションごとに 1 回発生します。再開可能なセッションは、ソケットを失って保留されたときに `OnClose` を受け取り、継続先のソケットで再び `OnOpen` を受け取ります。ただし、クローズ**イベント**がセッションの Actor に届くのは、セッションが終わるときの 1 回だけです。[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) を参照してください。

どちらのフックにも、生成されたクラスの中に自分のコード用の挿入ポイントがあります。接続ごとに自分の状態を保持する方法と、それを解放する方法は、[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) で説明します。

| イベント | 意味 |
|:--|:--|
| `THIS_CONNECT` / `REMOTE_CONNECT` | この側が接続した / ピアがこの側に接続した |
| `THIS_CLOSE_GRACEFUL` / `REMOTE_CLOSE_GRACEFUL` | この側 / ピアが、キューが空になった後に、順序どおりに接続を閉じた |
| `THIS_CLOSE_ABRUPTLY` / `REMOTE_CLOSE_ABRUPTLY` | この側 / ピアが接続を突然止めた（中止、リセット、ソケットエラー） |
| `TRANSMIT_TIMEOUT` / `RECEIVE_TIMEOUT` | [接続のタイムアウト](#connection-timeouts-transmittimeout-and-receivetimeout)が切れた |
| `WEBSOCKET_...` | WebSocket トランスポートでの、同じイベントと WebSocket 固有のイベント（ハンドシェイクの失敗、ping、pong） |

イベントはフラグなので、ヘルパーがカテゴリを判定します：`IsConnect()`、`IsClose()`、`IsReady()`、`IsRemote()`、`IsThis()`、`IsGraceful()`、`IsAbrupt()`、`IsTimeout()` など。**イベントには、それが何であるかを問い合わせます。名前で 1 つのイベントと比較しないでください。** 1 つの接続は、次の順序でイベントを受け取ります。

```
CONNECT   [READY]   { PING | PONG | EMPTY_FRAME }*   [HANDSHAKE_FAILURE | PROTOCOL_ERROR]   [CLOSING]   CLOSE
```

- `IsConnect()`：新しいソケット。すべてのトランスポートで、ソケットごとに 1 回、最初に発生します。このときハンドラーが送信する pack は、素のソケットではすぐに送り出され、WebSocket ではアップグレードを待ちます。その結果、`IsConnect()` を使うハンドラーは、どちらのトランスポートでも動作します。
- `IsReady()`：WebSocket のアップグレードが完了した（`WEBSOCKET_THIS_CONNECT`、`WEBSOCKET_REMOTE_CONNECTED`）。素のソケットは、このイベントを決して送りません。`WEBSOCKET_REMOTE_CONNECTED` を名前で待つハンドラーは、同じ接続が素のソケットで来た場合には何も受け取りません。
- `IsClose()`：終わり。何が原因で終わったかに関係なく、接続ごとに 1 回、最後に発生します（タイムアウトもその原因の 1 つです）。

すべてのランタイムが、それぞれの言語の形で同じヘルパーを持ちます。Java には拡張メソッドがないので、Java のヘルパーは静的です。

<details>
<summary>各言語のイベントヘルパー</summary>

| 言語 | 新しい接続 | その他も同じ形で |
|:-----------|:------------------------------------------------------------------|:-------------------------------------------------|
| C#         | `e.IsConnect()`                                                   | `e.IsClose()`, `e.IsRemote()` …                  |
| Dart       | `e.IsConnect()`                                                   | `e.IsClose()`, `e.IsRemote()` …                  |
| Go         | `e.IsConnect()`                                                   | `e.IsClose()`, `e.IsRemote()` …                  |
| Java       | `Event.Action.isConnect( event )`                                 | `Event.Action.isClose( event )`, `Event.Mask.isRemote( event )` … |
| TypeScript | `Event.Action.isConnect( event )`                                 | `Event.Action.isClose( event )`, `Event.Mask.isRemote( event )` … |
| Rust       | `e.is_connect()`                                                  | `e.is_close()`, `e.is_remote()` …                |
| Swift      | `e.is_connect()`                                                  | `e.is_close()`, `e.is_remote()` …                |
| C++        | `e.is_connect( )`                                                 | `e.is_close( )`, `e.is_remote( )` …              |
| C          | `adhoc·network·TCP·external_connection·Event·is_connect( e )`     | `…Event·is_close( e )`, `…Event·is_remote( e )` … |
| Python     | `event.is_connect( )`                                             | `event.is_close( )`, `event.is_remote( )` …      |

</details>

**接続の終わり方。**

* **正常クローズ**：トランスポートでの `Close()`、または状態マシンが `Close` 状態に移ること。接続は新しい pack を受け付けなくなり、キューが空になり、その後で接続が閉じます。
* **中止**：`Abort()`、つまり強制停止です。バッファー内のデータは失われることがあります。
* **喪失**：ソケットエラー、消えたピア、または自分のコードが 0 で応答したタイムアウト（既定値。[後述](#connection-timeouts-transmittimeout-and-receivetimeout)を参照してください）。現在の状態または接続が `[Resumable(seconds)]` を持つ場合、セッションは**保留**され、ピアを待ちます。それ以外の場合、セッションは接続とともに終わります。

自分のコードによる正常クローズと中止は、常にセッションを終わらせます。[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) を参照してください。

`End` 状態は 1 つの Actor のペアを終わらせ、他の Actor のために接続を開いたままにします。一方、`Close` は接続を閉じます（[Actor、状態、分岐](#actors-states-branches)を参照してください）。仮想接続は、物理接続と同じイベントと同じ `OnClose()` で終わります。[仮想接続と中継](#virtual-connections-and-relays)を参照してください。

待ち受けホストが受け入れる各接続は、暗号化できます。接続に宣言した変換チェーンが、その接続のすべてのデータを包みます。[変換チェーン](#transform-chains)を参照してください。

<a id="connection-timeouts-transmittimeout-and-receivetimeout"></a>
### 接続のタイムアウト：TransmitTimeout と ReceiveTimeout

接続が停滞してよい時間は、3 つの制限で設定します。単位はすべて**秒**です：

* **接続**の `[ReceiveTimeout(seconds)]` は**回線**を設定します。つまり、ピアがソケット上で無通信でいてよい時間です。
* **状態**の `[ReceiveTimeout(seconds)]` は**ステージ**を設定します。つまり、この側がその状態でピアの pack を待つ時間です。
* **状態**の `[TransmitTimeout(seconds)]` は、この側が書き込んだバイトをピアが受け取るまでにかけてよい時間です。

2 つの `[ReceiveTimeout]` の制限は、異なる問題を検出します：

- 回線は、ピアがいなくなったことを知らせます。たとえば、ピアのプロセスが停止した、ピアのネットワークに障害が起きた、NAT が接続を忘れた、などの場合です。
- ステージは、ピアは存在するが、この状態でプロトコルがピアに期待することを行っていないことを知らせます。

接続は、セッション全体で 1 つの回線の制限を持ちます。また、どの時点でも、最後に入った状態のステージの制限を持ちます。

```csharp
[ReceiveTimeout(30)]                                        // 回線：ソケット上で 30 秒間無通信のピアはいなくなったとみなす
interface Chat : Connects<Client, Server> { /* ... */ }
```

AdHoc の `Communication` 接続の次の抜粋は、ステージを示します。

```csharp
/// <summary>ステージ 1：初期状態。Agent（左ホスト）は `Version` を送信する必要があり、
/// これにより状態マシンは `VersionMatching` 状態に遷移する。</summary>
[TransmitTimeout(12)]                                       // この状態に 12 秒のタイムアウトを設定する。
[L____________ /*ÿ*/<VersionMatching, Agent.Version>/*ÿ*/] /*ÿ*/ // Master L→R：Version を送信し、VersionMatching に遷移する。
struct Start /*ÿ*/{ }

// ...

/// <summary>ステージ 6：Server はプロジェクトを処理し、`Info_Result` Pack Set から最終応答を送信して終了する。
/// 処理中は、何をしているかを `Progress` で何回でも伝え、状態はそのまま。</summary>
[ReceiveTimeout(600)]
[____________R /*ÿ*/<Close, Info_Result>/*ÿ*/] /*ÿ*/
[____________r<Server.Progress>/*Ā*/]
struct Project /*Ą*/{ }
```

`Project` では、Agent は結果を最大 600 秒待ちます。Server からの `Progress` pack を受け取るたびに、待ち時間は最初からやり直しになります。

| | 回線：接続の `[ReceiveTimeout]` | ステージ：状態の `[ReceiveTimeout]` | 状態の `[TransmitTimeout]` |
|:--|:--|:--|:--|
| 設定 | セッションごとに 1 回、セッションが開くときに、接続上で何かを受信する側で | 状態に入るときに、その状態で pack を受信する側で | 状態に入るときに、その状態で pack を送信する側で |
| 指定がない場合 | 60 秒 | 制限なし | 60 秒 |
| 再開始のきっかけ | 到着するすべてのバイト（`Pulse_` も含む） | 任意の Actor 宛てのピアの pack（Actor が破棄する pack も含む）。<br>サービス pack（`Pulse_` または `Resumable` の pack）は含まない | ピアが書き込まれたバイトを受け取るたび |
| 切れたとき | `OnReceiveTimeout()` | `OnReceiveTimeout()` | `OnTransmitTimeout()` |

上の `Start` では Agent が送信するので、Agent は 12 秒の送信の制限を得ます。Server は `Start` で受信し、ステージの制限は得ませんが、回線の制限は引き続き有効です。

ステージは、その状態に入ったときに始まります。状態が変わらない Actor（[チェーンか関数グループか](#chain-or-function-group-the-two-shapes-of-an-actor)を参照してください）は状態に入ることがないので、その状態にはステージの制限がありません。

![1 つの接続の、2 つの受信タイムアウトを示すタイムラインです。上に宣言があります。接続の [ReceiveTimeout(15)] は回線です。どのバイトでも再開始し、Pulse_ でも再開始します。状態 Waiting の [ReceiveTimeout(20)] はステージです。ピアの pack だけが再開始させます。回線上には、0 秒に Question があり、その後は 5、10、15、20 秒に Pulse_ だけがあります。15 秒の 3 分の 1 の間何も送らなかった各側が Pulse_ を送信します。発信した側は、この時間の半分の間何も送らなかった場合、受け取った Pulse_ にも応答します。回線のレーンは Pulse_ のたびに再開始し、ピアが存在する間は切れません。応答しなくなったピアは 15 秒で検出されます。ステージのレーンは、0 秒から 20 秒まで Pulse_ の印を通り越して進み、Pulse_ では再開始しません。20 秒で OnReceiveTimeout() が呼ばれ、答え 0 により、接続は受信タイムアウトとして閉じられます。](docs/img/dev-11-receive-timeouts.ja-JP.svg)

<a id="pulse_-the-line-that-is-not-silent"></a>
#### Pulse_：沈黙しない回線

サービス pack `Pulse_` は、ピアが存在する間、アイドル状態の回線を維持します。そのため、回線のために自分でハートビートを用意する必要はありません。ジェネレーターは、TCP または WebSocket の接続を持つすべてのプロジェクトに、ワイヤー ID 255 の `Pulse_` を追加します。自分のコードは `Pulse_` を宣言せず、処理もしません。

pack を運ばない回線が、常に切れた回線であるとは限りません。ピアに送信するものがないだけのこともあります。`Pulse_` がないと、このような回線では、ピアがまだ存在するのに回線タイムアウトが切れます。

- **送信する側。** 発信した側も受け入れた側も、各側は、回線の `[ReceiveTimeout]` の 3 分の 1 の間何も送信しなかったときに `Pulse_` を送信します。両側がこれを行うのは、常に送信しているピアも相手側の声を聞く必要があるからです。**発信した**側は、この時間の半分の間何も送らなかった場合、受け取った `Pulse_` にも応答します。その結果、アイドル状態の回線では、各方向に 1 つずつ `Pulse_` が流れます。自分のコードには、このためのタイマーは必要ありません。ブラウザークライアントのランタイムは、1 秒ごとに無通信をチェックします。
- **コスト。** 1 バイトで、アイドル状態の回線でだけ発生します。pack を運ぶ回線は `Pulse_` を運びません。
- **自分のコードから見えるもの。** 何も見えません。ランタイムは `Pulse_` をハンドラーに決して渡しません。`Pulse_` は、次のときには送信されません。
  - セッションが始まる前（たとえば、WebSocket のアップグレード中）
  - `Resumable` セッションの両側が合意する前
  - 正常クローズの間

  `Pulse_` がジャーナルに書き込まれることはありません。
- **応答しなくなったピアを検出するまでの時間。** 回線の `[ReceiveTimeout]` の時間以内です。ほとんどのランタイムは、ループのティックごとに 1 回（既定で 5 秒）無通信をチェックします。このため、回線は 15 秒以上に設定します。
- **`Pulse_` を使わない場所。** `[UDP]` 接続は、データグラムのヘッダーで回線を維持します（[UDP 接続](#udp-connections)）。このような接続では、回線の `[ReceiveTimeout]` の 3 分の 1 の間何も送信しなかった各側が keepalive を送信します。仮想接続は搬送接続のソケットを使い、その回線は搬送接続の回線です。`VirtuallyConnects` の `[ReceiveTimeout]` は何も制限せず、agent は警告を表示します。

ステージは、TCP、WebSocket、`[UDP]`、仮想のすべての接続で同じように動作します。ステージを再開始させるのはピアの pack だけで、`Pulse_` や `[UDP]` の keepalive では再開始しません。

**制限が切れたときに起こること。** まず、トランスポートが `OnReceiveTimeout()` または `OnTransmitTimeout()` を呼び出し、あとどれだけ待つかを接続に問い合わせます。生成された既定の実装は 0 を返し、トランスポートは接続を喪失として閉じます。そのため、再開可能なセッションは保留されます。代わりに、自分のコードで、追加で待つミリ秒数を返すことも、今回は制限なしとする `int.MaxValue` を返すこともできます。現在の状態は、挿入ポイント `OnTimeout Receiver` と `OnTimeout Transmitter` でタイムアウトイベントを受け取ります。[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください。

**ステージと送信の制限は、接続自身の状態に設定します。** これは、接続本体に直接宣言された状態（接続自身の Actor、`Actor0`）です。別の Actor の状態に設定すると、agent は警告を表示します。その値はやはり接続全体に適用され、最後に状態に入ったインスタンスがその値を設定します。**1 つの** Actor インスタンスだけを制限するには、代わりに `[Deadline(seconds)]` と `[Idle(seconds)]` を使います。その場合、接続とその他の Actor は動作を続けます。[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください。

```csharp
interface Link : Connects<Client, Server>
{
    [TransmitTimeout(5)]                 // ✓ Actor0 の状態：意図どおり、接続全体の制限
    [L____________<Ready, Hello>]
    struct Start { }

    [_____lr_____<Beat>]
    struct Ready { }

    interface Upload : Actor
    {
        int Actor.MaxActiveInstances => UNLIMITED;

        [L____________<Waiting, Blob>]
        struct Start { }

        [ReceiveTimeout(10)]             // ✗ 警告：それでも接続全体を制限してしまう
        [Idle(10)]                       // ✓ この Upload インスタンスだけを終わらせる。接続は存続する
        [____________R<End, BlobAck>]
        struct Waiting { }
    }
}
```

| | 接続の `[ReceiveTimeout]` | 状態の `[TransmitTimeout]` / `[ReceiveTimeout]` | `[Deadline]` / `[Idle]` |
|:--|:--|:--|:--|
| スコープ | 接続全体 | 接続全体 | 1 つの Actor インスタンス |
| 設定するもの | セッションの開始 | 入った状態（最後のものが適用される） | 状態に入るときのインスタンス / インスタンスの pack |
| 切れたとき | 接続が閉じる（または喪失として保留される） | 接続が閉じる（または喪失として保留される） | インスタンスが終わり、接続は継続する |
| 書く場所 | 接続 | 接続自身の Actor の状態 | 任意の Actor の状態（`[Idle]` は Actor にも書ける） |

関連項目：[ホスト、言語、生成されたコード](#hosts-languages-generated-code)、[Actor、状態、分岐](#actors-states-branches)、[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp)、[仮想接続と中継](#virtual-connections-and-relays)、[多重化](#multiplexing)、[記述の再利用](#reusing-descriptions)。

<a id="serial-links-and-fast-recovery-framing"></a>
### シリアル回線と高速な復旧：フレーミング

シリアル回線のために、ランタイムには**フレーミング層**があります。これは、生成された接続とバイトストリームの間にある 1 組のクラスです。

TCP、WebSocket、トンネルは、接続のバイトを壊さずに正しい順序で届けます。しかし UART、RS-485 バス、無線モデムが届けるのは生のバイトストリームで、そこではバイトが失われたり、変わったり、追加されたりすることがあります。AdHoc の pack は、それ自体の長さもマーカーも持ちません。フレーミング層がなければ、1 バイトが壊れただけで、受信器はそれ以降のすべての pack と同期がずれます。

| クラス | 側 | 処理 |
|:---------------------------------|:----------|:--------------------------------------------------------------------------------------------------------|
| `Connection.Transmitter.Framing` | 送信側 | 各 pack をフレームに入れる：マーク `0xFF`、続いて COBS エンコードした pack のバイトと CRC-32C |
| `Connection.Receiver.Framing` | 受信側 | マークでフレームを見つけ、COBS をデコードし、CRC をチェックしてから、pack を生成された受信器に渡す |

<details>
<summary>各言語のフレーミングクラス</summary>

両方のクラスが次のランタイムにあります：

- C#：上の表のクラス。
- Java：`org.unirail.AdHoc.Connection.Receiver.Framing`。
- Rust：`connection::receiver::framing::Framing`、`connection::transmitter::framing::Framing`。
- Go：`Receiver.NewFraming(…)`、`Transmitter.NewFraming(…)`。
- C++：`org::unirail::AdHoc::Connection::receiver::Framing`、`…::transmitter::Framing`。
- C：`adhoc·connection·receiver·framing·Framing`、`adhoc·connection·transmitter·framing·Framing`。
- Swift：`org.unirail.AdHoc.Connection.Receiver.Framing`、`org.unirail.AdHoc.Connection.Transmitter.Framing`。
- Dart：`Connection_Receiver_Framing`、`Connection_Transmitter_Framing`。

Python には独自のフレーミングクラスはありません。Python ホストの C 部分が C のクラスを持ちます。TypeScript ランタイムには、設計上フレーミングクラスがありません。TypeScript ホストのバイトは TCP または WebSocket が運ぶためです。

</details>

```
0xFF  [ COBS ブロック：pack のバイト、次に pack の CRC-32C（4 バイト、上位バイトが先） ]
```

**pack ごとに 1 つのフレーム。** フレームは、マーク `0xFF`、pack のバイト、4 バイトの CRC-32C から成ります。COBS エンコードはフレームのバイトからすべての `0xFF` を取り除くため、回線上で `0xFF` が現れるのはフレームの先頭だけです。フレームは pack より最大 6 バイト長く、これに 254 バイトごとに最大 3 バイトが加わります。壊れたフレームで失われるのは、その pack だけです。次の `0xFF` から次の pack が始まります。

**受信：自分のコードに届くのは壊れていない pack だけです。** pack の `OnReceived` ハンドラーは、層がその CRC を正しいと判断した後にだけ実行されます。そうでない場合、層はその pack を破棄します。

**復旧。** 破損には、`0xFF` があり得ない位置にある `0xFF` や、pack が完全になる前に終わるフレームがあります。そのような破損の後、層はそのフレームを破棄し、次の `0xFF` までバイトを読み飛ばし、その後、次の壊れていないフレームを通常どおり受信します。その結果、障害で失われるのは壊れた pack だけで、それ以降の pack は失われません。自分の回線でバイトが失われる可能性がある場合は、失ってはならない pack に対して、この層を配信保証と一緒に使います（[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp)）。

**エラー**は静的な `Connection.Receiver.error_handler` に送られます。このハンドラーは、既定でエラーをコンソールに出力します。自分のハンドラーを設定できます。

| エラー | 意味 |
|:-------------------|:-------------------------------------------------------------------------------------------------------------------------------------|
| `CRC_ERROR` | フレームは完全に届きましたが、その CRC が正しくありません。層はその pack を破棄します。 |
| `BYTES_DISTORTION` | その位置にあり得ないバイト、または pack が完全になる前の新しいフレーム。層はそのフレームを破棄し、次のマークを探します。 |
| `FFFF_ERROR` | 連続する 2 つのフレームマーク |

**送信。** `Transmitter.Framing.Read( buffer, offset, length )` は、フレーム化したバイトで自分のバッファーを満たします。戻り値は次のとおりです：

- 書き込んだバイト数
- バッファーにフレームの次の一部分を入れる空きがない場合は `0`
- 待機中の pack がない場合は `-1`

どのサイズの pack も、すべての接続と同じように一部分ずつ送信されます。

C# でフレーミング層を接続する方法：

```csharp
var rx = new AdHoc.Connection.Receiver.Framing(connection.receiver);        // 生成された受信器の前
var tx = new AdHoc.Connection.Transmitter.Framing(connection.transmitter);  // 生成された送信器の後ろ

// ポートの読み取りループ：届いたとおりのバイト
int n = port.Read(inBuffer, 0, inBuffer.Length);
if (0 < n) rx.Write(inBuffer, 0, n);

// ポートの書き込みループ：ポートが受け取れる分だけのフレーム
int m = tx.Read(outBuffer, 0, outBuffer.Length);
if (0 < m) port.Write(outBuffer, 0, m);
```

`connection` は生成された接続で、ホストは他の接続と同じ方法でこれを作成します。自分のコードは、通常どおり `send` で pack をそのキューに入れます。フレーミング層が変えるのは、回線上のバイトの形だけです。`switch_to(...)` はフレーミング層を別の受信器または送信器に移し、層をリセットします。

---

<a id="actors-states-branches"></a>
## Actor、状態、分岐

*モデル：プロジェクト → ホスト → 接続 → **Actor → 状態 → 分岐** → pack → フィールド*

[接続](#connections)は、通信する 2 つのホストを指定します。接続の本体は、ホストが何を送信できるか、どちらの側がそれを送信するか、いつ送信するかを宣言します。これには 3 つの構成要素を使います：

- **Actor** は、接続上の 1 つの独立した対話で、独自の有限状態マシン（FSM）を持ちます。
- **状態**は、その対話の 1 つの段階です。
- **分岐**は状態に付ける属性で、その状態で一方の側が送信できる pack を指定します。また、これらの pack のいずれかを送信したときに、対話を別の状態に移すかどうかも示します。

両方のホストは、記述から同じ状態マシンを得ます。側が何を受信するかを宣言する属性はありません。各状態で、側が受信できるのは、その状態で相手側が送信できる pack だけです。生成されたコードは、それ以外のすべての pack を拒否します。

この章では、Actor、状態、分岐の宣言方法を説明し、agent がチェックする規則を示します。Actor の種類と実行時の Actor の存続期間については、[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください。Actor の種類とは、関数グループ、RPC メソッド、多数のインスタンスと `MaxActiveInstances` を持つ Actor です。

<a id="actors-independent-conversations-on-one-connection"></a>
### Actor：1 つの接続上の独立した対話

**Actor** は、接続内でステートフルな動作を担う単位です。各 Actor は独自の FSM を持ち、FSM の現在の状態によって、その時点で各側が送信できる pack が決まります。

1 つの接続上の多数の Actor はそれぞれ独立した対話で、各 Actor は自身の状態を保持します。接続に多数の Actor がある場合、各 pack は所属する Actor を示し、インスタンスを持つ Actor ではそのインスタンスも示します。たとえば、同じソケット上で、ファイル転送を 1 つの Actor で、チャットを別の Actor で実行できます。どちらの Actor も、もう一方の Actor が特定の状態に達するのを待ちません。

![左ホスト（Client）と右ホスト（Server）の間の 1 つの接続。各ホストは、接続の同じ 4 つの Actor を持ちます。Actor0 は状態 Start、Greeting、Ready を持ち、現在は Ready にあります。関数グループ Notify は、2 つの状態 Messages と Flags の両方に同時にあります。Upload のインスタンスは 2 つあり、1 つは Waiting に、もう 1 つは Start にあります。各ホストは、各 Actor について同じ現在の状態を示します。ホストの間では、1 つのソケットが各 Actor の pack を運びます。Beat は Actor0 のために両方向に送られます。Note は Notify のために右ホストから送られます。BlobAck は Upload インスタンス 1 のために右ホストから送られ、Blob は Upload インスタンス 2 のために左ホストから送られます。キャプション：各側は同じ状態マシンのレプリカを実行します。各 pack は自分の Actor を示し、インスタンスを持つ Actor ではインスタンスも示します。](docs/img/dev-12-connection-inside.ja-JP.svg)

Actor を宣言するには、接続の中に `org.unirail.Meta.Actor` を拡張するインターフェイスを書きます。Actor の本体には、その状態を入れます。Actor の `MaxActiveInstances` プロパティは、インスタンスの作成、アドレス指定、制限の方法をジェネレーターに伝えます（[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照）。

```csharp
interface Link : Connects<Client, Server>
{
    // アップロード：Client が blob を送信し、Server がそれを確認応答し、対話が終わる
    interface Upload : Actor
    {
        int Actor.MaxActiveInstances => UNLIMITED;

        [L____________<Waiting, Blob>]
        struct Start { }

        [____________R<End, BlobAck>]
        struct Waiting { }
    }
}
```

Actor を宣言できる場所：

- 接続本体の直下。
- 接続内に入れ子にした通常のインターフェイスの中。このインターフェイスは Actor のグループの名前空間で、生成されたコードはこれらの Actor を対応する名前空間に置きます。
- 別の Actor の中には宣言できません。agent は「The actor X (...) is declared inside another actor. Declare it in the connection body.」で停止します。

接続本体（またはグループ化インターフェイス）にある RPC メソッド、たとえば `(L____________, Pong) ping(Ping req);` も Actor になります。各 RPC メソッドは、独自のクラスと Actor ID を持つ別個の Actor です。RPC メソッドは他の Actor と並んで存在し、[Actor0](#actor0-the-connections-own-actor) の一部ではありません。

戻り値の型では、インターフェイス `L____________` と `____________R` が、どちらの側が呼び出すかを示します。マーカーのないメソッドはどちらの側からも呼び出すことができ、そのようなメソッドは 2 つの Actor になります。RPC の短縮記法については、[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください。

Actor の名前は、生成されたコードで、接続のクラスと並ぶクラス名になります。接続は、この名前で Actor を参照します。グループ化インターフェイス内の Actor については、接続は最も外側のグループの名前を使います。

接続は独自のメンバーと入れ子の型を持ち、接続の中では、名前はまずそれらに解決されます。たとえば C# の接続では、`Pulse.one` は Actor `Pulse` ではなく接続のメソッド `Pulse()` になり、生成されたコードはコンパイルできません。

このため、Actor または最も外側のグループがそのような名前を持つ場合、agent は停止します。agent は名前と理由を報告します。コンソールでは、それぞれに新しい名前を提案します：

- 提案された名前を受け入れるには、Enter キーを押します。Actor の場合、提案される名前は古い名前に `Actor` を付けたもので、たとえば `PulseActor` です。グループの場合は、古い名前に `Group` を付けたものです。
- 別の名前を使うには、その名前を入力します。
- 停止するには、`-` を入力します。

agent は、記述ファイル内の宣言と、その宣言へのすべての参照の名前を変更します。これには番号テーブルの行も含まれます。同じエンティティなので、番号は変わりません。その後、agent は停止します。記述に対して agent をもう一度実行します。記述の外にある自分のコードが古い名前を使っている場合は、自分で名前を変更します。スクリプトから実行した場合は、一覧を示して停止します（終了コード 123）。

予約名は、すべての接続属性とすべての言語で同じです。その結果、チェックに合格した記述は、後でその接続に pulse が追加されても壊れません。

<details>
<summary>Actor に付けられない名前</summary>

| Actor または最も外側のグループに付けられない名前 |
|---|
| `Abandon`、`Actor`、`Actor0`、`ActorId`、`Actors`、`Add`、`BroadcastActor`、`BroadcastActorInstance`、`Broadcaster`、`BytesDst`、`BytesSrc`、`CheckLimit`、`Close`、`Connection`、`Contains`、`Virtual`、`DataPass`、`Deadline`、`Del`、`Dispose`、`Dropped`、`DroppedActor`、`EventsHandler`、`External`、`Get`、`IDataPass`、`Id`、`Internal`、`IsIdle`、`IsOpen`、`LastTransmission`、`Lock`、`MaxActiveInstances`、`NewTCPConnection`、`NewWebSocketConnection`、`ONE`、`OnClose`、`OnDeadline`、`OnEvent`、`OnExternalEvent`、`OnOpen`、`OnReceiveTimeout`、`OnReceived`、`OnReceiving`、`OnSerialized`、`OnSerializing`、`OnStreamComplete`、`OnTransmitTimeout`、`Pulse`、`ReceivedPack_ActorEpoch`、`Receiver`、`Release`、`Reserved`、`ResumableMinutes`、`ResumableSeconds`、`Rx`、`Stages`、`Transmitter`、`Tunnel`、`Tunnels`、`Tx`、`WakeReceive`、`WakeTransmit`、小文字では `actor`、`actor0`、`actors`、`carrier`、`chain`、`closed`、`connection`、`control`、`ended`、`ext_connection`、`handlers`、`id`、`load`、`notify`、`of`、`one`、`pool`、`pulse`、`receiver`、`reset`、`resume`、`rx`、`save`、`session`、`stage`、`transmitter`、`tx`、`value` |

</details>

各物理接続には、少なくとも 1 つの状態を持つ Actor が少なくとも 1 つ必要です。1 つもない場合、agent は「The connection X (...) has no state: declare at least one in its body - an empty struct with branch attributes.」で停止します。[仮想接続](#virtual-connections-and-relays)は例外で、Actor を持たなくてもかまいません。仮想接続が Actor を宣言する場合は、ここに示した方法で宣言し、それらの pack はトンネルを通ります。

<a id="actor0-the-connections-own-actor"></a>
### Actor0：接続自身の Actor

接続には暗黙の Actor が 1 つあります。それが **Actor0** で、インターフェイスとしては宣言しません。接続本体に直接書いた状態は、Actor0 の状態です。Actor0 は、接続全体のタスクに使います：開始時のハンドシェイク、ログイン、keepalive、通知。`Actor0` は予約名です。

Actor0 は、接続本体が少なくとも 1 つの状態を宣言する場合にだけ存在します。本体に名前付き Actor、RPC メソッド、グループ化インターフェイスだけを持つ接続には、Actor0 はありません。agent は空のプレースホルダーを削除し、ジェネレーターはその接続に対して `Actor0` という名前のものを何も生成しません。

```csharp
interface Link : Connects<Client, Server>
{
    //--- Actor0：接続本体に直接書いた状態
    [TransmitTimeout(5)]
    [L____________<Greeting, Hello>]
    struct Start { }

    [ReceiveTimeout(10)]
    [____________R<Ready, Welcome>]
    [____________R<Close, Refused>]
    struct Greeting { }

    // 作業状態：出口はなく、接続が終わるまで Actor0 はここにとどまる
    [ReceiveTimeout(30)]
    [_____lr_____<Beat>]
    struct Ready { }

    //--- 名前付き Actor：Actor0 の兄弟で、その一部ではない
    interface Notify : Actor
    {
        [____________r<(Note, Alert)>]
        struct Messages { }

        [l____________<Flag>]
        struct Flags { }
    }

    //--- RPC メソッド：独立した Actor で、これも Actor0 の兄弟
    (L____________, Pong) ping(Ping req);
}
```

![この例の Actor0 を、両方のホストで 3 つの時点について示します。各ホストは、同じチェーン Start、Greeting、Ready のレプリカを持ちます。Start では左ホストが Hello を送信し、両方のレプリカが Greeting に移ります。Greeting では右ホストが Welcome を送信し、両方のレプリカが Ready に移ります。Ready ではどちらかのホストが据え置き pack の Beat を送信し、両方のレプリカは Ready にとどまります。下では、3 つの Client が 1 つの Server に接続しています。各接続は独自の Actor0 を持ち、それぞれ Ready、Greeting、Start にあります。各接続では、両端の状態が同じです。](docs/img/dev-12-actor0-replicas.ja-JP.svg)

Actor0 が名前付き Actor と異なる点：

- **接続の存続期間全体で 1 つ**で、任意の状態の組を持てます。Actor0 には `MaxActiveInstances` は不要で、その Actor ID は `0` です。Actor0 に遷移がある場合、各接続は独自の Actor0 インスタンスを持ち、生成された `Actor0.Acquire(conn)` がそれを返します。
- **`End` では解放されません。** 名前付き Actor が `End` に達すると、そのインスタンスは解放されます。しかし Actor0 は接続と同じ期間存続するため、Actor0 は解放されると初期状態に戻ります。
- **epoch を持ちません**（[状態を主導する側](#the-side-that-leads-a-state)を参照）。Actor0 のインスタンスは 1 つだけなので、古いインスタンスに属する pack はあり得ません。
- **据え置き分岐だけの状態は、Actor0 を関数グループにします。** Actor0 のすべての状態が据え置き分岐だけを持つ場合、Actor0 は関数グループになります。状態が変わらないすべての Actor についても同じです（[チェーンか関数グループか](#chain-or-function-group-the-two-shapes-of-an-actor)を参照）。その場合、生成されたコードには `Acquire(conn)` がなく、1 つの共有オブジェクト `Actor0.one` がすべての接続を処理します。
- **Actor0 の状態は、他の Actor を閉じません。** 名前付き Actor または RPC メソッドの pack は、Actor0 のどの状態でも、ID によってその Actor に届きます。Actor0 でのログインは、ログインが完了するまで Actor0 の pack だけを閉じたままにし、Actor0 の隣にある Actor は閉じません。ログインまでそれらの Actor を閉じておくには、それらをロールの下に置きます（[ロールと権限](#roles-and-rights)）。側はロールなしで開始し、自分のコードがログイン後にロールを与えます。

```csharp
// ✗ ログインしていないピアが deposit を呼び出す：ログインが閉じるのは Actor0 の pack だけ
interface Link : Connects<Participant, Node>
{
    [L____________<Ready, Login>] struct Start { }
    [_____lr_____<Text>]          struct Ready { }
    (L____________, Accepted)     deposit(Deposit req);
}

// ✓ deposit は、ログイン後に自分のコードが与えるロールを待つ ( roles_Access = Participant.Access.Member )
struct Participant : Host { [Role] public enum Access { Member } }

interface Link : Connects<Participant, Node>
{
    [L____________<Ready, Login>]                            struct Start { }
    [_____lr_____<Text>]                                     struct Ready { }
    [Role(Participant.Access.Member)] (L____________, Accepted) deposit(Deposit req);
}
```

接続全体に適用される状態タイムアウト `[TransmitTimeout]` と `[ReceiveTimeout]`（ステージ）は、Actor0 の状態に付けます。名前付き Actor の状態に付けると、agent は警告を表示します（[接続](#connections)を参照）。回線の `[ReceiveTimeout]` は、接続自体に付けます。1 つのインスタンスの制限（`[Deadline]`、`[Idle]`）については、[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください。

<a id="states-the-phases-of-a-conversation"></a>
### 状態：対話の段階

**状態**は、Actor の対話の 1 つの段階です。状態は、Actor がその状態にある間に各側が送信できる pack を定義します。状態を宣言するには、1 つ以上の分岐属性を付けた**空の `struct`** を書きます。それを Actor の本体に置くか、Actor0 の場合は接続本体に直接置きます。状態はフィールドもメソッドも持ちません。状態についてのすべてを、その分岐属性に書きます。

```csharp
[L____________<Running, JobStart>] // 分岐：左ホストが JobStart を送信し、Actor は Running に移る
struct Start { }                    // 状態：空の struct
```

agent が状態を見つけてチェックする方法：

| 規則 | そうでない場合に起こること |
|-------------------------------------------------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `struct` は、少なくとも 1 つの分岐属性を持つ場合に限り、状態です。 | - |
| 状態は、接続または Actor の中で宣言します。 | 「The State 'X' (line N) must be declared inside a Connection/Actor body.」（終了コード 22） |
| 状態は空です：フィールド、メソッド、入れ子の型を持ちません。 | 「The state struct 'X' (line N) must be empty – states cannot contain fields, methods, or nested types...」（終了コード 22） |
| 接続または Actor の中では、すべての `struct` が状態です。定数セットのように分岐属性を持たない struct は、そこに置けません。 | 「'X' (...) is declared inside the connection ...: a connection body holds its actors, states and RPC methods only...」（終了コード 22） |
| 状態名は Actor 内で一意です。これには接ぎ木された状態も含まれます。 | 「[!] FSM Integrity Error: Duplicate state names detected in Actor 'X'」、続いて状態マップ（[別の Actor からフローを接ぎ木する](#grafting-a-flow-from-another-actor)を参照） |

Actor 内で（Actor0 の場合は接続本体内で）**最初に宣言された状態が初期状態です**。わかりやすい名前を付けます。たとえば `Start` や `Handshake` です。生成されたコードでは、`State.O` としても取得できます。Actor に遷移がある場合、他のすべての状態は、初期状態から遷移によって到達できる必要があります（[チェーンか関数グループか](#chain-or-function-group-the-two-shapes-of-an-actor)を参照）。

状態マシンを動かすのはイベントだけです：送信された pack、受信された pack、タイムアウト。ジェネレーターは、すべての遷移コードを記述から生成します。自分のコードは、生成された状態にハンドラーを付けます（[ジェネレーターが Actor と状態に対して生成するもの](#what-the-generator-produces-for-actors-and-states)を参照）。一方の側では、ハンドラーは一度に 1 つずつ呼び出されます（[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照）。

agent は、pack や分岐と同じように、各 Actor の状態に番号を付けます。これらの番号は記述内にあります。番号を編集しないでください（[番号テーブル](#numbers-tables)を参照）。

状態に付けられる属性は、それぞれの主題の章で説明しています：

| 状態に付ける属性 | 意味 | 説明箇所 |
|-----------------------------------------------|-----------------------------------------------------------------------|-------------------------------------------------------------------------------|
| `[TransmitTimeout(s)]`、`[ReceiveTimeout(s)]` | 状態に入ったときに設定される、接続全体のタイムアウト：送信の制限とステージ | [接続](#connections) |
| `[Deadline(s)]`、`[Idle(s)]` | 1 つの Actor インスタンスがその状態にとどまれる時間、またはその状態で沈黙していられる時間 | [Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) |
| `[Resumable(seconds)]` | 再び接続したピアが、この状態でセッションを再開する | [セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) |
| カスタム属性 | 生成された状態の定数として保持される | [属性](#attributes) |

<a id="branches-and-the-branch-attributes"></a>
### 分岐と分岐属性

**分岐**は、状態で一方の側が送信できる pack を宣言します。分岐には 2 種類あります：

- **遷移分岐**は、その pack のいずれかが送信されると、FSM を遷移先の状態に移します。
- **据え置き分岐**（非遷移分岐）は、FSM を同じ状態にとどめます。

分岐は、状態 struct の属性として書きます。これが**分岐属性**で、1 つの状態に任意の数の分岐属性を付けられます。`Meta.cs` は 5 つの分岐属性すべてを `AttributeUsage(AttributeTargets.Struct, AllowMultiple = true)` で宣言しているため、struct 以外の型に付けると C# 自体が拒否します。RPC マーカー `L____________` と `____________R` は、同じ名前のインターフェイスです。インターフェイスがそれらのいずれかを拡張している場合、agent は「... is an interface that extends the branch marker .... A state is an empty struct that carries branch attributes」で停止します。

![5 つの分岐属性を 3 列に並べたグリッド：左ホストが送信、右ホストが送信、どちらかのホストが送信。上の行には遷移形式 L____________<Target, PACKS> と ____________R<Target, PACKS> があります。それぞれ、送信するホストと、その中の Actor を示します。pack はホストから横に、相手のホストに向かって出ていき、Actor の状態は下の遷移先の状態に移ります。両側の欄は空で、×印が付いています。両側のための遷移形式はないためです。下の行には据え置き形式 l____________<PACKS>、____________r<PACKS>、_____lr_____<PACKS> があります。pack は同じようにホストから出ていき、状態はループして自分自身に戻ります。両側の欄では、両方のホストと、両方向の pack を示します。キャプション：文字の位置が送信側を示します。大文字は、送信側が状態を主導することを意味します。状態を主導できるのは一方の側だけです。](docs/img/dev-12-branch-grid.ja-JP.svg)

| `PACKS` あり | `PACKS` なし | 送信側 | 種類 | 効果 |
|---------------------------------------|--------------------------------|-----------|--------------|-------------------------------------------------------------|
| `[L____________<Target, PACKS>(...)]` | `[L____________<Target>(...)]` | 左 | 遷移 | 左が pack のいずれかを送信し、FSM は `Target` に移る |
| `[l____________<PACKS>(...)]` | `[l____________(...)]` | 左 | 据え置き | 左が送信し、FSM はとどまる |
| `[____________R<Target, PACKS>(...)]` | `[____________R<Target>(...)]` | 右 | 遷移 | 右が pack のいずれかを送信し、FSM は `Target` に移る |
| `[____________r<PACKS>(...)]` | `[____________r(...)]` | 右 | 据え置き | 右が送信し、FSM はとどまる |
| `[_____lr_____<PACKS>(...)]` | `[_____lr_____(...)]` | どちらか | 据え置き | どちらかの側が送信し、FSM はとどまる |

`(...)` は、4 つの省略可能なコンストラクターパラメーター `(KeepDoc, SkipDoc, KeepName, SkipName)` を表します。これらは 10 個の属性クラスすべてで同じです。`PACKS` は、分岐の Pack Set 式です。両方については、[分岐の pack を選ぶ](#choosing-the-packs-of-a-branch)を参照してください。

<a id="reading-a-branch-attributes-name"></a>
#### 分岐属性の名前の読み方

分岐属性の名前は、2 つのことを示します：

- **文字の位置は、どちらの側が送信するかを示します。** アンダースコアの左にある文字は左ホスト、つまり `Connects<L, R>` の最初のホストを意味します。右にある文字は右ホスト、つまり 2 番目のホストを意味します。中央の `lr` は、どちらかのホストを意味します。
- **文字の大文字・小文字は、どちらの側が主導するかを示します。** 大文字は分岐を遷移分岐にします：送信側が状態を主導し、FSM を `Target` に移します。小文字は据え置き分岐にします。

両側のための遷移形式はありません：遷移は常に一方の側に属します。`_____lr_____` 分岐は、左ホストにとっての据え置き分岐、および右ホストにとっての同一の据え置き分岐として動作します。このため、以下で「側ごと」に適用される各規則は、`_____lr_____` 分岐では両側に適用されます。

<a id="the-side-that-leads-a-state"></a>
#### 状態を主導する側

遷移分岐は、その送信側に、FSM をその状態から移す権限を与えます。状態に遷移分岐を持つ側は、その状態を**主導**し、その状態の *Main* 側です。agent のメッセージでは、これを *Master authority* と呼びます。もう一方の側は、その状態での**追従側**で、その状態の据え置き分岐だけを使えます。据え置き分岐だけを持つ状態では、どちらの側も主導せず、両側は対等です。

状態を主導できるのは一方の側だけです。状態に `L____________` 分岐と `____________R` 分岐の両方がある場合、agent は停止します：

```text
The state X (...) has transitions of both sides, L____________ and ____________R: one side leads a state. Keep the transitions
of one side, and give the other side branches that stay - l____________ or ____________r.
```

```csharp
[L____________<Done, Finish>]       // ✗ 左ホストが状態を移す…
[____________R<Done, Cancel>]       // ✗ …右ホストも移す：エラー
struct Working { }

[L____________<Done, Finish>]       // ✓ 状態を移すのは左ホストだけ
[____________r<CancelRequest>]      // ✓ 右ホストは要求だけできる。左ホストは Finish で応答する
struct Working { }
```

その結果、1 つの状態のすべての遷移分岐は、同じホストに属します。ただし、[バトンパスの例](#worked-state-machine-examples)のように、主導側は状態ごとに変わることがあります。主導側と追従側を決めるのは分岐で、ホストの名前ではありません。`Server` という名前のホストが状態を主導するのは、その状態に `____________R` 分岐があるからにすぎません。

<details>
<summary>主導側が 1 つである理由：遅れた pack と epoch</summary>

両方のホストは同じ FSM のレプリカを実行するため、FSM を移せるのは一方の側だけです。それでも 1 つの競合は起こり得ます：追従側は、主導側が新しい状態に移ったことを知る直前に、据え置き pack を送信することがあります。完全な Actor（`MaxActiveInstances` を持つもの）では、受信器はそのような遅れた pack を**破棄**し、新しい状態では受け入れません。その後、生成されたコードは挿入ポイント `Epoch mismatch` を呼び出します。そこに自分の対応を追加できます。終了したインスタンスに対する遅れた pack も破棄されます。

これは **epoch** によって機能します。epoch はインスタンスの小さなカウンターで、遷移のたびに増え、各 pack が運びます。Actor0 と関数グループ Actor には epoch がありません。Actor0 のインスタンスは 1 つだけで、関数グループは状態を変えないためです。

pack は、シリアル化される時点で、その pack を許可する状態の epoch を受け取ります。その結果、状態を移す pack を送信し、その直後に新しい状態の pack を送信できます。両方の pack は送信キューで待機し、2 番目の pack は新しい状態の epoch を持って送信されます。

pack が黙って破棄されることはありません。受信した pack は、さまざまな理由で破棄されることがあります。たとえば：

- その epoch
- 終了したインスタンス
- このセッションのものではない鍵または署名

理由が何であれ、自分のエラーハンドラー（`onFailure`）は、pack の ID と理由を受け取ります。

![状態 A を主導する左ホストと、A の追従側である右ホストの間の時系列。両方とも epoch 2 で A から始まります。左ホストは遷移 pack の Go を送信し、epoch 3 で B に移ります。Go が届く前に、右ホストは A の据え置き pack の Note を epoch 2 で送信します。Go は epoch 2 で届き、これは一致するため、右ホストは epoch 3 で B に移ります。Note は epoch 2 で左ホストに届きます。左ホストの epoch は 3 なので、左ホストは Note を破棄し、挿入ポイント Epoch mismatch が呼び出されます。キャプション：遷移のたびに epoch が変わります。各 pack は送信側の epoch を運びます。状態を移すのは主導側だけです。その結果、追従側は遅れることはあっても、主導側と競合することは決してありません。](docs/img/dev-12-epoch.ja-JP.svg)

</details>

<a id="transition-targets-a-state-end-or-close"></a>
#### 遷移先：状態、End、Close

`L____________` と `____________R` の最初のジェネリック引数は `TARGET_STATE` で、制約 `where TARGET_STATE : struct` を持ちます。agent は次の遷移先を受け入れます：

| 遷移先 | 意味 |
|------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| この Actor の状態 | FSM がそこに移る |
| 別の Actor または別の接続の状態 | その状態と、そこから到達できるすべてが、この Actor にコピーされる（[別の Actor からフローを接ぎ木する](#grafting-a-flow-from-another-actor)を参照） |
| `org.unirail.Meta.End` | 対話が終わります。<br>Actor インスタンスの組が解放され、接続は他の Actor のために開いたままです。<br>Actor0 の場合、`End` は Actor0 を初期状態に戻します。 |
| `org.unirail.Meta.Close` | 接続が正常に終了します：キュー内の pack が送信され、その後、接続はすべての Actor とともに閉じます。 |

遷移先がそれ以外の struct の場合、agent は「State X (...): transitional branch attribute targets `T`, which is no state of the actor: name one of its states, `End` or `Close`.」で停止します。`Close` または `End` を `PACKS` に書いた場合、agent はそれを無視します。これらは遷移先で、pack ではないためです。

```csharp
[L____________<Close, Bye>]        // ✓ 遷移先：Bye が接続を閉じる
[l____________<(Note, Close)>]     // ✗ pack の中の Close：黙って無視され、この分岐は Note だけを送信する
struct Talking { }
```

自分の状態に `End` または `Close` という名前を付けることもできます。その場合、C# と agent はその名前を自分の状態に解決します。この場合に組み込みの遷移先を使うには、完全な名前 `org.unirail.Meta.Close` を書きます。

<a id="choosing-the-packs-of-a-branch"></a>
### 分岐の pack を選ぶ

すべての分岐は、pack の集合に解決されます。この集合は、属性の 2 つの省略可能な部分から得られます：

- ジェネリック引数 `PACKS`（Pack Set 式）
- 4 つのコンストラクターフィルター `KeepDoc`、`SkipDoc`、`KeepName`、`SkipName`

Pack Set 自体（`_<>`、`X<>`、Named Pack Set、スコープ、フィルターテンプレート）については、[Pack Set](#pack-sets) を参照してください。

![1 つの分岐の pack 収集パイプライン。PACKS タプルを左から右に読みます。@ なしで書いた要素は、タプルの順序で、分岐の pack リストに直接入ります。これらは、pack、ホストまたはプロジェクト（自身の pack のみ）、Named Pack Set、フィルターテンプレートの結果、その場に書いた _<...> です。X<...> は、その時点のリストから pack を取り除きます。@ 付きで書いた要素（@Project、@Host、@Pack、@NamedPackSet）は別のバッファーに入り、このバッファーは KeepDoc、SkipDoc、KeepName、SkipName の順に 4 つのフィルターを通ります。通過した pack は、リストの最後に追加されます。補足の注記：PACKS 引数がなく、フィルターが少なくとも 1 つある場合、プロジェクトの送信可能なすべての pack がバッファーに入ります。警告の注記：X<...> は、タプル内のどの位置にあっても、@ バッファーから pack を取り除きます。しかし、直接の pack を取り除くのは、その pack が X<...> より前にある場合だけです。](docs/img/dev-12-pack-collection.ja-JP.svg)

<a id="direct-packs-and--scopes"></a>
#### 直接の pack と @ スコープ

`PACKS` の中では、`@` 接頭辞によって要素の使われ方が決まります：

- **`@` なしの要素は直接の包含です。** その pack は常に分岐に追加され、4 つのフィルターは決して適用されません。
- **`@` 付きの要素はスコープです。** agent は、その中にある送信可能なすべての pack を、深さに関係なくバッファーに集めます。4 つのフィルターを通るのはこのバッファーだけで、通過した pack が分岐に追加されます。
- **`PACKS` が `@` スコープを持つ場合、フィルターはそのスコープにだけ作用します。** プロジェクト全体には決して適用されません。
- **直接の pack とフィルターされた pack はマージされ**、重複のない 1 つの集合になります。

| `PACKS` の要素 | `@` なし | `@` 付き |
|---------------------------------|-------------------------------------------------------------------------------------------------------|------------------------------------------------------------------|
| pack | その pack 自体 | その中に入れ子になった pack（再帰的に）。pack 自体は含まない |
| ホスト | ホストに直接宣言された pack だけ | ホスト内のすべての pack（深さに関係なく） |
| プロジェクト | プロジェクトの pack のうち、どのホストの中にもないものだけ | プロジェクトの送信可能なすべての pack |
| Named Pack Set | そのメンバー（直接の pack として） | そのメンバー（分岐フィルターに渡される） |
| フィルターテンプレート `F<@Scope>` | テンプレートの結果（テンプレート自身の属性でフィルターされたもの）、直接の pack として | - |
| `_<...>`、タプル `(A, B, ...)` | その要素（それぞれ独自の規則による） | - |
| `X<...>` | pack を取り除く（[分岐内で X<> を使って pack を取り除く](#removing-packs-with-x-inside-a-branch)を参照） | - |
| 接続 | エラー：「A branch of S names X (...) among its packs, and it is neither a pack, a Pack Set, a host nor a project.」 | 同じエラー |

各種要素の正確な選択規則については、[Pack Set](#pack-sets) を参照してください。分岐にとって最も重要なのは、次の 3 つの結果です：

- `[_____lr_____<MyProject>]` はプロジェクトのホストの外にある pack だけを送信しますが、`[_____lr_____<@MyProject>]` はプロジェクトの送信可能なすべての pack を送信します。プロジェクトやホストが自身の pack を持たず、そのホストや入れ子の pack が pack を含むことがあります。そのようなプロジェクトやホストを `@` なしで書くと、agent は警告を表示します：「The project `X` (line N) is written without `@`, so it adds only the packs declared right in it - none here. Its nested scopes (hosts, packs ) hold N transmittable pack (s): to send them, write `@X`.」
- 接続はスコープではありません。「この接続が運べるすべて」を指定するには、プロジェクト、ホスト、または Named Pack Set を使います。
- **`PACKS` 引数がなく**、フィルターが少なくとも 1 つある場合、フィルターは、ホストを含め深さに関係なく、自分のプロジェクトの送信可能なすべての pack に適用されます。`PACKS` もフィルターもない分岐は、pack を 1 つも選択しません。インポートしたプロジェクトの pack を使うには、そのプロジェクトをスコープとして書く（`<@ImportedProject>`）か、pack を列挙します。

<a id="the-branch-filters-keepdoc-skipdoc-keepname-skipname"></a>
#### 分岐フィルター KeepDoc、SkipDoc、KeepName、SkipName

4 つのコンストラクターパラメーターはすべて `string` 値で、既定値は `""` です。これは「フィルターなし」を意味します。各値は .NET の正規表現です：

| パラメーター | 照合対象 | 効果 |
|------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|---------------------------|
| `KeepDoc` | pack の**統合ドキュメントプール**：クラスレベルの `///` ドキュメントコメントとタグ（pack テーブルのその行で番号の後にあるテキスト。[番号テーブル](#numbers-tables)を参照）を、スペースでつないだもの | 一致する pack だけを残す |
| `SkipDoc` | 統合ドキュメントプール | 一致する pack を取り除く |
| `KeepName` | pack の**プロジェクト内のパス**：名前をドットでつないだもの（たとえば `Telemetry.Gps`、`Server.V2.Query`）。自分のプロジェクトの名前空間と名前は、これに含まれません。 | 一致する pack だけを残す |
| `SkipName` | 同じパス | 一致する pack を取り除く |

フィルターは決まった順序で適用されます：KeepDoc → SkipDoc → KeepName → SkipName。各ステップは、前のステップが残した pack に作用します。その結果、2 つの Keep フィルターは集合を小さくします（pack は両方に一致する必要があります）。その後、Skip フィルターが残りから pack を取り除きます。

フィルターは、空文字列をプレースホルダーにして位置で指定することも、C# の名前付き引数の構文を使って名前で指定することもできます：

```csharp
[l____________<@MyProject>(KeepName: @"(^|\.)V2\.")]   // 名前付き：KeepName まで直接飛ぶ
[l____________<@MyProject>("", "", @"(^|\.)V2\.")]     // 位置指定：KeepDoc と SkipDoc は空
```

パターンの照合方法：

- **部分文字列一致。** パターンはテキストのどの位置でも一致するため、`"status"` は `"final_status"` にも一致します。単語境界（`@"\bstatus\b"`）か、必要な pack だけに一致する別のパターンを使います。ドキュメントパターンでは `^`/`$` アンカーを使わないでください。ドキュメントコメントとタグは 1 つのテキストに結合されるためです。
- **`|` は正規表現の選択で、スペースは文字どおりに扱われます。** `"📈 | server"` は `"📈 "` または `" server"` を意味します。`"📈|server"` と書きます。
- **大文字と小文字を区別します。** パターンは、`IgnoreCase` やその他の照合オプションなしでコンパイルされます。
- **名前の先頭にドットはありません。** プロジェクトの最上位で宣言された pack は、`.Telemetry.Gps` ではなく `Telemetry.Gps` として照合されます。`@"(^|\.)Telemetry\."` は、任意のレベルの `Telemetry` スコープに一致します。`@"\.Telemetry\."` は、最上位ではこれに一致しません。
- **無効なパターンでは agent が停止します：**「Branch attribute at line N: KeepDoc pattern `...` is not a valid regex – ...」、続いて「Fix the regex and run again.」

分岐フィルターが適用されるのは、`@` スコープ、または `PACKS` がない場合のプロジェクト全体だけです。Named Pack Set またはフィルターテンプレートに属性として宣言したフィルターは別物です。それらは、そのセットのすべてのメンバーに適用されます（[Pack Set](#pack-sets) を参照）。

<a id="branch-pack-collection-examples"></a>
#### 分岐の pack 収集の例

以下の pack は、プロジェクト `MyProject` 内にあります。表は、各分岐について agent が解決する pack の集合を示します。各分岐は別々の Actor の状態に付いているため、分岐同士が pack を奪い合うことはありません。

<details>
<summary>MyProject の pack</summary>

```csharp
public interface MyProject
{
    /// 📈 cpu load
    class CpuLoad { float value; }

    /// 📈 server memory
    class MemUsage { long bytes; }

    /// ⛔ 📈 legacy load
    class OldLoad { float value; }

    class Telemetry
    {
        public class Gps   { double lat; double lon; }
        public class Speed { float kmh; }
    }

    class V2
    {
        public class Query     { int id; }
        public class QueryTest { int id; }
    }

    class StringMessage { string text; }
    class WarningEvent
    {
        /// critical
        public class DiskFull { int disk; }
        /// critical deprecated
        public class OldDiskFull { int disk; }
        public class Minor { int code; }
    }
    class ErrorEvent
    {
        /// critical
        public class Crash { string place; }
    }

    /// handshake
    class ClientHello { int version; }
    class ClientVersion { int version; }
    // ... ホストと接続
}
```

</details>

| 分岐 | 解決される pack | 理由 |
|------------------------------------------------------------------------------------------|--------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------|
| `[l____________<(CpuLoad, MemUsage)>]` | `CpuLoad`、`MemUsage` | 直接の pack のみ |
| `[l____________("📈")]` | `CpuLoad`、`MemUsage`、`OldLoad` | `PACKS` なし：プロジェクト全体に KeepDoc |
| `[l____________("📈\|server", "⛔")]` | `CpuLoad`、`MemUsage` | KeepDoc の後、SkipDoc が `OldLoad` を取り除く |
| `[l____________(KeepName: @"(^\|\.)Telemetry\.")]` | `Telemetry.Gps`、`Telemetry.Speed` | プロジェクト全体に KeepName |
| `[l____________<(StringMessage, @WarningEvent, @ErrorEvent)>("critical", "deprecated")]` | `StringMessage`、`WarningEvent.DiskFull`、`ErrorEvent.Crash` | `StringMessage` は直接の pack です。<br>フィルターが見るのは、2 つのスコープに入れ子になった pack だけです：`Minor` は critical ではなく、`OldDiskFull` は deprecated です。 |
| `[l____________<@MyProject>(KeepName: @"(^\|\.)V2\.")]` | `V2.Query`、`V2.QueryTest` | プロジェクトスコープに KeepName |
| `[l____________<@MyProject>("📈", SkipName: @"Old")]` | `CpuLoad`、`MemUsage` | KeepDoc の後に SkipName |
| `[L____________<Next>("handshake")]` | `ClientHello` | 遷移分岐、プロジェクト全体へのフィルター |
| `[L____________<Next, (ClientHello, ClientVersion)>]` | `ClientHello`、`ClientVersion` | 直接の pack を持つ遷移分岐 |
| `[l____________<(CpuLoad, MemUsage)>("⛔")]` | `CpuLoad`、`MemUsage` | **フィルターは無視される**：`PACKS` に `@` スコープがない |

最後の行は、実際に起こる落とし穴です。`@` スコープを持たない `PACKS` 引数と一緒にフィルターを指定すると、フィルターには作用する対象がありません。agent は警告しません。列挙した pack とフィルターした pack を一緒に使うには、スコープをタプルに入れます：`[l____________<(CpuLoad, @Telemetry)>(KeepName: "Gps")]`。

フィルターテンプレートは、フィルターしたスコープの再利用可能な形です。次のテンプレートは、ドキュメントプールに `🔠` を含む各 pack を残します。接続の唯一の状態で、どちらの側もこれらの pack を送信できます：

```csharp
[KeepDoc("🔠")] interface Tagged<SCOPE> { }

interface Saving : Connects<Editor, Store>
{
    [_____lr_____<Tagged<@MyProject>>]
    struct Start { }
}
```

<a id="removing-packs-with-x-inside-a-branch"></a>
#### 分岐内で X<> を使って pack を取り除く

`PACKS` 内の `X<...>` は常に pack を取り除き、フィルターはこれに適用されません。直接の pack については、タプル内での位置が重要です。`X<...>` が取り除くのは、**それより前の**要素が追加した pack で、後の要素の pack は取り除きません：

| `PACKS` | 結果 |
|----------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------|
| `<(Server, X<Server.Ack>)>` | `Server` に宣言された pack（`Ack` を除く） |
| `<(X<Server.Ack>, Server)>` | `Server` に宣言されたすべての pack：減算が先にあり、何も取り除かなかった |
| `<(NamedSet, X<B>)>` | セットのメンバー（`B` を除く） |
| `<(All<@Server>, X<(Server.Ack, Server.Nack)>)>`（`interface All<SCOPE> { }` の場合） | `Server` 内のすべての pack（深さに関係なく、`Ack` と `Nack` を除く）：フィルターテンプレートの結果は直接の pack |

`X<...>` は、同じ `PACKS` の `@` スコープからも、タプル内のどの位置にあっても pack を取り除きます。これは、agent がタプル全体を読んだ後で、`@` の pack をフィルターして追加するためです。その時点で、agent は `X<...>` が指定する pack を除外します。`<(@Server, X<Server.Ack>)>` と `<(X<Server.Ack>, @Server)>` は、どちらも `Server` 内の `Ack` 以外のすべての pack を返します。

<a id="dispatch-by-wire-id-and-uniqueness"></a>
### ワイヤー ID によるディスパッチと一意性

ワイヤー上では、受信器は pack をワイヤー ID だけで識別します。Actor の中では、受信した pack の分岐をワイヤー ID だけが選び、次にその分岐がハンドラーと次の状態を決めます。このため、1 つの分岐は多くの pack を選択肢として運ぶことができます。たとえば、C# メソッド `LogEvent(...)` の 4 つのオーバーロードは、4 つの pack を列挙する分岐を持つ 1 つの状態になります。各 pack は独自の ID と独自の生成されたハンドラーを持ちます：

```csharp
class NoArg { } // 「引数なし」を表す空の pack

interface LogEventActor : Actor
{
    [l____________<(NoArg, StringMessage, WarningEvent, ErrorEvent)>]
    struct LogEvent { }
}
```

その結果、複数の種類のどれかになるデータは複数の pack としてモデル化し、ワイヤー ID が判別子になります。分岐は、ある側が送信できる pack を列挙します（[フィールドと型](#fields-and-types)を参照してください）。

この規則には後半があります。pack を列挙する分岐は、その pack を*占有*します。そして **1 つの pack を占有できるのは、アクティブスコープ内で側ごとに最大 1 回です。** 占有が 2 つあると、ディスパッチャーはワイヤー上の同じ pack に対して 2 つのハンドラーを持ち、次の状態も 2 つになることがあります。アクティブスコープは Actor の形によって決まります（[チェーンか関数グループか](#chain-or-function-group-the-two-shapes-of-an-actor)を参照してください）：

| Actor の形                         | チェックされるアクティブスコープ            | pack が現れてよい回数                                                         |
|-------------------------------------|---------------------------------|---------------------------------------------------------------------------|
| チェーン（遷移あり）             | 各状態を個別に、側ごと | 状態ごと、側ごとに 1 回。<br>同じ pack が別の状態に再び現れてもかまいません。 |
| 関数グループ（据え置き分岐のみ） | すべての状態をまとめて、側ごと   | Actor 全体で側ごとに 1 回                                      |

スコープは側ごとなので、1 つの pack が 1 つの状態の左側の分岐と右側の分岐の両方にあってもかまいません。しかし同じ側では、2 つの占有は必ず衝突します。2 つの据え置き分岐による占有でも衝突します：

```csharp
[l____________<A>]
[____________r<A>]          // ✓ どちらの側からも A：左側の占有 1 つ、右側の占有 1 つ
struct One { }

[_____lr_____<(A, B)>]
[l____________<B>]          // ✗ B を左側が 2 回占有：lr 分岐は左側の分岐でもある
struct Two { }

[l____________<(A, B)>]
[l____________<C>]          // ✓ 1 つのリストを 2 行に分けただけで、2 回現れる pack はない：1 つの分岐にマージされる
struct Three { }
```

アクティブスコープ内で 1 つの pack が同じ側で 2 回占有されると、agent は次のようなレポートを出して停止します。`NO_COLOR` が設定されている場合、レポートに色は付きません。

<details>
<summary>FSM のあいまいさのレポート</summary>

```text
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  FSM AMBIGUITY  ·  same packet ID claimed by multiple handlers
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  actor:  Link.Job
  side:   Left host
  scope:  active scope of state 'Processing'
  ▌ packet  Outcome   (com.demo.Shop.Outcome)
  ├─ state 'Processing'  ·  Stay  ·  line 32
  └─ state 'Processing'  ·  Transitional → End  ·  line 32
  ...
[ERR] FSM Ambiguity detected – see report above.
```

レポートは、衝突する各 pack と、その各占有を列挙します。占有ごとに次のものを示します：

- 状態
- Stay、または遷移先付きの Transitional
- 行番号、または接ぎ木された状態の場合は「grafted from」

レポートは、衝突する pack をほかの分岐から取り除く `X<...>` も示します。

</details>

agent は、同じ側の分岐のうち遷移先の状態が同じものを、それらのすべての pack を持つ 1 つの分岐にマージします。1 つの状態の 2 つの据え置き分岐もこれに含まれます。その結果、pack のリストを多くの属性行に分けることはできますが、同じ pack を 2 回列挙することはできません。

Actor のすべての分岐が空の pack リストに解決されると、その Actor には送信するものがありません。この場合、agent は停止します：「The actor X (line N) does not have any packs to transmit: every branch of its states resolves to an empty list of packs...」。よくある原因は `@` のないプロジェクトまたはホストで、[直接の pack と @ スコープ](#direct-packs-and--scopes)の警告がそれを示します。

<a id="when-one-payload-must-mean-two-things"></a>
#### 1 つのペイロードに 2 つの意味を持たせる場合

同じデータが 1 つの状態で異なる結果を起こす必要がある場合があります。たとえば、通常の更新は状態を保ち、最後の更新は状態を終わらせます。同じ pack を 2 回列挙しないでください。代わりに、[継承](#building-packs-from-packs)によって最初の pack から 2 つ目の pack を作ります。2 つ目の pack は同じフィールドと独自のワイヤー ID を持ちます：

```csharp
class StatusPayload { string message; }
class FinalStatusPayload : StatusPayload { } // 同じフィールド、新しい pack ID

interface Job : Actor
{
    int Actor.MaxActiveInstances => 8;

    [L____________<Processing, JobStart>]
    struct Start { }

    [l____________<StatusPayload>]           // 状態はそのまま
    [L____________<End, FinalStatusPayload>] // 状態は先へ進む
    struct Processing { }
}
```

同じ分け方はタグでもできますが、どちらのパターンも相手の pack に一致しないようにしてください。たとえば、pack にタグ `status` と `final_status` がある場合、単なる `"status"` は `final_status` にも一致し、agent は FSM のあいまいさを報告します。単語境界を使うと、2 つのパターンが分かれます：

```csharp
[l____________(@"\bstatus\b")]
[L____________<End>(@"\bfinal_status\b")]
struct Processing { }
```

<a id="broad-inclusions-next-to-explicit-branches"></a>
#### 明示的な分岐の隣にある広範な包含

広範な包含とは、ホスト全体、プロジェクト、または再帰スコープのことです。広範な包含は、同じスコープの別の分岐が同じ側ですでに占有している pack を占有することがあります。これを防ぐには、明示的な分岐を先に宣言します。次に、各広範な包含から、それらの分岐がその側で所有する pack を取り除きます。これは、広範な包含を使う側ごとに別々に行います：

- 左側には `l____________`
- 右側には `____________r`
- `_____lr_____` の両方の半分

関数グループ Actor では、スコープは Actor 全体です：

```csharp
struct DeviceB : Host
{
    public class Ack { }
    public class Nack { int code; }
    public class Reading { int value; }
    public class Health { byte level; }
}

interface Bus : Connects<DeviceA, DeviceB>
{
    interface Replies : Actor
    {
        [____________r<(DeviceB.Ack, DeviceB.Nack)>]
        struct Acks { }

        // DeviceB が宣言するそれ以外のすべて：Reading、Health
        [____________r<(DeviceB, X<(DeviceB.Ack, DeviceB.Nack)>)>]
        struct Others { }
    }
}
```

`@` のない `DeviceB` は直接の包含なので、`X<>` はその後に置く必要があります。`@DeviceB`（任意の深さのすべての pack）の場合、`X<>` はどの位置でも機能します。[分岐内で X<> を使って pack を取り除く](#removing-packs-with-x-inside-a-branch)を参照してください。

<a id="chain-or-function-group-the-two-shapes-of-an-actor"></a>
### チェーンか関数グループか：Actor の 2 つの形

Actor の状態は 2 つの形のうち厳密に 1 つを持ち、agent は分岐からその形を判断します：

- **チェーン。** 少なくとも 1 つの状態が遷移分岐を持ち、状態は 1 つのつながった状態マシンになります。**すべての状態は、初期状態から遷移によって到達可能である必要があります。** 初期状態とは、最初に宣言された状態です。据え置き分岐だけを持ち、遷移が到達する状態は、チェーンの通常の状態、つまり最終的な作業状態です。そこから出る分岐はないので、Actor は接続が終わるまでその状態に留まります。[Actor0](#actor0-the-connections-own-actor) の `Ready` がその例です。しかしこの状態でも、`[Deadline]` または `[Idle]` の制限は名前付き Actor のインスタンスを終わらせることができます。[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください。
- **関数グループ。** 遷移分岐を持つ状態がないので、FSM は決して動かず、すべての状態が常にアクティブです。各状態は、ファイアアンドフォーゲットの操作の名前付きグループです。どの側も主導せず、対話ごとにインスタンスは作成されません。生成されたクラスは 1 つの共有オブジェクト `one` を保持し、それがすべての接続に対応します。

**2 つの形を混在させるとエラーになります。** 据え置き分岐だけを持ち、どの遷移も到達しない状態は、チェーンと同じ Actor に置けません：

```csharp
interface Work : Actor
{
    int Actor.MaxActiveInstances => 4;

    [L____________<Running, JobStart>]
    struct Start { }

    [l____________<JobChunk>]
    [L____________<End, JobDone>]
    struct Running { }

    [____________r<Note>] // 拒否される：ここへ至る遷移がない
    struct Overlay { }
}
```

<details>
<summary>agent のエラーメッセージ</summary>

```text
[FSM Integrity Error] Actor 'Link.Work' (line 21) illegally mixes linked and isolated states.
  Linked chain states : 'Start', 'Running'  ( reachable from the initial state 'Start' )
  Isolated states     : 'Overlay'  ( no transition leads to them )
An Actor's FSM must be strictly one of the following:
  • Stateful Actor  – A single, connected state machine. ...
  • Singleton Actor – A collection of completely independent states using ONLY non-transitional branches ...
Resolution: Extract the isolated states into their own separate Actor.
```

</details>

これを修正するには、孤立した状態を別の Actor に移します。その Actor は、チェーンの隣にある関数グループになります：

```csharp
interface WorkNotes : Actor
{
    [____________r<Note>]
    struct Overlay { }
}
```

最初に宣言された状態が初期状態なので、宣言の順序は重要です。チェーンの最初に宣言された状態が据え置き分岐だけを持つ場合、それは出口のない初期状態になります。チェーンのほかの状態には到達できず、同じエラーがそれらを孤立した状態として示します：

```csharp
interface Work : Actor
{
    int Actor.MaxActiveInstances => 4;

    [l____________<JobChunk>]          // ✗ 最初に宣言されたので初期状態になる。そこから出る遷移はない
    struct Running { }

    [L____________<Running, JobStart>] // 孤立した状態として報告される
    struct Start { }
}
```

`Start` を先に宣言すると、同じ 2 つの状態が有効なチェーンになります。

![3 つの Actor が横に並んでいます。左側は有効と示されたチェーンです。Start から Running への遷移があり、Running には据え置きのループと End への遷移があります。遷移によって到達する最終状態 Ready は、据え置きのループだけを持ちます。説明文には、すべての状態が最初に宣言された状態から到達可能であると書かれています。また、ディスパッチテーブルは側ごとの現在の状態の分岐であるとも書かれています。中央は有効と示された関数グループで、据え置きのループだけを持つ 3 つの状態があり、その間に矢印はありません。3 つともまとめてアクティブとして強調表示されています。説明文には、ディスパッチテーブルは側ごとのすべての状態をまとめたものであり、インスタンスは作成されないと書かれています。右側は拒否と示されたもので、Start から Running、End へのチェーンです。その隣に、据え置きのループを持ち、そこへ至る矢印のない別の状態 Overlay があります。説明文はエラー「illegally mixes linked and isolated states」を引用し、その状態を専用の Actor に移すように書いています。](docs/img/dev-12-actor-shapes.ja-JP.svg)

|                              | チェーン                                                    | 関数グループ                                                          |
|------------------------------|----------------------------------------------------------|-------------------------------------------------------------------------|
| 遷移分岐を持つ    | はい、少なくとも 1 つ                                        | なし                                                                    |
| 同時にアクティブな状態      | 現在の状態だけ                                   | すべての状態                                                              |
| ワイヤー ID の一意性           | 状態ごと、側ごと                                      | すべての状態にわたって、側ごと                                             |
| 主導する側                    | 現在の状態で遷移分岐を持つ側 | なし：両側は対等                                           |
| インスタンス                    | 作成され、終了する（`MaxActiveInstances` を参照）              | なし：1 つの共有オブジェクト。<br>agent は `MaxActiveInstances` を無視し、警告を表示します。 |
| agent のメッセージでの名前 | 「Stateful Actor」                                         | 「Singleton Actor」                                                       |

名前付きのチェーン Actor は、RPC 呼び出しの形（Call → Reply → End）そのものでない限り、`MaxActiveInstances` を宣言する必要があります。関数グループ Actor には `MaxActiveInstances` は不要です。どちらの規則についても、[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください。

<a id="multi-path-transitions-and-loops"></a>
### 複数の経路を持つ遷移とループ

結果が複数ありうる状態は、遷移先がそれぞれ異なる複数の遷移分岐を持ちます。これらの分岐はすべて、その状態を主導する側に属し、受信器はワイヤー ID から結果を知ります：

```csharp
interface Vault : Actor
{
    int Actor.MaxActiveInstances => 4;

    [L____________<Evaluating, AccessRequest>]
    struct Start { }

    [____________R<VaultOpen, (AccessGranted, LimitedAccessGranted)>] // 成功、2 つの形
    [____________R<Close, AccessDenied>]                               // 失敗：接続が閉じる
    struct Evaluating { }

    [_____lr_____<VaultData>]        // 両側がデータを交換し、状態はそのまま
    [L____________<End, VaultLeave>] // Client が離れ、対話が終わる
    struct VaultOpen { }
}
```

遷移先は前の状態を指すこともできるので、チェーンはループできます。次の接続には以下があります：

- 最初の状態から出る 2 つの経路
- 対話が通過するだけの状態
- 更新のサイクル

```csharp
interface Viewing : Connects<Editor, Viewer>
{
    [L____________<LayoutSent, Layout>] // まずレイアウト…
    [L____________<Operate, Document>]  // …またはすぐにドキュメント
    struct Start { }

    [L____________<Operate, Document>] // 通過するだけ：レイアウトの後にドキュメントが続く
    struct LayoutSent { }

    [____________r<ShowCode>]          // Viewer のコマンド、状態はそのまま
    [____________R<Refresh, UpToDate>] // Viewer が最新のデータを求める
    struct Operate { }

    [L____________<Operate, (Document, UpToDate)>] // 最新のデータ、または「変更なし」
    struct Refresh { }
}
```

ログインのサイクルも同じ形です。状態 `One` では、両側が通常の pack を送信し、右側が `[____________R<Live, Login>]` でピアをログインさせます。`Live` では、両側が同じ通常の pack を送信し、`[____________R<One, Logout>]` で戻ります。

<a id="grafting-a-flow-from-another-actor"></a>
### 別の Actor からフローを接ぎ木する

遷移先は、別の Actor、さらには別の接続で宣言された状態でもかまいません。この場合、agent はそのフローを現在の Actor に**接ぎ木**します：

1. agent は、初期状態から状態グラフをたどります。
2. 分岐が現在の Actor の外にある状態を遷移先にしている場合、agent はその状態をその分岐と一緒にコピーします。次に、その分岐をコピーに向けます。
3. agent はコピーからたどり続け、そこから到達可能なすべての状態をコピーします。`End` と `Close` で停止します。

その結果、再利用可能なブロックを 1 回書けば、それを任意の数の Actor に接ぎ木できます。典型的なブロックは、標準の終了処理とエラーのフローです：

```csharp
interface Link : Connects<Client, Server>
{
    // ほかの Actor に接ぎ木する終了処理
    interface CommonFlows : Actor
    {
        [L____________<Closing, Goodbye>]
        struct Leaving { }

        [____________R<End, GoodbyeAck>]
        struct Closing { }
    }

    interface Job : Actor
    {
        int Actor.MaxActiveInstances => 8;

        [L____________<Running, JobStart>]
        struct Start { }

        [l____________<JobChunk>]
        [____________r<JobDone>]
        [L____________<CommonFlows.Leaving, JobCancel>] // Leaving と Closing が Job にコピーされる
        struct Running { }
    }
}
```

接ぎ木の後、`Job` は 4 つの状態を持ちます：`Start`、`Running`、`Leaving`、`Closing`。

接ぎ木の詳細：

- **その状態に解決される C# の名前なら、どれでも使えます。** たとえば `CommonFlows.Leaving` のような相対名でもかまいません。別の接続の状態には、たとえば `com.demo.actors.Demo.Shared.CommonFlows.Leaving` のような完全修飾名を使えます。
- **外部の状態は Actor ごとに 1 回だけコピーされます。** それを遷移先にする分岐がいくつあっても同じです。
- **コピーは元の状態の番号を保ちます。** 遷移先の Actor で、コピーは新しい番号を受け取りません。
- **分岐の文字は位置を保ちます。** コピーの中でも、`L` はコピーを受け取る接続の最初のホストを意味します。コピー元の接続のホストの順序が異なる場合、ブロックの側は入れ替わります。
- **コピー元のブロックも Actor です。** 上の `CommonFlows` は、独自の生成されたクラスを持つ `Link` の Actor であり、agent はほかの Actor と同じようにそれをチェックします。形が Call → Reply → End であれば `MaxActiveInstances` は不要ですが、それより長いブロックには必要です。
- **状態名は一意である必要があります。** 接ぎ木された状態がローカルの状態と同じ名前を持つ場合、agent は停止します。そのレポートは次のとおりです：
  - Actor の状態マップ全体を出力します。
  - 各状態に `(Original)` または `(Grafted from X, original line: N)` の印を付けます。
  - 衝突に `[!]` の印を付けます。
  - 最後に「State name collision detected. Reusable FSM blocks must be grafted into Actors where their state names do not conflict with existing ones.」と出力します。

  遷移先の Actor またはブロックで、状態の名前を変更します。

<a id="what-the-generator-produces-for-actors-and-states"></a>
### ジェネレーターが Actor と状態に対して生成するもの

ジェネレーターは、Actor ごとにクラスを作ります。たとえば `Actor0` や `Job` です。このクラスは、接続と、グループ化用のインターフェイスがあればその名前を付けた名前空間に置かれます。クラスの中で、`State` は状態ごとに 1 つの入れ子クラスを保持します。これには、接ぎ木されたコピーと、組み込みの `CLOSE_` と `END_` も含まれます：

| 生成されるメンバー                                                                                     | 内容                                                                                                                                                                                                                                                                                   |
|------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `State.<Name>.ONE`                                                                                   | 状態の唯一のインスタンス（状態はデータを保持しない）                                                                                                                                                                                                                                            |
| `State.<Name>.uid`                                                                                   | 状態の番号。<br>接ぎ木されたコピーは元の状態の番号を持つので、1 つの Actor の 2 つの状態が同じ番号を共有することがあります。                                                                                                                                                                              |
| `State.O`                                                                                            | 初期状態のインスタンス                                                                                                                                                                                                                                                                 |
| `State.<Name>.Transmitter`（`State.<Name>.ONE.transmitter` でアクセス）                                | このホストがその状態で送信できる pack ごとに 1 つの送信メソッド：<br>フィールドを持つ pack には `send(pack, conn)`<br>空の pack には `send_<Pack>(conn)`<br>Java の Value Pack には `send_<Pack>(value, conn)`<br>名前付き Actor では、各送信メソッドは最後のパラメーターとして Actor のインスタンスも受け取ります。 |
| `State.<Name>.OnReceiveD.<Pack>.handlers`（C#）、`State.<Name>.OnReceived.<Pack>.handlers`（Java）     | その状態でその pack を受信した後に実行されるハンドラー                                                                                                                                                                                                                              |
| `State.<Name>.OnSerializeD.<Pack>.handlers`（C#）、`State.<Name>.OnSerialized.<Pack>.handlers`（Java） | その状態からその pack を送信した後に実行されるハンドラー                                                                                                                                                                                                                                |
| `OnActivate`                                                                                         | 状態に入ったときに実行される挿入ポイント。<br>状態の `[TransmitTimeout]` とステージ（`[ReceiveTimeout]`）も接続に設定します。                                                                                                                                          |
| `CLOSE_`                                                                                             | 入ったときに接続の最後の送信を開始する：キューにある pack を送信し、その後で接続を閉じる                                                                                                                                                                                   |
| `END_`                                                                                               | 入ったときに Actor のインスタンスを解放する（Actor0 の場合：初期状態に戻る）                                                                                                                                                                                                                |

ハンドラークラスの名前は、pack のパスをアンダースコアでつないだものです。たとえば `Server_Invitation` です。ハンドラーは次のパラメーターを受け取ります：

- pack（空の pack には pack のパラメーターがない）
- 接続
- Actor のインスタンス
- この pack の後で Actor がいる状態の送信器

遷移 pack の後では、ハンドラーは遷移先の状態の送信器を受け取ります。据え置き pack の後では、現在の状態の送信器を受け取ります。`End` または `Close` へ至る pack の後、またはこのホストが次の状態で何も送信できない場合、ハンドラーは送信器を受け取りません。その結果、ハンドラーは次の状態が許可する pack でだけ応答できます。

<details>
<summary>Dart の詳細</summary>

Dart には入れ子の型がないため、Dart では状態はトップレベルのクラスです。たとえば `Room_State_Start` と、その `Room_State_Start_Transmitter` です。Actor のクラスは、C# の名前を静的メンバーとして公開します：`Link.Room.State.O.transmitter.send_RoomJoin( pack, conn, actor )`、`Room.State.Start.ONE`、`Room.State.Start.OnReceiveD.RoomJoin.handlers.subscribe( f )`。ほかの例：

- 関数グループ：`Notify.Messages.send_Note( note, conn )`
- RPC の応答側：`ping.OnReceiveD.Ping.handlers`
- 接続のイベント：`Connection.OnEvent.handlers`

接続のファイルはその Actor もエクスポートするので、`Link/Connection.dart` を `Link` として 1 回インポートすれば `Link.Room` にアクセスできます。型の名前だけがフラットなままです。たとえば `Room_State_Inside_Transmitter` です。

</details>

遷移 pack が送信または受信されると、生成されたコードは次の手順をこの順序で行います：

1. Actor の状態が変わります（`OnNewState`）。完全な Actor では、これにより epoch も 1 増えます。
2. 自分のハンドラーが実行されます。
3. 新しい状態の `OnActivate` が実行されます。

両方のホストが同じ pack で同じ動きをするので、それぞれの FSM のレプリカは追加の pack なしで同期した状態を保ちます。

各状態は自分の pack も守ります。pack を送信する前に、現在の状態はそのワイヤー ID をチェックします。状態がその pack を許可しない場合、状態はその pack を拒否します。状態はその pack を `DISCARDED_BYSTATE`（「Sending unexpected id ... at State ...」）として送信器のエラーハンドラーに報告します。受信側では、状態が想定していない ID を受け取ることがあります。状態はその ID を受信器のエラーハンドラーに報告します（「Receiving unexpected id ... at State ...」）。

次は、AdHoc の `Communication` 接続の Agent 側を C# で書いたものです（[実際の状態マシン](#a-real-state-machine-adhocs-communication-connection)を参照してください）：

```csharp
// VersionMatching での Server.Invitation（空の pack）は Actor0 を Login に移す：ハンドラーは Login の送信器を受け取る
Actor0.State.VersionMatching.OnReceiveD.Server_Invitation.handlers += (conn, actor, transmitter) =>
{
    PersonalVolatileUUID(out var hi, out var lo); // Agent のヘルパー、生成されたものではない
    transmitter.send(new Agent_.Login { uuid_hi = hi, uuid_lo = lo }, conn);
};

// Server.Progress は Project の据え置き分岐：状態は変わらない。Agent は Project で何も送信しないので、
// ハンドラーは送信器を受け取らない
Actor0.State.Project.OnReceiveD.Server_Progress.handlers += (pack, conn, actor) => TaskProgress.show(pack);

// 最初の pack は初期状態から送信される
Actor0.State.O.transmitter.send(new Agent_.Version { uid = (ushort)VER }, connection);
```

Server 側は Java で、ログインに `LoginResponse` の送信器で応答します：

```java
Actor0.State.Login.OnReceived.Agent_Login.handlers.add(
        (pack, conn, actor, transmitter) -> transmitter.send_Server_Invitation(conn)); // State.LoginResponse.Transmitter
```

インスタンスの作成、制限、プール、および自分のハンドラーを呼び出すスレッドについては、[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください。

<a id="worked-state-machine-examples"></a>
### 状態マシンの実例

これらの例は完全な Actor を使うので、`MaxActiveInstances` を宣言しています（[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください）。agent は、このプロパティの 2 つの形をどちらも受け付けます：`int Actor.MaxActiveInstances => N;` と `int MaxActiveInstances => N;`。

**バトンパス：主導する側が入れ替わる。** 各状態を一方の側が主導し、ハンドシェイクが終わるまで主導権が一方の側から他方の側へ移ります：

```csharp
interface SecureHandshake : Actor
{
    int Actor.MaxActiveInstances => 1;

    [L____________<AwaitingChallenge, ClientHello>]
    struct Initializing { }

    [____________R<Verifying, (AuthChallenge, UpgradeRequest)>]
    struct AwaitingChallenge { }

    [L____________<Finalizing, ChallengeResponse>]
    struct Verifying { }

    [____________R<End, (AccessOk, AccessDenied)>]
    struct Finalizing { }
}
```

**一方の側がストリームを送り、他方の側が制御する。** Client は追従側で、データを自由に送信しますが、状態を動かすのは Server だけです。Server が状態を制御するのは、状態がそのように書かれているからであり、Server がサーバーだからではありません：

```csharp
interface TelemetryStream : Actor
{
    int Actor.MaxActiveInstances => 4;

    [l____________<(SensorData, GpsCoords)>] // Client がストリームを送り、状態はそのまま
    [____________R<Paused, PauseCmd>]        // Server がストリームを一時停止する
    [____________R<Close, Terminate>]        // Server が接続全体を終わらせる
    struct Active { }

    [____________R<Active, Resume>]
    struct Paused { }
}
```

**共同作業、確定するのは一方だけ。** 両側が編集しますが、確定できるのは Client だけで、その後に Server が判断します：

```csharp
interface CollaborativeEdit : Actor
{
    int Actor.MaxActiveInstances => 5;

    [_____lr_____<(TextInsert, TextDelete, CursorMove)>] // 両側が編集する
    [L____________<Reviewing, FinalizeDoc>]              // 確定するのは Client だけ
    struct Editing { }

    [____________R<Editing, (Approved, NeedsChanges)>]
    struct Reviewing { }
}
```

<details>
<summary>プロジェクト全体を 1 行で</summary>

プロジェクトに `@` を付けると、両側はプロジェクトのすべての送信可能な pack を送信でき、状態は決して変わりません。これは、状態が 1 つの関数グループです：

```csharp
public interface GameProject
{
    class UserPoint    { float X; float Y; float Z; }
    class PlayerAction { int ActionId; }
    class ServerUpdate { int Health; }
    // ... さらに pack：プロジェクト内、ホスト内、pack 内の入れ子

    /// <see cref="InCS"/>
    struct PlayerClient : Host { }

    /// <see cref="InJAVA"/>
    struct GameServer : Host { }

    interface GameplayCommunication : Connects<PlayerClient, GameServer>
    {
        interface MainActor : Actor
        {
            [_____lr_____<@GameProject>]
            struct Playing { }
        }
    }
}
```

`@GameProject` は、プロジェクト内のどこで宣言された pack でも集めます。`@` のない `<GameProject>` は、ホストの外にある pack だけを与えます。

</details>

<a id="a-real-state-machine-adhocs-communication-connection"></a>
### 実際の状態マシン：AdHoc の Communication 接続

AdHocAgent は `Communication` 接続を通じてジェネレーターと通信します。AdHoc はこの接続を、自身のプロトコルの記述 `AdhocProtocol.cs` で宣言しています。状態が接続本体に直接書かれているので、接続全体が Actor0 の状態マシンです。次のコードでは、agent が実際のファイルに書き込む `/*…*/` の番号マークを省いています。

```csharp
interface Communication : Connects<Agent, Server>
{
    // Named Pack Set：Server の 2 つの最終応答
    interface Info_Result : _<(Server.Info, Server.Result)> { }

    [TransmitTimeout(12)]
    [L____________<VersionMatching, Agent.Version>] // Agent が自分のバージョンで開始する
    struct Start { }

    [TransmitTimeout(1)]
    [____________R<Login, Server.Invitation>] // バージョンが受け入れられた
    [____________R<Close, Server.Info>]       // バージョンが拒否された、理由付き
    struct VersionMatching { }

    [L____________<LoginResponse, Agent.Login>]
    struct Login { }

    [TransmitTimeout(12)]
    [____________R<TodoJobRequest, (Server.Invitation, Server.InvitationUpdate)>] // 受け入れられた、新しい UUID 付きの場合もある
    [____________R<Close, Server.Info>]                                          // 拒否された
    struct LoginResponse { }

    [TransmitTimeout(2)]
    [L____________<Project, Agent.Project>] // ジョブ：生成の元になる記述
    struct TodoJobRequest { }

    [ReceiveTimeout(600)]
    [____________R<Close, Info_Result>] // 結果、または結果がない理由
    [____________r<Server.Progress>]    // Server が行っていること、何回でも
    struct Project { }
}
```

![AdHoc プロトコルの Communication 状態マシンを U 字形に描いた図です。上段には左から右へ Start、VersionMatching、Login があります。下段には右から左へ LoginResponse、TodoJobRequest、Project があります。終端の Close は中央にあります。Agent が主導する Start は、Agent.Version で VersionMatching へ進みます。Server が主導する VersionMatching は、Server.Invitation で Login へ、または Server.Info で Close へ進みます。Agent が主導する Login は、Agent.Login で LoginResponse へ進みます。Server が主導する LoginResponse は、Server.Invitation または Server.InvitationUpdate で TodoJobRequest へ、または Server.Info で Close へ進みます。Agent が主導する TodoJobRequest は、Agent.Project で Project へ進みます。Server が主導する Project は、Server.Progress でループし、Server.Info または Server.Result で Close へ進みます。Agent が送信する pack の矢印はオレンジ色で、Server が送信する pack の矢印は青色です。タイムアウトを宣言する各状態にはその値が表示され、Login はタイムアウトを宣言していません。](docs/img/dev-12-communication-fsm.ja-JP.svg)

1 回の実行の手順：

| 状態             | 主導する側  | 送信される pack                                                            | 次の状態                 |
|-------------------|--------|-----------------------------------------------------------------------|----------------------------|
| `Start`           | Agent  | `Agent.Version`                                                       | `VersionMatching`          |
| `VersionMatching` | Server | `Server.Invitation` / `Server.Info`                                   | `Login` / `Close`          |
| `Login`           | Agent  | `Agent.Login`                                                         | `LoginResponse`            |
| `LoginResponse`   | Server | `Server.Invitation` または `Server.InvitationUpdate` / `Server.Info`      | `TodoJobRequest` / `Close` |
| `TodoJobRequest`  | Agent  | `Agent.Project`                                                       | `Project`                  |
| `Project`         | Server | `Server.Progress`（据え置き、繰り返し）/ `Server.Info` または `Server.Result` | `Project` / `Close`        |

この例が示すこと：

- 主導する側は、状態ごとに Agent と Server の間で入れ替わります。
- `VersionMatching` と `LoginResponse` には、それぞれ出口が 2 つあります。
- `Info_Result` は Named Pack Set で、分岐の `PACKS` として使われます。
- `Project` は、終端の遷移と一緒に据え置き分岐（`Progress`）を持ちます。
- 接続全体のタイムアウトは Actor0 の状態にあります：送信の制限と、`Project` ではステージです。

この状態マシンに対する Agent のハンドラーについては、[ジェネレーターが Actor と状態に対して生成するもの](#what-the-generator-produces-for-actors-and-states)を参照してください。このやり取りの前後で Agent が行うことについては、[AdHocAgent](#adhocagent) を参照してください。

<a id="actor-state-and-branch-rules-at-a-glance"></a>
### Actor、状態、分岐の規則の一覧

| 規則                                                                                                                                       | agent によるチェック                                                                         |
|--------------------------------------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------|
| 物理的な接続には、少なくとも 1 つの状態を持つ Actor が少なくとも 1 つある。                                                                      | エラー                                                                                        |
| Actor は別の Actor の中で宣言しない。<br>Actor の名前とその最も外側のグループの名前は、生成された接続自身が使う名前ではない。 | エラー。<br>コンソールでは、agent が新しい名前を提案し、Actor の名前を変更します（そのような名前の場合は終了コード 123）。 |
| 状態は、接続または Actor の中にある、少なくとも 1 つの分岐属性を持つ空の構造体である。<br>そこにある構造体はすべて状態である。         | エラー（終了コード 22）                                                                         |
| 初期状態は、最初に宣言した状態である。                                                                                     | -                                                                                            |
| Actor0 は、接続本体が状態を宣言する場合にだけ存在する。                                                                               | -                                                                                            |
| Actor はチェーン（各状態が最初の状態から到達可能）または関数グループ（据え置き分岐のみ）である。両方であることはない。            | エラー                                                                                        |
| 名前付きのチェーン Actor は `MaxActiveInstances` を宣言する。例外は Call → Reply → End の形を持つ Actor である（[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime)）。 | エラー |
| 分岐属性は構造体にだけ付ける。RPC マーカー `L____________` / `____________R` から派生するインターフェイスはない。                       | C# のエラー / エラー                                                                             |
| 状態名は、接ぎ木されたコピーも含めて Actor 内で一意である。                                                                               | エラー、状態マップ付き                                                                      |
| 状態の遷移分岐は、すべて同じ側のものである。                                                                                  | エラー                                                                                        |
| 遷移先は、この Actor の状態（または接ぎ木による別の Actor の状態）、`End`、`Close` のいずれかである。                                 | エラー                                                                                        |
| 各側は、1 つの pack を状態（チェーン）または Actor（関数グループ）の中で 1 回だけ占有する。<br>2 つの据え置き分岐での重複も数に入る。   | エラー：FSM AMBIGUITY レポート                                                                  |
| 分岐の `PACKS` が示すのは、pack、ホスト、プロジェクト、Named Pack Set、フィルターテンプレート、`_<>`、`X<>` である。接続は使えない。         | エラー                                                                                        |
| フィルターパターンは有効な正規表現である。                                                                                         | エラー                                                                                        |
| Actor には送信する pack が少なくとも 1 つある。                                                                                                    | エラー                                                                                        |
| `@` のないプロジェクトまたはホストが pack を追加しないが、その入れ子のスコープには pack がある。                                                    | 警告                                                                                      |
| `@` スコープを持たない `PACKS` の隣にあるフィルター。                                                                                          | **何も通知されずに無視される**                                                                         |
| 取り除きたい直接の pack より前にある `X<...>`。                                                                               | **何も通知されずに、何も取り除かない**                                                                 |
| `PACKS` の中の `Close` / `End`。                                                                                                            | 無視される                                                                                      |

分岐属性は、属性の置き換えの対象ではありません。接続モディファイアーは、インポートした接続に Actor と Actor0 の状態を追加できます。しかし、モディファイアーは既存の状態を変更しません。その状態の分岐は、そのプロジェクトが書いたままです（[接続の Modify<>](#modify-for-connections) を参照してください）。分岐属性を含む属性の完全な一覧については、[属性](#attributes)を参照してください。

---

<a id="actor-kinds-and-the-actor-at-runtime"></a>
## Actor の種類と実行時の Actor

*モデル：プロジェクト → ホスト → 接続 → **Actor** → 状態 → 分岐 → pack → フィールド · パイプライン：記述 → 生成されたコード → **ランタイム、Actor 内の自分のコード***

[Actor、状態、分岐](#actors-states-branches)は Actor を定義し、その状態と分岐の書き方を説明しています。この章はそこから続けて、次のことを説明します：

- 記述からどの種類の Actor を作れるか
- 各種類のインスタンスがいくつ、いつ存在するか
- RPC メソッドがどのように Actor になるか
- `MaxActiveInstances` が対話の同時実行数をどのように設定するか
- インスタンスがどのように開始し、終了するか
- ジェネレーターがインスタンスを作った後、自分のコードがどこに置かれるか

<a id="four-kinds-of-actor"></a>
### 4 種類の Actor

各 Actor は 1 つの接続に属します。ジェネレーターが Actor から作るものは、次の 2 つだけによって決まります：

- 状態マシンの形：遷移分岐でつながった状態のチェーン、または遷移のない状態の集まり。[Actor、状態、分岐](#actors-states-branches)を参照してください。
- `MaxActiveInstances` の値

| 種類                     | 元になるもの                                                                                       | インスタンス                                                                         | 識別（ワイヤー上のアドレス）         | `MaxActiveInstances`    | 終了                                                                 |
|:-------------------------|:------------------------------------------------------------------------------------------------------|:----------------------------------------------------------------------------------|:---------------------------------------|:------------------------|:------------------------------------------------------------------------|
| **Actor0**               | 接続本体で直接宣言した状態                                               | 接続ごと、側ごとにちょうど 1 つ                                     | 固定                                  | 常に 1                | 接続と同時                                                     |
| **関数グループ Actor** | 状態が非遷移分岐だけを持つ Actor                                             | 対話ごとのインスタンスはない：ホストごとに 1 つの共有オブジェクト                | 固定：Actor の型           | 無視され、警告が出る | 終了しない                                                                   |
| **RPC Actor**            | RPC メソッド、または `Call → Reply → End` の形そのもので `MaxActiveInstances` のない Actor   | 呼び出し元：呼び出しごとに登録されたインスタンス 1 つ<br>応答側：リクエストごとにプール済みのコンテキスト 1 つ | 動的：呼び出し元インスタンスのアドレス | 無制限（暗黙） | 応答を送信した後                                          |
| **ステートフル Actor**       | 状態が遷移分岐でつながったチェーンになる Actor                                    | 対話ごとに 1 組（各ホストに 1 つのインスタンス）、上限まで        | 動的：型 + インスタンス               | 必須                | `End` または `Close` で、`[Deadline]` / `[Idle]` によって、または接続と同時 |

![2 つのホストの間に 1 つの接続があります。左右の列は、Actor の種類ごとに各ホストに何が存在するかを示します。Actor0 は、接続全体で 1 組のつながったペアです。関数グループ Actor は、接続の外にある各ホストの 1 つの共有オブジェクトで、すべての接続に対応します。RPC 呼び出しは、呼び出し元のホストでは Reply で待つ登録済みの呼び出し元インスタンスです。応答側のホストでは、登録されない小さなプール済みのコンテキストです。ステートフルなスウォームは多数のインスタンスのペアで、各ペアは 2 つのインスタンスを結び付ける独自の動的アドレスを持ちます。マルチキャスト Actor は、インスタンスのペアと、すべてのメンバーに一斉送信する 1 つの固定のグループアドレスです。](docs/img/dev-13-actor-kinds.ja-JP.svg)

**識別がコストを決めます。** pack 内のアドレスは、相手側のどのオブジェクトがその pack を処理するかを示します：

- *型に結び付く。* 関数グループ Actor の pack は Actor の型だけを運び、対話ごとに作成または追跡されるものはありません。接続が開いている間はいつでも、分岐が許可するどのホストからでも、Actor が宣言する各 pack を送信できます。
- *動的なコールバックアドレスに結び付く。* RPC の呼び出し元はインスタンスを 1 つ取り、リクエストはそのインスタンスのアドレスを運びます。応答側はそのアドレスに応答を送信し、何も登録したままにしません。
- *型 + インスタンスに結び付く。* ステートフル Actor の 2 つのインスタンス（各ホストに 1 つ）は 1 つの動的アドレスを共有するので、各 pack はちょうどこの 2 つのインスタンスの間を行き来します。両方のインスタンスは同じ状態マシンのレプリカを実行し、その状態マシンが対話の唯一の正しい情報源です。epoch は古い pack からそれを守ります。[Actor、状態、分岐](#actors-states-branches)を参照してください。

**ペアの 2 つ目のインスタンスが現れるしくみ。** 対話を開始する側は、生成された `Acquire` でインスタンスを 1 つ取ります。このインスタンスの最初の pack は、新しいアドレスと epoch 0 を運びます。この pack が届くと、ピアの接続はそのアドレスの下にインスタンスを見つけません。ピアの接続は Actor のプールからインスタンスを 1 つ取り、そのアドレスの下に登録します。対話のそれ以降の pack はすべてそのインスタンスに届きます。

ピアがその時点で知らないアドレスに対して、0 以外の epoch を持つ pack が届くことがあります。そのような pack はその側で以前に終わった対話に属し、ピアはそれを破棄します。

![左ホストは Client、右ホストは Server です。各ホストは、アドレスごとの接続のインスタンスと、Job インスタンスのプールを持ちます。ステップ 1：Client は Acquire でプールから Job を 1 つ取り、アドレス A1 と epoch 0 で JobStart を送信します。Server は A1 の下にインスタンスを見つけないので、プールからインスタンスを 1 つ取り、A1 の下に登録します。ステップ 2：対話のそれ以降の pack はすべて、A1 の下の 2 つのインスタンスの間を行き来します。両方のインスタンスは、今は epoch 1 で Running にあります。ステップ 3：アドレス A9 宛ての JobChunk が epoch 3 で届きます。Server は A9 を知らず、epoch が 0 ではないので、この pack は以前に終わった対話に属します。Server はこの pack を破棄します。](docs/img/dev-13-pair-birth.ja-JP.svg)

**どの種類を使うか。**

- ワークフローを制御しない、関連する一方向の通知と状態の更新：関数グループ Actor。追跡するセッションも、割り当てるインスタンスもありません。
- 1 つのリクエストに 1 つの応答：RPC メソッド
- 多くのステップを持つやり取り（ハンドシェイク、ファイル転送、共同編集）：ステートフル Actor

Actor0 は接続自身の状態マシンです。[Actor、状態、分岐](#actors-states-branches)を参照してください。状態がすべてファイアアンドフォーゲットである Actor0 は、関数グループ Actor でもあります。

| やり取り                                  | 種類                 | 書くもの（以下の例から）                             |
|:----------------------------------------------|:---------------------|:---------------------------------------------------------------------|
| Client がイベントをログに記録し、誰も応答しない        | 関数グループ Actor | `[l____________<(StringMessage, WarningEvent)>] struct LogEvent { }` |
| Client が尋ね、Server が 1 回応答する      | RPC メソッド           | `(L____________, Pong) ping(Ping req);`                              |
| ジョブを開始し、チャンクを送信し、その後で完了またはキャンセル | ステートフル Actor       | `interface Job : Actor { int Actor.MaxActiveInstances => 8; … }`     |

- ✗ 悪い例：ログイベントにステートフル Actor を使う。各イベントに `Acquire`、インスタンスのペア、`Release` のコストがかかります。
- ✓ 良い例：関数グループ Actor を使う。その `send` はいつでも機能し、何も割り当てません。

<a id="function-group-actor"></a>
### 関数グループ Actor

**関数グループ Actor** は、状態が非遷移分岐（`l____________`、`____________r`、`_____lr_____`）だけを使う Actor です。この Actor は状態を変えません。このため、各状態は一方向の関数の名前付きグループで、両方のホストでいつでも使用できます。

agent のメッセージはこの種類を「Singleton Actor」と呼びますが、このマニュアルでは*関数グループ Actor*と呼びます。マニュアルでは `MaxActiveInstances => 1` に*単一インスタンス*を使います。これは別のものです。

関数グループ Actor の動作は**ファイアアンドフォーゲット**です。一方のホストが pack を送信し、応答を待ちません。状態マシンは状態を変えません。遷移分岐がないので、どちらの側も状態を主導しません。両側は対等です。

<a id="declaring-a-function-group-actor"></a>
#### 関数グループ Actor を宣言する

次の C# のオーバーロードのグループを見てください。

```csharp
// 記述ではなく通常の C#：接続本体では void メソッドはエラー
void LogEvent();
void LogEvent(StringMessage msg);
void LogEvent(WarningEvent ev);
void LogEvent(ErrorEvent ev);
```

記述では、このようなグループは 1 つの状態になり、その分岐がすべての引数 pack を列挙します。受信器はワイヤー ID でオーバーロードを見つけます（[Actor、状態、分岐](#actors-states-branches)を参照してください）。

関連する多くのグループは、1 つの Actor の多くの状態になります。これがコンパクトな形です。各状態は、いつでも使用できる関数グループです。

```csharp
using org.unirail.Meta;

namespace com.demo.log
{
    public interface LogDemo
    {
        ///<see cref = 'InCS'/>
        struct Client : Host { }

        ///<see cref = 'InJAVA'/>
        struct Server : Host { }

        class NoArg         { }
        class StringMessage { string text; }
        class WarningEvent  { int code; string text; }
        class ErrorEvent    { int code; string text; }
        class StatusPayload { byte level; }
        class PartialStatus { byte level; string part; }

        interface ClientServer : Connects<Client, Server>
        {
            interface MyFunctions : Actor
            {
                // Client は LogEvent を引数なしで、または 3 つの pack のどれか 1 つで呼び出す
                [l____________<(NoArg, StringMessage, WarningEvent, ErrorEvent)>]
                struct LogEvent { }

                // Client は自分の状態を報告する：完全なもの、または一部分
                [l____________<(StatusPayload, PartialStatus)>]
                struct UpdateStatus { }
            }
        }
    }
}
```

**void の引数はありません**。各分岐は具体的な pack を運ぶからです。引数のない関数には、プロジェクトごとに空の pack を 1 つ宣言し（`class NoArg { }`）、その状態の他の pack と一緒に列挙します。状態の pack をリストではなくドキュメントタグで選択する場合は、`NoArg` にもタグを付けます。タグは、pack テーブルでその状態の他の pack の隣に置きます（[番号テーブル](#numbers-tables)）。

**リストの代わりにタグ。** pack は、`///` コメントまたは pack テーブルで `log_events` などのタグを持つことができます。このとき分岐は、リストの代わりにタグで pack を選択できます：`[l____________("log_events")]`。4 つの省略可能なパラメーター `(KeepDoc, SkipDoc, KeepName, SkipName)` と、pack のセットを指定する他のすべての方法については、[Pack Set](#pack-sets) を参照してください。

次の実際の例は両方向を使います。Server はノートとアラートをプッシュし、Client はフラグを送信します。

```csharp
interface Notify : Actor
{
    [____________r<(Note, Alert)>]
    struct Messages { }

    [l____________<Flag>]
    struct Flags { }
}
```

<a id="what-the-generator-produces-for-a-function-group-actor"></a>
#### ジェネレーターが関数グループ Actor に対して生成するもの

Actor クラスは静的な共有オブジェクトを 1 つ持ちます（C# では `one`）。ホストのすべての接続がこのオブジェクトを使います。その ID は Actor の型で、その epoch は常に 0 です。その `Release` は何もしません。解放するインスタンスがないからです。

各状態は次のものを受け取ります：

- このホストがその状態で送信する pack ごとに、静的な `send` オーバーロード
- このホストがその状態で受信する pack ごとに、ハンドラーリスト

C# で、上の例の Client 側：

```csharp
// Flag はいつでも送信できる：取得するものも解放するものもない
Notify.Flags.send(flag, conn);

// Server からの Note がここで何を意味するか
Notify.Messages.OnReceiveD.Note.handlers += (note, conn, actor) => Show(note);
```

<a id="rules-for-function-group-actors"></a>
#### 関数グループ Actor の規則

| 規則 | agent が行うこと |
|:--|:--|
| Actor に遷移分岐がない | Actor は関数グループで、ホスト全体のグローバルオブジェクトです。<br>`MaxActiveInstances` は不要です |
| Actor で `MaxActiveInstances` を宣言している | 警告「*has no transitions: its states are fire-and-forget functions, served by one shared object, so its MaxActiveInstances means nothing and is ignored*」を出して無視します。<br>agent はマルチキャストの `+N` も取り消します。<br>Actor0 には警告を出しません |
| 一方の側が 2 つの状態で同じ pack を送信する | エラー：すべての状態が同時にアクティブなので、一方の側のワイヤー ID は Actor 全体で一意である必要があります（[Actor、状態、分岐](#actors-states-branches)） |
| 1 つの Actor に非遷移状態とチェーンがある | エラー：Actor はチェーンか関数グループのどちらかで、両方には決してなりません（[Actor、状態、分岐](#actors-states-branches)） |

3 番目の規則に違反する記述で最も多いのは、1 つの Actor の 2 つの関数に引数がない場合の空の `NoArg` pack です。

```csharp
interface MyFunctions : Actor
{
    [l____________<(NoArg, StringMessage)>]
    struct LogEvent { }

    // ✗ エラー：Client はすでに LogEvent で NoArg を送信する。受信器は 2 つの関数を区別できない
    [l____________<(NoArg, StatusPayload)>]
    struct UpdateStatus { }
}
```

✓ 良い例：2 番目の関数に専用の空の pack（`class NoStatus { }`）を与えるか、その状態を別の関数グループ Actor に移します。

> [!NOTE]
> `int MaxActiveInstances => UNLIMITED;` を宣言した関数グループ Actor はコンパイルできますが、この行は上の警告を出す以外に何もしません。この行を削除します。

<a id="rpc-methods"></a>
### RPC メソッド

**RPC メソッド**は、接続本体の中、または接続本体の中の通常のグループ化インターフェイスの中にある C# メソッドです。agent は各 RPC メソッドを、状態マシンが 2 つの状態を持つ Actor に変えます：`Call → Reply → End`。構造化された仮想接続も RPC メソッドを含むことができます（[仮想接続と中継](#virtual-connections-and-relays)）。

- メソッドの戻り値の型は、方向マーカーと応答 pack のタプルです。
- メソッドの唯一のパラメーターはリクエストです。

```csharp
(L____________, UserProfile) GetUser(UserId id);   // Left が UserId で GetUser を呼び出し、Right が UserProfile で応答する
```

戻り値のタプルの中の `L____________` と `____________R` は `org.unirail.Meta` のマーカーインターフェイスで、同じ名前の分岐属性ではありません。これらのマーカーは戻り値のタプルの中にだけ書きます。

<a id="unidirectional-request-response-rpc"></a>
#### 一方向のリクエスト/応答（RPC）

一方のホストが呼び出し、もう一方のホストからの結果を待ちます。**戻り値のタプルの中の**マーカーは**リクエストを送信する**ホストを示し、反対側のホストが常に応答します。

| 戻り値のタプルの中のマーカー | 呼び出す（リクエストを送信する） | 応答する |
|:--|:--|:--|
| `L____________` | 接続の左ホスト | 右ホスト |
| `____________R` | 右ホスト | 左ホスト |
| なし | 各ホスト（[双方向のリクエスト/応答](#bidirectional-request-response)を参照してください） | 相手側のホスト |

```csharp
using org.unirail.Meta;

namespace com.demo.rpc
{
    public interface RpcDemo
    {
        ///<see cref = 'InCS'/>
        ///<see cref = 'InTS'/>
        struct Client : Host { }

        ///<see cref = 'InJAVA'/>
        ///<see cref = 'InCS'/>
        struct Server : Host { }

        class NoArg    { }
        class Ping     { long stamp; }
        class Pong     { long stamp; }
        class Status   { byte level; }
        class FileName { string name; }
        class FileId   { long id; }
        class FileData { Binary[] data; }
        class NotFound { string what; }
        class Query    { int id; }
        class Found    { int id; string value; }
        class Nope     { int id; }

        interface Link : Connects<Client, Server>
        {
            // Client が尋ね、Server が答える
            (L____________, Pong) ping(Ping req);

            // Server が引数なしで尋ねる
            (____________R, Status) status(NoArg _);

            // 2 種類のリクエストと 2 種類の答え：それぞれちょうど 1 つが送信される
            (L____________, FileData, NotFound) FetchFile((FileName, FileId) query);

            // どちらの側も尋ねることができる：2 つの Actor、lookupL と lookupR
            (Found, Nope) lookup(Query q);
        }
    }
}
```

メソッド `ping` は、次の Actor の短縮形です。この Actor を自分で書くこともできます。

```csharp
interface ping : Actor          // MaxActiveInstances なし：メソッドと同じく、まさにこの形は無制限になる
{
    [L____________<Reply, Ping>]   // 呼び出し元が Call を主導する
    struct Call { }

    [____________R<End, Pong>]      // 応答側が Reply を主導する
    struct Reply { }
}
```

| agent が合成するもの | 値 |
|:--|:--|
| Actor 名 | メソッド名（`ping`）。マーカーがない場合：`<name>L` と `<name>R` |
| 状態 `Call`、番号 0 | 呼び出し元が主導する 1 つの遷移分岐。リクエストがその pack で、`Reply` がその遷移先です |
| 状態 `Reply`、番号 1 | 応答側が主導する 1 つの遷移分岐。応答がその pack で、`End` がその遷移先です |
| `MaxActiveInstances` | 無制限 |
| 配置 | 外側の接続またはグループ化インターフェイスの Actor。Actor0 の隣（Actor0 の中ではない） |
| 永続番号 | agent はこれをメソッド名の後に `/*…*/` コメントとして書き込みます（[番号テーブル](#numbers-tables)） |

**リクエストと応答は Pack Set です。** パラメーターの型と、マーカーの後にある戻り値のタプルの各要素は、分岐の `PACKS` が受け付けるものをすべて受け付けます（[Pack Set](#pack-sets)）：

- pack
- 名前付き Pack Set
- `@` あり、または `@` なしの `Project`/`Host`/`Pack` スコープ
- その場で書く `_<…>`
- `X<…>` による除外
- フィルターテンプレート
- これらのタプル

リクエストのバリエーションが多い場合は、パラメーターの型にタプルを使います。応答のバリエーションが多い場合は、多くのタプル要素を使います。どちらの場合も、要素は C# の値タプルのフィールドではなく**選択肢**です。セットのうちちょうど 1 つの pack が送信されます。

戻り値のタプルの要素は **1 つの**セットを作ります。このため、1 つの要素の `X<…>` は、他の要素が指定する pack も取り除きます。pack と Pack Set は、プロジェクトのどこにでも、接続の前にも後にも宣言できます。agent は、すべての pack を読み込んだ後でこれらを解決します。

```csharp
// ✗ 悪い例：1 つのリクエストで名前と ID の両方を期待する。呼び出し元は FileName か FileId のどちらかを送信し、両方は決して送信しない
(L____________, FileData, NotFound) FetchFile((FileName, FileId) query);

// ✓ 良い例：リクエストに両方の値が必要なときは、それらを 1 つの pack のフィールドにする
class FileQuery { string name; long id; }
(L____________, FileData, NotFound) FetchFile(FileQuery query);
```

```csharp
interface CPURequest : _<(ForPeriod, ForRange)> { }   // 名前付き Pack Set

interface TelemetryLink : Connects<Dashboard, Server>
{
    (L____________, CpuList)                         getCPU(CPURequest req);          // リクエストとしての名前付き Pack Set
    (L____________, _<@Replies>, X<Replies.Legacy>)  ask(RecentOnly<@Requests> req);  // 1 つの pack を除いたスコープ、フィルターテンプレート
}
```

この抜粋では、`Replies` と `Requests` は入れ子の pack を持つ pack で、`RecentOnly<SCOPE>` はフィルターテンプレートです。ホストと他の pack は、プロジェクトの別の部分で宣言されています。各形式が何を選択するかについては、[Pack Set](#pack-sets) を参照してください。

<a id="what-the-generator-produces-for-an-rpc-method"></a>
#### ジェネレーターが RPC メソッドに対して生成するもの

RPC の 2 つのホストは異なるコードを受け取ります。役割が異なるからです。

**呼び出し元**は完全な Actor クラスを受け取ります。呼び出しは次のステップを通ります：

1. `Acquire(conn)` は Actor のプールからインスタンスを取ります。インスタンスを接続に登録し、`Call` に置きます。
2. リクエストは `Call` 状態の送信器を通って出ていきます。この送信器はインスタンスを `Reply` に移します。
3. 応答は `Reply` に到着し、そのハンドラーが実行されます。
4. `End` への遷移でインスタンスがプールに戻ります。

インスタンスはコールバックコンテキストを保持します。このため、応答は状態に照らしてチェックされ、尋ねたロジックに届きます。

**応答側**は小さなコンテキストクラスを受け取ります。リクエストごとに、接続は Actor のプールからコンテキストオブジェクトを取り、そこに呼び出し元のアドレスと epoch を書き込みます。コンテキストは接続に**登録されません**。どの制限もこれを数えず、接続もこれを追跡しません。

リクエストハンドラーは `(request, connection, context)` を受け取ります。コンテキストを通して、すぐに、または後で別のハンドラーから答えます。応答の送信後に、`Release(connection)` でコンテキストをプールに戻します。プールにすでにオブジェクトがあるとき、どちらの側も呼び出しのために Actor オブジェクトを割り当てません。

C# で、上の `ping` の場合：

```csharp
// Client：呼び出し元。起動時に 1 回：答えがここで何を意味するか。
ping.State.Reply.OnReceiveD.Pong.handlers += (pong, conn, actor) => Show(pong);

// 呼び出しごと：プールからのインスタンス、conn に登録済み、状態 Call。null には決してならない：RPC Actor には制限がない。
var actor = ping.Acquire(conn);
ping.State.Call.ONE.transmitter.send(request, conn, actor);   // Call -> Reply。応答がこれを End に移し、プールに戻す
```

```csharp
// Server：応答側。すべての Ping に答え、Pong のシリアル化が終わったらコンテキストを戻す。
ping.OnReceiveD.Ping.handlers   += (req, conn, ctx) => ctx.send(MakePong(req), conn);
ping.OnSerializeD.Pong.handlers += (_, conn, ctx) => ctx.Release(conn);
```

ハンドラークラスの名前は pack から作られます。ホストの中または別の pack の中にある pack では、名前はそのパスで、各部分の間に `_` が入ります。たとえば、`OnReceiveD.Gateway_Download` は、下のカスケードのホスト `Gateway` の pack `Download` のためのものです。Java は `OnReceived.<Pack>.handlers.add(...)` で同じ構造を使います。TypeScript は `acquire(conn)` を使います。

生成されたコードは、応答側のコンテキストを決してプールに戻しません。このため、自分のコードでこれを行う必要があります。適切な場所は、上のように応答の `OnSerializeD` ハンドラーです。

✗ この行を省略しないでください。省略すると、各リクエストがプールからコンテキストを取り、どのコンテキストも戻ってきません。

<a id="bidirectional-request-response"></a>
#### 双方向のリクエスト/応答

**各ホスト**が同じやり取りを開始できる場合は、戻り値のタプルにマーカーを置かないでください。このとき agent は **2 つの Actor** を作り、それぞれが専用の `Call` と `Reply` を持ちます：

- `<name>L`：左ホストが呼び出す
- `<name>R`：右ホストが呼び出す

両側が同時に呼び出しを開始できます。2 つの呼び出しは別々の Actor で実行され、決して衝突しないからです。

```csharp
(Found, Nope) lookup(Query q);              // Actor lookupL と lookupR
PlayerPosition Ping(PlayerPosition echo);   // 単独の戻り値の型：これも双方向で、応答は 1 種類
```

2 つの Actor は別々の番号を持ち、番号テーブルの 1 行が両方を保持します（[番号テーブル](#numbers-tables)）。

<a id="cascading-rpc-multi-hop-relay"></a>
#### カスケード RPC（マルチホップ中継）

データを持つホストへの直接の接続がホストにない場合、呼び出しは中間のホストを通して**カスケード**されます。各ホップは、専用の Actor と専用の有効期間を持つ独立した RPC です。中間のホストは次のホップの応答を受信し、それを自身の応答として先に送信します。

```
Dashboard  <->  Gateway  <->  Server
(ブラウザー)    (中継)       (データソース)
```

両方の接続で同じシグネチャを宣言します。

```csharp
using org.unirail.Meta;

namespace com.demo.cascade
{
    public interface Cascade
    {
        ///<see cref = 'InJAVA'/>
        struct Server : Host { }

        ///<see cref = 'InCS'/>
        struct Gateway : Host
        {
            public class Download { long session_id; }
            public class Upload   { Binary[] data; }
        }

        ///<see cref = 'InTS'/>
        struct Dashboard : Host { }

        interface ServerToGateway : Connects<Server, Gateway>
        {
            (____________R, Gateway.Upload) getSessionFiles(Gateway.Download req);   // Gateway が Server に尋ねる
        }

        interface GatewayToDashboard : Connects<Gateway, Dashboard>
        {
            (____________R, Gateway.Upload) getSessionFiles(Gateway.Download req);   // Dashboard が Gateway に尋ねる
        }
    }
}
```

![3 本のライフライン（Dashboard、Gateway、Server）を持つシーケンス図です。Download が Dashboard から Gateway に送られ、次に 2 つ目の Download が Gateway から Server に送られます。Upload が Server から Gateway に戻り、次に Gateway から Dashboard に戻ります。バーは生存しているものを示します。Dashboard では、呼び出し元インスタンスがやり取り全体の間生存します。Gateway では、応答側コンテキストが Dashboard に面し、Server に面する呼び出し元インスタンスがそれと重なります。Server では、応答側コンテキストが短い時間だけ生存します。各ホップのラベルは、そのホップが独立した RPC であることを示します。](docs/img/dev-13-rpc-cascade.ja-JP.svg)

非同期のカスケード：

1. Dashboard が `getSessionFiles` を呼び出します。Dashboard は呼び出し元インスタンスを取り、Gateway は応答側コンテキストを取ります。
2. Gateway のリクエストハンドラーが、Server に向けて**新しい** `getSessionFiles` を開始します。Gateway は 2 つ目の独立した呼び出し元インスタンスを取り、Server は応答側コンテキストを取ります。ハンドラーは、Dashboard 側のコンテキストとその接続を、Server 側の呼び出し元インスタンスのフィールドに保持します。
3. Server は `Upload` で応答し、自身のコンテキストを戻します。
4. Gateway は応答を受信し、その Server 側のインスタンスは `End` に進んでプールに戻ります。その応答ハンドラーは、保持していた Dashboard 側のコンテキストを通してファイルを送信し、次にこのコンテキストがプールに戻ります。
5. Dashboard は応答を受信します。そのインスタンスは `End` に進み、自分のコードがファイルを受け取ります。

中継の間、Gateway は 2 つのオブジェクトを保持します。Dashboard に面する応答側コンテキストと、Server に面する呼び出し元インスタンスです。中継は Gateway の 2 つのハンドラーに書きます。各ホップで、生成されたコードが Actor を作り、アドレス指定と後片付けを行います。

<a id="parser-rules-for-rpc-methods"></a>
#### RPC メソッドのパーサー規則

| 宣言 | 結果 |
|:--|:--|
| 接続本体の中、またはその中のグループ化インターフェイスの中のメソッド | RPC Actor |
| 接続の外の場所（ホストの中、プロジェクトインターフェイスの中）にあるメソッド | 無視：何も生成されません |
| `Actor` の中のメソッド | エラー：別の Actor の中に RPC メソッドを宣言することはできません |
| 戻り値の型が `void` | エラー：ファイアアンドフォーゲットには完全な宣言、つまり[関数グループ Actor](#function-group-actor) が必要です |
| 戻り値のタプルに `l____________` または `____________r` がある | エラー：リクエストとその応答は遷移なので、そこに置けるのは `L____________` または `____________R` だけです |
| 戻り値の型がマーカーだけ（たとえば `L____________ Get(Req r);`） | エラー：タプルの中に少なくとも 1 つの応答 pack が必要です |
| 戻り値のタプルにマーカーがあり、応答 pack がない | エラー（同じ理由） |
| パラメーターがない | エラー：`class NoArg { }` などの空の pack を宣言し、`Name(NoArg _)` と書きます |
| パラメーターが 2 つ以上ある | エラー：リクエストの選択肢を 1 つのタプルパラメーターに入れます（`Name((A, B) req)`） |
| リクエストまたは応答に、送信できる pack がない：何も残さないフィルター、すべての pack を取り除く `X<…>` | エラー |

実際の記述からの次のバリエーションはチェックに合格します。

```csharp
(L____________, TeamCoordination)          RequestTeamCoordination(PlayerPosition query);
(____________R, ServerStatus)              GetServerStatus(NoArg _);
PlayerPosition                             Ping(PlayerPosition echo);
(L____________, ServerStatus, PlayerEvent) ComplexQuery((PlayerAction, TeamCoordination) query);
(PlayerPosition, PlayerAction)             Ping2(PlayerPosition echo);
```

<a id="when-the-rpc-shorthand-is-not-enough"></a>
#### RPC の短縮形では足りない場合

**同時呼び出しの制限。** 短縮形は常に無制限です。制限を設定するには、完全な Actor を書き、`MaxActiveInstances` を与えます。

```csharp
interface FetchFile : Actor
{
    int Actor.MaxActiveInstances => 14;

    [L____________<Reply, (FileName, FileId)>]
    struct Call { }

    [____________R<End, (FileData, NotFound)>]
    struct Reply { }
}
```

**同じ形の手書きの Actor。** 状態マシンが次の形を持つ場合、その Actor も RPC Actor です：

- ちょうど 2 つの状態があり、各状態に分岐が 1 つある
- 2 つの分岐は異なる側に属する
- 1 つ目の分岐は 2 つ目の状態に進み、2 つ目の分岐は `End` または `Close` に進む

agent はこのような Actor を `MaxActiveInstances` なしで受け付け、無制限にします。

**マルチキャストなし。** RPC Actor は 1 回の呼び出しの間だけ生存します。`Call → Reply → End` の形を持つ Actor のマルチキャスト `+N` は警告になり、agent はこの Actor のマルチキャストをオフにします。

**応答の後も続く対話。** 状態マシンが `Call → Reply → End` と異なる場合、その Actor は通常のステートフル Actor で、`MaxActiveInstances` を宣言する必要があります。例は長いジョブです。Server はジョブを受け付け、次に進捗を報告し、次に結果を返します。

```csharp
interface LongJob : Actor
{
    int Actor.MaxActiveInstances => UNLIMITED;

    [L____________<Reply, JobRequest>]
    struct Call { }

    [____________R<Running, JobAccepted>]
    [____________R<End, JobRejected>]
    struct Reply { }

    [____________r<JobProgress>]      // Server が報告し、状態はそのまま
    [____________R<End, JobResult>]   // Server がジョブを終了する
    struct Running { }
}
```

<a id="full-featured-actor"></a>
### フル機能の Actor

**フル機能の Actor** は、接続スコープの中にある、`org.unirail.Meta.Actor` を継承する C# インターフェイスです。そのすべての状態を自分で書きます（[Actor、状態、分岐](#actors-states-branches)）。`MaxActiveInstances` の値がその並行実行モードを決めます。この値は、下の 2 つの形式のどちらでも書けます。agent は、名前が `MaxActiveInstances` で終わるプロパティを取り、その定数値を読み取ります。

```csharp
int MaxActiveInstances => 8;         // インターフェイスのプロパティ
int Actor.MaxActiveInstances => 8;   // Actor のメンバーの明示的な実装
```

値を書く必要があるかどうかは、Actor の種類で決まります。

| Actor | `MaxActiveInstances` なし | `MaxActiveInstances` あり |
|:--|:--|:--|
| Actor0 | 1 | 常に 1 |
| 関数グループ Actor | 不要 | 警告を出して無視 |
| RPC メソッド | 無制限 | 不可：完全な Actor を書きます |
| 手書きの `Call → Reply → End` / `Close` | 無制限 | 書いたとおり |
| 他のすべてのステートフル Actor | **エラー**：「*must explicitly define 'MaxActiveInstances': how many of its conversations may run at once on one connection*」 | 書いたとおり |

`Meta.cs` の `Actor` インターフェイスは本体 `=> 1` でこのプロパティを宣言しますが、agent はこの値を既定値として使いません。agent は、Actor 自身が宣言する値だけを読み取ります。

<a id="concurrency-modes"></a>
#### 並行実行モード

| モード | 宣言 | 識別 | 動作 |
|:--|:--|:--|:--|
| **単一インスタンス** | `int MaxActiveInstances => 1;` | 接続ごとに 1 つのインスタンス：固定の宛先 | 接続で 1 つの対話が開いている間、次の `Acquire` はその開いているインスタンスを返します |
| **スウォーム** | `int MaxActiveInstances => 8;`（任意の N） | インスタンスごとに動的アドレス | 接続ごとに最大 N 個の同時インスタンス、制限チェックあり |
| **無制限スウォーム** | `int MaxActiveInstances => UNLIMITED;` | インスタンスごとに動的アドレス | 制限なし、制限チェックなし |
| **マルチキャスト** | `int MaxActiveInstances => +4;`（単項プラス） | インスタンスごとに動的アドレス、加えて 1 つの固定グループアドレス | 最大 N 個のインスタンス。<br>グループアドレスに一斉送信した pack は、そのすべてに届きます |

```csharp
using org.unirail.Meta;

namespace com.demo.modes
{
    public interface Modes
    {
        ///<see cref = 'InCS'/>
        struct Client : Host { }

        ///<see cref = 'InJAVA'/>
        struct Server : Host { }

        class Pause     { }
        class Resume    { }
        class JobStart  { int job; string what; }
        class JobChunk  { int job; Binary[] data; }
        class JobCancel { int job; }
        class JobDone   { int job; bool ok; }
        class Blob      { Binary[] data; }
        class BlobAck   { int size; }
        class RoomJoin  { string who; }
        class RoomSaid  { string who; string text; }
        class RoomLeave { string who; }

        interface Link : Connects<Client, Server>
        {
            // 単一インスタンス：接続ごとに 1 つの制御の対話
            interface Control : Actor
            {
                int Actor.MaxActiveInstances => 1;

                [L____________<Paused, Pause>]
                struct Running { }

                [L____________<Running, Resume>]
                struct Paused { }
            }

            // スウォーム：同時に最大 8 個のジョブ、ジョブごとにインスタンスのペア
            interface Job : Actor
            {
                int Actor.MaxActiveInstances => 8;

                [L____________<Running, JobStart>]
                struct Start { }

                [Deadline(30)]                  // ジョブごとに専用：8 個のジョブに 8 個の期限
                [l____________<JobChunk>]
                [____________r<JobDone>]
                [L____________<End, JobCancel>]
                struct Running { }
            }

            // 無制限スウォーム：制限チェックなし
            [Idle(15)]                          // ピアが 15 秒間黙ったアップロードは自動的に終了する
            interface Upload : Actor
            {
                int Actor.MaxActiveInstances => UNLIMITED;

                [L____________<Waiting, Blob>]
                struct Start { }

                [____________R<End, BlobAck>]
                struct Waiting { }
            }

            // マルチキャスト：最大 4 つのメンバーと、全員のための 1 つのアドレス
            interface Room : Actor
            {
                int Actor.MaxActiveInstances => +4;

                [L____________<Inside, RoomJoin>]
                struct Start { }

                [____________r<RoomSaid>]
                [L____________<End, RoomLeave>]
                struct Inside { }
            }
        }
    }
}
```

値は生成されたプロパティ `MaxActiveInstances` になり、両側がこれを知っています。`UNLIMITED` は `Meta.Actor` の定数 0 です。生成されたコードでは、RPC Actor は `int` の最大値を示します。どの接続もこの値に達しません。

無制限スウォームは制限チェックを省きますが、ピアが開けるインスタンスの数にも制限を設けません。プライベートで管理された、信頼できる環境で使います。agent のエラーテキストは、DDoS の潜在的な脆弱性について警告します。

`+1` は警告になります。メンバー数の制限が 1 のマルチキャストグループは、通常のユニキャスト Actor です。

<a id="the-group-address"></a>
#### グループアドレス

マルチキャスト Actor の固定アドレスは、**ワイヤー上のアドレスを持つグループ**です。これは [`[Grouped]`](#actors-of-many-connections-grouped) が与えるものと同じ種類のグループです。このようなグループは接続ごとに 1 つあり、接続はこれを自分の Actor と一緒に保持します。

- `Room.Multicast( connection )` は、その接続のグループを返します。最初の呼び出しで、Actor の `multicastFactory` を使ってグループが作成されます。
- インスタンスは、**開くときにグループに参加します**。これは各側で起こり、この側の `Acquire` が開いた場合も、ピアが開いた場合も同じです。インスタンスは終了するとき、その `Release` でグループから離れます。
- 状態の送信器の `cast( pack, connection )` は、pack をグループアドレスに **1 回**送信します。ピアでは、グループがその pack を各メンバーに渡します。メンバーの状態と epoch は問いません。
- インスタンスは一度に 1 つのグループにだけ属します。インスタンスが別のグループに対して `join` を呼び出すと、古いグループアドレスから離れ、そのアドレスへの一斉送信はもうそのインスタンスに届きません。
- すべてのメンバーが共有するデータは、Actor のグループクラスの挿入ポイント `Group` に入れます。自分のグループを使うには、そのクラスを継承し、そのグループを作るように `multicastFactory` を設定します。

![1 つの接続上のマルチキャスト Actor Room です。接続は左ホスト（Client）と右ホスト（Server）の間にあります。各ホストで、接続のグループ Room.Multicast( conn ) が Room のインスタンスを保持します。Client では、Room 1 と Room 2 が Inside にあり、少し前に開いた Room 3 は Start にあります。Server には Room 1 と Room 2 があります。Server は cast( RoomSaid, conn ) を呼び出し、1 つの pack がグループアドレスに 1 回送られます。Client のグループは、その pack を 3 つのメンバーのそれぞれに渡します。Client の Room 4 は別のグループにあり、一斉送信はそこには届きません。](docs/img/dev-13-group-address.ja-JP.svg)

<a id="nesting-actors"></a>
### Actor の入れ子

Actor インターフェイスと RPC メソッドは、接続スコープの中の通常のグループ化インターフェイスの中に置くことができます。ジェネレーターはこの階層を保ちます。各グループ化インターフェイスは、生成された API の名前空間のレベル（C#）またはパッケージのレベル（Java）になります。

```csharp
using org.unirail.Meta;

namespace com.demo.nesting
{
    public interface Nesting
    {
        ///<see cref = 'InCS'/>
        struct Client : Host { }

        ///<see cref = 'InJAVA'/>
        struct Server : Host { }

        class ForPeriod   { long since; long until; }
        class CpuList     { float[] load; }
        class MemList     { long[] used; }
        class Subscribe   { int what; }
        class Sample      { int what; long value; }
        class Unsubscribe { int what; }
        class Restart     { string reason; }
        class Done        { }
        class Failed      { string why; }

        interface Link : Connects<Client, Server>
        {
            interface Telemetry
            {
                (L____________, CpuList) getCpu(ForPeriod req);
                (L____________, MemList) getMemory(ForPeriod req);

                [Idle(120)]   // 更新をやめた購読者は解放される
                interface Feed : Actor
                {
                    int Actor.MaxActiveInstances => 16;

                    [L____________<Live, Subscribe>]
                    struct Start { }

                    [____________r<Sample>]
                    [l____________<Subscribe>]
                    [L____________<End, Unsubscribe>]
                    struct Live { }
                }
            }

            interface Admin
            {
                (L____________, Done, Failed) restart(Restart req);
            }
        }
    }
}
```

生成される C# クラスは `…Link.Telemetry.getCpu`、`…Link.Telemetry.Feed`、`…Link.Admin.restart` です。グループ化インターフェイスは専用のクラスを作りません。このため、それに付けたドキュメントコメントは生成されたコードに入りません（[pack](#packs)）。別の Actor の中に Actor または RPC メソッドを宣言することはできません。どちらの場合もエラーです。

<a id="actor-lifecycle"></a>
### Actor のライフサイクル

![1 つの Actor インスタンスのライフサイクルです。インスタンスは、2 つの方法のどちらかで Actor のプールから来ます。この側の Acquire がインスタンスを開きます。制限に達すると Acquire は null を返します。または、ピアからの新しい対話の最初の pack がインスタンスを開きます。ピアが制限を超えると、接続は中止されます。インスタンスは開始状態に入り、状態の間を移動します。その途中で、OnActivate と、各 pack の OnReceived イベントと OnSerialized イベントが発生します。出口は 4 つあります。出口 1：End への遷移が END OnActivate を実行します。出口 2：Close への遷移が CLOSE OnActivate を実行し、キューを出し切り、接続を閉じます。出口 3：Deadline タイマーまたは Idle タイマーが OnDeadline を実行し、その既定の動作がインスタンスを解放します。出口 4：接続が失われる（ソケットエラー、消えたピア、タイムアウト）と、Resumable が適用される場合はセッションが保留されます。このとき Actor は何も受信せず、状態を保ちます。Resumable が適用されない場合、クローズイベントが状態の OnClose を実行し、インスタンスは終了します。保留中のセッションの待機時間が切れたときも同じことが起こります。保留以外のすべての出口は Release に進みます。Release は、グループがあればそこから離れ、インスタンスの登録を解除し、開始状態にリセットして、プールに戻します。](docs/img/dev-13-actor-lifecycle.ja-JP.svg)

<a id="opening-an-actor-instance-and-its-limit"></a>
#### Actor インスタンスを開くことと、その制限

`MaxActiveInstances` は両側が知っている制限です。各側は、インスタンスを登録する時点でこれをチェックします。

| イベント | 起こること |
|:--|:--|
| この側の `Acquire` がこの接続で制限を超えることになる | そのインスタンス 1 つが**拒否されます**：`Acquire` は `null`（TypeScript では `undefined`）を返し、何も送信されません。<br>接続とその他のインスタンスは続行します |
| ピアが制限より 1 つ多くインスタンスを開く | この側はピアを故障または敵対的とみなします：**接続は中止されます** |
| Actor が `UNLIMITED` | 数えることもチェックもありません |
| RPC Actor | 決して拒否されません：呼び出し元の制限は `int` の最大値で、応答側のコンテキストは登録されません |
| Actor0 | `Acquire(conn)` は接続の Actor0 を返します。<br>Actor0 は接続ごとに 1 つあり、接続と同じ期間だけ生存します |

C# で、[並行実行モード](#concurrency-modes)のスウォーム `Job`（`MaxActiveInstances => 8`）の場合：

```csharp
var job = Job.Acquire(conn);
if (job == null) return;                                // ✓ conn で 8 個のジョブが開いている：何も送信されていない。後で再試行する
Job.State.Start.ONE.transmitter.send(start, conn, job); // JobStart は新しいインスタンスのアドレスと一緒に出ていく
```

✗ 悪い例：`null` チェックなしで送信する。制限のある Actor では、制限に達すると `Acquire` は `null` を返します。また、ピアがこちらを制限より上に押し上げることもできません。9 個目の `Job` を開いたピアは、接続全体を失います。

<a id="how-an-actor-instance-ends"></a>
#### Actor インスタンスが終了するしくみ

| 原因 | 範囲 | 詳細 |
|:--|:--|:--|
| `End` への遷移 | このペア | インスタンスのペアが削除され、接続は他の Actor のために開いたままです（[Actor、状態、分岐](#actors-states-branches)） |
| `Close` への遷移 | 接続 | 送信キューを出し切ってから、接続が閉じます（[Actor、状態、分岐](#actors-states-branches)） |
| `[Deadline]` または `[Idle]` が切れた | このインスタンス | `OnDeadline` が発生し、その既定の動作がこの側のペアを終了します（下記を参照してください） |
| `[ReceiveTimeout]` / `[TransmitTimeout]` が切れた | 接続 | これらは接続全体のタイムアウトです（回線、ステージ、送信制限）。<br>接続は、そのすべての Actor と一緒に閉じます（[接続](#connections)） |
| 接続が失われた、または壊れた | 接続 | 現在の状態または接続に `[Resumable(seconds)]` がある場合、セッションは保留され、ピアを待ちます。<br>ない場合、インスタンスは接続と一緒に終了します（[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp)） |
| 仮想接続のトンネルが閉じる | トンネル | そのインスタンスはトンネルと一緒に終了します（[仮想接続と中継](#virtual-connections-and-relays)） |

インスタンスのどの終了も、その `Release` を通ります。`Release` では次のことが行われます：

- インスタンスは、グループに属していれば、そのグループから離れます。
- インスタンスは、接続の Actor テーブルから削除されます。
- インスタンスは、開始状態にリセットされます。
- インスタンスは、プールに戻ります。

<a id="per-instance-timers-deadline-and-idle"></a>
#### インスタンスごとのタイマー：[Deadline] と [Idle]

接続のタイムアウトは、接続上のすべてを終了します。次の 2 つの属性は **1 つのインスタンス**だけを制限し、接続とその上の他の Actor は続行します。

- **状態**に付ける **`[Deadline(seconds)]`**：1 つのインスタンスがこの状態にとどまれる時間です。期限は、インスタンスが状態に入るときに設定され、状態から出るときに削除されます。1 つの接続上の 8 個のジョブは 8 個の期限を持ちます。接続のタイムアウトは変わりません。
- **Actor** または**状態**に付ける **`[Idle(seconds)]`**：リースです。その時間の間、ピアから*自身の* pack が 1 つも来ないと、インスタンスは終了します。Actor に付けると、すべての状態で適用されます。状態に付けると、インスタンスがその状態にある間だけ適用されます。

`[Idle]` は、状態を主導**しない**側、つまりその状態に遷移分岐を持たない側で適用されます。その側は自分でペアを終了できないので、`[Idle]` がないと、消えたピアのインスタンスを永久に保持します。状態を主導する側は、自分で決めたときにペアを終了するので、`[Idle]` はその側には適用されません。どちらの側も主導しない状態では、`[Idle]` は両側で適用されます。

上の `Upload` では、Server が `Waiting` を主導するので、この状態では `[Idle(15)]` が Client で適用されます。`BlobAck` が 15 秒以内に Client に届かない場合、Client は自身のインスタンスを終了します。

**受信した pack だけが数えられます。** インスタンスが受信する各 pack はその期限を後ろにずらしますが、インスタンスが送信する pack は数えられません。これは意図的です。いなくなった購読者にイベントをプッシュするサーバーが、その購読者を生かし続けてはいけません。更新する購読者は生存し続け、もう更新しない購読者は解放されます。

次の抜粋は実際の記述からのものです。同じプロジェクトが、ホスト、pack、そして `Hub` を通してトンネルを運ぶ 2 つの接続を宣言しています（[仮想接続と中継](#virtual-connections-and-relays)）。

```csharp
interface ViewerToServer : VirtuallyConnects<Viewer, Server, Hub>
{
    [Idle(120)]   // Viewer は WatchSub でリースを更新する。何も言わずにいなくなった Viewer は解放される
    [Grouped]
    interface Watch : Actor
    {
        int Actor.MaxActiveInstances => 4;

        [L____________<Live, WatchSub>]
        struct Start { }

        [____________r<WatchEvent>]          // Server のイベントはリースを更新しない
        [l____________<WatchSub>]            // Viewer の更新はリースを更新する
        [L____________<End, WatchUnsub>]
        struct Live { }
    }
}
```

両方の例で `[Idle]` が適用される場所：

| Actor と状態 | 状態を主導する側（その遷移分岐） | `[Idle]` が適用される側 | 更新するもの |
|:--|:--|:--|:--|
| `Upload.Waiting` | Server：`____________R<End, BlobAck>` | Client | Server からの `BlobAck` |
| `Watch.Live` | Viewer：`L____________<End, WatchUnsub>` | Server | Viewer からの `WatchSub` |

- ✗ 悪い例：Server の `WatchEvent` が購読を生かし続けると期待する。Server はそれを送信する側で、Server のリースを更新するのは Server が受信する pack だけです。
- ✓ 良い例：Viewer がイベントを必要とする間、`WatchSub` を 120 秒に 1 回より頻繁に送信させる。

**時間が切れると**、インスタンスは `OnDeadline` を受け取ります。これは挿入ポイントで、その生成された既定の動作が、この側のインスタンスを解放します。ペアが接続そのものである Actor0 では、既定の動作は接続を閉じます。ピアは、自身の期限によって、または接続と一緒に、自身のインスタンスを終了します。

**コスト。** インスタンスはフィールドを 1 つ（`[Idle]` がある場合は 2 つ）持ち、専用のタイマーオブジェクトは持ちません。`[Idle]` のリースを更新する pack のコストは、加算 1 回と比較 1 回です。

**`OnDeadline` が実行される場所：**

- Java：接続のループ上
- C#：接続の I/O が一時停止している間。このため、インスタンスが自身の pack の 1 つを処理している間には決して実行されません。
- C# の WebSocket クライアントと TypeScript：接続ごとに 1 つのタイマー

仮想接続のインスタンスは、その期限を搬送接続上に保持します（[仮想接続と中継](#virtual-connections-and-relays)）。この 2 つの属性と `[Grouped]` は、その状態または Actor の定数としても生成されたコードに入ります（[属性](#attributes)）。

| 属性 | 付ける場所 | 制限するもの | 終了するもの |
|:--|:--|:--|:--|
| `[ReceiveTimeout(s)]` | 接続 | 回線：ピアがソケット上で何も送信しない | 接続全体 |
| `[ReceiveTimeout(s)]`、`[TransmitTimeout(s)]` | 状態（Actor0 の状態に付けます） | ステージ：状態の中でピアの pack がない / 送信が停滞する | 接続全体 |
| `[Deadline(s)]` | 状態 | 1 つのインスタンスが状態にとどまる時間 | そのインスタンス |
| `[Idle(s)]` | Actor または状態 | 主導しない側で、1 つのインスタンスがピアからの pack なしでいる時間 | そのインスタンス |

<a id="overriding-the-default-lifecycle-actions"></a>
#### 既定のライフサイクル動作をオーバーライドする

生成されたコードには、次の既定の動作があります：

- 制限に達したら拒否する（`Check limit`）
- `END` で解放する（`END OnActivate`）
- `CLOSE` で閉じる（`CLOSE OnActivate`）
- 期限で解放する

既定の動作はそれぞれ挿入ポイントの隣にあり、期限の既定の動作は挿入ポイント（`Actor OnDeadline`）の中にあります。その結果、各既定の動作を自分のエラー処理または回復処理に置き換えることができます。明示的な制限と終端状態の外にあるすべてのことは、自分のコードの責任です。

<a id="your-code-lives-in-the-actor"></a>
### 自分のコードは Actor の中に置く

生成された Actor は、他のデータを見つけるために使うアドレスだけではありません。Actor は、対話の自身の部分を**所有する**オブジェクトです。

- インスタンスが必要とするデータは、そのフィールドに入れます：自分のオブジェクトへの参照、カウンター、バッファー、フラグ。
- インスタンスの動作は、その挿入ポイントに入れます。

新しく生成した後も挿入ポイントが自分のコードを保持するしくみについては、[デプロイとスマートマージ](#deployment-and-smart-merge)を参照してください。

<details>
<summary>Actor の挿入ポイント</summary>

| 挿入ポイント                                                                         | 実行されるとき                                                                                                                                                                 | ここに置くもの                                                            |
|:-------------------------------------------------------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|:--------------------------------------------------------------------------|
| `Actor`（クラス本体）                                                                | -                                                                                                                                                                              | インスタンスのフィールドとメソッド。Actor のプールもここにある            |
| `Import`                                                                             | -                                                                                                                                                                              | 自分の `using` / `import` 行                                              |
| `Actor OnReceiving`、`Actor OnReceived`、`Actor OnSerializing`、`Actor OnSerialized` | この Actor の各 pack。その状態が受け取る前に、その方向のループ上で                                                                                                             | Actor のすべての pack に対するチェックと記録管理                          |
| `<Pack> OnReceived Event`、`<Pack> OnSerialized Event`                               | この状態の pack が到着した / 送出された。その方向のループ上で                                                                                                                  | その pack がこのインスタンスにとって意味すること                          |
| `OnReceiving code`、`OnReceived code`、`OnSerializing code`、`OnSerialized code`     | この状態の各 pack。その方向のループ上で、その pack のイベントの前に                                                                                                            | 1 つの状態のすべての pack に対するチェック                                |
| `OnReceiving Error code`                                                             | この状態が受け付けない pack が到着した。エラーを報告する直前                                                                                                                   | 診断                                                                      |
| `OnActivate code`                                                                    | インスタンスがその状態に入った                                                                                                                                                 | インスタンスがその状態に入ったときに開始するもの                          |
| `OnClose`、`OnTimeout Receiver`、`OnTimeout Transmitter`                             | `OnClose`：クローズイベントが到着し、セッションが終了した。保留中のセッションは、待機時間が切れるまでこのイベントを渡さない。<br>`OnTimeout`：この状態で接続タイムアウトが発生した | このインスタンスが返すもの、または報告するもの                            |
| `Actor OnNewState`                                                                   | 状態が変わる前に毎回。開始状態へのリセットも含む                                                                                                                               | 状態をまたぐ記録管理                                                      |
| `Epoch mismatch`                                                                     | このインスタンス宛ての古い pack が破棄された                                                                                                                                   | 診断                                                                      |
| `Actor OnConnected`、`Actor OnEvent`                                                 | 接続が確立した / 接続イベントごと                                                                                                                                              | 接続に対するインスタンスの反応                                            |
| `Actor OnDeadline`                                                                   | `[Deadline]` または `[Idle]` が切れた                                                                                                                                          | 既定の解放の代わりに行う自分の動作                                        |
| `END OnActivate`                                                                     | ペアが削除され、インスタンスがプールに戻る直前                                                                                                                                 | 再び使われる前に、インスタンスが他のオブジェクトに渡すもの                |
| `CLOSE OnActivate`                                                                   | Actor が `Close` に移った。接続が残りを送り切って閉じる前                                                                                                                      | 最後の報告                                                                |
| `Group`（`[Grouped]` とマルチキャスト Actor）                                        | -                                                                                                                                                                              | グループのすべてのメンバーが共有するもの                                  |
| `Connection code`                                                                    | -                                                                                                                                                                              | 接続全体の状態                                                            |
| `Check limit`（接続内）                                                              | 制限を持つ Actor のインスタンスが `MaxActiveInstances` に対してカウントされる直前。接続のロックの下で。<br>この側の `Acquire` と、ピアが開くインスタンスの場合 | 自分の受け入れ規則 |
| `Connection Release`                                                                 | 接続オブジェクトがプールに戻る。このポイントは、接続オブジェクトがプールされる場所で生成される。たとえば多重化ポート（[多重化](#multiplexing)） | 自分の接続フィールドをクリアする                                          |

</details>

**ハンドラーの引数がコンテキストです。** 各ハンドラーは、自分が実行される対象の Actor と接続を受け取ります。生成された Actor の隣に `Map<actor, state>` のような別のテーブルを置かないでください：

- インスタンスがすでに保持しているデータのコピーになる
- pack ごとに検索とロックのコストがかかる
- 誤って、インスタンスより長く存続することがある

ランタイムはすでに接続の Actor を保持しており、クローズやタイムアウトをそれぞれの Actor に通知します。

```csharp
// ✗ 悪い例：Actor の隣のテーブル。pack ごとに検索とロックが発生し、エントリはその Job より長く残る
static readonly ConcurrentDictionary<Job, int> chunks_of = new();
Job.State.Running.OnReceiveD.JobChunk.handlers += (chunk, conn, job, transmitter) => chunks_of.AddOrUpdate(job, 1, (_, n) => n + 1);

// ✓ 良い例：インスタンスのフィールド。Job の挿入ポイント `Actor` で宣言する…
public int chunks;
// …そしてハンドラー自身の引数を通じてアクセスする
Job.State.Running.OnReceiveD.JobChunk.handlers += (chunk, conn, job, transmitter) => job.chunks++;
```

pack が導く状態がこのホスト上で pack を送信する場合、ハンドラーは 4 番目の引数 `transmitter` を受け取ります。ここでは Server が `Running` で `JobDone` を送信するので、ハンドラーは `transmitter` を受け取ります。関数グループのハンドラーと RPC の受信側のハンドラーは、これを受け取りません。空の pack のハンドラーには pack 引数がありません。2 つの短い形の例（`Server_Invitation` と `Server_Progress`）については、[ジェネレーターが Actor と状態に対して生成するもの](#what-the-generator-produces-for-actors-and-states)を参照してください。

<a id="pooled-instances-reset-and-hand-over"></a>
#### プール済みインスタンス：リセットと引き渡し

ランタイムは、Actor のインスタンス、応答側のコンテキスト、プール済みの接続オブジェクトを再利用します。ここから 2 つの規則が生まれます：

- **追加したものをリセットします。** `Acquire` でインスタンスを取得した直後に、または `END OnActivate` / `Connection Release` で、オブジェクトが戻る前に、自分のフィールドをクリアします。ピアが対話を開始するときは、自分のコードではなく接続がプールからインスタンスを取得します。このため、両側をカバーする場所は `END OnActivate` です。バッファーは、対話ごとに 1 回ではなく、インスタンスごとに 1 回割り当てます。
- **`END` の前に引き渡します。** `END` の後、インスタンスは別の対話に対応します。判定やファイルなど、結果がより長い期間必要になることがあります。`END OnActivate` で、それを対話より長く存続するオブジェクト（自分のタスクや自分のセッションなど）に渡します。同じ場所で、そのオブジェクトは Actor への参照を削除します。

上の `Job` の `chunks` フィールドの場合：

```csharp
// Job の挿入ポイント `END OnActivate` 内。誰が開いたかにかかわらず、両方のホスト上で、すべてのインスタンスに対して実行される
results.Add(actor.chunks);   // ✓ まず引き渡す：END の後、このインスタンスは別のジョブに対応する
actor.chunks = 0;            // ✓ 次に、追加したものをリセットする
```

✗ 悪い例：自分の `Acquire` の直後にだけリセットする。Server 上では、各 `Job` をピアが開くので、`Job` は自分の `Acquire` を通りません。その結果、次のジョブは古いカウントのまま開始します。

<a id="the-two-loops-threads-and-actor-handlers"></a>
### 2 つのループ：スレッドと Actor ハンドラー

**接続の各方向は、シングルスレッドのイベントループです。** 方向ごとに 1 つのループがあります：

- **受信**ループは、入ってくる pack と受信タイムアウトを処理します。自分の `OnReceiving` / `OnReceived` ハンドラーを実行します。
- **送信**ループは、出ていく pack と送信タイムアウトを処理します。自分の `OnSerializing` / `OnSerialized` ハンドラーを実行します。

2 つのループの規則：

- **完了まで実行する。** 1 つの方向では、ループはイベントを 1 つずつ処理します。ループはイベントを Actor とその現在の状態にディスパッチし、この呼び出しが戻ったときにだけ、その方向の次のイベントを取ります。Actor は並列に実行されません：1 つの接続上の多数の Actor は、同じスレッドが順番に進める多数の状態マシンです。同じ側のハンドラーが競合することはないので、自分が所有する状態にロックは不要です。
- **2 つの方向、2 つのスレッド。** 受信ループと送信ループは別々のスレッドで、同時に実行できます。受信ハンドラーと送信ハンドラーの両方が 1 つのフィールドにアクセスすることがあります。そのようなフィールドは、接続の内部で調整が必要な唯一の場所です。一方の側だけがアクセスするフィールドにロックは不要です。
- **状態マシンは 2 つのループをまたいでも安全です。** 一方のループで行った遷移は、その epoch とともに、全体としてもう一方のループに届きます。自分のコードが、2 つの状態の中間にある Actor を見ることはありません。
- **外部からのコード。** 別の接続のループや自分のワーカースレッドが Actor にアクセスすることがあります。ここが、スレッド間の調整が必要な唯一の場所です。共有された変更可能な状態ではなく、明確に定義された 1 回の引き渡しにします。どのスレッドからの送信も、pack を接続のキューに入れるだけです。送信側のハンドラーが pack を送信する場合は、送信スレッド自身がそれをキューに入れます。スレッドをまたぐものはありません。

> [!WARNING]
> ハンドラー内でブロックしないでください。遅いハンドラーは、その方向全体を停止させます。C# と Java のランタイムでは、1 つのトランスポートループが多数の接続に対応できます。ハンドラーの実行中は、そのループのすべての接続が待機します。長い処理は別のスレッドに渡し、結果を次のイベントとして送り返します。

```csharp
// ✗ 悪い例：ハンドラー内でのデータベース書き込み。受信ループと、それが対応するすべての接続が、その完了を待つ
Job.State.Running.OnReceiveD.JobChunk.handlers += (chunk, conn, job, transmitter) => db.Save(chunk);

// ✓ 良い例：pack から必要なものを取り出し、自分のワーカーに渡して、すぐに戻る。
//   ワーカーは自分のスレッドから送信できる。送信は pack を接続のキューに入れるだけ
Job.State.Running.OnReceiveD.JobChunk.handlers += (chunk, conn, job, transmitter) => saver.Post(Copy(chunk), conn, job);
```

<a id="actors-of-many-connections-grouped"></a>
### 多数の接続の Actor：[Grouped]

処理によっては、多数の接続にまたがるものがあります。たとえば、フィードの各購読者やリストの各監視者は、購読者の接続（またはトンネル）にかかわらず、同じイベントを受け取ります。Actor に **`[Grouped]`** を付けると、ホストは、隣にテーブルを置かずに、すべての接続のインスタンスをグループにまとめることができます。

この属性は Actor インターフェイスに付けます。以下の例では、[インスタンスごとのタイマー](#per-instance-timers-deadline-and-idle)の `Watch` Actor を使います。この Actor は `[Idle(120)]` の隣にこの属性を持ちます。この Actor は中継ホストを経由する仮想接続上にあり、無通信になった購読者は自動的に終了します。Server は、すべての Viewer の `Watch` インスタンスをグループにまとめます。

**グループは拡張できます。** Actor は専用のグループクラス `Watch.Group` を持ち、これはランタイムの `Connection.Group` を拡張します。グループのすべてのメンバーが共有するデータは、その挿入ポイント `Group` に入れます。たとえば、カウンター、キャッシュ、最後のイベントです。すべてのメンバーに対するメソッドもそこに入れます。このコードは新しく生成した後も残ります。自分のグループを作るには、`Watch.Group` を拡張し、自分のオブジェクトを `join` に渡します。各メンバーは、それを型付きの `group` として参照します。

**リストがグループです。** インスタンス自体がリストを構成します（`head`、次に `next`）。このため、参加と離脱は O (1) で、何も割り当てません。インスタンスは同時に 1 つのグループにだけ属し、参加すると古いグループから削除されます。別のグループへの移動は低コストです。2 つのスレッドが同時に同じインスタンスを参加させると、成功する参加は 1 つだけで、もう一方の参加は false を返します。

グループはそれ自体がロックであり（C# ではそのフィールド `Lock`）、`walk` はこのロックを取得します。`group.walk( state, ( state, member ) -> ... )` は、最も新しいメンバーから順に、各メンバーに対して関数を呼び出します。関数は、参加、離脱（このグループからの離脱も）、再度の走査ができます：

- 離脱したメンバーは、その後走査されない
- 参加したメンバーは走査されない

`state` は各呼び出しに渡されるので、関数は何もキャプチャせず、走査はオブジェクトを作成しません。

- TypeScript はシングルスレッドで、ロックなしで走査します。
- Go では、ロックは `sync.Mutex` で、再入可能ではありません。`GroupWalk( g, state, f )` の中では、関数でそのグループへの参加、離脱、走査を行わないでください。

<details>
<summary>インスタンスのメンバーとグループのメンバー</summary>

| インスタンスのメンバー      | 内容                                                                                                              |
|:----------------------------|:------------------------------------------------------------------------------------------------------------------|
| `connection`                | インスタンスの接続。インスタンスが参加するときに設定される                                                        |
| `join( connection, group )` | グループに参加し、それまで属していたグループから離脱する。`false`：すでにそのグループにいる、または同時に行われた参加が先に取った |
| `leave()`                   | 自分のグループから離脱する                                                                                        |
| `group`                     | 属しているグループ。型は `Watch.Group` または自分のサブクラス                                                     |
| `prev`、`next`              | 前後のメンバー                                                                                                    |

| グループのメンバー          | 内容                                                      |
|:----------------------------|:----------------------------------------------------------|
| `head`、`size`              | 最初のメンバー、メンバーの数                              |
| `prev`、`next`、`list`      | グループのリストの中で前後にあるグループと、そのリスト    |
| `join( groups )`、`leave()` | グループのリストに参加する、そこから離脱する              |

C# では、メソッドの名前は `Join` / `Leave` です。

</details>

**インスタンスは、終了すると自動的に離脱します。** その `Release` がインスタンスをグループから削除します。何が終了させるかは関係ありません：状態マシン、`[Deadline]` や `[Idle]`、接続やトンネルのクローズのどれでも同じです。グループが、なくなったインスタンスを保持することはありません。このため、グループを掃除するコードやリースを管理するコードは書きません。

```java
static final Watch.Group WATCHERS = new Watch.Group();

// 購読が到着する：インスタンスが参加する
Watch.State.Start.OnReceived.WatchSub.handlers.add( ( pack, conn, actor, transmitter ) -> actor.join( conn, WATCHERS ) );

// 全員へのイベント。どこからでも、またはメンバー自身からでも：走査がグループのロックを取得する
WATCHERS.walk( event, ( e, w ) -> Watch.State.Live.ONE.transmitter.send( e, w.connection, w ) );
```

C# では、名前は `Walk` で、`static` ラムダを使います。Go では `GroupWalk( WATCHERS, event, … )` です。

**グループにもリストがあります。** `Connection.Groups` は、同じ方法でグループのリストを作ります。たとえば、リストはテレメトリシステムのフィードやチャットのルームを保持できます。

- グループは `group.join( groups )` で参加します。O (1) で、一度に 1 つのリストです。
- 走査は、リストのロックの下で `groups.walk( state, ( state, group ) -> ... )` として行います。リストは、グループと同様に、それ自体がロックです。
- リスト内のグループが共有するものは、`Groups` を拡張して持たせます。

走査は、pack をキューに入れている間だけロックを保持します。送信は pack をキューに入れるだけで、それ以上は何もしません。

![3 つの Viewer が、中継 Hub を経由して Server に接続します。各 Viewer は、Live 状態の Watch インスタンスを持つ左ホストです。Server 上では、各トンネルがそれぞれの Watch インスタンスを保持します。3 つのインスタンスは、型 Watch.Group の 1 つのグループ WATCHERS にリンクされています。グループは先頭を指し、各インスタンスは次のインスタンスを指します。走査 for( w = head; w != null; w = w.next ) send( event, w.connection, w ) は、各メンバーにそれぞれのトンネルを通じて WatchEvent を送信します。下では、グループのリストが同じ構造を持ちます：Groups リストが WATCHERS と ALERTS をリンクします。説明文は 4 つの事実を述べています。インスタンス自体がリストです。参加と離脱は O(1) で、何も割り当てません。インスタンスは同時に 1 つのグループにだけ属し、Release でそこから離脱します。走査は、pack をキューに入れている間だけロックを保持します。](docs/img/dev-13-grouped.ja-JP.svg)

<a id="one-pack-to-many-connections"></a>
### 1 つの pack を多数の接続へ

ホストは、同じ pack を多数のピアに送信することがよくあります：各購読者へのライブイベントや、あるモデルの各デバイスへの設定です。AdHoc にはこのための方法が 2 つあり、どちらも受信者ごとに pack のコピーを作りません。

|                        | 型付き pack のファンアウト           | 受信した pack のブロードキャスト                                     |
|:-----------------------|:-------------------------------------|:---------------------------------------------------------------------|
| 共有されるもの         | 1 つの pack オブジェクト             | 受信した pack のバイト。1 回だけキャプチャされる                     |
| シリアル化             | オブジェクトから、接続ごとに 1 回    | 二度と行わない：各接続はキャプチャされたバイトをコピーする           |
| 存続を管理するもの     | 自分のコード                         | 参照カウント。キャプチャは最後の送信の後にプールに戻る               |
| 典型的な用途           | 自分のホスト自身が作るイベント       | 受信したものを保存して転送する中継ホスト                             |

<a id="fan-out-of-a-typed-pack-one-object-many-queues"></a>
#### 型付き pack のファンアウト：1 つのオブジェクト、多数のキュー

`send` は pack をシリアル化しません。接続の送信キューに pack への**参照**を入れます（[送信：トランスポートがバイトを引き出す](#sending-the-transport-pulls-the-bytes)）。同じオブジェクトを N 個の接続で送信すると、そのオブジェクトは同時に N 個のキューに入ります。各接続の送信器は、ソケットに空きがあるときに、それを自身の送信バッファーに書き込みます。各送信器は自身のカーソルを保持するので、オブジェクトは N 回読まれ、コピーされることはありません。[多数の接続の Actor：[Grouped]](#actors-of-many-connections-grouped) のグループの走査は、まさにこれを行います：

```java
WATCHERS.walk( event, ( e, w ) -> Watch.State.Live.ONE.transmitter.send( e, w.connection, w ) );
```

- **オブジェクトは、最後の接続が書き込むまで共有されます。** ランタイムは型付き pack のカウントを保持しません。すべての接続がその pack の `OnSerialized` イベントに到達するまで、オブジェクトを変更したり、再利用したり、プールに戻したりしないでください。簡単な規則は、イベントごとに新しいオブジェクトを使うことです。
- **ゲッターがステートフルなデータソースを読む抽象 pack は共有できません。** たとえば、ゲッターがデータベースカーソルから行を読む場合、pack を最初に書き込む接続が、すべての接続の分のカーソルを消費します。
- **`Stream` または `File` フィールドを持つ pack は共有できません。** 送信器は自分のコードが渡したデータソースを読み、データソースを 1 回しか読めません。
- **[Value Pack](#value-packs) にはオブジェクトがありません。** その値は各キュースロットにコピーされるので、多数の接続に送信するには、送信のループを使います。値は数値なので、そのコピーにコストはかかりません。

```java
// ✗ 悪い例：イベントごとに詰め直される 1 つのオブジェクト。最後のイベントをまだ書き込んでいないキューは、代わりに新しい値を送信してしまう
static final WatchEvent EVENT = new WatchEvent();
void onChange( Change c ) { fill( EVENT, c ); WATCHERS.walk( EVENT, ( e, w ) -> Watch.State.Live.ONE.transmitter.send( e, w.connection, w ) ); }

// ✓ 良い例：イベントごとに新しいオブジェクト。そのイベントのすべてのキューで共有される
void onChange( Change c ) { WatchEvent event = new WatchEvent(); fill( event, c ); WATCHERS.walk( event, ( e, w ) -> Watch.State.Live.ONE.transmitter.send( e, w.connection, w ) ); }
```

走査自体がグループのロックを取得します（[多数の接続の Actor：[Grouped]](#actors-of-many-connections-grouped)）。

<a id="broadcast-of-a-received-pack-the-bytes-captured-once"></a>
#### 受信した pack のブロードキャスト：1 回だけキャプチャされるバイト

データソースから pack を受信し、それを購読者に転送するホストがあります。たとえば、テレメトリのバックエンド、マーケットデータハブ、ログブローカーです。このようなホストは、各 pack を再びシリアル化する必要はありません。ランタイムは、受信バッファーを読む同じ 1 回の処理の中で、**受信器が入ってくる pack をデコードしている間に、そのバイトをキャプチャ**できます。次に、その 1 つのキャプチャを各購読者に渡します。クラスは C# と Java で同じです：

| クラス                                                          | 役割                                                                                                    |
|:----------------------------------------------------------------|:--------------------------------------------------------------------------------------------------------|
| `Connection.Receiver.BytesCopy`                                 | 受信した pack の本体のキャプチャ。`BytesCopy.InMemory` はプール済みの実装                               |
| `Connection.Transmitter.Broadcastable`                          | ブロードキャスターが送信できるもの。`BytesCopy` はその 1 つ                                             |
| `Connection.Transmitter.Broadcaster<DST>`                       | 1 つのフィードの購読者：`Subscribe`、`Unsubscribe`、`PrepareBroadcastIfAnySubscriber`、`Broadcast`     |
| `Connection.Transmitter.Broadcaster`（接続ごとに生成される）    | その接続の送信器のブロードキャスター。接続が閉じると、その接続の購読を解除する                          |

Go のパッケージにも同じ名前があります（`BytesCopy_InMemory` を持つ `Receiver.BytesCopy`、`Transmitter.Broadcastable`、`Broadcaster[DST]`）。Rust、C++、C のランタイムは `Capture` にキャプチャします（Rust では `connection::receiver::bytes_copy::Capture`、C では `adhoc·connection·receiver·bytes_copy·Capture`）。ランタイムはそれを、`Subscriber` を持つ `Broadcaster`（`connection::transmitter::broadcaster`）で多数の接続に送信します。

<details>
<summary>例：C# のマーケットデータハブ</summary>

この C# のマーケットデータハブは、取引所の取引を保存し、トレーダーに転送します：

```csharp
// 1. トレーダーへの接続上の、フィードの購読者。
public class Feed : ToTraders.Connection.Transmitter.Broadcaster
{
    public static readonly Feed ONE = new();

    // 1 つのキャプチャを 1 人の購読者のキューに入れる方法：Actor Ticks が送信する pack として
    protected override bool Broadcasting(AdHoc.Connection.Transmitter.Broadcastable src, ToTraders.Connection.Transmitter dst)
        => dst.sending_put(Ticks.one, src, -1, 0);
}
// トレーダーの Subscribe pack と Unsubscribe pack の OnReceived ハンドラー内で：
//     Feed.ONE.Subscribe(conn.transmitter);      Feed.ONE.Unsubscribe(conn.transmitter);

// 2. データソースから pack が到着し始めたときにキャプチャを準備する。pack のファクトリー内で。
_Allocator.DEFAULT.new_Exchange_Trade = receiver =>
{
    Feed.ONE.PrepareBroadcastIfAnySubscriber(receiver, Trade.__id_);   // 誰かが購読している間だけキャプチャする
    return pool.Acquire();                                             // 自分のオブジェクト：そのセッターがデータベースコマンドを埋める
};

// 3. pack が到着したら：それを保存し、次にキャプチャしたバイトをブロードキャストする。
public void __OnReceived_ExchangeToHub__Actor0__One(ExchangeToHub.Connection conn, ExchangeToHub.Actor0 actor, ExchangeToHub.Actor0.State.One.Transmitter transmitter_)
{
    try     { insert.ExecuteNonQuery(); }                   // セッターが値をコマンドのパラメーターに直接書き込んだ
    catch( Exception e ) { Console.WriteLine(e.Message); }  // 例外を受信ループに漏らさない
    finally { Feed.ONE.Broadcast(conn.receiver); pool.Release(this); }   // Broadcast はキャプチャスロットもクリアする
}
```

起こること：

1. ファクトリー内で、`PrepareBroadcastIfAnySubscriber` は、**フィードに少なくとも 1 人の購読者がいる場合にだけ**プール済みのキャプチャを準備します。購読者がいない場合、何もキャプチャされず、何も消費されません。
2. 生成されたデコーダーは pack をセッターに読み込みます。ここではセッターがデータベースコマンドのパラメーターに直接書き込みます。同じ 1 回の処理の中で、同じバイトがキャプチャに入ります。
3. pack が完成すると、自分の `OnReceived` ハンドラーが実行されます。ハンドラーは pack を保存し、次に `Broadcast(receiver)` を呼び出します。
4. `Broadcast` は、自分の `Broadcasting` を通じて、1 つのキャプチャを各購読者のキューに入れます。最後の購読者がそれを送信した後、キャプチャはプールに戻ります。

</details>

**コストと制限。**

- **ブロードキャストごとに本体のコピーが 1 つ。** キャプチャは pack の本体全体を 1 つの配列に保持します。配列は、キャプチャを受け入れた最も遅い購読者がそれを送信するまでメモリに残ります。ランタイムが pack を 1 つの連続した配列として保持するのは、ここだけです（[シリアル化の経路上のメモリ](#memory-on-the-serialization-path)）。キャプチャはプールされます：起動時の `BytesCopy.InMemory.InitPool(5)` は 32 個のプールを作ります。配列は大きくなるときにサイズが 2 倍になり、最大のサイズを保持します。
- **ブロードキャストは決してブロックしません。** 購読者の送信キューがいっぱいの場合、その購読者はキャプチャを拒否します：そのイベントを受け取れませんが、購読は続きます。データソースと他の購読者は、その購読者を待ちません。ファンアウト区間はベストエフォートなので、失われたイベントが問題になる場合は、ホスト*への*区間を配信保証区間にします（[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp)）。
- **保存してから転送します。** 購読者は、pack が完全に到着し、自分のハンドラーがそれを保存した後に pack を受け取ります。保存が遅いと、ブロードキャストと、データソース接続での次の受信が遅れます。購読者の送信器が遅れることはありません。
- **必ず `Broadcast` を呼び出します。** これは受信器のキャプチャスロットをクリアします。呼び出さない場合（たとえば、その前に例外が発生したため）、キャプチャはプールに戻りません。`finally` で呼び出します。
- **両方の区間で同じ pack。** キャプチャされたバイトは変更されずに転送されます。このため、購読者の接続は、同じ本体エンコードを持つ同じ pack を運ぶ必要があります。キャプチャはヘッダーの後から始まるので、各区間はそれぞれ別のヘッダーを持てます。キャプチャされた pack は、送信側の状態チェックと `OnSerialized` イベントを通りません。このため、記述は、その pack を送信する状態でその pack を許可する必要があります。`Stream` フィールドや変換チェーンを持つ pack はキャプチャしないでください。Value Pack はキャプチャしないでください：多数の接続に送信するには、送信のループを使います。
- **逆方向。** 送信側には対応するタップ `Connection.Transmitter.BytesCopy` があり、送信器が書き込むバイトをコピーします。

<a id="parser-checks-for-actor-kinds"></a>
### Actor の種類に対するパーサーのチェック

| チェック                                                                              | 結果                                                                             |
|:--------------------------------------------------------------------------------------|:---------------------------------------------------------------------------------|
| 別の Actor の中で宣言された Actor                                                     | エラー                                                                           |
| Actor の中で宣言された RPC メソッド                                                   | エラー                                                                           |
| `MaxActiveInstances` を持たず、`Call → Reply → End` の形でもないステートフル Actor   | エラー                                                                           |
| 1 つの Actor 内のリンクされた状態と孤立した状態                                       | エラー（[Actor、状態、分岐](#actors-states-branches)）                           |
| 関数グループ Actor の `MaxActiveInstances`                                            | 警告。値は無視され、マルチキャストは解除される                                   |
| `+1`                                                                                  | 警告：メンバーが 1 つのマルチキャストはユニキャストである                        |
| `Call → Reply → End` Actor の `+N`                                                   | 警告。マルチキャストはオフになる                                                 |
| Actor0 ではない Actor の状態の `[ReceiveTimeout]` / `[TransmitTimeout]`               | 警告：これらは接続全体のタイムアウトである（[接続](#connections)）               |
| 仮想接続（`VirtuallyConnects`）の `[ReceiveTimeout]`                                  | 警告：何も制限しない。回線は搬送接続のものである（[接続](#connections)）         |
| RPC メソッドの規則                                                                    | [RPC メソッドのパーサー規則](#parser-rules-for-rpc-methods)を参照               |

関連する章：

- [Actor、状態、分岐](#actors-states-branches)：状態、分岐、epoch
- [接続](#connections)：接続のイベントとタイムアウト
- [セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp)：保留中のセッション
- [仮想接続と中継](#virtual-connections-and-relays)：トンネルを経由する Actor
- [デプロイとスマートマージ](#deployment-and-smart-merge)：挿入ポイント

---

<a id="sessions-guaranteed-delivery-udp"></a>
## セッション、配信保証、UDP

*モデル：プロジェクト → ホスト → **接続 → セッション** → Actor → 状態 → 分岐 → pack → フィールド。ランタイム：ソケットより長く存続するもの、そしてソケットの喪失を乗り越える pack。*

記述内の接続は、2 つのホスト間のプロトコルです。実行時には、接続の実行中のインスタンスが**セッション**です。セッションには次のものが含まれます：

- 生成された接続オブジェクト
- その Actor
- 各 Actor の状態
- 自分のコードがそれらに関連付けたすべてのオブジェクト

セッションの下にあるネットワーク接続（TCP ソケット、WebSocket、UDP 接続）は、セッションを運ぶだけです。

この章では次のことを説明します：

- ソケットが失われた後、セッションがどのように継続するか
- ソケットが失われた場合でも、選択した pack がどのように 1 回だけ、順序どおりに到着するか
- `[UDP]` が同じしくみでどのようにデータグラムトランスポートを作るか

<a id="what-a-session-is"></a>
### セッションとは

[接続](#connections)の実行時の用語では、セッションは、接続の `Internal` の半分（生成された接続オブジェクト）とその Actor を合わせたものです。トランスポートは `External` の半分です。

既定では、セッションとトランスポートは一緒に開始し、一緒に終了します。ソケットが失われると、次のことが起こります：

- セッションが終了する
- その Actor がクローズイベントを受け取る
- 再接続したピアは、最初の状態で新しいセッションを開始する

3 つの宣言が、セッションをトランスポートから独立させます。各宣言は、その前の宣言に機能を追加します：

| 宣言                     | 場所                                  | 得られるもの                                                                                                                                                                                                                        |
|:-------------------------|:--------------------------------------|:------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `[Resumable(seconds)]`   | Connection 上または状態上             | ソケットが失われると、セッションは最大 `seconds` 秒間**保留**されます。<br>この時間内に戻り、その識別情報を証明したピアは、セッションを継続します：同じ Actor が同じ状態のままです。 |
| `Resumable<HOST, PACKS>` | Connection 本体の中のインターフェイス | **配信保証**。`HOST` が Connection 上で送信する `PACKS` の pack は、ソケットが失われた場合でも、1 回だけ、順序どおりに到着します。<br>送信側はそれらのコピーをジャーナルに保持し、受信側が受け取らなかった pack を再送信します。 |
| `[UDP(seconds)]`         | Connection 上                         | 接続は UDP 上で動作します。<br>接続上の各 pack は両方向で配信保証付きです。各ホストが、自分が送信するすべての pack に対して `Resumable<HOST, PACKS>` を宣言した場合と同じです。<br>`[UDP<EXCLUDE_PACKS_SET>(seconds)]` は、指定した pack を保証なしにします。 |

![2 つのソケットの上にあるセッション。ソケット 1 上では、Actor は状態 Working にあり、pack 1 から 5 が送信されます。pack 4 と 5 が転送中のときに、ソケットが失われます。セッションは保留され、最大 [Resumable (seconds)] だけ待機します。新しいソケット 2 上で、ピアはログインし、reclaim (session_id) を呼び出します。同じ Actor が同じ状態で継続します。送信側は、pack 6 と 7 の前に、pack 4 と 5 をジャーナルから再送信します。下部では TCP と UDP を比較しています。TCP では、失ってはならない pack を保証します。UDP では、各 pack が保証され、失ってもよい pack を除外します。](docs/img/tldr-session.ja-JP.svg)

以下のセクションでは、セッションの一生を示します：

- セッションが待機できる時間：[接続が失われてもセッションを保持する](#keeping-a-session-across-a-lost-connection)
- 接続が失われたときに起こること：[接続が失われたときにセッションに起こること](#what-happens-to-a-session-when-its-connection-is-lost)
- ピアがセッションを取り戻す方法：[識別情報と取り戻し](#identity-and-reclaim)
- 配信保証付きの pack：[配信保証](#guaranteed-delivery)
- UDP トランスポート：[UDP 接続](#udp-connections)

<a id="keeping-a-session-across-a-lost-connection"></a>
### 接続が失われてもセッションを保持する

`[Resumable(seconds)]` は、ソケットが失われた後にセッションが存在し続ける時間を秒単位で設定します。セッションが待機している間、セッションは**保留中**です：Actor と状態を保持しますが、ソケットはありません。

<a id="declaring-the-wait-on-a-connection-and-on-its-states"></a>
#### 接続とその状態で待機時間を宣言する

この属性には 2 つの形があります：`[Resumable(seconds)]` と、引数なしの `[Resumable]` です。これを Connection（インターフェイス）または状態（構造体）に付けます：

- **Connection** に付けると、Connection のすべての状態に対する待機時間になります。
- **状態**に付けると、Actor がその状態にある間の待機時間になります。これは Connection の値を**上書き**します。状態の値は、Connection の値より大きくても小さくてもかまいません。`[Resumable(0)]` は、その状態での保留をオフにします。引数なしの `[Resumable]` は、Connection の値を維持します。
- 属性のない状態は、Connection の値を使います。既定値は `0` です：セッションはソケットとともに終了します。
- 引数なしの形は、状態にだけ使います。Connection では、この形には維持する Connection の値がないので、Connection には常に秒数を書きます。Connection が配信保証区間を宣言し、秒数のない `[Resumable]` を持つ場合、agent は「[Resumable(-1)] on the connection C ... is too short ...」で停止します。

ログインと作業フェーズを持つ完全な記述：

```csharp
using org.unirail.Meta;

namespace com.company.demo{
    public interface Sessions{
        /// <see cref="InCS"/>
        /// <see cref="InJAVA"/>
        struct Client : Host{
            public class Login{
                public long  resume_token; // 最初のログインでは 0、それ以外は Server が前回渡したセッション ID
                public ulong account;
            }
            public class Upload{
                public ulong         offset;
                [D(65_536)] Binary[,] data; // 最大 64 KiB
            }
            public class Logout{ }
        }

        /// <see cref="InCS"/>
        /// <see cref="InJAVA"/>
        struct Server : Host{
            public class Welcome{
                public long session_id; // Client が次の Login のために保持するもの
            }
            public class Denied{ }
            public class Progress{
                public ulong offset;
            }
        }

        [Resumable(30 * 60)]                              // すべての状態の既定値：30 分
        interface Communication : Connects<Client, Server>{
            [Resumable(0)]                                // ログイン前には保持するものがない
            [L____________<Authorizing, Client.Login>]
            struct Start{ }

            [Resumable(0)]
            [____________R<Working, Server.Welcome>]
            [____________R<Close, Server.Denied>]
            struct Authorizing{ }

            [Resumable(60 * 60 * 24)]                     // 作業中のセッションは 1 日待つ
            [l____________<Client.Upload>]
            [____________r<(Server.Progress, Server.Welcome)>] // ここにも Welcome：reclaim の後、この状態が新しいログインに応答する
            [L____________<Start, Client.Logout>]         // ログアウトの後、待機時間は再び Start の値：0
            struct Working{ }
        }
    }
}
```

逆の既定を使うこともできます：Connection には属性を付けず、保持する価値のある少数の状態に属性を付けます。以下の抜粋は、1 つの接続上に 8 つのジョブを持つスウォーム Actor のものです（[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください）。実行中のジョブだけがセッションを保留します。`CommonFlows.Leaving` は、同じ記述の別の部分にある終了処理のフローです（[Actor、状態、分岐](#actors-states-branches)）：

```csharp
interface Job : Actor{
    int Actor.MaxActiveInstances => 8;

    [TransmitTimeout(5)]
    [L____________<Running, JobStart>]
    struct Start{ }

    [ReceiveTimeout(20)]
    [Resumable(5 * 60)]                               // 接続には [Resumable] がない：実行中のジョブだけが 5 分間保持される
    [Deadline(30)]
    [l____________<JobChunk>]
    [____________r<JobDone>]
    [L____________<CommonFlows.Leaving, JobCancel>]
    struct Running{ }
}
```

既定を 1 つ選び、例外に印を付けます。次の 2 つの方法のどちらかを使います：

- Connection の値を設定し、保持する価値のあるものを持たない状態に `[Resumable(0)]` を付ける
- Connection の値を設定せず、保持する価値のあるものを持つ少数の状態に `[Resumable(seconds)]` を付ける

<a id="which-value-applies-the-state-or-the-connection"></a>
#### どちらの値が適用されるか：状態か Connection か

| 宣言                                                     | Actor がその状態にある間の待機時間                             |
|:---------------------------------------------------------|:---------------------------------------------------------------|
| Connection に `[Resumable(m)]`、状態には何もない         | `m`                                                            |
| 状態に `[Resumable(s)]`                                  | `s`。Connection の値より大きくても小さくてもかまわない         |
| 状態に `[Resumable(0)]`                                  | `0`：この状態での喪失はセッションを終了させる                  |
| 状態に `[Resumable]`（引数なし）                         | Connection の値（Connection に値がない場合は `0`）             |
| Connection にも状態にも何もない                          | `0`：セッションはソケットとともに終了する                      |

状態の値が短くても、配信保証が早く止まりすぎることはありません。接続上の [`Resumable<HOST, PACKS>`](#guaranteed-delivery) のジャーナルに確認応答のない pack がある間、待機時間は状態の値と Connection の値のうち**大きいほう**になります。大きいほうの値が適用されるのはこの場合だけです。それ以外のすべての場合は、上の表が適用されます。

`[Resumable(seconds)]` は、Connection を宣言するプロジェクトで書きます。Connection をインポートするプロジェクトは、接続モディファイアーを使って、その Connection に別の Connection の値を与えることができます。モディファイアーの属性は、Connection のすべての属性を置き換えます（[接続の Modify<>](#modify-for-connections) を参照してください）。インポートした記述の状態は変更できないので、その状態は作成者が書いた待機時間を維持します。

<a id="what-the-generator-produces-for-resumable"></a>
#### ジェネレーターが `[Resumable]` に対して生成するもの

agent は、この属性を `resume_` という名前の定数として、Connection 上または状態上でジェネレーターに渡します。引数なしの形は `-1` として渡され、これは「Connection の秒数を使う」ことを意味します。定数については[属性](#attributes)で説明しています。

生成されたコードでは、待機時間は 2 つの項目になります：

- 生成された接続の 1 つのフィールド。各状態は、現在の状態になったときにこれに書き込む
- 1 つのメソッド。ランタイムは喪失の時点でこれを呼び出す

<details>
<summary>C# で生成されたコード</summary>

上の `Communication` 接続の場合、C# では：

```csharp
public partial class Connection : AdHoc.Connection.Internal
{
    public const uint resume_ = 1800U;            // Connection の [Resumable(30 * 60)]

    internal volatile int ResumableSeconds = 1800; //現在の状態での保留セッションの秒数。各状態の OnActivate がこれを上書きする
    public int resumable_seconds(AdHoc.Connection.External connection, Network.TCP.ExternalConnection.Event Event)
    {
#region> ResumableSeconds
#endregion> ÿÿ.ResumableSeconds
        return ResumableSeconds;
    }
    …
}
```

そして、接続の Actor の状態 `Working` では：

```csharp
public void OnActivate(Connection conn, Actor0 actor, State prevState, …)
{
#region> OnActivate code
#endregion> ÿÿĀ.OnActivate
    …
    conn.ResumableSeconds = 86400;                // この状態の [Resumable(60 * 60 * 24)]
}
```

</details>

`resumable_seconds(connection, event)` は、トランスポートが `OnExternalEvent` に渡すのと同じ接続とイベントを受け取ります。挿入領域 `ResumableSeconds` では、自分のコードでこの判断を変更できます。挿入領域内のコードは、新しく生成した後も残ります（[デプロイとスマートマージ](#deployment-and-smart-merge)を参照してください）。自分のコードでは次のことができます：

- 喪失の原因ごとに異なる待機時間を設定する
- `0` を返して保留を拒否する（たとえば、自分のログアウトの後）

```csharp
#region> ResumableSeconds
        if (logged_out) return 0;                 // 自分のフィールド：ログアウト後は保持するものがない
        if (Event.IsTimeout()) return 5 * 60;     // 応答しないピアには 5 分、壊れたソケットには状態の値
#endregion> ÿÿ.ResumableSeconds
```

接続にもその状態にも `[Resumable]` がない場合、接続はこのメソッドを持ちません。その場合、ランタイムの既定のメソッドが `0` を返し、その接続のセッションは保留されません。

> [!WARNING]
> 多数の Actor インスタンスの待機時間が組み合わされることを期待しないでください。待機時間は接続ごとに 1 つの値で、各状態は現在の状態になったときに、自分の秒数をこの値に書き込みます。これは、接続自身の Actor の状態にも、接続上の他の Actor の状態にも当てはまります。上のスウォームのように、多数の Actor インスタンスが 1 つの接続を共有できます。その場合、喪失時の待機時間は、すべてのインスタンスの組み合わせではなく、**最後に**入った状態から来ます。すべてのインスタンスに対するポリシーが必要な場合（たとえば、いずれかのジョブが実行中の間は保留する）、それを `ResumableSeconds` 領域で計算します。

これは、上の `Job` スウォームを `[Resumable]` のない接続上で使った場合の結果です：

1. Job 1 と Job 2 が `Running` に入ります。各ジョブは 300 秒を書き込みます。
2. Job 2 は、`[Resumable]` を持たない `CommonFlows.Leaving` に移ります。Job 2 は Connection の値 `0` を書き込みます。
3. この時点でソケットが失われます。待機時間は `0` で、セッションは終了しますが、Job 1 はまだ `Running` にあります。

✓ 自分のカウンターを使った、すべてのインスタンスに対するポリシー。ジョブは、`Running` に入るときと、そこから出るときにカウンターを変更します：

```csharp
#region> ResumableSeconds
        if (running_jobs > 0) return 5 * 60;   // 最後に入った状態にかかわらず、いずれかのジョブが実行中の間は保留する
#endregion> ÿÿ.ResumableSeconds
```

<a id="what-happens-to-a-session-when-its-connection-is-lost"></a>
### 接続が失われたときにセッションに起こること

<a id="loss-versus-intent"></a>
#### 喪失と意図

接続の終了が自分のコードの意図によるものでないとき、その接続は**失われた、または切断された**ことになります。原因は次のとおりです：

- ソケットエラー
- タイムアウト：`OnReceiveTimeout` または `OnTransmitTimeout` が `0` を返した場合（[接続](#connections)を参照）
- ピアが自分の側を閉じた場合（正常なクローズかどうかは問わない）
- 受信器が、ディスパッチできないワイヤー ID を受け取った場合。バイトストリームの位置がずれているため、ランタイムはその接続を失われた回線として閉じ、再開可能なセッションは保留されます。シリアル回線では、受信器はそのフレームだけを破棄します。
- 自分のコードが、接続の `External` で `lost()` を呼び出した場合

自分のコードによる**正常なクローズ**と、自分のコードによる **Abort** は、意図を示します。これらは秒数の値に関係なく、常にセッションを直ちに終了します。

<a id="parking-a-session"></a>
#### セッションを保留する

喪失時には、トランスポートが判断します：

1. ピアが一度も識別されていない場合（その識別情報が `0`。[識別情報と取り戻し](#identity-and-reclaim)を参照）、セッションは直ちに終了します。トランスポートは秒数を問い合わせません。
2. ピアが識別されている場合、トランスポートは `resumable_seconds(connection, event)` を呼び出します。結果が `0` の場合、セッションは直ちに終了します。クローズイベントは、`[Resumable]` がない場合と同じように、接続とその Actor に届きます。
3. 結果がそれ以外の値の場合、セッションは現在時刻にその秒数を足した時刻まで**保留**されます。セッションの Actor、その状態、自分のアプリケーションの状態は、そのまま保たれます。

セッションが保留されている間、その Actor はイベントを受け取りません。クローズイベントは**差し止められます**。クローズイベントはセッションが終了したことを意味しますが、それはまだわからないからです。

それでも、生成された接続の `OnClose()` は実行されます。セッションの下にある接続は終了しているからです。セッションが新しい接続に移ると、`OnOpen()` が再び実行されます。その結果、`OnOpen` と `OnClose` はセッションを運ぶ接続ごとに発生しますが、クローズ**イベント**はセッションごとに 1 回だけ発生します。

![ソケットが失われたときにセッションに起こることを示します。ソケット 1 上の稼働中のセッションで喪失が起こります。原因は、ソケットエラー、0 を返したタイムアウト、ピアによるクローズ、または解析できないバイトです。判断では 2 つのことを問います：ピアは識別されているか、resumable_seconds は 0 より大きい値を返すか。いいえの場合、セッションは直ちに終了します。クローズイベントが Actor に届き、OnClose が実行され、ジャーナルは破棄され、スロットは空きになります。はいの場合、セッションは保留されます。セッションは、スロット、Actor と状態を持つ生成された接続、自分のオブジェクト、ディスク上のジャーナルを保持します。ソケットとバッファーは持ちません。OnClose が実行され、クローズイベントは差し止められます。保留中の状態から、ピアは時間内に戻ることができます。接続を受け入れた側では、これはログインとそれに続く reclaim です。発信した側では、これは同じクライアントの再接続です。その後、セッションはソケット 2 上で再び稼働します。このとき OnOpen と resume (connection) が呼ばれます。送信側がジャーナルを失った場合は resume (null) が呼ばれます。時間が切れると、セッションは終了します。クローズイベント REMOTE_CLOSE_ABRUPTLY が Actor に届き、遅れて来たピアは新しいセッションを始めます。上部の別のレーンは、自分のコードによる正常な Close または Abort を示します：どちらもセッションを直ちに終了し、決して保留しません。](docs/img/dev-14-session-lifecycle.ja-JP.svg)

<a id="what-a-parked-session-holds"></a>
#### 保留中のセッションが保持するもの

保留中のセッションは、次のものを保持します：

- ホスト上の接続**スロット**。保留中のスロットは、ソケットを持つ接続の数には数えられません。この数は、サーバーが接続を受け入れるときにチェックする数です。ホストの集計（census）は、このスロットを `parked` として数えます（C#：TCP ホストの `census`、`censusText()`）。
- 生成された接続オブジェクトと、その Actor、Actor の状態、自分のコードがそれらに付けたすべてのオブジェクト。セッションが保留されると、その受信器は閉じます。送信器も閉じますが、ジャーナルに記録する側は例外です。その側は、喪失時のままの送信器を、送信キューと作成中だった pack とともに保持します。
- 配信保証がある場合：送信した配信保証付き pack の**ジャーナル**と、受信器の位置。セッションが保留されている間、ジャーナルはディスク上のファイルにあります。

保留中のセッションは、ソケットもトランスポートのバッファーも保持しません。セッションが保留されると、バッファーはそれぞれのプールに戻ります。閉じた受信器または送信器の変換チェーンのステージも戻ります（[変換チェーン](#transform-chains)を参照）。

それでも、保留中のセッションはリソースを使います。リソースが戻るのは、ピアが戻ったとき、または時間が切れたときだけです。秒数は、再接続するピアが実際に必要とする時間に設定します。保持する価値のあるものがない状態には、`[Resumable(0)]` を付けます。

作り直せるアプリケーションの状態は、保留する必要がありません。pack は、セッションが何であるかを記述できます：ユーザー、進捗、完了していない作業です。AdHoc のシリアル化はソケットに結び付いていないので、同じ生成されたコードが、この pack をファイルやデータベースの行にシリアル化します。ファイルやデータベースの列にある pack は、ワイヤー上の pack と同じバイトを持ちます。

- このアプリケーションの状態を pack として記述します。
- その pack を保存します。
- ピアが戻ったら、1 分後でも 1 か月後でも、これらの pack からセッションを作り直します。

作り直せないものだけを保留します：一部だけが配信された配信保証付きのストリームや、進行中のトランザクションです。

<a id="packs-in-flight-at-the-moment-of-loss"></a>
#### 喪失の瞬間に転送中だった pack

- **受信側。** 配信保証付きの pack が一部だけ受信された場合、セッションは届いた部分を保持します。受信器の位置も、これらのバイトを数えます。再接続の後、その pack はソケットが切断したバイトから続きます。受信器は、一部だけ受信したそれ以外の pack をすべて破棄します。
- **送信側、配信保証付きの pack。** 配信保証付きの pack が一部だけ送信された場合、その pack はジャーナルにあります。再接続の後、ジャーナルは受信器が示す位置から、pack の途中で続きます。
- **送信側、それ以外の pack。** 配信保証のない pack が送信中だった場合、その pack はソケットとともに破棄されます。ジャーナルのない接続の側では、ランタイムは送信キューで待っている pack も破棄します。ランタイムはそれらを送信器のエラーハンドラーに報告します。ジャーナルに記録する側では、セッションが保留されてもキューは残ります。
- **保留中の送信。** ジャーナルに記録する側では、自分のコードは保留中のセッションに配信保証付きの pack を送信し続けることができます。pack を送信するスレッドは、その pack を直ちにジャーナルに入れます。pack は再接続の後に送り出されます（ジャーナルの上限まで）。配信保証のない pack を、セッションが保留されている間に自分のコードが送信すると、その pack は破棄されます。
- **コンジット。** 配信保証付きの `Stream` または `File` の pack が送信中だった場合、その pack は**ソケットが切断したバイトから続きます**。受信側は再接続まで pack とそのデータシンクを保持し、送信側は残りのバイトをジャーナルから再び送信します。ジャーナルは最初に送り出されたときのままのバイトを保持するので、自分のデータソースは再び読み取られません。配信保証のないコンジットは、ソケットとともに失われます。受信器は受け取った部分を破棄し、そのストリームは中断されたものとして終了します（[ストリーム](#streams)を参照）。
- **ジャーナルを失った送信側。** 切断後のバイトをジャーナルが保持していない場合、受信側は次の処理をします：
  - 完了していない配信保証付きの pack を破棄する
  - その pack を自分のエラーハンドラーに報告する（`onFailure`：その ID を持つ配信保証付きの pack は接続の喪失によって切断され、破棄された）
  - 送信側が示す位置から続ける（[送信側がジャーナルを失った場合](#when-the-sender-has-lost-its-journal)）

<a id="when-a-parked-session-ends"></a>
#### 保留中のセッションが終了するとき

ピアが時間内に戻り、自分のセッションを示した場合、セッションは続きます（[識別情報と取り戻し](#identity-and-reclaim)）。

先に時間が切れた場合、セッションは完全に終了します。次のことが起こります：

- 差し止められていたクローズイベント（`REMOTE_CLOSE_ABRUPTLY`）が、接続とその Actor に届きます。Actor のライフサイクルの出口については、[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) を参照してください。
- コーデックが閉じます。
- ジャーナルが削除されます。
- スロットがプールに戻ります。

後から来たピアはセッションを見つけられず、新しいセッションを始めます。

<a id="identity-and-reclaim"></a>
### 識別情報と取り戻し

識別は通常の FSM のハンドシェイクであり、特別なモードではありません。新しいソケットは匿名なので、各接続は状態マシンを最初から始め、自分のログインフローを実行します。これは、最初のログインでも再接続でも同じです。何がピアを識別するかは、自分のプロトコルが定義します：トークン、アカウント、またはデバイスです。

ハンドラーがピアを認識すると、接続の `External`（生成されたコードでは `conn.ext_connection`）にある 2 つのメソッドのどちらかで、トランスポートにそれを伝えます：

| `External` のメンバー | 動作 |
|:--------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `long identify(int id)`         | この接続の識別情報を設定し、`resume`（後述）を発生させますが、保留中のセッションは要求しません。不透明な**セッション ID** を返します。<br>同じ識別情報で 2 回目に呼び出しても、`resume` は再び発生しません。 |
| `long reclaim(long session_id)` | ピアは、前の接続のセッション ID を渡します。この ID で保留されたセッションがまだ存在する場合、そのセッションは**この接続に移り**、この接続の新しいセッションは破棄されます。<br>ID に一致するセッションがない場合、`reclaim` は ID 内の識別情報での `identify` とまったく同じです。これは、ピアが遅すぎた場合、セッションが一度も保留されなかった場合、または ID がこの同じ接続を示す場合に起こります。<br>この接続の新しいセッション ID を返します。 |
| `long reclaim(long session_id, int id)` | ピアから来たトークンの `reclaim`。トークンは秘密ではありません：トークンはスロットと識別情報を持ち、そのどちらも推測できます。<br>`id` は、この接続のログインが、鍵、UUID、または信頼できる別のもので証明した識別情報です。保留中のセッションが移るのは、`id` がトークンの示す識別情報である場合だけです。それ以外の場合、この接続は自身のセッションを保持し、そのセッションは `id` として識別されます。<br>サーバー自身が保持するトークンには、引数が 1 つの形を使います。<br>Rust、C、Go、Dart では、名前は `reclaim_id`（`ReclaimId`）です。TypeScript では `External.reclaim( connection, session_id, id )` です。 |
| `int id`                        | 識別情報。識別情報が設定されていない間は `0` です。 |
| `long session()`                | この接続のセッション ID。セッション ID がない場合は `-1` です。 |
| `int parked`                    | 保留中のセッションが待ち続ける秒数。時間は切れたがランタイムがまだセッションを削除していない場合は `0` です。接続が保留中のセッションを持たない場合は `-1` です。 |
| `void lost()`                   | 接続を喪失として終了します。識別されたセッションは保留されます。 |

**セッション ID** は、ピアがソケットからソケットへ保持する唯一の値です。セッション ID には、セッションのスロットと識別情報が入っています：上位 32 ビットにスロット、下位 32 ビットに識別情報です。自分のコードはこれを受け渡しますが、決して分解しません。ピア側に保存し、次のログインで返します。

上の `Sessions` の記述で、アカウント 42 の 1 つのピアの例：

| ステップ | Server の呼び出し | 結果 |
|:-----------------------------------------------------------------|:----------------------|:------------------------------------------------------------------------------|
| 最初の `Login`（`resume_token` は 0）、セッションはスロット 2 にある | `identify(42)`        | セッション ID `2 << 32 \| 42`。`Welcome` がこれを運び、Client が保持する |
| `Working` でソケットが失われる | -                     | セッションはスロット 2 で保留される |
| Client が再び発信し、`2 << 32 \| 42` を付けて `Login`、新しいスロット 4 | `reclaim(token, 42)`  | 保留中のセッションがスロット 4 に移り、`Working` のまま。新しい ID は `4 << 32 \| 42` |
| ✗ 別のピアがアカウント 7 を証明し、推測した `2 << 32 \| 42` を送信する | `reclaim(token, 7)` | 何も移らない。その接続は自身のセッションを保持し、そのセッションは 7 として識別される |

<a id="continuing-on-the-accepting-side-reclaim"></a>
#### 接続を受け入れた側で続ける：reclaim

接続を受け入れた側では、戻ってきたピアは**新しい**ソケットで到着します。このソケットは、最初の状態にある新しいセッションを持つ新しいスロットを受け取り、新しいログインがそこで実行されます。ログインハンドラーは `reclaim(session_id)` を呼び出します。保留中のセッションがまだ存在する場合、次のことが起こります：

- 2 つのセッションがスロットを交換します。保留中のセッションは新しいソケットに移り、新しいセッションは空いたスロットに移ります。そのスロットはプールに戻ります。
- 新しいセッションは `OnClose()` を受け取り、移ってきたセッションは `OnOpen()` を受け取ります。
- 移ってきたセッションは、新しい接続の暗号化の鍵を受け取ります（[変換チェーン](#transform-chains)を参照）。
- 移ってきたセッションはこの接続で識別され、そのセッションで `resume` が発生します。
- `reclaim` は、新しいスロットの新しいセッション ID を返します。これをピアに送信します。この後、古いセッション ID は保留中のセッションを示しません。

```csharp
// Server：Client.Login のハンドラーの中。conn は、pack が届いた生成された接続。
var ext = conn.ext_connection;
long session_id = pack.resume_token != 0
                      ? ext.reclaim(pack.resume_token, account_id) // このトークンとこのアカウントで保留されたセッションが、このソケットに移る
                      : ext.identify(account_id);                  // 最初のログイン：識別情報だけ（自分の 0 以外の int）
var session = (Connection)ext.Internal;                 // reclaim の後：保留されていたセッション。もう conn ではない
// session を通じて Server.Welcome で session_id を返す。Client は次の Login のためにこれを保持する
```

`account_id` は、このログインが証明した識別情報であり、pack が主張する値ではありません。最初に `pack.account` をチェックします。このチェックがないと、誰でも推測したアカウントとトークンでログインできます。

`reclaim` が成功した後、`conn`（ハンドラーが pack を受け取った、生成された接続）は新しいセッションです。このセッションは、もうソケット上にありません。今ソケット上にあるセッションは、トランスポートの `Internal` です。

![接続を受け入れるホストのスロット登録簿を、reclaim の前と後で示します。前：スロット 2 は、識別情報 42 を持つ保留中のセッション S、状態 Working にあるその Actor、そのジャーナルを保持します。スロット 4 は、新しいセッション F を持つ新しいソケットを保持します。ログインが実行される間、F の Actor は Authorizing にあります。クライアントの Login はトークン 2 << 32 | 42 を運びます。ハンドラーは ext.reclaim (token) を呼び出します。後：スロット 4 は、ソケット 2 上のセッション S を保持し、S は Working のままです。スロット 2 は F を保持し、空きプールに戻ります。吹き出し：F は OnClose を受け取ります。S は OnOpen を受け取り、次に resume (connection) を受け取ります。reclaim は、次のログインのための新しいトークン 4 << 32 | 42 を返します。トークンに一致する保留中のセッションがない場合、reclaim は identify (42) と同じです。下部の注記：トークンはスロットと識別情報であり、秘密ではありません。このため、最初にピアを認証します。](docs/img/dev-14-reclaim-slots.ja-JP.svg)

`reclaim` は唯一の合流点です：そこで、新しいログインの FSM が、ソケットを保留中の作業の FSM に渡します。たとえば、`Working` の途中で再接続するピアは、初めてのクライアントと同じログインの状態を通って識別情報を証明します。その後、サーバー側では `Working` で続きます。保留中のセッションはすでにすべての Actor、状態、フィールドを保持しているので、再開は別のプロトコルではありません。その上に「どこまで進んだか」を伝えるパケットや、自分の再現ロジックを追加しないでください。

`reclaim` が戻った後、このソケット上のセッションは保留されていたセッションであり、保留されたときの状態にあります。この後にハンドラーが送信するすべての pack は、このセッションが送信します。このため、セッションが保留されうる各状態は、ピアのログインを完了させる pack を許可する必要があります。

上の記述が `Working` にも `Server.Welcome` を挙げているのは、このためです。再接続する Client は `Authorizing` で `Welcome` を待ち、取り戻されたセッションは `Working` から応答します。

<a id="continuing-on-the-dialing-side"></a>
#### 発信した側で続ける

接続する側では、セッションは、クライアントが再び使う接続オブジェクトに属します。すべての側と同じように、セッションが保留されるのは、その接続が識別されている場合だけです。このため、発信した側も自身の接続で `identify` を呼び出します。識別情報は発信した側が自分で選びます。たとえば、接続を受け入れた側から渡された識別情報です。

同じクライアントを再接続すると（C# では、同じ `Network.TCP.Client<INT>` での `Connect`、または同じ `Network.TCP.WebSocket.Client<INT>` での `ConnectAsync`）、次のことが起こります：

- 時間が切れていない場合、クライアントは保留中のセッションを続けます。
- 時間が切れていた場合、まず古いセッションが終了します（その Actor はクローズイベントを受け取ります）。次に、接続によって新しいセッションが始まります。
- 再接続が失敗した場合、セッションは残りの時間、再び待ちます。

識別情報は接続オブジェクトに残ります。新しいソケットがつながると、ランタイムが自分で `resume` を発生させます。ただし、接続ハンドラーが別の識別情報で接続を識別した場合は例外です。

喪失前の Actor の状態は保持されません。接続イベントは、接続自身の Actor を最初の状態に戻します（[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime)）。ログインは、この同じ接続オブジェクトで再び実行されます。ランタイムは、自分が所有するものを復元します：保留中のセッションオブジェクト、ジャーナル、受信器の位置です。その結果、配信保証付きのストリームは、止まった位置から正確に続きます。

発信した側の FSM が配信保証の**ない** pack によって到達した状態を、ランタイムは再現しません。ログインの再開始によって、FSM がその状態に戻ることはありません。自分のコードでこれを解決する方法を、次の 2 つのセクションで示します。

この違いはオブジェクトから生じます：

- 接続を受け入れた側では、再開始したログインの FSM と保留中の作業の FSM は、別々のスロットにある別々のオブジェクトです。このため、ログインの再開始が作業の状態を変えることはありません。
- 発信した側では、1 つの接続オブジェクトが 2 つの FSM を運びます。

`Sessions` の記述の Client の再接続を、ステップごとに示します：

1. ソケットが失われたとき、両側は `Working` にあります。Client の接続は識別されているので、そのセッションは保留されます。
2. Client は同じクライアントオブジェクトを再接続します。接続イベントは、その接続の Actor を `Start` に戻します。Client では `Working` はなくなります。識別情報は残るので、`resume` が直ちに発生します。
3. 自分のコードは、保持しておいたセッション ID を `resume_token` として `Login` を送信します。Client の Actor は `Authorizing` に移ります。
4. Server では、`reclaim` が保留中のセッションを新しいソケットに移します。セッションは `Working` のままです。セッションは `Welcome` で応答します。`Working` にも `Welcome` があるのは、このためです。
5. `Welcome` は Client を `Authorizing` から `Working` に移します。両側は再び `Working` にあります。

<a id="when-the-client-dials-again-by-itself"></a>
#### クライアントが自分で再び発信する場合

接続を作り直せるのは、接続を作った側だけです。新しい接続がなければ、ピアは結果のないままバイトを待ちます。このため、次の 2 つの条件が成り立つとき、クライアントは自分のコードなしに、自分で再び発信します：

- セッションが保留されている
- ジャーナルが、ピアが確認していない配信保証付きのバイトを保持している

クライアントは次のタイミングで発信します：

- 最初の発信：喪失の 1 秒後
- 次の各待ち時間：前の待ち時間の 1.6 倍。最大 120 秒
- 各待ち時間は、ランダムに ±20 % 変わります。その結果、同時に 1 つのサーバーを失ったクライアントが、同時にそのサーバーに戻ることはありません。

ランタイムは、各発信に接続のための時間を少なくとも 20 秒与えます。保留中のセッションの時間が切れたとき、または接続がセッションを引き取ったとき、発信は止まります。

次の 3 つの条件で、ランタイムは稼働中のソケットを失われたものとして扱います。その後、セッションは保留され、このようなクライアントは再び発信します：

| ランタイムが検出すること | 場所 | 新しいソケットが役立つ理由 |
|:---------------------------------------------------------------------------------------------------------------|:------------|:---------------------------------------------------------------------------------------------|
| 回線の `[ReceiveTimeout]` が切れた（[Pulse_](#pulse_-the-line-that-is-not-silent) によって、稼働中のピアの存在がわかる） | 両側 | ピア、またはピアへの経路がなくなっている |
| ピアが 10 秒間何も確認していないが、最後の `Confirm_` の後にジャーナルの 64 KiB の区切りが送り出された | 両側 | トンネルやプロキシは、相手側の端がなくなった後もソケットを開いたままにし、書き込まれたバイトを受け入れるが配信しない |
| **セッションが回線を必要としている間**、回線が 10 秒間に運んだバイトが、両方向の合計で 1 KiB 未満だった | クライアント | 経路の速度がほぼゼロに落ちた：劣化した経路、縮小した輻輳ウィンドウ |

<details>
<summary>ランタイムが回線の速度を判断する方法</summary>

ランタイムは、セッションが回線を必要としている間だけ、回線の速度を調べます。次の条件のどれかが成り立つとき、セッションは回線を必要としています：

- ソケットが、この側が書き込むものを受け入れない
- ピアが確認を送信する必要がある（最後の確認の後に 64 KiB の区切りが送り出された）
- 配信保証付きの pack が一部だけ受信されている

送信するものが少ないセッションは、遅い回線ではありません。ピアは 64 KiB ごとに 1 回確認します。このため、少数の小さな配信保証付き pack のバイトは、届いた後も長い間確認されないままになりますが、それらは数えられません。

ランタイムは、回線が両方向に運んだものを数えます：ソケットが運んだバイトと、ピアが確認したバイトです。バイトを運んでいる遅い回線は、非常に遅くても稼働中のままです。

</details>

<a id="resume-the-runtime-tells-your-code-that-the-session-continues"></a>
#### resume：セッションが続くことをランタイムが自分のコードに伝える

継続のハンドシェイクは内部のものです。ランタイムはこれをサービス pack で送信します。サービス pack は、ジェネレーターがプロジェクトに自動的に追加します（[ジャーナルのしくみ](#how-the-journal-works)）。高レベルのコードがこれらの pack を見ることはなく、送信することもありません。

継続が自分のコードに届くのは、生成されたメソッド `resume(connection)` としてだけです。このメソッドは、ピアが識別されたときに、**両方**の端で、接続ごとに 1 回発生します：

- 配信保証付きの pack を**ジャーナルに記録する**側では、これは続行の許可です。ジャーナルは新しい接続に移り、配信保証付きの pack が再び動きます：最初に再送信される pack、次に新しい pack です。
- 配信保証付きの pack を**受信する**側では、これはこの側が消費した位置を示す合図です。その後、送信側はその位置から続けます。この側がその位置を送信した場合、メソッドは `true` を返します。
- `resume(null)`（null の接続）は、受信側に逆のことを伝えます：送信側はジャーナルがなくなったので、その位置から続けられません。位置は欠けたバイトの先に進み、送信側はこれらのバイトを再送信しません。
- まだ位置を持たない受信器（セッションの最初の接続上）も、`resume(null)` を受け取ります。その位置は送信側のジャーナルが始まる位置に設定され、復元するものはありません。

<details>
<summary>C# で生成された受信側</summary>

```csharp
public bool resume(AdHoc.Connection.External connection)
{
    //この `connection` で 1 回だけ実行される。実行されるのは、
    //ピアが識別され（identify()/reclaim()）、このセッションがこの接続で続く瞬間。
#region> Resumable
#endregion> ÿÿ.Resumable
    if (connection == null)
        return false;
    ext_connection = connection;

    control.Continue(); //この受信器の位置から続けるようにピアに求める
    return true;
}
```

</details>

ジャーナルに記録するだけの側では、同じメソッドが接続を設定し、ジャーナルをオンラインにして、`false` を返します。自分のコードは `Resumable` region に入れます。

<a id="restoring-the-state-of-a-receiving-side"></a>
#### 受信側の状態を復元する

一部の側では、その側が再開されたストリームを受け入れる準備がいつできるかを、FSM の状態が制御します。これは通常、発信した側です。発信した側が、ふつうは配信保証付きストリームの受信器だからです。このような側では、自分で記録した再接続の情報からではなく、`resume` から復元を始めます：

1. 予定外の喪失時に、現在の FSM の状態の**スナップショット**を作ります。ログインのために、接続を最初の状態に戻します。
2. null でない接続で `resume(connection)` が発生したとき**だけ**、スナップショットを復元します。これが、この接続が識別されたセッションを続けることを示す唯一の合図です。
3. `resume` が発生しない場合、続けるものはありません：最初からやり直します。接続が一度も識別されなかった場合、または再開可能でない場合、`resume` は発生しません。
4. `resume(null)` では、スナップショットを破棄し、再び同期します。クラッシュしてジャーナルを失った送信側は、初めての送信側とまったく同じ識別を行います。このため、確認された識別情報だけでは、データがまだ存在することは証明されません。

`resume` が発生するタイミングは、側ごとに異なります：

- 接続を受け入れた側では、ログインの後、ログインハンドラーの中で、ハンドラーが `identify` または `reclaim` を呼び出したときに発生します。
- 接続が識別情報を保持している発信した側では、新しいソケットが接続した直後、ログインが再び実行される前に発生します。

`resume` は生成された接続の public メソッドでもあるので、受信側の準備ができたときに、自分のコードがこれを自分で発生させることもできます。

喪失の後に受信器の位置が残るのは、そのセッションが保留されている間だけです。受信器のセッションが保留されなかった場合、受信器は位置なしで最初からやり直します。

> [!IMPORTANT]
> 受信器の位置が、ジャーナルを保持するセッションに届くようにします。接続を受け入れた側では、これは取り戻されたセッションであり、ログインを実行する新しいセッションではありません。どの側がいつ何を送信するかを、自分のログインの設計で定義する必要があります。

スナップショットは、ランタイムのコールバックで作成して復元するアプリケーションの状態であり、ワイヤー上の自分の再開プロトコルではありません。

<a id="pitfalls-of-session-identity"></a>
#### セッションの識別情報の落とし穴

以下のコードは、上の `Sessions` の記述に属します。コメントが別の場所を示していない限り、これは Server 上の `Client.Login` のハンドラーです。

**1. 識別情報 `0` は「識別されていない」ことを意味します。** 識別情報が `0` の接続は決して保留されず、喪失によってそのセッションは直ちに終了します。

```csharp
ext.identify(user.row_index);        // ✗ 最初のユーザーのインデックスは 0：そのセッションは決して保留されない
ext.identify(user.row_index + 1);    // ✓ 自分の 0 以外の任意の int
```

**2. セッション ID は秘密ではありません。** セッション ID は、1 つの `long` に入ったスロット番号と識別情報です。引数が 1 つの `reclaim` は、セッション ID を渡したどのピアにも、保留中のセッションを移します。このため、最初にログインでピアを認証し、次に、ピアが証明した識別情報を `reclaim` に渡します。セッションが移るのは、トークンがその識別情報を示す場合だけです。

```csharp
long id = ext.reclaim(pack.resume_token);              // ✗ スロットとアカウントを推測した者が、誰でもセッションを乗っ取る

if (!Authenticated(pack)) { /* Server.Denied で応答する */ return; }
long id = ext.reclaim(pack.resume_token, account_id);  // ✓ account_id はログインが証明したものであり、pack が主張するものではない
```

サーバー自身が保持するトークンには、引数が 1 つの形を使います。そのトークンをそのピアに渡したことを確認します。

**3. 最新のセッション ID を保持します。** 各 `reclaim` は新しいスロットの新しいセッション ID を返し、この後、古いセッション ID は何も示しません。

```csharp
// Client、Server.Welcome のハンドラー
saved_token = welcome.session_id;   // ✓ 最初の Welcome だけでなく、すべての Welcome で
```

**4. `reclaim(token, id)` の前の `identify` は害になりません。** 同じ識別情報の `identify` を先に呼び出すことができ、移ってきたセッションはそれでも `resume` を受け取ります。

**5. `identify` の前に送信された配信保証付きの pack は待ちます。** セッションが識別されるまで、そのジャーナルはオフラインです：pack はジャーナルに入り、ピアには何も送られません。`identify` / `reclaim` がジャーナルをオンラインにし（`resume`）、その後、待っていた pack が順番どおりに送り出されます。一度も識別されないセッションは保留されません。その接続が閉じると、そのセッションがキューに入れた pack はなくなり、それを報告するものもありません。

- ✗ 悪い例：配信保証付きの pack を運ぶ接続を、`identify` / `reclaim` なしのままにする。その pack はずっと待ち、接続とともに失われる。
- ✓ 良い例：接続イベントで、またはログインの後に識別する。それより前に送信された配信保証付きの pack は、`Actor OnConnected` から送信されたものであっても、セッションが識別されたときに送り出される。

**6. 配信保証付きの pack を受信する側では、`resume` が発生するようにします。** 送信側は、受信側が位置を示すまで、配信保証付きの pack を保持します（[ジャーナルのしくみ](#how-the-journal-works)）。

- ✗ 悪い例：受信側の接続を識別しないままにする。その `resume` は決して発生せず、送信側はジャーナルに記録するだけになる。ジャーナルの上限に達すると、送信側のキューからはそれ以上何も出ない。ログインの pack も出ない。
- ✓ 良い例：接続を受け入れた側では、ログインハンドラーで `identify` / `reclaim` を呼び出す。この呼び出しが `resume` を発生させる。発信した側では、自身の接続で `identify` を呼び出す（[発信した側で続ける](#continuing-on-the-dialing-side)）。

**7. 発信した側では、配信保証のない遷移は再現されません。** たとえば、配信保証のない `Welcome` が Client を `Working` に移すとします。再接続の後、この Client は再び `Start` にあり、もう一度ログインを実行します。[発信した側で続ける](#continuing-on-the-dialing-side)と[受信側の状態を復元する](#restoring-the-state-of-a-receiving-side)のステップを参照してください。

<a id="who-holds-an-identity-adhocconnectionsessions"></a>
#### 識別情報を保持するもの：`AdHoc.Connection.Sessions`

ピアが戻れるようにするサーバーは、毎回同じログインのロジックを書きます：

- このピアのセッションが保留されている場合は、それを取り戻します。
- セッションが、無通信になったソケット上にまだある場合は、そのセッションを保留させます。
- データを送信している接続がピアの場所を保持している場合は、2 回目のログインを拒否します。

ランタイムライブラリがこれを代わりに行います。`AdHoc.Connection.Sessions<H>` は、ある範囲の各識別情報について、2 つのものを保持します：

- その場所の保持者（自分の接続、または接続を知っている任意のオブジェクト）
- そのセッションのトークン

`Sessions` は、ログインごとにオブジェクトを作りません。2 回目のログインを受け入れるかどうか、ピアに何を伝えるかは、引き続き自分のコードが決めます。

```csharp
static readonly AdHoc.Connection.Sessions<ToServer.Connection> devices = new(1, 1000, c => c.ext_connection);

// Server、Client.Login のハンドラー。ログインが `id` を証明した後
var ext = conn.ext_connection;
if( devices.Resumed( id, ext ) is { } back ) { /* そのセッションは続いた：そのセッションから応答する */ }
else if( devices.DeadHalf( id, silent ) ) ext.Abort();         // ここで保留される。デバイスは再びログインして続ける
else if( !devices.Claim( id, conn ) && devices.TakeOver( id, conn, silent ) < 0 ) Refuse( conn ); // 2 台目のデバイス
else devices.Identify( id, ext );

// 接続のクローズイベント：セッションは終わり、場所は空く
devices.Left( id, conn );
```

`silent( holder )` は自分で書きます。これは、保持者のソケットが無通信だった時間をミリ秒で返します。`0` は、セッションが保留されていることを意味します。`-1` は、保持者が最近データを送信したことを意味します：その保持者を残します。

再起動の後、`Restored` は、前のプロセスが保持していたセッションを戻します。

1 つのピアの 2 つのプログラムは、一度に一方だけが実行される場合、場所を共有できます。たとえば、プログラムとそのスターターです。共有するには、2 つ目の `Sessions` を 1 つ目の上に作ります。

- ✗ 悪い例：ソケットが失われたときに `Left` を呼び出す。失われたソケットはセッションを保留させ、セッションが終了するのはクローズイベントのときだけである。
- ✓ 良い例：クローズイベントから `Left` を呼び出す。引き継がれた保持者は何も返さないので、古い接続の遅れたクローズが新しい接続の場所を空けることはない。

**誰が来て、誰が去るか。** 多くのアプリケーションは、誰がいるかを表示します：チャットで誰がオンラインか、パネルでどのデバイスが稼働しているか、ロビーに誰が参加したか、などです。`Watch( watcher, id )` は、`id` の場所が取られたとき、または返されたときに `presence` に伝えるよう、`Sessions` に求めます。この情報は、自分の pack が監視者に運びます：

```csharp
devices.presence = ( watcher, id, here ) => {
    if( devices.Held( watcher ) is { } w ) Send( here ? new Online( id ) : new Offline( id ), w );
};

devices.Watch( me, friend );                                             // 今から
if( devices.Held( friend ) != null ) Send( new Online( friend ), conn ); // そして今の状況
```

去った監視者は、この後どの識別情報も監視しません。保留中のセッションは去っていないので、その監視者はクローズイベントまで何も受け取りません。

- ✗ 悪い例：1 つの識別情報についての 2 つのスレッドからの 2 回の `presence` 呼び出しの順序を信頼する。遅れた `Offline` が、より新しい `Online` の後に来ることがある。
- ✓ 良い例：順序が重要な場合は、`Held( id )` を呼び出す。これが現在の状況を返す。

<a id="guaranteed-delivery"></a>
### 配信保証

継続はセッションを保持しますが、喪失の前に送信された pack が届くことは約束しません。この約束をするのが `Resumable<HOST, PACKS>` です。これは Connection 本体の中で宣言し、`HOST` がその Connection 上で配信保証付きで送信する pack を指定します。`HOST` は、その Connection の 2 つのホストのどちらかです。これらの pack は、ソケットが失われても **1 回だけ、順番どおりに**届きます。このような宣言 1 つが**配信保証区間**です：1 つの接続上の 1 つの送信ホストです。

<a id="declaring-a-guaranteed-leg"></a>
#### 配信保証区間を宣言する

宣言は、`Resumable<HOST, PACKS>` を拡張するインターフェイスであり、ジャーナルのサイズを設定できます：

- `HOST` は送信ホストです：宣言を含む Connection の左ホストまたは右ホストです。
- `PACKS` は、Pack Set、または pack、Pack Set、スコープ、除外のタプルです。これらは、pack ヘッダー `HeaderFor<>` のターゲットと同じ式です（[Pack Set](#pack-sets) と [pack から pack を組み立てる](#building-packs-from-packs)を参照）。ホストスコープにフィルターテンプレートを使い、その隣に除外を置くこともできます。例は `Resumable<Server, (ToHub<@Hub>, X<@Hub.VolatileInfo>)>` で、`ToHub<>` は自分の記述のフィルターテンプレートです。
- `int resumable_megabytes => N;` は、この区間のジャーナルの最大サイズをメガバイトで設定します。既定値は `100`、最小値は `1`、最大値は `2048` です。1 つのセッションの位置どうしは、符号付き 32 ビットの距離の範囲内に収まる必要があります。この範囲外の値では、AdHocAgent は停止します。

両方向に配信保証付きの pack があり、セットとジャーナルのサイズが異なり、30 分の待ち時間を共有する接続：

```csharp
/// ホストがどの回線でも送信できるすべてのもの。スナップショット Telemetry を含む。
interface Everything : _<(Tick, Flags, Nop, Note, Bulk, Order, Telemetry, Blob, Frame, FrameZstd, Thumb, Capture, Attachment, Album, Archive, Vault)>{ }

/// ジャーナルに記録する価値のある pack：スナップショット以外のすべて。
interface Guaranteed : _<(Everything, X<Telemetry>)>{ }

[Resumable(30 * 60)]
interface CtoA : Connects<C, A>{
    [l____________<(Everything, C.HelloFromC, Relayed)>] // C → A
    [____________r<(Everything, A.HelloFromA)>]          // A → C
    [____________R<Live, Login>]                         // A がピアをログインさせる
    struct One{ }

    [l____________<(Everything, C.HelloFromC, Relayed)>]
    [____________r<(Everything, A.HelloFromA)>]
    [____________R<One, Logout>]                         // A がピアをログアウトさせる
    struct Live{ }

    /// C → A：大きな pack を含む配信保証付きのセット全体、大きなジャーナル。
    interface FromC : Resumable<C, (Guaranteed, C.HelloFromC, Relayed)>{
        int resumable_megabytes => 100;
    }

    /// A → C：より狭いセットと、より小さなジャーナル。
    interface FromA : Resumable<A, (Tick, Note, Order, A.HelloFromA, Capture, Thumb)>{
        int resumable_megabytes => 20;
    }
}
```

<details>
<summary>例：一方向の配信保証区間</summary>

一方向だけに配信保証付きの pack がある接続は、1 つの区間を宣言します。もう一方のホストの pack は通常どおりに動きます：

```csharp
[Resumable(10 * 60)]
interface BtoC : Connects<B, C>{
    [l____________<(Everything, B.HelloFromB, Relayed)>] // B → C
    [____________r<(Everything, C.HelloFromC)>]          // C → B：通常の pack
    struct One{ }

    /// ソケットが失われても残るのは、B が C に送信するものだけ。大きな pack はこのセットに含めない。
    interface FromB : Resumable<B, (Guaranteed, B.HelloFromB, Relayed, X<Blob>)>{
        int resumable_megabytes => 50;
    }
}
```

</details>

どちらのセットにも `Telemetry` は含まれていませんが、これは意図的です。スナップショットは現在の状態を記述するので、送信側は再接続の後にそれを再び完全に送信します。古いサンプルを再送信しても、ジャーナルを埋めるだけです。

`VirtuallyConnects` 本体の中で `Resumable` を宣言することもできます（[仮想接続と中継](#virtual-connections-and-relays)を参照）。トンネルのセッションは、ソケットのセッションと同じライフサイクルを持ちます：

- **セッションを識別します。** トンネルの自分の側の端で、ログインが証明した識別情報を使って識別します：`identify( id )`。この呼び出しはセッションのトークンを返します。
- **喪失はセッションを保留させます。** 喪失は、搬送接続がなくなったとき、または遠端がトンネルを終了したときに起こります。中継も、遠端への区間を失うとトンネルを終了します。識別されたセッションは、ジャーナルと位置を持ったまま、両端で `resumable_seconds` の間待ちます。自分のコードは直ちに `OnClose()` を受け取りますが、ランタイムは待ち時間が終わるまでクローズイベント（`OnExternalEvent`）を差し止めます。
- **新しいトンネルがセッションを取り戻します。** 各端が同じ遠端への新しいトンネルを開くか、遠端がそれを開きます。各端は、接続イベントの中で、保持しておいたトークンを使って `reclaim( token, id )` を呼び出します。保留中の仮想接続が新しい仮想接続の場所を引き継ぎ、新しい仮想接続は閉じます。その後、保留中の仮想接続は続きます：ジャーナルは、遠端が止まった位置から再送信します。トークンは変わりません。
- **誰も時間内に戻りません。** 待ち時間が切れると、クローズイベント `REMOTE_CLOSE_ABRUPTLY` が届きます。識別されていないセッションは保留されません：トンネルとともに閉じます。

```csharp
Relayed.Connection.OnEvent.handlers += ( conn, e ) => {
    if( !e.IsConnect() ) return;
    var end = ( Relayed.Connection.Tunnel )conn.ext_connection;
    token = token == 0 ? end.identify( peer ) : end.reclaim( token, peer );   // 同じ遠端：そのセッションは続く
};
```

<details>
<summary>各言語での identify と reclaim の名前</summary>

| 言語 | メソッド | 所属 |
|:-----------------------------|:--------------------------------------------------|:-------------------------|
| C#、Java、TypeScript、Dart | `identify` と `reclaim` | トンネルの端 |
| Go                           | `Identify` / `ReclaimId`                          | トンネルの端 |
| Rust                         | `identify` / `reclaim_id`                         | 仮想接続 |
| Swift、C++ | `identify` / `reclaim( token, id )`               | 仮想接続 |
| C                            | `gen·<V>·Connection·identify` / `reclaim_id`      | -                        |
| Python                       | メソッド `identify( id )` / `reclaim( token, id )` | 仮想接続 |

</details>

アプリケーションが保持し、送信に使う仮想接続は、喪失の前と後で同じオブジェクトです。

<a id="how-the-journal-works"></a>
#### ジャーナルのしくみ

- **送信。** 生成されたコードは、配信保証付きの各 pack をキューに入れるときに、その pack に印を付けます。ジャーナルは、生成された送信器とソケットの間にあるステージです。ジャーナルは、印の付いた各 pack のバイトを、それが送り出されるときに、pack の変換チェーンの後で（変換チェーンがある場合）コピーします。`PACKS` に含まれない pack は、コピーされずに通過します。ジャーナルが `resumable_megabytes` に達すると、送信側は受信側が確認応答するまで、キューからそれ以上 pack を取り出しません。これは、配信保証付きかどうかに関係なく、すべての pack に適用されます。1 つのキューが pack の順序を保つからです。サービス pack だけは送り出され続けます。稼働中のソケットでは、同じ規則がもっと早く、512 KiB が送信されたが確認応答されていないときに適用されます。UDP 接続では、`window` 設定がこの制限を設定します。ソケットが失われたときに転送中だったバイトは、次のソケットで再送信されます。
- **確認応答。** 受信器は、受け取った配信保証付きの pack のバイトを数えます。完了していない pack も含みます。この数が受信器の**位置**です。位置が次の 64 KiB の区切りを越えるたびに、受信器は `Confirm_` を送信します。受信器は、受信の呼び出しごとに 1 回これをチェックします。`Confirm_` が届くと、送信側は、その区切りより下にあるジャーナルのバイトをすべて解放します。
- **開始と継続。** 受信器は、自身の `resume` の中で位置を示します。送信側は、その位置からジャーナルを再送信し、次に新しい pack を続けます。位置が届くまで、配信保証付きの pack はジャーナルに入るだけで、送信されません。これは、セッションの最初の接続でも、再接続の後でも同じです。配信保証のない pack は動き続けるので、ログインは実行できます。このため、受信側は `resume` に到達する必要があります（[resume](#resume-the-runtime-tells-your-code-that-the-session-continues)）。到達しない場合、配信保証付きの pack がジャーナルを埋め、その後はキューからそれ以上何も出ません。ログインの pack も出ません。
- **ジャーナルの置き場所。** 識別されたセッションの最初のソケットから、ジャーナルのファイルは、カレントディレクトリの `journal` ディレクトリ（`Resumable.dir`）にあります：
  - 接続が開いている間、ジャーナルはメモリにあります（最大 4 MB）。このサイズを超える滞留分だけがファイルに書き込まれます。
  - セッションが保留されている間、バイトはそのディレクトリの 4 MB のファイルに書き込まれます。
  - C# では、static の `AdHoc.Connection.Transmitter.Resumable.dir` がこのディレクトリを示します。これが `null` の場合、セッションはメモリにだけあります。
  - ディレクトリを保持できるのは、一度に 1 つのプロセスだけです。2 つ目のプロセスは、セッションをメモリに保持し、超過分のバイトをシステムの一時フォルダーの下にある自身のファイルに保持します。次のプロセスは、これらのセッションを引き継げません。

  確認応答のたびに、ランタイムは、確認応答された位置より完全に下にあるファイルを削除します。すべてのバイトが確認応答されると、ジャーナルはバイトを保持しません。ファイル操作が失敗すると、セッションは終了します。

自分のコードには、配信保証付きの各 pack が 1 回だけ、順番どおりに届くように見えます。それ以外は何も見えません。ハンドシェイク、位置、ジャーナルは、生成されたコードとランタイムの中にあります。

<details>
<summary>ハンドシェイクのサービス pack</summary>

ストリーム（TCP、WebSocket、またはトンネル）上では、両側はこの情報を**サービス pack** で交換します。サービス pack は、宣言しない通常の生成された pack です。プロジェクトがストリーム接続で pack の配信を保証すると、ジェネレーターは、ワイヤー ID 250～254 を持つ 5 つのサービス pack を追加します。ジェネレーターは、すべての pack と同じように、それらのシリアル化、解析、ディスパッチを生成します。ランタイムが持つのは、ハンドシェイクのロジックだけです。

| pack | フィールド | 送信元 | 意味 |
|:------------|:---------|:----------------------------------|:-----------------------------------------------------------------------------------------------|
| `Confirm_`  | -        | 受信側 | 受信側が 64 KiB の区切りをもう 1 つ受け取った。ジャーナルは、その区切りまでのバイトを解放する |
| `Continue_` | 位置 | 受信側（接続ごとに 1 回） | この位置から続ける |
| `Fresh_`    | -        | 受信側（接続ごとに 1 回） | 位置なし：この側ではセッションは新しい |
| `Ok_`       | -        | 送信側 | ジャーナルは示された位置を保持している。この pack の後のバイトは、その位置から続く |
| `Lost_`     | 位置 | 送信側 | ジャーナルは示された位置を保持していない（または、このセッションではまだ応答していない）。ストリームはこの位置から続く |

</details>

- サービス pack のコストはわずかです：
  - `Confirm_` は、配信保証付きの pack 64 KiB ごとに 1 バイトです。
  - 位置は 3～5 バイトです。接続上の最大値が 7 以下の場合は 3 バイト、既定の `resumable_megabytes` の 100 では 4 バイトです。5 バイトになるのは、ランタイムが受け入れる最大値 2048 の場合だけです。
- 位置の幅は、接続自身のジャーナルから決まります。その結果、接続の端のどちらかを生成する各プロジェクトは、同じ幅を得ます。7 または 2047 をまたぐ `resumable_megabytes` の変更は、幅を変えます。この場合は、両端を一緒に生成してデプロイします。
- 新しいソケットでは、発信した側はログインだけを送信します。配信保証付きの pack が両方向に動くのは、2 つのことが起こった後だけです：自分のコードがピアを識別し、両側が位置を交換した後です。その後、喪失によって切断された配信保証付きの pack は続くか、`Lost_` の後に破棄されます。

UDP 上では、データグラムのヘッダーが同じ情報を運びます（[UDP 接続](#udp-connections)）。

![送信側と受信側の間の配信保証を示します。送信側では、ジャーナルのバーが位置 base、acked、sent、next を示します。acked より下のバイトは解放され、そのファイルは削除されます。確認応答されていないバイトはメモリにあり、その後 4 MB のファイルにあります。ジャーナル全体の最大値は resumable_megabytes です。配信保証付きの pack P1～P5 はジャーナルに入ります。印のない pack はジャーナルを通過します。ワイヤー上では、pack は余分なバイトを運びません。生成されたサービス pack が pack の間を動きます。Confirm_、Fresh_、Ok_ はワイヤー ID だけです。Continue_ と Lost_ は 3～5 バイトの位置を追加します。受信器の位置は、受け取った配信保証付きの各バイトを数えます。これには、喪失によって切断された P3 のバイトも含まれます。P3 は保持され、そのバイトから続きます。下に 3 つのパネルがあります。稼働中は、64 KiB ごとに 1 つの Confirm_ によって、送信側はその区切りより下のバイトを解放できます。再接続の後、送信側は Continue_ (position) に Ok_ で応答し、その位置から再送信します。送信側がクラッシュした後は、Lost_ (new position) によって受信側は先に進み、受信側のコードは resume (null) を受け取ります。](docs/img/dev-14-guaranteed-journal.ja-JP.svg)

<a id="what-the-guarantee-costs"></a>
#### 保証のコスト

- 配信保証付きの各 pack は、喪失の後だけでなく、送信のたびにジャーナルにコピーされます。
- 受信器は進捗を報告します：配信保証付きの pack 64 KiB ごとに 1 つの `Confirm_`（ワイヤー ID だけ）です。ID が 1 バイトの場合、これは 1 バイトで、約 0.002 % です。新しいソケットでは、各方向に 1 つの位置と、`Ok_` または `Lost_` が加わります。
- pack 自体は、保証のために何も運びません。`Resumable` のない接続は、保証のためのバイトを運びません。
- ストリーム接続に配信保証付きの pack がないプロジェクトには、これら 5 つのサービス pack がないので、pack 番号を使いません。TCP 接続または WebSocket 接続を持つ各プロジェクトに常にある唯一のサービス pack は、`Pulse_` です（[Pulse_：沈黙しない回線](#pulse_-the-line-that-is-not-silent)）。
- ジャーナルは、確認応答されていない各バイトを、各接続の各送信ホストについて `resumable_megabytes` まで保持します。保留中かどうかに関係なく、セッションの全期間にわたってバイトを保持します。失われてはならない pack だけを保証します。
- pack の配信を保証する接続は、変換チェーンをストリームではなく**各 pack** に適用します。再接続の後、ランタイムは、ジャーナルの pack を、その pack が書き込まれた接続の鍵で復号します。受信器が pack の鍵を失った場合、受信器は pack 全体を破棄します（[変換チェーン](#transform-chains)を参照）。

<a id="when-the-sender-has-lost-its-journal"></a>
#### 送信側がジャーナルを失った場合

保証が有効なのは、送信側のセッションとジャーナルファイルが存在する間だけです。ジャーナルは、セッションとともに保留されます。送信側のプロセスが終了またはクラッシュしても、ファイルは残ります。C# では、`Network.TCP` ホストの `stop( wait_ms )` がそのセッションを保留させ、それらのファイルを正しく閉じます。次のプロセスでは、ホストの `restore( internals )` が、ホストが呼び出し元を受け付ける前に、これらのセッションを引き継ぎます。待ち時間が切れたセッションは削除されます。再起動の後にジャーナルが続くのは、`resumable_sync_ms` がある場合だけです。

再接続する受信側は、送信側がもう保持していない位置を示すことがあります。これは通常、送信側がクラッシュし、空のジャーナルで戻ってきた後に起こります。その場合、送信側は `Lost_` と、続けられる位置で応答します。そのセッションでまだ応答していないジャーナルも、同じ応答を返します。その結果、送信側が以前のセッションの位置をこのセッションの位置として受け取ることはありません。

受信側では、次のことが起こります：

- 位置は、もう存在しないバイトの先に進みます。このため、受信側がそれらのバイトをいつまでも待つことはありません。
- 配信保証付きの pack の途中だった場合、受信側はその pack を破棄し、自分のエラーハンドラーに報告します。
- 受信側のコードは `resume(null)` を受け取り、欠落を検出し、再び同期する必要があります（[受信側の状態を復元する](#restoring-the-state-of-a-receiving-side)）。

`PACKS` に含まれない pack は通常どおりに動きます：それらはセッションとともに続きますが、ソケットとともに失われた pack は失われたままです。待ち時間より長く保留されたままのセッションは最初からやり直し、時間が切れたときに、その Actor はクローズイベントを受け取ります。

<a id="rules-for-resumable"></a>
#### `Resumable<HOST, PACKS>` の規則

| 規則 | 守られていない場合に agent が行うこと |
|:-------------------------------------------------------------------------------------------------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Connection 本体（`Connects` または `VirtuallyConnects`）の中でだけ宣言します。 | 停止します：「... is a Resumable, and a Resumable can be declared only inside a Connection body. Move it into the Connection whose leg it guards.」 |
| `HOST` は、その Connection の 2 つのホストのどちらかです。 | 停止します（終了コード 77）：「Resumable X ... names H as HOST, but C connects L and R. HOST has to be one of them.」 |
| Connection には `[Resumable(seconds)]` が付いていて、その値は最小 1 秒です。ジャーナルが役立つのは、喪失の後もセッションが続く場合だけです。 | 停止します：「The connection C ... declares a Resumable but carries no [Resumable(seconds)]: say how long a session outlives its socket, at least one second.」 / 「[Resumable(0)] on the connection C ... is too short ...」 |
| `resumable_megabytes` は 1 以上です。 | 停止します：「X ... sets resumable_megabytes to N; the journal needs at least one megabyte.」 |
| `resumable_megabytes` は 2048 以下です。 | 停止します：「X ... sets resumable_megabytes to N; the journal holds at most 2048 megabytes, …」 |
| 各 Connection の各ホストにつき宣言は 1 つです。Connection は、方向ごとに 1 つの宣言を持てます。 | 停止します（77）：「A and B both make H resumable on C. One Resumable per host per connection: merge their pack sets into one declaration.」 |
| 数えられるのは、`HOST` がその Connection で実際に送信する pack だけです。 | 警告し、その pack を除外します：「Resumable X ... lists P, but H does not transmit it on C; the pack is dropped from the set.」 |
| その後、セットに 1 つ以上の pack が残ります。 | 停止します（77）：「Resumable X ... is left with no pack: H transmits none of the packs it lists on C.」 |
| `[UDP]` Connection の中では宣言しません。 | 停止します（[UDP 接続の規則](#rules-for-udp-connections)を参照）。 |

<a id="what-the-generator-produces-for-a-guaranteed-leg"></a>
#### ジェネレーターが配信保証区間に対して生成するもの

- 宣言は**ヘッダー pack** になります。その名前は、宣言の名前の末尾にアンダースコアを付けたものです（`FromB_`、`FromC_`）。ヘッダー pack は**フィールドを持たず**、3 つの定数を持ちます：
  - `mb`：ジャーナルのサイズ
  - `Host`：送信ホストの番号
  - `Conn`：接続の番号

  ヘッダー pack は、他のすべてのヘッダーと同じように結び付けられます（[pack から pack を組み立てる](#building-packs-from-packs)を参照）。ヘッダーはワイヤー上で領域を使いません。ヘッダーは pack に配信保証付きの印を付け、アプリケーションがそれを見ることはありません。
- 送信側の生成された接続は、ジャーナル（サイズは `resumable_megabytes`）を所有し、`resume` でジャーナルをオンラインにします。受信側の生成された接続は、受け取ったものを数え、`resume` で自身の位置を示します。自分のコードはこれらの作業をしません。
- ジェネレーターは、プロジェクトのために 5 つのサービス pack（`Confirm_`、`Fresh_`、`Continue_`、`Ok_`、`Lost_`）を、ワイヤー ID 250～254 で作ります。これを行うのは、プロジェクトの 1 つ以上のストリーム接続が pack の配信を保証する場合です。
- ID 250～255 は、どのプロジェクトでも同じです：
  - agent は、これらを他の何にも割り当てません。
  - [番号テーブル](#numbers-tables)はこれらを保持しません。
  - 新しい pack がこれらを移動させることはありません。

  テーブルのエントリがすでにそのような ID を持っている場合、そのエントリは警告とともに新しい ID を受け取ります。`Pulse_` は、プロジェクトにある場合、ID 255 を持ちます。

<a id="udp-connections"></a>
### UDP 接続

Connection に付けた `[UDP(seconds)]` は、UDP がその Connection を運ぶことを意味します。

<a id="every-pack-guaranteed-both-ways"></a>
#### すべての pack を双方向で配信保証する

接続が維持されている間も、各データグラムは他のデータグラムとは無関係に、失われたり、重複したり、順序が入れ替わったりすることがあります。このため、UDP 上では、ジャーナルにない pack が届かないことがあります。

これを防ぐため、`[UDP]` の Connection は両方向で**各** pack を配信保証します。agent は、ホストごとに `Resumable<HOST, PACKS>` を宣言し、そのホストがこの Connection で送信する各 pack をそれに含めます。接続の両ホストが同じ型の場合、そのホスト型に宣言が 1 つ付きます。

配信保証は失われたソケットを修復します。UDP は、失われた各データグラムを同じ方法で修復します：

1. 受信器は、データグラムの番号から欠落を検出します。
2. 受信器は、受け取った最後の位置からの続行を要求します。
3. 送信側は、残りのバイトを自分のジャーナルから再び送信します。

接続が失われた場合も、配信は 1 回だけで、順序どおりです。

保護対象外のスナップショットを含む完全な記述（[UDP で pack を保護対象外にする](#leaving-packs-unguarded-on-udp)）：

```csharp
using org.unirail.Meta;

namespace com.company.game{
    public interface Game{
        class Chat{
            [D(+200)] string text;
        }

        /// <see cref="InCS"/>
        /// <see cref="InJAVA"/>
        struct Client : Host{
            public class Input{
                public uint tick;
                public byte buttons;
            }
            public class PlayerPosition{
                public float x;
                public float y;
            }
        }

        /// <see cref="InCS"/>
        /// <see cref="InJAVA"/>
        struct Server : Host{
            public class Score{
                public uint player;
                public int  points;
            }
            public class Telemetry{
                public float load;
                public uint  players;
            }
        }

        /// スナップショット：次のものが前のものを置き換えるので、失われたものを再送する価値はない。
        interface Volatile : _<(Client.PlayerPosition, Server.Telemetry)>{ }

        [UDP<Volatile>(30 * 60)]                          // UDP 上。セッションはソケットより 30 分長く存続する
        interface GameLink : Connects<Client, Server>{    // ここに Resumable<HOST, PACKS> はない：すべての pack はすでに配信保証付き
            [l____________<(Client.Input, Client.PlayerPosition, Chat)>]
            [____________r<(Server.Score, Server.Telemetry, Chat)>]
            struct Play{ }
        }
    }
}
```

除外がない場合、属性は `[UDP(30 * 60)]` です。

- `seconds` は Connection の `[Resumable(seconds)]` です。つまり、ソケットが失われた後にセッションが続く時間で、最小値は 1 秒です。秒数のない `[UDP]` は、Connection の `[Resumable(seconds)]` を使います。どちらか一方を指定する必要があり、両方を指定する場合は値が等しい必要があります。
- ホストが Connection で送信する各 pack は、除外された pack を除き、送信側のジャーナルにコピーされます。`resumable_megabytes` は送信ホストごとに 100 で、これらのジャーナルのサイズは変更できません。
- 保護対象の各 pack は配信保証付き pack です。このため、[識別情報と取り戻し](#identity-and-reclaim)の規則がそのすべてに適用されます：
  - 自分のコードが接続で送信する前に、その接続を識別する
  - 受信側が必ず `resume` に到達するようにする
- `[UDP<EXCLUDE_PACKS_SET>]` で除外しない限り、ログインの pack も保護対象です。保護対象のログイン pack を送信する側は、接続が開くとすぐに、最初に自分の接続を識別します。
- 両側は、ジャーナルに記録されたストリームについての情報を、pack ではなくデータグラムのヘッダーで交換します。UDP 接続はサービス pack を送信しません。
- 配信保証付き pack の印はヘッダー pack です。各名前は Connection とホストの名前をつなげたものです：`Connection_Host_`（ここでは `GameLink_Client_` と `GameLink_Server_`）。これらはフィールドを持たず、pack 内の領域を使いません。agent は、これらにプロジェクトの最大の pack 番号より大きい番号を付けますが、その番号を[番号テーブル](#numbers-tables)には保持しません。
- 生成された接続はブール定数 `udp_` を持ち、TCP ではなく UDP のランタイムで動作します。
- `[UDP]` の Connection 上の変換チェーン（`[Zstd]`、`[ChaCha20]`、...）は、その上で送信される**各 pack** に適用されます。その結果、失われたデータグラムが、それ以降のすべての pack について圧縮器や暗号を壊すことはありません。TCP 上を含め、`Resumable<HOST, PACKS>` を持つすべての Connection にも同じことが当てはまります（[変換チェーン](#transform-chains)を参照してください）。`[Noise]` は例外です：`[Noise]` は接続に残ってデータグラムを封印し、チェーンの残りの部分が pack に適用されます。

実行時には、各データグラムは 9 バイトのヘッダーで始まります。ストリーム上ではサービス pack が確認応答と位置を運びますが、UDP 上ではこのヘッダーがそれらを運びます。データグラムのトランスポートには FIN がないため、ランタイムは失われたピアをその沈黙によって検出し、`OnReceiveTimeout` を発生させます。`OnReceiveTimeout` が `0` を返すと、TCP 上と同じく、識別済みのセッションは保留されます。

UDP 接続を暗号化するには、2 つのメッセージのパターン（NK、IK、KK）を指定した `[Noise]` を接続に書きます。すべての接続と同じく、鍵は生成された region「The keys of Noise」で指定します（[暗号化と認証](#encryption-and-authentication)）：

```csharp
[UDP(30 * 60), Noise(NoiseAttribute.Pattern.NK)]   // ✓ ハンドシェイクは最初の 2 つのデータグラムに載る
interface GameLink : Connects<Client, Server>{ /* … */ }

[UDP(30 * 60), Noise]                              // ✗ [Noise] 単独は XX：メッセージは 3 つだが、UDP では 2 つ
interface GameLink : Connects<Client, Server>{ /* … */ }
```

次に、各データグラムのペイロードは、ChaCha20-Poly1305 でその場で封印されます：

- 9 バイトのヘッダーは平文のままで、封印は関連データとしてヘッダーを対象に含めます。
- 16 バイトのタグが、封印されたペイロードの後に続きます。

ランタイムは、偽造された、破損した、またはリプレイされたデータグラムを破棄し、接続は続きます。

<details>
<summary>UDP ホストの設定</summary>

C# では、ホストは `Network.UDP.Host` です。Python では、`bind`、`connect`、`reconnect`、`describe`、`close` を持つ `org.unirail.Network.UDP.Host( name, channel, idle_timeout = …, … )` です。

| 設定           | 既定値     | 意味                                                                                                                                                                                                                                                             |
|:---------------|:-----------|:--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `idle_timeout` | 30 000 ms  | この時間何も受信しない場合、ランタイムは `OnReceiveTimeout` を呼び出します。<br>これは、セッションが開くまでの接続の受信タイムアウトです。その後は、接続の `[ReceiveTimeout]` が適用されます（[接続](#connections)）。 |
| `keepalive`    | 15 000 ms  | この時間何も送信しない場合、ランタイムは ping を送信し、NAT バインディングとピアのアイドルタイマーを維持します。<br>セッションが開くと、この値は接続の `[ReceiveTimeout]` の 3 分の 1 になります。 |
| `mtu`          | 1200 バイト | 送信されるデータグラムペイロードの最大サイズ。 |
| `window`       | 256 KiB    | 送信済みで、ピアがまだ確認応答していないジャーナルのバイト数の最大値。<br>`congestion` がオンの場合、送信ウィンドウは `mtu` のデータグラム 10 個分から始まり、この値まで大きくなります。`congestion` がオフの場合、送信ウィンドウは常にこの値です。            |
| `congestion`   | オン       | ペーシング付きの輻輳制御。オフの場合、送信側はウィンドウが許す限り速く送信します。LAN または専用回線の場合にだけオフにします。 |

</details>

<a id="rules-for-udp-connections"></a>
#### UDP 接続の規則

| 規則                                                                                                                                                                                | 守られない場合の agent の動作                                                                                                                                                                                                                                         |
|:------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `[UDP]` は Connection にだけ付け、Actor や状態には付けません。トランスポートは接続全体に適用されます。（C# では struct に付けた属性もコンパイルされますが、agent はそれを拒否します。） | 停止します：「[UDP] on X ...: the transport is chosen for a whole connection. Move it to C.」 |
| `[UDP]` の Connection の中に `Resumable<HOST, PACKS>` を置きません。各 pack はすでに配信保証付きです。 | 停止します（77）：「The connection C ... is [UDP]: every pack on it is guaranteed already, both ways. Remove the Resumable X ...; to leave packs out, list them in [UDP<EXCLUDE_PACKS_SET>].」 |
| 待ち時間を指定します：`[UDP(seconds)]` または `[Resumable(seconds)]`、最小値は 1 秒。両方を指定する場合は、値が等しい必要があります。 | 停止します：「... says [UDP(a)] and [Resumable(b)]: two waits for one session. Keep one of them.」 / 「... is [UDP] without seconds: say how long a session outlives its socket - [UDP(seconds)], at least one second.」 / 「[UDP(0)] on the connection C ... is too short ...」 |
| TypeScript 以外のすべてのランタイムに UDP トランスポートがあります。`[UDP]` の Connection のホストを TypeScript で生成しないでください：ブラウザーは UDP ソケットを開けません。<br>Dart の UDP トランスポートは `dart:io`（`Network.udp.dart`）上にあるため、そのようなホストの Web ビルドはコンパイルされません。 | 停止します：「The connection C ... is [UDP], and its host H is generated in TypeScript: the TypeScript runtime has no UDP transport ... Take [UDP] off the connection, or InTS off the host.」 |
| `[UDP]` の Connection と TCP 接続を同じ `Multiplex<...>` に並べないでください。1 つのポートは UDP ポートか TCP ポートのどちらかで、両方にはなりません。`[UDP]` の接続は専用のマルチプレクサーに入れます（[多重化](#multiplexing)）。 | 停止します：「The multiplexer M ... lists the [UDP] connection C ... and the TCP connection T ...: one port is either UDP or TCP. Put the [UDP] connections into a multiplexer of their own.」 |
| `[UDP]` の Connection 上の `[Noise]` には NK、IK、KK のどれかを指定します。ハンドシェイクは最初の 2 つのデータグラムを使い、XX には 3 つのメッセージが必要です。パターンのない `[Noise]` は XX です。 | 停止します：「The Noise ... on the [UDP] connection C ... takes the pattern XX: over UDP the handshake rides the INITIAL and the ACCEPT, two messages, and XX takes three. Choose NK, IK or KK: [Noise(NoiseAttribute.Pattern.IK)].」 |

<a id="leaving-packs-unguarded-on-udp"></a>
#### UDP で pack を保護対象外にする

一部の pack には、配信保証の価値がありません：テレメトリのサンプル、位置の更新、次のスナップショットが置き換えるスナップショットなどです。これらはジェネリック引数で指定します：`[UDP<EXCLUDE_PACKS_SET>(seconds)]`。これらの pack も、通常どおり両方向に、送信する各ホストから Connection 上を移動します。ただし、これらは**保護対象外**です：ジャーナルにコピーはなく、再送もありません。`GameLink` の例では、`Volatile` が `PlayerPosition` と `Telemetry` を保護対象外にしています。

- `EXCLUDE_PACKS_SET` は、`Resumable<HOST, PACKS>` の `PACKS` と同じ形式です：Pack Set、または pack、Pack Set、スコープ、除外のタプル。
- 保護対象外の pack はジャーナルにありません。データグラムと一緒に失われた場合、その pack は永久に失われ、その損失を報告するものはありません。再送は同じデータグラムの保護対象の pack を取り戻しますが、保護対象外の pack は取り戻しません。接続が失われた場合も、保護対象外の pack は再送されません。
- Connection 上のホストの pack がすべて除外されている場合、そのホストはジャーナルを保持しません。
- 並べた pack を Connection 上で送信するホストがない場合、その pack は何も変えません。これはおそらくセットの誤りなので、agent は警告を表示します：「[UDP<…>] on C ... lists P to exclude, but no host sends it on this connection: nothing to exclude.」
- `seconds` は `[UDP(seconds)]` と同じように働きます。秒数のない `[UDP<EXCLUDE_PACKS_SET>]` は、Connection の `[Resumable(seconds)]` を使います。

> [!NOTE]
> UDP 接続は配信保証と同じ保証を提供しますが、そのコスト（ジャーナルへのコピー）は各 pack に適用されます。TCP では、失われてはならない pack を選択します。UDP では、失われてもよい pack を選択します。

<a id="session-rules-at-a-glance"></a>
### セッションの規則の一覧

| 規則                                  | 詳細                                                                                                                                                                                                                                                                                                                                                                                                                        |
|:--------------------------------------|:------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| セッション                            | 生成された接続オブジェクト、その Actor とその状態、および自分のコードが付加したオブジェクト。ソケットはセッションを運ぶだけです。<br>`[Resumable]` がない場合、セッションとソケットは一緒に終わります。 |
| 失われた接続、または壊れた接続        | ソケットエラー、`0` で応答したタイムアウト、ピアによるクローズ、ディスパッチできないワイヤー ID、または `lost()`。<br>ピアが識別済みで、`resumable_seconds` が 0 より大きい値を返す場合、セッションは保留されます。そうでない場合、セッションは終わります。 |
| 正常なクローズ、`Abort`               | 自分のコードが開始します。どちらも常にセッションを直ちに終わらせます。 |
| `[Resumable(seconds)]`                | Connection 上：そのすべての状態の待ち時間。<br>状態上：Connection の値を上書きします。`[Resumable(0)]` は、その状態での保留をオフにします。`[Resumable]`（状態上だけ）は Connection の値を維持します。<br>配信保証区間が確認応答されていない pack を保持している間は、2 つの値のうち大きい方が適用されます。<br>既定値は `0` です：セッションはソケットと一緒に終わります。<br>これは、Connection を宣言する場所、または接続モディファイアーに書きます。接続モディファイアーは、インポートした Connection の属性を置き換えます。 |
| 生成された待ち時間                    | 接続ごとに 1 つのフィールド。接続上の各 Actor の各状態は、その状態が現在の状態になるときにこのフィールドに書き込みます。<br>`resumable_seconds(connection, event)` は、`ResumableSeconds` 挿入ポイントの region の後でこの値を返します。 |
| 保留中                                | スロット、生成された接続、Actor、状態、自分のオブジェクト、ジャーナルは残ります。ソケットとバッファーは残りません。<br>Actor はイベントを受け取りません。`OnClose` は実行されますが、クローズイベントは差し止められます。 |
| 識別情報                              | 新しいソケットごとに、通常のログイン FSM が動作します。次に、`identify(id)`（0 以外の `int`、セッション ID を返す）または `reclaim(session_id)`（保留中のセッションをこの接続に移し、新しいセッション ID を返す）を呼び出します。<br>再開用の別のプロトコルはありません。 |
| 発信した側                            | その側のセッションは、自身の接続が識別済みの場合にだけ保留されます。同じクライアントを再接続すると、そのクライアントは保留中のセッションを続けます。<br>接続すると、接続自身の Actor の FSM が再開始されます。識別情報が残る場合、ソケットが確立するとすぐに `resume` が発生します。 |
| 合流点                                | `reclaim` の後、保留中のセッションがそのソケットで応答します。セッションが保留されうる各状態は、ピアのログインを完了させる pack を許可する必要があります。<br>そのセッションは、トランスポートの `Internal` を通じて取得します。 |
| `resume(connection)` / `resume(null)` | ピアが識別されたときに、接続ごとに 1 回、両端で発生します。<br>ジャーナルにとっては、続行の許可です。受信器にとっては、自身の位置を伝える合図です。<br>`null`：送信側のジャーナルが失われ、位置が先に進んだので、再同期します。 |
| 送信途中の pack                       | 配信保証付き pack（`Stream`/`File` コンジットを含む）は、ソケットが切断したバイトから続行します。バイトはジャーナルから取り出され、データソースは再び読み取られません。<br>その他の pack は破棄されます。 |
| 受信途中の pack                       | 配信保証付き pack は保持され、止まったバイトから続行します。送信側のジャーナルがそのバイトを保持していない場合、その pack は破棄され、自分のエラーハンドラーに報告されます。<br>その他の pack は破棄されます。 |
| `Resumable<HOST, PACKS>`              | `HOST` がその Connection で送信する `PACKS` の、1 回限りで順序どおりの配信。<br>Connection 本体の中だけ。各 Connection でホストごとに 1 つ。<br>`resumable_megabytes` はジャーナルの最大サイズを設定します（既定値 100、最小値 1、最大値 2048）。<br>Connection には `[Resumable(seconds)]` ≥ 1 が必要です。 |
| 配信保証付きの送信                    | 送信側の接続が識別される前に配信保証付き pack を送信した場合、その pack はジャーナルで待機します。<br>最初の接続でも、配信保証付き pack は、受信側が `resume` で自身の位置を伝えた後にだけ送信側を出ます。<br>ジャーナルがいっぱいになると、送信キューはすべての pack について停止します。 |
| `identify` / `reclaim`                | ピアから届いたトークンには、ログインが証明した識別情報を指定して `reclaim(token, id)` を使います。自分のサーバー自身が保持するトークンには、引数が 1 つの形式を使います。 |
| `[UDP(seconds)]`                      | Connection 上：UDP がその Connection を運びます。<br>両ホストの各 pack が配信保証付きで、送信ホストごとに 100 MB のジャーナルがあります。<br>中に `Resumable<>` は置きません。TypeScript では使えません（Dart では `dart:io` 上だけ）。TCP 接続と同じ `Multiplex<>` には入れません。 |
| `[UDP<EXCLUDE_PACKS_SET>(seconds)]`   | `[UDP(seconds)]` と同じですが、セットの pack は保護対象外で移動します：ジャーナルなし、再送なし。 |
| 期限切れ                              | Actor はクローズイベント（`REMOTE_CLOSE_ABRUPTLY`）を受け取ります。ジャーナルは削除されます。後から来たピアは新しいセッションを開始します。 |
| コスト                                | 保留中のセッションは、ピアが戻るか時間が切れるまで、スロット、オブジェクト、ジャーナルを保持します。配信保証付き pack のコストは、送信ごとのジャーナルへのコピー 1 つと、64 KiB ごとに受信器からの `Confirm_` 1 つです。 |
| 代替手段                              | セッションの状態を pack として記述します。生成されたシリアル化でそれらを保存します（ファイル、データベース）。ピアが戻ったら、それらからセッションを作り直します。作り直せないものだけを保留します。 |

---

<a id="streams"></a>
## ストリーム

*モデル：プロジェクト → ホスト → 接続 → Actor → 状態 → 分岐 → **pack → フィールド → ワイヤー上のバイト**。実行時：自分のデータソース → **ソケットバッファー** → ワイヤー → **ソケットバッファー** → 自分のデータシンク*

ストリームとは、データソースがバイトを作る間に、そのバイトが接続を通っていくフィールド値、または pack 全体です。送信側は、最初にすべてのバイトを集めてから送信するのではありません。

この章では、次のことを説明します：

- 2 つの生バイトのコンジット `Stream` と `File`、そのフレーミングとサイズ上限
- 名前付きコンジット pack
- `Binary`、`File`、`Stream` の選び方
- 型付き pack をストリーミングする方法

ストリームを圧縮または暗号化するには、[変換チェーン](#transform-chains)を参照してください。ストリームのどの部分を中間層が保持するかを決めるには、[trim](#trims) を参照してください。

> [!NOTE]
> 記述の中で、「Stream」という語は 3 つの異なるものを指します。この章では、**フィールド型** `Stream`（およびそれを継承する pack）を指します。trim 属性 `[Stream<To, From>]` はこれとは関係がなく、その属性は [trim](#trims) で説明します。
>
> この章では、さらに 2 つの用語を使います：
>
> - **生のコンジット**は、素の型 `Stream` または `File` で宣言するフィールドです。
> - **名前付きコンジット pack** は、`Stream` または `File` を継承するクラスです。
>
> 「コンジット」という語だけの場合は、この 2 つのどちらかを意味します。

<a id="what-streaming-adds-to-the-pull-based-core"></a>
### ストリーミングがプル型のコアに加えるもの

AdHoc のランタイムはプル型です（[AdHoc のしくみ](#how-adhoc-works)を参照してください）：

- 送信器は、ソケットバッファーに空きがあるときにだけ、生成されたコードにバイトを要求します。
- 受信器は、バイトが届くと、それを生成されたコードに渡します。

ランタイムは、pack を送信する前にその pack をバイト配列に書き込むことはなく、受信した pack をバイト配列に集めることもありません。接続の各方向は、ペイロードのサイズにかかわらず、再利用可能なソケットバッファー 1 つと小さなパーサー状態を保持します。1 ギガバイトを運ぶ `Stream` フィールドも、64 バイトのステータス pack と同じバッファーを使います。

`Stream` のチャンク分割のフレーミングは、このコアに 3 つの特性を加えます：

- **最初に合計サイズを知る必要はありません。** `Stream` は、だれもその長さを知らないうちに送信を開始します。送信側はチャンクを送信し、終端子でストリームを閉じます。
- **フレーミングだけで終わりがわかります。** チャンクの長さがストリームの終わりの位置を示すため、中間層はチャンク分割されたストリームを、そのバイトをデコードせずに転送、保存、再送できます。[仮想接続](#virtual-connections-and-relays)の生成された中継は、この特性を使います。
- **ストリームは早く止めることも、止めないこともできます。** ストリームがいつ終わるかは、データソースが決めます。ストリームは、既知の量のバイトの後でも、データの終わりの前でも終わることができます。自然な合計を持たないライブフィードは、何時間も後に終わることもあります。

<a id="the-streaming-model-at-a-glance"></a>
### ストリーミングモデルの概要

AdHoc のストリーミングの各機能は、同じプル型のコアの上にある 1 つの層です。自分のデータからソケットまで、上から順に層を示します：

![AdHoc のストリーミングの層を上から下に示します。pack のフィールド：ジェネレーターは、ホスト、言語、pack、フィールドごとに、これらを具象または抽象として生成します。上限 S (N) を持つ生の Stream と File のコンジット。変換チェーン：フィールド、pack、または接続のシリアル化されたバイトを包むステージです。trim：1 つのエンドポイントのために、チェーンを 1 つの深さで切断します。接続：Connects 上のチェーンは 1 ホップを包み、仮想接続は対話全体を中継ホスト経由で運びます。最下部：方向ごとに 1 つの再利用可能なソケットバッファー。各層には、それを説明する章の名前が表示されます。](docs/img/dev-15-streaming-layers.ja-JP.svg)

- **pack のフィールド。** ジェネレーターは、これらを具象オブジェクト（`+`）として、または抽象的なイベント駆動のコード（`-`）として生成します。これはホスト、言語、pack、フィールドごとに選択します。[ホスト、言語、生成されたコード](#hosts-languages-generated-code)と、後述の[型付き pack のストリーミング](#streaming-typed-packs)を参照してください。
- **`Stream` と `File` のフィールド。** これらは、自分のデータソースまたはデータシンクとソケットバッファーの間の、生バイトのコンジットです。属性 `[S(N)]` がその上限を設定します。この章でこれらを説明します。
- **変換チェーン**（`[Zstd]`、`[ChaCha20]`、自分のステージ）。チェーンは、フィールド、pack、または接続全体のシリアル化されたバイトを包みます。[変換チェーン](#transform-chains)を参照してください。
- **trim**（`[ToStream<E>]`、`[FromStream<E>]`）。trim は、1 つのエンドポイントのためにチェーンを 1 つの深さで切断し、その側が生のバイトを保持するようにします。[trim](#trims) を参照してください。
- **接続。** 物理的な `Connects<>` 上のチェーンは、1 ホップが運ぶすべてを包みます。`VirtuallyConnects<>` とその生成された中継は、対話全体を中継ホスト経由で運び、中継ホストはそれをデコードしません。[接続](#connections)と[仮想接続と中継](#virtual-connections-and-relays)を参照してください。

ペイロードに応じてしくみを選択します：

| ペイロード                                                                                                   | 使うもの                                                                 | 説明の場所                                                                                        |
|:-------------------------------------------------------------------------------------------------------------|:-------------------------------------------------------------------------|:--------------------------------------------------------------------------------------------------|
| 送信時に長さがわかっているバイト：データベースのセル、シリアル化された値、トークン、ディスク上の BLOB | `File` フィールド、または名前付き `File` pack                            | [生のコンジット](#raw-conduits---stream-and-file)                                                   |
| ちょうど 16 バイト（UUID、MD5、IPv6 アドレス）、または意味を持つ 1 ～ 8 バイト                                   | 16 バイト：`ulong` 2 つに半分ずつ分けた pack<br>1 ～ 8 バイト：プリミティブ型または Value Pack | [バイトの形で選ぶ](#binary-file-or-stream---choosing-by-the-shape-of-the-bytes) |
| 上限のない、ライブの、または中断可能な生のバイト：エンコーダーのフィード、キャプチャ                                       | `Stream` フィールド、または名前付き `Stream` pack                        | [生のコンジット](#raw-conduits---stream-and-file)                                                   |
| 受信側で全体を保持するには大きすぎる型付き pack                                           | そのホスト、言語、pack、またはフィールドの抽象（`-`）実装 | [型付き pack のストリーミング](#streaming-typed-packs)                                                   |
| 中間層が解析せずに保存、再送、転送する必要がある型付き pack                                     | `[ToStream<E>]` / `[FromStream<E>]` / `[Stream<To, From>]` の trim        | [trim](#trims)                                                                                   |
| 中間層がそのまま保存または提供する大きなテキスト：ログ、ドキュメント                                        | `string` フィールド上の同じ trim（切断区間では UTF-8）                 | [trim](#trims)                                                                                   |
| 上記のいずれかを圧縮または暗号化したもの、またはその両方                                                                | 変換チェーン：`[Zstd]`、`[ChaCha20]`、カスタムステージ                 | [変換チェーン](#transform-chains)                                                             |
| 1 つの接続が運ぶすべてを圧縮または暗号化したもの、またはその両方                                               | 接続上で宣言した同じチェーン                               | [変換チェーン](#transform-chains)                                                             |
| 1 つ以上の中継ホストを経由する対話全体                                                    | `VirtuallyConnects<L, R, PATH>` と生成された中継                  | [仮想接続と中継](#virtual-connections-and-relays)                                 |

層は組み合わせて使えます：

- `Stream` フィールドはチェーンを運べます。
- trim は、1 つのエンドポイントのためにチェーンを切断できます。
- 物理的な接続は、そのすべてのトラフィックのためにチェーンを運べます。
- トンネルもチャンク分割されたストリームで、チェーンを端から端まで運びます。

<a id="raw-conduits---stream-and-file"></a>
### 生のコンジット：`Stream` と `File`

生のコンジットとは、`org.unirail.Meta` の型 `Stream` または `File` で宣言するフィールドです。バイトが pack から来ない場合に、生のコンジットを使います。たとえば、バイトはファイルハンドル、データベースの BLOB、エンコーダーの出力、または別のソケットから来ることがあります。

生成されたコードは、値を保持することはありません：

- ランタイムは、送信するとき、自分のデータソースからソケットバッファーに直接読み込みます。
- ランタイムは、受信するとき、ソケットバッファーから自分のデータシンクに直接書き込みます。

どちらの側でも、バイトが全体のサイズの配列に入ることはありません。

```csharp
class Capture {
    public ulong sequence;
    [S(200_000)] Stream feed;       // チャンク分割：送信側はいつでもフィードを終了できる
}

class Attachment {
    public ulong sequence;
    [D(+100)] string name;
    [S(300_000)] File content;      // 長さプレフィックスは 1 つ：バイトはファイルからソケットにパイプで渡される
}
```

どちらのフィールドにも、サイズ上限 `[S(N)]` が必要です。これは[後述](#the-size-cap-of-a-conduit---sn)のセクションで説明します。2 つのフィールドはフレーミング、つまり受信器がバイトの終わりを見つける方法が異なります。

<a id="stream-framing---chunked-and-interruptible"></a>
#### `Stream` のフレーミング：チャンク分割され、中断可能

`Stream` は、チャンクの並びとしてワイヤーに載ります。各チャンクの前には、2 バイトのリトルエンディアンの長さがあります。長さ 0 がストリームを終わらせます：

```
[len][data] [len][data] … [len][data] [0x0000]
```

2 バイトの長さは 65 536 個の値を表せます。そのうち 2 つの値は長さではありません：

| 長さの値            | 意味                                                                                                                                           |
|:--------------------|:--------------------------------------------------------------------------------------------------------------------------------------------------|
| `0x0001` - `0xFFFE` | その数のバイトのチャンクが続きます。1 つのチャンクが運ぶのは最大 `0xFFFE` = 65 534 バイトです。                                                             |
| `0x0000`            | ストリームは正常に終わります。                                                                                                                          |
| `0xFFFF` (`ABORT`)  | ストリームは**無効として**終わります：受信器は、最後の完全な pack の後に受け取ったものを破棄し、そのストリームのバイトはそれ以上届きません。                 |

ソケットバッファーを 1 回処理するごとに、送信器は、バッファーの空き領域と同じ大きさのチャンクを最大 1 つ書き込みます。その結果、チャンクの長さは通常ソケットバッファーとほぼ同じになり、`0xFFFE` は形式上の上限にすぎません。長さ 0 は終端子なので、チャンクが空になることはありません。フレーミングのコストは、チャンクごとに 2 バイトと、終端子の 2 バイトです。

`Stream` は**中断可能**です：データソースが終わりを告げたときに、任意のバイト数の後で終わります。受信側は通常のストリームの終わりを受け取り、送信側が送信したすべてのバイトを保持します。

`ABORT` は異なります。`ABORT` を書き込むのは次の 2 者です（[仮想接続と中継](#virtual-connections-and-relays)を参照してください）：

- 中継：中継が転送している pack のデータソースが、その pack の終わりより前に消えたとき
- トンネルエンドポイント：自分のトンネルを終わらせるとき

pack 内のフィールドのストリームが `ABORT` で終わった場合、その pack は完全ではなく、受信器はそれを壊れた pack として報告します。

<a id="file-framing---one-length-up-front"></a>
#### `File` のフレーミング：先頭に長さが 1 つ

`File` は、varint としてエンコードされた 1 つの合計長としてワイヤーに載ります。その後に、ちょうどその数のバイトが続きます：

```
[varint total][data …]
```

- プレフィックスの幅は、`[S(N)]` の上限ではなく、送信側が送信する**実際の**合計によって決まります。たとえば、上限が 1 GB で 100 バイトのファイルのプレフィックスは 1 バイトです。
- データソースは、最初のバイトが出る前に自分の長さを知っている必要があります。C# では、ランタイムはシーク可能な `System.IO.Stream` から長さ（その `Length`）を取得します。Java では、生成されたメソッドが `SeekableByteChannel`（その `size()`）を返します。次の 2 つの場合、送信は、どのバイトも出る前に送信側で失敗します：
  - データソースの長さが不明（シークできないストリーム）
  - データソースが上限より長い
- プレフィックスが届くと、受信器はペイロードのバイトを読み取る前に合計を自分の上限と比較し、次にちょうどその数のバイトを読み取ります。合計 0 は許可されます：`0x00` の 1 バイトだけで、本体はありません。`File` をデコードせずに転送する当事者も、`File` の終わりの位置を見つけるために、プレフィックスを読み取る必要があります。
- `File` は中断可能では**ありません**。長さがワイヤーに載った後、受信器はちょうどその数のバイトを待ちます。このため、データソースは宣言した長さをちょうど渡す必要があります：多くても少なくてもいけません。

C# で、前述の `Attachment` の `content` フィールドの場合：

```csharp
// ✗ 悪い例：シークできないデータソース。長さが不明で、バイトが出る前に送信が失敗する
protected override Stream _content_(AdHoc.Connection.Transmitter scope) => new GZipStream(File.OpenRead(src), CompressionMode.Decompress);

// ✓ 良い例：シーク可能なデータソース。その Length が送信される合計になる
protected override Stream _content_(AdHoc.Connection.Transmitter scope) => File.OpenRead(src);
```

（ここでは、`Attachment` は具象 pack なので、そのコンジットメソッドは `protected abstract` です。[ジェネレーターがコンジットフィールドに対して生成するもの](#what-the-generator-produces-for-a-conduit-field)を参照してください。）

解凍器、エンコーダー、ソケットの出力のように、長さが最後にしかわからない場合は、フィールドを `Stream` として宣言します。

<a id="chunked-or-length-prefixed---comparing-the-framings"></a>
#### チャンク分割か長さプレフィックスか：フレーミングの比較

![コンジットのフレーミングのバイト配置です。Stream：2 バイトのリトルエンディアンのチャンク長と、その後に続く最大 65 534 バイトのデータ。この組が繰り返され、終端子 0x0000 がストリームを閉じます。もう 1 つの終わり方である 0xFFFF は、ストリームを無効として示します。File：1 つの varint の合計長と、その後に続くちょうどその数のバイト。trim された pack のペイロードは、チャンク分割の Stream の配置を使います。trim された文字列は、UTF-8 のバイトで File の配置を使います。](docs/img/dev-15-conduit-framing.ja-JP.svg)

| ペイロード                 | ワイヤー形式                       | 合計は事前にわかるか  | 中断可能か     |
|:---------------------------|:-----------------------------------|:----------------------|:---------------|
| `Stream`                   | `[len₁][data₁] … [0x0000]`         | いいえ                | はい           |
| `File`                     | `[varint total][data]`             | はい（必須）          | いいえ         |
| trim された pack のペイロード | `Stream` と同じチャンク分割      | いいえ                | いいえ         |
| trim された `string` のペイロード | `[varint total][UTF-8]`（`File` と同じ） | はい           | いいえ         |

チャンク分割のフレーミングでは、両端は合計について取り決めることなく、バイトを一部分ずつ生成し、消費できます。どの当事者（受信器、ストア、中継）も、フレーミングだけでストリームの終わりを見つけられます。コストはチャンクごとに 2 バイトです。

ディスク上のファイルやメモリ内のバッファーでは、合計は簡単にわかり、`File` の 1 つのプレフィックスのほうが小さくなります。

[trim](#trims) も同じ理由でチャンク分割のフレーミングを使います：目に見える境界が必要だからです。それでも trim は、切断点を越えて 1 つの完全なシリアル化された値を送信するので、trim されたペイロードは中断可能ではありません。途中で切れたペイロードは、それをデコードする当事者にとって不完全なオブジェクトです。

ハッシュや署名など、固定サイズの内容には `Binary` 配列を使います。`Binary` 配列には長さプレフィックスがありません（[Binary、File、Stream](#binary-file-or-stream---choosing-by-the-shape-of-the-bytes) を参照してください）。

<a id="what-the-generator-produces-for-a-conduit-field"></a>
#### ジェネレーターがコンジットフィールドに対して生成するもの

コンジットフィールドは、生成されたコードでの pack の形を変えます：

- **すべてのホストで、生成された pack をそのまま使うことはできません。** データソースとデータシンクを渡せるのは自分のコードだけなので、これはどの[実装修飾子](#hosts-languages-generated-code)でも同じです。
  - 具象として構成した pack では、その他のフィールドは具象のままです。pack は抽象クラス（C# では `abstract partial class`、Java では `abstract class`）になり、そのコンジットメソッドは `protected abstract` です。
  - 抽象として構成した pack は、すべての抽象 pack と同じく、インターフェイス（C# では `partial interface`、Java では `interface`）です。

  生成された `demo` は、実装する必要があるメソッドを示します。
- **pack は、フィールドごとに最大 3 つのメソッドを宣言します：**
  1. データソースを返すメソッド。ランタイムは、フィールドを送信するときに、このデータソースから読み取ります。
  2. データシンクを返すメソッド。ランタイムは、フィールドを受信するときに、このデータシンクに書き込みます。
  3. フィールドに送信する値があるかどうかを示すメソッド。

  pack を送信するだけのホストは、1 番目と 3 番目のメソッドを受け取ります。pack を受信するだけのホストは、2 番目のメソッドを受け取ります。C# では、データソースとデータシンクは `System.IO.Stream` です。Java では、`Stream` フィールドはデータソースとして `ReadableByteChannel` を、データシンクとして `WritableByteChannel` を返します。Java では、`File` フィールドはどちらにも `SeekableByteChannel` を返します。
- **コンジットフィールドは常に存在ビットを持ちます。** 「値がある」かどうかを示すメソッドが `false` を返すと、送信器はそのフィールドを送信せず、受信器はデータシンクを要求しません。このため、コンジットフィールドに付けた `?`（`Stream? feed;`）は何も変えません。
- **コンジットはコレクションに入れられません。** 配列の要素、`Map` のキーや値、`Set` の要素にはなれません。コンジットは、独自のフレーミングを持つ、フィールド全体のためのワイヤー形式です。コンジットは通常の pack に入れ、その pack をコレクションで使います：

  ```csharp
  class Gallery { [D(100)] Frame[,] frames; }   // ✗ 配列の要素としてのコンジット

  class Shot    { Frame frame; }                // ✓ コンジットフィールドを 1 つ持つ通常の pack ...
  class Gallery { [D(100)] Shot[,] shots; }     //   ... を、他の pack と同じようにコレクションに入れる
  ```

<details>
<summary>例：AdHocAgent の FileEntry</summary>

ジェネレーターは、AdHoc プロトコルの `FileEntry` pack に対して、次の C# コード（抜粋）を生成します。この pack の `bytes` フィールドは `[S(0x5_000_000)] Stream` です：

```csharp
public partial interface FileEntry : AdHoc.Connection.Receiver.BytesDst, AdHoc.Connection.Transmitter.BytesSrc
{
    public string? _path { get; set; }

    System.IO.Stream _bytes_(AdHoc.Connection.Receiver scope);    // 受信したコンジットが書き込まれるデータシンク
    System.IO.Stream _bytes_(AdHoc.Connection.Transmitter scope); // 送信するコンジットが読み取られるデータソース
    bool __bytes_hasValue(AdHoc.Connection.Transmitter scope);    // false：フィールドは送信されない
    // ... 生成されたシリアル化と逆シリアル化
}
```

AdHocAgent は、このインターフェイスを 3 つのメソッドで実装します。これらのメソッドを使って、AdHocAgent はアップロード時にはプロジェクトの各ファイルをディスクからストリーミングし、ダウンロード時にはディスクへストリーミングします：

```csharp
class Entry(Files owner) : AdHocProtocol.FileEntry {
    public string? _path { get; set; }
    public string src = "";    // 送信専用：バイトを読み取るファイル

    public Stream _bytes_(AdHoc.Connection.Transmitter scope) => File.OpenRead(src);
    public bool __bytes_hasValue(AdHoc.Connection.Transmitter scope) => File.Exists(src);

    public Stream _bytes_(AdHoc.Connection.Receiver scope) {
        var dst = owner.resolve(_path!);
        Directory.CreateDirectory(Path.GetDirectoryName(dst)!);
        return new FileStream(dst, FileMode.Create, FileAccess.Write, FileShare.None);
    }
}
```

</details>

<a id="a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream"></a>
#### 実行時のコンジット：データソース、データシンク、ストリームの終わり

ランタイムは、pack 内のそのフィールドに到達したときにデータソースまたはデータシンクを要求し、その後、バイトをブロック単位で移動します：

- `Read` は、自分のデータソースからソケットバッファーの空き部分にバイトを移動します。
- `Write` は、ソケットバッファーの受信済みの部分から自分のデータシンクにバイトを移動します。

データソースとデータシンクの規則は次のとおりです：

- **`Read` と `Write` は、接続の送信ループと受信ループで実行されます。** `System.IO.Stream` のデータソースの場合、C# のランタイムは 0 を返す `Read` をストリームの終わりとみなします。`Read` にすばやく応答するデータソースを返します：データを待つデータソースは、待っている間、接続全体の送信ループを止めます。
- **`Stream` コンジットが終わると**、ランタイムは、自分が返した `FileStream` を閉じます。その他のすべてのデータソースとデータシンクについては、参照を外すだけです。これを自分で制御するには、ストリームを返す直前に、scope 引数で `scope.OnStreamComplete(hook)` を呼び出します。フックは、送信器または受信器と、フラグを受け取ります：
  - `true`：ストリームは終端子で終わりました。
  - `false`：ストリームは終わりの前に止まりました。この場合、たとえば、一部だけ受信したファイルを削除できます。

  引数のない `scope.OnStreamComplete()` は、ストリームに触れないようランタイムに伝えます（たとえば、引き続き使う `FileStream` の場合）。フックを使うと、前述の `Entry` のデータシンクは、一部だけ受信したファイルを残しません：

  ```csharp
  public Stream _bytes_(AdHoc.Connection.Receiver scope) {
      var dst  = owner.resolve(_path!);
      var file = new FileStream(dst, FileMode.Create, FileAccess.Write, FileShare.None);
      scope.OnStreamComplete((receiver, ended) => { file.Dispose(); if (!ended) File.Delete(dst); });   // 自分のフック：自分で閉じる
      return file;
  }
  ```
- **`File` コンジット**は、確定した全長が通過した後に、データソースとデータシンクを閉じます。
- **コンジットの途中で接続が切れた場合**、結果はそのコンジットを運ぶ pack によって決まります：
  - pack が配信保証付きの場合、受信側は pack とそのデータシンクを保持します。セッションが続く場合、pack はソケットが切断したバイトから続行します。送信側はジャーナルから pack を再送します。ジャーナルは、最初に送信されたときのままのバイトを保持しています。ランタイムは、これらのバイトを自分のデータソースに再び要求しません。
  - pack が配信保証付きでない場合、pack はソケットと一緒に失われます。受信側は、受け取った部分を破棄します。

  [セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) を参照してください。

<a id="pausing-an-endless-stream-for-urgent-packs"></a>
#### 緊急 pack のために終わりのないストリームを一時停止する

接続の送信器は、**一度に 1 つの pack** を書き込みます。`Stream` を運ぶ pack が始まると、キューでその後にあるすべての pack は、そのストリームが終わるまで待ちます。このため、終わりのないフィード（ビデオ、オーディオ、キャプチャ）を 1 つの終わりのない pack にしないでください。フィードは、**セグメント**と呼ぶ `Stream` pack の並びとして送信します。次の手順は、`Stream` がデータソースの告げたときに終わるという事実を利用します：

1. フィードを名前付き `Stream` pack にし、それを繰り返し送信します。`[S(N)]` は 1 つのセグメントの上限です。フィード全体には終わりがありません。
2. 自分のコードに緊急 pack がある場合、`send` でそれをキューに入れます。次に、現在のセグメントを終わらせます：セグメントのデータソースの次の `Read` が 0 を返すようにします。ランタイムは 2 バイトの終端子を書き込み、受信器はセグメントのすべてのバイトを保持します。
3. 送信器は、キューの次の pack、つまり緊急 pack を取り出します。緊急 pack は、データソースがセグメントを終わらせてから、およそソケットバッファー 1 つ分のバイト以内に送出されます。
4. 次のセグメントがフィードを続けます。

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

`VideoSegment` が返すデータソースの C# でのスケッチ（`encoder` は自分のオブジェクト）：

```csharp
class SegmentSource : System.IO.Stream
{
    public volatile bool urgent;   // 自分のコードが Alert をキューに入れた直後に設定する

    public override int Read(byte[] buffer, int offset, int count)
    {
        if (urgent || !encoder.HasData) return 0;      // 0 でこのセグメントが終わる：次に Alert が送出され、新しいセグメントが続ける
        return encoder.ReadFrames(buffer, offset, count); // 準備できたものだけ。ここでは決して待たない
    }
    // ... System.IO.Stream のその他のメンバー
}
```

- **逆方向は決して待ちません。** 受信ループと送信ループは別々です。このため、オペレーターからドローンへの `Land` は、キューでドローンのビデオの後ろで待つことはありません。セグメントと同じ方向に進む pack だけが、セグメントの終わりを待ちます。
- **受信器が続行できる位置でセグメントを終わらせます。** セグメントを一時停止して、同じ pack として続行することはできません。セグメントは終わり、フィードは次のセグメントで続きます。フレームやフレームのグループなど、自分のデコーダーが再開できる境界で切ります。すべてのセグメントをそのような境界で終わらせることもできます。そうすれば、緊急 pack が 1 セグメントより長く待つことはありません。
- **`Read` にエンコーダーを待たせないでください。** データを待つデータソースは、接続全体の送信ループを止めます。エンコーダーに準備できたデータがない場合は、セグメントを終わらせ、エンコーダーにデータができたときに次のセグメントを送信します。
- **フィードをジャーナルに入れないでください。** 送信側は、配信保証付きの各 pack を自分のジャーナルにコピーします。アラートとコマンドは配信保証付きにし（[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) を参照してください）、セグメントは配信保証付きにしません。

<a id="the-size-cap-of-a-conduit---sn"></a>
### コンジットのサイズ上限：`[S(N)]`

`[S(N)]` は、受信側が受け入れるコンジットの最大サイズをバイト単位で宣言します。コンジットは生成されたコードがチェックできないバイトを運ぶため、各コンジットにこの属性が必要です。この上限は、合意した量を超えて送信するピアからエンドポイントや中間層を保護します。`Meta.cs` では `SAttribute(long maxLength)` です。この属性は、フィールド、または `Stream` か `File` を継承するクラスに適用できます。

```csharp
[S(100_000)] File raw;                 // 素の File フィールド：[S] が必要
[S(100_000), ChaCha20] Stream secret;  // 上にチェーンを重ねても上限の代わりにはならない
```

実行時には、両側が上限を適用します：

- **ランタイムが `Stream` を受信するとき**、ランタイムはデータシンクに書き込むバイトを数えます。この数が `N` を超えようとすると、受信は失敗します。
- **ランタイムが `File` を受信するとき**、ランタイムは長さプレフィックスが届いた時点で、宣言された合計長をチェックします。合計長が `N` を超える場合、ランタイムがペイロードのバイトを読む前に受信は失敗します。
- **ランタイムが送信するとき**、次の 2 つの場合に送信側で送信が失敗します：
  - `Stream` のデータソースが `N` バイトを超えるデータを渡す
  - `File` のデータソースの長さが `N` を超える

失敗は例外になります：C# では `InvalidOperationException`、Java では `RuntimeException`、TypeScript では `Error` です。たとえば、「Stream would exceed max size of 100000 bytes.」です。

| 規則 | 詳細 |
|:--|:--|
| すべての素の `Stream` / `File` フィールドに必須 | 直接付けるか、上限を持つ [TYPEDEF](#fields-and-types) を介して付けるか、独自の上限を持つ名前付きコンジット pack でフィールドを型付けする |
| すべての名前付きコンジット pack に必須 | `[S(N)] class Frame : Stream { }` |
| 引数は 1 つで、整数定数 | コンパイル時の定数式。名前付き定数も使用できます（[定数と列挙型](#constants-and-enums)を参照してください）。 |
| `N` は 8 より大きい必要がある | 8 バイトに収まるペイロードは、64 ビットのプリミティブ型 1 つ以下のサイズです。プリミティブ型または `Binary` 配列を使用します。 |
| 名前付きコンジット pack で型付けしたフィールドには付けない | pack がすでに上限を宣言しています。agent は重複を報告し、pack の上限を示します。 |
| コンジットでないフィールドには付けない | プリミティブ型、pack 型、`string` のフィールドには、trim によって方向が決まる場合でも付けません。<br>trim されたフィールドは有界のペイロード（pack、または `[D(+N)]` で上限を付けた文字列）を包み、このペイロード自体が制限になります。 |
| trim はコンジットから上限を外さない | trim を持つ素の `Stream` フィールドも生のコンジットのままであり、`[S(N)]` が必要です。 |
| 変換ステージとは無関係 | 上限はコンジット自体のバイトを数えます。上に重ねたステージは上限に何も影響しません。 |

次の例は、フィールドに対する規則を示します。`Thumb` は[名前付きコンジット pack](#named-conduit-packs) の名前付き `File` pack です：

```csharp
Stream feed;                   // ✗ 上限がない
[S(8)] Stream tiny;            // ✗ N は 8 より大きい必要がある：ulong または [D(8)] Binary[] を使う
[S(64_000)] Thumb cover;       // ✗ Thumb はすでに [S(64_000)] を持つ
[S(1_000)] string note;        // ✗ コンジットではない：string の上限は [D(+1000)] で付ける

[S(200_000)] Stream feed;      // ✓
Thumb cover;                   // ✓ 上限は Thumb から来る
```

次の例は、`TYPEDEF` を介して上限を設定します：

```csharp
class Feed { [S(1_000_000)] Stream TYPEDEF; }   // エイリアスが上限を持つ

class Probe {
    Feed raw;                                   // 上限が 1 000 000 バイトの素の Stream
}
```

`TYPEDEF` は上限を持ちますが、変換チェーンは持ちません。[フィールドと型](#fields-and-types)を参照してください。

<a id="named-conduit-packs"></a>
### 名前付きコンジット pack

`Stream` または `File` を継承するクラスは**名前付きコンジット pack** です。これは再利用できるフレーミング型です。1 つの名前の下に、上限と、追加した場合は変換チェーンを持ちます。

```csharp
[S(150_000)]       class Frame     : Stream { }   // チャンク分割、中断可能、最大 150 000 バイト
[S(150_000), Zstd] class FrameZstd : Stream { }   // 同じもの、圧縮付き
[S(64_000)]        class Thumb     : File   { }   // 長さプレフィックス 1 つ、最大 64 000 バイト

[S(100_000_000)]
class NamedStream : Stream {
    public const string ContentType = "application/octet-stream";   // 生成された pack のメタデータ、ワイヤーには載らない
    public const int    ChunkHintKB = 64;
}

class Album {
    public ulong sequence;
    Thumb     cover;     // 上限 64 000 バイトの File コンジット
    Frame     preview;   // 上限 150 000 バイトの Stream コンジット
    FrameZstd packed;    // 同じもの、pack の [Zstd] チェーン付き
}
```

- **`[S(N)]` は必須です。** 引数はちょうど 1 つで、8 より大きい整数定数です。フィールドの場合と同じ規則です。
- **本体にインスタンスフィールドはありません。** 定数と静的フィールドは使用できます：これらは生成された pack の定数（`NamedStream.ContentType`）になり、ペイロードとしてワイヤーに載ることはありません。インスタンスフィールドはワイヤーに届くことがないため、エラーになります。
- **`Stream` か `File` のどちらかを継承し、両方は継承しません。** 2 つのワイヤー形式には互換性がありません。
- **名前付き `File` pack は変換チェーンも trim も受け付けません。** [コンジット pack のチェーンとフィールドのチェーンの合成](#composing-a-conduit-packs-chain-with-the-fields)を参照してください。
- **分岐で指定すると、送信できる pack になります。** すべての pack と同様にワイヤー ID を持ち、送信器はこれを単独で次の順序で送信します：
  1. ワイヤー ID
  2. これに結び付けられたヘッダー（[pack から pack を組み立てる](#building-packs-from-packs)を参照してください）
  3. フレーミングとバイト

<a id="a-named-conduit-pack-as-a-field-type"></a>
#### フィールド型としての名前付きコンジット pack

AdHocAgent は、名前付きコンジット pack で型付けしたフィールドを、**素の形とまったく同じように**解析します。次の 2 つのフィールドは同じです：

```csharp
[S(1_110_000)] class Report : File { }

class Shipment {
    Report report;                  // 解析結果：  [S(1_110_000)] File report;
}
```

コンジット pack のエイリアスである `TYPEDEF` も同じように動作します。pack が渡すのは、フレーミングの種類、上限、（`Stream` pack の場合は）チェーンだけです：

| このようなフィールドでは | 結果 |
|:--|:--|
| 生成されたメタデータでのフィールド型 | pack ではなく `Stream` または `File`（`t_stream` / `t_file`）：フィールドはサブ pack への参照ではない |
| フィールドの最大長 | pack の `[S(N)]` 上限（バイト単位） |
| ワイヤー上のバイト | フレーミングとバイトだけ：ワイヤー ID はなく、pack に結び付けられたヘッダーもありません。ヘッダーは単独の pack にだけ付き、フィールドには付きません。 |
| 変換チェーンと trim | `Stream` pack から継承し、フィールドが宣言するものと合成します。[コンジット pack のチェーンとフィールドのチェーンの合成](#composing-a-conduit-packs-chain-with-the-fields)と [trim](#trims) を参照してください。<br>`File` pack には引き継ぐものがありません。 |
| フィールドの `[S(N)]` | 拒否される：上限は pack のもの |
| 配列、`Map`、`Set` の要素として | 拒否されます。素の `Stream` / `File` をコレクションに入れられないのとまったく同じです。コンジットを通常の pack で包み、その pack をコレクションに入れます。 |
| `Report? report;` | 素の `File?` / `Stream?` と同様に、`?` は無視される |

名前付きコンジット pack をフィールド型として**だけ**使い、分岐で使わない場合、この pack をサブ pack として参照するものはありません。その結果、生成されたコードにこの pack は含まれません。これは、pack が置き換える素の型と同じです。pack をワイヤー ID とヘッダー付きで単独でも送信するには、分岐で指定します。

<a id="binary-file-or-stream---choosing-by-the-shape-of-the-bytes"></a>
### Binary、File、Stream：バイトの形で選ぶ

メモリ内の `ByteBuffer`、データベースの行、ディスク上のファイルは、どれもチャネルが読み取れるデータソースです。型を決めるのはバイトの場所ではなく、バイトの形とコードパスです：

- `Binary` 配列（[フィールドと型](#fields-and-types)を参照してください）は、**長さが形式の一部である**バイトのためのものです。例として、ハッシュ、署名、固定サイズのタグがあります。
- 長さが値の性質であるバイトは、どこにあっても `File` または `Stream` コンジットに入れます。例として、BLOB、シリアル化されたオブジェクト、トークン、データベース行のセルがあります。

| バイトの内容 | 宣言 | 理由 |
|:--|:--|:--|
| 意味を持つ 1～8 バイト：ポート、カウンター、小さな ID、ポート付きの IPv4 アドレス | プリミティブ型、または [Value Pack](#how-values-become-bytes) | プリミティブ型 1 つ：配列もループもオブジェクトもない |
| ちょうど 16 バイト：UUID、MD5 ダイジェスト、IPv6 アドレス | `ulong` 2 つに半分ずつ分けた pack | ワイヤー上で 16 バイト、各側で 64 ビットの読み取りが 2 回 |
| 形式の一部である固定長：32 バイトのハッシュ、4 バイトのタグ | `[D(N)] Binary[]` | 長さプレフィックスなし：値が配列そのもの |
| フィールドの送信時にわかる可変長：セル、シリアル化された値、トークン、BLOB | `[S(N)] File` | varint の長さ 1 つの後、バイトはソケットバッファーと自分のチャネルの間をブロック単位で移動する |
| 最後までわからない長さ、または途中で打ち切られる可能性がある転送：エンコーダーのフィード、キャプチャ | `[S(N)] Stream` | チャンク分割、中断可能 |
| `Map` のキー、`Set` の要素、配列の要素でなければならないバイト | `Binary[]` または `Binary[,,]` | コンジットはコレクションに入れられません。このようなキーは小さく保ちます。 |

記述がシリアル化されたオブジェクトの型をモデル化していない場合は、そのオブジェクトを `[S(N)] File` に入れます。起こりうる型の集合がわかっている場合は、省略可能な選択肢からなる pack のほうがオブジェクトをよく記述します（[フィールドと型](#fields-and-types)を参照してください）。

**2 つのコードパスのコスト。** `Binary` 配列は**値**です：受信側はこれを丸ごと保持し、そのための配列を割り当てます。そのバイトは 1 バイトずつ移動するわけではありません：

- 具象 pack は、ソケットバッファー内の各一部分を 1 つのブロックとしてコピーします。
- 抽象 pack は、その一部分をバッファーのウィンドウとして受け取ります（[フィールドと型](#fields-and-types)を参照してください）。

コンジットは**チャネル**です。バイトは、ソケットバッファーと自分で実装するオブジェクト（たとえば `ByteBuffer`、ファイル、データベースのページ）の間を移動します。値が丸ごと保持されることはありません。長い `Binary[,,]` は、ほぼ常に形を変えた `File` です。

```csharp
[D(1_000_000)] Binary[,] photo;   // ✗ 値としての BLOB：受信器は写真全体のための配列を割り当てる
[S(1_000_000)] File photo;        // ✓ バイトはソケットバッファーと自分のチャネルの間をブロック単位で移動する
[D(32)] Binary[] sha256;          // ✓ 形式の一部である固定長：プレフィックスなし、チャネルなし
```

コンジットを選択する前に、その 2 つの影響を検討します：

- すべてのホストで、pack にはデータソースとデータシンクを渡す自分のコードが必要です。ジェネレーターは pack を抽象クラスまたはインターフェイスとして生成します。
- フィールドをコレクションに入れることはできません。

この 2 つの影響が、バイトを配列に保持しないことのコストです。固定サイズの `Binary[]` には、どちらのコストもありません。

<a id="worked-example---delivering-an-archive-of-any-size"></a>
### 実例：任意のサイズのアーカイブを配信する

AdHoc プロトコルは、プロジェクトのファイルを任意のサイズのアーカイブとして配信します。これらのファイルは、AdHocAgent がアップロードする記述のソースと、AdHocAgent が受け取る生成されたコードです。アーカイブはエントリのリスト pack 1 つで、各エントリはパスとコンジット 1 つです：

```csharp
/// ファイルアーカイブのワイヤー形式と、それを定義する唯一の場所。
[Zstd]
public class SrcZip : StreamFlowAttribute { }

public class FileEntry {
    [D(+4096)] string path;              // アーカイブ内の '/' 区切りのパス
    [S(0x5_000_000)] Stream bytes;       // ファイルの生の内容、最大 80 MiB、ディスクとソケットの間をパイプで渡す

    public class List {
        [D(0xFFFF)] FileEntry[,] files;  // 最大 65 535 エントリ
    }
}
```

アーカイブを運ぶ pack は、自身のフィールドでチェーンを指定します：

```csharp
public class Result {
    string task;
    [SrcZip] FileEntry.List result;      // 生成されたコード、ワイヤー上で圧縮、両端で型付き
}
```

何千ものファイルを含む `Result` は、1 つのソケットバッファーを通してストリーミングされます：

- ランタイムは、ソケットバッファーに空きがあるときに、各エントリのバイトをディスクからブロック単位で読み取ります。
- `SrcZip` チェーン（`[Zstd]`、[変換チェーン](#transform-chains)を参照してください）は、自身の固定サイズのステージングバッファーを通して、これらのバイトをすぐに圧縮します。
- アーカイブのサイズのバッファーは存在しません：サーバー上にも、AdHocAgent 内にも、その間にもありません。

AdHocAgent は `FileEntry.List` と `FileEntry` を抽象として実装します。ランタイムはエントリを厳密に 1 つずつ順に書き込み、読み取るため、再初期化される `FileEntry` インスタンス 1 つがすべてのエントリを処理します。リストが受信したエントリを自分のコードに渡す時点で、そのエントリはすでにディスクにストリーミングされています。

チェーンが `List` ではなくフィールドにあるのは、複数の pack がこのリストを運ぶためです。各 pack は自身の区間でリストを運び、区間ごとに必要なものが異なります。たとえば、アップロード区間ではチェーンの切断も行うため、サーバーはアーカイブを圧縮したまま保持します（[trim](#trims) を参照してください）。

1 つのチェーンがすべての用途に正しい場合は、それをリスト pack に書きます（`[Zstd] public class List { … }`）。そうすると、リストはどこに行っても圧縮されます。各ファイルの長さを送信前に知っている場合は、`[S(N)] File content;` コンジットが同じ処理を行います。このコンジットは、チャンクの代わりにファイルごとに長さプレフィックスを 1 つ使います。

<a id="streaming-typed-packs"></a>
### 型付き pack のストリーミング

生のコンジットはバイトを移動させるだけで、その内容については何も知りません。ペイロードが型付き pack **である**場合は、2 つの独立したメカニズムがそれをストリーミングします：

- **抽象（`-`）実装**：オブジェクト全体を保持できない受信器のためのものです。ジェネレーターは、任意の pack、または任意の単一フィールドの受信側をイベント駆動にできます：
  - パーサーは、ワイヤーから値が届くと、値ごとに自分のコードを呼び出します。
  - シリアライザーは、ソケットバッファーに空きがあるときに、値ごとに自分のコードに問い合わせます。
  - 完全なオブジェクトが割り当てられることはありません。

  これは、ホスト、言語、pack、フィールドごとに、ホストのドキュメントコメントで選択します。[ホスト、言語、生成されたコード](#hosts-languages-generated-code)を参照してください。そのセクションでは、具象 pack の 1 つのフィールドを抽象にする方法も示しています。
- **trim**：pack の型を知ることができない中間層のためのものです。ストアやブローカーは、型付きペイロードを不透明なバイトとして保持し、解析しません。[trim](#trims) を参照してください。

AdHoc 自身も最初のメカニズムを使っています。コード生成サーバーは、各ユーザーの `Project` 記述 pack を受信します。この pack は、最大 65 535 個の pack とフィールドからなる配列を持ちます。サーバーはこの pack を、ジェネレーターがサーバーの Java コード用に抽象として生成する pack を通して受信します。この例は短縮されています：実際のリストでは 7 つの具象 pack を指定しています。

```csharp
/**
<see cref = 'InJAVA'/> `Server` ホストの次の pack は、完全に実装された形で JAVA で生成されます。
<see cref = 'Result'/>
<see cref = 'Progress'/>
<see cref = 'InJAVA'/>-- 残りの pack は、JAVA で抽象として（実装なしで）生成されます。
*/
struct Server : Host { /* pack */ }
```

その結果、サーバーは任意のサイズのプロジェクトを、メモリ内に構築せずに解析します。ペイロードに構造がない場合は、`Stream` フィールドのほうが抽象フィールドより簡単です。`Stream` フィールドは、値の列ではなくバイトを自分のコードに渡します。

<a id="streaming-rules-at-a-glance"></a>
### ストリーミングの規則の一覧

| 規則 | 詳細 |
|:--|:--|
| `[S(N)]` | 素の `Stream` / `File` フィールド（直接、`TYPEDEF` を介して、または名前付きコンジット pack を介して）と、名前付きコンジット pack に必須。<br>`N > 8`。<br>名前付きコンジット pack で型付けしたフィールドには付けない。コンジットでないフィールド（プリミティブ型、pack 型、`string`。trim の有無を問わない）にも付けない。<br>チェーンとは無関係。<br>受信側と送信側の両方で適用される。 |
| チャンク分割のフレーミング | チャンクごとに 2 バイトのリトルエンディアンの長さ、ペイロードは 1～65 534 バイト。<br>`0x0000` でストリームが終了する。<br>`0xFFFF`（`ABORT`）でストリームが無効として終了する。 |
| `File` のフレーミング | 合計長の varint プレフィックス 1 つ。その幅は実際の合計長に従う。<br>データソースは長さを事前に知っている必要がある。<br>受信器は、ペイロードを読む前に合計長を `[S(N)]` と照合してチェックする。 |
| 中断可能性 | `Stream`：可能。`File`：不可。trim されたペイロード：不可。切り詰められたペイロードは不完全なオブジェクトになるため。 |
| 名前付きコンジット pack | インスタンスフィールドなし（定数と静的メンバーは pack のメタデータ）。<br>`Stream` か `File` のどちらかを継承し、両方は継承しない。<br>フィールド型としては、素の `[S(N)] Stream` / `File` とまったく同じように解析される：ワイヤー ID なし、結び付けられたヘッダーは除去、独自の `[S(N)]` なし、コレクションに入れられない。<br>`Stream` pack のチェーンと trim は継承され、フィールド自身のものと合成される。pack のエントリがワイヤーに近い側になる。 |
| 生成されたコード | コンジットフィールドがあると、その pack はどのホストでも生成されたままでは使用できない（抽象クラス、または pack がもともと抽象の場合はインターフェイス）。<br>自分のコードが、データソース、データシンク、「値があるか」の答えを渡す。<br>フィールドは常に存在ビットを持つため、`?` は無視される。 |
| 接続の喪失または切断 | 配信保証付き pack は、ソケットが切れたバイトから続行し、セッションが続くときにジャーナルから再送されます。ランタイムはデータソースを再び読みません。転送中のその他の pack は失われ、受信側は受け取った部分を破棄します。 |
| チェーンと trim | [変換チェーン](#transform-chains)と [trim](#trims) の要約表を参照してください。 |

---

<a id="transform-chains"></a>
## 変換チェーン

*モデル：プロジェクト → ホスト → **接続** → Actor → 状態 → 分岐 → **pack → フィールド** → ワイヤー上のバイト。実行時：シリアル化されたバイト → **ステージ** → チャンク分割のフレーミング → ソケットバッファー*

変換チェーンは、フィールド、pack、または接続全体のシリアル化されたバイトを、バイトからバイトへの**ステージ**の順序付きリストに通します。ステージは、圧縮、暗号化、または自分で定義する変換です。バイトはワイヤーに届く前にステージを通り、到着した後に逆ステージを通ります。

チェーンは属性として書き、**対象は自身の型を保ちます**。チェーンはシリアル化されたバイト（*葉*）を包みますが、置き換えはしません。ステージを持つデータはすべて、チャンク分割されたストリームのフレーミングでワイヤーに載ります（[ストリーム](#streams)を参照してください）。

この章では、次の内容を扱います：

- ステージとその順序
- チェーンを置ける場所
- コンジット pack のチェーンとフィールドのチェーンの合成方法
- AdHocAgent がチェックする規則
- ステージのパラメーター
- フロー
- 組み込みステージと、それぞれの保証
- 暗号鍵
- カスタムステージ
- 接続上のチェーン

1 つのエンドポイントのためにチェーンを切断し、ストアがバイトをそのまま保持するようにするには、[trim](#trims) を参照してください。

<a id="stages-and-dataflow-order"></a>
### ステージとデータフローの順序

**ステージ**はチェーンの 1 つの要素で、`StreamStageAttribute` から派生する属性クラスです。AdHoc には 4 つの組み込みステージがあります：

- `[Zstd]`：圧縮
- `[ChaCha20]` と `[Envelope]`：事前に設定した鍵による暗号化
- `[Noise]`：ハンドシェイクで取り決めた鍵による暗号化（接続上でのみ）

ステージは、フィールド、pack、接続に適用できます。また、[独自のステージを宣言](#custom-transform-stages)することもできます。

**データフローの順序でステージを書きます：左が葉、右がワイヤーです。**

```csharp
[Zstd, ChaCha20] Order secured;   // 葉 → Zstd → ChaCha20 → ワイヤー：圧縮してから暗号化
```

送信側では、最も左のステージがシリアル化されたバイトを受け取り、最も右のステージが自分の出力をチャンク分割のフレーミングに渡します。受信側では、ランタイムが逆ステージを反対方向に実行するため、最も右のステージの逆処理が最初に実行されます。その結果、両側が同じ `Order` を保持します。

先に圧縮し、その後で暗号化します。圧縮しても暗号文は小さくならないためです。暗号は圧縮器の**右**に置きます。

```csharp
[Zstd, ChaCha20] Order secured;   // ✓ 圧縮してから暗号化
[ChaCha20, Zstd] Order secured;   // ✗ エラー "encrypts before it compresses"：Zstd は暗号文を受け取り、何も得られない
```

![Zstd, ChaCha20 と書いた変換チェーンのデータフローです。送信側では、シリアル化された pack（葉）が左から右へ、Zstd 圧縮器と ChaCha20 暗号を通って流れます。次に、チャンク分割のフレーミング（長さプレフィックス付きのチャンクと 0x0000 終端子）がそれをワイヤーに載せます。受信側では、同じリストを右から左へ進みます：フレーム解除、ChaCha20 の復号、Zstd の解凍を経て、型付き pack に戻ります。3 行目は、名前付き Stream pack で型付けしたフィールドを示します。フィールドのステージは葉に近く、pack から継承したステージはワイヤーに近い側にあります。](docs/img/dev-16-chain-dataflow.ja-JP.svg)

次の宣言は、各種類の対象にチェーンを置きます：

```csharp
[Zstd]                                       // pack：送信のたびに圧縮される
class Archive {
    public ulong         sequence;
    [D(+200_000)] string text;
    [D(65_536)]   byte[] data;
}

class Vault {
    public ulong sequence;
    [Zstd(6), ChaCha20] Order  secured;      // pack 型のフィールド：レベル 6 で圧縮してから暗号化
    [Zstd, D(+100_000)] string notes;        // 単一の文字列：そのバイトが葉
    [S(500_000), Zstd]  Stream packed_feed;  // 素の Stream：コンジットのバイトが葉
}

[Zstd(6)]                                    // 接続：A と B がやり取りするすべて
interface AtoB : Connects<A, B> { /* Actor と状態 */ }
```

AdHoc プロトコル自身も、配信するファイルを圧縮します。プロトコルはチェーンを[フロー](#flows---a-chain-declared-once)として 1 回だけ宣言し、アーカイブを運ぶ各フィールドにそのフローを適用します：

```csharp
[Zstd]
public class SrcZip : StreamFlowAttribute { }

public class Result {
    string task;
    [SrcZip] FileEntry.List result;          // 両端では引き続き FileEntry.List
}
```

<a id="what-the-generator-produces-for-a-chain"></a>
#### ジェネレーターがチェーンに対して生成するもの

自分のコードからはチェーンが見えません。フィールドは自身の型を保ちます：`Result.result` は `FileEntry.List?` プロパティであり、他のフィールドと同じように設定し、読み取ります。ステージは各接続の生成された `Transmitter` と `Receiver` で実行され、設計時のパラメーターは固定値になります。

生成されたコードにある唯一の設定は、チェーンプールのサイズです。この設定には 2 つの挿入ポイントがあり、1 つは `Transmitter` に、もう 1 つは `Receiver` にあります。既定で、各プールは最大 2⁵ = 32 個の予備のチェーンを保持します。

チェーンは次のようにメモリを使います。ホストのリソースを計算するときは、次の事実を使用します：

- チェーンはステージを 1 回だけ割り当て、ランタイムはストリームごとにチェーンを再初期化します。pack ごとに割り当てられるものはありません。
- 隣り合う組み込みステージは、1 つのグループとして実行されます：
  - Java、C#、Rust、C、C++、Python、Swift、`dart:io` 上の Dart は、このグループをネイティブライブラリ `adhoc-crypto` で実行します。これらは、方向ごとにバッファー 1 つにつき 1 回の呼び出しを行い、独自の zstd を持ちません。
  - TypeScript、Go、ブラウザー内の Dart は、同じグループを自身のステージから構成します。

  ワイヤー上のバイトは、すべてのランタイムで同じです。
- `Zstd` または `Envelope` を含むグループは、zstd のコーデックコンテキストを保持し、平文をネイティブライブラリ内のステージングバッファーに保持します。Zstd は一度に最大 128 KiB をステージングします。Envelope は pack 全体だけを封印し、開封するため、pack 全体をステージングします。`ChaCha20` 単独では、コピーなしでその場で暗号化します。TypeScript と Go では、各ステージが最大 64 KiB をバッファリングします。
- 接続の送信器と受信器は、最初に必要になったときにプールからチェーンを取り出し、閉じるまで保持します。セッションが保留されるとその受信器が閉じるため、保留中のセッションは受信器用のチェーンを保持しません。送信器も閉じますが、ジャーナルを保持する側では閉じません。その側は、送信器とそのチェーンを喪失の時点の状態のまま保持します（[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) を参照してください）。

<a id="where-a-chain-may-sit"></a>
### チェーンを置ける場所

| 対象 | チェーンの可否 |
|:--|:--|
| 通常の pack | 可能：pack が単独で送られる場合も、フィールドの値として送られる場合も、送信のたびに圧縮、暗号化、またはその両方が行われる |
| 名前付き `Stream` pack | 可能：これで型付けしたフィールドはチェーンを継承し、自身のチェーンと[合成](#composing-a-conduit-packs-chain-with-the-fields)する |
| 通常の pack で型付けしたフィールド | 可能 |
| 素の `Stream` フィールド、または名前付き `Stream` pack で型付けしたフィールド | 可能。名前付き pack の場合、フィールドのチェーンは pack のチェーンと合成されます。 |
| 単一の `string` フィールド（通常または trim 済み） | 可能。<br>通常：文字列のエンコードが葉になります。<br>trim 済み：切断区間では、文字列の UTF-8 形式が葉になります（[trim](#trims) を参照してください）。 |
| 任意の接続（物理的な `Connects<>` または仮想の `VirtuallyConnects<>`） | 可能。[接続上のチェーン](#chains-on-a-connection)を参照してください。 |
| pack または接続の `Modify<>` モディファイアー | 可能：対象のチェーンを置き換えます。[記述の再利用](#reusing-descriptions)と[接続の Modify<>](#modify-for-connections) を参照してください。 |
| `File` フィールドまたは `File` pack（名前付き `File` pack で型付けしたフィールドを含む） | **不可**：ステージも trim も置けない |
| pack または文字列のコレクションフィールド：配列、`Map`、`Set` | ステージは可能：コレクション全体が **1 つの**ストリームとしてチェーンを通り、その項目は独自のチェーンを持たない（後述）。<br>trim は不可 |
| コレクション内の `string` または pack：項目、`Map` のキーまたは値、`Set` の要素 | コレクションフィールドのチェーンを介してのみ可能。項目は独自のチェーンを持ちません。 |
| プリミティブ型、列挙型、Value Pack のフィールド | **不可**：値はその場で書き込まれるため、ステージのためのフレーミングも、切断のための境界もない |
| プリミティブ型、列挙型、Value Pack のコレクション | **不可**：コレクションを pack に入れ、その pack にチェーンを置く |
| `TYPEDEF` | **通知なしに破棄される**：チェーンをフィールドに書くか、フローに移すか、名前付き `Stream` pack を使う（[フィールドと型](#fields-and-types)を参照してください） |

許可されていない場所にチェーンを書くと、ビルドが停止します。メッセージは理由と解決策を示します：

```
A stream transform chain (or a trim) on field '…' is allowed only on a pack-typed field, a bare Stream field,
a string field, or a collection of packs or strings – not on a File / primitive / value-pack field or a
collection of them. Group the data inside a pack and put the chain on the pack.
```

コレクションフィールドのチェーンは、各項目を個別にではなく、コレクション全体を 1 つのストリームとして圧縮または暗号化します。これには 2 つの利点があります：

- 圧縮器はすべての項目を見て、項目間で繰り返されるものを見つけます。
- ワイヤーは、項目ごとのフレーミングの代わりに、フィールドに 1 つのフレーミングを運びます。

フィールドを持つ pack が、そのストリームの葉です。pack はフィールドの先頭からフィールドをチェーンに書き込み、同じ方法で読み戻します。その結果、フィールドに別の pack は必要ありません。フィールドの制限はコレクションの制限のままです：`[D(…)]` はストリームではなく項目を制限します。

```csharp
class Job {
    [Zstd, D(0xFFFF)] SrcFile[,] files;       // ジョブのすべてのファイルを 1 つの Zstd ストリームで
    [Zstd, D(+60)] Map<string, Entry> index;  // キーと値を 1 つのストリームで
}
```

ストリーム内では、項目は独自のチェーンを持ちません。フィールドのチェーンは、その pack 型の単一フィールドの場合と同様に、項目の pack にあるチェーンを置き換えます（後述）。コレクションフィールドにチェーンがない場合、各項目は、その pack にチェーンがあればそのチェーンを通ります。trim は値を 1 つ引き渡すものなので、AdHocAgent はコレクションフィールドへの trim を拒否します。

AdHocAgent は、Value Pack または列挙型で型付けしたフィールドへのチェーンを拒否します。すべての言語がこのような値をその場で書き込むためです。このエラーには独自のテキストがあり、型を示します。小さな値を圧縮または暗号化するには、それらをほかのデータと一緒に通常の pack に入れ、その pack にチェーンを置きます：

```csharp
class Sample {
    [Zstd]            long   at;       // ✗ プリミティブ型：その場で書き込まれ、包むものがない
    [Zstd]            Status status;   // ✗ 列挙型または Value Pack：型を示すエラーで拒否される
    [Zstd, D(65_536)] byte[] data;     // ✗ プリミティブ型のコレクション
}

[Zstd]
class Sample {                         // ✓ それらを持つ pack にチェーンを置く
    long               at;
    Status             status;
    [D(65_536)] byte[] data;
}
```

（pack が null ビットだけの理由で Value Pack には大きすぎる場合、AdHocAgent は、その pack 型のフィールドへの trim を許可します。ただし、警告を出します：このフィールドは、送信するよりストリーミングするほうがコストが高くなります。[trim](#trims) を参照してください。）

**AdHocAgent は、通常の pack のチェーンと、その pack で型付けしたフィールドのチェーンをマージしません。** pack のチェーンは、その pack がどこに行っても、その pack の既定のチェーンです。その pack で型付けしたフィールドのチェーンは、そのフィールドについて pack のチェーンを置き換えます。チェーンをフィールドにマージするのはコンジット pack だけです。その場合、フィールドが pack のフレーミング*そのもの*だからです（次のセクションを参照してください）。通常の pack も、それで型付けしたフィールドに 1 つだけ渡すものがあります：その trim の区間です（[trim](#trims) を参照してください）。

```csharp
[Zstd] class Order { /* ... */ }

class Vault {
    Order                  plain;    // pack のチェーン：              葉 → Zstd → ワイヤー
    [ChaCha20]       Order secret;   // 代わりにフィールドのチェーン：葉 → ChaCha20 → ワイヤー（Zstd なし）
    [Zstd, ChaCha20] Order both;     // 圧縮を保つには、フィールドにも書く
}
```

<a id="composing-a-conduit-packs-chain-with-the-fields"></a>
### コンジット pack のチェーンとフィールドのチェーンの合成

名前付き `Stream` pack はチェーンを持つことができ、それで型付けしたフィールドはさらにステージを宣言できます。両方が **1 つの**チェーンとして適用されます：

- フィールドのエントリは葉に近い側にあります。
- pack のエントリはワイヤーに近い側にあります。

この順序は 2 つの宣言から導かれます：pack は自分の型がワイヤーに届く方法を定義し、フィールドはその内側に変換を追加します。

```csharp
public class Base64Attribute : StreamStageAttribute { }   // 役割のないカスタムステージ

[S(1_600_000), Zstd] class TelemetryFrame : Stream { }

class Telemetry {
    [Base64] TelemetryFrame frame;   // 葉 → Base64 → Zstd → ワイヤー
}
```

AdHocAgent は合成した結果に対して各チェーン規則をチェックするため、競合には、フィールドの宣言にないステージが含まれることがあります。メッセージは、もう一方のステージが来た場所を示します：

```csharp
class Telemetry {
    [ChaCha20] TelemetryFrame frame;
    // ERROR: The stream chain on …Telemetry.frame encrypts before it compresses: the cipher 'ChaCha20' stands to the
    //        left of the compressor 'Zstd' (inherited from the conduit pack `…TelemetryFrame`).
}
```

継承したエントリは、常にフィールドのエントリの右にあります。合成で必要な順序を作れない場合は、完全な順序を 1 か所に書きます。ステージを pack に移すか、ステージを pack から取り除いてチェーン全体をフィールドに書きます：

```csharp
// ✓ 方法 1：暗号を pack に置き、圧縮器の右にする
[S(1_600_000), Zstd, ChaCha20] class TelemetryFrame : Stream { }
class Telemetry { TelemetryFrame frame; }                    // 葉 → Zstd → ChaCha20 → ワイヤー

// ✓ 方法 2：チェーンのない pack と、フィールド上のチェーン全体
[S(1_600_000)] class TelemetryFrame : Stream { }
class Telemetry { [Zstd, ChaCha20] TelemetryFrame frame; }   // 葉 → Zstd → ChaCha20 → ワイヤー
```

pack 上のフローはそこで展開され、フィールドはそれを丸ごと継承します。pack のエントリにある trim は、pack が与えた位置でフィールドに渡ります。[trim](#trims) を参照してください。

**`File` pack はフィールドに何も渡しません。** ステージも trim も持てないためです。`File` は、確定した合計長を 1 つ持ち、チャンクごとのフレーミングを持たない、長さプレフィックス付きの単一のコンジットです。その結果：

- ステージが使えるフレーミングがない
- 長さを変えるステージには、変更する長さフィールドがない
- 切断には、バイトを引き渡せるチャンク境界がない

`File` pack のステージまたは trim は、それを書いた行でビルドを停止させます：

```csharp
[S(1_110_000), Zstd] class Report : File { }
// ERROR: A transform chain on File pack '…Report' is not allowed – a File is a single length-prefixed conduit with
//        no room for a byte-transform stage, nor a boundary at which a trim could hand bytes over. Inherit `Stream`
//        (chunked), or apply the chain to an ordinary or Stream pack.
```

名前付き `File` pack で型付けしたフィールドは、常に pack の通常のコンジットであり、AdHocAgent はそのフィールドへのチェーンも拒否します。コンジットを変換または切断するには、`Stream` を継承します。

<a id="roles-and-the-rules-of-a-chain"></a>
### 役割とチェーンの規則

ステージの**役割**は、そのステージが派生する基底クラスです。AdHocAgent は役割から、どのステージが圧縮器でどのステージが暗号かを知り、それらの組み合わせ方をチェックします：

```
StreamStageAttribute                     任意のバイト変換、役割なし
├─ StreamCompressionStageAttribute       圧縮の役割        →  ZstdAttribute      [Zstd]
└─ StreamCipherStageAttribute            暗号の役割        →  ChaCha20Attribute  [ChaCha20]
                                                            →  EnvelopeAttribute  [Envelope]
                                                            →  NoiseAttribute     [Noise]
```

新しいアルゴリズムのために、これらの規則を変更する必要はありません。`Lz4` 圧縮器や `AesCtr` 暗号は自分の役割の基底クラスから派生し、AdHocAgent は組み込みステージと同じようにそれをチェックします。trim はステージではありません：trim には役割がなく、これらの制限は trim を数えません（[trim](#trims) を参照してください）。

AdHocAgent は、フローを展開し、継承したエントリを合成した後に、各チェーンをチェックします：

| 規則 | agent の動作 |
|:--|:--|
| チェーンごとに圧縮器と暗号は最大 1 つずつ | 両方のステージと、それぞれの出所を示すエラー |
| 圧縮器は暗号の左にある | エラー：「encrypts before it compresses」。暗号文を圧縮しても何も得られません。 |
| 役割のないステージ（`Base64` ステージなど） | チェーンのどこにでも置ける |
| 各ステージはチェーンごとに最大 1 回 | エラー：重複を削除する |
| 同じ名前を持つ 2 つの異なるステージ型（`a.Foo` と `b.Foo`） | エラー：一方の名前を変更します。名前は生成されたチェーンでステージを識別します。 |
| trim を含むチェーンでは、`ToStream` または `FromStream` という名前のステージは不可 | エラー：これらの名前は trim が使用している |
| パラメーター名はチェーン全体で一意 | エラー：すべてのステージのパラメーターは 1 つのフラットなスコープを共有する |
| 1 つのパラメーター名には、ステージのすべてのコンストラクターで 1 つの型 | エラー：どちらかの名前を変更する |
| `Zstd` のレベル | 1～22 の範囲外ならエラー、12 を超えると警告 |
| 圧縮器の隣の `Envelope` | エラー：Envelope は内部で圧縮します。`[Envelope(zstd: 3)]` と書きます。 |
| 接続上の `Envelope` | エラー：接続のチェーンはその接続のストリームであり、封印する pack がない |
| `Envelope` の `zstd` レベル | 0～22 の範囲外ならエラー（0：圧縮しない）、12 を超えると警告 |
| 接続のチェーン内の trim | エラー。[trim](#trims) を参照してください。 |
| pack またはフィールド上の `[Noise]` | エラー：Noise は `Connects<>` または `VirtuallyConnects<>` のチェーンにだけ置ける |
| 接続のチェーンの最後のステージでない `[Noise]` | エラー：最後に書く（`[..., Noise]`） |
| 1 つのチェーンで `[ChaCha20]` または `[Envelope]` の隣にある `[Noise]` | エラー：暗号が 2 つになります。事前に設定した鍵か、ハンドシェイクで取り決めた鍵のどちらかを使い、両方は使いません。 |
| `[UDP]` 接続上の XX（またはパターンなし）の `[Noise]` | エラー：NK、IK、KK のいずれかを選ぶ |
| バイトのトンネル（pack のない `VirtuallyConnects<>`）上の `[Noise]` | エラー：ハンドシェイクのためのセッションがありません。そこでは `[ChaCha20]` を使います。 |
| `[Noise]` 付きの接続を通る pack またはフィールド上の `[ChaCha20]` | エラー：データが 2 回暗号化されることになる |

パラメーター名の規則は、2 つのステージが同じ名前のパラメーター（たとえば `level`）を宣言する場合に適用されます：

```csharp
public class ShuffleAttribute : StreamStageAttribute { public ShuffleAttribute(int level = 1) { } }

[Shuffle, Zstd] Order o;   // ✗ "has two stages declaring a parameter named 'level'"：どちらかの名前を変更する
```

AdHocAgent は、構築した各チェーンを Information レベルで、データフローの順序で、パラメーターと役割とともに報告します。チェーンが期待どおりに動作しない場合は、まずこのレポートを確認します：

```
stream chain on …Vault.secured (line 12): leaf -> Zstd(level=6)[compression] -> ChaCha20[cipher] -> wire  =>  container #3
```

<a id="stage-parameters---design-time-or-runtime-injected"></a>
### ステージのパラメーター：設計時または実行時挿入

ステージのコンストラクターは、そのステージが必要とするパラメーターを**宣言**します。AdHocAgent はコンストラクターを読み取りますが、実行することはありません。パラメーターは AdHoc の型で宣言します。`byte` ではなく `Binary` を使います。`byte` は Java では符号付き、C# では符号なしで、TypeScript にはないためです。

パラメーターの種類は、型ではなく、**値が与えられるかどうか**で決まります：

| パラメーター | 宣言のしかた | 値の出どころ |
|:--|:--|:--|
| 設計時 | コンストラクターの既定値（`int level = 3`）、またはステージを適用する場所での値（`[Zstd(6)]`） | 記述内で固定され、そのチェーンを使うすべての箇所で同じ |
| 実行時挿入 | 宣言するが、値を与えない（たとえば `Binary[,] key`） | 実行時に、生成されたコードを通じて自分のコードが供給する |

- **値のない宣言済みパラメーターは、型にかかわらず、すべて実行時フックになります。** null 非許容の通常の型で宣言し、値を与えなくてもかまいません。ジェネレーターがそれを null 許容にします。
- **AdHocAgent はすべてのコンストラクターのパラメーターをまとめて読み取ります。** 実行時のバッファーパラメーター（`Binary[,]` の鍵やノンス）は属性の引数にできないため、専用のコンストラクターオーバーロードに置きます。適用する形は短いままで、オーバーロードが形状を宣言します。
- **宣言された各パラメーターは両側に届きます。** 各端で生成されたステージの定数になり、どの定数を使うかはステージの実装が決めます。たとえば、`Zstd` の `level` を使うのはエンコーダーだけです。zstd ストリームは自身を記述するため、デコーダーはレベルを無視します。

```csharp
public class Lz4Attribute : StreamCompressionStageAttribute {
    public Lz4Attribute(int level = 1) { }                    // 設計時：1、または [Lz4(3)]
}

public class AesCtrAttribute : StreamCipherStageAttribute {
    public AesCtrAttribute() { }                              // 適用する形：[AesCtr]
    public AesCtrAttribute(Binary[,] key, Binary[,] iv) { }   // 実行時挿入の key と iv を宣言する
}
```

鍵とノンスは秘密情報です。実行時挿入の形状として宣言します。記述内の値としては決して宣言しないでください。

<a id="flows---a-chain-declared-once"></a>
### フロー：一度だけ宣言するチェーン

**フロー**は名前付きのチェーンです。`StreamFlowAttribute` から派生したクラスで、ステージをデータフロー順にその属性として持ちます。フローは名前で、1 つの属性として適用します。対象の型は変わりません。

```csharp
[Zstd(6), ChaCha20]
public class CipherAndFastCompress : StreamFlowAttribute { }

class Orders {
    [CipherAndFastCompress] Order payload;   // 型は Order のまま：葉 → Zstd(6) → ChaCha20 → ワイヤー
}
```

- **フローは、適用したどの場所でもその場で展開されます**：フィールド、pack、接続、名前付き `Stream` pack。名前付き `Stream` pack では、その pack で型付けしたフィールドが要素を丸ごと継承します。AdHocAgent は展開後の結果に対してチェーンの規則をチェックします。
- **フローに並べるのはステージであり、他のフローではありません。** AdHocAgent はフローの中のフローを展開しないため、内側のフローのステージはチェーンに入りません。ステージを直接並べます。
- **フローには trim を含めることができます。** その場合、フローを使うたびに、trim が指定するエンドポイントに固定されます。これは、フローが 1 つの保存と再生のパイプラインである場合にだけ行います。汎用のチェーンでは、チェーンを適用する場所に trim を書きます。[trim](#trims) を参照してください。
- **フローは形式に名前を付けます。** AdHoc の `SrcZip` のドキュメントコメントには「ファイルアーカイブのワイヤー上の形式であり、それを定義する唯一の場所」とあります。フローを変更すると、それ以前に保存したすべてのアーカイブが一斉にデコードできなくなります。保存したデータを読める状態に保つ必要がある間は、フローを編集しないでください。古いフローの隣に新しいフローを宣言します。

ジェネレーターは同一のチェーンを 1 回だけ生成します。同じ種類の対象に対して、同じパラメーター値で同じステージを使う箇所は、すべて 1 つの生成されたチェーンを共有します。同じチェーンをインラインで 2 回以上書くと、AdHocAgent は Information レベルで、このチェーンにフローとして名前を付けるよう助言します。

<a id="built-in-stages---zstd-chacha20-envelope-and-noise"></a>
### 組み込みステージ：Zstd、ChaCha20、Envelope、Noise

ランタイムライブラリには組み込みステージの完全な実装が含まれているため、コーデックを書く必要はありません。自分のコードからの入力を必要とするのは暗号だけで、必要なのはその鍵です（[暗号の鍵](#keys-of-a-cipher)を参照してください）。

| ステージ | 役割 | 宣言 | 機能 |
|:--|:--|:--|:--|
| `[Zstd]`、`[Zstd(level)]` | 圧縮 | `ZstdAttribute(int level = 3)`<br>フィールド、クラス、インターフェイスに 1 回 | Zstandard 圧縮。<br>`level`：1 から 22、既定値 3（zstd の既定値）。使うのはエンコーダーだけです。<br>`File` には決して使いません。<br>ランタイムに `adhoc-crypto` の zstd がある場合は、それを使います。 |
| `[ChaCha20]` | 暗号 | `ChaCha20Attribute()`。`[ChaCha20]` と書き、パラメーターはなし<br>任意の対象に 1 回 | ChaCha20（RFC 8439）：256 ビットの鍵、96 ビットのノンス、20 ラウンド。<br>ストリーム暗号：キーストリームの XOR（表の後の段落を参照してください）。<br>事前に設定した鍵。鍵はシステムの外で設定し、自分のコードが与えます（[暗号の鍵](#keys-of-a-cipher)を参照してください）。<br>`[Noise]` 付きの接続を通る pack やフィールドには使えません。 |
| `[Envelope]`、`[Envelope(seal, sign, zstd)]` | 暗号 | `EnvelopeAttribute(bool seal = true, bool sign = true, int zstd = 0)`<br>pack またはフィールドに 1 回。接続には決して使いません | pack は 1 人の読み手に向けて封印され（X25519 ペアの後に ChaCha20-Poly1305）、作成者が署名します（Ed25519ph）。<br>バイトは [`Chain.Pack`](#a-pack-sealed-on-its-own) のものです：平文の `[id 4][number 8]`、本文、64 バイトの署名、16 バイトのタグ。<br>`seal: false`：署名のみ。`sign: false`：封印のみ。<br>`zstd: N`：同じステージ内で、最初にレベル N で圧縮します。<br>鍵は自分のコードが設定します（[暗号の鍵](#keys-of-a-cipher)を参照してください）。 |
| `[Noise]`、`[Noise(pattern, …)]` | 暗号 | `NoiseAttribute(params Pattern[] patterns)`<br>`[Noise]`：XX。<br>`[Noise(NoiseAttribute.Pattern.KK)]`：1 つのパターン。<br>`[Noise(NoiseAttribute.Pattern.IK, NoiseAttribute.Pattern.KK)]`：複数のパターン。<br>接続にのみ、そのチェーンの最後のステージとして使います | 両端は [Noise Protocol Framework](https://noiseprotocol.org/noise.html) のハンドシェイクで鍵を取り決めます。<br>接続が運ぶすべてのものを ChaCha20-Poly1305 で封印するため、変更されたレコードは開けません。<br>静的鍵は、生成された region「The keys of Noise」から取得します。<br>[暗号化と認証](#encryption-and-authentication)を参照してください。 |

ChaCha20 は*ストリーム*暗号であり、そのキーストリームの XOR はチャンク単位のステージに適しています。任意のバイト数を扱え、パディングもブロック境界合わせも必要ありません。チャンク、ソケットの充填、一時停止をまたいで処理が続き、両方向で同じ演算です。

圧縮は一部の pack（テキスト、繰り返される数値、長い pack）には効果がありますが、他の pack（鍵、ハッシュ、すでに圧縮されたメディア）には効果がありません。どちらの場合も、Envelope は 1 つのステージのままです：

```csharp
[Envelope(zstd: 3)] class Letter { … }    // ✓ 圧縮し、次に封印と署名を 1 つのステージで行う
[Envelope]          class KeyCard { … }   // ✓ 封印と署名、圧縮なし
[Zstd, Envelope]    class Letter { … }    // ✗ 「an Envelope compresses inside itself」：[Envelope(zstd: 3)] と書く
```

自分のステージは Envelope の前か後に置きます。Envelope の中には決して置きません。

<a id="what-the-built-in-stages-guarantee"></a>
#### 組み込みステージが保証すること

- **`[Zstd]` は可逆です。** 受信側は、送信側の葉が作ったバイトを正確に受け取ります。zstd ストリームはデコーダーが必要とするすべてを運ぶため、受信側に構成は必要ありません。
- **`[ChaCha20]` が与えるのは機密性だけで、完全性も認証もありません。** 鍵がなければ誰もバイトを読めませんが、変更された暗号文は別のバイトに復号され、ステージは何も報告しません。その結果、受信側は変更を検出しません。完全性が必要な場合は、代わりに接続に `[Noise]` を書きます。その ChaCha20-Poly1305 レコードは認証されるためです。

  中継を通るエンドツーエンドの `[ChaCha20]` チェーンでは、中継はペイロードを**読み取る**ことはできません。しかし、ペイロードを**変更する**ことはでき、受信側はその変更を検出しません。仮想接続上の `[Noise]` は両方を防ぎます。
- **`[Noise]` は認証します。** 途中で変更、破棄、再送されたレコードは開けず、接続またはトンネルが終了します。
- **`[Envelope]` は認証します。** 受信側は pack 全体を集めて開いてから、内容を pack に渡します。pack が偽造された場合、切り詰められた場合、別の当事者が署名した場合、または別の読み手に向けて封印されている場合は、pack 全体を破棄します。接続は継続します。
- **同じ（鍵、ノンス）の組で 2 つのストリームを暗号化しないでください。** 同じ鍵でノンスを再び使うと、2 つの平文の XOR が知られてしまいます。pack ごとの形式は、pack ごとに新しいノンスを自動で取ります。物理接続のストリーム上のチェーンでは、自分のコードが与える鍵とノンスは、ストリームごとに新しいものである必要があります。

<a id="when-to-compress-and-at-which-level"></a>
#### いつ、どのレベルで圧縮するか

バイトが**冗長**だとわかっている場所に圧縮器を置きます。たとえば、テキスト、メタデータ、繰り返される識別子、ログです。ペイロードが不透明な pack には圧縮器を置かないでください：blob、鍵、UUID、カウンター、すでに圧縮されたドキュメントです。

チェーンを通る各 pack には、各側でコーデックコンテキスト、フレームヘッダー、フラッシュ、2 回のコーデック呼び出しのコストがかかります。節約できる量はデータによって決まり、不透明なバイトでは何も節約できません。プロトコルのペイロードが不透明な場合は、**接続**上のチェーンのほうが適しています。このチェーンは、データを把握しているデプロイの段階で追加します。このチェーンのコストは、pack ごとではなく、接続ごとに 1 フレームです。

`Zstd` のレベルは、アーカイブ向けではなく、ワイヤー向けに選びます：

| レベル | 用途 |
|:--|:--|
| 1 から 6 | ワイヤー用のレベル。<br>1 から 3 は数百 MB/s で動作し、行のページをすでに約 5 分の 1 に縮めます。<br>`[Zstd]` だけの場合はレベル 3 |
| 7 から 12 | 数倍の CPU 時間で、圧縮率が数パーセント向上 |
| 13 から 22 | 保存されたファイル向けのアーカイブ設定。<br>レベル 20 の圧縮速度は約 10 MB/s なので、256 KiB の応答は送信スレッドを約 25 ms 占有します。<br>12 を超えると agent が警告します |

<a id="short-packs-go-uncompressed"></a>
### 短い pack は圧縮されない

圧縮器は、短いフレームでも各フレームにマイクロ秒単位の時間を使いますが、短い pack はほとんど小さくなりません。このため、AdHocAgent は**長くなりえない pack のチェーンから**圧縮ステージを取り除きます。警告がその pack と上限を示します。他のステージは残ります：そのような pack 上の `[Zstd, ChaCha20]` は `[ChaCha20]` になります。pack のチェーンは 1 つなので、両側は同じチェーンを得ます。

```
The pack …Ping (line 40) is 23 bytes at most: the compression Zstd is taken off it, the rest of its chain stays.
```

<details>
<summary>agent が上限を計算する方法</summary>

上限は、シリアル化された pack の最大長です。AdHocAgent は大きなマージンをとって上限を計算します：

- 各フィールド：宣言された幅に、null ビットと長さの領域を加える
- 文字列：1 文字あたり 3 バイト
- コレクション：宣言された最大長、または[既定](#fields-and-types)の最大長
- 入れ子の pack：その pack 自身の上限

上限のない pack は圧縮を保ちます。次の pack には上限がありません：

- `Stream` または `File` である pack、またはそれを含む pack
- 独自のチェーンを持つフィールド、または trim が切断するフィールドを持つ pack
- 自分自身を含む pack

trim を含むチェーンも圧縮を保ちます。切断点の前後のステージが、切断点で渡すものを定義するためです。

</details>

既定では、1024 バイト以下の pack は圧縮されません。別の長さを設定するには、`_DefaultMaxLengthOf.Uncompressed` を使います。値 `0` では、すべての pack を圧縮します：

```csharp
enum _DefaultMaxLengthOf {
    Uncompressed = 4096,   // 4096 バイトより長くなりえない pack は圧縮しない
}
```

この規則は pack にだけ適用されます。[pack の配信を保証する接続](#per-pack-chains-on-connections-that-guarantee-packs)のチェーンを受け取る pack も含みます。AdHocAgent は、フィールド上のチェーンや、接続がそのストリームで実行するチェーンは変更しません。

<a id="keys-of-a-cipher"></a>
### 暗号の鍵

チェーンの暗号は、次の 2 つの方法のどちらかで鍵を得ます：

- `[ChaCha20]` と `[Envelope]` は、システムの外で**事前に設定した鍵**を使います。両端は接続が開く前に鍵を持ち、自分のコードがその鍵を与えます。
- `[Noise]` は、接続またはトンネルが開くときにネットワークを通じて鍵を**取り決め**、その鍵で自ら暗号化します。

チェーンが使うのは 2 つの方法の一方で、両方を使うことはありません。

| チェーンを置く場所 | 鍵とノンス |
|:--|:--|
| `[ChaCha20]` 付きの pack またはフィールド、または pack の配信を保証する接続（そのチェーンは pack ごとに適用） | **セッション**のキーリング：自分のコードが両側で追加する鍵。<br>各 pack には平文のバイトが 12 バイト追加されます。このバイトは鍵と、その鍵のシーケンス内での位置を示すため、各 pack は単独で復号できます |
| `[ChaCha20]` 付きの物理接続のストリーム | 自分のコードが両端で、ストリームごとに 1 回与える |
| `[ChaCha20]` 付きの仮想接続、または `[Envelope]` 付きの pack | **トンネル**の鍵。既定では、その仮想接続のキーリングとエンベロープです。自分のコードは region「The keys of the chain of the tunnel」で別の鍵を与えることができます。<br>バイトのトンネル `T` は `keys_T` を持ち、その region は `chain_keys_T()` にあります。<br>搬送接続の鍵は決して使いません。パス上の各中継がその鍵を知っているためです |
| `[Envelope]` 付きの pack またはフィールド | エンベロープの鍵：pack の送信または到着の前に、自分のコードが送信器と受信器に設定する `Chain.Pack`（`pair`、`signedBy` または `signerOf`） |
| `[Noise]` 付きの接続 | ハンドシェイクで取り決める。<br>ハンドシェイクの静的鍵は region「The keys of Noise」から取得します（[Noise の鍵](#the-keys-of-noise)を参照してください） |

![暗号の鍵の出どころ。左：事前に設定した鍵は両側で同じです。各側で、鍵は ID とともにセッションのキーリングに入ります。中央：pack レベルの ChaCha20 ステージが暗号化する pack は、暗号文の前に 12 バイトの平文を運びます：鍵 ID とシーケンスです。再接続の後も、ジャーナルから再送された pack は、それを暗号化した鍵を示し、新しい pack は最新の鍵を使います。右：物理接続のストリーム上のチェーンは、自分のコードから鍵とノンスを受け取ります。自分のコードは両端で、ストリームごとに 1 回それらを与えます。](docs/img/dev-16-cipher-keys.ja-JP.svg)

<details>
<summary>各ランタイムでの Envelope の鍵</summary>

| ランタイム | `[Envelope]` の鍵 |
|:--|:--|
| Java、C#、TypeScript、Dart | `connection.transmitter.envelope = new Chain.Pack( ).pair( mySecret, theirPublic, "letters" ).signedBy( signingSecret );` と `connection.receiver.envelope = new Chain.Pack( ).pair( mySecret, theirPublic, "letters" ).signerOf( signingPublic );`（Dart：`Stages.dart` の `Chain_Pack( )`。C#：メソッドは `Pair`、`SignedBy`、`SignerOf`） |
| Go | `c.Transmitter.Envelope = Network.NewChain_Pack( ).Pair( mySecret, theirPublic, "letters" ).SignedBy( signingSecret )`、`c.Receiver.Envelope = … .SignerOf( signingPublic )` |
| Rust | `connection.envelope.transmitter( chain::Pack::new( ).pair( &my_secret, &their_public, "letters" ).signed_by( &signing_secret ) )`、`connection.envelope.receiver( … .signer_of( &signing_public ) )` |
| C++ | `std::shared_ptr<org::unirail::Chain::Pack>` を使った `connection->envelope.transmitter( pack )`、`connection->envelope.receiver( pack )`：`pair( … )`、`signed_by( … )` / `signer_of( … )` |
| Swift | `org.unirail.Chain.Pack( )` を使った `connection.envelope.transmitter( pack )`、`connection.envelope.receiver( pack )`：`pair( … )`、`signed_by( … )` / `signer_of( … )` |
| Python | `conn.envelope_transmitter( TCP.Pack( ).pair( … ).signed_by( … ) )`、`conn.envelope_receiver( TCP.Pack( ).pair( … ).signer_of( … ) )` |
| C | `init`、`pair_with`、`signed_by` / `signer_of` で作った `Chain·Pack` を使う `adhoc·network·Chain·Envelope·transmitter( &conn->envelope, &pack )`、`…·receiver( … )`。pack は接続より長く存続します |

</details>

`[Envelope]` pack のエンベロープに鍵がない場合、ランタイムは送信時または到着時にその pack を止めます。メッセージは「A pack chain with Envelope and no keys of it」で始まります。メッセージの残りの部分は、自分の言語で鍵を設定する呼び出しを示します。

**`[ChaCha20]` は事前に設定した鍵を使います。** 両側は、接続が開く前に同じ鍵を持ちます。鍵は次のいずれかから得ます：

- ホストだけが読むファイル
- 秘密情報のストア
- 2 つの X25519 鍵：`Crypto.pairKey` が各側でそれらから鍵を導出します。

`[ChaCha20]` はハンドシェイクから鍵を受け取りません。両端が事前に鍵を持たず、ネットワークを通じて鍵を取り決める必要がある場合は、代わりに接続に `[Noise]` を書きます（[暗号化と認証](#encryption-and-authentication)）。`[Noise]` は接続が運ぶすべてのものを暗号化します。このため、AdHocAgent は、そのような接続を通る pack やフィールド上の `[ChaCha20]` を拒否します。2 つ目の暗号になるためです。

```csharp
[ChaCha20]        class Salary { long amount; }                         // ✓ 両側が事前に持つ鍵
[Zstd, Noise]     interface Payroll : Connects<Office, Bank> { /* … */ }  // ✓ 接続が開くときに取り決める鍵
[ChaCha20]        class Bonus  { long amount; }                         // ✗ Bonus が Payroll を通る場合：2 回目の暗号化になる
```

**セッションは、自分のコードが追加した各鍵を保持します**。pack は、それを暗号化した鍵を示します。新しい pack は最新の鍵を使い、再接続の後、受信側はジャーナルから再送された pack を、それを暗号化した鍵で復号します。鍵はセッションが終わるまで残ります。受信側が pack の鍵を持っていない場合は、pack 全体を破棄します。これは、受信側がセッションを失った場合に起こります。[Resumable](#sessions-guaranteed-delivery-udp) は、いずれにしてもこの pack を失われたものとして数えます。

**鍵がない場合**、pack の暗号は機能しません。そのような pack を送信すると、ランタイムは例外をスローします。メッセージは「A pack chain with ChaCha20 on a connection without keys: add a key to its Transmitter's and Receiver's keys.」です。これを防ぐには、セッションに鍵を与えます。両側で同じ鍵を、0 以外の ID で使います：

```csharp
AdHoc.Connection.Keyring.Seat(connection, new AdHoc.Connection.Keyring.Key(id, key32, nonce12));   // C#
```

<details>
<summary>他のランタイムでの鍵の呼び出し</summary>

- Java と TypeScript：`Keyring.seat(…)`
- Dart：`Connection_Keyring.seat(…)`
- Go：`Connection.Keyring_Key{Id, Key, Iv}` を使った `Connection.SeatKeys(session, &key)`

Rust、C++、C、Swift では、接続のキーリングに鍵を追加します：

- Rust：`conn.keys().add(Key::new(id, key32, nonce12))`
- C++：`state->keys()->add(Keyring::Key{id, key32, nonce12})`
- C：`adhoc·Keyring·add(keys, adhoc·Key·new(id, key32, nonce12))`
- Swift：`conn.keys().add(Keyring.Key(id, key32, nonce12))`

</details>

<a id="custom-transform-stages"></a>
### カスタム変換ステージ

独自のバイト変換を追加するには、次のいずれかの基底クラスから派生した属性クラスを宣言します：

- `StreamCompressionStageAttribute`：圧縮器の役割を持つステージ用
- `StreamCipherStageAttribute`：暗号の役割を持つステージ用
- `StreamStageAttribute`：役割のないステージ用

クラスのコンストラクターで、ステージが必要とするパラメーターを AdHoc の型で宣言します。次に、組み込みステージと同じように属性を適用します。

```csharp
public class Lz4Attribute : StreamCompressionStageAttribute    // カスタム圧縮器、設計時パラメーター 1 つ
{
    public Lz4Attribute(int level = 1) { }
}

public class AesCtrAttribute : StreamCipherStageAttribute      // カスタム暗号、実行時の key と iv
{
    public AesCtrAttribute() { }
    public AesCtrAttribute(Binary[,] key, Binary[,] iv) { }
}

public class Base64Attribute : StreamStageAttribute { }        // 役割なし：チェーンのどこにでも置ける

class Secured {
    [Lz4(3)]         Order p;   // 設計時：level = 3
    [AesCtr]         Order q;   // key と iv は実行時に供給する
    [Lz4(3), AesCtr] Order r;   // 圧縮し、次に暗号化する
}
```

ジェネレーターは、ステージの型ごとに **1 つ**のファイルを、属性にちなんだ名前（`Lz4.cs`、`Lz4.java`、`Lz4.ts`）で生成します。このステージを使うすべてのチェーンが、このファイルを共有します。このファイルはパススルーで、エンコード変換とデコード変換の挿入ポイントを持ちます：そこに自分のコード、またはライブラリの呼び出しを入れます。コードを再び生成しても、自分のコードは残ります（[デプロイとスマートマージ](#deployment-and-smart-merge)を参照してください）。

カスタムステージはカスタム属性クラスですが、他のカスタム属性クラスと異なり、チェーンを形成し、ワイヤー上のバイトを変更します。ジェネレーターは、ステージ、フロー、trim の属性を、生成された定数として書き出すことはありません（[属性](#attributes)を参照してください）。

<a id="chains-on-a-connection"></a>
### 接続上のチェーン

接続上のチェーンは**トランスポートレベル**で動作します。1 つのフィールドや 1 つの pack ではなく、接続が運ぶすべてのデータをラップします：両方向のすべての pack とすべてのストリームです。

宣言するには、接続インターフェイスに同じ属性リストを書きます。唯一の違いはチェーンのスコープで、これは接続の両端の位置によって決まります：

| 宣言する場所 | チェーンのスコープ | 実行される場所 |
|:--|:--|:--|
| 物理 `Connects<L, R>` | **ホップ**：その 1 本の回線 | `L` と `R`、つまり直接の回線を持つ 2 つのホスト。<br>多数のホップを経由するルートでは、各ホップに独自のチェーンが必要です |
| 仮想 `VirtuallyConnects<L, R, PATH>` | **エンドツーエンド**：トンネル全体 | `L` と `R` のみ。<br>`PATH` 上の各中継は、変換されたバイトを転送し、処理しません |

![チェーンがバイトをラップできる 4 つの場所。フィールドまたは pack 上のチェーンは 1 つの値をラップし、その値を送受信するホストで実行されます。物理 Connects 上のチェーンは、1 つのホップのすべてのデータをラップします。チェーンは各ホストで終わるため、途中のゲートウェイには平文が見えます。VirtuallyConnects 上のチェーンは両端でだけ実行され、パス上の中継は封印されたバイトを転送します。UDP または Resumable による、pack の配信を保証する接続上のチェーンは、各 pack に個別に適用されます。](docs/img/dev-16-chain-scope.ja-JP.svg)

```csharp
public class Base64Attribute : StreamStageAttribute { }

[Base64, Zstd(6), ChaCha20]
interface DirectProducerToConsumerChannel : Connects<XProducer, Consumer> {
    [_____lr_____<(SmallNamedFile, EmptyPayloadStream, Pack1, NestedFramingPack)>]
    struct Direct { }
}
```

`XProducer` と `Consumer` がこの接続で互いに送る各バイトは、カスタムの `Base64` ステージを通ります。次に、チェーンがそれを圧縮して暗号化します。到着時に、チェーンはそれを復元します。チェーンの上にある pack、Actor、状態マシンは、チェーンを意識しません。ストリームのチェーンは各 pack を個別にではなくトランスポートをラップするため、この接続は `File` pack（`SmallNamedFile`）を運ぶことができます。

- **ホップのチェーンは各ホップで終わります。** 回線の反対側の端にあるホストの内部では、バイトは再び平文になります。ホップのチェーンは、1 本の回線を保護するために使います。たとえば、デバイスの無線回線や LAN セグメントです。ホップのチェーンは、中間層をペイロードから遠ざけません。その目的には、ペイロードを必要とする 2 つのホストを両端とする仮想接続にチェーンを置きます。両方の種類を一緒に使うこともできます。中継の場合については、[仮想接続と中継](#virtual-connections-and-relays)を参照してください。
- **チェーンは接続の内容ではなく、接続のトランスポートに適用されます。** このため、Actor と pack を持つ構造化された接続もチェーンを受け取り、本体のない仮想接続（トンネルのみ）も同様です：
  
  ```csharp
  [Zstd(6), ChaCha20] interface DeviceToCloud : VirtuallyConnects<Device, Cloud, Broker> { }   // Broker を通してエンドツーエンドで封印される
  ```
- **通常の規則が適用されます**：
  - 左が葉、右がワイヤーです。
  - チェーンが持てる圧縮器と暗号は、それぞれ最大 1 つです。
  - 接続のチェーンには trim を含められません。

  ストリーム上の暗号は、[暗号の鍵](#keys-of-a-cipher)で説明する鍵を使います。`[Noise]` は最後のステージで、自身の鍵を取り決めます。
- **接続を暗号化するには、`[Noise]` を最後に書きます。** `[Zstd, Noise(NoiseAttribute.Pattern.KK)]` はデータを圧縮し、次に、ハンドシェイクで取り決めた鍵でデータを封印します。[暗号化と認証](#encryption-and-authentication)を参照してください。

<a id="per-pack-chains-on-connections-that-guarantee-packs"></a>
#### pack の配信を保証する接続での pack ごとのチェーン

**pack の配信を保証する接続は、チェーンをストリームではなく各 pack に適用します。** そのような接続は次のとおりです：

- `[UDP]` 接続
- `Resumable<HOST, PACKS>` を持つ各接続（[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) を参照してください）

ステージは、ある pack から次の pack へ状態を保持します。この状態は、次のいずれかのイベントの後に失われます：

- 失われたデータグラム
- ジャーナルからの再送（ジャーナルは、送出時の状態の pack、つまり圧縮・暗号化された pack を保持します）
- 再接続

このため、agent は接続のチェーンを、その接続が運ぶ各 pack に与えます。配信が保証されない pack も含みます。結果は pack にチェーンを書いた場合と同じで、agent はどの pack がチェーンを受け取ったかをログに記録します。

```csharp
[UDP(30 * 60), Zstd(3), ChaCha20]            // GameLink のすべての pack：圧縮し、次に暗号化する。pack ごとに個別に
interface GameLink : Connects<Client, Server> { /* Actor と状態 */ }
```

- **独自のチェーンを持つ pack は、そのチェーンを保ちます。** このチェーンに接続のチェーンのステージがない場合、agent は不足しているステージを示す警告を表示します。
- **接続のチェーンが pack のチェーンになり、pack とともに移動します。** 次の場合はエラーです：
  - pack が、各 pack にチェーンを適用しない接続でも運ばれる。これを修正するには、pack 自体にチェーンを書くか、各接続に専用の pack を与えます。
  - pack が、各 pack にチェーンを適用する 2 つの接続で運ばれ、それらのチェーンが異なる。pack のチェーンは 1 つだけです。

  ```csharp
  [UDP(30 * 60), Zstd, ChaCha20]
  interface GameLink : Connects<Client, Server>  { [l____________<Move>] struct Start { } }   // Move は GameLink のチェーンを受け取る
  interface Replay   : Connects<Server, Archive> { [l____________<Move>] struct Start { } }   // ✗ Move はここでも運ばれるが、
                                                                                            //   ここでは pack ごとにチェーンが適用されない
  ```
- **`File` pack はチェーンを受け取りません**。そのため、このような接続は `File` pack を運べません。`Stream` pack にするか、接続からチェーンを取り除いて pack に書きます。
- **agent は、常に短い pack から圧縮を取り除きます**。[任意の pack](#short-packs-go-uncompressed) の場合と同じです。
- **暗号はセッションの鍵を使い**、各 pack に 12 バイトの平文プレフィックスを付けます（[暗号の鍵](#keys-of-a-cipher)を参照してください）。
- **`[Noise]` は接続に残ります。** ハンドシェイク以降、`[Noise]` はストリームまたは各データグラムを封印し、チェーンの他のステージは pack に移ります。たとえば、`[Resumable(30), Zstd, Noise]` は各 pack を圧縮し、接続を封印します。

<a id="chaining-a-pack-or-a-connection-you-do-not-own"></a>
#### 自分が所有しない pack や接続にチェーンを付ける

別のプロジェクトから来た pack、または編集しないことにした pack にチェーンを付けるには、モディファイアーを使います：

```csharp
[Zstd] class CompressedLog : Modify<ImportedLogEntry> { }
```

これで、pack は送信されるすべての場所にそのチェーンを運びます。agent は、対象での置き換えを、削除した属性セットと設定した属性セットとともに報告します：

```
The attributes of …ImportedLogEntry are replaced by the modifier …CompressedLog (line 31): [] -> [Zstd]
```

モディファイアーの属性は、その対象の属性セット全体を置き換えます。このため、対象が保つ必要のある他のすべての属性を、同じモディファイアーに書きます。チェーンはワイヤー形式の一部なので、古いチェーンで保存したデータは、古いチェーンでしか読めません。[記述の再利用](#reusing-descriptions)を参照してください。

自分が所有しない接続も、同じ方法で、接続モディファイアーを通じてチェーンを受け取ります：

```csharp
[Zstd, ChaCha20] interface SecureLink : Modify<ImportedConnection> { }
```

モディファイアーの属性は、接続の属性セット全体を置き換えます：チェーン、`[Resumable]`、タイムアウトです。接続が保つ必要のあるすべての属性を、モディファイアーに繰り返し書きます（[接続の Modify<>](#modify-for-connections) を参照してください）。接続モディファイアーは、接続が運ぶ pack のチェーンを変更しません。これらの pack にチェーンを与えるには、上に示したように pack モディファイアーを使います。

<a id="transform-chain-rules-at-a-glance"></a>
### 変換チェーンの規則の一覧

| 規則 | 詳細 |
|:--|:--|
| 方向 | データフロー順：左が葉、右がワイヤー。<br>`[Zstd, ChaCha20]` は `leaf → Zstd → ChaCha20 → wire` です：圧縮し、次に暗号化します。<br>圧縮器の左にある暗号はエラーです。 |
| 対象 | 通常の pack、名前付き `Stream` pack、pack 型のフィールド、素の `Stream` フィールド、`string` フィールド、pack または文字列のコレクションフィールド（コレクション全体を 1 つのストリームで）、任意の接続、pack の `Modify<>` モディファイアー。<br>`File` のフィールドや pack、プリミティブ型・列挙型・Value Pack のフィールド、またはそれらのコレクションには決して使えません。<br>`TYPEDEF` 上のチェーンは agent が破棄します。 |
| 役割 | 圧縮器と暗号は、それぞれ最大 1 つ。<br>役割のないステージは任意の位置に置けます。<br>各ステージは 1 回だけ。<br>ステージの名前は一意で、パラメーターの名前はチェーン全体で一意です。 |
| 合成 | 名前付き `Stream` pack で型付けしたフィールドでは、フィールドのステージが葉に近く、pack のステージがワイヤーに近くなります。agent はそれらを 1 つのチェーンとしてチェックします。<br>agent は、通常の pack のチェーンをフィールドのチェーンにマージしません。 |
| パラメーター | 値あり（既定値または適用した値）：設計時パラメーター。<br>値なし：型にかかわらず、実行時に両端で挿入されます。<br>各パラメーターは両側に届きます。 |
| フロー | 1 つの属性で 1 つの名前付きチェーンを適用します。<br>フローはその場で展開され、フローではなくステージを並べます。<br>同一のチェーンは、1 つの生成されたチェーンを共有します。 |
| 短い pack | pack の上限が `_DefaultMaxLengthOf.Uncompressed`（既定値 1024 バイト、0 = 無効）以下の場合、pack は警告とともに圧縮ステージを失います。 |
| 鍵 | `[ChaCha20]`：事前に設定した鍵。pack ごとのチェーンはセッションの鍵を使い、12 バイトの平文プレフィックスを付けます。トンネルのチェーンはトンネルの鍵を使います。<br>`[Envelope]`：エンベロープの鍵。自分のコードが与えます。<br>`[Noise]`：ハンドシェイクで取り決めた鍵。静的鍵は region「The keys of Noise」から取得します。<br>チェーンごとに暗号は 1 つ。<br>`[ChaCha20]` はデータを隠しますが、認証はしません。`[Envelope]` と `[Noise]` は認証します。 |
| 接続の規模 | 物理 `Connects<>` 上のチェーンは、そのホップのすべてのデータをラップします。<br>`VirtuallyConnects<>` 上のチェーンは、中継を通してエンドツーエンドで実行されます。<br>`[UDP]` または `Resumable` の接続上のチェーンは、各 pack に適用されます。 |
| trim | [trim](#trims) の規則を参照してください。 |

---

<a id="trims"></a>
## trim

*モデル：プロジェクト → ホスト → **接続の区間**（1 つの接続で送信するホスト） → pack → **フィールド → 変換チェーン → 切断点** → ワイヤーのバイト*

**trim** は属性です：`[ToStream<E>]`、`[FromStream<E>]`、または `[Stream<To, From>]`。trim は、1 つの区間の一方の側で、ホストがペイロードを型付きオブジェクトとしてではなく、**生のバイト**として保持するようにします。trim を使うと、ホストはペイロードを保存、転送、再生できます。ホストはペイロードを解析せず、再びシリアル化せず、その schema も必要としません。

この章では 4 つの用語を使い、各概念に 1 つの名前を当てます：

| 用語 | 意味 |
|:--|:--|
| **区間** | 1 つの接続の 1 つの方向：送信するホストと、そのホストが送信に使う接続 |
| **エンドポイント** | 区間を指定する宣言：`IfSendingFrom<Host, Connection>` |
| **trim** | 属性（`ToStream`、`FromStream`、`Stream<To, From>`） |
| **切断点** | ペイロードの変換チェーン内での trim の位置。trim が指定する区間では、アンラップはそこで止まります（または始まります） |

<a id="why-a-stored-payload-needs-a-trim"></a>
### 保存されるペイロードに trim が必要な理由

シリアル化された pack は、ワイヤー ID とそれに続くフィールドを順に並べたものです（[値がバイトになるしくみ](#how-values-become-bytes)）。pack の長さを示すヘッダーはないため、pack の終わりを見つけられるのは、各フィールドを読むパーサーだけです。中間のホスト（ブローカー、キャッシュ、アーカイブ）は、解析していない pack を保持、転送、スキップできません。

ペイロード上の[変換チェーン](#transform-chains)は対称なので、2 つ目の問題を加えます。送信側が圧縮・暗号化したものはすべて、受信側が完全に復号・解凍するため、両端は同じオブジェクトを持ちます。これは、ペイロードを**保持**する必要のあるホストには適しません。理由は 2 つあります：

- ホストは各ペイロードを復号・解凍し、後で再びエンコードしますが、その作業の結果を使いません。
- ホストは、使わない鍵と schema を必要とします。

trim は、これらの問題が起こる区間で、両方の問題を解決します：

- trim はペイロードをフレーミングするため、ホストはペイロードを解析せずに、その終わりを見つけられます。文字列には長さのプレフィックスが付き、他のペイロードには、ストリームと同じく、チャンク分割の `[len][data]…[0]` フレーミングが付きます（[ストリーム](#streams)）。
- trim が指定する区間では、選んだチェーンの深さで、ペイロードを不透明なバイトとして渡します。

その他のすべての区間では、フィールドは通常のフィールドのままで、両端に型付きの値があります。

<a id="naming-the-leg-endpoints"></a>
### 区間の指定：エンドポイント

エンドポイントは、ある接続で送信する送信元ホストです：

```csharp
// IfSendingFrom<fromHost, viaConnection>
interface FromCamera   : IfSendingFrom<Camera, CameraToRecorder> { }   // 名前付きエンドポイント
interface FromRecorder : IfSendingFrom<Recorder, RecorderToViewer> { }
```

`fromHost` はホスト（`struct : Host`）である必要があります。`viaConnection` は接続である必要があります：`Connects<L, R>` または `VirtuallyConnects<L, R, PATH>` です。仮想接続も接続であるため、切断点は、物理区間と同じようにトンネルの区間でも発動できます。トンネルの中継がペイロードを見ることはありません（[仮想接続と中継](#virtual-connections-and-relays)）。

多数のエンドポイントをまとめるには、**エンドポイントセット**を宣言します。これは `_<…>` から派生したインターフェイスです。その要素は単独またはタプルで指定するエンドポイントで、各要素は次のいずれかです：

- 素の `IfSendingFrom<…>`
- 名前付きエンドポイント
- 別のエンドポイントセット

要素が pack である `_<…>` は [Pack Set](#pack-sets) です。agent は要素を見て、`_<…>` がエンドポイントセットか Pack Set かを判断します。

trim の引数には 4 つの書き方があり、どの書き方も同じ区間のリストに解決されます：

| 書き方 | 例 |
|:--|:--|
| インラインのエンドポイント | `[ToStream<IfSendingFrom<Camera, CameraToRecorder>>]` |
| 名前付きエンドポイント | `[ToStream<FromCamera>]` と `interface FromCamera : IfSendingFrom<Camera, CameraToRecorder> { }` |
| 名前付きエンドポイントセット | `[ToStream<AnySource>]` と、`interface AnySource : _<(FromCamera, FromRecorder)> { }` または `interface CameraOnly : _<IfSendingFrom<Camera, CameraToRecorder>> { }` |
| 使用箇所でのタプル | `[ToStream<(FromCamera, FromRecorder)>]` |

trim 属性は、型引数に制約を持ちません。C# のタプルは制約を満たせないためです。代わりに agent が引数をチェックし、引数の形式が異なる場合は実行が停止します：

```
The ToStream trim on … names '…', which is not an Endpoint. Expected `IfSendingFrom<Host, Connection>`, an interface declaring one,
a named Endpoint Set, or a tuple of those – e.g. `(FromProducer, FromBackup)`.
```

**エンドポイントは 1 つの区間を指定し、接続の両方向を指定することはありません。** `IfSendingFrom<Camera, CameraToRecorder>` が対象とするのは Camera → Recorder だけです。同じ接続の逆方向の区間 Recorder → Camera には名前がなく、通常の型付きの形式のままです。このため、trim されたフィールドは通常、ホスト上で非対称になります。Recorder はそのフィールドを生のバイトとして受信しますが、同じ pack を Camera に送り返すときは、そのフィールドを型付きで送信します。

**同じ型の 2 つのホスト。** `interface Mesh : Connects<Node, Node>` では、`Node` は両方の区間で送信します（[接続](#connections)）：

- 呼び出し元として（左、発信した側）
- 受け入れ側として（右）

`IfSendingFrom<Node, Mesh>` は**両方**の区間を指定します。agent はそれらを 2 つのエンドポイントとして記録します：`Node_via_Mesh`（左）と `Node_via_Mesh_R`（右）。一方だけを指定する引数の書き方はありません。

**エンドポイントは発動できる必要があります。** 各エンドポイントのホストは、その接続の参加者である必要があります。要素がこの規則に違反する場合、agent はその要素をスキップして警告を表示します。使えるエンドポイントが 1 つも残らない場合は、実行が停止します。決して起こらない切断点は、黙って何もしない処理ではなく、エラーだからです：

```
WARN   The ToStream trim on … (line …) names IfSendingFrom<Viewer, CameraToRecorder>, but Viewer is not a participant of
       CameraToRecorder; that endpoint is skipped.
ERROR  The ToStream trim on … (line …) resolves to no usable endpoint, so the cut could never happen. Name an endpoint whose host
       actually participates in its connection.
```

<a id="the-three-trims-and-who-holds-what"></a>
### 3 つの trim と、各側が保持するもの

| trim | 指定したエンドポイントが送信するとき… |
|:--|:--|
| `[ToStream<E>]` | **送信側**は型付きの値をシリアル化します。**受信側**は切断点でアンラップを止め、生のバイトを受け取ります。 |
| `[FromStream<E>]` | **送信側**は切断点で生のバイトを供給します（ストレージから、別のソケットから）。**受信側**は再び型付きの値を作ります。 |
| `[Stream<To, From>]` | チェーンの **1 つ**の位置で、`To` の区間では `ToStream`、`From` の区間では `FromStream`。 |

3 つの trim の宣言は `[AttributeUsage(Field | Class, AllowMultiple = false)]` なので、trim はフィールドまたは pack に書きます。

`E = IfSendingFrom<HostA, ConnectionAB>` の場合、各区間が保持するものは次のとおりです：

| 宣言 | `E` が指定する区間：送信側が保持 | 受信側が保持 | その他のすべての区間 |
|:--|:--|:--|:--|
| `MyPack p;` | `MyPack` | `MyPack` | 両端で `MyPack` |
| `[ToStream<E>] MyPack p;` | `MyPack` | 生のバイト | 両端で `MyPack` |
| `[FromStream<E>] MyPack p;` | 生のバイト | `MyPack` | 両端で `MyPack` |
| `[Stream<E, E2>] MyPack p;` | `MyPack`（区間 `E`）、生のバイト（区間 `E2`） | 生のバイト（区間 `E`）、`MyPack`（区間 `E2`） | 両端で `MyPack` |

![2 つの接続、Camera から Recorder と Recorder から Viewer。それぞれに 2 つの区間があります。IfSendingFrom Camera, CameraToRecorder は 1 つの区間を指定し、その区間では Camera が型付きの Snapshot を、Recorder が生のバイトを保持します（ToStream）。IfSendingFrom Recorder, RecorderToViewer は 1 つの区間を指定し、その区間では Recorder が生のバイトを、Viewer が型付きの Snapshot を保持します（FromStream）。逆方向の区間はどちらも、両端で型付きの Snapshot を運びます。ワイヤー上のバイトは、すべての区間で同じです。](docs/img/dev-17-trim-legs.ja-JP.svg)

**ワイヤーはすべての区間で同じです。** pack のペイロードの場合、trim が変更するのは各区間の生成されたコードであり、ワイヤー形式ではありません。`[ToStream<E>] MyPack p;` のバイトは、指定した区間でも、他のすべての区間でも同じです。trim が変更するのは、どちらの側がバイトからオブジェクトを作るか、つまりどちらの側がペイロードの schema を必要とするかだけです。唯一の例外は trim された `string` です：切断点のある区間では、そのエンコードが変わります（[trim された文字列](#trimmed-strings)を参照してください）。

ジェネレーターは、ホストがオブジェクトを作る場所でだけ、そのホストにペイロードの型を与えます。生のバイトを保持する側では、フィールドはペイロード型のコードを持ち込みません。ただし、ホストの別の部分がその型を使う場合、ホストはその型を得ます。

**trim されたペイロードは中断できません。** 1 つの完全なシリアル化された値が切断点を通ります。途中で切れた値は、後でそれをデコードするホストに、壊れたオブジェクトを与えることになります。

**trim はチェーンから独立しています。** 同じ宣言上のステージは、**すべて**の区間で実行されます。trim が決めるのは、指定した区間でアンラップが止まる場所だけです（[選んだ深さでチェーンを切断する](#cutting-a-chain-at-a-chosen-depth)）。

<a id="writing-a-trim-on-a-field-or-on-a-pack"></a>
### フィールドまたは pack に trim を書く

**フィールド**に書いた trim は、そのフィールドに適用されます：

```csharp
public class RecordSnapshot {
    [ToStream<FromCamera>] public Snapshot snapshot;   // FromCamera が指定しない各区間では Snapshot のまま
}
```

**pack** に書いた切断点は型とともに移動し、その pack が使われる各場所に適用されます：

- この pack 型の各フィールド
- 単独で送信するときのその pack
- このプロジェクト、およびこれをインポートする各プロジェクト

ペイロードを単独で送信することがなく、切断点を担える単一のフィールドもない場合は、trim を pack に書きます。これは、多くのフィールドがこの型を持つ場合や、フィールドが自分の所有していない pack の中にある場合です：

```csharp
[Zstd, ToStream<FromRouter>]        // FromRouter : IfSendingFrom<Router, RouterToLogger>
public class LogEntry {
    long   at;
    string note;
}

public class ToLogger   { string tag; LogEntry entry; }   // RouterToLogger に列挙されている
public class ToConsumer { string tag; LogEntry entry; }   // RouterToConsumer に列挙されている
```

**決めるのは型ではなく区間です。** agent は、pack レベルの切断点をその pack 型の各フィールドに記録し、次に各フィールドを 1 区間ずつ調べます：

- `ToLogger.entry` は、圧縮されたままの生のバイトとして Router から Logger へ送られます。
- `ToConsumer.entry` は、`RouterToConsumer` の両方の区間の両端で型付きの `LogEntry` であり、通常どおり圧縮と解凍が行われます。同じホストが同じペイロードをそこへ送信しますが、切断点が指定するのは Router ではなく Logger の区間です。

1 つの型が、要件の異なる多くの区間を通る場合は、その型に trim を置かないでください。その型を運ぶ各フィールドに trim を書きます。AdHoc プロトコルは、ファイルアーカイブでこれを行っています。`FileEntry.List` はチェーンも trim も持たず、これを運ぶ各 pack が、自身のフィールドで、その区間に必要なものを示します。

<details>
<summary>trim を置ける場所</summary>

agent は、[ステージ](#transform-chains)と同じフィールドと pack で trim を受け入れます。どちらも同じリストの要素だからです。唯一の例外は接続です。接続はチェーンを持てますが、trim は決して持てません。

| 対象 | trim を使えるか |
|:--|:--|
| pack 型のフィールド | はい |
| 素の `Stream` フィールド、名前付き `Stream` pack 型のフィールド | はい（[名前付き Stream pack の trim](#trims-on-named-stream-packs)） |
| 単一の `string` フィールド | はい（[trim された文字列](#trimmed-strings)） |
| `File` pack 以外の任意の pack | はい |
| `File` フィールドまたは `File` pack | いいえ。1 つの長さプレフィックスがすべてのデータの前に来るため、切断点がバイトを引き渡せるチャンク境界がありません。<br>`File` のペイロードは、両端で生のバイトでもあります |
| プリミティブ型、列挙型、Value Pack 型のフィールド | いいえ。各言語がその場に書き込みます。ステージのためのフレーミングも、切断点のための境界もありません |
| 配列、リスト、`Map`、`Set`、およびその中の文字列 | いいえ。データを pack に入れ、その pack を trim します |
| 物理接続または仮想接続 | いいえ。下記を参照してください |
| `TYPEDEF` | agent は trim を破棄し、メッセージを表示しません。[trim の落とし穴](#trim-pitfalls)を参照してください |

</details>

**接続には決して書きません。** `Connects<>` または `VirtuallyConnects<>` のチェーンは、その接続が運ぶすべてのデータをラップします。接続上で、オブジェクトではなく生のバイトを保持するエンドポイントは中継です。接続インターフェイスでは、trim はコンパイルされません。3 つの trim 属性の宣言が、フィールドとクラスにしか適用を許さないためです。ただし、trim を含む[フロー](#trims-inside-flows)を接続に適用することはできます。その場合、agent は実行を停止します：

```
The chain on connection '…' carries a trim. A trim cuts the chain of one field or one pack; a connection chain wraps everything the link
carries, where an endpoint holding raw bytes is simply a relay. Move the trim onto the pack (or field) whose payload the endpoint should keep opaque.
```

<a id="what-the-generator-produces-on-a-cut-leg"></a>
### 切断区間でジェネレーターが生成するもの

ジェネレーターは、切断区間の型付きの側を、他のフィールドと同じように生成します。生のバイトを保持する側には、`Stream` コンジットフィールド（[ストリーム](#streams)）と同じコード、つまりフィールドと同じ名前のメソッドが生成されます。このメソッドは、対象の接続の `Transmitter` または `Receiver`（`scope`）を受け取り、バイトのデータソースまたはデータシンクを返します。データシンクはバイトが届いたときにそれを受け取り、データソースはソケットがデータを送信するときに読み取られます。その結果、どちらの側もペイロード全体をメモリに保持しません。

`FromStream` エンドポイントで**送信する**ホストでは、pack は抽象クラスになり、バイトは自分で渡します。[下の実例](#worked-example---a-schema-blind-recorder)の Recorder は、自分の `ReplaySnapshot` pack で `[FromStream<IfSendingFrom<Recorder, RecorderToViewer>>] public Snapshot snapshot;` を宣言しています。次は、ジェネレーターがその送信側のために生成する C# コードです：

```csharp
public abstract partial class ReplaySnapshot : AdHoc.Connection.Transmitter.BytesSrc
{
    protected abstract System.IO.Stream snapshot_(AdHoc.Connection.Transmitter scope);   // 1 つの Snapshot の保存済みバイト
    protected abstract bool _snapshot_hasValue(AdHoc.Connection.Transmitter scope);       // false：フィールドは null
    …
}
```

`ToStream` エンドポイントで**受信する**ホストでは、データシンクを自分で渡します。例として、AdHoc プロトコルのフィールド `Project.source` があります：`[SrcZip, ToStream<IfSendingFrom<Agent, Communication>>] FileEntry.List source;`。Server は自分の pack をインターフェイスとして実装し、次はジェネレーターが Server のために生成する Java コードです：

```java
public interface Agent_Project extends AdHoc.Connection.Receiver.BytesDst, … {
    // 圧縮されたアーカイブの行き先：Server はこれを保存し、決して解析しない
    java.nio.channels.WritableByteChannel _source_(AdHoc.Connection.Receiver scope);
    …
}
```

Java では、データソースは `ReadableByteChannel`、データシンクは `WritableByteChannel` です。C# では、どちらも `System.IO.Stream` です。

<a id="one-wire-form-per-host-and-direction"></a>
#### ホストと方向ごとに 1 つのワイヤー形式

pack は各ホストに 1 つのシリアライザーと 1 つのパーサーを持ち、そのホストのすべての接続がそれらを使います。しかし、trim が指定するのは区間であり、区間はより小さな単位です。ホストが、trim されたフィールドを自分へ運ぶすべての区間で同じ形式で受け取るなら、競合はありません。

同じホストの同じ方向で、フィールドがある接続では切断され、別の接続では通常のままである場合に、競合が起こります。ジェネレーターは 1 つの形式しか生成できないため、もう一方の区間は誤ったバイトを読み書きし、それを示すメッセージも出ません。このため、agent はそのような記述を拒否し、各競合を区間ごとに示します：

```
The protocol description is refused: 1 trimmed field of 1 pack would need TWO different wire forms on the same host ( 1 conflict ).
```

最後に、レポートは pack ごとに 3 つの修正方法を、自分の pack と区間の名前を使って示します：

1. trim される場所でだけ pack を送信します。通常の区間でこの pack を列挙しているセットから、pack を削除します。
2. 区間ごとに専用の搬送 pack を使います。trim される区間には、trim 付きの pack を 1 つ使います。その他の区間には、trim なしのコピーを使います。
3. フィールドをホストへ運ぶすべての区間で、フィールドを trim します。エンドポイントセットにエンドポイントを追加します。

たとえば、`Recorder` は `Camera` と `Phone` から `RecordSnapshot` を受信しますが、切断点が指定するのは Camera の区間だけです：

```csharp
interface FromCamera : IfSendingFrom<Camera, CameraToRecorder> { }
interface FromPhone  : IfSendingFrom<Phone,  PhoneToRecorder>  { }

// ✗ RecordSnapshot は両方の接続に列挙されている：Recorder は Camera からは生のバイトを、
//   Phone からは型付きの Snapshot を受け取ることになる。1 つのホスト、1 つの方向で、1 つのフィールドに 2 つのワイヤー形式
public class RecordSnapshot { [ToStream<FromCamera>] public Snapshot snapshot; }

// ✓ 修正 3：Recorder は両方の区間で生のバイトを受け取る
public class RecordSnapshot { [ToStream<(FromCamera, FromPhone)>] public Snapshot snapshot; }
```

ここでは、修正 2 がもう 1 つの可能な修正です。`PhoneToRecorder` には、trim なしの pack のコピーを列挙します。

文字列でないペイロードでは、競合が起こり得るのは生のバイトを保持する側だけです。この側は、`ToStream` の受信側、または `FromStream` の送信側です。`string` は切断区間の**両**端で形式が変わるため、その各切断点は送信側と受信側の両方に数えられます。

保存と再生のペアは、**異なる**送信ホストを指定する 2 つのエンドポイントを持つことができ、そのようなペアはそれだけでは競合を起こしません。**ストア**、つまりペアの中間にあるホストは、一方の区間では受信側、もう一方の区間では送信側です。

<a id="trimmed-strings"></a>
### trim された文字列

trim されるペイロードは `string` でもかまいません。区間ごとの非対称性は同じですが、テキストでは 2 つの点が変わります：

- **フレーミング。** 完全な文字列はメモリ上にあるため、最初のバイトが送られる前に長さがわかっています。切断区間では、文字列は `File` フレーミングで送られます。つまり、varint の合計長、次にバイトです。生の側はペイロードの最初のバイトより前に合計長を受け取るため、大きすぎる文字列をすぐに拒否できます。`File` フレーミングのすべてのペイロードと同様に、転送を中断することはできません。
- **エンコーディング。** pack の内部では、両端が生成されたコードであるため、文字列は varint でエンコードされた文字として送られます。切断区間では、生の側が AdHoc のコードではないコードに文字列を渡すため、文字列は両端で **UTF-8** として送られます。たとえば、ストアは文字列を `.txt` ファイルとして保存でき、ジェネレーターからのソーステキストは届いた順にディスクへ書き込めます。

| 宣言 | `E` が指定する区間：送信側が保持するもの | その区間のワイヤー | 受信側が保持するもの | その他の各区間 |
|:--|:--|:--|:--|:--|
| `[ToStream<E>] string s;` | `string` | `[totalLen][UTF-8]` | 生の UTF-8、合計長は事前にわかる | 通常の文字列 |
| `[FromStream<E>] string s;` | 生の UTF-8 | `[totalLen][UTF-8]` | デコードされた `string` | 通常の文字列 |
| `[Stream<E, E2>] string s;` | 区間ごとに上記のとおり | `[totalLen][UTF-8]` | 区間ごとに上記のとおり | 通常の文字列 |

```csharp
public class RecordSubtitles {   // Camera → Recorder：ストアは、デコードしない UTF-8 テキストをアーカイブする
    [D(+100_000), ToStream<IfSendingFrom<Camera, CameraToRecorder>>] public string subtitles;
}

public class ReplayLog {         // Recorder → Viewer：ディスクからストリーミングし、文字列として受信する
    [D(+5_000_000), FromStream<IfSendingFrom<Recorder, RecorderToViewer>>] public string log;
}
```

ジェネレーターは、生成した各ソースファイルを同じ方法で送信します。ファイルのテキストは `[D(+5_000_000), ToStream<…>] string` です。その結果、ファイルを受信するホストは、UTF-8 のバイトを届いた順にディスクへ書き込みます。

trim された文字列の規則：

- 文字列の通常の長さ制限が、すべての区間に適用されます（[フィールドと型](#fields-and-types)）：
  - 既定で 255 文字
  - 1 つのフィールドには `[D(+N)]`
  - プロジェクト全体には `_DefaultMaxLengthOf.Strings`

  `[S(N)]` は適用されません。
- `FromStream` 文字列の受信側は、バイトを検証します。無効な UTF-8（冗長な形式、エンコードされたサロゲート、U+10FFFF を超えるコードポイント）は、`[S(N)]` の違反と同様に例外を起こします。
- `null` の文字列は、どの区間でも送信されません。
- trim された文字列にはチェーンを追加できます。`[ToStream<E>, Zstd] string s;` は、切断区間で UTF-8 のバイトを圧縮します。チェーンの出力長は転送前にはわからないため、その区間では、チェーンのチャンク分割のフレーミングが `File` フレーミングの代わりになります。その他のすべての区間でも同じ Zstd チェーンが実行され、両端は `string` です。

<a id="cutting-a-chain-at-a-chosen-depth"></a>
### 選んだ深さでチェーンを切断する

trim は、チェーンの[ステージ](#transform-chains)の間に書くこともできます。その場合、trim は切断の深さを決めるマーカーです。リストはデータフローの順に読みます。葉が左、ワイヤーが右です：

```csharp
[Zstd, ToStream<FromProducer>, ChaCha20] public class Event { long at; string topic; }
```

マーカーが指定する区間では：

- マーカーの**右**側（ワイヤーの方向）にあるものは、すべて実行されます。
- マーカーの**左**側にあるもの、つまり他のステージと pack のシリアル化は、すべてスキップされます。ペイロードは、不透明なバイトとしてこの境界を通ります。

3 つの trim は次のように動作します：

- `[ToStream<E>]`：`E` が送信するとき、受信側はマーカーの右側のステージを逆順に実行し（ここでは `ChaCha20⁻¹`）、停止します。受信側は圧縮されたバイトを保持します。
- `[FromStream<E>]`：`E` が送信するとき、送信側はマーカーの位置でバイトを挿入し、マーカーの右側のステージだけが実行されます。
- `[Stream<To, From>]`：同じ深さで、その両方を行います。

チェーン自体は切断点に依存しません。マーカーが指定しない各区間では、チェーンは完全に実行され、両端は型付きの値です。マーカーを移動すると、切断点のホストが実行するチェーンの量は変わりますが、他の区間の動作は決して変わりません。

**位置 0 は葉です。** すべてのステージの前にあるマーカーは、ペイロード自体の位置で切断します。指定された区間では、受信側は逆チェーン全体を実行し、オブジェクトを作る直前で停止します。そのとき受信側は、シリアル化されただけの pack を保持します。ステージのリストは空でもかまいません。`[ToStream<E>] Payload p;` は、チェーンのない位置 0 での切断点です。シリアル化されただけのペイロードが、不透明なバイトとして通ります。この通常の形式が、この章の前半で使っている形式です。

**trim は変換ではありません。** trim には役割もパラメーターもなく、ジェネレーターは trim のためのコードを生成しません。trim は：

- 1 つの圧縮器と 1 つの暗号という制限に数えられません。
- 「暗号より前に圧縮器」という規則の対象になりません。
- 任意の位置に置けます。2 つのステージの間にも、どちらかの端にも置けます。

<a id="the-depth-decides-what-the-store-must-run"></a>
#### 深さが、ストアが実行すべきものを決める

マーカーの位置は、切断点のホストがパイプラインのどれだけを実装する必要があるかを決めます。次の表は、チェーン `[Zstd, ChaCha20]` を持つ pack と、圧縮器だけのチェーンを示します：

| 宣言 | ストアが保持するもの | 実行するもの | 持つ必要があるもの |
|:--|:--|:--|:--|
| `[Stream<To,From>, Zstd, ChaCha20]` | シリアル化されただけの pack | 逆チェーン全体 | 鍵とすべてのステージ |
| `[Zstd, Stream<To,From>, ChaCha20]` | 圧縮された blob | `ChaCha20⁻¹` のみ | 鍵 |
| `[Zstd, ToStream<E>]` | ワイヤー上のバイトそのもの、圧縮されたまま | なし | なし |

どの行も、ペイロードの schema を必要としません。行の違いは、ストアがチェーンのどれだけを実行するかだけです。1 行目は、この章の前半の通常の切断点を、チェーンの隣に書いたものです。

2 行目は、ログブローカーが行うことです。プロデューサーは 1 回だけ圧縮し、ブローカーは圧縮されたバッチを保存して提供しますが、決して再び圧縮しません。ファンアウトがあっても、N 個のコンシューマーにかかる圧縮は N 回ではなく 1 回です。ブローカーのディスクは小さいままで、ブローカーには圧縮器も schema も必要ありません。

3 行目は、AdHoc 自体のアップロードです。agent は記述ファイルを `[SrcZip, ToStream<IfSendingFrom<Agent, Communication>>] FileEntry.List source;` として送信します。ここで `SrcZip` はフロー `[Zstd]` です。agent が圧縮し、Server の受信側は何も実行せず、アーカイブをワイヤーから届いたとおりに保存します。逆方向では、`[SrcZip] FileEntry.List result;` に trim がないため、agent は生成されたコードを解凍し、型付きのファイルエントリを保持します。

![チェーン「葉、Zstd、ChaCha20、ワイヤー」を 3 回示し、切断マーカーを 3 つの位置に置いています。マーカーが葉にある場合：ストアは ChaCha20 の逆変換と Zstd の逆変換を実行し、シリアル化されただけの pack を保持します。マーカーが Zstd と ChaCha20 の間にある場合：ストアは ChaCha20 の逆変換だけを実行し、圧縮された blob を保持します。3 行目はチェーン Zstd だけを持ち、マーカーはワイヤー側の端にあります：ストアは何も実行せず、圧縮されたワイヤー上のバイトを保持します。マーカーの左側のステージは、切断区間でスキップされるため灰色です。](docs/img/dev-17-trim-depth.ja-JP.svg)

トンネルや接続上のチェーンは、ストアのために trim の役目を果たすことはできません。接続上のチェーンはストアで終わるため、ストアはその接続が運ぶすべてのデータをアンラップします。[トンネル](#virtual-connections-and-relays)は中継を通り抜け、保持するものを何も残しません。対話のエンドポイントであるホストに、選んだ形式でペイロードを保持させられるのは trim だけです。

> [!WARNING]
> ストアがバイトを保持して後で再生する場合は、組み込みの `[ChaCha20]` を切断点の右側に置きます。pack またはフィールドでは、組み込みの暗号は、その pack を送信する接続の最新のセッション鍵で暗号化します。暗号は、暗号文の前にその鍵の ID を書き込みます。受信側のセッションがその鍵を持っていない場合、受信側は pack 全体を破棄します。`ChaCha20` が付いたまま保存されたバイトは、プロデューサーの接続に向けて封印されています。別の接続のコンシューマーは、それを開けません。pack レベルの `ChaCha20` には、鍵を持つ接続も必要です。鍵は事前に設定し、接続の送信器と受信器に追加します（[暗号の鍵](#keys-of-a-cipher)）。

`ChaCha20` の右側にある切断点には、この問題があります。ストアは、暗号化されたバイトを届いたとおりに保持するからです。既定では、これらのバイトはプロデューサーのセッション鍵で封印されており、別の接続のコンシューマーはそれを破棄します。ストアは、自分が読めないペイロードを、次の 2 つの方法のどちらかで保持できます：

<details>
<summary>ストアが読めないペイロードを保持する 2 つの方法</summary>

- **組み込みの暗号と、配置した鍵。** プロデューサーとコンシューマーは、ストアが持たない鍵を共有します。両者のセッションの他の鍵は、どれもこの鍵の ID を持ちません。
  - コンシューマーは、自身の接続にその鍵を配置します（[暗号の鍵](#keys-of-a-cipher)、`Keyring.Seat`）。
  - プロデューサーは、保存される pack の `OnSerializing` で、自身の接続にその鍵を配置します。配置した鍵は最新の鍵になり、暗号は最新の鍵で pack を暗号化します。
  - `OnSerialized` で、プロデューサーは直前の最新の鍵（`OnSerializing` で取得した `transmitter.keys.Current`）を再び配置します。その結果、共有された鍵は、ストアが読む必要のある後続の pack を封印しません。

  pack は、自身の鍵の ID を平文で示します。ストアはバイトを保持し、コンシューマーはその ID で鍵を見つけます。
- **自分の暗号ステージ**（[変換チェーン](#transform-chains)）。プロデューサーとコンシューマーは、その鍵を、実行時に挿入されるパラメーターとして、接続のキーリングの外で共有します。切断点はワイヤー側の端にあります：`[Zstd, MyCipher, Stream<To, From>]`。ストアはワイヤー上のバイトそのものを保持し、何も実行せず、鍵も持ちません。

</details>

**`FromStream` で挿入するバイトは、スキップされたステージが作るはずのバイトと完全に同じである必要があります。** ジェネレーターはこれをチェックできず、バイトが異なると、遠端でデコードが失敗します。

**trim されたバイトは、切断点の左側の構成に結び付いています：** ステージ、その順序、およびそれらのデコーダーが読む設計時パラメーターです。ステージを追加したり、順序や、そのようなパラメーターを変更したりすると、それまでに保存したすべてのデータはデコードできなくなります。ワイヤー上には違いを示すものが何もないため、これを示すメッセージは出ません。`Zstd` のレベルは、そのようなパラメーターではありません。デコーダーはレベルを無視するため、レベルを変更した後でも古いデータを読み取ります。

切断点の左側のチェーンは、永続化形式として使います：

- チェーンには、フローとして一度だけ名前を付けます。AdHoc プロトコルは、`SrcZip` でこれを行っています。
- 古いアーカイブを読み取れるままにする必要がある場合は、フローを編集しないでください。古いフローの隣に新しいフローを宣言します（[プロトコルの進化](#evolving-a-protocol)）。

<a id="store-and-replay-with-trims"></a>
### trim による保存と再生

ストアは、ある区間でペイロードを受信し、別の区間でそれを再生します。`[Stream<To, From>]` は 1 つのマーカーで両方の切断点を宣言するため、両方の切断点は同じ深さにあります。ストアが受信するバイトは、ストアが再生するバイトと同じです：`store(bytes)` と `replay(bytes)`。ホットパスには、デコードも、新たなエンコードも、トランスコードもありません。

2 つの方向の深さが異なると、ストアはある形式を保持し、別の形式を送信しなければなりません。その場合、ストアは 2 つの深さの間のステージを実行する必要があり、それはまさに、深い方の切断点が取り除いたステージです。このため、agent は 2 つの深さを拒否します。別々の 2 つのマーカーは、隣り合わせに書いた場合でも、常に 2 つの位置です：

```csharp
[S(65_536), ToStream<FromProducer>, FromStream<FromBroker>, Zstd] Stream feed;
// ERROR: The stream chain on … puts its ToStream and FromStream trims at different depths. A store that receives one form and must
//        send another has to transform between them – which re-adds the very stages the cut removed. Put both at one depth, written as
//        a single `Stream<To, From>` marker.

[S(65_536), Stream<FromProducer, FromBroker>, Zstd] Stream feed;   // ✓ マーカーは 1 つ：両方の切断点が同じ深さ
```

<a id="worked-example---a-schema-blind-recorder"></a>
#### 実例：schema を見ないレコーダー

3 つのホストが関わります。`Camera` はスナップショットを作り、`Recorder` はそれを保存し、`Viewer` はそれを表示します。Recorder は `Snapshot` の schema を決して必要としません：

```csharp
using org.unirail.Meta;

namespace com.example.recording
{
    public interface Recording
    {
        /// <see cref="InCS"/>
        struct Camera : Host { }

        /// <see cref="InCS"/>
        struct Recorder : Host { }

        /// <see cref="InJAVA"/>
        struct Viewer : Host { }

        public class Snapshot
        {
            long                      taken;
            [D(65_000)] Binary[,]     jpeg;
        }

        // Camera → Recorder：送信元では型付き、ストアでは生のバイト
        public class RecordSnapshot
        {
            [ToStream<IfSendingFrom<Camera, CameraToRecorder>>] public Snapshot snapshot;
        }

        // Recorder → Viewer：保存したデータから再生し、Viewer で再び型付きになる
        public class ReplaySnapshot
        {
            DateTime recordedAt;
            [FromStream<IfSendingFrom<Recorder, RecorderToViewer>>] public Snapshot snapshot;
        }

        interface CameraToRecorder : Connects<Camera, Recorder>
        {
            [l____________<RecordSnapshot>]
            struct Start { }
        }

        interface RecorderToViewer : Connects<Recorder, Viewer>
        {
            [l____________<ReplaySnapshot>]
            struct Start { }
        }
    }
}
```

Camera は、型付きの `Snapshot` を 1 回だけシリアル化します。Recorder は、フレーム化されたバイトを自分のコードが渡すデータシンクに受信して保持しますが、解析はしません。後で、Recorder は新たなシリアル化をせずにそのバイトを自分のデータソースから再生し、Viewer が型付きのオブジェクトを再び作ります。ストアは、ペイロードの schema に決して依存しません。このため、Recorder を変更も再ビルドもせずに、`Snapshot` にフィールドを追加できます。

テレメトリのストアも同じように動作します。サンプルをシリアル化されたバイトとして保持し、`[FromStream<…>]` で提供します。Value Pack であるサンプルは、その場に置かれて送られます。Value Pack 型のフィールドに対する trim はエラーだからです。

この例では、ストアはシリアル化されただけの pack を保持します。ペイロードを圧縮したままストアに保持するには、次の例のように、同じ切断点をチェーンのより深い位置へ移動します。

<a id="worked-example---a-schema-blind-log-broker"></a>
#### 実例：schema を見ないログブローカー

`Producer` はイベントを発行し、`Broker` はそれを保存し、`Consumer` はそれを再生します。ブローカーは両方の区間でエンドポイントであり、決して中継ではありません：

```csharp
interface FromProducer : IfSendingFrom<Producer, ProducerToBroker> { }
interface FromBroker   : IfSendingFrom<Broker,   BrokerToConsumer> { }

// 圧縮したまま保存：ブローカーは回線を復号し、Zstd の blob を保持し、Event を決して見ない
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

- **Producer → Broker。** プロデューサーはシリアル化し、圧縮し、次にこの接続向けに暗号化します。ブローカーは復号し、圧縮されたバイトを自身のログの末尾に追加します。
- **Broker → Consumer。** ブローカーは、同じバイトをこの接続向けに暗号化して送信します。コンシューマーは復号し、解凍し、型付きの `Event` を再び作ります。
- **その他の任意の区間。** チェーン全体が実行され、両端は型付きの `Event` です。

`ChaCha20` は切断点の右側にあるため、各区間は自身の接続のセッション鍵で暗号化します。両方の接続に鍵が必要です（上の警告を参照してください）。マーカーを先頭に移動して `[Stream<FromProducer, FromBroker>, Zstd, ChaCha20]` にすると、再びレコーダーの場合になります。そのとき、ブローカーはシリアル化されただけの pack を保持し、逆チェーン全体を実行します。

2 つのエンドポイントは、**異なる**送信ホスト（Producer と Broker）を指定しています。このため、1 つの pack を両方の区間で切断でき、どのホストにも [2 つのワイヤー形式](#one-wire-form-per-host-and-direction)は必要ありません。

<a id="a-host-that-passes-bytes-straight-on"></a>
#### バイトをそのまま渡すホスト

`[Stream<To, From>]` の両方の半分が、**同じ**区間を指定することもできます。その区間では、送信側はバイトを渡し、受信側はバイトを受け取り、どちらの端もペイロードからオブジェクトを作りません。この形式は、ペイロードをバイトとして受信し、それをバイトのまま別の接続でストアへ転送するホストに使います：

```csharp
interface FromProducer : IfSendingFrom<Producer, ProducerToBroker> { }
interface FromBroker   : IfSendingFrom<Broker,   BrokerToArchive> { }

public class Upload    { [Zstd, ToStream<FromProducer>]           Payload payload; }   // ブローカーは圧縮されたバイトを受け取り
public class ToArchive { [Zstd, Stream<FromBroker, FromBroker>]   Payload payload; }   // それを渡す：バイトが入り、バイトが出る
```

両方の切断点が `Zstd` の右側にあるため、ブローカーが受信するバイトは、ブローカーが転送するバイトとまったく同じです。ジェネレーターは、AdHocAgent からのアーカイブをこの方法で転送します。AdHocAgent がまだアーカイブを送信している間に、バイトは一方のソケットバッファーからもう一方へ移ります。

<a id="trims-on-named-stream-packs"></a>
### 名前付き Stream pack の trim

名前付き `Stream` pack（[ストリーム](#streams)）は、自身のチェーンと自身の trim を持つことができ、この pack 型のフィールドはステージを追加できます。フィールドのステージと pack のチェーンは、1 つのチェーンになります（[変換チェーン](#transform-chains)）。フィールドの要素は葉に近く、pack の要素はワイヤーに近くなります。

pack の trim は、フィールドの中で **pack が与えた位置**にとどまります。フィールドは、pack が選んだ深さで切断されます。

コンジットでは、両端は常に生のバイトを保持するため、切断点が決めるのは、受信側がチェーンのどれだけをまだ実行するかだけです：

| pack の宣言 | `Frame frame;` | `[MyStage] Frame frame;` | 切断点のホスト |
|:--|:--|:--|:--|
| `[S(16_000_000), ToStream<FromRouter>, Zstd] class Frame : Stream { }` | `leaf → cut → Zstd → wire` | `leaf → MyStage → cut → Zstd → wire` | `Zstd⁻¹` を実行し、停止します。フィールドのステージが作ったとおりのバイトを保持します |
| `[S(16_000_000), Zstd, ToStream<FromRouter>] class Frame : Stream { }` | `leaf → Zstd → cut → wire` | `leaf → MyStage → Zstd → cut → wire` | 何も実行しません。圧縮されたワイヤー上のバイトを保持します |

（`MyStage` は、自分で宣言するカスタムステージの例です。[変換チェーン](#transform-chains)を参照してください。）

切断点には 3 つの結果があります：

- **pack の葉にある切断点は、素のコンジットには何の効果もありません。** フィールドのステージがない 1 行目では、ホストは trim がない場合と同じ生のバイトを受け取ります。どちらの場合も、ホストは逆チェーン全体を実行します。コンジットで trim が役立つのは、2 行目のように一部のステージをスキップする場合だけです。
- **フィールドのステージは、継承した切断点の後では決して実行されません。** フィールドの要素は、継承したブロック全体の左側に置かれるため、常にスキップされる側にあります。切断点の後でステージを実行する必要がある場合は、そのステージを pack の、マーカーの右側に置きます。
- **切断点は、trim が指定する区間でフィールドを方向依存にします。** 結果は、マーカーをフィールド自体に書いた場合と同じです。

`File` pack は、その型のフィールドに何も与えません。`File` pack はステージも trim も持てません。コンジットを切断または変換するには、`Stream` を継承します。

<a id="trims-inside-flows"></a>
### フロー内の trim

[フロー](#transform-chains)は、`StreamFlowAttribute` として宣言する再利用可能なチェーンであり、trim を 1 つ含むことができます。trim はその場で展開され、フローが与えた位置を保ちます。その結果、フローを適用すると、フローの要素を自分で書いた場合と同じチェーンになります：

```csharp
[Zstd(6), ToStream<FromProducer>, ChaCha20]
public class StoreCompressed : StreamFlowAttribute { }

[StoreCompressed] Payload payload;
//  →  leaf → Zstd(6) → |cut ToStream(Producer@ProducerToBroker)| → ChaCha20 → wire
```

ステージだけのフローは、どこにでも適用できる中立なローカルの変換です。trim を持つフローは、ルーティングの決定も運びます：

- フローを適用するたびに、そのフローが指定するエンドポイントで切断されます。
- フローを使う各フィールドまたは各 pack は、それらの区間で方向依存になります。

この動作が正しいのは、フローが 1 つの保存と再生のパスのパイプライン*そのもの*である場合です。しかし、フローを汎用のチェーンとして使うと、フローは無関係なペイロードをそれらのエンドポイントに結び付けます。trim は適用する場所に書き、フローにはステージだけを置きます。

agent は、展開後の平坦なリストに対してチェーンの規則をチェックします。このため、フローの trim は、その隣に書いた trim と競合します：

```csharp
[StoreCompressed, ToStream<FromProducer>] Payload payload;
// ERROR: The stream chain on …payload cuts the receiving side twice. At most one ToStream trim per chain – one payload cannot be
//        handed over at two depths at once.
```

名前付き `Stream` pack でも、同じ展開が起こります。この pack 型のフィールドは、trim とその位置を含め、フローのすべての要素を継承します。

<a id="trims-across-imported-projects"></a>
### インポートしたプロジェクトをまたぐ trim

trim は、それを書いた宣言の一部です。[プロジェクトをインポート](#reusing-descriptions)すると、trim は pack またはフィールドとともに入ってくるため、再び宣言する必要はありません。インポートによって変わり得るのは 1 つだけです。つまり、trim が指定する区間がまだ存在するかどうかです。

`IfSendingFrom<host, connection>` の 2 つの半分は、**合成された**プロジェクト、つまりルートの記述と、それが拡張するすべてのものの中で解決されます。このため、trim は、インポートしたホストを、拡張自身が宣言する接続とともに指定できます：

```csharp
// Recording.cs：上のレコーダーの例のプロジェクト
// RecordingWithArchive.cs
public interface RecordingWithArchive : Recording
{
    /// <see cref="InJAVA"/>
    struct Archive : Host { }                                    // 新しいホスト

    interface CameraToArchive : Connects<Camera, Archive>       // Camera はインポートしたもの
    {
        [l____________<ArchiveSnapshot>]
        struct Start { }
    }

    public class ArchiveSnapshot
    {
        [ToStream<IfSendingFrom<Camera, CameraToArchive>>] public Snapshot snapshot;
    }
}
```

公開されたプロトコルの上にバックエンドを作る場合も、同じ方法を使います。つまり、trim が、インポートしたホストを仮想接続とともに指定する拡張として作ります。拡張がこの接続を宣言し、trim は名前付きエンドポイントセットを通じてこの接続を指定します。

決して発動しない切断点は、インポートの後でもエラーです。インポートした pack が、インポートする側のプロジェクトに含まれない接続を指定する trim を持つ場合は、その pack を合成から外します。agent は、そのような pack を無視しません。

**モディファイアーは、自分が所有していない pack に新しい切断点を与えることができます。** 属性を持つ `Modify<TargetPack>` は、対象の属性セット全体、つまりチェーンと trim をまとめて置き換えます。その結果、拡張は深さと区間を 1 か所で指定します。インポートした pack を、その作成者が知らなかった区間で切断するには、この方法を使います。複数のモディファイアーが 1 つの対象を変更する場合に、どのモディファイアーが優先されるかは、[記述の再利用](#reusing-descriptions)を参照してください。

このような置き換えの後も、ストアは保持したバイトを、そのまま挿入します。ストアは、これらのバイトを解析も再圧縮もしていません。このため、新しいチェーンは、自分のストアがすでに保持している形式を引き続き記述する必要があります。ワイヤー上には違いを示すものが何もないため、切断点の左側のステージは元のままにします。

接続モディファイアーは、接続のチェーンを置き換えることができます。しかし、接続は決して trim を受け付けません（[自分が所有しない pack や接続にチェーンを付ける](#chaining-a-pack-or-a-connection-you-do-not-own)を参照してください）。

<a id="what-the-agent-reports-about-trims"></a>
### trim について agent が報告すること

agent は、切断される各フィールドについて、フィールドが切断される区間を `Host@Connection` の形で示す行を 1 行ずつログに出力します：

```
cut field com.example.recording.Recording.RecordSnapshot.snapshot: ToStream[Camera@CameraToRecorder] FromStream[]
```

agent は、各チェーンについても、宣言の順序で、書いた位置に切断点を置いた行を 1 行ずつログに出力します：

```
stream chain on …payload (line 42): leaf -> Zstd(level=6)[compression] -> |cut ToStream(Producer@ProducerToBroker)| -> wire  =>  container #3
```

切断点が誤った区間で発動した場合、最初にそれがわかるのはこれらの行です。

trim だけに関する診断が、さらに 2 つあります：

- trim されたフィールドのペイロードが、null ビットだけが原因で Value Pack には大きすぎる場合、そのフィールドに警告が出ます。この場合、フィールドのフレーミングは、その転送よりもコストがかかります：`The trimmed field '…' (line …) hands over '…', which is small enough to be a Value pack – streaming it costs more than transmitting it.`
- カスタムの trim はサポートされていないため、agent は `StreamTrimAttribute` から派生したクラスを拒否します：`'…' derives from StreamTrimAttribute but is not one of the recognized trim markers (ToStream<E>, FromStream<E>, Stream<To, From>) … Custom trims are not supported.`

[変換チェーン](#transform-chains)の 2 つの規則は、trim にも適用されます：

- チェーンが trim を含む場合、このチェーンのどのステージも `ToStream` または `FromStream` という名前を持てません。
- trim を含むチェーンは、短い pack でも圧縮を保ちます。

<a id="trim-pitfalls"></a>
### trim の落とし穴

このセクションの落とし穴は、どれも実行を停止しません。それぞれの落とし穴に気付くのは、後でフィールドが切断されないときや、バイトがデコードされないときだけです。例では、上のレコーダーとブローカーの例のエンドポイントを使います。

**`TYPEDEF` は trim を何も示さずに破棄します。** `TYPEDEF` は、自身の型と制限をフィールドに与えますが、trim もチェーンも与えません。フィールドは通常の入れ子の pack になります。1 つの切断点を多くの場所で使うには、フローまたは名前付き `Stream` pack を使い、エイリアスは決して使わないでください（[フィールドと型](#fields-and-types)）。

```csharp
class CameraSnapshot { [ToStream<FromCamera>] Snapshot TYPEDEF; }                 // ✗ エイリアスはこの trim を破棄する：
public class RecordSnapshot { public CameraSnapshot snapshot; }                   //   各区間で型付きの Snapshot になる

public class RecordSnapshot { [ToStream<FromCamera>] public Snapshot snapshot; }  // ✓ フィールド自体に trim を書く
```

**切断点の左側のステージを変更すると、保存したデータが何も示されずに壊れます。** [深さが、ストアが実行すべきものを決める](#the-depth-decides-what-the-store-must-run)を参照してください。

```csharp
[Zstd, Stream<FromProducer, FromBroker>, ChaCha20]         public class Event { /* ... */ }   // ブローカーは Zstd の blob を保持する
[Zstd, Base64, Stream<FromProducer, FromBroker>, ChaCha20] public class Event { /* ... */ }   // ✗ 以前に保存した blob には
                                                                                             //   Base64 がない：再生するとデコードに失敗する
```

**`FromStream` で挿入するバイトをチェックするものは何もありません。** そのバイトがスキップされたステージと一致しない場合、遠端でデコードが失敗します。`[Zstd, FromStream<FromBroker>] Payload payload;` では、Broker は Zstd で圧縮した、シリアル化された `Payload` を渡す必要があります。シリアル化されただけの pack は、コンシューマーの `Zstd⁻¹` で失敗します。

**再生される切断点の左側にある組み込みの `ChaCha20`** は、保存されたバイトを 1 つの接続に向けて封印します。

```csharp
[Zstd, ChaCha20, Stream<FromProducer, FromBroker>] public class Event { /* ... */ }   // ✗ ProducerToBroker に向けて封印されたまま保存される：
                                                                                     //   Consumer はそれを破棄する
[Zstd, Stream<FromProducer, FromBroker>, ChaCha20] public class Event { /* ... */ }   // ✓ 各区間は自身の鍵で暗号化する
```

**trim を持つフローは、使うたびにその使用箇所をフローのエンドポイントに結び付けます。**[フロー内の trim](#trims-inside-flows) の `StoreCompressed` フローを無関係なフィールドに適用すると、フローはそのフィールドも切断します：

```csharp
public class Audit { [StoreCompressed] Report report; }   // ✗ 「圧縮と暗号化」のつもりだったが、
                                                          //   FromProducer が指定する区間では、受信側がいまは生のバイトを保持する
```

<a id="trim-rules-at-a-glance"></a>
### trim の規則の一覧

| 規則 | 詳細 |
|:--|:--|
| 形式 | フィールドまたは pack に付ける `[ToStream<E>]`、`[FromStream<E>]`、`[Stream<To, From>]`。<br>カスタムの trim はありません。 |
| エンドポイント引数 | `IfSendingFrom<Host, Connection>`、名前付きエンドポイント、名前付きエンドポイントセット、またはそれらのタプル。<br>その他の形式はすべてエラーです。 |
| 区間 | エンドポイントは 1 つの区間を指定します。逆方向の区間とその他のすべての区間は、型付きの形式を保ちます。<br>同じ型の 2 つのホストの間では、エンドポイントは両方の区間を指定します。 |
| 解決 | 合成されたプロジェクトの中で行われます。<br>要素のホストがその接続の参加者でない場合、agent は警告を出してその要素をスキップします。<br>使用可能なエンドポイントがないことはエラーです。 |
| 位置 | 指定された区間では、マーカーの右側のステージが実行され、左側のステージはスキップされます。<br>リストは空でもかまいません（葉での切断点）。<br>その他のすべての区間では、チェーン全体が実行されます。 |
| 数 | フローの展開後、各チェーンで `ToStream` と `FromStream` はそれぞれ最大 1 つ。<br>両方を同じ深さに置き、1 つの `Stream<To, From>` として書きます。 |
| 役割 | なし：パラメーターも、生成されるコードもありません。<br>1 つの圧縮器と 1 つの暗号という制限にも、「暗号より前に圧縮器」という規則にも含まれません。 |
| 対象 | pack 型のフィールド、`Stream` フィールド、単一の `string` フィールド、`File` 以外の任意の pack。<br>`File`、プリミティブ型、列挙型、Value Pack 型のフィールドや、コレクションのフィールドには決して付けません。<br>物理接続にも仮想接続にも、モディファイアーの有無にかかわらず、決して付けません。 |
| pack レベルの trim | その pack 型の各フィールドと、単独で送信するときのその pack に適用されます。<br>各フィールドは、指定された区間でだけ切断されます。 |
| ワイヤー | pack のペイロードでは、すべての区間で同じバイトです。<br>trim された `string` は、切断区間では `File` フレーミングの UTF-8 として送られ、その他の区間では通常の文字列として送られます。 |
| 文字列 | 文字列の長さ制限（`[D(+N)]`、既定値 255）がすべての区間に適用されます。`[S(N)]` は適用されません。<br>無効な UTF-8 は例外を起こします。<br>`null` は送信されません。 |
| 中断可能性 | trim された転送は中断できません。 |
| ホスト | trim された各フィールドについて、ホストと方向ごとに 1 つのワイヤー形式。<br>競合はエラーです。 |
| フロー | フローは trim を 1 つ含むことができます。trim はその場で展開され、フローを適用するたびに、その適用箇所をフローのエンドポイントに結び付けます。 |
| `TYPEDEF` | trim もチェーンも運びません。agent は、どちらも何も示さずに破棄します。 |
| インポート | trim は自分の宣言とともに移動します。<br>属性を持つ `Modify<Pack>` は、pack のチェーンと trim を置き換えます。 |
| 永続化形式 | 保存された trim 済みのバイトは、切断点の左側のステージ、順序、設計時パラメーターがまったく同じ場合にだけ有効です。 |

---

<a id="virtual-connections-and-relays"></a>
## 仮想接続と中継

*モデル：プロジェクト → ホスト → **接続：仮想、PATH 上の中継ホストが運ぶ** → Actor → 状態 → pack → チャンク分割されたトンネル内のバイト*

**仮想接続**は、物理接続を持たない 2 つのホストを結びます。2 つのホストは、他の[接続](#connections)と同じ pack、Actor、状態マシンを使い、直接接続されているかのように動作します。しかし、それらのバイトは、物理的には 1 つ以上の**中継ホスト**を通ります。

1 つの仮想接続が 2 つのホストの間で運ぶバイトは、**トンネル**を形成します。各中継ホストでは、生成された **Relay** がトンネルを転送し、トンネルをデコードしません。

典型的なケース：

- ゲートウェイを経由してのみ到達できるバックエンドサーバーと、ブラウザーのダッシュボード
- ランデブーブローカーを経由してのみ到達できる、NAT の内側のデバイス
- バイトが集約層を通る必要があるセンサー

単純なブリッジでは、中間のホストが、届いた各 pack を逆シリアル化し、送信側の接続で再びシリアル化します。このようなブリッジには、3 つのコストがあります：

- データに対する 2 回の完全なパス
- pack と同じ大きさのヒープオブジェクト
- 自分が所有していない schema に依存する中間ホスト。このため、pack を変更するたびに、中間ホストを再ビルドする必要があります。

中継には、これらのコストが 1 つもありません：

- 中継はトンネルのバイトを転送し、**それをデコードせず、バッファーに保持せず、その構造も知りません**。
- 中継は、任意のサイズのペイロードを、**一定のメモリ**で 2 つの接続の間で移動します。
- 中継を通る pack が変わっても、中継を再ビルドする必要はありません。

> [!NOTE]
> この章は、他の 3 つの章を前提としています：
>
> - [ストリーム](#streams)のチャンク分割のフレーミング：`[len][data]…[0]`、2 バイトのチャンク長、ストリームを無効として終了する `0xFFFF`（`ABORT`）、1 つのチャンクに最大 `0xFFFE` バイト
> - 圧縮と暗号化については[変換チェーン](#transform-chains)
> - `External`/`Internal`、接続イベント、クローズの種類については[接続](#connections)

<a id="declaring-a-virtual-connection"></a>
### 仮想接続を宣言する

仮想接続は通常の接続と同じように宣言しますが、`Connects` の代わりに `VirtuallyConnects` を使います。Meta.cs での宣言は次のとおりです：

```csharp
public interface VirtuallyConnects<L, R, PATH> : Connects<L, R>
    where L : struct, Host
    where R : struct, Host
{
    int  MaxTunnels          => 256;            // パス上で同時に多重化できるトンネルの数
    uint MaxStream_KiloBytes => uint.MaxValue;  // 1 つのトンネルが運べる最大のストリーム（KiB 単位）
}
```

- **`L`、`R`**：2 つの論理エンドポイント。つまり、直接の接続があるかのように動作するホストです。`L` と `R` は同じ型にできます。その場合、その型の 2 つのホストがそれぞれ接続のすべての pack を送信し、受信します。これは物理的な `Connects<A, A>` と同じです（[接続](#connections)）。
- **`PATH`**：バイトが物理的に通過する中継ホスト。1 ホップの場合はホストを 1 つ書き、それより多いホップの場合は C# のタプル `(H1, H2, …)` を書きます。C# は `PATH` に制約を設けないため、AdHocAgent がそれをチェックします（[agent がルートを見つけるしくみ](#how-the-agent-finds-the-route)）。

`VirtuallyConnects<L, R, PATH>` は `Connects<L, R>` を拡張するため、接続を受け付ける場所ならどこでも仮想接続を使えます：

- 接続インターフェイスの最初の基底にできます。
- [trim](#trims) のエンドポイント `IfSendingFrom<Host, Connection>` で指定できます。
- [1 組のホストが持つ仮想接続は 1 つまで](#connections)という規則で数に入ります。

実際の例：ビューアーが、ハブを通してしか到達できないサーバーのイベントを購読します。

```csharp
///<see cref = 'InJAVA'/>
///<see cref = 'InCS'/>
///<see cref = 'InTS'/>
struct Server : Host { }

/// Viewer と Server の間の中継。
///<see cref = 'InJAVA'/>
///<see cref = 'InCS'/>
///<see cref = 'InTS'/>
struct Hub : Host { }

///<see cref = 'InJAVA'/>
///<see cref = 'InCS'/>
///<see cref = 'InTS'/>
struct Viewer : Host { }

class Beat       { long stamp; }
class WatchSub   { int what; }
class WatchEvent { int what; long value; }
class WatchUnsub { int what; }

interface HubToServer : Connects<Hub, Server>      // 物理区間
{
    [_____lr_____<Beat>]
    struct One { }
}

interface ViewerToHub : Connects<Viewer, Hub>      // 物理区間
{
    [_____lr_____<Beat>]
    struct One { }
}

// Hub を通るトンネルに乗る接続：Viewer が Server で購読する
interface ViewerToServer : VirtuallyConnects<Viewer, Server, Hub>
{
    [Idle(120)] // リース：Viewer は WatchSub でこれを更新する。何も言わずに消えた Viewer は解放される
    [Grouped]   // Server は、自分のすべての Hub のすべての Viewer の監視を集め、1 つのイベントを全員に送る
    interface Watch : Actor
    {
        int Actor.MaxActiveInstances => 4;

        [ReceiveTimeout(60)]
        [L____________<Live, WatchSub>]
        struct Start { }

        [____________r<WatchEvent>]
        [l____________<WatchSub>]
        [L____________<End, WatchUnsub>]
        struct Live { }
    }
}
```

これで `Viewer` と `Server` は共有の接続を持ちます。ただし、各バイトは 2 つの物理区間 `ViewerToHub` と `HubToServer` を通り、`Hub` がそれを中継します。Actor、その状態、期限、グループは、物理接続上とまったく同じように動作します（[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime)）。仮想接続の本体では、配信保証のために `Resumable<HOST, PACKS>` を宣言することもできます（[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp)）。

![3 つのホストが 1 列に並んでいます：Viewer、Hub、Server。実線の矢印は物理区間 ViewerToHub と HubToServer です。その上の破線の弧は、Viewer から Server への仮想接続 ViewerToServer です。中継ホストである Hub の下のパネルは、ジェネレーターがそこに置くものを示します。各物理区間の受信器には仮想接続ごとの中継フィールドがあり、さらに Provider クラスがあります。このクラスの Tunneling region は、tunnel_id を送信側の接続に対応付けます。エンドポイントである Viewer と Server の下のパネルは、搬送接続と、そのトンネルテーブル、rx と tx のデマルチプレクサー、送信関数を示します。また、Tunnel と Tunnel end の region と、仮想接続の Connection クラスも示します。このクラスは Tunnel.EndPoint の上に構築され、Actor、pack、変換チェーンを実行します。](docs/img/dev-18-tunnel-roles.ja-JP.svg)

<a id="tunnel-only-and-structured-virtual-connections"></a>
### トンネルのみの仮想接続と構造化された仮想接続

ジェネレーターが生成するコードは、`VirtuallyConnects` インターフェイスの本体によって決まります：

| 本体 | `L` と `R` に生成されるもの | 各 `PATH` ホストに生成されるもの | トンネルを通るもの |
|:--|:--|:--|:--|
| 空の `{ }` | トンネルエンドポイント API：エンドポイントどうしが生の不透明なバイトを交換する | `Relay` | 中継も生成されたコードも構造を知らない生のバイト |
| `Connects` と同じように宣言した Actor、分岐、pack | 完全な接続：pack、Actor、状態マシン | `Relay` | その接続のシリアル化された pack |

**空の本体はトンネルだけです。** ジェネレーターはトランスポートだけを生成します。`L` と `R` がバイトを移動するためだけに AdHoc を必要とする場合は、空の本体を使います。たとえば、両者が独自のフレーミングを使う場合や、外部のプロトコルを送る場合です：

```csharp
/// <see cref="InCS"/>
struct Device : Host { }

/// <see cref="InJAVA"/>
struct Broker : Host { }

/// <see cref="InJAVA"/>
struct Cloud : Host { }

class Ping { long stamp; }

interface DeviceToBroker : Connects<Device, Broker> { [_____lr_____<Ping>] struct One { } }
interface BrokerToCloud  : Connects<Broker, Cloud>  { [_____lr_____<Ping>] struct One { } }

interface DeviceTunnel : VirtuallyConnects<Device, Cloud, Broker> { }   // Device ↔ Cloud の生のバイトパイプ
```

接続には、少なくとも 1 つの状態を持つ Actor が少なくとも 1 つ必要です。ただし、この規則は物理接続にだけ適用されます。このため、空の本体は有効です。

このようなトンネルの端は、次のように送信し、受信します：

- ストリームを送信するには、搬送接続の `send_<Tunnel>( src, tunnel_id )` を呼び出します。
- 各ストリームはデータシンクで受信します。`_Allocator` のプロデューサー `new_<Tunnel>` は、ストリームが届く接続を受け取り、このデータシンクを返します。このデータシンクは、ストリーム pack のデータシンクと同じです（[実行時のコンジット](#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream)）。
- データソースがストリームを無効にした場合、またはトンネルを担当するものがないと中継が応答した場合、ストリームは途切れた状態で終わります。搬送接続は動作を続けます。

Python では：

```python
class Sink:
    def __init__( self ): self.got = bytearray( )
    def write( self, view ): self.got += view   # view は呼び出しの間だけ有効
    def flush( self ): ...                       # ストリームが完全に届いた
    def close( self ): ...                       # ストリームの終わり（完全または途切れた状態）

DeviceToBroker.new_DeviceTunnel( lambda connection: Sink( ) )   # None：バイトは破棄される
connection.send_DeviceTunnel( b"bytes", tunnel_id )            # または readinto( view ) / read( n ) を持つオブジェクト。送信スレッドで読み取られる
```

**空でない本体は、トンネルを通る通常のエンドツーエンド接続です。** トンネルはその下のトランスポートであり、エンドポイントは完全なプロトコルを使います。中継はそれを不透明なバイトとして運び、解析することはありません。これはトンネルのみの接続とまったく同じです。上の `ViewerToServer` はこの種類です。

<a id="how-the-agent-finds-the-route"></a>
### agent がルートを見つけるしくみ

`PATH` は中間ホストを**任意の順序で**列挙します。AdHocAgent は、物理的な `Connects<>` 接続のグラフから厳密なルート `L → … → R` を組み立て直します。`L` で始まり、`R` で終わり、列挙された各ホストを物理区間上でちょうど 1 回ずつ通る唯一のチェーンを探します。たとえば、これらのホストを通る物理的なチェーンが `A → B → C → D` だけであれば、`VirtuallyConnects<A, D, (C, B)>` と `VirtuallyConnects<A, D, (B, C)>` は同じトンネルを宣言します。

2 ホップ、構造化された本体、単一のトンネルを持つ実際の例：

```csharp
// 物理区間：Connects<XProducer, ZRouter>, Connects<ZRouter, ZAuditor>, Connects<ZAuditor, WSink>
[Zstd(6), ChaCha20]
interface Producer__Sink_Structured : VirtuallyConnects<XProducer, WSink, (ZRouter, ZAuditor)>
{
    int VirtuallyConnects<XProducer, WSink, (ZRouter, ZAuditor)>.MaxTunnels          => 1;       // ワイヤー上に tunnel_id なし
    uint VirtuallyConnects<XProducer, WSink, (ZRouter, ZAuditor)>.MaxStream_KiloBytes => 64000;

    [_____lr_____<(EndpointFormsPack, DateTimeOptimizationPack)>]
    struct Exchange { }
}
```

`(ZAuditor, ZRouter)` はまったく同じトンネルを宣言します。`ZRouter` と `ZAuditor` はそれぞれ Relay を 1 つずつ受け取り、ルート上で順に並びます。どちらの Relay もトンネル内の接続を知りません。`PATH` は、ルート上の各中継を指定する必要があります：

```csharp
VirtuallyConnects<XProducer, WSink, (ZRouter, ZAuditor)>   // ✓ 両端の間のすべてのホスト
VirtuallyConnects<XProducer, WSink, (ZAuditor, ZRouter)>   // ✓ 同じトンネル：順序は自由
VirtuallyConnects<XProducer, WSink, ZRouter>               // ✗ 「cannot be routed」：ZRouter には WSink への物理区間がない
```

ルートの規則：

- ルートは**物理**区間だけを使います。仮想接続は、別の仮想接続を通ることはできません。
- ルートは、`PATH` にないホストを通りません。物理区間がそのホストを通る場合でも同じです。
- ホストモディファイアー（`Modify<Host>`）である `PATH` の項目は、それが変更するホストを表します。

宣言がこの表の規則に違反すると、AdHocAgent は実行を停止します：

| 規則 | agent が表示するメッセージ |
|:--|:--|
| 各ホップ `L → PATH₁ → … → R` が実在する物理的な `Connects<>` である | `The virtual connection … cannot be routed`、続いて、列挙されたホストの間に存在する物理区間 |
| 中間ホストが少なくとも 1 つある | `… has an empty PATH. At least one intermediate host is required.` |
| 各 `PATH` 要素が、プロジェクトで宣言されたホストである | `… lists … in PATH, but that is not a host. PATH names the relay hosts the tunnelled bytes physically pass through: every element has to be a struct : Host declared in this project.` |
| 同じホスト型が繰り返されるルート：宣言された順序で、隣り合う 2 つのホストを物理的な `Connects<>` がそれぞれ結ぶ | `The virtual connection … cannot be routed` と `no physical Connects<> joins … and …` |
| 異なるホストからなるルートが一意である | `The virtual connection … is ambiguous`、続いて 2 つのルート。`PATH` またはトポロジーを変更します。 |
| `L` と `R` を結ぶ他の仮想接続が（どちらの順序でも）ない | `The hosts … and … are joined by more than one virtual connection: …`（[接続](#connections)） |

同じ 2 つのホストの間の並行した対話は、1 つの仮想接続を通ります。そのために 2 つ目の仮想接続を作るのではなく、`MaxTunnels` を大きくします。

<a id="a-host-type-at-several-places-of-the-route"></a>
#### ルート上の複数の位置にある 1 つのホスト型

1 つのホスト型を `L, PATH…, R` の中で複数回指定できます。その場合、その型はループではなく、ルート上の複数の位置にあるその型の別々のホストを表します。AdHocAgent はこのようなルートを宣言された順序で扱い、隣り合うホストの各ペアには、それらの型の間に物理的な `Connects<>` が必要です：

```csharp
// 1 つのホスト型：参加者が他の 2 人のために中継し、自身も端になる
interface Link    : Connects<Participant, Participant> { [_____lr_____<Hello>] struct Start { } }
interface Relayed : VirtuallyConnects<Participant, Participant, Participant> { /* ... */ }

// フェデレーション：2 人の参加者が、自分たちのノードを通して、または 2 つのノードを通してつながる
interface ToNode  : Connects<Participant, Node> { /* ... */ }
interface Peering : Connects<Node, Node> { /* ... */ }
interface Chat    : VirtuallyConnects<Participant, Participant, (Node, Node)> { /* ... */ }
```

中継は、ルート上にある自分の区間の 1 つでトンネルを送ります。その区間は、中継のルーターが `tunnel_id` に対して選択する区間です。たとえば、`Node` は参加者のフレームを次の 2 か所のどちらかに送ります：

- 同じノードの別の参加者（再び `ToNode`）
- 別のノード（`Peering`）

ホストは、ある区間で 1 種類のトンネルを中継し、同時にその一部の端になることもできます。その例が `Link` 上の `Participant` です。そのルーターは、このホストで終わるトンネルに対して `dst.here()` を返します（[中継ホスト上：Relay とそのルーター](#on-a-relay-host-the-relay-and-its-router)）。

<a id="maxtunnels-and-maxstream_kilobytes"></a>
### MaxTunnels と MaxStream_KiloBytes

| プロパティ | 既定値 | 意味 |
|:--|:--|:--|
| `MaxTunnels` | `256` | パス上で同時に多重化される独立したトンネルの最大数。最小値は 1 です。<br>この値は、ワイヤー上の `tunnel_id` ルーティングキーの幅を決めます：<br>`1`：`tunnel_id` なし（トンネルは 1 つ）。<br>それより大きい値：1 ～ 4 バイトのリトルエンディアンのキー。バイト数は `MaxTunnels - 1` に必要な数です。2 ～ 256 では 1 バイト、257 ～ 65 536 では 2 バイトです。 |
| `MaxStream_KiloBytes` | `uint.MaxValue`（無制限） | 1 つのトンネルが運べる最大のストリーム（KiB 単位）。ストリームフィールドに対する `[S(N)]` と同じ機能を、トンネルに対して持ちます。 |

値を変更するには、インターフェイス本体でプロパティを再度宣言します。短い形式でも、明示的なインターフェイス実装でもかまいません：

```csharp
// 2 つのうち 1 つだけを使い、両方は使わない：1 組のホストを結べる仮想接続は 1 つだけ
interface DeviceLink : VirtuallyConnects<Device, Cloud, Broker>
{
    int  MaxTunnels          => 1;       // 単一の専用トンネル：ワイヤー上に tunnel_id なし
    uint MaxStream_KiloBytes => 4_096;   // トンネル経由の各ストリームは最大 4 MiB
}

interface DeviceLinks : VirtuallyConnects<Device, Cloud, Broker>
{
    int  VirtuallyConnects<Device, Cloud, Broker>.MaxTunnels          => 512;
    uint VirtuallyConnects<Device, Cloud, Broker>.MaxStream_KiloBytes => 100_000;
}
```

`MaxTunnels => 1` の場合、仮想接続は搬送接続のメンバー `connection.<V>` になり、トンネル ID もファクトリもありません（[エンドポイントホスト上：搬送接続](#on-an-endpoint-host-the-carrier)）。

AdHocAgent はプロパティを名前で見つけ、値がコンパイル時定数である場合にだけその値を使います。それ以外の場合、AdHocAgent は式を無視してメッセージを表示せず、既定値がそのまま残ります。プロパティが効果を持たないように見える場合は、次の誤りを探します：

```csharp
int MaxTunnels => 1 << 10;                           // ✓ 定数式：1024 個のトンネル、2 バイトの tunnel_id
int MaxTunnels => Environment.ProcessorCount * 64;   // ✗ 定数ではない：何も表示されずにスキップされ、MaxTunnels は 256 のまま
```

`MaxTunnels` が 1 未満の場合、AdHocAgent は実行を停止します：`The virtual connection … (…) sets MaxTunnels to …: it has to be 1 or more.`

<a id="the-tunnel-on-the-wire"></a>
### ワイヤー上のトンネル

トンネルのフレームは生成されたコードが作り、自分のコードが作ることはありません。フレームについては、次の事実が重要です：

- **フレームは pack 全体を運びます。** 仮想接続で準備ができた pack は、まとめて 1 つのフレーム、つまり**バースト**として送り出されます。バーストは 2 つの pack の間でだけ終わります。他のトンネルのフレームと物理接続自体の pack は、バーストとバーストの間に入ります。途中でフレームが失われた場合、遠端は pack 全体を失い、pack の一部だけを失うことはありません。
- **仮想接続のワイヤー ID は、そのバイトが pack ではなくフレームであることを示します。** 仮想接続は、送信可能な pack と同じプールから永続的な ID を受け取ります。[番号テーブル](#numbers-tables)は、この ID を `connections` セクションの仮想接続の名前の後に記録します（たとえば `<see cref='ViewerToServer'/>ā 124`）。番号テーブルの章では、さらに次の 2 点も説明します：
  - そのような ID が pack の ID と同じになった場合に起こること（AdHocAgent は新しい番号を付け、警告を表示します）
  - IDE の名前変更機能を使わずに手で仮想接続の名前を変更すると、AdHocAgent が実行を停止する理由。名前を修正するまで、実行は停止します。
- **フレームには `tunnel_id` のコストがかかります**：`MaxTunnels` の設定に応じて 1 ～ 4 バイトです。`MaxTunnels => 1` の場合、コストはかかりません。
- **本体はストリームとしてチャンク分割されます**（[ストリーム](#streams)）。フレームがターミネーターの代わりに `ABORT`（`0xFFFF`）で終わる場合、そのフレームはトンネルを終了します（[トンネルを閉じる](#closing-a-tunnel)）。

![上段：1 つのトンネルフレームのバイト。最初に仮想接続のワイヤー ID。次に 0 ～ 4 バイトのリトルエンディアンの tunnel_id。これは MaxTunnels が 1 のときは存在しません。次にチャンク：各チャンクは 2 バイトの長さと、0xFFFE バイト以下のデータを持ちます。次に 0x0000 ターミネーター。2 段目：トンネルを終了するフレーム。ターミネーターの代わりに ABORT 0xFFFF があります。また、最小形：ワイヤー ID、tunnel_id、ABORT。下段：中継は新しいフレームを作ります。受信側のストリームは、ソケット読み取りが終わった位置で領域に分けられます。送信元のチャンクヘッダーは、領域内の穴としてマークされます。送信側のストリームには、中継が新しいワイヤー ID と tunnel_id を書き込みます。次に、各領域をそれぞれ独立したチャンクとして書き込み、穴を飛ばします。これにより、領域ごとに 2 バイトが加わります。](docs/img/dev-18-tunnel-frame.ja-JP.svg)

<a id="what-the-generator-produces-for-a-tunnel"></a>
### ジェネレーターがトンネルに対して生成するもの

1 つの `VirtuallyConnects` 宣言から、次の 3 つが得られます：

- ジェネレーターが各 `PATH` ホストに中継を置く
- ジェネレーターが `L` と `R` にエンドポイントのコードを置く
- AdHocAgent が番号テーブルで仮想接続にワイヤー ID を付ける

<a id="on-a-relay-host-the-relay-and-its-router"></a>
#### 中継ホスト上：Relay とそのルーター

トンネルは、1 つ以上の物理区間から届くことがあります。これらの各区間の受信器で、中継ホストは次の 2 つを受け取ります：

- 中継する仮想接続ごとに 1 つの `Relay`。仮想接続のワイヤー ID にちなんだ名前のフィールドに入ります。
- 仮想接続の名前を持つルータークラス

受信器は各トンネルフレームをワイヤー ID で見つけ、逆シリアライザーではなく中継に渡します。

次は、[ビューアーの例](#declaring-a-virtual-connection)の `Hub` に対してジェネレーターが作る C# コード（名前空間 `com.example`）です。`ViewerToHub` から届き、`HubToServer` に出ていくワイヤー ID 124 のフレーム用です（抜粋）：

```csharp
class Provider_ViewerToServer_External : Connection.Tunnel.Relay.OutboundSrc
{
    public Connection.External? outbound(Connection.Tunnel.Relay dst, int tunnel_id)
    {
        Connection.External? ret =

        //Provide logic returning the `External` part of the 'HubToServer' that serves tunnel 'ViewerToServer' inside #region,
        //or null when no live connection serves it - the relay then drops the packet.
        //Use org.unirail.Network.TCP.GetConnection() if necessary.
        //IMPORTANT: End your code with line 'if(false)' to disarm the trap.
#region> Tunneling
            HubToServer.Connection.one.ext_connection;        // 自分のコード：tunnel_id を担当する接続
        if( false )
#endregion> ÿā.Tunneling
            noCustomCodeAlarm();
        return ret?.Internal switch {
            com.example.HubToServer.Connection __HubToServer => __HubToServer.transmitter.sending_put( dst ) ? ret : null,
            _ => null
        };
    }
    private Connection.External? noCustomCodeAlarm() => throw new NotImplementedException("Provide logic returning the `External` part of the 'HubToServer' that serves tunnel 'ViewerToServer' (or null) inside #region");
    public static readonly Provider_ViewerToServer_External one = new();
}

internal Connection.Tunnel.Relay? relay124 = new Connection.Tunnel.Relay();

// 受信器の pack ID によるディスパッチの中：
case 124:
    return relay124.Init(_id, 1, 1, connection.ext_connection, Provider_ViewerToServer_External.one);
```

`outbound` の規約：

- region **`Tunneling`** 内の自分のコードは、トンネルの反対側の区間で `tunnel_id` を担当する接続の `External` を返します。それを担当する稼働中の接続がない場合（閉じている、閉じつつある、一度も接続されていない）、自分のコードは `null` を返します。また、`dst.tunnel_id` に新しい値を書き込んで、送信側のストリームに新しいキーを与えることもできます。
- 生成された末尾部分は、中継をその接続の送信器のキューに入れます（`sending_put`）。次の 2 つの場合、中継はそのフレームの本体を読み取って破棄します：
  - 自分のコードが `null` を返す
  - キューが中継を拒否する（キューがいっぱいである、または接続が閉じつつある）

  どちらの場合も、受信側の接続は動作を続けます。これは設計どおりでありエラーではないため、`null` をフォールバック接続で「修正」しないでください。
- 中継に選択肢があることがあります：そのホストがルート上の複数の位置にある場合です（[ルート上の複数の位置にある 1 つのホスト型](#a-host-type-at-several-places-of-the-route)）。その場合は、生成されたコメントが列挙する区間のうち 1 つの接続を返します（「on a connection of ToNode or Peering」）。末尾部分は、返された接続の型によってフレームのキューを選択します。
- ホストがこの区間でこれらのトンネルの端でもある場合は、コメントがそれを伝えます。このホストで終わるトンネルに対しては `dst.here()` を返します。すると、このトンネルのフレームは、受信側の接続上で、このホストにあるトンネルの端に届きます。フレームは、他のどの端のフレームとも同じ方法でそこに届きます（region `Tunnel` と `Tunnel end`）。`dst.tunnel_id` は変更しないでください：端は、送信元が送った ID でトンネルを識別します。
- このホストが自分でこのようなトンネルを開く場合は、ルーターが自分用に確保している番号（`Tunnel.of( MY_ID, link )`）を使う必要があります。回線上のピアの番号は使わないでください。ピアは受け取った番号で応答するためです。ピアの番号を使うと、ルーターは応答をピアに送り返してしまいます（[同じ型の 2 つのホストを接続する](#connecting-two-hosts-of-one-type)）。

```csharp
ends.ContainsKey( dst ) || tunnel_id == MY_ID ? dst.here() : route( dst, tunnel_id );   // ✓ ここで終わるか、先へ進む
if( false )
```
- `tunnel_id` は自分のアプリケーションのルーティングキーであり、接続の ID ではありません（[Relay：中継ホスト上のランタイムプリミティブ](#relay-the-runtime-primitive-on-a-relay-host)）。
- region が空の場合、コードは上記の `NotImplementedException` をスローします。この落とし穴を解除するには、生成されたコメントの指示どおり、自分のコードを `if( false )` で終えます（region については[デプロイとスマートマージ](#deployment-and-smart-merge)で説明しています）。TypeScript と Go では、代わりに region が `ret` を設定し、`alarm = false` で終わります。
- ルーターは状態を持たず、1 つのインスタンス `one` がその方向のすべての中継を担当します。

<details>
<summary>他の言語のルーター</summary>

他の言語も、同じ規約と同じ region `Tunneling` を使います。region が空の場合、その言語の落とし穴がホストを停止します。各落とし穴には「Provide … logic returning … inside … region」というテキストがあります：

| 言語   | 落とし穴                     |
|:-----------|:-------------------------|
| Java       | `RuntimeException`       |
| TypeScript | `Error`                  |
| Dart       | `StateError`             |
| Go, Rust   | `panic`                  |
| C++        | `std::logic_error`       |
| Swift      | `org.unirail.AdHoc.panic`|
| C          | `adhoc·panic`            |

- **C。** 接続 `C` から届くトンネル `V` のルートは関数 `gen·<C>·route_<V>` であり、その先頭に region `Tunneling` があります。他の言語から C のコードを動かすプログラムは、代わりに `gen·<C>·route_<V>·set_hook( hook )` でルートを設定します。`hook( tunnel_id )` は、トンネルを担当する遠い側の区間の接続への新しい参照を返し、ルートがそれを解放します。`hook` が `NULL` を返すと、中継はフレームを破棄します。region が空でフックもない場合、ルートは `adhoc·panic` を呼び出します。これは他の言語の `noCustomCodeAlarm` と同じです。
- **Python。** Python からは `<Carrier>.Relay.<Tunnel>.route( handler )` でルートを設定します：
  - `<Carrier>` は、トンネルが届く接続のモジュールです。
  - `handler( tunnel_id )` は、トンネルを担当する `<FarCarrier>.Connection`、または `None` を返します。
  - `route( None )` はハンドラーを削除します。
  - ハンドラーは C コアの受信スレッドで実行されます。
  - ハンドラーが `None` を返すと、中継はフレームを破棄し、接続は動作を続けます。これは設計どおりの結果です。
  - ハンドラーが例外をスローするか、別の型の値を返すと、ランタイムがそれを報告し（`sys.unraisablehook`）、フレームを破棄します。
  - ハンドラーがない場合、テキスト「Provide the logic … `<Carrier>.Relay.<Tunnel>.route( handler )`」が `onFailure`（`org.unirail.Network.on_failure`）に送られます。中継はフレームを破棄し、プロセスは停止しません。

```python
served_by_ViewerToHub: dict[ int, object ] = { }   # tunnel_id -> それを担当する ViewerToHub 接続。接続されるたびに格納される

HubToServer.Relay.ViewerToServer.route( lambda tunnel_id: served_by_ViewerToHub.get( tunnel_id ) )   # None：中継は pack を破棄する
```

</details>

物理接続の `OnClose` は、その各中継に対して `Gone()` を呼び出します。その結果、この接続が供給していたトンネルの遠端がこの情報を受け取ります（[トンネルを閉じる](#closing-a-tunnel)）。多数のホップを持つ `PATH` では、各中継ホストに Relay が 1 つずつ置かれ、ルート上で順に並びます。

<a id="on-an-endpoint-host-the-carrier"></a>
#### エンドポイントホスト上：搬送接続

エンドポイントでは、トンネルフレームが届く物理接続が**搬送接続**です。搬送接続自身がトンネルの仮想接続を保持するため、他のものがトンネルテーブルを持つ必要はありません。Java と C# では、ジェネレーターが搬送接続に次のメンバーを追加します。この例では、搬送接続は `Server` 上の `HubToServer` であり、`ViewerToServer` を運びます（Java、抜粋）：

```java
// この搬送接続が運ぶ仮想接続（トンネル ID 別）：トンネルの最初のフレームで作られ、この搬送接続とともに閉じられる
public final IntObjectMap.RW<ViewerToServer.Connection> tunnels_ViewerToServer = …;

public final ViewerToServer.Connection.Tunnel.Rx rx_ViewerToServer = …; // この搬送接続の受信側デマルチプレクサー
public final ViewerToServer.Connection.Tunnel.Tx tx_ViewerToServer = …; // 応答をこの搬送接続に詰める

public static boolean send_ViewerToServer(ViewerToServer.Connection.Tunnel src, int tunnel_id, Connection conn) { … }

public void close_tunnels_ViewerToServer() { … }  // それぞれに THIS_CLOSE_ABRUPTLY + OnClose、その後それらを忘れる
```

各名前のサフィックスは、**仮想**接続の名前です。

仮想接続のクラスは、トンネルエンドポイントの上に構築されます：`<VirtualConnection>.Connection.Tunnel` は `AdHoc.Connection.Tunnel.EndPoint` を拡張します。このクラスは、`tunnel_id` と、自分が通る搬送接続（`tunneling_via`）を保持し、2 つの静的メソッドを持ちます：

- `Tunnel.of(tunnel_id, carrier)`：その搬送接続上のトンネル `tunnel_id` の仮想接続を返します。最初に使うときに仮想接続を作り、搬送接続のテーブルに保持します。
- `Tunnel.ended(tunnel_id, carrier, whole)`：遠端がトンネルを終了した後、仮想接続を閉じます。

Rust では、仮想接続自身が搬送接続を返します：`carrier()` は、そのトンネルが届いたソケットの外部接続です。この接続の `id()` は、そのソケットのログインで証明された識別情報、つまり遠い側のホストです。このようにして、トンネルの端となるホストは、各トンネルが誰のものかを知ります。

仮想接続では、遠端の識別情報はトンネル ID です：エンドポイントの `id` は、その `tunnel_id` です。これは、通常のルーターのように、中継が送信元によってトンネルに新しいキーを与える場合に当てはまります。中継ホスト自身で終わるトンネルは、そのような中継を通りません。その両端は同じ `tunnel_id`、つまり中継ホストの番号を見ます（[同じ型の 2 つのホストを接続する](#connecting-two-hosts-of-one-type)）。

**トンネル 1 つの仮想接続。** `MaxTunnels => 1` の場合、トンネル ID、`Tunnel.of`、`Tunnel.open`、トンネルテーブルはありません。仮想接続は、仮想接続の名前を持つ搬送接続のメンバーです。

<details>
<summary>各言語での搬送接続のメンバー</summary>

| 言語 | 搬送接続のメンバー |
|:-----------|:----------------------------------------------------------------------------------------------------------------------------|
| C# | プロパティ `connection.ViewerToServer` |
| Java | メソッド `connection.ViewerToServer()` |
| Go | メソッド `connection.ViewerToServer()` |
| TypeScript | ゲッター `connection.ViewerToServer` |
| Dart | ゲッター `connection.ViewerToServer` |
| Rust | `connection.viewer_to_server()`（`self: &Arc<Self>`）→ 仮想接続の `Arc<Connection>` |
| Swift | プロパティ `connection.viewer_to_server` |
| C++ | `carrier->ViewerToServer( )` → `std::shared_ptr< ViewerToServer::Connection >`。トンネル 1 つの接続の搬送接続は、`std::enable_shared_from_this` から派生します。`std::make_shared` で作成します。 |
| C | `gen·<Carrier>·ViewerToServer( carrier )`：新しい参照です。`gen·ViewerToServer·Connection·release` で解放します。 |
| Python | 属性 `connection.ViewerToServer` |

</details>

```csharp
var tunneled = connection.ViewerToServer;                     // この搬送接続上の ViewerToServer の唯一のトンネル
var actor    = ViewerToServer.Watch.Acquire( tunneled );
if( actor != null ) ViewerToServer.Watch.State.O.transmitter.send( new Viewer.WatchSub(), tunneled, actor );
```

メンバーの名前は、仮想接続の名前です。Rust と Swift では snake_case になります。

搬送接続が、この名前を自身のメンバーや入れ子の型（`Session`、`Close`、`Receiver`、…）、またはその Actor のいずれかに既に使っていることがあります。その場合、AdHocAgent は停止し、別の名前（`SessionTunnel`）を提案して、仮想接続の名前を変更します。これは、既に使われている名前を持つ Actor の場合と同じです。ジェネレーター自身が解決するのは 1 つの場合だけです：snake_case の形が Rust または Swift のメンバーやキーワードと同じになる場合です。その場合、ジェネレーターは名前に `_` を追加し、名前が空くまでさらに `_` を追加します。

有効期間は、すべての言語で同じです：

- メンバーを最初に使うと仮想接続が作られ（`THIS_CONNECT`）、遠端からのトンネルの最初のフレームでも作られます（`REMOTE_CONNECT`）。その後の使用では、同じ仮想接続が返されます。
- トンネルが終了すると、搬送接続は仮想接続を忘れ、次の使用で新しい仮想接続が作られます。
- 搬送接続が閉じると、トンネルも閉じます。仮想接続は `THIS_CLOSE_ABRUPTLY`、続いて `OnClose` を受け取ります。再接続の後は、新しいトンネルが動作します。
- トンネルの遠端では、フレームは、そこで `carrier.<V>` が返すのと同じ仮想接続に届きます。相手側がトンネルを終了すると、仮想接続は `REMOTE_CLOSE_GRACEFUL` または `REMOTE_CLOSE_ABRUPTLY` で閉じます。

**搬送接続のない仮想接続での送信。** 仮想接続は、自身のトランスポートを持ちません：その pack は搬送接続のフレームの中でだけ送られます。このため、仮想接続は搬送接続から取得します：トンネルが 1 つなら `carrier.<V>`、トンネルが多数なら `Tunnel.of` / `Tunnel.open` です。

搬送接続のトンネルとしてではなく単独で作った仮想接続には、搬送接続がありません。すべての言語は、そのような仮想接続での送信を同じ方法で拒否します：

- 送信器は、エラー `REJECTED` を、テキスト `virtual connection X has no carrier`（`X` は仮想接続の名前）とともにエラーハンドラー（`onFailure`）に報告します。
- pack は送信されず、`send` は `false` を返します。
- 例外はスローされません。

このエラーハンドラーは送信器に属します：

<details>
<summary>各言語のエラーハンドラー</summary>

| 言語 | エラーハンドラー |
|:---------------------|:--------------------------------------------------------------|
| C#, Java, TypeScript | `AdHoc.Connection.Transmitter.error_handler` |
| Dart | `AdHoc.Connection_Transmitter.error_handler` |
| Go | `Transmitter_.Error_handler` |
| Rust | ランタイムの送信エラーフック `connection::transmitter::on_error::tx` |
| C++ | ランタイムの送信エラーフック `tx::error` |
| Swift | ランタイムの送信エラーフック `org.unirail.AdHoc.Connection.Transmitter.OnError.tx` |
| C | ランタイムの送信エラーフック `adhoc·connection·transmitter·on_error·tx` |
| Python | プロセスの唯一のハンドラー `org.unirail.Network.on_failure( handler )`。`handler( source, error )` として呼び出されます。ハンドラーがない場合、テキストはコンソールに送られます（`org.unirail.Network.onFailurePrintConsole`）。 |

</details>

搬送接続のデマルチプレクサーには 2 つの region があり、ジェネレーターはそれぞれに既定のコードを置きます：

```java
public void accept(int tunnel_id)          // トンネル `tunnel_id` のフレームが届いた
{
    Tunnel current_by_tunnel_id = null;
//#region > Tunnel
    current_by_tunnel_id = Tunnel.of(tunnel_id, carrier);
//#endregion > ÿā.Tunnel
    …
}

public void ended(int tunnel_id, boolean whole)   // 遠端がトンネル `tunnel_id` を終了した
{
//#region > Tunnel end
    Tunnel.ended(tunnel_id, carrier, whole);
//#endregion > ÿā.Tunnel.end
}
```

自分のコードがトンネルを ID で自分で見つける場合は、`Tunnel` の既定のコードを置き換えます。リゾルバーが `current_by_tunnel_id` を null のままにすると、次のメッセージで失敗します：`A custom resolver that maps tunnel_id to a Tunnel instance current_by_tunnel_id must be provided.`

搬送接続はトンネルを所有し、その結果は次の 3 つです：

- **搬送接続が閉じると、そのトンネルは終了します。** その `OnClose` が `close_tunnels_<VirtualConnection>()` を呼び出します。各仮想接続は `THIS_CLOSE_ABRUPTLY`、続いて `OnClose()` を受け取り、その Actor は他の接続と同じように解放されます。
- **期限はトンネルを通しても動作します。** 仮想接続の Actor インスタンスは、その `[Deadline]` と `[Idle]` を搬送接続上に保持します。搬送接続のループは、それらを自身の期限と一緒に計時します（[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime)）。
- **応答は、フレームが届いたルートを通って戻ります。** 仮想接続は自身の搬送接続を知っています。

搬送接続が別のソケットを引き継いだために、搬送接続上のフレームが別の送信元から届き始めることがあります。その場合は、搬送接続のループ上で `close_tunnels_<VirtualConnection>()` を自分で呼び出します。これにより、以前の送信元の仮想接続が閉じられて忘れられ、次のフレームが新しいトンネルを開きます。

エンドポイントでは、`MaxTunnels > 1` の場合、仮想接続を `tunnel_id` で見つけます。`MaxTunnels => 1` の場合、それは上記のメンバー `carrier.<V>` です。

<a id="typescript-tunnel-endpoints"></a>
#### TypeScript のトンネルエンドポイント

TypeScript のエンドポイントは、次の部分を受け取ります：

- トンネルエンドポイントクラス（`Tunnel extends AdHoc.Connection.Tunnel.EndPoint`）
- 搬送接続上の `send_<VirtualConnection>`
- 同じ `Tunnel` と `Tunnel end` の region
- `Tunnel.of( tunnel_id, carrier, remote = false )`

`Tunnel.of` は、その搬送接続上のトンネル `tunnel_id` の仮想接続を返します。最初に使うときに仮想接続を作り、トンネルが終了する（`closed`）まで、搬送接続ごとに `tunnel_id` をキーとして `WeakMap` に保持します。新しい仮想接続は、接続イベント `connected( remote )` を受け取ります：

- トンネルの最初のフレームが遠端から届いた場合、`remote` は true です（`REMOTE_CONNECT`）。
- それ以外の場合は、こちら側がトンネルを開きます（`THIS_CONNECT`）。

搬送接続は自身のテーブルフィールドを持たず、その `OnClose` は各トンネルを 1 回ずつ閉じます。

region の既定のコードは、`Tunnel.of( tunnel_id, carrier, true )` と `Tunnel.ended( tunnel_id, carrier, whole )` です。その代わりに自分のコードを置く場合、そのコードは同じ処理をする必要があります：

- `Tunnel` では、自分のコードが `current_by_tunnel_id` を `tunnel_id` のエンドポイントに設定します。遠端が開いたトンネルについては、そのエンドポイントを作り、その仮想接続を配置して、`connected( true )` を呼び出します。`Tunnel.of( tunnel_id, carrier, true )` はこれらの手順を実行します。
- `Tunnel end` では、自分のコードが終了を `Tunnel.ended( tunnel_id, carrier, whole )` に渡します。この呼び出しはトンネルを閉じて応答します（[トンネルを閉じる](#closing-a-tunnel)）。単独の `closed(event)` は決して応答しません。

Dart のエンドポイントも、同じ方法で構築されます：

- `Connection.Tunnel.of( tunnel_id, carrier, [remote = false] )`（クラス `Connection_Tunnel`）
- 搬送接続ごとに `Expando` に保持
- 同じ region。既定のコードは `Connection_Tunnel.of( …, true )` と `Connection_Tunnel.ended( tunnel_id, carrier, whole )`

これはすべて `MaxTunnels > 1` の場合です。TypeScript と Dart でも、トンネル 1 つの接続は搬送接続のゲッター `connection.<V>` です。

<a id="relay-the-runtime-primitive-on-a-relay-host"></a>
### Relay：中継ホスト上のランタイムプリミティブ

ジェネレーターは、各中継ホストに `Relay` を置きます（C# では `AdHoc.Connection.Tunnel.Relay`、Java では `org.unirail.AdHoc.Connection.Tunnel.Relay`）。`Relay` は、受信側の区間から届くトンネルフレームを受け取り、送信側の区間で再び送信します。本体をデコードしたり組み立てたりはしません。その状態のサイズは、トンネルのサイズにかかわらず一定です。

各フレームについて、`Relay` は自分の `Tunneling` コードに、どの送信側の接続がフレームの `tunnel_id` を担当するかを問い合わせます。次に、自分のコードが `dst.tunnel_id` に残した `tunnel_id` とともに、フレームをその接続に転送します。これは同じ `tunnel_id` か、遠い側でトンネルに新しいアドレスを与える別の値です。

本体は届いたとおりに通過し、各 `Relay` で一度に 1 フレームずつ処理されます。途中で、中継は本体のために新しいフレームを作り、そのコストはソケット読み取り 1 回につき 2 バイトです。これらのフレームにより、中継は壊れた 1 つのトンネルを `ABORT` で終了でき、共有の物理接続は開いたままになります。

**障害。**

| 障害が起こる箇所 | 起こること |
|:--|:--|
| ターゲットがない、またはターゲットのキューがフレームを拒否した | 中継はフレーム全体を読み取って破棄します。<br>フレームは pack と pack の間でだけ終わるため、ピアが失うのは pack 全体だけです。 |
| フレームを保持している間にターゲットの接続が失われる | 受信器は、そのフレームの残りの部分を破棄します。 |
| フレームの途中で送信元が失われる | 送信器は、保持しているバイトを送信し、`ABORT` を書き込みます。<br>フレームのどの部分もワイヤーに送られていなかった場合、フレームは送信されません。 |
| 送信元の接続が閉じる | その `OnClose` が `Gone()` を呼び出します。<br>その接続が供給していた各トンネルについて、フレーム `[pack-id][tunnel_id][ABORT]` がキューに入ります。これは、その接続が以前にキューに入れたフレームの後になります。 |

**通常のルート。** `MaxTunnels > 1` の場合、region `Tunneling` は空ではありません：そこには `dst.route( tunnel_id )` があります。そこでのキーはホストのアドレス、つまりそのログインで証明された識別情報です。ランタイムライブラリに 2 つの値を 1 回設定すると、プロセスのすべての中継がルーティングできるようになります：

```csharp
AdHoc.Connection.Tunnel.address = 3;        // このホスト
AdHoc.Connection.Tunnel.hosts   = devices;  // このホストにログインしたホスト（アドレス別）：Sessions はその一例
```

通常のルートは、次のようにトンネルを送ります：

- 次の 3 つの場合、トンネルはこのホストで終わります：
  - トンネルがこのホストのアドレスを持つ
  - このホストが発信した接続（このホストがログインした中継から）で届く
  - このホストが識別しなかったホストから届く

  2 番目の場合があるため、中継に発信するだけのホストは何も設定しません。それでも、ソケットが失われた後にセッションを維持するために、自分の接続を識別することはできます。
- その他の各トンネルは、そのアドレスを持つホストに、トンネルを開いたホストのアドレスの下で送られます。遠端は、トンネルを開いたホストによってトンネルを識別し、そのトンネルで応答します。
- そのようなホストが現在接続されていない場合、送信元はそのトンネルの終了を受け取ります。

同じ型の 2 つのホストの間では、同じアドレスが各端の側を選択します。その結果、1 つのトンネルを同時に開く 2 つのホストが、両方とも左側になることはありません。

- ✗ 悪い例：アドレスではないキー（たとえば、1 つにまとめた 2 つのキーや、中継のフェデレーション）に、通常のルートを使い続けます。
- ✓ 良い例：これらのキーについては、region 内のブロックを自分のコードに置き換えます。自分のコードは、新しい生成のたびに残ります。

**2 つの中継を通る場合：回路。** あるノードの参加者から別のノードの参加者へのトンネルは、2 つの中継を通ります。ホップ上の 1 つの `tunnel_id` は 1 つの値を保持しますが、2 つのノード間のホップには 2 つの値が必要です：トンネルの行き先と、トンネルを開いたホストです。このため、最初のノードがこの情報を自分で保持します。2 つ目のノードへのホップでは、最初のノードは自身のラベルでトンネルに名前を付け、そのラベルが何を表すかを保持します。

2 つ目のノードも遠端に自身のラベルを与え、応答はこれらのラベルによって戻ってきます。Tor の回路や SSH のチャネルも同じように動作します。

```csharp
AdHoc.Connection.Tunnel.labels( 0x2000_0000, 0x1000_0000 ); // すべてのノードで：ホストのどのアドレスとも重ならない ID
// 最初のノードの region Tunneling：コピーへのトンネルは、そのコピーがいるノードへ進む
ret = remote( tunnel_id ) ? dst.through( peering_link, copy_there( tunnel_id ) ) : dst.route( tunnel_id );
```

2 つ目のノードにはコードは必要ありません：通常のルートが、回路を開くフレームを受け取ります。回路は次の 2 つの場合に閉じられます：

- 両端がそれぞれの終了を送った
- 回路のルート上の接続が失われた。その場合、各中継は、供給していた各トンネルの場合と同じように、相手側にそれを伝えます。

ワイヤー上では、すべてのビットがセットされたトンネル ID（4 バイトのキーでは `0xFFFFFFFF`）が回路を開きます。この値をアドレスとして使わないでください。

- ✗ 悪い例：中継が 2 つあるときに、両端のアドレスを 1 つのキーに入れます。ビットが足りず、中継が 3 つなら 3 つの値が必要です。
- ✓ 良い例：このようなルートの各中継でラベルを設定します。ルートがトンネルを別の中継に送る箇所で、`dst.through` を呼び出します。

**`tunnel_id`：多重化と多重分離。** `MaxTunnels > 1` の場合、キーにより、1 つの物理接続が多数の独立したトンネルを運べるようになり、中継は各トンネルをそれぞれのピアにルーティングします。キーは自分のアプリケーションが定義するアドレスにすぎず、接続 ID でもレジストリのスロットでもありません。キーを接続にどう対応付けるかは、自分のルーターだけが決めます。たとえば：

- 接続ごとに 1 つのキー
- 接続ごとにキーのブロック
- ピアの接続時に格納するルックアップテーブル

<details>
<summary>例：1 つのキーに 2 つのアドレス</summary>

2 バイトのキーには、1 バイトずつ 2 つのアドレスを入れられます。たとえば、コンソールがゲートウェイとハブを通してデバイスに到達する場合です：

- `interface ConsoleToDevice : VirtuallyConnects<Console, Device, (Gateway, Hub)>` は `int MaxTunnels => 65536;` を設定します。このため、生成された中継は 2 バイトの `tunnel_id` を読み取ります。
- コンソールは、キーを自分で作ります。上位バイトは、`Gateway` がコンソールに与えた ID です。下位バイトは、デバイスのスロットです。
- `Gateway` は受信側のフレームを変更せずに転送します。応答のコンソールは上位バイトで見つけます。
- `Hub` は下位バイトでデバイスを見つけ、キーを変更せずに送ります。
- `Hub` はこのトンネルの中継であると同時に、自身の `ConsoleToHub : VirtuallyConnects<Console, Hub, Gateway>` のエンドポイントでもあります。ジェネレーターは、1 つ目の仮想接続に対して Relay を、2 つ目に対してエンドポイントのコードを与えます。

</details>

**特性。**

- **一定のメモリ。** 受信側と送信側のソケットバッファーの間で、中継が保持するのはソケット読み取り 1 回分以下です。1 GB のトンネルも 64 バイトのトンネルも、同じ常駐メモリを使います。
- **エンドツーエンドのバックプレッシャー。** 送信側の接続が遅い場合、中継は受信側のソケットを読み取りません。カーネルバッファーがいっぱいになり、TCP のバックプレッシャーが上流の元のプロデューサーまで伝わります。ユーザー空間のキューはなく、制限のない増加もありません。中継が待っている間、その受信側の接続は他に何も受信しません：その接続上の他のトンネルと pack も待ちます。
- **中断可能、終わりなし。** 中継されるトンネルは、転送中に `ABORT` で終了することも、終わりなく続くこともできます。
- **schema から独立。** 中継はフレーミングだけに依存し、内部の pack のフィールドには決して依存しません。その結果、中継ホストを変更しないまま pack を変更できます。

<a id="closing-a-tunnel"></a>
### トンネルを閉じる

トンネルは、`ABORT` で終わるフレームで終わります。この終了のために予約されたワイヤー ID はありません。また、ホストはこのフレームを送信するためにトンネルのプロトコルのどの部分も必要としません。その結果、中継はエンドポイントと同じように簡単にこのフレームを送信できます。

| 終了する側 | 方法 | 遠端が受け取るもの |
|:--|:--|:--|
| エンドポイント | 仮想接続の `ext_connection` に対する `close()`（C# では `Close()`）。<br>そのときキューにある pack が先に送られ、最後のバーストが `ABORT` で終わります。このバーストが送信されると、この側は `THIS_CLOSE_GRACEFUL` と `OnClose()` を受け取ります。<br>`abort()`（`Abort()`）も同じことをします。トンネルには途中で打ち切るものがないからです。 | `REMOTE_CLOSE_GRACEFUL`、次に `OnClose()` |
| トンネルの送信元を失った中継 | そのとき中継が転送しているフレームは `ABORT` で終わります。<br>送信元の接続が閉じると、中継は、この接続が供給していた他の各トンネルについて `[pack-id][tunnel_id][ABORT]` を送信します。これらのフレームは、それらのトンネルのフレームの送信先だった接続に送られます。 | pack が切断された場合は `REMOTE_CLOSE_ABRUPTLY`、それ以外の場合は `REMOTE_CLOSE_GRACEFUL` |
| エンドポイントの搬送接続が閉じる | 搬送接続の `OnClose` 内の `close_tunnels_<VirtualConnection>()` | （この側）仮想接続ごとに `THIS_CLOSE_ABRUPTLY`、次に `OnClose()` |

SSH チャネルと同じく、トンネルは両端がそれぞれの `ABORT` を送信したときに閉じます。遠端の `ABORT` を受け取った端は、自身の `ABORT` で応答します。

- 応答が届くまで、`tunnel_id` は使用中のままです。遠端が終了を知る前にフレームを送信していた場合、それらのフレームは破棄され、新しいトンネルを開きません。
- この間にこの側がトンネルを再び開くと、この側はすぐに新しいトンネルを得ます。ただし、新しいトンネルは、古いトンネルの `ABORT` が送信されるまで何も送信しません。その結果、新しい対話が古い対話の終了より先に来ることはありません。
- この 2 つの理由から、空いている `tunnel_id` を持つフレームは常に新しい対話を開始します。
- 何も送受信しないうちに閉じたトンネルは、この側だけで終わります。遠端はそのトンネルを知らなかったからです。
- トンネルを処理するものがない場合（遠端が接続されていない場合）、中継はそのトンネルのフレームにトンネルの `ABORT` で 1 回だけ応答します。送信元は `REMOTE_CLOSE_GRACEFUL` を受け取り、待ちません。

トンネル上のすべてのホストにこの動作が必要です。このため、それらのホストは一緒に更新します。

イベントは対話に属し、その `tunnel_id` には属しません。トンネルを閉じてすぐに再び開くと、2 つのイベントが発生します：

- 古い対話は、その `ABORT` が送信されたときに `THIS_CLOSE_GRACEFUL` を受け取ります。
- 新しい対話は、`of` で `THIS_CONNECT` を受け取ります。

古い対話はキューに入れた pack をまだ送信できるので、この 2 つのイベントはどちらの順序でも来ることがあります。`tunnel_id` を対話に対応付ける自分のテーブルがある場合は、閉じた接続をエントリが保持しているときだけ、そのエントリを削除します：

```csharp
sessions.Remove( id );                                       // ✗ その id の新しい対話を削除することがある
if( sessions.TryGetValue( id, out var s ) && s == conn )     // ✓ この対話だけを削除する
    sessions.Remove( id );
```

遠端では、搬送接続の region `Tunnel end` が `(tunnel_id, whole)` を受け取ります。pack が切断された場合、`whole` は false で、切断された pack はすでに破棄されています。

既定のコードは `Tunnel.ended( tunnel_id, carrier, whole )` で、トンネルが 1 つの接続では `ended( whole )` です。このコードは次のステップを実行します：

1. `REMOTE_CLOSE_GRACEFUL` または `REMOTE_CLOSE_ABRUPTLY` で仮想接続を閉じます。
2. `OnClose()` を実行します。
3. 応答します。
4. 搬送接続に仮想接続を忘れさせます。

`ABORT` がこの側からの終了への応答である場合、既定のコードはそれ以上何もしません。region に自分のコードを入れる場合は、既定のコードの呼び出しを残します。この呼び出しの後、同じ `tunnel_id` を持つフレームは新しいトンネルを開始します。

エンドポイントのバーストがキューにあるとき、または転送中のときに、物理接続が停止することがあります。その場合、エンドポイントは、転送中の仮想接続の pack の残りを送信しません。ピアは受け取った部分を捨てており、シリアル化は後戻りできません。このため、次のバーストは pack の境界から始まります。

その結果、仮想接続は物理接続と同じ方法で終わります。その Actor は `OnClose` で解放され、`[Grouped]` インスタンスはそのグループから離れます（[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime)）。トンネルの向こうのピアがいなくなったことを推測するために、リースやスイープは必要ありません。

<a id="transform-chains-over-a-tunnel"></a>
### トンネル上の変換チェーン

トンネルはチャンク分割されたストリームなので、他のストリームと同じように[変換チェーン](#transform-chains)を運びます。ステージは `VirtuallyConnects` インターフェイスに書きます。チャンク分割されたトンネルはチェーンの暗黙のルートであり、ステージはトンネルを通るバイトを包みます。

```csharp
[Zstd(6), ChaCha20]
interface Producer__Auditor_Chained : VirtuallyConnects<XProducer, ZAuditor, ZRouter> { }
```

チェーンはトンネル自体のトランスポートに適用されます。このため、チェーンは、ここでのようなトンネルだけの接続でも、構造化された接続でも、同じように動作します。チェーンのすべての規則は同じままです：

- リストはデータフローの順序です。たとえば、`[Zstd, ChaCha20]` は圧縮してから暗号化します。
- 1 つのチェーンが持てるのは、圧縮器 1 つと暗号 1 つまでです。

`[ChaCha20]` と `[Envelope]` は、事前に設定したトンネルの鍵を使います：

- 既定では、これは両端での仮想接続のキーリングとエンベロープです。
- region「The keys of the chain of the tunnel」は、送信用と受信用に別の鍵を与えます。
- pack を持たないバイトのトンネル `T` は、キーリング `keys_T` と、`chain_keys_T()` 内の region を持ちます。
- 搬送接続の鍵は決して使われません。経路上の各中継がその鍵を知っているからです。
- 鍵のないトンネルは、そのストリームを拒否します：「A tunnel's chain with ChaCha20 and no key of the tunnel: …」（[暗号の鍵](#keys-of-a-cipher)）。

**チェーンはエンドツーエンドです。** 送信するエンドポイントがステージを実行し、受信するエンドポイントが逆のステージを実行します。各 `PATH` ホストは、すでに圧縮され暗号化されたチャンクを転送するだけで、そのどれもデコードしません：Relay にはステージのコードがありません。圧縮は送信元で 1 回だけ行われるので、中継は各ホップで小さくなった形を転送します。

> [!IMPORTANT]
> 経路上の中継は `[ChaCha20]` チェーンを持つトンネルを**読み取る**ことはできませんが、このステージが与えるのは機密性だけです。このステージは変更された暗号文を検出しません：そのような暗号文は誤ったバイトに復号され、エラーは発生しません。完全性のためには、トンネル内で Noise を実行する（下記）か、自分の MAC ステージを追加します（[変換チェーン](#transform-chains)）。

**トンネル内の Noise。** 機密性と完全性の両方のために、`VirtuallyConnects` インターフェイスの最後のステージとして `[Noise]` を書きます。すると、各トンネルの両端が互いに Noise ハンドシェイクを行います。中継は、Noise のメッセージとレコードを、他のチャンクと同じように鍵なしで転送します。

```csharp
[Zstd, Noise(NoiseAttribute.Pattern.KK)]                                   // 圧縮してから、エンドツーエンドで封印する
interface DeviceToCloud : VirtuallyConnects<Device, Cloud, Broker> { /* … */ }
```

静的な鍵は、生成された region「The keys of Noise of the tunnel」から来ます。コードは、トンネルが 1 バイトでも運ぶ前に、両端でトンネルごとに 1 回この region に問い合わせます。コードは region にトンネルの ID とその搬送接続を渡します。IK または XX の場合、region「The key the far end of the tunnel proved」が、遠端が証明した鍵をチェックします。既定では、この region は鍵を受け入れます。

<details>
<summary>例：Java と Rust での鍵の region</summary>

```java
// Java、両端：生成された DeviceToCloud.Connection、鍵の region
//#region > The keys of Noise of the tunnel
    return new byte[][]{ Keys.SECRET, Keys.publicKeyOf( tunnel_id ) };   // KK：自分の秘密鍵と遠端の公開鍵
//#endregion > ÿā.NoiseKeys
```

```rust
// Rust、同じ region
//#region > The keys of Noise of the tunnel
    Some( ( *keys::SECRET, keys::public_key_of( tunnel_id )? ) )
//#endregion > ÿā.NoiseKeys
```

</details>

鍵とハンドシェイクの規則：

- region が鍵を与えない場合（`null`、`None`）、トンネルは拒否され、何も運ばないうちに終わります。
- 各トンネルは新しい鍵を得ます。
- トンネルを開く端が、ハンドシェイクの最初のメッセージを書きます。
- 同じ型の 2 つのホストの間では、[`side`](#connecting-two-hosts-of-one-type) も設定します。設定しない場合、1 つのトンネルを同時に開く 2 つの端がどちらもハンドシェイクを開始し、トンネルは失敗します。
- 仮想接続の pack は鍵を待ちます。
- 次の障害はトンネルを終わらせます：
  - 途中で変更、破棄、またはリプレイされたレコード、
  - 失敗したハンドシェイク、
  - region が拒否する鍵。

  その場合、トンネルの仮想接続は閉じられ、搬送接続のホストは `failure` を受け取ります。搬送接続とその他のトンネルは動作を続けます。
- 遠端が証明した鍵は、トンネルの端の `peerKey` にあります。
- TLS は搬送接続のソケットに属します。

ジェネレーターはこのコードをすべての言語で作ります。[AI.md](AI.md) のセクション §18.9 に、各言語でのこれらの region の名前があります。

- ✗ バイトのトンネル、つまり pack を持たない `VirtuallyConnects` に対する `[Noise]`。そのバイトは自分のコードが与えたとおりに送られ、ハンドシェイクのためのセッションがありません。AdHocAgent はこれを拒否します。
- ✓ そこでは、両端が知っている `keys_T` 内の鍵を使った `[ChaCha20]`。
- ✗ `[Noise]` を持つトンネルを通る pack に対する `[ChaCha20]`。pack が 2 回暗号化されることになるため、AdHocAgent はこれを拒否します。
- ✓ そのような pack には `[Zstd]` を付けるか、何も付けない。トンネルが pack を封印します。

**ホップごとのチェーンとトンネルのチェーン。** 2 つの物理区間のそれぞれにチェーンを置くと、各ワイヤー上の各バイトが暗号化されます。しかし、中継ホストは両方の区間の鍵を持ち、区間の間で平文を見ます。仮想接続上のチェーンは、中継を通る間もペイロードを封印したままにします。ホップごとのチェーンは区間を保護し、トンネルのチェーンは対話を保護します。両方を一緒に使うこともできます。たとえば、エンドツーエンドで暗号化したトンネルと、それぞれの媒体に合わせて個別に圧縮した各物理区間です。

![パネルは 2 つあります。上は物理区間上のチェーンです：Viewer から Hub への区間には Zstd と ChaCha20 のチェーンがあり、Hub から Server への区間にも Zstd と ChaCha20 のチェーンがあります。3 つのホストすべてに鍵のアイコンがあり、Hub の中には強調表示された平文のボックスがあります。下は仮想接続上のチェーンです：Viewer が暗号化し、Hub は鍵も平文も持たずに封印済みのチャンクを転送し、Server が復号します。フッター：ホップごとのチェーンは区間を保護し、トンネルのチェーンは対話を保護します。両方を一緒に使うことができます。ChaCha20 は内容を隠しますが、内容の変更は検出しません。](docs/img/dev-18-tunnel-chain-scope.ja-JP.svg)

[trim](#trims) は、仮想接続上であっても、接続チェーンのステージになることはありません。接続上のチェーンは、接続が運ぶすべてを包みます。しかし、trim されたフィールドは、トンネルの区間でも切り取ることができます：そのエンドポイント `IfSendingFrom<XProducer, Producer__Sink_Structured>` は仮想接続を指定します。トンネルのチェーンと切り取りは独立した層であり、中継はそのどちらも見ません。

<a id="choosing-what-the-middle-tier-does"></a>
### 中間層の役割を選ぶ

プロデューサーとそのコンシューマーの間にあるホストは、いくつかの役割のうち 1 つを持ち、役割ごとに異なる仕組みが必要です。最初に、自分の役割を見つけます：

| 中間ホストが行う必要があること… | 使うもの | 場所 |
|:--------------------------------------------------------------------|:----------------------------------------------------------------------------|:------------------------------------------------------------------------------|
| 接続の間でバイトをルーティングし、決して読み取らない | 仮想接続：生成された Relay | この章 |
| ペイロードを保持して後で再送する（その schema なしで） | trim：ホストは生のバイトを保持するエンドポイント | [trim](#trims) |
| 検査、変換、フィルター、または 1 つのストリームを多数のコンシューマーに送信する | スマート中間層（Smart middle） | 下記 |
| 呼び出しに、次のホストへの呼び出しで応答する | カスケード RPC：ホップごとに 1 つの Actor のペア、中間ホストが呼び出しを再度行う | [Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) |

中間ホストが内容を必要としない場合にだけ Relay を使います。Relay は運ぶバイトを決してメモリ上で組み立てないので、そのバイトを測定、変換、フィルター、複製することはできません。

**スマート中間層**は転送しません。スマート中間層は、ストリームを通常のストリームのコンシューマーとして消費します：`Receiver.BytesDst` ハンドラーです（[ストリーム](#streams)）。同じ処理の中で、スマート中間層はバイトの**ミラー**をメモリ上に保持します。スマート中間層は、永続ストアから新たに読み取ることなく、ミラーを N 個の接続中の購読者に再び送信します。AdHoc はスマート中間層を生成しないので、ストリーム API から自分で構築します：

1. **購読者がいない間、キャプチャのコストはかかりません。** 1 つ以上の購読者が接続している間だけ、受信した各チャンクをミラーに追加します。購読者がいない場合はキャプチャしません。このとき、中間ホストは単純なコンシューマーです。
2. **ミラーバッファーは 1 つ。** 1 つの共有バッファーが、すべての購読者のためのバイトを保持します。N 個の独立した中継ではなく、1 つのコピーが N 個の購読者すべてに供給されます。
3. **購読者ごとにスライサーが 1 つ。** `Transmitter.BytesSrc` は、各購読者のソケットがさらにバイトを受け取れるときに、その購読者にミラーの次のスライスを与えます。遅い購読者が他の購読者を止めることはありません。中間ホストが転送中に保持するデータは、決してウィンドウを超えません。

中間ホストが schema を所有し、内容を処理する必要がある場合は、スマート中間層を使います。たとえば、内容を測定、変換、フィルターする場合や、1 つのデータソースを多数のデータシンクにコピーする場合です。ルーティングだけを行うホップには、一定のコストで schema なしに動作する Relay を使います。

[マルチプレクサー](#multiplexing)は別のツールです：1 つの待ち受けポートを複数の物理接続で共有します。トンネルは決して専用のポートに来ないので、マルチプレクサーは `VirtuallyConnects` 接続を列挙できません。しかし、マルチプレクサーは、その共有ホストが当事者ではない `Connects` 接続を列挙できます。その場合、共有ホストはこの接続を搬送接続上のトンネルで送ります。[マルチプレクサー内の中継される接続](#relayed-connections-in-a-multiplexer)を参照してください。このような接続は、仮想接続と同じように、pack のプールからワイヤー ID を得ます（[多重化](#multiplexing)）。

<a id="virtual-connection-rules-at-a-glance"></a>
### 仮想接続の規則の一覧

| 規則 | 詳細 |
|:--|:--|
| 宣言 | `interface X : VirtuallyConnects<L, R, PATH>`。<br>`Connects<L, R>` を受け入れるすべての場所で接続として扱われます。 |
| エンドポイント | ルートは、列挙された各ホストを 1 回ずつ通ります。<br>`L` と `R` は同じ型にできます：その場合、この型の 2 つのホストが両端にあります。 |
| `PATH` | 1 つのホスト、またはホストのタプル（少なくとも 1 つ）。<br>各要素は宣言されたホストです（ホストモディファイアーはそのホストを表します）。<br>異なるホストは任意の順序、繰り返されるホスト型はルートの順序。 |
| ルート | 物理的な `Connects<>` 区間だけから作られます。<br>ルートは存在し、列挙された各ホストを 1 回ずつ通り、一意である必要があります。 |
| ホストのペア | `L` と `R` の間には、どちらの順序でも 2 つ目の仮想接続は置けません。両者の間に物理接続を 1 つ置くこともできます。<br>並行する対話は `MaxTunnels` を通ります。 |
| 本体 | 空：トンネルだけ、生のバイト。<br>空でない：トンネルを通して運ばれる完全な構造化接続。<br>Actor と状態が少なくとも 1 つずつ必要という規則は、物理接続だけに適用されます。 |
| `MaxTunnels` | 既定値は 256、最小は 1。コンパイル時定数である必要があります。<br>1 = `tunnel_id` なし。その他の値：1～4 バイトのリトルエンディアンのキー。 |
| `MaxStream_KiloBytes` | 既定値は無制限。コンパイル時定数である必要があります。<br>1 つのトンネルが運べる最大のストリーム（KiB 単位）。 |
| ワイヤー | `[wire id of the virtual connection][tunnel_id?][len][data]…[0]`、バーストごとに 1 つのフレーム。<br>`[0]` の代わりの `ABORT` はトンネルを終わらせます。 |
| 中継ホスト | 各受信側区間の受信器上に、仮想接続ごとに 1 つの `Relay`。<br>自分の `Tunneling` region が、`tunnel_id` を送信側の接続または `null` に対応付けます。 |
| エンドポイントホスト（Java、C#） | 搬送接続は `tunnels_<VirtualConnection>`、`rx_`/`tx_<VirtualConnection>`、`send_<VirtualConnection>`、`close_tunnels_<VirtualConnection>()` を持ちます。<br>既定のコードを持つ region `Tunnel` と `Tunnel end`。 |
| トンネル 1 つ | `MaxTunnels => 1` の場合、仮想接続はメンバー `carrier.<V>` です（Rust と Swift では snake_case）。<br>搬送接続にその名前がすでにある場合、AdHocAgent は名前の変更を求めて停止します。ジェネレーターは、snake_case の形がすでに使われている場合にだけ `_` を追加します。<br>ID なし、`of` / `open` なし、テーブルなし。<br>最初の使用時または最初のフレームで作られ、トンネルが終わると忘れられ、搬送接続と一緒に閉じられます。 |
| チェーン | `VirtuallyConnects` インターフェイス上：`L` と `R` の間でエンドツーエンド。<br>中継は封印済みのチャンクを転送します。<br>trim なし。 |
| 番号テーブル | 仮想接続は、送信可能な pack のプールから得た永続的なワイヤー ID を持ちます（[番号テーブル](#numbers-tables)）。 |
| 多重化 | マルチプレクサーは仮想接続を列挙できません（[多重化](#multiplexing)）。 |

---

<a id="multiplexing"></a>
## 多重化

*デプロイ：待ち受けホスト → **複数の接続に 1 つのポート** → 最初のバイトが発信ホストを示す → 通常の接続*

**マルチプレクサー**は、ホストが自身の複数の接続を処理する 1 つのポートです。ポートに到着する各ソケットは 1 バイトで始まります：発信するホストの `uid` です。このバイトの後、ソケットは発信ホストと待ち受けホストの間の接続に属します。ソケットは、その接続に宣言した pack、Actor、状態を使います。同じポート上の次のソケットは、別の接続に属することがあります。

[接続](#connections)はソケットを指定しません。接続は専用のポートを持つことも、ホストの他の接続とポートを共有することもでき、この決定はデプロイ時に行います。マルチプレクサーは 2 番目の選択肢を可能にする宣言であり、**待ち受け**側だけに影響します。発信ホストは自身の接続の通常のクライアントのままで、バイトを追加するだけです。

マルチプレクサーがない場合、複数の接続の端であるホストには、接続ごとに 1 つのポートが必要です。これは、待ち受けソケットが生のバイトを受信し、バイトが到着する前に、どの生成された接続がそのバイトを読み取るかを知っている必要があるからです。最初のバイトが、実行時にこの情報をソケットに与えます。

<a id="declaring-a-multiplexer"></a>
### マルチプレクサーを宣言する

マルチプレクサーは、`Multiplex<CONNECTIONS>` を拡張するインターフェイスです。`CONNECTIONS` は 2 つ以上の接続のタプルです：

```csharp
struct Vehicle       : Host{ }   // ファームウェア 3.x
struct VehicleLegacy : Host{ }   // ファームウェア 2.x、まだ現場で稼働中
struct Dashboard     : Host{ }   // オペレーターコンソール
struct Service       : Host{ }   // 診断ツール
struct Fleet         : Host{ }   // バックエンド

interface Telemetry       : Connects<Vehicle,       Fleet>{ /* 状態と分岐 */ }
interface TelemetryLegacy : Connects<VehicleLegacy, Fleet>{ /* 状態と分岐 */ }
interface Console         : Connects<Dashboard,     Fleet>{ /* 状態と分岐 */ }
interface Diagnostics     : Connects<Service,       Fleet>{ /* 状態と分岐 */ }

interface FleetPort : Multiplex<(Telemetry, TelemetryLegacy, Console, Diagnostics)>{ }
```

4 つの接続すべてが共有するホストは `Fleet` だけなので、`Fleet` がポートを所有します。

マルチプレクサーの本体は通常は空ですが、定数を含めることができます。AdHocAgent は、それらの定数をマルチプレクサーと一緒にジェネレーターに送信します（[定数としてのカスタムメタデータ](#custom-metadata-as-constants)を参照してください）。AdHocAgent は、マルチプレクサーに書いた属性を読み取りません。

最小の実用的な形では、マルチプレクサーに 2 つの接続があります。この例では、3 つ目の接続を意図的にマルチプレクサーの外に置いています：

<details>
<summary>例：3 つの接続のうち 2 つに 1 つのポート</summary>

```csharp
// struct Hub, Alpha, Beta, Gamma : Host{ ... } - それぞれが自身の ping または pong の pack を宣言する

interface AlphaHub : Connects<Alpha, Hub>{
    [l____________<Alpha.AlphaPing>]
    [____________r<Hub.AlphaPong>]
    struct Start{ }
}

interface BetaHub : Connects<Beta, Hub>{
    [l____________<Beta.BetaPing>]
    [____________r<Hub.BetaPong>]
    struct Start{ }
}

interface GammaHub : Connects<Gamma, Hub>{
    [l____________<Gamma.GammaPing>]
    [____________r<Hub.GammaPong>]
    struct Start{ }
}

/// <summary>Alpha と Beta のための Hub の 1 つのポート。</summary>
interface HubPort : Multiplex<(AlphaHub, BetaHub)>{ }
```

</details>

`Alpha` と `Beta` は `Hub` の同じポートに発信し、`Gamma` は専用のポートに発信します。ワイヤー上では、`Gamma` のバイトは `HubPort` がない場合と同じです。

![4 つのピアホストが、1 つのポートを通して 1 つのホスト Fleet に発信します。ピアは、車両の 2 つのファームウェア世代、オペレーターコンソール、診断ツールです。ポートの後ろには、1 つの TCP/WebSocket サーバーインスタンスとマルチプレクサー FleetPort があります。FleetPort は各ソケットの最初のバイト（発信ホストの uid）を読み取り、一致するプール済みの Connection にソケットを渡します。](docs/img/multiplex-one-port.ja-JP.svg)

<a id="the-first-byte-of-a-multiplexed-socket"></a>
### 多重化されたソケットの最初のバイト

多重化ポートに到着する各ソケットは、**1 バイト：発信するホストの `uid`** で始まります。ホストの `uid` は、[番号テーブル](#numbers-tables)の `hosts` セクションにおけるそのホストの番号です。AdHocAgent がこの番号を記述ファイルに書き込みます。uid には次の性質があります：

- **1 バイト（0..255）です。** ホストの uid がこれより大きい場合、AdHocAgent はエラーで停止します。このため、1 つのプロジェクトとそれが拡張するプロジェクトを合わせて、ホストは最大 256 個です。マルチプレクサーは最大 256 個の接続を処理できます。
- **安定しています。** AdHocAgent は、拡張されたプロジェクトのホストを含めて、プロジェクト全体でホストに番号を付けます。拡張されたプロジェクトのホストは自分の番号を保持します。ホストを追加しても、既存のホストは自分の番号を保持します。その結果、現場のデバイスは、ビルドされたときのバイトを送信し続けます。

  例外が 1 つあります：拡張されたプロジェクトが、自分のホストが持っていた番号を使うホストを追加することがあります。その場合、AdHocAgent は警告を出して自分のホストに新しい番号を与え、これらのホストの最初のバイトも変わります。マルチプレクサーに発信するピアにとって、これはワイヤー形式の変更です（[番号テーブル](#numbers-tables)を参照してください）。
- **ポート上で一意です。** 同じ uid で同じマルチプレクサーに発信する 2 つのホストはエラーです。メッセージは「Delete the lines of every host but one in the hosts table, and the next run gives them free uids」です。

1 バイトで接続を識別するのに十分な理由は次のとおりです：

- 共有ホストは、列挙された各接続の当事者です。
- 2 つのホストの間の物理接続は最大 1 つです（[接続](#connections)を参照してください）。
- パーサーは、ホストが特定のマルチプレクサーに発信することを 1 つの接続についてだけ許可します。

その結果、列挙された各接続の遠端はそれぞれ異なるホストであり、発信ホストの uid はちょうど 1 つの接続を識別します。

[同じ型の 2 つのホストの接続](#connecting-two-hosts-of-one-type)も同じ規則に従います。その発信ホストは共有ホストの型を持つので、そのバイトはその型の uid です。その結果、1 つのブローカーポートが、クライアントと他のブローカーを同時に処理できます：

```csharp
struct Client : Host{ }
struct Broker : Host{ }

interface ClientBroker : Connects<Client, Broker>{ /* ... */ }
interface InterBroker  : Connects<Broker, Broker>{ /* ... */ }

interface BrokerPort : Multiplex<(ClientBroker, InterBroker)>{ }   // バイト Client.uid -> ClientBroker、バイト Broker.uid -> InterBroker
```

バイトの後、ソケットは、そのバイトが識別する接続の通常のソケットです。バイトのコストは**ソケットごとに 1 回だけで、pack ごとにかかることは決してありません**。最初のバイトの後、列挙された接続のワイヤー上のバイトは、マルチプレクサーがない場合と同じです。接続の宣言はマルチプレクサーを参照しません：マルチプレクサーが変えるのは接続を**デプロイ**する方法であり、接続そのものではありません。

ランタイムがトランスポートを暗号化する場合（[変換チェーン](#transform-chains)のハンドシェイク）、このバイトは暗号化されません。このバイトはソケット上の最初のバイトであり、ハンドシェイクと pack より前にあります。

<a id="declared-once-chosen-at-deployment"></a>
### 一度宣言し、デプロイ時に選ぶ

マルチプレクサーは、どの接続がポートを共有*できる*かを宣言しますが、接続にポートの共有を強制するわけではありません。列挙された各接続の生成されたコードは、専用のポートでも多重化ポートでも動作します。各側は、接続を構成するときに選択します：

- **待ち受けホスト**は、マルチプレクサーを自分のサーバーに渡します。渡さない場合は、宣言がない場合と同じように、専用のポートで接続を処理します。
- **発信ホスト**は、発信先のポートが多重化されているかどうかを示す引数を受け取ります。ポートが多重化されている場合、接続は他のすべてのデータより前にバイトを送信します。

![1 つのホスト Fleet を 3 つの方法でデプロイします。1 つ目：Connection ごとに 1 つのポートと 1 つのサーバーインスタンス。2 つ目：すべての Connection に 1 つの多重化ポートがあり、最初のバイトが Connection を選びます。3 つ目：混在で、公開 Connection は多重化ポートを共有し、Diagnostics は専用のポートを保持します。](docs/img/multiplex-shapes.ja-JP.svg)

| デプロイの形 | コストと適する場合 |
|:--------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------|
| **接続ごとのポート** | 接続ごとにリスナー、ポート、ファイアウォール規則、証明書が 1 つずつ。接続ごとに個別に到達、保護、再起動する必要がある場合に使います。 |
| **1 つの多重化ポート** | リスナー 1 つ、公開するアドレス 1 つ、更新する証明書 1 つ、NAT に開ける穴 1 つ |
| **混在** | 公開接続はポートを共有します。`Diagnostics` は専用のポートを保持し、サービス LAN だけがこのポートに到達できます。 |

ホストは、ポートごとに 1 つずつ、複数のマルチプレクサーを所有できます。接続はちょうど 1 つのポートに到着するので、接続が属するマルチプレクサーは最大 1 つです。

> [!WARNING]
> 両側の設定が一致していることを確認します。直接ポートにバイトを送信しないでください。バイトなしで多重化ポートに発信しないでください。これらのエラーはどちらも、間違ったポートへの呼び出しと同じです。直接ポートは、バイトを最初の pack の先頭として読み取ります。多重化ポートは、最初の pack の最初のバイトを uid として読み取ります。

下の表は、多重化ポート 443 と、`Diagnostics` 用の直接ポート 8443 を持つ `Fleet` を示します。セクション[多重化ポートの配線](#wiring-a-multiplexed-port)に、この構成のコードがあります。

| 呼び出し元 | 発信先 | `mux` | 結果 |
|:---------------------------|:-----:|:-----:|:----------------------------------------------------------------------------------------------------------------------------------|
| `Telemetry` 上の `Vehicle` | 443 | true | ✓ バイト `Vehicle.uid` が `Telemetry` を選びます。 |
| `Diagnostics` 上の `Service` | 8443 | false | ✓ ポートは `Diagnostics` だけを処理します。 |
| `Diagnostics` 上の `Service` | 8443 | true | ✗ バイト `Service.uid` が最初の pack の先頭として読み取られます。 |
| `Telemetry` 上の `Vehicle` | 443 | false | ✗ 最初の pack の最初のバイトが uid として読み取られます。未知の uid はソケットを閉じます。既知の uid はソケットを間違った接続に置きます。 |

マルチプレクサーが関係するのは、ポートを持つホストだけです。このため、[`.cs~` 影響レポート](#evolving-a-protocol)は、マルチプレクサーの変更がそのホストだけに影響することを示します。ポートに発信するホストは、ポートの他の接続が何であっても、常に自身の uid でソケットを始めます。

<a id="several-kinds-of-peer-several-generations-behind-one-port"></a>
### 1 つのポートの後ろにある複数の種類のピアと複数の世代

1 つのバックエンドのピアに共通するのは、多くの場合、発信先のアドレスだけです。車両、オペレーターコンソール、技術者の診断ツールがその例です。ピアの各種類は、専用の接続を持つホストであり、マルチプレクサーはそれらすべてを 1 つのポートの後ろに置きます。

車両の第 2 のファームウェア世代にも同じことをします。AdHoc では、新しい世代は、pack 内のバージョンフィールドではなく、専用の接続を持つ新しいホストです。その理由と、何がワイヤー形式の変更になるかは、[プロトコルの進化](#evolving-a-protocol)で説明しています。`Vehicle` と `VehicleLegacy` は異なる uid を持つので、両方のホストが同じポートに発信し、各ホストは自身の接続に到着します：

- `TelemetryLegacy` は、デプロイ済みのファームウェアがビルドされたときの pack と状態マシンを保持します。誰もこれを編集しません。
- `Telemetry` は自由に変更できます。
- ハンドラーは、どのファームウェアと通信しているかを知る必要がありません。各世代は専用の生成されたコードを持ち、最初の pack が到着する前に、最初のバイトがこの情報を与えています。
- 世代を廃止するには、`VehicleLegacy` と `TelemetryLegacy` を、番号テーブル内のそれらの行と一緒に削除します。テーブルに残った行は、次の実行を停止させます。次に、`FleetPort` のタプルから `TelemetryLegacy` を削除します。このタプルにはまだ 3 つの接続が列挙されています。マルチプレクサーは最低 2 つの接続を列挙します。廃止によってポートに接続が 1 つだけ残る場合は、廃止した接続をタプルに残します（[プロトコルの進化](#evolving-a-protocol)を参照してください）。

> [!WARNING]
> デバイスがまだ発信できる間は、その世代を廃止しないでください。`VehicleLegacy` を削除すると、その uid は空きになり、次の新しいホストがその uid を得ることがあります（[番号テーブル](#numbers-tables)を参照してください）。まだ現場にある旧世代のデバイスは、古いバイトを送信し続けます。新しいホストが同じポートに発信する場合、そのデバイスは新しいホストの接続に到着します。

2 つの世代の pack が 1 つのスコープに一緒にあることがあります。その場合、フィルター `[KeepName]` または `[SkipName]` を持つ [Named Pack Set](#pack-sets) が、その接続のために 1 つの世代の pack を選択できます。フィルターは、パターンを、プロジェクトより下の pack のパス（名前空間を除く）と比較します。このため、パターンを名前のセグメントにアンカーします。たとえば、`(^|\.)V2\.` は、`V2` という名前のすべてのコンテナー内の pack を残します。

<a id="server-generations-behind-one-port"></a>
#### 1 つのポートの後ろにある複数のサーバー世代

バックエンドにも同じことができます。`FleetV2` は新しいホストです：追加と修正を加えた `Fleet` のコピーです。新しいピア `VehicleV2` と `DashboardV2` は、`FleetV2` と通信する新しいホストです。マルチプレクサーは共有ホストを 1 つ持つので、`FleetV2` は専用のマルチプレクサーを得ます：

```csharp
interface FleetPort   : Multiplex<(Telemetry,   Console)>{ }     // Fleet   - 第 1 世代、凍結
interface FleetV2Port : Multiplex<(TelemetryV2, ConsoleV2)>{ }   // FleetV2 - 第 2 世代
```

それでも、2 つの世代を 1 つのポートの後ろで、1 つのプロセス内で実行できます。そのためには、2 つのマルチプレクサーを 1 つの関数に組み合わせ、その関数をサーバーに渡します（Java）：

```java
IntFunction< AdHoc.Connection.Internal > both = uid -> {
    AdHoc.Connection.Internal in = Fleet.FleetPort.DEFAULT.apply( uid );
    return in != null ? in : FleetV2.FleetV2Port.DEFAULT.apply( uid );
};
```

![2 つのサーバー世代 Fleet と FleetV2 が、1 つのポートの後ろで 1 つのプロセス内で実行されます。すべてのピアがこのポートに発信します：第 1 世代のピア Vehicle と Dashboard、および第 2 世代のピア VehicleV2 と DashboardV2 です。組み合わせた関数は、最初に FleetPort に、次に FleetV2Port に問い合わせます。その結果、各ソケットは自身の世代の Connection に到着します。](docs/img/multiplex-generations.ja-JP.svg)

生成されたマルチプレクサーは、処理しない uid に対して `null` を返します。1 つのプロジェクトでは、それが拡張するプロジェクトと合わせて、uid はちょうど 1 つのホストを識別します。その結果、両方のマルチプレクサーに発信するホストがなければ、組み合わせた関数が推測する必要は決してありません。各第 2 世代のピアは新しいホストなので、ここではこの条件が成り立ちます。

パーサーは各マルチプレクサーを個別にチェックします。このため、組み合わせたマルチプレクサーが発信ホストを共有しないようにします。第 1 世代を廃止するときは、組み合わせから `Fleet.FleetPort` を削除します。

<a id="the-life-of-a-multiplexed-socket"></a>
### 多重化されたソケットのライフサイクル

![多重化ポート上の 1 つのソケットのライフサイクルです。呼び出し元が接続し、1 バイトを送信します。マルチプレクサーはプールから Connection を取り出し、ソケットに置きます。pack は両方向に流れ、各 pack には何も追加されません。ソケットが閉じると、Connection はプールに戻ります。](docs/img/multiplex-socket.ja-JP.svg)

1. 呼び出し元が接続します：TCP で、または TCP と WebSocket アップグレードで。
2. 呼び出し元の接続が 1 バイト `Telemetry.id` を送信します。このバイトは `Vehicle.uid` です。
   - 再接続の後でも、新しいソケット**ごとに**バイトを送信します。
   - 他のすべてのデータより前にバイトを送信します。
   - データがすでにキューにある場合、バイトはそのデータと同じ送信で送られます。
3. 待ち受け側は `FleetPort.apply(Vehicle.uid)` を呼び出します。この呼び出しは、プールから `Telemetry` の接続オブジェクトを取り出し、ソケットに置きます。次に、接続は、専用のポートの場合と同じように、接続イベントと `OnOpen()` を受け取ります。バイトが未知の場合、待ち受け側はソケットを閉じます。待ち受け側は、障害（「A multiplexed port has no connection for the host uid N」）をサーバーの `onFailure` に報告します。
4. pack は両方向に流れ、pack には何も追加されません。
5. ソケットが閉じると、トランスポートのスロットが接続オブジェクトを保持します。
   - そのスロット上の次のソケットが**同じ**接続を識別する場合、そのソケットはオブジェクトを直接取り戻します。
   - 次のソケットが別の接続を識別する場合、保持されていたオブジェクトは `External(null)` で解放されます。オブジェクトは自分の `Connection Release` region を実行し、プールに戻ります。

直接ポートはステップ 2 と 3 を省略します。呼び出し元はバイトを送信せず、接続はポートのファクトリが作ったものです。

<a id="what-the-generator-produces-for-a-multiplexer"></a>
### ジェネレーターがマルチプレクサーに対して生成するもの

| 場所 | 内容 |
|:--|:--|
| 列挙されたすべての接続、**両側** | `id`（Java では `id()`）：共有ホストから見て遠端にあるホストの uid。たとえば、`Telemetry.id` は `Vehicle.uid` です。<br>この番号は両側で同じです。呼び出し元がこの番号を送信し、マルチプレクサーがこの番号を読み取ります。 |
| その他すべての接続、各側 | これも `id`：コードの生成対象であるホストの uid。このプロジェクトを拡張するプロジェクトのマルチプレクサーに発信するとき、そのホストはこのバイトを送信します（[2 つのシステムから接続が来るホストのポート](#a-port-of-a-host-whose-connections-come-from-two-systems)）。<br>Rust、Swift、C、C++：定数 `MUX_ID` |
| 共有ホスト、列挙された接続ごと | `Connection.pool`：呼び出し元を待つ接続オブジェクト。`External(null)` はオブジェクトをプールに返します。 |
| 共有ホスト、列挙された接続ごと | 挿入ポイント `Connection pool size: a power of two`。そこに書いた値が指数に加算されます。既定値の `2` では、アイドル状態のオブジェクトを最大 4 個保持します。 |
| 共有ホスト、列挙された接続ごと | 挿入ポイント `Connection Release`。オブジェクトがプールに戻るときに実行されます。 |
| 共有ホスト | 宣言の名前を持つクラス `Fleet.FleetPort`。このクラスは次を持ちます：<br>接続ごとに 1 つのファクトリフィールド（`new_Telemetry`、`new_Console`、...）、<br>`apply(uid)`、<br>準備済みのインスタンス `DEFAULT` |

<details>
<summary>Java で生成されたマルチプレクサー</summary>

Fleet の例では、生成された Java のマルチプレクサーは次の形になります。uid は番号テーブルの `hosts` セクションから来ます：

```java
class FleetPort implements java.util.function.IntFunction< AdHoc.Connection.Internal > {
    public java.util.function.Supplier< AdHoc.Connection.Internal > new_Telemetry       = Telemetry.Connection.pool::acquire;
    public java.util.function.Supplier< AdHoc.Connection.Internal > new_TelemetryLegacy = TelemetryLegacy.Connection.pool::acquire;
    public java.util.function.Supplier< AdHoc.Connection.Internal > new_Console         = Console.Connection.pool::acquire;
    public java.util.function.Supplier< AdHoc.Connection.Internal > new_Diagnostics     = Diagnostics.Connection.pool::acquire;

    @Override
    public AdHoc.Connection.Internal apply( int uid ) {
        switch( uid ) {
            case 1: return new_Telemetry.get();       //Vehicle.uid
            case 2: return new_TelemetryLegacy.get(); //VehicleLegacy.uid
            case 3: return new_Console.get();         //Dashboard.uid
            case 4: return new_Diagnostics.get();     //Service.uid
            default: return null;
        }
    }

    public static final FleetPort DEFAULT = new FleetPort();
}
```

</details>

プールには制限があり、決してブロックしません：

- プールが空の場合、プールは新しい接続オブジェクトを作ります。
- プールがいっぱいの場合、プールは解放されて戻ってきたオブジェクトを破棄します。

プールのサイズは、プールが次の呼び出し元のために保持するアイドル状態のオブジェクトの数です。これは、同時に接続する呼び出し元の数の制限ではありません。アイドル状態のオブジェクトを 4 個ではなく 32 個保持するには、`Connection pool size: a power of two` region に `+ 3` と書きます（2² × 2³ = 2⁵）。

`FleetPort` は、バイトを接続オブジェクトに変える関数にすぎず、サーバーはこの関数を呼び出すだけです。次のことができます：

- 任意の `new_...` フィールドに自分のファクトリを設定する、
- 上に示したように、複数のマルチプレクサーを組み合わせる、
- 関数を自分で書く。

> [!IMPORTANT]
> プール済みの接続オブジェクトは、呼び出し元を 1 つずつ順番に処理します。生成されたコードは、閉じるたびに自身のデータをリセットします。接続の自分のフィールドに保持しているデータは、自分のコードでクリアする必要があります。これは、`Connection Release` region と、接続が閉じるときの両方で行います。その理由は、同じトランスポートのスロットで同じ接続を識別するソケットは、`Connection Release` なしでオブジェクトを取り戻すからです（上のステップ 5）。

<a id="wiring-a-multiplexed-port"></a>
### 多重化ポートの配線

待ち受けホストは、マルチプレクサー（最初のバイトを接続に変える関数）を自分のサーバーに渡します。その後、トランスポートのファクトリは素のトランスポートだけを作ります。この Java の例には、公開接続用の 1 つの多重化ポートと、`Diagnostics` 用の 1 つの直接ポートがあります：

```java
var engine = new Network.TCP.Engine( "Fleet", Runtime.getRuntime().availableProcessors(), 1024 );

var pub = new Network.TCP.Server( "Fleet",
                                  Network.TCP.WebSocket::new,            // 素のトランスポート...
                                  Fleet.FleetPort.DEFAULT,               // ...そして、最初のバイトが接続を選ぶ
                                  Network.TCP.onFailurePrintConsole,
                                  engine,
                                  new InetSocketAddress( 443 ) );

var lan = new Network.TCP.Server( "Fleet diagnostics",                   // 直接ポート：1 つの接続、バイトなし
                                  host -> {
                                      var ext = new Network.TCP.WebSocket( host );
                                      new Diagnostics.Connection().External( ext );
                                      return ext;
                                  },
                                  new InetSocketAddress( 8443 ) );
```

<details>
<summary>C# での多重化ポート</summary>

```csharp
var pub = new Network.TCP.Server( "Fleet",
                                  host => new Network.TCP.WebSocket( host ),
                                  Fleet.FleetPort.DEFAULT.apply,
                                  Network.TCP.onFailurePrintConsole,
                                  1024, 0, null,
                                  new IPEndPoint( IPAddress.Any, 443 ) );
```

</details>

発信ホストは引数 `mux` を設定します。Java、C#、TypeScript では次のようにします：

```java
var vehicle = new Network.TCP.WebSocket.Client< Telemetry.Connection >( "vehicle", ext -> new Telemetry.Connection(),
                                                                        Network.TCP.onFailurePrintConsole,
                                                                        new Network.TCP.Engine( "vehicle", 1, 1024 ),
                                                                        true );   // mux
```

<details>
<summary>C# と TypeScript でのクライアント</summary>

```csharp
var vehicle = new Network.TCP.WebSocket.Client< Telemetry.Connection >( "vehicle", ext => new Telemetry.Connection(),
                                                                        Network.TCP.onFailurePrintConsole, 1024, mux: true );
```

```typescript
const dashboard = new Network.WebSocketClient( "dashboard", ext => new Console.Connection(),
                                               Network.Host.onFailurePrintConsole, 1024, true );   // mux
```

</details>

生の TCP のクライアント（`Network.TCP.Client`）も同じ `mux` 引数を取ります。AdHocAgent もこのような呼び出し元です：アドレスに応じて、WebSocket または生の TCP を通して、ジェネレーターの多重化ポートに発信します：

```csharp
new Network.TCP.Client< Connection >( "tcp_client", ( ext ) => new Connection(), Network.TCP.onFailurePrintConsole, 1024, mux: true )
    .Connect( url, 10_000, report );
```

生成された接続には、パラメーターのないコンストラクターがあります。サーバーまたはクライアントは、`External(ext)` でその接続を自分のソケットに置きます。

| 側 | Java | C# | TypeScript |
|:---------------------------|:----:|:--:|:---------------------------------------------------------------------|
| 待ち受け、多重化 | ✓ | ✓ | ✓：Node（`TcpServer`、`WebSocketServer`）と Cloudflare Worker |
| 多重化ポートへの発信 | ✓ | ✓ | ✓：バイトは最初の WebSocket フレームの先頭にあります。 |

ブラウザーにはサーバーがないので、ブラウザー内の TypeScript ホストは、常に多重化接続の発信した側です。

<a id="relayed-connections-in-a-multiplexer"></a>
### マルチプレクサー内の中継される接続

マルチプレクサーは、その共有ホストが当事者で**ない**接続も列挙できます。このような接続は**中継されます**：

- 中継される接続の一方のホストがポートに発信し、共有ホストがそのソケットを受け入れます。
- 共有ホストは、中継される接続のバイトを、**搬送接続**上のトンネルで送ります。搬送接続は、共有ホストと、中継される接続のもう一方のホストとの間の物理接続です。

中継される接続の 2 つのホストは、互いに直接の接続を持つ必要がありません。

```csharp
struct Browser : Host{ }
struct Admin   : Host{ }
struct Mobile  : Host{ }
struct Edge    : Host{ }   // 公開ポートを所有する
struct Backend : Host{ }   // Edge からだけ到達できる

interface Console     : Connects<Browser, Edge>{ /* ... */ }
interface AdminLink   : Connects<Admin,   Edge>{ /* ... */ }
interface EdgeBackend : Connects<Edge,    Backend>{ /* ... */ }   // 搬送接続
interface Query       : Connects<Mobile,  Backend>{ /* ... */ }   // Edge はこの接続の当事者ではない

interface EdgePort : Multiplex<(Console, AdminLink, Query)>{ }
```

![マルチプレクサーの中継のケース。Browser と Admin は Edge のポートに発信し、Console と AdminLink に到着します。Edge はこの 2 つの接続を自分で処理します。Mobile は、Mobile と Backend の間の接続である Query のために、バイト Mobile.uid を付けて同じポートに発信します。Edge は Query のバイトを、EdgeBackend 上のトンネルで送ります。EdgeBackend は、Edge と Query の一方の端との間にある唯一の物理接続です。Edge から Mobile への 2 つ目の接続には取り消し線が付いており、搬送接続が 1 つだけでなければならない理由を示しています。](docs/img/dev-19-mux-relayed.ja-JP.svg)

パーサーは `EdgePort` を次のように読みます：

1. **共有ホスト**は、列挙された接続のうち最低 2 つの当事者です。また、ほかのどのホストよりも多くの列挙された接続の当事者です。`Edge` は `Console` と `AdminLink` の当事者で、ほかの各ホストは 1 つの接続の当事者です。その結果、`Edge` がポートを所有します。
2. **共有ホストは、自分が当事者である列挙された接続を直接処理します。** この章の残りの部分は、このケースを示します。
3. **共有ホストが当事者でない列挙された接続**（`Query`）には、搬送接続がちょうど 1 つ必要です。搬送接続は、共有ホストと `Query` の 2 つのホストの一方との間の物理接続です。仮想接続でもモディファイアーでもありません。ここでは、`EdgeBackend` が `Edge` と `Backend` を接続します。もう一方のホスト `Mobile` がポートに発信するので、`Query` のバイトは `Mobile.uid` です。
4. マルチプレクサーが搬送接続を列挙する必要はありません。

規則 3 は 2 つの形で満たされないことがあります。それぞれがエラーで、固有のメッセージを持ちます：

| 状況 | メッセージ（抜粋） |
|:--|:--|
| 中継される接続のどちらのホストも、共有ホストとの物理接続を持たない | 「... can relay it only in a tunnel over a physical connection with one of its hosts, and there is none. Declare one, or take `Query` out of the multiplexer.」 |
| 両方のホストが物理接続を持つ | 「... both its hosts have a physical connection with `Edge` ... It is not clear which of them dials the port. Take `Query` out of the multiplexer.」 |

中継される接続は、pack と同じ ID のプールからワイヤー ID を受け取ります。[仮想接続](#virtual-connections-and-relays)と同じく、これは搬送接続上のそのトンネルの ID です。AdHocAgent は、この ID を[番号テーブル](#numbers-tables)の接続の番号の後に書きます。1 つの接続を中継できるマルチプレクサーは 1 つだけです。

<a id="what-the-parser-checks-for-a-multiplexer"></a>
### パーサーがマルチプレクサーについてチェックすること

| チェック | 規則 |
|:--|:--|
| **2 つ以上の接続のタプル** | `Multiplex<(A, B)>`。接続が 1 つだけでは、ポートを共有する相手がありません。 |
| **接続だけ** | 各要素は、`Connects<L, R>` で宣言された接続です。パーサーは、ホスト、pack、`Modify<>` モディファイアー、`VirtuallyConnects<…>` を拒否します。 |
| **各接続は 1 回** | マルチプレクサーは、1 つの接続を 2 回列挙しません。 |
| **共有ホストは 1 つ** | 最低 2 つの接続の当事者であり、ほかのどのホストよりも多くの接続の当事者であるホストです。側（左か右か）は重要ではありません。このホストがポートを所有します。 |
| **中継される接続** | 共有ホストが当事者でない列挙された接続には、搬送接続がちょうど 1 つ必要です。[マルチプレクサー内の中継される接続](#relayed-connections-in-a-multiplexer)を参照してください。 |
| **発信ホストごとに接続は 1 つ** | ホストは、1 つのマルチプレクサーに、最大 1 つの接続のためにだけ発信します。ソケットは、発信ホストの uid で自身の接続を識別するからです。 |
| **uid が範囲内で、互いに異なる** | 各ホストの uid は 0..255 です。1 つのマルチプレクサーに発信する 2 つのホストは、同じ uid を持てません。 |
| **接続ごとにマルチプレクサーは 1 つ** | 1 つの接続が属するマルチプレクサーは最大 1 つです。2 つのマルチプレクサーが同じ接続の集合を持つ場合、パーサーは専用のメッセージ（「Keep one of them」）を出します。 |
| **UDP と TCP は別々** | 1 つのポートは、UDP ポートか TCP ポートのどちらかです。マルチプレクサーは、[UDP 接続](#sessions-guaranteed-delivery-udp)だけ、または TCP 接続だけを列挙します。`[UDP]` の接続は専用のマルチプレクサーに入れます。 |
| **接続と同じ場所に置く** | プロジェクトスコープに直接宣言します。その名前は、接続の名前と同じ名前空間にあります。このため、マルチプレクサーと接続は、インポートの後でも（[記述の再利用](#reusing-descriptions)）同じ名前を持てません。ほかのプロジェクトからインポートした接続を列挙できます。 |

<a id="multiplexers-and-tunnels"></a>
### マルチプレクサーとトンネル

[`VirtuallyConnects`](#virtual-connections-and-relays) 接続は、中継ホストを通るトンネルで運ばれ、自身のポートに到着することはありません。このため、マルチプレクサーにはこの接続のために選択するものがなく、パーサーはタプル内のこの接続を拒否します。

上記の中継される接続は逆のケースです。発信した側がポートに到着する物理的な `Connects` 接続で、共有ホスト自身がそれをトンネルに入れます。

関連項目：

- [接続](#connections)：ホストのペアごとに 1 つの接続、同じ型の 2 つのホスト。
- [番号テーブル](#numbers-tables)：ホストの uid、ワイヤー ID。
- [プロトコルの進化](#evolving-a-protocol)：ホストとしての世代、`.cs~` レポート。
- [仮想接続と中継](#virtual-connections-and-relays)：搬送接続とトンネル。
- [セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp)。

---

<a id="numbers-tables"></a>
## 番号テーブル

*モデル：**プロジェクト → ホスト → 接続 → Actor → 状態 → 分岐 → pack**（同一性を持つもの）· パイプライン：記述 → **AdHocAgent が番号を保つ** → ジェネレーター*

AdHocAgent は、記述の各エンティティに**番号**を付けます。エンティティとは、プロジェクトと、そのホスト、接続、Actor、状態、分岐、pack です。エンティティは、実行から次の実行までこの番号を保ちます。pack の名前を変更しても、ホストをファイルの末尾に移動しても、接続を並べ替えても、番号は変わりません。その結果、ワイヤー上では何も変わらず、[カスタムコード region](#deployment-and-smart-merge) 内の自分のコードもその場所に残ります。

番号は記述ファイル自体の中にあります：

- ファイルの先頭のドキュメントコメント内にある**番号テーブル**
- 分岐属性内の `/*Ā*/` のような短いマーク

AdHocAgent は、最初の `.cs` 実行で番号を書き込み、その後の各実行で番号を最新に保ちます。番号を変更すると、ログに `The numbers tables of <file> are updated` と書き込みます。通常、番号を書いたり読んだりする必要はありません。番号はファイル内に置いたままにし、AdHocAgent に管理させ、この章の規則に従います。ただし、番号はロックされていません。番号が別の値でなければならない理由がわかっている場合は、手で編集できます（[番号を手で編集する](#editing-the-numbers-by-hand)）。

```csharp
namespace com.my.company2
{
    /** packs
        <see cref='Point3'/>Ā                                       1 common | geo | 📍
        <see cref='Root'/>ÿ                                         0 common | base
    */
    /** project
        <see cref='MyProject'/>ǍŦƈŗč

        hosts
        <see cref='FrontendServer'/>ÿ
        <see cref='TrialClient'/>Ā

        connections
        <see cref='TrialConnection'/>ÿ
    */
    public interface MyProject{
        // ...
        interface TrialConnection : Connects<FrontendServer, TrialClient>{
            [l____________("📍|base|trial")/*Ā*/]    // /*Ā*/：この分岐の番号。AdHocAgent が書き込む
            [____________r("📍|trial")/*ÿ*/]
            struct Start{ }
        }
    }
}
```

pack の行では、10 進数の数値（`1`、`0`）が**ワイヤー ID** です。ワイヤー ID は、pack の前にワイヤーに載ります。ワイヤー ID を持つのは、分岐が送信する pack だけです。フィールドの型としてだけ使う pack の行にはワイヤー ID がなく、列挙型や定数セットの行も同じです。ワイヤー ID の後のテキスト（`common | geo | 📍`）は、pack の**タグ**を保持します。テーブルのこの部分は、常に自分のものです（[pack のタグ](#tags-of-a-pack)）。

<a id="a-wire-id-is-unique-on-a-connection"></a>
### ワイヤー ID は接続上で一意

受信器は pack をワイヤー ID で識別し、受信器は 1 つの接続に属します。このため、ワイヤー ID は、その pack を運ぶ各接続上で、両方向で一意である必要があります。それ以外の場所で一意である必要はありません：

- **pack は、そのすべての接続で 1 つのワイヤー ID を持ちます。** その pack を運ぶ各接続上で、ほかの pack はその ID を持ちません。
- **1 つの接続を一緒に通ることのない 2 つの pack は、同じ ID を持てます。** その結果、ID は小さいままで、ワイヤー上で少ないバイトしか使いません。プロジェクトが多数の接続のそれぞれに少数の pack を持つ場合、pack の総数がいくつでも、ID は 1 バイトのままです。
- **新しい ID は、空いている最小の ID です。** 空いているかどうかは、その pack が自身の接続上で出会う pack とトンネルについて判断します。拡張するプロジェクトの pack に出会う場合、ID はそれらの ID の最大値より上になります。これにより、拡張されるプロジェクトが成長して次の ID を使う余地が残ります。
- **トンネル**は、仮想接続、またはマルチプレクサーが中継する接続です。トンネルは同じ ID のプールから ID を受け取ります。この ID は、トンネルのフレームを運ぶ各接続上で一意です。AdHocAgent は、トンネル内の pack に、トンネル自体の接続上で番号を付けます。
- **ID 250 から 255** は、各接続で、生成されたコードが自分で作るサービス pack のために予約されています。
- **ID の幅は、プロジェクト全体で同じです。** 幅は、最大の ID が使うバイト数です。1 つの接続が 250 種類を超える pack とトンネルを運ぶまで、幅は 1 バイトです。プロジェクトが別のプロジェクトを拡張し、この制限を超えた場合、拡張されるプロジェクトの接続上でも 2 バイトの ID を書きます。しかし、拡張されるプロジェクト、またはそれを基にした別のプロジェクトから生成されたコードは、そこに 1 バイトを書きます。その結果、2 つの端は互いを理解できません。AdHocAgent は、各実行で、メッセージ `The pack ids take 2 bytes on the wire here and 1 in …` と、幅を決めている ID で警告します。これらの接続の両端を 1 つのプロジェクトから生成するか、ID を同じバイト数に保ちます。

```csharp
interface ClientToStore    : Connects<Client, Store>    { [l____________<Order>] [____________r<Invoice>] struct Start { } }
interface StoreToWarehouse : Connects<Store, Warehouse> { [l____________<Stock>] [____________r<Price>]   struct Start { } }

// ClientToStore 上で Order 0、Invoice 1。StoreToWarehouse 上で Stock 0、Price 1
```

pack が通る接続が 1 つ増えると、そこで同じ ID を持つ別の pack に出会うことがあります。その場合、2 つの pack の一方は、自分が通るすべての接続上で新しい ID を受け取る必要があります。たとえば、`Store` が `Client` にも `Price` を送信する場合、`ClientToStore` 上で `Invoice` と `Price` の両方が 1 を持ちます。新しい ID を受け取るのは、通る接続が少ないほうの pack です。そのほうが変わるホストが少ないからです。AdHocAgent は、何が変わったか、代わりにもう一方の pack を移動するにはどうするかを説明します：

<details>
<summary>AdHocAgent が表示する警告</summary>

```
[21:34:37 WRN] 2 packs meet on ClientToStore under one wire id 1: Invoice moved
  ┌─
  │ ClientToStore carries 2 packs that want the wire id 1. Its receiver tells packs apart by their id,
  │ so on ClientToStore only one of them can have it:
  │
  │     Price     your project   ✓ has 1
  │     Invoice   your project   ✗ moved to 2   - your hosts only: regenerate them
  │
  │ ✓ To give the id to another of them, edit your file and run again:  D:\work\Shop.cs
  │     • Invoice = 1:
  │            - <see cref='Invoice'/>Ā   2
  │            + <see cref='Invoice'/>Ā   1
  │            - <see cref='Price'/>Ă   1
  │            + <see cref='Price'/>Ă
  │       then Price gets a free id - your hosts only.
  │
  │ Packs that never go over one connection may share an id. Do not edit the files of the projects you extend: they are not yours.
  └─
```

</details>

ID が移動すると、その pack の各接続上でプロトコルが変わります。これらの接続のホストを再生成し、一緒にデプロイします。出会う pack は、別々のプロジェクト（2 つのライブラリ、またはライブラリと自分のプロジェクト）から来ることがあります。その場合、移動した pack は、その pack が属するプロジェクトとの互換性を失います。移動する pack の選び方と、移動を防ぐ方法は、[番号を手で編集する](#editing-the-numbers-by-hand)で説明します。

**出会う必要のない pack は分けておきます。** pack が 2 つの接続を通って 1 つのホストに届く必要がある場合、その pack は両方の接続で空いている ID を受け取ります。相手側のホストが異なる場合は、[マルチプレクサー](#multiplexing)がそれらに 1 つのポートを与えますが、接続は分けたままで、それぞれが独自の ID を持ちます。その結果、2 つのプロトコルの pack が 1 つのホストに届き、どの ID も移動しません。

<a id="identity-in-a-table-position-in-a-pack"></a>
### テーブルによる同一性、pack 内の位置

記述には 2 種類の項目があり、AdHoc はそれらを 2 つの異なる方法で識別します：

- **エンティティ**は、プロジェクトと、そのホスト、接続、Actor、状態、分岐、pack です。AdHoc はエンティティを**番号**で識別します。番号は、宣言の名前にも場所にも依存しません。IDE で pack の名前を変更しても、ホストをファイルの末尾に移動しても、接続を並べ替えてもかまいません。ワイヤー上では何も変わらず、[カスタムコード region](#deployment-and-smart-merge) 内でも何も変わりません。
- **フィールド**は番号を持ちません。AdHoc はフィールドを位置で識別します。ワイヤー上のフィールドの場所は、その種類と宣言の順序で決まります（[値がバイトになるしくみ](#how-values-become-bytes)）。これはプリミティブ型のフィールドにも当てはまります。pack のフィールドの順序を変えると、ワイヤー上では別の pack になります：

```csharp
class Position { float lat; float lon; }   // デプロイ済み
class Position { float lon; float lat; }   // ✗ 別の pack：古いピアは lon を lat として読む
```

レイアウトは[値がバイトになるしくみ](#how-values-become-bytes)で説明します。デプロイ済みのプロトコルにとってレイアウトが何を意味するかは、[プロトコルの進化](#evolving-a-protocol)で説明します。

![2 列の図。左の列には「番号付き - 同一性」という題があります。プロジェクト、ホスト、接続、Actor、状態、分岐、pack を並べています。各項目には小さな番号バッジがあります。注記は、これらの宣言の名前の変更、移動、並べ替えでは何も変わらないことを示しています。バッジから、番号をキーとして使う項目へ矢印が出ています。これらの項目は、pack のワイヤー ID、ホストの uid バイト、カスタムコード region です。右の列には「位置 - 順序」という題があります。フィールド float lat と float lon を持つ pack PositionV2 を示しています。矢印は、同じ順序のワイヤー上のバイト列 id、lat、lon へ向かいます。2 つのフィールドが場所を入れ替えると、バイト列は id、lon、lat を示し、マークがワイヤー上では別の pack であることを示します。](docs/img/dev-20-identity-vs-order.ja-JP.svg)

<a id="tags-of-a-pack"></a>
### pack のタグ

pack の行で番号の後にあるテキストはすべて、その pack の**タグ**を保持します。タグは、そこに書いた任意の単語、記号、絵文字です。分岐は pack をタグで選択できます。分岐の `KeepDoc` / `SkipDoc` パターンが、pack のドキュメントコメントと一緒にそのタグも検索するからです。検索の対象には、すべてのプロジェクトの pack テーブル内のタグが含まれます（[Pack Set](#pack-sets)）。その結果、pack に一度タグを付ければ、名前のリストなしで正しい接続に送信できます：

```csharp
    /** packs
        <see cref='BackendServer.ReplyInts'/>ă                      7 backend | 📊
        <see cref='BackendServer.ReplySet'/>Ą                       8 backend | 📊
        <see cref='FrontendServer.QueryDatabase'/>ā                 5 frontend | query | 🔍
    */
    // ...
        interface BackendConnection : Connects<FrontendServer, BackendServer>{
            [l____________("🔍")/*Ā*/]     // フロントエンドは 🔍 のタグが付いたものを送信する：QueryDatabase
            [____________r("📊")/*ÿ*/]     // バックエンドは 📊 のタグが付いたもので応答する：ReplyInts, ReplySet
            struct Start{ }
        }
```

パターンは部分文字列を検索します。このため、`base` は、ドキュメントコメントに単語「database」を含む pack も選択します。

AdHocAgent は、テーブルを再び書き込むときにタグを保ちます。例外は次のとおりです：

| 書いたもの | AdHocAgent が保つもの | 理由 |
|:--|:--|:--|
| ✗ `2024 sensors`：数字で始まるタグ | `sensors` | AdHocAgent は、pack の番号の後の数値をワイヤー ID として読みます。 |
| ✗ `raw <b>bytes</b>`：テキスト内の `<` | `raw`（`<` の前の部分） | `<` は、ドキュメントコメントの XML 要素を開始します。 |
| 先頭または末尾の空白、`/`、`*` | それらを除いたテキスト | これらは、コメントの埋め草文字です。 |
| 連続する複数の空白 | 1 つの空白 | AdHocAgent が単語をつなぎ直します。 |

✓ タグは、数字で始まらず、`<` を含まない単語として書きます。たとえば：`sensors | 2024`、`client | auth | 🔑`。

<a id="keeping-the-numbers-right"></a>
### 番号を正しく保つ

**IDE で名前を変更します。** IDE の名前変更機能は、宣言と一緒にテーブル内の `cref` も変更するので、番号はエンティティから離れません。手で名前を変更すると、その行はもう存在しない名前を参照し、次の実行は停止します：

```csharp
// ✗ class Point3 を手で Point に名前変更した。テーブルにはまだ次のように書かれている
        <see cref='Point3'/>Ā                                       1 common | geo | 📍
// "The numbers tables name what the description does not have: `<see cref='Point3'/>` (…)
//  Deleted? Their lines go. Renamed by hand? Rename it in the line too: the number is its identity, and a new one is a new entity."

// ✓ 行の名前も変更する：番号 Ā、ワイヤー ID、タグはそのまま残る
        <see cref='Point'/>Ā                                        1 common | geo | 📍
```

**エンティティは、その行と一緒に削除します。** エンティティを削除した後に残った行は、同じメッセージで実行を停止させます。このメッセージは、そのような行をすべてまとめて一覧にします。コンソールでは、AdHocAgent が選択を求めます：

- `1`：AdHocAgent はこれらの行を除いてテーブルを書き込み、実行は続きます。
- `2`：実行は停止し、名前を変更した行を自分で修正します。

スクリプトからの実行、`.cs~` 比較、読み取り専用ファイルでの実行は、停止して一覧を表示します。その後、行を手で削除します。分岐のマークは、その宣言と一緒に自動的に消えます。

**「整理」のために行を削除しないでください。** 行を削除すると、そのエンティティは新しい番号を持つ新しいエンティティになります。pack は新しいワイヤー ID を受け取ることがあり、ホストは新しい uid を受け取り、カスタムコード region は一致しなくなります。ほかの行が残っている間は、プロジェクト自体の行を削除できません。メッセージは「The numbers tables of X have no line for the project itself ... restore the line」です。

**1 つの番号を 2 つのエンティティに付けないでください。** 番号テーブルの行や `/*…*/` マークをコピーすると、同じ種類の 2 つのエンティティが同じ番号を持つことがあります。その場合、実行は終了コード 66 で停止します：「These have the same number …: … One is probably a copy of the other. …」。コピーの番号（番号テーブル内のその行、またはその `/*…*/` マーク）を削除します。次の実行で、コピーに新しい番号が付きます。このため、分岐をコピーするときは、そのマークを削除します。次の実行で、その分岐に空いている番号が付きます。

**プロジェクトの行を別のプロジェクトに決してコピーしないでください。** AdHocAgent は、1 つの番号を持つ 2 つのプロジェクトを拒否します：「The projects A, B have one number ... one is a copy of the other. Delete the number of the copy - its project line in the numbers table - and the next run gives it a new one.」。AdHocAgent は、新しいプロジェクトに初めて番号を付けるとき、その番号と、番号が表す日時を表示します（`MyProject is a new project: its number is ..., born 2026-10-04 08:44:30.167`）。メッセージは、この日時でプロジェクトを識別します。

**マージの後。** 1 つのファイルの 2 つの行が、同じワイヤー ID を付けることがあります。たとえば、行をコピーした後や、マージの両側が pack を追加したときに起こります。その場合、AdHocAgent は警告を表示し、ワイヤー ID を 1 つ保ち、ほかの pack に新しい ID を付けます。テーブルが同じエンティティを 2 回列挙している場合、または 1 つのエンティティに 2 つの番号を付けている場合は、実行が停止します（下の表）。

**ファイルを書き込み可能に保ちます。** 読み取り専用の記述が完全な番号テーブルを持つ場合、AdHocAgent はそのまま使います。新しい番号が必要な場合は、AdHocAgent がデータを送信する前に実行が停止します（「... is read-only, and its numbers tables need new lines ...」）。理由は、AdHocAgent が新しい番号をファイルに保存できないからです。次の実行で番号が再び付けられ、それが異なる値になることがあるため、前にビルドしたホストと後にビルドしたホストが互いを理解できなくなります。強制的に停止した実行は、ファイルを読み取り専用のまま残すことがあります（[`.cs` タスクの落とし穴](#pitfalls-of-the-cs-task)を参照してください）。

**テーブルは、記述と一緒にバージョン管理に入れます。** テーブルは記述の一部です。AdHocAgent は、記述が[拡張する](#reusing-descriptions)各プロジェクトのテーブルも管理し、その番号が変わるとそれらのファイルを再び書き込みます。

**プロジェクトインターフェイスのドキュメントコメントを、テーブル語で始めないでください。** テーブル語は、`packs`、`imported`、`project`、`hosts`、`connections`、`actors`、`states`、`roles` です。これらの 1 つが、プロジェクトインターフェイスの先頭のドキュメントコメントの最初の単語である場合、AdHocAgent はそのコメントをテーブルとして読みます。プロジェクト本体内の `/** ... */` は通常のドキュメントコメントです。

以前のバージョンの AdHocAgent は、pack、ホスト、接続、RPC メソッドの名前の後にマークを置きました。記述にそのようなマークがある場合、次の実行がそれらをテーブルに移すので、何もする必要はありません。

<a id="host-numbers-are-uids"></a>
#### ホストの番号は uid

ホストの番号は、そのホストの **`uid`** でもあります。uid は、ホストが[マルチプレクサー](#multiplexing)に発信するときに最初に送信する 1 バイトです。ここから 3 つの規則が生まれます：

- **ホストを追加しても、既存のホストは番号を保ちます。** その結果、現場のデバイスは、ビルドされたときのバイトを送信し続けます。拡張するプロジェクトのホストは番号を保ち、自分のホストはその後に続きます。たとえば、AdHoc プロトコル自体（ホスト 0 から 3）を拡張するプロジェクトは、ホストを 4 から始めます。
- **プロジェクトのホストは、拡張するプロジェクトと合わせて最大 256 です。** uid が 1 バイトだからです。1 つのマルチプレクサーに同じ uid で発信する 2 つのホストはエラーです。メッセージは「Delete the lines of every host but one in the hosts table, and the next run gives them free uids.」です。
- **廃止したホストは、その uid を空けます。** `TrialClient`（上の例の uid 1）とその行を削除すると、次の新しいホストが uid 1 を受け取ります。その後、まだ発信してくる古い試用デバイスは、新しいホストの接続に到着します。どのデバイスもその uid を送信しなくなるまで、廃止したホストの宣言を残します。接続を持たないホストも番号を保ちます（[プロトコルの進化](#evolving-a-protocol)）。

拡張するプロジェクトが、後から自分のホストの番号を使うホストを追加することがあります。その場合、拡張されるプロジェクトが優先されます。自分のホストは新しい番号を受け取り、AdHocAgent は警告を表示します。古いホスト番号のカスタムコード region 内のコードは、自動的には移動しません。次のデプロイは、このコードを region のないコードとして表示し、削除する前に確認を求めます。コードを新しい番号の region に移動します（[デプロイとスマートマージ](#deployment-and-smart-merge)）。

<a id="errors-that-stop-a-run"></a>
#### 実行を停止させるエラー

| エラー | 意味 |
|:--|:--|
| 「The numbers table line ... has no number after `/>`.」 | 行が番号を失った |
| 「The numbers tables name X twice: at ... and at ...」 | 1 つのエンティティに 2 つの行がある |
| 「... lists X, which is not numbered in a table. Remove the line.」 | テーブルに行を持たない項目（たとえば `TYPEDEF` や `Actor0`）の行がある |
| 「... lists X of the project Y: a project numbers only its own entities.」 | インポートしたプロジェクトのエンティティの行がある |
| 「... gives X n number(s), but it has m to number.」 | 番号の数が誤っている（通常は RPC メソッドの行） |
| 「... gives X no number. Only a pack or a virtual connection of an imported project is listed by its id alone.」 | このプロジェクトのエンティティに、ワイヤー ID があって番号がない行がある |
| 「X has the mark /\*...\*/ and the number ... in the numbers table ... Keep one of them.」 | 古い記述のマークがテーブルと異なる |
| 「The project X has n numbers after its name ... keep the one it was born with and delete the others.」 | プロジェクトのマークが複数ある |

<a id="editing-the-numbers-by-hand"></a>
### 番号を手で編集する

通常、AdHocAgent はすべての項目に自分で番号を付けます。手での編集は自分で下す判断であり、日常の作業ではありません。自動の番号が自分にとって正しい間は、番号を編集しないでください。ただし、テーブルは自分のファイル内のプレーンテキストなので、番号が別の値でなければならない理由を理解していれば、番号を変更できます。通常の理由は次のとおりです：

- **拡張するライブラリが新しい pack を得ます。** それは、自分の pack がすでに ID を使っている接続上です。ライブラリとの互換性を保ちたい場合です（[拡張するライブラリが pack を得たとき](#when-a-library-you-extend-gains-packs)）。これが最も多いケースです。
- **拡張する 2 つのプロジェクトの pack が、1 つの接続上で出会います。** そこでどちらが ID を保つかを選択します（[拡張する 2 つのプロジェクトが 1 つの接続上で出会うとき](#when-two-projects-you-extend-meet-on-one-connection)）。
- **2 つのプロジェクトが、それぞれ別々に番号を付けるワイヤー ID について合意する必要があります。** たとえば、1 つのコントラクトプロジェクトを拡張する 2 つのシステムです（[例：2 つのシステムの間のコントラクト](#example-a-contract-between-two-systems)）。
- **すでにデプロイ済みのピアが、ある ID で pack を送信します。** 記述はその ID を保つか、その ID を使う必要があります。
- **マージやコピー**によって 1 つの ID が 2 つの行に付き、どの pack がその ID を保つかを、AdHocAgent ではなく自分で選択したい場合です。

**自分のプロジェクトのテーブルを編集します。拡張するプロジェクトのテーブルは決して編集しないでください。** 拡張するプロジェクトは、多くの場合、自分のものではありません。ライブラリ、ベンダーのプロトコル、別のチームと共有するコントラクトなどです。そのテーブルを変更しないでください。理由は次のとおりです：

- 自分では管理していません。
- その所有者が変更することがあります。
- ほかのプロジェクトもそれを拡張でき、それらのホストはその番号をそのまま使います。

自分のプロジェクトは自分のものなので、番号はそこで変更します。自分の pack の行、またはセクション `imported packs, sent under an id of this project` です。インポートしたファイルは、所有者が書いたままにします。

**元のプロジェクトの pack の ID を保ちます。** インポートした pack を自分のプロジェクトの ID で送信することはできます。その ID を自分で書くか、AdHocAgent が pack をそこへ移動します。しかしその場合、ワイヤー上では、それはもう元のプロジェクトの pack ではありません。自分のホストと、元のプロジェクトからビルドしたすべてのホストは、この pack について互いを理解できません。インポートした pack に自分のプロジェクトの ID を付けるのは、自分のホストがその pack について元のプロジェクトのホストと決して出会わない場合だけにします。出会う場合は、次のセクションが示すように、自分の pack で衝突している ID を空けます。

<a id="when-a-library-you-extend-gains-packs"></a>
#### 拡張するライブラリが pack を得たとき

自分のプロジェクトが、自分のものではないプロトコルを使う必要があることはよくあります。たとえば、ベンダーのデバイスプロトコル、別のチームのライブラリ、別の組織が管理する公開標準です。その pack にはすでにワイヤー ID があり、稼働中のデバイスやプログラムがそれを送信しています。それらとの互換性を保つには、ライブラリを拡張し、必要な pack を追加します。ライブラリの pack を自分のプロジェクトにコピーしないでください。コピーは、ライブラリの ID ではなく、自分のプロジェクトの ID を受け取るからです。

自分の接続上の自分の pack は、ライブラリの pack と決して出会いません。ライブラリが何を追加しても、それらの ID がライブラリの ID と衝突することはありません（[ワイヤー ID は接続上で一意](#a-wire-id-is-unique-on-a-connection)）。pack が出会うのは、自分のプロジェクトの pack をライブラリの接続に載せたときです。この例では、その pack は `Alarm` で、ベンダーの `DeviceToCollector` に追加します：

```csharp
public interface MyProduct : com.vendor.Telemetry        // DeviceToCollector：Reading 0、Ack 1（ベンダーのデバイスが使う ID）
{
    class Alarm  { int level; }                          // ベンダーの接続上：AdHocAgent は、そこでのベンダーの ID より上の 2 を付ける
    class Status { int s; }                              // 自分の接続上：0。ベンダーの pack とは出会わない

    interface PanelToCollector : Connects<Panel, Collector> { [____________r<Status>] struct Start { } }
    interface DeviceAlarms : Modify<com.vendor.Telemetry.DeviceToCollector> { [l____________<Alarm>] struct Alarms { } }
}
```

ライブラリは、別個に変わり続けます。その後、その作成者が `DeviceToCollector` に `Calibrate` を追加し、その接続上でのライブラリの次の空き ID は 2 になります。しかし、そこでは自分の `Alarm` がすでに ID 2 を持っています。次の実行では、自分のファイル内の ID がそのまま残ります：

- `Alarm` は 2 を保ちます。
- AdHocAgent は、`Calibrate` を自分のプロジェクトの空き ID に移動します。

その結果、自分のプロジェクトは内部では一貫したままですが、`Calibrate` についてはベンダーのデバイスと互換性がありません。AdHocAgent は、この実行と、その後の各実行で、衝突を解決するまでこれを報告します：

<details>
<summary>互換性の喪失に関するレポート</summary>

```
[21:50:31 WRN] Compatibility with Telemetry is lost on DeviceToCollector: 2 packs want the wire id 2
  ┌─
  │ DeviceToCollector carries 2 packs that want the wire id 2. Its receiver tells packs apart by their id,
  │ so on DeviceToCollector only one of them can have it:
  │
  │     Alarm       your project   ✓ has 2
  │     Calibrate   Telemetry      ✗ moved to 3   - incompatible with Telemetry
  │
  │ ✓ To give the id to another of them, edit your file and run again:  D:\work\MyProduct.cs
  │     • Calibrate = 2, compatible with Telemetry again:
  │            - <see cref='com.vendor.Telemetry.Calibrate'/>3      in the section "imported packs, sent under an id of this project"
  │            - <see cref='Alarm'/>ÿ   2
  │            + <see cref='Alarm'/>ÿ
  │       then Alarm gets a free id - your hosts only.
  │
  │ ✓ Or let every pack keep its id: do not carry the packs of your project and Telemetry over one connection.
  │     Ids are unique on a connection only: on connections of their own all of them keep their ids.
  │     A host that must take them on one port lists those connections in a multiplexer ( Multiplex<(...)> ):
  │     the port is one, the connections stay apart, and each has its own ids. Their hosts on the other side must differ.
  │
  │ Packs that never go over one connection may share an id. Do not edit the files of the projects you extend: they are not yours.
  └─
```

</details>

<details>
<summary>ターミナルでのレポートの色</summary>

ターミナルでは、レポートに色が付きます：

| 項目 | 色 |
|:--|:--|
| 名前 | シアン |
| 保たれた ID と `✓` | 緑 |
| 移動した ID、`✗`、互換性の喪失、削除する行 | 赤 |
| 書き込む行 | 緑 |
| 注記 | 淡色 |

`NO_COLOR` は色をオフにします。`FORCE_COLOR` は、リダイレクトしたログでも色を保ちます。

</details>

互換性を保つには、自分のファイルでレポートの手順を実行します：

1. セクション `imported packs, sent under an id of this project` 内のライブラリの pack の**移動した行を削除します**。
2. **自分の pack の ID を空けます。** 番号の後のワイヤー ID を削除し（`<see cref='Alarm'/>ÿ`）、番号は残します。

次の実行で、AdHocAgent は ID がないことを検出します：

- ライブラリの pack は、ライブラリから ID を受け取ります。`Calibrate` は、ベンダーのデバイスと同じく 2 になります。
- 自分の pack は、新しい空き ID を受け取ります。`Alarm` は 3 になります。

次に、`Alarm` を送信または受信する自分のホストを再生成し、再びデプロイします。その ID が変わり、両端のホストは自分のものです。

- **両方の手順を実行する必要があります。** 移動した行だけを削除すると、自分の pack が ID を保ちます。その場合、次の実行はライブラリの pack を再び移動し、同じレポートを表示します。両方の手順を実行すると、レポートは表示されなくなります。
- **行よりもワイヤー ID を削除するほうが適切です。** 行のない pack は、AdHocAgent にとって新しい pack です。別の番号を受け取ることがあり、そのカスタムコード region 内のコードを移動する必要があります（[番号を正しく保つ](#keeping-the-numbers-right)）。ワイヤー ID だけを失った pack は、番号と region を保ちます。
- **ライブラリのファイルを変更しないでください。** それは自分のものではありません（[上記](#editing-the-numbers-by-hand)）。

<a id="when-two-projects-you-extend-meet-on-one-connection"></a>
#### 拡張する 2 つのプロジェクトが 1 つの接続上で出会うとき

プロジェクトは複数のほかのプロジェクトを拡張でき、それぞれが自身の pack に 0 から番号を付けます。各プロジェクトの pack がそれぞれ自身の接続を通る間は、すべての pack が ID を保ちます。2 つの接続上の 2 つの pack は、同じ ID を持てます。衝突が起こるのは、1 つの接続が両方のプロジェクトの pack を運ぶときだけです。その接続の受信器は各 pack を識別する必要があるので、そこで ID を保てる pack は 1 つだけです。たとえば、1 つの接続が `Alpha` の pack、`Beta` の pack、自分のプロジェクトの pack 1 つを運ぶ場合、3 つすべてが 0 を求めます：

<details>
<summary>1 つの ID を求める 3 つの pack に関するレポート</summary>

```
[21:40:15 WRN] Compatibility with Alpha and Beta is lost on GateToAlpha: 3 packs want the wire id 0
  ┌─
  │ GateToAlpha carries 3 packs that want the wire id 0. Its receiver tells packs apart by their id,
  │ so on GateToAlpha only one of them can have it:
  │
  │     Mine    your project   ✓ has 0
  │     Hello   Beta           ✗ moved to 2   - incompatible with Beta
  │     Ping    Alpha          ✗ moved to 1   - incompatible with Alpha
  │
  │ ✓ To give the id to another of them, edit your file and run again:  D:\work\Both.cs
  │     • Ping = 0, compatible with Alpha again:
  │            - <see cref='t.a.Alpha.Ping'/>1      in the section "imported packs, sent under an id of this project"
  │            - <see cref='Mine'/>ÿ   0
  │            + <see cref='Mine'/>ÿ
  │       then Mine gets a free id - your hosts only.
  │     • Hello = 0, compatible with Beta again:
  │            - <see cref='t.b.Beta.Hello'/>2      in the section "imported packs, sent under an id of this project"
  │            - <see cref='Mine'/>ÿ   0
  │            + <see cref='Mine'/>ÿ
  │       then Mine gets a free id - your hosts only.
  │
  │ ✓ Or let every pack keep its id: do not carry the packs of your project and Alpha and Beta over one connection.
  │     Ids are unique on a connection only: on connections of their own (AlphaLink, BetaLink) all of them keep their ids.
  │     A host that must take them on one port lists those connections in a multiplexer - interface Port : Multiplex<(AlphaLink, BetaLink)> { } -
  │     the port is one, the connections stay apart, and each has its own ids. Their hosts on the other side must differ.
  │
  │ Packs that never go over one connection may share an id. Do not edit the files of the projects you extend: they are not yours.
  └─
```

</details>

その接続上では、自分のプロジェクトは 2 つのライブラリのうち最大 1 つとだけ互換性を保てます。どちらにするかは自分で選択します。決めるには、そこで自分のプロジェクトが出会うホストを見ます。その pack について、デプロイ済みのホストが自分のホストと通信しているライブラリを選択します。選択は自分のファイルに書き、両方のライブラリのファイルはそのまま残ります。

通常は、レポートの最後の選択肢のほうが適切です。**マージする必要のないものはマージしないでください。** プロジェクトの ID は、そのプロジェクト自身の接続上では安全です。このため、各ライブラリの pack は、それぞれ自身の接続上に置きます。1 つのホストが 1 つのポートで両方のライブラリを受け入れる必要がある場合は、それらの接続を[マルチプレクサー](#multiplexing)に列挙します：

- ピアは 1 つのポートに発信します。
- 各ソケットの最初のバイトが、その接続を選択します。
- 各接続は自身の ID を保ちます。

その結果、各 pack は、そのライブラリが付けたワイヤー ID を保ちます。各ライブラリのデプロイ済みのデバイスは、自分のホストと引き続き連携して動作します。

手での編集のうち、最も頻繁に変更するのは pack の**ワイヤー ID** です。ワイヤー ID は、pack の番号の後の 10 進数の数値です。次の表は、その各編集が次の実行で何を起こすかを示します：

| pack の行で行うこと | 次の実行 |
|:--|:--|
| ワイヤー ID を削除し、番号は残す：`<see cref='Job'/>ÿ` | pack は、自身のすべての接続上で空いていて、出会うインポートした pack より上である最小の ID を受け取ります。番号とカスタムコード region はそのまま残ります。 |
| 出会うどの pack も持たない ID を書く：`<see cref='Report'/>Ā     9` | ID はそのまま残ります。この pack が通らない接続上では、ほかの pack がその ID を持つことができます。 |
| 共有する接続上で、プロジェクトの別の pack が持つ ID を書く | レポート「… packs meet on XY under one wire id 7」。より多くの接続を通る pack が ID を保ちます。ほかの pack は空き ID を受け取ります。それぞれについて、代わりにその pack に ID を与える行をレポートが示します。 |
| 共有する接続上で、拡張するプロジェクトが自身の pack に付けている ID を書く | 自分の ID はそのまま残り、インポートした pack は空き ID に移動します。AdHocAgent は、この ID をセクション `imported packs, sent under an id of this project` に書きます。その後、各実行が「Compatibility with … is lost」と報告し、互換性を回復する行を示します。 |
| 250 から 255 の ID を書く | これらの ID はサービス pack のために予約されています。pack は空き ID に移動し、AdHocAgent はレポートを表示します。 |

**番号**自体は、名前の後にある同一性のマークです。番号も同じ論理に従いますが、影響はより大きくなります。変更または削除した番号は、別のエンティティを作ります。新しい番号を持つ pack は新しいワイヤー ID を受け取ることがあり、ホストは新しい uid を受け取ることがあります。古い番号のカスタムコード region 内のコードは、手で移動する必要があります（[デプロイとスマートマージ](#deployment-and-smart-merge)）。番号を変更するのは、この章のメッセージが指示するとおりに番号を修復する場合だけにします。たとえば、コピーした行や、コピーしたプロジェクトの行を修復する場合です。

ワイヤー ID の変更は、プロトコルの変更です。バイトを変える各編集の後と同じく、その pack を送信または受信するすべてのホストを再生成し、一緒にデプロイします（[プロトコルの進化](#evolving-a-protocol)）。

<a id="pitfalls-of-the-numbers-tables"></a>
### 番号テーブルの落とし穴

| ✗ 悪い例 | ✓ 良い例 |
|:--|:--|
| 既知の理由なしに番号、ワイヤー ID、マークを変更する | AdHocAgent に管理させる。理由がある場合は手で編集する（[番号を手で編集する](#editing-the-numbers-by-hand)） |
| 宣言を手で名前変更し、行をそのまま残す | IDE で名前変更する。または行も名前変更する |
| 「整理」のために行を削除する | 行は、その宣言と一緒にだけ削除する |
| 状態または分岐を `/*…*/` マークごとコピーする | コピーからマークを削除する |
| タグ `2024 sensors` または `a <b>` を書く | `sensors \| 2024` |
| その uid を持つデバイスがまだ発信してくる可能性があるのに、ホストを削除する | どのデバイスもその uid を送信しなくなるまで、ホストの宣言を残す |
| 記述を読み取り専用にする、またはバージョン管理の外に置く | 書き込み可能にし、そのテーブルと一緒にコミットする |

---

<a id="evolving-a-protocol"></a>
## プロトコルの進化

*パイプライン：編集した記述 → **AdHocAgent `.cs~`：編集が波及するホスト** → ジェネレーター → 波及したホストのデプロイ*

デプロイしたプロトコルは変化し続けます。pack には新しいフィールドが加わり、対話には新しい状態が加わり、新しい種類のピアが現れます。AdHoc は、これらの変更のために pack のバージョンフィールドもフィールドのタグも使いません。この方法は、次の 2 つの事実によって機能します：

- **ワイヤーに載るものは記述が決めます。** ワイヤー上では、pack はワイヤー ID とその後に続くフィールドです。フィールドの位置は、フィールドの種類と宣言の順序で決まります。バイトの中には、記述のどの編集がそのバイトを作ったかを示すものは何もありません。このため、これらのバイトを変える編集は、別のプロトコルを作ります。その場合は、両端のホストを再生成し、一緒にデプロイします。
- **デプロイ済みで更新できない世代は編集しません。** ピアの新しい世代は、自身の接続を持つ**新しいホスト**です。このホストは、同じ記述の中で古いホストの隣に宣言します。古い世代は、元のままの状態を保ちます。

AdHoc がコードを生成する前に、`.cs~` タスクは、編集が波及するホストとその理由を示します。この章では、編集が何を変えるか、新しい世代を追加する方法、影響レポートの全体を説明します。

<a id="how-packs-and-peers-are-told-apart-on-the-wire"></a>
### ワイヤー上で pack とピアを区別するしくみ

ワイヤー上のデータを識別するものは 3 つだけで、そのどれも名前ではありません。

| 識別するもの | ワイヤー上 | 定義の場所 |
|:--|:--|:--|
| 次に続く pack | その**ワイヤー ID**。プロジェクト全体で固定のバイト数 | [番号テーブル](#numbers-tables) |
| どのフィールドがどれか | その**位置**。フィールドは宣言順に、シーケンスの中に並び、フィールドにタグはない | [値がバイトになるしくみ](#how-values-become-bytes) |
| 多重化ポートに発信したピア | 発信ホストの **uid**。1 バイトで、ソケットごとに 1 回 | [多重化](#multiplexing) |

その他のものはすべて記述と生成されたコードの中にとどまり、ワイヤーには載りません：

- pack、フィールド、ホスト、状態の名前
- コメント
- ファイル内の宣言の順序

番号テーブルは、各エンティティの同一性を保持します。このため、宣言を名前変更または移動しても、その宣言は番号とワイヤー ID を保ちます。

<a id="what-changes-the-wire-and-what-does-not"></a>
### ワイヤーを変えるものと変えないもの

| 編集 | ワイヤー上 | `.cs~` レポートが示す波及先 |
|:--|:--|:--|
| フィールドを追加または削除する（位置を問わない） | **別の pack** | その pack を送信または受信する各ホスト、およびその pack から組み立てた pack を処理する各ホスト |
| フィールドの型、範囲、長さの制限、varint エンコード、null 許容、またはそのフィールドの変換チェーンを変更する | **別の pack** | 同じホスト |
| pack またはフィールドのカスタム属性を変更する | 変化なし。属性は生成されたコードの定数になる | 同じホスト |
| 1 つのシーケンスの 2 つのフィールドが位置を入れ替える | **別の pack** | 同じホスト。ページに「In N packs fields changed places」と表示される |
| プリミティブ型のフィールドを、文字列、コレクション、pack 型のフィールド、または null 許容のフィールドより後ろに移動する | 変化なし。2 つのシーケンスは同じまま | ホストなし |
| pack の変換チェーンを変更する | その pack の**別のバイト** | 同じホスト（[変換チェーン](#transform-chains)） |
| 分岐が pack の送信を開始または停止し、その pack がワイヤー ID を得るか失う（表の下の注を参照） | **別の ID** | その pack を送信する接続のホスト |
| 列挙型または定数セットを変更する | **別の値** | それから組み立てた pack を処理する各ホスト、およびそれを定数として持つホスト |
| 接続、その Actor、またはその状態を変更する：分岐、遷移、タイムアウト、分岐の pack | **別の流れ**：ホストが何をいつ送信できるか | 接続の両方のホスト |
| ホストの宣言を変更する：その言語、その実装設定 | 変化なし | そのホスト |
| マルチプレクサーを変更する | 最初のバイトより後は変化なし | マルチプレクサーのポートを持つホスト |
| pack、ホスト、接続、Actor、または状態を IDE で名前変更する（番号はそのまま） | 変化なし。名前はワイヤーに載らない | そのエンティティのホスト。生成された名前が変わる |
| フィールドを名前変更する | 型と位置がそのままなら変化なし | その pack のホスト。フィールドには番号がないため、レポートは 1 つのフィールドの削除と 1 つのフィールドの追加を示す |
| ファイル内の宣言の順序を変更する（pack、ホスト、接続） | 変化なし | ホストなし |
| コメントを編集する | 変化なし | **ホストなし**。レポートは編集したコメントを別に一覧表示する |
| 分岐が pack の選択に使うコメントまたはタグを編集する（`KeepDoc` / `SkipDoc`、[Pack Set](#pack-sets)） | 分岐が別の pack を選択するようになった場合は、**別の ID と流れ** | 状態が変わった接続のホスト。レポートは、コメント自体もやはり別に一覧表示する |

pack がワイヤー ID を得るか失うと、他の pack とサービス pack は自身の ID を保ちます。その結果、新しい pack を受け取ることのないピアも、送信側を引き続き理解できます。例外が 1 つあります。最大の ID が 255 を超えると、プロジェクトのすべての ID が 2 バイトになります。

「波及する」とは、ホストの生成されたコードがそのエンティティから組み立てられるため、そのホストを再生成する必要があるという意味です。必ずしもワイヤーが変わったことを意味しません。たとえば、名前変更はそのエンティティのホストに波及しますが、古いピアと新しいピアは引き続き互いを理解できます。ワイヤーが変わった場合は、波及した各ホストを再生成し、そのピアと一緒にデプロイします。

<a id="the-order-of-fields-is-part-of-the-wire-format"></a>
#### フィールドの順序はワイヤー形式の一部

フィールドには番号もタグもありません。フィールドを識別するのはその位置です。ジェネレーターは、pack のフィールドを 2 つのシーケンスに分けます：

- 一方のシーケンスには、文字列、pack 型のフィールド、コレクション、null 許容のフィールドが入ります。
- もう一方のシーケンスには、単一のプリミティブ型のフィールド（数値、ブール値、列挙型、Value Pack）が入ります。

種類と幅が同じフィールドは、記述の中での順序を保ちます。正確なレイアウトについては、[値がバイトになるしくみ](#how-values-become-bytes)を参照してください。

```csharp
class Position { double lat; double lon; string note; }                // デプロイ済み

class Position { double lat; string note; double lon; }                // ✓ 変化なし：lon が文字列より後ろに移動しただけ
class Position { double lon; double lat; string note; }                // ✗ 別の pack：lat と lon が位置を入れ替えた
class Position { double lat; double lon; string note; float speed; }   // ✗ 別の pack：末尾であっても新しいフィールド
class Position { double lat; double? lon; string note; }               // ✗ 別の pack：null 許容の lon がもう一方のシーケンスに移る
```

> [!IMPORTANT]
> **プリミティブ型のフィールドも例外ではありません。** 1 つのシーケンスの 2 つのフィールドを入れ替えたとします。その場合、その pack を送信または受信する各ホストは、一方のフィールドの値をもう一方の位置で読みます。たとえば、デプロイ済みの pack で `float lat; float lon;` を入れ替えると、接続の両端は緯度を経度として読みます。

結果は次のとおりです：

- 1 つのシーケンスの 2 つのフィールドが位置を入れ替えると、その pack は**ワイヤー上で別の pack** になります。その pack を送信または受信する各ホストを再生成し、それらのホストを一緒にデプロイします。
- プリミティブ型のフィールドが文字列より後ろに移動しても、2 つのシーケンスは同じままで、何も変わりません。
- 新しいフィールドは、どの位置でも安全ではありません。新しいフィールドが加わると、その pack は別の pack になるためです。AdHoc は pack をその場で変更しません。世代が古いレイアウトを保つ必要がある場合、その世代は古い pack を保ちます（[新しい世代は新しいホスト](#a-new-generation-is-a-new-host)）。
- 記述を読みやすくするために、フィールドを新しい順序に並べることはできます（名前順、または意味ごとのグループ）。ただし、新しい順序はプロトコルを変えます。これは見た目だけの変更ではありません。コメントの編集はその逆です。コメントの編集は生成されたコードのドキュメントを変えますが、ホストの動作は何も変えません。

影響レポートは、シーケンス内の順序の変更をすべて pack の変更として扱います。特定の新しい順序が安全であることを証明しようとはしません。

<a id="a-new-generation-is-a-new-host"></a>
### 新しい世代は新しいホスト

ピアの第 2 世代は、pack のバージョンフィールドではありません。それは **2 つ目の接続**を持つ **2 つ目のホスト**です。次の例では、現場の車両はファームウェア 2.x または 3.x を持ち、記述には世代ごとに別のホストがあります。各ホストは、バックエンドへの自身の接続と自身の pack を持ちます。

<details>
<summary>例：1 つの記述にある 2 つの車両世代</summary>

```csharp
using org.unirail.Meta;

namespace com.fleet
{
    public interface FleetProtocol
    {
        class PositionV2   // ファームウェア 2.x のビルドに使われたもの
        {
            float lat;
            float lon;
        }

        class Position
        {
            double lat;
            double lon;
            float  speed;
        }

        class Alarm
        {
            string text;
        }

        ///<see cref = 'InJAVA'/>
        struct Fleet : Host { }          // バックエンド

        ///<see cref = 'InCS'/>
        struct VehicleLegacy : Host { }  // ファームウェア 2.x、現場でまだ稼働中

        ///<see cref = 'InCS'/>
        struct Vehicle : Host { }        // ファームウェア 3.x

        interface TelemetryLegacy : Connects<VehicleLegacy, Fleet>
        {
            [l____________<PositionV2>]
            struct Start { }
        }

        interface Telemetry : Connects<Vehicle, Fleet>
        {
            [l____________<(Position, Alarm)>]
            struct Start { }
        }

        interface FleetPort : Multiplex<(Telemetry, TelemetryLegacy)> { }
    }
}
```

</details>

`VehicleLegacy` と `Vehicle` は uid が異なるため、両方の世代が `Fleet` の同じポートに発信できます。マルチプレクサー `FleetPort` は、各ソケットをその世代の接続に渡します（[多重化](#multiplexing)）。マルチプレクサーがない場合、各接続は自身のポートを持ちます。

![1 つの記述にある 2 つの列。左は凍結された世代です。uid 1 のホスト VehicleLegacy、接続 TelemetryLegacy、pack PositionV2 があります。この列には錠前があり、注記は「デプロイ済み、編集しない。ここを編集すると現場のデバイスに波及する」です。右は自由な世代です。uid 2 のホスト Vehicle、接続 Telemetry、pack Position と Alarm があります。その注記は「自由に変更できる：フィールドの追加、型の変更、状態の追加」です。両方の接続は、バックエンドのホスト Fleet で終わります。そこでは、マルチプレクサー FleetPort を持つ 1 つのポートが各ソケットの最初のバイトを読み、そのソケットを TelemetryLegacy または Telemetry に渡します。凍結された列を囲む破線の枠には、「AdHocAgent .cs~ は VehicleLegacy を一覧に出してはならない」というラベルがあります。](docs/img/dev-21-generations.ja-JP.svg)

これによって得られるもの：

- **古い方言は凍結され、新しい方言は自由です。** `TelemetryLegacy` は、デプロイ済みのファームウェアのビルドに使われた pack と流れを保ちます。現場のデバイスを気にせずに `Telemetry` を変更できます。たとえば、そこから pack を削除する、状態を名前変更する、フィールドの型を変更する、といったことができます。
- **ハンドラーにバージョンの分岐がありません。** 各世代は自身の生成されたコードと自身の状態マシンを持つため、ハンドラーが相手側のファームウェアを問うことはありません。これは、最初の pack が届く前に、接続（または多重化ポート上の最初のバイト）が決めます。
- **廃止とは削除のことです。** 最後の古い車両を更新したら、`VehicleLegacy`、`TelemetryLegacy`、`PositionV2` を削除します。番号テーブルにあるそれらの行も削除します。行が残っていると、次の実行は停止します。次に、マルチプレクサーのタプルから `TelemetryLegacy` を削除します。他には何も変わりませんが、制限が 1 つあります（下記を参照）。

廃止の制限：マルチプレクサーは少なくとも 2 つの接続を列挙し、C# は要素が 1 つのタプルをコンパイルしません。この例では、`FleetPort` に `Telemetry` だけが残ります。マルチプレクサーを削除することもできません。現場の `Vehicle` デバイスは、自身の uid のバイトでソケットを開きます。マルチプレクサーのないポートは、そのバイトを pack の先頭として読みます（[多重化](#multiplexing)）。このようなポートでは、別の接続がそのポートに加わるまで、廃止した世代をタプルに残します。それまでは、その世代のホスト、接続、pack を凍結したまま、元の状態に保ちます。

凍結された世代が互換性を保つのは、それを何も編集しないからであって、各編集が慎重だからではありません。「何も」は文字どおりに受け取ってください。pack には、pack を保護するフィールドのタグがありません。フィールドを追加する、型を広げる、フィールドを別の順序に並べる、のいずれかを行うと、ワイヤーが変わります。次の 2 つの規則が、世代を凍結した状態に保ちます：

1. **凍結されたホストが送信または受信するものは、すべてそのホストと一緒に凍結されます。** これには、その接続、その状態、その pack が含まれます。これらの pack を組み立てている各 pack、列挙型、定数セットも含まれます。両方の世代が同じ pack を送信する場合、その pack は凍結された世代に属します。新しい世代がその pack を変更して使う必要がある場合は、新しい世代に新しい pack を与えます（ここでは、`PositionV2` の隣の `Position`）。
2. **各編集を、どこかに送る前にチェックします。** `AdHocAgent .\FleetProtocol.cs~` は、編集が波及するホストを一覧表示します。凍結されたホストが一覧にある場合、その編集は凍結された世代を変更しています。[パイプラインで凍結された世代を守る](#guarding-a-frozen-generation-in-a-pipeline)を参照してください。

```csharp
// ✗ 新しいファームウェアに速度が必要なので PositionV2 に追加する：VehicleLegacy に波及し、2.x のデバイスはすべての位置を誤って読む
class PositionV2 { float lat; float lon; float speed; }

// ✓ PositionV2 はデプロイ済みのまま。新しい世代は自身の pack を得る
class PositionV2 { float lat; float lon; }
class Position   { double lat; double lon; float speed; }
```

ホストの uid は安定しています。ホストを追加しても、既存のホストは番号を保つため、デバイスはビルド時のバイトを送信し続けます（[番号テーブル](#numbers-tables)）。ホストとその行を削除すると、その uid は空きになります。次の新しいホストは最小の空き uid を得ます。これは、空きになったばかりの uid の場合もあります。廃止した世代のデバイスがまだ発信してくる可能性がある場合は、どのデバイスもその uid を送信できなくなるまで、廃止したホストの宣言を残します。接続のないホストも番号を保ちます。

バックエンドにも同じ方法で世代を与えることができます。古いサーバーホストの隣に新しいサーバーホストを宣言し、それぞれに自身のマルチプレクサーを持たせます。1 つのポートが両方のホストを受け持ちます（[多重化](#multiplexing)）。

<a id="when-separate-generations-fit"></a>
#### 世代を分けることが適する場合

世代を別々のホストとして保つと、それらの生成されたコードは並んで存在します。まだ対応している世代ごとに、コードをビルドしてデプロイします。これは、範囲がわかっている対象に適します。出荷したデバイス、一覧にできるピア、自分で管理できる廃止日がある場合です。ほとんどのピアが不明で、その世代の数に制限がないオープンなエコシステムには適しません。そこでは、宣言の一覧（世代ごとに 1 つ）が際限なく増え続けます。

<a id="the-cs-impact-report"></a>
### `.cs~` 影響レポート

`.cs~` タスクは、記述をその前のバージョンと比較します。このタスクは、1 つの問い（**どのホストを更新する必要があり、その理由は何か**）に答える HTML ページを 1 つ書き出します。このタスクは何もアップロードせず、揮発性 UUID も必要としません。どちらのバージョンにも書き込みません。番号テーブルを読みますが、書き換えることはありません。スクリプト向けに、ページは同じ答えを JSON でも示します。

![左から右への流れ。2 つの記述の枠が 1 つの枠に入ります。1 つ目の記述の枠は「現在：FleetProtocol.cs とそのインポート」です。2 つ目は「前：ファイル、フォルダー、または内容が異なる最新のデプロイバックアップの .description フォルダー」です。それらが入る枠は「AdHocAgent .cs~：.cs タスクと同じパーサー、ローカル、アップロードなし」です。この枠には 2 つの出力があります。一方の出力はコンソールの枠で、「have to be updated (3): Fleet, Vehicle, VehicleLegacy」と表示します。もう一方の出力はページの枠「FleetProtocol.changes.html」で、4 つのタイル（update、new、removed、not reached）があります。ページの枠の下端には、「script id adhoc-impact：1 行の JSON」というラベルの非表示の帯があります。この帯から「CI スクリプト：jq / ConvertFrom-Json、凍結されたホストが update または removed にあれば失敗させる」という枠に矢印が向かいます。](docs/img/dev-21-impact-report.ja-JP.svg)

<a id="running-the-impact-report"></a>
#### 影響レポートを実行する

```text
AdHocAgent .\FleetProtocol.cs~
AdHocAgent .\FleetProtocol.cs~ .\v1\FleetProtocol.cs~
AdHocAgent .\FleetProtocol.cs~ D:\Deploy\FleetProtocol_7~
AdHocAgent .\MyProject.cs~ .\Library.cs .\reports
```

最初の引数は、末尾に `~` を付けた現在の記述です。その他の引数は `.cs` タスクと同じです。インポートする `.cs` または `.csproj` ファイルと、出力フォルダーになるフォルダーです。前のバージョンを指定することもできます。その他の引数のうち、`~` で終わる最初の引数が前のバージョンです。引数の一般的な規則は [AdHocAgent](#adhocagent) にあります。

AdHocAgent は、ページを `<output folder>/<description stem>.changes.html` に書き出します。出力フォルダーを指定しない場合は、作業ディレクトリに書き出します。コンソールは、判定ごとのホスト（空でない行だけ）とファイル名を表示します。

```text
  have to be updated (3): Fleet, Vehicle, VehicleLegacy

[16:55:18 INF] The report is in ./FleetProtocol.changes.html
```

表示されうる行は `new`、`have to be updated`、`removed`、`not reached` の 4 つです。この出力の後、AdHocAgent は既定のブラウザーでページを開きます。ただし、コンソール出力がリダイレクトされている場合（たとえば、スクリプトの中）は開きません。

<a id="how-the-previous-version-is-found"></a>
#### 前のバージョンを見つけるしくみ

| 前のバージョンの指定 | AdHocAgent が使うもの |
|:--|:--|
| ファイル、`...\FleetProtocol.cs~` | そのファイル。<br>現在の各インポートの前のバージョンは、前のファイルの隣にある同じ名前のファイルです。そのようなファイルがない場合、AdHocAgent はそのインポートを変更なしとして扱います |
| フォルダー、`...\v1~` | そのフォルダー内の、記述と同じ名前のファイル。AdHocAgent は、ファイルの場合と同じ方法でインポートを見つけます。<br>フォルダーにこのファイルがない場合、AdHocAgent はその `.description` サブフォルダー内のファイルを使います。このため、デプロイのバックアップフォルダーをそのまま使えます。<br>フォルダーにそのどちらもない場合、実行は停止します |
| `.description` フォルダー（直接、またはバックアップ内） | 記述と、そのインポートとして、そのフォルダー内の他の各 `.cs` ファイル。保存された記述は完全です |
| 指定なし | 最後のデプロイが保存した記述（下記を参照） |

各デプロイは、記述と、記述と一緒にコンパイルしたファイルを、そのバックアップの `.description` フォルダーにコピーします（[デプロイとスマートマージ](#deployment-and-smart-merge)）。`~` の引数がない場合、AdHocAgent は出力フォルダーと作業ディレクトリで、`<description stem>_<n>` という名前を持ち、`.description/<description file name>` を含むバックアップフォルダーを探します。最新のフォルダーは作成日時で見つけます。

ただし、デプロイの直後は、最新のバックアップはディスク上のファイルとまったく同じものを持つため、それと比較しても何も表示されません。このため、AdHocAgent は、`.description` が現在の記述とそのインポートと**異なる**最新のバックアップを使います。異なるバックアップがない場合は、最新のバックアップを使います。ページのヘッダーは、前のバージョンの出どころを「named on the command line」または「saved by the deployment backed up in ...」と示します。

`.description` を含むバックアップがない場合、実行は停止します（終了コード 1）。これは、たとえば以前のバージョンの AdHocAgent がバックアップを作った場合に起こります。メッセージは、AdHocAgent が探した場所とヒントを示します。ヒントは、前のバージョンを自分で指定すること（`AdHocAgent "<current>~" "<previous>~"`）です。

<a id="what-the-report-compares"></a>
#### レポートが比較するもの

`.cs` タスクのパーサーが、自分のコンピューター上で両方のバージョンを読みます。どちらかのバージョンを解析できない場合、生成の場合と同じように、レポートは停止します。レポートは、ジェネレーターが受け取るデータを比較します：

- ホスト（言語、実装設定、定数）
- pack（ワイヤー ID、変換チェーン、型・制限・エンコード・属性・順序を含む各フィールド、定数）
- 列挙型と定数セット、およびそのメンバー
- 接続、およびその Actor と状態
- 仮想接続とマルチプレクサー

IDE で名前変更したエンティティは番号を保つため、レポートはそれを削除と追加ではなく、名前変更として示します。レポートは、各宣言のテキストもトークン単位で比較します。このため、上の一覧に含まれない編集も示します。この比較では、空白、改行、コメントは数えません。レポートはコメントを別に比較し、コメントによってホストが更新対象のホストの一覧に入ることはありません。

<a id="what-makes-a-host-one-to-update"></a>
#### ホストが更新対象になる条件

ホストの生成されたコードの元になるものが 1 つでも異なる場合、そのホストを更新する必要があります。

| ホストへの波及経路 | 条件 |
|:--|:--|
| ホスト自体 | その宣言が異なる：言語、実装設定、その定数 |
| プロジェクト | プロジェクトの宣言が異なる（その基底リスト、プロジェクトレベルの定数）。これは各ホストに波及する |
| ホストが当事者である接続 | 接続、その Actor の 1 つ、またはその状態の 1 つが異なる |
| ホストが送信または受信する pack | pack が異なる。ホストは、pack を分岐で直接送信することも、別の pack の中に入れて運ぶことも、[trim](#trims) で生のバイトとして保持することもできる |
| ホストの pack を組み立てている型 | フィールドの型として使われる列挙型、定数セット、または pack が、どの深さであっても異なる |
| ホストの接続上の配信保証 | `Resumable` の宣言が異なる（[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp)） |
| ホストが中継する仮想接続 | ホストがトンネルのルート上にあり、仮想接続が異なる |
| ホストのポート上のマルチプレクサー | マルチプレクサーが異なる。そのポートに発信するホストには波及しない。そのホストは、ポートが他に何を受け持っていても、自身の uid でソケットを開く |
| 変更されていないエンティティでのホストの役割 | 分岐、Pack Set、または別の pack のフィールドが、そのエンティティをホストに新たにもたらす（`now handled`）か、もたらさなくなる（`no longer handled`）。または、ホストが以前は解析だけしていたものを、今はシリアル化する（`another role`） |

コメントはどのホストにも波及しません。一部の宣言は、それ自体はエンティティではありません。Pack Set、フィルターテンプレート、モディファイアー、型エイリアスです。これらは、それらを使って組み立てたエンティティを通じてホストに波及します。たとえば、編集した Pack Set は、分岐が新しい pack を得た状態として表示されます。編集したエイリアスは、制限が変わったフィールドとして表示されます。

各ホストは 1 つの**判定**を受けます。

| 判定 | コンソールの行 | 意味 |
|:--|:--|:--|
| `update` | have to be updated | 少なくとも 1 つの理由が既存のホストに波及する |
| `new` | new | 現在の記述がそのホストを追加する。その理由には、ホストと一緒に変わったエンティティだけが列挙される |
| `removed` | removed | 現在の記述に、そのホストがもうない |
| `not_reached` | not reached | どの理由もそのホストに波及しない |

<a id="the-report-page"></a>
#### レポートのページ

ページはダークテーマで、答えから始まります。その他の情報はすべて詳細で、ページはそれを折りたたみます。

1. **Header**：プロジェクト、日付付きの前のファイルと現在のファイル、前のファイルの出どころ。ヘッダーには集計もあります。
   - 更新対象のホスト（新しいホストと削除されたホストを含む）
   - 波及しないホスト
   - 変更されたエンティティ
   - 編集されたコメント

   ホストの元になるものが何も異なっていない場合、ページには「The two versions describe the same protocol」と表示されます。
2. **Hosts to update**：波及したホストごとに 1 つのタイル。最初に更新対象のホスト、次に新しいホスト、最後に削除されたホストが並びます。タイルは、ホストの言語とその判定を示します。理由の数と、ホストに波及する最初のエンティティも示します。フィールドが位置を入れ替えた場合は、それがいくつの pack で起きたかを注記が示します。
3. **Not reached**：変更が波及しないホストごとに 1 つのタイル。
4. **How it is decided**（折りたたみ）：判定を疑う読者のための、上記の規則。
5. **The details**（折りたたみ）：
	- *What changed, and whom it reaches*：変更されたエンティティと波及したホストのマトリックス。変更された各エンティティには、new、removed、renamed、changed のいずれかのバッジがあります。
	- *波及したホストごとのセクション*。その理由は、「The host itself」、「Connection ... · with ...」、「Constants and types」の下にグループ化されます。各理由は 1 枚のカードです。カードは次のものを示します。
	  - エンティティの種類
	  - その名前（名前変更の場合は旧 → 新）
	  - ホストがそれをどう使うか（「sends to Fleet over Telemetry」、「receives from VehicleLegacy over TelemetryLegacy」）
	  - 異なるプロパティ（値は旧 → 新、集合は − / +、順序は旧順序 → 新順序）
	  - 変更前と変更後を 1 行ずつ引用し、変更部分にマークを付けた宣言

	  エンティティ自体のテキストが同じままの場合、カードは変更の元になった宣言を示します。この宣言は、Pack Set、型エイリアス、またはテンプレートの場合があります。
	- *Changed, and reaching no host*：異なっているが、どのホストも送信、受信せず、ホストの元にもなっていないエンティティ。
	- *Other edited declarations*：Pack Set、テンプレート、モディファイアー、型エイリアス。
	- *Comments edited*（折りたたみ）：異なる語にマークを付けた、編集された各コメント。これらのコメントのためにホストを更新する必要はありません。

ページ上の各名前と各行番号は、**現在の**記述への `vscode://file/<path>:<line>:<column>` リンクです。このリンクは、その場所で VS Code を開きます。削除されたエンティティの場合、リンクは、まだ存在する最も近い外側の宣言に移動します。

たとえば、上記の世代の例を編集して、次の変更を加えたとします：

- `PositionV2` の `lat` と `lon` を入れ替える
- `Position` にフィールド `ushort heading` を追加する
- `Alarm` にコメントを追加する

この編集に対して、ページは次のことを行います：

- 更新対象として `Fleet`、`Vehicle`、`VehicleLegacy` を一覧表示する
- 1 つの pack でフィールドが位置を入れ替えたことを示す
- 「order of the primitive fields: lat, lon → lon, lat」を含む `PositionV2` のカードを示す
- `Alarm` のコメントを *Comments edited* の下に置く

凍結されたホスト `VehicleLegacy` が一覧にあるため、この編集を元に戻す必要があります。

<a id="the-report-for-scripts-the-adhoc-impact-json"></a>
#### スクリプト向けのレポート：`adhoc-impact` JSON

ページは、同じ答えを 1 行の JSON としても持っています。この JSON は、ページが表示しない要素の中にあります。

```html
<script type="application/json" id="adhoc-impact">{"project":"FleetProtocol","previous":"…\\v1\\FleetProtocol.cs","current":"…\\FleetProtocol.cs","update":["Fleet","Vehicle","VehicleLegacy"],"new":[],"removed":[],"not_reached":[],"hosts":[{"name":"Fleet","languages":["InJAVA"],"verdict":"update","reasons":[{"kind":"Pack","name":"PositionV2","what":"changed"},{"kind":"Pack","name":"Position","what":"changed"}]},…]}</script>
```

<details>
<summary>JSON のキー</summary>

| キー | 内容 |
|:--|:--|
| `project` | プロジェクトの名前 |
| `previous`、`current` | レポートが比較する 2 つの記述ファイルのパス |
| `update` | 更新する必要があるホストの名前 |
| `new` | 現在の記述が追加するホスト |
| `removed` | 現在の記述にもうないホスト |
| `not_reached` | 変更が波及しないホスト |
| `hosts` | 各ホスト：`name`、`languages`（たとえば `"InCS"`）、`verdict`（`update`、`new`、`removed`、`not_reached`）、`reasons` |
| `hosts[].reasons[]` | `kind`（たとえば `Host`、`Pack`、`Enum`、`Constants`、`Connection`、`Virtual connection`、`Actor`、`State`、`Multiplexer`、`Project`）、`name`（エンティティのパス。たとえば `Telemetry.Start`）、`what`：`changed`、`new`、`removed`、`renamed`。変更されていないエンティティの場合、`what` は `now handled`、`no longer handled`、`another role` のいずれか |

</details>

この要素は、独立した 1 行にあります。シリアライザーは JSON 内の `<`、`>`、`&` を `\u` エスケープとして書き出すため、JSON 内の何かが要素を早く終わらせることはありません。その結果、スクリプトは HTML パーサーなしで JSON を取得できます。

```shell
grep -o '<script type="application/json" id="adhoc-impact">.*</script>' FleetProtocol.changes.html | sed 's/<[^>]*>//g' | jq -r '.update[]'
```

```powershell
((Select-String -Path FleetProtocol.changes.html -Pattern '(?<=id="adhoc-impact">).*(?=</script>)').Matches[0].Value | ConvertFrom-Json).update
```

<a id="guarding-a-frozen-generation-in-a-pipeline"></a>
#### パイプラインで凍結された世代を守る

記述を変更するたびにレポートを実行します。凍結されたホストに波及することをレポートが示した場合は、ビルドを失敗させます。

```shell
AdHocAgent ./FleetProtocol.cs~ > impact.log    # リダイレクト：ブラウザーは開かない
grep -o '<script type="application/json" id="adhoc-impact">.*</script>' FleetProtocol.changes.html \
  | sed 's/<[^>]*>//g' > impact.json
jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json \
  || { echo "the frozen generation VehicleLegacy is reached"; exit 1; }
```

```powershell
AdHocAgent .\FleetProtocol.cs~ > impact.log
$impact = (Select-String -Path FleetProtocol.changes.html -Pattern '(?<=id="adhoc-impact">).*(?=</script>)').Matches[0].Value | ConvertFrom-Json
if ($impact.update + $impact.removed -contains 'VehicleLegacy')
{
    throw 'the frozen generation VehicleLegacy is reached'
}
```

`~` の引数がない場合、パイプラインには `.description` フォルダーを含むデプロイのバックアップが必要です。これらのバックアップがない場合は、最後にリリースした記述をリポジトリに保管し、それを前のバージョンとして指定します。

<a id="pitfalls-of-the-impact-report"></a>
#### 影響レポートの落とし穴

- **インポートを指定します。** レポートは両方のバージョンを解析します。このため、記述が他のプロジェクトを拡張している場合、レポートには `.cs` タスクと同じように、それらのファイルが必要です（[記述の再利用](#reusing-descriptions)）。

  ```text
  ✗ AdHocAgent .\MyProject.cs~                  .cs タスクと同じように停止する：拡張したプロジェクトのソースがない
  ✓ AdHocAgent .\MyProject.cs~ .\Library.cs
  ```

- **名前変更は番号テーブルを使います。** フィールドには番号がないため、レポートはフィールドの名前変更を常に削除と追加として示します。

  | 編集 | レポートの表示 |
  |:--|:--|
  | IDE で pack `Alarm` を `Warning` に名前変更する | `Alarm → Warning`、名前変更 |
  | 同じ名前変更で、`Alarm` の行を削除する | `Alarm` は削除、`Warning` は新規 |
  | フィールド `Alarm.text` を `message` に名前変更する | フィールド `text` は削除、`message` は追加 |

- **波及は非互換を意味しません。** IDE で `Alarm` を `Warning` に名前変更すると、レポートはそれを処理するホストを一覧表示します。それらのホストの生成された名前が変わるためです。しかし、ワイヤー上のバイトは同じままで、古い `Vehicle` のビルドは新しい `Fleet` と引き続き通信できます。`PositionV2` の `lat` と `lon` を入れ替えると、レポートはやはりホストを一覧表示しますが、今度は古いビルドと新しいビルドが互いを誤って読みます。レポートは、どのホストを再生成するかを示します。古いビルドと新しいビルドが接続上で通信できるかどうかを知るには、表[ワイヤーを変えるものと変えないもの](#what-changes-the-wire-and-what-does-not)を参照してください。
- **古い AdHocAgent のバックアップ**には `.description` がなく、前のバージョンとして使えません。代わりに、前のファイルを指定します：`AdHocAgent .\FleetProtocol.cs~ .\v1\FleetProtocol.cs~`。

---

<a id="reusing-descriptions"></a>
## 記述の再利用

*モデル：**プロジェクト ← それが拡張するプロジェクト** → ホスト → 接続 → Actor → 状態 → 分岐 → pack → フィールド*

記述を何もない状態から始める必要はありません。プロジェクトは、ほかのプロジェクトを丸ごと取り込むことも、そこから個々の接続や定数セットを取り込むこともできます。取り込んだものを変更することもでき、元のファイルは変更されません。AdHocAgent は 3 つのしくみをサポートします。

| しくみ | 宣言の形 | 行うこと |
|:--|:--|:--|
| **プロジェクトの拡張** | `interface MyProject : Library { }` | `Library` と、`Library` が拡張するプロジェクトの各ホスト、接続、マルチプレクサー、pack、列挙型、定数セットを取り込む |
| **個々の宣言のインポート** | プロジェクトの基底リストの `_<...>` | 接続を 1 つ追加する、または列挙型や定数セットを各ホストにブロードキャストする |
| **インポートした宣言の変更** | `class M : Modify<Target> { }` | pack のフィールドを編集する、列挙型や定数セットのメンバーを削除する、pack の属性を置き換える、ホストに言語と設定を追加する、接続に Actor と状態を追加する |

インポートした接続の状態から自分のプロジェクトの接続を組み立てることもできます。自分の接続から組み立てる場合と同じです（[接続](#connections)）。

<a id="extending-a-project"></a>
### プロジェクトの拡張

<a id="declaring-an-extension"></a>
#### 拡張を宣言する

ほかのプロジェクトを拡張するプロジェクトは、それらのインターフェイスを拡張する C# インターフェイスです。

```csharp
using org.unirail.Meta;

namespace com.my
{
    public interface MyProject : com.lib.Library
    {
        class Sample { long value; }

        ///<see cref = 'InJAVA'/>
        struct Metrics : Host { }

        interface ServerToMetrics : Connects<Server, Metrics>
        {
            [l____________<(Sample, Stamp)>]
            struct Start { }
        }
    }
}
```

- **AdHocAgent は、インポートしたソースを記述と一緒にコンパイルします。** それらのファイルを追加の引数として渡します。`.cs` ファイル、または `.csproj`（AdHocAgent はその `<Compile Include>` 項目を集めます）です。たとえば：`AdHocAgent .\MyProject.cs .\Library.cs`。プロジェクトのソースがない場合、実行は停止します：「... is not declared in the description files given to AdHocAgent. If an imported project declares it in a file of its own, pass that file too: AdHocAgent Main.cs Imported.cs」（[AdHocAgent](#adhocagent)）。
- **すべての宣言が取り込まれます。** 拡張されたプロジェクトのホスト、接続、マルチプレクサー、pack、列挙型、定数セットは、自分のプロジェクトの一部になります。拡張されたプロジェクトが拡張するプロジェクトも同じです。自分の接続は、自分のホストとインポートしたホストを結ぶことができます（上の `Connects<Server, Metrics>`。`Server` は `Library` のホストです）。自分の分岐は、インポートした pack（`Stamp`）を送信できます。
- **名前は合成全体で一意です。** インポートの後、2 つのホスト、2 つの接続、または接続とマルチプレクサーが同じ名前を持ってはいけません。同じ名前がある場合、実行は停止します：「The following hosts have duplicate names after importing '...' ... This is not allowed. Please rename or remove the duplicates to resolve the conflict.」接続モディファイアーは数えません。接続モディファイアーは、自分が変更する接続に本体を渡し、その後は消えます。このため、その接続と同じ名前を持つことができます：`interface Link : Modify<Tally.Link, Participant, Participant>`。生成されたコードは、接続を最初に宣言するプロジェクトでの、その接続の名前を使います。
- **pack は名前で比較されません。** `com.my.MyProject.Stamp` と `com.lib.Library.Stamp` は両方とも存在できます。この場合、`MyProject` の中では、単純名 `Stamp` は `MyProject` 自身の pack を意味します（C# の名前の隠ぺい）。このため、インポートした pack には完全な名前を使います。
- **合成全体で、ホストの各ペアに接続は 1 つです。** インポートした接続がすでに結んでいる 2 つのホストを、自分の接続で結ぶことはできません（[接続](#connections)）。
- **ルートは、実行する記述ファイルです。** その最初のトップレベルのインターフェイスが、AdHocAgent がコードを生成するプロジェクトです。ほかのインターフェイスはインポートされます（[記述ファイル](#the-description-file)）。

拡張するインターフェイスの中では、C# は型を期待するすべての場所で、インポートした型を単純名で見つけます：`Connects<Server, Metrics>`、`Modify<Stamp>`。ただし、ドキュメントコメントの `<see cref="..."/>` は、プロジェクトが拡張するインターフェイスの中を探しません。cref では、インポートした宣言の完全な名前を使います：`<see cref="com.lib.Library.Stamp.zone"/>`。

AdHocAgent は、実行するプロジェクトと、そのプロジェクトが直接またはほかのプロジェクトを通じて拡張する各プロジェクトの[番号テーブル](#numbers-tables)を管理します。インポートしたプロジェクトの番号が変わると、拡張するプロジェクトの実行は、インポートしたプロジェクトのファイルにも変更を書き込みます。AdHocAgent は、拡張しないプロジェクトのファイルは管理しません。そのようなファイルは、それを参照するコードがコンパイルできるようにするためだけに渡します。

<a id="numbers-across-the-imported-projects"></a>
#### インポートしたプロジェクトをまたぐ番号

インポートしたプロジェクトは自身の番号を保ちます。そのプロジェクトは独立していて、どのプロジェクトが自分を拡張するかを知りません。拡張するプロジェクトは、これらの番号を避けて自身のエンティティに番号を付けます。次は、この章の例が拡張するライブラリと、AdHocAgent がそれに付ける番号です。

```csharp
using org.unirail.Meta;

namespace com.lib
{
    /** packs
        <see cref='Client.Hello'/>Ă    0
        <see cref='Level'/>ă
        <see cref='Limits'/>Ą
        <see cref='Server.Info'/>ā     2
        <see cref='Stamp'/>ÿ           1
        <see cref='Trace'/>Ā
    */
    /** project
        <see cref='Library'/>Ťǅǥźč

        hosts
        <see cref='Server'/>ÿ
        <see cref='Client'/>Ā

        connections
        <see cref='Link'/>ÿ
    */
    public interface Library
    {
        enum Level { Low, High }

        struct Limits
        {
            const int MaxHops = 16;
            const int MaxZone = 24;
        }

        class Stamp
        {
            long time;
            int  zone;
        }

        [Zstd]
        class Trace
        {
            [D(+4_000)] string origin;
            int    hops;
        }

        ///<see cref = 'InCS'/>
        struct Server : Host
        {
            public class Info { string text; Level level; Trace trace; }
        }

        ///<see cref = 'InCS'/>
        struct Client : Host
        {
            public class Hello { string name; }
        }

        interface Link : Connects<Client, Server>
        {
            [L____________<Ready, Client.Hello>/*ÿ*/]
            struct Start { }

            [_____lr_____<Stamp>/*Ā*/]
            [____________r<Server.Info>/*ÿ*/]
            struct Ready { }
        }
    }
}
```

![上下に並んだ 2 つのパネル。上のパネル「Library」は、uid 0 のホスト Server と uid 1 のホスト Client を示します。また、id 0 の pack Hello、id 1 の Stamp、id 2 の Info、id のない Trace も示します。下のパネル「MyProject : Library」は、インポートしたホストを灰色で示し、その uid は保たれています。自分のホスト Metrics は、インポートしたホストの後の uid 2 を持ちます。インポートした pack は id 0 から 2 を保ちます。自分の pack Sample は id 2 を取ります。これは、Sample が ServerToMetrics 上で出会うインポートした pack である Stamp の id より上です。ライブラリは Trace を送信しません。MyProject は Trace を id 3 で送信し、セクション「imported packs, sent under an id of this project」に記載します。MyProject のプロジェクト行は、自身の番号と、その後に Library を上向きに指す 1 つのスロット番号を示します。](docs/img/dev-22-numbering-across-imports.ja-JP.svg)

上の `MyProject : com.lib.Library` にとっての意味は次のとおりです：

- **インポートしたホストと pack は番号を保ちます。** `Server` は uid 0 を、`Client` は uid 1 を保ちます。`ServerToMetrics` が `Stamp` を送信するとき、`Stamp` はワイヤー ID 1 を保ちます。
- **自分のホストは次の番号を受け取ります。** 自分のホスト `Metrics` は uid 2 を受け取ります。各プロジェクトは自身の接続、Actor、状態に番号を付けます。このため、`ServerToMetrics` は再び `ÿ` から始まります。
- **自分の pack は、出会うインポートした pack より上の、最小の空き id を取ります。** ワイヤー ID は接続上で一意です（[ワイヤー ID は接続上で一意](#a-wire-id-is-unique-on-a-connection)）。`Sample` は、インポートした `Stamp`（1）と並んで `ServerToMetrics` を通り、2 を取ります。この id は `Sample` が出会うインポートした pack の id より上なので、ライブラリには拡大する余地があります。接続がライブラリの pack を運ばない場合、その接続上の自分の pack は 0 から始まります。
- **元のプロジェクトが決して送信しないインポートした pack は、自分のプロジェクトの id を受け取ります。** ライブラリは `Trace` を `Info` のフィールドとしてだけ運びます。`ServerToMetrics` も `Trace` を送信すると、`Trace` は id 3 を受け取り、自分の pack テーブルはそれをセクション `imported packs, sent under an id of this project` に記載します：`<see cref='com.lib.Library.Trace'/>3`。
- **衝突した場合、自分のファイルに書かれた id は残ります。** 後で、ライブラリは、自分の pack も通る接続上で、これらの id の 1 つをライブラリ自身の pack に与えることがあります。この場合、AdHocAgent はインポートした pack を空き id に移し、この id を `imported` セクションに書き込みます。ライブラリのホストはライブラリが与える id を使うので、これらのホストとの互換性は失われます。AdHocAgent は、互換性を戻すまで、実行のたびにこれを報告します。また、自分のファイルで編集する行も示します（[拡張するライブラリが pack を得たとき](#when-a-library-you-extend-gains-packs)）。
- **拡大するライブラリは、自分のホストの番号を変えることがあります。** ライブラリの所有者が、自分のホストの番号を取るホストを追加すると、ライブラリが優先されます。自分のホストは警告とともに新しい番号を受け取ります。そのカスタムコードの region にあるコードを移す必要があります（[番号を正しく保つ](#keeping-the-numbers-right)）。

<a id="example-a-backend-extension-of-a-public-protocol"></a>
#### 例：公開プロトコルのバックエンド拡張

あるサービスには、ホスト `Client` と `Server` を持つ公開プロトコル `PublicApi` があります。サーバー側には、多くの場合、内部プロトコルも必要です。たとえば、イベントを記録し、アクセスをチェックするためです。これは 3 つの方法で記述できます：

1. **別の記述。** 外部プロトコルと内部プロトコルが pack を共有しない場合は、この方法が最適です。別々に生成した 2 つのプロジェクトが 1 つのプロセスにある場合、それらのランタイムライブラリには異なる名前空間が必要です（[ホスト、言語、生成されたコード](#hosts-languages-generated-code)）。
2. **`PublicApi` の拡張。** 2 つのプロトコルが 1 つの `Server` ホストで出会う必要がある場合は、この方法を使います。拡張の接続はインポートした `Server` を新しいホストと結び、生成された 1 つの `Server` が両方のプロトコルを処理します。
3. **1 つのコントラクトの 2 つの拡張。** 2 つのシステムが別々に存在して変化するが、1 つの接合部で出会う必要がある場合は、この方法を使います。[例：2 つのシステムの間のコントラクト](#example-a-contract-between-two-systems)を参照してください。

```csharp
using org.unirail.Meta;

namespace com.my
{
    public interface PublicApiWithBackend : PublicApi
    {
        ///<see cref = "InCS"/>
        struct Archive : Host { }

        class Event
        {
            public long   Time;
            public string Client;
            public string Action;
            public bool   Succeeded;
        }

        enum Level
        {
            Basic,
            Extended,
            Full
        }

        class CheckRequest
        {
            public string Client;
            public string Token;
        }

        ///<see cref = "InJAVA"/>
        struct Verifier : Host
        {
            public class Passed
            {
                public Level  Level;
                public string Client;
            }

            public class Failed
            {
                public string Client;
                public string Reason;
            }
        }

        interface ServerToArchive : Connects<Server, Archive>
        {
            [l____________<Event>]
            struct Start { }
        }

        interface ServerToVerifier : Connects<Server, Verifier>
        {
            [l____________<CheckRequest>]
            [____________r<(Verifier.Passed, Verifier.Failed)>]
            struct Start { }
        }
    }
}
```

拡張は 2 つのホストを追加します：C# の `Archive` と Java の `Verifier` です。また、インポートした `Server` からの 2 つの接続も追加します：

- `ServerToArchive`：この接続で、サーバーはイベントを送信します。
- `ServerToVerifier`：この接続で、サーバーはリクエストを送信し、検証側は 2 つの pack のどちらかで応答します。

拡張は、インポートしたファイルと一緒に実行します：`AdHocAgent .\PublicApiWithBackend.cs .\PublicApi.cs`。新しいホストは、`PublicApi` の 2 つのホストの後の 2 から番号を受け取ります。

<a id="example-a-contract-between-two-systems"></a>
#### 例：2 つのシステムの間のコントラクト

2 つのシステムは多くの場合別々に変化しますが、それでも 1 つの接合部では一緒に動作する必要があります。たとえば、プロダクトが仕事をします：サービスとそのワーカーです。運用システムはプロダクトを動かし続けます：プロダクトの部品をビルドし、配布し、プロダクトを新しいバージョンに更新します。ほとんどの時間、各システムは独立していますが、接合部（更新）では、2 つのシステムは 1 つとして動作する必要があります。

すぐに思いつく 2 つの記述は適しません：

- **両方のシステムに 1 つのプロジェクト。** 一方のシステムの変更のたびに、もう一方のシステムが再生成されます。また、プロダクトのホストは、使うことのない運用の知識を持つことになります。
- **2 つの独立したプロジェクト。** 接合部のプログラム（プロダクトと通信する運用ホスト）は、両方のプロジェクトの生成されたコードを必要とします。しかし、生成された 2 つのプロジェクトが 1 つのプロセスにあると、ランタイムライブラリで衝突します（[ホスト、言語、生成されたコード](#hosts-languages-generated-code)）。

解決策は、3 つ目の小さなプロジェクト、**コントラクト**です。コントラクトは、接合部の 2 つのホスト、それらの間の接続、この接続の pack だけを持ち、ほかには何も持ちません。各システムはコントラクトを拡張します。（プロジェクトは多くのプロジェクトを拡張でき、多くのプロジェクトが 1 つのプロジェクトを拡張できます。）

```csharp
// Contract.cs - 接合部、そして接合部だけ
namespace com.my
{
    public interface Contract
    {
        class Build    { long version; [D(+64)] string name; }
        class Accepted { long version; }

        ///<see cref = 'InJAVA'/>
        struct Engine : Host { }         // 接合部のプロダクト側

        ///<see cref = 'InCS'/>
        struct Console : Host { }        // 接合部の運用側

        interface ConsoleToEngine : Connects<Console, Engine>
        {
            [l____________<Build>]
            struct Start { }

            [____________r<Accepted>]
            struct Sent { }
        }
    }
}
```

```csharp
// Product.cs - プロダクト：自身のホストが Engine と結ばれる
public interface Product : Contract
{
    class Job { int id; }

    ///<see cref = 'InCS'/>
    struct Worker : Host { }

    interface EngineToWorker : Connects<Worker, Engine> { [____________r<Job>] struct Start { } }
}
```

```csharp
// Operations.cs - 運用：自身のホストが Console と結ばれる
public interface Operations : Contract
{
    class Command { int what; }
    class Report  { [D(+200)] string text; }

    ///<see cref = 'InCS'/>
    struct Node : Host { }

    interface NodeToConsole : Connects<Node, Console> { [____________r<Command>] [l____________<Report>] struct Start { } }
}
```

各システムは別々に実行、生成、デプロイします：`AdHocAgent Product.cs Contract.cs`、`AdHocAgent Operations.cs Contract.cs`。各システムは自身の側だけをデプロイします：`Product` は `Engine` と `Worker` を、`Operations` は `Console` と `Node` をデプロイします。

これで得られるもの：

- **プロセスごとに 1 つのプロジェクト。** `Engine` は `Product` のコードだけから、`Console` は `Operations` のコードだけからビルドされます。2 つのランタイムライブラリを持つプログラムはありません。
- **接合部の両側は、設計上ワイヤー上で一致します。** コントラクトの pack は、両方のシステムでコントラクトのワイヤー ID を保ちます（[インポートしたプロジェクトをまたぐ番号](#numbers-across-the-imported-projects)）。`Engine` でも `Console` でも、`Build` は 0、`Accepted` は 1 で、これは 1 つのファイルの 1 つのテーブルから来ます。
- **システムは別々に変化します。** `Operations` の新しいホスト、接続、pack は `Operations` だけを再生成し、プロダクトはその変更を見ません。両方のシステムが再生成されるのは、コントラクトが変わるときだけです。一方のシステム自身の pack は、もう一方のシステム自身の pack やコントラクトの pack と同じ id を持つことができます。たとえば、`Job`、`Command`、`Build` はすべて 0 です。これらのうち 2 つを運ぶ接続がないからです。
- **接合部が見えます。** 一方のシステムがもう一方のシステムについて知っていることは、すべて 1 つの短いファイルにあります。このファイルをレビューし、このファイルだけに対して[影響レポート](#the-cs-impact-report)を実行し、接合部の暗号をその接続に設定できます。
- **一度に 1 つのシステムを更新します。** バージョンをまたいで互換性を保つ必要がある部分は、コントラクトだけです。コントラクトは新しい pack で拡大します。コントラクトの pack に新しいフィールドを追加すると、ワイヤー上では別の pack になるからです。その後、両方のシステムを一緒に再生成してデプロイします（[プロトコルの進化](#evolving-a-protocol)）。

次の規則を守ります：

- **接合部の接続全体をコントラクトに入れます。** pack だけではありません。そうすると、AdHocAgent は 1 つの宣言から両端を生成します。
- **一方のシステムで、コントラクトの接続や pack に `Modify<>` を使わないでください。** 最上位のレイヤーが優先されるのは、そのレイヤー自身の生成の中だけです（[pack の Modify<>：属性を置き換える](#modify-for-packs-replacing-the-attributes)）。その結果、接合部の両側が一致しなくなります。コントラクト自体を変更します。
- **一方のシステムに合わせてコントラクトのファイルを編集しないでください。** そのテーブルが取り決めです。システムが何かを変更する必要がある場合は、自身のファイルで変更します。

**コントラクトが拡大しても、何も移動しません。** コントラクトが追加する pack は、コントラクトの接続上の次の空き id を取ります。各システムは自身の pack を自身の接続で送信するので、それらの id がコントラクトの接続上で衝突することはありません。たとえば、`ConsoleToEngine` に `Restart` を追加し、両方のシステムを実行します。`Engine` でも `Console` でも `Restart` は 2 で、`Job` と `Report` は自身の id を保ちます。

接合部が壊れるのは、システムが自身の pack をコントラクトの接続に載せた場合だけです。そのためには、システムはその接続に `Modify<>` を使う必要がありますが、これは上の規則で禁止されています。この場合、システムの pack は、コントラクトが後で新しい pack に与える id を持つことがあります。

レポートと修正は、新しい pack が増えるライブラリの場合と同じです（[拡張するライブラリが pack を得たとき](#when-a-library-you-extend-gains-packs)）。システムのファイルで、レポートの両方のステップを行います：

1. セクション `imported packs, sent under an id of this project` にあるコントラクトの pack の行を削除します。
2. システム自身の pack の行で、ワイヤー ID を削除し、`/>` の後の番号を残します。

次の実行で、コントラクトの pack は再びコントラクトの id を受け取り、システムの pack は新しい空き id を受け取ります。その後、この pack を送信または受信するシステムのホストを再生成してデプロイします。

<a id="a-layer-on-top-one-project-that-extends-both-systems"></a>
#### 上に載せるレイヤー：両方のシステムを拡張する 1 つのプロジェクト

一部のプログラムは、両方のシステムを同時に見る必要があります。たとえば、ダッシュボードはプロダクトのテレメトリを表示し、運用を制御します。そのようなプログラムには、両方のシステムを拡張する専用のプロジェクトを与えます。このプロジェクトで、プログラムから両方のシステムのホストへの接続を宣言します。

```csharp
// Board.cs - ダッシュボード：プロダクトと運用がその画面で出会う
public interface Board : Product, Operations
{
    ///<see cref = 'InTS'/>
    struct Screen : Host { }

    interface ScreenToEngine  : Connects<Screen, Engine>  { /* プロダクトのテレメトリ */ }
    interface ScreenToConsole : Connects<Screen, Console> { /* 運用のコマンド */ }
}
```

これで `Board` が最上位です。AdHocAgent が `Board` からコードを生成すると、両方のシステムの各ホストがコードを受け取り、`Screen` の接続も同様です。`Product` と `Operations` は、引き続き `Board` についても互いについても何も知りません。両者が出会うのは、その下にあるコントラクトの中だけです。次の点に注意します：

- **2 つのシステムがトップレベルで同じ名前を宣言すると、レイヤーでは 2 つの宣言に 1 つの名前しかありません。** たとえば、`Product` の `Heartbeat` と `Operations` の `Heartbeat` は、`Board` の生成されたコードで 1 つの名前になります。AdHocAgent はそこで停止し、どちらかの名前が変更されます。どちらのシステムももう一方を拡張しないので、名前が変更されるのは、`Board` の基底リストで 2 番目にあるプロジェクトの宣言です。[生成されたコードでのインポートした宣言の名前](#names-of-imported-declarations-in-the-generated-code)を参照してください。
- **cref は、プロジェクトが拡張するプロジェクトの中を探しません。** `Engine.Status` ではなく、`Product.Engine.Status` と書きます。
- **上に載せるレイヤーが下の宣言を使えるのは、その宣言が `public` の場合だけです。** `public` のない入れ子の `class` は C# では private で、上に載せるレイヤーはそれを名前で指定できません。
- **下の pack が上の接続を参照する必要がある場合、その参照は上のレイヤーが書きます。** たとえば、`Product` の pack のフィールドが `Board` の接続でストリーム送信されるとします：`[FromStream<IfSendingFrom<Engine, ScreenToEngine>>]`。`Product` はこの接続を知らないので、この属性は `Product` には置けません。`Board` は、その pack の `Modify<>` でこの属性を与えます。
- **ワイヤー ID は元の場所に残ります。** 今は `Board` の接続だけを通る `Product` の pack は、`Product` のテーブルの id を保ちます。`Board` はその pack をその id で送信します。`Product` のテーブルは、その上に組み立てられたプロジェクトによって変わることはありません。

<a id="a-port-of-a-host-whose-connections-come-from-two-systems"></a>
#### 2 つのシステムから接続が来るホストのポート

一方のシステムのホストが、もう一方のシステムのホストにサービスを提供することがあります。たとえば、`Operations` の各マシン上のホスト `Agent` は、そのマシンの負荷を `Product` のダッシュボードに送信します。また、これまでどおり運用から仕事を受信します。両方の接続に 1 つのポートを使うのが自然な選択です：DNS でのマシン名が 1 つ、そのファイアウォールの規則が 1 つで済みます。[マルチプレクサー](#multiplexing)を使うと、次の構成のように、1 つのポートで多くの接続を処理できます。

```csharp
// Operations.cs - Agent はすべてのマシンで動作する。Console がそれを操作する
public interface Operations : Contract
{
    ///<see cref = 'InCS'/>+-
    struct Agent : Host { /* その pack */ }
    ///<see cref = 'InCS'/>+-
    struct Console : Host { /* その pack */ }

    interface ConsoleToAgent : Connects<Console, Agent> { /* 仕事 */ }
}

// Board.cs - 両方のシステムの上のレイヤー
public interface Board : Product, Operations
{
    public struct Load { /* マシンの負荷の pack */ }

    interface ScreenToAgent : Connects<Product.Screen, Agent> { /* 負荷：ライブとその履歴 */ }

    /// <summary>Agent の 1 つのポート：ダッシュボードの負荷とコンソールの仕事。</summary>
    interface AgentPort : Multiplex<(ScreenToAgent, ConsoleToAgent)> { }
}
```

![2 つのシステムから接続が来るホストの 1 つのポート。プロジェクトは 3 つあります。下には、ホスト Engine を持つ Product と、ホスト Console と Agent を持つ Operations があります。上には、両方のプロジェクトを拡張するレイヤー Board があります。Board には、ホスト Screen、接続 ScreenToAgent、ScreenToAgent と ConsoleToAgent の上のマルチプレクサー AgentPort があります。両方の接続を見るのは Board だけです。Agent のポートは、最初のバイトが Screen.uid の Screen のソケットと、最初のバイトが Console.uid の Console のソケットを受け入れます。Screen と Agent は Board から生成されます。Agent が Board から生成されるのは、Board が宣言するマルチプレクサーで待ち受けるからです。Engine と Console は、それぞれ自身のシステムから生成されます。発信ホストのプロジェクトにはマルチプレクサーは必要ありません：各接続は、自身のホストの uid である id を運びます。](docs/img/dev-22-layer-mux.ja-JP.svg)

難しい点と、それぞれの解決策：

| 難しい点 | 解決策 |
|:--|:--|
| `ScreenToAgent` は `Product` のホストと `Operations` のホストを結びます。どちらのシステムももう一方を見ません。また、見ることもできません。プロジェクトは、どのプロジェクトが自分を拡張するかを知らないからです | レイヤーが接続を宣言します。両方のシステムを見るプロジェクトはレイヤーだけだからです |
| マルチプレクサーは、そのポートが処理する各接続を列挙します。このため、マルチプレクサーはそれらすべてを見る必要があります | レイヤーは `AgentPort` も宣言します。<br>`AgentPort` は、下のプロジェクトの接続（`ConsoleToAgent`）をそのまま列挙します。マルチプレクサーは、自分のプロジェクトが拡張するプロジェクトの接続を列挙できるからです |
| 待ち受けるホストのコードにはマルチプレクサーが必要です：その接続のプールと、最初のバイトを接続に変える `AgentPort` です | AdHocAgent は `Agent` をレイヤーから生成します。1 つのプロセスは 1 回の生成のコードを持つので、`Agent` はすべてレイヤーから来ます。<br>`Agent` のルートをレイヤーから設定し、`Operations` のデプロイ指示ファイルにあるその行に `⛔` を付けます。2 回の生成が 1 つのフォルダーに書き込むと、互いに上書きします |
| 各発信ホストは、まず自身のホストの uid を送信します。発信ホストはそれぞれ自身のシステムから生成され、それらのシステムは `AgentPort` を見ません | マルチプレクサーの有無にかかわらず、各接続はそのバイトを運びます：`id`（Rust、Swift、C、C++ では `MUX_ID`）は、コードの生成対象のホストの uid です。<br>ほかのプロジェクトを拡張するプロジェクトは、そのプロジェクトの uid を保ちます。このため、`Operations` から生成された `Console` は、`Board` の `AgentPort` が期待するバイトを送信します。<br>ポートが多重化されているという情報を `Console` のクライアントが受け取るのは、デプロイ時だけです（`mux: true`。[多重化ポートの配線](#wiring-a-multiplexed-port)を参照してください） |
| `Screen` は `Product` の接続を持ち、今はレイヤーの接続も 1 つ持ちます | AdHocAgent は `Screen` もレイヤーから生成します。`Product` のデプロイ指示ファイルにある `Screen` の行には `⛔` が付きます |
| レイヤーは、インポートしたホストの言語を構成します。ここでは、`Screen` が `Load` の pack をオブジェクトに変えます | ホストの `Modify<>` を使います（[インポートしたホストを変更する](#modifying-an-imported-host)）。<br>モディファイアーの最後の言語マーカーは、モディファイアーが名前を挙げないホストの各 pack の既定値になります。このため、最後はホスト自身の既定値で終えます（ホストがほかの pack を抽象のままにする場合は `<see cref='InTS'/>--`）。そうしないと、ホストのほかの pack の実装が変わります |
| 2 つのシステムがトップレベルで 1 つの名前（`Heartbeat`）を宣言します | AdHocAgent は停止します。レイヤーの基底リストで 2 番目にあるプロジェクトの宣言の名前が変更されます |

レイヤーに関与しないホストは、引き続きそれぞれ自身のシステムから生成されます。`Product` の変更は `Product` とレイヤーを再生成しますが、`Operations` は再生成しません。ポートは `Agent` の 1 つのポートのままです。`Agent` は、マルチプレクサーが列挙する各接続の当事者だからです。

> [!NOTE]
> [中継される接続](#relayed-connections-in-a-multiplexer)は形が異なります。そこでは、共有ホストは列挙された接続の当事者ではなく、接続のバイトをトンネルで運びます。ここでは、`Agent` はそのポート上の各接続の当事者で、何も中継されません。

<a id="names-of-imported-declarations-in-the-generated-code"></a>
#### 生成されたコードでのインポートした宣言の名前

生成されたコードは、インポートしたプロジェクトの宣言に、その宣言がルートにあるかのように名前を付けます。たとえば、`AdHocProtocol` の `Server.Info` は、それをインポートする各システムで `Server_.Info` になり、`new_Server_Info`、`send_Server_Info`、`OnReceiveD.Server_Info` を伴います。その結果、名前はどのプロジェクトがルートかに依存しません。システムの上にレイヤーを載せても、そのシステムの手書きのコードの名前は 1 つも変わりません。

1 回の実行の 2 つのプロジェクトが、トップレベルで同じ名前を使うことがあります。たとえば、pack、ホスト、接続に、2 つの `Heartbeat` や 2 つの `Status` がある場合です。生成されたコードでは、これらは 1 つの名前になるので、AdHocAgent は停止します。もう一方のプロジェクトを拡張するプロジェクトが、自分の宣言の名前を変更する必要があります。拡張されたプロジェクトは、どのプロジェクトが自分を拡張するかを知らないからです。どちらのプロジェクトももう一方を拡張しない場合（ルートが両方を拡張する場合）、ルートの基底リストで最初にあるプロジェクトが名前を保ちます。

コンソールでは、AdHocAgent は名前を提案します：古い名前の前にプロジェクトの名前を付けた名前です。たとえば `OperationsHeartbeat` です。その後、すでに使われている名前を持つ Actor の場合と同じように、宣言とその各参照の名前を変更します（[Actor、状態、分岐](#actors-states-branches)）。その結果、ジェネレーターは一意の名前だけを受け取り、何も名前を変更しません。

生成されたファイル内の自分のコードの region にも、そのプロジェクトのマークがあります。AdHocAgent はこのマークを、この実行のインポートの中での位置からではなく、プロジェクトの名前から作ります。ただし、region の id が変わることはあります：たとえば、宣言をほかのプロジェクトに移した場合や、プロジェクトの名前を変更した場合です。この場合、デプロイは自分のコードを自動的に移します。

そのために、デプロイは古いファイルの、id を失った region を取り出します。それらを、ファイル内の順序で、タイトルによって、新しい id を受け取った新しいファイルの region と対にします。その後、各 region のコードをその対に入れます。ログはそのような移動をそれぞれ記載します。対が見つからない region がある場合、デプロイはこれまでどおり停止し、その region のコードを示します。

<a id="importing-single-declarations-with-_"></a>
### `_<>` で個々の宣言をインポートする

プロジェクトの基底リストには、拡張するプロジェクトと並んで `_<...>` 項目を置くことができます。各項目は、取り込む 1 つの宣言、または C# のタプルにまとめた多くの宣言を指定します。1 つの型は括弧なしで書きます：✓ `_<A>`、✓ `_<(A, B)>`、✗ `_<(A)>`。最後の形は要素が 1 つのタプルで、C# はそれをコンパイルしません。AdHoc 自身の記述からの例：

```csharp
	public interface AdHocProtocol :
        _<
            AdHocProtocol.Agent.Project.Host.Pack.Field.DataType //定数セット DataType をすべてのホストに伝える
        >{
```

AdHocAgent は項目を左から右へ処理します。プロジェクトレベルの `_<>` が何をするかは、それが指定するものによって決まります。

| `_<T>` が指定するもの | 効果 |
|:--|:--|
| 列挙型または定数セット | `T` が 1 つのホストで宣言されていても、AdHocAgent はそれをプロジェクトの**各**ホストにブロードキャストします。<br>プロジェクトレベルで宣言された列挙型と定数セットは、`_<>` なしで各ホストに届きます。`_<>` が重要なのは、上の `DataType` のように、ホストで宣言された列挙型や定数セットの場合です。[定数と列挙型](#constants-and-enums)を参照してください |
| 接続 | AdHocAgent はその接続をプロジェクトに追加します。その 2 つのホストは、プロジェクトのホストである必要があります：自分のホスト、または拡張するプロジェクトのホストです。<br>ホストがプロジェクトに入るのは、そのホストを宣言するプロジェクトと一緒の場合だけです。接続のホストが、拡張しないプロジェクトから来る場合、実行は停止します：「The connection … joins the host … of the project …, which … does not extend」 |
| ホスト | 警告「The project ... imports the host ... (...): a project imports enums, constants sets, connections and projects, so the host is left out. A host takes part through the connections that name it.」とともに無視されます |
| pack | 同様のメッセージとともに無視されます。ほかのプロジェクトの pack にインポートは必要ありません：送信するには、自分の状態のどれかの分岐でその pack を指定します |
| プロジェクト | 警告「The project … names the project … in `_<…>` (…): that takes nothing. A project takes another one by extending it」とともに、何も起こりません |

プロジェクト上の `X<...>` は、プロジェクト自身または拡張されたプロジェクトが持ち込む宣言を削除します。AdHocAgent は、拡張されたプロジェクトをプロジェクトにマージした後で、これを行います：

- `interface App : Lib, X<Lib.Base>` は接続 `Lib.Base` を削除します。
- `X<Lib.Watch>` はホストと、そのホストを結ぶ各接続を削除します。
- `X<Lib.Codes>` は、列挙型または定数セットを、各ホストへのブロードキャストから削除します。

自分のプロジェクトのホストでも完全な名前を書きます。C# は基底リストをインターフェイスの本体の外で解決するからです。

```csharp
public interface App : Lib, X<Spare>     { struct Spare : Host { } }   // ✗ Spare が見つからない
public interface App : Lib, X<App.Spare> { struct Spare : Host { } }   // ✓
```

<a id="modifying-imported-declarations-modify"></a>
### インポートした宣言を変更する：`Modify<>`

**モディファイアー**は、`org.unirail.Meta.Modify<Target>` を実装する自分の宣言です。モディファイアーは、`Target` 自身の宣言に変更を書いたかのように、`Target` をその場で変更します。`Target` を宣言するファイルには触れません。モディファイアー自体は、プロトコルが送信する pack ではありません：分岐では対象を指定し、モディファイアーは決して指定しません。pack、pack ヘッダー、列挙型、定数セットのモディファイアーは pack テーブルに行を持ちますが、ワイヤー ID は持ちません。ホストや接続のモディファイアーは行を持ちません。

| 対象 | モディファイアー | 変更できるもの |
|:--|:--|:--|
| pack | `class M : Modify<Pack> { }` | フィールドの追加、削除、置き換え。<br>属性のセット全体の置き換え |
| pack ヘッダー | `class M : Modify<Header> { }` | そのフィールドと、それが入れられる pack。[pack から pack を組み立てる](#building-packs-from-packs)を参照してください |
| 列挙型または定数セット | `class M : Modify<Set> { }` | メンバーの削除 |
| ホスト | プロジェクト内に直接置く `struct M : Modify<Host> { }` | 言語と実装設定の追加。[ホスト、言語、生成されたコード](#hosts-languages-generated-code)を参照してください |
| 接続 | プロジェクト内に直接置く `interface M : Modify<Connection> { … }`、`Modify<Connection, L, R>` | Actor、RPC メソッド、その Actor0 の状態の追加。<br>状態の削除。<br>属性のセット全体の置き換え。<br>そのホスト：[接続の Modify<>](#modify-for-connections) を参照してください |

モディファイアーは合成全体で宣言を変更し、この宣言を使ってビルドされた各ホストがその変更を見ます。フィールドや属性の編集は、その pack を送信または受信する各ホストのワイヤーを変えます。デプロイする前に、[影響レポート](#evolving-a-protocol)を実行します。

状態は変更できません。状態が `Modify<State>` を実装すると、実行は停止します（終了コード 22）：「The state '…' modifies the state …: a state is not modified. Write the branch into that state itself. To a connection you do not own add a state, an actor or an RPC method with a connection modifier」。ほかのホストのペアの間にある自分の接続は、インポートした接続の状態をコピーすることもできます（[接続](#connections)）。

<a id="modify-for-packs-fields"></a>
#### pack の Modify<>：フィールド

pack モディファイアーはクラスです。そのドキュメントコメントと基底リストは、対象にどのフィールドを追加し、対象からどのフィールドを削除するかを示します。

| モディファイアーに書くもの | 対象への効果 |
|:--|:--|
| `/// <see cref="Some.Pack.field"/>+`（または記号なし） | そのフィールドを追加する |
| `/// <see cref="Some.Pack.field"/>-` | そのフィールドを削除する。対象自身のフィールドを削除するには、対象を通じてそのフィールドを指定します：`<see cref="Target.field"/>-` |
| `/// <see cref="Some.Pack"/>+`、または基底リストの `_<Some.Pack>` | `Some.Pack` のすべてのフィールドを追加する |
| `/// <see cref="Some.Pack"/>-`、または基底リストの `X<Some.Pack>` | 対象が `Some.Pack` から持つフィールドを削除する。継承したものも、前に追加したものも対象です（[pack から pack を組み立てる](#building-packs-from-packs)） |

`<see cref/>` の後の `+` と `-` は**ドキュメントコメントのマーカー**で、pack のタグではありません。追加されたフィールドは対象自身のフィールドの後に置かれ、フィールドの順序がワイヤー上の順序です。対象に同じ名前のフィールドがすでにある場合、新しいフィールドは対象のフィールドをその位置で**置き換えます**。フィールドはすべてのレイヤーにわたって蓄積されます：インポートのチェーンの各プロジェクトが自身のフィールドを追加できます。

```csharp
using org.unirail.Meta;

namespace com.my
{
    public interface MyProject : com.lib.Library
    {
        class Sample { long value; }

        class WideZone { long zone; }

        /// <see cref="com.lib.Library.Trace.origin"/>+
        class StampMore : Modify<Stamp>, _<Sample> { }   // origin を追加し、次に value を追加する

        /// <see cref="WideZone.zone"/>+
        class StampWide : Modify<Stamp> { }              // zone はその位置で long になる

        /// <see cref="com.lib.Library.Trace.hops"/>-
        class TraceCut : Modify<Trace> { }               // Trace から hops がなくなる

        ///<see cref = 'InJAVA'/>
        struct Metrics : Host { }

        interface ServerToMetrics : Connects<Server, Metrics>
        {
            [l____________<(Sample, Stamp)>]
            struct Start { }
        }
    }
}
```

これらのモディファイアーにより、ライブラリの `Stamp { long time; int zone; }` は、`time`、`zone`（今は `long`）、`origin`、`value` としてワイヤーに載ります。これは、ライブラリの `Client` と `Server` を含め、合成の各ホストに当てはまります。`Trace` は `hops` なしでワイヤーに載ります。多くのモディファイアーが 1 つの対象のフィールドを編集できます。

pack モディファイアーの本体で宣言されたフィールドと定数も、同じ方法で追加されます。それらは、モディファイアーの参照と基底リストが持ち込むフィールドの前に来ます。たとえば、`class RM : Modify<Reading> { string v; }` は、`Reading.v` をその位置で文字列にします。

<a id="modify-for-packs-replacing-the-attributes"></a>
#### pack の Modify<>：属性を置き換える

[変換チェーン](#transform-chains)と [trim](#trims) は、それらが属する宣言の属性です。インポートの場合、ベースプロジェクトの作成者は、自分のプロジェクトが存在する前にそれらを設定したので、後で追加する接続を指定できませんでした。モディファイアーを使うと、後のレイヤーがそれらを再び宣言できます。**フィールドはマージされ、属性は置き換えられます。**

| モディファイアーが宣言するもの | 対象の属性の結果 |
|:--|:--|
| 置き換え可能な属性なし | 変更なし |
| 1 つ以上の置き換え可能な属性 | モディファイアーの属性そのもの：セット全体が置き換えられ、マージされることはない |
| `[ClearAttributes]` | 空 |

「置き換えられる」とは、モディファイアーがセットへの変更ではなく、セット全体を与えるという意味です。

```csharp
// ライブラリ内
[Zstd, ChaCha20]
class Report { string text; }

// ✗ 拡張内で「もっと強く圧縮する」つもりの例：セットは [Zstd(9)] になり、Report はもう暗号化されない
[Zstd(9)]
class ReportChain : Modify<Report> { }

// ✓ 残すステージをすべて書き直す
[Zstd(9), ChaCha20]
class ReportChain : Modify<Report> { }
```

この章のライブラリでは、`Trace` は `[Zstd]` と宣言されています。拡張は、それにより高い圧縮レベルを与えます。

```csharp
        // MyProject : com.lib.Library 内
        [Zstd(9)]
        class TraceChain : Modify<Trace> { }
```

セット全体が置き換えられるのは、属性リストに順序があり、各属性の位置に意味があるからです。チェーンは全体としてだけ意味を持ちます。このため、チェーンを再び宣言するレイヤーは、そのすべてを与えます：各ステージ、各パラメーター、各 trim です。その結果、有効な宣言は、ベースと各拡張に分かれず、1 か所にあります。属性は**移動します**：置き換えの後、モディファイアーは自身の属性を 1 つも保ちません。

AdHocAgent は、各置き換えを、削除したセットと設定したセットとともにログに記録します。

```text
INF  The attributes of "com.lib.Library.Trace" are replaced by the modifier "com.my.MyProject.TraceChain" (line 22): ["Zstd"] -> ["Zstd(9)"]
INF  stream chain on "com.lib.Library.Trace" (line 40): "leaf -> Zstd(level=9)[compression] -> wire"
```

2 行目は、結果のチェーンを示します。その結果、ベースプロジェクトが圧縮レベルを黙って変更した場合、デコードできないバイトではなく、ログの差分として見えます。この編集の影響レポートには `Client` と `Server` が含まれます。これらのホストは、`Trace` を運ぶ `Info` を扱うからです。

自分のプロジェクトの pack に対する置き換えも、同じように動作します。たとえば、記述は自身の pack の 1 つを再び切断できます。

```csharp
        [ToStream<LoggingEndpoints>, Zstd]
        class TrimByModify : Modify<ModifiedPayload>{ }
```

対象が属性を宣言していなかったので、ログ行は `[""] -> ["ToStream<LoggingEndpoints>, Zstd"]` です。チェーンと切断点は `ModifiedPayload` に移り、モディファイアーはどちらも保ちません。

拡張はこの方法を使って、ベースプロジェクトが知らなかった接続で、保存したペイロードを転送します：インポートした pack を再び切断します。ペイロードを保存するホストは、`ToStream` の切断点で受信したバイトを保持し、後で `FromStream` の切断点でそれらを送信します。このバイトを解析することも、再び圧縮することもしません。遠端は逆のステージを実行し、型付きの pack を再び組み立てます。置き換えが `Stream<To, From>` のペアの場合、2 つの切断点は同じ深さにあります。保存と再送には、すべての場合にこれが必要です（[trim](#trims)）。

<details>
<summary>置き換え可能な属性とみなされるもの</summary>

次の属性は置き換え可能です：

- 変換ステージとフロー
- trim（`ToStream`、`FromStream`、`Stream<To, From>`）
- `[ClearAttributes]`
- AdHoc の内部用ではない各属性：`[TransmitTimeout]`、`[ReceiveTimeout]`、`[Deadline]`、`[Idle]`、`[Grouped]`、`[Resumable]`、自分のカスタム属性（[属性](#attributes)）

ほかの `org.unirail.Meta` 属性（`[D]`、`[S]`、`[MinMax]` などの属性）と、`[Flags]` などの `System` 属性は、それだけでは置き換えを始めません。分岐属性（`L____________`、`l____________`、`____________R`、`____________r`、`_____lr_____`）は決して関与しません。これらは状態の遷移を定義します：状態の調整ではなく、状態の本体です。このため、置き換えはこれらを数えず、削除もしません。

</details>

**最上位のレイヤーが優先されます。** 多くのプロジェクトが 1 つの対象を変更する場合、ほかのプロジェクトを（直接または推移的に）インポートするプロジェクトのモディファイアーが決定します。ほかのモディファイアーは無効になります。2 つの置き換えが、互いにインポートしないプロジェクトにあることがあります：並んだ 2 つのプロジェクト、または 1 つのプロジェクト内の 2 つのモディファイアーです。この場合、合成の順序が結果を決めることになるので、実行は停止します（終了コード 2）。

```text
ERROR  Both 'A.ReChain' (project A) and 'B.ReChain' (project B) replace the attributes of Payload,
       and neither project imports the other, so which one wins would be decided by composition order.
       Keep one of them, or move the replacement into a project that imports both.
```

![3 つのプロジェクトレイヤーの縦の積み重ね。一番下は Library です。Library は、フィールド origin と hops、属性 [Zstd] を持つ pack Trace を宣言します。その上は Middle : Library で、フィールドを追加し [Zstd (3)] を宣言するモディファイアーを持ちます。一番上は MyProject : Middle で、[Zstd (9)] を宣言するモディファイアーを持ちます。左側の青い列「fields merge」は、すべてのレイヤーが寄与したフィールドを最終的な Trace に集めます。右側のオレンジの列「attributes replace」は、最上位で宣言されたセット [Zstd (9)] だけが最終的な Trace に届くことを示します。下のセットには取り消し線が引かれています。横には、互いにインポートしない兄弟プロジェクト A と B があります。両方のプロジェクトが属性のセットで Trace を指します。赤い×印がそれらを結び、ラベル「refused: neither imports the other - composition order would decide」が付いています。](docs/img/dev-22-modify-layers.ja-JP.svg)

> [!WARNING]
> 置き換えたチェーンを公開済みの形式として扱い、レイヤーをそろえておいてください。置き換えは形式を再び宣言し、一部のデータはすでにその形式で保存されていることがあります。切断点の左側に固定されたもの（ステージ、その順序、設計時のパラメーター）はすべて、それらのバイトを書いたものと引き続き一致する必要があります（[trim](#trims)）。不一致はワイヤー上では何も示されません：読み手は失敗し、ほかには何の兆候もありません。

<a id="clearing-the-attributes-of-an-imported-pack-clearattributes"></a>
#### インポートした pack の属性を消去する：`[ClearAttributes]`

属性を宣言しないモディファイアーは、「対象の属性を変更しない」という意味です。フィールドだけを編集するモディファイアーは、この意味を持つ必要があります。このため、属性を削除するには、何かを書く必要があります。

```csharp
[ClearAttributes]
class TracePlain : Modify<Trace> { }   // Trace：チェーンなし、trim なし
```

ログは、セットが空になることを示します：`["Zstd"] -> [""]`。このマーカーは、対象の宣言自体が持つものを削除します：そのチェーン、その trim、その置き換え可能なメタデータです。フィールドが宣言するものには触れません：フィールドを置き換えるには、同じ名前のフィールドを持ち込みます。このマーカーはそれ自体の意味を持たず、対象に届くことはありません。属性リストを空でなくするだけですが、それが表すセットは空です。

このマーカーを、ほかの置き換え可能な属性と並べて書かないでください。2 つは 1 つのセットについて反対のことを言うことになるので、AdHocAgent はそのモディファイアーを拒否します：「The modifier '...' carries `[ClearAttributes]` together with other attributes ...」（終了コード 2）。このマーカーは、置き換え可能でない属性と並べることはできます。

<a id="modify-for-enums-and-constants-sets"></a>
#### 列挙型と定数セットの Modify<>

列挙型や定数セットのモディファイアーはクラスです。メンバーを削除できます。

```csharp
/// <see cref="com.lib.Library.Limits.MaxZone"/>-
class LimitsEdit : Modify<Limits> { }
```

`struct` や `enum` はモディファイアーになれません。AdHocAgent はモディファイアーが追加するメンバーを処理しないので、メンバーを追加するには、追加の定数セットを宣言します。ルートプロジェクトが含む列挙型と定数セットは、[定数と列挙型](#constants-and-enums)で説明するとおりにホストに届きます。

<a id="modify-for-hosts"></a>
#### ホストの Modify<>

ホストモディファイアーは、プロジェクト内に直接置く `struct` です。その最初の基底は `Modify<ImportedHost>` です。AdHocAgent は、そのドキュメントコメントの言語を対象の言語に追加し、その構成を対象の構成の後に追加します。

```csharp
/// <see cref = 'InTS'/>
struct ServerTS : Modify<Server> { }   // Server：C# で生成され、今は TypeScript でも生成される
```

影響レポートは、ホストへの効果を `languages InCS → InCS, InTS` と示します。ホストの構成のしくみは、[ホスト、言語、生成されたコード](#hosts-languages-generated-code)で説明します。

<a id="modify-for-connections"></a>
#### 接続の Modify<>

接続モディファイアーは、プロジェクト内に直接置くインターフェイスです。その最初の基底は `Modify<Connection>` です。その本体は接続の本体と同じように書き、モディファイアーが宣言するものは、それが変更する接続に加わります：

- 名前付きの Actor または RPC メソッドは、接続の Actor になります。
- 状態は、接続自身の Actor である Actor0 の状態になります。

このように、ほかのプロジェクトを拡張するプロジェクトは、自分が所有しない接続に動作を追加します。アプリケーションをモジュールに分けることも、この方法でできます。コアプロジェクトがホストと接続を宣言し、各モジュールは、自身の pack とそれについての対話でコアを拡張します。

```csharp
// App.cs - ルート：コアと 2 つのモジュール
using org.unirail.Meta;

namespace com.my
{
    public interface App : Mail, Call { }
}

// Core.cs
using org.unirail.Meta;

namespace com.my
{
    public interface Core
    {
        /// <see cref = 'InTS'/>
        struct Participant : Host
        {
            public class Card { uint version; }
        }

        interface Link : Connects<Participant, Participant>
        {
            [_____lr_____<Participant.Card>]
            struct Cards { }
        }
    }
}

// Mail.cs
using org.unirail.Meta;

namespace com.my
{
    public interface Mail : Core
    {
        class Deposit { uint size; }
        class Stored  { uint id; }
        class Letter  { uint id; }
        class Note    { uint id; }

        /// <see cref='Core.Link.Cards'/>-
        [ReceiveTimeout(90)]
        interface LinkMail : Modify<Core.Link>
        {
            (L____________, Stored) deposit(Deposit d);   // RPC メソッド：Link の Actor

            interface Inbox : Actor                        // 名前付きの Actor：Link の Actor
            {
                int Actor.MaxActiveInstances => 1;

                [L____________<Open, Letter>]
                struct Start { }

                [____________r<Letter>]
                struct Open { }
            }

            [_____lr_____<Note>]
            struct Notes { }                               // 状態：Link の Actor0 の状態
        }
    }
}

// Call.cs
using org.unirail.Meta;

namespace com.my
{
    public interface Call : Core
    {
        class Ring { uint caller; }

        interface LinkCall : Modify<Core.Link>
        {
            [_____lr_____<Ring>]
            struct Rings { }
        }
    }
}
```

`App.cs` で AdHocAgent を実行し、ほかのファイルも渡します（`AdHocAgent App.cs Mail.cs Call.cs Core.cs`）。すると、接続 `Link` は次のものを運びます：

- RPC メソッド `deposit` の Actor
- Actor `Inbox`
- その Actor0 の、状態 `Notes` と `Rings`

状態 `Cards` はなくなり、`Link` の属性セットは `[ReceiveTimeout(90)]` です。次の表は、モディファイアーに書けるものと、各項目が接続に何をするかを示します。

| モディファイアー内 | 接続への効果 |
|:--|:--|
| 本体の名前付きの Actor または RPC メソッド | 接続の Actor |
| 本体の状態 | 接続の Actor0 の状態。既存の状態と合わせて、1 つの有効な状態マシンを作る必要があります（[Actor、状態、分岐](#actors-states-branches)） |
| `/// <see cref='Conn.State'/>-`、または基底リストの `X<Conn.State>` | 状態が削除される |
| `/// <see cref='Base.State'/>`、または基底リストのベース接続 | [合成](#connections)と同じように、状態がコピーされる |
| 任意の置き換え可能な属性：変換チェーン、`[Resumable]`、`[ReceiveTimeout]`… | pack の場合と同じように、接続の属性セット全体を置き換える（[属性を置き換える](#modify-for-packs-replacing-the-attributes)） |
| `Modify<Conn>` の代わりの `Modify<Conn, L, R>` | `L` と `R` が、接続の左ホストと右ホストの位置に入る |

**3 引数の形**は、接続にほかのホストを与え、同じ宣言の中で、`Modify<Conn>` と同じように接続を変更します。この形は合成全体で接続を移動させるので、この接続を持つプロジェクトは、新しいホストを宣言するプロジェクトを拡張する必要があります。拡張しない場合、実行は「The connection … joins the host … of the project …, which … does not extend」で停止します。接続の状態をほかのホストの間でも使うには、代わりに、その接続から自分の接続を合成します（[接続](#connections)）。

**レイヤーは自身の番号を保ちます。** ほかのプロジェクトの接続に何かを追加するプロジェクトは、追加した各項目に自身の[番号テーブル](#numbers-tables)で番号を付けます。下のプロジェクトのテーブルとワイヤー ID は、その上に組み立てられたものによって変わることはありません。2 つのモジュールが 1 つの接続に追加する Actor のカスタムコードの region が、キーを共有することはありません。

**名前は衝突してはいけません。** 生成されたコードは、各 Actor と各状態にその名前で名前を付けます。2 つのプロジェクトが、1 つの接続に同じ Actor 名または同じ状態名を追加すると、実行は停止します。

```text
ERROR  The connection com.my.Core.Link gets two states named Notes: com.my.Mail.LinkMail.Notes (…Mail.cs:30),
       com.my.Call.LinkCall.Notes (…Call.cs:12). The generated code names them by their name - rename one of them.
```

`App` の下の `Mail` と `Call` のような兄弟プロジェクトのモディファイアーは、両方とも 1 つの接続に追加できます。ただし、両方のモディファイアーが接続の属性を置き換えると、実行は停止します。規則は、互いにインポートしないプロジェクトにある、1 つの対象に対する任意の 2 つの置き換えと同じです（[属性を置き換える](#modify-for-packs-replacing-the-attributes)）。

- **既存の状態は変更できません。** その分岐は、そのプロジェクトが書いたとおりに残ります。状態を追加するか、状態を削除して自分の状態を追加します。
- **下のプロジェクトだけでビルドしたホストは、その上のプロジェクトが追加するものを知りません。** コアだけからビルドした `Participant` には `Inbox` がありませんが、`App` のビルドにはあります。

<a id="pitfalls-of-reuse"></a>
### 再利用の落とし穴

- **インポートは丸ごと入り、その後 `X<>` が除外します。** 拡張したプロジェクトの内容はすべて自分のプロジェクトに入ります。接続、ホストとその接続、列挙型、定数セットを取り除くには、プロジェクトに `X<…>` を使います：

  ```csharp
  public interface App : Lib, X<Lib.Watch> { }   // ホスト Watch とそれにつながるすべての接続を除いた Lib の全体
  ```

- **ドキュメントコメントでは、インポートした宣言を完全名で指定します。** `<see cref/>` は拡張したインターフェイスを通して型を見つけません。AdHocAgent が `<see cref/>` を解決できない場合、実行は「... refers to `...`, which the description does not declare」で停止します：

  ```csharp
  /// <see cref="Trace.hops"/>-                   ✗ MyProject : com.lib.Library からは見つからない
  /// <see cref="com.lib.Library.Trace.hops"/>-   ✓
  class TraceCut : Modify<Trace> { }             // 基底リストでは単純名 Trace が使える
  ```

- **モディファイアーが持ち込む各フィールドは、ワイヤー上の形式を変えます。** 対象に同じ名前のフィールドがすでにある場合、新しいフィールドは同じ位置でそれを置き換えます。新しい名前のフィールドは、対象のフィールドの後ろに入ります。どちらの場合も、その pack を送信または受信する各ホストにとって pack が変わります。これにはライブラリのホストも含まれます：

  ```csharp
  // ライブラリ：class Stamp { long time; int zone; }
  /// <see cref="WideZone.zone"/>+
  class StampWide : Modify<Stamp> { }              // Stamp：time、zone（いまは long、元の位置）
  class StampMore : Modify<Stamp>, _<Sample> { }   // Stamp：time、zone、value（末尾に追加）
  ```

- **置き換えはレイヤーごと、対象ごとに 1 つです。** 1 つのプロジェクトで 1 つの対象に属性の置き換えが 2 つある場合、実行は停止します（終了コード 2）。互いにインポートしない 2 つのプロジェクトに 2 つの置き換えがある場合も停止します。置き換えを 1 つにするか、両方をインポートするプロジェクトに移します。
- **AdHocAgent はライブラリのファイルに変更を書き込むことがあります。** ライブラリを拡張するプロジェクトを実行するたびに、ライブラリの番号テーブルが更新されます。ファイルを書き込み可能にし、バージョン管理下に置きます。
- **拡張していないプロジェクトのホストへの接続は、実行を停止させます。** ホストは、それを宣言するプロジェクトと一緒にだけプロジェクトに入ります。そのため、ホストを得るにはそのプロジェクトを拡張します。メッセージは「The connection … joins the host … of the project …, which … does not extend」です。
- **分岐でモディファイアーを指定しないでください。** モディファイアーは pack ではありません。その対象を指定します：

  ```csharp
  [l____________<(Sample, StampMore)>]   // ✗ StampMore はモディファイアー
  [l____________<(Sample, Stamp)>]       // ✓ Stamp は StampMore が与えたフィールドを持って送られる
  ```

- **ライブラリが大きくなると、自分のホストの番号が付け直されることがあります。** [番号を正しく保つ](#keeping-the-numbers-right)を参照してください。

---

<a id="attributes"></a>
## 属性

*リファレンス：記述 → **属性：組み込み（agent が解釈する）またはカスタム（定数として運ばれる）** → 生成されたコード*

属性とは、記述のエンティティに付ける C# の属性です。エンティティは、プロジェクト、ホスト、pack、フィールド、接続、Actor、状態のいずれかです。属性には 2 つの系統があります：

- **組み込み属性。** `Meta.cs` が名前空間 `org.unirail.Meta` で宣言し、agent とジェネレーターが解釈します。組み込み属性は、次のいずれかを行います：
  - フィールドのエンコード方法を変える
  - 変換チェーンを追加する
  - タイムアウトを設定する
  - セッションをソケットより長く存続させる
  - 状態マシンの分岐を宣言する
  - Pack Set をフィルターする
  - モディファイアーで属性を取り除く

  ほとんどの組み込み属性は生成されたコードを変えますが、ワイヤー上のバイトを変えるのはその一部だけです。
- **カスタム属性。** 自分で宣言するクラスで、agent はこれを解釈しません。代わりに、agent は適用された各カスタム属性を、その属性を持つエンティティの定数に変えます。自分のコードは実行時にこれらの定数を読み取ります。カスタム属性がワイヤー上の形式を変えることはありません。

この章は両方の系統のリファレンスで、次の内容を含みます：

- 組み込み属性の完全なカタログ（各行から、その属性を説明する章へのリンクがあります）
- カタログがファイル全体を網羅するように、`Meta.cs` のその他の宣言
- カスタム属性の完全な規則

<a id="where-attributes-attach"></a>
### 属性を付ける場所

![記述モデルのはしご：プロジェクト、ホスト、接続、Actor、状態、pack、フィールド。各段の横に、そこに付く Meta.cs の構文要素と組み込み属性があります。カスタム属性が定数になる各段に印があります。接続の段の横にあるマルチプレクサーは、定数だけを受け取ります。](docs/img/dev-23-dsl-surface-map.ja-JP.svg)

| エンティティ | 受け取る組み込み属性 | カスタム属性 |
|:--|:--|:--|
| プロジェクト（プロジェクトのインターフェイス） | - | あり、プロジェクトの定数 |
| ホスト（`struct X : Host`） | - | あり、ホストの定数 |
| pack（クラス） | 変換ステージとフロー、trim、`Stream`/`File` pack の `[S]` | あり、pack の定数 |
| pack のフィールド | `[MinMax]`、`[A]`、`[V]`、`[X]`、`[D]`、`[S]`、`[Key:]`/`[Val:]` ターゲット、変換ステージとフロー、trim | あり、フィールドの定数 |
| 列挙型（`enum X`） | `[Flags]` | あり、`Meta_` の中だけ |
| 列挙型の項目 | - | あり、`Meta_` の中だけ |
| `static` フィールド | `[ValueFor]` | - |
| 接続（`interface X : Connects<L, R>`） | `[ReceiveTimeout]`、`[Resumable]`、`[UDP]`、`[UDP<…>]`、変換ステージとフロー | あり、接続の定数 |
| マルチプレクサー（`interface X : Multiplex<(…)>`） | - | 読み取られない：本体に定数を書く |
| Actor（`interface X : Actor`、または RPC メソッド） | `[Idle]`、`[Grouped]` | あり、Actor の定数 |
| 状態（接続または Actor の中の空の struct） | 5 つの分岐属性、`[TransmitTimeout]`、`[ReceiveTimeout]`、`[Deadline]`、`[Idle]`、`[Resumable]` | あり、状態の定数 |
| Named Pack Set、フィルターテンプレート | `[KeepName]`、`[KeepDoc]`、`[SkipName]`、`[SkipDoc]` | - |
| `Modify<>` モディファイアー | `[ClearAttributes]`。モディファイアー上のチェーン、trim、タイミング属性は、対象の属性セットを置き換える | あり、対象のセットを置き換える |

分岐は独立したエンティティではなく、状態に付ける分岐属性です。このため、分岐のメタデータは状態に付けます。分岐属性が、モディファイアーによる属性の置き換えに加わることはありません。置き換えに加わる属性は[記述の再利用](#reusing-descriptions)に一覧があります。

列挙型が受け取る組み込み属性は 1 つ、`System` の `[Flags]` です（[System の属性](#attributes-from-system)を参照してください）。AdHocAgent は、列挙型とその項目に付いたカスタム属性を読み取ります。それらは各言語のリフレクションモジュール `Meta_` に入ります（[リフレクション：実行時の記述](#reflection-the-description-at-runtime)を参照してください）：

- 列挙型のカスタム属性は、その列挙型の定数になります。
- 項目のカスタム属性は、その項目の属性になります。

ターゲット言語の列挙型にはそれらを置く場所がないため、列挙型自体には何も生成しません。それらは `Meta_` を読み取るコードのためだけのメタデータです。たとえば、値に表示するタイトル、翻訳、色などです。

```csharp
[Title("Outcome")]
public enum Outcome : byte {
    [Title("succeeded"), Color("#3fb950")] ok,
    [Title("failed")]                      failed
}
```

AdHocAgent は定数セットのカスタム属性を読み取りません。そのため、定数セットのメタデータは、その本体に定数として書きます。

<a id="built-in-attribute-catalog"></a>
### 組み込み属性のカタログ

次の表は、`Meta.cs` が記述で使うために宣言する各属性を、属性の働きごとのグループに分けて示します。シグネチャは、自分で書くコンストラクターです。列「*付け先*」は、パーサーがその属性を受け入れるエンティティを示します。

<a id="built-in-field-encoding-attributes"></a>
#### フィールドエンコードの組み込み属性

| 属性 | 付け先 | 働き | 説明の場所 |
|:--|:--|:--|:--|
| `[MinMax(min, max)]` | 数値のプリミティブ型フィールド（またはその項目） | 値の範囲を設定します。フィールドは、範囲の幅に必要な最小のビット数またはバイト数で `value - min` として格納されます。<br>整数（`long`、`ulong`）と浮動小数点（`double`）の形があります。 | [値がバイトになるしくみ](#how-values-become-bytes) |
| `[A(minMostProbableValue, max)]` | 整数のプリミティブ型フィールド（またはその項目） | 主に最小値の近くにある値のための varint エンコード。省略した制限値は、フィールドの型から取られます。 | [値がバイトになるしくみ](#how-values-become-bytes) |
| `[V(maxMostProbableValue, min)]` | 整数のプリミティブ型フィールド（またはその項目） | 主に最大値の近くにある値のための varint エンコード | [値がバイトになるしくみ](#how-values-become-bytes) |
| `[X(amplitude, zero)]` | 整数のプリミティブ型フィールド（またはその項目） | `zero` の周りに散らばる値のための zig-zag varint エンコード | [値がバイトになるしくみ](#how-values-become-bytes) |
| `[D(dims)]` | 配列、文字列、`Map`、`Set` のフィールド | 長さと次元：<br>`N` 配列の長さ<br>`+N` 文字列、Map、Set の長さ<br>`-N` 定数の次元<br>`~N` 固定の次元 | [フィールドと型](#fields-and-types) |
| `[Key: …]`、`[Val: …]` | `Key:` は `Map` または `Set` のフィールド、`Val:` は `Map` のフィールド | 属性ターゲット：その後に続くフィールドエンコード属性が、キーまたは値に適用されます。たとえば `[Key: D(+30)]`、`[Val: X]` です。 | [フィールドと型](#fields-and-types) |
| `[S(maxLength)]` | 素の `Stream`/`File` フィールド、`Stream` または `File` を拡張する pack | 生のコンジットの最大サイズ（バイト単位）。8 より大きい必要があります。 | [ストリーム](#streams) |
| `[ValueFor(CONST)]` | `static` フィールド | 生成時に、static フィールドの計算値を指定した `const` にコピーします。<br>`long`、`ulong`、`double`、`bool`、`string` の定数用のオーバーロードがあります。 | [定数と列挙型](#constants-and-enums) |

1 つのフィールドに付けられるのは、`[MinMax]`、`[A]`、`[V]`、`[X]` のうち 1 つまでです。パーサーは、pack ヘッダーのフィールドでは `[A]`、`[V]`、`[X]`、`[D]` を拒否しますが、`[MinMax]` は許可します（[pack から pack を組み立てる](#building-packs-from-packs)）。

<a id="built-in-transform-chain-and-trim-attributes"></a>
#### 変換チェーンと trim の組み込み属性

| 属性 | 付け先 | 働き | 説明の場所 |
|:--|:--|:--|:--|
| `[Zstd]`、`[Zstd(level)]` | フィールド、pack、接続 | Zstandard の圧縮ステージ。`level` は 1..22、既定値は 3。エンコーダーだけがこれを使います。 | [変換チェーン](#transform-chains) |
| `[ChaCha20]` | フィールド、pack、接続 | 事前に設定した鍵を使う ChaCha20 の暗号ステージ。パラメーターは取りません。 | [変換チェーン](#transform-chains) |
| `[Envelope]`、`[Envelope(seal, sign, zstd)]` | フィールド、pack | 1 人の読み手に向けて封印され、作成者が署名した pack | [変換チェーン](#transform-chains) |
| `[Noise]`、`[Noise(NoiseAttribute.Pattern.KK)]`、`[Noise(NoiseAttribute.Pattern.IK, NoiseAttribute.Pattern.KK)]` | 接続、最後のステージ | 両端が Noise ハンドシェイクで鍵を取り決め、接続が運ぶすべてを封印します。パターンを書かない場合は XX です。 | [暗号化と認証](#encryption-and-authentication) |
| `StreamStageAttribute`、`StreamCompressionStageAttribute`、`StreamCipherStageAttribute` のいずれかから派生したクラス | フィールド、pack、接続 | 自分のステージ。基底クラスがその役割を決めます：通常の変換、チェーンでただ 1 つの圧縮器、チェーンでただ 1 つの暗号 | [変換チェーン](#transform-chains) |
| `StreamFlowAttribute` から派生したクラス | フィールド、pack、接続 | 再利用できる名前付きチェーン：クラスに付けたステージを、1 つの属性で適用します。 | [変換チェーン](#transform-chains) |
| `[ToStream<E>]` | フィールド、pack | trim：エンドポイント `E` の受信器はここでアンラップをやめ、生のバイトを受け取ります。 | [trim](#trims) |
| `[FromStream<E>]` | フィールド、pack | trim：エンドポイント `E` の送信器はここで生のバイトを渡します。 | [trim](#trims) |
| `[Stream<To, From>]` | フィールド、pack | 1 つの深さに両方の trim：保存と再生のペア | [trim](#trims) |

チェーンのステージは、データの流れの順に書きます：左（ペイロード）から右（ワイヤー）へ。trim は `StreamTrimAttribute` から派生します。このクラスから自分の trim を派生させるとエラーになります。

<a id="built-in-connection-and-session-attributes"></a>
#### 接続とセッションの組み込み属性

| 属性 | 付け先 | 働き | 説明の場所 |
|:--|:--|:--|:--|
| `[Resumable(seconds)]` | 接続、状態 | ソケットが閉じた後、セッションが存続する時間：セッションは保留され、ピアを待ちます。<br>状態に付けると接続の値を上書きし、`[Resumable(0)]` はその状態でこれを無効にします。 | [セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) |
| `[Resumable]` | 状態 | この状態では、接続の秒数だけセッションを保ちます。 | [セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) |
| `[UDP(seconds)]`、`[UDP]` | 接続 | 接続は UDP を通り、各 pack の配信は両方向で保証されます。<br>`seconds` は `[Resumable(seconds)]` と同じです。 | [セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) |
| `[UDP<EXCLUDE_PACKS_SET>(seconds)]`、`[UDP<EXCLUDE_PACKS_SET>]` | 接続 | `[UDP]` と同じですが、セットの pack の配信は保証されません。 | [セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) |
| `[SendQueue(packs)]` | 接続 | 送信キューのスロット数。2 から 1 048 576 までで、2 のべき乗に切り上げられます。既定値は 128（TypeScript と Dart では 32）です。 | [マイクロコントローラー上のホスト](#hosts-on-microcontrollers) |

<a id="built-in-actor-and-state-timing-attributes"></a>
#### Actor と状態のタイミングの組み込み属性

| 属性 | 付け先 | 働き | 説明の場所 |
|:--|:--|:--|:--|
| `[TransmitTimeout(seconds)]` | 状態 | 接続全体の送信タイムアウト。インスタンスがその状態に入ったときに、接続に設定されます。 | [接続](#connections) |
| `[ReceiveTimeout(seconds)]` | 接続 | 回線：ピアがソケット上で沈黙していられる時間。既定値は 60 秒です。<br>`Pulse_` が回線を維持します。 | [接続](#connections) |
| `[ReceiveTimeout(seconds)]` | 状態 | ステージ：こちら側がその状態でピアの pack を待つ時間。インスタンスがその状態に入ったときに設定されます。既定値は無制限です。 | [接続](#connections) |
| `[Deadline(seconds)]` | 状態 | 1 つの Actor インスタンスがその状態にとどまれる時間。その後 `OnDeadline` が発生し、既定では、そのペアが終了します。 | [Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) |
| `[Idle(seconds)]` | Actor、状態 | リース：その時間、ピアからそのインスタンスの pack が来なければ、インスタンスは終了します。 | [Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) |
| `[Grouped]` | Actor | Actor のインスタンスはグループに参加でき、1 回の送信がそのすべてに届きます。 | [Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) |

<a id="built-in-branch-attributes"></a>
#### 分岐の組み込み属性

| 属性 | 付け先 | 働き | 説明の場所 |
|:--|:--|:--|:--|
| `[l____________]`、`[l____________<PACKS>]` | 状態 | 左ホストが送信できる pack。状態マシンはその状態にとどまります。 | [Actor、状態、分岐](#actors-states-branches) |
| `[L____________<TARGET_STATE>]`、`[L____________<TARGET_STATE, PACKS>]` | 状態 | 左ホストが送信する pack。その後、状態マシンは `TARGET_STATE`（`End` と `Close` も可）へ移ります。 | [Actor、状態、分岐](#actors-states-branches) |
| `[____________r]`、`[____________r<PACKS>]` | 状態 | 右ホストが送信できる pack。状態マシンはその状態にとどまります。 | [Actor、状態、分岐](#actors-states-branches) |
| `[____________R<TARGET_STATE>]`、`[____________R<TARGET_STATE, PACKS>]` | 状態 | 右ホストが送信する pack。その後、状態マシンは `TARGET_STATE` へ移ります。 | [Actor、状態、分岐](#actors-states-branches) |
| `[_____lr_____]`、`[_____lr_____<PACKS>]` | 状態 | 2 つのホストのどちらも送信できる pack。状態マシンはその状態にとどまります。 | [Actor、状態、分岐](#actors-states-branches) |

各分岐属性は 1 つの状態に繰り返し付けることができ、省略可能な 4 つの正規表現引数 `(KeepDoc, SkipDoc, KeepName, SkipName)` を取ります。これらの引数は、その属性が選ぶ pack をフィルターします。照合の規則は [Pack Set](#pack-sets) で説明します。

<a id="built-in-pack-set-filter-attributes"></a>
#### Pack Set フィルターの組み込み属性

| 属性 | 付け先 | 働き | 説明の場所 |
|:--|:--|:--|:--|
| `[KeepName(regexp)]` | Named Pack Set、フィルターテンプレート | 名前パスが一致する pack だけを残します。 | [Pack Set](#pack-sets) |
| `[SkipName(regexp)]` | Named Pack Set、フィルターテンプレート | 名前パスが一致する pack を取り除きます。 | [Pack Set](#pack-sets) |
| `[KeepDoc(regexp)]` | Named Pack Set、フィルターテンプレート | ドキュメントとタグが一致する pack だけを残します。 | [Pack Set](#pack-sets) |
| `[SkipDoc(regexp)]` | Named Pack Set、フィルターテンプレート | ドキュメントとタグが一致する pack を取り除きます。 | [Pack Set](#pack-sets) |

これらの属性はどれも繰り返し付けることができます。照合される名前は、プロジェクトより下の pack のパスで、名前空間を含みません。空のパターンや正しくないパターンはエラーです。

<a id="built-in-modifier-attributes"></a>
#### モディファイアーの組み込み属性

| 属性 | 付け先 | 働き | 説明の場所 |
|:--|:--|:--|:--|
| `[ClearAttributes]` | `Modify<>` モディファイアー | 対象の属性セットを空のセットで置き換えます。同じモディファイアーにほかの置き換え可能な属性があると拒否されます。 | [記述の再利用](#reusing-descriptions) |

<a id="attributes-from-system"></a>
#### System の属性

| 属性 | 付け先 | 働き | 説明の場所 |
|:--|:--|:--|:--|
| `[Flags]` | 列挙型 | 列挙型はビットフラグのセットです（`System.FlagsAttribute`）。 | [定数と列挙型](#constants-and-enums) |
| `[AttributeUsage]` | 自分の属性クラス | カスタム属性を付けられる場所と、繰り返し付けられるかどうか。出力されることはありません。 | [カスタム属性を宣言する](#declaring-a-custom-attribute) |

<a id="built-in-timing-attributes-as-generated-constants"></a>
#### 生成される定数としてのタイミングの組み込み属性

agent とジェネレーターは組み込み属性を解釈し、出力しません。唯一の例外はタイミング属性のグループです：`[TransmitTimeout]`、`[ReceiveTimeout]`、`[Deadline]`、`[Idle]`、`[Grouped]`、`[Resumable]`。これらは、その状態、Actor、接続の定数としても生成されたコードに入ります。各定数は属性の名前を持ちます。ただし `[Resumable]` は例外で、その定数は `resume_` です：

| 書いたもの | 定数 |
|:--|:--|
| 状態の `[Resumable(30)]` | 状態の `resume_` = 30 |
| 状態の `[Resumable]` | 状態の `resume_` = -1：接続の秒数 |
| 接続の `[Resumable(30)]` | 接続の `resume_` = 30 |
| `[Resumable]` のない接続の `[UDP(30)]` | 接続の `resume_` = 30 |

生成されたセッションのコードは、これらの定数を使います。たとえば生成された Java では、`[ReceiveTimeout(60)]` を持つ状態と、`[Grouped]` と `[Idle(60)]` を持つ Actor は、次の定数を持ちます：

```java
public static final java.time.Duration ReceiveTimeout = java.time.Duration.ofSeconds(60);   // 状態のクラスの中

public static final boolean Grouped = true;                                                 // Actor のクラスの中
public static final long    Idle    = 60;
```

自分のコードは、これらの値をほかの定数と同じように読み取れます。これらの定数は属性の名前を持つため、カスタム属性に同じ名前を使わないでください（[予約された属性名](#reserved-attribute-names)）。

<a id="other-metacs-declarations"></a>
### Meta.cs のその他の宣言

`Meta.cs` が宣言するのは属性だけではありません。マーカーインターフェイス、ジェネリックインターフェイス、型も宣言します。記述はこれらを拡張するか、フィールドの型として使います。カタログがファイル全体を網羅するように、次の表にこれらを示します。

| 宣言 | 内容 | 説明の場所 |
|:--|:--|:--|
| `Host` | これを拡張する struct がホストです。 | [ホスト、言語、生成されたコード](#hosts-languages-generated-code) |
| `InCPP`、`InRS`、`InCS`、`InJAVA`、`InGO`、`InTS`、`InSwift`、`InC`、`InDart`、`InPy` | ホストの言語マーカー。`<see cref>` ドキュメントコメントで参照します。 | [ホスト、言語、生成されたコード](#hosts-languages-generated-code) |
| `Connects<L, R>` | 2 つのホストの間の接続 | [接続](#connections) |
| `SwapHosts<Connection>` | 別の接続の左ホストと右ホストを入れ替えた接続。接続のドキュメントコメントの中に `<see cref='SwapHosts{Base}'/>` としてだけ書きます。 | [接続](#connections) |
| `VirtuallyConnects<L, R, PATH>`（`MaxTunnels`、`MaxStream_KiloBytes` と共に） | 中継ホストを経由する 2 つのホストの間のトンネル | [仮想接続と中継](#virtual-connections-and-relays) |
| `Multiplex<CONNECTIONS>` | ホストの複数の接続のための、ホストの 1 つのポート | [多重化](#multiplexing) |
| `Actor`（`MaxActiveInstances`、`UNLIMITED` と共に） | Actor と、そのインスタンスの最大数 | [Actor、状態、分岐](#actors-states-branches)、[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) |
| `L____________`、`____________R`（インターフェイス） | RPC メソッドの戻り値のタプル内のマーカー：どちらの側が呼び出すか | [Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) |
| `End`、`Close` | 終端の遷移先状態：Actor のペアを終了する、または接続を閉じる | [Actor、状態、分岐](#actors-states-branches) |
| `Resumable<HOST, PACKS>`（`resumable_megabytes` と共に） | ホストが接続を通して送信する pack の配信保証 | [セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp) |
| `IfSendingFrom<fromHost, viaConnection>` | エンドポイント：接続を通して送信するホスト。trim の引数です。 | [trim](#trims) |
| `FieldsInjectInto<PackSet>`、`HeaderFor<PackSet>` | pack に挿入されるフィールドと、pack ヘッダー | [pack から pack を組み立てる](#building-packs-from-packs) |
| `_<TYPES>`、`X<TYPES>` | Pack Set、除外 | [Pack Set](#pack-sets) |
| `Modify<Target>`、`Modify<TargetConnection, L, R>` | インポートした pack、pack ヘッダー、列挙型、定数セット、ホスト、接続のモディファイアー。引数が 3 つの形は、接続にほかのホストを与えます。 | [記述の再利用](#reusing-descriptions) |
| `Stream`、`File` | 生のコンジットの型 | [ストリーム](#streams) |
| `Binary` | バイト型。生成されたコードは、言語ごとに符号付きまたは符号なしのバイトを扱います。 | [フィールドと型](#fields-and-types) |
| `longJS`、`ulongJS` | JavaScript の `number` が正確に保持できる範囲に保たれる 64 ビット整数 | [フィールドと型](#fields-and-types) |
| `Set<K>`、`Map<K, V>` | コレクションのフィールド型 | [フィールドと型](#fields-and-types) |
| `DateTimeDef`、`Duration`、`TimeSpanDef` | 時間値のエンコード | [フィールドと型](#fields-and-types) |
| `___IConnects`、`___IfSendingFrom` | 内部の基底インターフェイス。記述では使わないでください。 | - |

<a id="custom-attributes"></a>
### カスタム属性

カスタム属性は自分のメタデータです。ワイヤー形式は、カスタム属性があってもなくても同じです。

1. カスタム属性を、通常の C# 属性クラスとして**宣言**します。
2. それを記述のエンティティに**適用**します。
3. ジェネレーターは、適用された各属性を、生成されたコードの中でそのエンティティの定数に変えます。

実行時に、自分のコードがこれらの定数を読み取ります。典型的な用途は、ルーティングタグ、UI ラベル、所有者、保持期間、検証のヒントです。

<a id="declaring-a-custom-attribute"></a>
#### カスタム属性を宣言する

カスタム属性は、`System.Attribute` から直接、または別の属性クラスを通して派生するクラスです。これが pack になることはありません：`@MyProject` などのスコープがこれを取り込むことはありません。ほかのすべての宣言と一緒に、プロジェクトのインターフェイスの中で宣言します。通常、カスタム属性はインターフェイスの末尾にまとめます。次の例は、状態と Actor のための属性を宣言します：

```csharp
/// <summary>カスタム属性：ジェネレーターは、これを適用先の定数として保持する。</summary>
[AttributeUsage(AttributeTargets.Struct | AttributeTargets.Interface)]
class LeaseAttribute : Attribute
{
    public LeaseAttribute(int seconds) { }
}
```

C# の標準の規則が適用され、ジェネレーターもそれを使います：

- `XxxAttribute` という名前のクラスは、接尾辞なしの `[Xxx]` として適用します。生成される定数の名前も接尾辞を含みません。
- コンストラクターのパラメーターは位置引数です。属性の引数が 2 つ以上ある場合、パラメーターの名前が、生成される定数の名前になります。
- public プロパティは名前付き引数（`Name = value`）です。ジェネレーターは、自分で設定したプロパティだけを出力します。
- `[AttributeUsage(AttributeTargets....)]` は、属性を付けられる場所を制限します。`AllowMultiple = true` にすると、1 つのエンティティに属性を繰り返し付けられます。`[AttributeUsage]` がない場合、属性はすべてのエンティティに、それぞれ 1 回だけ付けられます。ジェネレーターが `[AttributeUsage]` を出力することはありません。

宣言の形によって、属性の書き方と、生成されるものが決まります：

| 手法 | 宣言 | 適用の形 | 生成される定数 |
|:--|:--|:--|:--|
| **パラメーター 1 つ** | `class TitleAttribute : Attribute { public TitleAttribute(string text) { } }` | `[Title("Shop protocol")]` | エンティティの `Title = "Shop protocol"` |
| **複数のパラメーター** | `class OwnerAttribute : Attribute { public OwnerAttribute(string name, string email) { } }` | `[Owner("Platform team", "platform@example.com")]` | `name` と `email` を保持するコンテナー `Owner` |
| **オーバーロードされたコンストラクター** | `DefaultAttribute(long value)`、`DefaultAttribute(double value)`、`DefaultAttribute(string value)`、`DefaultAttribute(bool value)` | `[Default(0)]`、`[Default("View")]`、`[Default(false)]` | コンパイラーが選んだオーバーロードによって型が決まる `Default` |
| **プロパティ（名前付き引数）** | `class ValidateAttribute : Attribute { public string Regex { get; set; } = ""; public long MaxLength { get; set; } = -1; }` | `[Validate(Regex = @"^[a-z]+$")]` | エンティティの `Regex = "^[a-z]+$"` |
| **位置引数と名前付き引数** | `class AuditAttribute : Attribute { public AuditAttribute(string journal) { } public int Retention { get; set; } = 7; }` | `[Audit("orders", Retention = 30)]` | `journal` と `Retention` を保持するコンテナー `Audit` |
| **マーカー（パラメーターなし）** | `class ReadOnlyAttribute : Attribute { }` | `[ReadOnly]` | エンティティの `ReadOnly = true` |
| **繰り返し可能** | `[AttributeUsage(AttributeTargets.All, AllowMultiple = true)] class TagAttribute : Attribute { public TagAttribute(string name, string note) { } }` | 1 つのエンティティに 2 行の `[Tag(...)]` | `_0` と `_1` を持つコンテナー `Tag`（それぞれが `name` と `note` を保持） |

省略可能なコンストラクターのパラメーターを使用箇所で書かない場合、そのパラメーターは既定値を受け取ります。たとえば、`TagAttribute(string name, int level = 3)` で `[Tag("x")]` と書くと、`name = "x"` と `level = 3` になります。

- 引数は名前で書くことができます：`[Pair(b: 2, a: 1)]`。
- `params` リストは 1 つの配列定数になります。
- 値の数が結果の形を決めます：値が 1 つならインライン定数、2 つ以上ならコンテナーになります。値とは、コンストラクターが受け取る引数（既定値も含む）と、自分で設定したプロパティです。

引数は定数になります。このため、引数の型は定数が持てる型である必要があります：`bool`、整数型、`char`、`float`、`double`、`string`、またはこれらのいずれかの型の配列です。列挙値はその数値になります：`AttributeTargets.Class` → `4`。`typeof(X)` は、`X` の完全名の文字列になります：`typeof(int)` → `"System.Int32"`。

<a id="applying-custom-attributes"></a>
#### カスタム属性を適用する

カスタム属性は、プロジェクト、ホスト、pack、フィールド、接続、Actor、RPC メソッド、状態に書くことができます。位置で渡す値はコンストラクターのパラメーターに入り、`Name = value` はプロパティに入ります。カスタム属性は、ほかのカスタム属性や、`[D(...)]` などの組み込み属性と自由に組み合わせることができます。次の記述は、すべての位置を使います：

<details>
<summary>例：すべての位置のカスタム属性</summary>

```csharp
using System;
using org.unirail.Meta;

namespace com.example.shop
{
    [Title("Shop protocol")]                                   // プロジェクト：引数 1 つ
    [Owner("Platform team", "platform@example.com")]           // プロジェクト：引数 2 つ
    public interface ShopProtocol
    {
        ///<see cref = 'InJAVA'/>
        [Region("eu-west")]                                    // ホスト
        struct Backend : Host
        {
            [Audit("orders", Retention = 30)]                  // pack：位置引数と名前付き引数
            public class Order
            {
                [ReadOnly] long id;                            // フィールド：マーカー
                [D(+64)] [Pattern(@"^[A-Z0-9-]+$")] string sku; // フィールド：組み込みの [D] とカスタム属性の重ね付け
            }

            [Tag("billing", "issued once per order")]
            [Tag("audit", "kept for seven years")]             // pack：繰り返し、AllowMultiple = true が必要
            public class Invoice
            {
                long order_id;
            }

            public class Price
            {
                long cents;
            }
        }

        ///<see cref = 'InTS'/>
        struct Client : Host
        {
            public class PriceQuery
            {
                long order_id;
            }
        }

        interface Orders : Connects<Client, Backend>
        {
            [Lease(30)]                                        // 状態
            [_____lr_____<(Backend.Order, Backend.Invoice)>]
            struct Ready { }

            [Tag("rpc", "price lookup")]                       // RPC メソッド：これから作られる Actor の定数
            (L____________, Backend.Price) price(Client.PriceQuery query);
        }

        class TitleAttribute : Attribute { public TitleAttribute(string text) { } }
        class OwnerAttribute : Attribute { public OwnerAttribute(string name, string email) { } }
        class RegionAttribute : Attribute { public RegionAttribute(string name) { } }

        class AuditAttribute : Attribute
        {
            public AuditAttribute(string journal) { }
            public int Retention { get; set; } = 7;
        }

        class ReadOnlyAttribute : Attribute { }
        class PatternAttribute : Attribute { public PatternAttribute(string regex) { } }

        [AttributeUsage(AttributeTargets.All, AllowMultiple = true)]
        class TagAttribute : Attribute { public TagAttribute(string name, string note) { } }

        [AttributeUsage(AttributeTargets.Struct | AttributeTargets.Interface)]
        class LeaseAttribute : Attribute { public LeaseAttribute(int seconds) { } }
    }
}
```

</details>

3 つの位置には特別な規則があります：

- **Actor** は、そのインターフェイスに付けたカスタム属性を受け取ります（`[Lease(120)] interface Job : Actor { ... }`）。RPC メソッドに付けた属性は、ジェネレーターがそのメソッドから作る Actor の定数になります。
- **TYPEDEF 型のフィールド**は、TYPEDEF のフィールドに付いたカスタム属性も受け取ります（TYPEDEF については[フィールドと型](#fields-and-types)を参照してください）。
- **`Modify<>` モディファイアー**は、カスタム属性、変換ステージまたはフロー、trim、タイミング属性、`[ClearAttributes]` を持つことができます。その場合、モディファイアーは、カスタム属性も含めて対象の属性セット全体を置き換えます。分岐属性とフィールドエンコード属性は、この置き換えに加わりません（[記述の再利用](#reusing-descriptions)を参照してください）。

<a id="what-the-generator-makes-of-a-custom-attribute"></a>
#### ジェネレーターがカスタム属性から作るもの

agent は、エンティティのカスタム属性をクラスごとにグループにまとめ、各グループを次の規則で出力します：

| エンティティに書いたもの | エンティティに生成されるもの |
|:--|:--|
| 位置引数が 1 つの属性 1 つ | 属性の名前を持ち、引数を保持する定数：`[Lease(30)]` → `Lease = 30` |
| 名前付き引数が 1 つの属性 1 つ | プロパティの名前を持つ定数：`[Validate(Regex = "…")]` → `Regex = "…"` |
| マーカー属性 1 つ | 属性の名前を持つ `bool` 定数で、値は `true`：`[ReadOnly]` → `ReadOnly = true` |
| 引数が 2 つ以上の属性 1 つ | 属性の名前を持つコンテナー。引数ごとに 1 つの定数（既定値も含む）を保持し、各定数はコンストラクターのパラメーターまたはプロパティの名前を持つ |
| 同じ属性を 2 回以上（`AllowMultiple`） | 属性の名前を持つコンテナー。書いた順にサブコンテナー `_0`、`_1`、… を持ち、それぞれがその出現の引数を保持する |
| 配列の引数 | 配列定数（要素は最大 8000 個、文字列は最大 5460 文字、`null` の要素は不可） |
| 列挙型または `typeof(X)` の引数 | 列挙値の数値、または型の完全名の文字列 |

たとえば、pack `PlayerPosition` に、`bool` パラメーターを 1 つ持つ属性 `[CriticalPacket(true)]` があるとします。生成された pack クラスは、各言語で次の定数を持ちます：

<details>
<summary>各言語で生成される定数</summary>

```csharp
public const bool CriticalPacket = true;                // C#
```

```java
public static final boolean CriticalPacket = true;      // Java
```

```typescript
const CriticalPacket = true;                            // TypeScript
```

</details>

引数の値は、ほかの C# 属性と同じようにコンパイル時定数である必要があります。agent は、C# コンパイラーが計算した値を受け取ります。

フィールドのカスタム属性から作られる定数は、そのフィールド自身の定数のスコープに、フィールドの制限値と並んで入ります。たとえば、`[Unit("ms")] long time;` は、そこに `Unit = "ms"` を作ります。

これらの定数を読み取る方法は 2 つあります：

- エンティティを知っているコードは、上の例のように、定数を名前で使います。
- エンティティを知らないコードは、実行時にホストの記述の中で、同じ定数をその型と値と一緒に見つけます。このようなコードの例は、フォームビルダー、インスペクター、デバッグビューアーです。[リフレクション：実行時の記述](#reflection-the-description-at-runtime)を参照してください。

agent が、ワイヤー形式のためにカスタム属性を解釈することはありません。自分で宣言する属性クラスのうち、バイトを変えるのは 1 種類だけです：`StreamStageAttribute` または `StreamFlowAttribute` から派生したクラスです。このようなクラスはカスタムメタデータではなく、変換ステージまたはフローです：チェーンを作り、定数は作りません（[変換チェーン](#transform-chains)）。

<a id="custom-metadata-as-constants"></a>
#### 定数としてのカスタムメタデータ

適用された各カスタム属性は、そのエンティティの定数になります。このため、エンティティの本体が定数を保持できる場合は、属性の代わりに定数を直接書くことができます。次の 2 つの形は、同じ定数を生成します：

```csharp
[CriticalPacket(true)]
class PlayerPosition
{
    public float x;
}
```

```csharp
class PlayerPosition
{
    const bool CriticalPacket = true;
    public float x;
}
```

| エンティティ | 属性の形 | 定数の形 |
|:--|:--:|:--|
| プロジェクト、ホスト、pack、接続 | ✓ | ✓（本体の `const` または `static`） |
| マルチプレクサー | - | ✓、唯一の形 |
| 状態 | ✓、唯一の形 | -（状態の struct は空のままにする必要がある） |
| フィールド | ✓、唯一の形 | -（フィールドには本体がない） |
| Actor、RPC メソッド | ✓ | - |

計算が必要な値は、属性の引数にできません。代わりにエンティティの定数として宣言し、[`[ValueFor]`](#constants-and-enums) を持つ `static` フィールドで計算します。

<a id="how-the-agent-tells-built-in-from-custom"></a>
### agent が組み込み属性とカスタム属性を区別するしくみ

agent は、読み取った各属性を 4 つのグループのいずれかに分けます。チェックは次の順序で行います：

1. **変換ステージ、フロー、trim。** agent は、これらを基底クラスで見つけます。基底クラスは、`StreamStageAttribute` とその役割別の 2 つの基底クラス、および `StreamFlowAttribute` と `StreamTrimAttribute` です。これらは組み込みのものでも、自分のものでもかまいません。これらはチェーンを作り、定数にはなりません。
2. **フィールドのエンコード属性。** agent は、これらを使用箇所の名前で見つけます。フィールド上の `S`、`D`、`MinMax`、`A`、`V`、`X` です。接尾辞 `Attribute` を書かなかった場合は、agent が付け加えます。クラスの名前空間は影響しません。
   - `[Validate]` と `[ValidateAttribute]` は同じ属性です。`[X]` は `XAttribute` に解決されます。
   - agent は、`static` フィールド上の名前 `ValueFor` で `[ValueFor]` を見つけます。
   - agent は、pack 上の `[S]` をクラス名 `SAttribute` で見つけます。
3. **その他の組み込み属性。** agent は、これらを名前空間 `org.unirail.Meta` のクラスとして見つけます。これらは、分岐属性、Pack Set フィルター、`[UDP]`、`[ClearAttributes]`、タイミング属性です。
4. **その他の属性はすべてカスタム属性です。** これらは定数になります。ただし、agent は名前空間 `System` の属性（`[AttributeUsage]` など）と `[Flags]` をスキップします。組み込み属性のうち、定数にもなるのはタイミング属性だけです。

![agent が属性を分類するしくみ。ステージ、フロー、trim のクラスは変換チェーンに入ります。agent は、フィールドのエンコード名とその他の org.unirail.Meta 属性を解釈します。agent はタイミング属性も解釈し、それらをその状態、Actor、接続の定数として出力します。[Resumable] は resume_ として出力します。agent は System 属性と Flags をスキップします。その他の各属性は、そのエンティティの定数になります。引数が 1 つの場合はインライン定数になり、引数が複数の場合はコンテナーになります。繰り返された属性は、サブコンテナー _0 と _1 になります。](docs/img/dev-23-attribute-paths.ja-JP.svg)

<a id="reserved-attribute-names"></a>
#### 予約された属性名

カスタム属性に組み込み属性の名前を付けないでください。一部の名前について、agent は名前だけを見ます。このため、agent は自分の属性を組み込み属性として扱います：

- フィールド上では、agent は `[S]`、`[D]`、`[MinMax]`、`[A]`、`[V]`、`[X]`（接尾辞 `Attribute` の有無にかかわらず）を組み込み属性として読み取ります。組み込み属性の引数の規則が適用されます。名前が解決されるクラスは影響しません。
- `static` フィールド上では、agent は `[ValueFor]` を組み込み属性として読み取ります。
- `Stream` または `File` の pack 上では、agent は名前が `SAttribute` の各クラスを組み込み属性として読み取ります。
- 名前が `ResumableAttribute` のクラスは、定数 `resume_` になります。セッションのコードはこの定数を使います。
- タイミング属性は、属性の名前を持つ定数としてコードに入ります。その結果、カスタムの `TransmitTimeout`、`ReceiveTimeout`、`Deadline`、`Idle`、`Grouped` 属性は、組み込みの定数と同じ名前の定数になります。

その他の組み込みの名前は、`Zstd`、`ChaCha20`、`ToStream`、`FromStream`、`Stream`、`UDP`、`KeepName`、`KeepDoc`、`SkipName`、`SkipDoc`、`ClearAttributes` と、5 つの分岐の名前です。これらの名前のいずれかを持つクラスが別の名前空間にある場合、そのクラスはカスタム属性のままです。しかし、記述を読む人にはその違いがわかりません。このため、カスタム属性には組み込みの名前を使わないでください。

<a id="pitfalls-of-custom-attributes"></a>
#### カスタム属性の落とし穴

- **メタデータはワイヤーを構成しません。** エンコードのヒントのように見えるカスタム属性は、定数を作るだけです：

  ```csharp
  [MaxLength(64)] string name;   // ✗ 定数 MaxLength = 64。ワイヤー上で文字列は制限されない
  [D(+64)]        string name;   // ✓ ワイヤー上で最大 64 文字
  ```

- **状態は空のままです。** 状態は何も含んではなりません。このため、状態のメタデータは属性でしか表せません。状態の構造体の中の `const` はエラーです：

  ```csharp
  struct Ready { const int Lease = 30; }   // ✗ 本体を持つ状態
  [Lease(30)] struct Ready { }             // ✓ 状態の定数 Lease = 30
  ```

- **自分の属性に組み込みの名前を使わないでください。** フィールド上では、agent は `[D]`、`[S]`、`[MinMax]`、`[A]`、`[V]`、`[X]` を名前だけで見つけます。このため、agent はそのような名前を持つ自分のクラスを、組み込み属性の引数の規則とともに、組み込み属性として読み取ります。カスタムの `Idle` または `Deadline` は、組み込みの定数と同じ名前の定数になります（[予約された属性名](#reserved-attribute-names)）：

  ```csharp
  class DAttribute : Attribute { public DAttribute(string doc) { } }   // ✗ フィールド上の [D("…")] は組み込みの [D] として扱われる
  class DocAttribute : Attribute { public DocAttribute(string doc) { } } // ✓ [Doc("…")] は定数 Doc になる
  ```

- **列挙型上のカスタム属性は `Meta_` にだけ入ります。** `[Owner("…")] enum Level { … }` と `[Title("low")] Low` は、生成された列挙型に何も加えません。自分のコードは、これらを `Meta_`（列挙型の定数と、項目の `attribute( name )`）から読み取ります。AdHocAgent は、定数セット上のカスタム属性をまったく読み取りません。このため、定数セットのメタデータは、その本体に定数として書きます。

関連項目：[定数と列挙型](#constants-and-enums)（定数、`[ValueFor]`）、[記述の再利用](#reusing-descriptions)（属性の置き換え、`[ClearAttributes]`）、[変換チェーン](#transform-chains)（カスタムステージ）、およびカタログの各行がリンクしている章。

---

<a id="adhocagent"></a>
## AdHocAgent

*パイプライン：記述 → **AdHocAgent** → ジェネレーター → 生成されたコード → スマートマージとデプロイ → ランタイム*

AdHocAgent は、AdHoc を使って作業するためのコマンドラインユーティリティです。これは、自分のコンピューターまたはビルドパイプラインで実行する .NET プログラムです。AdHocAgent は次の 5 つのことを行います：

1. 記述をローカルでチェックし、ジェネレーターにアップロードします（[`.cs` タスク](#the-cs-task-generating-code)）。
2. 生成されたコードを**受信フォルダー**に受信します（[受信フォルダー](#the-received-folder)）。
3. 受信したコードを自分のプロジェクトにデプロイします。生成されたファイルの中に自分が書いたコードを保持します（[デプロイとスマートマージ](#deployment-and-smart-merge)）。
4. 記述の変更がどのホストに影響するかを示します（[`.cs~` タスク](#the-cs-task-which-hosts-a-change-reaches)）。
5. 個人用の揮発性 UUID と、サーバーが与える新しい揮発性 UUID を保持します（[UUID](#uuid-1)）。

ジェネレーターへのアクセスには、ログインとパスワードではなく、個人用の揮発性 UUID を使います。実行には、キーボードの前にいる人が必要ありません。このため、AdHocAgent はデリバリーパイプラインの 1 つのステップにできます（[パイプラインで AdHocAgent を実行する](#running-adhocagent-in-a-pipeline)）。

AdHocAgent は AdHoc アプリケーションでもあります。AdHocAgent は、AdHoc 自身の記述である `AdhocProtocol.cs` の接続 `Communication` を通してサーバーと通信します。AdHocAgent のリポジトリでは、そのホスト `Agent` の生成されたコードは `protocol/gen` にあり、ランタイムライブラリは `protocol/lib` にあります。章 [Actor、状態、分岐](#actors-states-branches)は、この接続を状態マシンの例として使います。この章では、AdHocAgent が各状態で何を行うかを示します。

<a id="how-adhocagent-chooses-the-task"></a>
### AdHocAgent がタスクを選ぶしくみ

最初の引数が、実行の内容を決めます。AdHocAgent は、決まった順序で最初の引数をチェックします。最初に一致したチェックがタスクを決めます：

| # | 最初の引数のチェック  | タスク                                                                                                                                      | UUID が必要か |
|:--|:-----------------------------|:------------------------------------------------------------------------------------------------------------------------------------------|:-------------|
| 1 | 引数がない       | ヘルプを表示し、記述のテンプレートを書き出す（[引数なしの AdHocAgent](#adhocagent-without-arguments)）                           | 不要           |
| 2 | `.cs~` で終わる             | 影響レポートを書き出す（[`.cs~` タスク](#the-cs-task-which-hosts-a-change-reaches)）                                                    | 不要           |
| 3 | 揮発性 UUID の形式を持つ       | 自分の揮発性 UUID として保持する（[UUID](#uuid-1)）                                                                                                    | 不要           |
| 4 | `.md` で終わる              | 受信したコードのデプロイをもう一度行う（[`.md` タスク](#the-md-task-redeploying-received-code)）                                   | 不要           |
| 5 | `.cs?` で終わる             | 記述をブラウザーで動的な図として表示する（[Observer](OBSERVER.md)）                                                            | 不要           |
| 6 | -                            | このステップから、`AdHocAgent.toml` にキー `PersonalVolatileUUID` が必要です。キーがない場合、実行は登録の手順を表示して終了します（コード 1）。 | -            |
| 7 | `.cs` で終わる              | コードを生成する（[`.cs` タスク](#the-cs-task-generating-code)）                                                                            | 必要          |
| 8 | その他のすべての引数          | 拒否：「Unsupported file type ...」とコンバーターへのリンクを表示する。終了コード 2                                                        | -            |

```text
AdHocAgent                                         1  ヘルプと、出発点となる MyProtocolDescription.cs
AdHocAgent .\MyProtocol.cs~                        2  影響レポート
AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f    3  揮発性 UUID を保存する
AdHocAgent .\MyProtocol.md                         4  受信したコードをもう一度デプロイする
AdHocAgent .\MyProtocol.cs?                        5  ブラウザーでの図
AdHocAgent .\MyProtocol.cs                         7  生成する
AdHocAgent .\MyProtocol.CS                         8  ✗ 拒否：拡張子のチェックは大文字と小文字を区別する
AdHocAgent .\schema.proto                          8  ✗ 拒否：先に記述に変換する
```

拡張子のチェックは、大文字と小文字を区別します。`.cs`、`.cs~`、`.cs?`、`.md` は小文字で書きます。

![AdHocAgent の最初の引数の判定チャート。上から下へ順にチェックします。引数なし：ヘルプと、テンプレートファイル（まだない場合）。.cs~ で終わる引数：影響レポート。UUID の形式を持つ引数：AdHocAgent.toml に保持されます。ファイル名は、フォルダーの有無にかかわらず、この形式になることはありません。.md で終わる引数：再デプロイ。ここから先は、キー PersonalVolatileUUID が必要です。.cs で終わる引数：生成。その他のすべての引数：コード 2 とコンバーターへのリンクで終了します。](docs/img/dev-24-agent-dispatch.ja-JP.svg)

最初の引数は、揮発性 UUID の形式を持つ場合に揮発性 UUID になります：`100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`。ファイル名は、フォルダーの有無にかかわらず使えます。`AdHocAgent MyProtocol.cs`、`AdHocAgent .\MyProtocol.cs`、完全パスは、同じタスクになります。

- 記述ファイルがない場合、実行は「There is no description file …」で停止します。
- その他の引数の `.cs` または `.csproj` ファイルがない場合も、実行は「There is no file … Check the path.」で停止します。AdHocAgent は、このような引数を出力フォルダーとして扱いません。

<a id="the-cs-task-generating-code"></a>
### `.cs` タスク：コードの生成

`.cs` タスクは、記述をアップロードし、ジェネレーターがその記述から作るコードを受信します：

```text
AdHocAgent <description>.cs [imported .cs files] [.csproj files] [output folder] [GitHub URL tag tag ...]
```

```text
AdHocAgent .\MyProtocol.cs
AdHocAgent .\MyProtocol.cs D:\Generated
AdHocAgent D:\Protocols\Extended.cs D:\Protocols\Base.cs D:\Generated
AdHocAgent D:\Protocols\Extended.cs D:\Protocols\Descriptions.csproj D:\Generated
```

最初の引数は**記述ファイル**です。これは、ルートプロジェクトを持つファイルです（[記述ファイル](#the-description-file)）。AdHocAgent は、記述ファイルの後の引数を 1 つずつチェックします。引数の順序は影響しません：

| 記述の後の引数                                                                       | 扱い                                                                                                                                                      |
|:-----------------------------------------------------------------------------------------------------|:--------------------------------------------------------------------------------------------------------------------------------------------------------------|
| GitHub の URL のように見える最初の引数（`github.com/...`、`https://` と `www.` の有無は問わない） | オープンソースモードの開始：URL。その後の各引数はタグ（[オープンソース](#open-source)）                                                         |
| 存在する `.csproj` ファイル                                                                           | ファイルの各 `<Compile Include="...">` 項目を `.csproj` のフォルダーを基準に解決し、コンパイルに加える                                      |
| 存在する `.cs` ファイル                                                                               | コンパイルに加える                                                                                                                                     |
| 存在するその他のファイル                                                                            | メッセージなしで無視する                                                                                                                                    |
| 存在しない `.cs` または `.csproj` のパス                                                          | 入力ミス：実行は「There is no file … Check the path.」で停止する                                                                                       |
| 存在するファイルではないその他のすべての引数                                                      | **出力フォルダー**。AdHocAgent は、存在するフォルダーはそのまま使い、存在しないフォルダーは作成する。このような引数が複数ある場合は、各フォルダーを作成し、最後のものが出力フォルダーになる |

ほかのプロジェクトを拡張するプロジェクトには、追加の `.cs` ファイルが必要です。これは、そのプロジェクトがインポートするプロジェクトのソースです（[記述の再利用](#reusing-descriptions)）。AdHocAgent は、これらを記述ファイルと一緒にコンパイルします。出力フォルダーの引数がない場合、出力フォルダーは作業ディレクトリです。

AdHocAgent は、`.csproj` からその `<Compile Include="...">` 項目だけを取り出し、各項目を `.csproj` のフォルダーを基準に完全パスに解決します。`.csproj` に記述ファイルも含まれている場合、AdHocAgent はその項目を除外します。このため、ファイルが 2 回コンパイルされることはありません。ただし、これは最初の引数が、大文字と小文字も同じ完全パスに解決される場合だけです。たとえば、`.\Descriptions.csproj` が `<Compile Include="MyProtocol.cs" />` を含むとします：

```text
AdHocAgent .\MyProtocol.cs .\Descriptions.csproj    ✓ この項目は記述そのものなので除外される
AdHocAgent .\myprotocol.cs .\Descriptions.csproj    ✗ 大文字と小文字が異なる：ファイルは 2 回コンパイルされ、コンパイルは
                                                      重複定義で失敗する
```

記述ファイルの名前は、`.csproj` と同じ大文字と小文字で書きます。または、記述ファイルをその `.csproj` に入れないでください。

生成されたコードは、受信フォルダー `<output folder>/<description file name without .cs>` に届きます。`AdHocAgent .\MyProtocol.cs D:\Generated` の場合、これは `D:\Generated\MyProtocol` です。最初の実行では、AdHocAgent は受信フォルダーの隣にデプロイ指示ファイルも書き出して停止します。その後の各実行は、コードが届くとすぐにデプロイします（[デプロイのワークフロー](#the-deployment-workflow)）。

<a id="what-a-cs-run-does-step-by-step"></a>
### `.cs` の実行がステップごとに行うこと

アップロードまでの作業はすべて自分のコンピューターで行われます。このため、エラーのある記述がサーバーに送られることはありません。

![2 つのレーン（自分のマシンとジェネレーター）での .cs の実行。AdHocAgent は、キー PersonalVolatileUUID をチェックします。記述をローカルでコンパイルし、検証します。ADHOC_PARSE_ONLY で停止できます。オープンソースモードでは、GitHub 上のコピーを検証します。受信フォルダーをクリアします。ラウンドを繰り返して、最初に応答したサーバーに接続します。次に、Version、Invitation、Login、Invitation または InvitationUpdate、Project のアップロードが続きます。記述は、実行が終わるまで読み取り専用です。次に、Progress pack が続きます。最後に、Result が受信フォルダーにストリームとして届き、その後にデプロイが続きます。失敗は、終了コード 1 またはパーサーの終了コードになります。拒否された UUID や、結果より前に失われた接続は、終了コード 1 で終わり、記述は再び書き込み可能になります。](docs/img/dev-24-cs-run.ja-JP.svg)

1. **UUID のキー。** `AdHocAgent.toml` には、キー `PersonalVolatileUUID` が必要です。キーがない場合、実行は登録の手順を表示して終了します（コード 1）。AdHocAgent は、値を後でログインのときにだけ読み取ります。
2. **コンパイルと検証。** AdHocAgent は、すべての記述ファイルを 1 つの C# ライブラリとして、AdHocAgent が含む `org.unirail.Meta` 型に対して一緒にコンパイルします。コンパイラーの警告は無効です。
   - コンパイルエラーがある場合、AdHocAgent は「The description does not compile as C#:」の下にコンパイラーのエラーを表示します。次に、「Fix the errors above and run again.」を表示して終了します（コード 1）。
   - 次に、AdHocAgent のパーサーが、記述が宣言するモデルをチェックします。記述のエラーはどれも、実行をここで停止させます。終了コードは [AdHocAgent の終了コード](#exit-codes-of-adhocagent)にあります。
   - このステップでは、記述ファイルの番号テーブルも更新します（[番号テーブル](#numbers-tables)）。
3. **省略可能な停止。** `ADHOC_DUMP_BRANCHES=1` の場合、AdHocAgent は `branches.dump.txt` を書き出します。`ADHOC_PARSE_ONLY=1` の場合、ここで終了コード 0 で停止します（[AdHocAgent の環境変数](#environment-variables-of-adhocagent)）。
4. **公開されたコピー。** オープンソースモードでは、AdHocAgent は GitHub リポジトリとその `adhoc` フォルダーをチェックします。異なる点がある場合、実行は終了し（コード 1）、AdHocAgent は何も送信しません（[オープンソース](#open-source)）。
5. **受信フォルダーのクリア。** AdHocAgent は `<output folder>/<description stem>` を削除し、ファイルのために準備します。生成されたファイルは届いたときにディスクに書き込まれるため、AdHocAgent はこれを接続が開く前に行います。
6. **接続。** AdHocAgent は、ジェネレーターのサーバーを順番に試します（[ジェネレーターのエンドポイント](#endpoints-of-the-generator)）。
7. **バージョン、ログイン、アップロード、結果。** これらのステップは[ジェネレーターとのやり取り](#the-exchange-with-the-generator)で説明します。
   - `Project` pack が送信されると、AdHocAgent は記述ファイルを読み取り専用にします。
   - `Result` が届くと、AdHocAgent は読み取り専用フラグを外し、サーバーの `info` テキストを表示します。AdHocAgent は、記述ファイルを受信フォルダーの `.description` にコピーします。次に、デプロイが始まります。

<a id="endpoints-of-the-generator"></a>
#### ジェネレーターのエンドポイント

AdHocAgent は、公開されたジェネレーターのサーバーを自分で見つけ、決まった順序で試し、最初に応答したサーバーを使います。

AdHocAgent は、各試行に接続の時間として 10 秒を与えます。次の場合、AdHocAgent は次のサーバーに進みます：

- サーバーが接続を拒否する、またはサーバーに到達できない
- 接続の時間が切れる
- DNS の検索が失敗する
- サーバーは接続するが、15 秒以内に応答しない、または応答せずに接続を閉じる

残りのサーバーがない場合、AdHocAgent は警告を表示し、5 秒待ってから新しいラウンドを始めます。ラウンドは、サーバーが応答するまで続きます。その後、AdHocAgent はこのサーバーを使い続けます。失敗しても、別のサーバーを試すことはありません。

<a id="the-exchange-with-the-generator"></a>
#### ジェネレーターとのやり取り

AdHocAgent とジェネレーターは、`AdhocProtocol.cs` の接続 `Communication` を通して通信します。この接続では、AdHocAgent はホスト `Agent` で、ジェネレーターはホスト `Server` です：

<details>
<summary>状態ごとのやり取り</summary>

| `Communication` の状態 | AdHocAgent が送信するもの                                                                                                                            | サーバーの応答                                                                                         | AdHocAgent が応答に対して行うこと                                                                           |
|:-------------------------|:--------------------------------------------------------------------------------------------------------------------------------------------|:-----------------------------------------------------------------------------------------------------------|:---------------------------------------------------------------------------------------------------------------|
| `Start`                  | `Agent.Version`：UI カルチャ ID の下位バイト、ローカルタイムゾーンの標準 UTC オフセット（15 分単位）、プロトコルバージョン `1` | -                                                                                                          | -                                                                                                              |
| `VersionMatching`        | -                                                                                                                                           | `Server.Invitation`。バージョンが一致しない場合、またはサーバーが現在タスクを受け付けない場合は `Server.Info`        | `Info`：これを表示し、「The server did not take the task.」を表示して終了する（コード 1）                                   |
| `Login`                  | `Agent.Login`：64 ビットずつの 2 つの半分に分けた揮発性 UUID                                                                                                | -                                                                                                          | -                                                                                                              |
| `LoginResponse`          | -                                                                                                                                           | `Server.Invitation`、新しい揮発性 UUID を持つ `Server.InvitationUpdate`。サーバーが揮発性 UUID を拒否する場合は `Server.Info` | `InvitationUpdate`：新しい揮発性 UUID を保持し、次にアップロードする。<br>`Info`：これを復旧のヒント（[UUID](#uuid)）とともに表示し、「The server did not let this UUID in: nothing is generated.」を表示して終了する（コード 1） |
| `TodoJobRequest`         | `Agent.Project`：記述ファイル、シリアル化されたモデル、オープンソースモードでは URL とタグ                                 | -                                                                                                          | 記述ファイルを読み取り専用にし、進行状況の表示を始める                                           |
| `Project`                | -                                                                                                                                           | 任意の数の `Server.Progress`、次に `Server.Result` または `Server.Info`                                     | 進行状況を表示する。<br>`Result`：ファイルを受信し、デプロイする。<br>`Info`：これを表示し、「Nothing is generated: the server's answer above says why.」を表示して終了する（コード 1） |

</details>

記述ファイルと生成されたコードは、圧縮されて接続を通ります。`Agent.Project` と `Server.Result` のファイルリストは、`SrcZip` を通ります。`SrcZip` は `AdhocProtocol.cs` のフローで、Zstd のチェーンです（[変換チェーン](#transform-chains)）。

接続は、`Result` が完了する前に閉じることがあります。原因は、リモート側からのクローズ、突然のクローズ、受信タイムアウト、WebSocket のプロトコルエラーです。この場合、AdHocAgent は「Connection closed before the result was complete ... Nothing was deployed; whatever arrived is in &lt;folder&gt;」を表示します。実行は「Nothing is generated: the connection ended before the result came. Run AdHocAgent again.」を表示して終了します（コード 1）。

サーバーは `Info` の後にも接続を閉じます。ただし、その場合 AdHocAgent はこれら 2 つのメッセージを表示しません。AdHocAgent は、`Info` と表の終了メッセージを表示します。

<a id="the-progress-of-a-task"></a>
#### タスクの進行状況

サーバーは、タスクの処理中に `Server.Progress` pack を送信します。ターミナルでは、AdHocAgent は進行状況を、同じ場所に再描画するブロックとして表示します：

- タスクに 1 行：開始からの時間と、タスクの進行状況
- 各言語に 1 行：現在のパス、現在の作業、言語の進行状況

```text
MyProtocol · 00:41 · 29%
  Java   pass 2 of 4   generating code   ███████░░░░░░░░░  43%
  C#     pass 2 of 4   compiling         █████░░░░░░░░░░░  31%
  TS     pass 1 of 4   compiling         ██░░░░░░░░░░░░░░  12%
```

出力がリダイレクトされている場合（たとえば、パイプラインのログへ）、AdHocAgent はブロックの代わりに通常の行を書き出します。書き出すのは、後でも正しいままの行だけです：

- タスクが受け付けられた
- 言語のパスが完了した
- 結果が届いた

より新しいサーバーが、このバージョンの AdHocAgent にテキストのない値を送信した場合、AdHocAgent はその値を数値として表示します。

<a id="the-received-folder"></a>
#### 受信フォルダー

受信フォルダーは `<output folder>/<description file name without .cs>` です。その第 1 階層には、言語ごとに 1 つのフォルダー（`InCS`、`InJAVA`、`InTS`）があります。各言語フォルダーには、その言語で生成されるホストごとに 1 つのフォルダーがあります（[ホスト、言語、生成されたコード](#hosts-languages-generated-code)）。ホストフォルダーの内容と、AdHocAgent が各部分をデプロイする方法は、[ホストフォルダーの中身](#what-a-host-folder-holds)で説明します。

- ファイルは、AdHocAgent が受信したときにディスクに直接書き込まれます。AdHocAgent は、受信フォルダーの外を指す受信パスを拒否し、実行は終了します（コード 2）。このようなパスは、絶対パスか、`..` で上の階層に移動するパスです。
- `Result` が完了すると、AdHocAgent は、記述ファイルと、記述ファイルと一緒にコンパイルした各ファイルを、受信フォルダーの `.description` にコピーします。
  - 記述ファイルは、フォルダーなしでファイル名だけでサーバーに送られます。2 つのファイルが同じ名前を持つ場合、拡張子の前のカウンターが名前を区別します（`Common.cs`、`Common1.cs`）。`.description` も同じ名前を使います。
  - 各デプロイは、このフォルダーをそのバックアップにコピーします。[`.cs~` タスク](#the-cs-task-which-hosts-a-change-reaches)は、そこで、デプロイされたコードの生成元の記述を見つけます。
- 受信フォルダーのルートにあるドットで始まる名前（`.description` など）は、AdHocAgent 自身の記録です。AdHocAgent は、これを指示ファイルに記載することも、処理することも、デプロイすることも決してありません。
- AdHocAgent は、デプロイの後も受信フォルダーを保持します。その結果、ルートを変更して、新しい生成なしでフォルダーをもう一度デプロイできます（[`.md` タスク](#the-md-task-redeploying-received-code)）。

<a id="pitfalls-of-the-cs-task"></a>
### `.cs` タスクの落とし穴

- **サーバーが記述を処理している間、記述は読み取り専用です。** AdHocAgent は、`Project` pack が送信されるときにフラグを設定します。この間に変更を保存しても、その変更は返ってくるコードに含まれません。
  - AdHocAgent は、実行が終わるときに、どの場合でもフラグを外します。結果、エラー、失われた接続、Ctrl+C のいずれの場合もです。
  - 強制終了された実行（外部から停止されたプロセス）だけが、フラグを残します。その場合、新しい番号が必要な次の実行は、「... is read-only, and its numbers tables need new lines ...」で停止します。
  - このようなファイルのコピーも読み取り専用です。

  フラグは手動で外します（`attrib -r MyProtocol.cs`、`chmod u+w MyProtocol.cs`、またはエディター）。
- **AdHocAgent は受信フォルダーを削除します。** 接続が開く前に、AdHocAgent は `<output folder>/<description file name without .cs>` をその内容ごと削除します。出力フォルダーには一時フォルダーを使います。自身のサブフォルダーを持つフォルダーは決して使わないでください：

  ```text
  ✗ AdHocAgent .\MyProtocol.cs D:\MyApp        D:\MyApp\MyProtocol が削除される
  ✓ AdHocAgent .\MyProtocol.cs D:\Generated    受信したコード専用のフォルダー。デプロイがそれを自分のプロジェクトにコピーする
  ```

- **入力ミスのあるフォルダー名は、新しい出力フォルダーになります。** 引数が、存在するファイルでも `.cs` や `.csproj` のパスでもない場合、AdHocAgent はそれを出力フォルダーとして扱い、フォルダーを作成します。たとえば、`AdHocAgent .\MyProtocol.cs D:\Genrated` は、新しいフォルダー `D:\Genrated` にコードを受信します。入力ミスのある `.cs` または `.csproj` のパスは、フォルダーとして扱われません。実行は「There is no file … Check the path.」で停止します。
- **`.csproj` は、各 `<Compile Include>` 項目を、そしてこれらの項目だけを取り込みます。** リンクされたテンプレートや無関係なソースもコンパイルに入ります。オープンソースモードでは、公開する必要のあるファイルのセットにも入ります。
  - SDK 形式のプロジェクトは、記載していない一部のファイルもコンパイルします。AdHocAgent は、これらのファイルを追加しません。
  - 要素が XML 名前空間を持つ `.csproj`（SDK 以前の形式）は、メッセージなしで何も追加しません。
  - `Include` のない `<Compile>` 要素（`Remove`、`Update`）や、ワイルドカードを含む `Include` は、例外で実行を停止させます。

  記述には、各ファイルを記載した専用の `.csproj` を用意します。または、`.cs` ファイルを 1 つずつ指定します：

  ```xml
  <!-- ✓ Descriptions.csproj：記述ファイルごとに 1 項目 -->
  <Compile Include="Library.cs" />
  <Compile Include="Shared\Common.cs" />

  <!-- ✗ 実行を停止させる -->
  <Compile Include="*.cs" />
  <Compile Remove="Old.cs" />
  ```

- **`.csproj` にも含まれている記述ファイルは、2 回コンパイルされます。** これは、最初の引数がファイルを `.csproj` と同じ大文字と小文字で指定していない場合に起こります（[`.cs` タスク](#the-cs-task-generating-code)）。
- **サーバーが受け付けないタスクは、終了コード 1 で終わります。** AdHocAgent はサーバーのメッセージを表示します。サーバーがログインの前に拒否した場合、実行は「The server did not take the task.」で終わります。サーバーがアップロードの後に拒否した場合、実行は「Nothing is generated: the server's answer above says why.」で終わります。[AdHocAgent の終了コード](#exit-codes-of-adhocagent)を参照してください。

<a id="the-md-task-redeploying-received-code"></a>
### `.md` タスク：受信したコードの再デプロイ

```text
AdHocAgent .\MyProtocol.md
AdHocAgent "D:\Generated\MyProtocol.md"
```

引数はデプロイ指示ファイルです。AdHocAgent は、以前に受信したファイルについて、デプロイを繰り返すだけです。何もアップロードせず、揮発性 UUID も必要ありません。このタスクは、ルートを変更した後や、デプロイをデバッグするときに使います。

受信フォルダーは、指示ファイルのパスから `.md` を除いたものです。`D:\Generated\MyProtocol.md` の場合、これはフォルダー `MyProtocol` です。AdHocAgent は、このフォルダーをまず指示ファイルの隣で探し、次に作業ディレクトリで探します。フォルダーがどちらにもない場合、実行は終了します（コード 1）。メッセージは「The received files ... are neither in ... nor in the working folder ...: there is nothing to deploy.」です。

タスクは、受信フォルダーを持つフォルダーから実行します。理由は、指示ファイルのコマンドが `/InCS/...` のようなパスを指定でき、AdHocAgent がこれらのパスを `<working directory>/<received folder name>` を基準に解決するためです（[ライフサイクルフック](#lifecycle-hooks)）：

```text
cd D:\Generated
AdHocAgent .\MyProtocol.md     ✓ /InCS/... は D:\Generated\MyProtocol\InCS\...

cd D:\
AdHocAgent "D:\Generated\MyProtocol.md"     ✗ フォルダーは .md ファイルの隣で見つかるが、/InCS/... は D:\MyProtocol\InCS\...
```

デプロイが行うことは、[デプロイとスマートマージ](#deployment-and-smart-merge)で説明します。

<a id="the-cs-task-which-hosts-a-change-reaches"></a>
### `.cs~` タスク：変更が波及するホスト

```text
AdHocAgent .\MyProtocol.cs~ [<previous version>~] [imported .cs / .csproj files] [output folder]
```

`.cs~` タスクは、記述をその前のバージョンと比較します。このタスクは `<output folder>/<description stem>.changes.html` を書き出します。内容は、更新する必要のあるホストとその理由です。AdHocAgent は、何もアップロードせず、揮発性 UUID も必要とせず、どちらのバージョンにも書き込みません。

- 前のバージョンは、`~` で終わる最初のその他の引数です。これは、記述ファイル、記述ファイルを持つフォルダー、またはデプロイのバックアップフォルダーにできます。
- このような引数がない場合、AdHocAgent は最後のデプロイが保存した記述を使います。
- 出力がリダイレクトされていない場合、ページは既定のブラウザーで開きます。

次のトピックは、[プロトコルの進化](#evolving-a-protocol)で説明します：

- AdHocAgent が前のバージョンを見つける方法
- ホストの更新が必要になる理由
- スクリプトがページから読み取る JSON

<a id="adhocagent-without-arguments"></a>
### 引数なしの AdHocAgent

AdHocAgent を引数なしで実行すると、AdHocAgent は次のことを行います：

1. ヘルプを表示します。
2. 記述のテンプレートを `MyProtocolDescription.cs` として**作業ディレクトリ**に書き出します。この名前のファイルがすでにある場合、AdHocAgent はそのファイルを保持し、テンプレートを書き出しません。
3. 入力がリダイレクトされていない場合、Enter を待ちます。

テンプレートは、[入門](GETTING_STARTED.ja-JP.md)の出発点です。

<a id="adhocagenttoml"></a>
### AdHocAgent.toml

AdHocAgent は設定を `AdHocAgent.toml` から読み取り、このファイルを AdHocAgent の実行可能ファイルのフォルダーでだけ探します。AdHocAgent は、揮発性 UUID を保持するときにこのファイルを作成します。そのとき、ファイルには次のものが含まれます：

- 設定の説明
- 生成されたコードのフォーマッター

ファイルがない場合は、揮発性 UUID もまだありません。この場合、実行は揮発性 UUID の取得方法を示します。

各設定は 1 行です：

- `key = "value"`
- または `key = 'value'`（リテラル文字列。二重引用符は値の一部です）

`#` で始まる行はコメントです。AdHocAgent は、UUID を保持するときに UUID の行だけを書き込み、その他の行はそのまま保持します。

| キー                               | 保持するもの                                                                                                                              | 書き込み元                                   |
|:----------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------|:---------------------------------------------|
| `PersonalVolatileUUID`            | ログイン時に送信する個人用の揮発性 UUID                                                                                                  | `AdHocAgent <uuid>` と、UUID の各ローテーション |
| `PreviousVolatileUUID`            | 最後の変更で置き換えられた UUID                                                                                             | 新しい UUID を保持するときの AdHocAgent         |
| `format_java` ... `format_swift`  | デプロイ時に言語の生成されたコードをフォーマットするコマンドライン（[生成されたコードのフォーマット](#formatting-the-generated-code)） | テンプレート。パスは自分で修正する          |

```toml
PersonalVolatileUUID = "100b9fd2-e593-485b-a2fe-9b9c82bc1e3f"
```

AdHocAgent は、生成とデプロイのためにその他のキーを読み取りません。

<a id="formatting-the-generated-code"></a>
#### 生成されたコードのフォーマット

生成されたコードはフォーマットなしで届きます。デプロイは、ファイルをコピーする前にコードをフォーマットします。各言語の受信したファイルは、その言語のフォーマッターに渡されます。フォーマッターは `AdHocAgent.toml` で設定します。

フォーマッターはデプロイの設定ではなく、AdHocAgent の設定です。このため、フォーマッターはすべてのプロジェクトに対して 1 か所にあります。デプロイ指示ファイルが持つのは、ルートと自分のステップだけです。

<details>
<summary>各言語のフォーマッター</summary>

| キー            | ファイル                                                           | テンプレートに書かれたフォーマッター                                                       | インストール                                                     |
|:---------------|:----------------------------------------------------------------|:----------------------------------------------------------------------------------------|:------------------------------------------------------------|
| `format_java`  | `.java`                                                         | [clang-format](https://releases.llvm.org/download.html) `-i`、Allman スタイル、スペース 4 つ | LLVM                                                        |
| `format_cs`    | `.cs`                                                           | clang-format、同じスタイル                                                            | LLVM                                                        |
| `format_cpp`   | `.cpp`、`.hpp`、フォルダー `InCPP` の `.h`                  | clang-format、同じスタイル                                                            | LLVM                                                        |
| `format_c`     | `.c`、その他のフォルダーの `.h`                             | clang-format、同じスタイル                                                            | LLVM                                                        |
| `format_ts`    | `.ts`                                                           | [prettier](https://prettier.io/docs/en/install.html) `--write`                          | `npm install -g prettier`                                   |
| `format_rs`    | `.rs`                                                           | `rustfmt`、行は最大 200 列                                                      | Rust に付属                                             |
| `format_go`    | `.go`                                                           | `gofmt -w`                                                                              | Go に付属                                               |
| `format_py`    | `.py`、`.pyi`                                                   | [ruff](https://docs.astral.sh/ruff/) `format`、行は最大 200 列                  | `pip install ruff`                                          |
| `format_dart`  | `.dart`                                                         | `dart format`、行は最大 200 列                                                  | Dart と Flutter に付属                                 |
| `format_swift` | `.swift`                                                        | `swift-format format -i`、行は最大 200 列                                       | Swift 6 に付属                                          |

生成されたコードは型を完全パスで指定するため、行が長くなります。

</details>

各値は、そのフォーマッターが受け付ける形式の**コマンドライン**です。フォーマッターはそれぞれ異なるため、行はシェルのステップと同じように書きます。agent は、言語のファイルをこの行に入れます：

| コマンドライン内 | 実行                                                                                                   | 例                                                     |
|:--------------------|:-------------------------------------------------------------------------------------------------------|:------------------------------------------------------------|
| `FILES`             | すべてのファイルに対して 1 回：コマンドラインが受け付けるだけのファイルを 1 行に入れ、残りのファイルに対してもう一度実行する | `'gofmt -w FILES'`                                          |
| `FILE_PATH`         | ファイルごとに 1 回（ファイルを 1 つ受け付けるフォーマッターの場合）                                            | `'astyle --style=allman FILE_PATH'`                         |
| どちらもない             | 受信フォルダーで、そのままの形で 1 回：`InCS/MyHost` はそのホストのフォルダー                   | `'dotnet format whitespace --folder "InCS/MyHost"'`         |

```toml
# PATH 上にないフォーマッター：その完全パスを、リテラル文字列の中で二重引用符で囲む
format_cpp = '"C:/Program Files/LLVM/bin/clang-format.exe" -i -style=file FILES'
# フォーマットしない言語
format_go = ''
```

- AdHocAgent は、フォーマッターが `PATH` 上にあるものとして、名前でフォーマッターを呼び出します。別の場所にあるフォーマッターの場合は、値にその完全パスを書きます。
- AdHocAgent は、インストールされていないフォーマッターを警告とともにスキップします：`prettier is not installed: 75 files go unformatted`。そのフォーマッターがフォーマットするはずだったファイルはそのままデプロイされ、デプロイは続きます。
- AdHocAgent は、失敗したフォーマッターを、失敗したステップと同じように報告します。
- フォーマッターの後、AdHocAgent は、フォーマッターが region マーカー（`#region`、`//#region`、`//region` の各形式）の前に入れたインデントを取り除きます。その結果、AdHocAgent は各マーカーをその行の先頭で見つけます。
- `AdHocAgent.toml` に言語のキーがない場合、AdHocAgent は AdHocAgent 内のテンプレートから値を取ります。
- 自分の `AdHocAgent.toml` が、テンプレートにフォーマッターがなかった時期のものである場合、最初のデプロイがフォーマッターのセクションを注記とともに追加します。そこでパスを修正します。

<a id="uuid-1"></a>
### UUID

ジェネレーターへのアクセスには、個人用の**揮発性 UUID** を使います。これは 128 ビットの識別子で、サーバーがときどき置き換えます。揮発性 UUID はログイン名とパスワードの代わりになります。このため、実行には人によるサインインが必要ありません。

<a id="getting-your-first-volatile-uuid"></a>
#### 最初の揮発性 UUID を取得する

1. GitHub にサインインします。
2. [Sign-Up Discussion](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up) にメッセージを投稿します。

2-3 分後に投稿が消え、メールが届きます。届く内容は場合によって異なります：

- **初回**は、GitHub のメールアドレスに、AdHoc-Protocol 組織内の自分の**プライベート**リポジトリへの招待が届きます。招待を承諾すると、リポジトリに揮発性 UUID が表示されます。メールが届かない場合は、GitHub の通知設定と迷惑メールフォルダーを調べます。
- **2 回目以降**は、サーバーが新しい揮発性 UUID をそのリポジトリの README に書き込み、GitHub のメールアドレスに送信します。**以前の揮発性 UUID は使えなくなります。** アクセスが停止されている場合、README に新しい揮発性 UUID は表示されません。代わりに、その理由と停止の期限が表示されます。
- **投稿がまだ残っている間**は、リクエストがキューで待っているか、サーバーが利用できない状態です。何もする必要はありません。サーバーがリクエストを自動的に処理します。

1 つの揮発性 UUID は 1 台のコンピューターで使います。揮発性 UUID はときどき変わるので、2 台のコンピューターで共有することはできません。新しいコンピューターで、または再インストールの後に、もう一度投稿します。すると、以前のコンピューターはアクセスを失います。

<a id="applying-a-volatile-uuid"></a>
#### 揮発性 UUID を適用する

```text
AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f
```

最初の引数が UUID の形式の場合、AdHocAgent はそれを揮発性 UUID として保存します：

- AdHocAgent は、GUID のすべての形式を受け付けます。ハイフンの有無、波かっこの有無は問いません。
- AdHocAgent は、UUID をハイフン付きの形式で `AdHocAgent.toml` に保存します。
- UUID が保存済みの値と等しい場合、AdHocAgent はファイルを変更しません。
- UUID が異なる場合、AdHocAgent は置き換えた値を `PreviousVolatileUUID` として保持します。AdHocAgent はファイルを `AdHocAgent.toml.tmp` に書き込み、次にこのファイルを元のファイルの上に移動します。その結果、書き込みが中断されても、途中で切れたファイルが残ることはありません。

実行は、「Your personal volatile UUID is saved in …」とファイルのフルパスを表示して終わります。

AdHocAgent は、UUID の形式でない引数をファイル名として読み取ります。このため、入力を誤った揮発性 UUID を保存することはありません。このような実行はエラーで停止します。`AdHocAgent.toml` に `PersonalVolatileUUID` キーがない場合、実行は終了コード 1 と「There is no personal volatile UUID in … yet. …」で停止します。キーがある場合、実行は終了コード 2 と「Unsupported file type: …」で停止します。

<a id="uuid-rotation-and-recovery"></a>
#### UUID のローテーションと復旧

ログイン時に、サーバーは新しい揮発性 UUID を含む `InvitationUpdate` を送信することがあります。AdHocAgent は、`AdHocAgent <uuid>` と同じ方法でそれを保存します。つまり、置き換えられた UUID が `PreviousVolatileUUID` になります。次に、AdHocAgent はタスクをアップロードします。

置き換えられた UUID は再び使うことができません。このため、`AdHocAgent.toml` を保持します。現在の UUID を持つのはこのファイルだけです。古い値のその他のコピーはすべて古くなります。

サーバーが UUID を拒否した場合、AdHocAgent はサーバーのメッセージを表示します。ファイルに `PreviousVolatileUUID` がある場合、AdHocAgent はそれを再び適用するコマンドも表示します：

```text
AdHocAgent <PreviousVolatileUUID>
```

サーバーは、新しい揮発性 UUID が確認されるまで、以前の揮発性 UUID を有効なまま保持します。このため、以前の UUID を再び適用すると、サーバーは新しい登録なしで新しい揮発性 UUID を発行します。これでうまくいかない場合にだけ、もう一度登録します。

<a id="open-source"></a>
### オープンソース

オープンソースモードは、AdHoc を使うプロジェクトのカタログ専用です。カタログに載るには、プロジェクトに次のものが必要です：

- **500 スター**以上の公開 GitHub リポジトリ
- そのリポジトリ内の **`adhoc`** という名前のフォルダー。このフォルダーには、タスクがアップロードする**各**ファイルのコピーが同じファイル名で入っている必要があります。これらのファイルは、記述ファイル、インポートした各 `.cs` ファイル、`.csproj` 引数が追加する各ファイルです
- プロジェクトのトピックタグ

ファイル引数の後にフォルダーの URL を指定します。次に、タグを 1 つの引数に 1 つずつ指定します：

```text
AdHocAgent .\MyProtocol.cs https://github.com/owner/repo/tree/main/path/to/adhoc networking telemetry iot
AdHocAgent .\MyProtocol.cs .\Shared.cs D:\Generated https://github.com/owner/adhoc networking
```

URL はパスのリストを終わらせ、その後の各引数はタグになります。このため、インポートと出力フォルダーは URL の前に置きます。URL の形式は次の 2 つのどちらかです：

| URL                                                        | 指す場所                                                                                          |
|:-----------------------------------------------------------|:---------------------------------------------------------------------------------------------------|
| `https://github.com/owner/repo/tree/<branch>/<path>/adhoc` | ブランチ `<branch>` の `<path>` にあるフォルダー `adhoc`。`<path>` は空でもかまいません（`.../tree/main/adhoc`） |
| `https://github.com/owner/adhoc`                           | 既定のブランチ上の、`adhoc` という名前のリポジトリ自体                                |

URL とタグの規則：

- スキーム（`https://` または `http://`）と `www.` は省略可能で、大文字と小文字は問いません。
- AdHocAgent は、リポジトリ名から `.git` サフィックスを取り除きます。
- 最後のセグメントは、正確に `adhoc` である必要があります。
- AdHocAgent は、その他のすべての URL を拒否します（コード 1）。たとえば、リポジトリのルートではない `/tree/<branch>/` なしの URL や、`adhoc` 以外の名前のフォルダーを拒否します。
- タグは文字で始まります。タグのその他の文字は、ASCII の文字、数字、`-`、`_` です。
- タグを少なくとも 1 つ指定する必要があります。

ローカルでの検証の後、何かをアップロードする前に、AdHocAgent は次の条件をチェックします：

- 大文字と小文字を区別しない場合に、同じ名前を持つアップロードファイルが 2 つないこと。1 つの GitHub フォルダーには、ある名前のファイルを 1 つしか置けないためです。
- リポジトリが公開されていて、500 スター以上あること。
- フォルダー（指定したブランチ上、または既定のブランチ上）に、アップロードする各ファイルと同じ名前のファイルがあること。対象になるのは、フォルダーの直下にあるファイルだけです。フォルダーにはその他のファイルがあってもかまいません。
- AdHocAgent が UTF-8 BOM を取り除き、CRLF と CR の改行を LF に変えた後で、各コピーがアップロードするファイルと等しいこと。この規則があるのは、git がチェックアウト時に BOM と改行を変えるためです。

条件が満たされない場合、AdHocAgent はタスクを拒否し（コード 1）、何も送信せず、修正すべき点を知らせます。サーバーも同じチェックを再び行います。このため、公開したコピーは、生成に使うファイルと常に同一である必要があります。

AdHocAgent は、これらのチェックを GitHub API で行います。トークンがない場合、GitHub API が受け付けるリクエストは、1 つのアドレスから 1 時間に 60 件です。この制限をなくすには、`GITHUB_TOKEN` を設定します。GitHub がリクエストを拒否した場合（403 または 429）、メッセージがそのことを知らせます。404 は、リポジトリまたはフォルダーが存在しないか、リポジトリがプライベートであることを意味します。

URL とタグは、`AdhocProtocol.cs` の `Project.github` フィールドと `Project.tags` フィールドでサーバーに送られます。各フィールドには最大 1 000 文字が入ります。`Project.tags` では、1 つの空白でタグを区切ります。実行に URL がない場合、両方のフィールドは空のままです。

<a id="environment-variables-of-adhocagent"></a>
### AdHocAgent の環境変数

| 変数                | 効果                                                                                                                                                                                                                                                          |
|:------------------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `ADHOC_PARSE_ONLY=1`    | `.cs` タスクは記述をコンパイルして検証し、終了コード 0 で停止します。何もアップロードしません。<br>`PersonalVolatileUUID` キーは存在する必要がありますが、AdHocAgent はその値を使いません |
| `ADHOC_DUMP_BRANCHES=1` | `.cs` タスクは、記述の隣に `branches.dump.txt` を書き込みます。このファイルには次のものが示されます：<br>各接続、Actor、状態、分岐と、その pack と pack の ID<br>接続の各側が送信する pack と解析する pack<br>pack のヘッダー<br>各ホストの実装設定 |
| `ADHOC_VERBOSE=1`       | AdHocAgent は、作業の結果も表示します：<br>各ストリームの変換チェーン<br>trim された各フィールドを切断する区間<br>各仮想接続のルート<br>各ロールの権限<br>AdHocAgent が読み取る構成ファイル<br>この変数がない場合、実行は対応が必要な項目だけを表示します |
| `ADHOC_TRACE=1`         | AdHocAgent の各メッセージの末尾に、そのメッセージを書いた AdHocAgent のソースコードの行が付きます。AdHocAgent 自体についての報告に使います |
| `NO_COLOR`（任意の値）  | AdHocAgent の出力と、AdHocAgent が実行するツールのエラー出力に ANSI の色を付けません。出力がリダイレクトされている場合も色はオフになります |
| `FORCE_COLOR`（任意の値） | 出力がリダイレクトされている場合も、AdHocAgent の出力に色を付けます。ANSI の色を表示する CI ログに使います |
| `GITHUB_TOKEN`          | オープンソースモード：GitHub API によるチェックのためのトークンです。トークンなしの場合の、1 時間に 60 件というリクエストの制限をなくします |

<a id="exit-codes-of-adhocagent"></a>
### AdHocAgent の終了コード

各メッセージは、時刻、レベル、テキストを持つ 1 つのエントリです。レベルは、赤の `ERR`、黄色の `WRN`、シアンの `INF` です。

メッセージは、対象の場所を次の方法で示します：

- 記述ファイルのフルパスと行で示す：`D:\Projects\Shop\Shop.cs:42`
- C# コンパイラのエラーの場合は、行と列で示す：`D:\Projects\Shop\Shop.cs(42,17)`

VS Code、JetBrains の IDE、Windows Terminal では、これをクリックすると、その場所でファイルが開きます（一部は Ctrl+クリックが必要です）。このマニュアルでは、場所を `(line N)` と書きます。

実行は、対応が必要な項目を表示します。つまり、エラー、警告、書き込んだファイルです。`ADHOC_VERBOSE=1` は、AdHocAgent の作業の結果を追加します。`NO_COLOR` を設定した場合と、出力がファイルまたはパイプに送られる場合は、色がオフになります。`FORCE_COLOR` は、色を表示する CI ログのために、この両方の場合でも色をオンにします。

AdHocAgent は、意図的に停止するとき、次のステップを行います：

1. 理由をログに記録します。コードが 0 でない場合は、理由をエラーとして記録します。
2. 「Press ENTER to exit」を表示し、1 行の入力を待ちます。
3. コードを返して終了します。

一部の実行は、このプロンプトなしで、コード 0 で終わります：揮発性 UUID の適用、`ADHOC_PARSE_ONLY`、影響レポートの書き込み、最初の指示ファイル。

| コード                          | 条件                                                                                                                                                                                                                                                                                                                                                                                                        |
|:------------------------------|:------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `0`                           | タスクが完了した：デプロイが完了した、UUID が適用された、レポートが書き込まれた、`ADHOC_PARSE_ONLY` が実行を停止した、最初の指示ファイルが生成された、または「Deploy now?」に `n` と答えた |
| `1`                           | 既定のエラー：構成、記述のコンパイルエラー、オープンソースのチェック、サーバーが拒否したログイン、結果の前に終わった接続、失敗したデプロイ、指示ファイルにルートがない、受信フォルダーがない、失敗した C# の処理ステップ、多くの記述エラー |
| `2`                           | サポートされないファイルの種類、受信フォルダーの外にある受信パス、多くの記述エラー。例：複数のプロジェクトを宣言するファイル、互いにインポートしないプロジェクトでの 2 つの属性置換（[記述の再利用](#reusing-descriptions)） |
| `22`                          | 接続本体の誤った場所にある状態、定数セット、その他の宣言（[記述ファイル](#the-description-file)、[定数と列挙型](#constants-and-enums)）       |
| `23`                          | サポートされない型のフィールド |
| `45`                          | 接続とホスト：接続のないルートプロジェクト、言語マーカーのないホスト、種類が誤った構成ターゲット（[ホスト、言語、生成されたコード](#hosts-languages-generated-code)） |
| `56`                          | 定数：サポートされない型の定数（[定数と列挙型](#constants-and-enums)） |
| `66`                          | 番号：1 つのプロジェクト内で同じ番号を持つ同じ種類の 2 つのエンティティ、または生成された名前が宣言された名前と異なる pack や仮想接続（[番号テーブル](#numbers-tables)） |
| `77`                          | trim と `Resumable` のエンドポイント（[trim](#trims)、[セッション、配信保証、UDP](#sessions-guaranteed-delivery-udp)） |
| `88`                          | `Stream` と `File` の pack とフィールド（[ストリーム](#streams)） |
| `123`                         | 生成されたコードが保持できない名前：生成された接続のメンバーと同じ名前の Actor、その搬送接続のメンバーと同じ名前の仮想接続、2 つのプロジェクトの最上位にある同じ名前。コンソールでは、AdHocAgent は新しい名前を提案し、記述内の名前を変更して停止します。もう一度実行します。<br>番号テーブルに新しい行が必要な、読み取り専用の記述ファイル |
| `-1`（Linux と macOS では 255） | 自分がキャンセルした：孤立したコードのプロンプトで、または処理ステップやフックが失敗した後に `N` で。<br>入力がリダイレクトされた状態での孤立したコード。<br>AdHocAgent が開始できない外部コマンド。<br>一部の記述エラー：最小値が最大値と等しい値の範囲、`[MinMax]` を受け付けない型への `[MinMax]`、フィールドと一致しない `[D]` 引数。最後のエラーの例は、配列ではないフィールドへの配列の長さ、文字列、Map、Set ではないフィールドへの `+` の長さです |

コードは診断に使い、インターフェイスとしては使わないでください。スクリプトが信頼できるのは、0 と 0 以外の違いだけです。

<a id="running-adhocagent-in-a-pipeline"></a>
### パイプラインで AdHocAgent を実行する

AdHocAgent は、人がいなくても実行できます。次の規則に従います：

- **`AdHocAgent.toml` を実行から実行へ引き継ぐ。** サーバーは揮発性 UUID を置き換えます。置き換えられた揮発性 UUID は再び使うことができません。各実行の前にファイルを復元し、各実行の後にファイルを保存します。これで、各実行は前の実行が受け取った揮発性 UUID で始まります。
- **生成せずに検証する。** `ADHOC_PARSE_ONLY=1` は、プルリクエスト内の記述をチェックし、アップロードしません。
- **終了コードを使う。** 生成されたコードを受け取らなかった実行は、0 以外の終了コードで終わります。たとえば、拒否されたログイン、結果の前に終わった接続、失敗したデプロイは、このようなコードを返します。完了したデプロイは、「✔ The code is deployed」をログに記録します。
- **プレーンな出力。** リダイレクトされた出力には色がなく、進行状況をプレーンな行で表示します。`NO_COLOR` は、ターミナルでも色をオフにします。
- **オープンソースモード**では、パイプラインが GitHub API のほかのユーザーと同じアドレスを持つ場合に、`GITHUB_TOKEN` が必要です。
- **プロンプトには入力で答える。** 回答をパイプで渡します。たとえば、`echo y | AdHocAgent .\MyProtocol.cs` です。`n` と答えるには、空のソースから入力をリダイレクトします。
- **孤立した region には常に人が必要。** 入力がリダイレクトされている場合、デプロイは何かを書き込む前に停止します（コード -1）。解決するには、対話型で実行します。

<a id="prompts-of-adhocagent-with-redirected-input"></a>
#### 入力がリダイレクトされた場合の AdHocAgent のプロンプト

| プロンプト                                                                      | 条件                                                                                                                                                                       | 入力がリダイレクトされた場合                                                                                                                                                                                                                                                        |
|:----------------------------------------------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 「Deploy now? (y = deploy now / n = update the list and stop, deploy later)」 | 受信したファイルが指示ファイルともう一致しない、またはデプロイ先に孤立ファイルがある（[1 回のデプロイ実行の流れ](#one-deployment-run-step-by-step)） | 1 行を読み取ります。`y` で始まる行はデプロイします。その他の入力と、入力の終わりは、リストを更新してコード 0 で終了します |
| 「Remove it and go on? (y/N)」                                                | 自分のコードを含む region が新しいコードにない（[孤立したコードの保護](#orphaned-code-protection)） | 尋ねません。デプロイは、デプロイ先に書き込む前に「The deployment is stopped: your code above would be removed, and with the input redirected there is nobody to agree.」で停止します（コード -1） |
| 「Go on with the deployment? Enter N to stop, anything else to go on:」       | 処理ステップまたはフックが失敗した：0 以外の終了コードで終わった | 尋ねません。AdHocAgent は警告「The deployment goes on: with the input redirected there is nobody to ask.」を表示し、デプロイは続きます |
| 「Press ENTER to exit」                                                       | 意図的な停止（[AdHocAgent の終了コード](#exit-codes-of-adhocagent)） | 表示しません。実行はすぐに終了します |

プロンプトは、その条件が発生したときにだけ表示されます。指示ファイルが受信したファイルと一致し、デプロイが孤立ファイルを見つけない場合、デプロイは尋ねません。

<a id="descriptions-from-other-schema-languages"></a>
### ほかの schema 言語からの記述

AdHocAgent が読み取るのは AdHoc の記述だけです。既存の schema から始めるには、別のコンバーターでそれを AdHoc の記述に変換します。各コンバーターには専用のリポジトリがあります。[AdHoc プロトコルへのコンバーター](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol)を参照してください。構造の形が変わることがあるので、コンバーターの結果を調べます。たとえば、コンバーターは union を省略可能なフィールドの pack に変換し、選択肢ごとに 1 つのフィールドを作ります（[フィールドと型](#fields-and-types)）。

<a id="third-party-components-of-adhocagent"></a>
### AdHocAgent のサードパーティコンポーネント

AdHocAgent は .NET 10 を対象とし、次のパッケージを使います：

| パッケージ                                                                                                                                   | バージョン | 用途                                                                                               |
|:------------------------------------------------------------------------------------------------------------------------------------------|:--------|:-------------------------------------------------------------------------------------------------------|
| [Microsoft.CodeAnalysis.CSharp](https://www.nuget.org/packages/Microsoft.CodeAnalysis.CSharp/) と Microsoft.CodeAnalysis.Common（Roslyn） | 5.9.0   | 記述のコンパイルと読み取り、デプロイの C# 処理ステップのコンパイル |
| [AdHoc.Crypto](https://github.com/AdHoc-Protocol/adhoc-crypto/releases/latest)                                                              | 0.1.*   | ネイティブライブラリ `adhoc-crypto`。ランタイムライブラリに Zstd ステージを提供します。このステージは、AdHocAgent がサーバーに送信するファイルと、サーバーから受信するファイルを圧縮します |

---

<a id="deployment-and-smart-merge"></a>
## デプロイとスマートマージ

*パイプライン：記述 → AdHocAgent → ジェネレーター → 生成されたコード → **スマートマージとデプロイ** → ランタイム*

デプロイは `.cs` の実行の最後のステップです。AdHocAgent は、受信したコードを自分のプロジェクトのフォルダーにコピーします。Markdown ファイルである**デプロイ指示ファイル**が、各ファイルの置き場所を示します。AdHocAgent はこのファイルを 1 回だけ生成し、その後は自分で編集します。デプロイ中に、AdHocAgent は次の操作も行います：

- 生成されたファイルの中に自分が書いたコードを、それらのファイルの新しいバージョンにマージします（**スマートマージ**）。
- 上書きまたは削除する各ファイルのバックアップコピーを作ります。また、これらのファイルを元に戻すスクリプトも書き込みます。

デプロイは次のときに実行されます：

- 指示ファイルにルートがある場合、各 `.cs` の実行の直後
- `.md` タスクで、AdHocAgent が以前に受信したコードに対して単独で（[AdHocAgent](#adhocagent)）

![ディスク上のデプロイのフォルダー。出力フォルダー D:/Generated には、受信フォルダー MyProtocol、指示ファイル MyProtocol.md、以前のリスト MyProtocol.1.md、バックアップフォルダー MyProtocol_1 があります。受信フォルダーには、.description と、言語フォルダーとホストフォルダーがあります。バックアップフォルダーには、復元スクリプト、.description、ミラーされたファイルがあります。InCS/Server の行にあるルートは、gen、lib、ライセンスを D:/Projects/server/protocol にコピーします。このフォルダーはジェネレーターの領域です。プロジェクト自身の Server.csproj と src フォルダーはその隣にあり、デプロイはこれらを変更しません。ファイル demo.cs と Project.csproj は、リストにその行がない限り、受信フォルダーに残ります。](docs/img/dev-25-deploy-folders.ja-JP.svg)

<a id="the-deployment-workflow"></a>
### デプロイのワークフロー

1. **最初の実行。** 最初の `.cs` の実行では指示ファイルが見つからないので、AdHocAgent は受信フォルダーの隣に指示ファイルを書き込み、何もデプロイしません。AdHocAgent は、もう一度実行する方法を示す警告をログに記録し、終了コード 0 で終わります。
2. **ルートを書く。** 指示ファイルを開きます。使う各ホストフォルダーの行を見つけます。この行の末尾に、生成されたコードだけを置くフォルダーへのルートを追加します。使わない各ホストの行の末尾には、`⛔` を付けます。
3. **デプロイする。** 指示ファイルがあるフォルダーで、`AdHocAgent .\MyProtocol.md` を実行します。このコマンドは、AdHocAgent が以前に受信したコードをデプロイし、コードを再び生成することはありません。ルートを変更するたびに、このコマンドを再び実行します。
4. **繰り返す。** 2 回目以降の各 `.cs` の実行は、結果が届いた直後にデプロイします。AdHocAgent は、自分のルート、指示ファイル内の自分のメモ、生成されたファイル内の自分のコードを、ある生成から次の生成へ保持します。

<a id="the-deployment-instructions-file"></a>
### デプロイ指示ファイル

指示ファイルの名前は、受信フォルダーの名前です：`<received folder name>.md`。受信フォルダーの名前は、記述ファイルから決まります。たとえば、`MyProtocol.cs` からは、受信フォルダー `MyProtocol` と指示ファイル `MyProtocol.md` ができます。

この名前が指示ファイルとその受信フォルダーを結び付けます。このため、ファイルの名前を変更しないでください。ファイルまたはフォルダーを移動するには、両方を一緒に移動します。

<a id="where-the-instructions-file-is-looked-for"></a>
#### 指示ファイルを探す場所

| タスク  | AdHocAgent が探す場所                                                                                                                                             |
|:------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `.cs` | 受信フォルダーの隣（つまり、出力フォルダー内）、次に作業ディレクトリ。ファイルがどちらにもない場合、AdHocAgent は受信フォルダーの隣に新しいファイルを生成します |
| `.md` | 指定したファイル。受信フォルダーは、このファイルのパスから `.md` を除いたものです。AdHocAgent は、受信フォルダーをファイルの隣で探し、次に作業ディレクトリで探します |

AdHocAgent は、記述ファイルのフォルダーが出力フォルダーまたは作業ディレクトリでない限り、そのフォルダーを探しません。

<a id="what-a-generated-instructions-file-contains"></a>
#### 生成された指示ファイルの内容

生成された指示ファイルには、ファイル自身の説明が入っています。このため、このマニュアルなしで、受信したファイルをルーティングできます。ファイルはクイックスタートで始まり、クイックスタートには次のものがあります：

- ステップ
- このファイルのパスを含むコマンドライン
- デプロイ先はジェネレーターのものであるという警告と、安全なプロジェクトレイアウト

その後に、ファイルには次のセクションがあります：

1. **ホスト**：言語フォルダーとホストフォルダーのツリー。
2. **ルート**：ルートの規則。
3. **ホストフォルダーの中身**：その項目と、デモやプロジェクトファイルを求める方法。
4. **デプロイが行うこと**：ステージとバックアップ。
5. **生成されたファイル内の自分のコード**：挿入ポイントと生成ブロック。
6. **コードのフォーマット**：AdHocAgent は、受信したコードを自身の設定でフォーマットします（[生成されたコードのフォーマット](#formatting-the-generated-code)）。
7. **自分のステップ**：処理ステップとフックの書き方。

ファイル内の例は、AdHocAgent が読み取らない形式になっています。ステップやフックが実行されるのは、それがファイルの最上位のブロックである場合だけです。ほかのブロックの中のブロックはテキストです（[デプロイ前の処理ステップ](#processing-steps-before-deployment)）。AdHocAgent は、ツリーの行をファイル内のどこからでも読み取ります。自分のメモにも同じ安全な形式を使います：

| ✗ 実行される、または AdHocAgent がツリーの行として読み取る   | ✓ 例のままになる                                    |
|:------------------------------------------------|:------------------------------------------------------|
| ` ```shell InCS/**/*.cs ` ブロック               | 4 つのバッククォートの ` ````text ` ブロックに入れた同じブロック |
| 例としての `- 📁[Server](/D:/x/InCS/Server)` | 先頭の `- ` を除いた同じ行           |

<a id="the-tree-of-received-files"></a>
#### 受信したファイルのツリー

ツリーは、受信フォルダーの言語フォルダーと、その中のホストフォルダーの Markdown リストです。ルートはこれらの行に書きます。次は、受信フォルダー `D:\Generated\MyProtocol` のツリーとルートです：

```markdown
- 📁[InCS](/D:/Generated/MyProtocol/InCS)
	- 📁[Server](/D:/Generated/MyProtocol/InCS/Server) [](/D:/Projects/server/protocol/)
- 📁[InJAVA](/D:/Generated/MyProtocol/InJAVA)
	- 📁[Device](/D:/Generated/MyProtocol/InJAVA/Device) ⛔ not used yet
- 📁[InTS](/D:/Generated/MyProtocol/InTS)
	- 📁[Browser](/D:/Generated/MyProtocol/InTS/Browser) [](/D:/Projects/web/src/protocol/)
```

AdHocAgent が行を読み取り、書き込む方法：

- **行**は `- <icon>[<name>](<path>)` です。AdHocAgent は、ファイル内のどこにあっても行を見つけます。リンクは、受信フォルダー内のフォルダーまたはファイルのパスです。空白を含むパスは山かっこで囲みます：`(</D:/My Out/MyProtocol/InCS>)`。
- **アイコン**は拡張子から決まります：`📁` フォルダー、`＃` `.cs`、`☕` `.java`、`🌀` `.ts`、`📜` `.js`、`🌐` `.html`、`🎨` `.css`、`{}` `.json`、`🧩` `.cpp`、`🧾` `.h`、`⚙️` `.rs`、`🐹` `.go`、`🟪` `.kt`、`🐦` `.swift`、`🔧` `.c`、`🎯` `.dart`、`🐍` `.py`、`📄` その他のすべてのファイル。ほかのアイコンを持つ行は、ツリーの行ではありません。
- 行の**識別情報**は、そのリンクのうち、言語フォルダーから始まる部分です。上の例では `InCS/Server` です。その前のフォルダーは変わってもかまいません。このため、受信フォルダーと指示ファイルを一緒に移動できます。どの行がどの行の中にあるかを示すのは、リストの入れ子ではなく、パスです。インデントは読み手のためだけのものです。言語フォルダーは、リンクの中で次のいずれかの名前を持つ最初のフォルダーです：`InCPP`、`InRS`、`InCS`、`InJAVA`、`InGO`、`InTS`、`InSwift`、`InC`、`InDart`、`InPy`。このため、その上のフォルダーにこのような名前を付けないでください：

  ```text
  ✗ D:\InCS\Generated\MyProtocol\InCS\Server   出力フォルダーが InCS という名前のフォルダーの中にある
  ✗ D:\Generated\InTS\InTS\Browser             記述ファイルが InTS.cs なので、受信フォルダーが InTS になる
  ✓ D:\Generated\MyProtocol\InCS\Server
  ```

  このような名前があると、AdHocAgent は各行を誤ったフォルダーから読み取ります。その結果、どの行も受信したファイルと一致せず、各実行が行を NEW と REMOVED として報告します。
- **メモ**は、行のリンクとそのルートの間にあるすべてのテキストです。上の例では `not used yet` です。AdHocAgent は、リストを再構築するときにメモを保持します。行は `[` で終わるので、メモに `[` を含めることはできません。AdHocAgent はこの `[` の後のテキストを読み取りません。ルートはこのテキストの一部です。AdHocAgent がリストを再構築すると、このテキストは失われます。

  ```text
  ✗ - 📁[Server](/D:/Generated/MyProtocol/InCS/Server) server [v2] [](/D:/Projects/server/protocol/)   ルートが失われる
  ✓ - 📁[Server](/D:/Generated/MyProtocol/InCS/Server) server, v2 [](/D:/Projects/server/protocol/)
  ```

- **メモはその行で終わります。ルートは次の行に続けることができます。** 次の行、または空行の後で、`[` がその行の最初のテキストである場合、AdHocAgent はそれをルートとして読み取ります。次の行がほかのテキストで始まる場合、行はそこで終わり、AdHocAgent はそのテキストの後のルートを読み取りません。その結果、AdHocAgent は、ツリーのすぐ下の行の先頭にあるリンクを、最後の行のルートとして読み取ります。フックがこのようなリンクであることもあります。ツリーとこのようなリンクの間には、ほかのテキストを置きます。

  ```text
  ✗ - 📁[Server](/D:/Generated/MyProtocol/InCS/Server) the code of
      the server [](/D:/Projects/server/protocol/)                    ルートがテキストの後にある：読み取られない
  ✓ - 📁[Server](/D:/Generated/MyProtocol/InCS/Server) the code of the server
      [](/D:/Projects/server/protocol/)                               ルートが行の先頭にある：読み取られる
  ```
- **AdHocAgent は、リストを 1 つの単位として書き直します。** リストの 2 つの行の間にテキストを書くと、AdHocAgent がリストを再構築するときに、そのテキストは失われます。テキストは、行のメモとして、またはリストの外に書きます。

受信したファイルがリストと一致しなくなることがあります。たとえば、ホストが追加または削除された場合や、一部の行が届かなかったファイルを示している場合です。このとき、AdHocAgent は受信したファイルからリストを再構築します：

- 受信したフォルダーまたはファイルとまだ一致する各行は、そのルート、`⛔`、メモを保持します。
- リストの周りのすべてのテキストはそのまま残ります。つまり、説明、処理ステップ、自分のテキストです。
- 再構築の前に、AdHocAgent はファイルの以前のバージョンを `<stem>.<n>.md`（`MyProtocol.1.md`、`MyProtocol.2.md`、...）としてファイルの隣にコピーします。
- ファイル内にリストが見つからない場合、AdHocAgent は新しいリストを先頭に置きます。ファイルのすべてのテキストは、リストの下に残ります。

<a id="what-a-host-folder-holds"></a>
#### ホストフォルダーの中身

ホストフォルダーには 2 つの種類の項目があり、AdHocAgent はそれらを異なる方法でデプロイします：

| ホストフォルダー内                                                                                                               | 内容                                                              | デプロイ                                       |
|:-------------------------------------------------------------------------------------------------------------------------------|:------------------------------------------------------------------------|:-----------------------------------------------|
| `gen`                                                                                                                          | 生成されたプロトコルのコード。その `__` フォルダーには内部のヘルパーコードがあります | **常に**、ホストフォルダーと一緒に、その場所に |
| `lib`                                                                                                                          | ホストが使う AdHoc ランタイムライブラリの部分と、その `LICENSE.md` と `NOTICE` | **常に**、ホストフォルダーと一緒に、その場所に |
| `LICENSE-GRANT.md` などの `.md` ファイル                                                                                        | コードの利用条件                                            | **常に**、ホストフォルダーと一緒に、その場所に |
| `demo`：フォルダー（Java）またはファイル（`demo.cs`、`demo.ts`、`demo.py`、`demo.dart`、`demo.rs`、`main.go`、`demo.cpp`、`demo.c`、`app/demo.swift`） | ホストのスケルトン：自分が実装する各メソッドと、挿入ポイント | リストにその行がある場合だけ                |
| プロジェクトファイル：`Project.csproj`、`package.json`、`tsconfig.json`、Java のホストフォルダーではソースファイルのリストである `sources`  | ホストフォルダーを独立したプロジェクトとしてビルドするファイル              | リストにその行がある場合だけ             |

正確な規則：AdHocAgent は、`demo` を除くホストフォルダーの各サブフォルダーを、常にホストフォルダーと一緒にデプロイします。`demo` フォルダーと、ホストフォルダーの直下にある各ファイル（`.md` ファイルを除く）は、省略可能です。

**自分のプロジェクトが実行の土台とするコードは固定です。** `gen`、`lib`、ライセンスにはリスト内の行がありません。このため、リストからは、それらの一部を削除することも移動することもできません。リストに `gen`、`lib`、またはそれらの中の項目の行がある場合、AdHocAgent はその行を削除します。その行にルート、`⛔`、メモがある場合、AdHocAgent はそれを REMOVED として報告します。

**コードが必要としない項目は省略可能です。** デモまたはプロジェクトファイルをデプロイするには、そのホストの下にその行を追加します。行は、ほかの行と同じように書きます：

```markdown
  - 📁[Server](/D:/Generated/MyProtocol/InCS/Server) [](/D:/Projects/server/protocol/)
	- ＃[demo.cs](/D:/Generated/MyProtocol/InCS/Server/demo.cs)
	- 📄[Project.csproj](/D:/Generated/MyProtocol/InCS/Server/Project.csproj) [](/D:/Scratch/server-skeleton/)
```

- 行のリンクの後に何もない場合、項目はホストと同じ場所の、その位置に置かれます。たとえば、上の `demo.cs` は `D:\Projects\server\protocol` に置かれます。
- 行に専用のルートがある場合、項目はその場所**にも**置かれます。ルートは加算されるので、ホストのルートも引き続き適用されます（[ルートの継承とフィルター](#route-inheritance-and-filters)）。たとえば、上の `Project.csproj` は、`D:\Scratch\server-skeleton` と `D:\Projects\server\protocol` に置かれます。
- 行を削除すると、AdHocAgent はその項目をデプロイしません。各デプロイのレポートは、デプロイしなかった省略可能な項目を示します：`⛔ optional: deployed when the list has its line`。
- デモまたはプロジェクトファイルの行に `⛔` だけがある場合は、行がない場合と同じ効果があり、AdHocAgent はその行を削除します。`⛔` の隣にメモがある場合、その行は理由の記録として残ります。
- `demo` フォルダー内のファイルの行も、同じ方法で書くことができます。その行は、ルート、`⛔`、メモのいずれかがある間、リストに残ります。

以前のバージョンの AdHocAgent は、指示ファイルに各ファイルを列挙し、`⛔` のないすべての項目をデプロイしていました。次のデプロイで、AdHocAgent はこのようなファイルを新しい形式に変えます。デプロイの結果は変わりません：

- 行に `⛔` がなかったデモまたはプロジェクトファイルは、その行を保持し、同じ場所に置かれます。
- このような行に `⛔` だけがある場合、AdHocAgent はその行を削除します。
- メモ付きの `⛔` は残ります。
- 下位のレベルにあるファイルの行に何もなかった場合、AdHocAgent は尋ねずにその行を削除します。

<a id="routes-where-received-files-go"></a>
### ルート：受信したファイルの置き場所

**ルート**は、行の末尾、行のリンクの後にある Markdown リンクです：`[<filter>](<destination>)`。

- **フィルター**は省略可能な正規表現です。フィルターが空の場合、ルートはすべてのファイルに適用されます。
- **デプロイ先**は、自分のファイルシステム上のパスです。

```markdown
  - 📁[Server](/D:/Generated/MyProtocol/InCS/Server) the code of the host [](/D:/Projects/server/protocol/)
```

<a id="destination-paths-and-the-trailing-separator"></a>
#### デプロイ先のパスと末尾の区切り文字

- Windows のパスは、`/D:/dir/`（Markdown では先頭に `/` が必要です）または `D:\dir\` と書きます。
- 空白を含むパスは山かっこで囲みます：`</D:/My Projects/dir/>`。
- デプロイ先は絶対パスで書きます。AdHocAgent は、相対パスを作業ディレクトリを基準に解決します。
- `)` はリンクを終わらせるので、デプロイ先に `)` を含めることはできません。たとえば、`C:\Program Files (x86)\...` のようなフォルダーはデプロイ先にできません。

デプロイ先の末尾の `/` または `\` が効果を持つのは、ファイルの行だけです：

| 行            | デプロイ先                                  | ファイルが置かれる場所                                                                                                                              |
|:----------------|:---------------------------------------------|:--------------------------------------------------------------------------------------------------------------------------------------------------|
| フォルダー `Server` | `/D:/Projects/server/protocol/`              | `gen\X.cs` → `D:\Projects\server\protocol\gen\X.cs`。フォルダーの**中身**がデプロイ先に入ります。AdHocAgent はフォルダー `Server` 自体は作りません |
| フォルダー `Server` | `/D:/Projects/server/protocol`               | 同じです。フォルダーの行では、デプロイ先は常に中身を受け取るフォルダーです。その結果、デプロイ先でこのフォルダーに新しい名前を付けることもできます |
| ファイル `demo.cs`  | `/D:/Projects/server/demo/`                  | そのフォルダーの中：`D:\Projects\server\demo\demo.cs`                                                                                               |
| ファイル `demo.cs`  | `/D:/Projects/server/demo/ServerSkeleton.cs` | 正確にそのパス。AdHocAgent はファイルをその名前でコピーします                                                                                    |

ファイルの行にあるルートは、そのファイルがフォルダーから継承するルートに加わります。このため、上のファイルの 2 つの行のどちらでも、`demo.cs` はホストにあるルートのデプロイ先にも置かれます。

<a id="route-inheritance-and-filters"></a>
#### ルートの継承とフィルター

フォルダー内のすべての項目は、そのフォルダーにあるルートを継承します。各ファイルは、ルートを持つフォルダーからの相対パスを保持します。このため、ホストフォルダーにある 1 つのルートで、その `gen` と `lib` のツリー全体をデプロイできます。フォルダー内の行にあるルートは、継承したルートに加わり、継承したルートを置き換えません。1 つの行にあるすべてのルートが適用されるので、1 つのファイルを多くの場所に置くことができます。

フィルターは、フォルダーのルートを、パスがフィルターと一致するファイルに限定します：

- AdHocAgent は、フィルターを、受信フォルダー内のファイルの**絶対パス**と比較します。このパスは、ファイルシステムが書くとおりの形です。Windows では、このパスのフォルダーの間に `\` があります。
- 比較では、大文字と小文字を区別します。
- ファイルの行では、フィルターは効果を持ちません。
- `]` はフィルターを終わらせるので、フィルターに `]` を含めることはできません。このため、選択肢は文字クラスではなく `( | )` で書きます：

```markdown
  - 📁[Browser](/D:/Generated/MyProtocol/InTS/Browser) ✅ all to src, images also to assets
    [\.(jpg|png|gif)$](/D:/Projects/web/assets/images/) [](/D:/Projects/web/src/protocol/)
	- 🌀[demo.ts](/D:/Generated/MyProtocol/InTS/Browser/demo.ts)
```

`Browser` の各ファイルは `src/protocol` に置かれ、相対パスを保持します。画像は両方のルートと一致し、両方の場所に置かれます。`demo.ts` の行には何もないので、AdHocAgent はそのファイルをホストと一緒にデプロイします：`D:\Projects\web\src\protocol\demo.ts`。

AdHocAgent は、フィルターを完全な絶対パスと比較します。このため、フィルターは末尾に固定するか、区切り文字の間のフォルダー名を探すようにします：

| フィルター          | 一致するもの                                                         |
|:----------------|:----------------------------------------------------------------|
| ✗ `^gen`        | なし：パスはドライブから始まる（`D:\Generated\...`）     |
| ✗ `/gen/`       | Windows ではなし：パスのフォルダーの間には `\` がある            |
| ✓ `\\gen\\`     | Windows で、`gen` フォルダーの下にある各ファイル                      |
| ✗ `\.TS$`       | `demo.ts` とは一致しない：比較では大文字と小文字を区別する                 |
| ✗ `\.[jt]s$`    | AdHocAgent がルートを誤って読み取る：`]` がフィルターを終わらせる     |
| ✓ `\.(js\|ts)$` | 各 `.js` ファイルと `.ts` ファイル                                       |

フィルターでは、空白を含めて、各文字が意味を持ちます。たとえば、`\. (jpg|png)$` はドットの後の空白を探すので、どの画像とも一致しません。

<a id="skipping-files-and-folders"></a>
#### ファイルとフォルダーをスキップする

行にある `⛔`、または空のルート `[]()` は、項目をデプロイから除外します。フォルダーの場合、これはその中のすべての項目に、項目自身のルートと継承したルートを含めて適用されます：

```markdown
  - 📁[Browser](/D:/Generated/MyProtocol/InTS/Browser) [](/D:/Projects/web/src/protocol/)
	- 🌀[demo.ts](/D:/Generated/MyProtocol/InTS/Browser/demo.ts) ⛔ we wrote our own entry point
- 📁[InJAVA](/D:/Generated/MyProtocol/InJAVA) [](/D:/Projects/all-java/)
	- 📁[Device](/D:/Generated/MyProtocol/InJAVA/Device) ⛔
```

`⛔` がない場合、`InJAVA` にあるルートは、各 Java ホストを `D:\Projects\all-java\<host>` にデプロイします。`Device` にある `⛔` は、そのホストを除外します。このため、生成されたファイルのクイックスタートは、使わない各ホストに `⛔` を付けるよう指示しています。

<a id="a-destination-folder-belongs-to-the-generator"></a>
#### デプロイ先フォルダーはジェネレーターのもの

> [!CAUTION]
> **自分のファイルがあるフォルダーへルーティングしないでください。デプロイが書き込む各フォルダーは、ジェネレーターの領域です。** その中にあって、このデプロイが書き込まないファイルは**孤立ファイル**です。AdHocAgent は、孤立ファイルのバックアップコピーを作り、次にそれを**削除**します。これは、各デプロイ先ファイルのフォルダーと、その下の各フォルダーに適用されます。唯一の例外は、名前がドットで始まるフォルダー（`.git`、`.idea`、`.vs`）です。AdHocAgent はその中を決して見ません。AdHocAgent は、削除の後に空になったフォルダーを削除します。
>
> このため、デプロイ先は、生成されたコードだけを置くフォルダーである必要があります。プロジェクトのルート、`src`、自分のファイルがあるフォルダーは決して使わないでください。これは、ルーティングする 1 つのファイルのフォルダーにも適用されます。`demo.cs` を自分の `src` フォルダーにルーティングすると、`src` 全体がジェネレーターの領域になります。「Deploy now?」の質問の前に、AdHocAgent は孤立ファイルを ORPHANED の下に列挙します。答える前に、そのリストを読みます。

安全なレイアウトでは、独立した `protocol` フォルダーが自分のコードの隣にあります：

```text
MyProject/
├─ MyProject.csproj   自分のもの、領域の外
├─ src/               自分のコード
└─ protocol/          ホストフォルダーをここにルーティングする：生成された内容だけ
   ├─ gen/            デプロイのたびに書き直される。中の古いファイルは削除される
   └─ lib/            ランタイムライブラリ
```

ホストフォルダーは `.../MyProject/protocol/` にルーティングします。`.../MyProject/` や `.../MyProject/src/` にはルーティングしません。`protocol/gen`、`protocol/lib`、`src` を、ビルドのソースフォルダーに追加します。AdHocAgent 自体のリポジトリもこのレイアウトを使っています。生成されたコードは `protocol/gen` と `protocol/lib` にあり、プロジェクトファイルはルートにあります。

`gen` ではなく、ホストフォルダー自体をルーティングします。ホストフォルダーには `gen` と `lib` があるので、`.../protocol/gen/` へのルートは、`.../protocol/gen/gen/` と `.../protocol/gen/lib/` に書き込みます。

<a id="processing-steps-before-deployment"></a>
### デプロイ前の処理ステップ

**処理ステップ**は、自分のツールの 1 つ、または自分のコードの一部を、受信したファイルに対して実行します。処理ステップは、フォーマットの後、AdHocAgent がファイルをコピーする前に実行されます。フォーマット自体はステップではありません。AdHocAgent は、自身の設定にあるフォーマッターを実行します（[生成されたコードのフォーマット](#formatting-the-generated-code)）。

ステップは **1 つのフェンスブロック**です。その 1 行目は、何をどのファイルに対して実行するかを示します：

````markdown
```shell InTS/**/*.ts
prettier --check FILES
```

```csharp InCS/**/*.cs
text.Replace("\t", "    ")
```
````

| フェンスの後 | 実行されるもの |
|:----------------|:--------------------------------------------------------------------------------------------------------------------|
| `shell` | ブロックを、システムのシェルのスクリプトとして実行（Windows では cmd、その他のシステムでは sh） |
| `cmd`, `sh`, `bash`, `pwsh`, `powershell` | ブロックを、そのシェルのスクリプトとして実行 |
| `csharp` | ブロックを C# として実行（[C# の処理ステップ](#c-processing-steps)） |
| `shell-off`, `csharp-off`, ... | 何も実行しない：ステップはオフ |

2 番目の語は、ステップが処理するファイルの**マスク**です：

| マスク | 選択するもの |
|:----------------------------|:------------------------------------------------------------------------------------------------|
| `InCS/**/*.cs` | 受信フォルダー内のパス。フォルダーの間は `/` です。`**` は任意のフォルダーです。`*` と `?` は 1 つの名前の中のワイルドカードです。 |
| `**/*.{java,cs}` | `{a,b}`：2 つのうちの 1 つ |
| `InTS/Browser/gen/*` | 1 つのフォルダーのファイル |
| `re:\.(java\|cs)$` | `re:` と、ファイルのフルパスに対する正規表現（ルートフィルターと同じ） |

- ステップには、マスクが必要です。マスクのない ` ```csharp ` ブロックは例であり、実行されません。
- AdHocAgent は指示ファイルを Markdown として読みます。このため、**別のブロックの中**のブロックはテキストです。例は 4 つのバッククォートのブロック ` ````text ` に書きます。その中のステップは実行されません。
- ステップはファイル内の順序で実行されます。シェルのステップと C# のステップは混在します。各ステップは、そのマスクが選択するファイルに対して実行されます。
- ステップは**受信フォルダー内でファイルをその場で**変更し、AdHocAgent は変更されたファイルをデプロイします。
- ステップが受け取るのはテキストファイルだけです。AdHocAgent は、ネイティブコードのライブラリ、`.wasm` ファイル、`.md` ファイルをステップに渡すことはありません。

<a id="shell-processing-steps"></a>
#### シェルの処理ステップ

シェルのブロックはスクリプトです。各行に 1 つのコマンドがあり、シェル自体と同じように `|`、`&&`、シェルの変数を使えます。スクリプトの作業ディレクトリは受信フォルダーです。このため、`InCS/Server` はそのホストのフォルダーです。

| ブロック内 | 置き換え後 | 実行 |
|:-------------|:--------------------------------------------------------------------------------------------------------|:--------------------------------------|
| `FILES` | 選択されたファイル（1 つのコマンドラインに収まる数まで）。スペースを含むパスは引用符で囲まれます。 | 1 回。その後、残りのファイルに対して再度実行 |
| `FILE_PATH` | 選択された 1 つのファイル | ファイルごとに 1 回 |
| どちらもない | | 1 回 |
| `RECEIVED` | 受信フォルダー | |

````markdown
```pwsh InTS/**/*.ts
npx eslint --fix FILES
Get-ChildItem RECEIVED -Recurse -Filter *.map | Remove-Item
```
````

- `sh` または `bash` のスクリプトは、最初に失敗したコマンドで停止します（`set -e`）。`pwsh` のスクリプトも同じです。PowerShell 7.3 以降では、`pwsh` のスクリプトは、エラーコードで終了したプログラムでも停止します。
- `cmd` のスクリプトは、cmd と同じように、失敗の後も続行します。その終了コードは、最後のコマンドの終了コードです。
- スクリプトが終了コード 0 で終了した場合、ステップは成功です。AdHocAgent は、スクリプトのエラー出力を警告として表示します。
- それ以外の終了コードは失敗です。AdHocAgent はスクリプトとその出力を表示し、「Go on with the deployment? Enter N to stop, anything else to go on:」と尋ねます。`N` はデプロイを停止します（コード -1）。
- シェルがインストールされていない場合、デプロイは「Cannot start ...」で停止します（コード -1）。Windows では、`bash` には `PATH` 上の Git Bash または WSL が必要です。`pwsh` には PowerShell 7 が必要です。
- `FILES` は、コマンドラインを cmd の制限（8191 文字）より短く保ちます。このため、ファイルが多い場合、コマンドは複数回実行されます。
- 可能な場合は、`FILE_PATH` ではなく `FILES` を使います。`FILES` では、プログラムは多くのファイルに対して 1 回起動します。`FILE_PATH` では、ファイルごとに 1 回起動します。

<a id="c-processing-steps"></a>
#### C# の処理ステップ

` ```csharp ` ブロックには、任意のソースから貼り付けられる C# コードを書きます。AdHocAgent はこのコードを **C# スクリプト**として実行します。C# スクリプトでは次の名前を使えます：

| 名前 | 保持するもの |
|:-----------|:----------------------------------------------------------------------------------------------------------|
| `text` | ファイルのテキスト。これを設定すると、AdHocAgent はファイルを書き込み、そのエンコーディング、バイトオーダーマーク、改行を保持します。 |
| `path` | ファイルのフルパス |
| `relative` | 受信フォルダー内のパス：`InCS/Server/gen/Pack.cs` |
| `language` | `In` を除いた言語フォルダー（小文字）：`cs`、`java`、`ts`、`rs`、`go`、`py`、`swift`、`dart`、`cpp`、`c` |
| `host` | ホストフォルダー：`Server` |
| `received` | 受信フォルダー |
| `files` | ステップが選択するすべてのファイル。各ファイルは `path`、`relative`、`language`、`host`、`text` を持ちます。ファイルの `text` を設定すると、AdHocAgent はそのファイルを書き込みます。 |

コードの形によって、実行のしかたが決まります：

| 貼り付けるもの | 実行 |
|:------------------------------------------------|:--------------------------------------------------------------------------------|
| 式、`text.Replace("\t", "    ")` | ファイルごと。その値が新しいテキストです。 |
| ステートメント、`if( host == "Server" ) text = ...` | ファイルごと。コードが `text` を設定した場合、AdHocAgent はファイルを書き込みます。 |
| `files` を指定するコード | 1 回、選択されたすべてのファイルに対して |
| `static void Main(string[] args)` を持つクラス `Program` | ファイルごと。AdHocAgent は、ファイルのパスを `args[0]` に入れて `Main` を呼び出します。<br>以前のバージョンの AdHocAgent は、C# のステップをこの形で書いていました。AdHocAgent は、このようなコードの先頭にある引用符内の行を無視します。 |

````markdown
```csharp InCS/**/gen/*.cs
text = "// Generated: do not edit" + Environment.NewLine + text;
```

```csharp InTS/**/*.ts
File.WriteAllLines(Path.Combine(received, "InTS", "files.txt"), files.Select(f => f.relative));
```
````

- `System`、`System.IO`、`System.Linq`、`System.Text`、`System.Text.RegularExpressions`、`System.Collections.Generic`、`System.Threading.Tasks` には `using` が不要です。スクリプトは .NET のすべてのアセンブリへの参照を持ちます。
- 自分のライブラリには、`#r "lib/My.dll"` と書きます。パスは、指示ファイルのフォルダーからの相対パス、またはフルパスです。
- nuget.org のパッケージには、バージョン付きで `#r "nuget: Humanizer, 2.14.1"` と書きます。AdHocAgent はパッケージを 1 回ダウンロードします。スクリプトは、パッケージ内の最新の .NET 向けのライブラリへの参照を受け取ります。
- AdHocAgent は、パッケージが依存するパッケージを取得しません。それぞれに専用の `#r` を書きます。
- `#r` の行は、ブロックの最初に置きます。
- コンパイルエラーは、AdHocAgent が何かを変更する前に、デプロイを停止します（コード 1）。AdHocAgent は、各エラーを指示ファイル内のその位置で示します：`MyProtocol.md:214:17: CS1002 ; expected`。
- 例外は、デプロイを停止します（コード 1）。AdHocAgent は、ステップが処理していたファイルと、例外が発生した指示ファイルの行を示します。
- AdHocAgent はステップを 1 回コンパイルします。以降のデプロイでは、コードが変わるまで、AdHocAgent のキャッシュからステップを取得します。

<a id="the-default-steps-of-a-generated-instructions-file"></a>
#### 生成された指示ファイルの既定のステップ

生成された指示ファイルには、ステップがありません。region マーカーの前のインデントの削除を含め、AdHocAgent 自身がフォーマットを行います。

<a id="instructions-of-an-earlier-adhocagent"></a>
#### 以前の AdHocAgent の指示

以前のバージョンの AdHocAgent は、ステップを 2 つのブロックで書いていました：正規表現を持つ ` ```regexp ` と、その後の ` ```shell ` または ` ```csharp ` です。フックは、リンク `[before deployment](command)` として書いていました。このバージョンによる最初のデプロイは、これらを 1 回だけ 1 つのブロックの形に変更し、以前のファイルをその隣に保持します（`MyProtocol.1.md`）：

| 以前 | 変更後 |
|:-------------------------------------------------|:------------------------------------------------------------------------|
| ` ```regexp ` + ` ```shell ` | ` ```shell re:<the expression> `、コマンドは 1 行、`/InCS/...` は `InCS/...` |
| ` ```regexp ` + ` ```csharp ` | ` ```csharp re:<the expression> `、コードは変更なし |
| ` ```regexp-off ` + ブロック | ` ```shell-off re:... `、` ```csharp-off re:... ` |
| `[before deployment](cmd)`、`[after deployment](cmd)` | コマンドを持つ ` ```before ` ブロックと ` ```after ` ブロック |
| フォーマッターのステップ、region マーカーのステップ、フォーマッターのセクション | 削除。AdHocAgent がこの作業を行うため（[生成されたコードのフォーマット](#formatting-the-generated-code)） |

<a id="lifecycle-hooks"></a>
### ライフサイクルフック

**ライフサイクルフック**は、各デプロイで、その前または後に 1 回実行される ` ```before ` ブロックまたは ` ```after ` ブロックです。ブロックは、システムのシェルのスクリプト、またはその語の後に指定したシェルのスクリプトです：

````markdown
```before
dotnet format "InCS/Server"
```

```after pwsh
dotnet build "D:/MyProject/MyProject.csproj"
if( $LASTEXITCODE -eq 0 ) { dotnet test "D:/MyProject/Tests" }
```
````

- フックは、シェルのステップと同じように実行されます：受信フォルダー内で、`RECEIVED` を置き換えて実行されます。AdHocAgent は、フックの失敗をシェルのステップの失敗として処理します。
- 別のブロックの中（たとえば ` ````text ` ブロックの中）のフックは実行されません。

フックが実行されるタイミング：

| フック | 実行 |
|:-------------|:---------------------------------------------------------------------------------------------------------------------------|
| ` ```before ` | AdHocAgent がリストを更新した後、フォーマットと処理ステップの前 |
| ` ```after ` | 最後：バックアップ、孤立ファイルの削除、デプロイ先へのコピーの後。<br>デプロイされたファイルが見えるので、ビルドやテストの実行に適した場所です。 |

<a id="one-deployment-run-step-by-step"></a>
### 1 回のデプロイ実行の流れ

![1 回のデプロイ実行のタイムラインです。ステップは次のとおりです：受信フォルダーをスキャンし、リストと比較し、デプロイ先を計画し、孤立ファイルを見つけます。ファイルが変わった場合、または孤立ファイルがある場合は、「Deploy now」のプロンプトが表示されます。次に、AdHocAgent はリストを更新して番号付きのコピーを保持し、ルートがない場合は停止します。次に、デプロイ前のフックが実行され、処理ステップが受信フォルダー内で実行されます。次に、AdHocAgent は各ファイルを一時ファイルにマージし（孤立したコードのプロンプトを伴います）、各ファイルのレポートを表示します。次に、記述のコピー、バックアップして削除した孤立ファイル、復元スクリプトを持つバックアップフォルダーを作成します。次に、ファイルをデプロイ先にコピーします。最後に、デプロイ後のフックが実行され、デプロイされたファイルを参照します。角括弧は、バックアップのステップまでデプロイ先が変更されないことを示します。](docs/img/dev-25-deploy-sequence.ja-JP.svg)

1. 受信フォルダーを**スキャン**します。AdHocAgent は、受信フォルダー直下にある、ドットで始まる名前をスキップします。
2. 指示ファイルの各行を、受信したフォルダーまたはファイルと**照合**します。AdHocAgent は、リンクのうち言語フォルダーから始まる部分を使います。
   - 行が、もう存在しないフォルダーまたはファイルを指定していることがあります。この行にルート、`⛔`、またはメモがある場合、その行は REMOVED です。
   - このような行に何もない場合、AdHocAgent はその行を削除し、報告しません。
   - 行のない受信ホストフォルダーは NEW です。
3. ルートから、各ファイルのデプロイ先を**計画**します。**孤立ファイル**を集めます：デプロイ先フォルダー内のファイルのうち、計画が書き込まないファイルです。
4. **確認。** NEW の行、REMOVED の行、または孤立ファイルがある場合、AdHocAgent は何かを書き込む前にそれらを報告します：
   - 各 NEW ファイルと、継承されたルートがそれを書き込むパス（または「no rule matches it - it will NOT be deployed anywhere」）
   - 各 REMOVED の行と、その行が持っていた項目
   - 各 ORPHANED ファイル
   - UNCHANGED の行の数
   - リストのコピーとバックアップの保存先

   リストに少なくとも 1 つのルートがある場合、AdHocAgent は「Deploy now? (y = deploy now / n = update the list and stop, deploy later)」と尋ねます。AdHocAgent は 1 つのキーを読みます。入力がリダイレクトされている場合は 1 行を読みます。`n` の場合、AdHocAgent はリストを更新し、何もデプロイせず、何も削除せず、コード 0 で終了します。
5. リストが変わった場合は、リストを**更新**します。その前に、AdHocAgent は以前のファイルを `<stem>.<n>.md` にコピーします。
6. **どこにもルートがない場合：** 実行は「No received folder has a destination in ... yet」で終了します（コード 1）。
7. **` ```before ` フック**が実行されます。
8. **フォーマット**：`AdHocAgent.toml` のフォーマッターが受信フォルダーに対して実行されます。各フォーマッターは、その言語のファイルに対して実行されます（[生成されたコードのフォーマット](#formatting-the-generated-code)）。次に、**処理ステップ**が実行されます。
9. **マージ。** AdHocAgent は、計画した各ファイルを一時ファイルに準備します。ライブラリファイル（`lib`、`__` フォルダー）と `.md` ファイルは、変更せずにコピーします。その他の各ファイルは、デプロイ先にあるファイルとマージします（[スマートマージ](#smart-merge)）。孤立したコードのプロンプトは、このステップで表示されます。
10. 受信した各ファイルとその結果を**レポート**します。
11. **バックアップ。** AdHocAgent は次の操作を行います（[自動バックアップと復元](#automated-backups-and-restoration)）：
    - 指示ファイルの隣に、バックアップフォルダー `<received folder name>_<n>` を作成します。
    - `.description` フォルダーをバックアップフォルダーにコピーします。
    - 上書きする各デプロイ先ファイルを、バックアップフォルダーにコピーします。
    - 各孤立ファイルをバックアップフォルダーにコピーし、その孤立ファイルを削除します。
    - 復元スクリプトを書き込みます。
    - 削除の後に空になったフォルダーを削除します。
12. 一時ファイルをデプロイ先に**書き込み**ます。
13. **` ```after ` フック**が実行されます。フックは、デプロイされたファイルを参照します。AdHocAgent は、バックアップフォルダーとともに「✔ The code is deployed」をログに出力し、コード 0 で終了します。

ステップ 11 までは、デプロイ先は変更されません。実行は、プロンプトでの `n`、失敗したステップ、または拒否された孤立した region のために、ステップ 11 の前に停止することがあります。このような実行は、デプロイ先に何も書き込みません。ただし、停止の前に、AdHocAgent は指示ファイルを更新し、受信したファイルを処理し、` ```before ` フックを実行していることがあります。入力がリダイレクトされている場合、AdHocAgent は孤立したコードについて尋ねません：実行はその時点で停止し（コード -1）、自分のものを何も削除しません。

<a id="the-deployment-report"></a>
#### デプロイレポート

ステップ 10 は、受信したファイルのツリーを表示します。各ファイルについて結果を表示し、デプロイ先ごとに 1 行を使います：

| マーク | 意味 |
|:---------------------------------------------------|:-------------------------------------------------------------------------|
| `👉 <destination>` | 新しいファイル、または変更なしのコピー（`lib`、`__` フォルダー、`.md`） |
| `✅ <destination>` | そこにあったファイルとマージ済み |
| `✅⚠️ <destination>` | 孤立したコードの削除に同意した後にマージ済み |
| `✎ N edited block(s) kept` | マージされたファイルに追加：N 個の生成ブロックが自分の編集を持ち、AdHocAgent はそれらを保持しました。 |
| `, the generator has changed M: //todo 🔴` | 上記のマークの後に追加：それらのブロックのうち M 個に更新の注記が付きました。 |
| `⛔` | デプロイされない：スキップされた、またはそこへ向かうルートがない |
| `⛔ optional: deployed when the list has its line` | 行のないデモファイルまたはプロジェクトファイル |

<a id="smart-merge"></a>
### スマートマージ

**スマートマージ**は、生成されたファイルに書いた自分のコードを、デプロイからデプロイへと保持します。AdHocAgent は、生成されたファイルをデプロイ先のファイルの上にコピーしません。その代わりに、新しいバージョンをテンプレートとして使い、region ごとに、自分のコードを古いバージョンからテンプレートへ移します。生成されたファイル内の 2 つの要素が、これを可能にします：

- 挿入ポイント：自分のコードを保持します
- 生成ブロック：挿入ポイントの中でジェネレーターのコードを保持します

![デプロイの前と後の 1 つの挿入ポイントを、3 列で示します：受信したバージョン、変更前の自分のファイル、変更後の自分のファイルです。変更しなかった生成ブロックは、ジェネレーターの新しいバージョンに置き換わります。編集したブロックは残り、そのタグに鉛筆のマークが付き、ジェネレーターの新しいバージョンを持つ todo の注記が付きます。削除したブロックは、自分の最後のブロックの後に戻ります。ジェネレーターが削除したブロックで、自分のコードを持つものは、todo の注記の下にコメントとして残ります。ブロックの間にある自分の行は変わりません。下部では、ID が受信したファイルにもう存在しない region が、孤立したコードのプロンプトを発生させます。](docs/img/dev-25-smart-merge.ja-JP.svg)

<a id="injection-points"></a>
### 挿入ポイント

**挿入ポイント**は、生成されたファイルの region のうち、その内容が自分のものである region です。終了行にある一意の ID（**UID**）が、各挿入ポイントを識別します。

- C# では、region は `#region>` で始まり、`#endregion>` で終わります。
- Java と TypeScript では、region は `//#region >` で始まり、`//#endregion >` で終わります。
- `>` の前後のスペースは影響しません。

```csharp
#region> Actor

    //🌭<ƍǷŞŘ
    public static global::org.unirail.collections.Pool<Actor0> pool = new(4, () => new Actor0());
    //🌭/>
#endregion> Āÿÿ.Actor
```

```typescript
    public OnNewState( conn: Connection, state: ComplexQuery.State ): void
    {
//#region > Actor OnNewState
        // 自分のコードはここ、2 つの region 行の間に書く。どのデプロイの後も残る
//#endregion > ÿÿÿ.Actor.OnNewState
        this.state = state;
        this.epoch++;
    }
```

自分のコードは、2 つの region 行の**間**に書きます。生成されたファイルのそれ以外の場所にコードを書くと、次のデプロイがそれをジェネレーターのバージョンに置き換えます。たとえば、上記の `this.epoch++;` の後のコードや、region の外のコードです。その後、以前のファイルはバックアップフォルダーにしかありません。

- **UID** は、`#endregion>` の後のテキストです。`#region>` の後の名前は自分のためだけのもので、AdHocAgent はこれを無視します。UID は、番号テーブル内のエンティティの番号と、region の種類（`Actor`、`Actor.OnNewState`、...）から作られます。名前からは作られません（[番号テーブル](#numbers-tables)）：

  | 記述で変更すること | region 内の自分のコード |
  |:---------------------------------------|:-------------------------------------------------------------------------------|
  | pack、ホスト、または接続の名前を変更する | そのまま残る：UID は変わらない |
  | エンティティの番号を変更する | その region は新しい UID を受け取り、古い region は孤立する（[孤立したコードの保護](#orphaned-code-protection)） |
- AdHocAgent が探す**形**は、デプロイ先ファイルの拡張子によって決まります：`.java` と `.ts` のファイルでは `//#region`、その他のすべてのファイルでは `#region` です。`>` のない `#region Name` は通常の region で、挿入ポイントではありません。たとえば、デモのグループ化用の region です。
- **マージ**：自分のファイル内の region の内容は、新しいファイル内の同じ UID を持つ region に入ります。自分のファイルで空の region は、何も移しません。自分のファイルにない region は、ジェネレーターからだけ来ます。
- **場所**：`gen` のファイルとデモのファイルです。挿入ポイントは次のコードにあります：
  - 各 pack のコード（`<Pack> Code`、その受信イベントとシリアル化イベント）
  - 接続と Actor のコード（[Actor の種類と実行時の Actor](#actor-kinds-and-the-actor-at-runtime) に一覧があります）
  - カスタム変換ステージのコード（[変換チェーン](#transform-chains)）
- **ライブラリにはありません。** AdHocAgent は、ライブラリファイル、`__` フォルダーのファイル、`.md` ファイルを変更せずにコピーし、決してマージしません。ランタイムライブラリには同じ形の region があります（`lib/Network.cs` の `#region> TCP code`）。しかし、そこに書いたコードは次のデプロイが上書きします。以前のファイルは、バックアップフォルダーにだけ保存されます。

region 行の規則：

- **`#endregion>` の行とその UID を、編集、移動、コピーしないでください。** マージにとって、UID が変更された region は削除された region です。このため、自分のコードは孤立したコードのチェックを通ります（[孤立したコードの保護](#orphaned-code-protection)）。
- **1 つのファイルに同じ UID を持つ 2 つの region を置かないでください。コードが失われ、メッセージは表示されません。** AdHocAgent は、それらのうち最後の region の内容だけを移します。コピーした region が、この問題の原因になります。
- **AdHocAgent は、UID だけで region を見つけます。** 新しいエンティティは、削除されたエンティティの番号を受け取ることがあり、その region が同じファイル内にあることがあります。その場合、古いエンティティのために書いたコードが、新しいエンティティの region に現れます。

```csharp
// ✗ UID を手で編集した：マージはもう region を見つけられず、自分のコードは孤立したコードのチェックに回る
#endregion> Āÿÿ.Actor (pool size raised)

// ✗ コードを再利用するために region をコピーした：UID が Āÿÿ.Actor の region が 2 つある。最後の region の内容だけが残る
#region> Actor
    ...
#endregion> Āÿÿ.Actor
#region> Actor
    ...
#endregion> Āÿÿ.Actor

// ✓ region 行はジェネレーターが書いたとおり。自分のメモとコードはその中に書く
#region> Actor
    // ピーク負荷に合わせてプールサイズを増やした
    ...
#endregion> Āÿÿ.Actor
```

<a id="generated-blocks-inside-injection-points"></a>
#### 挿入ポイント内の生成ブロック

挿入ポイントの中で、`//🌭<` の行と `//🌭/>` の行の間のコードは**生成ブロック**です。自分のものである場所に、自分の代わりにジェネレーターがこのコードを書きます。たとえば、上記の Actor のプールや、受信した pack を自分のハンドラーに知らせる呼び出しです。

- 受信したファイルでは、開始タグは `//🌭<` だけです。
- AdHocAgent がファイルを自分のプロジェクトに書き込むとき、`<` の後に 4 文字を追加します：ジェネレーターによるブロックのバージョンの**フィンガープリント**です。空白はフィンガープリントを変えません。
- ブロックが自分の編集を持つ場合、フィンガープリントの後に `✎` が続きます。
- `//` の後の記号（`🌭`）は、その region 内でブロックを識別します。

```text
受信時：              //🌭<
自分のプロジェクト：  //🌭<ƍǷŞŘ       ジェネレーターのコード、変更なし
自分の編集後：        //🌭<ƍǷŞŘ✎      次のデプロイが書き込む：ブロックは自分の編集を持つ
```

次のデプロイでは、フィンガープリントが、自分の編集とジェネレーターのコードの違いを示します：

| ブロックに対して行うこと | 次のデプロイが行うこと |
|:------------------------------------------|:---------------------------------------------------------------------------------------------------|
| 変更しない | ジェネレーターの現在のバージョンに置き換える |
| フォーマットし直す（インデント、改行） | 同じ：空白は編集ではない |
| 編集する：変更する、またはコメントにする | 残したとおりに保持し、そのタグに `✎` を付けます。ジェネレーターのバージョンが変わった場合は、更新の注記を追加します。 |
| その前、後、または周囲にコードを書く | 自分のコードを変更しない |
| 削除する | 自分が残した最後のブロックの後に、ジェネレーターのバージョンを戻す |
| ブロックの順序を変更する | 自分の順序を保持します。ジェネレーターの新しいブロックは、自分の最後のブロックの後に置かれます。 |

タグを変更しないでください：フィンガープリントと `✎` が、どのコードが自分のものかを次のデプロイに伝えます。以前のバージョンの AdHocAgent は、タグにフィンガープリントのないブロックを書いていました。このようなブロックは、コメントにした場合、またはタグの前に `//` を置いた場合にだけ、自分のものです。それ以外の場合は、ジェネレーターのバージョンがそれを置き換えます。

<a id="update-notes-of-smart-merge"></a>
#### スマートマージの更新の注記

ジェネレーターが、自分の編集を持つブロックを変更した場合、デプロイは自分のバージョンを保持し、ジェネレーターのバージョンをその下に `//todo 🔴` の行として書きます。ブロックのタグは新しいフィンガープリントを受け取ります。このため、AdHocAgent は注記を 1 回だけ書きます：

```csharp
#region> Actor
    // ピーク負荷に合わせたサイズ
    //🌭<ŀƼǅŭ✎
    public static global::org.unirail.collections.Pool<Actor0> pool = new(64, () => new Actor0());
    //🌭/>
//todo 🔴 The generator has changed this block. Its version now:
//todo 🔴     public static global::org.unirail.collections.Pool<Actor0> pool = new(8, () => new Actor0());
#endregion> Āÿÿ.Actor
```

（`<` の後の 4 文字は、フィンガープリントの例です。自分のファイルでは、AdHocAgent が計算した値になります。）

1. 注記を読みます。
2. 必要に応じて、自分のコードを変更します。
3. 注記を削除します。

注記を削除しない場合、次のデプロイがそれを削除します。

ジェネレーターが、自分の編集を持つブロックを削除した場合、自分のコードはコメントとしてその場所に、注記の下に残ります：

```csharp
//todo 🔴 The generator has dropped this block. What it held here:
    // public static global::org.unirail.collections.Pool<Actor0> pool = new(64, () => new Actor0());
```

自分の編集のない削除されたブロックは、注記なしで消えます。各ファイルについて、レポートは、AdHocAgent が保持した編集済みブロックの数と、それらのうち注記が付いたブロックの数を示します：`✎ 1 edited block(s) kept, the generator has changed 1: //todo 🔴`。

<a id="orphaned-code-protection"></a>
#### 孤立したコードの保護

挿入ポイントは、生成されたコードからなくなることがあります。考えられる原因：

- 挿入ポイントの Actor、pack、または状態が削除された。
- エンティティが別の番号を受け取った。
- 誰かがその UID を編集した。

新しいファイルにない、自分のファイルの各 region について、AdHocAgent は編集されていない生成ブロックを削除します。次に、残りの内容を調べます：

- **何もない**：region は空だったか、ジェネレーターのコードだけを持っていました。AdHocAgent は region を削除し、それを知らせません。
- **自分のコード**、または編集したブロック：デプロイは一時停止し、AdHocAgent は孤立した各 region をその UID とともに表示します。AdHocAgent は、古いファイルのバックアップコピーを作成することを伝え、「Remove it and go on? (y/N)」と尋ねます。
  - `Y` は、そのコードなしでファイルをマージし、レポートでファイルに `✅⚠️` のマークを付けます。以前のファイルは、バックアップフォルダーにあります。
  - その他のキーは、「The deployment is stopped: nothing is changed.」でデプロイ全体を停止します（コード -1）。その時点で、AdHocAgent はデプロイ先に書き込んでおらず、バックアップコピーを作成しておらず、ファイルを削除していません。

同意する前に、保持したいコードを新しい region にコピーします。番号が新しくなったホストでは、その新しい番号の region を使います。AdHocAgent は、回答を 1 回のキー入力として読みます。入力がリダイレクトされている場合、AdHocAgent は尋ねません：デプロイはすぐに停止し、何も書き込みません（[入力がリダイレクトされた場合の AdHocAgent のプロンプト](#prompts-of-adhocagent-with-redirected-input)）。

たとえば、記述で pack `Ping` を新しい pack `Heartbeat` に置き換えたとします。`Ping` の region には、自分のハンドラーのコードがありました。次のデプロイはその region を表示し、「Remove it and go on? (y/N)」と尋ねます：

- コードが不要な場合は、`Y` を押します。
- コードが `Heartbeat` で必要な場合は、`Y` を押します。次に、最新のバックアップフォルダーにあるファイルのコピーを開きます（[自動バックアップと復元](#automated-backups-and-restoration)）。デプロイされたファイルの `Heartbeat` の region に、そのコードを貼り付けます。
- 確信がない場合は、`N` を押します。AdHocAgent は何も変更しません。何をすべきかわかったら、再度デプロイします。

<a id="automated-backups-and-restoration"></a>
### 自動バックアップと復元

続行される各デプロイは、最初にバックアップを作成します。**バックアップフォルダー**は、指示ファイルの隣にある `<received folder name>_<n>` です。その番号は、既にある最大の番号に 1 を足したものです：`MyProtocol_1`、`MyProtocol_2`、... バックアップフォルダーには次のものがあります：

| バックアップフォルダー内 | 内容 |
|:-------------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `.description/` | デプロイされたコードの生成元である記述：記述ファイルと、それとともにコンパイルされた各ファイル（AdHocAgent がアップロードしたとおり）。<br>[プロトコルの進化](#evolving-a-protocol)は、自分の記述をこのコピーと比較します。<br>復元スクリプトは、これを書き戻しません。 |
| 上書きされたファイル | デプロイが置き換えた各デプロイ先ファイル。ドライブを除いたパスの下に保存されます。たとえば、AdHocAgent は `D:\Projects\server\protocol\gen\X.cs` を `Projects\server\protocol\gen\X.cs` として保存します。<br>2 つのファイルが同じ名前になる場合は、拡張子の前に ` (1)`、` (2)` が付きます。 |
| 孤立ファイル | 各孤立ファイル。AdHocAgent が削除する前に、同じ方法で保存されたもの |
| `restore.bat`、`restore.ps1`、`restore.sh` | デプロイを取り消すスクリプト |

指示ファイルの隣には、そのコピー `<stem>.<n>.md` もあります。リストの再構築ごとに 1 つです。

復元スクリプトは、次のステップを行います：

1. 最初に自身のフォルダーに移動します。このため、任意のフォルダーから起動できます。
2. 存在しないフォルダーを作成します。
3. 保存された各ファイルを元の場所にコピーし戻します：上書きされたファイルと、削除された孤立ファイルです。
4. デプロイが追加したファイルを一覧表示し、`Delete added files? [A]ll / [N]one / [S]elect per-file (default N)` と尋ねます。

`A` と答えた場合、または `S` で各ファイルを選択した場合にだけ、プロジェクトはデプロイ前の正確な状態に戻ります。

AdHocAgent はバックアップフォルダーを決して削除しません。このため、その数は増えていきます。古いものは自分で削除します。ただし、最新のものは残します。影響レポートが、その中で以前の記述を探すためです。

<a id="how-to-restore-a-deployment"></a>
#### デプロイを復元する方法

1. 最新のバックアップフォルダー（たとえば `MyProtocol_5`）を開きます。
2. システムに合ったスクリプトを実行します：
	- Windows：`restore.bat` をダブルクリックするか、PowerShell で `restore.ps1` を実行します。
	- Linux、macOS、WSL：
	  
	  ```shell
	  chmod +x restore.sh
	  ./restore.sh
	  ```

3. 追加されたファイルについての質問に答えます。

<a id="pitfalls-of-deployment"></a>
### デプロイの落とし穴

各ケースは、問題と正しいテキストを示します。例では、この章のパスを使います：受信フォルダーは `D:\Generated\MyProtocol`、自分のプロジェクトは `D:\Projects\server` です。

<a id="routes"></a>
#### ルート

**✗ プロジェクトのルートフォルダーまたは `src` へのルート。** このデプロイがデプロイ先フォルダー内のファイルを書き込まない場合、AdHocAgent はそのファイルのバックアップコピーを作成し、ファイルを**削除**します。

```markdown
- 📁[Server](/D:/Generated/MyProtocol/InCS/Server) [](/D:/Projects/server/src/)
```

自分の `src\Program.cs` と `src\Settings.cs` は生成されたものではありません。このため、AdHocAgent はそれらを ORPHANED の下に一覧表示し、削除します。自分のファイルがあるフォルダーに 1 つのファイルをルーティングした場合も同じことが起こります：`＃[demo.cs](...) [](/D:/Projects/server/src/)` は、`src` 全体をジェネレーターの領域にします。

**✓ 生成されたコードだけを持つフォルダーにルーティングします：**

```markdown
- 📁[Server](/D:/Generated/MyProtocol/InCS/Server) [](/D:/Projects/server/protocol/)
```

ジェネレーターのものは `protocol\gen` と `protocol\lib` だけで、デプロイは `src` を変更しません。「Deploy now?」に答える前に、ORPHANED のリストを読みます：そこには、AdHocAgent が削除する各ファイルが示されています。

---

**✗ `gen` へのルート。** ホストフォルダーは `gen` と `lib` を持ち、ホストフォルダーの内容がデプロイ先に入ります：

```markdown
- 📁[Server](/D:/Generated/MyProtocol/InCS/Server) [](/D:/Projects/server/protocol/gen/)
```

ファイルは `protocol\gen\gen\...` と `protocol\gen\lib\...` に入ります。**✓** ホストフォルダーを `/D:/Projects/server/protocol/` にルーティングします。

---

**✗ デモを別の場所に移すための、デモの行のルート。** ルートは加算されます。このため、デモの行のルートは、そのホストのルートを置き換えません：

```markdown
- 📁[Server](/D:/Generated/MyProtocol/InCS/Server) [](/D:/Projects/server/protocol/)
	- ＃[demo.cs](/D:/Generated/MyProtocol/InCS/Server/demo.cs) [](/D:/Scratch/skeleton/)
```

`demo.cs` は、`D:\Scratch\skeleton` **と** `D:\Projects\server\protocol` の両方に入ります。**✓** 両方のコピーを想定します。デモを `protocol` に入れないようにするには、デモに行を与えないでください：AdHocAgent は、行のないデモをデプロイしません。

---

**✗ `)` を含むデプロイ先。** `)` がリンクを終わらせます：

```markdown
- 📁[Server](/D:/Generated/MyProtocol/InCS/Server) [](</C:/Program Files (x86)/server/protocol/>)
```

AdHocAgent はルートを `C:/Program Files (x86` として読み、残りのテキストは失われます。**✓** `)` を含まないフォルダーを選択します。

<a id="the-list-of-received-files"></a>
#### 受信したファイルのリスト

**✗ メモ内の `[`。** 行は `[` で終わります。このため、AdHocAgent はその後のルートを読みません。AdHocAgent がリストを再構築するとき、その位置で行を切ります：

```markdown
- 📁[Server](/D:/Generated/MyProtocol/InCS/Server) the [prod] build [](/D:/Projects/server/protocol/)
```

**✓** `- 📁[Server](/D:/Generated/MyProtocol/InCS/Server) the prod build [](/D:/Projects/server/protocol/)`

---

**✗ リストの 2 つの行の間にある自分のテキスト。** AdHocAgent はリスト全体を書き直します。次の再構築の後、この行は失われます：

```markdown
- 📁[InCS](/D:/Generated/MyProtocol/InCS)
  the Server is deployed by CI, do not route it here
	- 📁[Server](/D:/Generated/MyProtocol/InCS/Server) ⛔
```

**✓** 行のメモとして書きます：`- 📁[Server](/D:/Generated/MyProtocol/InCS/Server) ⛔ deployed by CI`。リストの上または下に書くこともできます。

---

**✗ 言語フォルダーより上にある言語フォルダーの名前。** 言語フォルダーとは、パスの中で `InCS`、`InJAVA`、`InTS`、`InPy` のような名前を持つ最初のフォルダーです。出力フォルダー `D:\InCS\` は、このような名前をパスの高すぎる位置に置きます。記述ファイル `InCS.cs` も同じです。その名前が受信フォルダーの名前になるためです：

```text
D:\InCS\MyProtocol\InCS\Server      識別情報は最初の InCS から読み取られる：MyProtocol/InCS/Server
```

受信したファイルと一致する行がなく、毎回の実行で各行が NEW と REMOVED として報告されます。**✓** フォルダーまたは記述ファイルの名前を変更します：`D:\Generated\MyProtocol\InCS\Server`。

<a id="steps-and-hooks"></a>
#### ステップとフック

**✗ 指示ファイルの最上位にあるステップの例。** 最上位では、1 行目がステップであるブロックは常に実行されます。ファイル内の位置とその上の見出しは影響しません。自分のこのメモは**実行されます**：

````markdown
How we format C#:

```shell InCS/**/*.cs
dotnet format whitespace --include FILES
```
````

**✓** 例は、4 つのバッククォートのブロック ` ````text ` に入れます。別のブロックの中のブロックは、ただのテキストです。

---

**✗ ファイルごとにプログラムを実行するシェルのステップ。** `FILE_PATH` は、ファイルごとに 1 回プログラムを起動します。100 個のファイルでは 100 回起動します。**✓** `FILES` は、1 つのコマンドラインに収まる数のファイルを、1 回の起動でプログラムに渡します。

---

**✗ 失敗の後も続行する `cmd` のスクリプト。** cmd は、失敗した行の後でも各行を実行します。ステップは、最後の行の結果だけを報告します。**✓** 行の末尾に `|| exit /b 1` を付けます。または、最初の失敗で停止する `pwsh` または `sh` でステップを書きます。

---

**✗ シェルまたはツールがインストールされていないステップ。** このようなステップは、デプロイを停止します（コード -1）。たとえば、Git Bash または WSL のない Windows 上の `bash`、`PATH` 上にないプログラムです。**✓** シェルまたはツールをインストールするか、そのフルパスを引用符で囲んで指定します。`AdHocAgent.toml` 内のインストールされていないフォーマッターは、警告を発生させるだけです。

---

**✗ バージョンなしでパッケージを参照する C# のステップ。** AdHocAgent は `#r "nuget: Humanizer"` を拒否します。**✓** `#r "nuget: Humanizer, 2.14.1"`。ステップが依存する各パッケージに、それぞれ専用の `#r` を書きます。

---

**✗ ファイルを書き込み、さらに `text` も設定する C# のステップ。** 自分のコードがファイルを 1 回書き込み、その後 AdHocAgent が `text` でもう一度書き込みます。**✓** `text` を設定し、ファイルの書き込みは AdHocAgent に任せます：AdHocAgent はエンコーディングと改行を保持します。

<a id="your-code-in-generated-files"></a>
#### 生成されたファイル内の自分のコード

**✗ コピーした挿入ポイント。** 1 つのファイルに同じ UID を持つ 2 つの region がある場合、コードが失われ、メッセージは表示されません。AdHocAgent は、最後の region の内容だけを次のバージョンに移します。

```csharp
#region> Actor
    LoadSettings();
#endregion> Āÿÿ.Actor
...
#region> Actor                     // コードを再利用するためにここに貼り付けた
    LoadSettings();
    Warmup();
#endregion> Āÿÿ.Actor
```

次のデプロイの後、region は `LoadSettings(); Warmup();` を持ち、最初のコピーは失われます。**✓** region 行は決してコピーしないでください。共有するコードは自分のメソッドに置き、各 region からそのメソッドを呼び出します。

---

**✗ パイプライン内の孤立した region。** 自分のコードを持つ region は、その Actor、pack、または状態が削除されたとき、または新しい番号を受け取ったときになくなることがあります。その場合、AdHocAgent はどうするかを人に尋ねます。しかし、入力がリダイレクトされている場合（CI ジョブやスクリプト）、誰にも尋ねません。デプロイは停止し（コード -1）、何も書き込みません。**✓** そのデプロイを 1 回、対話型の実行として行います。コードを新しい region に移し、その後「Remove it and go on?」に `y` と答えます。

---

**✗ 既定の回答での復元。** `Delete added files? [A]ll / [N]one / [S]elect per-file (default N)` で Enter キーを押すと、デプロイが追加したファイルは残ります。その結果、プロジェクトは以前の状態に戻りません。**✓** 正確な以前の状態にするには、`A` と答えます。

---

<a id="roles-and-rights"></a>
## ロールと権限

*モデル：プロジェクト → ホスト → 接続 → Actor → 状態 → 分岐 → **pack**。ロールファミリーは、接続の一方の側で、誰が pack、Actor、または RPC メソッドを使えるかを示します。*

ロールは、*誰が* pack、Actor、または RPC メソッドを使えるかを示します。他の 2 つの制限は、この問いに答えません。ホストのコードには、そのホストが関与する部分だけが含まれます。状態は、pack を*いつ*送信できるかを示します（[Actor、状態、分岐](#actors-states-branches)）。しかし、異なる権限を持つ人が、1 種類のホストを使うことがあります。たとえば、スタッフ用の端末やモバイルアプリです。また、その権限は、接続が開いている間に変わることがあります。

**ロールファミリー**は、属性 `[Role]` を持つ列挙型で、そのメンバーがロールです。規則は、どのロールが pack、Actor、または RPC メソッドを使えるかを示します。生成されたコードは、pack を送信する前と、受信した pack を解析する前に、規則をチェックします。各チェックのコストは、AND 演算 1 回です。

全体の流れ：

1. 記述でロールを宣言します。次に、各ロールが何を使えるかを指定します：ロールに対して（`[Can<…>]`）、または pack に対して（`[Role(…)]`）。
2. 自分のコードで、ログインの後に接続のロールを設定します。ファミリー `Staff` の場合、これはフィールド `roles_Staff` です。
3. その後、生成されたコードは、ロールが許可しない pack を送信しません（`send` は false を返します）。このような pack が届いた場合、生成されたコードは接続をリセットします。

記述内の規則は既定値です。ホストは、そのコードの挿入ポイントで、各規則と拒否への反応を上書きできます（[ホストで規則を上書きする](#overriding-a-rule-on-a-host)）。

<a id="declaring-a-family-of-roles"></a>
### ロールファミリーを宣言する

```csharp
[Role] enum Staff
{
    [Can<@Catalog>]                     Viewer,
    [Can<(SetPrice, Catalog.Item)>]     Editor  = Viewer,
    [Can<Finance>]                      Auditor = Viewer - Editor,
    [Can<(Maintenance, Locked<@Shop>)>] Admin   = Editor + Auditor,
    [Can("👑")]                         Owner   = Admin,
                                        Writers = Editor | Admin,
}
```

AdHocAgent はメンバーの値の式をテキストとして読み取るので、式の C# の値には意味がありません。AdHocAgent は宣言の順に各ロールに専用のビットを割り当て、これらのビットを生成された列挙型に書き込みます。

| メンバー | 意味 |
|:--|:--|
| `Viewer` | 専用のビットを持つロール |
| `Editor = Viewer` | `Viewer` より上位のロール：`Viewer` が使えるものをすべて使えます |
| `Admin = Editor + Auditor` | 両方より上位 |
| `Auditor = Viewer - Editor` | `Viewer` より上位で、`Editor` と同時に付与しない |
| `Writers = Editor \| Admin` | ロールの名前付きセット（そのうちのいずれか 1 つ）。ビットを持たず、値はそのロールのマスクです。 |

- 上下関係は推移的です。上下関係に循環があると、実行が停止します。
- メンバーの式が `|` でロールを結合するだけの場合、そのメンバーは名前付きセットです。`|` を `+` または `-` と一緒に使うと、実行が停止します。
- ロールは、同じファミリーのロールに対してだけ、上位になること、または同時に付与しないことができます。
- そのロールの下位または上位のロールのいずれかと同時に付与しないロールは、実行を停止させます。
- 名前付きセットは独自の権限を持ちません。このため、名前付きセットに `[Can]` を付けると、実行が停止します。
- 1 つのファミリーが持てるロールは最大 64 個です（名前付きセットは数えません）。それより多いと実行が停止します：ファミリーを分割します。
- ファミリーは通常のフラグ列挙型でもあるので、フィールドの型にできます。たとえば、`Welcome` pack は、そのようなフィールドでピアにそのロールを伝えることができます。

上の `Staff` に次のメンバーを追加すると、実行が停止します：

```csharp
    Mixed = Editor | Admin + Viewer,          // ✗ `|` と `+` の混在：名前付きセットかロールのどちらかを書き、両方は書かない
    Lead  = Editor - Viewer,                  // ✗ Viewer と同時に付与しないが、Viewer は Editor を通じてその下位にある
    [Can<Finance>] Payers = Editor | Admin,   // ✗ 名前付きセットは権限を持たない：権限は Editor または Admin に与える
```

<a id="what-a-role-may-use-can"></a>
### ロールが使えるもの：`[Can]`

| メンバーに書くもの | 効果 |
|:--|:--|
| `[Can<PACKS>]` | ロールは Pack Set 式 `PACKS` の pack を使えます：pack、Pack Set、`@` 付きまたは `@` なしのスコープ、フィルターテンプレート、またはそれらのタプル（[Pack Set](#pack-sets)）。<br>`PACKS` 内の Actor インターフェイスは、その Actor を意味します。 |
| `[Can<X<…>>]` | ロールがほかの方法で持つ権限を取り除きます。継承した権限も取り除きます。 |
| `[Can("regex")]` | ドキュメントが正規表現に一致する各 pack を、ロールが使えます。たとえば、`👑` などのタグです。<br>AdHocAgent は、`[KeepDoc]` と同じ方法でドキュメントを読み取ります。 |
| `/// <see cref='Link.wipe'/>+` | ロールは RPC メソッド `wipe` を使えます。RPC メソッドは型ではないので、ドキュメントコメントで指定します。 |
| `/// <see cref='Link.wipe'/>-` | RPC メソッドを取り除きます。 |

メンバーの属性は、並んだ順に適用されます。たとえば、`[Can<X<@Shop>>, Can<(Item, Price)>]` は、まず `@Shop` のすべての pack を、継承した pack も含めて取り除きます。次に、`Item` と `Price` を戻します。その結果、ロールが保持する `@Shop` の pack は、この 2 つだけになります。

RPC メソッドは、メンバーのドキュメントコメント（属性の上）に書きます：

```csharp
[Role] enum Staff
{
    …
    /// <see cref='StaffLink.wipe'/>+
    [Can<(Maintenance, Locked<@Shop>)>] Admin = Editor + Auditor,
    …
}
```

<a id="rules-written-on-packs-pack-sets-actors-and-rpc-methods-role"></a>
### pack、Pack Set、Actor、RPC メソッドに書く規則：`[Role(…)]`

```csharp
[Role(Staff.Editor)]                class SetPrice { int sku; long cents; }
[Role(Staff.Admin | Staff.Auditor)] interface Finance : _<@Catalog.Cost> { }
[Role(Staff.Admin)]                 interface Maintenance : Actor { … }
[Role(Staff.Admin)]                 (L____________, Done) wipe(Wipe req);
[Role(Staff.Admin, Tier.Gold)]      class Margin { … }   // 2 つのファミリーのロール
```

- `[Role(…)]` 内のロールは、この属性を持つ項目を使えます。そのロールより上位の各ロールも使えます。
- ロールは `|` で結合します。`[Role(…)]` 内の `+` または `-` は、実行を停止させます。
- 名前付き Pack Set では、規則はセットの各 pack に適用されます。
- ロールはホストに属するので、接続に付けた `[Role]` は実行を停止させます。

<a id="who-carries-the-roles"></a>
### ロールを持つのはだれか

- ホストの中でファミリーを宣言すると、それはそのホストのロールファミリーになります。
- ほかの場所でファミリーを宣言した場合は、それを持つ各ホストのドキュメントコメントで、言語を指定するのと同じ方法でファミリーを指定します：

```csharp
/// <see cref='InTS'/>
/// <see cref='Staff'/>
struct Desk : Host { }
```

- 別のプロジェクトを拡張するプロジェクトでは、ホストはインポートしたファミリーを完全名で指定します：`/// <see cref='com.lib.Library.Staff'/>`。ホストモディファイアーも、同じ方法でインポートしたホストにファミリーを追加します（[インポートしたホストを変更する](#modifying-an-imported-host)）。
- 接続では、生成されたコードは、ホストがファミリーを持つ側の権限をチェックします。チェックするのは、その側が送信する pack と、その側が受信する pack です。両方のホストがファミリーを持つ場合（`Connects<Node, Node>`）、コードは両側を、それぞれその側のロールでチェックします。
- どのホストも持たないファミリーは何もチェックせず、AdHocAgent は警告を表示します。

<a id="how-the-rules-combine"></a>
### 規則の組み合わせ方

- pack の規則の出どころは 2 つです：ロールの `[Can]` と、pack の `[Role(…)]`。両方の出どころのロールは合算されます：これらのロールのいずれも pack を使えます。
- 規則が pack または Actor を指定していない場合、それはすべてに開放され、ジェネレーターはそのためのチェックを作りません。
- あるロールが pack を得た後で、すべてのロールがそれを失った場合、pack は規則の下に残り、だれも使えません。
- pack が取り除かれただけの場合（どのロールも得ていない pack の `X<…>`）、pack は開放されたままです。
- Actor に規則がある場合、その Actor の中の pack には、Actor の規則と pack の規則の両方が必要です。
- 2 つのファミリーが 1 つの接続で pack を制限する場合、pack には各ファミリーの規則が必要です。
- ファミリーの規則は、ホストがそのファミリーを持つ各接続に適用されます。その接続で両方向に流れる pack と、その接続の Actor に適用されます。

`Staff` ファミリーと上の規則では、次のようになります：

| pack | その規則 | 使えるロール |
|:--|:--|:--|
| `SetPrice` | pack の `[Role(Staff.Editor)]`。<br>`Editor` が `[Can]` に挙げている | `Editor`、および上下関係により `Admin`、`Owner` |
| `Catalog.Item` | `Viewer` は `@Catalog` を持ち、`Editor` がそれを挙げている | `Viewer`、`Editor`、およびそれらより上位のすべてのロール |
| `Ping`（どの規則も指定していない） | なし | だれでも：チェックは生成されない |
| `Ping`（`Viewer` に `[Can<X<Ping>>]` があり、どのロールにも与えられていない） | 取り除かれただけ | だれでも：開放されたまま |
| `Reindex`（`[Role(Staff.Editor)]`、Actor `Maintenance` の中で送信） | pack の規則と、Actor の `[Role(Staff.Admin)]` | `Admin`、`Owner`。<br>`Editor` は Actor の規則を満たさない |

<a id="roles-in-a-description-that-extends-another"></a>
### 別の記述を拡張する記述でのロール

ファミリーを編集するには、属性 `[Modify<Family>]` を付けた列挙型を使います。列挙型は `Modify<>` を拡張できないので、モディファイアーは属性です：

```csharp
/// <see cref='com.lib.Library.Staff.Owner'/>-
[Modify<Staff>] enum StaffEdit
{
                                                   Editor,
    [Can<Moderation>]                              Moderator = Editor,
    /// <see cref='com.lib.Library.Link.wipe'/>-
    [Can<X<SetPrice>>]                             Admin,
}

[Role(Staff.Auditor)] class MarginRule : Modify<Margin> { }
[Role]                class ItemFree   : Modify<Catalog.Item> { }
```

このレイヤーは、インポートした `Staff` に、行ごとに次の変更を加えます：

- `Editor`：既存のロールを指定するだけで、何も変更しません。
- `[Can<Moderation>]` 付きの `Moderator = Editor`：`Editor` より上位の新しいロールで、`Moderation` も使えます。
- `[Can<X<SetPrice>>]` と `<see cref='…Link.wipe'/>-` 付きの `Admin`：ロールは `SetPrice` を失います。`Editor` を通じて持つ `SetPrice` も失います。また、RPC メソッド `wipe` も失います。
- 列挙型の `<see cref='…Staff.Owner'/>-`：ロール `Owner` を取り除きます。
- `MarginRule`：`Margin` の完全な規則は、`Auditor` と、それより上位のロールになります。
- `ItemFree`：`Catalog.Item` はすべてに開放され、ジェネレーターはそのためのチェックを作りません。

| モディファイアー内のもの | 効果 |
|:--|:--|
| 対象のロールの名前を持ち、`= …` も `[Can]` もないメンバー | そのロールを参照し、何も変更しない |
| 新しい名前のメンバー | 専用のビットを持つ、対象の新しいロール |
| メンバーの `[Can<…>]` | 権限を追加します。<br>その中の `X<…>` は権限を取り除きます。継承した権限も取り除きます。 |
| 対象のロールの名前を持つメンバーの値の式 | このロールが上位となるロールを置き換える |
| モディファイアーの `<see cref='Staff.Owner'/>-` | ロールを取り除く |
| `[Role(…)] class M : Modify<Pack>` | pack の完全な規則。ロールと pack がそれまでに pack について述べたことを、すべて置き換えます。<br>引数のない `[Role]` は pack を開放します。 |

- モディファイアーの列挙型自体は、何も生成しません。
- pack モディファイアーの `[Role]` は、pack の規則だけを置き換えます。これは、対象の属性セットを置き換える属性の 1 つではありません。その結果、対象の変換チェーンは残ります。同様に、チェーンを置き換えるモディファイアーは規則を変更しません（[pack の Modify<>：属性を置き換える](#modify-for-packs-replacing-the-attributes)）。
- レイヤーは、最も下のレイヤーから上へ適用されます：別のプロジェクトを拡張するプロジェクトは、そのプロジェクトの後で編集を行うので、最上位のレイヤーが優先されます。
- pack に書いた規則が先に適用され、ロールのリストはその後に適用されます。
- 2 つのモディファイアーが 1 つのロールを編集するか、1 つの pack の規則を与え、どちらのプロジェクトももう一方をインポートしていない場合、実行が停止します（終了コード 2）：「Both '…' and '…' edit the role … of …, and neither project imports the other, so which one wins would be decided by composition order.」1 つのプロジェクト内に 1 つの pack の規則が 2 つある場合も、実行が停止します。

<a id="the-rights-matrix-in-the-numbers-tables"></a>
### 番号テーブルの権限マトリックス

AdHocAgent は、各ファミリーの権限を、番号テーブルの pack の下に書き込みます（[番号テーブル](#numbers-tables)）：

```
/** roles Staff                            Viewer  Editor  Auditor  Admin  Owner
    <see cref='Ban'/>                                ●                ●      ↑
    <see cref='Catalog.Item'/>               ●       ●        ↑       ↑      ↑
    <see cref='Margin'/>                                      ●       ↑      ↑
    <see cref='SetPrice'/>                           ●                ↑      ↑
    <see cref='StaffLink.Maintenance'/>                               ●      ↑
    <see cref='StaffLink.wipe'/>                                      ●      ↑
    Editor ⨯ Auditor
*/
```

| 記号 | 意味 |
|:--|:--|
| `●` | 記述がこの項目に対してこのロールを指定している |
| `↑` | ロールは上下関係によりこの権限を持つ |
| 空の行 | だれもこの項目を使えない |
| `A ⨯ B` | 同時に付与しないロール |
| セルの後の `✎` | モディファイアーがこの権限を編集した。<br>pack モディファイアーが与える行では、各セルにこの記号が付く |

- pack の行は Actor の行の前に来ます。RPC メソッドは、どちらの側が呼び出すかにかかわらず 1 行です。
- AdHocAgent は実行のたびにマトリックスを書き直し、それを読み取ることはありません。
- AdHocAgent は、実行対象のプロジェクトにだけ、すべてのレイヤーを適用した後の権限でマトリックスを書き込みます。インポートしたプロジェクトのファイルは、そのファイル自身のマトリックスを変更せずに保持します。

<a id="what-the-generator-produces"></a>
### ジェネレーターが生成するもの

ある側のホストがファミリーを持つ各接続について、ジェネレーターはホストの各言語で次の項目を作ります：

- **その側のロール**：生成された接続のフィールド `roles_<Family>`。両側がファミリーを持つ場合、フィールドは `roles_<Family>L` と `roles_<Family>R` です。同時に付与しないロールがファミリーにある場合、コードは、これらの組をチェックするセッターを通じてフィールドに書き込みます。
- **`may_<Pack>()`**：規則を持ち、接続を通る各 pack に 1 つのメソッド。入れ子の pack は、そのパスの名前を得ます。たとえば、`may_Catalog_Item()` です。
- **`may_actor_<Actor>()`**：規則を持つ各 Actor と各 RPC メソッドに 1 つのメソッド。この接頭辞があるので、同じ名前の pack と Actor が衝突することはありません。
- 各 `may_` メソッドは、フィールドと定数の 1 回の AND で、答えを返すだけです。チェックは、メソッドの挿入ポイントにあります：`<Pack> Role`、`actor <Actor> Role`。
- **`Deny(what)`**：挿入ポイント `Deny`。拒否を、トランスポートの障害ハンドラーに報告します。トランスポートがまだない場合は、受信エラーのハンドラーに報告します。接続は開いたままです。`Deny` は false を返し、`send` はこの値を返します。
- **`Refuse(what)`**：受信時の違反用。`Deny` を呼び出し、次に接続をリセットして受信を停止します。
- 各チェックは 1 回だけ実行され、各規則の場所は 1 つです：
  - 受信時：受信器がワイヤー ID を読み取る場所で、pack を作る前。結果は `Refuse` です。受信器は pack を作らず、pack のどの部分も読み取りません。
  - 送信時：pack がキューに入る直前で、各状態の `send` と `cast` の中。結果は `Deny` です：`send` は false を返し、接続は開いたままです。
  - ブロードキャストでは：購読者のキューに pack が入る直前。結果は `Deny` です：この購読者は pack を受け取らず、購読したままです。
  - Actor では：まずその `OnReceiving` で（一斉送信の場合は、そのグループの `OnReceiving` で）、さらにその状態の `send` メソッドで。
- フレームを中継するホストは、その中を見ません。そのホストの規則は、フレームに適用されません。代わりに、トンネルの両端がフレーム内の pack をチェックします。
- pack が別の pack のフィールドにある場合、内側の pack の規則は適用されません。コードがチェックするのは、ワイヤー上の pack の ID だけです。
- Java、C#、Go、TS、Dart では、受信器はワイヤー ID を読み取るときに pack を作ります。Actor の規則のチェックは、ヘッダーの後で実行されます。その結果、このチェックはすでに存在する pack を拒否し、受信器はそこで pack を破棄します。
- どのホストもファミリーを持たない接続や、どの規則も指定していない pack については、ジェネレーターは何も作りません。
- ワイヤーは変わりません：コードが権限を送信することはありません。ファミリー型のフィールドは、ほかのフラグ列挙型と同じようにロールを運びます。

<details>
<summary>各言語のロールフィールドと Deny</summary>

| 言語 | 側のロール | `Deny` の報告先 |
|:--|:--|:--|
| C# | 列挙型の型のフィールド。<br>組がある場合：組をチェックするプロパティ | `ext_connection.failure( UnauthorizedAccessException )`、`Abort()` |
| Java | `@<Family> long` フィールド。<br>組がある場合：`roles_X()` / `roles_X( long )` | `failure( SecurityException )`、`abort()` |
| TypeScript、Dart | 数値。<br>ビット 32 以上にロールを持つファミリーには、2 つの半分があります：`roles_X_lo`（ビット 0..31）と `roles_X_hi`（32..63）。組がある場合、`set_roles_X( lo, hi )` が両方を一緒に設定します。<br>列挙型 `<Family>_lo` / `<Family>_hi` が、各ロールの半分を与えます。 | TS：`fault( Error )`。Dart：`fault( StateError )`。<br>`abort()` |
| Rust | `AtomicU64`、`Relaxed` で読み取る。<br>`roles_X()` / `set_roles_X()` | `failure( io::Error PermissionDenied )`、`abort()` |
| C++ | `mutable std::atomic< std::uint64_t >`、relaxed。<br>`roles_X()` / `set_roles_X()` | `failure( std::runtime_error )`、`abort()` |
| C | `adhoc·atomic·u64`。<br>`may_` メソッドはヘッダー内のインライン | `ERROR_KIND_PERMISSION_DENIED` 種別の `adhoc·network·Error` を伴う `External·failure`。エラーは `what`、その ID、スタック上のロールを保持し、要求に応じてテキストを整形します。<br>`abort` |
| Go | `roles_X uint64`。<br>`Roles_X()` / `SetRoles_X()`。<br>`May_<Pack>()`、`May_actor_<Actor>()` | `Failure( error )`、`Abort()` |
| Swift | `Atomic<UInt64>`、relaxed。<br>`roles_X()` / `set_roles_X()` | `failure( std.io.Error( .PermissionDenied ) )`、`abort()` |
| Python | C のセッターを通じて書き込まれる、接続のプロパティ `roles_X` | C と同じ |

Rust、C++、Swift では、ロールはアトミックです。その結果、ほかのスレッドが送信し、受信ループが読み取っている間でも、任意のスレッドからロールを設定できます。

</details>

<a id="overriding-a-rule-on-a-host"></a>
### ホストで規則を上書きする

記述の規則は既定値です。各 pack と各 Actor のチェックは、接続の挿入ポイント内の生成ブロックです。拒否への反応も、そのようなブロックです。ブロックはその場で編集できます。たとえば、別の条件や別の反応を与えるためです。スマートマージは、その編集を保持します。記述がその規則を変更すると、新しいバージョンが、自分の編集の隣に `//todo 🔴` マーク付きで現れます。生成ブロックを元に戻すには、自分のブロックを削除します（[デプロイとスマートマージ](#deployment-and-smart-merge)）。

```csharp
#region > SetPrice Role
    //🌭<…✎
    return (roles_Staff & (Desk.Staff)0x1a) != 0 && !night_shift;
    //🌭/>
#endregion > ….Role
```

チェックは、送信側と受信側の両方で、ワイヤー ID に対して実行されます。その時点でコードが知っているのは接続（そのロール、接続の自分のフィールド、時刻）で、pack のフィールドは知りません。内容に関する規則（たとえば「自身の注文だけ」）は、受信した pack のハンドラーに書きます。

<a id="at-runtime"></a>
### 実行時

- 側はロールなしで開始します。自分のコードがロールを設定するまで、コードは規則が指定するものをすべて拒否します。
- ピアがわかった時点でロールを設定します。たとえば、ログイン pack のハンドラーです。両側で設定します：チェックする側と、ロールを持つ側自身です。そうすると、ロールを持つ側は、pack が出ていく前に自身の誤った送信を拒否します。
- 別のスレッドがロールを設定した場合、受信ループは次の pack で新しいロールを認識します。厳密な順序が必要な場合は、受信ループのハンドラーでロールを設定します。
- 同時に付与しない 2 つのロールを自分のコードが設定すると、コードは pack と同じようにこれを拒否します。コードはこれらのロールを設定せず、接続は開いたままです。
- 各拒否は、トランスポートの障害ハンドラーに送られます。
- 受信した pack をロールが許可しない場合、コードは直ちに接続をリセットします。
- 送信をロールが許可しない場合、その送信だけが行われず、キューが満杯のときと同じように `send` は false を返します。この 2 つの場合を区別するには、送信の前に `may_<Pack>()` を呼び出して確かめます。
- 権限が取り除かれる前にキューに入った pack は、送出されます。
- セッションがジャーナルから再生する pack も、ほかの pack と同じように受信時のチェックを受けます。
- コードは、セッションのロールをセッションと一緒に保存します。再起動後に復元されたセッションは、これらのロールで続行します。

<a id="rules-for-roles-at-a-glance"></a>
### ロールの規則の一覧

以下のエラーはすべて、終了コード 2 で実行を停止させます。

| 状況 | agent の応答 |
|:--|:--|
| ファミリー内のロールが 64 個を超える | エラー：ファミリーを分割する |
| 互いに上位となる循環したロール、またはそれ自身を含む名前付きセット | エラー |
| メンバー内での `\|` と `+` または `-` の混在 | エラー |
| 別のファミリーのロールより上位、または別のファミリーのロールと同時に付与しないロール | エラー |
| そのロールの下位または上位のいずれかと同時に付与しないロール | エラー |
| 式内の、ロールではない名前（たとえば、モディファイアーが取り除いたロール） | エラー |
| 名前付きセットの `[Can]` | エラー |
| ロールのドキュメントにある、`+` または `-` 以外の記号を持つ `<see cref='…'/>` | エラー |
| `[Role(…)]` 内の `+` または `-` | エラー |
| モディファイアーではない pack の、ロールのない `[Role]` | エラー |
| `X` が pack ではない `[Role(…)] class M : Modify<X>` | エラー |
| 接続の `[Role]` | エラー |
| `X` が `[Role]` 列挙型ではない `[Modify<X>] enum` | エラー |
| ロールのモディファイアーにある、対象のロールの `-` 以外の `<see cref='…'/>` | エラー |
| どちらももう一方をインポートしていないプロジェクトにある、1 つのロールの 2 つの編集、または 1 つの pack の 2 つの規則 | エラー：「Both '…' and '…' edit the role …」 |
| 1 つのプロジェクト内にある、1 つの pack の 2 つの規則 | エラー：「… Keep one of them.」 |
| どの pack も指定しない `[Can<…>]` | 警告 |
| どのホストも持たないファミリー | 警告：その規則は何もチェックしない |

<a id="pitfalls-of-roles"></a>
### ロールの落とし穴

- **ロールは認証ではありません。** 自分のログイン処理は、ピアがだれかを確認します。ロールは、ログインの後で自分のコードがピアに与える権限です。
  - ✗ サーバーが、クライアントが送信した pack のフィールドから `roles_Staff` を設定します。すると、どのクライアントも自身のロールを好きに指定できます。
  - ✓ サーバーがログインを自分でチェックします：パスワード、またはクライアントがハンドシェイクで証明した鍵（`peerKey`）。次に、サーバー自身の記録から `roles_Staff` を設定します。その後、`Welcome` pack でクライアントにそのロールを伝えることができます。
- **自分のコードがロールを設定するまで、コードは規則が指定するものをすべて拒否します。** これは両側に当てはまります（[実行時](#at-runtime)）。
  - ✗ サーバーでだけロールを設定します。すると、クライアントでの `SetPrice` の `send` は false を返します。ロールを持つ側も、自身の送信をチェックするからです。
  - ✓ 両側がログインのハンドラーでロールを設定します。サーバーは、ログインをチェックした後で設定します。クライアントは、`Welcome` pack から設定します。
- **規則は pack の中を見ることができません。** チェックは、コードがフィールドを読み取る前に、ワイヤー ID に対して実行されます。
  - ✗ `SetPrice Role` ブロックを編集して、編集者の項目だけを許可します。その時点では、pack のフィールドを使えません。
  - ✓ ロールのチェックはそのままにします。別の人の項目は、受信した `SetPrice` のハンドラーで拒否します（[ホストで規則を上書きする](#overriding-a-rule-on-a-host)）。
- **禁止された pack のコードは、ホストに残ります。** ロールのチェックは実行時に pack を拒否しますが、ホストには pack のコードがまだ含まれています。たとえば、`Viewer` が使う `Desk` にも、`SetPrice` のコードが含まれています。クライアントに pack のコードを含めてはならない場合は、クライアントを別のホストにします。たとえば、`SetPrice` に関与しない `Kiosk` を作ります（[ホスト、言語、生成されたコード](#hosts-languages-generated-code)）。
- **インポートしたプロジェクトのファミリーへの `<see cref>` には、完全名が必要です。** ドキュメントコメントは、プロジェクトが拡張するインターフェイスの中を見ません。

  ```csharp
  /// <see cref='Staff'/>                   ✗ com.lib.Library を拡張するプロジェクトでは：見つからない
  /// <see cref='com.lib.Library.Staff'/>   ✓
  struct Desk : Host { }
  ```

- **TypeScript と Dart**：ファミリーがビット 32 以上にロールを持つ場合、ファミリーには 2 つの半分があります。通常の列挙型では、そのようなロールの値は 32 ビットより広くなりますが、JavaScript のビット演算子はそれを 32 ビットに切り詰めます。その結果、通常の列挙型に対して `&` でそのようなロールをテストすると、誤った答えになります。ロールの半分を `<Family>_lo` または `<Family>_hi` から取得し、同じ半分のフィールド（`roles_<Family>_lo` または `roles_<Family>_hi`）に対してテストします。
- **モディファイアーの列挙型は、何も生成しません。** このため、ほかのすべての場所では、対象のロールの名前を使います。`[Modify<Staff>] enum StaffEdit` がロール `Moderator` を追加する場合、その名前は `Staff.Moderator` で、`StaffEdit.Moderator` ではありません。

---

<a id="network-configurations"></a>
## ネットワーク構成

*接続が何の上で動作するか：トランスポート、その下のレイヤー、それらを選ぶのはだれか。TCP、TLS、WebSocket、多重化は記述に含まれないので、同じ生成されたコードがそのどれの上でも動作します。ホストが待ち受けるときや発信するときに、自分のコードが選択します。Noise は記述に含まれます：接続の `[Noise]` と、自分のコードの生成された region にあるその鍵です。*

すべての言語が同じ機能を持ち、ワイヤー上のバイトも同じです。その結果、ある言語のクライアントは、ほかのどの言語のサーバーにも接続できます。一部のプラットフォームでは、いくつかの違いが避けられません：[ランタイム間の違い](#differences-between-runtimes)に、その一覧があります。

この章は、レイヤーと、各言語でのその名前のリファレンスです。[暗号化と認証](#encryption-and-authentication)では、暗号化の各種類がだれから保護するか、どの種類を選ぶかを、実例のシナリオとともに説明します。

<a id="what-a-connection-can-run-over"></a>
### 接続が何の上で動作できるか

| レイヤー | 得られるもの | コスト | ない場合 |
|:--|:--|:--|:--|
| **TCP** | 信頼性のあるバイトストリーム | ソケット | - |
| **WebSocket** | HTTP プロキシ、CDN、ファイアウォールを通過する。<br>ブラウザーが持つ唯一のソケット | アップグレード、送信ごとのフレームヘッダー | 通常の TCP |
| **TLS 1.3** | どのクライアントも信頼するサーバー証明書。<br>ポート 443 は Web のように見える。<br>TLS 終端装置で終わる | 証明書、ハンドシェイク、接続ごとに 1 つの状態 | 証明書なし、TLS ライブラリも使わない |
| **Noise**（NK、IK、XX、KK） | 認証局なしで、鍵で固定するエンドツーエンド暗号化。<br>TLS 終端装置を封印されたまま通過する。<br>記述の `[Noise]` | ハンドシェイク、接続ごとに 1 つの状態 | トランスポートは暗号化されない（コストなし） |
| **UDP** | 独自の配信を持つデータグラム（[UDP 接続](#udp-connections)）。<br>`[Noise]`（NK、IK、KK）付きでは、各データグラムが封印される | - | - |
| **Multiplex** | 1 つのポートで多数の接続：最初のバイトが接続を指定する（[多重化](#multiplexing)） | ソケットごとに 1 バイト | ポートごとに 1 種類の接続 |

レイヤーは常に、ワイヤーから上へ 1 つの順序で並びます：`TCP → TLS → WebSocket frames → Noise → packs`。どのレイヤーも省略できます：

```text
TCP → packs                                   1 つの信頼できるネットワーク内のホスト
TCP → Noise → packs                           自分のクライアントとサーバー：鍵ペアだけで、証明書なし
TCP → TLS → WebSocket frames → Noise → packs  wss:// 経由のブラウザー、どの TLS 終端装置も封印されたまま通過
TCP → TLS → WebSocket frames → packs          他者の標準 WebSocket クライアント
```

どのレイヤーも専用のバッファーを必要としません：レイヤーは接続のバッファー内で動作します。

TLS も Noise も使わない接続は、暗号ライブラリを一切使いません。このため、暗号化しないホストには、このライブラリは不要です。

<a id="choosing-a-configuration"></a>
### 構成を選ぶ

TLS と Noise のどちらを選ぶかは、だれが鍵を裏付けるかによります：

- 両側が互いを知らず、第三者（証明書、認証局、ドメイン名）から信頼を得る場合は、TLS を使います。
- 両端とも自分のもので、鍵を自分で配布する場合は、Noise を使います。その場合、証明書は不要で、両側には接続時に取り決めることが何もありません。

理由については、[何を有効にするかを選ぶ](#choosing-what-to-switch-on)を参照してください。

| シナリオ | 構成 | 理由 |
|:--|:--|:--|
| 1 つの信頼できるネットワーク内のホスト、できるだけ高速に | TCP、鍵なし | 支払うコストがない |
| インターネット経由の、自分のクライアントと自分のサーバー | TCP + `[Noise(NoiseAttribute.Pattern.NK)]` | 固定した鍵で暗号化・認証され、更新する証明書がない |
| ブラウザーのクライアント | `wss://` + `[Noise]` | ブラウザーには WebSocket と独自の TLS しかない。<br>Noise は、どの TLS 終端装置も封印されたまま通過する |
| Web しか通さないプロキシやファイアウォールの背後にあるクライアント | ポート 443 の `wss://` | Web のように見える |
| TLS を話す他者のクライアントまたはサーバー（サイト、標準の WebSocket クライアント） | TLS のみ（`wss://` または TCP 上の TLS） | 相手側に Noise がない |
| 途中にある CDN または TLS 終端装置、あるいは 2 つの入り方を同時に使う | [Cloudflare 経由と直接](#through-cloudflare-and-directly) | TLS は、接続ごとにそのアドレスで決まる |
| サーバーがクライアントを鍵で識別する必要がある | `[Noise(NoiseAttribute.Pattern.IK)]`（クライアントがサーバーを知っている）または `KK`（両方が互いを知っている） | クライアントが、ハンドシェイクで自身の鍵を証明する |
| 一度も会ったことのない 2 つの側、証明された鍵に基づく判断 | `[Noise]`（XX）、region「The key the far end proved」 | それぞれが自身の鍵を証明し、自分のコードが判断する |
| 多くのサービスまたは世代のための 1 つの公開ポート | 上記のいずれかの下に Multiplex | [多重化](#multiplexing) |
| サーバーが NAT の背後にあり、ポートを転送できない | 上記のいずれかの下に AdHoc Relay の中継 | [NAT の内側：中継で待機する](#behind-nat-waiting-at-a-relay) |
| 接続の背後にいるだれかを、しばらく遠ざける必要がある | `connection.ban( seconds )`：ルーターがそのアドレスを一定時間破棄する | [アドレスを一定時間アクセス禁止にする](#banning-an-address-for-a-time) |
| ソケットは失われても、セッションは失われてはならない | 上記のいずれかの下に `[Resumable]` | クライアントが再び発信し、新しいハンドシェイクを経て、セッションが続く |
| 古いサンプルより新しいサンプルが重要、または NAT と損失 | `[UDP, Noise(NoiseAttribute.Pattern.NK)]` | [UDP 接続](#udp-connections) |
| 途中のホストに読ませてはならない | 上記のいずれかの上に、`[Noise]` 付きの仮想接続 | [仮想接続](#virtual-connections-and-relays) |
| 1 人の読み手のための 1 つの文書を、保存するか、任意の手段で送る | `Chain.Pack` | [単独で封印された pack](#a-pack-sealed-on-its-own) |

<a id="the-chain"></a>
### チェーン

`Chain` は、接続のバイトがどの TLS を通るかを示します。チェーンは 1 回だけ作ります。それを使うすべての接続が、チェーンと、その 1 つの証明書コンテキストを共有します。各接続は、状態が必要になったときにだけ、プールから状態を取得します。

| メンバー | 側 | 意味 |
|:--|:--|:--|
| `tls(host, alpn)` | クライアント | すべてのレイヤーの下の TLS 1.3。<br>`host` は、サーバーの証明書が持つ必要のある名前 |
| `tlsServer(certificateChainPem, keyPem)` | サーバー | すべてのレイヤーの下の TLS 1.3 |

Noise はチェーンのメンバーではありません：記述の `[Noise]` が接続に Noise を付けます。生成されたコードは、チェーンの TLS の内側で、各ソケットにその Noise を与えます。鍵は region「The keys of Noise」から取得します（[Noise の鍵](#the-keys-of-noise)）。ハンドシェイクの後、証明された鍵は接続上にあります（`peerKey`）。

- ✗ `connect`、`chain`、`chooseChain` に渡す、Noise 付きのチェーン。コード内のチェーンは TLS だけを受け付け、ランタイムは Noise 付きのチェーンを拒否します。
- ✓ チェーンに TLS、記述に Noise：接続に `[Zstd, Noise(NoiseAttribute.Pattern.IK)]`。

上の名前は Java の名前です。下の表に、各言語の名前を示します。

<a id="dialing-and-listening-language-by-language"></a>
#### 言語ごとの発信と待ち受け

<details>
<summary>各言語のクライアントとサーバーの呼び出し</summary>

| ランタイム | WebSocket クライアント | TCP クライアント、TLS 付き、チェーン付き | サーバー | チェーン（TLS）、証明された鍵 |
|:--------|:-----------------|:-----------------------------------|:-------|:----------------------------|
| Java    | `new Network.TCP.WebSocket.Client<>(…)`; `connect(URI.create("wss://h/"), timeout, cb)`, `connect(chain, uri, timeout, cb)` | `new Network.TCP.Client<>(…)`; `connect(address, timeout, cb)`, `connectTls(address, "h", alpn, timeout, cb)`, `connect(chain, address, timeout, cb)` | `host.chain`, `host.chooseChain`, `host.bind(…)` | `new Chain().tls(…)`; `external.noise.peerKey` |
| C#      | `new Network.TCP.WebSocketClient<T>(…)`; `Connect(chain, new Uri("wss://h/"), timeout, cb)`（`chain` は `null` でもよい） | `new Network.TCP.Client<T>(…)`; `Connect(endPoint, timeout, cb)`, `ConnectTls(endPoint, "h", alpn, timeout, cb)`, `Connect(chain, endPoint, timeout, cb)` | `host.chain`, `host.chooseChain`, `host.bind(…)` | `new Chain().Tls(…)`; `external.noise.peerKey` |
| Rust    | `web_socket::Client::with_engine("c", &engine, seat)`; `connect("wss://h/", t, cb)`, `connect_chain(chain, "wss://h/", t, cb)` | `client::Client::with_engine(…)`; `connect(addr, t, cb)`, `connect_tls(addr, "h", alpn, t, cb)`, `connect_chain(chain, addr, t, cb)` | `server::Builder::new("s", addr).on_connect(seat)`, `.chain(…)`, `.choose_chain(…)`, `.web_socket()`, `.build()` | `Chain::default().tls("h", alpn)`; `connection.noise().and_then(\|n\| n.peer_key())` |
| C++     | `tcp::web_socket::Client::with_engine("c", engine, seat)`; `connect("wss://h/", t, cb)`, `connect(chain, "wss://h/", t, cb)` | `tcp::Client::with_engine(…)`; `connect(addr, t, cb)`, `connect_tls(addr, "h", alpn, t, cb)`, `connect(chain, addr, t, cb)` | `tcp::server::Builder("s", addr).on_connect(seat)`, `.chain(…)`, `.choose_chain(…)`, `.web_socket()`, `.build()` | `Chain().tls("h", alpn)`; `state->noise()->peer_key()` |
| C       | `…·web_socket·client·Client·new("c", 1, size, seat)`; `…·connect(&ws, "wss://h/", n, ms, cb)`, `…·connect_with_chain(&ws, url, n, ms, chain, cb)` | `adhoc·network·TCP·client·Client·new(…)`; `…·connect(&t, addr, ms, cb)`, `…·connect_tls(&t, addr, "h", alpn, ms, cb)`, `…·connect_with_chain(&t, addr, ms, chain, cb)` | `adhoc·network·TCP·server·Builder·new(…)`; `…·chain`, `…·choose_chain`, `…·web_socket` | `adhoc·network·Chain·new()`; `…·tls`; `adhoc·network·noise_adapter·peer_key_of(external, out32)` |
| Swift   | `T.WebSocket.Client("c", engine, seat)`; `connect("wss://h/", ms, cb)`, `connect_chain(chain, "wss://h/", ms, cb)` | `T.Client("c", engine, seat)`; `connect(addr, ms, cb)`, `connect_tls(addr, "h", alpn, ms, cb)`, `connect_chain(chain, addr, ms, cb)` | `T.Server.Builder("s", addr).on_connect(seat)`; `.chain(…)`, `.choose_chain { … }`, `.web_socket()`, `.build()` | `C().tls("h", alpn)`; `state.noise()?.peer_key()` |
| Go      | `Network.NewWebSocketClient(name, newInternal, onFailure, size, mux)`; `Connect("wss://h/", d)`, `ConnectChain(chain, "wss://h/", d)` | `Network.NewTCPClient(…)`; `Connect(addr, d)`, `ConnectTls(addr, "h", alpn, d)`, `ConnectChain(chain, addr, d)` | `Network.NewTCPServer(…)`; `s.Bind(…)` の前に `s.Chain`、`s.ChooseChain` | `new(Network.Chain).Tls("h", alpn)`; `conn.PeerKey()` |
| Dart    | `Network.TCP_WebSocket_Client<…>(…, NetworkIO.webSocketConnector(), o)`; `connect("wss://h/", ms, chain)` | `Network.TCP_Client<…>(…, NetworkIO.tcpConnector(), o)`; `connect("h:7000", ms, chain)`（`Chain().tls("h", alpn)` を使う） | `Network.TCP_Server<…>(…)`; `.chain`, `.chooseChain`, `NetworkIO.listenTcp(…)`, `NetworkIO.listenWebSocket(…)` | `Chain().tls("h", alpn)`; `client.connection.peerKey` |
| Python  | `TCP.WebSocket.Client("c", size, Channel.Connection)`; `connect("wss://h/", ms, done, chain = chain)` | `TCP.Client("c", size, Channel.Connection)`; `connect("ip:port", ms, done, chain = chain)` | `TCP.Server("s", address, Channel.Connection, web_socket = True, chain = c, choose_chain = fn)` | `TCP.Chain().tls("h", alpn)`; 証明された鍵は `gen/<connection>/Connection.c` の C の region「The key the far end proved」にある |
| TypeScript、Node | `new Network.WebSocketClient( ext => new Channel( ), { bufferSize } )`; `connect( "wss://h/", ms )`, `connect( "wss://h/", ms, chain )` | `new Network.TcpClient( … )`; `connect( "h:9000", ms )`, `connect( "h:9000", ms, new Chain( ).tls( "h", alpn ) )` | `new Network.TcpServer( ( ext, id ) => …, { bufferSize } )`, `new Network.WebSocketServer( … )`; `s.chain`, `s.chooseChain`, `s.bind( port, address )` | `new Chain( ).tls( "h", alpn )`; `client.connection.peerKey` |
| TypeScript、ブラウザー | `new Network.WebSocketClient( name, newInternal, onFailure, size, mux )`; `connect( "wss://h/", ms )` | - | - | TLS はブラウザーのもの。`client.peerKey` |
| TypeScript、Cloudflare Worker | `TCP.WebSocket.Client` | - | `createWorker( c => new Channel( ), { pathname } )` | TLS はプラットフォームのもの |

</details>

WebSocket のアドレスが `wss://` で始まる場合、クライアントは次の値で自動的に TLS を使います：

- アドレスがポートを指定しない場合は、ポート 443
- 証明書用には、アドレスのホスト名
- ALPN `http/1.1`

接続の Noise は、この TLS の内側に入ります。TLS なしの WebSocket になるのは、素の `ws://` アドレスだけです。

<details>
<summary>例：WebSocket のクライアントとサーバー</summary>

```java
// Java：記述の [Noise] が、TLS の内側で接続に Noise を与える
var client = new Network.TCP.WebSocket.Client<>( "app", ext -> new Channel.Connection( ), 1 << 16 );
client.connect( URI.create( "wss://example.com/" ), 5000, ( connection, error ) -> { } ); // TLS、次に Noise

var server = new Network.TCP.Server( "edge", host -> {
    var ext = new Network.TCP.WebSocket( host );
    new Channel.Connection( ).External( ext );
    return ext;
}, Network.TCP.onFailurePrintConsole, 1 << 16 );
server.chain = new Chain( ).tlsServer( certificateChainPem, keyPem );                                   // Noise の下の TLS
server.bind( new InetSocketAddress( 443 ) );
```

```csharp
// C#
var client = new Network.TCP.WebSocketClient<Channel.Connection>( "app", ext => new Channel.Connection( ), 1 << 16 );
client.Connect( null, new Uri( "wss://example.com/" ), 5000, ( connection, error ) => { } ); // TLS、次に Noise

var server = new Network.TCP.Server( "edge", Channel.Connection.NewWebSocketConnection, Network.TCP.onFailurePrintConsole, 1 << 16, 100, null );
server.chain = new Chain( ).TlsServer( certificateChainPem, keyPem );                                      // Noise の下の TLS
server.bind( 100, null, new IPEndPoint( IPAddress.Any, 443 ) );
```

</details>

C# には WebSocket クライアントが 2 つあります：

- `Network.TCP.WebSocketClient<T>`（上記）は、チェーンを通り、バッファーごとに 1 回のネイティブ呼び出しを行います。
- `Network.TCP.WebSocket.Client<T>` は、プラットフォームの `ClientWebSocket` と、その `ConnectAsync` を使います。

**ページからページへ、サーバーを経由せずに（ブラウザーの TypeScript）。** 中継を通じてすでに通信している 2 つのページは、その間に WebRTC データチャネルを開くことができます。次に、自分たちの接続の 1 つをこのチャネル上で実行でき、その pack はもう中継を通りません。一方のページがオファーし、もう一方のページが応答します。まず、ページは、すでに持っている接続の pack として、互いにシグナルを送信します：

```ts
const rtc = new Network.WebRTCClient( "direct", host => new Network.WebRTCClient.Connection( host ), onFailure, 16 * 1024 );

// オファーするページ                                              // オファーを受けたページ
new Link( ).External( rtc.connect( signaling ) );                  new Link( ).External( rtc.connect( signaling, false ) );
```

`signaling` は自分で書きます。これは `Network.WebRTCClient.Signaling` のオブジェクトです。シグナルは、セッション記述または ICE 候補です。オブジェクトの `send( signal )` メソッドはシグナルを pack に入れ、シグナルが届くと、オブジェクトはそれを `onmessage` に渡します。

オファーは、応答するページの接続が存在する前に、そのページに届きます。このため、`onmessage` が設定される前に来たシグナルを保持し、`onmessage` が設定されたときにそれらを渡します。

`Link` は記述から Noise を得ます。Noise の下には、ブラウザーの DTLS があります。

- ✗ 悪い例：ブラウザーの DTLS だけを信頼します。シグナルを運ぶ当事者はだれでも、中間に入ることができます。
- ✓ 良い例：相手のページの鍵を固定します。`Link` の接続に `[Noise(NoiseAttribute.Pattern.KK)]` を付けます。region「The keys of Noise」で、自分の秘密鍵と相手のページの公開鍵を与えます。
- ✗ 悪い例：相手のページが閉じたことをデータチャネルが知らせるのを待ちます。ブラウザーは、失われたチャネルを最大数分間復元しようとします。
- ✓ 良い例：中継を通じて、そのページの接続を監視します。それが終了したら、直接接続を `abort()` します。

<a id="choosing-per-connection-by-address"></a>
### 接続ごとにアドレスで選ぶ

サーバーは、受け入れた各接続のチェーンを、1 バイトも読む前に送信元アドレスで選択できます。`chooseChain` はピアのアドレスを受け取り、その接続のチェーンを返します。チェーンを使わない場合は `null` を返します。`chooseChain` は `chain` の代わりになります。

この関数は接続の Noise を選択しません。記述の `[Noise]` は、関数が返すチェーンの内側で動作します。

| 関数の戻り値 | 接続が得るもの |
|:--------------------------------|:--------------------------------------------------------------------------|
| `null`                          | TLS なし：ソケットをそのまま使い、記述の Noise を使う |
| TLS を含むチェーン | プールから取得する TLS、全接続で共有する証明書コンテキスト |

TLS を必要とする接続だけが、そのコストを支払います。接続は開くときにプールから状態を取得し、閉じるときに状態を返します。

**決定は接続が開くときに 1 回だけ行われます。** 接続上で TLS 1.3 をオフにすることはできません。また、サーバーがすでに読み取ったバッファーには、暗号化されていないバイトと TLS の開始部分が一緒に入っている可能性があります。レイヤーを変更するには、新しい接続を開きます。

アドレスはソケットが報告するアドレスです。各言語は独自の型でアドレスを渡します。

<details>
<summary>各言語の関数</summary>

| ランタイム | 関数 |
|:--------|:-----------------------------------------------------------------------------------------------|
| Java    | `host.chooseChain = address -> …`（`SocketAddress`） |
| C#      | `host.chooseChain = address => …`（`EndPoint?`） |
| Rust    | `.choose_chain( move \|peer: SocketAddr\| … )`、戻り値は `Option<Arc<Chain>>` |
| C++     | `.choose_chain( []( nw::mio::Address from ) -> std::shared_ptr<const Chain> { … } )`           |
| C       | `…·Builder·choose_chain( &b, pick, ctx )`、`adhoc·network·Chain *pick( void *ctx, adhoc·network·SockAddr peer )` |
| Swift   | `.choose_chain { peer in … }`                                                                  |
| Go      | `s.ChooseChain = func( a net.Addr ) *Network.Chain { … }`                                      |
| Dart    | `server.chooseChain = ( address ) => …`（`String`） |
| Python  | `choose_chain = lambda address: …`（`"ip:port"`） |
| TypeScript | `s.chooseChain = address => …`、チェーンなしは `undefined`（Node、Worker） |

</details>

<a id="through-cloudflare-and-directly"></a>
### Cloudflare 経由と直接

1 つのサーバーは、1 つのポートに 2 つの入り口を持つことができます：

- **直接：** クライアントは `wss://` を使ってサーバー自身のアドレスに接続します。サーバーは自身の証明書で TLS を処理します。
- **Cloudflare 経由：** クライアントは `wss://` を使って Cloudflare に接続します。Cloudflare は TLS を終端し、TLS なしでサーバーに接続します。サーバーは Cloudflare からの TLS を期待してはなりません。

サーバーはソケットのアドレスで 2 つの経路を区別します。`chooseChain` は、Cloudflare のアドレスに対してはチェーンを返さず、それ以外のすべてのアドレスに対しては TLS チェーンを返します。接続に `[Noise]` がある場合、Noise は両方の経路で、ほかのレイヤーの内側で動作します。そのため、Cloudflare は自分が読み取れないバイトを運びます。

図のように Cloudflare Tunnel を使う場合、Cloudflare のアドレスは `cloudflared` のローカルアドレスです（後述の**トンネル経由でも同じ**を参照してください）。トンネルを使わない場合、Cloudflare のアドレスは Cloudflare のアドレス一覧に含まれるアドレスです。

![クライアントからサーバーの 1 つのポートへの 2 つの経路。1 つ目の経路は Cloudflare Tunnel 経由です。この経路では、wss://cf.example.com が Cloudflare の証明書を使った TLS を Cloudflare まで運びます。Cloudflare は TLS を終端し、トンネルを通じてサーバーのマシン上の cloudflared にバイトを送ります。このマシンには、この経路用の公開ポートがありません。cloudflared は TLS なしで localhost を通じてサーバーに接続します。2 つ目の経路は直接です。この経路では、wss://direct.example.com:8443 がサーバー自身の証明書を使った TLS を全区間で運びます。サーバーの chooseChain 関数は、接続が開くときに 1 回だけソケットのアドレスを調べます。ローカルアドレスには null、つまり TLS なしを返します。それ以外のすべてのアドレスには TLS を含むチェーンを返します。Noise はクライアントからサーバーまで両方の経路で動作し、Cloudflare を通っても封印されたままです。](docs/img/dev-27-cloudflare-and-direct.ja-JP.svg)

**Cloudflare 側。**

| 項目 | 設定 |
|:---------------------|:------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| DNS                  | 2 つの名前：`cf.example.com` はプロキシ済み（オレンジの雲）、`direct.example.com` は DNS のみ（グレーの雲）。<br>プロキシ済みの名前は Cloudflare に解決されるため、直接接続するクライアントには専用の名前が必要です。 |
| SSL/TLS モード | **Flexible**：Cloudflare は通常の HTTP でサーバーに接続します。<br>このモードはポート 443 の HTTPS に適用されます。ほかの HTTPS ポートでは、Cloudflare は Full を使い、サーバーまで TLS を使います。 |
| サーバーのポート | Origin Rule で、宛先ポートをサーバーが待ち受けるポートに設定します。この規則がない場合、Flexible はポート 80 に接続します。 |
| WebSocket            | すべてのプランで既定でオン |
| 証明書 | エッジ：Cloudflare の証明書。<br>直接接続用の名前：PEM 形式の自分の証明書。クライアントはこれを `direct.example.com` と照合してチェックします。<br>Cloudflare の Origin CA 証明書は、直接接続用の名前には適しません。そのルート証明書を信頼するのは Cloudflare のプロキシだけだからです。クライアント自身がそのルート証明書を信頼する場合にだけ使用します。<br>Cloudflare API を通じた DNS-01 チャレンジによる Let's Encrypt には、開いたポートが必要ありません。 |
| WebSocket のみ | プロキシ済みのポートは HTTP と WebSocket を受け付けます。Cloudflare を通じた生の TCP には Spectrum が必要です。<br>このため、Cloudflare 経由の経路のクライアントは WebSocket クライアントである必要があります。 |

**サーバー側。** Cloudflare は自社のアドレス一覧を <https://www.cloudflare.com/ips/> で公開しています。この一覧を自分のコードまたは構成に入れます。一覧が変わることはまれです。また、自分のコピーを持つことで、誰がどの経路で入れるかを自分で決められます。

<details>
<summary>各言語のサーバーコード</summary>

```java
// Java
final Chain tls = new Chain( ).tlsServer( certificateChainPem, keyPem );      // すべての接続で 1 つのコンテキスト
final var server = new Network.TCP.Server( "edge", host -> {
    var ext = new Network.TCP.WebSocket( host );
    new Channel.Connection( ).External( ext );
    return ext;
}, onFailure, 1 << 16 );
server.chooseChain = address -> cloudflare( address ) ? null : tls;           // null：ソケットをそのまま使う、Noise はどちらの経路でも内側
server.bind( new InetSocketAddress( 8443 ) );
```

```csharp
// C#
var tls    = new Chain( ).TlsServer( certificateChainPem, keyPem );
var server = new Network.TCP.Server( "edge", Channel.Connection.NewWebSocketConnection, onFailure, 1 << 16, 100, null );
server.chooseChain = address => Cloudflare( address ) ? null : tls;
server.bind( 100, null, new IPEndPoint( IPAddress.Any, 8443 ) );
```

```rust
// Rust
let tls = Arc::new( Chain::default( ).tls_server( &cert_pem, &key_pem ) );
server::Builder::new( "edge", addr ).on_connect( seat ).web_socket( )
    .choose_chain( move |peer: SocketAddr| ( !cloudflare( peer.ip( ) ) ).then( || tls.clone( ) ) ).build( )?;
```

```cpp
// C++
auto tls = std::make_shared<const Chain>( Chain( ).tls_server( cert_pem, key_pem ) );
auto s = tcp::server::Builder( "edge", address ).engine( engine ).on_connect( seat ).web_socket( )
           .choose_chain( [ tls ]( nw::mio::Address from ) -> std::shared_ptr<const Chain> { return cloudflare( from ) ? nullptr : tls; } ).build( );
```

```c
// C
static adhoc·network·Chain *pick( void *tls, adhoc·network·SockAddr peer ) { return cloudflare( peer ) ? NULL : tls; }

adhoc·network·Chain *tls = adhoc·network·Chain·new( );
adhoc·network·Chain·tls_server( tls, cert_pem, cert_n, key_pem, key_n );
adhoc·network·TCP·server·Builder b = adhoc·network·TCP·server·Builder·new( "edge", 1, addr );
adhoc·network·TCP·server·Builder·on_connect( &b, seat );
adhoc·network·TCP·server·Builder·web_socket( &b );
adhoc·network·TCP·server·Builder·choose_chain( &b, pick, tls );
```

```swift
// Swift
let tls = try C( ).tls_server( certPem, keyPem )
let b = T.Server.Builder( "edge", addr ).engine( engine ).on_connect( seat )
b.web_socket( )
b.choose_chain { peer in cloudflare( peer ) ? nil : tls }
let server = try b.build( )
```

```go
// Go
tls := new( Network.Chain ).TlsServer( certPem, keyPem )
s, _ := Network.NewTCPServer( "edge", func( h *Network.TCPBase ) *Network.TCPExternalConnection {
	w := Network.NewWebSocket( h )
	w.Init( newInternal( ) )
	return w.TCPExternalConnection
}, nil, nil, 1<<16, 0 )
s.ChooseChain = func( a net.Addr ) *Network.Chain {
	if cloudflare( a ) { return nil }
	return tls
}
s.Bind( &net.TCPAddr{ Port: 8443 } )
```

```dart
// Dart
final tls = Chain( ).tlsServer( certPem, keyPem );
final s = Network.TCP_Server<Channel>( ( e, id ) => make( ), o, ( h ) => Network.TCP_WebSocket( h ) );
s.chooseChain = ( address ) => cloudflare( address ) ? null : tls;
await NetworkIO.listenTcp( s, io.InternetAddress.anyIPv4, 8443, webSocket: true );
```

```python
# Python
tls = TCP.Chain( ).tls_server( cert_pem, key_pem )
server = TCP.Server( "edge", "0.0.0.0:8443", Channel.Connection, web_socket = True,
                     choose_chain = lambda address: None if cloudflare( address ) else tls )
```

```typescript
// Node 上の TypeScript
const tls = new Chain( ).tlsServer( certPem, keyPem );
const s = new Network.WebSocketServer( ( ext, id ) => new Channel( ), { bufferSize: 65536 } );
s.chooseChain = address => cloudflare( address ) ? undefined : tls;
await s.bind( 8443, "0.0.0.0" );
```

</details>

**クライアント側。** クライアントはアドレスで経路を選択します。それ以外はすべて同じです。

```java
client.connect( URI.create( "wss://cf.example.com/" ), 5000, onConnected );          // Cloudflare 経由
client.connect( URI.create( "wss://direct.example.com:8443/" ), 5000, onConnected ); // 直接
```

```typescript
// ブラウザー：TLS はブラウザーのもの、Noise はページ内で動作
client.connect( "wss://cf.example.com/", 5000 );
```

クライアントが一方の経路からもう一方の経路に切り替える場合、同じオブジェクトでもう一方のアドレスに発信します。保留中の `[Resumable]` セッションは、新しいソケットがどちらの経路で来たかに関係なく、新しいソケット上で続行します。

**Cloudflare 経由の経路で変わらないことと変わること。**

- **Noise を維持します。** Cloudflare とサーバーの間には TLS がなく、TLS が運んだすべてのデータを Cloudflare 自身が見ます。接続に `[Noise]` がある場合、Cloudflare には封印されたバイトしか見えません。クライアントがサーバーの鍵を固定している場合、秘密鍵を持つ者だけがそのクライアントに応答できます。
- **一覧にあるアドレスは、その接続が自分のものであることを証明しません。** Cloudflare のアドレスは、Cloudflare のすべての顧客に使われます。誰でも、自身の名前をこちらのサーバーの IP に向け、一覧にあるアドレスから TLS なしで到着できます。このため、この経路に直接の経路より多くの信頼を与えないでください。このような訪問者も Noise を通過する必要があり、IK または KK では、訪問者には証明できる鍵がありません。Cloudflare の Authenticated Origin Pulls は Flexible では動作しません。
- **サーバーに見えるのは Cloudflare のアドレスです。** クライアントのアドレスではありません。その結果、アドレスごとの制限は訪問者ではなく Cloudflare を数えます。訪問者のアドレスは、アップグレードの `CF-Connecting-IP` ヘッダーに入ります。ランタイムはアップグレードを鍵のためだけに読み取り、このヘッダーを自分のコードに渡しません。
- **Cloudflare はアイドル状態のソケットを閉じ、自社のサーバーを再起動します。** どちらも WebSocket を終了させます。アイドル状態の回線では、接続は [`[ReceiveTimeout]`](#connection-timeouts-transmittimeout-and-receivetimeout) の 3 分の 1 の間隔で `Pulse_` を送信します。Cloudflare はアイドル状態の WebSocket について単一の値を示しておらず、報告では 100 秒とされています。タイムアウトは 60 秒以下にします。再起動は、失われたソケットと同じに見えます。`[Resumable]` 接続は再び発信して続行します。
- **Cloudflare への回線は遅いことがあります。** その場合は、自分のホストには直接の経路を使い、Cloudflare はブラウザーにだけ使います。

**トンネル経由でも同じ。** `cloudflared` を使う場合、サーバーには Cloudflare 用の公開ポートがありません。トンネルを通じて到着するものはすべて、トンネルのローカルアドレスから来ます。このアドレスを決定に使います。

```java
server.chooseChain = address -> ( (InetSocketAddress)address ).getAddress( ).isLoopbackAddress( ) ? null : tls;
```

トンネルの構成では、サービスは `http://localhost:<port>` です。Cloudflare のアドレス一覧も Origin Rule も必要ありません。未知の相手がこの経路で到着できるのは、サーバー自身で動作するプロセスを通じた場合だけです。

**サーバーとしての Cloudflare Worker** には、これらはどれも必要ありません。プラットフォームが TLS を終端し、接続の `[Noise]` はその内側で動作します。

**ほかのターミネーター**も同じように動作します。たとえば nginx、HAProxy、クラウドのロードバランサーです。それらのアドレスには `null` を返し、それ以外のすべてのアドレスには TLS を返します。

**Cloudflare がサーバーまで TLS を運ぶ必要がある場合**（Full または Full strict）、すべてのアドレスに TLS チェーンを返します。`host.chain` を設定し、`chooseChain` を削除します。

<a id="keeping-connections-through-reconnects"></a>
### 再接続を通じて接続を維持する

同じクライアントは同じチェーンで再び接続し、新しいソケットごとに新しい TLS ハンドシェイクと新しい Noise ハンドシェイクを行います。ハンドシェイクの前に、コードは region「The keys of Noise」に再び問い合わせます。クライアントは、別のチェーンを受け取るまで、次の接続と自身の発信のためにチェーンを保持します。

チェーンはそれ以外に何も変えません。[`[Resumable]`](#keeping-a-session-across-a-lost-connection) セッションは、ソケットが失われると保留され、新しいソケット上で続行します。

<a id="multiplexing-under-a-chain"></a>
### チェーンの下での多重化

[多重化ポート](#multiplexing)は任意のチェーンの下で動作します。接続を示すバイトは、レイヤーの内側の最初のバイトです。このバイトは最初の WebSocket フレームにあり、ほかのバイトと一緒に封印されます。サーバーはまずアドレスでチェーンを選択し、次にこのバイトで接続を選択します。

| ランタイム | クライアント | サーバー |
|:--------|:-----------------------------------------------------------|:---------------------------------------------------------------------------|
| Java    | `new Network.TCP.Client<>( name, newInternal, onFailure, engine, true )`、`WebSocket.Client` でも同じ。<br>バイトは `Internal.id()` | `host.internals = id -> …`                 |
| C#      | `new Network.TCP.Client<T>( name, newInternal, onFailure, bufferSize, true )`、`WebSocketClient<T>( …, mux: true )`。<br>バイトは `Internal.id` | `host.internals = id => …`                |
| Rust    | `mux::dialing( id, seat )`                                 | `mux::factory( pick, Event::REMOTE_CONNECT )` (`WEBSOCKET_REMOTE_CONNECT`)  |
| C++     | `nw::mux::dialing( id, streams )`                          | `nw::mux::factory( pick, tcp::Event::REMOTE_CONNECT )` (`WEBSOCKET_REMOTE_CONNECT`) |
| C       | `adhoc·network·mux·dialing( id, seat )`                    | `adhoc·network·mux·factory( pick, …Event·REMOTE_CONNECT )`                  |
| Swift   | `org.unirail.Network.mux.dialing( id, seat )`              | `org.unirail.Network.mux.factory( pick, .REMOTE_CONNECT )`                  |
| Go      | `NewTCPClient( …, true )`、`NewWebSocketClient( …, true )`。<br>バイトは `Id()` | `NewTCPServer` の `internals`：`func( id int ) Connection.Internal`        |
| Dart    | `Options( mux: true )`。<br>バイトは `Internal.id`       | `Options( mux: true )`、`newInternal( ext, id )`                            |
| Python  | `TCP.Client( …, mux = id )`、`TCP.WebSocket.Client( …, mux = id )` | `TCP.Server( …, internals = { id: Channel.Connection } )`            |
| TypeScript | `new Network.WebSocketClient( ext => …, { mux: true } )`（Node）、ブラウザーではコンストラクターの最後の引数。<br>バイトは `Internal.id` | `new Network.TcpServer( ( ext, id ) => …, { mux: true } )`、`new Network.WebSocketServer( … )` |

<a id="which-certificates-a-client-trusts"></a>
### クライアントが信頼する証明書

既定では、クライアントはシステムのルート証明書を使い、ホスト名をチェックします。次の場合は信頼関数を渡します：

- 自分の認証局が自分の証明書チェーンに署名する場合
- 証明書を 1 つ固定する場合

信頼関数はルート証明書の代わりになりますが、クライアントは引き続きホスト名をチェックします。証明書が正しくない場合、接続は失敗します。

<details>
<summary>各言語の信頼関数</summary>

| ランタイム | 関数 |
|:--------|:-------------------------------------------------------------------------------------------------|
| Java    | `Chain.trust = trustManager`。<br>既定では JDK のルート証明書 |
| C#      | `Chain.trust = certificates => …`。<br>`X509Certificate2[]`、リーフ証明書が先頭 |
| Rust    | `chain::set_trust( Some( Arc::new( \|certs: &[&[u8]]\| … ) ) )`。<br>DER、リーフ証明書が先頭 |
| C++     | `Chain::trust( []( std::span<const AdHoc::Bytes> shown ) { … } )`。<br>DER、リーフ証明書が先頭 |
| C       | `adhoc·network·Chain·trust( chain, fn, ctx )`、`…·trust_of_process( fn, ctx )` |
| Swift   | `C.trust = { der in … }`                                                                         |
| Go      | `Network.ChainTrust = pool`、`Network.ChainTrustFunc = func( certs []*x509.Certificate ) bool` |
| Dart    | `Chain.trust = ( chain ) => …`。<br>DER、リーフ証明書が先頭 |
| Python  | `TCP.Chain( ).tls( "h" ).trust( lambda der_list: … )`                                            |
| TypeScript | Node：`new Chain( ).tls( "h" ).trust( ( der, host ) => … )`、DER、リーフ証明書が先頭。<br>ブラウザーと Worker：プラットフォームの信頼。`trust` は拒否します。 |

</details>

信頼関数は最初の接続の前に設定します。

現時点では、Rust、C、C++、Swift、Python は Windows でだけシステムのルート証明書を読み取ります。ほかのシステムでは、信頼関数のないクライアントはすべてのサーバーを拒否します。Dart は、Windows ではそのままルート証明書を読み取り、macOS では Security フレームワークを通じて、Linux ではシステムの OpenSSL を通じて読み取ります。

固定した 1 つの証明書は、Noise の鍵と同じ信頼を与えます。つまり、事前に知っている 1 つの鍵があり、問い合わせる認証局がありません。両端とも自分のものである場合、`[Noise]` は 32 バイトの鍵でこの信頼を与え、更新する証明書もありません。固定は、Noise を持たない TLS サービスにだけ使います（[何を有効にするかを選ぶ](#choosing-what-to-switch-on)）。

<a id="a-pack-sealed-on-its-own"></a>
### 単独で封印された pack

`Chain.Pack` は 1 つのバッファーを 1 人の読み手に向けて封印し、任意の読み手に向けて署名します。接続は必要なく、そのバイトはすべての言語で同じです。保存するデータや、データを読み取ってはならないホストを通過するデータに使います。

```java
final var out = new Chain.Pack( ).pair( mySecret, theirPublic, "envelope" ).signedBy( signingSecret );
final int total = out.seal( buf, 0, length );         // テキストは Chain.Pack.HEADER から始まる、必要な領域は out.size( length ) が示す
final var in = new Chain.Pack( ).pair( theirSecret, myPublic, "envelope" ).signerOf( signingPublic );
final int n = in.open( buf, 0, total );               // 負の値：偽造
```

- `pair` は封印します（X25519、次に ChaCha20-Poly1305）。
- `signedBy` は署名し、`signerOf` は署名をチェックします（Ed25519ph）。署名はテキストの SHA-512 に対して行われるため、コードはテキストを 1 回だけ読み取ります。

封印と署名は省略できます。署名用の鍵ペアを取得するには、`Crypto.ed25519KeyPair` を使います。

記述では、同じ封印がステージ [`[Envelope]`](#built-in-stages---zstd-chacha20-envelope-and-noise) です。pack は送信の途中で封印され、自分のコードは鍵だけを渡します。

<a id="buffers-and-what-a-chain-costs"></a>
### バッファーとチェーンのコスト

- **バッファーサイズ**：256 バイト以上、レコードサイズは任意です。バッファーより長い pack は分割して送られます。
- **受信は何もコピーしません。** コードはレコードとフレームを受信バッファー内のその場で開きます。
- **チェーンの下の中継**は、転送するデータをコピーします。コピーなしで転送するのは、受信バッファー内でレコードを開くレイヤーがない場合だけです。
- **コスト**：TLS と Noise を使う接続 1 つにつき、約 3.7 KB のネイティブ状態です。この状態は接続が閉じるとプールに戻ります。Noise に加えて TLS とフレームを使う場合、受信速度は Noise 単体の約半分です。各送信は 1 つのバッファーの 1 回の書き込みなので、バッファーが大きいほど速度が上がります。

<a id="how-long-a-handshake-may-take"></a>
### ハンドシェイクにかけられる時間

サーバーは、受け入れた接続がハンドシェイク（TLS、Noise、WebSocket のアップグレード）に使える時間を制限します。その結果、接続して何も送らないピアがスロットを占有するのは、この時間だけです。

- 既定の制限は 30 秒です。0 以下は制限なしを意味します。
- 制限はサーバーが待ち受けを始める前に設定します。
- 時間が切れると、`onFailure` が障害を受け取り、接続は閉じます。
- ハンドシェイクの後は、接続の [`[ReceiveTimeout]`](#connection-timeouts-transmittimeout-and-receivetimeout) が適用されます。
- ハンドシェイクのない接続（`[Noise]` もチェーンもない通常の TCP）には、このような制限がなく、コストもかかりません。

バイトが TLS でありえない場合（たとえば、TLS ポートへの通常の HTTP リクエスト）、サーバーは制限に関係なく、すぐにそのバイトを拒否します。

<details>
<summary>各言語の制限</summary>

| ランタイム | 制限（特に記載がない限りミリ秒） |
|:-----------|:-------------------------------------------------------------|
| Java       | `server.handshakeTimeout = 10_000;`                          |
| C#         | `server.handshakeTimeout = 10_000;`                          |
| Rust       | `server::Builder` の `.handshake_timeout( 10_000 )` |
| C++        | `tcp::server::Builder` の `.handshake_timeout( 10'000 )` |
| C          | `adhoc·network·TCP·server·Builder·handshake_timeout( &b, 10000 )` |
| Swift      | `T.Server.Builder` の `.handshake_timeout( 10_000 )` |
| Go         | `Bind` の前に `s.HandshakeTimeout = 10 * time.Second` |
| Dart       | `server.handshakeTimeout = 10000;`                           |
| Python     | `TCP.Server( …, handshake_timeout = 10000 )`                 |
| TypeScript | Node では `server.handshakeTimeout = 10_000;`。Worker：プラットフォームの制限 |

</details>

遅い回線には、より大きな制限が必要です。品質の悪い回線では、TLS ハンドシェイクに数十秒かかることがあります。

<a id="failures"></a>
### 障害

- 次のエラーは接続を閉じます：偽造または破損した TLS レコード、偽造された Noise レコード、正しくない WebSocket フレーム。ストリームはこのような最初のエラーで終了し、`onFailure` がそのエラーを受け取ります。
- 次のエラーはハンドシェイクを失敗させます：チェックに失敗した証明書、正しくない鍵、region「The key the far end proved」が拒否する鍵。接続処理がエラーを報告します。
- `[Noise]` 接続の region「The keys of Noise」が鍵を渡さない場合、ランタイムは、暗号化されていないバイトが 1 つでも出ていく前に接続を拒否します。`onFailure` が理由を受け取ります。
- TLS は閉じる前に `close_notify` を送信します。そのため、相手側は正常な終了と切断を区別できます。
- 長時間開いたままの TLS 接続は、KeyUpdate を使って両方向で自動的に鍵を更新します。Go と Node 上の TypeScript は KeyUpdate に応答しますが、自分からは開始しません。それらの TLS には開始のための呼び出しがないからです。
- プロキシが WebSocket フレームを分割または結合したり、断片の間に制御フレームを入れたりしても、何も変わりません。

**Windows でプログラムがクラッシュする、または接続しない。** まず、VPN をオフにした状態でコンピューターをテストします。VPN、プロキシ、ウイルス対策ソフトは、ネットワークを使うコンピューター上の各プログラムに自身のライブラリを入れることがあります。欠陥のあるライブラリは、どの言語のプログラムでも壊します。

<details>
<summary>VPN の LSP を削除する方法</summary>

一部の VPN は、これを LSP（Winsock の階層化プロバイダー）を通じて行います。Windows は、VPN が動作していないときでも、ソケットを開く各プログラムに LSP を読み込みます。このため、VPN をオフにしたり閉じたりしても役に立ちません。代わりに LSP を削除します。VPN は LSP がなくても引き続き動作します。

Astrill VPN もその 1 つです。その `ASProxy64.dll`（32 ビットのプログラムでは `ASProxy.dll`）は、Java、Python、Go、Node などの言語のプログラムを最初のソケットでクラッシュさせます。Astrill を更新しても役に立ちません。LSP を削除するには、スクリプト `astrill-lsp-fix.ps1` を実行します。このファイルはどの言語でも同じもので、生成されたコードの `lib` フォルダー内で `adhoc-ban.sh` の隣にあります。

1. PowerShell で `astrill-lsp-fix.ps1` のフォルダーに移動します。
2. `.\astrill-lsp-fix.ps1` を実行します。Windows が管理者権限を求めます。
3. 現在動作しているプログラムを閉じ、もう一度起動します。

スクリプトは、Winsock の 64 ビットと 32 ビットのカタログから `ASProxy64.dll` と `ASProxy.dll` のエントリを削除します。その後、Windows はこれらのライブラリをどのプログラムにも読み込みません。Windows の再起動は必要なく、ライブラリはディスクに残ります。何も変更せずにエントリを確認するには、`.\astrill-lsp-fix.ps1 -Check` を実行します。Astrill をインストールまたは更新した後は、もう一度スクリプトを実行します。

Astrill のメニューでも同じエントリを削除できます：

1. Astrill のウィンドウで、左上の ☰ を **Ctrl キーを押しながらクリック**します。Ctrl キーを押さない場合、**Help** メニューに LSP の項目はありません。
2. **Help → LSP Uninstall** を選択します。
3. コンピューターを再起動します。

![Ctrl キーを押しながら開いた Astrill の Help メニュー。項目には LSP Install、LSP Uninstall、Hard excluded apps があります。](docs/img/astrill-lsp-uninstall.png)

LSP が削除されたことを確かめるには、`netsh winsock show catalog | findstr /i asproxy` を実行します。何も出力されなければ、LSP は削除されています。

ほかの VPN の LSP がプログラムに障害を起こす場合は、次の手順を行います：

1. 管理者としてコマンドプロンプトを開きます。
2. `netsh winsock reset` を実行します。
3. コンピューターを再起動します。

このコマンドは、ほかのプログラムの LSP も含め、すべての LSP を削除します。LSP のライブラリを手動で削除したり名前を変更したりしないでください。Winsock のカタログにはまだその名前が残っており、その結果、プログラムはソケットをまったく取得できなくなります。

</details>

Rust ランタイムは、LSP が引き起こすクラッシュを防ぎます。Windows では、各ソケットを Winsock の基本プロバイダー、つまりカタログに LSP がないときに Windows が使うプロバイダー上に作成します。このため、Windows はプログラムに LSP を読み込みません。カタログに LSP がある間は、ランタイムは名前に対応するアドレスを Windows の DNS Client サービスから取得します。

コードが独自にソケットを開く場合は、`network::socket_options` の `socket`、`udp`、`dial` で作成します。名前に対応するアドレスは、同じモジュールの `resolve` で取得します。コードがほかの方法で作成したソケットが 1 つでもあると LSP が読み込まれ、その結果、プログラムがクラッシュすることがあります。

Windows では、Rust ランタイムがこのようなクラッシュを報告するため、プログラムが何も知らせずに終了することはありません。最初の `Engine` が `network::failure` の `catch_crashes()` を設定します。プログラムの開始部分も対象にするには、プログラムの開始時に `catch_crashes()` を呼び出します。`catch_crashes()` は次のデータを書き込みます：

- 何が失敗したか
- ライブラリとその中のオフセット
- クラッシュに至った呼び出し

これらのデータは、プログラムの隣の `<program>-crash.log`（それができない場合は `%TEMP%`）とコンソールに書き込まれます。コンソールがこのプログラムのためだけに開かれた場合、コンソールは Enter キーを待ちます。クラッシュが LSP 内で起きた場合、レポートはそのことを示し、何をすべきかを伝えます。

<a id="differences-between-runtimes"></a>
### ランタイム間の違い

| ランタイム | 実装方法 |
|:-----------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Java, C#, Rust, C, C++, Swift | すべて BoringSSL ベースのネイティブライブラリ `adhoc-crypto` を通じて処理：暗号アルゴリズム、Noise、TLS、フレーム、バッファーごとに 1 回の呼び出し |
| Python     | C の上のレイヤー |
| Dart       | `dart:io` 上：上記と同じく `dart:ffi` を通じて処理<br>ブラウザー内：TLS はプラットフォームのものです。Noise と pack は、Dart で書かれたランタイムの暗号アルゴリズムを使います。<br>UDP とステージの暗号アルゴリズム：Dart で実装 |
| Go         | `crypto/tls`、`crypto/ecdh`、`x/crypto`。cgo なしで、ネイティブライブラリと同等の速度<br>レコードごとにコピーが 1 回多くなります。<br>Go は KeyUpdate に応答しますが、自分からは開始しません。<br>TLS の下での書き込みタイムアウトからは回復できません。 |
| TypeScript | TLS はプラットフォームのものです。Node では `node:tls` を使い、TCP クライアントとサーバーには `Network.node.ts` を使います。ブラウザーにはそのようなものがなく、ブラウザーでは `tls()` と `trust()` は拒否します。<br>Noise と pack は専用の WebAssembly モジュール（`InTS/wasm`）上で動作します。このモジュールは `[Noise]` またはチェーンが必要とする場合にだけコンパイルされます。 |

ブラウザーには TCP もサーバーもなく、ブラウザーの受信はバイトを拒否できません。バイトは `maxPendingBytes` までたまります。TLS レコード、`close_notify`、KeyUpdate、証明書は、ブラウザー自身が管理します。Cloudflare Worker は WebSocket だけを提供し、WebSocket だけに発信します。

ネイティブライブラリは [adhoc-crypto の最新リリース](https://github.com/AdHoc-Protocol/adhoc-crypto/releases/latest)から取得します。生成されたビルドファイルは、最初のビルド時にそこからライブラリを取得します。

<details>
<summary>各ビルドがネイティブライブラリを取得する方法</summary>

| ランタイム | 生成されるファイル | 動作 |
|:--|:--|:--|
| C# | `Project.csproj` | `AdHoc.Crypto.nupkg` を `obj/adhoc-crypto` にダウンロードします。<br>`dotnet build` と `dotnet publish` がライブラリを配置します。<br>`Chain.cs` の先頭に、自分のプロジェクト用の行があります。 |
| Java | `pom.xml`、`build.gradle`、`build.sbt` | `adhoc-crypto.jar` を取得します。 |
| C, C++, Python | `CMakeLists.txt` | `lib/adhoc_crypto.cmake` がプラットフォーム用のファイルをダウンロードし、プログラムまたはモジュール `_adhoc` の隣に置きます。 |
| Rust | `build.rs` | `curl` でプラットフォーム用のファイルをダウンロードし、プログラムの隣に置きます。 |
| `dart:io` 上の Dart | `hook/build.dart` | プラットフォーム用のファイルをダウンロードするか、`lib/native/<rid>` から取得します。<br>SDK は `dart run`、`dart test`、`dart build` 用にファイルを同梱します。 |
| Swift | `Package.swift` がアドレスを示す | SwiftPM はファイルを取得できません。`adhoc-crypto-<rid>.<ext>` をダウンロードし、`libadhoc-crypto-0.1.<ext>` としてプログラムの隣に置きます。 |

環境変数でダウンロードを制御します：

- `ADHOC_CRYPTO=off`：C、C++、Python、Rust は何もダウンロードしません。
- `ADHOC_CRYPTO_URL`：別の場所からダウンロードします。
- `ADHOC_CRYPTO_NATIVE`：ファイルのフルネーム。この変数を読み取る言語では、この変数が優先されます。

チェーンも `[Noise]` もない場合、ランタイムはライブラリを読み込みません。C、C++、Python、Rust では、ダウンロードの失敗は警告を出すだけです。

</details>

既定では、ランタイムは証明書が失効しているかどうかをチェックしません。このチェックはハンドシェイク中にネットワークにアクセスし、証明書についての応答がない場合、その証明書は失敗します。

チェックをオンにするには、最初の接続の前に `Chain` の `checkRevocation` を設定します。ほかの名前は、C++ と Python では `check_revocation`、Rust では `CHECK_REVOCATION`、C では `adhoc·crypto·check_revocation` です。チェックは次のように動作します：

- C# と Java：すべてのシステムで動作します。
- Dart：Windows、macOS、Linux で動作します。Linux では、OpenSSL は失効した証明書の一覧をダウンロードしません。これらの一覧をルート証明書の隣に置きます。置かない場合、すべての証明書が失敗します。
- C、C++、Python、Rust、Swift：Windows のルート証明書で動作します。これらが読み取れるルート証明書は Windows のものだけです。
- Go と TypeScript：このようなスイッチはありません。それらの TLS はこのチェックを行わないからです。自分の信頼関数が判断します。

---

<a id="behind-nat-waiting-at-a-relay"></a>
### NAT の内側：中継で待機する

サーバーは、家庭用ルーター、スマートフォンのネットワーク、または任意の NAT の内側にあることがあります。このようなサーバーは、前にある各ルーターがポートを転送しない限り、自身のポートで接続を受け入れることができません。[AdHoc Relay](https://github.com/AdHoc-Protocol/AdHocRelay) の中継を使うと、サーバーには転送されたポートが必要ありません。サーバーは中継でクライアントを待機します。クライアントは、ほかのサーバーに接続するのと同じように中継のアドレスとポートに接続し、特別なもの（コードも設定も）は必要ありません。TCP で発信するプログラムであれば、どれでもクライアントになれます。

サーバーは、アドレスの代わりに、中継の所有者から渡された接続文字列を `bind` に渡します。

```text
Tr7kQ2xZp4Lm9sWd👉router.example.org:40000👉                       鍵、中継、その最初のポート
Fx2pL8wNq7Rk3mZa🌐Rk8mP2qLx3Vb7NtY👉203.0.113.7:40000🌐40000👉      アドレスが変わる中継：保管場所から読み取る
👉main.unirail.com                                                DNS の名前：その TXT レコードが接続文字列を保持する
```

`👉` と `🌐` は `>` と `@` として入力できます。鍵は、中継のパスワード、固定ポートの鍵、またはユーザーの鍵です。すべての鍵は同じ形式です。サーバーは鍵を送信しません。鍵をその ID で示し、HMAC-SHA256 で証明します。

接続文字列は DNS の名前にすることもできます：`👉main.unirail.com`（`>main.unirail.com`）。つまり、先頭に `👉` があり、その後に名前が続き、鍵はありません。名前の TXT レコードが上記のいずれかの形式で接続文字列を保持し、サーバーはそこから接続文字列を読み取って従います。サーバーは待機中にレコードを再び読み取ります。その結果、レコードを変更すると、サーバーは名前が現在示している中継に移ります。新しい接続文字列を配布する必要はありません。

1 つのレコードは、コンマで区切られた 1 つ以上のエントリを保持します。読み取る側は、機能する最初のエントリを使います。名前は複数のレコードを保持できます。

クライアントにも、`relay:port` の代わりに同じ名前を渡すことができます。クライアントはそこから `relay:port` エントリを読み取って発信します。そのため、クライアントも中継に従います。

中継は、サーバーがクライアントと待ち合わせるポートをサーバーに渡します。`where` は、クライアントが接続するアドレスとポートを受け取ります。この接続文字列をクライアントに渡します。サーバーは、そこで確立された各接続を、自分が受け入れた接続として、同じ制限、チェーン、Noise、多重化で処理します。サーバーは、自身のポートで待ち受けながら、同時に複数の中継で待機できます。中継の数に制限はありません。

<details>
<summary>各言語での中継での待機</summary>

| ランタイム | 中継で待機する | クライアント用の接続文字列 | ID |
|:--------|:----------------|:-------------------------|:-------|
| C#      | `host.bind( line, where, id )` | `relay.point`、`relay.port` | `relay.id` |
| Java    | `host.bind( line, where, id )` | `relay.point( )`、`relay.port( )` | `relay.id` |
| Rust    | `server.bind_relay( line, where_, id )` | `relay.at( )` | `relay.id` |
| C++     | `server.bind( line, where, id )` | `relay.at( )` | `relay.id` |
| C       | `adhoc·network·TCP·server·Server·bind_relay( server, line, n, where, ctx, destroy, id, &relay, &err )` | `adhoc·network·TCP·Relay·at( relay, point, cap, &port )` | `adhoc·network·TCP·Relay·id( relay )` |
| Swift   | `server.bind( line, where, id )` | `relay.at( )` | `relay.id` |
| Go      | `s.BindRelay( line, where, id )` | `relay.Point( )`、`relay.Port( )` | `relay.ID` |
| Dart    | `NetworkIO.bindRelay( server, line, where, id )` | `relay.point`、`relay.port` | `relay.id` |
| Python  | `server.bind_relay( line, where, id )` | `relay.point`、`relay.port` | `relay.id` |
| TypeScript, Node | `server.bind( line, where, id )` | `relay.point`、`relay.port` | `relay.id` |

</details>

`where` と `id` は省略できます。ランタイムは、クライアント用の接続文字列が変わるたびに（中継が移動したとき、または別のポートを渡したとき）、`where` を再び呼び出します。`where` が例外をスローした場合、例外はサーバーの障害ハンドラーに渡され、待機は続行します。

```csharp
// C#：サーバーは自身のポートで待ち受けず、中継で待機する
var server = new Network.TCP.Server( "home", Channel.Connection.NewTCPConnection, Network.TCP.onFailurePrintConsole, 1 << 16, 0, null );
server.bind( "Tr7kQ2xZp4Lm9sWd👉router.example.org:40000👉", relay => Console.WriteLine( $"connect to {relay.point}:{relay.port}" ) );
```

```rust
// Rust
let relay = server.bind_relay("Tr7kQ2xZp4Lm9sWd👉router.example.org:40000👉", |relay| println!("connect to {relay}"), None)?;
```

サーバーはポートをバインドし、そのポートをノックし、1 つのローカルポートからそのポートに発信します。中継またはサーバー自身の公開アドレスが変わると、サーバーは再びバインドします。どのくらいの頻度でこれを行うかは、中継がサーバーに伝えます。中継の `close( )` は待機を停止し、サーバーの `deafen( )` はすべての中継での待機を停止します。すでに確立された接続は続行します。

- ✓ 良い例：中継の ID（8 バイト）を保持し、次回の起動時に渡します。そうすると中継は同じポートを渡し、クライアントの接続文字列は正しいままです。
- ✓ 良い例：接続の `[Noise]` で、クライアントにサーバーをチェックさせます。中継はバイトを変更せずに渡します。また、自分が所有していない中継は、誰のものでもありえます。
- ✗ 悪い例：サーバーをスリープさせる。サーバーはスリープ中、誰も入れません。1 分後、中継はそのポートをほかの者に渡します。
- ✗ 悪い例：中継のクライアントに対して、アドレスごとの制限を信頼する。これらのクライアントはすべて中継のアドレスから来るからです。
- ✗ 悪い例：ブラウザー内で中継で待機する。ページには自身の TCP がありません。ページはクライアントであり、ほかのクライアントと同じように中継を通じて接続します。

<a id="holding-the-port-and-a-program-that-is-no-server-of-the-runtime"></a>
#### ポートの確保と、ランタイムのサーバーではないプログラム

サーバーは自身のポートを人に渡し、承諾を待つことができます。この間、サーバーは `relay.hold( true )` でポートを確保します。ポートはサーバーに割り当てられたままですが、閉じています。クライアントはそこでサーバーと出会わず、クライアントの接続文字列は正しいままです。`relay.hold( false )` は、同じポートで再びクライアントを入れます。

ランタイムのサーバーではないプログラムは `wait` を使います。このようなプログラムは、各接続を自身のサービス（たとえば SSH やリモートデスクトップ）に渡します。中継で確立された各接続は `took` に渡され、次の接続の待機がすぐに始まります。

<details>
<summary>各言語での確保と待機</summary>

| ランタイム | ポートを確保する | 現在確保中か | サーバーなしで待機する |
|:--------|:--------------|:---------|:--------------------|
| C#      | `relay.hold( true )` | `relay.holding` | `Network.TCP.Server.Relay.Wait( line, where, took, id, token, onFailure )` |
| Java    | `relay.hold( true )` | `relay.holding( )` | `Network.TCP.Server.Relay.wait( line, where, took, id, token, onFailure )` |
| Rust    | `relay.hold( true )` | `relay.holding( )` | `relay::Relay::wait( line, where_, took, id, token, name, on_failure )` |
| C++     | `relay.hold( true )` | `relay.holding( )` | `Relay::wait( line, where, took, id, token, name, on_failure )` |
| C       | `adhoc·network·TCP·Relay·hold( relay, true )` | `adhoc·network·TCP·Relay·holding( relay )` | `adhoc·network·TCP·Relay·wait( line, n, where, ctx, destroy, took, ctx, destroy, id, token, n, name, on_failure, &relay, &err )` |
| Swift   | `relay.hold( true )` | `relay.holding( )` | `Relay.wait( line, where_, took, id, token, name, on_failure )` |
| Go      | `relay.Hold( true )` | `relay.Holding( )` | `Network.RelayWait( line, where, took, id, token, onFailure )` |
| Dart    | `relay.hold( true )` | `relay.holding` | `Relay.Wait( line, where, took, id, token, onFailure )` |
| Python  | `relay.hold( True )` | `relay.holding` | `Server.Relay.wait( line, where, took, id, token, on_failure )` |
| TypeScript, Node | `relay.hold( true )` | `relay.holding` | `Relay.Wait( line, where, took, id, token, onFailure )` |

</details>

```csharp
// C#：中継で出会った各接続は、プログラムのサービスに渡る
var relay = Network.TCP.Server.Relay.Wait( "Fx2pL8wNq7Rk3mZa👉router.example.org:40000👉", r => Console.WriteLine( $"connect to {r}" ), socket => serve( socket ) );
```

<a id="directly-when-the-two-can"></a>
#### 両者が可能な場合は直接

クライアントもランタイムのプログラムである場合、トラフィックは中継を通る必要がありません。サーバーはトークン（クライアントが接続文字列にすでに持っているバイト）を使って待機します。クライアントは同じトークンでサーバーに発信し、次のことが行われます：

1. 各側は、自分に到達できる場所を見つけます：中継での STUN、自分の LAN、自分の IPv6 を使います。
2. クライアントは中継を通じてサーバーを呼び出します。
3. 両側が互いに発信します：IPv6 を通じて、LAN 内で、公開アドレスに対して発信します。

両側は最大 2.5 秒（パラメーター `wait`）の間、互いに発信します。この時間内に直接接続が確立されない場合、または発信先がない場合、クライアントは中継でサーバーと待ち合わせます。

各接続は、どの経路で来たかに関係なく、トークンで始まります。サーバーは、トークンを持ってきた最初の接続を採用します。

<details>
<summary>各言語での直接発信</summary>

| ランタイム | サーバー | クライアント：ソケット | クライアント：その上のセッション |
|:--------|:-----------|:---------------------|:----------------------------|
| C#      | `host.bind( line, where, id, token )` | `Network.TCP.Server.Relay.Dial( host, port, token )` | `client.Connect( relay, port, token, timeout, cb )` |
| Java    | `host.bind( line, where, id, token )` | `Network.TCP.Server.Relay.dial( host, port, token )` | `client.connect( relay, port, token, timeout, cb )` |
| Rust    | `server.bind_relay( line, where_, id, Some( token ) )` | `relay::dial( host, port, token, wait, first )` | `client.connect_relay( relay, port, token, timeout, cb )` |
| C++     | `server.bind( line, where, id, token )` | `relay::dial( host, port, token )` | `client.connect_relay( relay, port, token, timeout, cb )` |
| C       | `…Server·bind_relay( …, token, token_n, &relay, &err )` | `adhoc·network·TCP·Relay·dial( host, port, token, n, wait_ms, first, &socket, &err )` | `adhoc·network·TCP·client·Client·connect_relay( &client, relay, n, port, token, n, timeout_ms, cb )` |
| Swift   | `server.bind( line, where_, id, token )` | `Relay.dial( host, port, token )` | `client.connect_relay( relay, port, token, timeout_ms, cb )` |
| Go      | `s.BindRelay( line, where, id, token )` | `Network.RelayDial( host, port, token, wait, first )` | `client.ConnectRelay( relay, port, token, timeout )` |
| Dart    | `NetworkIO.bindRelay( server, line, where, id, token )` | `Relay.Dial( host, port, token )` | `NetworkIO.relayConnector( token )` を使う `Network.TCP_Client`、接続先は `relay:port` |
| Python  | `server.bind_relay( line, where, id, token )` | `Server.Relay.dial( host, port, token )` | `client.connect_relay( relay, port, token, timeout_ms, cb )` |
| TypeScript, Node | `server.bind( line, where, id, token )` | `Relay.Dial( host, port, token )` | `client.connectRelay( relay, port, token, timeout )` |

</details>

```csharp
// C#：サーバー、そのトークンはクライアントが知っている
server.bind( "Tr7kQ2xZp4Lm9sWd👉router.example.org:40000👉", relay => Console.WriteLine( $"connect to {relay.point}:{relay.port}" ), null, token );
// クライアント：可能なら直接、そうでなければ中継経由
client.Connect( "router.example.org", 41933, token, 30_000, ( channel, error ) => { } );
```

- ✓ 良い例：アドレスを渡すのと同じように、クライアントの接続文字列でトークンを渡します。接続文字列を持つクライアントは、どれでも呼び出しができます。中継は、そのトークンの鍵でノックするサーバーにだけ呼び出しを送ります。
- ✗ 悪い例：トークンをパスワードとして使う。トークンは各接続の開始時に暗号化されずに送られます。誰が誰であるかは、接続の Noise が証明します。
- ✗ 悪い例：ページが直接呼び出すことを期待する。ブラウザーには UDP がないため、ほかのクライアントと同じように中継を通じて接続します。

<a id="banning-an-address-for-a-time"></a>
### アドレスを一定時間アクセス禁止にする

自分のプログラムは、接続の向こうにいる当事者を一定時間遠ざけることができます。理由は自分で決めます。たとえば：

- 連続して失敗するログイン
- 攻撃だと判断したリクエスト
- ポートのプロトコルを話さないピア
- 業務上の規則

アクセス禁止にするには、接続に対して 1 回呼び出しを行います。呼び出しはすべての言語で同じです：

```text
connection.ban( seconds )
```

`ban` は接続の外部側（`External`）の関数です。受け取るのは時間だけで、その他の値はすべて接続自身から取得します。アクセス禁止は、サーバー上で 1 回だけ構成します：ルーターが待ち受けるアドレスと、署名に使うトークンを与えます。

```text
server.ban = Ban( router, token )
```

アクセス禁止を行うのは**サーバーではなくルーター**です：

- サーバーは、1 つのデータグラムで接続をルーターに伝えます。
- ルーターは、それが誰の接続かを見つけ、そのアドレスから以降に届くすべてのものを、すべてのポートで、指定された時間だけ破棄します。その後、ルーターはそのアドレスを忘れます。このため、アクセス禁止を解除する必要はありません：アクセス禁止は自動的に終わります。

**サーバーは、アクセス禁止にする相手を指定しません。** NAT、中継、トンネルの背後では、サーバーにピアの本当のアドレスが見えるとは限りません。ルーターにはそれが見えます：接続はルーターを通り、ルーターの接続テーブルが本当の送信元を保持しているからです。

サーバーは、自分に見えるとおりに接続を指定します：自身のアドレスとポート、ピアのアドレスとポートです。ルーターは接続をこのキーで保持しているので、見つかるのはその 1 つの接続だけか、何も見つからないかのどちらかです。ルーターがテーブル内の送信元をアクセス禁止にするのは、その送信元が自分のネットワークのアドレスではなく、外部のアドレスである場合だけです。

ランタイム自身は、どのアドレスもブロックしません：アドレスの集合を持たず、接続を受け入れるときに誰も拒否しません。それはルーターの仕事です。ルーターはすべてのポートに対して同時にそれを行い、サーバーにコストはかかりません。

アクセス禁止は、設定するまでオフです。アクセス禁止はポリシーだからです：NAT の 1 つのアドレスの背後に、多くのユーザーがいることがあります。

**ルーター側。** ファイル `adhoc-ban.sh` は、どの言語でも同じもので、生成されたコードの `lib` フォルダー内の、ネットワークコードの隣にあります。これをルーター上で root として実行します。このファイルは次の項目をインストールします：

- 要素がタイムアウトする nftables のテーブル
- サーバーからのデータグラムを受け取るリスナー
- 両方を維持するサービス
- コマンド `adhoc-ban`

ルーターは、OpenWrt デバイス、または nftables を備えた任意の Linux マシンです。ルーターはサーバーの手前にあるマシンです。サーバーのマシンが公開アドレスを持つ場合は、そのマシン自身です。

```text
ssh root@router 'cat > /tmp/adhoc-ban.sh && sh /tmp/adhoc-ban.sh install from=192.168.1.10' < lib/adhoc-ban.sh
```

`from` はサーバーのマシンで、リスナーはこのマシンからのデータグラムだけを受け取ります。スクリプトは 16 進数 32 桁のトークンを出力します：同じトークンをサーバーに与えます。その後は、ルーター上で次のコマンドを使います：

| コマンド                         | 動作                                                                |
|:---------------------------------|:--------------------------------------------------------------------|
| `adhoc-ban list`                 | 現在アクセス禁止中のアドレスと、それぞれの残り時間を表示する |
| `adhoc-ban unban <address>`      | 期限の前に、アドレスのアクセスを再び許可する                            |
| `adhoc-ban ban <address> [s]`    | 1 つのアドレスを手動でアクセス禁止にする                                           |
| `adhoc-ban status`               | リスナーが動作しているかどうかと、アクセス禁止中のアドレスの数を表示する  |
| `adhoc-ban uninstall`            | ルーターからすべてを削除する                                  |

LuCI を備えた OpenWrt では、ページ **Services → AdHoc Ban** に同じ一覧が表示されます。このページには、アドレスのアクセスを再び許可するボタンがあります。

**`ban( seconds )` の動作。** 1 つのデータグラムを送信し、待ちません：

- I/O スレッドをブロックしません。
- ルーターの応答を読みません。
- 送信に失敗した場合は、データグラムを通知なしで破棄します。

戻り値は、データグラムを送信したかどうかです。次の場合は `false` を返し、何もしません：

- サーバーにアクセス禁止が設定されていません。
- サーバーのどのリスナーもその接続を受け入れていないため、接続はルーターを通って入ってきていません。たとえば、この側が接続を発信した場合、接続が中継でピアと出会った場合、この側がトンネルの端である場合です。
- `seconds` が 1 未満です。

アクセス禁止は最長 1 時間です。`seconds` がそれより大きい場合、ルーターはアクセス禁止を 3600 秒に短縮します。

この呼び出しは、クローズハンドラーと障害ハンドラーの中でも動作します。接続は、受け入れ時の 4 つの値を整数として保持しているからです。

**サーバーの設定**は、型 `Ban` の `ban` です。次のメンバーがあります：

- `router`：ルーター上のリスナーのアドレスと UDP ポート
- `token`
- `seconds` と `told`：ランタイムが自ら要求するアクセス禁止のためのもの（下記を参照）

**ランタイム自身による場合。** 設定の `seconds` が 0 より大きい場合（既定値は 0）、ランタイムは同じ `ban` を自ら呼び出します。ランタイムがこれを行うのは、ランタイムだけが見ることのできる場合です：ポートのプロトコルを話さないピアです。これは、サーバーが受け入れた接続で、プロトコルが始まる前に当てはまります。そのとき、リスナー `told` は、自分のログのために接続と理由を受け取ります：

| 理由           | 届いたもの                                                                                        |
|:---------------|:--------------------------------------------------------------------------------------------------|
| `NoHost`       | 多重化ポートで、最初のバイトがプロトコルのどのホストも指定していない                                |
| `NotWebSocket` | WebSocket ポートで：アップグレードではないリクエスト                                             |
| `NotTls`       | TLS ポートで：TLS ではないバイト、またはピアがアラートなしで中断したハンドシェイク        |

- ✓ 良い例：何も送信しなかった接続は、アクセス禁止にならないと考える。開いて閉じるだけの接続や、ハンドシェイクの時間が終わるまで何も送らない接続は、ポートのチェックのように見えます。
- ✓ 良い例：自分のアドレスは安全だと考える。ルーターがアクセス禁止にするのは外部のアドレスだけです。また、ルーターは、決してアクセス禁止にしないアドレスの一覧（`install` の `never=`）も受け付けます。
- ✗ 悪い例：プロトコルが始まった後に、ランタイムがアクセス禁止を要求すると考える。誤ったフレーム、解析できない pack、失敗した Noise ハンドシェイクにどう対処するかは、自分のプログラムが決めます。ピアがアラートで終えた TLS ハンドシェイクも同じです。これには `ban` を使います。
- ✗ 悪い例：ルーターを待つ。待ち受けるルーターがない場合、何もアクセス禁止にならず、それ以外も何も変わりません。障害はこれまでどおり自分のハンドラーに届きます。言語が許す場合、障害は理由を型として持ちます。アクセス禁止中のアドレスを見るには、ルーター上で確認します。

<details>
<summary>各言語のアクセス禁止の呼び出し</summary>

| ランタイム       | アクセス禁止の要求                              | 設定                                                      | サーバーへの指定                                         |
|:-----------------|:------------------------------------------------|:----------------------------------------------------------|:---------------------------------------------------------|
| Java             | `ext.ban( seconds )`                            | `new Network.TCP.Ban( router, token, seconds, told )`     | `server.ban = ban`                                       |
| C#               | `ext.ban( seconds )`                            | `new Network.TCP.Ban( router, token, seconds, told )`     | `server.ban = ban`                                       |
| TypeScript、Node | `ext.ban( seconds )`                            | `new Network.Ban( "address:port", token, seconds, told )` | `server.ban = ban`                                       |
| Rust             | `ext.ban( seconds )`                            | `Ban::new( router, token ).seconds( n ).told( f )`        | `Builder::ban( ban )`                                    |
| Go               | `ext.Ban( seconds )`                            | `&Network.Ban{ Router, Token, Seconds, Told }`            | `server.Ban = ban`                                       |
| C++              | `ext.ban( seconds )`                            | `Network::Ban{ router, token, seconds, told }`            | `Builder::ban( ban )`                                    |
| C                | `adhoc·Connection·External·ban( ext, seconds )` | 構造体 `adhoc·network·Ban`                                | `adhoc·network·TCP·server·Builder·ban( &builder, &ban )` |
| Python           | `Server.ban( connection, seconds )`             | `Ban( "ip:port", token, seconds, told )`                  | `Server( …, ban = ban )`                                 |
| Swift            | `ext.ban( seconds )`                            | `Ban( router, ( hi, lo ), seconds, told )`                | `Builder.ban( ban )`                                     |
| Dart             | `ext.ban( seconds )`                            | `Ban( ( address: …, port: … ), token, seconds, told )`    | `server.ban = ban`                                       |

`ext` は、各ランタイムが与える、接続の外部側です。ランタイムの理由は `Ban.Reason` です（Rust、Go、Dart では `BanReason`）。TypeScript と Dart には `NoHost` がありません：これらの言語では、多重化ポートの最初のバイトは自分のコードに渡されます。Python では、生成された接続がまだ外部側を提供しないため、呼び出しは接続を受け取ります。`told` は、独自の `ban( seconds )` を持つ `External` を受け取ります。

</details>

<details>
<summary>ワイヤー上のデータグラム</summary>

データグラムは整数だけからなる 55 バイトで、各整数は上位バイトが先です：`token 16 | own address 16 | peer address 16 | own port 2 | peer port 2 | seconds 2 | protocol 1`。

- アドレスは常に 16 バイト、つまり 64 ビット整数 2 つです。IPv4 アドレスは、IPv4 射影アドレス `::ffff:a.b.c.d` として送られます。
- 自身のアドレスがすべてゼロの場合、サーバーが自身のアドレスを知ることができなかったことを意味します。その場合、ルーターは他の 3 つの値で接続を見つけます。
- プロトコルは、TCP では `6`、UDP では `17` です。
- ルーターがアクセス禁止にする時間は最長 1 時間です。ルーターは 1 バイトで応答します：アドレスがルーターの集合にある場合は `1` です。
- ルーターは IPv6 アドレスを、そのアドレスを含む /64 としてアクセス禁止にします。

</details>

<a id="encryption-and-authentication"></a>
## 暗号化と認証

*各言語のランタイムライブラリが、接続、セッション、1 つのメッセージを保護するために提供するツール。各ツールについて：それが防ぐ当事者と、シナリオごとの有効にする方法。Noise は記述に書き（接続上の `[Noise]`）、その鍵は自分のコードが生成された region で与えます。TLS と `Chain.Pack` も、ホストが待ち受けるときや発信するときに、自分のコードが選びます。すべての言語のすべてのメンバー名は[ネットワーク構成](#network-configurations)にあります。*

バイトは端から端までバイナリのままです。ランタイムは、自分の pack がシリアル化されたバッファーを封印し、受信したバイトを受信バッファー内でその場で開きます。テキスト形式もオブジェクトへのコピーもなく、暗号化は接続ごとに独自のバッファーを持ちません。

<a id="what-the-runtime-brings"></a>
### ランタイムが提供するもの

| ツール                                       | 構成要素                                                   | 保護するもの                                                                     | 有効にする方法                                                            |
|:---------------------------------------------|:-----------------------------------------------------------|:---------------------------------------------------------------------------------|:--------------------------------------------------------------------------|
| **TLS 1.3**                                  | [BoringSSL](https://boringssl.googlesource.com/boringssl/) 上の [TLS 1.3、RFC 8446](https://www.rfc-editor.org/rfc/rfc8446)（Go：[`crypto/tls`](https://pkg.go.dev/crypto/tls)。TypeScript：プラットフォームの TLS。Node では [`node:tls`](https://nodejs.org/api/tls.html)） | TLS を終端する当事者までのソケット。証明書がサーバーを証明します。 | クライアント：`wss://`、`Chain.tls(host, alpn)`、`connectTls(…)`。サーバー：`Chain.tlsServer(pem, pem)` |
| **接続上の Noise**：NK、IK、XX、KK           | [Noise Protocol Framework、リビジョン 34](https://noiseprotocol.org/noise.html)：[X25519](https://www.rfc-editor.org/rfc/rfc7748)、[ChaCha20-Poly1305](https://www.rfc-editor.org/rfc/rfc8439)、[SHA-256](https://csrc.nist.gov/pubs/fips/180-4/upd1/final)（`Noise_*_25519_ChaChaPoly_SHA256`）。[Noise の内部](#inside-noise)を参照してください。 | 端から端までの接続全体。TLS 終端装置を経由する場合も保護します。鍵が各側を証明します。 | 記述内の接続上の `[Noise]` と、region「The keys of Noise」 |
| **UDP 上の Noise**                           | 同上。Noise は各データグラムのペイロードをその場で封印します。 | 各データグラム。Noise は、偽造、破損、リプレイされたデータグラムを破棄します。 | `[UDP]` 接続上の、NK、IK、KK のいずれかを指定した `[Noise]`              |
| **トンネル内の Noise**                       | 同上。仮想接続のフレームの内部で動作します。               | 中継を経由する対話。中継は、読み取りも変更もできないレコードを転送します。 | `VirtuallyConnects` 上の `[Noise]` と、region「The keys of Noise of the tunnel」 |
| **`[ChaCha20]` ステージ**                    | [ChaCha20、RFC 8439](https://www.rfc-editor.org/rfc/rfc8439)、タグなし | 事前に設定した鍵による、pack、フィールド、ストリームの内容。機密性のみ。 | 記述内の属性と、セッションまたはトンネルのキーリング内の鍵 |
| **`Chain.Pack`**                             | [X25519](https://www.rfc-editor.org/rfc/rfc7748)、[HKDF](https://www.rfc-editor.org/rfc/rfc5869)、[ChaCha20-Poly1305](https://www.rfc-editor.org/rfc/rfc8439)、[Ed25519ph](https://www.rfc-editor.org/rfc/rfc8032#section-5.1) | 接続なしの 1 つのバッファー：ストア内、キュー内、または任意のホストが運ぶもの | 自分のコード：`pair`、`signedBy`、`signerOf`、`seal`、`open`             |
| **鍵**                                       | `X25519.keyPair`、`Crypto.ed25519KeyPair`                  | -                                                                                | 自分のコード、1 回だけ                                                    |

<details>
<summary>標準とその公式の情報源</summary>

各ツールの標準と、それぞれの公式の情報源へのリンクです：

| 標準                                                                                                  | 定義する内容                                                        | AdHoc での用途                                                       |
|:------------------------------------------------------------------------------------------------------|:--------------------------------------------------------------------|:---------------------------------------------------------------------|
| [TLS 1.3、RFC 8446](https://www.rfc-editor.org/rfc/rfc8446)                                          | TLS プロトコル：ハンドシェイク、レコード、KeyUpdate、`close_notify` | `wss://`、`Chain.tls`、`Chain.tlsServer`、`connectTls`               |
| [Noise Protocol Framework、リビジョン 34](https://noiseprotocol.org/noise.html)                      | ハンドシェイクパターン、トークン、ハンドシェイクの処理規則          | 接続上、UDP 上、トンネル内の Noise                                   |
| [X25519、RFC 7748](https://www.rfc-editor.org/rfc/rfc7748)                                           | Curve25519 上の Diffie-Hellman（DH）、32 バイトの鍵                 | Noise の各 DH、`X25519.keyPair`、`Chain.Pack` のペア                 |
| [ChaCha20 と Poly1305、RFC 8439](https://www.rfc-editor.org/rfc/rfc8439)                             | 暗号と、16 バイトのタグを付けた暗号                                 | Noise のレコードとデータグラム、`Chain.Pack`、`[ChaCha20]` ステージ  |
| [SHA-256、FIPS 180-4](https://csrc.nist.gov/pubs/fips/180-4/upd1/final)、[HMAC、RFC 2104](https://www.rfc-editor.org/rfc/rfc2104)、[HKDF、RFC 5869](https://www.rfc-editor.org/rfc/rfc5869) | ハッシュ、ハッシュに基づく MAC、鍵の導出 | Noise のハッシュとすべての鍵、`Chain.Pack` のペアの鍵 |
| [Ed25519ph、RFC 8032](https://www.rfc-editor.org/rfc/rfc8032#section-5.1)                            | 署名                                                                | `Chain.Pack`：`signedBy`、`signerOf`、`Crypto.ed25519KeyPair`        |
| [WebSocket、RFC 6455](https://www.rfc-editor.org/rfc/rfc6455)                                        | アップグレード、フレーム、クライアントのマスク                      | TLS の下と上の WebSocket トランスポート                              |

</details>

すべてのツールはすべての言語にあり、ワイヤー上のバイトはすべての言語で同じです。たとえば、TypeScript の Noise クライアントは、Rust の Noise サーバーに接続できます。これらのツールをどれも使わないホストは、暗号ライブラリを読み込みません。

![例となるシステム。ブラウザーは wss:// で Cloudflare を経由してエッジサーバーに接続し、その内側で Noise を使います。アプリは TCP 上で Noise を使って接続します。デバイスは UDP 上で Noise NK を使って接続します。エッジは Noise KK でバックエンドに接続します。トンネルはデバイスからエッジを経由してバックエンドまで通り、その内側で Noise を使います。バックエンドは、パートナーの API に TLS だけで接続します。バックエンドは監査者に向けて Chain.Pack でメッセージを封印し、その間にあるストアはそのメッセージを読み取れません。](docs/img/dev-28-tools-map.ja-JP.svg)

<a id="who-sees-what"></a>
### 誰に何が見えるか

レイヤーはワイヤーから積み重なります。各レイヤーは、異なる当事者の間で封印されます：

![左から右に 5 つの当事者：クライアント、回線、TLS 終端装置、中継ホスト、遠端のホスト。TLS はクライアントから終端装置まで通ります。Noise はクライアントから終端装置を経由して中継まで通り、その後、次のホップを通ります。トンネル内の Noise は端から端まで通ります。グリッドは 5 つの構成を示します：通常の TCP、TLS、Noise、TLS と Noise、トンネル内でも Noise。各構成について、回線、終端装置、中継が、すべてのバイトを読み取るか、封印されたバイトを見るかを示します。](docs/img/dev-28-who-reads.ja-JP.svg)

この表は、各構成で各当事者が何をできるかを示します。図には示されていない攻撃も示します：

| 誰が                                                                 | 通常の TCP | TLS                    | Noise                        | TLS + Noise                  |
|:---------------------------------------------------------------------|:----------|:-----------------------|:-----------------------------|:-----------------------------|
| 読み取りを行う、回線上の当事者（Wi-Fi、プロバイダー）                | すべて読み取る | 封印済み          | 封印済み                     | 封印済み                     |
| バイトを変更する、またはサーバーになりすます、回線上の当事者         | できる    | できない：証明書       | できない：固定した鍵         | できない                     |
| TLS 終端装置：Cloudflare、nginx、ロードバランサー                    | すべて読み取る | **すべて読み取る** | 封印済み                     | 封印済み                     |
| 仮想接続の 2 つの端の間にある中継ホスト                              | すべて読み取る | すべて読み取る    | トンネル内で Noise が動作しない場合、すべて読み取る | 同上  |
| 後でサーバーの秘密鍵を盗み、トラフィックを記録していた当事者         | -         | 開けない               | 開けない                     | 開けない                     |
| 現在サーバーの秘密鍵を持つ当事者                                     | -         | サーバーになりすませる | サーバーになりすませる       | サーバーになりすませる       |

各ハンドシェイクは一時鍵を作ります。このため、後で盗まれた秘密鍵では、それより前に記録されたトラフィックを開けません。この性質は前方秘匿性です。TLS とすべての Noise パターンがこの性質を提供します。`Chain.Pack` は例外です。ハンドシェイクがないからです（[1 人の読み手に向けて封印されたメッセージ](#a-message-sealed-for-one-reader)）。

どの構成でも、次の情報は隠せません：

- アドレスとポート
- タイミング
- 送信されるデータのおおよその量

TLS 上では、証明書のホスト名は暗号化されません。多重化ポートでは、TLS は最初のバイトを他のバイトと一緒に暗号化します。TLS がない場合、このバイトは暗号化されません：`[Noise]` のハンドシェイクはこのバイトの後に始まります（[多重化されたソケットの最初のバイト](#the-first-byte-of-a-multiplexed-socket)を参照してください）。

<a id="noise-in-the-description"></a>
### 記述内の Noise

Noise は接続のチェーンのステージであり、常に最後のステージです。Noise は、記述内の接続のインターフェイスに書きます：

```csharp
[Noise]                                                        // XX：どちらの端も事前に相手を知らない
interface PeerLink : Connects<Participant, Participant> { /* … */ }

[Zstd, Noise(NoiseAttribute.Pattern.KK)]                       // 圧縮してから封印する。両端が互いを知っている
interface EdgeToBackend : Connects<Edge, Backend> { /* … */ }

[Noise(NoiseAttribute.Pattern.IK, NoiseAttribute.Pattern.KK)]  // 2 つのパターン：region が接続ごとに 1 つを選ぶ
interface DeviceLink : Connects<Device, Edge> { /* … */ }
```

- **置く場所：** `Connects<L, R>`（TCP、WebSocket、UDP）上と、`VirtuallyConnects<L, R, PATH>`（端から端までの pack のトンネル）上。`[UDP]` 接続では、NK、IK、KK だけを使います。ハンドシェイクが最初の 2 つのデータグラムで送られるからです。
- **開始する側：** 発信する端がハンドシェイクの最初のメッセージを書き、受け入れる端が応答します。トンネルでは、トンネルを開く端が開始します。
- **暗号は 1 つ：** `[Noise]` 自身が ChaCha20-Poly1305 で暗号化します。その隣に `[ChaCha20]` や `[Envelope]` を置かないでください。また、接続上を送られる pack やフィールドに `[ChaCha20]` を置かないでください。`[ChaCha20]` がそれらをもう一度暗号化することになるからです。
- **`[Resumable]` と併用する場合：** `[Noise]` は接続に残り、チェーンの他のステージは pack に置かれます。
- **TLS はコードに残ります**（`wss://`、`Chain.tls`、`chooseChain`）。Noise は TLS の内側に入ります。
- **鍵がなければ接続もありません。** `[Noise]` 接続の region が鍵を与えない場合、接続は拒否され、暗号化されていないバイトは 1 つも送られません。`[Noise]` を持つ接続には、Noise なしのモードはありません。

<details>
<summary>agent のエラーメッセージ</summary>

| 書いた内容                                                    | AdHocAgent が停止するときのメッセージ                                                                    |
|:--------------------------------------------------------------|:---------------------------------------------------------------------------------------------------------|
| 接続上の `[Noise, Zstd]`                                      | 「… has stages after the Noise …: Noise is the last stage, at the wire end … Write it last: [..., Noise].」 |
| `[UDP]` 接続上の `[Noise]`（XX）                              | 「The Noise … on the [UDP] connection … takes the pattern XX … Choose NK, IK or KK: [Noise(NoiseAttribute.Pattern.IK)].」 |
| `[ChaCha20, Noise]`                                           | 「… has two ciphers: 'Noise' … and 'ChaCha20' … Choose one of the two: [..., ChaCha20] - the keys set up in advance, or [..., Noise] - the keys agreed.」 |
| `[Noise]` を経由する pack またはフィールド上の `[ChaCha20]`    | 「The pack … goes over the connection … encrypted by Noise ( [Noise] of its chain ): [ChaCha20] on it ciphers it a second time … remove [ChaCha20] …」 |
| pack またはフィールド上の `[Noise]`                           | 「The Noise … is on …: Noise encrypts the stream of a connection, its handshake first … A pack or a field has no handshake of its own.」 |
| バイトのトンネル上の `[Noise]`                                | 「The Noise … is on the tunnel of bytes …: its bytes go as the code gives them, with no session to make a handshake in. …」 |

</details>

<a id="the-keys-of-noise"></a>
### Noise の鍵

ハンドシェイクの静的な鍵は、各ホストの生成された接続の region「The keys of Noise」で、自分のコードが与えます。ランタイムは、接続がソケットを得るたび（受け入れ、接続、再接続）に、ハンドシェイクの前にこの region を呼び出します。region は接続（そのアドレス、そのソケット）を参照し、鍵を返します。既定では、region は鍵を返さず、接続は拒否されます。

| 接続の `[Noise]`            | region の戻り値（Java）                                               | region の戻り値（Rust）                                       |
|:----------------------------|:----------------------------------------------------------------------|:--------------------------------------------------------------|
| 1 つのパターン              | `new byte[][]{ secret, peer }`                                        | `Some( ( secret, peer ) )`                                    |
| 複数のパターン              | `new Object[]{ org.unirail.Noise.NK.PATTERN_IK, secret, peer }`       | `Some( ( crate::lib::noise::PATTERN_IK, secret, peer ) )`     |
| 鍵なし：拒否                | `null`                                                                | `None`                                                        |

`secret` はこの端の X25519 秘密鍵で、`peer` は遠端の公開鍵です。各鍵は 32 バイトです。他の言語は、同じ値をそれぞれの型で返します。TypeScript と Dart では、`undefined` が接続を拒否します。

Python では、region は C コードのもので、`gen/<connection>/Connection.c` にあります。Python には、これらの鍵のための独自の API はありません。

すべての言語の生成されたコードで、region「The keys of Noise」は接続の関数 `noise_keys` 内にあります。region「The key the far end proved」は `noise_peer` 内に、region「A socket without Noise」（下記）は `noise_off` 内にあります。図ではこれらの関数名を使います。`#endregion >` の後のテキスト（たとえば `ÿÿ.NoiseKeys`）は、region の UID です。

パターンによって、各端が与える鍵が決まります：

| パターン | 発信する端                                            | 受け入れる端         |
|:--------|:------------------------------------------------------|:---------------------|
| NK      | `peer`：発信先の端の公開鍵                            | `secret`             |
| IK      | 両方：自分の `secret` と遠端の公開鍵                  | `secret`             |
| XX      | `secret`                                              | `secret`             |
| KK      | 両方                                                  | 両方                 |

ランタイムは、端が使わない鍵を読みません。このため、接続の発信と受け入れの両方を行うホストは、両方の鍵を与えます。

<details>
<summary>例：ファイルから読み取る鍵（Java と Rust）</summary>

```java
// Java、自分のコード：鍵。起動時に 1 回、このホストのユーザーだけが読めるファイルから読み取る
final class Keys {
    static final byte[] SECRET         = read( "EDGE_SECRET_FILE" );
    static final byte[] BACKEND_PUBLIC = read( "BACKEND_PUBLIC_FILE" );

    static byte[] read( String variable ) {
        try { return Files.readAllBytes( Path.of( System.getenv( variable ) ) ); }
        catch( IOException e ) { throw new UncheckedIOException( e ); }
    }
}
```

```java
// Java、Edge の生成された EdgeToBackend.Connection：KK、両方の鍵
//#region > The keys of Noise
    return new byte[][]{ Keys.SECRET, Keys.BACKEND_PUBLIC };
//#endregion > ÿÿ.NoiseKeys
```

```rust
// Rust、自分のコード
pub static SECRET: LazyLock<[u8; 32]> = LazyLock::new( || read( "EDGE_SECRET_FILE" ) );
pub static BACKEND_PUBLIC: LazyLock<[u8; 32]> = LazyLock::new( || read( "BACKEND_PUBLIC_FILE" ) );

fn read( variable: &str ) -> [u8; 32] {
    let path = std::env::var( variable ).expect( variable );
    std::fs::read( path ).expect( variable ).try_into( ).expect( "an X25519 key of 32 bytes" )
}
```

```rust
// Rust、生成された gen/edge_to_backend/connection.rs：同じ region
//#region > The keys of Noise
            Some( ( *keys::SECRET, *keys::BACKEND_PUBLIC ) )
//#endregion > ÿÿ.NoiseKeys
```

</details>

**複数のパターン。** `[Noise(NoiseAttribute.Pattern.IK, NoiseAttribute.Pattern.KK)]` の場合、region が接続ごとにパターンを選びます。region は、ハンドシェイクの前に両端が知っているデータ（たとえばアドレスやポート）から選びます。両端は、1 つの接続に対して同じパターンを与える必要があります。region が `[Noise]` にないパターンを返した場合、接続は拒否されます。

```java
// Java、エッジ：ローカルネットワークのホストには事前に鍵を配布済み、それ以外のホストは自身の鍵を証明する
//#region > The keys of Noise
    return Lan.contains( ext )
           ? new Object[]{ org.unirail.Noise.NK.PATTERN_KK, Keys.SECRET, Lan.publicKeyOf( ext ) }
           : new Object[]{ org.unirail.Noise.NK.PATTERN_IK, Keys.SECRET, null };
//#endregion > ÿÿ.NoiseKeys
```

**遠端が証明した鍵。** XX と IK では、端はハンドシェイクから遠端の鍵を得ます。region「The key the far end proved」は、pack が 1 つも送信される前にこの鍵をチェックします。region が `false` を返すと、ハンドシェイクは失敗し、接続は終了します。

- IK では受け入れる端が鍵を得て、XX では両端が鍵を得ます。NK と KK には、この region はありません。
- 既定では、region はすべての鍵を受け入れます。region が鍵をチェックしない場合、経路上のどの当事者も中間に入ることができます。その当事者は、各端と別々にハンドシェイクを行うことができます。

```java
// Java
//#region > The key the far end proved
    return Devices.knows( key );
//#endregion > ÿÿ.NoisePeer
```

```rust
// Rust
//#region > The key the far end proved
            devices::knows( key )
//#endregion > ÿÿ.NoisePeer
```

ハンドシェイクの後、証明された鍵は接続の `peerKey` です（[言語ごとの発信と待ち受け](#dialing-and-listening-language-by-language)）。

**Noise なしのソケット。** 1 つのホストが、同じ接続を 2 つの方法で得ることがあります：

- インターネットから直接得る方法。この場合は Noise が接続を保護します。
- すでに暗号化を行うコンポーネント（Cloudflare トンネル、VPN）を経由して得る方法。この場合、2 つ目の暗号はコストを増やすだけです。

ランタイムは、ソケットごとに、「The keys of Noise」より先に region「A socket without Noise」（関数 `noise_off`）を呼び出します。region が `true` を返した場合、このソケットは暗号化されません。ランタイムはこのソケットに Noise の状態を作らず、「The keys of Noise」を呼び出しません。既定では、region は `false` を返します：すべてのソケットが暗号化され、鍵を返さない「The keys of Noise」は引き続き接続を拒否します。

方法ごとに別のポートを割り当てます。受け入れる端は、自身のソケットのポートで判断します。これはアドレスからの推測ではなく、事実です。発信する端は、発信先のアドレスで判断します。

<details>
<summary>各言語のローカルアドレス</summary>

| 言語       | ソケットのこちら側のアドレス                                                    |
|:-----------|:--------------------------------------------------------------------------------|
| Java       | `ext.local()`：`InetSocketAddress`。ソケットがない場合は `null`                 |
| C#         | `ext.local()`：`IPEndPoint`。ソケットがない場合は `null`                        |
| TypeScript | `ext.local?.()`：`{ address, port }`。Node は提供しますが、ブラウザーは提供しません。 |
| Dart       | `ext.local()`：`( address, port )`                                              |
| Go         | `Connection.Local( ext )`：`net.Addr`                                           |
| Rust       | `ext.local()`：`Option<SocketAddr>`                                             |
| Swift      | `ext.local()`：`std.net.SocketAddr?`                                            |
| C++        | `ext->local()`：`std::optional< mio::Address >`                                 |
| C          | `adhoc·network·TCP·external_connection·ExternalConnection·local( ext, &at )`    |

</details>

```java
// Java、サーバー：8443 はインターネットから直接クライアントを受け付け、Noise を使う。8691 はこのマシン上のトンネルデーモン用で、デーモンが自ら暗号化する
//#region > A socket without Noise
    final InetSocketAddress at = ext.local();
    return at != null && at.getPort() == 8691;
//#endregion > ÿÿ.NoiseOff
```

```rust
// Rust、同じ処理
//#region > A socket without Noise
        ext.local( ).is_some_and( | at | at.port( ) == 8691 )
//#endregion > ÿÿ.NoiseOff
```

ソケットの両端は、同じ判断をする必要があります：Noise なしのポートに発信する端も `true` を返します。片方の端だけが Noise を使う場合、ソケットは最初のバイトで失敗します。遠端が想定していないバイトを読むからです。

- ✗ region にバイトとして書き込まれた鍵：自分のリポジトリに入ってしまいます。
- ✓ ホストのユーザーだけが読めるファイル、環境、またはシークレットストアから読み取った鍵。
- ✗ 生成されたままの region「The keys of Noise」：すべての接続が拒否されます。
- ✓ 上の表の形式による、この端の鍵。
- ✗ すべての鍵を受け入れる「The key the far end proved」を持ち、後でもチェックを行わない XX。
- ✓ この region での鍵のチェック、または `peerKey` で判断するログイン。
- ✗ 遠端のアドレスで選んだ Noise なしのソケット。トンネルデーモンと、そのマシン上の他のすべてのプログラムは、同じアドレスから来ます。
- ✓ Noise なしの方法のための別のポート。このポートは、その方法を暗号化するコンポーネントにだけ開放します。同じマシン上のトンネルデーモンの場合は、このポートを `127.0.0.1` にバインドします。

トンネルにも、独自の同じ 2 つの region があります：

- 「The keys of Noise of the tunnel」
- 「The key the far end of the tunnel proved」

[トンネル上の変換チェーン](#transform-chains-over-a-tunnel)を参照してください。

<a id="keys-what-to-make-and-where-to-keep-them"></a>
### 鍵：何を作り、どこに保管するか

| 鍵                          | サイズ                  | 秘密鍵を保持する側   | 公開鍵を受け取る側                    | 作成方法                                 |
|:----------------------------|:------------------------|:---------------------|:--------------------------------------|:-----------------------------------------|
| ホストの Noise 鍵（X25519） | 秘密 32、公開 32 | その鍵が識別するホスト | その鍵を固定する各端。この鍵は秘密ではありません。 | `X25519.keyPair(secret, pub)` |
| クライアントの Noise 鍵     | 秘密 32、公開 32        | クライアント         | KK の場合はサーバー。IK と XX はこの鍵を証明します。 | 同上                         |
| 署名鍵（Ed25519）           | 秘密 64、公開 32        | 作成者               | チェックを行う各読み手                | `Crypto.ed25519KeyPair(secret, pub, null)` |
| TLS 証明書                  | PEM チェーンと鍵        | サーバー             | TLS ハンドシェイクを通じて、すべての当事者 | 認証局                              |

鍵ペアは、自分の小さなプログラムで 1 回だけ作ります。2 つの半分は別々に保管します：

```java
// Java：1 回だけ、信頼できるマシン上で
byte[] secret = new byte[X25519.KEY], pub = new byte[X25519.KEY];
X25519.keyPair(secret, pub);
Files.write(Path.of("edge.secret"), secret);   // エッジだけが読む
Files.write(Path.of("edge.pub"), pub);         // すべてのクライアントに入れる：秘密ではない
```

ホストは起動時に自分の秘密鍵を読み取り、region「The keys of Noise」でその鍵を与えます（[Noise の鍵](#the-keys-of-noise)）。

- ✗ region またはソースファイルに書き込まれた鍵ペア：自分のリポジトリに入っています。
- ✗ ソース、リポジトリ、コンテナーイメージ、ログ内の秘密鍵。
- ✓ サーバーのユーザーだけが読めるファイル、環境、またはシークレットストアから得た秘密鍵。
- ✓ 独立したサーバーごとに新しいペア。
- ✓ クライアントのコードまたは構成内の公開鍵：この鍵を読み取った当事者は、接続できるだけです。サーバーになりすますことはできません。

**サーバーの新しい鍵。** クライアントは 1 つの鍵を固定します。このため、NK でサーバーが鍵を変更すると、更新されていないクライアントはすべて接続できなくなります。解決策は 2 つあり、どちらも region を使います：

![2 つのタイムライン。1 つ目は、一定期間の 2 つのリスナー：ポート 7000 は古い鍵を保持し、ポート 7001 は新しい鍵で始まります。更新されたクライアントは 7001 に発信します。古いクライアントがいなくなると、ポート 7000 は閉じます。2 つ目は、両方の鍵を知っているクライアント：接続は Noise XX を実行し、サーバーは古い秘密鍵を与え、次に新しい秘密鍵を与えます。変更の前に更新されたクライアントは、region「The key the far end proved」で両方の鍵を受け入れます。これらのクライアントは、変更の前も後も接続できます。](docs/img/dev-28-key-rotation.ja-JP.svg)

| 方法                         | サーバー                                                       | クライアント                                                                 |
|:-----------------------------|:---------------------------------------------------------------|:-----------------------------------------------------------------------------|
| 一定期間の 2 つのリスナー    | サーバーの region「The keys of Noise」は、古いポートの接続には古い秘密鍵を、新しいポートの接続には新しい秘密鍵を与えます | 更新されたクライアントは、新しいポートに発信します。<br>古いクライアントがいなくなると、古いポートは閉じます。 |
| 両方の鍵を知っているクライアント | 接続上の `[Noise]`（XX）。<br>サーバーの region「The keys of Noise」は、古い秘密鍵を与え、次に新しい秘密鍵を与えます。<br>サーバーの region「The key the far end proved」は、NK のときと同じようにすべてのクライアントを受け入れ、ログインが判断します。または、この region がクライアントの鍵をチェックします。 | クライアントの「The key the far end proved」は、古い鍵と新しい鍵を受け入れます |

```java
// Java、クライアント：サーバーが鍵を変更している間の、証明された鍵の region
//#region > The key the far end proved
    return Arrays.equals( key, Keys.EDGE_OLD ) || Arrays.equals( key, Keys.EDGE_NEW );
//#endregion > ÿÿ.NoisePeer
```

鍵が漏洩した場合は、すぐに変更します。変更の後、古い鍵を固定したままのクライアントは接続できません。これが変更の目的です。

<a id="choosing-what-to-switch-on"></a>
### 何を有効にするかを選ぶ

TLS（HTTPS の暗号化）と Noise は同じ仕事をします：ハンドシェイクで一時鍵を取り決め、その後で各レコードを封印します。違いは、相手側の鍵を裏付ける当事者です：

- **両側に事前の面識がなく、第三者から信頼を得る場合は、TLS を使います。** [認証局](https://www.rfc-editor.org/rfc/rfc5280)が、サーバーの鍵をドメイン名に結び付ける証明書に署名し、クライアントはその認証局を信頼します。例：ブラウザーとサイト、自分のクライアントと別の所有者の API。
- **両端とも自分のもので、鍵を自分で配布する場合は、Noise を使います。** サーバーの公開鍵はクライアント内にあるか、クライアントが発信するアドレスと一緒に届きます。その場合、証明書を発行して更新する必要はありません。両端は、接続するときにバージョンや暗号を取り決めません。

|                                    | TLS                                                          | Noise                                                                                                   |
|:-----------------------------------|:-------------------------------------------------------------|:--------------------------------------------------------------------------------------------------------|
| 鍵がサーバーの鍵であることを示す者 | ドメイン名に対する証明書を発行する認証局                     | 自分：クライアントが接続の前に公開鍵を持つ（NK、IK、KK）か、遠端が証明した鍵について自分のコードが判断する（XX） |
| 保守するもの                       | ドメイン名、証明書、その更新                                 | 鍵ペア、各半分 32 バイト                                                                                |
| 接続時に両端が取り決めるもの       | バージョンと暗号                                             | なし：両端は接続の前にパターンと暗号を知っている                                                        |
| クライアントが誰か                 | 不明：ログインは後で、接続の内部で行われる                   | NK では同じです。IK、XX、KK では、クライアントの鍵がそれを証明します。                                  |

違いは暗号技術ではなく、信頼モデルです。証明書を 1 つ固定した TLS（[クライアントが信頼する証明書](#which-certificates-a-client-trusts)）は、Noise と同じ信頼を与えます。クライアントは接続の前に 1 つの鍵を知っており、どの認証局にも問い合わせません。ただし TLS は、構成と保守により多くの作業が必要です：証明書、その名前、その日付です。

両方を一緒に使うこともできます：ブラウザー、プロキシ、CDN が必要とする外側には TLS を、自分のデータのための内側には Noise を使います。

- ✗ 自分の 2 つのサービスのためのドメイン名、証明書、その更新。
- ✓ `[Noise(NoiseAttribute.Pattern.KK)]`：各側に鍵ペア。
- ✗ 自分のものではないサイトや API への `[Noise]`：そこには Noise も、自分の鍵もありません。
- ✓ その接続には TLS だけ。証明書は名前でチェックします。

次の順序で質問します：

![質問のフロー。相手側は自分の AdHoc ランタイムか？いいえの場合：TLS のみ。信頼できるネットワークの内部にとどまるか？はいの場合：通常の TCP。サーバーはクライアントを鍵で識別する必要があるか？いいえの場合：[Noise(NK)]。クライアントは接続の前にサーバーの鍵を知っているか？いいえの場合：両端で証明された鍵をチェックする [Noise] XX。サーバーは接続の前にクライアントの鍵を知っているか？はいの場合：[Noise(KK)]。いいえの場合：サーバーで証明された鍵をチェックする [Noise(IK)]。フローの横には、各経路への追加があります。ブラウザーの場合：外側に wss://。終端装置の場合：chooseChain。データグラムの場合：[UDP] 接続上の、NK、IK、KK のいずれかを指定した [Noise]。読み取ってはならない中継の場合：仮想接続上の [Noise]。保存されたメッセージの場合：Chain.Pack。](docs/img/dev-28-choose.ja-JP.svg)

<a id="the-four-patterns-of-noise"></a>
### Noise の 4 つのパターン

![クライアントとサーバーの間の 4 つのシーケンス図です。NK：クライアントの一時鍵がサーバーの鍵に対して封印され、次にサーバーの一時鍵が送られます。IK：最初のメッセージはクライアントの鍵も運び、サーバー上の証明済みの鍵の region がその鍵を受け取ります。XX：3 つのメッセージです。クライアントの region は、2 つ目のメッセージの後にサーバーの鍵を受け取ります。サーバーの region は、3 つ目のメッセージの後にクライアントの鍵を受け取ります。KK：一時鍵の 2 つのメッセージで、両方の鍵は接続の前に固定されています。各パターンの終わりに、接続は両方向に封印されます。](docs/img/dev-28-noise-patterns.ja-JP.svg)

| パターン | メッセージ数 | クライアントはサーバーの鍵を知っている | サーバーはクライアントの鍵を受け取る | region「The key the far end proved」が働く側 | 主な用途 |
|:--------|:---------|:----------------------------------|:-----------------------------------|:--------------------|:--------------------------------------------------|
| NK      | 2        | はい、固定済み | いいえ | - | 自分のクライアントと自分のサーバー。ログインはプロトコルの中 |
| IK      | 2        | はい、固定済み | はい、最初のメッセージで | サーバー | サーバーが鍵で識別するデバイスまたはサービス |
| XX      | 3        | いいえ | はい | 両側 | 初めて出会うピア、ペアリング |
| KK      | 2        | はい | サーバーは接続の前に持っている | -、両方とも固定済み | 事前に設定した鍵を持つ、自分の 2 つのサービス |

パターンのない `[Noise]` は XX です。両端は記述のパターンを実行します。複数のパターンがある場合、1 つの接続について、両端の region は同じパターンを返す必要があります。パターンが異なる場合や鍵が誤っている場合、ハンドシェイクは失敗し、接続は閉じます。ハンドシェイクの後、相手側が証明した鍵は接続の `peerKey` です。

- ✗ XX で、サーバーの「The key the far end proved」がすべての鍵を受け入れ、後でチェックもしない。任意の鍵を持つ者が、封印された状態で入ってきます。封印された接続は、既知の接続ではありません。
- ✓ XX で、region が自分の既知の鍵の中から鍵を探す。または鍵を保持して、自分のログインに判断させる。
- ✗ NK で、サーバーが接続を既知のデバイスとして扱う：NK が証明するのはサーバーだけです。
- ✓ 誰が発信するかをサーバーが知る必要がある場合は、IK または KK。

<a id="inside-noise"></a>
### Noise の内部

[Noise](https://noiseprotocol.org/noise.html) は 1 つのプロトコルではなく、フレームワークです。ハンドシェイクはいくつかの[トークン](https://noiseprotocol.org/noise.html#handshake-patterns)からできていて、その名前は、使うトークンとプリミティブを示します。

AdHoc の 4 つのパターンは同じプリミティブを使います。違いは 2 点だけです：ハンドシェイクの前に各側が知っている鍵と、各側が送る鍵です。4 つのそれぞれが、仕様の[基本的な対話型パターン](https://noiseprotocol.org/noise.html#interactive-handshake-patterns-fundamental)です。ネイティブライブラリは、仕様の[処理規則](https://noiseprotocol.org/noise.html#processing-rules)に従い、メッセージごとに 1 回の呼び出しでパターンを実行します。

<a id="what-the-name-says"></a>
#### 名前が示すもの

![名前 Noise_NK_25519_ChaChaPoly_SHA256 を部分に分けた図です：パターン NK、X25519 の鍵合意、ChaCha20-Poly1305、HMAC と HKDF を伴う SHA-256。各部分には公式文書があります。プロローグ「AdHoc stream 1」が最初にハッシュに入ります。](docs/img/dev-28-noise-name.ja-JP.svg)

[名前](https://noiseprotocol.org/noise.html#protocol-names-and-modifiers)は、ハンドシェイクのハッシュの最初の値でもあります。次に[プロローグ](https://noiseprotocol.org/noise.html#prologue) `AdHoc stream 1` が続きます。このため、異なるパターン、異なるプリミティブ、または AdHoc のフレーミングの異なるバージョンを実行するピアは、異なる鍵を計算します。その場合、最初の封印されたバイトが失敗します。

<a id="tokens"></a>
#### トークン

![左は、一時公開鍵または静的公開鍵を送るトークン e と s です。右は、クライアントの鍵とサーバーの鍵を縦横に並べたグリッドの中の、4 つの Diffie-Hellman トークンです。トークン ee は前方秘匿性を与えます。トークン es はサーバーを証明します。トークン se はクライアントを証明します。トークン ss は 2 つの静的鍵を結び付けます。下は、NK、IK、XX、KK のトークンです。](docs/img/dev-28-noise-tokens.ja-JP.svg)

| トークン | 起こること | 与えるもの |
|:------|:-----------------------------------------------------------------------|:----------------------------------------------------------------------|
| `e`   | 送信側の一時公開鍵が送られる。平文で 32 バイト | `ee`、`es`、`se` の新しい半分 |
| `s`   | 送信側の静的公開鍵が送られる。鍵が存在する場合は封印される（48 バイト）。 | 相手側が送信側の識別情報を受け取り、region「The key the far end proved」がそれをチェックする |
| `ee`  | 2 つの一時鍵の DH | 前方秘匿性：長期の秘密鍵では、後からセッションを開けない |
| `es`  | クライアントの一時鍵とサーバーの静的鍵の DH | サーバーだけが続行できる：サーバーが証明され、次のデータはサーバーに対して封印される |
| `se`  | クライアントの静的鍵とサーバーの一時鍵の DH | クライアントが証明される |
| `ss`  | 2 つの静的鍵の DH | 最初のメッセージから、2 つの既知の鍵を結び付ける |

AdHoc のすべてのパターンは `ee` を含み、ハンドシェイクが終わるまで pack は送られません。このため、どのパターンでも、各 pack は前方秘匿性を持ち、リプレイから保護されます。パターンの違いは次の 3 点です（[識別情報の秘匿](https://noiseprotocol.org/noise.html#identity-hiding)）：

- どの側が証明されるか
- いつ証明されるか
- どの静的鍵がワイヤーに載るか

<a id="the-state-of-a-handshake"></a>
#### ハンドシェイクの状態

![4 つのステップです。1 つ目：ハッシュ h とチェイニング鍵 ck は、プロトコル名から始まります。次に、プロローグと、ハンドシェイクの前に知られている鍵を取り込みます。2 つ目：各トークンは、自分の鍵を h に、または自分の DH を ck に混ぜます。トークンは、h を関連データとして、次のデータを鍵 k で封印します。3 つ目：最後のメッセージの後、Split が方向ごとに 1 つの鍵を与えます。4 つ目：レコードが封印され、ハンドシェイクの秘密鍵は消去されます。](docs/img/dev-28-noise-state.ja-JP.svg)

- ハッシュ `h` は、送受信される各バイトを取り込み、各封印の関連データになります。両側はそのすべてについて一致する必要があります。一致しない場合、次のタグが失敗し、ハンドシェイクは終了します。その結果、ハンドシェイクは、変更、追加、削除されたバイトを決して受け入れません。
- チェイニング鍵 `ck` は、[HKDF](https://www.rfc-editor.org/rfc/rfc5869) を通じて各 DH を取り込みます。その結果、セッションの鍵はすべての DH の結果に依存します。[`Split`](https://noiseprotocol.org/noise.html#the-symmetricstate-object) が 2 つのトランスポート鍵を与えます。
- ハンドシェイクが終わると、ネイティブライブラリは `ck`、`k`、一時秘密鍵と静的秘密鍵を消去します。接続とともに残るのは、トランスポート鍵だけです。

<a id="nk-ik-xx-and-kk-step-by-step"></a>
#### NK、IK、XX、KK をステップごとに見る

![Noise NK。クライアントはサーバーの鍵を固定しています。メッセージ 1：e と es、48 バイトで、サーバーの鍵に対して封印されます。メッセージ 2：e と ee、48 バイトで、サーバーが証明されます。クライアントは匿名のままです。](docs/img/dev-28-noise-nk.ja-JP.svg)

NK：region「The keys of Noise」で、サーバーは自分の秘密鍵を与え、クライアントはサーバーの公開鍵を与えます。2 つのメッセージがサーバーを証明します。クライアントは、ログインまで匿名のままです。ログインは封印されています。

![Noise IK。メッセージ 1 は e、es、s、ss を運び、96 バイトです。サーバーはクライアントの鍵を受け取り、応答する前に region「The key the far end proved」でそれをチェックします。メッセージ 2：e、ee、se、48 バイトで、両側が証明されます。](docs/img/dev-28-noise-ik.ja-JP.svg)

IK は最初のメッセージにクライアントの鍵を加えます。このため、サーバーは応答する前に、未知のクライアントを拒否できます。クライアントの鍵はサーバーの静的鍵に対して封印され、ほかの誰もそれを見られません。しかし、後で誰かがサーバーの秘密鍵を盗んだ場合、その者は記録されたトラフィックからクライアントを識別できます。[WireGuard](https://www.wireguard.com/protocol/) は IK を使います。

![Noise XX。メッセージ 1：平文の e、32 バイト。メッセージ 2：e、ee、s、es、96 バイトで、クライアントがサーバーの鍵をチェックします。メッセージ 3：s と se、64 バイトで、サーバーがクライアントの鍵をチェックします。](docs/img/dev-28-noise-xx.ja-JP.svg)

XX は、ハンドシェイクの前に知られている鍵を必要としません。3 つのメッセージで各側が自分の鍵を証明し、各側の region「The key the far end proved」が判断します。サーバーの鍵は、サーバーに発信するすべての者に届きます。クライアントの鍵は、すでに証明されたサーバーにだけ届きます。[libp2p](https://github.com/libp2p/specs/blob/master/noise/README.md) は XX を使います。

![Noise KK。両方の鍵は接続の前に固定されています。メッセージ 1：e、es、ss、48 バイト。メッセージ 2：e、ee、se、48 バイトで、両側が証明されます。静的鍵はワイヤーに載りません。](docs/img/dev-28-noise-kk.ja-JP.svg)

KK は、すでに互いを知っている 2 つのホストのためのものです。静的鍵はワイヤーに載らず、ハンドシェイクの後にチェックするものはありません。

| パターン | メッセージ、ストリーム上のバイト数（長さバイトを含む） | 送られる静的鍵 | サーバーが証明される | クライアントが証明される |
|:--------|:---------------------------------------------------|:-------------------------|:---------------------|:---------------------|
| NK      | 49、49 | なし | メッセージ 2 で | 証明されない。ログインがクライアントを識別する。 |
| IK      | 97、49 | クライアントの鍵、封印済み | メッセージ 2 で | メッセージ 1 で、完全にはメッセージ 2 で |
| XX      | 33、97、65 | 両方、封印済み | メッセージ 2 で | メッセージ 3 で |
| KK      | 49、49 | なし | メッセージ 2 で | メッセージ 1 で、完全にはメッセージ 2 で |

各メッセージが何を保護するかは、仕様の[ペイロードのセキュリティ特性](https://noiseprotocol.org/noise.html#payload-security-properties)で説明されています。AdHoc は、ハンドシェイクのメッセージにデータを入れません。このため、pack に適用されるのは、最も強いトランスポートの特性だけです。

<a id="after-the-handshake"></a>
#### ハンドシェイクの後

![ストリーム上：各ハンドシェイクメッセージは、長さバイトとメッセージです。次にレコードが続きます：2 バイトの長さ、最大 16 KB の暗号文、16 バイトのタグ。ノンスはレコードの番号で、ワイヤー上にはありません。開けないレコードはストリームを終了します。UDP 上：INITIAL と ACCEPT がハンドシェイクを運びます。その後、各データグラムは個別に開かれ、開けないデータグラムは破棄されます。](docs/img/dev-28-noise-records.ja-JP.svg)

- **ストリーム上**（TCP、WebSocket のフレームの中、トンネルの中）では、レコードは `[length 2, little-endian][ciphertext][tag 16]` で、平文は最大 16 KB です。ノンスは、その方向でのレコードの番号です。関連データはレコードの長さです。開けないレコードはストリームを終了します。これは、レコードが偽造、破損、リプレイ、破棄された場合、または順序が誤っている場合に起こります。
- **UDP 上**では、ハンドシェイクは INITIAL と ACCEPT で送られ、各データグラムは個別に封印されます。開けないデータグラムは破棄され、接続は続きます。

<a id="how-a-chain-is-built"></a>
### チェーンの組み立て方

<a id="the-chain-and-its-connections"></a>
#### チェーンとその接続

![自分のコードが tls を指定して new Chain() を書きます。記述では接続に [Noise] があり、region「The keys of Noise」がその鍵を与えます。Chain は 1 回だけ作られて共有されます：証明書のコンテキストは 1 つです。各ソケットは、レイヤーの状態（約 3.7 KB）をループのプールから取り、閉じるときに返します。サーバーでは、server.chain がすべての接続に 1 つのチェーンを与え、server.chooseChain が接続ごとにそのアドレスでチェーンを与えます。生成されたコードが、記述の Noise を内側に加えます。](docs/img/dev-28-chain-build.ja-JP.svg)

`Chain` は接続ではなく選択です：pack の下にどの TLS を置くかを示します。チェーンは 1 回だけ作り、それを使うすべての接続が共有します。その結果、証明書を持つ TLS コンテキストは 1 つだけです。

接続の Noise はチェーンの中にはありません。生成されたコードは、記述の `[Noise]` の Noise を、region の鍵とともに、チェーンの TLS の内側で各ソケットに与えます。

接続は、開くときに、レイヤーのネイティブ状態をそのループのプールから取ります。閉じるときに、その状態を返します。チェーンも `[Noise]` もない接続は、何も取りません。各言語のメンバーは[チェーン](#the-chain)にあります。

<a id="the-layers-in-one-buffer"></a>
#### 1 つのバッファーの中のレイヤー

![左はスタックです。最初に pack。次に Noise で、各レコードに 2 バイトの長さと 16 バイトのタグがあります。次に WebSocket のフレームで、2 ～ 14 バイトのヘッダーがあります。次に TLS 1.3 で、5 バイトのヘッダー、1 バイトの型、16 バイトのタグがあります。次に TCP。右は、これらすべてを自分の pack の周りにその場で保持する 1 つの送信バッファーです。Noise のレコードはフレームの中にあり、フレームは TLS のレコードの中にあります。](docs/img/dev-28-chain-layers.ja-JP.svg)

順序は固定です：`TCP → TLS → WebSocket frames → Noise → packs`。レイヤーを選ばなければ、そのレイヤーはありません。

ループのバッファーは、設定したサイズより 56 バイト長くなっています。このため、pack が書き込まれるときには、各ヘッダーとタグのための領域がすでにあります。どのレイヤーも、バイトの周りにヘッダーとタグを置くためにバイトをコピーしません。

<a id="sending-and-receiving"></a>
#### 送信と受信

![送信：生成されたコードが pack をバッファーにシリアル化します。各レイヤーは自身のステップを記録します。1 回のネイティブ呼び出しが、Noise のレコードを封印し、フレームのヘッダーとマスクを書き込み、TLS のレコードをその場で封印します。その後、書き込みは 1 回です。受信：読み取りは 1 回です。1 回のネイティブ呼び出しが、TLS のレコードを開き、フレームを切り分けてマスクを外し、Noise のレコードをその場で開きます。結果は断片のテーブルです。生成されたコードは、断片から pack を読み取ります。](docs/img/dev-28-chain-path.ja-JP.svg)

何をするかは、生成されたコードと、自分の言語のランタイムライブラリが決めます。ネイティブライブラリが、各方向でバッファーごとに 1 回の呼び出しでそれを実行します。

- 受信時、ライブラリは断片を新しいバッファーに結合しません。生成されたコードは、断片がある場所でその断片から pack を読み取ります。
- WebSocket の制御フレームは、そのデコーダーに送られます。
- バッファーより長いレコードは、レコード全体のためのバッファーをループのプールから借ります。そのレコードの後に、バッファーを返します。
- Go は `crypto/tls` で同じことを行い、レコードごとにコピーが 1 回増えます。
- TypeScript はプラットフォームの TLS を使い、Noise を WebAssembly で実行します（[ランタイム間の違い](#differences-between-runtimes)）。

<a id="common-chains"></a>
#### よく使うチェーン

![6 つのチェーンです：通常の TCP、Noise 付きの TCP、TLS 付きの TCP、ws://、wss://、Noise 付きの wss://。各チェーンについて、図はそのレイヤー、与えるもの、各レコードに加えるバイト、TCP の後のハンドシェイクを示します。](docs/img/dev-28-chain-variants.ja-JP.svg)

<a id="the-handshakes-in-order"></a>
#### ハンドシェイクの順序

![クライアントとサーバーの間の、Noise XX 付きの wss:// です。最初に TCP のハンドシェイク、次に TLS 1.3、次に WebSocket のアップグレード、次に Noise XX の 3 つのメッセージ、次に pack。サーバーでは、handshakeTimeout が TLS、アップグレード、Noise を含みます。ReceiveTimeout はそれらの後に適用されます。](docs/img/dev-28-chain-handshakes.ja-JP.svg)

各レイヤーは、その下のレイヤーの準備ができたときに始まります。各ハンドシェイクには、約 1 ラウンドトリップかかります。サーバーでは、[`handshakeTimeout`](#how-long-a-handshake-may-take) が、これらすべてのハンドシェイクの合計時間を制限します。

どのレイヤーで失敗しても、接続は閉じます。クライアントでは、接続処理がエラーを報告します。サーバーでは、`onFailure` がエラーを受け取ります（[障害](#failures)）。

<a id="scenario-your-client-your-server-over-the-internet"></a>
### シナリオ：インターネット経由の自分のクライアントと自分のサーバー

Noise NK を使います。サーバーは鍵ペアを持ち、クライアントはその公開側の半分を固定します。両端とも自分のものなので、鍵はクライアントと一緒に配布され、第三者がそれを裏付ける必要はありません。証明書はなく、更新するものもありません。クライアントのログイン（アカウント、パスワード、トークン）は、通常の pack としてプロトコルの中で送られ、これらの pack は封印されます。

```csharp
[Noise(NoiseAttribute.Pattern.NK)]
interface AppLink : Connects<App, Edge> { /* … */ }
```

![信頼するマシン上で 1 回だけ、鍵ツールが edge.secret と edge.pub を作ります。edge.secret を読むのはサーバーだけです。edge.pub は各クライアントに入ります。クライアントは edge.pub を固定して接続します。2 つのハンドシェイクメッセージがサーバーを証明します。その後、ログインとすべての pack が両方向に封印されて送られます。edge.secret がなければ、回線上の者はそれらを読めず、応答もできません。](docs/img/dev-28-nk.ja-JP.svg)

```java
// Java：サーバー、その生成された AppLink.Connection。NK：受け入れる端は自分の秘密鍵を与える
//#region > The keys of Noise
    return new byte[][]{ Keys.SECRET, null };
//#endregion > ÿÿ.NoiseKeys
```

```java
// Java：サーバー
final var server = new Network.TCP.Server("edge", host -> {
    var ext = new Network.TCP.ExternalConnection(host);
    new AppLink.Connection().External(ext);
    return ext;
}, onFailure, 1 << 16);
server.bind(new InetSocketAddress(7000));
```

```java
// Java：クライアント、その生成された AppLink.Connection。NK：発信する端はサーバーの公開鍵を与える
//#region > The keys of Noise
    return new byte[][]{ null, Keys.EDGE_PUBLIC };   // Keys.EDGE_PUBLIC：起動時に edge.pub から読み取る
//#endregion > ÿÿ.NoiseKeys
```

```java
// Java：クライアント
final var client = new Network.TCP.Client<>("app", ext -> new AppLink.Connection(), onFailure, 1 << 16);
client.connect(new InetSocketAddress("edge.example.com", 7000), 5000, (connection, error) -> {
    if (error != null) { /* 誤った鍵、誤ったサーバー、5 秒以内に応答なし */ return; }
    // 封印済み：ログインを送信する
});
```

```rust
// Rust：クライアント、その生成された gen/app_link/connection.rs。NK の発信する端の秘密鍵は読み取られない
//#region > The keys of Noise
            Some( ( [0; 32], *keys::EDGE_PUBLIC ) )
//#endregion > ÿÿ.NoiseKeys
```

```csharp
// C#：同じクライアント
var client = new Network.TCP.Client<AppLink.Connection>("app", ext => new AppLink.Connection(), onFailure, 1 << 16);
client.Connect(new IPEndPoint(edgeAddress, 7000), 5000, (connection, error) => { /* … */ });
```

<a id="scenario-the-server-knows-each-device-by-its-key"></a>
### シナリオ：サーバーが各デバイスを鍵で識別する

Noise IK を使います。各デバイスは自身の鍵ペアを持ち、サーバーは受け入れる公開鍵のテーブルを保持します。デバイスは最初のメッセージで自身の鍵を証明します。このため、サーバーは pack を読む前に、未知のデバイスを拒否します。ログインには、送るパスワードも、盗まれるパスワードもありません。

```csharp
[Noise(NoiseAttribute.Pattern.IK)]
interface DeviceLink : Connects<Device, Edge> { /* … */ }
```

![デバイス A と B は、Noise IK の最初のメッセージで自身の鍵を証明します。未知のデバイスは鍵 X を証明します。サーバーの region「The key the far end proved」は、各鍵をデバイスのテーブルの中で探します。X はテーブルになく、その接続は pack が読まれる前に閉じます。既知のデバイスの場合、ログインハンドラーは noise.peerKey を取り、アカウントを見つけて、reclaim( token, account ) または identify( account ) を呼び出します。](docs/img/dev-28-ik-devices.ja-JP.svg)

```java
// Java：サーバー、その生成された DeviceLink.Connection
//#region > The keys of Noise
    return new byte[][]{ Keys.SECRET, null };   // IK：受け入れる端は自身の秘密鍵を与え、デバイスの鍵を知る
//#endregion > ÿÿ.NoiseKeys

//#region > The key the far end proved
    return Devices.knows( key );               // false：接続は閉じる
//#endregion > ÿÿ.NoisePeer
```

```java
// Java：デバイス、その生成された DeviceLink.Connection。その後は通常の connect
//#region > The keys of Noise
    return new byte[][]{ Keys.DEVICE_SECRET, Keys.EDGE_PUBLIC };
//#endregion > ÿÿ.NoiseKeys
```

```java
client.connect(new InetSocketAddress("edge.example.com", 7000), 5000, onConnected);
```

この鍵は、セッションの[取り戻し](#identity-and-reclaim)に必要な識別情報です。デバイスはこの識別情報を証明しました。pack の中で主張しただけではありません。

```java
// Java：サーバー上の、自分の Device.Login のハンドラーの中
var ext     = (Network.TCP.ExternalConnection)conn.ext_connection;
int account = devices.accountOf(ext.noise.peerKey);                 // 自分のテーブル：公開鍵 → アカウント
long token  = pack.resume_token != 0 ? ext.reclaim(pack.resume_token, account)   // このデバイスの保留中のセッションがここに移る
                                     : ext.identify(account);
// token を Server.Welcome で送り返す。デバイスは次のログインのためにそれを保持する
```

- ✗ pack が指定するアカウントで `reclaim(pack.resume_token)` を使う：トークンは秘密ではなく、誰でも任意のアカウントを指定できます。
- ✓ ハンドシェイクが証明したアカウントで `reclaim(token, account)` を使う。

<a id="scenario-two-peers-that-have-never-met"></a>
### シナリオ：一度も会ったことのない 2 つのピア

Noise XX を使います。接続の前に、どの側も相手側の鍵を知りません。各側は自身の鍵を証明し、各側の region「The key the far end proved」が判断します。自分のコードは、承認済みの鍵のリストを保持できます。または、最初に人に短いフィンガープリントを比較させ、その後で鍵を保持することもできます。

```csharp
[Noise]                                                         // XX
interface PeerLink : Connects<Participant, Participant> { /* … */ }
```

![左は、3 つのメッセージによる Noise XX のハンドシェイクと、証明済みの鍵の region の規則です。既知の鍵は入れます。未知の鍵は、ペアリングが有効なときに入り、ユーザーを待ちます。ほかのすべての接続は閉じられます。右は、接続が開いた後です：各画面は、遠端の鍵と自身の鍵を表示します。一方の画面の遠端の鍵は、もう一方の画面の自身の鍵と同じである必要があります。「はい」は鍵を承認済みの鍵に加えます。「いいえ」は接続を閉じます。](docs/img/dev-28-xx-pairing.ja-JP.svg)

```java
// Java：両方のピアが PeerLink.Connection の同じ region を埋める。approved は自分の鍵のストア
//#region > The keys of Noise
    return new byte[][]{ Keys.SECRET, null };            // XX：自分の秘密鍵だけ
//#endregion > ÿÿ.NoiseKeys

//#region > The key the far end proved
    return approved.knows( key ) || pairing;             // pairing：入れて、ユーザーが判断する
//#endregion > ÿÿ.NoisePeer
```

```java
// Java：接続が確立したら、新しい鍵はユーザーを待つ
byte[] key = ((Network.TCP.ExternalConnection)conn.ext_connection).noise.peerKey;
if (!approved.knows(key))   // 遠端の鍵と自身の鍵：もう一方の画面は同じ 2 つを入れ替えて表示する
    showFingerprints(HexFormat.of().formatHex(key, 0, 4), HexFormat.of().formatHex(myPublic, 0, 4));   // "yes" → approved.add(key); "no" → 閉じる
```

待ち受けるピアは bind を呼び出し、発信するピアは connect を呼び出します。どのピアも、これらの呼び出しに鍵を与えません。

- ✗ region「The key the far end proved」の中でユーザーに質問する。この region は、ハンドシェイクの間に接続のスレッドで実行されます。
- ✓ region は既知のデータからすぐに応答する。時間のかかる判断は、接続が開いた後で `peerKey` によって行います。

<a id="scenario-a-browser"></a>
### シナリオ：ブラウザー

ブラウザーにあるのは、WebSocket と自身の TLS だけです。`wss://` では、ブラウザーが TLS を行い、ページが TLS の内側で Noise を実行します。その結果、サーバーの前で TLS を終端するコンポーネントは、読めないバイトを運びます。

![ブラウザーのページとそのレイヤーです：pack、ページ内の Noise、WebSocket のフレーム、ブラウザーの TLS。TLS は Cloudflare または nginx で終端し、そこから TLS なしでサーバーに接続します。Noise は、ページからそこを通ってサーバーまで、封印されたまま進みます。下は直接の経路です：自身の証明書を持つサーバーへ、wss:// で直接接続します。](docs/img/dev-28-browser.ja-JP.svg)

```typescript
// ブラウザー内の TypeScript：接続に [Noise(NoiseAttribute.Pattern.NK)]
const client  = new Network.WebSocketClient( "app", ext => new Channel( ) );
const channel = await client.connect( "wss://app.example.com/", 5000 );   // TLS はブラウザーが、Noise NK はページが行う
```

```typescript
// TypeScript、ページの生成された Connection。NK：ページはサーバーの鍵を固定する
//#region > The keys of Noise
        return [ undefined, EDGE_PUBLIC ];
//#endregion > ÿÿ.NoiseKeys
```

```java
// Java：その背後のサーバー。その region は自分の秘密鍵を与える
server.chain = new Chain().tlsServer(certificateChainPem, keyPem);        // ブラウザーが直接来る場合の TLS
```

終端装置がサーバーの前にある場合、サーバーはそこから TLS を受け取りません。[Cloudflare 経由と直接](#through-cloudflare-and-directly)は、両方の経路を受け入れる 1 つのポートを示します。

<a id="scenario-someone-elses-tls-server-or-client"></a>
### シナリオ：他者の TLS サーバーまたはクライアント

相手側には Noise がありません。例：Web サイト、標準の WebSocket サーバーまたはクライアント、API。TLS だけを使い、この側への接続に `[Noise]` を付けないでください。これが TLS の目的です：両側に事前の面識がなく、認証局が名前を裏付けます。

![自分のクライアントは、TLS 1.3 上の WebSocket または TCP で自分のバイトを運び、別の所有者のサービスに接続します。このサービスは api.example.com の証明書を持ち、Noise はありません。クライアントは証明書の中の名前をチェックします。呼び出しは、[Noise] のない接続上で、アドレス、名前、ALPN を指定した connectTls です。](docs/img/dev-28-tls-only.ja-JP.svg)

```java
// Java：TLS サービスに発信する。証明書は "api.example.com" を含む必要がある
client.connectTls(new InetSocketAddress("api.example.com", 443), "api.example.com", "http/1.1", 5000, onConnected);
```

自分の認証局が証明書に署名することも、1 つの証明書を固定することもできます。これらの場合は、最初の接続の前に信頼関数を与えます（[クライアントが信頼する証明書](#which-certificates-a-client-trusts)）。

Rust、C、C++、Swift、Python がシステムのルート証明書を取得するのは、Windows 上だけです。Dart は macOS と Linux でも取得します。ほかのシステムでは、これらの言語には信頼関数が必要で、信頼関数がなければ、すべてのサーバーを拒否します。

- ✗ 自分のデータに、終端装置を通る TLS だけを使う：終端装置がそのすべてを読みます。
- ✓ ネットワークには外側の TLS、データには内側の Noise。

<a id="scenario-datagrams"></a>
### シナリオ：データグラム

`[UDP]` 接続で、NK、IK、または KK を指定した `[Noise]` を使います。ハンドシェイクは最初の 2 つのデータグラムで送られます。その後、各データグラムのペイロードは ChaCha20-Poly1305 でその場で封印されます：

- 9 バイトのヘッダーは暗号化されず、関連データになります。
- 16 バイトのタグがテキストの後に続きます。

偽造、破損、リプレイされたデータグラムは破棄され、接続は続きます。鍵は、TCP 上と同じく、region「The keys of Noise」から来ます。

```csharp
[UDP(30 * 60), Noise(NoiseAttribute.Pattern.NK)]   // XX ではない：XX は 3 つのメッセージで、ハンドシェイクのデータグラムは 2 つ
interface GameLink : Connects<Player, Game> { /* … */ }
```

![Noise NK を使うクライアントと UDP ホストです。INITIAL は、サーバーの鍵に対して封印されたクライアントの一時鍵を運びます。ACCEPT はサーバーの一時鍵を運びます。その後、各データグラムは封印され、16 バイトのタグで終わります。回線上で偽造またはリプレイされたデータグラムは破棄され、接続は続きます。](docs/img/dev-28-udp.ja-JP.svg)

```java
// Java：サーバーの UDP ホスト。その region は自分の秘密鍵を与える
server.bind(new InetSocketAddress(9000));
```

```java
// Java：クライアントも UDP ホスト。その region はサーバーの公開鍵を与える
client.connect(new InetSocketAddress("game.example.com", 9000), 5000, (connection, error) -> { /* … */ });
```

UDP ホストの設定は [UDP 接続](#udp-connections)にあります。

<a id="scenario-relays-that-must-not-read"></a>
### シナリオ：読んではならない中継

[仮想接続](#virtual-connections-and-relays)は、中継ホストを通って物理接続の上を進みます。各物理接続上の Noise は、それぞれのワイヤーを封印します。しかし、中継は自分の両方の区間の鍵を持ち、自分を通るすべてのデータを見ます。トンネル内の Noise は対話を端から端まで封印するため、中継は、読むことも変更することもできないレコードを転送します。

![デバイス、中継するブローカー、クラウドホストです。各物理区間は自分のホップの Noise を実行し、ブローカーは両方のホップの鍵を持ちます。その内側で、トンネル内の Noise がデバイスからクラウドまで実行されます。ブローカーは、トンネルの鍵を持たずに、トンネルの封印されたレコードを転送します。region「The keys of Noise of the tunnel」が、両端で新しいトンネルごとに鍵を与えます。変更、破棄、リプレイされたレコードは、そのトンネルだけを終了します。](docs/img/dev-28-tunnel-noise.ja-JP.svg)

仮想接続上の `[Noise]` は、その各トンネルを封印します。新しいトンネルごとに、ランタイムは、最初のバイトの前に、各端で 1 回 region「The keys of Noise of the tunnel」を呼び出します。region が鍵を返さない場合、トンネルは拒否されます。TLS は搬送接続のソケットの一部です。

```csharp
[Noise(NoiseAttribute.Pattern.KK)]
interface DeviceToCloud : VirtuallyConnects<Device, Cloud, Broker> { /* … */ }
```

```java
// Java、両端で：生成された DeviceToCloud.Connection、物理接続 carrier 上のトンネル tunnel_id
//#region > The keys of Noise of the tunnel
    return new byte[][]{ Keys.SECRET, Keys.publicKeyOf( tunnel_id ) };
//#endregion > ÿā.NoiseKeys
```

```java
// Java、仮想接続のハンドラーの中：遠端が証明した鍵
byte[] far = ((DeviceToCloud.Connection.Tunnel)conn.ext_connection).peerKey();
```

次のイベントは、そのトンネルだけを終了します：

- 途中で変更、破棄、リプレイされたレコード
- 失敗したハンドシェイク
- region が拒否する鍵

仮想接続は閉鎖を受け取り、搬送接続のホストは `failure` を受け取ります。搬送接続とそのほかのトンネルは続きます。

- ✗ [`side`](#connecting-two-hosts-of-one-type) のない、同じ型の 2 つのホストの間のトンネル。両端が同時に 1 つのトンネルを開くと、両方がハンドシェイクを始め、トンネルは失敗します。
- ✗ 唯一の保護として、仮想接続に `[ChaCha20]` を付ける。中継はデータを読めませんが、データを変更でき、誰もその変更に気付きません。
- ✓ 内容と完全性のために仮想接続に `[Noise]` を付け、ワイヤーに必要な場合は物理接続にも付ける。2 つのレイヤーは重なります。

<a id="scenario-a-session-that-outlives-its-socket"></a>
### シナリオ：ソケットより長く続くセッション

何もする必要はありません。`[Resumable]` クライアントは同じチェーンで再び発信し、新しいソケットごとに新しいハンドシェイクが行われます。ハンドシェイクの前に、ランタイムは region「The keys of Noise」を再び呼び出します。`[Noise]` は接続に残り、そのチェーンのほかのステージは pack に移ります。その結果、ジャーナルから再送される pack は、新しいソケットの Noise で封印されて送られます。

<a id="scenario-only-some-packs-encrypted"></a>
### シナリオ：一部の pack だけを暗号化する

記述の `[ChaCha20]` ステージは、システムの外で事前に設定した鍵で、pack、フィールド、またはストリームを暗号化します。`[Noise]` 付きの接続では、すべてのデータがすでに封印されてチェックされています。このため、AdHocAgent は、そのような接続が運ぶデータ上の `[ChaCha20]` を拒否します。

このステージは、一部の pack を読めないようにする必要がある、`[Noise]` のない接続で使います。その場合、セッションでは両側に同じ鍵が必要で、自分のコードがこの鍵をキーリングに入れます。

![トランスポートの暗号化のない接続上のホスト A とホスト B です。両方のホストは、キーリングに同じ鍵を持っています。Position pack は平文のバイトとして送られます。[ChaCha20] 付きの Salary pack は、12 バイトを平文で（鍵 ID と連番）、次にその暗号文を運びます。警告：ChaCha20 単体にはタグがありません。このため、回線上で変更されたバイトは、エラーなしで別のバイトに復号されます。](docs/img/dev-28-pack-stage.ja-JP.svg)

```csharp
[ChaCha20] public class Salary { long amount; }     // 記述：この pack だけ
```

```java
// Java、両側で、接続が開くとき：同じ鍵、ノンス、ID。Crypto.pairKey はそれらを 2 つの X25519 鍵から導出する
byte[] key = new byte[32], iv = new byte[12]; int[] id = new int[1];
Crypto.pairKey(key, iv, id, mySecret, theirPublic, "salary".getBytes(StandardCharsets.UTF_8));
AdHoc.Connection.Keyring.seat(conn, new AdHoc.Connection.Keyring.Key(id[0], key, iv));
```

- ✗ バイトを変更できる回線に対する保護として、このステージを使う：ChaCha20 単体にはタグがなく、変更された pack はエラーなしで別のバイトに復号されます。
- ✓ 攻撃者が回線上にいる可能性がある場合は、接続に `[Noise]` を付ける。このステージは、誰も内容を変更できない場所で内容を隠すためだけに使います。

ステージの規則、ストリームのチェーンの鍵、trim の隣のステージの位置は、[変換チェーン](#transform-chains)にあります。

<a id="a-message-sealed-for-one-reader"></a>
### 1 人の読み手に向けて封印されたメッセージ

`Chain.Pack` は、接続なしで 1 つのバッファーを封印します。次のいずれかの条件にあるメッセージに使います：

- ストアに保持される
- キューに入れられる
- メールで送られる
- それを読んではならないホストが運ぶ

`Chain.Pack` は自分のバッファーの中でその場で動作し、そのワイヤー上のバイトはすべての言語で同じです。

![封印されたメッセージのバイトです。最初に、4 バイトの ID と 8 バイトの番号があり、平文で、タグで保護されます。次に自分のバイト。次に signedBy による 64 バイトの署名。次に pair による 16 バイトのタグ。pair は番号の後のすべてのバイトを封印します。作成者は pair と signedBy で封印します。ストア、キュー、メールは、読めないものを保持します。読み手は pair と signerOf で開き、長さを受け取ります。メッセージが偽造されている場合は -1 を受け取ります。保存されたコピーは再び開けます。方向ごとに 1 つの目的を使います。](docs/img/dev-28-chain-pack.ja-JP.svg)

| 選択 | 与えるもの |
|:---------------------------------------------|:----------------------------------------------------------------------------------------------|
| `pair(mySecret, theirPublic, purpose)`       | 封印：ペアのもう一方の秘密鍵の保持者だけが開くことができ、変更は検出される |
| `signedBy(signingSecret)` / `signerOf(public)` | 署名：公開鍵を持つ各読み手が作成者をチェックできる（Ed25519ph） |
| 両方 | 封印と署名：読み手は、誰も変更していないことと、誰が書いたかを知る |

```java
// Java：作成者
final var out = new Chain.Pack().pair(mySecret, readerPublic, "invoice A→B").signedBy(signingSecret);
final int total = out.seal(buf, 0, length);       // 自分のバイトは Chain.Pack.HEADER の位置にある。out.size(length) バイトが必要
store.put(buf, 0, total);
```

```java
// Java：読み手
final var in = new Chain.Pack().pair(readerSecret, authorPublic, "invoice A→B").signerOf(authorSigningPublic);
final int n = in.open(buf, 0, total);             // Chain.Pack.HEADER の位置に n バイト。-1：偽造、またはこの作成者のものではない
```

両端は同じ選択をする必要があります：同じペア、同じ目的、署名の有無。

- ✗ 両方向に 1 つの目的を使う：その場合、ペアの両側が 1 つの鍵で封印します。✓ 方向ごとに 1 つの目的を使う：`"invoice A→B"`、`"invoice B→A"`。
- ✗ メッセージが 1 回だけ届いたと信頼する：保存されたコピーは再び開けます。✓ これが重要な場合は、作成者ごとに最後の番号を保持する。新しくないメッセージは拒否します。番号は ID の後の 8 バイトで、リトルエンディアンです。番号は、1 つの `Chain.Pack` の `seal` のたびに増えます。
- ✗ 長期間秘密にしておく必要がある秘密情報に `Chain.Pack` を使う。`Chain.Pack` にはハンドシェイクがありません。その結果、後で誰かがペアの 2 つの秘密鍵の一方を手に入れると、その者はそのペアのすべてのメッセージを開けます。✓ トラフィックには Noise 付きのライブ接続を使い、保持または運搬する必要があるデータには `Chain.Pack` を使う。

- ✗ `Chain.Pack` の署名を、AdHoc の外で通常の Ed25519（WebCrypto、Go の `ed25519.Verify`）でチェックする。チェックは失敗します。✓ 署名はコンテキストなしの Ed25519ph です：Go の `ed25519.VerifyWithOptions` を `Hash: crypto.SHA512` とともに使うか、libsodium の `crypto_sign_ed25519ph_*` を使う。この規則は `Crypto.ed25519Sign` と `Crypto.ed25519Verify` にも適用されます。

署名用の鍵ペアは `Crypto.ed25519KeyPair(secret, pub, seed)` から得ます。32 バイトの `seed` は同じペアを再び与え、`null` は新しいペアを与えます。`Chain.Pack` は記述の属性とは結び付いていません：自分のコードから呼び出します。

<a id="pitfalls-of-encryption"></a>
### 暗号化の落とし穴

| ✗ 悪い例 | ✓ 良い例 |
|:-------------------------------------------------------------------------------------------|:-----------------------------------------------------------------------------------------------|
| 鍵ペアをバイトとして region に書き込む | 自分のペアを作ります。秘密鍵は、ファイル、環境、またはシークレットストアから読み取ります。 |
| region「The keys of Noise」を生成されたままにする | この端の鍵を返す：鍵がなければ、すべての接続が拒否される |
| Cloudflare のアドレスからの接続を、自分の接続として信頼する | その経路に、直接の経路より大きな信頼を与えない：判断するのは Noise です。[Cloudflare 経由と直接](#through-cloudflare-and-directly)を参照してください。 |
| 自分のデータについて、終端装置を通る TLS を信頼する | TLS の内側で Noise を使う |
| すべての鍵を受け入れる XX の「The key the far end proved」をそのままにし、それ以上何もしない | 自分の既知の鍵の中から鍵を探す。または、`peerKey` によって自分のログインに判断させる |
| pack が指定するトークンとアカウントでセッションを取り戻す | ハンドシェイクが証明した識別情報で取り戻す |
| 完全性のために `[ChaCha20]` を使う | 接続、または仮想接続に `[Noise]` を使う |
| `[Noise]` 付きの接続を通る pack に `[ChaCha20]` を付ける | 何もしない：Noise がすでに封印しており、AdHocAgent は 2 つ目の暗号を拒否する |
| `[UDP]` 接続で XX の `[Noise]` を使う | NK、IK、または KK：ハンドシェイクのデータグラムは 2 つ |
| 2 つのストリームのチェーンに同じ鍵とノンスを与える | ストリームごとに新しい鍵またはノンス |
| 切断点の左側に組み込みの `[ChaCha20]` を置いて pack を保存する | 切断点の右側に置きます。[選んだ深さでチェーンを切断する](#cutting-a-chain-at-a-chosen-depth)を参照してください。 |
| 信頼関数なしで TLS を使う Rust、C、C++、Swift、Python のクライアントを Linux または macOS で実行する | そこでは信頼関数を与える |
| 遅い回線上で、ハンドシェイクの制限なしで TLS サーバーを運用する | `handshakeTimeout` を回線に必要な値に設定します。既定値は 30 秒です。 |

チェーンのコストについては、[バッファーとチェーンのコスト](#buffers-and-what-a-chain-costs)を参照してください。障害の報告については、[障害](#failures)を参照してください。

---
