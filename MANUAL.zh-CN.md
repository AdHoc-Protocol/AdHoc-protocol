[English](MANUAL.md) | 简体中文 | [日本語](MANUAL.ja-JP.md) | [한국어](MANUAL.ko-KR.md) | [Deutsch](MANUAL.de-DE.md) | [Français](MANUAL.fr-FR.md) | [Español](MANUAL.es-ES.md) | [Italiano](MANUAL.it-IT.md) · [README](README.zh-CN.md)

<a id="adhoc-protocol---manual"></a>
# AdHoc 协议 - 手册

本手册说明 AdHoc 如何工作以及如何使用它。它讲如何编写协议描述、生成器从描述生成什么，以及生成的代码在
运行时如何工作。要简要了解 AdHoc 及其功能，请参阅 [README](README.zh-CN.md)。如果你第一次使用 AdHoc，请从
[快速入门](GETTING_STARTED.zh-CN.md)开始。它带你从一个空文件夹走到你项目中的生成代码。

如果你借助 AI 助手编写描述或处理生成的代码，请让它阅读 [AI.md](AI.md)。AI.md 以适合 AI 模型的紧凑形式包含本手册的
全部事实，并带有通向每个章节的索引。

<a id="contents"></a>
## 目录

**I. 导览**

1. [AdHoc 如何工作](#how-adhoc-works)
2. [描述文件](#the-description-file)

**II. 数据**

3. [Packs](#packs)
4. [字段与类型](#fields-and-types)
5. [常量与枚举](#constants-and-enums)
6. [值如何变成字节](#how-values-become-bytes)

**III. 组合数据**

7. [用 pack 构建 pack](#building-packs-from-packs)
8. [Pack Set](#pack-sets)

**IV. 主机**

9. [主机、语言、生成的代码](#hosts-languages-generated-code)

**V. 对话**

10. [连接](#connections)
11. [Actor、状态、分支](#actors-states-branches)
12. [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)

**VI. 投递与传输层**

13. [会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)
14. [流](#streams)
15. [变换链](#transform-chains)
16. [Trim](#trims)
17. [虚拟连接与中继](#virtual-connections-and-relays)
18. [多路复用](#multiplexing)

**VII. 标识、演进、复用**

19. [编号表](#numbers-tables)
20. [演进协议](#evolving-a-protocol)
21. [复用描述](#reusing-descriptions)

**VIII. 参考与工具**

22. [特性](#attributes)
23. [AdHocAgent](#adhocagent)
24. [部署与智能合并](#deployment-and-smart-merge)

**IX. 访问控制**

25. [角色与权限](#roles-and-rights)

**X. 网络**

26. [网络配置](#network-configurations)
27. [加密与认证](#encryption-and-authentication)

---

<a id="how-adhoc-works"></a>
## AdHoc 如何工作

*导览：流程（**描述 → AdHocAgent → 生成器 → 每个主机的代码 → 部署 → 运行时**）与模型（**项目 → 主机 →
连接 → Actor → 状态 → 分支 → pack → 字段 → 字节**）*

AdHoc 是一个面向二进制协议的代码生成器。它生成多种语言的代码。

你只需在 C# 源文件中描述一次你的系统。描述包含：

- 系统中的各个程序，
- 这些程序相互发送的数据，
- 程序之间的对话。

AdHoc 根据这份描述为每个程序生成代码，该程序的每种语言各一份。生成的代码把你的数据写成字节，并按你声明的
规则通过连接发送这些字节。在另一端，生成的代码读取这些字节，并从中还原出同样的数据。

AdHoc 写入和读取的数据单位是 **pack**。pack 是一个带有类型化字段的结构化对象。pack 不只用于网络。通过连接
发送 pack 的生成代码，也可以把 pack 写入你自己的存储格式，并从中读出。

> [!NOTE]
> 要看 AdHoc 的简要图示概览，请参阅 [README](README.zh-CN.md)。它展示系统模型、对话规则和流式架构。

本章展示 AdHoc 的各部分如何协同工作：

- 把描述变成运行代码的流程，
- 你编写描述所用的模型，
- 一个 pack 在运行时经历什么。

这些主题各有专门的一章。本章中的链接通向这些章节。

<a id="the-pipeline-from-a-description-to-running-code"></a>
### 流程：从描述到运行的代码

![AdHoc 流程画成一个 U 形。左侧是你的计算机，右侧是 AdHoc 云端。顶行从左向右，通向服务器。第一项是描述文件 MyProtocol.cs，你在 IDE 中编写它。然后 AdHocAgent 编译并检查这个文件，把编号表写回文件，并用你的易失 UUID 上传描述。右侧是生成器，一个云服务。它为每个主机、以该主机的每种语言生成代码。底行从右向左，从服务器返回。第一项是接收文件夹，每种语言、每个主机各有一个文件夹。然后部署把代码复制进你的项目，并用智能合并保留你自己的代码。最后是你的项目，你用生成的代码、运行时库和你的代码构建它们。一条虚线箭头从你的项目回到上方的描述。它表示：每次修改描述后，你要再做一遍第 2 到第 5 步。下方的运行时中，各主机通过连接以字节形式相互发送 pack。颜色标出每一部分的归属：橙色是你的，灰色是 AdHocAgent，紫色是生成器，黄色是生成的。](docs/img/dev-01-pipeline.zh-CN.svg)

1. **描述。** 你编写协议描述。它是 .NET 项目中的一个普通 C# 文件。你的 IDE 像对待其他 C# 代码一样编译并检查它。
   描述使用 AdHoc 的词汇：`Host`、`Connects<L, R>`、分支特性和字段特性。文件 `Meta.cs` 声明这些词汇。参见
   [描述文件](#the-description-file)。
2. **AdHocAgent，在你的计算机上。** AdHocAgent 是你运行的命令行工具。它用 C# 编译器（Roslyn）编译描述文件。
   然后它依据全部 AdHoc 规则检查描述。遇到第一个错误时，AdHocAgent 显示一条消息并停止。在描述没有错误之前，
   它不会从你的计算机发出任何东西。
   AdHocAgent 还会更新你文件顶部的**编号表**。这些表保存 pack、主机、连接、Actor 和状态的身份。因此，
   AdHocAgent 会把改动写进你的描述文件。
   参见 [AdHocAgent](#adhocagent) 和[编号表](#numbers-tables)。
3. **生成器，在云端。** 生成器是一个云服务。它不在你的计算机上运行。AdHocAgent 用你的个人易失 UUID 登录，并
   上传检查过的项目。生成器为每个主机生成代码，该主机的每种语言各一份。应申请，同一个生成器也可以作为你自己网络中的
   一台设备提供。使用这台设备时，你的描述和生成的代码都留在你的网络中。要申请这台设备，请在你的私有仓库中开一个
   issue。你在[注册](GETTING_STARTED.zh-CN.md#step-2-get-your-personal-volatile-uuid)时得到这个仓库。
4. **接收文件夹。** AdHocAgent 把生成的文件直接写到磁盘上的 `<output folder>/<description name>/` 中。
   这个文件夹的名字是去掉 `.cs` 的描述文件名。其中每种语言有一个文件夹（`InCS`、`InJAVA`、`InTS`）。
   每个语言文件夹中，每个主机有一个文件夹。参见[快速入门](GETTING_STARTED.zh-CN.md)。
5. **部署与智能合并。** AdHocAgent 把收到的文件复制进你的项目。一个 Markdown 文件，即*部署指令文件*，告诉它
   每个文件放在哪里。生成的文件包含**注入点**：存放你自己代码的标记区域。每次部署时，**智能合并**把你的代码
   移入文件的新版本。在部署覆盖或删除文件之前，AdHocAgent 会为这些文件制作备份副本，并生成恢复它们的脚本。
   参见[部署与智能合并](#deployment-and-smart-merge)。
6. **运行时。** 每个主机都是你的程序。你用生成的代码、AdHoc 运行时库和你自己的代码构建它。各主机通过它们的
   连接相互发送 pack。
   参见[运行时模型：每个方向一个缓冲区](#the-runtime-model-one-buffer-per-direction)。

描述发生变化时，再做一遍第 2 到第 5 步。在部署一次改动之前，你可以先看到它影响哪些主机。AdHocAgent
比较描述的两个版本，并写出影响报告。参见[演进协议](#evolving-a-protocol)。

<a id="the-model-from-the-project-down-to-the-bytes"></a>
### 模型：从项目到字节

一份描述容纳两样东西：

- 数据结构：pack 及其字段，
- 完整的网络拓扑：主机以及它们之间的连接。

描述的实体构成若干层。每一层你都写成一个 C# 构造。

![AdHoc 模型画成一架九层的梯子。从上到下，各层是项目、主机、连接、Actor、状态、分支、pack、字段和字节。每一级横档展示这一层是什么，以及声明它的 C# 构造。大多数构造取自下面的 Telemetry 示例：interface Telemetry、struct Sensor : Host、interface Link : Connects<Sensor, Collector>、interface Name : Actor 和 struct Idle { }。分支横档展示一个分支特性，它指名下一状态 Waiting 和 pack Sensor.Reading。下面几级横档展示 class Reading 和字段 short celsius 及其 MinMax (-40, 125)。字节横档是一条条带：先是线路 ID，然后是各字段。括号把横档分为三组：拓扑（项目、主机、连接）、对话（Actor、状态、分支）和数据（pack、字段、字节）。没有连接线把分支横档接到 pack 横档。取而代之的是两条止于 pack 横档的虚线箭头。一条箭头来自分支横档，标注“选择 pack”。另一条箭头来自主机横档，标注“声明 pack（或由项目声明）”。](docs/img/dev-01-model-layers.zh-CN.svg)

| 层         | 它是什么                                                                                                   | 声明为                                                                                              | 章节                                                                                                                                |
|:-----------|:-----------------------------------------------------------------------------------------------------------|:----------------------------------------------------------------------------------------------------|:------------------------------------------------------------------------------------------------------------------------------------|
| 项目       | 整个描述：一个系统及其所有部分的协议                                                                        | 命名空间中的一个顶层 `interface`                                                                    | [描述文件](#the-description-file)                                                                                                   |
| 主机       | 系统中的一个程序，连同其代码生成所用的语言                                                                  | `struct Name : Host`，直接写在项目中                                                                 | [主机、语言、生成的代码](#hosts-languages-generated-code)                                                                           |
| 连接       | 两台主机（一台左侧主机和一台右侧主机）之间的链路，以及两台主机通过它所说的一切                                 | `interface Name : Connects<Left, Right>`，直接写在项目中                                             | [连接](#connections)                                                                                                                |
| Actor      | 连接上一段独立的对话，拥有自己的状态机。多个 Actor 可以同时运行                                               | 写在连接体中的状态（连接自身的 Actor），或 `interface Name : Actor`                                   | [Actor、状态、分支](#actors-states-branches)、[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)                 |
| 状态       | 对话的一步：在这一步中每一方可以发送的 pack                                                                 | 一个携带分支特性的空 `struct`                                                                       | [Actor、状态、分支](#actors-states-branches)                                                                                        |
| 分支       | 在一个状态中：一方可以发送的 pack，以及它发送之后的下一状态                                                   | 状态上的一个特性：`[L____________<Next, Packs>]`、`[____________r<Packs>]` 等                        | [Actor、状态、分支](#actors-states-branches)                                                                                        |
| Pack       | 被发送和接收的单位                                                                                         | 项目中、主机中或另一个 pack 中的一个 `class`                                                        | [Packs](#packs)                                                                                                                     |
| 字段       | pack 内的一个类型化的值                                                                                    | 类的一个实例字段                                                                                    | [字段与类型](#fields-and-types)                                                                                                     |
| 字节       | pack 的线上形式：先是它的 id，然后是它的字段。字段的种类和声明顺序决定它的位置                                | 生成的                                                                                              | [值如何变成字节](#how-values-become-bytes)                                                                                          |

这架梯子不只是嵌套。pack 是数据。你在项目中或主机中声明它们，位于所有连接之外。分支*引用* pack：

- 被某个分支发送的 pack 是**可传输的**。它会得到一个**线路 ID**：在线上位于这个 pack 之前的数字。
- 没有任何分支发送的 pack 永远不会被单独发送。但它可以是另一个 pack 的字段的类型：

```csharp
class Address { string city; }               // 没有分支列出 Address：没有线路 ID，从不单独发送
class Order   { Address ship_to; }           // ……但它随每个 Order 一起传输

// 在一个连接中：
[L____________<Paying, Order>]               // Order 列在一个分支中：它得到一个线路 ID
struct Open { }
```

这份完整的描述包含所有层：

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface Telemetry                         // 项目
    {
        /// <see cref="InCS"/>
        struct Sensor : Host                           // 主机
        {
            public class Reading                       // pack，在 Sensor 主机中声明
            {
                [MinMax(-40, 125)] short celsius;      // 字段
                ulong                    time;         // 字段
            }
        }

        /// <see cref="InJAVA"/>
        /// <see cref="InTS"/>
        struct Collector : Host                        // 主机
        {
            public class Ack { }                       // 无字段的 pack
        }

        interface Link : Connects<Sensor, Collector>   // 连接：Sensor 是左侧主机，Collector 是右侧主机
        {
            [L____________<Waiting, Sensor.Reading>]   // 分支：左侧主机发送 Reading 并进入 Waiting
            struct Idle { }                            // 状态：第一个声明的状态是初始状态

            [____________R<Idle, Collector.Ack>]       // 分支：右侧主机发送 Ack 并回到 Idle
            struct Waiting { }
        }
    }
}
```

- `Telemetry` 是项目。
- `Sensor` 和 `Collector` 是主机。主机的文档注释指明它的语言。`Sensor` 的代码以 C# 生成。`Collector` 的
  代码以 Java 和 TypeScript 生成。
- `Reading` 和 `Ack` 是 pack。它们各自声明在发送它的主机中。`Reading` 有两个字段。`Ack` 没有字段：空 pack
  携带的信息就是它到达了。
- `Link` 是连接。`Sensor` 是第一个类型实参，是它的左侧主机。`Collector` 是它的右侧主机。
- `Idle` 和 `Waiting` 是状态。你直接写在连接体中的状态属于连接自身的 Actor。对话从第一个声明的状态 `Idle`
  开始。
- 状态上的特性是分支。下划线旁的字母指明一方：`L` 是左侧主机，`R` 是右侧主机。大写字母表示这次发送会把对话
  推进到另一个状态。第一个类型实参指名那个状态。小写字母表示状态不变。
- 在 `Idle` 中，`Sensor` 可以发送一个 `Reading`。然后对话进入 `Waiting`。在 `Waiting` 中，`Collector` 可以
  发送一个 `Ack`。然后对话回到 `Idle`。两台主机得到同一个状态机。分支只声明一方发送什么。在每个状态中，
  一方可以接收另一方在该状态下可以发送的 pack。
- 在线上，一个 `Reading` 是它的线路 ID，然后是它的两个字段。字段没有编号或标签。它的位置标识它。`celsius`
  的范围是 -40..125，即 166 个值。因此它占一个字节。
- 因为位置标识字段，同一种类字段的顺序是线上格式的一部分。如果你在已部署的 pack 中把 `float lat; float lon;`
  改成 `float lon; float lat;`，用旧描述构建的主机就会把经度读成纬度。AdHoc 如何分配位置，见
  [值如何变成字节](#how-values-become-bytes)。

AdHocAgent 第一次处理这个文件时，会把编号表写到 `interface Telemetry` 上方。它还会给 `Reading` 和 `Ack`
分配线路 ID（[编号表](#numbers-tables)）。

<a id="the-runtime-model-one-buffer-per-direction"></a>
### 运行时模型：每个方向一个缓冲区

在运行时，主机通过 AdHoc 运行时库的一种传输层打开连接：TCP、WebSocket 或 UDP。每个连接有两个缓冲区：
一个用于发送，一个用于接收。你的代码在创建传输层时设定它们的大小。所有 pack 的所有字节都经过这两个
缓冲区。运行时从不分配与 pack 等大的缓冲区，发送和接收都不分配。唯一的例外是你让运行时捕获一个收到的
pack 用于广播（[一个 pack 到多条连接](#one-pack-to-many-connections)）。

![运行时的一台主机，分三层。顶层，你的代码用 pack 调用 send，并把代码写进注入点。注入点是生成的 Actor 类和状态类中的小槽。中层是生成的代码：连接及其 Actor 和状态、一个发送队列、一个发送器和一个接收器。底层是运行时库：套接字，以及传输层，它带有一个发送缓冲区和一个接收缓冲区，各为 bufferSize 字节。一条发送循环从套接字开始，套接字请求字节。循环经过发送器，然后回到套接字。发送器把队首 pack 的 id 和字段写入发送缓冲区。一条接收循环从套接字进入接收缓冲区，然后经过接收器，到达 Actor 的状态和你的代码。接收器就地消费字段。在通往对端主机的线上，一个大 pack 被切成缓冲区大小的块。一条注解说明：这条路径上的常驻内存是每个连接两个缓冲区和少量状态，对所有大小的 pack 都一样。pack 对象、送达日志和编解码上下文另计。](docs/img/dev-01-runtime.zh-CN.svg)

<a id="sending-the-transport-pulls-the-bytes"></a>
#### 发送：传输层拉取字节

调用 `send` 并不会序列化 pack。`send` 把 pack 放入连接的发送队列，然后返回：

- `true`：pack 已在队列中。
- `false`：连接已关闭或即将关闭，或其队列已满。这个 pack 不会被发送。

字节在之后才产生，即套接字能接收它们的时候。这时连接的**发送器**把 pack 的 id 和字段直接写进发送缓冲区，
一次一个缓冲区。在此之前，队列持有的是你的对象本身，而不是副本：

```csharp
// AdHoc 自身协议的 Login pack，从一个拿到了 transmitter 的处理器中发送
var login = new Agent_.Login { uuid_hi = hi, uuid_lo = lo };
if( !transmitter.send(login, conn) ) { /* 未入队：连接正在关闭或其队列已满 */ }

// ✗ 不要：login.uuid_lo = 0;  - 字节可能还没写出，改过的值可能被发出去
// ✓ 应该：为下一次发送创建一个新的 pack 对象
```

要了解何时可以修改已发送的对象或再次使用它，见
[带类型的 pack 的扇出](#fan-out-of-a-typed-pack-one-object-many-queues)。

**绝不要忽略 `false`。**它最常见的含义是队列已满（[`[SendQueue]`](#the-size-of-the-sending-queue-sendqueue)：默认 128 个槽
位，TypeScript 和 Dart 中为 32 个）。有时正确的做法是在循环中等待，直到队列有空闲槽位。连接关闭时，停止等待。但只能在你
自己的线程中这样做，绝不要在处理器中这样做。在许多运行时中（Java、TypeScript、没有操作系统的主机），运行连接处理器的线程同
时也发送这个连接的字节。等待空闲槽位的处理器就是在等待它自己，进程会因此挂起。

**成批涌现的 pack 作为一个 pack 发送。**有些事件会一下子产生大量 pack：玩家传送到人群中、客户端带着一千个订阅重新连接、一
次扫描发现许多变化。不要把这样的一大批 pack 逐个交给 `send`，也不要为罕见的峰值加长队列。在设计协议时找出这类事件，并声明
一个 pack，把整批内容装进它的集合里，每种条目一个数组：

```csharp
class Mob    { int id; float x; float y; float z; }
class Player { int id; float x; float y; float z; string name; }

class EntitiesShown                    // 一个客户端在一个 tick 中新看到的所有实体
{
    [D(4096)] Mob[,,]    mobs;         // 每种条目一个数组
    [D(256)]  Player[,,] players;
}
```

这个 pack 在队列中只占一个槽位，它的 ID 也只发送一次。无论它多大，都和其他 pack 一样，分批经过发送缓冲区。

<a id="receiving-bytes-are-consumed-where-they-land"></a>
#### 接收：字节在落地处被消费

接收一侧以同样的方式工作，只是方向相反。连接的**接收器**在字节到达时直接从接收缓冲区解码字段。它不等
整个 pack 到齐。如果 pack 比缓冲区长，接收器分多次读取来解码它。每次读取都再次使用同一个缓冲区。

目的地可以示意它不能再接收字节，例如一个已满的流数据汇。这时传输层不再读取套接字，直到目的地又能接收
字节为止。未读的数据等在网络里，而不是内存里。

<a id="memory-on-the-serialization-path"></a>
#### 序列化路径上的内存

在从你的 pack 到套接字、再从套接字到你的 pack 这条路径上，一个连接的常驻内存是：

- 一个发送缓冲区，
- 一个接收缓冲区，
- 序列化器和解析器的少量状态。

pack 的长度不改变这一点。对没有大小上限的 `Stream` 字段也是如此。一个 1 GB 的 blob、一个永不停歇的实时
数据流，以及由中间主机中继的视频，都经过同样的两个缓冲区（[流](#streams)）。因此，一个 pack 可以大于两台
主机中任一台的内存。只有当 pack 的主体放在 `Stream` 字段中或放在抽象 pack 中时，才可以这样。在抽象 pack
中，你的代码逐段产生和消费值。

这条路径之外的内存，你必须自己计算：

- 生成为类的 pack（*具体*实现）是一个对象。它持有其字段的值。
- 带保证送达的连接会保留一份已发送 pack 的日志，直到对端确认它们。日志最多可增长到
  `resumable_megabytes`（默认 100 MB）。参见[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)。
- 压缩阶段和加密阶段各自保留自己的上下文。参见[变换链](#transform-chains)。
- 为广播而捕获的收到 pack 会作为一整段数组留在内存中，直到最慢的订阅者把它发出。参见
  [一个 pack 到多条连接](#one-pack-to-many-connections)。

运行时再次使用套接字缓冲区，并且不分配与 pack 等大的数组。因此，垃圾回收器没有每个 pack 的大额分配要回收。

<a id="the-socket-buffer-size"></a>
#### 套接字缓冲区大小

缓冲区大小是传输层构造函数的一个实参。在 C# 运行时中，默认值是 1024 字节。这一个值设定传输层打开的每个
连接的两个缓冲区。每个 pack，无论大小，都按份经过这个大小的缓冲区。

> [!WARNING]
> **不要把缓冲区设得小于 256 字节。各传输层不检查这个下限。** 有些值必须在缓冲区的一次填充中放下。例如，
> 可空 `Int128` 集合一次写入 129 字节。✗ `bufferSize` 为 `128` · ✓ `256` 或更大（1024 是 C# 的默认值）。

一个生成的 C# demo 按如下方式创建它的传输层：

```csharp
// 监听侧：每个接受的连接使用 512 字节的发送和接收缓冲区
var server = new Network.TCP.Server("Server name",
                                    CommunicationChannel.Connection.NewWebSocketConnection,
                                    Network.TCP.onFailurePrintConsole,
                                    512,                                // bufferSize
                                    100,                                // 待处理连接的积压数
                                    null,                               // 默认监听套接字
                                    IPEndPoint.Parse("127.0.0.1:1234"));

// 拨号侧：1024 字节缓冲区
var client = new Network.TCP.WebSocket.Client<CommunicationChannel.Connection>("My Client Name",
                                    connection => new CommunicationChannel.Connection(connection),
                                    Network.TCP.onFailurePrintConsole,
                                    1024);                              // bufferSize
```

更大的缓冲区在每次系统调用中搬运更多字节。因此，进入内核的调用更少。缓冲区大小不改变一个 pack 能装下
什么。小缓冲区（小到 256 字节）适合内存很少或连接很多的主机。1 GB 的 pack 照样能经过它。常见范围是几千
字节（1-8 KB）。AdHocAgent 到生成器的连接使用 1024 字节。

<a id="threads-the-receive-loop-and-the-transmit-loop"></a>
#### 线程：接收循环与发送循环

运行时把连接的每个方向作为一个事件序列来处理：

- 接收一侧处理到达的 pack 和接收超时。
- 发送一侧处理外发的 pack 和发送超时。

在同一方向内，运行时一次处理一个事件。每个事件运行到结束，下一个事件才开始。因此，同一侧的处理器从不
相互竞争，它们拥有的状态不需要锁。两个方向可以同时在不同线程上运行。你唯一必须协调的状态，是接收处理器
和发送处理器共享的状态。

你的处理器在这些循环上运行。如果一个处理器阻塞，它所在的方向就完全停住。一个传输层的各连接共享运行这些
循环的线程。因此，一个阻塞的处理器也会拖慢其他连接。在 Java 运行时中，这些线程是一个 `Engine` 的循环：
每个循环是一个线程，带一个 selector。如果你不给 TCP 或 WebSocket 传输层传入自己的 `Engine`，监听的传输层
为每个 CPU 得到一个循环。拨号的传输层得到一个循环。把耗时的工作交给另一个线程，并把结果作为一个新 pack
发送：

```csharp
// 一个收到的 pack 的处理器（AdHocAgent 自己的处理器就是这种形式）
Actor0.State.Project.OnReceiveD.Server_Progress.handlers += (pack, conn, actor) =>
{
    // ✗ 不要：Thread.Sleep(5000)、一次数据库查询、一次文件读取 - 整个接收方向都在等待
    // ✓ 应该：TaskProgress.show(pack);                  - 只做短小的工作
    //          Task.Run(() => { /* 耗时的工作，然后把结果作为一个新 pack 发送 */ });
};
```

完整的线程模型见 [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)。

<a id="generated-code-and-your-code-at-runtime"></a>
#### 运行时的生成代码与你的代码

一个主机的程序有四部分：

| 部分                                | 它装的是什么                                                                                                                                                                   | 由谁编写                                    |
|:------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|:--------------------------------------------|
| 生成的代码（`gen`） | pack 及其序列化器和解析器、带发送器和接收器的连接类、带状态和 pack 分发的 Actor、常量                                                                                           | 生成器。每次生成都替换它                     |
| 运行时库（`lib`） | 主机所用的那部分运行时库：例如 TCP 传输层、缓冲区、集合、压缩和加密算法。主机不用的部分不在 `lib` 中                                                                              | AdHoc。原样复制，不做改动                    |
| 你在注入点中的代码                  | 在生成文件的标记区域中：一个收到的 pack 对这个 Actor 意味着什么、Actor 进入一个状态时启动什么、一次超时做什么                                                                     | 你。智能合并保留它                           |
| 你在生成代码周围的代码              | 创建传输层、建立连接并发送 pack 的代码，以及你自己的数据结构                                                                                                                      | 你                                          |

注入点是生成的文件中属于你的一个区域。这个示例取自 AdHoc 自己所用协议的生成 C# 代码。这里，AdHocAgent
从服务器接收 `Info` pack：

```csharp
case Agent.Server_.Info.__id_:
    actor.OnNewState(conn, CLOSE_.ONE);     // 生成的：状态机已前进
#region> Info OnReceived Event
    // 你的代码：在这里收到 Info 意味着什么
#endregion> ĀĄÿĀĄ.OnReceivedEvent
    // ... 生成的代码继续
```

在你的代码运行之前，生成的分发会把 Actor 推进到下一状态。`#region>` 与 `#endregion>` 之间的行是你的。
`#endregion>` 之后的字符标识这个区域。部署靠它们在文件的下一个版本中重新找到你的代码。注入点、生成的块
和备份如何工作，见[部署与智能合并](#deployment-and-smart-merge)。

<a id="reusing-packs-pool"></a>
#### 复用 pack：`[Pool]`

一个程序如果多次发送或接收同一种 pack，就会产生大量垃圾。例如，为每个观看者发送一个数据 pack。把 `[Pool]` 放在这个 pack 上。生成的代码就会保留空闲实例，并把它们再次发出去。`[Pool]` 在 AdHoc 的所有语言中都有效。

```csharp
[Pool]
class ViewerData
{
    string? name;
    long    time;
}
```

带池的 pack 有三种操作：

- **acquire** 从池中取出一个空闲实例。如果没有空闲实例，它就创建一个新实例。
- **release** 归还一个实例。参数为 `null` 时什么也不做。
- **copy** 在池中的一个实例里制作 pack 的完整副本：嵌套 pack、数组、列表、map 和 set 也会被复制。

| 语言 | Acquire 和 release | 注入点 |
|---|---|---|
| Java、C#、TypeScript、Swift | `ViewerData.__Acquire()`、`ViewerData.__Release( pack )` | pack 的类中的 `ViewerData Pool` |
| Go | `ViewerData__Acquire()`、`ViewerData__Release( pack )`；池是 `ViewerData__pool__` | `ViewerData Pool` |
| Dart | `ViewerData.$_Acquire()`、`ViewerData.$_Release( pack )`（以 `__` 开头的名称对它所在的文件是私有的） | `ViewerData Pool` |
| C++ | `ViewerData::__Acquire()`、`ViewerData::__Release( pack )` | `gen/__/ViewerData.hpp` 中的 `ViewerData Pool` |
| C | `…ViewerData·__Acquire()`、`…ViewerData·__Release( pack )`，使用 pack 的完整 C 名称 | `gen/__/ViewerData.c` 中的 `ViewerData Pool` |
| Rust | `ViewerData::__Acquire()` 返回一个 `Ref<ViewerData>`；`ViewerData::__Release( pack )`，或丢弃（drop）该 `Ref` | 主机文件中的 `ViewerData Pool` |
| Python | `ViewerData.__Acquire__()`、`ViewerData.__Release__( pack )` | 主机的 `__init__.py` 中的 `ViewerData Acquire` |

##### 初始值

AdHoc 没有字段的默认值。新 pack 中每个带 `?` 的字段为 `null`。其他每个字段在其存储中为零，而你读到的值可能不同：带 `[MinMax(-20, 40)]` 的字段此时读出 `-20`。如果你的程序需要别的初始值，请在 **acquire** 中设置：

- Java、C#、TypeScript、Go、Dart、Swift、C、C++：在 `__Acquire` 中的 `return` 之前添加你的代码行。
- Rust：在 `__Acquire` 中把 `__pack` 设为可变，然后设置字段。
- Python：在区域 `<Pack> Acquire` 中编写 Python 代码，例如 `pack.time = 7`。

```python
def _acquire_ViewerData( pack: "ViewerData" ) -> None:
    """设置取出的 ViewerData 的初始值。"""
    #region> ViewerData Acquire
    pack.time = 7
    #endregion> ....PoolAcquire
```

主机默认的 `_Allocator` 从池中取出每个带 `[Pool]` 的收到的 pack，所以你在 acquire 中的代码对收到的 pack 也会执行。随后来自线路的数据会覆盖这些字段。不要指望初始值在收到的 pack 中保留下来。

##### 自动归还

生成器把释放带池 pack 的代码放进该 pack 两个事件的注入点：pack **收到**之后，以及**发送**之后。这段代码在同一位置的你的代码之后运行。你可以编辑它或删除它。

**处理器不保留收到的带池 pack。**它只读取数据。要保留 pack，请制作副本：

| 语言 | 复制 | 自动 release 所在位置 |
|---|---|---|
| Java、C# | `pack.__Clone()` | `OnReceived` 和 `OnSerialized` 事件区域中的一个块；当所有处理器都返回后执行 release |
| TypeScript | `pack.__Clone()` | `OnReceived` 和 `OnSerialized` 事件区域中的一个块 |
| Dart | `pack.$_Clone()` | 同上 |
| Go | `ViewerData__Clone( pack )` | 同上；状态变化之后，是 `OnActivate` 之后的一个区域 |
| Swift | `pack.clone()` | 区域 `<Pack> OnReceived Release` 和 `<Pack> OnSerialized Release`，以及 `unsent` 中 |
| C | `…ViewerData·__Copy( pack )` | 连接的区域 `Receiver.Release`、`Transmitter.serialized.Release`、`Transmitter.unsent.Release` |
| C++ | `ViewerData::__Copy( pack )` | 同上 |
| Rust | `pack.__Clone()`（返回一个 `Ref`） | `OnReceived Event` 和 `OnSerialized Event` 区域中的块；`send_…` 接收该 `Ref` |
| Python | `pack.clone()` | 主机的 `__init__.py` 中的区域 `<Pack> OnReceived` 和 `<Pack> OnSerialized` |

你制作的副本属于你：不需要时释放它。

**不要把收到的实例直接转发。**当发送队列还持有它时，它就回到了池中。请发送副本。

**接收时，组不需要你做任何事。**到达组地址（`[Multicast]`、`cast`）的 pack 在所有成员处理完之后归还一次，组中没有成员时也是如此。成员不保留它：而是复制它。你用 `cast` 发送的 pack 和用 `send` 一样，在发送之后回来。在 Rust 和 Swift 中，这类 pack 的接收块只包含一条注释：接收过程本身就归还了 pack。

**一个实例，一次发送。**自动 release 是为一次发送设计的。如果你把一个实例发送到多个连接（包括遍历 `[Grouped]` 组的成员时），或者再次发送它，请删除该块并自己统计所有者。最后一个所有者释放 pack。

**要把收到的 pack 转发到许多连接，请使用内置的 [Broadcaster](#broadcast-of-a-received-pack-the-bytes-captured-once)。**它只捕获一次收到的字节，统计还有谁需要发送它们，并能与 `[Pool]` 配合：收到的实例照常回到它的池。让该 pack 的工厂返回一个从 acquire 取得的实例，并且不要自己释放它。

**并非每个 pack 都会自己回来。**如果 `send` 返回 `false`，pack 仍然属于你（Swift：`send` 会消费它）。未发送就被丢弃或接收时被拒绝的 pack 并不总是被释放：在 Java、C#、TypeScript、Go、Dart 中由垃圾回收器回收。你用 acquire 取出但从未发送的 pack 属于你。

**C 和 C++：只发送来自池的 pack**（acquire 或 copy）。release 代码会把静态或局部的 pack 当作堆上的 pack 并释放它，程序会崩溃。

**Python：**`send` 会复制 pack。自动 release 释放那个副本；你自己的实例要由你释放。

没有 `[Pool]` 的 pack 没有任何这些规则。

##### release 做什么

release 把实例恢复为新 pack 的状态，然后放入池中。上一次使用的任何值都不会保留可见。池保存 32 个实例。

| 语言 | 字符串和数组的内存 | 带 `[Pool]` 的嵌套 pack | 第二次 release |
|---|---|---|---|
| Java、C#、TypeScript、Go、Dart、Swift | 引用被重置，对象由垃圾回收器或 ARC 回收 | 回到它们自己的池，数组和列表的条目也是如此 | **检测不到** |
| C | 静态位置**保留**字符串、数组、map 和 set 的缓冲区，按值持有的嵌套 pack 的缓冲区也保留 | 按值持有的留在所有者中 | panic，仅在 AddressSanitizer 下 |
| C++ | 只有**不带** `?` 的数组、map 和 set 保留其内存；`std::optional` 字段被释放 | 按值持有的留在所有者中 | panic，仅在 AddressSanitizer 下 |
| Rust | 只有**不带** `?` 的 `String` 和 `Vec` 字段保留其容量 | 是所有者的值，随所有者一起重置 | 无法编译 |
| Python | 实例的 C 内存被释放 | 是所有者内部的值，没有自己的对象 | 被忽略 |

细节：

- **C：**有些内存总是被释放：多维数组、装箱（boxed）的 pack、定长列表，以及 map 的备用键和值。
- **C、C++、Rust：**这 32 个位置是**静态内存**（`.bss`）。没有 `[Pool]` 时，pack 的 arena 有一个静态位置，并且已经重用该位置及其内存。因此 `[Pool]` 不会让这些语言的程序变小。它使 32 个 pack 可以在不使用堆的情况下同时借出。在微控制器上，添加该特性之前请计算 32 个实例的大小。当 32 个位置全部借出时，下一个实例来自堆，release 会释放它。
- **C、C++：**`_Allocator` 的 `arena_new_<Pack>` 和 `arena_free_<Pack>` 调用 acquire 和 release。带池的 pack 在 `_Allocator` 中没有 `arena_<Pack>` 成员。
- **Rust：**你的清理代码写在 `__Released` 中，它对每个实例执行一次，在 `__Release` 或 drop 时。
- **Python：**对嵌套 pack 的视图，release 抛出 `TypeError`；当 pack 的某个数组处于导出状态时，抛出 `BufferError`。

##### 规则

- `[Pool]` 没有参数。
- `[Pool]` 只能用在普通 pack 上。在 Value Pack、枚举和常量集上，AdHocAgent 会拒绝它。空 pack 没有要重置的字段，所以生成器忽略这个特性。
- 以[抽象（`-`）](#abstract---your-code-holds-the-data)方式持有某个 pack 的主机没有它的池：数据由你的代码持有。

> [!WARNING]
> 每个实例只归还一次。在大多数语言中，池检测不到第二次 release，也检测不到 release 之后的使用。这时两个所有者会同时拿到同一个实例。

要获得部分保护，请在 pack 的类中为你的代码添加一个标记字段，例如 Java 中的 `boolean free`。`__Acquire` 把它设为 `false`。`__Release` 检查它是 `false`，并在最后把它设为 `true`。这能发现在实例再次离开池之前发生的第二次 release。如果另一个所有者在这期间已经取走了实例，它就帮不上忙。

##### 编辑生成的块

池、acquire 和 release 是注入点中的**一个生成的块**。下面是上述 pack 在 Java 中这个块的代码（有删节）：

```java
public static final Pool< ViewerData > __pool__ = new Pool<>( 5, ViewerData::new );

public static ViewerData __Acquire() {
    final ViewerData __pack = __pool__.acquire();
    return __pack;
}

public static void __Release( ViewerData pack ) {
    if( pack == null ) return;
    pack.name = null;
    pack.time = (long)0;
    __pool__.release( pack );
}
```

请在你的项目中按你的程序修改这个块。智能合并保留你的编辑（[注入点内部的生成的块](#generated-blocks-inside-injection-points)）。你可以改变：

- 池的类型，改为任何扩展此 pack 的 pack，
- 工厂（Java 中的 `ViewerData::new`），
- 位置的数量（在 Java 中，数字 `5` 是 2 的幂：2^5 = 32 个位置），
- 清理的每一行，或添加代码：例如，在清理开始之前，保留实例的一部分供下次使用。

在 Python 中，没有生成的块，位置数量是固定的。区域 `<Pack> Acquire`、`<Pack> OnReceived` 和 `<Pack> OnSerialized` 属于你。

<a id="what-adhoc-generates-for-each-host"></a>
### AdHoc 为每个主机生成什么

对于每个主机，AdHoc 为主机声明的每种语言生成一个文件夹。例如，对于上面的 `Telemetry` 描述，接收文件夹中
有 `InCS/Sensor/`、`InJAVA/Collector/` 和 `InTS/Collector/`。每个主机文件夹包含：

| 主机文件夹中       | 它是什么                                                                                                                                       | 部署                       |
|:-------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------|:---------------------------|
| `gen/`             | 此主机的生成的协议代码                                                                                                                         | 总是，随主机文件夹          |
| `lib/`             | 此主机所用的那部分 AdHoc 运行时库，用此主机的语言                                                                                              | 总是，随主机文件夹          |
| `LICENSE-GRANT.md` | 生成的代码和库的许可条款                                                                                                                       | 总是，随主机文件夹          |
| `demo`             | 主机的骨架：你必须编写的方法、配置好的传输层和发送 pack 的代码。C# 中是 `demo.cs`，TypeScript 中是 `demo.ts`，Java 中是一个 `demo/` 文件夹，Python 中是 `demo.py`，Dart 中是 `demo.dart`，Rust 中是 `demo.rs`，Go 中是 `main.go`，C++ 中是 `demo.cpp`，C 中是 `demo.c`，Swift 中是 `app/demo.swift` | 仅在你要求时               |
| 项目文件           | 把主机文件夹构建为独立项目的文件：`Project.csproj`、`package.json`、`tsconfig.json`、`bundle.mjs`                                               | 仅在你要求时               |

demo 展示如何使用生成的代码。它能编译，但不必一直运行到底。demo 也展示在其中无法运行的调用。有两种特殊
情况：

- **向虚拟连接的承载连接拨号的主机。** 它的 demo 通过承载连接的一条隧道，在虚拟连接上发送。它在拿到承载
  连接的那个处理器中这样做，此时承载连接已建立。如果虚拟连接只有一条隧道，这条隧道就是 `connection.<V>`，
  即承载连接的一个成员。在 Python 中：`send_ViewerToServer( connection.ViewerToServer )`。
- **中继主机。** 它的 demo 在区域 `Tunneling` 中展示一条示例路由（在 Python 中，是 `route( handler )` 设置的
  路由）。

“部署”的含义，以及如何要求这些可选项，见[部署与智能合并](#deployment-and-smart-merge)。

对于每个主机和每种语言，生成器以两种形式之一生成 pack：

- **具体** pack 是一个持有其字段值的类。你创建对象、填充它、发送它。
- **抽象** pack 是一个由你自己的类型实现的接口。生成的代码序列化时，逐字段从你的对象读取值。它解析时，
  把收到的值写入你的对象。它不创建自己的中间对象。

你按主机、语言和 pack 选择形式（[主机、语言、生成的代码](#hosts-languages-generated-code)）。

AdHocAgent 自己就使用这两种形式。在它生成的 C# 代码中，它发给服务器的 `Login` pack 是一个类。`Project`
pack 把你的描述的解析模型带给生成器。它是一个接口，AdHocAgent 的模型类实现这个接口。

<a id="target-languages-of-adhoc"></a>
### AdHoc 的目标语言

主机用其文档注释中的**语言标记**指明它的语言。生成器为每种有标记的语言生成代码：

| 标记      | 语言       |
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

标记的语法及其实现修饰符，见[主机、语言、生成的代码](#hosts-languages-generated-code)。

<a id="glossary-of-adhoc-terms"></a>
### AdHoc 术语表

| 术语                         | 含义                                                                                                                                                 | 章节                                                                  |
|:-----------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------|:----------------------------------------------------------------------|
| description                  | 声明一个项目的 C# 源文件（一个或多个） | [描述文件](#the-description-file)                                     |
| project                      | 命名空间中的顶层 C# 接口，每个文件一个。第一个文件中的是根项目                                                                                        | [描述文件](#the-description-file)                                     |
| host                         | 系统中的一个程序：`struct Name : Host`                                                                                                                | [主机、语言、生成的代码](#hosts-languages-generated-code)             |
| language marker              | 主机文档注释中的 `<see cref="InCS"/>` 及其他标记。每个标记指名一种语言，主机的代码以这种语言生成                                                        | [主机、语言、生成的代码](#hosts-languages-generated-code)             |
| concrete / abstract          | 生成代码中 pack 的两种形式：持有字段值的类，或由你的代码实现的抽象类型                                                                                 | [主机、语言、生成的代码](#hosts-languages-generated-code)             |
| pack                         | 被发送、接收或存储的数据单位：描述中的一个 `class`                                                                                                    | [Packs](#packs)                                                       |
| field                        | pack 的一个类型化的值。在线上，标识它的是它的位置，而不是编号。如果你交换同一种类的两个字段，线上格式就会改变                                            | [字段与类型](#fields-and-types)                                       |
| constants container          | 一个只装常量、从不被发送的声明                                                                                                                       | [常量与枚举](#constants-and-enums)                                    |
| Value Pack                   | 字段能装进 64 位的 pack，生成为单个基元值                                                                                                             | [值如何变成字节](#how-values-become-bytes)                            |
| Pack Set                     | 由 pack、作用域、过滤器和排除构建的 pack 集合：`_<...>`、`X<...>`                                                                                     | [Pack Set](#pack-sets)                                                |
| connection                   | 两台主机之间的类型化链路：`interface Name : Connects<Left, Right>`                                                                                    | [连接](#connections)                                                  |
| left host / right host       | 连接的第一台和第二台主机。分支名中的字母 `L`/`l` 与 `R`/`r` 指代它们                                                                                  | [连接](#connections)                                                  |
| actor                        | 连接上一段独立的对话，拥有自己的状态机                                                                                                                | [Actor、状态、分支](#actors-states-branches)                          |
| state                        | 带分支特性的空结构体：对话的一步                                                                                                                      | [Actor、状态、分支](#actors-states-branches)                          |
| branch                       | 状态上的一个特性：一方在该状态可发送的 pack，以及下一状态                                                                                              | [Actor、状态、分支](#actors-states-branches)                          |
| transmittable pack / wire id | 被某个分支发送的 pack / 在线上位于它之前的编号                                                                                                       | [编号表](#numbers-tables)                                             |
| numbers tables               | AdHocAgent 维护在项目接口上方的两段文档注释。它们保存各实体的身份编号                                                                                 | [编号表](#numbers-tables)                                             |
| transmitter / receiver       | 生成的对象：把连接发送的字节写入发送缓冲区，并从接收缓冲区读取收到的字节                                                                                | [运行时模型](#the-runtime-model-one-buffer-per-direction)             |
| socket buffer                | 每个连接一个发送缓冲区和一个接收缓冲区。大小由你选择                                                                                                  | [运行时模型](#the-runtime-model-one-buffer-per-direction)             |
| session                      | 一段对话：它失去套接字时，会在新的套接字上继续                                                                                                       | [会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)              |
| `Stream`, `File`             | 经套接字缓冲区承载任意长度原始字节的字段类型                                                                                                         | [流](#streams)                                                        |
| transform chain              | pack、字段或连接的字节所经过的阶段（压缩、加密算法、你自己的阶段）                                                                                     | [变换链](#transform-chains)                                           |
| trim                         | 一个特性（`ToStream`、`FromStream`、`Stream<To, From>`），让某一连接的一侧把载荷作为原始字节而非类型化对象持有                                        | [Trim](#trims)                                                        |
| virtual connection / relay   | 没有直接链路的主机之间的连接。中继主机承载它：它们向前发送它的字节，但不读取这些字节                                                                     | [虚拟连接与中继](#virtual-connections-and-relays)                     |
| multiplexer                  | 一个服务多个连接的监听端口。每个套接字的第一个字节，即拨号主机的 mux id，标识连接                                                                           | [多路复用](#multiplexing)                                             |
| AdHocAgent                   | 命令行工具：检查、上传、接收、部署                                                                                                                    | [AdHocAgent](#adhocagent)                                             |
| received folder              | `<output folder>/<description name>/`（去掉 `.cs` 的文件名）：生成的文件到达的地方                                                                      | [AdHocAgent](#adhocagent)                                             |
| deployment instructions file | 一个 Markdown 文件，它说明把收到的文件放到你项目中的什么位置                                                                                          | [部署与智能合并](#deployment-and-smart-merge)                         |
| injection point              | 生成的文件中存放你的代码的标记区域                                                                                                                   | [部署与智能合并](#deployment-and-smart-merge)                         |
| smart merge                  | 把你在注入点中的代码移入新生成文件的部署步骤                                                                                                         | [部署与智能合并](#deployment-and-smart-merge)                         |

---

<a id="the-description-file"></a>
## 描述文件

*流程：**描述** → AdHocAgent → 生成器 → 生成的代码 → 部署 · 模型：**项目** → 主机 → 连接 → Actor → 状态 → 分支 →
pack → 字段*

协议描述是 .NET 项目中的一个普通 C# 源文件。C# 就是描述语言。你的 IDE 和 C# 编译器检查语法和对 AdHoc
类型的所有引用。然后 AdHocAgent 检查 AdHoc 的规则。

本章讲文件本身：

- 如何声明项目，
- C# 构造如何成为 AdHoc 实体，
- 你可以使用哪些名字，
- 注释会怎样，
- AdHocAgent 在文件顶部维护的编号表。

每个实体都有自己的章节。下面的映射表链接到这些章节。

![一个描述文件的解剖结构，以嵌套方框表示。文件以 using org.unirail.Meta 开始，并包含一个命名空间，命名空间是必需的。在命名空间中，一条虚线条带标记了 AdHocAgent 在项目之前写入的编号表。在条带下面，项目接口包含四个上下排列的区域。第一个区域包含类，即 pack。其中一个类在另一个类之中。第二个区域包含两个实现 Host 的 struct，即主机。每个主机有自己的语言标记，其中一个主机有自己的 pack。第三个区域包含一个不带接口的 struct 和一个枚举，它们持有常量。第四个区域包含一个实现两个主机的 Connects 的接口，即连接。连接中有两个带分支特性的状态 struct，以及一个带有自己状态的 Actor 接口。标有“选择”的虚线箭头从每个状态的分支指向连接之外的一个 pack。第一个状态的箭头指向项目中的 pack。第二个状态的箭头指向主机中的 pack。侧边标签注明每个区域对应的章节。](docs/img/dev-03-description-anatomy.zh-CN.svg)

<a id="a-description-is-compiled-c"></a>
### 描述是被编译的 C#

每个描述文件都以这一行开头：

```csharp
using org.unirail.Meta;
```

它导入 AdHoc 的词汇：`Host`、`Connects<L, R>`、分支特性、语言标记 `InCS`、`InJAVA`、`InTS`、字段特性和
内置类型。AdHocAgent 通过这些类型在 `org.unirail.Meta` 命名空间中的全名找到它们。因此，它们必须来自这个
命名空间：

- 在你的 IDE 中，来自 `Meta.cs` 或 `AdHocAgent.dll`，
- AdHocAgent 运行时，来自它自己的副本（[快速入门](GETTING_STARTED.zh-CN.md)）。

AdHocAgent 用 C# 编译器（Roslyn）把描述文件与它用到的其他文件一起编译。警告是关闭的。如果出现 C# 编译错误，
运行会带着编译器的消息停止，这发生在 AdHocAgent 检查 AdHoc 规则之前。你的 IDE 会在你输入时显示同样的
错误。如果编译没有错误，AdHocAgent 把编译后的声明读作 AdHoc 实体，并检查每个实体的规则。本手册在每个
实体的小节中给出这些错误。

C# 的访问修饰符在描述中没有意义。凡是 C# 接受它们的地方，AdHocAgent 都忽略它们。`public ulong timestamp;`、
`private float x;` 和 `ulong timestamp;` 声明的是同一种字段。`public class` 与 `class` 声明的是同一个 pack。

<a id="the-project-interface"></a>
### 项目接口

**项目**是命名空间顶层的一个 C# `interface`。命名空间是必需的：它会成为生成代码的根命名空间（或包）。

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface MyProject
    {
        // 描述：pack、主机、连接、...
    }
}
```

文件级命名空间的作用相同。它去掉一层花括号和缩进：

```csharp
using org.unirail.Meta;

namespace com.my.company;

public interface MyProject
{
    // 描述：pack、主机、连接、...
}
```

这两个骨架展示文件的形状。它们是合法的 C#，但还不是能生成代码的描述。项目至少需要一条连接，连接至少需要
一个状态。不做改动时，每个骨架都会使运行停止，并显示“The description declares no connection, so there is nothing to generate.”（退出码 45）。

最小的完整项目有一个 pack、两个主机和一条带一个状态的连接：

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

`_____lr_____` 是两侧共用的分支。在 `Start` 中，每台主机都可以发送 `Sample`，并且状态不变。pack 的名字是
`Sample`，不是 `Endianness`。如果 pack 与项目同名，它在生成的代码中会得到一个改过的名字（见
[描述实体的命名规则](#naming-rules-for-description-entities)）。[快速入门](GETTING_STARTED.zh-CN.md)中的
init 模板也是一个完整的第一个项目。

AdHocAgent 报告以下关于项目本身的错误：

| 情况                                | 会发生什么                                                                                                                        |
|:------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------|
| 文件中没有顶层接口                  | 停止：“… declares no project. A project is a top-level interface in a namespace … Run AdHocAgent without arguments in an empty folder to get a template to start from.”                   |
| 项目在命名空间之外                  | 停止：“A project is declared inside a namespace, and these are not: …”，然后是“Put each of them into a namespace - the namespace of its generated code” |
| 根项目没有任何连接                  | 停止：“The description declares no connection, so there is nothing to generate.”（退出码 45） |

AdHocAgent 保留命名空间上的文档注释。它把这段注释放在项目的文档之前，两者都进入生成的代码。

<a id="several-projects-in-one-description"></a>
### 一份描述中的多个项目

每个顶层接口都是一个项目。命令行中第一个文件的项目是**根项目**。只有根项目的主机会得到生成的代码。其余
项目是库。根项目可以扩展其中一个或多个（`MyProject : Shared1, Shared2`），并从中取用实体：

```csharp
// MyProject.cs - 根项目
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
// Shared.cs - 库项目
using org.unirail.Meta;

namespace com.my.company
{
    public interface Shared
    {
        class Reading { float value; }
    }
}
```

把这些文件这样交给 AdHocAgent：`AdHocAgent MyProject.cs Shared.cs`。在第一个参数之后，AdHocAgent 接受更多
`.cs` 文件，或一个 `.csproj`。AdHocAgent 只编译描述用到的文件，因此参数中的其他文件没有影响
（[AdHocAgent](#adhocagent)）。顺序很重要：

```shell
AdHocAgent MyProject.cs Shared.cs     # ✓ MyProject 是根项目：生成它的主机
AdHocAgent Shared.cs MyProject.cs     # ✗ Shared 是根项目；它没有连接，因此本次运行以退出码 45 停止
```

一个文件只放一个项目。如果一个文件声明了多个项目，运行以退出码 2 停止。消息会指名该文件及其中的项目。
项目如何扩展其他项目、导入选定实体并修改它们，见[复用描述](#reusing-descriptions)。

<a id="from-c-constructs-to-adhoc-entities"></a>
### 从 C# 构造到 AdHoc 实体

AdHocAgent 依据三点判断一个声明是什么：它的 C# 种类、它的位置，以及它实现什么。大多数 AdHoc 实体扩展
`org.unirail.Meta` 的某个类型。AdHocAgent 按位置识别其余实体。

| C# 构造 | 位置 | AdHoc 实体 | 章节 |
|:--|:--|:--|:--|
| 命名空间顶层的 `interface` | 文件 | 项目。`interface P : Other` 扩展项目 `Other` | 本章，[复用描述](#reusing-descriptions) |
| `class` | 项目、主机、另一个 pack | pack | [Packs](#packs) |
| 没有字段、也没有分支发送它的 `class` | pack 可处的任何位置 | 常量集，不是 pack | [常量与枚举](#constants-and-enums) |
| 只有一个名为 `TYPEDEF` 的字段的 `class` | pack 可处的任何位置 | 类型别名：带其特性的字段类型，可复用 | [字段与类型](#fields-and-types) |
| `class X : HeaderFor<…>` / `: FieldsInjectInto<…>` | 项目、主机。头部也可在连接中 | pack 头部 / 字段注入器 | [用 pack 构建 pack](#building-packs-from-packs) |
| `class X : Stream` / `: File` | pack 可处的任何位置 | 具名通道：作为字段类型的原始字节流 | [流](#streams) |
| `class X : DateTimeDef` / `: TimeSpanDef` / `: Duration` | pack 可处的任何位置 | 时间类型 | [字段与类型](#fields-and-types) |
| `class X : Modify<P>` | 项目 | pack 或 pack 头部的修改器 | [用 pack 构建 pack](#building-packs-from-packs)，[复用描述](#reusing-descriptions) |
| `interface X : Modify<C>`，`C` 为连接 | 项目 | 连接修改器：添加 Actor、RPC 方法和状态，移除状态，替换特性 | [用于连接的 Modify<>](#modify-for-connections) |
| `struct X : Host` | 直接在项目中 | 主机 | [主机、语言、生成的代码](#hosts-languages-generated-code) |
| `struct X : Modify<H>`，`H` 为主机 | 直接在项目中 | 主机修改器 | [主机、语言、生成的代码](#hosts-languages-generated-code) |
| 带分支特性的 `struct` | 连接或 Actor 体 | 状态 | [Actor、状态、分支](#actors-states-branches) |
| 不实现任何接口的 `struct` | 连接体之外 | 常量集 | [常量与枚举](#constants-and-enums) |
| `enum` | 连接体之外 | 枚举（一组命名常量）。`[Flags]` 给出位标志 | [常量与枚举](#constants-and-enums) |
| `enum _DefaultMaxLengthOf` | 项目 | 项目的默认长度上限，不是枚举 | [字段与类型](#fields-and-types) |
| `interface X : Connects<L, R>` | 直接在项目中 | 连接 | [连接](#connections) |
| `interface X : VirtuallyConnects<L, R, PATH>` | 直接在项目中 | 虚拟连接 | [虚拟连接与中继](#virtual-connections-and-relays) |
| `interface X : Multiplex<(…)>` | 直接在项目中 | 多路复用器 | [多路复用](#multiplexing) |
| `interface X : Actor` | 连接体，或其中将 Actor 分组的接口 | Actor | [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime) |
| 无 AdHoc 基类型的 `interface` | 连接体 | 一组 Actor | [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime) |
| 无 AdHoc 基类型的 `interface` | 项目中的其他位置 | 常量集 | [常量与枚举](#constants-and-enums) |
| 返回元组的方法，例如 `(L____________, Pong) Ping(PingReq r);` | 连接体 | RPC Actor | [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime) |
| `interface X : _<…>` | 项目、主机、连接 | 命名 Pack Set | [Pack Set](#pack-sets) |
| 泛型 `interface F<SCOPE>`（一个类型参数），通常带过滤特性 | 项目、主机、连接 | 过滤器模板 | [Pack Set](#pack-sets) |
| `interface X : IfSendingFrom<H, C>`，或条目为端点的 `interface X : _<…>` | 项目 | 端点（一台主机通过一条连接发送），或端点集 | [Trim](#trims) |
| `interface X : Resumable<HOST, PACKS>` | 连接体 | `HOST` 发送的 `PACKS` 的保证送达 | [会话、保证送达、UDP](#sessions-guaranteed-delivery-udp) |
| 实例字段 | 类中 | 字段 | [字段与类型](#fields-and-types) |
| `const` 或 `static` 字段 | 类、struct 或接口中 | 常量 | [常量与枚举](#constants-and-enums) |
| `/// <see cref="InCS"/>` 及其他标记 | 主机的文档注释中 | 主机的语言与实现设置 | [主机、语言、生成的代码](#hosts-languages-generated-code) |

<details>
<summary>示例：用到此表的描述</summary>

这份合法的描述用到了表中的若干行：

```csharp
using org.unirail.Meta;

/// 商店的订单服务。
namespace com.my.company
{
    public interface Shop                                  // 项目
    {
        struct Limits                                      // 常量集
        {
            public const byte MAX_ITEMS = 100;
        }

        enum Payment { Card, Cash }                        // 枚举

        class Order                                        // pack
        {
            [MinMax(1, Limits.MAX_ITEMS)] byte items;      // 字段，受常量限制
            Payment                            payment;    // 以该枚举为类型的字段
        }

        /// <see cref="InJAVA"/>
        struct Store : Host                                // 主机
        {
            public class Receipt { ulong serial; }         // Store 主机的一个 pack
        }

        /// <see cref="InTS"/>
        struct Browser : Host { }                          // 主机

        interface Session : Connects<Browser, Store>       // 连接
        {
            [L____________<Paying, Order>]                 // 分支
            struct Open { }                                // 状态

            [____________R<Open, Store.Receipt>]           // 分支
            struct Paying { }                              // 状态
        }
    }
}
```

</details>

<a id="what-a-connection-body-may-hold"></a>
#### 连接体可以容纳什么

连接体描述的是对话，而不是数据。它可以容纳：

- 状态、Actor 以及对 Actor 分组的接口，
- RPC 方法，
- 其分支使用的命名 Pack Set 和过滤器模板，
- pack 头部（`HeaderFor`），
- 保证送达的声明（`Resumable<…>`）。

把 pack、枚举和常量集声明在连接体之外。在连接体中，以下每一种都会使运行以退出码 22 停止：

- 不是 `HeaderFor` 的 `class`：“The class '…' (…) is declared inside the connection …. Inside a connection a class is a header only (`class X : HeaderFor<Pack>`): …”，
- `enum`：“The enum '…' (…) is declared inside the connection …. Move it out of the connection body.”，
- 不带分支特性的 `struct`：“'…' (…) is declared inside the connection …: a connection body holds its actors, states and RPC methods only”。

见[连接](#connections)。

```csharp
// ✗ 不要：pack 放在连接中 - 退出码 22
interface Chat : Connects<Client, Server>
{
    class Message { string text; }
    [l____________<Message>]
    struct Talk { }
}

// ✓ 应该：pack 放在项目中（或主机中），连接只指名它
class Message { string text; }

interface Chat : Connects<Client, Server>
{
    [l____________<Message>]
    struct Talk { }
}
```

<a id="the-four-roles-of-a-struct"></a>
### struct 的四种角色

pack 永远是 `class`。`struct` 从不是 pack。它恰好承担四种角色之一。AdHocAgent 按如下方式识别角色：

| 角色 | AdHocAgent 如何识别 | 可处的位置 | 约束 |
|:--|:--|:--|:--|
| 状态 | 至少带一个分支特性 | 连接或 Actor 体 | 必须为空：没有字段、方法或嵌套类型（否则退出码 22） |
| 主机 | 实现 `Host` | 直接在项目接口中 | - |
| 主机修改器 | 实现 `Modify<H>`，其中 `H` 是一台主机 | 直接在项目接口中 | - |
| 常量集 | 不实现任何接口 | 连接体之外的任何位置 | 只允许 `const` 和 `static` 字段 |

一个示例中的三种角色：

```csharp
public interface Shop
{
    struct Limits { public const byte MAX_ITEMS = 100; }   // 常量集：不实现接口
    struct Store : Host { }                                // 主机：实现 Host，直接在项目中

    interface Session : Connects<Browser, Store>
    {
        [L____________<Paying, Order>]                     // 状态：带一个分支特性
        struct Open { }                                    // ……并且为空
        // ...
    }
}
```

pack 从不是 struct：✗ `struct Reading { float value; }` · ✓ `class Reading { float value; }`。

struct 的其他所有用法都是错误：

- 带分支特性的 struct 位于连接或 Actor 体之外：“The State '…' (line …) must be declared inside a Connection/Actor body.”（退出码 22）。
- 不带分支特性的 struct 位于连接体之内：“… is declared inside the connection …”（退出码 22）。
- 实现其他接口的 struct，或实现 `Host` 但不直接位于项目中的 struct：“The struct … (…) implements interfaces, so it is not a constants set, and it is not a host either. A host is declared directly in the project: `struct X : Host { }`; a modifier of a host: `struct X : Modify<OtherHost> { }`.”
- 主机永远是 struct。`interface X : Host` 并不声明主机。AdHocAgent 忽略它，并且不显示任何消息。

同样的规则也适用于时间类型。`DateTimeDef`、`TimeSpanDef` 和 `Duration` 由 `class` 实现。如果 struct 实现
它们，AdHocAgent 以同样的方式拒绝它（“The struct … implements interfaces, so it is not a constants set, and it is
not a host either”）。

<a id="naming-rules-for-description-entities"></a>
### 描述实体的命名规则

描述中的名字会成为每种目标语言代码中的名字。因此，它们必须在所有这些语言中都合法。

| 规则 | AdHocAgent 的处理 |
|:--|:--|
| 名字不得以 `_` 开头或结尾（`key_`、`_id`）。特殊的 `enum _DefaultMaxLengthOf` 是唯一例外。 | 停止：“A name cannot start or end with `_`: rename … (line …).” |
| 名字不得是 C#、C++、Java、TypeScript、Rust 或 Go 的关键字。名字也不得是 `arguments`、`eval` 或 `undefined`。检查区分大小写。 | 停止。“The name … (…) is a keyword in a language AdHoc generates code in. Rename it, for example to ….” |
| 直接声明在项目中或主机中的类型（pack、枚举或常量集）不得命名为 `Object`、`String`、`List`、`Map`、`Any`、`None`、`Type` 或 `Protocol`。这些是核心类型，Java、TS、Dart、Swift、Rust 或 Python 的生成代码在这个作用域中按它们的裸名书写。在 Swift 中，`Type` 和 `Protocol` 是每个类型的成员类型。嵌套在 pack 中的类型可以使用这些名字（`Event.Failure.List`）。 | 停止：“The name … (…) is the name of a core type of a language AdHoc generates code in, and the generated code needs that type there. Rename it, for example to …Pack, or nest it in a pack.” |
| 成员不得与包含它的类或 struct 同名。 | C# 编译器使运行停止：错误 CS0542，“member names cannot be the same as their enclosing type” |
| 父级相同的 pack 必须有不只是字母大小写的差异（`Status` 与 `STATUS`）。 | 停止：“Cross-platform naming conflict”。在不区分大小写的文件系统上，两个 pack 的 Java 类会互相覆盖 |
| 直接声明在项目中或连接中的 pack 不应与其父级同名。 | 警告：“The pack … (…) has the name of the pack … it is nested in, which Java does not allow: the generated code names it …”。第一个小写字母变为大写（`Endianness` 变为 `ENdianness`） |
| 嵌套的 pack 或枚举不应与外层作用域中的类型同名。 | 警告：“… (…) hides …: inside … the name … now means …, so a field there typed … gets …, not …. Rename one of them.” |
| Actor 有保留名（`Actor0`、`Connection`、`OnReceived`……）。 | 见[Actor、状态、分支](#actors-states-branches) |

标准类型的其他名字可以使用：`Promise`、`JSON`、`Task`、`DateTime`、`Error`、`Box`、`System`、`Array` 等。
在同名 pack 可能遮蔽标准类型的地方，生成的代码用全名书写标准类型，例如 TS 中的 `globalThis.JSON`、C# 中的
`global::System.DateTime`、Java 中的 `java.lang.System` 和 Swift 中的 `Swift.Error`。
只在 Rust 中，与 Rust prelude 类型或生成的连接模块中的类型同名的 pack（`Option`、`Box`、`Vec`、`Pack`、`Header`、
`Receiver`、`Transmitter` 等）在名字末尾加上 `_`（`Pack_`）。其他语言保留原名。

关键字列表包含六种语言的关键字。因此，一些常用词不能使用：`type`、`number`、`function`、`var`、`let`、`final`、`native`、`transient`、`declare`、`match`、`loop`、`fn`、`chan`、`select`。要保留这个词，请改动其中一个字母的大小写。例如，AdHoc 自己所用的协议声明了字段 `Type tYpe;` 和 `string namespacE;`。

```csharp
class Item
{
    // ✗ 不要                        ✓ 应该
    // int _id;    （以 _ 开头）       int id;
    // int key_;   （以 _ 结尾）       int key;
    // int type;   （TS 关键字）       int tYpe;     或  int kind;
    // int match;  （Rust 关键字）     int mAtch;    或  int found;
}

// ✗ 不要：并排的两个 pack 只有大小写不同 - 它们的 Java 文件会冲突
// class Status { … }   class STATUS { … }
```

<a id="comments-in-a-description"></a>
### 描述中的注释

你为实体写下的文字，会随它进入每种语言生成的代码：

- 声明之前的注释（`///`、`/** */` 或 `//`）成为生成的类、字段或常量的文档。它在 C# 中是 XML 文档，在 Java
  中是 Javadoc，在 TypeScript 中是 JSDoc。
- 声明行末尾的 `//` 注释，成为生成行末尾的注释。
- 命名空间的文档注释放在项目文档之前。
- 含有语言标记（`<see cref="InCS"/>`）或编号表的文档注释块是配置，不是文档。把关于主机的文字写在单独的
  注释块中。
- 注释中的空行会保留在生成的文档中。
- 带有文字的 `<see cref="X">text</see>` 元素在文档中总是一个引用。`X` 必须是描述中声明的名称。

每条注释落在何处、在每种语言中如何转义，见 [Packs](#packs)。

<a id="doc-comment-directives--with--or--"></a>
#### 文档注释指令：带 `+` 或 `-` 的 `<see cref="…"/>`

在 pack、主机或连接的文档注释中，`<see cref="…"/>` 可以是指令，而不是引用。紧跟在其 `/>` 之后的 `+` 或 `-`
会改变这条指令：

| 所在的文档注释 | `<see cref="…"/>` 的含义 | 章节 |
|:--|:--|:--|
| pack | 紧跟 `+`：把被引用的 pack 或字段的字段加入本 pack。紧跟 `-`：移除这些字段。不带标记：普通引用 | [用 pack 构建 pack](#building-packs-from-packs) |
| 主机 | 语言标记，其后最多两个 `+`/`-` 字符：具体或抽象代码，哈希与相等性开启或关闭。标记之后的引用是该设置所作用的实体 | [主机、语言、生成的代码](#hosts-languages-generated-code) |
| 连接 | 带或不带 `+`：把被引用连接的状态或其中一个状态复制进本连接（`SwapHosts{…}`：两侧互换）。带 `-`：不包含某个复制来的状态 | [连接](#connections) |

每种各一个示例：

```csharp
/// <see cref="UserTier"/>+          pack：把 UserTier 的字段取进 Account
class Account { string login; }

/// <see cref="InCS"/>               主机：具体的 C#
/// <see cref="InTS"/>-              ……以及抽象的 TypeScript
struct Server : Host { }

/// <see cref='SwapHosts{Chat.Talk}'/>   连接：复制 Chat.Talk 的状态，两侧互换
interface BotTalk : Connects<Chat.Hub, Bot> { /* ... */ }
```

在 pack 的前置文档注释中，只有当 `/>` 之后紧跟 `+` 或 `-` 时，`<see cref>` 才是字段指令。不带标记时，它是
普通引用，即文档。下面每一行单独放在一个 pack 的文档注释中：

```text
/// <see cref="UserTier"/> 的字段外加一个 login。        引用：文档读作 "UserTier 的字段外加一个 login。"
/// <see cref="UserTier"/>+                            指令：UserTier 的字段进入这个 pack
/// <see cref="UserTier"/>- 等级                       ✗ 也是指令：UserTier 的字段被移除
/// <see cref="UserTier"/> - 等级                      ✓ 破折号前有一个空格：又是普通引用
```

项目接口的文档注释是第三种情况。它不是放引用的地方。

> [!WARNING]
> 在项目接口的文档注释中只写纯文本。AdHocAgent 把紧在项目接口之前、带有 `<see cref>` 的注释块读作旧形式
> 的编号表。它在重写文件时删除这个注释块。要取用另一个项目的单个声明，请在项目的基类型列表中写 `_<…>`
> （[复用描述](#reusing-descriptions)）。
>
> 紧在 `public interface Shop : Shared` 上方的文档注释的两种写法：
>
> ```text
> /// 订单服务。使用 <see cref="Shared"/>。              ✗ 下一次运行时该注释块被删除
> /// 订单服务。使用 Shared 项目。                       ✓ 纯文本得以保留
> ```

<a id="the-numbers-tables-at-the-top-of-the-file"></a>
### 文件顶部的编号表

首次运行时，AdHocAgent 在项目接口紧前方写入两个文档注释：`/** packs` 和 `/** project`。此后，它在每次运行
时更新它们。这些表保存：

- 每个必须在各次运行之间保持身份的实体的编号：项目及其主机、连接、Actor、状态和 pack，
- 每个可传输 pack 的线路 ID。

表下方的代码没有编号。因此，你可以移动、重排和改名声明，而线上的任何东西都不会改变。packs 表中的一行：

```csharp
    /** packs
        <see cref='Client.SignIn'/>Ć            0     client | auth
    */
```

这里，`<see cref='Client.SignIn'/>` 指名该 pack。`Ć` 是它的身份编号，`0` 是它的线路 ID，`client | auth` 是
它的标签。

对编号表可以做什么、不可以做什么：

- ✓ 用 IDE 的改名命令**改名**实体。它也会改掉表行中的引用。✗ 如果你手工改名实体，下一次运行会停止，直到你
  改正该行。
- ✓ 在 pack 的编号之后**写标签**。标签是分支可以用来选取 pack 的词。这段文字是表中唯一属于你的部分。
- ✗ **绝不要编辑编号。** 也绝不要编辑分支特性之后的短块注释，例如 `/*Ā*/`。它们标识分支，而且是代码中仅存
  的标记。

字段没有编号。在线上，字段的位置标识它。因此，如果你交换两个同一种类的字段，pack 的线上格式就会改变
（[值如何变成字节](#how-values-become-bytes)）。关于编号表、标签以及它们如何保持正确，见[编号表](#numbers-tables)。

---

<a id="packs"></a>
## Packs

*模型：项目 → 主机 → 连接 → Actor → 状态 → 分支 → **pack** → 字段 → 字节*

**pack** 是 AdHoc 从一台主机发送到另一台主机的数据单元。主机发送或接收的所有数据都是 pack。你在描述中把 pack 声明为一个 C# `class`。类的实例字段就是 pack 携带的数据。

对于每个发送或接收某个 pack 的主机，生成器以该主机的每种语言为这个 pack 生成一个类型。生成器还生成把 pack 写入套接字缓冲区的代码，以及把它读回的代码。

本章讲 pack 本身：

- pack 可以声明在何处，
- pack 如何嵌套，
- 描述中的哪些类是线上的 pack，哪些类只是生成器的辅助，
- 空 pack，
- 你写的文档如何进入生成的代码。

字段及其类型见[字段和类型](#fields-and-types)。pack 中的常量与枚举见[常量与枚举](#constants-and-enums)。pack 的字节布局见[值如何变成字节](#how-values-become-bytes)。

<a id="what-a-pack-contains"></a>
### pack 包含什么

pack 类可以容纳四种成员：

| 成员 | 含义 | 详情 |
|:--|:--|:--|
| 实例字段：`int x;` | 数据。随 pack 的每个实例传输 | [字段和类型](#fields-and-types) |
| `const` 或 `static` 字段 | 常量。生成器把它生成为 pack 类型的常量。它从不发送 | [常量与枚举](#constants-and-enums) |
| 嵌套 `class` | 另一个 pack，或另一种类（见[哪些类是 pack](#which-classes-are-packs)）。它的全名以本 pack 的名字开头 | [嵌套 pack](#nested-packs) |
| 嵌套 `enum` | 枚举。可以在本 pack 中或其他任何位置用作字段类型 | [常量与枚举](#constants-and-enums) |

只有实例字段是数据。如果 pack 只包含常量和嵌套声明，它就没有数据。它是[空 pack](#empty-packs)。

> [!IMPORTANT]
> **字段顺序是 pack 的一部分。** 在线上，字段没有编号或标签。接收方凭位置认出字段。字段按种类分组。在一组之内，同一宽度的字段保持声明的顺序。如果你在已部署的 pack 中改变这类字段的顺序，那么对所有发送或接收它的主机来说，这个 pack 都变了：
>
> ```csharp
> class Position { float lat; float lon; }   // 已部署
> class Position { float lon; float lat; }   // ✗ 旧主机现在把 lon 读成 lat
> ```
>
> 新字段同样会改变 pack。更多信息见：
>
> - [值如何变成字节](#how-values-become-bytes)：布局，
> - [由 pack 构建 pack](#building-packs-from-packs)：由其他 pack 组成的 pack 中字段的最终顺序，
> - [演进协议](#evolving-a-protocol)：如何修改已部署的 pack。

<a id="where-a-pack-may-be-declared"></a>
### pack 可以声明在何处

你可以在项目的以下位置声明 pack：

| 位置 | 含义 |
|:--|:--|
| 直接在项目接口中 | 公共 pack：所有主机都可以发送或接收它 |
| 在主机内（`struct Server : Host`） | 该主机的 pack。它对该主机生成的代码有什么影响，见[主机、语言、生成的代码](#hosts-languages-generated-code) |
| 在另一个 pack 内 | 嵌套 pack（下一节） |
| 在常量集内（无基类型的 `struct` 或 `interface`） | 具名分组中的 pack。见[常量与枚举](#constants-and-enums) |
| 在连接内（`interface X : Connects<…>`） | **不允许。** 在连接体中，唯一允许的类是 pack 头部（`HeaderFor`，见[由 pack 构建 pack](#building-packs-from-packs)）。任何其他类或枚举都会使 AdHocAgent 以退出码 22 停止（见[连接](#connections)） |

`AdHocAgent` 为新用户写出的项目展示了前两个位置：

- `Message` 是公共 pack。
- `Welcome` 是 `Server` 的 pack。
- `SignIn` 是 `Client` 的 pack。

连接指明每一侧发送哪些 pack：

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface MyProject
    {
        class Message{ }                // 公共 pack，每台主机都可使用

        /// <see cref="InCS"/>
        struct Server : Host
        {
            public class Welcome{ }     // 属于 Server
        }

        /// <see cref="InTS"/>
        struct Client : Host
        {
            public class SignIn{ }      // 属于 Client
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

C# 编译器把描述当作普通 C# 代码编译。因此，C# 的访问规则适用：

- 项目接口的成员默认是公共的。
- `struct` 或 `class` 的成员默认是私有的。

如果连接或另一台主机引用 `struct` 或 `class` 中的某个 pack，请把这个 pack 设为 `public`。上文的 `Server.Welcome` 就是一例：

```csharp
struct Server : Host
{
    class Welcome { }           // ✗ 私有：连接中的 [____________r<Server.Welcome>] 无法编译（CS0122）
    public class Welcome { }    // ✓
}
```

命名规则见[描述文件](#the-description-file)。例如，pack 不能包含与 pack 同名的成员，有些词是保留字。

对带字段的 pack，生成器生成一个类。这个类包含：

- pack 的线路 ID，
- 每个字段一个属性，
- 运行时的序列化器与解析器接口。

<details>
<summary>C# 中生成的类</summary>

一个精简的 C# 示例：

```csharp
public partial class TeamCoordination : IEquatable<TeamCoordination>,
                                         AdHoc.Connection.Receiver.BytesDst,     // 从接收缓冲区解析
                                         AdHoc.Connection.Transmitter.BytesSrc   // 序列化到发送缓冲区
{
    public int __id => __id_;
    public const int __id_ = 4;                     // pack 的线路 ID

    public uint team_id { get; set; } = (uint) 0;
    public string? objective { get; set; } = null;
    // ... 其他字段、相等性、哈希、序列化器和解析器
}
```

</details>

如果 pack 的字段数据能放进 8 字节，生成器生成值类型而不是类。见[值如何变成字节](#how-values-become-bytes)中的 Value Pack（值包）。

你的主机可以得到具体类，也可以得到由你的代码实现的抽象类型。完全抽象的 pack 在 C# 和 Java 中是接口，在 TypeScript 和 Dart 中是抽象类。带有部分具体字段的 pack 是抽象类。你按主机和语言分别选择。见[主机、语言、生成的代码](#hosts-languages-generated-code)。

<a id="nested-packs"></a>
### 嵌套 pack

你在 pack 中声明的类是一个独立的 pack。嵌套只给它一个限定名。在其他所有方面，嵌套 pack 都是独立的：

- 嵌套 pack 有自己的字段。
- 如果某个分支选中嵌套 pack，它会得到自己的线路 ID。
- 嵌套 pack 从不是父级数据的一部分。

数据只能通过字段嵌套。如果字段的类型是 pack，该字段在父级中携带这个 pack 的完整实例（见[字段和类型](#fields-and-types)）。

```csharp
// ✗ 不要指望这样会把地址随订单一起发送：Address 只是声明在 Order 内部
class Order
{
    uint id;
    class Address { string city; }
}

// ✓ 要：一个类型为该 pack 的字段把它携带在每个 Order 之内
class Order
{
    uint    id;
    Address ship_to;
    public class Address { string city; }   // 嵌套只给了它 Order.Address 这个名字
}
```

![两列。左列展示声明嵌套。类 PlayerAction 包含类 StateUpdate 的声明。它们成为两个独立的 pack，id 分别为 1 和 2。每个 pack 单独发送。右列展示字段嵌入。类 Order 有一个字段 Address ship_to。线上只有一个 pack，Address 的字节在 Order 的字节之中。](docs/img/dev-04-nesting-vs-embedding.zh-CN.svg)

<details>
<summary>示例：嵌套 pack 与嵌套枚举</summary>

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
                Kind kind;                         // 用作字段类型的嵌套枚举

                public enum Kind : byte { Move, Attack, Chat }

                public class StateUpdate           // 独立的 pack，名为 PlayerAction.StateUpdate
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

pack 可以嵌套到任意深度。枚举也以同样方式嵌套在 pack 中。生成的代码保留嵌套。在 C# 中，`PlayerAction.StateUpdate` 是 `PlayerAction` 内的分部类。

每个 pack 的代码进入单独的文件。文件名是 pack 的路径，名字之间用 `_` 相连。例如，pack `ChatMessage` 在 `GameStateUpdate` 中，而 `GameStateUpdate` 在项目级 pack `PlayerAction` 中。生成器把 `ChatMessage` 的代码写入 `PlayerAction_GameStateUpdate_ChatMessage.cs`。

pack 也是一个**作用域**。分支或 Pack Set 可以选中一个 pack，连同你在其中声明的所有 pack。因此，pack 的嵌套方式决定了这类选择包含什么。见[Pack Set](#pack-sets)。

<a id="which-classes-are-packs"></a>
### 哪些类是 pack

描述中并非所有类都是线上的 pack。AdHocAgent 查看类实现了什么、包含什么，然后确定类的种类。分支只能发送**可传输的** pack。其余种类是编译期构造。其中有些可以作字段类型，但你不能单独发送它们。

![左侧是一个类声明，箭头指向可能的结果。带实例字段的普通类成为可传输的 pack。没有实例字段的类，如果有分支发送它，就成为空 pack。如果没有分支发送它，它就成为常量集。只有一个名为 TYPEDEF 的字段的类成为类型别名。实现 DateTimeDef、TimeSpanDef 或 Duration 的类成为时间类型。实现 FieldsInjectInto、HeaderFor 或 Modify 的类成为组合构造。可传输的结果为橙色。编译期的结果为灰色。](docs/img/dev-04-class-kinds.zh-CN.svg)

| 满足……的 `class` | 是…… | 分支可发送它 | 可作字段类型 | 详情 |
|:--|:--|:--|:--|:--|
| 有实例字段 | pack | 是 | 是 | 本章，[字段和类型](#fields-and-types) |
| 没有实例字段，且有分支发送它 | 空 pack | 是 | 是，作为 `bool` | [空 pack](#empty-packs) |
| 没有实例字段，也没有分支发送它 | 常量集 | 否 | 仅作为 `bool`（见[空 pack](#empty-packs)） | [常量与枚举](#constants-and-enums) |
| 恰好有一个名为 `TYPEDEF` 的字段 | 类型别名（TYPEDEF） | 否 | 是 | [字段和类型](#fields-and-types) |
| 实现 `DateTimeDef`、`TimeSpanDef` 或 `Duration` | 时间类型 | 否 | 是 | [字段和类型](#fields-and-types) |
| 实现 `FieldsInjectInto<…>` | 字段模板 | 否 | 否 | [由 pack 构建 pack](#building-packs-from-packs) |
| 实现 `HeaderFor<…>` | pack 头部 | 否 | 否 | [由 pack 构建 pack](#building-packs-from-packs) |
| 实现 `Modify<…>` | 既有实体的修改器 | 否 | 否 | [复用描述](#reusing-descriptions) |

命名的 `Stream` 与 `File` pack（`class X : Stream { }`）是另一种情况。见[流](#streams)。

由上表得出以下规则：

- 如果分支列出不可传输的类型，AdHocAgent 停止并给出消息。对 TYPEDEF，消息是：*“… is a TYPEDEF, not a pack: it cannot be sent by itself. Send a pack with a field of this type.”* 同一检查也适用于 decimal 定义、时间类型、字段模板、头部、常量集、枚举和修改器。消息会指出该类型的种类：

  ```csharp
  class Money { [Decimal(19, 4)] decimal TYPEDEF; }   // 一个类型别名

  class Price { Money amount; }                       // ✓ 别名是一种字段类型

  [l____________<Money>]                              // ✗ 停止：Money 不是 pack，不能单独发送
  [l____________<Price>]                              // ✓ 发送持有它的 pack
  ```
- 作用域选择（`@Project`、`@Host`、pack 作用域、Pack Set 过滤器）只收集可传输的 pack。它跳过其他类，不给出消息。见[Pack Set](#pack-sets)。
- 可传输的 pack 只有在分支选中它时才获得线路 ID。只用作字段类型的 pack 在其父级中传输。它不需要自己的 ID。编号规则见[编号表](#numbers-tables)。

<a id="empty-packs"></a>
### 空 pack

**空 pack** 是没有实例字段的可传输 pack。它可以包含常量和嵌套声明。空 pack 不携带数据。它只表明它到达了。因此，它常用于通知一个事件，或通知从一个状态到另一个状态的转换。

```csharp
/// <see cref="InCS"/>
struct Server : Host
{
    /// 邀请客户端进入对话的下一个状态。
    public class Invitation { }     // 空 pack：由连接的某个分支发送
}
```

**在生成的代码中。** 线上只有线路 ID。你不创建对象。你发送和接收空 pack 时都不带 pack 实参。下面是取自 AdHoc 自身协议的示例，其中 `Server.Invitation` 是一个空 pack：

```java
// 服务器发送它（Java）
transmitter.send_Server_Invitation(conn);
```

```csharp
// AdHocAgent 接收它（C#）：处理器拿不到 pack
Actor0.State.VersionMatching.OnReceiveD.Server_Invitation.handlers += (conn, actor, transmitter) => { /* ... */ };
```

没有实例字段的类，只有在某个分支发送它时才成为空 pack。如果没有分支发送空类，AdHocAgent 会自动把它变成常量集。这时该类得不到线路 ID，也没有生成的 pack（见[常量与枚举](#constants-and-enums)）。要把嵌套声明放在一个从不发送的分组中，请有意声明一个常量集。

<a id="an-empty-pack-as-a-field-type"></a>
#### 空 pack 作为字段类型

如果字段的类型是空 pack，该字段只能携带“存在”或“缺席”。因此，AdHocAgent 把该类型替换为 `bool`（`true` = 存在），并给出一条警告：

```text
WRN  Empty pack used as field datatype – replaced with `bool`
```

替换保留字段的形态：

```csharp
class Empty { }

class Degenerate
{
    Empty                empty;          // bool
    Empty?               empty_Q;        // 可为空的 bool：null、false、true
    [D(3)] Empty[]       arr3_empty;     // 由 3 个 bool 组成的数组
    Map<int, Empty>      map_int_empty;  // Map<int, bool>
}
```

| 空 pack 的用法 | 结果 |
|:--|:--|
| 字段类型、数组元素、`Map` 值 | 替换为 `bool`，并给出上述警告 |
| `Map` 键 | 错误：*“The Map field … is keyed by …, a pack without fields: all its values are equal, so it cannot tell keys apart. Give the map another key type.”* |
| `Set` 元素 | 错误：*“The Set field … holds …, a pack without fields: all its values are equal, so the Set can hold one item and the null only - it is a Set of `bool`. Use a bool field instead.”* AdHocAgent 也拒绝 `Set<bool>` |

分支不一定要发送这个类。如果没有分支发送空类，该类就是常量集，生成器照常生成它的常量。以这种类为类型的字段同样是 `bool`。`struct` 或 `interface` 常量集不能作字段类型。见[常量与枚举](#constants-and-enums)。

pack 头部、字段模板、时间类型和具名 `Stream`/`File` pack 也没有自己的字段。它们不是空 pack，`bool` 替换不适用于它们。

<a id="documentation-in-the-generated-code"></a>
### 生成的代码中的文档

你在描述中为实体写下的文本，会随实体进入所有语言的生成代码。你只写一次，写成 C# 注释。AdHocAgent 为每种目标语言渲染它：

- Java 用 javadoc，
- TypeScript 用 JSDoc，
- C# 用 XML 文档。

![描述中 pack 上方的文档注释进入 AdHocAgent。AdHocAgent 把它渲染三次：Java 的 javadoc、TypeScript 的 JSDoc 和 C# 的 XML 文档。三份渲染结果分别位于各语言生成的类上方。](docs/img/dev-04-doc-flow.zh-CN.svg)

<a id="which-comments-are-documentation"></a>
#### 哪些注释是文档

| 描述中的注释 | 变成 |
|:--|:--|
| 紧邻声明上方的 `///` 行或 `/** … */` 块 | 生成的声明的文档 |
| 声明上方的普通 `//` 行（位于上一个声明之后） | 也是文档，逐行拼接 |
| 声明自身行尾的 `//` 注释 | 生成行尾的注释 |
| 含有语言标记（`<see cref="InCS"/>` …）或编号表的文档块 | 不是文档：它是配置，不会被复制 |

```csharp
/// <summary>玩家请求加入房间。</summary>
/// <remarks>服务器用 <c>JoinReply</c> 回复。</remarks>
public class JoinRoom
{
    /// 要加入的房间；0 表示任意空闲房间。
    uint    room_id;
    string? password;   // 可选，至多 255 个字符
}
```

<details>
<summary>C# 和 Java 中生成的文档</summary>

生成的 C# 代码包含这两条注释。（示例中没有列出生成代码的标记注释。）

```csharp
/// <summary>
/// 玩家请求加入房间。
/// </summary>
/// <remarks>
/// 服务器用 <c>JoinReply</c> 回复。
/// </remarks>
public partial class JoinRoom : IEquatable<JoinRoom>, AdHoc.Connection.Receiver.BytesDst, AdHoc.Connection.Transmitter.BytesSrc
{
    /// <summary>
    /// 要加入的房间；0 表示任意空闲房间。
    /// </summary>
    public uint room_id { get; set; } = (uint) 0;

    public string? password { get; set; } = null;  //可选，至多 255 个字符
```

生成的 Java 代码以 javadoc 形式包含同样的文本：

```java
/**
 * 玩家请求加入房间。
 * <p>
 * 服务器用 <code>JoinReply</code> 回复。
 */
```

</details>

<a id="where-the-documentation-of-each-entity-goes"></a>
#### 每个实体的文档去向

| 在描述中 | 在生成的代码中 |
|:--|:--|
| 一个 pack | 它的类。对 Value Pack：它的类型、该 pack 的调用和 `Pack.Nullable`。还有该 pack 在某个状态中的处理器：`OnReceived.Pack` 和 `OnSerialized.Pack` |
| 一个字段 | 它的属性，以及读取、写入或描述它的所有生成成员（也包括 `Pack.field__` 及其常量） |
| 一个枚举及其成员 | 该枚举及其常量 |
| 一个主机、一个项目 | 该主机的文件 |
| 一个连接、一个 Actor、一个状态 | `Connection` 类、该 Actor 和该状态的类 |
| 只对 RPC 方法分组的接口 | 无处：它在生成的代码中没有自己的类 |

<a id="how-the-text-is-rendered"></a>
#### 文本如何渲染

- **转义。** AdHocAgent 按每种语言转义文本。因此，你可以在文本中写 `<`、`&`、`*/`、`@` 或 `\u`。它们不会破坏生成的注释，也不会破坏其周围的代码。
- **结构。** `<summary>` 和 `<remarks>` 保持各自的位置：
  - 在 C# 中，第一节是摘要，后面的各节是备注。
  - 在 Java 和 TypeScript 中，各节变成段落。

  `<para>` 变成段落。`<c>` 和 `<code>` 变成代码：C# 中用 `<c>`，Java 中用 `<code>`，TypeScript 中用反引号。
- **引用。** 文本中的引用（例如 `<see cref="UserTier"/>`）变成它指向的名字，用代码字体。每种语言有自己命名实体的方式。因此，名字完全按你写下的样子保留。
- **指令。** 组合指令是带标记的引用：`<see cref="Pack.field"/>+` 或 `<see cref="Pack.field"/>-`。指令和它所在行的其余部分都不进入文档。标记必须紧跟在 `/>` 之后：

  ```csharp
  /// 用户的账户。
  /// <see cref="UserTier"/>+ 加入等级字段            ← 这一整行都从生成的文档中消失
  class Account { string login; }
  ```
- **过滤器。** Pack Set 的 `[KeepDoc]` 和 `[SkipDoc]` 过滤器按这段文本选取 pack。因此，pack 文档注释中的一个词可以决定由哪个分支发送这个 pack。见 [Pack Set](#pack-sets)。

<a id="pitfalls-of-documentation-comments"></a>
#### 文档注释的陷阱

> [!WARNING]
> **在 pack 的文档中，不要无意间在 `/>` 之后紧跟 `+` 或 `-`。** 这个标记使引用成为组合指令：
>
> - `<see cref="UserTier"/>` 是普通引用。它变成名字。
> - `<see cref="UserTier"/>+` 把 `UserTier` 的字段导入这个 pack。
> - `<see cref="UserTier"/>-` 移除这些字段。
>
> 紧跟在引用之后的破折号同样构成指令，例如 `<see cref="UserTier"/>- the tier`。请在破折号前加一个空格。见[由 pack 构建 pack](#building-packs-from-packs)。

- **把主机的文档和它的配置分开。** 如果文档块包含语言标记，整个块都是配置。AdHocAgent 不复制这个块中的文本。把关于主机的文本写在单独的文档块中：

  ```csharp
  /// 接受玩家连接并运行游戏房间。
  /**
      <see cref="InCS"/>
      <see cref="InJAVA"/>-
  */
  struct Server : Host { }
  ```

- **单独的 `//` 注释会变成文档。** 上一个声明和本声明之间的所有 `//` 行都会变成本声明的文档。它们之间的空行不会阻止这一点。因此，pack 上方的分节横幅（例如 `// ==== Headers ====`）会进入该 pack 的生成文档。请把这种横幅写成 `#region` 名字。region 名字不是注释，永远不会成为文档。

  ```csharp
  // ✗ 不要：这条横幅会变成 Header 的文档
  // ==== Headers ====

  class Header { uint seq; }

  // ✓ 要：region 名字不是文档
  #region Headers
  class Header { uint seq; }
  #endregion
  ```
- **修改文档不会改变协议。** 它只改变生成的注释，不改变主机的行为。会影响线上格式的修改见[演进协议](#evolving-a-protocol)。

---

<a id="fields-and-types"></a>
## 字段和类型

*模型：项目 → 主机 → 连接 → Actor → 状态 → 分支 → pack → **字段** → 字节*

**字段**是 pack 类的实例字段。pack 的字段就是它的数据。字段的 C# 类型选定 AdHoc 的一种数据类型。字段的特性收窄该类型：它们设定长度、范围或分布。字段在线上的位置取决于它的种类和声明的顺序（见[值如何变成字节](#how-values-become-bytes)）。

本章说明字段可以拥有的每种类型：

- 该类型表示什么，
- 如何声明它，
- 生成器为它生成什么，
- AdHocAgent 拒绝什么。

每个值如何变成字节，见[值如何变成字节](#how-values-become-bytes)。那一章还说明范围、位打包和 varint。字节通道 `Stream` 和 `File` 有自己的一章：[流](#streams)。

<a id="the-field-types-at-a-glance"></a>
### 字段类型一览

| 值的种类 | 声明为 | 章节 |
|:--|:--|:--|
| 整数、浮点数、`bool`、`char` | `int count;` `double ratio;` `bool on;` | [数值及其他基元类型](#numeric-and-other-primitive-types) |
| TypeScript 主机能作为普通数字持有的 64 位整数 | `longJS id;` `ulongJS size;` | [longJS 和 ulongJS](#longjs-and-ulongjs) |
| 128 位整数 | `Int128 hash;` `UInt128 counter;` | [Int128 和 UInt128](#int128-and-uint128) |
| UUID | `Guid id;` `Guid? parent;` | [UUID](#uuid) |
| 可能缺席的值 | `int? count;`（引用类型总是可选的） | [可选字段](#optional-fields) |
| 文本 | `string name;` `[D(+N)] string name;` | [字符串](#strings) |
| 数组 | `T[]`、`T[,]`、`T[,,]`，配合 `[D(N)]` | [数组：恒定、固定和动态长度](#arrays-constant-fixed-and-dynamic-length) |
| 映射、集合 | `Map<K, V>`、`Set<K>`，配合 `[D(+N)]` | [Map 和 Set](#map-and-set) |
| 多维数组 | `[D(-2, ~3)] T name;` | [多维数组](#multidimensional-arrays) |
| 数组、映射或集合的数组 | `T[][,,]`、`Map<K, V>[]` | [集合数组](#arrays-of-collections) |
| 嵌套 pack、枚举 | `Point origin;` `Mode mode;` | [pack 和枚举作为字段类型](#packs-and-enums-as-field-types) |
| 已知长度的原始字节 | `[D(32)] Binary[] hash;` | [Binary](#binary) |
| 类型的具名别名 | 一个字段名为 `TYPEDEF` 的类 | [TYPEDEF](#typedef) |
| 若干备选中的一个值 | 由可选字段组成的 pack | [备选：恰好取其一](#alternatives-exactly-one-of-several) |
| 时刻、最近的时刻、时长 | `DateTime`、`DateTimeDef`、`TimeSpanDef`、`Duration` | [时间类型](#time-types) |
| 经连接流式传输的字节 | `[S(N)] Stream`、`[S(N)] File` | [流](#streams) |

<a id="numeric-and-other-primitive-types"></a>
### 数值及其他基元类型

C# 的所有数值基元类型都是字段类型。`decimal` 需要精度和小数位。见 [Decimal](#decimal)。

| 类型 | 范围 |
|:--|:--|
| `sbyte` | −128 到 127 |
| `byte` | 0 到 255 |
| `short` | −32,768 到 32,767 |
| `ushort` | 0 到 65,535 |
| `int` | −2,147,483,648 到 2,147,483,647 |
| `uint` | 0 到 4,294,967,295 |
| `long` | −9,223,372,036,854,775,808 到 9,223,372,036,854,775,807 |
| `ulong` | 0 到 18,446,744,073,709,551,615 |
| `Int128` | −2¹²⁷ 到 2¹²⁷ − 1 |
| `UInt128` | 0 到 2¹²⁸ − 1 |
| `float` | ±1.5 × 10⁻⁴⁵ 到 ±3.4 × 10³⁸ |
| `double` | ±5.0 × 10⁻³²⁴ 到 ±1.7 × 10³⁰⁸ |

还有两种基元类型补全这个集合：

- `char` 是 16 位无符号值（一个 UTF-16 码元）。
- `bool` 占 1 位。`bool?` 占 2 位，有三个编码：0 false、1 true、2 null。

对基元字段来说，声明的类型只是起点：

- `[MinMax]` 收窄范围。
- `[A]`、`[V]` 和 `[X]` 为偏斜的分布选择 varint 编码。

这些特性改变一个值占用的位数。它们不改变你使用的 API 类型：

```csharp
class Reading
{
    [MinMax(0, 1000)] int  level;    // 只有 0 … 1000：比完整的 int 占更少的位；在 API 中仍是 int
    [A]               uint count;    // 多数很小，偶尔很大：varint
    [X]               int  delta;    // 多数接近 0，正负都有：ZigZag varint
}
```

一个字段只能有这四个特性之一。要给 varint 指定范围，请把范围写在 varint 特性中：

```csharp
[MinMax(0, 1000)] [X] int x;   // ✗ 错误："has more than one of [MinMax], [A], [V], [X]"
[A(0, 1000)]          int x;   // ✓ varint，值为 0 … 1000
```

见[值如何变成字节](#how-values-become-bytes)。

<a id="int128-and-uint128"></a>
### Int128 和 UInt128

`Int128` 和 `UInt128` 是 C#（.NET 7 及以后）的 128 位整数。声明方式与 `long` 相同：

```csharp
class Account{
    Int128   balance;
    UInt128  id;
    UInt128? parent;   // 可选：它的 null 是 pack 中的一个位，与 long? 相同
    int      version;
}
```

在线上，这两种类型的字段总是占 16 字节。它不能有范围，也不能用 varint。如果这种字段上有 `[MinMax]`、`[A]`、`[V]` 或 `[X]`，AdHocAgent 会停止。如果值较小，请声明更窄的类型：

```csharp
[A] Int128 counter;   // ✗ 错误：Int128 / UInt128 / Guid 总是按其 16 字节传输
[A] long   counter;   // ✓ varint long，值能放进 64 位时
```

其他所有形式都与 `long` 相同：

- 三种形式的数组，
- 可选元素，
- `Set`，
- `Map` 的键和值，
- `[D]` 维度，
- 集合数组，
- TYPEDEF，
- 只有一个这种类型字段的 pack。

每个元素占 16 字节。

<details>
<summary>各语言中的 Int128 和 UInt128</summary>

各语言中字段的类型：

| 语言 | 字段 |
|:--|:--|
| C# | `System.Int128` / `System.UInt128` |
| Rust | `i128` / `u128` |
| Go | 库中的 `AdHoc.Int128` / `AdHoc.UInt128`：`struct{ Hi, Lo uint64 }`，带算术、比较、文本、字节和 `math/big` 转换 |
| C++ | 库中的 `org::unirail::AdHoc::Int128` / `UInt128`：`lo` 和 `hi` 两半，`==`、`<=>`、哈希和文本（`to_chars` / `from_chars`） |
| C | 库中的 `adhoc·Int128` / `adhoc·UInt128`：`lo` 和 `hi` 两半，以及函数 `·eq`、`·cmp`、`·hash`、`·to_chars` |
| Java | 两个 `long`：`x()` 是低 64 位，`x_()` 是高 64 位；`x( hi, lo )` 同时设置两者。运算：`AdHoc.Int128` 类，`Int128.p().set( x_(), x() )` |
| TypeScript | 三个 `number`，不用 `bigint`：`x` 为第 0–47 位，`x_` 为第 48–95 位，`x___` 为第 96–127 位。运算：`Int128` 类，`Int128.p.set( x, x_, x___ )` |
| Swift | Swift 标准库的 `Int128` / `UInt128`，带其算术、比较和文本；库补上其集合所用的哈希 |
| Dart | 两个 `int`：`x` 是低 64 位，`x_` 是高 64 位（可选字段中为 `int?`）。运算：`AdHoc.Int128` 类，`AdHoc.Int128.p.set( x_, x )` |
| Python | `int`；超出该类型范围的值抛出 `OverflowError` |

在以下情况下，可选字段没有值：

- 在 TypeScript 中，`x___` 为 `undefined` 时，
- 在 Dart 中，`x_` 为 `null` 时。

在集合中，值保持上表中该语言的形式。不会为每个值创建对象。如果某种语言没有 128 位基元类型，库为它提供集合：

| 语言 | `T[]` / `T[,,]` | `Set`、`Map` |
|:--|:--|:--|
| C#、Rust、Go、C++、Swift | 与 `long` 相同的集合 | 与 `long` 相同的集合 |
| C | `adhoc·Int128` 数组、`adhoc·Vec_i128`、`Int128List`、`Int128NullList` | `Int128Set`、`Int128<V>Map`、`<K>Int128Map` 及其 `Null` 形式 |
| Java | 双倍长度的 `long[]`：元素 `i` 的低半在 `[2i]`，高半在 `[2i + 1]`。还有 `Int128List`、`Int128NullList` | `Int128Set`、`Int128<V>Map`、`<K>Int128Map`、`Int128ObjectMap`、`ObjectInt128Map` 及其 `Null` 形式。要读取键或值的高半，用 `key_` / `value_` |
| TypeScript | `Array<bigint>`，带 null 时为 `Array<bigint \| undefined>` | `Set<bigint>`、`Map<bigint, V>`、`Map<K, bigint>` |
| Dart | `List<(int, int)>`，带 null 时为 `List<(int, int)?>`：记录为 `( hi, lo )` | `Set<(int, int)>`、`Map<(int, int), V>`、`Map<K, (int, int)>` |
| Python | `int` 元素：`org.unirail.collections` 的 `Array[int]`（`[D(N)] T[]`、`T[,]`）和 `List[int]`（`T[,,]`、可空元素） | `org.unirail.collections` 的 `Set[int]`、`Map[int, V]`、`Map[K, int]` |

只有一个 `Int128` / `UInt128` 字段的 pack 是特例：

- 在 TypeScript 中，这个字段也是 `bigint`。在有其他字段的 pack 中，该字段仍是三个 `number`。
- 在 Dart 中，这个字段是记录 `(int, int)`，与集合中相同。可选字段为 `(int, int)?`。

</details>

<a id="uuid"></a>
### UUID

UUID（RFC 9562）声明为 `System.Guid`：

```csharp
class Order{
    Guid             id;
    Guid?            parent;
    [D(+100)] Set<Guid> tags;
}
```

在线上，UUID 与 `UInt128` 完全相同。它占 16 字节：

- RFC 字节是一个 128 位数的大端字节。
- 线上是这个数的小端字节。因此，线上的第一个字节是 RFC 的第 15 字节。

如果这种字段上有 `[MinMax]`、`[A]`、`[V]` 或 `[X]`，AdHocAgent 会停止。其他所有形式都与 `UInt128` 相同：数组、可选元素、`Set`、`Map` 的键和值、`[D]` 维度、TYPEDEF、只有一个字段的 pack。

有些语言会给 UUID 排序。这个顺序是 RFC 字节的无符号 128 位顺序，而不是 C# `Guid.CompareTo` 的顺序。按这个顺序，v7 UUID 按时间先后排列。文本为 RFC 形式：36 个字符 `8-4-4-4-12`，小写十六进制。

<details>
<summary>各语言中的 UUID</summary>

| 语言 | 字段 |
|:--|:--|
| C# | `System.Guid`。与 RFC 字节互转：`TryWriteBytes( span, bigEndian: true )` / `new Guid( span, bigEndian: true )` |
| Rust | RFC 顺序的 `u128`（如 `uuid::Uuid::from_u128` / `as_u128`）。文本、字节、v4 和 v7：在库模块 `uuid` 中 |
| Go | `AdHoc.UUID`：RFC 顺序的 `[16]byte`，与 google/uuid 的 `uuid.UUID` 相同。文本、解析、`Cmp`、v4 和 v7：在库中 |
| C++ | 库中的 `org::unirail::AdHoc::Uuid`：`hi`（RFC 第 0-7 字节）和 `lo`，`==`、`<=>`、哈希、`to_chars` / `from_chars`、`bytes()` |
| C | `adhoc·Uuid`：`adhoc·UInt128` 的布局，`hi` 为 RFC 第 0-7 字节。函数：`adhoc·Uuid·to_chars` / `from_chars`、`to_bytes` / `from_bytes`、`version` |
| Java | 同 `UInt128`：`x_()` 为 RFC 第 0-7 字节，`x()` 为第 8-15 字节。运算：`AdHoc.Uuid` 类，`Uuid.p().set( x_(), x() )`、`toUUID()` |
| TypeScript | 同 `UInt128`：在有多个字段的 pack 中为三个 `number`，在集合和只有一个字段的 pack 中为 `bigint`。运算：`Uuid` 类 |
| Swift | RFC 顺序的 `UInt128`（同 Rust）。文本（`to_chars` / `from_chars`、`Text`）、字节、`version`、v4 和 v7：在 `org.unirail.AdHoc.helpers.uuid` 中 |
| Dart | 同 `UInt128`：在有多个字段的 pack 中 `x_` 为 RFC 第 0-7 字节，`x` 为第 8-15 字节；在集合和只有一个字段的 pack 中为记录 `( hi, lo )`。运算：`AdHoc.Uuid` 类，`AdHoc.Uuid.p.set( x_, x )` |
| Python | `uuid.UUID`：它的 `.int` 就是线上的 `UInt128`，其大端字节即 RFC 字节 |

</details>

<a id="decimal"></a>
### Decimal

精确的十进制数是带 `[Decimal(precision, scale)]` 特性的 `decimal`：

- `precision` 是有效数字的位数，1 到 38。
- `scale` 是其中位于小数点之后的位数，0 到 `precision`。

该特性是必需的。如果 `decimal` 没有它，AdHocAgent 会停止。

```csharp
class Money { [Decimal(19, 4)] decimal TYPEDEF; }   // 一个独立的 decimal 类型，使用它自己的名字

class Invoice{
    [Decimal(5, 2)]  decimal  rate;      // -999.99 … 999.99
    [Decimal(5, 2)]  decimal? discount;
    Money                     total;
    [D(+50), Decimal(9, 2)]   Set<decimal> prices;
    [D(+50), Decimal(10, 2)][Val: Decimal(30, 8)] Map<decimal, decimal> rates;
}
```

在线上，decimal 是以 10^-scale 为单位的整数。例如，scale 为 2 时，19.99 是 1999。范围为 ±（10^precision − 1）个单位。只有范围决定宽度：

| 精度       | 线上字节数               | Value Pack 中的位数       |
|:---------|:--------------------|:----------------------|
| 1、2      | 1 字节                | 5、8                   |
| 3、4      | 2 字节                | 11、15                 |
| 5、6      | 3 字节                | 18、21                 |
| 7、8、9    | 4 字节                | 25、28、31              |
| 10、11    | 5 字节                | 35、38                 |
| 12、13、14 | 6 字节                | 41、45、48              |
| 15、16    | 7 字节                | 51、55                 |
| 17、18    | 8 字节                | 58、61                 |
| 19 到 38  | 16 字节，与 `Int128` 相同 | 128：对 Value Pack 来说太宽 |

- scale 不改变宽度。scale 决定步长，范围随步长移动。
- 在 [Value Pack](#value-packs) 中，decimal 只占它的位数，所有字段的位数合在一起再向上取整为字节。
- 可为空的 decimal 宽度相同。范围总会留下空闲编码，null 占用其中一个。

要把三个坐标放进一个 Value Pack，请使用精度 6：3 × 21 = 63 位。scale 决定步长：

```csharp
// 单位是 1 米。
class Point_1mm  { [Decimal(6, 3)] decimal x; [Decimal(6, 3)] decimal y; [Decimal(6, 3)] decimal z; }  // ±999.999 m，步长 1 mm：63 位
class Point_1cm  { [Decimal(6, 2)] decimal x; [Decimal(6, 2)] decimal y; [Decimal(6, 2)] decimal z; }  // ±9 999.99 m，步长 1 cm：63 位
class Point_1m   { [Decimal(6, 0)] decimal x; [Decimal(6, 0)] decimal y; [Decimal(6, 0)] decimal z; }  // ±999 999 m，步长 1 m：63 位
```

更多示例以及使用固定步长的原因，见 [什么让一个 pack 成为 Value Pack](#what-makes-a-pack-a-value-pack)。

decimal 上不允许 `[MinMax]` 和 varint 特性 `[A]`、`[V]`、`[X]`。要缩小范围，请降低精度。其他所有形式都与整数相同：可选字段、数组、`Set`、`Map` 的键和值、`[D]` 维度、只有一个字段的 pack。

在生成的代码中，每个 decimal 定义都是一个独立的类型：

- TYPEDEF 得到一个使用其名字的类型（`Money`）。
- 没有别名的字段按每对（precision, scale）各得一个类型。类型名为 `Decimal_<precision>_<scale>`（`Decimal_5_2`）。

该类型保存单位数。它带有常量 `PRECISION`、`SCALE`、`MIN`、`MAX`（以单位计），以及文本和解析：

- 文本在小数点后恰好有 `SCALE` 位（`-0.05`、`12.30`）。scale 为 0 时，文本没有小数点。
- 解析是精确的。超出 scale 的零可以接受：scale 为 2 时，`1.230` 是 123 个单位。超出 scale 的非零数字是错误。超出范围的值也是错误。
- 你要显式地从单位数创建值（`new Money( 50000 )`、`Money( 50000 )`）。在 C# 和 C++ 中，`Money m = 5;` 无法编译。因此，5 个单位绝不会被误当作 5.0000。

在 C# 中，使用上面的 `Money`（`[Decimal(19, 4)]`）：

```csharp
Money price = Money.Parse( "19.99" );      // 199900 个单位：19.9900
Money fee   = new Money( 50000 );          // 5.0000：值由单位数创建
Money total = price + fee;                 // 24.9900
Money half  = total.DivideBy( 2, AdHoc.RoundingMode.HALF_EVEN );   // 12.4950：除法需要舍入模式
string text = total.ToString();            // "24.9900"：小数点后总是 SCALE 位

Money m = 5;                               // ✗ 无法编译：5 个单位还是 5.0000？
Money.Parse( "19.99999" );                 // ✗ 错误：超出 scale 的非零数字
```

<details>
<summary>各语言中的 decimal 类型</summary>

| 语言 | 类型 |
|:--|:--|
| C# | `readonly struct Money`，带 `Units`（按范围为 `sbyte` … `long`，超过 18 位为 `Int128`）、`ToString`、`TryFormat( Span<char> )`、`Parse` / `TryParse`；不超过 28 位时可与 `System.Decimal` 互相转换 |
| Java | 单位字段（`byte` … `long`，超过 18 位时如 `Int128` 为两个 `long`），带 TYPE_USE 标注 `@Money`；该标注携带常量以及基于 `AdHoc.Decimal` 和 `AdHoc.Int128` 的 `Money.Units.str` / `chars` / `parse` |
| TypeScript | 不超过 15 位为 `type Money = number`，更宽为 `bigint`；命名空间 `Money` 带常量、`toString`、`toAscii`、`parse`，基于 `Decimal` 类 |
| Rust | `#[repr(transparent)] pub struct Money(pub i64)`（按范围为 `i8` … `i64`，超过 18 位为 `i128`），带 `Display`、`FromStr`、`to_chars`、`from_chars` |
| Go | `type Money int64`（超过 18 位为 `AdHoc.Int128`），带 `String`、`AppendText`、`ParseMoney`；可用作 `map` 的键 |
| C++ | `struct Money final`，带 `units`、`==`、`<=>`、哈希、`to_chars` / `from_chars`、`ToString`、`Parse` |
| C | `typedef int64_t <前缀>Money`（超过 18 位为 `adhoc·Int128`），带常量以及 `·to_chars` / `·from_chars` |
| Swift | 主机命名空间中的 `public struct Money`，带 `units`（按范围为 `Int8` … `Int64`，超过 18 位为 `Int128`）、常量、`to_chars` / `from_chars`、`description`、`init?( String )`、`parse`（`throws( ParseError )`）；它遵循 `org.unirail.AdHoc.helpers.decimal.Decimal` |
| Dart | 不超过 18 位为 `extension type const Money( int v ) implements int`，更宽为 `extension type const Money( (int, int) v )`（记录 `( hi, lo )`）；字段保存单位数；静态常量、`toString_`、`toAscii`、`parse`（超过 18 位时还有基于 `AdHoc.Int128` 的 `parse_`） |
| Python | `class Money( org.unirail.Decimal )`，不可变，基于 `units`（Python 的 `int`，按 ±（10^precision − 1）检查）；`PRECISION`、`SCALE`、`MIN`、`MAX`，精确的 `parse`，小数点后 `SCALE` 位的 `str`，类型自带 `==`、哈希和顺序；pack 内保存单位数，由 getter 创建对象 |

集合中元素的类型取决于语言：

- 如果语言的集合是泛型的，元素就是 decimal 类型。这适用于 C#、Rust、Go、C++、Swift、Python，以及 TypeScript 的 `Set` 和 `Map`。
- 在 Java、C 和 Dart 中，以及 TypeScript 的类型化数组中，元素仍是单位整数。在 Dart 中，超过 18 位时，元素是记录 `( hi, lo )`。

</details>

算术是精确的，并且在所有语言中相同：

- 加法、减法、取负和绝对值在同一 scale 内进行。它们从不舍入。
- 有些运算需要显式的舍入模式：
  - 乘以或除以另一个 decimal（按它自己的 scale，结果为接收者的 scale），
  - 乘以或除以整数或 10^n，
  - 改变 scale，
  - 转换为整数，以及从 `double` 转换。
- 舍入模式是 `java.math.RoundingMode` 的八种模式：`UP`、`DOWN`、`CEILING`、`FLOOR`、`HALF_UP`、`HALF_DOWN`、`HALF_EVEN`、`UNNECESSARY`。如果需要舍入，`UNNECESSARY` 给出错误。
- 溢出是错误。结果超出类型的 ±（10^precision − 1）也是错误。值绝不会静默回绕。

<details>
<summary>各语言中的 decimal 算术</summary>

在 C#、Go、C++、Rust、Swift 和 Python 中，只有一个 decimal 字段的 pack 带有 decimal 类型的访问器。在 Swift 和 Rust 中，字段 `v` 的访问器是 `v()` 和 `set_v( … )`。Swift 在 `value` 中保存单位数，Rust 在 `v` 中保存单位数。

| 语言 | 算术 |
|:--|:--|
| C# | 带范围检查的运算符 `+ - 一元-`，`Multiply` / `Divide( other, AdHoc.RoundingMode )`、按整数的 `MultiplyBy( n )` 和 `DivideBy( n, mode )`、`Rescale`、`ToLong`、`FromDouble`；错误为 `OverflowException`、`ArithmeticException` |
| Java | 带范围检查的 `Money.Units.add` / `multiply( a, b, RoundingMode )` / `divide` …，基于 `AdHoc.Decimal`（超过 18 位用 `…128` 方法） |
| TypeScript | 类型命名空间的函数：`Money.add`、`multiply( a, b, mode )`、`divide`、`rescale`、`toInteger`；溢出时 `RangeError` |
| Rust | trait `Decimal`：`checked_add`、`checked_mul( o, RoundingMode )`、`checked_div`、`rescale`、`convert` → `Option`；`+ -` 溢出时 panic |
| Go | 方法 `Add`、`Sub`、`Mul( o, mode )`、`Div( o, mode )`、`Rescale`、`ToLong` → `( T, error )` |
| C++ | 运算符 `+ - += -=`，`mul` / `div( o, RoundingMode )`、`rescale`、`to_long`。错误：`std::overflow_error`、`std::domain_error` |
| C | 函数 `…Money·add( a, b, &out )`、`·mul( a, b, mode, &out )`、`·div`、`·rescale` → `bool` |
| Swift | 协议 `org.unirail.AdHoc.helpers.decimal.Decimal`：`checked_add`、`checked_sub`、`checked_neg`、`checked_mul( o, mode )`、`checked_div( o, mode )`、`checked_mul_int`、`checked_div_int`、`checked_mul_pow10`、`checked_div_pow10`、`rescale`、`convert`、`to_i64`、`from_f64` → 溢出时 `nil`；运算符 `+ - <` 和一元 `-`，`+ -` 溢出时陷入（trap）；模式 `.Up` … `.HalfEven`、`.Unnecessary` |
| Dart | 类型基于单位数的静态函数：`Money.add`、`subtract`、`multiply( a, b, mode )`、`divide`、`multiplyDecimal`、`rescale`、`toInteger`、`fromNumber` …。超过 18 位：基于 `AdHoc.Int128` 的 `add_`、`multiply_` …。模式：`AdHoc.RoundingMode`。错误：`RangeError` |
| Python | 运算符 `+ - 一元- abs`（`OverflowError`），`multiply` / `divide( other, mode )`（`other` 为任意类型的 decimal，或带 `scale =` 的单位数 `int`），`scale_by_power_of_10`、`rescale`、`to_int`、`from_float`、`from_decimal` / `to_decimal`（`decimal.Decimal`）。如果结果可能被舍入，必须给出 `org.unirail.RoundingMode`。如果 `UNNECESSARY` 必须舍入，它抛出 `ArithmeticError` |

</details>

<a id="longjs-and-ulongjs"></a>
### longJS 和 ulongJS

TypeScript 的 `number` 只在 −（2⁵³ − 1）到 2⁵³ − 1 之间精确表示整数。超出这个范围时，64 位字段在 TypeScript 中需要 `BigInt`。用 `BigInt` 计算更慢。这对 TypeScript 主机发送或接收的 64 位字段很重要。如果这种字段的值在这个范围内，请把它声明为 `longJS` 或 `ulongJS`，而不是 `long` 或 `ulong`。

`org.unirail.Meta` 把这两种类型声明为带范围的 `long` 和 `ulong` 的 [TYPEDEF](#typedef)：

```csharp
public class longJS {  [MinMax(-0x10000000000000, 0xFFFFFFFFFFFFE)] long  TYPEDEF; }   // −2⁵² … 2⁵² − 2
public class ulongJS { [MinMax(0, 0x1FFFFFFFFFFFFE)]                ulong TYPEDEF; }   // 0 … 2⁵³ − 2
```

每个范围为“无值”留出一个空闲编码，这个编码仍然能放进 53 位。因此，TypeScript 对 `longJS?` 或 `ulongJS?` 字段也使用 `number`。对这些类型的数组、`Map` 或 `Set` 的条目，它也使用 `number`。在 TypeScript 主机上：

```csharp
long    id;       // ✗ 字段是 bigint
longJS  id;       // ✓ 普通的 number
longJS? parent;   // ✓ 也是 number，可选
```

如果你自己的范围的值和 null 编码都不超过 2⁵³，它也是 `number`。例如，`[A(0, 0x1FFFFFFFFFFFFE)] long?` 是 `number`，而 `[A(0, 0x1FFFFFFFFFFFFF)] long?` 不是。

**保证只针对存储的值。** TypeScript 主机把 `longJS` 或 `ulongJS` 字段保存在 `number` 中，从不保存在 `BigInt` 中。（存储的值即[值的三层：exT、inT、ioT](#value-layers-ext-int-iot)中的 inT。）没有偏移时，getter 和 setter 给出并接受同一个 `number`。如果存储的值带偏移，getter 会把偏移加回去。这时结果可能超出安全范围而成为 `BigInt`。

这些类型是范围。因此，它们与其他所有 `[MinMax]` 字段一样，在线上更窄（见[值如何变成字节](#how-values-become-bytes)）。凡是可以放类型的地方，都可以使用它们：

```csharp
class Ledger
{
    longJS                   balance;
    ulongJS?                 last_tx;             // 可选
    [D(10)] longJS[]         recent_balances;     // 恰好 10 项
    [D(10)] ulongJS?[,,]     sizes;               // 至多 10 个可为空的项
    Map<longJS, ulongJS?>    totals;
}
```

<a id="optional-fields"></a>
### 可选字段

如果字段可以没有值，它就是**可选的**。要声明可选的值类型，请在类型后加 `?`（`int?`、`byte?`、`MyEnum?`）。直接位于 pack 中的引用类型（字符串、pack、数组、映射和集合）总是可选的。它们不需要 `?`。在集合中，项类型上的 `?` 使项可选：

```csharp
class Packet
{
    string    user;            // 可选：引用类型总是可选的
    string[]  tags;            // 字段可选；项不可选
    string?[] emails;          // 字段及其项都可选
    uint?     optional_field;  // 一个可选的 uint
}
```

| 声明 | 字段可以缺席 | 项可以为 null |
|:--|:--|:--|
| `int count;` | 否 | - |
| `int? count;` | 是 | - |
| `string name;`、`Point origin;` | 是 | - |
| `int[] ids;`、`Set<int> ids;` | 是 | 否 |
| `int?[] ids;`、`Set<int?> ids;` | 是 | 是 |
| `Map<string?, int?> scores;` | 是 | 一个 null 键，以及 null 值 |

<details>
<summary>示例：可选的枚举、pack 和 varint</summary>

一个示例，含有可选的枚举、pack 和 varint 整数：

```csharp
public class QuitRoomResponse
{
    MID?     mid;           // 一个可选枚举
    [X] int? result;        // 一个可选 varint
    [X] int? rid;
}

public class RoomChangeResponse
{
    MID?      mid;
    RoomInfo? roomInfo;     // 允许写 ?，但不改变任何行为：pack 字段总是可选的
}
```

</details>

**生成器产出什么。** 如果引用类型的字段没有值，它就是 `null`。可选基元在 API 中保留其普通类型，并多出两个成员。在 C# 中，对 pack `PlayerEvent` 中的 `[X] long? event_id;`：

```csharp
public long event_id { get; set; } = PlayerEvent.event_id__.NULL;            // 值
public bool event_id_hasValue => event_id != PlayerEvent.event_id__.NULL;    // 有值吗？
public void event_id_to_null() => event_id = PlayerEvent.event_id__.NULL;    // 使其缺席
```

`event_id__.NULL` 是值类型的一个编码。字段用这个编码表示“缺席”。要知道字段是否有值，请用 `_hasValue`。要移除值，请用 `_to_null()`：

```csharp
if( ev.event_id == 0 ) …                          // ✗ 猜测：缺席是保留的编码，而不是 "0"
if( ev.event_id_hasValue ) use( ev.event_id );    // ✓
ev.event_id_to_null();                            // ✓ 字段再次缺席
```

在线上，缺席的字段占一位，或占用位字段的一个空闲编码。见[值如何变成字节](#how-values-become-bytes)。

<a id="strings"></a>
### 字符串

`string` 字段是不可变的字符序列。默认情况下，它至多容纳 255 个字符。要改变这个上限：

- `[D(+N)]` 设置单个字段的上限。
- `_DefaultMaxLengthOf.Strings` 设置整个项目的默认值（见[集合上限](#collection-limits-_defaultmaxlengthof)）。

```csharp
class Packet
{
    string             string_field_with_max_255_chars;
    [D(+6)]    string  string_field_with_max_6_chars;
    [D(+7000)] string  string_field_with_max_7000_chars;
}
```

上限按 UTF-16 码元计数。这是 C#、Java 和 JavaScript 中字符串的单位。基本多文种平面之外的字符（例如 emoji）计为两个码元。对 `[D(+6)] string` 字段：

- `"Привет"` 是 6 个码元。它放得下。
- `"hi 👋👋"` 是 3 + 2 + 2 = 7 个码元。它放不下。

如果你在许多字段中使用同一种字符串类型，请把它声明一次，作为 [TYPEDEF](#typedef)：

```csharp
class max_6_chars_string { [D(+6)] string TYPEDEF; }

class Packet
{
    string             string_field_with_max_255_chars;
    max_6_chars_string string_field_with_max_6_chars;
}
```

**生成器产出什么。** 生成器生成一个可为空的字符串属性，以及紧挨着它的上限常量。在 C# 中：

```csharp
public string? objective { get; set; } = null;
public partial struct objective__ { public const int STR_LEN_MAX = 100; }
```

字符串如何编码见[值如何变成字节](#how-values-become-bytes)。有时一侧必须以原始 UTF-8 字节接收字符串，以便不解析就存储或中继它。这时该字符串是 trim 过的字段。见 [Trims](#trims)。

<a id="arrays-constant-fixed-and-dynamic-length"></a>
### 数组：恒定、固定和动态长度

数组字段持有同一种类型的项。方括号选择三种形态之一。逗号不是装饰：它们决定形态。

| 声明 | 形态 | 一个值的长度 | 线上的长度 |
|:--|:--|:--|:--|
| `T[]` | 恒定长度 | 恰好是声明的长度 | 从不发送 |
| `T[,]` | 创建时固定 | 创建字段时设定，至多声明的长度。字段只有一个长度 | 发送一次 |
| `T[,,]` | 动态 | 每个值有自己的长度，至多声明的长度（一个列表） | 随每个值发送 |

`[D(N)]` 设置声明的长度。没有它时，长度是 255（`_DefaultMaxLengthOf.Arrays`）。数组中的 `string` 保留自己的上限。你在同一个特性中用 `+N` 设置它：

```csharp
class Dim_forms
{
    [D(10)] int[]     arr10_ints;     // 恰好 10 个 int；线上不发送长度
    [D(10)] int[,]    fix10_ints;     // 至多 10 个，字段创建时固定
    [D(10)] int[,,]   list10_ints;    // 至多 10 个，每个值有自己的长度

    [D(10)] int?[]    arr10_ints_Q;   // 10 个可选的 int

    string?[]               strs;           // 255 个字符串，每个至多 255 字符
    [D(100, +10)] string?[] arr100_strs10;  // 100 个字符串，每个至多 10 字符
}
```

对所有集合，长度都是项数。但数组和集合的写法不同：

```csharp
[D(300)]  int[]    reply;   // 恰好 300 个 int
[D(+300)] Set<int> reply;   // 至多 300 个互不相同的 int
```

<details>
<summary>生成器产出什么</summary>

三种形态在 API 上也有差别。在 C# 中：

| 形态 | 字段类型 | 创建 | 长度 | 赋入另一个长度的值 |
|:--|:--|:--|:--|:--|
| `T[]` | `int[]` | `arr10_ints_new()` | `arr10_ints_len` = `arr10_ints__.ARRAY_LEN` | 截断或用零填充到 `ARRAY_LEN` |
| `T[,]` | `int[]` | `fix10_ints_new(int size)` | `fix10_ints_len` | 截断到 `fix10_ints__.ARRAY_LEN_MAX` |
| `T[,,]` | `List<int>` | `list10_ints_new(int size)` | `list10_ints_len()` | 截断到 `list10_ints__.ARRAY_LEN_MAX` |

有些项使用运行时库的集合：

- 可以为 null 的项，例如 C# 中的 `NullablePrimitiveList<int>.RW`，
- 被 `[MinMax]` 收窄并打包进位中的项（`BitsList<byte>.RW`）。

你赋值时，字段的 setter（`fix10_ints(int[] src)`）接收这个值。setter 按最后一列所示，把值适配到声明的长度。

</details>

<a id="-or--whose-length-is-it"></a>
#### `[,]` 还是 `[,,]`：长度属于谁

`[,]` 的长度属于**字段**。你只设定一次，该字段的每个值都恰好是这个长度。`[,,]` 的长度属于**每个值**，并随值一起在线上发送。

在普通 pack 字段上，两种形式看起来一样。字段持有一个数组，在两种形式中这个数组都只有一个长度。当数组位于集合中时，它们就不同了：

- 作为 `Map` 的键或值，
- 作为 `Set` 的项，
- 作为另一个数组的元素。

![三行，每行一种数组形式。每行展示一个 Map 的三个键的值。T[] 是一行项方框，没有长度方框。集合中的 T[,]：一个长度方框，整个字段只写一次，随后是若干个等长的值。集合中的 T[,,]：每个值前面都有自己的长度方框，各值长度不同。](docs/img/dev-05-array-forms.zh-CN.svg)

| 声明                           | 长度                                                       |
|:-------------------------------|:-----------------------------------------------------------|
| `Map<string, string[,,]> tags` | 每个键都有一个自有长度的列表                               |
| `Map<string, string[,]> tags`  | map 中每个列表的长度**相同**，在创建 map 时设定             |
| `string[][,,] rows`            | 行数固定，每行各有自己的长度                               |
| `string[][,] rows`             | 行数固定，所有行长度相同                                   |

（`string[][,,]` 的哪对括号是外层数组，见[集合数组](#arrays-of-collections)。）

> [!WARNING]
> 在集合中，只对长度全部相同的值使用 `[,]`。例如矩阵的一行、固定大小的哈希。生成的代码不会以错误拒绝其他长度的值。它会把值适配到字段的长度。如果值的长度可能不同，请用 `[,,]`。例如多重映射、标签列表：
>
> ```csharp
> [Val: D(20)] Map<string, string[,]>  tags_by_user;   // ✗ 每个用户得到相同数量的标签
> [Val: D(20)] Map<string, string[,,]> tags_by_user;   // ✓ 每个用户有自己长度的列表，至多 20
> [Val: D(32)] Map<string, byte[,]>    hash_by_file;   // ✓ 所有哈希确实是同一大小
> ```

<a id="the-d-attribute"></a>
### `[D]` 特性

`[D(...)]` 声明字段的所有长度和维度。它的参数是数字、`const` 名称或 `[ValueFor]` 常量（见[常量与枚举](#constants-and-enums)）。每个数字前面的前缀说明这个数字是什么：

| 参数     | 含义                                                                                                                                                                                                   | 适用于                                             |
|:---------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|:---------------------------------------------------|
| `N`      | 数组的长度：`[]` 恰好 `N`，`[,]` 和 `[,,]` 至多 `N`。在[集合数组](#arrays-of-collections)上：当项（或 map、set 的键）是数组时，为内层数组的长度；否则为外层数组的长度                                     | 用 `[]`、`[,]` 或 `[,,]` 声明的字段                |
| `+N`     | 固有长度：`string` 至多 `N` 个字符，`Set` 或 `Map` 至多 `N` 项                                                                                                                                          | `string`、`Set`、`Map`，也可作为数组的项            |
| `-N`     | 一个长度为常量 `N` 的维度                                                                                                                                                                              | [多维数组](#multidimensional-arrays)               |
| `~N`     | 一个至多 `N` 的维度，在字段创建时固定                                                                                                                                                                   | [多维数组](#multidimensional-arrays)               |

<details>
<summary>AdHocAgent 对参数的检查</summary>

AdHocAgent 检查参数：

| 声明                                                   | 结果                                                                                                                                              |
|:-------------------------------------------------------|:--------------------------------------------------------------------------------------------------------------------------------------------------|
| 无参数的 `[D()]`                                       | 错误，退出码 2                                                                                                                                    |
| 字段没有 `[]`、`[,]` 或 `[,,]` 却用了 `N`              | 错误：*“… a number without a sign is the length of an array, and the field is not one. Declare it an array - `int[]`, `int[,]` - or write the length of a string or a collection as `+N`.”* |
| `+N` 用在非 `string`、`Set`、`Map` 上                  | 错误                                                                                                                                              |
| 数组上单个 `-N` 或 `~N`                                | 被接受为外层数组的长度。AdHocAgent 忽略前缀：括号决定形式。`[D(-3)] float[,]` 是创建时固定、至多 3 个元素的数组                                             |
| 不带括号的 `Map` 或 `Set` 上单个 `-N` 或 `~N`          | 错误                                                                                                                                              |
| 两个或更多 `-N` / `~N`                                 | 多维数组                                                                                                                                          |
| `[Key: D(...)]` 或 `[Val: D(...)]` 内的 `-N` 或 `~N`   | 错误：键和值不能是多维的                                                                                                                          |
| pack 头部字段上的 `[D]`                                | 错误：头部大小固定（见[由 pack 构建 pack](#building-packs-from-packs)） |

</details>

> [!TIP]
> 在普通数组上，把长度写成裸数字。括号选择形式。单个 `-N` 或 `~N` 看起来像一种形式，但它并不选择形式：
>
> ```csharp
> [D(-3)]   float[,]   waypoints;   // ✗ 读起来像"常量 3"，但 [,] 使它成为"至多 3，创建时固定"
> [D(3)]    float[,]   waypoints;   // ✓ 同一个字段，直白的写法
> [D(+3)]   float[,]   waypoints;   // ✗ 错误：+N 用于 string、Set 或 Map
> [D(+100)] string     name;        // ✓ string 上的 +N
> [D(100)]  string     name;        // ✗ 错误：裸数字是数组长度，而该字段不是数组
> ```

<a id="collection-limits-_defaultmaxlengthof"></a>
### 集合上限：`_DefaultMaxLengthOf`

如果数组、map、set 或字符串没有显式长度，它的上限是 255 项（字符串为 255 个字符）。要为整个项目修改这些默认值，请声明一个名为 `_DefaultMaxLengthOf` 的枚举。在其中写入你想修改的成员：

```csharp
enum _DefaultMaxLengthOf
{
    Arrays  = 255,
    Maps    = 255,
    Sets    = 255,
    Strings = 255,
}
```

| 成员           | 默认值 | 适用于                                                                                                                                              |
|:---------------|:-------|:----------------------------------------------------------------------------------------------------------------------------------------------------|
| `Arrays`       | 255    | 没有 `N` 长度的数组                                                                                                                                  |
| `Maps`         | 255    | 没有 `+N` 的 map                                                                                                                                    |
| `Sets`         | 255    | 没有 `+N` 的 set                                                                                                                                    |
| `Strings`      | 255    | 没有 `+N` 的字符串                                                                                                                                   |
| `Uncompressed` | 1024   | 如果 pack 的长度永远不会超过这么多字节，它的变换链就失去压缩阶段。0 使所有 pack 都保留压缩。见[变换链](#transform-chains)                          |

- 你没有声明的成员保留默认值。AdHocAgent 忽略名字不同的成员，不给出消息。因此，请确认拼写正确：

  ```csharp
  enum _DefaultMaxLengthOf { Strings = 1000 }   // ✓ 只有字符串改变；数组、map 和 set 仍为 255
  enum _DefaultMaxLengthOf { String  = 1000 }   // ✗ 拼写错误：被忽略，字符串仍为 255
  ```
- 导入的项目可以声明自己的 `_DefaultMaxLengthOf`。导入的设置先应用，根项目的设置最后应用。因此，根项目优先（见[复用描述](#reusing-descriptions)）。
- 该枚举只配置 AdHocAgent。它不在生成的代码中。

<a id="map-and-set"></a>
### Map 和 Set

`org.unirail.Meta` 声明了 `Map<K, V>` 和 `Set<K>`。默认情况下，map 或 set 至多容纳 255 项。`[D(+N)]` 设置单个字段的上限。

```csharp
using org.unirail.Meta;

class Inventory
{
    [D(+20)] Set<uint>          max_20_uints_set;
    [D(+20)] Map<Point, uint>   map_of_max_20_items;
}
```

键、项和值可以是基元类型、字符串、枚举、pack、`DateTime`、`DateTimeDef` 类型和数组：

- 键类型上的 `?` 允许一个 null 键。
- 值类型或项类型上的 `?` 允许 null 值。

```csharp
class Collections
{
    Set<byte?>           bytes_or_null;     // 项可以为 null
    Set<Point3>          points;            // pack 作为项
    Set<int[]>           arrays;            // 数组作为项
    Map<string?, int>    by_name;           // 允许一个 null 键
    Map<Point2, Point3>  pack_to_pack;      // 两侧都是 pack
    Map<Mode?, Mode?>    enum_to_enum;      // 枚举，两侧都可为空
    Map<DateTime, int>   by_time;
    Map<int, bool>       flags;             // bool 作为值（VALUE）没问题
}
```

用作键或值的数组通常是 `[,,]`：每个项各有自己的长度。用 `[,]` 时，map 的所有键（或所有值）长度相同。见[长度属于谁](#-or--whose-length-is-it)。

有些键携带的信息太少，没有用处。AdHocAgent 拒绝它们：

| 声明                                     | 结果                                                                                                                                         |
|:-----------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------|
| `Set<bool>`、`Set<bool?>`                | 错误：*“The field `…` (…) is a Set of `bool`: it can hold only true and false. Use two bool fields, or a [Flags] enum.”*                                                                     |
| `Map<bool, V>`                           | 错误：*“The field `…` (…) is a Map keyed by `bool`: it can hold two entries only. Use two fields, one for each key.”*                                                          |
| 键是空 pack 的 `Map`                     | 错误。空 pack 只携带它的存在性（见 [Packs](#packs)） |
| 项是空 pack 的 `Set`                     | 错误，原因与 `Set<bool>` 相同（见[空 pack 作为字段类型](#an-empty-pack-as-a-field-type)）                                                     |
| `Map` 或 `Set` 嵌套在 `Map` 或 `Set` 内  | 不支持。AdHocAgent 以 *“The field … (…) has the type …, which is not a type AdHoc knows”* 停止（退出码 23）。用 pack 作为值                                                                   |

应改为这样声明：

```csharp
Set<bool>              seen;      // ✗ 只有两种可能的项
bool                   seen_yes;  // ✓ 两个 bool 字段，或一个 [Flags] 枚举
bool                   seen_no;

Map<int, Map<int, int>> grid;     // ✗ Map 嵌套在 Map 内
class Row { [D(+100)] Map<int, int> cells; }
Map<int, Row>           grid;     // ✓ 作为值的 pack 持有内层 map
```

<details>
<summary>生成器产出什么</summary>

在 C# 中，map 是 `Dictionary<K, V>`，set 是 `HashSet<K>`。每一种都有创建它的方法、添加项的方法，以及作为常量的上限：

```csharp
public Dictionary<string, int>? _event_data;
public Dictionary<string, int>? event_data_new(int _items) { ... }
public bool event_data(string key, int value) { ... }   // 键是新键时为 true
public interface event_data__
{
    public const int TYPE_LEN_MAX = 50;                    // [D(+50)]
    public struct Key { public const int STR_LEN_MAX = 100; }
}
```

</details>

<a id="key-and-val-attribute-targets"></a>
### `[Key:]` 和 `[Val:]` 特性目标

`Map` 或 `Set` 字段上的特性作用于集合本身。要把特性应用到键类型或值类型，请使用 C# 特性目标：

- `[Key: ...]` 用于 `Map` 的键或 `Set` 的项，
- `[Val: ...]` 用于 `Map` 的值。

```csharp
[Key: D(+30)]               // 每个字符串键：至多 30 个字符
[Val: D(100), X]            // 每个值：至多 100 个 int 的列表，ZigZag varint
Map<string, int[,,]> MAP;

[D(+70)]                    // 这个 set：至多 70 项
[Key: D(30)]                // 每个项：至多 30 个 double 的列表
Set<double[,,]> SET;
```

| 规则                                                           | 否则                                                                                                                            |
|:---------------------------------------------------------------|:--------------------------------------------------------------------------------------------------------------------------------|
| `[Val:]` 只能用在 `Map` 字段上                                 | 错误，退出码 2                                                                                                                    |
| `[Key:]` 只能用在 `Map` 或 `Set` 字段上                        | 错误，退出码 2                                                                                                                    |
| 目标中的 `[D]` 只能使用 `N` 和 `+N`                            | 错误：键和值不能是多维的                                                                                                          |
| `[Key: D(+N)]` 只能用在字符串键或项上                          | 错误：AdHocAgent 拒绝 `[Key: D(+30)] Set<double[,,]>`。列表键用 `[Key: D(30)]`                                                   |
| `[Val: D(+N)]` 只能用在字符串值上                              | 错误：`+N` 是字符串、Map 或 Set 的长度。`[Val: D(+100)] Map<int, string>` 没有问题 |
| `[Val: D(N)]` 只能用在数组值上                                 | 错误：对于值不是数组的 Map 数组，把数组的长度写在字段本身上。`[D(10)] Map<int, string>[]` 没有问题 |

varint 特性以同样方式应用到元素（见[值如何变成字节](#how-values-become-bytes)）：

```csharp
class Counters
{
    [Val: X]          Map<uint, int>           deltas;      // ZigZag varint 值
    [Key: V] [Val: V] Map<uint, uint>          both;        // varint 键和值
    [Key: X]          Set<int>                 ids;         // varint 项
    [D(-3, ~3, +200)] [Val: D(100), X] Map<Str30, int[,]>[] grids;   // 3 × (≤3) 个至多 200 项的 map；每个值是
                                                                       // 一个至多 100 个 varint int 的数组，每个 map 一个长度
}                                                                      // （Str30 是 TYPEDEF，见下文）
```

> [!TIP]
> 每个特性列表只作用于它自己的目标。列表的顺序不重要：
>
> - 不带目标的列表作用于字段。
> - `[Key: ...]` 作用于键或项。
> - `[Val: ...]` 作用于值。
>
> `[D(+50)] [Val: X] Map<uint, int>` 和 `[Val: X] [D(+50)] Map<uint, int>` 是同一个字段。如果许多 map 使用同一个字符串上限，用字符串 [TYPEDEF](#typedef) 作为值更清晰（`Map<int, max_100_chars_string>`）。

如果许多字段使用复杂的键和值类型，TYPEDEF 能让它们更清晰：

```csharp
class string_max_30_chars   { [D(+30)] string TYPEDEF; }
class list_of_max_100_ints  { [D(100), X] int[,,] TYPEDEF; }

class Lookup
{
    Map<string_max_30_chars, list_of_max_100_ints>[,,] MAP;    // 这种 map 的列表
}
```

<a id="multidimensional-arrays"></a>
### 多维数组

**多维数组**是有两个或更多维度的字段。每个维度的长度是常量，或在字段创建时固定。要声明它，请使用两个或更多带前缀的 `[D]` 参数，每个维度一个。字段不需要括号：

| 参数 | 维度                             |
|:-----|:---------------------------------|
| `-N` | 常量长度 `N`                     |
| `~N` | 至多 `N`，在字段创建时固定       |

```csharp
class Pack
{
    [D(-2, -3, -4)] int     ints;                         // 2 × 3 × 4 个 int
    [D(-2, ~3, ~4)] Point   points;                       // 2 × (≤3) × (≤4) 个 Point
    [D(-2, -3, -4)] string  strings_with_max_255_chars;   // 2 × 3 × 4 个字符串
    [D(-5, -12, +40)] string? labels;                     // 5 × 12 个可为空的字符串，每个至多 40 字符
}
```

> [!CAUTION]
> 请写出前缀。`[D(2, 3)]` 不是 2 × 3 数组。不带前缀的数字是数组长度，它们需要括号。
>
> ```csharp
> [D(2, 3)]   int grid;   // ✗ 错误：不带符号的数字是数组的长度，而该字段不是数组
> [D(-2, -3)] int grid;   // ✓ 2 × 3 个 int
> ```

一个字段至多有 32 个维度。超过时，AdHocAgent 停止（退出码 2）：“[D] on the field … (…) declares … dimensions. A field has at most 32.”

**生成器产出什么。** 各维度保持声明的顺序：

- `-N` 维度总是恰好有 `N` 个单元格。
- `~N` 维度在你的代码创建字段时获得长度，至多 `N`。之后该维度保持这个长度。

要访问一个单元格，请为每个维度使用一个索引。成员名称请从你生成的代码中复制。

如果字段只有一个 `~N` 维度，它的长度等于字段存储的长度除以各 `-N` 维度。你可以直接给存储赋值，长度随之改变。如果字段有两个或更多 `~N` 维度，存储无法给出它们的长度。因此，你只能用 `<field>_new( d0, d1, … )` 创建存储。在 pack 之外，存储是只读的：

```csharp
[D(-2, ~3)] int grid;   // grid = new int[ 2 * 5 ] ✓ - grid_d1 为 5
[D(~3, ~4)] int both;   // both_new( 2, 4 ) ✓ - 从外部给 both 赋值无法编译
```

**作为集合的单元格。** 括号让每个单元格成为集合：

- 只有一对括号时，每个单元格就是那个数组。`[D(-7, -34)] string?[] blocks;` 是一个 7 × 34 数组。它的单元格是 255 个可为空字符串的数组。
- 有两对括号时，维度取代外层那对括号，每个单元格是内层数组。`[D(-5, ~12, 6)] string[,][] grid;` 是一个 5 ×（≤12）数组。它的单元格是恰好 6 个字符串的数组。
- 带括号的 map 或 set 变成 map 或 set 的多维数组。维度取代括号。

```csharp
class Grids
{
    [D(-3, ~3)]       Map<int[], byte?>[]  maps;          // 3 × (≤3) 个 map，每个至多 255 项
    [D(+100, -3, ~3)] Map<int, string>[]   maps_100;      // 3 × (≤3) 个 map，每个至多 100 项
    [D(-3, ~69, +10)] [Key: D(+100)] Set<string?>[] sets; // 3 × (≤69) 个 set，每个至多 10 个字符串，每个字符串至多 100 字符
}
```

<a id="arrays-of-collections"></a>
### 集合数组

**集合数组**是项为数组、map 或 set 的数组。要声明它，请使用第二对括号。AdHoc 完全按 C# 的方式读取类型。C# 有两条规则决定哪对括号是外层数组：

1. **两对之间没有 `?` 时，左边那对是外层数组。** `string[][,,]` 是字符串列表（`[,,]`）的数组（`[]`）。这是 C# 交错数组的规则。
2. **两对之间的 `?` 封闭元素类型。** 在 `string?[]?[,,]` 中，元素是可为空的数组 `string?[]?`。`?` 之后的那对是外层数组：可为空定长数组的列表（`[,,]`）。

![两个用颜色标注的声明。上方：[D (-100, 20, +50)] string?[][,,] a;。同一种颜色标出 -100 和左侧括号对：外层数组，恰好 100 个元素。第二种颜色标出 20 和右侧括号对：每个内层列表至多容纳 20 个。第三种颜色标出 +50 和 string：至多 50 个字符。第四种颜色标出 ?：字符串可为 null。一幅小图把外层数组画成 100 个槽位。每个槽位持有一个自有长度的列表。下方：string?[]?[,,] d;。一个方框把 string?[]? 标为元素，即可为空的定长数组。一个标记表明 ? 之后的 [,,] 是外层列表。](docs/img/dev-05-nested-declaration.zh-CN.svg)

`[D]` 参数遵循同样的划分：

- 裸 `N` 是元素（内层）数组的长度。
- 单个 `-N` 或 `~N` 是外层数组的长度。括号决定它的形式。
- `+N` 是字符串的长度，或 map 和 set 的长度。

| 声明                                | 外层数组                            | 元素                                                                          |
|:------------------------------------|:------------------------------------|:------------------------------------------------------------------------------|
| `[D(-100)] string?[][,,] a;`        | `[]`：恰好 100                       | `[,,]`：至多 255 个可为空字符串的列表                                          |
| `[D(+50, -100)] string?[,,][,] b;`  | `[,,]`：至多 100                     | `[,]`：单一长度的数组，创建时设定。字符串至多 50 个字符                         |
| `[D(~11, 12, +13)] string?[,][] c;` | `[,]`：至多 11，创建时固定            | `[]`：恰好 12 个可为空字符串的数组，字符串至多 13 个字符                        |
| `string?[]?[,,] d;`                 | `[,,]`：至多 255                     | `[]?`：可为空的数组，每个恰好 255 个可为空字符串                               |
| `Map<int[,,], int[,,]>[,] e;`       | `[,]`：至多 255，创建时固定           | map                                                                           |
| `[D(3)] Set<Item>[] f;`             | `[]`：恰好 3                         | 至多 255 个 `Item` pack 的 set                                                |
| `Map<int[,,]?, byte[,]>?[]? g;`     | `[]`：恰好 255                       | 可为空的 map。键是可为空的 int 列表，值是单一长度的 byte 数组                  |

每一层都有自己的可为空性：

- 字段（总是可选），
- 内层集合（`Set<int>?[]`、`T[]?[,,]`），
- 项（`T?`），
- map 的键和值（`Map<K?, V?>`）。

**生成器产出什么。** 在生成的代码中，外层数组和内层集合保持各自的形式。以上面的 `b` 为例：

- 外层 `[,,]` 容纳至多 100 个元素。
- 每个元素是一个只有一个长度的数组，这个长度在字段创建时设定。
- 每个字符串容纳至多 50 个字符。

每一层的上限都是字段的常量，与普通数组一样（`ARRAY_LEN_MAX`、`STR_LEN_MAX`、...）。成员名称请从你生成的代码中复制。

<a id="packs-and-enums-as-field-types"></a>
### pack 和枚举作为字段类型

如果字段的类型是 pack，该字段在父级中携带这个 pack 的完整实例。如果字段的类型是枚举，该字段携带枚举常量之一。pack 字段总是可选的。枚举字段加 `?` 才可选。

<details>
<summary>示例：pack 和枚举作为字段类型</summary>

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
                MID?     mid;           // 一个可选枚举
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
                RoomInfo? roomInfo;     // 在项目级声明的 pack

                public class EnterRoomRequest
                {
                    MID?     mid;
                    RoomType tYpe;      // `type` 在目标语言中是保留字
                    [X] int  rank;
                }
            }
        }

        // @MyProject3：项目中的每个 pack，包括声明在主机内部和其他 pack 内部的（见 Pack Sets）
        interface MainConnection : Connects<Server, Client>{ [_____lr_____<@MyProject3>] struct Start { } }
    }
}
```

</details>

**递归 pack。** pack 可以直接引用自身，也可以通过其他 pack 引用自身。树就是一个含有自身集合的 pack：

```csharp
class Folder
{
    string                    name;
    [D(65535)] Folder[,,]     folders;   // 子文件夹：pack 引用自身
    [D(65535)] FileEntry[,,]  files;
}

class FileEntry
{
    string                    name;
    ulong                     size;
    [D(32)] Binary[]          sha256;
}
```

经过多个 pack 的循环也是允许的（`A` 有 `B`，`B` 有 `A`）。AdHocAgent 会找到这些循环。你不需要为它们额外声明任何东西。

如果只有一个 pack 使用某个枚举，你可以在该 pack 中声明这个枚举（见 [Packs](#packs) 中的嵌套 pack）。

枚举作为字段类型的规则见[常量与枚举](#constants-and-enums)：

- 枚举至少需要两个常量。`[Role]` 枚举需要一个。
- 如果枚举的所有常量都是同一个值，该枚举变成 `bool`。
- `struct` 或 `interface` 常量集不能作字段类型。

没有实例字段的类作为字段类型会变成 `bool`。分支发送的空 pack 是这样，没有分支发送的常量集也是这样。见 [Packs](#packs) 中的空 pack。

你可以在一个 pack 中同时使用本章的各种类型：

```csharp
class max_100_chars_string { [D(+100)] string TYPEDEF; }

class TeamCoordination
{
    public uint                        team_id;
    [D(-3)]   float[,]                 waypoints;   // 至多 3 个，创建时固定
    max_100_chars_string               objective;
    [D(+10)]  Set<max_100_chars_string> members;    // 至多 10 个名字
    [D(100)]  Binary[,]                raw_data;    // 至多 100 字节
    [D(+50)]  Map<max_100_chars_string, int> scores;
}
```

<a id="binary"></a>
### Binary

`Binary`（来自 `org.unirail.Meta`）是原始字节。`Binary` 数组是一串字节，AdHoc 发送和接收它，但不解释它。有了 `Binary`，同样的字节在每种语言中得到常用的类型：Java 中是有符号 `byte`，C# 中是无符号 `byte`。

| 语言       | `[D(N)] Binary[]`                 | `Binary[,]`                     | `Binary[,,]`                    |
|:-----------|:----------------------------------|:--------------------------------|:--------------------------------|
| C#         | `byte[]`                          | `byte[]`                        | `List<byte>`                    |
| Java       | `byte[]`（有符号）                | `byte[]`（有符号）              | `ByteList.RW`                   |
| TypeScript | `Uint8Array`                      | `Uint8Array`                    | `Uint8List.RW`                  |
| Rust       | `[u8; N]`                         | `Vec<u8>`                       | `Vec<u8>`                       |
| Go         | `[]uint8`                         | `[]uint8`                       | `[]uint8`                       |
| C++        | `std::array< std::uint8_t, N >`   | `std::vector< std::uint8_t >`   | `std::vector< std::uint8_t >`   |
| C          | `uint8_t [N]`                     | `adhoc·Vec_u8`                  | `adhoc·collections·UByteList`   |
| Swift      | `InlineArray< N, UInt8 >`         | `[UInt8]`                       | `[UInt8]`                       |
| Dart       | `Uint8List`                       | `Uint8List`                     | `Uint8List_RW`                  |
| Python     | `Array[int]`，可从 `bytes`、`bytearray`、`memoryview` 或任意缓冲区设置 | 与 `[D(N)] Binary[]` 相同 | `List[int]`   |

数组字段可以没有值。各语言这样表示没有值的数组：

- Rust：`Option<…>`。
- C++：`std::optional< … >`。
- Swift：可选值（`nil`）。
- C：数组带一个 `bool` 标志 `<field>_some`。
- Python：`None`。
- 其他语言：`null`（Go 中为 `nil`）。

在 Python 中，`Array` 和 `List`（`org.unirail.collections`）是字段的视图。你的代码就地读取它们。

对**长度属于格式**的字节，用 `Binary` 数组：哈希、签名、固定大小的标签。定长数组不发送长度。值只有数组本身：

```csharp
using org.unirail.Meta;

class Result
{
    [D(32)] Binary[] sha256;   // 恰好 32 字节，无长度前缀
    [D(4)]  Binary[] tag;      // 恰好 4 字节
}
```

有时字节的长度是值的属性（blob、序列化对象、文件）。对这样的字节，`File` 或 `Stream` 字段通常更好。它在套接字缓冲区和信道之间移动字节，不把它们存进数组。如何在 `Binary`、`File` 和 `Stream` 之间选择，见[流](#streams)。

<details>
<summary>抽象 pack 的 Binary 字段</summary>

**抽象 pack 的 `Binary` 字段。** 你的主机可以自己实现 pack（抽象实现，见[主机、语言、生成的代码](#hosts-languages-generated-code)）。这时没有数组可填。在 C#、Java、TypeScript、Go、C++ 和 Dart 中，pack 改为得到套接字缓冲区的一个窗口。窗口从元素 `item` 开始，包含：

- 主机接收时：这部分缓冲区持有的字段字节；
- 主机发送时：这部分缓冲区为字段字节留出的空间。

你的代码按需要读取或填充窗口：放进数组、放进另一个缓冲区、直接写入文件。编解码器对每一部分调用一次该方法。调用之后，无论你的代码对窗口做了什么，编解码器都越过窗口前进。对于字段 `data`，窗口方法是：

| 语言       | 接收                                                                                            | 发送                                                                                                  |
|:-----------|:------------------------------------------------------------------------------------------------|:------------------------------------------------------------------------------------------------------|
| C#         | `void _data(Base_.Receiver ctx, Base_.Receiver.Slot __slot, int item, ReadOnlySpan<byte> src)`  | `void _data(Base_.Transmitter ctx, Base_.Transmitter.Slot __slot, int item, Span<byte> dst)`          |
| Java       | `void _data(Base_.Receiver ctx, Base_.Receiver.Slot __slot, int item, java.nio.ByteBuffer src)` | `void _data(Base_.Transmitter ctx, Base_.Transmitter.Slot __slot, int item, java.nio.ByteBuffer dst)` |
| TypeScript | `_dataˎ(ctx: Base_.Receiver, __slot: Base_.Receiver.Slot, item: number, src: Uint8Array): void` | `_data̍(ctx: Base_.Transmitter, __slot: Base_.Transmitter.Slot, item: number, dst: Uint8Array): void`  |
| Go         | `Data_Set(ctx *Receiver_.Receiver, __slot *Receiver_.Slot, item int, src []byte)`               | `Data_Get(ctx *Transmitter_.Transmitter, __slot *Transmitter_.Slot, item int, dst []byte)`            |
| C++        | `void _data(rx::Rx& _src, std::int32_t item, org::unirail::AdHoc::Bytes src)`                   | `void _data(tx::Tx& _dst, std::int32_t item, org::unirail::AdHoc::MutableBytes dst) const`            |
| Rust       | 没有窗口：`fn _data_new(&mut self, len: usize) -> &mut [u8]` 给出编解码器复制字节进去的存储 | 没有窗口：`fn _data(&self) -> Option<&[u8]>` 给出编解码器复制出去的字节 |
| C          | 没有窗口：`gen·__·Pack·data_new(self, n)` 给出编解码器复制字节进去的存储 | 没有窗口：编解码器从字段访问器给出的存储中复制出字节 |
| Dart       | `void $data$g(Base_.Receiver ctx, Base_.Receiver_Slot __slot, int item, Uint8List src)`         | `void $data$v(Base_.Transmitter ctx, Base_.Transmitter_Slot __slot, int item, Uint8List dst)`         |
| Swift      | 没有窗口：`mutating func _data_mut(_ body: (inout [UInt8]?) …)` 借出编解码器复制字节进去的存储 | 没有窗口：`func _data(_ body: (borrowing [UInt8]?) …)` 借出编解码器复制出去的字节 |
| Python     | 抽象 pack 在主机的 C 部分中实现，与 C 相同 | 与 C 相同 |

TypeScript 名称以修饰字符结尾：接收用 U+02CE，发送用 U+030D。从生成的代码中复制这些名称。

其他方法与窗口方法一起工作：

- **接收。** 编解码器在第一个窗口之前调用 `_data_new(ctx, slot)`（Go 中为 `Data_new`），用于分配字段。如果发送长度（`[,]`、`[,,]`），该方法还接收 `items_count`。对 `[,,]` 字段，C# 和 Go 还有 `_data_done(ctx, slot, recent, total)`（`Data_done`）。收到最后一项时，编解码器调用它。
- **发送。** `_data()`（Go 中为 `Data()`）告知字段是否有值。`_data_len`（`Data_len()`）给出要发送的项数。

在 Rust、Swift 和 C 中，抽象 pack 把字段的存储交给编解码器。编解码器在套接字缓冲区与这个存储之间整块复制，与生成的 pack 相同。

同样的窗口适用于普通字段中所有单字节元素的数组。条件是元素按存储形式发送（`sbyte`、`byte`、单字节枚举）。这类数组用作 `Map` 或 `Set` 的键或值时，或者在多维数组中时，保留逐元素的方法。

</details>

<a id="typedef"></a>
### TYPEDEF

**TYPEDEF** 为一个字段类型起一个名字。它是别名，不是新类型。这种类型的字段就是被别名类型的字段，带有该类型的全部约束。当多个字段使用同一类型和同样的约束时，声明一个 TYPEDEF。这样，改动类型时只需改一处。

TYPEDEF 是一个只含一个字段的类，该字段的名字是 `TYPEDEF`。类名成为该字段类型的别名：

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

凡是能放类型的地方，都可以用 TYPEDEF：

- 字段；
- 数组元素（方括号留在字段上：`max_7000_chars_string[]`）；
- map 的键或 map 的值；
- set 的元素。

TYPEDEF 上的文档注释为别名撰写文档：

```csharp
/// 覆盖长文本的默认字符串上限（255 字符）。
class max_65_000_chars { [D(+65_000)] string TYPEDEF; }

/// 至多 30 个字符的字符串键。
class Str30 { [D(+30)] string? TYPEDEF; }

/// 至多 100 个 varint int 的变长列表。
class List100_intsX { [D(100), X] int[,,] TYPEDEF; }

class Lookup
{
    [D(-3, ~3, +200)] Map<Str30, List100_intsX>[] tables;
}
```

**随别名一起携带的内容。** 别名把 `TYPEDEF` 字段的以下属性交给每个使用它的字段：

- 类型及其可为空性；
- `[D]` 的长度和维度；
- `[S]` 和 `[MinMax]`；
- varint 特性 `[A]`、`[V]`、`[X]`。

varint 特性要声明在 TYPEDEF 上，而不是使用它的字段上：

```csharp
class my_varint_int_type { [X] int TYPEDEF; }   // 分布随别名传播到每个使用者
```

每项约束只在一处声明：在 TYPEDEF 上，或在字段上：

```csharp
class Name30 { [D(+30)] string TYPEDEF; }

[X] my_varint_int_type v;     // ✗ 退出码 2：varint 特性写在 TYPEDEF 上
my_varint_int_type     v;     // ✓ [X] 随别名而来
[D(+50)] Name30 name;         // ✗ 错误：TYPEDEF 已经设定了字符串上限
Name30          name;         // ✓ 至多 30 个字符
[D(10)] Name30[] names;       // ✓ 数组长度属于字段，字符串上限属于别名
```

`longJS` 和 `ulongJS` 就是这种 TYPEDEF：它们各自带有一个 `[MinMax]` 范围。

别名后面的 `?` 作用于字段，从不作用于别名中的元素。如果元素可以没有值，要在 TYPEDEF 上声明这一点：

```csharp
class Age  { [MinMax(0, 150)] byte TYPEDEF; }
class Key  { [D(32)] Binary[] TYPEDEF; }
class NKey { [D(32)] Binary?[] TYPEDEF; }

Age?  age;      // ✓ 可以没有 age
Key?  key;      // ✓ 与 Key key 相同：数组字段本来就是可选的，它的 32 个字节就是字节
NKey  bytes;    // ✓ 32 个字节，每一个都可以没有值，由 TYPEDEF 规定
```

**规则。**

| 声明                                                                                                                | 结果                                                                                  |
|:--------------------------------------------------------------------------------------------------------------------|:--------------------------------------------------------------------------------------|
| TYPEDEF 和字段同时声明 map 或 set 长度、外层数组、元素数组或字符串长度限制                                          | 错误：*“… and the TYPEDEF … it uses both declare a collection length, an array or a string cap. Declare it in one of them.”*                       |
| 声明了 `Map` 或 `Set` 的 TYPEDEF 被用作 `Map` 的键或 `Set` 的元素                                                   | 错误：*“… This nested Map/Set declaration is not supported”*                           |
| 用作 `Map` 值的 TYPEDEF 声明了 `Map` 或 `Set`、map 或 set 长度、外层数组或维度                                      | 不支持。agent 目前还发现不了这个错误。不要这样声明                                     |
| 在分支中列出 TYPEDEF                                                                                                | 错误：TYPEDEF 不是可传输的 pack，只是字段类型（见 [Packs](#packs)） |

TYPEDEF 在编号表中没有自己的行（见[编号表](#numbers-tables)）。

> [!WARNING]
> **不要在 TYPEDEF 上写变换链或 trim。** `TYPEDEF` 字段上的[变换链](#transform-chains)或 [trim](#trims)不会传到使用别名的字段。agent 不会给出警告：
>
> ```csharp
> class CutPayload  { [ToStream<FromProducer>] Payload TYPEDEF; }   // trim 不会传到任何地方
> class ZstdPayload { [Zstd]                   Payload TYPEDEF; }   // 链不会传到任何地方
> ```
>
> 把链和 trim 写在使用别名的字段上。或者把它们放进一个 flow：flow 会随别名传递。要给成帧和链起同一个名字，用具名的 `Stream` pack 代替 TYPEDEF。这种类型的字段得到该 pack 的链和 trim。见[变换链](#transform-chains)和[流](#streams)。

<a id="alternatives-exactly-one-of-several"></a>
### 备选：恰好取其一

AdHoc 没有联合类型。联合能表达的每一种数据形态，都可以用 pack 和可选字段表达：

| 数据是……                                     | 声明                                                                                                                                                                                                                  |
|:---------------------------------------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 若干备选中恰好取其一                         | 一个 pack，每个备选对应一个可选字段。接收方检查哪个字段被设置                                                                                                                                                          |
| 同时取一个或多个备选                         | 同一个 pack，无需改动                                                                                                                                                                                                  |
| 共享字段的备选                               | 一个基础 pack 加上继承或 mixin。共享字段只声明一次。每个备选是自己的 pack（见[用 pack 构建 pack](#building-packs-from-packs)） |
| 整个 pack 是若干种之一                       | 多个 pack。线路 ID 表明它是哪个 pack。分支列出一侧可以发送的 pack（见[Actor、状态、分支](#actors-states-branches)）。大多数事件和响应类型属于这一类，而不是放进字段                                          |
| 集合的每个元素各自做一次选择                 | 每个元素一个 pack，备选作为可选字段：`Item[] items` 配 `class Item { A? a; B? b; }`                                                                                                                                  |

```csharp
class Value                     // 三者恰好取其一
{
    string?   text;
    ulong?    amount;
    Response? response;
}
```

（字段的名字不能是 `number`、`type` 或目标语言的其他关键字。见[描述文件](#the-description-file)。）

未设置的备选只占一位（见[值如何变成字节](#how-values-become-bytes)）。联合类型还保证恰好设置了一个备选。在 AdHoc 中，这个保证必须由填充 pack 的代码给出：

1. 在 pack 的文档中写明这条规则。
2. 确保构造 pack 的代码遵守这条规则。
3. 在接收端，按固定顺序读取各备选。

在 C# 中，对上面的 `Value`：

```csharp
if( v.text != null )            show( v.text );       // 字符串：没有值时为 null
else if( v.amount_hasValue )    pay( v.amount );      // 可选基元：用 _hasValue 检查
else if( v.response != null )   handle( v.response ); // pack：没有值时为 null
else                            reject();             // 一个都没设置：发送方违反了规则
```

**没有固定类型的值。** AdHoc 也没有 `Object` 类型。按你对值的了解来选择声明：

| 你知道……                                | 声明                                          |
|:----------------------------------------|:----------------------------------------------|
| 可能类型的集合                          | 一个由可选备选组成的 pack，如上                |
| 它是固定大小的序列化字节                | `[D(N)] Binary[]`                             |
| 它是可变大小的序列化字节                | 一个 `[S(N)] File` 字段（见[流](#streams)） |

<a id="time-types"></a>
### 时间类型

AdHoc 有四种时间类型，从最简单到最紧凑。每一种都以一个数字传输：毫秒数，或所声明精度的步数。

| 类型          | 值是……                                                  | 锚点               | 大小                                              | 剩余容量用来做什么                                   |
|:--------------|:--------------------------------------------------------|:-------------------|:--------------------------------------------------|:-----------------------------------------------------|
| `DateTime`    | 一个时刻                                                | Unix epoch         | 6 字节                                            | -                                                    |
| `DateTimeDef` | 所声明范围内的一个时刻                                  | 固定的 `min`       | 按所声明精度覆盖该范围所需的最少整字节数          | 扩展 `max`，或用 `@precision` 细化 `precision`        |
| `TimeSpanDef` | 一个最近的时刻，落在以现在为终点的窗口内                 | 接收方的“现在”     | 覆盖窗口所需的最少整字节数，外加 1 分钟余量        | 细化 `precision`                                     |
| `Duration`    | 某件事花了多长时间，从零到所声明的最大值                 | 零                 | 1 到 7 字节                                       | 提升 `max`                                           |

![三个面板，上下排列。DateTimeDef 面板：一条从 min 2000-01-01 出发的时间线。实线表示到 2050-01-01 的请求范围。虚线表示到扩展后的 max 2136-02-07 的延伸。时间线旁是四个整字节方框：用了 31 位，空余 1 位。TimeSpanDef 面板：一个约 27.96 小时的周期圆环，在接收方的“现在”处有一个标记。可用历史结束于“现在”，其后是 1 分钟的余量段。值解码进结束于“现在”之后一分钟的那个周期。三个整字节方框表示所有位都已用完。Duration 面板：一条从零出发的线。实线表示请求的 max 30,000 步。虚线表示提升后的 max 65,535 步。线旁是两个整字节方框。](docs/img/dev-05-time-types.zh-CN.svg)

> [!IMPORTANT]
> `DateTimeDef`、`TimeSpanDef` 和 `Duration` 类型要声明为 **`class`**，绝不声明为 `struct`。如果 `struct` 实现了 `Host`（或 host 的 `Modify`）之外的接口，agent 拒绝它。消息是“The struct … implements interfaces, so it is not a constants set, and it is not a host either”。时间类型的属性即使不是 `public`，agent 也会读取。
>
> ```csharp
> struct Day : DateTimeDef { public TimeSpan precision => TimeSpan.FromDays(1); }   // ✗ 被拒绝：是 struct
> class  Day : DateTimeDef { TimeSpan precision => TimeSpan.FromDays(1); }          // ✓ 不是 public：agent 同样读取它
> class  Day : DateTimeDef { public TimeSpan precision => TimeSpan.FromDays(1); }   // ✓
> ```

时间类型只能作字段类型。不要把它放进分支：这是错误。

<a id="datetime"></a>
#### `DateTime`

普通的 `DateTime` 字段以 Unix epoch 以来的毫秒数保存一个时刻，范围是 1970-01-01 到 9999-12-31。它不能保存 1970 年之前的日期。该值在线上占 6 字节。可为空的 `DateTime?` 用范围的最大值作为它的空值。

```csharp
class Pack
{
    DateTime  createdAt;
    DateTime? deletedAt;
}
```

在 C# 中，该字段是 `DateTime`。在 Java 中，它是带标记 `@AdHoc.DateTime` 的毫秒 `long`。AdHocAgent 拒绝 `DateTime` 字段上的 `[MinMax]`（见[值如何变成字节](#how-values-become-bytes)）。要缩小日期的范围，请用 `DateTimeDef`。

<a id="datetimedef-a-moment-within-a-declared-range"></a>
#### `DateTimeDef`：所声明范围内的一个时刻

对从历史上某个固定点开始计的时刻，用 `org.unirail.Meta.DateTimeDef`：出生日期、注册时间、审计记录。值是 `min` 以来 `precision` 步的数量：

`value = (time − min) / precision`

声明一个实现 `DateTimeDef` 的类。在这个类中，重写你需要的成员：

| 成员        | 含义                       | 默认值                                  |
|:------------|:---------------------------|:----------------------------------------|
| `min`       | 锚点：最早的时刻          | `DateTime.MinValue` (0001-01-01)        |
| `max`       | 你需要的最晚时刻           | `DateTime.MaxValue` (9999-12-31)        |
| `precision` | 一步                       | `TimeSpan.FromMinutes(1)`               |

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

**定尺寸。** agent 计算 `min` 和 `max` 之间的步数，以及这些步需要的位数。然后它把位数向上取整到整字节。五十年按秒计约为 1.58 · 10⁹ 步：31 位，所以 4 字节。第四字节有剩余容量。agent 用以下两种方式之一使用它：

- **范围扩展（默认）。** 精度保持所声明的值。`max` 向前移动，直到字节被填满。对 `Seconds50Years`，`max` 变为 2136-02-07 06:28:15，即 `min` 之后 2³² − 1 秒。扩展到 `DateTime.MaxValue` 为止。
- **提升精度（`@precision`）。** 在属性名前写 `@`：`public TimeSpan @precision => ...`；或在它的类型前写：`public @TimeSpan precision => ...`。这时：
  - 范围保持接近你请求的范围，剩余位让步长更细。
  - 每个剩余位，agent 把精度除以 2，直到 1 ms（微秒类型为 1 µs）。
  - `max` 变为 `min` 加上这些字节在新步长下的全部容量。这最多约为请求范围的两倍。当步长停在最小值时，还会更多。
  - 这里 `max` 同样止于 `DateTime.MaxValue`。

```csharp
class Decade : DateTimeDef
{
    public DateTime min        => new(2020, 1, 1);
    public DateTime max        => new(2030, 1, 1);
    public TimeSpan @precision => TimeSpan.FromMinutes(1);   // 需要 23 位，分到 24 位
}
```

`Decade` 需要 23 位，分到 3 字节。用 `@precision` 时，剩余位让步长减半：30 秒。于是 `max` 移到约 2035 年 12 月。不带 `@` 时，步长保持一分钟，`max` 移到约 2051 年 11 月。

要声明 `max`。如果不声明，它的默认值是 9999 年末。从 2020 年起按一分钟精度，约为 4.2 · 10⁹ 步：4 字节。写 `max => new(2050, 1, 1)` 时，同一类型只需 3 字节，范围扩展会把 `max` 移到 2051 年末。更多尺寸示例：

- 50 年按一天精度需要 15 位，即 2 字节。
- 一天按毫秒精度需要 27 位，即 4 字节。

`DateTimeDef` 只改变一个时刻占的字节数。它在所有主机上、两个方向上都相同。两端的代码都按普通的日期时间值工作。

**规则。**

| 声明                                        | 结果                                                    |
|:--------------------------------------------|:--------------------------------------------------------|
| `max` 早于 `min`                            | 错误                                                    |
| `precision` 为零或为负                      | 错误：*“precision must be a positive time span”*       |

生成的类型包含最终的 `min` 和 `max`（扩展之后，以 Unix epoch 以来的毫秒计）以及 `precision`（以毫秒计）。

> [!WARNING]
> - **`min` 可以是公元 1 年起的任意时刻，1970 年之前也可以。** `DateTimeDef` 总是从 `min` 开始的线性范围。只有 `TimeSpanDef` 是循环窗口。默认的 `min`（公元 1 年）占用位数。因此，要声明你需要的 `min`。
> - **`precision` 为整天时，值是日历日期。** 这个日期的年、月、日按 UTC 计，不使用本地时区。因此，午夜永远不会变成前一天。
> - **比一毫秒更细的 `precision` 构成微秒类型。** 步长为整毫秒时，类型保持毫秒。其他所有步长（`TimeSpan.FromTicks(10)` 即 1 µs）下，它的 `min`、`max` 和 `precision` 以微秒计。这样的范围至多 2⁵³ − 2 步（1 µs 时约 285 年）。因此，TypeScript 可以用 number 保存它。agent 拒绝比 1 µs 更细的步长：这样的值请用普通的 `long` 保存。
> - **编码器不拒绝超出 `min` … `max` 的值。** 生成的编码器按范围取模回绕它们。因此，要在你的代码里检查范围。

<a id="timespandef-a-recent-moment"></a>
#### `TimeSpanDef`：最近的时刻

当值总是最近的，且它的年龄比日期更重要时，用 `org.unirail.Meta.TimeSpanDef`：遥测采样、传感器环形缓冲区、会话活跃度。值编码周期中的一个位置。接收方把它放到自己的时间线上，放进一个周期长的窗口。这个窗口结束于接收方当前时间之后一分钟。只有最近时刻的窗口花字节，从不为完整日历花字节。

| 成员        | 含义                     | 默认值                    |
|:------------|:-------------------------|:--------------------------|
| `interval`  | 你需要的历史窗口         | `TimeSpan.FromDays(1)`    |
| `precision` | 你至少需要的一步         | `TimeSpan.FromSeconds(1)` |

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

**定尺寸。** agent 取能容纳 `interval / precision` 步再加一分钟余量的最少字节数（至多 8）。然后它把 `interval` + 1 分钟分摊到这些字节的全部容量上。结果是：

- 实际步长通常比你要求的步长更细：`(interval + 1 minute) / capacity`，向上取整到整毫秒。
- 周期 `capacity × step` 比 `interval` 略长。

不是整毫秒的 `precision` 构成微秒类型，按微秒计。以下是错误：比 1 µs 更细的步长，以及为零或为负的 `interval` 或 `precision`。

一个例子：一台监视器以一秒精度保留最近 27 小时。它需要 97,200 步，所以是 3 字节（16,777,216 步）。那一分钟余量轻松放得下。精度变为 ⌈97,260,000 ms / 16,777,216⌉ = 6 ms。周期变为 16,777,216 × 6 ms = 100,663,296 ms，约 27.96 小时。上面的 `SecondsADay` 结果相同：3 字节、6 ms 步长、约 27.96 小时的周期。

**为什么要有余量。** 发送方的时钟可能比接收方的时钟略快。这时发送方发出的时刻对接收方来说在未来。一分钟的余量接受这些时刻。这样的值仍然解码进当前周期，而不是整整一个周期之前。

**使用规则。** 只使用“现在”与生成代码给出的最早有效时刻之间的时刻：now −（cycle − 1 minute）。更早的值有歧义：它们会解码进更晚的周期。在 C# 中，设置字段之前做这个检查：

```csharp
if( when < SecondsADay.EarliestValidDate ) store_elsewhere( when );   // 太老：会在约 28 小时之后回来
else                                       sample.taken = when;
```

<details>
<summary>各语言中的最早有效时刻</summary>

| 语言       | 最早有效时刻                                                                                              |
|:-----------|:----------------------------------------------------------------------------------------------------------|
| C#         | `SecondsADay.EarliestValidDate`（一个 `DateTime`） |
| Java       | `SecondsADay.DT.getEarliestValidMillis()`（毫秒）；`getEarliestValidDateTime()`（编码后的值） |
| TypeScript | `SecondsADay.DT.EarliestValidMillis`（毫秒）；`EarliestValidDateTime`（编码后的值） |
| Rust       | `SecondsADay::earliest_valid_date()`（一个 `std::time::SystemTime`） |
| Go         | `SecondsADay_EarliestValidDate()`（一个 `time.Time`） |
| C++        | `SecondsADay::EarliestValidDate()`（一个 `SecondsADay::DateTime`，即该类型单位的 `std::chrono::sys_time`） |
| C          | `gen·__·SecondsADay·EarliestValidDate()`（自 Unix epoch 起的毫秒数，`int64_t`；微秒类型用 `EarliestValidDate_micros()`） |
| Swift      | `SecondsADay.earliest_valid_date()`（库中的 `std.SystemTime`） |
| Dart       | `SecondsADay.DT.EarliestValidMillis`（毫秒）；`EarliestValidDateTime`（编码后的值） |
| Python     | 没有专门的成员：字段的 setter 接受从最早有效时刻起到其后一个周期内的 `datetime`，超出这个窗口抛出 `ValueError` |

</details>

<a id="duration-how-long-something-took"></a>
#### `Duration`：某件事花了多长时间

对经过的时长，用 `org.unirail.Meta.Duration`：请求延迟、任务运行时长、超时、心跳周期。与 `DateTimeDef` 不同，`Duration` 在日历中没有锚点。与 `TimeSpanDef` 不同，它从不开始新的周期，所以不需要余量。值是从零开始的步数：

`value = elapsed / precision`，落在 `[0, max]` 内

| 成员        | 含义                                            | 默认值                       |
|:------------|:------------------------------------------------|:-----------------------------|
| `max`       | 你需要的最大时长，以步数表示                   | 允许的最大值：2⁵³ − 2 步    |
| `precision` | 一步：整毫秒，不是整毫秒时按微秒                 | `TimeSpan.FromSeconds(1)`    |

**定尺寸。** agent 取能容纳 `max` 步的最少整字节数（1 到 7）。然后它把 `max` 提升到这些字节能容纳的最大值。精度从不改变。如果 `max` 需要 7 字节或更多，agent 把它设为 2⁵³ − 2。所有语言都把这个值保存为精确整数（TypeScript 中是普通的 `number`）。

```csharp
class RequestLatency : Duration
{
    public long     max       => 30_000;                          // 15 位：2 字节；max 变为 65,535
    public TimeSpan precision => TimeSpan.FromMilliseconds(19);   // 65,535 × 19 ms ≈ 20.75 分钟
}

class Duration3days : Duration
{
    public long     max       => 99;                              // 1 字节；max 变为 255 步
    public TimeSpan precision => TimeSpan.FromDays(3);            // 255 × 3 天 = 765 天
}

class OneSecond : Duration { }                                    // 默认值：7 字节，1 秒步长

class ApiCall
{
    RequestLatency latency;
    OneSecond      uptime;
}
```

一个以一秒精度运行至多一小时的任务是 3,600 步：12 位，即 2 字节。agent 把 `max` 提升到 65,535 步，约 18.2 小时，不增加成本。

| 声明                          | 结果                                            |
|:------------------------------|:------------------------------------------------|
| `max` 为零或为负              | 错误：*“max must be a positive step count”*    |
| `precision` 为零或为负        | 错误：*“precision must be a positive time span”* |
| `max` 大于 2⁵³ − 2            | 被钳制到 2⁵³ − 2                                |
| `precision` 带不足一毫秒的零头 | 微秒类型：步长按微秒                             |
| `precision` 比 1 µs 更细        | 错误：*“finer than a microsecond … keep such a value in a plain long”* |

<a id="what-the-generator-produces-for-time-types"></a>
#### 生成器为时间类型产出什么

每个 `DateTimeDef`、`TimeSpanDef` 和 `Duration` 在除 Python 之外的所有语言中都成为独立的类型。字段使用这个类型：

<details>
<summary>各语言中生成的时间类型</summary>

| 语言       | 生成的类型                                                                                                                                                                                                                                                                                                      |
|:-----------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| C#         | 一个 `readonly struct`，包裹原始值，并与原始值及 `DateTime`（`DateTimeDef`、`TimeSpanDef`）或 `TimeSpan`（`Duration`）隐式互转。常量：`MIN_DATE`、`MAX_DATE`、`PRECISION`；对 `Duration`：`PRECISION` 和 `MAX`                                                                                              |
| Java       | 基元类型字段上的注解（`@SecondsADay int taken`）。对 `DateTimeDef` 或 `TimeSpanDef`，注解持有编解码器 `DT` 和常量 `MIN_DATE`、`MAX_DATE`、`PRECISION`；对 `Duration`，是常量 `PRECISION`、`MAX` 和辅助方法 `Value.Millis(...)`、`Value.Seconds(...)`                                                              |
| TypeScript | 一个带品牌的 `number` 类型，配一个同名命名空间，持有编解码器 `DT` 和常量 `MIN_DATE`、`MAX_DATE`、`PRECISION`；对 `Duration`，是常量 `PRECISION`（以毫秒计）、`MAX` 和辅助函数 `Value(...)`，它把步数转成毫秒                                                                                                   |
| Rust       | 一个 `#[repr(transparent)] pub struct SecondsADay { pub _value: u32 }`（原始值；`Copy`、`Ord`、`Hash`），带 `new(raw)`、`of(…)`、`value()`，与原始值及 `std::time::SystemTime`（`DateTimeDef`、`TimeSpanDef`）或 `std::time::Duration`（`Duration`）双向的 `From`，与 `std::time::Duration` 的 `+` / `-`。`PRECISION`、`min()`、`max()`；对 `Duration`：`PRECISION` 和 `MAX` |
| Go         | 一个具名整数 `type SecondsADay uint32`，带 `SecondsADay_of(…)` 和方法 `Value()`，与 `time.Time`（`DateTimeDef`、`TimeSpanDef`）或 `time.Duration`（`Duration`）互转。常量：`SecondsADay_MIN_DATE`、`SecondsADay_MAX_DATE`、`SecondsADay_PRECISION`；对 `Duration`：`_PRECISION` 和 `_MAX` |
| C++        | 一个基于 `_value` 的 `struct SecondsADay final`，带从原始值以及从 `DateTime`（毫秒的 `std::chrono::sys_time`，微秒类型则为微秒的）或 `std::chrono::milliseconds` / `microseconds`（`Duration`）的显式构造函数，`Value()`、`==`、`<=>`、哈希。常量：`MIN_DATE`、`MAX_DATE`、`PRECISION`；对 `Duration`：`PRECISION` 和 `MAX` |
| C          | 一个 `typedef struct { uint32_t _value; } gen·__·SecondsADay`，带函数 `·new(raw)`、`·of(millis)`、`·value(&d)`（自 Unix epoch 起的毫秒数，或 `Duration` 的毫秒数）、`·eq`、`·hash`、`·add`、`·sub`（日期还有 `·cmp`）。宏：`·MIN_DATE`、`·MAX_DATE`、`·PRECISION`；对 `Duration`：`·PrecisionMillis` 和 `·MAX` |
| Swift      | 一个基于 `_value` 的 `public struct SecondsADay`（`Hashable`、`Comparable`），带 `init( raw )`、`of(…)`、`value()`，与库中的 `std.SystemTime`（`DateTimeDef`、`TimeSpanDef`）或 Swift 的 `Duration`（`Duration`）互转，`inc()`、`dec()`，与 `Duration` 的 `+` / `-`。`PRECISION`（一个 `Duration`）、`min()`、`max()`、`earliest_valid_date()`；对 `Duration`：`PRECISION` 和 `MAX` |
| Dart       | 一个 `extension type const SecondsADay( int v ) implements int`（原始值），其静态成员持有编解码器 `DT` 和常量 `MIN_DATE`、`MAX_DATE`（Dart 的 `DateTime`）、`PRECISION`、`MAX`；对 `Duration`，是 `PRECISION`、`MAX` 和辅助函数 `Value(...)`，它把步数转成毫秒 |
| Python     | 没有独立的类型：字段读写 `datetime`（`DateTimeDef`、`TimeSpanDef`；以 UTC 返回，naive 值按 UTC 处理）或 `timedelta`（`Duration`），按该类型的范围检查：超出范围时 `ValueError`（负的 `timedelta` 也是），超过 `Duration` 的 `MAX` 时 `OverflowError` |

</details>

```csharp
// C#:DateTimeDef 类型的字段按 DateTime 读写
profile.joinedAt = DateTime.UtcNow;
DateTime when    = profile.joinedAt;
```

时间类型可以是可选的（`RequestLatency?`），也可以作数组元素（`[D(10)] RequestLatency[,]`）。`DateTimeDef` 类型还可以作 set 的元素或 map 的键（`Map<Seconds50Years, int?>`）。

<a id="stream-and-file-fields"></a>
### Stream 和 File 字段

还有两个字段类型在套接字缓冲区与你代码的信道之间移动字节。它们不把负载留在内存里：

- `[S(N)] Stream`：分块发送，可以在结束之前停止。
- `[S(N)] File`：先发一个长度，然后是字节。

通道字段让它的 pack 变为抽象。通道字段不能放在集合中。[流](#streams)一节给出这两种类型的细节。

---

<a id="constants-and-enums"></a>
## 常量与枚举

*模型：项目 → 主机 → 连接 → Actor → 状态 → 分支 → pack → 字段 · **常量与枚举**：编译进每台需要它们的主机的代码中，从不发送*

常量是一个具名的值。生成器把它以字面量写进生成的代码。枚举是同一类型整数常量的具名集合。常量和枚举从不传输。需要某个常量的主机有自己的副本，编译进自己的代码。对端从不从连接上读取常量。枚举类型的字段会传输，但以小编码的形式传输，而不是以常量的形式。见[值如何变成字节](#how-values-become-bytes)。

常量有三个用途：

* 它们让所有主机得到同样的数字、字符串、位掩码和查找表。你只需在描述中声明一次。
* 它们是字段特性的参数：`const` 可以作 `[D(...)]` 里的长度，或 `[MinMax(...)]` 里的边界。
* 枚举给字段一个封闭的值集合。生成器用能容纳这个集合的最少位数来编码它。

<a id="declaring-a-constant-const-and-static"></a>
### 声明常量：const 和 static

常量是受支持类型的 `const` 或 `static` 字段。它可以位于以下任一实体的主体中：项目接口、主机、pack、常量集、连接、多路复用器。常量属于声明它的实体。它成为该实体生成类型的成员。

| 常量的类型                                                                                            | 说明                                                                                                                                    |
|:------------------------------------------------------------------------------------------------------|:----------------------------------------------------------------------------------------------------------------------------------------|
| `bool`, `sbyte`, `byte`, `short`, `ushort`, `int`, `uint`, `long`, `ulong`, `char`, `float`, `double` | 该类型的任何值，包括 `NaN`、`±Infinity`、`-0.0` 和大于 `long.MaxValue` 的 `ulong` 值                                                     |
| `string`                                                                                              | 至多 5460 个字符                                                                                                                        |
| `Binary`, `longJS`, `ulongJS`                                                                         | [字段与类型](#fields-and-types)中的 AdHoc 类型                                                                                   |
| 以上任一种的数组                                                                                      | 仅限 `static`（C# 不允许 `const` 数组）。至多 8000 个元素。字符串元素至多 5460 个字符。agent 拒绝 `null` 元素                            |

如果常量是其他类型，agent 停止并给出消息：“Constant field '...' cannot have ... type. Supported: bool,
byte/sbyte, short/ushort, int/uint, long/ulong, char, float, double, string, binary, longJS, ulongJS.”

两个关键字的区别在于由哪个工具计算值：

|                     | `const`                        | `static`                                                                                 |
|:--------------------|:-------------------------------|:-----------------------------------------------------------------------------------------|
| 计算者              | C# 编译器                      | agent，在生成时：它运行 C# 初始化器                                                      |
| 初始化器            | C# 编译期表达式，不能调方法     | 任何 C# 表达式：`Math.Sin(23)`、`string.Join(...)`、`nameof(...)`、其他 static            |
| 可作特性参数        | 可以                           | 不可以（C# 的规则） |
| 数组                | 不行                           | 可以                                                                                     |

agent 按文本中的顺序，把每个 `static` 字段计算一次。因此，读取另一个 static 的 static 必须排在它之后。计算使用固定区域性（invariant culture），所以 `$"{1.5}"` 在所有计算机上都是 `"1.5"`。每个常量都必须有初始化器。

```csharp
class Settings
{
    const  int    MAX_RETRY = 7;               // 编译期：可用作特性参数
    static double HALF_TURN = Math.PI;         // 由 agent 在生成时计算

    [D(MAX_RETRY)] int[,] attempts;            // 该 const 为字段提供参数

    static int ROWS  = 8;
    static int CELLS = ROWS * 8;               // ✓ ROWS 声明在上面，所以已经算出
    static int TOTAL = PAGES * CELLS;          // ✗ PAGES 声明在下面：TOTAL 为 0，而且没有任何警告
    static int PAGES = 3;
}
```

如果初始化器读取一个声明在它下面的 static，那个 static 计为 `0`（或 `null`、`false`），与 C# 相同。这里生成的代码得到 `TOTAL = 0`。要改正，把 `PAGES` 移到 `TOTAL` 之上。

生成的代码包含算出的值，而不是表达式：

- `static` 标量变成目标语言里的普通常量。
- `static` 数组变成只读数组字面量。

<details>
<summary>示例：AdHoc 自己协议中的字符串表</summary>

AdHoc 自己的协议用这一点发送小数字，而不是文本。文本留在每台主机的代码中。`Progress` 是一个 23 位的 [Value Pack](#how-values-become-bytes)。它的字段 `what`、`lang` 和 `level` 是字符串表的索引：

```csharp
public class Progress {
    [MinMax(0, 15)]  byte what;    // 其文本在 TEXT 中的索引
    [MinMax(0, 31)]  byte lang;    // 其名称在 LANG 中的索引
    [MinMax(1, 4)]   byte pass;
    [MinMax(1, 4)]   byte passes;
    [MinMax(0, 100)] byte percent;
    [MinMax(0, 4)]   byte level;   // 其文本在 LEVEL 中的索引

    static string[] TEXT  = { "accepted", "generating code", "compiling", "running tests", "done", "delivering the result" };
    static string[] LANG  = { "C++", "Rust", "C#", "Java", "Go", "TS", "Swift", "C", "Dart", "Python" };
    static string[] LEVEL = { "none", "delivered code compiled", "compiled", "all stages compiled", "full" };
}
```

生成的 C# 在 pack 旁边包含这些表。只有 pack 的 23 位会传输：

```csharp
public static readonly string[] LANG  = new string[] { "C++", "Rust", "C#", "Java", "Go", "TS", "Swift", "C", "Dart", "Python" };
public static readonly string[] LEVEL = new string[] { "none", "delivered code compiled", "compiled", "all stages compiled", "full" };
public static readonly string[] TEXT  = new string[] { "accepted", "generating code", "compiling", "running tests", "done", "delivering the result" };
```

</details>

有些常量不是以字段声明的：

- 你应用的每个自定义特性，都成为带有该特性的实体的常量。
- 生成器把一些内置特性（`TransmitTimeout`、`Resumable`……）写成其状态、Actor 或连接的常量。

见[特性](#attributes)。

<a id="computed-constants-valuefor"></a>
### 计算常量：[ValueFor]

`const` 只能存放 C# 编译器算出的值。特性参数只能是 `const`。你可以把一个计算出的值放进特性，或放进常量。做法如下：

1. 在一个 `static` 代理字段里计算这个值。
2. 在代理上写 `[ValueFor(TARGET)]`。

生成时，agent 把代理的**值和类型**复制给 `const` `TARGET`。在描述中，这个 `const` 保留一个占位值。C# 只看到这个占位值。

```csharp
class Login
{
    [ValueFor(NAME_CAP)] static int name_cap = "anonymous".Length * 4;          // 36
    [ValueFor(MAX_IDS)]  static int max_ids  = (int)Math.Pow(2, 5);             // 32
    [ValueFor(TEMP_LO)]  static int temp_lo  = -(int)Math.Round(Math.PI * 100); // -314
    [ValueFor(TEMP_HI)]  static int temp_hi  = 1000 + 1;                        // 1001
    const int NAME_CAP = 1;                    // 占位值：C# 只能看到这些
    const int MAX_IDS  = 1;
    const int TEMP_LO  = 0;
    const int TEMP_HI  = 1;
    const int PLAIN    = 16;                   // 一个普通的 const：C# 自己折叠它

    [D(+NAME_CAP)]             string?   nick;        // 最多 36 个字符
    [D(MAX_IDS)]               int[]?    ids;         // 32 个条目
    [D(Login.MAX_IDS)]         ushort[]? codes;       // 经其 pack 名限定：也可以
    [D(+(PLAIN * 2))]          string?   note;        // 普通 const 的表达式：C# 会计算它
    [MinMax(TEMP_LO, TEMP_HI)] int       temperature; // -314 … 1001
}
```

`[ValueFor]` 的参数只给出目标的名字。agent 从不使用它的值。这个特性有 `long`、`ulong`、`double`、`bool` 和 `string` 的重载。因此，目标可以是任何类型的 `const`，只要这个类型不加强制转换就能转换成其中之一。这些类型是所有基元类型和 `string`。目标得到代理的类型。例如，用 `[ValueFor(VF_WIDER)] static long vf_wider = int.MaxValue + 1L;` 时，生成的代码里 `const int VF_WIDER` 是一个 `long`。

**[ValueFor] 常量可以用在哪里。** C# 编译每一处对该 `const` 的使用时，都用它的占位值。agent 只在一种地方替换占位值：在字段特性里，按名字整体读取这个常量的地方：

| 接受的用法                                     | 示例                                                        |
|:---------------------------------------------|:-----------------------------------------------------------|
| `[D]` 的长度，也可带 `+`、`-`、`~`           | `[D(MAX)]`、`[D(+MAX)]`、`[D(-MAX)]`、`[D(~MAX)]`          |
| 通道的上限                                      | `[S(MAX)]`                                                  |
| 范围或 varint 的边界                             | `[MinMax(LO, HI)]`、`[A(LO, ...)]`、`[V(...)]`、`[X(...)]`  |
| 以上任意用法经 pack 名限定                          | `[D(Login.MAX_IDS)]`                                        |

agent 拒绝其他所有用法，因为在那里 C# 使用占位值，而且没有任何警告。这些用法是：

- 围绕常量的表达式（`[D(MAX_IDS * 2)]`、`-MAX_IDS`）；
- 从该常量得到初始值的另一个 `const` 或 `static`；
- 枚举成员；
- 其他所有特性。

agent 显示该行和三种可能的改正办法：

1. 在上面的特性之一中按名字使用该常量。
2. 在另一个带自己 `[ValueFor]` 的 static 里算出你需要的值。
3. 在 C# 做计算的地方，读取 static 代理，而不是该常量。

对上面的 `Login`：

```csharp
[D(MAX_IDS * 2)] int[] pairs;      // ✗ C# 从占位值 1 把它折叠成 [D(2)]，而不是 64：被拒绝
static int twice = MAX_IDS * 2;    // ✗ 得 2 而不是 64：被拒绝

[ValueFor(MAX_PAIRS)] static int max_pairs = max_ids * 2;   // ✓ 读取代理 max_ids（32）：64
const int MAX_PAIRS = 1;
[D(MAX_PAIRS)] int[] pairs;        // ✓ 64 个条目
```

| 规则             | agent 的行为                                                                                                                                                                                                            |
|:---------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 每个目标一个代理       | 第二个指向同一 `const` 的 `[ValueFor]` 是错误                                                                                                                                                                                   |
| 作用域            | 在项目、主机、pack 和常量集里都可以使用                                                                                                                                                                                                |
| 特殊值            | `NaN`、`±Infinity`、`-0.0`、`double.Epsilon`、`ulong.MaxValue - 5`，以及含引号、反斜杠、`\u` 序列、控制字符、CR/LF、代理项对、U+2028/U+2029 或 `${...}` 的字符串，都会被写成让 C#、Java 和 TypeScript 各自还原出精确值的形式 |

<details>
<summary>示例：主机作用域中的 ValueFor</summary>

一个主机作用域中的例子。值来自一个枚举成员和一个枚举的名字：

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
> 给枚举的所有成员都赋值，或者都不赋值。`static` 初始化器作为 C# 运行，所以它使用 C# 对枚举的编号。一个枚举可以同时有显式值和隐式值。这时 AdHoc 给隐式值的编号不同（见[枚举成员的编号](#numbering-of-enum-members)）。结果是，计算出的常量与生成的枚举不一致。

<a id="constants-sets"></a>
### 常量集

**常量集**是一种存放常量和嵌套声明的类型。AdHoc 从不发送它。常量集给常量（单位、限制、掩码）一个位置和名字。它还把嵌套声明组织成一个层级。生成的代码有同样的层级。

声明常量集有三种方式：

| 声明                                                                            | 成为常量集的原因                                                                                                           |
|:-------------------------------------------------------------------------------|:------------------------------------------------------------------------------------------------------------------|
| 不实现任何接口的 `struct Name { ... }`                                                 | 无接口的 struct 无论声明在哪里都是常量集                                                                                          |
| 第一个基项不是 AdHoc 接口的嵌套 `interface Name { ... }`                                     | 这类接口也充当 Actor 层级的命名空间，见 [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)                                  |
| 没有实例字段、也没有分支引用的 `class Name { ... }`                                            | agent 自动把这样的空 pack 变为常量集                                                                                                  |

`struct` 形式是明确的选择：它永远不可能变成可传输的 pack。当有分支发送空 `class` 时，它仍是 pack（一个单例信号）。见 [Packs](#packs)。

```csharp
struct SI_Unit                       // 常量集
{
    struct time                      // 嵌套常量集：SI_Unit.time
    {
        const string s  = "s";       // 秒
        const string ms = "ms";      // 毫秒
        const string us = "us";      // 微秒
        const string Hz = "Hz";      // 赫兹
    }

    struct distance
    {
        const string km  = "km";     // 千米
        const string m   = "m";      // 米
        const string m_s = "m/s";    // 米每秒
    }

    struct derived                   // [ValueFor] 在常量集内部同样有效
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

规则：

* `struct` 或 `interface` 常量集不是字段类型：它没有要发送的值。不要把它用作字段的类型。要表达一个封闭的值集合，请用枚举（下文）。空 `class` 用作字段类型时变成 `bool`，即使它是常量集也一样。见 [Packs](#packs)。

  ```csharp
  SI_Unit.time unit;                 // ✗ 常量集：没有要发送的值
  enum TimeUnit { s, ms, us, Hz }
  TimeUnit     unit;                 // ✓ 枚举：封闭集合中的一个值
  ```
* 不要在连接体内声明 `struct` 和 `class` 形式。在那里，如果类、枚举和结构不是状态，agent 就拒绝它们。连接中的接口是 Actor 的命名空间。
* struct 可以实现接口而又不是主机（或主机修改器）。这样的 struct 不是常量集。agent 显示错误：“The struct ... implements interfaces, so it is not a constants set, and it is not a host either”。见[描述文件](#the-description-file)。
* 不要在常量集里声明实例字段。agent 不拒绝它们。但 AdHoc 从不发送常量集，所以这些字段没有意义。

<a id="enums-and-flags-enums"></a>
### 枚举与标志位枚举

描述中的枚举就是 C# 的 `enum`：同一类型的具名整数常量。你可以在项目、主机、pack 或常量集中声明它。你不能在连接体内声明它。作为字段类型，枚举给字段一个封闭的值集合。枚举字段见[字段与类型](#fields-and-types)。

```csharp
[Flags]                              // 位集合：成员用 | 组合
enum GIMBAL_DEVICE_FLAGS
{
    GIMBAL_DEVICE_FLAGS_RETRACT    = 1,
    GIMBAL_DEVICE_FLAGS_NEUTRAL    = 2,
    GIMBAL_DEVICE_FLAGS_ROLL_LOCK  = 4,
    GIMBAL_DEVICE_FLAGS_PITCH_LOCK = 8,
    GIMBAL_DEVICE_FLAGS_YAW_LOCK   = 16,
}

enum MID                             // 显式消息编码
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

有两种：

* **标准枚举**：字段恰好持有其中一个成员。
* **标志位枚举**，用 `[Flags]`（`System.FlagsAttribute`）标记：字段持有成员的任意组合。每个成员是一个或多个位。agent 把 `[Flags]` 读作枚举的种类。`[Flags]` 不会变成自定义元数据。

AdHoc 在线上以不同方式编码每一种枚举：

- 连续枚举：编码为偏移；
- 稀疏枚举：编码为索引；
- 标志位枚举：编码为掩码。

细节见[值如何变成字节](#how-values-become-bytes)。上面的 `MID` 枚举有从 1001 起的八个连续编码。它在线上占 3 位。

<a id="numbering-of-enum-members"></a>
#### 枚举成员的编号

显式值是可选的。agent 按如下规则给没有值的成员编号：

| 枚举                        | 没有值的成员得到                                                                                          |
|:--------------------------|:-----------------------------------------------------------------------------------------------------|
| `[Flags]`                 | 按声明顺序，取没有任何显式值占用的最小的二的幂                                                                                |
| 标准枚举，全部没有显式值        | 按声明顺序编号为 0, 1, 2, …                                                                                  |
| 标准枚举，部分显式值            | 先取显式值之间的空档，从小到大。再取最小显式值以下的值，向 0 递减。最后取最大显式值以上的值                                                |

在混合情形下，编号与 C# 不同：

```csharp
enum E { A = 5, B, C }            // C#: B = 6, C = 7          AdHoc: B = 4, C = 3（低于 5，向下递减）
enum F { A = 2, B, C = 5, D, G }  // C#: B = 3, D = 6, G = 7   AdHoc: B = 3, D = 4（空档 3-4），G = 1（低于 2）
```

生成的枚举包含 AdHoc 的值。但描述中的 C# 代码（如 `(int)E.B` 这样的 `static` 初始化器）按 C# 的值计算。给所有成员都赋值，或者都不赋值：

```csharp
enum E { A = 5, B, C }            // ✗ 生成的代码与描述文件的 C# 对 B 和 C 的值不一致
enum E { A = 5, B = 6, C = 7 }    // ✓
enum E { A, B, C }                // ✓ 两者都是 0, 1, 2
```

<a id="what-the-agent-checks-and-does-with-an-enum"></a>
#### agent 对枚举的检查与处理

| 情形                                                                            | 结果                                                                                                     |
|:------------------------------------------------------------------------------|:-------------------------------------------------------------------------------------------------------|
| 少于两个成员的枚举                                                                   | 错误：“The enum … (…) has 1 member(s): one value carries no information. Add members, or delete the enum.”              |
| 只有一个成员的 `[Role]` 枚举，或只有一个成员、修改 `[Role]` 枚举的枚举                      | 接受：角色是权限中的一个位，一个角色也能区分谁持有、谁不持有。没有成员时报错：“The enum … (…) has no members. Add members, or delete the enum.” |
| 两个或更多成员全部共用同一个值，且枚举被用作字段类型                                            | 警告“All members of the enum … (…) have one value, so a field of its type carries no information: such fields are sent as bool.”。这类字段变成 `bool`             |
| 标准枚举中共享同一个值的成员（别名） | 同一个编码以该值第一个成员的名字传输。agent 把这一点写进日志                                                                 |
| 没有显式的底层类型                                                                      | 枚举获得能容纳其所有值的最窄整数类型，而不是 C# 默认的 `int`                                                            |
| 显式的底层类型（`enum E : byte`） | 按声明保留                                                                                                  |
| 三个或更多非零值、全是二的幂、没有负数，且没有 `[Flags]`                                     | 提示信息：“The values of the enum E (…) are all powers of two: if they are combined, mark it [Flags].”                  |

在 C# 需要显式底层类型的地方，你也必须给出它。例如，把用到第 31 位的标志位枚举声明为 `: uint`，因为 `2147483648` 放不进 C# 默认的 `int`。

生成的代码在每种语言里包含这个枚举，所有值都显式写出。在 C# 里，它是一个带显式值的 `enum`：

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

在 Java 里，枚举是一个 type-use 的 `@interface`。它把值存为基元常量，并给保存这些值的基元变量打标签。SlimEnum 插件把这些标签变成有类型的补全（见[值如何变成字节](#how-values-become-bytes)）。

<a id="where-constants-and-enums-end-up"></a>
### 常量与枚举的去向

声明在 pack 中的常量属于那个 pack。如果一台主机的生成代码包含这个 pack，它也包含这个常量。常量集或枚举则单独到达主机。它经以下七条路径之一进入一台主机的生成代码。路径可以叠加：

| # | 路径                                                                                                   | 到达                |
|:--|:------------------------------------------------------------------------------------------------------|:--------------------|
| 1 | 声明在主机体内，任意深度（也可嵌套在那里面的 pack 中） | 该主机               |
| 2 | 声明在项目或它扩展的项目中、所有主机体之外（直接在项目里，或嵌套在那里面的 pack 中，任意深度） | 项目的每个主机        |
| 3 | 列在项目接口的 `_<T>` 中                                                                            | 项目的每个主机        |
| 4 | 是主机发送或接收的某个 pack 的字段（或 Map 值）的类型，即使隔着 `TYPEDEF`                                | 该主机               |
| 5 | 被主机作用域内某个 pack 的常量初始化器引用                                                       | 该主机               |
| 6 | 列在主机的 `_<T>` 中：`struct Server : Host, _<Codes>`                                              | 该主机               |
| 7 | 主机的某个连接检查其规则的角色族（[角色与权限](#roles-and-rights)） | 该主机 |

路径 1、2 和 3 只适用于枚举，以及持有一个或多个常量的常量集。只持有其他声明的常量集（命名空间外壳）自身不到达主机。无论经哪条路径，生成器都把常量写成主机生成代码中的静态成员。AdHoc 从不序列化它们。

声明外面最近的主机体决定走路径 1 还是路径 2。声明的深度不起决定作用：

- 项目层 pack 中的常量集到达每个主机，即使这个 pack 深藏在其他 pack 里。
- 主机体内任何位置的常量集只到达该主机。

用这一点把常量放在需要它的地方。如果只有一个主机需要某个常量集，就把它声明在那个主机体内。这样其他主机的生成代码就不包含它。

扩展另一个项目的项目会收入那个项目的所有枚举和常量集（[扩展项目](#extending-a-project)）。每个声明保持原来的位置，同样的两条规则适用：

- 位于被扩展项目各主机体之外的声明经路径 2 到达每个主机。
- 位于被扩展项目某个主机体内的声明经路径 1 只到达该主机。

这两种情况都不需要 `_<T>`。

![左侧是项目及其中的五个声明。右侧是三个生成的主机。声明在主机 A 体内的常量集只到达主机 A。声明在项目层的常量集到达全部三个主机。列在项目 _<T> 中的枚举到达全部三个主机。用作 A 发往 B 的 pack 的字段类型的枚举到达 B。某个 pack 的常量初始化器点名的掩码到达 B，因为 B 接收这个 pack。主机 C 不发送也不接收这些 pack，所以它只得到整个项目的那些声明。主机 A 与主机 B 之间的连接只承载字段。连接旁一个被划掉的常量芯片表示没有常量传输。](docs/img/dev-06-const-distribution.zh-CN.svg)

路径 3 能从其他路径到不了的地方得到常量集或枚举。这个地方可以是主机体内。它也可以是描述没有扩展的项目：它的文件交给了 AdHocAgent，但这个项目不在基类列表中。AdHoc 自己的协议用路径 3 把 `DataType` 枚举给所有主机。这个枚举位于主机 `Agent` 体内一个 pack 深处：

```csharp
public interface AdHocProtocol :
    _<
        AdHocProtocol.Agent.Project.Host.Pack.Field.DataType // 把 DataType 枚举传播到所有主机
    >
{
    // ...
}
```

只有项目的 `_<...>` 把常量集或枚举给所有主机。同样的列表写在主机上（路径 6），只把它给那一个主机：

```csharp
public interface MyProject : _<Codes> { … }            // 路径 3：Codes 到达每个主机
struct Server : Host, _<Codes> { … }                   // 路径 6：Codes 只到达 Server
```

描述中可以有一棵常量集的树，例如大型字典的每个文件夹对应一个常量集。这时，一个主机常常需要整棵树。不要逐个列出常量集：列表会变长，而且树中新加的常量集到达不了主机。在包含这棵树的作用域前面写 `@`。`@` 的含义与在 Pack Set 中相同：取作用域的内容，不取作用域本身。

```csharp
struct Converter : Host
{
    public struct Templates { … }                       // 嵌套在多层中的常量集
    public enum Rotation { … }
}
struct GameServer : Host, _<@Converter> { … }           // Converter 中声明的每个枚举和常量集
struct Tool : Host, _<(Converter.Templates, @Converter.Templates)> { … } // Templates 以及嵌套在其中的每个常量集
```

主机上的 `@` 给出在该主机主体中声明的枚举和常量集。包、常量集或枚举上的 `@` 给出嵌套在其中的那些。在项目的 `_<...>` 中，`@` 把同样的常量集给所有主机。要从树中去掉一个常量集，使用 `X<...>`。没有 `@` 的包或主机不给主机任何东西，代理会显示警告。

[复用描述](#reusing-descriptions)说明如何完成以下任务：

- 从其他项目导入；
- 用 `X<>` 移除导入；
- 用 `Modify<>` 修改导入的枚举和常量。

<a id="cross-pack-constant-references"></a>
#### 跨 pack 的常量引用

常量可以从另一个常量集的常量得到它的值。这时，每台拥有该常量所在 pack 的主机也必须拥有那个常量集。否则，该主机的生成代码无法编译。路径 5 自动做这件事。pack 的常量初始化器可以点名一个常量集或枚举。这时，agent 把这个常量集或枚举加入每台拥有该 pack 的主机。

```csharp
/// <see cref="InCS"/>
struct Monitor : Host
{
    public class Event
    {
        uint id;                                   // 一个复合事件 id，由 Mask 和 Action 构成

        public struct Mask   { public const uint REMOTE  = 1u << 31; public const uint THIS  = 0; }
        public struct Action { public const uint CONNECT = 1;        public const uint CLOSE = 2; }

        static uint REMOTE_CONNECT = Mask.REMOTE | Action.CONNECT;
        static uint THIS_CONNECT   = Mask.THIS   | Action.CONNECT;
    }
}
```

`Mask` 和 `Action` 声明在 `Monitor` 的体内，所以路径 1 把它们给了 `Monitor`。接收 `Event` 的主机经路径 5 得到它们，因为 `REMOTE_CONNECT` 和 `THIS_CONNECT` 的初始化器点名了它们。不发送也不接收 `Event` 的主机得不到它们。生成的 `Event` 包含算出的值 `REMOTE_CONNECT = 2147483649U` 和 `THIS_CONNECT = 1U`。生成的 `Mask` 和 `Action` 包含 `REMOTE`、`CONNECT` 和其他常量。

路径 5 的细节：

* **作用域。** 主机发送或接收某个 pack 时，该 pack 在主机的作用域内。在该主机上有语言配置的 pack（见[主机、语言、生成的代码](#hosts-languages-generated-code)）也在作用域内。
* **由引用驱动。** 规则使用标识符，而不是描述的结构。表达式点名的常量集可以是同级类型、嵌套类型，或声明在其他任何地方的类型。表达式可以是任何形式：位运算、算术、嵌套、成员访问链。
* **不重复。** 表达式可以点名主机已经发送或接收的 pack。agent 不会把这个 pack 第二次加进常量列表。这个 pack 已经作为 pack 在主机的代码里。

---

<a id="how-values-become-bytes"></a>
## 值如何变成字节

*模型：项目 → 主机 → 连接 → Actor → 状态 → 分支 → pack → **字段 → 线路上的字节***

本章跟随一个值，从你声明的类型一直走到线路上的字节。本章说明：

- 基元字段的值有哪三个层，
- 声明的范围如何让字段只占几个位，
- 如何声明 varint 压缩，以及 AdHocAgent 如何检查它，
- AdHoc 如何写出字符串和长度，
- 一个小 pack 如何变成一个整数（Value Pack），
- AdHoc 按什么顺序写出 pack 的字段。

两个事实适用于整章：

- AdHoc 按**小端序**写出多字节值。
- 你的代码看不到本章所说的编码。生成的 API 接收和返回的都是你声明的值。

<a id="value-layers-ext-int-iot"></a>
### 值的三层：exT、inT、ioT

基元类型字段的值有三种表示。生成器在它们之间转换这个值：

| 层      | 名称          | 它是什么                                                                                          |
|:--------|:--------------|:--------------------------------------------------------------------------------------------------|
| `exT`   | exTernal 类型 | 你的代码所看到的：getter 的返回类型和 setter 的参数，是语言中的一个类型                               |
| `inT`   | inTernal 类型 | 生成的对象如何存储这个值，是语言中的一个类型                                                          |
| `ioT`   | IO 线路类型   | 值如何在线上传输：一段任意长度的字节或位，不只限于语言类型的那几种大小                                  |

例如，一个基元字段的值从 40,000,000,000 到 40,000,000,093。你的 exTernal 代码必须把这个字段放在 `long` 里。但这个字段只有
94 个不同的值。AdHoc 按 `value - 40,000,000,000` 存储和发送它时，只需要 7 位：

![一个基元字段，值从 40 000 000 000 到 40 000 000 093。exTernal 类型必须是 long。inTernal 和 IO 类型保存 0 到 93。exT 到 inT 这一步发生在你的代码读写字段时，它只缩小存储。inT 到 ioT 这一步发生在每次发送和每次接收时。](docs/img/value-layers-transform.zh-CN.svg)

这三个层对你有以下结果：

* **在线上，重要的是跨度，不是类型。** `[MinMax(1_000_000, 1_080_000)] int` 的跨度是 80,000 个值。你的代码把它放在
  `int` 里，但它在线上占 3 个字节。如果字段的跨度需要 3、5、6 或 7 个字节，这个字段在线上就恰好占这么多字节。

  ![同一个基元字段在三个层中的样子。在 exT 层，它保存 1 000 000 到 1 080 000。在 inT 层，它仍是一个保存 0 到 80 000 的 int，因为语言只有几种固定的类型大小。在 ioT 层，它用 3 个字节保存 0 到 80 000。](docs/img/value-layers-quantization.zh-CN.svg)

* **在内存里，范围只在基元集合中节省空间。** 单个字段保持它的语言类型。但集合的每个条目只占它的跨度所需的空间：

  ```csharp
  [MinMax(1_000_000, 1_000_004)]     int[] a; // 5 个值：每条目 3 位而不是 4 字节
  [MinMax(-5, 5)]                    int[] b; // 11 个值：每条目 4 位
  [MinMax(400_000_000, 400_000_193)] int[] c; // 194 个值：每条目 1 字节
  ```

* **AdHoc 只在能节省空间的地方减去偏移。** 每一步有自己的衡量标准：

  * `exT ↔ inT` 只在能节省存储内存时才减去 `min`。
  * `inT ↔ ioT` 只在能节省线上的位或字节时才减去它。

  如果原始值和偏移后的值占同样多的位或字节，AdHoc 在两边都不减。
  这时减法让每次访问多一份工作，却什么也不节省。AdHoc 从不应用两次偏移。它只在能节省空间的那一步应用偏移。

  | 字段                                | 原始值                       | 偏移后的值                  | 是否偏移     |
  |:-----------------------------------|:-----------------------------|:---------------------------|:-------------|
  | `[MinMax(1, 24)] byte`，按位计      | 24 → 5 位                    | 23 → 5 位                  | 否           |
  | `[MinMax(1000, 1031)] int`，按位计  | 1031 → 11 位                 | 31 → 5 位                  | 是           |
  | `[MinMax(-5, 5)] sbyte`，按位计     | 负数：放不进无符号槽          | 10 → 4 位                  | 是           |
  | `[MinMax(5, 100)] int`，按位计      | 100 → 7 位                   | 95 → 7 位                  | 否           |
  | `[MinMax(1_000_000, 1_080_000)] int`，在线上按字节计 | 1,080,000 → 3 字节 | 80,000 → 3 字节 | 否（字节） |

* **如果存储的位不经改动直接写到线上，衡量标准就是位。这时每种语言的决定都相同。** 这适用于：

  * pack 位存储中的字段，
  * 按位打包的集合的条目，
  * [Value Pack](#value-packs) 的字段（整个 pack 是一个最多 8 字节的整数），
  * [pack 头部](#pack-headers-headerfor)的字段。

  这些字段每个都有一个槽，槽的宽度恰好等于它的跨度。只有当原始值放不进这个槽时，AdHoc 才减去偏移。
  这发生在两种情况下：最小值为负，或者原始最大值需要的位数比槽多。字段在某种语言里的类型不起作用，因为槽就是线路。

  例如，在头部中，`[MinMax(1_000_000, 1_080_000)] int` 的槽是 17 位。原始值需要 21 位，所以 AdHoc 减去偏移。
  但在字节线路上的 pack 字段中，AdHoc 不减，因为两种情况下值都占 3 个字节。

**基元字段生成的 API 只使用 `exT`。** 它的 getter、setter 和字段常量
（[`MIN`、`MAX`、`NULL`、`ZERO`](#range-constants-in-the-generated-code)）用的都是你声明的值。

<a id="narrowing-a-primitive-field-with-minmax"></a>
### 用 [MinMax] 收窄基元字段

`[MinMax(min, max)]` 声明数值基元字段的闭区间。在集合上，它声明基元条目的范围。然后生成器用能容纳这个范围的最少的位或字节来
存储和发送这个值。

```csharp
[MinMax(400_000_000, 400_000_193)] int ranged_field;  // 194 个值：一个字节，偏移 400 000 000
[MinMax(-5, 5)]                    int trim;          // 11 个值：4 位
[MinMax(1_000, 1_010)]             int level;         // 11 个值：同样 4 位
[MinMax(1_000, 1_009)]             int? setting;      // 10 个值 + null = 11 个编码：4 位
```

**跨度决定宽度。** 如果原始值放不进这个宽度，AdHoc 存储相对 `min` 的偏移，即 `value - min`。
AdHoc 只在能节省空间的地方减去偏移（见[值的三层](#value-layers-ext-int-iot)）。因此，决定宽度的是**跨度**，不是数值大小。
`[MinMax(-5, 5)]` 和 `[MinMax(1_000, 1_010)]` 都保存 11 个值，都占 4 位。下表给出每种跨度的开销。可为空的字段要多算一个值：

| 跨度（`max - min`，可为空时 +1） | 存储                                                                                          |
|:------------------------------|:----------------------------------------------------------------------------------------------|
| 小于 128                      | **位字段**：能容纳最大编码的最少的位，与 pack 的其他位字段打包在一起                              |
| 最多 255                      | 一个字节                                                                                       |
| 更大                          | 恰好用跨度所需的字节数                                                                           |

**你没有设置的字段的值。** 新的 pack，以及 Value Pack 的 `EMPTY_PACK`，在每个字段中都保存编码 0。对于编码 0，getter 返回
什么取决于偏移：

- 如果 AdHoc 保存偏移 `value - min`，编码 0 就是 `min`。`[MinMax(-1, 1)]` 读出 -1，`[MinMax(1, 256)] int` 读出 1。
  负的 `min` 总是使用偏移。
- 如果原始值能放进同样的宽度，AdHoc 就不带偏移地保存它，编码 0 就是 0。当 `min` 大于 0 时，这个值在范围之外。
  `[MinMax(1, 10)] byte` 就是一个例子。最大值 10 需要 4 位。带偏移的形式也需要 4 位，因为 `10 - 1 = 9` 同样需要 4 位。
  因此，AdHoc 不带偏移地保存这个值，未设置的字段读出 0，而不是 1。

因此，当字段的默认值等于 `min`，并且 `min` 为 0 或更小，或者字段使用偏移时，声明字段时不要带 `?`：未设置的字段已经读出默认值，
不需要 null 编码。在其他所有情况下，发送之前先设置这个字段。

因为 AdHoc 减去 `min`，范围可以同时包含负值和正值。这样的范围可以放进一个宽度，即使这个宽度的有符号类型和无符号类型都
放不下它。`[MinMax(-100, 150)] int` 有 251 个值，占一个字节。

要算出位数，先数一数值的个数，可为空时加一，再找出能容纳这么多编码的位数：

- `[MinMax(0, 7)] byte` 有 8 个值：3 位。
- `[MinMax(-11, 75)] short` 有 87 个值：7 位。
- `[MinMax(1, 8)] int?` 有 8 个值 + null = 9：4 位。

**范围决定 exTernal 类型。** 生成的 getter 和 setter 使用能容纳 `min … max` 的最窄整数类型。这个类型可以比声明的类型更宽，
也可以更窄：

```csharp
[MinMax(-1128, 873)] byte altitude_offset;  // 范围超出 byte：生成的字段是 short
[MinMax(20, 120)]    int  temperature;      // 范围放进 byte：生成的字段是 byte
[MinMax(40_000_000_000, 40_000_000_093)] long ranged_long; // 对你的代码仍是 long，内部 7 位
```

`[MinMax]` 的规则：

* **AdHocAgent 拒绝只有一个值的范围。** `[MinMax(5, 5)]` 只剩一个可能的值，所以字段不携带任何信息。AdHocAgent 停止并报告：“... declares a
  range of a single value ... Widen the range, or declare the value as a constant instead of a field.”
* **每个字段一个范围特性。** 一个字段只能有 `[MinMax]`、`[A]`、`[V]`、`[X]` 中的一个。这条规则在分开的多个特性列表之间也适用。
  如果字段有多个，AdHocAgent 停止并报告：“The field … (…) has more than one of [MinMax], [A], [V], [X]: a field takes one of them. A varint attribute takes the range as its arguments: [A(min, max)].”
  特性类声明了 `AllowMultiple = true`，所以 C# 能编译第二个特性。但 AdHocAgent 拒绝它。
* **只用于数字。** AdHocAgent 拒绝 `bool`、`string`、`DateTime` 和 pack 类型字段上的 `[MinMax]`。在集合上，`[MinMax]`
  作用于条目。`[Key: MinMax(...)]` 作用于 Map 的键，`[Val: MinMax(...)]` 作用于 Map 的值。
* **边界可以是算出来的值。** 边界可以是一个 [`[ValueFor]` 常量](#constants-and-enums)。只写常量的名字，作为一个完整的边界。
* **构造函数。** `MinMax(long, long)`、`MinMax(ulong, ulong)` 和 `MinMax(double, double)` 声明整数范围和浮点范围。特性类还声明了
  日期构造函数，并允许以方法为目标。但 AdHocAgent 只在数值字段上赋予范围含义，并拒绝 `DateTime` 字段上的 `[MinMax]`。在数值字段上，
  AdHocAgent 也拒绝日期构造函数：“[MinMax(…)] on the field … takes two bounds, the min and the max”。要设定日期的边界，请用 `DateTimeDef`
  （见[字段与类型](#fields-and-types)）。

在 `float` 或 `double` 字段上，生成器记录范围，并以 `MIN`/`MAX` 发布它。如果两个边界都在 `float` 的范围内，生成的字段是
`float`。否则是 `double`：

```csharp
[D(10), MinMax(-0.7, 0.7)] float[]   gains;    // 一个 float，范围 -0.7 … 0.7
[MinMax(-1.5, 1.5)]        double    weight;   // 边界放进 float：字段变成 float
```

> [!WARNING]
> 如果你需要 `double` 的完整精度，不要给它加 `[MinMax]`。如果范围放得进 `float`，字段就变成 `float`。这时
> 它只保留 24 位尾数，而不是 53 位。

`longJS` 和 `ulongJS` 是建立在 `long` 上的 `[MinMax]` TYPEDEF。它们收窄字段的方式与任何其他范围相同。见
[字段与类型](#fields-and-types)。

<a id="bit-fields-small-values-share-the-packs-bits"></a>
### 位字段：小值共享 pack 的位

在每个 pack 中，如果一个基元字段的编码能放进 7 位，这个字段就是**位字段**。编码是字段的所有值，可为空时再加一个“无值”编码。
一个位字段最多有 128 个编码。

位字段没有自己的字节。pack 的所有位字段共享字节。AdHoc 对整个 pack 只把它们的总位数向上取整到整字节一次。
在线上，位字段是 [pack 的布局](#the-layout-of-a-pack-on-the-wire)中的第 2 组。

| 字段                       | 编码                 | 位数                      |
|:--------------------------|:---------------------|:--------------------------|
| `bool`                    | 2                    | 1                         |
| `bool?`                   | 3：false、true、无值  | 2                         |
| 有 3 个值的枚举             | 3                    | 2                         |
| 同一个枚举，可为空          | 4                    | 2                         |
| `[MinMax(0, 7)] byte`     | 8                    | 3                         |
| `[MinMax(1, 8)] int?`     | 9                    | 4                         |
| `[MinMax(-20, 20)] sbyte` | 41                   | 6                         |
| `[MinMax(0, 100)] byte`   | 101                  | 7                         |
| `[MinMax(0, 127)] byte`   | 128                  | 7                         |
| `[MinMax(0, 127)] byte?`  | 129                  | 不是位字段：占一个字节      |

```csharp
public class Status
{
    long                    at;         // 8 字节，固定宽度：不是位字段
    bool                    ignition;   // 1 位
    bool?                   door_open;  // 2 位
    Gear                    gear;       // 2 位 - enum Gear { Park, Drive, Reverse }
    Gear?                   wanted;     // 2 位
    [MinMax(0, 100)] byte   fuel_pct;   // 7 位
    [MinMax(-20, 20)] sbyte tilt;       // 6 位
    [D(+32)] string         driver;     // 引用字段：第 4 组的一个空值位
}
```

这六个位字段共占 20 位。因此，`Status` 在 `at` 的 8 个字节之后写入 3 个字节的位存储。你的代码看到的仍是 `bool?`、
`Gear` 和 `byte`。如果 pack 还有 varint 字段，它们的长度位也进入同一块存储（见
[varint 是如何写入的](#how-a-varint-is-written)）。如果 pack 的所有字段能放进 64 位，这个 pack 就变成单个整数：一个
[Value Pack](#value-packs)。

<a id="enums-on-the-wire"></a>
### 枚举在线上

枚举类型的字段在线上发送一个小的**编码**，而不是其常量的数值。因此，它的位开销取决于枚举有多少个值，
而不是这些值有多大。你的代码看到的始终是枚举的值。

| 枚举                        | 线上的开销                                    | 示例                                                                 |
|:---------------------------|:---------------------------------------------|:---------------------------------------------------------------------|
| 常规，值接近                 | 容纳其取值跨度所需的位                          | `enum Shifted { P = 10, Q = 11, R = 12 }`：2 位                      |
| 常规，值相距很远              | 容纳其取值个数所需的位                          | `enum Sparse { LOW = -7, MID = 0, HIGH = 300 }`：2 位而不是 9 位      |
| `[Flags]`                  | 从最低标志位到最高标志位，每个位置一位             | `[Flags] enum AccessHigh { B4 = 16, B5 = 32, B6 = 64 }`：3 位         |

可为空的枚举多需要一个值。`enum Collide { A = -1, B = 3, C = 7 }` 占 2 位。`Collide?` 也占 2 位
（3 个值 + null = 4）。`enum MID { ServerRegisterReq = 1001, … ServerEventRes = 1008 }` 有 8 个接近的值，占 3 位。

flags 枚举的宽度等于它的掩码。八个标志位 `1 … 128` 占满一个字节，16 个标志位占满两个字节。有 16 个标志位的可为空字段
占 17 位。编号、底层类型、别名和 `bool` 替代见[常量与枚举](#constants-and-enums)。

<a id="absent-values-on-the-wire"></a>
### 线上的缺失值

用 `?` 声明的字段是可为空的。引用类型的字段也是可为空的：字符串、pack 类型的字段或集合（见
[字段与类型](#fields-and-types)）。可为空的字段没有值时，开销是以下两种之一：

| 字段                                                                           | “无值”如何发送                                                                                                                              |
|:------------------------------------------------------------------------------|:--------------------------------------------------------------------------------------------------------------------------------------------|
| 位字段（跨度小于 128）：`bool?`、小的 `[MinMax]` 范围、小枚举                     | 在字段的位里多一个**编码**：`bool?` 占 2 位（0 为 false，1 为 true，2 为 null），`[MinMax(1_000, 1_009)] int?` 用 4 位放 11 个编码 |
| 其他所有可为空的字段：更宽的数值、字符串、pack、集合                               | 在 pack 的空值位里占一**位**（1 = 有值）。缺失的字段不再发送任何内容                                                                          |

八个空值位共享一个字节（见 [pack 在线上的布局](#the-layout-of-a-pack-on-the-wire)）。窄范围字段可以用一个空闲编码标记它的 null。
这时生成的代码把这个编码作为字段的 `NULL` 常量发布。对 `[MinMax(0, 254)] byte?`，`NULL = 0xFF`。
可为空的 `DateTime` 保留它的最大值（见[字段与类型](#fields-and-types)）。

对可为空集合的条目，问题相同：null 还能不能放进条目的宽度？

```csharp
[D(100)] bool?[,]                  answers;  // 2 个值 + null：null 是条目多出来的一个编码
[D(100)] [MinMax(0, 254)] byte?[,] levels;   // 255 个值 + null = 256：null 是一个编码，条目仍占一个字节
[D(100)] byte?[,]                  raw;      // 256 个值 + null 放不进 8 位：条目仍是 byte，null 每个条目一位
[D(100)] int?[,]                   readings; // 32 + 1 位时同理：条目仍是 int，null 每个条目一位
```

只有当 null 会让 8、16、32 或 64 位的条目多出一位时，null 才按每个条目一位存放。这样的集合用它们自己的调用设置和
检测 null（`set1(i, null)`、`putNullKey`、`Add(null)`）。只有一个调用还使用哨兵值：从更宽类型的普通数组填充这种列表的
批量设置器。在那个数组里，`NULL` 是数据范围之外的一个值。

在 [Value Pack](#value-packs) 中，每个字段是一个位槽。在那里，同一个问题决定可为空字段的 null 是槽里的一个空闲编码，
还是多出的一位。这个 pack 展示了三种情况：

```csharp
[MinMax(2_000_000, 2_000_510)] int? null_fits_9bit;       // 511 个值 + null = 512 个编码：null 放进这 9 位
[MinMax(2_000_000, 2_000_511)] int? null_needs_10th_bit;  // 512 个值填满 9 位：null 占第 10 位
[MinMax(2_000_000, 2_000_512)] int? null_is_spare_code;   // 513 个值需要 10 位：null 是其中的空闲编码
```

<a id="varint-declaring-where-values-cluster"></a>
### Varint：声明值聚集的位置

<a id="how-a-varint-is-written"></a>
#### varint 是如何写入的

varint 把一个数按 7 位一组写出，最低组在前。每个字节携带这个数的 7 位。字节的高位表示
后面是否还有字节。只含零的前导组不发送。

所以，**开销取决于实际发送的数的大小，而不是声明类型的宽度**。装着 `3` 的 `long` 花费一个字节。
同一个 `long` 装着 `3,000,000,000` 时花费五个字节。

| 字节数 | 发送的数（到基点的距离） |
|:------|:-------------------------------------|
| 1     | 0 … 127                              |
| 2     | 128 … 16,383                         |
| 3     | 16,384 … 2,097,151                   |
| 4     | 2,097,152 … 268,435,455              |
| 5     | 268,435,456 … 34,359,738,367         |

因此，压缩是**分布**的性质，而不是类型的性质。如果值在整个范围上均匀分布，varint 什么也省不下。
它只会添上它的续位。如果值是聚集的，只要生成器减去它们聚集的那个点，varint 就能节省空间。这时线上走的是一个小数，
而不是大数。

只有描述能说出那个点在哪里。例如，温差很小，单调计数器无限增长，剩余租约略低于它的上限。
无法在发送之前测量流量。因此，AdHoc 让你声明分布，AdHocAgent 检查这份声明。

**如果 pack 有位字段，或有超过四个的 varint 字段**，AdHoc 以第二种形式写出它的单个 varint 字段。一到三个**长度位**进入位字段之间，
给出后面跟着的字节数。跨度为 16 位或更小的字段花费一个长度位和一到两个字节。32 位的跨度花费两个位和一到四个字节。开销仍然
取决于实际发送的数的大小。[pack 在线上的布局](#the-layout-of-a-pack-on-the-wire)中的 `Reading` 示例展示了这些字节。
其他 pack 和 [Value Pack](#value-packs) 使用 7 位分组。

<a id="the-varint-attributes-a-v-and-x"></a>
#### varint 特性 [A]、[V] 和 [X]

三个特性声明整数基元类型字段的分布。在集合上，它们声明整数条目的分布。每个特性指定一个
集中点。生成器减去这个点：

| 特性                                      | 值聚集在……附近                       | 线上发送                       |
|:-----------------------------------------|:--------------------------------------------|:-------------------------------|
| `[A(minMostProbableValue = 0, max = 0)]` | **最小值**，偶尔向上偏移                        | `value - minMostProbableValue` |
| `[V(maxMostProbableValue = 0, min = 0)]` | **最大值**，偶尔向下偏移                        | `maxMostProbableValue - value` |
| `[X(amplitude = 0, zero = 0)]`           | 一个**中心**，向两个方向偏移                     | `ZigZag(value - zero)`         |

对这三个特性，**声明的范围都是硬限制，而不是提示**。范围之外的值无法传输。特性还说明
大多数值在范围内的哪个位置。由此生成器知道要减去哪一端。

`[A]` 和 `[V]` 先指定集中点，再指定远端边界。**`[X]` 的顺序相反**：`[X(amplitude, zero)]`
先指定边界。原因是默认中心为 0，你最常省略的就是这个参数。`amplitude` 是 `ulong`，`zero` 是
`long`。其余参数是 `long`。

下面每张图展示一条已发送数值的流：

- 时间从左向右。
- 值轴是竖直的。
- 云团中颜色越深的区域，表示该值出现得越频繁。
- 带标签的线是你声明的集中点。

线上携带的是到那条线的竖直距离。密集的条带花费一个字节，只有稀疏的边缘花费更多。因此，
要把这条线放在云团所在的地方。

![一条数值流。大多数值在图底部的 min 线附近，向上朝 max 方向的值越来越少。典型值花费 1 字节，稀有值花费更多。](docs/img/varint-a.zh-CN.svg)

```csharp
[A]               uint? bytes_received; // 0 … uint.MaxValue - 远端边界由类型推导
[A(1_000, 9_000)] short chunk_len;      // 1 000 … 9 000 - 1 000 是下界，不是提示
```

![一条数值流。大多数值在图顶部的 max 线附近，向下朝 min 方向的值越来越少。典型值花费 1 字节，稀有值花费更多。](docs/img/varint-v.zh-CN.svg)

```csharp
[V]            short? charge_deficit; // -32 768 … 0 - 远端边界由类型推导
[V(30_000, 0)] int    lease_seconds;  // 0 … 30 000 - 通常接近完整租约
```

![一条数值流，中心在 zero 线上。离 zero 越远，值越少，两个方向相同。一个标记展示从 zero 到图边缘的 amplitude。](docs/img/varint-x.zh-CN.svg)

对 `[X]` 来说，amplitude 是**最大**偏差，不是典型偏差。字段的范围恰好是 `zero ± amplitude`。
这个范围之外的值无法传输。`[X]` 最常见的错误是把 amplitude 设为典型偏差。
还要注意参数的顺序：`[X(50, 20_000)]` 是以 20,000 为中心的 ±50 窗口，而不是以 50 为中心的 ±20,000 窗口。

ZigZag 把任一符号的小偏差变成一个小数。`0, -1, 1, -2, 2, …` 在线上发送为 `0, 1, 2, 3, 4, …`。因此，
低于中心 3 和高于中心 3 一样，都花费一个字节。

```csharp
[X]        short? temperature_delta; // 围绕 0 的 -32 767 … 32 767 - amplitude 由类型推导
[X(1_000)] int    cursor_shift;      // -1 000 … 1 000 - 任一方向的小偏移花费一个字节
```

AdHoc 的 varint 从不携带符号。减去基点总是得到一个非负数，而 `[X]` 明确覆盖双侧的情形。
因此，一个小负数绝不会花费符号扩展的 64 位 varint 的全部十个字节。

用这张表选择特性：

| 你的值                                       | 声明                                                                                  | 线上                          |
|:--------------------------------------------|:-------------------------------------------------------------------------------------|:--------------------------------|
| 在一个范围内均匀分布                          | `[MinMax(min, max)]`，不用 varint                                                     | 固定的位数或字节数               |
| 大多贴近下界，有时高得多                        | `[A(floor, max)]`                                                                    | `value - floor`                 |
| 大多贴近上界，有时低得多                        | `[V(ceiling, min)]`                                                                  | `ceiling - value`               |
| 大多在一个中心附近，向两个方向偏离               | `[X(maximum deviation, center)]`                                                     | `ZigZag(value - center)`        |
| 跨度能放进一个字节                             | `[MinMax]`：AdHocAgent 拒绝 varint（见[一字节规则](#the-one-byte-rule)）                      | 一个位字段或一个字节             |

<a id="derived-bounds-and-named-arguments"></a>
#### 派生边界与具名参数

通常你会省略远端边界。它是 `[A]`/`[V]` 的第二个参数，`[X]` 的第一个参数。这时生成器
从声明的类型推导远端边界，**相对于集中点**。因此，得到的范围会偏离类型的范围：

| 声明类型         | `[A]` 把 `max` 推导为  | `[V]` 把 `min` 推导为    | `[X]` 把范围推导为       |
|:-----------------|:------------------------|:-------------------------|:---------------------------|
| `short`          | `short.MaxValue + min`  | `short.MinValue + max`   | `zero ± short.MaxValue`    |
| `ushort`, `char` | `ushort.MaxValue + min` | `-ushort.MaxValue + max` | `zero ± ushort.MaxValue`   |
| `int`            | `int.MaxValue + min`    | `int.MinValue + max`     | `zero ± int.MaxValue`      |
| `uint`           | `uint.MaxValue + min`   | `-uint.MaxValue + max`   | `zero ± uint.MaxValue`     |
| `long`           | `long.MaxValue + min`   | `long.MinValue + max`    | `zero ± long.MaxValue`     |
| `ulong`          | `ulong.MaxValue + min`  | `long.MinValue + max`    | `zero ± long.MaxValue`     |

只有当你**省略**参数时，生成器才推导边界。明确写出的 `0` 和其他值一样是一个边界：
`[V(30_000, 0)] int` 是 0 … 30,000。如果你写了两个参数，AdHoc 按你写的使用它们。如果远端边界在错误的一侧，
AdHoc 交换这两个参数。

声明的类型给出可用的**宽度**，不是最终范围。`[A(1000)] short q;` 是 1,000 … 33,767，因为偏移用掉了
负的那一半。

如果值也会低于集中点，请选择方向正确的特性。对 `[A]`，第一个参数*就是*集中点，
所以 `[A(-500, 1000)]` 的集中点在 -500。要让集中点在 1,000 并向两个方向偏离，
写 `[X(amplitude, zero: 1_000)]`。如果只向下偏离，写 `[V(1_000, min)]`。

推导的范围必须放得进 64 位。`[A(n)] ulong` 在 `n > 0` 时，以及 `[V(n)] long` 或 `ulong` 在 `n < 0` 时，
会超出这个限制。这时 AdHocAgent 停止并报告：“The field … gets the range …, which no 64-bit integer holds.”在这种情况下，请写出两个边界。

这个示例展示的值在 1,000 附近，有时低于它：

```csharp
[A(1_000)]        short level; // ✗ 1 000 … 33 767：读数 950 无法传输
[X(5_000, 1_000)] short level; // ✓ 围绕 1 000 的 -4 000 … 6 000:950 和 1 050 都花费一个字节
```

**生成器根据得到的范围重新计算 exTernal 类型。** 类型可以变宽，也可以变窄：

- `[X] uint u;` 的范围是 ±`uint.MaxValue`。这个范围放不进 `uint`，所以生成的字段是带符号的 64 位整数。
- `[X(1_000)] int i;` 只需要 -1,000 … 1,000，所以生成的字段变成 16 位宽。
- 带符号类型上不带参数的 `[X]` 保持它的类型。围绕 0 的 ±`short.MaxValue` 是 -32,767 … 32,767，这个范围仍放得进 `short`。
  但范围是对称的，所以 `short.MinValue` 不在其中。在可为空的字段上，这个空闲编码保存“无值”标记。
- `ulong` 上不带参数的 `[X]` 让字段变成带符号的 `long`。因此，大于 `long.MaxValue` 的值无法传输。

要省略一个不是最后的参数，请把你保留的那个参数写成 C# 具名参数：`minMostProbableValue` / `max`、
`maxMostProbableValue` / `min`、`amplitude` / `zero`：

```csharp
[A(max: 5_000)]  int   queue_depth; //       0 …  5 000 - 集中点保持在 0
[V(min: -5_000)] int   headroom;    //  -5 000 …      0
[X(zero: 1_000)] short level;       // -31 767 … 33 767 - amplitude 是推导的：1 000 ± short.MaxValue
```

最后一行展示了这条规则的两个部分。首先，amplitude 来自**声明的**类型（`short.MaxValue`）。然后 33,767
放不进 `short`，所以生成的字段是 `int`。你也可以把中心和更宽的 amplitude 一起使用：
`[X(ushort.MaxValue + 7, 4)] int?` 是 `4 ± 65,542`，仍是 `int`。

<a id="when-varint-loses"></a>
#### varint 何时吃亏

在 7 位分组中，varint 每八位用一位作为续位标志。因此，一个需要类型完整宽度的数
会比定宽字段**更长**。（下面的数字针对这种形式。位字段中的形式付出的是它的长度位。）

与固定的 4 字节字段相比，varint：

- 在到基点的距离低于 2,097,152 时节省空间，
- 到 268,435,455 为止开销相同，
- 超出之后开销更大。

如果基点留在零（`[A]` 不带参数，用于从来不小的值），这些常见字段在每个 pack 上都开销更大：

| 字段                                                               | 定宽 | Varint                                                |
|:------------------------------------------------------------------|:------|:------------------------------------------------------|
| 均匀分布的 `uint`（哈希、校验和、UUID 的一半）                      | 4     | 大多数值是 5（+25 %）                                 |
| 均匀分布的 `ulong`                                                 | 8     | 9 或 10：约一半的值占 10                               |
| 以秒计的 Unix 时间（约 17 亿）放在 32 位字段里                       | 4     | 总是 5                                                |
| 纬度乘以 10⁷ 后的量级（55.75° 是 557,500,000） | 4     | 离赤道超过 26.8° 的每个纬度都是 5                       |
| 超过 268,435,455 的单调 id                                         | 4     | 从此永远是 5                                          |

```csharp
[A] uint request_id;                            // ✗ 越过 268 435 455 的计数器：每个数据包 5 字节
    uint request_id;                            // ✓ 4 字节，固定

[A] int  reading;                               // ✗ 值 400 000 000 … 400 000 193：每个数据包 5 字节
[MinMax(400_000_000, 400_000_193)] int reading; // ✓ 1 字节
```

稀有的大值（肥尾）不是问题。如果典型值真的很小，它花费一个字节，稀有的大值花费五个字节。
这时只有当稀有值超过流量的四分之三时，varint 的开销才大于固定的 32 位字段。让 varint 吃亏的是基点放错了
位置，以致**没有**一个值是小的。

例如，围绕 400,000,000 聚集、散布 200 的值只携带八位信息。但基点为零时，varint 要在每个 pack 中用五个字节写出
完整的量级。这与上面第一个 `[MinMax]` 示例是同一个字段，在那里它只占一个字节。

![一条窄窄的值带，远在零线上方。从零量起，每个值花费五个字节。从值带正下方的基点量起，每个值花费一个字节。varint 发送的是距离，不是散布。](docs/img/varint-base-trap.zh-CN.svg)

四个条件决定 varint 是否节省空间。四个都要声明，不要靠猜：

1. **基点在大多数值所在的地方。** 否则“值是聚集的”什么也带不来。
2. **方向与尾部一致**：向上（`[A]`）、向下（`[V]`）或双向（`[X]`）。如果对靠近顶部的值用 `[A]`，
   每个值离基点都有一整个跨度。
3. **减法之后的典型距离放得进一到三个字节。** 四个字节没有节省，五个字节是亏损。
4. **跨度超过一个字节。** 否则位打包总是更好。AdHocAgent 检查这个条件。

条件 2 的一个例子：租约最长 30,000 秒。通常它在到期前不久续期，所以大多数值在 29,900 到
30,000 之间：

```csharp
[A(0, 30_000)] int lease_seconds; // ✗ 基点在错误的一端：29 900 以 29 900 传输，3 字节
[V(30_000, 0)] int lease_seconds; // ✓ 29 900 以 30 000 - 29 900 = 100 传输，1 字节
```

<a id="the-one-byte-rule"></a>
#### 一字节规则

varint 节省空间，是因为它不发送前导零字节。因此，必须有前导零字节可以丢弃。

重要的是所传输的数的跨度：对 `[A]`/`[V]` 是 `max - min`，对 `[X]` 是 `2 × amplitude`。这个跨度在
`inT` 层，不在声明的类型中。如果这个跨度放得进一个字节，AdHocAgent **拒绝**这个字段，并报告“... declares a value span
that fits in a single byte, so varint has no leading zero bytes to skip ... Use `[MinMax(min, max)]` for a range this narrow”。对
`[X]` 来说，这表示 amplitude 为 127 或更小。

```csharp
[A(1_000, 1_100)] int offset;          // 硬范围 1 000 … 1 100，跨度 100 - 被拒绝
[X(50, 20_000)]   int sensor_reading;  // 硬范围 19 950 … 20 050，跨度 100 - 被拒绝
```

这样的声明可能来自两种不同的错误。它们需要相反的修正。

**范围真的就是那么窄。** 这时请用偏移和位打包：

```csharp
[MinMax(1_000, 1_100)] int offset;     // 101 个值：线上 7 位
```

**或者你把典型偏差写在了最大值的位置。** `[X(50, 20_000)]` 表示读数总是在 19,950 …
20,050 之内。因此，20,100 无法传输。改成 `[MinMax]` 只会让这个限制变成永久的。请声明真实的边界，并保留中心：

```csharp
[X(2_000, 20_000)] int sensor_reading; // 18 000 … 22 000，以 20 000 为中心：典型读数花费 1 字节，罕见摆动 2
```

<a id="restrictions-on-varint-attributes"></a>
#### varint 特性的限制

| 规则                              | 细节                                                                                                                                                                                                                                                                     |
|:----------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 只用于宽于一个字节的整数           | `short`、`ushort`、`char`、`int`、`uint`、`long`、`ulong`。对 `byte`、`sbyte`、`bool`，AdHocAgent 拒绝这个特性，因为 inTernal 类型的跨度只有一个字节。对 `float`、`double`、`string`、`Binary`、`DateTime`、`Stream`/`File`，AdHocAgent 拒绝它，因为 varint 需要整数 |
| 每个字段一个范围特性               | `[A]`、`[V]`、`[X]` 和 `[MinMax]` 互相排斥。`[MinMax]` 声明不压缩的均匀分布。varint 特性声明带有自己边界的偏斜分布                                                                                              |
| 不能用在头部字段上                 | 头部在线上的大小是固定的。见[由 pack 构建 pack](#building-packs-from-packs)                                                                                                                                                                                              |
| 集合                              | 特性作用于条目。`[Key: …]` / `[Val: …]` 作用于 Map/Set 的键或 Map 的值：`[Val: X] Map<uint, int> deltas;` 对值应用 ZigZag。其他示例：`[A, D(5)] uint[]`、`[X, D(5)] int?[,]`                                                                                 |
| `TYPEDEF`                         | 在 typedef 中声明特性，而不是在使用它的字段上。别名把分布带给每一个使用它的字段                                                                                                                                                                                                |
| 计算边界                           | 边界可以是一个 [`[ValueFor]` 常量](#constants-and-enums)，以完整的名字引用                                                                                                                                                                                                 |

```csharp
[A]                  uint?  bytes_received;  // 偏向低端，varint
[V]                  short? charge_deficit;  // 偏向高端，varint
[X]                  short? temperature;     // 双向，     varint
[MinMax(-11, 75)]    short  celsius;         // 范围内均匀：不用 varint,7 位字段
[MinMax(-1128, 873)] byte   altitude_offset; // 范围超出 byte：生成的字段是 short
```

<a id="range-constants-in-the-generated-code"></a>
### 生成代码中的范围常量

你的代码也能使用基元类型字段的范围。生成器把它作为常量发布在一个辅助类型中。这个类型的名字是
字段名后面加两个下划线：`<field>__`。Map 有一组键的常量和一组值的常量：

| 常量          | 含义                                                                                                                        |
|:-------------|:----------------------------------------------------------------------------------------------------------------------------|
| `MIN`, `MAX` | 字段的闭区间范围：声明的、推导的，或其类型的完整范围                                                                            |
| `NULL`       | （C++ 中为 `Null`）：表示“无值”的存储编码。它不是字段的值。不要把它传给 setter                                                  |
| `ZERO`       | varint 字段：集中点，即在线上发送为 0 的那个值（`[A]` 是 `min`，`[V]` 是 `max`，`[X]` 是 `zero`）                                     |

```csharp
[A(1_000)]      short chunk_len; // MIN = 1 000   MAX = 33 767   ZERO =  1 000
[V(30_000, 0)]  int   lease;     // MIN =     0   MAX = 30 000   ZERO = 30 000
[X(1_000, 50)]  int   drift;     // MIN =  -950   MAX =  1 050   ZERO =     50
[MinMax(-5, 5)] int   trim;      // MIN =    -5   MAX =      5
[MinMax(1, 7)]  byte? bits;      // MIN =     1   MAX =      7
```

`MIN`、`MAX` 和 `ZERO` 是 **exTernal（`exT`）值**：你的代码传给 setter、从 getter 取回的那些数。你的代码
从不看到移位、ZigZag 或位打包后的形式。不带参数的 `[V] uint` 给出 `MIN = -4,294,967,295` 和 `MAX = 0`，而不是存储时的
0 … 4,294,967,295。

调用 setter 之前，用这些常量校验输入，因为 `MIN … MAX` 之外的值无法传输。你也可以用它们设定滑块的大小。
这样你就不必把这些数字复制到每台主机中。

<details>
<summary>各语言中的范围常量</summary>

在全部十种语言中，每个整数字段都有 `MIN` 和 `MAX`，范围是其类型完整范围时也是如此。在 C#、Java、Rust、
Go、C++、C 和 Swift 中，`float` 或 `double` 字段只有带 `[MinMax]` 时才有它们。在 TypeScript 和 Dart 中，它总是有它们。在
Python 中，它没有它们。这些常量的名字如下：

| 语言       | 常量的名字                                            |
|:-----------|:------------------------------------------------------|
| C#         | `Pack.field__.MIN`                                    |
| Java       | `Pack.field__.Val.MIN`：比 C# 多嵌套一层              |
| TypeScript | `Pack.field__.MIN`                                    |
| Rust       | `field__::MIN`，在 pack 文件中的一个模块里            |
| Go         | `Pack_Field___MIN`                                    |
| C++        | `Pack::field_::MIN`                                   |
| C          | 宏 `gen·__·Pack·field·MIN`                            |
| Swift      | `Pack.field__.MIN`                                    |
| Dart       | `Pack_field__.MIN`（顶层类）                          |
| Python     | `Pack.field__.MIN`                                    |

AdHoc 自己协议中的 `Login` pack 展示了普通 `ulong` 的 C# 形式：

```csharp
public partial struct uuid_hi__
{
    public const ulong MIN = 0x0;
    public const ulong MAX = 0xFFFF_FFFF_FFFF_FFFFUL;
}
```

</details>

<a id="marked-names-in-java-and-c"></a>
#### Java 和 C 中带标记的名字

在生成的 Java 和 C 代码中，有些名字以一个标记结尾：`ˉ`、`ˍ` 或 `ː`。生成器有意加上这个标记。这个标记提醒你注意
一个字段，它的使用规则变了。

生成的代码只是开始。你围绕它构建自己的应用，你的代码依赖于每个字段的工作方式。然后描述改变了。例如，一个原本不可为空的
`int` 字段变成可为空。你重新生成代码，你的代码照常编译和运行。但你的代码不知道这个字段现在可以没有值。它继续读写这个
字段，好像值总是存在。错误在以后的运行时才出现，离它的原因很远。

标记防止这种情况。当描述中的一处修改改变了你的代码使用某个字段的方式时，这个字段的名字也随之改变。生成器加上或去掉
标记。这时，你的代码在每个使用该字段的地方都无法编译。编译器向你指出所有这些地方。

```csharp
int  a;   // 版本 1：你的 Java 代码使用字段 a
int? a;   // 版本 2：字段现在是 aˉ，所以你的代码中每一行使用 a 的代码都无法编译
```

当编译器停在带标记的名字上时，不要只改名字。看看字段中有什么修改，以及你的代码现在必须如何使用它。例如，让你的代码在
读取字段之前先检查是否有值。

只有 Java 和 C 需要标记。在其他语言中，字段的类型会改变，例如在 C# 中从 `int` 变成 `int?`。这时，编译器找出新类型
不适用的地方。在 Java 和 C 中，可为空的 `int` 仍然是 `int`，所以生成器改变的是名字。

> [!NOTE]
> TypeScript 代码在处理集合中单个元素的方法的名字中有其他标记（`ˎ`、`̍` 等）。这些标记总是存在。它们不表示修改。

<a id="strings-and-lengths-on-the-wire"></a>
### 线上的字符串与长度

AdHoc 先以 varint 发送 `string` 的 UTF-16 码元个数。然后把每个码元作为一个 1 到 3 字节的 varint 发送。在 pack 中，
AdHoc 不把文本转换为 UTF-8。发送方写出语言原生的字符串，接收方再重建这个字符串。两者之间没有解码步骤。每个字符的开销：

| 字符                                                                          | AdHoc 中的字节数                  | UTF-8 中的字节数  |
|:-------------------------------------------------------------------------------|:---------------------------------|:-------------------|
| U+0000 … U+007F（ASCII）                                                     | 1                                | 1（同样的字节） |
| U+0080 … U+07FF（拉丁文补充、希腊文、西里尔文、希伯来文、阿拉伯文） | 2                                | 2                  |
| U+0800 … U+3FFF（天城文、泰文、假名等） | 2                                | 3                  |
| U+4000 … U+FFFF（CJK 表意文字、韩文音节等） | 3                                | 3                  |
| 高于 U+FFFF（emoji 和其他基本多文种平面之外的字符） | 6（两个码元，各 3 字节） | 4                  |

每个 pack 是一个帧：接收方恰好读取 pack 的那些字节，丢失一个字节就使帧无效。因此，
pack 中的字符串不需要自同步编码。限制 `[D(+N)]` 按 UTF-16 码元计数，所以一个 emoji 算两个
（见[字段与类型](#fields-and-types)）。

有时接收方必须得到原始 UTF-8 字节，而不是字符串。例如，它存储或中继这些字节，或把它们写入文件。
这时，trim 在那一段链路上把该字段按 UTF-8 发送（见 [Trims](#trims)）。

集合在条目之前发送它的长度。例外是常量长度的数组（带 `[D]` 的 `T[]`）：它的长度从不发送。
集合的各种形式见[字段与类型](#fields-and-types)。数组或列表的长度是一个定宽字段。声明的最大长度决定它的大小：

| 声明的最大长度      | 长度字段     |
|:------------------------|:-------------|
| 不超过 255               | 1 字节       |
| 不超过 65,535            | 2 字节       |
| 不超过 16,777,215        | 3 字节       |

空集合发送零长度。缺失的集合只发送它的空值位。对没有 `[D]` 的字段，默认最大值
来自 `_DefaultMaxLengthOf`。如果你不改动它，它是 255（见[字段与类型](#fields-and-types)）。

<a id="value-packs"></a>
### Value Packs

**Value Pack** 是所有字段合起来能放进 64 位的 pack。生成器把它变成单个整数。没有对象，没有
堆分配，没有间接寻址。在 C#、Java、Rust、Go、C++ 和 C 中总是如此。在 TypeScript 中，只要 pack 放得进 53 位，也是如此。
你不用标记来声明 Value Pack。生成器会找出它。

```csharp
class PositionPack      // 48 位：一个 Value Pack
{
    float x;            // 32 位
    byte  layer;        //  8 位
    byte  flags;        //  8 位
}

class StatusFlags       // 6 位：一个 Value Pack
{
    [MinMax(0, 7)] byte priority;  // 3 位
    bool                is_leader; // 1 位
    [MinMax(0, 3)] byte mode;      // 2 位
}
```

<a id="what-makes-a-pack-a-value-pack"></a>
#### 什么让一个 pack 成为 Value Pack

当一个 pack 的所有字段都属于下列种类，且它们的总宽度不超过 64 位时，这个 pack 就是 Value Pack：

| 字段种类                      | 宽度                                         |
|:----------------------------|:---------------------------------------------|
| `bool`                      | 1 位                                         |
| 整数、`float`、`double`      | 其类型的宽度，用 `[MinMax]` 可更少              |
| `char`                      | 16 位                                        |
| 枚举                         | 其编码的宽度                                  |
| decimal                     | 其范围的位数：±(10^precision − 1)             |
| `DateTime`                  | 64 位                                        |
| 另一个 Value Pack            | 它自己的宽度                                  |

可为空字段需要给它的 null 留出空间：如果它的位里有空闲编码，就用这个编码，否则再加一位。有字符串、数组、
其他集合、`Binary` 或 `Stream`/`File` 字段的 pack 永远不是 Value Pack。包含自身的 pack 也永远不是 Value Pack。

AdHocAgent 做自己的估算。它按声明的宽度计算每个字段，再给每个可为空字段加一位。生成器用收窄后的宽度做最终决定。
因此，如果一个 pack 只靠它的 `[MinMax]` 特性降到 65 位以下，它也是 Value Pack。

```csharp
class Point2 { float x; float y; }           // 64 位：一个 Value Pack；作为数组条目它是一个数
class Point3 { float x; float y; float z; }  // 96 位：一个普通 pack；作为条目它是一个嵌套对象
class Over_64bit_by_one { float? f32; int i32; } // 33 + 32 = 65 位：不是 Value Pack
class Narrowed { [MinMax(0, 1_000)] long a; int b; } // 按声明是 64 + 32，收窄后是 10 + 32：一个 Value Pack
```

**一个 Value Pack 中的三个坐标。** 三个 `float` 坐标占 96 位，对 Value Pack 来说太多。请改为把每个坐标声明为
[Decimal](#decimal)。decimal 是固定步长的整数，在 Value Pack 中它只占其范围所需的位：

```csharp
class Meters { [Decimal(6, 2)] decimal TYPEDEF; }   // -9 999.99 … 9 999.99，步长 1 cm：21 位

class Point                                          // 3 × 21 = 63 位：一个 Value Pack
{
    Meters x;
    Meters y;
    Meters z;
}

class Track { [D(1000)] Point[] path; }             // 1 000 个点，每个点都不是对象
```

`Point` 现在具有 Value Pack 的所有特性：

- 它没有对象，也没有堆分配。作为数组条目，一个点是一个 64 位数。
- 它可以是 Map 的键或 Set 的条目。
- 它的数据在线上占 8 字节，而不是 12 字节。
- 范围有 1 999 999 个值，但 21 位能容纳 2 097 152 个编码。一个空闲编码表示 null，所以 `Meters? z` 也占 21 位。

精度和 scale 决定步长和范围。精度为 6 位时，一个坐标占 21 位，三个坐标放得下：

| 声明              | 步长（单位为 1 米时） | 范围         | 位数               |
|:------------------|:---------------------|:-------------|:-------------------|
| `[Decimal(6, 3)]` | 1 mm                 | ±999.999 m   | 21                 |
| `[Decimal(6, 2)]` | 1 cm                 | ±9 999.99 m  | 21                 |
| `[Decimal(6, 1)]` | 10 cm                | ±99 999.9 m  | 21                 |
| `[Decimal(7, 2)]` | 1 cm                 | ±99 999.99 m | 25：三个坐标放不下 |

下面每一行声明一个由三个坐标组成的 Value Pack。请选择步长符合需要的那一行：

```csharp
// 单位是 1 米。
class Point_1mm  { [Decimal(6, 3)] decimal x; [Decimal(6, 3)] decimal y; [Decimal(6, 3)] decimal z; }  // ±999.999 m，步长 1 mm：63 位
class Point_1cm  { [Decimal(6, 2)] decimal x; [Decimal(6, 2)] decimal y; [Decimal(6, 2)] decimal z; }  // ±9 999.99 m，步长 1 cm：63 位
class Point_10cm { [Decimal(6, 1)] decimal x; [Decimal(6, 1)] decimal y; [Decimal(6, 1)] decimal z; }  // ±99 999.9 m，步长 10 cm：63 位
class Point_1m   { [Decimal(6, 0)] decimal x; [Decimal(6, 0)] decimal y; [Decimal(6, 0)] decimal z; }  // ±999 999 m，步长 1 m：63 位
class Point_room { [Decimal(5, 2)] decimal x; [Decimal(5, 2)] decimal y; [Decimal(5, 2)] decimal z; byte floor; }  // ±999.99 m，步长 1 cm，另加楼层号：3 × 18 + 8 = 62 位
```

最后一行中，精度 5 让每个坐标占 18 位。空出的 10 位可以再放一个小字段，这里是楼层号。

**为什么用固定步长。** `float` 在零附近步长很小，但离零越远步长越大。decimal 在整个范围内步长相同。对坐标来说，重要的是
最大误差，而最大误差在区域的边缘。游戏引擎和 3D 格式也用同样的方法保存位置：

- Unreal Engine 把位置作为固定步长的整数发送：`FVector_NetQuantize`（步长 1）、`FVector_NetQuantize10`（步长 0.1）和
  `FVector_NetQuantize100`（步长 0.01）。
- glTF 在 `KHR_mesh_quantization` 扩展中把位置存为整数。节点的变换给出缩放和偏移。

**让范围保持小。** 发送相对于局部原点的坐标，例如相对于玩家、图块或扇区。范围越小，同样的 21 位给出的步长越细：
`[Decimal(6, 3)]` 在 ±1 km 内给出 1 mm 的步长。

在生成的代码中，坐标是 decimal 类型 `Meters` 的值，而不是 `float`。如果你的代码用 `float` 计算，就在边界处转换这些值，
使用从 `double` 的转换和一个舍入模式（见 [Decimal](#decimal)）。

你需要三个 `float` 值的完整精度吗？如果你单独发送它们，它们仍然可以不借助对象在线上发送。它们作为空 pack 的头部字段发送
（[带头部的空 pack](#an-empty-pack-with-a-header-values-without-an-object)）。

和任何其他类型一样，Value Pack 可以是字段、数组条目、Map 的键或值，或 Set 的条目。你注入到 Value Pack 中的字段
（见[由 pack 构建 pack](#building-packs-from-packs)）把它的位加到 pack 中。只要仍然放得下，pack 就仍是 Value Pack。

<a id="how-a-value-pack-is-laid-out"></a>
#### Value Pack 的位布局

在载体整数中，每个字段有一个固定的位槽。AdHoc 自己协议中的 `Progress` pack 占 23 位：

![32 位无符号载体中的 23 位 Progress Value Pack。字段 percent 在第 0~6 位，lang 在第 7~11 位。字段 what 在第 12~15 位，level 在第 16~18 位。字段 pass 在第 19~20 位，passes 在第 21~22 位。字段 pass 和 passes 都以值减 1 存储。第 23~31 位未使用。载体下方是线路：一个线路 ID 字节，然后是 3 个字节。线路下方有三条泳道。第一条泳道是带 uint Value 和属性的 C# partial struct。第二条泳道是带 @Progress 标记和静态 get、set 分组的 Java int。第三条泳道是带合并命名空间的 TypeScript number。三条泳道都指向同一段字节。](docs/img/dev-07-value-pack-bits.zh-CN.svg)

单独发送 Value Pack 时，先是它的线路 ID。然后线路上是固定位，向上取整到整字节
（`Progress`：3 字节）。Value Pack 的 varint 字段跟在固定位之后，每个都是独立的 varint。例如，在注入了
`[X] short event_code` 的 `StatusFlags` 中，6 个固定位占一个字节。然后 `event_code` 以 ZigZag varint 跟在后面。

<a id="smart-flattening"></a>
#### 智能扁平化

如果一个 Value Pack 只有一个字段，这个 pack 就消失在使用它的字段中。那个字段直接保存内部的值。

```csharp
class Temperature   { float celsius; }
class SensorReading { Temperature measurement; }   // 生成为：float measurement

class Pressure       { float kilopascals; }
class PressureSensor { Pressure? reading; }        // 生成为：float? reading - null 得以保留

class Voltage      { float volts; }
class PowerLevel   { Voltage? level; }
class DeviceStatus { PowerLevel? power; }          // 链条也会扁平化：power 是可为空的 float
```

扁平化保留可为空性。如果链条中任一环可为空，扁平化后的字段就可为空。每个可为空的环在字段的位中
保留自己的 null 编码。因此，对 `DeviceStatus.power`，“没有功率等级”和“有功率等级但没有电压”在线上仍是不同的值。

Set 的条目也是如此。有了 `class FloatWrapper { float v; }` 和 `class FloatWrapperNullable { float? v; }`，字段
`Set<FloatWrapper?>`、`Set<FloatWrapperNullable>` 和 `Set<FloatWrapperNullable?>` 都变成 `Set<float?>`。

<a id="the-generated-value-pack-in-each-language"></a>
#### 各语言中生成的 Value Pack

| 目标       | 表示                                                                                                       | 分配                             |
|:-----------|:-----------------------------------------------------------------------------------------------------------|:---------------------------------|
| C#         | 基于一个无符号整数 `Value` 的可变 `partial struct`，每个字段一个属性                                       | 无：值类型                       |
| Java       | 标记载体基元类型的 type-use `@interface`，静态访问方法在嵌套接口中                                         | 无：只有基元类型                 |
| TypeScript | `type Pack = number` 与访问器函数的 `namespace Pack { ... }` 合并                                          | pack 不超过 53 位时无分配        |
| Rust       | 一个 `#[repr(transparent)] pub struct Pack { pub Value: u32 }`（`Copy`），每个字段一个 getter `field()` 和一个 setter `set_field(v)` | 无：一个 `Copy` 值 |
| Go         | 一个 `type Pack struct { Value uint32 }`，每个字段有方法 `Field()` 和 `SetField(v)`                          | 无：值类型                       |
| C++        | 基于 `Value` 的 `struct Pack final`，每个字段一对重载的 `field()` / `field(v)`（`constexpr`）                 | 无：值类型                       |
| C          | 一个 `struct gen·__·Pack { uint32_t Value; }`，带内联函数 `gen·__·Pack·field(&p)` 和 `gen·__·Pack·set_field(&p, v)` | 无：值类型 |
| Swift      | 一个 `public struct Pack { public var value: UInt32 }`（`Hashable`、`BitwiseCopyable`），每个字段一个 getter `field()` 和一个 setter `set_field(v)`。可能缺失的 pack 用 `Pack.Nullable` | 无：值类型 |
| Dart       | 一个 `extension type const Pack.raw( int _v ) implements int`，每个字段一个 getter，`with_field(v)` 返回修改后的 pack，还有构造函数 `Pack( field: … )`。可能缺失的 pack 用 `Pack_Nullable` | 无：一个 `int` |
| Python     | 基于 C 值的不可变对象，每个字段一个只读属性。`copy.replace( v, field = … )` 生成另一个 pack                  | 一个 Python 对象（C 核心保存整数） |

所有这些形式在线上写出相同的字节。

<details>
<summary>各语言的细节</summary>

**C#。** struct 包含一个无符号整数 `Value`，它的宽度足够容纳这些位：23 位的 `Progress` 用 `uint Value`，64 位 pack 用
`ulong Value`。struct 有：

- 从载体构造的构造函数（`new Progress(bits)`），
- 与载体之间的双向隐式转换，
- `IEquatable<T>` 的实现，
- 也适用于 `Progress?` 的 `==`/`!=` 运算符。

字段是一个属性：

```csharp
var progress = new Progress();
progress.what    = 2;                 // "compiling"
progress.percent = 40;
progress.pass    = 1;
uint bits = progress;                 // 到载体的隐式转换
string text = Progress.TEXT[progress.what];
```

**Java。** Java 没有用户自定义的值类型，所以代码从不创建实例。pack 是一个注解，标记保存它的基元：
`@Progress int`。载体是能容纳它的最小 Java 基元：`boolean`、`byte`、`char`、`int` 或 `long`。无符号 8 位
和 16 位字段映射到 `char`。每次字段访问都是注解的一个嵌套接口中的静态方法。这些嵌套接口是分组 `get`、
`set`、`hasValue`、`to_null`、`New` 和 `jso`。

[SlimEnum IntelliJ 插件](https://github.com/cheblin/SlimEnum)（[JetBrains Marketplace](https://plugins.jetbrains.com/plugin/10316-slimenum)）
读取 Value Pack 和枚举上的这些 `@interface` 标记。有了这个插件，IDE 把普通的 `long` 当作有类型的枚举或标志集来处理。
插件提供：

- 上下文感知补全，
- switch-case 收窄，
- 对按位或组合的标志的支持，
- 非法值检测。

**TypeScript。** pack *就是*一个 number：`type Pack = number`。合并的 `namespace Pack` 包含分组 `get`、`set`、`hasValue`、
`to_null`、`New` 和 `jso`。每个分组中每个字段有一个函数，这些函数执行位运算。宽于 53 位的
pack 放不进 `number`，所以它是一个类实例。整个 pack 的“无值”是一个越界哨兵，写成字面量类型。因此，TypeScript
会自动收窄它。

**Rust、Go、C++ 和 C。** 与 C# 相同，pack 是一个由单个无符号整数 `Value` 构成的 struct。代码按值复制它。每个字段有一个
getter 和一个 setter。pack 还能与它在线上的编码双向转换：

| 语言     | 字段的 getter / setter                                               | 与编码之间的转换                       |
|:---------|:---------------------------------------------------------------------|:---------------------------------------|
| Rust     | `percent()` / `set_percent(v)`                                       | 与载体和 `u64` 之间的 `From`           |
| Go       | `Percent()` / `SetPercent(v)`                                        | `p.Ulong()` 和 `Progress_Ulong(code)`  |
| C++      | `percent()` / `percent(v)`                                           | `explicit` 转换                        |
| C        | `gen·__·Progress·percent(&p)` / `gen·__·Progress·set_percent(&p, v)` | `·to_u64` / `·from_u64`                |

可为空的字段另加 `percent_hasValue()` 和 `percent_to_null()`（Go 中是 `Percent_hasValue()`、`Percent_to_null()`）。

整体可能缺失的 pack 是 `Progress::Nullable`（Go 中是 `Progress_Nullable`，C 中是 `gen·__·Progress·Nullable`）。它是同一个
数，保留一个编码表示“无值”。要检测它，用 `hasValue()`。要把它设为“无值”，用 `to_null()`。在 Go 中，这两个
调用是 `HasValue()` 和 `To_null()`。

**Swift。** pack 是一个由单个无符号整数 `value`（小写）构成的 struct。代码按值复制它。每个字段有
`field()` / `set_field(v)`，`init(from: UInt64)` 从编码生成 pack。整体可能缺失的 pack 是
`Pack.Nullable`。它有 `Pack.Nullable.of( pack )`、`Value()`、`hasValue()`、`to_null()`，以及 `optional`，后者把它作为 `Pack?` 给出。

**Dart。** pack 是一个 `int`：`extension type const Pack.raw( int _v ) implements int`。

- 你像读取 C# struct 的属性一样读取字段：`progress.percent` 读取一个字段。
- Dart 的 pack 不可变，所以写入返回修改后的 pack：`progress = progress.with_percent( 40 )`。
- `Progress( what: 2, percent: 40, pass: 1 )` 生成一个 pack。`Progress.EMPTY_PACK` 是起始的 pack。
- 可为空的字段另加 `percent_hasValue` 和 `percent_to_null()`。
- `toJSON()` 把 pack 作为 JSON 文本给出。
- 如果单字段 pack 的字段保存 Dart `null`，这个 pack 是 `typedef Pack = Pack_?`。它的成员在 `extension Pack$ on Pack` 中，
  `Pack_( field: … )` 生成一个这样的 pack。
- Dart 没有嵌套类型。因此，整体可能缺失的 pack 是 `Pack_Nullable`。它的用法与 C# 中的
  `Pack.Nullable` 相同：`Pack_Nullable( pack )`、`maybe.hasValue`、`maybe.Value`，以及表示没有 pack 的 `Pack_Nullable.NULL`。

**Python。** pack 是基于 C 值的不可变对象。每个字段是一个只读属性。字段也是构造函数的关键字参数，
并且在 `__match_args__` 中。`copy.replace( pack, field = value )` 生成修改后的 pack。

以带范围的单字段 pack 为例，如 `[MinMax(400_000_000, 400_000_193)] int`。TypeScript 集合把它保存为它的**编码**
`value - MIN`，AdHoc 也按这个编码发送它。这里编码是一个字节。`Pack.Nullable.get( code )` 给出值，
`Pack.Nullable.set( value )` 给出编码。如果范围接近 `long` 的末端，值是 `bigint`，因为它放不进
`number` 的 53 位。但它的编码仍是 `number`。

在**抽象**（`-`）pack 中，你的代码实现的访问器以编码形式给出和接收这样的字段。这个编码是一个
`number`，正是在线上发送的内容。不做移位，也不为每个条目创建 `bigint`。需要值的地方，
用 `Pack.Nullable.get`/`set` 转换。在 C# 和 Java 中，这些访问器给出和接收 pack 本身。在那里 pack 是值类型，
移位没有成本。

</details>

<a id="working-with-a-value-pack-in-java-and-typescript"></a>
#### 在 Java 和 TypeScript 中使用 Value Pack

在这两种语言中，你用相同的方式写调用。顺序是 pack，然后是分组，然后是字段：

| 操作                              | 调用                                              |
|:----------------------------------|:--------------------------------------------------|
| 读字段                            | `Pack.get.field( pack )`                          |
| 写字段                            | `pack = Pack.set.field( pack, value )`            |
| 字段是否保存值                    | `Pack.hasValue.field( pack )`                     |
| 让字段不保存值                    | `pack = Pack.to_null.field( pack )`               |
| 构造 pack                         | `Pack.New.of( field, field, ... )`                |
| 从空 pack 开始（Java）            | `Pack.EMPTY_PACK`                                 |
| pack 的 JSON 文本                 | `Pack.jso.n( pack )`，也可 `Pack.New.str( pack )` |

```java
@PositionPack long pack = PositionPack.New.of( 1.5f, (char) 3, (char) 4 ); // x, layer, flags：描述中的顺序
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

* **pack 是第一个参数，值是第二个参数。setter 返回 pack。** pack 是一个值，所以调用不会原地修改它。如果你写
  `Pack.set.field( pack, value )` 而不写 `pack =`，修改就丢失了。例外是宽于 53 位的 TypeScript pack。它是一个对象，
  setter 修改它并返回同一个对象。因此，同一行代码在两种情况下都能工作。
* **`Pack.New.of` 按字段的声明顺序接收字段**，而不是按位的顺序。在 `Progress` 中，`percent` 在第 0 位，但它是第五个
  参数。要让字段不保存值，请在 `Pack.New.of` 之后调用 `Pack.to_null.field( pack )`。
* **只有当 pack 有可为空字段时，`hasValue` 和 `to_null` 才存在。**
* **单字段 pack 有同样的分组。** 因此，pack 增加第二个字段时，你的代码不变。它的 setter 只接收值：
  `Pack.set.field( value )`。
* **JSON。** 在 Java 中，运行时的 `JsonWriter` 生成文本。在 TypeScript 中，`JSON.stringify` 生成文本。`bigint` 写成
  它的数字后跟 `n`，与 `AdHoc.JSON_EXT()` 的写法相同。即使你的代码没有调用 `JSON_EXT()`，也是如此。
* **生成的代码有自己的文档。** 每个 Value Pack 的文档注释用 pack 及其字段的名字列出这些调用，
  可以直接复制。它展示如何构造、读取和写入 pack，如何得到 JSON，以及缺失 pack 的形式。

> [!NOTE]
> 生成器不再生成旧的访问器 `Pack.field__.Val.get( pack )`（Java）和 `Pack.field__.get( pack )`（TypeScript）。
> 辅助类型 `Pack.field__` 只保留字段的常量：`MIN`、`MAX`、`NULL`。

<a id="a-value-pack-that-may-be-absent"></a>
#### 可能缺失的 Value Pack

以可为空 Value Pack 为类型的字段需要一个表示“没有 pack”的值。生成器选择载体的一个越界编码，
并把它发布为 `NULL`：

* **C#**：嵌套 struct `Pack.Nullable` 保存载体（`value`），并能转换为 pack（`Value`）。它有 `hasValue`、
  `to_null()` 和常量 `NULL`。
* **Java**：注解 `@Pack.Nullable` 标记可能不保存 pack 的基元。它的分组 `Pack.Nullable.value` 有
  `set( pack )`、`to_null()`、`hasValue( maybe )` 和 `get( maybe )`。常量 `Pack.Nullable.NULL` 在这个分组旁边。
  可为空的形式可能需要比 pack 更宽的基元。保存在 `int` 中的 32 位 pack 在可为空时是 `long`，
  `NULL = 0x1_0000_0000L`。
* **TypeScript**：字面量类型的哨兵，如上面 TypeScript 一段所说。

<a id="the-layout-of-a-pack-on-the-wire"></a>
### pack 在线上的布局

在线上，pack 由以下部分组成：

1. 它的线路 ID（见[编号表](#numbers-tables)），
2. 它的头部字段，如果有（见[由 pack 构建 pack](#building-packs-from-packs)），
3. 它的字段，一个接一个。

作为另一个 pack 的字段的 pack 就地写入，不带线路 ID。pack 前面没有长度。接收方的生成代码
告诉它接下来是什么。字段不携带编号，也不携带标签。接收方只按位置识别字段。

生成器按组写入字段。每组内字段保持描述中的顺序：

| 组                               | 字段                                                                              | 写入方式                                                                                                                                                                                 |
|:---------------------------------|:----------------------------------------------------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 1. 固定宽度基元                  | 不可为空、且不是位字段的数字和 `char`                                             | 其字节，小端序                                                                                                                                                                         |
| 2. 位字段                        | `bool`、小的 `[MinMax]` 范围、小枚举及其可为空形式                                | 打包在一起，低位在前，向上取整到整字节                                                                                                                                                 |
| 3. varint 字段                   | `[A]`、`[V]`、`[X]` 字段                                                          | 每个一个 varint。pack 有位字段或有超过四个的 varint 字段时，varint 的长度位接续位字段字节，然后是它们的载荷字节（见[varint 是如何写入的](#how-a-varint-is-written)） |
| 4. 可为空字段和引用字段          | 字符串、pack 类型字段、集合、null 不是编码的可为空字段                            | 每八个字段前面一个字节的空值位，然后是每个存在的字段                                                                                                                                   |
| 5. 通道                          | `Stream` 和 `File` 字段                                                           | 在所有其他字段之后                                                                                                                                                                     |

第 1 至 3 组保存单个基元字段：数字、布尔、字符、枚举和作为字段的 Value Pack。在只有
基元字段的 pack 中，AdHoc 先写最宽的固定宽度字段。同宽度的字段保持声明顺序。当你
由其他 pack 构建一个 pack 时，它自己的字段在前。继承和注入的字段跟在后面，顺序见
[由 pack 构建 pack](#building-packs-from-packs)。

一个示例：

```csharp
class Reading
{
    string?                 label;     // 第 4 组：空值位，然后是 varint 计数 + 字符
    ushort                  sensor;    // 第 1 组：2 字节
    [MinMax(-11, 75)] short celsius;   // 第 2 组：87 个值，7 位
    bool                    alarm;     // 第 2 组：1 位
    [X(2_000, 20_000)] int  pressure;  // 第 3 组：ZigZag(value - 20 000)，位字段之间的一个长度位，然后是它的字节
    uint?                   sequence;  // 第 4 组：空值位，然后是 4 字节
    [D(16)] ushort[,]       samples;   // 第 4 组：空值位，然后是一个 1 字节长度和每个条目 2 字节
}
```

取以下值：

- `label = "ok"`、`sensor = 513`、`celsius = 20`、`alarm = true`、`pressure = 20 001`，
- `sequence` 缺失，
- `samples = [1, 2]`。

这时线路 ID 之后的字节是：

| 字节             | 字段                    | 原因                                                                                       |
|:-----------------|:------------------------|:-------------------------------------------------------------------------------------------|
| `01 02`          | `sensor`                | 513 = 0x0201，小端序                                                                       |
| `9F`             | `celsius`、`alarm`      | celsius 编码 20 - (-11) = 31 在第 0~6 位，alarm 在第 7 位                                  |
| `00`             | `pressure` 及其长度     | 位字段继续进入第二个字节：pressure 的长度位 0，随后一个载荷字节                            |
| `02`             | `pressure` 及其载荷     | 20 001 - 20 000 = 1，ZigZag(1) = 2                                                         |
| `05`             | 空值位                  | label 存在（位 0），sequence 缺失（位 1），samples 存在（位 2）                            |
| `02 6F 6B`       | `label`                 | 2 个码元，然后是 `o` 和 `k`                                                                |
| `02 01 00 02 00` | `samples`               | 长度 2 一个字节（最大为 16），然后两个 `ushort`                                            |

这个 pack 占十四个字节，`sequence` 只花费它的空值位。`celsius` 和 `alarm` 的八位填满第一个位字段字节。
因此，`pressure` 的长度位开始第二个字节。如果 `celsius` 只用 6 位，这三个字段会共享一个字节。

![上方是逐字段声明的 Reading pack，下方是它变成的字节。首先是线路 ID。然后 sensor 占 2 个小端字节，celsius 和 alarm 在一个位字段字节中。第二个位字段字节保存 pressure 的长度位，下一个字节是 pressure 的一个载荷字节。然后一个空值位字节保存 label、sequence 和 samples 的位。最后是 label 和 samples。箭头从每个声明的字段指向它的位置。箭头展示各组的顺序。固定宽度字段在最前，然后是带 varint 长度位的位字段。然后是 varint 载荷，可为空字段和引用字段在最后。每组保持声明顺序。通道在所有其他字段之后。](docs/img/dev-07-pack-wire-layout.zh-CN.svg)

<a id="why-reordering-fields-changes-the-protocol"></a>
#### 为什么调整字段顺序会改变协议

字段没有编号。因此，字段的顺序和它们的类型一样，是线上格式的一部分。

在线上，每个字段进入上表五组中的一组。生成器从不把字段移出它的组。在只有基元字段的 pack 中，它还按宽度排列字段。生成器从不按名称排序字段。
同组同宽的字段保持描述中的顺序，基元字段也是如此。这有两个结果：

* **如果同组的两个字段互换位置，pack 在线上就不同了。** 例如，交换 AdHoc 自己协议的
  `Login` pack 中的 `ulong uuid_hi;` 和 `ulong uuid_lo;`。这时两台主机会在错误的位置读取这两半。
  你必须重新生成并同时部署所有发送或接收这个 pack 的主机。
* **如果字段越过其他组的字段移动，什么都不变。** 越过字符串移动的基元字段仍在它的组中的同一
  位置。

```csharp
class Span { int from; int to; }       // 已部署的形式
class Span { int to; int from; }       // ✗ 同组的两个字段互换：按旧行构建的主机把 `to` 读成 `from`

class Note { string? text; int id; }   // 已部署的形式
class Note { int id; string? text; }   // ✓ id 仍在第 1 组，text 在第 4 组：字节相同
```

如果你移动整个声明（pack、主机、连接），也什么都不变。AdHoc 按编号识别它们，不按位置
（见[编号表](#numbers-tables)）。但如果你按名称排序 pack 的字段，或按含义把它们分组，你就改变了协议。

[协议的演进](#evolving-a-protocol)说明以下内容：

- 哪些编辑改变线上格式，
- 如何开始协议的新一代，
- `.cs~` 报告，它列出一次编辑波及的每台主机。

---

<a id="building-packs-from-packs"></a>
## 由 pack 构建 pack

*模型：项目 → 主机 → 连接 → Actor → 状态 → 分支 → **pack → 字段** → 线上字节*

pack 不必自己声明所有字段。它可以从其他 pack 获取字段，并移除其中一些。项目也可以用一条声明给许多 pack
添加字段。可以添加两种不同的字段，它们落在不同的位置：

- **载荷字段**成为 pack 的一部分。它们在生成的 pack 类中，随 pack 的载荷传输，与你在类体中声明的字段一样。获得它们的方式有：
  - 用 C# 继承或 `_<(...)>` 继承它们，
  - 用 XML 指令（`<see cref="..."/>+` 和 `-`）导入或移除它们，
  - 用 `FieldsInjectInto` 模板把它们注入到一整组 pack 中。
- **头部字段**是用 `HeaderFor` 声明的协议元数据。它们不是 pack 类的一部分。连接在线路 ID 与载荷之间发送它们，并且只在
  单独发送该 pack 时发送。

本章前半部分讲载荷字段：AdHocAgent 如何构建 pack 的字段列表，以及字段的顺序。后半部分讲 pack 头部。

<a id="how-a-packs-field-list-is-assembled"></a>
### pack 的字段列表如何组装

AdHocAgent 分四步构建每个 pack 的字段列表，顺序始终相同。每一步都适用两条规则。

**名称占用。** 字段名进入列表后，就被占用。如果后面的步骤带来同名字段，AdHocAgent 跳过该字段，无论它的类型如何。唯一的
例外是字段注入：注入的字段替换已有的字段。

**共享字段，而非副本。** 导入或继承的字段与其源 pack 中的字段是同一个字段定义，不是副本。源 pack 是定义该字段的唯一
位置。由它构建的所有 pack 都跟随它：

- 如果你在源中改变字段的类型、特性或文档，所有获取该字段的 pack 也随之改变。
- 如果你用 IDE 的重构工具重命名字段，IDE 也会重命名指向它的 `cref`。

| 步骤 | 来源                                                                                            | 名称已在列表中的字段             |
|------|-------------------------------------------------------------------------------------------------|----------------------------------|
| 1    | **原生字段**：在类体中声明的字段                                                                | -（它们最先到来）                |
| 2    | **字段注入**：目标集合包含该 pack 的每个 `FieldsInjectInto` 模板                                | 注入的字段**替换**它             |
| 3    | pack 文档注释中的 **XML 指令**，从上到下：`+` 添加，`-` 移除                                     | 添加时被跳过                     |
| 4    | **基类列表**，从左到右：C# 基类，然后是 `_<...>` 项；`X<...>` 移除                              | 被跳过                           |

![Order 示例四个步骤的流程图。第 1 步，原生字段：version 和 note。第 2 步，FieldsInjectInto：在末尾添加 stamp，并会替换同名字段。第 3 步，XML see-cref 指令，从上到下，加号添加，减号移除：Common 添加 id，它的 version 因名称已被占用而被跳过。第 4 步，基类列表，从左到右（C# 基类，然后是 _<(A,B)> 项，X<C> 移除）：Tracing 添加 trace_id。第 4 步之后的虚线框表示另一个项目的 Modify<Pack> 之后可以改变列表。横幅说明规则：同名的第一个字段胜出，但注入的字段会替换。输出条显示最终列表 version、note、stamp、id、trace_id，每个来源一种颜色。生成器使用这个顺序。在线上，字段按种类分组，这个顺序在每组内保持。](docs/img/dev-08-field-composition.zh-CN.svg)

另一个项目中的 `Modify<Pack>` 之后可以改变列表。用它把复用的 pack 适配到新项目。见
[复用描述](#reusing-descriptions)。

组合引用可能形成环：例如 pack `A` 导入 `B` 的字段，而 `B` 继承 `A`。AdHocAgent 发现这个环，并在第二遍中解析这些 pack。
环不是错误。

<a id="importing-and-removing-fields-with-xml-directives"></a>
### 用 XML 指令导入和移除字段

**XML 指令**是 pack 正上方文档注释中的 `<see cref="..."/>` 元素，`/>` 之后紧跟一个标记：

- `+` 添加，
- `-` 移除。

不带标记，或标记前有空格的引用是普通引用。它是文档，不改变任何字段。生成的文档以同样的方式读取这个标记（见下方警告）。
指令在第 3 步运行：在原生字段和注入的字段之后，在基类列表之前。

| 指令                                         | 效果                                                             |
|----------------------------------------------|------------------------------------------------------------------|
| `/// <see cref="Pack.field"/>+`              | 添加该字段，除非其名称已被占用                                   |
| `/// <see cref="Pack"/>+`                    | 添加 `Pack` 的所有字段和常量，每一个都适用名称占用               |
| `/// <see cref="Pack.field"/>-`              | 移除该字段，如果此刻列表中有它                                   |
| `/// <see cref="Pack"/>-`                    | 移除此刻列表中 `Pack` 的所有字段                                 |

指令从上到下运行，名称的首次出现胜出。AdHocAgent 忽略同一行中标记之后的文本。因此
`/// <see cref="Player.id"/>+ // the key` 是正确的。

典型用法是一个小的更新 pack，它携带大 pack 的一些字段：

```csharp
class Player
{
    /// <summary>唯一 ID</summary>
    public int id;

    /// <summary>当前游戏得分</summary>
    public int score;

    /// <see cref="Player.id"/>+
    /// <see cref="Player.score"/>+
    class Update_score { }
}
```

生成的 `Update_score` 是 `{ int id; int score; }`，两个字段带着它们的文档。现在用 IDE 把 `score` 重命名为
`experience`，并把它的类型改为 `long`：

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

你没有改变 `Update_score`。IDE 重命名了 `cref`，它指向的字段现在是 `long`。生成的 `Update_score` 是
`{ int id; long experience; }`。

<a id="--removes-a-field-that-is-already-in-the-list"></a>
#### `-` 移除已在列表中的字段

`-` 不占用名称。它移除的正是那个字段定义，前提是指令运行时列表中有它。这有三个结果：

- 把 `-` 放在带来该字段的 `+` **之后**。在它上面的 `-` 什么也不移除，然后 `+` 会添加该字段。
- `-` 挡不住基类列表的字段。基类列表的字段在第 4 步到来，在所有 XML 指令运行之后。要移除继承的字段，在基类列表中用
  `X<...>`。或者用 `+` 只导入你需要的字段，并且不继承。
- `-` 只按身份移除它指名的字段。来自不同 pack 的同名字段保留。

你可以移除一个字段，再从另一个 pack 导入同名字段。这样新字段替换旧字段：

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

`-` 这一行在整个 `Common` 进入之后移除 `Common.id`。这释放了名称，`WideId.id` 占用它。新的 `id` 去到列表末尾。

各行的顺序决定结果，而且 `-` 永远够不到基类列表：

```csharp
/// <see cref="Common.debug_tag"/>-    // ✗ 先运行：此时还没有可移除的东西
/// <see cref="Common"/>+              //   然后 debug_tag 随其余字段进来
class TicketWrong { }                  // { id, version, debug_tag }

/// <see cref="Common"/>+
/// <see cref="Common.debug_tag"/>-    // ✓ 移除上一行带来的字段
class TicketRight { }                  // { id, version }

class Tracing { long trace_id; long span_id; }

/// <see cref="Tracing.span_id"/>-     // ✗ 什么也不移除：span_id 稍后才从基类列表到来
class JobWrong : Tracing { }           // { trace_id, span_id }

/// <see cref="Tracing.trace_id"/>+    // ✓ 只导入你想要的字段，而不是继承
class JobRight { }                     // { trace_id }
```

<details>
<summary>三个常见的指令模式</summary>

下面是三个常见模式。它们使用上面的 `Common` 和另一个源 pack：

```csharp
class SessionInfo
{
    public string token;
    public long   expires;
}

// 原生字段胜出：Common.version 被跳过，尽管它的类型不同。
/// <see cref="Common"/>+
class Release
{
    public string version;     // { string version; int id; string debug_tag; }
}

// 导入一个 pack，丢弃它的一个字段，再导入另一个 pack。
/// <see cref="Common"/>+
/// <see cref="Common.debug_tag"/>-
/// <see cref="SessionInfo"/>+
class LoginPacket { }          // { int id; int version; string token; long expires; }

// 改变导入字段的类型：原生声明它。
/// <see cref="Common"/>+
class BigIdPacket
{
    public long id;            // { long id; int version; string debug_tag; }
}
```

在 `BigIdPacket` 中，`<see cref="Common.id"/>-` 不改变任何东西。原生的 `long id` 占用了名称，所以 `Common.id` 从不
进入列表。

</details>

> [!WARNING]
> 把标记紧跟在 `/>` 之后。中间有空格时，`<see cref="Common.id"/> -` 是普通引用，什么也不移除。
>
> ```csharp
> /// <see cref="Common.id"/> -    // ✗ 普通引用：Common.id 保留
> /// <see cref="Common.id"/>-     // ✓ 移除 Common.id
> ```
>
> 如果指令指名一个主机或一个连接，运行停止，并给出
> “The pack … (…) takes …, which is neither a pack, nor a field, nor a constant: a pack takes or removes only those.”。
> 指令和普通引用在生成的文档中是什么样子，见 [Packs](#packs)。

<a id="inheriting-fields-c-inheritance-and-_"></a>
### 继承字段：C# 继承与 `_<(...)>`

继承在第 4 步带来另一个 pack 的所有字段。这是给许多 pack 同一组字段的最短方式。

C# 基类提供单继承：

```csharp
class Root                     // 共享字段；没有分支发送 Root 本身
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

`ReplyInts` 的字段列表是 `{ reply, id, hash, order }`。原生字段在前，基类字段在后，因为基类列表是第 4 步。

> [!NOTE]
> 继承的字段跟在 pack 自己的字段之后。AdHoc 自己的协议展示了这一点：
> `class Constants : Entity { [MinMax(0, 0xFFFF - 1)] ushort? parent; [D(65_000)] int[,] constants; }` 配合
> `class Entity { string name; max_65_000_chars doc; string inline_doc; }`，生成的字段顺序为
> `parent, constants, name, doc, inline_doc`。

来源多于一个时，添加 Meta 接口 `_<...>`，参数是一个 pack 元组。如果有 C# 基类，它排在最前：

```csharp
class Tracing  { long trace_id; long span_id; }
class Audit    { long user_id;  long stamp; }
class Envelope { long stamp;    int  hops; }

class Transfer : Tracing, _<(Audit, Envelope)>
{
    long amount;
}
// { amount, trace_id, span_id, user_id, stamp, hops }  - stamp 是 Audit 的：最左的来源胜出
```

基类列表从左到右运行。因此，当多个来源定义同一个名称时，最左边的来源胜出：`Envelope.stamp` 被跳过。

基类列表中的 `X<...>` 移除所指名 pack 在此刻列表中的所有字段。继承的字段是共享的，不是复制的。因此 `X<...>` 跨层级
有效：

```csharp
class TransferLite : Transfer, X<Tracing> { }      // { amount, user_id, stamp, hops }
```

`TransferLite` 通过 `Transfer` 继承 `trace_id` 和 `span_id`。它们与 `Tracing` 中的字段是同一批字段，所以 `X<Tracing>`
移除它们。

与继承字段同名的原生字段替换继承的字段。AdHoc 自己的协议用这种方式再次声明其基类 pack 的坐标：
`class View : XY { int x; int y; int w; int h; ... }`。

**生成器产出什么。** 派生 pack 的生成类型持有它的所有组合字段。你的代码像读写原生字段一样读写它们。C# 基类也随派生
pack 一起提供。发送或接收该派生 pack 的每台主机的生成代码都包含这个基类。基类是普通 pack，所以分支也可以单独发送它。
`_<...>` 中的 pack 只是字段来源，它们不会以这种方式随派生 pack 一起提供。例如，处理上面 `Transfer` 的主机，其代码中
也会得到 pack `Tracing`，但得不到 `Audit` 或 `Envelope`。

<a id="the-final-field-order-of-a-composed-pack"></a>
### 组合 pack 的最终字段顺序

字段顺序是线上格式的一部分（见[值如何变成字节](#how-values-become-bytes)）。因此，每个组合字段的位置都很重要。规则来自
四个步骤：

1. 原生字段，但不含被注入器替换的字段，
2. 注入的字段，按声明顺序（注入器的顺序，以及每个注入器中字段的顺序），
3. XML 指令添加的字段，从上到下，
4. 来自基类列表的字段，从左到右。

如果注入器声明的字段与原生字段同名，注入的字段替换原生字段。它位于注入的字段之中，按注入器的顺序排列。被头部修改器
替换的字段位于其他头部字段之后，按修改器的顺序排列。下面的例子展示了所有步骤：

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

`version` 和 `note` 是原生字段。`stamp` 是注入的。`Common` 添加 `id`，并跳过 `version`，因为这个名称已被占用。`Tracing`
添加 `trace_id`。如果 `Stamp` 在 `long stamp;` 之后也声明 `int version;`，注入的 `version` 替换原生字段。这时它落在注入的
字段之中，位于 `note` 和 `stamp` 之后：`{ note, stamp, version, id, trace_id }`。

生成器使用这个列表。在线上，它把字段按种类分组，这个顺序在每组内保持。见[值如何变成字节](#how-values-become-bytes)。
因此，当你做下面任一件事时，协议会改变：

- 移动一条指令，
- 改变基类列表的顺序，
- 添加一个注入器。

<a id="field-injection-fieldsinjectinto"></a>
### 字段注入：`FieldsInjectInto`

**字段注入器**是一个实现 `FieldsInjectInto<PackSet>` 的类。它是一个模板：AdHocAgent 把它的字段添加到 `PackSet` 中的每个
数据 pack 上，而注入器本身不是 pack。当一族 pack 都必须在载荷中携带某些字段时使用它，例如请求 id 或事件码。

```csharp
class CommonFields : FieldsInjectInto<_<(MyProject, X<Point2d>)>>
{
    string name;
    int    length;
}

class Point2d { float X; float Y; }
class Point3d { float X; float Y; float Z; }
```

目标集合是 `MyProject` 中位于其主机之外的所有数据 pack，不含 `Point2d`。`Point2d` 保持 `{ X, Y }`。`Point3d` 变成
`{ X, Y, Z, name, length }`：AdHocAgent 把注入的字段添加**在末尾**，在原生字段之后。

`PackSet` 是一个 [Pack Set](#pack-sets) 表达式。它可以是下面的一项，或它们组成的元组：

- 一个 pack，
- 一个 Named Pack Set，
- 一个项目、主机或 pack 作用域，带或不带 `@`，
- `_<...>` 或 `X<...>`，
- 一个过滤器模板。

元组不需要 `_<...>` 包装。一个实际例子把一个 varint 字段注入到项目的每个 pack 中：

```csharp
class CommonPayloadFields : FieldsInjectInto<Headers>
{
    [X] short event_code;
}
```

注入的字段是普通载荷字段。因此允许所有字段类型和特性（这里是 `[X]`）。下面描述的头部字段规则要严格得多。

**哪些 pack 是目标。** 注入到达集合中的每个数据 pack。这包括 Value Pack，以及只用作其他 pack 字段类型的 pack。例如，
Value Pack `StatusFlags` 也得到了 `event_code`。这些实体永远不是目标：枚举、常量集、typedef、`DateTimeDef`、
`TimeSpanDef` 和 `Duration` 定义、头部、头部修改器和其他注入器。

**名称冲突。** 目标可能已经有一个与注入字段同名的字段。这时注入器的定义（类型、特性、文档）替换该字段。该字段落在
注入的字段之中，位于剩余的原生字段之后。注入在 XML 指令和基类列表之前运行（第 2 步），所以注入的名称也胜过它们。

**规则**

| 规则                       | 会发生什么                                                                                                                                                               |
|----------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 注入器不是 pack | 它没有线路 ID，也没有生成的类。如果分支把它指名为载荷，运行停止：“...: ... is a FieldsInjectInto template, not a pack: it cannot be sent by itself. Send a pack with a field of this type.” |
| 注入器自己的字段  | AdHocAgent 只注入其主体中声明的字段。它的基类列表和文档注释中的 `<see cref>` 引用改变它的目标集合，而不是它的字段 |

**陷阱**

- 注入器改变每个目标的线上格式。这包括没有分支直接发送的嵌套子 pack 和 Value Pack。
- 不带 `@` 的项目作用域只包含主机之外的 pack。`FieldsInjectInto<MyProject>` 到达不了在主机内部声明的 pack。要到达它们，
  写 `FieldsInjectInto<@MyProject>`。见 [Pack Sets](#pack-sets)。

  ```csharp
  class RequestId : FieldsInjectInto<MyProject>  { long request_id; }  // ✗ 主机内部的 pack 得不到 request_id
  class RequestId : FieldsInjectInto<@MyProject> { long request_id; }  // ✓ 项目的每个 pack
  ```

<a id="pack-headers-headerfor"></a>
### pack 头部：`HeaderFor`

**pack 头部**是一组携带协议元数据的字段：例如路由数据、序号、会话 id 或时间戳。头部走在 pack 载荷的前面，但它不是
pack 的一部分。你为一组 pack 声明一次。连接在线路 ID 之后、载荷之前发送它的字段。你的代码可以在解析载荷之前读取它们。

头部在连接上，不在 pack 里。生成的 pack 类没有头部字段，你可以用不同的头部值发送同一个 pack 对象。

<a id="declaring-a-header-and-where-its-declaration-sits"></a>
#### 声明头部以及声明放在哪里

要声明头部，写一个实现 `HeaderFor<PackSet>` 的类。它的字段就是头部字段。`PackSet` 是一个
[Pack Set](#pack-sets) 表达式。因此，头部可以针对一个 pack、一个元组、一个带 `@` 的递归作用域、一个 Named Pack Set
或一个过滤器模板。也可以用 `X<...>` 排除。

**你在哪里声明头部类，就决定了它的作用域**，即头部随哪些传输走：

| 声明位置                | 头部随其目标 pack 走                        |
|-------------------------|---------------------------------------------------------------|
| 直接在项目中 | 双向，在携带该 pack 的每条连接上 |
| 在主机 `H` 内部       | 只在**去往** `H` 的路上：当 `H` 是接收方时    |
| 在连接内部     | 双向，只在该连接上                   |

连接主体除了 `HeaderFor` 头部之外不接受其他类（见[连接](#connections)）。主机作用域的头部描述它的主机期望在收到的
pack 前面看到什么。例如，在 `NodeA` 中声明的头部随 `NodeB` 发给 `NodeA` 的 pack 走。它不随 `NodeA` 发出的 pack 走。

<a id="header-fields-and-their-bits"></a>
#### 头部字段与它们的位

头部的字段被打包成位，这些位原样上线。每个字段占一个槽，槽的宽度是其跨度所需的宽度：`[MinMax(1, 24)] byte` 占 5 位，
`[MinMax(1_000_000, 1_080_000)] int` 占 17 位。

如果值放得进槽，槽里原样存放该值。如果放不进（最小值为负，或原始最大值比槽宽），槽里存的是 `value - min`。这是
[值的三层](#value-layers-ext-int-iot)中的规则：AdHoc 只在偏移带来好处的地方使用偏移。这条规则在所有语言中都一样。
因此，用一种语言写出的头部，在所有其他语言中读出来都一样。头部的访问器接收和返回声明的值。

<a id="several-headers-on-one-pack"></a>
#### 一个 pack 上的多个头部

头部之间不会互相覆盖。如果头部的作用域匹配该传输，并且它的目标集合包含该 pack，这个头部就随行。每个头部作为自己的
一组字段随行。同一个 pack 上的项目头部、主机头部和连接头部全都一起随行。

<details>
<summary>示例项目的描述</summary>

这个描述在全部三种作用域中声明头部：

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

        // 项目作用域：项目内主机之外的每个 pack，ServerStatus 除外。
        class ProjectScopeHeader : HeaderFor<(Headers, X<ServerStatus>)>
        {
            public ulong timestamp;
            public uint  session_id;
        }

        // 项目作用域：嵌套在 PlayerAction 中的 pack（不含 PlayerAction 本身），ChatMessage 除外。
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
            // 主机作用域：这些 pack 发往 NodeA 时随行。
            class NodeAHeader : HeaderFor<(PlayerEvent, Notice)>
            {
                public          uint host_specific_id;
                [MinMax(0, 31)] byte flags;            // 5 位
            }
        }

        /// <see cref = 'InJAVA'/>
        struct NodeB : Host
        {
            // 主机作用域：PlayerEvent 发往 NodeB 时随行。
            class NodeBHeader : HeaderFor<PlayerEvent>
            {
                public uint sequence_id;
                bool        is_urgent;
            }
        }

        interface CommunicationChannel : Connects<NodeA, NodeB>
        {
            // 连接作用域：双向，仅此连接。
            class ChannelScopeHeader : HeaderFor<(TeamCoordination, Notice)>
            {
                public uint   sequence_num;
                public ushort priority;
                bool          flag_bit;
            }

            interface Actor2 : Actor
            {
                [_____lr_____<@Headers>]       // 任一侧都可以发送项目的每个 pack
                struct Start { }
            }
        }
    }
}
```

</details>

两个主机生成的代码给每个 pack 恰好这些头部：

| Pack                             | NodeA → NodeB                          | NodeB → NodeA                                       |
|----------------------------------|----------------------------------------|-----------------------------------------------------|
| `Notice`                         | ProjectScopeHeader, ChannelScopeHeader | ProjectScopeHeader, NodeAHeader, ChannelScopeHeader |
| `PlayerEvent`                    | ProjectScopeHeader, NodeBHeader        | ProjectScopeHeader, NodeAHeader                     |
| `TeamCoordination`               | ProjectScopeHeader, ChannelScopeHeader | ProjectScopeHeader, ChannelScopeHeader              |
| `PlayerAction`                   | ProjectScopeHeader                     | ProjectScopeHeader                                  |
| `PlayerAction.GameStateUpdate`   | ProjectScopeHeader, RecursiveHeader    | ProjectScopeHeader, RecursiveHeader                 |
| `...GameStateUpdate.ChatMessage` | ProjectScopeHeader                     | ProjectScopeHeader                                  |
| `...ChatMessage.AuthRequest`     | ProjectScopeHeader, RecursiveHeader    | ProjectScopeHeader, RecursiveHeader                 |
| `ServerStatus`                   | 无                                   | 无                                                |

把这张表与声明对照：

- `ProjectScopeHeader` 在除 `ServerStatus` 之外的所有 pack 上。
- `RecursiveHeader` 不在 `PlayerAction` 本身上，因为 `@PlayerAction` 取嵌套在其中的 pack，但不取容器。
- `RecursiveHeader` 也不在 `ChatMessage` 上，因为 `X<...>` 移除了它。但它在 `AuthRequest` 上，`AuthRequest` 嵌套在
  `ChatMessage` 内部：`X<ChatMessage>` 只移除那一个 pack。
- `NodeAHeader` 只发往 `NodeA`，`NodeBHeader` 只发往 `NodeB`。
- 在发往 `NodeA` 的 `Notice` 上，三个头部叠在一起。

![嵌套方框表示项目 Headers、主机 NodeA、主机 NodeB 和连接 CommunicationChannel。每个方框持有它的 HeaderFor 类。两条线上泳道在主机之间运行：上方去往 NodeB，下方去往 NodeA。虚线连接表示每个头部走哪些泳道。ProjectScopeHeader 和 ChannelScopeHeader 走两条泳道。NodeAHeader 只走去往 NodeA 的泳道。NodeBHeader 只走去往 NodeB 的泳道（在 PlayerEvent 上，不在 Notice 上）。发往 NodeB 的 Notice 携带 id、ProjectScopeHeader、ChannelScopeHeader 和载荷。发往 NodeA 的 Notice 携带 id、ProjectScopeHeader、NodeAHeader、ChannelScopeHeader 和载荷：三个叠在一起的头部组。图例说明每个匹配的头部都随行，没有头部覆盖另一个头部。](docs/img/dev-08-header-scopes.zh-CN.svg)

<a id="what-the-generator-produces-for-headers"></a>
#### 生成器为头部生成什么

生成的 pack 类不含头部字段。头部在连接中：

- `Connection.Transmitter.Header` 和 `Connection.Receiver.Header` 为每个可能沿该方向传输的头部各持有一个嵌套接口。每个
  嵌套接口为每个字段提供一个 getter 方法和一个 setter 方法。每个头部还有一个 `getXxxHeader()` 方法。当该头部不在当前
  pack 上时，它返回 `null`。头部字段的行尾注释会带到它的访问器上。
- `send` 方法把该 pack 沿该方向携带的每个头部的值作为参数。它们一个头部接一个头部排列，在连接参数之前。
- 接收处理器在该 pack 之后，为该 pack 携带的每个头部得到一个头部对象。
- 每个 Actor 都有带头部的钩子：发送侧的 `OnSerializing` / `OnSerialized`，以及接收侧的 `OnReceiving` / `OnReceived`。
  `OnReceiving` 在收到线路 ID 和头部各位时运行，在解析载荷**之前**。因此，你可以先检查路由或会话字段。
  见 [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)。

[`[Compact]`](#whole-message-transports-compact) 连接没有 `Header` 接口、`send` 或钩子。每个头部是一个 C 结构体，只在带头部的 pack 上作为 `encode`、`decode` 和 `on_<P>` 的参数。

<details>
<summary>示例中 NodeA 的 C# 代码</summary>

对于上面的例子，`NodeA` 的 C# 侧是这样的：

```csharp
// Connection.Receiver.Header（形态）
public interface Header
{
    interface ChannelScopeHeader
    {
        uint   sequence_num();  void sequence_num(uint src);
        ushort priority();      void priority(ushort src);
        bool   flag_bit();      void flag_bit(bool src);
    }
    ChannelScopeHeader getChannelScopeHeader();   // null 表示当前 pack 没有 ChannelScopeHeader
    // ... ProjectScopeHeader, NodeAHeader, RecursiveHeader 同样如此
}
```

```csharp
// 发往 NodeB：ProjectScopeHeader + ChannelScopeHeader
Actor2.Start.send(packet,
                  timestamp, sessionId,             // ProjectScopeHeader
                  sequenceNum, priority, flagBit,   // ChannelScopeHeader
                  conn);

// 从 NodeB 接收：三个头部
Actor2.Start.OnReceiveD.Notice.handlers += (pack, project, nodeA, channel, conn, actor) =>
{
    ulong ts    = project.timestamp();
    byte  flags = nodeA.flags();
    uint  seq   = channel.sequence_num();
};
```

</details>

接收到的头部对象是连接的可复用接收缓冲区上的视图。在处理器里读取这些值。不要保留引用，因为下一个 pack 会覆盖它们。

<a id="headers-on-the-wire"></a>
#### 线上的头部

独立 pack 按这个顺序发出：

1. 线路 ID，
2. Actor 地址（只在编址多个 Actor 的连接上），
3. 头部各位，
4. 载荷。

该 pack 上所有头部的字段一个接一个、一组接一组地按位打包。生成器为连接设定它们的顺序：即 `send` 方法列出它们的顺序。
`bool` 占 1 位，带 `[MinMax(0, 31)]` 的字段占 5 位，其他基元类型占完整宽度。总和向上取整到整字节。不在该 pack 上的头部
不占空间。在例子中，`NodeA` 收到的 `Notice` 携带 96 + 37 + 49 = 182 个头部位。

在 [`[Compact]`](#whole-message-transports-compact) 连接上，pack 索引、头部位和载荷位依次相接，中间不取整，头部位计入 `bytes`。

作为另一个 pack 字段的 pack（子 pack）不携带头部：头部属于一次传输，而不属于 pack。一个 pack 可以单独发送，也可以用作
字段。这样的 pack 只在单独发送时才有头部。

![两行。上一行是单独从 NodeB 发往 NodeA 的 Notice。它的布局以线路 ID 和 Actor 地址（在编址多个 Actor 的连接上）开头。然后是边缘相接的头部组。ProjectScopeHeader 有 96 位（timestamp 64，session_id 32）。NodeAHeader 有 37 位（host_specific_id 32，flags 5）。ChannelScopeHeader 有 49 位（sequence_num 32，priority 16，flag_bit 1）。然后是 2 位填充和载荷 text。大括号标注：182 个头部位，一组接一组按位打包，向上取整为 23 个整字节，在解析载荷之前的 OnReceiving 中可用。下一行是同一个 pack 作为另一个 pack 的字段。它只显示载荷，头部组被划掉：子 pack 没有头部。侧注列出允许的头部字段类型：单个定宽基元类型，MinMax 可以让它更窄。不允许：nullable、string、Binary、pack、数组、Map/Set、D、A、V 或 X。](docs/img/dev-08-header-wire-layout.zh-CN.svg)

<a id="which-packs-carry-headers"></a>
#### 哪些 pack 携带头部

头部只附着于分支发送的 pack：即在[编号表](#numbers-tables)中获得线路 ID 的 pack。没有分支发送的目标得不到头部。
没有这种目标的头部不在生成的代码中。

头部附着于所有种类的被发送的 pack。其中包括：

- Value Pack，
- 空 pack（对空 pack 来说，头部就是线路 ID 之后的全部内容），
- `Stream` / `File` 通道 pack，此时头部在线路 ID 之后、成帧之前（见[流](#streams)）。

连接作用域的头部可以放在一个 Value Pack 和一个空 pack 上：

```csharp
class Flags                        // 一个 Value Pack
{
    [MinMax(0, 15)] byte kind;
    bool                urgent;
}

class Nop { }                      // 一个空 pack

// 位于发送 Flags 和 Nop 的连接内部
class Route : HeaderFor<(Flags, Nop)>
{
    [MinMax(0, 7)] byte hop;       // 3 位
}
```

一个项目还可以有这些头部：

- 一个排除一个 pack 的项目头部（`HeaderFor<(MyProject, X<Telemetry>)>`），
- 一个主机头部，
- 另一个连接上的一个头部。

当其中多个匹配同一次传输时，它们如上所述叠加。

保证送达使用同样的机制。`Resumable<HOST, PACKS>` 和 `[UDP]` 提供没有字段的头部。AdHocAgent 生成这些头部，并像任何
其他头部一样绑定它们（见[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)）。

<a id="an-empty-pack-with-a-header-values-without-an-object"></a>
#### 带头部的空 pack：没有对象的值

大于 64 位的 pack 不是 [Value Pack](#value-packs)。例如，三个 `float` 坐标构成一个 12 字节的 pack，而具体 pack 每次
发送都是一个对象。当你单独发送这样的值时，一个带头部的空 pack 可以携带它们。这样两侧都不创建对象：

```csharp
class Position { }                              // 一个空 pack：只有它的 id 走线

interface Link : Connects<Station, Drone>
{
    class XYZ : HeaderFor<Position>             // 坐标随头部走
    {
        public float x;
        public float y;
        public float z;
    }

    [____________r<Position>]
    struct Live { }
}
```

- 发送侧：生成的 `Position` 的 `send` 以 `x`、`y` 和 `z` 为参数，一个头部接一个头部。像任何头部一样，这些值进入连接
  发送队列的槽位。空 pack 没有要创建的对象。
- 接收侧：处理器得到 `XYZ` 头部，它是接收缓冲区上的视图，处理器从中读取 `x()`、`y()` 和 `z()`。在处理器里读取它们，
  因为下一个 pack 会覆盖这个视图。
- 在线上，这个 pack 是它的 id，后跟 96 个头部位（12 字节）。pack `{ float x, y, z; }` 的成本相同。

头部规则决定什么能放进去（见下文）：单个、不可为空的基元类型，`[MinMax]` 可以让它们更窄。字符串、数组和嵌套 pack
需要普通 pack。或者它们需要一个抽象 pack，从你自己的结构读取并写入你自己的结构
（[主机、语言、生成的代码](#hosts-languages-generated-code)）。

<a id="rules-for-header-fields-and-names"></a>
#### 头部字段与名称的规则

接收方必须能在不知道载荷时读取头部。因此，每个头部字段都有固定大小。

| 规则                                                                                                                                              | 违反规则时 AdHocAgent 做什么                                                                                                                                                                             |
|---------------------------------------------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 头部字段是单个、不可为空的基元类型：`bool`、`byte`、`sbyte`、`short`、`ushort`、`int`、`uint`、`long`、`ulong`、`float`、`double` | “The header field \`F\` (…) of \`Path\` has a type a header cannot carry. A header field is one primitive value: not nullable, not a string, not an array or a collection.” |
| 不允许 string、`Binary`、pack、数组、`Map` 或 `Set` 字段                                                                                            | 同上                                                                                                                                                                                         |
| 不允许 `[D]`、`[A]`、`[V]` 或 `[X]`                                                                                                                   | 同上                                                                                                                                                                                         |
| 不允许可为空字段（`int?`） | 同上。之后的一项检查“A header field cannot be nullable (`T?`). Make these fields non-nullable:”列出漏过第一项检查的每个可为空头部字段 |
| 允许 `[MinMax(min, max)]`，它让字段只占其范围所需的位数                                                                 | -                                                                                                                                                                                                        |
| 头部名称唯一。头部字段名称在项目的**所有**头部之间唯一，并且不同于它自己头部的名称               | 每处冲突一条警告，给出一个空闲的名称（`name_1`、`name_2`、……）。然后运行停止：“The names of headers and header fields above are taken. Rename them in the description - the names above are free - and run again.” |
| 在连接主体内部，`HeaderFor` 是唯一允许的类                                                                                   | “The class '...' (...) is declared inside the connection .... Inside a connection a class is a header only ...”（退出码 22） |
| 头部不是载荷                                                                                                                         | 如果分支指名它，运行停止：“...: ... is a header, not a pack: it cannot be sent by itself. Send a pack with a field of this type.” |

存在名称规则，是因为生成的连接在一个对象上提供其所有头部的字段。因此，两个都有 `timestamp` 字段的头部会冲突。头部名称
永远不会与载荷字段名称冲突，因为头部在 pack 之外。

```csharp
class Trace : HeaderFor<Order>
{
    uint?                session;   // ✗ 可为空
    string               route;     // ✗ 字符串
    [A] uint             seq;       // ✗ varint 特性
    [D(4)] byte[]        tag;       // ✗ 数组
}

class Trace : HeaderFor<Order>
{
    uint                 session;   // ✓ 32 位
    [MinMax(0, 31)] byte hop;       // ✓ 5 位
    bool                 urgent;    // ✓ 1 位
}

// 同一项目中有 ProjectScopeHeader { ulong timestamp; ... } 时：
class Audit : HeaderFor<Invoice> { ulong timestamp; }  // ✗ 警告建议改为 timestamp_1，然后运行停止
class Audit : HeaderFor<Invoice> { ulong audit_at;  }  // ✓ 没有其他头部使用的名称
```

与注入器一样，头部只携带其主体中声明的字段。它的基类列表和文档注释中的 `<see cref>` 引用改变它的目标集合。

<a id="modifying-a-header-modify"></a>
### 修改头部：`Modify<Header>`

**头部修改器**改变一个已有的头部，通常是来自导入项目的头部。你不必再写一遍这个头部。在所有连接主体之外，声明一个
实现 `Modify<Header>` 的类，它恰好带一个类型参数。修改器做三件事：

1. **添加字段。** AdHocAgent 把修改器声明的每个字段添加到头部。
2. **覆盖字段。** 如果修改器字段与某个头部字段同名，它替换该字段。替换的字段移动到头部末尾，这会改变头部的位布局。
3. **改变目标集合。** 修改器基类列表中 `_<...>` 里的 pack 或 Pack Set 成为头部的目标。`X<...>` 移除它们。

```csharp
class SessionHeader : HeaderFor<Point2d>
{
    int plain_id;
    int session;
}

class SessionHeaderModifier : Modify<SessionHeader>, _<Point3d>, X<Point2d>
{
    long routing_hash;     // 新增
    uint session;          // 替换 int session
}
// SessionHeader：目标集合 { Point3d }，字段 { plain_id, routing_hash, session (uint) }
```

把基类列表中的 pack 放在 `_<...>` 里。C# 要求基类在前，所以 `Modify<...>` 之后的 pack 必须放在这个包装里。一个来自
流式项目的实际例子：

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
// 目标集合：NamedStream, NamedStreamZstd, UniversalStreamPack, SmallNamedFile
// 字段：  timestamp_ns, routing_priority, sequence_num（修改器的）
```

AdHocAgent 在把头部绑定到 pack 之前，先把修改器合并进头部。因此，修改后的头部在头部所到的所有地方随行。修改器的字段
遵守与头部字段相同的规则。如果违反规则，消息相同，但它指名的是“header modifier field”。用于 pack、主机、连接和其他实体
的 `Modify<>`，见[复用描述](#reusing-descriptions)。

> [!WARNING]
> 只把单参数形式用作头部修改器。Meta 还声明了双参数的 `Modify<Target, Modifications>`。但 AdHocAgent 不会把类
> `Modify<SomeHeader, (PackA, PackB)>` 合并进 `SomeHeader`。它忽略第二个参数，也不把该类的字段添加到头部。与所有修改器
> 一样，这个类不在任何作用域（例如 `@MyProject`）之中，也从不发送。头部修改器为其所有目标改变头部。要添加 pack，把它们
> 放进修改器基类列表的 `_<...>` 里。
>
> ```csharp
> class AddPacks : Modify<SomeHeader, (PackA, PackB)> { long hop; }    // ✗ 不会合并：SomeHeader 既得不到 hop 也得不到这些 pack
> class AddPacks : Modify<SomeHeader>, _<(PackA, PackB)> { long hop; } // ✓ 把 hop 和这两个 pack 加到 SomeHeader
> ```

<a id="related-composition-and-headers"></a>
### 相关：组合与头部

- [Packs](#packs)：嵌套 pack、空 pack、指令在生成的文档中是什么样子。
- [值如何变成字节](#how-values-become-bytes)：生成器如何在线上对字段分组。
- [Pack Set](#pack-sets)：`FieldsInjectInto<>`、`HeaderFor<>` 和 `_<>` 接受的所有表达式。
- [连接](#connections)和 [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)：头部访问器和钩子所在的位置。
- [复用描述](#reusing-descriptions)：`Modify<>` 以及如何适配复用的 pack。

---

<a id="pack-sets"></a>
## Pack Set

*模型：项目 → 主机 → 连接 → Actor → 状态 → 分支 → **pack** → 字段。Pack Set 为以上各层选择 pack。*

**Pack Set** 是一个指名一组 pack 的表达式。当一条规则作用于“这些 pack”时，你给它一个 Pack Set。Pack Set 选择：

- 分支发送的 pack，
- RPC 调用接收和返回的 pack，
- 头部或注入器针对的 pack，
- 主机配置的 pack，
- 保证送达规则记入日志的 pack。

所有这些消费方接受同一种表达式语言，由同一个解析器解析：

| 消费方                                                | 描述位置                                                                       |
|------------------------------------------------------|-------------------------------------------------------------------------------|
| 状态上分支的 `PACKS`                                  | [Actor、状态、分支](#actors-states-branches)                                  |
| RPC 方法的参数与回复                                  | [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)          |
| `HeaderFor<PackSet>`、`FieldsInjectInto<PackSet>`     | [由 pack 构建 pack](#building-packs-from-packs)                                |
| `Resumable<HOST, PACKS>`、`[UDP<EXCLUDE_PACKS_SET>]`  | [会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)                      |
| 主机配置分组                                          | [主机、语言、生成的代码](#hosts-languages-generated-code)                     |

AdHocAgent 在读取描述时解析 Pack Set。Pack Set 在生成的代码中不留下任何东西。留下的只是每个消费方得到的 pack 列表。

![图示：AdHocAgent 如何求值一个 Pack Set 表达式。它从左到右处理 _<(ReportTraffic, CriticalAlerts<@Server>, X<ActiveOnly<@Order>>)> 的元素。前两个元素向工作集添加 pack，X<> 只移除在它之前到来的内容。对一个过滤器模板调用的放大图显示后续步骤。首先，参数经过模板的基类列表（元组先合并：并集）。然后它按这个顺序经过过滤阶段：KeepName、KeepDoc、SkipName、SkipDoc。pack 的完整路径进入名称阶段。统一的文档池（注释行和 pack 表标签）进入文档阶段。通过的 pack 回到外层集合。同一类的模式以 OR 组合，不同类以 AND 组合。模式是区分大小写、不加锚点的 .NET 正则。插图展示一个过滤器模板在另一个模板内部（交集）：OnlyOrders<ActiveOnly<@Shop>>，从内向外读。](docs/img/dev-09-packset-evaluation.zh-CN.svg)

<a id="the-parts-of-a-pack-set-expression"></a>
### Pack Set 表达式的组成部分

本章的示例使用这个项目：

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface Shop
    {
        /// 📈 服务器性能指标。
        class CpuStats { float load; }

        /// ⛔ 旧版载荷。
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
            /// 🔒 用户凭据。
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

Pack Set 表达式由以下部分构成：

| 部分                   | 写法                  | 贡献                                                                     |
|------------------------|-----------------------|-------------------------------------------------------------------------|
| 一个 pack              | `Order`               | 该 pack                                                                 |
| 一个递归 pack 作用域    | `@Order`              | 嵌套在 `Order` 内的每个 pack，任意深度，但不含 `Order`                     |
| 一个主机作用域          | `Server`, `@Server`   | 直接声明在主机内的 pack；带 `@` 时，主机内的每个 pack                       |
| 一个项目作用域          | `Shop`, `@Shop`       | 主机之外的 pack；带 `@` 时，项目的每个 pack                                |
| 一个 Named Pack Set    | `Reports`, `@Reports` | 它的 pack；带 `@` 时，嵌套在它的 pack 内的 pack                             |
| 一个就地集合            | `_<...>`              | 内部表达式所贡献的内容                                                    |
| 一个排除项              | `X<...>`              | 移除内部表达式所贡献的内容                                                |
| 一个过滤器模板          | `ActiveOnly<@Shop>`   | 其参数中通过其过滤器的 pack                                               |
| 一个元组                | `(A, B, X<C>)`        | 它的各个元素，从左到右                                                    |

Meta 声明 `_<TYPES>` 和 `X<TYPES>`，各带一个类型参数。C# 没有可变参数泛型，所以你把多个类型放进一个元组：
`_<(A, B, C)>`。单个类型不需要括号：`_<A>`。同一个 `_<>` 包装器也用于组合 pack 的字段（见
[由 pack 构建 pack](#building-packs-from-packs)）和为端点分组（见 [Trims](#trims)）。它的含义取决于它的位置。

Pack Set 只选择数据 pack。所有作用域都跳过这些实体：枚举、常量集、typedef、头部、字段注入器，以及 `DateTimeDef`、
`TimeSpanDef` 和 `Duration` 定义。如果分支的 `PACKS` 直接指名这样的实体，运行停止（见
[Actor、状态、分支](#actors-states-branches)）。

<a id="in-place-pack-sets-_-tuples-and-x"></a>
### 就地 Pack Set：`_<>`、元组与 `X<>`

`_<...>` 就地构造一个集合，`X<...>` 从中移除 pack：

```csharp
interface OrderTraffic : _<(Order, @Order, X<Order.Cancel>)> { }    // Order, Order.Line
```

`Order` 添加该 pack。`@Order` 添加嵌套在它内部的 pack。`X<Order.Cancel>` 移除其中一个。

**元素从左到右生效。** AdHocAgent 从左到右遍历接口的基类列表。在每个基类内部，它按你书写的顺序，从左到右遍历每个元组
的元素。`X<...>` 只移除在它之前添加的内容。在 `_<(X<Order.Cancel>, @Order)>` 中，排除项在最前面，什么也不移除。然后
`@Order` 添加 `Order.Cancel`。把排除项放在最后。

```csharp
interface LinesWrong : _<(X<Order.Cancel>, @Order)> { }   // ✗ Order.Line, Order.Cancel
interface LinesRight : _<(@Order, X<Order.Cancel>)> { }   // ✓ Order.Line
```

**`X<Pack>` 只移除那个 pack。** 嵌套在它内部的 pack 保留。要移除嵌套的 pack，写 `X<@Pack>`。要移除该 pack 及其嵌套的
pack，两者都写：`X<(Order, @Order)>`。

```csharp
interface NoOrder  : _<(Shop, X<Order>)> { }             // CpuStats, V1Payload, Order.Line, Order.Cancel
interface NoOrders : _<(Shop, X<(Order, @Order)>)> { }   // CpuStats, V1Payload
```

<a id="named-pack-sets"></a>
### Named Pack Set

**Named Pack Set** 是一个嵌套接口，它的**第一个**基接口是 `_<...>`。这样，在所有接受 Pack Set 的地方，它的名称就代表
这个集合。后面可以跟更多基接口，其中可以有 `X<...>`。它们像元组元素一样从左到右生效。

```csharp
interface Reports    : _<@Server.Report> { }               // Server.Report.Subscribe, Server.Report.Unsubscribe
interface Everything : _<@Shop>, X<V1Payload> { }          // Shop 中除 V1Payload 外的所有 pack
interface Readable   : _<(Everything, X<Server.Credentials>)> { }
```

一个项目可以只定义一次其各条链路的 pack，并从第一个集合构造第二个集合：

```csharp
interface Everything : _<(Tick, Flags, Nop, Note, Bulk, Order, Telemetry, Blob, Frame, FrameZstd, Thumb, Capture, Attachment, Album, Archive, Vault)> { }

interface Guaranteed : _<(Everything, X<Telemetry>)> { }
```

**规则**

- 可以在项目的任何位置声明 Named Pack Set，包括在使用它的连接内部。
- 一个集合可以指名文件中在它之后声明的另一个集合：AdHocAgent 先构建那个集合。如果两个集合互相指名，运行不会停止：
  AdHocAgent 在第二遍中解析这个环。
- 第一个基接口是 `X<...>` 的接口不是 Pack Set。以 `_<...>` 开头。`interface Current : X<V1Payload>, _<@Shop> { }`
  不是集合，而 `interface Current : _<@Shop>, X<V1Payload> { }` 是集合。
- 元素为 `IfSendingFrom<...>` 端点的 `_<...>` 是 Endpoint Set，不是 Pack Set（见 [Trims](#trims)）。
- 如果元素不是 pack、Pack Set、主机或项目，运行停止：
  “... (...) is used as a Pack Set, and it is neither a pack, a Pack Set, a host nor a project.”

Named Pack Set 上方的文档注释读取引用的方式与 pack 的文档注释相同。`<see cref="Sensor.Minus"/>+` 把一个 pack 加入集合，
`<see cref="Sensor.Minus"/>-` 移除一个 pack。不带标记的引用是文档。但也要在基类列表里列出这些 pack，因为读者会在那里找它们。

<a id="project-host-and-pack-scopes-and-"></a>
### 项目、主机和 pack 作用域，以及 `@`

**作用域**是一个项目、一个主机或一个 pack，你把它用作其内部 pack 的集合。不带 `@` 时，作用域是浅层的。带前缀 `@` 时，
它是递归的。在 pack 上，`@` 取内容，不取容器。

| 表达式      | 在 `Shop` 中选中                                                                             |
|------------|-----------------------------------------------------------------------------------------------|
| `Order`    | `Order`                                                                                       |
| `@Order`   | `Order.Line`, `Order.Cancel`                                                                  |
| `Server`   | `Server.Credentials`, `Server.Report`                                                         |
| `@Server`  | `Server.Credentials`, `Server.Report`, `Server.Report.Subscribe`, `Server.Report.Unsubscribe` |
| `Shop`     | `CpuStats`, `V1Payload`, `Order`, `Order.Line`, `Order.Cancel`                                |
| `@Shop`    | 全部九个 pack                                                                                  |

确切规则：

- **pack** 不带 `@`：该 pack 本身。带 `@`：嵌套在它内部的所有 pack，任意深度，但不含该 pack。两者都要时，写
  `(Order, @Order)`。
- **主机** 不带 `@`：直接声明在主机内的 pack。带 `@`：主机内部的所有 pack，任意深度。
- **项目** 不带 `@`：项目中不在主机内部的所有 pack，**任意**嵌套深度（包括 `Order.Line`）。带 `@`：项目的所有 pack，
  也包括主机内部的 pack。项目作用域只包含项目自己的 pack：被导入的项目是另一个作用域。
- **Named Pack Set** 不带 `@`：它的 pack。带 `@`：嵌套在它每个 pack 内部的 pack，但不含这些 pack 本身。这适用于 Pack Set、
  头部、注入器或主机配置。例如，对于 `interface Orders : _<Order> { }`，`Orders` 是 `Order`，`@Orders` 是 `Order.Line`、
  `Order.Cancel`。在分支的 `PACKS` 中，Named Pack Set 上的 `@` 有不同的含义：它的 pack 进入分支的过滤器参数。见
  [Actor、状态、分支](#actors-states-branches)。

![左侧是项目 Shop 的树。它有顶层 pack CpuStats 和 V1Payload，以及嵌套 Line 和 Cancel 的 pack Order。它还有主机 Server，持有 Credentials 和 Report（嵌套 Subscribe 和 Unsubscribe），以及一个空主机 Client。右侧是一张选择矩阵，列为 Order、@Order、Server、@Server、Shop 和 @Shop，每个 pack 一行。它标出每个作用域选择哪些 pack。@Order 把 Order 本身标为排除。Shop 不标记任何 Server 的 pack。@Shop 标记全部九个 pack。](docs/img/dev-09-packset-scopes.zh-CN.svg)

**`@` 怎么写。** `@` 是 C# 的逐字标识符前缀。C# 忽略它，所以 `@Shop` 按 `Shop` 编译。AdHocAgent 读取源文本：如果表达式
的第一个 token 以 `@` 开头，该表达式是递归的。在点分名称上，把前缀放在第一段之前。它作用于整个引用：`@Server.Report` 是
`Server.Report` 的递归作用域。

**什么不是作用域。** 连接不是作用域。如果 Named Pack Set、头部或注入器包含 `@Link`，运行停止，并给出
“... (...) is used as a Pack Set, and it is neither a pack, a Pack Set, a host nor a project.”。在分支的 `PACKS` 中，运行停止，
并给出“A branch of ... names ... (...) among its packs, and it is neither a pack, a Pack Set, a host nor a project.”。`Project`
和 `Host` 也不是关键字。在 `using org.unirail.Meta;` 之下，名称 `Host` 解析到 Meta 的 `Host` 接口。这个接口不是实体，所以
会以同样的方式失败。使用你自己的项目和主机的名称。

> [!IMPORTANT]
> 不带 `@` 的项目排除声明在主机内部的所有 pack。使用 `[_____lr_____<Shop>]` 时，连接携带 `CpuStats`、`V1Payload` 和各个
> `Order` pack，但不携带 `Server.Credentials` 或各个 report pack。如果主机的 pack 必须在集合中，写 `@Shop`。在分支中，
> 不带 `@` 的项目或主机可能自己没有 pack，但在嵌套的作用域中有 pack。这时 AdHocAgent 发出警告。

<a id="filtering-a-set-by-name-and-by-documentation"></a>
### 按名称和按文档过滤集合

四个 Meta 特性用正则表达式让集合变小：

| 特性                | 效果                             | 匹配对象          |
|---------------------|---------------------------------|----------------------|
| `[KeepName(regex)]` | 只保留匹配的 pack                | pack 的完整路径      |
| `[SkipName(regex)]` | 移除匹配的 pack                  | pack 的完整路径      |
| `[KeepDoc(regex)]`  | 只保留匹配的 pack                | pack 的文档池        |
| `[SkipDoc(regex)]`  | 移除匹配的 pack                  | pack 的文档池        |

你把它们放在 Named Pack Set 或过滤器模板（见下文）上。每个特性都可以放多次：

- 在 **Named Pack Set** 上，它们过滤该集合通过 `_<...>` 和 `X<...>` 收集到的所有 pack，也包括它直接列出的 pack。
- 在**过滤器模板**上，它们过滤其参数和基类列表给出的所有 pack。

分支特性以构造函数参数的形式接受同样的四个过滤器。但在那里，它们只作用于 `@` 作用域的 pack。见
[Actor、状态、分支](#actors-states-branches)。

**多个过滤器如何组合。** 同一类的模式以 OR 连接：有两个 `[KeepDoc]` 特性时，pack 匹配其中一个就保留。四类过滤器依次
应用，所以不同类以 AND 组合。当下列所有条件都成立时，pack 保留：

- 没有 `[KeepName]`，或 pack 匹配其中之一，**且**
- 没有 `[KeepDoc]`，或 pack 匹配其中之一，**且**
- pack 不匹配任何 `[SkipName]`，**且**
- pack 不匹配任何 `[SkipDoc]`。

如果同时有 `[KeepName]` 和 `[KeepDoc]`，pack 必须每类各匹配一个。AdHocAgent 按这个顺序运行各阶段：KeepName、KeepDoc、
SkipName、SkipDoc。每个阶段只移除 pack，所以结果与顺序无关。

**模式如何匹配。** 模式是 .NET 正则表达式。AdHocAgent 编译它时不带 `IgnoreCase`，也不带其他匹配选项。因此：

- 模式区分大小写，
- 其中的空格是字面空格，
- 它在文本的任何位置匹配，除非你用 `^` 或 `$` 加锚。

AdHocAgent 以同样的方式编译分支特性的过滤器参数。大小写、空格、加锚以及下面的前三条陷阱对它们同样适用。

<a id="the-name-a-filter-sees-the-full-path"></a>
#### 过滤器看到的名称：完整路径

`KeepName` 和 `SkipName` 匹配 pack 的**完整路径**：根项目之下各层包含它的实体的名称，以点连接。完整路径既不包含命名
空间，也不包含根项目的名称。在 `Shop` 中，完整路径是 `CpuStats`、`Order.Line`、`Server.Report.Subscribe` 等等。被导入
项目中的 pack，其完整路径以那个项目的名称开头。因此，`^com\.` 这样的模式永远匹配不到。

匹配不加锚，所以一个裸名称也会匹配更长的名称。给模式加锚。位于根项目顶层的 pack，名称前面没有点：

| 模式                             | 匹配                                                   | 不匹配                                              |
|----------------------------------|--------------------------------------------------------|-----------------------------------------------------|
| `"Line"`                         | `Order.Line`, `Order.LineV2`, `Order.Outline`          | -（范围太宽） |
| `"\.Line$"`                      | `Order.Line`                                           | `Order.LineV2`, `Order.Outline`，顶层的 `Line`       |
| `"(^\|\.)Line$"`                 | `Order.Line`，顶层的 `Line`                            | `Order.LineV2`, `Order.Outline`                     |
| `"\.Subscribe$\|\.Unsubscribe$"` | `Server.Report.Subscribe`, `Server.Report.Unsubscribe` | `Server.Subscriber`, `Server.Unsubscribed`          |

用名称过滤器从并排声明的多代协议中选出一代，例如 `V1` 容器下的所有 pack。[多路复用](#multiplexing)展示了
各代的常见形态。

```csharp
[KeepName(@"(^|\.)V1\.")]                     // 任何名为 V1 的容器内的 pack，包括顶层
interface Generation1<SCOPE> { }

[SkipName(@"(^|\.)Draft$")]                   // 丢弃名为 Draft 的 pack
interface NoDrafts<SCOPE> { }

[KeepName(@"\.Subscribe$|\.Unsubscribe$")]    // Server.Report.Subscribe, Server.Report.Unsubscribe
interface SubsUnsubs<SCOPE> { }
```

<a id="the-doc-pool-comments-and-tags"></a>
#### 文档池：注释与标签

`KeepDoc` 和 `SkipDoc` 匹配 pack 的**统一文档池**。它是一段文本，由两部分组成：

1. 直接位于 pack 类上方的注释行：`///` 文档和普通的 `//` 行。`<see cref>` 指令行不在文档池中。`/* ... */` 块注释也不在
   文档池中。
2. pack 的**标签**：pack 表中该 pack 那一行数字之后的文本（见[编号表](#numbers-tables)）。**所有**已加载项目的
   pack 表都算数。因此，搜索也包括你在自己的表中为导入的 pack 写的标签。

AdHocAgent 不区分这两个来源。pack 表中一行如 `<see cref='CpuStats'/>ÿ   0 📈 metrics` 把 `📈 metrics` 加入 `CpuStats`
的文档池。一行 `/// 📈 metrics` 注释的效果完全相同。标签可以是 emoji 或关键字。分支按标签选择 pack 的方式与按注释相同。

```csharp
[KeepDoc(@"📈")]
interface MetricsOnly<SCOPE> { }      // 从 @Shop 中：CpuStats

[SkipDoc(@"⛔|🙈")]
interface NoLegacy<SCOPE> { }         // 从 @Shop 中：除 V1Payload 外的所有 pack

[KeepDoc(@"📈")]
[SkipDoc(@"⛔")]
interface ActiveMetrics<SCOPE> { }    // 从 @Shop 中：CpuStats
```

一个更大的描述只按标签路由：

- pack 在 pack 表中携带方向标签，例如 `🖥️👉` 或 `🖥️👈`。
- 一个 Named Pack Set `[KeepDoc(@"🖥️👉|🖥️👈")] interface ... : _<@SomeHost>, X<...> { }` 收集两个方向。
- 每个分支保留一个标签。

**正则模式的陷阱**

- **短词会在更长的词内部匹配**，在文档池的任何位置。
  - ✗ `[KeepDoc("base")]` 也会保留文档为 `/// Reads the database` 的 pack。
  - ✓ `[KeepDoc(@"\bbase\b")]` 只匹配这个词。不会出现在正文中的标签更好。
- **空格是字面量。** `"common | 🔑"` 的备选项是 `common␠` 和 `␠🔑`。
  - ✗ `[KeepDoc("common | 🔑")]` 漏掉文档池 `Shared settings, common`（`common` 之后什么也没有）和文档池 `🔑 session key`
    （`🔑` 之前什么也没有）。
  - ✓ `[KeepDoc("common|🔑")]`。
- **emoji 可能带有一个不可见的变体选择符**（U+FE0F），例如 `👁️`、`🛡️`、`🖥️`。模式必须恰好包含文本中的
  码位。
  - ✗ 输入为 🖥 再接 👉、不带 U+FE0F 的模式匹配不到标签 `🖥️👉`。
  - ✓ 把 emoji 从注释或标签中复制进模式，或者两种形式都接受：`[KeepDoc(@"🖥\uFE0F?👉")]`。
- **大小写有区别。**
  - ✗ `[KeepName("report")]` 匹配不到 `Server.Report`。
  - ✓ `[KeepName("Report")]`，或在模式内关闭大小写区分：`[KeepName("(?i)report")]`。
- 空模式使运行停止（“[KeepName] has an empty or null regex pattern.”）。无效模式（例如 `"("`）也使运行停止（“... contains
  an invalid regex: ...”）。AdHocAgent 在声明处报告这两种错误。

<a id="filter-templates-f"></a>
### 过滤器模板：`F<SCOPE>`

**过滤器模板**是恰好带一个类型参数的泛型嵌套接口。它定义*如何*过滤。使用它的地方以类型实参给出*过滤什么*：

```csharp
[SkipDoc(@"⛔|Deprecated")]
interface ActiveOnly<SCOPE> { }

[KeepName(@"(^|\.)Order\.")]
interface OnlyOrders<SCOPE> { }

// interface Link : Connects<Server, Client> 的状态，写来替代 Start
[l____________<ActiveOnly<@Shop>>]         // 服务器可以发送项目的每个活跃 pack
struct ActiveState { }
```

`ActiveOnly<@Shop>` 对 `@Shop` 求值，并保留通过模板过滤器的 pack。参数可以是任何 Pack Set 表达式，也可以是元组。
分支语法见 [Actor、状态、分支](#actors-states-branches)。

AdHoc 自己的协议在使用过滤器模板的连接内部声明它。这个模板选出文档中带有某个标签的 pack：

```csharp
interface SaveLayout : Connects<Agent, LayoutFile>
{
    [KeepDoc("🔠")] interface LayoutFilter<SCOPE> { }

    [_____lr_____<LayoutFilter<@AdHocProtocol>>]
    struct Start { }
}
```

面向这条连接的 pack 在它们的文档注释中带有一行 `///🔠`。

**带基类列表的模板。** 模板可以有自己的基类列表。在其中，`SCOPE` 代表参数：

```csharp
interface WithoutLegacy<SCOPE> : _<SCOPE>, X<V1Payload> { }     // 参数，减去 V1Payload
```

AdHocAgent 遍历基类列表，并用参数替换 `SCOPE`。然后，如果模板有过滤器，它应用这些过滤器。带基类列表的模板必须包含
`_<SCOPE>`。否则参数永远不会进入集合。不带基类列表的模板只对它的参数求值。

```csharp
interface Broken<SCOPE>        : X<V1Payload> { }             // ✗ 没有 _<SCOPE>：参数永远进不来
interface WithoutLegacy<SCOPE> : _<SCOPE>, X<V1Payload> { }   // ✓ WithoutLegacy<@Shop>:Shop 中除 V1Payload 外的每个 pack
```

**规则**

| 规则                                                                                   | 违反规则时 AdHocAgent 做什么                                                                                                                                                                                                                                                                                                                 |
|----------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 每个泛型嵌套接口都是过滤器模板，并且恰好有一个类型参数                                        | “Filter template '...' (...) declares K generic parameters, but a filter template must have exactly ONE generic parameter – the scope placeholder.”要给出多个作用域，在使用处用元组。 |
| 模板总是带着参数使用                                                                     | 裸写的 `ActiveOnly` 本身就是 C# 错误（CS0305），而 AdHocAgent 遇到编译错误就停止：“The description does not compile as C#: ... error CS0305: Using the generic type '...' requires 1 type arguments”。AdHocAgent 对同一错误也有自己的检查。它报告“Filter template '...' cannot be used without a scope argument.” |
| 模板不是实体                                                                            | 它从不出现在编号表或生成的代码中                                                                                                                                                                                                                                                                               |

**模板还是 Named Pack Set。** 当同一个过滤器作用于不同的作用域时，用过滤器模板。当一个过滤后的子集本身是一个概念时，
用 Named Pack Set：它把过滤器和作用域绑定在一起。特性写在接口上，它们过滤它的 `_<...>` 和 `X<...>` 收集到的内容：

```csharp
[KeepName(@"\.Report\.")]
interface ReportTraffic : _<@Shop>, X<Server.Report.Unsubscribe> { }    // Server.Report.Subscribe

// interface Link : Connects<Server, Client> 的状态，写来替代 Start
[l____________<ReportTraffic>]
struct Reporting { }
```

过滤器的第三个位置是分支特性的构造函数参数。见 [Actor、状态、分支](#actors-states-branches)。

<a id="combining-sets-union-intersection-difference"></a>
### 组合集合：并集、交集、差集

过滤器、作用域和集合都是 C# 接口，所以你可以组合它们。

**并集。** 当你把一个元组传给模板时，AdHocAgent 先合并这个元组，再过滤它：

```csharp
[KeepDoc(@"👁️Public")]
interface PublicView<SCOPE> { }

interface PublicFeed : _<PublicView<(@Order, @Server.Report)>> { }
```

**交集。** 当一个过滤后的集合是另一个模板的参数时，集合一步步变小。从内向外读：

```csharp
interface ActiveOrders : _<OnlyOrders<ActiveOnly<@Shop>>> { }
// 1. Shop 的每个 pack,2. 去掉 ⛔ / Deprecated,3. 只留 Order 内部的 pack
```

用两个角色模板时，`PublicView<AdminView<@Shop>>` 只保留通过这两个模板的 pack。

**差集。** 包住模板的 `X<...>` 移除通过该模板的 pack。

你可以在一个表达式里组合这三者，还可以加上 Named Pack Set 和普通 pack：

```csharp
[KeepDoc(@"🚨")]
interface CriticalAlerts<SCOPE> { }

interface AdminDashboard : _<(ReportTraffic,                  // 一个 Named Pack Set
                              CriticalAlerts<@Server>,        // 加上 Server 主机的每个 🚨 pack
                              X<ActiveOnly<@Order>>)> { }     // 减去嵌套在 Order 中的活跃 pack
```

顺序仍然重要：`X<...>` 移除的是前两个元素添加的内容。

<details>
<summary>示例：每个角色一个集合</summary>

在 pack 的注释或标签中用 `👁️Public` 或 `🛡️Admin` 标记它们。这样每个客户端主机的连接恰好
得到自己的视图：

```csharp
// PublicView 如上声明
[KeepDoc(@"🛡️Admin")]
interface AdminView<SCOPE> { }

/// <see cref = 'InTS'/>
struct GuestApp : Host { }

/// <see cref = 'InTS'/>
struct AdminApp : Host { }

interface GuestLink : Connects<Server, GuestApp>
{
    [l____________<PublicView<@Shop>>]                          // 仅 Public pack
    struct Start { }
}

interface AdminLink : Connects<Server, AdminApp>
{
    [l____________<(PublicView<@Shop>, AdminView<@Shop>)>]      // 并集：Public 或 Admin
    struct Start { }
}
```

</details>

<a id="rules-for-pack-sets-at-a-glance"></a>
### Pack Set 规则一览

| 情况                                                                            | 结果                                                                                                                              |
|---------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------|
| 不是 pack、Pack Set、主机或项目的元素（连接、裸 `Host`）                         | “... (...) is used as a Pack Set, and it is neither a pack, a Pack Set, a host nor a project.”。在分支的 `PACKS` 中：“A branch of ... names ... (...) among its packs, and it is neither a pack, a Pack Set, a host nor a project.” |
| 有笔误的名称                                                                    | C# 编译错误，AdHocAgent 在读取描述之前报告它                                                                                      |
| 带有多个类型参数的泛型嵌套接口                                                  | “Filter template '...' (...) declares K generic parameters ...”                                                                   |
| 不带参数使用过滤器模板                                                          | C# 错误 CS0305，AdHocAgent 在读取描述之前报告它                                                                                   |
| 空的或无效的过滤模式                                                            | 在声明处使运行停止                                                                                                                |
| 第一个基接口不是 `_<...>` 的接口                                                | 不是 Named Pack Set                                                                                                               |
| 由端点组成的 `_<...>`                                                           | 一个 Endpoint Set，见 [Trims](#trims)                                                                                            |
| 互相指名的 Pack Set                                                             | 在第二遍解析中解决                                                                                                                  |
| `X<...>` 位于添加该 pack 的元素之前                                             | 不移除任何东西                                                                                                                    |

<a id="related-pack-sets"></a>
### 相关：Pack Set

- [Actor、状态、分支](#actors-states-branches)：分支的 `PACKS`、分支过滤器参数、分支中 Named Pack Set 上的 `@`。
- [由 pack 构建 pack](#building-packs-from-packs)：以 Pack Set 为目标的头部和注入器。
- [主机、语言、生成的代码](#hosts-languages-generated-code)：主机配置中，主机名称作为其 pack 的集合。
- [编号表](#numbers-tables)：标签所在的位置。

---

<a id="hosts-languages-generated-code"></a>
## 主机、语言、生成的代码

*模型：项目 → **主机** → 连接 → Actor → 状态 → 分支 → pack → 字段。流程：描述 → AdHocAgent → 生成器 → **按主机和语言生成代码** → 部署 → 运行时*

**主机**是通信的端点：一个发送和接收 pack 的程序。生成器按主机逐个生成代码。每个主机都得到自己的代码，以你为它指定的每种语言生成。对主机的每个 pack，你决定由哪部分代码持有数据：生成的代码，或你自己的结构。

本章介绍：

- 如何声明主机，
- 如何选择主机的语言，
- 如何在生成的对象与你自己的结构之间选择（对所有 pack、对一个 pack、对一个字段），
- 生成器为主机给你什么。

<a id="declaring-a-host"></a>
### 声明主机

主机是一个实现标记接口 `org.unirail.Meta.Host` 的 C# `struct`。把它**直接**声明在项目接口中。把语言标记放进它的文档注释：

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

        /// <summary>订单服务。</summary>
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

在这个例子中，生成器以 C# 和 Java 生成 `Server`，以 TypeScript 生成 `Client`。AdHocAgent 写出的项目模板也这样使用不同的语言，见[快速入门](GETTING_STARTED.zh-CN.md)。

声明在主机体内的 pack（例如 `Server.Receipt`）与其他任何 [pack](#packs) 一样。嵌套不限制哪些主机发送或接收它：任何连接都可以携带 `Server.Receipt`。但嵌套有两个作用：

- 主机的名字在 pack 的路径中。
- 该 pack 在主机的 Pack Set 中，见[主机作为命名的 Pack Set](#a-host-as-a-named-pack-set)。上面的分支 `[____________r<Server>]` 使用这个 Pack Set。

你也可以在主机体内声明常量集或枚举。这是把它放进该主机生成代码的一种方式。见[常量与枚举](#constants-and-enums)。

主机是一种程序*类型*，而不是一个进程：任意多个运行中的程序都可以是同一主机的实例。每个主机还有一个在它自己的项目中的编号，即它的 `uid`。项目的[编号表](#numbers-tables)保存这个编号。

解析器检查以下情况：

| 情况                                                                          | 结果                                                                                       |
|:------------------------------------------------------------------------------|:-------------------------------------------------------------------------------------------|
| `struct X : Host` 直接位于项目接口中                                          | 一个主机                                                                                   |
| `struct X : Host` 位于任何其他位置（pack、主机、嵌套接口之内）                | 错误：“The struct ... implements interfaces, so it is not a constants set, and it is not a host either. A host is declared directly in the project”        |
| `interface X : Host`                                                          | 不是主机。AdHocAgent 忽略它，不显示消息。主机一律声明为 `struct`                            |
| 完全没有语言标记的主机                                                        | 错误（退出码 45）：“The host ... (...) names no language to generate it in.”                 |
| 导入后出现两个同名主机                                                        | 错误，见[复用描述](#reusing-descriptions)                                                   |

```csharp
public interface Shop
{
    class Order
    {
        struct Node : Host { }        // ✗ 位于 pack 之内：错误
    }

    /// <see cref="InCS"/>
    interface Worker : Host { }       // ✗ 接口：不显示消息，不算主机，不为它生成代码

    struct Client : Host { }          // ✗ 没有语言标记：错误（退出码 45）

    /// <see cref="InCS"/>
    struct Server : Host { }          // ✓ struct，直接位于项目中，带标记
}
```

[常量与枚举](#constants-and-enums)说明主机携带哪些枚举和常量集。主机的语言配置点名的 pack 也计入其中。[描述文件](#the-description-file)说明 AdHocAgent 如何确定描述中每个 `struct` 的种类。

<a id="language-markers"></a>
### 语言标记

**语言标记**是对 `Meta.cs` 中某个语言接口的 `<see cref="..."/>` 引用。你把它写在主机的文档注释里。一个标记做两件事：

- 为该主机开启这种语言。
- 设置一个[实现修饰符](#implementation-modifiers-who-holds-the-data)，例如上面 `InJAVA` 后面的 `--`。

**没有标记，就没有代码**：主机只以它的注释点名的语言得到代码。

| 标记      | 语言       | 标记      | 语言       |
|:----------|:-----------|:----------|:-----------|
| `InCPP`   | C++        | `InTS`    | TypeScript |
| `InRS`    | Rust       | `InSwift` | Swift      |
| `InCS`    | C#         | `InC`     | C          |
| `InJAVA`  | Java       | `InDart`  | Dart       |
| `InGO`    | Go         | `InPy`    | Python     |

生成器以所有这些语言生成代码。各语言之间只有 UDP 传输层不同：

- TypeScript 运行时没有 UDP 传输层。
- Dart 运行时只在 `dart:io` 上有 UDP 传输层，Web 构建中没有。

见[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)。

一个主机可以点名多种语言。每行写一个标记：

```csharp
///<see cref = 'InTS'/>   将以 TypeScript 实现
///<see cref = 'InCS'/>   将以 C# 实现
///<see cref = 'InJAVA'/> 将以 JAVA 实现
///<see cref = 'InCPP'/>  将以 C++ 实现
///<see cref = 'InRS'/>   将以 RUST 实现
///<see cref = 'InGO'/>   将以 GO 实现
///<see cref = 'InSwift'/> 将以 Swift 实现
///<see cref = 'InC'/>    将以 C 实现
///<see cref = 'InDart'/> 将以 Dart 实现
///<see cref = 'InPy'/>   将以 Python 实现
struct FreeClient : Host{ }
```

`Meta.cs` 还声明了一个接口 `All`。它**不是**语言标记。在主机注释中，AdHocAgent 把它当作普通引用来读：带警告地忽略它，或者拒绝它。逐一显式点名每种语言。

可以用两种注释形式：`///` 行和 `/** ... */` 块。含有语言标记的文档注释块是**配置，不是文档**。AdHocAgent 不把这个块复制进生成代码的注释。块中的文字也一样。连续的 `///` 行算一个块。因此，直接写在 `/// <see cref="InCS"/>` 行上方的 `/// <summary>` 行，AdHocAgent 也会去掉：

```csharp
/// <summary>订单服务。</summary>    ✗ 与下方标记同属一个块：这段文字永远不会进入生成的代码
/// <see cref="InCS"/>
struct Server : Host { }

/// <summary>订单服务。</summary>    ✓ 独立的块：成为生成代码的文档注释
/** <see cref="InCS"/> */
struct Server : Host { }
```

把主机的描述放在它自己的 `/// <summary>` 块里。把配置放在 `/** ... */` 块里。上面的 `Shop.Server` 这样做，AdHoc 自己的协议也这样做：

<details>
<summary>示例：AdHoc 协议的 Server 主机</summary>

```csharp
/// <summary>
/// 定义 Server 主机。它负责接收协议描述、
/// 生成源代码，并回送结果或任何错误。
/// Communication 连接的分支声明 Server 发送哪些 pack，以及在哪个状态下发送。
/// Server 接收 Agent 可以发送的 pack。嵌套在此主机内的 pack 就是它发送的 pack。
/// </summary>
/**
<see cref = 'InJAVA'/> `Server` 主机的以下 pack 在 JAVA 中完全实现并生成。
<see cref = 'Result'/>
<see cref = 'Progress'/>
<see cref = 'Agent.Login'/>
<see cref = 'Agent.Version'/>
<see cref = 'Server.Invitation'/>
<see cref = 'Server.InvitationUpdate'/>
<see cref = 'Agent.Project.Connection.Actor.State.Branch'/>
<see cref = 'InJAVA'/>-- 其余 pack 在 JAVA 中以抽象（无实现）方式生成。
*/
struct Server : Host{
    // ... Server 主机的各个 pack
}
```

</details>

AdHocAgent 忽略标记后面的自由文本，例如上面的句子。

> [!NOTE]
> 以 TypeScript 生成的主机不能位于 `[UDP]` 连接上：TypeScript 运行时没有 UDP 传输层。见[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)。

<a id="implementation-modifiers-who-holds-the-data"></a>
### 实现修饰符：谁持有数据

**实现修饰符**是紧跟在标记之后的一到两个字符。第一个字符决定由哪部分代码持有 pack 的数据。第二个字符决定生成器是否生成相等性与哈希方法。

| 修饰符 | 示例                     | 实现                                    | 相等性与哈希 |
|:------:|:-------------------------|:----------------------------------------|:-------------|
|  `++`  | `<see cref='InCS'/>++`   | 具体：生成的 pack 持有数据              | 生成         |
|  `+-`  | `<see cref='InCS'/>+-`   | 具体：生成的 pack 持有数据              | 不生成       |
|  `-+`  | `<see cref='InCS'/>-+`   | 抽象：你的代码持有数据                  | 生成         |
|  `--`  | `<see cref='InCS'/>--`   | 抽象：你的代码持有数据                  | 不生成       |

AdHocAgent 如何读取修饰符：

* 修饰符是紧跟在标记之后的一到两个 `+`/`-` 字符。标记与这些字符之间允许有空白。该行上的其他文字不是修饰符的一部分，例如行末的 `//` 注释或一个句子。
* 没有修饰符的标记意味着 `++`。
* 一个字符设置实现，相等性与哈希保持 `+`：`<see cref='InCS'/>-` 意味着 `-+`。

| 写法                                    | 读作    |
|:----------------------------------------|:-------:|
| `<see cref='InCS'/>`                    |  `++`   |
| `<see cref='InCS'/>-`                   |  `-+`   |
| `<see cref='InCS'/> --`                 |  `--`   |
| `<see cref='InCS'/>+- // C# 客户端`     |  `+-`   |

一种语言**最后一个**标记的修饰符，是该语言的**主机默认设置**。要给某些 pack 或字段不同的设置，请再写一个带该修饰符的该语言标记，并在它下面的各行列出这些 pack 或字段。把这个标记放在最后一个标记上方，因为最后一个标记设定默认设置。见[实现管理：主机、pack 与字段规则](#implementation-management-host-pack-and-field-rules)。

![两行。每行展示一个 pack 的两个方向。上行，具体（+）：接收缓冲区把字节交给生成的解析器。解析器填充一个生成的 pack 对象，然后你的代码读取这个对象。发送时，你的代码填充一个生成的 pack 对象，序列化器把它复制进发送缓冲区。下行，抽象（-）：字节到达时，解析器逐字段调用你自己对象上的 setter。发送时，序列化器逐字段调用你对象上的 getter。两个方向上都没有生成的 pack 对象。](docs/img/dev-10-impl-modes.zh-CN.svg)

<a id="concrete--the-generated-pack-holds-the-data"></a>
#### 具体（`+`）：生成的 pack 持有数据

生成器生成一个完整的类。每个 pack 字段在这个类中有一个存储字段。

- **接收**时，解析器把整个 pack 从套接字缓冲区读进这个对象。在你的代码得到这个 pack 之前，解析器解码所有字段。然后你的代码可以随机访问所有字段。
- **发送**时，你的代码填充一个对象，并把它交给生成的 `send` 方法。

当这些 pack *就是*你的数据模型时，用 `+`：它们是你传给方法并保存的普通对象。

<a id="abstract---your-code-holds-the-data"></a>
#### 抽象（`-`）：你的代码持有数据

生成器生成一个抽象类型，由**你的**类实现它。这个类型为每个字段提供一个访问器：

* 在该主机**接收**此 pack 的地方，每个字段有一个 setter。解析器从缓冲区解码每个字段时，为该字段调用它。
* 在该主机**发送**此 pack 的地方，每个字段有一个 getter。序列化器把每个字段写进缓冲区时，为该字段调用它。

在 Java 中，访问器的名字可以以一个标记结尾，例如 `_bˉ()`。这个标记提醒你注意一个字段，它的使用规则变了
（见[Java 和 C 中带标记的名字](#marked-names-in-java-and-c)）。

不分配生成的对象，两侧也都没有 pack 的副本。数据从套接字缓冲区直接进入你的结构。数据也从你的结构直接进入套接字缓冲区。因此，`-` 也适合：

- 大于你愿意为它们使用的内存的 pack，
- 只接收数据并再次发送数据的主机。

<details>
<summary>各语言的具体 pack 与抽象 pack</summary>

| 语言       | 具体 pack                                 | 抽象 pack                                                                    |
|:-----------|:------------------------------------------|:-----------------------------------------------------------------------------|
| C#         | `partial class`，每字段一个属性           | `partial interface`：发送用 `_field { get; }`，接收用 `_field { set; }`       |
| Java       | `class`，每 pack 字段一个字段             | `interface`，每字段一个访问器方法                                            |
| TypeScript | `class`                                   | `abstract class`，带 `protected abstract get _field()` / `set _field(...)`   |
| Rust       | `pub struct`，每 pack 字段一个 `pub` 字段 | `pub trait`：发送用 `fn _field(&self) -> T`，接收用 `fn set__field(&mut self, value: T)`。集合通过 `_field_new(...)` 和 `_field_mut()` |
| Go         | `struct`，每 pack 字段一个导出字段        | `interface Pack_Fields`：发送用 `Field()`，接收用 `SetField(v)`，由 `type Pack struct{ Pack_Fields }` 包装（`NewPack(fields)`） |
| C++        | `struct Pack final`，每字段一个成员       | `struct Pack`，带纯虚函数：发送用 `_field() const`，接收用 `_field(value)`，由你的类实现 |
| C          | `struct gen·__·Pack`，每字段一个成员（可选字段另有一个 `_some` 标志） | 你的代码的类型 `gen·<Host>·_allocator·<Pack>`，带编解码器调用的访问函数 `gen·__·Pack·_field(self)` 和 `gen·__·Pack·set__field(self, value)` |
| Swift      | `public struct Pack`，每字段一个 `public var` | `protocol Pack.Fields`：发送用 `_field()`，接收用 `set__field( v )`。集合或嵌套 pack 通过作用于其存储的闭包 `_field { … }` 和 `_field_mut { … }`。默认的 `Pack.Impl`，由主机文件的 `_allocator` 点名 |
| Dart       | `class`，每 pack 字段一个字段             | `abstract class`：发送用 `T get $field`，接收用 `set $field( T src )`，由你的类继承（演示中的 `PackImpl`） |
| Python     | 一个类，每字段一个属性，基于 C 的值       | 没有自己的：该 pack 在主机的 C 部分中是抽象的，并在那里实现，与 C 相同。Python 只发送和接收具体 pack。嵌套的抽象 pack 是一个不透明对象 |

</details>

<details>
<summary>示例：AdHocAgent 自身的抽象 pack</summary>

AdHocAgent 自己就是一个真实的例子。在它自己的主机 `Agent` 上，描述你项目的那些 pack 在 C# 中是抽象的。描述这样声明该 pack（节选）：

```csharp
struct Agent : Host
{
    public class Project
    {
        public class Host
        {
            byte uid;
            uint default_impl_hash_equal;
            // ... 更多字段
        }
    }
}
```

生成器生成一个接口，每个字段有一个 getter（节选）：

```csharp
public partial interface Host : AdHoc.Connection.Transmitter.BytesSrc
{
    public byte _uid { get; }
    public uint _default_impl_hash_equal { get; }
    // ... 序列化器（一个默认接口方法）通过这些 getter 拉取字段
}
```

AdHocAgent 的模型类实现这个接口。因此，序列化器直接读取 AdHocAgent 的结构：

```csharp
public class HostImpl : Entity, Project.Host
{
    public byte _uid => (byte)uid;
    public uint _default_impl_hash_equal { get; set; }
    // ...
}
```

</details>

**收到的抽象 pack 去哪里。** 接收器需要为每个到来的 pack 准备一个对象。生成的主机文件里有一个 `_Allocator`，每个接收的 pack 对应一个工厂。工厂的名字是 `new_` 加上 pack 的路径，点号换成 `_`：`Collector.Telemetry` 对应 `new_Collector_Telemetry`。导入项目的 pack 与根项目的 pack 命名方式相同，例如 `new_Server_Info`。见[生成代码中导入声明的名称](#names-of-imported-declarations-in-the-generated-code)。

对具体 pack，默认工厂创建一个新的生成对象。对抽象 pack，它抛出“The producer of ... is not assigned”。在第一个这样的 pack 到达之前，指派你自己的工厂。对下面示例中的 Java 主机 `Collector`：

```java
Collector._Allocator.DEFAULT.new_Collector_Telemetry = receiver -> mySink;
```

C# 和 TypeScript 代码有同样的 `_Allocator` 和同样的工厂名。在 C# 中写 `_Allocator.DEFAULT.new_... = receiver => ...;`。Go 有 `Allocator_DEFAULT`，每个接收的 pack 对应一个工厂 `New_<Pack>`。

<details>
<summary>Rust、C++、C 和 Swift 的细节</summary>

Rust、C++、C 和 Swift 有同样的 `_Allocator`。每个 `new_<Pack>` 旁边，它还有第二个字段：`free_<Pack>`。没有垃圾回收器来释放这块位置，所以两个字段要一起指派：

- `new_<Pack>` 得到连接（它的 `scope`）。它返回一个引用，指向为该 pack 的字节准备好的已初始化位置。这块位置是 pack 本身，或者以该 pack 开头的你自己的类型。它可以在堆上、在 arena 中，或者每次都是同一个位置。
- `free_<Pack>` 在不再需要 pack 时收回这块位置。它做“用完”对这块位置意味着的事：释放这块位置、把它还给 arena，或者什么都不做。

```rust
let a = &crate::gen::collector::_Allocator::DEFAULT;
a.new_Collector_Telemetry.set( |scope| arena_next() );   // 指向该 pack 的 NonNull
a.free_Collector_Telemetry.set( |pack| { } );            // arena 保留它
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
Collector._Allocator.DEFAULT.new_Collector_Telemetry = { scope in arenaNext() }   // 指向该 pack 的 UnsafeMutablePointer
Collector._Allocator.DEFAULT.free_Collector_Telemetry = { pack in }
```

- 默认情况下，这块位置来自 `arena_<Pack>`，它是 `_Allocator` 的一个字段。已结束的 pack 的位置供下一个 pack 使用，其内存也一样。pack 可以在任何线程上结束。这个默认值只是一个起点。你的应用多半需要自己的 arena，按线程或按一批 pack。
- 接收器为每个接收的 pack 调用一次工厂：在 `OnReceiving` 之后、pack 主体的第一个字节之前。对于不交给任何代码的 pack，接收器不调用工厂：
  - 如果角色拒绝一个 pack，连接会重置（[角色与权限](#roles-and-rights)）。
  - 如果 pack 的 Actor 的状态拒绝它，接收器把这个 pack 读进库的一块位置。它不询问你的代码。
- `OnReceived` 之后，pack 怎样处理由你的代码决定。要保留 pack，在 `OnReceived` 区域中取走它：
  - Rust：其槽位的 `take()`，
  - C++：其 `Place` 的 `take( )`，
  - Swift：`take_<Pack>()`，
  - C：从 `as` 取出指针，并把它设为 `NULL`。

  如果没有代码取走 pack，这个 pack 在 `OnReceived` 之后立即进入 `free_<Pack>`。传到一半时连接丢失的 pack 也进入那里，但会话是 Resumable 的并带着它继续时除外。
- 字段中的 pack 和集合的项按值存在于收到的 pack 之内。它们没有工厂。
- 作为值的 pack 和没有字段的 pack 没有位置可给。对文件或流 pack，`new_<Pack>` 是得到其字节的数据汇的生产者。这个生产者也是 `_Allocator` 的一个字段。与 pack 的工厂一样，它得到流的连接，即 `scope`：
  - Rust：`new_F.set( |scope| … )`（`scope.downcast_ref::<Connection>()`），
  - Swift：`new_F.set { scope in … }`（`AnyObject`），
  - C++：`new_F.set( []( const void* scope ) { … } )`，
  - C：`adhoc·connection·receiver·chunked·Producer·set( &new_F, make, ctx )`，其中 `make( ctx, scope )`。

  纯隧道虚拟连接的流 `new_<Tunnel>` 同样如此。
- 抽象 pack 的类型在编译期仍然有名字：
  - Rust：主机文件 `_allocator` 模块里的 `pub type Telemetry = …TelemetryImpl;`，
  - C：`gen/<Host>/_allocator/<Pack>.h` 里的 `gen·<Host>·_allocator·<Pack>`，
  - Swift：`_allocator` 里的别名。

  `new_<Pack>` 给出该类型的位置。在 C++ 中，`new_<Pack>` 给出你从该 pack 派生的类。

</details>

[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime) 说明每个连接的状态保存在哪里。它还说明接收循环和发送循环如何调用你的代码。

**抽象 pack 中的数组。** 对数组字段，你的访问器得到哪些调用，取决于数组的元素：

| 数组元素                                                        | C#、Java、TypeScript、Go、C++、Dart                                                                                              | Rust、Swift、C                                                                 |
|:----------------------------------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------|:-------------------------------------------------------------------------------|
| 单字节元素（`Binary`、`sbyte`、`byte`、单字节枚举）              | 接收缓冲区的每一部分一次调用，即缓冲区本身的一个窗口。`item` 实参说明这一部分在数组中从哪里开始                                   | 你的 pack 提供数组的存储（`_field_new`，Swift 中为 `_field_mut`）。解析器按块填充它 |
| 其他任何元素（`int`、`long`、位打包的项……）                      | 每个元素调用一次元素方法                                                                                                         | 相同                                                                           |

一个只有抽象 pack 的主机，涵盖它点名的所有语言：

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

[字段与类型](#fields-and-types)描述单个 `Binary` 字段的字节窗口 API。

带 `Stream` 或 `File` 字段的 pack 总是需要你的代码，无论修饰符是什么。只有你的代码能提供通道的数据源和数据汇。

- 如果你把这个 pack 配置为具体，它的其余字段保持具体，这个 pack 变成一个抽象类。你实现它的通道方法。
- 如果你把这个 pack 配置为抽象，它照常是一个接口。

见[流](#streams)。

<a id="equality-and-hash-second-position"></a>
#### 相等性与哈希（第二个位置）

第二个位置为 `+` 时，生成器为该 pack 生成相等性与哈希方法。这样 pack 可以充当基于哈希的集合中的键：

- C#：`IEquatable<T>.Equals` 和 `GetHashCode`，
- Java：`equals` 和 `hashCode`，
- TypeScript：静态 `equals(a, b)` 和 `hash(hash, pack)`。

在抽象 pack 中，这些方法被声明出来，供你的实现使用。为 `-` 时，生成器一个都不生成。这样生成的代码更少，从不进入这类集合的 pack 也没有哈希计算。

<a id="choosing--or---generated-objects-or-your-own-structures"></a>
### 选择 `+` 还是 `-`：生成的对象还是你自己的结构

问**数据在主机中的什么地方**，而不是 pack 有多大。

* **pack 就是主机的数据。** 这是一个新应用，它的模型*就是*协议。用 `+`。pack 是普通对象：你创建它们、保存它们，并把它们交给其他代码，就像其他任何对象一样。
* **主机已经有自己的模型。** 这是一个获得网络层的既有系统。例如：
  - 有自己的查询和结果结构的数据库节点，
  - 有自己的请求对象和日志的消息代理，
  - 有自己的记录的客户端库。

  对**整个主机**用 `-`：
  
  ```csharp
  /// <see cref='InJAVA'/>--
  struct Broker : Host { }
  ```
  
  每个 pack 都成为系统对象之上的一个接口。收到的数据逐字段进入这些对象。发送的数据逐字段从这些对象出来。没有东西被转换两次，也没有第二个需要保持同步的模型。用 `+` 时，每个 pack 在内存中有两份：生成的对象一份，系统的对象一份。这在每个方向上每个 pack 都多花一次复制。逐个列出所有 pack 得到同样的结果，但文字更多。而且，你添加 pack 时，这个列表会过时。
* **混合。** 模型大体是协议。但有些 pack 太大，无法一次全部保存在内存中，或者它们映射到主机已有的结构。保留 `+` 作为主机默认设置。只让那些 pack 或那些字段抽象。见下一节。对于太大、无法作为一个对象保存的 pack，见[流](#streams)。

这个选择是按主机做的。同一个 pack 可以在把它连接到既有系统的主机上是抽象的。它可以在没有自己模型的新客户端上是具体的。两种情况下，线上的字节都一样。

<a id="implementation-management-host-pack-and-field-rules"></a>
### 实现管理：主机、pack 与字段规则

实现种类（具体或抽象）不是 pack 的属性。AdHocAgent 对每个组合 **（主机，语言，实体）** 分别设置它。实体是一个 pack 或一个字段。你写的一条规则恰好设置一个这样的组合。以下各项保留自己的设置：

- 同一个 pack 在另一台主机上，
- 同一个 pack 在另一种语言中，
- 所有其他 pack。

你**只在主机的文档注释中**配置实现（`struct ... : Host`，或 `struct ... : Modify<Host>`）。你从不标记 pack 或字段本身。你打开一个语言作用域，并*引用*目标：

```csharp
/**
<see cref='InCS'/>-                 // 一个 C# 标记：抽象实现……
<see cref='Telemetry'/>             // ……作用于整个 pack（加前缀 @ 则改为取其嵌套 pack）
<see cref='Frame.samples'/>         // ……或作用于单个字段
*/
```

字段引用与 pack 引用的写法相同。AdHocAgent 根据 `cref` 的目标来区分它们。

> [!NOTE]
> **pack** 注释里的 `<see cref='Pack.field'/>+` 或 `-` 是另一个特性：导入或移除字段的 XML 指令。见[用 pack 构建 pack](#building-packs-from-packs)。AdHocAgent 只从主机读取实现配置。

<a id="implementation-levels-and-their-precedence"></a>
#### 实现层级及其优先级

在同一（主机，语言）内，一个 pack 或一个字段的设置来自点名它的最具体层级：

| 层级            | 声明方式                                                                                              | 作用于                                |
|:----------------|:------------------------------------------------------------------------------------------------------|:--------------------------------------|
| 字段            | 标记后跟一个**字段**引用 `<see cref='Pack.field'/>`                                                   | 仅该字段（仅实现）                    |
| Pack / Pack Set | 标记后跟一个**类型**引用：pack、Pack Set、主机、项目，带或不带 `@`                                    | 该作用域内的 pack                     |
| 主机默认        | 该语言的**最后一个**标记，下方有没有引用均可                                                          | 未在以上层级点名的每个 pack           |

字段规则比 pack 规则更强。在带一个抽象字段的具体 pack 中，只有那个字段是抽象的。pack 的其余部分仍是普通的存储对象。对字段，只有第一个修饰符字符起作用（`+` 具体，`-` 抽象）。相等性与哈希属于整个 pack。

<a id="how-the-agent-reads-a-host-comment"></a>
#### AdHocAgent 如何读取主机注释

三条规则决定结果：

1. **下方带引用的标记，把它的设置给这些引用，以及它们下方的所有引用。** 这一直持续到同一语言的下一个标记。没有任何东西会关闭一个标记。其间其他语言的标记不会打断它。
2. **下方没有引用的标记，不给下方的引用任何东西。** 它只是提出该语言的默认值。
3. **一种语言的默认值是它在注释中的最后一个标记**，无论下方有没有引用。默认值作用于在该语言中没有从任何引用得到设置的每个 pack。

引用点名以下之一：

- 一个 pack：pack 本身，
- 一个 Pack Set：它的 pack，
- 一个主机或一个项目：它们的 pack（带 `@` 时，还包括嵌套的 pack），
- 一个字段。

字段从它的 pack 的设置开始，只取实现字符。如果一种语言在主机或其修改器的任何注释中都没有标记，该主机就得不到这种语言的代码。

**单一语言。** 大多数主机只需要一行：

```csharp
/// <see cref='InJAVA'/>--       // 为此主机生成 Java；每个 pack 都抽象，无相等性与哈希
struct Node : Host { }
```

如果某些 pack 与其他 pack 不同，先写例外，最后写默认值：

```csharp
/**
<see cref='InJAVA'/>--          // 例外……
<see cref='RowsResult'/>
<see cref='Row'/>
<see cref='Cell'/>
<see cref='InJAVA'/>+-          // ……以及默认值：最后一个 Java 标记
*/
struct Driver : Host { }
```

`RowsResult`、`Row` 和 `Cell` 在 Java 中是抽象的。`Driver` 的所有其他 pack 都是具体的，无相等性与哈希。

> [!WARNING]
> **把默认值写在最后。** 如果你把它写在前面，它就不是默认值。这时例外的标记是最后一个标记，所以它是默认值。
>
> ```csharp
> /**
> <see cref='InJAVA'/>+-          // 被下方的标记取代：什么都不改变
> <see cref='InJAVA'/>--
> <see cref='RowsResult'/>        // 和其余每个 pack 一样得到 --：什么都不改变
> */
> ```
>
> 这里，主机的所有 pack 都是 `--`。AdHocAgent 对这两行都显示警告：它们都什么也不改变。

AdHoc 自己的协议就采用这种模式：

- 它的 `Server` 主机（见上文）把七个 pack 列为 Java 中的具体实现，并以 `<see cref = 'InJAVA'/>--` 结尾。
- 它的 `Agent` 主机列出十二个具体的 C# pack，并以 `<see cref = 'InCS'/>--` 结尾。

<details>
<summary>在一个主机上让一个 pack 抽象</summary>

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

解析器把抽象的 `Telemetry` 逐字段交给你的处理器。它从不把 `Telemetry` 作为一个对象分配。`Heartbeat` 和所有其他 pack 得到最后一个标记的默认值 `++`。它们仍是普通的存储对象。在所有其他主机上，`Telemetry` 遵循该主机的配置。

</details>

<details>
<summary>在具体 pack 中让一个字段抽象</summary>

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

在 C# 中，`Frame` 是普通对象：`timestamp` 和 `channel` 被存储，可以随机访问。`samples` 是抽象的：多达一百万个元素到达时，你的代码得到它们。`Frame` 对象从不保存它们。有时负载没有上限，或者发送方可能必须在负载结束之前停止它。对这样的负载，单独的 [`Stream`](#streams) 字段更好。字段级的抽象实现是让*任何*字段变成事件驱动而非存储的一般方法。

</details>

**用 `@` 取整棵子树。** 如果 `Target` 不是字段，`<see cref='@Target'/>` 递归地取 `Target` 作用域内的所有可传输 pack。`Target` 可以是一个 pack、一个主机、一个项目或一个 Pack Set。容器本身不包括在内：`@` 取它的子项，不取容器 pack。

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

在 `Panel` 上，`Dashboard.Cpu` 和 `Dashboard.Memory` 是抽象的，无相等性与哈希。所有其他 pack 都是具体的，同样无这两者。[Pack Set](#pack-sets) 准确说明不带 `@` 的引用取什么：

- 一个 pack：pack 本身，
- 一个主机：直接声明在其中的 pack，
- 一个项目：其主机之外任意深度的所有 pack。

它还说明 `@` 如何读取 Pack Set：它取每个成员的子项。

<a id="implementation-rules-in-a-host-with-several-languages"></a>
#### 多语言主机中的实现规则

三条规则同时作用于所有语言。最简单的布局是每种语言各有自己的一块：先写它的例外，再写它的默认值：

```csharp
/**
<see cref='InCS'/>-         // C#：例外
<see cref='Payload'/>
<see cref='InCS'/>+-        // C#：默认值，而且它下方没有引用，所以不向下传递任何东西
<see cref='InJAVA'/>--      // Java：例外
<see cref='RowsResult'/>
<see cref='Row'/>
<see cref='InJAVA'/>+-      // Java：默认值
*/
struct Driver : Host { }
```

| Pack | C# | Java | 原因 |
|:--|:--|:--|:--|
| `Payload` | `-+` | `+-` | C# 来自第 1 行。Java 只在它下方出现，所以它得到 Java 的默认值 |
| `RowsResult`、`Row` | `+-` | `--` | Java 来自第 4 行。它们上方的 C# 标记（第 3 行）没有引用，什么也不给：它们得到 C# 的默认值 |
| 其余每个 pack | `+-` | `+-` | 默认值：最后一个 C# 标记（第 3 行）和最后一个 Java 标记（第 7 行） |

各块互不影响。C# 块以一个没有引用的标记结束，所以 Java 的例外保留 C# 的默认值。

**一组 pack 在两种语言中的同一设置。** 带引用的标记继续把它的设置给下方的引用，在其他语言的块中也是如此。这样，一组 pack 在两种语言中得到设置：

```csharp
/**
<see cref='InTS'/>+-
<see cref='DashboardPacks'/>   // TS +-                 Java：默认值
<see cref='InJAVA'/>+-
<see cref='SystemInfo'/>       // TS +-（第 1 行继续）  Java +-
<see cref='InJAVA'/>--
<see cref='Signup'/>           // TS +-                 Java --
<see cref='InTS'/>--
*/
```

没有任何引用点名的每个 pack 在两种语言中都是 `--`：它得到最后一个 TS 标记和最后一个 Java 标记。

要让一个标记的设置在某一行停止，在那里写一个同一语言、不带引用的标记。例如，在 `DashboardPacks` 与 Java 块之间写 `<see cref='InTS'/>`，`SystemInfo` 和 `Signup` 就得到 TS 的默认值。

![从上到下阅读的主机文档注释。左列：双语言 Driver 例子的注释行：InCS- 带 Payload，不带引用的 InCS+-，InJAVA-- 带 RowsResult 和 Row，不带引用的 InJAVA+-。中列：每个引用在 C# 和 Java 中得到什么。带引用的标记把设置给下方的引用。不带引用的标记什么也不给，只提出默认值。右列：结果表。Payload 在 C# 中抽象，在 Java 中具体。RowsResult 和 Row 在 C# 中具体，在 Java 中抽象。所有其他 pack 在两种语言中都是不带相等性与哈希的具体实现。默认值来自每种语言的最后一个标记：C# 为第 3 行，Java 为第 7 行。底部横条：把默认值写在最后。先 InJAVA 再 InJAVA- 带 Telemetry，会让所有 pack 在 Java 中都变成抽象。先写 InJAVA- 带 Telemetry，最后写 InJAVA。](docs/img/dev-10-host-config-resolution.zh-CN.svg)

<a id="host-configuration-targets-warnings-and-errors"></a>
#### 主机配置：目标、警告与错误

<details>
<summary>主机配置的警告与错误</summary>

| 情况 | 结果 |
|:--|:--|
| 标记之后对 pack、Pack Set、主机、项目或字段的引用 | 配置目标 |
| 标记之后对枚举、常量集、常量或其他从不传输的 pack（头部、`TYPEDEF`……）的引用 | AdHocAgent 忽略它，不显示消息：它没有实现种类 |
| 标记之后对任何其他实体的引用（连接、Actor、状态、`All`……） | 错误（退出码 45）：“The host ... (...) configures `...` in a language section. A language section lists packs, Pack Sets, hosts, projects and fields only.” |
| 无法解析的引用 | 错误：“`...` (...) refers to `...`, which the description does not declare.” |
| 第一个标记之前的引用 | 警告：“The host ...: <see cref='...'/> (...) comes before any language marker such as <see cref='InCS'/>, so it configures no language and is ignored.” |
| 主机既不发送也不接收的被配置 pack | 警告：“The host ... (...) configures packs it neither sends nor receives - a typo? The settings have no effect and are dropped:”，附 pack 列表。运行继续 |
| 一个引用：即使没有它，它点名的 pack 也会得到该设置，来自默认值或另一个引用 | 警告：“The host ...: <see cref='...'/> (...) under <see cref='InJAVA'/>+- changes nothing - what it names gets that setting anyway: the default, or another line.”运行继续 |
| 什么都不改变的标记：它没有引用，且同一语言后面的标记给出默认值 | 警告：“The host ...: <see cref='InJAVA'/>+- (...) changes nothing - a later marker of its language gives the default, and no reference under it takes this one.”运行继续 |
| 同一注释中被两个引用设置得不同的 pack | 警告：“The host ...: Order is set twice in one comment - by <see cref='...'/> (...) and by <see cref='...'/> (...). The later one holds: InJAVA -- gives way to InJAVA +-. Keep one of them.”运行继续 |
| 配置完全不改变任何东西的主机修改器 | 警告：“The host ...: the language configuration of ... (...) changes nothing - every pack and field of the host gets what it gets without it.”运行继续 |

</details>

如果在一行所在的注释中，每个 pack 和字段有没有这一行都得到相同的设置，这一行就“什么都不改变”：

```csharp
/**
<see cref='InJAVA'/>--
<see cref='Order'/>          // 警告：什么都不改变，下面的默认值无论如何都给 Order --
<see cref='InJAVA'/>--
*/
```

如果两行说的相同，警告指出后面那一行。

`Modify<Host>` 注释可以重复其主机的某个设置。AdHocAgent 不为每个这样的行显示警告，因为修改器的用途就是覆盖主机。但对完全不改变任何东西的修改器，AdHocAgent 会显示警告。

宽作用域（例如 `<see cref='@MyProject'/>`）点名项目的所有 pack。因此，警告把主机不使用的每个 pack 都列为多余。缩小作用域，或使用带过滤的 [Pack Set](#pack-sets)。

> [!WARNING]
> 不要让普通文字行以 `+` 或 `-` 开头，或者总是写出修饰符。在 `/** */` 块中，一行上后面什么都没有的标记，会从下一行的开头取它的修饰符。如果那一行以 `+` 或 `-` 开头（例如列表符号），这个字符就成为修饰符。
>
> ```csharp
> /**
> <see cref='InJAVA'/>
> - 为 Java 服务器生成     ✗ 这个 "-" 被当作修饰符：<see cref='InJAVA'/>- ，抽象
> */
>
> /**
> <see cref='InJAVA'/>++
> - 为 Java 服务器生成     ✓ 修饰符已写出：这一行是普通文字
> */
> ```

<a id="modifying-an-imported-host"></a>
### 修改导入的主机

要更改另一个项目中主机的语言配置，在你的项目中直接声明一个 `struct`。让 `Modify<ImportedHost>` 成为它的**第一个**基类型。照常在它的注释中写配置行：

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

AdHocAgent 按这三条规则单独读取每个注释，从它自己的第一行开始。这适用于主机的注释，也适用于每个修改器的注释。修改器不从主机的注释得到任何东西。然后 AdHocAgent 把修改器叠加到主机之上，一次一种语言：

* 修改器点名的语言得到修改器的默认值。修改器没有点名的语言保留主机的默认值。`ServerTuning` 没有点名 C#，所以 C# 仍为 `--`。
* 修改器的引用点名的 pack，在这些引用的语言中得到修改器的设置。
* 一个 pack 可以在主机中有引用，而在修改器中没有引用。这样的 pack 保留主机的设置：引用比默认值更强。
* AdHocAgent 把修改器的语言加入主机的语言。因此，修改器可以开启一种新语言。
* 生成器不为修改器本身生成代码。

上面例子的结果：`Server` 在两种语言中都是不带相等性与哈希的抽象实现。C# 从 `Server` 的注释得到这一点，Java 从 `ServerTuning` 的最后一个标记得到这一点。例外是 `Order`：它在 Java 中是带相等性与哈希的具体实现。如果没有 `<see cref='InJAVA'/>--` 这一行，`ServerTuning` 的最后一个 Java 标记就是 `<see cref='InJAVA'/>`。这时 `Server` 的所有其他 pack 在 Java 中都变成 `++`。[复用描述](#reusing-descriptions)介绍其他种类的 `Modify<>`。它还说明如何用 `X<Host>` 移除导入的主机。

<a id="a-host-as-a-named-pack-set"></a>
### 主机作为命名的 Pack Set

主机的名字也代表一个 [Pack Set](#pack-sets)：**直接**声明在主机体内的所有可传输 pack。在上面的 `Shop` 中，分支 `[____________r<Server>]` 让服务器发送 `Server.Receipt` 和 `Server.OutOfStock`。如果你之后向 `Server` 添加一个 pack，该分支会自动得到这个 pack。使用 `@`（`<see cref='@Server'/>`、`[____________r<@Server>]`）时，这个名字取所有深度上的嵌套 pack。同一规则也适用于主机的配置注释。

<a id="what-the-generator-produces-for-a-host"></a>
### 生成器为主机生成什么

对于每个主机和它点名的每种语言，生成器给出一棵独立的源码树：

- 生成的代码（`gen`），
- 运行时库（`lib`），
- 一个演示，
- 该语言的项目文件。

[AdHoc 如何工作](#how-adhoc-works)和[部署与智能合并](#deployment-and-smart-merge)说明各部分如何安排，以及它们如何进入你的项目。

**命名空间。** `gen` 代码使用你的项目的命名空间。`lib` 代码始终在 `org.unirail`（以及 `org.unirail.collections`）中，无论你的命名空间是什么。两个分别生成的项目可以加载进同一个进程：一个 JVM、一个 .NET 进程或一个 JavaScript bundle。这时进程中有两份 `org.unirail` 库类型，这两份互相冲突。每个进程只保留一个项目的生成代码，或者给其中一个项目的 `lib` 一个自己的命名空间。

<details>
<summary>TypeScript 的细节</summary>

**TypeScript。** 生成的 TypeScript 项目带有 `package.json` 和 `tsconfig.json`。`tsconfig.json` 比 `strict` 更严格：

- 它还开启 `noImplicitOverride`、`noImplicitReturns`、`exactOptionalPropertyTypes`、`noPropertyAccessFromIndexSignature`、`noUncheckedSideEffectImports` 和 `isolatedModules`。
- 它把不可达代码和未使用的标签视为错误。

`npm start` 先检查类型。npm 运行 `prestart` 脚本 `tsc --noEmit -p .`，只有类型正确时才启动演示。演示本身通过 `tsx` 运行，`tsx` 执行 TypeScript，但不检查类型。因此，如果你直接用 `tsx`（或 `node --import tsx`）启动演示，就没有类型检查。`typecheck` 脚本单独做同一项检查。

**页面合为一个文件。** `npm run bundle -- page.ts browser` 用 [esbuild](https://esbuild.github.io/) 把页面做成一个脚本：`dist/page.js`、它的 gzip 副本 `dist/page.js.gz` 和它的源映射 `dist/page.js.map`。脚本 `bundle.mjs` 做这项工作，它随 `package.json` 一起提供。它执行这些步骤：

- 它只放入页面从 `page.ts` 到达的代码。页面不使用的那部分运行时库留在文件之外。例如，加密代码（`lib/Crypto.ts`）只在页面的某个连接带有 `[Noise]` 或 `[Envelope]` 时才在文件中。运行时库中只有部分项目使用的内容放在各自的文件中：隧道（`lib/Tunnel.ts`）、分组 Actor（`lib/Groups.ts`）、时间字段（`lib/DateTime.ts`）和 decimal 字段（`lib/Decimal.ts`）。只有描述用到某个文件的内容时，生成的代码才导入该文件。`lib/Uuid.ts`（`AdHoc.Uuid`）和 `lib/Sessions.ts`（`AdHoc.Connection.Sessions`）供你自己的代码使用：在使用之前自己导入它们，例如 `import "./lib/Uuid";`。
- 它去掉空格和注释，并把局部名字缩短。
- 它把 `lib/NOTICE` 的两行声明放在文件开头。运行时库的许可证要求你随每份副本传递这两行，而精简后的文件没有自己的文件头。
- 它显示每个模块增加的字节数，最大的在前。当文件比你预期的大时，使用这份列表。

esbuild 不检查类型：在打包之前运行 `npm run typecheck`。要得到用于 Node 的 ES 模块，用 `node` 代替 `browser`。这时 `node_modules` 中的包留在文件之外。Cloudflare Worker 不需要这个脚本，因为 wrangler 自己打包。要从 WebSocket 端口发送页面，把 `page.js.gz` 放进映像（→ [由 WebSocket 端口提供的浏览器应用页面](#the-page-of-a-browser-application-from-its-websocket-port)）。

生成的代码和运行时库把“无值”写作 `undefined`，从不写作 `null`。因此，你传给它们的 `null` 无法编译。

</details>

<a id="reflection-the-description-at-runtime"></a>
### 反射：运行时的描述

生成的代码是写给程序员的。你打开它，找到 pack 和它的字段，按名字调用它们。一个必须处理事先并不知道的 pack 的程序做不到这一点。这类程序的例子：

- 表单构建器，
- 已接收 pack 的检查器，
- 调试查看器，
- 测试数据生成器，
- 管理面板，
- 通往数据库或消息总线的桥接。

这类程序运行时必须问这些问题：有哪些 pack？它们有哪些字段？是什么类型？在什么范围内？作者给它们加了哪些特性？

语言内置的反射回答不了这些问题。TypeScript、C、Rust 和 Go 几乎没有反射。在 C# 和 Java 中，反射展示的是生成的类，而不是描述。它不展示字段的 `[MinMax]` 范围、Map 的值类型、对话的状态，也不展示自定义特性。

因此，生成器在每个主机的代码旁边写下**这个主机所看到的协议描述**。它是位于 `Meta_` 包中的只读对象模型。代码像遍历任何其他数据结构一样遍历它。在其中，代码找到描述中关于该主机的 pack 和对话的一切，也包括自定义特性。借助自定义特性，描述携带应用的元数据。例如：字段在表单中的标题、单位、控件、分组，路由标签，保留期限。

这个包中的任何内容都不在线路上传输，协议的生成代码也不使用它。从不使用它的程序没有任何损失。

**它包含什么。** 只包含与这个主机有关的数据：它的连接、它发送和接收的 pack，以及嵌套在这些 pack 中的 pack。

| 实体 | 它说明什么 |
|:--|:--|
| `Host` | 名称、编号、项目及其常量、主机的常量、它的 pack（按线路 ID、按路径或名字取得的 pack）、枚举（按路径或名字）、连接。按编号取得的 pack 或枚举。带有某个特性的每个实体 |
| `Connection` | 名称、编号、它的主机、另一端的主机、这个主机是否是左侧主机、UDP、常量、Actor、文档 |
| `Actor` | 名称、编号、同时可以活跃的实例数（0：不限，-1：一组函数）、它是否是 RPC 方法、常量、状态、文档 |
| `State` | 名称、编号、它的 Actor、`[ReceiveTimeout]`、`[TransmitTimeout]`、`[Deadline]`、`[Idle]`、常量、分支。这个主机在此是否主导 |
| `Branch` | 这个主机是发送还是接收它的 pack、这些 pack、随后的状态（或 `End` / `Close`） |
| `Pack` | 名称、路径（`Server.Welcome`）、线路 ID、编号、是否是 Value Pack、它的主机、它继承的 pack、常量、按描述顺序排列的字段（按名字取得的字段）、文档 |
| `Field` | 名称、位置、它所在的 pack、声明它的 pack、声明它所用的别名（TYPEDEF）或时间类型、文档、类型、是否可为 null、`[MinMax]` 范围（整数或浮点数的）、时间的范围、字符串的最多字符数、十进制数的位数、时间的步长和单位、集合（数组、Map、Set）及其最多元素数、维度、其类型的 pack 或枚举、Map 的值、常量 |
| `Enum` | 名称、路径、编号、底层类型、是否是 `[Flags]`、各项（按名字或值取得的项）、作为常量的自定义特性（`constant( name )`）、文档 |
| `Constant` | 名称、类型、值（数字、字符串、数组）。有多个值的常量把它们作为自己的常量保存。枚举项：它的文档和自定义特性（`attribute( name )`） |

**编号**即[编号表](#numbers-tables)中的编号。你重命名或移动 pack 时，它保留自己的编号，但它的线路 ID 可能改变。把重命名之后必须保留的所有数据绑定到编号上。字段和项目没有编号。

**常量和自定义特性。** 模型包含实体的所有常量：

- 描述中写下的常量，
- [自定义特性](#custom-attributes)。生成器把它们变成它们所应用实体的常量。

带一个参数的特性给出一个以特性命名的常量。带多个参数的特性给出一个常量，它为每个参数保存一个常量。重复的特性在其中保存 `_0`、`_1`、……，每次使用一个。你按名字查找常量，常量保留其值的类型。枚举及其各项也携带自己的自定义特性。枚举的特性是它的常量。枚举项的特性是该项的特性。

```csharp
public enum Stage : byte
{
    [Title("in transit"), Lang("zh", "运输中")] in_transit,   // 再写一次 Lang("zh", …)，Lang 就保存 _0、_1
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
<summary>示例：用 C# 为任意 pack 构建表单</summary>

用 C# 为主机的任意 pack 构建表单：

```csharp
using M = com.my.company.Meta_;

foreach( var pack in M.Server.host.packs )
    foreach( var field in pack.fields )
    {
        var label = field.constant( "Title" )?.asString ?? field.name;   // [Title]，或字段名
        var unit  = field.constant( "Unit" )?.asString;                  // [Unit("ms")] -> "ms"
        switch( field.type )
        {
            case M.Type.Enum:   AddChoice( label, field.@enum!.items );  break; // 枚举的各项
            case M.Type.String: AddText( label, field.chars );            break; // [D(+1000)] -> 最多 1000 个字符
            default:            AddNumber( label, field.min, field.max, unit ); break; // [MinMax] 或类型的范围
        }
    }

var message = M.Server.Message;          // 按名字取 pack，由编译器检查
var byId    = M.Server.host.pack( 3 );   // 按线路 ID 取 pack：无需查找，ID 就是下标
var byPath  = M.Server.host.pack( "Server.Welcome" ); // 按路径；只给名字时找到该名字的第一个 pack

foreach( var carrier in M.Server.host.carrying( "Title" ) ) // 带有 [Title] 的每个实体：这里是字段 text
    if( carrier is M.Field f ) Console.WriteLine( $"{f.owner.path}.{f.name}: {f.constant( "Title" )!.asString}" );
```

</details>

**导航。** 每次查找都是直接的。按 ID 取 pack 就是取下标。以下查找使用只建一次的表：

- 按路径或名字取 pack，
- 按编号取 pack 或枚举，
- 按名字取字段，
- 按名字或值取枚举项，
- 带有某个特性的实体。

如果程序在启动时构建描述，这些表是映射表（map）。如果描述是常量初始化的（Rust、C++、C），生成器给这些表排序，查找用二分法搜索它们。

沿树向上，每个实体都知道自己的位置：

- 字段知道它的 pack（`owner`），
- pack 和连接知道它们的主机，
- Actor 知道它的连接，
- 状态知道它的 Actor。

`carrying` 给出带有该特性的所有实体。顺序是：项目、主机、各 pack 及其字段、各连接及其 Actor 和状态。短列表由 `constant`、`actor` 和 `state` 逐项查找：实体的常量、连接的 Actor、Actor 的状态。逐项查找几项比哈希更快。

**继承、别名、文档。** 生成的代码把描述构建的东西展平，但模型保留它们：

```csharp
class Record { uint time; Key author; }        // Key 是别名：class Key { [D(32)] Binary[] TYPEDEF; }
/// 别人知道的关于一个人的信息。
class Profile : Record { [D(+64)] string name; // 显示在表单中
}
```

- `Profile.base` 是 `Record`。如果 pack 不继承任何 pack，或继承的 pack 不在此描述中列出，它就没有基。
- `Profile.field( "time" ).declared` 是 `Record`，但它的 `owner` 是 `Profile`。借此，用户界面可以显示记录继承了哪些字段、哪些字段是它自己的。
- `Profile.field( "author" ).alias` 是 `"Key"`：声明该字段所用别名的路径。字段已经有别名的特性。这个名字说明字段是什么。
- 时间字段的类型是 `DateTime`。内置 `DateTime` 的字段没有 `alias`：它的值就是时间本身，以 Unix 时间的毫秒计。`DateTimeDef`、`Duration` 或 `TimeSpanDef` 类型的字段在 `alias` 中有该类型的路径。它的值是步数：时间为 `min` + 值 × `precision`。`precision` 是一步，`scale` 是时间单位中秒的位数（毫秒为 3，微秒为 6），`min` 和 `max` 是以该单位表示的时间范围。对于 `Duration` 和 `TimeSpanDef`，`min` 为 0，时间是一段长度。
- pack、字段、枚举及其各项、连接和 Actor 的 `doc` 是描述中的文档，以纯文本给出。它没有注释符号，代码保留在反引号之间。它来自声明上方的 `///`，或来自其所在行末尾的注释。位于这种注释下方、在同一列的 `//` 行是它的延续。把 `doc` 用作表单中的提示，或查看器中的一行说明。

**它在哪里。** `Meta_` 包位于主机的生成代码中，即 `gen/Meta_`。它包含模型的类型，以及以主机名命名的主机描述。每种语言得到该语言通常的形式。

<details>
<summary>各语言中的描述</summary>

| 语言 | 主机 `Server` 的描述 | 如何保存 |
|:--|:--|:--|
| C# | `com.my.company.Meta_.Server.host`、`.Message` | 成员只读的类，列表为 `ReadOnlySpan`。首次访问时构建一次 |
| Java | `com.my.company.Meta_.Server.host`、`.Message` | final 类，不可修改的列表。类加载时构建一次 |
| TypeScript | `gen/Meta_/Server.ts`：`Server.host`、`Server.Message` | `readonly` 成员，数字为 `number`（超过 2^53 的 64 位界限取最接近的 `number`）。模块加载时构建。不导入它的 bundle 不包含它 |
| Rust | `gen::Meta_::Server::host`、`::Message` | `static` 表：位于程序映像中，不占堆，启动时不运行代码 |
| Go | `Meta_.Server.Host`、`Meta_.Server.Message` | 在 `init()` 中构建的结构体。类型为 `TypeInt32`、`CollectionMap`、…… |
| C++ | `com::my::company::Meta_::Server::host` | 常量初始化的对象，列表为 `std::span`：启动时不运行代码 |
| C | `gen·Meta_·Server·host`、`gen·Meta_·Server·Message` | `const` 结构体，列表是指针加数量：启动时不运行代码 |
| Swift | `com.my.company.Meta_.Server.host` | 不可变的 `Sendable` 类，惰性构建一次 |
| Dart | `gen/Meta_/Server.dart`：`host`、`Message` | 不可变的类，惰性构建 |
| Python | `com.my.company.Meta_.Server`：`host`、`Message` | 只读属性，列表为元组。snake_case 名字（`fixed_length`、`max_instances`） |

</details>

生成器把模型的类型与模型一起生成。它们不来自运行时库：运行时库始终只是运行时。

相关：[Packs](#packs)、[Pack Set](#pack-sets)、[连接](#connections)、[流](#streams)、[复用描述](#reusing-descriptions)、[编号表](#numbers-tables)、[自定义特性](#custom-attributes)。

<a id="hosts-on-microcontrollers"></a>
### 微控制器上的主机

C、C++、Rust 或 Go（TinyGo）主机可以在内存很少的机器上运行，例如没有操作系统的微控制器。运行时库把网络部分与序列化核心分开。因此，
小型主机只取用核心。你的代码在它自己的链路上搬运字节：UART、无线电，或它自己的网络协议栈。

<a id="the-core-and-the-network-part"></a>
#### 核心与网络部分

| 部分 | 包含什么 | 谁需要它 |
|:--|:--|:--|
| 核心 | 接收器和发送器、字符串、集合、生成代码的处理器、传输层的 `External` 接口 | 每个主机 |
| 网络部分 | 事件循环、TCP 及其服务器和客户端、UDP、WebSocket、中继、地址封禁 | 只有使用库中传输层的主机 |

对话逻辑不需要网络部分。它位于生成的代码和核心中：

- 按线路 ID 分发每个收到的 pack，
- Actor、它们的状态和分支，以及拒绝当前状态不允许的 pack，
- [角色与权限](#roles-and-rights)的检查。

生成的代码只通过 `External` 接触传输层。它在那里询问传输层是否打开、唤醒发送端，并报告故障或中止。因此，
你的代码放在 `External` 后面的任何链路都能运行完整的协议。

<a id="you-pay-only-for-what-the-description-uses"></a>
#### 只为描述用到的内容付出代价

生成器只为描述声明的内容编写代码，主机只得到它所用的那部分运行时库：

- 只有当 pack 有字符串字段时，pack 的生成代码才包含字符串代码。
- 在库的各种集合中，主机得到它的字段类型所需的那些，以及每个连接都用到的少数几种。
- 内置阶段和加密算法、保证送达、分组 Actor 和隧道，只有在描述用到它们时才会出现。
- 状态、Actor 实例、RPC 实例、函数组和阶段的计时器，只有在你声明它们时才会出现。
  没有声明状态的连接只得到一个最小的默认 Actor：`Actor0`。

<a id="three-ways-to-use-adhoc-on-a-small-host"></a>
#### 在小型主机上使用 AdHoc 的三种方式

1. **只做序列化。** 把 pack 写入字节数组，并从字节数组读取 pack，完全不需要连接。用这种方式存储 pack，
   或把它们放进你已有的帧格式中。
2. **在你自己的链路上运行连接。** 把生成的连接放到由你的代码实现的 `External` 上。你得到完整的对话逻辑、
   角色与权限，以及发送队列。
3. **运行时库的传输层。** 使用库中的 TCP、UDP 或 WebSocket。这种方式需要带套接字的操作系统。

<a id="only-serialization-a-pack-to-bytes-and-back"></a>
#### 只做序列化：pack 转为字节，再转回 pack

核心有一个虚拟发送器和一个虚拟接收器。它们在 pack 与字节数组之间搬运一个 pack 的字节，不需要连接。
这些字节先是 pack 的线路 ID，然后是它的字段。

| 语言 | 转为字节 | 从字节读取 |
|:--|:--|:--|
| C | `adhoc·connection·transmitter·Virtual`：`Virtual·new`、`set_bytes_src( pack·as_bytes_src )`、`Virtual·read` | `adhoc·connection·receiver·Virtual`：`Virtual·new( id_bytes )`、`set_bytes_dst( pack·as_bytes_dst, id )`、`Virtual·write`、`Virtual·error` |
| C++ | `transmitter::Virtual<S>`：`set_bytes_src( pack )`、`read( MutableBytes )` | `receiver::Virtual<D>`：`Virtual( id_bytes )`、`set_bytes_dst( pack, id )`、`write( Bytes )`、`take( )`、`error( )` |
| Rust | `transmitter::Virtual`：`new( )`、`set_bytes_src( pack )`、`read( &mut [u8] )`、`is_idle( )`、`reset( )` | `receiver::Virtual`：`new( id_bytes )`、`set_bytes_dst( pack, id )`、`write( &[u8] )`、`take( )`、`error( )` |

单独传送的 pack 用 1 个字节写它的线路 ID，因此把 `1` 作为 `id_bytes` 传入。不要使用连接接收器的 `ID_BYTES`。
在带 Actor 或头部的连接上，这个常量更大，因为 ID 还携带它们的位。

调用一次 `read` 会写入你的数组能容纳的字节数。数组必须能容纳一个 pack 最大的固定字段组，
这样任何大小的 pack 都能通过它。

<a id="a-connection-over-your-own-link"></a>
#### 在你自己的链路上运行连接

生成的连接不知道是什么在承载它的字节。你的传输层实现 `External`，你的循环搬运字节：

1. 创建生成的连接。
2. 为你的链路实现 `External`。有七个成员是必需的，其他成员有默认实现。
3. 把连接放到你的 `External` 上。
4. 当字节从链路到达时，把它们交给连接的接收器。
5. 当 `External` 收到调用 `wake_transmit` 时，从发送器读取字节，并通过链路发送它们。
6. 向连接报告链路的打开和关闭。

`External` 的七个必需成员是 `is_open`、`wake_transmit`、`abort`、`receive_timeout`、`set_receive_timeout`、
`transmit_timeout` 和 `set_transmit_timeout`。当 `is_open` 返回 false 时，连接拒绝每一次发送。在 C 中，
`External` 的表还有管理传输层生命周期的槽位，头文件把它们标为必需。

新连接的参数是它的发送队列大小，以 2 的幂表示，例如 `[SendQueue(8)]` 对应 `3`。在 C 和 Rust 中，
在你自己的链路上由你自己给出这个值。在 C++ 中，构造函数默认取 `[SendQueue]` 的值。

对发送器调用 `read` 返回：

- 正数：它写入的字节数，
- `0`：一个 pack 已经开始，正在等待更多空间，
- 负数：没有要发送的内容。

`External` 默认的 `deadline` 返回 `0`。这时连接不为阶段的等待计时，也不为 Actor 实例的截止时间计时。
如果你的描述使用 [`[ReceiveTimeout]`](#connection-timeouts-transmittimeout-and-receivetimeout)、`[Deadline]` 或 `[Idle]`，
就覆盖 `deadline`，并从你的计时器调用连接的 `on_deadline( now )`。

在 UART、RS-485 总线或无线电调制解调器上，还要在连接与链路之间放入成帧层。出现一个损坏的字节后，
这一层只丢失一个 pack。USB 和蓝牙不需要这一层（[串行链路与快速恢复：Framing](#serial-links-and-fast-recovery-framing)）。

<details>
<summary>C、C++ 和 Rust 中你自己的传输层的调用</summary>

| 步骤 | C | C++ | Rust |
|:--|:--|:--|:--|
| 创建连接 | `Connection·new( power_of_2 )`，或在你的程序的内存上调用 `Connection·init` | `Connection( power_of_2 )`，默认为 `[SendQueue]` 的值 | `Connection::new( power_of_2 )`，一个 `Arc<Connection>` |
| 接口 | `adhoc·Connection·External`：一张表 `adhoc·Connection·External·Vtbl` 和你的上下文。头文件未标为必需的槽位可以是 `NULL` | `org::unirail::AdHoc::Connection::External`：七个纯虚方法 | trait `External`：七个没有默认实现的方法 |
| 把连接放上去 | `Connection·set_ext_connection( conn, ext )`。它返回之前的传输层：释放它 | `conn->External( transport )`，`std::optional` 中的一个 `std::shared_ptr< const External >`。它返回之前的传输层 | `conn.set_ext_connection( Some( ext ) )` |
| 接收器和发送器 | 由你的程序创建：`adhoc·connection·receiver·Receiver·init` 或 `boxed`，使用来自生成的 `Receiver·init_host( conn )` 的主机和 `ID_BYTES`，以及 `adhoc·connection·transmitter·Transmitter·boxed( Connection·as_txhost( conn ) )`。然后是 `as_bytes_dst` 和 `as_bytes_src` | 连接的 `rx::Receiver` 和 `tx::Transmitter` | `conn.attach_bytes( keys )` 返回这两者 |
| 收到的字节 | `adhoc·BytesDst·on_bytes( dst, bytes, len )` | `on_bytes( Bytes )` | `on_bytes( &[u8] )` |
| 要发送的字节 | `adhoc·BytesSrc·read( src, buf, len )` | `read( MutableBytes )` | `read( &mut [u8] )` |
| 打开、关闭、事件 | `Connection·on_open`、`Connection·on_close`、`Connection·on_external_event( conn, event )` | `OnOpen( )`、`OnClose( )`、`OnExternalEvent( event )` | `on_open( )`、`on_close( )`、`on_external_event( event )` |

在 C++ 和 Rust 中，生成的连接文件在一段注释中描述了这些步骤。在 C 中，
生成的 `ConnectionTCP.c` 在 `attach` 中为 TCP 执行同样的步骤。

</details>

<a id="the-size-of-the-sending-queue-sendqueue"></a>
#### 发送队列的大小：`[SendQueue]`

发送队列的每个槽位存放一个 pack，因此连接的内存随槽位数增长。在小型主机上，在连接上声明一个小队列：

```csharp
[SendQueue(8)]
interface Link : Connects<Sensor, Gateway> { … }
```

- 生成器把这个数增大到下一个 2 的幂。界限是 2 和 1 048 576。
- 没有 `[SendQueue]` 时，队列容纳 128 个 pack（TypeScript 和 Dart 中为 32 个）。
- 队列满时，`send` 返回 false。
- 不要为罕见的成批 pack 加长队列：把这一批作为一个 pack 发送（[发送](#sending-the-transport-pulls-the-bytes)）。
- `[SendQueue]` 属于连接。写在 Actor 上时，AdHocAgent 拒绝它。

<a id="build-settings-for-a-small-target"></a>
#### 小型目标的构建设置

运行时库通过编译器和标准库识别平台。为小型目标构建时，你不需要宏。下面 C 的宏只改变默认值。

| 平台 | 运行时库做什么 |
|:--|:--|
| Windows、Linux、macOS 和其他 unix 系统 | 它使用操作系统的线程和锁。 |
| 没有操作系统 | 它在一个线程上运行：没有锁，用普通内存访问代替原子操作，没有线程局部数据。 |
| 把自己的锁提供给库的 RTOS | 它使用 RTOS 的锁。在 Cortex-M 上，遇到处理器不具备的原子操作时，它屏蔽中断。 |
| Cortex-M，或一个线程 | 它不填充到缓存行。 |

> [!WARNING]
> 在一个线程上，只从你的主循环使用连接。不要从第二个任务或中断中使用它，因为没有锁保护它的数据。

**C。** 编译核心时不带这些文件：

- `lib/network` 中的 `.c` 文件，`network/failure.c` 除外，
- `lib/adhoc/os_thread.c` 和 `lib/adhoc/os_time.c`，因为它们需要操作系统，
- 生成的 `ConnectionTCP` 文件和演示程序。

生成的代码包含 `lib/network` 中的两个头文件：

- `network/failure.h`，其代码在 `network/failure.c` 中，
- `network/TCP/external_connection/event.h`，只有类型、常量和内联函数。

库的 CMake 文件编译整个文件夹，因此使用你自己的文件列表。

如果平台不是 Windows、Linux、macOS 或其他 unix 系统，panic 会结束程序。panic 钩子得到消息，然后 `abort()` 停止程序。
因此，不链接 `setjmp`、`longjmp` 和栈展开器。你的代码在处理收到的 pack 时发生的 panic 不会回到接收过程。

| 宏 | 默认值 | 它改变什么 |
|:--|:--|:--|
| `ADHOC_STDIO` | 有操作系统时为 `1`，否则为 `0` | `0`：运行时只通过钩子 `adhoc·set_print_hook` 打印，接收错误和发送错误的默认处理器保持静默。在 C 库带有 `stderr` 的设备上设为 `1` |
| `ADHOC_OS_SYNC_PORT` | 无 | 你的 RTOS 的锁的头文件。有了它，库在 RTOS 的线程上运行 |
| `ADHOC_YIELD` | 处理器的暂停指令 | 把处理器让给另一个任务的调用，例如 `taskYIELD` |
| `ADHOC_IRQ_OFF( )`、`ADHOC_IRQ_ON( m )` | Cortex-M 上的 PRIMASK 掩码 | 用于处理器不具备的原子操作的中断掩码。PRIMASK 不能停止第二个内核，因此在那里提供你自己的掩码，例如在 RP2040 上 |

当 `ADHOC_STDIO` 为 `0` 时，接收和发送的错误保持静默。要看到它们，设置控制台处理器。它们通过钩子打印：

```c
adhoc·connection·receiver·on_error·set_rx_handler( adhoc·connection·receiver·on_error·rx_to_console );
adhoc·connection·transmitter·on_error·set_tx_handler( adhoc·connection·transmitter·on_error·tx_to_console );
```

<details>
<summary>RTOS 锁的移植</summary>

`ADHOC_OS_SYNC_PORT` 指定的头文件声明三个结构体：`adhoc·os·mutex`、`adhoc·os·condition` 和
`adhoc·os·rwlock`。你的代码为它们提供这些函数：

| 结构体 | 函数 |
|:--|:--|
| `adhoc·os·mutex` | `init`、`deinit`、`lock`、`unlock` |
| `adhoc·os·condition` | `init`、`deinit`、`wait`、`wait_ms`、`signal`、`broadcast` |
| `adhoc·os·rwlock` | `init`、`deinit`、`read_lock`、`read_unlock`、`write_lock`、`write_unlock` |

库自己添加 `new`、`drop` 和 `_unwind` 函数。在构建时给出头文件，例如
`-DADHOC_OS_SYNC_PORT="rtos_locks.h"`。在 RTOS 的线程上，编译器必须支持 `_Thread_local`。

</details>

核心使用 `malloc`、`calloc`、`aligned_alloc`、`free`、`abort`、`memcpy`、`memmove` 和 `strlen`。
它不需要 `printf`，也不需要时钟。

**C++。** 编译时不带 `lib/network`、不带 `lib/adhoc/thread.cpp`、不带生成的 `ConnectionTCP` 文件，也不带演示程序。
库的 CMake 文件编译整个文件夹，因此使用你自己的文件列表。
库需要 C++23 以及时钟 `std::chrono::steady_clock` 和 `std::chrono::system_clock`。

没有操作系统且 C++ 库没有线程时，库在一个线程上运行。`arm-none-eabi` 的 C++ 库就是一个例子。
如果你的 RTOS 的工具链为 C++ 库提供线程，运行时库就使用它们。

在小型目标上，不带异常构建：`-fno-exceptions -fno-rtti`。库通过编译器识别这种模式，错误变为 panic。
在这种模式下，网络引擎、保证送达、隧道和文件不可用。

| CMake 选项 | 默认值 | 它改变什么 |
|:--|:--|:--|
| `ADHOC_NO_EXCEPTIONS=ON` | `OFF` | 添加 `-fno-exceptions -fno-rtti` |
| `ADHOC_STACKTRACE=ON` | `OFF` | 故障打印中的调用跟踪：`std::stacktrace`，约 70 KB 代码。只有这个选项会添加跟踪 |

库通过 `operator new` 获取内存。不带异常时，提供你自己的全局 `operator new` 和 `operator delete`，
例如基于 `malloc`，在没有内存时调用 `AdHoc::panic`。libstdc++ 的 `operator new` 会抛出异常，并链接栈展开器。
用 `set_print_hook` 和 `set_panic_hook` 设置运行时的输出。panic 总是以 `std::abort` 结束。

`ADHOC_STDIO` 的作用与 C 中相同。它为 `0` 时，设置控制台处理器以看到错误：
`receiver::set_error_handler( receiver::OnErrorHandler::ToConsole::invoke )`，`transmitter` 中也同样设置。

**Rust。** 在目标 `target_os = "none"` 上，库自行去掉这些模块：网络、阶段和加密算法、保证送达、分组 Actor 和隧道。
它使用 `core` 和 `alloc`。你的程序提供：

- `#![no_std]`、`extern crate alloc;`、一个 `#[global_allocator]` 和一个 `#[panic_handler]`，
- 通过 `adhoc::sys::set_clock` 提供时钟，通过 `adhoc::sys::set_print` 提供输出。

在这个目标上，接收错误和发送错误的默认处理器保持静默。传输层默认的 `failure` 也保持静默。要看到错误，调用
`set_rx_handler( rx_to_console )` 和 `set_tx_handler( tx_to_console )`。它们通过 `set_print` 打印。

库的锁是自旋锁，它们不屏蔽中断。一个连接同一时间只在一个上下文中使用。Cortex-M0 没有原子的比较并交换，
在它上面使用带 `atomic-cas` 的目标，并自己提供 `__sync_*` 函数。这样的目标是你自己用 JSON 写的目标描述，
它需要 nightly Rust。主机生成的 `README.md` 给出小型目标的构建配置：`opt-level = "z"`、`lto = "fat"`、
`codegen-units = 1`、`panic = "abort"`。

**Go。** 用 TinyGo 构建主机。TinyGo 0.45 不能构建 Go 1.27 的标准库，因此为 TinyGo 把 `GOROOT` 设为 Go 1.26。
在没有操作系统的目标上（构建标签 `baremetal`），库不使用操作系统的文件，保证送达的日志保留在内存中。
接收错误和发送错误的默认处理器保持静默。要看到错误，把 `Receiver` 和 `Transmitter` 包中的 `Error_handler` 设为你自己的处理器。

**Swift。** 用 Embedded Swift 为没有操作系统的目标构建主机，例如 Cortex-M4 的 `armv7em-none-none-eabi`。
库通过 `os(none)` 识别这个目标，并自行去掉这些部分：网络、阶段和加密算法、文件和线程。用同一个目标编译库的 C 部分
（`lib_c`）。要把主机接到你的传输层，调用生成的连接的 `attach_bytes()`。它给出连接的接收器和发送器。你的程序提供：

- 函数 `posix_memalign`，Embedded Swift 通过它分配内存，
- 通过 `std.Instant.set_clock` 提供时钟，通过 `std.io.set_print` 提供输出。两者都接受一个 C 函数。

库在一个线程上运行，不使用锁。一个连接同一时间只在一个上下文中使用。接收错误和发送错误的默认处理器保持静默。
要看到错误，用你自己的处理器调用 `set_rx_handler` 和 `set_tx_handler`。在这个目标上，处理器得到错误的种类及其故障，
但没有文字。panic 也没有文字。

用 `-enable-experimental-feature Embedded -wmo -Osize` 构建。要在 Cortex-M4F 上使用硬件浮点，添加
`-Xcc -mfloat-abi=hard -Xcc -mfpu=fpv4-sp-d16`。Swift 编译器不能把每个数据项放进它自己的段，因此链接器保留整个模块的
类型信息。要去掉它，输出 LLVM IR（`-emit-ir`），用 `clang -Os -ffunction-sections -fdata-sections` 编译 IR，
并用 `--gc-sections` 链接。

**在 C、C++、Rust 和 Swift 中**，内置阶段（`[Zstd]`、`[ChaCha20]`、`[Envelope]`、`[Noise]`）使用运行时通过操作系统加载的原生库。
在没有操作系统的主机上，这些阶段不可用。

<a id="memory-and-code-size"></a>
#### 内存与代码大小

运行时在建立连接时以及最初的 pack 经过连接时进行少量分配。此后，发送和接收不再进行分配，
即使是大于 64 字节的 pack 也是如此。你自己的代码仍然可以分配内存，例如为它生成的字符串分配内存。
在 C 中，连接也可以位于你的程序的内存中：在一个静态块上调用 `Connection·init`。这时只分配它的发送队列。

<details>
<summary>Cortex-M4 上最小主机的大小</summary>

该主机有一个连接，它使用自己的传输层。传感器发送一个带三个 `float` 字段的 pack，采集器接收它。代码是整个映像的 `.text`
段和 `.rodata` 段。映像包含 AdHoc、C 库（在 C、C++ 和 Swift 中）以及一个搬运字节的小循环。1 KB 为 1 000 字节。
没有任何构建设置库的宏。

| 语言 | 构建 | 传感器 | 采集器 |
|:--|:--|:--|:--|
| C | GCC 15.2、`-Os`、newlib-nano | 14.8 KB | 16.7 KB |
| C++ | GCC 15.2、`-Os`、newlib-nano、`-fno-exceptions -fno-rtti` | 14.3 KB | 15.0 KB |
| Rust | nightly、`opt-level = "s"`、`lto = "fat"`、`panic = "abort"` | 7.4 KB | 10.1 KB |
| Swift | Embedded Swift 6.4.1、`-Osize`、GCC 15.2 链接器、newlib-nano | 27.2 KB | 29.1 KB |

</details>

<details>
<summary>每种 pack 所需的运行时库大小</summary>

用这张表估算运行时库在 Cortex-M4 上占用的闪存。这些数字不包括生成的代码、语言的标准库和你的程序。每台主机有一个连接，
它使用自己的传输层，一个 pack 经过这个连接。发送主机只发送，接收主机只接收。1 KB 为 1 000 字节。

| pack 包含什么 | C，发送 | C，接收 | C++，发送 | C++，接收 | Rust，发送 | Rust，接收 | Go，发送 | Go，接收 | Swift，发送 | Swift，接收 |
|:--|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|
| 三个 `float` 字段 | 5.8 KB | 6.8 KB | 5.8 KB | 6.0 KB | 4.7 KB | 6.6 KB | 5.9 KB | 9.3 KB | 18.2 KB | 19.4 KB |
| 两个第一行的 pack 和一个 `ushort` 字段 | 5.8 KB | 6.8 KB | 5.9 KB | 6.2 KB | 4.7 KB | 6.7 KB | 6.5 KB | 9.9 KB | 18.2 KB | 19.6 KB |
| 递归：三个 `float` 字段和一个自身类型的字段 | 6.3 KB | 7.0 KB | 6.4 KB | 6.1 KB | 5.0 KB | 7.1 KB | 6.4 KB | 9.8 KB | 18.3 KB | 19.5 KB |
| 三个 `float` 字段和一个 `string` 字段 | 9.0 KB | 10.9 KB | 8.7 KB | 9.2 KB | 8.8 KB | 11.3 KB | 9.4 KB | 13.2 KB | 22.4 KB | 24.0 KB |

同一批映像的其他部分：

- 生成的代码在 C 中占 3.4 到 4.7 KB，在 C++ 中占 3.8 到 4.8 KB，在 Rust 中占 1.2 到 2.3 KB，在 Go 中占 0.6 到 0.9 KB，
  在 Swift 中占 3.3 到 5.0 KB。
- 标准库在 C 中占 5.0 KB（newlib-nano），在 C++ 中占 3.5 到 3.9 KB，在 Rust 中占 0.6 到 1.1 KB，在 Go 中占 44 到 46 KB，
  在 Swift 中占 4.4 到 5.1 KB。在 Swift 中，接收 `string` 字段的主机占 12.9 KB：`String` 检查 UTF-8，并保存 UTF-16 码元的索引。

> [!NOTE]
> 在 Go 中，标准库的大部分是 Go 的运行时：垃圾回收器、类型信息和接口的比较。Cortex-M4 上的 Go 主机占 52 到 58 KB 闪存。
> 一个空的 TinyGo 程序占 7.3 KB。

C 和 C++ 使用 GCC 15.2，带 `-Os` 和 newlib-nano。Rust 使用 nightly，带 `opt-level = "s"`、`lto = "fat"` 和 `panic = "abort"`。
在 Rust 中，LTO 把库的代码和生成的代码混在一起。因此，Rust 的数字是估算值：库所占的份额来自一个不带 LTO 的构建。
Go 使用 TinyGo 0.45，带 `-opt=s` 和 `-panic=trap`，以及默认的垃圾回收器和调度器。TinyGo 0.45 不能构建 Go 1.27 的标准库。
为 TinyGo 把 `GOROOT` 设为 Go 1.26。Swift 使用 Embedded Swift 6.4.1，带 `-Osize`，IR 由 clang 带数据段编译，
并用 GCC 15.2 链接器和 newlib-nano 链接。在 Swift 中，库的泛型代码为每个使用它的类型各有一份副本。因此，库比在其他语言中更大。

</details>

---

<a id="connections"></a>
## 连接

*模型：项目 → 主机 → **连接** → Actor → 状态 → 分支 → pack → 字段*

**连接**是两台主机之间通信的静态定义。它是一条带类型的通道，承载这两台主机彼此发送的所有数据。每次 pack 交换、每次状态转移和每次 RPC 调用都声明在连接中。

本章介绍：

- 如何声明连接，
- 把连接绑定到主机对的规则，
- 如何从其他连接组合出连接，
- 连接在运行时是什么，
- 它的两个超时，
- 如何把连接放到整消息传输层上（[`[Compact]`](#whole-message-transports-compact)）。

[Actor、状态、分支](#actors-states-branches)说明连接*内部*有什么：Actor、状态和分支。

![上带是描述：左侧是主机 Client，右侧是主机 Server。一个方框连接它们：“interface Session : Connects<Client, Server>”，标注 L（第一个类型参数）和 R（第二个类型参数）。连接框内有水平泳道。它们展示连接自身的 Actor（Actor0）及其体内声明的状态、一个具名 Actor 和一个 RPC Actor。每条泳道有小的状态框。一个双向箭头标着“packs of both directions”。下带是一台主机上的运行时：一个标为 External 的传输层框。这个框列出 TCP、WebSocket、隧道端点、Close ()、Abort () 和两个超时。External (ext) / External (null) 把它连接到一个标为 Internal 的生成 Connection 框。这个框持有发送器、接收器和各 Actor。来自传输层的箭头把它的事件送入 OnExternalEvent (connection, event)。OnExternalEvent 先把每个事件交给各 Actor（1），再交给 Connection.OnEvent.handlers，即你的代码（2）。OnOpen () 和 OnClose () 每次网络连接各来一次。旁注：部署决定连接使用哪个端口或套接字。](docs/img/dev-11-connection-anatomy.zh-CN.svg)

<a id="what-a-connection-is"></a>
### 连接是什么

连接接口的体定义它的**协议流程**：在每个状态中哪一方可以发送哪些 pack，以及哪些 pack 把对话推进到另一个状态。你用[Actor、状态和分支](#actors-states-branches)来构建它。它们一起为每个 Actor 构成一台状态机。体只声明每一方发送什么。一方可以接收另一方在当前状态下可以发送的 pack。

连接不涉及套接字。部署决定连接拥有自己的端口，还是与其主机的其他连接共享端口。见[多路复用](#multiplexing)。

<a id="declaring-a-connection"></a>
### 声明连接

连接是一个 C# 接口，你把它直接声明在项目接口中。它的第一个基是 `org.unirail.Meta.Connects<L, R>`。第一个类型参数是**左侧**主机，第二个类型参数是**右侧**主机。两者都必须是主机（实现 `Host` 的 `struct` 类型）。分支使用这些左/右角色：分支说明由左侧主机还是右侧主机发送它的 pack。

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

这里 `Client`（左）发送 `Order`，`Server`（右）发送 `Receipt`。一台主机可以参与它需要的任意多个连接。连接可以承载项目中任意位置的 pack，也包括另一台主机体内的 pack。下面是一个真实例子，一台主机有多个连接。每个连接只有一个状态，没有转移：

<details>
<summary>示例：一台主机有多个连接</summary>

```csharp
interface TrialCommunicationActor : Connects<FrontendServer, TrialClient>{
    // 从 FrontendServer 发往 TrialClient
    [l____________<(Point3,
                         Root,
                         TrialClient.TrialClientPack)>]
    // 从 TrialClient 发往 FrontendServer
    [____________r<(Point3,
                         TrialClient.TrialClientPack)>]
    struct Start { }
}

interface CommunicationActor : Connects<FrontendServer, FullFeaturedClient>{
    // 从 FrontendServer 发往 FullFeaturedClient
    [l____________<(Point3,
                         Root,
                         TrialClient.TrialClientPack,
                         FullFeaturedClient.Login,
                         FullFeaturedClient.FullFeaturedClientPack)>]
    // 从 FullFeaturedClient 发往 FrontendServer
    [____________r<(Point3,
                         TrialClient.TrialClientPack,
                         FullFeaturedClient.FullFeaturedClientPack)>]
    struct Start { }
}
```

`TrialClient.TrialClientPack` 声明在 `TrialClient` 主机中。它也经过 `FrontendServer`-`FullFeaturedClient` 连接传送。

</details>

<a id="rules-for-declaring-a-connection"></a>
#### 声明连接的规则

| 规则                                                                                     | 否则 AdHocAgent 的做法                                                                                                            |
|:-----------------------------------------------------------------------------------------|:----------------------------------------------------------------------------------------------------------------------------------|
| 连接直接声明在项目接口中                                                                  | 错误：“The connection ... (...) is declared inside another declaration: declare it directly in the project.”                                  |
| `Connects<L, R>`（或 `VirtuallyConnects<L, R, PATH>`）是**第一个**基接口                   | 错误：“The connection ... (...) has `Connects<…>` after other bases: it goes first, the bases it is composed from follow it” |
| `L` 和 `R` 是主机                                                                        | C# 编译器拒绝这些类型参数                                                                                                          |
| 连接（虚拟连接除外）至少有一个 Actor，且该 Actor 至少有一个状态                              | 错误：“The connection ... (...) has no state: declare at least one in its body.”见[Actor、状态、分支](#actors-states-branches)                        |
| 根项目至少有一个连接                                                                      | 错误（退出码 45）：“The description declares no connection, so there is nothing to generate.”                                                             |
| 两台主机之间至多有一条物理连接和一条虚拟连接                                              | 错误，见下一节                                                                                                                      |

```csharp
public interface Shop
{
    struct Server : Host
    {
        interface Admin : Connects<Client, Server> { }            // ✗ 位于主机之内：错误
    }

    interface Session : Chat.Talk, Connects<Client, Server> { }    // ✗ Connects<> 在另一个基接口之后：错误

    interface Session : Connects<Client, Server>, Chat.Talk { }    // ✓ Connects<> 在最前，直接位于项目中
}
```

连接的体可以包含：

* 状态：带分支特性的空 `struct`，
* Actor 和 RPC 方法，见[Actor、状态、分支](#actors-states-branches)和[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)，
* 头部 pack：实现 `HeaderFor<...>` 的类，见[用 pack 构建 pack](#building-packs-from-packs)，
* `Resumable<HOST, PACKS>` 接口。你**只能**在这里声明它们，见[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)，
* 作为接口的状态修改器和 Actor 修改器。

AdHocAgent 拒绝连接体中的所有其他声明（退出码 22）：

| 声明 | 错误 |
|:--|:--|
| 不是头部的类，例如普通 pack 或 `class X : Modify<SomeHeader>` | “The class '...' (...) is declared inside the connection .... Inside a connection a class is a header only (`class X : HeaderFor<Pack>`): move '...' out of the connection body.” |
| 枚举 | “The enum '...' (...) is declared inside the connection .... Move it out of the connection body.” |
| 不是状态的 struct | “'...' (...) is declared inside the connection ...: a connection body holds its actors, states and RPC methods only. Move '...' out of it.” |

把 pack 声明在连接之外，并从它的分支中引用它们：

```csharp
interface Session : Connects<Client, Server>
{
    class Order { long id; }       // ✗ pack 位于连接体中：错误（退出码 22）

    [l____________<Order>]
    struct Open { }
}

class Order { long id; }           // ✓ pack 位于项目中（或主机中）……

interface Session : Connects<Client, Server>
{
    [l____________<Order>]         // ……只从分支中引用
    struct Open { }
}
```

<a id="one-connection-per-pair-of-hosts"></a>
### 每对主机一条连接

两台主机之间可以有**至多**一条物理的 `Connects<>` 和**至多**一条虚拟的 [`VirtuallyConnects<>`](#virtual-connections-and-relays)，主机顺序任意。`Connects<A, B>` 和 `Connects<B, A>` 连接的是同一对。同一对之间同一种类的第二条连接是错误：

> The hosts A and B are joined by more than one physical connection: ... A pair of hosts may be joined by at most one physical and one
> virtual connection, in either host order.

每种一条连接总是够用：

- 它在**两个**方向上承载 pack。
- 任意多个 Actor 可以同时在它之上进行独立的对话。
- 虚拟连接已经在其路径上承载多达 `MaxTunnels` 条并发隧道。因此，你永远不需要在同一对主机之间声明平行的隧道。见[虚拟连接与中继](#virtual-connections-and-relays)。

```csharp
interface Orders   : Connects<Client, Server> { /* ... */ }
interface Payments : Connects<Server, Client> { /* ... */ }   // ✗ 同一对主机，顺序相反：错误

interface Session : Connects<Client, Server>                  // ✓ 一条连接，每段对话一个 Actor
{
    interface Orders   : Actor { /* ... */ }
    interface Payments : Actor { /* ... */ }
}
```

同一对主机的一条物理连接和一条虚拟连接是两条不同的路，而不是重复。两个参与者直接对话，或经由第三个参与者对话（[路由上多处出现的同一主机类型](#a-host-type-at-several-places-of-the-route)）：

```csharp
interface Link    : Connects<Participant, Participant> { /* ... */ }                       // ✓ 直接
interface Relayed : VirtuallyConnects<Participant, Participant, Participant> { /* ... */ } // ✓ 经由一个中继的参与者
```

<a id="connecting-two-hosts-of-one-type"></a>
### 连接同一类型的两台主机

主机是程序的一种**类型**，不是一个进程。有时同一类型的两台主机必须彼此对话。例如：复制其他消息代理数据的消息代理、使用 gossip 协议的集群节点、网状网络中的对端。为此，声明一条两侧都是该类型的连接：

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

生成器只生成一次该类型的代码。这份代码持有连接的**两端**：

- 它发送并接收连接承载的每个 pack。
- 每台状态机都运行其左侧分支和右侧分支。
- 它调用并应答每个 RPC。

每个套接字仍然有呼叫方和接受方。**拨号**的主机是**左侧**。**接受**的主机是**右侧**。声明给左侧的 pack 由呼叫方发送，由接受方接收。右侧的 pack 则相反。因此，状态机、RPC 角色和头部方向都保持其含义。在例子中，拨号的消息代理发送 `Append`，接受的消息代理以 `Ack` 应答。

在运行时，生成的代码只了解一件事：Actor 实例 id 空间的哪一半属于自己。拨号的主机取左半，接受的主机取右半。因此，同一套接字两端在同一时刻创建的实例绝不会得到相同的 id。这在套接字连接时决定一次。每个 pack 不增加任何内容。

![两个进程框。两个进程运行主机 Broker 的同一份生成模块。左进程标注“dialed → Left side”，右进程标注“accepted → Right side”。一个套接字连接它们。Append 从左进程到右进程，Ack 返回。每个进程下方有一条 Actor 实例 id 空间的横条，分成两半。左进程用左半，右进程用右半。附注：这在套接字连接时决定一次，每个 pack 不增加任何内容。](docs/img/dev-11-two-hosts-one-type.zh-CN.svg)

规则与结果：

* `Connects<X, X>` **不是**程序与自身的连接。它通过两者之间的套接字连接主机类型 `X` 的两个**不同实例**。这是两个进程，通常在两台计算机上，每个进程运行同一份生成代码。
* `Connects<X, X>` 是 `(X, X)` 这对的唯一连接。
* **不要**只为呼叫的一侧再建一个主机类型（`BrokerPeer`）。那会为一个程序生成两个模块。它们生成的类同名，所以你无法同时加载它们。
* 虚拟连接也可以连接同一类型的两台主机。`VirtuallyConnects<Peer, Peer, Relay>` 连接只能经由中继相互到达的对端。隧道经同一种物理链路，从一台主机到达同一类型的另一台主机：`Peer → Relay → Peer`，两次经过 `PeerToRelay`。这里也一样，打开隧道的一侧是左侧。见[虚拟连接与中继](#virtual-connections-and-relays)。
* **两台主机可能同时打开同一条隧道。** 这时两台主机都得到 `THIS_CONNECT`，两台主机都取 Actor 实例 id 的左半部分。因此，两个不同的实例可能得到同一个 id。运行时无法确定哪一端是哪一端。你的应用可以根据两端都知道的值确定：自己的地址，以及对端的地址 `tunnel_id`。在同一类型两台主机之间、`MaxTunnels` 大于 1 的虚拟连接上，于启动时设置函数 `side( tunnel_id, carrier )`。把它设置在生成的 `Tunnel` 类型上。这个函数返回该隧道的 `remote`：`false` 为左侧，`true` 为右侧。它在两端必须给出不同的答案：

  ```java
  // Java、C#：静态字段。地址较小的一端为左侧
  Connection.Tunnel.side = ( tunnel_id, carrier ) -> my_address > tunnel_id;
  ```

  运行时为每条新隧道调用这个函数一次。这发生在本端打开隧道时，或者对端的第一帧先到时。因此，按规则为左侧的主机在两种情况下都仍是左侧。这个函数不给每个 pack 增加任何工作。如果你不设置它，由连接事件选择一侧。

  **隧道可以在中继主机本身结束**：它的路由器返回 `dst.here()`，见[中继主机上：Relay 及其路由器](#on-a-relay-host-the-relay-and-its-router)。这样的隧道不经过任何重新设置密钥的中继。因此，两端看到同一个 `tunnel_id`。在两端，都给这条隧道使用中继主机的路由器留给自己的那个号码。例如，中继 `R` 打开 `Tunnel.of( R, link_to_B )`，`B` 在 `R` 上应答。这时在 `R` 处，`tunnel_id` 是 `R` 自己的地址，而不是对端。因此，上面的规则必须从承载连接取对端：

  ```java
  // ✗ 在 R 处 tunnel_id == my_address：两端都回答 false，都是左侧
  Connection.Tunnel.side = ( tunnel_id, carrier ) -> my_address > tunnel_id;
  // ✓ 通往中继主机的隧道，其对端是承载连接另一端的主机
  Connection.Tunnel.side = ( tunnel_id, carrier ) -> my_address > ( tunnel_id == my_address ? peer_of( carrier ) : tunnel_id );
  ```

  `peer_of` 是你自己的查找。它给出承载连接另一端的主机在该连接上告知的地址，例如在 hello pack 中。如果你用 `B` 的号码打开隧道（`Tunnel.of( B, link_to_B )`），隧道就会失效。`B` 以 `B` 应答，`R` 的路由器把应答发往 `B`：沿它来的那条连接返回。

  | 语言 | 设置方式 |
  |:--|:--|
  | C#、Java | 静态字段 `Connection.Tunnel.side`。`null`：未设置 |
  | TypeScript | 静态字段 `Tunnel.side`。`undefined`：未设置 |
  | Dart | 静态字段 `Connection_Tunnel.side`。`null`：未设置 |
  | Go | `Connection_Tunnel_side( fn )`。`nil`：未设置。`carrier` 是连接的 `Tunnels_<VirtualConnection>` |
  | Rust | `Tunnel::side( f )`：在第一个连接之前设置一次。第二次调用不改变任何东西 |
  | Swift | `Tunnel.side( f )`。`nil`：未设置 |
  | C++ | `Tunnel::side( fn )`。空：未设置 |
  | C | `gen·<VirtualConnection>·Tunnel·side( fn, ctx )`，在第一个连接之前设置。`fn( tunnel_id, carrier, ctx )`。`NULL`：未设置 |
  | Python | `Tunnel.side( fn )`。`None`：未设置。如果 `fn` 抛出异常，运行时报告它，隧道取左侧 |
* 同一类型两台主机之间连接上的 trim 端点 `IfSendingFrom<Host, Connection>` 指名两段链路，见[Trims](#trims)。在多路复用端口上，这样的连接以共享主机所属类型的字节打开，见[多路复用](#multiplexing)。
* **一个状态里，每个 pack 只有一种含义。** 每一端都接收两侧发送的内容。它只凭 pack 的 id 找到 pack，而不是凭发送者。因此，在同一个状态里，一个 pack 不能既是来自左侧的转移，又是来自右侧的停留。AdHocAgent 拒绝这样的状态，并指出该 pack。给每种含义各自的 pack：一个停留的请求，以及一个结束该状态的 pack。

```csharp
interface Mesh : Connects<Node, Node>
{
    interface Call : Actor
    {
        int Actor.MaxActiveInstances => 1;

        [L____________<Talking, Node.Ring>]
        struct Start { }

        [____________r<Node.HangupRequest>]   // 右侧请求
        [L____________<End, Node.Hangup>]     // 左侧结束；在这里写 [____________r<Node.Hangup>] 会被拒绝
        struct Talking { }
    }
}
```

<a id="composing-connections-and-swaphosts"></a>
### 组合连接与 SwapHosts

连接可以取用另一条连接的状态，这样你不必再写一遍。通常，来源是导入项目的连接。[复用描述](#reusing-descriptions)说明如何导入项目：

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

        // Guest 扮演 Member 的角色：它是左侧主机，就像 Member 在 Talk 中那样。
        interface GuestTalk : Connects<Guest, Chat.Hub>, Chat.Talk
        {
            [l____________<Command>]
            struct Commands { }
        }

        // 这里 Hub 是左侧（LEFT）主机：SwapHosts 把 Talk 调转方向，因此 Hub 仍然负责应答，而 Bot 扮演 Member。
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
<summary>导入的项目 Chat.cs</summary>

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

`GuestTalk` 得到 `Talk` 的状态 `Chatting` 的副本，位于它自己的状态 `Commands` 旁边。`Guest` 发送 `Say` 和 `Command`，`Hub` 发送 `Seen`。`BotTalk` 得到两侧互换后的同一状态。`Hub`（现在是左侧）发送 `Seen`，`Bot`（右侧）发送 `Say` 和 `Command`。

组合的形式：

| 形式                                                      | 写在哪里                                                           | 效果                                                                                                          |
|:----------------------------------------------------------|:-------------------------------------------------------------------|:--------------------------------------------------------------------------------------------------------------|
| 一条基连接，`interface C : Connects<L, R>, Base`           | 基类列表中，`Connects<>` 之后                                          | `Base` 自身 Actor 的状态（直接声明在其体内的状态）被复制进 `C` 自身的 Actor                                       |
| `SwapHosts<Base>`                                         | 作为连接文档注释中的 `<see cref='SwapHosts{Base}'/>`                | 同样的复制，但每个被复制状态的左、右分支互换                                                                     |
| 另一条连接的一个状态                                       | 作为连接文档注释中的 `<see cref='Base.State'/>`                     | 只复制那个状态                                                                                                 |
| `X<Base.State>`                                           | 基类列表中，在它要移除的基之后                                          | 排除那个被复制的状态                                                                                           |
| `<see cref='Base.State'/>-`                               | 连接的文档注释中                                                     | 同样排除那个被复制的状态：文档注释在基类列表之后读取 |

规则：

* `Connects<>` 仍是第一个基。连接由之组合的基跟在它后面。如果你把 `Connects<>` 写在它们之后，AdHocAgent 停止：“The connection … has `Connects<…>` after other bases: it goes first”。
* AdHocAgent 只复制基自身 Actor 的状态。它不复制基的具名 Actor 和 RPC 方法。在组合连接自身中声明它们。
* 组合连接不需要自己的状态：被复制的状态就是它的状态。你可以把基声明在任何位置：本项目中、组合连接之前或之后，或某个被扩展的项目中。
* 被复制的状态和连接自己的状态组成一个 Actor。因此，它们合起来必须是一台有效的状态机：所有状态都独立，或一条相互链接的状态链。见[Actor、状态、分支](#actors-states-branches)。
* 每对主机一条连接的规则也适用：组合连接所连接的那对主机，不能再由其他连接连接。

组合得到的是另一条连接，位于另一对主机之间。要更改已有连接本身，写一个连接修改器：`Modify<Connection>` 或 `Modify<TargetConnection, L, R>`（见[用于连接的 Modify<>](#modify-for-connections)）。连接修改器可以做以下更改：

- 添加 Actor、RPC 方法和状态，
- 移除状态，
- 替换连接的特性，
- 给连接别的主机。

要在其他主机之间也使用某条连接的状态机，像上面那样从它组合一条你自己的连接。[复用描述](#reusing-descriptions)说明如何在项目上用 `_<Connection>` 加入整条导入的连接。

<a id="the-connection-at-runtime"></a>
### 运行时的连接

对于每个连接，它的每个主机都得到一个生成的 `Connection` 类，所有语言中都一样。这个类的命名空间以该连接命名：上面的 `Session` 对应 `com.example.shop.Session.Connection`。**会话（session）** 是这个类的一个存活实例：两个运行中主机之间的一场对话。会话之下的网络连接只是它的传输层。使用 [`[Resumable]`](#sessions-guaranteed-delivery-udp) 时，会话在套接字丢失之后继续。

运行时把一个存活的连接分成两半：

| 半部         | 由谁提供                                                        | 是什么                                                                                                                      |
|:-------------|:----------------------------------------------------------------|:----------------------------------------------------------------------------------------------------------------------------|
| **External** | 传输层：TCP 或 WebSocket 连接、隧道端点，或你自己的链路（[微控制器上的主机](#hosts-on-microcontrollers)） | 搬运字节。它知道 `IsOpen`、`Close()`、`Abort()` 和两个超时                                                                    |
| **Internal** | 生成的 `Connection`                                             | 提供待发送的字节（它的发送器），并接收收到的字节（它的接收器）。它拥有各 Actor，并得到各事件                                      |

生成的 `Connection` 有一个无参构造函数。`External(ext)` 把它放到一个传输层上，并返回它之前所在的传输层。`External(null)` 把它从传输层上移除。在多路复用器的共享主机上，这会把它归还给池。[多路复用](#multiplexing)说明在各语言中如何连接服务器、客户端和多路复用端口。

**事件。** 传输层通过 `OnExternalEvent(connection, event)` 报告它的事件。生成的代码先把每个事件交给各 Actor，然后交给你的处理器。connect 事件把各 Actor 置入它们的起始状态。因此，处理器发出的 pack 让它们从那里继续推进。在 C# 中，你这样订阅：

```csharp
com.example.shop.Session.Connection.OnEvent.handlers += (conn, e) =>
    org.unirail.Network.TCP.onEventPrintConsole(conn.ext_connection, e);
```

除了详细事件之外，`OnOpen()` 和 `OnClose()` 对会话的每个网络连接恰好各来一次。它们总是轮流出现：

- 连接可以使用时，来 `OnOpen`（对 WebSocket 而言，在升级完成之后）。
- 会话离开连接时，来 `OnClose`，无论是什么结束了连接。

没有 `[Resumable]` 时，一个会话只有一个网络连接，因此这一对事件每个会话各来一次。可恢复的会话丢失套接字并被挂起时，得到 `OnClose`。它在继续使用的套接字上再次得到 `OnOpen`。close **事件**只在会话结束时到达它的各 Actor 一次。见[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)。

这两个钩子在生成的类里都有供你的代码使用的注入点。[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime) 说明如何为每个连接保存你自己的状态，以及如何释放它。

| 事件                                            | 含义                                                                                            |
|:------------------------------------------------|:------------------------------------------------------------------------------------------------|
| `THIS_CONNECT` / `REMOTE_CONNECT`               | 本端已连接 / 对端连接到了本端                                                                     |
| `THIS_CLOSE_GRACEFUL` / `REMOTE_CLOSE_GRACEFUL` | 本端 / 对端在队列变空之后有序关闭连接                                                             |
| `THIS_CLOSE_ABRUPTLY` / `REMOTE_CLOSE_ABRUPTLY` | 本端 / 对端突然停止连接（中止、重置、套接字错误） |
| `TRANSMIT_TIMEOUT` / `RECEIVE_TIMEOUT`          | 一个[连接超时](#connection-timeouts-transmittimeout-and-receivetimeout)到期                       |
| `WEBSOCKET_...`                                 | 同上，以及 WebSocket 传输层上特有的事件（握手失败、ping、pong） |

这些事件是标志位，因此辅助方法判断类别：`IsConnect()`、`IsClose()`、`IsReady()`、`IsRemote()`、`IsThis()`、`IsGraceful()`、`IsAbrupt()`、`IsTimeout()` 等等。**问一个事件它是什么。不要把它与某个具名事件作比较。** 一条连接按以下顺序得到事件：

```
CONNECT   [READY]   { PING | PONG | EMPTY_FRAME }*   [HANDSHAKE_FAILURE | PROTOCOL_ERROR]   [CLOSING]   CLOSE
```

- `IsConnect()`：新的套接字。它每个套接字来一次，最先到来，所有传输层都一样。处理器此刻发送的 pack，在裸套接字上立即发出。在 WebSocket 上，这个 pack 等待升级完成。因此，用 `IsConnect()` 写的处理器在两种传输层上都能工作。
- `IsReady()`：WebSocket 升级已完成（`WEBSOCKET_THIS_CONNECT`、`WEBSOCKET_REMOTE_CONNECTED`）。裸套接字从不发出这个事件。按名字等待 `WEBSOCKET_REMOTE_CONNECTED` 的处理器，在同一连接经由裸套接字到来时什么也得不到。
- `IsClose()`：结束。它每条连接来一次，最后到来，无论是什么结束了连接。超时是这些原因之一。

所有运行时都有同样的辅助方法，形式随语言而定。Java 没有扩展方法，所以 Java 的辅助方法是静态的：

<details>
<summary>各语言的事件辅助方法</summary>

| 语言       | 新连接                                                            | 其余的，同样的写法                               |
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

**连接如何结束。**

* **优雅关闭**：在传输层上调用 `Close()`，或状态机进入 `Close` 状态。连接不再接受新 pack，队列变空，然后连接关闭。
* **中止**：`Abort()`。这是硬性停止，缓冲的数据可能丢失。
* **丢失**：套接字错误、消失的对端，或你的代码以 0 应答的超时（默认值，见[下文](#connection-timeouts-transmittimeout-and-receivetimeout)）。如果当前状态或连接有 `[Resumable(seconds)]`，会话被**挂起**，并等待它的对端。否则，会话随连接一起结束。

你的代码发起的优雅关闭和中止总是结束会话。见[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)。

`End` 状态结束一对 Actor，并让连接为其他 Actor 保持打开。`Close` 关闭连接。见[Actor、状态、分支](#actors-states-branches)。虚拟连接与物理连接一样，以同样的事件和同样的 `OnClose()` 结束，见[虚拟连接与中继](#virtual-connections-and-relays)。监听主机接受的每个连接都可以加密。你声明在连接上的变换链包裹连接承载的所有数据。见[变换链](#transform-chains)。

<a id="connection-timeouts-transmittimeout-and-receivetimeout"></a>
### 连接超时：TransmitTimeout 与 ReceiveTimeout

有三个限制说明连接可以停滞多久。三个限制都以**秒**为单位：

* 写在**连接**上的 `[ReceiveTimeout(seconds)]` 设置**链路**。它是对端在套接字上最多可以沉默多久。
* 写在**状态**上的 `[ReceiveTimeout(seconds)]` 设置**阶段**。它是本端在该状态中等待对端的一个 pack 最多等多久。
* 写在**状态**上的 `[TransmitTimeout(seconds)]` 是对端最多可以花多长时间来接受本端写出的字节。

两个 `[ReceiveTimeout]` 限制是不同的：

- 链路告诉你对端已不在。例如，它的进程停止了，它的网络出了故障，或者 NAT 忘了这个连接。
- 阶段告诉你对端还在，但它在这个状态里没有做协议期望它做的事。

一个连接在整个会话中有一个链路限制。在任一时刻，它还有最后进入的那个状态的阶段限制。

```csharp
[ReceiveTimeout(30)]                                        // 链路：在套接字上沉默 30 秒的对端已不在
interface Chat : Connects<Client, Server> { /* ... */ }
```

AdHoc 的 `Communication` 连接的这段节选展示了阶段：

```csharp
/// <summary>阶段 1：初始状态。Agent（左侧主机）必须发送它的 `Version`，
/// 这会让状态机转移到 `VersionMatching` 状态。</summary>
[TransmitTimeout(12)]                                       // 为这个状态设置 12 秒的超时。
[L____________ /*ÿ*/<VersionMatching, Agent.Version>/*ÿ*/] /*ÿ*/ // 主导方 L→R：发送 Version，转移到 VersionMatching。
struct Start /*ÿ*/{ }

// ...

/// <summary>阶段 6：Server 处理项目，然后从 `Info_Result` Pack Set 发送最终响应并退出。
/// 工作期间它用 `Progress` 报告自己正在做什么，次数不限，状态保持不变。</summary>
[ReceiveTimeout(600)]
[____________R /*ÿ*/<Close, Info_Result>/*ÿ*/] /*ÿ*/
[____________r<Server.Progress>/*Ā*/]
struct Project /*Ą*/{ }
```

在 `Project` 中，Agent 最多等待 600 秒来获取结果。Server 发来的每个 `Progress` pack 都会让等待重新开始。

|              | 链路：连接上的 `[ReceiveTimeout]`                                 | 阶段：状态上的 `[ReceiveTimeout]`                                          | 状态上的 `[TransmitTimeout]`                     |
|:-------------|:-----------------------------------------------------------------|:---------------------------------------------------------------------------|:-------------------------------------------------|
| 何时设置     | 每个会话一次，在会话打开时，由在该连接上接收任何内容的一方设置       | 进入状态时，由在该状态中接收 pack 的一方设置                                  | 进入状态时，由在该状态中发送 pack 的一方设置       |
| 缺省时       | 60 秒                                                            | 无限制                                                                      | 60 秒                                            |
| 由什么重新计时 | 到达的任何字节，`Pulse_` 也算                                   | 对端给任何 Actor 的一个 pack，被 Actor 丢弃的 pack 也算。服务 pack（`Pulse_` 或 `Resumable` 的 pack）不算 | 对端每次接受已写出的字节 |
| 到期时       | `OnReceiveTimeout()`                                             | `OnReceiveTimeout()`                                                        | `OnTransmitTimeout()`                            |

在上面的 `Start` 中，Agent 发送。因此，Agent 得到 12 秒的发送限制。Server 在 `Start` 中接收，它没有阶段限制。但 Server 的链路限制仍然有效。

阶段在进入其状态时开始。一个状态从不改变的 Actor（见
[链或函数组](#chain-or-function-group-the-two-shapes-of-an-actor)）从不进入状态。因此，它的状态没有阶段限制。

![一条连接上两个接收超时的时间线。上方是声明。连接上的 [ReceiveTimeout(15)] 是链路：任何字节都会让它重新计时，Pulse_ 也一样。状态 Waiting 上的 [ReceiveTimeout(20)] 是阶段：只有对端的 pack 才会让它重新计时。线路在 0 秒时承载一个 Question。之后，线路只在 5、10、15、20 秒时承载 Pulse_。在 15 秒的三分之一内什么都没说的每一方都发送 Pulse_。拨号的一方如果在这段时间的一半内什么都没说，也会回答它听到的 Pulse_。链路泳道在每个 Pulse_ 处重新计时。只要对端还在，它就不会到期。已不在的对端在 15 秒内被发现。阶段泳道从 0 秒走到 20 秒，穿过 Pulse_ 标记，这些标记不让它重新计时。在 20 秒时，询问 OnReceiveTimeout()。回答 0 会让连接作为接收超时关闭。](docs/img/dev-11-receive-timeouts.zh-CN.svg)

<a id="pulse_-the-line-that-is-not-silent"></a>
#### Pulse_：不会沉默的线路

服务 pack `Pulse_` 在对端还在时让空闲的链路保持存活。生成器把 `Pulse_` 加入每个带 TCP 或 WebSocket 连接的项目。它的线路 ID 为 255。你的代码不声明它，也不处理它。

不承载 pack 的线路并不总是死掉的线路。对端可能没有要发送的东西。没有 `Pulse_` 时，这种线路的链路会到期，但对端其实还在。

- **谁说它。** 在链路 `[ReceiveTimeout]` 的三分之一时间内什么都没发送的一方会发送 `Pulse_`。这对两方都适用：拨号的一方和接受连接的一方。原因是：一直在说话的对端也必须听到另一方。
  **拨号**的一方如果在这段时间的一半内什么都没说，还会回答它听到的 `Pulse_`。因此，在空闲的线路上，每个方向各走一个 `Pulse_`。你的代码不需要为此设置计时器。浏览器客户端的运行时每秒检查一次沉默。
- **它的代价。** 一个字节，而且只在空闲的线路上。承载 pack 的线路上没有 `Pulse_`。
- **你的代码看到什么。** 什么都看不到。运行时从不把 `Pulse_` 交给你的处理器。在以下时候不发送 `Pulse_`：
  - 会话开始之前（例如 WebSocket 升级期间），
  - `Resumable` 会话的两方达成一致之前，
  - 优雅关闭期间。

  `Pulse_` 从不被写入日志。
- **多快发现已不在的对端。** 在链路的 `[ReceiveTimeout]` 时间之内。大多数运行时在循环的每个节拍检查一次沉默。一个节拍默认是 5 秒。因此，把链路设为 15 秒或以上。
- **它在哪里不发。** `[UDP]` 连接在它的数据报头部里保持链路存活（[UDP 连接](#udp-connections)）。
  每一方在链路 `[ReceiveTimeout]` 的三分之一时间内什么都没发送时，就发送一次 keepalive。虚拟连接使用其承载连接的套接字，它的链路就是承载连接的链路。`VirtuallyConnects` 上的 `[ReceiveTimeout]` 什么也不限制，agent 会显示一条警告。

阶段在所有连接上都一样：TCP、WebSocket、`[UDP]` 和虚拟连接。只有对端的 pack 会让它重新开始。`Pulse_` 和 `[UDP]` 的 keepalive
都不会让它重新开始。

**限制到期时会发生什么。** 首先，传输层询问连接还要再等多久。为此，它调用 `OnReceiveTimeout()` 或 `OnTransmitTimeout()`。生成的默认实现回答 0。得到这个回答时，传输层按丢失关闭连接（因此可恢复的会话会被挂起）。你的代码可以返回它还要等待的毫秒数。它也可以返回 `int.MaxValue`，表示这次不设限制。

链路不需要你自己的心跳：`Pulse_` 就是心跳。当前状态在它的注入点 `OnTimeout Receiver` 和 `OnTimeout Transmitter` 得到超时事件。见
[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)。

**把阶段和发送限制写在连接自己的状态上。** 这些是直接声明在连接体里的状态（连接自己的 Actor，即 `Actor0`）。如果你把它们写在另一个 Actor 的状态上，agent 会显示一条警告。原因是：该值仍然作用于整个连接，并且由最后进入状态的实例设置。要限制**单个** Actor 实例，改用 `[Deadline(seconds)]` 和 `[Idle(seconds)]`。这样连接及其其他 Actor 会继续运行。见
[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)。

```csharp
interface Link : Connects<Client, Server>
{
    [TransmitTimeout(5)]                 // ✓ Actor0 的状态：整个连接的限制，正如本意
    [L____________<Ready, Hello>]
    struct Start { }

    [_____lr_____<Beat>]
    struct Ready { }

    interface Upload : Actor
    {
        int Actor.MaxActiveInstances => UNLIMITED;

        [L____________<Waiting, Blob>]
        struct Start { }

        [ReceiveTimeout(10)]             // ✗ 警告：它仍会限制整个连接
        [Idle(10)]                       // ✓ 只结束这个 Upload 实例；连接继续存活
        [____________R<End, BlobAck>]
        struct Waiting { }
    }
}
```

|                  | 连接上的 `[ReceiveTimeout]` | 状态上的 `[TransmitTimeout]` / `[ReceiveTimeout]` | `[Deadline]` / `[Idle]`                          |
|:-----------------|:----------------------------|:-------------------------------------------------|:-------------------------------------------------|
| 作用范围         | 整个连接                    | 整个连接                                          | 一个 Actor 实例                                  |
| 由什么设置       | 会话开始                    | 被进入的状态（以最后一个为准）                    | 实例进入状态时 / 它的 pack                       |
| 到期时           | 连接关闭（或按丢失被挂起）  | 连接关闭（或按丢失被挂起）                        | 实例结束。连接继续运行                           |
| 写在哪里         | 连接                        | 连接自己的 Actor 的状态                           | 任意 Actor 的状态（`[Idle]` 也可写在 Actor 上） |

相关：[主机、语言、生成的代码](#hosts-languages-generated-code)、[Actor、状态、分支](#actors-states-branches)、
[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)、[虚拟连接与中继](#virtual-connections-and-relays)、
[多路复用](#multiplexing)、[复用描述](#reusing-descriptions)。

<a id="serial-links-and-fast-recovery-framing"></a>
### 串行链路与快速恢复：Framing

针对可能损坏字节的链路，运行时提供**成帧层（framing layer）**。它是一对位于生成的连接与字节流之间的类。

TCP、WebSocket 和隧道会把连接的字节完整且按正确顺序送达。UART、RS-485 总线或无线电调制解调器交付的是裸字节流。在这样的链路上，字节可能丢失、被改变或多出来。AdHoc 的 pack 自身不带长度，也不带标记。没有成帧层时，一个损坏的字节就会让接收器与其后的所有 pack 失去同步。

| 类                               | 端        | 它做什么                                                                                              |
|:---------------------------------|:----------|:------------------------------------------------------------------------------------------------------|
| `Connection.Transmitter.Framing` | 发送      | 把每个 pack 包进一帧：标记 `0xFF`，然后是 pack 的字节和一个 CRC-32C，按不含 `0xFF` 的块编码（类似 COBS，但不是标准 COBS） |
| `Connection.Receiver.Framing`    | 接收      | 按标记找到帧，解码这些块，校验 CRC，然后把 pack 交给生成的接收器                                       |

<details>
<summary>各语言的成帧类</summary>

这两个类在以下运行时中：

- C#：上表中的类。
- Java：`org.unirail.AdHoc.Connection.Receiver.Framing`。
- Rust：`connection::receiver::framing::Framing`、`connection::transmitter::framing::Framing`。
- Go：`Receiver.NewFraming(…)`、`Transmitter.NewFraming(…)`。
- C++：`org::unirail::AdHoc::Connection::receiver::Framing`、`…::transmitter::Framing`。
- C：`adhoc·connection·receiver·framing·Framing`、`adhoc·connection·transmitter·framing·Framing`。
- Swift：`org.unirail.AdHoc.Connection.Receiver.Framing`、`org.unirail.AdHoc.Connection.Transmitter.Framing`。
- Dart：`Connection_Receiver_Framing`、`Connection_Transmitter_Framing`。

Python 没有自己的成帧类。Python 主机的 C 部分带有 C 的这两个类。在 TypeScript 中，成帧类在库的一个单独的可选文件 `Network.framing.ts` 里（`Framing.Receiver`、`Framing.Transmitter`）。只有面对裸串行字节流时才导入它，例如经 Web Serial 连到 UART：TypeScript 主机的其他链路（TCP、WebSocket、低功耗蓝牙）交付完整的字节。

</details>

**何时使用成帧层。** 当路径上的字节可能丢失、被改变或多出来，而链路不告诉你时，使用它。不要在交付完整且顺序正确的字节的链路上
使用它。在这样的链路上，这一层只会增加字节和工作。

| 链路 | 成帧层 |
|:--|:--|
| TCP、WebSocket、隧道 | 不使用 |
| 微控制器自身的 USB（设备类 CDC） | 不使用：每个 USB 包都有 CRC，硬件会重新发送损坏的包 |
| 低功耗蓝牙、经典蓝牙（SPP） | 不使用：链路层用 CRC 检查每个包，并重新发送损坏的包 |
| UART、RS-232、RS-485 | 使用 |
| USB 转 UART 适配器（例如 FTDI、CP2102、CH340）、蓝牙转 UART 模块 | 使用：在适配器与微控制器之间，字节经过 UART |
| 带 UART 接口的无线电调制解调器（例如 LoRa 或 433 MHz 模块） | 使用 |

当接收方可能从一个 pack 的中间开始读取时，也要使用这一层。例如，设备一直在发送，而计算机稍后才打开端口。有了这一层，
接收方丢弃第一个标记之前的字节，然后接收完整的 pack。USB、蓝牙和 TCP 不需要为此使用这一层。这类链路打开时双方都能看到：
在那一刻启动连接。

```
0xFF  [ 不含 0xFF 的块：pack 的字节，然后是该 pack 的 CRC-32C，4 个字节，高字节在前 ]
```

**每个 pack 一帧。** 一帧有标记 `0xFF`、pack 的字节和一个 4 字节的 CRC-32C。帧的字节放在从不含 `0xFF` 的块里，因此，在线路上，`0xFF` 只在一帧的开始出现。短块是 `[c][c 个字节]`，其中 `c` 从 0 到 253，在它之后，要理解为数据里有一个 `0xFF`（最后一个块之后除外）。长块是 `[254][l0][l1][字节]`：它带 2 个字节的长度，在它之后不理解为有 `0xFF`。帧没有结束标记，也没有长度：接收方知道 pack 在哪里结束，接下来的 4 个字节是它的 CRC。一帧比它的 pack 长出：标记、4 个 CRC 字节、数据中每个 `0xFF` 对应 1 个字节，以及每个长块 3 个字节。损坏的帧只丢失它自己的 pack：下一个 `0xFF` 开始下一个 pack。

**这不是标准 COBS。** COBS 去除 `0x00`，并用一个 `0x00` 分隔符结束每一帧。这里的分隔符是 `0xFF`，而且它开启 pack。每个被去除的 `0xFF` 由一个编码字节代替，允许编码 0（空块），长块有 2 个字节的长度（3 个字节的头，而不是每 254 个字节 1 个字节），pack 的结束来自 pack 自身，而不是来自分隔符。解码器就地工作，不做复制。

**为什么用 `0xFF` 而不是 `0x00`。** 这种编码的代价取决于分隔符在数据中出现的频繁程度，而不是它的值。AdHoc 的数据里有很多 `0x00` 字节（小的数、零填充、补位、空字段）：在真实的 pack 中，约 11.9 % 的字节是 `0x00`，约 0.2 % 是 `0xFF`。用 `0xFF`，块很长，编码很少。另外，线路上除帧的开始之外，没有任何字节是 `0xFF`。在任何字节处失去同步的接收方，只需搜索下一个 `0xFF` 就能找到下一个 pack，而且这个搜索可以使用向量指令。

**接收：只有完好的 pack 才到达你的代码。** CRC 覆盖生成的接收器当作 pack 取走的那些字节，按它们在线路上到来的样子计算。它不取决于字节流如何被切成多次读取。只有在成帧层发现 pack 的 CRC 正确之后，它的 `OnReceived` 处理器才运行。否则，成帧层丢弃该 pack。

**恢复。** 损坏可能是在不可能出现 `0xFF` 的地方出现了 `0xFF`，也可能是一帧在其 pack 完整之前就结束了。出现这类损坏之后，成帧层丢弃该帧，并跳过字节直到下一个 `0xFF`，然后正常接收下一个完好的帧。因此，一次故障只损失损坏的那个 pack，其后的 pack 都不受影响。位于 CRC 正确的 pack 之后、下一个 `0xFF` 之前的字节会被跳过，绝不会被当作 pack 读取。成帧层只报告它们一次，而 pack 本身会被交付。如果你的链路可能丢失字节，就让成帧层与保证送达一起用于那些绝不能丢失的 pack（[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)）。

**错误**送往静态的 `Connection.Receiver.error_handler`。默认情况下，它把错误打印到控制台。你可以设置自己的处理器。

| 错误               | 含义                                                                                                                                 |
|:-------------------|:-------------------------------------------------------------------------------------------------------------------------------------|
| `CRC_ERROR`        | 帧完整到达，但它的 CRC 不正确。成帧层丢弃该 pack。                                                                                    |
| `BYTES_DISTORTION` | 一个不可能出现在该位置的字节，或 pack 尚未完整就来了新帧：成帧层丢弃该帧，并寻找下一个标记。或者在一个完好到达的 pack 之后出现多余的字节：pack 保留。 |
| `FFFF_ERROR`       | 连续两个帧标记                                                                                                                       |

**发送。** `Transmitter.Framing.Read( buffer, offset, length )` 用成帧后的字节填充你的缓冲区。它返回：

- 它写入的字节数，
- `0`，如果缓冲区放不下帧的下一份，
- `-1`，如果没有 pack 在等待。

任意大小的 pack 都分份送出，如同在所有连接上一样。

在 C# 中如何接入成帧层：

```csharp
var rx = new AdHoc.Connection.Receiver.Framing(connection.receiver);        // 位于生成的接收器之前
var tx = new AdHoc.Connection.Transmitter.Framing(connection.transmitter);  // 位于生成的发送器之后

// 端口的读循环：字节随到随收
int n = port.Read(inBuffer, 0, inBuffer.Length);
if (0 < n) rx.Write(inBuffer, 0, n);

// 端口的写循环：按端口能承受的进度送出帧
int m = tx.Read(outBuffer, 0, outBuffer.Length);
if (0 < m) port.Write(outBuffer, 0, m);
```

`connection` 是一个生成的连接。你的主机像创建其他连接一样创建它。你的代码照常用 `send` 把 pack 放进它的队列。成帧层只改变字节在线路上的形式。`switch_to(...)` 把一个成帧层移到另一个接收器或发送器上，并重置该成帧层。

<a id="whole-message-transports-compact"></a>
### 整消息传输：`[Compact]`

有些传输层不承载字节流，而是承载最大尺寸小而固定的整条消息：无线链路的数据通道（LoRa、类似 ExpressLRS 的链路）或 ESP-NOW。对这样的传输层，在连接上加 `[Compact(bytes)]`。`bytes` 是传输层能承载的最大消息，范围 1 到 65535。如果你自己的代码给每条消息添加内容（地址、校验和），请从这个数中减去。

在 `[Compact]` 连接上，**一个 pack 就是一条消息**，生成器只生成 C 语言的编解码器：它把 pack 连同头部写入你的缓冲区，并把收到的消息读回来。没有连接对象，没有状态机，没有发送队列，也不从堆中分配内存。分帧、完整性校验、加密、寻址、确认和重传都是你的应用程序的工作。对字节流（UART、TCP），请使用普通连接；如果链路可能损坏字节，再配合 [Framing](#serial-links-and-fast-recovery-framing)。

<a id="the-description-of-a-compact-connection"></a>
#### Compact 连接的描述

```csharp
using org.unirail.Meta;

namespace com.example.mesh
{
    public interface Mesh
    {
        class Frame : HeaderFor<(Position, TextMessage, Ack)>    // 随全部三个 pack 发送
        {
            byte   sender;
            ushort seq;
        }

        class Route : HeaderFor<Ack>                             // 只随 Ack 发送
        {
            [MinMax(0, 7)] byte hops;
        }

        class Position
        {
            [MinMax(-90_000_000, 90_000_000)]   int lat;
            [MinMax(-180_000_000, 180_000_000)] int lon;
            short?                                  altitude;
        }

        class TextMessage { [D(+100)] string text; }

        class Ack { ushort acked_seq; }

        /// <see cref="InC"/>
        struct Node : Host { }

        [Compact(231)]
        interface Lora : Connects<Node, Node>
        {
            [_____lr_____<(Position, TextMessage, Ack)>]
            struct Open { }
        }
    }
}
```

`Connects<Node, Node>` 连接两台运行同一程序的设备（[连接同一类型的两台主机](#connecting-two-hosts-of-one-type)）。`[Compact]` 连接的状态和分支只决定每一侧发送和接收哪些 pack。生成的代码不跟踪也不检查链路的状态。

<a id="the-wire-layout-of-a-compact-message"></a>
#### Compact 消息的线上布局

一条消息依次包含：

1. **pack 的索引**：它在本侧于此连接上发送的各 pack 中的编号，按线路 ID 排序。它只占这些 pack 的数量所需的位数。某个方向只有一个 pack 时占 0 位；
2. 该 pack **所有头部的字段**，按 `encode` 参数的顺序；
3. 该 pack 的**定宽字段**，按描述中的顺序，嵌套 pack 在原位展开；
4. 它的**字符串和数组**，同样按描述中的顺序。

各位依次紧接，低位在前，只在消息末尾向上取整到整字节一次。消息不带长度、不带流的线路 ID，也没有版本或协议标记。**请从同一份描述生成两端。** 某一侧新增一个发送的 pack，可能改变索引及其宽度。

| 字段 | 线上的位数 |
|:-----|:-----------|
| `bool` | 1 |
| 带 `[MinMax]` 的字段 | 其取值范围所需的位数 |
| 其他数值 | 完整宽度 |
| 可选数值 `x?` | 1 个存在位，然后是值。缺失的值按零发送 |
| 可选嵌套 pack | 1 个存在位。它的字段总是占用空间 |
| `string` | 长度（上限 N 所需的位数），然后是 UTF-8 字节。这里 N 按**字节**计 |
| `T[]` | 恰好 N 个元素，没有长度 |
| `T[,]`、`T[,,]` | 长度，然后是元素 |

缺失的字符串或数组按空值发送（`T[]` 仍占它的 N 个元素）。

在例子中，每一侧发送三个 pack，因此索引占 2 位。最大尺寸如下：

| pack | 位数 | 字节数 |
|:--------------|:-----------------------------------------------------------------|------:|
| `Position` | 2 + 24（`Frame`）+ 28 + 29 + 1 + 16 = 100 | 13 |
| `TextMessage` | 2 + 24（`Frame`）+ 7 + 100 × 8 = 833 | 105 |
| `Ack` | 2 + 24（`Frame`）+ 3（`Route`）+ 16 = 45 | 6 |

三者都能装进 231 字节。当某个 pack 在字符串和数组装满时可能超过上限，AdHocAgent 会停止。提示信息给出位数、字节数以及头部所占的部分。

<a id="the-c-api-of-a-compact-connection"></a>
#### Compact 连接的 C API

连接的代码在 `gen/Lora/Compact.h` 和 `gen/Lora/Compact.c` 中。所有名称都以 `gen·Lora·compact·` 开头，表中写作 `C·`。`P` 是一个 pack，`H` 是它的一个头部。

| 名称 | 是什么 |
|:-----|:-------|
| `C·P` | pack `P` 的普通结构体，每个头部也有 |
| `size_t C·P·encode( const C·P *s, const C·H *h_H, …, uint8_t *msg )` | 为主机发送的每个 pack 生成。`P` 的每个头部对应一个参数，都不能是 `NULL`。返回要发送的字节数 |
| `bool C·P·decode( const uint8_t *msg, size_t len, C·P *s, C·H *h_H, … )` | 为主机接收的每个 pack 生成。用于你已知是 `P` 的消息 |
| `C·Handlers` | 每个接收的 pack 一个函数 `on_<P>( void *ctx, const C·P *pack, const C·H *h_H, … )`。`NULL` 表示跳过该 pack |
| `bool C·receive( const uint8_t *msg, size_t len, const C·Handlers *h, void *ctx )` | 读取索引，解码消息并调用 `on_<P>`。`false`：索引未知、消息过短或长度超过上限 |
| `C·P·BYTES_MAX`、`C·SEND_MAX`、`C·MESSAGE_MAX` | `P` 的最大消息、主机发送的所有 pack 中最大的消息，以及特性的 `bytes` |

在结构体中，字符串是 `char f[N]` 加长度 `f_len`（没有结尾的 `NUL`），数组是 `f[N]` 加 `f_len`（`T[]` 没有 `f_len`），可选数值或嵌套 pack 有一个标志 `f_some`。

```c
gen·Lora·compact·Ack   ack   = { .acked_seq = 41 };
gen·Lora·compact·Frame frame = { .sender = 7, .seq = 42 };
gen·Lora·compact·Route route = { .hops = 3 };

uint8_t msg[gen·Lora·compact·SEND_MAX];
size_t  n = gen·Lora·compact·Ack·encode( &ack, &frame, &route, msg );
radio_send( msg, n );                                                   // 你的代码

// 你的代码把收到的一条消息交给 `receive`
if( !gen·Lora·compact·receive( rx, rx_len, &handlers, ctx ) ) bad++;
```

`on_<P>` 得到的 pack 和头部是 `receive` 的局部变量：要保留的内容请复制出来。

<a id="limits-of-a-compact-connection"></a>
#### Compact 连接的限制

出现以下情况时 AdHocAgent 会停止：

- 连接是虚拟连接，或同时带有 `[UDP]` 或 `[Resumable]`；
- 连接带有[变换链](#transform-chains)（压缩、加密）；
- 连接有自己的 Actor：它只能有自己的状态（`Actor0`）；
- 连接的某台主机以 C（`InC`）以外的语言生成；
- 连接的某个 pack 是 `Stream` 或 `File`、嵌套自身或带有自己的链；
- 某个字段是 `Map` 或 `Set`，或是 varint（`[A]`、`[V]`、`[X]`）。请改用 `[MinMax]`；
- 某个 pack 连同头部的最大尺寸超过 `bytes`。

字段可以是数值、enum、`bool`（它们都可以是可选的）、由此类字段组成的嵌套 pack、字符串、数值数组或 pack 数组。pack 数组的元素不能是可选的，也不能包含字符串或数组。

<a id="pitfalls-of-compact-messages"></a>
#### Compact 消息的常见错误

- **默认上限也计入。** 没有 `[D(N)]` 的字符串或数组上限为 255（或你项目的默认值），并全部计入 `bytes`。
- **字符串上限按字节计。** `[D(+100)] string` 容纳 100 个 UTF-8 字节，而不是 100 个字符。
- **`encode` 不检查取值。** 超出 `[MinMax]` 的值会被截到字段的位数。长度超过 N 的字符串或列表会被截到 N，这可能把一个 UTF-8 字符切开。
- **读取前先检查消息。** pack 末尾之后的字节会被忽略；某个方向只有一个 pack 时，任何足够长的消息都会按该 pack 读取。请在 `receive` 之前检查完整性和来源。

---

<a id="actors-states-branches"></a>
## Actor、状态、分支

*模型：项目 → 主机 → 连接 → **Actor → 状态 → 分支** → pack → 字段*

一个[连接](#connections)说明哪两台主机对话。它的体说明它们可以发送什么、由哪一方发送、何时发送。三个构造完成这件事：

- **Actor** 是连接上的一场独立对话。它拥有自己的有限状态机（FSM）。
- **状态** 是这场对话的一个阶段。
- **分支** 是状态上的一个特性。它命名一方在该状态下可以发送的 pack。它还说明发送其中某个 pack 时，是否会把对话推进到另一个状态。

两台主机从描述中得到同一台状态机。没有任何特性声明一方接收什么。在每个状态中，一方只能接收另一方在该状态下可以发送的 pack。生成的代码拒绝所有其他 pack。

本章介绍如何声明 Actor、状态和分支。它还给出 agent 检查的规则。Actor 的种类与运行时 Actor 的一生，见
[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)。
Actor 的种类有函数组、RPC 方法，以及带多个实例和 `MaxActiveInstances` 的 Actor。

<a id="actors-independent-conversations-on-one-connection"></a>
### Actor：一条连接上的独立对话

**Actor** 是连接内有状态行为的单位。每个 Actor 拥有自己的 FSM。FSM 的当前状态决定此刻每一方可以发送哪些 pack。

一条连接上的多个 Actor 是相互独立的对话。每个 Actor 保持自己的状态。当一条连接有多个 Actor 时，每个 pack 携带它所属的 Actor。对有实例的 Actor，pack 还携带实例。例如，文件传输可以在一个 Actor 中运行，聊天在另一个 Actor 中运行，共用同一个套接字。哪个 Actor 都不必等另一个到达某个特定状态。

![左侧主机 Client 与右侧主机 Server 之间的一条连接。每台主机持有该连接相同的四个 Actor。
Actor0 有状态 Start、Greeting 和 Ready，当前在 Ready。函数组 Notify 同时处于它的两个状态 Messages 和 Flags。
Upload 有两个实例：一个在 Waiting，一个在 Start。每台主机上每个 Actor 的当前状态都相同。两台主机之间，一个套接字承载每个 Actor 的一个 pack。Actor0 的 Beat 双向往来。
Notify 的 Note 来自右侧主机。Upload 实例 1 的 BlobAck 来自右侧主机，Upload 实例 2 的 Blob 来自左侧主机。
图注：每一方运行同一状态机的一个副本。每个 pack 标明它的 Actor，对有实例的 Actor 还标明实例。](docs/img/dev-12-connection-inside.zh-CN.svg)

要声明 Actor，在连接之内写一个继承 `org.unirail.Meta.Actor` 的接口。Actor 的体装着它的状态。Actor 的 `MaxActiveInstances` 属性告诉生成器如何创建、寻址和限制它的实例（见
[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)）。

```csharp
interface Link : Connects<Client, Server>
{
    // 一次上传：Client 发送一个 blob，Server 确认它，对话结束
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

Actor 可以放在哪里：

- 直接放在连接体里。
- 放在嵌套于连接内的普通接口里。普通接口是一组 Actor 的命名空间。生成的代码把这些 Actor 放进对应的命名空间。
- 不能放在另一个 Actor 内。agent 会停止并报“The actor X (...) is declared inside another actor. Declare it in the connection body.”

写在连接体里（或分组接口里）的 RPC 方法也会成为一个 Actor。例如
`(L____________, Pong) ping(Ping req);`。每个 RPC 方法各自是一个 Actor。它有自己的类和 actor id，与其他 Actor 并列。它不属于 [Actor0](#actor0-the-connections-own-actor)。

在返回类型中，接口 `L____________` 和 `____________R` 标记由哪一方发起调用。没有标记的方法可以被任一方调用，这样的方法会变成两个 Actor。RPC 简写形式见
[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)。

Actor 的名字会成为生成代码中的类名，与连接的类并列。连接用这个名字引用 Actor。对于分组接口里的 Actor，连接使用最外层分组的名字。

连接有自己的成员和嵌套类型。在连接内部，一个名字会先指向它们。例如，在 C# 连接里，`Pulse.one` 是连接的方法 `Pulse()`，而不是 Actor `Pulse`。结果是生成的代码无法编译。

因此，如果 Actor 或最外层分组带有这类名字，agent 会停止。它说明是哪个名字以及原因。在控制台里，它为每一个名字提议一个新名字：

- 要采用提议的名字，按回车。对 Actor，提议的名字是旧名字加上 `Actor`，例如 `PulseActor`。
  对分组，是旧名字加上 `Group`。
- 要使用另一个名字，输入它。
- 要停止，输入 `-`。

agent 重命名声明以及描述文件中对它的所有引用。这也包括编号表的行。编号不变，因为它是同一个实体。然后 agent 停止。再次对描述运行它。如果描述之外你的代码使用旧名字，由你自己重命名。在脚本中运行时，它列出清单并停止（退出码 123）。

对所有连接特性和所有语言，保留名都相同。因此，通过检查的描述不会在连接以后获得 pulse 时失效。

<details>
<summary>Actor 不能使用的名字</summary>

| Actor 或其最外层分组不能使用的名字 |
|---|
| `Abandon`, `Actor`, `Actor0`, `ActorId`, `Actors`, `Add`, `BroadcastActor`, `BroadcastActorInstance`, `Broadcaster`, `BytesDst`, `BytesSrc`, `CheckLimit`, `Close`, `Connection`, `Contains`, `Virtual`, `DataPass`, `Deadline`, `Del`, `Dispose`, `Dropped`, `DroppedActor`, `EventsHandler`, `External`, `Get`, `IDataPass`, `Id`, `Internal`, `IsIdle`, `IsOpen`, `LastTransmission`, `Lock`, `MaxActiveInstances`, `NewTCPConnection`, `NewWebSocketConnection`, `ONE`, `OnClose`, `OnDeadline`, `OnEvent`, `OnExternalEvent`, `OnOpen`, `OnReceiveTimeout`, `OnReceived`, `OnReceiving`, `OnSerialized`, `OnSerializing`, `OnStreamComplete`, `OnTransmitTimeout`, `Pulse`, `ReceivedPack_ActorEpoch`, `Receiver`, `Release`, `Reserved`, `ResumableMinutes`, `ResumableSeconds`, `Rx`, `Stages`, `Transmitter`, `Tunnel`, `Tunnels`, `Tx`, `WakeReceive`, `WakeTransmit`，小写的有 `actor`, `actor0`, `actors`, `carrier`, `chain`, `closed`, `connection`, `control`, `ended`, `ext_connection`, `handlers`, `id`, `load`, `notify`, `of`, `one`, `pool`, `pulse`, `receiver`, `reset`, `resume`, `rx`, `save`, `session`, `stage`, `transmitter`, `tx`, `value` |

</details>

每个物理连接都需要至少一个带至少一个状态的 Actor。如果没有，agent 停止并报“The connection X (...) has no state: declare at least one in its body - an empty struct with branch attributes.”
[虚拟连接](#virtual-connections-and-relays)是例外：它可以没有 Actor。如果虚拟连接声明了
Actor，它按此处所示的方式声明它们。它们的 pack 经由隧道传输。

<a id="actor0-the-connections-own-actor"></a>
### Actor0，连接自己的 Actor

一个连接有一个隐式 Actor，即 **Actor0**。你不把它声明为接口。直接写在连接体里的状态就是 Actor0 的状态。把 Actor0 用于整个连接的任务：开场握手、登录、keep-alive 和整个连接的通知。`Actor0` 是保留名。

Actor0 仅在连接体声明了至少一个状态时才存在。有些连接体里只有具名 Actor、RPC 方法和分组接口。这样的连接没有 Actor0。agent 删除这个空占位符，生成器也不会为该连接生成任何名为 `Actor0` 的东西。

```csharp
interface Link : Connects<Client, Server>
{
    //--- Actor0：直接写在连接体里的状态
    [TransmitTimeout(5)]
    [L____________<Greeting, Hello>]
    struct Start { }

    [ReceiveTimeout(10)]
    [____________R<Ready, Welcome>]
    [____________R<Close, Refused>]
    struct Greeting { }

    // 工作状态：没有出路，Actor0 一直停留在这里，直到连接结束
    [ReceiveTimeout(30)]
    [_____lr_____<Beat>]
    struct Ready { }

    //--- 一个具名 Actor：Actor0 的同级，不属于它
    interface Notify : Actor
    {
        [____________r<(Note, Alert)>]
        struct Messages { }

        [l____________<Flag>]
        struct Flags { }
    }

    //--- 一个 RPC 方法：自成一个 Actor，也是 Actor0 的同级
    (L____________, Pong) ping(Ping req);
}
```

![本例的 Actor0 在两台主机上的三个时刻。每台主机持有同一条链 Start、Greeting、Ready 的一个副本。在 Start 中，左侧主机发送 Hello，两个副本都进入
Greeting。在 Greeting 中，右侧主机发送 Welcome，两个副本都进入 Ready。在 Ready 中，任一主机发送停留 pack Beat，两个副本都留在 Ready。下方，三个 Client
连接到一个 Server。每个连接有自己的 Actor0：分别处于 Ready、Greeting 和 Start。每个连接两端的状态相同。](docs/img/dev-12-actor0-replicas.zh-CN.svg)

Actor0 与具名 Actor 的不同之处：

- **整个连接生命期只有一个。** 无论它有哪些状态，这一点都成立。Actor0 不需要 `MaxActiveInstances`。
  它的 actor id 是 `0`。当 Actor0 有转移时，每个连接有自己的 Actor0 实例。生成的
  `Actor0.Acquire(conn)` 返回它。
- **`End` 不会释放它。** 具名 Actor 到达 `End` 时，它的实例被释放。Actor0 被释放时，它回到初始状态，因为 Actor0 与连接同寿。
- **只在 pack 可能迟到的地方才有 epoch**（见[主导状态的一方](#the-side-that-leads-a-state)）。当一方把 Actor0 移出另一方仍可发送的状态时，新状态不得接受迟到的 pack，这和任何有状态的 Actor 一样。如果 Actor0 没有任何状态存在这种竞争，它的 pack 就不携带 epoch。
- **只有停留分支的状态让它成为函数组。** 如果 Actor0 的所有状态都只有停留分支，Actor0 就成为函数组。
  对每个状态从不改变的 Actor 也是如此（见
  [链或函数组](#chain-or-function-group-the-two-shapes-of-an-actor)）。此时生成的代码没有
  `Acquire(conn)`。一个共享对象 `Actor0.one` 服务所有连接。
- **它的状态不会关闭其他 Actor。** 在 Actor0 的所有状态中，具名 Actor 或 RPC 方法的 pack 都按 id 送到该 Actor。Actor0 中的登录在完成之前只让 Actor0 的 pack 保持关闭。
  它不关闭 Actor0 旁边的 Actor。要让这些 Actor 在登录前保持关闭，把它们放在角色之下（[角色与权限](#roles-and-rights)）。一方开始时没有角色，你的代码在登录后授予角色。

```csharp
// ✗ 尚未登录的对端调用 deposit：登录只关闭 Actor0 的 pack
interface Link : Connects<Participant, Node>
{
    [L____________<Ready, Login>] struct Start { }
    [_____lr_____<Text>]          struct Ready { }
    (L____________, Accepted)     deposit(Deposit req);
}

// ✓ deposit 等待你的代码在登录后授予的角色 ( roles_Access = Participant.Access.Member )
struct Participant : Host { [Role] public enum Access { Member } }

interface Link : Connects<Participant, Node>
{
    [L____________<Ready, Login>]                            struct Start { }
    [_____lr_____<Text>]                                     struct Ready { }
    [Role(Participant.Access.Member)] (L____________, Accepted) deposit(Deposit req);
}
```

把状态上作用于整个连接的超时 `[TransmitTimeout]` 和 `[ReceiveTimeout]`（阶段）写在 Actor0 的状态上。写在具名 Actor 的状态上时，agent 会显示一条警告（见[连接](#connections)）。把链路的 `[ReceiveTimeout]` 写在连接本身上。单个实例的限制（`[Deadline]`、`[Idle]`）见
[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)。

<a id="states-the-phases-of-a-conversation"></a>
### 状态：对话的各个阶段

**状态** 是 Actor 对话的一个阶段。它定义 Actor 处于该状态时各方可以发送哪些 pack。
要声明状态，写一个带一个或多个分支特性的**空 `struct`**。把它放在 Actor 体中。对 Actor0，则直接把它放在连接体中。状态没有字段或方法。关于它的一切都写在它的分支特性里。

```csharp
[L____________<Running, JobStart>] // 分支：左侧主机发送 JobStart，Actor 转移到 Running
struct Start { }                    // 状态：一个空 struct
```

agent 如何识别并检查状态：

| 规则                                                                                                                                                  | 否则会发生什么                                                                                                                                                                  |
|-------------------------------------------------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 一个 `struct` 是状态，当且仅当它携带至少一个分支特性。                                                                                               | -                                                                                                                                                                               |
| 状态声明在连接或 Actor 之内。                                                                                                                         | “The State 'X' (line N) must be declared inside a Connection/Actor body.”（退出码 22） |
| 状态为空：没有字段、方法或嵌套类型。                                                                                                                 | “The state struct 'X' (line N) must be empty – states cannot contain fields, methods, or nested types...”（退出码 22） |
| 在连接或 Actor 之内，每个 `struct` 都是状态。不带分支特性的 struct（例如常量集）不属于那里。                                                          | “'X' (...) is declared inside the connection ...: a connection body holds its actors, states and RPC methods only...”（退出码 22） |
| 状态名在一个 Actor 内唯一，包括嫁接来的状态。                                                                                                         | “[!] FSM Integrity Error: Duplicate state names detected in Actor 'X'”，后跟一张状态映射表（见[从另一个 Actor 嫁接一段流程](#grafting-a-flow-from-another-actor)） |

**初始状态是 Actor 中声明的第一个状态**（对 Actor0 而言是连接体中的第一个）。给它一个清晰的名字，例如
`Start` 或 `Handshake`。在生成的代码中，你也可以用 `State.O` 得到它。如果该 Actor 有转移，所有其他状态都必须能通过转移从初始状态到达（见
[链或函数组](#chain-or-function-group-the-two-shapes-of-an-actor)）。

只有事件会让状态机移动：发送一个 pack、接收一个 pack、一次超时。生成器从描述写出全部转移代码。你的代码把处理器挂到生成的状态上（见
[生成器为 Actor 和状态产出什么](#what-the-generator-produces-for-actors-and-states)）。在同一方，处理器一次只调用一个。见
[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)。

agent 给每个 Actor 的状态编号，如同它给 pack 和分支编号一样。编号在描述中。不要编辑它们（见
[编号表](#numbers-tables)）。

可以放在状态上的每个特性，都在其主题所在处介绍：

| 在状态上                                      | 含义                                                                  | 出处                                                                          |
|-----------------------------------------------|-----------------------------------------------------------------------|-------------------------------------------------------------------------------|
| `[TransmitTimeout(s)]`、`[ReceiveTimeout(s)]` | 整个连接的超时，在进入该状态时设置：发送限制与阶段                      | [连接](#connections)                                                          |
| `[Deadline(s)]`、`[Idle(s)]`                  | 一个 Actor 实例在该状态中可以停留多久、或可以保持沉默多久             | [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)         |
| `[Resumable(seconds)]`                        | 重连的对端在此状态下恢复会话                                          | [会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)                      |
| 自定义特性                                    | 保留为生成的状态的常量                                                | [特性](#attributes)                                                           |

<a id="branches-and-the-branch-attributes"></a>
### 分支与分支特性

**分支** 声明一方在某个状态下可以发送哪些 pack。分支分两种：

- **转移分支（transitional branch）** 在它的某个 pack 被发送时，把 FSM 移到目标状态。
- **停留分支（stay branch）**（非转移分支）让 FSM 留在同一状态。

分支是状态 struct 上的特性，即分支特性。一个状态可以有任意多个分支特性。`Meta.cs`
以 `AttributeUsage(AttributeTargets.Struct, AllowMultiple = true)` 声明全部五个分支特性。因此，C# 本身就拒绝把它们放在 struct 以外的所有类型上。RPC 标记 `L____________` 和 `____________R` 是同名的接口。
如果一个接口继承其中之一，agent 会停止并报“... is an interface that extends the branch marker .... A state is an empty struct that carries branch attributes”。

![五个分支特性的网格。列：左侧主机发送、右侧主机发送、任一主机发送。顶行放转移形式 L____________<Target, PACKS> 和
____________R<Target, PACKS>。每个形式画出发送方主机及其中的 Actor。pack 从主机侧面发往另一台主机，Actor 的状态向下移到目标状态。双方的格子留空并打叉，因为不存在双方的转移形式。底行放停留形式 l____________<PACKS>、____________r<PACKS> 和
_____lr_____<PACKS>。pack 以同样方式从主机发出，状态回到自身。对双方的格子，图中画出两台主机，pack 双向往来。图注：字母的位置指明发送方。大写表示发送方主导状态。一个状态只能由一方主导。](docs/img/dev-12-branch-grid.zh-CN.svg)

| 带 `PACKS`                            | 不带 `PACKS`                   | 谁发送    | 种类         | 效果                                                          |
|---------------------------------------|--------------------------------|-----------|--------------|---------------------------------------------------------------|
| `[L____________<Target, PACKS>(...)]` | `[L____________<Target>(...)]` | Left      | 转移         | Left 发送其中某个 pack，FSM 移到 `Target`                    |
| `[l____________<PACKS>(...)]`         | `[l____________(...)]`         | Left      | 停留         | Left 发送，FSM 留在原处                                      |
| `[____________R<Target, PACKS>(...)]` | `[____________R<Target>(...)]` | Right     | 转移         | Right 发送其中某个 pack，FSM 移到 `Target`                   |
| `[____________r<PACKS>(...)]`         | `[____________r(...)]`         | Right     | 停留         | Right 发送，FSM 留在原处                                     |
| `[_____lr_____<PACKS>(...)]`          | `[_____lr_____(...)]`          | 任一方    | 停留         | 任一方发送，FSM 留在原处                                     |

`(...)` 代表四个可选的构造函数参数 `(KeepDoc, SkipDoc, KeepName, SkipName)`。它们在全部十个特性类上都一样。`PACKS` 是该分支的 Pack Set 表达式。两者见
[选择分支的 pack](#choosing-the-packs-of-a-branch)。

<a id="reading-a-branch-attributes-name"></a>
#### 读懂分支特性的名字

分支特性的名字说明两个事实：

- **字母的位置说明哪一方发送。** 下划线左侧的字母表示左侧主机，即 `Connects<L, R>` 的第一台主机。右侧的字母表示右侧主机，即第二台。中间的 `lr` 表示任一主机。
- **字母的大小写说明哪一方主导。** 大写字母使分支成为转移分支：发送方主导状态，并把 FSM 移到 `Target`。小写字母构成停留分支。

不存在双方的转移形式：一次转移总是属于一方。`_____lr_____` 分支相当于左侧主机的一个停留分支，加上右侧主机的一个完全相同的停留分支。因此，下面每条“按方”适用的规则，对 `_____lr_____` 分支在两方都适用。

<a id="the-side-that-leads-a-state"></a>
#### 主导状态的一方

转移分支赋予其发送方把 FSM 移出该状态的权力。在一个状态中有转移分支的一方**主导**该状态。它是该状态的 *Main* 一方。agent 的消息称此为 *Master authority*。另一方在该状态中是**跟随方**（Follower）。它只能使用该状态的停留分支。在只有停留分支的状态中，没有一方主导，双方平等。

一个状态只能由一方主导。如果一个状态同时带有 `L____________` 和 `____________R` 分支，agent 会停止：

```text
The state X (...) has transitions of both sides, L____________ and ____________R: one side leads a state. Keep the transitions
of one side, and give the other side branches that stay - l____________ or ____________r.
```

```csharp
[L____________<Done, Finish>]       // ✗ 左侧主机移动状态……
[____________R<Done, Cancel>]       // ✗ ……右侧主机也移动：错误
struct Working { }

[L____________<Done, Finish>]       // ✓ 只有左侧主机移动状态
[____________r<CancelRequest>]      // ✓ 右侧主机只能请求；左侧主机以 Finish 应答
struct Working { }
```

因此，同一状态的所有转移分支都属于同一台主机。但主导方可以随状态而变，如[接力棒传递示例](#worked-state-machine-examples)所示。分支决定主导方和跟随方，而不是主机的名字。
名为 `Server` 的主机主导某个状态，仅仅是因为该状态有一条 `____________R` 分支。

<details>
<summary>为什么只有一个主导方：迟到的 pack 与 epoch</summary>

为什么只有一个主导方：两台主机运行同一 FSM 的副本。因此，只能由一方移动它。仍有一种竞争可能。跟随方可能恰在得知主导方已移到新状态之前发出一个停留 pack。接收器会**丢弃**这样的迟到 pack。它不把这个 pack 当作新状态的 pack。然后生成的代码调用注入点 `Epoch mismatch`，你可以在那里加入自己的反应。发往已经结束的实例的迟到 pack 也会被丢弃。

这靠的是 **epoch**。epoch 是实例的一个小计数器。每次转移使它递增，每个 pack 都携带它。竞争关乎状态，而不关乎实例：它发生在单个实例（Actor0、`MaxActiveInstances => 1`）上，就像发生在多个实例之一上一样。因此，epoch 随这些 Actor 的 pack 传送：每个有多个实例的 Actor，以及每个有这样一个状态的单个 Actor——在该状态中一方向前移动，而另一方仍可发送。没有这样的状态，就不会有迟到的 pack，pack 也不携带 epoch。函数组 Actor 从不改变状态，没有 epoch。

pack 在被序列化的时刻，得到放它出去的那个状态的 epoch。因此，你可以发送让状态移动的 pack，并紧接着发送新状态的一个 pack。两个 pack 都在发送队列中等待。第二个 pack
带着新状态的 epoch 离开。

被丢弃的 pack 永远不会到达你的处理器。这恰好适用于迟到的 pack 已经失去意义的地方：骑乘结束后载具的移动，在已经关闭的菜单中的点击。当你的应用无论会话处于什么状态都必须处理某个 pack 时，例如用户更改的设置，或在另一方等待确认期间仍不断到来的移动，不要在状态中声明这个 pack。在函数组 Actor 中声明它：它没有可以离开的状态，所以没有什么会丢弃它的 pack。

没有 pack 会被静默丢弃。接收到的 pack 可能因不同原因被丢弃，例如：

- 它的 epoch，
- 一个已经结束的实例，
- 不属于本会话的密钥或签名。

对所有原因，你的错误处理器（`onFailure`）都会得到一个 `Dropped`，带有该 pack 的 id 和原因。它的 `late` 把上面描述的竞争（会话已经向前推进之后才到达的 pack）与故障区分开。迟到的 pack 安静地记入日志，其余的则要查明。

![左侧主机（主导状态 A）与右侧主机（A 中的跟随方）之间随时间展开的序列。两者都从 A、epoch 2 开始。
左侧主机发送转移 pack Go，移到 B，epoch 3。在 Go 到达之前，右侧主机发送 A 的停留 pack Note，epoch 2。Go 以 epoch 2 到达，相符，右侧主机移到 B，epoch 3。Note 以 epoch 2 到达左侧主机。
左侧主机的 epoch 是 3，因此它丢弃 Note，并调用注入点 Epoch mismatch。图注：每次转移都会改变
epoch。每个 pack 携带发送方的 epoch。只有主导方能移动状态。因此，跟随方可能迟到，但它永远不会与主导方竞争。](docs/img/dev-12-epoch.zh-CN.svg)

</details>

<a id="transition-targets-a-state-end-or-close"></a>
#### 转移目标：一个状态、End 或 Close

`L____________` 和 `____________R` 的第一个泛型参数是 `TARGET_STATE`，约束为 `where TARGET_STATE : struct`。agent 接受以下目标：

| 目标 | 含义 |
|------|------|
| 本 Actor 的一个状态 | FSM 移到那里 |
| 另一个 Actor 或另一条连接的状态 | 该状态以及从它可达的一切，被复制进本 Actor（见[从另一个 Actor 嫁接一段流程](#grafting-a-flow-from-another-actor)） |
| `org.unirail.Meta.End` | 对话结束。Actor 实例对被释放，连接为其他 Actor 保持打开。对 Actor0，`End` 使它回到初始状态。 |
| `org.unirail.Meta.Close` | 连接优雅地结束。队列中的 pack 被发送。然后连接连同其所有 Actor 一起关闭。 |

如果目标是任何其他 struct，agent 会停止：“State X (...): transitional branch attribute targets `T`, which is no state of the actor: name one of its states, `End` or `Close`.”如果你把 `Close` 或 `End` 写在 `PACKS` 内，agent 会忽略它。它们是目标，不是 pack。

```csharp
[L____________<Close, Bye>]        // ✓ 目标：Bye 关闭连接
[l____________<(Note, Close)>]     // ✗ Close 位于 pack 之中：被静默忽略，这个分支只发送 Note
struct Talking { }
```

你可以把自己的状态命名为 `End` 或 `Close`。这时 C# 和 agent 都把这个名字解析为你的状态。在这种情况下，要使用内置目标，写出它的全名 `org.unirail.Meta.Close`。

<a id="choosing-the-packs-of-a-branch"></a>
### 选择分支的 pack

每个分支解析为一个 pack 集合。该集合来自特性的两个可选部分：

- `PACKS` 泛型参数，一个 Pack Set 表达式，
- 四个构造器过滤器 `KeepDoc`、`SkipDoc`、`KeepName`、`SkipName`。

Pack Set 本身（`_<>`、`X<>`、命名 Pack Set、作用域、过滤模板）见 [Pack Sets](#pack-sets)。本节说明分支如何使用它们。

![一个分支的 pack 收集管线。PACKS 元组从左到右读取。有些元素不带 @ 书写：一个 pack、主机或项目（只取其自身的 pack）、一个命名 Pack Set、过滤模板的结果、一个就地 _<...>。这些元素按元组顺序直接进入分支的 pack 列表。X<...> 从该列表在那一刻所含的 pack 中移除 pack。带 @ 书写的元素（@Project、@Host、@Pack、@NamedPackSet）进入一个单独的缓冲区。缓冲区依次通过四个过滤器：KeepDoc、SkipDoc、KeepName、SkipName。通过的 pack 最后加入列表。一条旁注说明：在没有 PACKS 参数且至少有一个过滤器时，项目的所有可传输 pack 都进入缓冲区。一条警告说明：X<...> 从 @ 缓冲区取出 pack，无论它在元组中的什么位置。但它只在直接 pack 出现在它之前时才取出该 pack。](docs/img/dev-12-pack-collection.zh-CN.svg)

<a id="direct-packs-and--scopes"></a>
#### 直接 pack 与 @ 作用域

在 `PACKS` 内，`@` 前缀决定元素如何使用：

- **不带 `@`，元素是直接包含。** 它的 pack 总是加入分支。四个过滤器从不作用于它们。
- **带 `@`，元素是作用域。** agent 把其中任意深度处的所有可传输 pack 收集进一个缓冲区。只有这个缓冲区会经过四个过滤器。通过的 pack 加入分支。
- **当 `PACKS` 含有 `@` 作用域时，过滤器只作用于该作用域。** 它们从不作用于整个项目。
- **直接 pack 与过滤后的 pack 合并**为一个集合，无重复。

| `PACKS` 元素 | 不带 `@` | 带 `@` |
|---|---|---|
| 一个 pack | 该 pack 本身 | 递归地嵌套在它内部的 pack，但不含该 pack 本身 |
| 一台主机 | 仅直接声明在该主机中的 pack | 主机内任意深度处的所有 pack |
| 一个项目 | 仅项目中不在其任何主机内的 pack | 项目的所有可传输 pack |
| 一个命名 Pack Set | 其成员，作为直接 pack | 其成员，送入分支过滤器 |
| 过滤模板 `F<@Scope>` | 模板的结果，经模板自身特性过滤后，作为直接 pack 进入 | - |
| `_<...>`、元组 `(A, B, ...)` | 其元素，各自按自己的规则 | - |
| `X<...>` | 移除 pack（见[用 X<> 在分支内移除 pack](#removing-packs-with-x-inside-a-branch)） | - |
| 一条连接 | 错误：“A branch of S names X (...) among its packs, and it is neither a pack, a Pack Set, a host nor a project.” | 同样的错误 |

每类元素的确切选择规则见 [Pack Sets](#pack-sets)。对分支而言，以下三条结果最重要：

- `[_____lr_____<MyProject>]` 只发送项目主机之外的 pack。但 `[_____lr_____<@MyProject>]` 发送项目的所有可传输 pack。有时项目或主机自身没有 pack，但它的主机或嵌套 pack 有 pack。如果你不带 `@` 写这样的项目或主机，agent 会显示一条警告：“The project `X` (line N) is written without `@`, so it adds only the packs declared right in it - none here. Its nested scopes (hosts, packs ) hold N transmittable pack (s): to send them, write `@X`.”
- 连接不是作用域。要表示“这条连接可以承载的一切”，请用项目、主机或命名 Pack Set。
- **不带 `PACKS` 参数时**，过滤器作用于你项目的所有可传输 pack，任意深度，也包括主机内的 pack。这仅在你至少给出一个过滤器时发生。既没有 `PACKS` 也没有过滤器的分支不选任何 pack。对于导入项目的 pack，把该项目写为作用域（`<@ImportedProject>`），或逐一列出 pack。

<a id="the-branch-filters-keepdoc-skipdoc-keepname-skipname"></a>
#### 分支过滤器 KeepDoc、SkipDoc、KeepName、SkipName

四个构造器参数都是 `string`。每个参数的默认值是 `""`，意思是“无过滤”。每个参数都是一条 .NET 正则表达式：

| 参数 | 匹配对象 | 效果 |
|------|----------|------|
| `KeepDoc` | pack 的**统一文档池**：它的类级 `///` 文档注释和它的标签（pack 表中该行编号后的文本，见[编号表](#numbers-tables)），以空格连接 | 只保留匹配的 pack |
| `SkipDoc` | 统一文档池 | 移除匹配的 pack |
| `KeepName` | pack 的**项目内路径**：以点连接的名字，例如 `Telemetry.Gps` 或 `Server.V2.Query`。命名空间和你项目的名字不在其中。 | 只保留匹配的 pack |
| `SkipName` | 同一路径 | 移除匹配的 pack |

过滤器按固定顺序作用：KeepDoc → SkipDoc → KeepName → SkipName。每一步作用于上一步保留的 pack。因此，两个 Keep 过滤器会让集合变小（pack 必须同时匹配两者）。Skip 过滤器从剩下的 pack 中移除 pack。

你可以按位置给出过滤器，用空字符串占位。你也可以用 C# 的命名参数语法按名字给出它们：

```csharp
[l____________<@MyProject>(KeepName: @"(^|\.)V2\.")]   // 命名参数：直接跳到 KeepName
[l____________<@MyProject>("", "", @"(^|\.)V2\.")]     // 位置参数：KeepDoc 和 SkipDoc 为空
```

模式的匹配方式：

- **子串匹配。** 模式在文本任意位置匹配。`"status"` 也匹配 `"final_status"`。请用词边界（`@"\bstatus\b"`）或另一个唯一的模式。不要在文档模式里使用 `^`/`$` 锚，因为文档注释和标签被连接成一段文本。
- **`|` 是正则的或，空格是字面量。** `"📈 | server"` 意思是 `"📈 "` 或 `" server"`。请写 `"📈|server"`。
- **区分大小写。** 模式编译时不带 `IgnoreCase` 或任何其他匹配选项。
- **名字没有前导点。** 声明在项目顶层的 pack 按 `Telemetry.Gps` 匹配，而不是 `.Telemetry.Gps`。`@"(^|\.)Telemetry\."` 在任意层级匹配 `Telemetry` 作用域。`@"\.Telemetry\."` 在顶层不匹配它。
- **无效模式会让 agent 停止：**“Branch attribute at line N: KeepDoc pattern `...` is not a valid regex – ...”，随后是“Fix the regex and run again.”

分支过滤器只作用于 `@` 作用域，或在没有 `PACKS` 时作用于整个项目。作为特性声明在命名 Pack Set 或过滤模板上的过滤器则不同。它们作用于该集合的所有成员（见 [Pack Sets](#pack-sets)）。

<a id="branch-pack-collection-examples"></a>
#### 分支 pack 收集示例

下面的 pack 属于项目 `MyProject`。对每个分支，表格展示 agent 解析出的 pack 集合。每一行位于一个单独 Actor 的状态上。因此，各行之间不争夺 pack。

<details>
<summary>MyProject 的 pack</summary>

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
    // ... 主机和连接
}
```

</details>

| 分支 | 解析出的 pack | 原因 |
|---|---|---|
| `[l____________<(CpuLoad, MemUsage)>]` | `CpuLoad`、`MemUsage` | 仅直接 pack |
| `[l____________("📈")]` | `CpuLoad`、`MemUsage`、`OldLoad` | 无 `PACKS`：对整个项目做 KeepDoc |
| `[l____________("📈\|server", "⛔")]` | `CpuLoad`、`MemUsage` | KeepDoc，然后 SkipDoc 移除 `OldLoad` |
| `[l____________(KeepName: @"(^\|\.)Telemetry\.")]` | `Telemetry.Gps`、`Telemetry.Speed` | 对整个项目做 KeepName |
| `[l____________<(StringMessage, @WarningEvent, @ErrorEvent)>("critical", "deprecated")]` | `StringMessage`、`WarningEvent.DiskFull`、`ErrorEvent.Crash` | `StringMessage` 是直接的。过滤器只看到嵌套在两个作用域内的 pack：`Minor` 不是 critical，而 `OldDiskFull` 是 deprecated。 |
| `[l____________<@MyProject>(KeepName: @"(^\|\.)V2\.")]` | `V2.Query`、`V2.QueryTest` | 对项目作用域做 KeepName |
| `[l____________<@MyProject>("📈", SkipName: @"Old")]` | `CpuLoad`、`MemUsage` | KeepDoc，然后 SkipName |
| `[L____________<Next>("handshake")]` | `ClientHello` | 转移分支，对整个项目做过滤 |
| `[L____________<Next, (ClientHello, ClientVersion)>]` | `ClientHello`、`ClientVersion` | 带直接 pack 的转移分支 |
| `[l____________<(CpuLoad, MemUsage)>("⛔")]` | `CpuLoad`、`MemUsage` | **过滤器被忽略**：`PACKS` 没有 `@` 作用域 |

最后一行是一个真实的陷阱。如果你给出过滤器，而 `PACKS` 参数不含 `@` 作用域，过滤器就没有可作用的对象。agent 不会告诉你这一点。要把列出的 pack 与过滤出的 pack 一起使用，请把作用域放进元组：
`[l____________<(CpuLoad, @Telemetry)>(KeepName: "Gps")]`。

过滤模板是过滤作用域的可复用形式。下面的模板保留文档池中含有 `🔠` 的每个 pack。在这个只有一个状态的连接中，任一方都可以发送这些 pack：

```csharp
[KeepDoc("🔠")] interface Tagged<SCOPE> { }

interface Saving : Connects<Editor, Store>
{
    [_____lr_____<Tagged<@MyProject>>]
    struct Start { }
}
```

<a id="removing-packs-with-x-inside-a-branch"></a>
#### 用 X<> 在分支内移除 pack

`PACKS` 内的 `X<...>` 总是移除 pack。过滤器对它不适用。对直接 pack，它在元组中的位置很重要。它移除**排在它之前**的元素加入的 pack，而不移除排在它之后的元素的 pack：

| `PACKS` | 结果 |
|---|---|
| `<(Server, X<Server.Ack>)>` | 声明在 `Server` 中的 pack，不含 `Ack` |
| `<(X<Server.Ack>, Server)>` | 声明在 `Server` 中的全部 pack：减法先发生，什么都没移除 |
| `<(NamedSet, X<B>)>` | 集合成员，不含 `B` |
| `<(All<@Server>, X<(Server.Ack, Server.Nack)>)>`，其中 `interface All<SCOPE> { }` | `Server` 内任意深度处的每个 pack，不含 `Ack` 和 `Nack`：过滤模板的结果是直接的 |

`X<...>` 也会把 pack 从同一 `PACKS` 的 `@` 作用域中移除，无论它在元组中的哪个位置。原因是：agent 在读完整个元组之后才过滤并加入 `@` pack。它把 `X<...>` 点名的 pack 排除在外。`<(@Server, X<Server.Ack>)>`
和 `<(X<Server.Ack>, @Server)>` 都给出 `Server` 内除 `Ack` 之外的所有 pack。

<a id="dispatch-by-wire-id-and-uniqueness"></a>
### 按线路 ID 分发与唯一性

在线上，接收器只靠线路 ID 区分 pack。在 Actor 中，只有线路 ID 决定收到的 pack 属于哪个分支。然后分支决定处理器和下一状态。因此，一个分支可以携带多个 pack 作为可选项。
例如，C# 方法 `LogEvent(...)` 的四个重载变成一个状态，其分支列出四个 pack。每个 pack 有自己的 id 和自己的生成的处理器：

```csharp
class NoArg { } // 表示 "no argument" 的空 pack

interface LogEventActor : Actor
{
    [l____________<(NoArg, StringMessage, WarningEvent, ErrorEvent)>]
    struct LogEvent { }
}
```

因此，可以是多种之一的数据被建模为多个 pack。线路 ID 是判别符。分支列出一方可以发送的 pack（见[字段与类型](#fields-and-types)）。

这条规则的另一面：**在活跃作用域内，一个 pack 每方最多被认领一次。** 有两次认领时，分发器对同一个线上 pack 有两个处理器，可能还有两个下一状态。活跃作用域取决于 Actor 的形态（见[链或函数组](#chain-or-function-group-the-two-shapes-of-an-actor)）：

| Actor 形态 | 检查的活跃作用域 | 一个 pack 可出现 |
|---|---|---|
| 链（有转移） | 每个状态各自、按方 | 每状态每方一次。同一个 pack 可以再出现在另一个状态。 |
| 函数组（仅停留分支） | 所有状态一起、按方 | 整个 Actor 中每方一次 |

作用域按方划分。一个 pack 可以同时位于同一状态的一条 Left 分支和一条 Right 分支中。在同一方，两次认领会冲突，两次停留认领也会冲突：

```csharp
[l____________<A>]
[____________r<A>]          // ✓ A 来自任一方：一次 Left 认领，一次 Right 认领
struct One { }

[_____lr_____<(A, B)>]
[l____________<B>]          // ✗ B 被 Left 方认领两次：lr 分支同时也是 Left 分支
struct Two { }

[l____________<(A, B)>]
[l____________<C>]          // ✓ 一个列表分在两行上，没有重复的 pack：合并为一条分支
struct Three { }
```

如果在活跃作用域内一个 pack 在同一方被认领两次，agent 会停止并给出一份报告。设置了 `NO_COLOR` 时，报告没有颜色。报告类似下面这样：

<details>
<summary>FSM 歧义报告</summary>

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

报告列出每个冲突的 pack 和它的每次认领。对每次认领，它显示：

- 状态，
- Stay，或带目标的 Transitional，
- 行号，对嫁接而来的状态则是“grafted from”。

报告还显示把冲突的 pack 从其他分支中取出的 `X<...>`。

</details>

agent 把同一方中目标状态相同的分支合并为一条分支，它带有这些分支的全部 pack。这也包括同一状态的两条停留分支。因此，你可以把一个 pack 列表分散在多条特性行上。但你不能把同一个 pack
列出两次。

如果一个 Actor 的所有分支都解析为空 pack 列表，该 Actor 就没有可发送的东西。这时 agent 会停止：“The actor X (line N) does not have any packs to transmit: every branch of its states resolves to an empty list of packs...”通常的原因是项目或主机没带 `@`。这时[直接 pack 与 @ 作用域](#direct-packs-and--scopes)中的警告会指出它。

<a id="when-one-payload-must-mean-two-things"></a>
#### 当一份载荷必须意味两件事

有时同一份数据必须在一个状态中引起不同的结果。例如，普通更新保持状态，而最终更新结束状态。不要把同一个 pack 列两次。通过[继承](#building-packs-from-packs)从第一个 pack 做出第二个 pack。
新 pack 有相同的字段和自己的线路 ID：

```csharp
class StatusPayload { string message; }
class FinalStatusPayload : StatusPayload { } // 字段相同，新的 pack id

interface Job : Actor
{
    int Actor.MaxActiveInstances => 8;

    [L____________<Processing, JobStart>]
    struct Start { }

    [l____________<StatusPayload>]           // 状态保持
    [L____________<End, FinalStatusPayload>] // 状态向前转移
    struct Processing { }
}
```

你也可以用标签做同样的拆分。确保每个模式都无法匹配另一个模式的 pack。例如，pack 带有标签 `status` 和 `final_status`。普通的 `"status"` 也会匹配 `final_status`，agent 会报告 FSM 歧义。词边界把两个模式分开：

```csharp
[l____________(@"\bstatus\b")]
[L____________<End>(@"\bfinal_status\b")]
struct Processing { }
```

<a id="broad-inclusions-next-to-explicit-branches"></a>
#### 宽泛包含与显式分支并列

宽泛包含是整个主机、项目或递归作用域。它很容易认领同一作用域中另一分支在同一方已认领的 pack。为避免这一点，先声明显式分支。然后，从每个宽泛包含中移除这些分支在该方拥有的 pack。对每个使用宽泛包含的一方分别这样做：

- `l____________` 对应左侧，
- `____________r` 对应右侧，
- `_____lr_____` 的两半。

在函数组 Actor 中，作用域是整个 Actor：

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

        // DeviceB 声明的其余一切：Reading、Health
        [____________r<(DeviceB, X<(DeviceB.Ack, DeviceB.Nack)>)>]
        struct Others { }
    }
}
```

不带 `@` 的 `DeviceB` 是直接包含。因此，`X<>` 必须写在它后面。若用 `@DeviceB`（任意深度处的所有 pack），
`X<>` 写在任何位置都有效。见[用 X<> 在分支内移除 pack](#removing-packs-with-x-inside-a-branch)。

<a id="chain-or-function-group-the-two-shapes-of-an-actor"></a>
### 链或函数组：Actor 的两种形态

一个 Actor 的状态恰好具有两种形态之一。agent 根据分支判定形态：

- **链。** 至少一个状态有转移分支。各状态构成一台连通的状态机。**所有状态都必须能从初始状态经转移到达**，初始状态是第一个声明的状态。只有停留分支、并且有转移到达的状态，是链的普通状态。它是最终工作状态。没有分支从它引出，因此 Actor 停在那里直到连接结束，就像 [Actor0](#actor0-the-connections-own-actor) 中的 `Ready`。但在这个状态中，`[Deadline]` 或 `[Idle]` 限制仍可结束具名 Actor 的一个实例。见
  [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)。
- **函数组。** 没有任何状态有转移分支。FSM 从不移动。所有状态始终活跃。每个状态是一组具名的即发即弃操作。没有一方主导。不为对话创建实例。生成的类持有一个共享对象 `one`，它服务所有连接。

**混合两种形态是错误。** 只有停留分支、且没有转移到达的状态，不能与链并存：

```csharp
interface Work : Actor
{
    int Actor.MaxActiveInstances => 4;

    [L____________<Running, JobStart>]
    struct Start { }

    [l____________<JobChunk>]
    [L____________<End, JobDone>]
    struct Running { }

    [____________r<Note>] // 被拒绝：没有任何转移通向这里
    struct Overlay { }
}
```

<details>
<summary>agent 的错误消息</summary>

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

要改正，把孤立状态移到一个单独的 Actor 里。这个 Actor 是链旁的一个函数组：

```csharp
interface WorkNotes : Actor
{
    [____________r<Note>]
    struct Overlay { }
}
```

出于同样的原因，声明顺序很重要。如果链中第一个声明的状态只有停留分支，它就是没有出路的初始状态。链的其他状态不可达，同一个错误会把它们列为孤立状态：

```csharp
interface Work : Actor
{
    int Actor.MaxActiveInstances => 4;

    [l____________<JobChunk>]          // ✗ 最先声明，因此是初始状态 - 而且没有任何东西从它引出
    struct Running { }

    [L____________<Running, JobStart>] // 被报告为孤立
    struct Start { }
}
```

如果你先声明 `Start`，同样的两个状态就构成一条有效的链。

![三个并排的 Actor。左侧，标记为有效：一条链。Start 经转移指向 Running。Running 有停留自环和指向 End 的转移。由转移到达的最终状态 Ready 只有停留自环。说明文字指出所有状态都能从第一个声明的状态到达。它还指出分发表是当前状态的分支，按方划分。中间，标记为有效：一个包含三个状态的函数组。每个状态只有停留自环，状态之间没有箭头。三个状态全部高亮为同时活跃。说明文字指出分发表是所有状态一起，按方划分，并且不创建实例。右侧，标记为拒绝：链 Start 到 Running 到 End。它旁边是一个单独的状态 Overlay，带停留自环，没有箭头指向它。说明文字引用错误“illegally mixes linked and isolated states”，并说要把该状态移到它自己的 Actor 中。](docs/img/dev-12-actor-shapes.zh-CN.svg)

|  | 链 | 函数组 |
|---|---|---|
| 有转移分支 | 是，至少一条 | 无 |
| 同时活跃的状态 | 仅当前状态 | 所有状态 |
| 线路 ID 唯一性 | 每状态、每方 | 跨所有状态、每方 |
| 谁主导 | 当前状态中有转移分支的一方 | 没有一方：双方平等 |
| 实例 | 创建与结束，见 `MaxActiveInstances` | 无：一个共享对象。agent 忽略 `MaxActiveInstances` 并显示一条警告 |
| agent 消息中的名字 | “Stateful Actor” | “Singleton Actor” |

具名链 Actor 必须声明 `MaxActiveInstances`。唯一例外是形态恰好是一次 RPC 调用的 Actor（Call → Reply → End）。函数组 Actor 不需要 `MaxActiveInstances`。两条规则见
[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)。

<a id="multi-path-transitions-and-loops"></a>
### 多路径转移与循环

一个有多种可能结果的状态有多条转移分支。每条分支有自己的目标。这些分支全部属于主导该状态的一方。接收方通过线路 ID 得知结果：

```csharp
interface Vault : Actor
{
    int Actor.MaxActiveInstances => 4;

    [L____________<Evaluating, AccessRequest>]
    struct Start { }

    [____________R<VaultOpen, (AccessGranted, LimitedAccessGranted)>] // 成功，有两种变体
    [____________R<Close, AccessDenied>]                               // 失败：连接关闭
    struct Evaluating { }

    [_____lr_____<VaultData>]        // 双方交换数据，状态不变
    [L____________<End, VaultLeave>] // Client 离开，对话结束
    struct VaultOpen { }
}
```

目标可以往回指。因此，链可以成环。下面的连接有：

- 离开它的第一个状态的两条出路，
- 一个对话只穿过的状态，
- 一个刷新循环。

```csharp
interface Viewing : Connects<Editor, Viewer>
{
    [L____________<LayoutSent, Layout>] // 先发布局...
    [L____________<Operate, Document>]  // ...或者直接发文档
    struct Start { }

    [L____________<Operate, Document>] // 只被穿过：文档跟在布局之后
    struct LayoutSent { }

    [____________r<ShowCode>]          // Viewer 的命令，状态不变
    [____________R<Refresh, UpToDate>] // Viewer 请求最新数据
    struct Operate { }

    [L____________<Operate, (Document, UpToDate)>] // 最新数据，或"什么都没有变"
    struct Refresh { }
}
```

登录循环也是同样的形状。在状态 `One` 中，双方都发送普通 pack。右侧用
`[____________R<Live, Login>]` 让对端登录。在 `Live` 中，双方发送同样的普通 pack，而 `[____________R<One, Logout>]` 指回去。

<a id="grafting-a-flow-from-another-actor"></a>
### 从另一个 Actor 嫁接一段流程

转移的目标可以是另一个 Actor 中声明的状态，也可以是另一条连接中的状态。此时 agent 会把那段流程**嫁接**进当前 Actor：

1. agent 从初始状态开始遍历状态图。
2. 如果一条分支指向当前 Actor 之外的状态，agent 把该状态连同其分支复制过来。然后它把这条分支指向副本。
3. agent 从副本继续遍历。它还复制从副本可达的所有状态。它在 `End` 和
   `Close` 处停止。

因此，你可以把一个可复用的块写一次，然后嫁接进任意多个 Actor。例如一套标准的拆除流程或错误流程：

```csharp
interface Link : Connects<Client, Server>
{
    // 一段可嫁接进其他 Actor 的拆除流程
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
        [L____________<CommonFlows.Leaving, JobCancel>] // Leaving 和 Closing 被复制进 Job
        struct Running { }
    }
}
```

嫁接之后，`Job` 有四个状态：`Start`、`Running`、`Leaving` 和 `Closing`。

嫁接的细节：

- **你可以使用任何能解析到该状态的 C# 名称。** 它可以是相对名称，例如 `CommonFlows.Leaving`。对另一条连接中的状态，它可以是完全限定名，例如 `com.demo.actors.Demo.Shared.CommonFlows.Leaving`。
- **每个外部状态在每个 Actor 中只复制一次**，无论有多少条分支指向它。
- **副本保留其原始状态的编号。** 副本不会在目标 Actor 中得到新编号。
- **分支字母保持其位置。** 在副本中，`L` 仍然指得到副本的那条连接的第一台主机。如果源连接的主机顺序不同，块会交换两方。
- **源块也是一个 Actor。** 上面的 `CommonFlows` 也是 `Link` 的一个 Actor，有自己生成的类。agent
  像检查其他 Actor 一样检查它。如果它的形态是 Call → Reply → End，它不需要 `MaxActiveInstances`。更长的块则需要。
- **状态名必须保持唯一。** 如果嫁接进来的状态与本地状态同名，agent 会停止。报告：
  - 打印该 Actor 的完整状态表，
  - 把每个状态标记为 `(Original)` 或 `(Grafted from X, original line: N)`，
  - 用 `[!]` 标出冲突，
  - 以“State name collision detected. Reusable FSM blocks must be grafted into Actors where their state names do not
    conflict with existing ones.”结尾。

  请在目标 Actor 中或在块中重命名该状态。

<a id="what-the-generator-produces-for-actors-and-states"></a>
### 生成器为 Actor 和状态产出什么

对每个 Actor，生成器产出一个类，例如 `Actor0` 或 `Job`。这个类位于一个命名空间中，命名空间以连接以及分组接口（如果有）命名。在类中，`State` 为每个状态持有一个嵌套类，嫁接来的副本也是如此。`State` 还持有内置的 `CLOSE_` 和 `END_`：

| 生成的成员                                                                                              | 说明                                                                                                                                                                                                                                                                                          |
|------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `State.<Name>.ONE`                                                                                   | 该状态的唯一实例（状态不持有数据） |
| `State.<Name>.uid`                                                                                   | 该状态的编号。嫁接的副本携带其原始状态的编号，因此一个 Actor 的两个状态可能共享同一个编号。                                                                                                                                                                              |
| `State.O`                                                                                            | 初始状态的实例                                                                                                                                                                                                                                                                 |
| `State.<Name>.Transmitter`，经 `State.<Name>.ONE.transmitter` 访问                                    | 该主机在该状态下可发送的每个 pack 对应一个发送方法：带字段的 pack 用 `send(pack, conn)`，空 pack 用 `send_<Pack>(conn)`。在 Java 中，Value Pack 用 `send_<Pack>(value, conn)`。在具名 Actor 中，每个发送方法还把 Actor 实例作为最后一个参数。 |
| `State.<Name>.OnReceiveD.<Pack>.handlers` (C#), `State.<Name>.OnReceived.<Pack>.handlers` (Java)     | 在该状态下收到该 pack 之后运行的处理器                                                                                                                                                                                                                           |
| `State.<Name>.OnSerializeD.<Pack>.handlers` (C#), `State.<Name>.OnSerialized.<Pack>.handlers` (Java) | 从该状态发出该 pack 之后运行的处理器                                                                                                                                                                                                                             |
| `OnActivate`                                                                                         | 进入该状态时运行的注入点。它还会在连接上设置该状态的 `[TransmitTimeout]` 和它的阶段（`[ReceiveTimeout]`）。                                                                                                                                          |
| `CLOSE_`                                                                                             | 进入时启动连接的最后一次传输：队列中的 pack 被发出，然后连接关闭                                                                                                                                                                                   |
| `END_`                                                                                               | 进入时释放该 Actor 实例（对 Actor0：回到初始状态） |

处理器类的名字是 pack 的路径加下划线，例如 `Server_Invitation`。处理器得到以下参数：

- pack（空 pack 没有 pack 参数），
- 连接，
- Actor 实例，
- 在这个 pack 之后 Actor 所处状态的发送器。

在转移 pack 之后，这是目标状态的发送器。在停留 pack 之后，这是当前状态的发送器。在通向 `End` 或 `Close` 的 pack 之后，处理器得不到发送器。如果该主机在下一个状态中不能发送任何东西，处理器也得不到发送器。因此，处理器只能用下一个状态允许的 pack 来回应。

<details>
<summary>Dart 的细节</summary>

Dart 没有嵌套类型。在 Dart 中，状态是顶层类，例如 `Room_State_Start` 以及它的
`Room_State_Start_Transmitter`。Actor 的类以静态成员的形式给出 C# 的名字：
`Link.Room.State.O.transmitter.send_RoomJoin( pack, conn, actor )`、`Room.State.Start.ONE`、
`Room.State.Start.OnReceiveD.RoomJoin.handlers.subscribe( f )`。其他示例：

- 函数组：`Notify.Messages.send_Note( note, conn )`，
- RPC 应答方：`ping.OnReceiveD.Ping.handlers`，
- 连接事件：`Connection.OnEvent.handlers`。

连接的文件也导出它的 Actor。因此，把 `Link/Connection.dart` 作为 `Link` 导入一次，就能访问
`Link.Room`。只有类型的名字保持扁平，例如 `Room_State_Inside_Transmitter`。

</details>

当转移 pack 被发送或接收时，生成的代码按以下顺序执行这些步骤：

1. Actor 的状态改变（`OnNewState`）。在有 epoch 的 Actor 中，这还会递增 epoch。
2. 你的处理器运行。
3. 新状态的 `OnActivate` 运行。

两台主机在同一个 pack 上做相同的移动。因此，它们的 FSM 副本保持同步，不需要额外的 pack。

每个状态还守卫自己的 pack。pack 发出前，当前状态会检查它的线路 ID。如果状态不允许该 pack，状态会拒绝它。然后状态以
`DISCARDED_BYSTATE`（“Sending unexpected id ... at State ...”）把该 pack 报告给发送器的错误处理器。在接收方，状态可能收到它不期望的 id。
它把这个 id 报告给接收器的错误处理器（“Receiving unexpected id ... at State ...”）。

下面是 AdHoc 的 `Communication` 连接的 Agent 方，用 C# 写成（见
[真实状态机](#a-real-state-machine-adhocs-communication-connection)）：

```csharp
// VersionMatching 中的 Server.Invitation（一个空 pack）把 Actor0 移到 Login：处理器得到 Login 的发送器
Actor0.State.VersionMatching.OnReceiveD.Server_Invitation.handlers += (conn, actor, transmitter) =>
{
    PersonalVolatileUUID(out var hi, out var lo); // Agent 的一个辅助方法，不是生成的
    transmitter.send(new Agent_.Login { uuid_hi = hi, uuid_lo = lo }, conn);
};

// Server.Progress 是 Project 的一条停留分支：状态不变。Agent 在 Project 中不发送任何东西，
// 所以处理器得不到发送器
Actor0.State.Project.OnReceiveD.Server_Progress.handlers += (pack, conn, actor) => TaskProgress.show(pack);

// 第一个 pack 从初始状态发出
Actor0.State.O.transmitter.send(new Agent_.Version { uid = (ushort)VER }, connection);
```

Server 方用 Java 写成，它用 `LoginResponse` 的发送器回应登录：

```java
Actor0.State.Login.OnReceived.Agent_Login.handlers.add(
        (pack, conn, actor, transmitter) -> transmitter.send_Server_Invitation(conn)); // State.LoginResponse.Transmitter
```

实例创建、限额、池化以及调用你的处理器的线程，见
[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)。

<a id="worked-state-machine-examples"></a>
### 状态机实例演练

这些示例使用完整 Actor。因此，它们声明了 `MaxActiveInstances`（见
[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)）。agent 接受该属性的两种写法：
`int Actor.MaxActiveInstances => N;` 和 `int MaxActiveInstances => N;`。

**接力棒传递：主导权在两方之间交替。** 每个状态由一方主导。主导权从一方传到另一方，直到握手结束：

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

**一方流式发送，另一方掌控。** Client 是跟随方，自由发送数据。只有 Server 移动状态。Server 掌控状态，是因为状态就是这样写的，而不是因为它是服务器：

```csharp
interface TelemetryStream : Actor
{
    int Actor.MaxActiveInstances => 4;

    [l____________<(SensorData, GpsCoords)>] // Client 流式发送，状态不变
    [____________R<Paused, PauseCmd>]        // Server 暂停流
    [____________R<Close, Terminate>]        // Server 结束整条连接
    struct Active { }

    [____________R<Active, Resume>]
    struct Paused { }
}
```

**共同协作，一个定稿方。** 双方都能编辑，只有 Client 可以定稿。然后由 Server 决定：

```csharp
interface CollaborativeEdit : Actor
{
    int Actor.MaxActiveInstances => 5;

    [_____lr_____<(TextInsert, TextDelete, CursorMove)>] // 双方都能编辑
    [L____________<Reviewing, FinalizeDoc>]              // 只有 Client 可以定稿
    struct Editing { }

    [____________R<Editing, (Approved, NeedsChanges)>]
    struct Reviewing { }
}
```

<details>
<summary>一行写完整个项目</summary>

在项目上用 `@` 时，双方都可以发送项目的所有可传输 pack。状态永远不变。这是一个只有一个状态的函数组：

```csharp
public interface GameProject
{
    class UserPoint    { float X; float Y; float Z; }
    class PlayerAction { int ActionId; }
    class ServerUpdate { int Health; }
    // ...更多 pack，在项目中、在主机中、嵌套在 pack 中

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

`@GameProject` 收集项目中任何位置声明的 pack。如果不写 `@`，`<GameProject>` 只会给出主机之外的那些 pack。

</details>

<a id="a-real-state-machine-adhocs-communication-connection"></a>
### 真实状态机：AdHoc 的 Communication 连接

AdHocAgent 通过 `Communication` 连接与生成器对话。这个连接位于 AdHoc 对其自身协议的描述 `AdhocProtocol.cs` 中。整个连接就是 Actor0 的状态机：状态直接写在连接体中。下面的代码不显示 agent 写进实际文件里的 `/*…*/` 编号标记。

```csharp
interface Communication : Connects<Agent, Server>
{
    // 一个命名 Pack Set：Server 的两个最终答复
    interface Info_Result : _<(Server.Info, Server.Result)> { }

    [TransmitTimeout(12)]
    [L____________<VersionMatching, Agent.Version>] // Agent 以自己的版本号开场
    struct Start { }

    [TransmitTimeout(1)]
    [____________R<Login, Server.Invitation>] // 版本被接受
    [____________R<Close, Server.Info>]       // 版本被拒绝，附原因
    struct VersionMatching { }

    [L____________<LoginResponse, Agent.Login>]
    struct Login { }

    [TransmitTimeout(12)]
    [____________R<TodoJobRequest, (Server.Invitation, Server.InvitationUpdate)>] // 被接受，可能附一个新的 UUID
    [____________R<Close, Server.Info>]                                          // 被拒绝
    struct LoginResponse { }

    [TransmitTimeout(2)]
    [L____________<Project, Agent.Project>] // 任务：用于生成的描述
    struct TodoJobRequest { }

    [ReceiveTimeout(600)]
    [____________R<Close, Info_Result>] // 结果，或没有结果的原因
    [____________r<Server.Progress>]    // Server 正在做什么，可重复任意多次
    struct Project { }
}
```

![AdHoc 协议的 Communication 状态机，画成一个 U 形。上方从左到右是 Start、VersionMatching 和 Login。下方从右到左是 LoginResponse、TodoJobRequest 和 Project。终态 Close 在中间。由 Agent 主导的 Start 在 Agent.Version 上进入 VersionMatching。由 Server 主导的 VersionMatching 在 Server.Invitation 上进入 Login，或在 Server.Info 上进入 Close。由 Agent 主导的 Login 在 Agent.Login 上进入 LoginResponse。由 Server 主导的 LoginResponse 在 Server.Invitation 或 Server.InvitationUpdate 上进入 TodoJobRequest，或在 Server.Info 上进入 Close。由 Agent 主导的 TodoJobRequest 在 Agent.Project 上进入 Project。由 Server 主导的 Project 在 Server.Progress 上自循环，并在 Server.Info 或 Server.Result 上进入 Close。Agent 发出的 pack 的箭头为橙色。Server 发出的 pack 的箭头为蓝色。每个声明了超时的状态都显示该超时。Login 没有声明超时。](docs/img/dev-12-communication-fsm.zh-CN.svg)

一次运行的过程：

| 状态             | 主导方  | 发送的 pack                                                            | 下一状态                 |
|-------------------|--------|-----------------------------------------------------------------------|----------------------------|
| `Start`           | Agent  | `Agent.Version`                                                       | `VersionMatching`          |
| `VersionMatching` | Server | `Server.Invitation` / `Server.Info`                                   | `Login` / `Close`          |
| `Login`           | Agent  | `Agent.Login`                                                         | `LoginResponse`            |
| `LoginResponse`   | Server | `Server.Invitation` 或 `Server.InvitationUpdate` / `Server.Info`      | `TodoJobRequest` / `Close` |
| `TodoJobRequest`  | Agent  | `Agent.Project`                                                       | `Project`                  |
| `Project`         | Server | `Server.Progress`（停留，重复）/ `Server.Info` 或 `Server.Result`     | `Project` / `Close`        |

这个示例展示了：

- 主导权在 Agent 和 Server 之间逐状态交替。
- `VersionMatching` 和 `LoginResponse` 各有两个出口。
- `Info_Result` 是一个用作分支 `PACKS` 的命名 Pack Set。
- `Project` 有一条停留分支（`Progress`），同时有一条终止转移。
- 整个连接的超时写在 Actor0 的状态上：发送限制，以及 `Project` 上的阶段。

这台状态机的 Agent 方处理器见
[生成器为 Actor 和状态产出什么](#what-the-generator-produces-for-actors-and-states)。Agent 在这次交换前后所做的事情，见
[AdHocAgent](#adhocagent)。

<a id="actor-state-and-branch-rules-at-a-glance"></a>
### Actor、状态与分支规则一览

| 规则                                                                                                                                                                        | agent 的检查                      |
|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-------------------------------------------|
| 一条物理连接至少有一个 Actor，且至少有一个状态。                                                                                                       | 错误                                     |
| Actor 不声明在另一个 Actor 内部。Actor 的名字和它最外层分组的名字都不是生成的连接自己使用的名字。 | 错误。在控制台中，agent 提议一个新名字并重命名该 Actor（这类名字的退出码为 123） |
| 状态是连接或 Actor 内部的空 struct，至少带一个分支特性。那里的每个 struct 都是一个状态。                                              | 错误（退出码 22） |
| 初始状态是你声明的第一个状态。                                                                                                                                | -                                         |
| 只有当连接体声明了状态时，Actor0 才存在。                                                                                                                | -                                         |
| 一个 Actor 要么是链（从第一个状态可以到达每个状态），要么是函数组（只有停留分支）。它永远不会两者兼有。                                                            | 错误                                     |
| 具名链式 Actor 声明 `MaxActiveInstances`。例外是形状为 Call → Reply → End 的 Actor（[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)）。 | 错误                                     |
| 分支特性只放在 struct 上。没有接口派生自 RPC 标记 `L____________` / `____________R`。                                                    | C# 错误 / 错误                          |
| 状态名在一个 Actor 内唯一。嫁接的副本也计入。                                                                                                                  | 错误，附状态表                   |
| 一个状态的转移分支全都属于同一侧。                                                                                                                         | 错误                                     |
| 转移的目标是本 Actor 的一个状态（或通过嫁接，另一个 Actor 的状态）、`End` 或 `Close`。                                                                                 | 错误                                     |
| 在一个状态（链）或一个 Actor（函数组）中，每一侧对一个 pack 只认领一次。两条停留分支中的重复也计入。                                                                | 错误：FSM AMBIGUITY 报告               |
| 分支的 `PACKS` 列出 pack、主机、项目、命名 Pack Set、过滤模板、`_<>`、`X<>`。不允许写连接。                                              | 错误                                     |
| 过滤模式是合法的正则表达式。                                                                                                                                      | 错误                                     |
| 一个 Actor 至少有一个要发送的 pack。                                                                                                                                     | 错误                                     |
| 不带 `@` 的项目或主机不添加任何 pack，但它的嵌套作用域里有 pack。                                                                                         | 警告                                   |
| 过滤器旁边是没有 `@` 作用域的 `PACKS`。                                                                                                                           | **被静默忽略**                      |
| `X<...>` 放在你要它移除的直接 pack 之前。                                                                                                                | **静默地什么也不移除**              |
| `PACKS` 中出现 `Close` / `End`。                                                                                                                                             | 被忽略                                   |

分支特性不参与特性替换。连接修改器可以给被导入的连接添加 Actor 和 Actor0 的状态。但修改器不改变已有的状态：该状态的分支保持其项目所写的样子（见[用于连接的 Modify<>](#modify-for-connections)）。完整的特性目录（含分支特性）见[特性](#attributes)。

---

<a id="actor-kinds-and-the-actor-at-runtime"></a>
## Actor 的种类与运行时的 Actor

*模型：项目 → 主机 → 连接 → **Actor** → 状态 → 分支 → pack → 字段 · 流程：描述 → 生成的代码 → **运行时，你的代码在 Actor 中***

[Actor、状态、分支](#actors-states-branches) 定义了 Actor，并说明如何编写它的状态和分支。本章接着那一章，说明：

- 描述可以产出哪几种 Actor，
- 每种 Actor 有多少实例、何时存在，
- RPC 方法如何变成 Actor，
- `MaxActiveInstances` 如何设定对话的并发度，
- 实例如何开始和结束，
- 生成器做出实例之后，你自己的代码放在哪里。

<a id="four-kinds-of-actor"></a>
### 四种 Actor

每个 Actor 都属于一条连接。生成器从一个 Actor 做出什么，只取决于两件事：

- 它状态机的形状。它是由转移分支连接起来的状态链，或是一组没有转移的状态。见 [Actor、状态、分支](#actors-states-branches)。
- `MaxActiveInstances` 的值。

| 种类                     | 来源                                                                                       | 实例                                                                         | 标识（线上地址） | `MaxActiveInstances`    | 结束方式                                                                 |
|:-------------------------|:------------------------------------------------------------------------------------------------------|:----------------------------------------------------------------------------------|:---------------------------------------|:------------------------|:------------------------------------------------------------------------|
| **Actor0**               | 直接声明在连接体中的状态                                                       | 每条连接恰好一个，每侧各一个                                          | 固定                                  | 恒为 1                | 随连接                                                     |
| **函数组 Actor** | 状态只有非转移分支的 Actor                                             | 每个对话没有实例：每台主机一个共享对象                          | 固定：Actor 的类型                | 被忽略，附警告 | 永不                                                                   |
| **RPC Actor**            | 一个 RPC 方法，或形状恰好为 `Call → Reply → End` 且不声明 `MaxActiveInstances` 的 Actor | 调用方：每次调用一个已注册的实例。应答方：每个请求一个池化上下文 | 动态：调用方实例的地址 | 不限，隐含      | 回复发出后                                                 |
| **有状态 Actor**       | 状态构成由转移分支连接的链的 Actor                                    | 每个对话一对（每台主机一个实例），直到上限           | 动态：类型 + 实例               | 必须声明                | 在 `End` 或 `Close`、由 `[Deadline]` / `[Idle]`，或随连接 |

![两台主机之间有一条连接。左右两列展示每种 Actor 在每台主机上存在什么。Actor0 是整个连接的一对相连实例。函数组 Actor 是每台主机上一个共享对象，位于连接之外，服务所有连接。一次 RPC 调用在调用主机上是一个已注册的调用方实例，它在 Reply 中等待。在应答主机上，它是一个小型的池化上下文，不注册。有状态群集是许多实例对。每对有自己的动态地址，把它的两个实例连在一起。组播 Actor 是实例对加上一个固定的组地址，组地址把一次播送发给所有成员。](docs/img/dev-13-actor-kinds.zh-CN.svg)

**标识决定成本。** pack 中的地址说明对端的哪个对象来处理这个 pack：

- *绑定到类型。* 函数组 Actor 的 pack 只携带 Actor 的类型。不为每个对话创建或跟踪任何东西。在连接打开期间，你可以随时发送
  Actor 声明的每个 pack，从分支允许的每台主机发出。
- *绑定到动态回调地址。* RPC 调用方取一个实例，请求携带该实例的地址。应答方把答复发到那个地址，不保留任何注册。
- *绑定到类型 + 实例。* 有状态 Actor 的两个实例（每台主机一个）共享一个动态地址。因此，每个 pack 都恰好在这两个实例之间
  传输。两个实例都运行同一台状态机的副本。这台状态机是这场对话的唯一事实来源。epoch 保护它不受过期 pack 的影响。见
  [Actor、状态、分支](#actors-states-branches)。

**一对中的第二个实例如何出现。** 开启对话的一侧用生成的 `Acquire` 取一个实例。这个实例的第一个 pack 携带新地址和 epoch 0。
这个 pack 到达时，对端的连接在该地址下找不到实例。它从该 Actor 的池中取一个实例，并把它注册在该地址下。这场对话之后的所有 pack
都交给那个实例。

一个 pack 可能发往对端现在不认识的地址，而它的 epoch 不是 0。这样的 pack 属于一场在该侧之前已经结束的对话。对端丢弃它。

![左侧主机是 Client，右侧主机是 Server。每台主机都有按地址登记的连接实例和一个 Job 实例池。第 1 步：Client 用 Acquire 从池中取出一个 Job。它发送带地址 A1
和 epoch 0 的 JobStart。Server 在 A1 下找不到实例。它从池中取出一个实例并登记在 A1 下。第 2 步：对话之后的所有 pack 都在 A1 下的两个实例之间往来。
两个实例现在都在 Running，epoch 为 1。第 3 步：一个发往地址 A9、epoch 为 3 的 JobChunk 到达。Server 不认识 A9。因为 epoch 不是 0，该 pack 属于之前已经结束的对话。
Server 丢弃该 pack。](docs/img/dev-13-pair-birth.zh-CN.svg)

**该用哪种。**

- 不控制任何工作流的相关单向通知和状态更新：函数组 Actor。它没有会话要跟踪，没有实例要分配。
- 一次请求配一个答复：RPC 方法。
- 多个步骤的交换（握手、文件传输、协同编辑）：有状态 Actor。

Actor0 是连接自己的状态机。见 [Actor、状态、分支](#actors-states-branches)。状态全是即发即弃的 Actor0 也是一个函数组 Actor。

| 交换                                  | 种类                 | 你写的内容（取自下面的示例）                             |
|:----------------------------------------------|:---------------------|:---------------------------------------------------------------------|
| Client 记录事件，没有人回答        | 函数组 Actor | `[l____________<(StringMessage, WarningEvent)>] struct LogEvent { }` |
| Client 提问，Server 回答一次      | RPC 方法           | `(L____________, Pong) ping(Ping req);`                              |
| 启动一个作业，发送块，然后完成或取消 | 有状态 Actor       | `interface Job : Actor { int Actor.MaxActiveInstances => 8; … }`     |

- ✗ 不要：用有状态 Actor 记录日志事件：每个事件都要付出一次 `Acquire`、一对实例和一次 `Release`。
- ✓ 应该：用函数组 Actor：它的 `send` 随时可用，且不分配任何对象。

<a id="function-group-actor"></a>
### 函数组 Actor

**函数组 Actor** 是其状态只使用非转移分支（`l____________`、`____________r`、
`_____lr_____`）的 Actor。它从不改变状态。因此，它的每个状态都是一组有名字的单向函数。这些函数在两台主机上始终可用。

agent 的消息把这一类称为“Singleton Actor”。本手册称它为*函数组 Actor*。本手册用*单实例*表示
`MaxActiveInstances => 1`，那是另一回事。

函数组 Actor 的操作是**即发即弃**。一台主机发出一个 pack，不期待应答。状态机不改变它的状态。因为
没有分支是转移分支，所以没有哪一侧主导状态：两侧是平等的。

<a id="declaring-a-function-group-actor"></a>
#### 声明一个函数组 Actor

看下面这组 C# 重载：

```csharp
// 普通 C#，不是描述：在连接体中，void 方法是错误
void LogEvent();
void LogEvent(StringMessage msg);
void LogEvent(WarningEvent ev);
void LogEvent(ErrorEvent ev);
```

在描述中，这样一组重载变成一个状态。这个状态的分支列出所有参数 pack。接收方按线路 ID 找到对应的重载（见
[Actor、状态、分支](#actors-states-branches)）。

许多相关的组变成一个 Actor 的许多状态。这是紧凑形式：每个状态都是一个始终可用的函数组。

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
                // Client 以无参数或三种 pack 之一调用 LogEvent
                [l____________<(NoArg, StringMessage, WarningEvent, ErrorEvent)>]
                struct LogEvent { }

                // Client 报告其状态：完整的或部分的
                [l____________<(StatusPayload, PartialStatus)>]
                struct UpdateStatus { }
            }
        }
    }
}
```

**不存在 void 参数。** 每个分支都携带一个具体的 pack。对于没有参数的函数，每个项目声明一个空 pack
（`class NoArg { }`）。然后把它与该状态的其他 pack 一起列出。如果你按文档标签而不是按列表来选择该状态的 pack，
也给 `NoArg` 打上标签。把标签写在 pack 表中，与该状态的其他 pack 放在一起（[编号表](#numbers-tables)）。

**按标签选择 pack。** pack 可以在其 `///` 注释中或 pack 表中带有诸如 `log_events` 的标签。这样，分支可以
按标签而不是按列表选择它们：`[l____________("log_events")]`。四个可选参数 `(KeepDoc, SkipDoc, KeepName, SkipName)`
以及命名一组 pack 的所有其他方式，见 [Pack Sets](#pack-sets)。

这个实际示例使用两个方向。Server 推送通知和告警，Client 发送标志：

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
#### 生成器为函数组 Actor 生成什么

Actor 类有一个静态的共享对象（C# 中的 `one`）。该主机的所有连接都使用这个对象。它的 id 是 Actor 的类型。它的 epoch
永远是 0。它的 `Release` 什么也不做，因为没有实例可释放。

每个状态得到：

- 本主机在该状态中发送的每个 pack 各一个静态 `send` 重载，
- 本主机在该状态中接收的每个 pack 各一个处理器列表。

在 C# 中，在上面示例的 Client 上：

```csharp
// 随时发送一个 Flag：无需获取，无需释放
Notify.Flags.send(flag, conn);

// 来自 Server 的 Note 在这里意味着什么
Notify.Messages.OnReceiveD.Note.handlers += (note, conn, actor) => Show(note);
```

<a id="rules-for-function-group-actors"></a>
#### 函数组 Actor 的规则

| 规则 | agent 的行为 |
|:--|:--|
| Actor 中没有转移分支 | 该 Actor 是一个函数组，是整台主机的一个全局对象。不需要 `MaxActiveInstances` |
| 在它上面声明了 `MaxActiveInstances` | 忽略，并给出警告 *“has no transitions: its states are fire-and-forget functions, served by one shared object, so its MaxActiveInstances means nothing and is ignored”*。agent 也清除组播 `+N`。Actor0 不得到警告 |
| 一侧在它的两个状态中发送同一个 pack | 错误：它的所有状态同时处于活跃状态。因此，一侧的线路 ID 必须在整个 Actor 中唯一（[Actor、状态、分支](#actors-states-branches)） |
| 非转移状态与链在同一个 Actor 中 | 错误：一个 Actor 是链或函数组，永远不会两者兼有（[Actor、状态、分支](#actors-states-branches)） |

第三条规则最常在空 pack `NoArg` 上引起错误，即一个 Actor 的两个函数都没有参数时：

```csharp
interface MyFunctions : Actor
{
    [l____________<(NoArg, StringMessage)>]
    struct LogEvent { }

    // ✗ 错误：Client 已经在 LogEvent 中发送 NoArg，接收方无法区分这两个函数
    [l____________<(NoArg, StatusPayload)>]
    struct UpdateStatus { }
}
```

✓ 应该：给第二个函数一个自己的空 pack（`class NoStatus { }`）。或者把它的状态放进另一个函数组 Actor。

> [!NOTE]
> 一个声明了 `int MaxActiveInstances => UNLIMITED;` 的函数组 Actor 可以编译。但这一行什么也不做：它只产生
> 上面的警告。删掉它。

<a id="rpc-methods"></a>
### RPC 方法

**RPC 方法**是连接体中、或连接体内普通分组接口中的 C# 方法。结构化虚拟连接
也可以包含 RPC 方法（[虚拟连接与中继](#virtual-connections-and-relays)）。agent 把每个 RPC 方法变成一个 Actor，它的
状态机有两个状态：`Call → Reply → End`。

- 方法的返回类型是一个元组，由方向标记和回复 pack 组成。
- 方法的唯一参数是请求。

```csharp
(L____________, UserProfile) GetUser(UserId id);   // Left 用 UserId 调用 GetUser，Right 用 UserProfile 回复
```

在返回元组中，`L____________` 和 `____________R` 是来自 `org.unirail.Meta` 的标记接口。它们不是同名的分支特性。
你只在返回元组中写这些标记。

<a id="unidirectional-request-response-rpc"></a>
#### 单向请求-响应（RPC）

一台主机调用，并期待另一台主机给出结果。**返回元组内**的标记指出**发送请求**的主机。
对端主机总是应答。

| 返回元组中的标记 | 调用方（发送请求） | 应答方 |
|:--|:--|:--|
| `L____________` | 连接的左侧主机 | 右侧主机 |
| `____________R` | 右侧主机 | 左侧主机 |
| 无 | 每台主机（见[双向请求-响应](#bidirectional-request-response)） | 另一台主机 |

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
            // Client 提问，Server 回答
            (L____________, Pong) ping(Ping req);

            // Server 提问，不带参数
            (____________R, Status) status(NoArg _);

            // 两种请求、两种答复：每种恰好发送一个
            (L____________, FileData, NotFound) FetchFile((FileName, FileId) query);

            // 任一侧都可以提问：两个 Actor，lookupL 和 lookupR
            (Found, Nope) lookup(Query q);
        }
    }
}
```

方法 `ping` 是下面这个 Actor 的简写。你也可以自己写出这个 Actor：

```csharp
interface ping : Actor          // 不写 MaxActiveInstances：这个确切形状和方法一样被设为不限
{
    [L____________<Reply, Ping>]   // 调用方主导 Call
    struct Call { }

    [____________R<End, Pong>]      // 应答方主导 Reply
    struct Reply { }
}
```

| agent 合成的内容 | 值 |
|:--|:--|
| Actor 名 | 方法名（`ping`）。如果没有标记：`<name>L` 和 `<name>R` |
| 状态 `Call`，编号 0 | 一条由调用方主导的转移分支。它的 pack 是请求。它的目标是 `Reply` |
| 状态 `Reply`，编号 1 | 一条由应答方主导的转移分支。它的 pack 是回复。它的目标是 `End` |
| `MaxActiveInstances` | 不限 |
| 位置 | 外层连接或分组接口的一个 Actor，在 Actor0 旁边（不在 Actor0 内部） |
| 持久编号 | agent 把它以 `/*…*/` 注释写在方法名之后（[编号表](#numbers-tables)） |

**请求和回复都是 Pack Set。** 参数类型接受分支的 `PACKS` 所接受的一切。返回元组中标记之后的每个元素也接受这些
（[Pack Sets](#pack-sets)）：

- 一个 pack，
- 一个命名的 Pack Set，
- 带或不带 `@` 的 `Project`/`Host`/`Pack` 作用域，
- 就地 `_<…>`，
- `X<…>` 排除，
- 过滤器模板，
- 这些的元组。

要表示多个请求变体，用一个元组作为参数类型。要表示多个回复变体，用多个元组元素。在这两种情况下，
这些元素都是**备选**：恰好发送集合中的一个 pack。它们不是 C# 值元组的字段。

返回元组的元素构成**一个**集合。因此，一个元素中的 `X<…>` 也会移除其他元素指出的 pack。你可以把这些
pack 和 Pack Set 声明在项目中的任何位置，在连接之前或之后。agent 在读完所有 pack 之后解析它们。

```csharp
// ✗ 不要：指望一个请求里同时有名字和 id：调用方要么发送 FileName，要么发送 FileId，从不同时发送两者
(L____________, FileData, NotFound) FetchFile((FileName, FileId) query);

// ✓ 应该：当请求需要两个值时，把它们做成一个 pack 的字段
class FileQuery { string name; long id; }
(L____________, FileData, NotFound) FetchFile(FileQuery query);
```

```csharp
interface CPURequest : _<(ForPeriod, ForRange)> { }   // 一个命名 Pack Set

interface TelemetryLink : Connects<Dashboard, Server>
{
    (L____________, CpuList)                         getCPU(CPURequest req);          // 一个命名 Pack Set 作为请求
    (L____________, _<@Replies>, X<Replies.Legacy>)  ask(RecentOnly<@Requests> req);  // 一个作用域减去一个 pack；一个过滤器模板
}
```

在这段摘录中，`Replies` 和 `Requests` 是带有嵌套 pack 的 pack。`RecentOnly<SCOPE>` 是一个过滤器模板。主机和
其他 pack 声明在项目的另一部分中。每种形式选择什么，见 [Pack Sets](#pack-sets)。

<a id="what-the-generator-produces-for-an-rpc-method"></a>
#### 生成器为 RPC 方法生成什么

RPC 的两台主机得到不同的代码，因为它们的职责不同。

**调用方**得到一个完整的 Actor 类。一次调用经过这些步骤：

1. `Acquire(conn)` 从该 Actor 的池中取出一个实例。它把实例注册到连接上，并把它置于 `Call`。
2. 请求通过 `Call` 状态的发送器发出。这个发送器把实例移到 `Reply`。
3. 回复在 `Reply` 中到达，它的处理器运行。
4. 到 `End` 的转移把实例归还到它的池。

实例持有回调上下文。因此，回复会按状态校验，并交给发起请求的逻辑。

**应答方**得到一个小型上下文类。对每个进来的请求，它的连接从该 Actor 的池中取出一个上下文对象。连接把
调用方的地址和 epoch 写进这个对象。上下文**不注册**到连接上：没有限额计入它，连接也不跟踪它。

请求处理器收到 `(request, connection, context)`。你通过上下文作答：立即作答，或稍后从另一个处理器作答。
回复发出后，用 `Release(connection)` 把上下文归还到它的池。当池中已经有对象时，
任何一侧都不会为一次调用分配 Actor 对象。

在 C# 中，对上面的 `ping`：

```csharp
// Client，调用方。在启动时执行一次：答复在这里意味着什么。
ping.State.Reply.OnReceiveD.Pong.handlers += (pong, conn, actor) => Show(pong);

// 每次调用：从池中取一个实例，注册到 conn 上，处于 Call 状态；永不为 null：RPC Actor 没有上限。
var actor = ping.Acquire(conn);
ping.State.Call.ONE.transmitter.send(request, conn, actor);   // Call -> Reply；回复把它移到 End 并归还到池中
```

```csharp
// Server，应答方：回应每个 Ping，并在 Pong 序列化完成后归还上下文。
ping.OnReceiveD.Ping.handlers   += (req, conn, ctx) => ctx.send(MakePong(req), conn);
ping.OnSerializeD.Pong.handlers += (_, conn, ctx) => ctx.Release(conn);
```

处理器类的名字来自 pack。对于主机内部或另一个 pack 内部的 pack，名字是它的路径，各部分之间用 `_` 连接。例如，
`OnReceiveD.Gateway_Download` 对应下面级联中主机 `Gateway` 的 pack `Download`。Java 使用相同的结构，
写作 `OnReceived.<Pack>.handlers.add(...)`。TypeScript 使用 `acquire(conn)`。

生成的代码从不把应答方的上下文归还到它的池。你的代码必须做这件事。正确的位置是回复的 `OnSerializeD` 处理器，如上所示。

✗ 不要漏掉那一行。如果漏掉，每个请求都会从池中取走一个上下文，却没有一个上下文回来。

<a id="bidirectional-request-response"></a>
#### 双向请求-响应

如果**每台主机**都可以发起同一个交互，不要在返回元组中写标记。这样，agent 产生**两个 Actor**，各自有自己的 `Call` 和 `Reply`：

- `<name>L`，左侧主机在其中调用，
- `<name>R`，右侧主机在其中调用。

两侧可以在同一时刻发起调用。这两个调用运行在两个独立的 Actor 中，永不相互冲突。

```csharp
(Found, Nope) lookup(Query q);              // Actor lookupL 和 lookupR
PlayerPosition Ping(PlayerPosition echo);   // 裸返回类型：也是双向的，一种回复
```

这两个 Actor 有两个编号。编号表的一行记录它们（[编号表](#numbers-tables)）。

<a id="cascading-rpc-multi-hop-relay"></a>
#### 级联 RPC（多跳中继）

如果一台主机与持有数据的主机之间没有直接连接，调用经由中间的主机**级联**。每一跳是一个
独立的 RPC，有自己的 Actor 和自己的生命周期。中间主机收到下一跳的回复。然后它把这个回复作为自己的回复发出。

```
Dashboard  <->  Gateway  <->  Server
(browser)       (relay)      (data source)
```

在两条连接上声明同一个签名：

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
            (____________R, Gateway.Upload) getSessionFiles(Gateway.Download req);   // Gateway 向 Server 提问
        }

        interface GatewayToDashboard : Connects<Gateway, Dashboard>
        {
            (____________R, Gateway.Upload) getSessionFiles(Gateway.Download req);   // Dashboard 向 Gateway 提问
        }
    }
}
```

![一张时序图，有三条生命线：Dashboard、Gateway 和 Server。Download 从 Dashboard 到 Gateway。然后第二个 Download 从 Gateway 到 Server。Upload 从 Server 回到 Gateway，再从 Gateway 到 Dashboard。横条显示什么存活。在 Dashboard 上，调用方实例在整个交换期间存活。在 Gateway 上，一个应答方上下文面向 Dashboard，一个面向 Server 的调用方实例与它重叠。在 Server 上，一个应答方上下文短时间存活。每一跳上的标签说明它是一个独立的 RPC。](docs/img/dev-13-rpc-cascade.zh-CN.svg)

异步级联：

1. Dashboard 调用 `getSessionFiles`。Dashboard 取出一个调用方实例，Gateway 取出一个应答方上下文。
2. Gateway 的请求处理器朝 Server 发起一个**新的** `getSessionFiles`。Gateway 取出第二个、独立的调用方实例，
   Server 取出一个应答方上下文。处理器保留 Dashboard 一侧的上下文以及这个上下文的连接。它把它们放进
   Server 一侧调用方实例的一个字段中。
3. Server 以 `Upload` 回复，并把它的上下文归还。
4. Gateway 收到回复。它 Server 一侧的实例进入 `End` 并归还到它的池。它的回复处理器通过
   保留的 Dashboard 一侧上下文发送文件。然后这个上下文归还到它的池。
5. Dashboard 收到回复。它的实例进入 `End`，你的代码拿到了文件。

在中继期间，Gateway 持有两个对象：一个面向 Dashboard 的应答方上下文和一个面向 Server 的调用方实例。你在
Gateway 的两个处理器中编写中继逻辑。在每一跳，生成的代码创建 Actor、完成寻址并完成清理。

<a id="parser-rules-for-rpc-methods"></a>
#### RPC 方法的解析器规则

| 声明 | 结果 |
|:--|:--|
| 方法在连接体中、或连接体内的分组接口中 | 一个 RPC Actor |
| 方法在连接之外的位置（在主机中、在项目接口中） | 忽略：不生成任何东西 |
| 方法在一个 `Actor` 内部 | 错误：你不能在另一个 Actor 内部声明 RPC 方法 |
| `void` 返回类型 | 错误：即发即弃需要完整声明，即一个[函数组 Actor](#function-group-actor) |
| 返回元组中出现 `l____________` 或 `____________r` | 错误：请求及其回复是转移。那里只能是 `L____________` 或 `____________R` |
| 返回类型只有标记，例如 `L____________ Get(Req r);` | 错误：至少需要一个回复 pack，放在元组中 |
| 返回元组有标记但没有回复 pack | 错误，理由同上 |
| 没有参数 | 错误：声明一个空 pack，例如 `class NoArg { }`，并写作 `Name(NoArg _)` |
| 多于一个参数 | 错误：把请求备选放进一个元组参数，`Name((A, B) req)` |
| 请求或回复给不出可以发送的 pack：什么都不保留的过滤器、移除所有 pack 的 `X<…>` | 错误 |

这些变体可以通过。它们来自一个实际的描述：

```csharp
(L____________, TeamCoordination)          RequestTeamCoordination(PlayerPosition query);
(____________R, ServerStatus)              GetServerStatus(NoArg _);
PlayerPosition                             Ping(PlayerPosition echo);
(L____________, ServerStatus, PlayerEvent) ComplexQuery((PlayerAction, TeamCoordination) query);
(PlayerPosition, PlayerAction)             Ping2(PlayerPosition echo);
```

<a id="when-the-rpc-shorthand-is-not-enough"></a>
#### 当 RPC 简写不够用时

**并发调用的限额。** 简写总是不限的。要设定限额，就写出完整的 Actor，并给它一个
`MaxActiveInstances`：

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

**手写的同形 Actor。** 如果一个 Actor 的状态机是下面的形状，它也是一个 RPC Actor：

- 恰好两个状态，每个状态一条分支，
- 两条分支分属不同的两侧，
- 第一条分支去往第二个状态，第二条分支去往 `End` 或 `Close`。

agent 接受这样的 Actor，不需要 `MaxActiveInstances`，并把它设为不限。

**没有组播。** RPC Actor 只为一次调用而存在。在形状为 `Call → Reply → End` 的 Actor 上写组播 `+N` 会给出警告。
然后 agent 为这个 Actor 关闭组播。

**回复之后继续的对话。** 如果状态机不同于 `Call → Reply → End`，这个 Actor 就是一个普通的有状态 Actor，它必须声明
`MaxActiveInstances`。一个例子是长时间运行的作业：作业先被接受，然后报告进度，然后给出结果：

```csharp
interface LongJob : Actor
{
    int Actor.MaxActiveInstances => UNLIMITED;

    [L____________<Reply, JobRequest>]
    struct Call { }

    [____________R<Running, JobAccepted>]
    [____________R<End, JobRejected>]
    struct Reply { }

    [____________r<JobProgress>]      // Server 报告，状态不变
    [____________R<End, JobResult>]   // Server 结束作业
    struct Running { }
}
```

<a id="full-featured-actor"></a>
### 全功能 Actor

**全功能 Actor** 是连接作用域内的一个 C# 接口，它扩展 `org.unirail.Meta.Actor`。你写出它的所有状态
（[Actor、状态、分支](#actors-states-branches)）。它的并发模式是 `MaxActiveInstances` 的值。你可以用下面两种形式之一写这个值。
agent 取名字以 `MaxActiveInstances` 结尾的属性，并读取其常量值：

```csharp
int MaxActiveInstances => 8;         // 接口的一个属性
int Actor.MaxActiveInstances => 8;   // Actor 成员的显式实现
```

Actor 的种类决定你是否必须写它：

| Actor                                        | 不写 `MaxActiveInstances`                                                                                              | 写了 `MaxActiveInstances`             |
|:---------------------------------------------|:----------------------------------------------------------------------------------------------------------------------------|:--------------------------------------|
| Actor0                                       | 1                                                                                                                           | 恒为 1                              |
| 函数组 Actor                         | 不需要                                                                                                              | 被忽略，并给出警告               |
| RPC 方法                                   | 不限                                                                                                                   | 不可能：写出完整的 Actor |
| 手写的 `Call → Reply → End` / `Close` | 不限                                                                                                                   | 按所写的值                            |
| 所有其他有状态 Actor                     | **错误**：*“must explicitly define 'MaxActiveInstances': how many of its conversations may run at once on one connection”* | 按所写的值                            |

`Meta.cs` 中的 `Actor` 接口声明该属性时带有方法体 `=> 1`。agent 不把这个值当作默认值。它只读取你的 Actor 声明的值。

<a id="concurrency-modes"></a>
#### 并发模式

| 模式                | 声明                                  | 标识                                                     | 行为                                                                        |
|:--------------------|:---------------------------------------------|:-------------------------------------------------------------|:--------------------------------------------------------------------------------|
| **单实例** | `int MaxActiveInstances => 1;`               | 每条连接一个实例：一个稳定的目的地            | 当连接上已有一场对话开着时，下一次 `Acquire` 返回那个已开着的实例 |
| **群集**           | `int MaxActiveInstances => 8;`（任意 N） | 每个实例一个动态地址                               | 每条连接最多 N 个并发实例。会检查上限               |
| **无上限群集** | `int MaxActiveInstances => UNLIMITED;`       | 每个实例一个动态地址                               | 无上限，也不做上限检查                                                     |
| **组播**       | `int MaxActiveInstances => +4;`（一元加号） | 每个实例一个动态地址，外加一个固定的组地址 | 最多 N 个实例。播送到组地址的 pack 交给所有实例         |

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
            // 单实例：每条连接一场控制对话
            interface Control : Actor
            {
                int Actor.MaxActiveInstances => 1;

                [L____________<Paused, Pause>]
                struct Running { }

                [L____________<Running, Resume>]
                struct Paused { }
            }

            // 群集：最多同时 8 个作业，每个作业一对实例
            interface Job : Actor
            {
                int Actor.MaxActiveInstances => 8;

                [L____________<Running, JobStart>]
                struct Start { }

                [Deadline(30)]                  // 每个作业自己的：八个作业，八个截止时间
                [l____________<JobChunk>]
                [____________r<JobDone>]
                [L____________<End, JobCancel>]
                struct Running { }
            }

            // 无上限群集：不做上限检查
            [Idle(15)]                          // 对端沉默 15 秒的上传会自行结束
            interface Upload : Actor
            {
                int Actor.MaxActiveInstances => UNLIMITED;

                [L____________<Waiting, Blob>]
                struct Start { }

                [____________R<End, BlobAck>]
                struct Waiting { }
            }

            // 组播：最多 4 个成员，共用一个地址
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

该值成为生成的属性 `MaxActiveInstances`，两侧都知道它。`UNLIMITED` 是 `Meta.Actor` 的常量 0。
在生成的代码中，RPC Actor 显示最大的 `int` 值，任何连接都达不到它。

无上限群集不做上限检查。但它也不限制对端可以打开的实例数量。只在私有的、受控的、可信的环境中使用它。
agent 的错误文本会警告可能的 DDoS 漏洞。

`+1` 会给出警告：上限为一个成员的组播组就是一个普通的单播 Actor。

<a id="the-group-address"></a>
#### 组地址

组播 Actor 的固定地址是一个**在线路上有地址的组**。它与
[`[Grouped]`](#actors-of-many-connections-grouped) 给出的组属于同一种。每条连接有一个这样的组，由连接与它的 Actor 一起保管。

- `Room.Multicast( connection )` 返回该连接的组。首次调用创建这个组。Actor 的 `multicastFactory` 做出它。
- 实例**在打开时加入组**，在每一侧都一样。这包括本侧 `Acquire` 打开的实例和对端打开的实例。实例在
  结束时，在其 `Release` 中离开组。
- 在某个状态的发送器上调用 `cast( pack, connection )`，会把 pack **只发送一次**，发往组地址。
  在对端，组把 pack 交给它的每个成员。成员的状态和 epoch 不重要。
- 一个实例同一时间只在一个组里。如果一个实例对另一个组调用 `join`，它就离开原地址。然后播送不再到达它。
- 所有成员共享的数据放入 Actor 的组类的注入点 `Group`。要使用自己的组，就扩展该类，并
  设置 `multicastFactory` 来创建它。

![左侧主机 Client 与右侧主机 Server 之间一条连接上的组播 Actor Room。在每台主机上，该连接的组 Room.Multicast( conn ) 持有 Room 的实例。
在 Client 上，Room 1 和 Room 2 在 Inside，Room 3 在 Start。Room 3 刚刚开启。在 Server 上，有 Room 1 和 Room 2。Server 调用 cast( RoomSaid, conn )。
一个 pack 只发一次，发往组地址。Client 上的组把这个 pack 交给它的三个成员中的每一个。Client 上的 Room 4 在另一个组中，cast 不会到达它。](docs/img/dev-13-group-address.zh-CN.svg)

<a id="nesting-actors"></a>
### 嵌套 Actor

你可以把 Actor 接口和 RPC 方法放在连接作用域内的普通分组接口里。生成器保留这个层级结构。每个
分组接口成为生成的 API 的一个命名空间层级（C#）或包层级（Java）。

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

                [Idle(120)]   // 停止续订的订阅者会被放行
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

生成的 C# 类为 `…Link.Telemetry.getCpu`、`…Link.Telemetry.Feed` 和 `…Link.Admin.restart`。分组接口
不会生成自己的类。因此，它上面的文档注释不会进入生成的代码（[Pack](#packs)）。
你不能在另一个 Actor 内部声明 Actor 或 RPC 方法。这两种情况都是错误。

<a id="actor-lifecycle"></a>
### Actor 生命周期

![一个 Actor 实例的生命周期。实例以两种方式之一从 Actor 的池中取出。本侧的 Acquire 打开它，达到上限时 Acquire 返回 null。或者对端一场新对话的第一个 pack 打开它，如果对端超过上限，连接被中止。实例进入起始状态，并在状态之间移动。在途中，OnActivate 以及每个 pack 的 OnReceived 和 OnSerialized 事件发生。有四个出口。出口 1：转移到 End 运行 END OnActivate。出口 2：转移到 Close 运行 CLOSE OnActivate，排空队列并关闭连接。出口 3：Deadline 或 Idle 计时器运行 OnDeadline，它的默认行为释放实例。出口 4：连接丢失（套接字错误、对端消失、超时）时，如果适用 Resumable，会话被挂起。然后 Actor 收不到任何东西，并保持它的状态。如果不适用 Resumable，关闭事件运行该状态的 OnClose，实例结束。已挂起会话的等待耗尽时，也是这样。除挂起之外的所有出口都进入 Release。Release 离开组（如果有组），注销实例，把它重置回起始状态，并把它归还到池中。](docs/img/dev-13-actor-lifecycle.zh-CN.svg)

<a id="opening-an-actor-instance-and-its-limit"></a>
#### 打开 Actor 实例及其上限

`MaxActiveInstances` 是一个两侧都知道的上限。每一侧都在它注册实例的地方检查这个上限：

| 事件                                                           | 会发生什么                                                                                                                                              |
|:----------------------------------------------------------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------|
| 本侧的 `Acquire` 将超过此连接上的上限 | 那一个实例被**拒绝**：`Acquire` 返回 `null`（TypeScript 中为 `undefined`），什么都不发送。连接及其其他实例继续运行 |
| 对端打开的实例比上限多一个                 | 本侧把对端视为故障或恶意的：**连接被中止**                                                                                   |
| Actor 是 `UNLIMITED`                                        | 没有计数，也没有检查                                                                                                                   |
| RPC Actor                                                       | 永不拒绝：调用方的上限是最大的 `int`，应答方的上下文不注册                                                |
| Actor0                                                          | `Acquire(conn)` 返回该连接的 Actor0。每条连接有一个 Actor0，它与连接同寿命                                               |

在 C# 中，对 [并发模式](#concurrency-modes) 中的群集 `Job`（`MaxActiveInstances => 8`）：

```csharp
var job = Job.Acquire(conn);
if (job == null) return;                                // ✓ conn 上已开着八个作业：什么都没发送，稍后再试
Job.State.Start.ONE.transmitter.send(start, conn, job); // JobStart 带着新实例的地址发出
```

✗ 不要：不做 `null` 检查就发送。在有上限的 Actor 上，达到上限时 `Acquire` 返回 `null`。对端也无法把你推过
上限：打开第九个 `Job` 的对端会失去它的整条连接。

<a id="how-an-actor-instance-ends"></a>
#### Actor 实例如何结束

| 原因                                            | 范围          | 细节                                                                                                                                                                                                                                       |
|:-------------------------------------------------|:---------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 转移到 `End`                              | 这一对实例      | 实例对被删除。连接保持打开，供其他 Actor 使用（[Actor、状态、分支](#actors-states-branches)） |
| 转移到 `Close`                            | 连接 | 先排空发送队列，然后连接关闭（[Actor、状态、分支](#actors-states-branches)） |
| `[Deadline]` 或 `[Idle]` 到期                 | 此实例  | 触发 `OnDeadline`。它的默认行为在本侧结束这一对（见下文）                                                                                                                                                                        |
| `[ReceiveTimeout]` / `[TransmitTimeout]` 到期 | 连接 | 它们是整个连接的超时（链路、阶段、发送限制）。连接关闭，连同其所有 Actor（[连接](#connections)） |
| 连接丢失或断开                 | 连接 | 如果当前状态或连接上带有 `[Resumable(seconds)]`，会话被挂起并等待其对端。否则，实例随连接一起结束（[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)） |
| 虚拟连接的隧道关闭        | 隧道     | 其实例随它一起结束（[虚拟连接与中继](#virtual-connections-and-relays)） |

实例的每一次结束都经过它的 `Release`。在 `Release` 中：

- 实例离开它的组（如果有组），
- 实例从连接的 Actor 表中移除，
- 实例被重置回起始状态，
- 实例归还到它的池中。

<a id="per-instance-timers-deadline-and-idle"></a>
#### 逐实例计时器：[Deadline] 和 [Idle]

连接的超时会结束连接上的一切。有两个特性只限制**一个实例**。连接和它上面的其他
Actor 继续存活。

- **`[Deadline(seconds)]`** 写在**状态**上：一个实例可以在这个状态中停留多久。实例进入该状态时设定截止时间。
  实例离开该状态时移除截止时间。一条连接上的八个作业有八个截止时间。连接的超时不变。
- **`[Idle(seconds)]`** 写在 **Actor** 或**状态**上：一个租约。如果在这段时间内，对端没有发来*它自己的* pack，实例结束。
  写在 Actor 上时，它在所有状态中生效。写在状态上时，它在实例处于该状态期间生效。

`[Idle]` 在**不**主导该状态的一侧生效。这是在该状态中没有转移分支的一侧。那一侧自己无法结束这一对实例。
没有 `[Idle]`，它会永远保留一个已消失对端的实例。主导该状态的一侧在它决定结束时结束这一对。因此，
`[Idle]` 不适用于那一侧。在没有哪一侧主导的状态中，`[Idle]` 在两侧都生效。

在上面的 `Upload` 中，Server 主导 `Waiting`。因此，在 `Waiting` 中，`[Idle(15)]` 在 Client 上生效。如果 15 秒内
`BlobAck` 没有到达 Client，Client 就结束它的实例。

**只有收到的 pack 才算数。** 实例收到的每个 pack 都会把它的截止时间往后推。它发送的 pack 不算。
向已离开的订阅者推送事件的服务器，不能让这个订阅者一直存活。续订的订阅者继续存活。不再续订的订阅者被放行。

这段摘录来自一份实际的描述。同一个项目声明了主机、pack 以及承载穿过 `Hub` 的隧道的两条连接
（[虚拟连接与中继](#virtual-connections-and-relays)）：

```csharp
interface ViewerToServer : VirtuallyConnects<Viewer, Server, Hub>
{
    [Idle(120)]   // Viewer 用 WatchSub 续租；一声不吭就消失的 Viewer 会被放行
    [Grouped]
    interface Watch : Actor
    {
        int Actor.MaxActiveInstances => 4;

        [L____________<Live, WatchSub>]
        struct Start { }

        [____________r<WatchEvent>]          // Server 的事件不续租
        [l____________<WatchSub>]            // Viewer 的续订会续租
        [L____________<End, WatchUnsub>]
        struct Live { }
    }
}
```

`[Idle]` 在这两个示例中生效的位置：

| Actor 与状态  | 主导该状态的一侧（它的转移分支） | `[Idle]` 生效于 | 由什么续租                 |
|:-----------------|:------------------------------------------|:------------------|:---------------------------|
| `Upload.Waiting` | Server：`____________R<End, BlobAck>` | Client        | 来自 Server 的 `BlobAck`  |
| `Watch.Live`     | Viewer：`L____________<End, WatchUnsub>` | Server     | 来自 Viewer 的 `WatchSub` |

- ✗ 不要：指望 Server 的 `WatchEvent` 让订阅保持存活。Server 发送它们，只有 Server
  收到的 pack 才会续它的租约。
- ✓ 应该：只要 Viewer 还想要这些事件，就让它比每 120 秒一次更频繁地发送 `WatchSub`。

**当时间耗尽时**，实例收到 `OnDeadline`。这是一个注入点。它生成的默认行为在本侧释放该实例。
对于 Actor0（它的这一对就是连接本身），默认行为关闭连接。对端通过自己的截止时间或
随连接一起结束它自己的实例。

**它的代价。** 实例有一个字段，带 `[Idle]` 时有两个字段。没有逐实例的计时器对象。续订 `[Idle]`
租约的 pack 代价是一次加法和一次比较。

**`OnDeadline` 在哪里运行：**

- Java：在连接的循环上。
- C#：在连接的 I/O 暂停期间。因此，它从不会在实例处理它自己的某个 pack 时运行。
- C# WebSocket 客户端和 TypeScript：每条连接一个计时器。

虚拟连接的实例把它的截止时间保存在承载连接上
（[虚拟连接与中继](#virtual-connections-and-relays)）。这两个特性以及 `[Grouped]`，也会作为其状态或 Actor 的常量进入生成的
代码（[特性](#attributes)）。

| 特性                                     | 写在                                  | 限制                                                                           | 结束                 |
|:----------------------------------------------|:------------------------------------|:---------------------------------------------------------------------------------|:---------------------|
| `[ReceiveTimeout(s)]`                          | 连接                               | 链路：对端在套接字上什么也不发送                                       | 整个连接 |
| `[ReceiveTimeout(s)]`、`[TransmitTimeout(s)]` | 状态（把它们写在 Actor0 的状态上） | 阶段：状态中没有对端的 pack / 发送停滞                        | 整个连接 |
| `[Deadline(s)]`                               | 状态                               | 一个实例在该状态停留多久                                         | 那个实例        |
| `[Idle(s)]`                                   | Actor 或状态                      | 在不主导的一侧，一个实例多久没有收到对端的 pack | 那个实例        |

<a id="overriding-the-default-lifecycle-actions"></a>
#### 覆盖默认的生命周期动作

生成的代码有这些默认动作：

- 达到上限时拒绝（`Check limit`），
- 在 `END` 时释放（`END OnActivate`），
- 在 `CLOSE` 时关闭（`CLOSE OnActivate`），
- 截止时间到时释放。

每个默认动作都位于一个注入点旁边。截止时间的默认动作位于一个注入点之内（`Actor OnDeadline`）。
因此，你可以用自己的错误处理或恢复逻辑替换每个默认动作。显式上限和终止状态之外的一切都由你的代码负责。

<a id="your-code-lives-in-the-actor"></a>
### 你的代码住在 Actor 里

生成的 Actor 不只是一个用来查找其他数据的地址。它是**拥有**对话中自己那一部分的对象。

- 实例需要的数据放进它的字段：对你的对象的引用、计数器、缓冲区、标志位。
- 实例的动作放进它的注入点。

注入点在重新生成后如何保留，见[部署与智能合并](#deployment-and-smart-merge)。

<details>
<summary>Actor 的注入点</summary>

| 注入点                                                                      | 何时运行                                                                                                                                                                           | 放什么                                                                  |
|:-------------------------------------------------------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|:--------------------------------------------------------------------------|
| `Actor`（类体） | -                                                                                                                                                                              | 实例的字段和方法。Actor 的池也在这里 |
| `Import`                                                                             | -                                                                                                                                                                              | 你的 `using` / `import` 行                                             |
| `Actor OnReceiving`、`Actor OnReceived`、`Actor OnSerializing`、`Actor OnSerialized` | 此 Actor 的每个 pack，在它的状态得到它之前，在该方向的循环上                                                                                                   | 针对 Actor 全部 pack 的检查和簿记                         |
| `<Pack> OnReceived Event`、`<Pack> OnSerialized Event`                               | 此状态的一个 pack 到达 / 发出，在该方向的循环上                                                                                                              | 这个 pack 对此实例意味着什么                                     |
| `OnReceiving code`、`OnReceived code`、`OnSerializing code`、`OnSerialized code`     | 此状态的每个 pack，在该方向的循环上，在该 pack 的事件之前                                                                                                  | 针对一个状态全部 pack 的检查                                         |
| `OnReceiving Error code`                                                             | 一个此状态不接受的 pack 到达了，就在报告错误之前                                                                                                | 诊断                                                               |
| `OnActivate code`                                                                    | 实例已进入该状态                                                                                                                                             | 实例进入该状态时启动什么                                            |
| `OnClose`、`OnTimeout Receiver`、`OnTimeout Transmitter`                             | 关闭事件到达：会话结束（已挂起的会话会把它扣留到等待耗尽）/ 处于此状态时连接超时触发                            | 此实例归还或报告什么                                  |
| `Actor OnNewState`                                                                   | 在每次状态变化之前，包括重置回起始状态                                                                                                           | 跨状态的簿记                                                 |
| `Epoch mismatch`                                                                     | 一个针对此实例的过期 pack 被丢弃                                                                                                                                     | 诊断                                                               |
| `Actor OnConnected`、`Actor OnEvent`                                                 | 连接已连接 / 每个连接事件                                                                                                                                | 实例对连接的反应                                   |
| `Actor OnDeadline`                                                                   | `[Deadline]` 或 `[Idle]` 到期                                                                                                                                               | 你自己的动作，代替默认的释放                            |
| `END OnActivate`                                                                     | 这一对即将删除，就在实例归还到池中之前                                                                                                              | 实例在再次被使用前交给其他对象什么                          |
| `CLOSE OnActivate`                                                                   | Actor 已移到 `Close`，在连接排空并关闭之前                                                                                                            | 最后一份报告                                                             |
| `Group`（`[Grouped]` 和组播 Actor） | -                                                                                                                                                                              | 一个组的所有成员共享什么                                         |
| `Connection code`                                                                    | -                                                                                                                                                                              | 整个连接的状态                                             |
| `Check limit`（在连接里） | 就在一个有上限的 Actor 的实例计入 `MaxActiveInstances` 之前，在连接的锁之下。这适用于本侧的 `Acquire` 和对端打开的实例 | 你自己的准入规则                                                   |
| `Connection Release`                                                                 | 连接对象归还到它的池中。这个注入点在连接对象被池化的地方生成，例如多路复用端口上（[多路复用](#multiplexing)） | 清理你的连接字段                                           |

</details>

**处理器参数就是上下文。** 每个处理器都收到它为之运行的 Actor 和连接。不要在生成的 Actor 旁边放一张
`Map<actor, state>` 之类的旁表：

- 它是实例已经持有的数据的副本，
- 每个 pack 都要付出一次查找和一次锁的代价，
- 它可能因错误而比实例活得更久。

运行时已经保管着一条连接的各个 Actor。它把关闭或超时通知给其中每一个。

```csharp
// ✗ 不要：在 Actor 旁边放一张表：每个 pack 都要一次查找和一次锁，而且条目会比它的 Job 活得更久
static readonly ConcurrentDictionary<Job, int> chunks_of = new();
Job.State.Running.OnReceiveD.JobChunk.handlers += (chunk, conn, job, transmitter) => chunks_of.AddOrUpdate(job, 1, (_, n) => n + 1);

// ✓ 应该：实例的一个字段，声明在 Job 的注入点 `Actor` 中……
public int chunks;
// ……并通过处理器自己的参数访问
Job.State.Running.OnReceiveD.JobChunk.handlers += (chunk, conn, job, transmitter) => job.chunks++;
```

当该 pack 引向的状态在本主机上发送 pack 时，处理器得到第四个参数 `transmitter`。这里，Server
在 `Running` 中发送 `JobDone`。函数组或 RPC 接收方的处理器永远得不到它。空 pack 的处理器没有
pack 参数。两种简短形式（`Server_Invitation` 和 `Server_Progress`）的示例，见
[生成器为 Actor 和状态产出什么](#what-the-generator-produces-for-actors-and-states)。

<a id="pooled-instances-reset-and-hand-over"></a>
#### 池化实例：重置与移交

运行时会再次使用 Actor 实例、应答方上下文和池化的连接对象。由此有两条规则：

- **重置你添加的东西。** 在你用 `Acquire` 取得一个实例之后，立刻清空你的字段。或者在对象归还之前，在
  `END OnActivate` / `Connection Release` 中清空它们。在对端一侧，是连接从池中取出实例，而不是你的代码。因此，
  `END OnActivate` 是能覆盖两侧的位置。缓冲区按实例分配一次，而不是按对话分配一次。
- **在 `END` 之前移交。** `END` 之后，实例服务于另一场对话。一个结果可能需要保留更长时间（一个判定、一个文件）。
  在 `END OnActivate` 中，把这样的结果交给一个比对话活得更久的对象（你的任务、你的会话）。在同一个位置，那个对象
  移除它对 Actor 的引用。

对上面 `Job` 的 `chunks` 字段：

```csharp
// 在 Job 的注入点 `END OnActivate` 中：它在两台主机上、对每个实例都运行，无论是谁打开的
results.Add(actor.chunks);   // ✓ 先移交：END 之后这个实例服务于另一个作业
actor.chunks = 0;            // ✓ 再重置你添加的东西
```

✗ 不要：只在你自己的 `Acquire` 之后立刻重置。在 Server 上，对端打开每个 `Job`，这个 `Job` 从不经过你的
`Acquire`。因此，它的下一个作业会带着旧计数开始。

<a id="the-two-loops-threads-and-actor-handlers"></a>
### 两个循环：线程与 Actor 处理器

**连接的每个方向都是一个单线程事件循环。** 每个方向有一个循环：

- **接收**循环处理入站 pack 和接收超时。它运行你的 `OnReceiving` / `OnReceived` 处理器。
- **发送**循环处理出站 pack 和发送超时。它运行你的 `OnSerializing` / `OnSerialized` 处理器。

两个循环的规则：

- **运行到完成。** 在一个方向内，循环一次处理一个事件。它把事件分发给各个 Actor 及其当前状态。
  只有这次调用返回后，循环才取该方向的下一个事件。Actor 不并行运行。
  一条连接上的许多 Actor 是同一条线程轮流推进的许多状态机。同一侧上的处理器从不竞争。
  它们自己拥有的状态不需要锁。
- **两个方向，两条线程。** 接收循环和发送循环是独立的线程，它们可以同时运行。
  一个接收处理器和一个发送处理器可能都触碰同一个字段。这样的字段是连接内部唯一需要你协调的地方。
  只有一侧触碰的字段不需要锁。
- **状态机在两个循环之间是安全的。** 另一个循环把一个循环上的转移作为一个整体看到，连同它的 epoch。
  你的代码永远不会看到一个处于两个状态之间的 Actor。
- **来自外部的代码。** 另一条连接的循环或你的工作线程可以访问一个 Actor。这是线程之间唯一需要你
  协调的地方。把它做成一次定义明确的交接，而不是共享的可变状态。从任何线程发送都只是把 pack 放进连接的
  队列。如果发送侧处理器发送一个 pack，发送线程自己把它放进队列。线程之间没有任何传递。

> [!WARNING]
> 不要在处理器内阻塞。一个慢的处理器会卡住它的整个方向。在 C# 和 Java 运行时中，一个传输层循环可以服务
> 多条连接。你的处理器运行期间，该循环的所有连接都在等待。把耗时的工作交给另一条线程，并把结果
> 作为下一个事件发回来。

```csharp
// ✗ 不要：在处理器内写数据库：接收循环以及它服务的每条连接都要等它
Job.State.Running.OnReceiveD.JobChunk.handlers += (chunk, conn, job, transmitter) => db.Save(chunk);

// ✓ 应该：从 pack 中取出你需要的东西，交给你的工作线程，然后立即返回；
//   工作线程可以从它自己的线程发送：发送只是把 pack 放进连接的队列
Job.State.Running.OnReceiveD.JobChunk.handlers += (chunk, conn, job, transmitter) => saver.Post(Copy(chunk), conn, job);
```

<a id="actors-of-many-connections-grouped"></a>
### 跨多条连接的 Actor：[Grouped]

有些工作跨越许多连接。例如，一个信息源的每个订阅者、一个列表的每个观察者都收到同样的事件。订阅者的连接
（或隧道）不重要。Actor 上的 **`[Grouped]`** 让主机把它的实例从所有连接汇聚成组，而不需要在旁边放一张表。

你把这个特性写在 Actor 接口上。[逐实例计时器](#per-instance-timers-deadline-and-idle) 中的 `Watch` Actor 把它与
`[Idle(120)]` 写在一起。这个 Actor 位于一条穿过中继主机的虚拟连接上。沉默的订阅者自行结束。Server 把它所有
Viewer 的实例汇聚成组。下面的示例使用这个 Actor。

**你可以扩展组。** Actor 得到自己的组类 `Watch.Group`，它扩展运行时的 `Connection.Group`。
一个组的所有成员共享的数据放进它的注入点 `Group`。例如一个计数器、一个缓存、最近的事件以及面向全体成员的方法。
这段代码在重新生成后保留。要使用自己的组，就扩展 `Watch.Group`，并把你的对象交给 `join`。每个成员都能看到它，
带有类型，作为它的 `group`。

**列表就是组。** 实例本身构成列表（`head`，然后是 `next`）。因此，加入和离开都是 O (1)，
并且不分配任何对象。把一个实例移到另一个组代价很小。一个实例同一时间只在一个组里。加入会把它从旧组中移除。如果两条线程同时加入它，只有一次加入成功，另一次加入返回 false。

组就是它自己的锁（在 C# 中是它的字段 `Lock`），`walk` 会持有这个锁。`group.walk( state, ( state, member ) -> ... )`
为每个成员调用该函数，从最新的成员开始。函数可以加入、离开（包括这个组）并再次遍历：

- 离开的成员此后不再被遍历，
- 新加入的成员不被遍历。

`state` 传给每次调用。因此，函数不捕获任何东西，遍历不创建对象。

- TypeScript 是单线程的，遍历时不用锁。
- 在 Go 中，锁是 `sync.Mutex`，它不可重入。在 `GroupWalk( g, state, f )` 中，函数不加入、不离开、也不遍历那个组。

<details>
<summary>实例的成员与组的成员</summary>

| 实例的成员      | 它是什么                                                                                                        |
|:----------------------------|:------------------------------------------------------------------------------------------------------------------|
| `connection`                | 实例的连接。实例加入时设定                                                                   |
| `join( connection, group )` | 加入该组并离开原来所在的组。`false`：它已在那个组里，或一次并发加入抢先占用了它 |
| `leave()`                   | 离开它的组                                                                                                  |
| `group`                     | 它所在的组，类型为 `Watch.Group` 或你的子类                                                          |
| `prev`、`next`              | 它前后的成员                                                                                             |

| 组的成员         | 它是什么                                                |
|:----------------------------|:----------------------------------------------------------|
| `head`、`size`              | 第一个成员、成员数量                        |
| `prev`、`next`、`list`      | 它在其组列表中前后的组，以及那个列表 |
| `join( groups )`、`leave()` | 加入一个组列表、离开它                         |

在 C# 中，这些方法的名字是 `Join` / `Leave`。

</details>

**实例结束时自行离开。** 它的 `Release` 把它从组中移除。结束的原因不重要：它的状态机、它的 `[Deadline]` 或
`[Idle]`，或者它的连接或隧道关闭。组从不会持有一个已消失的实例。因此，你不需要写清扫组或控制租约的代码。

```java
static final Watch.Group WATCHERS = new Watch.Group();

// 订阅到达：实例加入
Watch.State.Start.OnReceived.WatchSub.handlers.add( ( pack, conn, actor, transmitter ) -> actor.join( conn, WATCHERS ) );

// 给所有成员的一个事件，来自任何地方或来自某个成员自己：遍历持有组的锁
WATCHERS.walk( event, ( e, w ) -> Watch.State.Live.ONE.transmitter.send( e, w.connection, w ) );
```

在 C# 中，名字是 `Walk`，用 `static` lambda。在 Go 中，是 `GroupWalk( WATCHERS, event, … )`。

**组也有列表。** `Connection.Groups` 以同样的方式组成组的列表：例如一套遥测的各个信息源，或一个聊天的各个房间。

- 组用 `group.join( groups )` 加入，O (1)，一次一个列表。
- 遍历写作 `groups.walk( state, ( state, group ) -> ... )`，在列表的锁之下进行。列表就是它自己的锁，和组一样。
- 扩展 `Groups`，放入所列各组共享的内容。

遍历只在把 pack 放进队列期间持有锁。一次发送把 pack 放进队列，不做别的事。

![三个 Viewer 通过中继 Hub 连接到 Server。每个 Viewer 是一台左侧主机，带有一个处于 Live 的 Watch 实例。在 Server 上，每条隧道持有自己的 Watch 实例。
这三个实例链接成一个组 WATCHERS，类型为 Watch.Group。组指向它的 head，每个实例指向下一个实例。遍历 for( w = head; w != null; w = w.next ) send( event, w.connection, w )
通过每个成员自己的隧道向它发送 WatchEvent。下方，组的列表有同样的结构：一个 Groups 列表链接 WATCHERS 和 ALERTS。图注说明四个事实。实例本身就是列表。
加入和离开都是 O(1)，且不分配对象。一个实例同一时间只在一个组中，并在 Release 中离开它。遍历只在把 pack 放进队列期间持有锁。](docs/img/dev-13-grouped.zh-CN.svg)

<a id="one-pack-to-many-connections"></a>
### 一个 pack 到多条连接

主机经常要把同一个 pack 发给许多对端。例如把一个实时事件发给每个订阅者，或把一个设置发给某型号的每台设备。AdHoc 有两种做法。
这两种做法都不会为每个接收者复制 pack。

|                    | 带类型的 pack 的扇出                 | 已接收 pack 的广播                                                   |
|:-------------------|:-------------------------------------|:---------------------------------------------------------------------|
| 共享的内容         | 一个 pack 对象                       | 接收到的 pack 的字节，只捕获一次                                     |
| 序列化             | 每条连接一次，从对象序列化           | 不再序列化：每条连接复制捕获的字节                                   |
| 谁维持其存活       | 你的代码                             | 引用计数。最后一次发送后，捕获归还到池                               |
| 典型用途           | 你的主机自己产生的事件               | 存储接收内容并转发的中继主机                                         |

<a id="fan-out-of-a-typed-pack-one-object-many-queues"></a>
#### 带类型的 pack 的扇出：一个对象，多个队列

`send` 不会序列化 pack。它把对 pack 的**引用**放入连接的发送队列
（[发送：传输层拉取字节](#sending-the-transport-pulls-the-bytes)）。如果你在 N 条连接上发送同一个对象，它就同时位于 N 个队列中。
每条连接的发送器在自己的套接字有空间时，把它写入自己的发送缓冲区。每个发送器维护自己的游标。对象被读取 N 次，从不被复制。
[跨多条连接的 Actor：[Grouped]](#actors-of-many-connections-grouped) 中对组的遍历正是这样做的：

```java
WATCHERS.walk( event, ( e, w ) -> Watch.State.Live.ONE.transmitter.send( e, w.connection, w ) );
```

- **对象在最后一条连接写完它之前一直是共享的。** 运行时不会为带类型的 pack 维护计数。在所有连接都到达该 pack 的
  `OnSerialized` 事件之前，不要修改这个对象、再次使用它或把它归还到池。简单的规则是：每个事件一个新对象。
- **你不能共享 getter 读取有状态数据源的抽象 pack。** 例如，你的 getter 可能从数据库游标读取行。这样，第一条写入该 pack 的连接会为所有连接把游标消费掉。
- **你不能共享带 `Stream` 或 `File` 字段的 pack。** 发送器读取你提供的数据源，而它只能读取数据源一次。
- **[Value Pack](#value-packs) 没有对象。** 它的值被复制进每个队列槽位。因此，要把它发给多条连接，就用循环发送。它就是一个数字，复制它没有成本。

```java
// ✗ 不要：每个事件都重新填充同一个对象：还没写出上一个事件的队列会改发新的值
static final WatchEvent EVENT = new WatchEvent();
void onChange( Change c ) { fill( EVENT, c ); WATCHERS.walk( EVENT, ( e, w ) -> Watch.State.Live.ONE.transmitter.send( e, w.connection, w ) ); }

// ✓ 应该：每个事件一个新对象，由该事件的所有队列共享
void onChange( Change c ) { WatchEvent event = new WatchEvent(); fill( event, c ); WATCHERS.walk( event, ( e, w ) -> Watch.State.Live.ONE.transmitter.send( e, w.connection, w ) ); }
```

遍历自己持有组的锁（[跨多条连接的 Actor：[Grouped]](#actors-of-many-connections-grouped)）。

<a id="broadcast-of-a-received-pack-the-bytes-captured-once"></a>
#### 已接收 pack 的广播：字节，只捕获一次

有些主机从数据源接收 pack，并把它们转发给订阅者。例如遥测后端、行情数据中心和日志代理。这样的主机不必重新序列化每个 pack。
运行时可以**在接收器解码传入 pack 的同时捕获它的字节**。它在同一趟对接收缓冲区的遍历中完成这件事。然后它把这一份捕获交给每个订阅者。
这些类在 C# 和 Java 中相同：

| 类                                                              | 角色                                                                                                  |
|:----------------------------------------------------------------|:------------------------------------------------------------------------------------------------------|
| `Connection.Receiver.BytesCopy`                                 | 已接收 pack 主体的捕获。`BytesCopy.InMemory` 是池化的实现                                             |
| `Connection.Transmitter.Broadcastable`                          | 广播者可以发送的东西。`BytesCopy` 是其中之一                                                        |
| `Connection.Transmitter.Broadcaster<DST>`                       | 一个订阅源的订阅者：`Subscribe`、`Unsubscribe`、`PrepareBroadcastIfAnySubscriber`、`Broadcast`        |
| `Connection.Transmitter.Broadcaster`（每条连接生成一个）        | 该连接的各发送器的广播者。它在连接关闭时退订该连接                                                    |

Go 在它的包中使用同样的名字（`Receiver.BytesCopy` 及 `BytesCopy_InMemory`、`Transmitter.Broadcastable`、
`Broadcaster[DST]`）。Rust、C++ 和 C 的运行时捕获到一个 `Capture` 中（Rust 中为 `connection::receiver::bytes_copy::Capture`，
C 中为 `adhoc·connection·receiver·bytes_copy·Capture`）。它们用一个由 `Subscriber` 组成的 `Broadcaster` 把它发给多条连接
（`connection::transmitter::broadcaster`）。

<details>
<summary>示例：C# 中的行情数据中心</summary>

下面是行情数据中心上的步骤，用 C# 写。这个中心存储交易所的成交，并把它们转发给交易者：

```csharp
// 1. 订阅源的订阅者，在到交易者的连接上。
public class Feed : ToTraders.Connection.Transmitter.Broadcaster
{
    public static readonly Feed ONE = new();

    // 一个捕获如何排入一个订阅者：作为 Actor Ticks 发送的一个 pack
    protected override bool Broadcasting(AdHoc.Connection.Transmitter.Broadcastable src, ToTraders.Connection.Transmitter dst)
        => dst.sending_put(Ticks.one, src, -1, 0);
}
// 在交易者的 Subscribe 和 Unsubscribe pack 的 OnReceived 处理器中：
//     Feed.ONE.Subscribe(conn.transmitter);      Feed.ONE.Unsubscribe(conn.transmitter);

// 2. 当一个 pack 开始从数据源到达时布防捕获：在该 pack 的工厂中。
_Allocator.DEFAULT.new_Exchange_Trade = receiver =>
{
    Feed.ONE.PrepareBroadcastIfAnySubscriber(receiver, Trade.__id_);   // 仅在有人订阅时才捕获
    return pool.Acquire();                                             // 你的对象：它的 setter 填充一条数据库命令
};

// 3. 当 pack 已经到达：存储它，然后广播捕获的字节。
public void __OnReceived_ExchangeToHub__Actor0__One(ExchangeToHub.Connection conn, ExchangeToHub.Actor0 actor, ExchangeToHub.Actor0.State.One.Transmitter transmitter_)
{
    try     { insert.ExecuteNonQuery(); }                   // setter 把值直接写进了命令的参数
    catch( Exception e ) { Console.WriteLine(e.Message); }  // 绝不让异常逃逸进接收循环
    finally { Feed.ONE.Broadcast(conn.receiver); pool.Release(this); }   // Broadcast 也会清空捕获槽位
}
```

> [!WARNING]
> 这个示例返回的是你自己的池中的对象。如果该 pack 带有 [`[Pool]`](#reusing-packs-pool)，工厂应返回 `Trade.__Acquire()`，并且要**删除** `pool.Release(this)`：生成的代码已经归还了 pack，第二次 release 是错误的。`Feed.ONE.Broadcast(conn.receiver)` 保留。

发生的事情：

1. 在工厂中，`PrepareBroadcastIfAnySubscriber` **仅当订阅源至少有一个订阅者时**才布防一个池化的捕获。如果
   没有订阅者，什么都不捕获，什么都不花费。
2. 生成的解码器读取 pack。这里它读进 setter，setter 直接写进数据库命令的参数。在同一趟遍历中，
   同样的字节进入捕获。
3. pack 完整到达后，你的 `OnReceived` 处理器运行。它存储 pack，然后调用 `Broadcast(receiver)`。
4. `Broadcast` 通过你的 `Broadcasting` 把这一份捕获放进每个订阅者的队列。最后一个订阅者把它发出之后，
   捕获归还到它的池。

</details>

**成本与限制。**

- **每次广播一份主体副本。** 捕获把 pack 的整个主体保存在一个数组中。它从捕获时起保存这个数组，直到接受了它的最慢订阅者
  把它发出。这是运行时把一个 pack 保存为一个连续数组的唯一地方
  （[序列化路径上的内存](#memory-on-the-serialization-path)）。捕获是池化的：
  启动时 `BytesCopy.InMemory.InitPool(5)` 会创建一个 32 个的池。数组增长时尺寸翻倍，并保留其最大尺寸。
- **广播永不阻塞。** 如果一个订阅者的发送队列已满，这个订阅者会拒绝该捕获。它收不到这个事件，但它保持订阅。
  数据源和其他订阅者都不等它。如果丢失事件要紧，把*进入*该主机的段做成保证送达段
  （[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)）。扇出段是尽力而为的。
- **先存储，再转发。** 订阅者在 pack 完整到达、并且你的处理器存储它之后才收到它。缓慢的存储会延迟广播以及数据源连接上的
  后续接收。它永远不会延迟订阅者的发送器。
- **始终调用 `Broadcast`。** 它会清空接收器的捕获槽位。如果你不调用它（例如因为在它之前发生了异常），
  捕获就不会归还到它的池。在 `finally` 中调用它。
- **两段上是同一个 pack。** 捕获的字节原样转发。因此，订阅者的连接必须携带同一个 pack，使用相同的主体编码。每一段
  可以有自己的头部，因为捕获从头部之后开始。被捕获的 pack 绕过发送侧的状态检查和 `OnSerialized` 事件。因此，描述必须允许
  该 pack 出现在发送它的状态中。不要捕获带 `Stream` 字段或变换链的 pack。不要捕获 Value Pack：要把它发给多条连接，
  就用循环发送。
- **另一个方向。** 发送侧有一个对应的分接头 `Connection.Transmitter.BytesCopy`。它复制发送器写出的字节。

<a id="parser-checks-for-actor-kinds"></a>
### Actor 种类的解析器检查

| 检查                                                                                  | 结果                                                                             |
|:--------------------------------------------------------------------------------------|:---------------------------------------------------------------------------------|
| 在另一个 Actor 内部声明的 Actor                                                       | 错误                                                                             |
| 在 Actor 内部声明的 RPC 方法                                                          | 错误                                                                             |
| 没有 `MaxActiveInstances` 的有状态 Actor，且不是 `Call → Reply → End` 形状           | 错误                                                                             |
| 一个 Actor 中同时有链接状态和孤立状态                                                 | 错误（见 [Actor、状态、分支](#actors-states-branches)）                          |
| 函数组 Actor 上的 `MaxActiveInstances`                                                | 警告。该值被忽略，组播被清除                                                         |
| `+1`                                                                                  | 警告：只有一个成员的组播就是单播                                                     |
| `Call → Reply → End` Actor 上的 `+N`                                                 | 警告。组播被关闭                                                                 |
| 不是 Actor0 的 Actor 的状态上的 `[ReceiveTimeout]` / `[TransmitTimeout]`                | 警告：它们是整条连接的超时（[连接](#connections)）                             |
| 虚拟连接（`VirtuallyConnects`）上的 `[ReceiveTimeout]`                                | 警告：它什么也不限制。链路属于承载连接（[连接](#connections)）                   |
| RPC 方法规则                                                                          | 见 [RPC 方法的解析器规则](#parser-rules-for-rpc-methods)                         |

相关章节：

- [Actor、状态、分支](#actors-states-branches)：状态、分支和 epoch。
- [连接](#connections)：连接的事件和超时。
- [会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)：已挂起的会话。
- [虚拟连接与中继](#virtual-connections-and-relays)：穿过隧道的 Actor。
- [部署与智能合并](#deployment-and-smart-merge)：注入点。

---

<a id="sessions-guaranteed-delivery-udp"></a>
## 会话、保证送达、UDP

*模型：项目 → 主机 → **连接 → 会话** → Actor → 状态 → 分支 → pack → 字段。运行时：什么比套接字存在得更久，哪些 pack 在
套接字丢失后仍能送达。*

描述中的一条连接是两台主机之间的协议。在运行时，连接的活实例是一个**会话**。会话包含：

- 生成的连接对象，
- 它的 Actor，
- 每个 Actor 的状态，
- 你的代码附加在它们上的所有对象。

会话下面的网络连接（TCP 套接字、WebSocket 或 UDP 连接）只承载会话。

本章介绍这些内容：

- 套接字丢失后，会话如何继续，
- 你选择的 pack 如何只到达一次、按顺序到达，套接字丢失时也是如此，
- `[UDP]` 如何用同一机制构建数据报传输层。

<a id="what-a-session-is"></a>
### 什么是会话

按[连接](#connections)中的运行时术语，会话是连接的 `Internal` 一半（生成的连接对象）连同它的 Actor。传输层是
`External` 一半。

默认情况下，会话和传输层一起开始、一起结束。套接字丢失时，会发生这些事：

- 会话结束，
- 它的 Actor 收到关闭事件，
- 再次连接的对端在第一个状态开始一个新会话。

三个声明让会话不依赖传输层。每个声明都在前一个声明的基础上增加内容：

| 声明                     | 位置                                  | 它提供什么                                                                                                                                                                                                                        |
|:-------------------------|:--------------------------------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `[Resumable(seconds)]`   | 在 Connection 或状态上                | 套接字丢失时，会话被**挂起**，最多 `seconds` 秒。对端可以在这段时间内回来并证明自己的身份。然后它继续这个会话：同样的 Actor 处于同样的状态。 |
| `Resumable<HOST, PACKS>` | Connection 体内部的一个接口           | **保证送达**。`HOST` 在该 Connection 上发送的 `PACKS` 中的 pack 只到达一次、按顺序到达，套接字丢失时也是如此。发送方在日志中保存它们的副本。接收方没有收到的 pack，发送方会再次发送。 |
| `[UDP(seconds)]`         | 在 Connection 上                      | 连接运行在 UDP 之上。其上的每个 pack 在两个方向上都得到保证，如同每台主机为它发送的所有 pack 声明了 `Resumable<HOST, PACKS>`。`[UDP<EXCLUDE_PACKS_SET>(seconds)]` 让你点名的 pack 不受保护。 |

![两个套接字之上的一个会话。在套接字 1 上，Actor 处于 Working 状态，pack 1 到 5 被发送。pack 4 和 5 在途时，套接字丢失。会话被挂起，最多等待 [Resumable（seconds）]。在新的套接字 2 上，对端登录并调用 reclaim（session_id）。同一个 Actor 在同一状态继续。发送方从日志中再次发送 pack 4 和 5，然后才发送 pack 6 和 7。页脚对比 TCP 和 UDP。在 TCP 上，你保证那些不能丢失的 pack。在 UDP 上，每个 pack 都得到保证，你排除那些可以丢失的 pack。](docs/img/tldr-session.zh-CN.svg)

下面各节介绍会话的一生：

- 会话可以等多久：[在连接丢失后保留会话](#keeping-a-session-across-a-lost-connection)，
- 连接丢失时发生什么：[会话的连接丢失时会发生什么](#what-happens-to-a-session-when-its-connection-is-lost)，
- 对端如何取回会话：[身份与认领](#identity-and-reclaim)，
- 哪些 pack 得到保证：[保证送达](#guaranteed-delivery)，
- UDP 传输层：[UDP 连接](#udp-connections)。

<a id="keeping-a-session-across-a-lost-connection"></a>
### 在连接丢失后保留会话

`[Resumable(seconds)]` 设置套接字丢失后会话还存在多久，单位是秒。会话等待期间处于**挂起**状态：它保留自己的
Actor 和状态，但没有套接字。

<a id="declaring-the-wait-on-a-connection-and-on-its-states"></a>
#### 在连接及其状态上声明等待时间

该特性有两种形式：`[Resumable(seconds)]` 和无参数的 `[Resumable]`。你把它放在 Connection（接口）或状态（结构体）上：

- 在 **Connection** 上，它是该 Connection 所有状态的等待时间。
- 在**状态**上，它是 Actor 处于该状态时的等待时间。它**覆盖** Connection 值。状态值可以比 Connection 值大，也可以比它
  小。`[Resumable(0)]` 在该状态关闭挂起。无参数的 `[Resumable]` 保留 Connection 值。
- 没有该特性的状态使用 Connection 值。默认值是 `0`：会话随套接字一起结束。
- 无参数形式只用在状态上。在 Connection 上，没有可供它保留的 Connection 值。给 Connection 写上秒数。如果 Connection
  声明了保证送达段，又带着不写秒数的 `[Resumable]`，agent 会停止并报错
  “[Resumable(-1)] on the connection C ... is too short ...”。

一个带登录和工作阶段的完整描述：

```csharp
using org.unirail.Meta;

namespace com.company.demo{
    public interface Sessions{
        /// <see cref="InCS"/>
        /// <see cref="InJAVA"/>
        struct Client : Host{
            public class Login{
                public long  resume_token; // 首次登录时为 0，否则是 Server 上次给的会话 id
                public ulong account;
            }
            public class Upload{
                public ulong         offset;
                [D(65_536)] Binary[,] data; // 至多 64 KiB
            }
            public class Logout{ }
        }

        /// <see cref="InCS"/>
        /// <see cref="InJAVA"/>
        struct Server : Host{
            public class Welcome{
                public long session_id; // Client 为下一次 Login 保存的东西
            }
            public class Denied{ }
            public class Progress{
                public ulong offset;
            }
        }

        [Resumable(30 * 60)]                              // 每个状态的默认值：半小时
        interface Communication : Connects<Client, Server>{
            [Resumable(0)]                                // 登录之前没有值得保留的内容
            [L____________<Authorizing, Client.Login>]
            struct Start{ }

            [Resumable(0)]
            [____________R<Working, Server.Welcome>]
            [____________R<Close, Server.Denied>]
            struct Authorizing{ }

            [Resumable(60 * 60 * 24)]                     // 工作会话等待一天
            [l____________<Client.Upload>]
            [____________r<(Server.Progress, Server.Welcome)>] // Welcome 也在这里：认领之后，此状态回应新的登录
            [L____________<Start, Client.Logout>]         // 登出之后等待时间又回到 Start 的：0
            struct Working{ }
        }
    }
}
```

你也可以使用相反的默认值：Connection 上不写该特性，只在少数值得保留的状态上写。下面的摘录来自一个群集 Actor：
一条连接上八个作业（见 [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)）。在这个摘录中，只有正在运行的
作业会挂起会话。`CommonFlows.Leaving` 是同一描述中另一部分的拆除流程（[Actor、状态、分支](#actors-states-branches)）：

```csharp
interface Job : Actor{
    int Actor.MaxActiveInstances => 8;

    [TransmitTimeout(5)]
    [L____________<Running, JobStart>]
    struct Start{ }

    [ReceiveTimeout(20)]
    [Resumable(5 * 60)]                               // 该连接没有 [Resumable]：只有正在运行的作业被保留，5 分钟
    [Deadline(30)]
    [l____________<JobChunk>]
    [____________r<JobDone>]
    [L____________<CommonFlows.Leaving, JobCancel>]
    struct Running{ }
}
```

选定一种默认值，并标注例外。使用以下两种方法之一：

- 写 Connection 值，并在没有值得保留内容的状态上写 `[Resumable(0)]`，
- 不写 Connection 值，只在少数有值得保留内容的状态上写 `[Resumable(seconds)]`。

<a id="which-value-applies-the-state-or-the-connection"></a>
#### 哪个值生效：状态还是 Connection

| 声明                                                       | Actor 处于该状态时的等待时间                         |
|:-----------------------------------------------------------|:-----------------------------------------------------|
| Connection 上有 `[Resumable(m)]`，状态上无                 | `m`                                                  |
| 状态上有 `[Resumable(s)]`                                  | `s`。它可以比 Connection 值大，也可以比它小          |
| 状态上有 `[Resumable(0)]`                                  | `0`：在此状态丢失会结束会话                          |
| 状态上有 `[Resumable]`（无参数）                           | Connection 值（Connection 没有值时为 `0`）           |
| Connection 上没有，状态上也没有                            | `0`：会话随套接字一起结束                            |

较短的状态值不会让保证送达过早停止。当连接上 [`Resumable<HOST, PACKS>`](#guaranteed-delivery) 的日志持有未确认的 pack 时，
等待时间取状态值与 Connection 值中**较大**的一个。较大值只在这种情况下适用。在其他所有情况下，适用上表。

你在声明该 Connection 的项目中写 `[Resumable(seconds)]`。导入该 Connection 的项目可以用连接修改器给它另一个
Connection 值。修改器的特性替换该 Connection 的全部特性（见[用于连接的 Modify<>](#modify-for-connections)）。你不能修改所导入
描述中的状态。因此，该状态保留它的作者写下的等待时间。

<a id="what-the-generator-produces-for-resumable"></a>
#### 生成器为 `[Resumable]` 生成什么

agent 把该特性作为名为 `resume_` 的常量传给生成器，常量位于 Connection 或状态上。无参数形式以 `-1` 传递，意为“使用
Connection 的秒数”。[特性](#attributes)介绍这些常量。

在生成的代码中，等待时间变成两项：

- 生成的连接的一个字段。每个状态在成为当前状态时写入这个字段。
- 一个方法。运行时在丢失时刻调用它。

<details>
<summary>C# 中的生成代码</summary>

对于上面的 `Communication` 连接，C# 代码：

```csharp
public partial class Connection : AdHoc.Connection.Internal
{
    public const uint resume_ = 1800U;            // Connection 上的 [Resumable(30 * 60)]

    internal volatile int ResumableSeconds = 1800; //当前状态的已挂起会话秒数；每个状态的 OnActivate 都会覆盖它
    public int resumable_seconds(AdHoc.Connection.External connection, Network.TCP.ExternalConnection.Event Event)
    {
#region> ResumableSeconds
#endregion> ÿÿ.ResumableSeconds
        return ResumableSeconds;
    }
    …
}
```

以及在该连接的 Actor 的 `Working` 状态中：

```csharp
public void OnActivate(Connection conn, Actor0 actor, State prevState, …)
{
#region> OnActivate code
#endregion> ÿÿĀ.OnActivate
    …
    conn.ResumableSeconds = 86400;                // 此状态的 [Resumable(60 * 60 * 24)]
}
```

</details>

`resumable_seconds(connection, event)` 收到的连接和事件与传输层传给 `OnExternalEvent` 的相同。在注入区
`ResumableSeconds` 中，你的代码可以改变这个决定。注入区中的代码在重新生成后保留（见[部署与智能合并](#deployment-and-smart-merge)）。
你的代码可以：

- 为每种丢失原因设置不同的等待时间，
- 返回 `0` 拒绝挂起，例如在你自己的登出之后。

```csharp
#region> ResumableSeconds
        if (logged_out) return 0;                 // 你的一个字段：登出之后没有值得保留的内容
        if (Event.IsTimeout()) return 5 * 60;     // 沉默的对端得到 5 分钟，断掉的套接字得到状态的值
#endregion> ÿÿ.ResumableSeconds
```

如果连接本身和它的状态上都没有 `[Resumable]`，它就不会得到这个方法。运行时的默认方法返回 `0`，该连接的会话从不挂起。

> [!WARNING]
> 不要指望多个 Actor 实例得到一个合并的等待时间。等待时间是每条连接一个值。每个状态在成为当前状态时把自己的秒数
> 写入这个值。连接自己的 Actor 的状态是这样，连接上其他 Actor 的状态也是这样。多个 Actor 实例可以共享一条连接，
> 如上面的群集。这时，丢失时刻的等待时间是**最后**进入的那个状态写下的值。它不是所有实例的状态的组合。如果你需要
> 一个面向所有实例的策略（例如任何作业运行时都挂起），在 `ResumableSeconds` 区中计算它。

对于上面的 `Job` 群集，在一条没有 `[Resumable]` 的连接上，结果如下：

1. Job 1 和 Job 2 进入 `Running`。每个作业写入它的 300 秒。
2. Job 2 进入 `CommonFlows.Leaving`，该状态没有 `[Resumable]`。它写入 Connection 值 `0`。
3. 此时套接字丢失。等待时间是 `0`，会话结束。但 Job 1 仍在 `Running` 中。

✓ 面向所有实例的策略，使用你自己的一个计数器。作业进入 `Running` 和离开 `Running` 时修改这个计数器：

```csharp
#region> ResumableSeconds
        if (running_jobs > 0) return 5 * 60;   // 只要有作业在运行就挂起，无论最后进入的是哪个状态
#endregion> ÿÿ.ResumableSeconds
```

<a id="what-happens-to-a-session-when-its-connection-is-lost"></a>
### 会话的连接丢失时会发生什么

<a id="loss-versus-intent"></a>
#### 丢失与意图

当连接的结束不是你自己代码的意图时，连接就是**丢失或断开的**。原因有这些：

- 套接字错误，
- 超时：`OnReceiveTimeout` 或 `OnTransmitTimeout` 返回了 `0`（见[连接](#connections)），
- 对端关闭它那一侧，无论是否优雅，
- 接收器收到一个无法分发的线路 ID。字节流已经错位，所以运行时把连接当作丢失的链路关闭。可恢复会话会被挂起。在串行线路上，运行时只丢弃该帧，
- 你的代码在连接的 `External` 上调用 `lost()`。

你的代码发起的**优雅关闭**和 **Abort** 表示意图。无论秒数的值是多少，它们总是立即结束会话。

<a id="parking-a-session"></a>
#### 挂起会话

丢失时，由传输层作出决定：

1. 如果对端从未被识别（其身份为 `0`，见[身份与认领](#identity-and-reclaim)），会话立即结束。传输层不询问秒数。
2. 如果对端已被识别，传输层调用 `resumable_seconds(connection, event)`。如果结果是 `0`，会话立即结束。关闭事件到达
   连接和它的 Actor，如同没有 `[Resumable]`。
3. 如果结果是其他值，会话被**挂起**，直到当前时间加上该秒数。它的 Actor、它们的状态和你的应用状态完全保持原样。

会话挂起期间，它的 Actor 收不到任何事件。关闭事件被**扣留**：关闭事件表示会话已结束，而这一点现在还不知道。

但是生成的连接的 `OnClose()` 会运行，因为会话下面的连接已经结束。会话转到新连接上时，`OnOpen()` 再次运行。因此，
承载会话的每条连接都有 `OnOpen` 和 `OnClose`。关闭**事件**每个会话只发生一次。

![套接字丢失时会话发生什么。套接字 1 上的活动会话遇到丢失。原因是套接字错误、以 0 回答的超时、对端关闭，或无法解析的字节。一个判断提出两个问题：对端是否已识别？resumable_seconds 是否返回大于 0 的值？如果否，会话立即结束。关闭事件到达 Actor，OnClose 运行，日志被丢弃，槽位空出。如果是，会话被挂起。它保留自己的槽位、带有 Actor 和状态的生成的连接、你的对象和磁盘上的日志。它没有套接字，也没有缓冲区。OnClose 运行，关闭事件被扣留。从挂起状态，对端可以及时回来。在接受连接的一侧，这是先登录再 reclaim。在拨号的一侧，这是同一客户端重连。然后会话在套接字 2 上恢复活动，伴随 OnOpen 和 resume（connection）；如果发送方丢失了日志，则是 resume（null）。如果时间耗尽，会话结束。关闭事件 REMOTE_CLOSE_ABRUPTLY 到达 Actor，迟到的对端开始一个新会话。顶部一条单独的泳道展示你自己的代码发起的优雅 Close 或 Abort。它们立即结束会话，会话从不挂起。](docs/img/dev-14-session-lifecycle.zh-CN.svg)

<a id="what-a-parked-session-holds"></a>
#### 挂起的会话持有什么

挂起的会话持有这些项：

- 它在主机上的连接**槽位**。挂起的槽位不计入持有套接字的连接数。服务器在接受连接时检查这个数字。主机的 census 把
  该槽位计为 `parked`（C#：TCP 主机上的 `census`、`censusText()`）。
- 生成的连接对象及其 Actor、它们的状态，以及你的代码附加在它们上的所有对象。会话挂起时，它的接收器关闭。它的发送器
  也关闭，但记日志的一侧除外。记日志的一侧保留发送器，保持丢失时的样子：连同它的发送队列和它正在生成的 pack。
- 有保证送达时：它已发送的保证送达 pack 的**日志**，以及接收方的位置。会话挂起期间，日志在磁盘上的文件中。

挂起的会话不持有套接字，也不持有传输层缓冲区。会话挂起时，缓冲区归还各自的池。被关闭的接收器或发送器的变换链阶段
也会归还（见[变换链](#transform-chains)）。

挂起的会话仍然占用资源。只有在对端回来或时间耗尽时，它的资源才会归还。把秒数设为重连的对端真正需要的时间。在没有
值得保留内容的状态上保留 `[Resumable(0)]`。

可以重建的应用状态不需要挂起。一个 pack 可以描述会话的内容：用户、进度和未完成的工作。同一份生成的代码把这个 pack
序列化到文件或数据库行中。文件或数据库列中的 pack 与线路上的 pack 是同样的字节。原因是 AdHoc 的序列化不绑定套接字。

- 把这种应用状态描述为 pack。
- 存储这些 pack。
- 对端回来时，用这些 pack 重建会话，无论是一分钟后还是一个月后。

只挂起你无法重建的东西：只送达了一部分的保证送达流，或进行中的事务。

<a id="packs-in-flight-at-the-moment-of-loss"></a>
#### 丢失时刻在途的 pack

- **接收侧。** 如果一个保证送达的 pack 只收到了一部分，会话保留它，处于未完成状态。接收方的位置也计入这个 pack 的
  字节。重连后，这个 pack 从套接字切断它的那个字节继续。接收方丢弃其他所有只收到一部分的 pack。
- **发送侧，保证送达的 pack。** 如果一个保证送达的 pack 只发出了一部分，它在日志中。重连后，日志从接收方报出的位置
  继续，即这个 pack 的中间。
- **发送侧，其他 pack。** 如果一个 pack 不受保证且正在发送，它随套接字被丢弃。在没有日志的连接一侧，运行时还会丢弃
  在发送队列中等待的 pack。它把这些 pack 报告给发送器的错误处理器。在记日志的一侧，会话挂起时队列保留。
- **挂起期间发送。** 在记日志的一侧，你的代码可以继续向挂起的会话发送保证送达的 pack。发送 pack 的线程立即把它放入
  日志。这个 pack 在重连后发出（直到日志上限）。如果一个 pack 不受保证，而你的代码在会话挂起期间发送它，这个 pack
  会被丢弃。
- **通道。** 如果保证送达的 `Stream` 或 `File` pack 正在传输，它**从套接字切断它的那个字节继续**。接收器保留这个
  pack 和它的接收端，直到重连。发送方从日志中再次发送剩余的字节。日志保存着这些字节第一次发出时的样子，所以你的
  数据源不会被再次读取。不受保证的通道随套接字丢失。接收器丢弃它已收到的部分，它的流以被拆除告终（见[流](#streams)）。
- **丢失了日志的发送方。** 如果日志不持有切断处之后的字节，接收方执行这些步骤：
  - 丢弃那个未完成的保证送达 pack，
  - 把这个 pack 报告给你的错误处理器（`onFailure`）：一个 `Dropped`，指出被连接丢失切断的保证送达 pack；这样的 pack 不是迟到，它的数据已经丢失，
  - 从发送方给出的位置继续
    （[发送方丢失了日志时](#when-the-sender-has-lost-its-journal)）。

<a id="when-a-parked-session-ends"></a>
#### 已挂起会话何时结束

如果对端及时回来并报出自己的会话，会话就继续（[身份与认领](#identity-and-reclaim)）。

如果时间先耗尽，会话永久结束。会发生这些事：

- 被扣留的关闭事件（`REMOTE_CLOSE_ABRUPTLY`）到达连接及其 Actor。Actor 的生命周期出口见
  [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)，
- 编解码器关闭，
- 日志被删除，
- 槽位回到池中。

之后到来的对端找不到会话，会开始一个新会话。

<a id="identity-and-reclaim"></a>
### 身份与认领

身份确认是一次普通的状态机握手，不是特殊模式。新套接字是匿名的。因此，每个连接都从头启动它的状态机，走你普通的
登录流程。首次登录和重连都是这样。用什么来识别一个对端由你的协议定义：令牌、账号或设备。

你的处理器认出对端时，它告诉传输层。为此，它调用连接的 `External`（生成的代码中是 `conn.ext_connection`）上的两个
方法之一：

| `External` 的成员               | 作用                                                                                                                                                                                                                                                                                                                                                                                 |
|:--------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `long identify(int id)`         | 设置此连接的身份，并触发 `resume`（见下文）。它不认领任何已挂起会话。它返回一个不透明的**会话 ID**。如果你用同一个身份再次调用它，它不会再次触发 `resume`。 |
| `long reclaim(long session_id)` | 对端给出来自上一次连接的会话 ID。如果以这个 ID 挂起的会话仍然存在，该会话**转移到此连接上**。此连接的新会话被丢弃。如果没有会话与这个 ID 相符，`reclaim` 就等同于用 ID 中的身份调用 `identify`。对端来得太迟、会话从未挂起、或该 ID 指的正是此连接本身时，就会这样。它返回此连接的新会话 ID。 |
| `long reclaim(long session_id, int id)` | 对来自对端的令牌执行 `reclaim`。令牌不是秘密：它包含槽位和身份，两者都可能被猜到。`id` 是这条连接的登录已证明的身份，通过密钥、UUID 或你信任的其他东西证明。只有当 `id` 就是令牌所指的身份时，挂起的会话才会转移。如果令牌不同，这条连接保留自己的会话，并以 `id` 标识。单参数形式用于服务器自己保存的令牌。在 Rust、C、Go 和 Dart 中，名称为 `reclaim_id`（`ReclaimId`）。在 TypeScript 中，为 `External.reclaim( connection, session_id, id )`。 |
| `int id`                        | 身份。未设置身份时为 `0`。 |
| `long session()`                | 此连接的会话 ID。没有会话 ID 时为 `-1`。 |
| `int parked`                    | 已挂起会话还要继续等待的秒数。时间已到、但运行时尚未移除该会话时为 `0`。连接没有已挂起会话时为 `-1`。 |
| `void lost()`                   | 以丢失方式结束连接。已确认身份的会话被挂起。 |

**会话 ID** 是对端从一个套接字保留到下一个套接字的唯一值。它包含会话的槽位和身份：槽位在高 32 位，身份在低 32 位。
你的代码把它交给其他代码，但从不拆开它。在对端上保存它，并在下次登录时交回来。

一个对端，账号 42，基于上面的 `Sessions` 描述：

| 步骤                                                             | Server 调用      | 结果                                                                        |
|:-----------------------------------------------------------------|:----------------------|:------------------------------------------------------------------------------|
| 首次 `Login`（`resume_token` 为 0），会话位于槽位 2    | `identify(42)`        | 会话 ID `2 << 32 \| 42`。`Welcome` 携带它，Client 保存它         |
| 套接字在 `Working` 中丢失                                  | -                     | 会话在槽位 2 上挂起                                                   |
| Client 重新拨号，用 `2 << 32 \| 42` 发送 `Login`，新槽位 4 | `reclaim(token, 42)`  | 挂起的会话转移到槽位 4，仍在 `Working` 中。新 ID `4 << 32 \| 42` |
| ✗ 另一个对端证明了账号 7，并发送猜到的 `2 << 32 \| 42` | `reclaim(token, 7)` | 什么都不转移。那条连接保留自己的会话，以 7 标识    |

<a id="continuing-on-the-accepting-side-reclaim"></a>
#### 在接受连接的一侧继续：认领

在接受连接的一侧，回来的对端到达一个**新**套接字。这个套接字得到一个新槽位，槽位上是一个处于第一个状态的新会话。
新登录在那里运行。你的登录处理器调用 `reclaim(session_id)`。如果已挂起的会话仍然存在，会发生这些事：

- 两个会话交换槽位。已挂起的会话移到新套接字上。新会话移到空出的槽位上，该槽位回到池中。
- 新会话收到 `OnClose()`。到达的会话收到 `OnOpen()`。
- 到达的会话得到新连接的加密密钥（见[变换链](#transform-chains)）。
- 到达的会话在此连接上完成身份确认，并在其上触发 `resume`。
- `reclaim` 返回对应新槽位的新会话 ID。把它发给对端。此后，旧的会话 ID 不再指代已挂起会话。

```csharp
// Server：在你的 Client.Login 处理器内部。conn 是该 pack 到达时所在的生成连接。
var ext = conn.ext_connection;
long session_id = pack.resume_token != 0
                      ? ext.reclaim(pack.resume_token, account_id) // 以此令牌和此账户挂起的会话移到此套接字上
                      : ext.identify(account_id);                  // 首次登录：仅身份（你的一个非零 int）
var session = (Connection)ext.Internal;                 // 认领之后：已挂起的会话，不再是 conn
// 通过 session 把 session_id 在 Server.Welcome 中发回；Client 保存它供下一次 Login 使用
```

`account_id` 是这次登录已证明的身份。它不是 pack 声称的值。先核对 `pack.account`。如果你不核对，任何人都可以用猜到的
账号和令牌登录。

`reclaim` 成功后，`conn`（你的处理器收到 pack 时所用的生成连接）是新会话。这个会话现在不在此套接字上。现在位于套接字上
的会话是传输层的 `Internal`。

![接受连接的主机在认领前后的槽位注册表。之前：槽位 2 持有身份为 42 的已挂起会话 S，其 Actor 处于 Working 状态，还有它的日志。槽位 4 持有新套接字和新会话 F。登录运行时，F 的 Actor 处于 Authorizing。客户端的 Login 携带令牌 2 << 32 | 42。你的处理器调用 ext.reclaim（令牌）。之后：槽位 4 持有套接字 2 上的会话 S，仍处于 Working。槽位 2 持有 F，并回到空闲池。标注：F 收到 OnClose。S 收到 OnOpen，然后是 resume（connection）。reclaim 返回新令牌 4 << 32 | 42，供下次登录使用。当没有已挂起会话与令牌相符时，reclaim 等同于 identify（42）。底部注释：令牌是槽位和身份，不是秘密。因此要先认证对端。](docs/img/dev-14-reclaim-slots.zh-CN.svg)

`reclaim` 是唯一的汇合点。在这一点上，新的登录状态机把套接字交给已挂起的工作状态机。例如：一个对端正处于
`Working` 中途，然后重连。它通过与首次连接的客户端相同的登录状态证明自己的身份。然后它在服务器侧继续 `Working`。
已挂起的会话已经持有所有 Actor、状态和字段。因此，恢复不是一个单独的协议。不要在它之上添加“我进行到哪了”数据包，
也不要添加你自己的重放逻辑。

`reclaim` 返回后，此套接字上的会话是已挂起的会话，处于它被挂起时的状态。你的处理器此后发送的所有 pack 都由这个会话
发出。因此，这个会话必须能发送完成对端登录的那些 pack。在它可能被挂起的每个状态中，它都必须能发送这些 pack。

这就是为什么上面的描述在 `Working` 中也列出了 `Server.Welcome`。重连的 Client 在 `Authorizing` 中等待 `Welcome`，而被
认领的会话从 `Working` 中应答。

<a id="continuing-on-the-dialing-side"></a>
#### 在拨号一侧继续

在发起连接的一侧，会话属于客户端再次使用的那个连接对象。在每一侧都一样：只有当连接确认了身份，会话才会被挂起。
因此，拨号一侧也在自己的连接上调用 `identify`。身份由它自己选择，例如接受一侧分配给它的身份。

当你重连同一个客户端时（在 C# 中，对同一个 `Network.TCP.Client<INT>` 调用 `Connect`，或对同一个
`Network.TCP.WebSocket.Client<INT>` 调用 `ConnectAsync`），会发生这些事：

- 如果时间尚未耗尽，客户端继续其已挂起会话。
- 如果时间已耗尽，旧会话先结束（其 Actor 收到关闭事件）。然后这次连接开始一个新会话。
- 如果重连失败，会话再次等待剩余的时间。

身份随连接对象一起保留。新套接字建立时，运行时自己触发 `resume`。如果你的连接处理器用另一个身份确认了该连接，
运行时就不这样做。

但是，连接事件会把连接自己的 Actor 放回它的第一个状态（[Actor 的种类与运行时的
Actor](#actor-kinds-and-the-actor-at-runtime)）。登录在这同一个连接对象上重新运行，丢失之前 Actor 所处的状态已经没了。
运行时恢复它拥有的项：已挂起的会话对象、日志和接收方的位置。因此，一条保证送达的流会从它停下的确切位置继续。

如果拨号一侧的状态机是通过一个**不**受保证的 pack 进入某个状态的，运行时不会重放这个状态。登录的重启也不会把状态机
送回那个状态。接下来的两节介绍你的代码如何解决这个问题。

差别来自对象：

- 在接受一侧，重启的登录状态机和已挂起的工作状态机是不同槽位上的不同对象。因此，登录的重启从不改变工作状态。
- 在拨号一侧，一个连接对象承载这两个状态机。

`Sessions` 描述中的 Client 的一次重连，逐步来看：

1. 双方都在 `Working`。套接字丢失。Client 的连接已确认身份，所以它的会话被挂起。
2. Client 重连同一个客户端对象。连接事件把它的连接的 Actor 放回 `Start`。在 Client 上，`Working` 已经没了。身份保留着，
   所以 `resume` 立即到来。
3. 你的代码发送 `Login`，以保存的会话 ID 作为 `resume_token`。Client 的 Actor 转入 `Authorizing`。
4. 在 Server 上，`reclaim` 把已挂起的会话放到新套接字上，仍在 `Working`。这个会话以 `Welcome` 应答。这就是为什么
   `Working` 也列出了 `Welcome`。
5. `Welcome` 把 Client 从 `Authorizing` 转入 `Working`。双方又都在 `Working` 了。

<a id="when-the-client-dials-again-by-itself"></a>
#### 客户端何时自己重新拨号

只有发起连接的一方才能再次发起连接。没有新连接，对端就会白白等待它的字节。因此，当这两个条件都成立时，客户端会自己
重新拨号，无需你的代码：

- 它的会话已挂起，
- 它的日志中有对端尚未确认的保证送达字节。

客户端在这些时间拨号：

- 第一次拨号：丢失后 1 秒，
- 之后每次等待：是上一次等待的 1.6 倍，最长 120 秒，
- 每次等待随机变化 ±20%。因此，同时失去同一服务器的客户端不会同时回到它那里。

运行时给每次拨号至少 20 秒来建立连接。当已挂起会话的时间耗尽，或某次连接接管了该会话时，拨号停止。

有三种情况会让运行时把一个活的套接字当作丢失。这时会话被挂起，这样的客户端再次拨号：

| 运行时看到什么                                                                                       | 在哪里   | 为什么新的套接字有用                                         |
|:-----------------------------------------------------------------------------------------------------|:---------|:-------------------------------------------------------------|
| 链路的 `[ReceiveTimeout]` 到期（[Pulse_](#pulse_-the-line-that-is-not-silent) 让仍在线的对端不沉默）    | 两端     | 对端或通往它的路径已不在                                     |
| 对端 10 秒内什么都没确认，但自它上次 `Confirm_` 之后，日志已发出一个 64 KiB 步长                         | 两端     | 隧道或代理在另一端已不在之后仍保持套接字打开，它接受写入的字节，但不送达这些字节 |
| 在**会话需要链路时**，链路 10 秒内两个方向合计承载不到 1 KiB                                            | 客户端   | 路径的速度几乎降到零：路径退化、拥塞窗口塌缩                 |

<details>
<summary>运行时如何判断链路的速度</summary>

只有在会话需要链路时，运行时才检查链路的速度。当以下条件之一成立时，会话需要链路：

- 套接字不接受本端写出的内容，
- 对端必须发送一个确认（自它上次确认之后已发出一个 64 KiB 步长），
- 一个保证送达的 pack 只收到了一部分。

要发送的内容很少的会话不是慢链路。对端每 64 KiB 确认一次。因此，几个小的保证送达 pack 的字节在到达之后很长时间内仍未
被确认，它们不算数。

运行时统计链路在两个方向上移动的量：套接字承载的字节，以及对端确认的字节。一条仍在移动字节的慢链路保持活动，即使它
非常慢。

</details>

<a id="resume-the-runtime-tells-your-code-that-the-session-continues"></a>
#### resume：运行时告诉你的代码会话在继续

续接握手是内部的。运行时用服务 pack 发送它。生成器自动把这些 pack 加入项目（[日志如何工作](#how-the-journal-works)）。
高层代码永远看不到这些 pack，也永远不发送它们。

续接只以生成方法 `resume(connection)` 的形式到达你的代码。当对端完成身份确认时，它在**两**端触发，每条连接一次：

- 在为保证送达的 pack **记日志**的一侧，它是继续的许可。日志交给新连接，保证送达的 pack 再次传输：先是再次发送的
  pack，然后是新 pack。
- 在**接收**保证送达的 pack 的一侧，它是信号，要求这一侧报出它已消费的位置。然后发送方从这个位置继续。当这一侧
  发出了该位置时，它返回 `true`。
- `resume(null)`（连接为 null）告诉接收一侧相反的消息。发送方无法从这个位置继续，因为它的日志没了。位置跳过丢失的
  字节，发送方不会再次发送这些字节。
- 还没有位置的接收方（在其会话的第一次连接上）得到同样的应答。它的位置被设为发送方日志的起点。它收到
  `resume(null)`，没有什么要恢复。

<details>
<summary>C# 中生成的接收一侧</summary>

生成的接收一侧，C# 代码：

```csharp
public bool resume(AdHoc.Connection.External connection)
{
    //在此 `connection` 上运行一次，就在
    //对端被确认身份（identify()/reclaim()）且此会话在其上继续的那一刻。
#region> Resumable
#endregion> ÿÿ.Resumable
    if (connection == null)
        return false;
    ext_connection = connection;

    control.Continue(); //对端被要求从此接收器的位置继续
    return true;
}
```

</details>

在只记日志的一侧，同一个方法设置连接、把日志上线，并返回 `false`。把你的代码放进 `Resumable` 区域。

<a id="restoring-the-state-of-a-receiving-side"></a>
#### 恢复接收一侧的状态

在有的一侧，状态机状态决定这一侧何时准备好接受续接的流。典型的是拨号一侧，因为它通常是保证送达流的接收方。在这样的
一侧，从 `resume` 开始恢复，而不是从你自己的重连记录开始：

1. 在非计划的丢失时，为当前状态机状态做一个**快照**。让连接回到第一个状态，以进行登录。
2. **仅**当 `resume(connection)` 以非 null 的连接发生时，才恢复快照。这是表明此连接续接了已确认身份会话的唯一信号。
3. 如果 `resume` 没有发生，就没有什么可继续的。从头开始。连接从未确认身份，或连接不可恢复时，就会这样。
4. 在 `resume(null)` 时，丢弃快照并重新同步。崩溃并丢失日志的发送方确认身份的方式与首次连接的发送方完全一样。因此，
   仅凭已确认的身份不能证明数据仍然存在。

`resume` 发生的时间在每一侧不同：

- 在接受一侧，它在你的登录处理器中发生，即处理器调用 `identify` 或 `reclaim` 时。这是在登录之后。
- 在连接保留了身份的拨号一侧，它在新套接字连上之后立即发生。这是在登录重新运行之前。

`resume` 也是生成连接的公开方法。因此，你的代码可以在接收一侧准备好的时刻自己触发它。

只有在会话挂起期间，接收方的位置才会在丢失后保留。如果接收方的会话没有被挂起，接收方不带位置地重新开始。

> [!IMPORTANT]
> 确保接收方的位置到达持有日志的会话。在接受一侧，这是被认领的会话，而不是运行登录的新会话。你的登录设计必须规定
> 哪一侧发送什么、何时发送。

这是你在运行时回调中做快照并恢复的应用状态。它不是你自己在线路上的恢复协议。

<a id="pitfalls-of-session-identity"></a>
#### 会话身份的陷阱

下面的代码取自上面的 `Sessions` 描述。如果代码没有标明其他位置，它就是 Server 上 `Client.Login` 的处理器。

**1. 身份 `0` 表示“未确认身份”。** 身份为 `0` 的连接永远不会被挂起。一次丢失会立即结束它的会话。

```csharp
ext.identify(user.row_index);        // ✗ 第一个用户的索引是 0：它的会话永远不会被挂起
ext.identify(user.row_index + 1);    // ✓ 你的任意非零 int
```

**2. 会话 ID 不是秘密。** 它是一个 `long` 中的槽位号和身份。单参数的 `reclaim` 会把已挂起会话移给给出该会话 ID 的
任何对端。首先，在你的登录中认证对端。然后给出对端已证明的身份。只有当令牌指向该身份时，会话才会转移。

```csharp
long id = ext.reclaim(pack.resume_token);              // ✗ 谁猜中一个槽位和一个账号，谁就接管该会话

if (!Authenticated(pack)) { /* 回复 Server.Denied */ return; }
long id = ext.reclaim(pack.resume_token, account_id);  // ✓ account_id 是登录已证明的身份，而不是 pack 声称的
```

单参数形式用于服务器自己保存的令牌。确保该令牌是你发给该对端的。

**3. 保留最新的会话 ID。** 每次 `reclaim` 都返回一个对应新槽位的新会话 ID。此后，旧的会话 ID 不再指代任何东西。

```csharp
// Client，Server.Welcome 的处理器
saved_token = welcome.session_id;   // ✓ 每次 Welcome 都保存，而不只是第一次
```

**4. 在 `reclaim(token, id)` 之前调用 `identify` 没有害处。** 你可以先用同一身份调用 `identify`。转移来的会话
会收到 `resume`。

**5. 在 `identify` 之前发送的保证送达 pack 会等待。** 会话确认身份之前，它的日志处于离线状态。pack 进入日志，不发往
对端。`identify` / `reclaim` 让日志上线（`resume`）。然后，等待中的 pack 按顺序发出。从未确认身份的会话不会被挂起。
它的连接关闭时，它放入队列的 pack 随之消失，也不会有任何报告。

- ✗ 不要：让承载保证送达 pack 的连接一直没有 `identify` / `reclaim`。它的 pack 会永远等待，并随连接一起丢失。
- ✓ 应该：在连接事件中或登录之后确认身份。在那之前发送的保证送达 pack（包括从 `Actor OnConnected` 发送的）会在会话
  确认身份时发出。

**6. 在接收保证送达 pack 的一侧，确保 `resume` 发生。** 发送方扣留其保证送达的 pack，直到接收方报出
位置（[日志如何工作](#how-the-journal-works)）。

- ✗ 不要：让接收一侧的连接保持未确认身份。它的 `resume` 永远不会发生，发送方只记日志。到达日志上限时，发送方的队列
  里再也没有东西出去。你的登录的 pack 也包括在内。
- ✓ 应该：在接受连接的一侧，在登录处理器中调用 `identify` / `reclaim`。这会触发 `resume`。在拨号一侧，在它自己的
  连接上调用 `identify`（[在拨号一侧继续](#continuing-on-the-dialing-side)）。

**7. 不受保证的状态转移不会被重放**（拨号一侧）。一个不受保证的 `Welcome` 把 Client 转入 `Working`。重连后，这个
Client 又回到 `Start`，并再运行一次登录。见[在拨号一侧继续](#continuing-on-the-dialing-side)中的步骤和
[恢复接收一侧的状态](#restoring-the-state-of-a-receiving-side)。

<a id="who-holds-an-identity-adhocconnectionsessions"></a>
#### 谁占着一个身份：`AdHoc.Connection.Sessions`

允许对端回来的服务器，每次写的都是同一段登录逻辑：

- 如果这个对端的会话已挂起，把它取回。
- 如果会话仍在一个已沉默的套接字上，让会话挂起。
- 如果一个正在发送数据的连接占着这个对端的位置，拒绝第二次登录。

运行时库替你做这些。`AdHoc.Connection.Sessions<H>` 为一个范围内的每个身份保存两项：

- 它的位置的占有者（你的连接，或任何知道该连接的对象），
- 它的会话的令牌。

它不为每次登录创建对象。是否允许第二次登录进入、告诉对端什么，仍由你的代码决定。

```csharp
static readonly AdHoc.Connection.Sessions<ToServer.Connection> devices = new(1, 1000, c => c.ext_connection);

// Server，Client.Login 的处理器，登录已证明了 `id` 之后
var ext = conn.ext_connection;
if( devices.Resumed( id, ext ) is { } back ) { /* 它的会话继续了：由会话来回答 */ }
else if( devices.DeadHalf( id, silent ) ) ext.Abort();         // 它现在挂起；设备再次登录并继续
else if( !devices.Claim( id, conn ) && devices.TakeOver( id, conn, silent ) < 0 ) Refuse( conn ); // 第二台设备
else devices.Identify( id, ext );

// 连接的关闭事件：会话结束，位置空出
devices.Left( id, conn );
```

`silent( holder )` 由你编写。它返回占有者的套接字已沉默多久，单位是毫秒。`0` 表示会话已挂起。`-1` 表示占有者最近发送过
数据：保留它。

重启之后，`Restored` 放回前一个进程持有的会话。

如果一个对端的两个程序每次只有一个在运行，它们可以共用位置，例如一个程序及其启动器。把第二个 `Sessions` 建在第一个之上。

- ✗ 不要：在套接字丢失时调用 `Left`。丢失的套接字让会话挂起。会话只在它的关闭事件中才结束。
- ✓ 应该：在关闭事件中调用 `Left`。被接替的占有者不归还任何东西。因此，旧连接迟到的关闭不会空出新连接的位置。

**谁来谁走。** 聊天显示谁在线。面板显示哪些设备在运行。大厅显示谁加入了。`Watch( watcher, id )` 让 `Sessions` 在 `id`
的位置被占用或归还时告诉 `presence`。你的 pack 包含给观察者的信息：

```csharp
devices.presence = ( watcher, id, here ) => {
    if( devices.Held( watcher ) is { } w ) Send( here ? new Online( id ) : new Offline( id ), w );
};

devices.Watch( me, friend );                                             // 从现在起
if( devices.Held( friend ) != null ) Send( new Online( friend ), conn ); // 以及现在的状态
```

离开的观察者此后不再观察任何身份。已挂起的会话并没有离开。在它的关闭事件之前，它的观察者什么也收不到。

- ✗ 不要：相信两个线程关于同一身份的两次 `presence` 调用的先后。迟到的 `Offline` 可能排在更新的 `Online` 之后。
- ✓ 应该：当顺序重要时，调用 `Held( id )`。它给出当前的状况。

<a id="guaranteed-delivery"></a>
### 保证送达

续接保住会话。但它不承诺丢失之前发出的 pack 会到达。`Resumable<HOST, PACKS>` 给出这个承诺。你在 Connection 体内声明它。
它指明 `HOST` 在该 Connection 上以保证送达方式发送的 pack。`HOST` 是该 Connection 的两个主机之一。这些 pack **只到达
一次、按顺序到达**，套接字丢失时也是如此。一个这样的声明是一段**保证送达段**：一条连接上的一个发送主机。

<a id="declaring-a-guaranteed-leg"></a>
#### 声明保证送达段

声明是一个扩展 `Resumable<HOST, PACKS>` 的接口。它可以设置日志的大小：

- `HOST` 是发送主机：包含该声明的 Connection 的 Left 主机或 Right 主机。
- `PACKS` 是一个 Pack Set，或一个由 pack、Pack Set、作用域和排除项组成的元组。这些表达式与 pack 头部 `HeaderFor<>` 的
  目标相同（见 [Pack Sets](#pack-sets) 和[由 pack 组装 pack](#building-packs-from-packs)）。你也可以在主机作用域上使用过滤器
  模板，旁边带排除项。例如：`Resumable<Server, (ToHub<@Hub>, X<@Hub.VolatileInfo>)>`，其中 `ToHub<>` 是你描述中的一个
  过滤器模板。
- `int resumable_megabytes => N;` 设置此段日志的最大大小，单位是 MB。默认值是 `100`，最小值是 `1`，最大值是 `2048`。一个
  会话的各位置之间的距离必须在有符号 32 位范围之内。值超出这个范围时，AdHocAgent 停止。

两个方向都保证送达、使用不同集合和日志大小、共享 30 分钟等待时间的一条链路：

```csharp
/// 主机在任何链路上可能发送的一切，快照 Telemetry 也包括在内。
interface Everything : _<(Tick, Flags, Nop, Note, Bulk, Order, Telemetry, Blob, Frame, FrameZstd, Thumb, Capture, Attachment, Album, Archive, Vault)>{ }

/// 值得记日志的 pack：除快照之外的一切。
interface Guaranteed : _<(Everything, X<Telemetry>)>{ }

[Resumable(30 * 60)]
interface CtoA : Connects<C, A>{
    [l____________<(Everything, C.HelloFromC, Relayed)>] // C → A
    [____________r<(Everything, A.HelloFromA)>]          // A → C
    [____________R<Live, Login>]                         // A 让对端登录
    struct One{ }

    [l____________<(Everything, C.HelloFromC, Relayed)>]
    [____________r<(Everything, A.HelloFromA)>]
    [____________R<One, Logout>]                         // A 让对端登出
    struct Live{ }

    /// C → A：整个保证集合，大 pack 包括在内，一个大日志。
    interface FromC : Resumable<C, (Guaranteed, C.HelloFromC, Relayed)>{
        int resumable_megabytes => 100;
    }

    /// A → C：更窄的集合，更小的日志。
    interface FromA : Resumable<A, (Tick, Note, Order, A.HelloFromA, Capture, Thumb)>{
        int resumable_megabytes => 20;
    }
}
```

<details>
<summary>示例：单一方向的保证送达段</summary>

只在一个方向保证送达的链路只声明一段。另一个主机的 pack 照常传输：

```csharp
[Resumable(10 * 60)]
interface BtoC : Connects<B, C>{
    [l____________<(Everything, B.HelloFromB, Relayed)>] // B → C
    [____________r<(Everything, C.HelloFromC)>]          // C → B：普通 pack
    struct One{ }

    /// 只有 B 发给 C 的 pack 能在套接字丢失后幸存；大 pack 留在此集合之外。
    interface FromB : Resumable<B, (Guaranteed, B.HelloFromB, Relayed, X<Blob>)>{
        int resumable_megabytes => 50;
    }
}
```

</details>

两个集合都不包含 `Telemetry`，这是有意的。快照描述当前状态。重连后，发送方会再次完整发送它。如果发送方再次发送旧的
样本，它们只会填满日志。

你也可以在 `VirtuallyConnects` 体内声明 `Resumable`（见[虚拟连接与中继](#virtual-connections-and-relays)）。隧道的会话与
套接字的会话有同样的生命周期：

- **确认它的身份**：在它的一端（隧道）上，用你的登录已证明的身份调用 `identify( id )`。它返回会话的令牌。
- **丢失使它挂起。** 当承载连接消失，或远端的结束到来时，就发生丢失。远端那一段丢失时，中继也会发送这个结束。已确认
  身份的会话在两端都等待 `resumable_seconds`，保留其日志和位置。你的代码立即收到 `OnClose()`。运行时把关闭事件（`OnExternalEvent`）
  压住，直到等待结束。
- **新隧道把它取回。** 每一端都打开一条通往同一远端的新隧道，或由远端打开。在其连接事件中，每一端用它保存的令牌调用
  `reclaim( token, id )`。挂起的虚拟连接取代新的虚拟连接，后者关闭。然后挂起的虚拟连接继续：日志从远端停下的位置
  再次发送。令牌保持不变。
- **没有人按时回来。** 等待结束时，关闭事件 `REMOTE_CLOSE_ABRUPTLY` 到来。未确认身份的会话不会挂起：它随隧道关闭。

```csharp
Relayed.Connection.OnEvent.handlers += ( conn, e ) => {
    if( !e.IsConnect() ) return;
    var end = ( Relayed.Connection.Tunnel )conn.ext_connection;
    token = token == 0 ? end.identify( peer ) : end.reclaim( token, peer );   // 同一个远端：它的会话继续
};
```

<details>
<summary>各语言中 identify 和 reclaim 的名称</summary>

`identify` 和 `reclaim` 的名称在每种语言中不同：

| 语言                         | 方法                                              | 属于                     |
|:-----------------------------|:--------------------------------------------------|:-------------------------|
| C#、Java、TypeScript、Dart   | `identify` 和 `reclaim`                           | 隧道的一端               |
| Go                           | `Identify` / `ReclaimId`                          | 隧道的一端               |
| Rust                         | `identify` / `reclaim_id`                         | 虚拟连接                 |
| Swift、C++                   | `identify` / `reclaim( token, id )`               | 虚拟连接                 |
| C                            | `gen·<V>·Connection·identify` / `reclaim_id`      | -                        |
| Python                       | 方法 `identify( id )` / `reclaim( token, id )`    | 虚拟连接                 |

</details>

应用保留的虚拟连接（它在其上发送的虚拟连接）在丢失前后是同一个对象。

<a id="how-the-journal-works"></a>
#### 日志如何工作

- **发送。** 生成的代码在把每个保证送达的 pack 放入队列时给它打上标记。日志是生成的发送器与套接字之间的阶段。被标记
  的 pack 的字节发出时，日志复制这些字节，在 pack 的变换链（如果有）之后。`PACKS` 之外的 pack 直接通过，不复制。
  当日志达到 `resumable_megabytes` 时，发送侧不再从队列中取 pack，直到接收方确认。这适用于所有 pack，无论是否保证
  送达，因为同一个队列保持它们的顺序。只有服务 pack 继续发出。套接字在线时，同样的规则更早适用：当 512 KiB 已发出
  而未确认时。在 UDP 连接上，`window` 设置设定这个上限。套接字丢失时在途的字节会在下一个套接字上再次发送。
- **确认。** 接收方统计它已取走的保证送达 pack 的字节，包括未完成的那个 pack。这个计数是它的**位置**。每当它的位置
  越过又一个 64 KiB 台阶，接收方就发送一个 `Confirm_`。接收方在每次接收调用时检查一次。然后发送方释放该台阶之下的
  所有已记日志的字节。
- **开始与继续。** 接收方在它的 `resume` 中报出它的位置。发送方从这个位置再次发送日志，然后继续发送新 pack。在位置
  到达之前，保证送达的 pack 只进入日志，不发送。会话的第一次连接和重连之后都是这样。不受保证的 pack 照常传输，所以
  你的登录可以运行。因此，接收一侧必须到达 `resume`
  （[resume](#resume-the-runtime-tells-your-code-that-the-session-continues)）。否则，保证送达的 pack 会填满日志。到达上限
  后，队列里再也没有东西出去。你的登录的 pack 也包括在内。
- **日志存在哪里。** 从已确认身份的会话的第一个套接字起，日志的文件位于当前目录的 `journal` 目录中
  （`Resumable.dir`）：
  - 连接打开期间，日志在内存中，最多 4 MB。只有超出这个大小的积压才写入文件，
  - 会话挂起期间，字节写入该目录中 4 MB 的文件，
  - 在 C# 中，静态成员 `AdHoc.Connection.Transmitter.Resumable.dir` 给出这个目录。如果它是 `null`，会话只在内存中，
  - 同一时间只有一个进程持有该目录。第二个进程把它的会话保存在内存中，把多出的字节保存在系统临时目录下它自己的
    文件中。下一个进程无法接手这些会话。

  每次确认时，运行时删除完全位于已确认位置之下的文件。当所有字节都已确认时，日志不再
  持有任何字节。如果文件操作失败，会话结束。

你的代码看到每个保证送达的 pack 只到达一次、按顺序到达，仅此而已。握手、位置和日志都在生成的代码和运行时中。

<details>
<summary>握手的服务 pack</summary>

在流式传输层上（TCP、WebSocket 或隧道），两侧在**服务 pack** 中互相发送它们的信息。服务 pack 是普通的生成 pack，你不
声明它们。当项目在某条流式连接上保证送达 pack 时，生成器加入五个服务 pack，其线路 ID 为 250 到 254。它像对所有 pack
一样生成它们的序列化、解析和分发。运行时只持有握手的逻辑。

| Pack        | 字段 | 发送者              | 含义                                                                       |
|:------------|:-----|:--------------------|:---------------------------------------------------------------------------|
| `Confirm_`  | -    | 接收方              | 接收方又取走了一个 64 KiB 台阶。日志释放到该台阶为止的字节                  |
| `Continue_` | 位置 | 接收方，每连接一次  | 从此位置继续                                                               |
| `Fresh_`    | -    | 接收方，每连接一次  | 没有位置：这一侧的会话是新的                                                |
| `Ok_`       | -    | 发送方              | 日志持有所报出的位置。此 pack 之后的字节从该位置继续                        |
| `Lost_`     | 位置 | 发送方              | 日志不持有所报出的位置（或在本会话中尚未应答过）。流从此位置继续            |

</details>

- 服务 pack 代价很小：
  - 每 64 KiB 保证送达的 pack 一个 `Confirm_`，长 1 字节，
  - 位置为 3 到 5 字节。默认 `resumable_megabytes` 为 100 时，它是 4 字节。当该连接上的最大值为 7 或更小时，它是 3
    字节。只有在 2048，即运行时接受的最大值时，它才是 5 字节。
- 位置的宽度来自该连接自身的日志。因此，生成该连接任一端的每个项目得到的宽度相同。`resumable_megabytes` 的改动如果
  跨过 7 或 2047，宽度就会改变。这时，一起生成并部署两端。
- 在新套接字上，拨号一侧只发送它的登录。只有在两件事之后，保证送达的 pack 才会在两个方向上传输：你的代码确认了对端的
  身份，双方交换了各自的位置。然后，被丢失切断的保证送达 pack 继续，或在 `Lost_` 之后被丢弃。

在 UDP 上，数据报头部携带同样的信息（[UDP 连接](#udp-connections)）。

![发送方与接收方之间的保证送达。在发送方，日志条带显示 base、acked、sent 和 next 四个位置。acked 之下的字节被释放，它们的文件被删除。未确认的字节先在内存中，然后在 4 MB 文件中。整个日志的最大值是 resumable_megabytes。保证送达的 pack P1 到 P5 进入日志。未标记的 pack 从旁经过。在线上，pack 不携带额外字节。生成的服务 pack 在 pack 之间传输。Confirm_、Fresh_ 和 Ok_ 只有线路 ID。Continue_ 和 Lost_ 另带 3 到 5 字节的位置。接收方的位置计入它已取走的每个保证送达字节，也包括被丢失切断的 P3 的字节。P3 被保留，并从那个字节继续。下方三个面板。在线时，每 64 KiB 一个 Confirm_ 让发送方释放该台阶以下的字节。重连后，发送方以 Ok_ 回答 Continue_（位置），并从该位置再次发送。发送方崩溃后，Lost_（新位置）让接收方向前移动，其代码收到 resume（null）。](docs/img/dev-14-guaranteed-journal.zh-CN.svg)

<a id="what-the-guarantee-costs"></a>
#### 保证的代价

- 每个保证送达的 pack 在每次发送时都被复制进日志，而不只是在丢失之后。
- 接收方报告自己的进度：每 64 KiB 保证送达的 pack 一个 `Confirm_`（只有线路 ID）。id 为一字节时，这是 1 字节，
  约 0.002%。新套接字在每个方向增加一个位置，外加一个 `Ok_` 或 `Lost_`。
- pack 本身不为保证携带任何东西。没有 `Resumable` 的连接不为它携带任何字节。
- 没有在流式连接上保证送达 pack 的项目没有这五个服务 pack，它们也不占 pack 编号。每个带 TCP 或 WebSocket 连接的项目
  总是有的唯一服务 pack 是 `Pulse_`（[Pulse_：不会沉默的线路](#pulse_-the-line-that-is-not-silent)）。
- 日志持有每一个未确认的字节，每个连接每个发送主机最多 `resumable_megabytes`。在会话的整个生命周期中，无论是否挂起，
  它都持有这些字节。只保证那些不能丢失的 pack。
- 保证送达 pack 的连接把它的变换链应用到**每个 pack** 上，而不是整个流。重连后，运行时用写入 pack 时所在连接的密钥
  解密日志中的 pack。如果接收方丢失了某个 pack 的密钥，它丢弃整个 pack（见[变换链](#transform-chains)）。

<a id="when-the-sender-has-lost-its-journal"></a>
#### 发送方丢失了日志时

只有在发送方的会话和日志文件存在期间，保证才有效。日志随会话一起挂起。发送方进程结束或崩溃时，文件保留下来。在 C# 中，
`Network.TCP` 主机的 `stop( wait_ms )` 挂起它的会话，并干净地关闭它们的文件。在下一个进程中，主机的 `restore( internals )`
在主机接受调用方之前接手这些会话。等待已到期的会话被删除。重启之后，只有使用 `resumable_sync_ms` 时日志才会继续。

重连的接收方可能报出一个发送方现在不持有的位置。典型情况是发送方崩溃后带着空日志回来。这时，发送方以 `Lost_` 和它能
继续的位置作答。在本会话中尚未应答过的日志也给出同样的回答。因此，发送方绝不会把更早会话的位置当作本会话的位置。

然后，接收方上会发生这些事：

- 它的位置向前跳过那些现在已不存在的字节。它不会永远等待这些字节。
- 如果它正处于一个保证送达 pack 的中间，它丢弃这个 pack，并把它报告给你的错误处理器。
- 它的代码收到 `resume(null)`。代码看到一个缺口，必须重新同步（[恢复接收一侧的
  状态](#restoring-the-state-of-a-receiving-side)）。

`PACKS` 之外的 pack 照常传输。它们随会话继续，但随套接字丢失的 pack 就是丢了。挂起时间超过其秒数的会话重新开始。时间
耗尽时，它的 Actor 就已收到关闭事件。

<a id="rules-for-resumable"></a>
#### `Resumable<HOST, PACKS>` 的规则

| 规则                                                                                                                           | 否则 agent 的做法                                                                                                                                                                                                    |
|:-------------------------------------------------------------------------------------------------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 你只能在 Connection 体内声明它（`Connects` 或 `VirtuallyConnects`）。                                                          | 停止：“... is a Resumable, and a Resumable can be declared only inside a Connection body. Move it into the Connection whose leg it guards.”                                                                           |
| `HOST` 是该 Connection 两个主机之一。                                                                                          | 停止（退出码 77）：“Resumable X ... names H as HOST, but C connects L and R. HOST has to be one of them.”                                                                                                               |
| Connection 带 `[Resumable(seconds)]`，最少一秒。只有当会话在丢失后继续时，日志才有用。                                           | 停止：“The connection C ... declares a Resumable but carries no [Resumable(seconds)]: say how long a session outlives its socket, at least one second.” / “[Resumable(0)] on the connection C ... is too short ...” |
| `resumable_megabytes` 为 1 或更大。                                                                                            | 停止：“X ... sets resumable_megabytes to N; the journal needs at least one megabyte.”                                                                                                                                 |
| `resumable_megabytes` 为 2048 或更小。                                                                                         | 停止：“X ... sets resumable_megabytes to N; the journal holds at most 2048 megabytes, …”                                                                                                                                                            |
| 每个 Connection 每个主机一份声明。一个 Connection 可以每个方向各带一份声明。                                                    | 停止（77）：“A and B both make H resumable on C. One Resumable per host per connection: merge their pack sets into one declaration.”                                                                                    |
| 只有 `HOST` 在该 Connection 上真正发送的 pack 才算数。                                                                         | 警告并丢弃该 pack：“Resumable X ... lists P, but H does not transmit it on C; the pack is dropped from the set.”                                                                                                      |
| 之后，集合中还剩一个或更多 pack。                                                                                              | 停止（77）：“Resumable X ... is left with no pack: H transmits none of the packs it lists on C.”                                                                                                                        |
| 你不在 `[UDP]` Connection 内声明它。                                                                                           | 停止（见 [UDP 连接的规则](#rules-for-udp-connections)）。                                                                                                                                                              |

<a id="what-the-generator-produces-for-a-guaranteed-leg"></a>
#### 生成器为保证送达段生成什么

- 声明变成一个**头部 pack**。它的名称是声明的名称末尾加一个下划线（`FromB_`、`FromC_`）。它**没有字段**，有三个常量：
  - `mb`：日志的大小，
  - `Host`：发送主机的编号，
  - `Conn`：连接的编号。

  它像其他所有头部一样绑定（见[由 pack 组装 pack](#building-packs-from-packs)）。头部在线上不占空间。它把 pack 标记为
  保证送达，应用永远看不到它。
- 发送一侧的生成连接持有日志（大小为 `resumable_megabytes`）。它在 `resume` 中把日志上线。接收一侧的生成连接统计它已
  取走的内容，并在 `resume` 中报出它的位置。这些事你的代码都不用做。
- 生成器为项目生成五个服务 pack（`Confirm_`、`Fresh_`、`Continue_`、`Ok_`、`Lost_`），其线路 ID 为 250 到 254。当项目的
  一条或更多流式连接保证送达 pack 时，它就这样做。
- 编号 250 到 255 在每个项目中都相同：
  - agent 不把它们分配给其他任何东西，
  - [编号表](#numbers-tables)不保存它们，
  - 新的 pack 永远不会移动它们。

  如果编号表中的某个条目已占用这样的编号，它会得到一个新编号，并伴随一条警告。项目有 `Pulse_` 时，它的 id 为 255。

<a id="udp-connections"></a>
### UDP 连接

Connection 上的 `[UDP(seconds)]` 表示由 UDP 承载该 Connection。

<a id="every-pack-guaranteed-both-ways"></a>
#### 每个 pack 都保证送达，双向

数据报可能单独丢失、重复或乱序，而连接仍然保持。因此，在 UDP 上，一个不在日志中的 pack 可能永远不会到达。

因此，`[UDP]` Connection 在两个方向上保证**每个** pack。agent 为两个主机各声明一个 `Resumable<HOST, PACKS>`。这个声明
包含该主机在此 Connection 上发送的每个 pack。如果连接的两台主机是同一类型，就只有一种主机类型，它得到一个声明。

保证送达修复丢失的套接字。UDP 以同样的方式修复每个丢失的数据报：

1. 接收方从数据报的编号看出缺口。
2. 它请求从它收到的最后位置继续。
3. 发送方从日志中再次发送剩余的字节。

送达只发生一次、按顺序进行，连接丢失时也是如此。

一份完整的描述，快照不加保护（[在 UDP 上让 pack 不受保护](#leaving-packs-unguarded-on-udp)）：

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

        /// 快照：下一个替换上一个，所以丢了一个不值得重放。
        interface Volatile : _<(Client.PlayerPosition, Server.Telemetry)>{ }

        [UDP<Volatile>(30 * 60)]                          // 在 UDP 之上；会话比其套接字多活 30 分钟
        interface GameLink : Connects<Client, Server>{    // 这里没有 Resumable<HOST, PACKS>：每个 pack 都已得到保证
            [l____________<(Client.Input, Client.PlayerPosition, Chat)>]
            [____________r<(Server.Score, Server.Telemetry, Chat)>]
            struct Play{ }
        }
    }
}
```

没有排除项时，特性是 `[UDP(30 * 60)]`。

- `seconds` 是 Connection 的 `[Resumable(seconds)]`：套接字丢失后会话继续多久，最少一秒。不带 seconds 的 `[UDP]` 使用
  Connection 的 `[Resumable(seconds)]`。你必须给出两者之一。如果两个都给出，它们必须相等。
- 主机在此 Connection 上发送的每个 pack 都被复制进发送方的日志，被排除的 pack 除外。每个发送主机的
  `resumable_megabytes` 为 100。你不能改变这些日志的大小。
- 每个受保护的 pack 都是保证送达的 pack。因此，[身份与认领](#identity-and-reclaim)的规则对它们全部适用：
  - 在你的代码在连接上发送之前，确认连接的身份，
  - 确保接收一侧到达 `resume`。
- 如果 `[UDP<EXCLUDE_PACKS_SET>]` 没有排除你登录的 pack，它们也受保护。发送受保护登录 pack 的一侧先确认其连接的身份，
  在连接打开时立即进行。
- 两侧在数据报的头部中互相发送关于已记日志的流的信息，不在 pack 中发送。UDP 连接不发送服务 pack。
- 保证送达 pack 的标记是头部 pack。它们的名称是 Connection 和主机的名称：`Connection_Host_`（这里是 `GameLink_Client_`
  和 `GameLink_Server_`）。它们没有字段，在 pack 中不占空间。agent 给它们的编号高于项目中最高的 pack 编号。它不把这些
  编号保存在[编号表](#numbers-tables)中。
- 生成的连接带有布尔常量 `udp_`。它运行在 UDP 运行时上，而不是 TCP 上。
- `[UDP]` Connection 上的变换链（`[Zstd]`、`[ChaCha20]` 等）应用到在其上发送的**每个 pack**。因此，一个丢失的数据报
  不会破坏其后所有 pack 的压缩器或加密算法。所有带 `Resumable<HOST, PACKS>` 的 Connection 都是这样，在 TCP 上也是如此
  （见[变换链](#transform-chains)）。`[Noise]` 是例外。它留在连接上，密封连接的数据报。链的其余部分应用到 pack 上。

在运行时，每个数据报以 9 字节头部开始。在流上，服务 pack 携带确认和位置。在 UDP 上，这个头部携带它们。数据报传输层
没有 FIN。运行时通过对端的沉默发现对端已丢失。沉默会触发 `OnReceiveTimeout`。如果 `OnReceiveTimeout` 返回 `0`，已确认
身份的会话被挂起，与 TCP 上一样。

要加密 UDP 连接，在它上面写 `[Noise]`，使用两条消息的模式：NK、IK 或 KK。在生成的区域“The keys of Noise”中给出密钥，
与所有连接一样（[加密与认证](#encryption-and-authentication)）：

```csharp
[UDP(30 * 60), Noise(NoiseAttribute.Pattern.NK)]   // ✓ 握手搭乘前两个数据报
interface GameLink : Connects<Client, Server>{ /* … */ }

[UDP(30 * 60), Noise]                              // ✗ 单写 [Noise] 即 XX：三条消息，而 UDP 只有两条
interface GameLink : Connects<Client, Server>{ /* … */ }
```

然后，每个数据报的载荷都用 ChaCha20-Poly1305 就地密封：

- 9 字节头部保持明文，密封把它作为关联数据保护，
- 16 字节标签跟在正文之后。

运行时丢弃伪造、损坏或重放的数据报，连接继续。

<details>
<summary>UDP 主机的设置</summary>

UDP 主机的设置见下表。在 C# 中，主机是 `Network.UDP.Host`。在 Python 中，它是
`org.unirail.Network.UDP.Host( name, channel, idle_timeout = …, … )`，带 `bind`、`connect`、`reconnect`、`describe` 和
`close`。

| 设置           | 默认值     | 含义                                                                                                                                                                                                                                                                |
|:---------------|:-----------|:--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `idle_timeout` | 30 000 ms  | 如果这段时间内没有收到任何数据，运行时调用 `OnReceiveTimeout`。在会话打开之前，它是连接的接收超时。之后，适用连接的 `[ReceiveTimeout]`（[连接](#connections)）。 |
| `keepalive`    | 15 000 ms  | 如果这段时间内没有发送任何数据，运行时发送一次 ping。ping 维持 NAT 绑定和对端的空闲计时器。会话打开后，该值变为连接 `[ReceiveTimeout]` 的三分之一。 |
| `mtu`          | 1200 字节  | 发送的最大数据报载荷，也是接收的最大数据报载荷。握手把这个值告诉对端，每一方发送的数据报都不大于两个值中较小的那个（[数据报大小与接收内存](#datagram-size-and-receive-memory)）。 |
| `window`       | 256 KiB    | 一个连接可以已发出而未确认的最大日志字节数。`congestion` 开启时，发送窗口从 10 个 `mtu` 大小的数据报开始，最多增长到这个值。`congestion` 关闭时，发送窗口始终是这个值。 |
| `congestion`   | 开         | 带 pacing 的拥塞控制。如果关闭，发送方以窗口允许的最快速度发送。只在局域网或专用链路上关闭它。 |

</details>

<a id="datagram-size-and-receive-memory"></a>
#### 数据报大小与接收内存

UDP 连接的每一方都把自己接收的最大数据报告诉另一方：它的 `mtu`。这个值占 2 个字节，小端序，位于客户端的 INITIAL 中
（在多路复用端口的名字字节之后），以及服务器的 ACCEPT 的末尾。连接发送的数据报不大于它自己的 `mtu` 与对端 `mtu` 中
较小的那个。不发送这个值（`0`）的对端接收 1200 字节，这是每条路径都能通过的大小。

运行时利用这一约定让接收内存保持很小：

- 每个循环接收到一个缓冲区中。它的大小是该循环各套接字中最大的 `mtu` 加一个字节。监听套接字至少按 1200 字节计算，
  因为每个 INITIAL 都被填充到 1200 字节。如果因为添加或移除套接字而使缓冲区的大小改变，循环就创建一个新缓冲区。
- 填满整个缓冲区的数据报比循环宣告的更大。Linux 会截断这样的数据报，Windows 会使读取失败，因此运行时丢弃它并继续读取。
- 如果连接的接收代码还没有空间，连接就保留装有该数据报的缓冲区，循环另取一个同样大小的缓冲区。一个缓冲区只装一个数据报，
  因此保留的字节所用的内存最多比它们自身的大小多一个缓冲区。之后到达的字节接在它们后面，最多到 `window` 再加两个缓冲区。
- 循环把归还的缓冲区保存在一个池中。每秒一次，池释放自上次以来没有借出的缓冲区：即这一秒中池持有的最少缓冲区数。
  繁忙的池保留它所用的缓冲区，空闲的池两秒后变空。池没有固定上限，也没有内存被永久保留。

其他 UDP 协议栈的做法，以及本设计从中借鉴了什么：

| 协议栈 | 接收缓冲区 | 池 | 关于数据报大小的约定 |
|:------|:---------------|:-----|:---------------------------|
| QUIC（RFC 9000） | 端点准备接收的大小 | 未规定 | 传输参数 `max_udp_payload_size`：对对端发送内容的限制，默认 65527，至少 1200 |
| quinn | `max_udp_payload_size`（默认 1472）乘以 GRO 段数和批量大小 | 没有池；一个重复使用的缓冲区，字节作为它的切片保留 | 宣告 `max_udp_payload_size`；路径 MTU 发现，最多到对端的值 |
| msquic | 1472 字节，启用接收卸载时为 64 KiB | 每个核心一个池，最多 256 个空闲块；在 Windows 上每秒归还 8 个块 | 宣告 MTU 减 28；发送不超过对端的值 |
| WireGuard（Linux 内核） | 没有自己的：一个数据报大小的 `skb` | 无 | 无：MTU 在接口上设置 |
| wireguard-go | 每个包 64 KiB（iOS 上 1700 字节） | `sync.Pool`，桌面上没有上限，iOS 上 1024 个缓冲区 | 无：MTU 在接口上设置 |

AdHoc 从 QUIC 借鉴宣告的上限，从 quinn 和 msquic 借鉴按宣告大小分配的缓冲区，从 msquic 借鉴随时间释放空闲缓冲区。
它避开了这些已知问题：

- quinn 0.10.1 默认宣告 65527，并为每个端点分配 128 MiB 的接收缓冲区，直到默认值改为以太网 MTU。
- quinn 把收到的字节作为接收缓冲区的切片保留，因此一个仍被持有的小切片会留住整个缓冲区。
- msquic 直到 2024 年才在 Windows 上收缩它的接收池，在 Linux 上至今仍不收缩。
- wireguard-go 给每个包一个 64 KiB 的缓冲区，并且在桌面上不限制它的池。在 iOS 上，Network Extension 的内存限制迫使它
  把缓冲区减到 1700 字节，把池减到 1024 个缓冲区。

<a id="rules-for-udp-connections"></a>
#### UDP 连接的规则

| 规则 | 否则 agent 的做法 |
|:--|:--|
| `[UDP]` 只放在 Connection 上，不放在 Actor 或状态上。传输层适用于整个连接。（C# 允许该特性在 struct 上通过编译，但 agent 会拒绝它。） | 停止：“[UDP] on X ...: the transport is chosen for a whole connection. Move it to C.” |
| `[UDP]` Connection 内没有 `Resumable<HOST, PACKS>`。每个 pack 已经得到保证。 | 停止（77）：“The connection C ... is [UDP]: every pack on it is guaranteed already, both ways. Remove the Resumable X ...; to leave packs out, list them in [UDP<EXCLUDE_PACKS_SET>].” |
| 给出等待时间：`[UDP(seconds)]` 或 `[Resumable(seconds)]`，最少一秒。如果两个都给出，它们必须相等。 | 停止：“... says [UDP(a)] and [Resumable(b)]: two waits for one session. Keep one of them.” / “... is [UDP] without seconds: say how long a session outlives its socket - [UDP(seconds)], at least one second.” / “[UDP(0)] on the connection C ... is too short ...” |
| 除 TypeScript 外，所有运行时都有 UDP 传输层。不要用 TypeScript 生成 `[UDP]` Connection 的主机（浏览器无法打开 UDP 套接字）。Dart 在 `dart:io` 上有 UDP 传输层（`Network.udp.dart`）。这样的主机的 Web 构建无法编译。 | 停止：“The connection C ... is [UDP], and its host H is generated in TypeScript: the TypeScript runtime has no UDP transport ... Take [UDP] off the connection, or InTS off the host.” |
| 不要把 `[UDP]` Connection 和 TCP 连接列在同一个 `Multiplex<...>` 中。一个端口是 UDP 端口或 TCP 端口，不能两者都是。把 `[UDP]` 连接放进它们自己的多路复用器（[多路复用](#multiplexing)）。 | 停止：“The multiplexer M ... lists the [UDP] connection C ... and the TCP connection T ...: one port is either UDP or TCP. Put the [UDP] connections into a multiplexer of their own.” |
| `[UDP]` Connection 上的 `[Noise]` 取 NK、IK 或 KK。握手使用前两个数据报，而 XX 需要三条消息。不带模式的 `[Noise]` 即 XX。 | 停止：“The Noise ... on the [UDP] connection C ... takes the pattern XX: over UDP the handshake rides the INITIAL and the ACCEPT, two messages, and XX takes three. Choose NK, IK or KK: [Noise(NoiseAttribute.Pattern.IK)].” |

<a id="leaving-packs-unguarded-on-udp"></a>
#### 在 UDP 上让 pack 不受保护

有些 pack 不值得这份保证：一次遥测采样、一次位置更新，或一个会被下一个快照替换的快照。在泛型实参中点名它们：
`[UDP<EXCLUDE_PACKS_SET>(seconds)]`。然后它们照常在 Connection 上传输，在两个方向上，从发送它们的每个主机发出。但它们
**不受保护**：日志中没有副本，也不重放。在 `GameLink` 示例中，`Volatile` 让 `PlayerPosition` 和 `Telemetry` 不受保护。

- `EXCLUDE_PACKS_SET` 的形式与 `Resumable<HOST, PACKS>` 的 `PACKS` 相同：一个 Pack Set，或一个由 pack、Pack
  Set、作用域和排除项组成的元组。
- 如果一个不受保护的 pack 随其数据报丢失，它就永久丢失，也不会有任何报告。它不在日志中。重放会带回同一数据报中受保护
  的 pack，但不会带回不受保护的 pack。连接丢失之后，不受保护的 pack 也不会被重放。
- 如果一个主机在此 Connection 上的所有 pack 都被排除，它不保留日志。
- 如果没有任何主机在此 Connection 上发送某个列出的 pack，这个 pack 不改变任何东西。agent 会给出警告，因为这很可能是
  集合中的一处错误：
  “[UDP<…>] on C ... lists P to exclude, but no host sends it on this connection: nothing to exclude.”
- `seconds` 的作用与 `[UDP(seconds)]` 中相同。不带 seconds 的 `[UDP<EXCLUDE_PACKS_SET>]` 使用 Connection 的
  `[Resumable(seconds)]`。

> [!NOTE]
> UDP 连接的保证就是保证送达的保证。它的代价适用于每个 pack：日志中的一份副本。在 TCP 上，你选择不能丢失的 pack。
> 在 UDP 上，你选择可以丢失的 pack。

<a id="session-rules-at-a-glance"></a>
### 会话规则一览

| 规则 | 细节 |
|:--|:--|
| 会话 | 生成的连接对象、它的 Actor 及其状态，以及你的代码附加的对象。套接字只承载它。没有 `[Resumable]` 时，会话和套接字一起结束。 |
| 连接丢失或断开 | 套接字错误、以 `0` 回答的超时、对端关闭、无法分发的线路 ID，或 `lost()`。如果对端已确认身份且 `resumable_seconds` 返回大于 0 的值，会话被挂起。否则会话结束。 |
| 优雅关闭、`Abort` | 由你自己的代码发起。它们总是立即结束会话。 |
| `[Resumable(seconds)]` | 在 Connection 上：其所有状态的等待时间。在状态上：覆盖 Connection 值。`[Resumable(0)]` 在该状态关闭挂起。`[Resumable]`（只在状态上）保留 Connection 值。当保证送达段持有未确认的 pack 时，取两个值中较大的一个。默认值是 `0`：会话随套接字结束。你在声明 Connection 的地方写它，或写在连接修改器上。修改器替换所导入 Connection 的特性。 |
| 生成的等待 | 每个连接一个字段。连接上每个 Actor 的每个状态在成为当前状态时写入它。`resumable_seconds(connection, event)` 在 `ResumableSeconds` 注入区之后返回它。 |
| 挂起期间 | 槽位、生成的连接、Actor、状态、你的对象和日志保留。套接字和缓冲区不保留。Actor 收不到事件。`OnClose` 运行。关闭事件被扣留。 |
| 身份 | 在每个新套接字上运行你普通的登录状态机。然后调用 `identify(id)`（非零 `int`，返回一个会话 ID）或 `reclaim(session_id)`（把一个已挂起会话移到此连接上，返回一个新的会话 ID）。没有单独的恢复协议。 |
| 拨号一侧 | 只有当它自己的连接已确认身份时，它才被挂起。当你重连同一个客户端时，它继续其已挂起会话。这次连接会重启它自己 Actor 的状态机。如果身份保留，套接字建立时 `resume` 立即到来。 |
| 汇合点 | `reclaim` 之后，已挂起会话在套接字上应答。在会话可能被挂起的状态中，它必须能发送完成对端登录的那些 pack。通过传输层的 `Internal` 得到那个会话。 |
| `resume(connection)` / `resume(null)` | 对端已确认身份时，在两端触发，每条连接一次。对日志来说，它是继续的许可。对接收方来说，它是报出自己位置的信号。`null`：发送方的日志已没了，位置已向前移动，重新同步。 |
| 发了一半的 pack | 保证送达的 pack（`Stream`/`File` 通道也是）从套接字切断它的那个字节继续。字节来自日志，数据源不会被再次读取。其他 pack 被丢弃。 |
| 收了一半的 pack | 保证送达的 pack 被保留，从它停下的字节继续。如果发送方的日志不持有那个字节，这个 pack 被丢弃，并报告给你的错误处理器。其他 pack 被丢弃。 |
| `Resumable<HOST, PACKS>` | `HOST` 在该 Connection 上发送的 `PACKS` 只送达一次、按顺序送达。只在 Connection 体内。每个 Connection 每个主机一个。`resumable_megabytes` 设置日志的最大大小（默认 100，最小 1，最大 2048）。Connection 必须带 `[Resumable(seconds)]` ≥ 1。 |
| 保证送达的发送 | 如果在发送一侧的连接确认身份之前发送保证送达的 pack，它在日志中等待。只有在接收方在其 `resume` 中报出位置之后，保证送达的 pack 才离开发送方，第一次连接上也是如此。到达日志上限时，发送队列对所有 pack 都停止。 |
| `identify` / `reclaim` | 对于来自对端的令牌，使用 `reclaim(token, id)`，带上登录已证明的身份。单参数形式用于服务器自己保存的令牌。 |
| `[UDP(seconds)]` | 在 Connection 上：UDP 承载它。两个主机的每个 pack 都得到保证，每个发送主机一个 100 MB 日志。内部没有 `Resumable<>`。TypeScript 中没有（Dart 中只在 `dart:io` 上有）。不与 TCP 连接列在同一个 `Multiplex<>` 中。 |
| `[UDP<EXCLUDE_PACKS_SET>(seconds)]` | 与 `[UDP(seconds)]` 相同，但集合中的 pack 不受保护地传输：不记日志，不重放。 |
| 过期 | Actor 收到关闭事件（`REMOTE_CLOSE_ABRUPTLY`）。日志被删除。之后到来的对端开始一个新会话。 |
| 代价 | 已挂起会话保留其槽位、对象和日志，直到对端回来或时间耗尽。一个保证送达的 pack 每次发送都需要日志中的一份副本，接收方每 64 KiB 发送一个 `Confirm_`。 |
| 替代方案 | 把会话状态描述为 pack。用生成的序列化存储它们（文件、数据库）。对端回来时，用它们重建会话。只挂起你无法重建的东西。 |

---

<a id="streams"></a>
## 流

*模型：项目 → 主机 → 连接 → Actor → 状态 → 分支 → **pack → 字段 → 线路字节**。运行时：你的数据源 → **套接字缓冲区** → 线路 →
**套接字缓冲区** → 你的数据汇*

流是一个字段值或一个完整的 pack，它的字节在数据源产生它们的同时穿过连接。发送方不会先
收齐所有字节再发送。

本章介绍：

- 两个原始字节通道 `Stream` 和 `File`，它们的成帧和大小上限，
- 具名通道 pack，
- 如何选择 `Binary`、`File` 或 `Stream`，
- 如何流式传输类型化 pack。

要压缩或加密流，见[变换链](#transform-chains)。要决定中间层保留流的哪一部分，
见 [Trim](#trims)。

> [!NOTE]
> 在描述中，“Stream”这个词指三种不同的东西。本章中它是**字段类型** `Stream`
> （以及继承它的 pack）。trim 特性 `[Stream<To, From>]` 与它无关。[Trim](#trims) 介绍
> 那个特性。
>
> 本章还用到两个术语：
>
> - **原始通道**是用裸类型 `Stream` 或 `File` 声明的字段。
> - **具名通道 pack** 是继承 `Stream` 或 `File` 的类。
>
> 单独的“通道”一词指两者之一。

<a id="what-streaming-adds-to-the-pull-based-core"></a>
### 流式传输为拉取式核心增添了什么

AdHoc 运行时是拉取式的（见 [AdHoc 如何工作](#how-adhoc-works)）：

- 只有当套接字缓冲区有空闲空间时，发送器才向生成的代码要字节。
- 字节到达时，接收器把它们交给生成的代码。

运行时在发送 pack 之前，从不把它写进字节数组。它也从不把收到的 pack 收集进字节数组。连接的
每个方向都持有一个可复用的套接字缓冲区和一小份解析器状态。负载的大小不改变这一点。一个携带
1 GB 数据的 `Stream` 字段与一个 64 字节的状态 pack 使用同样的缓冲区。

`Stream` 的分块成帧在这个核心之上增加了三个性质：

- **开始时不需要知道总大小。** `Stream` 在任何人知道它的长度之前就开始传输。
  发送方发出一个个块，并用一个终止符结束流。
- **仅凭成帧就能看出终点。** 中间层可以转发、存储或重放一个分块流，并且不解码其中任何
  一个字节。块长度告诉中间层流在哪里结束。[虚拟连接](#virtual-connections-and-relays)的生成中继
  使用这一性质。
- **流可以提前停止，也可以永不停止。** 数据源决定流何时结束。流可以在已知数量的字节之后结束，
  也可以在数据结束之前结束。没有天然总量的实时数据源可以在数小时之后才结束。

<a id="the-streaming-model-at-a-glance"></a>
### 流式传输模型一览

AdHoc 的每个流式传输特性都是同一个拉取式核心之上的一层。下面是这些层，从你的数据向下到
套接字：

![AdHoc 流式传输的层，自上而下。Pack 字段：生成器按主机、语言、pack 和字段把它们生成为具体或抽象形式。原始 Stream 和 File 通道，上限为 S (N)。变换链：包裹字段、pack 或连接的序列化字节的阶段。Trim：为某个端点在某一深度切断链。连接：Connects 上的链包裹一跳，虚拟连接携带完整对话穿过中继主机。最底部：每个方向一个可复用的套接字缓冲区。每层都标出介绍它的章节名称。](docs/img/dev-15-streaming-layers.zh-CN.svg)

- **Pack 字段。** 生成器把它们生成为具体对象（`+`）或抽象的事件驱动代码（`-`）。你按主机、
  语言、pack 和字段选择。见[主机、语言、生成的代码](#hosts-languages-generated-code)和
  下文的[流式传输类型化 pack](#streaming-typed-packs)。
- **`Stream` 和 `File` 字段。** 它们是你的数据源或数据汇与套接字缓冲区之间的原始字节通道。
  特性 `[S(N)]` 设定它们的上限。本章介绍它们。
- **变换链**（`[Zstd]`、`[ChaCha20]`、你自己的阶段）。链包裹字段、pack 或整个连接的
  序列化字节。见[变换链](#transform-chains)。
- **Trim**（`[ToStream<E>]`、`[FromStream<E>]`）。trim 为某个端点在某一深度切断链。于是，
  那一侧持有原始字节。见 [Trim](#trims)。
- **连接。** 物理 `Connects<>` 上的链包裹这一跳承载的一切。`VirtuallyConnects<>` 及其
  生成的中继携带完整对话穿过中继主机。中继主机从不解码它。见
  [连接](#connections)和[虚拟连接与中继](#virtual-connections-and-relays)。

按负载选择机制：

| 负载是…… | 使用 | 介绍于 |
|:--|:--|:--|
| 发送时长度已知的字节：一个数据库单元格、一个序列化值、一个令牌、磁盘上的 BLOB | 一个 `File` 字段或一个具名 `File` pack | [原始通道](#raw-conduits---stream-and-file) |
| 恰好 16 字节（UUID、MD5、IPv6 地址），或 1 到 8 个有含义的字节 | 一个由两个 `ulong` 半段组成的 pack；一个基元类型或 Value Pack | [按字节的形状选择](#binary-file-or-stream---choosing-by-the-shape-of-the-bytes) |
| 无界、实时或可中途截断的原始字节：编码器输出、一路采集 | 一个 `Stream` 字段或一个具名 `Stream` pack | [原始通道](#raw-conduits---stream-and-file) |
| 太大、接收一侧无法整体持有的类型化 pack | 该主机、语言、pack 或字段的抽象（`-`）实现 | [流式传输类型化 pack](#streaming-typed-packs) |
| 中间层必须不解析就存储、重放或转发的类型化 pack | 一个 `[ToStream<E>]` / `[FromStream<E>]` / `[Stream<To, From>]` trim | [Trim](#trims) |
| 中间层原样存储或提供的大段文本：日志、文档 | 加在 `string` 字段上的同一种 trim（切点链路上为 UTF-8） | [Trim](#trims) |
| 以上任何一种，压缩和/或加密 | 一条变换链：`[Zstd]`、`[ChaCha20]`、自定义阶段 | [变换链](#transform-chains) |
| 一个连接承载的一切，压缩和/或加密 | 同一条链，声明在连接上 | [变换链](#transform-chains) |
| 穿过一个或多个中继主机的完整对话 | `VirtuallyConnects<L, R, PATH>` 和生成的中继 | [虚拟连接与中继](#virtual-connections-and-relays) |

这些层可以一起使用：

- 一个 `Stream` 字段可以携带一条链。
- 一个 trim 可以为某个端点切断一条链。
- 一条物理连接可以在整条链路上携带一条链。
- 隧道也是一条分块流，它端到端地携带各条链。

<a id="raw-conduits---stream-and-file"></a>
### 原始通道--`Stream` 与 `File`

原始通道是用 `org.unirail.Meta` 中的类型 `Stream` 或 `File` 声明的字段。当字节不
来自 pack 时，使用原始通道。例如：文件句柄、数据库 BLOB、编码器的输出、另一个套接字。

生成的代码从不持有这个值：

- 发送时，运行时从你的数据源直接读进套接字缓冲区。
- 接收时，运行时从套接字缓冲区直接写进你的数据汇。

在两侧，字节都不会进入一个与其全长相等的数组。

```csharp
class Capture {
    public ulong sequence;
    [S(200_000)] Stream feed;       // 分块：发送方可以随时结束该流
}

class Attachment {
    public ulong sequence;
    [D(+100)] string name;
    [S(300_000)] File content;      // 一个长度前缀：字节从一个文件直接送入套接字
}
```

两个字段都需要大小上限 `[S(N)]`，[下文](#the-size-cap-of-a-conduit---sn)一节介绍它。不同的是
成帧：接收方如何找到字节在哪里结束。

<a id="stream-framing---chunked-and-interruptible"></a>
#### `Stream` 成帧--分块、可中途截断

`Stream` 在线上是一串块。每个块前面有一个两字节小端长度。长度为零表示
流结束：

```
[len][data] [len][data] … [len][data] [0x0000]
```

两字节长度能容纳 65 536 个值。其中两个值不是长度：

| 长度值 | 含义 |
|:--|:--|
| `0x0001` - `0xFFFE` | 后跟一个该长度的块；一个块最多携带 `0xFFFE` = 65 534 字节 |
| `0x0000` | 流正常结束 |
| `0xFFFF`（`ABORT`） | 流**作废**结束：接收方丢弃它在最后一个完整 pack 之后收到的内容，流也不会再有字节到来 |

发送器每趟处理套接字缓冲区时，最多写一个块。这个块的大小是缓冲区中的空闲空间。所以，
一个块通常大约和套接字缓冲区一样长。`0xFFFE` 是格式的上限，不是通常的大小。块从不
为空，因为长度零是终止符。成帧的代价是每块两字节，外加终止符的两字节。

`Stream` 是**可中途截断的**。只要它的数据源说结束了，它就结束，无论已经发了多少字节。接收方
看到一次正常的流结束，并保留发送方发出的所有字节。

`ABORT` 是另一回事。有两方会写入它（见[虚拟连接与中继](#virtual-connections-and-relays)）：

- 中继：当它所转发的 pack 的数据源在该 pack 结束之前消失时，
- 隧道端点：用来结束它的隧道。

如果 pack 中的字段流以 `ABORT` 结束，这个 pack 就不完整。接收方把它报告为损坏的 pack。

<a id="file-framing---one-length-up-front"></a>
#### `File` 成帧--开头一个长度

`File` 在线上是一个以 varint 编码的总长度。随后恰好是那么多个字节：

```
[varint total][data …]
```

- 前缀的宽度取决于发送方**实际**发送的总长度，而不是 `[S(N)]` 上限。例如，
  上限为 1 GB 的一个 100 字节文件只有一个字节的前缀。
- 数据源必须在第一个字节发出之前知道自己的长度。在 C# 中，运行时从可定位的
  `System.IO.Stream`（其 `Length`）取得长度。在 Java 中，生成的方法返回一个 `SeekableByteChannel`（其
  `size()`）。在下面两种情况下，发送会在任何字节发出之前就在发送一侧失败：
  - 数据源的长度未知（无法定位的流），
  - 数据源超过上限。
- 前缀到达时，接收方先对照自己的上限检查总长度，然后才读取负载字节。之后它恰好读取
  那么多个字节。总长度为 0 是允许的：一个 `0x00` 字节，没有主体。转发 `File` 而不解码它的
  一方，必须读取前缀才能找到 `File` 在哪里结束。
- `File` **不可**中途截断。长度上线之后，接收方等待恰好那么多个字节。因此，
  数据源必须恰好给出它声明的长度：不多也不少。

在 C# 中，对上面 `Attachment` 的 `content` 字段：

```csharp
// ✗ 不要：无法定位的数据源，它的长度未知，发送在任何字节发出之前就失败
protected override Stream _content_(AdHoc.Connection.Transmitter scope) => new GZipStream(File.OpenRead(src), CompressionMode.Decompress);

// ✓ 应该：可定位的数据源，它的 Length 就是发送的总长度
protected override Stream _content_(AdHoc.Connection.Transmitter scope) => File.OpenRead(src);
```

（这里 `Attachment` 是一个具体 pack。因此，它的通道方法是 `protected abstract`。见
[生成器为通道字段产出什么](#what-the-generator-produces-for-a-conduit-field)。）

如果只有到最后才知道长度，就把字段声明为 `Stream`。例如：解压器、编码器或
套接字的输出。

<a id="chunked-or-length-prefixed---comparing-the-framings"></a>
#### 分块还是长度前缀--比较两种成帧

![通道成帧的字节布局。Stream：两字节小端块长度，后接最多 65 534 字节数据。这一对重复出现，终止符 0x0000 结束流。另一种结尾 0xFFFF 把流标记为作废。File：一个 varint 总长度，后接恰好那么多个字节。trim 过的 pack 负载使用分块的 Stream 布局。trim 过的字符串使用 File 布局，字节为 UTF-8。](docs/img/dev-15-conduit-framing.zh-CN.svg)

| 负载 | 线路格式 | 总长度事先知道？ | 可中途截断？ |
|:--|:--|:--|:--|
| `Stream` | `[len₁][data₁] … [0x0000]` | 否 | 是 |
| `File` | `[varint total][data]` | 是，必须 | 否 |
| trim 过的 pack 负载 | 分块，同 `Stream` | 否 | 否 |
| trim 过的 `string` 负载 | `[varint total][UTF-8]`，同 `File` | 是 | 否 |

有了分块成帧，两端可以分段产生和使用字节，不需要约定总长度。任何一方（接收方、存储或
中继）仅凭成帧就能找到流的终点。代价是每块两字节。

当总长度容易得知时，`File` 的单个前缀更小。例如：磁盘上的文件、内存中的缓冲区。

[trim](#trims) 出于同样的原因使用分块成帧：它需要一个可见的边界。但 trim 穿过切点发送的是一个
完整的序列化值。因此，trim 过的负载不可中途截断。被截断的负载对于解码它的一方来说是一个
不完整的对象。

对于固定大小的内容，比如哈希和签名，使用 `Binary` 数组。它没有长度前缀（见
[Binary、File 或 Stream](#binary-file-or-stream---choosing-by-the-shape-of-the-bytes)）。

<a id="what-the-generator-produces-for-a-conduit-field"></a>
#### 生成器为通道字段产出什么

通道字段会改变其 pack 在生成代码中的形态：

- **在所有主机上，你都不能原样使用生成的 pack。** 对每一种
  [实现修饰符](#hosts-languages-generated-code)都是如此，因为只有你的代码能提供数据源和数据汇。
  - 你配置为具体的 pack，其余字段保持具体。这个 pack 变成一个抽象类（C#
    `abstract partial class`，Java `abstract class`），它的通道方法是 `protected abstract`。
  - 你配置为抽象的 pack 是一个接口（C# `partial interface`，Java `interface`），与所有抽象
    pack 一样。

  生成的 `demo` 展示你必须实现的方法。
- **对每个字段，pack 最多声明三个方法：**
  1. 一个返回数据源的方法。运行时发送该字段时从这个数据源读取。
  2. 一个返回数据汇的方法。运行时接收该字段时写入这个数据汇。
  3. 一个说明该字段是否有值要发送的方法。

  只发送该 pack 的主机得到第一个和第三个方法。只接收该 pack 的主机得到第二个方法。在 C# 中，
  数据源和数据汇是 `System.IO.Stream`。在 Java 中，`Stream` 字段返回 `ReadableByteChannel` 数据源
  和 `WritableByteChannel` 数据汇。在 Java 中，`File` 字段对两者都返回 `SeekableByteChannel`。
- **通道字段总是有一个存在位。** 当“是否有值”方法返回 `false` 时，发送器不发送该字段，
  接收方也从不请求数据汇。因此，通道字段上的 `?`（`Stream? feed;`）不改变任何东西。
- **通道不能放在集合中。** 它不能作为数组元素、`Map` 的键或值，或 `Set` 的元素。通道是
  整个字段的线路格式，有自己的成帧。把通道放进一个普通 pack，再在集合中使用那个 pack：

  ```csharp
  class Gallery { [D(100)] Frame[,] frames; }   // ✗ 通道作为数组元素

  class Shot    { Frame frame; }                // ✓ 一个带一个通道字段的普通 pack……
  class Gallery { [D(100)] Shot[,] shots; }     //   ……像任何 pack 一样被收集
  ```

<details>
<summary>示例：AdHocAgent 中的 FileEntry</summary>

下面是生成器为 AdHoc 协议的 `FileEntry` pack 生成的 C# 代码（有删节）。这个 pack 的 `bytes` 字段
是一个 `[S(0x5_000_000)] Stream`：

```csharp
public partial interface FileEntry : AdHoc.Connection.Receiver.BytesDst, AdHoc.Connection.Transmitter.BytesSrc
{
    public string? _path { get; set; }

    System.IO.Stream _bytes_(AdHoc.Connection.Receiver scope);    // 接收到的通道要写入的数据汇
    System.IO.Stream _bytes_(AdHoc.Connection.Transmitter scope); // 发送的通道要从中读取的数据源
    bool __bytes_hasValue(AdHoc.Connection.Transmitter scope);    // false：该字段不发送
    // ……生成的序列化与反序列化代码
}
```

下面是 AdHocAgent 中这个接口的实现。用这三个方法，AdHocAgent 在上传时把项目的每个文件从磁盘
流式发出，在下载时把它流式写到磁盘：

```csharp
class Entry(Files owner) : AdHocProtocol.FileEntry {
    public string? _path { get; set; }
    public string src = "";    // 仅发送：从中读取字节的文件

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
#### 运行时的通道--数据源、数据汇与流的结束

在 pack 中轮到该字段时，运行时请求数据源或数据汇。然后它按块搬运字节：

- `Read` 把字节从你的数据源搬到套接字缓冲区的空闲部分。
- `Write` 把字节从套接字缓冲区的已接收部分搬到你的数据汇。

数据源和数据汇的规则如下：

- **`Read` 和 `Write` 运行在连接的发送循环和接收循环上。** 对于 `System.IO.Stream` 数据源，C#
  运行时把返回 0 的 `Read` 视为流结束。返回一个能很快应答 `Read` 的数据源。
  等待数据的数据源在等待期间会让整个连接的发送循环停下。
- **当 `Stream` 通道结束时**，运行时关闭你返回的 `FileStream`。对所有其他数据源和数据汇，
  它只移除引用。要自己决定，就在返回流之前，立即在 scope 实参上调用
  `scope.OnStreamComplete(hook)`。钩子收到发送器或接收器，以及一个标志：
  - `true`：流以其终止符结束。
  - `false`：流在结束之前停止。这时你可以，例如，删除一个收了一部分的文件。

  不带实参的 `scope.OnStreamComplete()` 告诉运行时不要动这个流（例如，一个你继续使用的
  `FileStream`）。下面是上面 `Entry` 的数据汇。它不留下收了一部分的文件：

  ```csharp
  public Stream _bytes_(AdHoc.Connection.Receiver scope) {
      var dst  = owner.resolve(_path!);
      var file = new FileStream(dst, FileMode.Create, FileAccess.Write, FileShare.None);
      scope.OnStreamComplete((receiver, ended) => { file.Dispose(); if (!ended) File.Delete(dst); });   // 你的钩子：由你关闭它
      return file;
  }
  ```
- **`File` 通道**在其承诺的长度走完后关闭其数据源和数据汇。
- **如果连接在通道传输中断开**，结果取决于携带该通道的 pack：
  - 如果这个 pack 是保证送达的，接收一侧保留这个 pack 和它的数据汇。如果会话继续，这个 pack
    从套接字切断它的那个字节继续。发送方从日志重放它，日志按字节最初发出时的样子保存它们。
    运行时不会再向你的数据源要这些字节。
  - 如果这个 pack 不是保证送达的，它随套接字一起丢失。接收一侧丢弃它已收到的部分。

  见[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)。

<a id="pausing-an-endless-stream-for-urgent-packs"></a>
#### 为紧急 pack 暂停无尽的流

连接的发送器**一次写一个 pack**。携带 `Stream` 的 pack 开始之后，队列中排在它后面的所有 pack
都要等到那条流结束。因此，无尽的数据流（视频、音频、采集）不能是一个无尽的 pack。把它作为
一串 `Stream` pack，即**段**，来发送。`Stream` 在数据源说结束时就结束，下面的步骤利用这一性质：

1. 把数据流做成一个具名 `Stream` pack，并反复发送它。`[S(N)]` 是一个段的上限。整个数据流没有
   终点。
2. 当你的代码有紧急 pack 时，用 `send` 把它放进队列。然后让当前段结束：让段数据源的下一个 `Read`
   返回 0。运行时写入两字节的终止符。接收方保留该段的所有字节。
3. 发送器取队列中的下一个 pack：紧急 pack。在数据源结束该段之后，它在大约一个套接字缓冲区的
   字节之内发出。
4. 下一个段继续这个数据流。

```csharp
/// <see cref="InCS"/>
struct Drone : Host
{
    [S(64_000_000)] public class VideoSegment : Stream { }  // 无尽数据流的一段，最多 64 MB

    public class Alert                                       // 紧急：在两个段之间发出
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

下面是 `VideoSegment` 返回的数据源，用 C# 写。这是一个草图，`encoder` 是你的对象：

```csharp
class SegmentSource : System.IO.Stream
{
    public volatile bool urgent;   // 你的代码在把一个 Alert 排队之后立即设置它

    public override int Read(byte[] buffer, int offset, int count)
    {
        if (urgent || !encoder.HasData) return 0;      // 0 结束这个段：Alert 接着发出，新的段继续
        return encoder.ReadFrames(buffer, offset, count); // 只取已准备好的，绝不在这里等待
    }
    // ……System.IO.Stream 的其他成员
}
```

- **另一个方向从不等待。** 接收循环和发送循环是分开的。因此，操作员发给无人机的 `Land`
  不会在队列中排在无人机的视频后面。只有与段同方向的 pack 才等它结束。
- **在接收方能继续的地方结束段。** 你不能暂停一个段，再把它作为同一个 pack 继续。段结束，
  数据流在下一个段中继续。在你的解码器能重新开始的边界处切，比如一帧或一组帧。或者
  总是在这样的边界处结束段。这样，紧急 pack 最多只等一个段。
- **不要让 `Read` 等编码器。** 等待数据的数据源会让整个连接的发送循环停下。
  如果编码器没有准备好的数据，就结束这个段。编码器有数据时，再发送下一个段。
- **不要把数据流放进日志。** 发送方把每个保证送达的 pack 复制进它的日志。让警报和命令
  保证送达（见[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)）。不要让段保证送达。

<a id="the-size-cap-of-a-conduit---sn"></a>
### 通道的大小上限--`[S(N)]`

`[S(N)]` 声明接收一侧接受的最大通道，单位字节。每个通道都必须有它，因为通道携带
生成的代码无法检查的字节。上限保护端点或中间层，防止对端发送超出约定数量的字节。
在 `Meta.cs` 中它是 `SAttribute(long maxLength)`。你可以把它用于字段，或用于继承
`Stream` 或 `File` 的类。

```csharp
[S(100_000)] File raw;                 // 裸 File 字段：必须有 [S]
[S(100_000), ChaCha20] Stream secret;  // 叠在上面的链不能替代上限
```

在运行时，两侧都应用上限：

- **运行时接收 `Stream` 时**，它计数写入你数据汇的字节。如果计数即将超过 `N`，
  接收失败。
- **运行时接收 `File` 时**，它在长度前缀到达时检查声明的总长度。如果总长度超过 `N`，
  接收在运行时读取任何负载字节之前就失败。
- **运行时发送时**，在下面两种情况下发送在发送方失败：
  - `Stream` 数据源给出超过 `N` 字节，
  - `File` 数据源的长度超过 `N`。

失败是一个异常：C# 中是 `InvalidOperationException`，Java 中是 `RuntimeException`，TypeScript 中是 `Error`。例如：
“Stream would exceed max size of 100000 bytes.”

| 规则 | 细节 |
|:--|:--|
| 每个裸 `Stream` / `File` 字段上都必须有 | 直接标注、通过携带它的 [TYPEDEF](#fields-and-types)，或用具名通道 pack 作为字段类型，pack 自带上限 |
| 每个具名通道 pack 上都必须有 | `[S(N)] class Frame : Stream { }` |
| 一个实参，一个整数常量 | 编译期常量表达式；命名常量也行（见[常量与枚举](#constants-and-enums)） |
| `N` 必须大于 8 | 能装进 8 字节的负载不大于一个 64 位基元类型：用基元类型或 `Binary` 数组 |
| 绝不加在以具名通道 pack 为类型的字段上 | pack 已经声明了上限；agent 报告重复，并指出 pack 的上限 |
| 绝不加在非通道字段上 | 不加在基元类型、pack 类型或 `string` 字段上，包括被 trim 变成定向的字段：trim 过的字段包裹的是有界负载（一个 pack，或由 `[D(+N)]` 限定上限的字符串），这个负载本身就是它的限制 |
| trim 不能把它从通道上解除 | 携带 trim 的裸 `Stream` 字段仍是原始通道，仍需要 `[S(N)]` |
| 与变换阶段无关 | 上限数的是通道自身的字节；叠在其上的阶段对此毫无影响 |

下面的示例展示字段上的规则。`Thumb` 是[具名通道 pack](#named-conduit-packs) 中的具名 `File` pack：

```csharp
Stream feed;                   // ✗ 没有上限
[S(8)] Stream tiny;            // ✗ N 必须大于 8：用 ulong，或 [D(8)] Binary[]
[S(64_000)] Thumb cover;       // ✗ Thumb 已经带有 [S(64_000)]
[S(1_000)] string note;        // ✗ 不是通道：string 用 [D(+1000)] 限定上限

[S(200_000)] Stream feed;      // ✓
Thumb cover;                   // ✓ 上限来自 Thumb
```

下面的示例通过 `TYPEDEF` 设定上限：

```csharp
class Feed { [S(1_000_000)] Stream TYPEDEF; }   // 别名携带着上限

class Probe {
    Feed raw;                                   // 一个上限为 1 000 000 字节的裸 Stream
}
```

`TYPEDEF` 携带上限，但不携带变换链。见[字段与类型](#fields-and-types)。

<a id="named-conduit-packs"></a>
### 具名通道 pack

继承 `Stream` 或 `File` 的类是**具名通道 pack**。它是一种可复用的成帧类型。它在一个名字之下
携带它的上限，以及你可以加上的一条变换链。

```csharp
[S(150_000)]       class Frame     : Stream { }   // 分块、可中途截断，至多 150 000 字节
[S(150_000), Zstd] class FrameZstd : Stream { }   // 同上，但带压缩
[S(64_000)]        class Thumb     : File   { }   // 一个长度前缀，至多 64 000 字节

[S(100_000_000)]
class NamedStream : Stream {
    public const string ContentType = "application/octet-stream";   // 生成 pack 的元数据，从不上线
    public const int    ChunkHintKB = 64;
}

class Album {
    public ulong sequence;
    Thumb     cover;     // 一个上限为 64 000 字节的 File 通道
    Frame     preview;   // 一个上限为 150 000 字节的 Stream 通道
    FrameZstd packed;    // 同上，但带 pack 的 [Zstd] 链
}
```

- **`[S(N)]` 是必须的。** 它恰好有一个实参：一个大于 8 的整数常量。这与字段上的规则相同。
- **类体没有实例字段。** 常量和静态字段是允许的。它们成为生成 pack 的常量
  （`NamedStream.ContentType`），从不作为负载上线。实例字段是错误，因为它永远到不了
  线上。
- **继承 `Stream` 或 `File`，不能两者都继承。** 它们描述的线路格式互不兼容。
- **具名 `File` pack 不带变换链，也不带 trim。** 见
  [组合通道 pack 的链与字段的链](#composing-a-conduit-packs-chain-with-the-fields)。
- **当你在分支中指名它时，它是一个你可以发送的 pack。** 它和所有 pack 一样有线路 ID。
  发送器单独发送它，顺序如下：
  1. 线路 ID，
  2. 绑定到它的头部（见[用 pack 构建 pack](#building-packs-from-packs)），
  3. 成帧和字节。

<a id="a-named-conduit-pack-as-a-field-type"></a>
#### 具名通道 pack 作为字段类型

AdHocAgent 解析以具名通道 pack 为类型的字段，方式**与裸形式完全相同**。下面两个字段是相同的：

```csharp
[S(1_110_000)] class Report : File { }

class Shipment {
    Report report;                  // 解析为：[S(1_110_000)] File report;
}
```

作为通道 pack 别名的 `TYPEDEF` 也以同样方式工作。该 pack 只给出它的成帧种类、它的上限，以及
（对 `Stream` pack 而言）它的链：

| 在这样的字段上                            | 结果                                                                                                                                                                                                              |
|:------------------------------------------|:------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 生成的元数据中的字段类型                  | `Stream` 或 `File`（`t_stream` / `t_file`），而不是该 pack：该字段不是对子 pack 的引用                                                                                                                              |
| 字段的最大长度                            | pack 的 `[S(N)]` 上限，单位为字节                                                                                                                                                                                 |
| 线路字节                                  | 只有成帧和字节：没有线路 ID，也没有绑定到该 pack 的头部。头部只随独立发送的 pack 一起发送，不随字段发送                                                                                                           |
| 变换链与 trim                             | 继承自 `Stream` pack，并与字段自己声明的内容组合。见[组合通道 pack 的链与字段的链](#composing-a-conduit-packs-chain-with-the-fields)和 [Trim](#trims)；`File` pack 没有任何可下传的东西                              |
| 字段上的 `[S(N)]`                         | 拒绝：上限属于 pack                                                                                                                                                                                               |
| 作为数组、`Map` 或 `Set` 的元素           | 拒绝，正如裸 `Stream` / `File` 不能被收集一样；把通道包进一个普通 pack，再收集那个 pack                                                                                                                            |
| `Report? report;`                         | `?` 被忽略，与裸 `File?` / `Stream?` 相同                                                                                                                                                                         |

假设你**只**把具名通道 pack 用作字段类型，并且没有在分支中指名它。那么没有任何东西把这个 pack
当作子 pack 引用，生成的代码中也不包含它。这与它所替代的裸类型相同。要把这个 pack 也连同线路 ID
和头部独立发送，就在分支中指名它。

<a id="binary-file-or-stream---choosing-by-the-shape-of-the-bytes"></a>
### Binary、File 还是 Stream--按字节的形状选择

内存中的 `ByteBuffer`、数据库中的一行、磁盘上的一个文件，都是信道可以读取的数据源。字节存放
在哪里并不决定类型。决定类型的是字节的形状和它们的代码路径：

- `Binary` 数组（见[字段与类型](#fields-and-types)）用于**长度是格式一部分**的字节。例如：
  哈希、签名、固定大小的标签。
- 长度是值的属性的字节，无论存放在哪里，都放进 `File` 或 `Stream` 通道。例如：BLOB、
  序列化的对象、令牌、数据库行的一个单元格。

| 字节是……                                                                                        | 声明                                                     | 原因                                                                                         |
|:------------------------------------------------------------------------------------------------|:---------------------------------------------------------|:---------------------------------------------------------------------------------------------|
| 1 到 8 字节且有含义：端口、计数器、小 id、带端口的 IPv4 地址                                     | 基元类型，或 [Value Pack](#how-values-become-bytes)     | 一个基元类型：没有数组、没有循环、没有对象                                                   |
| 恰好 16 字节：UUID、MD5 摘要、IPv6 地址                                                          | 由两个 `ulong` 半段组成的 pack                           | 线上 16 字节，两侧各两次 64 位读取                                                           |
| 作为格式一部分的固定长度：32 字节哈希、4 字节标签                                                | `[D(N)] Binary[]`                                        | 没有长度前缀：值就是数组                                                                     |
| 发送字段时已知的可变长度：单元格、序列化的值、令牌、BLOB                                          | `[S(N)] File`                                            | 一个 varint 长度，然后字节在套接字缓冲区和你的信道之间按块移动                                |
| 直到结束才知道长度，或可能被中途截断的传输：编码器输出、一路采集                                  | `[S(N)] Stream`                                          | 分块且可中途截断                                                                             |
| 必须充当 `Map` 键、`Set` 元素或数组元素的字节                                                   | `Binary[]` 或 `Binary[,,]`                               | 通道不能被收集；让这样的键保持短小                                                           |

如果描述没有为序列化对象的类型建模，就把对象放进 `[S(N)] File`。如果你知道可能类型的集合，一个由可选备选项组成的 pack 能更好地描述这个对象（见[字段与类型](#fields-and-types)）。

**两条代码路径的代价。** `Binary` 数组是一个**值**。接收一侧整体持有它，并为它分配一个数组。它的字节不是逐个移动的：

- 具体 pack 把套接字缓冲区中的每一段一次整块复制。
- 抽象 pack 以缓冲区的一个窗口接过那一段（见[字段与类型](#fields-and-types)）。

通道是一条**信道**。字节在套接字缓冲区与你的实现中的一个对象之间移动，例如 `ByteBuffer`、文件或数据库页。值从不被整体持有。一个很长的 `Binary[,,]` 几乎总是换了一种形式的 `File`。

```csharp
[D(1_000_000)] Binary[,] photo;   // ✗ 把 BLOB 当作值：接收方为整张照片分配一个数组
[S(1_000_000)] File photo;        // ✓ 字节在套接字缓冲区和你的信道之间按块移动
[D(32)] Binary[] sha256;          // ✓ 作为格式一部分的固定长度：没有前缀，没有信道
```

在选择通道之前，考虑它的两个结果：

- 在所有主机上，这个 pack 都需要你的代码提供数据源和数据汇。生成器把这个 pack 生成为抽象类或接口。
- 这个字段不能放进集合。

这两个结果是从不把字节放进数组的代价。固定大小的 `Binary[]` 没有这两种代价。

<a id="worked-example---delivering-an-archive-of-any-size"></a>
### 完整示例--交付任意大小的归档

AdHoc 协议把项目的文件作为任意大小的归档交付。这些文件是 AdHocAgent 上传的描述源码和它接收的
生成的代码。归档是一个条目列表 pack。每个条目是一个路径和一条通道：

```csharp
/// 文件归档的线上格式，以及定义它的唯一位置。
[Zstd]
public class SrcZip : StreamFlowAttribute { }

public class FileEntry {
    [D(+4096)] string path;              // 归档内部以 '/' 分隔的路径
    [S(0x5_000_000)] Stream bytes;       // 原始文件内容，最大 80 MiB，在磁盘和套接字之间管道传输

    public class List {
        [D(0xFFFF)] FileEntry[,] files;  // 最多 65 535 个条目
    }
}
```

携带归档的 pack 在自己的字段上命名这条链：

```csharp
public class Result {
    string task;
    [SrcZip] FileEntry.List result;      // 生成的代码，在线上压缩，两端带类型
}
```

一个携带数千个文件的 `Result` 流经一个套接字缓冲区：

- 当套接字缓冲区有空闲空间时，运行时从磁盘按块读出每个条目的字节。
- `SrcZip` 链（`[Zstd]`，见[变换链](#transform-chains)）通过自己固定大小的暂存缓冲区立即压缩这些字节。
- 归档大小的缓冲区从不存在：服务器上没有，AdHocAgent 中没有，两者之间也没有。

AdHocAgent 把 `FileEntry.List` 和 `FileEntry` 实现为抽象形式。一个重新就绪的 `FileEntry` 实例服务所有
条目，因为运行时严格地一个接一个写入和读取条目。当列表把一个收到的条目交给代码时，这个条目
已经流式写到了磁盘。

链放在字段上，而不是 `List` 上。原因是：有多个 pack 携带这个列表，每个 pack 走自己的链路，而每条
链路需要不同的东西。例如，上传链路还会切断这条链，于是服务器保持归档的压缩状态（见 [Trim](#trims)）。

如果一条链适合所有用途，就把它写在列表 pack 上（`[Zstd] public class List { … }`）。这样，列表无论
发往哪里都会被压缩。如果你在发送每个文件之前知道它的长度，`[S(N)] File content;` 通道可以完成
同样的工作。它对每个文件使用一个长度前缀，而不是分块。

<a id="streaming-typed-packs"></a>
### 流式传输类型化 pack

原始通道移动字节，对它们一无所知。当载荷**就是**一个类型化 pack 时，有两种独立机制让它流式传输：

- 一种面向无法持有整个对象的接收方，
- 一种面向无法知道 pack 类型的中间层。

这两种机制是：

- **抽象（`-`）实现。** 生成器可以把任何 pack（或任何单个字段）的接收侧生成为事件驱动：
  - 每个值从线上到来时，解析器为这个值调用你的代码。
  - 套接字缓冲区有空闲空间时，序列化器向你的代码索要每个值。
  - 完整对象从不被分配。

  你在主机的文档注释中按主机、语言、pack 和字段做出这个选择。见[主机、语言、生成的代码](#hosts-languages-generated-code)。那一节还展示如何让具体 pack 的单个字段变为抽象。
- **trim。** 存储或消息代理把类型化载荷作为不透明字节保存，不解析它。见 [Trim](#trims)。

AdHoc 自己使用第一种机制。代码生成服务器接收每个用户的 `Project` 描述 pack。这个 pack 持有多达 65 535 个 pack 和字段的数组。服务器通过一些 pack 接收它，生成器为服务器的 Java 代码把这些 pack 生成为抽象形式。示例有删节：真实列表点名了七个具体 pack。

```csharp
/**
<see cref = 'InJAVA'/> `Server` 主机的以下 pack 以 JAVA 完整实现并生成。
<see cref = 'Result'/>
<see cref = 'Progress'/>
<see cref = 'InJAVA'/>-- 其余 pack 在 JAVA 中生成为抽象形式（不带实现）。
*/
struct Server : Host { /* packs */ }
```

于是，服务器解析任意大小的项目，并且不在内存中构建它。如果载荷没有结构，`Stream` 字段比抽象字段更简单。它交给你的代码的是字节，而不是一串值。

<a id="streaming-rules-at-a-glance"></a>
### 流式传输规则一览

| 规则                      | 细节                                                                                                                                                                                                                                                                                                          |
|:--------------------------|:--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `[S(N)]`                  | 裸 `Stream` / `File` 字段（直接、经 `TYPEDEF`、或经具名通道 pack）和具名通道 pack 上必填；`N > 8`；绝不出现在以具名通道 pack 为类型的字段上，也不出现在任何非通道字段上（基元类型、pack 类型或 `string`，无论是否 trim）；与链无关。在接收侧和发送侧都强制执行。                                                       |
| 分块成帧                  | 每块一个两字节小端长度，1 到 65 534 字节载荷；`0x0000` 结束流；`0xFFFF`（`ABORT`）以作废方式结束它。                                                                                                                                                                                                            |
| `File` 成帧               | 一个 varint 总长度前缀，其宽度跟随实际总长；数据源必须事先知道它的长度；接收方在读取载荷前对照 `[S(N)]` 检查总长。                                                                                                                                                                                              |
| 可中途截断                | `Stream`：是。`File`：否。被 trim 的载荷：否，因为被截断的载荷是一个不完整的对象。                                                                                                                                                                                                                            |
| 具名通道 pack             | 没有实例字段（常量和静态字段是 pack 元数据）；继承 `Stream` 或 `File`，不能两者都继承；作为字段类型时，解析方式与裸 `[S(N)] Stream` / `File` 完全相同（没有线路 ID，绑定的头部被剥离，没有自己的 `[S(N)]`，不可被收集）；`Stream` pack 的链和 trim 被继承并与字段自己的组合，pack 的条目更靠近线路。                        |
| 生成的代码                | 通道字段让它的 pack 在每台主机上无法按生成态使用（抽象类，或在 pack 本来就抽象时为接口）；你的代码提供数据源、数据汇和“有值”的回答；该字段始终有存在位，所以 `?` 被忽略。                                                                                                                                          |
| 连接丢失或断开            | 会话继续时，保证送达的 pack 从套接字切断它的那个字节继续，从日志重放。运行时不会再次读取数据源。传输途中的任何其他 pack 都会丢失，接收侧丢弃它的那部分。                                                                                                                                                                        |
| 链与 trim                 | 见[变换链](#transform-chains)和 [Trim](#trims)的汇总表。                                                                                                                                                                                                                                                   |

---

<a id="transform-chains"></a>
## 变换链

*模型：项目 → 主机 → **连接** → Actor → 状态 → 分支 → **pack → 字段** → 线路字节。运行时：序列化的字节 → **阶段** → 分块成帧 → 套接字缓冲区*

变换链让一个字段、一个 pack 或整个连接的序列化字节，按顺序通过一串字节到字节的**阶段**。阶段是
压缩、加密或你定义的变换。字节在到达线路之前通过这些阶段。字节到达之后，再通过逆阶段。

链以特性的形式书写，而且**目标保留自己的类型**。链包裹序列化的字节（*叶子*），并不替换它们。
所有携带阶段的数据都以分块流的成帧方式上线（见[流](#streams)）。

本章介绍：

- 阶段及其顺序，
- 链可以放在哪里，
- 通道 pack 的链如何与字段的链组合，
- AdHocAgent 检查的规则，
- 阶段参数，
- flow，
- 内置阶段及各自的保证，
- 加密密钥，
- 自定义阶段，
- 连接上的链。

要为某个端点切断链，让存储原样保留字节，见 [Trim](#trims)。

<a id="stages-and-dataflow-order"></a>
### 阶段与数据流顺序

**阶段**是链的一个元素：派生自 `StreamStageAttribute` 的特性类。AdHoc 有四个内置阶段：

- `[Zstd]`：压缩。
- `[ChaCha20]` 和 `[Envelope]`：用事先约定的密钥加密。
- `[Noise]`：用两端通过握手商定的密钥加密。它只用于连接。

你也可以[声明自己的](#custom-transform-stages)阶段。你可以把阶段应用于字段、pack 或连接。

**按数据流顺序书写阶段：左边是叶子，右边是线路。**

```csharp
[Zstd, ChaCha20] Order secured;   // 叶子 → Zstd → ChaCha20 → 线路：先压缩，再加密
```

字节发出时，最左的阶段接过序列化的字节。最右的阶段把它的输出交给分块成帧。字节到来时，运行时按相反方向遍历列表：最右阶段的逆变换先运行。阶段在发送一侧运行。逆阶段在接收一侧运行。于是，两侧持有同一个 `Order`。

正确的顺序是先压缩、再加密，因为压缩不能让密文变小。把加密算法放在压缩器的**右边**。

```csharp
[Zstd, ChaCha20] Order secured;   // ✓ 先压缩，再加密
[ChaCha20, Zstd] Order secured;   // ✗ 错误 "encrypts before it compresses"：Zstd 会拿到密文，毫无收益
```

![写为 Zstd、ChaCha20 的变换链的数据流。在发送侧，序列化的 pack（叶子）从左到右流动。它先经过 Zstd 压缩器，再经过 ChaCha20 加密算法。然后它经过带长度前缀的块组成的分块成帧和 0x0000 终止符，进入线路。在接收侧，同一列表从右到左：解帧、ChaCha20 解密、Zstd 解压，回到类型化 pack。第三行展示一个以具名 Stream pack 为类型的字段。字段的阶段更靠近叶子。从 pack 继承的阶段更靠近线路。](docs/img/dev-16-chain-dataflow.zh-CN.svg)

下面这些声明在每种目标上各放了一条链：

```csharp
[Zstd]                                       // 一个 pack：每次传输都被压缩
class Archive {
    public ulong         sequence;
    [D(+200_000)] string text;
    [D(65_536)]   byte[] data;
}

class Vault {
    public ulong sequence;
    [Zstd(6), ChaCha20] Order  secured;      // 以 pack 为类型的字段：以 6 级压缩，再加密
    [Zstd, D(+100_000)] string notes;        // 单个字符串：它的字节就是叶子
    [S(500_000), Zstd]  Stream packed_feed;  // 裸 Stream：通道的字节就是叶子
}

[Zstd(6)]                                    // 一个连接：A 和 B 交换的一切
interface AtoB : Connects<A, B> { /* actors and states */ }
```

AdHoc 协议压缩它交付的文件。它把链写一次，作为一个
[flow](#flows---a-chain-declared-once)，并把这个 flow 应用到每个携带归档的字段上：

```csharp
[Zstd]
public class SrcZip : StreamFlowAttribute { }

public class Result {
    string task;
    [SrcZip] FileEntry.List result;          // 两端仍是 FileEntry.List
}
```

<a id="what-the-generator-produces-for-a-chain"></a>
#### 生成器为链生成什么

你的代码看不到链。字段保留自己的类型：`Result.result` 是一个 `FileEntry.List?` 属性。你像对待其他所有字段一样设置和读取它。阶段在每个连接生成的 `Transmitter` 和 `Receiver` 中运行。生成的代码把设计期参数作为固定值包含在内。那里唯一的设置是链池的大小。它有两个注入点：一个在 `Transmitter` 中，一个在 `Receiver` 中。默认情况下，每个池最多保留 2⁵ = 32 条备用链。

下面是链的内存开销。用它来计算主机的资源：

- 链一次性分配它的阶段。运行时为每个流让链重新就绪。不会为每个 pack 分配任何东西。
- 相邻的内置阶段作为一组运行：
  - Java、C#、Rust、C、C++、Python、Swift 和 `dart:io` 上的 Dart 在原生库 `adhoc-crypto` 中运行这一组。它们每个方向对每个缓冲区调用一次。它们没有自己的 zstd。
  - TypeScript、Go 和浏览器中的 Dart 用它们自己的阶段组成同样的一组。

  线上的字节是相同的。
- 含 `Zstd` 或 `Envelope` 的一组把明文保存在原生库的暂存缓冲区中，并持有一个 zstd 编解码上下文。Zstd 每次暂存最多 128 KiB。Envelope 暂存整个 pack，因为它只整体密封和打开 pack。单独的 `ChaCha20` 就地加密，不做复制。在 TypeScript 和 Go 中，每个阶段最多缓冲 64 KiB。
- 连接的发送器和接收器在首次需要时从池中取链。它们一直保留这些链，直到关闭。因此，已挂起的会话不为它的接收器保留链：会话挂起时接收器关闭。发送器也以同样方式关闭，但保留日志的一侧不会关闭。那一侧保留发送器及其链，保持丢失那一刻的状态（见[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)）。

<a id="where-a-chain-may-sit"></a>
### 链可以放在哪里

| 目标                                                                                    | 可以有链？ |
|:----------------------------------------------------------------------------------------|:--------------------------------------------------------------------------------------------------------------------------------------------------|
| 普通 pack                                                                               | 可以：每次传输都被压缩和/或加密，无论独立发送还是作为字段的值                                                                                       |
| 具名 `Stream` pack                                                                      | 可以：以它为类型的字段继承这条链，并与自己的链[组合](#composing-a-conduit-packs-chain-with-the-fields)                                              |
| 以普通 pack 为类型的字段                                                                | 可以                                                                                                                                              |
| 裸 `Stream` 字段，或以具名 `Stream` pack 为类型的字段                                    | 可以；对具名 pack，字段的链与 pack 的链组合                                                                                                         |
| 单个 `string` 字段，普通的或 trim 过的                                                   | 可以：普通字符串自己的编码是叶子；被 trim 的字符串的 UTF-8 形式是切点链路上的叶子（见 [Trim](#trims)） |
| 任何连接，物理 `Connects<>` 或虚拟 `VirtuallyConnects<>`                                 | 可以。见[连接上的链](#chains-on-a-connection)                                                                                                     |
| pack 或连接的 `Modify<>` 修改器                                                         | 可以：它替换目标的链。见[复用描述](#reusing-descriptions)和[用于连接的 Modify<>](#modify-for-connections) |
| `File` 字段或 `File` pack，包括以具名 `File` pack 为类型的字段                           | **不可以**：既不能有阶段，也不能有 trim                                                                                                           |
| pack 或字符串的集合字段：数组、`Map`、`Set`                                              | 可以，阶段：整个集合作为**一个**流经过链，其中的元素没有自己的链（见下文）。不可以 trim                                                               |
| 集合内的 `string` 或 pack：元素、`Map` 键或值、`Set` 元素                                | 只能经由集合字段的链；元素没有自己的链                                                                                                            |
| 基元类型、枚举或 Value Pack 字段                                                        | **不可以**：值就地写入，所以没有供阶段使用的成帧，也没有供切点使用的边界                                                                            |
| 基元类型、枚举或 Value Pack 的集合                                                      | **不可以**：把集合放进一个 pack，把链放在那个 pack 上                                                                                              |
| `TYPEDEF`                                                                               | **被静默丢弃**：把链写在字段上、移到 flow 中，或使用具名 `Stream` pack（见[字段与类型](#fields-and-types)） |

如果你把链写在不允许的位置，构建会停止。消息给出原因和解决办法：

```
A stream transform chain (or a trim) on field '…' is allowed only on a pack-typed field, a bare Stream field,
a string field, or a collection of packs or strings – not on a File / primitive / value-pack field or a
collection of them. Group the data inside a pack and put the chain on the pack.
```

集合字段上的链把整个集合作为一个流来压缩或加密，而不是逐个元素处理。这带来两个好处：

- 压缩器能看到所有元素，并找出它们之间的重复。
- 线路上该字段只有一份成帧，而不是每个元素一份。

持有该字段的 pack 就是这个流的叶子。它从字段开始处把字段写入链，并以同样方式读回。因此，
不会为这个字段单独创建 pack。字段的限制仍是集合的限制：`[D(…)]` 限制的是元素，而不是流。

```csharp
class Job {
    [Zstd, D(0xFFFF)] SrcFile[,] files;       // 作业的所有文件在一个 Zstd 流中
    [Zstd, D(+60)] Map<string, Entry> index;  // 键和值在一个流中
}
```

元素在流中没有自己的链。字段的链替换元素 pack 上声明的链。这与以该 pack 为类型的单个字段相同（见下文）。没有自己链的集合
字段，如果元素的 pack 有链，就让每个元素经过该 pack 的链。trim 移交的是一个值。
因此，AdHocAgent 拒绝集合字段上的 trim。

AdHocAgent 拒绝以 Value Pack 或枚举为类型的字段上的链。这个错误有自己的文本，并指明该类型。原因是：所有语言都就地写入这样的值。要压缩或加密小值，把它们和更多数据一起放进一个普通 pack。然后把链放在那个 pack 上：

```csharp
class Sample {
    [Zstd]            long   at;       // ✗ 基元类型：就地写入，没有可包装的东西
    [Zstd]            Status status;   // ✗ 枚举或 Value Pack：被拒绝，错误中指明该类型
    [Zstd, D(65_536)] byte[] data;     // ✗ 基元类型的集合
}

[Zstd]
class Sample {                         // ✓ 链放在持有它们的 pack 上
    long               at;
    Status             status;
    [D(65_536)] byte[] data;
}
```

（如果字段的 pack 只是因为它的空值位才太大、不能成为 Value Pack，AdHocAgent 允许在这个字段上使用 trim。这时它会给出警告：流式传输这个字段比直接发送它开销更大。见 [Trim](#trims)。）

**AdHocAgent 不会把普通 pack 上的链与以该 pack 为类型的字段上的链合并。** pack 的链是这个 pack 无论发往哪里的默认链。以该 pack 为类型的字段上的链为这个字段替换它。只有通道 pack 会把自己的链合并进字段，因为在那里字段*就是* pack 的成帧。见下一节。普通 pack 确实会给以它为类型的字段一样东西：它的 trim 的链路（见 [Trim](#trims)）。

```csharp
[Zstd] class Order { /* ... */ }

class Vault {
    Order                  plain;    // pack 的链：                  叶子 → Zstd → 线路
    [ChaCha20]       Order secret;   // 改用字段的链：               叶子 → ChaCha20 → 线路 - 没有 Zstd
    [Zstd, ChaCha20] Order both;     // 要保留压缩，也在字段上写出它
}
```

<a id="composing-a-conduit-packs-chain-with-the-fields"></a>
### 组合通道 pack 的链与字段的链

具名 `Stream` pack 可以携带一条链，以它为类型的字段也可以声明更多阶段。两者作为**一条**链生效：

- 字段的条目更靠近叶子。
- pack 的条目更靠近线路。

这个顺序来自两个声明。pack 说明它的类型如何到达线路。字段在其中加一个变换。

```csharp
public class Base64Attribute : StreamStageAttribute { }   // 无角色的自定义阶段

[S(1_600_000), Zstd] class TelemetryFrame : Stream { }

class Telemetry {
    [Base64] TelemetryFrame frame;   // 叶子 → Base64 → Zstd → 线路
}
```

AdHocAgent 在组合后的结果上检查每条链规则。因此，冲突可能涉及一个不在字段声明中的阶段。消息会指出另一个阶段来自哪里：

```csharp
class Telemetry {
    [ChaCha20] TelemetryFrame frame;
    // ERROR: The stream chain on …Telemetry.frame encrypts before it compresses: the cipher 'ChaCha20' stands to the
    //        left of the compressor 'Zstd' (inherited from the conduit pack `…TelemetryFrame`).
}
```

继承的条目总是在字段条目的右边。如果组合无法得到你需要的顺序，就把完整的顺序写在一处。把阶段移到 pack 上，或者把它从 pack 上去掉，把整条链写在字段上：

```csharp
// ✓ 其一：加密算法放在 pack 上，位于压缩器右边
[S(1_600_000), Zstd, ChaCha20] class TelemetryFrame : Stream { }
class Telemetry { TelemetryFrame frame; }                    // 叶子 → Zstd → ChaCha20 → 线路

// ✓ 其二：普通的 pack，整条链写在字段上
[S(1_600_000)] class TelemetryFrame : Stream { }
class Telemetry { [Zstd, ChaCha20] TelemetryFrame frame; }   // 叶子 → Zstd → ChaCha20 → 线路
```

pack 上的 flow 在 pack 处展开，字段整体继承它。pack 条目中的 trim 按 pack 给它的位置传到字段。见 [Trim](#trims)。

**`File` pack 不给字段任何东西**，因为它不能携带阶段，也不能携带 trim。`File` 是一条单一的长度前缀通道，有一个已承诺的总长度，没有每个块的成帧。因此：

- 阶段没有可以使用的成帧，
- 改变长度的阶段没有可以改变的长度字段，
- 切点没有可以移交字节的块边界。

`File` pack 上的阶段或 trim 会在你书写它的那一行让构建停止：

```csharp
[S(1_110_000), Zstd] class Report : File { }
// ERROR: A transform chain on File pack '…Report' is not allowed – a File is a single length-prefixed conduit with
//        no room for a byte-transform stage, nor a boundary at which a trim could hand bytes over. Inherit `Stream`
//        (chunked), or apply the chain to an ordinary or Stream pack.
```

因此，以具名 `File` pack 为类型的字段始终是 pack 所声明的那条普通通道。AdHocAgent 也拒绝该字段上的链。要变换或切断一条通道，继承 `Stream`。

<a id="roles-and-the-rules-of-a-chain"></a>
### 角色与链的规则

阶段的**角色**是它派生自的基类。有了角色，AdHocAgent 就知道哪个阶段是压缩器，哪个阶段是加密算法。然后它检查它们如何组合：

```
StreamStageAttribute                     any byte transform, no role
├─ StreamCompressionStageAttribute       compression role  →  ZstdAttribute      [Zstd]
└─ StreamCipherStageAttribute            cipher role       →  ChaCha20Attribute  [ChaCha20]
                                                            →  EnvelopeAttribute  [Envelope]
                                                            →  NoiseAttribute     [Noise]
```

你可以添加新算法，而不改变这些规则。`Lz4` 压缩器或 `AesCtr` 加密算法派生自其角色的基类。AdHocAgent 检查它的方式与检查内置阶段完全相同。trim 不是阶段。它没有角色，这些限制也不计入它（见 [Trim](#trims)）。AdHocAgent 在展开 flow、组合继承的条目之后，检查每一条链：

| 规则                                                                  | agent 的行为                                                                     |
|:----------------------------------------------------------------------|:----------------------------------------------------------------------------------|
| 每条链至多一个压缩器和一个加密算法                                    | 报错，点名两个阶段及各自的来源                                                   |
| 压缩器站在加密算法的左边                                              | 报错：“encrypts before it compresses”。压缩密文没有任何好处                        |
| 没有角色的阶段（如 `Base64` 阶段） | 允许出现在链中任何位置                                                            |
| 每个阶段在一条链中至多出现一次                                        | 报错：移除重复项                                                                  |
| 两个同名但类型不同的阶段（`a.Foo` 和 `b.Foo`） | 报错：重命名其一。名字在生成的链中标识这个阶段                                     |
| 含 trim 的链中，不得有名为 `ToStream` 或 `FromStream` 的阶段           | 报错：这两个名字被 trim 占用                                                       |
| 参数名在整条链中唯一                                                  | 报错：所有阶段的参数共享一个扁平作用域                                             |
| 一个参数名，一个类型，跨一个阶段的所有构造函数                          | 报错：重命名其一                                                                  |
| `Zstd` 级别                                                           | 1 到 22 之外报错；高于 12 警告                                                    |
| 压缩器旁边的 `Envelope`                                               | 报错：Envelope 在自身内部压缩。写 `[Envelope(zstd: 3)]`                           |
| 连接上的 `Envelope`                                                   | C# 编译错误：`[Envelope]` 只能用在 pack 或字段上。连接的链是它的流，没有可以密封的 pack |
| `Envelope` 的 `zstd` 级别                                             | 0 到 22 之外报错（0：不压缩）；高于 12 警告                                       |
| 连接的链中的 trim                                                     | 报错。见 [Trim](#trims)                                                          |
| pack 或字段上的 `[Noise]`                                             | C# 编译错误：`[Noise]` 只能用在接口上。Noise 只能位于 `Connects<>` 或 `VirtuallyConnects<>` 的链上 |
| `[Noise]` 不是连接链的最后一个阶段                                    | 报错：把它写在最后，`[..., Noise]`                                                |
| 同一条链中 `[Noise]` 与 `[ChaCha20]` 或 `[Envelope]` 并存             | 报错：两个加密算法。使用事先约定的密钥或在握手中商定的密钥，不要两者都用          |
| `[UDP]` 连接上用 XX（或不写模式）的 `[Noise]`                         | 报错：选择 NK、IK 或 KK                                                           |
| 字节隧道（没有 pack 的 `VirtuallyConnects<>`）上的 `[Noise]`          | 报错：没有可以握手的会话。在那里用 `[ChaCha20]`                                    |
| 经过带 `[Noise]` 的连接的 pack 或字段上的 `[ChaCha20]`               | 报错：它会被第二次加密                                                            |

当两个阶段使用同一个名字时，参数规则起作用。例如，两个各自声明了 `level` 的阶段：

```csharp
public class ShuffleAttribute : StreamStageAttribute { public ShuffleAttribute(int level = 1) { } }

[Shuffle, Zstd] Order o;   // ✗ "has two stages declaring a parameter named 'level'"：重命名其中一个
```

AdHocAgent 以 Information 级别报告它构建的每条链，按数据流顺序，带参数和角色。如果链的行为与你的预期不符，先看这份报告：

```
stream chain on …Vault.secured (line 12): leaf -> Zstd(level=6)[compression] -> ChaCha20[cipher] -> wire  =>  container #3
```

<a id="stage-parameters---design-time-or-runtime-injected"></a>
### 阶段参数--设计期或运行时注入

阶段的构造函数**声明**它需要的参数。AdHocAgent 读取这些构造函数，但从不运行它们。用 AdHoc 类型声明参数：`Binary`，而不是 `byte`。原因是：`byte` 在 Java 中是有符号的，在 C# 中是无符号的，在 TypeScript 中不存在。

参数的种类取决于**它是否得到值**，而不是它的类型：

| 参数           | 你如何声明它                                                                                 | 它的值来自哪里                                                  |
|:---------------|:---------------------------------------------------------------------------------------------|:----------------------------------------------------------------|
| 设计期         | 构造函数默认值（`int level = 3`），或在应用阶段处给出的值（`[Zstd(6)]`） | 固定在描述中，该链的每次使用都相同                             |
| 运行时注入     | 已声明，但从不赋值（例如 `Binary[,] key`） | 由你的代码在运行时通过生成的代码提供                            |

- **每个已声明却没有值的参数都成为运行时钩子，无论它的类型是什么。** 你可以用普通的不可为空类型声明它，并且不给它值。生成器会把它变成可为空。
- **AdHocAgent 把所有构造函数的参数放在一起读取。** 缓冲区形式的运行时参数（`Binary[,]` 密钥或 nonce）不能作为特性实参。因此，把它放进一个单独的构造函数重载。这样，你应用的形式保持简短，重载声明形状。
- **每个已声明的参数都到达两侧。** 每个参数都成为生成的阶段的常量，在发送方和接收方都是。阶段的实现决定它使用哪些常量。`Zstd` 的 `level` 只对编码器重要，因为 zstd 流描述它自己。解码器忽略它。

```csharp
public class Lz4Attribute : StreamCompressionStageAttribute {
    public Lz4Attribute(int level = 1) { }                    // 设计期：1，或 [Lz4(3)]
}

public class AesCtrAttribute : StreamCipherStageAttribute {
    public AesCtrAttribute() { }                              // 你应用的形式：[AesCtr]
    public AesCtrAttribute(Binary[,] key, Binary[,] iv) { }   // 声明运行时注入的密钥和 iv
}
```

密钥和 nonce 是秘密。把它们声明为运行时注入的形状，绝不要作为描述中的值。

<a id="flows---a-chain-declared-once"></a>
### Flow--只声明一次的链

**flow** 是一条有名字的链。它是一个派生自 `StreamFlowAttribute` 的类。它的特性就是各个阶段，按数据流顺序排列。按名字把 flow 作为一个特性来应用。目标保留自己的类型。

```csharp
[Zstd(6), ChaCha20]
public class CipherAndFastCompress : StreamFlowAttribute { }

class Orders {
    [CipherAndFastCompress] Order payload;   // 仍是 Order：叶子 → Zstd(6) → ChaCha20 → 线路
}
```

- **flow 在你应用它的地方就地展开**：在字段、pack、连接或具名 `Stream` pack 上。在具名 `Stream` pack 上时，以该 pack 为类型的字段整体继承这些条目。AdHocAgent 在展开后的结果上检查链规则。
- **flow 列出的是阶段，而不是其他 flow。** AdHocAgent 不展开位于另一个 flow 中的 flow。于是，内层 flow 的阶段不在链中。要列出阶段本身。
- **flow 可以包含一个 trim。** 这样，flow 的每次使用都固定到该 trim 指明的端点上。只有当 flow 是一条存储并回放的管线时才这样做。对于通用的链，把 trim 写在你应用链的地方。见 [Trim](#trims)。
- **flow 命名一种格式。** AdHoc 的 `SrcZip` 的文档注释写道：“文件归档的线上格式，以及定义它的唯一位置”。如果你改动这个 flow，之前存储的所有归档会同时全部无法解码。只要已存储的数据必须保持可读，就不要编辑这个 flow。在旧 flow 旁边声明一个新 flow。

生成器只生成一次相同的链。同一组阶段、同样的参数值、同种类型的目标，所有这样的使用共享一个生成的链。如果你内联地把同一条链写了不止一次，AdHocAgent 会给出 Information 级别的建议：把这条链命名为 flow。

<a id="built-in-stages---zstd-chacha20-envelope-and-noise"></a>
### 内置阶段--Zstd、ChaCha20、Envelope 与 Noise

运行时库包含内置阶段的完整实现。你不需要编写编解码器。但加密算法需要它的密钥。见[加密算法的密钥](#keys-of-a-cipher)。

| 阶段                      | 角色   | 声明                                                                                                                                                            | 作用                                                                                                                                                                                                                      |
|:--------------------------|:-------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------|:--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `[Zstd]`, `[Zstd(level)]` | 压缩   | `ZstdAttribute(int level = 3)`，可用于字段、类或接口，一次                                                                                                       | Zstandard；`level` 取 1 到 22，默认 3（zstd 自己的默认值）；只用于编码器；绝不用于 `File` 之上。运行时有 `adhoc-crypto` 的 zstd 时，使用它。                                                                                  |
| `[ChaCha20]`              | 加密   | `ChaCha20Attribute()`，写作 `[ChaCha20]`，可用于任何目标，一次；它不带参数                                                                                     | ChaCha20（RFC 8439）：256 位密钥、96 位 nonce、20 轮；密钥流 XOR：逐字节推进，可跨块和套接字填充恢复，无填充、无块对齐，两个方向是同一个操作。它的密钥在系统之外事先约定，由你的代码给出。见[加密算法的密钥](#keys-of-a-cipher)。不能用于经过带 `[Noise]` 的连接的 pack 或字段。 |
| `[Envelope]`、`[Envelope(seal, sign, zstd)]` | 加密 | `EnvelopeAttribute(bool seal = true, bool sign = true, int zstd = 0)`，可用于 pack 或字段，一次；绝不用于连接 | 为一个读者密封的 pack（一对 X25519 密钥，然后是 ChaCha20-Poly1305），并由它的作者签名（Ed25519ph）：[`Chain.Pack`](#a-pack-sealed-on-its-own) 的字节：明文的 `[id 4][number 8]`、正文、64 字节的签名、16 字节的标签。`seal: false`：只签名。`sign: false`：只密封。`zstd: N`：在同一个阶段中先以级别 N 压缩。你的代码设置它的密钥。见[加密算法的密钥](#keys-of-a-cipher)。 |
| `[Noise]`、`[Noise(pattern, …)]` | 加密 | `NoiseAttribute(params Pattern[] patterns)`：`[Noise]` 即 XX，`[Noise(NoiseAttribute.Pattern.KK)]` 一种模式，`[Noise(NoiseAttribute.Pattern.IK, NoiseAttribute.Pattern.KK)]` 多种；只用于连接，是其链的最后一个阶段 | 两端通过 [Noise 协议框架](https://noiseprotocol.org/noise.html) 的握手商定密钥，并用 ChaCha20-Poly1305 密封连接承载的一切：被改动的记录无法打开。静态密钥来自生成的区域“The keys of Noise”。见[加密与认证](#encryption-and-authentication)。 |

*流*加密算法适合分块阶段，因为它是密钥流 XOR。它接受任意块大小，不需要块对齐。它可以在暂停之后继续，并且两个方向是同一个操作。

压缩对一些 pack 有帮助：文本、重复的数字、长 pack。它对另一些 pack 没有帮助：密钥、哈希、已经压缩过的媒体。在这两种情况下，Envelope 都是一个阶段：

```csharp
[Envelope(zstd: 3)] class Letter { … }    // ✓ 先压缩，再密封并签名，在一个阶段中
[Envelope]          class KeyCard { … }   // ✓ 密封并签名，不压缩
[Zstd, Envelope]    class Letter { … }    // ✗ "an Envelope compresses inside itself"：写 [Envelope(zstd: 3)]
```

你自己的阶段位于 Envelope 之前或之后，绝不在它内部。

<a id="what-the-built-in-stages-guarantee"></a>
#### 内置阶段的保证

- **`[Zstd]` 是无损的。** 接收方得到的正是发送方叶子产生的字节。zstd 流携带解码器所需的一切。因此，接收一侧不需要任何配置。
- **`[ChaCha20]` 只提供机密性。它不提供完整性，也不提供认证。** 没有密钥，谁也无法读取这些字节。但被改动的密文会解密成不同的字节，而阶段不报告任何东西。于是，接收方发现不了篡改。如果你需要完整性，改为在连接上写 `[Noise]`。它的 ChaCha20-Poly1305 记录是带认证的。

  一条穿过中继的端到端 `[ChaCha20]` 链能阻止中继**读取**负载。它不能阻止中继**改动**负载，接收方也发现不了这种改动。虚拟连接上的 `[Noise]` 两者都能阻止。
- **`[Noise]` 做认证。** 如果记录在途中被改动、丢弃或重放，它就无法打开。然后连接（或隧道）结束。
- **`[Noise( Record = n )]` 限制记录大小。** 每条记录在两个方向上最多携带 `n` 字节的数据（512 到 16384，默认 16384）：
  发送端按 `n` 切分，接收端拒绝更长的记录。适用于内存紧张的主机，例如微控制器：分片到达的记录只需要 `n` 字节的缓冲区，
  而不是 16 KB。每条记录在线路上增加 18 字节（1024 时为 1.8 %）。16384 以外的值是握手的一部分，因此两端必须用相同的值生成，
  否则连接无法建立。示例：`[Noise(NoiseAttribute.Pattern.NK, Record = 1024)]`。
- **`[Envelope]` 做认证。** 接收方收齐整个 pack 并打开它。只有这时，它才把内容交给 pack。如果 pack 是伪造的、被截断的或由另一方签名的，接收方丢弃整个 pack。如果 pack 是用不属于它的密钥对密封的，接收方也丢弃这个 pack。连接继续。
- **绝不要用同一个（密钥，nonce）对加密两条流。** 如果你在同一密钥下再次使用一个 nonce，两个明文的 XOR 就会泄露。逐 pack 形式自己为每个 pack 取一个新 nonce。对于物理连接流上的链，你的代码给出的密钥和 nonce 必须对每条流都是新的。

<a id="when-to-compress-and-at-which-level"></a>
#### 何时压缩、用哪个级别

把压缩器放在你知道字节**有冗余**的地方。例如：文本、元数据、重复的标识符、日志。不要把它放在负载是不透明应用数据的 pack 上。例如：blob、密钥、UUID、计数器、应用已经压缩过的文档。

链对穿过它的每个 pack 都有开销。开销是一个编解码上下文、一个帧头、一次刷新，以及每侧两次编解码调用。但节省取决于数据，不透明字节不带来任何节省。如果协议的负载是不透明的，把链放在**连接**上更好。部署在了解数据时添加这条链。它的开销是每条连接一帧，而不是每个 pack 一帧。

为线路而不是为归档选择 `Zstd` 级别：

| 级别     | 用途                                                                                                                                                                                     |
|:---------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 1 到 6   | 线路级别；1 到 3 以每秒数百 MB 运行，已经能把一页行数据压到约五分之一大小；单独的 `[Zstd]` 就是 3                                                                                        |
| 7 到 12  | 压缩比再提高几个百分点，CPU 消耗却翻几倍                                                                                                                                                 |
| 13 到 22 | 静止文件的归档设置。20 级压缩速度约 10 MB/s。在这一级别，一条 256 KiB 的回复占住发送线程约 25 ms。超过 12 时 agent 会警告                                                                |

<a id="short-packs-go-uncompressed"></a>
### 短 pack 不压缩

压缩器对每一帧都要花微秒级的时间，短帧也一样。但压缩只能让短 pack 变小一点点。因此，AdHocAgent 把压缩阶段**从不可能很长的 pack 的链上去掉**。它给出一条警告，指出该 pack 及其上界。其他阶段保留：这样的 pack 上的 `[Zstd, ChaCha20]` 变成 `[ChaCha20]`。两侧得到同一条链，因为一个 pack 只有一条链。

```
The pack …Ping (line 40) is 23 bytes at most: the compression Zstd is taken off it, the rest of its chain stays.
```

<details>
<summary>agent 如何计算上界</summary>

上界是序列化后 pack 的最大长度。AdHocAgent 以很大的余量计算它：

- 每个字段按其声明宽度，另加空值位和长度的空间，
- 字符串按每字符三字节，
- 集合按其声明的或[默认](#fields-and-types)最大长度，
- 嵌套 pack 按其自身的上界。

没有上界的 pack 保留压缩。下面这些 pack 没有上界：

- 本身是 `Stream` 或 `File`，或包含它们的 pack，
- 有一个字段带自己的链或被 trim 切断的 pack，
- 包含自身的 pack。

包含 trim 的链也保留压缩，因为切点周围的阶段定义了切点交出的内容。

</details>

默认情况下，1024 字节及以下的 pack 不压缩。要设置其他长度，使用 `_DefaultMaxLengthOf.Uncompressed`。值 `0` 表示压缩所有 pack：

```csharp
enum _DefaultMaxLengthOf {
    Uncompressed = 4096,   // 不可能长于 4096 字节的 pack 不压缩
}
```

该规则适用于 pack，也适用于采用[保证送达 pack 的连接](#per-pack-chains-on-connections-that-guarantee-packs)的链的 pack。AdHocAgent 不改变字段上的链，也不改变连接在其流上运行的链。

<a id="keys-of-a-cipher"></a>
### 加密算法的密钥

链中的加密算法以两种方式之一取得密钥：

- `[ChaCha20]` 和 `[Envelope]` 取在系统之外**事先约定**的密钥。连接打开之前两端就持有这些密钥，由你的代码给出它们。
- `[Noise]` 在连接或隧道打开时通过网络**商定**密钥。然后它自己用这些密钥加密。

一条链只有两者之一，绝不同时有两者。

| 链所在的位置                                                                              | 密钥与 nonce                                                                                                                                                                                                                 |
|:------------------------------------------------------------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 带 `[ChaCha20]` 的 pack 或字段，或保证送达 pack 的连接（其链逐 pack 应用） | **会话**的密钥环：你的代码在两侧加入的密钥；每个 pack 多花 12 个明文字节，指明它的密钥及它在该密钥序列中的位置，因此每个 pack 都能单独解密 |
| 带 `[ChaCha20]` 的物理连接的流                                                           | 由你的代码在两个端点给出，每条流一次                                                                                                                                                                                          |
| 带 `[ChaCha20]` 的虚拟连接，或其上带 `[Envelope]` 的 pack                                | **隧道**的密钥：默认是其虚拟连接的密钥环和 envelope，或你的代码在区域“The keys of the chain of the tunnel”中给出的；字节隧道 `T` 有 `keys_T`，区域在 `chain_keys_T()` 中。绝不用承载连接的密钥：路径上的每个中继都知道它们 |
| 带 `[Envelope]` 的 pack 或字段                                                            | envelope 的密钥：你的代码在 pack 发出或到来之前，在发送器和接收器上设置的一个 `Chain.Pack`（`pair`、`signedBy` 或 `signerOf`）                                                                                                 |
| 带 `[Noise]` 的连接                                                                       | 由其握手商定；握手的静态密钥来自区域“The keys of Noise”。见 [Noise 的密钥](#the-keys-of-noise)                                                                                                                          |

![加密密钥的来源。左：事先约定的密钥在两侧相同。它连同一个 id 被加入两侧会话的密钥环。中：由 pack 级 ChaCha20 阶段加密的 pack 在密文前携带 12 个明文字节：密钥 id 和一个序号。重连之后，从日志回放的 pack 仍指明加密它的密钥。新 pack 使用最新的密钥。右：物理连接流上的链从你的代码取得密钥和 nonce。你的代码在两个端点给出它们，每个流一次。](docs/img/dev-16-cipher-keys.zh-CN.svg)

<details>
<summary>各运行时中 Envelope 的密钥</summary>

| 运行时 | `[Envelope]` 的密钥 |
|:--|:--|
| Java、C#、TypeScript、Dart | `connection.transmitter.envelope = new Chain.Pack( ).pair( mySecret, theirPublic, "letters" ).signedBy( signingSecret );` 和 `connection.receiver.envelope = new Chain.Pack( ).pair( mySecret, theirPublic, "letters" ).signerOf( signingPublic );`（Dart：来自 `Stages.dart` 的 `Chain_Pack( )`；C#：方法是 `Pair`、`SignedBy`、`SignerOf`） |
| Go | `c.Transmitter.Envelope = Network.NewChain_Pack( ).Pair( mySecret, theirPublic, "letters" ).SignedBy( signingSecret )`，`c.Receiver.Envelope = … .SignerOf( signingPublic )` |
| Rust | `connection.envelope.transmitter( chain::Pack::new( ).pair( &my_secret, &their_public, "letters" ).signed_by( &signing_secret ) )`，`connection.envelope.receiver( … .signer_of( &signing_public ) )` |
| C++ | `connection->envelope.transmitter( pack )`、`connection->envelope.receiver( pack )`，配合一个 `std::shared_ptr<org::unirail::Chain::Pack>`：`pair( … )`、`signed_by( … )` / `signer_of( … )` |
| Swift | `connection.envelope.transmitter( pack )`、`connection.envelope.receiver( pack )`，配合 `org.unirail.Chain.Pack( )`：`pair( … )`、`signed_by( … )` / `signer_of( … )` |
| Python | `conn.envelope_transmitter( TCP.Pack( ).pair( … ).signed_by( … ) )`，`conn.envelope_receiver( TCP.Pack( ).pair( … ).signer_of( … ) )` |
| C | `adhoc·network·Chain·Envelope·transmitter( &conn->envelope, &pack )`、`…·receiver( … )`，配合一个由 `init`、`pair_with`、`signed_by` / `signer_of` 构造的 `Chain·Pack`；这些 pack 的生命期长于连接 |

</details>

如果 `[Envelope]` pack 的 envelope 没有密钥，运行时在你发送这个 pack 或它到达时停止它。消息以“A pack
chain with Envelope and no keys of it”开头。消息的其余部分指名在你的语言中设置密钥的调用。

**`[ChaCha20]` 取事先约定的密钥。** 连接打开之前两侧就持有同一个密钥。密钥来自下列来源之一：

- 只有该主机能读的文件，
- 密钥库，
- 两个 X25519 密钥：`Crypto.pairKey` 在每一侧从它们推导出密钥。

`[ChaCha20]` 不从握手取得密钥。有时两端事先没有密钥，必须通过网络商定一个。这时，改为在连接上写 `[Noise]`
（[加密与认证](#encryption-and-authentication)）。`[Noise]` 加密连接承载的一切。AdHocAgent 拒绝经过这种连接的 pack 或字段上的
`[ChaCha20]`，因为它是第二个加密算法。

```csharp
[ChaCha20]        class Salary { long amount; }                         // ✓ 两侧事先都有的密钥
[Zstd, Noise]     interface Payroll : Connects<Office, Bank> { /* … */ }  // ✓ 连接打开时商定的密钥
[ChaCha20]        class Bonus  { long amount; }                         // ✗ 若 Bonus 经过 Payroll：被第二次加密
```

**会话保存你的代码加入它的每个密钥**，pack 指明加密它的密钥。新 pack 使用最新的密钥。重连之后，对于从日志回放的 pack，接收方用当初加密它的密钥来解密。密钥一直保留到会话结束。如果接收方没有某个 pack 的密钥（因为接收方丢失了会话），它丢弃整个 pack。[Resumable](#sessions-guaranteed-delivery-udp) 无论如何都把这个 pack 计为丢失。

**没有密钥**，pack 加密算法不工作。当你发送这样的 pack 时，运行时抛出异常。消息是：“A pack chain with ChaCha20 on a connection without keys: add a key to its Transmitter's and Receiver's keys.”把密钥给会话。两侧使用同一个密钥，id 不为 0：

```csharp
AdHoc.Connection.Keyring.Seat(connection, new AdHoc.Connection.Keyring.Key(id, key32, nonce12));   // C#
```

<details>
<summary>其他运行时中的密钥调用</summary>

其他运行时使用下面的调用：

- Java 和 TypeScript：`Keyring.seat(…)`。
- Dart：`Connection_Keyring.seat(…)`。
- Go：`Connection.SeatKeys(session, &key)`，配合一个 `Connection.Keyring_Key{Id, Key, Iv}`。

在 Rust、C++、C 和 Swift 中，把密钥加入连接的密钥环：

- Rust：`conn.keys().add(Key::new(id, key32, nonce12))`。
- C++：`state->keys()->add(Keyring::Key{id, key32, nonce12})`。
- C：`adhoc·Keyring·add(keys, adhoc·Key·new(id, key32, nonce12))`。
- Swift：`conn.keys().add(Keyring.Key(id, key32, nonce12))`。

</details>

<a id="custom-transform-stages"></a>
### 自定义变换阶段

你可以加入自己的字节变换。为此，声明一个特性类，让它派生自下列基类之一：

- `StreamCompressionStageAttribute`，用于带压缩器角色的阶段；
- `StreamCipherStageAttribute`，用于带加密算法角色的阶段；
- `StreamStageAttribute`，用于没有角色的阶段。

给这个类的构造函数加上阶段所需的参数，参数使用 AdHoc 类型。然后像应用内置阶段一样应用这个特性。

```csharp
public class Lz4Attribute : StreamCompressionStageAttribute    // 自定义压缩器，一个设计期参数
{
    public Lz4Attribute(int level = 1) { }
}

public class AesCtrAttribute : StreamCipherStageAttribute      // 自定义加密算法，运行时密钥和 iv
{
    public AesCtrAttribute() { }
    public AesCtrAttribute(Binary[,] key, Binary[,] iv) { }
}

public class Base64Attribute : StreamStageAttribute { }        // 无角色：可位于链中任意位置

class Secured {
    [Lz4(3)]         Order p;   // 设计期：level = 3
    [AesCtr]         Order q;   // 密钥和 iv 在运行时提供
    [Lz4(3), AesCtr] Order r;   // 先压缩，再加密
}
```

生成器为每种阶段类型生成**一个**文件。文件名就是特性名（`Lz4.cs`、`Lz4.java`、`Lz4.ts`）。这个文件是带注入点的直通实现。你在这些注入点中放入编码变换和解码变换：你自己的代码，或对某个库的调用。使用该阶段的所有链都使用同一个文件。重新生成代码时，你的代码会保留（见[部署与智能合并](#deployment-and-smart-merge)）。

自定义阶段是一个自定义特性类。但它与其他自定义特性不同：它构成链，并改变线路上的字节。生成器绝不会把阶段、flow 和 trim 特性写成生成的常量（见[特性](#attributes)）。

<a id="chains-on-a-connection"></a>
### 连接上的链

连接上的链工作在**传输层**。它不包裹一个字段或一个 pack，而是包裹连接承载的所有数据：所有 pack 和所有流，两个方向都包括。

声明时，把同样的特性列表写在连接接口上。不同之处是链的作用范围。作用范围取决于连接两个端点的位置：

| 声明位置                                  | 链的作用范围                   | 运行于                                                                                       |
|:------------------------------------------|:-------------------------------|:---------------------------------------------------------------------------------------------|
| 物理 `Connects<L, R>`                     | **本跳**：这一条链路            | `L` 和 `R`，即直接相连的两台主机。多跳路由的每一跳都需要自己的链                             |
| 虚拟 `VirtuallyConnects<L, R, PATH>`      | **端到端**：整条隧道            | 仅 `L` 和 `R`。`PATH` 上的每个中继转发变换后的字节，不处理它们                               |

![链可以包裹字节的四个位置。字段或 pack 上的链包裹一个值，在发送和接收这个值的主机上运行。物理 Connects 上的链包裹一跳的所有数据。它在每台主机处终止，因此中间的网关看到的是明文。VirtuallyConnects 上的链只在两个端点运行，路径上的中继转发密封的字节。保证送达 pack 的连接（UDP 或 Resumable）上的链分别应用于每个 pack。](docs/img/dev-16-chain-scope.zh-CN.svg)

```csharp
public class Base64Attribute : StreamStageAttribute { }

[Base64, Zstd(6), ChaCha20]
interface DirectProducerToConsumerChannel : Connects<XProducer, Consumer> {
    [_____lr_____<(SmallNamedFile, EmptyPayloadStream, Pack1, NestedFramingPack)>]
    struct Direct { }
}
```

`XProducer` 和 `Consumer` 经此链路互相发送的每个字节都经过自定义的 `Base64` 阶段。然后链压缩它，再加密它。到达时，链把它还原。链上层的 pack、Actor 和状态机不知道这条链。该连接可以承载 `File` pack（`SmallNamedFile`）：流链包裹的是传输层，而不是分别包裹每个 pack。

- **跳链在每一跳终止。** 在链路另一端的主机内部，字节又是明文。用跳链保护一条链路，例如设备的无线电链路或一个 LAN 网段。不要用它把中间层挡在负载之外。为此，把链放在虚拟连接上。虚拟连接的端点就是需要负载的两台主机。两种链可以一起使用。中继的情形见[虚拟连接与中继](#virtual-connections-and-relays)。
- **链作用于连接的传输层，而不是它的内容。** 因此，带 Actor 和 pack 的结构化连接可以接受链。没有主体的虚拟连接（只有隧道）也以同样方式接受链：

  ```csharp
  [Zstd(6), ChaCha20] interface DeviceToCloud : VirtuallyConnects<Device, Cloud, Broker> { }   // 穿过 Broker 端到端密封
  ```
- **普通规则仍然适用：**
  - 左是叶子，右是线路。
  - 一条链至多有一个压缩器和一个加密算法。
  - 连接链不能包含 trim。

  流上的加密算法使用[加密算法的密钥](#keys-of-a-cipher)中的密钥。`[Noise]` 是最后一个阶段，它自己商定密钥。
- **要加密连接，把 `[Noise]` 写在最后。** `[Zstd, Noise(NoiseAttribute.Pattern.KK)]` 先压缩数据，然后用握手商定的密钥密封数据。见[加密与认证](#encryption-and-authentication)。

<a id="per-pack-chains-on-connections-that-guarantee-packs"></a>
#### 保证送达 pack 的连接上的逐 pack 链

**保证送达 pack 的连接把它的链应用于每个 pack，而不是应用于流。** 这些连接是：

- `[UDP]` 连接；
- 每个带 `Resumable<HOST, PACKS>` 的连接（见[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)）。

阶段会把状态从一个 pack 保持到下一个 pack。发生下列事件之一后，这个状态就丢失了：

- 丢失一个数据报；
- 从日志回放（日志保存的是 pack 发出时的样子，已压缩、已加密）；
- 重连。

因此，agent 把连接的链交给该连接承载的每个 pack。不保证送达的 pack 也得到这条链。结果与你把链写在 pack 上相同。agent 会记录哪些 pack 得到了这条链。

```csharp
[UDP(30 * 60), Zstd(3), ChaCha20]            // GameLink 的每个 pack：各自先压缩，再加密
interface GameLink : Connects<Client, Server> { /* Actor 和状态 */ }
```

- **自带链的 pack 保留自己的链。** 如果这条链缺少连接链中的某个阶段，agent 会给出警告。警告列出缺少的阶段的名称。
- **连接的链变成 pack 的链，并随 pack 同行。** 下列情形是错误：
  - 这个 pack 还经由一条不逐 pack 应用链的连接传输。要改正，把链写在 pack 本身上，或让每条连接有自己的 pack。
  - 两条逐 pack 应用链的连接都承载这个 pack，而它们的链不同。一个 pack 只有一条链。

  ```csharp
  [UDP(30 * 60), Zstd, ChaCha20]
  interface GameLink : Connects<Client, Server>  { [l____________<Move>] struct Start { } }   // Move 接受 GameLink 的链
  interface Replay   : Connects<Server, Archive> { [l____________<Move>] struct Start { } }   // ✗ Move 也经由这里传输，
                                                                                            //   而这里不逐 pack 应用链
  ```
- **`File` pack 不接受链。** 因此，这样的连接不能承载 `File` pack。把它改成 `Stream` pack，或把链从连接上去掉，写在各 pack 上。
- **对总是很短的 pack，agent 去掉压缩**，与[对任何 pack](#short-packs-go-uncompressed)一样。
- **加密算法使用会话的密钥**，每个 pack 带 12 字节明文前缀（见[加密算法的密钥](#keys-of-a-cipher)）。
- **`[Noise]` 留在连接上。** 从握手起，它密封流或每个数据报。链的其他阶段放到各 pack 上。`[Resumable(30), Zstd, Noise]` 压缩每个
  pack，并密封连接。

<a id="chaining-a-pack-or-a-connection-you-do-not-own"></a>
#### 给不属于你的 pack 或连接加链

pack 可能来自另一个项目，你也可能决定不改动某个 pack。这样的 pack 通过修改器获得链：

```csharp
[Zstd] class CompressedLog : Modify<ImportedLogEntry> { }
```

此后，你在哪里发送这个 pack，它都携带这条链。agent 在目标上报告这次替换。报告给出 agent 移除的特性集和它安装的特性集：

```
The attributes of …ImportedLogEntry are replaced by the modifier …CompressedLog (line 31): [] -> [Zstd]
```

修改器的特性替换目标的整个特性集。因此，目标必须保留的所有其他特性都要写在同一个修改器上。链是线路格式的一部分。如果你替换一条链，用旧链存储的数据只能用旧链读取。见[复用描述](#reusing-descriptions)。

不属于你的连接也以同样方式加链，通过连接修改器：

```csharp
[Zstd, ChaCha20] interface SecureLink : Modify<ImportedConnection> { }
```

修改器的特性替换该连接的整个特性集：链、`[Resumable]` 和各项超时。因此，要在修改器上重新写出连接必须保留的所有特性（见[用于连接的 Modify<>](#modify-for-connections)）。连接修改器不改变该连接承载的 pack 的链。要给这些 pack 加链，如上所示使用 pack 修改器。

<a id="transform-chain-rules-at-a-glance"></a>
### 变换链规则一览

| 规则     | 细节                                                                                                                                                                                                                                                                                                          |
|:---------|:--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 方向     | 顺序就是数据流的顺序：左是叶子，右是线路。`[Zstd, ChaCha20]` 即 `leaf → Zstd → ChaCha20 → wire`：先压缩，再加密。加密算法位于压缩器左侧是错误。                                                                                                                                                                |
| 目标     | 普通 pack、具名 `Stream` pack、pack 类型的字段、裸 `Stream` 字段、`string` 字段、pack 或字符串的集合字段（整个集合在一个流中）、任何连接、pack 的 `Modify<>` 修改器。绝不能是 `File` 字段或 pack、基元类型、枚举或 Value Pack 字段，也不能是它们的集合。agent 丢弃 `TYPEDEF` 上的链。                                                    |
| 角色     | 至多一个压缩器和一个加密算法。无角色的阶段可以位于任意位置。每个阶段只出现一次。阶段名唯一。参数名在整条链中唯一。                                                                                                                                                                                            |
| 组合     | 以具名 `Stream` pack 为类型的字段：字段的阶段更靠近叶子，pack 的阶段更靠近线路。agent 把它们作为一条链检查。agent 不把普通 pack 的链并入字段的链。                                                                                                                                                              |
| 参数     | 有值（默认值或应用时给出的值）的参数是设计期参数。没有值的参数在运行时于端点注入，所有类型都如此。每个参数都到达两端。                                                                                                                                                                                        |
| Flows    | 一个特性应用一条命名链。flow 就地展开。它列出阶段，而不是 flow。相同的链共享一个生成的链。                                                                                                                                                                                                                      |
| 短 pack  | 如果 pack 的上界不超过 `_DefaultMaxLengthOf.Uncompressed`（默认 1024 字节，0 = 关闭），该 pack 失去其压缩阶段。agent 给出警告。                                                                                                                                                                                  |
| 密钥     | `[ChaCha20]` 使用你事先准备的密钥。逐 pack 的链使用会话的密钥，带 12 字节明文前缀。隧道的链使用隧道的密钥。`[Envelope]` 从你的代码中取得其信封的密钥。`[Noise]` 通过握手商定密钥。它的静态密钥来自区域“The keys of Noise”。每条链一个加密算法。`[ChaCha20]` 隐藏数据，但不认证数据。`[Envelope]` 和 `[Noise]` 做认证。 |
| 连接尺度 | 物理 `Connects<>` 上的链包裹该跳的所有数据。`VirtuallyConnects<>` 上的链穿过中继端到端运行。`[UDP]` 或 `Resumable` 连接上的链应用于每个 pack。                                                                                                                                                                  |
| Trims    | 见 [Trims](#trims) 的规则。                                                                                                                                                                                                                                                                                   |

---

<a id="trims"></a>
## Trims

*模型：项目 → 主机 → **连接链路**（一个发送主机经一条连接）→ pack → **字段 → 变换链 → 切点** → 线路字节*

**trim** 是一个特性：`[ToStream<E>]`、`[FromStream<E>]` 或 `[Stream<To, From>]`。在一条链路的一侧，它让主机把负载作为**原始字节**保存，而不是作为类型化对象。有了 trim，主机可以存储、转发或回放负载。主机不解析负载，不重新序列化负载，也不需要负载的 schema。

本章使用四个术语。每个概念只有一个名字：

| 术语             | 含义                                                                                                                            |
|:-----------------|:--------------------------------------------------------------------------------------------------------------------------------|
| **leg（链路）** | 一条连接的一个方向：一个发送主机和它发送所用的连接                                                                              |
| **endpoint（端点）** | 命名一条链路的声明：`IfSendingFrom<Host, Connection>`                                                                          |
| **trim**         | 该特性（`ToStream`、`FromStream`、`Stream<To, From>`） |
| **cut（切点）** | trim 在负载变换链中的位置。在 trim 命名的链路上，解包在那里停止（或开始） |

<a id="why-a-stored-payload-needs-a-trim"></a>
### 为什么存储的负载需要 trim

序列化的 pack 是它的线路 ID，后面依次跟着它的各个字段（[值如何变成字节](#how-values-become-bytes)）。没有头部给出 pack 的长度。只有逐个读取字段的解析器才能找到 pack 的结尾。因此，中间的主机无法保存、转发或跳过它没有解析的 pack。消息代理、缓存和归档就是这样的主机。

此外，负载上的[变换链](#transform-chains)是对称的。发送方压缩和加密的所有内容，接收方都完整地解密和解压。结果是两端持有同一个对象。对于必须**保存**负载的主机，这不正确，原因有两个：

- 主机要对每个负载解密、解压，之后再重新编码。主机并不使用这些工作的结果。
- 主机需要它并不使用的密钥和 schema。

trim 在出现这两个问题的链路上解决它们：

- 它为负载成帧。这样，主机能找到负载的结尾，而不必解析负载。字符串得到一个长度前缀。其他负载像流一样得到分块的 `[len][data]…[0]` 成帧（[流](#streams)）。
- 在它命名的链路上，它在你选择的链深度处把负载作为不透明字节交出。

在所有其他链路上，该字段仍是普通字段，两端都是类型化值。

<a id="naming-the-leg-endpoints"></a>
### 命名链路：端点

端点是经由一条连接发送的源主机：

```csharp
// IfSendingFrom<fromHost, viaConnection>
interface FromCamera   : IfSendingFrom<Camera, CameraToRecorder> { }   // 命名端点
interface FromRecorder : IfSendingFrom<Recorder, RecorderToViewer> { }
```

`fromHost` 必须是主机（`struct : Host`）。`viaConnection` 必须是连接：`Connects<L, R>` 或 `VirtuallyConnects<L, R, PATH>`。虚拟连接也是连接。因此，切点可以在隧道链路上触发，方式与在物理链路上相同。在这两种情况下，隧道的中继都看不到负载（[虚拟连接与中继](#virtual-connections-and-relays)）。

你可以把多个端点组成一个**端点集**。端点集是派生自 `_<…>` 的接口。它的元素是端点，单独出现或组成元组。每个元素是下列之一：

- 裸 `IfSendingFrom<…>`；
- 命名端点；
- 另一个端点集。

元素是 pack 的 `_<…>` 是 [Pack Set](#pack-sets)。agent 根据元素判断一个 `_<…>` 是端点集还是 Pack Set。

trim 的实参有四种可能的写法。它们都解析为同一个链路列表：

| 写法             | 示例                                                                                                                                                            |
|:-----------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 内联端点         | `[ToStream<IfSendingFrom<Camera, CameraToRecorder>>]`                                                                                                           |
| 命名端点         | `[ToStream<FromCamera>]`，配合 `interface FromCamera : IfSendingFrom<Camera, CameraToRecorder> { }`                                                              |
| 命名端点集       | `[ToStream<AnySource>]`，配合 `interface AnySource : _<(FromCamera, FromRecorder)> { }` 或 `interface CameraOnly : _<IfSendingFrom<Camera, CameraToRecorder>> { }` |
| 使用处的元组     | `[ToStream<(FromCamera, FromRecorder)>]`                                                                                                                        |

trim 特性对其类型实参没有约束，因为 C# 元组无法满足约束。因此，由 agent 检查实参。如果实参是其他写法，运行停止：

```
The ToStream trim on … names '…', which is not an Endpoint. Expected `IfSendingFrom<Host, Connection>`, an interface declaring one,
a named Endpoint Set, or a tuple of those – e.g. `(FromProducer, FromBackup)`.
```

**端点命名一条链路，绝不命名连接的两个方向。** `IfSendingFrom<Camera, CameraToRecorder>` 只覆盖 Camera → Recorder。同一连接的反向链路 Recorder → Camera 没有名字，它保持普通的类型化形式。因此，被 trim 的字段在一台主机上通常是不对称的。Recorder 以原始字节接收该字段。如果 Recorder 把同一个 pack 发回 Camera，它以类型化形式发送该字段。

**同一类型的两台主机。** 在 `interface Mesh : Connects<Node, Node>` 上，`Node` 在两条链路上都发送（[连接](#connections)）：

- 作为呼叫方（Left，拨号的一方）；
- 作为接受方（Right）。

`IfSendingFrom<Node, Mesh>` 命名**两条**链路。agent 把它们记录为两个端点：`Node_via_Mesh`（Left）和 `Node_via_Mesh_R`（Right）。没有哪种实参写法只命名其中一条。

**端点必须能够触发。** 每个端点的主机必须是其连接的一方。如果某个元素不符合这条规则，agent 跳过它并给出警告。如果没有剩下可用的端点，运行停止。永远不会发生的切点是错误，而不是静默的空操作：

```
WARN   The ToStream trim on … (line …) names IfSendingFrom<Viewer, CameraToRecorder>, but Viewer is not a participant of
       CameraToRecorder; that endpoint is skipped.
ERROR  The ToStream trim on … (line …) resolves to no usable endpoint, so the cut could never happen. Name an endpoint whose host
       actually participates in its connection.
```

<a id="the-three-trims-and-who-holds-what"></a>
### 三个 trim 与谁持有什么

| Trim                 | 当命名的端点发送时……                                                                                                        |
|:---------------------|:----------------------------------------------------------------------------------------------------------------------------|
| `[ToStream<E>]`      | **发送方**序列化一个类型化值。**接收方**在切点处停止解包，拿到原始字节。                                                  |
| `[FromStream<E>]`    | **发送方**在切点处提供原始字节（来自存储，来自另一个套接字）。**接收方**重新构造出类型化值。                                |
| `[Stream<To, From>]` | 在链的**同一**位置上，`To` 的链路用 `ToStream`，`From` 的链路用 `FromStream`。                                             |

三个 trim 的声明都是 `[AttributeUsage(Field | Class, AllowMultiple = false)]`。因此，trim 写在字段或 pack 上。

设 `E = IfSendingFrom<HostA, ConnectionAB>`，每条链路持有的内容如下：

| 声明                        | 在 `E` 命名的链路上：发送方持有           | 接收方持有                              | 在其他每条链路上     |
|:----------------------------|:-----------------------------------------|:----------------------------------------|:---------------------|
| `MyPack p;`                 | `MyPack`                                 | `MyPack`                                | 两端都是 `MyPack`    |
| `[ToStream<E>] MyPack p;`   | `MyPack`                                 | 原始字节                                | 两端都是 `MyPack`    |
| `[FromStream<E>] MyPack p;` | 原始字节                                 | `MyPack`                                | 两端都是 `MyPack`    |
| `[Stream<E, E2>] MyPack p;` | `MyPack`（链路 `E`）、原始字节（链路 `E2`） | 原始字节（链路 `E`）、`MyPack`（链路 `E2`） | 两端都是 `MyPack`    |

![两条连接：Camera 到 Recorder、Recorder 到 Viewer。每条连接有两条链路。IfSendingFrom Camera, CameraToRecorder 命名一条链路。在这条链路上，Camera 持有类型化的 Snapshot，Recorder 持有原始字节（ToStream）。IfSendingFrom Recorder, RecorderToViewer 命名一条链路。在这条链路上，Recorder 持有原始字节，Viewer 持有类型化的 Snapshot（FromStream）。两条反向链路的两端都携带类型化的 Snapshot。所有链路上的线路字节都相同。](docs/img/dev-17-trim-legs.zh-CN.svg)

**所有链路上的线路都相同。** 对 pack 负载来说，trim 改变的是每条链路的生成代码，而不是线路格式。`[ToStream<E>] MyPack p;` 的字节在命名的链路上和在所有其他链路上都相同。trim 只改变由哪一侧从字节构造出对象。因此，它也改变由哪一侧需要负载的 schema。

只有在主机构造对象的地方，生成器才把负载的类型给该主机。在持有原始字节的一侧，该字段不引入负载类型的任何代码。但如果主机的其他部分用到这个类型，主机仍会得到它。被 trim 的 `string` 是唯一的例外：在切点链路上，它的编码会改变（见[被 trim 的字符串](#trimmed-strings)）。

**被 trim 的负载不可中断。** 穿过切点的是一个完整的序列化值。被截断的值会给之后解码它的主机一个损坏的对象。

**trim 与链相互独立。** 同一声明上的阶段在**所有**链路上运行。trim 只决定在它命名的链路上解包在哪里停止（[在选定的深度切开一条链](#cutting-a-chain-at-a-chosen-depth)）。

<a id="writing-a-trim-on-a-field-or-on-a-pack"></a>
### 在字段或 pack 上书写 trim

写在**字段**上时，trim 作用于该字段：

```csharp
public class RecordSnapshot {
    [ToStream<FromCamera>] public Snapshot snapshot;   // 在 FromCamera 未命名的每条链路上仍是 Snapshot
}
```

写在 **pack** 上时，切点随类型一起走。它作用于这个 pack 去到的每一处：

- 每个以该 pack 为类型的字段；
- 你单独发送该 pack 时的 pack 本身；
- 在本项目中，以及在每个导入它的项目中。

当两个条件都成立时，把 trim 写在 pack 上。第一，你从不单独发送这个负载。第二，没有任何单个字段能承载这个切点：许多字段都以它为类型，或者这些字段在你不拥有的 pack 中：

```csharp
[Zstd, ToStream<FromRouter>]        // FromRouter : IfSendingFrom<Router, RouterToLogger>
public class LogEntry {
    long   at;
    string note;
}

public class ToLogger   { string tag; LogEntry entry; }   // 列在 RouterToLogger 上
public class ToConsumer { string tag; LogEntry entry; }   // 列在 RouterToConsumer 上
```

**决定权在链路，不在类型。** agent 把 pack 级切点记录在每个以该 pack 为类型的字段上。然后它逐条链路地检查每个字段：

- `ToLogger.entry` 从 Router 到 Logger，以仍是压缩状态的原始字节传输。
- `ToConsumer.entry` 在 `RouterToConsumer` 两条链路的两端都是类型化的 `LogEntry`。它照常被压缩和解压。
  同一台主机在那里发送同样的负载，但切点命名的是 logger 链路，而不是 Router。

有时一个类型经过多条链路，而这些链路的需求不同。这时不要把 trim 写在类型上。把 trim 写在每个承载该类型的字段上。AdHoc 的协议对其文件归档就是这样做的。`FileEntry.List` 没有链，也没有 trim。每个承载它的 pack 都在自己的字段上说明该链路需要什么。

<details>
<summary>trim 可以写在哪里</summary>

agent 接受 trim 的字段和 pack 与[阶段](#transform-chains)相同，因为两者都是同一个列表的条目。唯一不同的目标是连接：连接可以携带链，但绝不能携带 trim。

| 目标                                                            | 允许 trim？                                                                                                                    |
|:----------------------------------------------------------------|:------------------------------------------------------------------------------------------------------------------------------|
| 以 pack 为类型的字段                                             | 允许                                                                                                                           |
| 裸 `Stream` 字段、以具名 `Stream` pack 为类型的字段               | 允许（[具名 Stream pack 上的 trim](#trims-on-named-stream-packs)） |
| 单个 `string` 字段                                               | 允许（[被 trim 的字符串](#trimmed-strings)） |
| 除 `File` pack 之外的任何 pack                                   | 允许                                                                                                                           |
| `File` 字段或 `File` pack                                        | 不允许。唯一的长度前缀位于所有数据之前，因此没有可以交出字节的块边界。此外，`File` 负载在两端都是原始字节                          |
| 基元类型、枚举或 Value Pack 类型的字段                            | 不允许。每种语言都就地写入它：没有供阶段使用的成帧，也没有供切点使用的边界                                                          |
| 数组、列表、`Map` 或 `Set`，以及其中的字符串                        | 不允许。把数据放进一个 pack，再 trim 这个 pack                                                                                   |
| 连接，物理的或虚拟的                                               | 不允许。见下文                                                                                                                  |
| 一个 `TYPEDEF`                                                   | agent 丢弃该 trim，不给出任何消息。见 [trim 的陷阱](#trim-pitfalls)                                                              |

</details>

**绝不写在连接上。** `Connects<>` 或 `VirtuallyConnects<>` 上的链包裹链路承载的所有数据。“端点持有原始字节，而不是对象”正是对中继的描述。写在连接接口上时，trim 无法编译：三个 trim 特性的声明只允许字段和类。但你可以把包含 trim 的 [flow](#trims-inside-flows) 应用到连接上。这时 agent 停止运行：

```
The chain on connection '…' carries a trim. A trim cuts the chain of one field or one pack; a connection chain wraps everything the link
carries, where an endpoint holding raw bytes is simply a relay. Move the trim onto the pack (or field) whose payload the endpoint should keep opaque.
```

<a id="what-the-generator-produces-on-a-cut-leg"></a>
### 生成器在切点链路上产出什么

生成器像对任何字段一样生成切点链路的类型化一侧。持有原始字节的一侧得到与 `Stream` 通道字段相同的代码（[流](#streams)）。
这段代码是一个以字段命名的方法。该方法接受所服务连接的 `Transmitter` 或 `Receiver`（即 `scope`）。它返回字节数据源或数据汇。
字节到达时，数据汇接收这些字节。套接字发送数据时，读取数据源。因此，任何一侧都不会把整个负载保存在内存中。

在 `FromStream` 端点处**发送**的主机上，pack 变成抽象的，由你提供字节。[下面的完整示例](#worked-example---a-schema-blind-recorder)中的 Recorder 在其
`ReplaySnapshot` pack 中声明了 `[FromStream<IfSendingFrom<Recorder, RecorderToViewer>>] public Snapshot snapshot;`。下面是生成器为其发送方生成的 C# 代码：

```csharp
public abstract partial class ReplaySnapshot : AdHoc.Connection.Transmitter.BytesSrc
{
    protected abstract System.IO.Stream snapshot_(AdHoc.Connection.Transmitter scope);   // 一个 Snapshot 存储的字节
    protected abstract bool _snapshot_hasValue(AdHoc.Connection.Transmitter scope);       // false：字段为 null
    …
}
```

在 `ToStream` 端点处**接收**的主机上，由你提供数据汇。例如 AdHoc 协议的字段 `Project.source`：
`[SrcZip, ToStream<IfSendingFrom<Agent, Communication>>] FileEntry.List source;`。Server 把它的 pack 实现为接口。
下面是生成器为 Server 生成的 Java 代码：

```java
public interface Agent_Project extends AdHoc.Connection.Receiver.BytesDst, … {
    // 压缩归档的去处：Server 存储它，从不解析它
    java.nio.channels.WritableByteChannel _source_(AdHoc.Connection.Receiver scope);
    …
}
```

在 Java 中，数据源是 `ReadableByteChannel`，数据汇是 `WritableByteChannel`。在 C# 中，两者都是 `System.IO.Stream`。

<a id="one-wire-form-per-host-and-direction"></a>
#### 每台主机、每个方向只有一种线上形态

一个 pack 在每台主机上有一个序列化器和一个解析器。该主机的所有连接都使用它们。trim 命名的是一条链路，这是更小的单位。
如果主机在接收某个被 trim 字段的所有链路上都以同一种形态接收它，两者就一致。

有时两者不一致：在同一台主机上、同一个方向上，该字段在一条连接上被切，在另一条连接上是普通形态。这时生成器只能生成一种形态。
另一条链路会读或写错误的字节，而且没有任何消息会显示这一点。agent 不接受这种情况。它逐条链路地显示每一处冲突：

```
The protocol description is refused: 1 trimmed field of 1 pack would need TWO different wire forms on the same host ( 1 conflict ).
```

报告末尾为每个 pack 给出三种修正办法。它使用你自己的 pack 和链路的名字：

1. 只在被 trim 的地方发送这个 pack。把它从在普通链路上列出它的集合中去掉。
2. 给每条链路自己的载体 pack。被 trim 的链路用一个带 trim 的 pack。其他链路用一个不带 trim 的副本。
3. 在主机接收这个字段的所有链路上都 trim 它。把端点加入端点集。

例如，`Recorder` 从 `Camera` 和 `Phone` 接收 `RecordSnapshot`。切点只命名了摄像头那条链路：

```csharp
interface FromCamera : IfSendingFrom<Camera, CameraToRecorder> { }
interface FromPhone  : IfSendingFrom<Phone,  PhoneToRecorder>  { }

// ✗ RecordSnapshot 在两条连接上都列出了：Recorder 会从 Camera 接收原始字节，
//   从 Phone 接收类型化的 Snapshot - 同一台主机、同一个方向上，一个字段有两种线上形态
public class RecordSnapshot { [ToStream<FromCamera>] public Snapshot snapshot; }

// ✓ 修复 3：Recorder 在两条链路上都接收原始字节
public class RecordSnapshot { [ToStream<(FromCamera, FromPhone)>] public Snapshot snapshot; }
```

这里，修复 2 是另一种可行的修正：在 `PhoneToRecorder` 上列出该 pack 的一个不带 trim 的副本。

对于不是字符串的负载，只有持有原始字节的一侧可能发生冲突。这一侧是 `ToStream` 的接收方，或 `FromStream` 的发送方。
`string` 在其切点链路的**两端**都会改变形态。因此，对字符串来说，每个切点对发送方和接收方都算数。

“存储并回放”组合的两个端点可以命名**不同的**发送主机。这样的组合本身不会造成冲突。**存储**是组合中间的主机。它在一条链路上是接收方，在另一条链路上是发送方。

<a id="trimmed-strings"></a>
### 被 trim 的字符串

被 trim 的负载可以是 `string`。各链路之间的不对称性相同。文本改变两件事：

- **成帧。** 完整的字符串在内存中，因此在第一个字节发出之前，它的长度就已知。在切点链路上，字符串以 `File`
  成帧传输：一个 varint 总长度，然后是字节。持有原始字节的一侧在负载的第一个字节之前就得到总长度。因此，它可以立即拒绝过大的字符串。
  与所有 `File` 成帧的负载一样，这个传输不可中断。
- **编码。** 在 pack 内部，字符串以 varint 编码的字符传输，因为两端都是生成的代码。在切点链路上，它以 **UTF-8**
  传输，在该链路的两端都是如此。原因是原始一侧会把字符串交给不是 AdHoc 代码的代码。例如，存储可以把它保存为 `.txt` 文件。
  来自生成器的源文本可以在到达的同时写到磁盘。

| 声明                        | 在 `E` 命名的链路上：发送方持有 | 该链路上的线上形态 | 接收方持有                 | 其余每条链路      |
|:----------------------------|:-------------------------------|:-------------------|:---------------------------|:------------------|
| `[ToStream<E>] string s;`   | `string`                       | `[totalLen][UTF-8]` | 原始 UTF-8，总长度预先已知  | 普通字符串        |
| `[FromStream<E>] string s;` | 原始 UTF-8                     | `[totalLen][UTF-8]` | 解码后的 `string`          | 普通字符串        |
| `[Stream<E, E2>] string s;` | 按链路，如上                    | `[totalLen][UTF-8]` | 按链路，如上                | 普通字符串        |

```csharp
public class RecordSubtitles {   // Camera → Recorder：存储归档它从不解码的 UTF-8 文本
    [D(+100_000), ToStream<IfSendingFrom<Camera, CameraToRecorder>>] public string subtitles;
}

public class ReplayLog {         // Recorder → Viewer：从磁盘流式读取，接收为字符串
    [D(+5_000_000), FromStream<IfSendingFrom<Recorder, RecorderToViewer>>] public string log;
}
```

AdHoc 的代码生成服务以同样的方式发送每个生成的源文件。文件的文本是一个
`[D(+5_000_000), ToStream<…>] string`。因此，接收文件的主机在 UTF-8 字节到达的同时把它们写到磁盘。

被 trim 字符串的规则：

- 字符串的普通长度上限在所有链路上都适用（[字段与类型](#fields-and-types)）：
  - 默认 255 个字符；
  - 单个字段用 `[D(+N)]`；
  - 整个项目用 `_DefaultMaxLengthOf.Strings`。

  `[S(N)]` 不适用。
- `FromStream` 字符串的接收方校验字节。非法 UTF-8（过长形式、被编码的代理项、超出 U+10FFFF 的码点）会引发异常，
  与违反 `[S(N)]` 时一样。
- `null` 字符串在所有链路上都不传输。
- 你可以给被 trim 的字符串加一条链。`[ToStream<E>, Zstd] string s;` 在切点链路上压缩 UTF-8 字节。链的输出长度在传输之前
  无法知道。因此，在该链路上，链的分块成帧取代 `File` 成帧。所有其他链路都运行同一条 Zstd 链，两端都是 `string`。

<a id="cutting-a-chain-at-a-chosen-depth"></a>
### 在选定的深度切开一条链

你可以把 trim 写在链的[阶段](#transform-chains)之间。在那里，trim 是一个标记，它设定切点的深度。
按数据流的顺序读这个列表：叶子在左，线路在右：

```csharp
[Zstd, ToStream<FromProducer>, ChaCha20] public class Event { long at; string topic; }
```

在标记命名的链路上：

- 标记**右边**（朝向线路的方向）的所有内容都运行。
- 标记**左边**的所有内容都被跳过：其他阶段和 pack 的序列化。负载以不透明字节的形态穿过这个边界。

三个 trim 的作用如下：

- `[ToStream<E>]`：当 `E` 发送时，接收方逆序运行标记右边的阶段（这里是 `ChaCha20⁻¹`），然后停下。它持有压缩后的字节。
- `[FromStream<E>]`：当 `E` 发送时，发送方在标记处注入字节。只有标记右边的阶段运行。
- `[Stream<To, From>]`：两者都做，在同一深度。

链本身不依赖切点。在标记没有命名的每条链路上，链完整运行，两端都是类型化值。如果你在链中移动标记，你改变的是被切主机
运行链的多大一部分。你永远不会改变其他链路做什么。

**位置 0 是叶子。** 位于所有阶段之前的标记在负载本身处切开。在命名的链路上，接收方运行整条逆链。它在构造对象之前
立即停下，持有普通序列化的 pack。阶段列表也可以为空。`[ToStream<E>] Payload p;` 是没有链时位置 0 处的切点：普通
序列化的负载以不透明字节穿过。这是通常的形式。本章前半部分使用这种形式。

**trim 不是变换。** 它没有角色，也没有参数。生成器不为它生成任何代码。trim：

- 不计入一个压缩器和一个加密算法的上限；
- 不属于“压缩器在加密算法之前”这条规则；
- 可以位于任何位置：两个阶段之间，或两端之一。

<a id="the-depth-decides-what-the-store-must-run"></a>
#### 深度决定存储必须运行什么

标记的位置决定切点处的主机必须实现流程的多大一部分。下表给出链为 `[Zstd, ChaCha20]` 的 pack，以及只有压缩器的链：

| 声明                                | 存储保留下什么                 | 它运行什么              | 它必须持有什么       |
|:------------------------------------|:-------------------------------|:------------------------|:---------------------|
| `[Stream<To,From>, Zstd, ChaCha20]` | 普通序列化的 pack              | 整条逆链                | 密钥和每个阶段       |
| `[Zstd, Stream<To,From>, ChaCha20]` | 压缩后的 blob                  | 仅 `ChaCha20⁻¹`         | 密钥                 |
| `[Zstd, ToStream<E>]`               | 恰是线上字节，仍是压缩的        | 什么都不运行            | 什么都不持有         |

没有任何一行需要负载的 schema。各行之间唯一的差别是存储运行链的多大一部分。第一行就是本章前半部分的普通切点，
只是写在一条链旁边。

第二行是日志代理的做法。生产者压缩一次。代理存储并提供这个压缩后的批次，从不再次压缩它。扇出时也是如此：
N 个消费者只花一次压缩的代价，而不是 N 次。代理的磁盘占用保持很小，代理也不需要压缩器或 schema。

第三行是 AdHoc 本身的上传。agent 把用户的描述文件作为
`[SrcZip, ToStream<IfSendingFrom<Agent, Communication>>] FileEntry.List source;` 发送。这里 `SrcZip` 是 flow `[Zstd]`。agent
负责压缩。Server 的接收方什么都不运行，按归档从线上到达时的样子把它存起来。在另一个方向上，`[SrcZip] FileEntry.List result;`
没有 trim。因此，agent 解压生成的代码，并持有类型化的文件条目。

![链：叶子、Zstd、ChaCha20、线路，画了三遍，切点标记在三个位置。标记在叶子处：存储运行 ChaCha20 逆和 Zstd 逆，保留普通序列化的 pack。标记在 Zstd 和 ChaCha20 之间：存储只运行 ChaCha20 逆，保留压缩后的 blob。第三行的链只有 Zstd，标记在线路一端：存储什么都不运行，保留压缩后的线上字节。标记左边的阶段是灰色的，因为在切点链路上它们被跳过。](docs/img/dev-17-trim-depth.zh-CN.svg)

为什么不用隧道或连接链来做存储？连接上的链在存储处终止：存储会解开链路承载的所有数据。
[隧道](#virtual-connections-and-relays)穿过它的中继，不留下任何可保存的东西。只有 trim 能让作为对话端点的主机
以你选择的形态保存负载。

> [!WARNING]
> 如果存储保存字节并在之后回放它们，让内置的 `[ChaCha20]` 留在切点右侧。在 pack 或字段上，内置加密算法使用发送该 pack 的
> 连接的最新会话密钥加密。它把该密钥的 id 写在密文之前。如果接收方的会话没有这个密钥，接收方丢弃整个 pack。带着
> `ChaCha20` 存下的字节是为生产者的连接密封的。另一条连接上的消费者打不开它们。此外，pack 级的
> `ChaCha20` 需要一条带密钥的连接。你事先准备密钥，并把它们加到该连接的发送器和接收器上（[加密算法的密钥](#keys-of-a-cipher)）。

切点位于 `ChaCha20` 右侧时也有同样的问题。使用这种切点时，存储按到达时的样子保存加密字节。默认情况下，这些字节
用生产者的会话密钥密封，另一条连接上的消费者会丢弃它们。存储可以用两种方式之一保存自己读不了的负载：

<details>
<summary>存储保存自己读不了的负载的两种方式</summary>

- **安置的密钥，使用内置加密算法。** 生产者和消费者共享一个密钥。它们会话中的其他密钥都没有这个密钥的 id。存储没有这个密钥。
  - 消费者把这个密钥安置在自己的连接上（[加密算法的密钥](#keys-of-a-cipher)，`Keyring.Seat`）。
  - 生产者在被存储的 pack 的 `OnSerializing` 中把这个密钥安置在自己的连接上。安置的密钥是最新的密钥，而加密算法用最新的密钥
    加密 pack。
  - 在 `OnSerialized` 中，生产者重新安置此前最新的那个密钥（在 `OnSerializing` 中取得的 `transmitter.keys.Current`）。这样，
    共享密钥不会密封随后的 pack。存储必须能读取这些 pack。

  pack 以明文给出其密钥的 id。存储保存这些字节。消费者按这个 id 找到密钥。
- **你自己的加密阶段**（[变换链](#transform-chains)）。生产者和消费者把它的密钥作为运行时注入的参数共享，位于各连接的密钥环
  之外。切点在线路一端：`[Zstd, MyCipher, Stream<To, From>]`。存储恰好保存线上字节，什么都不运行，也不持有任何密钥。

</details>

**在 `FromStream` 处注入的字节必须恰好是被跳过的阶段会生成的字节。** 生成器无法检查这一点。如果字节不同，解码会在远端
失败。

**被 trim 的字节与切点左侧的配置绑定：** 那些阶段、它们的顺序，以及它们的解码器读取的设计期参数。如果你添加一个阶段、
改变顺序或改变这样的参数，之前存储的所有数据都不再能解码。没有任何消息显示这一点，因为线上没有任何东西显示这个差异。`Zstd`
级别不是这样的参数：解码器忽略它。因此，你改变级别之后，解码器仍能读取旧数据。

把切点左侧的链当作持久化格式使用：

- 在一个 flow 中给它命名一次。AdHoc 协议用 `SrcZip` 这样做。
- 如果旧归档必须保持可读，不要编辑这个 flow。在旧 flow 旁边声明一个新 flow
  （[演进协议](#evolving-a-protocol)）。

<a id="store-and-replay-with-trims"></a>
### 用 trim 存储与回放

存储在一条链路上接收负载，在另一条链路上回放它。`[Stream<To, From>]` 用一个标记声明两个切点。因此，两个切点位于同一深度。
存储收到的字节与它回放的字节相同：`store(bytes)` 和 `replay(bytes)`。热路径上没有解码，没有重新编码，也没有转码。

如果两个方向的深度不同，存储会持有一种形态，却必须发送另一种形态。这时它必须运行两个深度之间的阶段。但更深的切点去掉的
正是这些阶段。agent 不接受这种情况。两个分开的标记总是两个位置，即使你把它们写在一起：

```csharp
[S(65_536), ToStream<FromProducer>, FromStream<FromBroker>, Zstd] Stream feed;
// ERROR: The stream chain on … puts its ToStream and FromStream trims at different depths. A store that receives one form and must
//        send another has to transform between them – which re-adds the very stages the cut removed. Put both at one depth, written as
//        a single `Stream<To, From>` marker.

[S(65_536), Stream<FromProducer, FromBroker>, Zstd] Stream feed;   // ✓ 一个标记：两个切点在同一深度
```

<a id="worked-example---a-schema-blind-recorder"></a>
#### 完整示例：一个无 schema 的录制器

有三台主机。`Camera` 生成快照，`Recorder` 存储快照，`Viewer` 显示快照。Recorder 从不需要 `Snapshot` 的 schema：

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

        // Camera → Recorder：源头带类型，存储处是原始字节
        public class RecordSnapshot
        {
            [ToStream<IfSendingFrom<Camera, CameraToRecorder>>] public Snapshot snapshot;
        }

        // Recorder → Viewer：从存储回放，在查看器处恢复类型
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

Camera 把一个类型化的 `Snapshot` 序列化一次。Recorder 把成帧的字节接收到它的代码提供的数据汇中。它保存这些字节，
不解析它们。之后，它从自己的数据源回放这些字节，不重新序列化它们。Viewer 重新构造出类型化的对象。存储从不依赖负载的
schema。因此，你可以给 `Snapshot` 增加字段，而不必修改或重新构建 Recorder。

遥测存储也以同样方式工作。它把样本保存为序列化字节，并用 `[FromStream<…>]` 提供它们。属于 Value Pack 的样本就地传输，
因为对 Value Pack 类型的字段做 trim 是错误。

在这个示例中，存储保存普通序列化的 pack。要让存储保存仍处于压缩状态的负载，把同一个切点移到链的更深处。下一个示例就是这样做的。

<a id="worked-example---a-schema-blind-log-broker"></a>
#### 完整示例：一个无 schema 的日志代理

`Producer` 发布事件，`Broker` 存储事件，`Consumer` 回放事件。代理在两条链路上都是端点。它从不是中继：

```csharp
interface FromProducer : IfSendingFrom<Producer, ProducerToBroker> { }
interface FromBroker   : IfSendingFrom<Broker,   BrokerToConsumer> { }

// 压缩存储：代理解密链路，保留 Zstd blob，永远看不到 Event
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

- **Producer → Broker。** 生产者序列化并压缩，然后为本连接加密。代理解密，把压缩字节追加到它的日志中。
- **Broker → Consumer。** 代理发送同样的字节。它们为本连接加密。消费者解密、解压，并重新构造出类型化的 `Event`。
- **任何其他链路。** 完整的链，两端都是类型化的 `Event`。

`ChaCha20` 位于切点右侧。因此，每条链路用自己连接的会话密钥加密。两条连接都需要密钥（见上面的警告）。如果你把标记移到最前，
`[Stream<FromProducer, FromBroker>, Zstd, ChaCha20]`，就又回到录制器的情形。这时代理保存普通序列化的 pack，并运行整条逆链。

两个端点命名的是**不同的**发送主机：Producer 和 Broker。因此，一个 pack 可以在它的两条链路上都被切，
而且没有主机需要[两种线上形态](#one-wire-form-per-host-and-direction)。

<a id="a-host-that-passes-bytes-straight-on"></a>
#### 一台把字节原样转发的主机

`[Stream<To, From>]` 的两半可以命名**同一条**链路。在那条链路上，发送方提供字节，接收方接收字节。两端都不从负载构造对象。
这种形式用于这样的主机：它以字节接收负载，并经由另一条连接把负载转发给存储，仍然是字节：

```csharp
interface FromProducer : IfSendingFrom<Producer, ProducerToBroker> { }
interface FromBroker   : IfSendingFrom<Broker,   BrokerToArchive> { }

public class Upload    { [Zstd, ToStream<FromProducer>]           Payload payload; }   // 代理接收压缩后的字节
public class ToArchive { [Zstd, Stream<FromBroker, FromBroker>]   Payload payload; }   // 并原样交出：字节进，字节出
```

两个切点都位于 `Zstd` 右侧。因此，代理收到的字节恰好就是它转发的字节。AdHoc 的代码生成服务以这种方式转发来自 agent 的归档。
在 agent 继续发送归档的同时，字节从一个套接字缓冲区进入另一个套接字缓冲区。

<a id="trims-on-named-stream-packs"></a>
### 具名 Stream pack 上的 trim

具名 `Stream` pack（[流](#streams)）可以携带自己的链和自己的 trim。以它为类型的字段可以添加阶段。两个列表组成一条链
（[变换链](#transform-chains)）。字段的条目更靠近叶子。pack 的条目更靠近线路。

pack 上的 trim 在字段中保持在**pack 给它的位置**。字段在 pack 选定的深度被切开。

在通道上，两端在所有情况下都持有原始字节。因此，切点只决定接收方还要运行链的多大一部分：

| pack 声明                                                               | `Frame frame;`             | `[MyStage] Frame frame;`             | 被切的主机                                                                   |
|:-----------------------------------------------------------------------|:---------------------------|:-------------------------------------|:-----------------------------------------------------------------------------|
| `[S(16_000_000), ToStream<FromRouter>, Zstd] class Frame : Stream { }` | `leaf → cut → Zstd → wire` | `leaf → MyStage → cut → Zstd → wire` | 运行 `Zstd⁻¹`，然后停下。它保存字段的阶段生成的字节                            |
| `[S(16_000_000), Zstd, ToStream<FromRouter>] class Frame : Stream { }` | `leaf → Zstd → cut → wire` | `leaf → MyStage → Zstd → cut → wire` | 什么都不运行。它保存压缩后的线上字节                                          |

（`MyStage` 是你声明的自定义阶段的一个例子。见[变换链](#transform-chains)。）

这带来三个结果：

- **pack 叶子处的切点对普通通道没有作用。** 第 1 行如果没有字段阶段，主机得到的原始字节与没有 trim 时相同。
  在这两种情况下，主机都运行整条逆链。在通道上，只有当 trim 使某些阶段不运行时，它才有用，如第 2 行。
- **字段上的阶段从不在继承来的切点之后运行。** 字段的条目排在整个继承块的左侧。因此，它们总是位于被跳过的一侧。
  如果某个阶段必须在切点之后运行，把它放在 pack 上，写在标记右侧。
- **切点使字段在 trim 命名的链路上变得有方向性。** 结果与你把标记直接写在字段上相同。

`File` pack 不向以它为类型的字段传递任何东西：它不能携带阶段，也不能携带 trim。要切开或变换一个通道，继承 `Stream`。

<a id="trims-inside-flows"></a>
### flow 内部的 trim

[flow](#transform-chains) 是你声明为 `StreamFlowAttribute` 的可复用链。一个 flow 可以包含一个 trim。这个 trim
就地展开，并保持 flow 给它的位置。因此，应用这个 flow 得到的链与你自己写出它的条目时相同：

```csharp
[Zstd(6), ToStream<FromProducer>, ChaCha20]
public class StoreCompressed : StreamFlowAttribute { }

[StoreCompressed] Payload payload;
//  →  leaf → Zstd(6) → |cut ToStream(Producer@ProducerToBroker)| → ChaCha20 → wire
```

只含阶段的 flow 是中性的局部变换。你可以在任何地方应用它。含 trim 的 flow 还携带一个路由决定：

- flow 的每次应用都在 flow 命名的端点上被切。
- 每个使用该 flow 的字段或 pack 都在那些链路上变得有方向性。

当这个 flow *就是*一条存储并回放路径的流程时，这是正确的。但如果你把它当作通用链使用，它会把不相关的负载绑定到那些端点上。
更好的做法是在应用处写 trim，让 flow 只包含阶段。

agent 在展开之后、在扁平的列表上检查链的规则。因此，flow 的 trim 会与你写在它旁边的 trim 冲突：

```csharp
[StoreCompressed, ToStream<FromProducer>] Payload payload;
// ERROR: The stream chain on …payload cuts the receiving side twice. At most one ToStream trim per chain – one payload cannot be
//        handed over at two depths at once.
```

具名 `Stream` pack 上也发生同样的展开。以该 pack 为类型的字段继承 flow 的所有条目，包括 trim 和它的位置。

<a id="trims-across-imported-projects"></a>
### 跨导入项目的 trim

trim 是你写它的那个声明的一部分。因此，当你[导入一个项目](#reusing-descriptions)时，trim 随 pack 或字段一起到来。你不必再次声明它。导入只能改变一件事：trim 命名的链路是否仍然存在。

`IfSendingFrom<host, connection>` 的两半都在**组合后的**项目中解析：根描述及其扩展的所有内容。因此，trim 可以在扩展本身声明的连接上命名一个导入的主机：

```csharp
// Recording.cs - 上面录制器示例的项目
// RecordingWithArchive.cs
public interface RecordingWithArchive : Recording
{
    /// <see cref="InJAVA"/>
    struct Archive : Host { }                                    // 一台新主机

    interface CameraToArchive : Connects<Camera, Archive>       // Camera 是导入的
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

你以同样方式在已发布的协议之上构建后端。它是一个扩展，其中的 trim 在一条虚拟连接上命名导入的主机。扩展声明这条连接，trim 通过一个命名端点集命名它。

永远不会触发的切点是错误。导入的 pack 可能带有一个 trim，它命名的连接不在导入它的项目中。你必须把这样的 pack 从组合中去掉：agent 不会忽略它。

**修改器为你不拥有的 pack 重新声明切点。** 带特性的 `Modify<TargetPack>` 替换目标的整个特性集：链和 trim 一起替换。因此，扩展在一处给出深度和链路。用这种方法在原作者不知道的链路上切开导入的 pack。如果多个修改器修改同一个目标，哪个修改器生效见[复用描述](#reusing-descriptions)。

这样替换之后，存储仍然注入它保存的字节。它没有解析这些字节，也没有再次压缩它们。因此，新的链必须重新声明你的存储已经持有的格式。保持切点左侧的阶段不变，因为线上不会显示差异。

连接修改器可以替换连接的链。但连接绝不接受 trim（见[给不属于你的 pack 或连接加链](#chaining-a-pack-or-a-connection-you-do-not-own)）。

<a id="what-the-agent-reports-about-trims"></a>
### agent 报告的 trim 信息

agent 为每个被切开的字段记录一行日志。这一行以 `Host@Connection` 的形式给出该字段被切开的链路：

```
cut field com.example.recording.Recording.RecordSnapshot.snapshot: ToStream[Camera@CameraToRecorder] FromStream[]
```

agent 还为每条链记录一行，按声明的顺序。切点位于你写它的位置：

```
stream chain on …payload (line 42): leaf -> Zstd(level=6)[compression] -> |cut ToStream(Producer@ProducerToBroker)| -> wire  =>  container #3
```

如果切点在错误的链路上触发，你首先会在这些行中看到。

另有两条诊断只与 trim 有关：

- 如果只是负载的空值位使负载对 Value pack 来说过大，被 trim 的字段会得到一条警告。这个字段的成帧比传输它本身的代价更高：
  `The trimmed field '…' (line …) hands over '…', which is small enough to be a Value pack – streaming it costs more than transmitting it.`
- agent 拒绝派生自 `StreamTrimAttribute` 的类。不支持自定义 trim：
  `'…' derives from StreamTrimAttribute but is not one of the recognized trim markers (ToStream<E>, FromStream<E>, Stream<To, From>) … Custom trims are not supported.`

有两条链规则与 trim 有关。关于链的章节描述了它们（[变换链](#transform-chains)）：

- 如果链包含 trim，这条链中任何阶段都不能命名为 `ToStream` 或 `FromStream`。
- 包含 trim 的链保留其压缩，在短 pack 上也是如此。

<a id="trim-pitfalls"></a>
### trim 的陷阱

本节中的陷阱都不会让运行停止。每个陷阱都在之后才显现：某个字段没有被切开，或者字节无法解码。示例使用上文录制器和代理示例中的端点。

**`TYPEDEF` 静默丢弃 trim。** `TYPEDEF` 把它的类型和上限传给字段，但不传 trim，也不传链。该字段成为普通的嵌套 pack。要复用切点，使用 flow 或具名 `Stream` pack。绝不要为此使用别名（[字段与类型](#fields-and-types)）。

```csharp
class CameraSnapshot { [ToStream<FromCamera>] Snapshot TYPEDEF; }                 // ✗ 别名丢弃了这个 trim:
public class RecordSnapshot { public CameraSnapshot snapshot; }                   //   每条链路上都是类型化的 Snapshot

public class RecordSnapshot { [ToStream<FromCamera>] public Snapshot snapshot; }  // ✓ trim 写在字段本身上
```

**改变切点左侧的阶段会静默破坏已存储的数据。** 见
[深度决定存储必须运行什么](#the-depth-decides-what-the-store-must-run)。

```csharp
[Zstd, Stream<FromProducer, FromBroker>, ChaCha20]         public class Event { /* ... */ }   // 代理保存 Zstd blob
[Zstd, Base64, Stream<FromProducer, FromBroker>, ChaCha20] public class Event { /* ... */ }   // ✗ 之前存储的 blob 没有
                                                                                             //   Base64：回放时无法解码
```

**没有任何东西检查在 `FromStream` 处注入的字节。** 如果它们与被跳过的阶段不一致，解码会在远端失败。对于 `[Zstd, FromStream<FromBroker>] Payload payload;`，Broker 必须给出经 Zstd 压缩的序列化 `Payload`。普通序列化的 pack 会在消费者的 `Zstd⁻¹` 处失败。

**位于回放切点左侧的内置 `ChaCha20`** 会为一条连接密封存储的字节。

```csharp
[Zstd, ChaCha20, Stream<FromProducer, FromBroker>] public class Event { /* ... */ }   // ✗ 存储时已为 ProducerToBroker 密封：
                                                                                     //   Consumer 会丢弃它们
[Zstd, Stream<FromProducer, FromBroker>, ChaCha20] public class Event { /* ... */ }   // ✓ 每条链路用自己的密钥加密
```

**带 trim 的 flow 把每次使用绑定**到它的端点上。如果你把 [flow 内部的 trim](#trims-inside-flows) 中的 `StoreCompressed` flow 应用到一个不相关的字段上，它也会切开那个字段：

```csharp
public class Audit { [StoreCompressed] Report report; }   // ✗ 本意是"压缩并加密",
                                                          //   但在 FromProducer 命名的链路上，接收方现在拿到的是原始字节
```

<a id="trim-rules-at-a-glance"></a>
### trim 规则一览

| 规则              | 细节                                                                                                                                                                                                     |
|:------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 形式              | 字段或 pack 上的 `[ToStream<E>]`、`[FromStream<E>]`、`[Stream<To, From>]`。不支持自定义 trim。                                                                                               |
| 端点参数          | `IfSendingFrom<Host, Connection>`、命名端点、命名端点集，或它们的元组。所有其他写法都是错误。                                                                                                |
| 链路              | 一个端点命名一条链路。反向链路和所有其他链路保持类型化形式。在同一类型的两台主机之间，一个端点命名两条链路。                                                                                   |
| 解析              | 在组合后的项目中解析。如果某个元素的主机不是其连接的一方，agent 跳过该元素并给出警告。没有可用端点是错误。                                                                                    |
| 位置              | 在命名的链路上，标记右侧的阶段运行，标记左侧的阶段被跳过。列表可以为空（叶子处的切点）。在所有其他链路上，整条链运行。                                                                        |
| 数量              | flow 展开后，每条链至多一个 `ToStream` 和一个 `FromStream`。两者必须位于同一深度，写成一个 `Stream<To, From>`。                                                                                  |
| 角色              | 无：没有参数，没有生成的代码。不计入一个压缩器和一个加密算法的上限，也不属于“压缩器在加密算法之前”这条规则。                                                                                  |
| 目标              | pack 类型的字段、`Stream` 字段、单个 `string` 字段、除 `File` 外的任何 pack。绝不用于 `File`、基元类型、枚举或 Value Pack 类型的字段，也不用于集合字段。绝不用于连接，无论物理还是虚拟，无论有没有修改器。 |
| pack 级 trim      | 作用于每个以该 pack 为类型的字段，以及你单独发送的该 pack。每个字段只在命名的链路上被切开。                                                                                                    |
| 线上              | 对 pack 负载，所有链路上的字节相同。被 trim 的 `string` 在其切点链路上以 `File` 成帧的 UTF-8 传输，在其他链路上以普通字符串传输。                                                            |
| 字符串            | 所有链路上都适用字符串的长度上限（`[D(+N)]`，默认 255）。不用 `[S(N)]`。非法 UTF-8 引发异常。`null` 不传输。                                                                                |
| 可中断性          | 你不能中断被 trim 的传输。                                                                                                                                                                     |
| 主机              | 对每个被 trim 的字段，每台主机、每个方向只有一种线上形态。冲突是错误。                                                                                                                        |
| Flows             | 一个 flow 可以包含一个 trim。这个 trim 就地展开，并把 flow 的每次应用绑定到它的端点上。                                                                                                        |
| `TYPEDEF`         | 不携带 trim，也不携带链。agent 静默丢弃两者。                                                                                                                                                  |
| 导入              | trim 随其声明一起走。带特性的 `Modify<Pack>` 替换该 pack 的链和 trim。                                                                                                                         |
| 持久化格式        | 存储的被 trim 字节只在切点左侧的阶段、顺序和设计期参数完全相同时才有效。                                                                                                                      |

---

<a id="virtual-connections-and-relays"></a>
## 虚拟连接与中继

*模型：项目 → 主机 → **连接：虚拟的，由 PATH 上的中继主机承载** → Actor → 状态 → pack → 分块隧道中的字节*

**虚拟连接**连接两台没有直接链路的主机。这两台主机的工作方式如同直接相连。它们使用的 pack、Actor 和状态机与任何[连接](#connections)上相同。但它们的字节实际上穿过一台或多台**中继主机**。

一条虚拟连接在其两台主机之间的字节就是一条**隧道**。每台中继主机上生成的 **Relay** 转发隧道，不解码它。

典型场景：

- 浏览器仪表盘与后端服务器，服务器只能通过网关访问，
- 位于 NAT 之后的设备，只能通过会合代理访问，
- 传感器，它的字节必须经过汇聚层。

简单的桥接让中间主机反序列化每个入站 pack，再在出站连接上重新序列化它。这有三项成本：

- 对数据做两次完整遍历，
- 一个与 pack 一样大的堆对象，
- 中间主机依赖一个它不拥有的 schema。pack 每次变更之后，你都必须重新构建中间主机。

中继没有这些成本：

- 它转发隧道字节，**不解码、不放进缓冲区，也不知道它们的结构**。
- 它以**恒定内存**在两条连接之间搬运任意大小的载荷。
- 穿过它的 pack 变化时，你不必重新构建它。

> [!NOTE]
> 本章用到另外三章：
>
> - [流](#streams)的分块成帧：`[len][data]…[0]`、2 字节块长度、用 `0xFFFF`（`ABORT`）把流作为 void 结束，
>   每块不超过 `0xFFFE` 字节，
> - [变换链](#transform-chains)：压缩与加密，
> - [连接](#connections)：`External`/`Internal`、连接事件与关闭种类。

<a id="declaring-a-virtual-connection"></a>
### 声明虚拟连接

像普通连接一样声明虚拟连接，但用 `VirtuallyConnects` 代替 `Connects`。Meta.cs 中的声明如下：

```csharp
public interface VirtuallyConnects<L, R, PATH> : Connects<L, R>
    where L : struct, Host
    where R : struct, Host
{
    int  MaxTunnels          => 256;            // 路径上一次可同时多路复用多少条隧道
    uint MaxStream_KiloBytes => uint.MaxValue;  // 一条隧道可承载的最大流，以 KiB 计
}
```

- **`L`、`R`**：两个逻辑端点。它们是工作方式如同直接相连的两台主机。`L` 和 `R` 可以是同一类型。这时有该类型的两台主机。
  它们各自发送并接收连接的所有 pack，与物理的 `Connects<A, A>` 一样（[连接](#connections)）。
- **`PATH`**：字节实际经过的中继主机。单跳时写一台主机。多跳时写一个 C# 元组 `(H1, H2, …)`。C# 对 `PATH` 没有约束。
  由 AdHocAgent 检查它（[AdHocAgent 如何找到路由](#how-the-agent-finds-the-route)）。

`VirtuallyConnects<L, R, PATH>` 扩展了 `Connects<L, R>`。因此，凡是接受连接的地方，都可以使用虚拟连接：

- 它可以作为连接接口的第一个基接口。
- [trim](#trims) 的端点 `IfSendingFrom<Host, Connection>` 可以命名它。
- 它计入[一对主机至多有一条虚拟连接](#connections)的规则。

一个实际示例：观看端在服务器上订阅事件。观看端只能通过中枢访问服务器。

```csharp
///<see cref = 'InJAVA'/>
///<see cref = 'InCS'/>
///<see cref = 'InTS'/>
struct Server : Host { }

/// Viewer 与 Server 之间的中继。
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

interface HubToServer : Connects<Hub, Server>      // 物理链路
{
    [_____lr_____<Beat>]
    struct One { }
}

interface ViewerToHub : Connects<Viewer, Hub>      // 物理链路
{
    [_____lr_____<Beat>]
    struct One { }
}

// 一条经由穿过 Hub 的隧道的连接：Viewer 在 Server 上订阅
interface ViewerToServer : VirtuallyConnects<Viewer, Server, Hub>
{
    [Idle(120)] // 一个租约：Viewer 用 WatchSub 续租；不告而别的 Viewer 会被释放
    [Grouped]   // Server 收集它所有 Hub 下所有 Viewer 的订阅，把一个事件发给它们全部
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

现在 `Viewer` 和 `Server` 共享一条连接。但每个字节都走 `ViewerToHub` 和 `HubToServer` 这两条物理链路，并由 `Hub` 中继。该 Actor、它的状态、截止时间和分组的工作方式与物理连接上完全一致（[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)）。虚拟连接的主体也可以声明 `Resumable<HOST, PACKS>` 以获得保证送达（[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)）。

![排成一行的三台主机：Viewer、Hub、Server。实线箭头是物理链路 ViewerToHub 和 HubToServer。上方的虚线弧是从 Viewer 到 Server 的虚拟连接 ViewerToServer。在中继主机 Hub 下方，面板显示生成器放在那里的内容：在每条物理链路的接收器上，每条虚拟连接一个 relay 字段，以及一个 Provider 类。这个类的 Tunneling 区域把 tunnel_id 映射到出站连接。在端点 Viewer 和 Server 下方，面板显示承载连接及其 tunnels 表、rx 和 tx 解复用以及发送函数。面板还显示 Tunnel 和 Tunnel end 区域，以及虚拟连接的 Connection 类。这个类构建在 Tunnel.EndPoint 之上，运行 Actor、pack 和链。](docs/img/dev-18-tunnel-roles.zh-CN.svg)

<a id="tunnel-only-and-structured-virtual-connections"></a>
### 纯隧道与结构化虚拟连接

生成器生成的代码取决于 `VirtuallyConnects` 接口的主体：

| 主体                                                  | 在 `L` 和 `R` 上生成                                             | 在每台 `PATH` 主机上生成      | 穿过隧道的内容                                                             |
|:------------------------------------------------------|:-----------------------------------------------------------------|:------------------------------|:---------------------------------------------------------------------------|
| 空 `{ }`                                              | 隧道端点 API：端点交换原始的不透明字节                            | 一个 `Relay`                  | 中继和生成的代码都不知晓其结构的原始字节                                   |
| Actor、分支、pack，声明方式与 `Connects` 中相同       | 完整连接：pack、Actor、状态机                                     | 一个 `Relay`                  | 该连接序列化后的 pack                                                      |

**空主体只有隧道。** 生成器只生成传输层。当 `L` 和 `R` 只需要 AdHoc 搬运字节时，使用空主体。例如，`L` 和 `R` 使用自己的成帧，或者发送外部协议：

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

interface DeviceTunnel : VirtuallyConnects<Device, Cloud, Broker> { }   // Device ↔ Cloud 之间的原始字节通道
```

连接必须至少有一个 Actor，该 Actor 至少有一个状态。但这条规则只适用于物理连接。因此，空主体是合法的。

这种隧道的一端如何发送和接收：

- 要发送一个流，它在承载连接上调用 `send_<Tunnel>( src, tunnel_id )`。
- 它把每个流收进一个数据汇。`_Allocator` 的生产者 `new_<Tunnel>` 按流到来的连接给出这个数据汇。
  这与流 pack 的数据汇相同（[运行时的通道](#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream)）。
- 当源端作废了流，或中继应答“没有任何连接服务该隧道”时，流以残缺结束。承载连接继续工作。

在 Python 中：

```python
class Sink:
    def __init__( self ): self.got = bytearray( )
    def write( self, view ): self.got += view   # 视图只在调用期间有效
    def flush( self ): ...                       # 流完整到达
    def close( self ): ...                       # 流结束，无论完整或残缺

DeviceToBroker.new_DeviceTunnel( lambda connection: Sink( ) )   # None - 丢弃字节
connection.send_DeviceTunnel( b"bytes", tunnel_id )            # 或带 readinto( view ) / read( n ) 的对象，在发送线程上读取
```

**非空主体是一条穿过隧道的普通端到端连接。** 隧道是它下面的传输层。端点使用完整协议。中继把它作为不透明字节搬运，从不解析它，与纯隧道连接完全一样。上面的 `ViewerToServer` 就是这一种。

<a id="how-the-agent-finds-the-route"></a>
### AdHocAgent 如何找到路由

`PATH` 以**任意顺序**列出中间主机。AdHocAgent 根据物理 `Connects<>` 连接的图重建严格路由 `L → … → R`。它寻找唯一的一条链：从 `L` 出发，到 `R` 结束，沿物理链路恰好经过每台列出的主机一次。例如，如果 `A → B → C → D` 是经过这些主机的唯一物理链，那么 `VirtuallyConnects<A, D, (C, B)>` 和 `VirtuallyConnects<A, D, (B, C)>` 声明的是同一条隧道。

一个实际示例，有两跳、结构化主体和单条隧道：

```csharp
// 物理链路：Connects<XProducer, ZRouter>, Connects<ZRouter, ZAuditor>, Connects<ZAuditor, WSink>
[Zstd(6), ChaCha20]
interface Producer__Sink_Structured : VirtuallyConnects<XProducer, WSink, (ZRouter, ZAuditor)>
{
    int VirtuallyConnects<XProducer, WSink, (ZRouter, ZAuditor)>.MaxTunnels          => 1;       // 线上没有 tunnel_id
    uint VirtuallyConnects<XProducer, WSink, (ZRouter, ZAuditor)>.MaxStream_KiloBytes => 64000;

    [_____lr_____<(EndpointFormsPack, DateTimeOptimizationPack)>]
    struct Exchange { }
}
```

`(ZAuditor, ZRouter)` 声明的是完全相同的隧道。`ZRouter` 和 `ZAuditor` 各得到一个 Relay，两个 Relay 前后串成一条链。两个中继对隧道内部的连接一无所知。`PATH` 必须命名路由上的每个中继：

```csharp
VirtuallyConnects<XProducer, WSink, (ZRouter, ZAuditor)>   // ✓ 两端之间的每台主机
VirtuallyConnects<XProducer, WSink, (ZAuditor, ZRouter)>   // ✓ 同一条隧道：顺序随意
VirtuallyConnects<XProducer, WSink, ZRouter>               // ✗ "cannot be routed"：ZRouter 没有通往 WSink 的物理链路
```

路由的规则：

- 路由只使用**物理**链路。虚拟连接不能穿过另一条虚拟连接。
- 路由不经过不在 `PATH` 中的主机，即使有物理链路经过该主机。
- 作为主机修饰符（`Modify<Host>`）的 `PATH` 项代表它所修饰的主机。

如果声明违反了下表中的某条规则，AdHocAgent 会停止本次运行：

| 规则                                                                         | AdHocAgent 的提示                                                                                                                                                                      |
|:-----------------------------------------------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 每一跳 `L → PATH₁ → … → R` 都是真实存在的物理 `Connects<>`                   | `The virtual connection … cannot be routed`，随后列出这些主机之间实际存在的物理链路                                                                                                    |
| 至少一台中间主机                                                             | `… has an empty PATH. At least one intermediate host is required.`                                                                                                                     |
| 每个 `PATH` 元素都是项目中声明的主机                                         | `… lists … in PATH, but that is not a host. PATH names the relay hosts the tunnelled bytes physically pass through: every element has to be a struct : Host declared in this project.` |
| 有重复主机类型的路由：按声明顺序，每两个相邻者之间都有物理 `Connects<>` 相连 | `The virtual connection … cannot be routed` 和 `no physical Connects<> joins … and …` |
| 由不同主机组成的路由是唯一的                                                 | `The virtual connection … is ambiguous`，随后列出两条路由。请修改 `PATH` 或拓扑。                                                                                                     |
| 没有其他虚拟连接以任一顺序连接 `L` 和 `R`                                    | `The hosts … and … are joined by more than one virtual connection: …`（[连接](#connections)） |

同一对主机之间的并行对话走同一条虚拟连接。不要为它们再声明一条虚拟连接。请增大 `MaxTunnels`。

<a id="a-host-type-at-several-places-of-the-route"></a>
#### 路由上多处出现的同一主机类型

你可以在 `L, PATH…, R` 中多次写出同一个主机类型。这时它代表路由上多个位置的该类型主机。这些是不同的主机，而不是环。AdHocAgent 按声明顺序采用这样的路由。每两个相邻者的类型之间都需要一条物理 `Connects<>`：

```csharp
// 一种主机类型：一个参与者为另外两个中继，同时自己也是一端
interface Link    : Connects<Participant, Participant> { [_____lr_____<Hello>] struct Start { } }
interface Relayed : VirtuallyConnects<Participant, Participant, Participant> { /* ... */ }

// 联邦：两个参与者经由它们的节点，或经由两个节点
interface ToNode  : Connects<Participant, Node> { /* ... */ }
interface Peering : Connects<Node, Node> { /* ... */ }
interface Chat    : VirtuallyConnects<Participant, Participant, (Node, Node)> { /* ... */ }
```

中继把隧道发往它在路由上的一条链路：由它的路由器按 `tunnel_id` 选择的那条链路。例如，`Node` 把一个参与者的帧送往两处之一：

- 同一节点的另一个参与者（再次走 `ToNode`），
- 另一个节点（`Peering`）。

一台主机可以在一条链路上中继某类隧道，同时又是其中一些隧道的一端。例如 `Link` 上的 `Participant`。这样的主机说明哪些隧道在本机结束：它的路由器对这些隧道返回 `dst.here()`（[中继主机上：Relay 及其路由器](#on-a-relay-host-the-relay-and-its-router)）。

<a id="maxtunnels-and-maxstream_kilobytes"></a>
### MaxTunnels 与 MaxStream_KiloBytes

| 属性                  | 默认值                      | 含义                                                                                                                                                                                                                                                                                                                                                                     |
|:----------------------|:----------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `MaxTunnels`          | `256`                       | 路径上同时多路复用的独立隧道的最大数量。它决定线上 `tunnel_id` 路由键的宽度。`1` 表示没有 `tunnel_id`（一条隧道）。更大的值给出 1 到 4 字节的小端键：字节数是 `MaxTunnels - 1` 所需的字节数。2 到 256 为 1 字节，257 到 65 536 为 2 字节。最小值为 1。 |
| `MaxStream_KiloBytes` | `uint.MaxValue`（无上限） | 一条隧道可承载的最大流，以 KiB 计。它对隧道的作用与流字段上 `[S(N)]` 的作用相同。                                                                                                                                                                                                      |

要修改某个值，在接口主体中再次声明该属性。使用简写形式或显式接口实现：

```csharp
// 两者取其一，不可兼得：一对主机只能由一条虚拟连接相连
interface DeviceLink : VirtuallyConnects<Device, Cloud, Broker>
{
    int  MaxTunnels          => 1;       // 一条专用隧道：线上没有 tunnel_id
    uint MaxStream_KiloBytes => 4_096;   // 每个经隧道的流最大 4 MiB
}

interface DeviceLinks : VirtuallyConnects<Device, Cloud, Broker>
{
    int  VirtuallyConnects<Device, Cloud, Broker>.MaxTunnels          => 512;
    uint VirtuallyConnects<Device, Cloud, Broker>.MaxStream_KiloBytes => 100_000;
}
```

当 `MaxTunnels => 1` 时，虚拟连接是其承载连接的一个成员 `connection.<V>`。它没有隧道 ID，也没有工厂（[端点主机上：承载连接](#on-an-endpoint-host-the-carrier)）。

AdHocAgent 按名称找到该属性。只有当值是编译期常量时，它才使用这个值。如果表达式不是常量，AdHocAgent 忽略它，不显示任何消息，默认值保留。如果某个属性看似无效，请检查是否有这个错误：

```csharp
int MaxTunnels => 1 << 10;                           // ✓ 常量表达式：1024 条隧道，2 字节的 tunnel_id
int MaxTunnels => Environment.ProcessorCount * 64;   // ✗ 不是常量：被一声不响地跳过，MaxTunnels 仍为 256
```

如果 `MaxTunnels` 小于 1，AdHocAgent 会停止本次运行：
`The virtual connection … (…) sets MaxTunnels to …: it has to be 1 or more.`

<a id="the-tunnel-on-the-wire"></a>
### 线上的隧道

生成的代码为隧道生成帧。你的代码从不做这件事。帧对你意味着：

- **一帧携带完整的 pack。** 虚拟连接已就绪的 pack 作为一帧一起发出，即一个**突发**。
  突发只在两个 pack 之间结束。其他隧道的帧和物理连接自己的 pack 穿插在突发之间。
  如果帧在途中丢失，远端丢失的是完整的 pack，绝不是 pack 的一部分。
- **虚拟连接的线路 ID 表明这些字节是帧而不是 pack。** 虚拟连接从与可传输 pack 相同的池中得到一个持久 ID。
  [编号表](#numbers-tables)在 `connections` 一节中把这个 ID 记录在虚拟连接的名称之后（例如 `<see cref='ViewerToServer'/>ā 124`）。
  关于编号表的那一章还说明了另外两件事：
  - 这种 ID 与某个 pack 的 ID 相同时会发生什么（AdHocAgent 给出新编号并显示警告），
  - 为什么当你手工重命名虚拟连接、而不是使用 IDE 的重命名功能时，AdHocAgent 会停止运行。
    在你改正名称之前，运行一直停止。
- **一帧的开销是 `tunnel_id`**：按 `MaxTunnels` 的设定为 1 到 4 字节。`MaxTunnels => 1` 时没有开销。
- **主体按流分块**（[流](#streams)）。如果帧以 `ABORT`（`0xFFFF`）代替终止符结尾，
  它就结束隧道（[关闭隧道](#closing-a-tunnel)）。

![顶行：一个隧道帧的字节。首先是虚拟连接的线路 ID。然后是 0 到 4 字节的小端 tunnel_id，MaxTunnels 为 1 时不存在。然后是若干块：每块有 2 字节长度和不超过 0xFFFE 字节的数据。然后是 0x0000 终止符。第二行：结束隧道的帧，用 ABORT 0xFFFF 代替终止符，以及裸形式：线路 ID、tunnel_id、ABORT。底行：中继生成新的帧。入站流在套接字读取结束的位置被切成若干区域。源端的块头在区域内被标记为空洞。在出站流中，中继写入新的线路 ID 和 tunnel_id。然后它把每个区域作为独立的一块写入，跨过空洞。每个区域因此增加 2 字节。](docs/img/dev-18-tunnel-frame.zh-CN.svg)

<a id="what-the-generator-produces-for-a-tunnel"></a>
### 生成器为隧道产出什么

一个 `VirtuallyConnects` 声明产生三样东西：

- 生成器在每台 `PATH` 主机上放置一个中继，
- 生成器在 `L` 和 `R` 上放置端点代码，
- AdHocAgent 在编号表中为虚拟连接分配线路 ID。

<a id="on-a-relay-host-the-relay-and-its-router"></a>
#### 中继主机上：Relay 及其路由器

隧道可以从若干条物理链路到达。在每条这样的链路的接收器上，中继主机得到两样东西：

- 它中继的每条虚拟连接一个 `Relay`，放在以该虚拟连接的线路 ID 命名的字段中，
- 一个以该虚拟连接命名的路由器类。

接收器按线路 ID 找到每个隧道帧，把它交给中继，而不是交给反序列化器。

下面是生成器为[观看端示例](#declaring-a-virtual-connection)中的 `Hub`（命名空间 `com.example`）生成的 C# 代码。它处理从 `ViewerToHub` 到来、经 `HubToServer` 送出的帧，线路 ID 为 124（节选）：

```csharp
class Provider_ViewerToServer_External : Connection.Tunnel.Relay.OutboundSrc
{
    public Connection.External? outbound(Connection.Tunnel.Relay dst, int tunnel_id)
    {
        Connection.External? ret =

        //在 #region 内提供逻辑，返回服务于隧道 'ViewerToServer' 的 'HubToServer' 的 `External` 部分，
        //当没有活跃连接服务它时返回 null -- 中继随后丢弃该数据包。
        //必要时使用 org.unirail.Network.TCP.GetConnection()。
        //重要：以 'if(false)' 行结束你的代码，以解除陷阱。
#region> Tunneling
            HubToServer.Connection.one.ext_connection;        // 你的代码：服务于 tunnel_id 的连接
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

// 在接收器按 pack id 的分发中：
case 124:
    return relay124.Init(_id, 1, 1, connection.ext_connection, Provider_ViewerToServer_External.one);
```

`outbound` 的契约：

- 你在 **`Tunneling`** 区域中的代码返回服务于 `tunnel_id` 的连接的 `External`。这是隧道的对侧链路。如果没有活跃连接服务它（已关闭、正在关闭、从未连接），你的代码返回 `null`。你的代码还可以给 `dst.tunnel_id` 写入新值，为出站流设置新的键。
- 生成的尾部代码把中继放入该连接的发送器队列（`sending_put`）。在两种情况下，中继读出该帧的主体并丢弃它：
  - 你的代码返回 `null`，
  - 队列拒绝了中继（队列已满，或连接正在关闭）。

  入站连接继续工作。两种情况都是设计好的结果，而不是错误。不要用后备连接去“修复”`null`。
- 有时中继有选择：它的主机位于路由上的多个位置（[路由上多处出现的同一主机类型](#a-host-type-at-several-places-of-the-route)）。这时返回生成的注释列出的某条链路上的连接（“on a connection of ToNode or Peering”）。尾部代码按返回连接的类型把帧放入队列。
- 如果本主机在这条链路上也是这些隧道的一端，注释会告诉你。对在本主机结束的隧道，返回 `dst.here()`。这样它的帧送往本主机在入站连接上的隧道一端。它们像一端的帧那样送到那里（`Tunnel` 和 `Tunnel end` 区域）。不要修改 `dst.tunnel_id`：该端按源端发送的 id 认识这条隧道。
- 如果本主机自己打开这样的隧道，它必须使用它的路由器留给自己的号码（`Tunnel.of( MY_ID, link )`）。它不能使用链路上那台主机的号码。原因：那台主机用收到的号码应答。如果用那台主机的号码，路由器会把应答送回给那台主机（[连接同一类型的两台主机](#connecting-two-hosts-of-one-type)）。

```csharp
ends.ContainsKey( dst ) || tunnel_id == MY_ID ? dst.here() : route( dst, tunnel_id );   // ✓ 在这里结束，或继续转发
if( false )
```
- `tunnel_id` 是你的应用的路由键，而不是连接的 ID
  （[Relay：中继主机上的运行时原语](#relay-the-runtime-primitive-on-a-relay-host)）。
- 如果区域为空，代码会抛出上面的 `NotImplementedException`。要解除这个陷阱，按生成的注释所说，以 `if( false )` 结束你的代码（[部署与智能合并](#deployment-and-smart-merge)描述了这些区域）。在 TypeScript 和 Go 中，区域改为给 `ret` 赋值，并以 `alarm = false` 结束。
- 路由器没有状态。一个实例 `one` 服务该方向的所有中继。

<details>
<summary>其他语言中的路由器</summary>

其他语言保持同样的契约和同样的 `Tunneling` 区域。如果区域为空，该语言的陷阱会让主机停止。每种陷阱都带有文本“Provide … logic returning … inside … region”：

| 语言       | 陷阱                     |
|:-----------|:-------------------------|
| Java       | `RuntimeException`       |
| TypeScript | `Error`                  |
| Dart       | `StateError`             |
| Go、Rust   | `panic`                  |
| C++        | `std::logic_error`       |
| Swift      | `org.unirail.AdHoc.panic`|
| C          | `adhoc·panic`            |

- **C。** 来自连接 `C` 的隧道 `V` 的路由是函数 `gen·<C>·route_<V>`。`Tunneling` 区域位于这个函数的顶部。从另一种语言驱动 C 代码的程序改用 `gen·<C>·route_<V>·set_hook( hook )` 设置路由。`hook( tunnel_id )` 返回远侧链路上服务该隧道的连接。这是一个新引用，由路由释放它。如果 `hook` 返回 `NULL`，中继丢弃该帧。如果区域为空且没有 hook，路由调用 `adhoc·panic`，就像其他语言中的 `noCustomCodeAlarm` 那样。
- **Python。** 你在 Python 中用 `<Carrier>.Relay.<Tunnel>.route( handler )` 设置路由：
  - `<Carrier>` 是隧道来源连接的模块。
  - `handler( tunnel_id )` 返回服务该隧道的 `<FarCarrier>.Connection`，或返回 `None`。
  - `route( None )` 移除处理器。
  - 处理器在 C 内核的接收线程上运行。
  - 如果处理器返回 `None`，中继丢弃该帧，连接继续工作。这是设计好的结果。
  - 如果处理器抛出异常，或返回其他类型的值，运行时报告它（`sys.unraisablehook`），并丢弃该帧。
  - 如果没有处理器，文本“Provide the logic … `<Carrier>.Relay.<Tunnel>.route( handler )`”交给 `onFailure`
    （`org.unirail.Network.on_failure`）。中继丢弃该帧，进程不会停止。

```python
served_by_ViewerToHub: dict[ int, object ] = { }   # tunnel_id -> 服务它的 ViewerToHub 连接，随它们连上而填入

HubToServer.Relay.ViewerToServer.route( lambda tunnel_id: served_by_ViewerToHub.get( tunnel_id ) )   # None：中继丢弃该 pack
```

</details>

物理连接的 `OnClose` 对它的每个中继调用 `Gone()`。这样，该连接供给的隧道的远端会得到通知（[关闭隧道](#closing-a-tunnel)）。多跳的 `PATH` 在每台中继主机上得到一个 Relay，这些 Relay 前后串成一条链。

<a id="on-an-endpoint-host-the-carrier"></a>
#### 端点主机上：承载连接

在端点上，隧道帧到达所经过的物理连接就是**承载连接（carrier）**。承载连接自己保存其各隧道的虚拟连接。其他任何东西都不需要隧道表。在 Java 和 C# 中，生成器向承载连接添加以下成员。在示例中，承载连接是 `Server` 上的 `HubToServer`，它承载 `ViewerToServer`（Java，节选）：

```java
// 该承载连接承载的各虚拟连接，按隧道 id 索引：在隧道的首帧创建，随该承载连接关闭
public final IntObjectMap.RW<ViewerToServer.Connection> tunnels_ViewerToServer = …;

public final ViewerToServer.Connection.Tunnel.Rx rx_ViewerToServer = …; // 该承载连接的入站解复用
public final ViewerToServer.Connection.Tunnel.Tx tx_ViewerToServer = …; // 把回复装到该承载连接上

public static boolean send_ViewerToServer(ViewerToServer.Connection.Tunnel src, int tunnel_id, Connection conn) { … }

public void close_tunnels_ViewerToServer() { … }  // 对每个虚拟连接：THIS_CLOSE_ABRUPTLY + OnClose，然后遗忘它们
```

每个名字的后缀都是**虚拟**连接的名字。

虚拟连接的类构建在隧道端点上。`<VirtualConnection>.Connection.Tunnel` 扩展
`AdHoc.Connection.Tunnel.EndPoint`。它持有 `tunnel_id` 和它所走的承载连接（`tunneling_via`）。它有两个静态方法：

- `Tunnel.of(tunnel_id, carrier)`：给出该承载连接上隧道 `tunnel_id` 的虚拟连接。它在首次使用时创建虚拟连接，并把它保存在承载连接的表中。
- `Tunnel.ended(tunnel_id, carrier, whole)`：在对端结束隧道之后关闭虚拟连接。

在 Rust 中，虚拟连接自己告诉你它的承载连接。`carrier()` 是其隧道所来自的那个套接字的外部连接。这个连接的 `id()` 是该套接字的登录所证明的身份：另一端的主机。
这样，结束隧道的主机就知道这是谁的隧道。

在虚拟连接上，对端的身份就是隧道 id：端点的 `id` 就是它的 `tunnel_id`。当中继按源端给隧道设置新的键时，这一点成立，通常的路由器就是这样做的。在中继主机本身结束的隧道不经过这样的中继。它的两端看到同一个 `tunnel_id`：中继主机的号码（[连接同一类型的两台主机](#connecting-two-hosts-of-one-type)）。

**只有一条隧道的虚拟连接。** 当 `MaxTunnels => 1` 时，没有隧道 id，没有 `Tunnel.of`，没有 `Tunnel.open`，也没有隧道表。虚拟连接是其承载连接的一个成员，以虚拟连接命名。

<details>
<summary>各语言中承载连接的成员</summary>

| 语言       | 承载连接的成员                                                                                                              |
|:-----------|:----------------------------------------------------------------------------------------------------------------------------|
| C#         | 属性 `connection.ViewerToServer`                                                                                            |
| Java       | 方法 `connection.ViewerToServer()`                                                                                          |
| Go         | 方法 `connection.ViewerToServer()`                                                                                          |
| TypeScript | getter `connection.ViewerToServer`                                                                                          |
| Dart       | getter `connection.ViewerToServer`                                                                                          |
| Rust       | `connection.viewer_to_server()`（`self: &Arc<Self>`）→ 虚拟连接的 `Arc<Connection>`                                         |
| Swift      | 属性 `connection.viewer_to_server`                                                                                          |
| C++        | `carrier->ViewerToServer( )` → `std::shared_ptr< ViewerToServer::Connection >`。单隧道连接的承载连接派生自 `std::enable_shared_from_this`。用 `std::make_shared` 创建它。 |
| C          | `gen·<Carrier>·ViewerToServer( carrier )`：一个新引用。用 `gen·ViewerToServer·Connection·release` 释放它。                 |
| Python     | 属性 `connection.ViewerToServer`                                                                                            |

</details>

```csharp
var tunneled = connection.ViewerToServer;                     // 此承载连接上 ViewerToServer 的唯一隧道
var actor    = ViewerToServer.Watch.Acquire( tunneled );
if( actor != null ) ViewerToServer.Watch.State.O.transmitter.send( new Viewer.WatchSub(), tunneled, actor );
```

成员的名字就是虚拟连接的名字。在 Rust 和 Swift 中，它是 snake_case。

承载连接可能已经有这个名字：它自己的某个成员或嵌套类型（`Session`、`Close`、`Receiver`……），或它的某个 Actor。这时 AdHocAgent 停止，提议另一个名字（`SessionTunnel`），并重命名虚拟连接，与 Actor 名字已被占用时的做法相同。生成器只处理一种情况：snake_case 形式与 Rust 或 Swift 的某个成员或关键字相同。这时生成器给名字加一个 `_`，再继续加 `_`，直到名字空出来。

生命周期在所有语言中都相同：

- 首次使用该成员时创建虚拟连接（`THIS_CONNECT`）。远端发来的隧道首帧也会创建它（`REMOTE_CONNECT`）。之后每次使用得到的都是同一个虚拟连接。
- 隧道结束时，承载连接遗忘这个虚拟连接。下一次使用会创建一个新的。
- 承载连接的关闭会关闭隧道。虚拟连接收到 `THIS_CLOSE_ABRUPTLY`，然后是 `OnClose`。重连之后，新的隧道可以工作。
- 在隧道的远端，帧交给那里 `carrier.<V>` 给出的同一个虚拟连接。当另一侧结束隧道时，虚拟连接以 `REMOTE_CLOSE_GRACEFUL` 或 `REMOTE_CLOSE_ABRUPTLY` 关闭。

**在没有承载连接的虚拟连接上发送。** 虚拟连接没有自己的传输层。它的 pack 只在承载连接的帧中传输。因此，请从承载连接取得虚拟连接：一条隧道时用 `carrier.<V>`，多条隧道时用 `Tunnel.of` / `Tunnel.open`。

你单独创建、而不是作为某个承载连接的隧道创建的虚拟连接，没有承载连接。在这样的虚拟连接上发送时，所有语言都以同样方式拒绝：

- 发送器向它的错误处理器（`onFailure`）报告错误 `REJECTED`，文本为
  `virtual connection X has no carrier`（`X` 是虚拟连接的名字）。
- pack 不发送，`send` 返回 `false`。
- 不抛出任何异常。

错误处理器是发送器的处理器：

<details>
<summary>各语言中的错误处理器</summary>

| 语言                 | 错误处理器                                                    |
|:---------------------|:--------------------------------------------------------------|
| C#、Java、TypeScript | `AdHoc.Connection.Transmitter.error_handler`                  |
| Dart                 | `AdHoc.Connection_Transmitter.error_handler`                  |
| Go                   | `Transmitter_.Error_handler`                                  |
| Rust                 | 运行时的发送错误钩子 `connection::transmitter::on_error::tx`   |
| C++                  | 运行时的发送错误钩子 `tx::error`                               |
| Swift                | 运行时的发送错误钩子 `org.unirail.AdHoc.Connection.Transmitter.OnError.tx` |
| C                    | 运行时的发送错误钩子 `adhoc·connection·transmitter·on_error·tx` |
| Python               | 进程唯一的处理器 `org.unirail.Network.on_failure( handler )`，以 `handler( source, error )` 调用。没有处理器时，文本输出到控制台（`org.unirail.Network.onFailurePrintConsole`）。 |

</details>

承载连接的解复用器有两个区域。生成器在每个区域中放入默认代码：

```java
public void accept(int tunnel_id)          // 隧道 `tunnel_id` 的一个帧到达
{
    Tunnel current_by_tunnel_id = null;
//#region > Tunnel
    current_by_tunnel_id = Tunnel.of(tunnel_id, carrier);
//#endregion > ÿā.Tunnel
    …
}

public void ended(int tunnel_id, boolean whole)   // 远端结束了隧道 `tunnel_id`
{
//#region > Tunnel end
    Tunnel.ended(tunnel_id, carrier, whole);
//#endregion > ÿā.Tunnel.end
}
```

如果你的代码自己按 id 找到隧道，替换 `Tunnel` 中的默认代码。如果你的解析器让 `current_by_tunnel_id` 保持为 null，它会以如下消息失败：
`A custom resolver that maps tunnel_id to a Tunnel instance current_by_tunnel_id must be provided.`

承载连接拥有它的隧道。这带来三个结果：

- **承载连接的关闭会结束它的隧道。** 它的 `OnClose` 调用 `close_tunnels_<VirtualConnection>()`。每个虚拟连接收到
  `THIS_CLOSE_ABRUPTLY`，然后是 `OnClose()`。它的 Actor 像在任何连接上一样被释放。
- **截止时间穿过隧道起作用。** 虚拟连接的 Actor 实例在承载连接上保留其 `[Deadline]` 和 `[Idle]`。承载连接的循环把它们与自己的截止时间一起计时
  （[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)）。
- **回复沿帧来时的路由返回。** 虚拟连接知道自己的承载连接。

有时承载连接上的帧开始来自其他来源，因为承载连接接了另一个套接字。这时请自己在承载连接的循环上调用
`close_tunnels_<VirtualConnection>()`。这会关闭并遗忘来自较早来源的虚拟连接。下一个帧会打开一条新隧道。

在端点上，当 `MaxTunnels > 1` 时，按 `tunnel_id` 找到虚拟连接。当 `MaxTunnels => 1` 时，它就是上面的成员 `carrier.<V>`。

<a id="typescript-tunnel-endpoints"></a>
#### TypeScript 隧道端点

TypeScript 端点得到以下部分：

- 隧道端点类（`Tunnel extends AdHoc.Connection.Tunnel.EndPoint`），
- 承载连接上的 `send_<VirtualConnection>`，
- 同样的 `Tunnel` 和 `Tunnel end` 区域，
- `Tunnel.of( tunnel_id, carrier, remote = false )`。

`Tunnel.of` 给出该承载连接上隧道 `tunnel_id` 的虚拟连接。它在首次使用时创建虚拟连接。它按 `tunnel_id` 为该承载连接把虚拟连接保存在一个 `WeakMap` 中，直到隧道结束（`closed`）。新的虚拟连接收到连接事件 `connected( remote )`：

- 当隧道的首帧来自远端时，`remote` 为 true（`REMOTE_CONNECT`），
- 否则，由本侧打开隧道（`THIS_CONNECT`）。

承载连接没有自己的表字段。它的 `OnClose` 关闭它的隧道，每条隧道只关闭一次。

区域的默认代码是 `Tunnel.of( tunnel_id, carrier, true )` 和 `Tunnel.ended( tunnel_id, carrier, whole )`。如果你用自己的代码代替它们，你的代码必须做同样的工作：

- 在 `Tunnel` 中，你的代码把 `current_by_tunnel_id` 设为某个 `tunnel_id` 的端点。对于远端打开的隧道，创建它的端点，安置它的虚拟连接，并调用 `connected( true )`。`Tunnel.of( tunnel_id, carrier, true )` 正是做这些步骤。
- 在 `Tunnel end` 中，你的代码把结束交给 `Tunnel.ended( tunnel_id, carrier, whole )`。这个调用关闭隧道并作出回应（[关闭隧道](#closing-a-tunnel)）。只调用 `closed(event)` 永远不会回应。

Dart 端点以同样方式构建：

- `Connection.Tunnel.of( tunnel_id, carrier, [remote = false] )`（类 `Connection_Tunnel`），
- 按承载连接保存在一个 `Expando` 中，
- 同样的区域，其默认代码为 `Connection_Tunnel.of( …, true )` 和 `Connection_Tunnel.ended( tunnel_id, carrier, whole )`。

所有这些都针对 `MaxTunnels > 1`。在 TypeScript 和 Dart 中，只有一条隧道的连接同样是承载连接的 getter `connection.<V>`。

<a id="relay-the-runtime-primitive-on-a-relay-host"></a>
### Relay：中继主机上的运行时原语

生成器在每台中继主机上放置一个 `Relay`（C# 中为 `AdHoc.Connection.Tunnel.Relay`，Java 中为 `org.unirail.AdHoc.Connection.Tunnel.Relay`）。`Relay` 接收从入站链路到达的隧道帧，并在出站链路上再次发送它。它不解码帧体，也不组装帧体。无论隧道多大，它的状态大小都不变。

对每个帧，`Relay` 询问你的 `Tunneling` 代码哪条出站连接服务该帧的 `tunnel_id`。然后它把帧转发到那条连接，带上你的代码留在 `dst.tunnel_id` 中的 `tunnel_id`。这是同一个 `tunnel_id`，或另一个值，用来在远端给隧道新的地址。

帧体按到达的样子穿过，每个 `Relay` 一次一个帧。在途中，中继为它生成新的帧。每次套接字读取花费 2 字节。有了这些帧，中继可以用 `ABORT` 只结束一条断掉的隧道，共享的物理连接保持打开。

**故障。**

| 故障点 | 后果 |
|:--|:--|
| 没有目标，或目标的队列拒绝了该帧 | 中继读出整个帧并丢弃它。帧只在 pack 之间结束。因此，对端只会错过完整的 pack。 |
| 目标连接在持有该帧时死亡 | 接收方丢弃该帧的剩余部分。 |
| 来源在帧中途死亡 | 发送方发出它持有的字节并写入 `ABORT`。如果该帧还没有任何部分到达线上，该帧不发送。 |
| 来源连接关闭 | 它的 `OnClose` 调用 `Gone()`。对该连接供给的每条隧道，一个 `[pack-id][tunnel_id][ABORT]` 帧进入队列，排在该连接此前排队的帧之后。 |

**通常的路由。** 当 `MaxTunnels > 1` 时，区域 `Tunneling` 不是空的：里面是 `dst.route( tunnel_id )`。那里的键是一台主机的地址：
它的登录所证明的身份。只需向运行时库提供两个值，一次即可。之后进程中的所有中继都能路由：

```csharp
AdHoc.Connection.Tunnel.address = 3;        // 本主机
AdHoc.Connection.Tunnel.hosts   = devices;  // 按地址列出登录到它的主机：Sessions 就是这样一种
```

通常的路由如何发送隧道：

- 在三种情况下，隧道在本主机结束：
  - 它带有本主机的地址，
  - 它从本主机拨出的连接到来（来自本主机登录的那个中继），
  - 它来自本主机没有识别的主机。

  由于第二种情况，只拨号连接中继的主机什么也不用设置。它可以识别自己的连接，以便在套接字丢失之后保留会话。
- 其他每条隧道发往其地址所指的主机，并改用打开它的主机的地址。远端按打开者认识这条隧道，并在其上回答。
- 如果此刻没有这样的主机连接着，来源会收到它这条隧道的结束。

在两台同类型主机之间，同样的地址决定每一端在哪一侧。因此，同时打开同一条隧道的两台主机不会都取左侧。

- ✗ 不要：对不是地址的键保留通常的路由，例如两个键合在一个键中，或中继的联邦。
- ✓ 应该：对这些键，用你自己的代码替换区域里的块。你的代码在每次重新生成之后都会保留。

**经过两个中继：电路。** 从一个节点的参与者到另一个节点的参与者的隧道要经过两个中继。
一段上的一个 `tunnel_id` 只装得下一个值。但两个节点之间的那段需要两个值：隧道去哪里，以及是谁打开的。因此，第一个节点自己保存这些信息。
在通往第二个节点的那段上，它用自己的一个标签命名这条隧道，并保存这个标签代表什么。Tor 电路或 SSH 通道也是这样工作的。第二个节点以同样方式给远端一个自己的标签。回答沿着这些标签回来。

```csharp
AdHoc.Connection.Tunnel.labels( 0x2000_0000, 0x1000_0000 ); // 在每个节点上：与主机的所有地址分开的 id
// 第一个节点的区域 Tunneling：发往它所在节点上某个副本的隧道继续发往那里
ret = remote( tunnel_id ) ? dst.through( peering_link, copy_there( tunnel_id ) ) : dst.route( tunnel_id );
```

第二个节点不需要代码：通常的路由会接收打开电路的那一帧。在两种情况下，电路关闭：

- 两端都发出了结束，
- 电路路由上的某条连接没有了。这时每个中继都会告诉另一侧，就像对它供给的每条隧道那样。

在线上，所有位都为 1 的隧道 id（4 字节键为 `0xFFFFFFFF`）打开电路。不要把这个值用作地址。

- ✗ 不要：有两个中继时，把两端的地址放进一个键。位数不够，而且三个中继需要三个值。
- ✓ 应该：在这类路由的每个中继上设置标签。在你的路由把隧道发往另一个中继的地方调用 `dst.through`。

**`tunnel_id`：多路复用与解复用。** 当 `MaxTunnels > 1` 时，这个键让一条物理连接承载许多条独立的隧道。
中继把每条隧道路由到各自的对端。这个键只是你的应用的地址。它不是连接 id，也不是注册表中的槽位。键如何映射到连接，只由你的路由器决定。例如：

- 每条连接一个键，
- 每条连接一段键，
- 你在对端连入时填充的查找表。

<details>
<summary>示例：一个键中的两个地址</summary>

一个 2 字节的键可以容纳两个各一字节的地址。例如，控制台经由网关和中枢访问设备：

- `interface ConsoleToDevice : VirtuallyConnects<Console, Device, (Gateway, Hub)>` 设置了 `int MaxTunnels => 65536;`。因此，
  生成的中继读取 2 字节的 `tunnel_id`。
- 控制台自己组合这个键。高字节是 `Gateway` 给控制台的 id。低字节是设备的槽位。
- `Gateway` 转发入站帧，不修改它们。它按高字节找到回复所属的控制台。
- `Hub` 按低字节找到设备，并把键原样发下去。
- `Hub` 是这条隧道的中继。同时，它又是它自己的
  `ConsoleToHub : VirtuallyConnects<Console, Hub, Gateway>` 的端点。生成器为第一条虚拟连接给它一个 Relay，
  为第二条给它端点代码。

</details>

**性质。**

- **恒定内存。** 在入站与出站套接字缓冲区之间，中继至多持有一次套接字读取的数据。1 GB 的隧道和 64 字节的隧道占用相同的常驻内存。
- **端到端背压。** 当出站连接慢时，中继不读取入站套接字。内核缓冲区填满，TCP 背压沿上游传回最初的生产者。没有用户态队列，也没有无限制的增长。中继等待期间，它的入站连接收不到任何其他数据：其上的其他隧道和 pack 也一起等待。
- **可中断、可无终结。** 被中继的隧道可以在传输中途用 `ABORT` 结束，也可以永不结束地运行。
- **与 schema 解耦。** 中继只依赖成帧，从不依赖内部 pack 的字段。因此，pack 可以变化，而中继主机保持不变。

<a id="closing-a-tunnel"></a>
### 关闭隧道

隧道以一个以 `ABORT` 结尾的帧结束。没有为这种结束保留任何线路 ID。发送它不需要隧道协议的任何部分。因此，中继发送它和端点一样容易。

| 谁来结束 | 如何结束 | 对端收到什么 |
|:--|:--|:--|
| 端点 | 在虚拟连接的 `ext_connection` 上调用 `close()`（C# 中为 `Close()`）。此时队列中的 pack 先发出。最后一串突发以 `ABORT` 结尾。发出之后，本侧收到 `THIS_CLOSE_GRACEFUL` 和 `OnClose()`。`abort()`（`Abort()`）效果相同，因为隧道没有什么可截断的。 | `REMOTE_CLOSE_GRACEFUL`，然后 `OnClose()` |
| 丢失了隧道来源的中继 | 如果中继此时正在转发一个帧，这个帧以 `ABORT` 结尾。当来源连接关闭时，中继为该连接供给的每条其他隧道发送 `[pack-id][tunnel_id][ABORT]`。它把这些帧发往这些隧道的帧原先去往的连接。 | 有 pack 被切断时为 `REMOTE_CLOSE_ABRUPTLY`，否则为 `REMOTE_CLOSE_GRACEFUL` |
| 端点的承载连接关闭 | 承载连接的 `OnClose` 中的 `close_tunnels_<VirtualConnection>()` | （本侧）对每个虚拟连接：`THIS_CLOSE_ABRUPTLY`，然后 `OnClose()` |

当两端都发送了自己的 `ABORT` 时，隧道才关闭，就像 SSH 通道一样。收到对端 `ABORT` 的一端用自己的 `ABORT` 回应。

- 在回应到来之前，该 `tunnel_id` 仍被占用。如果对端在看到结束之前发出了帧，这些帧会被丢弃。它们不会打开新隧道。
- 如果在此期间本侧再次打开隧道，它立即得到一条新隧道。在旧隧道的 `ABORT` 发出之前，新隧道不发送任何内容。因此，新对话永远不会先于旧对话的结束。
- 由于这两点，带有空闲 `tunnel_id` 的帧总是开始一次新的对话。
- 在发送或接收任何内容之前就关闭的隧道只在本侧结束。对端从未知道它。
- 如果没有任何连接服务某条隧道（对端未连接），中继用该隧道的 `ABORT` 回应它的帧，只回应一次。源端收到 `REMOTE_CLOSE_GRACEFUL`，不再等待。

隧道上的所有主机都需要这一行为。请一起更新它们。

事件属于一次对话，而不属于它的 `tunnel_id`。如果你关闭一条隧道并立即再次打开它，会发生两个事件：

- 旧对话在它的 `ABORT` 发出时收到 `THIS_CLOSE_GRACEFUL`。
- 新对话在 `of` 中收到 `THIS_CONNECT`。

这两个事件的顺序不定，因为旧对话可能仍在发送它排队的 pack。如果你有自己的表把 `tunnel_id` 映射到对话，只有当条目中保存的正是关闭的那个连接时，才删除该条目：

```csharp
sessions.Remove( id );                                       // ✗ 可能删除该 id 上的新对话
if( sessions.TryGetValue( id, out var s ) && s == conn )     // ✓ 只删除这次对话
    sessions.Remove( id );
```

在对端，承载连接的 `Tunnel end` 区域收到 `(tunnel_id, whole)`。当有 pack 被切断时，`whole` 为 false。被切断的 pack 已经被丢弃。

默认代码是 `Tunnel.ended( tunnel_id, carrier, whole )`，只有一条隧道的连接为 `ended( whole )`。它做以下步骤：

1. 用 `REMOTE_CLOSE_GRACEFUL` 或 `REMOTE_CLOSE_ABRUPTLY` 关闭虚拟连接。
2. 运行 `OnClose()`。
3. 作出回应。
4. 承载连接遗忘这个虚拟连接。

如果这个 `ABORT` 是对本侧结束的回应，默认代码不再做别的。如果你在区域中放入自己的代码，请保留对默认代码的调用。此调用之后，带有相同 `tunnel_id` 的帧会开始一条新隧道。

物理链路可能在端点的突发已排队或在途中时停止。这时端点不再发送虚拟连接在途 pack 的其余部分。对端已经丢掉了它收到的部分，而序列化不能倒回。因此，下一串突发从一个 pack 的边界开始。

因此，虚拟连接的结束方式与物理连接一样。它的 Actor 在 `OnClose` 时被释放，`[Grouped]` 实例离开其组（[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime)）。你不需要任何租约或清扫来猜测隧道背后的对端已经消失。

<a id="transform-chains-over-a-tunnel"></a>
### 隧道上的变换链

隧道是分块的流。因此，它像任何流一样承载[变换链](#transform-chains)。把各阶段写在 `VirtuallyConnects` 接口上。分块隧道是链的隐含根。各阶段包裹穿过它的字节。

```csharp
[Zstd(6), ChaCha20]
interface Producer__Auditor_Chained : VirtuallyConnects<XProducer, ZAuditor, ZRouter> { }
```

这条链作用于隧道传输本身。因此，它在纯隧道连接上（如此例）和在结构化连接上工作方式相同。所有链的规则保持不变：

- 列表按数据流顺序。例如，`[Zstd, ChaCha20]` 先压缩，再加密。
- 一条链至多有一个压缩器和一个加密算法。

`[ChaCha20]` 和 `[Envelope]` 使用隧道的密钥。这些密钥是事先设置的：

- 默认是其虚拟连接在两端的密钥环和 envelope。
- 区域“The keys of the chain of the tunnel”给出其他密钥，分别用于发送和接收。
- 没有 pack 的字节隧道 `T` 有密钥环 `keys_T`，区域在 `chain_keys_T()` 中。
- 从不使用承载连接的密钥，因为路径上的每个中继都知道它们。
- 没有密钥的隧道拒绝它的流：“A tunnel's chain with ChaCha20 and no key of the tunnel: …”
  （[加密算法的密钥](#keys-of-a-cipher)）。

**这条链是端到端的。** 发送的端点运行各阶段。接收的端点运行逆阶段。每台 `PATH` 主机只转发已经压缩、已经加密的块，不解码其中任何一个。Relay 没有任何阶段代码。压缩只在来源处发生一次，其结果在每一跳上保持。因此，中继转发的是更小的形态。

> [!IMPORTANT]
> 路径上的中继无法**读取**带 `[ChaCha20]` 链的隧道。但该阶段只提供机密性。它不能发现被改动的密文：这样的密文会解密成错误的字节，而且没有错误提示。要获得完整性，请在隧道内运行 Noise（见下文），或加一个你自己的 MAC 阶段（[变换链](#transform-chains)）。

**隧道内的 Noise。** 要同时获得机密性和完整性，把 `[Noise]` 作为最后一个阶段写在 `VirtuallyConnects` 接口上。这样每条隧道的两端在彼此之间做一次
Noise 握手。中继像转发任何块一样转发 Noise 的消息和记录，不持有密钥。

```csharp
[Zstd, Noise(NoiseAttribute.Pattern.KK)]                                   // 先压缩，再端到端密封
interface DeviceToCloud : VirtuallyConnects<Device, Cloud, Broker> { /* … */ }
```

静态密钥来自生成的区域“The keys of Noise of the tunnel”。代码对每条隧道在两端各询问这个区域一次，在隧道承载第一个字节之前。它把隧道的
id 和它的承载连接交给区域。用 IK 或 XX 时，区域“The key the far end of the tunnel proved”检查远端证明的密钥。默认情况下，这个区域接受该密钥。

<details>
<summary>示例：Java 和 Rust 中的密钥区域</summary>

```java
// Java，两端都有：生成的 DeviceToCloud.Connection，密钥的区域
//#region > The keys of Noise of the tunnel
    return new byte[][]{ Keys.SECRET, Keys.publicKeyOf( tunnel_id ) };   // KK：自己的私钥和远端的公钥
//#endregion > ÿā.NoiseKeys
```

```rust
// Rust，同一个区域
//#region > The keys of Noise of the tunnel
    Some( ( *keys::SECRET, keys::public_key_of( tunnel_id )? ) )
//#endregion > ÿā.NoiseKeys
```

</details>

密钥和握手的规则：

- 如果区域没有给出密钥（`null`、`None`），隧道被拒绝。它在承载任何东西之前结束。
- 每条隧道都得到新的密钥。
- 打开隧道的一端写出握手的第一条消息。
- 在同一类型的两台主机之间，还要设置 [`side`](#connecting-two-hosts-of-one-type)。否则，同时打开同一条隧道的两端
  都会发起握手，隧道失败。
- 虚拟连接的 pack 等待密钥。
- 以下故障会结束隧道：
  - 途中被改动、丢弃或重放的记录，
  - 失败的握手，
  - 被区域拒绝的密钥。

  这时隧道的虚拟连接收到关闭，承载连接的主机收到 `failure`。承载连接及其上的其他隧道继续工作。
- 对端证明的密钥是隧道端点的 `peerKey`。
- TLS 属于承载连接的套接字。

生成器在所有语言中生成这些代码。[AI.md](AI.md) 的 §18.9 节给出这些区域在各语言中的名称。

- ✗ 字节隧道（即没有 pack 的 `VirtuallyConnects`）上的 `[Noise]`。它的字节按你的代码给出的样子传输，没有可以握手的会话。AdHocAgent 拒绝它。
- ✓ 在那里用 `[ChaCha20]`，两端都知道的密钥放在 `keys_T` 中。
- ✗ 经过带 `[Noise]` 的隧道的 pack 上的 `[ChaCha20]`。这个 pack 会被第二次加密。AdHocAgent 拒绝它。
- ✓ 这样的 pack 上用 `[Zstd]`，或什么都不写。隧道会密封这个 pack。

**逐跳链与隧道链。** 如果你在两条物理链路上各加一条链，每条线上的每个字节也会被加密。但中继主机持有两条链路的密钥，能在两者之间看到明文。虚拟连接上的链让载荷穿过中继时保持密封。逐跳链保护链路。隧道链保护对话。你可以同时使用两者。例如，一条隧道端到端加密，同时每条物理链路为自己的介质单独压缩。

![两个面板。上方，链加在物理链路上：Viewer 到 Hub 有 Zstd 和 ChaCha20 的链，Hub 到 Server 有 Zstd 和 ChaCha20 的链。三台主机上都有密钥图标，Hub 内部有一个高亮的明文框。下方，链加在虚拟连接上：Viewer 加密，Hub 转发密封的块，没有密钥也没有明文，Server 解密。页脚：逐跳链保护链路，隧道链保护对话。你可以同时使用两者。ChaCha20 隐藏内容，但不能发现对内容的改动。](docs/img/dev-18-tunnel-chain-scope.zh-CN.svg)

[trim](#trims) 从不是连接链的阶段，在虚拟连接上也是如此。链路上的链包裹该链路承载的一切。但被 trim 的字段仍然可以在隧道段上被切掉：它的端点 `IfSendingFrom<XProducer, Producer__Sink_Structured>` 命名的是一条虚拟连接。隧道链和切点是独立的层，中继两者都看不到。

<a id="choosing-what-the-middle-tier-does"></a>
### 选择中间层做什么

位于生产者和其消费者之间的主机有几种角色之一。每种角色需要不同的机制。首先，找出你的角色：

| 中间主机必须…… | 使用 | 参见 |
|:--|:--|:--|
| 在连接之间路由字节且从不读取它们 | 虚拟连接：生成的 Relay | 本章 |
| 保存一份载荷并在没有其 schema 的情况下稍后重放 | trim：该主机是持有原始字节的端点 | [trim](#trims) |
| 检查、变换、过滤，或把一条流发给多个消费者 | 智能中间层（Smart middle） | 下文 |
| 通过调用下一台主机来应答一个调用 | 级联 RPC：每跳一对 Actor，中间主机再次发起调用 | [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime) |

只有当中间主机不需要内容时，Relay 才是正确的选择。Relay 从不在内存中组装它承载的字节。因此，它不能测量、转码、过滤或复制它们。

**智能中间层**不做转发。它作为普通的流消费者消费这条流：一个 `Receiver.BytesDst` 处理器（[流](#streams)）。在同一趟处理中，它在内存中保存字节的**镜像**。它把镜像再次发给 N 个在线订阅者，而不再读取持久存储。AdHoc 不生成智能中间层。你用流 API 构建它：

1. **没有订阅者时，捕获没有成本。** 只在有一个或多个订阅者附着时，才把每个入站块添加到镜像。没有订阅者时，不捕获。这时中间主机就是一个普通消费者。
2. **一个镜像缓冲区。** 一个共享缓冲区为所有订阅者保存字节。一份副本供给全部 N 个订阅者，而不是 N 个独立的中继。
3. **每个订阅者一个切片器。** 当订阅者的套接字能接收更多字节时，一个 `Transmitter.BytesSrc` 把镜像的下一些切片交给它。慢的订阅者从不让其他订阅者停下。中间主机保存的数据从不超过在途窗口。

当中间主机拥有 schema 并且必须处理内容时，使用智能中间层。例如，它测量、转码或过滤内容，或把一个来源复制到多个数据汇。只做路由的一跳用 Relay：成本恒定，且不需要 schema。

[多路复用器](#multiplexing)是另一种工具。它让若干条物理连接共享一个监听端口。多路复用器不能列出 `VirtuallyConnects` 连接，因为隧道从不在自己的端口上到达。但它可以列出其共享主机不是参与方的 `Connects` 连接。这时，共享主机在一条承载连接上用隧道发送这条连接。见[多路复用器中的中继连接](#relayed-connections-in-a-multiplexer)。这种连接从 pack 池中得到一个线路 ID，和虚拟连接一样（[多路复用](#multiplexing)）。

<a id="virtual-connection-rules-at-a-glance"></a>
### 虚拟连接规则一览

| 规则 | 细节 |
|:--|:--|
| 声明 | `interface X : VirtuallyConnects<L, R, PATH>`。凡是接受 `Connects<L, R>` 的地方，它都是一条连接。 |
| 端点 | 路由经过每台列出的主机一次。`L` 与 `R` 可以是同一类型：这时两端是该类型的两台主机。 |
| `PATH` | 一台主机或主机元组，至少一台。每个元素都是已声明的主机（主机修饰符代表其主机）。不同主机顺序任意，重复的主机类型按路由顺序。 |
| 路由 | 只由物理 `Connects<>` 链路构成。它必须存在、经过每台列出的主机一次，并且唯一。 |
| 主机对 | `L` 与 `R` 之间任意方向都不能有第二条虚拟连接。它们之间还可以有一条物理连接。并行对话走 `MaxTunnels`。 |
| 主体 | 空：纯隧道，原始字节。非空：通过隧道承载的完整结构化连接。至少一个 Actor 和一个状态的规则只适用于物理连接。 |
| `MaxTunnels` | 默认 256，至少 1。1 = 没有 `tunnel_id`。其他值：1 到 4 字节的小端键。必须是编译期常量。 |
| `MaxStream_KiloBytes` | 默认无上限。一条隧道可承载的最大流，以 KiB 计。必须是编译期常量。 |
| 线上格式 | `[虚拟连接的线路 ID][tunnel_id?][len][data]…[0]`，每串突发一个帧。用 `ABORT` 代替 `[0]` 即结束隧道。 |
| 中继主机 | 每条入站链路的接收器上，每条虚拟连接一个 `Relay`。你的 `Tunneling` 区域把 `tunnel_id` 映射到出站连接或 `null`。 |
| 端点主机（Java、C#） | 承载连接保存 `tunnels_<VirtualConnection>`、`rx_`/`tx_<VirtualConnection>`、`send_<VirtualConnection>`、`close_tunnels_<VirtualConnection>()`。`Tunnel` 和 `Tunnel end` 区域带默认代码。 |
| 单条隧道 | 当 `MaxTunnels => 1` 时，虚拟连接是成员 `carrier.<V>`：在 Rust 和 Swift 中为 snake_case。如果承载连接已有这个名字，AdHocAgent 停止并要求改名。只有当 snake_case 形式被占用时，生成器才加 `_`。没有 id，没有 `of` / `open`，没有表。在首次使用或首帧时创建，隧道结束时被遗忘，随承载连接关闭。 |
| 链 | 写在 `VirtuallyConnects` 接口上：在 `L` 与 `R` 之间端到端。中继转发密封的块。不允许 trim。 |
| 编号表 | 虚拟连接有一个来自可传输 pack 池的持久线路 ID（[编号表](#numbers-tables)）。 |
| 多路复用 | 多路复用器不能列出虚拟连接（[多路复用](#multiplexing)）。 |

---

<a id="multiplexing"></a>
## 多路复用

*部署：监听主机 → **一个端口服务多条连接** → 首字节指出拨号主机 → 普通连接*

**多路复用器（multiplexer）**是一个端口，主机在这个端口上服务自己的多条连接。到达该端口的每个套接字都以一个字节开头：拨号主机的 **mux id**。从这个字节之后，该套接字属于拨号主机与监听主机之间的那条连接。它使用这条连接的 pack、Actor 和状态，与你的声明一致。同一端口上的下一个套接字可以属于另一条连接。

[连接](#connections)不规定套接字。一条连接可以有自己的端口，也可以与主机的其他连接共享一个端口。这个决定在部署时由你做出。多路复用器就是让第二种做法成为可能的声明。它只影响**监听**侧。拨号主机仍然是自己那条连接的普通客户端，它只多发送那个字节。

没有多路复用器时，作为多条连接一端的主机需要为每条连接准备一个端口。原因是：监听套接字收到的是原始字节，它必须在字节到达之前知道由哪个生成的连接来读这些字节。首字节在运行时把这个信息告诉套接字。

<a id="declaring-a-multiplexer"></a>
### 声明多路复用器

多路复用器是一个扩展 `Multiplex<CONNECTIONS>` 的接口。`CONNECTIONS` 是两条或更多连接的元组：

```csharp
struct Vehicle       : Host{ }   // 固件 3.x
struct VehicleLegacy : Host{ }   // 固件 2.x，仍在现场
struct Dashboard     : Host{ }   // 操作员控制台
struct Service       : Host{ }   // 诊断工具
struct Fleet         : Host{ }   // 后端

interface Telemetry       : Connects<Vehicle,       Fleet>{ /* states and branches */ }
interface TelemetryLegacy : Connects<VehicleLegacy, Fleet>{ /* states and branches */ }
interface Console         : Connects<Dashboard,     Fleet>{ /* states and branches */ }
interface Diagnostics     : Connects<Service,       Fleet>{ /* states and branches */ }

interface FleetPort : Multiplex<(Telemetry, TelemetryLegacy, Console, Diagnostics)>{ }
```

`Fleet` 是四条连接唯一共有的主机。因此，`Fleet` 拥有这个端口。

多路复用器的体通常为空。它可以包含常量。AdHocAgent 把这些常量与多路复用器一起发送给生成器（见[作为常量的自定义元数据](#custom-metadata-as-constants)）。你写在多路复用器上的特性，AdHocAgent 不读取。

最小的可用形态是多路复用器中有两条连接。这个示例还有意让第三条连接留在多路复用器之外：

<details>
<summary>示例：三条连接中的两条共用一个端口</summary>

```csharp
// struct Hub, Alpha, Beta, Gamma : Host{ ... } - 各自声明自己的 ping 或 pong pack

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

/// <summary>Hub 为 Alpha 和 Beta 提供的一个端口。</summary>
interface HubPort : Multiplex<(AlphaHub, BetaHub)>{ }
```

</details>

`Alpha` 和 `Beta` 拨号 `Hub` 的同一个端口。`Gamma` 拨号自己的端口。`Gamma` 在线上的字节与没有 `HubPort` 时相同。

![四个对端主机通过一个端口拨号同一台主机 Fleet。这些对端是两代车载固件、一个操作员控制台和一个诊断工具。端口后面是一个 TCP/WebSocket 服务器实例和多路复用器 FleetPort。FleetPort 读取每个套接字的首字节，即拨号主机的 mux id。然后它把套接字交给池中匹配的 Connection。](docs/img/multiplex-one-port.zh-CN.svg)

<a id="http-on-a-multiplexed-port"></a>
#### 多路复用端口上的 HTTP

设备常常有两种对端：打开它的页面的浏览器，以及与它对话的原生应用程序。通常这需要两个端口：一个同时发送页面的 WebSocket
端口，以及一个普通 TCP 端口。把 `HTTP<Host>` 加入多路复用器，一个端口就能同时做这两件事：

```csharp
struct Lamp  : Host{ }   // 设备
struct Panel : Host{ }   // 原生应用程序

interface Control  : Connects<Lamp, Panel>{ /* 状态和分支 */ }

interface LampPort : Multiplex<(Control, HTTP<Lamp>)>{ }
```

`HTTP` 不是连接。它没有 pack，也没有状态。它表示 `Lamp` 的端口也服务 HTTP：
[主机的页面](#the-page-of-a-browser-application-from-its-websocket-port)及其 WebSocket。于是：

- 浏览器打开端口的地址并得到页面，页面再通过 WebSocket 连回同一个端口；
- 原生对端通过普通 TCP 拨号同一个端口，与在任何多路复用端口上一样。

规则：

- `HTTP` 接受端口所属的主机：`HTTP<Lamp>`。它算作该主机的一条连接，因此多路复用器可以列出一条连接和 `HTTP`。
- 只能是 TCP。带 `HTTP` 的多路复用器不列出 `[UDP]` 连接。
- 拨号该端口的主机都没有 mux id 71（0x47，`G`）：以 `G` 开头的套接字是一个 HTTP 请求。AdHocAgent 从不分配这个字节，给出它的编号表会让运行停止（[主机的 mux id](#the-mux-id-of-a-host)）。
- 内置服务器只应答 `GET`：页面和 WebSocket 升级。其他请求，包括 `HEAD`，都不在这个端口上服务。

用你所用语言的 HTTP 选项代替 WebSocket 选项来构建这个端口的服务器，并像平常一样把页面和多路复用器交给它：

| 语言 | HTTP 选项 |
|:--|:--|
| C++ | `server::Builder( … ).http( )` |
| Rust | `Builder::http( )` |
| Swift | `T.Server.Builder( … ).http( )` |
| C | `adhoc·network·TCP·server·Builder·http( &builder )` |
| Python | `TCP.Server( …, http = True )` |
| C# | 传输层 `host => new Network.TCP.WebSocket( host, http: true )` |
| Java | 传输层 `Network.TCP.WebSocket::http` |
| Go | 传输层 `Network.NewHTTP` |
| TypeScript | `server.http = true`，用在带 `mux` 的服务器上 |
| Dart | 用 `NetworkIO.listenHttp( server, address, port )` 代替 `listenWebSocket` |

<a id="the-first-byte-of-a-multiplexed-socket"></a>
### 被多路复用套接字的首字节

到达多路复用端口的每个套接字都以**一个字节开头：拨号主机的 mux id**。mux id 是 0 到 255 之间的一个数，主机把它保存在[编号表](#numbers-tables)的 `hosts` 一节中。主机第一次拨号某个多路复用器时，AdHocAgent 给它分配这个数，此后每次运行都从编号表中读取它。

在生成的代码中，这个字节是连接上的 `id`（Java 中为 `id()`）。在 Rust、Swift、C 和 C++ 中，它是常量 `MUX_ID`。这个字节有以下特性：

- **它保存在描述中。** 它不是每次运行时根据主机重新计算出来的。因此，添加或删除主机、改变一个项目的槽位时，它保持不变，在每个看到这台主机的项目中也都相同。[`.cs~` 影响报告](#evolving-a-protocol)显示每条多路复用连接的字节。
- **它不是主机的编号。** 主机的编号只在它自己的项目中标识这台主机。mux id 在多路复用端口上标识主机，一台主机在它拨号的每个端口上都有同一个 mux id。
- **它是一个字节，0..255。** 一个多路复用器最多服务 255 条连接。字节 0x47（71，字母 `G`）从不分配，因为在带 [HTTP](#http-on-a-multiplexed-port) 的端口上，以 `G` 开头的套接字是一个 HTTP 请求。
- **只有看到多路复用器的项目才知道连接是多路复用的。** 这样的项目声明这个多路复用器，或者它构建在声明该多路复用器的项目之上。从看不到多路复用器的项目生成的主机没有字节：它的 `id` 是 `-1`，也没有 `MUX_ID`。这些代码在它自己的系统中可以工作，但无法拨号这个多路复用端口。见[一个主机的端口，其连接来自两个系统](#a-port-of-a-host-whose-connections-come-from-two-systems)。

<a id="the-mux-id-of-a-host"></a>
#### 主机的 mux id

监听主机和拨号它的端口的主机可能来自不同的生成：来自不同的项目，或来自同一份描述中彼此看不到的分支。它们每一个都必须在代码中放入同一个字节。AdHocAgent 根据一个项目的主机计算出来的数做不到这一点，因为每个项目都有自己的主机列表。因此，mux id 保存在描述文件中，AdHocAgent 只读取它。

**这里没有干净的解决办法。** 一个分支看不到其他分支。AdHocAgent 只做它能安全做到的那一点：找到拨号某个多路复用器却没有 mux id 的主机，给它分配一个。其他所有决定都由你来做：两台主机想要同一个字节时由哪台主机保留它，以及哪些字节已不再使用。只有你知道你掌控哪些文件和哪些主机，以及现场还有哪些设备在拨号。

mux id 是主机所在行末尾的一个十进制数：

```csharp
/** project
    <see cref='Plant'/>ǍŦƈŗč

    hosts
    <see cref='Hub'/>ÿ
    <see cref='Sensor'/>Ā 0
    <see cref='Contract.Gateway'/> 1
*/
```

- `Sensor` 是本项目的一台主机，它拨号 `Hub` 的多路复用器。它的行上先是它的编号（`Ā`），然后是它的 mux id `0`。
- `Hub` 在端口上监听，不拨号任何多路复用器，因此它的行上没有 mux id。
- `Contract.Gateway` 是下层项目 `Contract` 的一台主机。AdHocAgent 从不为了分配一个数而编辑另一个项目的文件。因此，它在本项目的编号表中重复这台主机的行，不带主机的编号，并把 mux id 写在那里。在项目接口的作用域中能解析到的地方，名字带上它的项目名来写，否则写全名。

AdHocAgent 在每次运行时遵循以下规则：

1. **编号表中的值按原样采用。** AdHocAgent 读取根项目以及它扩展的每个项目的 `hosts` 表。如果不止一个编号表给一台主机赋值，离根项目更近的项目的编号表胜出：先是根项目，然后是它扩展的项目，再然后是这些项目扩展的项目。如果距离相同的两个项目给一台主机不同的值，运行停止并指出这两行。请解决它：保留一个值，或把值写进根项目的编号表。
2. **拨号多路复用器却没有值的主机得到一个值。** 只有拨号根项目的某个多路复用器的主机才得到 mux id。监听主机不需要它。新值是这些项目的任何编号表都没有占用的最小字节，且从不是 0x47。AdHocAgent 把它写进根项目的编号表并报告：“The host ... dials a multiplexer and had no mux id: it gets N”。在一次运行中得到值的多台主机按主机的顺序得到它：先按它们项目的槽位，再按它们的编号。
3. **写下的字节从不再次分配。** 即使它的主机在这份描述中不再拨号多路复用器也是如此，因为在另一个分支中这台主机可能仍在拨号。AdHocAgent 不释放字节。要释放一个字节，请手工从行中删除它的数，或删除这一行。
4. **同一台主机的两个拨号方不共用一个字节。** 如果拨号同一台监听主机的多路复用端口的两台主机有相同的 mux id，运行停止并指出这些行。给其中一台主机另一个字节。由哪台主机保留这个字节，由你决定。
5. **带 HTTP 的端口上没有 0x47。** mux id 为 71 的主机拨号带 `HTTP<Host>` 的多路复用器时，运行停止。
6. **字节用尽时，运行停止。** 如果除 0x47 之外的每个字节都被编号表中的某台主机占用，新主机就得不到字节。这时请把所有分支放在一起看，找出那些有 mux id 但在任何分支中都不拨号多路复用器的主机，手工释放它们的字节。AdHocAgent 无法替你做这件事：它只看到一次运行的项目。

你可以像编号表中的任何数一样手工编辑 mux id（[手工编辑编号](#editing-the-numbers-by-hand)）。改变的 mux id 对这台主机以及它拨号的每个端口都是一次线上变更：把它们一起生成、一起部署。

> [!WARNING]
> 彼此看不到的两个分支可能给两台不同的主机分配同一个字节。这只在两台主机都拨号的端口上才是问题，而只有看到这两台主机的项目才能声明这样的端口。当你创建这样的项目时，AdHocAgent 检查它的端口的字节（规则 4），你在那里解决冲突。你在自己的代码中组合在一个端口后面的两个多路复用器（见[一个端口背后的多代服务器](#server-generations-behind-one-port)）对 AdHocAgent 不可见：请自己让它们的拨号方的字节各不相同。

一个字节足以指出一条连接，原因如下：

- 共享主机是每条列出连接的当事方。
- 两台主机之间最多有一条物理连接（见[连接](#connections)）。
- 解析器只允许一台主机为一条连接拨号某个多路复用器。

因此，每条列出连接的远端都是不同的主机。上面的规则 4 让这些主机的 mux id 各不相同，因此拨号主机的字节恰好指出一条连接。

[同一类型两台主机之间的连接](#connecting-two-hosts-of-one-type)遵循同样的规则。它的拨号主机具有共享主机的类型。因此，它的字节是该类型的 mux id。一个消息代理端口可以同时服务客户端和其他消息代理：

```csharp
struct Client : Host{ }
struct Broker : Host{ }

interface ClientBroker : Connects<Client, Broker>{ /* ... */ }
interface InterBroker  : Connects<Broker, Broker>{ /* ... */ }

interface BrokerPort : Multiplex<(ClientBroker, InterBroker)>{ }   // Client 的字节 -> ClientBroker，Broker 的字节 -> InterBroker
```

字节之后，套接字就是该字节所指连接的普通套接字。这个字节的代价是**每个套接字一次，从不按 pack 计**。首字节之后，列出的连接在线上的字节与没有多路复用器时相同。连接的声明不引用多路复用器。多路复用器改变的是你**部署**连接的方式，它不改变连接本身。

当运行时加密传输层时（[变换链](#transform-chains)中的握手），这个字节不加密。它是套接字上的第一个字节，位于握手之前。握手和 pack 都在这个字节之后。

<a id="declared-once-chosen-at-deployment"></a>
### 声明一次，部署时选择

多路复用器声明哪些连接*可以*共享一个端口。它不强制这些连接共享端口。每条列出连接的生成代码既能在自己的端口上工作，也能在多路复用端口上工作。每一侧在配置连接时做出自己的选择：

- **监听主机**把多路复用器交给它的服务器。或者不交，像没有这个声明时一样，在自己的端口上服务某条连接。
- **拨号主机**得到一个实参，说明它拨号的端口是否多路复用。如果端口是多路复用的，连接在所有其他数据之前发送那个字节。

![同一台主机 Fleet 的三种部署方式。第一种：每条 Connection 一个端口和一个服务器实例。第二种：所有 Connection 共用一个多路复用端口，由首字节选择 Connection。第三种：混合方式，公开的 Connection 共享一个多路复用端口，Diagnostics 保留自己的端口。](docs/img/multiplex-shapes.zh-CN.svg)

| 部署形态 | 代价与适用场景 |
|:--|:--|
| **每条连接一个端口** | 每条连接一个监听器、一个端口、一条防火墙规则和一张证书。当你必须单独访问、单独保护或单独重启某条连接时，使用这种形态 |
| **一个多路复用端口** | 一个监听器、一个要发布的地址、一张要续期的证书、一个要在 NAT 上打的洞 |
| **混合** | 公开的连接共享一个端口。`Diagnostics` 保留自己的端口，只有服务 LAN 能访问这个端口 |

一台主机可以拥有多个多路复用器，每个端口一个。一条连接最多属于一个多路复用器，因为一条连接恰好到达一个端口。

> [!WARNING]
> 确保两侧一致。不要向直连端口发送这个字节。不要不带这个字节拨号多路复用端口。这两种错误都等同于拨错端口。直连端口会把这个字节读作第一个 pack 的开头。多路复用端口会把第一个 pack 的第一个字节读作主机的字节。

下表展示 `Fleet` 的配置：443 是多路复用端口，8443 是 `Diagnostics` 的直连端口。[接线一个多路复用端口](#wiring-a-multiplexed-port)一节给出这个配置的代码。

| 呼叫方                     | 拨号端口 | `mux` | 结果 |
|:---------------------------|:-----:|:-----:|:----------------------------------------------------------------------------------------------------------------------------------|
| `Telemetry` 上的 `Vehicle`   |  443  | true  | ✓ `Vehicle` 的字节选中 `Telemetry` |
| `Diagnostics` 上的 `Service` | 8443  | false | ✓ 该端口只服务 `Diagnostics` |
| `Diagnostics` 上的 `Service` | 8443  | true  | ✗ `Service` 的字节被读作第一个 pack 的开头 |
| `Telemetry` 上的 `Vehicle`   |  443  | false | ✗ 第一个 pack 的第一个字节被读作主机的字节。未知的字节会关闭套接字。已知的字节会把它放到错误的连接上 |

多路复用器只涉及拥有该端口的主机。因此，[`.cs~` 影响报告](#evolving-a-protocol)显示：多路复用器的改动只波及那台主机。拨号该端口的主机总是用自己的 mux id 开始套接字。端口上的其他连接不改变这一点。报告在拨号主机的连接上显示它的字节：“multiplexed: on the port of X, the byte N”。字节改变时，报告的这一行也随之改变。

<a id="several-kinds-of-peer-several-generations-behind-one-port"></a>
### 一个端口之后的多种对端、多代

同一个后端的各个对端往往只有一个共同点：它们拨号的地址。例如车辆、操作员控制台和技术员的诊断工具。每种对端是一台主机，有自己的连接。多路复用器把它们全部放在一个端口之后。

车辆的第二代固件也这样处理。在 AdHoc 中，新一代是一台有自己连接的新主机，而不是 pack 中的版本字段。[协议的演进](#evolving-a-protocol)说明原因，以及什么是线上变更。`Vehicle` 和 `VehicleLegacy` 有不同的 mux id。因此，两台主机拨号同一个端口，每台主机到达自己的连接：

- `TelemetryLegacy` 保留已部署固件所针对的 pack 和状态机。没有人编辑它。
- 你可以自由修改 `Telemetry`。
- 处理器不需要知道自己在和哪一代固件通信。每一代有自己的生成代码。首字节在第一个 pack 到达之前就给出了这个信息。
- 要让一代退役，就删除它。把 `VehicleLegacy` 和 `TelemetryLegacy` 连同它们在编号表中的行一起删除。留在表中的行会让下次运行停止。然后把 `TelemetryLegacy` 从 `FleetPort` 的元组中移除。元组中仍列出三条连接。多路复用器至少列出两条连接。如果一次退役让端口上只剩一条连接，就把已退役的连接留在元组里（见[协议的演进](#evolving-a-protocol)）。

> [!WARNING]
> 当一代设备仍可能拨号时，不要让它退役。删除 `VehicleLegacy` 及其行后，它的 mux id 重新空出，下一台开始拨号多路复用器的主机可能得到它。现场的老设备继续发送它构建时得到的字节，这个字节随后到达那台新主机的连接。其他主机的 mux id 不变。为了在老设备仍可能拨号时保持这个字节，把已退役的主机及其连接保留在多路复用器中。

两代的 pack 可以同在一个作用域中。这时，带 `[KeepName]` 或 `[SkipName]` 过滤器的[命名 Pack Set](#pack-sets)可以为其连接选择一代的 pack。过滤器把模式与 pack 在项目之下的路径比较，不含命名空间。因此，把模式锚定在名字的一个段上。例如，`(^|\.)V2\.` 保留所有名为 `V2` 的容器中的 pack。

<a id="server-generations-behind-one-port"></a>
#### 一个端口背后的多代服务器

后端也可以这样做。`FleetV2` 是一台新主机：`Fleet` 的副本，加上新增内容和修正。新的对端 `VehicleV2` 和 `DashboardV2` 是与 `FleetV2` 通信的新主机。一个多路复用器只有一台共享主机。因此，`FleetV2` 得到自己的多路复用器：

```csharp
interface FleetPort   : Multiplex<(Telemetry,   Console)>{ }     // Fleet   - 第 1 代，已冻结
interface FleetV2Port : Multiplex<(TelemetryV2, ConsoleV2)>{ }   // FleetV2 - 第 2 代
```

两代仍然可以在一个进程里、一个端口后面运行。为此，把两个多路复用器组合成一个函数，并把它交给服务器（Java）：

```java
IntFunction< AdHoc.Connection.Internal > both = id -> {
    AdHoc.Connection.Internal in = Fleet.FleetPort.DEFAULT.apply( id );
    return in != null ? in : FleetV2.FleetV2Port.DEFAULT.apply( id );
};
```

![两代服务器 Fleet 和 FleetV2 在一个进程里、一个端口后面运行。所有对端都拨号这个端口：第一代的对端 Vehicle 和 Dashboard，以及第二代的对端 VehicleV2 和 DashboardV2。一个组合函数先问 FleetPort，再问 FleetV2Port。因此，每个套接字都到达自己那一代的 Connection。](docs/img/multiplex-generations.zh-CN.svg)

生成的多路复用器对它不服务的字节返回 `null`。如果没有一个字节同时由两个多路复用器服务，组合就从不需要猜测。这里每个第二代的对端都是新主机，而 AdHocAgent 给新主机分配的是任何编号表都没有占用的字节，因此这些字节各不相同。

组合是你的代码，AdHocAgent 看不到它。它把同一台监听主机的各个端口放在一起检查，但 `Fleet` 和 `FleetV2` 是两台主机。因此，你必须自己确保组合在一起的多路复用器没有共同的拨号主机，并且它们的拨号方有不同的 mux id，在你手工编辑 mux id 之后也一样（[主机的 mux id](#the-mux-id-of-a-host)）。当你让第 1 代退役时，把 `Fleet.FleetPort` 从组合中移除。

<a id="the-life-of-a-multiplexed-socket"></a>
### 一个多路复用套接字的一生

![一个套接字在多路复用端口上的一生。呼叫方连接并发送一个字节。多路复用器从池中取出一个 Connection，并把它放到套接字上。pack 双向传送，每个 pack 不附加任何东西。套接字关闭时，Connection 回到池中。](docs/img/multiplex-socket.zh-CN.svg)

1. 呼叫方连接：使用 TCP，或使用 TCP 加 WebSocket 升级。
2. 呼叫方的连接发送一个字节 `Telemetry.id`。这个字节就是 `Vehicle` 的 mux id。
   - 它在**每个**新套接字上发送这个字节，重连之后也一样。
   - 它在所有其他数据之前发送这个字节。
   - 如果队列中已有数据，这个字节与那些数据在同一次发送中发出。
3. 监听侧用这个字节调用 `FleetPort.apply(id)`。这次调用从池中取出一个 `Telemetry` 连接对象，并把它放到套接字上。然后连接收到 connect 事件和 `OnOpen()`，与在自己的端口上一样。
   如果字节未知，监听侧关闭套接字。它把失败（“A multiplexed port has no connection for the byte N”）发送给服务器的 `onFailure`。
4. pack 双向传送。不给它们附加任何东西。
5. 套接字关闭时，传输槽位保留连接对象。
   - 如果该槽位上的下一个套接字指出的是**同一个**连接，它直接取回该对象。
   - 如果它指出的是另一个连接，保留的对象用 `External(null)` 释放。该对象运行它的 `Connection Release` 区域，并回到自己的池中。

直连端口不执行第 2、3 步。呼叫方不发送这个字节，连接就是端口工厂创建的那一个。

<a id="what-the-generator-produces-for-a-multiplexer"></a>
### 生成器为多路复用器生成什么

| 位置                                   | 内容                                                                                                                                                                                          |
|:----------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 每个列出的连接，**两侧** | `id`（Java 中为 `id()`，Rust、Swift、C 和 C++ 中为常量 `MUX_ID`）：与共享主机相对的远端主机的 mux id。例如，`Telemetry.id` 就是 `Vehicle` 的 mux id。两侧的这个数相同。呼叫方发送它，多路复用器读取它 |
| 其他每个连接，各侧 | `id` 为 `-1`，没有 `MUX_ID`：本项目没有任何多路复用器列出这条连接，所以它没有字节。从看到多路复用器的项目生成拨号多路复用端口的主机（[一个主机的端口，其连接来自两个系统](#a-port-of-a-host-whose-connections-come-from-two-systems)） |
| 共享主机，每个列出的连接  | `Connection.pool`：等待呼叫方的连接对象。`External(null)` 把一个对象归还池中                                                                                                |
| 共享主机，每个列出的连接  | 注入点 `Connection pool size: a power of two`。你写在那里的值加到指数上。默认的 `2` 最多保留 4 个空闲对象                                         |
| 共享主机，每个列出的连接  | 注入点 `Connection Release`。它在对象回到池中时运行                                                                                                             |
| 共享主机                         | 一个以声明命名的类 `Fleet.FleetPort`。它有每个连接各一个工厂字段（`new_Telemetry`、`new_Console`……）、`apply(uid)`，以及一个就绪实例 `DEFAULT`                  |

<details>
<summary>Java 中生成的多路复用器</summary>

对于 Fleet 的例子，生成的 Java 多路复用器是下面的形状。这些字节是拨号主机的 mux id。第一次运行时，AdHocAgent 按主机的顺序分配了它们：`Vehicle` 0、`VehicleLegacy` 1、`Dashboard` 2 和 `Service` 3：

```java
class FleetPort implements java.util.function.IntFunction< AdHoc.Connection.Internal > {
    public java.util.function.Supplier< AdHoc.Connection.Internal > new_Telemetry       = Telemetry.Connection.pool::acquire;
    public java.util.function.Supplier< AdHoc.Connection.Internal > new_TelemetryLegacy = TelemetryLegacy.Connection.pool::acquire;
    public java.util.function.Supplier< AdHoc.Connection.Internal > new_Console         = Console.Connection.pool::acquire;
    public java.util.function.Supplier< AdHoc.Connection.Internal > new_Diagnostics     = Diagnostics.Connection.pool::acquire;

    @Override
    public AdHoc.Connection.Internal apply( int uid ) {
        switch( uid ) {
            case 0: return new_Telemetry.get();       //由 Vehicle 拨号
            case 1: return new_TelemetryLegacy.get(); //由 VehicleLegacy 拨号
            case 2: return new_Console.get();         //由 Dashboard 拨号
            case 3: return new_Diagnostics.get();     //由 Service 拨号
            default: return null;
        }
    }

    public static final FleetPort DEFAULT = new FleetPort();
}
```

</details>

池有上限，并且从不阻塞：

- 如果池为空，它新建一个连接对象。
- 如果池已满，它丢弃被释放进来的对象。

池的大小是池为下一批呼叫方保留的空闲对象数量。它不是同时呼叫方数量的上限。要保留 32 个空闲对象而不是 4 个，在 `Connection pool size: a power of two` 区域写 `+ 3`（2² × 2³ = 2⁵）。

`FleetPort` 是一个把字节变成连接对象的简单函数。服务器只调用这个函数。你可以：

- 在任何 `new_...` 字段中设置自己的工厂，
- 像上面那样组合多个多路复用器，
- 自己编写这个函数。

> [!IMPORTANT]
> 池化的连接对象依次服务一个又一个呼叫方。生成的代码在每次关闭时重置它自己的数据。你在连接自己的字段中保存的数据，必须由你的代码清除。在 `Connection Release` 区域中清除，在连接关闭时也要清除。原因是：如果同一传输槽位上的套接字指出同一连接，它会不经过 `Connection Release` 直接取回该对象（上面第 5 步）。

<a id="wiring-a-multiplexed-port"></a>
### 接线一个多路复用端口

监听主机把多路复用器交给它的服务器。多路复用器就是把首字节变成连接的函数。然后传输层工厂只创建裸传输层。这个 Java 示例有一个用于公开连接的多路复用端口，以及一个用于 `Diagnostics` 的直连端口：

```java
var engine = new Network.TCP.Engine( "Fleet", Runtime.getRuntime().availableProcessors(), 1024 );

var pub = new Network.TCP.Server( "Fleet",
                                  Network.TCP.WebSocket::new,            // 裸传输层……
                                  Fleet.FleetPort.DEFAULT,               // ……首字节挑选连接
                                  Network.TCP.onFailurePrintConsole,
                                  engine,
                                  new InetSocketAddress( 443 ) );

var lan = new Network.TCP.Server( "Fleet diagnostics",                   // 一个直连端口：一条连接，没有首字节
                                  host -> {
                                      var ext = new Network.TCP.WebSocket( host );
                                      new Diagnostics.Connection().External( ext );
                                      return ext;
                                  },
                                  new InetSocketAddress( 8443 ) );
```

<details>
<summary>C# 中的多路复用端口</summary>

同一个多路复用端口的 C# 版本：

```csharp
var pub = new Network.TCP.Server( "Fleet",
                                  host => new Network.TCP.WebSocket( host ),
                                  Fleet.FleetPort.DEFAULT.apply,
                                  Network.TCP.onFailurePrintConsole,
                                  1024, 0, null,
                                  new IPEndPoint( IPAddress.Any, 443 ) );
```

</details>

拨号主机给出实参 `mux`。Java、C# 和 TypeScript 中：

```java
var vehicle = new Network.TCP.WebSocket.Client< Telemetry.Connection >( "vehicle", ext -> new Telemetry.Connection(),
                                                                        Network.TCP.onFailurePrintConsole,
                                                                        new Network.TCP.Engine( "vehicle", 1, 1024 ),
                                                                        true );   // mux
```

<details>
<summary>C# 和 TypeScript 中的客户端</summary>

```csharp
var vehicle = new Network.TCP.WebSocket.Client< Telemetry.Connection >( "vehicle", ext => new Telemetry.Connection(),
                                                                        Network.TCP.onFailurePrintConsole, 1024, mux: true );
```

```typescript
const dashboard = new Network.WebSocketClient( "dashboard", ext => new Console.Connection(),
                                               Network.Host.onFailurePrintConsole, 1024, true );   // mux
```

</details>

裸 TCP 客户端（`Network.TCP.Client`）接受同样的 `mux` 实参。AdHocAgent 也是这样一个呼叫方。它通过 WebSocket 或裸 TCP 拨号生成器的多路复用端口。地址决定用哪一种：

```csharp
new Network.TCP.Client< Connection >( "tcp_client", ( ext ) => new Connection(), Network.TCP.onFailurePrintConsole, 1024, mux: true )
    .Connect( url, 10_000, report );
```

生成的连接有一个无参构造函数。服务器或客户端用 `External(ext)` 把它放到自己的套接字上。

| 侧                       | Java | C# | TypeScript                                    |
|:---------------------------|:----:|:--:|:----------------------------------------------|
| 监听，多路复用     |  ✓  | ✓ | ✓：Node（`TcpServer`、`WebSocketServer`）和 Cloudflare Worker |
| 拨号一个多路复用端口 |  ✓  | ✓ | ✓：字节位于第一个 WebSocket 帧的开头 |

浏览器没有服务器。因此，浏览器中的 TypeScript 主机总是多路复用连接的拨号侧。

<a id="relayed-connections-in-a-multiplexer"></a>
### 多路复用器中的中继连接

多路复用器也可以列出共享主机**不是**当事方的连接。这样的连接是**中继的**：

- 中继连接的一台主机拨号该端口。共享主机接受这台主机的套接字。
- 共享主机在一条隧道中发送中继连接的字节。这条隧道经过共享主机与中继连接另一台主机之间的物理连接。这条物理连接就是**承载连接**。

中继连接的两台主机不需要彼此直接连接。

```csharp
struct Browser : Host{ }
struct Admin   : Host{ }
struct Mobile  : Host{ }
struct Edge    : Host{ }   // 拥有公开端口
struct Backend : Host{ }   // 只能从 Edge 到达

interface Console     : Connects<Browser, Edge>{ /* ... */ }
interface AdminLink   : Connects<Admin,   Edge>{ /* ... */ }
interface EdgeBackend : Connects<Edge,    Backend>{ /* ... */ }   // 承载连接
interface Query       : Connects<Mobile,  Backend>{ /* ... */ }   // Edge 不是它的当事方

interface EdgePort : Multiplex<(Console, AdminLink, Query)>{ }
```

![多路复用器的中继情形。Browser 和 Admin 拨号 Edge 的端口，到达 Console 和 AdminLink。Edge 自己服务这两条连接。Mobile 用 Mobile 的字节拨号同一端口，对应 Query，即 Mobile 与 Backend 之间的连接。Edge 在经过 EdgeBackend 的隧道中发送 Query 的字节。EdgeBackend 是 Edge 与 Query 某一端之间唯一的物理连接。从 Edge 到 Mobile 的第二条连接被打了叉，说明为什么承载连接必须唯一。](docs/img/dev-19-mux-relayed.zh-CN.svg)

解析器这样读取 `EdgePort`：

1. **共享主机**是至少两条列出连接的当事方。它作为当事方的列出连接也比任何其他主机多。`Edge` 是 `Console` 和 `AdminLink` 的当事方。其他每台主机只是一条连接的当事方。因此，`Edge` 拥有该端口。
2. **共享主机直接服务它作为当事方的列出连接。** 本章其余部分展示的就是这种情形。
3. **共享主机不是当事方的列出连接**（`Query`）需要恰好一条承载连接。承载连接是共享主机与 `Query` 两台主机之一之间的一条物理连接。它不是虚拟连接，也不是修改器。这里，`EdgeBackend` 把 `Edge` 与 `Backend` 相连。另一台主机 `Mobile` 拨号该端口。因此，`Query` 的字节是 `Mobile` 的 mux id。
4. 多路复用器不必列出承载连接。

规则 3 有两种失败。每种失败都是一个错误，有自己的消息：

| 情形                                                                             | 消息（节选）                                                                                                                                            |
|:--------------------------------------------------------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 中继连接的两台主机都没有与共享主机的物理连接 | “... can relay it only in a tunnel over a physical connection with one of its hosts, and there is none. Declare one, or take `Query` out of the multiplexer.” |
| 两台主机都有这样的连接                                                                   | “... both its hosts have a physical connection with `Edge` ... It is not clear which of them dials the port. Take `Query` out of the multiplexer.”            |

中继连接从与 pack 相同的 id 序列中得到一个线路 ID。这是它的隧道在承载连接上的 id，与[虚拟连接](#virtual-connections-and-relays)相同。AdHocAgent 把这个 id 写在[编号表](#numbers-tables)中该连接编号的后面。一条连接最多只能被一个多路复用器中继。

<a id="what-the-parser-checks-for-a-multiplexer"></a>
### 解析器为多路复用器检查什么

| 检查                                   | 规则                                                                                                                                                                                                         |
|:----------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **至少两条连接的元组** | `Multiplex<(A, B)>`。单独一条连接没有可共享端口的对象                                                                                                                                                                                                   |
| **只能是连接**                    | 每个元素都是用 `Connects<L, R>` 声明的连接。解析器拒绝主机、pack、`Modify<>` 修改器或 `VirtuallyConnects<…>`                                                                                                                                 |
| **每条连接一次**                | 多路复用器不把一条连接列出两次                                                                                                                                                                                                         |
| **一台共享主机**                     | 一台主机是至少两条连接的当事方，并且作为当事方的连接比任何其他主机多。在左侧还是右侧不重要。这台主机拥有该端口                                                                                                                             |
| **中继连接**                 | 共享主机不是当事方的列出连接需要恰好一条承载连接。见[多路复用器中的中继连接](#relayed-connections-in-a-multiplexer)                                                                                                          |
| **每台拨号主机一条连接**     | 一台主机最多为一条连接拨号某个多路复用器。原因是：套接字用拨号主机的字节指出它的连接                                                                                                                                                        |
| **mux id**                              | 每台拨号多路复用器的主机都有一个 mux id。编号表中的 mux id 为 0..255。离根项目距离相同的两个编号表不给一台主机不同的值。同一台主机的各端口的两个拨号方不共用一个字节。带 HTTP 的端口的拨号方都没有 0x47。见[主机的 mux id](#the-mux-id-of-a-host) |
| **主机放得进一个字节**                 | 一个项目连同它扩展的项目最多有 256 台主机，因为 AdHocAgent 用主机的索引（一个字节）告诉生成器是哪台主机。主机在它自己的项目中的编号为 0..255                                                                                                                                                                                                |
| **每条连接一个多路复用器**      | 一条连接最多属于一个多路复用器。如果两个多路复用器有相同的一组连接，解析器给出专门的消息（“Keep one of them”）                                                                                                                                |
| **UDP 与 TCP 分开**               | 一个端口是 UDP 端口或 TCP 端口。多路复用器只列出 [UDP 连接](#sessions-guaranteed-delivery-udp)或只列出 TCP 连接。把 `[UDP]` 连接放进它们自己的多路复用器                                                                                                                                                               |
| **HTTP**                                | `HTTP<Host>` 指出端口所属的主机，最多一次，并且只能与 TCP 连接并列（[多路复用端口上的 HTTP](#http-on-a-multiplexed-port)） |
| **像连接一样放置**            | 直接声明在项目作用域中。它的名字与连接的名字在同一个命名空间中。因此，多路复用器和连接不能同名，导入之后也不行（[复用描述](#reusing-descriptions)）。它可以列出从其他项目导入的连接 |

<a id="multiplexers-and-tunnels"></a>
### 多路复用器与隧道

[`VirtuallyConnects`](#virtual-connections-and-relays) 连接在隧道中经过中继主机。它从不到达自己的端口。因此，多路复用器没有要为它选择的东西，解析器拒绝元组中的这种连接。

上面的中继连接是相反的情形。它们是物理的 `Connects` 连接。它们的拨号侧到达端口，共享主机自己把它们放进隧道。

相关：

- [连接](#connections)：每对主机一条连接，同一类型的两台主机。
- [编号表](#numbers-tables)：主机编号、线路 ID。
- [协议的演进](#evolving-a-protocol)：作为主机的各代、`.cs~` 报告。
- [虚拟连接与中继](#virtual-connections-and-relays)：承载连接与隧道。
- [会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)。

---

<a id="numbers-tables"></a>
## 编号表

*模型：**project → host → connection → actor → state → branch → pack**：身份 · 流程：描述 → **AdHocAgent 维护编号** →
生成器*

AdHocAgent 给描述的每个实体一个**编号**：项目、它的主机、连接、Actor、状态、分支和 pack。实体在各次运行之间保留这个编号。你可以重命名一个 pack、把一台主机移到文件末尾，或给连接排序。编号不变。因此，线上什么都不变，你在[自定义代码区域](#deployment-and-smart-merge)里的代码也留在原处。

编号就在描述文件本身中：

- 在文件顶部的文档注释中，即**编号表**，
- 在分支特性中的短标记中，例如 `/*Ā*/`。

AdHocAgent 在第一次 `.cs` 运行时写出编号，并在之后的每次运行中让它们保持最新。改动编号时，它向日志写入 `The numbers tables of <file> are updated`。通常你不写也不读这些编号。把它们留在文件中，让 AdHocAgent 维护它们，并遵守本章的规则。但编号并没有被锁定。当你知道某个编号为什么必须不同时，手工编辑它。见[手工编辑编号](#editing-the-numbers-by-hand)。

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
            [l____________("📍|base|trial")/*Ā*/]    // /*Ā*/ - 这个分支的编号，由 AdHocAgent 写出
            [____________r("📍|trial")/*ÿ*/]
            struct Start{ }
        }
    }
}
```

在 pack 的行上，十进制数（`1`、`0`）是 pack 的**线路 ID**。在线上，线路 ID 位于 pack 之前。只有分支发送的 pack 才有线路 ID。只作为字段类型的 pack、枚举或常量集，得到一个没有线路 ID 的行。线路 ID 之后的文本（`common | geo | 📍`）是 pack 的**标签**。表的这一部分始终属于你（[pack 的标签](#tags-of-a-pack)）。

<a id="a-wire-id-is-unique-on-a-connection"></a>
### 线路 ID 在一条连接上唯一

接收方靠线路 ID 区分 pack，而一个接收方属于一条连接。因此，线路 ID 必须在携带该 pack 的每条连接上唯一，两个方向都算。在其他地方它不必唯一：

- **一个 pack 在它的所有连接上只有一个线路 ID。** 在携带该 pack 的每条连接上，没有其他 pack 有这个 id。
- **从不经过同一条连接的两个 pack 可以有相同的 id。** 因此，id 保持很小，一个 id 在线上只占很少的字节。一个项目可以在许多连接上各有少量 pack。这时，无论 pack 总共有多少，它的 id 都保持一个字节。
- **新 id 是该 pack 在它的连接上遇到的 pack 和隧道中最小的空闲 id。** 如果它遇到你所扩展项目的 pack，id 高于这些 pack 中最高的 id。这样，被扩展的项目可以增长，并取用它接下来的 id。
- **隧道**是虚拟连接，或多路复用器中继的连接。它从同一个 id 序列中得到一个 id。这个 id 在携带该隧道帧的每条连接上唯一。AdHocAgent 在隧道自己的连接上给隧道中的 pack 编号。
- **id 250 到 255** 在每条连接上都留给生成的代码自己创建的服务 pack。
- **id 的宽度在整个项目中相同。** 它是最大的 id 所占的字节数。在某条连接携带超过 250 种 pack 和隧道之前，宽度是一个字节。
  一个项目可以扩展另一个项目并超过这个界限。这时，它在被扩展项目的连接上也写 2 字节的 id。但由被扩展项目生成的代码，或由建立在它之上的另一个项目生成的代码，在那里写一个字节。两端互相无法理解。AdHocAgent 在每次运行时用消息 `The pack ids take 2 bytes on the wire here and 1 in …` 告诉你这一点，并给出决定宽度的那个 id。要么由同一个项目生成这些连接的两端，要么让 id 保持相同的字节数。

```csharp
interface ClientToStore    : Connects<Client, Store>    { [l____________<Order>] [____________r<Invoice>] struct Start { } }
interface StoreToWarehouse : Connects<Store, Warehouse> { [l____________<Stock>] [____________r<Price>]   struct Start { } }

// ClientToStore 上 Order 0、Invoice 1；StoreToWarehouse 上 Stock 0、Price 1
```

当一个 pack 多走一条连接时，会有代价。在那条连接上，该 pack 可能遇到另一个 id 相同的 pack。这时两个 pack 之一必须得到新 id，在它经过的所有连接上都要改。例如，让 `Store` 也向 `Client` 发送 `Price`。这时在 `ClientToStore` 上，`Invoice` 和 `Price` 都是 1。经过连接较少的那个 pack 得到新 id，因为这样改变的主机更少。AdHocAgent 告诉你改了什么，以及如何改为移动另一个 pack：

<details>
<summary>AdHocAgent 显示的警告</summary>

```
[21:34:37 WRN] 2 packs meet on ClientToStore under one wire id 1: Invoice moved
  ┌─
  │ ClientToStore carries 2 packs that want the wire id 1. Its receiver tells packs apart by their id,
  │ so on ClientToStore only one of them can have it:
  │
  │     Price     your project   ✓ has 1
  │     Invoice   your project   ✗ moved to 2   - your hosts only: regenerate them
  │
  │ ✓ To give the id to another of them, edit your file and run again:  {work}\Shop.cs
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

移动了的 id 改变该 pack 每条连接上的协议。重新生成这些连接的主机，并一起部署它们。相遇的 pack 可以来自不同的项目：两个库，或一个库和你的项目。这时，被移动的 pack 不再与它所属的项目兼容。[手工编辑编号](#editing-the-numbers-by-hand)说明如何选择，以及如何避免这种情况。

**让不必相遇的 pack 保持分开。** 必须经两条连接到达同一台主机的 pack，得到一个在两条连接上都空闲的 id。如果另一侧的主机各不相同，[多路复用器](#multiplexing)给它们一个端口。它让各条连接保持分开，每条连接有自己的 id。因此，两个协议的 pack 可以到达同一台主机，而没有 id 移动。

<a id="identity-in-a-table-position-in-a-pack"></a>
### 表中的身份，pack 中的位置

描述中有两类项，AdHoc 用两种不同方式区分它们：

- **实体**是项目、它的主机、连接、Actor、状态、分支和 pack。AdHoc 靠它们的**编号**区分它们。编号从不依赖声明的名字或位置。你可以在 IDE 里重命名一个 pack、把一台主机移到文件末尾，或给连接排序。这不改变线上的任何东西，也不改变[自定义代码区域](#deployment-and-smart-merge)里的任何东西。
- **字段**没有编号。AdHoc 靠位置区分字段。字段在线上的位置取决于它的种类和声明的顺序（[值如何变成字节](#how-values-become-bytes)）。基元类型字段也是如此。如果你改变一个 pack 的字段顺序，在线上就得到另一个 pack：

```csharp
class Position { float lat; float lon; }   // 已部署
class Position { float lon; float lat; }   // ✗ 另一个 pack：旧的对端把 lon 读成 lat
```

[值如何变成字节](#how-values-become-bytes)解释布局。[协议的演进](#evolving-a-protocol)说明布局对已部署的协议意味着什么。

![两列。左列标题为“numbered - identity”。它列出 project、host、connection、actor、state、branch 和 pack。每一项都带一个小编号徽章。一条注释说明，重命名、移动这些声明或改变它们的顺序不改变任何东西。箭头从徽章指向把编号用作键的项。这些项是 pack 的线路 ID、主机在多路复用端口上的字节和自定义代码区域。右列标题为“positional - order”。它展示 pack PositionV2，含字段 float lat 和 float lon。一个箭头指向按相同顺序排列的线上字节条：id、lat、lon。两个字段顺序相反时，字节条显示 id、lon、lat。一个标记说明这在线上是另一个 pack。](docs/img/dev-20-identity-vs-order.zh-CN.svg)

<a id="tags-of-a-pack"></a>
### pack 的标签

pack 行上编号之后的所有文本都是 pack 的**标签**。标签是你写在那里的任何词、符号或 emoji。分支可以按标签选择 pack。它的 `KeepDoc` / `SkipDoc` 模式把 pack 的标签与它的文档注释一起搜索。所有项目的 packs 表中的标签都包括在内（[Pack Set](#pack-sets)）。因此，你可以给 pack 打一次标签，然后不必列出它们的名字，就能把它们发送到正确的连接：

```csharp
    /** packs
        <see cref='BackendServer.ReplyInts'/>ă                      7 backend | 📊
        <see cref='BackendServer.ReplySet'/>Ą                       8 backend | 📊
        <see cref='FrontendServer.QueryDatabase'/>ā                 5 frontend | query | 🔍
    */
    // ...
        interface BackendConnection : Connects<FrontendServer, BackendServer>{
            [l____________("🔍")/*Ā*/]     // 前端发送标为 🔍 的 pack：QueryDatabase
            [____________r("📊")/*ÿ*/]     // 后端用标为 📊 的 pack 回应：ReplyInts、ReplySet
            struct Start{ }
        }
```

模式查找的是子串。例如，`base` 也会选中文档注释中有“database”一词的 pack。

AdHocAgent 重新写表时保留你的标签。例外如下：

| 你写的                                            | AdHocAgent 保留的        | 原因                                                    |
|:--------------------------------------------------|:-------------------------|:--------------------------------------------------------|
| ✗ `2024 sensors`：以数字开头的标签                | `sensors`                | AdHocAgent 把 pack 编号后面的数字读作它的线路 ID        |
| ✗ `raw <b>bytes</b>`：文本中有 `<`                | `raw`，即 `<` 之前的部分 | `<` 开始文档注释的一个 XML 元素                         |
| 开头或结尾的空格、`/`、`*`                        | 去掉它们后的文本         | 它们是注释的填充字符                                    |
| 连续多个空格                                      | 一个空格                 | AdHocAgent 重新连接这些词                               |

✓ 把标签写成不以数字开头、不含 `<` 的词。例如：`sensors | 2024`、`client | auth | 🔑`。

<a id="keeping-the-numbers-right"></a>
### 保持编号正确

**用 IDE 重命名。** IDE 的重命名功能把表中的 `cref` 与声明一起改掉。编号留在实体上。手工重命名之后，表的行指向一个已不存在的名字，下一次运行停止：

```csharp
// ✗ class Point3 被手工改名为 Point；表里仍然写着
        <see cref='Point3'/>Ā                                       1 common | geo | 📍
// "The numbers tables name what the description does not have: `<see cref='Point3'/>` (…)
//  Deleted? Their lines go. Renamed by hand? Rename it in the line too: the number is its identity, and a new one is a new entity."

// ✓ 把这一行也改名：编号 Ā、线路 ID 和标签保持不变
        <see cref='Point'/>Ā                                        1 common | geo | 📍
```

**删除实体时连同它的行一起删除。** 实体删除后留下的行给出同样的消息。消息把所有这样的行一起列出。在控制台中，AdHocAgent 请你选择：

- `1`：AdHocAgent 写表时去掉这些行，运行继续。
- `2`：运行停止，由你改正改了名的行。

从脚本运行、`.cs~` 比较或在只读文件上运行时，运行停止并显示列表。这时手工删除这些行。分支的标记随它们的声明自动消失。

**不要为了“清理”删除行。** 被删除的行让它的实体成为新实体。实体得到一个新编号。pack 可能得到新的线路 ID，主机失去它的 mux id：如果它拨号某个多路复用器，下一次运行给它最小的空闲字节，这可能是另一个字节。自定义代码区域不再匹配。只要还有其他行，你就不能删除项目自身的行。消息是：“The numbers tables of X have no line for the project itself ... restore the line”。

**不要给两个实体同一个编号。** 编号表中复制的一行，或复制的 `/*…*/` 标记，可能让同类的两个实体得到同一个编号。这时运行停止，退出码 66：“These have the same number …: … One is probably a copy of the other. …”。删除副本的编号：它在编号表中的行，或它的 `/*…*/` 标记。下一次运行给副本一个新编号。复制分支时，删除它的标记。下一次运行给该分支一个空闲编号。

**永远不要把一个项目的行复制到另一个项目中。** AdHocAgent 拒绝两个编号相同的项目：“The projects A, B have one number ... one is a copy of the other. Delete the number of the copy - its project line in the numbers table - and the next run gives it a new one.” AdHocAgent 第一次给新项目编号时，显示这个编号以及编号所代表的日期（`MyProject is a new project: its number is ..., born 2026-10-04 08:44:30.167`）。消息用这个日期指出项目。

**合并之后。** 一个文件中的两行可能给出同一个线路 ID。例如，复制一行之后，或合并的两边都新增了 pack 时，就会这样。这时 AdHocAgent 给出警告，保留一个线路 ID，并给其余的 pack 分配新 id。如果表把同一个实体列出两次，或给一个实体两个编号，运行停止（见下表）。

**保持文件可写。** 如果只读描述的编号表已经完整，AdHocAgent 照原样使用它。如果它需要新编号，运行在 AdHocAgent 发送数据之前停止（“... is read-only, and its numbers tables need new lines ...”）。原因是：AdHocAgent 无法把新编号保存在文件中。下一次运行重新分配编号，结果可能不同。这样，之前构建的主机就无法与之后构建的主机互相理解。一次被强行停止的运行可能让文件成为只读。见[`.cs` 任务的陷阱](#pitfalls-of-the-cs-task)。

**把编号表与描述一起纳入版本控制。** 它们是描述的一部分。AdHocAgent 也维护描述所[扩展](#reusing-descriptions)的每个项目的表。当这些项目的编号变化时，它重新写入它们的文件。

**不要用表的词作为项目接口文档注释的开头。** 表的词是 `packs`、`imported`、`project`、`hosts`、`connections`、`actors`、`states` 和 `roles`。如果其中一个词是项目接口前置文档注释的第一个词，AdHocAgent 就把这个注释读作表。项目体内的 `/** ... */` 是普通的文档注释。

早期版本的 AdHocAgent 把标记放在 pack、主机、连接或 RPC 方法的名字之后。如果你的描述中有这样的标记，下一次运行会把它们移入表中。你什么都不用做。

<a id="hosts-numbered-in-their-own-project"></a>
#### 主机：在自己的项目中编号

每个项目给它自己的主机编号，就像给它的连接和 pack 编号一样。新主机得到它的项目中最小的空闲编号，从 0 开始。以下规则适用：

- **主机编号只在它自己的项目中标识这台主机。** 在一个项目及其导入的项目范围内，完整 uid 标识主机。完整 uid 是主机所在项目的槽位，然后是主机的编号。两个扩展同一个项目、但彼此不扩展的项目，可以给它们的主机相同的编号。例如，`Product` 和 `Operations` 都扩展 `Contract`（[示例：两个系统之间的契约](#example-a-contract-between-two-systems)）。这不是错误。
- **现有的编号永不改变。** 你扩展的项目可以新增主机，但它从不给你的主机分配新编号。你的主机的自定义代码区域保留它们的键。
- **主机编号是一个字节，0..255。** 因此，一个项目自己最多有 256 台主机。连同它扩展的项目，一个项目也最多有 256 台主机。
- **主机编号不在线上。** 主机拨号一个[多路复用器](#multiplexing)时，它的首字节是它的 **mux id**：它所在行上主机编号之后的十进制数，`<see cref='TrialClient'/>Ā 0`。下层项目的主机在自己的一行上得到 mux id，不带它的编号：`<see cref='Library.Client'/> 1`。见[主机的 mux id](#the-mux-id-of-a-host)。
- **退役的主机释放它的编号。** 如果你删除 `TrialClient`（上面的编号 1）和它的行，项目的下一台新主机就得到编号 1。它的 mux id 也空出来了。如果旧设备仍可能拨号，把已退役的主机及其连接保留在多路复用器中（[协议的演进](#evolving-a-protocol)）。

<a id="errors-that-stop-a-run"></a>
#### 停止运行的错误

| 错误 | 含义 |
|:--|:--|
| “The numbers table line ... has no number after `/>`.” | 一行丢失了它的编号 |
| “The numbers tables name X twice: at ... and at ...” | 一个实体有两行 |
| “... lists X, which is not numbered in a table. Remove the line.” | 为没有表格行的项写了一行，例如 `TYPEDEF` 或 `Actor0` |
| “... lists X of the project Y: a project numbers only its own entities.” | 为导入项目的实体写了一行 |
| “... gives X n number(s), but it has m to number.” | 编号个数不对，常见于 RPC 方法的行 |
| “... gives X no number. Only a pack or a virtual connection of an imported project is listed by its id alone.” | 本项目的实体所在行只有线路 ID、没有编号 |
| “X has the mark /\*...\*/ and the number ... in the numbers table ... Keep one of them.” | 旧描述留下的标记与表格不一致 |
| “The project X has n numbers after its name ... keep the one it was born with and delete the others.” | 有多个项目标记 |
| “The hosts table line ... gives X the mux id N: a host opens a multiplexed port with one byte, 0..255.” | mux id 大于 255 |
| “The hosts table of the file names X twice: at ... and at ...” | 一个编号表中有两行给同一台主机 mux id |
| “The hosts table of P ... gives X a mux id, but it is not a host.” | mux id 写在不是主机的行上 |
| “... gives the host X of the project Y a mux id, and P does not extend Y.” | 为 P 看不到的项目重复了主机行 |
| “The host X has different mux ids in the hosts tables of projects that stand equally near to R” | 离根项目距离相同的两个编号表不一致：保留一个值，或把它写进根项目 |
| “The hosts that dial the multiplexed ports of X share the mux id N” | 同一台主机的两个拨号方有同一个字节：给其中一个另一个字节 |
| “The host X dials the multiplexer M ..., which serves HTTP, with the mux id 71” | 带 HTTP 的端口上出现 0x47 |
| “The host X dials a multiplexer and has no mux id, and every byte but 0x47 is held ...” | 没有空闲字节：手工释放不再使用的 mux id |

<a id="editing-the-numbers-by-hand"></a>
### 手工编辑编号

AdHocAgent 自己给所有项编号，这是常规的做法。手工编辑是你做出的决定，而不是例行任务。只要自动编号对你是正确的，就不要编辑编号。但编号表是你文件中的普通文本。当你明白某个编号为什么必须不同时，就修改它。编号表允许这样做。常见的理由如下：

- **你扩展的库新增了 pack**，落在你自己的 pack 已经取得 id 的连接上。你想与这个库保持兼容（[当你扩展的库新增 pack](#when-a-library-you-extend-gains-packs)）。这是最常见的情形。
- **你扩展的两个项目的 pack 在一条连接上相遇。** 你选择其中哪个在那里保留它的 id（[当你扩展的两个项目在一条连接上相遇](#when-two-projects-you-extend-meet-on-one-connection)）。
- **两个项目必须就一个线路 ID 达成一致，而它们各自编号。** 例如，扩展同一个契约项目的两个系统（[示例：两个系统之间的契约](#example-a-contract-between-two-systems)）。
- **已部署的对端以某个 id 发送一个 pack**，你的描述必须保留或接管这个 id。
- **合并或复制**让两行得到同一个 id，你想自己选择由哪个 pack 保留它。你不想让 AdHocAgent 来选择。

**编辑你自己项目的表。永远不要编辑你所扩展项目的表。** 你扩展的项目往往不属于你。它可能是一个库、某个供应商的协议，或与另一个团队共享的契约：

- 你不掌控它。
- 它的拥有者可能改动它。
- 其他项目也可能扩展它，它们的主机照原样使用它的编号。

你自己的项目属于你。因此，在那里修改编号：在你自己的 pack 的行中，或在 `imported packs, sent under an id of this project` 一节中。被导入的文件保持它的拥有者写下的样子。

**保留原项目的 pack 的 id。** 你可以用你项目的 id 发送一个导入的 pack。这个 id 可以由你写入，也可以由 AdHocAgent 把 pack 移到那里。这时在线上，它不再是原项目的那个 pack。在这个 pack 上，你的主机与所有由原项目构建的主机互相无法理解。只有当你的主机在这个 pack 上从不与原项目的主机相遇时，才给导入的 pack 一个你项目的 id。如果它们会相遇，就在你自己的 pack 中腾出冲突的 id，如下一节所示。

<a id="when-a-library-you-extend-gains-packs"></a>
#### 当你扩展的库新增 pack

你的项目经常必须使用一个不属于你的协议。例如：某个供应商的设备协议、另一个团队的库，或由其他组织维护的公开标准。它的 pack 已经有了线路 ID，运行中的设备和程序正在发送它们。要与它们保持兼容，就扩展这个库并添加你需要的 pack。不要把它的 pack 复制进你自己的项目。副本得到的是你项目的 id，而不是库的 id。

你自己连接上的你自己的 pack 从不与库的 pack 相遇。无论库添加什么，它们的 id 都不与库的 id 冲突（[线路 ID 在一条连接上唯一](#a-wire-id-is-unique-on-a-connection)）。当你把自己项目的一个 pack 放到库的一条连接上时，它们才会相遇。这里是 `Alarm`，它被加到了供应商的 `DeviceToCollector` 上：

```csharp
public interface MyProduct : com.vendor.Telemetry        // DeviceToCollector：Reading 0、Ack 1 - 它的设备使用的 id
{
    class Alarm  { int level; }                          // 在供应商的连接上：AdHocAgent 给它 2，高于供应商在那里的 id
    class Status { int s; }                              // 在你自己的连接上：0，它不遇到供应商的任何 pack

    interface PanelToCollector : Connects<Panel, Collector> { [____________r<Status>] struct Start { } }
    interface DeviceAlarms : Modify<com.vendor.Telemetry.DeviceToCollector> { [l____________<Alarm>] struct Alarms { } }
}
```

库继续独立地变化。然后它的作者给 `DeviceToCollector` 添加了 `Calibrate`。库在那条连接上的下一个空闲 id 是 2。你的 `Alarm` 在那条连接上已经有 id 2。在你的下一次运行中，你文件中的 id 保留：

- `Alarm` 保持 2。
- AdHocAgent 把 `Calibrate` 移到你项目的一个空闲 id。

因此，你的项目自身保持一致。但在 `Calibrate` 上，它与供应商的设备不兼容。AdHocAgent 在这次运行以及之后的每次运行中都告诉你这一点，直到你解决冲突：

<details>
<summary>关于丢失兼容性的报告</summary>

```
[21:50:31 WRN] Compatibility with Telemetry is lost on DeviceToCollector: 2 packs want the wire id 2
  ┌─
  │ DeviceToCollector carries 2 packs that want the wire id 2. Its receiver tells packs apart by their id,
  │ so on DeviceToCollector only one of them can have it:
  │
  │     Alarm       your project   ✓ has 2
  │     Calibrate   Telemetry      ✗ moved to 3   - incompatible with Telemetry
  │
  │ ✓ To give the id to another of them, edit your file and run again:  {work}\MyProduct.cs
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
<summary>终端中报告的颜色</summary>

在终端中，报告带有颜色：

| 项                                                                    | 颜色   |
|:----------------------------------------------------------------------|:-------|
| 名字                                                                  | 青色   |
| 保留的 id 和 `✓`                                                      | 绿色   |
| 移动的 id、`✗`、丢失的兼容性和要删除的行                              | 红色   |
| 要写入的行                                                            | 绿色   |
| 附注                                                                  | 暗色   |

`NO_COLOR` 关闭颜色。`FORCE_COLOR` 在重定向的日志中保留颜色。

</details>

要保持兼容，在你自己的文件中执行报告给出的步骤：

1. **删除库 pack 被移动的那一行**，它在 `imported packs, sent under an id of this project` 一节中。
2. **腾出你自己 pack 的 id。** 删除它编号之后的线路 ID（`<see cref='Alarm'/>ÿ`），保留编号。

下一次运行时，AdHocAgent 发现这些 id 不见了：

- 库的 pack 从库得到它的 id。`Calibrate` 是 2，与供应商的设备上相同。
- 你自己的 pack 得到一个新的空闲 id。`Alarm` 变成 3。

然后重新生成发送或接收 `Alarm` 的那些你的主机，并重新部署它们。它的 id 变了，而它的两端都属于你。

- **你必须执行两步。** 如果只删除被移动的行，你的 pack 仍有这个 id。这时下一次运行会再次移动库的 pack，并显示同样的报告。两步都做了，报告就不再出现。
- **删除线路 ID 比删除整行好。** 没有行的 pack 对 AdHocAgent 来说是新的。它可能得到另一个编号，你必须移动它的自定义代码区域中的代码（[保持编号正确](#keeping-the-numbers-right)）。只失去线路 ID 的 pack 保留它的编号和区域。
- **不要修改库的文件。** 它不属于你（[见上文](#editing-the-numbers-by-hand)）。

<a id="when-two-projects-you-extend-meet-on-one-connection"></a>
#### 当你扩展的两个项目在一条连接上相遇

一个项目可以扩展多个其他项目，它们各自从 0 开始给自己的 pack 编号。只要每个项目的 pack 走它们自己的连接，所有 pack 都保留自己的 id。两条连接上的两个 pack 可以有相同的 id。只有当一条连接同时携带两个项目的 pack 时，才会冲突。这时接收方必须区分每个 pack，在那条连接上只有一个 pack 能保留这个 id。例如，如果一条连接携带 `Alpha` 的 pack、`Beta` 的 pack 和你项目的一个 pack，三个都想要 0：

<details>
<summary>关于三个 pack 想要同一个 id 的报告</summary>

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
  │ ✓ To give the id to another of them, edit your file and run again:  {work}\Both.cs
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

在那条连接上，你的项目最多与两个库中的一个保持兼容。由你选择是哪一个库。依据你的项目在那里遇到的主机来决定：选择其已部署主机在该 pack 上与你的主机通信的那个库。你把这个选择写在自己的文件中。两个库的文件都不变。

通常报告的最后一个答案更好：**不必合并的，就不要合并。** 一个项目的 id 在它自己的连接上是安全的。因此，让每个库的 pack 留在它自己的连接上。如果一台主机必须在一个端口上接收两个库，就在[多路复用器](#multiplexing)中列出它们的连接：

- 对端拨号同一个端口。
- 每个套接字的首字节选择它的连接。
- 每条连接保留自己的 id。

因此，每个 pack 保留它的库给它的线路 ID。每个库中已部署的设备继续与你的主机协同工作。

你最常编辑的是 pack 的**线路 ID**。它是 pack 编号之后的十进制数。下表说明每种编辑在下一次运行中的效果：

| 你在 pack 的行上做的 | 下一次运行 |
|:--|:--|
| 删除线路 ID，保留编号：`<see cref='Job'/>ÿ` | pack 得到在它的所有连接上都空闲、并且高于它遇到的导入 pack 的最小 id。它的编号和它的自定义代码区域保持不变 |
| 写一个它遇到的任何 pack 都没有的 id：`<see cref='Report'/>Ā     9` | 这个 id 保留。其他 pack 可以在这个 pack 不经过的连接上使用它 |
| 写一个本项目另一个 pack 在共享连接上已有的 id | 报告“… packs meet on XY under one wire id 7”。经过连接更多的那个 pack 保留这个 id。其他 pack 得到空闲 id。对其中每一个，报告给出改为把 id 给它的那些行 |
| 写一个你扩展的项目在共享连接上给了它自己 pack 的 id | 你的 id 保留，导入的 pack 移到一个空闲 id。AdHocAgent 把这个 id 写入 `imported packs, sent under an id of this project` 一节。此后每次运行都报告“Compatibility with … is lost”，并附上恢复兼容的行 |
| 写一个 250 到 255 之间的 id | 这些 id 留给服务 pack。pack 移到一个空闲 id，AdHocAgent 给出报告 |

**编号**本身是名字后面的身份标记。它们遵循同样的逻辑，但影响更大：改变或删除的编号就是另一个实体。得到新编号的 pack 可能得到新的线路 ID。你必须手工移动旧编号的自定义代码区域中的代码（[部署与智能合并](#deployment-and-smart-merge)）。只为修复而改变编号，按本章消息的说明去做。例如，修复复制来的一行，或被复制项目的行。

改变的线路 ID 就是改变的协议。重新生成所有发送或接收该 pack 的主机，并一起部署它们。每次改变字节的编辑之后都这样做（[协议的演进](#evolving-a-protocol)）。

主机的 **mux id**，即 `hosts` 一节中主机编号之后的十进制数，也由你来编辑。改变的 mux id 改变这台主机在多路复用端口上打开的每个套接字的首字节。重新生成这台主机以及它拨号的主机，并一起部署它们。删除一个 mux id 就释放这个字节。冲突和不再使用的字节只能手工解决：见[主机的 mux id](#the-mux-id-of-a-host)。

<a id="pitfalls-of-the-numbers-tables"></a>
### 编号表的陷阱

| ✗ 不要 | ✓ 应该 |
|:--|:--|
| 在没有明确原因时改动编号、线路 ID 或标记 | 让 AdHocAgent 维护它们。有理由时手工编辑（[手工编辑编号](#editing-the-numbers-by-hand)） |
| 手工重命名声明而不改表格行 | 用 IDE 重命名，或把这一行也改名 |
| 为了“清理”删除行 | 只在删除声明的同时删除它的行 |
| 连同 `/*…*/` 标记一起复制状态或分支 | 删掉副本里的标记 |
| 写 `2024 sensors` 或 `a <b>` 这样的标签 | `sensors \| 2024` |
| 在旧设备仍可能拨号多路复用端口时删除主机 | 把主机及其连接保留在多路复用器中，直到不再有设备发送它的字节 |
| 让描述保持只读或不纳入版本控制 | 保持它可写，并和它的表一起提交 |

---

<a id="evolving-a-protocol"></a>
## 协议的演进

*流程：描述，已编辑 → **AdHocAgent `.cs~`：这次编辑波及哪些主机** → 生成器 → 部署被波及的主机*

已部署的协议会继续变化：pack 得到新字段，对话得到新状态，新类型的对端出现。对这些变化，AdHoc 不在 pack 中使用版本字段，也不在字段上使用标签。两个事实让这种做法可行：

- **描述决定线上传输什么。** 在线上，pack 是它的线路 ID，后接它的字段。字段的位置取决于它们的种类和声明的顺序。字节中没有任何东西说明它们来自描述的哪一次编辑。改变这些字节的编辑造出的是另一个协议。这时你要重新生成两端的主机，并一起部署它们。
- **已部署、又无法更新的一代，你不编辑它。** 对端的新一代是一个**新主机**，有自己的连接。你在同一份描述中把它声明在旧主机旁边。旧一代保持原样。

在 AdHoc 生成代码之前，`.cs~` 任务告诉你一次编辑波及哪些主机以及原因。本章解释一次编辑改变什么、如何添加新一代，以及完整的影响报告。

<a id="how-packs-and-peers-are-told-apart-on-the-wire"></a>
### 在线上如何区分 pack 和对端

只有三样东西标识线上的数据。它们都不是名称：

| 什么 | 在线上 | 定义于 |
|:--|:--|:--|
| 接下来是哪个 pack | 它的**线路 ID**，字节数在整个项目中固定 | [编号表](#numbers-tables) |
| 哪个字段是哪个 | 它的**位置**：字段按声明顺序排成序列，字段上没有标签 | [值如何变成字节](#how-values-become-bytes) |
| 哪个对端拨入了多路复用端口 | 拨号主机的 **mux id**：一个字节，每个套接字一次 | [多路复用](#multiplexing) |

其他一切都留在描述和生成的代码中。它们不在线上传输：

- pack、字段、主机和状态的名称，
- 注释，
- 声明在文件中的顺序。

编号表保存每个实体的身份。因此，重命名或移动一个声明时，它保留自己的编号和线路 ID。

<a id="what-changes-the-wire-and-what-does-not"></a>
### 什么会改变线上字节，什么不会

| 编辑 | 在线上 | `.cs~` 报告说它波及 |
|:--|:--|:--|
| 增删一个字段（在任何位置） | **另一个 pack** | 每个发送或接收该 pack 的主机，以及每个处理由它构建的 pack 的主机 |
| 改变字段的类型、取值范围、长度限制、varint 编码、可为空性或字段上的变换链 | **另一个 pack** | 同样的主机 |
| 改变 pack 或字段的自定义特性 | 无变化：该特性变成生成的代码中的一个常量 | 同样的主机 |
| 同一序列中的两个字段交换位置 | **另一个 pack** | 同样的主机。报告页写明“In N packs fields changed places” |
| 把一个基元类型字段移过字符串、集合、pack 类型字段或可为空字段 | 无变化：两个序列保持不变 | 没有主机 |
| 改变 pack 的变换链 | 该 pack 的**另一些字节** | 同样的主机（[变换链](#transform-chains)） |
| 一个分支开始或停止发送某个 pack，于是该 pack 得到或失去线路 ID（见表下的说明） | **另一些 ID** | 发送该 pack 的那些连接的主机 |
| 改变枚举或常量集 | **另一些值** | 每个处理由它构建的 pack 的主机，以及把它作为常量携带的主机 |
| 改变连接、它的 Actor 或状态：分支、转移、超时、分支的 pack | **另一些流程**：主机可以发送什么、何时发送 | 该连接的两台主机 |
| 改变主机的声明：它的语言、它的实现设置 | 无变化 | 该主机 |
| 改变多路复用器 | 第一个字节之后无变化 | 拥有该多路复用器端口的主机 |
| 添加或删除一台主机，或改变一个项目的槽位 | 首字节不变：其他主机的 mux id 保持不变。拨号多路复用器的新主机得到一个空闲字节 | 新增或删除的主机的各条连接的主机 |
| 在 `hosts` 表中改变一台主机的 mux id | 该主机拨号的每个多路复用端口上出现**另一个首字节** | 该主机每条多路复用连接的两台主机（[主机的 mux id](#the-mux-id-of-a-host)） |
| 用 IDE 重命名 pack、主机、连接、Actor 或状态（编号不变） | 无变化：名称不在线上传输 | 该实体的主机：它们生成的名称会改变 |
| 重命名字段 | 类型和位置不变时无变化 | 该 pack 的主机。报告显示删除了一个字段、新增了一个字段，因为字段没有编号 |
| 改变文件中声明的顺序（pack、主机、连接） | 无变化 | 没有主机 |
| 编辑注释 | 无变化 | **没有主机**。报告单独列出被编辑的注释 |
| 编辑分支用来选择 pack 的注释或标签（`KeepDoc` / `SkipDoc`，[Pack Sets](#pack-sets)） | 如果分支现在选中了另一些 pack，则是**另一些 ID 和流程** | 状态发生变化的连接的主机。报告仍单独列出注释本身 |

当一个 pack 得到或失去线路 ID 时，其他 pack 和服务 pack 保留它们的 ID。因此，从不接收新 pack 的对端仍能理解发送方。只有一个例外：如果最大 ID 超过 255，项目的所有 ID 都占两个字节。

“波及”的意思是：该主机生成的代码由那个实体构成，所以你必须重新生成这台主机。它并不总是意味着线上字节变了。例如，重命名会波及该实体的主机，但新旧对端仍然互相理解。如果线上字节变了，就重新生成每个被波及的主机，并把它与它的对端一起部署。

<a id="the-order-of-fields-is-part-of-the-wire-format"></a>
#### 字段顺序是线上格式的一部分

字段没有编号，也没有标签：它的位置标识它。生成器把一个 pack 的字段分成两个序列：

- 一个序列包含字符串、pack 类型字段、集合和可为空字段，
- 另一个序列包含单个基元类型字段（数字、布尔值、枚举、Value Pack）。

同一种类、同一宽度的字段保持它们在描述中的顺序。确切的布局见[值如何变成字节](#how-values-become-bytes)。

```csharp
class Position { double lat; double lon; string note; }                // 已部署

class Position { double lat; string note; double lon; }                // ✓ 无变化：lon 只是移过了一个字符串
class Position { double lon; double lat; string note; }                // ✗ 另一个 pack：lat 和 lon 交换了位置
class Position { double lat; double lon; string note; float speed; }   // ✗ 另一个 pack：新增字段，即使在末尾
class Position { double lat; double? lon; string note; }               // ✗ 另一个 pack：可为空的 lon 移到了另一个序列
```

> [!IMPORTANT]
> **基元类型字段也不例外。** 你可以交换同一序列中的两个字段。这时每个发送或接收该 pack 的主机，都会在一个字段的位置读到另一个字段的值。例如，如果你在已部署的 pack 中交换 `float lat; float lon;`，连接的两端会把纬度读成经度。

结果：

- 如果同一序列中的两个字段交换位置，该 pack 就是**线上的另一个 pack**。重新生成每个发送或接收该 pack 的主机，并一起部署这些主机。
- 如果一个基元类型字段移过一个字符串，两个序列保持不变。什么都不变。
- 新字段在任何位置都不安全：有了新字段，该 pack 就是另一个 pack。AdHoc 不原地改变 pack。如果某一代必须保留旧布局，它就保留旧 pack。见[新一代就是一个新主机](#a-new-generation-is-a-new-host)。
- 你可以把字段排成新的顺序，让描述易读（按名称，或按含义分组）。这个新顺序会改变协议。它不是外观上的改动。编辑注释则相反：它改变生成的代码的文档，不改变主机的任何行为。

影响报告把序列中的每一次顺序变化都看作 pack 的变化。它不试图证明某个新顺序是安全的。

<a id="a-new-generation-is-a-new-host"></a>
### 新一代就是一个新主机

对端的第二代不是 pack 中的版本字段。它是**第二台主机**，带**第二条连接**。在下面的例子中，现场固件为 2.x 的车辆和固件为 3.x 的车辆是同一份描述中的两台主机。这两台主机各有通往后端的连接和自己的 pack：

<details>
<summary>示例：同一份描述中的两代车辆</summary>

```csharp
using org.unirail.Meta;

namespace com.fleet
{
    public interface FleetProtocol
    {
        class PositionV2   // 固件 2.x 就是针对它构建的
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
        struct Fleet : Host { }          // 后端

        ///<see cref = 'InCS'/>
        struct VehicleLegacy : Host { }  // 固件 2.x，仍在现场

        ///<see cref = 'InCS'/>
        struct Vehicle : Host { }        // 固件 3.x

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

`VehicleLegacy` 和 `Vehicle` 有不同的 mux id。因此，两代可以拨入 `Fleet` 的同一个端口。多路复用器 `FleetPort` 把每个套接字交给它那一代的连接（[多路复用](#multiplexing)）。没有多路复用器时，每条连接有自己的端口。

![同一份描述中的两列。左边是冻结的一代：mux id 为 1 的主机 VehicleLegacy、连接 TelemetryLegacy 和 pack PositionV2。这一列有一把锁和注释“已部署，从不编辑：这里的编辑会波及现场的设备”。右边是自由的一代：mux id 为 2 的主机 Vehicle、连接 Telemetry 以及 pack Position 和 Alarm。它的注释是“可自由更改：加字段、改类型、加状态”。两条连接都终止于后端主机 Fleet。在那里，一个带多路复用器 FleetPort 的端口读取每个套接字的第一个字节，把套接字交给 TelemetryLegacy 或 Telemetry。冻结一列外的虚线框标注为“AdHocAgent .cs~ 不得列出 VehicleLegacy”。](docs/img/dev-21-generations.zh-CN.svg)

这带来了什么：

- **旧方言被冻结，新方言是自由的。** `TelemetryLegacy` 保留已部署固件构建时所用的 pack 和流程。你可以改变 `Telemetry`，不必顾及现场的设备。例如，你可以从中删掉一个 pack、重命名一个状态或改变字段的类型。
- **处理器里没有版本分支。** 每一代有自己生成的代码和自己的状态机。处理器从不询问另一端是哪个固件。连接，或多路复用端口上的第一个字节，在第一个 pack 到达之前就决定了这一点。
- **退役就是删除。** 当你更新了最后一台旧车辆后，删除 `VehicleLegacy`、`TelemetryLegacy` 和 `PositionV2`。同时删除它们在编号表中的行：如果留下一行，下一次运行会停止。然后把 `TelemetryLegacy` 从多路复用器的元组中移除。有两个限制（见下文）。

退役的第一个限制：删除 `VehicleLegacy` 的行后，它的 mux id 就空出来了，下一台开始拨号多路复用器的主机可能得到它。仍在拨号的老设备这时就会到达那台主机的连接。如果老设备仍可能拨号，就把 `VehicleLegacy` 及其连接保留在多路复用器中。

退役的第二个限制：多路复用器至少列出两条连接，而 C# 不编译单元素元组。在这个例子中，`FleetPort` 里只剩 `Telemetry`。你也不能移除这个多路复用器。现场的 `Vehicle` 设备用它们的字节打开套接字。没有多路复用器的端口会把这个字节当作 pack 的开头读取（[多路复用](#multiplexing)）。在这样的端口上，把已退役的一代留在元组中，直到另一条连接加入这个端口。让它的主机、连接和 pack 保持冻结，原样不动。

冻结的一代保持兼容，只是因为没有任何东西编辑它，而不是因为每次编辑都很小心。“没有任何东西”要按字面理解：pack 没有保护它的字段标签。如果你添加字段、加宽类型或改变字段顺序，你就改变了线上字节。两条规则让一代保持冻结：

1. **冻结主机发送或接收的一切都随它一起冻结。** 这包括它的连接、它的状态和它的 pack。也包括这些 pack 由之构建的每个 pack、枚举或常量集。如果两代发送同一个 pack，这个 pack 属于冻结的一代。如果新一代需要改动这个 pack，就给新一代一个自己的 pack（这里是 `PositionV2` 旁边的 `Position`）。
2. **把编辑发往任何地方之前，先检查它。** `AdHocAgent .\FleetProtocol.cs~` 列出一次编辑波及的主机。如果冻结的主机在列表中，这次编辑就改变了冻结的一代。见[在流水线中守护冻结的一代](#guarding-a-frozen-generation-in-a-pipeline)。

```csharp
// ✗ 新固件需要速度，于是给 PositionV2 加上它：VehicleLegacy 被波及，2.x 设备读错每一个位置
class PositionV2 { float lat; float lon; float speed; }

// ✓ PositionV2 保持已部署的样子；新一代得到自己的 pack
class PositionV2 { float lat; float lon; }
class Position   { double lat; double lon; float speed; }
```

主机编号是稳定的：新增主机时，现有主机保留它们的编号（[编号表](#numbers-tables)）。多路复用端口上的字节同样稳定：它是主机的 mux id，保存在 `hosts` 表中，添加或删除其他主机不会改变它（[主机的 mux id](#the-mux-id-of-a-host)）。已退役一代的设备仍可能拨入。在没有设备能发送它们的字节之前，把已退役的主机及其连接保留在多路复用器中，这样它的字节就不会分配给新主机。

你也可以用同样的方式给后端分代。在旧服务器主机旁边声明一台新的服务器主机，各自有自己的多路复用器。一个端口服务这两台主机（[多路复用](#multiplexing)）。

<a id="when-separate-generations-fit"></a>
#### 何时适合把各代分开

如果你把各代保持为独立的主机，你就要让它们生成的代码并存。你仍在服务的每一代，你都要为它构建和部署代码。这适合一个已知的群体：你已发货的设备、你能列出的对端、由你掌控的退役日期。它不适合开放的生态，那里大多数对端是未知的，它们有多少代也没有上限。在那里，声明的列表（每一代一份）会无休止地增长。

<a id="the-cs-impact-report"></a>
### `.cs~` 影响报告

`.cs~` 任务把一份描述与它的上一个版本比较。它写出一个 HTML 页面，回答一个问题：**哪些主机必须更新，以及为什么**。该任务不上传任何内容，也不需要易失 UUID。它不写入两个版本中的任何一个：它读取编号表，从不重写它们。页面还以 JSON 形式给出同样的答案，供脚本使用。

![从左到右的流程。两个描述框进入一个框。第一个描述框是“current: FleetProtocol.cs plus its imports”（当前：FleetProtocol.cs 及其导入）。第二个是“previous: a file, a folder or the .description folder of the newest differing deployment backup”（上一个：一个文件、一个文件夹，或最新的有差异的部署备份的 .description 文件夹）。它们进入的框是“AdHocAgent .cs~: the same parser as the .cs task, local, nothing uploaded”（与 .cs 任务相同的解析器，本地运行，不上传任何内容）。这个框有两个输出。一个输出是控制台框，列出“have to be updated (3): Fleet, Vehicle, VehicleLegacy”。另一个输出是页面框“FleetProtocol.changes.html”，内有四个磁贴：update、new、removed、not reached。页面框底部有一条隐藏的横条，标注为“script id adhoc-impact: one line of JSON”（脚本 id adhoc-impact：一行 JSON）。一个箭头从这条横条指向框“CI script: jq / ConvertFrom-Json - fail when a frozen host is in update or removed”（CI 脚本：jq / ConvertFrom-Json，当冻结的主机出现在 update 或 removed 中时失败）。](docs/img/dev-21-impact-report.zh-CN.svg)

<a id="running-the-impact-report"></a>
#### 运行影响报告

```text
AdHocAgent .\FleetProtocol.cs~
AdHocAgent .\FleetProtocol.cs~ .\v1\FleetProtocol.cs~
AdHocAgent .\FleetProtocol.cs~ {deploy}\FleetProtocol_7~
AdHocAgent .\MyProject.cs~ .\Library.cs .\reports
```

第一个参数是当前描述，末尾加上 `~`。其他参数与 `.cs` 任务的相同：导入的 `.cs` 或 `.csproj` 文件，以及一个成为输出文件夹的文件夹。你也可以给出上一个版本。它是其他参数中第一个以 `~` 结尾的参数。通用的参数规则见 [AdHocAgent](#adhocagent)。

AdHocAgent 把页面写入 `<output folder>/<description stem>.changes.html`。如果你没有给出输出文件夹，它把页面写入工作目录。控制台按判定显示各主机（只显示非空的行）以及文件名：

```text
  have to be updated (3): Fleet, Vehicle, VehicleLegacy

[16:55:18 INF] The report is in ./FleetProtocol.changes.html
```

可能的行有四种：`new`、`have to be updated`、`removed` 和 `not reached`。然后 AdHocAgent 在默认浏览器中打开该页面。如果控制台输出被重定向，例如在脚本中，AdHocAgent 不打开浏览器。

<a id="how-the-previous-version-is-found"></a>
#### 如何找到上一个版本

| 上一个版本给定为                              | AdHocAgent 取用                                                                                                                                                                                                                                          |
|:----------------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 一个文件，`...\FleetProtocol.cs~`              | 该文件。对当前描述的每个导入，上一个文件旁边同名的文件就是该导入的上一个版本。如果没有这样的文件，AdHocAgent 把该导入视为未更改                                                                                                                             |
| 一个文件夹，`...\v1~`                          | 该文件夹中以描述名命名的文件。它按文件的方式查找导入。如果文件夹中没有这个文件，AdHocAgent 取其 `.description` 子文件夹中的文件。因此，部署备份文件夹可以直接使用。如果文件夹中两者都没有，运行停止                                                         |
| 一个 `.description` 文件夹（直接或位于备份内） | 该描述，以及作为其导入的、该文件夹中其余每个 `.cs` 文件。保存下来的描述是完整的                                                                                                                                                                           |
| 什么都不给                                    | 最近一次部署保存的描述（见下文）                                                                                                                                                                                                                          |

每次部署都会把描述及随它编译的文件复制到其备份的 `.description` 文件夹中（[部署与智能合并](#deployment-and-smart-merge)）。如果没有 `~` 参数，AdHocAgent 查找名为 `<description stem>_<n>`、并且含有 `.description/<description file name>` 的备份文件夹。它在输出文件夹和工作目录中查找。它按创建时间找出最新的文件夹。

但刚部署完时，最新的备份恰好持有磁盘上的文件，与它比较什么也显示不出来。因此，AdHocAgent 取其 `.description` 与当前描述及其导入**有差异**的最新备份。如果没有备份有差异，它取最新的备份。页面头部说明上一个版本来自何处：“named on the command line”或“saved by the deployment backed up in ...”。

如果没有任何备份持有 `.description`，运行停止（退出码 1）。例如，备份是由更早版本的 AdHocAgent 制作的时，就会这样。消息显示 AdHocAgent 搜索过的位置和一条提示：由你自己指明上一个版本，`AdHocAgent "<current>~" "<previous>~"`。

<a id="what-the-report-compares"></a>
#### 报告比较什么

`.cs` 任务的解析器在你的计算机上读取两个版本。如果某个版本无法解析，报告停止，就像生成会停止一样。报告比较生成器得到的数据：

- 主机（语言、实现设置、常量），
- pack（线路 ID、变换链、每个字段及其类型、限制、编码、特性和顺序、常量），
- 枚举和常量集，及其成员，
- 连接，及其 Actor 和状态，
- 虚拟连接和多路复用器。

你用 IDE 改名的实体保留自己的编号。报告把它显示为改名，而不是删除加新增。报告还逐 token 比较每个声明的文本。因此，上面的列表解释不了的编辑，报告也会显示。空格、换行和注释在这项比较中不计入。报告单独比较注释，注释从不把主机放进需要更新的主机列表。

<a id="what-makes-a-host-one-to-update"></a>
#### 什么使一台主机成为需要更新的主机

如果构成一台主机生成代码的某样东西有差异，这台主机就必须更新：

| 主机被波及的途径                     | 何时                                                                                                                                                                                                |
|:-------------------------------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 主机自身                             | 它的声明有差异：语言、实现设置、它的常量                                                                                                                                                            |
| 项目                                 | 项目声明有差异（其基类列表、项目级常量）。这会波及每台主机                                                                                                                                        |
| 它作为一方参与的连接                 | 该连接、它的某个 Actor 或状态有差异                                                                                                                                                                 |
| 它发送或接收的 pack                  | 该 pack 有差异。主机可以在分支中直接发送该 pack，把它携带在另一个 pack 中，或用 [trim](#trims) 把它保存为原始字节                                                                                     |
| 其 pack 由之构建的类型               | 用作字段类型的枚举、常量集或 pack 有差异，无论多深                                                                                                                                                   |
| 其连接上的保证送达                   | `Resumable` 声明有差异（[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)） |
| 它中继的虚拟连接                     | 该主机在隧道的路由上，且该虚拟连接有差异                                                                                                                                                             |
| 其端口上的多路复用器                 | 该多路复用器有差异：它的连接，或拨号它的主机的字节（“dialed by Y with the byte N”）。拨号该端口的主机只通过它的连接被波及。报告在这条连接上显示端口和字节（“multiplexed: on the port of X, the byte N”），因此改变了的字节会波及这台主机。多路复用器的其他改动不波及它                                                                                                         |
| 它在一个未更改实体中的作用           | 一个分支、一个 Pack Set 或另一个 pack 的某个字段现在把该实体带给这台主机（`now handled`），或现在不再带给它（`no longer handled`）。或者这台主机现在序列化它以前只解析的东西（`another role`） |

注释不波及任何主机。有些声明自身不是实体：Pack Set、过滤器模板、修改器、类型别名。它们通过用它们构建的实体波及主机。例如，编辑过的 Pack Set 显示为一个状态，它的分支得到了一个新 pack。编辑过的别名显示为一个字段，它的限制改变了。

每台主机得到一个**判定**：

| 判定          | 控制台行           | 含义                                                                                     |
|:--------------|:-------------------|:-----------------------------------------------------------------------------------------|
| `update`      | have to be updated | 至少一条理由波及一台既有主机                                                             |
| `new`         | new                | 当前描述新增了这台主机。它的理由只列出随它一起改变的实体                                  |
| `removed`     | removed            | 当前描述不再有这台主机                                                                   |
| `not_reached` | not reached        | 没有任何理由波及这台主机                                                                 |

<a id="the-report-page"></a>
#### 报告页面

页面采用深色主题。它以答案开头。其他所有信息都是细节，页面把它们折叠起来。

1. **头部**：项目、上一个文件和当前文件及它们的日期，以及上一个文件的来源。头部还有一份统计：
   - 需要更新的主机（含新增和移除的主机），
   - 未波及的主机，
   - 改变的实体，
   - 编辑过的注释。

   如果构成主机的任何东西都没有差异，页面会告诉你：“The two versions describe the same protocol”。
2. **需要更新的主机**：每台被波及的主机一个磁贴。先是需要更新的主机，然后是新增的主机，再是移除的主机。磁贴显示主机的语言和它的判定。它还显示理由的数量和波及该主机的前几个实体。如果字段交换了位置，一条备注会说明发生在多少个 pack 中。
3. **未波及**：变更波及不到的每台主机一个磁贴。
4. **如何判定**（折叠）：上面的规则，供怀疑某个判定的读者查阅。
5. **细节**（折叠）：
	- *什么变了、波及谁*：改变的实体对照被波及主机的矩阵。每个改变的实体有一个徽标：new、removed、renamed 或 changed。
	- *每台被波及的主机一节*。它的理由分组在“The host itself”、“Connection ... · with ...”和“Constants and types”之下。每条理由是一张卡片。卡片显示：
	  - 实体的种类，
	  - 它的名字（改名时为旧 → 新），
	  - 主机如何使用它（“sends to Fleet over Telemetry”、“receives from VehicleLegacy over TelemetryLegacy”），
	  - 有差异的属性（一个值显示为旧 → 新，一个集合显示为 − / +，一个顺序显示为旧顺序 → 新顺序），
	  - 变更前后逐行引用的声明，变更的部分有标记。

	  实体自身的文本可能没有变化。这时卡片显示变更所来自的声明：一个 Pack Set、一个类型别名或一个模板。
	- *变了，但波及不到任何主机*：有差异、但没有主机发送、接收或据以构建的实体。
	- *其他编辑过的声明*：Pack Set、模板、修改器、类型别名。
	- *编辑过的注释*（折叠）：每条编辑过的注释，标出有差异的词。没有主机必须因为这些注释而更新。

页面上的每个名字和每个行号都是一个指向**当前**描述的 `vscode://file/<path>:<line>:<column>` 链接。该链接在那个位置打开 VS Code。对已移除的实体，链接指向仍然存在的最近外层声明。

例如，对上文分代示例的一次编辑做了这些改变：

- 它在 `PositionV2` 中交换 `lat` 和 `lon`，
- 它给 `Position` 添加字段 `ushort heading`，
- 它给 `Alarm` 添加一条注释。

对这次编辑，页面：

- 列出需要更新的 `Fleet`、`Vehicle` 和 `VehicleLegacy`，
- 说明字段在一个 pack 中交换了位置，
- 显示 `PositionV2` 的卡片，写有“order of the primitive fields: lat, lon → lon, lat”，
- 把 `Alarm` 的注释放入*编辑过的注释*。

冻结的主机 `VehicleLegacy` 在列表中。因此，你必须撤销这次编辑。

<a id="the-report-for-scripts-the-adhoc-impact-json"></a>
#### 供脚本使用的报告：`adhoc-impact` JSON

页面还以一行 JSON 给出同样的答案，放在一个页面不显示的元素中：

```html
<script type="application/json" id="adhoc-impact">{"project":"FleetProtocol","previous":"…\\v1\\FleetProtocol.cs","current":"…\\FleetProtocol.cs","update":["Fleet","Vehicle","VehicleLegacy"],"new":[],"removed":[],"not_reached":[],"hosts":[{"name":"Fleet","languages":["InJAVA"],"verdict":"update","reasons":[{"kind":"Pack","name":"PositionV2","what":"changed"},{"kind":"Pack","name":"Position","what":"changed"}]},…]}</script>
```

<details>
<summary>JSON 的键</summary>

| 键                    | 它持有的内容                                                                                                                                                                                                                                                                                     |
|:----------------------|:------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `project`             | 项目的名字                                                                                                                                                                                                                                                                                       |
| `previous`、`current` | 报告比较的两个描述文件的路径                                                                                                                                                                                                                                                                     |
| `update`              | 必须更新的主机的名字                                                                                                                                                                                                                                                                             |
| `new`                 | 当前描述新增的主机                                                                                                                                                                                                                                                                               |
| `removed`             | 当前描述不再有的主机                                                                                                                                                                                                                                                                              |
| `not_reached`         | 变更波及不到的主机                                                                                                                                                                                                                                                                               |
| `hosts`               | 每台主机：`name`、`languages`（如 `"InCS"`）、`verdict`（`update`、`new`、`removed`、`not_reached`）和 `reasons`                                                                                                                                                                                     |
| `hosts[].reasons[]`   | `kind`（如 `Host`、`Pack`、`Enum`、`Constants`、`Connection`、`Virtual connection`、`Actor`、`State`、`Multiplexer`、`Project`）、`name`（实体的路径，如 `Telemetry.Start`），以及 `what`：`changed`、`new`、`removed`、`renamed`。对未更改的实体，`what` 是 `now handled`、`no longer handled` 或 `another role` |

</details>

该元素独占一行。序列化器把 JSON 中的 `<`、`>` 和 `&` 写成 `\u` 转义。因此，JSON 中没有任何内容能让元素提前结束。脚本无需 HTML 解析器即可取出 JSON：

```shell
grep -o '<script type="application/json" id="adhoc-impact">.*</script>' FleetProtocol.changes.html | sed 's/<[^>]*>//g' | jq -r '.update[]'
```

```powershell
((Select-String -Path FleetProtocol.changes.html -Pattern '(?<=id="adhoc-impact">).*(?=</script>)').Matches[0].Value | ConvertFrom-Json).update
```

<a id="guarding-a-frozen-generation-in-a-pipeline"></a>
#### 在流水线中守护冻结的一代

描述每次变更时都运行报告。如果报告显示冻结的主机被波及，就让构建失败：

```shell
AdHocAgent ./FleetProtocol.cs~ > impact.log    # 输出已重定向：不打开浏览器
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

如果没有 `~` 参数，流水线需要带有 `.description` 文件夹的部署备份。如果你没有这些备份，就把最近一次发布的描述保存在仓库中，并把它指明为上一个版本。

<a id="pitfalls-of-the-impact-report"></a>
#### 影响报告的陷阱

- **传入导入。** 报告解析两个版本。如果描述扩展了其他项目，报告就需要它们的文件，与 `.cs` 任务相同（[复用描述](#reusing-descriptions)）：

  ```text
  ✗ AdHocAgent .\MyProject.cs~                  停止，与 .cs 任务一样：缺少被扩展项目的源文件
  ✓ AdHocAgent .\MyProject.cs~ .\Library.cs
  ```

- **改名依靠编号表。** 字段没有编号。因此，报告总是把字段改名显示为一次删除加一次新增：

  | 编辑                                                    | 报告显示                            |
  |:--------------------------------------------------------|:------------------------------------|
  | 用 IDE 把 pack `Alarm` 改名为 `Warning`                 | `Alarm → Warning`，改名             |
  | 同样的改名，但 `Alarm` 的行被删除                       | `Alarm` 删除，`Warning` 新增        |
  | 字段 `Alarm.text` 改名为 `message`                      | 字段 `text` 删除，`message` 新增    |

- **波及不等于不兼容。** 如果你用 IDE 把 `Alarm` 改名为 `Warning`，报告会列出处理它的主机，因为它们生成的名称变了。但线上的字节保持不变，旧的 `Vehicle` 构建仍能与新的 `Fleet` 对话。如果你在 `PositionV2` 中交换 `lat` 和 `lon`，报告同样列出主机。但这时新旧构建会互相读错。报告说明要重新生成哪些主机。要知道新旧构建能否在一条连接上相遇，见表[什么会改变线上字节，什么不会](#what-changes-the-wire-and-what-does-not)。
- **来自旧版 AdHocAgent 的备份**没有 `.description`，不能作为上一个版本。改为指明上一个文件：`AdHocAgent .\FleetProtocol.cs~ .\v1\FleetProtocol.cs~`。

---

<a id="reusing-descriptions"></a>
## 复用描述

*模型：**项目 ← 它扩展的项目** → 主机 → 连接 → Actor → 状态 → 分支 → pack → 字段*

你不必从零开始写描述。一个项目可以完整地纳入其他项目，也可以从中取单条连接或常量集。它还可以改变所纳入的东西，而不触碰原始文件。AdHocAgent 处理三种机制：

| 机制                     | 声明为                              | 它的作用                                                                                                                               |
|:-------------------------|:------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------|
| **扩展项目**             | `interface MyProject : Library { }` | 纳入 `Library` 及它所扩展的项目的每台主机、每条连接、每个多路复用器、每个 pack、每个枚举和每个常量集                                     |
| **导入单个声明**         | 项目基类列表中的 `_<...>`           | 新增一条连接，或把一个枚举或常量集广播给每台主机                                                                                         |
| **修改导入的声明**       | `class M : Modify<Target> { }`      | 编辑 pack 的字段、移除枚举或常量集的成员、替换 pack 的特性、为主机新增语言和设置、为连接新增 Actor 和状态                                     |

你也可以用导入的连接的状态构建你项目的连接，就像用你自己的连接的状态一样。见[连接](#connections)。

<a id="extending-a-project"></a>
### 扩展项目

<a id="declaring-an-extension"></a>
#### 声明扩展

扩展其他项目的项目，是一个扩展了它们的接口的 C# 接口：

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

- **AdHocAgent 把导入的源与描述一起编译。** 把它们的文件作为额外参数传入：`.cs` 文件，或一个 `.csproj`（AdHocAgent 收集它的 `.cs` 文件）。AdHocAgent 只取描述用到的文件。例如：`AdHocAgent .\MyProject.cs .\Library.cs`。如果某个项目的源缺失，运行停止：“... is not declared in the description files given to AdHocAgent. If an imported project declares it in a file of its own, pass that file too: AdHocAgent Main.cs Imported.cs”（[AdHocAgent](#adhocagent)）。
- **所有声明都会进来。** 被扩展项目的主机、连接、多路复用器、pack、枚举和常量集成为你项目的一部分。被扩展项目所扩展的项目也是如此。你的连接可以把你的主机与导入的主机相连（上文的 `Connects<Server, Metrics>`，其中 `Server` 是 `Library` 的一台主机）。你的分支可以发送导入的 pack（`Stamp`）。当你的某条连接连到一台导入的主机时，这台主机就会被生成。一台导入的主机即使在你的项目中没有连接，只要它声明了你的连接发送的 pack，也会被生成。因此，无论你从哪个项目生成，它的 pack 都保留它们在被扩展项目中的生成名称，名称中带有这台主机的名字。
- **名字在整个组合中唯一。** 导入之后，如果两台主机同名，运行停止。两条连接同名，或一条连接与一个多路复用器同名，也是如此：“The following hosts have duplicate names after importing '...' ... This is not allowed. Please rename or remove the duplicates to resolve the conflict.”连接修改器不计入。它把自己的体交给它修改的连接，然后就消失了。因此，它可以与那条连接同名：`interface Link : Modify<Tally.Link, Participant, Participant>`。生成的代码使用连接在最先声明它的项目中的名字。
- **pack 不按名字比较。** `com.my.MyProject.Stamp` 和 `com.lib.Library.Stamp` 可以同时存在。这时在 `MyProject` 中，简单名 `Stamp` 指 `MyProject` 自己的 pack（C# 名字隐藏）。对导入的 pack 使用全名。
- **在整个组合中，每对主机一条连接。** 你的连接不能连接某条导入的连接已经连接的两台主机（[连接](#connections)）。
- **根是你运行的描述文件。** 它的第一个顶层接口就是 AdHocAgent 为其生成代码的项目。其他接口都是导入的（[描述文件](#the-description-file)）。

在扩展接口中，凡是 C# 期望类型的位置，它都按简单名找到导入的类型：`Connects<Server, Metrics>`、`Modify<Stamp>`。但文档注释中的 `<see cref="..."/>` 不会查找项目所扩展的接口。在 cref 中，使用导入声明的全名：`<see cref="com.lib.Library.Stamp.zone"/>`。

AdHocAgent 为你运行的项目保持[编号表](#numbers-tables)为最新。对这个项目直接或通过另一个项目扩展的每个项目，它也这样做。如果导入项目的编号改变，运行扩展项目时也会把这些改变写入导入项目的文件。AdHocAgent 不维护你不扩展的项目的文件。你传入这样的文件，只是为了让指向它的引用能通过编译。

<a id="numbers-across-the-imported-projects"></a>
#### 跨导入项目的编号

导入的项目保留自己的编号。它是独立的，不知道哪些项目扩展它。扩展项目围绕这些编号给自己的实体编号。下面是本章各例子所扩展的库，以及 AdHocAgent 给它的编号：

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

![上下两个面板。上面的面板“Library”显示编号为 0 的主机 Server 和编号为 1 的主机 Client。它还显示 id 为 0 的 pack Hello、id 为 1 的 Stamp、id 为 2 的 Info，以及没有 id 的 Trace。下面的面板“MyProject : Library”以灰色显示导入的主机，它们的编号保持不变。自己的主机 Metrics 在它自己的项目中编号为 0。导入的 pack 保持 id 0 到 2。自己的 pack Sample 取 id 2，高于 Stamp 的 id。Stamp 是 Sample 在 ServerToMetrics 上遇到的导入 pack。库从不发送 Trace。MyProject 以 id 3 发送 Trace，并把它列在“imported packs, sent under an id of this project”（导入的 pack，以本项目的 id 发送）区段。MyProject 的项目行显示它自己的编号，后跟一个指向上方 Library 的槽位编号。](docs/img/dev-22-numbering-across-imports.zh-CN.svg)

这对上面的 `MyProject : com.lib.Library` 意味着：

- **导入的主机和 pack 保留它们的编号。** 在 `Library` 中，`Server` 保留编号 0，`Client` 保留编号 1。当 `ServerToMetrics` 发送 `Stamp` 时，`Stamp` 保留线路 ID 1。
- **每个项目给自己的主机、连接、Actor 和状态各自编号。** 你的主机 `Metrics` 在 `MyProject` 中得到编号 0，`ServerToMetrics` 重新从 `ÿ` 开始。`Metrics` 和 `Server` 的编号相同，但它们的完整 uid 不同（[主机：在自己的项目中编号](#hosts-numbered-in-their-own-project)）。
- **你自己的 pack 取它们遇到的导入 pack 之上最小的空闲 id。** 线路 ID 在一条连接上唯一（[线路 ID 在一条连接上唯一](#a-wire-id-is-unique-on-a-connection)）。`Sample` 与导入的 `Stamp`（1）一起走 `ServerToMetrics`，于是取 2。这个 id 高于 `Sample` 遇到的导入 pack 的 id，所以库有增长的余地。如果一条连接不携带库的任何 pack，你在这条连接上的 pack 从 0 开始。
- **导入的 pack 如果它自己的项目从不发送，就得到你项目的 id。** 库只把 `Trace` 携带在 `Info` 中。如果 `ServerToMetrics` 也发送 `Trace`，`Trace` 会得到 id 3。你的 packs 表会把它列在 `imported packs, sent under an id of this project` 一节：`<see cref='com.lib.Library.Trace'/>3`。
- **冲突时，写在你的文件中的 id 保留。** 以后，库可能在一条你的 pack 也经过的连接上，把其中一个 id 给它自己的 pack。这时 AdHocAgent 把导入的 pack 移到一个空闲 id，并把这个 id 写入 `imported` 一节。导入 pack 的主机使用它自己的项目给出的 id，因此与这些主机的兼容性丢失了。在你恢复兼容性之前，AdHocAgent 每次运行都会告诉你这一点。它还显示你文件中要编辑的行（[当你扩展的库新增 pack](#when-a-library-you-extend-gains-packs)）。
- **增长的库不改变你的主机的编号。** 如果库的拥有者新增主机，你的主机保留它们的编号以及它们自定义代码区域的键。你的多路复用端口的字节也保持不变：它们是编号表中的 mux id。但库和你的项目各自都可能分配一个对方看不到的 mux id。如果库的一台主机和你的一台主机用同一个字节拨号同一台主机的端口，你的运行就会停止，你在自己的编号表中解决它（[主机的 mux id](#the-mux-id-of-a-host)）。

<a id="example-a-backend-extension-of-a-public-protocol"></a>
#### 示例：对公开协议的后端扩展

一个服务有公开协议 `PublicApi`，其中有主机 `Client` 和 `Server`。服务器一侧常常还需要一个内部协议，例如用于记录事件和检查访问权限。你可以用三种方式描述它：

1. **一份单独的描述。** 如果外部协议与内部协议不共享 pack，这种方式最好。如果两个分别生成的项目在同一个进程中，它们的运行时库需要不同的命名空间（[主机、语言、生成的代码](#hosts-languages-generated-code)）。
2. **`PublicApi` 的扩展。** 如果两个协议必须在一台 `Server` 主机中相遇，就用这种方式。扩展的连接把导入的 `Server` 与新主机相连，一台生成的 `Server` 服务两个协议。
3. **同一契约的两个扩展。** 如果两个系统各自存在、各自变化，却必须在一个接缝处相遇，就用这种方式。见[示例：两个系统之间的契约](#example-a-contract-between-two-systems)。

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

这个扩展新增两台主机：C# 的 `Archive` 和 Java 的 `Verifier`。它还新增两条从导入的 `Server` 出发的连接：

- `ServerToArchive`：在这条连接上，服务器发送事件。
- `ServerToVerifier`：在这条连接上，服务器发送请求，校验主机以两个 pack 之一回答。

带着导入的文件运行这个扩展：`AdHocAgent .\PublicApiWithBackend.cs .\PublicApi.cs`。新主机得到 `PublicApiWithBackend` 的编号，从 0 开始。`PublicApi` 的两台主机保留它们在 `PublicApi` 中的编号。

<a id="example-a-contract-between-two-systems"></a>
#### 示例：两个系统之间的契约

两个系统常常各自变化，但仍必须在一个接缝处协同工作。例如，一个产品做实际的工作：一个服务和它的工作进程。一个运维系统让产品保持运行。它构建产品的各个部件，交付它们，并把产品切换到新版本。大部分时间里，每个系统都是独立的。在接缝处（更新），两个系统必须像一个整体那样工作。

两种显而易见的描述方式都不合适：

- **两个系统共用一个项目。** 一个系统中的每次改动都会让另一个系统重新生成。而且，产品的主机带着它们从不使用的运维知识。
- **两个独立的项目。** 接缝处的程序（与产品通信的那台运维主机）需要两个项目的生成代码。但同一进程中的两个生成项目会在运行时库上冲突（[主机、语言、生成的代码](#hosts-languages-generated-code)）。

解决办法是第三个小项目：**契约**。它容纳接缝的两台主机、它们之间的连接以及这条连接的 pack。它不容纳其他任何东西。每个系统都扩展这个契约。（一个项目可以扩展多个项目，多个项目也可以扩展一个项目。）

```csharp
// Contract.cs - 接缝，并且只有接缝
namespace com.my
{
    public interface Contract
    {
        class Build    { long version; [D(+64)] string name; }
        class Accepted { long version; }

        ///<see cref = 'InJAVA'/>
        struct Engine : Host { }         // 接缝的产品一侧

        ///<see cref = 'InCS'/>
        struct Console : Host { }        // 接缝的运维一侧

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
// Product.cs - 产品：它自己的主机连接 Engine
public interface Product : Contract
{
    class Job { int id; }

    ///<see cref = 'InCS'/>
    struct Worker : Host { }

    interface EngineToWorker : Connects<Worker, Engine> { [____________r<Job>] struct Start { } }
}
```

```csharp
// Operations.cs - 运维：它自己的主机连接 Console
public interface Operations : Contract
{
    class Command { int what; }
    class Report  { [D(+200)] string text; }

    ///<see cref = 'InCS'/>
    struct Node : Host { }

    interface NodeToConsole : Connects<Node, Console> { [____________r<Command>] [l____________<Report>] struct Start { } }
}
```

你分别运行、生成和部署每个系统：`AdHocAgent Product.cs Contract.cs`、`AdHocAgent Operations.cs Contract.cs`。每个系统只部署自己这一侧：`Product` 部署 `Engine` 和 `Worker`，`Operations` 部署 `Console` 和 `Node`。

这带来了什么：

- **每个进程一个项目。** `Engine` 只由 `Product` 的代码构建，`Console` 只由 `Operations` 的代码构建。没有哪个程序携带两个运行时库。
- **接缝的两侧在设计上就在线上一致。** 契约的 pack 在两个系统中都保留契约的线路 ID（[跨导入项目的编号](#numbers-across-the-imported-projects)）。对 `Engine` 和 `Console`，`Build` 都是 0，`Accepted` 都是 1，来自同一个文件中的同一张表。
- **两个系统各自变化。** `Operations` 中新增的主机、连接或 pack 只让 `Operations` 重新生成。产品看不到这个改变。只有契约改变时，两个系统才都重新生成。两个系统自己的 pack 可以彼此有相同的 id，也可以与契约有相同的 id。例如，`Job`、`Command` 和 `Build` 都是 0，因为没有哪条连接携带其中两个。
- **接缝是可见的。** 一个系统对另一个系统所知的一切都在一个短文件中。你可以审阅这个文件，单独对它运行[影响报告](#the-cs-impact-report)，并把接缝的加密算法放到它的连接上。
- **你一次更新一个系统。** 契约是唯一必须跨版本保持兼容的部分。用新的 pack 扩充它。契约中某个 pack 的新字段会在线上形成另一个 pack。这时，重新生成两个系统，并一起部署它们（[协议的演进](#evolving-a-protocol)）。

遵守这些规则：

- **把接缝的整条连接放进契约**，而不只是它的 pack。这样 AdHocAgent 由同一个声明生成两端。
- **不要在一个系统中对契约的连接或 pack 使用 `Modify<>`。** 最上层只在它自己的生成中获胜（[用于 pack 的 `Modify<>`：替换特性](#modify-for-packs-replacing-the-attributes)）。结果，接缝的两侧会不同。改契约本身。
- **不要为迁就某一个系统而编辑契约的文件。** 它的表就是约定。如果一个系统必须改变什么，它就在自己的文件中改。

**契约增长时，什么都不会移动。** 契约新增的 pack 在契约的连接上取下一个空闲 id。两个系统自己的 pack 走它们自己的连接，所以它们的 id 在那里不会冲突。例如，给 `ConsoleToEngine` 添加 `Restart`，并运行两个系统。对 `Engine` 和 `Console`，`Restart` 都是 2，而 `Job` 和 `Report` 保留它们的 id。

只有当某个系统把它自己的 pack 放到契约的连接上时，接缝才会断开。为此，该系统必须对这条连接使用 `Modify<>`，而上面的规则禁止这样做。这时该系统的 pack 可能占着契约以后给新 pack 的 id。报告和修复方法与库新增 pack 时相同（[当你扩展的库新增 pack](#when-a-library-you-extend-gains-packs)）。在该系统的文件中，执行报告中的两个步骤。在 `imported packs, sent under an id of this project` 部分中删除契约 pack 的那一行。在该系统自己的 pack 的那一行上，删除线路 ID，保留 `/>` 后面的编号。下一次运行时，契约的 pack 重新得到它的契约 id，该系统的 pack 得到一个新的空闲 id。然后重新生成并部署该系统中发送或接收这个 pack 的主机。

<a id="a-layer-on-top-one-project-that-extends-both-systems"></a>
#### 上面一层：同时扩展两个系统的项目

有些程序必须同时看到两个系统。例如，一个仪表盘显示产品的遥测，并控制运维。给这样的程序一个自己的项目，让它扩展两个系统。在这个项目中，声明该程序与两个系统的主机之间的连接：

```csharp
// Board.cs - 仪表盘：产品和运维在它的屏幕上相遇
public interface Board : Product, Operations
{
    ///<see cref = 'InTS'/>
    struct Screen : Host { }

    interface ScreenToEngine  : Connects<Screen, Engine>  { /* 产品的遥测 */ }
    interface ScreenToConsole : Connects<Screen, Console> { /* 运维的命令 */ }
}
```

现在 `Board` 是顶层。当 AdHocAgent 由 `Board` 生成代码时，两个系统的每台主机都得到自己的代码，`Screen` 的连接也是如此。`Product` 和 `Operations` 仍然对 `Board` 一无所知，对彼此也一无所知。它们只在下方的契约中相遇。请记住这几点：

- **如果两个系统在顶层声明同一个名字，这一层就有一个名字对应两个声明。** 例如，`Product` 中的 `Heartbeat` 和 `Operations` 中的 `Heartbeat` 在 `Board` 的生成代码中会是同一个名字。AdHocAgent 在此停止，其中一个被重命名。两个系统互不扩展。因此，被重命名的是在 `Board` 基类列表中排在第二的那个项目的声明。见[生成代码中导入声明的名称](#names-of-imported-declarations-in-the-generated-code)。
- **cref 不会查找项目所扩展的项目。** 写 `Product.Engine.Status`，而不是 `Engine.Status`。
- **只有下层的声明是 `public` 时，上层才能使用它。** 没有 `public` 的嵌套 `class` 在 C# 中是私有的，上层无法指称它。
- **如果下层的 pack 必须引用上层的连接，就由上层写这个引用。** 例如，`Product` 中某个 pack 的字段通过 `Board` 的一条连接传输流：`[FromStream<IfSendingFrom<Engine, ScreenToEngine>>]`。`Product` 不知道这条连接，所以这个特性不能写在 `Product` 中。`Board` 通过该 pack 的 `Modify<>` 给出这个特性。
- **线路 ID 保持原样。** `Product` 的某个 pack 如果现在只走 `Board` 的连接，它保留 `Product` 的表给它的 id。`Board` 以这个 id 发送该 pack。`Product` 的表不会因为在它之上构建的项目而改变。

<a id="a-port-of-a-host-whose-connections-come-from-two-systems"></a>
#### 一个主机的端口，其连接来自两个系统

一个系统的主机可以为另一个系统的主机服务。例如，`Operations` 每台机器上的主机 `Agent` 把本机的负载提供给 `Product` 的仪表盘。它也照旧接收运维的工作。两条连接共用一个端口是自然的选择：机器在 DNS 中只有一个名字，在防火墙中只有一条规则。[多路复用器](#multiplexing)让一个端口服务多条连接。配置如下：

```csharp
// Operations.cs - Agent 运行在每台机器上；Console 驱动它
public interface Operations : Contract
{
    ///<see cref = 'InCS'/>+-
    struct Agent : Host { /* 它的 pack */ }
    ///<see cref = 'InCS'/>+-
    struct Console : Host { /* 它的 pack */ }

    interface ConsoleToAgent : Connects<Console, Agent> { /* 运维工作 */ }
}

// Board.cs - 覆盖两个系统的层
public interface Board : Product, Operations
{
    public struct Load { /* 机器负载的 pack */ }

    interface ScreenToAgent : Connects<Product.Screen, Agent> { /* 负载：实时数据及其历史 */ }

    /// <summary>Agent 的一个端口：仪表盘的负载与控制台的工作。</summary>
    interface AgentPort : Multiplex<(ScreenToAgent, ConsoleToAgent)> { }
}
```

![一个主机的端口，其连接来自两个系统。共有三个项目。下方是含主机 Engine 的 Product，以及含主机 Console 和 Agent 的 Operations。上方是扩展这两个项目的层 Board。Board 中有主机 Screen、连接 ScreenToAgent，以及覆盖 ScreenToAgent 和 ConsoleToAgent 的多路复用器 AgentPort。只有 Board 看到这两条连接。Agent 的端口接收 Screen 和 Console 的套接字。每个套接字都以它的主机的 mux id 开头。Screen、Agent 和 Console 由 Board 生成。Agent 监听 Board 声明的多路复用器，Screen 和 Console 拨号它，因此这三台主机都来自看到 AgentPort 的项目。Engine 由它自己的系统生成。只由 Operations 生成的 Console 没有字节：它的 id 是 -1。](docs/img/dev-22-layer-mux.zh-CN.svg)

难点，以及每个难点的解决办法：

| 难点 | 解决办法 |
|:--|:--|
| `ScreenToAgent` 连接 `Product` 的一台主机与 `Operations` 的一台主机。两个系统都看不到对方，也不可能看到：项目不知道哪些项目扩展它 | 这一层声明这条连接。这一层是唯一看到两个系统的项目 |
| 多路复用器列出它的端口服务的每条连接，所以它必须看到所有这些连接 | 这一层也声明 `AgentPort`。`AgentPort` 按原样列出下层项目的一条连接（`ConsoleToAgent`）：多路复用器可以列出它的项目所扩展的项目中的连接 |
| 监听主机的代码需要多路复用器：它各条连接的池，以及把首字节变成连接的 `AgentPort` | AdHocAgent 由这一层生成 `Agent`。一个进程容纳一次生成的代码，所以 `Agent` 的全部代码都来自这一层。从这一层路由 `Agent`，并在 `Operations` 的部署说明中给它那一行加上 `⛔`。如果两次生成写入同一个文件夹，它们会互相覆盖 |
| 每个拨号主机先发送它的字节：它的 mux id。只有看到 `AgentPort` 的项目才知道 `ConsoleToAgent` 是多路复用的 | 这一层的第一次运行给 `Screen` 和 `Console` 分配它们的 mux id，并把它们写进 `Board` 的编号表：`Console` 写在重复的一行上，`<see cref='Operations.Console'/> 0`。AdHocAgent 也由这一层生成拨号主机。这时 `id`（Rust、Swift、C 和 C++ 中为 `MUX_ID`）正是 `AgentPort` 所期待的字节。只由 `Operations` 生成的 `Console` 没有字节：它的 `id` 是 `-1`，也没有 `MUX_ID`。这些代码在 `Operations` 的系统中可以工作，但无法拨号 `Board.AgentPort`。从这一层路由 `Console`，并在 `Operations` 的部署说明中给它那一行加上 `⛔`。只有在部署时，`Console` 的客户端才得到端口是多路复用的这一信息（`mux: true`，见[接线一个多路复用端口](#wiring-a-multiplexed-port)） |
| `Screen` 有 `Product` 的连接，现在还有这一层的一条连接 | AdHocAgent 也由这一层生成 `Screen`。`Screen` 在 `Product` 部署说明中的那一行加上 `⛔` |
| 这一层配置它所导入主机的语言。这里，`Screen` 把 `Load` 的 pack 变成对象 | 使用该主机的 `Modify<>`（[修改导入的主机](#modifying-an-imported-host)）。修改器的最后一个语言标记会成为该主机中修改器未点名的每个 pack 的默认值。因此，要以主机自己的默认值结尾（如果主机的其他 pack 保持抽象，就是 `<see cref='InTS'/>--`）。否则，主机的其他 pack 会改变它们的实现 |
| 两个系统在顶层声明同一个名字（`Heartbeat`） | AdHocAgent 停止。在这一层基类列表中排在第二的项目的声明被重命名 |

不参与的主机继续由各自的系统生成。`Product` 的改动重新生成 `Product` 和这一层，但不重新生成 `Operations`。而且，端口仍是 `Agent` 的一个端口：`Agent` 是多路复用器所列每条连接的一方。

> [!WARNING]
> 由一个看到多路复用器的项目（这里是这一层）生成多路复用端口的所有主机。由它自己的系统生成的拨号主机不知道这个端口是多路复用的，也不发送字节。同一台主机的两次生成还会互相覆盖。

> [!NOTE]
> [中继的连接](#relayed-connections-in-a-multiplexer)有不同的形态。在那里，共享主机不是所列连接的一方，它在隧道中携带连接的字节。在这里，`Agent` 是它端口上每条连接的一方，没有任何中继。

<a id="names-of-imported-declarations-in-the-generated-code"></a>
#### 生成代码中导入声明的名称

生成的代码给导入项目的声明命名时，就像该声明在根项目中一样。例如，`AdHocProtocol` 的 `Server.Info` 在每个导入它的系统中都是 `Server_.Info`，并有 `new_Server_Info`、`send_Server_Info` 和 `OnReceiveD.Server_Info`。因此，名称不取决于哪个项目是根。如果你在一个系统之上加一层，该系统手写代码中的名称都不会改变。

一次运行中的两个项目可以在顶层使用同一个名字。例如，可以有两个 `Heartbeat` 或两个 `Status`，用于 pack、主机或连接。在生成的代码中，它们会是同一个名字。AdHocAgent 在此停止。扩展另一个项目的那个项目必须重命名自己的声明，因为被扩展的项目不知道哪些项目扩展它。两个项目也可能互不扩展（根项目扩展这两个项目）。这时，在根项目基类列表中排在第一的项目保留名字。

在控制台中，AdHocAgent 提议一个名字：在旧名前加上项目名，例如 `OperationsHeartbeat`。然后它重命名该声明及其每个引用，与名字已被使用的 Actor 相同（[Actor、状态、分支](#actors-states-branches)）。生成器得到的名字全都是唯一的，它不重命名任何东西。

生成文件中你的代码区域也带有所属项目的标记。AdHocAgent 由项目的名称生成这个标记，而不是由项目在本次运行的导入中的位置生成。但区域的 id 仍可能改变：例如，你把某个声明移到另一个项目，或重命名项目。这时部署会自动移动你的代码。

为此，部署取出旧文件中失去 id 的区域。它把这些区域与新文件中得到新 id 的区域配对。它按标题、按文件中的顺序配对，并把每个区域的代码放入它的配对区域。日志列出每次这样的移动。如果某个区域找不到配对，部署会像以前一样停止，并显示该区域的代码。

<a id="importing-single-declarations-with-_"></a>
### 用 `_<>` 导入单个声明

项目的基类列表可以在它所扩展的项目旁边有 `_<...>` 项。每一项命名一个要纳入的声明。要命名多个声明，把它们放进一个 C# 元组。只写一个类型时不带括号：✓ `_<A>`、✓ `_<(A, B)>`、✗ `_<(A)>`。最后一种形式是单元素元组，C# 不编译它。下面是来自 AdHoc 自身描述的一个例子：

```csharp
	public interface AdHocProtocol :
        _<
            AdHocProtocol.Agent.Project.Host.Pack.Field.DataType //把 DataType 常量集传播到所有主机
        >{
```

AdHocAgent 从左到右处理各项。项目级 `_<>` 的作用取决于它命名的是什么：

| `_<T>` 命名的是 | 效果 |
|:--|:--|
| 枚举或常量集 | AdHocAgent 把它广播到项目的**每台**主机，即使 `T` 声明在某台主机中。（声明在项目级的枚举和常量集不需要 `_<>` 就能到达每台主机。`_<>` 对声明在主机中的枚举或常量集才重要，比如上面的 `DataType`。）见[常量与枚举](#constants-and-enums) |
| 连接 | AdHocAgent 把该连接加入项目。它的两台主机必须是项目的主机：你自己的主机，或你所扩展项目的主机。主机只随声明它的项目进入一个项目。如果连接的某台主机来自你未扩展的项目，运行停止：“The connection … joins the host … of the project …, which … does not extend” |
| 主机 | 被忽略，并给出警告“The project ... imports the host ... (...): a project imports enums, constants sets, connections and projects, so the host is left out. A host takes part through the connections that name it.” |
| pack | 被忽略，并给出类似的消息。另一个项目的 pack 无需导入。要发送它，在你的某个状态的分支中点名它 |
| 项目 | 不起作用，并给出警告“The project … names the project … in `_<…>` (…): that takes nothing. A project takes another one by extending it” |

项目上的 `X<...>` 移除项目自己或被扩展项目带来的一个声明。AdHocAgent 在把被扩展的项目合并进本项目之后做这件事：

- `interface App : Lib, X<Lib.Base>` 移除连接 `Lib.Base`，
- `X<Lib.Watch>` 移除该主机以及连接它的每条连接，
- `X<Lib.Codes>` 把一个枚举或常量集从向每台主机的广播中移除。

你自己项目的主机也要写全名，因为 C# 在接口体之外解析基类列表：

```csharp
public interface App : Lib, X<Spare>     { struct Spare : Host { } }   // ✗ 找不到 Spare
public interface App : Lib, X<App.Spare> { struct Spare : Host { } }   // ✓
```

<a id="modifying-imported-declarations-modify"></a>
### 修改已导入的声明：`Modify<>`

**修改器**是你自己的一个声明，它实现 `org.unirail.Meta.Modify<Target>`。它原地改变 `Target`，就像你把改动写在 `Target` 自己的声明中一样。它不触碰声明 `Target` 的文件。修改器本身不是协议发送的 pack：在分支中点名目标，绝不点名修改器。pack、pack 头部、枚举或常量集的修改器在 pack 表中占一行，但没有线路 ID。主机或连接的修改器不占行。

| 目标 | 修改器 | 它能改变什么 |
|:--|:--|:--|
| pack | `class M : Modify<Pack> { }` | 字段：添加、移除、替换。特性：替换整个集合 |
| pack 头部 | `class M : Modify<Header> { }` | 它的字段以及它被放入的 pack。见[用 pack 构建 pack](#building-packs-from-packs) |
| 枚举或常量集 | `class M : Modify<Set> { }` | 移除成员 |
| 主机 | `struct M : Modify<Host> { }`，直接写在项目中 | 添加语言和实现设置。见[主机、语言、生成的代码](#hosts-languages-generated-code) |
| 连接 | `interface M : Modify<Connection> { … }`、`Modify<Connection, L, R>`，直接写在项目中 | Actor、RPC 方法和它的 Actor0 的状态：添加。状态：移除。特性：替换整个集合。它的主机：见[用于连接的 `Modify<>`](#modify-for-connections) |

修改器为整个组合改变一个声明，用这个声明构建的每台主机都会看到这个改变。对字段或特性的编辑，会为每台发送或接收该 pack 的主机改变线上字节。部署之前，运行[影响报告](#evolving-a-protocol)。

你不能修改状态。如果一个状态实现 `Modify<State>`，运行停止（退出码 22）：“The state '…' modifies the state …:
a state is not modified. Write the branch into that state itself. To a connection you do not own add a state, an actor or an RPC
method with a connection modifier”。你自己在另一对主机之间的连接也可以复制导入连接的状态（[连接](#connections)）。

<a id="modify-for-packs-fields"></a>
#### 用于 pack 的 `Modify<>`：字段

pack 修改器是一个类。它的文档注释和基类列表说明要向目标添加哪些字段、从目标移除哪些字段：

| 写在修改器上 | 对目标的效果 |
|:--|:--|
| `/// <see cref="Some.Pack.field"/>+`（或不带符号） | 添加该字段 |
| `/// <see cref="Some.Pack.field"/>-` | 移除该字段。要移除目标自己的字段，通过目标来命名：`<see cref="Target.field"/>-` |
| `/// <see cref="Some.Pack"/>+`，或基类列表中的 `_<Some.Pack>` | 添加 `Some.Pack` 的全部字段 |
| `/// <see cref="Some.Pack"/>-`，或基类列表中的 `X<Some.Pack>` | 移除目标从 `Some.Pack` 得来的字段，无论是继承来的还是更早添加的（[用 pack 构建 pack](#building-packs-from-packs)） |

`<see cref/>` 后面的 `+` 和 `-` 是**文档注释标记**。它们不是 pack 标签。添加的字段排到目标字段的末尾，在目标自己的字段之后。字段的顺序就是线上的顺序。如果目标已有同名的字段，新字段会**替换**目标的这个字段，位置不变。字段在所有层上累积：导入链中的每个项目都可以添加自己的字段。

```csharp
using org.unirail.Meta;

namespace com.my
{
    public interface MyProject : com.lib.Library
    {
        class Sample { long value; }

        class WideZone { long zone; }

        /// <see cref="com.lib.Library.Trace.origin"/>+
        class StampMore : Modify<Stamp>, _<Sample> { }   // 添加 origin，然后是 value

        /// <see cref="WideZone.zone"/>+
        class StampWide : Modify<Stamp> { }              // zone 变为 long，位置不变

        /// <see cref="com.lib.Library.Trace.hops"/>-
        class TraceCut : Modify<Trace> { }               // Trace 失去 hops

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

有了这些修改器，库的 `Stamp { long time; int zone; }` 在线上传输为 `time`、`zone`（现在是 `long`）、`origin`、`value`。这对组合中的每台主机都成立，库的 `Client` 和 `Server` 也一样。`Trace` 在线上传输时没有 `hops`。多个修改器可以编辑同一个目标的字段。

声明在 pack 修改器体内的字段和常量也以同样的方式加入。它们排在修改器的引用和基类列表带来的字段之前。例如，`class RM : Modify<Reading> { string v; }` 让 `Reading.v` 在原位变成 string。

<a id="modify-for-packs-replacing-the-attributes"></a>
#### 用于 pack 的 `Modify<>`：替换特性

[变换链](#transform-chains)和 [trim](#trims) 是写在它们所属声明上的特性。使用导入时，基础项目的作者在你的项目存在之前就设置了它们。这位作者无法点名你以后添加的连接。修改器让后来的层重新声明它们。**字段合并，特性替换：**

| 修改器声明了 | 目标的特性变为 |
|:--|:--|
| 没有可替换特性 | 不变 |
| 一个或多个可替换特性 | 恰好是修改器的：整个集合被替换，绝不合并 |
| `[ClearAttributes]` | 空 |

“替换”的意思是：修改器给出整个集合，而不是对集合的一处改动：

```csharp
// 在库中
[Zstd, ChaCha20]
class Report { string text; }

// ✗ 在扩展中，本意是"压缩得更狠"：集合变成 [Zstd(9)]，Report 不再被加密
[Zstd(9)]
class ReportChain : Modify<Report> { }

// ✓ 重述你保留的每个阶段
[Zstd(9), ChaCha20]
class ReportChain : Modify<Report> { }
```

在本章的库中，`Trace` 声明为 `[Zstd]`。扩展给它更高的压缩级别：

```csharp
        // 在 MyProject : com.lib.Library 中
        [Zstd(9)]
        class TraceChain : Modify<Trace> { }
```

整个集合被替换，是因为特性列表是有序的，每个特性的位置都有含义。一条链只有作为整体才有含义。因此，重新声明这条链的那一层要给出它的全部：每个阶段、每个参数、每个 trim。这样，生效的声明也在一处，而不是分散在基础项目和每个扩展中。特性会**移动**：替换之后，修改器自己的特性一个也不保留。

AdHocAgent 在日志中记录每次替换，以及它移除的集合和装上的集合：

```text
INF  The attributes of "com.lib.Library.Trace" are replaced by the modifier "com.my.MyProject.TraceChain" (line 22): ["Zstd"] -> ["Zstd(9)"]
INF  stream chain on "com.lib.Library.Trace" (line 40): "leaf -> Zstd(level=9)[compression] -> wire"
```

第二行显示得到的链。因此，如果基础项目悄悄改变了压缩级别，你在日志中看到的是一处差异，而不是无法解码的字节。这次编辑的影响报告波及 `Client` 和 `Server`。这些主机处理 `Info`，而 `Info` 携带一个 `Trace`。对你自己项目的 pack 做替换也以同样的方式工作。例如，一个描述可以重新切分它自己的一个 pack：

```csharp
        [ToStream<LoggingEndpoints>, Zstd]
        class TrimByModify : Modify<ModifiedPayload>{ }
```

日志行是 `[""] -> ["ToStream<LoggingEndpoints>, Zstd"]`，因为目标没有声明任何特性。链和切点转到 `ModifiedPayload` 上，修改器两者都不保留。

扩展用这种方法，把存储的载荷转发到基础项目从不知道的一条连接上。扩展重新切分导入的 pack。存储载荷的主机保留它在 `ToStream` 切点收到的字节。以后，它在 `FromStream` 切点发送这些字节。它不解析这些字节，也不再次压缩它们。远端运行逆向阶段，并重新构建类型化的 pack。如果替换是一对 `Stream<To, From>`，两个切点位于同一深度。存储与重放在所有情况下都需要这一点（[Trims](#trims)）。

<details>
<summary>什么算可替换特性</summary>

这些特性是可替换的：

- 变换阶段和流，
- trim（`ToStream`、`FromStream`、`Stream<To, From>`），
- `[ClearAttributes]`，
- 每个不属于 AdHoc 内部的特性：`[TransmitTimeout]`、`[ReceiveTimeout]`、`[Deadline]`、`[Idle]`、`[Grouped]`、`[Resumable]` 以及你自己的自定义特性（[特性](#attributes)）。

其他 `org.unirail.Meta` 特性（`[D]`、`[S]`、`[MinMax]` 以及类似特性）和 `[Flags]` 这类 `System` 特性，不会单独触发替换。分支特性（`L____________`、`l____________`、`____________R`、`____________r`、`_____lr_____`）从不参与。它们定义一个状态的转移：是状态的本体，而不是它的调优。因此，替换既不计入它们，也不移除它们。

</details>

**最顶层获胜。** 当多个项目修改同一个目标时，导入其他项目（直接或间接）的那个项目的修改器作决定。其他修改器被否决。两次替换可能位于互不导入的项目中：并排的两个项目，或同一项目中的两个修改器。这时组合顺序会决定结果，所以运行停止（退出码 2）：

```text
ERROR  Both 'A.ReChain' (project A) and 'B.ReChain' (project B) replace the attributes of Payload,
       and neither project imports the other, so which one wins would be decided by composition order.
       Keep one of them, or move the replacement into a project that imports both.
```

![三层项目的垂直堆叠。底层是 Library。它声明 pack Trace，带字段 origin 和 hops 以及特性 [Zstd]。其上是 Middle : Library，它有一个修改器，添加一个字段并声明 [Zstd (3)]。顶层是 MyProject : Middle，它有一个声明 [Zstd (9)] 的修改器。左侧蓝色列“fields merge”把所有层贡献的字段汇集到最终的 Trace 中。右侧橙色列“attributes replace”显示只有最顶层声明的集合 [Zstd (9)] 到达最终的 Trace。较低层的集合被划掉。旁边是两个互不导入的兄弟项目 A 和 B。这两个项目带着特性集合指向 Trace。一个红色叉号连接它们，标注为“refused: neither imports the other - composition order would decide”。](docs/img/dev-22-modify-layers.zh-CN.svg)

> [!WARNING]
> 把被替换的链当作已发布的格式对待，并让各层保持同步。一次替换重新声明一个格式，而有些数据可能已经以这个格式存储。固定在切点左侧的一切（各阶段、它们的顺序、它们的设计期参数）必须仍然与写入那些字节时一致（[Trims](#trims)）。线上没有任何东西提示不匹配：读取方会失败，没有其他迹象。

<a id="clearing-the-attributes-of-an-imported-pack-clearattributes"></a>
#### 清除已导入 pack 的特性：`[ClearAttributes]`

不声明任何特性的修改器意味着“不改变目标的特性”。只编辑字段的修改器必须有这个含义。因此，要移除特性，你必须写点什么：

```csharp
[ClearAttributes]
class TracePlain : Modify<Trace> { }   // Trace：无链，无 trim
```

日志显示集合变空：`["Zstd"] -> [""]`。该标记移除目标自己的声明所携带的东西：它的链、它的 trim、它的可替换元数据。它不触碰字段所声明的东西。要替换一个字段，就引入一个同名字段。这个标记本身没有含义，也从不到达目标。它只让特性列表非空，而它所表示的集合为空。

不要把这个标记与另一个可替换特性写在一起。两者会对同一个集合说相反的话，所以 AdHocAgent 拒绝该修改器：“The modifier '...' carries `[ClearAttributes]` together with other attributes ...”（退出码 2）。与不可替换的特性写在一起时，这个标记被接受。

<a id="modify-for-enums-and-constants-sets"></a>
#### 用于枚举和常量集的 `Modify<>`

枚举或常量集的修改器是一个类。它移除文档注释中用 `-` 标记的成员，并添加它声明的常量：

```csharp
/// <see cref="com.lib.Library.Limits.MaxZone"/>-
class LimitsEdit : Modify<Limits> { const int MaxRoom = 30; }      // Limits：移除 MaxZone，添加 MaxRoom
class RecKindPm : Modify<RecKind> { const byte calendar = 23; }    // 枚举 RecKind 得到值 calendar = 23
```

修改器自己不生成任何东西：它的成员成为目标的成员。多个模块可以向同一个目标添加成员。

`struct` 或 `enum` 不能作为修改器。根项目包含的枚举和常量集按[常量与枚举](#constants-and-enums)中描述的方式到达各主机。

> [!NOTE]
> 值稀疏的枚举以其值的索引上线。根项目的全部值给出这些索引。因此，模块不同的两个根项目可能用不同的索引发送同一个值。
> 同一个根项目的各主机始终一致。

<a id="modify-for-hosts"></a>
#### 用于主机的 `Modify<>`

主机修改器是直接写在项目中的 `struct`。它的第一个基类型是 `Modify<ImportedHost>`。AdHocAgent 把它文档注释中的语言添加到目标的语言中，并把它的配置追加到目标的配置之后：

```csharp
/// <see cref = 'InTS'/>
struct ServerTS : Modify<Server> { }   // Server：以 C# 生成，现在也以 TypeScript 生成
```

影响报告把对该主机的效果显示为 `languages InCS → InCS, InTS`。主机配置如何工作，见[主机、语言、生成的代码](#hosts-languages-generated-code)。

<a id="modify-for-connections"></a>
#### 用于连接的 `Modify<>`

连接修改器是直接写在项目中的接口。它的第一个基类型是 `Modify<Connection>`。你像写连接的体一样写它的体。修改器声明的东西加入它所修改的连接：

- 具名 Actor 或 RPC 方法成为该连接的一个 Actor，
- 状态成为该连接自己的 Actor（Actor0）的一个状态。

扩展另一个项目的项目就这样给一条不属于它的连接添加行为。你也可以这样把一个应用程序分成模块。核心项目声明主机和连接。每个模块用自己的 pack 以及关于这些 pack 的对话扩展核心。

```csharp
// App.cs - 根：核心和两个模块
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
            (L____________, Stored) deposit(Deposit d);   // RPC 方法：Link 的一个 Actor

            interface Inbox : Actor                        // 具名 Actor：Link 的一个 Actor
            {
                int Actor.MaxActiveInstances => 1;

                [L____________<Open, Letter>]
                struct Start { }

                [____________r<Letter>]
                struct Open { }
            }

            [_____lr_____<Note>]
            struct Notes { }                               // 状态：Link 的 Actor0 的一个状态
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

对 `App.cs` 运行 AdHocAgent，并同时传入其他文件（`AdHocAgent App.cs Mail.cs Call.cs Core.cs`）。这时连接 `Link` 携带：

- RPC 方法 `deposit` 的 Actor，
- Actor `Inbox`，
- 在它的 Actor0 中，状态 `Notes` 和 `Rings`。

状态 `Cards` 没有了，`Link` 的特性集合是 `[ReceiveTimeout(90)]`。修改器写什么，以及它对连接做什么：

| 修改器中 | 对连接的效果 |
|:--|:--|
| 体内的具名 Actor 或 RPC 方法 | 连接的一个 Actor |
| 体内的状态 | 连接的 Actor0 的一个状态。它必须与已有的状态构成一个有效的状态机（[Actor、状态、分支](#actors-states-branches)） |
| `/// <see cref='Conn.State'/>-`，或基类列表中的 `X<Conn.State>` | 该状态被移除 |
| `/// <see cref='Base.State'/>`，或基类列表中的基连接 | 这些状态被复制进来，与[组合](#connections)相同 |
| 任何可替换特性：变换链、`[Resumable]`、`[ReceiveTimeout]`… | 替换连接的整个特性集合，与 pack 相同（[替换特性](#modify-for-packs-replacing-the-attributes)） |
| 用 `Modify<Conn, L, R>` 代替 `Modify<Conn>` | `L` 和 `R` 取代连接的左侧和右侧主机 |

**三参数形式**给连接换上另外的主机。在同一个声明中，它也像 `Modify<Conn>` 一样修改这条连接。三参数形式为整个组合移动这条连接。有这条连接的项目必须扩展声明新主机的项目。否则运行停止，并报告“The connection … joins the host … of the project …, which … does not extend”。如果要在其他主机之间也使用一条连接的状态，就改为用它组合一条你自己的连接（[连接](#connections)）。

**各层保留自己的编号。** 一个项目给另一个项目的连接添加东西时，在它自己的[编号表](#numbers-tables)中给这些东西编号。下层项目的表和线路 ID 从不因为在它之上构建的东西而改变。两个模块向同一条连接添加的 Actor，它们的自定义代码区域从不共用一个键。

**名称不得冲突。** 生成的代码按名称命名 Actor 和状态。如果两个项目向同一条连接添加同一个 Actor 名或同一个状态名，运行停止：

```text
ERROR  The connection com.my.Core.Link gets two states named Notes: com.my.Mail.LinkMail.Notes (…Mail.cs:30),
       com.my.Call.LinkCall.Notes (…Call.cs:12). The generated code names them by their name - rename one of them.
```

兄弟项目中的修改器，例如 `App` 之下的 `Mail` 和 `Call`，可以都向同一条连接添加东西。如果两个修改器都替换这条连接的特性，运行停止。这与互不导入的项目中对同一目标的任何两次替换相同（[替换特性](#modify-for-packs-replacing-the-attributes)）。

- **你不能修改已有的状态。** 它的分支保持它的项目所写的样子。添加一个状态，或者移除这个状态，再添加你自己的状态。
- **只用下层项目构建的主机，不知道它上面的项目添加了什么。** 只由核心构建的 `Participant` 没有 `Inbox`。`App` 的构建有它。

<a id="pitfalls-of-reuse"></a>
### 复用的陷阱

- **导入整体进来，然后由 `X<>` 过滤。** 被扩展项目的全部内容都进入你的项目。在项目上用 `X<…>` 取出一个连接、一个主机连同它的连接，或一个枚举或常量集：

  ```csharp
  public interface App : Lib, X<Lib.Watch> { }   // Lib 的全部，除了主机 Watch 以及连接它的每个连接
  ```

- **在文档注释中用全名指称已导入的声明。** `<see cref/>` 不会穿过被扩展的接口查找类型。如果 AdHocAgent 解析不了一个 `<see cref/>`，运行停止，报“... refers to `...`, which the description does not declare”：

  ```csharp
  /// <see cref="Trace.hops"/>-                   ✗ 从 MyProject : com.lib.Library 找不到
  /// <see cref="com.lib.Library.Trace.hops"/>-   ✓
  class TraceCut : Modify<Trace> { }             // 在基类列表中，简单名 Trace 可以用
  ```

- **修改器带来的每个字段都改变线上格式。** 如果目标已有同名字段，新字段在同一位置替换它。名字新的字段排在目标的字段之后。两种情况下，对每个发送或接收该 pack 的主机来说，这个 pack 都不同了，库的主机也包括在内：

  ```csharp
  // 库：class Stamp { long time; int zone; }
  /// <see cref="WideZone.zone"/>+
  class StampWide : Modify<Stamp> { }              // Stamp：time、zone（现在是 long，在原位）
  class StampMore : Modify<Stamp>, _<Sample> { }   // Stamp：time、zone、value（追加）
  ```

- **每个目标每层一次替换。** 如果同一项目里一个目标得到两次特性替换，运行停止（退出码 2）。如果这两次替换在两个互不导入的项目中，运行也会停止。只保留一次替换，或把它移到一个同时导入两者的项目里。
- **AdHocAgent 可能把改动写进库的文件。** 扩展该库的项目每运行一次，都会更新库的编号表。保持这个文件可写，并置于版本控制之下。
- **连向你未扩展项目的主机的连接会使运行停止。** 主机只随声明它的项目一起进入项目。要得到这个主机，扩展那个项目。消息是“The connection … joins the host … of the project …, which … does not extend”。
- **不要在分支里点名修改器。** 修改器不是 pack。点名它的目标：

  ```csharp
  [l____________<(Sample, StampMore)>]   // ✗ StampMore 是修改器
  [l____________<(Sample, Stamp)>]       // ✓ Stamp 带着 StampMore 给它的字段传输
  ```

- **变大的库不改变你的多路复用端口的字节。** 这些字节是编号表中的 mux id。库的一台新主机如果拨号你的某个端口，会在你下一次运行时在你的编号表中得到一个字节。如果库给它分配了自己的字节，而这个字节在那个端口上与你的某个字节冲突，你的运行就会停止，由你来解决。见[主机的 mux id](#the-mux-id-of-a-host)。

---

<a id="attributes"></a>
## 特性

*参考：描述 → **特性：内置（由 agent 解释）或自定义（作为常量携带）** → 生成的代码*

特性是写在描述的某个实体上的 C# 特性。实体可以是项目、主机、pack、字段、连接、Actor 或状态。特性分两族：

- **内置特性。** 它们声明在 `Meta.cs` 中，命名空间为 `org.unirail.Meta`。agent 和生成器解释它们。一个内置特性可以做下列事情之一：
  - 改变字段的编码方式，
  - 添加变换链，
  - 设置超时，
  - 让会话比它的套接字活得久，
  - 声明状态机的一个分支，
  - 过滤一个 Pack Set，
  - 在修改器中去掉特性。

  多数内置特性改变生成的代码。只有其中一些改变线上的字节。
- **自定义特性。** 它们是你自己声明的类。agent 不解释它们。它把每个被应用的自定义特性变成带该特性的实体的常量。你的代码在运行时读取这些常量。自定义特性从不改变线上格式。

本章是两族的参考。它包含：

- 内置特性的完整目录，每行链接到讲解该特性的章节，
- `Meta.cs` 的其他声明，让目录覆盖整个文件，
- 自定义特性的全部规则。

<a id="where-attributes-attach"></a>
### 特性附加到哪里

![描述模型的阶梯：项目、主机、连接、Actor、状态、pack、字段。每一级旁边是附加在那里的 Meta.cs 构造与内置特性。自定义特性成为常量的每一级上有标记。连接一级旁边的多路复用器只接受常量。](docs/img/dev-23-dsl-surface-map.zh-CN.svg)

| 实体 | 它接受的内置特性 | 自定义特性 |
|:--|:--|:--|
| 项目（项目接口） | - | 可以，项目的常量 |
| 主机（`struct X : Host`） | - | 可以，主机的常量 |
| pack（一个类） | 变换阶段与流、trim、`Stream`/`File` pack 上的 `[S]` | 可以，pack 的常量 |
| pack 的字段 | `[MinMax]`、`[A]`、`[V]`、`[X]`、`[D]`、`[S]`、`[Key:]`/`[Val:]` 目标、变换阶段与流、trim | 可以，字段的常量 |
| 枚举（`enum X`） | `[Flags]` | 可以，只在 `Meta_` 中 |
| 枚举项 | - | 可以，只在 `Meta_` 中 |
| `static` 字段 | `[ValueFor]` | - |
| 连接（`interface X : Connects<L, R>`） | `[ReceiveTimeout]`、`[Resumable]`、`[UDP]`、`[UDP<…>]`、变换阶段与流 | 可以，连接的常量 |
| 多路复用器（`interface X : Multiplex<(…)>`） | - | 不读取：把常量写在它体内 |
| Actor（`interface X : Actor`，或 RPC 方法） | `[Idle]`、`[Grouped]` | 可以，Actor 的常量 |
| 状态（连接或 Actor 里的空 struct） | 五个分支特性、`[TransmitTimeout]`、`[ReceiveTimeout]`、`[Deadline]`、`[Idle]`、`[Resumable]` | 可以，状态的常量 |
| 具名 Pack Set、过滤器模板 | `[KeepName]`、`[KeepDoc]`、`[SkipName]`、`[SkipDoc]` | - |
| `Modify<>` 修改器 | `[ClearAttributes]`。写在修改器上的链、trim 和计时特性替换目标的特性集合 | 可以，它们替换目标的集合 |

分支不是独立的实体。它是状态上的分支特性。因此，把分支的元数据写在状态上。分支特性从不参与修改器的特性替换。参与替换的特性见[复用描述](#reusing-descriptions)。

枚举接受一个内置特性：来自 `System` 的 `[Flags]`（见[来自 System 的特性](#attributes-from-system)）。AdHocAgent 读取枚举及其各项上的自定义特性。它们进入每种语言的反射模块 `Meta_`（见[反射：运行时的描述](#reflection-the-description-at-runtime)）：

- 枚举的自定义特性成为它的常量，
- 枚举项的自定义特性成为该项的特性。

它们不在枚举本身中生成任何东西，因为各语言的枚举没有放它们的位置。所以它们是给读取 `Meta_` 的代码用的元数据。例如某个值要显示的标题、一个翻译或一种颜色。

```csharp
[Title("Outcome")]
public enum Outcome : byte {
    [Title("succeeded"), Color("#3fb950")] ok,
    [Title("failed")]                      failed
}
```

AdHocAgent 不读取常量集上的自定义特性。把常量集的元数据作为常量写在它体内。

<a id="built-in-attribute-catalog"></a>
### 内置特性目录

下面的表列出 `Meta.cs` 为在描述中使用而声明的每个特性。表按用途给特性分组。签名是你要写的构造器。*附加到*一栏是解析器接受该特性的实体。

<a id="built-in-field-encoding-attributes"></a>
#### 内置字段编码特性

| 特性 | 附加到 | 作用 | 讲解于 |
|:--|:--|:--|:--|
| `[MinMax(min, max)]` | 数值基元类型字段（或其元素） | 设置取值的界限。字段以 `value - min` 存储，用该跨度所需的最少位或字节。有整型（`long`、`ulong`）和浮点（`double`）形式 | [值如何变成字节](#how-values-become-bytes) |
| `[A(minMostProbableValue, max)]` | 整型基元类型字段（或其元素） | 针对集中在最小值附近的值的 varint 编码。你省略的界限取自字段类型 | [值如何变成字节](#how-values-become-bytes) |
| `[V(maxMostProbableValue, min)]` | 整型基元类型字段（或其元素） | 针对集中在最大值附近的值的 varint 编码 | [值如何变成字节](#how-values-become-bytes) |
| `[X(amplitude, zero)]` | 整型基元类型字段（或其元素） | 针对散布在 `zero` 周围的值的 zig-zag varint 编码 | [值如何变成字节](#how-values-become-bytes) |
| `[D(dims)]` | 数组、字符串、`Map`、`Set` 字段 | 长度与维度：`N` 数组长度，`+N` 字符串、map 或 set 的长度，`-N` 常量维度，`~N` 固定维度 | [字段与类型](#fields-and-types) |
| `[Key: …]`、`[Val: …]` | `Key:` 在 `Map` 或 `Set` 字段上，`Val:` 在 `Map` 字段上 | 特性目标：其后的字段编码特性应用于键或值，如 `[Key: D(+30)]`、`[Val: X]` | [字段与类型](#fields-and-types) |
| `[S(maxLength)]` | 裸 `Stream`/`File` 字段；扩展 `Stream` 或 `File` 的 pack | 原始通道的最大大小，单位字节。必须大于 8 | [流](#streams) |
| `[ValueFor(CONST)]` | `static` 字段 | 在生成时把 static 字段算出的值复制进指定的 `const`。有面向 `long`、`ulong`、`double`、`bool` 和 `string` 常量的重载 | [常量与枚举](#constants-and-enums) |

一个字段最多只能有 `[MinMax]`、`[A]`、`[V]`、`[X]` 中的一个。解析器拒绝 pack 头部字段上的 `[A]`、`[V]`、`[X]` 和 `[D]`。`[MinMax]` 在那里是允许的（见[用 pack 构建 pack](#building-packs-from-packs)）。

<a id="built-in-transform-chain-and-trim-attributes"></a>
#### 内置变换链与 trim 特性

| 特性 | 附加到 | 作用 | 讲解于 |
|:--|:--|:--|:--|
| `[Zstd]`、`[Zstd(level)]` | 字段、pack、连接 | Zstandard 压缩阶段。`level` 为 1..22，默认 3。只有编码器使用它 | [变换链](#transform-chains) |
| `[ChaCha20]` | 字段、pack、连接 | ChaCha20 加密阶段，密钥由你事先设置。不带参数 | [变换链](#transform-chains) |
| `[Envelope]`、`[Envelope(seal, sign, zstd)]` | 字段、pack | 为一个读者密封、由作者签名的 pack | [变换链](#transform-chains) |
| `[Noise]`、`[Noise(NoiseAttribute.Pattern.KK)]`、`[Noise(NoiseAttribute.Pattern.IK, NoiseAttribute.Pattern.KK)]` | 连接，最后一个阶段 | 两端用 Noise 握手商定密钥，并密封连接传输的全部内容。不写模式时为 XX | [加密与认证](#encryption-and-authentication) |
| 派生自 `StreamStageAttribute`、`StreamCompressionStageAttribute` 或 `StreamCipherStageAttribute` 的类 | 字段、pack、连接 | 你自己的阶段。基类给出它的角色：普通变换、链中唯一的压缩器、链中唯一的加密器 | [变换链](#transform-chains) |
| 派生自 `StreamFlowAttribute` 的类 | 字段、pack、连接 | 具名、可复用的链：写在类上的各阶段，由一个特性应用 | [变换链](#transform-chains) |
| `[ToStream<E>]` | 字段、pack | trim：端点 `E` 处的接收方在此停止解包并取原始字节 | [Trims](#trims) |
| `[FromStream<E>]` | 字段、pack | trim：端点 `E` 处的发送方在此提供原始字节 | [Trims](#trims) |
| `[Stream<To, From>]` | 字段、pack | 同一深度上的两个 trim：存储与重放对 | [Trims](#trims) |

按数据流顺序书写链的各阶段：从左（载荷）到右（线路）。trim 派生自 `StreamTrimAttribute`。从它派生你自己的 trim 是错误。

<a id="built-in-connection-and-session-attributes"></a>
#### 内置连接与会话特性

| 特性 | 附加到 | 作用 | 讲解于 |
|:--|:--|:--|:--|
| `[Resumable(seconds)]` | 连接、状态 | 套接字关闭后会话还存活多久。会话被挂起，等待对端。在状态上，它覆盖连接的值。`[Resumable(0)]` 在那里关闭它 | [会话、保证送达、UDP](#sessions-guaranteed-delivery-udp) |
| `[Resumable]` | 状态 | 在此状态按连接的秒数保留会话 | [会话、保证送达、UDP](#sessions-guaranteed-delivery-udp) |
| `[UDP(seconds)]`、`[UDP]` | 连接 | 连接走 UDP，每个 pack 在两个方向上都保证送达。`seconds` 含义同 `[Resumable(seconds)]` | [会话、保证送达、UDP](#sessions-guaranteed-delivery-udp) |
| `[UDP<EXCLUDE_PACKS_SET>(seconds)]`、`[UDP<EXCLUDE_PACKS_SET>]` | 连接 | 同 `[UDP]`，但集合中的 pack 不保证送达 | [会话、保证送达、UDP](#sessions-guaranteed-delivery-udp) |
| `[SendQueue(packs)]` | 连接 | 发送队列的槽位数，从 2 到 1 048 576，增大到 2 的幂。默认为 128（TypeScript 和 Dart 中为 32） | [微控制器上的主机](#hosts-on-microcontrollers) |
| `[Compact(bytes)]` | 连接 | 传输层承载最多 `bytes`（1..65535）字节的整条消息：一个 pack 就是一条消息，只生成 C 编解码器 | [整消息传输](#whole-message-transports-compact) |

<a id="built-in-actor-and-state-timing-attributes"></a>
#### 内置 Actor 与状态计时特性

| 特性 | 附加到 | 作用 | 讲解于 |
|:--|:--|:--|:--|
| `[TransmitTimeout(seconds)]` | 状态 | 整个连接的发送超时。实例进入该状态时，它被设置到连接上 | [连接](#connections) |
| `[ReceiveTimeout(seconds)]` | 连接 | 链路：对端在套接字上最多可以沉默多久。不写时为 60 秒。`Pulse_` 让链路保持存活 | [连接](#connections) |
| `[ReceiveTimeout(seconds)]` | 状态 | 阶段：本端在该状态中等待对端的一个 pack 最多等多久。实例进入该状态时设置。不写时没有限制 | [连接](#connections) |
| `[Deadline(seconds)]` | 状态 | 一个 Actor 实例可在该状态停留多久。到时 `OnDeadline` 触发，默认情况下该对结束 | [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime) |
| `[Idle(seconds)]` | Actor、状态 | 一份租约：若对端这么久没有发来它的任何 pack，实例结束 | [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime) |
| `[Grouped]` | Actor | 该 Actor 的实例可以加入一个组。这样一次发送就到达全部实例 | [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime) |

<a id="built-in-branch-attributes"></a>
#### 内置分支特性

| 特性 | 附加到 | 作用 | 讲解于 |
|:--|:--|:--|:--|
| `[l____________]`、`[l____________<PACKS>]` | 状态 | 左侧主机可发送的 pack。状态机留在该状态 | [Actor、状态、分支](#actors-states-branches) |
| `[L____________<TARGET_STATE>]`、`[L____________<TARGET_STATE, PACKS>]` | 状态 | 左侧主机发送的 pack。然后状态机转到 `TARGET_STATE`（包括 `End` 和 `Close`） | [Actor、状态、分支](#actors-states-branches) |
| `[____________r]`、`[____________r<PACKS>]` | 状态 | 右侧主机可发送的 pack。状态机留在该状态 | [Actor、状态、分支](#actors-states-branches) |
| `[____________R<TARGET_STATE>]`、`[____________R<TARGET_STATE, PACKS>]` | 状态 | 右侧主机发送的 pack。然后状态机转到 `TARGET_STATE` | [Actor、状态、分支](#actors-states-branches) |
| `[_____lr_____]`、`[_____lr_____<PACKS>]` | 状态 | 两个主机各自可发送的 pack。状态机留在该状态 | [Actor、状态、分支](#actors-states-branches) |

每个分支特性都可以在一个状态上重复。每个分支特性接受四个可选的正则表达式参数 `(KeepDoc, SkipDoc, KeepName, SkipName)`。这些参数过滤该特性选中的 pack。匹配规则见 [Pack Sets](#pack-sets)。

<a id="built-in-pack-set-filter-attributes"></a>
#### 内置 Pack Set 过滤特性

| 特性 | 附加到 | 作用 | 讲解于 |
|:--|:--|:--|:--|
| `[KeepName(regexp)]` | 具名 Pack Set、过滤器模板 | 只保留名称路径匹配的 pack | [Pack Sets](#pack-sets) |
| `[SkipName(regexp)]` | 具名 Pack Set、过滤器模板 | 移除名称路径匹配的 pack | [Pack Sets](#pack-sets) |
| `[KeepDoc(regexp)]` | 具名 Pack Set、过滤器模板 | 只保留文档与标签匹配的 pack | [Pack Sets](#pack-sets) |
| `[SkipDoc(regexp)]` | 具名 Pack Set、过滤器模板 | 移除文档与标签匹配的 pack | [Pack Sets](#pack-sets) |

这些特性都可以重复。它们匹配的名称是 pack 在项目之下的路径，不含命名空间。空模式或无效模式是错误。

<a id="built-in-modifier-attributes"></a>
#### 内置修改器特性

| 特性 | 附加到 | 作用 | 讲解于 |
|:--|:--|:--|:--|
| `[ClearAttributes]` | `Modify<>` 修改器 | 把目标的特性集合替换为空集合。同一修改器上有任何其他可替换特性时被拒绝 | [复用描述](#reusing-descriptions) |

<a id="attributes-from-system"></a>
#### 来自 System 的特性

| 特性 | 附加到 | 作用 | 讲解于 |
|:--|:--|:--|:--|
| `[Flags]` | 枚举 | 该枚举是一组位标志（`System.FlagsAttribute`） | [常量与枚举](#constants-and-enums) |
| `[AttributeUsage]` | 你自己的特性类 | 自定义特性可放在哪里、是否可重复。从不输出 | [声明自定义特性](#declaring-a-custom-attribute) |

<a id="built-in-timing-attributes-as-generated-constants"></a>
#### 作为生成常量的内置计时特性

agent 和生成器解释内置特性，不输出它们。计时特性是唯一一组例外：`[TransmitTimeout]`、`[ReceiveTimeout]`、`[Deadline]`、`[Idle]`、`[Grouped]` 和 `[Resumable]`。它们还会作为所在状态、Actor 或连接的常量进入生成的代码。每个常量以它的特性命名。只有 `[Resumable]` 得到另一个名字 `resume_`：

| 写的是 | 常量 |
|:--|:--|
| 状态上的 `[Resumable(30)]` | 状态上的 `resume_` = 30 |
| 状态上的 `[Resumable]` | 状态上的 `resume_` = -1：连接的秒数 |
| 连接上的 `[Resumable(30)]` | 连接上的 `resume_` = 30 |
| 没有 `[Resumable]` 的连接上的 `[UDP(30)]` | 连接上的 `resume_` = 30 |

生成的会话代码使用这些常量。例如，在生成的 Java 中，一个带 `[ReceiveTimeout(60)]` 的状态和一个带 `[Grouped]`、`[Idle(60)]` 的 Actor 有这些常量：

```java
public static final java.time.Duration ReceiveTimeout = java.time.Duration.ofSeconds(60);   // 在状态的类中

public static final boolean Grouped = true;                                                 // 在 Actor 的类中
public static final long    Idle    = 60;
```

你的代码可以像读任何其他常量一样读这些值。这些常量以它们的特性命名。因此，不要给自定义特性用同样的名字（见[保留的特性名](#reserved-attribute-names)）。

<a id="other-metacs-declarations"></a>
### Meta.cs 的其他声明

`Meta.cs` 声明的不止特性。它还声明标记接口、泛型接口和类型。描述扩展它们，或把它们用作字段类型。下表列出它们，让目录覆盖整个文件。

| 声明 | 它是什么 | 讲解于 |
|:--|:--|:--|
| `Host` | 扩展它的 struct 是一个主机 | [主机、语言、生成的代码](#hosts-languages-generated-code) |
| `InCPP`、`InRS`、`InCS`、`InJAVA`、`InGO`、`InTS`、`InSwift`、`InC`、`InDart`、`InPy` | 主机的语言标记，在 `<see cref>` 文档注释中引用 | [主机、语言、生成的代码](#hosts-languages-generated-code) |
| `Connects<L, R>` | 两个主机之间的连接 | [连接](#connections) |
| `SwapHosts<Connection>` | 把另一个连接的左右主机互换后得到的连接。只以 `<see cref='SwapHosts{Base}'/>` 的形式写在该连接的文档注释里 | [连接](#connections) |
| `VirtuallyConnects<L, R, PATH>` 及 `MaxTunnels`、`MaxStream_KiloBytes` | 跨中继主机的两个主机之间的隧道 | [虚拟连接与中继](#virtual-connections-and-relays) |
| `Multiplex<CONNECTIONS>` | 主机上供它的多个连接共用的一个端口 | [多路复用](#multiplexing) |
| `Actor` 及 `MaxActiveInstances`、`UNLIMITED` | 一个 Actor 及其实例的最大数量 | [Actor、状态、分支](#actors-states-branches)、[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime) |
| `L____________`、`____________R`（接口） | RPC 方法返回元组中的标记：哪一侧发起调用 | [Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime) |
| `End`、`Close` | 终止目标状态：结束该 Actor 对，或关闭连接 | [Actor、状态、分支](#actors-states-branches) |
| `Resumable<HOST, PACKS>` 及 `resumable_megabytes` | 主机经连接发送的 pack 的保证送达 | [会话、保证送达、UDP](#sessions-guaranteed-delivery-udp) |
| `IfSendingFrom<fromHost, viaConnection>` | 一个端点：经连接发送的主机。它是 trim 的参数 | [Trims](#trims) |
| `FieldsInjectInto<PackSet>`、`HeaderFor<PackSet>` | 注入 pack 的字段，以及 pack 头部 | [用 pack 构建 pack](#building-packs-from-packs) |
| `_<TYPES>`、`X<TYPES>` | 一个 Pack Set、一个排除 | [Pack Sets](#pack-sets) |
| `Modify<Target>`、`Modify<TargetConnection, L, R>` | 已导入 pack、pack 头部、枚举、常量集、主机或连接的修改器。三参数形式给连接换上另外的主机 | [复用描述](#reusing-descriptions) |
| `Stream`、`File` | 原始通道类型 | [流](#streams) |
| `Binary` | 字节类型。在每种语言中，生成的代码处理有符号或无符号的字节 | [字段与类型](#fields-and-types) |
| `longJS`、`ulongJS` | 保持在 JavaScript `number` 精确表示范围内的 64 位整数 | [字段与类型](#fields-and-types) |
| `Set<K>`、`Map<K, V>` | 集合字段类型 | [字段与类型](#fields-and-types) |
| `DateTimeDef`、`Duration`、`TimeSpanDef` | 时间值编码 | [字段与类型](#fields-and-types) |
| `___IConnects`、`___IfSendingFrom` | 内部基接口。不要在描述中使用 | - |

<a id="custom-attributes"></a>
### 自定义特性

自定义特性就是你自己的元数据。有没有自定义特性，线路格式都相同。

1. 你把自定义特性**声明**为一个普通的 C# 特性类。
2. 你把它**应用**到描述的实体上。
3. 生成器把每个被应用的特性变成生成代码中该实体的常量。

你的运行时代码读取这些常量。典型用途是路由标签、UI 标签、归属、保留期限和校验提示。

<a id="declaring-a-custom-attribute"></a>
#### 声明自定义特性

自定义特性是派生自 `System.Attribute` 的类，直接派生或经由另一个特性类派生均可。它永远不是 pack：任何作用域（如 `@MyProject`）都不会把它收进来。把它和其他所有声明一起声明在项目接口里。通常，自定义特性集中放在接口末尾。在这个例子中，一个状态和一个 Actor 使用该特性：

```csharp
/// <summary>自定义特性：生成器把它保留为它所应用到的实体的常量。</summary>
[AttributeUsage(AttributeTargets.Struct | AttributeTargets.Interface)]
class LeaseAttribute : Attribute
{
    public LeaseAttribute(int seconds) { }
}
```

标准的 C# 约定适用，生成器也使用这些约定：

- 名为 `XxxAttribute` 的类以 `[Xxx]` 的形式应用。使用处不写后缀。生成的常量名字也不带后缀。
- 构造函数参数是位置参数。如果一个特性有多个参数，参数的名字成为生成的常量的名字。
- 公共属性是命名参数（`Name = value`）。生成器只输出你设置的属性。
- `[AttributeUsage(AttributeTargets....)]` 限制特性可以放在哪里。`AllowMultiple = true` 让特性能在一个实体上重复出现。没有 `[AttributeUsage]` 时，特性允许出现在所有实体上，每个实体一次。生成器从不输出 `[AttributeUsage]`。

声明的形式决定特性怎么写、生成什么：

| 写法 | 声明 | 应用形式 | 生成的常量 |
|:--|:--|:--|:--|
| **一个参数** | `class TitleAttribute : Attribute { public TitleAttribute(string text) { } }` | `[Title("Shop protocol")]` | 实体上的 `Title = "Shop protocol"` |
| **多个参数** | `class OwnerAttribute : Attribute { public OwnerAttribute(string name, string email) { } }` | `[Owner("Platform team", "platform@example.com")]` | 容器 `Owner`，保存 `name` 和 `email` |
| **重载的构造函数** | `DefaultAttribute(long value)`, `DefaultAttribute(double value)`, `DefaultAttribute(string value)`, `DefaultAttribute(bool value)` | `[Default(0)]`, `[Default("View")]`, `[Default(false)]` | `Default`，类型由编译器选中的重载决定 |
| **属性（命名参数）** | `class ValidateAttribute : Attribute { public string Regex { get; set; } = ""; public long MaxLength { get; set; } = -1; }` | `[Validate(Regex = @"^[a-z]+$")]` | 实体上的 `Regex = "^[a-z]+$"` |
| **位置参数和命名参数** | `class AuditAttribute : Attribute { public AuditAttribute(string journal) { } public int Retention { get; set; } = 7; }` | `[Audit("orders", Retention = 30)]` | 容器 `Audit`，保存 `journal` 和 `Retention` |
| **标记（无参数）** | `class ReadOnlyAttribute : Attribute { }` | `[ReadOnly]` | 实体上的 `ReadOnly = true` |
| **可重复** | `[AttributeUsage(AttributeTargets.All, AllowMultiple = true)] class TagAttribute : Attribute { public TagAttribute(string name, string note) { } }` | 同一实体上的两行 `[Tag(...)]` | 容器 `Tag`，带 `_0` 和 `_1`，各保存 `name` 和 `note` |

如果你在使用处不写一个可选的构造函数参数，它取默认值。例如，对 `TagAttribute(string name, int level = 3)`，`[Tag("x")]` 给出 `name = "x"` 和 `level = 3`。

- 参数可以按名字书写：`[Pair(b: 2, a: 1)]`。
- `params` 列表是一个数组常量。
- 值的个数决定结果的形式：一个值生成内联常量，两个或更多生成容器。这些值是构造函数接受的参数（包括默认值）以及你设置的属性。

参数会变成常量。因此，它的类型必须是常量可以拥有的类型：`bool`、整数类型、`char`、`float`、`double`、`string`，或其中一种的数组。枚举值变成它的数值：`AttributeTargets.Class` → `4`。`typeof(X)` 变成 `X` 的全名字符串：`typeof(int)` → `"System.Int32"`。

<a id="applying-custom-attributes"></a>
#### 应用自定义特性

自定义特性可以写在项目、主机、pack、字段、连接、Actor、RPC 方法和状态上。位置值对应构造函数参数。`Name = value` 对应属性。自定义特性可以和其他自定义特性、和 `[D(...)]` 这样的内置特性写在一起，没有限制。下面的描述用到所有位置：

<details>
<summary>示例：所有位置上的自定义特性</summary>

```csharp
using System;
using org.unirail.Meta;

namespace com.example.shop
{
    [Title("Shop protocol")]                                   // 项目：一个参数
    [Owner("Platform team", "platform@example.com")]           // 项目：两个参数
    public interface ShopProtocol
    {
        ///<see cref = 'InJAVA'/>
        [Region("eu-west")]                                    // 主机
        struct Backend : Host
        {
            [Audit("orders", Retention = 30)]                  // pack：位置参数和命名参数
            public class Order
            {
                [ReadOnly] long id;                            // 字段：标记
                [D(+64)] [Pattern(@"^[A-Z0-9-]+$")] string sku; // 字段：内置 [D] 与自定义特性堆叠
            }

            [Tag("billing", "issued once per order")]
            [Tag("audit", "kept for seven years")]             // pack：重复，需要 AllowMultiple = true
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
            [Lease(30)]                                        // 状态
            [_____lr_____<(Backend.Order, Backend.Invoice)>]
            struct Ready { }

            [Tag("rpc", "price lookup")]                       // RPC 方法：由它生成的 Actor 的常量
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

三种位置有特殊规则：

- **Actor** 的自定义特性写在它的接口上（`[Lease(120)] interface Job : Actor { ... }`）。RPC 方法上的特性成为生成器由该方法生成的 Actor 的常量。
- **类型为 TYPEDEF 的字段**还得到 TYPEDEF 的字段上的自定义特性（TYPEDEF 见[字段与类型](#fields-and-types)）。
- **`Modify<>` 修改器**可以带自定义特性、变换阶段或 flow、trim、计时特性或 `[ClearAttributes]`。这时修改器替换目标的整个特性集合。这个集合包括自定义特性。分支特性和字段编码特性不参与这种替换（见[复用描述](#reusing-descriptions)）。

<a id="what-the-generator-makes-of-a-custom-attribute"></a>
#### 生成器如何处理自定义特性

agent 按类给一个实体的自定义特性分组。它按以下规则输出每组：

| 写在实体上的内容 | 在实体上生成的内容 |
|:--|:--|
| 一个带一个位置参数的特性 | 以特性命名的常量，保存该参数：`[Lease(30)]` → `Lease = 30` |
| 一个带一个命名参数的特性 | 以属性命名的常量：`[Validate(Regex = "…")]` → `Regex = "…"` |
| 一个标记特性 | 以特性命名的 `bool` 常量，值为 `true`：`[ReadOnly]` → `ReadOnly = true` |
| 一个带两个或更多参数的特性 | 以特性命名的容器，每个参数（包括默认值）一个常量，按构造函数参数或属性命名 |
| 同一特性出现两次或更多次（`AllowMultiple`） | 以特性命名的容器，按书写顺序带子容器 `_0`、`_1`、…，各保存该次出现的参数 |
| 数组参数 | 数组常量（最多 8000 个元素，字符串最长 5460 个字符，没有 `null` 元素） |
| 枚举或 `typeof(X)` 参数 | 枚举值的数值，或类型全名的字符串 |

例如，pack `PlayerPosition` 带有 `[CriticalPacket(true)]`，这是一个带一个 `bool` 参数的特性。生成的 pack 类在每种语言中都有这个常量：

<details>
<summary>各语言的生成常量</summary>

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

参数值必须是编译期常量，和任何 C# 特性一样。agent 采用 C# 编译器算出的值。

字段的自定义特性生成的常量进入字段自身常量的作用域，与它的界限并列。例如，`[Unit("ms")] long time;` 在那里给出 `Unit = "ms"`。

这些常量有两种读法：

- 知道该实体的代码按名字使用这些常量，如上面的例子所示。
- 不知道该实体的代码在运行时的主机描述中找到同样的常量。这类代码的例子是表单构建器、检查器或调试查看器。这些代码还能找到常量的类型和值。见[反射：运行时的描述](#reflection-the-description-at-runtime)。

agent 从不为线路格式解释自定义特性。你声明的特性类中，只有一种会改变字节：派生自 `StreamStageAttribute` 或 `StreamFlowAttribute` 的类。这种类不是自定义元数据。它是变换阶段或 flow，组成链，不产生常量（见[变换链](#transform-chains)）。

<a id="custom-metadata-as-constants"></a>
#### 作为常量的自定义元数据

每个被应用的自定义特性都成为其实体的常量。因此，如果实体的主体可以容纳常量，你可以不写特性，直接写常量。下面两种形式生成同一个常量：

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

| 实体 | 特性形式 | 常量形式 |
|:--|:--:|:--|
| 项目、主机、pack、连接 | ✓ | ✓（其主体中的 `const` 或 `static`） |
| 多路复用器 | - | ✓，唯一的形式 |
| 状态 | ✓，唯一的形式 | -（状态 struct 必须保持为空） |
| 字段 | ✓，唯一的形式 | -（字段没有主体） |
| Actor、RPC 方法 | ✓ | - |

必须计算才能得到的值不能作为特性参数。改为把它声明为实体的常量。用一个带 [`[ValueFor]`](#constants-and-enums) 的 `static` 字段计算它。

<a id="how-the-agent-tells-built-in-from-custom"></a>
### agent 如何区分内置与自定义

agent 把它读到的每个特性归入四组之一。它按以下顺序检查：

1. **变换阶段、flow 和 trim。** agent 按基类找到它们：`StreamStageAttribute` 和它的两个角色基类、`StreamFlowAttribute`、`StreamTrimAttribute`。它们可以是内置的，也可以是你自己的。它们组成链，从不成为常量。
2. **字段编码特性。** agent 按使用处的名字找到它们：字段上的 `S`、`D`、`MinMax`、`A`、`V`、`X`。如果你没写后缀 `Attribute`，agent 会补上。类的命名空间没有影响。
   - `[Validate]` 和 `[ValidateAttribute]` 是同一个特性。`[X]` 解析为 `XAttribute`。
   - agent 按 `static` 字段上的名字 `ValueFor` 找到 `[ValueFor]`。
   - agent 按类名 `SAttribute` 找到 pack 上的 `[S]`。
3. **其余内置特性。** agent 把它们当作命名空间 `org.unirail.Meta` 的类找到。它们是分支特性、Pack Set 过滤器、`[UDP]`、`[ClearAttributes]` 和计时特性。
4. **其他所有特性都是自定义的。** 它们成为常量。agent 跳过命名空间 `System` 的特性（如 `[AttributeUsage]`）和 `[Flags]`。内置特性中，只有计时特性也会成为常量。

![agent 如何给一个特性分类。阶段、flow 和 trim 类进入变换链。agent 解释字段编码名称和其余的 org.unirail.Meta 特性。它也解释计时特性，并把它们作为其状态、Actor 或连接的常量输出，[Resumable] 输出为 resume_。agent 跳过 System 特性和 Flags。其余每个特性都成为其实体的常量。一个参数生成内联常量，更多参数生成容器。重复的特性生成子容器 _0 和 _1。](docs/img/dev-23-attribute-paths.zh-CN.svg)

<a id="reserved-attribute-names"></a>
#### 保留的特性名

不要给自定义特性起内置特性的名字。有些名字只凭名字就决定归属。这时 agent 把你的特性当作内置特性：

- 在字段上，agent 把 `[S]`、`[D]`、`[MinMax]`、`[A]`、`[V]` 或 `[X]`（带不带后缀 `Attribute` 都一样）读作内置特性。内置特性的参数规则适用。名字解析到哪个类没有影响。
- 在 `static` 字段上，agent 把 `[ValueFor]` 读作内置特性。
- 在 `Stream` 或 `File` pack 上，agent 把每个名为 `SAttribute` 的类读作内置特性。
- 名为 `ResumableAttribute` 的类成为 `resume_` 常量。会话代码使用这个常量。
- 计时特性作为以特性命名的常量进入代码。因此，自定义的 `TransmitTimeout`、`ReceiveTimeout`、`Deadline`、`Idle` 或 `Grouped` 特性会生成与内置常量同名的常量。

其余内置名字是 `Zstd`、`ChaCha20`、`ToStream`、`FromStream`、`Stream`、`UDP`、`KeepName`、`KeepDoc`、`SkipName`、`SkipDoc`、`ClearAttributes` 和五个分支名。其他命名空间里用这些名字的类仍是自定义的。但阅读描述的人看不出区别。因此，不要给自定义特性用任何内置名字。

<a id="pitfalls-of-custom-attributes"></a>
#### 自定义特性的陷阱

- **元数据不配置线路。** 看起来像编码提示的自定义特性只给出一个常量：

  ```csharp
  [MaxLength(64)] string name;   // ✗ 一个常量 MaxLength = 64；字符串在线路上不受约束
  [D(+64)]        string name;   // ✓ 线路上最多 64 个字符
  ```

- **状态保持为空。** 状态的元数据只能是特性。状态不能包含任何内容。因此，状态 struct 里的 `const` 是错误：

  ```csharp
  struct Ready { const int Lease = 30; }   // ✗ 有体的状态
  [Lease(30)] struct Ready { }             // ✓ 状态的常量 Lease = 30
  ```

- **不要给你自己的特性用内置名字。** 在字段上，agent 只凭名字找到 `[D]`、`[S]`、`[MinMax]`、`[A]`、`[V]` 和 `[X]`。因此，它把你用这种名字的类读作内置特性，并适用内置特性的参数规则。自定义的 `Idle` 或 `Deadline` 生成与内置常量同名的常量（[保留的特性名](#reserved-attribute-names)）：

  ```csharp
  class DAttribute : Attribute { public DAttribute(string doc) { } }   // ✗ 字段上的 [D("…")] 被当作内置的 [D]
  class DocAttribute : Attribute { public DocAttribute(string doc) { } } // ✓ [Doc("…")] 变成常量 Doc
  ```

- **枚举上的自定义特性只进入 `Meta_`。** `[Owner("…")] enum Level { … }` 和 `[Title("low")] Low` 不会在各语言的枚举里生成任何东西。你的代码从 `Meta_` 读取它们（枚举的常量，以及枚举项的 `attribute( name )`）。常量集完全不读取自定义特性。把它的元数据作为常量写在它体内。

相关：[常量与枚举](#constants-and-enums)（常量、`[ValueFor]`）、[复用描述](#reusing-descriptions)（特性替换、`[ClearAttributes]`）、[变换链](#transform-chains)（自定义阶段），以及各目录行链接到的章节。

---

<a id="adhocagent"></a>
## AdHocAgent

*流程：描述 → **AdHocAgent** → 生成器 → 生成的代码 → 智能合并与部署 → 运行时*

AdHocAgent 是你用来使用 AdHoc 的命令行工具。它是一个 .NET 程序，运行在你的计算机上或构建流水线里。AdHocAgent 做五件事：

1. 在本地检查描述，并把它上传到生成器（[`.cs` 任务](#the-cs-task-generating-code)）。
2. 把生成的代码接收到**接收文件夹**（[接收文件夹](#the-received-folder)）。
3. 把收到的代码部署到你的项目中。它保留你写在生成文件里的代码（[部署与智能合并](#deployment-and-smart-merge)）。
4. 显示描述的改动波及哪些主机（[`.cs~` 任务](#the-cs-task-which-hosts-a-change-reaches)）。
5. 保存你的个人易失 UUID 和服务器给出的每个新易失 UUID（[UUID](#uuid-1)）。

访问生成器凭个人易失 UUID，而不是登录名和密码。一次运行不需要有人守在键盘前。因此，AdHocAgent 可以作为交付流水线的一步（[在流水线中运行 AdHocAgent](#running-adhocagent-in-a-pipeline)）。

AdHocAgent 本身也是一个 AdHoc 应用。它通过 `AdhocProtocol.cs` 的 `Communication` 连接与服务器通信，`AdhocProtocol.cs` 是 AdHoc 自己的描述。在 AdHocAgent 仓库中，它的 `Agent` 主机的生成代码在 `protocol/gen` 中，运行时库在 `protocol/lib` 中。[Actor、状态、分支](#actors-states-branches)一章把这条连接用作状态机的例子。本章展示 AdHocAgent 在它的每个状态中做什么。

<a id="how-adhocagent-chooses-the-task"></a>
### AdHocAgent 如何选择任务

第一个参数决定一次运行做什么。AdHocAgent 按固定顺序检查它。第一个匹配的检查决定任务：

| # | 对第一个参数的检查 | 任务 | 需要 UUID |
|:--|:--|:--|:--|
| 1 | 没有任何参数 | 打印帮助并写出描述模板（[不带参数运行 AdHocAgent](#adhocagent-without-arguments)） | 否 |
| 2 | 以 `.cs~` 结尾 | 写出影响报告（[`.cs~` 任务](#the-cs-task-which-hosts-a-change-reaches)） | 否 |
| 3 | 具有易失 UUID 格式 | 把它存为你的易失 UUID（[UUID](#uuid-1)） | 否 |
| 4 | 以 `.md` 结尾 | 再次部署已收到的代码（[`.md` 任务](#the-md-task-redeploying-received-code)） | 否 |
| 5 | 以 `.cs?` 结尾 | 在浏览器中把描述显示为实时图示（[Observer](OBSERVER.md)） | 否 |
| 6 | 以 `.cs!` 结尾 | 像 `.cs` 任务一样生成代码，并让服务器测试所有主机生成的代码，即使服务器繁忙也测试 | 是 |
| 7 | 以 `.cs` 结尾 | 生成代码（[`.cs` 任务](#the-cs-task-generating-code)） | 是 |
| 8 | 其他所有参数 | 拒绝：“Unsupported file type ...”，附转换器链接。退出码 2 | - |

```text
AdHocAgent                                         1  帮助，以及作为起点的 MyProtocolDescription.cs
AdHocAgent .\MyProtocol.cs~                        2  影响报告
AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f    3  保存易失 UUID
AdHocAgent .\MyProtocol.md                         4  再次部署已收到的代码
AdHocAgent .\MyProtocol.cs?                        5  浏览器中的图示
AdHocAgent .\MyProtocol.cs!                        6  生成，并由服务器测试代码
AdHocAgent .\MyProtocol.cs                         7  生成
AdHocAgent .\MyProtocol.CS                         7  生成：扩展名的大小写没有影响
AdHocAgent .\schema.proto                          8  ✗ 拒绝：先把它转换成描述
```

扩展名检查不区分大小写：`.cs`、`.CS` 和 `.Cs` 是一样的。这也适用于 `.cs~`、`.cs?`、`.cs!`、`.md` 和 `.csproj`。

需要 UUID 的任务按以下顺序检查参数。第一个不通过的检查使运行停止：

1. 描述文件必须存在。
2. 其他所有参数必须正确（[`.cs` 任务](#the-cs-task-generating-code)）。
3. `AdHocAgent.toml` 必须有 `PersonalVolatileUUID` 键。没有它，运行退出（码 1），并显示注册说明。
   设 `ADHOC_PARSE_ONLY=1` 时，AdHocAgent 什么都不上传，也不需要这个键。

![AdHocAgent 第一个参数的决策图，自上而下检查，首个匹配生效。无参数：显示帮助，模板文件 MyProtocolDescription.cs 不存在时写出它。以 .cs~ 结尾的参数：影响报告。具有 UUID 格式的参数：存入 AdHocAgent.toml，文件名无论带不带文件夹都不会是这种格式。以 .md 结尾的参数：重新部署。以 .cs? 结尾的参数：在浏览器中显示实时图表。以 .cs! 结尾的参数：生成，并由服务器测试生成的代码。以 .cs 结尾的参数：生成。其他所有参数：以退出码 2 退出，并给出转换器链接。在 .cs! 和 .cs 上传之前，AdHocAgent 按以下顺序做三项检查：描述文件存在，其他参数正确，AdHocAgent.toml 中有 PersonalVolatileUUID 键。第一个失败的检查以退出码 1 结束运行。扩展名的大小写不影响结果。](docs/img/dev-24-agent-dispatch.zh-CN.svg)

如果第一个参数具有易失 UUID 的格式，它就是易失 UUID：`100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`。文件名带不带文件夹都可以。`AdHocAgent MyProtocol.cs`、`AdHocAgent .\MyProtocol.cs` 和完整路径给出同一个任务。

- 如果描述文件不存在，运行停止，报“There is no description file …”。
- 如果其余参数中的 `.cs` 或 `.csproj` 文件不存在，运行也会停止，报“There is no file … Check the path.”。AdHocAgent 不把这种参数当作输出文件夹。
- 如果其余参数中某个存在的文件不是 `.cs` 或 `.csproj` 文件，运行也会停止。

<a id="the-cs-task-generating-code"></a>
### `.cs` 任务：生成代码

`.cs` 任务上传一个描述，并接收生成器由它生成的代码：

```text
AdHocAgent <description>.cs [imported .cs files] [.csproj files] [output folder] [GitHub URL tag tag ...]
AdHocAgent <description>.cs! [the same arguments]
```

`.cs!` 形式执行同样的任务，此外服务器还测试所有主机生成的代码，即使服务器繁忙也测试。

```text
AdHocAgent .\MyProtocol.cs
AdHocAgent .\MyProtocol.cs {output}
AdHocAgent {protocols}\Extended.cs {protocols}\Base.cs {output}
AdHocAgent {protocols}\Extended.cs {protocols}\Descriptions.csproj {output}
```

第一个参数是**描述文件**：保存根项目的文件（[描述文件](#the-description-file)）。AdHocAgent 逐一给描述文件之后的参数分类。它们的位置没有影响：

| 描述之后的参数 | 被当作 |
|:--|:--|
| 第一个看起来像 GitHub URL 的参数（`github.com/...`，带不带 `https://` 和 `www.` 都可以） | 开源模式的起点：该 URL。它之后的每个参数都是标签（[开源](#open-source)） |
| 一个存在的 `.csproj` 文件 | 其中的 `.cs` 文件是编译的候选文件 |
| 一个存在的 `.cs` 文件 | 编译的候选文件 |
| 其他存在的文件 | 错误：运行停止，报“… is not a description (.cs) or a .csproj file” |
| 一个不存在的 `.cs` 或 `.csproj` 路径 | 笔误：运行停止，报“There is no file … Check the path.” |
| 一个存在的文件夹 | **输出文件夹** |
| 一个不存在、含有 `\` 或 `/` 的路径，或一个绝对路径 | **输出文件夹**。AdHocAgent 检查完所有参数后创建它，并显示“The output folder … is made.” |
| 其他参数，例如单词 `Generated` | 错误：运行停止，报“There is no file or folder …”。要创建新的输出文件夹，请把它写成路径：`.\Generated` |

只能给出一个输出文件夹。如果有两个参数都是输出文件夹，运行停止，报“Two output folders are given”。

扩展其他项目的项目需要额外的 `.cs` 文件。这些文件是它导入的项目的源文件（[复用描述](#reusing-descriptions)）。没有输出文件夹参数时，输出文件夹就是工作目录。

描述文件之后的 `.cs` 文件是**候选文件**。AdHocAgent 只编译描述用到的候选文件：

1. AdHocAgent 编译描述文件。
2. 如果描述用到一个它找不到的名字，AdHocAgent 取声明这个名字的每个候选文件。
3. AdHocAgent 对取到的文件重复第 2 步，直到不再加入候选文件。

AdHocAgent 不编译描述没有用到的候选文件。它不把这个文件发送给服务器，也不把它复制进 `.description`。因此，你可以给出一个完整项目的 `.csproj`：其中的其他代码和生成的代码没有影响。

AdHocAgent 对每个文件只取一次。它比较文件的完整路径，大小写没有影响。因此，如果两个参数或一个 `.csproj` 再次指定同一个文件，或者指定了描述文件，AdHocAgent 忽略第二次出现的名字。

`.csproj` 给出 MSBuild 编译的 `.cs` 文件。AdHocAgent 把每个路径相对该 `.csproj` 所在文件夹解析：

- SDK 风格的项目给出其文件夹及下层各文件夹中的每个 `.cs` 文件。它不给出 `bin`、`obj` 以及名字以点开头的文件夹中的文件。如果 `EnableDefaultCompileItems` 或 `EnableDefaultItems` 为 `false`，项目不给出这些文件。
- 然后，项目的 `<Compile>` 项修改这份列表：

| `<Compile>` 项中的写法 | 作用 |
|:--|:--|
| `Include="Library.cs"` | 加入该文件。如果文件不存在，运行停止，报“There is no file …, named by …” |
| `Include="Shared\*.cs"` | 加入与模式相符的文件：名字中的 `*` 和 `?`，`**` 表示任意深度的文件夹 |
| `Include="A.cs;B.cs"` | 加入列表中的每一项 |
| `Include="Shared\*.cs" Exclude="Shared\Old.cs"` | 加入 `Include` 的文件，`Exclude` 的文件除外 |
| `Remove="Old.cs"` | 从这一项之前的文件中移除该文件 |

`.csproj` 的路径可以是相对路径。带 XML 命名空间的 `.csproj`（SDK 之前的格式）也可以使用。如果 `.csproj` 没有给出任何 `.cs` 文件，运行停止，报“… names no .cs file”。这时在其中写出文件，例如 `<Compile Include="Library.cs" />`，或者直接给出 `.cs` 文件。

生成的代码进入接收文件夹 `<output folder>/<description file name without .cs>`。对 `AdHocAgent .\MyProtocol.cs {output}` 来说，这就是 `{output}\MyProtocol`。首次运行时，AdHocAgent 还会在接收文件夹旁边写出部署指令文件，然后停止。之后的每次运行在代码到达后立即部署（[部署工作流](#the-deployment-workflow)）。

<a id="what-a-cs-run-does-step-by-step"></a>
### 一次 `.cs` 运行逐步做什么

上传之前的所有工作都在你的计算机上进行。有错误的描述永远不会发往服务器。

![.cs 运行分为两条泳道：你的机器和生成器。参数正确后，AdHocAgent 检查 PersonalVolatileUUID 键，但设置了 ADHOC_PARSE_ONLY 时不检查。它在本地编译并验证描述。遇到 ADHOC_PARSE_ONLY 可以停止。在开源模式下，它核对 GitHub 副本。它清空接收文件夹。它连接到第一个应答的服务器，最多 5 轮。然后是 Version、Invitation、Login、Invitation 或 InvitationUpdate，以及 Project 上传。运行结束前描述是只读的。然后是 Progress 包。最后 Result 流入接收文件夹，随后部署。失败走向 exit 1 或解析器的退出码。UUID 被拒、5 轮无应答，或结果到达前连接丢失，都以退出码 1 结束运行。之后描述恢复可写。](docs/img/dev-24-cs-run.zh-CN.svg)

1. **UUID 键。** AdHocAgent 检查完参数后，`AdHocAgent.toml` 必须有 `PersonalVolatileUUID` 键。如果没有，运行退出（码 1），并显示注册说明。AdHocAgent 要到登录时才读取这个值。设 `ADHOC_PARSE_ONLY=1` 时，AdHocAgent 不需要这个键。
2. **编译并验证。** AdHocAgent 把描述文件和它用到的文件作为一个 C# 库编译。编译依据的是 AdHocAgent 自带的 `org.unirail.Meta` 类型。编译器警告是关闭的。
   - 如果有编译错误，AdHocAgent 在“The description does not compile as C#:”下显示编译器的错误。然后它退出（码 1），报“Fix the errors above and run again.”。
   - 然后 AdHocAgent 的解析器检查描述声明的模型。它收集描述错误，并在一份报告中一起显示（[描述的问题：一份报告](#the-problems-of-the-description-one-report)）。退出码见 [AdHocAgent 的退出码](#exit-codes-of-adhocagent)。
   - 如果描述没有问题，这一步还会更新描述文件中的编号表（[编号表](#numbers-tables)）。
3. **可选的停止。** 设 `ADHOC_DUMP_BRANCHES=1` 时，AdHocAgent 写出 `branches.dump.txt`。设 `ADHOC_PARSE_ONLY=1` 时，它在这里停止，退出码 0（[AdHocAgent 的环境变量](#environment-variables-of-adhocagent)）。
4. **已发布的副本。** 在开源模式下，AdHocAgent 检查 GitHub 仓库和它的 `adhoc` 文件夹。如果有不同之处，运行退出（码 1），AdHocAgent 什么都不发送（[开源](#open-source)）。
5. **清空接收文件夹。** AdHocAgent 删除 `<output folder>/<description stem>`，并为文件做好准备。它在连接打开之前做这件事，因为生成的文件一到达就写入磁盘。
6. **连接。** AdHocAgent 按顺序尝试生成器服务器（[生成器的端点](#endpoints-of-the-generator)）。
7. **Version、登录、上传、结果。** [与生成器的交换](#the-exchange-with-the-generator)讲解这些步骤。
   - `Project` pack 发出时，AdHocAgent 把描述文件设为只读。
   - `Result` 到达时，AdHocAgent 去掉只读标志，并显示服务器的 `info` 文本。它把描述文件复制到接收文件夹中的 `.description`。然后开始部署。

<a id="endpoints-of-the-generator"></a>
#### 生成器的端点

AdHocAgent 自己找到公共生成器服务器。它按固定顺序尝试它们，并使用第一台应答的服务器。

每次尝试有 10 秒的连接时间。在下列情况下，AdHocAgent 尝试下一台服务器：

- 服务器拒绝连接或不可达，
- 连接时间用完，
- DNS 查询失败，
- 服务器已连接，但 15 秒内没有应答，或没有应答就关闭了连接。

如果没有服务器可试，AdHocAgent 显示一条警告，并在 5 秒后开始新一轮。5 轮都没有应答时，运行退出（码 1），报“None of the servers answered in 5 rounds: nothing is generated.”。服务器应答之后，AdHocAgent 一直使用这台服务器：失败不会让它尝试另一台服务器。

<a id="the-exchange-with-the-generator"></a>
#### 与生成器的交换

这个交换就是 `AdhocProtocol.cs` 的 `Communication` 连接。AdHocAgent 是 `Agent` 主机，生成器是 `Server` 主机：

<details>
<summary>逐状态的交换</summary>

| `Communication` 的状态 | AdHocAgent 发送 | 服务器应答 | AdHocAgent 如何处理应答 |
|:--|:--|:--|:--|
| `Start` | `Agent.Version`：UI 区域性 id 的低字节、本地时区的标准 UTC 偏移（以 15 分钟为单位）、协议版本 `1` | - | - |
| `VersionMatching` | - | `Server.Invitation`，或者 `Server.Info`（版本不匹配或服务器现在不接任务时） | `Info`：显示它并退出（码 1），报“The server did not take the task.” |
| `Login` | `Agent.Login`：易失 UUID，分为两个 64 位的半部分 | - | - |
| `LoginResponse` | - | `Server.Invitation`、带新易失 UUID 的 `Server.InvitationUpdate`，或者 `Server.Info`（服务器拒绝易失 UUID 时） | `InvitationUpdate`：保存新易失 UUID，然后上传。`Info`：显示它，附恢复提示（[UUID](#uuid)），并退出（码 1），报“The server did not let this UUID in: nothing is generated.” |
| `TodoJobRequest` | `Agent.Project`：描述文件、序列化的模型，以及开源模式下的 URL 和标签 | - | 把描述文件设为只读，开始显示进度 |
| `Project` | - | 任意数量的 `Server.Progress`，然后 `Server.Result` 或 `Server.Info` | 显示进度。`Result`：接收文件并部署。`Info`：显示它并退出（码 1），报“Nothing is generated: the server's answer above says why.” |

</details>

描述文件和生成的代码在经过连接时被压缩。`Agent.Project` 和 `Server.Result` 的文件列表经过 `AdhocProtocol.cs` 的 `SrcZip` flow。这个 flow 是一条 Zstd 链（[变换链](#transform-chains)）。

连接可能在 `Result` 完整之前关闭：远端关闭、异常关闭、接收超时或 WebSocket 协议错误。这时 AdHocAgent 显示“Connection closed before the result was complete ... Nothing was deployed; whatever arrived is in &lt;folder&gt;”。运行退出（码 1），报“Nothing is generated: the connection ended before the result came. Run AdHocAgent again.”。服务器在 `Info` 之后关闭连接。这种情况下，AdHocAgent 不显示这两条消息。它显示 `Info` 和上表中的结束消息。

<a id="the-progress-of-a-task"></a>
#### 任务的进度

服务器处理任务时会发送 `Server.Progress` pack。在终端上，AdHocAgent 在同一位置反复重绘一个区块：

- 任务一行：从开始起的时间和任务的进度，
- 每种语言一行：当前的 pass、当前的工作和该语言的进度。

```text
MyProtocol · 00:41 · 29%
  Java   pass 2 of 4   generating code   ███████░░░░░░░░░  43%
  C#     pass 2 of 4   compiling         █████░░░░░░░░░░░  31%
  TS     pass 1 of 4   compiling         ██░░░░░░░░░░░░░░  12%
```

如果输出被重定向（例如重定向到流水线的日志），AdHocAgent 改为写出普通行。它只写出始终成立的行：

- 任务已被接受，
- 某种语言的一个 pass 已完成，
- 结果到达。

较新的服务器可能发来这个 AdHocAgent 没有对应文本的编号。AdHocAgent 把这样的值显示为编号。

<a id="the-problems-of-the-description-one-report"></a>
#### 描述的问题：一份报告

AdHocAgent 不会停在描述中的第一个错误上。检查发现错误时，AdHocAgent 记录它，并继续检查下一个声明。检查分阶段进行：
AdHocAgent 读取声明，检查模型，然后分配编号。在一个阶段结束时，如果有问题，AdHocAgent 在一份报告中显示所有问题并停止。
它不写任何文件（包括编号表），也不发送任何东西。

报告是一条错误消息。第一行说明有多少个问题。然后每个问题都有它的编号，以及它在文件中的位置（以链接形式给出）：

```text
[12:00:00 ERR] The description has 3 problems: nothing is generated. Fix them all, then run again.

               1. The name _id ({project}\Shop.cs:12) ...
               2. The name String ({project}\Shop.cs:20) is the name of a core type ...
               3. ...
[12:00:00 INF] The list is also in {project}\Shop.problems.txt
```

AdHocAgent 还把同样的文本（不带颜色）写入描述旁边的 `<description>.problems.txt`。没有发现问题的运行会删除这个文件。
因此，运行 AdHocAgent 的 AI 助手或脚本可以从文件或输出中读取完整的列表。

运行以报告中第一个问题的代码退出（[AdHocAgent 的退出码](#exit-codes-of-adhocagent)）。

有些错误会立即停止运行：

- 不能作为 C# 编译的描述。编译器的报告已经把它的所有错误一起显示出来；
- 缺失的文件，或 AdHocAgent 无法写入的文件；
- 必须在控制台中重命名的名字（代码 123）。

> [!NOTE]
> 只有当之前的各阶段都没有发现问题时，一个阶段才会运行。因此，修正一份报告中的所有问题之后，下一次运行可能发现后面阶段的
> 问题。如果检查在一个有错误的声明上失败，AdHocAgent 显示它已发现的问题，并加上“The checks stopped early …”。
> 修正这些问题，然后再运行。

<a id="the-received-folder"></a>
#### 接收文件夹

接收文件夹是 `<output folder>/<description file name without .cs>`。它的第一层是每种语言一个文件夹（`InCS`、`InJAVA`、`InTS`）。每个语言文件夹下，是该语言生成的每个主机一个文件夹（[主机、语言、生成的代码](#hosts-languages-generated-code)）。主机文件夹里有什么、AdHocAgent 如何部署各部分，见[主机文件夹里有什么](#what-a-host-folder-holds)。

- AdHocAgent 一收到文件，就直接写入磁盘。收到的路径可能指向接收文件夹之外的位置：绝对路径，或用 `..` 向上的路径。AdHocAgent 拒绝这样的路径，运行退出（码 2）。
- 当 `Result` 完整时，AdHocAgent 把描述文件和随它编译的每个文件复制到接收文件夹中的 `.description`。
  - 描述文件只带文件名发往服务器，不带文件夹。如果两个文件同名，扩展名前的计数器让名字不同（`Common.cs`、`Common1.cs`）。`.description` 使用同样的名字。
  - 每次部署都会把这个文件夹复制进备份。[`.cs~` 任务](#the-cs-task-which-hosts-a-change-reaches)在那里找到生成已部署代码所用的描述。
- 接收文件夹根目录下以点开头的名字，如 `.description`，是 AdHocAgent 自己的记录。AdHocAgent 从不把它列入指令文件，从不处理它，也从不部署它。
- AdHocAgent 在部署后保留接收文件夹。因此，你可以修改路由，再次部署这个文件夹，而无需重新生成（[`.md` 任务](#the-md-task-redeploying-received-code)）。

<a id="pitfalls-of-the-cs-task"></a>
### `.cs` 任务的陷阱

- **服务器处理描述时，描述是只读的。** `Project` pack 发出时，AdHocAgent 设置这个标志。如果你在这时保存修改，修改不会出现在返回的代码里。
  - 运行结束时，AdHocAgent 去掉这个标志，无论运行如何结束：结果、错误、连接丢失、Ctrl+C。
  - 只有被杀死的运行（从外部被停止的进程）会保留这个标志。这时，下一次需要新编号的运行会停止，报“... is read-only, and its numbers tables need new lines ...”。
  - 这样的文件的副本也是只读的。

  手动去掉这个标志（`attrib -r MyProtocol.cs`、`chmod u+w MyProtocol.cs`，或用你的编辑器）。
- **AdHocAgent 删除接收文件夹。** 在连接打开前，它删除 `<output folder>/<description file name without .cs>` 及其全部内容。用一个临时文件夹作为输出文件夹。绝不要用含有你自己的子文件夹的文件夹：

  ```text
  ✗ AdHocAgent .\MyProtocol.cs {app}        {app}\MyProtocol 被删除
  ✓ AdHocAgent .\MyProtocol.cs {output}    只放接收代码的文件夹；部署把它复制进你的项目
  ```

- **输错的路径会变成新的输出文件夹。** 如果一个含有 `\` 或 `/` 的路径，或一个绝对路径，不存在，AdHocAgent 把它创建为输出文件夹。例如，`AdHocAgent .\MyProtocol.cs {ouput}` 把代码接收到新建的文件夹 `{ouput}` 中。请留意消息“The output folder … is made.”。输错的 `.cs` 或 `.csproj` 路径不会被当作文件夹。运行停止，报“There is no file … Check the path.”。
- **`.csproj` 只给出候选文件。** 只有当描述用到 `.csproj` 中某个文件声明的名字时，AdHocAgent 才编译这个文件。项目的其他代码、生成的代码和运行时库不加入编译，也不发送给服务器。
  - AdHocAgent 取声明描述所用名字的每个候选文件。如果两个候选文件声明同一个类型，或者描述用到一个命名空间，AdHocAgent 取声明它的所有文件。这时，同一类型的两个声明会使编译停止。
  - 如果 `.csproj` 没有给出任何 `.cs` 文件，运行停止，报“… names no .cs file”。当项目不是 SDK 风格的项目、也没有 `<Compile>` 项时，或者当 `EnableDefaultCompileItems` 为 `false` 时，就会这样。

  ```text
  ✓ AdHocAgent .\MyProtocol.cs .\MyApp.csproj     只编译 MyApp 中描述用到的文件
  ✓ AdHocAgent .\MyProtocol.cs .\Library.cs       对单个文件也一样
  ```

- **服务器不接的任务以退出码 1 结束。** AdHocAgent 显示服务器的消息。如果服务器在登录之前拒绝，运行以“The server did not take the task.”结束。如果服务器在上传之后拒绝，运行以“Nothing is generated: the server's answer above says why.”结束。见 [AdHocAgent 的退出码](#exit-codes-of-adhocagent)。

<a id="the-md-task-redeploying-received-code"></a>
### `.md` 任务：重新部署已接收的代码

```text
AdHocAgent .\MyProtocol.md
AdHocAgent "{output}\MyProtocol.md"
```

参数是一个部署指令文件。AdHocAgent 只针对它以前收到的文件再次部署。它不上传任何内容，也不需要易失 UUID。在你修改路由之后，或调试部署时，使用这个任务。

接收文件夹是指令文件的路径去掉 `.md`。对 `{output}\MyProtocol.md` 来说，它是文件夹 `MyProtocol`。AdHocAgent 先在指令文件旁边找这个文件夹，然后在工作目录里找。如果两处都没有，运行退出（码 1）。消息是“The received files ... are neither in ... nor in the working folder ...: there is nothing to deploy.”。

指令文件中的命令在接收文件的副本中运行，或在接收文件夹本身中运行（[生命周期钩子](#lifecycle-hooks)）。因此，工作目录对这些命令中的路径没有影响。

部署做什么，见[部署与智能合并](#deployment-and-smart-merge)。

<a id="the-cs-task-which-hosts-a-change-reaches"></a>
### `.cs~` 任务：变更波及哪些主机

```text
AdHocAgent .\MyProtocol.cs~ [<previous version>~] [imported .cs / .csproj files] [output folder]
```

`.cs~` 任务把描述与其先前版本比较。它写出 `<output folder>/<description stem>.changes.html`：你必须更新的主机，以及原因。AdHocAgent 不上传任何内容，不需要易失 UUID，也不写入两个版本中的任何一个。

- 先前版本是第一个以 `~` 结尾的其他参数。它可以是一个描述文件、一个存放描述文件的文件夹，或一个部署备份文件夹。
- 如果没有这样的参数，AdHocAgent 取上一次部署保存的描述。
- 如果输出没有被重定向，页面在默认浏览器中打开。

下列主题见[演进协议](#evolving-a-protocol)：

- AdHocAgent 如何找到先前版本，
- 什么让一个主机必须更新，
- 脚本从页面读取的 JSON。

<a id="adhocagent-without-arguments"></a>
### 不带参数运行 AdHocAgent

如果你不带参数运行 AdHocAgent，它做下列事情：

1. 显示它的帮助。
2. 在**工作目录**写出描述模板 `MyProtocolDescription.cs`。如果同名文件已经存在，AdHocAgent 保留该文件，不写出模板。
3. 如果它的输入没有被重定向，等待按 Enter。

该模板是[快速入门](GETTING_STARTED.zh-CN.md)的起点。

<a id="adhocagenttoml"></a>
### AdHocAgent.toml

AdHocAgent 从 `AdHocAgent.toml` 读取设置。它只在 AdHocAgent 可执行文件所在的文件夹里找这个文件。AdHocAgent 在保存你的易失 UUID 时创建这个文件。文件中包含：

- 各项设置的说明，
- 生成代码的格式化工具。

如果没有这个文件，就表示还没有易失 UUID。这时运行会告诉你如何获取。

每个设置占一行：

- `key = "value"`，
- 或 `key = 'value'`。这是字面字符串：其中的双引号是值的一部分。

以 `#` 开头的行是注释。AdHocAgent 保存 UUID 时，只写 UUID 的那几行。其他行保持原样。

| 键                                | 内容                                                                                                | 由谁写入                                    |
|:----------------------------------|:----------------------------------------------------------------------------------------------------|:-------------------------------------------|
| `PersonalVolatileUUID`            | 你的个人易失 UUID，登录时发送                                                                            | `AdHocAgent <uuid>`，以及每次 UUID 轮换       |
| `PreviousVolatileUUID`            | 上一次更改所替换的 UUID                                                                               | AdHocAgent，在它保存新 UUID 时               |
| `format_java` ... `format_swift`  | 部署时格式化某种语言生成代码的命令行（[格式化生成的代码](#formatting-the-generated-code)）                     | 模板。你修正路径                              |
| `keep_backups`                    | 部署后保留一个接收文件夹的多少个备份文件夹，保留最新的那些。默认值是 `"10"`。`"0"` 保留全部（[自动备份与恢复](#automated-backups-and-restoration)） | 模板。你修改数字                              |

```toml
PersonalVolatileUUID = "100b9fd2-e593-485b-a2fe-9b9c82bc1e3f"
keep_backups = "10"
```

如果 `AdHocAgent.toml` 没有 `keep_backups` 行，AdHocAgent 取它内置模板中的值。生成和部署时，AdHocAgent 不读取其他键。

<a id="formatting-the-generated-code"></a>
#### 格式化生成的代码

生成的代码到达时没有格式化。部署在复制文件之前格式化它。每种语言的文件交给该语言的格式化工具，你在 `AdHocAgent.toml` 中设置它。部署格式化的是它要部署的文件的临时副本，因此接收文件不会改变。它不格式化这些文件：

- 带 `⛔` 的主机或条目的文件，
- 列表没有要求的 demo 或项目文件，
- `lib` 的文件。

格式化工具是 AdHocAgent 的设置，不是某次部署的设置。因此，所有项目的格式化工具都在同一处。部署指令文件只保存路由和你自己的步骤。

<details>
<summary>各语言的格式化工具</summary>

| 键             | 文件                                      | 模板中写的格式化工具                                                        | 安装                         |
|:---------------|:------------------------------------------|:----------------------------------------------------------------------------|:-----------------------------|
| `format_java`  | `.java`                                   | [clang-format](https://releases.llvm.org/download.html) `-i`，Allman 风格，4 空格 | LLVM                         |
| `format_cs`    | `.cs`                                     | clang-format，同一风格                                                       | LLVM                         |
| `format_cpp`   | `.cpp`、`.hpp`，以及文件夹 `InCPP` 中的 `.h` | clang-format，同一风格                                                       | LLVM                         |
| `format_c`     | `.c`，以及其他文件夹中的 `.h`               | clang-format，同一风格                                                       | LLVM                         |
| `format_ts`    | `.ts`                                     | [prettier](https://prettier.io/docs/en/install.html) `--write`              | `npm install -g prettier`    |
| `format_rs`    | `.rs`                                     | `rustfmt`，行宽最多 200 列                                                   | 随 Rust 提供                 |
| `format_go`    | `.go`                                     | `gofmt -w`                                                                  | 随 Go 提供                   |
| `format_py`    | `.py`、`.pyi`                             | [ruff](https://docs.astral.sh/ruff/) `format`，行宽最多 200 列                | `pip install ruff`           |
| `format_dart`  | `.dart`                                   | `dart format`，行宽最多 200 列                                               | 随 Dart 和 Flutter 提供      |
| `format_swift` | `.swift`                                  | `swift-format format -i`，行宽最多 200 列                                    | 随 Swift 6 提供              |

生成的代码用完整路径命名它的类型。因此，行很宽。

</details>

每个值都是一条**命令行**，形式是其格式化工具接受的形式。格式化工具各不相同，所以你像写 shell 步骤一样写这一行。agent 把该语言的文件放进去：

| 命令行中的内容 | 运行方式                                                                 | 示例                                                     |
|:---------------|:-------------------------------------------------------------------------|:---------------------------------------------------------|
| `FILES`        | 对所有文件运行一次：一行放下命令行能容纳的文件数，然后对其余文件再运行     | `'gofmt -w FILES'`                                       |
| `FILE_PATH`    | 每个文件运行一次，用于只接受一个文件的格式化工具                           | `'astyle --style=allman FILE_PATH'`                      |
| 两者都没有     | 在副本的文件夹中按原样运行一次：`InCS/MyHost` 就是该主机的文件夹           | `'dotnet format whitespace --folder "InCS/MyHost"'`      |

```toml
# 不在 PATH 上的格式化工具：在字面字符串里用双引号写出它的完整路径
format_cpp = '"{programs}/LLVM/bin/clang-format.exe" -i -style=file FILES'
# 不格式化的语言
format_go = ''
```

- AdHocAgent 按名字调用格式化工具，就像它们在 `PATH` 上一样。对于装在别处的格式化工具，在值中写出它的完整路径。
- AdHocAgent 跳过未安装的格式化工具，并给出警告：`prettier is not installed: 75 files go unformatted`。这个格式化工具的文件不经修改就部署，部署继续。
- AdHocAgent 报告失败的格式化工具，方式与报告失败的步骤相同。
- 格式化之后，AdHocAgent 移除格式化工具在 region 标记（`#region`、`//#region`、`//region` 形式）之前加的缩进。这样，AdHocAgent 能在行首找到每个标记。
- 如果 `AdHocAgent.toml` 没有某种语言的键，AdHocAgent 取它内置模板中的值。
- 旧的 `AdHocAgent.toml` 可能来自模板还没有格式化工具的时候。第一次部署时，AdHocAgent 给这样的文件加上格式化工具一节，并附一条提示。在那里修正路径。


<a id="uuid-1"></a>
### UUID

你访问生成器的凭据是一个个人**易失 UUID**。它是一个 128 位标识符，服务器会不时替换它。易失 UUID 代替登录名和密码，因此运行不需要人登录。

<a id="getting-your-first-volatile-uuid"></a>
#### 获取你的第一个易失 UUID

1. 登录 GitHub。
2. 在 [Sign-Up Discussion](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up) 中发一条消息。

2-3 分钟内，帖子消失，你会收到一封邮件：

- **第一次**，你的 GitHub 邮箱会收到一封邀请，邀请你加入 AdHoc-Protocol 组织中你的**私有**仓库。接受邀请。仓库中显示你的易失 UUID。如果没有收到邮件，检查你的 GitHub 通知设置和垃圾邮件文件夹。
- **之后每一次**，服务器把新的易失 UUID 写进该仓库的 README。你的 GitHub 邮箱也会收到新的易失 UUID，而且**之前的那个停止生效**。如果你的访问被暂停，README 不显示新的易失 UUID，而是告诉你原因和截止时间。
- **帖子还在时**，说明请求在队列中等待，或服务器不可用。你什么都不用做：服务器会自动处理请求。

一个易失 UUID 只对应一台计算机。易失 UUID 会不时变化，所以它无法在两台计算机上工作。换了新计算机或重装系统后，再发一次帖子。之后，之前那台计算机失去访问权。

<a id="applying-a-volatile-uuid"></a>
#### 应用易失 UUID

```text
AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f
```

如果第一个参数具有 UUID 的格式，AdHocAgent 把它存为你的易失 UUID：

- AdHocAgent 接受所有形式的 GUID：带或不带连字符，带或不带大括号。
- AdHocAgent 把 UUID 以带连字符的形式存入 `AdHocAgent.toml`。
- 如果 UUID 与已存的值相等，AdHocAgent 不改动文件。
- 如果 UUID 不同，AdHocAgent 把被替换的值保留为 `PreviousVolatileUUID`。它先把文件写到 `AdHocAgent.toml.tmp`，再用这个文件覆盖原文件。因此，中断的写入不会留下截断的文件。

运行以“Your personal volatile UUID is saved in …”和该文件的完整路径结束。

不具有易失 UUID 格式的参数，AdHocAgent 都当作文件名读取。因此，它不会存储输错的易失 UUID。这样的运行以退出码 2 停止，并显示“Unsupported file type: …”。

<a id="uuid-rotation-and-recovery"></a>
#### UUID 轮换与恢复

登录时，服务器可能发来带有新易失 UUID 的 `InvitationUpdate`。AdHocAgent 按 `AdHocAgent <uuid>` 的方式存储它：被替换的 UUID 成为 `PreviousVolatileUUID`。然后 AdHocAgent 上传任务。

被替换的 UUID 不能再用。因此，要保管好 `AdHocAgent.toml`。它是唯一存放当前 UUID 的地方。旧值的所有其他副本都会过时。

如果服务器拒绝一个 UUID，AdHocAgent 显示服务器的消息。如果文件里有 `PreviousVolatileUUID`，AdHocAgent 还会显示重新应用它的命令：

```text
AdHocAgent <PreviousVolatileUUID>
```

在新的易失 UUID 被确认之前，服务器保持之前的易失 UUID 有效。因此，当你重新应用之前的 UUID 时，服务器会给你一个新的易失 UUID，无需重新注册。只有这样做不成功时，才重新注册。

<a id="open-source"></a>
### 开源

开源模式只用于使用 AdHoc 的项目目录。要进入这个目录，项目必须具备：

- 一个至少有 **500 star** 的公开 GitHub 仓库；
- 该仓库中名为 **`adhoc`** 的文件夹，以相同文件名存放任务上传的**每个**文件的副本。这些文件是描述文件，以及描述用到的每个其他文件（[`.cs` 任务](#the-cs-task-generating-code)）；
- 项目的主题标签。

把文件夹的 URL 放在文件参数之后。然后写标签，每个参数一个标签：

```text
AdHocAgent .\MyProtocol.cs https://github.com/owner/repo/tree/main/path/to/adhoc networking telemetry iot
AdHocAgent .\MyProtocol.cs .\Shared.cs {output} https://github.com/owner/adhoc networking
```

URL 结束路径列表。URL 之后的每个参数都是标签。因此，导入和输出文件夹要放在 URL 前面。`.cs?` 和 `.cs~` 任务不上传任何内容，因此它们忽略 URL 和标签。URL 可以有两种形式：

| URL                                                        | 指向                                                                                              |
|:-----------------------------------------------------------|:--------------------------------------------------------------------------------------------------|
| `https://github.com/owner/repo/tree/<branch>/<path>/adhoc` | 分支 `<branch>` 上 `<path>` 处的 `adhoc` 文件夹。`<path>` 可以为空（`.../tree/main/adhoc`） |
| `https://github.com/owner/adhoc`                           | 仓库本身，名为 `adhoc`，在其默认分支上                                                             |

URL 和标签的规则：

- 协议部分（`https://` 或 `http://`）和 `www.` 可选，字母大小写不限。
- AdHocAgent 去掉仓库名的 `.git` 后缀。
- 最后一段必须恰好是 `adhoc`。
- AdHocAgent 拒绝所有其他 URL（代码 1）。例如：不带 `/tree/<branch>/` 且不是仓库根的 URL，以及名字不是 `adhoc` 的文件夹。
- 标签以字母开头。标签的其余字符是字母、数字、`-` 和 `_`，均为 ASCII。
- 你必须至少给出一个标签。

本地验证之后、上传任何内容之前，AdHocAgent 检查这些条件：

- 忽略大小写时，没有两个上传文件同名。一个 GitHub 文件夹里，一个名字只能有一个文件。
- 仓库是公开的，且至少有 500 star。
- 该文件夹（在指定分支或默认分支上）存有与每个上传文件同名的文件。只算直接在该文件夹中的文件。文件夹里也可以有其他文件。
- AdHocAgent 去掉 UTF-8 BOM、并把 CRLF 和 CR 行尾改为 LF 之后，每个副本与上传文件相等。原因是：git 在检出时会改变 BOM 和行尾。

如果某个条件不成立，AdHocAgent 拒绝任务（代码 1），什么都不发送。消息告诉你要改什么。服务器会再做一遍同样的检查。因此，发布的副本必须与你用来生成的文件保持完全一致。

AdHocAgent 通过 GitHub API 做这些检查。没有令牌时，GitHub API 每小时接受来自一个地址的 60 次请求。如果 GitHub 拒绝请求（403 或 429），消息会告诉你这一点。要解除这个限制，设置 `GITHUB_TOKEN`。404 表示仓库或文件夹不存在，或仓库是私有的。

URL 和标签通过 `AdhocProtocol.cs` 的 `Project.github` 和 `Project.tags` 字段发往服务器。每个字段最多 1 000 个字符。在 `Project.tags` 中，标签之间用单个空格分隔。如果运行不带 URL，这两个字段都为空。

<a id="environment-variables-of-adhocagent"></a>
### AdHocAgent 的环境变量

| 变量                    | 效果                                                                                                                                                                                                             |
|:------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `ADHOC_PARSE_ONLY=1`    | `.cs` 任务编译并校验描述，然后以退出码 0 停止。AdHocAgent 不上传任何内容。不需要 `PersonalVolatileUUID` 键                                                                          |
| `ADHOC_DUMP_BRANCHES=1` | `.cs` 任务在描述旁边写出 `branches.dump.txt`。该文件列出：每个连接、Actor、状态和分支及其 pack 和这些 pack 的 id，连接每一侧发送和解析的 pack，pack 头部，以及每个主机的实现设置                                    |
| `ADHOC_VERBOSE=1`       | AdHocAgent 还会显示它的工作结果：每个流的变换链，每个被 trim 的字段在哪些链路上被切开，每个虚拟连接的路由，每个角色的权限，它读取的配置文件。没有这个变量时，运行只显示需要你注意的内容 |
| `ADHOC_TRACE=1`         | AdHocAgent 的每条消息都以写出它的那行 AdHocAgent 源代码结尾。用于关于 AdHocAgent 本身的报告 |
| `NO_COLOR`（任意值） | AdHocAgent 的输出及它运行的工具的错误输出中不使用 ANSI 颜色。输出被重定向时，颜色也关闭                                                                                                                          |
| `FORCE_COLOR`（任意值） | 输出被重定向时，AdHocAgent 的输出也带颜色。用于显示 ANSI 颜色的 CI 日志 |
| `GITHUB_TOKEN`          | 开源模式：用于 GitHub API 检查的令牌。它解除没有令牌时每小时 60 次请求的限制                                                                                                                                     |

<a id="exit-codes-of-adhocagent"></a>
### AdHocAgent 的退出码

每条消息是一项，含时间、级别和文本。级别有红色的 `ERR`、黄色的 `WRN` 和青色的 `INF`。

消息指明它所说的位置：

- 用描述文件的完整路径和行号：`{projects}\Shop\Shop.cs:42`；
- 对于 C# 编译器的错误，用行和列：`{projects}\Shop\Shop.cs(42,17)`。

点击这个位置，VS Code、JetBrains 的各个 IDE 和 Windows Terminal 会在那里打开文件（有些需要 Ctrl+点击）。本手册中，位置写作 `(line N)`。

一次运行显示需要你注意的内容：错误、警告，以及它写出的文件。`ADHOC_VERBOSE=1` 再加上 AdHocAgent 的工作结果。用 `NO_COLOR` 时没有颜色，输出进入文件或管道时也没有颜色。`FORCE_COLOR` 在这些情况下也打开颜色，用于显示颜色的 CI 日志。

当 AdHocAgent 有意停止时，它执行这些步骤：

1. 记录原因。如果代码不是 0，按错误记录原因。
2. 显示“Press ENTER to exit”，并等待一行输入。只有当输入和输出都是控制台时，它才这样做。
   如果由脚本、CI 作业或 AI 助手运行 AdHocAgent，输入或输出被重定向，运行立即退出。
3. 带代码退出。

有些运行不带这个提示，以代码 0 结束：应用了易失 UUID、`ADHOC_PARSE_ONLY`、写出了影响报告、首个指令文件。

| 代码                          | 何时                                                                                                                                                                                                                                                                                                                                                                                               |
|:------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `0`                           | 任务完成：部署完成、UUID 已应用、报告已写出、`ADHOC_PARSE_ONLY` 停止了运行、首个指令文件已生成、对“Deploy now?”回答了 `n` |
| `1`                           | 默认错误：配置、不正确的参数、描述中的编译错误、开源检查、5 轮都没有应答的服务器、服务器拒绝的登录、在结果之前结束的连接、失败的部署、指令文件中没有路由、接收文件夹缺失、无法写入的目标文件、C# 处理步骤失败，以及许多描述错误 |
| `2`                           | 不支持的文件类型、接收路径在接收文件夹之外，以及许多描述错误。例如：一个文件声明了多个项目，互不导入的项目中出现两处特性替换（[复用描述](#reusing-descriptions)） |
| `22`                          | 状态、常量集或其他声明位于连接体的错误位置（[描述文件](#the-description-file)、[常量与枚举](#constants-and-enums)） |
| `23`                          | 不支持类型的字段                                                                                                                                                                                                                                                                                                                                                                                   |
| `45`                          | 连接与主机：没有连接的根项目、没有语言标记的主机、种类不对的配置目标（[主机、语言、生成的代码](#hosts-languages-generated-code)） |
| `56`                          | 常量：不支持类型的常量（[常量与枚举](#constants-and-enums)） |
| `66`                          | 编号：一个项目中同类的两个实体编号相同，或者某个 pack 或虚拟连接生成的名字与它声明的名字不同（[编号表](#numbers-tables)） |
| `77`                          | trim 与 `Resumable` 端点（[Trims](#trims)、[会话、保证送达、UDP](#sessions-guaranteed-delivery-udp)） |
| `88`                          | `Stream` 和 `File` pack 与字段（[流](#streams)） |
| `123`                         | 生成的代码无法保留的名字：与生成的连接的成员同名的 Actor，与其承载连接的成员同名的虚拟连接，两个项目顶层的同一个名字。在控制台中，AdHocAgent 提议新名字，在描述中改掉它们并停止：再运行一次。还有：编号表需要新行的只读描述文件 |
| `-1`（Linux 和 macOS 上为 255） | 你取消了：在孤立代码提示处，或在处理步骤或钩子失败后按 `N`。还有：输入被重定向时遇到孤立代码、AdHocAgent 无法启动的外部命令、有些文件无法写入的部署（AdHocAgent 写入其他文件，恢复脚本可以放回之前的文件），以及一些描述错误。这些描述错误是：最小值等于最大值的取值范围，用在不接受 `[MinMax]` 的类型上的 `[MinMax]`，与字段不匹配的 `[D]` 参数。最后一种错误的例子：非数组字段上的数组长度，非字符串、Map 或 Set 字段上的 `+` 长度 |

当 AdHocAgent 收集描述问题时，运行以报告中第一个问题的代码退出。

这些代码用于诊断，而不是接口。脚本只能依赖零与非零之分。

<a id="running-adhocagent-in-a-pipeline"></a>
### 在流水线中运行 AdHocAgent

AdHocAgent 可以无人值守运行：在流水线中、在脚本中或在 AI 助手之下。遵守这些规则：

- **在各次运行之间保留 `AdHocAgent.toml`。** 服务器会替换易失 UUID，被替换的易失 UUID 不能再用。每次运行前恢复该文件，每次运行后保存它。这样，每次运行都以上一次运行收到的易失 UUID 开始。
- **只校验不生成。** `ADHOC_PARSE_ONLY=1` 在拉取请求中检查描述，不上传它。
- **使用退出码。** 如果运行没有得到生成的代码，它以非 0 的退出码结束。例如：被拒绝的登录、在结果之前结束的连接、失败的部署。完成的部署会记录“✔ The code is deployed”。
- **纯文本输出。** 重定向的输出没有颜色，进度以普通行显示。`NO_COLOR` 在终端上也关闭颜色。输出被重定向时，AdHocAgent 什么都不询问，也不等待按键。
- **一次给出所有问题。** 描述的问题在一份报告中给出，这份报告也在 `<description>.problems.txt` 中（[描述的问题：一份报告](#the-problems-of-the-description-one-report)）。AI 助手可以读取这个文件，一次修正所有问题。
- **开源模式**：如果流水线与其他 GitHub API 用户使用同一个地址，需要 `GITHUB_TOKEN`。
- **通过输入回答提示。** 用管道传入答案，例如 `echo y | AdHocAgent .\MyProtocol.cs`。要回答 `n`，从空源重定向输入。
- **孤立 region 总是需要人。** 输入被重定向时，部署在写入任何东西之前停止（代码 -1）。用交互式运行解决它。

<a id="prompts-of-adhocagent-with-redirected-input"></a>
#### 重定向输入时 AdHocAgent 的提示

| 提示                                                                          | 何时                                                                                                                                                                        | 重定向输入或输出时                                                                                                                                                                                                                                                                |
|:------------------------------------------------------------------------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| “Deploy now? (y = deploy now / n = update the list and stop, deploy later)”   | 接收的文件与指令文件不再匹配，或目标位置有孤立文件（[一次部署运行，逐步说明](#one-deployment-run-step-by-step)） | 读一行。以 `y` 开头的行执行部署。其他所有输入（包括输入结束）更新列表，并以代码 0 退出。如果只有输出被重定向，AdHocAgent 不询问：它更新列表，并以代码 0 退出 |
| “Remove it and go on? (y/N)”                                                  | 含有你的代码的 region 不在新代码中（[孤立代码保护](#orphaned-code-protection)） | 不询问。部署在写入目标之前停止，并显示“The deployment is stopped: your code above would be removed, and with the input or the output redirected there is nobody to agree.”（代码 -1） |
| “Go on with the deployment? Enter N to stop, anything else to go on:”         | 某个处理步骤或钩子失败：它以非 0 的退出码结束 | 不询问。AdHocAgent 显示警告“The deployment goes on: with the input or the output redirected there is nobody to ask.”，部署继续 |
| “Press ENTER to exit”                                                         | 有意停止（[AdHocAgent 的退出码](#exit-codes-of-adhocagent)） | 不显示。运行立即退出 |

提示只在其条件出现时出现。如果指令文件与接收的文件匹配，且部署没有发现孤立文件，部署就不询问。

<a id="descriptions-from-other-schema-languages"></a>
### 从其他 schema 语言得到描述

AdHocAgent 只读 AdHoc 描述。独立的转换器把现有的 schema 转成 AdHoc 描述，你可以从它开始。每个转换器有自己的仓库。例如，转换器把 union 转成一个由可选字段组成的 pack，每个备选一个字段（[字段和类型](#fields-and-types)）。检查转换器的结果。见
[converters to AdHoc protocol](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol)。

<a id="third-party-components-of-adhocagent"></a>
### AdHocAgent 的第三方组件

AdHocAgent 面向 .NET 10，使用这些包：

| 包                                                                                                                                        | 版本    | 用途                                                                                                  |
|:------------------------------------------------------------------------------------------------------------------------------------------|:--------|:------------------------------------------------------------------------------------------------------|
| [Microsoft.CodeAnalysis.CSharp](https://www.nuget.org/packages/Microsoft.CodeAnalysis.CSharp/) 和 Microsoft.CodeAnalysis.Common (Roslyn)  | 5.9.0   | 编译和读取描述，以及编译部署的 C# 处理步骤                                                              |
| [AdHoc.Crypto](https://github.com/AdHoc-Protocol/adhoc-crypto/releases/latest)                                                              | 0.1.*   | 原生库 `adhoc-crypto`。它提供运行时库的 Zstd 阶段。这个阶段压缩 AdHocAgent 发往服务器和从服务器接收的文件 |

---

<a id="deployment-and-smart-merge"></a>
## 部署与智能合并

*流程：描述 → AdHocAgent → 生成器 → 生成的代码 → **智能合并与部署** → 运行时*

部署是 `.cs` 运行的最后一步。在这一步，AdHocAgent 把收到的代码复制进你的项目文件夹。**部署指令文件**指明每个文件去哪里。它是一个 Markdown 文件。AdHocAgent 生成它一次，之后由你编辑。部署期间，AdHocAgent 还执行这些操作：

- 把你写在生成文件里的代码合并进这些文件的新版本（**智能合并**）。
- 为它覆盖或删除的每个文件做一份备份。它还写出能把这些文件放回去的脚本。

部署在以下时机执行：

- 指令文件有路由时，在每次 `.cs` 运行之后立即执行；
- 单独执行，用 `.md` 任务处理 AdHocAgent 之前收到的代码（[AdHocAgent](#adhocagent)）。

![部署在磁盘上的文件夹。输出文件夹 {output} 存放接收文件夹 MyProtocol、指令文件 MyProtocol.md、上一份列表 MyProtocol.1.md 和备份文件夹 MyProtocol_1。接收文件夹含 .description 以及语言文件夹和主机文件夹。备份文件夹含恢复脚本、.description 和镜像文件。InCS/Server 行上的路由把 gen、lib 和许可证复制到 {projects}/server/protocol。这个文件夹是生成器的领地。项目自己的 Server.csproj 和 src 文件夹在它旁边，部署不改动它们。demo.cs 和 Project.csproj 留在接收文件夹中，除非列表中有它们的行。](docs/img/dev-25-deploy-folders.zh-CN.svg)

<a id="the-deployment-workflow"></a>
### 部署工作流

1. **第一次运行。** 第一次 `.cs` 运行找不到指令文件。AdHocAgent 在接收文件夹旁边写出一个。它记录一条警告，告诉你如何再次运行，并以退出码 0 结束。AdHocAgent 什么都不部署。
2. **写路由。** 打开指令文件。找到你使用的每个主机文件夹的行。在这一行的末尾，加一条路由，指向只存放生成的代码的文件夹。在你不使用的每个主机的行尾，写上 `⛔`。
3. **部署。** 在存放指令文件的文件夹中，运行 `AdHocAgent .\MyProtocol.md`。这条命令部署 AdHocAgent 之前收到的代码，不重新生成代码。每次改动路由后，再运行它。
4. **重复。** 之后的每次 `.cs` 运行在结果到达后立即部署。AdHocAgent 把你的路由、你在指令文件里的备注和你在生成文件里的代码，从一次生成保留到下一次。

<a id="the-deployment-instructions-file"></a>
### 部署指令文件

指令文件的名字就是接收文件夹的名字：`<received folder name>.md`。接收文件夹的名字来自描述文件。例如，`MyProtocol.cs` 给出接收文件夹 `MyProtocol` 和指令文件 `MyProtocol.md`。

名字把指令文件与它的接收文件夹联系起来。因此，不要重命名这个文件。要移动其中一个，就把两个一起移动。

<a id="where-the-instructions-file-is-looked-for"></a>
#### 指令文件的查找位置

| 任务  | AdHocAgent 在哪里找                                                                                                                        |
|:------|:-------------------------------------------------------------------------------------------------------------------------------------------|
| `.cs` | 接收文件夹旁边（即输出文件夹中），然后是工作目录。如果两处都没有该文件，AdHocAgent 在接收文件夹旁边生成一个新的                           |
| `.md` | 你指定的文件。接收文件夹是这个文件的路径去掉 `.md`。AdHocAgent 先在该文件旁边找接收文件夹，然后在工作目录里找                               |

AdHocAgent 不在描述文件所在的文件夹中查找，除非它是输出文件夹或工作目录。

<a id="what-a-generated-instructions-file-contains"></a>
#### 生成的指令文件包含什么

生成的指令文件包含它自己的解释。因此，你可以不看本手册就为接收的文件写路由。文件以快速上手开头。快速上手给出：

- 步骤；
- 带本文件路径的命令行；
- “目标文件夹属于生成器”的警告，以及安全的项目布局。

然后文件有这些小节：

1. **Hosts**：语言文件夹和主机文件夹的树。
2. **Routes**：路由规则。
3. **What a host folder holds**：还有如何请求 demo 或项目文件。
4. **What a deployment does**：各个阶段和备份。
5. **Your code inside generated files**：注入点和生成的块。
6. **Formatting the code**：AdHocAgent 按自己的设置格式化接收的代码（[格式化生成的代码](#formatting-the-generated-code)）。
7. **Steps of your own**：如何编写处理步骤和钩子。

步骤或钩子只有作为文件顶层的块才会运行。位于另一个块内部的块是文本（[部署前的处理步骤](#processing-steps-before-deployment)）。AdHocAgent 在文件的任何位置都会读取树行。因此，文件中的示例使用 AdHocAgent 不读取的形式。你自己的备注也使用同样的形式：

| ✗ 会运行，或 AdHocAgent 把它读作树行           | ✓ 仍是示例                                          |
|:---------------------------------------------|:----------------------------------------------------|
| 一个 ` ```shell InCS/**/*.cs ` 块              | 同一个块放进四个反引号的 ` ````text ` 块里            |
| 作为示例的 `- 📁[Server](/{dir}/InCS/Server)`   | 去掉开头 `- ` 的同一行                               |

<a id="the-tree-of-received-files"></a>
#### 接收文件的树

树是一个 Markdown 列表，列出接收文件夹的语言文件夹和其中的主机文件夹。你在这些行上写路由。下面是接收文件夹 `{output}\MyProtocol` 的树，带有路由：

```markdown
- 📁[InCS](/{output}/MyProtocol/InCS)
	- 📁[Server](/{output}/MyProtocol/InCS/Server) [](/{projects}/server/protocol/)
- 📁[InJAVA](/{output}/MyProtocol/InJAVA)
	- 📁[Device](/{output}/MyProtocol/InJAVA/Device) ⛔ not used yet
- 📁[InTS](/{output}/MyProtocol/InTS)
	- 📁[Browser](/{output}/MyProtocol/InTS/Browser) [](/{projects}/web/src/protocol/)
```

AdHocAgent 如何读写这些行：

- **一行**是 `- <icon>[<name>](<path>)`。链接是文件夹或文件在接收文件夹中的路径。含空格的路径写在尖括号里：`(</{drive}:/My Out/MyProtocol/InCS>)`。
- **列表**从这种形式的第一行开始，它可以在文件的任何位置。列表是一组连续的行，列表的两行之间只能有空行。位于其他文本下方的同样形式的行（例如在你的笔记中）是你的文本，AdHocAgent 不读取它。
- **图标**来自扩展名：`📁` 文件夹、`＃` `.cs`、`☕` `.java`、`🌀` `.ts`、`📜` `.js`、`🌐` `.html`、`🎨` `.css`、`{}` `.json`、`🧩` `.cpp`、`🧾` `.h`、`⚙️` `.rs`、`🐹` `.go`、`🟪` `.kt`、`🐦` `.swift`、`🔧` `.c`、`🎯` `.dart`、`🐍` `.py`、`📄` 所有其他文件。带不同图标的行不是树的行。带图标但其后没有链接的行，例如 `- 📄 a note`，也不是树的行。
- **一行的身份**是其链接中从语言文件夹开始的部分：上面的 `InCS/Server`。它前面的文件夹可以变化。因此，接收文件夹和指令文件可以一起移动。缩进只是给读者看的。哪一行在哪一行里面，由路径决定，而不是由列表的嵌套决定。语言文件夹是链接中第一个具有以下名字之一的文件夹：`InCPP`、`InRS`、`InCS`、`InJAVA`、`InGO`、`InTS`、`InSwift`、`InC`、`InDart` 或 `InPy`。因此，它上面的文件夹不能有这样的名字：

  ```text
  ✗ {drive}:\InCS\Generated\MyProtocol\InCS\Server   输出文件夹位于名为 InCS 的文件夹内
  ✗ {output}\InTS\InTS\Browser             描述文件是 InTS.cs，因此接收文件夹是 InTS
  ✓ {output}\MyProtocol\InCS\Server
  ```

  有这样的名字时，AdHocAgent 从错误的文件夹读取每一行。这样，没有一行与接收的文件匹配，每次运行都把这些行报告为 NEW 和 REMOVED。
- **备注**是一行的链接与其路由之间的全部文本：上面的 `not used yet`。AdHocAgent 重建列表时保留备注。备注不能含 `[`。行在 `[` 处结束。AdHocAgent 不读取其后的文本（包括路由），AdHocAgent 重建列表时这段文本会丢失。

  ```text
  ✗ - 📁[Server](/{output}/MyProtocol/InCS/Server) server [v2] [](/{projects}/server/protocol/)   路由丢失
  ✓ - 📁[Server](/{output}/MyProtocol/InCS/Server) server, v2 [](/{projects}/server/protocol/)
  ```

- **备注随其行结束。路由可以写到接下来的行上。** 如果 `[` 是那一行的第一段文本，AdHocAgent 会读取下一行上的路由，或空行之后的路由。如果下一行以其他文本开头，这一行就结束。AdHocAgent 不读取该文本之后的路由。因此，紧接在树下方、位于行首的链接，AdHocAgent 会读作最后一行的路由。钩子就是这种链接的一个例子。在树和这样的链接之间放上其他文本。

  ```text
  ✗ - 📁[Server](/{output}/MyProtocol/InCS/Server) the code of
      the server [](/{projects}/server/protocol/)                    路由跟在文本之后：不被读取
  ✓ - 📁[Server](/{output}/MyProtocol/InCS/Server) the code of the server
      [](/{projects}/server/protocol/)                               路由在行首：被读取
  ```
- **AdHocAgent 把列表作为一个整体重写。** 如果你在列表的两行之间写文本，列表就在这段文本处结束。AdHocAgent 不读取这段文本下方的行，因此它们的路由和 `⛔` 没有效果。把你的文本写成某行的备注，或写在列表之外。

有时接收的文件与列表不再匹配。例如，新增或移除了主机，或者有些行所指的东西没有到达。这时 AdHocAgent 按接收的文件重建列表：

- 仍与接收文件夹或文件匹配的每一行，保留其路由、`⛔` 和备注。
- 列表周围的全部文本原样保留：解释、处理步骤和你的文字。
- 重建之前，AdHocAgent 把文件的先前版本复制到它旁边，名为 `<stem>.<n>.md`（`MyProtocol.1.md`、`MyProtocol.2.md`、……）。
- 如果 AdHocAgent 在文件中找不到列表，它把新列表放在顶部。文件的全部文本留在列表下面。

<a id="what-a-host-folder-holds"></a>
#### 主机文件夹里有什么

主机文件夹装两类东西，AdHocAgent 以不同方式部署它们：

| 主机文件夹内                                                                                                                | 它是什么                                                               | 部署                           |
|:----------------------------------------------------------------------------------------------------------------------------|:-----------------------------------------------------------------------|:-------------------------------|
| `gen`                                                                                                                       | 生成的协议代码；其 `__` 文件夹放内部辅助代码                            | **总是**，随主机文件夹，原位     |
| `lib`                                                                                                                       | 主机所用的那部分 AdHoc 运行时库，含其 `LICENSE.md` 和 `NOTICE`           | **总是**，随主机文件夹，原位     |
| `.md` 文件，如 `LICENSE-GRANT.md`                                                                                            | 代码的使用条款                                                         | **总是**，随主机文件夹，原位     |
| `demo`：一个文件夹（Java）或一个文件（`demo.cs`、`demo.ts`、`demo.py`、`demo.dart`、`demo.rs`、`main.go`、`demo.cpp`、`demo.c`、`app/demo.swift`） | 主机的骨架：你要提供的每个方法，带注入点                                | 仅当列表有它的行               |
| 项目文件：`Project.csproj`、`package.json`、`tsconfig.json`、`bundle.mjs`，Java 主机文件夹里还有 `sources`，一份源文件列表 | 把主机文件夹构建为独立项目的文件 | 仅当列表有它们的行。`package.json` 带来 `bundle.mjs` |

精确的规则：AdHocAgent 总是把主机文件夹中除 `demo` 外的每个子文件夹随主机文件夹一起部署。`demo` 文件夹和直接在主机文件夹中的每个文件（`.md` 文件除外）是可选的。

**你的项目所依赖的代码是固定的。** `gen`、`lib` 和许可证在列表中没有行。你在列表中写的任何内容都不能移除或移动它们的一部分。AdHocAgent 不保留为 `gen`、`lib` 或其中某一项写的行。它把该行从列表中删除。如果该行带有路由、`⛔` 或备注，AdHocAgent 把它报告为 REMOVED。

**代码不需要的项是可选的。** 要部署 demo 或项目文件，把它的行加在其主机行之下。写法与其他行相同：

```markdown
  - 📁[Server](/{output}/MyProtocol/InCS/Server) [](/{projects}/server/protocol/)
	- ＃[demo.cs](/{output}/MyProtocol/InCS/Server/demo.cs)
	- 📄[Project.csproj](/{output}/MyProtocol/InCS/Server/Project.csproj) [](/{scratch}/server-skeleton/)
```

- 如果该行链接之后什么都没有，该项去往其主机去的地方，原位安放。例如，上面的 `demo.cs` 进入 `{projects}\server\protocol`。
- 如果该行有自己的路由，该项**也**去那里。其主机上的路由仍然生效，因为路由是累加的（[路由继承与过滤器](#route-inheritance-and-filters)）。例如，上面的 `Project.csproj` 进入 `{scratch}\server-skeleton` 和 `{projects}\server\protocol`。
- 如果你删掉该行，AdHocAgent 不部署该项。每次部署的报告都列出它没有部署的可选项：`⛔ optional: deployed when the list has its line`。
- demo 或项目文件行上单独一个 `⛔`，效果与没有这一行相同，AdHocAgent 会移除该行。如果 `⛔` 旁边有备注，该行保留，作为你对原因的记录。
- 你也可以用同样的方式为 `demo` 文件夹中的文件写一行。只要该行带有路由、`⛔` 或备注，它就留在列表里。

早期的 AdHocAgent 在指令文件中列出每个文件，并部署所有不带 `⛔` 的项。下一次部署时，AdHocAgent 把这样的文件改成新形式。部署结果不变：

- 行上没有 `⛔` 的 demo 或项目文件保留其行，去往原来的地方。
- 这样的行上如果只有一个 `⛔`，AdHocAgent 移除该行。
- 带备注的 `⛔` 保留。
- 更深层文件的行如果什么都不带，AdHocAgent 移除它，不询问。

<a id="routes-where-received-files-go"></a>
### 路由：接收到的文件去哪里

**路由**是一行末尾、位于该行链接之后的一个 Markdown 链接：`[<filter>](<destination>)`。

- **filter** 是可选的掩码，作用于文件在该行文件夹中的路径。如果它为空，该路由适用于所有文件。
- **destination** 是你文件系统上的一个路径。

```markdown
  - 📁[Server](/{output}/MyProtocol/InCS/Server) the code of the host [](/{projects}/server/protocol/)
```

<a id="destination-paths-and-the-trailing-separator"></a>
#### 目标路径与结尾分隔符

- Windows 路径写作 `/{drive}:/{dir}/`（Markdown 需要开头的 `/`）或 `{drive}:\{dir}\`。
- 含空格的路径放在尖括号里：`</{drive}:/My Projects/{dir}/>`。
- 目标写成绝对路径。AdHocAgent 把相对路径相对于工作目录解析。
- 目标不能包含 `)`，因为 `)` 会结束链接。例如，像 `{drive}:\Program Files (x86)\...` 这样的文件夹不能作为目标。

目标末尾的 `/` 或 `\` 只在文件的行上有影响：

| 行              | 目标                                          | 文件落到哪里                                                                                                                          |
|:----------------|:---------------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------|
| 文件夹 `Server` | `/{projects}/server/protocol/`              | `gen\X.cs` → `{projects}\server\protocol\gen\X.cs`。该文件夹的**内容**进入目标。AdHocAgent 不创建文件夹 `Server` 本身                |
| 文件夹 `Server` | `/{projects}/server/protocol`               | 相同。在文件夹行上，目标始终是接收内容的那个文件夹。因此，目标也可以给这个文件夹起一个新名字                                           |
| 文件 `demo.cs`  | `/{projects}/server/demo/`                  | 进入该文件夹：`{projects}\server\demo\demo.cs`                                                                                       |
| 文件 `demo.cs`  | `/{projects}/server/demo/ServerSkeleton.cs` | 恰好是该路径。AdHocAgent 以这个名字复制文件                                                                                          |

文件行上的路由会追加到该文件从其文件夹继承的路由上。因此，上面两行文件行也会把 `demo.cs` 部署到其主机路由的目标。

<a id="route-inheritance-and-filters"></a>
#### 路由继承与过滤器

文件夹中的所有项都继承该文件夹上的路由。每个文件保持其相对于带路由的文件夹的路径。因此，带一条路由的主机文件夹会部署它的整个 `gen` 和 `lib` 树。文件夹中某行上的路由会追加到继承来的路由上，不会替换它们。一行上的所有路由都生效。因此，一个文件可以去多个地方。

过滤器把文件夹的路由限制在路径与过滤器匹配的文件上：

- AdHocAgent 用过滤器去匹配**文件在该行文件夹中的路径**，文件夹之间用 `/`。对于 `Browser` 这一行，`{output}\MyProtocol\InTS\Browser\gen\Pack.ts` 的路径是 `gen/Pack.ts`。
- 过滤器是掩码。`*` 和 `?` 匹配一个名字中的字符，`**/` 匹配任意文件夹，`{a,b}` 匹配其中一个备选项。掩码不区分大小写。
- 以 `re:` 开头的过滤器是针对同一路径的正则表达式，例如 `[re:Impl\.java$](/{drive}:/{dir}/)`。正则表达式区分大小写。
- 在文件的行上，过滤器没有效果，AdHocAgent 会显示一条警告。
- 如果过滤器不与任何文件匹配，AdHocAgent 显示一条警告：没有文件进入该路由的目标。
- 过滤器不能包含 `]`，因为 `]` 会结束过滤器。因此，备选项在掩码中用 `{a,b}` 来写，在正则表达式中用 `( | )` 来写，而不是用字符类：

```markdown
  - 📁[Browser](/{output}/MyProtocol/InTS/Browser) ✅ all to src, images also to assets
    [**/*.{jpg,png,gif}](/{projects}/web/assets/images/) [](/{projects}/web/src/protocol/)
	- 🌀[demo.ts](/{output}/MyProtocol/InTS/Browser/demo.ts)
```

`Browser` 的每个文件都进入 `src/protocol`，并保持其相对路径。图片与两条路由都匹配，进入两个地方。`demo.ts` 行什么都不带。因此，AdHocAgent 把该文件随其主机部署：`{projects}\web\src\protocol\demo.ts`。

掩码必须与该行文件夹中的完整路径匹配。因此，要查找任意深度的文件，让掩码以 `**/` 开头：

| 过滤器               | 匹配                                                                        |
|:---------------------|:----------------------------------------------------------------------------|
| ✗ `*.ts`             | 只匹配直接位于该行文件夹中的 `.ts` 文件，不匹配 `gen` 的文件                 |
| ✓ `**/*.ts`          | 任意深度的每个 `.ts` 文件                                                   |
| ✓ `gen/**`           | 该行的 `gen` 文件夹下的每个文件                                             |
| ✓ `**/*.{js,ts}`     | 每个 `.js` 和 `.ts` 文件                                                    |
| ✗ `**/*.[jt]s`       | AdHocAgent 误读路由：`]` 结束了过滤器                                       |
| ✓ `re:\.(js\|ts)$`   | 每个 `.js` 和 `.ts` 文件                                                    |
| ✗ `re:\.TS$`         | 不匹配 `demo.ts`：正则表达式区分大小写                                      |

过滤器的每个字符都算数，空格也一样。例如，`**/*. {jpg,png}` 查找点号之后的空格，匹配不到任何图片。

<a id="skipping-files-and-folders"></a>
#### 跳过文件与文件夹

行上的 `⛔`，或一条空路由 `[]()`，把该项排除在部署之外。对于文件夹，这适用于其中的所有项，包括它们自己的路由和继承来的路由：

```markdown
  - 📁[Browser](/{output}/MyProtocol/InTS/Browser) [](/{projects}/web/src/protocol/)
	- 🌀[demo.ts](/{output}/MyProtocol/InTS/Browser/demo.ts) ⛔ we wrote our own entry point
- 📁[InJAVA](/{output}/MyProtocol/InJAVA) [](/{projects}/all-java/)
	- 📁[Device](/{output}/MyProtocol/InJAVA/Device) ⛔
```

没有 `⛔` 时，`InJAVA` 上的路由把每个 Java 主机部署到 `{projects}\all-java\<host>`。`Device` 上的 `⛔` 把该主机排除在外。因此，生成的文件的快速上手要求你在每个不使用的主机上写 `⛔`。

<a id="a-destination-folder-belongs-to-the-generator"></a>
#### 目标文件夹属于生成器

> [!CAUTION]
> **不要路由到存有你的文件的文件夹。部署写入的每个文件夹都是生成器的领地。** 其中之前的某次部署写入过、而本次部署不写入的文件是**孤立文件**。AdHocAgent 为孤立文件做一份备份，然后**删除**它。这适用于每个目标文件所在的文件夹，以及它下面的每个文件夹。唯一的例外是名字以点开头的文件夹（`.git`、`.idea`、`.vs`）：AdHocAgent 从不查看其中的内容。删除之后变空的文件夹，AdHocAgent 会移除。
>
> AdHocAgent 把各次部署写入的文件列表保存在指令文件旁边的 `<received folder name>.deployed.txt` 中。不在这个列表中的文件留在原处，每次部署都会显示一条关于它的警告。**但没有这个列表时，例如第一次部署时，部署不写入的每个文件都是孤立文件。**
>
> 因此，目标必须是只存放生成的代码的文件夹。绝不要使用项目根目录、`src` 或存有你的文件的文件夹。这也适用于单个被路由文件所在的文件夹：如果你把 `demo.cs` 路由进你的 `src` 文件夹，整个 `src` 都会变成生成器的领地。在“Deploy now?”提问之前，AdHocAgent 把孤立文件列在 ORPHANED 之下。回答之前先读那份列表。

在安全的布局中，你的代码旁边有一个单独的 `protocol` 文件夹：

```text
MyProject/
├─ MyProject.csproj   yours, outside the territory
├─ src/               your code
└─ protocol/          route the host folder here: generated content only
   ├─ gen/            rewritten by every deployment; stale files in it are pruned
   └─ lib/            the runtime library
```

把主机文件夹路由到 `.../MyProject/protocol/`，而不是 `.../MyProject/` 或 `.../MyProject/src/`。把 `protocol/gen`、`protocol/lib` 和 `src` 加入你构建的源文件夹。AdHocAgent 自己的仓库就使用这个布局。它生成的代码在 `protocol/gen` 和 `protocol/lib` 中，它的项目文件在根目录。

路由主机文件夹本身，而不是它的 `gen`。主机文件夹装有 `gen` 和 `lib`。因此，指向 `.../protocol/gen/` 的路由会写出 `.../protocol/gen/gen/` 和 `.../protocol/gen/lib/`。

<a id="processing-steps-before-deployment"></a>
### 部署前的处理步骤

**处理步骤**对部署要写入的文件的临时副本运行你的一个工具或你的一段代码。它在格式化之后、AdHocAgent 把文件复制到目标之前运行。格式化本身不是步骤：AdHocAgent 运行它设置中的格式化工具（[格式化生成的代码](#formatting-the-generated-code)）。

一个步骤就是**一个围栏代码块**。它的第一行写明运行什么以及作用于哪些文件：

````markdown
```shell InTS/**/*.ts
prettier --check FILES
```

```csharp InCS/**/*.cs
text.Replace("\t", "    ")
```
````

| 围栏之后         | 运行什么                                                                    |
|:-----------------|:----------------------------------------------------------------------------|
| `shell`          | 把块当作系统 shell 的脚本：Windows 上是 cmd，其他系统上是 sh                   |
| `cmd`、`sh`、`bash`、`pwsh`、`powershell` | 把块当作该 shell 的脚本                                 |
| `csharp`         | 把块当作 C#（[C# 处理步骤](#c-processing-steps)）                             |
| `shell-off`、`csharp-off`…… | 不运行：该步骤被关闭                                               |

第二个词是步骤所处理文件的**掩码**：

| 掩码                        | 选中                                                                                  |
|:----------------------------|:--------------------------------------------------------------------------------------|
| `InCS/**/*.cs`              | 接收文件夹中的路径，文件夹之间用 `/`。`**` 是任意层文件夹。`*` 和 `?` 是一个名字之内的通配符。大小写没有影响 |
| `**/*.{java,cs}`            | `{a,b}`：两者之一                                                                      |
| `InTS/Browser/gen/*`        | 一个文件夹中的文件                                                                      |
| `re:\.(java\|cs)$`          | `re:` 加一个正则表达式，匹配接收文件的完整路径。它区分大小写                              |

- 步骤必须有掩码。没有掩码的 ` ```csharp ` 块是示例，不会运行。
- AdHocAgent 把指令文件当作 Markdown 读取。位于**另一个块内部**的块是文本。把示例写在四个反引号的 ` ````text ` 块里。这样，其中的步骤不会运行。
- 步骤按文件中的顺序运行，shell 步骤与 C# 步骤混合。每个步骤作用于其掩码选中的文件。
- 步骤修改的是**临时副本**。AdHocAgent 部署修改后的文件。接收文件夹不会改变，因此它的每次部署都从同样的文件开始。
- 步骤只得到部署要写入的文本文件。AdHocAgent 从不把原生代码库、`.wasm` 文件或 `.md` 文件交给步骤。

<a id="shell-processing-steps"></a>
#### Shell 处理步骤

shell 块是一个脚本。它每行一条命令，你可以像在该 shell 中一样使用 `|`、`&&` 和 shell 的变量。脚本的工作目录是临时副本的文件夹。因此，`InCS/Server` 就是该主机的文件夹。

| 块中的内容    | 替换为                                                                 | 运行方式                    |
|:--------------|:-----------------------------------------------------------------------|:----------------------------|
| `FILES`       | 选中的文件，数量以一条命令行能容纳的为限。含空格的路径加引号             | 一次，然后对其余的文件再次运行 |
| `FILE_PATH`   | 一个选中的文件                                                          | 每个文件一次                 |
| 两者都没有    |                                                                        | 一次                         |
| `RECEIVED`    | 临时副本的文件夹                                                        |                              |

````markdown
```pwsh InTS/**/*.ts
npx eslint --fix FILES
Get-ChildItem RECEIVED -Recurse -Filter *.map | Remove-Item
```
````

- `sh` 或 `bash` 脚本在第一条失败的命令处停止（`set -e`）。`pwsh` 脚本也在那里停止。在 PowerShell 7.3 及更新版本中，`pwsh` 脚本还会在程序以错误码结束时停止。
- `cmd` 脚本像 cmd 一样，在失败后继续执行。它的退出码是最后一条命令的退出码。
- 如果脚本以退出码 0 结束，步骤成功。AdHocAgent 把脚本的错误输出作为警告显示。
- 其他退出码是失败。AdHocAgent 显示脚本及其输出，并询问“Go on with the deployment? Enter N to stop, anything else to go on:”。`N` 停止部署（代码 -1）。
- 如果 shell 没有安装，部署停止（代码 -1），并显示“Cannot start ...”。在 Windows 上，`bash` 需要 `PATH` 上有 Git Bash 或 WSL。`pwsh` 需要 PowerShell 7。
- `FILES` 让命令行保持在 cmd 的限制（8191 个字符）以内。如果文件很多，命令会运行不止一次。能用 `FILES` 时就用它，而不是 `FILE_PATH`。用 `FILES` 时，程序为许多文件只启动一次。用 `FILE_PATH` 时，程序为每个文件启动一次。

<a id="c-processing-steps"></a>
#### C# 处理步骤

` ```csharp ` 块装有 C# 代码。你可以从任何来源粘贴代码。AdHocAgent 把代码当作 **C# 脚本**运行。脚本可以使用这些名字：

| 名字       | 内容                                                                                       |
|:-----------|:-------------------------------------------------------------------------------------------|
| `text`     | 文件的文本。如果你给它赋值，AdHocAgent 写出文件，并保持其编码、字节顺序标记和换行方式          |
| `path`     | 文件在临时副本中的完整路径                                                                  |
| `relative` | 接收文件夹中的路径：`InCS/Server/gen/Pack.cs`                                                |
| `language` | 去掉 `In` 的语言文件夹名，小写：`cs`、`java`、`ts`、`rs`、`go`、`py`、`swift`、`dart`、`cpp`、`c` |
| `host`     | 主机文件夹：`Server`                                                                        |
| `received` | 临时副本的文件夹                                                                            |
| `files`    | 步骤选中的全部文件，每个都有 `path`、`relative`、`language`、`host` 和 `text`。如果你给某个文件的 `text` 赋值，AdHocAgent 写出该文件 |

代码的形式决定它如何运行：

| 你粘贴的                                        | 运行方式                                                       |
|:------------------------------------------------|:---------------------------------------------------------------|
| 一个表达式，`text.Replace("\t", "    ")`          | 每个文件一次。它的值就是新文本                                  |
| 语句，`if( host == "Server" ) text = ...`        | 每个文件一次。如果代码给 `text` 赋值，AdHocAgent 写出文件        |
| 用到 `files` 的代码                              | 一次，处理全部选中的文件                                        |
| 带 `static void Main(string[] args)` 的 `Program` 类 | 每个文件一次。AdHocAgent 调用 `Main`，`args[0]` 是文件路径。早先版本的 AdHocAgent 以这种形式编写 C# 步骤。AdHocAgent 忽略这种代码顶部带引号的行 |

````markdown
```csharp InCS/**/gen/*.cs
text = "// Generated: do not edit" + Environment.NewLine + text;
```

```csharp InTS/**/*.ts
File.WriteAllLines(Path.Combine(received, "InTS", "files.txt"), files.Select(f => f.relative));
```
````

- `System`、`System.IO`、`System.Linq`、`System.Text`、`System.Text.RegularExpressions`、`System.Collections.Generic` 和 `System.Threading.Tasks` 不需要 `using`。脚本引用了 .NET 的所有程序集。
- 对于你自己的库，写 `#r "lib/My.dll"`。路径相对于指令文件所在的文件夹，或者是完整路径。
- AdHocAgent 不下载包。`#r "nuget: …"` 行是错误，步骤无法编译。要使用 nuget.org 上的包，请把它下载一次，检查它，然后引用它的库：`#r "packages/Humanizer.dll"`。
- 把 `#r` 行放在块的最前面。
- 编译错误会在 AdHocAgent 改动任何东西之前停止部署（代码 1）。AdHocAgent 在指令文件中的位置上显示每个错误：`MyProtocol.md:214:17: CS1002 ; expected`。
- 异常会停止部署（代码 1）。AdHocAgent 显示步骤所处理的文件，以及指令文件中发生异常的行。
- AdHocAgent 对每个步骤只编译一次。之后的部署从 AdHocAgent 的缓存中取用它，直到它的代码改变。

<a id="the-default-steps-of-a-generated-instructions-file"></a>
#### 生成的指令文件的默认步骤

生成的指令文件没有步骤。AdHocAgent 自己完成格式化，包括 region 标记前的缩进。

<a id="instructions-of-an-earlier-adhocagent"></a>
#### 早先 AdHocAgent 的指令

早先的 AdHocAgent 把一个步骤写成两个块：带正则表达式的 ` ```regexp `，然后是 ` ```shell ` 或 ` ```csharp `。它把钩子写成链接 `[before deployment](command)`。当前的 AdHocAgent 第一次部署时，会把它们改成单块形式。它只做一次，并把先前的文件保存在旁边（`MyProtocol.1.md`）：

| 原来                                              | 改写为                                                                   |
|:--------------------------------------------------|:-------------------------------------------------------------------------|
| ` ```regexp ` + ` ```shell `                      | ` ```shell re:<表达式> `，命令写在一行，`/InCS/...` 写作 `InCS/...`        |
| ` ```regexp ` + ` ```csharp `                     | ` ```csharp re:<表达式> `，代码保持原样                                   |
| ` ```regexp-off ` + 一个块                        | ` ```shell-off re:... `、` ```csharp-off re:... `                         |
| `[before deployment](cmd)`、`[after deployment](cmd)` | 带有该命令的 ` ```before ` 和 ` ```after ` 块                           |
| 格式化步骤、region 标记步骤、格式化工具那一节       | 删除，因为 AdHocAgent 做这项工作（[格式化生成的代码](#formatting-the-generated-code)） |

<a id="lifecycle-hooks"></a>
### 生命周期钩子

**生命周期钩子**在每次部署中运行一次，在部署之前或之后。钩子是一个 ` ```before ` 或 ` ```after ` 块。它是系统 shell 的脚本，或是你在该词之后指定的 shell 的脚本：

````markdown
```before
dotnet format "InCS/Server"
```

```after pwsh
dotnet build "{project}/MyProject.csproj"
if( $LASTEXITCODE -eq 0 ) { dotnet test "{project}/Tests" }
```
````

- ` ```before ` 钩子在临时副本的文件夹中运行。` ```after ` 钩子在接收文件夹中运行。在钩子中，AdHocAgent 把 `RECEIVED` 替换为该文件夹。
- 钩子按原样运行一次。钩子中的 `FILES` 和 `FILE_PATH` 只是文本。
- AdHocAgent 处理钩子的失败，与处理 shell 步骤的失败相同。
- 位于另一个块内部的钩子不会运行。例如 ` ````text ` 块中的钩子。

钩子的运行时机：

| 钩子          | 运行时机                                                                                           |
|:--------------|:---------------------------------------------------------------------------------------------------|
| ` ```before ` | 在 AdHocAgent 更新列表之后，在格式化和处理步骤之前                                                    |
| ` ```after `  | 最后：在备份、删除孤立文件、复制到目标和报告之后。它能看到已部署的文件。因此，它是放置构建或测试运行的正确位置 |

<a id="one-deployment-run-step-by-step"></a>
### 一次部署运行，逐步说明

![一次部署运行的时间线。1：扫描接收文件夹。2：匹配列表各行，NEW 和 REMOVED。3：规划目标，收集孤立文件。4：如果有 NEW 行、REMOVED 行或孤立文件，AdHocAgent 显示它们并询问 Deploy now。回答 n 则刷新列表并以退出码 0 退出。5：刷新列表，把旧文件保留为带编号的副本。6：没有任何路由时，以退出码 1 退出。7：把要部署的文件复制到临时文件夹，并编译 C# 步骤。8：before 钩子在临时文件夹中运行。9：格式化器和处理步骤在临时副本上运行。10：把每个文件合并进临时文件，其间有孤立代码提示。11：如果要覆盖的文件不可写，以退出码 1 退出。12：创建备份文件夹，仅在有变化时。13：把文件写入目标位置，写入已部署文件的列表，并删除旧备份。14：显示报告。如果部分文件失败，以退出码 -1 退出。15：after 钩子在接收文件夹中运行，并能看到已部署的文件。到第 12 步之前目标保持不变。接收文件夹保持不变。](docs/img/dev-25-deploy-sequence.zh-CN.svg)

1. **扫描**接收文件夹。AdHocAgent 跳过其根目录中以点开头的名字。
2. **匹配**指令文件的每一行与接收到的文件夹或文件。AdHocAgent 使用链接中从语言文件夹开始的部分。
   - 一行可能指向已不存在的文件夹或文件。如果这一行带有路由、`⛔` 或备注，它是 REMOVED。
   - 如果这样的行什么都不带，AdHocAgent 移除它，不报告。
   - 没有对应行的接收主机文件夹是 NEW。
3. **规划**每个文件的目标，依据路由。收集**孤立文件**：目标文件夹中之前的某次部署写入过、而这次规划不会写入的文件。没有 `<received folder name>.deployed.txt` 时，规划不写入的每个文件都是孤立文件（[目标文件夹属于生成器](#a-destination-folder-belongs-to-the-generator)）。
4. **询问。** 如果有 NEW 行、REMOVED 行或孤立文件，AdHocAgent 在写入任何东西之前报告它们：
   - 每个 NEW 文件，附带继承的路由会把它写到的路径（或“no rule matches it - it will NOT be deployed anywhere”）；
   - 每个 REMOVED 行，附带它带有的项；
   - 每个 ORPHANED 文件；
   - UNCHANGED 行的数量；
   - 列表副本和备份将去往何处。

   如果列表至少有一条路由，AdHocAgent 询问“Deploy now? (y = deploy now / n = update the list and stop, deploy later)”。它读取一个按键；如果输入被重定向，则读取一行。回答 `n` 时，AdHocAgent 更新列表，不部署、不删除任何东西，并以代码 0 退出。
5. **更新**列表，如果它有变化。在此之前，AdHocAgent 把先前的文件复制为 `<stem>.<n>.md`。
6. **哪里都没有路由：** 运行退出（代码 1），并显示“No received folder has a destination in ... yet”。如果目标文件夹中有不是任何部署写入的文件，AdHocAgent 显示一条警告，列出这些文件。这些文件保留。
7. **复制。** AdHocAgent 把它要部署的文件复制到一个临时文件夹。如果没有钩子，也没有处理步骤，它只复制要格式化的文件。它也在这里编译 C# 步骤：编译错误会在任何东西改变之前停止运行。
8. **` ```before ` 钩子**在副本的文件夹中运行。
9. **格式化**：`AdHocAgent.toml` 中的格式化工具在副本上运行。每个格式化工具处理其语言的文件（[格式化生成的代码](#formatting-the-generated-code)）。然后**处理步骤**在副本上运行。
10. **合并。** AdHocAgent 在临时文件中准备每个规划好的文件。它逐字节复制库文件（`lib`、`__` 文件夹）和 `.md` 文件。它也逐字节复制非文本文件，例如图片。它把其余每个文件与其目标处的文件合并（[智能合并](#smart-merge)）。孤立代码提示出现在这一步。如果结果与目标处的文件相同，AdHocAgent 不写入该文件。文件保持原来的时间，因此构建不会再次编译它。
11. **检查。** 如果某个目标文件无法写入，运行退出（代码 1）。消息是“Nothing is deployed: … cannot be written”，并附这些文件的列表。例如，某个程序占用了该文件，或者该文件是只读的。
12. **备份。** AdHocAgent 执行这些操作（[自动备份与恢复](#automated-backups-and-restoration)）：
    - 在指令文件旁边创建备份文件夹 `<received folder name>_<n>`。
    - 把 `.description` 文件夹复制进备份文件夹。
    - 把每个即将覆盖的目标文件复制进备份文件夹。
    - 把每个孤立文件复制进备份文件夹，并删除该孤立文件。
    - 写出恢复脚本。
    - 移除删除之后变空的文件夹。

    如果部署不覆盖任何文件、不删除任何文件，也没有带来新的描述，AdHocAgent 不创建备份文件夹。
13. **写入**临时文件到它们的目标。然后 AdHocAgent 写出 `<received folder name>.deployed.txt`，并删除超出 `keep_backups` 数量的备份文件夹。
14. **报告**结果（[部署报告](#the-deployment-report)）。如果有些文件无法写入，运行退出（代码 -1）。AdHocAgent 已写入其他文件，消息告诉你再次部署，或运行恢复脚本。
15. **` ```after ` 钩子**在接收文件夹中运行。它们能看到已部署的文件。AdHocAgent 记录“✔ The code is deployed”，并以代码 0 退出。

直到第 12 步，目标都保持不变。运行可能因以下原因在第 12 步之前停止：

- 提示处回答 `n`，
- 某个步骤失败，
- 孤立 region 被拒绝，
- 某个文件无法写入。

这时，运行不向目标写入任何东西。但在停止之前，AdHocAgent 可能已经更新了指令文件、处理了临时副本，并运行了 ` ```before ` 钩子。在所有情况下，接收文件夹都保持不变。输入被重定向时，AdHocAgent 不就孤立代码询问。运行在那里停止（代码 -1），AdHocAgent 不移除你的任何东西。

<a id="the-deployment-report"></a>
#### 部署报告

第 14 步以总数开头：

```text
Deployed 52 file(s): 2 new, 3 changed, 47 as they were
```

然后，报告为每个得到新文件或已更改文件的目标文件夹显示一行。在文件夹那一行下面，它为每个已更改或含有你的代码的文件显示一行。所有文件都保持原样的文件夹没有对应的行。

```text
  📁{projects}/server/protocol/gen: 2 new, 1 changed, 30 as they were
      ＃Chat.cs changed; ✎ your code in 2 region(s)
```

| 文件那一行上的内容                                                         | 含义                                                                     |
|:---------------------------------------------------------------------------|:-------------------------------------------------------------------------|
| `changed`                                                                  | 文件原本就在那里，部署写入了它的新版本                                   |
| `✎ your code in N region(s)`                                               | AdHocAgent 把你在 N 个注入点中的代码合并进了新文件                       |
| `, K edited block(s) kept`                                                 | 附加在上一个标记上：K 个生成的块保存有你的编辑，AdHocAgent 保留了它们    |
| `, the generator has changed M: //todo 🔴`                                 | 附加在上一个标记之后：其中 M 个块获得了更新说明                          |
| `⚠️ your code of N region(s) that are gone is removed: the backup keeps it` | 你同意了移除孤立代码                                                     |

最后，`Not deployed:` 一节列出列表排除在部署之外的每一项。对于文件夹，它只列出一次，不列出其中的项：

| 标记                                               | 含义                                                                     |
|:---------------------------------------------------|:-------------------------------------------------------------------------|
| `⛔`                                               | 该行带有 `⛔` 或 `[]()`                                                  |
| `⛔ optional: deployed when the list has its line` | 没有对应行的 demo 或项目文件                                             |
| `no route: not deployed`                           | 列表中没有路由到达的行                                                   |

<a id="smart-merge"></a>
### 智能合并

**智能合并**把你写在生成的文件里的代码从一次部署保留到下一次。AdHocAgent 不把生成的文件直接复制到其目标处的文件上。它以新版本为模板。然后，它逐个 region 把你写在旧版本里的代码搬进模板。生成的文件中有两样东西使这成为可能：

- 注入点，存放你的代码；
- 生成的块，在注入点中存放生成器的代码。

![一个注入点在部署前后的样子，分三列：接收到的版本、你之前的文件、你之后的文件。你没有改动的生成的块被生成器的新版本替换。你编辑过的块保留，其标记中带铅笔记号，并有一条存放生成器新版本的 todo 说明。你删除的块在你最后一个块之后回来。生成器移除的、装有你的代码的块以注释形式留在 todo 说明之下。块之间你自己的行不变。下方，一个 id 已不在接收文件中的 region 引起孤立代码提示。](docs/img/dev-25-smart-merge.zh-CN.svg)

<a id="injection-points"></a>
### 注入点

**注入点**是生成的文件中内容属于你的一段 region。其结束行上的唯一 id（**UID**）标识每个注入点。

- 在 C# 中，region 以 `#region>` 开始，以 `#endregion>` 结束。
- 在 Java 和 TypeScript 中，region 以 `//#region >` 开始，以 `//#endregion >` 结束。
- `>` 周围的空格没有影响。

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
        // 你的代码写在这里，两行 region 之间；它在每次部署后都保留
//#endregion > ÿÿÿ.Actor.OnNewState
        this.state = state;
        this.epoch++;
    }
```

把你的代码写在两行 region **之间**。如果你把代码写在生成的文件中的其他位置，下一次部署会用生成器的版本替换它。例如，上面 `this.epoch++;` 之后的代码，以及 region 之外的代码。这时，你先前的文件只留在备份文件夹中。

- **UID** 是 `#endregion>` 之后的文本。`#region>` 之后的名字只是给你看的，AdHocAgent 忽略它。UID 来自实体在编号表中的编号和 region 的种类（`Actor`、`Actor.OnNewState` ……）。它不来自名字（[编号表](#numbers-tables)）：

  | 你在描述中改动的                        | 你在 region 中的代码                                                           |
  |:---------------------------------------|:-------------------------------------------------------------------------------|
  | 重命名一个 pack、主机或连接              | 原地不动：UID 不变                                                             |
  | 改变实体的编号                          | 它的 region 得到新的 UID，旧的 region 成为孤立代码（[孤立代码保护](#orphaned-code-protection)） |
- **形式**：AdHocAgent 要寻找的形式来自目标文件的扩展名：`.java` 和 `.ts` 文件中是 `//#region`，其余所有文件中是 `#region`。不带 `>` 的 `#region Name` 是普通 region，不是注入点。demo 中的分组 region 就是一个例子。
- **合并**：你的文件中某个 region 的内容进入新文件中 UID 相同的 region。你的文件中为空的 region 不带入任何东西。你的文件中没有的 region 只来自生成器。
- **位置**：在 `gen` 和 demo 的文件中。注入点在这些代码中：
  - 每个 pack 的代码（`<Pack> Code`、它的接收和序列化事件）；
  - 连接和 Actor 的代码（[Actor 的种类与运行时的 Actor](#actor-kinds-and-the-actor-at-runtime) 列出了它们）；
  - 自定义变换阶段的代码（[变换链](#transform-chains)）。
- **不在库里。** AdHocAgent 按原样复制库文件、`__` 文件夹的文件、`.md` 文件和非文本文件，从不合并它们。运行时库有同样形状的 region（`lib/Network.cs` 中的 `#region> TCP code`）。但下一次部署会覆盖你写在那里的代码。你先前的文件只进入备份文件夹。

region 行的规则：

- **永远不要编辑、移动或复制 `#endregion>` 行或它的 UID。** 对合并来说，UID 不再匹配的 region 是被移除的 region。其中你的代码要经过孤立检查（[孤立代码保护](#orphaned-code-protection)）。
- **不要在一个文件中保留两个 UID 相同的 region。你会丢失代码，而且得不到任何消息。** AdHocAgent 只搬移其中最后一个的内容。复制 region 会引起这个问题。
- **AdHocAgent 只按 UID 找到 region。** 新实体可能得到已删除实体的编号，而它的 region 可能在同一个文件中。这时，你为旧实体写的代码会出现在新实体的 region 里。

```csharp
// ✗ 手工编辑了 UID：合并再也找不到这个 region，你的代码进入孤立检查
#endregion> Āÿÿ.Actor (pool size raised)

// ✗ 为复用代码而复制了 region：两个 UID 都是 Āÿÿ.Actor 的 region，只有最后一个的内容保留
#region> Actor
    ...
#endregion> Āÿÿ.Actor
#region> Actor
    ...
#endregion> Āÿÿ.Actor

// ✓ region 行保持生成器写出的样子；你的备注和代码写在里面
#region> Actor
    // 为峰值负载提高了池大小
    ...
#endregion> Āÿÿ.Actor
```

<a id="generated-blocks-inside-injection-points"></a>
#### 注入点内部的生成的块

在注入点中，`//🌭<` 行与 `//🌭/>` 行之间的代码是一个**生成的块**。生成器为你写这段代码，放在属于你的地方。例如上面的 Actor 池，以及通知你的处理器收到了 pack 的那个调用。

- 在接收到的文件中，开始标记只有 `//🌭<`。
- 当 AdHocAgent 把文件写入你的项目时，它在 `<` 之后加上四个字符。这四个字符是该块的生成器版本的**指纹**。空白不改变指纹。
- 当块中保存有你的编辑时，指纹后面跟一个 `✎`。
- `//` 之后的符号（`🌭`）在其 region 中标识这个块。

```text
接收到的：          //🌭<
在你的项目中：      //🌭<ƍǷŞŘ       生成器的代码，未被改动
你编辑之后：        //🌭<ƍǷŞŘ✎      由下一次部署写出：块中保存有你的编辑
```

在下一次部署时，指纹显示你的编辑与生成器的代码之间的差别：

| 你对一个块做什么                        | 下一次部署做什么                                                                                  |
|:------------------------------------------|:---------------------------------------------------------------------------------------------------|
| 不改动它                         | 用生成器的当前版本替换它                                                   |
| 重新排版（缩进、换行）    | 相同：空白不算编辑                                                                |
| 编辑它：改动它，或把它改成注释       | 按你留下的样子保留，标记中带 `✎`。如果生成器的版本有变化，附一条更新说明 |
| 在它之前、之后或周围写代码 | 不改动你的代码                                                                          |
| 删除它                                 | 把生成器的版本放回来，放在你保留的最后一个块之后                                 |
| 改变各块的顺序                        | 保持你的顺序。生成器的新块放在你最后一个块之后                          |

不要改动标记。指纹和 `✎` 告诉下一次部署哪些代码是你的。早先的 AdHocAgent 写出的块，标记中没有指纹。这样的块只有在被停用时才是你的：被改成注释，或标记前加 `//`。否则，生成器的版本会替换它。

<a id="update-notes-of-smart-merge"></a>
#### 智能合并的更新说明

如果生成器改动了保存有你的编辑的块，部署保留你的版本。它把生成器的新版本放在你的版本下面，以 `//todo 🔴` 行的形式。块的标记得到新的指纹。因此，AdHocAgent 只写一次这条说明：

```csharp
#region> Actor
    // 按我们的峰值负载设定的大小
    //🌭<ŀƼǅŭ✎
    public static global::org.unirail.collections.Pool<Actor0> pool = new(64, () => new Actor0());
    //🌭/>
//todo 🔴 The generator has changed this block. Its version now:
//todo 🔴     public static global::org.unirail.collections.Pool<Actor0> pool = new(8, () => new Actor0());
#endregion> Āÿÿ.Actor
```

（`<` 之后的四个字符是指纹的一个例子。在你的文件中，它们是 AdHocAgent 算出的值。）

1. 读说明。
2. 按需要修改你的代码。
3. 删掉说明。

如果你不删掉说明，下一次部署会移除它。

如果生成器移除了保存有你的编辑的块，你的代码以注释的形式留在原地，位于一条说明之下：

```csharp
//todo 🔴 The generator has dropped this block. What it held here:
    // public static global::org.unirail.collections.Pool<Actor0> pool = new(64, () => new Actor0());
```

被移除的块如果没有你的编辑，就不带说明地消失。对每个含有你的代码的文件，报告说明 AdHocAgent 保留了多少个编辑过的块，其中多少个获得了说明：`✎ your code in 1 region(s), 1 edited block(s) kept, the generator has changed 1: //todo 🔴`。

<a id="orphaned-code-protection"></a>
#### 孤立代码保护

注入点可能从生成的代码中消失。可能的原因：

- 注入点所属的 Actor、pack 或状态被移除。
- 某个实体得到了不同的编号。
- 有人编辑了它的 UID。

对你的文件中每个不在新文件中的 region，AdHocAgent 移除你没有编辑过的生成的块。然后它检查剩下的内容：

- **什么都没有**：该 region 原本是空的，或只装有生成器的代码。AdHocAgent 移除该 region，不告诉你。
- **你的代码**，包括编辑过的块：部署暂停。AdHocAgent 显示每个孤立 region 及其 UID。它告诉你它会为旧文件做一份备份，并询问“Remove it and go on? (y/N)”。
  - `Y` 不带那段代码合并文件。报告为该文件显示 `⚠️ your code of N region(s) that are gone is removed: the backup keeps it`。你先前的文件在备份文件夹中。
  - 其他所有按键以“The deployment is stopped: nothing is changed.”（代码 -1）停止整个部署。此时，AdHocAgent 没有写入目标，没有做备份，也没有删除文件。

AdHocAgent 把回答作为一次按键读取。输入被重定向时，AdHocAgent 不询问。部署立即停止，什么也不写入（[重定向输入时 AdHocAgent 的提示](#prompts-of-adhocagent-with-redirected-input)）。在你同意之前，把想保留的代码复制到它的新 region 里。对于编号改变的主机，使用它新编号的 region。

例如，你在描述中用新 pack `Heartbeat` 替换了 pack `Ping`。`Ping` 的 region 里有你的处理器代码。下一次部署显示那个 region，并询问“Remove it and go on? (y/N)”：

- 如果你不需要那段代码，按 `Y`。
- 如果你需要在 `Heartbeat` 中使用那段代码，按 `Y`。然后打开最新备份文件夹中该文件的副本（[自动备份与恢复](#automated-backups-and-restoration)）。把代码粘贴到已部署文件中 `Heartbeat` 的 region 里。
- 如果你拿不准，按 `N`。AdHocAgent 什么都不改变。想好之后，再部署一次。

<a id="automated-backups-and-restoration"></a>
### 自动备份与恢复

部署在覆盖或删除文件之前做备份。当部署带来最新备份文件夹中没有的描述时，它也做备份，例如第一次部署时。什么都不改变的部署不做备份。**备份文件夹**是 `<received folder name>_<n>`，位于指令文件旁边。它的编号比那里已有的最大编号大一：`MyProtocol_1`、`MyProtocol_2` ……。它装有：

| 备份文件夹中                       | 它是什么                                                                                                                                                                                                         |
|:-------------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `.description/`                            | 生成已部署代码所用的描述：描述文件以及随它编译的每个文件，与 AdHocAgent 上传时相同。[协议的演进](#evolving-a-protocol) 把你的描述与它比较。恢复脚本从不把它写回 |
| 被覆盖的文件                      | 本次部署替换的每个目标文件，按去掉盘符的路径存放。例如，AdHocAgent 把 `{projects}\server\protocol\gen\X.cs` 存为 `Projects\server\protocol\gen\X.cs`。如果两个文件得到同一个名字，扩展名前加 ` (1)`、` (2)` |
| 孤立文件                                | 每个孤立文件，在 AdHocAgent 删除它之前以同样方式保存                                                                                                                                                                                 |
| `restore.bat`、`restore.ps1`、`restore.sh` | 撤销本次部署的脚本                                                                                                                                                                                                         |

指令文件旁边还有指令文件的副本 `<stem>.<n>.md`。列表每重建一次，就有一份副本。

恢复脚本执行这些步骤：

1. 先切换到自己的文件夹。因此，你可以从任何文件夹启动它们。
2. 创建缺失的文件夹。
3. 把每个保存的文件复制回原位：被覆盖的文件和被删除的孤立文件。
4. 列出本次部署新增的文件，并询问 `Delete added files? [A]ll / [N]one / [S]elect per-file (default N)`。

只有当你回答 `A`，或用 `S` 选中每个文件时，项目才会回到部署之前的确切状态。

在创建了备份文件夹的部署之后，AdHocAgent 只保留该接收文件夹最新的 10 个备份文件夹，删除更旧的。要保留更多或更少，在 `AdHocAgent.toml` 中设置 `keep_backups`（[AdHocAgent.toml](#adhocagenttoml)）。值 `"0"` 保留全部。AdHocAgent 只删除部署创建的文件夹：其中有 `restore.ps1` 或 `.description` 的文件夹。影响报告在最新的备份文件夹中寻找之前的描述。

<a id="how-to-restore-a-deployment"></a>
#### 如何恢复一次部署

1. 打开最新的备份文件夹，例如 `MyProtocol_5`。
2. 运行适用于你系统的脚本：
	- Windows：双击 `restore.bat`，或用 PowerShell 运行 `restore.ps1`。
	- Linux、macOS、WSL：
	  
	  ```shell
	  chmod +x restore.sh
	  ./restore.sh
	  ```

3. 回答关于新增文件的问题。

<a id="pitfalls-of-deployment"></a>
### 部署的陷阱

每种情况都展示问题和正确的写法。示例使用本章的路径。接收文件夹是 `{output}\MyProtocol`，你的项目是 `{projects}\server`。

<a id="routes"></a>
#### 路由

**✗ 指向项目根目录或 `src` 的路由。** 如果本次部署不写入目标文件夹中的某个文件，AdHocAgent 可能为该文件做一份备份，然后**删除**它。

```markdown
- 📁[Server](/{output}/MyProtocol/InCS/Server) [](/{projects}/server/src/)
```

第一次部署时，还没有之前各次部署写入的文件列表。你的 `src\Program.cs` 和 `src\Settings.cs` 不是生成的。因此，AdHocAgent 把它们列在 ORPHANED 之下并删除它们。如果你把一个文件路由进存有你的文件的文件夹，也会这样：`＃[demo.cs](...) [](/{projects}/server/src/)` 让整个 `src` 变成生成器的领地。

**✓ 路由到只存放生成的代码的文件夹：**

```markdown
- 📁[Server](/{output}/MyProtocol/InCS/Server) [](/{projects}/server/protocol/)
```

只有 `protocol\gen` 和 `protocol\lib` 属于生成器。部署不改动 `src`。回答“Deploy now?”之前，先读 ORPHANED 列表。它列出 AdHocAgent 将删除的每个文件。

---

**✗ 指向 `gen` 的路由。** 主机文件夹装有 `gen` 和 `lib`，其内容进入目标：

```markdown
- 📁[Server](/{output}/MyProtocol/InCS/Server) [](/{projects}/server/protocol/gen/)
```

文件进入 `protocol\gen\gen\...` 和 `protocol\gen\lib\...`。**✓** 把主机文件夹路由到 `/{projects}/server/protocol/`。

---

**✗ demo 行上的路由，用来把 demo 移到别处。** 路由会累加。demo 行上的路由不会替换其主机的路由：

```markdown
- 📁[Server](/{output}/MyProtocol/InCS/Server) [](/{projects}/server/protocol/)
	- ＃[demo.cs](/{output}/MyProtocol/InCS/Server/demo.cs) [](/{scratch}/skeleton/)
```

`demo.cs` 进入 `{scratch}\skeleton`，**也**进入 `{projects}\server\protocol`。**✓** 预期会有两份副本。要让 demo 不进入 `protocol`，不要给它写行。AdHocAgent 不部署没有行的 demo。

---

**✗ 含 `)` 的目标。** `)` 会结束链接：

```markdown
- 📁[Server](/{output}/MyProtocol/InCS/Server) [](</{drive}:/Program Files (x86)/server/protocol/>)
```

AdHocAgent 把路由读成 `{drive}:/Program Files (x86`，其余文本丢失。**✓** 选一个没有 `)` 的文件夹。

<a id="the-list-of-received-files"></a>
#### 接收文件的列表

**✗ 备注里有 `[`。** 行在 `[` 处结束。因此，AdHocAgent 不读取其后的路由。AdHocAgent 重建列表时，会在那里截断该行：

```markdown
- 📁[Server](/{output}/MyProtocol/InCS/Server) the [prod] build [](/{projects}/server/protocol/)
```

**✓** `- 📁[Server](/{output}/MyProtocol/InCS/Server) the prod build [](/{projects}/server/protocol/)`

---

**✗ 你自己的文本写在列表的两行之间。** 列表在这段文本处结束。AdHocAgent 不读取它下方的行，因此 `Server` 上的 `⛔` 没有效果：

```markdown
- 📁[InCS](/{output}/MyProtocol/InCS)
  the Server is deployed by CI, do not route it here
	- 📁[Server](/{output}/MyProtocol/InCS/Server) ⛔
```

**✓** 把它写成某行的备注：`- 📁[Server](/{output}/MyProtocol/InCS/Server) ⛔ deployed by CI`。你也可以把它写在列表的上方或下方。

---

**✗ 语言文件夹之上出现语言文件夹的名字。** 语言文件夹是路径中第一个具有 `InCS`、`InJAVA`、`InTS` 或 `InPy` 这类名字的文件夹。输出文件夹 `{drive}:\InCS\` 把这样的名字放到了路径中太高的位置。描述文件 `InCS.cs` 也一样，因为它给接收文件夹命名：

```text
{drive}:\InCS\MyProtocol\InCS\Server      身份从第一个 InCS 读起：MyProtocol/InCS/Server
```

没有一行与接收的文件匹配，每次运行都把每一行报告为 NEW 和 REMOVED。**✓** 重命名该文件夹或描述文件：`{output}\MyProtocol\InCS\Server`。

<a id="steps-and-hooks"></a>
#### 步骤与钩子

**✗ 指令文件顶层的步骤示例。** 在顶层，第一行是步骤的块总会运行。它在文件中的位置和它上面的标题都没有影响。你的这条备注**会运行**：

````markdown
我们如何格式化 C#：

```shell InCS/**/*.cs
dotnet format whitespace --include FILES
```
````

**✓** 把示例放进四个反引号的 ` ````text ` 块。位于另一个块内部的块是文本。

---

**✗ 为每个文件运行一次程序的 shell 步骤。** `FILE_PATH` 为每个文件启动一次程序。一百个文件就启动一百次。**✓** `FILES` 在一次启动中，把一条命令行能容纳的文件全部交给程序。

---

**✗ 失败后继续执行的 `cmd` 脚本。** cmd 执行每一行，失败的行之后也一样。步骤只报告最后一行的结果。**✓** 在行尾加 `|| exit /b 1`。或者用 `pwsh` 或 `sh` 写这个步骤，它们会在第一次失败时停止。

---

**✗ shell 或工具未安装的步骤。** 它会停止部署（代码 -1）。例如：Windows 上没有 Git Bash 或 WSL 时的 `bash`，不在 `PATH` 上的程序。**✓** 安装该 shell 或工具，或用引号写出它的完整路径。`AdHocAgent.toml` 中未安装的格式化工具只引起一条警告。

---

**✗ 引用 NuGet 包的 C# 步骤。** AdHocAgent 不下载包，因此 `#r "nuget: Humanizer, 2.14.1"` 会停止部署。**✓** 把包下载一次，然后引用它的库：`#r "packages/Humanizer.dll"`。

---

**✗ 既自己写文件又给 `text` 赋值的 C# 步骤。** 你的代码写一次文件，然后 AdHocAgent 用 `text` 再写一次。**✓** 给 `text` 赋值，让 AdHocAgent 写文件。AdHocAgent 会保持编码和换行方式。

<a id="your-code-in-generated-files"></a>
#### 你在生成的文件中的代码

**✗ 复制的注入点。** 一个文件里有两个 UID 相同的 region 时，你会丢失代码，而且得不到任何消息。AdHocAgent 只把最后一个 region 的内容带到下一个版本。

```csharp
#region> Actor
    LoadSettings();
#endregion> Āÿÿ.Actor
...
#region> Actor                     // 为复用代码粘贴到这里
    LoadSettings();
    Warmup();
#endregion> Āÿÿ.Actor
```

下一次部署后，该 region 装着 `LoadSettings(); Warmup();`，第一份副本丢失。**✓** 永远不要复制 region 行。把共用的代码放进你自己的一个方法，并在每个 region 中调用这个方法。

---

**✗ 流水线中的孤立 region。** 装有你的代码的 region 可能消失，因为它的 Actor、pack 或状态被移除，或得到了新编号。这时 AdHocAgent 会询问人。输入被重定向时（CI 作业或脚本），AdHocAgent 不询问任何人。部署停止（代码 -1），什么也不写入。**✓** 以交互式运行做一次这个部署。把代码移到它的新 region，然后对“Remove it and go on?”回答 `y`。

---

**✗ 恢复时按默认作答。** 在 `Delete added files? [A]ll / [N]one / [S]elect per-file (default N)` 处，Enter 键保留本次部署新增的文件。因此，项目不会回到先前的状态。**✓** 回答 `A`，以得到确切的先前状态。

---

<a id="roles-and-rights"></a>
## 角色与权限

*模型：项目 → 主机 → 连接 → Actor → 状态 → 分支 → **pack**。角色族说明连接一侧上谁可以使用一个 pack、一个 Actor 或一个
RPC 方法。*

角色说明*谁*可以使用一个 pack、一个 Actor 或一个 RPC 方法。主机的代码只包含主机参与的部分。状态说明 pack 在*何时*可以发送
（[Actor、状态、分支](#actors-states-branches)）。但是，权限不同的人可以使用同一种主机，例如员工工作台或移动应用。
而且，他们的权限可以在连接打开期间变化。

**角色族**是带特性 `[Role]` 的枚举。枚举的成员就是角色。规则说明哪些角色可以使用一个 pack、一个 Actor 或一个 RPC 方法。
生成的代码在发送 pack 之前、在解析收到的 pack 之前检查这些规则。每次检查的代价是一次 AND 运算。

完整流程：

1. 在描述中声明角色。然后说明每个角色可以使用什么：写在角色上（`[Can<…>]`）或写在 pack 上（`[Role(…)]`）。
2. 在你的代码中，登录之后设置连接的角色。对角色族 `Staff`，这是字段 `roles_Staff`。
3. 此后，生成的代码不发送角色不允许的 pack（`send` 返回 false）。如果收到这样的 pack，生成的代码会重置连接。

描述中的规则是默认值。主机可以在其生成代码的注入点中覆盖每一条规则。它也可以改变拒绝时发生的事
（[在主机上覆盖规则](#overriding-a-rule-on-a-host)）。

<a id="declaring-a-family-of-roles"></a>
### 声明角色族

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

AdHocAgent 把成员的值表达式当作文本读取。表达式的 C# 值没有意义。AdHocAgent 按声明顺序给每个角色一个自己的位，
然后把这些位写进生成的枚举。

| 成员 | 含义 |
|:--|:--|
| `Viewer` | 一个角色，有自己的一位 |
| `Editor = Viewer` | 高于 `Viewer` 的角色：`Viewer` 能用的它都能用 |
| `Admin = Editor + Auditor` | 高于两者 |
| `Auditor = Viewer - Editor` | 高于 `Viewer`，并且永不与 `Editor` 同时授予 |
| `Writers = Editor \| Admin` | 角色的命名集合（其中任意一个）。它不占位。它的值是其角色的掩码 |

- 等级关系可传递。等级关系成环会使运行停止。
- 如果成员的表达式只用 `|` 连接角色，这个成员就是命名集合。`|` 与 `+` 或 `-` 一起使用会使运行停止。
- 一个角色只能高于本族的角色，也只能与本族的角色永不同时授予。
- 一个角色与它的某个下级或上级永不同时授予，会使运行停止。
- 命名集合没有自己的权限。因此，在命名集合上写 `[Can]` 会使运行停止。
- 一个族最多可以有 64 个角色。命名集合不计数。角色更多会使运行停止：拆分这个族。
- 角色族也是普通的标志位枚举。因此，它可以作为字段的类型，例如在告诉对端其角色的 `Welcome` pack 中。

如果把下面这些成员加到上面的 `Staff` 中，它们会使运行停止：

```csharp
    Mixed = Editor | Admin + Viewer,          // ✗ `|` 与 `+` 混用：写成命名集合或角色，不能兼而有之
    Lead  = Editor - Viewer,                  // ✗ 与 Viewer 永不同时授予，而 Viewer 经由 Editor 是它的下级
    [Can<Finance>] Payers = Editor | Admin,   // ✗ 命名集合没有权限：把权限授予 Editor 或 Admin
```

<a id="what-a-role-may-use-can"></a>
### 角色可以使用什么：`[Can]`

| 写在成员上 | 效果 |
|:--|:--|
| `[Can<PACKS>]` | 该角色可以使用 Pack Set 表达式 `PACKS` 中的 pack：一个 pack、一个 Pack Set、带或不带 `@` 的作用域、过滤模板，或它们的元组（[Pack Sets](#pack-sets)）。其中的 Actor 接口表示该 Actor |
| `[Can<X<…>>]` | 收回该角色另外拥有的权限，也包括继承来的权限 |
| `[Can("regex")]` | 该角色可以使用文档与该正则表达式匹配的每个 pack，例如 `👑` 这样的标签。AdHocAgent 按 `[KeepDoc]` 的读法读取文档 |
| `/// <see cref='Link.wipe'/>+` | 该角色可以使用 RPC 方法 `wipe`。RPC 方法不是类型，所以在文档注释中点名它 |
| `/// <see cref='Link.wipe'/>-` | 收回该 RPC 方法 |

一个成员上的特性按先后顺序生效。例如，`[Can<X<@Shop>>, Can<(Item, Price)>]` 先收回 `@Shop` 的所有 pack，也包括继承来的
pack。然后它交回 `Item` 和 `Price`。结果，在 `@Shop` 中该角色只保留这两个 pack。

RPC 方法写在成员的文档注释中，位于其特性之上：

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
### 写在 pack、Pack Set、Actor 和 RPC 方法上的规则：`[Role(…)]`

```csharp
[Role(Staff.Editor)]                class SetPrice { int sku; long cents; }
[Role(Staff.Admin | Staff.Auditor)] interface Finance : _<@Catalog.Cost> { }
[Role(Staff.Admin)]                 interface Maintenance : Actor { … }
[Role(Staff.Admin)]                 (L____________, Done) wipe(Wipe req);
[Role(Staff.Admin, Tier.Gold)]      class Margin { … }   // 两个族的角色
```

- `[Role(…)]` 中的角色可以使用带这个特性的对象。高于它的每个角色也可以使用该对象。
- 角色用 `|` 连接。`[Role(…)]` 中的 `+` 或 `-` 会使运行停止。
- 写在命名 Pack Set 上时，规则作用于该集合的每个 pack。
- 写在连接上的 `[Role]` 会使运行停止，因为角色属于主机。

<a id="who-carries-the-roles"></a>
### 谁携带角色

- 如果在主机内部声明一个族，它就是该主机的角色族。
- 如果在别处声明一个族，就在携带它的每个主机的文档注释中点名它。做法与语言相同：

```csharp
/// <see cref='InTS'/>
/// <see cref='Staff'/>
struct Desk : Host { }
```

- 在扩展另一个项目的项目中，主机用全名点名导入的族：`/// <see cref='com.lib.Library.Staff'/>`。
  主机修改器以同样的方式给导入的主机加上一个族（[修改导入的主机](#modifying-an-imported-host)）。
- 在一个连接上，生成的代码检查主机携带该族的那一侧的权限。它检查这一侧发送的 pack 和这一侧接收的 pack。
  如果两个主机都携带该族（`Connects<Node, Node>`），代码检查两侧，各按自己的角色。
- 这样一个连接的两个主机都会得到该族，无论它声明在哪里：两端的代码都持有被检查一侧的角色，检查的一侧按名称设置这些角色（[运行时](#at-runtime)）。这是[常量与枚举的去向](#where-constants-and-enums-end-up)中的路径 7。
- 没有任何主机携带的族什么也不检查。AdHocAgent 会显示警告。

<a id="how-the-rules-combine"></a>
### 规则如何组合

- 一个 pack 的规则有两个来源：角色的 `[Can]` 和 pack 上的 `[Role(…)]`。两个来源点名的角色累加起来：其中任一角色都可以使用该 pack。
- 如果没有任何规则点名一个 pack 或 Actor，它对所有人开放。生成器不为它做检查。
- 如果某个角色得到过一个 pack，随后所有角色都失去了它，这个 pack 仍受其规则约束。这时没有人可以使用它。
- 如果一个 pack 只被收回过（对没有任何角色得到过的 pack 写 `X<…>`），这个 pack 保持开放。
- 如果一个 Actor 有规则，该 Actor 内部的 pack 需要 Actor 的规则和 pack 的规则。
- 如果同一连接上两个族限制同一个 pack，这个 pack 需要每个族的规则。
- 一个族的规则作用于有主机携带该族的每个连接。它们作用于在该连接上双向经过的 pack，以及该连接的 Actor。

以 `Staff` 族和上面的规则为例：

| Pack                                                                  | 它的规则                                                         | 谁可以使用它                                      |
|:----------------------------------------------------------------------|:-----------------------------------------------------------------|:--------------------------------------------------|
| `SetPrice`                                                            | pack 上的 `[Role(Staff.Editor)]`；`Editor` 在 `[Can]` 中列出它    | `Editor`，以及按等级关系的 `Admin`、`Owner`         |
| `Catalog.Item`                                                        | `Viewer` 有 `@Catalog`，`Editor` 列出它                          | `Viewer`、`Editor` 以及高于它们的每个角色           |
| 没有任何规则点名的 `Ping`                                              | 无                                                               | 所有人：不生成检查                                 |
| `Viewer` 上有 `[Can<X<Ping>>]`、且没有授予任何角色的 `Ping`             | 只被收回过                                                       | 所有人：它保持开放                                 |
| `Reindex`，`[Role(Staff.Editor)]`，在 Actor `Maintenance` 内部发送      | pack 的规则和 Actor 的 `[Role(Staff.Admin)]`                      | `Admin`、`Owner`；`Editor` 不满足 Actor 的规则      |

<a id="roles-in-a-description-that-extends-another"></a>
### 扩展另一个描述的描述中的角色

要编辑一个族，使用带特性 `[Modify<Family>]` 的枚举。枚举无法扩展 `Modify<>`。因此，修改器是一个特性：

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

这一层逐行对导入的 `Staff` 做了这些改变：

- `Editor`：它只是点名一个已有的角色。什么都不改变。
- 带 `[Can<Moderation>]` 的 `Moderator = Editor`：一个新角色，高于 `Editor`。它还可以使用 `Moderation`。
- 带 `[Can<X<SetPrice>>]` 和 `<see cref='…Link.wipe'/>-` 的 `Admin`：该角色失去 `SetPrice`，也包括它经由 `Editor` 拥有的
  `SetPrice`。它还失去 RPC 方法 `wipe`。
- 枚举上的 `<see cref='…Staff.Owner'/>-`：移除角色 `Owner`。
- `MarginRule`：`Margin` 的整条规则现在是 `Auditor` 以及高于它的角色。
- `ItemFree`：`Catalog.Item` 对所有人开放。生成器不为它做检查。

| 在修改器中 | 效果 |
|:--|:--|
| 以目标某个角色命名、不带 `= …` 也不带 `[Can]` 的成员 | 指向那个角色，不改变任何东西 |
| 新名字的成员 | 目标的一个新角色，有自己的一位 |
| 成员上的 `[Can<…>]` | 增加权限。其中的 `X<…>` 收回权限，也包括继承来的权限 |
| 以目标某个角色命名的成员上的值表达式 | 替换该角色所高于的角色 |
| 修改器上的 `<see cref='Staff.Owner'/>-` | 移除该角色 |
| `[Role(…)] class M : Modify<Pack>` | 该 pack 的整条规则。它替换角色和 pack 之前对该 pack 说过的一切。不带参数的 `[Role]` 使该 pack 开放 |

- 修改器枚举本身不生成任何东西。
- pack 修改器上的 `[Role]` 只替换该 pack 的规则。它不属于会替换目标特性集的那些特性。结果，目标上的变换链保留。
  而且，替换变换链的修改器不改变规则（[pack 的 Modify<>：替换特性](#modify-for-packs-replacing-the-attributes)）。
- 各层从最低层往上生效。扩展另一个项目的项目在那个项目之后做它的编辑。结果，最上层获胜。
- 写在 pack 上的规则先生效。角色的列表在它们之后生效。
- 如果两个修改器编辑同一个角色，或给出同一个 pack 的规则，而它们的项目互不导入，运行会停止（退出码 2）：“Both '…' and '…' edit
  the role … of …, and neither project imports the other, so which one wins would be decided by composition order.”同一项目中
  同一 pack 的两条规则也会使运行停止。

<a id="the-rights-matrix-in-the-numbers-tables"></a>
### 编号表中的权限矩阵

AdHocAgent 把每个族的权限写进编号表，位于 pack 之下（[编号表](#numbers-tables)）：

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

| 符号 | 含义 |
|:--|:--|
| `●` | 描述为这一项点名了该角色 |
| `↑` | 该角色按等级关系拥有这项权限 |
| 空行 | 没有人可以使用这一项 |
| `A ⨯ B` | 永不同时授予的角色 |
| 单元格后的 `✎` | 某个修改器编辑了这项权限。在 pack 修改器给出的行中，每个单元格都带这个符号 |

- pack 行在 Actor 行之前。一个 RPC 方法占一行，无论哪一侧调用它。
- AdHocAgent 每次运行都重新写出矩阵，从不读取它。
- 只有本次运行的项目写矩阵。矩阵显示经过所有层之后的权限。导入项目的文件保持它自己的矩阵不变。

<a id="what-the-generator-produces"></a>
### 生成器产出什么

对于有一侧的主机携带某个族的每个连接，生成器生成下面这些内容。它在该主机的每种语言中生成它们：

- **该侧的角色**：生成的连接的字段 `roles_<Family>`。如果两侧都携带该族，字段是 `roles_<Family>L` 和 `roles_<Family>R`。
  如果一个族有永不同时授予的角色，代码通过检查这些角色对的 setter 写这个字段。
- **`may_<Pack>()`**：对在该连接上经过、并且有规则的每个 pack，各一个方法。嵌套 pack 按其路径得名，例如 `may_Catalog_Item()`。
- **`may_actor_<Actor>()`**：对每个有规则的 Actor 和 RPC 方法，各一个方法。因为有这个前缀，同名的 pack 和 Actor 永不冲突。
- 每个 `may_` 方法是字段与一个常量的一次 AND。它只做询问。每个方法都有一个容纳该检查的注入点：`<Pack> Role`、`actor <Actor> Role`。
- **`Deny(what)`**：一个注入点 `Deny`。它把拒绝报告给传输层的故障处理器。如果还没有传输层，它报告给接收错误的处理器。
  连接保持打开。`Deny` 返回 false，供 `send` 使用。
- **`Refuse(what)`**：用于接收时的违规。它调用 `Deny`，然后重置连接并停止接收。
- 每项检查只运行一次，每条规则只有一个位置：
  - 接收时：在接收器读取线路 ID 的地方，在它创建 pack 之前。结果是 `Refuse`。接收器不创建也不读取 pack 的任何部分。
  - 发送时：紧接在 pack 入队之前，在每个状态的 `send` 和 `cast` 中。结果是 `Deny`：`send` 返回 false，连接保持打开。
  - 广播中：紧接在 pack 为某个订阅者入队之前。结果是 `Deny`：这个订阅者收不到该 pack，并保持订阅。
  - 对 Actor：首先在它的 `OnReceiving` 中（对 cast，在其组的 `OnReceiving` 中），也在它的状态的 `send` 方法中。
- 如果主机中继一个帧，主机不查看这个帧。主机的任何规则都不作用于它。隧道的两端检查它的 pack。
- 如果一个 pack 位于另一个 pack 的字段中，内层 pack 的规则不起作用。代码只检查线路上那个 pack 的 id。
- 在 Java、C#、Go、TS 和 Dart 中，接收器在读到线路 ID 时就创建 pack。Actor 规则的检查在头部之后运行。结果，这项检查拒绝的是
  一个已经存在的 pack，接收器在那里丢弃该 pack。
- 对于没有任何族到达的连接，生成器什么也不生成。对于没有任何规则点名的 pack，它也什么都不生成。
- 线路不变：代码从不发送权限。族类型的字段像任何标志位枚举一样携带角色。

<details>
<summary>各语言的角色字段与 Deny</summary>

| 语言 | 一侧的角色 | `Deny` 的报告方式 |
|:--|:--|:--|
| C# | 枚举类型的字段；带角色对检查的属性 | `ext_connection.failure( UnauthorizedAccessException )`、`Abort()` |
| Java | `@<Family> long` 字段；有角色对时：`roles_X()` / `roles_X( long )` | `failure( SecurityException )`、`abort()` |
| TypeScript、Dart | number；某个角色在第 32 位或更高位的族：两半 `roles_X_lo`（位 0..31）和 `roles_X_hi`（32..63），有角色对时由 `set_roles_X( lo, hi )` 一起设置；枚举 `<Family>_lo` / `<Family>_hi` 给出每个角色的那一半 | TS `fault( Error )`，Dart `fault( StateError )`；`abort()` |
| Rust | `AtomicU64`，以 `Relaxed` 读取；`roles_X()` / `set_roles_X()` | `failure( io::Error PermissionDenied )`、`abort()` |
| C++ | `mutable std::atomic< std::uint64_t >`，relaxed；`roles_X()` / `set_roles_X()` | `failure( std::runtime_error )`、`abort()` |
| C | `adhoc·atomic·u64`；`may_` 内联在头文件中 | `External·failure`，带一个 `ERROR_KIND_PERMISSION_DENIED` 类的 `adhoc·network·Error`：对象、它的 id、角色，在栈上，文本按需格式化；`abort` |
| Go | `roles_X uint64`；`Roles_X()` / `SetRoles_X()`；`May_<Pack>()`、`May_actor_<Actor>()` | `Failure( error )`、`Abort()` |
| Swift | `Atomic<UInt64>`，relaxed；`roles_X()` / `set_roles_X()` | `failure( std.io.Error( .PermissionDenied ) )`、`abort()` |
| Python | 连接的属性 `roles_X`，通过 C 的 setter 写入 | 同 C |

在 Rust、C++ 和 Swift 中，角色是原子的。因此，你可以从任何线程设置它们，同时其他线程在发送，接收循环在读取。

</details>

<a id="overriding-a-rule-on-a-host"></a>
### 在主机上覆盖规则

描述中的规则是默认值。每个 pack 和每个 Actor 的检查是连接的注入点中的一个生成块。对拒绝的反应也是这样的块。你可以就地编辑
一个块，例如给出另一个条件或不同的反应。智能合并会保留你的编辑。如果描述改变了那条规则，新版本会出现在你的编辑旁边，
带标记 `//todo 🔴`。要取回生成的块，删除你的块（[部署与智能合并](#deployment-and-smart-merge)）。

```csharp
#region > SetPrice Role
    //🌭<…✎
    return (roles_Staff & (Desk.Staff)0x1a) != 0 && !night_shift;
    //🌭/>
#endregion > ….Role
```

检查在线路 ID 处运行。在这个位置，pack 的字段还未知。只知道连接：它的角色、你在连接上的字段，以及时间。针对内容的规则
（例如“只能是它自己的订单”）放在所接收 pack 的处理器中。

<a id="at-runtime"></a>
### 运行时

- 一侧开始时没有任何角色。在你的代码设置角色之前，代码拒绝规则点名的一切。
- 在对端已知的位置设置角色，例如在登录 pack 的处理器中。两侧都要设置：进行检查的一侧，以及携带者自己。这样，携带者会在
  pack 发出之前拒绝自己错误的发送。
- 如果另一个线程设置角色，接收循环最迟在它的下一个 pack 时看到新角色。要有确切的顺序，就在接收循环的处理器中设置角色。
- 如果你的代码设置两个永不同时授予的角色，代码会拒绝，与拒绝 pack 一样。它不设置这些角色，连接保持打开。
- 每次拒绝都报告给传输层的故障处理器。
- 如果收到的 pack 违反角色，代码立即重置连接。
- 如果发送违反角色，只是这次发送不发生。`send` 返回 false，与队列已满时相同。如果这两种情况对你的代码有区别，在发送之前
  询问 `may_<Pack>()`。
- 在权限被收回之前已经入队的 pack 照常发出。
- 会话从其日志中重放的 pack 在接收时受检查，与其他 pack 一样。
- 代码把会话的角色随会话一起保存。重启后恢复的会话继续使用这些角色。

<a id="rules-for-roles-at-a-glance"></a>
### 角色规则一览

下面每个错误都会以退出码 2 使运行停止。

| 情况 | AdHocAgent 的反应 |
|:--|:--|
| 一个族中超过 64 个角色 | 错误：拆分这个族 |
| 角色成环地相互高于，或包含自身的命名集合 | 错误 |
| 成员中 `\|` 与 `+` 或 `-` 混用 | 错误 |
| 一个角色高于另一个族的角色，或与之永不同时授予 | 错误 |
| 一个角色与它的某个下级或上级永不同时授予 | 错误 |
| 表达式中不是角色的名字（例如被修改器移除的角色） | 错误 |
| 命名集合上的 `[Can]` | 错误 |
| 角色文档中带 `+` 或 `-` 以外符号的 `<see cref='…'/>` | 错误 |
| `[Role(…)]` 中的 `+` 或 `-` | 错误 |
| 不是修改器的 pack 上没有角色的 `[Role]` | 错误 |
| `X` 不是 pack 的 `[Role(…)] class M : Modify<X>` | 错误 |
| 连接上的 `[Role]` | 错误 |
| `X` 不是 `[Role]` 枚举的 `[Modify<X>] enum` | 错误 |
| 角色修改器上除目标某个角色的 `-` 之外的 `<see cref='…'/>` | 错误 |
| 在互不导入的项目中对同一角色的两次编辑，或同一 pack 的两条规则 | 错误：“Both '…' and '…' edit the role …” |
| 同一项目中同一 pack 的两条规则 | 错误：“… Keep one of them.” |
| 没有点名任何 pack 的 `[Can<…>]` | 警告 |
| 没有任何主机携带的族 | 警告：它的规则什么也不检查 |

<a id="pitfalls-of-roles"></a>
### 角色的陷阱

- **角色不是认证。** 你的登录查明对端是谁。角色是你的代码在登录之后给对端的权限。
  - ✗ 服务器根据客户端发来的 pack 的某个字段设置 `roles_Staff`。这样，每个客户端都能自己指定角色。
  - ✓ 服务器自己检查登录：密码，或客户端在握手中证明的密钥（`peerKey`）。然后它根据自己的记录设置 `roles_Staff`。
    之后，它可以在 `Welcome` pack 中告诉客户端它的角色。
- **在你的代码设置角色之前，代码拒绝规则点名的一切。** 两侧都是如此（[运行时](#at-runtime)）。
  - ✗ 你只在服务器上设置角色。这样，客户端上 `SetPrice` 的 `send` 返回 false，因为携带者也检查它自己的发送。
  - ✓ 两侧都在登录的处理器中设置角色。服务器在检查完登录之后设置。客户端根据 `Welcome` pack 设置。
- **规则无法查看 pack 的内部。** 检查在线路 ID 处运行，在代码读取任何字段之前。
  - ✗ 编辑 `SetPrice Role` 块，只允许编辑者自己的商品。在这个位置，pack 的字段还无法使用。
  - ✓ 保持角色检查不变。在收到的 `SetPrice` 的处理器中拒绝别人的商品
    （[在主机上覆盖规则](#overriding-a-rule-on-a-host)）。
- **被禁止的 pack 的代码仍在主机中。** 角色检查在运行时拒绝 pack。但主机仍然包含该 pack 的代码。由 `Viewer` 使用的 `Desk`
  仍然包含 `SetPrice` 的代码。如果客户端不得包含某个 pack 的代码，就把客户端做成另一个主机。例如，做一个不参与 `SetPrice` 的
  `Kiosk`（[主机、语言、生成的代码](#hosts-languages-generated-code)）。
- **指向导入项目中某个族的 `<see cref>` 需要全名。** 文档注释不会在项目所扩展的接口中查找。

  ```csharp
  /// <see cref='Staff'/>                   ✗ 在扩展 com.lib.Library 的项目中：找不到
  /// <see cref='com.lib.Library.Staff'/>   ✓
  struct Desk : Host { }
  ```

- **TypeScript 和 Dart**：如果一个族有角色在第 32 位或更高位，这个族有两半。在普通枚举中，这样的角色的值宽于 32 位。
  JavaScript 的位运算符把它截断为 32 位。结果，用 `&` 拿普通枚举测试这样的角色会得出错误的答案。从 `<Family>_lo` 或
  `<Family>_hi` 取该角色的那一半。然后拿它与同一半的字段测试：`roles_<Family>_lo` 或 `roles_<Family>_hi`。
- **修改器枚举不生成任何东西。** 在其他所有位置，使用目标的角色名。如果 `[Modify<Staff>] enum StaffEdit` 添加角色
  `Moderator`，它的名字是 `Staff.Moderator`，而不是 `StaffEdit.Moderator`。

---

<a id="network-configurations"></a>
## 网络配置

*连接运行在什么之上：传输层、它下面的各层，以及由谁选择它们。TCP、TLS、WebSocket 和多路复用不在描述里。同样的生成代码可以
运行在其中每一种之上。选择由你的代码在主机监听或拨号时做出。Noise 在描述里：连接上的 `[Noise]`，它的密钥在你代码中的一个
生成区域里。*

所有语言的能力相同，线上的字节也相同。结果，一种语言的客户端可以连接任何其他语言的服务器。有些平台强加少数差异：
[运行时之间的差异](#differences-between-runtimes)列出了它们。

本章是各层以及它们在每种语言中的名称的参考。[加密与认证](#encryption-and-authentication)说明每种加密保护你免受谁的威胁，
以及该选哪一种。它还给出完整的场景。

<a id="what-a-connection-can-run-over"></a>
### 连接可以运行在什么之上

| 层                          | 它提供什么                                                                                        | 代价                                   | 缺省时                                       |
|:----------------------------|:--------------------------------------------------------------------------------------------------|:---------------------------------------|:---------------------------------------------|
| **TCP**                     | 可靠的字节流                                                                                      | 套接字                                 | -                                            |
| **WebSocket**               | 穿过 HTTP 代理、CDN 和防火墙；浏览器仅有的套接字                                                   | 升级握手，每次发送一个帧头             | 纯 TCP                                       |
| **TLS 1.3**                 | 任何客户端都信任的服务器证书；443 端口看起来像网页；在终结器处结束                                  | 一张证书；一次握手；每条连接一份状态   | 不需要证书，不触及任何 TLS 库                |
| **Noise**（NK、IK、XX、KK） | 靠密钥固定的端到端加密，没有证书颁发机构；密封着穿过 TLS 终结器；描述中的 `[Noise]`                 | 一次握手；每条连接一份状态             | 传输层不加密，没有任何开销                   |
| **UDP**                     | 数据报，自有的送达机制（[UDP 连接](#udp-connections)）；有 `[Noise]`（NK、IK、KK）时每个数据报都被密封 | -                                      | -                                            |
| **多路复用**                | 一个端口，多条连接：第一个字节指明连接（[多路复用](#multiplexing)）                                 | 每个套接字一个字节                     | 每个端口一种连接类型                         |

各层按固定顺序叠放，从线路算起：`TCP → TLS → WebSocket frames → Noise → packs`。其中任何一层都可以省略：

```text
TCP → packs                                   同一可信网络内的主机
TCP → Noise → packs                           你自己的客户端和服务器：一个密钥对，不需要证书
TCP → TLS → WebSocket frames → Noise → packs  经由 wss:// 的浏览器，密封着穿过任何 TLS 终结器
TCP → TLS → WebSocket frames → packs          别人的标准 WebSocket 客户端
```

任何一层都不需要自己的缓冲区。各层在连接的缓冲区里工作。

如果一条连接既不用 TLS 也不用 Noise，它从不使用加密库。如果一台主机不加密，你不需要在它上面安装这个库。

<a id="choosing-a-configuration"></a>
### 选择配置

用 TLS 还是 Noise，取决于由谁为密钥担保：

- 当双方互不认识、从第三方获得信任时，使用 TLS：证书、证书颁发机构、域名。
- 当两端都属于你、密钥由你自己分发时，使用 Noise。这样你不需要证书，双方在连接时也没有需要商定的东西。

原因见[选择开启什么](#choosing-what-to-switch-on)。

| 场景                                                                     | 配置                                                                  | 原因                                                                      |
|:-------------------------------------------------------------------------|:----------------------------------------------------------------------|:--------------------------------------------------------------------------|
| 同一可信网络内的主机，要尽可能快                                         | TCP，无密钥                                                           | 没有需要付出的代价                                                        |
| 你自己的客户端和你自己的服务器，跨互联网                                 | TCP + `[Noise(NoiseAttribute.Pattern.NK)]`                            | 由固定的密钥加密并认证；没有需要续期的证书                                |
| 浏览器客户端                                                             | `wss://` + `[Noise]`                                                  | 浏览器只有 WebSocket 和它自己的 TLS；Noise 使数据密封着穿过任何终结器     |
| 位于只放行网页流量的代理或防火墙之后的客户端                             | 443 端口上的 `wss://`                                                 | 看起来像网页                                                              |
| 别人的、讲 TLS 的客户端或服务器（网站、标准 WebSocket 客户端）           | 仅 TLS（`wss://` 或 TCP 上的 TLS）                                    | 对方没有 Noise                                                            |
| 中间有 CDN 或终结器，或两种入口同时存在                                  | [经由 Cloudflare 与直连](#through-cloudflare-and-directly)            | 是否用 TLS 按每条连接的地址决定                                           |
| 服务器必须通过密钥知道客户端是谁                                         | `[Noise(NoiseAttribute.Pattern.IK)]`（客户端了解服务器）或 `KK`（双方互相了解） | 客户端在握手中证明它的密钥                                      |
| 从未见过面的双方，依据已证明的密钥做决定                                 | `[Noise]`（XX），区域“The key the far end proved”                    | 各自证明自己的密钥，由你的代码决定                                        |
| 一个公共端口服务多个服务或多代协议                                       | 在上述任何一种之下加多路复用                                          | [多路复用](#multiplexing)                                                 |
| 服务器位于 NAT 之后，且无法为它转发端口                                 | AdHoc Relay 的中继，位于上述任何一种之下                              | [在 NAT 之后：在中继处等待](#behind-nat-waiting-at-a-relay)                |
| 需要让某条连接背后的对端暂时进不来                                       | `connection.ban( seconds )`：路由器在一段时间内丢弃该地址             | [按时间封禁地址](#banning-an-address-for-a-time)                          |
| 浏览器应用、它的页面和它的连接在同一个端口上                             | 服务器自己发送页面：`pages`                                           | [由 WebSocket 端口提供的浏览器应用页面](#the-page-of-a-browser-application-from-its-websocket-port) |
| 套接字会丢，而会话不能丢                                                 | 在上述任何一种之下加 `[Resumable]`                                    | 客户端重新拨号，新的握手，会话继续                                        |
| 新样本比旧样本重要，或存在 NAT 和丢包                                    | `[UDP, Noise(NoiseAttribute.Pattern.NK)]`                             | [UDP 连接](#udp-connections)                                              |
| 中间主机不得读取                                                         | 带 `[Noise]` 的虚拟连接，位于上述任何一种之上                         | [虚拟连接](#virtual-connections-and-relays)                               |
| 一份文档给一位读者，存储或经任何途径发送                                 | `Chain.Pack`                                                          | [单独密封的 pack](#a-pack-sealed-on-its-own)                              |

<a id="the-chain"></a>
### 链

`Chain` 说明一条连接的字节要经过什么 TLS。链只创建一次，所有使用它的连接共享它。它们共享一份证书上下文。每条连接只在
需要时才从池中取得它的状态。

| 成员                                    | 一侧   | 含义                                                                                     |
|:----------------------------------------|:-------|:-----------------------------------------------------------------------------------------|
| `tls(host, alpn)`                       | 客户端 | 所有层之下的 TLS 1.3；`host` 是服务器证书必须携带的名字                                  |
| `tlsServer(certificateChainPem, keyPem)`| 服务器 | 所有层之下的 TLS 1.3                                                                     |

Noise 不是链的成员。描述中的 `[Noise]` 把 Noise 放在连接上。生成的代码在链的 TLS 之内给每个套接字它的 Noise。它使用区域
“The keys of Noise”中的密钥（[Noise 的密钥](#the-keys-of-noise)）。握手之后，已证明的密钥在连接上（`peerKey`）。

- ✗ 把带 Noise 的链交给 `connect`、`chain` 或 `chooseChain`。代码中的链只接受 TLS。运行时拒绝带 Noise 的链。
- ✓ TLS 在链里，Noise 在描述里：连接上的 `[Zstd, Noise(NoiseAttribute.Pattern.IK)]`。

上面的名字是 Java 的名字。每种语言对它们有自己的名字，见下表。

<a id="dialing-and-listening-language-by-language"></a>
#### 拨号与监听，逐语言

<details>
<summary>各语言的客户端与服务器调用</summary>

| 运行时  | WebSocket 客户端 | TCP 客户端，带 TLS，带链 | 服务器 | 链（TLS），已证明的密钥 |
|:--------|:-----------------|:-------------------------|:-------|:------------------------|
| Java    | `new Network.TCP.WebSocket.Client<>(…)`；`connect(URI.create("wss://h/"), timeout, cb)`，`connect(chain, uri, timeout, cb)` | `new Network.TCP.Client<>(…)`；`connect(address, timeout, cb)`，`connectTls(address, "h", alpn, timeout, cb)`，`connect(chain, address, timeout, cb)` | `host.chain`，`host.chooseChain`，`host.bind(…)` | `new Chain().tls(…)`；`external.noise.peerKey` |
| C#      | `new Network.TCP.WebSocketClient<T>(…)`；`Connect(chain, new Uri("wss://h/"), timeout, cb)`（`chain` 可以是 `null`） | `new Network.TCP.Client<T>(…)`；`Connect(endPoint, timeout, cb)`，`ConnectTls(endPoint, "h", alpn, timeout, cb)`，`Connect(chain, endPoint, timeout, cb)` | `host.chain`，`host.chooseChain`，`host.bind(…)` | `new Chain().Tls(…)`；`external.noise.peerKey` |
| Rust    | `web_socket::Client::with_engine("c", &engine, seat)`；`connect("wss://h/", t, cb)`，`connect_chain(chain, "wss://h/", t, cb)` | `client::Client::with_engine(…)`；`connect(addr, t, cb)`，`connect_tls(addr, "h", alpn, t, cb)`，`connect_chain(chain, addr, t, cb)` | `server::Builder::new("s", addr).on_connect(seat)`，`.chain(…)`，`.choose_chain(…)`，`.web_socket()`，`.build()` | `Chain::default().tls("h", alpn)`；`connection.noise().and_then(\|n\| n.peer_key())` |
| C++     | `tcp::web_socket::Client::with_engine("c", engine, seat)`；`connect("wss://h/", t, cb)`，`connect(chain, "wss://h/", t, cb)` | `tcp::Client::with_engine(…)`；`connect(addr, t, cb)`，`connect_tls(addr, "h", alpn, t, cb)`，`connect(chain, addr, t, cb)` | `tcp::server::Builder("s", addr).on_connect(seat)`，`.chain(…)`，`.choose_chain(…)`，`.web_socket()`，`.build()` | `Chain().tls("h", alpn)`；`state->noise()->peer_key()` |
| C       | `…·web_socket·client·Client·new("c", 1, size, seat)`；`…·connect(&ws, "wss://h/", n, ms, cb)`，`…·connect_with_chain(&ws, url, n, ms, chain, cb)` | `adhoc·network·TCP·client·Client·new(…)`；`…·connect(&t, addr, ms, cb)`，`…·connect_tls(&t, addr, "h", alpn, ms, cb)`，`…·connect_with_chain(&t, addr, ms, chain, cb)` | `adhoc·network·TCP·server·Builder·new(…)`；`…·chain`，`…·choose_chain`，`…·web_socket` | `adhoc·network·Chain·new()`；`…·tls`；`adhoc·network·noise_adapter·peer_key_of(external, out32)` |
| Swift   | `T.WebSocket.Client("c", engine, seat)`；`connect("wss://h/", ms, cb)`，`connect_chain(chain, "wss://h/", ms, cb)` | `T.Client("c", engine, seat)`；`connect(addr, ms, cb)`，`connect_tls(addr, "h", alpn, ms, cb)`，`connect_chain(chain, addr, ms, cb)` | `T.Server.Builder("s", addr).on_connect(seat)`；`.chain(…)`，`.choose_chain { … }`，`.web_socket()`，`.build()` | `C().tls("h", alpn)`；`state.noise()?.peer_key()` |
| Go      | `Network.NewWebSocketClient(name, newInternal, onFailure, size, mux)`；`Connect("wss://h/", d)`，`ConnectChain(chain, "wss://h/", d)` | `Network.NewTCPClient(…)`；`Connect(addr, d)`，`ConnectTls(addr, "h", alpn, d)`，`ConnectChain(chain, addr, d)` | `Network.NewTCPServer(…)`；在 `s.Bind(…)` 之前设置 `s.Chain`，`s.ChooseChain` | `new(Network.Chain).Tls("h", alpn)`；`conn.PeerKey()` |
| Dart    | `Network.TCP_WebSocket_Client<…>(…, NetworkIO.webSocketConnector(), o)`；`connect("wss://h/", ms, chain)` | `Network.TCP_Client<…>(…, NetworkIO.tcpConnector(), o)`；`connect("h:7000", ms, chain)`，配合 `Chain().tls("h", alpn)` | `Network.TCP_Server<…>(…)`；`.chain`，`.chooseChain`，`NetworkIO.listenTcp(…)`，`NetworkIO.listenWebSocket(…)` | `Chain().tls("h", alpn)`；`client.connection.peerKey` |
| Python  | `TCP.WebSocket.Client("c", size, Channel.Connection)`；`connect("wss://h/", ms, done, chain = chain)` | `TCP.Client("c", size, Channel.Connection)`；`connect("ip:port", ms, done, chain = chain)` | `TCP.Server("s", address, Channel.Connection, web_socket = True, chain = c, choose_chain = fn)` | `TCP.Chain().tls("h", alpn)`；已证明的密钥在 `gen/<connection>/Connection.c` 的 C 区域“The key the far end proved”中 |
| TypeScript，Node | `new Network.WebSocketClient( ext => new Channel( ), { bufferSize } )`；`connect( "wss://h/", ms )`，`connect( "wss://h/", ms, chain )` | `new Network.TcpClient( … )`；`connect( "h:9000", ms )`，`connect( "h:9000", ms, new Chain( ).tls( "h", alpn ) )` | `new Network.TcpServer( ( ext, id ) => …, { bufferSize } )`，`new Network.WebSocketServer( … )`；`s.chain`，`s.chooseChain`，`s.bind( port, address )` | `new Chain( ).tls( "h", alpn )`；`client.connection.peerKey` |
| TypeScript，浏览器 | `new Network.WebSocketClient( name, newInternal, onFailure, size, mux )`；`connect( "wss://h/", ms )` | - | - | TLS 由浏览器负责；`client.peerKey` |
| TypeScript，Cloudflare Worker | `TCP.WebSocket.Client` | - | `createWorker( c => new Channel( ), { pathname } )` | TLS 由平台负责 |

</details>

如果 WebSocket 地址以 `wss://` 开头，客户端自动使用 TLS，取值如下：

- 端口 443，如果地址没有指明端口；
- 证书的主机名取自地址的主机名；
- ALPN `http/1.1`。

连接的 Noise 位于 TLS 之内。因此，要连接没有 TLS 的 WebSocket，唯一的方式是明文的 `ws://` 地址。

<details>
<summary>示例：WebSocket 客户端与服务器</summary>

```java
// Java；描述中的 [Noise] 给连接它的 Noise，位于 TLS 之内
var client = new Network.TCP.WebSocket.Client<>( "app", ext -> new Channel.Connection( ), 1 << 16 );
client.connect( URI.create( "wss://example.com/" ), 5000, ( connection, error ) -> { } ); // 先 TLS，再 Noise

var server = new Network.TCP.Server( "edge", host -> {
    var ext = new Network.TCP.WebSocket( host );
    new Channel.Connection( ).External( ext );
    return ext;
}, Network.TCP.onFailurePrintConsole, 1 << 16 );
server.chain = new Chain( ).tlsServer( certificateChainPem, keyPem );                                   // Noise 之下是 TLS
server.bind( new InetSocketAddress( 443 ) );
```

```csharp
// C#
var client = new Network.TCP.WebSocketClient<Channel.Connection>( "app", ext => new Channel.Connection( ), 1 << 16 );
client.Connect( null, new Uri( "wss://example.com/" ), 5000, ( connection, error ) => { } ); // 先 TLS，再 Noise

var server = new Network.TCP.Server( "edge", Channel.Connection.NewWebSocketConnection, Network.TCP.onFailurePrintConsole, 1 << 16, 100, null );
server.chain = new Chain( ).TlsServer( certificateChainPem, keyPem );                                      // Noise 之下是 TLS
server.bind( 100, null, new IPEndPoint( IPAddress.Any, 443 ) );
```

</details>

C# 有两种 WebSocket 客户端：

- `Network.TCP.WebSocketClient<T>`（上面）经过链，每个缓冲区一次原生调用。
- `Network.TCP.WebSocket.Client<T>` 使用平台的 `ClientWebSocket` 及其 `ConnectAsync`。

**页面到页面，绕过服务器（浏览器中的 TypeScript）。** 已经通过中继交谈的两个页面，可以在彼此之间打开一条 WebRTC 数据通道。
然后，它们可以在这条通道上运行它们的一条连接。此后，它们的 pack 不再经过中继。一个页面发起提议，另一个页面应答。首先，
两个页面互相发送信令。这些信令作为两个页面已有连接的 pack 传送：

```ts
const rtc = new Network.WebRTCClient( "direct", host => new Network.WebRTCClient.Connection( host ), onFailure, 16 * 1024 );

// 发起提议的页面                                                   // 收到提议的页面
new Link( ).External( rtc.connect( signaling ) );                  new Link( ).External( rtc.connect( signaling, false ) );
```

`signaling` 由你编写。它是 `Network.WebRTCClient.Signaling` 的一个对象。它的 `send( signal )` 把信令放进一个 pack。
信令是会话描述或 ICE 候选。信令到达时，该对象把它交给 `onmessage`。

提议在应答页面的连接存在之前就会到达那个页面。保留在设置 `onmessage` 之前到来的信令。设置 `onmessage` 之后，把这些信令交给它。

`Link` 的 Noise 是它描述中的 Noise。在它之下是浏览器的 DTLS。

- ✗ 不要：只信任浏览器的 DTLS。传递信令的任何一方都可以站在中间。
- ✓ 应该：固定对方页面的密钥。在 `Link` 的连接上写 `[Noise(NoiseAttribute.Pattern.KK)]`。在区域“The keys of Noise”中，
  给出你自己的私钥和对方页面的公钥。
- ✗ 不要：等数据通道告诉你对方页面已关闭。丢失的通道会被重试，长达几分钟。
- ✓ 应该：用另一种方式得知：那个页面经中继的连接结束了。然后对直连调用 `abort()`。

<a id="choosing-per-connection-by-address"></a>
### 按地址逐连接选择

服务器可以按源地址，在读取任何字节之前，为每条传入的连接做出决定。`chooseChain` 接收对端的地址，返回该连接的链。
`null` 表示没有链。`chooseChain` 取代 `chain`。

这个函数不选择连接的 Noise。描述中的 `[Noise]` 在函数的结果之内运行。

| 函数返回                        | 连接得到                                                                  |
|:--------------------------------|:--------------------------------------------------------------------------|
| `null`                          | 没有 TLS：套接字按原样使用，带着它描述中的 Noise                           |
| 带 TLS 的链                     | 来自池的 TLS，证书上下文由所有连接共享                                    |

只有需要 TLS 的连接才承担它的代价。连接在打开时从池中取得它的状态，在关闭时归还。

**决定只在连接时做一次。** 你无法在一条连接上关闭 TLS 1.3。而且，服务器已经读入的缓冲区里可能同时有未加密的字节和 TLS 的开头。
要改变各层，请打开新的连接。

地址就是套接字报告的地址。每种语言用自己的类型给出它：

<details>
<summary>各语言的函数</summary>

| 运行时  | 函数                                                                                           |
|:--------|:-----------------------------------------------------------------------------------------------|
| Java    | `host.chooseChain = address -> …`，参数为 `SocketAddress`                                      |
| C#      | `host.chooseChain = address => …`，参数为 `EndPoint?`                                          |
| Rust    | `.choose_chain( move \|peer: SocketAddr\| … )`，返回 `Option<Arc<Chain>>`                      |
| C++     | `.choose_chain( []( nw::mio::Address from ) -> std::shared_ptr<const Chain> { … } )`           |
| C       | `…·Builder·choose_chain( &b, pick, ctx )`，`adhoc·network·Chain *pick( void *ctx, adhoc·network·SockAddr peer )` |
| Swift   | `.choose_chain { peer in … }`                                                                  |
| Go      | `s.ChooseChain = func( a net.Addr ) *Network.Chain { … }`                                      |
| Dart    | `server.chooseChain = ( address ) => …`，参数为 `String`                                       |
| Python  | `choose_chain = lambda address: …`，参数为 `"ip:port"`                                         |
| TypeScript | `s.chooseChain = address => …`，没有则为 `undefined`（Node、Worker）                        |

</details>

<a id="through-cloudflare-and-directly"></a>
### 经由 Cloudflare 与直连

一台服务器可以在一个端口上有两种入口：

- **直连：** 客户端通过 `wss://` 连接服务器自己的地址。服务器用自己的证书做 TLS。
- **经由 Cloudflare：** 客户端通过 `wss://` 连接 Cloudflare。Cloudflare 终结 TLS，再不带 TLS 连接服务器。服务器不得期待
  Cloudflare 发来 TLS。

服务器按套接字的地址找到入口。`chooseChain` 对 Cloudflare 的地址不返回链，对其余所有地址返回 TLS 链。如果连接有 `[Noise]`，
两种入口上 Noise 都在内层运行。结果，Cloudflare 搬运的是它无法读取的字节。

使用 Cloudflare Tunnel 时（如图所示），Cloudflare 的地址是 `cloudflared` 的本地地址（见下文**经由隧道的同样做法**）。
不使用隧道时，它是 Cloudflare 地址列表中的一个地址。

![从客户端到服务器同一端口的两条路。第一条路经由 Cloudflare Tunnel。在这条路上，wss://cf.example.com 带着 Cloudflare 证书的 TLS，一直到 Cloudflare。Cloudflare 终结 TLS，把字节经隧道发给服务器所在机器上的 cloudflared。这条路上机器没有公开端口。cloudflared 通过 localhost 连接服务器，不带 TLS。第二条路是直连。在这条路上，wss://direct.example.com:8443 全程带着服务器自己证书的 TLS。服务器的 chooseChain 函数在连接时查看一次套接字的地址。本地地址得到 null，即没有 TLS。其余所有地址得到带 TLS 的链。两条路上 Noise 都从客户端运行到服务器。穿过 Cloudflare 时它也保持密封。](docs/img/dev-27-cloudflare-and-direct.zh-CN.svg)

**在 Cloudflare 上。**

| 项目                 | 设置                                                                                                                                                                                                              |
|:---------------------|:------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| DNS                  | 两个名字：`cf.example.com` 走代理（橙色云），`direct.example.com` 仅 DNS（灰色云）。走代理的名字解析到 Cloudflare，所以直连的客户端需要自己的名字                                                                |
| SSL/TLS 模式         | **Flexible**：Cloudflare 通过明文 HTTP 连接服务器。这个模式适用于 443 端口上的 HTTPS。在其他 HTTPS 端口上，Cloudflare 使用 Full，它会把 TLS 带到服务器 |
| 服务器的端口         | 用源规则（Origin Rule）把目标端口设为服务器监听的端口。没有这条规则，Flexible 会连接 80 端口                                                                                                                      |
| WebSocket            | 所有套餐默认开启                                                                                                                                                                                                  |
| 证书                 | 边缘处是 Cloudflare 的证书。直连名字用你自己的证书（PEM 格式）：客户端按 `direct.example.com` 检查它。Cloudflare 的 Origin CA 证书不适用于此，除非客户端自己信任该根证书：只有 Cloudflare 的代理信任它。通过 Cloudflare API 走 DNS-01 验证的 Let's Encrypt 证书不需要开放端口 |
| 仅 WebSocket         | 走代理的端口只接受 HTTP 和 WebSocket。经 Cloudflare 传原始 TCP 需要 Spectrum。因此，走 Cloudflare 这条路的客户端必须是 WebSocket 客户端 |

**在服务器上。** Cloudflare 在 <https://www.cloudflare.com/ips/> 发布它的地址列表。把这个列表放在你的代码或你的配置中。
这个列表很少变化。而且，让谁走哪条路进来由你决定。

<details>
<summary>各语言的服务器代码</summary>

```java
// Java
final Chain tls = new Chain( ).tlsServer( certificateChainPem, keyPem );      // 所有连接共用一个上下文
final var server = new Network.TCP.Server( "edge", host -> {
    var ext = new Network.TCP.WebSocket( host );
    new Channel.Connection( ).External( ext );
    return ext;
}, onFailure, 1 << 16 );
server.chooseChain = address -> cloudflare( address ) ? null : tls;           // null - 套接字按原样；两种入口上 Noise 都在内层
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
// TypeScript on Node
const tls = new Chain( ).tlsServer( certPem, keyPem );
const s = new Network.WebSocketServer( ( ext, id ) => new Channel( ), { bufferSize: 65536 } );
s.chooseChain = address => cloudflare( address ) ? undefined : tls;
await s.bind( 8443, "0.0.0.0" );
```

</details>

**在客户端上。** 客户端按地址选择走哪条路。其余一切都相同。

```java
client.connect( URI.create( "wss://cf.example.com/" ), 5000, onConnected );          // 经由 Cloudflare
client.connect( URI.create( "wss://direct.example.com:8443/" ), 5000, onConnected ); // 直连
```

```typescript
// 浏览器：TLS 属于浏览器，Noise 在页面中运行
client.connect( "wss://cf.example.com/", 5000 );
```

如果客户端从一条路换到另一条路，它用同一个对象拨另一个地址。已挂起的 `[Resumable]` 会话在新套接字上继续，无论套接字是从
哪条路来的。

**在 Cloudflare 这条路上，什么仍然成立，什么不成立。**

- **保留 Noise。** Cloudflare 与服务器之间没有 TLS。而且，Cloudflare 自己能看到 TLS 所承载的全部数据。如果连接有 `[Noise]`，
  Cloudflare 只看到密封的字节。如果客户端固定了服务器的密钥，只有持有私钥的一方才能应答这个客户端。
- **名单里的地址不能证明这条连接是你的。** Cloudflare 的地址服务于 Cloudflare 的所有客户。任何人都可以把自己的名字指向你服务器的
  IP，并从名单上的地址不带 TLS 到达。因此，对这条路的信任不要多于直连那条。这样的访客仍然必须通过 Noise。在 IK 或 KK 下，
  访客没有可证明的密钥。Cloudflare 的 Authenticated Origin Pulls 在 Flexible 下不起作用。
- **服务器看到的是 Cloudflare 的地址**，不是客户端的地址。按地址的限制统计的是 Cloudflare，不是访客。访客的地址在升级请求的
  `CF-Connecting-IP` 头里。运行时读取升级请求只为取它的密钥。它不把这个头交给你的代码。
- **Cloudflare 会关闭空闲套接字，也会重启它自己的服务器。** 这会结束 WebSocket。在空闲的线路上，连接以它的
  [`[ReceiveTimeout]`](#connection-timeouts-transmittimeout-and-receivetimeout) 的三分之一为间隔发送 `Pulse_`。
  Cloudflare 没有给出空闲 WebSocket 的统一数值，有报告说是 100 秒。请把超时保持在 60 秒或更少。重启看起来和任何丢失的套接字
  一样：`[Resumable]` 连接重新拨号并继续。
- **到 Cloudflare 的线路可能很慢。** 如果它慢，对你自己的主机使用直连这条路，只对浏览器使用 Cloudflare。

**经由隧道的同样做法。** 使用 `cloudflared` 时，服务器没有给 Cloudflare 的公共端口。经隧道到达的一切都来自隧道的本地地址。
用这个地址做决定：

```java
server.chooseChain = address -> ( (InetSocketAddress)address ).getAddress( ).isLoopbackAddress( ) ? null : tls;
```

在隧道的配置里，服务是 `http://localhost:<port>`。你不需要 Cloudflare 地址列表，也不需要源规则。陌生的一方只能通过运行在
服务器本机上的进程从这条路到达。

**把 Cloudflare Worker 当服务器**时，以上一切都不需要。平台终结 TLS，连接的 `[Noise]` 在内层运行。

**其他终结器**的做法相同，例如 nginx、HAProxy 或云负载均衡器。它们的地址得到 `null`，其余所有地址得到 TLS。

**如果 Cloudflare 必须把 TLS 带到服务器**（Full 或 Full strict），对所有地址都返回 TLS 链：设置 `host.chain` 并去掉 `chooseChain`。

<a id="keeping-connections-through-reconnects"></a>
### 重连之间保持连接

同一个客户端用同一条链再次连接。每个套接字都有新的 TLS 握手和新的 Noise 握手。在握手之前，代码再次询问区域
“The keys of Noise”。客户端保留它的链，用于下一次 connect 和它自己的拨号，直到它得到另一条链。

链不改变其他任何东西。[`[Resumable]`](#keeping-a-session-across-a-lost-connection) 会话在套接字丢失时挂起，并在新套接字上继续。

<a id="multiplexing-under-a-chain"></a>
### 链之下的多路复用

[多路复用端口](#multiplexing)在任何链之下都能工作。指明连接的字节是各层之内的第一个字节。它位于第一个 WebSocket 帧中，
与其他字节一起密封。服务器先按地址选择链。然后它按这个字节选择连接。

| 运行时  | 客户端                                                     | 服务器                                                                     |
|:--------|:-----------------------------------------------------------|:---------------------------------------------------------------------------|
| Java    | `new Network.TCP.Client<>( name, newInternal, onFailure, engine, true )`，`WebSocket.Client` 同样；该字节是 `Internal.id()` | `host.internals = id -> …`                 |
| C#      | `new Network.TCP.Client<T>( name, newInternal, onFailure, bufferSize, true )`，`WebSocketClient<T>( …, mux: true )`；该字节是 `Internal.id` | `host.internals = id => …`                |
| Rust    | `mux::dialing( id, seat )`                                 | `mux::factory( pick, Event::REMOTE_CONNECT )`（`WEBSOCKET_REMOTE_CONNECT`） |
| C++     | `nw::mux::dialing( id, streams )`                          | `nw::mux::factory( pick, tcp::Event::REMOTE_CONNECT )`（`WEBSOCKET_REMOTE_CONNECT`） |
| C       | `adhoc·network·mux·dialing( id, seat )`                    | `adhoc·network·mux·factory( pick, …Event·REMOTE_CONNECT )`                  |
| Swift   | `org.unirail.Network.mux.dialing( id, seat )`              | `org.unirail.Network.mux.factory( pick, .REMOTE_CONNECT )`                  |
| Go      | `NewTCPClient( …, true )`，`NewWebSocketClient( …, true )`；该字节是 `Id()` | `NewTCPServer` 的 `internals`：`func( id int ) Connection.Internal`        |
| Dart    | `Options( mux: true )`；该字节是 `Internal.id`             | `Options( mux: true )`，`newInternal( ext, id )`                            |
| Python  | `TCP.Client( …, mux = id )`，`TCP.WebSocket.Client( …, mux = id )` | `TCP.Server( …, internals = { id: Channel.Connection } )`            |
| TypeScript | `new Network.WebSocketClient( ext => …, { mux: true } )`（Node），浏览器构造函数的最后一个实参；该字节是 `Internal.id` | `new Network.TcpServer( ( ext, id ) => …, { mux: true } )`，`new Network.WebSocketServer( … )` |

<a id="which-certificates-a-client-trusts"></a>
### 客户端信任哪些证书

默认情况下，客户端使用系统的根证书并检查主机名。在下面这些情况下，给出一个信任函数：

- 你自己的颁发机构为你的证书链签名；
- 你固定一张证书。

信任函数取代根证书。客户端仍然检查主机名。错误的证书会使 connect 失败。

<details>
<summary>各语言的信任函数</summary>

| 运行时  | 函数                                                                                             |
|:--------|:-------------------------------------------------------------------------------------------------|
| Java    | `Chain.trust = trustManager`；缺省为 JDK 的根证书                                                |
| C#      | `Chain.trust = certificates => …`；`X509Certificate2[]`，叶证书在前                              |
| Rust    | `chain::set_trust( Some( Arc::new( \|certs: &[&[u8]]\| … ) ) )`；DER，叶证书在前                 |
| C++     | `Chain::trust( []( std::span<const AdHoc::Bytes> shown ) { … } )`；DER，叶证书在前               |
| C       | `adhoc·network·Chain·trust( chain, fn, ctx )`，`…·trust_of_process( fn, ctx )`                   |
| Swift   | `C.trust = { der in … }`                                                                         |
| Go      | `Network.ChainTrust = pool`，`Network.ChainTrustFunc = func( certs []*x509.Certificate ) bool`   |
| Dart    | `Chain.trust = ( chain ) => …`；DER，叶证书在前                                                  |
| Python  | `TCP.Chain( ).tls( "h" ).trust( lambda der_list: … )`                                            |
| TypeScript | Node：`new Chain( ).tls( "h" ).trust( ( der, host ) => … )`，DER，叶证书在前。浏览器和 Worker：用平台自己的，`trust` 会拒绝 |

</details>

请在第一次连接之前设置信任函数。

目前，Rust、C、C++、Swift 和 Python 只在 Windows 上读取系统的根证书。在其他系统上，没有信任函数的客户端会拒绝所有服务器。Dart 在
Windows 上读取根证书，在 macOS 上通过 Security 框架读取，在 Linux 上通过系统的 OpenSSL 读取。

固定的一张证书给出与 Noise 密钥相同的信任：一把你事先知道的密钥，不需要询问任何机构。在属于你的两端之间，`[Noise]` 用一把
32 字节的密钥给出这种信任，没有需要续期的证书。只对没有 Noise 的 TLS 服务使用固定证书（[选择开启什么](#choosing-what-to-switch-on)）。

<a id="a-pack-sealed-on-its-own"></a>
### 单独密封的 pack

`Chain.Pack` 为一位读者密封一个缓冲区，并为任何读者签名。它不需要连接。把它用于你存储的数据，或经过不得读取它的主机传送的数据。
它的字节在所有语言中都相同。

```java
final var out = new Chain.Pack( ).pair( mySecret, theirPublic, "envelope" ).signedBy( signingSecret );
final int total = out.seal( buf, 0, length );         // 正文从 Chain.Pack.HEADER 起；out.size( length ) 给出它占多大空间
final var in = new Chain.Pack( ).pair( theirSecret, myPublic, "envelope" ).signerOf( signingPublic );
final int n = in.open( buf, 0, total );               // 负数 - 伪造
```

- `pair` 负责密封（X25519，然后 ChaCha20-Poly1305）。
- `signedBy` 负责签名，`signerOf` 负责检查签名（Ed25519ph）。签名针对正文的 SHA-512。结果，代码只读一遍正文。

密封和签名都可以省略。要得到签名用的密钥对，使用 `Crypto.ed25519KeyPair`。

在描述中，同样的密封是阶段 [`[Envelope]`](#built-in-stages---zstd-chacha20-envelope-and-noise)。pack 在传送途中被密封，你的代码只给出密钥。

<a id="buffers-and-what-a-chain-costs"></a>
### 缓冲区，以及链的代价

- **缓冲区大小**：256 字节或更大，记录大小不限。比缓冲区长的 pack 分片发送。
- **接收时不复制任何东西。** 代码在接收缓冲区中就地打开记录和帧。
- **中继**在链之下会复制它转发的数据。只有当没有任何层在接收缓冲区中打开记录时，它才不经复制地转发。
- **代价**：每条带 TLS 和 Noise 的连接约 3.7 KB 原生状态。连接关闭时，这份状态归还到池中。TLS 和帧叠在 Noise 之上时，
  接收速度约为纯 Noise 的一半。每次发送是一个缓冲区的一次写入。因此，更大的缓冲区带来更高的速度。

<a id="how-long-a-handshake-may-take"></a>
### 握手可以持续多久

服务器限制一条已接受的连接可用于握手的时间：TLS、Noise 和 WebSocket 的升级。结果，连接后保持沉默的对端只在这段时间内占用连接槽。

- 默认限制是 30 秒。零或负数表示不限制。
- 在服务器开始监听之前设置限制。
- 时间到时，`onFailure` 收到这个故障，连接关闭。
- 握手之后，连接的 [`[ReceiveTimeout]`](#connection-timeouts-transmittimeout-and-receivetimeout) 起作用。
- 没有握手的连接（没有 `[Noise]`、没有链的普通 TCP）没有这个限制，也不付出任何代价。

如果字节不可能是 TLS（例如发往 TLS 端口的普通 HTTP 请求），无论限制是多少，服务器都立即拒绝它们。

<details>
<summary>各语言的限制</summary>

| 运行时     | 限制，除非另有说明，单位为毫秒                               |
|:-----------|:-------------------------------------------------------------|
| Java       | `server.handshakeTimeout = 10_000;`                          |
| C#         | `server.handshakeTimeout = 10_000;`                          |
| Rust       | `server::Builder` 上的 `.handshake_timeout( 10_000 )`        |
| C++        | `tcp::server::Builder` 上的 `.handshake_timeout( 10'000 )`   |
| C          | `adhoc·network·TCP·server·Builder·handshake_timeout( &b, 10000 )` |
| Swift      | `T.Server.Builder` 上的 `.handshake_timeout( 10_000 )`       |
| Go         | 在 `Bind` 之前设置 `s.HandshakeTimeout = 10 * time.Second`   |
| Dart       | `server.handshakeTimeout = 10000;`                           |
| Python     | `TCP.Server( …, handshake_timeout = 10000 )`                 |
| TypeScript | Node 上 `server.handshakeTimeout = 10_000;`。Worker：由平台负责 |

</details>

慢线路需要更大的限制。经过糟糕线路的 TLS 握手可能需要几十秒。

<a id="failures"></a>
### 故障

- 这些错误会关闭连接：伪造或损坏的 TLS 记录、伪造的 Noise 记录、错误的 WebSocket 帧。流在第一个这样的错误处结束，
  `onFailure` 收到它。
- 这些错误会使握手失败：失败的证书、错误的密钥，或被区域“The key the far end proved”拒绝的密钥。connect 报告这个错误。
- 如果连接有 `[Noise]`，而它的区域“The keys of Noise”不给出密钥，运行时拒绝这条连接。它在任何字节以明文发出之前这样做。
  `onFailure` 收到原因。
- TLS 在关闭之前发送 `close_notify`。结果，对端能区分干净的结束与被切断。
- 长时间保持打开的 TLS 连接自动通过 KeyUpdate 更新密钥，双向都会。Go 和 Node 上的 TypeScript 会应答 KeyUpdate，但不会发起。
  它们的 TLS 没有发起它的调用。
- 如果代理拆分或合并 WebSocket 帧，或在片段之间插入控制帧，这不会改变任何东西。

**程序在 Windows 上崩溃或连不上：先在关闭 VPN 的情况下试一试这台电脑。** VPN、代理或杀毒软件可能把自己的库放进这台电脑上
每个使用网络的程序。有缺陷的库会让任何语言的程序出错。

<details>
<summary>如何删除 VPN 的 LSP</summary>

其中有些是通过 LSP（Winsock 分层服务提供程序）做到的。Windows 把 LSP 加载进每个打开套接字的程序，即使 VPN 没有运行也是如此。
这时关闭或退出 VPN 都没有用。删除它的 LSP。没有 LSP，VPN 仍然照常工作。

Astrill VPN 就是其中之一。它的 `ASProxy64.dll`（32 位程序为 `ASProxy.dll`）会让 Java、Python、Go、Node 以及其他语言的程序在打开第一个套接字时崩溃。
更新 Astrill 也没有用。要删除它的 LSP，运行脚本 `astrill-lsp-fix.ps1`。
这个文件位于生成代码的 `lib` 文件夹中，在 `adhoc-ban.sh` 旁边。这个文件在每种语言中都相同。

1. 在 PowerShell 中进入 `astrill-lsp-fix.ps1` 所在的文件夹。
2. 运行 `.\astrill-lsp-fix.ps1`。Windows 会要求管理员权限。
3. 关闭现在正在运行的程序，然后重新启动它们。

脚本从 Winsock 的 64 位目录和 32 位目录中删除 `ASProxy64.dll` 和 `ASProxy.dll` 的条目。之后 Windows 不再把这两个库加载进任何程序。
不需要重启 Windows，库文件仍留在磁盘上。要查看这些条目而不做任何更改，运行 `.\astrill-lsp-fix.ps1 -Check`。
安装或更新 Astrill 之后，再运行一次这个脚本。

Astrill 的菜单会删除同样的条目：

1. 在 Astrill 窗口中**按住 Ctrl + 点击**左上角的 ☰。不按 Ctrl，**Help** 菜单里没有 LSP 的菜单项。
2. **Help → LSP Uninstall**。
3. 重启电脑。

![按住 Ctrl 打开的 Astrill Help 菜单。其中的菜单项包括 LSP Install、LSP Uninstall 和 Hard excluded apps。](docs/img/astrill-lsp-uninstall.png)

要确认 LSP 已删除，运行 `netsh winsock show catalog | findstr /i asproxy`。如果它什么也不输出，LSP 已删除。

如果其他 VPN 的 LSP 让程序出错，执行以下步骤：

1. 以管理员身份打开命令提示符。
2. 运行 `netsh winsock reset`。
3. 重启电脑。

这个命令会删除所有 LSP，也包括其他程序的 LSP。不要手动删除或重命名该 LSP 的库。Winsock 目录仍然会指向它，这时程序就完全得不到套接字。

</details>

Rust 运行时可以防止 LSP 造成的崩溃。在 Windows 上，它在 Winsock 的基础提供程序上创建每个套接字，也就是目录中没有 LSP 时 Windows 使用的提供程序。
因此 Windows 不会把 LSP 加载进程序。当目录中有 LSP 时，运行时通过 Windows 的 DNS Client 服务获取名称的地址。

如果你的代码自己打开套接字，用 `network::sockets` 的 `socket`、`udp` 和 `dial` 创建它们。用 `network::names` 的 `resolve` 获取名称的地址。
即使只有一个套接字是你的代码用其他方式创建的，它也会加载 LSP，程序随后可能崩溃。

在 Windows 上，Rust 运行时会报告这类崩溃，程序不会悄无声息地结束。第一个 `Engine` 设置 `network::failure` 的 `catch_crashes()`。
要把程序的启动阶段也包括进来，在程序开始时调用 `catch_crashes()`。`catch_crashes()` 写出以下数据：

- 出错的是什么；
- 库及其中的偏移；
- 导致崩溃的调用。

它把这些数据写入程序旁边的 `<program>-crash.log`，否则写入 `%TEMP%`。它也把它们写到控制台。如果控制台只为这个程序打开，
控制台会等待 Enter。报告会指明崩溃是否发生在 LSP 中，并说明该怎么做。

<a id="differences-between-runtimes"></a>
### 运行时之间的差异

| 运行时     | 如何构建                                                                                                                                                                                           |
|:-----------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Java、C#、Rust、C、C++、Swift | 一切都经由基于 BoringSSL 的原生库 `adhoc-crypto`：加密算法、Noise、TLS、帧，每个缓冲区一次调用                                                                            |
| Python     | 位于 C 之上的一层                                                                                                                                                                                  |
| Dart       | 经 `dart:ffi` 建立在 `dart:io` 上，与上述相同。在浏览器中：TLS 属于平台，Noise 和 pack 使用它自己的 Dart 加密算法。Dart 中有 UDP 和阶段加密算法                                                  |
| Go         | `crypto/tls`、`crypto/ecdh`、`x/crypto`，不用 cgo，与原生库一样快。每条记录多一次复制。Go 会应答 KeyUpdate 但不发起。TLS 之下的写超时不可恢复                                                      |
| TypeScript | TLS 属于平台：Node 上是 `node:tls`，TCP 客户端和服务器用 `Network.node.ts`；浏览器中没有这类东西，`tls()` 和 `trust()` 会拒绝。Noise 和 pack 在自己的 WebAssembly 模块（`InTS/wasm`）上，只在有 `[Noise]` 或链要求时才编译 |

浏览器没有 TCP，也没有服务器。而且，它的接收不能拒绝字节：字节会堆积到 `maxPendingBytes`。浏览器自己管理 TLS 记录、
`close_notify`、KeyUpdate 和证书。Cloudflare Worker 只提供 WebSocket，也只拨 WebSocket。

原生库来自 [adhoc-crypto 的最新发布](https://github.com/AdHoc-Protocol/adhoc-crypto/releases/latest)。生成的构建文件在首次构建时
从那里获取它：

<details>
<summary>每种构建如何获取原生库</summary>

| 运行时 | 生成的文件 | 作用 |
|:--|:--|:--|
| C# | `Project.csproj` | 把 `AdHoc.Crypto.nupkg` 下载到 `obj/adhoc-crypto`；`dotnet build` 和 `dotnet publish` 会自行摆放原生库。你自己的项目所需的几行在 `Chain.cs` 的文件头中 |
| Java | `pom.xml`、`build.gradle`、`build.sbt` | 获取 `adhoc-crypto.jar` |
| C、C++、Python | `CMakeLists.txt` | `lib/adhoc_crypto.cmake` 下载当前平台的文件，并放到程序或模块 `_adhoc` 旁边 |
| Rust | `build.rs` | 用 `curl` 下载当前平台的文件，并放到程序旁边 |
| `dart:io` 上的 Dart | `hook/build.dart` | 下载当前平台的文件，或从 `lib/native/<rid>` 获取；SDK 会为 `dart run`、`dart test` 和 `dart build` 打包它 |
| Swift | `Package.swift` 写明地址 | SwiftPM 无法获取：请下载 `adhoc-crypto-<rid>.<ext>`，并以 `libadhoc-crypto-0.1.<ext>` 为名放到程序旁边 |

环境变量控制下载：

- `ADHOC_CRYPTO=off`：C、C++、Python 和 Rust 不下载任何内容。
- `ADHOC_CRYPTO_URL`：从另一个位置下载。
- `ADHOC_CRYPTO_NATIVE`：文件的完整路径。如果一种语言有这个变量，它优先。

没有链也没有 `[Noise]` 时，运行时不加载该库。在 C、C++、Python 和 Rust 中，下载失败只给出警告。

</details>

默认情况下，运行时不检查证书是否被吊销。这项检查会在握手期间访问网络。如果得不到关于某个证书的答复，该证书会失败。

要开启这项检查，在首次连接之前设置 `Chain` 的 `checkRevocation`。其他名字是：C++ 和 Python 中的 `check_revocation`，Rust 中的
`CHECK_REVOCATION`，C 中的 `adhoc·crypto·check_revocation`。这项检查的效果如下：

- C# 和 Java：在所有系统上。
- Dart：在 Windows、macOS 和 Linux 上。在 Linux 上，OpenSSL 不下载吊销证书的列表。把这些列表放在根证书旁边，否则所有证书都会失败。
- C、C++、Python、Rust 和 Swift：使用 Windows 的根证书时。这是它们唯一能读取的根证书。
- Go 和 TypeScript：没有这个开关，因为它们的 TLS 不做这项检查。由你自己的信任函数做决定。

---

<a id="behind-nat-waiting-at-a-relay"></a>
### 在 NAT 之后：在中继处等待

服务器可能位于家用路由器、手机网络或任何 NAT 之后。这样的服务器无法在自己的端口上接受连接，除非它前面的每个路由器都转发该端口。
有了 [AdHoc Relay](https://github.com/AdHoc-Protocol/AdHocRelay) 的中继，服务器不需要转发的端口。服务器在中继处等待它的客户端。
客户端像连接任何服务器一样，连接中继的地址和端口。客户端不需要任何特别的东西：没有代码，也没有设置。任何会拨 TCP 的程序都可以
作为客户端。

服务器把中继的主人给出的连接串交给 `bind`，放在地址的位置：

```text
Tr7kQ2xZp4Lm9sWd👉router.example.org:40000👉                       密钥、中继及其首个端口
Fx2pL8wNq7Rk3mZa🌐Rk8mP2qLx3Vb7NtY👉203.0.113.7:40000🌐40000👉      地址会变的中继：到它被记录的地方去读
👉relay.example.org                                               DNS 中的一个名字：它的 TXT 记录保存着连接串
```

`👉` 和 `🌐` 可以键入为 `>` 和 `@`。密钥是中继的口令、固定端口的密钥或某个用户的密钥。所有密钥都是同一种形式。服务器从不发送
密钥。它用 id 指代密钥，并用 HMAC-SHA256 证明它。

连接串也可以是 DNS 中的一个名字：`👉relay.example.org`（`>relay.example.org`）。它是开头的 `👉` 加一个名字，没有密钥。该名字的
TXT 记录保存着连接串，可以是上面任意一种形式。服务器在那里读取连接串并跟随它。服务器在等待期间会再次读取这条记录。结果，
改动这条记录就把服务器移到该名字现在指向的中继。你不需要发出新的连接串。

一条记录保存一个或多个条目，用逗号分隔。读取方使用第一个可用的条目。一个名字可以有多条记录。

你也可以给客户端同一个名字，代替 `relay:port`。客户端从那里读出一个 `relay:port` 条目并拨它。结果，客户端也跟随中继。

中继给服务器一个端口，服务器在那里与它的客户端会合。`where` 收到客户端要连接的地址和端口。把这个连接串交给客户端。服务器像对待
自己接受的连接一样，服务每个在那里会合的连接。各项限制、链、Noise 和多路复用都相同。服务器可以同时在自己的端口上监听，
并在多个中继处等待。中继的数量没有限制。

<details>
<summary>各语言的在中继处等待</summary>

| 运行时 | 在中继处等待 | 给客户端的连接串 | id |
|:--|:--|:--|:--|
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

`where` 和 `id` 可以省略。每当给客户端的连接串发生变化，运行时都会再次调用 `where`：中继搬了家，或给了另一个端口。如果 `where`
抛出异常，这个异常交给服务器的故障处理器，等待继续进行。

```csharp
// C#：服务器不在自己的任何端口上监听，它在中继处等待
var server = new Network.TCP.Server( "home", Channel.Connection.NewTCPConnection, Network.TCP.onFailurePrintConsole, 1 << 16, 0, null );
server.bind( "Tr7kQ2xZp4Lm9sWd👉router.example.org:40000👉", relay => Console.WriteLine( $"connect to {relay.point}:{relay.port}" ) );
```

```rust
// Rust
let relay = server.bind_relay("Tr7kQ2xZp4Lm9sWd👉router.example.org:40000👉", |relay| println!("connect to {relay}"), None)?;
```

服务器绑定端口、向它敲门，并从一个本地端口拨它。当中继或服务器自己的公网地址发生变化时，它重新绑定。多久做一次由中继告知服务器。
中继的 `close( )` 结束这次等待。服务器的 `deafen( )` 结束它在所有中继处的等待。已经会合的连接继续进行。

- ✓ 应该：保存中继的 id（8 字节），并在下次启动时把它交回去。这样，中继会给出同一个端口，客户端的连接串也依旧正确。
- ✓ 应该：在连接上加 `[Noise]`，让客户端证明服务器。中继原样转发字节，而不属于你的中继可能属于任何人。
- ✗ 不要：让服务器休眠。服务器休眠时，谁也放不进来。一分钟后，中继会把它的端口给别人。
- ✗ 不要：对中继的客户端信任按地址的限制。这些客户端全都来自中继的地址。
- ✗ 不要：在浏览器中在中继处等待。页面没有自己的 TCP。它是客户端，像任何客户端一样经由中继连接。

<a id="holding-the-port-and-a-program-that-is-no-server-of-the-runtime"></a>
#### 占住端口，以及非本运行时服务器的程序

服务器可以把它的端口交给某个人，并等待其同意。在此期间，服务器用 `relay.hold( true )` 占住端口。端口仍然归服务器，并保持关闭。
没有客户端在那里与服务器会合，客户端的连接串依旧正确。`relay.hold( false )` 让客户端重新进来，仍是同一个端口。

非本运行时服务器的程序使用 `wait`。这样的程序把每个连接交给它自己的某项服务，例如 SSH 或远程桌面。每个会合的连接交给 `took`，
对下一个连接的等待立即开始。

<details>
<summary>各语言的占住与等待</summary>

| 运行时 | 占住端口 | 当前是否占住 | 没有服务器时等待 |
|:--|:--|:--|:--|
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
// C#：每个在中继处会合的连接都交给程序的某项服务
var relay = Network.TCP.Server.Relay.Wait( "Fx2pL8wNq7Rk3mZa👉router.example.org:40000👉", r => Console.WriteLine( $"connect to {r}" ), socket => serve( socket ) );
```

<a id="directly-when-the-two-can"></a>
#### 两端能直连时，就直连

如果客户端也是本运行时的程序，流量不必经过中继。服务器带着一个令牌等待。令牌是客户端的连接串里已有的字节。客户端用同一个令牌
拨服务器。然后：

1. 每一侧找出自己可被触达的位置：经由中继处的 STUN、在它的 LAN 中、经由它的 IPv6。
2. 客户端经由中继呼叫服务器。
3. 两侧互相拨号：经由 IPv6、在它们的 LAN 中、在它们的公网地址上。

双方互相拨号，最多 2.5 秒（参数 `wait`）。如果在这段时间内没有建立直接连接，或者没有可拨号的目标，客户端就在中继处与服务器会合。

每个连接都以令牌开头，无论它经由哪条路到来。服务器取第一个带来令牌的连接。

<details>
<summary>各语言的直连拨号</summary>

| 运行时 | 服务器 | 客户端：一个套接字 | 客户端：其上的一次会话 |
|:--|:--|:--|:--|
| C#      | `host.bind( line, where, id, token )` | `Network.TCP.Server.Relay.Dial( host, port, token )` | `client.Connect( relay, port, token, timeout, cb )` |
| Java    | `host.bind( line, where, id, token )` | `Network.TCP.Server.Relay.dial( host, port, token )` | `client.connect( relay, port, token, timeout, cb )` |
| Rust    | `server.bind_relay( line, where_, id, Some( token ) )` | `relay::dial( host, port, token, wait, first )` | `client.connect_relay( relay, port, token, timeout, cb )` |
| C++     | `server.bind( line, where, id, token )` | `relay::dial( host, port, token )` | `client.connect_relay( relay, port, token, timeout, cb )` |
| C       | `…Server·bind_relay( …, token, token_n, &relay, &err )` | `adhoc·network·TCP·Relay·dial( host, port, token, n, wait_ms, first, &socket, &err )` | `adhoc·network·TCP·client·Client·connect_relay( &client, relay, n, port, token, n, timeout_ms, cb )` |
| Swift   | `server.bind( line, where_, id, token )` | `Relay.dial( host, port, token )` | `client.connect_relay( relay, port, token, timeout_ms, cb )` |
| Go      | `s.BindRelay( line, where, id, token )` | `Network.RelayDial( host, port, token, wait, first )` | `client.ConnectRelay( relay, port, token, timeout )` |
| Dart    | `NetworkIO.bindRelay( server, line, where, id, token )` | `Relay.Dial( host, port, token )` | 用 `NetworkIO.relayConnector( token )` 的 `Network.TCP_Client`，连到 `relay:port` |
| Python  | `server.bind_relay( line, where, id, token )` | `Server.Relay.dial( host, port, token )` | `client.connect_relay( relay, port, token, timeout_ms, cb )` |
| TypeScript, Node | `server.bind( line, where, id, token )` | `Relay.Dial( host, port, token )` | `client.connectRelay( relay, port, token, timeout )` |

</details>

```csharp
// C#：服务器，其令牌为它的客户端所知
server.bind( "Tr7kQ2xZp4Lm9sWd👉router.example.org:40000👉", relay => Console.WriteLine( $"connect to {relay.point}:{relay.port}" ), null, token );
// 客户端：能直连时就直连，否则经由中继
client.Connect( "router.example.org", 41933, token, 30_000, ( channel, error ) => { } );
```

- ✓ 应该：像给出地址那样，在客户端的连接串中给出令牌。每个持有这个连接串的客户端都能呼叫。中继只把呼叫发给用该令牌的密钥敲门的
  那个服务器。
- ✗ 不要：把令牌当作口令。它在每个连接开头以明文传送。连接的 Noise 证明谁是谁。
- ✗ 不要：指望页面能呼叫。浏览器没有 UDP。它经由中继连接，像任何客户端一样。

<a id="banning-an-address-for-a-time"></a>
### 按时间封禁地址

你的程序可以决定让一条连接背后的一方在一段时间内进不来。原因由你决定，例如：

- 接连失败的登录；
- 你认为是攻击的请求；
- 不说该端口协议的对端；
- 业务上的规则。

要封禁，在连接上做一次调用。这个调用在所有语言中都一样：

```text
connection.ban( seconds )
```

`ban` 是连接外部一侧（`External`）的函数。它只接受时间。其他所有值都从连接自身取得。在服务器上配置一次封禁：路由器监听的地址，
以及用来签名的令牌。

```text
server.ban = Ban( router, token )
```

封禁属于**路由器，而不是服务器**：

- 服务器用一个数据报把这条连接告诉路由器。
- 路由器查出这是谁的连接。然后，在你要求的时间内，它丢弃此后来自该地址的一切，所有端口都如此。之后，路由器忘掉这个地址。
  没有人解除封禁：它自己结束。

**服务器不指定要封禁谁。** 位于 NAT、中继或隧道之后的服务器并不总能看到对端的真实地址。路由器看得到：连接经过路由器，
它的连接表里保存着真实的来源。

服务器把它所指的连接告诉路由器，与服务器自己看到的完全一样。这些值是服务器自己的地址和端口，以及对端的地址和端口。路由器正是以
这个键保存这条连接。结果，路由器找到的要么是这一条连接，要么没有。只有当表中的来源是外部地址、不是它自己网络的地址时，它才封禁这个来源。

运行时自己不阻挡任何地址。它不保存地址集合，也不在 accept 时拒绝任何人。那是路由器的工作。路由器对所有端口同时完成它，服务器不付任何代价。

在你设置之前，封禁是关闭的。封禁是一种策略：同一个 NAT 地址后面可能有许多用户。

**在路由器上。** 文件 `adhoc-ban.sh` 位于每种语言生成代码的 `lib` 文件夹中，在它的网络代码旁边。各语言中是同一个文件。以 root
在路由器上运行它。它在路由器上安装以下内容：

- 元素会自行过期的 nftables 表；
- 听取服务器的监听器；
- 维持这两者的服务；
- 命令 `adhoc-ban`。

路由器是 OpenWrt 或任何带 nftables 的 Linux。它是服务器前面的机器，或者服务器自己的机器（如果那台机器拥有公网地址）。
在第二种情况下，由服务器自己机器的防火墙执行封禁：在这台机器上运行 `sudo sh adhoc-ban.sh install from=127.0.0.1`，
并把路由器 `127.0.0.1:8699` 交给服务器。

```text
ssh root@router 'cat > /tmp/adhoc-ban.sh && sh /tmp/adhoc-ban.sh install from=192.168.1.10' < lib/adhoc-ban.sh
```

`from` 是服务器的机器。监听器只听这台机器。脚本会打印一个 32 位十六进制数字的令牌。把同一个令牌交给服务器。之后，在路由器上使用
这些命令：

| 命令                             | 作用                                       |
|:---------------------------------|:-------------------------------------------|
| `adhoc-ban list`                 | 显示当前被封禁的地址，以及各自剩余的时间   |
| `adhoc-ban unban <address>`      | 在时间到之前重新放行一个地址               |
| `adhoc-ban ban <address> [s]`    | 手动封禁一个地址                           |
| `adhoc-ban status`               | 显示监听器是否在运行，以及封禁了多少地址   |
| `adhoc-ban uninstall`            | 从路由器上移除全部内容                     |

在带 LuCI 的 OpenWrt 上，页面 **Services → AdHoc Ban** 显示同一份列表。它有一个重新放行地址的按钮。

**`ban( seconds )` 做什么。** 它发出一个数据报，并且不等待：

- 它不阻塞任何 I/O 线程。
- 它不读取路由器的回答。
- 如果发送失败，它悄悄丢弃这个数据报。

它返回是否发出了数据报。在下面这些情况下，它返回 `false` 且什么都不做：

- 服务器没有设置 ban。
- 这条连接不是服务器的监听器接受的。例如，本端拨出了它，它在中继处与对端会合，或者它是隧道的一端。这样的连接没有经过路由器进来。
- `seconds` 小于 1。

一次封禁最长持续一小时。如果 `seconds` 更大，路由器把封禁缩短为 3600 秒。

它在关闭和故障的处理器中也可以使用，因为连接从 accept 起就以整数保存了它的四个值。

**服务器的设置**是 `ban`，类型为 `Ban`。它有这些成员：

- `router`：路由器上监听器的地址和 UDP 端口；
- `token`；
- `seconds` 和 `told`：用于运行时自己请求的封禁（见下文）。

**由运行时自己。** 如果设置中的 `seconds` 大于零，运行时会自己调用同一个 `ban`。默认值为零。运行时在只有它自己能看到的情况下这样做：
对端不说该端口的协议。这适用于服务器已接受、协议尚未开始的连接。随后，监听器 `told` 收到这条连接和原因，供你的日志使用：

| 原因           | 到来的东西                                                   |
|:---------------|:-------------------------------------------------------------|
| `NoHost`       | 多路复用端口上的第一个字节不指向该端口的任何连接             |
| `NotWebSocket` | WebSocket 端口上：不是 upgrade 的请求                        |
| `NotTls`       | TLS 端口上：不是 TLS 的字节，或对端未发 alert 就中断的握手   |
| `NoPage`       | 发送页面的 WebSocket 端口上：请求不存在的文件、损坏的请求，或 `GET` 和 `HEAD` 以外的方法 |

对于 `NoPage`，运行时仍然发送应答（`404`、`400` 或 `405`），故障处理器收不到它。只有 `told` 收到它
（→ [由 WebSocket 端口提供的浏览器应用页面](#the-page-of-a-browser-application-from-its-websocket-port)）。

- ✓ 应该：知道什么都没发送的连接不会被封禁。打开又关闭，或一直沉默到握手时间结束的连接，看起来就是在检查端口。
- ✓ 应该：相信你自己的地址是安全的。路由器只封禁外部的地址。它还接受一份永不封禁的地址列表（`install` 的 `never=`）。
- ✗ 不要：指望协议开始之后运行时还会请求封禁。对错误的帧、解析不了的 pack 或失败的 Noise 握手怎么处理，由你的程序决定。对端以
  alert 结束的 TLS 握手也是如此。为此使用 `ban`。
- ✗ 不要：等路由器。如果没有路由器在听，谁也不会被封禁，其他一切也不变。被封禁的地址在路由器上查看。故障照旧交给你的处理器。
  如果语言允许，故障以类型携带原因。

<details>
<summary>各语言的封禁调用</summary>

| 运行时              | 请求封禁                                            | 设置                                                        | 交给服务器                                                    |
|:-----------------|:------------------------------------------------|:----------------------------------------------------------|:---------------------------------------------------------|
| Java             | `ext.ban( seconds )`                            | `new Network.TCP.Ban( router, token, seconds, told )`     | `server.ban = ban`                                       |
| C#               | `ext.ban( seconds )`                            | `new Network.TCP.Ban( router, token, seconds, told )`     | `server.ban = ban`                                       |
| TypeScript, Node | `ext.ban( seconds )`                            | `new Network.Ban( "address:port", token, seconds, told )` | `server.ban = ban`                                       |
| Rust             | `ext.ban( seconds )`                            | `Ban::new( router, token ).seconds( n ).told( f )`        | `Builder::ban( ban )`                                    |
| Go               | `ext.Ban( seconds )`                            | `&Network.Ban{ Router, Token, Seconds, Told }`            | `server.Ban = ban`                                       |
| C++              | `ext.ban( seconds )`                            | `Network::Ban{ router, token, seconds, told }`            | `Builder::ban( ban )`                                    |
| C                | `adhoc·Connection·External·ban( ext, seconds )` | 结构体 `adhoc·network·Ban`                                | `adhoc·network·TCP·server·Builder·ban( &builder, &ban )` |
| Python           | `Server.ban( connection, seconds )`             | `Ban( "ip:port", token, seconds, told )`                  | `Server( …, ban = ban )`                                 |
| Swift            | `ext.ban( seconds )`                            | `Ban( router, ( hi, lo ), seconds, told )`                | `Builder.ban( ban )`                                     |
| Dart             | `ext.ban( seconds )`                            | `Ban( ( address: …, port: … ), token, seconds, told )`    | `server.ban = ban`                                       |

`ext` 是连接的外部一侧，各运行时以自己的方式给出。运行时的原因是 `Ban.Reason`（在 Rust、Go 和 Dart 中是 `BanReason`）。
TypeScript 和 Dart 没有 `NoHost`：在这些语言中，多路复用端口上的第一个字节交给你的代码。在 Python 中，生成的连接还不给出它的外部
一侧。因此，调用接受连接本身。`told` 收到一个带有自己的 `ban( seconds )` 的 `External`。

</details>

<details>
<summary>线路上的数据报</summary>

数据报为 55 字节，全是整数，每个都是高字节在前：
`token 16 | own address 16 | peer address 16 | own port 2 | peer port 2 | seconds 2 | protocol 1`。

- 地址总是 16 字节，即两个 64 位整数。IPv4 地址写成 IPv4 映射形式 `::ffff:a.b.c.d`。
- 全为零的本端地址表示服务器无法得知它自己的地址。这时路由器按其余三个值查找连接。
- protocol 为 `6` 表示 TCP，`17` 表示 UDP。
- 路由器封禁的时间最多一小时。它回答一个字节：如果地址在它的集合中，为 `1`。
- 路由器按包含 IPv6 地址的 /64 封禁该地址。

</details>

<a id="the-network-parts-in-lib-and-how-to-leave-them-out"></a>
### `lib` 中的网络部分，以及如何去掉它们

有连接的主机会在它的 `lib` 中得到那些只由你的代码调用的网络部分：TCP 服务器和客户端、WebSocket、TLS、AdHoc Relay、DNS、
封禁、服务器的限制和 UDP。你在程序运行时选择连接的连接串，并且常常从 DNS 读取它。因此，生成器无法知道你会使用哪些部分。
没有连接的主机一个部分也得不到。

主机的演示程序在注释中展示每个部分：如何开启它，以及如何调用它。

在 Rust、C 和 C++ 中，你可以去掉不使用的部分。默认所有部分都开启。

| 部分              | Rust feature | C 选项             | C++ 选项                |
|:------------------|:-------------|:-------------------|:------------------------|
| WebSocket         | `web_socket` | `ADHOC_WEB_SOCKET` | `ADHOC_WEB_SOCKET`      |
| TLS               | `tls`        | `ADHOC_TLS`        | 引擎的一部分            |
| AdHoc Relay       | `relay`      | `ADHOC_RELAY`      | `ADHOC_RELAY`           |
| DNS               | `dns`        | `ADHOC_DNS`        | `ADHOC_DNS`             |
| 封禁              | `ban`        | `ADHOC_BAN`        | `ADHOC_BAN`             |
| 服务器的限制      | `admission`  | `ADHOC_ADMISSION`  | `ADHOC_ADMISSION`       |
| UDP               | `udp`        | `ADHOC_UDP`        | `ADHOC_UDP`             |
| 电缆：串口或管道 | `wire` | `ADHOC_WIRE` | 一个头文件，不构建任何东西 |

- Rust：`cargo build --no-default-features --features "web_socket"`。`Cargo.toml` 中 `[features]` 的 `default` 列表位于一个
  region 中。下一次生成会保留你在那里的修改。`relay` 会连带开启 `web_socket` 和 `dns`。`web_socket` 会连带开启 `tls` 和 `dns`。
- C 和 C++：`cmake -S . -B build -DADHOC_UDP=OFF -DADHOC_RELAY=OFF`。这些是 `lib/CMakeLists.txt` 的选项。
  `ADHOC_RELAY` 会连带开启 `ADHOC_WEB_SOCKET` 和 `ADHOC_DNS`。
- 不要关闭生成的代码会调用的部分。例如，`[UDP]` 连接需要 UDP。如果你关闭了它，构建会失败。
- C++：`wss://` 和 UDP 需要原生加密库。如果主机的代码不加密任何东西，它的 `CMakeLists.txt` 中
  `include(lib/adhoc_crypto.cmake)` 和 `adhoc_crypto(<host>)` 这两行处于注释中。要使用它们，去掉注释符号。
- Swift 只在有操作系统的地方构建网络部分。Go 在 TinyGo 中也构建它们。在其他语言中，这些部分是运行时的一部分，
  没有什么可去掉的。

<a id="the-page-of-a-browser-application-from-its-websocket-port"></a>
### 由 WebSocket 端口提供的浏览器应用页面

浏览器应用有两个部分：它的页面和它的连接。页面是静态文件：HTML、脚本、样式、字体和图片。连接是页面向服务器回连的
WebSocket。通常由两个服务器完成这项工作：一个 Web 服务器提供文件，你的服务器提供 WebSocket。这意味着要维护两个端口和
两份配置。

运行时的 WebSocket 端口也可以发送页面。你的构建为页面所在的文件夹制作一个映像，服务器接受这个映像。这样，普通的 `GET`
或 `HEAD` 请求得到它指名的文件，而 WebSocket 升级照旧进行。一个端口和一个地址完成全部工作。用户在浏览器中打开这个地址，
页面到来，页面再连回同一个地址。你不需要 Web 服务器。

```text
bytes = WebSocket.Pages.image( folder, "/static/" )     你的构建：把这些字节写入文件，例如 pages.img
server.pages = WebSocket.Pages.of( "pages.img" )        你的服务器
```

这是能发送页面的最简单的 HTTP。它只做两件事：发送静态文件，以及升级 WebSocket。

- `image` 在你的构建中读取文件夹一次，并把所有应答放进一个字节块：映像。服务器在映像所在的地方读取它，不把映像的任何
  字节保存在 RAM 中。只有一张用于查找名字的小表位于 RAM 中。在计算机上，服务器把映像文件映射到内存中。在微控制器上，
  映像位于闪存的一个分区中，服务器就在那里读取它。请求无法得到映像中没有的文件（→ 下面的安全规则）。
- 每个应答都已在映像中准备好。一个请求的代价是一次查找和一次复制到发送缓冲区。运行时在接收缓冲区中请求所在的位置读取
  请求，不为它分配内存。因此，页面请求不会给垃圾回收器带来工作。
- 运行时不压缩任何东西。你的构建在文件旁边放一份压缩副本：`name.br`（brotli）和 `name.gz`（gzip）。运行时按原样发送
  浏览器接受的副本，brotli 优先。
- 没有空间存放原始文件的微控制器可以只保留 `name.gz`。这时映像中有页面 `name`，运行时把它的 gzip 副本发送给每个浏览器，
  即使浏览器没有表明它接受 gzip。
- 每个应答都会关闭它的连接。页面只获取一次它的文件。之后，页面的流量经过 WebSocket。

它发送什么：

| 请求 | 应答 |
|:--|:--|
| 对文件夹中某个文件的 `GET` 或 `HEAD` | `200`，该文件，或它的 `.br` 或 `.gz` 副本 |
| 以 `/` 结尾的名字 | 那个位置的 `index.html` |
| 带有该文件 ETag 的 `If-None-Match` | `304`：浏览器保留它的副本 |
| 不在文件夹中的名字 | `404` |
| `GET` 和 `HEAD` 以外的方法 | `405` |

- 以你给出的某个前缀（例如 `/static/`）开头的名字，必须带有其内容的哈希。打包工具就是这样命名它们的输出的。浏览器把这样的
  文件保留一年。对其他每个文件，浏览器都会再次询问，只要文件不变，就得到 `304`。
- 文件的 ETag 是文件的 SHA-1 的前 8 个字节（对于只有 gzip 副本的页面，取其 gzip 副本的 SHA-1）。
- 对页面的请求不打开会话：你的连接收不到 `OnOpen` 或 `OnClose`。
- 在带 `HTTP` 的多路复用端口上，只服务 `GET`（→ [多路复用端口上的 HTTP](#http-on-a-multiplexed-port)）。
- 没有 `pages` 时，不是升级的请求就是不说该端口协议的对端。封禁可以阻止它
  （→ [按时间封禁地址](#banning-an-address-for-a-time)）。

**安全。** 只有 `image` 读取文件夹，并且只在文件夹内部读取。服务器只打开映像：

- 请求不会访问磁盘。它的名字只是映像表中的一个键。运行时不把名字拼接到文件夹上，不对它做规范化，也不打开它。因此，
  `/../x`、`/static/../index.html`、`/%2e%2e/x`、`/..\x` 和 `/x%00.html` 什么也找不到，得到 `404`。
- `image` 不跟随链接。它跳过符号链接、联接点（junction）以及每个特殊条目，无论它们指向哪里。它跳过每个以点开头的名字，
  以及它下面的一切（`.git`、`.env`）。它跳过真实路径不在该文件夹中的条目。它打开文件时不跟随链接。
- 服务器按映像的长度检查映像中的每个数字。损坏的映像是一个错误，绝不会读到映像之外。
- 应答中不包含任何来自请求的内容。运行时不运行脚本，也不运行模板。每个应答都带有 `X-Content-Type-Options: nosniff`，
  因此浏览器不会猜测另一种类型。

**封禁请求不存在文件的对端。** 你的应用的浏览器只请求你的构建制作的文件。请求不存在的文件（`404`）、损坏的请求（`400`）
或其他方法（`405`）来自扫描器或攻击，例如请求 `/.env` 或 `/wp-login.php`。当你设置了服务器的封禁，并且它的 `seconds`
大于零时，运行时请求路由器以原因 `NoPage` 封禁那个对端。应答仍然会发送。这样的请求不是连接的故障，
因此故障处理器收不到它。封禁的 `told` 监听器收到原因 `NoPage`。
路由器只封禁公网地址，从不封禁你自己网络中的地址。自己拥有公网地址、前面没有路由器的服务器，使用它自己机器的防火墙：
把 `adhoc-ban.sh` 放到这台机器上（→ [按时间封禁地址](#banning-an-address-for-a-time)）。

因此，把页面请求的每个文件都放进文件夹。如果页面没有 `<link rel="icon">`，浏览器会请求 `/favicon.ico`：把这个文件放进
文件夹，或者链接图标。

它不是 Web 服务器。它没有 keep-alive、没有范围请求、没有目录列表、没有重定向、没有运行时压缩，也没有 HTTP/2。
如果你的网站需要其中之一，使用 Web 服务器。

在你的构建中制作压缩副本。质量 11 的 brotli 最小，但它很慢，所以只在构建中做一次。在一个 17 MB 的脚本包上：9 级 gzip
得到 3.4 MB，brotli 11 得到 2.1 MB。22 级 zstd 得到 2.3 MB，而每个接受 zstd 的浏览器也接受 brotli，因此 `.zst` 副本永远
不会被发送。TypeScript 写的页面：`npm run bundle` 制作它的脚本和脚本的 gzip 副本（→ [生成器为主机生成什么](#what-the-generator-produces-for-a-host)中的“页面合为一个文件”）。

各语言中：

| 运行时           | 制作映像（你的构建）                                                 | 接受映像（你的服务器）                                   | 交给服务器                                                |
|:-----------------|:--------------------------------------------------------------------|:--------------------------------------------------------|:----------------------------------------------------------|
| Java             | `Network.TCP.WebSocket.Pages.image( folder, "/static/" )`            | `Network.TCP.WebSocket.Pages.of( image )`               | `server.pages = pages`                                    |
| C#               | `Network.TCP.WebSocket.Pages.Image( folder, "/static/" )`            | `Network.TCP.WebSocket.Pages.Of( image )`               | `server.pages = pages`                                    |
| TypeScript, Node | `Network.WebSocketServer.Pages.image( folder, "/static/" )`          | `Network.WebSocketServer.Pages.of( image )`             | `server.pages = pages`                                    |
| Go               | `Network.WebSocketPagesImage( folder, "/static/" )`                  | `Network.NewWebSocketPages( image )`                    | `server.Pages.Store( pages )`                             |
| Rust             | `web_socket::Pages::image( folder, &["/static/"] )?`                 | `web_socket::Pages::of( image )?`、`Pages::of_bytes( flash )?` | `Builder::pages( pages )`，或 `server.set_pages( … )` |
| C++              | `TCP::web_socket::Pages::image( folder, "/static/" )`                | `TCP::web_socket::Pages::of( image )`、`Pages::of( span )` | `Builder::pages( pages )`，或 `server->set_pages( … )`  |
| C                | `adhoc·network·TCP·web_socket·Pages·image( folder, prefixes, n, &bytes )` | `adhoc·network·TCP·web_socket·Pages·of( image )`、`Pages·of_bytes( at, n )` | `adhoc·network·TCP·server·Builder·pages( &builder, pages )` |
| Swift            | `try T.WebSocket.Pages.image( folder, "/static/" )`                  | `try T.WebSocket.Pages.of( image )`                     | `Builder.pages( pages )`                                  |
| Dart             | `Network.TCP_WebSocket_Pages.image( folder, ["/static/"] )`          | `Network.TCP_WebSocket_Pages.of( image )`               | `server.pages = pages`                                    |
| Python           | `TCP.WebSocket.Pages.image( folder, "/static/" )`                    | `TCP.WebSocket.Pages.of( image )`                       | `TCP.Server( …, pages = pages )`                          |

`image` 给出映像的字节：把它们写入文件，或写入微控制器闪存的分区。`of` 接受该文件的路径。在微控制器上，把分区映射到内存中
（ESP32 上用 `esp_partition_mmap`），并把这块内存交给 `Pages·of_bytes`（C）、`Pages::of( span )`（C++）或
`Pages::of_bytes`（Rust）。Node 和 Dart 不能映射文件：在那里，服务器保持文件打开，并在请求到来时从文件中读取每个应答。
所有语言的映像都是相同的字节：构建用一种语言制作的映像，服务器可以用其他任何一种语言接受。

页面的 `files` 和 `bytes` 说明映像有多少个文件，以及它的应答使用多少字节。在 C 和 Swift 中，页面是构建器的一项设置：在服务器启动
之前设置它们。在其他运行时中，你也可以把新页面交给正在监听的服务器，例如在一次新的构建之后。在 Dart 中，关闭服务器不再使用的
页面：`pages.close( )`。

<a id="encryption-and-authentication"></a>
## 加密与认证

*每种语言的运行时库为保护连接、会话和单条消息提供的工具。对每种工具，说明它让你防范哪些参与方，以及如何按场景逐一开启它。
Noise 写在描述里（连接上的 `[Noise]`）。你的代码在一个生成区域中给出它的密钥。TLS 和 `Chain.Pack` 也由你的代码在主机监听或拨号时
选择。所有语言中所有成员的名称见[网络配置](#network-configurations)。*

字节从头到尾都是二进制。运行时密封你的 pack 序列化进去的缓冲区。它在接收缓冲区中原地打开收到的字节。没有文本格式，也不拷贝进
对象。加密不为每条连接准备自己的缓冲区。

<a id="what-the-runtime-brings"></a>
### 运行时提供什么

| 工具                                   | 由什么构成                                                  | 保护什么                                                              | 用什么开启                                                                |
|:---------------------------------------|:------------------------------------------------------------|:----------------------------------------------------------------------|:--------------------------------------------------------------------------|
| **TLS 1.3**                            | [TLS 1.3，RFC 8446](https://www.rfc-editor.org/rfc/rfc8446)，基于 [BoringSSL](https://boringssl.googlesource.com/boringssl/)（Go：[`crypto/tls`](https://pkg.go.dev/crypto/tls)；TypeScript：平台自带，Node 上是 [`node:tls`](https://nodejs.org/api/tls.html)） | 套接字，直到终结 TLS 的一方。服务器由证书证明。                        | 客户端：`wss://`、`Chain.tls(host, alpn)`、`connectTls(…)`。服务器：`Chain.tlsServer(pem, pem)` |
| **连接上的 Noise**：NK、IK、XX、KK     | [Noise 协议框架，第 34 版](https://noiseprotocol.org/noise.html)：[X25519](https://www.rfc-editor.org/rfc/rfc7748)、[ChaCha20-Poly1305](https://www.rfc-editor.org/rfc/rfc8439)、[SHA-256](https://csrc.nist.gov/pubs/fips/180-4/upd1/final)（`Noise_*_25519_ChaChaPoly_SHA256`）。见 [Noise 的内部](#inside-noise)。 | 整条连接端到端，也穿过 TLS 终结器。每一方由密钥证明。   | 描述中连接上的 `[Noise]`，以及区域“The keys of Noise”                    |
| **UDP 上的 Noise**                     | 同上。Noise 就地密封每个数据报的载荷。                      | 每个数据报。Noise 丢弃伪造、损坏和重放的数据报。                       | `[UDP]` 连接上用 NK、IK 或 KK 的 `[Noise]`                                |
| **隧道内的 Noise**                     | 同上，在虚拟连接的帧内部                                    | 穿过中继的对话。中继转发它们既读不了也改不了的记录。                   | `VirtuallyConnects` 上的 `[Noise]`，以及区域“The keys of Noise of the tunnel” |
| **`[ChaCha20]` 阶段**                  | [ChaCha20，RFC 8439](https://www.rfc-editor.org/rfc/rfc8439)，无标签 | pack、字段或流的内容，使用你事先设定的密钥。只有机密性。      | 描述中的一个特性，以及会话或隧道的密钥环中的密钥                          |
| **`Chain.Pack`**                       | [X25519](https://www.rfc-editor.org/rfc/rfc7748)、[HKDF](https://www.rfc-editor.org/rfc/rfc5869)、[ChaCha20-Poly1305](https://www.rfc-editor.org/rfc/rfc8439)、[Ed25519ph](https://www.rfc-editor.org/rfc/rfc8032#section-5.1) | 一个缓冲区，无需连接：在存储中、在队列中，或由任何主机携带 | 你的代码：`pair`、`signedBy`、`signerOf`、`seal`、`open`                  |
| **密钥**                               | `X25519.keyPair`、`Crypto.ed25519KeyPair`                   | -                                                                      | 你的代码，一次性                                                          |

<details>
<summary>各标准及其官方出处</summary>

这些是各工具的标准，每个都附有指向官方出处的链接：

| 标准                                                                                                  | 它定义了什么                                         | AdHoc 在哪里使用                                                     |
|:------------------------------------------------------------------------------------------------------|:-----------------------------------------------------|:---------------------------------------------------------------------|
| [TLS 1.3，RFC 8446](https://www.rfc-editor.org/rfc/rfc8446)                                          | TLS 协议：握手、记录、KeyUpdate、`close_notify`      | `wss://`、`Chain.tls`、`Chain.tlsServer`、`connectTls`               |
| [Noise 协议框架，第 34 版](https://noiseprotocol.org/noise.html)                                     | 握手模式、令牌、握手的处理规则                       | 连接上、UDP 上、隧道内的 Noise                                       |
| [X25519，RFC 7748](https://www.rfc-editor.org/rfc/rfc7748)                                           | Curve25519 上的 Diffie-Hellman（DH），32 字节密钥    | Noise 的每次 DH、`X25519.keyPair`、`Chain.Pack` 的密钥对             |
| [ChaCha20 与 Poly1305，RFC 8439](https://www.rfc-editor.org/rfc/rfc8439)                             | 加密算法，以及带 16 字节标签的加密算法               | Noise 的记录和数据报、`Chain.Pack`、`[ChaCha20]` 阶段                |
| [SHA-256，FIPS 180-4](https://csrc.nist.gov/pubs/fips/180-4/upd1/final)、[HMAC，RFC 2104](https://www.rfc-editor.org/rfc/rfc2104)、[HKDF，RFC 5869](https://www.rfc-editor.org/rfc/rfc5869) | 哈希、基于哈希的 MAC、密钥推导 | Noise 的哈希和所有密钥，以及 `Chain.Pack` 中一对的密钥 |
| [Ed25519ph，RFC 8032](https://www.rfc-editor.org/rfc/rfc8032#section-5.1)                            | 签名                                                 | `Chain.Pack`：`signedBy`、`signerOf`、`Crypto.ed25519KeyPair`        |
| [WebSocket，RFC 6455](https://www.rfc-editor.org/rfc/rfc6455)                                        | 升级握手、帧、客户端的掩码                           | WebSocket 传输层，在 TLS 之下和之上                                  |

</details>

所有工具在所有语言中都有，线上的字节在所有语言中也相同。例如，TypeScript 的 Noise 客户端可以连接 Rust 的 Noise 服务器。不使用
其中任何工具的主机从不加载加密库。

![一个示例系统。浏览器经 wss:// 穿过 Cloudflare 连接到边缘服务器，内层是 Noise。应用经 TCP 连接，带 Noise。设备经 UDP 连接，带 Noise NK。边缘服务器用 Noise KK 连接到后端。一条隧道从设备穿过边缘服务器到达后端，内层是 Noise。后端仅用 TLS 连接到合作方的 API。后端用 Chain.Pack 为审计方密封一条消息，两者之间的存储无法读取它。](docs/img/dev-28-tools-map.zh-CN.svg)

<a id="who-sees-what"></a>
### 谁能看到什么

各层从线路往上叠放。每一层都在不同的参与方之间密封：

![从左到右五个参与方：客户端、线路、TLS 终结器、中继主机和远端主机。TLS 从客户端延伸到终结器。Noise 从客户端穿过终结器到达中继，再到下一跳。隧道内的 Noise 从一端延伸到另一端。一张表格列出五种配置：纯 TCP、TLS、Noise、TLS 加 Noise，以及隧道内也有 Noise。对每种配置，它列出线路、终结器和中继是全部可读，还是只看到密封的字节。](docs/img/dev-28-who-reads.zh-CN.svg)

下表列出每种配置下每个参与方能做什么。它也列出图中没有画出的攻击：

| 谁                                                       | 纯 TCP   | TLS                | Noise                          | TLS + Noise        |
|:---------------------------------------------------------|:---------|:-------------------|:-------------------------------|:-------------------|
| 线路上读取数据的人（Wi-Fi、运营商）                      | 全部可读 | 已密封             | 已密封                         | 已密封             |
| 线路上改动字节或冒充服务器的人                           | 能       | 不能：有证书       | 不能：有固定的密钥             | 不能               |
| TLS 终结器：Cloudflare、nginx、负载均衡器                | 全部可读 | **全部可读**       | 已密封                         | 已密封             |
| 虚拟连接两端之间的中继主机                               | 全部可读 | 全部可读           | 全部可读，除非隧道内运行 Noise | 同左               |
| 事后盗得服务器私钥、又录下了流量的人                     | -        | 打不开             | 打不开                         | 打不开             |
| 此刻持有服务器私钥的人                                   | -        | 能冒充服务器       | 能冒充服务器                   | 能冒充服务器       |

每次握手都生成一次性密钥。因此，事后被盗的私钥打不开此前录下的流量。这就是前向保密。TLS 和所有 Noise 模式都具备它。
`Chain.Pack` 是例外，因为它没有握手。见[为一个读者密封的消息](#a-message-sealed-for-one-reader)。

没有哪种配置能隐藏以下信息：

- 地址和端口，
- 时间，
- 大约发送了多少数据。

在 TLS 下，证书的主机名以明文传输。在多路复用端口上，TLS 把第一个字节与其余字节一起加密。没有 TLS 时，这个字节以明文传输：
`[Noise]` 握手在它之后才开始（见[被多路复用套接字的首字节](#the-first-byte-of-a-multiplexed-socket)）。

<a id="noise-in-the-description"></a>
### 描述中的 Noise

Noise 是连接链的一个阶段。你把它写在描述中连接的接口上。它总是最后一个阶段：

```csharp
[Noise]                                                        // XX：两端事先都不认识对方
interface PeerLink : Connects<Participant, Participant> { /* … */ }

[Zstd, Noise(NoiseAttribute.Pattern.KK)]                       // 先压缩，再密封；两端互相认识
interface EdgeToBackend : Connects<Edge, Backend> { /* … */ }

[Noise(NoiseAttribute.Pattern.IK, NoiseAttribute.Pattern.KK)]  // 两种模式：区域为每条连接选择一种
interface DeviceLink : Connects<Device, Edge> { /* … */ }
```

- **位置：** `Connects<L, R>` 上（TCP、WebSocket、UDP），以及 `VirtuallyConnects<L, R, PATH>` 上（pack 隧道，端到端）。
  在 `[UDP]` 连接上只能用 NK、IK 或 KK，因为握手搭乘前两个数据报。
- **谁先开始：** 拨号的一端写出握手的第一条消息，接受的一端应答。在隧道中，打开隧道的一端先开始。
- **一个加密算法：** `[Noise]` 自己用 ChaCha20-Poly1305 加密。不要在它旁边写 `[ChaCha20]` 或 `[Envelope]`。不要在经过该连接的
  pack 或字段上写 `[ChaCha20]`。那会对该 pack 或字段第二次加密。
- **带 `[Resumable]` 时：** `[Noise]` 留在连接上，链的其他阶段落到各 pack 上。
- **TLS 留在代码里**（`wss://`、`Chain.tls`、`chooseChain`）。Noise 在 TLS 之内。
- **没有密钥，就没有连接。** 如果 `[Noise]` 连接的区域不给出密钥，连接就被拒绝。它的任何字节都不会以明文发出。带 `[Noise]` 的
  连接没有不带 Noise 的模式。

<details>
<summary>agent 的错误消息</summary>

| 你写的                                                        | AdHocAgent 停止并给出                                                                                         |
|:--------------------------------------------------------------|:---------------------------------------------------------------------------------------------------------|
| 连接上的 `[Noise, Zstd]`                                      | “… has stages after the Noise …: Noise is the last stage, at the wire end … Write it last: [..., Noise].” |
| `[UDP]` 连接上的 `[Noise]`（XX）                              | “The Noise … on the [UDP] connection … takes the pattern XX … Choose NK, IK or KK: [Noise(NoiseAttribute.Pattern.IK)].” |
| `[ChaCha20, Noise]`                                           | “… has two ciphers: 'Noise' … and 'ChaCha20' … Choose one of the two: [..., ChaCha20] - the keys set up in advance, or [..., Noise] - the keys agreed.” |
| 经过 `[Noise]` 的 pack 或字段上的 `[ChaCha20]`                | “The pack … goes over the connection … encrypted by Noise ( [Noise] of its chain ): [ChaCha20] on it ciphers it a second time … remove [ChaCha20] …” |
| 不是连接的接口上的 `[Noise]`                                     | “The Noise … is on …: Noise encrypts the stream of a connection, its handshake first … A pack or a field has no handshake of its own.” |
| 字节隧道上的 `[Noise]`                                        | “The Noise … is on the tunnel of bytes …: its bytes go as the code gives them, with no session to make a handshake in. …” |

</details>

<a id="the-keys-of-noise"></a>
### Noise 的密钥

握手的静态密钥由你的代码给出。每台主机生成的连接都有区域“The keys of Noise”。每当连接得到一个套接字（accept、connect、
reconnect）时，运行时都在握手之前调用这个区域。区域能看到连接（它的地址、它的套接字），并返回密钥。默认情况下，区域不返回
任何密钥，连接就被拒绝。

| 连接的 `[Noise]`            | 区域返回，Java                                                        | 区域返回，Rust                                                |
|:----------------------------|:----------------------------------------------------------------------|:--------------------------------------------------------------|
| 一种模式                    | `new byte[][]{ secret, peer }`                                        | `Some( ( secret, peer ) )`                                    |
| 多种模式                    | `new Object[]{ org.unirail.Noise.NK.PATTERN_IK, secret, peer }`       | `Some( ( crate::lib::noise::PATTERN_IK, secret, peer ) )`     |
| 没有密钥：拒绝              | `null`                                                                | `None`                                                        |

`secret` 是本端的 X25519 私钥。`peer` 是远端的公钥。每个密钥 32 字节。其他语言用各自的类型返回同样的值。在 TypeScript 和 Dart
中，`undefined` 拒绝连接。

在 Python 中，这些区域就是 C 代码的区域，位于 `gen/<connection>/Connection.c`。Python 没有用于这些密钥的自有 API。

在所有语言的生成代码中，区域“The keys of Noise”位于连接的函数 `noise_keys` 中。区域“The key the far end proved”位于
`noise_peer` 中，区域“A socket without Noise”（见下文）位于 `noise_off` 中。下面的图使用这些函数名称。`#endregion >` 之后的
文字（例如 `ÿÿ.NoiseKeys`）是该区域的 UID。

模式决定每一端给出哪个密钥：

| 模式    | 拨号的一端                                            | 接受的一端           |
|:--------|:------------------------------------------------------|:---------------------|
| NK      | `peer`：它所拨的那一端的公钥                          | `secret`             |
| IK      | 两者：它的 `secret` 和远端的公钥                      | `secret`             |
| XX      | `secret`                                              | `secret`             |
| KK      | 两者                                                  | 两者                 |

运行时不读取某一端不使用的密钥。因此，既拨号又接受该连接的主机给出两个密钥。

<details>
<summary>示例：从文件读取密钥，用 Java 和 Rust</summary>

```java
// Java，你的代码：密钥，启动时从只有本主机用户能读的文件中读取一次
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
// Java，Edge 生成的 EdgeToBackend.Connection：KK，两个密钥
//#region > The keys of Noise
    return new byte[][]{ Keys.SECRET, Keys.BACKEND_PUBLIC };
//#endregion > ÿÿ.NoiseKeys
```

```rust
// Rust，你的代码
pub static SECRET: LazyLock<[u8; 32]> = LazyLock::new( || read( "EDGE_SECRET_FILE" ) );
pub static BACKEND_PUBLIC: LazyLock<[u8; 32]> = LazyLock::new( || read( "BACKEND_PUBLIC_FILE" ) );

fn read( variable: &str ) -> [u8; 32] {
    let path = std::env::var( variable ).expect( variable );
    std::fs::read( path ).expect( variable ).try_into( ).expect( "an X25519 key of 32 bytes" )
}
```

```rust
// Rust，生成的 gen/edge_to_backend/connection.rs：同一个区域
//#region > The keys of Noise
            Some( ( *keys::SECRET, *keys::BACKEND_PUBLIC ) )
//#endregion > ÿÿ.NoiseKeys
```

</details>

**多种模式。** 用 `[Noise(NoiseAttribute.Pattern.IK, NoiseAttribute.Pattern.KK)]` 时，区域为每条连接选择模式。它根据两端在握手
之前都知道的数据来选择，例如地址或端口。对同一条连接，两端必须给出同一种模式。`[Noise]` 中没有的模式会使连接被拒绝。

```java
// Java，边缘服务器：本地网络的主机事先已得到密钥，其余主机证明自己的密钥
//#region > The keys of Noise
    return Lan.contains( ext )
           ? new Object[]{ org.unirail.Noise.NK.PATTERN_KK, Keys.SECRET, Lan.publicKeyOf( ext ) }
           : new Object[]{ org.unirail.Noise.NK.PATTERN_IK, Keys.SECRET, null };
//#endregion > ÿÿ.NoiseKeys
```

**远端证明的密钥。** 用 XX 和 IK 时，一端从握手中得到远端的密钥。区域“The key the far end proved”在任何 pack 发出之前检查这个
密钥。如果区域返回 `false`，握手失败，连接结束。

- 用 IK 时，接受的一端得到密钥。用 XX 时，两端都得到它。NK 和 KK 没有这个区域。
- 默认情况下，区域接受所有密钥。如果区域不检查密钥，途中的任何一方都可以站在中间。这时它分别与两端各做一次握手。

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

握手之后，已证明的密钥是连接的 `peerKey`
（[拨号与监听，逐语言](#dialing-and-listening-language-by-language)）。

**不带 Noise 的套接字。** 一台主机可能经由两条路得到同一条连接：

- 直接来自互联网，这时由 Noise 保护它，
- 经由一个已经加密它的组件（Cloudflare 隧道、VPN），这时第二次加密只会增加开销。

对每个套接字，运行时都先调用区域“A socket without Noise”（函数 `noise_off`），然后才调用“The keys of Noise”。如果区域返回
`true`，这个套接字以明文传输。运行时不为它创建 Noise 状态，也不调用“The keys of Noise”。默认情况下，区域返回 `false`：所有
套接字都被加密，而不给出密钥的“The keys of Noise”仍然拒绝连接。

给每条路一个自己的端口。接受的一端按套接字的端口决定。这个端口是它自己套接字上的事实，而不是根据地址作出的猜测。拨号的一端
按它所拨的地址决定。

<details>
<summary>各语言的本端地址</summary>

| 语言       | 套接字本端的地址                                                                |
|:-----------|:--------------------------------------------------------------------------------|
| Java       | `ext.local()`：`InetSocketAddress`，没有套接字时为 `null`                       |
| C#         | `ext.local()`：`IPEndPoint`，没有套接字时为 `null`                              |
| TypeScript | `ext.local?.()`：`{ address, port }`。Node 提供它，浏览器不提供。               |
| Dart       | `ext.local()`：`( address, port )`                                              |
| Go         | `Connection.Local( ext )`：`net.Addr`                                           |
| Rust       | `ext.local()`：`Option<SocketAddr>`                                             |
| Swift      | `ext.local()`：`std.net.SocketAddr?`                                            |
| C++        | `ext->local()`：`std::optional< mio::Address >`                                 |
| C          | `adhoc·network·TCP·external_connection·ExternalConnection·local( ext, &at )`    |

</details>

```java
// Java，服务器：8443 直接从互联网接收客户端，带 Noise；8691 - 本机上的隧道守护进程，它自己加密
//#region > A socket without Noise
    final InetSocketAddress at = ext.local();
    return at != null && at.getPort() == 8691;
//#endregion > ÿÿ.NoiseOff
```

```rust
// Rust，同上
//#region > A socket without Noise
        ext.local( ).is_some_and( | at | at.port( ) == 8691 )
//#endregion > ÿÿ.NoiseOff
```

套接字的两端必须作出相同的决定：拨这个不带 Noise 端口的一端也返回 `true`。如果套接字只有一端使用 Noise，这个套接字在最初的
几个字节就会失败。远端读到它预料之外的字节。

- ✗ 把密钥作为字节写进区域：它们会进入你的仓库。
- ✓ 从只有该主机用户能读的文件、环境变量或密钥存储中读取密钥。
- ✗ 保留生成时的区域“The keys of Noise”：所有连接都会被拒绝。
- ✓ 按上表的形式返回本端的密钥。
- ✗ 用 XX，却让“The key the far end proved”接受所有密钥，之后也不检查。
- ✓ 在这个区域中检查密钥，或由登录凭 `peerKey` 决定。
- ✗ 按远端的地址选择不带 Noise 的套接字。隧道守护进程和它所在机器上的所有其他程序都来自同一个地址。
- ✓ 给不带 Noise 的那条路一个单独的端口，只对加密它的组件开放。如果隧道守护进程在同一台机器上，把这个端口绑定到
  `127.0.0.1`。

隧道有自己的同样两个区域：

- “The keys of Noise of the tunnel”，
- “The key the far end of the tunnel proved”。

见[隧道上的变换链](#transform-chains-over-a-tunnel)。

<a id="keys-what-to-make-and-where-to-keep-them"></a>
### 密钥：生成什么，存放在哪里

| 密钥                         | 大小                 | 谁持有私钥     | 谁拿到公钥                         | 由什么生成                                   |
|:-----------------------------|:---------------------|:---------------|:-----------------------------------|:---------------------------------------------|
| 主机的 Noise 密钥（X25519）  | 私钥 32，公钥 32     | 它所代表的主机 | 每个固定它的一端。它不是秘密。     | `X25519.keyPair(secret, pub)`                |
| 客户端的 Noise 密钥          | 私钥 32，公钥 32     | 客户端         | 服务器，用于 KK。IK 和 XX 证明它。     | 同上                                     |
| 签名密钥（Ed25519）          | 私钥 64，公钥 32     | 作者           | 每个要校验的读者                   | `Crypto.ed25519KeyPair(secret, pub, null)`   |
| TLS 证书                     | PEM 证书链和私钥     | 服务器         | 所有人，经由 TLS 握手              | 证书颁发机构                                 |

用你自己的一个小程序一次性生成密钥对，并把两半分开保存：

```java
// Java：一次性，在你信任的机器上
byte[] secret = new byte[X25519.KEY], pub = new byte[X25519.KEY];
X25519.keyPair(secret, pub);
Files.write(Path.of("edge.secret"), secret);   // 只有边缘服务器读取它
Files.write(Path.of("edge.pub"), pub);         // 放进每个客户端：它不是秘密
```

主机在启动时读取它的私钥，并在区域“The keys of Noise”中给出（[Noise 的密钥](#the-keys-of-noise)）。

- ✗ 把密钥对写进区域或源文件：它就在你的仓库里了。
- ✗ 私钥出现在源代码、仓库、容器镜像或日志中。
- ✓ 私钥来自只有服务器用户能读的文件、环境变量或密钥存储。
- ✓ 每台独立的服务器都用新的密钥对。
- ✓ 公钥放在客户端的代码或配置中：读到它的人只能连接。这个人不能冒充服务器。

**为服务器换新密钥。** 客户端固定一个密钥。因此，如果服务器在 NK 下更换密钥，所有没有更新的客户端都连不上。有两种办法，都使用
区域：

![两条时间线。第一，暂时开两个监听：端口 7000 保留旧密钥，端口 7001 启用新密钥。已更新的客户端拨 7001。旧客户端都离开后，端口 7000 关闭。第二，客户端同时认两个密钥：连接运行 Noise XX，服务器先给出旧私钥，然后给出新私钥。在更换之前已更新的客户端在区域“The key the far end proved”中接受这两个密钥。它们在更换前后都能连接。](docs/img/dev-28-key-rotation.zh-CN.svg)

| 办法                     | 服务器                                                           | 客户端                                                                      |
|:-------------------------|:-----------------------------------------------------------------|:----------------------------------------------------------------------------|
| 暂时开两个监听           | 它的区域“The keys of Noise”对来到旧端口的连接给出旧私钥，对来到新端口的连接给出新私钥 | 更新后的客户端拨新端口。旧客户端都离开后，旧端口关闭。   |
| 客户端同时认两个密钥     | 连接上的 `[Noise]`（XX）。它的区域先给出旧私钥，再给出新私钥。它的“The key the far end proved”像 NK 那样放行所有客户端，由登录决定。或者由该区域检查客户端的密钥。 | 它的“The key the far end proved”接受旧密钥和新密钥 |

```java
// Java，客户端：服务器更换密钥期间，已证明密钥的区域
//#region > The key the far end proved
    return Arrays.equals( key, Keys.EDGE_OLD ) || Arrays.equals( key, Keys.EDGE_NEW );
//#endregion > ÿÿ.NoisePeer
```

如果密钥泄露，立即更换它。仍固定旧密钥的客户端在更换之后连不上。这正是更换的目的。

<a id="choosing-what-to-switch-on"></a>
### 选择开启什么

TLS（HTTPS 的加密）和 Noise 做的是同一件事。一次握手商定一次性密钥，然后密封每一条记录。区别在于由谁为对端的密钥担保：

- **双方事先没有见过面时用 TLS**，信任取自第三方。[证书颁发机构](https://www.rfc-editor.org/rfc/rfc5280)签发一张证书，把服务器
  的密钥与一个域名绑定，客户端信任这家机构。例如：浏览器与网站，你的客户端与别人的 API。
- **两端都属于你时用 Noise**，密钥由你自己分发。服务器的公钥在客户端里，或者随客户端所拨的地址一起给出。这样你就不用签发和
  续期证书。连接时，两端不商定版本或加密算法。

|                              | TLS                                  | Noise                                                                                   |
|:-----------------------------|:-------------------------------------|:----------------------------------------------------------------------------------------|
| 谁说明这把密钥属于服务器     | 证书颁发机构，凭签发给域名的证书     | 你：客户端事先持有公钥（NK、IK、KK），或由你的代码对对端已证明的密钥做决定（XX）         |
| 你需要维护什么               | 域名、证书及其续期                   | 一个密钥对，两半各 32 字节                                                              |
| 两端在连接时商定什么         | 版本和加密算法                       | 什么都不用：两端在连接之前就知道模式和加密算法                                          |
| 客户端是谁                   | 未知：登录稍后在连接内部进行         | 用 NK 时相同。用 IK、XX 和 KK 时，客户端的密钥证明它。                                  |

区别在于信任模型，而不在于密码学。固定一张证书的 TLS
（[客户端信任哪些证书](#which-certificates-a-client-trusts)）与 Noise 的信任方式相同。客户端在连接之前就知道一把密钥，不询问任何
机构。但 TLS 需要更多的配置和维护工作：证书、证书上的名称、证书的有效期。

两者也可以一起用。在浏览器、代理或 CDN 需要 TLS 的地方，在外层用 TLS。在内层用 Noise 保护你的数据。

- ✗ 为你自己的两个服务准备域名、证书，并为证书续期。
- ✓ `[Noise(NoiseAttribute.Pattern.KK)]`：每一端一个密钥对。
- ✗ 对不属于你的网站或 API 使用 `[Noise]`：它没有 Noise，也没有你的密钥。
- ✓ 那条连接只用 TLS，按名称检查证书。

按以下顺序提出问题：

![一串问题。对端是你自己的 AdHoc 运行时吗？否：仅 TLS。它只在你信任的网络内部吗？是：纯 TCP。服务器必须凭密钥认出客户端吗？否：[Noise(NK)]。客户端在连接之前知道服务器的密钥吗？否：[Noise] XX，两端都检查已证明的密钥。服务器在连接之前知道客户端的密钥吗？是：[Noise(KK)]。否：[Noise(IK)]，服务器端检查已证明的密钥。流程旁边是每条路径需要追加的部分。浏览器：外层 wss://。终结器：chooseChain。数据报：[UDP] 连接上用 NK、IK 或 KK 的 [Noise]。不得读取的中继：虚拟连接上的 [Noise]。被存储的消息：Chain.Pack。](docs/img/dev-28-choose.zh-CN.svg)

<a id="the-four-patterns-of-noise"></a>
### Noise 的四种模式

![客户端与服务器之间的四张时序图。NK：客户端的一次性密钥按服务器密钥密封，然后是服务器的一次性密钥。IK：第一条消息还携带客户端的密钥，服务器上已证明密钥的区域收到它。XX：三条消息。第二条消息之后，客户端的区域收到服务器的密钥。第三条消息之后，服务器的区域收到客户端的密钥。KK：两条一次性密钥的消息，双方密钥都在连接之前固定。每种模式结束时，连接在两个方向上都被密封。](docs/img/dev-28-noise-patterns.zh-CN.svg)

| 模式 | 消息数 | 客户端知道服务器的密钥 | 服务器得知客户端的密钥 | “The key the far end proved”在哪一端 | 典型用途                   |
|:-----|:-------|:-----------------------|:-----------------------|:----------------------|:-------------------------------------------|
| NK   | 2      | 是，已固定             | 否                     | -                     | 你的客户端、你的服务器；登录在协议内完成   |
| IK   | 2      | 是，已固定             | 是，在第一条消息中     | 服务器                | 服务器凭密钥认识的设备或服务               |
| XX   | 3      | 否                     | 是                     | 两端                  | 初次见面的对等方；配对                     |
| KK   | 2      | 是                     | 服务器在连接之前已有   | -，双方都已固定       | 你自己的两个服务，密钥事先设定好           |

不带模式的 `[Noise]` 即 XX。两端运行描述中的模式。有多种模式时，两端的区域为一条连接给出同一种模式。模式不同或密钥错误都会使
握手失败，并关闭连接。握手之后，对方证明的密钥就是连接的 `peerKey`。

- ✗ 用 XX，服务器上的“The key the far end proved”接受所有密钥，之后也不检查。拿任何密钥的人都能进来，而且是密封的。密封的
  连接不等于已知的连接。
- ✓ 用 XX，配合一个在你已知的密钥中查找该密钥的区域，或者保留密钥，交给你的登录来决定。
- ✗ 用 NK，服务器却把连接当作已知设备：NK 只证明服务器。
- ✓ 服务器必须知道是谁在拨号时，用 IK 或 KK。

<a id="inside-noise"></a>
### Noise 的内部

[Noise](https://noiseprotocol.org/noise.html) 不是一个协议，而是一个框架。握手由少数几种
[令牌](https://noiseprotocol.org/noise.html#handshake-patterns)组成。握手的名称说明它用了哪些令牌、哪些原语。

AdHoc 的四种模式使用同样的原语。它们只在两点上不同：每一方在握手之前知道哪些密钥，以及每一方发送哪些密钥。这四种模式都是规范中的
[基本交互模式](https://noiseprotocol.org/noise.html#interactive-handshake-patterns-fundamental)。原生库按规范的
[处理规则](https://noiseprotocol.org/noise.html#processing-rules)运行它，每条消息一次调用。

<a id="what-the-name-says"></a>
#### 名称说明了什么

![名称 Noise_NK_25519_ChaChaPoly_SHA256 拆成各部分：模式 NK、X25519 密钥协商、ChaCha20-Poly1305，以及带 HMAC 和 HKDF 的 SHA-256。每部分都有它的官方文档。前导“AdHoc stream 1”最先混入哈希。](docs/img/dev-28-noise-name.zh-CN.svg)

[名称](https://noiseprotocol.org/noise.html#protocol-names-and-modifiers)同时也是握手哈希的第一个值。接着是
[前导](https://noiseprotocol.org/noise.html#prologue) `AdHoc stream 1`。因此，运行其他模式、其他原语或其他版本 AdHoc 帧格式的
对端会算出别的密钥。这时第一个密封的字节就会失败。

<a id="tokens"></a>
#### 令牌

![左侧是令牌 e 和 s。它们发送一次性公钥或静态公钥。右侧是四种 Diffie-Hellman 令牌，排成客户端密钥对服务器密钥的表格。令牌 ee 提供前向保密。令牌 es 证明服务器。令牌 se 证明客户端。令牌 ss 把两个静态密钥联系起来。下方是 NK、IK、XX 和 KK 的令牌。](docs/img/dev-28-noise-tokens.zh-CN.svg)

| 令牌  | 发生什么                                                   | 带来什么                                                   |
|:------|:-----------------------------------------------------------|:-----------------------------------------------------------|
| `e`   | 发送方的一次性公钥发出，32 字节明文                        | `ee`、`es`、`se` 中新的那一半                              |
| `s`   | 发送方的静态公钥发出。已有密钥时，它被密封（48 字节）。    | 对方得知发送方是谁，并由区域“The key the far end proved”检查 |
| `ee`  | 双方一次性密钥的 DH                                        | 前向保密：任何长期私钥事后都打不开会话                     |
| `es`  | 客户端一次性密钥与服务器静态密钥的 DH                      | 只有服务器能继续：服务器得到证明，之后的数据按它密封       |
| `se`  | 客户端静态密钥与服务器一次性密钥的 DH                      | 客户端得到证明                                             |
| `ss`  | 双方静态密钥的 DH                                          | 从第一条消息起就把两个已知密钥联系在一起                   |

AdHoc 的所有模式都包含 `ee`，而握手结束之前不会发送任何 pack。因此，无论哪种模式，每个 pack 都有前向保密并防重放。各模式在三点上
不同（[身份隐藏](https://noiseprotocol.org/noise.html#identity-hiding)）：

- 哪一方得到证明，
- 何时得到证明，
- 哪些静态密钥在线上传输。

<a id="the-state-of-a-handshake"></a>
#### 握手的状态

![四个步骤。第一，哈希 h 和链接密钥 ck 以协议名称开始。然后它们混入前导和握手之前已知的密钥。第二，每个令牌把它的密钥混入 h，或把它的 DH 混入 ck。它用密钥 k 密封后续数据，以 h 作为关联数据。第三，最后一条消息之后，Split 为每个方向给出一个密钥。第四，记录被密封，握手的秘密被擦除。](docs/img/dev-28-noise-state.zh-CN.svg)

- 哈希 `h` 吸收发送和接收的每个字节。它是每次密封的关联数据。双方必须对它的全部内容一致。否则下一个标签失败，握手结束。握手
  永远不会接受被改动、插入或删除的字节。
- 链接密钥 `ck` 经由 [HKDF](https://www.rfc-editor.org/rfc/rfc5869) 吸收每次 DH。因此，会话的密钥取决于所有 DH 的结果。
  [`Split`](https://noiseprotocol.org/noise.html#the-symmetricstate-object) 给出两个传输密钥。
- 握手结束时，原生库擦除 `ck`、`k` 以及一次性私钥和静态私钥。只有传输密钥随连接保留。

<a id="nk-ik-xx-and-kk-step-by-step"></a>
#### NK、IK、XX 和 KK 逐步解析

![Noise NK。客户端固定了服务器的密钥。消息 1：e 和 es，48 字节，按服务器密钥密封。消息 2：e 和 ee，48 字节，服务器得到证明。客户端保持匿名。](docs/img/dev-28-noise-nk.zh-CN.svg)

NK：在区域“The keys of Noise”中，服务器给出它的私钥，客户端给出服务器的公钥。共有两条消息。服务器得到证明。客户端在登录之前
保持匿名，而登录是密封传输的。

![Noise IK。消息 1 携带 e、es、s 和 ss，96 字节。服务器得到客户端的密钥，并在回答之前在区域“The key the far end proved”中检查它。消息 2：e、ee 和 se，48 字节，双方都得到证明。](docs/img/dev-28-noise-ik.zh-CN.svg)

IK 在第一条消息中加入客户端的密钥。因此，服务器可以在回答之前拒绝未知的客户端。客户端的密钥按服务器的静态密钥密封，其他任何
一方都看不到它。但是，如果有人事后盗得服务器的私钥，就能在录下的流量中找出这个客户端。
[WireGuard](https://www.wireguard.com/protocol/) 使用 IK。

![Noise XX。消息 1：明文 e，32 字节。消息 2：e、ee、s 和 es，96 字节，客户端检查服务器的密钥。消息 3：s 和 se，64 字节，服务器检查客户端的密钥。](docs/img/dev-28-noise-xx.zh-CN.svg)

XX 不需要在握手之前已知的密钥。每一方证明自己的密钥，由每一方的区域“The key the far end proved”决定。共有三条消息。服务器的
密钥会发给每个拨它的一方。客户端的密钥只发给已经得到证明的服务器。
[libp2p](https://github.com/libp2p/specs/blob/master/noise/README.md) 使用 XX。

![Noise KK。双方密钥都在连接之前固定。消息 1：e、es 和 ss，48 字节。消息 2：e、ee 和 se，48 字节，双方都得到证明。没有静态密钥在线上传输。](docs/img/dev-28-noise-kk.zh-CN.svg)

KK 用于已经互相认识的两台主机。没有静态密钥在线上传输，握手之后也没有需要检查的东西。

| 模式 | 各条消息在流上的字节数（含长度字节） | 发送的静态密钥     | 服务器何时得到证明 | 客户端何时得到证明     |
|:-----|:-------------------------------------|:-------------------|:-------------------|:-----------------------|
| NK   | 49、49                               | 无                 | 消息 2             | 从不。它的登录识别它。 |
| IK   | 97、49                               | 客户端的，密封     | 消息 2             | 消息 1，消息 2 完成    |
| XX   | 33、97、65                           | 双方的，密封       | 消息 2             | 消息 3                 |
| KK   | 49、49                               | 无                 | 消息 2             | 消息 1，消息 2 完成    |

规范的[载荷安全属性](https://noiseprotocol.org/noise.html#payload-security-properties)说明每条消息保护什么。AdHoc 不在握手消息中
放任何数据。因此，作用于 pack 的只有传输阶段的属性，而这些属性是最强的。

<a id="after-the-handshake"></a>
#### 握手之后

![在流上：每条握手消息为一个长度字节加消息。之后是记录：2 字节长度、至多 16 KB 的密文和 16 字节标签。nonce 是记录的编号，它不在线上传输。打不开的记录会结束流。在 UDP 上，INITIAL 和 ACCEPT 携带握手。之后每个数据报各自独立打开，打不开的数据报被丢弃。](docs/img/dev-28-noise-records.zh-CN.svg)

- **在流上**（TCP、WebSocket 帧内、隧道内），记录为 `[length 2, little-endian][ciphertext][tag 16]`，至多 16 KB 明文。nonce 是记录在本方向上的
  编号。关联数据是记录的长度。打不开的记录会结束流。记录被伪造、损坏、重放、丢失或顺序错误时就会这样。
- **在 UDP 上**，握手由 INITIAL 和 ACCEPT 承载，每个数据报各自密封。打不开的数据报被丢弃，连接继续。

<a id="how-a-chain-is-built"></a>
### 链如何构建

<a id="the-chain-and-its-connections"></a>
#### 链及其连接

![你的代码写出带 tls 的 new Chain()。描述在连接上写 [Noise]，区域“The keys of Noise”给出它的密钥。Chain 只创建一次并共享：只有一个证书上下文。每个套接字从循环的池中取得其各层的状态，约 3.7 KB，关闭时归还。在服务器上，server.chain 为所有连接提供同一条链，server.chooseChain 按地址为每条连接提供一条链。生成的代码在其内加入描述中的 Noise。](docs/img/dev-28-chain-build.zh-CN.svg)

`Chain` 是一种选择，而不是一条连接：它说明在 pack 之下放什么 TLS。你只创建它一次，使用它的所有连接共享它。因此，带证书的 TLS
上下文只存在一份。

连接的 Noise 不在链中。生成的代码按描述中的 `[Noise]`，用区域的密钥，在链的 TLS 之内给每个套接字它的 Noise。

连接在打开时从其循环的池中取得各层的原生状态。连接在关闭时归还这个状态。既没有链也没有 `[Noise]` 的连接什么也不取。各语言的
成员见[链](#the-chain)。

<a id="the-layers-in-one-buffer"></a>
#### 一个缓冲区中的各层

![左侧是层栈。首先是 pack。然后是 Noise，每条记录 2 字节长度和 16 字节标签。然后是 WebSocket 帧，2 至 14 字节头部。然后是 TLS 1.3，5 字节头部、1 字节类型和 16 字节标签。然后是 TCP。右侧是一个发送缓冲区，它就地容纳所有这些层，围绕着你的 pack。Noise 记录在帧内，帧在 TLS 记录内。](docs/img/dev-28-chain-layers.zh-CN.svg)

顺序是固定的：`TCP → TLS → WebSocket frames → Noise → packs`。你没有选择的层就不存在。

循环的缓冲区比你设定的大小长 56 字节。因此，在写入 pack 时，每个头部和标签的空间已经存在。没有哪一层为了在字节周围加上它的
头部和标签而复制这些字节。

<a id="sending-and-receiving"></a>
#### 发送与接收

![发送。生成的代码把 pack 序列化进缓冲区。每一层记下自己的步骤。一次原生调用就地密封 Noise 记录、写入帧头和掩码、密封 TLS 记录。然后是一次写出。接收。一次读取。一次原生调用就地打开 TLS 记录、切分帧并去掩码、打开 Noise 记录。结果是一张片段表。生成的代码从片段中读出 pack。](docs/img/dev-28-chain-path.zh-CN.svg)

你的语言决定做什么。原生库来做，每个方向每个缓冲区一次调用。

- 接收时，库不把片段拼接到新缓冲区。生成的代码直接从片段所在的位置读出 pack。
- WebSocket 的控制帧交给它的解码器。
- 比缓冲区长的记录从循环的池中借用一个能放下整条记录的缓冲区。这条记录处理完后，它归还这个缓冲区。
- Go 用 `crypto/tls` 做同样的事，每条记录多一次复制。
- TypeScript 使用平台的 TLS，并在 WebAssembly 中运行 Noise
  （[运行时之间的差异](#differences-between-runtimes)）。

<a id="common-chains"></a>
#### 常见的链

![六种链：纯 TCP、TCP 加 Noise、TCP 加 TLS、ws://、wss://，以及 wss:// 加 Noise。对每种链，图中列出它的各层、它提供什么、它为每条记录增加的字节，以及 TCP 之后的握手。](docs/img/dev-28-chain-variants.zh-CN.svg)

<a id="the-handshakes-in-order"></a>
#### 握手的顺序

![客户端与服务器之间的 wss:// 加 Noise XX。首先是 TCP 握手，然后是 TLS 1.3，然后是 WebSocket 升级，然后是 Noise XX 的三条消息，然后是 pack。在服务器上，handshakeTimeout 包括 TLS、升级和 Noise。之后由 ReceiveTimeout 起作用。](docs/img/dev-28-chain-handshakes.zh-CN.svg)

每一层在其下层就绪后开始。每次握手约花一个往返。在服务器上，[`handshakeTimeout`](#how-long-a-handshake-may-take) 限制所有这些
握手的总时间。

任何一层失败都会关闭连接。在客户端上，connect 报告错误。在服务器上，`onFailure` 收到它（[故障](#failures)）。

<a id="scenario-your-client-your-server-over-the-internet"></a>
### 场景：你的客户端，你的服务器，跨互联网

使用 Noise NK。服务器有一个密钥对，客户端固定它的公钥那一半。两端都属于你。因此，密钥随客户端一起分发，不需要第三方为它担保。
没有证书，也没有需要续期的东西。客户端的登录（账户、密码、令牌）作为普通 pack 在协议内传输，这些 pack 是密封的。

```csharp
[Noise(NoiseAttribute.Pattern.NK)]
interface AppLink : Connects<App, Edge> { /* … */ }
```

![一次性地，在你信任的机器上，一个密钥工具生成 edge.secret 和 edge.pub。只有服务器读取 edge.secret。edge.pub 放进每个客户端。客户端固定 edge.pub 并连接。两条握手消息证明服务器。之后登录和所有 pack 都在两个方向上密封传输。没有 edge.secret，线路上的人既读不了它们，也无法回答。](docs/img/dev-28-nk.zh-CN.svg)

```java
// Java：服务器，它生成的 AppLink.Connection - NK：接受的一端给出它的私钥
//#region > The keys of Noise
    return new byte[][]{ Keys.SECRET, null };
//#endregion > ÿÿ.NoiseKeys
```

```java
// Java：服务器
final var server = new Network.TCP.Server("edge", host -> {
    var ext = new Network.TCP.ExternalConnection(host);
    new AppLink.Connection().External(ext);
    return ext;
}, onFailure, 1 << 16);
server.bind(new InetSocketAddress(7000));
```

```java
// Java：客户端，它生成的 AppLink.Connection - NK：拨号的一端给出服务器的公钥
//#region > The keys of Noise
    return new byte[][]{ null, Keys.EDGE_PUBLIC };   // Keys.EDGE_PUBLIC：启动时从 edge.pub 读取
//#endregion > ÿÿ.NoiseKeys
```

```java
// Java：客户端
final var client = new Network.TCP.Client<>("app", ext -> new AppLink.Connection(), onFailure, 1 << 16);
client.connect(new InetSocketAddress("edge.example.com", 7000), 5000, (connection, error) -> {
    if (error != null) { /* 密钥错误、服务器不对、5 秒内无应答 */ return; }
    // 已密封：发送登录
});
```

```rust
// Rust：客户端，它生成的 gen/app_link/connection.rs - NK 中拨号一端的私钥不会被读取
//#region > The keys of Noise
            Some( ( [0; 32], *keys::EDGE_PUBLIC ) )
//#endregion > ÿÿ.NoiseKeys
```

```csharp
// C#：同样的客户端
var client = new Network.TCP.Client<AppLink.Connection>("app", ext => new AppLink.Connection(), onFailure, 1 << 16);
client.Connect(new IPEndPoint(edgeAddress, 7000), 5000, (connection, error) => { /* … */ });
```

<a id="scenario-the-server-knows-each-device-by-its-key"></a>
### 场景：服务器凭密钥认出每台设备

使用 Noise IK。每台设备有自己的密钥对。服务器保存一张它允许进入的公钥表。设备在第一条消息中证明自己的密钥。因此，服务器在读到
任何 pack 之前就拒绝未知的设备。登录没有需要发送或会被窃取的密码。

```csharp
[Noise(NoiseAttribute.Pattern.IK)]
interface DeviceLink : Connects<Device, Edge> { /* … */ }
```

![设备 A 和 B 在 Noise IK 的第一条消息中证明各自的密钥。一台未知设备证明的是密钥 X。服务器上的区域“The key the far end proved”在它的设备表中查找每个密钥。X 不在表中，那条连接在读到任何 pack 之前就被关闭。对已知设备，登录处理器取出 noise.peerKey，找到账户，并调用 reclaim( token, account ) 或 identify( account )。](docs/img/dev-28-ik-devices.zh-CN.svg)

```java
// Java：服务器，它生成的 DeviceLink.Connection
//#region > The keys of Noise
    return new byte[][]{ Keys.SECRET, null };   // IK：接受的一端给出它的私钥，它得知设备的密钥
//#endregion > ÿÿ.NoiseKeys

//#region > The key the far end proved
    return Devices.knows( key );               // false - 连接关闭
//#endregion > ÿÿ.NoisePeer
```

```java
// Java：设备，它生成的 DeviceLink.Connection；然后是普通的 connect
//#region > The keys of Noise
    return new byte[][]{ Keys.DEVICE_SECRET, Keys.EDGE_PUBLIC };
//#endregion > ÿÿ.NoiseKeys
```

```java
client.connect(new InetSocketAddress("edge.example.com", 7000), 5000, onConnected);
```

这个密钥正是会话的 [reclaim](#identity-and-reclaim) 所需要的身份。设备证明了这个身份。它不只是 pack 中的声明。

```java
// Java：在服务器上你的 Device.Login 处理器中
var ext     = (Network.TCP.ExternalConnection)conn.ext_connection;
int account = devices.accountOf(ext.noise.peerKey);                 // 你的表：公钥 → 账户
long token  = pack.resume_token != 0 ? ext.reclaim(pack.resume_token, account)   // 这台设备已挂起的会话迁移到这里
                                     : ext.identify(account);
// 在 Server.Welcome 中把 token 发回；设备留着它用于下一次登录
```

- ✗ 用 pack 中写明的账户调用 `reclaim(pack.resume_token)`：令牌不是秘密，任何人都可以写出任何账户。
- ✓ 用握手证明的账户调用 `reclaim(token, account)`。

<a id="scenario-two-peers-that-have-never-met"></a>
### 场景：从未见过面的两个对等方

使用 Noise XX。在连接之前，任何一方都不知道另一方的密钥。每一方证明自己的密钥，由每一方的区域“The key the far end proved”
决定。你的代码可以维护一份已批准的密钥列表。它也可以让人在第一次时比对一段简短的指纹，之后保留这个密钥。

```csharp
[Noise]                                                         // XX
interface PeerLink : Connects<Participant, Participant> { /* … */ }
```

![左侧是 Noise XX 的三条握手消息，以及已证明密钥的区域的规则。已知密钥放行。配对开启时，未知密钥放行并等待用户。其他所有密钥一律关闭。右侧是连接建立之后：每块屏幕显示对方的密钥和自己的密钥。一块屏幕上的对方密钥必须与另一块屏幕上的自己的密钥相同。选“是”把密钥加入已批准的密钥。选“否”关闭连接。](docs/img/dev-28-xx-pairing.zh-CN.svg)

```java
// Java：两个对等方填写 PeerLink.Connection 的同样区域；approved 是你的密钥存储
//#region > The keys of Noise
    return new byte[][]{ Keys.SECRET, null };            // XX：只给自己的私钥
//#endregion > ÿÿ.NoiseKeys

//#region > The key the far end proved
    return approved.knows( key ) || pairing;             // pairing：放行，由用户决定
//#endregion > ÿÿ.NoisePeer
```

```java
// Java：连接建立后，新密钥等待用户确认
byte[] key = ((Network.TCP.ExternalConnection)conn.ext_connection).noise.peerKey;
if (!approved.knows(key))   // 对方的密钥和我自己的：另一块屏幕显示同样两个，位置互换
    showFingerprints(HexFormat.of().formatHex(key, 0, 4), HexFormat.of().formatHex(myPublic, 0, 4));   // "是" → approved.add(key)；"否" → 关闭
```

监听的对等方调用 bind，拨号的对等方调用 connect。任何对等方都不向这些调用传入密钥。

- ✗ 在区域“The key the far end proved”里询问用户。这个区域在握手期间、在连接的线程上运行。
- ✓ 该区域依据已知数据立即回答。较慢的决定在连接建立之后凭 `peerKey` 进行。

<a id="scenario-a-browser"></a>
### 场景：浏览器

浏览器只有 WebSocket 和它自己的 TLS。经由 `wss://`，浏览器做 TLS，页面在 TLS 之内运行 Noise。因此，在服务器前面终结 TLS 的组件
承载的是它读不了的字节。

![浏览器页面及其各层：pack、页面中的 Noise、WebSocket 帧和浏览器的 TLS。TLS 在 Cloudflare 或 nginx 处终结，它们不带 TLS 连接到服务器。Noise 从页面穿过它们到达服务器，全程密封。下方是直连：wss:// 直接到服务器，使用服务器自己的证书。](docs/img/dev-28-browser.zh-CN.svg)

```typescript
// 浏览器中的 TypeScript：连接上的 [Noise(NoiseAttribute.Pattern.NK)]
const client  = new Network.WebSocketClient( "app", ext => new Channel( ) );
const channel = await client.connect( "wss://app.example.com/", 5000 );   // TLS 由浏览器完成，Noise NK 由页面完成
```

```typescript
// TypeScript，页面生成的 Connection：NK - 页面固定服务器的密钥
//#region > The keys of Noise
        return [ undefined, EDGE_PUBLIC ];
//#endregion > ÿÿ.NoiseKeys
```

```java
// Java：它背后的服务器；它的区域给出它的私钥
server.chain = new Chain().tlsServer(certificateChainPem, keyPem);        // 浏览器直连时的 TLS
```

如果服务器前面有终结器，服务器从它那里收不到 TLS。
[经由 Cloudflare 与直连](#through-cloudflare-and-directly)展示了同时接受两条路的一个端口。

<a id="scenario-someone-elses-tls-server-or-client"></a>
### 场景：别人的 TLS 服务器或客户端

对端没有 Noise。例如：网站、标准的 WebSocket 服务器或客户端、API。只用 TLS，不要在到它的连接上写 `[Noise]`。这正是 TLS 的用途：
双方事先没有见过面，由证书颁发机构为名称担保。

![你的客户端，你的字节经 WebSocket 或 TCP 再经 TLS 1.3，连接到别人的服务。这个服务有签发给 api.example.com 的证书，没有 Noise。客户端检查证书中的名称。调用的是 connectTls，参数为地址、名称和 ALPN，连接上没有 [Noise]。](docs/img/dev-28-tls-only.zh-CN.svg)

```java
// Java：拨一个 TLS 服务；证书必须带有 "api.example.com"
client.connectTls(new InetSocketAddress("api.example.com", 443), "api.example.com", "http/1.1", 5000, onConnected);
```

证书可以由你自己的颁发机构签名，你也可以固定一张证书。在这些情况下，在首次连接之前给出信任函数
（[客户端信任哪些证书](#which-certificates-a-client-trusts)）。

Rust、C、C++、Swift 和 Python 只在 Windows 上得到系统根证书。Dart 在 macOS 和 Linux 上也能得到。在其他系统上，这些语言需要信任函数。
没有它，它们会拒绝所有服务器。

- ✗ 你自己的数据穿过终结器时只用 TLS：终结器能读到全部内容。
- ✓ 外层 TLS 面向网络，内层 Noise 保护数据。

<a id="scenario-datagrams"></a>
### 场景：数据报

在 `[UDP]` 连接上使用带 NK、IK 或 KK 的 `[Noise]`。握手搭乘前两个数据报。之后每个数据报的载荷都用 ChaCha20-Poly1305 就地密封：

- 9 字节的头部保持明文，作为关联数据，
- 16 字节的标签跟在正文之后。

伪造、损坏或重放的数据报被丢弃，连接继续。密钥像在 TCP 上一样，来自区域“The keys of Noise”。

```csharp
[UDP(30 * 60), Noise(NoiseAttribute.Pattern.NK)]   // 不能用 XX：三条消息，而握手只有两个数据报
interface GameLink : Connects<Player, Game> { /* … */ }
```

![客户端和带 Noise NK 的 UDP 主机。INITIAL 携带按服务器密钥密封的客户端一次性密钥。ACCEPT 携带服务器的一次性密钥。之后每个数据报都被密封，末尾带 16 字节的标签。线路上伪造或重放的数据报被丢弃，连接继续。](docs/img/dev-28-udp.zh-CN.svg)

```java
// Java：服务器的 UDP 主机；它的区域给出它的私钥
server.bind(new InetSocketAddress(9000));
```

```java
// Java：客户端也是一个 UDP 主机；它的区域给出服务器的公钥
client.connect(new InetSocketAddress("game.example.com", 9000), 5000, (connection, error) -> { /* … */ });
```

UDP 主机的设置见 [UDP 连接](#udp-connections)。

<a id="scenario-relays-that-must-not-read"></a>
### 场景：不得读取的中继

[虚拟连接](#virtual-connections-and-relays)经由中继主机，运行在物理连接之上。每条物理连接上的 Noise 密封每段线路。但中继持有它
两段链路的密钥，能看到经过它的所有数据。隧道内的 Noise 从一端到另一端密封对话。中继转发它既读不了也改不了的记录。

![一台设备、一台起中继作用的消息代理和一台云端主机。每段物理链路为它的一跳运行 Noise，消息代理持有两跳的密钥。在内部，隧道内的 Noise 从设备运行到云端。消息代理转发隧道的密封记录，没有隧道的密钥。区域“The keys of Noise of the tunnel”在两端为每条新隧道给出密钥。被改动、丢弃或重放的记录只结束这条隧道。](docs/img/dev-28-tunnel-noise.zh-CN.svg)

虚拟连接上的 `[Noise]` 密封它的每条隧道。对每条新隧道，运行时在第一个字节之前，在每一端调用一次区域
“The keys of Noise of the tunnel”。如果区域不给出密钥，隧道就被拒绝。TLS 是承载连接的套接字的一部分。

```csharp
[Noise(NoiseAttribute.Pattern.KK)]
interface DeviceToCloud : VirtuallyConnects<Device, Cloud, Broker> { /* … */ }
```

```java
// Java，在两端：生成的 DeviceToCloud.Connection，物理连接 carrier 上的隧道 tunnel_id
//#region > The keys of Noise of the tunnel
    return new byte[][]{ Keys.SECRET, Keys.publicKeyOf( tunnel_id ) };
//#endregion > ÿā.NoiseKeys
```

```java
// Java，在虚拟连接的处理器中：远端证明的密钥
byte[] far = ((DeviceToCloud.Connection.Tunnel)conn.ext_connection).peerKey();
```

以下事件只结束这条隧道：

- 途中被改动、丢弃或重放的记录，
- 失败的握手，
- 被区域拒绝的密钥。

虚拟连接收到关闭，承载连接的主机收到 `failure`。承载连接及其上的其他隧道继续工作。

- ✗ 同一类型的两台主机之间的隧道不设置 [`side`](#connecting-two-hosts-of-one-type)。如果两端同时打开同一条隧道，两端都会发起
  握手，隧道失败。
- ✗ 把虚拟连接上的 `[ChaCha20]` 当作唯一的保护。中继读不了数据，但能改动数据，而且没有人发现这个改动。
- ✓ 用虚拟连接上的 `[Noise]` 保护内容和完整性。线路需要时，也在物理连接上加 `[Noise]`。两层可以叠加。

<a id="scenario-a-session-that-outlives-its-socket"></a>
### 场景：比套接字活得更久的会话

你无需做任何事。`[Resumable]` 客户端用同样的链重新拨号。每个套接字都有一次新的握手。在握手之前，运行时再次调用区域
“The keys of Noise”。`[Noise]` 留在连接上，链的其他阶段落到各 pack 上。因此，从日志再次发送的 pack 由新套接字的 Noise 密封后
发出。

<a id="scenario-only-some-packs-encrypted"></a>
### 场景：只加密部分 pack

描述中的 `[ChaCha20]` 阶段用事先在系统之外设定的密钥加密一个 pack、一个字段或一个流。在带 `[Noise]` 的连接上，所有数据都已被
密封和校验。因此，AdHocAgent 拒绝这种连接所承载数据上的 `[ChaCha20]`。

在没有 `[Noise]`、但有些 pack 不得被读取的连接上使用这个阶段。这时会话需要一个密钥，两端相同。你的代码把这个密钥放进密钥环。

![主机 A 和主机 B 在传输层不加密的连接上。两台主机的密钥环中有同一个密钥。Position pack 以明文字节传输。带 [ChaCha20] 的 Salary pack 携带 12 字节明文（密钥 id 和序号），之后是它的密文。警告：单独的 ChaCha20 没有标签。因此，线路上被改动的字节会解出别的字节，而且不报错。](docs/img/dev-28-pack-stage.zh-CN.svg)

```csharp
[ChaCha20] public class Salary { long amount; }     // 描述：只有这个 pack
```

```java
// Java，在两端，连接打开时：相同的密钥、nonce 和 id；Crypto.pairKey 由两个 X25519 密钥推导出它们
byte[] key = new byte[32], iv = new byte[12]; int[] id = new int[1];
Crypto.pairKey(key, iv, id, mySecret, theirPublic, "salary".getBytes(StandardCharsets.UTF_8));
AdHoc.Connection.Keyring.seat(conn, new AdHoc.Connection.Keyring.Key(id[0], key, iv));
```

- ✗ 把该阶段当作对能改动字节的线路的防护：单独的 ChaCha20 没有标签，被改动的 pack 会解出别的字节，而且不报错。
- ✓ 线路上可能有攻击者时，在连接上用 `[Noise]`。该阶段只用于在没人能改动的地方隐藏内容。

[变换链](#transform-chains)给出该阶段的规则、流链的密钥，以及该阶段与 trim 的相对位置。

<a id="a-message-sealed-for-one-reader"></a>
### 为一个读者密封的消息

`Chain.Pack` 在没有连接的情况下密封一个缓冲区。在以下情况之一时，把它用于一条消息：

- 消息保存在存储中，
- 消息放进队列，
- 消息通过邮件发送，
- 不得读取它的主机携带它。

`Chain.Pack` 在你的缓冲区中就地工作。它在线上的字节在所有语言中都相同。

![密封消息的字节。首先是 4 字节的 id 和 8 字节的编号，明文，受标签保护。然后是你的字节。然后是使用 signedBy 时的 64 字节签名。然后是使用 pair 时的 16 字节标签。pair 密封编号之后的所有字节。作者用 pair 和 signedBy 密封。存储、队列或邮件保管它读不了的内容。读者用 pair 和 signerOf 打开，得到长度，消息被伪造时得到 -1。保存下来的副本可以再次打开。每个方向用一个用途。](docs/img/dev-28-chain-pack.zh-CN.svg)

| 选择                                             | 得到什么                                                                  |
|:-------------------------------------------------|:--------------------------------------------------------------------------|
| `pair(mySecret, theirPublic, purpose)`           | 密封：只有持有该对中另一私钥的人能打开，任何改动都会被发现                |
| `signedBy(signingSecret)` / `signerOf(public)`   | 签名：每个持有公钥的读者都能校验作者（Ed25519ph）                         |
| 两者都用                                         | 密封并签名：读者知道它没被改动，也知道是谁写的                            |

```java
// Java：作者
final var out = new Chain.Pack().pair(mySecret, readerPublic, "invoice A→B").signedBy(signingSecret);
final int total = out.seal(buf, 0, length);       // 你的字节位于 Chain.Pack.HEADER 处；需要 out.size(length) 字节
store.put(buf, 0, total);
```

```java
// Java：读者
final var in = new Chain.Pack().pair(readerSecret, authorPublic, "invoice A→B").signerOf(authorSigningPublic);
final int n = in.open(buf, 0, total);             // Chain.Pack.HEADER 处的 n 个字节；-1 - 伪造，或不是这个作者写的
```

两端必须做相同的选择：同一对密钥、同一个用途、都签名或都不签名。

- ✗ 两个方向用同一个用途：这样一对中的双方用同一个密钥密封。✓ 每个方向一个用途：`"invoice A→B"`、`"invoice B→A"`。
- ✗ 相信一条消息只来过一次：保存下来的副本可以再次打开。✓ 在这很重要的地方，为每个作者记住最后的编号。拒绝不是更新的消息。
  编号是 id 之后的 8 个字节，小端序。同一个 `Chain.Pack` 每次 `seal` 时它都会增大。
- ✗ 用 `Chain.Pack` 保护必须长期保密的秘密。它没有握手。因此，如果有人事后拿到该对的两个私钥之一，就能打开这一对的所有消息。
  ✓ 流量用带 Noise 的实时连接，`Chain.Pack` 用于你必须保存或携带的数据。

- ✗ 在 AdHoc 之外用普通 Ed25519 校验 `Chain.Pack` 的签名（WebCrypto、Go `ed25519.Verify`）。校验会失败。✓ 签名是不带上下文的
  Ed25519ph：Go 用 `ed25519.VerifyWithOptions` 并设 `Hash: crypto.SHA512`，或者用 libsodium 的 `crypto_sign_ed25519ph_*`。这条规则也
  适用于 `Crypto.ed25519Sign` 和 `Crypto.ed25519Verify`。

签名密钥对来自 `Crypto.ed25519KeyPair(secret, pub, seed)`。32 字节的 `seed` 再次给出同一对密钥。`null` 给出新的一对。`Chain.Pack`
不与描述中的特性关联：你从你的代码中调用它。

<a id="pitfalls-of-encryption"></a>
### 加密的陷阱

| ✗ 不要                                                                  | ✓ 要                                                                                     |
|:------------------------------------------------------------------------|:-----------------------------------------------------------------------------------------|
| 把密钥对作为字节写进区域                                                | 生成你自己的密钥对。从文件、环境变量或密钥存储读取私钥。                                 |
| 保留生成时的区域“The keys of Noise”                                    | 返回本端的密钥：没有它们，所有连接都会被拒绝                                             |
| 把来自 Cloudflare 地址的连接当成你自己的                                | 这条路得到的信任不高于直连：由 Noise 决定。见[经由 Cloudflare 与直连](#through-cloudflare-and-directly)。 |
| 你自己的数据穿过终结器时依赖 TLS                                        | 在 TLS 之内使用 Noise                                                                    |
| 用 XX 时让“The key the far end proved”接受所有密钥，之后就不再管      | 在你已知的密钥中查找该密钥，或由你的登录凭 `peerKey` 决定                                |
| 凭令牌和 pack 中写明的账户 reclaim 会话                                 | 用握手证明的身份 reclaim                                                                 |
| 把 `[ChaCha20]` 当作完整性保护                                          | 连接上或虚拟连接上的 `[Noise]`                                                           |
| 经过带 `[Noise]` 的连接的 pack 上的 `[ChaCha20]`                        | 什么都不写：Noise 已经密封它，AdHocAgent 会拒绝第二个加密算法                            |
| `[UDP]` 连接上用 XX 的 `[Noise]`                                        | NK、IK 或 KK：握手只有两个数据报                                                         |
| 给两条流链同一个密钥和 nonce                                            | 每条流都用新的密钥或 nonce                                                               |
| 存储内置 `[ChaCha20]` 位于切点左侧的 pack                               | 让它位于切点右侧。见[在选定的深度切开一条链](#cutting-a-chain-at-a-chosen-depth)。       |
| 在 Linux 或 macOS 上运行带 TLS 却没有信任函数的 Rust、C、C++、Swift 或 Python 客户端 | 在那里给出信任函数                                                            |
| TLS 服务器在慢速线路上不设握手时限                                      | 把 `handshakeTimeout` 设为线路需要的值。默认值为 30 秒。                                 |

链的代价见[缓冲区，以及链的代价](#buffers-and-what-a-chain-costs)。故障的报告见[故障](#failures)。

---
