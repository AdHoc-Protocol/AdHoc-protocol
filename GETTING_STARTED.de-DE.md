[English](GETTING_STARTED.md) | [简体中文](GETTING_STARTED.zh-CN.md) | [日本語](GETTING_STARTED.ja-JP.md) | [한국어](GETTING_STARTED.ko-KR.md) | Deutsch | [Français](GETTING_STARTED.fr-FR.md) | [Español](GETTING_STARTED.es-ES.md) | [Italiano](GETTING_STARTED.it-IT.md) · [README](README.de-DE.md) · [Handbuch](MANUAL.de-DE.md)

<a id="getting-started-with-adhoc"></a>
# Erste Schritte mit AdHoc

*Pipeline: **Beschreibung → AdHocAgent → Generator → Empfangsordner → Bereitstellung**. Diese Anleitung zeigt den ersten Durchlauf durch jeden Schritt.*

Diese Anleitung beginnt mit einem leeren Ordner und endet mit generiertem Code in Ihrem eigenen Projekt. Sie erledigen diese Aufgaben:

- die Werkzeuge installieren,
- Zugriff auf den Generator erhalten,
- die Vorlage erhalten,
- Ihr Protokoll verfassen,
- den Code generieren,
- den Code bereitstellen.

Jeder Schritt verweist auf das Kapitel mit den vollständigen Informationen.

