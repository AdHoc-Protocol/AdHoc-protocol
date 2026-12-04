English | [简体中文](GETTING_STARTED.zh-CN.md) | [日本語](GETTING_STARTED.ja-JP.md) | [한국어](GETTING_STARTED.ko-KR.md) | [Deutsch](GETTING_STARTED.de-DE.md) | [Français](GETTING_STARTED.fr-FR.md) | [Español](GETTING_STARTED.es-ES.md) | [Italiano](GETTING_STARTED.it-IT.md) · [README](README.md) · [Manual](MANUAL.md)

# Getting started with AdHoc

*Pipeline: **description → AdHocAgent → generator → received folder → deployment**. This guide shows the first pass through each step.*

This guide starts with an empty folder and ends with generated code in your own project. You do these tasks:

- install the tools,
- get access to the generator,
- get the template,
- compose your protocol,
- generate the code,
- deploy the code.

Each step links to the chapter with the full information.

![The steps of this guide that you run or do, drawn as a U, with the same numbers as in the text. The top row goes from left to right. Step 2: you run AdHocAgent with your volatile UUID after it, and AdHocAgent keeps the UUID as PersonalVolatileUUID in AdHocAgent.toml, near the executable. Step 4: in the folder of your description project, you run AdHocAgent with no arguments. It writes the template MyProtocolDescription.cs there, but never over a file with that name. Step 5: you compose your protocol when you edit that file in your IDE. You add packs and their fields, hosts and their languages, connections, states and branches, and the IDE checks the C# while you type. An arrow goes down the right side to the bottom row, which goes from right to left. Step 6: you run AdHocAgent MyProtocolDescription.cs, with or without the folder of the file. AdHocAgent adds the numbers tables to the description and fills the received folder MyProtocolDescription with .description and the host folders under InCS, InJAVA and InTS. Then it writes MyProtocolDescription.md and stops. A note below this step says that AdHocAgent knows a UUID by its form and takes all other arguments as files. If a file is missing, AdHocAgent tells you. Step 7: in the .md file, you add a route to /D:/Projects/server/protocol/ and the no-entry mark for the hosts that you do not use. Then the command AdHocAgent MyProtocolDescription.md copies gen, lib and LICENSE-GRANT.md of the host into D:/Projects/server/protocol, a folder only for generated code.](docs/img/dev-02-first-run.svg)

## What you need for AdHoc

| What                          | Why                                                                                    | Where                                                                                                                                                              |
|:------------------------------|:---------------------------------------------------------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| .NET 10                       | AdHocAgent runs on .NET 10. The SDK also builds your description project.             | install the .NET 10 SDK                                                                                                                                            |
| a C# IDE                      | It checks the description while you type: syntax, types, references to the AdHoc vocabulary. | [Rider](https://www.jetbrains.com/rider/), [Visual Studio Code](https://code.visualstudio.com/), [Visual Studio](https://visualstudio.microsoft.com/vs/community/) |
| AdHocAgent                    | the command-line utility that checks, uploads, receives and deploys                    | [releases](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)                                                                                              |
| `Meta.cs` or `AdHocAgent.dll` | the AdHoc vocabulary for your IDE (`Host`, `Connects<L, R>`, the attributes)           | [`Meta.cs`](https://github.com/AdHoc-Protocol/AdHoc-protocol/blob/main/src/Meta.cs), or the `AdHocAgent.dll` of the release                                        |
| a personal volatile UUID      | It gives AdHocAgent access to the generator, which is a cloud service.                | the sign-up below                                                                                                                                                  |

> [!NOTE]
> On request, the same generator is also available as a device on your own network. With this device, your descriptions and
> the generated code stay in your network. To ask for the device, open an issue in the private repository that you get in
> [Step 2](#step-2-get-your-personal-volatile-uuid).

## Step 1: install .NET and AdHocAgent

1. Install the .NET 10 SDK.
2. Get AdHocAgent. Use one of these three methods:
   
   - install it with one command,
   - download a ready build,
   - build it yourself.
   
   **Install with one command.** On Linux and macOS, run:
   
   ```shell
   curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash
   ```
   
   On Windows, run in PowerShell:
   
   ```powershell
   irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex
   ```
   
   The script does these steps:
   
   - It selects the build for your system and processor from the latest release.
   - It checks the build against the `SHA256SUMS.txt` file of the release.
   - It puts the `AdHocAgent` command on your PATH.
   
   On Linux and macOS, the agent goes to `~/.local/share/adhoc-agent`, and the command goes to `~/.local/bin`. On Windows, both
   go to `%LOCALAPPDATA%\Programs\AdHocAgent`. To update AdHocAgent, run the same command again.
   
   AdHocAgent keeps its configuration file, `AdHocAgent.toml`, near its executable. The file appears when AdHocAgent stores your
   personal volatile UUID. An update does not change this file, so your volatile UUID stays.
   
   To change what the script does, set these environment variables before you run it:
   
   | Variable                 | What it changes                                                     |
   |:-------------------------|:--------------------------------------------------------------------|
   | `ADHOC_VERSION`          | the release to install, for example `v1.2.3` (by default, the latest release) |
   | `ADHOC_INSTALL_DIR`      | the folder of the agent                                             |
   | `ADHOC_BIN_DIR`          | Linux and macOS: the folder of the `AdHocAgent` command             |
   | `ADHOC_DOWNLOAD_URL`     | a mirror that holds the release files                               |
   | `ADHOC_NO_MODIFY_PATH=1` | Windows: do not change PATH                                         |
   
   **Download a ready build.** The [releases page](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases) has the
   latest version as an archive for each system and processor: `AdHocAgent-<win|linux|osx>-<x64|arm64>.zip`, with the file
   `SHA256SUMS.txt` next to the archives. Unpack the archive into a separate folder, and run `AdHocAgent` from that folder.
   
   **Build it yourself.** The repository contains everything that the build needs. Run:
   
   ```shell
   git clone https://github.com/AdHoc-Protocol/AdHoc-protocol
   cd AdHoc-protocol
   dotnet publish AdHocAgent.csproj -c Release --use-current-runtime --self-contained false -o publish
   ```
   
   The build puts the agent into the `publish` folder. At each version tag, the workflow of the repository does the same build for
   each system and puts the results on the releases page.
3. If you do not have a C# IDE, install one.

## Step 2: get your personal volatile UUID

The generator runs on a server. AdHocAgent identifies you to this server with a personal volatile UUID instead of a login and a
password. A volatile UUID needs no interactive sign-in, so AdHocAgent can also run in a build pipeline where no person is present.

1. Sign in to GitHub.
2. Post a message in the [Sign-Up Discussion](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up).
3. Wait 2-3 minutes.

   Your post disappears, and an invitation to your private repository in the AdHoc-Protocol organization comes to your GitHub
   email.
4. Accept the invitation.

   The repository opens and shows your volatile UUID.
5. Run AdHocAgent one time with the volatile UUID:
   
   ```shell
   AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f
   ```

AdHocAgent stores the UUID as `PersonalVolatileUUID` in `AdHocAgent.toml`. The UUID is *volatile*: the server can replace it
during a generation, and AdHocAgent then saves the new UUID in the same file. Keep that file. If the server does not accept a
volatile UUID, see [AdHocAgent](MANUAL.md#adhocagent).

## Step 3: create the description project

A description is a C# source file, and your IDE checks it only inside a C# project that knows the AdHoc vocabulary. You never
run this project: it exists only for the IDE.

1. In your IDE, create a C# project. A class library is enough.
2. With the ordinary tools of your IDE, add the vocabulary to the project in one of these two ways:
	- add [`Meta.cs`](https://github.com/AdHoc-Protocol/AdHoc-protocol/blob/main/src/Meta.cs) to the project as an existing file
	  (or as a link to the place where you keep it),
	- add a reference to the `AdHocAgent.dll` that came with AdHocAgent.

<details>
<summary>The same in the project file (for scripts and AI tools)</summary>

With a link to `Meta.cs` in a folder near the project:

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

With a reference to `AdHocAgent.dll`:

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

The vocabulary uses generic attributes, for example `[l____________<PACKS>]`, which need C# 11 or later. A project for .NET 7
or later already has C# 11 or later.

> [!IMPORTANT]
> Give AdHocAgent only your description files. Never give it `Meta.cs` or a `.csproj` that compiles `Meta.cs`. AdHocAgent
> contains the vocabulary already and compiles each file that it gets as a part of the description. If it gets `Meta.cs`, it
> checks `Meta.cs` as a part of the description, and the run stops with an error about the names in `Meta.cs`.

## Step 4: get the template

In the folder of your description project, run AdHocAgent with no arguments:

```shell
AdHocAgent
```

AdHocAgent does these steps:

1. It shows its help.
2. It writes the template `MyProtocolDescription.cs` into the current folder.
3. It waits for Enter.

If a file with that name already exists, AdHocAgent keeps it and does not write the template. An SDK-style project includes all
`.cs` files in its folder, so the IDE sees the new file immediately.

The template is the standard first description, and it passes the checks of AdHocAgent without changes. This is its code, with
shorter comments than in the template:

```csharp
using org.unirail.Meta; // the AdHoc vocabulary

namespace com.my.company // required
{
    public interface MyProject // the project
    {
        enum Mood : byte { Calm, Happy, Angry } // an enum: 2 bits on the wire

        class Style // a Value Pack: 8 bits, kept as one integer
        {
            Mood                 mood;
            bool                 bold;
            bool                 italic;
            [MinMax(0, 15)] byte color;  // 4 bits
        }

        class Message // declared in the project: common to all hosts
        {
            public const int MAX_TEXT = 1000;

            string?                author; // optional
            [D(+MAX_TEXT)] string  text;   // at most MAX_TEXT characters
            Style                  style;  // a Value Pack as a field
            long                   time;
        }

        /// <see cref="InCS"/>   C#: concrete code
        /// <see cref="InJAVA"/> Java: concrete code
        /// <see cref="InTS"/>-  TypeScript: abstract code
        struct Server : Host // a host
        {
            public class Welcome
            {
                [D(100)] Message[,,] recent; // up to 100 messages
            }

            public class Refused
            {
                string reason;
            }

            public class Online // a Value Pack sent on its own
            {
                [MinMax(0, 10_000)] ushort people; // a declared range: 14 bits
                [MinMax(0, 10_000)] ushort typing;
            }

            public class Accepted { }

            public class History
            {
                [D(100)] Message[,,] older;
            }
        }

        /// <see cref="InTS"/>   TypeScript: concrete code
        /// <see cref="InCS"/>-  C#: abstract code
        /// <see cref="InJAVA"/> Java: concrete code
        struct Client : Host // a host
        {
            public class SignIn
            {
                [D(+32)] string name;
                string?         password;
            }

            public class SignOut{ } // an empty pack

            public class FileOffer
            {
                [D(+255)]                      string name;
                [MinMax(1, FileData.MAX_SIZE)] int    size;
            }

            public class FileData
            {
                public const int MAX_SIZE = 1_000_000;

                [D(MAX_SIZE)] Binary[,] bytes; // raw bytes
            }

            public class HistoryRequest
            {
                long before;
            }
        }

        // The connection: Client is the left host, Server the right host.
        interface Chat : Connects<Client, Server>
        {
            // Actor0: the states written right in the connection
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

            interface Upload : Actor // a named actor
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

            // an RPC method
            (L____________, Server.History) history(Client.HistoryRequest request);
        }
    }
}
```

The template is a small chat:

- A `Client` signs in.
- The `Server` welcomes it with the recent messages, or refuses it.
- Then both hosts talk until the `Client` signs out.
- In parallel with the chat, on the same connection, the `Client` uploads files (several at the same time) and asks for older
  messages.

The parts of the template work as follows:

- `using org.unirail.Meta;` adds the vocabulary. The namespace is necessary: AdHocAgent does not accept a project outside a
  namespace. The project is the top-level interface `MyProject`. See [The description file](MANUAL.md#the-description-file).
- `Message`, `Style` and the enum `Mood` are declared in the project, so all hosts can use them. Each of the other packs is
  declared in a host and belongs to that host. `SignOut` and `Accepted` are empty packs: they have no fields. `FileOffer` gets
  the limit of its `size` from the constant `FileData.MAX_SIZE`. See [Packs](MANUAL.md#packs),
  [Fields and types](MANUAL.md#fields-and-types) and [Constants and enums](MANUAL.md#constants-and-enums).
- `Style` is a Value Pack: all its fields together fit in 64 bits (here, 8 bits). For this reason, the generated code keeps it
  as one integer, with no object. You do not mark it as a Value Pack, because the generator knows it from its fields. `Online`
  is also a Value Pack, and it is sent alone: its wire id and 4 bytes. See [Value Packs](MANUAL.md#value-packs).
- `Server` and `Client` are hosts. Each doc comment line names a language with a marker. A `-` immediately after the marker
  gives *abstract* code in that language, and without it the code is *concrete*. As a result:
  - `Server` gets abstract TypeScript, concrete C# and concrete Java,
  - `Client` gets concrete TypeScript, abstract C# and concrete Java.
  
  Concrete packs are classes that hold their values. Abstract packs are interfaces that your own types implement.
  See [Hosts, languages, generated code](MANUAL.md#hosts-languages-generated-code).
- `Chat` connects `Client`, its left host, with `Server`, its right host. See [Connections](MANUAL.md#connections).
- `Start`, `Answer` and `Talk` are the states of the conversation. In a branch attribute, `l` is the left host and `r` is the
  right host:
  - A capital letter moves the conversation to the state that the branch names first. For example, `SignIn` moves it from
    `Start` to `Answer`, and `Close` ends the connection.
  - A small letter keeps the conversation in the same state. In `Talk`, both sides send `Message` any number of times.
  
  The side with the capital letter leads the state: only this side moves the conversation to a different state.
  `[ReceiveTimeout(10)]` on `Answer` means that the `Client` waits at most 10 seconds for the answer. If no answer comes in this
  time, the connection closes. See [Actors, states, branches](MANUAL.md#actors-states-branches) and [Connections](MANUAL.md#connections).
- These three states belong to `Actor0`, the conversation of the connection itself, which starts in the state declared first.
  `Upload` is a named actor: a separate conversation in parallel with `Actor0`. One connection can run up to 4 `Upload` actors at
  the same time. The `Client` leads `Start` and `Sending`, and the `Server` leads `Offered`. `End` ends only this upload, but
  `Close` ends the whole connection.
- `history` is an RPC method: one request and one reply. The generator also makes it an actor, `Call → Reply → End`.
  Named actors and RPC methods do not wait for the sign-in in `Actor0`. To keep them closed until the sign-in, put them under a
  role. See [Actor kinds and the actor at runtime](MANUAL.md#actor-kinds-and-the-actor-at-runtime) and
  [Roles and rights](MANUAL.md#roles-and-rights).

The comments in the template also explain how to see all of this as a diagram: `AdHocAgent MyProtocolDescription.cs?` starts the
[Observer](OBSERVER.md) at `http://localhost:4321/`.

## Step 5: compose your protocol

The template is a starting point. To compose your own protocol, edit `MyProtocolDescription.cs` in your IDE:

1. Change the names of the project and the namespace.
2. Declare the packs that your programs send to each other, and their fields.
3. Declare the hosts and the languages of each host.
4. Declare the connections, with their states and branches.

The IDE checks the C# while you type: syntax, types, references to the AdHoc vocabulary. AdHocAgent checks the AdHoc rules in the
next step.

As a first change, add a new pack to the `Client` and list it in the branch of `Talk`:

```csharp
struct Client : Host
{
    // SignIn and SignOut as they are

    public class Typing                 // a new pack of the Client host
    {
        [MinMax(1, 100)] int room;      // a field with a declared range
    }
}

// and in the state Talk of Chat:
[l____________<(Message, Client.Typing)>]
```

A pack that no branch lists is never sent alone, so a new pack has an effect only when a branch names it.

This table shows what you can declare and which chapter explains it:

| You declare                              | Chapter                                                                                                                                                                                                                            |
|:-----------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| packs, their fields and field types      | [Packs](MANUAL.md#packs), [Fields and types](MANUAL.md#fields-and-types)                                                                                                                                                           |
| constants and enums                      | [Constants and enums](MANUAL.md#constants-and-enums)                                                                                                                                                                               |
| hosts and their languages                | [Hosts, languages, generated code](MANUAL.md#hosts-languages-generated-code)                                                                                                                                                       |
| connections, actors, states, branches    | [Connections](MANUAL.md#connections), [Actors, states, branches](MANUAL.md#actors-states-branches)                                                                                                                                 |
| sessions, streams, tunnels, shared ports | [Sessions, guaranteed delivery, UDP](MANUAL.md#sessions-guaranteed-delivery-udp), [Streams](MANUAL.md#streams), [Virtual connections and relays](MANUAL.md#virtual-connections-and-relays), [Multiplexing](MANUAL.md#multiplexing) |

The next steps are the same for every description. Their examples use the file names of the template.

## Step 6: generate the first code

Run AdHocAgent with the description file. You can write the file with its folder or without it:

```shell
AdHocAgent MyProtocolDescription.cs
AdHocAgent .\MyProtocolDescription.cs        # the same, with the folder
```

A full path also works.

AdHocAgent knows a volatile UUID by its form, for example `100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`, which a file name never has.
If a file does not exist, the message of AdHocAgent shows its full path.

The run does these steps:

1. AdHocAgent compiles the description and checks it. If it finds an error, the run stops, and the message shows the file, the
   line and what to correct. AdHocAgent sends nothing until the description passes the check.
2. AdHocAgent writes the numbers tables into your description file. These tables hold the identity numbers of the packs, hosts,
   connections, actors and states. AdHocAgent also writes short `/*…*/` marks after the branches. For the template, your file now
   starts like this (the number of the project itself is different for each project):
   
   ```csharp
   namespace com.my.company // required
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
       public interface MyProject // the project
   ```
   
   The branches now look like `[l____________<Message>/*Ā*/]`. The decimal column is the wire id of each pack. `Mood` and
   `Style` have no wire id, because they are never sent alone. These numbers identify your entities, so keep the changed file
   under version control and never edit the numbers or the marks. See [Numbers tables](MANUAL.md#numbers-tables).
3. AdHocAgent uploads the project and shows the progress of the generator, which makes the code on the server.
4. The generated files come into the **received folder** `MyProtocolDescription`, which has the name of the description file.
   AdHocAgent makes this folder in the output folder: the folder that the last argument names, or else the current folder. At the start
   of each generation, AdHocAgent deletes all files in the received folder, so never edit files there.
5. On the first run, no deployment instructions file exists yet. AdHocAgent writes `MyProtocolDescription.md` near the received
   folder, tells you about it, and stops.

To check a description without an upload, and for all other arguments and options, see [AdHocAgent](MANUAL.md#adhocagent).

## What comes back from the generator

For the template, the output folder now contains these main items:

```text
MyProtocolDescription.cs           your description, with its numbers tables
MyProtocolDescription.md           the deployment instructions, written on the first run
MyProtocolDescription/             the received folder
├─ .description/                   a copy of the description files of this generation
├─ InCS/
│  ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo.cs, Project.csproj
│  └─ Server/                      the same for the Server host
├─ InJAVA/
│  ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo/
│  └─ Server/
└─ InTS/
   ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo.ts, package.json, tsconfig.json
   └─ Server/
```

- `gen` is the generated code of the host.
- `lib` is the AdHoc runtime library.
- `demo` is a skeleton of the host. You can use it as a starting point.

For the purpose of each part, see [What AdHoc generates for each host](MANUAL.md#what-adhoc-generates-for-each-host).

## Step 7: deploy the first code into your project

1. Open `MyProtocolDescription.md`.

   The file lists the language folders and the host folders in each of them. Its quick start explains how to use the file.
2. To deploy a host, write a **route** at the end of its line. A route is a Markdown link to a folder of your project.
3. At the end of the line of each host that you do not use, put `⛔`:

```markdown
- 📁[InCS](/D:/Work/MyProtocolDescription/InCS)
	- 📁[Client](/D:/Work/MyProtocolDescription/InCS/Client) ⛔
	- 📁[Server](/D:/Work/MyProtocolDescription/InCS/Server) [](/D:/Projects/server/protocol/)
```

4. Deploy the files that you received:

```shell
AdHocAgent .\MyProtocolDescription.md
```

AdHocAgent shows what it will do. In two cases, it asks for a `y` before it writes anything:

- the list of received files changed,
- a destination contains files that AdHocAgent will delete.

Then the `gen` and `lib` folders and the license file of the host go into `D:\Projects\server\protocol\`.

5. Add `protocol/gen` and `protocol/lib` to the source folders of your build.

After this, each generation of this description deploys with the same routes.

> [!WARNING]
> Route each host only to a folder for generated code, for example a `protocol` folder near your sources. Never route it to a
> project root. A destination folder belongs to the generator. If the deployment does not write a file in this folder,
> AdHocAgent makes a backup copy of the file and then deletes it.

The services of AdHoc itself use this layout: each service has a `protocol` folder that holds only `gen`, `lib` and
`LICENSE-GRANT.md`. For these topics, see [Deployment and smart merge](MANUAL.md#deployment-and-smart-merge):

- how to deploy a `demo` or the project files too,
- routes with filters,
- smart merge,
- backups.

## Where to go next with AdHoc

- The description file (projects, the C# constructs, the rules for names): [The description file](MANUAL.md#the-description-file).
- Data (packs, fields and their types, constants, the bytes on the wire): [Packs](MANUAL.md#packs),
  [Fields and types](MANUAL.md#fields-and-types), [Constants and enums](MANUAL.md#constants-and-enums),
  [How values become bytes](MANUAL.md#how-values-become-bytes).
- Hosts and their languages: [Hosts, languages, generated code](MANUAL.md#hosts-languages-generated-code).
- Conversations (connections, actors, states, branches): [Connections](MANUAL.md#connections),
  [Actors, states, branches](MANUAL.md#actors-states-branches).
- All tasks and options of the command-line utility: [AdHocAgent](MANUAL.md#adhocagent).
