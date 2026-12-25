English | [简体中文](README.zh-CN.md) | [日本語](README.ja-JP.md) | [한국어](README.ko-KR.md) | [Deutsch](README.de-DE.md) | [Français](README.fr-FR.md) | [Español](README.es-ES.md) | [Italiano](README.it-IT.md) · [Manual](MANUAL.md)

# AdHoc

**Describe your whole system in a C# file. AdHoc generates the network code for your projects in the languages that you select.**

AdHoc is a code generator for binary protocols. Its description declares the network layer of a whole system, not only the
messages. The shop below has a client in TypeScript and C#, a server in Java, a login, orders that must not be lost, and a
ping.

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface Shop                                  // the project: one system
    {
        /// <see cref="InTS"/>
        /// <see cref="InCS"/>
        struct Client : Host                               // a program, generated in TypeScript and in C#
        {
            public class Login { string token; long session; } // session: 0 at first, then the one from Welcome

            public class Order
            {
                long                  item;
                [MinMax(1, 100)] byte quantity;            // 100 values: 7 bits on the wire
                string                note;                // optional, as every string is
            }
        }

        /// <see cref="InJAVA"/>
        struct Server : Host                               // a program, generated in Java
        {
            public class Welcome  { long session; }        // the id to present after a lost socket
            public class Accepted { long item; }
            public class Catalog  { [S(1_000_000_000), Zstd, ChaCha20] Stream photos; } // up to 1 GB, compressed, encrypted
        }

        class Ping { long stamp; }
        class Pong { long stamp; }

        [Resumable(30 * 60)]                               // a lost client has 30 minutes to come back
        interface Link : Connects<Client, Server>          // the connection: Client is left, Server right
        {
            [L____________<Shopping, Client.Login>]        // Start: the client logs in; both sides move to Shopping
            struct Start { }

            [l____________<Client.Order>]                  // Shopping: orders, any number; the state stays
            [____________r<(Server.Welcome, Server.Accepted, Server.Catalog)>] // the server welcomes, confirms, sends photos
            struct Shopping { }

            (L____________, Pong) ping(Ping req);          // RPC: the client asks, the server answers

            interface Orders : Resumable<Client, Client.Order> { } // orders arrive once and in order, across lost sockets
        }
    }
}
```

Each class in this file is a **pack** (the AdHoc term for a message), and each `struct ... : Host` is a program. From this one
file, AdHoc generates:

- **Two programs, three languages.** You get `Client` in TypeScript and in C#, and `Server` in Java. Each program gets the packs,
  the code that writes and reads them, the connection and its conversation. AdHocAgent deploys the code into your projects, and at
  each new generation it keeps the code that you wrote in the regenerated files.
- **A conversation that cannot go out of order.** Both ends run the same generated state machine. In `Start`, only the client can
  send, and it can send only `Login`. If the current state does not allow a pack, the pack is refused before it is sent.
- **No field names on the wire.** An `Order` without a note is 10 bytes after its id, with no field names and no tags.
  `quantity` has 100 possible values, so it uses 7 bits. A sensor reading takes 162 bytes as a text request with its reply, but
  only 15 bytes in AdHoc ([Fewer bytes on the wire](#fewer-bytes-on-the-wire)).
- **A lost socket that loses no orders.** The session waits up to 30 minutes for the client to connect again and log in. The
  `Login` handler of the server calls `reclaim`, and the conversation continues in `Shopping`. Each `Order` gets to the server one
  time and in order, even an order that was lost in transit.
- **No byte array for the whole message.** The generated code writes each pack directly into the socket's send buffer and
  reads it directly from the receive buffer, one portion at a time. Neither side allocates memory for a whole serialized pack, so
  a buffer of 256 bytes (the minimum size) can carry a pack of any size. `Catalog.photos` uses the two fixed buffers of the
  connection to send up to 1 GB from your source to your sink. At the same time, the client's orders continue to go in the other
  direction.
- **Compressed and encrypted with two attributes.** `[Zstd, ChaCha20]` puts two stages on the photos: Zstd compresses the bytes
  and then ChaCha20 encrypts them, portion by portion, as they go through the buffer. The receiver does both stages in reverse order.
  The cipher takes its key from the keyring of the session, and your code adds the same key on both sides in advance. ChaCha20
  alone does not authenticate the bytes, so for authenticated records put `[Noise]` on the connection in place of `[ChaCha20]`.
  If you put `[Zstd]` on a short pack such as `Order`, which is 787 bytes at most, AdHocAgent removes the compression stage with
  a warning. For such a short pack, compression only adds cost.
- **Calls next to the conversation.** `ping` declares a request and its reply in one line. Each call runs as a separate actor, so
  many calls can be in progress at the same time. Each `Pong` goes to the code that sent the request.

The description declares only what each side sends, and each side receives what the other side can send. Your code defines what
a received pack means and what starts when the conversation enters a state. AdHoc generates all the code that moves the bytes.

Each of these features needs only one more line in the description:

- UDP with guaranteed packs,
- relays that cannot read what they carry,
- stores that keep bytes that they never parse,
- one port for many services.

See [The code you no longer write](#the-code-you-no-longer-write).

AdHocAgent checks the description files that you provide and sends nothing until the description has no errors. The generator is
a cloud service that writes the code of each program in each language that the description selects for that program. The
languages are C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart and Python. On request, you can also get the same generator as a
device for your own network. Then your descriptions and the generated code stay in your network.

**On this page:** [Where to start](#where-to-start) · [Getting started](#getting-started) ·
[What AdHoc solves](#what-adhoc-solves) · [How AdHoc is organized](#how-adhoc-is-organized) ·
[Why a binary protocol, not HTTP](#why-a-binary-protocol-not-http) · [Packs that cost almost nothing](#packs-that-cost-almost-nothing) ·
[Virtual connections](#virtual-connections-through-hosts-that-cannot-read) · [Why generate code from a description](#why-generate-code-from-a-description) ·
[Ready solutions](#ready-solutions) · [Capabilities](#capabilities) · [When AdHoc is not the right tool](#when-adhoc-is-not-the-right-tool) ·
[Learn more](#learn-more)

**The full manual:** [MANUAL.md](MANUAL.md). It explains how to write a description, what the generator makes from it and how the
generated code operates at runtime.

## Where to start

*Four ways to start, based on your experience*

<details>
<summary>New to network programming</summary>

You describe what your programs send to each other: C# classes declare the packs, and attributes declare who sends what and
when. You never write a socket loop, a parser or reconnection code, only what your program does with the data that it receives.
[Getting started](#getting-started), below, takes you from an empty folder to generated code in five steps. Then
[How AdHoc is organized](#how-adhoc-is-organized) explains the result with three pictures and goes through the shop above, line
by line.

</details>

<details>
<summary>You wrote network code by hand in the past</summary>

You know serializers for each language, a dispatch switch, request ids, queues for reconnect and resend, chunking and a router
in front of the port. [The code you no longer write](#the-code-you-no-longer-write) shows the line that
replaces each part.
[The runtime](#the-runtime-generated-code-on-two-buffers-per-connection) shows how the generated code runs: two fixed buffers for each
connection, and one event at a time in each direction. [Why a binary protocol, not HTTP](#why-a-binary-protocol-not-http) compares
the bytes with a text protocol. [When AdHoc is not the right tool](#when-adhoc-is-not-the-right-tool) states what AdHoc does not
do.

</details>

<details>
<summary>You write firmware for microcontrollers</summary>

A host in C, C++ or Rust runs on a microcontroller, even with no operating system. It takes only the serialization core of the
runtime library, and the network part stays out. You get the packs, the conversation with its states, and the roles and rights,
over your own UART, radio or network stack. A host gets code only for what its description uses: for example, a pack with no
string field has no string code. [Hosts on microcontrollers](MANUAL.md#hosts-on-microcontrollers) explains the build settings,
your own transport and the code size. [Serial links](#serial-links-framing-that-recovers-after-a-damaged-byte) shows the framing
that recovers after a damaged byte.

</details>

<details>
<summary>You use Protocol Buffers, Avro, OpenAPI or a similar schema</summary>

Do not write your messages again.
[A converter](#start-from-a-schema-you-already-have) turns your schema into an AdHoc description that you can start from. There are
converters for these formats: OpenAPI and Swagger, Protocol Buffers and gRPC, Thrift, Avro, FlatBuffers, ASN.1, FIX, ROS 2, MAVLink,
DSDL, CRSF/MSP, CAN DBC, Matter and LwM2M.

</details>

AdHoc does not extend these formats, and it is not one more format of the same kind. A message schema describes only the
messages. All other operations on a message, before and after its encoding, stay in your code or in another framework. An AdHoc
description declares these operations too, and the generator writes their code:

| | A message schema | An AdHoc description |
|:--|:--|:--|
| **What it describes** | the messages, and the calls that carry them | the whole system: the messages, the programs and their languages, the connections between them, the conversation on each connection, the delivery rules |
| **What is generated** | the encoding of each message, and call stubs | the network layer of each program: transport, dispatch, the state machine of the conversation, sessions, guaranteed delivery, streams, compression and encryption, relays, shared ports.<br>AdHocAgent deploys this code into your projects and keeps your code. |
| **The order of messages** | not part of the schema | one generated state machine for both ends. A message out of turn is refused before it is sent. |
| **A lost connection** | not part of the schema | the session waits and then continues. The packs that you select arrive one time and in order. |
| **On the wire** | set by the format: tagged fields, text, or a schema that the reader must have | values only, each in the bits that its declared range needs |
| **Memory for a message** | the whole message, serialized into a byte array before it is sent, and collected whole before it is decoded | none for the serialized message. A pack is written into the buffer of the socket and read from it in portions, through a buffer as small as 256 bytes. |
| **A new version** | the messages change in place | a new generation is a new host. The old host keeps its protocol, and both hosts can use one port. |

The memory row is as important as the wire row. With Protocol Buffers and similar formats, a message is in memory two times on
its way. One copy is the object, and the other is the whole byte array that the object is serialized into or parsed from. In
AdHoc, only the pack object exists, and its bytes go through the socket buffer one portion at a time
([The runtime](#the-runtime-generated-code-on-two-buffers-per-connection)). If the pack reads from
[your own structures](#packs-without-implementation-straight-into-your-own-structures), there is no pack object at all.

Because a message schema declares only the messages, a converted schema is only a start. Its messages become packs. Then you add
what the source schema cannot declare: the hosts and their languages, the connections, the states of each conversation, sessions
and transform chains.

The last row of the table is also a limit: AdHoc does not change a pack in place. A new version is a new host, and this works only
for clients that you know. If clients that you do not know must continue to work while the messages change, see
[When AdHoc is not the right tool](#when-adhoc-is-not-the-right-tool).

## Getting started

These five steps take you from an empty folder to generated code in your own project. Each step links to the steps of the guide
`GETTING_STARTED.md` that explain it in full, and the picture uses the step numbers of that guide.

![The first run, as a U of numbered steps. The top row goes from left to right. Step 2: the command AdHocAgent with your volatile UUID stores the UUID as PersonalVolatileUUID in AdHocAgent.toml, next to the executable file. Step 4: you run AdHocAgent with no arguments in the folder of your description project. It writes the template MyProtocolDescription.cs into that folder, but never over a file with that name. Step 5: you compose your protocol. You edit that file in your IDE: packs and their fields, hosts and their languages, connections, states and branches. The IDE checks the C# as you type. An arrow goes down the right side to the bottom row, which goes from right to left. Step 6: AdHocAgent MyProtocolDescription.cs (with or without the folder of the file) adds the numbers tables to the description. It fills the received folder MyProtocolDescription with .description and with the host folders in InCS, InJAVA and InTS. Then it writes MyProtocolDescription.md and stops. A note says that AdHocAgent reads an argument in the form of a UUID as a UUID and any other argument as a file. AdHocAgent reports a missing file. Step 7: you add a route to {projects}/server/protocol/ and the no-entry mark for the hosts that you do not use. Then AdHocAgent MyProtocolDescription.md copies gen, lib and LICENSE-GRANT.md of the host into that folder. That folder is only for generated code.](docs/img/dev-02-first-run.svg)

1. **Install.** Install the .NET 10 SDK and a C# IDE. Then install AdHocAgent with one command:
   - on Linux and macOS: `curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash`
   - on Windows, in PowerShell: `irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex`

   You can also download a ready build from the [releases page](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases), or build
   AdHocAgent from this repository.
   → [Step 1](GETTING_STARTED.md#step-1-install-net-and-adhocagent)
2. **Get your personal volatile UUID.** Post a message in the
   [Sign-Up Discussion](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up). An invitation to your private
   repository then comes to your GitHub email address, and the repository shows your volatile UUID. Store the UUID one time:
   `AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`. → [Step 2](GETTING_STARTED.md#step-2-get-your-personal-volatile-uuid)
3. **Create the description project and get the template.** Make a C# class library that knows the AdHoc vocabulary. To do this,
   add [`Meta.cs`](src/Meta.cs) to the library or add a reference to `AdHocAgent.dll`. Then your IDE checks the description as you
   type. In the folder of the project, run `AdHocAgent` with no arguments. It writes the template `MyProtocolDescription.cs`, but never
   over a file with that name. The template passes all checks without changes.
   → [Step 3](GETTING_STARTED.md#step-3-create-the-description-project), [Step 4](GETTING_STARTED.md#step-4-get-the-template)
4. **Compose your protocol.** Declare the packs and their fields, the hosts and their languages, and the connections with their
   states and branches. The IDE checks the C# as you type. AdHocAgent checks the AdHoc rules in the next step.
   → [Step 5](GETTING_STARTED.md#step-5-compose-your-protocol)
5. **Generate and deploy.** Run `AdHocAgent .\MyProtocolDescription.cs`. It checks the description, adds the numbers tables,
   uploads the description and receives the code of each host. On the first run, it also writes the instructions file
   `MyProtocolDescription.md` and stops. In this file, add a route at the end of the line of each host that you use. A route is a
   Markdown link to a folder of your project. Add `⛔` at the end of the lines of the other hosts:

   ```markdown
   - 📁[InCS](/{work}/MyProtocolDescription/InCS)
   	- 📁[Client](/{work}/MyProtocolDescription/InCS/Client) ⛔
   	- 📁[Server](/{work}/MyProtocolDescription/InCS/Server) [](/{projects}/server/protocol/)
   ```

   Then run `AdHocAgent .\MyProtocolDescription.md`. AdHocAgent copies `gen`, `lib` and the license file of `Server` into
   `{projects}\server\protocol\`. Add `protocol/gen` and `protocol/lib` to the source folders of your build. After this, each
   generation uses the same routes for deployment. → [Step 6](GETTING_STARTED.md#step-6-generate-the-first-code),
   [Step 7](GETTING_STARTED.md#step-7-deploy-the-first-code-into-your-project)

> [!IMPORTANT]
> - Give AdHocAgent only your description files. Do not give it `Meta.cs`: the vocabulary is built into AdHocAgent.
> - Route each host to a folder that holds only generated code, for example a `protocol` folder next to your sources.

### Start from a schema you already have

If another schema language already describes your messages, start from a converter. The AdHoc-Protocol organization has
[ready converters](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol) that turn such a schema into an AdHoc
description, and each converter is a separate open-source repository. In step 4, use the result in place of the template. The
result is a start that you improve by hand, not a finished protocol. Examine what the converter wrote, and then add what the source
schema cannot declare, for example hosts and languages, connection states, sessions and transform chains.

| Converter | Reads | Where such schemas are found |
|:--|:--|:--|
| [OpenAPI-to-AdHoc](https://github.com/AdHoc-Protocol/OpenAPI-to-AdHoc) | OpenAPI 3.x and Swagger 2.0 documents | REST APIs |
| [Protobuf-to-AdHoc](https://github.com/AdHoc-Protocol/Protobuf-to-AdHoc) | Protocol Buffers `.proto` and gRPC services | RPC services |
| [Thrift-to-AdHoc](https://github.com/AdHoc-Protocol/Thrift-to-AdHoc) | Apache Thrift IDL | services, the Hadoop stack |
| [Avro-to-AdHoc](https://github.com/AdHoc-Protocol/Avro-to-AdHoc) | Apache Avro schemas and protocols (`.avsc`, `.avpr`) | data pipelines, Kafka |
| [FlatBuffers-to-AdHoc](https://github.com/AdHoc-Protocol/FlatBuffers-to-AdHoc) | FlatBuffers schemas (`.fbs`) | games, Apache Arrow |
| [ASN1-to-AdHoc](https://github.com/AdHoc-Protocol/ASN1-to-AdHoc) | ASN.1 modules, X.880 operations included | telecom, PKI, X.500 |
| [FIX-to-AdHoc](https://github.com/AdHoc-Protocol/FIX-to-AdHoc) | FIX SBE schemas and QuickFIX dictionaries | electronic trading |
| [ROS2-to-AdHoc](https://github.com/AdHoc-Protocol/ROS2-to-AdHoc) | ROS 2 `.msg`, `.srv` and `.action` interfaces | robotics |
| [MAVLink-to-AdHoc](https://github.com/AdHoc-Protocol/MAVLink-to-AdHoc) | MAVLink dialect XML | drones, flight stacks |
| [DSDL-to-AdHoc](https://github.com/AdHoc-Protocol/DSDL-to-AdHoc) | OpenCyphal and DroneCAN DSDL | vehicle buses |
| [CRSF-MSP-to-AdHoc](https://github.com/AdHoc-Protocol/CRSF-MSP-to-AdHoc) | CRSF and MSP firmware headers | RC links, flight controllers |
| [DBC-to-AdHoc](https://github.com/AdHoc-Protocol/DBC-to-AdHoc) | Vector CAN databases (`.dbc`) | automotive CAN buses |
| [Matter-to-AdHoc](https://github.com/AdHoc-Protocol/Matter-to-AdHoc) | Matter (CSA) cluster XML | smart home devices |
| [LwM2M-to-AdHoc](https://github.com/AdHoc-Protocol/LwM2M-to-AdHoc) | OMA LwM2M object XML | IoT device management |

Each converter has the GitHub topic [`adhoc-converter`](https://github.com/topics/adhoc-converter).
→ MANUAL: [Descriptions from other schema languages](MANUAL.md#descriptions-from-other-schema-languages)

## What AdHoc solves

*The code that a networked system needs in addition to its own logic, and the declarations that replace this code*

Most of the code in a networked system is not business logic, but code that moves data:

- serializers and parsers in each language,
- a dispatch switch on each connection,
- checks that a message can arrive now,
- reconnect and replay,
- retransmission on links that lose data,
- routers in front of ports,
- version branches,
- proxies that parse and encode again,
- chunking for payloads that are too large for memory.

Programmers write all of this code by hand, separately on each side and in each language, and only their discipline keeps the
sides in step. In AdHoc, you declare what you need, and the generator writes this code for each side and each language.

![Hand-written plumbing compared with AdHoc declarations. On the left is a tall gray stack of eleven blocks, with the title "Written by hand - per message, per side, per language". Two offset copies are behind the stack. The stack has a tab for each language: C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart and Python. The blocks, from top to bottom, are these. An encoder and a decoder for each message. A dispatch switch and "may this arrive now?" flags. Correlation ids and a map of pending calls. Reconnect, session restore and a resend queue. Sequence numbers, acks and a retransmit window. Chunking and temp files for big payloads. Compression and cipher wrappers. A store that decrypts, decodes and encodes again. A proxy that parses and holds the keys. A router in front, or a port for each service. A version field with if (version >= 3) branches. A note under the stack says that all of this is multiplied by both sides of each connection and kept in step by hand. On the right is an orange card with the title "Declared once - one line in the description". It has one line for each block, and an arrow connects each block to its line. The lines are these. class Order { [MinMax(1, 100)] byte quantity; }. [L____________<Shopping, Login>] struct Start { }. (L____________, Pong) ping(Ping req). [Resumable(30 * 60)] and Resumable<Client, Order>. [UDP<Samples>(10 * 60)]. [S(200_000)] Stream feed. [Zstd, ChaCha20]. [ToStream<FromCamera>] Snapshot snapshot. VirtuallyConnects<Operator, Fleet, Edge>. Multiplex<(Telemetry, TelemetryV2, Console)>. struct VehicleV2 : Host, a new generation. An arrow goes from the card to a yellow band at the bottom. The band says: generated for each host, in each language of that host, with the same bytes on the wire. Your code defines what a pack means and what a state starts, in injection points that smart merge keeps.](docs/img/readme-hand-vs-declared.svg)

### The code you no longer write

| What the system needs | Written by hand | Declared in AdHoc | More |
|:--|:--|:--|:--|
| **Messages as bytes, in every language** | an encoder and a decoder for each message and language, kept in step by tests | `class Order { long item; [MinMax(1, 100)] byte quantity; }`: the code of both ends, in each language of each host. `quantity` uses 7 bits on the wire. | [Designed bytes](#designed-bytes-encodings-that-follow-your-declarations) |
| **Dispatch and the order of messages** | a switch on a type field, and flags that each handler checks, on both sides | `[L____________<Shopping, Login>] struct Start { }`: one state machine, generated for both ends. A pack that the state does not allow is refused. | [Conversations](#conversations-connections-actors-states-rpc) |
| **Requests and replies** | correlation ids, a map of pending calls, cleanup | `(L____________, Pong) ping(Ping req);`: the reply is checked against the state and goes to the code that sent the request | [Conversations](#conversations-connections-actors-states-rpc) |
| **A dropped connection** | reconnect, session restore, acknowledgments, a resend queue, deduplication | `[Resumable(30 * 60)]` parks a lost session for up to 30 minutes. `Resumable<Client, Client.Order>` makes the orders arrive one time and in order. | [Sessions](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **Lossy radio links** | sequence numbers, acknowledgments, a retransmit window | `[UDP<Samples>(10 * 60)]`: over UDP, all packs except the samples are guaranteed | [Sessions](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **Big and live payloads** | whole bodies in memory, temporary files, chunking by hand | `[S(200_000)] Stream feed;`: up to the cap that you declare (here 200 000 bytes). The data goes from your source to your sink through the two fixed buffers of the connection, and is never in memory as a whole. | [Streams](#streams-any-size-through-fixed-buffers) |
| **Compression and encryption** | wrapper code at each call site | `[Zstd, ChaCha20]` on a pack, on a field that holds a pack, a string or a `Stream`, or on a whole connection | [Transform chains](#transform-chains-compression-and-encryption-as-attributes) |
| **Stores and archives** | decrypt, decode, store, and encode again on the way out. As a result, the store needs the schema and the keys. | `[ToStream<FromCamera>] Snapshot snapshot;`: the store gets raw bytes that it never parses. `[FromStream<…>]` sends them on, and the far end gets the `Snapshot`. | [Trims](#trims-stores-that-keep-bytes-they-never-parse) |
| **Gateways and proxies** | a proxy that parses and serializes again, holds the keys and must be built again after each change | `VirtuallyConnects<Operator, Fleet, Edge>`: a generated relay on `Edge` forwards the bytes and does not decode them | [Virtual connections](#virtual-connections-and-relays-middle-tiers-that-cannot-read) |
| **Many services on one port** | a router in front, or a port for each service | `Multiplex<(Telemetry, TelemetryV2, Console)>`: the first byte of a socket selects the connection. With `HTTP<Host>` in it, the same port also serves the page and WebSocket for a browser | [Multiplexing](#multiplexing-one-port-many-peers-many-generations) |
| **Versions in the field** | a version field and `if (version >= 3)` in each handler | a new generation is a new host with its own connection. The old host stays frozen. Both hosts use one port. | [Evolution](#evolution-a-new-generation-is-a-new-host) |
| **A cluster's own protocol** | a second, internal protocol for the traffic between the servers of the cluster | `Connects<Fleet, Fleet>`: two hosts of one type, next to their clients | [Ready solution R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) |
| **Your code after regeneration** | copy and paste into each new version, and guesses about which programs an edit breaks | injection points and smart merge keep your code, with backups. `AdHocAgent .\MyProtocol.cs~` names the hosts that an edit affects. | [Deployment](#deployment-routes-smart-merge-backups) · [Impact report](#impact-report-which-hosts-an-edit-reaches) |

You write only the code that nobody else can write:

- what a received pack means,
- what starts when the conversation enters a state,
- what a timeout does,
- your own data structures.

AdHoc can also serialize directly from these structures, with no copy into generated objects
([Hosts](#hosts-generated-objects-or-your-own-structures)).

A pack is not only for the network. The generated code that sends packs through a connection can also write them to your own
storage format and read them back.

### Where AdHoc pays off

![The same declarations in three worlds. There are three columns of everyday problems, and each problem has the number of its ready solution. Column 1, devices and the field, with C, C++, Rust, Go, C# or Java on devices. Each byte costs airtime (R13). No event is lost on a dropout (R4). Sure commands, fresh samples (R5). Generations, no version field (R2). OTA updates of any size (R10). Moves only when armed (R14). Video that gives way to alerts (R19). Serial links that resync (R22). Column 2, backends and clusters, with servers in any language except TypeScript. One public port, many services (R3). Cluster protocol on the same port (R16). Store bytes that it cannot read (R1). Compress one time, fan out (R11). Audit without the payload (R17). Each role sees its own messages (R12). Ingest into your structures (R15). One pack, many recipients (R20). Store and broadcast at the same time (R21). Column 3, apps and browsers, with clients in each language. Live dashboards, push in both directions (R7). Jobs with progress, cancel and deadline (R8). Subscriptions with leases (R9). Rooms, presence, turn-taking (R18). Private hosts through a gateway (R6). Orders survive an unreliable network (R4). Video, with commands that never wait (R19). One tick to each player (R20). Under the columns, an orange bar (one description, one C# file) feeds a yellow bar (generated code in ten languages, one protocol, the same bytes). The yellow bar feeds all three columns. A footnote says: devices (firmware, gateways, industrial PCs, vehicle computers) in C, C++, Rust, Go, C# or Java. A TypeScript host always dials.](docs/img/readme-domains.svg)

The same small set of declarations solves problems on devices, in backends and in apps. Each problem below has a
[ready solution](#ready-solutions) that gives the declaration, the behavior at runtime and the limits:

- **Devices and the field.** [Telemetry in very few bytes](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
  [no event lost on a cellular dropout](#r4-a-client-that-never-loses-an-order-or-an-event) ·
  [UDP that guarantees the important packs](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
  [firmware generations without version fields](#r2-versioning-without-version-fields) ·
  [OTA updates of any size](#r10-files-media-and-ota-updates-of-any-size-resumable) ·
  [no command out of order](#r14-protocol-enforced-workflows-no-command-out-of-order). On the device side, the host is firmware, a
  gateway, an industrial PC, a vehicle computer or a service laptop. It is written in C, C++, Rust, Go, C# or Java.
- **Backends and clusters.** [One public port](#r3-one-public-port-for-many-services) ·
  [a cluster mesh on the same port](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
  [object storage that keeps bytes it cannot read](#r1-object-storage-that-keeps-bytes-it-cannot-read) ·
  [a log broker that compresses one time](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
  [an audit tier that does not see the payload](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
  [hosts that know only what they need](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
  [ingest into your own structures](#r15-ingest-straight-into-your-own-data-structures).
- **Apps and browsers.** [Live dashboards](#r7-live-dashboards-and-consoles-in-the-browser) ·
  [long jobs](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
  [subscriptions with fan-out](#r9-fan-out-subscriptions-with-leases) ·
  [chat and collaboration](#r18-chat-and-collaboration-rooms-presence-turn-taking) ·
  [a gateway that never needs a schema update](#r6-a-gateway-that-never-needs-a-schema-update).

AdHoc is made for systems that send large amounts of data between peers that you deploy and can list. Typical fields of use are
trading and market data, game servers, telemetry and the IoT, and industrial and scientific data acquisition. Other typical fields
are real-time analytics, streaming media, telecom, back-office systems and services that communicate with each other. AdHoc's own
protocol (the link between AdHocAgent and the generator) is also an AdHoc description: [`AdhocProtocol.cs`](AdhocProtocol.cs).
[When AdHoc is not the right tool](#when-adhoc-is-not-the-right-tool) states where AdHoc is the wrong choice.

## How AdHoc is organized

*Pipeline: **description → AdHocAgent → generator → code per host → deployment → runtime** · Model: **project → host → connection →
actor → state → branch → pack → field → bytes***

Three pictures explain AdHoc as a whole:

- the pipeline, which turns a description into code,
- the model, which shows the parts of a description,
- the runtime, on which the generated code runs.

After the three pictures, a complete description is explained line by line.

### The pipeline: a description in, code for every host out

![The AdHoc pipeline as a U. Your computer is on the left, and the AdHoc cloud is on the right. The top row goes to the server. 1: the description file MyProtocol.cs, a normal C# file in a .NET project, which your IDE checks. 2: AdHocAgent. It compiles the file with Roslyn and checks the AdHoc rules. It stops at the first error, and it writes the numbers tables back into the file. An arrow with the label "upload: description + UUID" goes to the cloud. Its note says "nothing leaves your machine until the description passes". 3: the generator, a cloud service. It makes code for each host in each language of that host, in ten languages from C to Python. The bottom row goes back. 4: the received folder, with one folder for each language and each host. A host folder contains gen, lib and demo. 5: the deployment, which MyProtocol.md controls. It routes the files to your folders, keeps your code with smart merge and makes backups with restore scripts. 6: your projects. You build each project from gen, lib and your code. A dashed arrow goes from your projects back to the description, with the text: description changed? run steps 2-5 again. Below, at runtime, a Server in C# and a Client in TypeScript send packs to each other as bytes through a connection. Colors show the owner: orange is yours, gray is AdHocAgent, purple is the AdHoc service, yellow is generated.](docs/img/dev-01-pipeline.svg)

| Step | Where | What happens |
|:--|:--|:--|
| **1. Description** | your IDE | A normal C# file in a .NET project. You write it with the AdHoc vocabulary from [`Meta.cs`](src/Meta.cs): `Host`, `Connects<L, R>`, branch attributes and field attributes. Your IDE compiles and checks it as you type. |
| **2. AdHocAgent** | your computer | AdHocAgent compiles the description with Roslyn, checks it against all AdHoc rules and stops at the first error. It sends nothing from your computer until the description has no errors.<br>AdHocAgent also writes the **numbers tables** back into the file: the identities of packs, hosts, connections, actors and states. |
| **3. Generator** | the AdHoc cloud, or on request a device on your network | AdHocAgent signs in with your personal volatile UUID and uploads the description. The generator writes the code of each host, in each language of that host.<br>The device runs the same generator, and your descriptions and the generated code stay in your network. |
| **4. Received folder** | your computer | One folder for each language (`InCS`, `InJAVA`, `InTS`) that holds one folder for each host in that language. A host folder contains `gen/` (the protocol code), `lib/` (the runtime library) and `LICENSE-GRANT.md`. |
| **5. Deployment** | your projects | A Markdown instructions file routes the received files into your projects. **Smart merge** moves your code in **injection points** into the new files. Before a deployment overwrites or deletes files, AdHocAgent makes backup copies of them, with restore scripts. |
| **6. Runtime** | your programs | Each host is your program. You build it from the generated code, the runtime library and your code. |

When the description changes, do steps 2 to 5 again. Before you do this, `AdHocAgent .\MyProtocol.cs~` can tell you which hosts
the change affects ([Impact report](#impact-report-which-hosts-an-edit-reaches)).

→ MANUAL: [The pipeline](MANUAL.md#the-pipeline-from-a-description-to-running-code) · [AdHocAgent](MANUAL.md#adhocagent) ·
[What AdHoc generates for each host](MANUAL.md#what-adhoc-generates-for-each-host) ·
[Deployment and smart merge](MANUAL.md#deployment-and-smart-merge)

### The model: nine layers, from the project down to the bytes

![The AdHoc model as a ladder of nine layers, from top to bottom. Each layer shows the C# construct that declares it. Project: interface Telemetry, the whole system. Host: struct Sensor : Host, one program and its languages. Connection: interface Link : Connects<Sensor, Collector>, the link between two hosts. Actor: interface Name : Actor, one conversation (many run at the same time). State: struct Idle { }, a step that tells who can send what now. Branch: [L____________<Waiting, Sensor.Reading>], the packs that one side can send, and the next state. Pack: class Reading, the unit that goes on the wire. Field: [MinMax(-40, 125)] short celsius, a typed value that is known by its place. Bytes: a strip with a wire id and then the fields. Brackets put the rungs into three groups: topology (who exists, who talks), conversation (what can be sent when) and data (what is sent). Two dashed purple arrows end at the pack rung. One comes from the branch rung, with the label "selects packs". The other comes from the host rung, with the label "declares packs (or the project does)". A note says: a branch does not contain packs. It selects packs that are declared in the project or in a host, outside all connections.](docs/img/dev-01-model-layers.svg)

| | Layer | Declared as | What it is |
|:--|:--|:--|:--|
| **Topology** | Project | a top-level `interface` in a namespace | the whole system, and the protocol of all its parts |
| | Host | `struct Server : Host`, with its languages in the doc comment | one program of the system |
| | Connection | `interface Link : Connects<Client, Server>` | the link between two hosts, and all that is sent through it |
| **Conversation** | Actor | the states of a connection body, or `interface Job : Actor` | one independent conversation. Many actors can run at the same time on one connection. |
| | State | an empty `struct` | one step of a conversation: which packs each side can send now |
| | Branch | an attribute on a state: `[L____________<Next, Packs>]`, `[____________r<Packs>]` | the packs that one side can send in the state, and the state that comes after the pack is sent |
| **Data** | Pack | a `class` | the unit that is sent, received or stored |
| | Field | an instance field: `[MinMax(-40, 125)] short celsius;` | a typed value inside a pack |
| | Bytes | generated | the pack's wire id, then its fields |

The ladder is more than a nesting of layers. Two rules also apply:

- **Packs are data.** You declare packs in the project or in a host, outside all connections, and a branch only refers to them. If
  a branch sends a pack, the pack gets a **wire id**: the number that goes before the pack on the wire. A pack that no branch sends
  can still be the type of a field.
- **Fields are known by their place, and names are not sent.** A field also has no tag. The generator keeps two sequences of
  fields:
  - single primitives (numbers, `bool`, enums, Value Packs),
  - strings, collections, fields of a pack type and nullable fields.

  The order of the fields in each sequence is the wire format, and the identities of packs and hosts are in the numbers tables.
  For this reason, if you rename a pack or a host with the IDE, nothing changes on the wire:

  ```csharp
  class Position { float lat; float lon; }                 // deployed
  class Position { float lon; float lat; }                 // ✗ another pack: both ends read each other's latitude as longitude
  class Position { float lat; string? name; float lon; }   // ✗ another pack: a new field, at any position
  class Place    { float lat; float lon; }                 // ✓ renamed in the IDE: the same pack on the wire
  ```

→ MANUAL: [The model](MANUAL.md#the-model-from-the-project-down-to-the-bytes) ·
[From C# constructs to AdHoc entities](MANUAL.md#from-c-constructs-to-adhoc-entities) ·
[What changes the wire and what does not](MANUAL.md#what-changes-the-wire-and-what-does-not) ·
[Glossary](MANUAL.md#glossary-of-adhoc-terms)

### The runtime: generated code on two buffers per connection

![One host at runtime, in three layers. At the top, your code calls send(pack) and has your handlers. In the middle is the generated code. It has a sending queue of packs, a transmitter and a receiver. The receiver maps the id to a pack handler and reads the fields in place. The generated code also has the connection with its actor in its current state, with #region slots for your code. At the bottom is the runtime library. It has the transport (TCP, WebSocket or UDP) with one send buffer and one receive buffer of bufferSize bytes, and the socket. The transmit loop starts at the socket, which asks for bytes. It goes through the transmitter and back to the socket. The transmitter writes the id and the fields of the first pack in the queue into the send buffer. The receive loop goes from the socket through the receive buffer and the receiver to the actor and your handlers. One pack goes to the peer host as chunks of the buffer size: chunk 1, chunk 2, chunk 3. It is never one byte array. A legend says that each loop handles one event at a time and completes it. The two loops can run on different threads. A handler that blocks stops its loop. The caption says: on this path, the resident memory is 2 buffers for each connection and a small state of the serializer and the parser. This is true for all pack sizes. Additional memory is for concrete pack objects, the journal of guaranteed delivery and the codec contexts.](docs/img/dev-01-runtime.svg)

- **The socket pulls the bytes to send.** `send(pack)` only puts the pack in the queue. When the socket can take bytes, the generated
  transmitter writes the id and the fields of the pack directly into the send buffer. The next fill continues where the last one
  stopped, if necessary in the middle of a field. A pack never exists as one byte array.
- **The receiver starts with the first bytes.** The receiver reads the pack id and selects the generated handler of that pack,
  which reads the fields at their place in the receive buffer. If the buffer ends in the middle of a value, the part that arrived
  waits in a small parser state.
- **Memory does not increase with the size of the pack.** A connection has one send buffer, one receive buffer and a small state.
  Your code sets the size of the buffers (in C#, the default is 1024 bytes). A status of 64 bytes and a `Stream` of one gigabyte go
  through the same two buffers. Pack objects, the journal of guaranteed delivery and the contexts of compression and cipher stages
  are counted separately.
- **Two loops, one event at a time.** Each direction handles its events (packs and timeouts) one at a time, and completes each event
  before the next one. The handlers of one direction never race and need no locks. Only the state that both directions share
  needs coordination.
- **`send` returns a boolean. Check it.** `true` means that the pack is in the sending queue. `false` means that the pack was not
  queued and will not be sent. Most often the queue is full. The connection can also be closed or closing. Never ignore `false`.
  Sometimes the right answer is to wait in a loop until the queue has a free place. Stop waiting if the connection closes. Do this
  only on a thread of your own, never inside a handler. In many runtimes (Java, TypeScript, a host without an operating system), the
  thread that runs the handlers of a connection also sends its bytes. A handler that waits for a free place waits for itself, and
  the process hangs.
- **A burst of packs goes as one pack.** The sending queue has a fixed number of places (`[SendQueue]`: 128 by default, 32 in
  TypeScript and Dart). Some events produce an avalanche of packs at once: a player teleports into a crowd, a client reconnects with
  a thousand subscriptions, a scan finds many changes. Do not give such an avalanche to `send` one pack at a time, and do not make
  the queue longer for a rare peak. Find these events when you design the protocol, and declare one pack that carries the whole
  avalanche in its collections, one array for each kind of item. This pack takes one place in the queue, and its id is sent once.
  However large it is, it goes through the send buffer in portions, like any other pack.

The program of a host has four parts:

- the generated code, which each generation replaces,
- the runtime library, which is copied without changes,
- your code in injection points, which smart merge keeps,
- your code around the generated code, which stays yours.

See [What you write and what is generated](#what-you-write-and-what-is-generated).
[Read in place, constant memory](#read-in-place-constant-memory) compares this model with whole text bodies.
[The runtime engine](#the-runtime-engine-bytes-pulled-through-two-buffers) explains timing and threads.

→ MANUAL: [The runtime model: one buffer per direction](MANUAL.md#the-runtime-model-one-buffer-per-direction) ·
[Generated code and your code at runtime](MANUAL.md#generated-code-and-your-code-at-runtime)

### What a description looks like

The [shop at the top of this page](#adhoc) is a complete description that passes all checks of AdHocAgent. The list below shows
what each part becomes and what happens at runtime:

![What the Shop description becomes. On the left is the description in a short form, without braces, doc comments and numbers tables. It is an orange code card with the title "Shop.cs - the whole system" and seven numbered markers. 1: struct Client : Host, InTS and InCS. 2: struct Server : Host, InJAVA. 3: [MinMax(1, 100)] byte quantity in class Order. 4: [Resumable(30 * 60)] on interface Link : Connects<Client, Server>. 5: the branch attribute of the state Start, [L____________<Shopping, Client.Login>]. 6: the RPC line (L____________, Pong) ping(Ping req). 7: interface Orders : Resumable<Client, Client.Order>. On the right is what is generated and what occurs at runtime. At the top are three yellow host cards: Client in TypeScript, Client in C#, Server in Java. Each card has the packs, the Link connection, its state machine and the ping actor. In the middle is one state machine, which is generated into both hosts. From Start, Login from the client leads to Shopping. In Shopping, a loop for Order from the client and a loop for Welcome and Accepted from the server keep the state. All other packs are refused before they are sent. Next to it is ping: one actor for each call, from a pool, which goes through Call, Ping, Reply, Pong, End. The reply goes to the caller. Below is an Order without a note on the wire, as a strip. It has the id, item in 8 bytes, quantity in one byte with 7 bits used, and one byte of null bits. This is 10 bytes after the id, with no names and no tags. An absent note costs 1 bit. At the bottom is a timeline. On socket 1, the orders O1 and O2 go through, and O3 is lost in transit. The session is parked for 30 minutes at most, with its actors, states, your objects and the journal. On socket 2, the client sends Login with its session id, and the server calls reclaim. The conversation is in Shopping again, and O3 is sent again one time. The code of the server sees O1, O2 and O3, each one time, in order.](docs/img/readme-shop-walkthrough.svg)

- **Project and hosts.** `Shop` is the project. Its namespace becomes the root namespace (or package) of the generated code.
  `Client` and `Server` are hosts: the programs of the system. The doc comments of the hosts name their languages: TypeScript and
  C# for the client, Java for the server.
- **Packs.** Each class here is a pack, and each host declares the packs that it sends. `Ping` and `Pong` are an exception: they are
  declared in the project, so they are common packs that each host can use. `[MinMax(1, 100)]` gives `quantity` 100 possible
  values, so it uses 7 bits. Like all strings, `note` can be absent, and an absent `note` costs one null bit. An `Order` without a
  note is 10 bytes after its pack id, with no field names or tags. That is 8 bytes for `item`, one for the bits of `quantity` and
  one for the null bits.
- **Connection and branches.** `Link` connects `Client`, the left host, and `Server`, the right host. In a branch name, `L` or `l`
  means that the left host sends, and `R` or `r` means that the right host sends. A capital letter moves the conversation to the
  state that is named first, and a small letter keeps the state. You put these five forms on a state:

  | Branch | Who sends | After the pack |
  |:--|:--|:--|
  | `[l____________<Packs>]` | the left host | the state stays |
  | `[L____________<Next, Packs>]` | the left host | both sides move to `Next` |
  | `[____________r<Packs>]` | the right host | the state stays |
  | `[____________R<Next, Packs>]` | the right host | both sides move to `Next` |
  | `[_____lr_____<Packs>]` | either host | the state stays |

  `Packs` is one pack or a tuple, for example `(Order, Cancel)`. `Next` can also be `End` (the instance of an actor ends) or
  `Close` (the connection closes).
- **States.** The conversation starts in `Start`, the first declared state. In `Start`, only the client can send, and it can send
  only `Login`, which moves both sides to `Shopping`. In `Shopping`, the client sends orders, and the server sends `Welcome`,
  `Accepted` and `Catalog`, as often as necessary. Both hosts get this state machine, and a pack that the current state does not
  allow is refused before it is sent.
- **RPC.** `ping` declares a request and its reply in one line. AdHocAgent turns it into a separate actor with the states `Call`
  and `Reply`. Each call is an instance from a pool, so many calls can be in progress at the same time as the shop conversation.
  Each `Pong` goes to the code that sent the request.
- **Session.** With `[Resumable(30 * 60)]`, a lost socket does not end the session. An identified session is parked for up to 30
  minutes, with its actors, its states and the objects that your code attached. The client connects again and logs in again with
  the session id that it got in `Welcome`. The server's `Login` handler calls `reclaim`, and the conversation continues in
  `Shopping`.
- **Guaranteed orders.** `Resumable<Client, Client.Order>` makes the client keep each `Order` in a journal until the server
  confirms it. After the reclaim, the client resends the orders that were lost in transit. The server's code sees each order one
  time, in order.
- **Numbers tables.** On the first run, AdHocAgent writes two tables above `interface Shop`. The first table gives numbers to the
  packs, and wire ids to the seven packs that branches send. The second table gives numbers to the project, its hosts, its
  connection and its actors. The listing above does not show the two tables or the short marks that AdHocAgent adds to the branch
  attributes.

`AdHocAgent .\Shop.cs` receives three host folders: `InTS/Client`, `InCS/Client` and `InJAVA/Server`. Each folder contains `gen/`,
`lib/` and `LICENSE-GRANT.md`. Each part of this file has a section in [Capabilities](#capabilities).
[Getting started](#getting-started) shows the first run step by step.

→ MANUAL: [The description file](MANUAL.md#the-description-file) · [Packs](MANUAL.md#packs) ·
[Narrowing a field with MinMax](MANUAL.md#narrowing-a-primitive-field-with-minmax) ·
[Branches and the branch attributes](MANUAL.md#branches-and-the-branch-attributes) · [RPC methods](MANUAL.md#rpc-methods) ·
[Identity and reclaim](MANUAL.md#identity-and-reclaim) · [Guaranteed delivery](MANUAL.md#guaranteed-delivery) ·
[Numbers tables](MANUAL.md#numbers-tables)

## Why a binary protocol, not HTTP

*A comparison of two approaches: request/response with text bodies, and the binary packs of AdHoc on long-lived connections. Each
AdHoc number below is calculated from the rules in [MANUAL.md](MANUAL.md).*

Request/response with a text body is easy to read and quick to start with, but every message pays a cost for this:

- the field names go in each message,
- a parser reads each byte many times,
- the whole body is in memory,
- the server can only answer,
- after a dropped connection, the result of some requests is not known.

AdHoc uses a different approach. Packs are binary, both ends know their layout in advance, and a connection carries whole
conversations. AdHoc generates the code that makes this as easy as the text approach.

| | Request/response, text body | AdHoc |
|:--|:--|:--|
| A field on the wire | its name, then its value written as text | only its value, in the bits that its declared range needs |
| How a message is read | buffer the body, tokenize, match names, convert digits, build objects | each field is read from the receive buffer when it arrives |
| Memory for a message | increases with the message | two fixed buffers for each connection, for all sizes |
| Who can send | the client asks, the server answers | each side, in many conversations at the same time |
| Rules of the exchange | checked again by hand in each handler | one generated state machine, the same on both ends |
| A dropped connection | requests with an unknown result, retries, duplicates | the session is parked and then continues. The packs that you select arrive one time, in order. |
| Large or endless data | a whole body. Binary content is encoded again as text. | a `Stream` field in chunks, through the same two buffers |
| Routing and versions | host, path and version on each request | on a shared port, one byte for each socket. On a port of its own, none. |

### Fewer bytes on the wire

On the wire, a pack is its id followed by its fields, with no gaps, no names, no tags and no length. A field is known by its
position, and its declared range sets its width. The `Reading` pack below is a worked example from MANUAL:

```csharp
class Reading
{
    string?                 label;
    ushort                  sensor;
    [MinMax(-11, 75)] short celsius;   // 87 values: 7 bits
    bool                    alarm;     // 1 bit
    [X(2_000, 20_000)] int  pressure;  // a varint measured from 20 000
    uint?                   sequence;  // absent: one null bit
    [D(16)] ushort[,]       samples;   // at most 16 items: a 1-byte length
}
```

Set `label = "ok"`, `sensor = 513`, `celsius = 20`, `alarm = true`, `pressure = 20 001`, `samples = [1, 2]`, and keep `sequence`
absent. Then the pack is **15 bytes**, with a pack id of one byte. The same data as a text body is **86 bytes**:
`{"label":"ok","sensor":513,"celsius":20,"alarm":true,"pressure":20001,"samples":[1,2]}`. Of these bytes, 56 are the field names with
their quotes and colons. Sent as a request, this body also needs a minimal request line and headers: `POST /r HTTP/1.1`,
`Host: h`, `Content-Length: 86` (49 bytes). The minimal reply to the request is `HTTP/1.1 204 No Content` (27 bytes). The total
is **162 bytes**, more than ten times as many.

![One Reading sent in two ways, drawn to scale. At the top is a request/response exchange of 162 bytes. It has a minimal request line and headers of 49 bytes, a text body of 86 bytes, and a minimal reply of 27 bytes. In the text body, 56 bytes are the field names with their quotes and colons. At the bottom is the same Reading as an AdHoc pack of 15 bytes, enlarged byte by byte. It has the pack id, sensor in 2 bytes, and celsius and alarm in one bit-field byte. Then it has a second bit-field byte with the length bit of pressure, the one payload byte of pressure, and a byte of null bits. Last are the label "ok" in 3 bytes and samples in 5 bytes. AdHoc sends no reply if the protocol does not declare one.](docs/img/readme-bytes-vs-text.svg)

These rules give the 15 bytes:

- **The range of a primitive field sets its width, not its type.** `[MinMax]` stores `value - min`. A span below 128 becomes a bit
  field of a few bits, which is packed together with the other bit fields of the pack. A span up to 255 uses one byte. A wider span
  uses exactly the number of bytes that it needs: 80 000 values use 3 bytes.
- **A varint is measured from the point where its values cluster.** `[A]`, `[V]` and `[X]` name a floor, a ceiling or a center.
  Only the distance from that point goes on the wire. `pressure = 20 001` costs one payload byte and a length bit, but the text
  `20001` costs five bytes. The declared range is a hard limit. In `[X]`, the bound comes first and the center second:

  ```csharp
  [A(1_000, 9_000)]  short chunk_len;   // mostly near the floor 1 000; sent as value - 1 000
  [V(30_000, 0)]     int   lease;       // mostly near the ceiling 30 000; sent as 30 000 - value
  [X(2_000, 20_000)] int   pressure;    // ✓ 18 000 … 22 000 around 20 000
  [X(50, 20_000)]    int   pressure;    // ✗ only 19 950 … 20 050, and refused: a span that fits one byte wants [MinMax]
  ```
- **Values keep their natural width.** A `DateTime` is 6 bytes, but the text `2026-10-04T20:57:49.014Z` is 24 bytes. A
  `DateTimeDef` for 50 years with a precision of one second is 4 bytes. A SHA-256 in `[D(32)] Binary[]` is exactly 32 bytes, but
  64 bytes as hex text. An absent value costs one null bit, or a spare code in a bit field.
- **A small pack becomes one integer.** If the fields of a pack fit in 64 bits, the pack is a Value Pack. The generator implements it as a
  single primitive, with no object (in TypeScript, only while it fits in 53 bits). A Value Pack writes the same bytes in each
  language.

→ MANUAL: [The layout of a pack on the wire](MANUAL.md#the-layout-of-a-pack-on-the-wire) ·
[Narrowing a field with MinMax](MANUAL.md#narrowing-a-primitive-field-with-minmax) ·
[Varint](MANUAL.md#varint-declaring-where-values-cluster) · [Time types](MANUAL.md#time-types) · [Binary](MANUAL.md#binary) ·
[Absent values](MANUAL.md#absent-values-on-the-wire) · [Value Packs](MANUAL.md#value-packs)

### Read in place, constant memory

Usually, a receiver reads a text body in many passes. The receiver:

- waits for the whole body,
- tokenizes it,
- finds the keys by name,
- converts the digits,
- unescapes the strings,
- builds a generic tree,
- copies the tree into typed objects.

Each pass reads each byte again, and most passes allocate memory.

An AdHoc receiver makes one pass. It reads the pack id and selects the generated handler, which reads each field directly from
the receive buffer, at its declared place. Decoding never waits for the whole pack. A string goes on the wire as its UTF-16 code
units, each as a small varint, so it is never converted to UTF-8 and back.

The transmitter works in the same way, in the opposite direction. `send` only puts the pack in the queue, and the transmitter
writes the pack into the send buffer when the socket can take bytes. The runtime never makes a byte array for the whole
serialized pack, before it sends or after it receives. Both directions work in portions of the socket buffer, and this buffer can be as small as
**256 bytes**. A pack of 1 GB goes through a buffer of 256 bytes in the same way as a pack of 10 bytes.

An abstract pack has no generated object at all. When the pack is sent, the generated code reads each field from your own
structure. When the pack is received, the generated code writes each field into your structure.

![Two receive paths, from left to right. The text path has these stages: socket, the whole body in a buffer, tokenizer, key match by name, digit conversion and unescape. Then come a generic tree, a typed object and validation. A red dot is on each stage that allocates memory or copies the bytes again. The AdHoc path has these stages: socket, one receive buffer that is used again, and the pack id that selects the generated handler. Then each field is read at its declared place, into your object or through your own setters. If the buffer ends in the middle of a value, the part that arrived waits in a small parser state.](docs/img/readme-parse-paths.svg)

For this reason, memory depends on the connection, not on the pack. A connection has one send buffer and one receive buffer, and
your code selects their size (in C#, the default is 1024 bytes). The runtime never allocates a buffer the size of a pack, in
either direction. A `Stream` field of 1 GB uses the same two buffers as the `Reading` of 15 bytes. On the serialization path, 10 000
connections with buffers of 1 KB use about 20 MB.

A pack can be larger than the memory of each host. To allow this, put the bulk of the pack in `Stream` fields, or in an abstract
pack that your code fills piece by piece. When a sink cannot take more data, the transport stops the reads from the socket. The
unread data then waits in the network, not in memory.

![Memory used for one message, compared with the size of the message. Both axes have log scales from 1 KB to 1 GB. A whole text body is a diagonal line that goes up: memory increases with the message. AdHoc is a flat line at two buffers for each connection. A side panel says these facts. 10 000 connections with buffers of 1 KB use about 20 MB. A Stream field of 1 GB uses the same two buffers. A full sink stops the reads, so the data waits in the network. Pack objects, delivery journals and codec contexts are counted separately.](docs/img/readme-constant-memory.svg)

Some memory is outside this path, and MANUAL lists it:

- the objects of concrete packs,
- the journals of guaranteed delivery,
- the contexts of compression and cipher stages.

→ MANUAL: [The runtime model: one buffer per direction](MANUAL.md#the-runtime-model-one-buffer-per-direction) ·
[Receiving](MANUAL.md#receiving-bytes-are-consumed-where-they-land) · [Sending](MANUAL.md#sending-the-transport-pulls-the-bytes) ·
[Memory on the serialization path](MANUAL.md#memory-on-the-serialization-path) ·
[Strings on the wire](MANUAL.md#strings-and-lengths-on-the-wire) ·
[Abstract packs](MANUAL.md#abstract---your-code-holds-the-data)

### Both sides speak, many conversations at once

In request/response, only the client can send first. To get the events of the server, the client must poll, keep requests open, or
use a second channel with its own protocol and login. Parallel operations become parallel requests, and your code must match them
to their replies by hand.

On an AdHoc connection, each branch names the side that sends. `l`/`L` is the left host, `r`/`R` is the right host, and
`_____lr_____` is either host. A function-group actor gives each side one-way functions that are available at all times, with no
actor instance to create or track:

```csharp
interface Notify : Actor
{
    [____________r<(Note, Alert)>]   // the server pushes, whenever it likes
    struct Messages { }

