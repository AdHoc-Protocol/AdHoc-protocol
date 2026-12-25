[English](README.md) | 简体中文 | [日本語](README.ja-JP.md) | [한국어](README.ko-KR.md) | [Deutsch](README.de-DE.md) | [Français](README.fr-FR.md) | [Español](README.es-ES.md) | [Italiano](README.it-IT.md) · [手册](MANUAL.zh-CN.md)

<a id="adhoc"></a>
# AdHoc

**在一个 C# 文件中描述整个系统。AdHoc 为你的项目生成网络代码，使用你选择的语言。**

AdHoc 是二进制协议的代码生成器。AdHoc 描述声明的是整个系统的网络层，而不只是其中的消息。下面的示例是一家商店。它有一个
TypeScript 和 C# 的客户端、一个 Java 的服务器、一次登录、不能丢失的订单，以及一个 ping。

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface Shop                                  // 项目：一个系统
    {
        /// <see cref="InTS"/>
        /// <see cref="InCS"/>
        struct Client : Host                               // 一个程序，以 TypeScript 和 C# 生成
        {
            public class Login { string token; long session; } // session：首次为 0，之后用 Welcome 给的那个

            public class Order
            {
                long                  item;
                [MinMax(1, 100)] byte quantity;            // 100 个值：线上占 7 位
                string                note;                // 可选，每个字符串都如此
            }
        }

        /// <see cref="InJAVA"/>
        struct Server : Host                               // 一个程序，以 Java 生成
        {
            public class Welcome  { long session; }        // 套接字断开后要出示的 ID
            public class Accepted { long item; }
            public class Catalog  { [S(1_000_000_000), Zstd, ChaCha20] Stream photos; } // 最大 1 GB，压缩，加密
        }

        class Ping { long stamp; }
        class Pong { long stamp; }

        [Resumable(30 * 60)]                               // 掉线的客户端有 30 分钟时间回来
        interface Link : Connects<Client, Server>          // 连接：Client 在左，Server 在右
        {
            [L____________<Shopping, Client.Login>]        // Start：客户端登录；双方进入 Shopping
            struct Start { }

            [l____________<Client.Order>]                  // Shopping：订单，数量不限；状态不变
            [____________r<(Server.Welcome, Server.Accepted, Server.Catalog)>] // 服务器表示欢迎、确认、发送照片
            struct Shopping { }

            (L____________, Pong) ping(Ping req);          // RPC：客户端提问，服务器回答

            interface Orders : Resumable<Client, Client.Order> { } // 订单只到达一次且按序到达，即使套接字断开
        }
    }
}
```

其中每个类都是一个 **pack**，即 AdHoc 对消息的称呼。每个 `struct ... : Host` 都是一个程序。AdHoc 从这一个文件生成：

- **两个程序，三种语言。**你得到 TypeScript 和 C# 的 `Client`，以及 Java 的 `Server`。每个程序都得到 pack、写入和读取
  pack 的代码、连接及其对话。AdHocAgent 把代码部署到你的项目中。每次重新生成时，它都保留文件中你自己的代码。
- **不会乱序的对话。**两端运行同一个生成的状态机。在 `Start` 中，只有客户端可以发送，且只能发送 `Login`。如果当前状态
  不允许某个 pack，这个 pack 在发送前就会被拒绝。
- **不含名字的字节。**一个不带 note 的 `Order` 在其 ID 之后是 10 字节。这些字节里没有字段名，也没有标签。`quantity` 有
  100 个可能值，所以占 7 位。一个传感器读数作为文本请求，连同其回复是 162 字节。在 AdHoc 中，同一个读数是 15 字节
  （[线上字节更少](#fewer-bytes-on-the-wire)）。
- **套接字丢失，订单一个也不丢。**会话最多等待 30 分钟，等客户端再次连接并登录。服务器的 `Login` 处理器调用 `reclaim`，对话
  在 `Shopping` 中继续。每个 `Order` 都只到达服务器一次，并且按序到达。途中丢失的订单也是如此。
- **没有容纳整条消息的字节数组。**生成的代码把每个 pack 直接写入套接字的发送缓冲区。它直接从接收缓冲区读取每个 pack，
  一次一部分。任何一方都不会为整个序列化的 pack 分配内存。一个 256 字节的缓冲区（允许的最小值）就能承载任意大小的
  pack。因此，`Catalog.photos` 可以经由连接的两个固定缓冲区，把最多 1 GB 的数据从你的数据源发送到你的数据汇。与此
  同时，客户端的订单继续向另一个方向发送。
- **两个特性完成压缩和加密。**`[Zstd, ChaCha20]` 给照片加上两个阶段。字节经过缓冲区时，Zstd 逐部分压缩它们，然后
  ChaCha20 逐部分加密它们。接收方按相反顺序执行这两个阶段。加密算法从会话的密钥环中取密钥：你的代码事先在两侧加入同一个
  密钥。ChaCha20 本身不认证字节。如果需要经过认证的记录，请在连接上用 `[Noise]` 代替 `[ChaCha20]`。如果你在一个短 pack
  上加 `[Zstd]`，AdHocAgent 会去掉压缩阶段，并给出警告。一个 `Order` 最多 787 字节，压缩它只会增加开销。
- **对话旁边的调用。**`ping` 用一行声明一次请求及其回复。每次调用都作为一个独立的 Actor 运行。因此，许多调用可以同时
  进行，而每个 `Pong` 都会到达发出请求的代码。

描述只声明每一方发送什么。一方接收的，就是另一方可以发送的。你的代码说明收到的 pack 意味着什么，
以及对话进入一个状态时启动什么。AdHoc 生成所有搬运字节的代码。描述中再加一行，就能加上下面任意一项：

- 带保证送达 pack 的 UDP，
- 无法读取所搬运内容的中继，
- 保存从不解析的字节的存储，
- 多个服务共用的一个端口。

见[你不再需要手写的代码](#the-code-you-no-longer-write)。

AdHocAgent 检查你提供的描述文件。在描述没有错误之前，它什么都不发送。生成器是一项云服务。它以每个程序的语言写出
该程序的代码。这些语言是 C++、Rust、C#、Java、Go、TypeScript、Swift、C、Dart 和 Python。应申请，同一个生成器也可以作为
你自己网络中的一台设备提供。使用这台设备时，你的描述和生成的代码都留在你的网络中。

**本页内容：** [从哪里开始](#where-to-start) · [快速入门](#getting-started) ·
[AdHoc 解决什么问题](#what-adhoc-solves) · [AdHoc 的结构](#how-adhoc-is-organized) ·
[为什么是二进制协议而不是 HTTP](#why-a-binary-protocol-not-http) · [几乎零成本的 pack](#packs-that-cost-almost-nothing) ·
[虚拟连接](#virtual-connections-through-hosts-that-cannot-read) · [为什么从描述生成代码](#why-generate-code-from-a-description) ·
[现成方案](#ready-solutions) · [功能](#capabilities) · [AdHoc 不适用的情况](#when-adhoc-is-not-the-right-tool) ·
[了解更多](#learn-more)

**完整手册：** [MANUAL.md](MANUAL.zh-CN.md)。它讲解描述如何编写、生成器从中产出什么，以及生成的代码在运行时如何表现。

<a id="where-to-start"></a>
## 从哪里开始

*四种入门路径，按你以前做过什么来选*

<details>
<summary>网络编程新手</summary>

你描述你的程序彼此发送什么。C# 类声明消息。几个特性声明谁在什么时候发送什么。你永远不用写套接字循环、
解析器或重连。你只写你的程序如何处理它收到的数据。下面的[快速入门](#getting-started)带你分五步从一个空文件夹走到生成的
代码。然后，[AdHoc 的结构](#how-adhoc-is-organized)用三张图和上面那家商店逐行解释这个结果。

</details>

<details>
<summary>你手写过网络代码</summary>

你熟悉每种语言里的序列化器、分发 switch、请求 ID、重连与重发队列、分块，以及端口前的路由器。
[你不再需要手写的代码](#the-code-you-no-longer-write)给出替代其中每一项的那一行。
[运行时](#the-runtime-generated-code-on-two-buffers-per-connection)说明生成的代码如何运行：每条连接两个固定缓冲区，每个方向
一次一个事件。[为什么是二进制协议而不是 HTTP](#why-a-binary-protocol-not-http)把字节与文本协议作对比。
[AdHoc 不适用的情况](#when-adhoc-is-not-the-right-tool)清楚地说明 AdHoc 不做什么。

</details>

<details>
<summary>你为微控制器编写固件</summary>

C、C++ 或 Rust 主机在微控制器上运行，即使没有操作系统也一样。它只取用运行时库的序列化核心，网络部分留在外面。
你得到 pack、带状态的对话，以及角色与权限，它们运行在你自己的 UART、无线电或网络协议栈上。主机只为它的描述
用到的内容得到代码：例如，没有字符串字段的 pack 就没有字符串代码。
[微控制器上的主机](MANUAL.zh-CN.md#hosts-on-microcontrollers)讲解构建设置、你自己的传输层和代码大小。
[串行链路](#serial-links-framing-that-recovers-after-a-damaged-byte)展示在受损字节后能恢复的成帧。

</details>

<details>
<summary>你使用 Protocol Buffers、Avro、OpenAPI 或类似的 schema</summary>

不必重写你的消息。
[转换器](#start-from-a-schema-you-already-have)会把你的 schema 转换为一份 AdHoc 描述，作为你的起点。现有的转换器支持这些
格式：OpenAPI 和 Swagger、Protocol Buffers 和 gRPC、Thrift、Avro、FlatBuffers、ASN.1、FIX、ROS 2、MAVLink、DSDL、CRSF/MSP、
CAN DBC、Matter 和 LwM2M。

</details>

AdHoc 不是这些格式的扩展，也不是这类格式中的又一个。消息 schema 描述的是消息。对消息的所有其他操作，无论在编码之前还是
之后，都留在你的代码或另一个框架中。AdHoc 描述也声明这些操作，并由生成器写出它们的代码：

| | 消息 schema | AdHoc 描述 |
|:--|:--|:--|
| **它描述什么** | 消息，以及承载它们的调用 | 整个系统：消息、程序及其语言、它们之间的连接、每条连接上的对话、送达规则 |
| **生成什么** | 每条消息的编码，以及调用桩 | 每个程序的网络层：传输层、分发、对话的状态机、会话、保证送达、流、压缩与加密、中继、共享端口。AdHocAgent 把这些代码部署到你的项目中，并保留你的代码。 |
| **消息的顺序** | 不属于 schema | 两端共用一个生成的状态机。不合时宜的消息在发送前就被拒绝。 |
| **连接丢失** | 不属于 schema | 会话等待，然后继续。你选定的 pack 只到达一次，并且按序到达。 |
| **线上** | 由格式决定：带标签的字段、文本，或读取方必须持有的 schema | 只有值，每个值只占其声明范围所需的位 |
| **一条消息占用的内存** | 发送前把整条消息序列化成一个字节数组，解码前把它完整收齐 | 序列化后的消息不占内存。pack 被分部分写入套接字的缓冲区，并从中读出，经由的缓冲区可以小到 256 字节。 |
| **新版本** | 消息就地改变 | 新一代就是一台新主机。旧主机保留它的协议，两台主机可以使用同一个端口。 |

内存这一行与字节同样重要。在 Protocol Buffers 及类似格式中，一条消息在途中会在内存里存在两次。一次是对象，一次是对象被
序列化成或从中解析出的完整字节数组。在 AdHoc 中，只存在 pack 对象。如果 pack 从
[你自己的结构](#packs-without-implementation-straight-into-your-own-structures)读取，就连 pack 对象都没有。pack 的字节一次
一部分地经过套接字缓冲区（[运行时](#the-runtime-generated-code-on-two-buffers-per-connection)）。

因此，转换来的 schema 只是一个开始。它的消息变成 pack。然后，你补上源 schema 无法声明的东西：主机及其语言、连接、每段对话
的状态、会话和变换链。表格的最后一行也是一个限制。AdHoc 不会就地修改 pack。新版本是一台新主机，这只适用于你认识的客户端。如果你不认识的客户端必须在消息改变时继续工作，见
[AdHoc 不适用的情况](#when-adhoc-is-not-the-right-tool)。

<a id="getting-started"></a>
## 快速入门

这五步带你从一个空文件夹走到你自己项目里生成的代码。每一步都链接到指南 `GETTING_STARTED.md` 中完整讲解它的步骤。图中使用
该指南的步骤编号。

![首次运行，画成一个由编号步骤组成的 U 形。顶行从左到右。第 2 步：AdHocAgent 后跟你的易失 UUID，把这个 UUID 作为 PersonalVolatileUUID 存入可执行文件旁边的 AdHocAgent.toml。第 4 步：你在描述项目的文件夹中不带参数运行 AdHocAgent。它把模板 MyProtocolDescription.cs 写入该文件夹，但绝不覆盖同名文件。第 5 步：你组合你的协议。你在 IDE 中编辑该文件：pack 及其字段、主机及其语言、连接、状态和分支。IDE 会在你输入时检查 C#。一个箭头沿右侧下行到底行，底行从右到左。第 6 步：AdHocAgent MyProtocolDescription.cs（文件带不带文件夹均可）把编号表加入描述。它用 .description 以及 InCS、InJAVA 和 InTS 中的主机文件夹填充接收文件夹 MyProtocolDescription。然后它写出 MyProtocolDescription.md 并停止。一条注释说明：如果参数具有 UUID 的形式，AdHocAgent 就把它当作 UUID。其他参数都是文件，文件不存在时 AdHocAgent 会报告。第 7 步：你添加指向 {projects}/server/protocol/ 的路由，并为你不使用的主机加上禁止标记。然后 AdHocAgent MyProtocolDescription.md 把该主机的 gen、lib 和 LICENSE-GRANT.md 复制到那个文件夹。那个文件夹只放生成的代码。](docs/img/dev-02-first-run.zh-CN.svg)

1. **安装。** 安装 .NET 10 SDK 和一个 C# IDE。然后用一条命令安装 AdHocAgent：
   - 在 Linux 和 macOS 上：`curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash`
   - 在 Windows 上，在 PowerShell 中：`irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex`

   你也可以从[发布页面](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)下载现成的构建，或者从这个仓库构建
   AdHocAgent。
   → [第 1 步](GETTING_STARTED.zh-CN.md#step-1-install-net-and-adhocagent)
2. **获取你的个人易失 UUID。** 在
   [Sign-Up Discussion](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up) 中发一条消息。然后，你的 GitHub
   邮箱会收到你的私有仓库的邀请。这个仓库显示你的易失 UUID。存储这个 UUID 一次：
   `AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`。→ [第 2 步](GETTING_STARTED.zh-CN.md#step-2-get-your-personal-volatile-uuid)
3. **创建描述项目并获取模板。** 创建一个认识 AdHoc 词汇的 C# 类库。为此，把 [`Meta.cs`](src/Meta.cs) 加进去，或者添加
   对 `AdHocAgent.dll` 的引用。这样，IDE 就会在你输入时检查描述。在项目的文件夹中，不带参数运行 `AdHocAgent`。它写入模板
   `MyProtocolDescription.cs`，但绝不覆盖同名文件。这个模板不加修改就能通过所有检查。
   → [第 3 步](GETTING_STARTED.zh-CN.md#step-3-create-the-description-project)、[第 4 步](GETTING_STARTED.zh-CN.md#step-4-get-the-template)
4. **组合你的协议。** 声明 pack 及其字段、主机及其语言，以及连接及其状态和分支。IDE 会在你输入时检查 C#。AdHocAgent 在
   下一步检查 AdHoc 的规则。
   → [第 5 步](GETTING_STARTED.zh-CN.md#step-5-compose-your-protocol)
5. **生成并部署。** 运行 `AdHocAgent .\MyProtocolDescription.cs`。它检查描述、加入编号表、上传描述，并接收每个主机的代码。
   首次运行时，它还会写出指令文件 `MyProtocolDescription.md`，然后停止。在这个文件中，在你使用的每个主机那一行的末尾添加
   路由。路由是一个指向你项目中某个文件夹的 Markdown 链接。在其余主机那几行的末尾加上 `⛔`：

   ```markdown
   - 📁[InCS](/{work}/MyProtocolDescription/InCS)
   	- 📁[Client](/{work}/MyProtocolDescription/InCS/Client) ⛔
   	- 📁[Server](/{work}/MyProtocolDescription/InCS/Server) [](/{projects}/server/protocol/)
   ```

   然后运行 `AdHocAgent .\MyProtocolDescription.md`。AdHocAgent 把 `Server` 的 `gen`、`lib` 和许可证文件复制到
   `{projects}\server\protocol\`。把 `protocol/gen` 和 `protocol/lib` 加入你构建的源码文件夹。此后，每次生成都使用同样的路由
   进行部署。→ [第 6 步](GETTING_STARTED.zh-CN.md#step-6-generate-the-first-code)、
   [第 7 步](GETTING_STARTED.zh-CN.md#step-7-deploy-the-first-code-into-your-project)

> [!IMPORTANT]
> - 只把你的描述文件交给 AdHocAgent。不要把 `Meta.cs` 交给它：词汇已内置于 AdHocAgent。
> - 把每个主机路由到一个只放生成代码的文件夹，比如源码旁边的 `protocol` 文件夹。

<a id="start-from-a-schema-you-already-have"></a>
### 从你已有的 schema 开始

如果另一种 schema 语言已经描述了你的消息，就从转换器开始。AdHoc-Protocol 组织有一批
[现成的转换器](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol)，可以把这样的 schema 转成 AdHoc 描述。每个
转换器都是一个独立的开源仓库。在第 4 步中，用转换结果代替模板。这个结果是供你手工完善的起点，而不是成品协议。检查转换器
写出的内容。然后，补上源 schema 无法声明的东西，比如主机和语言、连接状态、会话和变换链。

| 转换器 | 读取 | 这类 schema 常见于 |
|:--|:--|:--|
| [OpenAPI-to-AdHoc](https://github.com/AdHoc-Protocol/OpenAPI-to-AdHoc) | OpenAPI 3.x 和 Swagger 2.0 文档 | REST API |
| [Protobuf-to-AdHoc](https://github.com/AdHoc-Protocol/Protobuf-to-AdHoc) | Protocol Buffers `.proto` 和 gRPC 服务 | RPC 服务 |
| [Thrift-to-AdHoc](https://github.com/AdHoc-Protocol/Thrift-to-AdHoc) | Apache Thrift IDL | 服务、Hadoop 技术栈 |
| [Avro-to-AdHoc](https://github.com/AdHoc-Protocol/Avro-to-AdHoc) | Apache Avro schema 和协议（`.avsc`、`.avpr`） | 数据流水线、Kafka |
| [FlatBuffers-to-AdHoc](https://github.com/AdHoc-Protocol/FlatBuffers-to-AdHoc) | FlatBuffers schema（`.fbs`） | 游戏、Apache Arrow |
| [ASN1-to-AdHoc](https://github.com/AdHoc-Protocol/ASN1-to-AdHoc) | ASN.1 模块，包括 X.880 操作 | 电信、PKI、X.500 |
| [FIX-to-AdHoc](https://github.com/AdHoc-Protocol/FIX-to-AdHoc) | FIX SBE schema 和 QuickFIX 字典 | 电子交易 |
| [ROS2-to-AdHoc](https://github.com/AdHoc-Protocol/ROS2-to-AdHoc) | ROS 2 `.msg`、`.srv` 和 `.action` 接口 | 机器人 |
| [MAVLink-to-AdHoc](https://github.com/AdHoc-Protocol/MAVLink-to-AdHoc) | MAVLink 方言 XML | 无人机、飞控栈 |
| [DSDL-to-AdHoc](https://github.com/AdHoc-Protocol/DSDL-to-AdHoc) | OpenCyphal 和 DroneCAN DSDL | 车载总线 |
| [CRSF-MSP-to-AdHoc](https://github.com/AdHoc-Protocol/CRSF-MSP-to-AdHoc) | CRSF 和 MSP 固件头文件 | 遥控链路、飞行控制器 |
| [DBC-to-AdHoc](https://github.com/AdHoc-Protocol/DBC-to-AdHoc) | Vector CAN 数据库（`.dbc`） | 汽车 CAN 总线 |
| [Matter-to-AdHoc](https://github.com/AdHoc-Protocol/Matter-to-AdHoc) | Matter（CSA）簇 XML | 智能家居设备 |
| [LwM2M-to-AdHoc](https://github.com/AdHoc-Protocol/LwM2M-to-AdHoc) | OMA LwM2M 对象 XML | IoT 设备管理 |

每个转换器都带着 GitHub 主题 [`adhoc-converter`](https://github.com/topics/adhoc-converter)。
→ MANUAL：[从其他 schema 语言得到描述](MANUAL.zh-CN.md#descriptions-from-other-schema-languages)

<a id="what-adhoc-solves"></a>
## AdHoc 解决什么问题

*联网系统除自身逻辑之外所需的代码，以及替代它的声明*

联网系统中的大部分代码不是业务逻辑。这些代码搬运数据：

- 每种语言里的序列化器和解析器，
- 每条连接上的分发 switch，
- 检查一条消息此刻能否到达，
- 重连与重放，
- 会丢数据的链路上的重传，
- 端口前的路由器，
- 版本分支，
- 解析再重新编码的代理，
- 对大到放不进内存的负载进行分块。

程序员手写所有这些代码，每一侧、每种语言各写一份。只有他们的纪律能让各侧保持同步。在 AdHoc 中，你声明你需要什么。然后，
生成器为每一侧、每种语言写出这些代码。

![手写管线代码与 AdHoc 声明的对比。左侧是一摞高高的灰色方块，共十一个，标题为“手写：每条消息、每一侧、每种语言各一份”。这摞方块后面有两个偏移的副本。每种语言有一个标签：C++、Rust、C#、Java、Go、TypeScript、Swift、C、Dart 和 Python。方块自上而下是：每条消息的编码器和解码器；分发 switch 和“此刻可以到达吗？”标志；关联 ID 和待处理调用表；重连、会话恢复和重发队列；序列号、确认和重传窗口；大负载的分块和临时文件；压缩与加密包装器；解密、解码再重新编码的存储；解析并持有密钥的代理；前置路由器，或每个服务一个端口；版本字段加 if (version >= 3) 分支。方块下的注释说：乘以每条连接的两侧，靠手工保持同步。右侧是一张橙色卡片，标题为“声明一次：描述中的一行”。每个方块在卡片上有对应的一行，一个箭头把每个方块连到它的那一行。这些行是：class Order { [MinMax(1, 100)] byte quantity; }；[L____________<Shopping, Login>] struct Start { }；(L____________, Pong) ping(Ping req)；[Resumable(30 * 60)] 和 Resumable<Client, Order>；[UDP<Samples>(10 * 60)]；[S(200_000)] Stream feed；[Zstd, ChaCha20]；[ToStream<FromCamera>] Snapshot snapshot；VirtuallyConnects<Operator, Fleet, Edge>；Multiplex<(Telemetry, TelemetryV2, Console)>；struct VehicleV2 : Host，新一代。一个箭头从卡片指向底部的黄色条带。条带上写着：为每台主机生成，以该主机的每种语言生成，线上字节相同。你的代码说明一个 pack 意味着什么、一个状态启动什么，这些代码位于智能合并保留的注入点中。](docs/img/readme-hand-vs-declared.zh-CN.svg)

<a id="the-code-you-no-longer-write"></a>
### 你不再需要手写的代码

| 系统需要什么 | 手写 | 在 AdHoc 中声明 | 更多 |
|:--|:--|:--|:--|
| **每种语言中、以字节表示的消息** | 每条消息、每种语言各一个编码器和一个解码器，靠测试保持同步 | `class Order { long item; [MinMax(1, 100)] byte quantity; }`：两端的代码，以每台主机的每种语言生成。`quantity` 在线上占 7 位。 | [精心设计的字节](#designed-bytes-encodings-that-follow-your-declarations) |
| **分发与消息的顺序** | 基于类型字段的 switch，以及两侧每个处理器都要检查的标志 | `[L____________<Shopping, Login>] struct Start { }`：一个状态机，为两端生成。状态不允许的 pack 被拒绝。 | [对话](#conversations-connections-actors-states-rpc) |
| **请求与应答** | 关联 ID、待处理调用表、清理 | `(L____________, Pong) ping(Ping req);`：应答会按状态检查，并到达发出请求的代码 | [对话](#conversations-connections-actors-states-rpc) |
| **断开的连接** | 重连、会话恢复、确认、重发队列、去重 | `[Resumable(30 * 60)]` 把丢失的会话挂起最长 30 分钟。`Resumable<Client, Client.Order>` 让订单只到达一次，并且按序到达。 | [会话](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **有损无线链路** | 序列号、确认、重传窗口 | `[UDP<Samples>(10 * 60)]`：在 UDP 上，所有 pack 都保证送达，样本除外 | [会话](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **大型与实时负载** | 整个正文放入内存、临时文件、手工分块 | `[S(200_000)] Stream feed;`：最多到你声明的上限（此处 200 000 字节）。数据经由连接的两个固定缓冲区，从你的数据源到你的数据汇，从不整体放在内存中。 | [流](#streams-any-size-through-fixed-buffers) |
| **压缩与加密** | 每个调用点的包装代码 | `[Zstd, ChaCha20]`：加在一个 pack 上、一个持有 pack、字符串或 `Stream` 的字段上，或整条连接上 | [变换链](#transform-chains-compression-and-encryption-as-attributes) |
| **存储与归档** | 解密、解码、存储，输出时再重新编码。因此，存储需要 schema 和密钥。 | `[ToStream<FromCamera>] Snapshot snapshot;`：存储得到它从不解析的原始字节。`[FromStream<…>]` 把这些字节发出去，远端得到 `Snapshot`。 | [trim](#trims-stores-that-keep-bytes-they-never-parse) |
| **网关与代理** | 一个解析再重新序列化、持有密钥、每次变更后都要重新构建的代理 | `VirtuallyConnects<Operator, Fleet, Edge>`：`Edge` 上生成的中继转发字节，不解码它们 | [虚拟连接](#virtual-connections-and-relays-middle-tiers-that-cannot-read) |
| **一个端口上的多个服务** | 前置路由器，或每个服务一个端口 | `Multiplex<(Telemetry, TelemetryV2, Console)>`：套接字的第一个字节选定连接。其中有 `HTTP<Host>` 时，同一个端口还为浏览器提供页面和 WebSocket | [多路复用](#multiplexing-one-port-many-peers-many-generations) |
| **现场的版本** | 版本字段，以及每个处理器里的 `if (version >= 3)` | 新一代是一台拥有自己连接的新主机。旧主机保持冻结。两台主机使用同一个端口。 | [演进](#evolution-a-new-generation-is-a-new-host) |
| **集群自己的协议** | 第二套内部协议，用于集群中各服务器之间的流量 | `Connects<Fleet, Fleet>`：同一类型的两台主机，与它们的客户端并存 | [现成方案 R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) |
| **再生成之后你的代码** | 复制粘贴进每个新版本，并猜测一次改动会破坏哪些程序 | 注入点与智能合并保留你的代码，并带备份。`AdHocAgent .\MyProtocol.cs~` 列出一次改动影响的主机。 | [部署](#deployment-routes-smart-merge-backups) · [影响报告](#impact-report-which-hosts-an-edit-reaches) |

你只写别人无法替你写的代码：

- 收到的 pack 意味着什么，
- 对话进入一个状态时启动什么，
- 超时做什么，
- 你自己的数据结构。

AdHoc 还可以直接从这些结构序列化，无需复制进生成的对象（[主机](#hosts-generated-objects-or-your-own-structures)）。

pack 不只用于网络。通过连接发送 pack 的生成代码，也可以把 pack 写入你自己的存储格式，并从中读取 pack。

<a id="where-adhoc-pays-off"></a>
### AdHoc 的价值所在

![同样的声明，三个世界。图中有三列日常问题，每个问题都标有其现成方案的编号。第 1 列是设备与现场，设备上用 C、C++、Rust、Go、C# 或 Java。每个字节都占空中时间（R13）。断连时不丢事件（R4）。命令可靠，样本新鲜（R5）。跨代固件，无版本字段（R2）。任意大小的 OTA 更新（R10）。仅在解锁后移动（R14）。视频为告警让路（R19）。可重新同步的串行链路（R22）。第 2 列是后端与集群，服务器可以用 TypeScript 以外的任何语言。一个公共端口，多个服务（R3）。同一端口上的集群协议（R16）。存储它无法读取的字节（R1）。压缩一次，扇出（R11）。不看负载的审计（R17）。每个角色只看到自己的消息（R12）。摄取进你的结构（R15）。一个 pack，多个接收者（R20）。同时存储与广播（R21）。第 3 列是应用与浏览器，客户端可以用每种语言。实时仪表盘，双向推送（R7）。带进度、取消和截止时间的任务（R8）。带租约的订阅（R9）。房间、在线状态、轮流（R18）。经网关访问私有主机（R6）。订单在不稳定的网络下保留下来（R4）。视频，命令永不等待（R19）。一个节拍发给每个玩家（R20）。列的下方，一条橙色条（一份描述，一个 C# 文件）馈入一条黄色条（十种语言的生成代码，一个协议，相同的字节）。黄色条馈入全部三列。脚注说：设备（固件、网关、工控机、车载计算机）用 C、C++、Rust、Go、C# 或 Java。TypeScript 主机总是主动拨号。](docs/img/readme-domains.zh-CN.svg)

同样的一小组声明，解决设备上、后端里和应用中的问题。下面每个问题都有一个[现成方案](#ready-solutions)。现成方案给出声明、
运行时的行为和限制：

- **设备与现场。** [寥寥数字节的遥测](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
  [蜂窝断连不丢事件](#r4-a-client-that-never-loses-an-order-or-an-event) ·
  [保证重要 pack 送达的 UDP](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
  [没有版本字段的多代固件](#r2-versioning-without-version-fields) ·
  [任意大小的 OTA 更新](#r10-files-media-and-ota-updates-of-any-size-resumable) ·
  [命令不乱序](#r14-protocol-enforced-workflows-no-command-out-of-order)。在设备侧，主机是固件、网关、工控机、车载计算机或
  维修笔记本。它用 C、C++、Rust、Go、C# 或 Java 编写。
- **后端与集群。** [一个公共端口](#r3-one-public-port-for-many-services) ·
  [同一端口上的集群网格](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
  [保存它无法读取的字节的对象存储](#r1-object-storage-that-keeps-bytes-it-cannot-read) ·
  [只压缩一次的日志代理](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
  [不看负载的审计层](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
  [只知道自己所需内容的主机](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
  [摄取进你自己的结构](#r15-ingest-straight-into-your-own-data-structures)。
- **应用与浏览器。** [实时仪表盘](#r7-live-dashboards-and-consoles-in-the-browser) ·
  [长时间运行的任务](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
  [扇出订阅](#r9-fan-out-subscriptions-with-leases) ·
  [聊天与协作](#r18-chat-and-collaboration-rooms-presence-turn-taking) ·
  [永远不需要更新 schema 的网关](#r6-a-gateway-that-never-needs-a-schema-update)。

AdHoc 面向发送大量数据的系统，其中的对端由你部署，并且可以列举。典型的使用领域有交易与行情数据、游戏服务器、遥测与物联网，
以及工业与科学数据采集。其他典型领域有实时分析、流媒体、电信、后台系统，以及相互通信的服务。AdHoc 自己的协议
（AdHocAgent 与生成器之间的链路）也是一份 AdHoc 描述：[`AdhocProtocol.cs`](AdhocProtocol.cs)。
[AdHoc 不适用的情况](#when-adhoc-is-not-the-right-tool)清楚地说明 AdHoc 在哪些地方是错误的选择。

<a id="how-adhoc-is-organized"></a>
## AdHoc 的结构

*管线：**描述 → AdHocAgent → 生成器 → 每台主机的代码 → 部署 → 运行时** · 模型：**项目 → 主机 → 连接 →
Actor → 状态 → 分支 → pack → 字段 → 字节***

三幅图从整体上解释 AdHoc：

- 管线，它把一份描述变成代码，
- 模型，它给出一份描述的各个部分，
- 运行时，生成的代码在它上面运行。

在这三幅图之后，一份完整的描述被逐行讲解。

<a id="the-pipeline-a-description-in-code-for-every-host-out"></a>
### 管线：一份描述输入，产出每台主机的代码

![AdHoc 管线呈 U 形。左侧是你的计算机，右侧是 AdHoc 云端。上排朝服务器方向。1：描述文件 MyProtocol.cs，.NET 项目中的一个普通 C# 文件，由你的 IDE 检查。2：AdHocAgent。它用 Roslyn 编译该文件，并检查 AdHoc 规则。它在第一个错误处停止，并把编号表写回文件。一个标有“上传：描述 + UUID”的箭头指向云端。它的附注说“在描述通过检查之前，任何东西都不会离开你的机器”。3：生成器，一项云服务。它为每台主机以该主机的每种语言生成代码，共十种语言，从 C 到 Python。下排返回。4：接收文件夹，每种语言、每台主机各一个文件夹。主机文件夹包含 gen、lib 和 demo。5：部署，由 MyProtocol.md 控制。它把文件路由到你的文件夹，用智能合并保留你的代码，并制作带恢复脚本的备份。6：你的项目。你用 gen、lib 和你的代码构建每个项目。一个虚线箭头从你的项目指回描述，上面写着：描述改了？再做一遍第 2-5 步。下方是运行时：一个 C# 的 Server 和一个 TypeScript 的 Client 通过一条连接，以字节形式互相发送 pack。颜色表示归属：橙色是你的，灰色是 AdHocAgent，紫色是 AdHoc 服务，黄色是生成的。](docs/img/dev-01-pipeline.zh-CN.svg)

| 步骤 | 位置 | 发生了什么 |
|:--|:--|:--|
| **1. 描述** | 你的 IDE | .NET 项目中的一个普通 C# 文件。你用来自 [`Meta.cs`](src/Meta.cs) 的 AdHoc 词汇编写它：`Host`、`Connects<L, R>`、分支特性和字段特性。你的 IDE 在你输入时编译并检查它。 |
| **2. AdHocAgent** | 你的计算机 | AdHocAgent 用 Roslyn 编译描述，并依据所有 AdHoc 规则检查它。遇到第一个错误时，它就停止。在描述没有错误之前，它不从你的计算机发送任何东西。AdHocAgent 还会把**编号表**写回文件：pack、主机、连接、Actor 和状态的标识。 |
| **3. 生成器** | AdHoc 云端，或应申请提供的、你网络中的一台设备 | AdHocAgent 用你的个人易失 UUID 登录并上传描述。生成器以每台主机的每种语言写出该主机的代码。这台设备运行同一个生成器，你的描述和生成的代码都留在你的网络中。 |
| **4. 接收文件夹** | 你的计算机 | 每种语言一个文件夹（`InCS`、`InJAVA`、`InTS`），其中每台主机一个文件夹。主机文件夹包含 `gen/`（协议代码）、`lib/`（运行时库）和 `LICENSE-GRANT.md`。 |
| **5. 部署** | 你的项目 | 一个 Markdown 指令文件把接收到的文件路由到你的项目中。**智能合并**把你在**注入点**中的代码移入新文件。在部署覆盖或删除文件之前，AdHocAgent 会为这些文件制作备份副本，并附带恢复脚本。 |
| **6. 运行时** | 你的程序 | 每台主机都是你的程序。你用生成的代码、运行时库和你的代码构建它。 |

描述改变时，再做一遍第 2 到 5 步。在你这样做之前，`AdHocAgent .\MyProtocol.cs~` 可以告诉你这次改动影响哪些主机
（[影响报告](#impact-report-which-hosts-an-edit-reaches)）。

→ MANUAL：[管线](MANUAL.zh-CN.md#the-pipeline-from-a-description-to-running-code) · [AdHocAgent](MANUAL.zh-CN.md#adhocagent) ·
[AdHoc 为每个主机生成什么](MANUAL.zh-CN.md#what-adhoc-generates-for-each-host) ·
[部署与智能合并](MANUAL.zh-CN.md#deployment-and-smart-merge)

<a id="the-model-nine-layers-from-the-project-down-to-the-bytes"></a>
### 模型：九层，从项目到字节

![AdHoc 模型是一架九层的梯子，从上到下。每层都显示声明它的 C# 构造。项目：interface Telemetry，整个系统。主机：struct Sensor : Host，一个程序和它的语言。连接：interface Link : Connects<Sensor, Collector>，两台主机之间的链路。Actor：interface Name : Actor，一场对话，许多场同时进行。状态：struct Idle { }，一步，说明现在谁可以发送什么。分支：[L____________<Waiting, Sensor.Reading>]，一方可以发送的 pack，以及下一个状态。pack：class Reading，在线上传输的单元。字段：[MinMax(-40, 125)] short celsius，一个按位置识别的带类型的值。字节：一条字节带，先是线路 ID，然后是字段。括号把梯级分为三组：拓扑（谁存在、谁对话）、对话（什么时候可以发送什么）和数据（发送的是什么）。两条紫色虚线箭头指向 pack 梯级。一条来自分支梯级，标注“选择 pack”。另一条来自主机梯级，标注“声明 pack（或由项目声明）”。附注说：分支不包含 pack。它选择在项目中或在主机中声明的 pack，这些 pack 位于所有连接之外。](docs/img/dev-01-model-layers.zh-CN.svg)

| | 层 | 声明为 | 它是什么 |
|:--|:--|:--|:--|
| **拓扑** | 项目 | 命名空间中的顶层 `interface` | 整个系统，及其所有部分的协议 |
| | 主机 | `struct Server : Host`，语言写在文档注释中 | 系统中的一个程序 |
| | 连接 | `interface Link : Connects<Client, Server>` | 两台主机之间的链路，以及通过它发送的一切 |
| **对话** | Actor | 连接体中的各个状态，或 `interface Job : Actor` | 一场独立的对话。一条连接上可以同时运行许多 Actor。 |
| | 状态 | 一个空 `struct` | 对话的一步：现在每一方可以发送哪些 pack |
| | 分支 | 状态上的特性：`[L____________<Next, Packs>]`、`[____________r<Packs>]` | 一方在该状态中可以发送的 pack，以及 pack 发送后进入的状态 |
| **数据** | Pack | 一个 `class` | 被发送、接收或存储的单元 |
| | 字段 | 一个实例字段：`[MinMax(-40, 125)] short celsius;` | pack 内一个带类型的值 |
| | 字节 | 生成 | pack 的线路 ID，然后是它的字段 |

这架梯子不只是各层的嵌套。下面这些规则也适用：

- **Pack 是数据。**你在项目中或在主机中声明 pack，它们位于所有连接之外。分支只是引用它们。如果一个分支发送某个 pack，
  这个 pack 就会获得一个**线路 ID**：在线上位于 pack 前面的编号。没有任何分支发送的 pack 仍然可以作为字段的类型。
- **字段按位置识别，名字不发送。**字段没有标签：它凭位置被识别。生成器维护两个字段序列：
  - 单个基元类型（数字、`bool`、枚举、Value Pack），
  - 字符串、集合、以 pack 为类型的字段和可为空的字段。

  每个序列中字段的顺序就是线路格式。标识保存在编号表中。因此，如果你用 IDE 重命名一个 pack 或一台主机，线上的任何内容都
  不会改变：

  ```csharp
  class Position { float lat; float lon; }                 // 已部署
  class Position { float lon; float lat; }                 // ✗ 另一个 pack：两端会把对方的纬度读成经度
  class Position { float lat; string? name; float lon; }   // ✗ 另一个 pack：新增一个字段，无论在什么位置
  class Place    { float lat; float lon; }                 // ✓ 在 IDE 中重命名：线上仍是同一个 pack
  ```

→ MANUAL：[模型](MANUAL.zh-CN.md#the-model-from-the-project-down-to-the-bytes) ·
[从 C# 构造到 AdHoc 实体](MANUAL.zh-CN.md#from-c-constructs-to-adhoc-entities) ·
[什么会改变线上字节，什么不会](MANUAL.zh-CN.md#what-changes-the-wire-and-what-does-not) ·
[术语表](MANUAL.zh-CN.md#glossary-of-adhoc-terms)

<a id="the-runtime-generated-code-on-two-buffers-per-connection"></a>
### 运行时：生成的代码运行在每条连接两个缓冲区之上

![运行时的一台主机，分三层。顶层，你的代码调用 send(pack)，并拥有你的处理器。中层是生成的代码。它有一个 pack 发送队列、一个发送器和一个接收器。接收器把 ID 映射到 pack 处理器，并就地读取字段。生成的代码还有连接，连接中的 Actor 处于当前状态，并为你的代码保留了 #region 槽位。底层是运行时库。它有传输层（TCP、WebSocket 或 UDP），配有一个发送缓冲区和一个接收缓冲区，各 bufferSize 字节，还有套接字。发送循环从套接字开始，套接字请求字节。循环经过发送器，再回到套接字。发送器把队列中第一个 pack 的 ID 和字段写入发送缓冲区。接收循环从套接字经接收缓冲区和接收器，到达 Actor 和你的处理器。一个 pack 以缓冲区大小的块到达对端主机：块 1、块 2、块 3。它从不是一个完整的字节数组。图例说：每个循环一次处理一个事件，并把它处理完。两个循环可以运行在不同的线程上。阻塞的处理器会让它所在的循环停下。图注说：在这条路径上，常驻内存是每条连接 2 个缓冲区，加上少量序列化器和解析器状态。这对所有 pack 大小都成立。另外的内存用于具体的 pack 对象、保证送达的日志和编解码器上下文。](docs/img/dev-01-runtime.zh-CN.svg)

- **套接字拉取要发送的字节。**`send(pack)` 只是把 pack 放入队列。当套接字能接收字节时，生成的发送器就把 pack 的 ID 和字段
  直接写入发送缓冲区。下一次填充从上一次停下的地方继续，必要时从字段中间继续。pack 从不以一个完整字节数组的形式存在。
- **接收器从第一批字节开始。**接收器读取 pack ID，并选择该 pack 生成的处理器。处理器在接收缓冲区中字段所在的位置读取
  字段。如果缓冲区末尾切断了一个值，这个值会在一小块解析器状态中等待。
- **内存不随消息的大小增加。**一条连接有一个发送缓冲区、一个接收缓冲区和少量状态。你的代码设定缓冲区的大小（在 C# 中，
  默认是 1024 字节）。一条 64 字节的状态消息和一个 1 GB 的 `Stream` 经过同样这两个缓冲区。pack 对象、保证送达的日志，
  以及压缩和加密阶段的上下文单独计算。
- **两个循环，一次一个事件。**每个方向一次处理一个事件（pack 和超时），并在下一个事件之前把这个事件处理完。同一方向的
  处理器从不竞争，也不需要锁。只有两个方向共享的状态需要协调。
- **`send` 返回一个布尔值，一定要检查它。**`true` 表示 pack 已进入发送队列。`false` 表示 pack 没有进入队列，也不会被发送。
  最常见的原因是队列已满。连接也可能已关闭或正在关闭。绝不要忽略 `false`。有时正确的做法是在循环中等待，直到队列有空闲槽位。
  连接关闭时，停止等待。但只能在你自己的线程中这样做，绝不要在处理器中这样做。在许多运行时中（Java、TypeScript、没有操
  作系统的主机），运行连接处理器的线程同时也发送这个连接的字节。等待空闲槽位的处理器就是在等待它自己，进程会因此挂起。
- **成批涌现的 pack 作为一个 pack 发送。**发送队列的槽位数是固定的（`[SendQueue]`，默认 128，TypeScript 和 Dart 中为
  32）。有些事件会一下子产生大量 pack：玩家传送到人群中、客户端带着一千个订阅重新连接、一次扫描发现许多变化。不要把这样的
  一大批 pack 逐个交给 `send`，也不要为罕见的峰值加长队列。在设计协议时找出这类事件，并声明一个 pack，把整批内容装进它的集
  合里，每种条目一个数组。这个 pack 在队列中只占一个槽位，它的 ID 也只发送一次。无论它多大，都和其他 pack 一样，分批经过发
  送缓冲区。

一台主机的程序有四个部分：

- 生成的代码，每次生成都会替换它，
- 运行时库，原样复制，
- 你在注入点中的代码，智能合并保留它，
- 你在生成的代码周围的代码，它始终是你的。

见[你写什么，生成什么](#what-you-write-and-what-is-generated)。
[就地读取，恒定内存](#read-in-place-constant-memory)把这种模型与整个文本正文作对比。
[运行时引擎](#the-runtime-engine-bytes-pulled-through-two-buffers)讲解时序和线程。

→ MANUAL：[运行时模型：每个方向一个缓冲区](MANUAL.zh-CN.md#the-runtime-model-one-buffer-per-direction) ·
[运行时的生成代码与你的代码](MANUAL.zh-CN.md#generated-code-and-your-code-at-runtime)

<a id="what-a-description-looks-like"></a>
### 描述长什么样

[本页顶部的那家商店](#adhoc)是一份完整的描述。它能通过 AdHocAgent 的所有检查。下面的列表说明每个部分变成什么，以及运行时
发生什么：

![Shop 描述变成了什么。左侧是简写形式的描述，省略了花括号、文档注释和编号表。它是一张橙色代码卡片，标题为“Shop.cs：整个系统”，带七个编号标记。1：struct Client : Host，InTS 和 InCS。2：struct Server : Host，InJAVA。3：class Order 中的 [MinMax(1, 100)] byte quantity。4：interface Link : Connects<Client, Server> 上的 [Resumable(30 * 60)]。5：状态 Start 的分支特性 [L____________<Shopping, Client.Login>]。6：RPC 行 (L____________, Pong) ping(Ping req)。7：interface Orders : Resumable<Client, Client.Order>。右侧是生成的内容和运行时发生的事情。顶部是三张黄色主机卡片：TypeScript 的 Client、C# 的 Client、Java 的 Server。每张卡片都有 pack、Link 连接、它的状态机和 ping Actor。中部是一个状态机，它被生成到两台主机中。从 Start 开始，客户端发送的 Login 进入 Shopping。在 Shopping 中，来自客户端的 Order 循环和来自服务器的 Welcome、Accepted 循环保持状态不变。所有其他 pack 在发送前就被拒绝。旁边是 ping：每次调用一个来自池的 Actor，依次经过 Call、Ping、Reply、Pong、End。回复到达调用方。下方是一个不带 note 的 Order 在线上的字节带。它有 ID、8 字节的 item、1 字节的 quantity（用了 7 位）和 1 字节空值位。ID 之后共 10 字节，没有名字，也没有标签。缺失的 note 只花 1 位。底部是一条时间线。在套接字 1 上，订单 O1 和 O2 通过，O3 在途中丢失。会话最多挂起 30 分钟，连同它的 Actor、状态、你的对象和日志。在套接字 2 上，客户端带着它的会话 ID 发送 Login，服务器调用 reclaim。对话再次处于 Shopping，O3 被重新发送一次。服务器的代码看到 O1、O2 和 O3，各一次，按顺序。](docs/img/readme-shop-walkthrough.zh-CN.svg)

- **项目和主机。**`Shop` 是项目。它的命名空间成为生成的代码的根命名空间（或包）。`Client` 和 `Server` 是主机，即系统中的
  程序。主机的文档注释指明它们的语言。客户端以 TypeScript 和 C# 生成，服务器以 Java 生成。
- **Pack。**这里的每个类都是一个 pack。发送 pack 的主机声明它，但 `Ping` 和 `Pong` 不同。它们声明在项目中，所以是每台主机
  都可以使用的公共 pack。`[MinMax(1, 100)]` 给 `quantity` 100 个可能值，所以它占 7 位。和所有字符串一样，`note` 可以缺失，
  缺失的 `note` 只花一个空值位。一个不带 note 的 `Order` 在其 pack ID 之后是 10 字节，没有字段名，也没有标签。其中 `item`
  占 8 字节，`quantity` 的位占 1 字节，空值位占 1 字节。
- **连接和分支。**`Link` 连接左侧主机 `Client` 和右侧主机 `Server`。在分支名中，`L` 或 `l` 表示左侧主机发送。`R` 或 `r`
  表示右侧主机发送。大写字母把对话推进到先列出的那个状态。小写字母保持状态不变。你在状态上写下面这五种形式：

  | 分支 | 谁发送 | 发送 pack 之后 |
  |:--|:--|:--|
  | `[l____________<Packs>]` | 左侧主机 | 状态不变 |
  | `[L____________<Next, Packs>]` | 左侧主机 | 双方都进入 `Next` |
  | `[____________r<Packs>]` | 右侧主机 | 状态不变 |
  | `[____________R<Next, Packs>]` | 右侧主机 | 双方都进入 `Next` |
  | `[_____lr_____<Packs>]` | 任一主机 | 状态不变 |

  `Packs` 是一个 pack 或一个元组，例如 `(Order, Cancel)`。`Next` 可以是 `End`（Actor 的一个实例结束）或 `Close`（连接关闭）。
- **状态。**对话从 `Start` 开始，它是第一个声明的状态。在 `Start` 中，只有客户端可以发送，且只能发送 `Login`。`Login`
  把双方都带入 `Shopping`。在 `Shopping` 中，客户端发送订单，服务器发送 `Welcome`、`Accepted` 和 `Catalog`，需要多少次就
  发送多少次。两台主机都得到这个状态机。如果当前状态不允许某个 pack，这个 pack 在发送前就会被拒绝。
- **RPC。**`ping` 用一行声明一次请求及其回复。AdHocAgent 把它变成一个独立的 Actor，带 `Call` 和 `Reply` 两个状态。每次
  调用都是池中的一个实例。因此，许多调用可以与商店对话同时进行。每个 `Pong` 都会到达发出请求的代码。
- **会话。**有了 `[Resumable(30 * 60)]`，套接字丢失不会结束会话。一个已识别的会话最多挂起 30 分钟，连同它的 Actor、它的
  状态和你的代码挂接的对象。客户端再次连接，并用它在 `Welcome` 中得到的会话 ID 再次登录。服务器的 `Login` 处理器调用
  `reclaim`，对话在 `Shopping` 中继续。
- **保证送达的订单。**`Resumable<Client, Client.Order>` 让客户端把每个 `Order` 保存在日志中，直到服务器确认它。认领之后，
  客户端重新发送途中丢失的订单。服务器的代码看到每个订单一次，按顺序。
- **编号表。**首次运行时，AdHocAgent 在 `interface Shop` 上方写入两张表。第一张表给 pack 编号。它还给分支发送的七个 pack
  分配线路 ID。第二张表给项目、它的主机、它的连接和它的 Actor 编号。上面的清单没有显示这两张表，也没有显示 AdHocAgent 加到
  分支特性上的短标记。

`AdHocAgent .\Shop.cs` 接收三个主机文件夹：`InTS/Client`、`InCS/Client` 和 `InJAVA/Server`。每个文件夹包含 `gen/`、`lib/`
和 `LICENSE-GRANT.md`。这个文件的每个部分在[功能](#capabilities)中都有一个小节。[快速入门](#getting-started)逐步展示首次
运行。

→ MANUAL：[描述文件](MANUAL.zh-CN.md#the-description-file) · [Pack](MANUAL.zh-CN.md#packs) ·
[用 MinMax 收窄字段](MANUAL.zh-CN.md#narrowing-a-primitive-field-with-minmax) ·
[分支与分支特性](MANUAL.zh-CN.md#branches-and-the-branch-attributes) · [RPC 方法](MANUAL.zh-CN.md#rpc-methods) ·
[标识与认领](MANUAL.zh-CN.md#identity-and-reclaim) · [保证送达](MANUAL.zh-CN.md#guaranteed-delivery) ·
[编号表](MANUAL.zh-CN.md#numbers-tables)

<a id="why-a-binary-protocol-not-http"></a>
## 为什么是二进制协议而不是 HTTP

*两种方法的对比：带文本正文的请求/响应，以及 AdHoc 在长连接上的二进制 pack。下面每一个 AdHoc 数字
都按 [MANUAL.md](MANUAL.zh-CN.md) 中的规则计算得出。*

带文本正文的请求/响应易读，你可以很快上手。但每条消息都要为此付出代价：

- 字段名随每条消息一起发送，
- 解析器把每个字节读好几遍，
- 整个正文都在内存中，
- 服务器只能应答，
- 连接断开后，一些请求的结果无从得知。

AdHoc 使用另一种方法。pack 是二进制的，两端事先都知道它们的布局。一条连接承载完整的对话。AdHoc 生成的代码让这一切像文本
方法一样容易。

| | 请求/响应，文本正文 | AdHoc |
|:--|:--|:--|
| 线上的一个字段 | 它的名字，然后是写成文本的值 | 只有它的值，占其声明范围所需的位 |
| 如何读取一条消息 | 缓冲正文、分词、按名匹配、转换数字、构建对象 | 每个字段在到达时从接收缓冲区中读取 |
| 一条消息的内存 | 随消息增加 | 每条连接两个固定缓冲区，对所有大小都一样 |
| 谁可以发送 | 客户端问，服务器答 | 每一侧，同时在多场对话中 |
| 交换的规则 | 在每个处理器里手工再查一遍 | 一个生成的状态机，两端相同 |
| 连接断开 | 结果未知的请求、重试、重复 | 会话被挂起，然后继续。你选定的 pack 只到达一次，按序到达。 |
| 大的或无尽的数据 | 一个完整的正文。二进制内容要重新编码成文本。 | `Stream` 字段分块传输，经过同样的两个缓冲区 |
| 路由与版本 | 每个请求都带主机、路径和版本 | 在共享端口上，每个套接字一个字节。在独立端口上，一个字节都不用。 |

<a id="fewer-bytes-on-the-wire"></a>
### 线上字节更少

在线上，一个 pack 是它的 id，后面紧跟它的字段，字段之间没有间隙。没有名字，没有标签，也没有长度。字段凭位置识别，它声明的
范围决定它的宽度。`Reading` pack 是 MANUAL 中的一个完整示例：

```csharp
class Reading
{
    string?                 label;
    ushort                  sensor;
    [MinMax(-11, 75)] short celsius;   // 87 个值：7 位
    bool                    alarm;     // 1 位
    [X(2_000, 20_000)] int  pressure;  // 从 20 000 起算的 varint
    uint?                   sequence;  // 缺失：一个空值位
    [D(16)] ushort[,]       samples;   // 最多 16 项：长度占 1 字节
}
```

设 `label = "ok"`、`sensor = 513`、`celsius = 20`、`alarm = true`、`pressure = 20 001`、`samples = [1, 2]`，
并让 `sequence` 保持缺失。这样，这个 pack 就是 **15 字节**，其中 pack id 占一个字节。同样的数据写成文本正文是 **86 字节**：
`{"label":"ok","sensor":513,"celsius":20,"alarm":true,"pressure":20001,"samples":[1,2]}`。其中 56 字节是字段名及其引号和
冒号。如果你把这个正文作为请求发出，还要加上最简的请求行和头部：`POST /r HTTP/1.1`、`Host: h`、`Content-Length: 86`
（49 字节）。每个请求还会得到一个最简应答：`HTTP/1.1 204 No Content`（27 字节）。总计 **162 字节**，是 15 字节的十倍多。

![按比例绘制的两种 Reading 发送方式。上方是一次 162 字节的请求/响应交换。它有 49 字节的最简请求行和头部、86 字节的文本正文，以及 27 字节的最简应答。在文本正文中，56 字节是带引号和冒号的字段名。下方是同一个 Reading 作为 15 字节的 AdHoc pack，逐字节放大。它有 pack id、2 字节的 sensor，以及一个位字段字节中的 celsius 和 alarm。然后是第二个位字段字节，其中有 pressure 的长度位，然后是 pressure 的一个载荷字节，以及一字节的空值位。最后是 3 字节的标签“ok”和 5 字节的 samples。如果协议没有声明应答，AdHoc 就不发送应答。](docs/img/readme-bytes-vs-text.zh-CN.svg)

这些规则得出这 15 字节：

- **基元类型字段的宽度由它的范围决定，而不是它的类型。** `[MinMax]` 存的是 `value - min`。小于 128 的区间变成
  几位的位字段，与 pack 的其他位字段打包在一起。不超过 255 的区间占一个字节。更宽的区间恰好占用它所需的字节数：
  80 000 个值占 3 字节。
- **varint 从值聚集的位置起算。** `[A]`、`[V]` 和 `[X]` 指定下界、上界或中心。只有到该点的距离在线上传输。
  `pressure = 20 001` 只花一个载荷字节和一个长度位。文本 `20001` 要花五个字节。声明的范围是硬性限制。在 `[X]` 中，先写边界，再写中心：

  ```csharp
  [A(1_000, 9_000)]  short chunk_len;   // 多数接近下界 1 000；以 value - 1 000 发送
  [V(30_000, 0)]     int   lease;       // 多数接近上界 30 000；以 30 000 - value 发送
  [X(2_000, 20_000)] int   pressure;    // ✓ 围绕 20 000 的 18 000 … 22 000
  [X(50, 20_000)]    int   pressure;    // ✗ 只有 19 950 … 20 050，而且会被拒绝：装得进一个字节的区间应当用 [MinMax]
  ```
- **值保持它们的自然宽度。** 一个 `DateTime` 是 6 字节。文本 `2026-10-04T20:57:49.014Z` 是 24 字节。以一秒精度覆盖
  50 年的 `DateTimeDef` 是 4 字节。`[D(32)] Binary[]` 中的 SHA-256 恰好是 32 字节。写成十六进制文本，它是 64 字节。缺失的值
  只花一个空值位，或位字段内的一个空闲编码。
- **小 pack 变成一个整数。** 如果一个 pack 的字段能装进 64 位，这个 pack 就是 Value Pack。生成器把它生成为单个基元类型，
  没有对象（在 TypeScript 中，只在它能装进 53 位时如此）。Value Pack 在每种语言中写出相同的字节。

→ MANUAL：[pack 在线路上的布局](MANUAL.zh-CN.md#the-layout-of-a-pack-on-the-wire) ·
[用 MinMax 收窄字段](MANUAL.zh-CN.md#narrowing-a-primitive-field-with-minmax) ·
[Varint](MANUAL.zh-CN.md#varint-declaring-where-values-cluster) · [时间类型](MANUAL.zh-CN.md#time-types) · [Binary](MANUAL.zh-CN.md#binary) ·
[缺失的值](MANUAL.zh-CN.md#absent-values-on-the-wire) · [Value Pack](MANUAL.zh-CN.md#value-packs)

<a id="read-in-place-constant-memory"></a>
### 就地读取，恒定内存

通常，接收方要分多遍读取文本正文。接收方：

- 等整个正文到齐，
- 对它分词，
- 按名字查找键，
- 转换数字，
- 给字符串反转义，
- 构建一棵通用树，
- 把这棵树复制进类型化对象。

每一遍都把每个字节再读一次，而且大多数遍都会分配内存。

AdHoc 接收器只走一遍。它读取 pack id，并选出生成的处理器。处理器直接从接收缓冲区读取每个字段，位置由描述设定。解码从不
等待整个 pack。字符串以它的 UTF-16 码元在线上传输，每个码元是一个小 varint。因此，字符串从不转成 UTF-8 再转回来。

发送器以同样的方式工作，方向相反。`send` 只把 pack 放入队列。当套接字能接收字节时，发送器把 pack 写入发送缓冲区。无论
发送前还是接收后，运行时都不会为整个序列化的 pack 创建一个字节数组。两个方向都按套接字缓冲区的份额工作，这个缓冲区可以
小到 **256 字节**。一个 1 GB 的 pack 经过 256 字节的缓冲区，方式和一个 10 字节的 pack 一样。

抽象 pack 根本没有生成的对象。发送时，生成的代码从你自己的结构读取每个字段。接收时，生成的代码把每个字段写入你的结构。

![两条接收路径，从左到右。文本路径有这些阶段：套接字、缓冲区中的整个正文、分词器、按名匹配键、数字转换与反转义。然后是一棵通用树、一个类型化对象和校验。每个分配内存或再次复制字节的阶段都标有一个红点。AdHoc 路径有这些阶段：套接字、一个重复使用的接收缓冲区，以及选择生成的处理器的 pack id。然后每个字段在其声明的位置被读取，读入你的对象，或经由你自己的 setter。如果缓冲区末尾切断了一个值，这个值会在一小块解析器状态中等待。](docs/img/readme-parse-paths.zh-CN.svg)

因此，内存取决于连接，而不取决于消息。一条连接有一个发送缓冲区和一个接收缓冲区。你的代码选择它们的大小（在 C# 中，默认是
1024 字节）。无论哪个方向，运行时都从不分配 pack 大小的缓冲区。一个 1 GB 的 `Stream` 字段和 15 字节的 `Reading` 使用同样的
两个缓冲区。在序列化路径上，10 000 条连接各配 1 KB 缓冲区，约占 20 MB。

一个 pack 可以比每台主机的内存都大。为此，pack 的主体必须放在 `Stream` 字段中，或放在由你的代码逐段填充的抽象 pack 中。
当数据汇无法接收更多数据时，传输层停止从套接字读取。这样，未读的数据在网络中等待，而不是在内存中。

![一条消息所占的内存与消息大小的对比。两条轴都是对数刻度，从 1 KB 到 1 GB。整个文本正文是一条上升的对角线：内存随消息增加。AdHoc 是一条平线，位于每条连接两个缓冲区处。侧栏列出这些事实。10 000 条连接各配 1 KB 缓冲区，约占 20 MB。1 GB 的 Stream 字段使用同样的两个缓冲区。数据汇满了就停止读取，所以数据在网络中等待。pack 对象、送达日志和编解码器上下文另行计算。](docs/img/readme-constant-memory.zh-CN.svg)

有些内存在这条路径之外，MANUAL 列出了它们：

- 具体 pack 的对象，
- 保证送达的日志，
- 压缩和加密阶段的上下文。

→ MANUAL：[运行时模型：每个方向一个缓冲区](MANUAL.zh-CN.md#the-runtime-model-one-buffer-per-direction) ·
[接收](MANUAL.zh-CN.md#receiving-bytes-are-consumed-where-they-land) · [发送](MANUAL.zh-CN.md#sending-the-transport-pulls-the-bytes) ·
[序列化路径上的内存](MANUAL.zh-CN.md#memory-on-the-serialization-path) ·
[线路上的字符串](MANUAL.zh-CN.md#strings-and-lengths-on-the-wire) ·
[抽象 pack](MANUAL.zh-CN.md#abstract---your-code-holds-the-data)

<a id="both-sides-speak-many-conversations-at-once"></a>
### 双方都能发送，多场对话同时进行

在请求/响应中，只有客户端可以先发送。为了得到服务器的事件，客户端必须轮询、保持请求打开，或者使用一个带自己协议和登录的
第二信道。并行操作变成并行请求，你的代码必须手工把它们与各自的应答对应起来。

在 AdHoc 连接上，每个分支指明发送的一侧。`l`/`L` 是左侧主机，`r`/`R` 是右侧主机，`_____lr_____` 是任一主机。函数组 Actor
给每一侧随时可用的单向函数。你不用为它们创建或跟踪 Actor 实例：

```csharp
interface Notify : Actor
{
    [____________r<(Note, Alert)>]   // 服务器想推就推
    struct Messages { }

    [l____________<Flag>]            // 设备想发就发
    struct Flags { }
}
```

一条连接上的多个 Actor 是相互独立的对话。例如，文件传输可以在一个 Actor 中运行，聊天在另一个 Actor 中运行，共用同一个
套接字。在合适的地方，你也可以使用请求/响应。`(L____________, Pong) ping(Ping req);` 是一个 RPC 方法。当池中有现成的实例时，
任何一侧都不必为每次调用分配 Actor 对象。服务器也可以是发出请求的一方。

![两条时间线。左侧是请求/响应。客户端一次又一次轮询服务器。一次轮询没有发现新东西。然后服务器上发生一个事件，它一直等待（一个沙漏表示这一点），直到下一次轮询取走它。替代方案是一个带自己协议和登录的第二信道。右侧是设备与服务器之间的一条 AdHoc 连接。pack 双向传输，相互交错，每场对话一种颜色。一次登录和一个 Reading 在 Actor0 中。服务器的 Note 和 Alert 以及设备的 Flag 在 Notify 函数组中。Job、Progress 和 Done 在一个有状态的作业中。一次 ping 调用有它的 Pong 应答。这一切都在一个套接字上，只需一次登录，没有轮询。](docs/img/readme-push-vs-request.zh-CN.svg)

→ MANUAL：[分支与分支特性](MANUAL.zh-CN.md#branches-and-the-branch-attributes) ·
[函数组 Actor](MANUAL.zh-CN.md#function-group-actor) ·
[Actor：独立的对话](MANUAL.zh-CN.md#actors-independent-conversations-on-one-connection) ·
[RPC 方法](MANUAL.zh-CN.md#rpc-methods) · [四种 Actor](MANUAL.zh-CN.md#four-kinds-of-actor)

<a id="a-conversation-with-rules-not-stateless-calls"></a>
### 有规则的对话，而不是无状态调用

无状态调用自带上下文。因此，每个处理器都必须手工再做一遍同样的检查。这个客户端登录了吗？这一步现在允许吗？这是不是早前
某一步迟到的副本？

在 AdHoc 中，规则是描述的一部分。状态是空结构。分支说明每一侧可以发送哪些 pack，以及每个 pack 通向哪个状态。两台主机得到
同一个生成的状态机。两台主机在同一个 pack 上进入下一个状态，不需要额外的消息：

```csharp
interface Work : Actor
{
    int Actor.MaxActiveInstances => 4;   // 一条连接上最多同时四个作业

    [____________R<Running, Job>]        // 服务器启动一个作业
    struct Start { }

    [l____________<Progress>]            // 设备报告进度，次数不限
    [L____________<End, Done>]           // ……然后结束作业
    struct Running { }
}
```

在 pack 发送之前，当前状态检查它。如果状态不允许这个 pack，它会以 `DISCARDED_BYSTATE` 被拒绝。在接收侧，意外的 id 会进入
接收器的错误处理器。在带实例的 Actor 中，每个 pack 都有一个 4 位 epoch，epoch 会丢掉来自更早状态的迟到 pack。处理器得到的是
下一个状态的发送器。因此，它只能用该状态允许的 pack 应答。`[Deadline]` 和 `[Idle]` 结束一个停滞的实例，连接保持不变。

只有**主导**某个状态的一侧才能把对话推进到下一个状态。这一侧就是在该状态中分支带大写字母的一侧。另一侧只能发送该状态的
停留 pack。一个状态里有两个主导方会造成竞争，AdHocAgent 会拒绝它：

```csharp
[l____________<Progress>]
[L____________<End, Done>]
[____________R<End, Abort>]    // ✗ "has transitions of both sides, L____________ and ____________R: one side leads a state"
struct Running { }

[l____________<Progress>]
[____________r<Abort>]         // ✓ 服务器只是请求：Abort 是停留 pack
[L____________<End, Done>]     //   而主导 Running 的设备来结束它
struct Running { }
```

![左侧是无状态调用：三个请求（start、progress、done）。每个请求都在一个灰色动作周围做同样的橙色手写步骤：加载会话、检查登录、检查阶段、执行、保存。右侧是一个 AdHoc Actor。设备和服务器各有同一个生成的状态机的一个副本：Start、Running、End。双方在那个唯一的 Job pack 上从 Start 进入 Running。在 Progress 上，它们停留在 Running。在 Done 上，它们进入 End，这会释放这一对。下方有两个红叉。第一，Actor 还在 Start 时发送的 Done 在发出前就以 DISCARDED_BYSTATE 被拒绝。第二，来自更早状态的迟到 pack 带着旧的 epoch，接收器丢弃它。](docs/img/readme-conversation-vs-calls.zh-CN.svg)

→ MANUAL：[状态](MANUAL.zh-CN.md#states-the-phases-of-a-conversation) ·
[主导状态的一方](MANUAL.zh-CN.md#the-side-that-leads-a-state) ·
[生成器为 Actor 和状态产出什么](MANUAL.zh-CN.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline 和 Idle](MANUAL.zh-CN.md#per-instance-timers-deadline-and-idle)

<a id="sessions-and-delivery-that-survive-a-lost-socket"></a>
### 会话与送达：扛得住套接字丢失

请求/响应连接断开时，一些请求的结果无从得知。服务器收到它们了吗？执行了吗？每次重试都可能造成重复。因此，服务要加上
幂等键、去重表，每次重连还要重新登录。

`[Resumable(seconds)]` 把会话和它的套接字分开。如果一个已识别对端的套接字丢失了，而且不是你的代码关闭的，会话就被挂起。
它的 Actor、Actor 的状态，以及你的代码挂接在它们上面的一切都保留下来，只是没有套接字，也没有缓冲区。对端再次连接，照常
登录，认领会话，并在原来的状态上继续。`Resumable<HOST, PACKS>` 为你列出的 pack 加上保证送达。这些 pack 只到达一次，并且
按序到达，跨过套接字丢失也是如此。在 `[UDP(seconds)]` 连接上，所有 pack 在两个方向上都保证送达。你只需列出可以丢失的 pack。

```csharp
[Resumable(30 * 60)]                                                // 丢失的会话为它的对端等待 30 分钟
interface Link : Connects<Device, Server>
{
    // ... 状态和 Actor ...
    interface FromDevice : Resumable<Device, (Reading, Done)> { }   // 这些只到达一次、按序到达
}
```

生成的代码发现并修复丢失，不需要你的代码：

```csharp
[ReceiveTimeout(30)]                    // 在套接字上沉默 30 秒的对端即视为已不在（未声明时为 60 秒）
interface Chat : Connects<Client, Server> { /* ... */ }
```

- **安静的链路不是死掉的链路。**你不用写心跳。在空闲的链路上，生成的服务 pack `Pulse_`（一个字节）让对端知道链路还活着。
  承载 pack 的链路不发送 `Pulse_`。
- **客户端自动再次连接。**如果客户端已挂起的会话仍要发送保证送达的字节，客户端会带退避地重新拨号。如果会话仍需要链路，
  而客户端的链路慢到几乎无法使用，客户端也会重新拨号。

→ MANUAL：[连接超时](MANUAL.zh-CN.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[客户端何时自己重新拨号](MANUAL.zh-CN.md#when-the-client-dials-again-by-itself)

![一个会话位于两个套接字之上。套接字 1 在 pack 4 和 5 还在途中时丢失。会话连同处于 Working 状态的 Actor 一起被挂起，最长为声明的秒数。在套接字 2 上，对端登录并认领会话。Actor 在同一状态上继续。pack 4 和 5 从发送方的日志中重新发送，在 6 和 7 之前。你的代码看到每个 pack 一次，按顺序。](docs/img/tldr-session.zh-CN.svg)

这个保证的代价是已知的。发送方把每个保证送达的 pack 复制进一份日志。最新的字节在内存中，系统把它们映射到一个文件。其余字节写入 4 MB 的文件，最多
到 `resumable_megabytes`（默认 100 MB）。接收方每收到 64 KiB 保证送达的 pack，就发送一个 `Confirm_`。`Confirm_` 是一个只有
id 的服务 pack：id 为一个字节时只有 1 字节，约 0.002 %。服务 pack 自动为项目生成。你不用声明它们。pack 自身不为这个保证
携带任何东西。在请求/响应中，同样 64 KiB 的 15 字节读数是 4 369 个请求，每个请求都要等待自己的应答。

<details>
<summary>崩溃或断电之后的日志</summary>

日志从一个已识别会话的第一个套接字起就在文件中。在崩溃、被杀死或重启之后，下一个进程可以从这些文件中接管这个会话。会话从
上一个进程停下的地方继续。会话还可以在断电后继续。为此，在 `resumable_megabytes` 旁边设置 `int resumable_sync_ms => 10;`。
这样，运行时会在下面这些时候把日志同步写入磁盘：

- 一个 pack 完整，并且上一次同步已过去 10 ms 或更久时，
- 队列变空时。

在 NVMe 磁盘上，一次同步花 0.3-0.5 ms，而且没有任何东西等待它。有了 `resumable_sync_ms`，断电最多丢失最后 10 ms 的
pack，接收方会被告知这些 pack 已丢失。没有 `resumable_sync_ms`，断电会结束会话。

</details>

![确认 64 KiB 保证送达的 15 字节 pack 的代价，画成同一比例（1 px 对应 160 字节）的两条柱。请求/响应：4 369 个应答，每个至少 27 字节，共 117 963 字节。AdHoc：一个服务 pack Confirm_，只有 pack id。它是 1 字节，约为数据量的 0.002%，在此比例下不足一个像素。服务 pack 为项目生成，pack 自身不为保证携带任何字节。](docs/img/readme-ack-cost.zh-CN.svg)

→ MANUAL：[什么是会话](MANUAL.zh-CN.md#what-a-session-is) · [挂起会话](MANUAL.zh-CN.md#parking-a-session) ·
[身份与认领](MANUAL.zh-CN.md#identity-and-reclaim) · [保证送达](MANUAL.zh-CN.md#guaranteed-delivery) ·
[保证的代价](MANUAL.zh-CN.md#what-the-guarantee-costs) · [UDP 连接](MANUAL.zh-CN.md#udp-connections)

<a id="streams-instead-of-whole-bodies"></a>
### 用流代替整个正文

请求/响应的正文是一个整体。文本正文里的二进制内容必须重新编码，base64 会把 1 GiB 变成约 1.33 GiB。没有终点的实时数据流
根本无法放进一个请求。

`Stream` 字段以块的形式在线上传输：`[len][data] … [0x0000]`。开头不需要总大小，数据源结束时流就结束。仅凭成帧就能看出流的
结束。因此，中继可以转发流，存储可以保存流，两者都不用解码任何内容。运行时把你的数据源直接读进套接字缓冲区，并写入你的
数据汇。成帧的代价是每块 2 字节，配 1 KB 缓冲区时约 0.2 %。`[S(N)]` 给流设定上限，两侧都执行这个上限。

```csharp
class Upload
{
    [D(+255)]          string name;
    [S(1_000_000_000)] Stream bytes;   // 最多 1 GB，走的还是那两个套接字缓冲区
}
```

![左侧是作为文本正文的 1 GiB 文件。base64 重新编码后，柱条变长三分之一。整个正文在一个内存框中，或者写入临时文件。右侧是同一个文件作为 AdHoc Stream 字段。你的数据源向一个固定大小的套接字缓冲区供数据。一列块走向你的数据汇，以 0x0000 终止符结束。每个块是 2 字节的长度加上约一个缓冲区的数据。数据汇前面有一道大小上限闸门 S(N)。超过 N 字节会导致失败，两侧都检查这一点。](docs/img/readme-stream-vs-body.zh-CN.svg)

→ MANUAL：[Stream 成帧](MANUAL.zh-CN.md#stream-framing---chunked-and-interruptible) ·
[大小上限](MANUAL.zh-CN.md#the-size-cap-of-a-conduit---sn) ·
[完整示例：任意大小的归档](MANUAL.zh-CN.md#worked-example---delivering-an-archive-of-any-size)

<a id="the-checks-a-server-would-write-by-hand"></a>
### 服务器本该手写的检查

文本端点接受所有字符。它的处理器要检查很多东西：

- 消息的类型，
- 字段是否存在、类型是否正确，
- 字符串和列表的长度，
- 正文的大小，
- 这个调用现在是否允许，
- 一个客户端同时运行多少个操作，
- 超时。

客户端还要把其中一半的检查再做一遍。

在 AdHoc 中，声明变成检查。这些检查在你的处理器得到 pack 之前运行：

| 检查 | 来自 |
|:--|:--|
| 这是哪种消息 | pack id。如果接收器无法分发某个 id，它会把连接当作断开的链路关闭。可恢复的会话被挂起。在串行线路上，它只丢弃那一帧。 |
| 字段存在、类型正确 | 布局本身：描述设定位置、类型和空值位 |
| 字符串和集合长度 | `[D(+N)]` 和 `[D(N)]`，默认 255。C# 运行时在分配过长的字符串之前就拒绝它。 |
| 原始流的大小 | `[S(N)]`，两侧都查 |
| 现在允许，不是过期的 | 状态守卫（发送 pack 时为 `DISCARDED_BYSTATE`）和 epoch |
| 并发 | `MaxActiveInstances`：如果对端打开的实例比上限多一个，这个对端就被视为敌意，连接被中止 |
| 停滞的对端或步骤 | 连接上（对端已不在）和状态上（某一步没有完成）的 `[ReceiveTimeout]`、`[TransmitTimeout]`、`[Deadline]`、`[Idle]` |
| 值的范围 | 以 `MIN` / `MAX` 常量发布。你的代码仍必须在调用 setter 之前检查输入。 |

![一条简化的接收流水线，由生成的闸门组成，从左到右，位于到达的字节和你的处理器之间。闸门 1：pack id 是否已知？闸门 2：当前状态是否允许这个 pack？闸门 3：Actor 实例是否在 MaxActiveInstances 之内，并且在当前 epoch 上？闸门 4：字符串、集合和流是否在其声明的上限内？每个闸门下方都有一个红色出口。出口 1：把连接当作断开的链路关闭。可恢复的会话被挂起。在串行线路上，只丢弃那一帧。出口 2：错误处理器收到报告。出口 3：中止连接，或丢弃过期的 pack。出口 4：按溢出拒绝。下方是一条计时器带：ReceiveTimeout、TransmitTimeout、Deadline、Idle。在尽头，你的处理器得到一个类型化的 pack 和下一个状态的发送器。](docs/img/readme-checks.zh-CN.svg)

→ MANUAL：[按线路 ID 分发](MANUAL.zh-CN.md#dispatch-by-wire-id-and-uniqueness) · [字符串](MANUAL.zh-CN.md#strings) ·
[集合上限](MANUAL.zh-CN.md#collection-limits-_defaultmaxlengthof) ·
[打开 Actor 实例及其上限](MANUAL.zh-CN.md#opening-an-actor-instance-and-its-limit) ·
[连接超时](MANUAL.zh-CN.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[范围常量](MANUAL.zh-CN.md#range-constants-in-the-generated-code)

<a id="routing-paid-once-per-socket"></a>
### 路由每个套接字只付一次

请求/响应按主机和路径路由每一个请求。版本放在路径段或头部中。服务两个版本的处理器必须按版本分支。

AdHoc 多路复用器在一个端口上服务一台主机的多条连接。每个套接字以一个字节开始：拨号主机的 mux id。这个字节每个套接字只发送
一次，从不按 pack 发送。在它之后，这个套接字就是它所属连接的一条普通链路。对端的新一代是一台新主机，有自己的连接。旧的一代
保持冻结，一个端口服务两代。处理器从不需要问另一侧是哪个版本。

```csharp
interface Port : Multiplex<(Link, LinkV1)> { }   // Device 和 DeviceV1 拨入同一个端口
```

同一个端口还可以服务浏览器。把 `HTTP<Host>` 加入多路复用器：它不是连接，它表示这个端口还发送该主机的页面，并接受它的
WebSocket。这样，浏览器和原生对端使用同一个端口。

```csharp
interface LampPort : Multiplex<(Control, HTTP<Lamp>)> { }   // 为浏览器提供页面和 WebSocket，为 Panel 提供普通 TCP
```

![上方是请求/响应：一排请求。每个请求在正文之前都以同样的灰色路由块开始：方法、带版本段的路径、主机。下方是 AdHoc。多路复用端口为每个套接字读取一个字节，即拨号主机的 mux id，并把套接字交给它的连接。Device 的字节交给 Link，DeviceV1 的字节交给冻结的 LinkV1。此后，套接字只承载 pack。](docs/img/readme-route-once.zh-CN.svg)

→ MANUAL：[被多路复用套接字的首字节](MANUAL.zh-CN.md#the-first-byte-of-a-multiplexed-socket) ·
[主机的 mux id](MANUAL.zh-CN.md#the-mux-id-of-a-host) ·
[多路复用端口上的 HTTP](MANUAL.zh-CN.md#http-on-a-multiplexed-port) ·
[同一端口后的多代](MANUAL.zh-CN.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[新一代就是一个新主机](MANUAL.zh-CN.md#a-new-generation-is-a-new-host)

<a id="middle-tiers-that-carry-what-they-cannot-read"></a>
### 中间层：搬运它读不懂的东西

在请求/响应中，中间的代理通常会终止加密，并读取经过它的所有数据。保存消息的存储要解析这些消息。或者，它按文本保存消息，
每次读取时再解析一遍。

AdHoc 的做法不同：

- **一个特性加密传输层。** 在连接上加 `[Noise]`：`[Noise(NoiseAttribute.Pattern.NK)]`、`IK`、`XX` 或 `KK`。这样，连接两端
  通过一次 Noise 握手商定密钥。之后，它们用 ChaCha20-Poly1305 封装每条记录。静态密钥归你：生成的区域“The keys of Noise”
  从文件或环境变量返回它们。没有 `[Noise]`，传输层就没有额外开销。TLS 位于传输层之下，也位于 `[Noise]` 之下。你的代码为每条
  连接选择 TLS：[加密与认证](MANUAL.zh-CN.md#encryption-and-authentication)。
- **用 TLS 还是 Noise，是信任问题，不是密码学问题。** 当双方互不相识时，TLS 是好的选择。这时，它们从第三方得到信任：证书、
  证书颁发机构、域名。当两端都属于你，并且由你自己分发密钥时，Noise 是好的选择。密钥内置在客户端里，或者随客户端拨号的地址
  一起给出。这样，你就没有需要续期的证书，也没有需要商定的版本和加密算法。固定一张证书的 TLS 给出同样类型的信任，但需要更多
  维护：[选择开启什么](MANUAL.zh-CN.md#choosing-what-to-switch-on)。
- **内容的压缩和加密是声明。** `[Zstd]`、`[ChaCha20]` 和你自己的阶段是字段、pack 或连接上的特性。如果一个 pack 永远不会
  超过 1024 字节（默认上限），AdHocAgent 就去掉它的压缩阶段。
- **中继转发封装好的字节。** 在虚拟连接上，变换链从一端运行到另一端。生成的中继转发字节，不需要 schema，不需要密钥，内存
  恒定。
- **存储保存它读不懂的东西。** 有了 trim，存储可以把载荷按原始字节保存，即使载荷经过压缩和加密也可以。远端仍然收到类型化
  的对象。
- **代价是已知的。** 每个 pack 上的加密为每个 pack 增加 12 个明文字节。单独的 `[ChaCha20]` 提供机密性，但不提供完整性。

→ MANUAL：[加密算法的密钥](MANUAL.zh-CN.md#keys-of-a-cipher) · [内置阶段](MANUAL.zh-CN.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[内置阶段的保证](MANUAL.zh-CN.md#what-the-built-in-stages-guarantee) ·
[虚拟连接与中继](MANUAL.zh-CN.md#virtual-connections-and-relays) · [Trim](MANUAL.zh-CN.md#trims)

<a id="where-text-and-requestresponse-still-win"></a>
### 文本和请求/响应仍然胜出的地方

字段按位置识别的二进制协议有真实的代价：

- **字节不自描述。** 在线上，只有 pack id 和字段位置识别数据。在多路复用端口上，还有一个字节（主机的 mux id）识别对端。没有描述，你就
  读不懂抓到的数据包。
- **你不能就地添加字段。** 如果你增加、删除或重排一个字段，就得到另一个 pack。这时，你必须一起重新生成和部署两端。你无法
  更新的对端留在冻结的一代上。这适用于你能列出的对端，但不适用于代数不限的开放生态。
- **varint 需要放在正确位置的基准。** 如果 varint 的基准放得不好，这个 varint 可能比定宽字段花费更多。对于在一个范围内均匀
  分布的值，请用 `[MinMax]`，而不是 varint。varint 只在值聚集的地方才有优势
  （[线上字节更少](#fewer-bytes-on-the-wire)展示了两者）。

在下面这些情况下，文本请求/响应是更简单的选择：

- 供你不认识的客户端使用的公共 API，
- 人们用通用工具检查的流量，
- 很少发生的小调用。

见 [AdHoc 不适用的情况](#when-adhoc-is-not-the-right-tool)。

→ MANUAL：[pack 与对端如何区分](MANUAL.zh-CN.md#how-packs-and-peers-are-told-apart-on-the-wire) ·
[字段顺序是线上格式的一部分](MANUAL.zh-CN.md#the-order-of-fields-is-part-of-the-wire-format) ·
[何时适合把各代分开](MANUAL.zh-CN.md#when-separate-generations-fit) · [varint 何时吃亏](MANUAL.zh-CN.md#when-varint-loses)

<a id="packs-that-cost-almost-nothing"></a>
## 几乎零成本的 pack

*AdHoc 如何让 pack 变得廉价。pack 可以只有它的 id。多个值可以共享位。pack 可以是一个数字，也可以没有对象。*

pack 通常是一个对象。这个对象要分配、填充、序列化。在对端，字节又被解析成另一个对象。只要数据允许，AdHoc 就去掉这些成本。其中大部分决定由生成器替你做出。

| 名称 | 它是什么 | 在线上 | 在内存中 |
|:--|:--|:--|:--|
| [空 pack](#empty-packs-a-message-that-is-only-its-id) | 分支发送的、没有字段的 pack | 只有它的 pack id | 每个 pack 都不分配 |
| [位字段](#bit-fields-small-values-share-the-packs-bits) | 所有编码能装进 7 位的字段：`bool`、`bool?`、小枚举和小范围 | 每个 1 到 7 位，紧凑排在一起 | 在 pack 内部，按普通值读取 |
| [Value Pack](#value-packs-a-pack-that-is-a-number) | 字段合计能装进 64 位的 pack | 它的 id 和它的位，向上取整到整字节 | 一个整数：没有对象，没有指针 |
| [带头部的空 pack](#beyond-64-bits-an-empty-pack-with-a-header) | 对 Value Pack 来说太宽、单独发送的值：空 pack 的头部字段 | 它的 id 和头部位 | 没有对象：值在队列中，是接收缓冲区上的视图 |
| [无实现的 pack](#packs-without-implementation-straight-into-your-own-structures) | 覆盖在你自己对象之上的接口 | 与任何 pack 相同的字节 | 没有生成的对象：字节直接进入你的结构 |

<a id="empty-packs-a-message-that-is-only-its-id"></a>
### 空 pack：只有 id 的消息

**空 pack** 是一个没有字段、由分支发送的类。很多时候，唯一的信息就是“发生了”：例如一个事件、一条命令、一次确认或一次状态转换。空 pack 本身就是这条信息：

```csharp
/// <see cref="InCS"/>
struct Server : Host
{
    public class Shipped { }        // 空 pack：事件本身
}

interface Link : Connects<Client, Server>
{
    [L____________<Waiting, Client.Order>]
    struct Start { }

    [____________R<Start, Server.Shipped>]      // 空 pack 让对话继续推进
    struct Waiting { }
}
```

![三个面板。你声明没有字段的 public class Shipped { }，并在状态 Waiting 上写分支 [____________R<Start, Server.Shipped>]。这个分支是一次不带数据的转换。在线上，普通 pack 是 id，后面跟着它的字段。空 pack 只有 id：只要连接的 id 装得进一个字节，它就是一个字节。生成的接收方是 Shipped.Handler.ONE，唯一的实例，没有任何东西要读。这个 pack 把状态机从 Waiting 推进到 Start，每个 pack 都不分配。下方：一百万个 Shipped pack 在线上花费一百万个 id，没有对象。作为字段类型，空 pack 变成 bool：存在或缺席。没有任何分支发送的空类是常量集，不是 pack。](docs/img/readme-empty-pack.zh-CN.svg)

- **线上只有 id。** 接收器用相同的固定字节数读取连接的每个 pack id。只要该连接最大的 id 装得进一个字节，就是一个字节。空 pack 在 id 后面什么都不加。
- **什么都不分配。** 一百万个 `Shipped` pack 在线上花费一百万个 id，内存中没有对象。
- **它推进状态机。** 分支中的空 pack 是一次不带数据的转换（上面的 `Waiting` → `Start`）。两端的生成代码像检查任何其他 pack 一样检查它。
- **作为字段类型，它变成 `bool`。** 以空 pack 为类型的字段只能存在或缺席。因此，AdHocAgent 把这个类型替换成 `bool`，并给出警告。没有任何分支发送的空类不是 pack。它变成常量集：存放常量和嵌套声明的地方。

→ MANUAL：[空 pack](MANUAL.zh-CN.md#empty-packs) · [空 pack 作为字段类型](MANUAL.zh-CN.md#an-empty-pack-as-a-field-type)

<a id="bit-fields-small-values-share-the-packs-bits"></a>
### 位字段：小值共享 pack 的位

在**任何** pack 中，小字段都不会独占一个字节。字段的值能装进 7 位，就是小字段。对于可选字段，“无”也是这些值之一。小字段进入 pack 的**位存储**。所有小字段的位紧凑排在一起。然后，为整个 pack 把总位数一次性向上取整到整字节。

```csharp
enum Gear { Park, Drive, Reverse }

public class Status
{
    long                    at;         // 8 字节，固定
    bool                    ignition;   // 1 位
    bool?                   door_open;  // 2 位：false、true、无
    Gear                    gear;       // 2 位：3 个值
    Gear?                   wanted;     // 2 位：3 个值 + 无
    [MinMax(0, 100)] byte   fuel_pct;   // 7 位：101 个值
    [MinMax(-20, 20)] sbyte tilt;       // 6 位：41 个值
    [D(+32)] string         driver;     // 字符串：不是位字段
}
```

![上方：pack Status 在线上的样子。它有自己的 id 和 long 字段 at 的 8 字节。然后是 3 字节的位存储、1 字节的空值位和字符串 driver。下方放大显示位存储：三个字节共 24 位。第 0 位在前，字段按声明顺序排列。字段 ignition：1 位（bool）。字段 door_open：2 位（bool?：false、true、无）。字段 gear：2 位（Gear）。字段 wanted：2 位（Gear?）。字段 fuel_pct：7 位（0 到 100），延续到字节 1。字段 tilt：6 位（-20 到 20），延续到字节 2。然后有 4 位未使用。每个字段保存自己的编码，即值减去 min。“无”是字段内部多出来的一个编码。底部：六个小字段各占一个字节要 6 字节。放进位存储只占 3 字节，用了 20 位。](docs/img/readme-bit-storage.zh-CN.svg)

- **什么会成为位字段：**
  - `bool`（1 位），
  - `bool?`（2 位：false、true、无），
  - 最多 128 个编码的枚举（对于可选枚举，“无”的编码也是这 128 个之一），
  - `[MinMax]` 跨度小于 128 的数字（如果数字是可选的，跨度再加一个“无”）。

  字段取能容纳其最大编码的最少位数。
- **“无”花的是一个编码，不是一个字节。** 可选位字段把缺席存为自己位内多出来的一个编码。有三个值的 `Gear?` 也只占 2 位。
- **字节数由 pack 决定，不由字段决定。** 上面六个小字段共占 20 位。在线上，它们合在一起占 3 字节。
- **你的代码看到的是普通类型。** getter 和 setter 使用 `bool`、`bool?`、`Gear` 和 `byte`。位只留在生成的代码中和线上。

→ MANUAL：[位字段](MANUAL.zh-CN.md#bit-fields-small-values-share-the-packs-bits) ·
[用 MinMax 收窄基元字段](MANUAL.zh-CN.md#narrowing-a-primitive-field-with-minmax) ·
[线上的缺席值](MANUAL.zh-CN.md#absent-values-on-the-wire) ·
[pack 在线上的布局](MANUAL.zh-CN.md#the-layout-of-a-pack-on-the-wire)

<a id="value-packs-a-pack-that-is-a-number"></a>
### Value Pack：本身就是一个数字的 pack

字段合计能装进 64 位的 pack 是 **Value Pack**。生成器把它变成一个整数。没有对象，没有堆分配，也没有间接寻址。在 C#、Java、Rust、Go、C++ 和 C 中总是如此。在 TypeScript 中，只要 pack 装得进 53 位就是如此。你不用为 Value Pack 写标记：生成器自己会找到它。

```csharp
class Position                      // 48 位：一个 Value Pack
{
    float x;
    byte  layer;
    byte  flags;
}

class Status                        // 6 位：一个 Value Pack
{
    [MinMax(0, 7)] byte priority;   // 3 位
    bool                is_leader;  // 1 位
    [MinMax(0, 3)] byte mode;       // 2 位
}

public class Order
{
    ulong              id;
    Status             status;      // 订单内部的 6 位
    Position           at;
    [D(16)] Position[] route;       // 最多 16 个 Value Pack:16 个数字，没有对象
}
```

![左侧：普通 pack Point3，三个 float，共 96 位。这种 pack 的数组每项存一个引用。每个引用指向一个独立的对象，带头部和字段 x、y、z。每项花费一次分配、一个头部和一个要跟随的指针。右侧：Value Pack Position，一个 float x、一个 byte layer 和一个 byte flags，共 48 位。这种 pack 的数组是 64 位数字的数组，x、layer 和 flags 在固定的槽位中，16 位未使用。每项是一个整数，没有对象，没有指针，按值复制。底部：同一个 Value Pack 在三种语言中，线上字节相同：pack id 加 6 字节。在 C# 中，它是覆盖在 ulong Value 上的 partial struct Position，每个字段一个属性。在 Java 中，它是 @Position long pos，带静态的 get、set 和 New，永远没有对象。在 TypeScript 中，它是 type Position = number，只有超过 53 位才是类。](docs/img/readme-value-pack.zh-CN.svg)

- **什么计入位数：**
  - `bool`：1 位，
  - 整数、`float` 和 `double`：它们的宽度，有 `[MinMax]` 时更少，
  - `char`：16 位，
  - 枚举：其编码的宽度，
  - `DateTime`：64 位，
  - 另一个 Value Pack：它自己的宽度。

  只因 `[MinMax]` 范围而小于 65 位的 pack 也是 Value Pack。字符串、集合、`Binary` 和流永远不会是 Value Pack 的一部分。
- **在线上。** 单独发送 Value Pack 时，它在线上是它的 id 加上它的位，向上取整到整字节。例如，AdHoc 自己 23 位的 `Progress` pack 在线上是一个 id 加 3 字节。
- **所有语言中的同一个 pack，线上字节相同。** 以其中三种语言为例：
  - C#：覆盖在一个无符号整数上的 `partial struct`，每个字段一个属性。
  - Java：pack 是基元上的注解 `@Position long`，配静态访问器。生成的代码永远不为它创建对象。
  - TypeScript：pack *就是* `number`（只有超过 53 位才是类）。

  Java 和 TypeScript 的代码写法相同：

  ```java
  @Position long pos = Position.New.of( 1.5f, (char) 3, (char) 4 );   // 字段按声明顺序
  pos = Position.set.x( pos, 2.5f );                                   // 一个值：setter 返回新的 pack
  float x = Position.get.x( pos );
  ```

- **类型能出现的所有地方。** Value Pack 可以是字段、数组元素、Map 的键或值，以及 Set 的元素。Value Pack 的数组就是数字的数组。可为空的 Value Pack 会得到一个超出范围的 `NULL` 编码。
- **智能扁平化。** 只有一个字段的 Value Pack 会并入使用它的字段。例如，如果你把 `class Temperature { float celsius; }` 用作 `Temperature measurement;`，生成器会生成 `float measurement`。可空性保留。

→ MANUAL：[Value Pack](MANUAL.zh-CN.md#value-packs) · [Value Pack 的位布局](MANUAL.zh-CN.md#how-a-value-pack-is-laid-out) ·
[智能扁平化](MANUAL.zh-CN.md#smart-flattening) ·
[各语言中生成的 Value Pack](MANUAL.zh-CN.md#the-generated-value-pack-in-each-language) ·
[在 Java 和 TypeScript 中使用 Value Pack](MANUAL.zh-CN.md#working-with-a-value-pack-in-java-and-typescript)

<a id="beyond-64-bits-an-empty-pack-with-a-header"></a>
### 超过 64 位：带头部的空 pack

Value Pack 最多只能有 64 位。三个坐标（`float x, y, z`，12 字节）构成的是普通 pack，而普通 pack 是每条消息一个对象。为了避免这一点，使用一个在**头部**中携带这些值的**空 pack**。

```csharp
class Position { }                              // 空 pack：只有它的 id 在线上走

interface Link : Connects<Station, Drone>
{
    class XYZ : HeaderFor<Position>             // 坐标搭在头部里
    {
        public float x;
        public float y;
        public float z;
    }

    [____________r<Position>]
    struct Live { }
}
```

![两行。上方：普通 pack Point3，带三个 float。发送方执行 new Point3()，每条消息一个对象，队列持有一个引用。线上携带 pack id 和 x、y、z。接收方在处理器之前再执行一次 new Point3()。下方：空 pack Position，带头部 XYZ : HeaderFor<Position>，头部装有 float x、y 和 z。调用 send(x, y, z, ...) 传入三个数字，队列持有这些值。线上携带同样的字节：pack id 加 12 字节。接收方把接收缓冲区上的 XYZ 头部视图交给处理器，处理器从中读取 x()、y() 和 z()。下方：两侧都没有对象。头部字段是单个不可为空的基元，允许 MinMax。要在处理器中读取这些值，因为下一个 pack 会覆盖视图。](docs/img/readme-header-trick.zh-CN.svg)

- **作为数字发送。** 生成的 `Position` 的 `send` 以 `x`、`y` 和 `z` 为参数。它们作为值进入连接的发送队列。不创建 pack 对象，因为空 pack 没有对象。
- **作为视图接收。** 接收处理器拿到的头部是接收缓冲区上的一个视图。它直接从这个视图读取 `x()`、`y()` 和 `z()`。这一侧同样不创建对象。要在处理器中读取这些值，因为下一个 pack 会覆盖它们。
- **同样的字节。** 在线上是 pack id 加 12 字节。这与 pack `{ float x, y, z; }` 的开销相同。头部字段可以像任何字段一样用 `[MinMax]` 收窄。
- **头部的规则同样适用。** 头部字段是单个、不可为空的基元：`bool`、整数、`float`、`double`。它们可以有 `[MinMax]`。不允许字符串、数组和嵌套 pack。把头部声明在连接中时，它在该连接上双向传送。

→ MANUAL：[带头部的空 pack](MANUAL.zh-CN.md#an-empty-pack-with-a-header-values-without-an-object) ·
[pack 头部](MANUAL.zh-CN.md#pack-headers-headerfor) · [空 pack](MANUAL.zh-CN.md#empty-packs)

<a id="packs-without-implementation-straight-into-your-own-structures"></a>
### 无实现的 pack：直接进入你自己的结构

每个 pack 都可以**带**实现，也可以**不带**实现。你按主机、语言、pack，甚至按字段选择。带实现（`+`，默认）时，生成器生成一个持有数据的类。不带实现（`-`）时，生成器只生成一个接口，由你自己的对象来实现它：

- 接收 pack 时，解析器每从套接字缓冲区解码出一个字段，就调用你的一个 **setter**。
- 发送 pack 时，序列化器每把一个字段写入套接字缓冲区，就调用你的一个 **getter**。

不分配生成的对象，两侧也都没有 pack 的副本。数据从套接字缓冲区直接进入你的结构：你的记录、列、环形缓冲区和集合。数据再从它们直接回到套接字缓冲区。

![两行。每行展示同一个 pack 的两个方向。上行，具体（+）：接收缓冲区把字节交给生成的解析器。解析器填充一个生成的 pack 对象，然后由你的代码读取它。发送时，你的代码填充一个生成的 pack 对象，序列化器把它复制进发送缓冲区。下行，抽象（-）：字节到达时，解析器逐字段调用你自己对象上的 setter。发送时，序列化器逐字段调用你对象上的 getter。两个方向都没有生成的 pack 对象。](docs/img/dev-10-impl-modes.zh-CN.svg)

```csharp
/// <see cref='InJAVA'/>--          // Java：该主机的每个 pack 都不带实现
struct Broker : Host { }
```

标记后的第一个字符说明由谁持有数据。第二个字符说明生成器是否生成相等性和哈希方法。`++` 和 `+-` 是具体的，`-+` 和 `--` 是抽象的。然后，你的代码告诉生成的 `_Allocator`，每个 pack 由你的哪个对象接收：

```java
Broker._Allocator.DEFAULT.new_Producer_Append = receiver -> myLog.nextSlot();   // 收到的 Producer.Append 落入你的对象
```

- **数组按窗口送达。** 你的代码以接收缓冲区本身的窗口拿到单字节元素的数组（`Binary`、`byte`、单字节枚举）。因此，你的代码可以一次把整块复制进自己的环形缓冲区、列或文件。按存储方式原样上线的更宽元素数组以整元素的窗口送达。位压缩的元素以每八个一整组送达。
- **一个模型，不是两个。** 数据库主机、消息代理或客户端库保留自己的结构，并得到一个网络层。它不需要再维护一个要保持同步的第二个模型，也不需要在每个方向为每条消息做一次转换。
- **按主机，而不是按协议。** 同一个 pack 可以在把它接入既有系统的主机上是抽象的，在新客户端上是具体的。两种情况线上的字节相同。

→ MANUAL：[实现修饰符](MANUAL.zh-CN.md#implementation-modifiers-who-holds-the-data) ·
[选择 + 还是 -](MANUAL.zh-CN.md#choosing--or---generated-objects-or-your-own-structures) ·
[实现管理](MANUAL.zh-CN.md#implementation-management-host-pack-and-field-rules) ·
方案 [R15. 直接摄取到你自己的数据结构中](#r15-ingest-straight-into-your-own-data-structures)

<a id="virtual-connections-through-hosts-that-cannot-read"></a>
## 虚拟连接：穿过无法读取的主机

*两台主机像有直接连接一样通信。它们的字节经过中继，中继不解析这些字节，也不持有它们的密钥。*

有些主机只能经过一台中间主机到达对端。例如：

- 浏览器只能经过网关到达服务器。
- 技术员只能经过后端到达车辆。
- NAT 后面的设备只能经过消息代理才能到达。

通常，中间主机会解码每条消息，再重新编码。因此，它需要每个 schema 和每个密钥。它需要装得下最大消息的内存，而且每次协议变更之后你都必须重新构建它。在 AdHoc 中，你声明两端和它们之间的主机。中间主机会得到一个生成的 **Relay**，它转发字节，但不读取它们：

```csharp
interface ViewerToEdge : Connects<Viewer, Edge> { [_____lr_____<Beat>] struct One { } }   // 物理链路
interface EdgeToHub    : Connects<Edge, Hub>    { [_____lr_____<Beat>] struct One { } }
interface HubToServer  : Connects<Hub, Server>  { [_____lr_____<Beat>] struct One { } }

[Zstd, ChaCha20]                                                        // 端到端：中继运送密文
interface ViewerToServer : VirtuallyConnects<Viewer, Server, (Edge, Hub)>
{
    [L____________<Live, WatchSub>]
    struct Start { }

    [____________r<WatchEvent>]
    [L____________<Start, WatchUnsub>]
    struct Live { }
}
```

设置 `ADHOC_VERBOSE=1` 时，AdHocAgent 显示它找到的路由：`The virtual connection ViewerToServer (…) is routed Viewer → Edge → Hub → Server over
ViewerToEdge + EdgeToHub + HubToServer`。

![一行四台主机。Viewer：TypeScript 的浏览器。Edge：Java 的公共网关。Hub：Java 的内部路由器。Server：私有，Java。物理链路：Viewer 到 Edge 走 WebSocket，Edge 到 Hub 和 Hub 到 Server 走 TCP。Edge 和 Hub 各运行一个生成的 Relay。上方，一条紫色虚线弧连接 Viewer 和 Server。这就是 ViewerToServer，一条端到端的连接，拥有与直连链路相同的 Actor、状态机、RPC 和会话。两个端点持有 Actor、状态和 pack，并运行 Zstd 和 ChaCha20 变换链。链路下方：每条物理链路承载许多隧道的密封块。每块以隧道 ID 开头（MaxTunnels 为 256 时占一个字节）。ID 后面是中继永不解码的字节。三个事实。第一，中继不持有 schema 和密钥，任意大小的载荷只用一块内存区域。第二，协议变更之后，你重新构建两个端点，中继保持不变。第三，连接上的变换链只在两端运行：ChaCha20 隐藏内容，MAC 提供完整性。](docs/img/readme-vc-overview.zh-CN.svg)

- **一条端到端的普通连接。** `Viewer` 和 `Server` 得到与直接连接相同的 pack、Actor、状态机、RPC、截止时间、分组和保证送达。中间主机不参与对话。
- **无法读取的中继。** `PATH` 上的每台主机得到一个生成的 `Relay`。中继把隧道的块从一条连接搬到另一条连接，并不解码它们。它没有内部 pack 的 schema，没有密钥，也没有装整条消息的缓冲区。任意大小的载荷都以恒定内存穿过。远端慢时，近端随之变慢，中间主机不会堆满数据。
- **协议变更之后，只重新构建端点。** 中继对穿过它们的 pack 一无所知。因此，这些 pack 变更时，你不用重新生成或重新部署中继。
- **端到端的压缩和加密。** 虚拟连接上的变换链在其两端运行。使用上面的 `[Zstd, ChaCha20]`，中继运送的是压缩后的密文。`ChaCha20` 隐藏内容，但不做认证。要完整性，再加一个你自己的 MAC 阶段。
- **一条承载连接上的多个隧道。** 一条虚拟连接在其两台主机之间的字节构成一个**隧道**。许多隧道共享物理链路。`MaxTunnels` 设定可同时打开多少个隧道。它也设定线上隧道 ID 的宽度：

  | `MaxTunnels` | 隧道 ID |
  |:--|:--|
  | 1 | 没有 ID |
  | 256（默认） | 一个字节 |
  | 65 536 | 两个字节 |

- **多个跳点，任意顺序。** `PATH` 是一台主机或一个主机元组，顺序任意。AdHocAgent 从这些主机找出从 `L` 到 `R` 的唯一物理链。如果链不存在、有歧义或两次经过同一台主机，AdHocAgent 就中止运行。
- **只当通道用。** 空体的 `VirtuallyConnects` 是一条原始字节隧道，供你自己的协议使用。

它在哪里有用：[R6. 永远不需要更新 schema 的网关](#r6-a-gateway-that-never-needs-a-schema-update) ·
[R3. 一个公共端口承载多个服务](#r3-one-public-port-for-many-services) ·
[R17. 看不见负载的中间层](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing)。

→ MANUAL：[虚拟连接与中继](MANUAL.zh-CN.md#virtual-connections-and-relays) ·
[声明虚拟连接](MANUAL.zh-CN.md#declaring-a-virtual-connection) ·
[AdHocAgent 如何找到路由](MANUAL.zh-CN.md#how-the-agent-finds-the-route) ·
[MaxTunnels 和 MaxStream_KiloBytes](MANUAL.zh-CN.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay：中继主机上的运行时基元](MANUAL.zh-CN.md#relay-the-runtime-primitive-on-a-relay-host) ·
[隧道上的变换链](MANUAL.zh-CN.md#transform-chains-over-a-tunnel)

<a id="why-generate-code-from-a-description"></a>
## 为什么从描述生成代码

*AdHoc 同样从用领域特定语言（DSL）编写的描述生成代码。这种方法的公认好处在这里同样适用。一份 AdHoc 描述覆盖整个系统，而不只是它的消息。因此，这些好处走得更远。*

手写协议时，你要把它写很多遍。你要写：

- 每种语言中每条消息的一个编码器和一个解码器，
- 每条连接的一个分发 switch，
- 每一侧的一台状态机，
- 重连和重传的代码。

所有这些代码必须保持一致。有了描述，你把这一切只声明一次，由生成器来写代码。从 DSL 描述生成的代码有四个常见的好处。表格说明每个好处在 AdHoc 中意味着什么：

| 常见的好处 | 在 AdHoc 中 |
|:--|:--|
| 更少的手写代码 | 你不用手写序列化器、解析器、分发、状态机或会话处理。你的代码放进标记好的注入点。 |
| 更少的 bug | 在任何东西离开你的计算机之前，AdHocAgent 编译描述，并按所有 AdHoc 规则检查它。生成器用同一份声明生成一条连接的两端。 |
| 处处相同的实现 | 一份描述为每台主机、以该主机的每种语言（C++、Rust、C#、Java、Go、TypeScript、Swift、C、Dart 和 Python）生成代码。它们写出的字节都相同。 |
| 只需改一处 | 你编辑描述，看到这次编辑影响哪些主机，重新生成代码并部署它。你自己的代码保留。 |

![一份描述，从左到右。一张橙色卡片：MyProtocol.cs，一个 C# 文件。它声明 pack 和字段、主机和语言、连接、Actor、状态和分支、会话和保证送达的 pack、流、变换链和 trim、虚拟连接和端口。一个灰色的 AdHocAgent 框：在你的计算机上，Roslyn 编译这个文件。AdHocAgent 按所有 AdHoc 规则检查它，并把编号表写进文件。遇到第一个错误，运行就停止，什么都不上传。云端的紫色生成器框：为每台主机、以该主机的每种语言生成代码。三张黄色主机卡片：C# 的 Device、Java 的 Server、TypeScript 的 Browser。每张卡片都有相同的 Reading pack、相同的 MIN、MAX 和 STR_LEN_MAX 常量、相同的状态机和相同的 15 字节字节串。底部，一条虚线路径从描述回到主机，用于之后的每一次修改。你编辑 MyProtocol.cs，AdHocAgent .cs~ 显示这次编辑影响的主机，你重新生成代码并部署它。智能合并保留你的代码。](docs/img/readme-one-description.zh-CN.svg)

<a id="what-you-write-and-what-is-generated"></a>
### 你写什么，生成什么

一台主机的代码有三个部分：

| 部分 | 包含什么 |
|:--|:--|
| 生成的代码 | pack 及其序列化器和解析器，连接类及其发送器和接收器，Actor 及其状态和 pack 的分发，常量 |
| 运行时库 | 传输层（TCP、WebSocket、UDP）、缓冲区、集合、压缩和加密算法 |
| 你的代码 | 两个地方：生成文件内部的注入点，以及生成代码周围的代码 |

在注入点中，你的代码说明：

- 收到的 pack 意味着什么，
- Actor 进入一个状态时启动什么，
- 超时做什么。

在生成的代码周围，你的代码创建传输层、建立连接、发送 pack，并拥有你的数据结构。下面是 AdHoc 自身协议的生成 C# 代码中的一个注入点：

```csharp
case Agent.AdHocProtocol.Server_.Info.__id_:
    actor.OnNewState(conn, CLOSE_.ONE);     // 生成的：状态机已向前推进
#region> Info OnReceived Event
    // 你的代码：在这里收到 Info 意味着什么
#endregion> ĀĄÿĀĄ.OnReceivedEvent
```

`#region>` 和 `#endregion>` 之间的行属于你。下一次部署用 `#endregion>` 之后的字符重新找到这些行。

想知道从哪里开始，就向部署要一台主机的 **demo**：C# 中是 `demo.cs`，TypeScript 中是 `demo.ts`，Java 中是一个 `demo/` 文件夹。demo 显示你必须提供的方法。它还显示一个可以直接使用的传输层，以及它发送的 pack（[AdHoc 为每个主机生成什么](MANUAL.zh-CN.md#what-adhoc-generates-for-each-host)）。

你也可以不用生成的对象工作。对每台主机、语言、pack 和字段，你选择具体或抽象。具体的 pack 是一个持有数据的类。抽象的 pack 是一个由你自己的结构实现的接口。这时，生成的代码直接从你的对象读取，并直接写入你的对象。两种情况线上的字节相同。

![一个主机程序，画成一叠块。顶部薄薄一层橙色：生成代码周围的你的代码。它创建传输层、建立连接、发送，并持有你的数据结构。一个大的黄色块：生成的代码。它包含带序列化器和解析器的 pack、带发送器和接收器的连接、带状态和分发的 Actor。它还包含状态守卫、epoch 和超时、会话和保证送达，以及 MIN、MAX 和 STR_LEN_MAX 等常量。其中三个部分上有小的橙色凹口。这些就是注入点，你的代码在那里说明一个 pack 意味着什么、一个状态启动什么、一次超时做什么。底部一个灰色块：运行时库，含 TCP、WebSocket 和 UDP 传输层、缓冲区、集合、Zstd 和 ChaCha20。右侧橙色轮廓内是没有 AdHoc 时你必须手写的代码：每条消息、每种语言的一个编码器和一个解码器，每条连接的一个分发 switch。还有每一侧一台必须保持一致的状态机。还有重连、重放和确认，长度和大小检查，以及复制进每台主机的常量。一支黄色箭头从这份清单指向生成的块：所有这些都变成声明。](docs/img/readme-who-writes-what.zh-CN.svg)

→ MANUAL：[运行时的生成代码与你的代码](MANUAL.zh-CN.md#generated-code-and-your-code-at-runtime) ·
[AdHoc 为每个主机生成什么](MANUAL.zh-CN.md#what-adhoc-generates-for-each-host) · [注入点](MANUAL.zh-CN.md#injection-points) ·
[生成的对象还是你自己的结构](MANUAL.zh-CN.md#choosing--or---generated-objects-or-your-own-structures)

<a id="errors-stopped-before-any-code-exists"></a>
### 在任何代码存在之前拦下错误

一份描述在生成的代码到达你的项目之前要通过两道关卡：

1. **C# 编译器。** 描述就是普通的 C# 代码。因此，你的 IDE 会在你输入时显示编译错误。AdHocAgent 用 Roslyn 编译描述。
2. **AdHoc 规则。** AdHocAgent 检查你提供的描述文件。遇到第一个错误，运行就停止。在描述没有错误之前，什么都不离开你的计算机。其中一些规则：
   - 一个状态只能由一侧主导。
   - 在一个状态中，一侧对同一个 pack 只能认领一次。
   - 只有一个值的区间会被拒绝。
   - 跨度能放进一个字节的 varint 会被拒绝，并提示改用 `[MinMax]`。
   - 保证送达段需要一条保持其会话的连接。

   其中两个错误及其修正：

   ```csharp
   [MinMax(5, 5)]         byte  level;    // ✗ "declares a range of a single value"：改为声明一个常量
   [A(1_000, 1_100)]      int   offset;   // ✗ "declares a value span that fits in a single byte ... Use [MinMax(min, max)]"
   [MinMax(1_000, 1_100)] int   offset;   // ✓ 101 个值：线上 7 位
   ```

生成器用一份声明生成每条连接的两端。因此，你无法让一个字段在一台主机上是一种类型、在它的对端是另一种类型。

![一条横向轨道，从描述经过两道关卡到达生成的代码。关卡 1：C# 编译器（Roslyn），错误与你的 IDE 在你输入时显示的相同。例如，Connects 声明中把主机名错拼成 Colector，就是一个未知类型。关卡 2：AdHoc 规则，由 AdHocAgent 在你的计算机上检查。红色示例停在这里。它们是两侧都主导的一个状态，以及在一个状态中被认领两次的 pack。还有 MinMax(5, 5) 这种只有一个值的区间，以及 A(1_000, 1_100) 这种跨度能放进一个字节的 varint。关卡 2 之后是一条虚线边界：在描述没有错误之前，什么都不离开你的计算机。终点：每台主机的生成代码。](docs/img/readme-gates.zh-CN.svg)

→ MANUAL：[流水线](MANUAL.zh-CN.md#the-pipeline-from-a-description-to-running-code) ·
[描述是被编译的 C#](MANUAL.zh-CN.md#a-description-is-compiled-c) ·
[Actor、状态和分支规则](MANUAL.zh-CN.md#actor-state-and-branch-rules-at-a-glance) · [一字节规则](MANUAL.zh-CN.md#the-one-byte-rule)

<a id="one-description-every-language-the-same-bytes"></a>
### 一份描述，每种语言，相同的字节

主机在它的文档注释中写出自己的语言。一份描述为每台主机、以这些语言中的每一种生成代码：

```csharp
/// <see cref="InCS"/>
struct Device : Host { }    // 以 C# 生成

/// <see cref="InJAVA"/>
struct Server : Host { }    // 以 Java 生成

/// <see cref="InTS"/>
struct Browser : Host { }   // 以 TypeScript 生成
```

因此，一台 C# 设备、一个 Java 后端和一个 TypeScript 浏览器客户端使用同一个协议，而不是它的三个实现：

- 区间和限制在所有语言中变成相同的生成常量（`MIN`、`MAX`、`NULL`、`ZERO`、`STR_LEN_MAX`）。
- Value Pack 在所有语言中写出相同的字节。
- 你的文档注释变成生成代码的文档。

C++、Rust、Go、Swift、C、Dart 或 Python 主机也是如此：`InCPP`、`InRS`、`InGO`、`InSwift`、`InC`、`InDart`、`InPy`。

→ MANUAL：[目标语言](MANUAL.zh-CN.md#target-languages-of-adhoc) ·
[区间常量](MANUAL.zh-CN.md#range-constants-in-the-generated-code) ·
[各语言中生成的 Value Pack](MANUAL.zh-CN.md#the-generated-value-pack-in-each-language) ·
[生成的代码中的文档](MANUAL.zh-CN.md#documentation-in-the-generated-code)

<a id="one-place-to-change-with-a-report-of-its-reach"></a>
### 只需改一处，并附上波及范围的报告

手写时，协议的一次修改就是使用它的每个程序中的一次修改：设备固件、后端、浏览器客户端。然后你还必须再搜一遍，确保没有遗漏哪个程序。有了描述，这次修改就是一次编辑。

在生成器生成代码之前，`AdHocAgent MyProtocol.cs~` 把描述与它的上一个版本比较。默认情况下，这是你上次部署保存的版本。报告列出这次编辑影响的每台主机以及原因。它给你一个页面，给流水线一份 JSON。然后，流水线可以拒绝影响冻结的一代的编辑。

然后你做与第一次相同的步骤：重新生成代码，并把它部署到你的项目中。智能合并把你在注入点中的代码移进新文件。在部署覆盖文件之前，AdHocAgent 先为它们做备份副本，并生成恢复它们的脚本。

重命名或移动一个 pack、主机、连接、Actor 或状态时，线上什么都不变。标识在编号表中，而不在名字中。添加、删除或重排字段时，线上会改变。报告显示这影响哪些主机。

![一次协议修改，两种方式。左侧，没有生成器：这次修改变成三个仓库中的三处手工编辑，分别针对 C# 设备、Java 后端和 TypeScript 客户端。其中一处编辑被漏掉并标红，而且这次编辑弄坏了较旧的一代设备。右侧，用 AdHoc：对 MyProtocol.cs 的一次编辑。AdHocAgent .cs~ 显示这次编辑影响的主机：Device 和 Server 必须更新，这次编辑不影响 Browser 和冻结的 DeviceV1。生成器的一次新运行给出每台受影响主机、以该主机每种语言的代码。部署把代码放进这些项目。在那里，智能合并保留你的代码，并且先做备份。](docs/img/readme-one-place-to-change.zh-CN.svg)

→ MANUAL：[.cs~ 影响报告](MANUAL.zh-CN.md#the-cs-impact-report) ·
[在流水线中守护冻结的一代](MANUAL.zh-CN.md#guarding-a-frozen-generation-in-a-pipeline) ·
[什么会改变线上字节，什么不会](MANUAL.zh-CN.md#what-changes-the-wire-and-what-does-not) · [智能合并](MANUAL.zh-CN.md#smart-merge) ·
[自动备份](MANUAL.zh-CN.md#automated-backups-and-restoration) ·
[表中的身份，pack 中的位置](MANUAL.zh-CN.md#identity-in-a-table-position-in-a-pack)

<a id="the-description-is-c-and-describes-the-whole-system"></a>
### 描述是 C#，并且描述整个系统

描述是 .NET 项目中的一个 C# 文件。因此，你已经在用的工具对它都有效。IDE 编译描述，并让你在其中跳转。它在整个描述中重命名一个条目。IDE 的重命名保留线路 ID，因为编号留在编号表中。一门独立的 schema 语言则需要自己的工具。

描述装的不只是消息。它包含：

- pack 和字段，
- 主机和它们的语言，
- 连接、Actor、状态和分支，
- 会话和保证送达段，
- 流、变换链和 trim，
- 虚拟连接和多路复用器。

哪台主机和哪台主机通信、按什么顺序、套接字出故障时发生什么，这些都是声明。它们不是设计文档中的文字。设计就是生成器的输入，所以它不会过期。AdHocAgent 和 AdHoc 的生成器服务器之间，用的就是以这种方式描述并生成的协议。见 [AdHoc 的结构](#how-adhoc-is-organized)。

代码生成作为一项云服务运行，你用一个个人易失 UUID 访问它。检查描述（`ADHOC_PARSE_ONLY=1`）和 `.cs~` 影响报告都在你的计算机上运行，什么都不上传。

应申请，同一个生成器也可以作为一台设备提供，由你放在自己的网络中。你的描述和生成的代码不会离开你的网络。因此，你的网络之外没有人能看到或知道你生成了什么。要申请这台设备，请在你的私有仓库中开一个 issue。你在[注册](GETTING_STARTED.zh-CN.md#step-2-get-your-personal-volatile-uuid)时得到这个仓库。

→ MANUAL：[描述是被编译的 C#](MANUAL.zh-CN.md#a-description-is-compiled-c) ·
[模型：从项目一路向下到字节](MANUAL.zh-CN.md#the-model-from-the-project-down-to-the-bytes) ·
[UUID](MANUAL.zh-CN.md#uuid) · [AdHocAgent 的环境变量](MANUAL.zh-CN.md#environment-variables-of-adhocagent)

<a id="ready-solutions"></a>
## 现成方案

真实问题需要同时用上多项能力。下面的每个方案针对一个团队反复手工解决的问题：在设备上、在后端、在应用中。方案用几条声明解决它。每个方案给出：

- 问题，
- 团队通常手工搭建的东西，
- AdHoc 声明，
- 运行时发生什么，
- 限制。

地图显示每个方案在一个系统中的位置。表格显示每个方案一起使用的能力。

![一个系统，分三个区域：现场与互联网、边缘、私有网络。橙色方案标签 R1 到 R22 标在它们涉及的主机和链路上。两代固件（3.x 和冻结的 2.x）的车辆以及一个手机应用拨入 Edge 主机的 443 端口。每个套接字都以拨号主机的字节（它的 mux id）开头。Edge 内部的一个多路复用器读取这个字节，并持有 Telemetry、TelemetryLegacy 和 Shop 连接（R2、R3、R4、R10、R13、R18）。浏览器控制台通过一个中继枢纽到达后端。物理链路旁的一条紫色虚线显示它的虚拟连接（R6、R7、R14）。同一个控制台，也就是操作员的控制台，还直接拨入它下方的一架无人机。无人机是一台有实时视频的 C# 主机。在这一条链路上，视频上行，命令下行（R19）。传感器经过一个只做中继的网关，再经过枢纽到达后端。这是一条穿过两个中继的虚拟连接（R6、R13）。在这个网关的正上方，一个 C# 或 Java 的现场控制器通过一条串行线连在网关上。RS-485 线是一对导线，带成帧，使链路在一个字节损坏后能恢复（R22）。机器人或游戏客户端通过 UDP 与拥有自己端口的游戏服务器通信（R5）。在私有网络中，后端主机通过 Connects<Node, Node> 彼此连接（R16）。它们运行作业、订阅、受角色限制的对话、工作流和聊天室。它们把一个 pack 发给许多订阅者，而不复制它（R8、R9、R12、R14、R18、R20）。旁边是一个保存自己无法读取的字节的对象存储（R1），以及一个向许多消费者发送的日志代理（R11）。还有一个写入你自己的结构的摄取主机（R15），以及一个读头部、不读负载的审计层（R17）。游戏服务器的链路也延伸进私有网络，到达一个监控主机。这台主机存储它收到的内容，并在同一趟中广播给三个观察端（R21）。图例：实线是 TCP 或 WebSocket 连接，点线是 UDP。紫色虚线是穿过中继的虚拟连接，双线是串行线（UART 或 RS-485）。橙色标签是方案，黄色方块是拨号主机的字节。](docs/img/readme-recipes-map.zh-CN.svg)

| 方案 | 组合的能力 | 应用场景 |
|:--|:--|:--|
| [R1. 保存自己无法读取的字节的对象存储](#r1-object-storage-that-keeps-bytes-it-cannot-read) | 同样的分块流、每个字段一个 trim（整个对象或其一部分，原样保存、用 `Zstd` 压缩保存，或用你自己的加密算法压缩并加密保存）、flow | 黑匣子记录仪、档案、消息和附件存储、录制的媒体 |
| [R2. 无版本字段的版本管理](#r2-versioning-without-version-fields) | 各代作为主机、多路复用、CI 中的 `.cs~` 影响报告 | 现场固件、应用版本、多代服务器 |
| [R3. 一个公共端口承载多个服务](#r3-one-public-port-for-many-services) | 多路复用、中继连接、加密传输层 | 边缘服务器、Web 和移动客户端、管理工具 |
| [R4. 永不丢失订单或事件的客户端](#r4-a-client-that-never-loses-an-order-or-an-event) | 会话（`[Resumable]`）、保证送达、身份与认领 | 手机、蜂窝追踪器、现场服务应用 |
| [R5. 关键处可靠，无关处求新](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) | `[UDP<…>]`、保证送达、按 pack 的链、Value Pack | 多人游戏、无线电链路上的机器人和无人机 |
| [R6. 永不需要更新 schema 的网关](#r6-a-gateway-that-never-needs-a-schema-update) | 虚拟连接、生成的 Relay、端到端链 | IoT 网关、NAT 代理、要触及私有主机的浏览器和工具 |
| [R7. 浏览器中的实时仪表盘和控制台](#r7-live-dashboards-and-consoles-in-the-browser) | 函数分组 Actor、双向 RPC、有状态 Actor、WebSocket 上的 TypeScript | 操作员控制台、管理 UI、监控 |
| [R8. 带进度、取消和截止时间的长时作业](#r8-long-running-jobs-with-progress-cancel-and-deadlines) | 有状态 Actor、`MaxActiveInstances`、状态、`[Deadline]` | 导出、构建、批处理 |
| [R9. 带租约的扇出订阅](#r9-fan-out-subscriptions-with-leases) | `[Grouped]` Actor、`[Idle]` 租约、跨连接和隧道的组 | 行情数据、车队级配置和告警 |
| [R10. 任意大小、可续传的文件、媒体和 OTA 更新](#r10-files-media-and-ota-updates-of-any-size-resumable) | `Stream` 和 `File` 字段、`[S(N)]` 上限、每方向一个缓冲区、保证送达 | 附件、固件更新、档案 |
| [R11. 只压缩一次再扇出的日志代理](#r11-a-log-broker-that-compresses-once-and-fans-out) | 在链的选定深度做 trim、`[Zstd]`、`[ChaCha20]` | 事件日志、分析流水线 |
| [R12. 所知最少的主机](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) | 带名称和标签过滤器的 Pack Set、按状态的分支、trim | 多角色系统、合作方集成 |
| [R13. 每个字节都要花空中时间](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) | `[MinMax]`、varint、时间类型、Value Pack、自定义特性 | 蜂窝、卫星、低功耗无线电上的遥测 |
| [R14. 协议强制的工作流](#r14-protocol-enforced-workflows-no-command-out-of-order) | 状态和分支、主导方、`[Deadline]`、`[Idle]` | 机器人、阀门、操作员控制台 |
| [R15. 直接摄取到你自己的数据结构中](#r15-ingest-straight-into-your-own-data-structures) | 抽象（`-`）pack、每方向一个缓冲区、紧凑编码 | 数据采集、负载很大的小网关 |
| [R16. 同一端口上的内部集群协议和服务器网状网络](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) | `Connects<Node, Node>`、多路复用、连接超时 | 代理、聊天和游戏服务器网状网络 |
| [R17. 按元数据路由、看不见负载的中间层](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) | pack 头部（`HeaderFor`）、trim、时间类型 | 审计追踪、调用链跟踪 |
| [R18. 聊天与协作](#r18-chat-and-collaboration-rooms-presence-turn-taking) | `[Grouped]` 房间 Actor、`[Idle]` 在线状态、轮流状态 | 聊天、协同编辑、机器人 |
| [R19. 为紧急命令让路的实时视频和音频](#r19-live-video-and-audio-that-stop-for-an-urgent-command) | 作为分段的命名 `Stream` pack、可中断成帧、每次一个 pack 的发送器、独立方向 | 流式传输视频的无人机和机器人、对讲机、现场摄像机 |
| [R20. 一个 pack，多个接收者，零复制](#r20-one-pack-many-recipients-no-copies) | `send` 把一个引用放进队列，每个连接用自己的游标序列化同一个对象 | 面向所有订阅者的事件、车队级设置、游戏 tick |
| [R21. 一趟完成接收、存储和广播](#r21-receive-store-and-broadcast-in-one-pass) | 无实现的 pack、`Receiver.BytesCopy`、`Transmitter.Broadcaster`、一个入向的保证送达段 | 监控后端、行情枢纽、做持久化的聊天服务器 |
| [R22. 字节损坏后能恢复的串行链路](#r22-serial-links-that-recover-after-a-damaged-byte) | `Receiver.Framing` 和 `Transmitter.Framing`：每个 pack 一帧、一个 CRC-32C、在下一个标记处重新同步 | UART 和 RS-485 链路、无线电调制解调器 |
| [R23. 角色与权限：同一主机上谁可以使用什么](#r23-roles-and-rights-who-may-use-what-on-one-host) | `[Role]` 枚举、pack、Actor 和 RPC 上的 `[Can<…>]` 与 `[Role(…)]`、扩展描述中的 `[Modify<…>]`、注入点 | 员工控制台、管理工具、同一客户端应用的各个层级 |
| [R24. 一台服务器，经由 Cloudflare 和直连两条路到达](#r24-one-server-reached-through-cloudflare-and-directly) | 按地址的 `chooseChain`、服务器上的 TLS 1.3、内层的 Noise | 在同一个端口上，既有经 CDN 的网页客户端，又有直连的自家主机 |

<a id="r1-object-storage-that-keeps-bytes-it-cannot-read"></a>
### R1. 保存自己无法读取的字节的对象存储

*场景：车辆行程日志的存档 · 媒体存储中的聊天消息和附件 · 监控后端中的遥测样本 · 录制的视频 · 保存在数据库列中的任何对象。*

**问题。** 位于生产者和消费者之间的存储为以后保存对象。通常有两种做法，每种都有问题：

- 存储理解每种对象类型。这样，每次 schema 变更之后你都必须重新构建它。它还持有密钥，因为它必须解密。
- 存储收到的是在协议之外手工序列化、压缩和加密的 blob。

**手工搭建。**

- 一个带长度、类型和版本的信封，
- 应用层的压缩和加密，各有自己的密钥分发，
- 一个会解析的存储，或一个装着无人能检查的 blob 的存储，
- 然后在消费者一侧、用每一种语言，把这一切反向再做一遍。

**AdHoc：存储保存它不读取的流。** 这些就是 AdHoc 中所有其他地方使用的同一种流。字段上的 **trim** 告诉某一条路段的生成代码在选定点停下。在那里，生成的代码把负载作为原始字节交出，成帧方式与任何 `Stream` 相同：`[len][data] … [0]`。

存储的代码在这些字节到达时，把它们放进你提供的 sink（数据汇）。之后，当它的套接字可以发送时，它从你提供的 source（数据源）取出这些字节。这对任意大小的 blob 都有效，内存恒定。[R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command) 中的视频以同样的方式移动，[R10](#r10-files-media-and-ota-updates-of-any-size-resumable) 中的文件也是如此。

两个选择描述每一个存储的对象：

| | **原样**保存 | **压缩**保存 | **压缩并加密**保存 |
|:--|:--|:--|:--|
| **整个对象是一个 blob** | `[Stream<In, Out>] Body doc;` | `[Zstd, Stream<In, Out>] Body doc;` | `[Zstd, AesCtr, Stream<In, Out>] Body doc;` |
| **对象的一部分是 blob**（存储读取其他字段） | 对对象的某些字段做同样的 trim | 相同 | 相同 |

每个被 trim 的字段有自己的链。因此，一个对象可以同时具有全部三种形式。存储仍然读取对象的普通字段，并按它们索引和过滤：

```csharp
public class AesCtrAttribute : StreamCipherStageAttribute {    // 你自己的加密阶段
    public AesCtrAttribute() { }
    public AesCtrAttribute(Binary[,] key, Binary[,] iv) { }     // 运行时由生产者和消费者注入
}

interface FromProducer : IfSendingFrom<Producer, ProducerToStore> { }   // 进入存储的链路段
interface FromStore    : IfSendingFrom<Store,    StoreToConsumer> { }   // 离开存储的链路段

public class Body      { [D(+4096)] string title; [D(1_000_000)] Binary[,] text; }
public class Thumbnail { [D(200_000)] Binary[,] png; }
public class Secret    { [D(+256)] string iban; [D(+256)] string passport; }

// 整个对象作为一个 blob 保存，三种形式各一
public class PutPlain      { ulong object_id; [Stream<FromProducer, FromStore>]               Body doc; }
public class PutCompressed { ulong object_id; [Zstd, Stream<FromProducer, FromStore>]         Body doc; }
public class PutSealed     { ulong object_id; [Zstd, AesCtr, Stream<FromProducer, FromStore>] Body doc; }

// 对象一部分保存为存储可读的字段，一部分保存为 blob
public class Record
{
    ulong           object_id;                                           // 存储读取这些字段：
    long            created;                                             // 它按它们索引和过滤
    [D(+64)] string owner;
    [Stream<FromProducer, FromStore>]               Thumbnail thumbnail; // 原样保存的 blob
    [Zstd, Stream<FromProducer, FromStore>]         Body      body;      // 压缩保存的 blob
    [Zstd, AesCtr, Stream<FromProducer, FromStore>] Secret    secret;    // 压缩并加密保存的 blob
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![三台主机排成一行：Producer、Store（画成圆柱）和 Consumer。Producer 和 Consumer 各持有一张带类型的 Document 卡片和自定义 AesCtr 阶段的密钥。Store 持有一摞按 object_id 索引的字节砖块，以及三块带叉的芯片：没有 schema，没有密钥，不运行任何阶段。两条线路泳道以分块成帧承载同样的斜纹密封块：Put，从 Producer 到 Store；Found，从 Store 到 Consumer。在存储上方，两块斜纹样本之间的等号表示：逐字节相同，存进去的就是回放出来的。存储旁边：sink，字节到达时写入，存储从不持有完整的负载。source：套接字可以发送时字节流出，不解码，也不重新编码。每台主机下方是它的链。Producer 运行整条链：Document、Zstd、AesCtr、线路。Store 的链在切口之前都是灰色的，切口紧挨线路，因为 Store 在它的路段上什么都不运行。Consumer 运行逆链，从线路回到带类型的 Document。页脚：Document 增加一个新字段，你不用重新构建存储。存储的字节始终绑定在切口左侧的阶段上。](docs/img/readme-object-store.zh-CN.svg)


AdHocAgent 按它的理解显示每条链。对于 `Record.secret`：
`leaf -> Zstd -> AesCtr -> |cut ToStream(Producer@ProducerToStore) FromStream(Store@StoreToConsumer)| -> wire`。

![AdHoc 存储保存的内容，以网格呈现。三列：原样（[Stream<In, Out>]）、压缩（[Zstd, Stream<In, Out>]）和压缩并加密（[Zstd, AesCtr, Stream<In, Out>]）。第一行，整个对象是一个 blob：带类型的 object_id 旁边是 doc blob。原样时 blob 宽而带条纹，压缩时较窄且为黄色，密封时同样窄、带斜纹并上锁。第二行，对象的一部分是 blob：一个 Record 横跨各列。它有带类型的 object_id、created 和 owner，存储读取它们，并用它们索引和过滤。然后是原样保存的 thumbnail、压缩保存的 body 和压缩并加密保存的 secret：一个对象，三种形式。各列下方：谁能解码存储的 blob。第一列，任何拥有 schema 的主机。第二列，拥有 schema 和解压器的主机。第三列，只有持有密钥的生产者和消费者：存储无法读取它。底部一条横幅：同样的流。每个 blob 以块的形式穿过（len data len data 加一个零终止符），进入你的 sink，出自你的 source。任意大小的 blob 都占恒定内存，收到的与回放出的逐字节相等。在每一列中，存储都不运行任何阶段，也不持有密钥。](docs/img/readme-object-store-forms.zh-CN.svg)

运行时：

- 生产者序列化带类型的对象。每个被 trim 的字段运行自己的链：什么都不做、`Zstd`，或 `Zstd` 然后接你的加密算法。
- 切口位于每条链的线路端。因此，在三种形式中，存储都不运行任何阶段，也不持有密钥。它把每个 blob 当作从线路上来的字节收下。之后，它精确回放这些字节。它收到的与它发出的逐字节相同。
- 消费者运行逆链，持有的正是生产者发送的那个 `Record`。`Thumbnail` 保持原样。`Body` 已解压。`Secret` 已解密并解压。
- 存储拿不到任何 blob 的代码。当 `Body`、`Thumbnail` 和 `Secret` 增加新字段时，你不用修改存储，也不用重新构建它。存储只需要它读取的那些字段。
- AdHoc 自己就是这样工作的。生成器按照从线路上来的原样，存储 AdHocAgent 上传的描述归档。遥测存储也以同样的方式工作。它把样本保存为字节，并用 `[FromStream<…>]` 提供它们。

**三种形式对比。**

| 存储保存 | 静态大小 | 谁能解码存储的 blob | 存储运行什么、持有什么 |
|:--|:--|:--|:--|
| 原样 | 序列化后的对象 | 任何拥有其 schema 的主机 | 什么都不运行 |
| 压缩 | 更小：由生产者压缩一次 | 拥有 schema 和解压器的主机 | 什么都不运行 |
| 压缩并加密 | 压缩后的大小，已密封 | 只有生产者和消费者（它们持有密钥） | 什么都不运行，没有密钥 |

你也可以移动切口。把切口写在链的中间时，存储可以保存压缩字节，而链路本身是加密的。例如，使用 `[Zstd, Stream<In, Out>, ChaCha20]`，字节在线上用连接的密钥加密，静态时以压缩形式保存。这时，存储运行切口右侧各阶段的逆变换。切口在任何位置都不需要 blob 的 schema。

**为什么可行。**

- 存储只依赖它读取的字段，从不依赖 blob 的 schema。
- 在穿过存储的路径上，不解码、不重新编码，也不重新压缩。存储的内存从不持有完整的 blob。
- 用你自己的加密算法，存储无法读取它保存的内容。只有生产者和消费者持有密钥。
- 整个对象或其一部分，原样、压缩或密封：每一种都是字段上的一条声明，而不是另一个存储。

**限制。**

- 你可以把 trim 放在这些条目上：以 pack 为类型的字段、`Stream` 字段、命名 `Stream` pack 或单个 `string`。你不能把 trim 放在基元类型或集合上。把这类数据放进一个 pack，再 trim 这个 pack。
- 存储的字节绑定在切口左侧的阶段和负载的布局上。在一个 [flow](MANUAL.zh-CN.md#flows---a-chain-declared-once) 中为存储的链命名一次。保持这个 flow 和归档的 pack 冻结。对于新格式，在它们旁边声明一个新的 flow 和一个新的 pack。
- 密钥流加密算法隐藏内容，但不做认证。要完整性，添加一个你自己的、对字节做认证的阶段（MAC）。
- 让内置的 `[ChaCha20]` 位于被回放切口的右侧。它用一条连接的会话密钥密封字节。因此，不允许读取其负载的存储要使用你自己的加密算法。
  - ✗ `[ChaCha20, Stream<In, Out>]`：存储的字节用消费者的连接所没有的密钥密封。
  - ✓ `[Zstd, AesCtr, Stream<In, Out>]` 或 `[Zstd, Stream<In, Out>, ChaCha20]`。

**MANUAL：** [trim](MANUAL.zh-CN.md#trims) · [为什么存储的负载需要 trim](MANUAL.zh-CN.md#why-a-stored-payload-needs-a-trim) ·
[三种 trim 以及谁持有什么](MANUAL.zh-CN.md#the-three-trims-and-who-holds-what) ·
[在字段或 pack 上书写 trim](MANUAL.zh-CN.md#writing-a-trim-on-a-field-or-on-a-pack) ·
[在选定的深度切开一条链](MANUAL.zh-CN.md#cutting-a-chain-at-a-chosen-depth) ·
[深度决定存储必须运行什么](MANUAL.zh-CN.md#the-depth-decides-what-the-store-must-run) ·
[用 trim 存储与回放](MANUAL.zh-CN.md#store-and-replay-with-trims) · [具名 Stream pack 上的 trim](MANUAL.zh-CN.md#trims-on-named-stream-packs) ·
[Stream 成帧](MANUAL.zh-CN.md#stream-framing---chunked-and-interruptible) · [自定义变换阶段](MANUAL.zh-CN.md#custom-transform-stages) ·
[flow](MANUAL.zh-CN.md#flows---a-chain-declared-once)

</details>

<a id="r2-versioning-without-version-fields"></a>
### R2. 无版本字段的版本管理

*场景：现场的多代固件 · 用户从不更新的应用版本 · 与旧一代并存的新一代后端。*

**问题。** 旧固件和旧应用会使用多年。每条消息都携带一个版本，每个处理器都有按版本的分支。没人删除字段，因为这很危险。新的服务器版本意味着新的端口和一个迁移时间窗口。

**手工搭建。**

- 每条消息一个版本字段，每个处理器一个 `switch (version)`，
- 永远保持“为兼容而可选”的字段，
- 带版本的端口或路径，以及负载均衡器的规则，
- 兼容性测试矩阵。

**AdHoc。** **不要编辑**已部署且你无法更新的一代。新一代是一个**新主机**，拥有自己的连接，你把它声明在旧一代旁边。多路复用器把两代放在同一个端口后面：

```csharp
class PositionV2 { float lat; float lon; }                // 固件 2.x 构建时面向的 pack
class Position   { double lat; double lon; float speed; }

/// <see cref="InJAVA"/>
struct Fleet : Host { }                                    // 后端
/// <see cref="InCS"/>
struct VehicleLegacy : Host { }                            // 固件 2.x，仍在现场
/// <see cref="InCS"/>
struct Vehicle : Host { }                                  // 固件 3.x

interface TelemetryLegacy : Connects<VehicleLegacy, Fleet> { [l____________<PositionV2>] struct Start { } }   // 已冻结
interface Telemetry       : Connects<Vehicle, Fleet>       { [l____________<Position>]   struct Start { } }   // 可自由修改

interface FleetPort : Multiplex<(Telemetry, TelemetryLegacy)> { }   // 两代，一个端口
```

<details>
<summary>如何运行、为什么可行、限制</summary>

运行时：

- 端口上的每个套接字都以一个字节开头：拨号主机的 mux id。在第一个 pack 到达之前，生成的 `FleetPort.apply(id)` 把套接字交给那一代的连接。这个字节之后，任何 pack 都不再附加任何东西。
- 旧设备保留它们构建时面向的 pack 和状态机。新设备得到 `Telemetry` 的所有变更。处理器从不询问它在和哪个版本通信。
- CI 让旧一代保持冻结。`AdHocAgent ./FleetProtocol.cs~` 显示一处编辑影响的主机。它把结果以 `adhoc-impact` JSON 放进报告页。把它提取到 `impact.json`。然后，当冻结的主机在列表中时，一行命令就让构建失败：

  ```shell
  jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json || exit 1
  ```

- 服务器以同样的方式分代：`FleetV2` 带有它自己的多路复用器。两个生成的多路复用器合并成同一端口后面的一个函数。

![一条时间线，分三个阶段，阶段之间是虚线。阶段 1：2.x 设备（主机 Vehicle）拨入 Fleet 的 443 端口。在那里，多路复用器 FleetPort.apply(id)（画成旋转开关）把它们交给连接 Telemetry。Console 共享这个端口。因此，端口从第一天起就是多路复用的。每台设备都以首字节（拨号主机的 mux id）开始自己的套接字。阶段 2：2.x 设备现在是 VehicleLegacy（在 IDE 中改了名，字节相同）。它们带着一把挂锁：已冻结，永不编辑。旁边是自由的 3.x Vehicle 设备。两者拨入同一个端口。在 Fleet 内部，首字节把每个套接字送到带 PositionV2 的 TelemetryLegacy，或带 Position 的 Telemetry。下方，一道 CI 门禁运行 AdHocAgent FleetProtocol.cs~，并读取 adhoc-impact JSON。当 VehicleLegacy 在 update 或 removed 中时，门禁失败。阶段 3：3.x Vehicle 成为冻结的一代。4.x 设备（新主机 VehicleV4）经新连接 TelemetryV4 到来。2.x 那一列变淡：已退役，只剩少数 2.x 设备。VehicleLegacy 和 TelemetryLegacy 留在端口中，因此它们的字节不会分配给新主机。TelemetryLegacy 在端口中变淡，CI 现在守护 Vehicle。底部一条横幅：任何 pack 中都没有版本字段，任何处理器中都没有按版本的 switch。每个套接字一个字节，从不是每个 pack 一个字节。](docs/img/readme-generations-timeline.zh-CN.svg)

**为什么可行。**

- 线上没有版本字段，代码中没有版本分支。首字节给出答案，每个套接字一次。
- 旧方言被冻结。新方言可以删除 pack、重命名状态、修改类型。
- 要退役一代，删除它的主机、连接和 pack，以及它们在编号表中的行。当这台主机已没有设备还能拨入时，再这样做。其他主机的字节不变。
- 每次变更时，一项机器检查确保没有编辑改动冻结的一代。
- 客户端和服务器的各代共享一个监听器、一张证书和一个 NAT 洞。

**限制。**

- 这种方法适合已知的群体：你发货的设备，退役日期由你掌控。它不适合代数没有上限的开放生态。
- “冻结”就是严格冻结。pack 没有字段标签。因此，在任何地方加一个字段、加宽一个类型或改变字段顺序，都会得到另一个 pack。
- 这个字节是主机的 mux id，保存在描述的编号表中。添加或删除一台主机时，其他主机的字节保持不变。但被删除主机的字节空了出来，一台开始拨号多路复用器的新主机可能得到它。现场的设备继续发送它构建时得到的字节。只要这台主机还有设备可能拨入，就把已退役的主机及其连接保留在多路复用器中。
- AdHocAgent 只给拨号多路复用器而还没有 mux id 的主机分配 mux id，并且从不释放它。描述中彼此看不到的两个分支可能把同一个字节分配给两台主机。这类冲突以及不再使用的字节都由你来解决（[主机的 mux id](MANUAL.zh-CN.md#the-mux-id-of-a-host)）。
- 多路复用器必须至少有两个连接。如果一次退役只剩下一个连接，就把已退役的连接保留在元组中。

**MANUAL：** [演进协议](MANUAL.zh-CN.md#evolving-a-protocol) ·
[新一代就是一个新主机](MANUAL.zh-CN.md#a-new-generation-is-a-new-host) ·
[什么会改变线上字节，什么不会](MANUAL.zh-CN.md#what-changes-the-wire-and-what-does-not) ·
[何时适合把各代分开](MANUAL.zh-CN.md#when-separate-generations-fit) ·
[同一端口后面的多代](MANUAL.zh-CN.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[一个端口背后的多代服务器](MANUAL.zh-CN.md#server-generations-behind-one-port) ·
[在流水线中守护冻结的一代](MANUAL.zh-CN.md#guarding-a-frozen-generation-in-a-pipeline)

</details>

<a id="r3-one-public-port-for-many-services"></a>
### R3. 一个公共端口承载多个服务

*场景：面向浏览器、移动应用和管理工具的边缘服务器 · 一个绝不允许上互联网的后端。*

**问题。** 每个服务都需要自己的端口、防火墙规则和证书。移动客户端必须到达一个不允许暴露的后端。因此，后端前面的代理要把所有数据解码再重新编码。

**手工搭建。**

- 每个服务一个端口，或一个检查每个请求以便路由它的代理，
- 一个终止客户端协议并重新发出调用的网关，
- 每个端点的证书和防火墙规则。

**AdHoc。** 在多路复用器中列出共享这个端口的连接。列表中也可以有一条不包含边缘主机的连接：

```csharp
// 主机的语言标记已省略
struct Browser : Host { }  struct Admin : Host { }  struct Mobile : Host { }
struct Edge    : Host { }   // 拥有公共端口
struct Backend : Host { }   // 只能从 Edge 到达

interface Console     : Connects<Browser, Edge>    { /* 状态和分支 */ }
interface AdminLink   : Connects<Admin,   Edge>    { /* ... */ }
interface EdgeBackend : Connects<Edge,    Backend> { /* ... */ }   // 承载连接
interface Query       : Connects<Mobile,  Backend> { /* ... */ }   // Edge 不是它的参与方

interface EdgePort : Multiplex<(Console, AdminLink, Query)> { }
```

<details>
<summary>如何运行、为什么可行、限制</summary>

运行时：

- 每个套接字的首字节指明拨号的主机。Browser 和 Admin 进入 Edge 自己服务的连接。
- Mobile 拨入同一个端口，但 `Query` 连接的是 Mobile 和 Backend。Edge 在 `EdgeBackend` 之上的隧道中运送 `Query` 的字节，并不解码它们。Backend 从不暴露。Mobile 和 Backend 不需要彼此之间的链路。
- 连接上有 `[Noise]` 时，这个类型的所有运行时连接都是加密的：先是 Noise 握手，然后是 ChaCha20-Poly1305 记录。首字节不加密：它在握手之前发送。
- 部署时，你选择一个端口，或每个连接一个端口。同一份生成的代码服务这两种形态。例如，混合形态可以把管理连接保留在只有 LAN 能到达的端口上。

![两个面板。左侧（变暗）：每个服务一个端口。Browser 和 Admin 拨入 Edge 的两个端口，Mobile 拨入 Backend 的一个端口。有三个端口、三枚证书徽章和三个防火墙标签。Backend 暴露于互联网，位于一个红色警告三角下方。右侧：一个端口。Browser、Admin 和 Mobile 各自拨入 Edge 唯一的 443 端口。每个箭头末端有一个表示其首字节的小黄方块：Browser 的字节、Admin 的字节和 Mobile 的字节。端口上有一把锁。注释：Edge 上的 X25519 密钥，一次 Noise NK 握手，然后每条连接上都是 ChaCha20-Poly1305 记录，首字节在握手之前发送，不加密。在 Edge 内部，多路复用器 EdgePort.apply(id)（画成旋转开关）把 Browser 和 Admin 交给 Edge 自己服务的连接 Console 和 AdminLink。Query 是 Mobile 的连接，它作为一条紫色虚线隧道，沿物理链路 EdgeBackend 延伸到 Backend。Backend 位于一堵标有“私有网络”的墙后，不暴露。Edge 不解码 Query。页脚：一个监听器、一个地址、一张证书、一个 NAT 洞。部署时你选择共享端口或独立端口，生成的代码相同。](docs/img/readme-edge-port.zh-CN.svg)

**为什么可行。**

- 一个监听器、一个要公布的地址、一张要续期的证书、一个要在 NAT 上打通的洞。
- 后端保持私有。边缘中继 `Query`，而不重新实现它。
- 只共享所拨地址的对端，各自保留自己的连接、pack 和状态机。
- 不给每个 pack 附加任何东西。这个字节每个套接字只发送一次。

**限制。**

- 一条中继连接需要恰好一个承载连接：端口所在主机与被中继连接的一台主机之间的一条物理连接。如果没有承载连接，或者有两条，
  AdHocAgent 会停止，并告诉你要改什么。
- 多路复用端口是 TCP 或 WebSocket。列表中不能有 `[UDP]` 连接或虚拟连接。
- 双方必须一致认定这个端口是多路复用的。
- 池化的连接对象依次服务一个又一个调用方。因此，要在它的 `Connection Release` 区域中和关闭时清理你自己的字段。

**MANUAL：** [多路复用](MANUAL.zh-CN.md#multiplexing) · [声明多路复用器](MANUAL.zh-CN.md#declaring-a-multiplexer) ·
[被多路复用套接字的首字节](MANUAL.zh-CN.md#the-first-byte-of-a-multiplexed-socket) ·
[声明一次，部署时选择](MANUAL.zh-CN.md#declared-once-chosen-at-deployment) ·
[多路复用器中的中继连接](MANUAL.zh-CN.md#relayed-connections-in-a-multiplexer) ·
[接线一个多路复用端口](MANUAL.zh-CN.md#wiring-a-multiplexed-port) · [加密算法的密钥](MANUAL.zh-CN.md#keys-of-a-cipher)

</details>

<a id="r4-a-client-that-never-loses-an-order-or-an-event"></a>
### R4. 永不丢失订单或事件的客户端

*场景：在电梯里付款的手机 · 蜂窝链路每隔几分钟就出故障的追踪器 · 地下室里的现场服务应用。*

**问题。** 订单或告警只发出一半时，套接字出了故障。如果你再发一次，对端可能收到两次。如果你不再发，它就丢失了。重连之后，双方要重新登录，并重新找到各自进行到的位置。

**手工搭建。**

- 一个发件箱、序号和确认、一个重试循环，
- 幂等键和服务器上的一张去重表，
- 一台带“我刚才到哪了”握手的重连状态机。

**AdHoc。** 声明套接字关闭后会话保留多久。再声明每一侧以保证送达的方式发送哪些 pack：

```csharp
[Resumable(30 * 60)]
interface Shop : Connects<App, Backend> {
    [Resumable(0)] [L____________<Authorizing, App.Login>] struct Start { }       // 登录之前没有什么要保留的
    [Resumable(0)] [____________R<Working, Backend.Welcome>]
                   [____________R<Close, Backend.Denied>]  struct Authorizing { }

    [Resumable(60 * 60 * 24)]                                // 工作会话为它的手机等待一天
    [l____________<(App.Order, App.Location)>]               // Location：快照，下一条会替换它
    [____________r<(Backend.Receipt, Backend.Welcome)>]      // Welcome 也一样：被认领的会话回复新的登录
    struct Working { }

    interface FromApp     : Resumable<App, App.Order>         { int resumable_megabytes => 10; }   // 一次，按序
    interface FromBackend : Resumable<Backend, Backend.Receipt> { int resumable_megabytes => 4; }
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

在后端，恢复就是普通登录处理器里的一次调用（C#）：

```csharp
var ext = conn.ext_connection;
long session_id = pack.resume_token != 0 ? ext.reclaim(pack.resume_token, account_id)   // 这个已证明账户的挂起会话迁移到这个套接字上
                                         : ext.identify(account_id);         // 首次登录
// 通过 ext.Internal 回复 Welcome(session_id)：认领之后，这就是那个已挂起的会话
```

运行时：

1. 套接字丢失时，已标识的会话被**挂起**。它的 Actor、它们的状态、你的对象和日志都保留。套接字和缓冲区回到各自的池。
2. 离线时，应用可以继续发送订单。每个订单立即进入日志（最多到 10 MB 的上限）。它在重连之后发出。应用在这段时间发送的 `Location` 会被丢弃。
3. 在新套接字上，照常执行登录。在后端，`reclaim` 把已挂起的会话移到新套接字上，它仍处于 `Working`。然后，两端都触发 `resume`。
4. 接收器告知自己的位置，发送器从那里重放。每个订单**一次、按序**到达。发到一半的订单从套接字停止处的那个字节继续。

代价：

- 每次发送时，每个保证送达的 pack 在日志中复制一份，
- 接收器每收到 64 KiB 保证送达的 pack，就有一个 `Confirm_`。`Confirm_` 是只有 pack id 的服务 pack。

pack 本身不携带额外的数据。不保证送达的 pack 不会被复制。服务 pack 由生成器替你生成，因此你不用为它们声明任何东西。

![一条三泳道的时间线：App 在顶部，线路在中间，Backend 在底部。有三个区段：套接字 1、无网络、套接字 2。在套接字 1 上，Order 41 带着对勾到达，Receipt 41 返回。一张 Location 快照通过。在套接字出故障的位置，一个红色标记切断 Order 42：丢失。在中断区，App 泳道下方，日志保存着 42 和 43。Order 43 在离线时发送，进入日志。Order 41 在确认之后被释放。离线时发送的 Location 被丢弃。在中断区，Backend 泳道显示已挂起会话的方框。它保存仍处于 Working 的 Actor、你的对象和它的日志，没有套接字和缓冲区。它最多等待 Resumable(60 * 60 * 24) 秒。在套接字 2 上：带令牌的 Login，然后是 Backend 上的 reclaim。已挂起的会话移到套接字 2 上，两端都触发 resume。Backend 回发一个服务 pack Continue_。然后 Order 42 和 43 从日志重放，一次、按序打上对勾。页脚：你声明 Resumable 和 Resumable<App, App.Order>，并写一次 reclaim 调用。不覆盖的情况：没有 resumable_sync_ms 时的系统重启，或者没有日志文件的发送方。这会导致 resume(null) 和一次新的同步。](docs/img/readme-never-lose.zh-CN.svg)

**为什么可行。**

- 两种声明和一次调用，取代发件箱、重传协议、去重器和重连状态机。
- 恢复不是第二套协议。它是同样的登录加一次 `reclaim` 调用。服务器上的对话在与之前相同的对象中继续。
- 你按 pack 选择可靠性。快照不进入日志。
- 日志达到上限时，发送队列停止。这是背压，而不是无限增长。

**限制。**

- 保证只在发送方的日志文件存在期间有效。重启系统之后，只有设置了 `resumable_sync_ms`，会话才会继续。否则，接收器收到
  `resume(null)`，并重新同步。
- 如果某些状态在日志文件丢失后必须保留，就把它描述为 pack 并存储起来。在文件或数据库行中，pack 就是与线上相同的字节。启动时，用这些 pack 重建状态。
- 每一侧在发送保证送达的 pack 之前都要标识自己的连接。应用也必须这样做。
- 会话 id 不是秘密。在 `reclaim` 之前先认证对端。

**MANUAL：** [会话、保证送达、UDP](MANUAL.zh-CN.md#sessions-guaranteed-delivery-udp) ·
[挂起会话](MANUAL.zh-CN.md#parking-a-session) · [断线瞬间在途的 pack](MANUAL.zh-CN.md#packs-in-flight-at-the-moment-of-loss) ·
[在接受连接的一侧继续：认领](MANUAL.zh-CN.md#continuing-on-the-accepting-side-reclaim) ·
[保证送达](MANUAL.zh-CN.md#guaranteed-delivery) · [日志如何工作](MANUAL.zh-CN.md#how-the-journal-works) ·
[保证的代价](MANUAL.zh-CN.md#what-the-guarantee-costs) ·
[发送方丢失了日志时](MANUAL.zh-CN.md#when-the-sender-has-lost-its-journal) ·
[会话身份的陷阱](MANUAL.zh-CN.md#pitfalls-of-session-identity)

</details>

<a id="r5-guaranteed-where-it-matters-fresh-after-a-reconnect"></a>
### R5. 该保证的地方有保证，重连之后依然新鲜

*场景：多人游戏 · 在时常出故障的无线电或移动链路上的机器人、无人机和农机。*

**问题。** 输入、命令和聊天必须一次、按序到达。位置和电量读数必须新鲜，而不必可靠。TCP 在每次丢包时都会停下来，重发已经过时的数据。裸 UDP 会丢失命令。链路要穿过 NAT，而且必须加密。

**手工搭建。**

- 会话恢复和一条重连路径，
- 为命令准备的序号、确认和重发队列，
- 一条不使用这一切的第二条样本路径，
- NAT 保活和双方的 TLS 配置。

**AdHoc。** 在 UDP 上，每个 pack 默认都有保证。你点名可以丢失的 pack：

```csharp
interface Volatile : _<(Client.PlayerPosition, Server.Telemetry)> { }   // 快照：下一条替换上一条

[UDP<Volatile>(30 * 60)]                          // 走 UDP；已挂起的会话最长等待 30 分钟
interface GameLink : Connects<Client, Server> {   // 这里没有 Resumable<...>：其余一切都已有保证
    [l____________<(Client.Input, Client.PlayerPosition, Chat)>]
    [____________r<(Server.Score, Server.Telemetry, Chat)>]
    struct Play { }
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

运行时：

- AdHocAgent 为每台主机声明一条保证送达段，覆盖这台主机发送的除 `Volatile` 之外的一切。接收器发现丢失的数据报。然后，发送器从自己的日志重放这个数据报携带的保证送达的 pack。丢失的位置就没了，下一个位置已经在路上。
- 每个数据报花费一个 9 字节的头部。头部同时携带确认。
- 运行时保持 NAT 绑定有效（15 秒没有发送就发一次 ping）。它用拥塞控制来控制速度。它发送的数据报负载最多 1200 字节。
- 连接上有 `[Noise]`（NK、IK 或 KK）时，每个数据报都经过加密和认证（16 字节标签）。
- 连接上的变换链（`[Zstd]`、`[ChaCha20]`）应用于每个 pack。因此，一个丢失的数据报不会破坏后续 pack 的压缩器或加密算法。
- 对端停止一切通信时，它已标识的会话被挂起，与在 TCP 上相同。因此，掉线的玩家可以回到同一个会话。
- `PlayerPosition`（两个 float，64 位）是一个 Value Pack。在 C# 和 Java 中，它是一个 64 位数字，每个样本都没有对象。

![Client 在左，Server 在右。两者之间，一条点线 UDP 线路上有一排六个数据报。每个数据报以一小段携带其编号的头部开头。一个标注说明它：9 字节头部，含标志、连接 id、序列、编号。在数据报内部，实心橙色的 Input 和 Chat pack 有保证，带编号 1 到 5 和一个小的日志符号。灰色虚线的 Position pack 没有保证。一个红色标记击中第三个数据报，其中有 Input 3、Chat 4 和一个 Position：丢失。第四个数据报只有一个 Position，它显示出编号中的缺口，接收器请求继续。第一行，有保证的，Server 收到的：Input 3 和 Chat 4 在第五个数据报中再次到来，带有“从日志重放”的标注。pack 一次、按序到达：1 2 3 4 5。第二行，无保证的：丢失的 Position 带一个叉，下一个 Position 到达。下一个替换它，不重放。左下角橙色字：UDP<Volatile>(30 * 60)，说明：在 TCP 上，你点名不允许丢失的 pack。在 UDP 上，你点名可以丢失的 pack。一条附注：Position 就是 PlayerPosition { float x; float y; }，64 位，一个数字：一个 Value Pack。一张设置卡片：NAT 保活 15 秒，空闲 30 秒，mtu 1200 字节，窗口 256 KiB，拥塞控制开启，X25519 密钥。每个数据报都经过加密，并用 16 字节标签认证。](docs/img/readme-udp-selective.zh-CN.svg)

**为什么可行。** 可靠性是按名字为每个 pack 做的声明：

- *在 TCP 上，你选择不允许丢失的 pack。*
- *在 UDP 上，你选择可以丢失的 pack。*

一个套接字、一台状态机和一套处理器承载这两种 pack。丢包恢复、NAT 保活、拥塞控制和加密都是运行时的一部分，由运行时的设置调节。你不用把它们当作单独的一层来维护。

**限制。**

- TypeScript 中没有：浏览器无法打开 UDP 套接字。因此，浏览器玩家是 WebSocket 连接上的一台独立主机。
- Dart 在 `dart:io` 上有 UDP，在 web 构建中没有。
- `[UDP]` 连接有自己的端口，不能加入多路复用器。
- 它的日志大小固定，每个发送主机 100 MB。
- 发送保证送达的 pack 之前，先标识连接。

**MANUAL：** [UDP 连接](MANUAL.zh-CN.md#udp-connections) · [每个 pack 都保证送达，双向](MANUAL.zh-CN.md#every-pack-guaranteed-both-ways) ·
[在 UDP 上让 pack 不受保护](MANUAL.zh-CN.md#leaving-packs-unguarded-on-udp) · [UDP 连接的规则](MANUAL.zh-CN.md#rules-for-udp-connections) ·
[保证送达连接上的逐 pack 变换链](MANUAL.zh-CN.md#per-pack-chains-on-connections-that-guarantee-packs) ·
[Value Pack](MANUAL.zh-CN.md#value-packs)

</details>

<a id="r6-a-gateway-that-never-needs-a-schema-update"></a>
### R6. 永远不需要更新 schema 的网关

*场景：网关后面的传感器 · NAT 后面经过会合消息代理接入云的设备 · 经过枢纽访问私有服务的浏览器仪表盘 · 经过车辆所拨入的后端访问一辆车的技术员工具。*

**问题。** 中间主机解码每条消息，再重新编码。这对每条消息花费两趟处理和一个堆对象，而且中间主机看得到明文。当一条消息增加一个新字段时，你必须重新构建并部署每个网关。

**手工搭建。**

- 一座自带每种消息类型副本的桥，
- 一套你自己的方案，把多台设备复用到一条上行链路上，
- 到网关为止的加密，
- 没有端到端背压的队列。

**AdHoc。** 在两台重要的主机之间声明一条**虚拟连接**。网关只在它的路径上：

```csharp
interface SensorToGateway : Connects<Sensor, Gateway> { [_____lr_____<Ping>] struct One { } }   // 物理链路
interface GatewayToCloud  : Connects<Gateway, Cloud>  { [_____lr_____<Ping>] struct One { } }

[Zstd(6), ChaCha20]                                   // 端到端：只压缩一次，越过网关保持密封
interface SensorToCloud : VirtuallyConnects<Sensor, Cloud, Gateway> {
    int VirtuallyConnects<Sensor, Cloud, Gateway>.MaxTunnels => 65536;   // 许多传感器，一条上行链路：2 字节 tunnel_id
    [l____________<(Sensor.Reading, Sensor.Alarm)>]
    [____________r<Cloud.Config>]
    struct Run { }
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

运行时：

- Sensor 和 Cloud 在一条隧道上得到完整的连接（pack、Actor、状态机）。网关得到一个生成的 **Relay** 和一个路由器。在路由器的 `Tunneling` 区域中，你的代码把 `tunnel_id` 映射到出站连接。
- 中继转发每条隧道的字节。它不解码也不组装它们，也没有 schema。1 GB 的隧道和 64 字节的隧道对它占用同样的内存。
- 上行链路变慢时，中继停止读取。然后，TCP 背压到达最初的发送方。网关中没有队列增长。
- 传感器在一帧的中途消失时，只有它自己的隧道以 `ABORT` 结束。上行链路和其他隧道继续。Actor、截止时间、`[Grouped]` 和保证送达穿过隧道工作，与在直连链路上相同。
- 变换链只在两个端点运行。网关转发压缩、加密的块，不持有密钥。你也可以在无线电路段上加一条链。跳点上的链保护链路，隧道链保护对话。

![左侧四个传感器（隧道 1 到 4），中间是 Gateway，右侧是 Cloud。短的蓝色无线电路段从传感器连到网关，每段包在一个薄套管内。其中一段两端有钥匙符号，标注：每条无线电路段可选的跳点链，只保护链路。一条粗的蓝色上行链路从网关连到 Cloud。它承载所有传感器混在一起的隧道帧，标注：frame = [id][tid][len][data]…[0]。每帧的 tunnel_id 是紫色的，数据带斜纹，表示已密封。上方，一捆嵌套的紫色虚线从每个传感器越过网关，直接向下进入 Cloud。它的标注是 SensorToCloud: VirtuallyConnects<Sensor, Cloud, Gateway>，[Zstd(6), ChaCha20] 端到端。这捆线上有一个密封信封，附注：密封的块，网关不持有密钥。网关内部只有一个漏斗、一张小路由表和三块芯片。漏斗是 Relay：它读取 pack id 和 tunnel_id，并转发区域。路由表是 Tunneling（你的代码）：tunnel_id 到上行链路。芯片：没有 schema，没有密钥，内存中一个区域。一条橙色标注：Sensor.Reading 增加一个新字段，你不用重新构建网关。传感器 3 的无线电路段被切断（没了）。它在上行链路上的帧以红色 ABORT 代替终止符结束。只有隧道 3 结束。上行链路和其他隧道继续。底部，一条浅橙色的背压箭头从上行链路回到网关下方，指向一个传感器。上行链路变慢，中继停止读取，TCP 窗口关闭，发送方变慢。这是端到端背压，网关中没有队列增长。](docs/img/readme-gateway-relay.zh-CN.svg)

**为什么可行。**

- 网关不知道 schema。传感器 pack 变化时，你不用修改网关，也不用重新部署它。
- 恒定内存和端到端背压取代不断增长的队列。
- 负载穿过跳点时保持机密。中继没有阶段代码，看不到明文。
- 一份声明给出网关代码和端点代码。AdHocAgent 对照物理链路检查路由。

只有当中间主机不允许读取它承载的内容时，中继才是正确的选择。按中间主机必须做的事来选择：

| 中间主机必须…… | 使用 | 方案 |
|:--|:--|:--|
| 在连接之间路由字节，并且永不读取它们 | 虚拟连接及其生成的 Relay | 本方案 |
| 充当隐藏主机前面唯一的公共端口 | 多路复用器中的中继连接 | [R3](#r3-one-public-port-for-many-services) |
| 保存负载并稍后重放，而不需要其 schema | trim | [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read)、[R11](#r11-a-log-broker-that-compresses-once-and-fans-out) |
| 按元数据路由，并保持负载不透明 | pack 头部和 trim | [R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) |
| 通过继续向下调用来应答一个调用 | 级联 RPC | [MANUAL](MANUAL.zh-CN.md#cascading-rpc-multi-hop-relay) |
| 检查、变换或扇出内容 | 你用流 API 构建的智能中间层（AdHoc 不生成它） | [MANUAL](MANUAL.zh-CN.md#choosing-what-the-middle-tier-does) |

**限制。**

- `[ChaCha20]` 隐藏内容，但不做认证。中继无法读取隧道，但它可以改动字节，而端点察觉不到这种改动。要完整性，加一个 MAC 阶段。
- 隧道上的链的密钥由你的代码在两个端点注入，每个流一个新密钥。
- 中继等待缓慢的出站连接时，它的入站连接收不到任何其他数据。
- 虚拟连接只经过物理链路。它从不出现在多路复用器的列表中。

**MANUAL：** [虚拟连接与中继](MANUAL.zh-CN.md#virtual-connections-and-relays) ·
[声明虚拟连接](MANUAL.zh-CN.md#declaring-a-virtual-connection) ·
[纯隧道与结构化虚拟连接](MANUAL.zh-CN.md#tunnel-only-and-structured-virtual-connections) ·
[MaxTunnels](MANUAL.zh-CN.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay：运行时基元](MANUAL.zh-CN.md#relay-the-runtime-primitive-on-a-relay-host) · [关闭隧道](MANUAL.zh-CN.md#closing-a-tunnel) ·
[隧道上的变换链](MANUAL.zh-CN.md#transform-chains-over-a-tunnel) ·
[选择中间层做什么](MANUAL.zh-CN.md#choosing-what-the-middle-tier-does)

</details>

<a id="r7-live-dashboards-and-consoles-in-the-browser"></a>
### R7. 浏览器中的实时仪表盘与控制台

*场景：Web 应用 · 操作员控制台 · 车队与监控仪表盘。*

**问题。** 浏览器仪表盘需要以下这些，全部走一条连接，用 TypeScript：

- 服务器推送给它的实时数据，
- 对服务器的类型化调用，
- 有时服务器反过来向浏览器提问，
- 标签页关闭时结束的订阅。

**手工搭建。**

- 一个查询端点和一条独立的推送信道，
- 一个带类型字符串和请求 id 的文本信封，
- 一张带超时的待处理请求表，
- 一张带清扫器的订阅者表，
- 从服务器类复制来的 TypeScript 接口，
- 以字符串发送的 64 位 id。

**AdHoc。** 一条连接和三种 Actor 形态，每种有自己的代价。`Dashboard` 是 `InTS` 主机，`Server` 是 `InJAVA` 主机：

```csharp
class Sample { int metric; longJS at; float value; }   // longJS:64 位字段保持在 ±2⁵² 以内，在 TypeScript number 中精确

interface Console : Connects<Dashboard, Server>
{
    interface Notify : Actor                            // 函数组：即发即弃，双向
    {
        [____________r<(Note, Alert)>] struct Messages { }
        [l____________<Flag>]          struct Flags    { }
    }

    (L____________, CpuList) getCpu(ForPeriod req);     // RPC：浏览器问服务器
    (____________R, Status)  status(NoArg _);           // RPC：服务器问浏览器

    [Idle(120)]                                         // 停止续期的标签页会被释放
    interface Feed : Actor                              // 有状态：每个标签页最多 16 个存活订阅
    {
        int Actor.MaxActiveInstances => 16;

        [L____________<Live, Subscribe>]
        struct Start { }

        [____________r<Sample>]                         // 由服务器推送
        [l____________<Subscribe>]                      // 续期租约
        [L____________<End, Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![一个 TypeScript 的浏览器仪表盘和一个 Java 服务器，由一条 WebSocket 连接，三条泳道对应三种对话形态。橙色表示浏览器发送的 pack，蓝色表示服务器发送的 pack，黄色表示生成的内容。Notify，一个函数组：服务器推送 Note 和 Alert，浏览器发送 Flag。每台主机上的一个共享对象为它们服务，没有要获取、跟踪或释放的东西。RPC getCpu：ForPeriod 发出、CpuList 返回时，浏览器的调用方实例依次经过 Call、Reply、End。服务器通过一个未注册的池化上下文应答。RPC status 有同样的形态，方向相反：服务器提问，浏览器应答。Feed：在 Idle 120 下最多十六个有状态订阅。每个实例对有自己的地址。Subscribe 打开一个订阅，服务器推送 Sample pack。浏览器的续期让订阅保持有效。在服务器上，当浏览器不续期时，一个沙漏结束这个实例。服务器的 Sample 不算数。套接字按 pack id 和 Actor 地址分发。一把挂锁表示服务器密钥密封每条记录（Noise NK，ChaCha20-Poly1305），浏览器固定这个密钥。一块芯片写着：没有类型字符串，没有关联 id，没有 switch，没有清扫器。](docs/img/readme-recipe-dashboard.zh-CN.svg)


**运行时**

- 所有数据都走浏览器拨入的一条 WebSocket。接收器按 pack id 和 Actor 地址分发，从不按类型字符串。
- `Notify` 是每台主机上的一个共享对象。浏览器随时调用 `Notify.Flags.send_Flag(flag, conn)`。没有要获取、跟踪或释放的东西。
- `getCpu`：回复到达发问的代码，不需要你自己的请求 id。池中有对象时，双方都不为一次调用分配 Actor 对象。
- `Feed`：每个订阅是一个有自己地址的实例对。只有来自浏览器的 pack 会续期 `[Idle(120)]`。服务器的 `Sample` 推送不会续期它。因此，冻结标签页的订阅会自动结束。关闭的标签页会关闭连接及其所有实例。
- 在连接上写 `[Noise(NoiseAttribute.Pattern.NK)]`。这样，这个类型的所有运行时连接都会加密：先是 Noise NK 握手，然后每条记录用 ChaCha20-Poly1305，`ws://` 和 `wss://` 都一样。TypeScript 客户端在生成的区域“The keys of Noise”中固定服务器的密钥。

**为什么可行。**

- 一份描述就是 TypeScript 与 Java 之间的契约：类型、推送、双向调用和订阅的生命周期。生成器在两端生成相同的代码，你只在一处修改它。
- 每种形态只为自己需要的东西付出代价：
  - 函数组不创建也不跟踪任何东西。
  - RPC 不需要请求 id 表，它的应答方不注册任何东西。
  - 订阅是一个池化的实例对。
- `longJS` 让最大 2⁵² − 2 的 id 在普通 TypeScript `number` 中保持精确。在线上，它像任何 `[MinMax]` 字段一样收窄它们。

**限制。**

- TypeScript 主机只拨号。它没有服务器。
- RPC 简写对并发调用不设上限。要设置上限，就用 `MaxActiveInstances` 写出完整的 Actor。
- 处理器运行在连接的循环上。慢处理器会让它的方向停下。因此，把长时间的工作交给另一个线程。

→ MANUAL：[四种 Actor](MANUAL.zh-CN.md#four-kinds-of-actor) · [函数组 Actor](MANUAL.zh-CN.md#function-group-actor) ·
[RPC 方法](MANUAL.zh-CN.md#rpc-methods) · [\[Deadline\] 和 \[Idle\]](MANUAL.zh-CN.md#per-instance-timers-deadline-and-idle) ·
[longJS](MANUAL.zh-CN.md#longjs-and-ulongjs) · [加密算法的密钥](MANUAL.zh-CN.md#keys-of-a-cipher) ·
[两个循环](MANUAL.zh-CN.md#the-two-loops-threads-and-actor-handlers)

</details>

<a id="r8-long-running-jobs-with-progress-cancel-and-deadlines"></a>
### R8. 带进度、取消和截止时间的长时任务

*场景：应用中的导出、渲染和报表 · 后端的批量导入 · 现场控制器上的测试例程。*

**问题。** 一个任务要跑几分钟。用户想看到进度，想取消任务，还想同时运行多个任务。服务器必须限制每个客户端的任务数，并停止
卡住的任务。迟到的消息绝不能让已结束的任务重新开始。

**手工搭建。** 一个返回任务 id 的启动端点。一个轮询端点，或一个推送进度的通道。一张带状态列的任务表，以及一个取消端点。
每个任务一个定时器，每个客户端一个计数器。每一种竞态都要写专门的代码。

**AdHoc。** 任务是一个有状态的 Actor：一台由两台主机共同运行的小型状态机。

```csharp
interface Export : Actor
{
    int Actor.MaxActiveInstances => 8;                    // 每个客户端同时最多八个任务

    [L____________<Reply, ExportRequest>]
    struct Call { }

    [____________R<Running, ExportAccepted>]
    [____________R<End, ExportRejected>]
    struct Reply { }

    [Deadline(600)]                                       // 每个任务自己的十分钟
    [____________r<ExportProgress>]                       // 服务器汇报，状态保持不变
    [l____________<ExportCancel>]                         // 客户端请求停止
    [____________R<End, (ExportResult, ExportCancelled)>]
    struct Running { }
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![左侧是两台主机共同运行的 Export 状态机。它有四个方框：Call、Reply、Running 和 End。每个箭头的颜色表示发送方。ExportRequest 来自客户端。ExportAccepted 或 ExportRejected 来自服务器。来自服务器的 ExportProgress 和来自客户端的 ExportCancel 是停留在 Running 内的自环。ExportResult 或 ExportCancelled 从服务器指向 End。Running 里的沙漏表示 600 秒的 Deadline。说明文字表示由服务器主导 Running，客户端只能请求。右侧是一条连接，上面有三个任务实例对，上方是 3/8 的计数器（MaxActiveInstances）。每个实例对有自己的地址和状态。两个实例对处于 Running，各有一个填充程度不同的沙漏。一个实例对仍在 Reply。第九次 Acquire 落在一个灰色方框里：null、被拒绝、没有发送任何内容。如果对端打开第九个实例，它的连接被中止。底部是 epoch 消除的竞态。客户端的 ExportCancel（epoch 为 2）与服务器的 ExportResult 交错而过。服务器实例已经释放。因此这个取消到达一个未知实例，epoch 不为 0，服务器丢弃它。客户端收到结果，任务完成。](docs/img/readme-recipe-long-jobs.zh-CN.svg)


**运行时**

- `Export.Acquire(conn)`（TypeScript 中为 `acquire`）打开一个任务。每个任务是一个实例对，有自己的地址。因此八个任务可以在
  一个套接字上同时运行。
- 第九次 `Acquire` 返回 `null`（TypeScript 中为 `undefined`），不发送任何内容。如果对端打开第九个任务，主机把对端视为恶意，
  并中止它的连接。把你自己的准入规则（例如每个账户的配额）写进 `Check limit` 注入点。
- 只有服务器主导 `Running`。客户端只能请求（`ExportCancel` 是一个停留 pack）。服务器用 `ExportCancelled` 或 `ExportResult`
  做出决定。生成的代码拒绝发送当前状态不允许的 pack。
- 每次迁移都递增实例的 4 位 epoch，每个 pack 都携带这个 epoch。与结果交错而过的取消，到达的是一个已经不存在的服务器实例。
  它的 epoch 不为 0，因此服务器丢弃它。客户端照常收到结果。
- `[Deadline(600)]` 每个实例只花一个字段。任何任务都不需要定时器对象。时间到期时，`OnDeadline` 只释放那一个任务。连接和
  其他任务继续运行。
- 在 `END OnActivate` 里，把结果交给一个比对话活得更久的对象。然后实例回到它的池中，等待下一个任务。

**为什么可行。** 任务的生命周期是一台声明出来的状态机。它在两台主机上相同，由两台主机强制执行。常见的竞态不会发生，原因
有两个：每个状态只有一个主导方，epoch 丢弃过期的 pack。一个任务的成本是池中的一个实例加一个截止时间字段。你不需要任务表，
不需要轮询，也不需要清扫。

**限制。** 在服务器主导的状态里，取消是一个由服务器回答的请求。描述里写明了这一点。`[Deadline]` 和 `[Idle]` 结束单个
实例。`[ReceiveTimeout]` 和 `[TransmitTimeout]` 结束整条连接。

→ MANUAL：[当 RPC 简写不够用时](MANUAL.zh-CN.md#when-the-rpc-shorthand-is-not-enough) ·
[主导状态的一方](MANUAL.zh-CN.md#the-side-that-leads-a-state) ·
[打开实例及其上限](MANUAL.zh-CN.md#opening-an-actor-instance-and-its-limit) ·
[实例如何结束](MANUAL.zh-CN.md#how-an-actor-instance-ends) ·
[\[Deadline\] 和 \[Idle\]](MANUAL.zh-CN.md#per-instance-timers-deadline-and-idle) ·
[你的代码住在 Actor 里](MANUAL.zh-CN.md#your-code-lives-in-the-actor)

</details>

<a id="r9-fan-out-subscriptions-with-leases"></a>
### R9. 带租约的扇出订阅

*场景：给交易员的行情数据 · 给某一型号每辆车的新配置或告警 · 聊天室 · 实时列表的观察者。*

**问题。** 一个事件必须到达某个信息源的每一位订阅者，无论经过哪条连接或哪个中继。订阅者会来来去去。有些订阅者不取消订阅
就消失。

**手工搭建。** 在锁保护下按连接 id 建立的订阅者映射表。租约时间戳和一个清扫线程。每条关闭连接的路径上都有清理代码。还要
一条单独的路径，处理经由网关到达的订阅者。

**AdHoc。** 订阅是一个带 `[Grouped]` 特性的有状态 Actor。`[Idle]` 就是它的租约：

```csharp
interface Telemetry : Connects<Vehicle, Backend>
{
    [Idle(300)]                                   // 停止续约的车辆会被放行离开
    [Grouped]                                     // Backend 把所有连接的实例收集进分组
    interface Subscription : Actor
    {
        int Actor.MaxActiveInstances => 4;

        [L____________<Live, Vehicle.Subscribe>] // "型号 X，区域 Y"
        struct Start { }

        [____________r<(Backend.ConfigUpdate, Backend.RegionAlert)>]
        [l____________<Vehicle.Subscribe>]        // 续约会推迟租约
        [L____________<End, Vehicle.Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![后端的内存中保存着一份分组列表 Connection.Groups。它有三个分组：型号 X 区域 Y、型号 X 区域 Z、3 楼。每个分组是一条订阅实例链，实例通过自己的 prev 和 next 字段相连。每条链的链头有一把锁：分组就是它自己的锁。一个 ConfigUpdate 进入第一个分组，沿着链前进。从每个成员出发，有一个 pack 进入那辆车的发送队列。因此一辆慢车不会拖慢其他车辆。右侧是六辆车，每辆车有自己通往后端的链路。三个成员自行离开。V4 的 Unsubscribe 结束实例后，V4 移出第一个分组。V3 停止了续约，Idle 300 到期后，V3 从第二个分组淡出。闪电符号断开 V6 的连接后，V6 从第三个分组掉出。页脚写着：没有订阅者映射表，没有清扫线程，加入和离开都是 O(1) 且不分配内存，Idle 只统计车辆发来的内容。](docs/img/readme-recipe-fanout.zh-CN.svg)


你在后端的代码（Java）。订阅加入一个分组，推送遍历一个分组：

```java
// 一个订阅到达：实例加入其型号和区域对应的分组（groupFor 由你实现）
Subscription.State.Start.OnReceived.Vehicle_Subscribe.handlers.add(
        (pack, conn, actor, transmitter) -> actor.join(conn, groupFor(pack)));

// 向一个分组推送：在它自己的锁下遍历，每次发送只是入队
g.acquire();
try { for (Subscription s = g.head; s != null; s = s.next) Subscription.State.Live.ONE.transmitter.send(update, s.connection, s); }
finally { g.release(); }
```

**运行时**

- 加入或离开一个分组的成本是 O(1)，不分配任何内存。在分组自己的锁下遍历它，`acquire` 和 `release` 的用法如上。
  TypeScript 只有一个线程，所以它不用锁遍历分组。
- 遍历只在把 pack 放进队列期间持锁。一次发送只是把 pack 放进那条连接的队列。队列满时以 `false` 拒绝这个 pack。因此一辆
  慢车永远不会拖慢其他车辆。
- 实例在自己的 `Release` 里自行离开分组。这发生在 `Unsubscribe` 之后、`[Idle]` 或 `[Deadline]` 到期时，或者它的连接或
  隧道关闭时。分组里永远不会留着已消失的订阅者。
- `[Idle]` 只统计来自车辆的 pack。你向已消失的订阅者推送的更新不会让它继续存活。
- `Connection.Groups` 用同样的方式保存其他种类的分组列表：标的、型号、区域或房间。
- 中继主机后面的订阅者以同样的方式工作。在虚拟连接上声明这个 Actor。然后服务器把经由它所有中继到达的实例放进自己的分组。
  隧道关闭时，隧道的成员离开各自的分组。
- 在一条连接内部，组播 Actor（`MaxActiveInstances => +4`）在线上增加一个组地址。`cast(pack, connection)` 只发送一次
  pack，由对端交给每个成员。

**为什么可行。** 你不需要订阅者表，不需要清扫线程，也不需要租约记录。对话的每一种结束方式也都结束成员资格。你为订阅者保存的
数据在实例里，而每个处理器都会收到实例。对行情数据，用 `[MinMax]`、varint 和表示近期时刻的 `TimeSpanDef` 可以让 tick
变小（[R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes)）。订单走同一条连接上的保证送达段
（[R4](#r4-a-client-that-never-loses-an-order-or-an-event)）。

**限制。** 分组是单个主机进程内存中的列表。如果后端有多个进程，它必须自己在进程之间路由。`UNLIMITED` 群集不限制对端可以
打开的实例数。只在可信主机之间使用它。

→ MANUAL：[多连接的 Actor：\[Grouped\]](MANUAL.zh-CN.md#actors-of-many-connections-grouped) ·
[\[Deadline\] 和 \[Idle\]](MANUAL.zh-CN.md#per-instance-timers-deadline-and-idle) · [组地址](MANUAL.zh-CN.md#the-group-address) ·
[实例如何结束](MANUAL.zh-CN.md#how-an-actor-instance-ends) · [并发模式](MANUAL.zh-CN.md#concurrency-modes)

</details>

<a id="r10-files-media-and-ota-updates-of-any-size-resumable"></a>
### R10. 任意大小、可续传的文件、媒体和 OTA 更新

*场景：车辆和现场控制器的固件 · 聊天或现场服务应用里的视频附件 · 服务之间的归档。*

**问题。** 数百兆字节要穿过一条会断的链路，进入一台无法把它们放进内存的主机。断线之后，传输不能从零重新开始。传输不能
永远等待。接收方必须在使用数据之前校验它。

**手工搭建。** multipart 或分段下载端点。一套按块和偏移量续传的协议。每一跳上的临时文件。每次传输都有校验和步骤和超时。
数据到达之后再检查大小。

**AdHoc。** 按传输的形态选择工具：

| 传输 | 声明 | 得到什么 |
|:--|:--|:--|
| 长度已知的文件或归档 | 一个 `[S(N)] File` 字段 | 一个 varint 长度，然后字节从你的数据源流向套接字，再从套接字流入你的数据汇。如果总量超过 `N`，接收方在读取任何载荷字节之前就拒绝它 |
| 实时数据流，或开始时不知道长度的数据 | 一个 `[S(N)] Stream` 字段 | 形如 `[len][data] … [0x0000]` 的块，每个长度占两字节。数据源可以提前停止，也可以永不停止。两侧都强制执行 `[S(N)]` |
| 数百 MB 穿过会断的链路 | 有状态 Actor 里的分块 pack + `Resumable<Sender, Chunk>` | 套接字丢失时会话挂起。重连之后，日志精确地重发接收方没有完整收到的数据 |
| 重启，或比会话更长的中断 | pack 里的一个偏移量，接收方把它保存在持久存储中 | 新会话从这个偏移量继续 |

AdHoc 用这种方式传输自己的项目。每一次描述上传和每一次生成代码下载，都是一份 `(path, [S(0x5_000_000)] Stream)` 条目的
列表。AdHoc 在传输过程中压缩它们，任何地方都没有归档大小的缓冲区。蜂窝链路上的 OTA 更新同时使用最后两行：

```csharp
/**
<see cref = 'InJAVA'/>-                                  // 在车辆上，FirmwareChunk 是抽象的……
<see cref = 'FirmwareChunk'/>
<see cref = 'InJAVA'/>                                   // ……其余每个 pack 都是具体的
*/
struct Vehicle : Host { }

class FirmwareChunk { uint offset; [D(65_536)] Binary[,] data; }   // 每块至多 64 KiB

[Resumable(60 * 60 * 24)]                                // 挂起的会话等待一天
interface Telemetry : Connects<Vehicle, Fleet>
{
    /* ... 你的登录状态 ... */

    interface Update : Actor
    {
        int Actor.MaxActiveInstances => 1;               // 每辆车一次一个更新

        [____________R<Offered, FirmwareOffer>]          // 大小、一个 [D(32)] Binary[] sha256、一个 [D(64)] Binary[] 签名
        struct Start { }

        [L____________<Downloading, Accept>]             // Accept { uint from_offset; }
        [L____________<End, Decline>]
        struct Offered { }

        [Deadline(6 * 3600)]                             // 最多六小时
        [____________r<FirmwareChunk>]
        [l____________<Progress>]
        [L____________<End, (Installed, Rejected)>]
        struct Downloading { }
    }

    interface FromFleet : Resumable<Fleet, FirmwareChunk> { int resumable_megabytes => 128; }
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![顶部横带：后端从磁盘把 100 MB 的镜像分块读入一个小的套接字缓冲区。一列 FirmwareChunk pack 沿线路前进。每个 pack 有一个偏移量和至多 64 KiB 的数据。在车辆上，每个块的数据以接收缓冲区窗口的形式到达。它直接写入闪存，没有 64 KiB 数组。每台主机有一条平直的内存仪表：每个方向一个缓冲区，可用于任意大小的数据。中部横带：Update 状态机，状态为 Start、Offered、Downloading 和 End。FirmwareOffer（一个 32 字节 sha256 和一个 64 字节签名）来自后端。带 from_offset 的 Accept 或 Decline 来自车辆。FirmwareChunk 和 Progress 是 Downloading 上的自环。Installed 或 Rejected 指向 End。Downloading 上有一个六小时 Deadline 的沙漏和一枚徽章：MaxActiveInstances 1，一次一个更新。底部横带：一条进度条，每个块一格。在闪电符号处，套接字丢失，后端挂起会话。重连、登录和认领之后，车辆报出自己的位置。这个位置之后的两格有描边：日志重发它们，每格一次，按顺序。被丢失切断的那个块从它停下的字节继续。在电源符号处，车辆重启，它的会话已经消失。一个橙色标记（带 from_offset 的 Accept）表示新会话从车辆保存的偏移量继续。](docs/img/readme-recipe-big-transfers.zh-CN.svg)


**运行时**

- 内存占用不增长。`File` 或 `Stream` 通道在你的数据源或数据汇与套接字缓冲区之间分块搬运字节。每个方向只有一个套接字
  缓冲区。OTA 里，`FirmwareChunk` 在车辆上是抽象的。因此每个块的数据以接收缓冲区窗口的形式到达，你的代码把它们直接写入
  闪存。不需要 64 KiB 数组。
- 短暂掉线：后端挂起会话，`Update` 停在 `Downloading`。车辆回来，你的登录认领会话。然后车辆报出一个位置，在这个位置之前
  它的数据都已完整。后端从这个位置重发它的日志：每个块一次，按顺序。被丢失切断在中间的块，从套接字停下的那个字节继续。
- 重启和长时中断：日志只在挂起的会话存在期间保留（这里是一天）。重启之后，车辆没有自己那一侧的日志。车辆把自己的偏移量
  保存在持久存储中，并在新会话里回答 `Accept { from_offset }`。后端在镜像文件中移到这个位置。没有 `FromFleet` 时，仅靠这个
  偏移量就得到一种无日志的变体。
- `sha256` 和 `signature` 是定长的 `Binary` 数组，没有长度前缀。你的代码在回答 `Installed` 之前校验它们。`[Deadline]`
  结束卡住的下载。`MaxActiveInstances => 1` 拒绝第二个更新。

**为什么可行。** 续传是你声明出来的，不是你搭建出来的。应对掉线，你需要一个分块 pack 和一条保证送达段。应对重启，你需要
一个偏移量字段。更新流程是双方共同运行的一台状态机：报价、接受或拒绝、带进度的下载、安装或拒绝。

1 GB 镜像使用的套接字缓冲区与 64 字节状态 pack 相同。唯一的额外成本写在描述里：在后端，每条车辆连接至多 128 MB 未确认的
日志。这个日志先在内存中，然后在磁盘上的 4 MB 文件中。只用偏移量的变体没有这笔成本。

**限制。** 丢失时，`Stream` 或 `File` 可能正在传输。只有两个条件都成立时，它才从停下的字节继续：它的 pack 是保证送达的，
并且日志仍然可用。重启会丢失日志。因此会断的链路使用分块 pack：日志丢失之后，它们的偏移量仍然保留。通道数据源运行在发送
循环上，必须快速回答 `Read`。拨号的一方在 `resume` 触发时恢复自己的状态。

→ MANUAL：[裸通道](MANUAL.zh-CN.md#raw-conduits---stream-and-file) · [大小上限 \[S(N)\]](MANUAL.zh-CN.md#the-size-cap-of-a-conduit---sn) ·
[投递任意大小的归档](MANUAL.zh-CN.md#worked-example---delivering-an-archive-of-any-size) ·
[Binary、File 还是 Stream](MANUAL.zh-CN.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes) ·
[保证送达](MANUAL.zh-CN.md#guaranteed-delivery) · [丢失时在途的 pack](MANUAL.zh-CN.md#packs-in-flight-at-the-moment-of-loss) ·
[抽象 pack](MANUAL.zh-CN.md#abstract---your-code-holds-the-data) ·
[恢复接收方](MANUAL.zh-CN.md#restoring-the-state-of-a-receiving-side)

</details>

<a id="r11-a-log-broker-that-compresses-once-and-fans-out"></a>
### R11. 只压缩一次再扇出的日志代理

*场景：事件和审计日志 · 遥测历史 · 设备行程日志。*

**问题。** 生产者发送事件。代理把它们写入磁盘，并交给许多消费者。这时会出现两个问题之一：

- 代理为每个消费者把每批数据解压再重新压缩。
- 压缩发生在协议之外，类型化的消息丢失了。

另外，代理依赖每一种事件 schema。

**手工搭建。** 带压缩标志的批量信封。一个代理：为了追加而解码记录，再为每个消费者重新编码。一个由代理读取的 schema 注册表。

**AdHoc。** 在变换链内部放一个 trim：`Zstd` 在切点左侧，`ChaCha20` 在切点右侧。这就是 MANUAL 的完整示例：

```csharp
interface FromProducer : IfSendingFrom<Producer, ProducerToBroker> { }
interface FromBroker   : IfSendingFrom<Broker,   BrokerToConsumer> { }

// 压缩存储：代理解开链路加密，保留 Zstd blob，永远看不到 Event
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
<summary>如何运行、为什么可行、限制</summary>

![生产者持有一个类型化的 Event。它用 Zstd 把 Event 压缩一次，并用 ChaCha20 为自己的链路加密。代理只用那条链路的密钥运行逆向加密算法。它把压缩后的 blob 追加到一个只追加日志中，日志由标有字母 z 的砖块组成。日志的标签写着：Zstd blob，从来没有 Event。代理没有 schema，没有压缩器，也没有 Event 代码。在出口方向上，代理用每个消费者的链路密钥加密同样的字节。四个消费者解密并解压这些字节，得到一个类型化的 Event。下方的表格写着：生产者处压缩 1 次，代理中重新压缩 0 次，消费者处解压 N 次。一把标尺显示这条链：叶子、Zstd、切点标记、ChaCha20、线路。代理只运行切点右侧的部分。切点左侧的部分是存储形态，一个 Zstd blob。](docs/img/readme-recipe-log-broker.zh-CN.svg)


**运行时**

- 生产者 → 代理：生产者把 `Event` 序列化并压缩一次。然后它为这条连接加密 `Event`。代理只运行 `ChaCha20⁻¹`，并把压缩后的
  字节追加到它的日志：`store(bytes)`。
- 代理 → 消费者：代理交回同样的字节 `replay(bytes)`，用那个消费者的连接密钥加密。消费者解密并解压这些字节，得到一个
  类型化的 `Event`。
- 在代理上，`Event` 是字节进、字节出。代理从不构造 `Event`，也从不重新编码 `Event`。因此生成器不给代理任何 `Event` 类型的
  代码。
- 其他所有段都运行完整的链，两端都是类型化的 `Event`。

**为什么可行。** N 个消费者只花一次压缩，而不是 N 次。磁盘占用保持很小，代理没有压缩器，也没有 schema。事件可以增加新字段，
你不必修改或重新构建代理。每条链路有自己的会话密钥用于加密，日志保持紧凑。保留期和重放直接使用磁盘上原样的字节。你可以把
在线消费者作为一个带 `[Idle]` 租约的 `[Grouped]` Actor 来维护（[R9](#r9-fan-out-subscriptions-with-leases)）。

**限制。**

- 两条链路都需要加密传输层：pack 级的 `ChaCha20` 使用每条连接的会话密钥。代理持有这些密钥，能看到压缩后的明文。
- 如果代理不能看到明文，就使用你自己的加密阶段，其密钥只有生产者和消费者共享。然后把切点放在线路端：这就是
  [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read) 的无密钥存储。
- 切点左侧的链（`Zstd` 及其级别）是日志的持久化格式。在一个 flow 里只命名它一次。要修改它，就在旁边声明一个新 flow。不要
  编辑旧 flow。

→ MANUAL：[不看 schema 的日志代理](MANUAL.zh-CN.md#worked-example---a-schema-blind-log-broker) ·
[深度决定存储必须运行什么](MANUAL.zh-CN.md#the-depth-decides-what-the-store-must-run) ·
[三个 trim](MANUAL.zh-CN.md#the-three-trims-and-who-holds-what) · [加密算法的密钥](MANUAL.zh-CN.md#keys-of-a-cipher) ·
[trim 的陷阱](MANUAL.zh-CN.md#trim-pitfalls)

</details>

<a id="r12-least-knowledge-hosts-every-role-sees-only-its-own-messages"></a>
### R12. 最少知识主机：每个角色只看到自己的消息

*场景：试用和付费客户端层级 · 员工控制台 · 合作方和分析服务 · 权限不同的设备类别。*

**问题。** 每个服务和每个客户端都链接同一个消息库。访客客户端拥有构造员工消息的代码。分析服务拥有凭证类型。处理器靠手工
检查“谁可以发送什么、何时发送”。

**手工搭建。** 所有主机上都有一个共享消息库。授权中间件按角色检查消息类型。处理器里的顺序检查（“登录之前不行”）。每个客户端
层级一套 DTO 子集。针对打开太多或发送太多的对端，写专门的限制。

**AdHoc。** 对每个状态，每个连接列出每一方可以发送的 pack。标签和过滤模板按角色选择这些 pack：

```csharp
public class Catalog
{
    public class Item  { int sku; string title; }
    public class Price { int sku; long cents; }

    /// 🔒 仅限员工
    public class Margin { int sku; int percent; }
}

[SkipDoc(@"🔒")]
interface NoStaff<SCOPE> { }                    // 一条策略写一次，到处应用

interface GuestLink : Connects<Shop, Guest>
{
    [l____________<NoStaff<@Catalog>>]          // Item 和 Price：Margin 不在 Guest 的代码中
    [____________r<Guest.Browse>]
    struct Start { }
}

interface StaffLink : Connects<Staff, Shop>
{
    [L____________<Authorizing, Staff.Login>]   // 登录之前：只有 Login，别无其他
    struct Start { }

    [____________R<Working, Welcome>]
    [____________R<Close, Denied>]
    struct Authorizing { }

    [l____________<Staff.SetPrice>]
    [____________r<@Catalog>]                   // 员工看到整个目录，包括 Margin
    struct Working { }
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![一个矩阵。行是主机：TypeScript 的 Guest、C# 的 Staff 和 Java 的 Shop。列是 pack：Item、Price、带挂锁标签的 Margin、Browse、Login、Welcome 和 Denied、SetPrice。填充的格子表示这个 pack 在这台主机中生成。空格子表示这个 pack 不在这台主机的代码中。Guest 只有 Item、Price 和 Browse。Staff 有除 Browse 以外的所有 pack。Shop 全都有。一个标着 SkipDoc 挂锁的漏斗把 Margin 挡在访客连接之外，并划掉 Guest 的 Margin 格子。左侧是员工连接的状态。Start 只接受来自 Staff 的 Login。在 Authorizing 中，Shop 回答 Welcome 或 Denied。Denied 通往 Close，Welcome 通往 Working。在 Working 中，Staff 发送 SetPrice，Shop 发送目录。Start 中一个被划掉的 SetPrice 在发出前就被拒绝，并报告为 DISCARDED_BYSTATE。右侧是四条护栏。状态不允许的 pack 被拒绝并报告。未知的 pack id 会把连接当作断开的链路关闭。实例数比 MaxActiveInstances 多一个就中止连接。通道超过其 S(N) 上限会引发异常。](docs/img/readme-recipe-least-knowledge.zh-CN.svg)


| 主机 | 其生成的代码包含 | 不在其代码中 |
|:--|:--|:--|
| `Guest` (TypeScript) | `Item`、`Price`、`Browse` | `Margin`、`Login`、`SetPrice`、`Welcome`、`Denied` |
| `Staff` (C#) | `Login`、`Welcome`、`Denied`、`SetPrice`、`Item`、`Price`、`Margin` | `Browse` |
| `Shop` (Java) | 全部八个 pack | - |

**运行时**

- 主机的代码只包含主机用到的部分：它的连接、它发送或接收的 pack，以及构成这些 pack 的类型。一个角色不可以发送或解析的
  pack，不在它的代码中。
- pack 发出之前，当前状态检查它的 id。登录之前的 `SetPrice` 被拒绝并报告（`DISCARDED_BYSTATE`）。到达的意外 id 进入接收方
  的错误处理器。
- 如果接收方完全无法分发一个 pack id，它会把连接当作断开的链路关闭。可恢复的会话被挂起。在串行线路上，它只丢弃那一帧。
  如果对端打开的 Actor 实例比 `MaxActiveInstances` 多一个，
  它的连接被中止。超过 `[S(N)]` 上限的通道以异常失败。
- 只在 trim 后面保存载荷的主机，得不到载荷类型的任何代码
  （[R1](#r1-object-storage-that-keeps-bytes-it-cannot-read)）。

**为什么可行。** 每台主机从自己代码的结构中得到最小权限。主机不可以发送或解析的 pack，不在它生成的代码里。强制执行协议顺序的
是双方生成的状态机，而不是你的处理器代码。标签让大型描述易于管理。`Catalog` 里一个带 🔒 标签的新 pack 会自动留在访客连接
之外。

**限制。**

- 这不是认证。要知道对端是谁，你仍然需要自己的登录，以及传输层的服务器密钥固定。
- 两个层级共享的 pack 在两个层级的代码里都有。如果层级必须有不同的 pack，就拆分这个 pack。
- 过滤模式是区分大小写、不锚定的正则表达式。emoji 标签必须逐个码位匹配。
- 同一主机上权限不同的人是角色，不是主机：见 [R23](#r23-roles-and-rights-who-may-use-what-on-one-host)。

→ MANUAL：[声明连接](MANUAL.zh-CN.md#declaring-a-connection) · [Pack 集合](MANUAL.zh-CN.md#pack-sets) ·
[按名称和文档过滤](MANUAL.zh-CN.md#filtering-a-set-by-name-and-by-documentation) ·
[过滤模板](MANUAL.zh-CN.md#filter-templates-f) ·
[生成器为 Actor 和状态产出什么](MANUAL.zh-CN.md#what-the-generator-produces-for-actors-and-states) ·
[什么使一台主机成为需要更新的主机](MANUAL.zh-CN.md#what-makes-a-host-one-to-update) · [丢失与意图](MANUAL.zh-CN.md#loss-versus-intent)

</details>

<a id="r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes"></a>
### R13. 每个字节都要花空中时间：寥寥数字节的遥测

*场景：蜂窝或卫星链路上的追踪器和车辆 · 低功耗无线电 · 按流量计费的移动应用 · 任何永不停止的采样流。*

**问题。** 数千台设备每秒发送一个样本，每个字节都要花空中时间、电量和钱。文本重复字段名，并把数字写成一位位的数字字符。
人们手工排布的布局在固件和后端之间变得不一致。没人记得一个原始值的偏移或缩放。

**手工搭建。** 每种消息、每种语言都要做位打包，wiki 里写着“值 × 10 放进 short”之类的约定，时间戳还要用专门的技巧。

**AdHoc。** 声明你对每个值的了解：它的范围、它的值聚集在哪里、它有多新。然后生成器选择线上形式。你的代码继续使用物理值
（exTernal 层）。编码留在生成的代码内部和线上。

```csharp
class SecondsADay : TimeSpanDef                       // 最近的时刻：3 字节，6 毫秒步进
{
    public TimeSpan interval  => TimeSpan.FromDays(1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
enum Gear { P, R, N, D }                              // 4 个值：一个 2 位编码
class UnitAttribute : Attribute { public UnitAttribute(string symbol) { } }   // 你自己的元数据

class Sample
{
    SecondsADay                          taken;       // 3 字节，而不是 DateTime 的 6 字节
    [Unit("degC"), MinMax(-40, 125)] short coolant;   // 166 个值：1 字节，以 value + 40 发送
    [MinMax(0, 100)]                 byte  fuel_pct;  // 101 个值：一个 7 位字段
    Gear                                   gear;      // 2 位
    bool                                   ignition;  // 1 位
    [X(1_000)]                       int   accel;     // 围绕 0 的 ZigZag:±127 以内，一个长度位 + 1 字节
    [V(30_000, 0)]                   int   lease;     // 通常接近 30 000：以 30 000 - value 发送
    ushort?                                dtc;       // 缺失时：一个空值位，别无其他
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![你声明你所知道的，生成器选择位数。遥测 Sample 的八个字段分在三列中。三列分别是声明、声明对值的说明，以及线上的开销。最近约 28 小时的 TimeSpanDef 窗口花 3 字节。MinMax(-40, 125) 的温度花 1 字节，以 value + 40 发送。MinMax(0, 100) 的百分比花 7 位。四个值的枚举花 2 位。bool 花 1 位。这些位字段打包在一起，向上取整到整字节。X(1_000) varint 的值通常很小，可正可负。在 ±127 以内，它花一个长度位和一个字节。V(30_000, 0) varint 的值通常接近其上限。接近 30 000 时，它花一个长度位和一个字节；远离 30 000 时，它花两个字节。长度位放进位字段的字节中。一个缺失的可为空 ushort 花一个空值位。下方一条彩带显示三层：你的代码看到的 exTernal 值、生成的对象中的 inTernal 编码，以及线上的 ioT 位与字节。标注说明两个事实。自定义 Unit 特性和取值范围在所有语言中都成为常量，从不上线传输。MANUAL 中完整示例的 Reading pack 在其 pack id 之后是 14 字节。](docs/img/readme-airtime-bits.zh-CN.svg)


- **范围。** `[MinMax]` 存储 `value - min`。因此只有跨度决定宽度。跨度小于 128 时，它是一个位字段，与该 pack 的其他位字段
  共享字节。跨度不超过 255 时，它占一个字节。更大的跨度恰好占它需要的字节数。这个数也可以是 3、5、6 或 7。
- **分布。** `[A]`、`[V]` 和 `[X]` 说明值聚集在哪里：靠近下界、上界或中心。生成器减去那个点，因此线上走的是一个较小的数。
  AdHoc 的 varint 不带符号：一个小的负变化永远不会花 10 字节。
- **时间和小 pack。** `DateTime` 是 6 字节。`TimeSpanDef` 只为最近时刻的窗口付费，`DateTimeDef` 只为声明的范围付费。字段
  能装进 64 位的 pack 是一个 Value Pack：一个整数，没有对象（TypeScript：至多 53 位）。
- **没有名字，没有标签。** pack 就是它的 id 和按位置排列的字段。MANUAL 中完整示例的 `Reading` pack 在其 pack id 之后是
  14 字节。它有一个传感器 id、一个带范围的温度、一个报警位、一个压力 varint、一个可选序号、一个标签和两个样本。
- **单位作为常量。** `[Unit("degC")]` 在所有语言中都成为该字段的常量，从不上线传输。有了这个常量和生成的 `MIN` / `MAX`，
  TypeScript 仪表盘不需要抄来的数字就能设定表盘的尺寸。

**为什么可行。** 生成器为所有主机和所有语言生成相同的位布局。因此固件和仪表盘在偏移和缩放上总是一致。你只写一次领域知识，
它就成为编码。AdHocAgent 检查它，并拒绝：

- 只有一个值的范围，
- 一个字段上的两个范围特性，
- 跨度能装进一个字节的 varint。

**限制。** 声明的范围是硬限制：你无法发送范围外的值。字段顺序是线上格式的一部分。`TimeSpanDef` 只用于最近的时刻。如果
`double` 的 `[MinMax]` 能装进 `float`，这个字段就变成 `float`。

→ MANUAL：[值如何变成字节](MANUAL.zh-CN.md#how-values-become-bytes) ·
[用 MinMax 收窄](MANUAL.zh-CN.md#narrowing-a-primitive-field-with-minmax) ·
[varint 特性](MANUAL.zh-CN.md#the-varint-attributes-a-v-and-x) ·
[TimeSpanDef](MANUAL.zh-CN.md#timespandef-a-recent-moment) · [Value Pack](MANUAL.zh-CN.md#value-packs) ·
[pack 在线上的布局](MANUAL.zh-CN.md#the-layout-of-a-pack-on-the-wire) ·
[范围常量](MANUAL.zh-CN.md#range-constants-in-the-generated-code) · [自定义特性](MANUAL.zh-CN.md#custom-attributes)

</details>

<a id="r14-protocol-enforced-workflows-no-command-out-of-order"></a>
### R14. 协议强制执行的工作流：命令不会乱序

*场景：只有布防后才移动的机械臂、AGV 或起重机 · 设备控制、支付后台和部署的操作员控制台 · 任何危险命令必须按顺序执行的地方。*

**问题。** 只有经过明确的布防步骤，才允许运动。未布防时到达的点动（Jog），机器人必须拒绝。控制台什么都不发送时，机器人必须
停下（死人开关）。这条链路上绝不能打开第二个运动会话。

**手工搭建。** 两侧各一台状态机，靠代码评审保持一致。每个处理器里的守卫。心跳定时器。锁表。

**AdHoc。** 对话是描述中的一台状态机。状态上的特性设定它的时序：

```csharp
interface Control : Connects<Console, Robot>
{
    interface Motion : Actor
    {
        int Actor.MaxActiveInstances => 1;                  // 每条链路一个运动会话

        [L____________<Arming, Console.Arm>]                 // 只有 Arm 能离开 Safe
        struct Safe { }

        [Deadline(3)]                                        // 机器人在 3 秒内应答
        [____________R<Armed, Robot.ArmedAck>]
        [____________R<End, Robot.Refused>]
        struct Arming { }

        [Idle(1)]                                            // 死人开关租约：由 Robot 持有
        [l____________<(Console.Jog, Console.Heartbeat)>]
        [____________r<Robot.Pose>]
        [L____________<End, Console.Disarm>]
        struct Armed { }
    }

    (L____________, Robot.Status) status(Console.StatusQuery q);   // 工作流旁边的一次性读取
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![Console 与 Robot 之间 Control 的 Motion 状态机。Console 主导 Safe，Safe 在 Console.Arm 时进入 Arming。Robot 主导 Arming，Deadline(3) 限制 Arming。Arming 在 Robot.ArmedAck 时进入 Armed，或在 Robot.Refused 时结束。Console 主导 Armed。收到来自 Console 的 Jog 和 Heartbeat 以及来自 Robot 的 Pose 时，Armed 保持不变；在 Console.Disarm 时，Armed 结束。Robot 持有 Armed 的 Idle(1) 租约。左下：Console 生成的发送器，状态允许的每个 pack 有一个发送方法。Safe 中有 Arm，Arming 中没有，Armed 中有 Jog、Heartbeat 和 Disarm。一张虚线卡片表明 Safe 没有 Jog 的方法。中下：如果在 Safe 中发送 Jog，它在发出前被拒绝，报告为 DISCARDED_BYSTATE。对端打开第二个 Motion 会中止连接。本地第二次 Acquire 返回 null。epoch 丢弃来自前一个状态的迟到 pack。右下：Robot 在 Armed 中的时间线。Jog 和 Heartbeat 的节拍到来，然后是一秒静默。然后 OnDeadline 触发，你的代码执行安全停车，而连接保持打开。只有收到的 pack 才计数。](docs/img/readme-guarded-workflow.zh-CN.svg)


- **两台主机运行同一台状态机。** 每个状态有一个生成的发送器。它只为这台主机在该状态下可以发送的 pack 提供发送方法。在控制台上，
  `Safe` 的发送器有 `Arm` 的发送方法，没有 `Jog` 的。
- **每个状态守卫自己的 pack。** 如果你的代码仍然发送 `Jog`，生成的代码在它发出前拒绝它（`DISCARDED_BYSTATE`）。到达的意外
  id 进入接收方的错误处理器。只有主导一个状态的一方，才能把它推进到下一个状态。4 位 epoch 丢弃迟到的 pack。
- **每个实例的定时器。** `[Deadline(3)]` 限制一个实例在 `Arming` 中停留的时间。`[Idle(1)]` 在机器人一侧生效，因为机器人不
  主导 `Armed`。如果一秒内没有 `Jog` 或 `Heartbeat` 到来，`OnDeadline` 触发，你的代码在那里停住各轴。连接保持打开。
- **每条链路一个会话，只是一个数字。** 设了 `MaxActiveInstances => 1`，本地第二次 `Acquire` 返回 `null`。如果对端多打开一个
  实例，主机把对端视为恶意，并中止连接。这个限制按连接计算。对于跨多个控制台的规则，把你的代码写进 `Check limit` 注入点。

**为什么可行。** 工作流是描述中一份经过评审的制品，两侧都强制执行它。两个副本在同一个 pack 上推进，不需要同步消息。一个
定时器的开销是每个实例一个字段（`[Idle]` 时两个），没有定时器对象。流程的变更就是协议的变更。`.cs~` 影响报告精确列出
这次变更波及的主机。

**限制。**

- 定时器以秒计。`[Idle]` 在不主导该状态的一侧生效，所以要决定哪一侧主导。
- 同一连接上的 Actor 彼此独立。对于“只在登录之后”这样的规则，在连接自身的 Actor 中建一条链。你也可以把规则写进
  `Check limit` 注入点。
- 协议层是对经过认证的硬件安全链的补充，不能替代它。

→ MANUAL：[状态](MANUAL.zh-CN.md#states-the-phases-of-a-conversation) ·
[主导状态的一方](MANUAL.zh-CN.md#the-side-that-leads-a-state) ·
[生成器为 Actor 和状态产出什么](MANUAL.zh-CN.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline 和 Idle](MANUAL.zh-CN.md#per-instance-timers-deadline-and-idle) ·
[打开实例及其上限](MANUAL.zh-CN.md#opening-an-actor-instance-and-its-limit) ·
[你的代码住在 Actor 里](MANUAL.zh-CN.md#your-code-lives-in-the-actor) ·
[一台真实的状态机](MANUAL.zh-CN.md#a-real-state-machine-adhocs-communication-connection)

</details>

<a id="r15-ingest-straight-into-your-own-data-structures"></a>
### R15. 直接摄取到你自己的数据结构中

*场景：有自己的行、列和日志的存储引擎、指标存储和代理 · 往环形缓冲区里填数据的测试台 · 内存很小、却要为数百条连接搬运摄像头
片段和崩溃转储的网关。*

**问题。** 网络层把每条消息解析成一个对象。然后你的代码把这个对象复制到它真正使用的结构里。每条消息有两份副本，你还必须让
两个模型保持一致。大载荷在内存中整个构建，小盒子的内存不够用。

**手工搭建。** 消息类和映射器，分块方案（“第 17 块，共 312 块”），每次部署都要调优的“最大消息大小”。

**AdHoc。** 把主机标记为抽象：在它的语言标记后加 `-`（`--` 还会去掉相等性和哈希方法）。然后每个 pack 都变成你自己的对象
之上的接口：

```csharp
/// <see cref='InJAVA'/>--                       // 抽象：你的代码持有数据
struct Engine : Host { }

class Block
{
    ulong                        sequence;
    [D(4096)] short[]            samples;        // 恰好 4096 个样本：线上没有长度
    [D(64), MinMax(0, 7)] byte[] channel_state;  // 8 个值：每项 3 位，位打包
}

class Capture                                    // 开放式：开始时长度未知
{
    ulong                    sequence;
    [S(500_000_000)] Stream  raw;                // 两侧都有上限
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![两行。上方，暗淡：要避免的模式。套接字缓冲区经过解析器进入堆上的消息对象（第 1 份副本）。然后经过映射器进入你的结构（第 2 份副本）。旁边是一条和整个消息一样大的内存条。下方：一个抽象主机。一个 Block 流过 1 KB 的接收缓冲区。一次填充装着 sequence 和样本的窗口 1，虚线表示的下一次填充带来窗口 2。生成的解析器调用你的赋值方法，因此数据直接进入你的环形缓冲区和你的列。一个被划掉的生成的 Block 对象表明这个对象从不创建。右侧：Capture.raw，一个 Stream，画成带长度前缀的块，以零长度结尾。它流入你的文件数据汇。它的长度在开始时未知，两侧都检查它的大小上限。底部条带：每条连接一个 1 KB 发送缓冲区、一个 1 KB 接收缓冲区和一小块解析器状态，可用于任意大小的 pack。数据汇满了就停止套接字读取。因此未读的数据等在网络里。64 个 3 位状态占 24 字节，而不是 64 字节。](docs/img/readme-ingest-direct.zh-CN.svg)


- **逐字段进入你的对象。** 解析器解码接收缓冲区时调用你的赋值方法。序列化器填充发送缓冲区时调用你的读取方法。没有生成的
  对象，也没有复制。生成的 `_Allocator` 为每个收到的 pack 提供一个工厂。这个工厂选择你的对象。
- **数组以接收缓冲区窗口的形式到来。** 一字节元素就是缓冲区本身，`samples` 按整个元素到来，3 位状态按八个一组的整组到来。
  你的代码把每个窗口直接复制进它的环形缓冲区、列或文件。
- **开放式数据是一个 Stream。** `Capture.raw` 在长度未知时就开始。运行时把你的数据源读进发送缓冲区的空闲部分，并把到达的
  数据写进你的数据汇。
- **内存是每条连接两个缓冲区**和一小块解析器状态，可用于任意大小的 pack。C# 的默认缓冲区是 1024 字节，1-8 KB 是常见值。
  数据汇满了就停止套接字读取：未读的数据等在网络里，而不是在内存里。

**为什么可行。** 你只有一个模型，没有任何东西被转换两次。同一个 pack 可以在引擎上是抽象的，在新客户端上是具体的，线上字节
相同。要估算内存，你只需计算“连接数 × 两个缓冲区”。没有缓冲区需要最大消息那么大，你也不用写分块代码。而且，文件里或
数据库列里的 pack 与线上的字节相同。

**限制。** 处理器和流数据源运行在连接的循环上。数据源必须快速回答 `Read`。把繁重的工作交给另一个线程。为每个抽象的接收 pack
指派工厂，并且要在该类型的第一个 pack 到达之前完成。默认工厂会抛出异常。

→ MANUAL：[抽象：你的代码持有数据](MANUAL.zh-CN.md#abstract---your-code-holds-the-data) ·
[选择 + 还是 -](MANUAL.zh-CN.md#choosing--or---generated-objects-or-your-own-structures) ·
[每个方向一个缓冲区](MANUAL.zh-CN.md#the-runtime-model-one-buffer-per-direction) ·
[序列化路径上的内存](MANUAL.zh-CN.md#memory-on-the-serialization-path) ·
[数组](MANUAL.zh-CN.md#arrays-constant-fixed-and-dynamic-length) ·
[数据源、数据汇和流的结束](MANUAL.zh-CN.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[通道的大小上限](MANUAL.zh-CN.md#the-size-cap-of-a-conduit---sn)

</details>

<a id="r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port"></a>
### R16. 同一端口上的内部集群协议与服务器网格

*场景：向其他代理复制数据的代理 · 互传状态（gossip）的集群节点 · 使用多个节点的聊天与游戏服务器。*

**问题。** 同一程序的各个节点必须互相通信。对端协议要写两份：一份给拨号的节点，一份给接受连接的节点。它跑在第二个端口上。
同一套接字的两端各自开启对话，这些对话的 ID 会冲突。

**手工搭建。** 人为设定的“主/副本”角色。第二个监听器，带自己的防火墙规则和证书。

**AdHoc。** 连接同一类型的两台主机，并把客户端和对端放在同一个端口后面：

```csharp
/// <see cref='InJAVA'/>
struct Node : Host
{
    public class Append { long offset; [D(+4096)] string record; }
    public class Ack    { long offset; }
}

[ReceiveTimeout(30)]                                       // 已不在的对端在 30 秒内被发现；空闲的链路保持存活
interface InterNode : Connects<Node, Node>                // 两个不同的 Node 进程，而非节点与自身
{
    [l____________<Node.Append>]                           // 发起拨号的节点做复制
    [____________r<Node.Ack>]                              // 接受连接的节点做确认
    struct Replicating { }
}

interface ClientNode : Connects<Client, Node> { /* 客户端协议 */ }
interface NodePort   : Multiplex<(ClientNode, InterNode)> { }   // Client 的字节 -> ClientNode，Node 的字节 -> InterNode
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![三个进程 A、B 和 C 构成一个三角形。每个进程都是主机 Node 的同一个生成模块。InterNode 套接字连接每一对进程。每个套接字上，拨号的一端标记为 L（dialed），接受的一端标记为 R（accepted）。A 拨了 B，C 拨了 A 和 B。因此 A 在一个套接字上是 Left，在另一个套接字上是 Right。在 A-B 套接字上，Append 从 A 流向 B，Ack 反向流回。Actor 实例的 ID 空间被分成 A 的一半和 B 的一半。这在套接字连接时发生一次，不给每个 pack 增加任何内容。在 A 的外侧，它唯一的端口 NodePort 读取第一个字节。一个 TypeScript Client 带着 Client 的字节到来，进入 ClientNode。另一个 Node 带着 Node 的字节到来，进入 InterNode。在 C 处，来自客户端的 RoomEvent 扇出到 C 本地的房间组。你的代码通过 InterNode 把它转发给 A 和 B，它们有自己的房间组。](docs/img/readme-cluster-mesh.zh-CN.svg)


- **一个模块用于两端。** 生成器生成一台主机的代码。这些代码收发 `InterNode` 的所有 pack。拨号的节点是左侧，接受连接的节点
  是右侧。因此状态、RPC 角色和头部方向保持它们的含义。
- **没有 ID 冲突。** 同一个套接字两端开启的对话永不冲突。这不给每个 pack 增加任何内容。
- **一个端口。** 这个端口上的套接字以一个字节开头，即拨号主机的 mux id。`Client` 的字节选中 `ClientNode`，`Node` 的字节选中
  `InterNode`。每个套接字只付一次，永不按 pack 付费。
- **活性与并行工作。** 链路不需要你的代码发心跳。在空闲的链路上，生成的 `Pulse_` 确保对端能听到这条链路。连接上的
  `[ReceiveTimeout]` 只在对端已不在时到期。群集 Actor（`MaxActiveInstances => N`）在每条对端链路上同时承载最多 N 个传输，
  每个传输有自己的 `[Deadline]`。

**为什么可行。** 你只写一次对端协议，生成器只生成一次。角色取自拨号的一方。客户端和对端共享一个监听器和一个证书，各自有自己
的类型化连接。聊天节点把房间事件扇出给本地成员（[R18](#r18-chat-and-collaboration-rooms-presence-turn-taking)）。然后它
通过 `InterNode` 把事件转发给其他节点。

**限制。** 不要再造一种只扮演调用方的主机类型：同一程序的两个生成模块使用相同的类名。分组只在一个进程内，因此你的代码必须
在节点之间转发。如果节点只能经由中继相互到达，就使用同样形态的虚拟连接：`VirtuallyConnects<Node, Node, Relay>`。

→ MANUAL：[连接同一类型的两台主机](MANUAL.zh-CN.md#connecting-two-hosts-of-one-type) ·
[被多路复用套接字的首字节](MANUAL.zh-CN.md#the-first-byte-of-a-multiplexed-socket) ·
[连接超时](MANUAL.zh-CN.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[并发模式](MANUAL.zh-CN.md#concurrency-modes) · [分组 Actor](MANUAL.zh-CN.md#actors-of-many-connections-grouped)

</details>

<a id="r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing"></a>
### R17. 按元数据路由、对载荷无感知的中间层：审计与追踪

*场景：审计轨迹与证据存储 · 追踪 · 每个租户的路由与归档 · 任何按元数据归档消息、并必须让消息与发出时完全一致的层。*

**问题。** 每条消息都必须带着 trace id 和租户进入审计日志。审计服务解析每条消息以找出租户，再为存储重新序列化它。因此存下的
字节与发出的字节不同。

**手工搭建。** 一个文本信封，审计器为每条消息解析它。复制进每种消息类型的追踪上下文。每次 schema 变更后都要重新构建的审计器。

**AdHoc。** 三种能力一起工作：

- 承载元数据的 pack 头部，
- 让审计器把载荷保留为原始字节的 trim，
- 紧凑的 `DateTimeDef`。

每一部分都是 MANUAL 中的一个模式。本方案把它们组合在一起。

```csharp
class Seconds50Years : DateTimeDef                         // 2000-2050 年间的任意一秒，占 4 字节
{
    public DateTime min       => new(2000, 1, 1);
    public DateTime max       => new(2050, 1, 1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
interface FromService : IfSendingFrom<Service, ServiceToAuditor> { }
interface FromAuditor : IfSendingFrom<Auditor, AuditorToInvestigator> { }

public class AuditRecord { Seconds50Years at; [ToStream<FromService>]   public Payment payment; }   // 审计器保留字节
public class Evidence    {                    [FromStream<FromAuditor>] public Payment payment; }   // 重放，恢复类型

interface ServiceToAuditor : Connects<Service, Auditor>
{
    class AuditMeta : HeaderFor<AuditRecord>                // 元数据，先于载荷读取
    {
        public ulong        trace_id;
        public uint         tenant;
        [MinMax(0, 7)] byte severity;                       // 3 位
    }

    [l____________<AuditRecord>]
    struct Start { }
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![线路上的一个 AuditRecord，画成一条条带。最前面是 pack id。然后是按位打包的 AuditMeta 头部：trace_id 64 位、tenant 32 位、severity 3 位，共 99 位，占 13 字节。然后是 4 字节时间戳和一个空值位字节。最后是 payment，画成阴影的不透明字节，按带长度前缀的块排列，以零长度结尾。头部之后的一条虚线标出 OnReceiving 运行的位置，在载荷被解析之前。下方是三台主机。Service 持有一张类型化的 Payment 卡片，并发送 AuditRecord。Auditor 没有 Payment 类型，也没有解析器。它让你的代码按 tenant 选择一个存放架，并把未改动的阴影字节放上去。同样的字节作为 Evidence（FromStream）传向 Investigator。它生成的解析器把这些字节变回一张类型化的 Payment 卡片。一个括号连接两张卡片：同样的字节，同样的 Payment，逐字节相同的证据。](docs/img/readme-audit-headers.zh-CN.svg)


- **元数据在 pack 之外。** 头部字段在连接上。`send` 在连接参数之前接收它们的值。因此 pack 不携带追踪字段，同一个 pack
  对象可以带着不同的元数据发出。
- **先读取。** 线路上依次是 pack id、头部位（64 + 32 + 3 = 99 位，向上取整为 13 字节），然后是载荷。审计器的
  `OnReceiving` 钩子在载荷被解析之前运行。你的代码在那里读取租户和 trace id。
- **作为字节保留。** 轮到 payment 时，你的代码返回一个数据汇：该租户的文件或数据行。字节到达时，运行时把它们写进数据汇。
  块成帧标记结束，无需解析。
- **作为字节重放。** 对于 `Evidence`，审计器提供存下的字节，调查器从中构建一个类型化的 `Payment`。这个 `Payment` 与服务
  发出的完全一致。

**为什么可行。** 每个被审计的 pack 都携带追踪和租户信息，pack 类型不变。头部位恰好只花它们的位宽。审计层不知道 schema，
并原样保存字节：任何新的编码都无法改动证据。它生成的代码里没有 `Payment` 类型。因此 `Payment` 可以增加新字段，你不必修改
或重新构建审计器。已经存下的字节保持旧布局。

**限制。**

- 头部字段是一个定长的基元类型值。它不能是可为空类型。允许使用 `[MinMax]`。头部字段的名称在所有头部中必须唯一。
- 收到的头部对象是接收缓冲区上的视图。复制你需要的值。
- 在把 `AuditRecord.payment` 带来的每一段链路上，审计器都必须按原始字节接收它（每台主机、每个方向只有一种线路形式）。
- 存下的字节只能用写入时的布局解码。在归档必须保持可读期间，不要修改 `Payment`。

→ MANUAL：[pack 头部](MANUAL.zh-CN.md#pack-headers-headerfor) ·
[生成器为头部生成什么](MANUAL.zh-CN.md#what-the-generator-produces-for-headers) ·
[线上的头部](MANUAL.zh-CN.md#headers-on-the-wire) · [头部字段规则](MANUAL.zh-CN.md#rules-for-header-fields-and-names) ·
[三种 trim](MANUAL.zh-CN.md#the-three-trims-and-who-holds-what) · [存储与重放](MANUAL.zh-CN.md#store-and-replay-with-trims) ·
[每个主机与方向一种线路形式](MANUAL.zh-CN.md#one-wire-form-per-host-and-direction) ·
[DateTimeDef](MANUAL.zh-CN.md#datetimedef-a-moment-within-a-declared-range) · [trim 的陷阱](MANUAL.zh-CN.md#trim-pitfalls)

</details>

<a id="r18-chat-and-collaboration-rooms-presence-turn-taking"></a>
### R18. 聊天与协作：房间、在线状态、轮流操作

*场景：聊天室与客服台 · 带评审步骤的协作编辑器 · 多人游戏大厅 · 任何让人们加入共享空间并轮流操作的应用。*

**问题。** 应用需要房间、在线状态、正在输入指示和来自双方的编辑。然后它需要一个谁都不能编辑的评审步骤。断开之后，用户仍以
幽灵身份在线。重连时，消息丢失或重复。

**手工搭建。** 带断开清理的成员集合、在线状态清扫器、确认与去重，以及每个处理器里的“是否在评审中？”检查。

**AdHoc。** 房间是带租约的分组 Actor。轮流操作是一台状态机。消息走保证送达段：

```csharp
[Resumable(10 * 60)]                                       // 掉线成员挂起 10 分钟，而不是移除
interface Talk : Connects<Member, Hub>
{
    // 登录（连接自身的状态，其处理器调用 identify 或 reclaim）从略
    [Idle(60)]                                             // 在线状态：沉默 60 秒的成员被放行
    [Grouped]                                              // Hub 把所有连接的成员聚入房间
    interface Room : Actor
    {
        int Actor.MaxActiveInstances => 8;                 // 每个成员最多开 8 个房间

        [L____________<Inside, Member.Join>]
        struct Start { }

        [l____________<(Member.Say, Member.Typing, Member.Here)>]   // 成员的 pack 续租
        [____________r<(Hub.Said, Hub.Presence)>]                   // Hub 的推送不续租
        [L____________<End, Member.Leave>]
        struct Inside { }
    }

    interface Edit : Actor                                 // 轮流操作
    {
        int Actor.MaxActiveInstances => 5;

        [_____lr_____<(TextInsert, TextDelete, CursorMove)>]   // 双方都编辑
        [L____________<Reviewing, Member.FinalizeDoc>]         // 只有成员能定稿
        struct Editing { }

        [____________R<Editing, (Hub.Approved, Hub.NeedsChanges)>]   // 只有 Hub 能裁决
        struct Reviewing { }
    }

    interface FromMember : Resumable<Member, Member.Say> { }       // 消息只到达一次且按序；Typing 不记入日志
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![左侧是 Hub。Connection.Groups 列出房间 #general 和 #design。每个房间是一条成员实例链，由 prev 和 next 相连，链头是分组自己的锁。#general 链头的一个 Said 扇出为每个成员一份排队的副本。发送只是把 pack 放进队列，所以慢的成员不会决定其他成员的速度。成员 M3 的实例离开两个房间，指向一条注释。注释说明，实例结束时会自行离开房间。它通过状态机里的 Leave 结束，或者在 60 秒没有 Say、Typing 或 Here 之后通过 Idle(60) 结束。它的会话结束时，它也会结束，这发生在套接字丢失后的挂起等待之后。注释还写着：Release，无幽灵，无清扫器。右侧：Edit 状态机。成员主导 Editing。收到双方发来的 TextInsert、TextDelete 和 CursorMove 时，Editing 保持不变；在 FinalizeDoc 时，它进入 Reviewing。Hub 主导 Reviewing，Reviewing 在 Approved 或 NeedsChanges 时返回。Reviewing 中一个被划掉的 TextInsert 在发出前就被拒绝，结果为 DISCARDED_BYSTATE。底部条带：Say 是一条保证送达段，即使套接字丢失，也只送达一次，并按顺序到达。Typing 不进入日志。使用 Resumable(10 * 60) 时，如果已识别成员的套接字断开，这个成员被挂起，并保留它的房间。](docs/img/readme-chat-rooms.zh-CN.svg)


- **跨连接的房间。** `Join` 处理器把实例放进它所在房间的分组（O(1)，不分配内存）。`Connection.Groups` 列出所有房间。遍历
  一个房间时，为每个成员把一份 `Said` 放进队列。发送只是把 pack 放进队列，所以慢的成员不会决定其他成员的速度。
- **在线状态是租约。** `[Idle(60)]` 在 Hub 一侧生效，因为成员主导 `Inside`。只有成员的 pack 才续租。因此 Hub 的推送永远
  不会让一个已消失的成员继续存活。
- **没有幽灵。** 实例结束时自行离开它的分组：在 `Leave` 之后、`[Idle]` 之后，或者它的连接关闭时。如果已识别成员的套接字
  断开，这个成员被挂起，并保留它的房间。如果它在 10 分钟内没有回来，它就结束，并离开所有房间。
- **轮流被强制执行。** 在 `Reviewing` 中，生成的代码在 `TextInsert` 发出前就拒绝它（`DISCARDED_BYSTATE`）。登录识别成员
  之后，每个 `Say` 只到达一次，并按顺序到达，跨越丢失的套接字也是如此。正在输入指示不进入日志。

**为什么可行。** 成员关系和在线状态是生命周期中的事实，运行时本来就知道。你不需要 Actor 旁边的成员表，不需要清扫器，也不需要
断开时的清理。评审规则写在描述里，双方都强制执行它们。你为每个 pack 选择可靠性。

**限制。** 分组只在一个进程内。如果聊天使用多个节点，它必须在节点之间转发
（[R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port)）。一次迁移总是属于一侧：`_____lr_____`
只给双方停留 pack。`SwapHosts` 只复制连接自身的状态，不复制它的命名 Actor。如果机器人扮演成员的角色，机器人要在自己的连接
里声明 `Room` 和 `Edit`。

→ MANUAL：[完整状态机示例](MANUAL.zh-CN.md#worked-state-machine-examples) ·
[分组 Actor](MANUAL.zh-CN.md#actors-of-many-connections-grouped) ·
[Deadline 和 Idle](MANUAL.zh-CN.md#per-instance-timers-deadline-and-idle) ·
[Actor 实例如何结束](MANUAL.zh-CN.md#how-an-actor-instance-ends) ·
[在连接丢失后保留会话](MANUAL.zh-CN.md#keeping-a-session-across-a-lost-connection) ·
[声明保证送达段](MANUAL.zh-CN.md#declaring-a-guaranteed-leg) ·
[组合连接与 SwapHosts](MANUAL.zh-CN.md#composing-connections-and-swaphosts)

</details>

<a id="r19-live-video-and-audio-that-stop-for-an-urgent-command"></a>
### R19. 为紧急命令让路的实时视频与音频

*场景：向操作员传输视频的无人机和机器人 · 对讲机与野外摄像机 · 任何与命令和告警共用一条链路的无尽媒体流。*

**问题。** 无人机通过一条链路向操作员传输视频。同一条链路必须在告警发生的那一刻送出无人机的告警（电量低、有障碍）。它还必须
立即送出操作员的命令（降落、返航）。无尽的流会堵住它后面的所有数据。因此团队为控制再开一条通道，并让两条通道保持同步。

**手工搭建。** 一个把视频切成块的成帧层，一个把控制消息插进块之间的优先级方案，以及另一侧的重组装。或者一个单独的控制套接字，
带自己的重连逻辑。

**AdHoc。** 数据流是一串 `Stream` 段。你的数据源告诉一个段结束时，这个段就结束：

```csharp
/// <see cref="InCS"/>
struct Drone : Host
{
    [S(64_000_000)] public class VideoSegment : Stream { }  // 无尽数据流的一段，最多 64 MB

    public class Alert                                       // 紧急：在两段之间发出
    {
        byte code;
        [MinMax(0, 100)] byte battery;
    }
}

/// <see cref="InTS"/>
struct Operator : Host
{
    public class Command { [MinMax(-100, 100)] sbyte pitch; [MinMax(-100, 100)] sbyte roll; }
    public class Land { }                                    // 紧急命令
}

interface Link : Connects<Operator, Drone>
{
    [l____________<(Operator.Command, Operator.Land)>]
    [____________r<(Drone.VideoSegment, Drone.Alert)>]
    struct Flying { }
}
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![一条连接的时间线，时间从左向右，左边是 Drone（C#），右边是 Operator（TypeScript）。上方泳道，从 Drone 到 Operator，一次一个 pack：VideoSegment pack 画成一串串块单元。每一串以零终止符收尾。在第二段期间，send(Alert) 把 Alert 放进队列。下一次 Read 返回 0，于是这个段以橙色终止符提前结束。大约一个套接字缓冲区之后，橙色的 Alert 发出。然后一个新的 VideoSegment 接续数据流。下方泳道，从 Operator 到 Drone，走自己的循环：另一方向的段还在传输时，Command pack 和一条紧急的橙色 Land 穿过。注释：段是带 [S(64_000_000)] 的命名 Stream pack。它分块，长度在开始时未知，可以在任意字节结束。数据流没有终点：段接着段。切点在解码器能继续的地方（一帧或一组帧）。无论飞行多久，每条连接的内存始终是两个套接字缓冲区。](docs/img/readme-media-pause.zh-CN.svg)


- **无尽数据流，大小受限的分段。** `VideoSegment` 是命名的 `Stream` pack。它分块，长度在开始时未知，每段最多 64 MB。整个
  飞行过程中，段接着段。每一段都经过同一个套接字缓冲区，没有任何一段整体留在内存里。
- **在任意字节停止。** 数据源告诉 `Stream` 结束时，它就结束。下一次 `Read` 返回 0，运行时写入两字节终止符，接收方保留该段的
  所有字节。发送器一次写一个 pack。因此排在段后面的 pack（`Alert`）紧接着发出，只隔大约一个套接字缓冲区的字节。下一个
  `VideoSegment` 接续数据流。
- **命令永不等视频。** 接收与发送运行在各自的循环上。`Land` 从操作员到无人机，走另一方向，所以它永远不会排在段后面的队列里。
- **接收方得到完整的条目。** 每一段都流进你的一个数据汇（解码器、录像器），并以普通的流结束收尾。每个 `Alert` 都作为类型化的
  pack 在两段之间到达，顺序与无人机发送的顺序相同。

**为什么可行。** 视频、告警与命令共享一条连接、一个会话和一台状态机。你不需要第二个套接字，不需要优先级层，也不需要重组装
代码。无论飞行多久，这条连接只持有两个套接字缓冲区。

**限制。**

- 段不会暂停后以同一个 pack 继续。它结束，数据流在下一段中继续。因此要在解码器能重新开始的地方切段：在一帧或一组帧处。
- 数据源不得等待编码器。一个等待的 `Read` 会让整个发送方向停住。没有数据就绪时，结束这个段。
- 为告警和命令提供保证送达，而不是为视频。发送方把每个保证送达的 pack 复制进它的日志。

→ MANUAL：[为紧急 pack 暂停无尽的流](MANUAL.zh-CN.md#pausing-an-endless-stream-for-urgent-packs) ·
[Stream 成帧](MANUAL.zh-CN.md#stream-framing---chunked-and-interruptible) ·
[运行时的通道](MANUAL.zh-CN.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[具名通道 pack](MANUAL.zh-CN.md#named-conduit-packs) ·
[线程：接收循环与发送循环](MANUAL.zh-CN.md#threads-the-receive-loop-and-the-transmit-loop)

</details>

<a id="r20-one-pack-many-recipients-no-copies"></a>
### R20. 一个 pack，多个接收者，零复制

*场景：发给每个订阅者的事件 · 发给某型号每台设备的设置 · 发给每个玩家的游戏 tick · 任何由你的主机生成一次、发给许多对端的消息。*

**问题。** 同一条消息要发给数百个对端。你可以把它序列化一次成字节数组，再把这个数组复制进每个套接字，但这要为每个接收者
付出内存。你可以手工为每个接收者序列化，但这会重复工作和代码。

**手工搭建。** 一个预先编码、带引用计数的缓冲区，或者每个对端一份副本。

**AdHoc。** 创建一个 pack 对象，并在每条连接上发送它：

```java
Tick tick = new Tick();                                    // 一个对象，只填一次
for( Watch w = WATCHERS.head; w != null; w = w.next )      // 一个 [Grouped] Actor 汇集所有连接的订阅者
    Watch.State.Live.ONE.transmitter.send( tick, w.connection, w );
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![你的代码把一个 Tick 对象填充一次，然后在每条订阅者连接上发送它。四条连接各自只在发送队列的一个槽里持有对这一个对象的引用。黄色虚线指回这个对象。每条连接的发送器用自己的游标把对象写进自己的发送缓冲区。每个游标的位置不同。字节继续发往 Viewer 1 到 Viewer 4。对象从不被复制。注释：send 把一个引用放进队列，此时还不序列化任何内容。在每条连接都到达 OnSerialized 之前，不要修改对象。Value Pack 是一个数字，所以每个队列槽得到自己的副本。](docs/img/readme-fanout-one-object.zh-CN.svg)


- **按引用入队。** `send` 把 pack 的引用放进每条连接的队列，然后返回。这时什么都不序列化，也不复制。
- **读 N 次，从不复制。** 套接字有空间时，它的发送器用自己的游标，把 pack 从对象直接写进自己的发送缓冲区。一个对象服务所有
  连接，不管有多少条。
- **慢对端不拖慢其他对端。** 每条连接按自己的速度清空自己的队列。遍历订阅者只是把 pack 放进队列。

**为什么可行。** 每个接收者的内存开销是一个队列槽，而不是消息的一份副本。代码就是一个 `send` 循环。

**限制。**

- 最后一条连接写完对象之前，对象是共享的。在每条连接都到达该 pack 的 `OnSerialized` 事件之前，不要修改或再次使用这个对象。
  为每个事件创建一个新对象。
- getter 读取数据库游标的 pack 只能读一次，无法共享。带 `Stream` 字段的 pack 也是如此。
- Value Pack 是一个数字：每个队列得到它自己的副本，这不花任何成本。

→ MANUAL：[类型化 pack 的扇出](MANUAL.zh-CN.md#fan-out-of-a-typed-pack-one-object-many-queues) ·
[发送：传输层拉取字节](MANUAL.zh-CN.md#sending-the-transport-pulls-the-bytes) ·
[多连接的 Actor：Grouped](MANUAL.zh-CN.md#actors-of-many-connections-grouped)

</details>

<a id="r21-receive-store-and-broadcast-in-one-pass"></a>
### R21. 一次完成接收、存储与广播

*场景：记录事件并实时展示的监控后端 · 行情数据中心 · 存储并投递消息的聊天服务器 · 任何保存收到的内容并转发的中继主机。*

**问题。** 主机从数据源接收事件。它把每个事件写入数据库，并推送给实时订阅者。简单的实现把事件解码成对象，再把值复制进数据库
命令。然后它再次编码对象，每个订阅者一次。

**手工搭建。** 一个解码器、一个到数据库的映射层、一个编码器，以及一个自带内存管理的扇出队列。

**AdHoc。** 运行时在解码传入 pack 的同时捕获它的字节。订阅者得到的就是这一份捕获。在这个示例中，一个行情数据中心存储交易所的
成交，并转发给交易者（C#）：

```csharp
_Allocator.DEFAULT.new_Exchange_Trade = receiver =>
{
    Feed.ONE.PrepareBroadcastIfAnySubscriber(receiver, Trade.__id_);   // 只在有人订阅时才捕获
    return pool.Acquire();                                             // 一个抽象 pack：它的 setter 填充数据库命令
};

// pack 到达之后
try     { insert.ExecuteNonQuery(); }                     // 值已在命令的参数里
catch( Exception e ) { Console.WriteLine(e.Message); }
finally { Feed.ONE.Broadcast(conn.receiver); }            // 一份捕获，排入每个订阅者的队列
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![一个 Source 通过保证送达段把 pack 发往 Hub 主机。解码器对接收缓冲区做一次遍历。它调用你的 setter，setter 把值直接放进数据库命令的参数。插入操作在 OnReceived 中执行。解码器还把它读到的字节捕获一次，存入一个来自池的 BytesCopy.InMemory。这份捕获保存 pack 主体，有三个引用。插入之后，Broadcast(receiver) 把这一份捕获放进每个订阅者的队列。每个订阅者的发送器用自己的游标把它复制给订阅者 1、2 和 3。订阅者 4 的队列已满，所以订阅者 4 错过这个事件，但仍保持订阅，没有人等待。如果没有订阅者，就没有捕获。pack 永不再次编码。下方的时间线显示各个步骤：pack 到达，解码并捕获，OnReceived 插入，Broadcast，每个订阅者发送。最后一个订阅者把捕获归还到池中。先存储，再转发。](docs/img/readme-store-broadcast.zh-CN.svg)


- **只遍历字节一次。** 这个 pack [没有实现](#packs-without-implementation-straight-into-your-own-structures)。解码器调用的
  setter 直接写入数据库命令的参数。解码器还把它读到的接收缓冲区的每一部分复制进捕获。没有对象，没有映射层，也没有第二次解码。
- **永不再次编码。** `Broadcast` 把捕获的字节交给每个订阅者的队列。每个发送器用自己的游标，把它们复制进自己的发送缓冲区。
- **无人监听时不花任何成本。** 如果没有订阅者，运行时不做捕获。
- **慢订阅者错过事件，没有人等待。** 广播永不阻塞。如果订阅者的队列已满，这个订阅者得不到该事件，但仍保持订阅。数据源和其他
  订阅者继续运行。把*进入*主机的那一段设为保证送达段。这样存储就不会错过任何内容。

**为什么可行。** 主机只解码一次存入存储，再也不编码。每个订阅者的成本是向套接字缓冲区复制一次字节。

**限制。**

- 订阅者只在 pack 完整到达、主机存储它之后才得到它：先存储，再转发。
- 捕获把 pack 的整个主体保存在一个来自池的数组里，直到最慢的订阅者发送完它。
- 订阅者的连接必须承载同一个 pack（允许有它自己的头部）。
- 在 `finally` 中调用 `Broadcast`：它也会清空捕获槽。
- 带 `Stream` 字段或变换链的 pack 不会被捕获。要扇出 Value Pack，使用循环发送。

→ MANUAL：[广播已接收的 pack](MANUAL.zh-CN.md#broadcast-of-a-received-pack-the-bytes-captured-once) ·
[一个 pack 到多条连接](MANUAL.zh-CN.md#one-pack-to-many-connections) ·
[实现修饰符](MANUAL.zh-CN.md#implementation-modifiers-who-holds-the-data) ·
[声明保证送达段](MANUAL.zh-CN.md#declaring-a-guaranteed-leg)

</details>

<a id="r22-serial-links-that-recover-after-a-damaged-byte"></a>
### R22. 在字节受损后恢复的串行链路

*场景：到控制器和传感器的 UART 与 RS-485 链路 · 无线电调制解调器 · 任何自身没有成帧的字节流。*

**问题。** 串行线路投递的是字节，不是消息。线路上的干扰改变一个字节，或者缓冲区溢出丢掉一个字节。这时没有标记的协议就失去
位置：故障之后的所有数据都是垃圾，直到有人重置链路。

**手工搭建。** 一个起始字节和字节填充、一个 CRC，以及一台用于重新同步的状态机。一个在消息的 CRC 到达之前绝不能处理该消息的
解码器。

**AdHoc。** 运行时的两个类位于生成的连接和端口之间：

```csharp
var rx = new AdHoc.Connection.Receiver.Framing(connection.receiver);        // 在生成的接收器之前
var tx = new AdHoc.Connection.Transmitter.Framing(connection.transmitter);  // 在生成的发送器之后

int n = port.Read(inBuffer, 0, inBuffer.Length);  if (0 < n) rx.Write(inBuffer, 0, n);
int m = tx.Read(outBuffer, 0, outBuffer.Length);  if (0 < m) port.Write(outBuffer, 0, m);
```

<details>
<summary>如何运行、为什么可行、限制</summary>

![一条在字节受损后恢复的串行线路。上方：每个 pack 一帧。帧以标记 FF 开头，然后是 COBS 块。每个块以一个编码 c 开头。这些块承载 pack id、与任何连接上一样的字段，以及 4 字节的 CRC-32C。标记之后不出现字节 0xFF。一帧比它的 pack 最多长 6 个字节，另外每 254 个字节最多再加 3 个字节。中部：线路上依次是 Status、Command、Status 和 Alarm 帧，每帧以 FF 开头。一道闪电击坏 Command 的一个字节：CRC_ERROR，丢弃。接收方跳到下一个 FF，因此下一个 Status 完整到达：CRC 正常，被分发。下方：接收路径经过 UART 字节、Receiver.Framing、生成的接收器、CRC 闸门和 OnReceived。COBS 编码在原地移除，字节到来时逐个字段解码。处理器只在 CRC 匹配时运行。发送路径经过 send(pack)、生成的发送器、Transmitter.Framing 和 UART 字节。帧标记、COBS 编码和 CRC 在同一个缓冲区中原地写入。除 TypeScript 外的所有运行时都有它。描述、Actor 和 pack 与 TCP 上的相同。](docs/img/readme-serial-framing.zh-CN.svg)


- **每个 pack 一帧。** 一帧有标记 `0xFF`、pack 的字节和一个 4 字节的 CRC-32C。COBS 编码从帧的字节中去掉每个 `0xFF`。一帧
  比它的 pack 最多长 6 个字节，另外每 254 个字节最多再加 3 个字节。
- **边到达边解码，完整才分发。** 运行时在 pack 的字节到来时逐个字段解码它。但它的 `OnReceived` 处理器只在 CRC 匹配之后才运行。
  损坏的 pack 永远到不了你的代码。
- **在下一个标记处恢复。** 一个受损的帧只损失它自己的 pack。接收方丢弃这一帧，跳到下一个 `0xFF`，照常接收下一个 pack。
  错误（`CRC_ERROR`、`BYTES_DISTORTION`）进入一个你可以替换的处理器。
- **其他一切不变。** 描述、Actor、状态和 pack 与主机在 TCP 上使用的相同。只有线路上的字节不同。成帧在原地工作，就在同一批
  缓冲区里。

**为什么可行。** 串行链路得到与 TCP 链路相同的协议、相同的生成代码和相同的状态机。成帧、CRC 和重新同步只是几行接线，而不是
一个项目。

**限制。** TypeScript 中没有：TypeScript 主机运行在由 TCP 或 WebSocket 承载字节的地方。CRC 发现损坏，但不修复它。如果丢弃的
pack 不在保证送达段上，它就丢失了。每个 pack 都为它的帧付费：一个标记、四个 CRC 字节和 COBS 编码。

→ MANUAL：[串行链路与快速恢复：Framing](MANUAL.zh-CN.md#serial-links-and-fast-recovery-framing) ·
[运行时的连接](MANUAL.zh-CN.md#the-connection-at-runtime) ·
[声明保证送达段](MANUAL.zh-CN.md#declaring-a-guaranteed-leg)

</details>

<a id="r23-roles-and-rights-who-may-use-what-on-one-host"></a>
### R23. 角色与权限：同一主机上谁可以使用什么

*场景：员工控制台 · 管理工具 · 同一客户端应用的免费与付费层级 · 任何在连接打开期间权限会变化的地方。*

**问题。** 查看者、编辑者和管理员使用同一个控制台。连接的状态说明 pack *何时*可以发送，但不说明*谁*可以发送它。

**手工搭建。** 一张权限表，每个处理器里一次查找。发送方的一处检查，它与接收方的检查变得不一致。一个扩展你的库、又需要多一个
角色的库。

**AdHoc。** 角色是描述中的一个枚举。你把权限写在 pack 所在之处。其余部分由生成器生成：

```csharp
[Role] enum Staff
{
    [Can<@Catalog>]                 Viewer,
    [Can<(SetPrice, Catalog.Item)>] Editor  = Viewer,           // 高于 Viewer
    [Can<Finance>]                  Auditor = Viewer - Editor,  // 永不与 Editor 同时授予
                                    Admin   = Editor + Auditor,
                                    Writers = Editor | Admin,   // 一个命名集合
}

[Role(Staff.Admin)] (L____________, Done) wipe(Wipe req);       // 只有 Admin 可以调用的 RPC 方法
```

```csharp
connection.roles_Staff = Desk.Staff.Editor;   // 在登录之后；在此之前，受规则约束的一切都会被拒绝
```

<details>
<summary>如何运行、为什么可行、限制</summary>

- **权限来自两侧。** 角色上的 `[Can<…>]` 接受任意 Pack Set 表达式：一个 pack、一个作用域、一个标签过滤器，或用来收回权限的
  `X<…>`。`[Role(…)]` 放在 pack、Pack Set、Actor 或 RPC 方法上。一个角色拥有比它低的角色的所有权限。
- **检查得早，几乎不花成本。** 收到的 pack 在读出 id 之后立即被检查，在它被解析或分配之前。要发送的 pack 在进入队列之前被检查。
  在 Actor 中，检查发生在 Actor 处理任何东西之前。每次检查都是与一个常量做一次 AND。没有任何规则提到的 pack 不做检查。
- **每次拒绝都会报告。** 它进入传输层的故障处理器（在 C 中带着 pack、它的 id 和角色）。如果收到的 pack 违背角色，连接立即
  重置。如果一次发送违背角色，这次发送不会发生，`send` 返回 false。线路不变：权限从不发送。
- **AdHocAgent 为你写出矩阵。** 在编号表中 pack 的下方，AdHocAgent 写出谁可以使用什么：`●` 授予，`↑` 按等级，`✎` 被修改器
  更改，`A ⨯ B` 永不同时授予。
- **是默认，不是固定规则。** 每项检查都是主机注入点中的一个生成块。你可以加一个条件或改变反应，智能合并会保留你的修改。
- **库仍然是库。** 扩展另一个描述的描述可以增加角色、授予和收回权限，并替换 pack 的规则。为此它使用 `[Modify<Staff>] enum`
  和 `[Role(…)] class M : Modify<Pack>`。最上层获胜。如果两个同级描述编辑同一项权限，运行停止。

**为什么可行。** 你只声明一次权限，就在 pack 旁边。两端在所有语言中以相同方式检查它们，代价是一次 AND。

**限制。** 一个角色族最多 64 个角色。角色不是认证：你的登录仍然必须确定对端是谁。被拒绝的 pack 的代码仍在主机中。如果客户端
完全不能有这些代码，就把客户端做成另一台主机（[R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages)）。检查
看的是 pack id，不是它的字段。把针对内容的规则放进处理器。

→ MANUAL：[角色与权限](MANUAL.zh-CN.md#roles-and-rights) · [Pack Set](MANUAL.zh-CN.md#pack-sets) ·
[注入点](MANUAL.zh-CN.md#injection-points) · [复用描述](MANUAL.zh-CN.md#reusing-descriptions)

</details>

<a id="r24-one-server-reached-through-cloudflare-and-directly"></a>
### R24. 一台服务器，经由 Cloudflare 和直连两条路到达

**问题。** 你希望浏览器经过 CDN，以使用它的 TLS、它的地址和它的防护。你希望自己的主机和手机直连：CDN 多一跳，而到它的线路
可能很差。通常这意味着两个端口、两套配置，以及前面的一个 TLS 代理。

**手工搭建。** nginx 为直连这条路终结 TLS。在 nginx 后面，应用不带 TLS 监听。第二个监听器接收来自 CDN 的数据。在路上每个
终结 TLS 的地方，数据都是明文。

**AdHoc。** 一个端口。对每条连接，它的来源地址决定是否使用 TLS。在两条路上，Noise 都在内层运行：

```java
final Chain tls = new Chain( ).tlsServer( certificateChainPem, keyPem );
server.chooseChain = address -> cloudflare( address ) ? null : tls; // Cloudflare 已自己终结 TLS；其余所有人得到我们的
                                                                    // 连接的 [Noise] 在两条路上都在内层运行
```

```java
client.connect( URI.create( "wss://cf.example.com/" ), 5000, onConnected );          // 经由 Cloudflare
client.connect( URI.create( "wss://direct.example.com:8443/" ), 5000, onConnected ); // 直连
```

<details>
<summary>如何运行及其限制</summary>

**运行时。** 服务器在读取任何字节之前选择链。不带 TLS 的连接不为 TLS 付出任何代价。不使用 TLS 的主机不加载加密库。
Cloudflare 搬运加密的字节，不持有任何密钥。`[Resumable]` 会话在下一个套接字所走的路上继续，经由 Cloudflare 或直连。所有语言
都一样。

**限制。**

- 服务器在连接时只做一次选择。TLS 1.3 不能在连接中途关闭。
- Cloudflare 名单上的地址只说明这条连接经过了 Cloudflare。这些地址服务于 Cloudflare 的所有客户。因此在那里保护你的是 Noise，
  不是名单。
- 服务器看到的是 Cloudflare 的地址，不是访客的地址。
- 地址名单由你负责：你自己维护它。
- 只有 WebSocket 能经过 Cloudflare。

→ MANUAL：[经由 Cloudflare 与直连](MANUAL.zh-CN.md#through-cloudflare-and-directly) · [选择配置](MANUAL.zh-CN.md#choosing-a-configuration)

</details>

<a id="capabilities"></a>
## 功能

每项功能都是描述中的几条声明，或是生成的代码所运行的运行时的一个属性。每张卡片说明这项功能给你什么，并给出了解更多信息的链接：

- 上文中展示这项功能的章节；
- 使用它的[现成方案](#ready-solutions)；
- 完整解释它的 [MANUAL.md](MANUAL.zh-CN.md) 章节。

![各项功能作用的位置。图是一架梯子，横档依次为：管线、项目、主机、连接、Actor-状态-分支、pack、字段、线路字节、运行时。编号的功能标签放在它们作用的横档旁。管线：1 一份描述，18 影响报告，20 AdHocAgent，21 部署，22 AdHoc Observer。项目：16 标识，19 复用，5 组合 pack 与 Pack Set。主机：6 主机，17 演进，15 多路复用。连接：8 会话与 UDP，14 虚拟连接，12 变换链。Actor-状态-分支：7 对话。pack：3 数据，13 trim。字段：4 设计的字节，11 流。线路字节：10 串行链路（每个 pack 一帧和一个 CRC，也在连接上）。旁边一条注释说，以上每条声明最终都落到这里：一个 pack id，然后是按位置识别的字段。运行时，每个连接两个缓冲区：2 运行时引擎，9 扇出与广播（一个 pack，多个连接）。颜色把标签分成几组：描述与生成，数据与字节，对话与传输，运行时。](docs/img/readme-capability-map.zh-CN.svg)

| # | 功能 | 它给你什么 |
|:--|:--|:--|
| 1 | [一份描述](#one-description-the-whole-system-in-c) | 整个系统用 C# 写成；每台主机的代码，各用其语言 |
| 2 | [运行时引擎](#the-runtime-engine-bytes-pulled-through-two-buffers) | 每个连接两个固定缓冲区；字节由套接字拉取；一个方向内无锁 |
| 3 | [数据](#data-packs-types-constants-your-own-metadata) | 面向真实数据的类型，各带声明的最大值；从不发送的常量与元数据 |
| 4 | [设计出来的字节](#designed-bytes-encodings-that-follow-your-declarations) | 范围、分布和枚举变成最少的位；一个小 pack 变成一个整数 |
| 5 | [组合 pack 与 Pack Set](#composing-packs-and-pack-sets-define-once-select-by-rule) | 一个字段定义一次，随处使用；一套选择语言应对每条规则 |
| 6 | [主机](#hosts-generated-objects-or-your-own-structures) | 生成的对象或你自己的结构，按主机、语言、pack 和字段选择 |
| 7 | [对话](#conversations-connections-actors-states-rpc) | 两端同一个状态机；一行写出 RPC；一个套接字上多段对话 |
| 8 | [会话、保证送达、UDP](#sessions-that-outlive-sockets-guaranteed-delivery-udp) | 会话比套接字活得久；选定的 pack 恰好送达一次且按序；带保证的 UDP |
| 9 | [扇出与广播](#fan-out-and-broadcast-one-pack-many-connections) | 一个 pack 发往多个连接，无需按对端复制；已接收的 pack 无需再次编码即可转发 |
| 10 | [串行链路](#serial-links-framing-that-recovers-after-a-damaged-byte) | UART、RS-485 和无线链路：每个 pack 一帧，一个 CRC，在下一个标记处恢复 |
| 11 | [流](#streams-any-size-through-fixed-buffers) | 任意大小、甚至无尽的负载，穿过同样两个缓冲区 |
| 12 | [变换链](#transform-chains-compression-and-encryption-as-attributes) | 压缩与加密即特性：作用于字段、pack、连接或端到端 |
| 13 | [trim](#trims-stores-that-keep-bytes-they-never-parse) | 保存并重放它们从不解析的字节的存储 |
| 14 | [虚拟连接与中继](#virtual-connections-and-relays-middle-tiers-that-cannot-read) | 主机如同直连般对话，穿过无法读取的中继 |
| 15 | [多路复用](#multiplexing-one-port-many-peers-many-generations) | 多种对端和多代共用一个端口，每个套接字一个字节 |
| 16 | [标识](#identity-numbers-instead-of-field-tags) | 自由重命名和移动：实体按编号识别，不按名字 |
| 17 | [演进](#evolution-a-new-generation-is-a-new-host) | 新一代就是新主机；旧的一代保持冻结 |
| 18 | [影响报告](#impact-report-which-hosts-an-edit-reaches) | 一次编辑波及哪些主机，在生成任何东西之前就知道 |
| 19 | [复用](#reuse-extend-import-modify) | 在另一份描述之上构建，而不 fork 它 |
| 20 | [AdHocAgent](#adhocagent-one-command-line-tool-for-every-task) | 一个命令行工具：本地检查、生成、流水线 |
| 21 | [部署](#deployment-routes-smart-merge-backups) | 生成的文件按路由进入你的项目；你的代码保留；一切都有备份 |
| 22 | [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | 描述即实时的、可点击的图 |
| 23 | [角色与权限](#roles-and-rights-who-may-use-a-pack-an-actor-an-rpc) | 谁可以使用一个 pack、一个 Actor、一个 RPC：每个 pack 一次 AND，两端都检查 |
| 24 | [网络配置](#network-configurations-every-way-in-chosen-per-connection) | TCP、WebSocket、UDP、TLS、四种 Noise 模式、Multiplex：每种语言相同，按连接选择 |

<a id="one-description-the-whole-system-in-c"></a>
### 一份描述：用 C# 描述整个系统

一份 C# 描述承载数据、程序及其语言、对话以及传输规则。描述是一个文件，或彼此扩展的多个文件。

每个 C# 构造对应一个 AdHoc 实体：

- 命名空间顶层的 `interface` 是项目；
- `struct Server : Host` 是一个程序；
- `class` 是一个 pack；
- `interface Link : Connects<Client, Server>` 是一个连接；
- 带分支特性的空 `struct` 是一个状态。

你输入时，IDE 就在检查这个文件。AdHocAgent 在上传任何东西之前检查每一条 AdHoc 规则。生成器为每个主机和语言返回一个文件夹。文件夹包含：

- `gen/`，每次生成时整体替换；
- `lib/`，运行时库；
- `LICENSE-GRANT.md`。

![整个对话用一个模型描述。你的 C# 协议描述包含四张卡片：数据（pack、字段、类型和限制）、参与者（主机和语言、连接）、行为（Actor、RPC、状态和分支）、传输规则（会话、流、隧道、共享端口）。AdHocAgent 和云端生成器把它变成生成的协议代码：Java 的 Device、C# 的 Backend 和 TypeScript 的 Browser。你的应用程序再添加认证、业务逻辑和路由。](docs/img/tldr-overview.zh-CN.svg)

→ 上文：[AdHoc 的结构](#how-adhoc-is-organized) · MANUAL：[描述是被编译的 C#](MANUAL.zh-CN.md#a-description-is-compiled-c) ·
[从 C# 构造到 AdHoc 实体](MANUAL.zh-CN.md#from-c-constructs-to-adhoc-entities) ·
[一份描述中的多个项目](MANUAL.zh-CN.md#several-projects-in-one-description) ·
[AdHoc 为每个主机生成什么](MANUAL.zh-CN.md#what-adhoc-generates-for-each-host)

<a id="the-runtime-engine-bytes-pulled-through-two-buffers"></a>
### 运行时引擎：字节被拉动着穿过两个缓冲区

每个连接有一个发送缓冲区和一个接收缓冲区。缓冲区的大小由你的代码选定。C# 中默认大小是 1024 字节。最小大小是 256 字节。每个 pack 都分批经过这些缓冲区：

- `send` 只是把 pack 放进队列。pack 没有进入队列时，它返回 `false`：一定要检查，并把成批涌现的 pack 作为一个 pack 发送
  （[运行时](#the-runtime-generated-code-on-two-buffers-per-connection)）。
- 套接字能接收字节时就拉取字节。
- 无法接收更多字节的数据汇会停止从套接字读取。因此，未读的数据等在网络里，而不是内存里。

每个方向一次处理一个事件。因此，同一侧的处理器不需要锁。但阻塞的处理器会让它所在方向的所有工作停下。

传输层有 TCP、WebSocket 和 UDP。除 TypeScript 外，每个运行时都支持 UDP。在 Dart 中，UDP 仅限 `dart:io`。

**小型机器。** 运行时库把网络部分与序列化核心分开。微控制器上的 C、C++ 或 Rust 主机只取用核心：在 Cortex-M4 上
约 53 到 92 KB 代码。你的代码通过 `External` 接口把连接放到它自己的 UART、无线电或网络协议栈上。pack、Actor 及其状态，
以及角色与权限，无需改动就能运行。只需要序列化的主机把 pack 写入字节数组，再把它读回来，不需要连接。

![上方：一条分泳道的时间线。泳道是你的代码、发送队列、发送器、一个 1024 字节的发送缓冲区和套接字。调用 send(A) 和 send(B) 立即返回，只是把 pack 放进队列。每当套接字有空间，发送器就再次填充同一个缓冲区。第 1 次填充停在 A 的某个字段中间。第 2 次填充写完 A 并开始 B。第 3 次填充写完 B。每次填充作为一个块发出：pack A 从未作为一个完整的字节数组存在过。下方：一个连接的接收循环和发送循环。每个循环一次处理一个 pack 或超时，并处理到底。两个循环共同触碰的状态是唯一需要协调的地方。满了的数据汇会暂停套接字读取。](docs/img/readme-pull-and-loops.zh-CN.svg)

→ 上文：[运行时](#the-runtime-generated-code-on-two-buffers-per-connection) ·
[就地读取，恒定内存](#read-in-place-constant-memory) ·
MANUAL：[运行时模型](MANUAL.zh-CN.md#the-runtime-model-one-buffer-per-direction) ·
[套接字缓冲区大小](MANUAL.zh-CN.md#the-socket-buffer-size) · [线程](MANUAL.zh-CN.md#threads-the-receive-loop-and-the-transmit-loop)

<a id="data-packs-types-constants-your-own-metadata"></a>
### 数据：pack、类型、常量、你自己的元数据

![一个字段在线上的开销。十六张卡片，每张展示一种值、它的声明和它的开销。一个 bool：1 位。一个 MinMax(-40, 125) 的 short：1 字节。一个缺席的 uint?：1 位。一个三值枚举：2 位。一个 string：一个 varint 计数，加上每个 UTF-16 码元 1 到 3 字节，按声明最多 64 个码元。D(32) Binary[]：恰好 32 字节，无长度。一个最多 100 个 pack 的列表：1 字节长度加各项。一个最多 16 项的集合（或映射）：一个计数加各项。一个嵌套 pack：就地放置，无 id。多个备选项中的一个：每个未设置的项占 1 位。一个空事件 pack：只有它的 id。DateTime：6 字节。一个 2000-2050 年、精度一秒的 DateTimeDef：4 字节。一个最多 30 000 步、每步 19 ms 的 Duration：2 字节。一个 Stream：经恒定内存分块传输，上限在两端强制执行。一个常量和一个自定义特性：0 字节，编译进每个主机。橙色徽标标注声明的最大值。](docs/img/readme-type-palette.zh-CN.svg)

```csharp
enum Payment { Card, Cash, Voucher }                          // 以 2 位编码传输

class RetentionAttribute : Attribute { public RetentionAttribute(int days) { } }   // 你自己的元数据

struct Limits { public const byte MAX_ITEMS = 100; }          // 常量集：编译进去，从不发送

class Item { uint sku; ushort qty; }                          // 用作字段类型的 pack

[Retention(30)]                                               // 变成 Purchase 的常量 Retention = 30
class Purchase
{
    [D(Limits.MAX_ITEMS)] Item[,,] items;                     // 最多 100 项的列表
    Payment                        payment;
    [D(+64)] string                note;                      // 最多 64 个字符
    [D(32)] Binary[]               signature;                 // 恰好 32 个原始字节：线上无长度
    [D(+16)] Map<string, string>   tags;                      // 最多 16 个条目
    DateTime                       placed;                    // 6 字节
    ulong?                         voucher_id;                // 可选：缺席时占 1 位

    static string[] PAYMENT_TEXT = { "card", "cash", "voucher" };   // 编译进每个主机的查找表
}

class Shipped { }                                             // 分支发送的空 pack：一个事件，只有它的 id 在线上传输
```

数组方括号里的逗号不是排版。它们决定数组的形式，而 `[D(N)]` 对每种形式的含义不同。`+N` 限制字符串的字符数，或 `Set` 和 `Map` 的条目数：

| 声明 | 它容纳什么 | 线上的长度 |
|:--|:--|:--|
| `[D(32)] Binary[] hash;` | 恰好 32 项 | 从不发送 |
| `[D(16)] ushort[,] samples;` | 最多 16 项，长度在创建字段时选定 | 发送一次 |
| `[D(100)] Item[,,] items;` | 一个列表：每个值有自己的长度，最多 100 | 随每个值发送 |
| `[D(+64)] string note;` · `[D(+16)] Set<int> ids;` | 最多 64 个字符 · 最多 16 项 | 发送 |

字段类型有：

- 除 `decimal` 外的每个 C# 数值类型，以及 `bool` 和 `char`；
- 可选值；
- 字符串；
- 常量、固定或动态长度的数组；
- `Map` 和 `Set`；
- 多维数组；
- `Binary`；
- pack 和枚举；
- 命名别名（`TYPEDEF`）；
- 四种时间类型；
- `longJS` 和 `ulongJS`，用于 TypeScript `number` 能精确容纳的 64 位值。

每个字符串和每个集合都有最大值。如果它的 `[D(...)]` 没有设定别的值，最大值就是 255。常量和 `static` 表编译进每个主机，从不发送。你自己的特性类会变成它所标记的实体的常量。

→ MANUAL：[pack](MANUAL.zh-CN.md#packs) · [字段类型一览](MANUAL.zh-CN.md#the-field-types-at-a-glance) ·
[备选：恰好取其一](MANUAL.zh-CN.md#alternatives-exactly-one-of-several) · [时间类型](MANUAL.zh-CN.md#time-types) ·
[集合限制](MANUAL.zh-CN.md#collection-limits-_defaultmaxlengthof) · [常量与枚举](MANUAL.zh-CN.md#constants-and-enums) ·
[自定义特性](MANUAL.zh-CN.md#custom-attributes)

<a id="designed-bytes-encodings-that-follow-your-declarations"></a>
### 设计出来的字节：跟随你的声明的编码

字段的线上形式由它的声明决定，而不是由它的 C# 类型决定：

- `[MinMax]` 按范围的跨度决定宽度：
  - 跨度低于 128 时是位字段，与 pack 中其他小值共享；
  - 跨度不超过 255 时占一个字节；
  - 跨度更大时恰好占所需的字节数，包括 3、5、6 或 7 字节。
- `[A]`、`[V]` 和 `[X]` 构成围绕下限、上限或中心的 varint。
- 枚举以编码发送。
- 空值以一个空闲编码或一个位发送。
- 字段能装进 64 位的 pack 变成一个整数：Value Pack。

你的代码得到 `MIN`、`MAX` 和 `NULL` 常量。声明的范围是硬限制：你无法发送超出范围的值。

![一个基元字段，其取值跨度为 40 000 000 000 到 40 000 000 093，图中展示它的三层。在 exT，即你的代码看到的类型，字段是 8 字节的 long。在 inT（存储）和 ioT（线上），它是 0 到 93。从 exT 到 inT 的一步在你的代码触碰字段时运行，它只会让存储变小。从 inT 到 ioT 的一步在每次发送和接收时运行。](docs/img/value-layers-transform.zh-CN.svg)

<details>
<summary>更多图示</summary>

![枚举如何变成编码，分三行。连续枚举 MID，1001 到 1008，以值减 1001 发送，所以 1004 是 3 位的 011。稀疏枚举 LOW = -7、MID = 0、HIGH = 300 以索引 0、1 或 2 发送，占 2 位而不是 9 位。标志枚举 B4 = 16、B5 = 32、B6 = 64 以其掩码下移 4 位发送。例如，B4 或 B6 是 3 位的 101。斜线条显示不这样做时每个枚举要占的宽度：作为 int 占 32 位，作为距 -7 的偏移占 9 位，不下移占 7 位。生成的访问器双向转换，所以你的代码只看到声明的值。](docs/img/readme-enum-codes.zh-CN.svg)

![AdHoc 自身协议的 23 位 Progress Value Pack。六个 MinMax 字段按宽度从大到小放进一个 32 位载体的固定位槽。线上是 pack id 加 3 字节。三条泳道指向同样的字节：C# 中套在 uint 上的 struct、Java 中带 @Progress 注解的 int、TypeScript 中的 number。一个整数，没有对象。](docs/img/dev-07-value-pack-bits.zh-CN.svg)

</details>

→ 上文：[线上字节更少](#fewer-bytes-on-the-wire) · [几乎零成本的 pack](#packs-that-cost-almost-nothing) ·
方案：[R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
MANUAL：[值如何变成字节](MANUAL.zh-CN.md#how-values-become-bytes) ·
[varint 特性](MANUAL.zh-CN.md#the-varint-attributes-a-v-and-x) · [Value Pack](MANUAL.zh-CN.md#value-packs)

<a id="composing-packs-and-pack-sets-define-once-select-by-rule"></a>
### 组合 pack 与 Pack Set：定义一次，按规则选择

**组合**用 pack 构建 pack。一个字段只在一个地方声明，任意多个 pack 都可以携带它：

| 要做的事 | 写法 |
|:--|:--|
| 继承另一个 pack 的字段 | C# 继承 `class Order : Tracing`，或在基类列表中写 `_<(...)>` |
| 导入或丢弃单个字段 | 在 pack 的文档注释中写 `/// <see cref="Pack.field"/>+` 或 `-` |
| 把字段追加到一整族 pack | `class Stamp : FieldsInjectInto<...>` |
| 在 pack id 和载荷之间添加元数据 | `class Meta : HeaderFor<...>` |

**Pack Set** 按名称、作用域（`@`：嵌套的一切）、标签或注释选择 pack。它们使用一种表达式语言。每条规则都接受这种语言：分支、RPC、头部、注入器、保证送达、UDP 排除和主机配置。AdHocAgent 在读取描述时解析 Pack Set。运行时不留下任何 Pack Set。

![AdHocAgent 如何分四步组装一个 pack 的字段列表。1：原生字段 version 和 note。2：字段注入追加 stamp。3：文档注释里的 XML 指令添加 id。它们跳过第二个 version，因为第一个同名字段获胜。4：基类列表添加 trace_id。基类列表是 C# 基类，然后是 _<(A, B)> 的各项，以及执行移除的 X<C>。来自另一个项目的 Modify<Pack> 之后还能修改这个列表。最终列表按来源着色：version、note、stamp、id、trace_id。](docs/img/dev-08-field-composition.zh-CN.svg)

```csharp
class Tracing { ulong trace_id; }                             // 定义一次的字段……
class Order : Tracing { long id; public class Line { int sku; int qty; } }   // ……在这里继承

class Stamp : FieldsInjectInto<(Order, @Order)> { uint request_id; }         // 追加到 Order 及其内部的每个 pack

[SkipDoc(@"⛔")] interface ActiveOnly<SCOPE> { }              // 一个过滤模板：只写一次的策略
```

<details>
<summary>更多图示</summary>

![一种选择语言，七个使用方。左侧：Pack Set 表达式的组成部分。它们是一个 pack、一个带 @ 的作用域（表示嵌套的一切）、_<...> 和 X<...>、一个命名集合，以及一个过滤模板。过滤模板按完整路径匹配（KeepName、SkipName），或按注释和标签匹配（KeepDoc、SkipDoc）。这些部分以并集、交集和差集组合。中间：AdHocAgent 在读取描述时解析 ActiveOnly<(Order, @Order)>。结果是列表 Order、Order.Line、Order.Cancel。被标为 legacy 的 LineV1 被过滤掉。右侧：同一种表达式交给分支、RPC 方法、HeaderFor 和 FieldsInjectInto。它也交给 Resumable<HOST, PACKS>、UDP 排除列表和主机的实现分组。生成的代码只持有解析出来的列表。](docs/img/readme-packset-hub.zh-CN.svg)

</details>

→ 方案：[R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
[R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
MANUAL：[用 pack 构建 pack](MANUAL.zh-CN.md#building-packs-from-packs) · [pack 头部](MANUAL.zh-CN.md#pack-headers-headerfor) ·
[Pack Set](MANUAL.zh-CN.md#pack-sets) · [过滤模板](MANUAL.zh-CN.md#filter-templates-f)

<a id="hosts-generated-objects-or-your-own-structures"></a>
### 主机：生成的对象或你自己的结构

主机是一种程序类型。任意多个运行中的程序都可以是同一台主机的实例。对于主机处理的每个 pack，由你选择谁来持有数据：

- **具体实现**（`+`）：一个由你填充并发送的生成类。
- **抽象实现**（`-`）：一个由你自己的类型实现的接口。字节到达时，解析器逐字段调用 setter。写出时，序列化器调用 getter。没有生成的对象，也没有拷贝。

你可以按主机、语言、pack 或单个字段做这一选择。两种方式的字节完全相同：

![以 pack Frame 为矩阵展示谁持有数据，列为 Frame、timestamp、channel 和 samples。Java 中的 Broker 标记为 --，发送它：每个格子都是紫色，从 broker 自己的对象读取。C# 中的 Router 接收它：一个黄色的生成对象存储 Frame、timestamp 和 channel，但 samples 是紫色，到达时交给你的代码。TypeScript 中的 Dashboard 接收它：每个格子都是黄色，一个普通的生成对象。矩阵下方是一条 Frame 的线路字节条：pack id、8 字节的 timestamp、4 字节的 channel、空值位、samples。samples 是 3 字节长度加每项 4 字节。一个括号覆盖全部三行并指向它：每一行都是相同的字节。字段规则优先于 pack 规则，pack 规则优先于主机默认值。](docs/img/readme-impl-matrix.zh-CN.svg)

```csharp
/// <see cref='InJAVA'/>--          // broker：每个 pack 都是架在它自己对象上的接口
struct Broker : Host { }

/// <see cref='InTS'/>              // 一个新的仪表盘：普通的生成对象
struct Dashboard : Host { }
```

收到的抽象 pack 落在你的代码提供的对象里。在第一个这样的 pack 到达之前，在生成的 `_Allocator` 中指定它的工厂 `new_<Pack>`。默认的工厂会抛出异常。

Rust、C++、C 和 Swift 没有垃圾回收器。在这些语言中，`_Allocator` 还有 `free_<Pack>`。pack 用完时，它把那块位置收回。它可以释放这块位置、把它归还给一个 arena，或者留给下一个 pack。

<details>
<summary>更多图示</summary>

![具体实现（+），上排：接收缓冲区把字节交给生成的解析器，解析器填充一个生成的 pack 对象。你的代码读取这个对象。发送时，你的代码填充一个生成对象，序列化器把它拷入发送缓冲区。抽象实现（-），下排：字节到达时，解析器逐字段调用 setter，直接写入你自己的结构。序列化器在你的对象上逐字段调用 getter。两个方向都没有生成对象。线上字节在两种模式下相同。](docs/img/dev-10-impl-modes.zh-CN.svg)

</details>

→ 上文：[无实现的 pack](#packs-without-implementation-straight-into-your-own-structures) ·
方案：[R15](#r15-ingest-straight-into-your-own-data-structures) ·
MANUAL：[实现修饰符](MANUAL.zh-CN.md#implementation-modifiers-who-holds-the-data) ·
[选择 + 还是 -](MANUAL.zh-CN.md#choosing--or---generated-objects-or-your-own-structures)

<a id="conversations-connections-actors-states-rpc"></a>
### 对话：连接、Actor、状态、RPC

连接是两台主机之间带类型的通路。Actor 是连接上的一段对话，拥有自己的状态机。状态是一个空 `struct`。它的分支特性说明哪一侧可以发送哪些 pack，以及每个 pack 通向哪个状态。两台主机的代码由同一个状态机生成：

![Client 与 Server 之间的一条连接承载四段对话，各占一条泳道。Actor0 依 Login 和 Welcome 走 Start、Authorizing、Ready，带一个 Beat 循环。Notify 是一个函数组，Server 通过它在任意时刻推送 Note 和 Alert。RPC ping 依 Ping 和 Pong 走 Call、Reply、End。Job 是一个最多 8 对实例的群集（图中画出三对），每对有自己的 Deadline 时钟。下方是一条线路字节条，四段对话的 pack 交错其中，按 Actor 着色。说明文字：每个 pack 携带它的 Actor，带实例的 Actor 还携带其实例。没有对话等待另一个对话。](docs/img/readme-conversations.zh-CN.svg)

| 你声明 | 生成的代码在两台主机上做什么 |
|:--|:--|
| 状态上的分支 | 只发送和接受当前状态允许的 pack。处理器收到下一状态的发送器，因此只能用该状态允许的 pack 应答 |
| 单侧的迁移分支 | 该侧主导状态，也是唯一能移动它的一侧，因此两侧永远不会同时移动它。带实例的 Actor 的 pack 上有一个 4 位 epoch，用来丢弃来自前一状态的迟到 pack |
| 多个 Actor | 一个套接字上相互独立的对话：一个 Actor 传文件，另一个聊天 |
| 一个 RPC 方法 | 回复到达发问的代码。池热起来后，每次调用不分配任何 Actor 对象。没有方向标记时，任一侧都可调用，分处两个永不碰撞的 Actor |
| `MaxActiveInstances` | `1`、`N`、`UNLIMITED` 或组播 `+N`。到达上限时，`Acquire` 返回 `null`。如果对端多开一个实例，生成的代码会中止这个对端的连接 |
| `[Deadline]`、`[Idle]` | 结束一个卡住的实例，而连接和它的其他 Actor 继续运行。`[Idle]` 是一个只有收到对端 pack 才续期的租约 |
| `[Grouped]` | 把所有连接的实例放进组，你的代码遍历这些组把事件扇出。加入和离开都是 O(1)，实例结束时自行离开 |
| 连接上的 `[ReceiveTimeout]` | 链路上限：对端在套接字上最多可以沉默多久。`Pulse_` 让空闲的链路保持存活 |
| 状态上的 `[TransmitTimeout]`、`[ReceiveTimeout]` | 一个阶段对整条连接的上限，在进入状态时设置。`[ReceiveTimeout]` 限制等待对端下一个 pack 的时间。`[TransmitTimeout]` 限制等待对端取走已写出字节的时间 |

RPC 方法是连接体中的一行。返回元组中的标记指明发问的一侧。另一侧应答：

```csharp
(L____________, Pong)               ping(Ping req);                        // 左侧主机发问，右侧主机应答
(____________R, Status)             status(NoArg _);                       // 右侧主机发问；NoArg 是一个空 pack
(L____________, FileData, NotFound) FetchFile((FileName, FileId) query);   // 两个请求中恰好一个，两个回复中恰好一个
(Found, Nope)                       lookup(Query q);                       // 没有标记：任一侧都可发问；两个 Actor，lookupL 和 lookupR
```

<details>
<summary>更多图示</summary>

![每种 Actor 在每台主机上存在什么，Client 在左，Server 在右。Actor0：整条连接一对。函数组 Actor：每台主机一个共享静态对象 Notify.one，它服务每条连接。没有按对话的实例。RPC Actor：调用方有一个已注册的 ping 实例在 Reply 中等待，应答方有一个池化的未注册上下文。Ping 携带调用方的地址，Pong 回到该地址。有状态群集，MaxActiveInstances => 8：Job #1 到 #3 成对，每对有自己的地址。组播，+4：Room 成对，外加一个组地址，一次组播用一个 pack 到达它。](docs/img/dev-13-actor-kinds.zh-CN.svg)

![Upload Actor（Start、Sending、Review、End）在两台主机上运行。图中把它画成 Client 生命线与 Server 生命线之间的时序。1：Begin 把两个副本都移到 Sending，epoch 1。2：一个 Chunk 停留 pack，状态保持。3：主导 Sending 的 Server 发送 Done 并移到 Review，epoch 2。同时，一个盖着 epoch 1 的 Chunk 与 Done 交错而过。Server 在它到达时因过时丢弃这个 Chunk。4：在 Review 中，Client 的代码试图发送一个 Chunk。生成的代码在它发出前拒绝它，记为 DISCARDED_BYSTATE。页脚：只有主导侧移动状态，两端运行同一个生成的状态机。](docs/img/readme-state-guard.zh-CN.svg)

</details>

→ 上文：[双方都能发送](#both-sides-speak-many-conversations-at-once) ·
[有规则的对话](#a-conversation-with-rules-not-stateless-calls) ·
方案：[R7](#r7-live-dashboards-and-consoles-in-the-browser) · [R8](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
[R14](#r14-protocol-enforced-workflows-no-command-out-of-order) ·
MANUAL：[Actor、状态、分支](MANUAL.zh-CN.md#actors-states-branches) · [RPC 方法](MANUAL.zh-CN.md#rpc-methods) ·
[并发模式](MANUAL.zh-CN.md#concurrency-modes)

<a id="sessions-that-outlive-sockets-guaranteed-delivery-udp"></a>
### 比套接字长寿的会话、保证送达、UDP

**会话**是连接的活实例：它的 Actor、它们的状态，以及你的代码附加到它们上的一切。套接字只是承载会话。三个声明让会话不依赖套接字：

![一个会话悬在两个套接字之上。在套接字 1 上，Actor 处于 Working 状态，pack 1 到 5 已发送。套接字在 pack 4 和 5 在途时丢失。会话挂起等待，最长 [Resumable(seconds)]。在新的套接字 2 上，对端登录并调用 reclaim(session_id)。同一个 Actor 在同一状态继续。pack 4 和 5 从发送方的日志重放，然后才是 pack 6 和 7。页脚：在 TCP 上，你保证不能丢的 pack。在 UDP 上，每个 pack 都被保证，你排除可以丢的那些 pack。](docs/img/tldr-session.zh-CN.svg)

| 声明 | 它带来什么 |
|:--|:--|
| 连接或状态上的 `[Resumable(seconds)]` | 套接字丢失会**挂起**会话。及时回来并证明自己身份的对端可以继续这个会话：同样的 Actor 处于同样的状态 |
| 连接体中的 `Resumable<HOST, PACKS>` | `HOST` 在那里发送的 pack **恰好一次、按序**到达，跨越套接字丢失也是如此 |
| 连接上的 `[UDP(seconds)]` | 连接跑在 UDP 上，**每个** pack 在两个方向都保证送达。`[UDP<EXCLUDE_PACKS_SET>(seconds)]` 让你点名的 pack 不受保证 |

身份就是你自己的登录。认出对端的处理器调用 `reclaim` 或 `identify`。然后运行时重放丢失的内容。那三行 C# 代码见 [R4](#r4-a-client-that-never-loses-an-order-or-an-event)。

表达“我进行到哪了”的服务 pack 为项目自动生成。你不用声明它们。会话 id 不是秘密。在调用 `reclaim` 之前，先认证对端。

<details>
<summary>更多图示</summary>

![Resumable<Client, (Order, Cancel)> 的代价。在从 Client 到 Server 的线路上，保证送达的 pack Order 和 Cancel（标记 G）穿行于普通 pack 之间。一条标注写着：pack 内多 0 字节。Client 下方，日志在每个保证送达的 pack 发出时保留一份拷贝，先存内存，再存 4 MB 文件。上限是 resumable_megabytes（默认 100）。普通 pack 不进日志。从 Server 返回的方向，每 64 KiB 保证送达的 pack 对应一个服务 pack Confirm_（只有 pack id），它释放该台阶以下的日志。重连后，Continue_(position) 开始重放。](docs/img/readme-guarantee-cost.zh-CN.svg)

![UDP 上每个 pack 都被保证，画成从 Client 到 Server 的时序。数据报 41 携带 Input 101 和一个 Position。携带 Input 102 和一个 Position 的数据报 42 丢失。数据报 43 携带 Input 103。接收方从数据报编号看到缺口，请求从它的位置继续。发送方从它的日志重放 Input 102 和 103。丢失的 Position 在 Volatile 集合里：它从不进日志，不重放，由下一个替换。接收方的代码看到 Input 101、102、103 恰好一次、按序。一个字节条展示 9 字节的数据报头：标志、连接 id、序列、数据报编号。](docs/img/readme-udp-gap-replay.zh-CN.svg)

</details>

→ 上文：[会话与送达：扛得住套接字丢失](#sessions-and-delivery-that-survive-a-lost-socket) ·
方案：[R4](#r4-a-client-that-never-loses-an-order-or-an-event) · [R5](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
MANUAL：[会话、保证送达、UDP](MANUAL.zh-CN.md#sessions-guaranteed-delivery-udp) ·
[身份与认领](MANUAL.zh-CN.md#identity-and-reclaim) · [保证的代价](MANUAL.zh-CN.md#what-the-guarantee-costs)

<a id="fan-out-and-broadcast-one-pack-many-connections"></a>
### 扇出与广播：一个 pack，许多连接

要把同一个 pack 发给数百个对端，你不需要为每个对端做一份拷贝，也不需要第二次编码。`send` 把 pack 的引用放进每条连接的队列。每个发送器用自己的游标把 pack 从对象写出。

主机也可以转发它收到的内容。主机在解码传入 pack 的同时捕获它的字节（`Connection.Receiver.BytesCopy`）。然后，主机把这一次捕获交给每个订阅者（`Connection.Transmitter.Broadcaster`）。pack 只解码一次，永不再编码。

→ 方案：[R20](#r20-one-pack-many-recipients-no-copies) · [R21](#r21-receive-store-and-broadcast-in-one-pass) ·
MANUAL：[一个 pack 到多条连接](MANUAL.zh-CN.md#one-pack-to-many-connections)

<a id="serial-links-framing-that-recovers-after-a-damaged-byte"></a>
### 串行链路：受损字节后能恢复的成帧

`Connection.Receiver.Framing` 和 `Connection.Transmitter.Framing` 把每个 pack 包进一帧。一帧有标记 `0xFF`、pack 的字节和一个 4 字节的 CRC-32C。COBS 编码从帧的字节中去掉每个 `0xFF`。因此，UART、RS-485 总线或无线电调制解调器可以承载与 TCP 相同的协议。

只有 CRC 正确时，接收方才分发 pack。遇到受损字节后，接收方跳到下一个标记，故障只损失那一个 pack。C#、Java、Rust、Go、C++、C、Swift 和 Dart 的运行时都有 Framing。Python 主机使用其 C 部分的 Framing。TypeScript 没有 Framing，因为它工作在 TCP 和 WebSocket 之上。

→ 方案：[R22](#r22-serial-links-that-recover-after-a-damaged-byte) ·
MANUAL：[串行链路与快速恢复：Framing](MANUAL.zh-CN.md#serial-links-and-fast-recovery-framing)

<a id="streams-any-size-through-fixed-buffers"></a>
### 流：任意大小，穿过固定缓冲区

`Stream` 或 `File` 字段添加一条通道。运行时把你的数据源直接读入发送缓冲区。它把收到的字节直接写入你的数据汇。因此，一个 GB 与一个状态 pack 占用相同的两个缓冲区：

- `Stream` 不需要在开始前知道总长，可以永不结束。每个块花费 2 字节。
- `File` 先发送一个长度。
- `[S(N)]` 给两者设上限，在两端都执行。

仅从成帧就能看出分块流的结束。中继和 trim 建立在这一性质之上。通道不能放在集合里。如果数据源的 `Read` 在等待，它所在连接的发送循环也会一直等待。

![通道成帧的字节布局。Stream：2 字节小端长度，每个长度后面最多跟 65 534 个数据字节，以 0x0000 收尾或以 0xFFFF（ABORT）作废。总大小在开始前未知，流可以中断。File：开头一个 varint 总长，然后是恰好那么多字节，在第一个数据字节之前按 S(N) 校验。总长是必需的，文件不能中断。被 trim 的 pack 像 Stream 一样分块，但不能中断。被 trim 的字符串使用 File 布局，内容为 UTF-8 字节。](docs/img/dev-15-conduit-framing.zh-CN.svg)

<details>
<summary>更多图示</summary>

![任意大小的归档以恒定内存从磁盘搬到磁盘，正如 AdHocAgent 接收生成的代码时那样。发送端：每个文件按块从磁盘读出，条目接着条目。SrcZip flow 的 Zstd 阶段用其固定的暂存缓冲区压缩这些块，同时它们进入固定的发送缓冲区。它们以带长度前缀、以 0x0000 收尾的块上线路。接收端：固定的接收缓冲区、逆 Zstd，以及一个重复装配的 FileEntry（一个路径加一个 Stream）。Stream 的数据汇是一个 FileStream，它把每个条目写入磁盘。两侧之间有一张图表。每侧占用的内存（缓冲区和编解码器上下文）保持平坦，而归档大小无限制地增长。说明：FileEntry 是一个路径加上一个 [S(0x5_000_000)] Stream，每个条目最大 80 MiB，最多 65 535 个条目。上限在两端校验。](docs/img/readme-archive-stream.zh-CN.svg)

![AdHoc 流式传输的分层栈，从你的数据向下直到套接字。pack 字段：按主机、语言、pack 和字段选择具体或抽象实现。Stream 和 File 通道，上限由 S(N) 设定。变换链，包裹一个字段、一个 pack 或一条连接的序列化字节。trim，在某一深度为某一端点切断链。连接：Connects 上的链包裹一跳，带中继的 VirtuallyConnects 把一段对话端到端承载。最底层：每个方向一个可复用的套接字缓冲区，无论负载多大，大小都固定。](docs/img/dev-15-streaming-layers.zh-CN.svg)

</details>

→ 上文：[用流代替整个正文](#streams-instead-of-whole-bodies) ·
方案：[R10](#r10-files-media-and-ota-updates-of-any-size-resumable) · [R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command) ·
MANUAL：[流](MANUAL.zh-CN.md#streams) · [大小上限 `[S(N)]`](MANUAL.zh-CN.md#the-size-cap-of-a-conduit---sn) ·
[Binary、File 还是 Stream](MANUAL.zh-CN.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes)

<a id="transform-chains-compression-and-encryption-as-attributes"></a>
### 变换链：以特性形式存在的压缩与加密

链是一列字节到字节的阶段，写成特性，按数据流的顺序书写。`[Zstd, ChaCha20]` 先压缩，再加密。接收端按相反顺序运行逆阶段。目标保持它的类型。

你可以把链放在字段、pack、连接上，或在虚拟连接上端到端。你自己的阶段也可以放进链中。如果你在多处使用一条链，就给它命名一次，作为一个 **flow**：

```csharp
[Zstd(6), ChaCha20]
public class CipherAndFastCompress : StreamFlowAttribute { }   // flow：链的一个名字

class Orders {
    [CipherAndFastCompress] Order payload;   // 仍然是 Order：叶子 → Zstd(6) → ChaCha20 → 线路
}
```

如果存储的数据依赖某个 flow，这个 flow 就是一种格式。不要修改它：在它旁边声明一个新的 flow。默认情况下，AdHocAgent 会从不可能超过 1024 字节的 pack 上去掉 `[Zstd]`。`[ChaCha20]` 隐藏数据，但不认证数据。连接上的 `[Noise]` 给连接一个加密且带认证的传输层：一次 Noise 握手，然后对每条记录做 ChaCha20-Poly1305。

![一行特性 [Zstd(6), ChaCha20] Order secured; 的解读。Zstd(6) 是压缩，更靠近数据。ChaCha20 是加密算法，更靠近线路。发送行：类型化的 Order，序列化，经过 Zstd(6)，然后 ChaCha20，然后分块成帧，上线路。接收行，从右到左：解帧、逆 ChaCha20、逆 Zstd、解析，再次得到类型化的 Order。每种语言一个徽标，表示为每种语言生成同一条链，无需编写编解码器代码。这些语言是 C++、Rust、C#、Java、Go、Swift、C、Dart、Python 和 TypeScript。脚注：Zstd 是无损的。ChaCha20 隐藏字节，但不检测篡改。挂在不可能超过 1024 字节的 pack 上的链会自动去掉它的 Zstd 阶段。挂在字段上的链保持原样。](docs/img/readme-chain-line.zh-CN.svg)

<details>
<summary>更多图示</summary>

![链可以包裹字节的四个位置。在字段或 pack 上：阶段包裹从主机 A 到主机 B 的流中的一个值。在每条物理 Connects 上：Device 到 Gateway 与 Gateway 到 Cloud 各自运行自己的链。因此，Gateway 持有两把密钥并看到明文。在 VirtuallyConnects<Device, Cloud, Broker> 上：链只在两个端点运行，Broker 中继转发密封的块，既没有 schema 也没有密钥。在 [UDP] 或 Resumable 连接上：链应用于每个 pack，前面带 12 个明文字节的密钥 ID 和序列号。](docs/img/dev-16-chain-scope.zh-CN.svg)

</details>

→ 上文：[页首的商店示例](#adhoc) · [中间层：搬运它读不懂的东西](#middle-tiers-that-carry-what-they-cannot-read) ·
方案：[R11](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
MANUAL：[变换链](MANUAL.zh-CN.md#transform-chains) · [内置阶段的保证](MANUAL.zh-CN.md#what-the-built-in-stages-guarantee) ·
[加密算法的密钥](MANUAL.zh-CN.md#keys-of-a-cipher)

<a id="trims-stores-that-keep-bytes-they-never-parse"></a>
### Trims：保存从不解析的字节的存储

trim 让连接的一条腿把负载作为原始字节持有。成帧标出负载在哪里结束，因此一侧无需解析负载就能找到它的结束位置：

![trim 指名一条腿：一条连接上的一个发送主机。在 IfSendingFrom<Camera, CameraToRecorder> 这条腿上，标记为 ToStream，Camera 持有类型化的 Snapshot，Recorder 持有原始字节。在 IfSendingFrom<Recorder, RecorderToViewer> 这条腿上，标记为 FromStream，Recorder 持有原始字节，Viewer 持有类型化的 Snapshot。反向腿没有被指名，它们在两端都承载类型化的 Snapshot。同样的字节在每条腿上传输。Recorder 存储并重放它从不解析的字节。被 trim 的字符串在其被切断的腿上以 UTF-8 传输。](docs/img/dev-17-trim-legs.zh-CN.svg)

| Trim | 在 `E` 指名的腿上 |
|:--|:--|
| `[ToStream<E>]` | 发送方序列化一个类型化的值，接收方拿到原始字节 |
| `[FromStream<E>]` | 发送方提供原始字节（来自磁盘、来自数据库），接收方得到一个类型化的值 |
| `[Stream<To, From>]` | 两者，在同一深度：存储收到的字节与它重放的字节完全一致 |

你可以把 trim 写在一条链的各个阶段之间。这时 trim 标记字节解包到哪一深度。例如，broker 可以保存它从不解压的压缩字节。存储不需要 schema。负载变化时，你不必重新构建存储。每条腿上的线路都相同。

<details>
<summary>更多图示</summary>

![trim 标记的位置决定存储要运行什么，图中三条链从叶子读到线路。在叶子处切断，[Stream<To,From>, Zstd, ChaCha20]：存储保留明文的序列化 pack，运行逆 ChaCha20 和逆 Zstd。它持有密钥和两个阶段。在阶段之间切断，[Zstd, Stream<To,From>, ChaCha20]：存储保留压缩后的 blob，只运行逆 ChaCha20，持有密钥。在线路处切断，[Zstd, ToStream<E>]，即 AdHoc 自己的 Project.source：存储保留线路字节，什么也不运行，什么也不持有。脚注：其余每条腿都运行整条链。让内置的 ChaCha20 位于其字节会被重放的切断点的右侧。](docs/img/dev-17-trim-depth.zh-CN.svg)

</details>

→ 方案：[R1](#r1-object-storage-that-keeps-bytes-it-cannot-read) · [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
MANUAL：[Trims](MANUAL.zh-CN.md#trims) · [三种 trim](MANUAL.zh-CN.md#the-three-trims-and-who-holds-what) ·
[深度决定存储必须运行什么](MANUAL.zh-CN.md#the-depth-decides-what-the-store-must-run)

<a id="virtual-connections-and-relays-middle-tiers-that-cannot-read"></a>
### 虚拟连接与中继：读不到内容的中间层

`VirtuallyConnects<L, R, PATH>` 把两台没有直接连接的主机连在一起。两台主机的运作如同有直接连接：pack、Actor、RPC。它们的字节经由 `PATH` 上的中继主机，走物理连接。

生成的 **Relay** 以恒定内存转发每条隧道，不持有 schema。对端到端的链，Relay 也不持有密钥。最多 `MaxTunnels` 条隧道（默认 256）共享一条物理连接。AdHocAgent 负责找出路由。`[ChaCha20]` 让中继读不到数据，但不能阻止中继改动数据。

![浏览器中的 Viewer（TypeScript）与 Java 中的 Server 由一条虚线弧相连：VirtuallyConnects<Viewer, Server, Hub>。它们像有线直连一样交谈：pack、Actor、状态机、RPC。物理腿 ViewerToHub 和 HubToServer 穿过 Hub。Hub 生成的 Relay 不持有 schema、不持有密钥，只有一块内存区域，64 字节或 1 GB 都一样。密封的块在两条腿上传输。[Zstd(6), ChaCha20] 在 Viewer 处运行，逆运算在 Server 处运行。Hub 下方：一个帧是线路 ID、tunnel_id、块，每条链路最多 256 条隧道。脚注：如果你改动 pack，不必重新构建 Hub。背压端到端生效。ABORT 结束一条隧道，而不是链路。ChaCha20 让中继读不到，但不能阻止它改动。](docs/img/readme-virtual-connection.zh-CN.svg)

<details>
<summary>更多图示</summary>

![给中间主机的一张决策卡，四行。Relay：路由字节而从不读取。它不持有 schema、不持有密钥，只有一块内存区域。做法：VirtuallyConnects<L, R, PATH> 配一个生成的 Relay。Trim：保存一个负载，日后重放。它按你选择的深度持有字节，没有 schema。做法：ToStream、FromStream、Stream<To, From>。智能中间层：检查、变换、过滤一条流或将其扇出。它持有 schema、一个镜像缓冲区，以及每个订阅者一个切片器。做法：由你用流 API 构建。级联 RPC：通过进一步的调用来应答一个调用。每次调用有一个应答方上下文和一个调用方实例。做法：在两条连接上声明的一个 RPC 方法。](docs/img/readme-middle-roles.zh-CN.svg)

</details>

→ 上文：[虚拟连接](#virtual-connections-through-hosts-that-cannot-read) ·
方案：[R6](#r6-a-gateway-that-never-needs-a-schema-update) ·
MANUAL：[虚拟连接与中继](MANUAL.zh-CN.md#virtual-connections-and-relays) ·
[选择中间层做什么](MANUAL.zh-CN.md#choosing-what-the-middle-tier-does)

<a id="multiplexing-one-port-many-peers-many-generations"></a>
### 多路复用：一个端口，多个对端，多代并存

`Multiplex<(C1, C2, ...)>` 让一台主机在一个端口上服务它的多条连接。每个套接字都以一个字节开头：拨号主机的 mux id，即描述的编号表为这台主机保存的一个数。你为这个字节每个套接字只付一次，绝不按 pack 付。使用 `[Noise]` 时，这个字节不加密：它在握手之前发送。

有了多路复用器，你可以：

- 让每一种对端共用一个地址、一张证书和一条防火墙规则；
- 把一台设备的新旧几代放在同一个端口之后；
- 用一个公共边缘通过隧道把一条连接传送到私有后端。

双方必须就端口是否多路复用达成一致。多路复用端口是 TCP 或 WebSocket。从一个看到多路复用器的项目生成端口的所有主机。添加或删除其他主机时，每台主机都保留它的 mux id（[主机的 mux id](MANUAL.zh-CN.md#the-mux-id-of-a-host)）。

![四个对端主机通过单一端口 443 拨入一台主机 Fleet。固件 3.x 的 Vehicle 和固件 2.x 的 VehicleLegacy 是两代、两台主机、两条连接。Dashboard 是操作员控制台，Service 是诊断工具。端口背后，一个 TCP/WebSocket 服务器把每个套接字交给 FleetPort。FleetPort 读取第一个字节，即拨号主机的 mux id，并把套接字安置到池化的 Telemetry、TelemetryLegacy、Console 或 Diagnostics 连接上。](docs/img/multiplex-one-port.zh-CN.svg)

<details>
<summary>更多图示</summary>

![同一台主机 Fleet 的三种部署方式。第一种：每条连接一个端口和一个服务器实例，不使用多路复用器。第二种：一个多路复用的端口 443，FleetPort 读取第一个字节，选择 Telemetry 或 Console。第三种：混合方式，公共的 Vehicle 和 Dashboard 共享端口 443，但 Service 为 Diagnostics 保留端口 8443。只有服务局域网能访问 Diagnostics。](docs/img/multiplex-shapes.zh-CN.svg)

![多路复用器的中继情形。Browser 和 Admin 拨入 Edge 的端口 443，落在 Edge 自己服务的 Console 和 AdminLink 上。Mobile 用 Mobile 的字节拨入同一端口，对应 Query，即 Mobile 与 Backend 之间的一条连接。Edge 通过 EdgeBackend（它到 Backend 的唯一物理连接）把 Query 的字节放在隧道中传送。只有 Edge 能访问 Backend。](docs/img/dev-19-mux-relayed.zh-CN.svg)

</details>

→ 上文：[路由每个套接字只付一次](#routing-paid-once-per-socket) ·
方案：[R2](#r2-versioning-without-version-fields) · [R3](#r3-one-public-port-for-many-services) ·
[R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
MANUAL：[多路复用](MANUAL.zh-CN.md#multiplexing) · [接线一个多路复用端口](MANUAL.zh-CN.md#wiring-a-multiplexed-port)

<a id="identity-numbers-instead-of-field-tags"></a>
### 标识：用编号代替字段标签

每个实体在 AdHocAgent 第一次找到它时都会得到一个编号。实体有项目、主机、连接、Actor、状态、分支和 pack。AdHocAgent 把这些编号保存在你文件顶部的两张**编号表**中。

你可以用 IDE 重命名一个 pack 或移动一台主机。线路 ID、主机在多路复用端口上的字节以及存放你代码的区域都保持不变。没有需要分配或退役的字段标签。字段靠它在 pack 中的位置来识别。因此，如果你交换两个同类型的字段，就得到另一个 pack。

- ✓ 用 IDE 的重命名命令重命名。它也会重命名表行中的引用。
- ✗ 手工重命名。这样 AdHocAgent 的下一次运行会停下，直到你改正表行。
- ✗ 编辑编号，或分支特性后面的短标记（如 `/*Ā*/`）。它们属于 AdHocAgent。属于你的只有 pack 编号之后的文本：它的标签。分支可以按这些标签选择 pack。主机编号之后的 mux id 也属于你：AdHocAgent 只分配它一次，从不改变它（[主机的 mux id](MANUAL.zh-CN.md#the-mux-id-of-a-host)）。

![两列。左列标题为“编号 - 身份”，列出项目、主机、连接、Actor、状态、分支和 pack。每个都带一个小编号徽章。一条注释说明，如果你重命名、移动或重排这些声明，什么都不会改变。箭头从徽章指向以编号为键的东西：主机在多路复用端口上的字节、生成的文件中的自定义代码区域，以及 pack 的线路 ID。右列标题为“位置 - 顺序”，展示带有字段 float lat 和 float lon 的 pack PositionV2。一条箭头指向同样顺序的线上字节条带：id、lat、lon。两个字段交换后，条带变为 id、lon、lat，标记为线上的另一个 pack。](docs/img/dev-20-identity-vs-order.zh-CN.svg)

→ MANUAL：[编号表](MANUAL.zh-CN.md#numbers-tables) ·
[表中的身份，pack 中的位置](MANUAL.zh-CN.md#identity-in-a-table-position-in-a-pack) ·
[编号表的陷阱](MANUAL.zh-CN.md#pitfalls-of-the-numbers-tables)

<a id="evolution-a-new-generation-is-a-new-host"></a>
### 演进：新一代就是一台新主机

AdHoc 不会原地修改 pack 来做出它的新版本。已经部署且无法更新的一代是**冻结**的。下一代是一台拥有自己连接的新主机，声明在冻结的那一代旁边。多路复用器把两者放到一个端口上。

没有版本字段，也没有版本分支。连接，或共享端口上的第一个字节，告诉处理器它在和哪一代对话。要让一代退役，就删除它。这种做法适合你能列出的对端，而不适合开放生态。

![一个描述中的两列。左边是冻结的一代：主机 VehicleLegacy，mux id 为 1，连接 TelemetryLegacy 和 pack PositionV2。它带一把锁和注释“已部署，从不编辑：这里的编辑会触及现场的设备”。右边是自由的一代：主机 Vehicle，mux id 为 2，连接 Telemetry 和 pack Position 与 Alarm。它的注释为“可自由更改：添加字段、更改类型、添加状态”。两条连接都终止于后端主机 Fleet。在那里，一个带多路复用器 FleetPort 的端口读取每个套接字的第一个字节，把套接字交给 TelemetryLegacy 或 Telemetry。冻结列外的虚线框标注为“AdHocAgent .cs~ 不得列出 VehicleLegacy”。](docs/img/dev-21-generations.zh-CN.svg)

<details>
<summary>更多图示</summary>

![哪些编辑会改变线上内容，分两列。上方一行说：线上的 pack 是线路 ID 加上按声明顺序排列的字段。这一行还说：实体有编号，字段有位置。左边绿色：线上保持不变，新旧对端仍然互相理解。这些编辑是：在 IDE 中重命名 pack、主机、连接、Actor 或状态。重命名一个字段，并保持它的类型和位置。重排文件中的声明。编辑注释，这不触及任何主机。修改自定义特性，它会成为代码中的常量。为主机添加一种语言。把一个基元类型字段移到字符串之后，两个序列都保持不变。右边橙色：线上发生变化，因此要重新生成并同时部署两端。这些编辑是：在任何位置添加或删除字段。更改字段的类型、范围或编码。交换同一序列中的两个字段，如 lat 和 lon。这三种编辑中的每一种都产生另一个 pack。更改 pack 的变换链：字节变了。分支开始发送某个 pack，或不再发送它：线路 ID 变了。更改枚举或常量集：值变了。更改连接的状态或分支：流程变了。底部一条蓝色条带：AdHocAgent .\FleetProtocol.cs~ 在生成任何东西之前列出该编辑触及的每台主机。旁边一把挂锁：冻结的一代不得出现在列表中。](docs/img/readme-edit-impact.zh-CN.svg)

</details>

→ 方案：[R2](#r2-versioning-without-version-fields) · MANUAL：[演进协议](MANUAL.zh-CN.md#evolving-a-protocol) ·
[什么会改变线上字节，什么不会](MANUAL.zh-CN.md#what-changes-the-wire-and-what-does-not) ·
[新一代就是一个新主机](MANUAL.zh-CN.md#a-new-generation-is-a-new-host)

<a id="impact-report-which-hosts-an-edit-reaches"></a>
### 影响报告：一次编辑触及哪些主机

`AdHocAgent .\MyProtocol.cs~` 把描述与它的先前版本比较。默认情况下，先前版本是上一次部署保存的版本。这个命令写出一个 HTML 页面，说明哪些主机必须更新，以及为什么。它通过编号表识别重命名。它在你的机器上运行，不上传，不需要易失 UUID。

页面中还以一行 JSON 的形式放着同样的答案。因此，当一次编辑触及冻结的一代时，流水线可以让构建失败：

![从左到右的流程。有两个描述框。第一个是“当前：FleetProtocol.cs 及其导入”。第二个是“先前：一个文件、一个文件夹，或最新的有差异的部署备份的 .description 文件夹”。两者都进入一个框：“AdHocAgent .cs~：.cs 任务的解析器，本地运行，不上传，两个文件都不被写入，不需要 UUID”。从它引出两个输出。一个控制台框列出“必须更新（3）：Fleet、Vehicle、VehicleLegacy”。一个页面框“FleetProtocol.changes.html”带四个图块，标注 update、new、removed、not reached，以及折叠的区块。页面框底部有一条隐藏的条带，标注“script id adhoc-impact：一行 JSON”。一条箭头从它指向一个框“CI 脚本：jq / ConvertFrom-Json：冻结的主机出现在 update 或 removed 中时失败”。](docs/img/dev-21-impact-report.zh-CN.svg)

```shell
AdHocAgent ./FleetProtocol.cs~ > impact.log    # 重定向：不打开浏览器
grep -o '<script type="application/json" id="adhoc-impact">.*</script>' FleetProtocol.changes.html \
  | sed 's/<[^>]*>//g' > impact.json
jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json \
  || { echo "the frozen generation VehicleLegacy is reached"; exit 1; }
```

→ MANUAL：[.cs~ 影响报告](MANUAL.zh-CN.md#the-cs-impact-report) ·
[在流水线中守护冻结的一代](MANUAL.zh-CN.md#guarding-a-frozen-generation-in-a-pipeline)

<a id="reuse-extend-import-modify"></a>
### 复用：extend、import、modify

一个描述可以把另一个描述作为基础，而无需复制它。基础可以是一个共享的 pack 库、一个厂商的协议，或你自己服务的公开协议：

![一个库项目和扩展它的项目。底部是 Library.cs 中的 interface Library，这是别人的描述，其声明不被编辑。它有编号为 0 的主机 Server 和编号为 1 的主机 Client，以及连接 Link。它的 pack 是 Hello id 0、Stamp id 1、Info id 2 和标记了 Zstd 的 Trace。一条粗的蓝色箭头向上，标注“extends：一切都进来”（主机、连接、pack、枚举，连同它们的编号和线路 ID）。它指向 MyProject.cs 中的 interface MyProject : Library，画成你的。MyProject 有新主机 Metrics，在它自己的项目中编号为 0，以及新 pack Sample，id 为 2。它还有从 Server 到 Metrics 的新连接 ServerToMetrics，以及两个修改器。这两个修改器是移除了 hops 的 TraceCut : Modify<Trace> 和带 Zstd(9) 的 TraceChain : Modify<Trace>。标注“Modify<> 原地编辑”的虚线箭头从两个修改器指向右侧，即生成出来的组合项目。它有主机 Server、Client 和 Metrics，以及连接 Link 和 ServerToMetrics。它的 pack 是 Hello 0、Stamp 1、Info 2 和 Sample 2，新增的用绿色。Trace 只剩字段 origin，hops 被划掉。Trace 为每台主机以 Zstd(9) 压缩，也包括 Library 的 Client 和 Server。下方：字段合并，特性替换，最顶层获胜。AdHocAgent 记录每次替换，从 Zstd 到 Zstd(9)。底部有三个徽章。“: Library”扩展整个项目。“_<X>”导入一条连接，或广播枚举或常量集。“Modify<T>”编辑导入的 pack、枚举、常量集或主机。](docs/img/readme-reuse.zh-CN.svg)

| 机制 | 声明方式 | 作用 |
|:--|:--|:--|
| **extend** 一个项目 | `interface MyProject : Library` | 引入 `Library` 及它所扩展的项目中的每台主机、每条连接、每个多路复用器、每个 pack、每个枚举和每组常量集 |
| **import** 单个声明 | 项目基类列表中的 `_<...>` | 添加一条连接，或把一个枚举、一组常量集广播到每台主机 |
| **modify** 一个导入的声明 | `class M : Modify<Target> { }` | 编辑 pack 的字段、替换它的特性、移除枚举或常量集的成员、为主机添加语言、为连接添加 Actor 和状态 |

导入的主机和 pack 保留它们的编号和线路 ID。你的项目从 0 开始为它自己的主机编号。你的 pack 使用高于它们所遇到的导入 pack 的最小空闲线路 ID。AdHoc 自己的生成器服务就是这样扩展 [`AdhocProtocol.cs`](AdhocProtocol.cs) 的。

→ MANUAL：[复用描述](MANUAL.zh-CN.md#reusing-descriptions) · [扩展项目](MANUAL.zh-CN.md#extending-a-project) ·
[修改已导入的声明：`Modify<>`](MANUAL.zh-CN.md#modifying-imported-declarations-modify)

<a id="adhocagent-one-command-line-tool-for-every-task"></a>
### AdHocAgent：一个命令行工具完成所有任务

![AdHocAgent 的第一个参数选择任务。左侧一列终端显示六条命令行，每条都有一个箭头指向其结果。不带参数的 AdHocAgent 打印帮助并写出模板 MyProtocolDescription.cs。AdHocAgent 跟上你的易失 UUID，把 PersonalVolatileUUID 存入 AdHocAgent.toml。画成蓝色的 AdHocAgent .\MyProtocol.cs 在本地检查描述并上传，代码进入 received 文件夹并被部署。AdHocAgent .\MyProtocol.cs~ 写出影响报告 MyProtocol.changes.html 和供脚本使用的 JSON。AdHocAgent .\MyProtocol.md 在你编辑路由之后再次部署 received 文件夹。AdHocAgent .\MyProtocol.cs? 启动 AdHoc Observer，即位于 localhost:4321 的交互式图示。除 .cs 之外的每个结果都带一个绿色“本地”徽章。一条虚线边界把“你的机器”与“网络”分开。唯一跨越它的线把 .cs 的结果连到一个黄色框：生成器，一个云服务。描述出去，生成的代码回来。只有 .cs 任务在本地检查之后跨过这条线。底部一条注释：AdHocAgent MyProtocol.cs 接受带文件夹或不带文件夹的文件。AdHocAgent 按格式识别 UUID，并报告不存在的文件。一条小注：CI 中的 ADHOC_PARSE_ONLY=1 检查拉取请求，不上传。](docs/img/readme-agent-tasks.zh-CN.svg)

| 命令 | 任务 | 离开你的机器 |
|:--|:--|:--|
| `AdHocAgent` | 打印帮助并写出模板 `MyProtocolDescription.cs` | - |
| `AdHocAgent <your-volatile-uuid>` | 把你的个人易失 UUID 存入 `AdHocAgent.toml` | - |
| `AdHocAgent .\MyProtocol.cs` | 检查描述、上传它、接收生成的代码、部署它 | **描述**，在它通过本地检查之后 |
| `AdHocAgent .\MyProtocol.cs~` | [影响报告](#impact-report-which-hosts-an-edit-reaches) | - |
| `AdHocAgent .\MyProtocol.md` | 在你更改路由之后，再次部署已接收的代码 | - |
| `AdHocAgent .\MyProtocol.cs?` | [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | - |

在流水线中，`ADHOC_PARSE_ONLY=1` 校验描述，但不上传它。`NO_COLOR` 去掉输出中的颜色。

→ 上文：[快速入门](#getting-started) · MANUAL：[AdHocAgent](MANUAL.zh-CN.md#adhocagent) ·
[在流水线中运行 AdHocAgent](MANUAL.zh-CN.md#running-adhocagent-in-a-pipeline) · [UUID](MANUAL.zh-CN.md#uuid)

<a id="deployment-routes-smart-merge-backups"></a>
### 部署：路由、智能合并、备份

每次生成之后，AdHocAgent 按照部署指令文件的要求部署收到的代码。这份文件是一个 Markdown 文件。AdHocAgent 写一次，然后由你来编辑：

- 在每台主机那一行的末尾写一条路由。
- 在你不使用的主机上标 `⛔`。

你的代码位于生成文件的**注入点**中。**智能合并**把你的代码搬进每个新版本。如果一个区域消失，部署会在写入任何内容之前停止。在部署覆盖或删除一个文件之前，AdHocAgent 会先备份它，并附带恢复脚本。

![再生成循环，顺时针，五个编号站点。1：编辑 MyProtocol.cs，你的描述。2：AdHocAgent .\MyProtocol.cs~ 在本地告诉你这次编辑触及哪些主机。3：AdHocAgent .\MyProtocol.cs 检查并上传，生成器生成代码。4：部署：来自 MyProtocol.md 的路由，格式化器等处理步骤，智能合并进你的文件，备份和恢复脚本。5：构建并运行你的项目（gen、lib 和你的代码），然后回到编辑。循环中央是一个生成文件的注入点。它显示 #region> Actor、你的代码，以及 #endregion>，后跟实体编号 Āÿÿ 和 .Actor。它的标注说，实体编号是键，因此注入点在再生成和重命名后依然存在。被编辑过的生成块会保留，生成器改动它时会有一条 todo 注记。一条虚线从注入点连到智能合并步骤。部署站点下方的红色标注：一个包含你代码的区域在新文件中消失了。部署在写入之前停止并询问 Remove it and go on? (y/N)。一条紫色标注与备份步骤相连：备份文件夹 MyProtocol_5，内含 restore.bat、restore.ps1、restore.sh 和 .description，即源描述。颜色图例：你的、本地检查、生成器、部署、备份、停止提示。](docs/img/readme-regenerate-loop.zh-CN.svg)

> [!WARNING]
> 把每台主机路由到一个只放生成代码的文件夹，例如你源码旁边的一个 `protocol` 文件夹。绝不要把主机路由到项目根目录。目标文件夹属于生成器。如果之前的某次部署在这个文件夹中写入过一个文件，而这次部署没有写入它，AdHocAgent 会备份这个文件并删除它。第一次部署时，这条规则适用于文件夹中的每个文件。

<details>
<summary>智能合并如何对待注入点的每个块</summary>

![一次部署中的一个注入点，分三列：收到的版本、你的文件之前、你的文件之后。未被触碰的生成块被生成器的新版本替换。你编辑过的块保留，标签中带铅笔标记。它还得到一条 todo 注记，内含生成器的新版本。你删除的块在你的最后一个块之后回来。生成器丢弃的、包含你代码的块以注释形式保留在一条 todo 注记下。块之间你自己的行原样通过。下方：一个 id 已从收到的文件中消失的区域引向孤立代码提示 Remove it and go on? (y/N)。](docs/img/dev-25-smart-merge.zh-CN.svg)

</details>

→ MANUAL：[部署与智能合并](MANUAL.zh-CN.md#deployment-and-smart-merge) · [智能合并](MANUAL.zh-CN.md#smart-merge) ·
[注入点](MANUAL.zh-CN.md#injection-points) · [自动备份与恢复](MANUAL.zh-CN.md#automated-backups-and-restoration)

<a id="adhoc-observer-the-description-as-live-diagrams"></a>
### AdHoc Observer：描述即动态图示

`AdHocAgent .\MyProtocol.cs?` 在你的浏览器中、于 `http://localhost:4321/` 把描述画成交互式图示。图示展示：

- 主机及其之间的连接；
- 每个 pack 的字段；
- 每条连接的状态机。

图示跟随你的编辑。它能在某个声明处打开你的 IDE。你重命名实体时，它保留布局。Observer 在你的机器上运行：它不上传任何内容，也不需要易失 UUID。完整指南见 [OBSERVER.md](OBSERVER.md)。

![工作中的 AdHoc Observer。左侧是描述文件 MyProtocol.cs 及其导入文件，以及命令 AdHocAgent .\MyProtocol.cs?，旁边有三个绿色徽章：本地运行、不上传任何内容、无需 UUID。它们下方有一条注释：浏览器接收解析后的模型，也就是生成器拿到的同一个 Project pack。一个标着“WebSocket - AdHoc packs”的蓝色双向箭头把命令连接到 localhost:4321 处的浏览器窗口。一条从文件指向浏览器的橙色箭头写着“保存 → 重绘”，一条指回文件的蓝色箭头写着“在你的 IDE 中打开”。窗口内有一个侧边栏，包含搜索框、可折叠的主机/pack/连接树，以及一个 Save Diagram 按钮。一块画布显示以 C# 生成的 Vehicle 和 VehicleLegacy 主机、以 Java 生成的 Fleet 主机，画成列出各自 pack 的方框。Telemetry 和 TelemetryLegacy 两条连接把它们相连。一个弹窗“右键单击连接：它的状态机”显示 Start 状态和一个标着“l: Position, Alarm”的循环。一个弹窗“左键单击 pack：它的字段”列出 Position: double lat、double lon、float speed。还有一张黄色贴纸“双击背景”。下方有三条标注。第一条：保存文件，图示即跟随。页面发起询问，AdHocAgent 再次读取文件，页面显示解析错误。第二条：跳转到源码。你的 IDE 打开到指定行和字符位置，由 show_code_exe 和 show_code_args 设置。第三条，带一个文件夹图标：输出文件夹保存布局和贴纸，按实体编号建立索引，因此重命名也能保留布局。](docs/img/readme-observer.zh-CN.svg)

<details>
<summary>AdHoc Observer 的一张截图</summary>

![AdHoc Observer 在 localhost:4321 的浏览器中的截图。它展示一个最小描述：以 TypeScript 生成的 Server 主机和以 Java 生成的 Client 主机，画成两个方框，由名为 Channel 的连接相连。每个主机列出 PacketToClient、PacketToServer 和 SharedPack 这几个 pack。箭头标出该主机是发送该 pack、接收它，还是两者兼有，分别标注“可发送”“可接收”“可发送且可接收”。右侧的面板列出所有 pack。](https://github.com/AdHoc-Protocol/AdHoc-protocol/assets/29354319/acc420a1-b2bf-4579-9ee6-5336ad155d4f)

</details>

<a id="roles-and-rights-who-may-use-a-pack-an-actor-an-rpc"></a>
### 角色与权限：谁可以使用一个 pack、一个 Actor、一个 RPC

角色族是一个 `[Role]` 枚举：

- `Editor = Viewer` 表示 `Editor` 高于 `Viewer`。
- `Auditor = Viewer - Editor` 永不与 `Editor` 同时授予。
- `Writers = Editor | Admin` 是一个命名集合。

权限写在两个地方：

- 角色上：`[Can<Pack Set>]`；
- 权限守护的对象上：pack、Pack Set、Actor 或 RPC 方法上的 `[Role(Staff.Editor)]`。

AdHocAgent 把权限矩阵写进编号表。生成的代码用一次 AND 检查 pack，在 pack 被解析之前，也在它被发送之前。每次拒绝都进入故障处理器：

- 收到角色不允许的 pack 时，连接会被重置。
- 角色不允许的发送不会发生，`send` 返回 false。

扩展另一个描述的描述用 `[Modify<Staff>]` 编辑角色。每个主机都可以在注入点中覆盖任何检查。

→ 方案：[R23](#r23-roles-and-rights-who-may-use-what-on-one-host) · MANUAL：[角色与权限](MANUAL.zh-CN.md#roles-and-rights)

<a id="network-configurations-every-way-in-chosen-per-connection"></a>
### 网络配置：每一种入口，按连接选择

一条连接可以运行在以下之上：

- **传输层：**TCP、WebSocket 和 UDP。
- **加密：**
  - 客户端和服务器上的 TLS 1.3；
  - Noise NK、IK、XX 和 KK，带对端已证明的密钥；
  - 一个单独密封并签名的 pack。

  TLS、WebSocket 帧和 Noise 都在套接字缓冲区上就地工作，不复制数据。
- 任何一种之下的 **Multiplex**。

对不属于你的一方使用 TLS，由证书颁发机构确认服务器。当两端都属于你、密钥随客户端一起分发时，使用 Noise。Noise 不需要证书，连接开始时也没有需要商定的东西。

服务器为每条连接做出选择，依据是连接的来源地址。因此，一个端口既能服务带 TLS 的直连客户端，也能服务自己已终结 TLS 的 CDN。[R24](#r24-one-server-reached-through-cloudflare-and-directly) 展示了那三行。这一切在每种语言中、在线上都相同。不加密的主机不为它付出任何代价。

→ 方案：[R24](#r24-one-server-reached-through-cloudflare-and-directly) ·
MANUAL：[网络配置](MANUAL.zh-CN.md#network-configurations)

<a id="when-adhoc-is-not-the-right-tool"></a>
## AdHoc 不适用的情况

AdHoc 适用于对端已知的系统。这些对端由你部署，你能列出它们，而且你在意每个字节、每个缓冲区
的开销。对于其他系统，纯文本的请求/响应设计往往是更好的选择。早点知道这一点，可以节省时间。

![AdHoc 的适用范围，画成并排的两张卡片。左侧卡片是“AdHoc 适用”，带一个对勾。其中各项：由你部署并能列出的对端（服务、设备、应用、控制台）。高消息速率，字节和 CPU 都很重要。大型或实时载荷（文件、媒体、流）。分阶段的对话，双方都会推送。不得读取数据的中间层，它们不带 schema 地路由或存储数据。一个协议、多种语言（C++、Rust、C#、Java、Go、TypeScript、Swift、C、Dart、Python）。右侧卡片是“文本请求/响应更合适”，带一个页面图标。其中各项：开放的公共 API，其客户端你永远不会见到。永远独立变化的对端，代数没有上限。需要肉眼阅读的流量，或由通用中间件解析的流量。稀少的小调用，字节并不重要。两张卡片下方有一条横带：AdHoc 把各代协议作为独立主机保留。这对已知的对端群体是正确的，但对没有边界的生态不正确。](docs/img/readme-fit.zh-CN.svg)

<a id="where-adhoc-does-not-fit"></a>
### AdHoc 不适用的场景

- **开放的生态。** AdHoc 不会就地修改一个 pack。在任何位置新增一个字段，都会得到另一个 pack。AdHoc
  把冻结的一代作为独立主机保留。这适用于你已发货的设备和你控制的客户端。它不适用于这样的公共 API：
  它的客户端你永远不会见到，它的代数也没有上限。
- **需要肉眼阅读的流量。** 在线上，pack 就是它的 id 和按位置排列的字段。它没有名字，没有标签，前面也没有长度。
  离开描述，抓到的数据包就毫无意义。通用代理无法检视它。
- **稀少的小调用。** 有些系统每分钟只发几个小调用。对它们来说，字节、内存和解析时间上的减少太小，
  抵不上一份描述、一个生成器和生成的代码的成本。

<a id="limits-of-adhoc-today"></a>
### AdHoc 目前的限制

| 限制 | 对你意味着什么 |
|:--|:--|
| **TypeScript 只能发起呼叫** | TypeScript 主机（例如浏览器仪表盘）没有服务器端，也没有 UDP 传输层。它总是主动打开连接。其他语言有监听端口和 UDP（Dart 只在 `dart:io` 上有 UDP）。 |
| **生成器是云服务** | 要生成代码，你需要网络连接和一个个人易失 UUID。以下操作在你的计算机上运行：检查描述（`ADHOC_PARSE_ONLY=1`）、影响报告和重新部署。应申请，同一个生成器也可以作为你自己网络中的一台设备提供。 |
| **字段顺序即线上格式** | 如果你交换两个同类型字段的顺序，或者新增一个字段，协议就会改变。这时你必须重新生成 pack 的两端，并把它们一起部署。 |
| **`[ChaCha20]` 隐藏内容，但不做认证** | 如果密文被修改，接收方不会发现。加密传输层会认证每条记录，但在每条物理连接上分别认证。因此，穿过中继的端到端加密能阻止中继读取数据，但不能阻止它修改数据。<br>要完整性，在连接上写 `[Noise]`；对于穿过中继的隧道，写在虚拟连接上。你自己的 MAC 阶段也可以。 |
| **保证送达有代价** | 发送方为每个保证送达的 pack 保留一份副本，直到接收方确认它。副本先存内存，再存磁盘，默认上限 100 MB。保证只在发送方的会话存续期间有效。如果发送方崩溃并丢失日志，接收方必须重新同步。 |
| **处理器不得阻塞** | 你的处理器运行在接收循环和发送循环上。阻塞的处理器会卡住它的整个方向，以及与它共享线程的其他连接。把耗时的工作交给别的线程。 |
| **中继从不读取** | 生成的中继转发它读不懂的字节。必须测量、过滤或转码内容的中间主机，必须用你的代码来消费流。AdHoc 不生成这样的主机。 |
| **没有操作系统就没有内置阶段** | `[Zstd]`、`[ChaCha20]`、`[Envelope]` 和 `[Noise]` 使用运行时通过操作系统加载的原生库。没有操作系统的微控制器上的主机不能使用它们。<br>在这样的主机上，由你的代码提供传输层。在 Rust 和 C++ 中，它还要提供内存分配器。只有超时和截止时间才需要时钟。 |

关于二进制 pack 与文本载荷的优点和缺点，参见[为什么是二进制协议而不是 HTTP](#why-a-binary-protocol-not-http)。

→ MANUAL：[何时适合把各代分开](MANUAL.zh-CN.md#when-separate-generations-fit) ·
[AdHoc 的目标语言](MANUAL.zh-CN.md#target-languages-of-adhoc) · [UDP 连接](MANUAL.zh-CN.md#udp-connections) ·
[字段顺序是线上格式的一部分](MANUAL.zh-CN.md#the-order-of-fields-is-part-of-the-wire-format) ·
[内置阶段--Zstd、ChaCha20、Envelope 与 Noise](MANUAL.zh-CN.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[保证送达](MANUAL.zh-CN.md#guaranteed-delivery) ·
[线程：接收循环与发送循环](MANUAL.zh-CN.md#threads-the-receive-loop-and-the-transmit-loop) ·
[选择中间层的职责](MANUAL.zh-CN.md#choosing-what-the-middle-tier-does)

<a id="learn-more"></a>
## 了解更多

<a id="manualmd-part-by-part"></a>
### MANUAL.md 逐部分介绍

[MANUAL.md](MANUAL.zh-CN.md) 是完整的开发者手册。它讲解：

- 如何编写描述；
- 生成器从描述生成什么；
- 生成的代码在运行时如何工作。

它使用与本页相同的模型和流程。

![MANUAL.md 的地图。顶部是流程，从左到右六个方框：描述、AdHocAgent、生成器、各主机的代码、部署、运行时。每个方框上有讲解它的章节编号。描述：2 和 22。AdHocAgent：23。生成器：1 和 23。各主机的代码：9。部署：24。运行时：1、12 和 26。下方是模型，是一叠从项目到字节的横条，每条带有它的章节。项目：2 描述文件、19 编号表、20 演进、21 复用。主机：9 主机、语言。连接：10 连接、13 会话与 UDP、17 虚拟连接、18 多路复用。Actor、状态、分支：11 Actor、状态、分支，12 Actor 种类，25 角色与权限。pack：3 pack、7 构建 pack、8 Pack Sets、16 trim。字段：4 字段与类型、5 常量与枚举。字节：6 值到字节、14 流、15 变换链、27 加密。右侧是“从这里开始”面板。它显示 1 AdHoc 如何工作，以及指向单独指南“快速入门”的箭头，然后是你需要的部分。供查阅的有 22 特性（总目录）、1 AdHoc 术语表和 23 AdHocAgent 全部选项。](docs/img/readme-manual-map.zh-CN.svg)

| 部分 | 章节 | 读它了解 |
|:--|:--|:--|
| **I. 导览** | [AdHoc 如何工作](MANUAL.zh-CN.md#how-adhoc-works) · [快速入门](GETTING_STARTED.zh-CN.md) · [描述文件](MANUAL.zh-CN.md#the-description-file) | 流程、模型、每个方向一个缓冲区的运行时、首次运行、[术语表](MANUAL.zh-CN.md#glossary-of-adhoc-terms) |
| **II. 数据** | [Packs](MANUAL.zh-CN.md#packs) · [字段与类型](MANUAL.zh-CN.md#fields-and-types) · [常量与枚举](MANUAL.zh-CN.md#constants-and-enums) · [值如何变成字节](MANUAL.zh-CN.md#how-values-become-bytes) | pack 能携带什么，以及线上确切的字节 |
| **III. 组合数据** | [由 pack 构建 pack](MANUAL.zh-CN.md#building-packs-from-packs) · [Pack Set](MANUAL.zh-CN.md#pack-sets) | 共享字段、头部、按名称、标签和作用域选择 pack |
| **IV. 主机** | [主机、语言、生成的代码](MANUAL.zh-CN.md#hosts-languages-generated-code) | 语言，以及生成的对象或你自己的结构 |
| **V. 对话** | [连接](MANUAL.zh-CN.md#connections) · [Actor、状态、分支](MANUAL.zh-CN.md#actors-states-branches) · [Actor 的种类与运行时的 Actor](MANUAL.zh-CN.md#actor-kinds-and-the-actor-at-runtime) | 状态机、RPC、定时器、组、线程 |
| **VI. 送达与传输层** | [会话、保证送达、UDP](MANUAL.zh-CN.md#sessions-guaranteed-delivery-udp) · [流](MANUAL.zh-CN.md#streams) · [变换链](MANUAL.zh-CN.md#transform-chains) · [Trim](MANUAL.zh-CN.md#trims) · [虚拟连接与中继](MANUAL.zh-CN.md#virtual-connections-and-relays) · [多路复用](MANUAL.zh-CN.md#multiplexing) | 跨丢失套接字的送达、任意大小的载荷、压缩与加密、存储、中继、共享端口 |
| **VII. 标识、演化、复用** | [编号表](MANUAL.zh-CN.md#numbers-tables) · [演化协议](MANUAL.zh-CN.md#evolving-a-protocol) · [复用描述](MANUAL.zh-CN.md#reusing-descriptions) | 标识、各代协议、影响报告、扩展项目 |
| **VIII. 参考与工具** | [特性](MANUAL.zh-CN.md#attributes) · [AdHocAgent](MANUAL.zh-CN.md#adhocagent) · [部署与智能合并](MANUAL.zh-CN.md#deployment-and-smart-merge) | 每个特性、每条命令和选项、部署 |
| **IX. 访问控制** | [角色与权限](MANUAL.zh-CN.md#roles-and-rights) | 角色、它们的权限、修改器、权限矩阵、生成的检查 |
| **X. 网络** | [网络配置](MANUAL.zh-CN.md#network-configurations) · [加密与认证](MANUAL.zh-CN.md#encryption-and-authentication) | 传输层、连接建立、加密与认证 |

**AI.md，供 AI 助手使用。** [AI.md](AI.md) 以适合 AI 模型的紧凑形式包含 MANUAL.md 的全部事实。如果你借助 AI 助手使用
AdHoc，请让它阅读 AI.md。借助其中的索引，助手只读取它需要的章节。

<a id="code-releases-and-forums"></a>
### 代码、发布与论坛

- [`AdhocProtocol.cs`](AdhocProtocol.cs)：AdHoc 自己的协议，写成一份 AdHoc 描述。它包含 AdHocAgent 与生成器之间的连接，
  以及 AdHocAgent 的其他连接。这是一份真实、完整、可以阅读的描述。
- [`src/Meta.cs`](src/Meta.cs)：描述的词汇。它包含你可以使用的所有接口和特性。
- [Releases](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)：AdHocAgent 的下载。
- [Sign-Up Discussion](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up)：在这里获取你的个人易失 UUID。
- [转换到 AdHoc 协议的转换器](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol)：它们把其他语言的 schema
  转成 AdHoc 描述。完整列表见[快速入门](#start-from-a-schema-you-already-have)。
- 提问与交流的论坛：[AdHocAgent 及综合](https://github.com/AdHoc-Protocol/AdHoc-protocol/discussions) ·
  [TypeScript 生成器](https://github.com/AdHoc-Protocol/InTS/discussions) · [Java 生成器](https://github.com/AdHoc-Protocol/InJAVA/discussions) ·
  [C# 生成器](https://github.com/AdHoc-Protocol/InCS/discussions)