![Die Schritte dieser Anleitung, die Sie ausführen oder erledigen, als U gezeichnet, mit denselben Nummern wie im Text. Die obere Reihe verläuft von links nach rechts. Schritt 2: Sie führen AdHocAgent mit Ihrer flüchtigen UUID dahinter aus, und AdHocAgent speichert die UUID als PersonalVolatileUUID in AdHocAgent.toml neben der ausführbaren Datei. Schritt 4: Im Ordner Ihres Beschreibungsprojekts führen Sie AdHocAgent ohne Argumente aus. AdHocAgent schreibt dort die Vorlage MyProtocolDescription.cs, aber nie über eine Datei mit diesem Namen. Schritt 5: Sie verfassen Ihr Protokoll, wenn Sie diese Datei in Ihrer IDE bearbeiten. Sie fügen Packs und ihre Felder, Hosts und ihre Sprachen, Verbindungen, Zustände und Zweige hinzu, und die IDE prüft den C#-Code während der Eingabe. Ein Pfeil führt an der rechten Seite nach unten zur unteren Reihe, die von rechts nach links verläuft. Schritt 6: Sie führen AdHocAgent MyProtocolDescription.cs aus, mit oder ohne den Ordner der Datei. AdHocAgent fügt der Beschreibung die Nummerntabellen hinzu und füllt den Empfangsordner MyProtocolDescription mit .description und den Hostordnern unter InCS, InJAVA und InTS. Dann schreibt AdHocAgent MyProtocolDescription.md und stoppt. Ein Hinweis unter diesem Schritt sagt, dass AdHocAgent eine UUID an ihrer Form erkennt und alle anderen Argumente als Dateien nimmt. Wenn eine Datei fehlt, teilt AdHocAgent Ihnen das mit. Schritt 7: In der .md-Datei fügen Sie eine Route zu /D:/Projects/server/protocol/ und das Verbotszeichen für die Hosts hinzu, die Sie nicht verwenden. Dann kopiert der Befehl AdHocAgent MyProtocolDescription.md gen, lib und LICENSE-GRANT.md des Hosts nach D:/Projects/server/protocol, in einen Ordner nur für generierten Code.](docs/img/dev-02-first-run.de-DE.svg)

<a id="what-you-need-for-adhoc"></a>
## Was Sie für AdHoc brauchen

| Was                               | Warum                                                                                     | Wo                                                                                                                                                                 |
|:----------------------------------|:------------------------------------------------------------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| .NET 10                           | AdHocAgent läuft auf .NET 10. Das SDK erstellt auch Ihr Beschreibungsprojekt.             | das .NET 10 SDK installieren                                                                                                                                       |
| eine C#-IDE                       | Sie prüft die Beschreibung während der Eingabe: Syntax, Typen, Verweise auf das AdHoc-Vokabular. | [Rider](https://www.jetbrains.com/rider/), [Visual Studio Code](https://code.visualstudio.com/), [Visual Studio](https://visualstudio.microsoft.com/vs/community/) |
| AdHocAgent                        | das Befehlszeilenprogramm, das prüft, hochlädt, empfängt und bereitstellt                 | [Releases](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)                                                                                              |
| `Meta.cs` oder `AdHocAgent.dll`   | das AdHoc-Vokabular für Ihre IDE (`Host`, `Connects<L, R>`, die Attribute)                | [`Meta.cs`](https://github.com/AdHoc-Protocol/AdHoc-protocol/blob/main/src/Meta.cs) oder die `AdHocAgent.dll` aus dem Release                                      |
| eine persönliche flüchtige UUID   | Sie gibt AdHocAgent Zugriff auf den Generator, der ein Cloud-Dienst ist.                  | die Registrierung unten                                                                                                                                            |

> [!NOTE]
> Auf Anfrage ist derselbe Generator auch als Gerät in Ihrem eigenen Netzwerk verfügbar. Mit diesem Gerät bleiben Ihre
> Beschreibungen und der generierte Code in Ihrem Netzwerk. Um das Gerät anzufragen, eröffnen Sie ein Issue in dem privaten
> Repository, das Sie in [Schritt 2](#step-2-get-your-personal-volatile-uuid) erhalten.

<a id="step-1-install-net-and-adhocagent"></a>
## Schritt 1: .NET und AdHocAgent installieren

1. Installieren Sie das .NET 10 SDK.
2. Besorgen Sie sich AdHocAgent. Verwenden Sie eine dieser drei Methoden:
   
   - mit einem Befehl installieren,
   - einen fertigen Build herunterladen,
   - selbst erstellen.
   
   **Mit einem Befehl installieren.** Unter Linux und macOS führen Sie Folgendes aus:
   
   ```shell
   curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash
   ```
   
   Unter Windows führen Sie in PowerShell Folgendes aus:
   
   ```powershell
   irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex
   ```
   
   Das Skript führt diese Schritte aus:
   
   - Es wählt den Build für Ihr System und Ihren Prozessor aus dem neuesten Release.
   - Es prüft den Build anhand der Datei `SHA256SUMS.txt` des Release.
   - Es fügt den Befehl `AdHocAgent` Ihrem PATH hinzu.
   
   Unter Linux und macOS kommt der Agent nach `~/.local/share/adhoc-agent` und der Befehl nach `~/.local/bin`. Unter Windows
   kommen beide nach `%LOCALAPPDATA%\Programs\AdHocAgent`. Um AdHocAgent zu aktualisieren, führen Sie denselben Befehl erneut aus.
   
   AdHocAgent legt seine Konfigurationsdatei `AdHocAgent.toml` neben seiner ausführbaren Datei ab. Die Datei entsteht, wenn
   AdHocAgent Ihre persönliche flüchtige UUID speichert. Eine Aktualisierung ändert diese Datei nicht, daher bleibt Ihre flüchtige
   UUID erhalten.
   
   Um zu ändern, was das Skript tut, setzen Sie diese Umgebungsvariablen, bevor Sie es ausführen:
   
   | Variable                 | Was sie ändert                                                      |
   |:-------------------------|:--------------------------------------------------------------------|
   | `ADHOC_VERSION`          | das zu installierende Release, zum Beispiel `v1.2.3` (standardmäßig das neueste Release) |
   | `ADHOC_INSTALL_DIR`      | den Ordner des Agenten                                              |
   | `ADHOC_BIN_DIR`          | Linux und macOS: den Ordner des Befehls `AdHocAgent`                |
   | `ADHOC_DOWNLOAD_URL`     | einen Spiegelserver, der die Release-Dateien enthält                |
   | `ADHOC_NO_MODIFY_PATH=1` | Windows: PATH nicht ändern                                          |
   
   **Einen fertigen Build herunterladen.** Die [Release-Seite](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases) enthält
   die neueste Version als Archiv für jedes System und jeden Prozessor: `AdHocAgent-<win|linux|osx>-<x64|arm64>.zip`, mit der
   Datei `SHA256SUMS.txt` neben den Archiven. Entpacken Sie das Archiv in einen eigenen Ordner, und führen Sie `AdHocAgent` aus
   diesem Ordner aus.
   
   **Selbst erstellen.** Das Repository enthält alles, was der Build braucht. Führen Sie Folgendes aus:
   
   ```shell
   git clone https://github.com/AdHoc-Protocol/AdHoc-protocol
   cd AdHoc-protocol
   dotnet publish AdHocAgent.csproj -c Release --use-current-runtime --self-contained false -o publish
   ```
   
   Der Build legt den Agenten im Ordner `publish` ab. Bei jedem Versions-Tag führt der Workflow des Repositorys denselben Build
   für jedes System aus und stellt die Ergebnisse auf die Release-Seite.
3. Wenn Sie keine C#-IDE haben, installieren Sie eine.

<a id="step-2-get-your-personal-volatile-uuid"></a>
## Schritt 2: Ihre persönliche flüchtige UUID erhalten

Der Generator läuft auf einem Server. AdHocAgent identifiziert Sie gegenüber diesem Server mit einer persönlichen flüchtigen UUID
statt mit einem Anmeldenamen und einem Passwort. Eine flüchtige UUID braucht keine interaktive Anmeldung, daher kann AdHocAgent
auch in einer Build-Pipeline laufen, in der keine Person anwesend ist.

1. Melden Sie sich bei GitHub an.
2. Schreiben Sie einen Beitrag in der [Diskussion Sign-Up](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up).
3. Warten Sie 2 bis 3 Minuten.

   Ihr Beitrag verschwindet, und eine Einladung zu Ihrem privaten Repository in der Organisation AdHoc-Protocol kommt an Ihre
   GitHub-E-Mail-Adresse.
4. Nehmen Sie die Einladung an.

   Das Repository öffnet sich und zeigt Ihre flüchtige UUID.
5. Führen Sie AdHocAgent einmal mit der flüchtigen UUID aus:
   
   ```shell
   AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f
   ```

AdHocAgent speichert die UUID als `PersonalVolatileUUID` in `AdHocAgent.toml`. Die UUID ist *flüchtig*: Der Server kann sie
während einer Generierung ersetzen, und AdHocAgent speichert dann die neue UUID in derselben Datei. Bewahren Sie diese Datei auf.
Wenn der Server eine flüchtige UUID nicht annimmt, lesen Sie [AdHocAgent](MANUAL.de-DE.md#adhocagent).

<a id="step-3-create-the-description-project"></a>
## Schritt 3: Beschreibungsprojekt erstellen

Eine Beschreibung ist eine C#-Quelldatei, und Ihre IDE prüft sie nur innerhalb eines C#-Projekts, das das AdHoc-Vokabular kennt.
Sie führen dieses Projekt nie aus: Es existiert nur für die IDE.

1. Erstellen Sie in Ihrer IDE ein C#-Projekt. Eine Klassenbibliothek genügt.
2. Fügen Sie dem Projekt mit den normalen Werkzeugen Ihrer IDE das Vokabular auf eine dieser zwei Arten hinzu:
	- [`Meta.cs`](https://github.com/AdHoc-Protocol/AdHoc-protocol/blob/main/src/Meta.cs) dem Projekt als vorhandene Datei
	  hinzufügen (oder als Link auf den Ort, an dem Sie die Datei aufbewahren),
	- einen Verweis auf die `AdHocAgent.dll` hinzufügen, die mit AdHocAgent geliefert wurde.

<details>
<summary>Dasselbe in der Projektdatei (für Skripte und KI-Werkzeuge)</summary>

Mit einem Link auf `Meta.cs` in einem Ordner neben dem Projekt:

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

Mit einem Verweis auf `AdHocAgent.dll`:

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

Das Vokabular verwendet generische Attribute, zum Beispiel `[l____________<PACKS>]`, die C# 11 oder höher brauchen. Ein Projekt
für .NET 7 oder höher hat bereits C# 11 oder höher.

> [!IMPORTANT]
> Geben Sie AdHocAgent nur Ihre Beschreibungsdateien. Geben Sie AdHocAgent nie `Meta.cs` oder eine Projektdatei `.csproj`, die
> `Meta.cs` kompiliert. AdHocAgent enthält das Vokabular bereits und kompiliert jede Datei, die er erhält, als Teil der
> Beschreibung. Wenn er `Meta.cs` erhält, prüft er `Meta.cs` als Teil der Beschreibung, und der Lauf stoppt mit einem Fehler zu
> den Namen in `Meta.cs`.

<a id="step-4-get-the-template"></a>
## Schritt 4: Vorlage erhalten

Führen Sie im Ordner Ihres Beschreibungsprojekts AdHocAgent ohne Argumente aus:

```shell
AdHocAgent
```

AdHocAgent führt diese Schritte aus:

1. Er zeigt seine Hilfe.
2. Er schreibt die Vorlage `MyProtocolDescription.cs` in den aktuellen Ordner.
3. Er wartet auf Enter.

Wenn bereits eine Datei mit diesem Namen existiert, behält AdHocAgent sie und schreibt die Vorlage nicht. Ein Projekt im SDK-Stil
schließt alle Dateien `.cs` in seinem Ordner ein, daher sieht die IDE die neue Datei sofort.

Die Vorlage ist die standardmäßige erste Beschreibung, und sie besteht die Prüfungen von AdHocAgent ohne Änderungen. Das ist ihr
Code, mit kürzeren Kommentaren als in der Vorlage:

```csharp
using org.unirail.Meta; // das AdHoc-Vokabular

namespace com.my.company // erforderlich
{
    public interface MyProject // das Projekt
    {
        enum Mood : byte { Calm, Happy, Angry } // ein Enum: 2 Bit auf der Leitung

        class Style // ein Value Pack: 8 Bit, als eine Ganzzahl gespeichert
        {
            Mood                 mood;
            bool                 bold;
            bool                 italic;
            [MinMax(0, 15)] byte color;  // 4 Bit
        }

        class Message // im Projekt deklariert: gemeinsam für alle Hosts
        {
            public const int MAX_TEXT = 1000;

            string?                author; // optional
            [D(+MAX_TEXT)] string  text;   // höchstens MAX_TEXT Zeichen
            Style                  style;  // ein Value Pack als Feld
            long                   time;
        }

        /// <see cref="InCS"/>   C#: konkreter Code
        /// <see cref="InJAVA"/> Java: konkreter Code
        /// <see cref="InTS"/>-  TypeScript: abstrakter Code
        struct Server : Host // ein Host
        {
            public class Welcome
            {
                [D(100)] Message[,,] recent; // bis zu 100 Nachrichten
            }

            public class Refused
            {
                string reason;
            }

            public class Online // ein Value Pack, das allein gesendet wird
            {
                [MinMax(0, 10_000)] ushort people; // ein deklarierter Bereich: 14 Bit
                [MinMax(0, 10_000)] ushort typing;
            }

            public class Accepted { }

            public class History
            {
                [D(100)] Message[,,] older;
            }
        }

        /// <see cref="InTS"/>   TypeScript: konkreter Code
        /// <see cref="InCS"/>-  C#: abstrakter Code
        /// <see cref="InJAVA"/> Java: konkreter Code
        struct Client : Host // ein Host
        {
            public class SignIn
            {
                [D(+32)] string name;
                string?         password;
            }

            public class SignOut{ } // ein leeres Pack

            public class FileOffer
            {
                [D(+255)]                      string name;
                [MinMax(1, FileData.MAX_SIZE)] int    size;
            }

            public class FileData
            {
                public const int MAX_SIZE = 1_000_000;

                [D(MAX_SIZE)] Binary[,] bytes; // rohe Bytes
            }

            public class HistoryRequest
            {
                long before;
            }
        }

        // Die Verbindung: Client ist der linke Host, Server der rechte Host.
        interface Chat : Connects<Client, Server>
        {
            // Actor0: die Zustände, direkt in der Verbindung geschrieben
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

            interface Upload : Actor // ein benannter Actor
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

            // eine RPC-Methode
            (L____________, Server.History) history(Client.HistoryRequest request);
        }
    }
}
```

Die Vorlage ist ein kleiner Chat:

- Ein `Client` meldet sich an.
- Der `Server` begrüßt ihn mit den letzten Nachrichten oder weist ihn ab.
- Dann sprechen beide Hosts miteinander, bis sich der `Client` abmeldet.
- Parallel zum Chat lädt der `Client` auf derselben Verbindung Dateien hoch (mehrere gleichzeitig) und fragt ältere Nachrichten
  an.

Die Teile der Vorlage funktionieren so:

- `using org.unirail.Meta;` fügt das Vokabular hinzu. Der Namespace ist notwendig: AdHocAgent nimmt kein Projekt außerhalb eines
  Namespace an. Das Projekt ist die Schnittstelle `MyProject` auf oberster Ebene. Siehe [Die Beschreibungsdatei](MANUAL.de-DE.md#the-description-file).
- `Message`, `Style` und das Enum `Mood` sind im Projekt deklariert, daher können alle Hosts sie verwenden. Jedes der anderen
  Packs ist in einem Host deklariert und gehört zu diesem Host. `SignOut` und `Accepted` sind leere Packs: Sie haben keine Felder.
  `FileOffer` erhält die Grenze seines Felds `size` aus der Konstante `FileData.MAX_SIZE`. Siehe [Packs](MANUAL.de-DE.md#packs),
  [Felder und Typen](MANUAL.de-DE.md#fields-and-types) und [Konstanten und Enums](MANUAL.de-DE.md#constants-and-enums).
- `Style` ist ein Value Pack: Alle seine Felder zusammen passen in 64 Bit (hier 8 Bit). Aus diesem Grund
  speichert der generierte Code es als eine Ganzzahl, ohne Objekt. Sie markieren es nicht als Value Pack, denn der Generator
  erkennt es an seinen Feldern. `Online` ist ebenfalls ein Value Pack, und es wird allein gesendet: seine Wire-ID und 4 Byte.
  Siehe [Value Packs](MANUAL.de-DE.md#value-packs).
- `Server` und `Client` sind Hosts. Jede Zeile des Dokumentationskommentars nennt mit einem Marker eine Sprache. Ein `-` direkt
  nach dem Marker ergibt *abstrakten* Code in dieser Sprache, ohne `-` ist der Code *konkret*. Das Ergebnis:
  - `Server` erhält abstraktes TypeScript, konkretes C# und konkretes Java,
  - `Client` erhält konkretes TypeScript, abstraktes C# und konkretes Java.
  
  Konkrete Packs sind Klassen, die ihre Werte enthalten. Abstrakte Packs sind Schnittstellen, die Ihre eigenen Typen implementieren.
  Siehe [Hosts, Sprachen, generierter Code](MANUAL.de-DE.md#hosts-languages-generated-code).
- `Chat` verbindet `Client`, seinen linken Host, mit `Server`, seinem rechten Host. Siehe [Verbindungen](MANUAL.de-DE.md#connections).
- `Start`, `Answer` und `Talk` sind die Zustände der Konversation. In einem Zweigattribut ist `l` der linke Host und `r` der
  rechte Host:
  - Ein Großbuchstabe bringt die Konversation in den Zustand, den der Zweig zuerst nennt. Zum Beispiel bringt `SignIn` sie von
    `Start` nach `Answer`, und `Close` beendet die Verbindung.
  - Ein Kleinbuchstabe hält die Konversation im selben Zustand. In `Talk` senden beide Seiten `Message` beliebig oft.
  
  Die Seite mit dem Großbuchstaben führt den Zustand: Nur diese Seite bringt die Konversation in einen anderen Zustand.
  `[ReceiveTimeout(10)]` an `Answer` bedeutet, dass der `Client` höchstens 10 Sekunden auf die Antwort wartet. Wenn in dieser Zeit
  keine Antwort kommt, schließt sich die Verbindung. Siehe [Actors, Zustände, Zweige](MANUAL.de-DE.md#actors-states-branches) und [Verbindungen](MANUAL.de-DE.md#connections).
- Diese drei Zustände gehören zu `Actor0`, der Konversation der Verbindung selbst, die im zuerst deklarierten Zustand beginnt.
  `Upload` ist ein benannter Actor: eine eigene Konversation parallel zu `Actor0`. Eine Verbindung kann bis zu 4 Actors `Upload`
  gleichzeitig ausführen. Der `Client` führt `Start` und `Sending`, und der `Server` führt `Offered`. `End` beendet nur diesen
  Upload, aber `Close` beendet die ganze Verbindung.
- `history` ist eine RPC-Methode: eine Anfrage und eine Antwort. Der Generator macht sie außerdem zu einem Actor,
  `Call → Reply → End`. Benannte Actors und RPC-Methoden warten nicht auf die Anmeldung in `Actor0`. Um sie bis zur Anmeldung
  geschlossen zu halten, stellen Sie sie unter eine Rolle. Siehe [Actor-Arten und der Actor zur Laufzeit](MANUAL.de-DE.md#actor-kinds-and-the-actor-at-runtime) und
  [Rollen und Rechte](MANUAL.de-DE.md#roles-and-rights).

Die Kommentare in der Vorlage erklären auch, wie Sie all das als Diagramm sehen: `AdHocAgent MyProtocolDescription.cs?` startet
den [Observer](OBSERVER.md) unter `http://localhost:4321/`.

<a id="step-5-compose-your-protocol"></a>
## Schritt 5: Ihr Protokoll verfassen

Die Vorlage ist ein Ausgangspunkt. Um Ihr eigenes Protokoll zu verfassen, bearbeiten Sie `MyProtocolDescription.cs` in Ihrer IDE:

1. Ändern Sie die Namen des Projekts und des Namespace.
2. Deklarieren Sie die Packs, die Ihre Programme einander senden, und deren Felder.
3. Deklarieren Sie die Hosts und die Sprachen jedes Hosts.
4. Deklarieren Sie die Verbindungen mit ihren Zuständen und Zweigen.

Die IDE prüft den C#-Code während der Eingabe: Syntax, Typen, Verweise auf das AdHoc-Vokabular. AdHocAgent prüft die AdHoc-Regeln
im nächsten Schritt.

Fügen Sie als erste Änderung dem `Client` ein neues Pack hinzu, und führen Sie es im Zweig von `Talk` auf:

```csharp
struct Client : Host
{
    // SignIn und SignOut unverändert

    public class Typing                 // ein neues Pack des Hosts Client
    {
        [MinMax(1, 100)] int room;      // ein Feld mit deklariertem Bereich
    }
}

// und im Zustand Talk von Chat:
[l____________<(Message, Client.Typing)>]
```

Ein Pack, das kein Zweig aufführt, wird nie allein gesendet. Daher wirkt ein neues Pack erst, wenn ein Zweig es nennt.

Diese Tabelle zeigt, was Sie deklarieren können und welches Kapitel es erklärt:

| Sie deklarieren                          | Kapitel                                                                                                                                                                                                                            |
|:-----------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Packs, ihre Felder und Feldtypen         | [Packs](MANUAL.de-DE.md#packs), [Felder und Typen](MANUAL.de-DE.md#fields-and-types)                                                                                                                                                           |
| Konstanten und Enums                     | [Konstanten und Enums](MANUAL.de-DE.md#constants-and-enums)                                                                                                                                                                              |
| Hosts und ihre Sprachen                  | [Hosts, Sprachen, generierter Code](MANUAL.de-DE.md#hosts-languages-generated-code)                                                                                                                                                      |
| Verbindungen, Actors, Zustände, Zweige   | [Verbindungen](MANUAL.de-DE.md#connections), [Actors, Zustände, Zweige](MANUAL.de-DE.md#actors-states-branches)                                                                                                                                |
| Sitzungen, Streams, Tunnel, gemeinsame Ports | [Sitzungen, garantierte Zustellung, UDP](MANUAL.de-DE.md#sessions-guaranteed-delivery-udp), [Streams](MANUAL.de-DE.md#streams), [Virtuelle Verbindungen und Relays](MANUAL.de-DE.md#virtual-connections-and-relays), [Multiplexing](MANUAL.de-DE.md#multiplexing) |

Die nächsten Schritte sind für jede Beschreibung gleich. Ihre Beispiele verwenden die Dateinamen der Vorlage.

<a id="step-6-generate-the-first-code"></a>
## Schritt 6: Ersten Code generieren

Führen Sie AdHocAgent mit der Beschreibungsdatei aus. Sie können die Datei mit ihrem Ordner oder ohne ihn angeben:

```shell
AdHocAgent MyProtocolDescription.cs
AdHocAgent .\MyProtocolDescription.cs        # dasselbe, mit dem Ordner
```

Ein vollständiger Pfad funktioniert ebenfalls.

AdHocAgent erkennt eine flüchtige UUID an ihrer Form, zum Beispiel `100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`, die ein Dateiname nie
hat. Wenn eine Datei nicht existiert, zeigt die Meldung von AdHocAgent ihren vollständigen Pfad.

Der Lauf führt diese Schritte aus:

1. AdHocAgent kompiliert die Beschreibung und prüft sie. Wenn AdHocAgent einen Fehler findet, stoppt der Lauf, und die Meldung
   zeigt die Datei, die Zeile und was zu korrigieren ist. AdHocAgent sendet nichts, bis die Beschreibung die Prüfung besteht.
2. AdHocAgent schreibt die Nummerntabellen in Ihre Beschreibungsdatei. Diese Tabellen enthalten die Identitätsnummern der Packs,
   Hosts, Verbindungen, Actors und Zustände. AdHocAgent schreibt außerdem kurze Markierungen `/*…*/` hinter die Zweige. Für die
   Vorlage beginnt Ihre Datei jetzt so (die Nummer des Projekts selbst ist für jedes Projekt anders):
   
   ```csharp
   namespace com.my.company // erforderlich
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
       public interface MyProject // das Projekt
   ```
   
   Die Zweige sehen jetzt so aus: `[l____________<Message>/*Ā*/]`. Die Dezimalspalte ist die Wire-ID jedes Packs. `Mood` und
   `Style` haben keine Wire-ID, weil sie nie allein gesendet werden. Diese Nummern identifizieren Ihre Entitäten. Halten Sie
   deshalb die geänderte Datei unter Versionskontrolle, und bearbeiten Sie nie die Nummern oder die Markierungen. Siehe
   [Nummerntabellen](MANUAL.de-DE.md#numbers-tables).
3. AdHocAgent lädt das Projekt hoch und zeigt den Fortschritt des Generators, der den Code auf dem Server generiert.
4. Die generierten Dateien kommen in den **Empfangsordner** `MyProtocolDescription`, der den Namen der Beschreibungsdatei trägt.
   AdHocAgent legt diesen Ordner im Ausgabeordner an: in dem Ordner, den das letzte Argument nennt, sonst im aktuellen Ordner. Zu
   Beginn jeder Generierung löscht AdHocAgent alle Dateien im Empfangsordner. Bearbeiten Sie deshalb nie Dateien in diesem Ordner.
5. Beim ersten Lauf existiert noch keine Anweisungsdatei für die Bereitstellung. AdHocAgent schreibt `MyProtocolDescription.md`
   neben den Empfangsordner, teilt Ihnen das mit und stoppt.

Informationen zum Prüfen einer Beschreibung ohne Hochladen und zu allen anderen Argumenten und Optionen finden Sie unter
[AdHocAgent](MANUAL.de-DE.md#adhocagent).

<a id="what-comes-back-from-the-generator"></a>
## Was der Generator zurückgibt

Für die Vorlage enthält der Ausgabeordner jetzt diese Hauptelemente:

```text
MyProtocolDescription.cs           Ihre Beschreibung mit ihren Nummerntabellen
MyProtocolDescription.md           die Anweisungen für die Bereitstellung, beim ersten Lauf geschrieben
MyProtocolDescription/             der Empfangsordner
├─ .description/                   eine Kopie der Beschreibungsdateien dieser Generierung
├─ InCS/
│  ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo.cs, Project.csproj
│  └─ Server/                      dasselbe für den Host Server
├─ InJAVA/
│  ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo/
│  └─ Server/
└─ InTS/
   ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo.ts, package.json, tsconfig.json
   └─ Server/
```

- `gen` ist der generierte Code des Hosts.
- `lib` ist die AdHoc-Laufzeitbibliothek.
- `demo` ist ein Grundgerüst des Hosts. Sie können es als Ausgangspunkt verwenden.

Den Zweck jedes Teils finden Sie unter [Was AdHoc für jeden Host generiert](MANUAL.de-DE.md#what-adhoc-generates-for-each-host).

<a id="step-7-deploy-the-first-code-into-your-project"></a>
## Schritt 7: Ersten Code in Ihrem Projekt bereitstellen

1. Öffnen Sie `MyProtocolDescription.md`.

   Die Datei listet die Sprachordner und in jedem davon die Hostordner auf. Ihr Schnellstart erklärt, wie Sie die Datei verwenden.
2. Um einen Host bereitzustellen, schreiben Sie eine **Route** an das Ende seiner Zeile. Eine Route ist ein Markdown-Link auf einen
   Ordner Ihres Projekts.
3. Setzen Sie `⛔` an das Ende der Zeile jedes Hosts, den Sie nicht verwenden:

```markdown
- 📁[InCS](/D:/Work/MyProtocolDescription/InCS)
	- 📁[Client](/D:/Work/MyProtocolDescription/InCS/Client) ⛔
	- 📁[Server](/D:/Work/MyProtocolDescription/InCS/Server) [](/D:/Projects/server/protocol/)
```

4. Stellen Sie die empfangenen Dateien bereit:

```shell
AdHocAgent .\MyProtocolDescription.md
```

AdHocAgent zeigt, was er tun wird. In zwei Fällen fragt AdHocAgent nach einem `y`, bevor er etwas schreibt:

- die Liste der empfangenen Dateien hat sich geändert,
- ein Ziel enthält Dateien, die AdHocAgent löschen wird.

Dann kommen die Ordner `gen` und `lib` und die Lizenzdatei des Hosts nach `D:\Projects\server\protocol\`.

5. Fügen Sie `protocol/gen` und `protocol/lib` den Quellordnern Ihres Builds hinzu.

Danach wird jede Generierung dieser Beschreibung mit denselben Routen bereitgestellt.

> [!WARNING]
> Richten Sie die Route jedes Hosts nur auf einen Ordner für generierten Code, zum Beispiel einen Ordner `protocol` neben Ihren
> Quellen. Richten Sie die Route nie auf den Stammordner eines Projekts. Ein Zielordner gehört dem Generator. Wenn die
> Bereitstellung eine Datei in diesem Ordner nicht schreibt, erstellt AdHocAgent eine Sicherungskopie der Datei und löscht sie dann.

Die Dienste von AdHoc selbst verwenden diese Struktur: Jeder Dienst hat einen Ordner `protocol`, der nur `gen`, `lib` und
`LICENSE-GRANT.md` enthält. Informationen zu diesen Themen finden Sie unter [Bereitstellung und intelligentes Zusammenführen](MANUAL.de-DE.md#deployment-and-smart-merge):

- wie Sie auch `demo` oder die Projektdateien bereitstellen,
- Routen mit Filtern,
- intelligentes Zusammenführen,
- Sicherungen.

<a id="where-to-go-next-with-adhoc"></a>
## Wie es mit AdHoc weitergeht

- Die Beschreibungsdatei (Projekte, die C#-Konstrukte, die Regeln für Namen): [Die Beschreibungsdatei](MANUAL.de-DE.md#the-description-file).
- Daten (Packs, Felder und ihre Typen, Konstanten, die Bytes auf der Leitung): [Packs](MANUAL.de-DE.md#packs),
  [Felder und Typen](MANUAL.de-DE.md#fields-and-types), [Konstanten und Enums](MANUAL.de-DE.md#constants-and-enums),
  [Wie Werte zu Bytes werden](MANUAL.de-DE.md#how-values-become-bytes).
- Hosts und ihre Sprachen: [Hosts, Sprachen, generierter Code](MANUAL.de-DE.md#hosts-languages-generated-code).
- Konversationen (Verbindungen, Actors, Zustände, Zweige): [Verbindungen](MANUAL.de-DE.md#connections),
  [Actors, Zustände, Zweige](MANUAL.de-DE.md#actors-states-branches).
- Alle Aufgaben und Optionen des Befehlszeilenprogramms: [AdHocAgent](MANUAL.de-DE.md#adhocagent).