    [l____________<Flag>]            // the device sends, whenever it likes
    struct Flags { }
}
```

Many actors on one connection are independent conversations. For example, a file transfer can run in one actor and a chat in
another, on the same socket.

Where request/response fits, use an RPC method such as `(L____________, Pong) ping(Ping req);`. When the pool has ready
instances, neither side allocates an actor object for each call. The server can also be the side that sends the request.

![Two timelines. On the left is request/response. The client polls the server again and again. A poll finds nothing new. Then an event occurs on the server, and the event waits (an hourglass shows this) until the next poll gets it. The alternative is a second channel with its own protocol and login. On the right is one AdHoc connection between a device and a server. Packs go in both directions, mixed, with a color for each conversation. A login and a Reading are in Actor0. Note and Alert from the server and a Flag from the device are in the Notify function group. Job, Progress and Done are in a stateful job. A ping call has its Pong reply. All of this goes on one socket, with one login and no polling.](docs/img/readme-push-vs-request.svg)

→ MANUAL: [Branches and the branch attributes](MANUAL.md#branches-and-the-branch-attributes) ·
[Function-group actor](MANUAL.md#function-group-actor) ·
[Actors: independent conversations](MANUAL.md#actors-independent-conversations-on-one-connection) ·
[RPC methods](MANUAL.md#rpc-methods) · [Four kinds of actor](MANUAL.md#four-kinds-of-actor)

### A conversation with rules, not stateless calls

A stateless call carries its own context, so each handler must do the same checks again by hand. Is this client logged in? Is
this step permitted now? Is this a late copy of an earlier step?

In AdHoc, the rules are part of the description. States are empty structs, and branches declare which packs each side can send
and to which state each pack leads. Both hosts get the same generated state machine and move to the next state on the same pack,
with no additional pack:

```csharp
interface Work : Actor
{
    int Actor.MaxActiveInstances => 4;   // up to four jobs at once on one connection

    [____________R<Running, Job>]        // the server starts a job
    struct Start { }

    [l____________<Progress>]            // the device reports progress, any number of times
    [L____________<End, Done>]           // ... and ends the job
    struct Running { }
}
```

The current state checks each pack before it is sent. If the state does not allow the pack, it refuses the pack as `DISCARDED_BYSTATE`. On the
receiving side, an unexpected id goes to the receiver's error handler. In an actor with instances, each pack has a 4-bit epoch,
and the receiver uses the epoch to drop late packs from an earlier state. A handler gets the transmitter of the next state, so it
can answer only with the packs that the next state allows. `[Deadline]` and `[Idle]` end a stalled instance, but leave the
connection as it is.

Only the side that **leads** a state can move the conversation to the next state. The leader is the side whose branches in that
state have a capital letter. The other side can send only the stay packs of the state. Two leaders in one state cause a race, and
AdHocAgent refuses such a state:

```csharp
[l____________<Progress>]
[L____________<End, Done>]
[____________R<End, Abort>]    // ✗ "has transitions of both sides, L____________ and ____________R: one side leads a state"
struct Running { }

[l____________<Progress>]
[____________r<Abort>]         // ✓ the server only asks: Abort is a stay pack
[L____________<End, Done>]     //   and the device, which leads Running, ends it
struct Running { }
```

![On the left are stateless calls: three requests (start, progress, done). Each request does the same hand-written steps in orange around one gray action: load the session, check the login, check the phase, act, save. On the right is one AdHoc actor. The device and the server each have a replica of the same generated state machine: Start, Running, End. Both sides move from Start to Running on the one Job pack. They stay in Running on Progress. On Done, they move to End, which releases the pair. Below are two red crosses. First, a Done sent while the actor is still in Start is refused as DISCARDED_BYSTATE before it leaves. Second, a late pack from an earlier state has an old epoch, and the receiver drops it.](docs/img/readme-conversation-vs-calls.svg)

→ MANUAL: [States](MANUAL.md#states-the-phases-of-a-conversation) ·
[The side that leads a state](MANUAL.md#the-side-that-leads-a-state) ·
[What the generator produces for actors and states](MANUAL.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline and Idle](MANUAL.md#per-instance-timers-deadline-and-idle)

### Sessions and delivery that survive a lost socket

When a request/response connection drops, the result of some requests is not known. Did the server receive them? Did it apply them?
Each retry can cause a duplicate, so services add idempotency keys, deduplication tables and a new login at each reconnect.

`[Resumable(seconds)]` separates a session from its socket. If the socket of an identified peer is lost and your code did not close
it, the session is parked. The session's actors, their states and everything that your code attached to them stay, with no socket
and no buffers. The peer connects again, logs in as usual, reclaims the session and continues in the same state.

`Resumable<HOST, PACKS>` adds guaranteed delivery for the packs that you name: these packs arrive one time and in order, even across
a lost socket. On a `[UDP(seconds)]` connection, all packs are guaranteed in both directions, and you list only the packs that can
be lost.

```csharp
[Resumable(30 * 60)]                                                // a lost session waits 30 minutes for its peer
interface Link : Connects<Device, Server>
{
    // ... states and actors ...
    interface FromDevice : Resumable<Device, (Reading, Done)> { }   // these arrive once, in order
}
```

The generated code finds and repairs a lost link with no help from your code:

```csharp
[ReceiveTimeout(30)]                    // a peer silent on the socket for 30 s is gone (60 s when not declared)
interface Chat : Connects<Client, Server> { /* ... */ }
```

- **A quiet link is not a dead link.** You do not write a heartbeat. On an idle link, the generated service pack `Pulse_` (one
  byte) lets the peer know that the link is alive. A link that carries packs sends no `Pulse_`.
- **The client connects again automatically.** A client dials again, with backoff, if its parked session must still send
  guaranteed bytes. It also dials again if its link becomes almost too slow to use while the session needs it.

→ MANUAL: [Connection timeouts](MANUAL.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[When the client dials again by itself](MANUAL.md#when-the-client-dials-again-by-itself)

![A session above two sockets. Socket 1 is lost while packs 4 and 5 are in transit. The session, with its actor in the state Working, is parked for up to the declared number of seconds. On socket 2, the peer logs in and reclaims the session. The actor continues in the same state. Packs 4 and 5 are sent again from the journal of the sender, before 6 and 7. Your code sees each pack one time, in order.](docs/img/tldr-session.svg)

The guarantee has a known cost. The sender copies each guaranteed pack into a journal. The newest bytes are in memory, and the
system maps them to a file. The other bytes go to files of 4 MB, up to `resumable_megabytes` (by default, 100 MB).

On the wire, the receiver sends one `Confirm_` for each 64 KiB of guaranteed packs. `Confirm_` is a service pack that is only its
id: 1 byte with an id of one byte, about 0.002 %. The service packs are generated for the project
automatically, so you do not declare them. The guaranteed pack itself carries no bytes for the guarantee. In request/response, the
same 64 KiB of 15-byte readings are 4 369 requests, and each request waits for its own reply.

<details>
<summary>The journal after a crash or a power loss</summary>

The journal is in files from the first socket of an identified session. After a crash, a kill or a restart, the next process can
take up the session from these files. The session then continues from the point where the last process stopped. If you set
`int resumable_sync_ms => 10;` next to `resumable_megabytes`, a session can continue even after a power loss. Then the runtime
writes the journal through to the disk:

- when a pack is complete and the last sync is 10 ms old or older,
- when the queue becomes empty.

On an NVMe disk, a sync costs 0.3-0.5 ms, and nothing waits for it. With `resumable_sync_ms`, a power loss can lose only the packs
of the last 10 ms, and the receiver is told that these packs are lost. Without `resumable_sync_ms`, a power loss ends the session.

</details>

![The cost to confirm 64 KiB of guaranteed packs of 15 bytes, as two bars on one scale of 1 px for 160 bytes. Request/response: 4 369 replies of at least 27 bytes each, 117 963 bytes in total. AdHoc: one Confirm_ service pack, which is only the pack id. This is 1 byte, about 0.002 percent of the data, and it is thinner than a pixel at this scale. The service packs are generated for the project, and the packs themselves carry no bytes for the guarantee.](docs/img/readme-ack-cost.svg)

→ MANUAL: [What a session is](MANUAL.md#what-a-session-is) · [Parking a session](MANUAL.md#parking-a-session) ·
[Identity and reclaim](MANUAL.md#identity-and-reclaim) · [Guaranteed delivery](MANUAL.md#guaranteed-delivery) ·
[What the guarantee costs](MANUAL.md#what-the-guarantee-costs) · [UDP connections](MANUAL.md#udp-connections)

### Streams instead of whole bodies

A request/response body is one whole unit. Binary content in a text body must be encoded again, and base64 turns 1 GiB into about
1.33 GiB. A live feed with no end cannot go into a request at all.

A `Stream` field goes on the wire as chunks: `[len][data] … [0x0000]`. The runtime reads your source directly into the socket
buffer and writes into your sink. The sender does not need the total size at the start, and the stream ends when its source ends.
Because the framing alone shows the end of the stream, a relay can forward it and a store can keep it, and neither decodes
anything. The framing costs 2 bytes for each chunk, about 0.2 % with buffers of 1 KB. `[S(N)]` sets a cap on the stream, and both
sides apply the cap.

```csharp
class Upload
{
    [D(+255)]          string name;
    [S(1_000_000_000)] Stream bytes;   // up to 1 GB, through the same two socket buffers
}
```

![On the left is a file of 1 GiB as a text body. The bar becomes one third longer when base64 encodes it again. The whole body is in one memory box, or it goes into a temporary file. On the right is the same file as an AdHoc Stream field. Your source feeds one socket buffer of fixed size. A train of chunks goes to your sink, and the train ends with the 0x0000 terminator. Each chunk is a length of 2 bytes and about one buffer of data. A size-cap gate, S(N), is in front of the sink. More than N bytes cause a failure, and both sides check this.](docs/img/readme-stream-vs-body.svg)

→ MANUAL: [Stream framing](MANUAL.md#stream-framing---chunked-and-interruptible) ·
[The size cap](MANUAL.md#the-size-cap-of-a-conduit---sn) ·
[Worked example: an archive of any size](MANUAL.md#worked-example---delivering-an-archive-of-any-size)

### The checks a server would write by hand

A text endpoint accepts any input, so its handlers must check many things:

- the type of message,
- if the fields are present and of the correct type,
- the lengths of strings and lists,
- the size of the body,
- if the call is permitted now,
- how many operations one client runs at the same time,
- the timeouts.

The client does half of these checks again.

In AdHoc, the declarations become checks that run before your handler gets the pack:

| Check | Comes from |
|:--|:--|
| which message this is | the pack id.<br>If the receiver cannot dispatch an id, it closes the connection as a lost link, and a resumable session parks.<br>On a serial line, the receiver drops only that frame. |
| fields present, of the correct type | the layout itself: the description sets the positions, types and null bits |
| string and collection lengths | `[D(+N)]` and `[D(N)]`, 255 by default.<br>The C# runtime refuses a string that is too long before it allocates it. |
| size of a raw stream | `[S(N)]`, on both sides |
| permitted now, not stale | the state guard (`DISCARDED_BYSTATE` when a pack is sent) and the epoch |
| concurrency | `MaxActiveInstances`.<br>If a peer opens one instance more than the limit, the peer is treated as hostile, and the connection is aborted. |
| a stalled peer or step | `[ReceiveTimeout]` on the connection (a peer is gone) and on a state (a step is not done), `[TransmitTimeout]`, `[Deadline]`, `[Idle]` |
| value ranges | published as `MIN` / `MAX` constants.<br>Your code must still check the input before a setter. |

![A simplified receive pipeline of generated gates, from left to right, between the bytes that arrive and your handler. Gate 1: is the pack id known? Gate 2: is the pack permitted in the current state? Gate 3: is the actor instance within MaxActiveInstances and on the current epoch? Gate 4: are strings, collections and streams within their declared limits? Each gate has a red exit below it. Exit 1: the connection is closed as a lost link. A resumable session parks. On a serial line, only that frame is dropped. Exit 2: the error handler gets a report. Exit 3: the connection is aborted, or a stale pack is dropped. Exit 4: refused as an overflow. A timer strip is below: ReceiveTimeout, TransmitTimeout, Deadline, Idle. At the end, your handler gets a typed pack and the transmitter of the next state.](docs/img/readme-checks.svg)

→ MANUAL: [Dispatch by wire id](MANUAL.md#dispatch-by-wire-id-and-uniqueness) · [Strings](MANUAL.md#strings) ·
[Collection limits](MANUAL.md#collection-limits-_defaultmaxlengthof) ·
[Opening an actor instance and its limit](MANUAL.md#opening-an-actor-instance-and-its-limit) ·
[Connection timeouts](MANUAL.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[Range constants](MANUAL.md#range-constants-in-the-generated-code)

### Routing paid once per socket

Request/response routes each request by host and path, and the version goes into a path segment or a header. A handler that serves
two versions must branch on the version.

An AdHoc multiplexer serves many connections of one host on one port. Each socket starts with one byte: the mux id of the host that
dials. This byte is sent one time for each socket, never for each pack. After this byte, the socket is an ordinary link of
its connection.

A new generation of a peer is a new host with its own connection. The old generation stays frozen, and one port serves both
generations. As a result, a handler never needs to ask which version is on the other side.

```csharp
interface Port : Multiplex<(Link, LinkV1)> { }   // Device and DeviceV1 dial the same port
```

The same port can also serve a browser. Add `HTTP<Host>` to the multiplexer: it is not a connection, it says that the port
also sends the page of the host and takes its WebSocket. A browser and the native peers then use one port.

```csharp
interface LampPort : Multiplex<(Control, HTTP<Lamp>)> { }   // the page and WebSocket for a browser, plain TCP for Panel
```

![At the top is request/response: a row of requests. Each request starts with the same gray routing block before its body: method, path with a version segment, host. At the bottom is AdHoc. A multiplexed port reads one byte, the mux id of the dialing host, for each socket and gives the socket to its connection. The byte of Device goes to Link, and the byte of DeviceV1 goes to the frozen LinkV1. After this, the socket carries only packs.](docs/img/readme-route-once.svg)

→ MANUAL: [The first byte of a multiplexed socket](MANUAL.md#the-first-byte-of-a-multiplexed-socket) ·
[The mux id of a host](MANUAL.md#the-mux-id-of-a-host) ·
[HTTP on a multiplexed port](MANUAL.md#http-on-a-multiplexed-port) ·
[Several generations behind one port](MANUAL.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[A new generation is a new host](MANUAL.md#a-new-generation-is-a-new-host)

### Middle tiers that carry what they cannot read

In request/response, a proxy in the middle usually decrypts the traffic and reads all the data that goes through it. A store that
keeps messages parses them, or keeps them as text and parses them again at each read.

AdHoc does this differently:

- **One attribute encrypts the transport.** Put `[Noise]` on a connection: `[Noise(NoiseAttribute.Pattern.NK)]`, `IK`, `XX` or
  `KK`. Both ends of the connection then agree on keys with a Noise handshake and seal each record with ChaCha20-Poly1305. The
  static keys are yours: the generated region "The keys of Noise" returns them, from a file or from the environment. Without
  `[Noise]`, the transport has no additional cost. TLS goes under the transport, and under `[Noise]` too. Your code selects TLS for
  each connection: [Encryption and authentication](MANUAL.md#encryption-and-authentication).
- **TLS or Noise is a question of trust, not of cryptography.** TLS is a good choice when the sides do not know each other. Then
  they get their trust from a third party: certificates, certificate authorities, domain names. Noise is a good choice when both
  ends are yours and you give the keys yourself. The keys are built into the client, or come with the address that the client dials. Then
  you have no certificates to renew, and no versions and ciphers to agree on. TLS with a pinned certificate gives the same type of
  trust, but needs more maintenance: [Choosing what to switch on](MANUAL.md#choosing-what-to-switch-on).
- **Compression and encryption of the content are declarations.** `[Zstd]`, `[ChaCha20]` and your own stages are attributes on a
  field, a pack or a connection. If a pack can never be longer than 1024 bytes (the default limit), AdHocAgent removes its
  compression stage.
- **A relay forwards sealed bytes.** On a virtual connection, the chain runs from end to end. The generated relay forwards the bytes
  with no schema, no key and constant memory.
- **A store keeps what it cannot read.** With a trim, a store can keep a payload as raw bytes, even when the payload is compressed
  and encrypted. The far side still receives the typed object.
- **The costs are known.** A per-pack cipher adds 12 clear bytes to each pack. `[ChaCha20]` alone gives confidentiality, but not
  integrity.

→ MANUAL: [Keys of a cipher](MANUAL.md#keys-of-a-cipher) · [Built-in stages](MANUAL.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[What the built-in stages guarantee](MANUAL.md#what-the-built-in-stages-guarantee) ·
[Virtual connections and relays](MANUAL.md#virtual-connections-and-relays) · [Trims](MANUAL.md#trims)

### Where text and request/response still win

A binary protocol with fields known by position has real costs:

- **The bytes do not describe themselves.** On the wire, only a pack id and the field positions identify the data. On a
  multiplexed port, one byte, the mux id of the host, also identifies the peer. Without the description, you cannot read a captured packet.
- **You cannot add a field in place.** If you add, remove or reorder a field, you get another pack, and you must regenerate and
  deploy both ends together. Peers that you cannot update stay on a frozen generation. This works for peers that you can list,
  but not for an open ecosystem with any number of generations.
- **A varint needs its base in the right place.** With its base in the wrong place, a varint can cost more than a field of fixed
  width. For values that are spread evenly over a range, use `[MinMax]`, not a varint. A varint gives an advantage
  only where values cluster ([Fewer bytes on the wire](#fewer-bytes-on-the-wire) shows both).

Text request/response is the simpler choice in these cases:

- public APIs for clients that you do not know,
- traffic that people examine with generic tools,
- small, rare calls.

See [When AdHoc is not the right tool](#when-adhoc-is-not-the-right-tool).

→ MANUAL: [How packs and peers are told apart](MANUAL.md#how-packs-and-peers-are-told-apart-on-the-wire) ·
[The order of fields is part of the wire format](MANUAL.md#the-order-of-fields-is-part-of-the-wire-format) ·
[When separate generations fit](MANUAL.md#when-separate-generations-fit) · [When varint loses](MANUAL.md#when-varint-loses)

## Packs that cost almost nothing

*How AdHoc makes a pack cheap. A pack can be only its id, its small values can share bits, and it can be a number or have no
object.*

Usually a pack is an object: the sender allocates, fills and serializes it, and the receiver parses the bytes into another object.
Where the data permits, AdHoc removes this cost, and the generator makes most of these decisions for you.

| What | What it is | On the wire | In memory |
|:--|:--|:--|:--|
| [Empty pack](#empty-packs-a-message-that-is-only-its-id) | a pack without fields that a branch sends | only its pack id | no allocation for each pack |
| [Bit fields](#bit-fields-small-values-share-the-packs-bits) | each field whose codes fit in 7 bits: `bool`, `bool?`, small enums and ranges | 1 to 7 bits each, packed together | inside the pack, read as ordinary values |
| [Value Pack](#value-packs-a-pack-that-is-a-number) | a pack whose fields fit in 64 bits | its id and its bits, rounded up to full bytes | one integer: no object, no pointer |
| [Empty pack with a header](#beyond-64-bits-an-empty-pack-with-a-header) | values too wide for a Value Pack, sent alone as the header fields of an empty pack | its id and the header bits | no object<br>values in the sending queue<br>a view over the receive buffer |
| [Pack without implementation](#packs-without-implementation-straight-into-your-own-structures) | an interface over your own objects | the same bytes as any pack | no generated object: the bytes go directly into your structures |

### Empty packs: a message that is only its id

An **empty pack** is a class without fields that a branch sends. Often the only information is that something occurred: an event, a
command, an acknowledgment or a state transition. In such a case, the empty pack itself is the information:

```csharp
/// <see cref="InCS"/>
struct Server : Host
{
    public class Shipped { }        // an empty pack: the event itself
}

interface Link : Connects<Client, Server>
{
    [L____________<Waiting, Client.Order>]
    struct Start { }

