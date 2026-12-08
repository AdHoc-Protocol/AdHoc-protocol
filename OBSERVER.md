# AdHoc Observer - manual

The AdHoc Observer shows a protocol description as diagrams:

- the hosts and the connections between them,
- the fields of each pack,
- the states of each conversation.

The Observer shows what the generator will see. From each element, you can go to its line in the description.

This manual uses the description of AdHoc itself as the example: [AdhocProtocol.cs](AdhocProtocol.cs). It has the hosts `Server`,
`Agent`, `Observer` and `LayoutFile`, and the connections `Communication`, `SaveLayout` and `ObserverCommunication`.

For the description language, see [MANUAL](MANUAL.md). For an overview of AdHoc, see [README](README.md).

## Contents

1. [Starting the Observer](#starting-the-observer)
2. [The three views](#the-three-views)
3. [Hosts: who talks to whom](#hosts-who-talks-to-whom)
4. [Packs: what each message carries](#packs-what-each-message-carries)
5. [Connections: how each conversation goes](#connections-how-each-conversation-goes)
6. [Tooltips: the declaration under the pointer](#tooltips-the-declaration-under-the-pointer)
7. [Finding things: the sidebar and Ctrl+K](#finding-things-the-sidebar-and-ctrlk)
8. [Notes on the diagrams](#notes-on-the-diagrams)
9. [Layout: what is kept, and where](#layout-what-is-kept-and-where)
10. [Live updates and the jump to the source](#live-updates-and-the-jump-to-the-source)
11. [Reference: every gesture](#reference-every-gesture)

---

## Starting the Observer

Run AdHocAgent with the description, and put a `?` after its name:

```shell
AdHocAgent .\AdhocProtocol.cs?                       # Windows; ./AdhocProtocol.cs? elsewhere
AdHocAgent .\AdhocProtocol.cs? .\Library.cs .\work   # with imported files, and an output folder
```

Then open `http://localhost:4321/` in a browser.

The Observer runs only on your computer: AdHocAgent uploads nothing, and you do not need a volatile UUID. AdHocAgent answers only
the requests of its own page: open the page at `localhost:4321`, `127.0.0.1:4321` or `[::1]:4321`.

The shared layout and the notes go into the output folder: the folder in the command, or the current folder. See
[Layout](#layout-what-is-kept-and-where).

## The three views

| View | Opens | Shows |
|:--|:--|:--|
| Hosts | in the page itself | each host, the connections of the host, the actors of each connection, and the packs that the host sends and receives in each actor |
| Packs | in a separate window, when you click a pack | each pack with its fields, nested packs inside the pack where you declare them, an arrow from a field to the pack that the field holds |
| Connections | in a separate window, when you click a connection | each connection with its actors, the states of each actor, and the packs that move the actor from one state to a different state |

The Packs window and the Connections window are separate browser windows, so the first time, allow pop-ups for
`localhost:4321`. In all views, the sidebar (☰ at the top left), the search, the notes and the tooltips work in the same way.

## Hosts: who talks to whom

![The Hosts view of AdhocProtocol.cs. It shows the hosts Server (Java), Agent (C#), Observer (TypeScript) and LayoutFile (C#). The connections Communication, SaveLayout and ObserverCommunication join them. The Communication line of the Agent is unfolded down to its packs.](docs/img/observer/hosts.png)

You declare a host as a `struct` that implements `Host`, and the packs that you declare inside it belong to the host. The doc
comment above the host sets two things:

- the language in which the generator makes the code of the host,
- which packs of the host the generator makes with an implementation.

```csharp
/**
<see cref = 'InJAVA'/> The following packs of the `Server` host are fully implemented and generated in JAVA.
<see cref = 'Result'/>
<see cref = 'Progress'/>
...
<see cref = 'InJAVA'/>-- The remaining packs are generated in JAVA as abstract (without implementation).
*/
struct Server : Host{
    public class Invitation { }
    public class InvitationUpdate { ... }
    public class Info { ... }
    public class Result { ... }
    public class Progress { ... }
}
```

On the diagram, this host is the box with the name `Server`:

- **The box** has the color of the language of the host: Java amber, C# violet, TypeScript sky, C++ indigo, Rust tomato, Go cyan.
- **The language box** at the top of the box shows the language. The two marks below it are the defaults of the host:
  - The first mark shows whether the generator makes the packs of the host with an implementation (✅) or abstract (❌).
  - The second mark shows whether the packs get hash and equals.
  
  The `Server` shows ❌❌: the packs that the comment does not list are abstract. The `Observer` shows ✅✅: all its packs have an
  implementation.
- **The lines below the language box** make a tree, as in a file explorer:
  - The mark 🔗 is a connection of the host (`Communication`), 🛤 is a virtual connection through other hosts, and 🔀 is a
    multiplexed port with several connections.
  - Below a connection are its actors. The mark ⭐ is `Actor0`, which each connection has. The mark 🧵 is a stateful actor, ↔ is
    an RPC actor, and 🔒 is a singleton (functions only).
  - Below an actor are the packs that this host sends and receives in this actor, nested as you declare them. A gray name in
    a dotted frame (`Agent`, `Server`) is not a pack that is sent. It is a container: the host or the pack where you declare
    the packs below it.
- **A pack line** shows the direction of the pack and how the generator makes it:

  | Mark | Means |
  |:--|:--|
  | ◀ | this host sends the pack |
  | ▶ | this host receives it |
  | ◀ ▶ | both directions |
  | faded | not sent alone: it goes inside a pack that is sent alone (`Constants` and `Entity` go inside `Project`) |
  | ✅ / ❌ first | generated with an implementation / abstract: you write the implementation |
  | ✅ / ❌ second | hash and equals generated / not generated |
  | ⚡ | generated differently in the languages of this host: click one of its language boxes |
  | 🚩 | some fields have an implementation only in some hosts or languages |

- **▸ and ▾** fold and unfold a line: click the marker of a pack line, or anywhere on a connection line or an actor line.
  Double-click a host to unfold all its lines, and double-click it again to fold them.
- **The lines between hosts** are the connections. A thicker orange line goes to a multiplexed port. A dashed line is a virtual
  connection.

What you can do here:

- **Click a pack line.** The Packs window opens on that pack (see below). The connections that carry the pack become more
  visible, and the other connections fade.
- **Click a connection** (its line or its name). The Connections window opens on it, and in both of its hosts, the pack lines of
  other connections fade.
- **Click a language box** of a host that has several languages. The pack lines show their marks only for that language.
- **Drag** a host by any part of it. The Observer routes its connections again, and nothing else moves. The arrow keys move the
  selection by one pixel.

## Packs: what each message carries

![The Packs view of AdhocProtocol.cs. It shows the Project pack of the Agent with its nested packs Connection, Actor, State, Branch, Host, Pack, Field and Constant. Below it and on the right are LayoutFile, Item, Observer, Constants, Entity and the Server packs.](docs/img/observer/packs.png)

This code shows a part of the same `Server` host and `FileEntry`, which is declared at the project level:

```csharp
public class Result {
    string task;
    [SrcZip]
    FileEntry.List result;
    max_65_000_chars info;
}

public class Progress {
    [MinMax(0, 15)] byte what;
    [MinMax(0, 31)] byte lang;
    ...
    static string[] TEXT  = { "accepted", "generating code", ... };
    static string[] LANG  = { "C++", "Rust", "C#", "Java", "Go", "TS", "Swift", "C", "Dart", "Python" };
    static string[] LEVEL = { "none", "delivered code compiled", ... };
}

public class FileEntry {
    [D(+4096)] string path;
    [S(0x5_000_000)] Stream bytes;

    public class List {
        [D(0xFFFF)] FileEntry[,] files;
    }
}
```

This is the same code on the diagram:

![The Server packs Progress, Result, Info, InvitationUpdate and Invitation inside the Server box, and FileEntry with its nested List. An arrow goes from Result.result to List, and an arrow goes from List.files to FileEntry.](docs/img/observer/packs-server.png)

- **A pack is a box** with its name above it. If you declare a pack in a different pack or in a host, the box of the pack is
  inside that pack or host: `List` is inside `FileEntry`, and the `Server` packs are inside the `Server` box.
  Packs get colors like countries on a map. A pack never has the color of the box around it or of a box next to it. The color
  itself has no meaning and only helps you to tell neighbors apart.
- **A field is a chip** inside its pack. The border of the chip shows what kind of type the field has:

  | Border | Type |
  |:--|:--|
  | orange | a number or a bool (`what`, `lang`) |
  | teal | text: a string, char, date, binary or file (`task`, `info`) |
  | green | an enum or flags |
  | plum | a collection: map, set, stream |
  | indigo | another pack of the project (`result`) |

- **A constant is in italics**, without a border. `TEXT`, `LANG` and `LEVEL` belong to `Progress`, but they are not sent.
- **An arrow** goes from a field to the pack that the field holds: `Result.result` to `FileEntry.List`, `List.files` to
  `FileEntry`. If the type of a field is its own pack, the arrow has the accent color.
- **An empty pack** (`Invitation`) is a box with no chips.

What you can do here:

- **Select a pack.** Only the arrows of this pack stay on the diagram, so you can follow its links even in a view with many
  elements. To see all arrows again, click the empty canvas.
- **Drag a pack** by its name or by a field. The pack moves with all its contents, and the Observer routes again only the arrows
  of this pack.
- **Right-click the empty canvas** and select **Auto layout**. The Observer arranges the full view again.

  ![The menu of a right click on the empty canvas: Auto layout.](docs/img/observer/view-menu.png)

When the window opens on a pack, or moves to a pack that you selected, the pack glows for a short time. The glow helps you to
find it.

## Connections: how each conversation goes

This is the connection between the Agent and the Server, with its states (shortened):

```csharp
interface Communication : Connects<Agent, Server>{
    [TransmitTimeout(12)]
    [L____________ <VersionMatching, Agent.Version>]
    struct Start{ }

    [TransmitTimeout(1)]
    [____________R <Login, Server.Invitation>]
    [____________R <Close, Server.Info>]
    struct VersionMatching{ }

    [L____________ <LoginResponse, Agent.Login>]
    struct Login{ }

    [TransmitTimeout(12)]
    [____________R <TodoJobRequest, (Server.Invitation, Server.InvitationUpdate)>]
    [____________R <Close, Server.Info>]
    struct LoginResponse{ }

    [TransmitTimeout(2)]
    [L____________ <Project, Agent.Project>]
    struct TodoJobRequest{ }

    [ReceiveTimeout(120)]
    [____________R <Close, Info_Result>]
    [____________r <Server.Progress>]
    struct Project{ }
}
```

This is the same conversation in the Connections window:

![The Communication connection, Agent ⇄ Server. The Agent column is on the left, with Start, Login and TodoJobRequest. The Server column is on the right, with VersionMatching, LoginResponse and Project. Amber arrows come from the packs of the Agent, and blue arrows come from the packs of the Server.](docs/img/observer/connections-communication.png)

Read it as a sequence diagram that is folded into states. Time goes down.

- **The outer box** is the connection. It shows the name of the connection and, below the name, both hosts: `Agent ⇄ Server`.
  The left host is the same as in `Connects<Agent, Server>`. A ♻ mark with the wait time after it shows that the connection is
  resumable.
- **Inside the outer box is one box for each actor.** Here, there is only `Actor0` (⭐), and its states are the states declared
  in the connection itself. A named actor shows its kind (🧵, ↔, 🔒) and how many of its conversations can run at the same time:
  `one at a time`, `up to 24 at once`, `unlimited`, `per call`. Actors declared in one interface share one dashed frame with the
  name of the interface.
- **Two columns** have the names of their hosts at the top: the left host on the left and the right host on the right. A state
  is in the column of the side that leads it: the side whose packs move the conversation to the next state. `Start`, `Login`
  and `TodoJobRequest` belong to the Agent, and `VersionMatching`, `LoginResponse` and `Project` belong to the Server.
- **A state** shows its name, and its limits below the name:

  | Mark | Attribute | Means |
  |:--|:--|:--|
  | ▶ in a green box | | the initial state, where each conversation starts |
  | ⏳ 12s | `[TransmitTimeout(12)]` | in this state, a pack can take 12 s to go out. After this time, the connection closes. |
  | ⏱ 2m | `[ReceiveTimeout(120)]` | in this state, the peer can stay silent for 2 min. After this time, the connection closes. |
  | ⏰ | `[Deadline(…)]` | how long one conversation can stay in the state. After this time, that conversation ends. |
  | 💤 | `[Idle(…)]` | a conversation ends when no pack of this conversation comes from the peer for this time |
  | ♻ | `[Resumable(…)]` | if a peer loses the connection in this state, it can come back and continue from this state |

- **Below a state are its packs**, the branches. Packs from the left host are amber, and packs from the right host are blue.
  Several packs that go to the same state are in one frame (`Invitation`, `InvitationUpdate`).
- **An arrow** goes from a pack to the state that comes after the pack is sent, and it has the color of the sender. A dashed
  border means that the state does not change (`Progress`: the Server sends it any number of times while it works).
- **A red frame** ends something:
  - `⇛ ❌` after the name: the connection closes after the pack (`Info`, `Result`).
  - `⛔`: the actor ends, and the connection stays open.

What you can do here:

- **Hover over a state or a pack.** Its arrows become more visible and the rest of the actor fades, so you can read one step
  alone.
- **Click a pack.** The Packs window moves to the pack and makes it glow.
- **Drag** a state by its name or its frame. Drag a pack up or down to change the order of the branches of its state, or to the
  side to move the full state. The arrows move too.
- **Right-click the empty canvas** to get **Auto layout**.

## Tooltips: the declaration under the pointer

Put the pointer on a host, language box, connection, actor, state, pack or field for half a second. The tooltip shows:

- the doc comment and the declaration, as your IDE shows them (the Observer builds them again from the data that the generator
  receives),
- below them, the meaning of each mark on the element.

A state, with its branches:

![The tooltip of the state LoginResponse. It shows the doc comment of the state, then [TransmitTimeout(12)], both branches and struct LoginResponse { }. Then it shows which side leads the state, and the meaning of the ⏳ 12s mark. The rest of the actor is faded.](docs/img/observer/connections-hover.png)

A field, with its attributes and their cost on the wire:

![The tooltip of the field Progress.what. It shows the doc comment of the field and the declaration [MinMax(0, 15)] byte what. A note says that the field uses 4 bits of the bit field of the pack.](docs/img/observer/packs-tooltip.png)

A pack line in the Hosts view:

![The tooltip of the pack line Login in the Agent host. It shows the doc comment of the pack. It says that in C#, the generator makes the pack with an implementation and with hash and equals. It also gives the meaning of ◀ ✅ ✅.](docs/img/observer/hosts-tooltip.png)

## Finding things: the sidebar and Ctrl+K

**☰** opens the sidebar of a view.

![The sidebar of the Hosts view. It has a search field and a tree of the hosts, with the Agent unfolded to its connections. It also has the buttons Save shared, Reset to shared and ?. The Agent host glows on the diagram.](docs/img/observer/sidebar.png)

- **The search field** filters the tree while you type. You do not have to click it first: put the pointer over a diagram and
  start to type. The sidebar opens with the text that you typed.
- **The tree** lists the elements of the view:
  - in the Hosts view: hosts, connections, actors and packs,
  - in the Packs view: packs, fields and constants,
  - in the Connections view: connections, actors, states and branches,
  - in all views: the notes of the view.
  
  Click a line to move the view to its element. The view unfolds the lines that hide the element, and the element glows.
- **The switch** at the top right turns the dark theme on and off in all three windows at the same time.
- **Save shared**, **Reset to shared**: see [Layout](#layout-what-is-kept-and-where). **Auto layout** arranges the view again.
- **?** opens the legend of all marks on the diagrams.

**Ctrl+K** (Cmd+K on a Mac) opens a search for a name in the whole view. Use the arrow keys to move through the results, and
press Enter to go to the selected result:

![Go to…: the search for Info lists each Info pack of the Hosts view, with its location: Agent › Communication › Actor0 › Server, Server › Communication › Actor0 › Server, and more.](docs/img/observer/palette.png)

The view first zooms out to show where the element is. Then it zooms in, with the element in the center, and the element glows:

![After Go to Info in the Server host. The Communication line of the Server is unfolded down to its packs, the Info line glows, and the Communication connection is more visible.](docs/img/observer/glow.png)

## Notes on the diagrams

A note is a small rich-text page on a view. Use it for a remark for the team, a reminder or a picture.

**Double-click the empty canvas** of a view. A note appears there, and its editor opens:

![The note editor. The header has the name Login flow, a color button and ×. Below is a toolbar for headings, emphasis, fonts, colors, alignment, lists, pictures, tables and links. Then comes the text. At the bottom are the hint Ctrl+Enter saves · Esc closes, and the buttons Cancel and Save.](docs/img/observer/note-editor.png)

- **The name** is in the header. To change it, click it. The notes of one view have different names, and a new note gets the
  name `Note 1`, `Note 2` and so on.
- **🎨** gives a color to the note.
- **The text** can contain headings, lists, tables, links and pictures. You can paste or upload a picture, and the picture
  becomes a part of the note.
- **Save** or **Ctrl+Enter** keeps the text that you wrote, and **Cancel** discards it. **Esc**, **×** or a click next to the
  editor closes the editor. If the editor has changes that are not saved, it asks you first.

On the diagram, the note moves and zooms with the diagram:

![The note Login flow next to the Agent and Observer hosts, with its text and a list.](docs/img/observer/note.png)

- **Drag** the note by its header. To change its size, drag its lower right corner.
- **▾** folds the note to its name, and **▸** unfolds it. To see a folded note in full for a moment, hold the mouse button down
  on its header.
- **Double-click** the note to edit it again.
- **×** deletes the note, but the Observer asks you first.
- **Find the note** in the sidebar under 🏷️ Stickers, or with Ctrl+K. The view moves to the note, and the note glows.

When you click **Save shared**, the Observer keeps the notes in the `stickers/` folder of the output folder, one HTML file for each
note. If you close the browser before that, the notes stay in the `unsaved/stickers/` folder of the output folder. To get them back,
move them into the `stickers/` folder of the output folder.

## Layout: what is kept, and where

The first time, each view arranges itself. After that, each view opens as you left it.

- **Your layout:** your browser keeps it automatically and stores each move, fold, zoom and window size a short time after you
  make it.
- **Save shared** writes the layout and the notes of all views to the output folder. The layout goes into the file `layout`,
  and the notes go into `stickers/host_packs/`, `stickers/pack_fields/` and `stickers/connections/`. Commit these files with the
  description, so that everyone who opens the description sees the same diagrams.
- If `host_packs/`, `pack_fields/` or `connections/` in the output folder holds only notes, AdHocAgent moves that folder into
  `stickers/` one time.
- If the file `layout` is damaged, AdHocAgent shows a warning, and each view arranges itself. **Save shared** writes the file
  again.
- **Reset to shared** deletes your own layout and opens the shared layout again.
- **Auto layout** arranges the full view again, and the result becomes your layout. In all views, it is a button in the sidebar
  and an item in the menu of a right click on the empty canvas.

The Observer keeps the positions by the numbers of the entities, which do not change, and not by their names. For this reason,
a declaration keeps its position when you change its name or move it. If an entity is new after the last save of the layout,
the Observer puts it next to a related element, and nothing else moves.

## Live updates and the jump to the source

- **Save the description** in your IDE, and go back to the browser. The Observer asks AdHocAgent whether the description
  changed and, if it did, draws it again with your layout. If the description has a parse error, the page shows the error at
  the top.
- **Right-click** a host, connection, actor, state or pack, and your IDE opens at its declaration. To make this work, tell
  AdHocAgent in `AdHocAgent.toml` how to start your IDE. The file already has the lines of both editors below, as comments.
  Remove the `#` from the lines of your editor and correct the path:

  ```toml
  # VS Code
  show_code_exe  = "C:/Users/<you>/AppData/Local/Programs/Microsoft VS Code/Code.exe"
  show_code_args = "--goto <path to file>:<line number>:<char number>"

  # JetBrains IntelliJ IDEA (Rider and the other JetBrains IDEs take the same arguments)
  # show_code_exe  = "C:/Program Files/JetBrains/IntelliJ IDEA/bin/idea64.exe"
  # show_code_args = "--line <line number> <path to file>"
  ```

  In the arguments, AdHocAgent replaces `<path to file>`, `<line number>` and `<char number>` with the place of the declaration.

The Observer also has a dark theme:

![The Hosts view in the dark theme.](docs/img/observer/hosts-dark.png)

![The Communication connection in the dark theme.](docs/img/observer/connections-dark.png)

## Reference: every gesture

| Gesture | Where | Does |
|:--|:--|:--|
| click a pack line | Hosts | opens the Packs window on the pack. The connections that carry the pack become more visible. |
| click a connection (line or name) | Hosts | opens the Connections window on it |
| click a language box | Hosts | shows the pack marks for that language |
| click ▸ / ▾, a connection line or an actor line | Hosts | folds or unfolds the line |
| double-click a host or line | Hosts | unfolds all lines in it, or folds all of them |
| select a pack | Packs | shows only its arrows |
| hover over a state or pack | Connections | makes its arrows more visible and fades the rest of the actor |
| click a pack | Connections | moves the Packs window to the pack |
| drag | all views | moves the element. The Observer routes again only the lines of this element. |
| arrow keys | Hosts | move the selection by one pixel |
| hover, half a second | all views | shows the tooltip: doc comment, declaration, marks |
| right-click an element | all views | opens the declaration in your IDE |
| right-click the empty canvas | all views | Auto layout |
| double-click the empty canvas | all views | makes a new note |
| wheel / drag the empty canvas | all views | zoom / pan |
| Shift + drag | all views | selects the elements in the frame |
| type over a diagram | all views | opens the search with the text that you typed |
| Ctrl+K / Cmd+K | all views | Go to…: ↑ ↓ to select, Enter to go |
| Esc | dialogs, menus, note editor | closes. If the note editor has changes that are not saved, it asks you first. |
| Ctrl+Enter | note editor | saves the note |

![The legend of the symbols, which opens with ? in the sidebar.](docs/img/observer/legend.png)