    [____________R<Start, Server.Shipped>]      // the empty pack moves the conversation on
    struct Waiting { }
}
```

![Three panels. You declare public class Shipped { } with no fields, and the branch [____________R<Start, Server.Shipped>] on the state Waiting. This branch is a transition with no data. On the wire, an ordinary pack is an id and then its fields. An empty pack is only the id: one byte while the ids of the connection fit in it. The generated receiver is Shipped.Handler.ONE, the only instance, with nothing to read. The pack moves the state machine from Waiting to Start, with no allocation for each pack. Below: one million Shipped packs cost one million ids on the wire and no objects. As a field type, an empty pack becomes a bool: present or absent. An empty class that no branch sends is a constants set, not a pack.](docs/img/readme-empty-pack.svg)

- **Only the id goes on the wire.** All pack ids of a connection have the same fixed width: one byte while the largest id fits in
  one byte. An empty pack adds nothing after the id.
- **Nothing is allocated.** One million `Shipped` packs cost one million ids on the wire and no objects in memory.
- **An empty pack moves the state machine.** In a branch, an empty pack is a transition with no data (`Waiting` → `Start` above).
  The generated code on both ends checks it like any other pack.
- **As a field type, an empty pack becomes `bool`.** A field whose type is an empty pack can only be present or absent, so
  AdHocAgent replaces the type with `bool` and shows a warning. An empty class that no branch sends is not a pack but a constants
  set: a place for constants and nested declarations.

→ MANUAL: [Empty packs](MANUAL.md#empty-packs) · [An empty pack as a field type](MANUAL.md#an-empty-pack-as-a-field-type)

### Bit fields: small values share the pack's bits

In **any** pack, a small field does not get its own byte. A field is small when all its values fit in 7 bits, and for an optional
field, "none" counts as one more value. Small fields go into the **bit storage** of the pack, where their bits are packed together.
The total is rounded up to full bytes only one time, for the whole pack.

```csharp
enum Gear { Park, Drive, Reverse }

public class Status
{
    long                    at;         // 8 bytes, fixed
    bool                    ignition;   // 1 bit
    bool?                   door_open;  // 2 bits: false, true, none
    Gear                    gear;       // 2 bits: 3 values
    Gear?                   wanted;     // 2 bits: 3 values + none
    [MinMax(0, 100)] byte   fuel_pct;   // 7 bits: 101 values
    [MinMax(-20, 20)] sbyte tilt;       // 6 bits: 41 values
    [D(+32)] string         driver;     // a string: not a bit field
}
```

![Top: the pack Status on the wire. It has its id and the 8 bytes of the long field at. Then come 3 bytes of bit storage, a byte of null bits and the string driver. Below, a larger view shows the bit storage as 24 bits in three bytes. Bit 0 is first, and the fields are in the order of declaration. Field ignition: 1 bit (bool). Field door_open: 2 bits (bool?: false, true, none). Field gear: 2 bits (Gear). Field wanted: 2 bits (Gear?). Field fuel_pct: 7 bits (0 to 100), which continue into byte 1. Field tilt: 6 bits (-20 to 20), which continue into byte 2. Then 4 bits are not used. Each field holds its code, which is the value minus min. "None" is one more code inside the field. Bottom: six small fields with one byte each would take 6 bytes. In bit storage they take 3 bytes, and 20 bits are used.](docs/img/readme-bit-storage.svg)

- **What becomes a bit field:**
  - `bool` (1 bit),
  - `bool?` (2 bits: false, true, none),
  - an enum with at most 128 codes (for an optional enum, the code for "none" is one of these 128),
  - a number whose `[MinMax]` span, plus one for "none" if the number is optional, stays below 128.

  The field takes the smallest number of bits that holds its largest code.
- **"None" costs a code, not a byte.** An optional bit field keeps its absence as one more code inside its own bits. `Gear?` with three
  values still takes 2 bits.
- **The pack sets the number of bytes, not the field.** The six small fields above take 20 bits, so together they take 3 bytes on
  the wire.
- **Your code sees ordinary types.** The getters and setters use `bool`, `bool?`, `Gear` and `byte`. The bits stay inside the generated
  code and on the wire.

→ MANUAL: [Bit fields](MANUAL.md#bit-fields-small-values-share-the-packs-bits) ·
[Narrowing a primitive field with MinMax](MANUAL.md#narrowing-a-primitive-field-with-minmax) ·
[Absent values on the wire](MANUAL.md#absent-values-on-the-wire) ·
[The layout of a pack on the wire](MANUAL.md#the-layout-of-a-pack-on-the-wire)

### Value Packs: a pack that is a number

A pack whose fields fit together in 64 bits is a **Value Pack**. The generator turns it into one integer, with no object, no heap
allocation and no indirection. This is always true in C#, Java, Rust, Go, C++ and C, and in TypeScript while the pack fits in 53
bits. You do not mark a Value Pack yourself: the generator finds it.

```csharp
class Position                      // 48 bits: a Value Pack
{
    float x;
    byte  layer;
    byte  flags;
}

class Status                        // 6 bits: a Value Pack
{
    [MinMax(0, 7)] byte priority;   // 3 bits
    bool                is_leader;  // 1 bit
    [MinMax(0, 3)] byte mode;       // 2 bits
}

public class Order
{
    ulong              id;
    Status             status;      // 6 bits inside the order
    Position           at;
    [D(16)] Position[] route;       // up to 16 Value Packs: 16 numbers, no objects
}
```

![Left: an ordinary pack Point3 with three floats, 96 bits. An array of these packs holds one reference for each item. Each reference points to a separate object with a header and the fields x, y and z. Each item costs an allocation, a header and a pointer to follow. Right: the Value Pack Position with a float x, a byte layer and a byte flags, 48 bits. An array of these packs is an array of 64-bit numbers, with x, layer and flags in fixed slots and 16 bits not used. Each item is one integer, with no object and no pointer, and it is copied by value. Bottom: the same Value Pack in three languages, with the same bytes on the wire: the pack id and 6 bytes. In C#, it is a partial struct Position over a ulong Value, with a property for each field. In Java, it is @Position long pos, with static get, set and New, and there is never an object. In TypeScript, it is type Position = number, and a class only above 53 bits.](docs/img/readme-value-pack.svg)

- **What counts:**
  - `bool`: 1 bit,
  - integers, `float` and `double`: their width, or less with `[MinMax]`,
  - `char`: 16 bits,
  - an enum: the width of its code,
  - `DateTime`: 64 bits,
  - another Value Pack: its own width.

  A pack that fits in 64 bits only because of its `[MinMax]` ranges is also a Value Pack. Strings, collections, `Binary` and
  streams are never part of a Value Pack.
- **On the wire.** When you send a Value Pack alone, it goes on the wire as its id and its bits, rounded up to full bytes. For example,
  AdHoc's own 23-bit `Progress` pack takes an id and 3 bytes.
- **The same pack in all languages, with the same bytes.** For example:
  - C#: a `partial struct` over one unsigned integer, with a property for each field.
  - Java: the pack is an annotation on a primitive, `@Position long`, with static accessors. The generated code never makes an object for it.
  - TypeScript: the pack *is* a `number` (a class only above 53 bits).

  Code that uses the pack looks the same in Java and TypeScript:

  ```java
  @Position long pos = Position.New.of( 1.5f, (char) 3, (char) 4 );   // fields in declaration order
  pos = Position.set.x( pos, 2.5f );                                   // a value: the setter returns the new pack
  float x = Position.get.x( pos );
  ```

- **Anywhere a type can go.** A Value Pack can be a field, an array item, a Map key or value, or a Set item. An array of Value
  Packs is an array of numbers. A nullable Value Pack gets a `NULL` code that is outside its range.
- **Smart flattening.** A field whose type is a Value Pack with only one field gets the type of that one field. For example, if you
  use `class Temperature { float celsius; }` as `Temperature measurement;`, the generator makes `float measurement`. A nullable field
  stays nullable.

→ MANUAL: [Value Packs](MANUAL.md#value-packs) · [How a Value Pack is laid out](MANUAL.md#how-a-value-pack-is-laid-out) ·
[Smart flattening](MANUAL.md#smart-flattening) ·
[The generated Value Pack in each language](MANUAL.md#the-generated-value-pack-in-each-language) ·
[Working with a Value Pack in Java and TypeScript](MANUAL.md#working-with-a-value-pack-in-java-and-typescript)

### Beyond 64 bits: an empty pack with a header

A Value Pack can have no more than 64 bits. Three coordinates (`float x, y, z`, 12 bytes) make an ordinary pack, which costs one
object for each pack that you send. To avoid this cost, use an **empty pack** that carries the values in a **header**.

```csharp
class Position { }                              // an empty pack: only its id travels

interface Link : Connects<Station, Drone>
{
    class XYZ : HeaderFor<Position>             // the coordinates ride in the header
    {
        public float x;
        public float y;
        public float z;
    }

    [____________r<Position>]
    struct Live { }
}
```

![Two rows. Top: an ordinary pack Point3 with three floats. The sender makes new Point3(), one object for each message, and the queue holds a reference. The wire carries the pack id and x, y, z. The receiver makes another new Point3() before the handler. Bottom: an empty pack Position with the header XYZ : HeaderFor<Position>, which holds float x, y and z. The call send(x, y, z, ...) gives three numbers, and the queue holds the values. The wire carries the same bytes: the pack id and 12 bytes. The receiver gives the handler an XYZ header view over the receive buffer, and the handler reads x(), y() and z() from it. Below: there is no object on either side. Header fields are single primitives that are not nullable, and MinMax is permitted. Read the values in the handler, because the next pack overwrites the view.](docs/img/readme-header-trick.svg)

- **Sent as numbers.** The generated `send` of `Position` takes `x`, `y` and `z` as parameters and puts them into the sending queue
  of the connection as values. No pack object is made, because an empty pack has no object.
- **Received as a view.** The receiving side makes no object either. Its handler gets the header as a view over the receive buffer
  and reads `x()`, `y()` and `z()` directly from it. Read the values in the handler, because the next pack overwrites them.
- **The same bytes.** On the wire, the pack is its id and 12 bytes, the same cost as a pack `{ float x, y, z; }`. Like any field, a
  header field can be narrower with `[MinMax]`.
- **The rules of headers apply.** Header fields are single primitives that are not nullable: `bool`, integers, `float`, `double`.
  Strings, arrays and nested packs are not permitted. A header that you declare in a connection goes in both directions on that
  connection.

→ MANUAL: [An empty pack with a header](MANUAL.md#an-empty-pack-with-a-header-values-without-an-object) ·
[Pack headers](MANUAL.md#pack-headers-headerfor) · [Empty packs](MANUAL.md#empty-packs)

### Packs without implementation: straight into your own structures

You can get each pack **with** an implementation or **without** one, and you choose this for each host, language, pack and even
field. With an implementation (`+`, the default), the generator makes a class that holds the data. Without an implementation
(`-`), the generator makes only an interface, and your own objects implement it:

- When a pack is received, the parser calls one of your **setters** for each field as it decodes the field from the socket buffer.
- When a pack is sent, the serializer calls one of your **getters** for each field as it writes the field into the socket buffer.

No generated object is allocated, and neither side keeps a copy of the pack. The data goes from the socket buffer directly into
your structures: your records, columns, ring buffers and collections. When you send, the data goes from these structures directly
back into the socket buffer.

![Two rows. Each row shows both directions of one pack. Top row, concrete (+): the receive buffer gives the bytes to the generated parser. The parser fills a generated pack object, and then your code reads it. To send, your code fills a generated pack object, and the serializer copies it into the send buffer. Bottom row, abstract (-): the parser calls setters on your own object, field by field, when the bytes arrive. To send, the serializer calls getters on your object, field by field. In both directions, there is no generated pack object.](docs/img/dev-10-impl-modes.svg)

```csharp
/// <see cref='InJAVA'/>--          // Java: every pack of this host without implementation
struct Broker : Host { }
```

The first character after the marker sets who holds the data, and the second sets whether the generator makes the equality and
hash methods. `++` and `+-` are concrete, and `-+` and `--` are abstract. Then your code tells the generated `_Allocator` which of
your objects receives each pack:

```java
Broker._Allocator.DEFAULT.new_Producer_Append = receiver -> myLog.nextSlot();   // an incoming Producer.Append lands in your object
```

- **Arrays arrive in windows.** Your code gets an array of one-byte elements (`Binary`, `byte`, a one-byte enum) as windows of the
  receive buffer itself. Your code can then copy a full block into its ring buffer, column or file in one operation. Arrays of
  wider elements that go on the wire as they are stored arrive in windows of full elements. Bit-packed items arrive in full groups
  of eight.
- **One model, not two.** A database host, a broker or a client library keeps its own structures and gets a network layer. It
  needs no second model to keep in sync and no conversion of each pack in each direction.
- **For each host, not for each protocol.** The same pack can be abstract on the host that connects it to an existing system and
  concrete on a new client. The bytes on the wire are the same in both cases.

→ MANUAL: [Implementation modifiers](MANUAL.md#implementation-modifiers-who-holds-the-data) ·
[Choosing + or -](MANUAL.md#choosing--or---generated-objects-or-your-own-structures) ·
[Implementation management](MANUAL.md#implementation-management-host-pack-and-field-rules) ·
recipe [R15. Ingest straight into your own data structures](#r15-ingest-straight-into-your-own-data-structures)

## Virtual connections: through hosts that cannot read

*Two hosts communicate as if they had a direct connection, but their bytes go through relays that neither parse them nor hold
the keys.*

Some hosts can reach their peer only through a middle host. For example:

- A browser reaches a server only through a gateway.
- A technician reaches a vehicle only through the backend.
- A device behind NAT is reachable only through a broker.

Usually the middle host decodes each message and encodes it again, so it needs every schema, every key and memory for the largest
message. You must also build it again after each change of the protocol. In AdHoc, you declare both ends and the hosts between
them. Each middle host gets a generated **Relay** that forwards the bytes but does not read them:

```csharp
interface ViewerToEdge : Connects<Viewer, Edge> { [_____lr_____<Beat>] struct One { } }   // physical legs
interface EdgeToHub    : Connects<Edge, Hub>    { [_____lr_____<Beat>] struct One { } }
interface HubToServer  : Connects<Hub, Server>  { [_____lr_____<Beat>] struct One { } }

[Zstd, ChaCha20]                                                        // end to end: the relays carry ciphertext
interface ViewerToServer : VirtuallyConnects<Viewer, Server, (Edge, Hub)>
{
    [L____________<Live, WatchSub>]
    struct Start { }

    [____________r<WatchEvent>]
    [L____________<Start, WatchUnsub>]
    struct Live { }
}
```

With `ADHOC_VERBOSE=1`, AdHocAgent shows the route that it found: `The virtual connection ViewerToServer (…) is routed Viewer → Edge →
Hub → Server over ViewerToEdge + EdgeToHub + HubToServer`.

![Four hosts in a row. Viewer: a browser in TypeScript. Edge: a public gateway in Java. Hub: an internal router in Java. Server: private, in Java. Physical legs: WebSocket from Viewer to Edge, and TCP from Edge to Hub and from Hub to Server. Edge and Hub each run a generated Relay. Above, a dashed purple arc connects Viewer and Server. This is ViewerToServer, one connection from end to end, with the same actors, state machines, RPC and sessions as on a direct link. Both endpoints hold the actors, states and packs, and they run the Zstd and ChaCha20 chain. Below the legs: each physical leg carries sealed chunks of many tunnels. Each chunk starts with a tunnel id (one byte for MaxTunnels 256). After the id come bytes that the relay never decodes. Three facts. First, the relay holds no schema and no keys, and it uses one region of memory for a payload of any size. Second, after a protocol change, you build both endpoints again, and the relays stay as they are. Third, a chain on the connection runs only at its two ends: ChaCha20 conceals, and a MAC adds integrity.](docs/img/readme-vc-overview.svg)

- **An ordinary connection, from end to end.** `Viewer` and `Server` get the same packs, actors, state machines, RPC, deadlines, groups
  and guaranteed delivery as on a direct connection. The middle hosts are not part of the conversation.
- **Relays that cannot read.** Each host on the `PATH` gets a generated `Relay`. The relay moves the chunks of the tunnel from one
  connection to the other and does not decode them. It has no schema of the packs inside, no keys and no buffer for a full message.
  A payload of any size goes through in constant memory. A slow far end also slows the near end, so the middle host does not fill
  up with data.
- **After a protocol change, build only the endpoints again.** The relays know nothing about the packs that go through them, so you
  do not generate or deploy the relays again when these packs change.
- **End-to-end compression and encryption.** A chain on the virtual connection runs only at its two ends, so with `[Zstd, ChaCha20]`
  above, the relays carry compressed ciphertext. `ChaCha20` conceals but does not authenticate. For integrity, add a MAC stage of
  your own.
- **Many tunnels on one carrier.** The bytes of one virtual connection between its two hosts make a **tunnel**, and many tunnels
  share the physical legs. `MaxTunnels` sets how many tunnels can be open at the same time, and also the width of the tunnel id on
  the wire:

  | `MaxTunnels` | Tunnel id |
  |:--|:--|
  | 1 | no id |
  | 256 (the default) | one byte |
  | 65 536 | two bytes |

- **Many hops, in any order.** `PATH` is one host or a tuple of hosts, in any order. From these hosts, AdHocAgent finds the one
  physical chain from `L` to `R`. It stops the run if the chain does not exist, is ambiguous or goes through a host two times.
- **A pipe only.** A `VirtuallyConnects` with an empty body is a raw byte tunnel for a protocol of your own.

Where it is useful: [R6. A gateway that never needs a schema update](#r6-a-gateway-that-never-needs-a-schema-update) ·
[R3. One public port for many services](#r3-one-public-port-for-many-services) ·
[R17. A payload-blind middle tier](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing).

→ MANUAL: [Virtual connections and relays](MANUAL.md#virtual-connections-and-relays) ·
[Declaring a virtual connection](MANUAL.md#declaring-a-virtual-connection) ·
[How the agent finds the route](MANUAL.md#how-the-agent-finds-the-route) ·
[MaxTunnels and MaxStream_KiloBytes](MANUAL.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay: the runtime primitive on a relay host](MANUAL.md#relay-the-runtime-primitive-on-a-relay-host) ·
[Transform chains over a tunnel](MANUAL.md#transform-chains-over-a-tunnel)

## Why generate code from a description

*Like other code generators, AdHoc generates code from a description in a domain-specific language (DSL), and the known benefits
of this method apply. But an AdHoc description covers the full system, not only its messages, so the benefits go further.*

When you write a protocol by hand, you write it many times:

- an encoder and a decoder for each message in each language,
- a dispatch switch for each connection,
- a state machine on each side,
- the code for reconnection and retransmission.

All of this code must stay in agreement. With a description, you declare everything one time, and a generator writes the code.
The table shows what the four common benefits of code generated from a DSL description mean in AdHoc:

| Common benefit | In AdHoc |
|:--|:--|
| Less code to write by hand | You do not write serializers, parsers, dispatch, state machines or session handling by hand. Your code goes into marked injection points. |
| Fewer bugs | Before anything leaves your computer, AdHocAgent compiles the description and checks it against all AdHoc rules. The generator makes both ends of a connection from the same declaration. |
| The same implementation everywhere | One description gives code for each host, in each language of that host (C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart and Python). All this code writes the same bytes. |
| One place to change | You edit the description, see which hosts the edit affects, generate the code again and deploy it. Your own code stays. |

![One description, from left to right. An orange card: MyProtocol.cs, one C# file. It declares packs and fields, hosts and languages, connections, actors, states and branches, sessions and guaranteed packs, streams, chains and trims, virtual connections and ports. A gray AdHocAgent box: on your computer, Roslyn compiles the file. AdHocAgent checks it against all AdHoc rules and writes the numbers tables into the file. At the first error, the run stops and nothing is uploaded. A purple generator box in the cloud: code for each host in each language of that host. Three yellow host cards: Device in C#, Server in Java, Browser in TypeScript. Each card has the same Reading pack, the same MIN, MAX and STR_LEN_MAX constants, the same state machine and the same 15-byte strip. At the bottom, a dashed path goes from the description back to the hosts for each later change. You edit MyProtocol.cs, AdHocAgent .cs~ shows the hosts that the edit affects, you generate the code again and you deploy it. Smart merge keeps your code.](docs/img/readme-one-description.svg)

### What you write and what is generated

The code of a host has three parts:

| Part | What it holds |
|:--|:--|
| the generated code | the packs with their serializers and parsers, the connection classes with their transmitter and receiver, the actors with their states and the dispatch of packs, the constants |
| the runtime library | the transports (TCP, WebSocket, UDP), the buffers, the collections, compression and ciphers |
| your code | two places: the injection points inside the generated files, and the code around the generated code |

In the injection points, your code defines:

- what a received pack means,
- what starts when the actor goes into a state,
- what a timeout does.

Around the generated code, your code makes the transports, connects, sends packs and owns your data structures. The example below
is an injection point in the generated C# code of AdHoc's own protocol:

```csharp
case Agent.AdHocProtocol.Server_.Info.__id_:
    actor.OnNewState(conn, CLOSE_.ONE);     // generated: the state machine has moved on
#region> Info OnReceived Event
    // your code: what receiving Info means here
#endregion> ĀĄÿĀĄ.OnReceivedEvent
```

The lines between `#region>` and `#endregion>` are yours. The next deployment uses the characters after `#endregion>` to find these
lines again.

To see where to start, ask the deployment for the **demo** of a host: `demo.cs` in C#, `demo.ts` in TypeScript, a `demo/` folder in
Java. The demo shows the methods that you must supply, a ready-to-use transport and the packs that the demo sends
([What AdHoc generates for each host](MANUAL.md#what-adhoc-generates-for-each-host)).

You can also work without generated objects: for each host, language, pack and field, you select concrete or abstract. A concrete
pack is a class that holds the data, and an abstract pack is an interface that your own structures implement. For an abstract pack,
the generated code reads from your objects and writes into them directly. The bytes on the wire are the same in both cases.

![One host program as a stack of blocks. A thin orange layer on top: your code around the generated code. It makes transports, connects, sends and holds your data structures. A large yellow block: the generated code. It holds packs with serializers and parsers, the connection with transmitter and receiver, and actors with states and dispatch. It also holds state guards, epochs and timeouts, sessions and guaranteed delivery, and constants such as MIN, MAX and STR_LEN_MAX. Three of these parts have small orange notches. These are the injection points, where your code defines what a pack means, what a state starts and what a timeout does. A gray block at the bottom: the runtime library with TCP, WebSocket and UDP transports, buffers, collections, Zstd and ChaCha20. On the right, in orange outlines, is the code that you must write by hand without AdHoc. This code includes an encoder and a decoder for each message and language, and a dispatch switch for each connection. It also includes a state machine on each side, and these state machines must stay in agreement. The list also includes reconnect, replay and acknowledgments, checks of length and size, and constants copied into each host. A yellow arrow goes from this list into the generated block: all of this becomes declarations.](docs/img/readme-who-writes-what.svg)

→ MANUAL: [Generated code and your code at runtime](MANUAL.md#generated-code-and-your-code-at-runtime) ·
[What AdHoc generates for each host](MANUAL.md#what-adhoc-generates-for-each-host) · [Injection points](MANUAL.md#injection-points) ·
[Generated objects or your own structures](MANUAL.md#choosing--or---generated-objects-or-your-own-structures)

### Errors stopped before any code exists

A description goes through two gates before generated code gets to your project:

1. **The C# compiler.** A description is ordinary C# code, so your IDE shows compile errors while you type. AdHocAgent
   compiles the description with Roslyn.
2. **The AdHoc rules.** AdHocAgent checks the description files that you provide and stops the run at the first error.
   Nothing leaves your computer until the description has no errors. Some of the rules:
   - Only one side can lead a state.
   - A side can claim a pack only one time in a state.
   - A range of one value is refused.
   - A varint whose span fits in one byte is refused, with a hint to use `[MinMax]`.
   - A guaranteed leg needs a connection that keeps its session.

   Two of these errors, with their fixes:

   ```csharp
   [MinMax(5, 5)]         byte  level;    // ✗ "declares a range of a single value": declare a constant instead
   [A(1_000, 1_100)]      int   offset;   // ✗ "declares a value span that fits in a single byte ... Use [MinMax(min, max)]"
   [MinMax(1_000, 1_100)] int   offset;   // ✓ 101 values: 7 bits on the wire
   ```

The generator makes both ends of each connection from one declaration, so a field cannot have different types on a host and on
its peer.

![A horizontal track from the description to the generated code, through two gates. Gate 1: the C# compiler (Roslyn), with the same errors that your IDE shows while you type. For example, a host name with the wrong spelling Colector in a Connects declaration is an unknown type. Gate 2: the AdHoc rules, which AdHocAgent checks on your computer. Four red examples stop at this gate. Two of them are a state where both sides lead and a pack claimed two times in one state. The other two are MinMax(5, 5) as a range of one value and A(1_000, 1_100) as a varint whose span fits in one byte. After gate 2 there is a dashed boundary: nothing leaves your computer until the description has no errors. At the end: generated code for each host.](docs/img/readme-gates.svg)

→ MANUAL: [The pipeline](MANUAL.md#the-pipeline-from-a-description-to-running-code) ·
[A description is compiled C#](MANUAL.md#a-description-is-compiled-c) ·
[Actor, state and branch rules](MANUAL.md#actor-state-and-branch-rules-at-a-glance) · [The one-byte rule](MANUAL.md#the-one-byte-rule)

### One description, every language, the same bytes

A host names its languages in its doc comment, and one description gives the host its code in each of these languages:

```csharp
/// <see cref="InCS"/>
struct Device : Host { }    // generated in C#

/// <see cref="InJAVA"/>
struct Server : Host { }    // generated in Java

/// <see cref="InTS"/>
struct Browser : Host { }   // generated in TypeScript
```

As a result, a C# device, a Java backend and a TypeScript browser client use the same protocol, not three implementations of it:

- Ranges and limits become the same generated constants in all languages (`MIN`, `MAX`, `NULL`, `ZERO`, `STR_LEN_MAX`).
- Value Packs write the same bytes in all languages.
- Your doc comments become the documentation of the generated code.

This is also true for a host in C++, Rust, Go, Swift, C, Dart or Python: `InCPP`, `InRS`, `InGO`, `InSwift`, `InC`, `InDart`, `InPy`.

→ MANUAL: [Target languages](MANUAL.md#target-languages-of-adhoc) ·
[Range constants](MANUAL.md#range-constants-in-the-generated-code) ·
[The generated Value Pack in each language](MANUAL.md#the-generated-value-pack-in-each-language) ·
[Documentation in the generated code](MANUAL.md#documentation-in-the-generated-code)

### One place to change, with a report of its reach

By hand, one change of the protocol means a change in each program that uses it: the device firmware, the backend, the browser
client. You must also search to make sure that you did not forget a program. With a description, the change is one edit.

Before the generator makes code, `AdHocAgent MyProtocol.cs~` compares the description with its previous version, by default the
version that your last deployment saved. The report names each host that the edit affects and the reason. It is a page for you and
JSON for a pipeline, which can then refuse an edit that affects a frozen generation.

Then you do the same steps as the first time: generate the code again and deploy it into your projects. Smart merge moves the code
of your injection points into the new files. Before a deployment overwrites files, AdHocAgent makes backup copies of them and
scripts that restore them.

When you rename or move a pack, host, connection, actor or state, nothing changes on the wire. The identities are in the numbers
tables, not in the names. But when you add, remove or reorder fields, the wire changes, and the report shows which hosts the change
affects.

![One protocol change, two ways. Left, without a generator: the change becomes three edits by hand in three repositories, for a C# device, a Java backend and a TypeScript client. One of these edits is missing and marked in red, and the edit breaks an older device generation. Right, with AdHoc: one edit of MyProtocol.cs. AdHocAgent .cs~ shows the hosts that the edit affects: Device and Server must be updated, but the edit does not affect Browser or the frozen DeviceV1. One new run of the generator gives the code of each affected host in each language of that host. The deployment puts the code into these projects. There, smart merge keeps your code, and a backup is made first.](docs/img/readme-one-place-to-change.svg)

→ MANUAL: [The .cs~ impact report](MANUAL.md#the-cs-impact-report) ·
[Guarding a frozen generation in a pipeline](MANUAL.md#guarding-a-frozen-generation-in-a-pipeline) ·
[What changes the wire and what does not](MANUAL.md#what-changes-the-wire-and-what-does-not) · [Smart merge](MANUAL.md#smart-merge) ·
[Automated backups](MANUAL.md#automated-backups-and-restoration) ·
[Identity in a table, position in a pack](MANUAL.md#identity-in-a-table-position-in-a-pack)

### The description is C# and describes the whole system

A description is a C# file in a .NET project, so the tools that you already use work on it. The IDE compiles the description, lets
you move through it and renames an item across the whole description. Such a rename keeps the wire id, because the number stays in
the numbers table. A separate schema language would need its own tools.

A description holds more than messages:

- packs and fields,
- hosts and their languages,
- connections, actors, states and branches,
- sessions and guaranteed legs,
- streams, transform chains and trims,
- virtual connections and multiplexers.

Which host talks to which host, in which order, and what happens when a socket fails are declarations, not text in a design
document. The design is the input of the generator, so it cannot go out of date. AdHocAgent and the AdHoc generator also
communicate through a protocol that is described and generated in this way (see [How AdHoc is organized](#how-adhoc-is-organized)).

Code generation runs as a cloud service, and you get access to it with a personal volatile UUID. The check of a
description (`ADHOC_PARSE_ONLY=1`) and the `.cs~` impact report run on your computer, and nothing is uploaded.

On request, the same generator is also available as a device that you put on your own network. Then your descriptions and the
generated code do not leave your network, so no one outside it can see or learn what you generate. To ask for the device, open an
issue in the private repository that you get at [sign-up](GETTING_STARTED.md#step-2-get-your-personal-volatile-uuid).

→ MANUAL: [A description is compiled C#](MANUAL.md#a-description-is-compiled-c) ·
[The model: from the project down to the bytes](MANUAL.md#the-model-from-the-project-down-to-the-bytes) ·
[UUID](MANUAL.md#uuid) · [Environment variables of AdHocAgent](MANUAL.md#environment-variables-of-adhocagent)

## Ready solutions

Real problems need many capabilities at the same time. Each recipe below takes a problem that teams solve by hand again and again,
on devices, in backends and in apps. Then it solves the problem with a few declarations. Each recipe gives:

- the problem,
- what teams usually build by hand,
- the AdHoc declaration,
- what happens at runtime,
- the limits.

The map shows where each recipe fits in one system, and the table shows which capabilities each recipe combines.

![One system in three zones: field and internet, edge, private network. Orange recipe tags R1 to R22 are on the hosts and links that they are about. Vehicles of two firmware generations, 3.x and a frozen 2.x, and a phone app dial port 443 of an Edge host. Each socket starts with the byte of the host that dials, its mux id. A multiplexer inside the Edge reads this byte and holds the connections Telemetry, TelemetryLegacy and Shop (R2, R3, R4, R10, R13, R18). A browser console reaches the backend through a relay hub. A dashed purple line next to the physical links shows its virtual connection (R6, R7, R14). The same operator console also dials a drone directly below it. The drone is a C# host with live video. On this one link, the video goes up and the commands go down (R19). Sensors reach the backend through a gateway that only relays, and then through the hub. This is a virtual connection through two relays (R6, R13). Directly above this gateway, a field controller in C# or Java is on a serial line to the gateway. The RS-485 line is a pair of wires, with framing so that the link recovers after a damaged byte (R22). A robot or game client uses UDP to talk to a game server that has its own port (R5). In the private network, backend hosts are connected to each other by Connects<Node, Node> (R16). They run jobs, subscriptions, conversations limited by role, workflows and chat rooms. They send one pack to many subscribers and do not copy it (R8, R9, R12, R14, R18, R20). Next to them are an object store that keeps bytes that it cannot read (R1) and a log broker that sends to many consumers (R11). There are also an ingest host that writes into your own structures (R15) and an audit tier that reads headers, not payloads (R17). The link of the game server also continues into the private network, to a monitoring host. This host stores what it receives and broadcasts it to three observers in the same pass (R21). A legend: solid lines are TCP or WebSocket connections, and dotted lines are UDP. Dashed purple lines are virtual connections through a relay, and a double line is a serial line, UART or RS-485. Orange tags are recipes, and a yellow square is the byte of the host that dials.](docs/img/readme-recipes-map.svg)

| Recipe | Combines | Where it shows up |
|:--|:--|:--|
| [R1. Object storage that keeps bytes it cannot read](#r1-object-storage-that-keeps-bytes-it-cannot-read) | the same chunked streams<br>a trim for each field: the whole object or a part of it kept as is, compressed with `Zstd`, or compressed and encrypted with a cipher of your own<br>flows | black-box recorders, archives, message and attachment stores, recorded media |
| [R2. Versioning without version fields](#r2-versioning-without-version-fields) | generations as hosts, multiplexing, the `.cs~` impact report in CI | firmware in the field, app versions, server generations |
| [R3. One public port for many services](#r3-one-public-port-for-many-services) | multiplexing, relayed connections, the encrypted transport | edge servers, web and mobile clients, admin tools |
| [R4. A client that never loses an order or an event](#r4-a-client-that-never-loses-an-order-or-an-event) | sessions (`[Resumable]`), guaranteed delivery, identity and reclaim | phones, cellular trackers, field-service apps |
| [R5. Guaranteed where it matters, fresh after a reconnect](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) | `[UDP<…>]`, guaranteed delivery, per-pack chains, Value Packs | multiplayer games, robots and drones on radio links |
| [R6. A gateway that never needs a schema update](#r6-a-gateway-that-never-needs-a-schema-update) | virtual connections, the generated Relay, end-to-end chains | IoT gateways, NAT brokers, browsers and tools reaching private hosts |
| [R7. Live dashboards and consoles in the browser](#r7-live-dashboards-and-consoles-in-the-browser) | function-group actors, RPC in both directions, stateful actors, TypeScript over WebSocket | operator consoles, admin UIs, monitoring |
| [R8. Long-running jobs with progress, cancel and deadlines](#r8-long-running-jobs-with-progress-cancel-and-deadlines) | stateful actors, `MaxActiveInstances`, states, `[Deadline]` | exports, builds, batch processing |
| [R9. Fan-out subscriptions with leases](#r9-fan-out-subscriptions-with-leases) | `[Grouped]` actors, `[Idle]` leases, groups across connections and tunnels | market data, fleet-wide config and alerts |
| [R10. Files, media and OTA updates of any size, resumable](#r10-files-media-and-ota-updates-of-any-size-resumable) | `Stream` and `File` fields, `[S(N)]` caps, one buffer per direction, guaranteed delivery | attachments, firmware updates, archives |
| [R11. A log broker that compresses once and fans out](#r11-a-log-broker-that-compresses-once-and-fans-out) | a trim at a chosen depth of a chain, `[Zstd]`, `[ChaCha20]` | event logs, analytics pipelines |
| [R12. Least-knowledge hosts](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) | Pack Sets with name and tag filters, per-state branches, trims | multi-role systems, partner integrations |
| [R13. Every byte costs airtime](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) | `[MinMax]`, varint, time types, Value Packs, custom attributes | telemetry over cellular, satellite, low-power radio |
| [R14. Protocol-enforced workflows](#r14-protocol-enforced-workflows-no-command-out-of-order) | states and branches, the leading side, `[Deadline]`, `[Idle]` | robots, valves, operator consoles |
| [R15. Ingest straight into your own data structures](#r15-ingest-straight-into-your-own-data-structures) | abstract (`-`) packs, one buffer per direction, compact encodings | data acquisition, small gateways with big payloads |
| [R16. An internal cluster protocol and a server mesh on the same port](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) | `Connects<Node, Node>`, multiplexing, connection timeouts | brokers, chat and game server meshes |
| [R17. A metadata-routed, payload-blind middle tier](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) | pack headers (`HeaderFor`), trims, time types | audit trails, tracing |
| [R18. Chat and collaboration](#r18-chat-and-collaboration-rooms-presence-turn-taking) | `[Grouped]` room actors, `[Idle]` presence, turn-taking states | chat, collaborative editing, bots |
| [R19. Live video and audio that stop for an urgent command](#r19-live-video-and-audio-that-stop-for-an-urgent-command) | named `Stream` packs as segments, interruptible framing, the one-pack-at-a-time transmitter, independent directions | drones and robots streaming video, intercoms, field cameras |
| [R20. One pack, many recipients, no copies](#r20-one-pack-many-recipients-no-copies) | `send` puts a reference in the queue, and each connection serializes the same object with its own cursor | events for all subscribers, settings for a fleet, game ticks |
| [R21. Receive, store and broadcast in one pass](#r21-receive-store-and-broadcast-in-one-pass) | a pack without implementation, `Receiver.BytesCopy`, `Transmitter.Broadcaster`, a guaranteed leg in | monitoring backends, market-data hubs, chat servers that persist |
| [R22. Serial links that recover after a damaged byte](#r22-serial-links-that-recover-after-a-damaged-byte) | `Receiver.Framing` and `Transmitter.Framing`: a frame per pack, a CRC-32C, resynchronization at the next mark | UART and RS-485 links, radio modems |
| [R23. Roles and rights: who may use what on one host](#r23-roles-and-rights-who-may-use-what-on-one-host) | a `[Role]` enum, `[Can<…>]` and `[Role(…)]` on packs, actors and RPC, `[Modify<…>]` in extending descriptions, injection points | staff consoles, admin tools, tiers of one client app |
| [R24. One server, reached through Cloudflare and directly](#r24-one-server-reached-through-cloudflare-and-directly) | `chooseChain` by address, TLS 1.3 on the server, Noise inside | a web client through a CDN and your own hosts straight in, on one port |

### R1. Object storage that keeps bytes it cannot read

*Where: a vehicle's trip logs in an archive · chat messages and attachments in a media store · telemetry samples in a monitoring
backend · recorded video · any object kept in a database column.*

**Problem.** A store between producers and consumers keeps objects for later. There are two common ways, and each has a problem:

- The store understands each object type. Then you must build the store again after each schema change, and the store holds the
  keys because it must decrypt.
- The store gets blobs that are serialized, compressed and encrypted by hand, outside the protocol.

**Built by hand.**

- an envelope with a length, a type and a version,
- compression and encryption at the application level, each with its own distribution of keys,
- a store that parses, or a store with blobs that nobody can check,
- then the reverse of all of this on the consumer side, in each language.

**AdHoc: the store keeps streams that it does not read.** These are the same streams as everywhere else in AdHoc. A **trim** on
a field tells the generated code of one leg to stop at a selected point. At that point, the generated code gives the payload as raw
bytes, with the framing of any `Stream`: `[len][data] … [0]`.

The code of the store puts these bytes into your own sink as they arrive. Later, the store takes them from your own source when its
socket is ready to send. This works for a blob of any size, in constant memory. Video moves in the same way in
[R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command), and files in [R10](#r10-files-media-and-ota-updates-of-any-size-resumable).

Two choices describe each stored object: how much of the object is a blob, and in which form the store keeps the blob.

| | kept **as is** | kept **compressed** | kept **compressed and encrypted** |
|:--|:--|:--|:--|
| **the whole object is one blob** | `[Stream<In, Out>] Body doc;` | `[Zstd, Stream<In, Out>] Body doc;` | `[Zstd, AesCtr, Stream<In, Out>] Body doc;` |
| **part of the object is a blob** (the store reads the other fields) | the same trims on some fields of the object | the same | the same |

Each trimmed field has its own chain, so one object can have all three forms together. The store still reads the ordinary fields of
the object and uses them to index and filter:

```csharp
public class AesCtrAttribute : StreamCipherStageAttribute {    // a cipher stage of your own
    public AesCtrAttribute() { }
    public AesCtrAttribute(Binary[,] key, Binary[,] iv) { }     // injected at runtime by the producer and the consumer
}

interface FromProducer : IfSendingFrom<Producer, ProducerToStore> { }   // the leg into the store
interface FromStore    : IfSendingFrom<Store,    StoreToConsumer> { }   // the leg out of it

public class Body      { [D(+4096)] string title; [D(1_000_000)] Binary[,] text; }
public class Thumbnail { [D(200_000)] Binary[,] png; }
public class Secret    { [D(+256)] string iban; [D(+256)] string passport; }

// the whole object kept as one blob, in each of the three forms
public class PutPlain      { ulong object_id; [Stream<FromProducer, FromStore>]               Body doc; }
public class PutCompressed { ulong object_id; [Zstd, Stream<FromProducer, FromStore>]         Body doc; }
public class PutSealed     { ulong object_id; [Zstd, AesCtr, Stream<FromProducer, FromStore>] Body doc; }

// an object kept partly as fields the store reads, partly as blobs
public class Record
{
    ulong           object_id;                                           // the store reads these fields:
    long            created;                                             // it indexes and filters by them
    [D(+64)] string owner;
    [Stream<FromProducer, FromStore>]               Thumbnail thumbnail; // a blob kept as is
    [Zstd, Stream<FromProducer, FromStore>]         Body      body;      // a compressed blob
    [Zstd, AesCtr, Stream<FromProducer, FromStore>] Secret    secret;    // a compressed and encrypted blob
}
```

<details>
<summary>How it runs, why it works, limits</summary>

![Three hosts in a row: Producer, Store (a cylinder) and Consumer. Producer and Consumer each hold a typed Document card and the key of the custom AesCtr stage. The Store holds a stack of byte bricks indexed by object_id and three chips with a cross: no schema, no key, runs no stage. Two wire lanes carry the same hatched, sealed chunks in chunked framing: Put, from Producer to Store, and Found, from Store to Consumer. Above the store, an equals sign between two hatched samples says: byte-identical, what is stored is what is replayed. Next to the store: sink, the bytes go in when they arrive, and the store never holds the full payload. Source: the bytes go out when the socket is ready, with no decode and no new encode. Below each host is its chain. The Producer runs its full chain: Document, Zstd, AesCtr, wire. The chain of the Store is gray up to the cut, which is directly before the wire, because the Store runs nothing on its legs. The Consumer runs the opposite chain, from the wire back to a typed Document. Footer: Document gets a new field, and you do not build the store again. The stored bytes stay bound to the stages on the left of the cut.](docs/img/readme-object-store.svg)


AdHocAgent shows each chain as it understood it. For `Record.secret`:
`leaf -> Zstd -> AesCtr -> |cut ToStream(Producer@ProducerToStore) FromStream(Store@StoreToConsumer)| -> wire`.

![What an AdHoc store keeps, as a grid. Three columns: as is ([Stream<In, Out>]), compressed ([Zstd, Stream<In, Out>]) and compressed and encrypted ([Zstd, AesCtr, Stream<In, Out>]). Row one, the whole object is one blob: a typed object_id next to the doc blob. The blob is wide and striped as is, narrower and yellow when compressed, and equally narrow, hatched and locked when sealed. Row two, part of the object is a blob: one Record goes across the columns. It has a typed object_id, created and owner, which the store reads and uses to index and filter. Then it has a thumbnail kept as is, a body kept compressed and a secret kept compressed and encrypted: one object, three forms. Below the columns: who can decode a stored blob. In the first column, any host with the schema. In the second column, a host with the schema and the decompressor. In the third column, only the producer and the consumer, who hold the key: the store cannot read it. A band at the bottom: the same streams. Each blob goes through as chunks (len data len data and a zero terminator) into your sink and out of your source. A blob of any size takes constant memory, and what is received is equal to what is replayed, byte for byte. In each column, the store runs no stage and holds no key.](docs/img/readme-object-store-forms.svg)

At runtime:

- The producer serializes typed objects. Each trimmed field runs its own chain: nothing, `Zstd`, or `Zstd` and then your cipher.
- The cut is at the wire end of each chain, so in all three forms the store runs no stage and holds no key. It takes each blob as
  the bytes that came from the wire and later replays exactly these bytes. What it receives is byte-identical to what it sends.
- The consumer runs the opposite chains and holds exactly the `Record` that the producer sent. `Thumbnail` arrives unchanged, `Body`
  is decompressed, and `Secret` is decrypted and decompressed.
- The store gets no code for the blob types and needs only the fields that it reads. When `Body`, `Thumbnail` and `Secret` get new
  fields, you do not change the store or build it again.
- AdHoc itself works in this way: the generator stores the description archive that AdHocAgent uploads exactly as it came from
  the wire. A telemetry store works in the same way. It keeps its samples as bytes and sends them out with `[FromStream<…>]`.

**The forms compared.**

| The store keeps | Size at rest | Who can decode a stored blob | What the store runs and holds |
|:--|:--|:--|:--|
| as is | the serialized object | any host that has its schema | nothing |
| compressed | smaller: compressed once, by the producer | a host with the schema and the decompressor | nothing |
| compressed and encrypted | the compressed size, sealed | only the producer and the consumer (they hold the key) | nothing, no key |

You can also move the cut. If you put it in the middle of a chain, a store can keep compressed bytes, and the link itself stays
encrypted. For example, with `[Zstd, Stream<In, Out>, ChaCha20]`, the bytes are encrypted on the wire with the keys of the
connection and kept compressed at rest. In this case, the store runs the opposite of the stages on the right of the cut. Wherever
the cut is, the store does not need the schema of the blob.

**Why it works.**

- The store depends only on the fields that it reads, never on the schema of the blobs.
- On the path through the store, there is no decode, no new encode and no new compression. The memory of the store never holds a
  full blob.
- With your cipher, the store cannot read what it keeps. Only the producer and the consumer hold the key.
- The whole object or a part of it, as is, compressed or sealed: each is a declaration on a field, not a different store.

**Limits.**

- A trim can go on a field with a pack type, a `Stream` field, a named `Stream` pack or a single `string`. It cannot go on a
  primitive or a collection, so put such data in a pack and trim the pack.
- The stored bytes are bound to the stages on the left of the cut and to the layout of the payload. For this reason, give the stored
  chain a name one time in a [flow](MANUAL.md#flows---a-chain-declared-once), and keep this flow and the archived pack frozen. For a
  new format, declare a new flow and a new pack next to them.
- A keystream cipher conceals but does not authenticate. For integrity, add a stage of your own that authenticates the bytes (a MAC).
- Keep the built-in `[ChaCha20]` on the right of a replayed cut. It seals bytes with the session key of one connection, so a
  store that must not read its payloads uses a cipher of your own.
  - ✗ `[ChaCha20, Stream<In, Out>]`: the stored bytes are sealed with a key that the connection of the consumer does not have.
  - ✓ `[Zstd, AesCtr, Stream<In, Out>]` or `[Zstd, Stream<In, Out>, ChaCha20]`.

→ MANUAL: [Trims](MANUAL.md#trims) · [Why a stored payload needs a trim](MANUAL.md#why-a-stored-payload-needs-a-trim) ·
[The three trims and who holds what](MANUAL.md#the-three-trims-and-who-holds-what) ·
[Writing a trim on a field or on a pack](MANUAL.md#writing-a-trim-on-a-field-or-on-a-pack) ·
[Cutting a chain at a chosen depth](MANUAL.md#cutting-a-chain-at-a-chosen-depth) ·
[The depth decides what the store must run](MANUAL.md#the-depth-decides-what-the-store-must-run) ·
[Store and replay with trims](MANUAL.md#store-and-replay-with-trims) · [Trims on named Stream packs](MANUAL.md#trims-on-named-stream-packs) ·
[Stream framing](MANUAL.md#stream-framing---chunked-and-interruptible) · [Custom transform stages](MANUAL.md#custom-transform-stages) ·
[Flows](MANUAL.md#flows---a-chain-declared-once)

</details>

### R2. Versioning without version fields

*Where: firmware generations in the field · app versions that users never update · a new backend generation next to the old one.*

**Problem.** Old firmware and old apps stay in use for years, so each message carries a version, and each handler has branches for
the versions. Nobody removes a field, because that is dangerous. A new server version means a new port and a time window for the
migration.

**Built by hand.**

- a version field in each message and `switch (version)` in each handler,
- fields that stay "optional for compatibility" forever,
- ports or paths with versions, and rules for the balancer,
- test matrices for compatibility.

**AdHoc.** Do **not edit** a deployed generation that you cannot update. The new generation is a **new host** with its own
connection, which you declare next to the old one. A multiplexer puts both generations behind one port:

```csharp
class PositionV2 { float lat; float lon; }                // what firmware 2.x was built against
class Position   { double lat; double lon; float speed; }

/// <see cref="InJAVA"/>
struct Fleet : Host { }                                    // the backend
/// <see cref="InCS"/>
struct VehicleLegacy : Host { }                            // firmware 2.x, still in the field
/// <see cref="InCS"/>
struct Vehicle : Host { }                                  // firmware 3.x

interface TelemetryLegacy : Connects<VehicleLegacy, Fleet> { [l____________<PositionV2>] struct Start { } }   // frozen
interface Telemetry       : Connects<Vehicle, Fleet>       { [l____________<Position>]   struct Start { } }   // free to change

interface FleetPort : Multiplex<(Telemetry, TelemetryLegacy)> { }   // both generations, one port
```

<details>
<summary>How it runs, why it works, limits</summary>

At runtime:

- Each socket on the port starts with one byte: the mux id of the host that dials. Before the first pack arrives, the generated
  `FleetPort.apply(id)` gives the socket to the connection of that generation. After this byte, nothing is added to any pack.
- Old devices keep the packs and the state machine that they were built for, and new devices get all the changes of `Telemetry`. A
  handler never asks which version it talks to.
- CI keeps the old generation frozen. `AdHocAgent ./FleetProtocol.cs~` shows the hosts that an edit affects and puts the result in
  the report page as `adhoc-impact` JSON. After you extract this JSON to `impact.json`, one line fails the build when the frozen host
  is in the list:

  ```shell
  jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json || exit 1
  ```

- Servers get generations in the same way: `FleetV2` with its own multiplexer. The two generated multiplexers are combined into
  one function behind the same port.

![A timeline in three phases, with dashed lines between them. Phase 1: the 2.x devices, host Vehicle, dial port 443 of Fleet. There, the multiplexer FleetPort.apply(id), shown as a rotary switch, gives them to the connection Telemetry. Console shares the port, so the port is multiplexed from the first day. Each device starts its socket with the first byte, the mux id of the host that dials. Phase 2: the 2.x devices are now VehicleLegacy (renamed in the IDE, same byte). They have a padlock: frozen, never edited. Next to them are the free 3.x Vehicle devices. Both dial the same port. Inside Fleet, the first byte sends each socket to TelemetryLegacy with PositionV2 or to Telemetry with Position. Below, a CI gate runs AdHocAgent FleetProtocol.cs~ and reads the adhoc-impact JSON. The gate fails when VehicleLegacy is in update or removed. Phase 3: 3.x Vehicle becomes the frozen generation. 4.x devices, the new host VehicleV4, arrive on the new connection TelemetryV4. The 2.x column becomes pale: retired, few 2.x devices are left. VehicleLegacy and TelemetryLegacy stay in the port, so their byte is not given to a new host. TelemetryLegacy is pale in the port, and CI now guards Vehicle. A ribbon across the bottom: no version field in any pack and no switch on a version in any handler. One byte for each socket, and never for each pack.](docs/img/readme-generations-timeline.svg)

**Why it works.**

- There is no version field on the wire and no version branch in the code. The first byte gives the answer, one time for each
  socket.
- The old dialect is frozen. The new dialect can remove packs, rename states and change types.
- To retire a generation, delete its host, connection and packs, with their lines in the numbers tables. Do this when no device of
  this host can still dial. The bytes of the other hosts do not change.
- On each change, an automatic check makes sure that no edit changed the frozen generation.
- All generations of clients and servers share one listener, one certificate and one NAT hole.

**Limits.**

- This method is good for a known population: devices that you shipped, with a retirement date that you control. It is not good for
  an open ecosystem with no limit on the number of generations.
- "Frozen" means exactly frozen. Packs have no field tags, so a field added anywhere, a wider type or a different order of fields
  makes a different pack.
- The byte is the mux id of the host, kept in the numbers table of the description. When you add or delete a host, the bytes of the
  other hosts stay. But the byte of a deleted host is free, and a new host that starts to dial a multiplexer can get it. A device in
  the field continues to send the byte that it was built with. Keep a retired host and its connection in the multiplexer while
  devices of this host can dial.
- AdHocAgent gives a mux id only to a host that dials a multiplexer and has none, and it never frees one. Two branches of a
  description that do not see each other can give one byte to two hosts. Such clashes and the bytes that are no longer used are
  yours to settle ([The mux id of a host](MANUAL.md#the-mux-id-of-a-host)).
- A multiplexer must have at least two connections. If a retirement leaves only one connection, keep the retired connection in the
  tuple.

→ MANUAL: [Evolving a protocol](MANUAL.md#evolving-a-protocol) ·
[A new generation is a new host](MANUAL.md#a-new-generation-is-a-new-host) ·
[What changes the wire and what does not](MANUAL.md#what-changes-the-wire-and-what-does-not) ·
[When separate generations fit](MANUAL.md#when-separate-generations-fit) ·
[Several generations behind one port](MANUAL.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[Server generations behind one port](MANUAL.md#server-generations-behind-one-port) ·
[Guarding a frozen generation in a pipeline](MANUAL.md#guarding-a-frozen-generation-in-a-pipeline)

</details>

### R3. One public port for many services

*Where: an edge server in front of browsers, mobile apps and admin tools · a backend that must never be on the internet.*

**Problem.** Each service needs its own port, firewall rule and certificate. Mobile clients must reach a backend that must not be
exposed. For this reason, a proxy in front of the backend decodes all the data and encodes it again.

**Built by hand.**

- a port for each service, or a proxy that examines each request to route it,
- a gateway that ends the client's protocol and makes each call again,
- certificates and firewall rules for each endpoint.

**AdHoc.** In a multiplexer, list the connections that share the port. The list can also have a connection that does not include
the edge host:

```csharp
// language markers of the hosts omitted
struct Browser : Host { }  struct Admin : Host { }  struct Mobile : Host { }
struct Edge    : Host { }   // owns the public port
struct Backend : Host { }   // reachable only from Edge

interface Console     : Connects<Browser, Edge>    { /* states and branches */ }
interface AdminLink   : Connects<Admin,   Edge>    { /* ... */ }
interface EdgeBackend : Connects<Edge,    Backend> { /* ... */ }   // the carrier
interface Query       : Connects<Mobile,  Backend> { /* ... */ }   // Edge is not a party of it

interface EdgePort : Multiplex<(Console, AdminLink, Query)> { }
```

<details>
<summary>How it runs, why it works, limits</summary>

At runtime:

- The first byte of each socket names the host that dials. Browser and Admin go to connections that Edge serves itself.
- Mobile dials the same port, but `Query` connects Mobile and Backend. Edge carries the bytes of `Query` in a tunnel over
  `EdgeBackend` and does not decode them. Backend is never exposed, and Mobile and Backend need no direct link.
- With `[Noise]` on a connection, all runtime connections of this type are encrypted: first a Noise handshake, then
  ChaCha20-Poly1305 records. The first byte is not encrypted: it goes before the handshake.
- At deployment, you select one shared port or one port for each connection, and the same generated code serves both shapes. A
  mixed shape can, for example, keep the admin connection on a port that only the LAN reaches.

![Two panels. Left, dimmed: a port for each service. Browser and Admin dial two ports of Edge, and Mobile dials a port of Backend. There are three ports, three certificate badges and three firewall tags. Backend is exposed to the internet, below a red warning triangle. Right: one port. Browser, Admin and Mobile each dial the single port 443 of Edge. Each arrow has a small yellow square at its end for its first byte: the byte of Browser, of Admin and of Mobile. A lock is on the port. The note: X25519 key on Edge, a Noise NK handshake, then ChaCha20-Poly1305 records on each connection, and the first byte goes before the handshake, not encrypted. Inside Edge, the multiplexer EdgePort.apply(id), shown as a rotary switch, gives Browser and Admin to the connections Console and AdminLink, which Edge serves itself. Query, the connection of Mobile, continues as a dashed purple tunnel along the physical leg EdgeBackend to Backend. Backend is behind a wall with the label private network, not exposed. Edge does not decode Query. Footer: one listener, one address, one certificate, one NAT hole. You select shared or separate ports at deployment, with the same generated code.](docs/img/readme-edge-port.svg)

**Why it works.**

- One listener, one address to publish, one certificate to renew, one hole to make through a NAT.
- The backend stays private. The edge relays `Query` and does not implement it again.
- Peers that share only the address that they dial keep their own connections, packs and state machines.
- Nothing is added to the packs: the byte is sent only one time for each socket.

**Limits.**

- A relayed connection needs exactly one carrier: a physical connection between the host of the port and one host of the relayed
  connection. If there is no carrier, or there are two, AdHocAgent stops and tells you what to change.
- A multiplexed port is TCP or WebSocket. The list cannot have a `[UDP]` connection or a virtual connection.
- Both sides must agree that the port is multiplexed.
- A pooled connection object serves one caller after another, so clear your own fields in its `Connection Release` region and on
  close.

→ MANUAL: [Multiplexing](MANUAL.md#multiplexing) · [Declaring a multiplexer](MANUAL.md#declaring-a-multiplexer) ·
[The first byte of a multiplexed socket](MANUAL.md#the-first-byte-of-a-multiplexed-socket) ·
[Declared once, chosen at deployment](MANUAL.md#declared-once-chosen-at-deployment) ·
[Relayed connections in a multiplexer](MANUAL.md#relayed-connections-in-a-multiplexer) ·
[Wiring a multiplexed port](MANUAL.md#wiring-a-multiplexed-port) · [Keys of a cipher](MANUAL.md#keys-of-a-cipher)

</details>

### R4. A client that never loses an order or an event

*Where: a phone that pays in an elevator · a tracker on a cellular link that fails every few minutes · a field-service app in a
basement.*

**Problem.** The socket fails when only half of an order or an alarm is sent. If you send it again, the peer can get it two times, and
if you do not, it is lost. After the reconnect, both sides log in again and find where they stopped.

**Built by hand.**

- an outbox, sequence numbers and acknowledgments, a retry loop,
- idempotency keys and a deduplication table on the server,
- a reconnect state machine with a "where was I" handshake.

**AdHoc.** Declare how long a session stays after its socket closes and which packs each side sends with a guarantee:

```csharp
[Resumable(30 * 60)]
interface Shop : Connects<App, Backend> {
    [Resumable(0)] [L____________<Authorizing, App.Login>] struct Start { }       // nothing to keep before the login
    [Resumable(0)] [____________R<Working, Backend.Welcome>]
                   [____________R<Close, Backend.Denied>]  struct Authorizing { }

    [Resumable(60 * 60 * 24)]                                // a working session waits a day for its phone
    [l____________<(App.Order, App.Location)>]               // Location: a snapshot, the next one replaces it
    [____________r<(Backend.Receipt, Backend.Welcome)>]      // Welcome too: a reclaimed session answers the new login
    struct Working { }

    interface FromApp     : Resumable<App, App.Order>         { int resumable_megabytes => 10; }   // once, in order
    interface FromBackend : Resumable<Backend, Backend.Receipt> { int resumable_megabytes => 4; }
}
```

<details>
<summary>How it runs, why it works, limits</summary>

On the backend, resumption is one call in the ordinary login handler (C#):

```csharp
var ext = conn.ext_connection;
long session_id = pack.resume_token != 0 ? ext.reclaim(pack.resume_token, account_id)   // a parked session of this proved account moves onto this socket
                                         : ext.identify(account_id);         // a first login
// answer with Welcome(session_id) through ext.Internal: after a reclaim, that is the parked session
```

At runtime:

1. When the socket is lost, an identified session is **parked**. Its actors, their states, your objects and the journal stay. The
   socket and the buffers go back to their pools.
2. Offline, the app can continue to send orders. Each order goes into the journal immediately (up to the 10 MB limit) and leaves
   after the reconnect. A `Location` that the app sends during this time is dropped.
3. On the new socket, the ordinary login runs. On the backend, `reclaim` moves the parked session onto the new socket, still in
   `Working`. Then `resume` fires on both ends.
4. The receiver reports its position, and the sender replays from there. Each order arrives **one time, in order**. An order that was
   half sent continues from the byte where the socket stopped.

The cost:

- a journal copy of each guaranteed pack at each send,
- one `Confirm_` for each 64 KiB of guaranteed packs that the receiver gets. `Confirm_` is a service pack that is only the pack id.

The packs themselves carry no extra data, and packs that are not guaranteed are not copied. The service packs are generated for
you, so you declare nothing for them.

![A timeline with three lanes: App on top, the wire in the middle, Backend at the bottom. There are three bands: socket 1, no network, socket 2. On socket 1, Order 41 arrives with a tick and Receipt 41 comes back. A Location snapshot goes through. A red mark cuts Order 42 where the socket fails: lost. In the gap, below the App lane, the journal holds 42 and 43. Order 43 is sent offline and goes into the journal. Order 41 is released after the acknowledgment. A Location sent offline is dropped. In the gap, the Backend lane shows a box for the parked session. It holds the actor, still in Working, your objects and its journal, with no socket and no buffers. It waits up to Resumable(60 * 60 * 24) seconds. On socket 2: Login with the token, then reclaim on the Backend. The parked session moves onto socket 2, and resume fires on both ends. The Backend sends back a Continue_ service pack. Then Orders 42 and 43 are replayed from the journal and ticked one time, in order. Footer: you declare Resumable and Resumable<App, App.Order> and write one reclaim call. Not covered: a reboot without resumable_sync_ms, or a sender without journal files. This causes resume(null) and a new synchronization.](docs/img/readme-never-lose.svg)

**Why it works.**

- Two types of declaration and one call replace an outbox, a retransmit protocol, a deduplicator and a reconnect state machine.
- Resumption is not a second protocol. It is the same login and one `reclaim` call. The conversation on the server continues in the
  same objects as before.
- You select reliability for each pack. Snapshots stay out of the journal.
- When the journal is at its limit, the sending queue stops. This is backpressure, not growth without limit.

**Limits.**

- The guarantee lasts as long as the journal files of the sender. After a reboot, the session continues only with
  `resumable_sync_ms`. Otherwise the receiver gets `resume(null)` and synchronizes again.
- If some state must survive the loss of the journal files, describe it as packs and store them. In a file or in a database row, a
  pack is the same bytes as on the wire. At startup, rebuild the state from these packs.
- Each side, the app included, identifies its connection before it sends a guaranteed pack.
- The session id is not a secret. Authenticate the peer before `reclaim`.

→ MANUAL: [Sessions, guaranteed delivery, UDP](MANUAL.md#sessions-guaranteed-delivery-udp) ·
[Parking a session](MANUAL.md#parking-a-session) · [Packs in flight at the moment of loss](MANUAL.md#packs-in-flight-at-the-moment-of-loss) ·
[Continuing on the accepting side: reclaim](MANUAL.md#continuing-on-the-accepting-side-reclaim) ·
[Guaranteed delivery](MANUAL.md#guaranteed-delivery) · [How the journal works](MANUAL.md#how-the-journal-works) ·
[What the guarantee costs](MANUAL.md#what-the-guarantee-costs) ·
[When the sender has lost its journal](MANUAL.md#when-the-sender-has-lost-its-journal) ·
[Pitfalls of session identity](MANUAL.md#pitfalls-of-session-identity)

</details>

### R5. Guaranteed where it matters, fresh after a reconnect

*Where: multiplayer games · robots, drones and farm machines on radio or mobile links that fail from time to time.*

**Problem.** Inputs, commands and chat must arrive one time and in order, but positions and battery readings must be fresh rather
than reliable. TCP stops at each loss to resend data that is already old, and plain UDP loses commands. The link also goes through
NAT and must be encrypted.

**Built by hand.**

- session restore and a reconnect path,
- sequence numbers, acknowledgments and a resend queue for the commands,
- a second path for samples that does not use all of this,
- NAT keepalives and the TLS configuration on both sides.

**AdHoc.** Over UDP, each pack is guaranteed by default, and you name the packs that can be lost:

```csharp
interface Volatile : _<(Client.PlayerPosition, Server.Telemetry)> { }   // snapshots: the next one replaces the last

[UDP<Volatile>(30 * 60)]                          // over UDP; a parked session waits up to 30 minutes
interface GameLink : Connects<Client, Server> {   // no Resumable<...> here: everything else is guaranteed already
    [l____________<(Client.Input, Client.PlayerPosition, Chat)>]
    [____________r<(Server.Score, Server.Telemetry, Chat)>]
    struct Play { }
}
```

<details>
<summary>How it runs, why it works, limits</summary>

At runtime:

- AdHocAgent declares a guaranteed leg for each host. The leg covers all that the host sends except `Volatile`. When the receiver
  finds a lost datagram, the sender replays the guaranteed packs of that datagram from its journal. A lost position is gone, and the
  next position is already on its way.
- Each datagram costs a 9-byte header, which also carries the acknowledgments.
- The runtime keeps the NAT binding active with a ping after 15 s with no send. It also controls the speed with congestion control
  and sends datagram payloads of up to 1200 bytes.
- With `[Noise]` (NK, IK or KK) on the connection, each datagram is encrypted and authenticated (a 16-byte tag).
- A chain on the connection (`[Zstd]`, `[ChaCha20]`) applies to each pack, so a lost datagram cannot break the compressor
  or cipher for the next packs.
- When a peer stops all communication, its identified session is parked, the same as over TCP. A player who goes offline can then
  come back to the same session.
- `PlayerPosition` (two floats, 64 bits) is a Value Pack: one 64-bit number in C# and Java, with no object for each sample.

![Client on the left, Server on the right. Between them is a row of six datagrams on a dotted UDP line. Each datagram starts with a short header segment that carries its number. One label explains it: 9-byte header, with flags, connection id, series, number. Inside the datagrams, solid orange Input and Chat packs, with the numbers 1 to 5 and a small journal symbol, are guaranteed. Dashed gray Position packs are not guaranteed. A red mark hits the third datagram, with Input 3, Chat 4 and a Position: lost. The fourth datagram, with only a Position, shows the gap in the numbers, and the receiver asks to continue. Row one, guaranteed, what Server receives: Input 3 and Chat 4 come again in the fifth datagram, with the tag replayed from the journal. The packs arrive one time, in order: 1 2 3 4 5. Row two, not guaranteed: the lost Position has a cross, and the next Position arrives. The next one replaces it, with no replay. Bottom left in orange: UDP<Volatile>(30 * 60), with the caption: on TCP, you name the packs that must not be lost. On UDP, you name the packs that can be lost. A note: Position is PlayerPosition with the fields float x and float y. It is 64 bits, one number: a Value Pack. A settings card: keepalive 15 s for NAT, idle 30 s, mtu 1200 bytes, window 256 KiB, congestion control on, X25519 key. Each datagram is encrypted and authenticated with a 16-byte tag.](docs/img/readme-udp-selective.svg)

**Why it works.** Reliability is a declaration for each pack, by name:

- *On TCP, you select the packs that must not be lost.*
- *On UDP, you select the packs that can be lost.*

One socket, one state machine and one set of handlers carry both types of packs. Loss recovery, NAT keepalive, congestion control
and encryption are part of the runtime, and its settings tune them. You do not maintain them as a separate layer.

**Limits.**

- Not in TypeScript: a browser cannot open a UDP socket, so a browser player is a separate host on a WebSocket connection.
- Dart has UDP in `dart:io`, but not in a web build.
- A `[UDP]` connection has its own port and cannot be in a multiplexer.
- The journals of a `[UDP]` connection have a fixed size of 100 MB for each sending host.
- Identify the connection before you send guaranteed packs.

→ MANUAL: [UDP connections](MANUAL.md#udp-connections) · [Every pack guaranteed, both ways](MANUAL.md#every-pack-guaranteed-both-ways) ·
[Leaving packs unguarded on UDP](MANUAL.md#leaving-packs-unguarded-on-udp) · [Rules for UDP connections](MANUAL.md#rules-for-udp-connections) ·
[Per-pack chains on connections that guarantee packs](MANUAL.md#per-pack-chains-on-connections-that-guarantee-packs) ·
[Value Packs](MANUAL.md#value-packs)

</details>

### R6. A gateway that never needs a schema update

*Where: sensors behind a gateway · devices behind NAT that reach the cloud through a rendezvous broker · browser dashboards that reach
private services through a hub · a technician's tool that reaches one vehicle through the backend that the vehicle dialed.*

**Problem.** The middle host decodes each message and encodes it again, which costs two passes and a heap object for each message.
The middle host also sees plaintext. When a message gets a new field, you must build each gateway again and deploy it.

**Built by hand.**

- a bridge with its own copy of each message type,
- a scheme of your own to multiplex many devices over one uplink,
- encryption that stops at the gateway,
- queues without end-to-end backpressure.

**AdHoc.** Declare a **virtual connection** between the two endpoint hosts, with the gateway only on its path:

```csharp
interface SensorToGateway : Connects<Sensor, Gateway> { [_____lr_____<Ping>] struct One { } }   // the physical legs
interface GatewayToCloud  : Connects<Gateway, Cloud>  { [_____lr_____<Ping>] struct One { } }

[Zstd(6), ChaCha20]                                   // end to end: compressed once, sealed past the gateway
interface SensorToCloud : VirtuallyConnects<Sensor, Cloud, Gateway> {
    int VirtuallyConnects<Sensor, Cloud, Gateway>.MaxTunnels => 65536;   // many sensors, one uplink: a 2-byte tunnel_id
    [l____________<(Sensor.Reading, Sensor.Alarm)>]
    [____________r<Cloud.Config>]
    struct Run { }
}
```

<details>
<summary>How it runs, why it works, limits</summary>

At runtime:

- Sensor and Cloud get the full connection (packs, actor, state machine) on a tunnel. The gateway gets a generated **Relay** and a
  router. In the `Tunneling` region of the router, your code maps a `tunnel_id` to the outbound connection.
- The relay forwards the bytes of each tunnel but does not decode or assemble them, and it does not have the schema. A 1 GB tunnel
  and a 64-byte tunnel cost it the same memory.
- When the uplink is slow, the relay stops its reads, and TCP backpressure reaches the original sender. No queue grows in the
  gateway.
- When a sensor disappears in the middle of a frame, only its own tunnel ends, with `ABORT`. The uplink and the other tunnels
  continue. Actors, deadlines, `[Grouped]` and guaranteed delivery work through a tunnel as on a direct link.
- The chain runs only at the two endpoints, so the gateway forwards compressed, encrypted chunks and holds no key. You can also add
  a chain on the radio leg: chains on the hops protect the links, and a tunnel chain protects the conversation.

![Four sensors on the left (tunnels 1 to 4), a Gateway in the middle, the Cloud on the right. Short blue radio legs go from the sensors to the gateway, each inside a thin sleeve. One leg has key symbols at its two ends, with the label: optional hop chain for each radio leg, protects only the link. One thick blue uplink goes from the gateway to the Cloud. It carries the tunnel frames of all sensors, mixed together, with the label frame = [id][tid][len][data]…[0]. The tunnel_id of each frame is purple, and the data is hatched as sealed. Above, a nested bundle of dashed purple lines goes from each sensor over the gateway directly down into the Cloud. Its label is SensorToCloud: VirtuallyConnects<Sensor, Cloud, Gateway> with [Zstd(6), ChaCha20] end to end. A sealed envelope is on the bundle, with a note: sealed chunks, the gateway holds no key. Inside the gateway there are only a funnel, a small router table and three chips. The funnel is the Relay: it reads the pack id and the tunnel_id and forwards regions. The router table is Tunneling (your code): tunnel_id to the uplink. The chips: no schema, no key, one region in memory. An orange callout: Sensor.Reading gets a new field, and you do not build the gateway again. The radio leg of sensor 3 is cut (gone). Its frame on the uplink ends with a red ABORT instead of the terminator. Only tunnel 3 ends. The uplink and the other tunnels continue. At the bottom, a pale orange backpressure arrow goes from the uplink back below the gateway to a sensor. The uplink is slow, the relay stops its reads, the TCP window closes and the sender becomes slower. This is end-to-end backpressure, and no queue grows in the gateway.](docs/img/readme-gateway-relay.svg)

**Why it works.**

- The gateway does not know the schema. When sensor packs change, you do not change or deploy the gateway again.
- Constant memory and end-to-end backpressure replace queues that grow.
- The payload stays confidential through the hop, because the relay has no stage code and sees no plaintext.
- One declaration gives the gateway code and the endpoint code. AdHocAgent checks the route against the physical legs.

A relay is the right choice only when the middle host must not read what it carries. Select by what the middle host must do:

| The middle host must… | Use | Recipe |
|:--|:--|:--|
| route bytes between connections and never read them | a virtual connection and its generated Relay | this one |
| be the one public port in front of a hidden host | a relayed connection in a multiplexer | [R3](#r3-one-public-port-for-many-services) |
| keep a payload and replay it later, without its schema | a trim | [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read), [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) |
| route by metadata and leave the payload opaque | pack headers and a trim | [R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) |
| answer a call by calling further on | a cascading RPC | [MANUAL](MANUAL.md#cascading-rpc-multi-hop-relay) |
| examine, transform or fan out the content | a Smart middle that you build from the stream API (AdHoc generates none) | [MANUAL](MANUAL.md#choosing-what-the-middle-tier-does) |

**Limits.**

- `[ChaCha20]` conceals but does not authenticate. A relay cannot read the tunnel, but it can change the bytes, and the endpoints
  do not detect this change. For integrity, add a MAC stage.
- For a chain on a tunnel, your code injects the key at both endpoints, with a new key for each stream.
- While a relay waits for a slow outbound connection, its inbound connection receives nothing else.
- A virtual connection goes only over physical legs and is never in the list of a multiplexer.

→ MANUAL: [Virtual connections and relays](MANUAL.md#virtual-connections-and-relays) ·
[Declaring a virtual connection](MANUAL.md#declaring-a-virtual-connection) ·
[Tunnel-only and structured virtual connections](MANUAL.md#tunnel-only-and-structured-virtual-connections) ·
[MaxTunnels](MANUAL.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay: the runtime primitive](MANUAL.md#relay-the-runtime-primitive-on-a-relay-host) · [Closing a tunnel](MANUAL.md#closing-a-tunnel) ·
[Transform chains over a tunnel](MANUAL.md#transform-chains-over-a-tunnel) ·
[Choosing what the middle tier does](MANUAL.md#choosing-what-the-middle-tier-does)

</details>

### R7. Live dashboards and consoles in the browser

*Where: web apps · operator consoles · fleet and monitoring dashboards.*

**Problem.** A browser dashboard in TypeScript needs all of this over one connection:

- live data that the server pushes to it,
- typed calls to the server,
- sometimes a question from the server back to the browser,
- subscriptions that end when the tab closes.

**Built by hand.**

- a query endpoint and a separate push channel,
- a text envelope with a type string and a request id,
- a map of pending requests with timeouts,
- a subscriber table with a sweeper,
- TypeScript interfaces copied from server classes,
- 64-bit ids sent as strings.

**AdHoc.** One connection and three actor shapes, each with its own cost. `Dashboard` is an `InTS` host, and `Server` is
an `InJAVA` host:

```csharp
class Sample { int metric; longJS at; float value; }   // longJS: a 64-bit field kept within ±2⁵², exact in a TypeScript number

interface Console : Connects<Dashboard, Server>
{
    interface Notify : Actor                            // function group: fire-and-forget, both ways
    {
        [____________r<(Note, Alert)>] struct Messages { }
        [l____________<Flag>]          struct Flags    { }
    }

    (L____________, CpuList) getCpu(ForPeriod req);     // RPC: the browser asks the server
    (____________R, Status)  status(NoArg _);           // RPC: the server asks the browser

    [Idle(120)]                                         // a tab that stops renewing is let go
    interface Feed : Actor                              // stateful: up to 16 live subscriptions per tab
    {
        int Actor.MaxActiveInstances => 16;

        [L____________<Live, Subscribe>]
        struct Start { }

        [____________r<Sample>]                         // pushed by the server
        [l____________<Subscribe>]                      // renews the lease
        [L____________<End, Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>How it runs, why it works, limits</summary>

![One browser dashboard in TypeScript and one Java server, connected by a single WebSocket, with three lanes for three conversation shapes. Orange shows packs that the browser sends, blue shows packs that the server sends, and yellow shows what is generated. Notify, a function group: the server pushes Note and Alert, and the browser sends Flag. One shared object on each host serves them, and there is nothing to get, track or release. The RPC getCpu: the browser's caller instance moves through Call, Reply and End while ForPeriod goes out and CpuList comes back. The server answers through a pooled context that it does not register. The RPC status has the same shape in the opposite direction: the server asks and the browser answers. Feed: up to sixteen stateful subscriptions under Idle 120, each an instance pair with its own address. Subscribe opens a subscription, and the server pushes Sample packs. A renewal from the browser keeps the subscription active. On the server, an hourglass ends an instance when the browser does not renew it in time. The server's own Samples do not count as renewals. The socket dispatches by pack id and actor address. A padlock says that the server key seals each record (Noise NK, ChaCha20-Poly1305), and the browser pins this key. A chip says: no type strings, no correlation ids, no switch, no sweeper.](docs/img/readme-recipe-dashboard.svg)


**At runtime.**

- All data goes on one WebSocket that the browser dials. The receiver dispatches by pack id and actor address, never by a type
  string.
- `Notify` is one shared object for each host. The browser calls `Notify.Flags.send_Flag(flag, conn)` at any time, and there is
  nothing to get, track or release.
- `getCpu`: the reply reaches the code that asked, and your code sends no request id. When the pool has free objects, neither side
  allocates an actor object for a call.
- `Feed`: each subscription is an instance pair with its own address. Only packs from the browser renew `[Idle(120)]`, not the
  server's `Sample` pushes. As a result, the subscriptions of a frozen tab end automatically. A closed tab closes the connection and
  all its instances.
- With `[Noise(NoiseAttribute.Pattern.NK)]` on the connection, each runtime connection of this type is encrypted, on `ws://` and on
  `wss://`. It makes a Noise NK handshake first and then uses ChaCha20-Poly1305 for each record. The TypeScript client pins the
  server's key in the generated region "The keys of Noise".

**Why it works.**

- One description is the contract between TypeScript and Java: types, push, calls in both directions and the lifecycle of a
  subscription. The generator makes matching code for both ends, and you change the contract in one place.
- Each shape pays only for what it needs:
  - A function group makes and tracks nothing.
  - An RPC needs no map of request ids, and its replier registers nothing.
  - A subscription is one pooled instance pair.
- `longJS` keeps ids up to 2⁵² − 2 exact in a plain TypeScript `number`. On the wire, it makes them narrower, like any `[MinMax]` field.

**Limits.**

- A TypeScript host only dials. It cannot accept connections.
- The RPC shorthand sets no limit on concurrent calls. To set a limit, write the full actor with `MaxActiveInstances`.
- Handlers run on the loops of the connection, so a slow handler stops its direction. Give long work to another thread.

→ MANUAL: [Four kinds of actor](MANUAL.md#four-kinds-of-actor) · [Function-group actor](MANUAL.md#function-group-actor) ·
[RPC methods](MANUAL.md#rpc-methods) · [\[Deadline\] and \[Idle\]](MANUAL.md#per-instance-timers-deadline-and-idle) ·
[longJS](MANUAL.md#longjs-and-ulongjs) · [Keys of a cipher](MANUAL.md#keys-of-a-cipher) ·
[The two loops](MANUAL.md#the-two-loops-threads-and-actor-handlers)

</details>

### R8. Long-running jobs with progress, cancel and deadlines

*Where: exports, renders and reports in apps · batch imports on a backend · test routines on a field controller.*

**Problem.** A job takes minutes, and the user wants to see its progress, cancel it and run several jobs at the same time. The
server must limit the number of jobs for each client and stop the jobs that are stuck. A late message must never start a finished
job again.

**Built by hand.**

- a start endpoint that returns a job id,
- a polling endpoint or a push channel for the progress,
- a job table with a status column, and a cancel endpoint,
- a timer for each job and a counter for each client,
- special code for each race condition.

**AdHoc.** The job is a stateful actor: a small state machine that both hosts run.

```csharp
interface Export : Actor
{
    int Actor.MaxActiveInstances => 8;                    // eight jobs per client at once

    [L____________<Reply, ExportRequest>]
    struct Call { }

    [____________R<Running, ExportAccepted>]
    [____________R<End, ExportRejected>]
    struct Reply { }

    [Deadline(600)]                                       // each job's own ten minutes
    [____________r<ExportProgress>]                       // the server reports, the state stays
    [l____________<ExportCancel>]                         // the client asks to stop
    [____________R<End, (ExportResult, ExportCancelled)>]
    struct Running { }
}
```

<details>
<summary>How it runs, why it works, limits</summary>

![On the left is the Export state machine that both hosts run. It has four boxes: Call, Reply, Running and End. The color of each arrow shows the sender. ExportRequest comes from the client. ExportAccepted or ExportRejected comes from the server. ExportProgress from the server and ExportCancel from the client are loops that stay in Running. ExportResult or ExportCancelled goes from the server to End. An hourglass in Running shows Deadline 600 seconds. A caption says that the server leads Running and that the client can only ask. On the right is one connection with three instance pairs, one for each job, below a counter of 3 of 8 (MaxActiveInstances). Each pair has its own address and state. Two pairs are in Running, each with its own hourglass at a different fill level. One pair is still in Reply. A ninth Acquire ends in a gray box: null, refused, nothing sent. If a peer opens a ninth instance, its connection is aborted. At the bottom is the race that the epoch closes. The client's ExportCancel, with epoch 2, crosses the server's ExportResult. The server instance is already released, so the cancel arrives for an unknown instance with an epoch other than 0, and the server drops it. The client receives the result, and the job is done.](docs/img/readme-recipe-long-jobs.svg)


**At runtime.**

- `Export.Acquire(conn)` (`acquire` in TypeScript) opens a job. Each job is an instance pair with its own address, so eight jobs can
  run at the same time on one socket.
- A ninth `Acquire` returns `null` (`undefined` in TypeScript) and sends nothing. If a peer opens a ninth job, the host treats the peer
  as hostile and aborts the connection. Put your own admission rule (for example, a quota for each account) into the `Check limit`
  injection point.
- Only the server leads `Running`, so the client can only ask: `ExportCancel` is a stay pack. The server decides with
  `ExportCancelled` or `ExportResult`. The generated code refuses to send a pack that the current state does not allow.
- Each transition increments the 4-bit epoch of the instance, and each pack carries this epoch. A cancel that crosses the result arrives
  for a server instance that no longer exists. The cancel's epoch is not 0, so the server drops it, and the client receives the result
  as usual.
- `[Deadline(600)]` costs one field for each instance and no timer object. When the time runs out, `OnDeadline` releases only that job,
  and the connection and the other jobs continue.
- In `END OnActivate`, give the result to an object that lives longer than the conversation. Then the instance goes back to its pool for
  the next job.

**Why it works.** The life cycle of a job is one declared state machine, which both hosts run and enforce. The usual race conditions
cannot occur, because each state has one leader and the epoch drops old packs. A job costs one instance from a pool and one deadline
field. You need no job table, no polling and no sweep.

**Limits.** In a state that the server leads, a cancel is only a request that the server answers, and the description shows this.
`[Deadline]` and `[Idle]` end one instance, but `[ReceiveTimeout]` and `[TransmitTimeout]` end the whole connection.

→ MANUAL: [When the RPC shorthand is not enough](MANUAL.md#when-the-rpc-shorthand-is-not-enough) ·
[The side that leads a state](MANUAL.md#the-side-that-leads-a-state) ·
[Opening an instance and its limit](MANUAL.md#opening-an-actor-instance-and-its-limit) ·
[How an instance ends](MANUAL.md#how-an-actor-instance-ends) ·
[\[Deadline\] and \[Idle\]](MANUAL.md#per-instance-timers-deadline-and-idle) ·
[Your code lives in the actor](MANUAL.md#your-code-lives-in-the-actor)

</details>

### R9. Fan-out subscriptions with leases

*Where: market data to traders · a new config or an alert to each vehicle of a model · chat rooms · watchers of a live list.*

**Problem.** One event must reach each subscriber of a feed, through any connection or relay. Subscribers come and go, and some of
them disappear without an unsubscribe.

**Built by hand.**

- maps of subscribers by connection id, under a lock,
- lease timestamps and a sweeper thread,
- cleanup code on each path that closes a connection,
- a separate path for subscribers that come through a gateway.

**AdHoc.** A subscription is a stateful actor with the `[Grouped]` attribute, and `[Idle]` is its lease:

```csharp
interface Telemetry : Connects<Vehicle, Backend>
{
    [Idle(300)]                                   // a vehicle that stops renewing is let go
    [Grouped]                                     // the Backend gathers instances of all connections into groups
    interface Subscription : Actor
    {
        int Actor.MaxActiveInstances => 4;

        [L____________<Live, Vehicle.Subscribe>] // "model X, region Y"
        struct Start { }

        [____________r<(Backend.ConfigUpdate, Backend.RegionAlert)>]
        [l____________<Vehicle.Subscribe>]        // renewals push the lease
        [L____________<End, Vehicle.Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>How it runs, why it works, limits</summary>

![The memory of the backend holds Connection.Groups, a list of three groups: model X region Y, model X region Z, and floor 3. Each group is a chain of subscription instances, linked through their own prev and next fields. A lock is at the head of each chain: the group is its own lock. A ConfigUpdate goes into the first group and walks along its chain. From each member, one pack goes into the send queue of that member's vehicle, so a slow vehicle does not delay the others. On the right are six vehicles, each with its own link to the backend. Three members leave by themselves. V4 moves out of the first group after its Unsubscribe ends the instance. V3 fades out of the second group when Idle 300 runs out, because V3 stopped its renewals. V6 drops out of the third group when a lightning bolt breaks its connection. The footer says: no subscriber map, no sweeper, join and leave in O(1) with no allocation, and Idle counts only what the vehicle sends.](docs/img/readme-recipe-fanout.svg)


Your code on the backend (Java). A subscription joins a group, and a push walks a group:

```java
// a subscription arrives: the instance joins the group of its model and region (groupFor is yours)
Subscription.State.Start.OnReceived.Vehicle_Subscribe.handlers.add(
        (pack, conn, actor, transmitter) -> actor.join(conn, groupFor(pack)));

// a push to one group: walk it under its own lock - each send only queues
g.acquire();
try { for (Subscription s = g.head; s != null; s = s.next) Subscription.State.Live.ONE.transmitter.send(update, s.connection, s); }
finally { g.release(); }
```

**At runtime.**

- To join or to leave a group costs O(1) and allocates nothing. Walk a group under its own lock, with `acquire` and `release` as above.
  TypeScript has only one thread, so it walks a group without a lock.
- The walk holds the lock only while it puts packs in queues, because a send only puts a pack in the queue of its connection. A full
  queue refuses the pack with `false`, so a slow vehicle never delays the others.
- An instance leaves its group by itself, in its `Release`. This occurs after `Unsubscribe`, when `[Idle]` or a `[Deadline]` runs out,
  or when its connection or tunnel closes. As a result, a group never holds a subscriber that is gone.
- `[Idle]` counts only the packs that come from the vehicle. Updates that you push to a subscriber that disappeared do not keep it alive.
- In the same way, `Connection.Groups` keeps lists of groups of other kinds: instruments, models, regions or rooms.
- Subscribers behind relay hosts work in the same way. If you declare the actor on a virtual connection, the server puts the instances
  from all its relays into its groups. When a tunnel closes, its members leave their groups.
- Inside one connection, a multicast actor (`MaxActiveInstances => +4`) adds a group address on the wire. `cast(pack, connection)` sends
  the pack one time, and the peer gives it to each member.

**Why it works.** Each way the conversation can end also ends the membership, so you need no subscriber table, no sweeper and no lease
records. The data that you keep for a subscriber is in the instance, and each handler receives the instance. For market data, the
ticks become smaller with `[MinMax]`, varints and `TimeSpanDef` for recent moments
([R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes)). Orders go on a guaranteed leg on the same connection
([R4](#r4-a-client-that-never-loses-an-order-or-an-event)).

**Limits.** A group is a list in the memory of one host process. If a backend has several processes, your code must route between them.
An `UNLIMITED` swarm sets no limit on the number of instances that a peer can open. Use it only between trusted hosts.

→ MANUAL: [Actors of many connections: \[Grouped\]](MANUAL.md#actors-of-many-connections-grouped) ·
[\[Deadline\] and \[Idle\]](MANUAL.md#per-instance-timers-deadline-and-idle) · [The group address](MANUAL.md#the-group-address) ·
[How an instance ends](MANUAL.md#how-an-actor-instance-ends) · [Concurrency modes](MANUAL.md#concurrency-modes)

</details>

### R10. Files, media and OTA updates of any size, resumable

*Where: firmware for vehicles and field controllers · video attachments in a chat or field-service app · archives between services.*

**Problem.** Hundreds of megabytes must go through a link that drops, into a host that cannot hold them in memory. After a drop, a
transfer must not start again from zero, and it must not wait forever. The receiver must check the data before it uses it.

**Built by hand.**

- multipart or ranged-download endpoints,
- a resume protocol with chunks and offsets,
- temporary files on each hop,
- a checksum step and a timeout for each transfer,
- size checks after the data arrive.

**AdHoc.** Select the tool by the shape of the transfer:

| The transfer | Declare | What you get |
|:--|:--|:--|
| a file or an archive with a known length | an `[S(N)] File` field | one varint length, then the bytes, which go from your source to the socket and from the socket into your sink.<br>If the total is more than `N`, the receiver refuses it before it reads a payload byte |
| a live feed, or data with a length that is not known at the start | an `[S(N)] Stream` field | chunks `[len][data] … [0x0000]`, each length in two bytes.<br>The source can stop early or never.<br>Both sides enforce `[S(N)]` |
| hundreds of MB through a link that drops | chunk packs in a stateful actor + `Resumable<Sender, Chunk>` | a lost socket parks the session.<br>After the reconnect, the journal sends again exactly the data that the receiver did not get whole |
| a reboot, or an outage longer than the session | an offset in a pack, which the receiver keeps in persistent storage | a new session continues from that offset |

AdHoc moves its own projects in this way: each upload of a description and each download of generated code is one list of
`(path, [S(0x5_000_000)] Stream)` entries. AdHoc compresses them while they move, and no buffer anywhere has the size of the archive.

An OTA update through a cellular link uses the last two rows together:

```csharp
/**
<see cref = 'InJAVA'/>-                                  // on the vehicle, FirmwareChunk is abstract...
<see cref = 'FirmwareChunk'/>
<see cref = 'InJAVA'/>                                   // ...and every other pack concrete
*/
struct Vehicle : Host { }

class FirmwareChunk { uint offset; [D(65_536)] Binary[,] data; }   // up to 64 KiB per chunk

[Resumable(60 * 60 * 24)]                                // a parked session waits a day
interface Telemetry : Connects<Vehicle, Fleet>
{
    /* ... your login states ... */

    interface Update : Actor
    {
        int Actor.MaxActiveInstances => 1;               // one update at a time per vehicle

        [____________R<Offered, FirmwareOffer>]          // size, a [D(32)] Binary[] sha256, a [D(64)] Binary[] signature
        struct Start { }

        [L____________<Downloading, Accept>]             // Accept { uint from_offset; }
        [L____________<End, Decline>]
        struct Offered { }

        [Deadline(6 * 3600)]                             // six hours at most
        [____________r<FirmwareChunk>]
        [l____________<Progress>]
        [L____________<End, (Installed, Rejected)>]
        struct Downloading { }
    }

    interface FromFleet : Resumable<Fleet, FirmwareChunk> { int resumable_megabytes => 128; }
}
```

<details>
<summary>How it runs, why it works, limits</summary>

![Top band: the backend reads a 100 MB image from the disk in blocks into one small socket buffer. A train of FirmwareChunk packs goes along the wire. Each pack has an offset and up to 64 KiB of data. On the vehicle, the data of each chunk comes as a window of the receive buffer. It goes directly to flash, with no 64 KiB array. Each host has a flat memory gauge: one buffer for each direction, for data of any size. Middle band: the Update state machine, with the states Start, Offered, Downloading and End. FirmwareOffer (a 32-byte sha256 and a 64-byte signature) comes from the backend. Accept with from_offset, or Decline, comes from the vehicle. FirmwareChunk and Progress are loops on Downloading. Installed or Rejected goes to End. Downloading has an hourglass with a six-hour Deadline and a badge: MaxActiveInstances 1, one update at a time. Bottom band: a progress bar with one cell for each chunk. At a lightning bolt, the socket is lost and the backend parks the session. After the reconnect, the login and the reclaim, the vehicle names its position. The two cells after this position have an outline: the journal sends them again, one time each and in order. The chunk that the loss cut continues from the byte where it stopped. At a power symbol, the vehicle reboots and its session is gone. An orange marker, Accept with from_offset, shows a new session that continues from the offset that the vehicle kept.](docs/img/readme-recipe-big-transfers.svg)


**At runtime.**

- Memory use does not grow. A `File` or `Stream` conduit moves bytes in blocks between your source or sink and the one socket buffer
  of its direction. In the OTA, `FirmwareChunk` is abstract on the vehicle, so the data of each chunk comes
  as windows of the receive buffer. Your code writes these windows directly to flash, with no 64 KiB array.
- Short dropouts: the backend parks the session, with `Update` in `Downloading`. The vehicle comes back, and your login reclaims the
  session. Then the vehicle names the position up to which its data is whole. The backend sends its journal again from that
  position: each chunk one time, in order. A chunk that the loss cut in the middle continues from the byte where the socket stopped.
- Reboots and long outages: the journal lasts only as long as the parked session (here, one day). After a reboot, the vehicle no longer
  has its side of the journal. For this case, the vehicle keeps its offset in persistent storage and answers `Accept { from_offset }` in
  a new session. The backend moves to that position in its image file. Without `FromFleet`, this offset alone gives a variant with no
  journal.
- `sha256` and `signature` are `Binary` arrays of fixed size with no length prefix. Your code checks them before it answers `Installed`.
  `[Deadline]` ends a download that is stuck. `MaxActiveInstances => 1` refuses a second update.

**Why it works.** You declare the resume, and you do not build it. For dropouts, you need a chunk pack and a guaranteed leg. For
reboots, you need one offset field. The update flow is one state machine that both sides run: offer, accept or decline, download with
progress, install or reject.

A 1 GB image uses the same socket buffers as a 64-byte status pack. The description sets the only extra cost: on the
backend, up to 128 MB of journal that is not acknowledged, for each vehicle connection. This journal is in memory first, then in 4 MB
files on the disk. The variant with only an offset does not have this cost.

**Limits.** A `Stream` or `File` can be in transit at the time of a loss. It continues from the byte where it stopped only if its pack
is guaranteed and the journal is still available. A reboot loses the journal, so links that drop use chunk packs: their offset stays
after the journal is lost. A conduit source runs on the transmit loop and must answer `Read` quickly. The dialing side restores its own
state when `resume` fires.

→ MANUAL: [Raw conduits](MANUAL.md#raw-conduits---stream-and-file) · [The size cap \[S(N)\]](MANUAL.md#the-size-cap-of-a-conduit---sn) ·
[Delivering an archive of any size](MANUAL.md#worked-example---delivering-an-archive-of-any-size) ·
[Binary, File or Stream](MANUAL.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes) ·
[Guaranteed delivery](MANUAL.md#guaranteed-delivery) · [Packs in flight at a loss](MANUAL.md#packs-in-flight-at-the-moment-of-loss) ·
[Abstract packs](MANUAL.md#abstract---your-code-holds-the-data) ·
[Restoring a receiving side](MANUAL.md#restoring-the-state-of-a-receiving-side)

</details>

### R11. A log broker that compresses once and fans out

*Where: event and audit logs · telemetry history · device trip logs.*

**Problem.** Producers send events, and a broker writes them to the disk and gives them to many consumers. One of two problems occurs:

- The broker decompresses each batch and compresses it again for each consumer.
- The compression occurs outside the protocol, and the typed messages are lost.

The broker also depends on each event schema.

**Built by hand.**

- batch envelopes with a compression flag,
- a broker that decodes records to append them and encodes them again for each consumer,
- a schema registry that the broker reads.

**AdHoc.** Put a trim inside a transform chain: `Zstd` on the left of the cut, `ChaCha20` on the right. This is the worked
example from MANUAL:

```csharp
interface FromProducer : IfSendingFrom<Producer, ProducerToBroker> { }
interface FromBroker   : IfSendingFrom<Broker,   BrokerToConsumer> { }

// stored compressed: the broker decrypts the link, keeps the Zstd blob, and never sees an Event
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
<summary>How it runs, why it works, limits</summary>

![A producer holds a typed Event. It compresses the Event one time with Zstd and encrypts it with ChaCha20 for its link. The broker runs only the inverse cipher with the key of that link. It appends the compressed blob to an append-only log of bricks with the letter z. The label of the log says: Zstd blobs, never an Event. The broker has no schema, no compressor and no Event code. On the way out, the broker encrypts the same bytes with the link key of each consumer. Four consumers decrypt and decompress the bytes and get a typed Event. A table below shows: compress 1 time at the producer, compress again 0 times in the broker, decompress N times at the consumers. A ruler shows the chain: leaf, Zstd, the cut marker, ChaCha20, wire. The broker runs only the part on the right of the cut. The part on the left of the cut is the stored form, a Zstd blob.](docs/img/readme-recipe-log-broker.svg)


**At runtime.**

- Producer → Broker: the producer serializes and compresses the `Event` one time, then encrypts it for this connection. The broker
  runs only `ChaCha20⁻¹` and appends the compressed bytes to its log: `store(bytes)`.
- Broker → Consumer: the broker gives back the same bytes, `replay(bytes)`, encrypted with the connection key of that consumer. The
  consumer decrypts and decompresses the bytes and gets a typed `Event`.
- On the broker, `Event` is bytes in and bytes out. The broker never builds an `Event` and never encodes one again. For this reason, the
  generator gives the broker no code for the `Event` type.
- All other legs run the full chain, with a typed `Event` at both ends.

**Why it works.** N consumers cost one compression, not N. The disk stays small, and the broker has no compressor and no schema. When
events get new fields, you do not change the broker or build it again. Each link has its own session key for encryption, and the
log stays compact. Retention and replay use the bytes on the disk as they are. You can keep the live consumers as a `[Grouped]` actor
with an `[Idle]` lease ([R9](#r9-fan-out-subscriptions-with-leases)).

**Limits.**

- Both links need an encrypted transport: the pack-level `ChaCha20` uses the session keys of each connection. The broker holds those
  keys and sees the compressed plaintext.
- If the broker must not see the plaintext, use a cipher stage of your own with a key that only producers and consumers share. Then cut
  at the wire end: this is the store with no keys from [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read).
- The chain on the left of the cut (`Zstd` and its level) is the persistent format of the log. Name it one time in a flow. To change it,
  declare a new flow next to the old one, and do not edit the old flow.

→ MANUAL: [A schema-blind log broker](MANUAL.md#worked-example---a-schema-blind-log-broker) ·
[The depth decides what the store must run](MANUAL.md#the-depth-decides-what-the-store-must-run) ·
[The three trims](MANUAL.md#the-three-trims-and-who-holds-what) · [Keys of a cipher](MANUAL.md#keys-of-a-cipher) ·
[Trim pitfalls](MANUAL.md#trim-pitfalls)

</details>

### R12. Least-knowledge hosts: every role sees only its own messages

*Where: trial and paid client tiers · staff consoles · partner and analytics services · device classes with different rights.*

**Problem.** Each service and each client links the same message library. As a result, a guest client has the code to build staff
messages, and an analytics service has the credential types. The handlers check by hand "who can send what, and when".

**Built by hand.**

- a shared message library on all hosts,
- authorization middleware that examines the message types for each role,
- order checks in handlers ("not before the login"),
- DTO subsets for each client tier,
- special limits against peers that open too much or send too much.

**AdHoc.** A connection lists the packs that each side can send in each state, and tags and filter templates select the packs by role:

```csharp
public class Catalog
{
    public class Item  { int sku; string title; }
    public class Price { int sku; long cents; }

    /// 🔒 staff only
    public class Margin { int sku; int percent; }
}

[SkipDoc(@"🔒")]
interface NoStaff<SCOPE> { }                    // a policy written once, applied anywhere

interface GuestLink : Connects<Shop, Guest>
{
    [l____________<NoStaff<@Catalog>>]          // Item and Price: Margin is not in Guest's code
    [____________r<Guest.Browse>]
    struct Start { }
}

interface StaffLink : Connects<Staff, Shop>
{
    [L____________<Authorizing, Staff.Login>]   // before the login: Login, nothing else
    struct Start { }

    [____________R<Working, Welcome>]
    [____________R<Close, Denied>]
    struct Authorizing { }

    [l____________<Staff.SetPrice>]
    [____________r<@Catalog>]                   // staff see the whole catalog, Margin included
    struct Working { }
}
```

<details>
<summary>How it runs, why it works, limits</summary>

![A matrix. The rows are the hosts: Guest in TypeScript, Staff in C# and Shop in Java. The columns are the packs: Item, Price, Margin with a padlock tag, Browse, Login, Welcome and Denied, SetPrice. A filled cell means that the pack is generated in that host. An empty cell means that the pack is not in the code of that host. Guest has only Item, Price and Browse. Staff has all packs except Browse. Shop has all of them. A funnel with the label SkipDoc padlock keeps Margin off the guest link and crosses out the Guest Margin cell. On the left are the states of the staff link. Start accepts only Login from Staff. In Authorizing, Shop answers Welcome or Denied. Denied goes to Close, and Welcome goes to Working. In Working, Staff sends SetPrice, and Shop sends the catalog. A crossed-out SetPrice in Start is refused before it leaves and reported as DISCARDED_BYSTATE. On the right are four guard rails. A pack that the state does not allow is refused and reported. An unknown pack id closes the connection as a lost link. One instance more than MaxActiveInstances aborts the connection. A conduit above its S(N) cap causes an exception.](docs/img/readme-recipe-least-knowledge.svg)


| Host | Its generated code holds | Not in its code |
|:--|:--|:--|
| `Guest` (TypeScript) | `Item`, `Price`, `Browse` | `Margin`, `Login`, `SetPrice`, `Welcome`, `Denied` |
| `Staff` (C#) | `Login`, `Welcome`, `Denied`, `SetPrice`, `Item`, `Price`, `Margin` | `Browse` |
| `Shop` (Java) | all eight packs | - |

**At runtime.**

- The code of a host contains only the parts that the host uses. These are its connections, the packs that it sends or receives, and
  the types that these packs are made of. A pack that a role must not send or parse is not in the code of the host for that role.
- Before a pack goes out, the current state checks its id. A `SetPrice` before the login is refused and reported (`DISCARDED_BYSTATE`).
  An unexpected id that arrives goes to the error handler of the receiver.
- If the receiver cannot dispatch a pack id at all, it closes the connection as a lost link, and a resumable session parks. On a
  serial line, the receiver drops only that frame. If a peer opens one actor instance more than `MaxActiveInstances`, its connection
  is aborted. A conduit above its `[S(N)]` fails with an exception.
- A host that only keeps a payload behind a trim gets no code for the payload type
  ([R1](#r1-object-storage-that-keeps-bytes-it-cannot-read)).

**Why it works.** The structure of the generated code gives each host the least privilege. A pack that a host must not send or parse is
not in its generated code. The generated state machines of both sides enforce the order of the protocol, not your handler code.
Tags make a large description easy to manage: a new pack in `Catalog` with the 🔒 tag stays off the guest link by itself.

**Limits.**

- This is not authentication. To know who the peer is, you still need your login and the server-key pinning of the transport.
- A pack that two tiers share is in the code of both tiers. If the tiers must have different packs, split the pack.
- Filter patterns are regular expressions that are case-sensitive and not anchored. An emoji tag must match code point for code point.
- People with different rights on one host are roles, not hosts: see [R23](#r23-roles-and-rights-who-may-use-what-on-one-host).

→ MANUAL: [Declaring a connection](MANUAL.md#declaring-a-connection) · [Pack Sets](MANUAL.md#pack-sets) ·
[Filtering by name and documentation](MANUAL.md#filtering-a-set-by-name-and-by-documentation) ·
[Filter templates](MANUAL.md#filter-templates-f) ·
[What the generator produces for actors and states](MANUAL.md#what-the-generator-produces-for-actors-and-states) ·
[What makes a host one to update](MANUAL.md#what-makes-a-host-one-to-update) · [Loss versus intent](MANUAL.md#loss-versus-intent)

</details>

### R13. Every byte costs airtime: telemetry in a handful of bytes

*Where: trackers and vehicles on cellular or satellite links · low-power radio · mobile apps on metered data · any stream of samples
that never stops.*

**Problem.** Thousands of devices send a sample each second, and each byte costs airtime, battery and money. A text format repeats
the field names and writes numbers as digits. Hand-packed layouts stop matching between the firmware and the backend, and
nobody remembers the offset or the scale of a raw value.

**Built by hand.**

- bit packing for each message and each language,
- "value × 10 in a short" conventions in a wiki,
- special tricks for timestamps.

**AdHoc.** Declare what you know about each value: its range, where its values cluster and how recent it is. The generator then selects
the wire form. Your code continues to use the physical value (the exTernal layer), and the codes stay inside the generated code and on
the wire.

```csharp
class SecondsADay : TimeSpanDef                       // a recent moment: 3 bytes, 6 ms steps
{
    public TimeSpan interval  => TimeSpan.FromDays(1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
enum Gear { P, R, N, D }                              // 4 values: a 2-bit code
class UnitAttribute : Attribute { public UnitAttribute(string symbol) { } }   // your own metadata

class Sample
{
    SecondsADay                          taken;       // 3 bytes instead of 6 for a DateTime
    [Unit("degC"), MinMax(-40, 125)] short coolant;   // 166 values: 1 byte, sent as value + 40
    [MinMax(0, 100)]                 byte  fuel_pct;  // 101 values: a 7-bit field
    Gear                                   gear;      // 2 bits
    bool                                   ignition;  // 1 bit
    [X(1_000)]                       int   accel;     // ZigZag around 0: within ±127, a length bit + 1 byte
    [V(30_000, 0)]                   int   lease;     // usually near 30 000: sent as 30 000 - value
    ushort?                                dtc;       // absent: one null bit, nothing else
}
```

<details>
<summary>How it runs, why it works, limits</summary>

![You declare what you know, and the generator selects the bits. The eight fields of a telemetry Sample are in three columns: the declaration, what it says about the values, and the cost on the wire. A TimeSpanDef window of about the last 28 hours costs 3 bytes. A MinMax(-40, 125) temperature costs 1 byte and goes as value + 40. A MinMax(0, 100) percentage costs 7 bits. An enum with four values costs 2 bits. A bool costs 1 bit. These bit fields are packed together and rounded up to whole bytes. An X(1_000) varint has values that are usually small, positive or negative. Within ±127, it costs a length bit and one byte. A V(30_000, 0) varint has values that are usually near its ceiling. Near 30 000, it costs a length bit and one byte, and far from 30 000 it costs two bytes. The length bits go into the bytes of the bit fields. An absent nullable ushort costs one null bit. A ribbon below shows three layers. They are the exTernal values that your code sees, the inTernal codes in the generated object, and the ioT bits and bytes on the wire. One callout says that the custom Unit attribute and the range become constants in all languages and never go on the wire. Another callout says that the worked Reading pack of MANUAL is 14 bytes after its pack id.](docs/img/readme-airtime-bits.svg)


**At runtime.**

- **Ranges.** `[MinMax]` stores `value - min`, so only the span sets the width. A span below 128 is a bit field that shares bytes with
  the other bit fields of the pack. A span up to 255 takes one byte. A larger span takes exactly the bytes that it needs, so 3, 5, 6
  or 7 bytes are possible too.
- **Distributions.** `[A]`, `[V]` and `[X]` tell where the values cluster: near a floor, a ceiling or a center. The generator subtracts
  that point, so a small number goes on the wire. An AdHoc varint carries no sign: a small negative change never costs 10 bytes.
- **Time and small packs.** `DateTime` is 6 bytes. `TimeSpanDef` pays only for a window of recent moments, and `DateTimeDef` only for a
  declared range. A pack with fields that fit in 64 bits is a Value Pack: one integer, no object (TypeScript: up to 53 bits).
- **No names, no tags.** A pack is its id and its fields by position. The worked `Reading` pack from MANUAL is 14 bytes after its pack
  id. It has a sensor id, a temperature with a range, an alarm bit, a pressure varint, an optional sequence, a label and two samples.
- **Units as constants.** `[Unit("degC")]` becomes a constant of the field in all languages and never goes on the wire. With this
  constant and the generated `MIN` / `MAX`, a TypeScript dashboard sets the size of its gauge with no copied number.

**Why it works.** The generator makes one bit layout for all hosts and languages, so the firmware and the dashboard always agree on
offsets and scales. You write your knowledge of the domain one time, and it becomes the encoding. AdHocAgent checks
these declarations and refuses:

- a range with only one value,
- two range attributes on one field,
- a varint with a span that fits in one byte.

**Limits.** A declared range is a hard limit: you cannot send a value outside it. The order of the fields is part of the wire format.
`TimeSpanDef` is only for recent moments. If the `[MinMax]` of a `double` fits in a `float`, the field becomes a `float`.

→ MANUAL: [How values become bytes](MANUAL.md#how-values-become-bytes) ·
[Narrowing with MinMax](MANUAL.md#narrowing-a-primitive-field-with-minmax) ·
[The varint attributes](MANUAL.md#the-varint-attributes-a-v-and-x) ·
[TimeSpanDef](MANUAL.md#timespandef-a-recent-moment) · [Value Packs](MANUAL.md#value-packs) ·
[The layout of a pack on the wire](MANUAL.md#the-layout-of-a-pack-on-the-wire) ·
[Range constants](MANUAL.md#range-constants-in-the-generated-code) · [Custom attributes](MANUAL.md#custom-attributes)

</details>

### R14. Protocol-enforced workflows: no command out of order

*Where: a robot arm, an AGV or a crane that moves only when armed · operator consoles for device control, payment back offices and
deployments · any place where a dangerous command must follow a sequence.*

**Problem.** Motion is allowed only after an explicit arming step. The robot must refuse a jog that arrives while it is disarmed, and
it must stop when the console sends nothing (a dead-man's handle). A second motion session must never open on the link.

**Built by hand.**

- a state machine on each side, which code reviews keep the same,
- guards in each handler,
- heartbeat timers,
- lock tables.

**AdHoc.** The conversation is a state machine in the description. Attributes on the states set the timing:

```csharp
interface Control : Connects<Console, Robot>
{
    interface Motion : Actor
    {
        int Actor.MaxActiveInstances => 1;                  // one motion session per link

        [L____________<Arming, Console.Arm>]                 // only an Arm leaves Safe
        struct Safe { }

        [Deadline(3)]                                        // the robot answers within 3 s
        [____________R<Armed, Robot.ArmedAck>]
        [____________R<End, Robot.Refused>]
        struct Arming { }

        [Idle(1)]                                            // dead-man lease: held by the Robot
        [l____________<(Console.Jog, Console.Heartbeat)>]
        [____________r<Robot.Pose>]
        [L____________<End, Console.Disarm>]
        struct Armed { }
    }

    (L____________, Robot.Status) status(Console.StatusQuery q);   // a one-shot read next to the workflow
}
```

<details>
<summary>How it runs, why it works, limits</summary>

![The Motion state machine of Control between Console and Robot. The Console leads Safe, which goes to Arming on Console.Arm. The Robot leads Arming, which Deadline(3) limits. Arming goes to Armed on Robot.ArmedAck or ends on Robot.Refused. The Console leads Armed. Armed stays on Jog and Heartbeat from the Console and on Pose from the Robot, and it ends on Console.Disarm. The Robot holds the Idle(1) lease of Armed. Lower left: the generated transmitters of the Console, with one send method for each pack that the state allows. Safe has Arm, Arming has none, and Armed has Jog, Heartbeat and Disarm. A dashed card shows that Safe has no method for Jog. Lower middle: if a Jog is sent in Safe, it is refused before it leaves, as DISCARDED_BYSTATE. A second Motion that the peer opens aborts the connection. A second local Acquire returns null. The epoch drops a late pack from a previous state. Lower right: the timeline of the Robot in Armed. Jog and Heartbeat ticks come, then one second of silence. Then OnDeadline fires, and your code makes a safe stop, while the connection stays open. Only received packs count.](docs/img/readme-guarded-workflow.svg)


**At runtime.**

- **Both hosts run the same machine.** Each state has a generated transmitter with a send method only for the packs that this host can
  send in that state. On the console, the transmitter of `Safe` has a send for `Arm` and none for `Jog`.
- **Each state guards its packs.** If your code sends a `Jog` anyway, the generated code refuses it before it leaves
  (`DISCARDED_BYSTATE`). An unexpected id that arrives goes to the error handler of the receiver. Only the side that leads a state can
  move it to the next state. A 4-bit epoch drops a late pack.
- **Timers for each instance.** `[Deadline(3)]` limits the time that one instance stays in `Arming`. The robot holds the `[Idle(1)]`
  lease, because the robot does not lead `Armed`. If no `Jog` or `Heartbeat` comes for one second, `OnDeadline` fires, and your code
  stops the axes there, while the connection stays open.
- **One number limits each link to one session.** With `MaxActiveInstances => 1`, a second local `Acquire` returns `null`. If a peer
  opens one instance more, the host treats the peer as hostile and aborts the connection. The limit is for each connection. For a rule
  across many consoles, write your code in the `Check limit` injection point.

**Why it works.** The workflow is a reviewed artifact in the description, and both sides enforce it. Both replicas change state on the
same pack, with no sync message. A timer costs one field for each instance (two with `[Idle]`) and no timer object. A change of the
flow is a change of the protocol, and the `.cs~` impact report names exactly the hosts that the change affects.

**Limits.**

- Timers are in seconds. The side that does not lead the state holds the `[Idle]` lease, so decide which side leads.
- Actors on one connection are independent. For a rule such as "only after login", make a chain in the actor of the connection itself.
  You can also write your rule in the `Check limit` injection point.
- A protocol layer adds to a certified hardware safety chain, but it does not replace one.

→ MANUAL: [States](MANUAL.md#states-the-phases-of-a-conversation) ·
[The side that leads a state](MANUAL.md#the-side-that-leads-a-state) ·
[What the generator produces for actors and states](MANUAL.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline and Idle](MANUAL.md#per-instance-timers-deadline-and-idle) ·
[Opening an instance and its limit](MANUAL.md#opening-an-actor-instance-and-its-limit) ·
[Your code lives in the actor](MANUAL.md#your-code-lives-in-the-actor) ·
[A real state machine](MANUAL.md#a-real-state-machine-adhocs-communication-connection)

</details>

### R15. Ingest straight into your own data structures

*Where: storage engines, metrics stores and brokers with their own rows, columns and logs · test benches that fill ring buffers ·
gateways with little RAM that move camera clips and crash dumps for hundreds of connections.*

**Problem.** The network layer parses each message into an object, and then your code copies the object into the structures that it
really uses. As a result, each message is copied two times, and you must keep two models the same. Large payloads are built whole in
memory, and a small box does not have enough RAM.

**Built by hand.**

- message classes and mappers,
- chunking schemes ("part 17 of 312"),
- a "max message size" that you tune for each deployment.

**AdHoc.** Mark the host as abstract: put `-` after its language marker (`--` also removes the equality and hash methods). Then each
pack becomes an interface over your own objects:

```csharp
/// <see cref='InJAVA'/>--                       // abstract: your code holds the data
struct Engine : Host { }

class Block
{
    ulong                        sequence;
    [D(4096)] short[]            samples;        // exactly 4096 samples: no length on the wire
    [D(64), MinMax(0, 7)] byte[] channel_state;  // 8 values: 3 bits per item, bit-packed
}

class Capture                                    // open-ended: the length is not known when it starts
{
    ulong                    sequence;
    [S(500_000_000)] Stream  raw;                // capped on both sides
}
```

<details>
<summary>How it runs, why it works, limits</summary>

![Two rows. Top, dim: the pattern to avoid. A socket buffer goes through a parser into a message object on the heap (copy 1). Then it goes through a mapper into your structures (copy 2). Next to this path is a memory bar with the size of the whole message. Below: an abstract host. A Block moves through a 1 KB receive buffer. One fill holds the sequence and window 1 of the samples, and a dashed next fill brings window 2. The generated parser calls your setters, so the data goes directly into your ring buffer and your columns. A crossed-out generated Block object shows that this object is never created. Right: Capture.raw, a Stream, shown as chunks with a length prefix that end with a zero length. It flows into your file sink. Its length is not known at the start, and both sides check its size cap. Bottom strip: each connection has a 1 KB send buffer, a 1 KB receive buffer and a small parser state, for packs of any size. A full sink stops the socket reads. As a result, the data that is not read waits in the network. 64 states of 3 bits take 24 bytes, not 64.](docs/img/readme-ingest-direct.svg)


**At runtime.**

- **Field by field into your objects.** The parser calls your setters while it decodes the receive buffer, and the serializer calls your
  getters while it fills the send buffer. There is no generated object and no copy. The generated `_Allocator` has a factory for each
  received pack. This factory selects your object.
- **Arrays come as windows** of the receive buffer. One-byte elements come as the buffer itself, `samples` in whole elements, and the
  3-bit states in whole groups of eight. Your code copies each window directly into your ring buffer, column or file.
- **Open-ended data is a Stream.** `Capture.raw` starts before its length is known. The runtime reads your source into the free part of
  the send buffer and writes the data that arrives into your sink.
- **Memory is two buffers for each connection** and a small parser state, for packs of any size. The C# default buffer is
  1024 bytes, and 1-8 KB is usual. A full sink stops the socket reads: the data that is not read waits in the network, not in memory.

**Why it works.** You have one model, and nothing is converted two times. The same pack can be abstract on the engine and concrete on a
new client, with the same bytes on the wire. To size the memory, you calculate "connections × two buffers". No buffer has the size of
the largest message, and you write no chunking code. A pack in a file or a database column also has the same bytes as on the wire.

**Limits.** Handlers and stream sources run on the loops of the connection, so a source must answer `Read` quickly. Move heavy work to
another thread. Assign the factory of each abstract received pack before the first pack of that type arrives, because the default
factory throws an exception.

→ MANUAL: [Abstract: your code holds the data](MANUAL.md#abstract---your-code-holds-the-data) ·
[Choosing + or -](MANUAL.md#choosing--or---generated-objects-or-your-own-structures) ·
[One buffer per direction](MANUAL.md#the-runtime-model-one-buffer-per-direction) ·
[Memory on the serialization path](MANUAL.md#memory-on-the-serialization-path) ·
[Arrays](MANUAL.md#arrays-constant-fixed-and-dynamic-length) ·
[Sources, sinks and the end of a stream](MANUAL.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[The size cap of a conduit](MANUAL.md#the-size-cap-of-a-conduit---sn)

</details>

### R16. An internal cluster protocol and a server mesh on the same port

*Where: brokers that replicate to brokers · cluster nodes that exchange gossip · chat and game servers that use several nodes.*

**Problem.** Nodes of one program must communicate with each other. The peer protocol is written two times, for the node that dials
and for the node that accepts, and it runs on a second port. Both ends of one socket open conversations, and the ids of these
conversations collide.

**Built by hand.**

- artificial "primary/replica" roles,
- a second listener with its own firewall rule and certificate.

**AdHoc.** Connect two hosts of one type, and put clients and peers behind one port:

```csharp
/// <see cref='InJAVA'/>
struct Node : Host
{
    public class Append { long offset; [D(+4096)] string record; }
    public class Ack    { long offset; }
}

[ReceiveTimeout(30)]                                       // a peer gone is noticed in 30 s; an idle link stays alive
interface InterNode : Connects<Node, Node>                // two different Node processes, not a node with itself
{
    [l____________<Node.Append>]                           // the node that dialed replicates
    [____________r<Node.Ack>]                              // the node that accepted acknowledges
    struct Replicating { }
}

interface ClientNode : Connects<Client, Node> { /* the client protocol */ }
interface NodePort   : Multiplex<(ClientNode, InterNode)> { }   // byte of Client -> ClientNode, byte of Node -> InterNode
```

<details>
<summary>How it runs, why it works, limits</summary>

![Three processes A, B and C in a triangle. Each process is the same generated module of host Node. InterNode sockets connect each pair of processes. At each socket, the dialing end has the mark L, dialed, and the accepting end has the mark R, accepted. A dialed B, and C dialed A and B. As a result, A is Left on one socket and Right on another. On the A-B socket, Append flows from A to B, and Ack flows back. The id space of the actor instances is split into a half for A and a half for B. This occurs one time, when the socket connects, and adds nothing to each pack. On the outer side of A, its one port, NodePort, reads the first byte. A TypeScript Client comes with the byte of Client and goes to ClientNode. Another Node comes with the byte of Node and goes to InterNode. At C, a RoomEvent from a client fans out to the local room group of C. Your code forwards it through InterNode to A and B, which have their own room groups.](docs/img/readme-cluster-mesh.svg)


**At runtime.**

- **One module for both ends.** The generator makes the code of one host, and this code sends and receives all packs of `InterNode`.
  The node that dialed is the left side, and the node that accepted is the right side. As a result, states, RPC roles and header
  directions keep their meaning.
- **No id collisions.** Conversations that both ends of one socket open never collide, and this adds nothing to each pack.
- **One port.** A socket on the port starts with one byte, the mux id of the dialing host. The byte of `Client` selects `ClientNode`,
  and the byte of `Node` selects `InterNode`. You pay this one time for each socket, never for each pack.
- **Liveness and parallel work.** The link needs no heartbeat from your code: on an idle link, the generated `Pulse_` makes sure that
  the peer still receives something. As a result, the `[ReceiveTimeout]` on the connection runs out only when the peer is gone. A
  swarm actor (`MaxActiveInstances => N`) carries up to N transfers at the same time on each peer link, each with its own `[Deadline]`.

**Why it works.** You write the peer protocol one time, and the generator makes it one time. The roles come from the side that dialed.
Clients and peers share one listener and one certificate, and each has its own typed connection. A chat node fans out a room event to
its local members ([R18](#r18-chat-and-collaboration-rooms-presence-turn-taking)), then forwards the event to the other nodes through
`InterNode`.

**Limits.** Do not make a second host type that only acts as the caller: two generated modules for one program use the same class
names. Groups are in one process, so your code must forward between nodes. If nodes can reach each other only through a relay, use a
virtual connection of the same shape: `VirtuallyConnects<Node, Node, Relay>`.

→ MANUAL: [Connecting two hosts of one type](MANUAL.md#connecting-two-hosts-of-one-type) ·
[The first byte of a multiplexed socket](MANUAL.md#the-first-byte-of-a-multiplexed-socket) ·
[Connection timeouts](MANUAL.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[Concurrency modes](MANUAL.md#concurrency-modes) · [Grouped actors](MANUAL.md#actors-of-many-connections-grouped)

</details>

### R17. A metadata-routed, payload-blind middle tier: audit and tracing

*Where: audit trails and evidence stores · tracing · routing and archiving for each tenant · any tier that files a message by its
metadata and must keep it exactly as it was sent.*

**Problem.** Each message must go to the audit log with its trace id and tenant. The audit service parses each message to find the
tenant and serializes it again for storage. As a result, the stored bytes are not the same as the bytes that were sent.

**Built by hand.**

- a text envelope that the auditor parses for each message,
- trace context copied into each message type,
- an auditor that you build again after each schema change.

**AdHoc.** Three capabilities work together:

- a pack header for the metadata,
- a trim that lets the auditor keep the payload as raw bytes,
- a compact `DateTimeDef`.

Each part is a pattern from MANUAL, and this recipe joins them.

```csharp
class Seconds50Years : DateTimeDef                         // any second of 2000-2050 in 4 bytes
{
    public DateTime min       => new(2000, 1, 1);
    public DateTime max       => new(2050, 1, 1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
interface FromService : IfSendingFrom<Service, ServiceToAuditor> { }
interface FromAuditor : IfSendingFrom<Auditor, AuditorToInvestigator> { }

public class AuditRecord { Seconds50Years at; [ToStream<FromService>]   public Payment payment; }   // the auditor keeps bytes
public class Evidence    {                    [FromStream<FromAuditor>] public Payment payment; }   // replayed, typed again

interface ServiceToAuditor : Connects<Service, Auditor>
{
    class AuditMeta : HeaderFor<AuditRecord>                // metadata, read before the payload
    {
        public ulong        trace_id;
        public uint         tenant;
        [MinMax(0, 7)] byte severity;                       // 3 bits
    }

    [l____________<AuditRecord>]
    struct Start { }
}
```

<details>
<summary>How it runs, why it works, limits</summary>

![One AuditRecord on the wire, shown as a strip. First is the pack id. Then comes the AuditMeta header, bit-packed as trace_id 64 bits, tenant 32 bits and severity 3 bits: 99 bits in 13 bytes. Then come the 4-byte timestamp and a byte of null bits. Last is the payment, as hatched opaque bytes in chunks with a length prefix that end with a zero length. A dashed line after the header shows where OnReceiving runs, before the payload is parsed. Below are three hosts. The Service holds a typed Payment card and sends AuditRecord. The Auditor has no Payment type and no parser. It lets your code select a shelf by tenant and puts the unchanged hatched bytes on it. The same bytes go as Evidence, FromStream, to the Investigator. Its generated parser changes them back into a typed Payment card. A bracket joins the two cards: the same bytes, the same Payment, evidence that is the same byte for byte.](docs/img/readme-audit-headers.svg)


**At runtime.**

- **Metadata outside the pack.** Header fields are on the connection, and `send` takes their values before the connection argument. As
  a result, the packs carry no trace fields, and one pack object can go out with different metadata.
- **Read first.** The wire carries the pack id, then the header bits (64 + 32 + 3 = 99 bits, rounded up to 13 bytes), then the payload.
  The `OnReceiving` hook of the auditor runs before the payload is parsed, and your code reads the tenant and the trace id there.
- **Kept as bytes.** When the payment is next on the wire, your code returns a sink: the file or row of that tenant. The runtime writes
  the bytes into the sink while they arrive, and the chunk framing marks the end with no parsing.
- **Replayed as bytes.** For `Evidence`, the auditor supplies the stored bytes, and the investigator makes a typed `Payment` from them.
  This `Payment` is exactly what the service sent.

**Why it works.** Each audited pack carries the trace and the tenant, and the pack types do not change. Header bits cost exactly their
width. The audit tier does not know the schema and keeps the bytes as they are: no new encoding can change the evidence. The generated
code of the auditor holds no `Payment` type. When `Payment` gets new fields, you do not change the auditor or build it again. The
bytes that are already stored keep their old layout.

**Limits.**

- A header field is one primitive value of fixed size. It cannot be nullable, but it can have `[MinMax]`. The name of a header field
  must be unique across all headers.
- Received header objects are views over the receive buffer. Copy the values that you need.
- The auditor must receive `AuditRecord.payment` raw on each leg that brings it (one wire form for each host and direction).
- Stored bytes decode only with the layout that was used to write them. Do not change `Payment` while its archive must stay readable.

→ MANUAL: [Pack headers](MANUAL.md#pack-headers-headerfor) ·
[What the generator produces for headers](MANUAL.md#what-the-generator-produces-for-headers) ·
[Headers on the wire](MANUAL.md#headers-on-the-wire) · [Rules for header fields](MANUAL.md#rules-for-header-fields-and-names) ·
[The three trims](MANUAL.md#the-three-trims-and-who-holds-what) · [Store and replay](MANUAL.md#store-and-replay-with-trims) ·
[One wire form per host and direction](MANUAL.md#one-wire-form-per-host-and-direction) ·
[DateTimeDef](MANUAL.md#datetimedef-a-moment-within-a-declared-range) · [Trim pitfalls](MANUAL.md#trim-pitfalls)

</details>

### R18. Chat and collaboration: rooms, presence, turn-taking

*Where: chat rooms and support desks · collaborative editors with a review step · multiplayer lobbies · any app where people join
shared spaces and take turns.*

**Problem.** The app needs rooms, presence, typing indicators and edits from both sides. It also needs a review step where nobody can
edit. After a disconnect, users stay online as ghosts, and at a reconnect, messages are lost or duplicated.

**Built by hand.**

- membership sets with cleanup at a disconnect,
- presence sweepers,
- acknowledgements and de-duplication,
- "is it under review?" checks in each handler.

**AdHoc.** Rooms are a grouped actor with a lease, turn-taking is a state machine, and messages go on a guaranteed leg:

```csharp
[Resumable(10 * 60)]                                       // a dropped member is parked for 10 minutes, not removed
interface Talk : Connects<Member, Hub>
{
    // the login (states of the connection itself, whose handler calls identify or reclaim) is left out
    [Idle(60)]                                             // presence: a member silent for 60 s is let go
    [Grouped]                                              // the hub gathers members of all connections into rooms
    interface Room : Actor
    {
        int Actor.MaxActiveInstances => 8;                 // up to 8 rooms open per member

        [L____________<Inside, Member.Join>]
        struct Start { }

        [l____________<(Member.Say, Member.Typing, Member.Here)>]   // the member's packs renew the lease
        [____________r<(Hub.Said, Hub.Presence)>]                   // the hub's pushes do not
        [L____________<End, Member.Leave>]
        struct Inside { }
    }

    interface Edit : Actor                                 // turn-taking
    {
        int Actor.MaxActiveInstances => 5;

        [_____lr_____<(TextInsert, TextDelete, CursorMove)>]   // both sides edit
        [L____________<Reviewing, Member.FinalizeDoc>]         // only the member finalizes
        struct Editing { }

        [____________R<Editing, (Hub.Approved, Hub.NeedsChanges)>]   // only the hub decides
        struct Reviewing { }
    }

    interface FromMember : Resumable<Member, Member.Say> { }       // messages arrive once, in order; Typing is not journalled
}
```

<details>
<summary>How it runs, why it works, limits</summary>

![Left, the Hub. Connection.Groups lists the rooms #general and #design. Each room is a chain of member instances, linked by prev and next, with the group's own lock at its head. One Said at the head of #general fans out into one queued copy for each member. A send only puts the pack in a queue, so a slow member does not set the speed of the others. The instances of member M3 leave the two rooms and go to a note. The note says that an instance leaves its room by itself when it ends. It ends through Leave in its state machine, or through Idle(60) after 60 s with no Say, Typing or Here. It also ends when its session ends, after the parked wait that follows a lost socket. The note also says: Release, no ghosts, no sweeper. Right: the Edit state machine. The member leads Editing. Editing stays on TextInsert, TextDelete and CursorMove from both sides and goes to Reviewing on FinalizeDoc. The hub leads Reviewing, which goes back on Approved or NeedsChanges. A crossed-out TextInsert in Reviewing is refused before it leaves, with DISCARDED_BYSTATE. Bottom strip: Say is a guaranteed leg, delivered one time and in order across a lost socket. Typing does not go into the journal. With Resumable(10 * 60), if the socket of an identified member drops, the member is parked and keeps its rooms.](docs/img/readme-chat-rooms.svg)


**At runtime.**

- **Rooms across connections.** The `Join` handler puts the instance into the group of its room (O(1), no allocation).
  `Connection.Groups` lists the rooms. A walk over a room puts one `Said` in the queue of each member. A send only puts the pack in a
  queue, so a slow member does not set the speed of the others.
- **Presence is a lease.** The hub holds the `[Idle(60)]` lease, because the member leads `Inside`. Only the member's packs renew the
  lease, so the hub's pushes never keep alive a member that disappeared.
- **No ghosts.** An instance leaves its group by itself when it ends: after `Leave`, after `[Idle]`, or when its connection closes. If the
  socket of an identified member drops, the member is parked and keeps its rooms. If the member does not come back within 10 minutes,
  its session ends, and its instances leave all rooms.
- **Turns are enforced.** In `Reviewing`, the generated code refuses a `TextInsert` before it leaves (`DISCARDED_BYSTATE`). After the
  login identifies the member, each `Say` arrives one time and in order, even across lost sockets. Typing indicators do not go into the
  journal.

**Why it works.** Membership and presence are facts of the life cycle that the runtime already knows. As a result, you need no
membership table next to the actors, no sweeper and no cleanup at a disconnect. The review rules are in the description, and both
sides enforce them. You select the reliability for each pack.

**Limits.** Groups are in one process, so a chat that uses several nodes must forward between them
([R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port)). A transition always belongs to one side: `_____lr_____`
gives both sides only stay packs. `SwapHosts` copies only a connection's own states, not its named actors. If a bot plays the part
of the member, the bot declares `Room` and `Edit` in its own connection.

→ MANUAL: [Worked state machine examples](MANUAL.md#worked-state-machine-examples) ·
[Grouped actors](MANUAL.md#actors-of-many-connections-grouped) ·
[Deadline and Idle](MANUAL.md#per-instance-timers-deadline-and-idle) ·
[How an actor instance ends](MANUAL.md#how-an-actor-instance-ends) ·
[Keeping a session across a lost connection](MANUAL.md#keeping-a-session-across-a-lost-connection) ·
[Declaring a guaranteed leg](MANUAL.md#declaring-a-guaranteed-leg) ·
[Composing connections and SwapHosts](MANUAL.md#composing-connections-and-swaphosts)

</details>

### R19. Live video and audio that stop for an urgent command

*Where: drones and robots that stream video to an operator · intercoms and field cameras · any endless media feed that shares one link
with commands and alerts.*

**Problem.** A drone streams video to its operator through one link. The same link must carry the drone's alerts (battery low, an
obstacle) at the moment they occur and the operator's commands (land, return home) immediately. But an endless stream blocks all data
behind it, so teams open a second channel for control and keep the two channels synchronized.

**Built by hand.**

- a framing layer that cuts the video into chunks,
- a priority scheme that puts control messages between the chunks,
- reassembly on the other side,
- or a separate control socket with its own reconnect logic.

**AdHoc.** The feed is a sequence of `Stream` segments. A segment ends when your source tells it to end:

```csharp
/// <see cref="InCS"/>
struct Drone : Host
{
    [S(64_000_000)] public class VideoSegment : Stream { }  // one segment of the endless feed, at most 64 MB

    public class Alert                                       // urgent: goes out between two segments
    {
        byte code;
        [MinMax(0, 100)] byte battery;
    }
}

/// <see cref="InTS"/>
struct Operator : Host
{
    public class Command { [MinMax(-100, 100)] sbyte pitch; [MinMax(-100, 100)] sbyte roll; }
    public class Land { }                                    // urgent command
}

interface Link : Connects<Operator, Drone>
{
    [l____________<(Operator.Command, Operator.Land)>]
    [____________r<(Drone.VideoSegment, Drone.Alert)>]
    struct Flying { }
}
```

<details>
<summary>How it runs, why it works, limits</summary>

![A timeline of one connection, with time from left to right, between a Drone (C#) on the left and an Operator (TypeScript) on the right. Upper lane, from the Drone to the Operator, one pack at a time: VideoSegment packs, shown as runs of chunk cells. A zero terminator closes each run. During the second segment, send(Alert) puts the Alert in the queue. The next Read returns 0, so the segment ends early with an orange terminator. About one socket buffer later, the orange Alert goes out. Then a new VideoSegment continues the feed. Lower lane, from the Operator to the Drone, on its own loop: Command packs and an urgent orange Land go across while a segment still goes in the other direction. Notes: a segment is a named Stream pack with [S(64_000_000)]. It is chunked, its length is not known at the start, and it can end at any byte. The feed has no end: segment follows segment. The cuts are where the decoder can continue (a frame or a group of frames). Memory stays at two socket buffers for each connection, for a flight of any length.](docs/img/readme-media-pause.svg)


**At runtime.**

- **An endless feed in segments of limited size.** `VideoSegment` is a named `Stream` pack. It is chunked, its length is not known at
  the start, and a segment is at most 64 MB. Segment follows segment for the whole flight. Each segment moves through the same socket
  buffer, and no segment is ever held whole in memory.
- **Stop at any byte.** A `Stream` ends when its source tells it to end. The next `Read` returns 0, the runtime writes the two-byte
  terminator, and the receiver keeps all bytes of the segment. The transmitter writes one pack at a time, so the pack in the queue
  behind the segment (the `Alert`) goes out next. It goes out within about one socket buffer of bytes, and then the next `VideoSegment`
  continues the feed.
- **Commands never wait for video.** The receive direction and the transmit direction run on separate loops. `Land` goes from the
  operator to the drone, in the other direction, so it never waits in a queue behind a segment.
- **The receiver gets complete items.** Each segment flows into your own sink (a decoder, a recorder) and closes with a normal end of
  stream. Each `Alert` arrives as a typed pack between two segments, in the order in which the drone sent it.

**Why it works.** Video, alerts and commands share one connection, one session and one state machine. You need no second socket, no
priority layer and no reassembly code. For a flight of any length, the connection holds two socket buffers.

**Limits.**

- A segment does not pause and then continue as the same pack: it ends, and the feed continues in the next segment. For this reason,
  cut segments where your decoder can start again: at a frame or a group of frames.
- A source must not wait for the encoder, because a `Read` that waits stops the whole sending direction. When no data is ready, end
  the segment.
- Guarantee the alerts and the commands, not the video. The sender copies each guaranteed pack into its journal.

→ MANUAL: [Pausing an endless stream for urgent packs](MANUAL.md#pausing-an-endless-stream-for-urgent-packs) ·
[Stream framing](MANUAL.md#stream-framing---chunked-and-interruptible) ·
[A conduit at runtime](MANUAL.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[Named conduit packs](MANUAL.md#named-conduit-packs) ·
[Threads: the receive loop and the transmit loop](MANUAL.md#threads-the-receive-loop-and-the-transmit-loop)

</details>

### R20. One pack, many recipients, no copies

*Where: an event for each subscriber · a setting for each device of a model · a game tick for each player · any message that your host
makes one time and sends to many peers.*

**Problem.** The same message goes to hundreds of peers. You can serialize it one time into a byte array and copy that array into each
socket, but this costs memory for each recipient. You can serialize it by hand for each recipient, but this duplicates work and code.

**Built by hand.**

- a buffer that is encoded in advance and has a reference count,
- or a copy for each peer.

**AdHoc.** Make one pack object and send it on each connection:

```java
Tick tick = new Tick();                                    // one object, filled once
for( Watch w = WATCHERS.head; w != null; w = w.next )      // a [Grouped] actor gathers the subscribers of all connections
    Watch.State.Live.ONE.transmitter.send( tick, w.connection, w );
```

<details>
<summary>How it runs, why it works, limits</summary>

![Your code fills one Tick object one time and sends it on each subscriber connection. Each of four connections holds only a reference to that one object, in a slot of its send queue. Dashed yellow lines go back to the object. The transmitter of each connection writes the object into its own send buffer with its own cursor. Each cursor is at a different point. The bytes go on to Viewer 1 to Viewer 4. The object is never copied. Notes: send puts a reference in a queue and does not serialize anything yet. Do not change the object until each connection gets to OnSerialized. A Value Pack is a number, so each queue slot gets its own copy.](docs/img/readme-fanout-one-object.svg)


**At runtime.**

- **Queued by reference.** `send` puts a reference to the pack into the queue of each connection and returns. At that moment, nothing
  is serialized or copied.
- **Read N times, never copied.** When a socket has space, its transmitter writes the pack directly from the object into its own send
  buffer, with its own cursor. One object serves any number of connections.
- **Slow peers do not slow the others.** Each connection empties its own queue at its own speed. A walk over the subscribers only puts
  packs in queues.

**Why it works.** The memory for each recipient is one queue slot, not a copy of the message. The code is a loop of `send`.

**Limits.**

- The object is shared until the last connection writes it. Do not change or use the object again before each connection reaches the
  `OnSerialized` event of the pack. Make a new object for each event.
- A pack with getters that read a database cursor can be read only one time and cannot be shared. The same is true for a pack with a
  `Stream` field.
- A Value Pack is a number: each queue gets its own copy of it, and this costs nothing.

→ MANUAL: [Fan-out of a typed pack](MANUAL.md#fan-out-of-a-typed-pack-one-object-many-queues) ·
[Sending: the transport pulls the bytes](MANUAL.md#sending-the-transport-pulls-the-bytes) ·
[Actors of many connections: Grouped](MANUAL.md#actors-of-many-connections-grouped)

</details>

### R21. Receive, store and broadcast in one pass

*Where: a monitoring backend that records events and shows them live · a market-data hub · a chat server that stores and delivers
messages · any relay host that keeps what it receives and sends it on.*

**Problem.** A host receives events from sources, writes each event into its database and pushes it to live subscribers. A simple
implementation decodes the event into an object and copies the values into the database command. Then it encodes the object again,
one time for each subscriber.

**Built by hand.**

- a decoder,
- a mapping layer to the database,
- an encoder,
- a fan-out queue with its own memory management.

**AdHoc.** The runtime captures the bytes of an incoming pack while it decodes the pack, and all subscribers get this one capture.
In this example, a market-data hub stores the trades of an exchange and sends them on to traders (C#):

```csharp
_Allocator.DEFAULT.new_Exchange_Trade = receiver =>
{
    Feed.ONE.PrepareBroadcastIfAnySubscriber(receiver, Trade.__id_);   // capture only while someone is subscribed
    return pool.Acquire();                                             // an abstract pack: its setters fill the DB command
};

// when the pack has arrived
try     { insert.ExecuteNonQuery(); }                     // the values are already in the command's parameters
catch( Exception e ) { Console.WriteLine(e.Message); }
finally { Feed.ONE.Broadcast(conn.receiver); }            // one capture, queued on every subscriber
```

<details>
<summary>How it runs, why it works, limits</summary>

![A Source sends packs on a guaranteed leg into the Hub host. The decoder makes one pass over the receive buffer. It calls your setters, which put the values directly into the parameters of the database command. The insert runs in OnReceived. The decoder also captures the bytes that it reads, one time, into a BytesCopy.InMemory from a pool. This capture holds the pack body and has three references. After the insert, Broadcast(receiver) puts the one capture in the queue of each subscriber. The transmitter of each subscriber copies it with its own cursor to Subscriber 1, 2 and 3. The queue of Subscriber 4 is full, so Subscriber 4 misses this event but stays subscribed, and nobody waits. If there is no subscriber, there is no capture. The pack is never encoded again. A timeline below shows the steps: the pack arrives, decode and capture, OnReceived insert, Broadcast, each subscriber sends. The last subscriber gives the capture back to the pool. Store, then forward.](docs/img/readme-store-broadcast.svg)


**At runtime.**

- **One pass over the bytes.** The pack is [without implementation](#packs-without-implementation-straight-into-your-own-structures).
  The decoder calls setters that write directly into the parameters of the database command. It also copies each part of the receive
  buffer that it reads into the capture. There is no object, no mapping layer and no second decode.
- **Never encoded again.** `Broadcast` gives the captured bytes to the queue of each subscriber. Each transmitter copies them into its
  own send buffer, with its own cursor.
- **Nothing spent when nobody listens.** If there is no subscriber, the runtime makes no capture.
- **A slow subscriber misses an event, and nobody waits.** A broadcast never blocks. If the queue of a subscriber is full, the
  subscriber does not get that event, but it stays subscribed. The source and the other subscribers continue. Make the leg *into* the
  host a guaranteed leg, so that the store never misses anything.

**Why it works.** The host decodes one time into the store and never encodes again. The cost for each subscriber is one copy of bytes
into a socket buffer.

**Limits.**

- Subscribers get a pack only after it arrives fully and the host stores it: store, then forward.
- The capture holds the whole body of the pack in one array from a pool, until the slowest subscriber sends it.
- The connection of the subscribers must carry the same pack (its own headers are permitted).
- Call `Broadcast` in `finally`: it also clears the capture slot.
- Packs with `Stream` fields or transform chains are not captured. To fan out a Value Pack, use a loop of sends.

→ MANUAL: [Broadcast of a received pack](MANUAL.md#broadcast-of-a-received-pack-the-bytes-captured-once) ·
[One pack to many connections](MANUAL.md#one-pack-to-many-connections) ·
[Implementation modifiers](MANUAL.md#implementation-modifiers-who-holds-the-data) ·
[Declaring a guaranteed leg](MANUAL.md#declaring-a-guaranteed-leg)

</details>

### R22. Serial links that recover after a damaged byte

*Where: UART and RS-485 links to controllers and sensors · radio modems · any byte stream with no framing of its own.*

**Problem.** A serial line delivers bytes, not messages. Interference on the line changes a byte, or a buffer overrun drops one. Then a
protocol without markers loses its position: all data after the fault is garbage until someone resets the link.

**Built by hand.**

- a start byte and byte stuffing,
- a CRC and a state machine for resynchronization,
- a decoder that must not act on a message before its CRC arrives.

**AdHoc.** Two runtime classes go between the generated connection and the port:

```csharp
var rx = new AdHoc.Connection.Receiver.Framing(connection.receiver);        // in front of the generated receiver
var tx = new AdHoc.Connection.Transmitter.Framing(connection.transmitter);  // behind the generated transmitter

int n = port.Read(inBuffer, 0, inBuffer.Length);  if (0 < n) rx.Write(inBuffer, 0, n);
int m = tx.Read(outBuffer, 0, outBuffer.Length);  if (0 < m) port.Write(outBuffer, 0, m);
```

<details>
<summary>How it runs, why it works, limits</summary>

![A serial line that recovers after a damaged byte. Top: one frame for each pack. It has the mark FF, then COBS blocks. Each block starts with a code c. The blocks carry the pack id, the fields as on any connection and a 4-byte CRC-32C. No byte 0xFF comes after the mark. A frame is not more than 6 bytes longer than its pack, plus not more than 3 bytes for each 254 bytes. Middle: on the line are the frames Status, Command, Status and Alarm, and each starts with FF. A lightning bolt damages a byte of Command: CRC_ERROR, dropped. The receiver skips to the next FF, so the next Status arrives intact: CRC ok, dispatched. Bottom: the receiving path goes through UART bytes, Receiver.Framing, the generated receiver, a CRC gate and OnReceived. The COBS encoding is removed in place, and the fields are decoded one by one while the bytes come. The handlers run only when the CRC matches. The sending path goes through send(pack), the generated transmitter, Transmitter.Framing and UART bytes. The frame mark, the COBS codes and the CRC are written in place in the same buffer. All runtimes except TypeScript have this framing. The description, the actors and the packs are the same as on TCP.](docs/img/readme-serial-framing.svg)


**At runtime.**

- **One frame for each pack.** A frame has the mark `0xFF`, the bytes of the pack and a CRC-32C of 4 bytes. COBS encoding removes each
  `0xFF` from the bytes of the frame. A frame is not more than 6 bytes longer than its pack, plus not more than 3 bytes for each 254
  bytes.
- **Decoded while it arrives, dispatched only when intact.** The runtime decodes the pack field by field while its bytes come, but its
  `OnReceived` handlers run only after the CRC matches. As a result, a broken pack never gets to your code.
- **Recovery at the next mark.** A damaged frame loses only its pack. The receiver drops the frame, skips to the next `0xFF` and
  receives the next pack as usual. Errors (`CRC_ERROR`, `BYTES_DISTORTION`) go to a handler that you can replace.
- **Nothing else changes.** The description, the actors, the states and the packs are the same as the host uses over TCP. Only the
  bytes on the line are different. Framing operates in place, in the same buffers.

**Why it works.** A serial link gets the same protocol, the same generated code and the same state machine as a TCP link. Framing, CRC
and resynchronization are a few lines of wiring, not a project.

**Limits.** Not in TypeScript: TypeScript hosts run where TCP or WebSocket carries the bytes. The CRC finds damage but does not repair
it. A dropped pack is lost if it is not on a guaranteed leg. Each pack pays for its frame: a mark, four CRC bytes and the COBS codes.

→ MANUAL: [Serial links and fast recovery: Framing](MANUAL.md#serial-links-and-fast-recovery-framing) ·
[The connection at runtime](MANUAL.md#the-connection-at-runtime) ·
[Declaring a guaranteed leg](MANUAL.md#declaring-a-guaranteed-leg)

</details>

### R23. Roles and rights: who may use what on one host

*Where: staff consoles · admin tools · free and paid tiers of one client app · any place where rights change while the connection is
open.*

**Problem.** A viewer, an editor and an admin use one console. The states of a connection decide *when* a pack can go, but not *who* can
send it.

**Built by hand.**

- a permission table and a lookup in each handler,
- a check on the sending side that stops matching the check on the receiving side,
- a library that extends yours and needs one more role.

**AdHoc.** The roles are an enum in the description, and you write the rights where the packs are. The generator makes the rest:

```csharp
[Role] enum Staff
{
    [Can<@Catalog>]                 Viewer,
    [Can<(SetPrice, Catalog.Item)>] Editor  = Viewer,           // senior to Viewer
    [Can<Finance>]                  Auditor = Viewer - Editor,  // never together with Editor
                                    Admin   = Editor + Auditor,
                                    Writers = Editor | Admin,   // a named set
}

[Role(Staff.Admin)] (L____________, Done) wipe(Wipe req);       // an RPC method only Admin may call
```

```csharp
connection.roles_Staff = Desk.Staff.Editor;   // after the login; until then everything under a rule is refused
```

<details>
<summary>How it runs, why it works, limits</summary>

**At runtime.**

- **Rights from both sides.** `[Can<…>]` on a role takes any Pack Set expression: a pack, a scope, a tag filter, or `X<…>` to take
  a right away. `[Role(…)]` goes on a pack, a Pack Set, an actor or an RPC method. A role has all rights of its juniors.
- **Checked early, at almost no cost.** A received pack is checked immediately after its id is read, before it is parsed or
  allocated. A pack to send is checked before it goes into the queue. In an actor, the check occurs before the actor handles anything.
  Each check is one AND with a constant. A pack that no rule names gets no check.
- **Each refusal is reported.** It goes to the failure handler of the transport (in C, with the pack, its id and the roles). If the
  roles do not allow a received pack, the connection resets immediately. If the roles do not allow a send, the send does not occur,
  and `send` returns false. The wire does not change: rights are never sent.
- **AdHocAgent writes the matrix for you.** In the numbers tables, under the packs, AdHocAgent writes who can use what: `●` given,
  `↑` by seniority, `✎` changed by a modifier, `A ⨯ B` never together.
- **Defaults, not fixed rules.** Each check is a generated block in an injection point of the host. You can add a condition or change
  the reaction, and smart merge keeps your change.
- **Libraries stay libraries.** A description that extends another description can add roles, give and take away rights, and replace
  the rule of a pack. For this, it uses `[Modify<Staff>] enum` and `[Role(…)] class M : Modify<Pack>`. The topmost layer wins. If two
  siblings edit the same right, the run stops.

**Why it works.** You declare the rights one time, next to the packs. Both ends check them in the same way in all languages, at the
cost of one AND.

**Limits.** A family has up to 64 roles. Roles are not authentication: your login must still find who the peer is. The code of a
refused pack is still in the host. If a client must not have this code at all, make the client a different host
([R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages)). The check sees the pack id, not its fields, so put a rule on the
content in the handler.

→ MANUAL: [Roles and rights](MANUAL.md#roles-and-rights) · [Pack Sets](MANUAL.md#pack-sets) ·
[Injection points](MANUAL.md#injection-points) · [Reusing descriptions](MANUAL.md#reusing-descriptions)

</details>

### R24. One server, reached through Cloudflare and directly

**Problem.** You want browsers to come through a CDN, for its TLS, its addresses and its protection. You want your own hosts and
phones to come in directly, because a CDN adds a hop and the line to it can be bad. Usually, this needs two ports, two
configurations and a TLS proxy in front.

**Built by hand.**

- nginx, which ends TLS for the direct path, while the application behind it listens without TLS,
- a second listener for the data that comes from the CDN.

The data is in plaintext at each point on the path where TLS ends.

**AdHoc.** One port serves both paths. For each connection, the address that it comes from decides whether TLS is used, and Noise
runs inside on both paths:

```java
final Chain tls = new Chain( ).tlsServer( certificateChainPem, keyPem );
server.chooseChain = address -> cloudflare( address ) ? null : tls; // Cloudflare ended TLS itself; everyone else gets ours
                                                                    // [Noise] of the connection runs inside on both ways
```

```java
client.connect( URI.create( "wss://cf.example.com/" ), 5000, onConnected );          // through Cloudflare
client.connect( URI.create( "wss://direct.example.com:8443/" ), 5000, onConnected ); // directly
```

<details>
<summary>How it runs and its limits</summary>

**At runtime.** The server selects the chain before it reads a byte. A connection without TLS pays nothing for TLS, and a host that
uses no TLS does not load the crypto library. Cloudflare carries encrypted bytes and holds no key. A `[Resumable]` session continues on
the path of the next socket, through Cloudflare or directly. This is the same in all languages.

**Limits.**

- The server makes the choice one time, when the connection opens, because TLS 1.3 cannot be turned off in the middle of a
  connection.
- An address on Cloudflare's list shows only that the connection came through Cloudflare, and these addresses serve all customers of
  Cloudflare. For this reason, Noise protects you there, not the list.
- The server sees Cloudflare's address, not the visitor's address.
- You must keep the list of addresses yourself.
- Only WebSocket can go through Cloudflare.

→ MANUAL: [Through Cloudflare and directly](MANUAL.md#through-cloudflare-and-directly) · [Choosing a configuration](MANUAL.md#choosing-a-configuration)

</details>

## Capabilities

Each capability is a few declarations in the description, or a property of the runtime that the generated code runs on. Each card
explains what the capability gives you and links to more information:

- the sections above that show the capability,
- the [ready solutions](#ready-solutions) that use it,
- the chapter of [MANUAL.md](MANUAL.md) that explains it in full.

![Where each capability acts. The picture is a ladder of rungs: pipeline, project, host, connection, actor-state-branch, pack, field, wire bytes, runtime. Numbered capability chips are beside the rung that they act on. Pipeline: 1 One description, 18 Impact report, 20 AdHocAgent, 21 Deployment, 22 AdHoc Observer. Project: 16 Identity, 19 Reuse, 5 Composing and Pack Sets. Host: 6 Hosts, 17 Evolution, 15 Multiplexing. Connection: 8 Sessions and UDP, 14 Virtual connections, 12 Transform chains. Actor-state-branch: 7 Conversations. Pack: 3 Data, 13 Trims. Field: 4 Designed bytes, 11 Streams. Wire bytes: 10 Serial links (a frame and a CRC for each pack, also at the connection). Beside it, a note says that every declaration above ends here: a pack id, then fields known by their position. Runtime, two buffers for each connection: 2 Runtime engine, 9 Fan-out and broadcast (one pack, many connections). Colors put the chips in groups: describe and generate, data and bytes, conversation and transfer, runtime.](docs/img/readme-capability-map.svg)

| # | Capability | What it gives you |
|:--|:--|:--|
| 1 | [One description](#one-description-the-whole-system-in-c) | the whole system in C#, and the code of every host in each of its languages |
| 2 | [The runtime engine](#the-runtime-engine-bytes-pulled-through-two-buffers) | two fixed buffers for each connection, bytes that the socket pulls, no locks in one direction |
| 3 | [Data](#data-packs-types-constants-your-own-metadata) | types for real data, each with a declared maximum, and constants and metadata that are never sent |
| 4 | [Designed bytes](#designed-bytes-encodings-that-follow-your-declarations) | ranges, distributions and enums become the fewest bits, and a small pack becomes one integer |
| 5 | [Composing packs and Pack Sets](#composing-packs-and-pack-sets-define-once-select-by-rule) | a field defined one time, wherever it is used, and one selection language for every rule |
| 6 | [Hosts](#hosts-generated-objects-or-your-own-structures) | generated objects or your own structures, for each host, language, pack and field |
| 7 | [Conversations](#conversations-connections-actors-states-rpc) | the same state machine on both ends, RPC in one line, many conversations on one socket |
| 8 | [Sessions, guaranteed delivery, UDP](#sessions-that-outlive-sockets-guaranteed-delivery-udp) | a session that lives longer than its socket, selected packs delivered one time and in order, UDP with guarantees |
| 9 | [Fan-out and broadcast](#fan-out-and-broadcast-one-pack-many-connections) | one pack to many connections with no copy for each peer, and a received pack sent on with no second encoding |
| 10 | [Serial links](#serial-links-framing-that-recovers-after-a-damaged-byte) | UART, RS-485 and radio links: a frame for each pack, a CRC, recovery at the next mark |
| 11 | [Streams](#streams-any-size-through-fixed-buffers) | payloads of any size, even endless ones, through the same two buffers |
| 12 | [Transform chains](#transform-chains-compression-and-encryption-as-attributes) | compression and encryption as attributes: on a field, a pack, a connection or end to end |
| 13 | [Trims](#trims-stores-that-keep-bytes-they-never-parse) | stores that keep and replay bytes that they never parse |
| 14 | [Virtual connections and relays](#virtual-connections-and-relays-middle-tiers-that-cannot-read) | hosts that talk as if they had a direct connection, through relays that cannot read |
| 15 | [Multiplexing](#multiplexing-one-port-many-peers-many-generations) | many kinds of peer and many generations behind one port, one byte for each socket |
| 16 | [Identity](#identity-numbers-instead-of-field-tags) | rename and move freely: entities are known by numbers, not by names |
| 17 | [Evolution](#evolution-a-new-generation-is-a-new-host) | a new generation is a new host, and the old one stays frozen |
| 18 | [Impact report](#impact-report-which-hosts-an-edit-reaches) | which hosts an edit reaches, before anything is generated |
| 19 | [Reuse](#reuse-extend-import-modify) | another description as the base of yours, with no fork of it |
| 20 | [AdHocAgent](#adhocagent-one-command-line-tool-for-every-task) | one command-line tool: local checks, generation, pipelines |
| 21 | [Deployment](#deployment-routes-smart-merge-backups) | generated files go into your projects by routes, your code stays, and everything gets a backup |
| 22 | [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | the description as live diagrams that you can click |
| 23 | [Roles and rights](#roles-and-rights-who-may-use-a-pack-an-actor-an-rpc) | who can use a pack, an actor, an RPC: one AND for each pack, on both ends |
| 24 | [Network configurations](#network-configurations-every-way-in-chosen-per-connection) | TCP, WebSocket, UDP, TLS, four patterns of Noise, Multiplex: the same in every language, chosen for each connection |

### One description: the whole system in C#

A C# description holds the data, the programs and their languages, the conversations and the rules of transfer. The description
is one file, or several files that extend one another.

Each C# construct maps to one AdHoc entity:

- an `interface` at the top level of a namespace is the project,
- `struct Server : Host` is a program,
- a `class` is a pack,
- `interface Link : Connects<Client, Server>` is a connection,
- an empty `struct` with branch attributes is a state.

Your IDE checks the file while you type, and AdHocAgent checks every AdHoc rule before it uploads anything. The generator returns
one folder for each host and language. Each folder contains:

- `gen/`, which is replaced at each generation,
- `lib/`, the runtime library,
- `LICENSE-GRANT.md`.

![One model for the whole conversation. Your C# protocol description holds four cards. Data lists packs, fields, types and limits. Participants lists hosts, languages and connections. Behaviour lists actors, RPC, states and branches. Transfer rules lists sessions, streams, tunnels and shared ports. AdHocAgent and the cloud generator turn the description into generated protocol code. The code is for a Device in Java, a Backend in C# and a Browser in TypeScript. Your application adds authentication, business logic and routing.](docs/img/tldr-overview.svg)

→ Above: [How AdHoc is organized](#how-adhoc-is-organized) · MANUAL: [A description is compiled C#](MANUAL.md#a-description-is-compiled-c) ·
[From C# constructs to AdHoc entities](MANUAL.md#from-c-constructs-to-adhoc-entities) ·
[Several projects in one description](MANUAL.md#several-projects-in-one-description) ·
[What AdHoc generates for each host](MANUAL.md#what-adhoc-generates-for-each-host)

### The runtime engine: bytes pulled through two buffers

Each connection has one send buffer and one receive buffer, and your code selects their size. In C#, the default size is 1024
bytes. The minimum size is 256 bytes. Every pack goes through these buffers in portions:

- `send` only puts a pack in the queue. It returns `false` when the pack was not queued: check it, and send a burst of packs as one
  pack ([The runtime](#the-runtime-generated-code-on-two-buffers-per-connection)).
- The socket pulls bytes when it can take them.
- A sink that cannot take more bytes stops the reads from the socket. As a result, unread data waits in the network, not in memory.

Each direction runs its events one at a time, so the handlers of one side need no locks. But a handler that blocks stops all work in
its direction.

The transports are TCP, WebSocket and UDP. UDP is in every runtime except TypeScript. In Dart, UDP is only on `dart:io`.

**Small machines.** The runtime library keeps the network part apart from the serialization core. A C, C++ or Rust host on a
microcontroller takes only the core: about 53 to 92 KB of code on Cortex-M4. Your code puts the connection on its own UART, radio or
network stack through the `External` interface. The packs, the actors and their states, and the roles and rights operate without
change. A host that needs only serialization writes a pack into a byte array and reads it back, with no connection.

![Top: a timeline with lanes. The lanes are your code, the sending queue, the transmitter, a 1024-byte send buffer and the socket. The calls send(A) and send(B) return at once and only put the packs in the queue. Each time the socket has room, the transmitter fills the same buffer again. Fill 1 stops in the middle of a field of A. Fill 2 finishes A and starts B. Fill 3 finishes B. Each fill goes out as one chunk: pack A was never one byte array. Bottom: the receive loop and the transmit loop of a connection. Each loop handles packs and timeouts one at a time, to completion. The state that both loops touch is the one place to coordinate. A full sink pauses socket reads.](docs/img/readme-pull-and-loops.svg)

→ Above: [The runtime](#the-runtime-generated-code-on-two-buffers-per-connection) ·
[Read in place, constant memory](#read-in-place-constant-memory) ·
MANUAL: [The runtime model](MANUAL.md#the-runtime-model-one-buffer-per-direction) ·
[The socket buffer size](MANUAL.md#the-socket-buffer-size) · [Threads](MANUAL.md#threads-the-receive-loop-and-the-transmit-loop)

### Data: packs, types, constants, your own metadata

The field types are:

- every C# numeric type except `decimal`, and also `bool` and `char`,
- optional values,
- strings,
- arrays of constant, fixed or dynamic length,
- `Map` and `Set`,
- multidimensional arrays,
- `Binary`,
- packs and enums,
- named aliases (`TYPEDEF`),
- four time types,
- `longJS` and `ulongJS`, for 64-bit values that a TypeScript `number` holds exactly.

![What a field costs on the wire. Sixteen cards show a kind of value, its declaration and its cost. A bool: 1 bit. A MinMax(-40, 125) short: 1 byte. An absent uint?: 1 bit. A three-value enum: 2 bits. A string: a varint count and 1 to 3 bytes for each UTF-16 code unit, at most 64 code units as declared. D(32) Binary[]: exactly 32 bytes with no length. A list of at most 100 packs: a 1-byte length and the items. A set (or a map) of at most 16 items: a count and the items. A nested pack: in place, with no id. One of several alternatives: 1 bit for each unset one. An empty event pack: only its id. DateTime: 6 bytes. A DateTimeDef for 2000-2050 at one second: 4 bytes. A Duration of at most 30 000 steps of 19 ms: 2 bytes. A Stream: in chunks through constant memory, with its cap enforced on both sides. A constant and a custom attribute: 0 bytes, compiled into each host. Orange badges mark declared maximums.](docs/img/readme-type-palette.svg)

```csharp
enum Payment { Card, Cash, Voucher }                          // travels as a 2-bit code

class RetentionAttribute : Attribute { public RetentionAttribute(int days) { } }   // your own metadata

struct Limits { public const byte MAX_ITEMS = 100; }          // a constants set: compiled in, never sent

class Item { uint sku; ushort qty; }                          // a pack used as a field type

[Retention(30)]                                               // becomes the constant Retention = 30 of Purchase
class Purchase
{
    [D(Limits.MAX_ITEMS)] Item[,,] items;                     // a list of at most 100 items
    Payment                        payment;
    [D(+64)] string                note;                      // at most 64 characters
    [D(32)] Binary[]               signature;                 // exactly 32 raw bytes: no length on the wire
    [D(+16)] Map<string, string>   tags;                      // at most 16 entries
    DateTime                       placed;                    // 6 bytes
    ulong?                         voucher_id;                // optional: one bit when absent

    static string[] PAYMENT_TEXT = { "card", "cash", "voucher" };   // a lookup table compiled into each host
}

class Shipped { }                                             // an empty pack a branch sends: an event, only its id travels
```

The commas in the brackets of an array are not formatting. They select the form of the array, and `[D(N)]` means something
different for each form. `+N` limits the number of characters in a string, or of items in a `Set` or a `Map`:

| Declaration | What it holds | Length on the wire |
|:--|:--|:--|
| `[D(32)] Binary[] hash;` | exactly 32 items | never sent |
| `[D(16)] ushort[,] samples;` | at most 16 items, with the length set when the field is created | sent once |
| `[D(100)] Item[,,] items;` | a list: each value has its own length, at most 100 | sent with every value |
| `[D(+64)] string note;` · `[D(+16)] Set<int> ids;` | at most 64 characters · at most 16 items | sent |

Every string and every collection has a maximum, which is 255 if its `[D(...)]` does not set a different value. Constants
and `static` tables are compiled into every host and are never sent. An attribute class of your own becomes constants of the entity
that it marks.

→ MANUAL: [Packs](MANUAL.md#packs) · [The field types at a glance](MANUAL.md#the-field-types-at-a-glance) ·
[Alternatives: exactly one of several](MANUAL.md#alternatives-exactly-one-of-several) · [Time types](MANUAL.md#time-types) ·
[Collection limits](MANUAL.md#collection-limits-_defaultmaxlengthof) · [Constants and enums](MANUAL.md#constants-and-enums) ·
[Custom attributes](MANUAL.md#custom-attributes)

### Designed bytes: encodings that follow your declarations

The wire form of a field follows its declaration, not its C# type:

- `[MinMax]` selects the width from the span of the range:
  - a span below 128 is a bit field, shared with the other small values of the pack,
  - a span up to 255 is one byte,
  - a larger span takes exactly the bytes that it needs (even 3, 5, 6 or 7 bytes).
- `[A]`, `[V]` and `[X]` make a varint around a floor, a ceiling or a center.
- An enum is sent as a code.
- A null is sent as a spare code or as one bit.
- A pack whose fields fit in 64 bits becomes one integer: a Value Pack.

Your code gets the `MIN`, `MAX` and `NULL` constants. A declared range is a hard limit: you cannot send a value outside it.

![A primitive field whose values span 40 000 000 000 to 40 000 000 093, in its three layers. At exT, the type that your code sees, the field is a long of 8 bytes. At inT, the storage, and at ioT, the wire, it is 0 to 93. The step from exT to inT runs when your code touches the field, and it only makes the storage smaller. The step from inT to ioT runs at each send and receive.](docs/img/value-layers-transform.svg)

<details>
<summary>More pictures</summary>

![How an enum becomes a code, in three rows. The contiguous enum MID, 1001 to 1008, is sent as the value minus 1001, so 1004 is the 3 bits 011. The sparse enum has LOW = -7, MID = 0 and HIGH = 300. It is sent as the index 0, 1 or 2, in 2 bits instead of 9. The flags enum B4 = 16, B5 = 32, B6 = 64 is sent as its mask shifted down by 4. For example, B4 or B6 is the 3 bits 101. Hatched bars show the width that each enum takes otherwise. These widths are 32 bits as an int, 9 bits as an offset from -7, and 7 bits with no shift. The generated accessors convert in both directions, so your code sees only the declared values.](docs/img/readme-enum-codes.svg)

![The 23-bit Progress Value Pack of AdHoc's own protocol. Six MinMax fields are in fixed bit slots of one 32-bit carrier, widest first. On the wire are the pack id and 3 bytes. Three lanes point at the same bytes: a C# struct over a uint, a Java int tagged @Progress, a TypeScript number. One integer, no object.](docs/img/dev-07-value-pack-bits.svg)

</details>

→ Above: [Fewer bytes on the wire](#fewer-bytes-on-the-wire) · [Packs that cost almost nothing](#packs-that-cost-almost-nothing) ·
Recipe: [R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
MANUAL: [How values become bytes](MANUAL.md#how-values-become-bytes) ·
[The varint attributes](MANUAL.md#the-varint-attributes-a-v-and-x) · [Value Packs](MANUAL.md#value-packs)

### Composing packs and Pack Sets: define once, select by rule

**Composition** builds packs from packs. A field is declared in one place, and any number of packs can carry it:

| To | Write |
|:--|:--|
| inherit the fields of another pack | C# inheritance, `class Order : Tracing`, or `_<(...)>` in the base list |
| import or drop one field | `/// <see cref="Pack.field"/>+` or `-` in the pack's doc comment |
| append fields to a whole family of packs | `class Stamp : FieldsInjectInto<...>` |
| add metadata between the pack id and the payload | `class Meta : HeaderFor<...>` |

**Pack Sets** select packs by name, scope (`@`: everything nested), tag or comment, in one expression language. Every rule uses this
language: branches, RPC, headers, injectors, guaranteed delivery, UDP exclusions and host configuration. AdHocAgent resolves Pack Sets
when it reads the description, so no Pack Set remains at runtime.

![How AdHocAgent assembles the field list of a pack, in four steps. 1: the native fields version and note. 2: field injection appends stamp. 3: XML directives in the doc comment add id. They skip a second version, because the first field with a name wins. 4: the base list adds trace_id. The base list is the C# base class, then the _<(A, B)> items, with the removal X<C>. Modify<Pack> from another project can change the list later. The final list, colored by source: version, note, stamp, id, trace_id.](docs/img/dev-08-field-composition.svg)

```csharp
class Tracing { ulong trace_id; }                             // a field defined once ...
class Order : Tracing { long id; public class Line { int sku; int qty; } }   // ... inherited here

class Stamp : FieldsInjectInto<(Order, @Order)> { uint request_id; }         // appended to Order and every pack inside it

[SkipDoc(@"⛔")] interface ActiveOnly<SCOPE> { }              // a filter template: a policy written once
```

<details>
<summary>More pictures</summary>

![One selection language, seven consumers. Left: the parts of a Pack Set expression. They are a pack, a scope with @ for everything nested, _<...> and X<...>, a named set, and a filter template. A filter template matches full paths (KeepName, SkipName) or comments and tags (KeepDoc, SkipDoc). The parts combine as union, intersection and difference. Middle: AdHocAgent resolves ActiveOnly<(Order, @Order)> when it reads the description. The result is the list Order, Order.Line, Order.Cancel. LineV1, tagged legacy, is filtered out. Right: the same kind of expression goes to a branch, an RPC method, HeaderFor and FieldsInjectInto. It also goes to Resumable<HOST, PACKS>, the UDP exclusion list and the implementation groups of a host. The generated code holds only the lists that result.](docs/img/readme-packset-hub.svg)

</details>

→ Recipes: [R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
[R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
MANUAL: [Building packs from packs](MANUAL.md#building-packs-from-packs) · [Pack headers](MANUAL.md#pack-headers-headerfor) ·
[Pack Sets](MANUAL.md#pack-sets) · [Filter templates](MANUAL.md#filter-templates-f)

### Hosts: generated objects or your own structures

A host is a type of program, and any number of running programs can be instances of one host. For each pack that a host handles,
you select who holds the data:

- **Concrete** (`+`): a generated class that you fill and send.
- **Abstract** (`-`): an interface that your own type implements. The parser calls a setter for each field when the bytes arrive,
  and the serializer calls a getter when it writes. There is no generated object and no copy.

You make this choice for each host, language, pack or single field. The bytes are the same in both modes:

![Who holds the data, as a matrix over the pack Frame, with the columns Frame, timestamp, channel and samples. Broker in Java, marked --, sends it: every cell is purple, read from the broker's own objects. Router in C# receives it: a yellow generated object stores Frame, timestamp and channel, but samples is purple, given to your code when it arrives. Dashboard in TypeScript receives it: every cell is yellow, a plain generated object. Under the matrix is one wire strip of Frame: pack id, timestamp 8 bytes, channel 4 bytes, null bits, samples. The samples are a 3-byte length and 4 bytes for each item. A bracket over all three rows points to it: the same bytes for every row. A field rule wins over a pack rule, and a pack rule wins over the host default.](docs/img/readme-impl-matrix.svg)

```csharp
/// <see cref='InJAVA'/>--          // the broker: every pack is an interface over its own objects
struct Broker : Host { }

/// <see cref='InTS'/>              // a new dashboard: plain generated objects
struct Dashboard : Host { }
```

A received abstract pack goes into an object that your code supplies. Before the first such pack arrives, assign its factory
`new_<Pack>` in the generated `_Allocator`, because the default factory throws an exception.

Rust, C++, C and Swift have no garbage collector, so in these languages `_Allocator` also has `free_<Pack>`. This function takes the
memory back when the work with the pack is done. It can free the memory, return it to an arena, or keep it for the next pack.

<details>
<summary>More pictures</summary>

![Concrete (+), top row: the receive buffer gives bytes to the generated parser, which fills a generated pack object. Your code reads this object. To send, your code fills a generated object, and the serializer copies it into the send buffer. Abstract (-), bottom row: the parser calls a setter for each field directly into your own structures when the bytes arrive. The serializer calls a getter for each field on your object. There is no generated object in either direction. The bytes on the wire are the same in both modes.](docs/img/dev-10-impl-modes.svg)

</details>

→ Above: [Packs without implementation](#packs-without-implementation-straight-into-your-own-structures) ·
Recipe: [R15](#r15-ingest-straight-into-your-own-data-structures) ·
MANUAL: [Implementation modifiers](MANUAL.md#implementation-modifiers-who-holds-the-data) ·
[Choosing + or -](MANUAL.md#choosing--or---generated-objects-or-your-own-structures)

### Conversations: connections, actors, states, RPC

A connection is the typed pipe between two hosts. An actor is one conversation on a connection, with its own state machine. A state
is an empty `struct` whose branch attributes show which side can send which packs, and to which state each pack leads. The code of
both hosts is generated from the same state machine:

![One connection between a Client and a Server carries four conversations, one lane each. Actor0 goes Start, Authorizing, Ready on Login and Welcome, with a Beat loop. Notify is a function group, through which the Server pushes Note and Alert at any time. The RPC ping goes Call, Reply, End on Ping and Pong. Job is a swarm of up to 8 instance pairs (three are shown), each with its own Deadline clock. Below is one wire strip, where the packs of all four conversations interleave, colored by actor. Caption: every pack carries its actor and, for an actor with instances, its instance. No conversation waits for another.](docs/img/readme-conversations.svg)

| You declare | What the generated code does on both hosts |
|:--|:--|
| branches on states | sends and accepts only the packs that the current state allows.<br>A handler receives the transmitter of the next state, so it can answer only with packs that this state permits |
| transitional branches of one side | that side leads the state and is the only side that can move it, so the two sides can never move it at the same time.<br>A 4-bit epoch on the packs of an actor with instances drops a late pack from the previous state |
| several actors | independent conversations on one socket: a file transfer in one actor, a chat in another |
| an RPC method | the reply reaches the code that asked.<br>With a warm pool, no actor object is allocated for each call.<br>Without a direction marker, either side can call, in two actors that never collide |
| `MaxActiveInstances` | `1`, `N`, `UNLIMITED` or multicast `+N`.<br>At the limit, `Acquire` returns `null`.<br>If a peer opens one instance too many, the generated code aborts the connection of this peer |
| `[Deadline]`, `[Idle]` | end one stuck instance, and the connection and its other actors continue.<br>`[Idle]` is a lease that only packs received from the peer renew |
| `[Grouped]` | puts the instances of all connections into groups that your code walks to fan an event out.<br>Join and leave are O(1), and an instance leaves by itself when it ends |
| `[ReceiveTimeout]` on the connection | the link limit: how long the peer can be silent on the socket.<br>`Pulse_` keeps an idle link alive |
| `[TransmitTimeout]`, `[ReceiveTimeout]` on a state | limits of a stage for the whole connection, set when the state is entered.<br>`[ReceiveTimeout]` limits the wait for the next pack of the peer.<br>`[TransmitTimeout]` limits the wait for the peer to take the written bytes |

An RPC method is one line in the body of a connection. The marker in the return tuple names the side that asks, and the other side
answers:

```csharp
(L____________, Pong)               ping(Ping req);                        // the left host asks, the right one answers
(____________R, Status)             status(NoArg _);                       // the right host asks; NoArg is an empty pack
(L____________, FileData, NotFound) FetchFile((FileName, FileId) query);   // exactly one of two requests, one of two replies
(Found, Nope)                       lookup(Query q);                       // no marker: either side asks - two actors, lookupL and lookupR
```

<details>
<summary>More pictures</summary>

![What exists on each host for each actor kind, with the Client on the left and the Server on the right. Actor0: one pair for the whole connection. Function-group actor: one shared static object for each host, Notify.one, which serves every connection. There is no instance for each conversation. RPC actor: a registered ping instance waits in Reply on the caller, and a pooled unregistered context is on the replier. Ping carries the address of the caller, and Pong goes back to it. Stateful swarm, MaxActiveInstances => 8: the pairs Job #1 to #3, each with its own address. Multicast, +4: Room pairs and one group address, which a cast reaches in one pack.](docs/img/dev-13-actor-kinds.svg)

![The Upload actor (Start, Sending, Review, End) runs on both hosts. The picture shows it as a sequence between a Client lifeline and a Server lifeline. 1: Begin moves both replicas to Sending, epoch 1. 2: a Chunk stay pack, and the state stays. 3: the Server, which leads Sending, sends Done and moves to Review, epoch 2. At the same time, a Chunk stamped epoch 1 crosses Done. The Server drops this Chunk on arrival as stale. 4: in Review, the code of the Client tries to send a Chunk. The generated code refuses it before it leaves, as DISCARDED_BYSTATE. Footer: only the leading side moves a state, and both ends run one generated machine.](docs/img/readme-state-guard.svg)

</details>

→ Above: [Both sides speak](#both-sides-speak-many-conversations-at-once) ·
[A conversation with rules](#a-conversation-with-rules-not-stateless-calls) ·
Recipes: [R7](#r7-live-dashboards-and-consoles-in-the-browser) · [R8](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
[R14](#r14-protocol-enforced-workflows-no-command-out-of-order) ·
MANUAL: [Actors, states, branches](MANUAL.md#actors-states-branches) · [RPC methods](MANUAL.md#rpc-methods) ·
[Concurrency modes](MANUAL.md#concurrency-modes)

### Sessions that outlive sockets, guaranteed delivery, UDP

A **session** is the live instance of a connection: its actors, their states and what your code attached to them. The socket only
carries the session. Three declarations make the session independent of the socket:

![A session above two sockets. On socket 1, the actor is in the state Working, and packs 1 to 5 are sent. The socket is lost while packs 4 and 5 are in flight. The session waits, parked, for up to [Resumable(seconds)]. On a new socket 2, the peer logs in and calls reclaim(session_id). The same actor continues in the same state. Packs 4 and 5 are replayed from the journal of the sender before packs 6 and 7. Footer: on TCP, you guarantee the packs that must not be lost. On UDP, every pack is guaranteed, and you exclude the packs that can be lost.](docs/img/tldr-session.svg)

| Declaration | What it gives |
|:--|:--|
| `[Resumable(seconds)]` on a connection or a state | a lost socket **parks** the session.<br>A peer that comes back in time and proves who it is continues the session: the same actors in the same states |
| `Resumable<HOST, PACKS>` in a connection body | the packs `HOST` sends there arrive **once, in order**, even across lost sockets |
| `[UDP(seconds)]` on a connection | the connection runs over UDP, and **every** pack is guaranteed in both directions.<br>`[UDP<EXCLUDE_PACKS_SET>(seconds)]` leaves the packs that you name with no guarantee |

Identity is your own login: the handler that recognizes the peer calls `reclaim` or `identify`, and then the runtime replays what
was lost. The three lines of C# are in [R4](#r4-a-client-that-never-loses-an-order-or-an-event).

The service packs that say "where was I" are generated for the project, and you do not declare them. The session id is not a
secret, so authenticate the peer before you call `reclaim`.

<details>
<summary>More pictures</summary>

![The price of Resumable<Client, (Order, Cancel)>. On the wire from the Client to the Server, the guaranteed packs Order and Cancel (marked G) go between ordinary packs. A callout says: plus 0 bytes in the pack. Below the Client, the journal keeps a copy of each guaranteed pack when it goes out, in memory and then in 4 MB files. The cap is resumable_megabytes (default 100). Ordinary packs do not go into the journal. Back from the Server, one Confirm_ service pack (the pack id alone) for each 64 KiB of guaranteed packs frees the journal below that step. After a reconnect, Continue_(position) starts the replay.](docs/img/readme-guarantee-cost.svg)

![UDP with every pack guaranteed, as a sequence from a Client to a Server. Datagram 41 carries Input 101 and a Position. Datagram 42, with Input 102 and a Position, is lost. Datagram 43 carries Input 103. The receiver sees the gap from the datagram numbers and asks to continue from its position. The sender replays Input 102 and 103 from its journal. The lost Position is in the Volatile set: it never goes into the journal, it is not replayed, and the next one replaces it. The code of the receiver sees Input 101, 102, 103 one time, in order. A strip shows the 9-byte datagram header: flags, connection id, series, datagram number.](docs/img/readme-udp-gap-replay.svg)

</details>

→ Above: [Sessions and delivery that survive a lost socket](#sessions-and-delivery-that-survive-a-lost-socket) ·
Recipes: [R4](#r4-a-client-that-never-loses-an-order-or-an-event) · [R5](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
MANUAL: [Sessions, guaranteed delivery, UDP](MANUAL.md#sessions-guaranteed-delivery-udp) ·
[Identity and reclaim](MANUAL.md#identity-and-reclaim) · [What the guarantee costs](MANUAL.md#what-the-guarantee-costs)

### Fan-out and broadcast: one pack, many connections

To send the same pack to hundreds of peers, you need no copy for each peer and no second encoding. `send` puts a reference to the
pack into the queue of each connection. Each transmitter writes the pack from the object, with its own cursor.

A host can also send on what it receives. It captures the bytes of an incoming pack while it decodes the pack
(`Connection.Receiver.BytesCopy`), then gives this one capture to every subscriber (`Connection.Transmitter.Broadcaster`). As a
result, the pack is decoded one time and never encoded again.

→ Recipes: [R20](#r20-one-pack-many-recipients-no-copies) · [R21](#r21-receive-store-and-broadcast-in-one-pass) ·
MANUAL: [One pack to many connections](MANUAL.md#one-pack-to-many-connections)

### Serial links: framing that recovers after a damaged byte

`Connection.Receiver.Framing` and `Connection.Transmitter.Framing` put every pack in a frame. A frame has the mark `0xFF`, the
bytes of the pack and a CRC-32C of 4 bytes. COBS encoding removes each `0xFF` from the bytes of the frame. As a result, a UART, an
RS-485 bus or a radio modem carries the same protocol as TCP.

The receiver dispatches a pack only when its CRC is correct. After a damaged byte, the receiver skips to the next mark, and the
fault costs only that one pack. Framing is in the runtimes of C#, Java, Rust, Go, C++, C, Swift and Dart. A Python host uses
the framing of its C part. TypeScript has no framing, because it works over TCP and WebSocket.

→ Recipe: [R22](#r22-serial-links-that-recover-after-a-damaged-byte) ·
MANUAL: [Serial links and fast recovery: Framing](MANUAL.md#serial-links-and-fast-recovery-framing)

### Streams: any size through fixed buffers

A `Stream` or `File` field adds a conduit. The runtime reads your source directly into the send buffer and writes the received bytes
directly into your sink. As a result, a gigabyte uses the same two buffers as a status pack:

- `Stream` does not need the total length before the start, and it can be endless. It costs 2 bytes for each chunk.
- `File` sends one length first.
- `[S(N)]` sets a cap for both, on both sides.

The framing alone shows the end of a chunked stream, and relays and trims are built on this property. A conduit cannot be in a
collection. A source whose `Read` waits stops the transmit loop of its connection.

![Byte layouts of the conduit framings. Stream: 2-byte little-endian lengths, each followed by up to 65 534 data bytes, closed by 0x0000 or voided by 0xFFFF (ABORT). The total is not known before the start, and the stream can be interrupted. File: one varint total, then exactly that many bytes, checked against S(N) before the first data byte. The total is necessary, and the file cannot be interrupted. A trimmed pack is chunked as a Stream, but it cannot be interrupted. A trimmed string uses the File layout with UTF-8 bytes.](docs/img/dev-15-conduit-framing.svg)

<details>
<summary>More pictures</summary>

![An archive of any size moves from disk to disk at constant memory, as when AdHocAgent receives generated code. Sender: each file is read from disk in blocks, entry after entry. The Zstd stage of the SrcZip flow, with its fixed staging buffer, compresses the blocks while they move into a fixed send buffer. They go onto the wire as length-prefixed chunks, closed by 0x0000. Receiver: a fixed receive buffer, inverse Zstd, and one re-armed FileEntry (a path and a Stream). The sink of the Stream, a FileStream, writes each entry to disk. Between the two sides is a chart. The memory that each side holds (buffers and codec contexts) stays flat, while the archive size rises without limit. Caption: FileEntry is a path and an [S(0x5_000_000)] Stream, up to 80 MiB for each entry and 65 535 entries. The cap is checked on both sides.](docs/img/readme-archive-stream.svg)

![Layer stack of AdHoc streaming, from your data down to the socket. Pack fields: concrete or abstract for each host, language, pack and field. Stream and File conduits, with a cap set by S(N). Transform chains, which wrap the serialized bytes of a field, a pack or a connection. Trims, which cut a chain at one depth for one endpoint. Connections: a chain on Connects wraps one hop, and VirtuallyConnects with a relay carries a conversation end to end. At the bottom: one reusable socket buffer for each direction, with a fixed size for any payload.](docs/img/dev-15-streaming-layers.svg)

</details>

→ Above: [Streams instead of whole bodies](#streams-instead-of-whole-bodies) ·
Recipes: [R10](#r10-files-media-and-ota-updates-of-any-size-resumable) · [R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command) ·
MANUAL: [Streams](MANUAL.md#streams) · [The size cap `[S(N)]`](MANUAL.md#the-size-cap-of-a-conduit---sn) ·
[Binary, File or Stream](MANUAL.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes)

### Transform chains: compression and encryption as attributes

A chain is a list of byte-to-byte stages, written as attributes in the order of the data flow. `[Zstd, ChaCha20]` compresses, then
encrypts, and the receiver runs the inverse stages in the reverse order. The target keeps its type.

You can put a chain on a field, a pack, a connection, or end to end on a virtual connection. A chain can also hold your own stages.
If you use a chain in several places, give it a name one time, as a **flow**:

```csharp
[Zstd(6), ChaCha20]
public class CipherAndFastCompress : StreamFlowAttribute { }   // the flow: one name for the chain

class Orders {
    [CipherAndFastCompress] Order payload;   // still an Order: leaf → Zstd(6) → ChaCha20 → wire
}
```

If stored data depends on a flow, the flow is a format: do not edit it, but declare a new flow beside it. By default, AdHocAgent
removes `[Zstd]` from packs that cannot be longer than 1024 bytes.

`[ChaCha20]` hides the data, but it does not authenticate the data. `[Noise]` on a connection gives it an encrypted, authenticated
transport: a Noise handshake, then ChaCha20-Poly1305 on every record.

![One attribute line, [Zstd(6), ChaCha20] Order secured;, explained. Zstd(6) is the compression, nearer the data. ChaCha20 is the cipher, nearer the wire. Transmit row: the typed Order, serialized, through Zstd(6), then ChaCha20, then chunked framing, onto the wire. Receive row, from right to left: de-framing, inverse ChaCha20, inverse Zstd, parsing, and the typed Order again. A badge for each language shows that the same chain is generated for each, with no codec code to write. The languages are C++, Rust, C#, Java, Go, Swift, C, Dart, Python and TypeScript. Footer: Zstd is lossless. ChaCha20 hides the bytes, but it does not detect tampering. A chain on a pack that cannot be longer than 1024 bytes loses its Zstd stage automatically. A chain on a field stays as written.](docs/img/readme-chain-line.svg)

<details>
<summary>More pictures</summary>

![Four places where a chain can wrap bytes. On a field or a pack: the stages wrap one value in the stream from Host A to Host B. On each physical Connects: Device to Gateway and Gateway to Cloud each run their own chain. As a result, the Gateway holds both keys and sees plaintext. On VirtuallyConnects<Device, Cloud, Broker>: the chain runs only at the two endpoints, and the Broker relay forwards sealed chunks with no schema and no key. On a [UDP] or Resumable connection: the chain is applied to each pack, with 12 clear bytes of key id and sequence in front.](docs/img/dev-16-chain-scope.svg)

</details>

→ Above: [the shop at the top](#adhoc) · [Middle tiers that carry what they cannot read](#middle-tiers-that-carry-what-they-cannot-read) ·
Recipe: [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
MANUAL: [Transform chains](MANUAL.md#transform-chains) · [What the built-in stages guarantee](MANUAL.md#what-the-built-in-stages-guarantee) ·
[Keys of a cipher](MANUAL.md#keys-of-a-cipher)

### Trims: stores that keep bytes they never parse

A trim makes one leg of a connection hold a payload as raw bytes. The framing shows where the payload ends, so a side can find the
end and does not need to parse the payload:

![A trim names one leg: a sending host over one connection. On the leg IfSendingFrom<Camera, CameraToRecorder>, marked ToStream, the Camera holds a typed Snapshot, and the Recorder holds raw bytes. On the leg IfSendingFrom<Recorder, RecorderToViewer>, marked FromStream, the Recorder holds raw bytes, and the Viewer holds a typed Snapshot. The reverse legs are not named, and they carry typed Snapshots at both ends. The same bytes go on every leg. The Recorder stores and replays bytes that it never parses. A trimmed string goes as UTF-8 on its cut leg.](docs/img/dev-17-trim-legs.svg)

| Trim | On the leg `E` names |
|:--|:--|
| `[ToStream<E>]` | the sender serializes a typed value, and the receiver takes raw bytes |
| `[FromStream<E>]` | the sender supplies raw bytes (from disk, from a database), and the receiver gets a typed value |
| `[Stream<To, From>]` | both, at one depth: what a store receives is byte-identical to what it replays |

You can write the trim among the stages of a chain, and then the trim marks the depth to which the bytes are unwrapped.
For example, a broker can keep compressed bytes that it never decompresses. The store needs no schema, and you do not rebuild it
when the payload changes. The wire is the same on every leg.

<details>
<summary>More pictures</summary>

![The position of the trim marker decides what the store runs, for three chains read from the leaf to the wire. Cut at the leaf, [Stream<To,From>, Zstd, ChaCha20]: the store keeps the plain serialized pack and runs inverse ChaCha20 and inverse Zstd. It holds the key and both stages. Cut between the stages, [Zstd, Stream<To,From>, ChaCha20]: the store keeps the compressed blob, runs only inverse ChaCha20 and holds the key. Cut at the wire, [Zstd, ToStream<E>], AdHoc's own Project.source: the store keeps the wire bytes, runs nothing and holds nothing. Footer: every other leg runs the whole chain. Keep the built-in ChaCha20 to the right of a cut whose bytes are replayed.](docs/img/dev-17-trim-depth.svg)

</details>

→ Recipes: [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read) · [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
MANUAL: [Trims](MANUAL.md#trims) · [The three trims](MANUAL.md#the-three-trims-and-who-holds-what) ·
[The depth decides what the store must run](MANUAL.md#the-depth-decides-what-the-store-must-run)

### Virtual connections and relays: middle tiers that cannot read

`VirtuallyConnects<L, R, PATH>` joins two hosts that have no direct connection. The two hosts use packs, actors and RPC as if they
had a direct connection. Their bytes go over physical connections, through the relay hosts on `PATH`.

A generated **Relay** forwards each tunnel with constant memory and no schema. With an end-to-end chain, the Relay also has no keys.
Up to `MaxTunnels` tunnels (256 by default) share one physical connection, and AdHocAgent finds the route. `[ChaCha20]` prevents a
relay from reading the data, but not from changing it.

![A Viewer in the browser, in TypeScript, and a Server in Java, joined by a dashed arc: VirtuallyConnects<Viewer, Server, Hub>. They talk as if wired: packs, actors, state machines, RPC. The physical legs ViewerToHub and HubToServer go through the Hub. Its generated Relay holds no schema, no keys and one region of memory, the same for 64 bytes or 1 GB. Sealed chunks go on both legs. [Zstd(6), ChaCha20] runs at the Viewer, and the inverse runs at the Server. Under the Hub: a frame is wire id, tunnel_id, chunks, with up to 256 tunnels for each link. Footer: if you change the packs, you do not rebuild the Hub. Backpressure runs end to end. ABORT ends one tunnel, not the link. ChaCha20 prevents the relay from reading, but not from changing.](docs/img/readme-virtual-connection.svg)

<details>
<summary>More pictures</summary>

![A decision card for the host in the middle, with four rows. Relay: route bytes and never read them. It holds no schema, no keys and one region of memory. How: VirtuallyConnects<L, R, PATH> with a generated Relay. Trim: keep a payload and replay it later. It holds bytes at the depth that you choose, and no schema. How: ToStream, FromStream, Stream<To, From>. Smart middle: inspect, transform, filter or fan one stream out. It holds the schema, one mirror buffer and a slicer for each subscriber. How: you build it from the stream API. Cascading RPC: answer a call with a further call. It has a replier context and a caller instance for each call. How: one RPC method declared on both connections.](docs/img/readme-middle-roles.svg)

</details>

→ Above: [Virtual connections](#virtual-connections-through-hosts-that-cannot-read) ·
Recipe: [R6](#r6-a-gateway-that-never-needs-a-schema-update) ·
MANUAL: [Virtual connections and relays](MANUAL.md#virtual-connections-and-relays) ·
[Choosing what the middle tier does](MANUAL.md#choosing-what-the-middle-tier-does)

### Multiplexing: one port, many peers, many generations

`Multiplex<(C1, C2, ...)>` lets a host serve several of its connections on one port. Every socket starts with one byte: the mux id of
the dialing host, a number that the numbers table of the description keeps for the host. You pay for this byte one time for each
socket, never for each pack. With `[Noise]`, the byte is not encrypted: it goes before the handshake.

With a multiplexer, you can have:

- one address, one certificate and one firewall rule for every kind of peer,
- old and new generations of a device behind one port,
- a public edge that tunnels a connection to a private backend.

Both sides must agree on whether a port is multiplexed. A multiplexed port is TCP or WebSocket. Generate all hosts of the port from
a project that sees the multiplexer. Each host keeps its mux id when you add or delete other hosts
([The mux id of a host](MANUAL.md#the-mux-id-of-a-host)).

![Four peer hosts dial one host, Fleet, through a single port 443. Vehicle on firmware 3.x and VehicleLegacy on firmware 2.x are two generations, two hosts and two connections. Dashboard is an operator console, and Service is a diagnostic tool. Behind the port, one TCP/WebSocket server gives every socket to FleetPort. FleetPort reads the first byte, the mux id of the dialing host, and puts the socket on a pooled Telemetry, TelemetryLegacy, Console or Diagnostics connection.](docs/img/multiplex-one-port.svg)

<details>
<summary>More pictures</summary>

![One host, Fleet, deployed in three ways. First: a port and a server instance for each connection, with no multiplexer. Second: one multiplexed port 443, where FleetPort reads the first byte and selects Telemetry or Console. Third: a mix, where the public Vehicle and Dashboard share port 443, but Service keeps port 8443 for Diagnostics. Only the service LAN can reach Diagnostics.](docs/img/multiplex-shapes.svg)

![The relayed case of a multiplexer. Browser and Admin dial port 443 of Edge and land on Console and AdminLink, which Edge serves itself. Mobile dials the same port with the byte of Mobile for Query, a connection between Mobile and Backend. Edge carries the bytes of Query in a tunnel over EdgeBackend, its one physical connection to the Backend. Only Edge can reach the Backend.](docs/img/dev-19-mux-relayed.svg)

</details>

→ Above: [Routing paid once per socket](#routing-paid-once-per-socket) ·
Recipes: [R2](#r2-versioning-without-version-fields) · [R3](#r3-one-public-port-for-many-services) ·
[R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
MANUAL: [Multiplexing](MANUAL.md#multiplexing) · [Wiring a multiplexed port](MANUAL.md#wiring-a-multiplexed-port)

### Identity: numbers instead of field tags

Every entity (the project, hosts, connections, actors, states, branches and packs) gets a number when AdHocAgent finds it for the
first time. AdHocAgent keeps these numbers in two **numbers tables** at the top of your file.

You can rename a pack or move a host with your IDE. The wire id, the byte of a host on a multiplexed port and the regions that hold
your code stay the same.
There are no field tags to assign or retire, because a field is known by its place in the pack. For this reason, if you swap two
fields of the same type, you make a different pack.

- ✓ Rename with the rename command of the IDE. It also renames the reference in the table line.
- ✗ Rename by hand. Then the next run of AdHocAgent stops until you correct the table line.
- ✗ Edit the numbers, or the short marks such as `/*Ā*/` after branch attributes. They belong to AdHocAgent. Only the text after
  the numbers of a pack is yours: its tags. Branches can select packs by these tags. The mux id after the number of a host is yours
  too: AdHocAgent gives it once and never changes it ([The mux id of a host](MANUAL.md#the-mux-id-of-a-host)).

![Two columns. The left column, titled "numbered - identity", lists project, host, connection, actor, state, branch and pack. Each has a small number badge. A note says that if you rename, move or reorder these declarations, nothing changes. Arrows go from the badges to what the number is the key for. These are the byte of a host on a multiplexed port, the custom code regions in generated files and the wire id of a pack. The right column, titled "positional - order", shows the pack PositionV2 with the fields float lat and float lon. An arrow goes to a strip of wire bytes in the same order: id, lat, lon. With the two fields swapped, the strip reads id, lon, lat, marked as another pack on the wire.](docs/img/dev-20-identity-vs-order.svg)

→ MANUAL: [Numbers tables](MANUAL.md#numbers-tables) ·
[Identity in a table, position in a pack](MANUAL.md#identity-in-a-table-position-in-a-pack) ·
[Pitfalls of the numbers tables](MANUAL.md#pitfalls-of-the-numbers-tables)

### Evolution: a new generation is a new host

AdHoc does not change a pack in place to make a new version of it. A generation that is deployed and cannot be updated is
**frozen**. The next generation is a new host with its own connection, declared beside the frozen one. A multiplexer puts both on
one port.

There are no version fields and no version branches. The connection, or the first byte on a shared port, tells a handler which
generation it talks to. To retire a generation, delete it. This approach fits peers that you can list, not an open ecosystem.

![Two columns in one description. On the left is the frozen generation: host VehicleLegacy with mux id 1, connection TelemetryLegacy and pack PositionV2. It has a lock and the note "deployed, never edited - an edit here reaches devices in the field". On the right is the free generation: host Vehicle with mux id 2, connection Telemetry and packs Position and Alarm. Its note is "free to change: add fields, change types, add states". Both connections end at the backend host Fleet. There, one port with the multiplexer FleetPort reads the first byte of each socket and gives the socket to TelemetryLegacy or Telemetry. A dashed box around the frozen column has the label "AdHocAgent .cs~ must not list VehicleLegacy".](docs/img/dev-21-generations.svg)

<details>
<summary>More pictures</summary>

![Which edits change the wire, in two columns. Above them, a line says: a pack on the wire is the wire id and the fields in declaration order. The line also says that entities have numbers and fields have places. Left, in green: the wire stays the same, and old and new peers still understand each other. These edits are: rename a pack, host, connection, actor or state in the IDE. Rename a field and keep its type and place. Reorder declarations in the file. Edit a comment, which reaches no host. Change a custom attribute, which becomes a constant in the code. Add a language to a host. Move a primitive field past a string, which leaves both sequences unchanged. Right, in orange: the wire changes, so regenerate and deploy both ends together. These edits are: add or remove a field at any position. Change the type, range or encoding of a field. Swap two fields of one sequence, such as lat and lon. Each of these three edits makes another pack. Change the transform chain of a pack: other bytes. A branch starts to send a pack, or no longer sends it: other wire ids. Change an enum or a constants set: other values. Change the states or branches of a connection: other flow. A blue strip at the bottom: AdHocAgent .\FleetProtocol.cs~ lists every host that an edit reaches, before anything is generated. Beside a padlock: a frozen generation must not be in the list.](docs/img/readme-edit-impact.svg)

</details>

→ Recipe: [R2](#r2-versioning-without-version-fields) · MANUAL: [Evolving a protocol](MANUAL.md#evolving-a-protocol) ·
[What changes the wire and what does not](MANUAL.md#what-changes-the-wire-and-what-does-not) ·
[A new generation is a new host](MANUAL.md#a-new-generation-is-a-new-host)

### Impact report: which hosts an edit reaches

`AdHocAgent .\MyProtocol.cs~` compares the description with its previous version. By default, the previous version is the one that
the last deployment saved. The command writes one HTML page that shows which hosts must be updated, and why. It finds renames
through the numbers tables and runs on your machine, with no upload and no volatile UUID.

The page also contains the same answer as one line of JSON. As a result, a pipeline can fail the build when an edit touches a
frozen generation:

![Flow from left to right. There are two description boxes. The first is "current: FleetProtocol.cs plus its imports". The second is "previous: a file, a folder or the .description folder of the newest differing deployment backup". Both go into one box: "AdHocAgent .cs~: the .cs task's parser, local, nothing uploaded, neither file is written, no UUID needed". Two outputs come from it. A console box lists "have to be updated (3): Fleet, Vehicle, VehicleLegacy". A page box "FleetProtocol.changes.html" has four tiles labeled update, new, removed, not reached, and folded sections. A hidden strip is at the bottom of the page box, labeled "script id adhoc-impact: one line of JSON". An arrow goes from it to a box "CI script: jq / ConvertFrom-Json - fail when a frozen host is in update or removed".](docs/img/dev-21-impact-report.svg)

```shell
AdHocAgent ./FleetProtocol.cs~ > impact.log    # redirected: no browser
grep -o '<script type="application/json" id="adhoc-impact">.*</script>' FleetProtocol.changes.html \
  | sed 's/<[^>]*>//g' > impact.json
jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json \
  || { echo "the frozen generation VehicleLegacy is reached"; exit 1; }
```

→ MANUAL: [The .cs~ impact report](MANUAL.md#the-cs-impact-report) ·
[Guarding a frozen generation in a pipeline](MANUAL.md#guarding-a-frozen-generation-in-a-pipeline)

### Reuse: extend, import, modify

A description can use another description as its base, with no copy of it. The base can be a shared library of packs, the
protocol of a vendor, or the public protocol of your own service:

![A library project and a project that extends it. At the bottom is interface Library in Library.cs, someone else's description, whose declarations are not edited. It has the hosts Server with number 0 and Client with number 1 and the connection Link. Its packs are Hello id 0, Stamp id 1, Info id 2 and Trace marked Zstd. A thick blue arrow goes up, labeled "extends: everything comes in" (hosts, connections, packs, enums, with their numbers and wire ids). It goes to interface MyProject : Library in MyProject.cs, drawn as yours. MyProject has a new host Metrics with number 0 in its own project and a new pack Sample with id 2. It also has a new connection ServerToMetrics from Server to Metrics, and two modifiers. The modifiers are TraceCut : Modify<Trace> with hops removed, and TraceChain : Modify<Trace> with Zstd(9). Dashed arrows labeled "Modify<> edits in place" go from the two modifiers to the right, to the composed project as generated. It has the hosts Server, Client and Metrics, and the connections Link and ServerToMetrics. Its packs are Hello 0, Stamp 1, Info 2 and Sample 2, with the new ones in green. Trace has only the field origin, with hops struck out. Trace is compressed with Zstd(9) for every host, even for the Client and Server of Library. Below it: fields merge, attributes replace, and the topmost layer wins. AdHocAgent logs every replacement, from Zstd to Zstd(9). Along the bottom are three badges. ": Library" extends a whole project. "_<X>" imports one connection or broadcasts an enum or constants set. "Modify<T>" edits an imported pack, enum, constants set or host.](docs/img/readme-reuse.svg)

| Mechanism | Declared as | What it does |
|:--|:--|:--|
| **extend** a project | `interface MyProject : Library` | takes in every host, connection, multiplexer, pack, enum and constants set of `Library` and of the projects it extends |
| **import** one declaration | `_<...>` in the base list of the project | adds one connection, or broadcasts an enum or a constants set to every host |
| **modify** an imported declaration | `class M : Modify<Target> { }` | edits the fields of a pack and replaces its attributes<br>removes members of an enum or a constants set<br>adds languages to a host<br>adds actors and states to a connection |

Imported hosts and packs keep their numbers and wire ids. Your project numbers its own hosts from 0, and your packs take the lowest
free wire id above the imported packs that they meet. AdHoc's own generator service extends
[`AdhocProtocol.cs`](AdhocProtocol.cs) in this way.

→ MANUAL: [Reusing descriptions](MANUAL.md#reusing-descriptions) · [Extending a project](MANUAL.md#extending-a-project) ·
[Modifying imported declarations: `Modify<>`](MANUAL.md#modifying-imported-declarations-modify)

### AdHocAgent: one command-line tool for every task

![The first argument of AdHocAgent selects the task. On the left, a terminal column shows six command lines, each with an arrow to its result. AdHocAgent with no arguments prints the help and writes the template MyProtocolDescription.cs. AdHocAgent followed by your volatile UUID stores PersonalVolatileUUID in AdHocAgent.toml. AdHocAgent .\MyProtocol.cs, drawn in blue, checks the description locally and uploads it, and the code goes to the received folder and is deployed. AdHocAgent .\MyProtocol.cs~ writes the impact report MyProtocol.changes.html and JSON for scripts. AdHocAgent .\MyProtocol.md deploys the received folder again after you edit the routes. AdHocAgent .\MyProtocol.cs? starts the AdHoc Observer, interactive diagrams at localhost:4321. Every result except the .cs one has a green "local" badge. A dashed boundary separates "your machine" from "network". The only lines that cross it join the .cs result to a yellow box: the generator, a cloud service. The description goes out, and the generated code comes back. Only the .cs task crosses this line, after the local check. A note at the bottom: AdHocAgent MyProtocol.cs accepts the file name with or without its folder. AdHocAgent knows a UUID by its form, and it reports a missing file. A small note: ADHOC_PARSE_ONLY=1 in CI checks a pull request with no upload.](docs/img/readme-agent-tasks.svg)

| Command | Task | Leaves your machine |
|:--|:--|:--|
| `AdHocAgent` | print the help and write the template `MyProtocolDescription.cs` | - |
| `AdHocAgent <your-volatile-uuid>` | store your personal volatile UUID in `AdHocAgent.toml` | - |
| `AdHocAgent .\MyProtocol.cs` | check the description, upload it, receive the generated code, deploy it | **the description**, after it passed the local check |
| `AdHocAgent .\MyProtocol.cs~` | the [impact report](#impact-report-which-hosts-an-edit-reaches) | - |
| `AdHocAgent .\MyProtocol.md` | deploy the received code again, after you change the routes | - |
| `AdHocAgent .\MyProtocol.cs?` | the [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | - |

In a pipeline, `ADHOC_PARSE_ONLY=1` validates a description and does not upload it. `NO_COLOR` removes the colors from the output.

→ Above: [Getting started](#getting-started) · MANUAL: [AdHocAgent](MANUAL.md#adhocagent) ·
[Running AdHocAgent in a pipeline](MANUAL.md#running-adhocagent-in-a-pipeline) · [UUID](MANUAL.md#uuid)

### Deployment: routes, smart merge, backups

After each generation, AdHocAgent deploys the received code as the deployment instructions file specifies. AdHocAgent writes this
Markdown file one time, and then you edit it:

- Put a route at the end of the line of each host.
- Put `⛔` on the hosts that you do not use.

Your code is in **injection points** of the generated files, and **smart merge** moves your code into each new version. If a
region disappears, the deployment stops before it writes anything. Before a deployment overwrites or deletes a file, AdHocAgent makes a
backup of it, with restore scripts.

![The regeneration loop, clockwise, in five numbered stations. 1: edit MyProtocol.cs, your description. 2: AdHocAgent .\MyProtocol.cs~ shows locally which hosts the edit reaches. 3: AdHocAgent .\MyProtocol.cs checks and uploads, and the generator generates. 4: deployment: routes from MyProtocol.md, processing steps such as formatters, smart merge into your files, backup and restore scripts. 5: build and run your project (gen, lib and your code), then go back to the edit. In the middle of the loop is one injection point of a generated file. It shows #region> Actor, your code, and #endregion> followed by the number of the entity Āÿÿ and .Actor. Its label says that the number of the entity is the key, so the injection point survives regeneration and renames. An edited generated block is kept, with a todo note if the generator changed it. A dashed line goes from the injection point to the smart merge step. A red callout under the deployment station: a region with your code is gone from the new file. The deployment stops before it writes and asks Remove it and go on? (y/N). A purple callout is joined to the backup step: the backup folder MyProtocol_5 with restore.bat, restore.ps1, restore.sh and .description, the source description. A legend of the colors: yours, local check, generator, deployment, backup, stop prompt.](docs/img/readme-regenerate-loop.svg)

> [!WARNING]
> Route each host to a folder that holds only generated code, for example a `protocol` folder beside your sources. Never route a
> host to a project root. A destination folder belongs to the generator. If this deployment does not write a file that an earlier
> deployment wrote in this folder, AdHocAgent makes a backup of it and deletes it. At the first deployment, this applies to each
> file in the folder.

<details>
<summary>How smart merge treats each block of an injection point</summary>

![One injection point across a deployment, in three columns: the received version, your file before, your file after. An untouched generated block is replaced by the new version from the generator. A block that you edited is kept, with a pencil mark in its tag. It also gets a todo note with the new version from the generator. A block that you deleted comes back after your last block. A block that the generator dropped and that holds your code stays, commented out, under a todo note. Your own lines between blocks pass unchanged. Below: a region whose id is gone from the received file leads to the orphaned code prompt Remove it and go on? (y/N).](docs/img/dev-25-smart-merge.svg)

</details>

→ MANUAL: [Deployment and smart merge](MANUAL.md#deployment-and-smart-merge) · [Smart merge](MANUAL.md#smart-merge) ·
[Injection points](MANUAL.md#injection-points) · [Automated backups and restoration](MANUAL.md#automated-backups-and-restoration)

### AdHoc Observer: the description as live diagrams

`AdHocAgent .\MyProtocol.cs?` draws the description as interactive diagrams in your browser at `http://localhost:4321/`. The
diagrams show:

- the hosts and the connections between them,
- the fields of every pack,
- the state machine of every connection.

The diagram follows your edits, opens your IDE at a declaration and keeps its layout when you rename entities. The Observer runs
on your machine: it uploads nothing and needs no volatile UUID. The full guide is [OBSERVER.md](OBSERVER.md).

![The AdHoc Observer at work. On the left are the description file MyProtocol.cs with its imports, and the command AdHocAgent .\MyProtocol.cs? with three green badges: local, nothing uploaded, no UUID. Below them, a note: the browser receives the parsed model, the same Project pack that the generator gets. A blue double arrow labeled "WebSocket - AdHoc packs" joins the command to a browser window at localhost:4321. An orange arrow from the file to the browser reads "save → redraw", and a blue arrow back to the file reads "open in your IDE". In the window is a sidebar with a search field, a collapsible tree of hosts, packs and connections, and a Save Diagram button. A canvas shows the hosts Vehicle and VehicleLegacy, generated in C#, and Fleet, generated in Java, as boxes that list their packs. The connections Telemetry and TelemetryLegacy join them. A pop-up "right-click a connection: its state machine" shows the state Start with a loop labeled "l: Position, Alarm". A pop-up "left-click a pack: its fields" lists Position: double lat, double lon, float speed. There is also a yellow sticker, "double-click the background". Three callouts are below. First: save the file, and the diagram follows. The page asks, AdHocAgent reads the files again, and the page shows parse errors. Second: jump to the source. Your IDE opens at the line and character, set by show_code_exe and show_code_args. Third, with a folder icon: the output folder keeps the layout and the stickers, keyed by entity numbers, so renames keep the layout.](docs/img/readme-observer.svg)

<details>
<summary>A screenshot of the AdHoc Observer</summary>

![Screenshot of the AdHoc Observer in a browser at localhost:4321. It shows a minimal description: the hosts Server, generated in TypeScript, and Client, generated in Java, drawn as boxes joined by their connection, named Channel. Each host lists the packs PacketToClient, PacketToServer and SharedPack. Arrows show whether the host sends the pack, receives it or both, annotated "transmittable", "receivable" and "transmittable and receivable". A pane on the right lists the packs.](https://github.com/AdHoc-Protocol/AdHoc-protocol/assets/29354319/acc420a1-b2bf-4579-9ee6-5336ad155d4f)

</details>

### Roles and rights: who may use a pack, an actor, an RPC

A family of roles is a `[Role]` enum:

- `Editor = Viewer` is senior to `Viewer`.
- `Auditor = Viewer - Editor` is never granted together with `Editor`.
- `Writers = Editor | Admin` is a named set.

You write rights in two places:

- on the roles: `[Can<Pack Set>]`,
- on what the rights guard: `[Role(Staff.Editor)]` on a pack, a Pack Set, an actor or an RPC method.

AdHocAgent writes the rights matrix into the numbers tables. The generated code checks a pack with one AND, before the pack is
parsed and before it is sent. Each refusal goes to the failure handler:

- A received pack that the roles do not allow resets the connection.
- A send that the roles do not allow does not occur, and `send` returns false.

A description that extends another description edits the roles with `[Modify<Staff>]`. Each host can override any check in an
injection point.

→ Recipe: [R23](#r23-roles-and-rights-who-may-use-what-on-one-host) · MANUAL: [Roles and rights](MANUAL.md#roles-and-rights)

### Network configurations: every way in, chosen per connection

A connection can run over:

- **Transports:** TCP, WebSocket and UDP.
- **Encryption:**
  - TLS 1.3 on the client and on the server,
  - Noise NK, IK, XX and KK, with the proved key of the peer,
  - a pack that is sealed and signed on its own.

  TLS, WebSocket frames and Noise work in place on the socket buffer, with no copy of the data.
- **Multiplex** under any of them.

Use TLS for a side that is not yours, where a certificate authority confirms the server. Use Noise when both ends are yours and
the key goes out with the client. Noise needs no certificates, and there is nothing to agree on when the connection starts.

A server makes the choice for each connection, by the address that the connection comes from. As a result, one port serves direct
clients with TLS and also a CDN that ended TLS itself. [R24](#r24-one-server-reached-through-cloudflare-and-directly) shows the
three lines. These configurations are the same in every language and on the wire, and a host that does not encrypt pays nothing for
encryption.

→ Recipe: [R24](#r24-one-server-reached-through-cloudflare-and-directly) ·
MANUAL: [Network configurations](MANUAL.md#network-configurations)

## When AdHoc is not the right tool

AdHoc is for systems with known peers. You deploy these peers and can list them, and the cost of each byte and each buffer is
important to you. For other systems, a plain text request/response design is often the better choice. If you know this early, you
save time.

![Where AdHoc fits, as two cards side by side. The left card is "AdHoc fits", with a check mark. Its items: peers that you deploy and can list (services, devices, apps, consoles). High message rates, where bytes and CPU are important. Large or live payloads (files, media, streams). Conversations with phases, with pushes from both sides. Middle tiers that must not read the data, but route or store it without the schema. One protocol in several languages (C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart, Python). The right card is "text request/response fits better", with a page icon. Its items: open public APIs, with clients that you will never meet. Peers that change independently, forever, with no limit on their generations. Traffic that people read by eye, or that generic intermediaries parse. Rare, small calls, where bytes are not important. A strip below the two cards: AdHoc keeps generations as separate hosts. This is correct for a known population of peers, but not for an ecosystem without limits.](docs/img/readme-fit.svg)

### Where AdHoc does not fit

- **Open ecosystems.** AdHoc does not change a pack in place: if you add a field at any position, you get a different pack. AdHoc
  keeps a frozen generation as a separate host. This works for devices that you shipped and for clients that you control. It does
  not work for a public API with clients that you will never meet and with no limit on their generations.
- **Traffic read by eye.** On the wire, a pack is its id and its fields by position, with no names, no tags and no length in
  front of it. Without the description, a captured packet has no meaning, and a generic proxy cannot examine it.
- **Rare, small calls.** Some systems make only a few small calls each minute. For them, the decrease in bytes, memory and parse
  time is too small to pay for a description, a generator and generated code.

### Limits of AdHoc today

| Limit | What it means for you |
|:--|:--|
| **TypeScript only dials** | A TypeScript host (for example, a browser dashboard) has no server side and no UDP transport, so it always opens the connection.<br>The other languages have listening ports and UDP (Dart has UDP only on `dart:io`). |
| **The generator is a cloud service** | To generate code, you need a network connection and a personal volatile UUID.<br>These operations run on your computer: the check of a description (`ADHOC_PARSE_ONLY=1`), the impact report and the redeployment.<br>On request, the same generator is also available as a device on your own network. |
| **Field order is the wire format** | If you change the order of two fields of the same type, or add a field, the protocol changes. Then you must regenerate both ends of the pack and deploy them together. |
| **`[ChaCha20]` conceals, it does not authenticate** | If a ciphertext is changed, the receiver does not detect it.<br>The encrypted transport authenticates each record, but separately on each physical connection. As a result, an end-to-end cipher through a relay prevents the relay from reading the data, but not from changing it.<br>For integrity, write `[Noise]` on the connection, or on the virtual connection for a tunnel through a relay. A MAC stage of your own also works. |
| **Guaranteed delivery has a cost** | The sender keeps a copy of each guaranteed pack until the receiver confirms it: in memory, then on disk, with a limit of 100 MB by default.<br>The guarantee lasts only as long as the session of the sender. If a sender crashes and loses its journal, the receiver must resynchronize. |
| **Handlers must not block** | Your handlers run on the receive loop and the transmit loop. A handler that blocks stops its whole direction, and also the other connections that share its threads. Give long work to a different thread. |
| **Relays never read** | A generated relay forwards bytes that it cannot read. A middle host that must measure, filter or transcode content must consume the stream with your code. AdHoc does not generate such a host. |
| **No built-in stages without an operating system** | `[Zstd]`, `[ChaCha20]`, `[Envelope]` and `[Noise]` use a native library that the runtime loads through the operating system. A host on a microcontroller with no operating system cannot use them.<br>On such a host, your code gives the transport. In Rust and C++, it also gives the memory allocator. A clock is necessary only for timeouts and deadlines. |

For the advantages and disadvantages of binary packs and text payloads, see
[Why a binary protocol, not HTTP](#why-a-binary-protocol-not-http).

→ MANUAL: [When separate generations fit](MANUAL.md#when-separate-generations-fit) ·
[Target languages of AdHoc](MANUAL.md#target-languages-of-adhoc) · [UDP connections](MANUAL.md#udp-connections) ·
[The order of fields is part of the wire format](MANUAL.md#the-order-of-fields-is-part-of-the-wire-format) ·
[Built-in stages - Zstd, ChaCha20, Envelope and Noise](MANUAL.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[Guaranteed delivery](MANUAL.md#guaranteed-delivery) ·
[Threads: the receive loop and the transmit loop](MANUAL.md#threads-the-receive-loop-and-the-transmit-loop) ·
[Choosing what the middle tier does](MANUAL.md#choosing-what-the-middle-tier-does)

## Learn more

### MANUAL.md, part by part

[MANUAL.md](MANUAL.md) is the full developer manual. It explains:

- how to write a description,
- what the generator makes from it,
- how the generated code operates at runtime.

It uses the same model and pipeline as this page.

![A map of MANUAL.md. At the top is the pipeline, as six boxes from left to right: description, AdHocAgent, generator, code per host, deployment, runtime. Each box has the numbers of the chapters that explain it. Description: 2 and 22. AdHocAgent: 23. Generator: 1 and 23. Code per host: 9. Deployment: 24. Runtime: 1, 12 and 26. Below is the model, as a stack of bands from the project down to the bytes. Each band has its chapters. Project: 2 description file, 19 numbers tables, 20 evolving, 21 reuse. Host: 9 hosts, languages. Connection: 10 connections, 13 sessions and UDP, 17 virtual connections, 18 multiplexing. Actor, state, branch: 11 actors, states, branches, 12 actor kinds, 25 roles and rights. Pack: 3 packs, 7 building packs, 8 Pack Sets, 16 trims. Field: 4 fields and types, 5 constants and enums. Bytes: 6 values to bytes, 14 streams, 15 transform chains, 27 encryption. On the right is a panel "start here". It shows 1 How AdHoc works and an arrow to Getting started, a separate guide, and then the part that you need. For reference, it shows 22 Attributes (the catalog), 1 Glossary of AdHoc terms and 23 every AdHocAgent option.](docs/img/readme-manual-map.svg)

| Part | Chapters | Read it for |
|:--|:--|:--|
| **I. Orientation** | [How AdHoc works](MANUAL.md#how-adhoc-works) · [Getting started](GETTING_STARTED.md) · [The description file](MANUAL.md#the-description-file) | the pipeline, the model, the runtime with one buffer per direction, the first run, a [glossary](MANUAL.md#glossary-of-adhoc-terms) |
| **II. Data** | [Packs](MANUAL.md#packs) · [Fields and types](MANUAL.md#fields-and-types) · [Constants and enums](MANUAL.md#constants-and-enums) · [How values become bytes](MANUAL.md#how-values-become-bytes) | what a pack can carry, and the exact bytes on the wire |
| **III. Composing data** | [Building packs from packs](MANUAL.md#building-packs-from-packs) · [Pack Sets](MANUAL.md#pack-sets) | shared fields, headers, selecting packs by name, tag and scope |
| **IV. Hosts** | [Hosts, languages, generated code](MANUAL.md#hosts-languages-generated-code) | languages, and generated objects or your own structures |
| **V. Conversations** | [Connections](MANUAL.md#connections) · [Actors, states, branches](MANUAL.md#actors-states-branches) · [Actor kinds and the actor at runtime](MANUAL.md#actor-kinds-and-the-actor-at-runtime) | state machines, RPC, timers, groups, threads |
| **VI. Delivery and transport** | [Sessions, guaranteed delivery, UDP](MANUAL.md#sessions-guaranteed-delivery-udp) · [Streams](MANUAL.md#streams) · [Transform chains](MANUAL.md#transform-chains) · [Trims](MANUAL.md#trims) · [Virtual connections and relays](MANUAL.md#virtual-connections-and-relays) · [Multiplexing](MANUAL.md#multiplexing) | delivery across lost sockets, payloads of any size, compression and encryption, stores, relays, shared ports |
| **VII. Identity, evolution, reuse** | [Numbers tables](MANUAL.md#numbers-tables) · [Evolving a protocol](MANUAL.md#evolving-a-protocol) · [Reusing descriptions](MANUAL.md#reusing-descriptions) | identities, generations, the impact report, extending projects |
| **VIII. Reference and tooling** | [Attributes](MANUAL.md#attributes) · [AdHocAgent](MANUAL.md#adhocagent) · [Deployment and smart merge](MANUAL.md#deployment-and-smart-merge) | every attribute, every command and option, deployment |
| **IX. Access control** | [Roles and rights](MANUAL.md#roles-and-rights) | roles, their rights, modifiers, the rights matrix, the generated checks |
| **X. Network** | [Network configurations](MANUAL.md#network-configurations) · [Encryption and authentication](MANUAL.md#encryption-and-authentication) | transports, connection setup, encryption and authentication |

**AI.md, for AI assistants.** [AI.md](AI.md) contains the facts of MANUAL.md in a compact form for AI models. If you use an AI
assistant with AdHoc, tell it to read AI.md. Its index lets the assistant read only the sections that it needs.

### Code, releases and forums

- [`AdhocProtocol.cs`](AdhocProtocol.cs): the protocol of AdHoc itself, as an AdHoc description. It contains the connection of
  AdHocAgent to the generator and the other connections of AdHocAgent. It is a real, full description that you can read.
- [`src/Meta.cs`](src/Meta.cs): the vocabulary of a description. It contains all interfaces and attributes that you can use.
- [Releases](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases): the downloads of AdHocAgent.
- [Sign-Up Discussion](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up): get your personal volatile UUID here.
- [Converters to AdHoc protocol](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol): they convert schemas in other
  languages into AdHoc descriptions. The full list is [in Getting started](#start-from-a-schema-you-already-have).
- Forums for questions and ideas: [AdHocAgent and general](https://github.com/AdHoc-Protocol/AdHoc-protocol/discussions) ·
  [TypeScript generator](https://github.com/AdHoc-Protocol/InTS/discussions) · [Java generator](https://github.com/AdHoc-Protocol/InJAVA/discussions) ·
  [C# generator](https://github.com/AdHoc-Protocol/InCS/discussions)
