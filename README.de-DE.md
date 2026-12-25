[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja-JP.md) | [한국어](README.ko-KR.md) | Deutsch | [Français](README.fr-FR.md) | [Español](README.es-ES.md) | [Italiano](README.it-IT.md) · [Handbuch](MANUAL.de-DE.md)

<a id="adhoc"></a>
# AdHoc

**Beschreiben Sie Ihr ganzes System in einer C#-Datei. AdHoc generiert den Netzwerkcode für Ihre Projekte in den Sprachen, die Sie auswählen.**

AdHoc ist ein Codegenerator für Binärprotokolle. Seine Beschreibung deklariert die Netzwerkschicht eines ganzen Systems, nicht
nur die Nachrichten. Der Shop unten hat einen Client in TypeScript und C#, einen Server in Java, eine Anmeldung, Bestellungen,
die nicht verloren gehen dürfen, und einen Ping.

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface Shop                                  // das Projekt: ein System
    {
        /// <see cref="InTS"/>
        /// <see cref="InCS"/>
        struct Client : Host                               // ein Programm, generiert in TypeScript und in C#
        {
            public class Login { string token; long session; } // session: zuerst 0, danach der Wert aus Welcome

            public class Order
            {
                long                  item;
                [MinMax(1, 100)] byte quantity;            // 100 Werte: 7 Bit auf der Leitung
                string                note;                // optional, wie jeder String
            }
        }

        /// <see cref="InJAVA"/>
        struct Server : Host                               // ein Programm, generiert in Java
        {
            public class Welcome  { long session; }        // die ID, die nach einem verlorenen Socket vorzuzeigen ist
            public class Accepted { long item; }
            public class Catalog  { [S(1_000_000_000), Zstd, ChaCha20] Stream photos; } // bis 1 GB, komprimiert, verschlüsselt
        }

        class Ping { long stamp; }
        class Pong { long stamp; }

        [Resumable(30 * 60)]                               // ein verlorener Client hat 30 Minuten, um zurückzukehren
        interface Link : Connects<Client, Server>          // die Verbindung: Client links, Server rechts
        {
            [L____________<Shopping, Client.Login>]        // Start: Der Client meldet sich an. Beide Seiten wechseln zu Shopping
            struct Start { }

            [l____________<Client.Order>]                  // Shopping: Bestellungen, beliebig viele. Der Zustand bleibt
            [____________r<(Server.Welcome, Server.Accepted, Server.Catalog)>] // der Server begrüßt, bestätigt, sendet Fotos
            struct Shopping { }

            (L____________, Pong) ping(Ping req);          // RPC: Der Client fragt, der Server antwortet

            interface Orders : Resumable<Client, Client.Order> { } // Bestellungen kommen einmal und in der richtigen Reihenfolge an, über verlorene Sockets hinweg
        }
    }
}
```

Jede Klasse in dieser Datei ist ein **Pack** (der AdHoc-Begriff für eine Nachricht), und jedes `struct ... : Host` ist ein
Programm. Aus dieser einen Datei generiert AdHoc:

- **Zwei Programme, drei Sprachen.** Sie erhalten `Client` in TypeScript und in C# sowie `Server` in Java. Jedes Programm erhält
  die Packs, den Code, der sie schreibt und liest, die Verbindung und ihre Konversation. AdHocAgent stellt den Code in Ihren
  Projekten bereit und behält bei jeder neuen Generierung den Code, den Sie in den neu generierten Dateien geschrieben haben.
- **Eine Konversation, die nicht aus der Reihenfolge geraten kann.** Beide Enden führen denselben generierten Zustandsautomaten
  aus. In `Start` kann nur der Client senden, und er kann nur `Login` senden. Wenn der aktuelle Zustand ein Pack nicht erlaubt,
  wird das Pack abgewiesen, bevor es gesendet wird.
- **Keine Feldnamen auf der Leitung.** Ein Pack `Order` ohne Notiz belegt 10 Byte nach seiner ID, ohne Feldnamen und ohne Tags.
  `quantity` hat 100 mögliche Werte und belegt deshalb 7 Bit. Ein Sensormesswert braucht als Textanfrage mit Antwort 162 Byte,
  in AdHoc aber nur 15 Byte ([Weniger Bytes auf der Leitung](#fewer-bytes-on-the-wire)).
- **Ein verlorener Socket, der keine Bestellungen verliert.** Die Sitzung wartet bis zu 30 Minuten, bis sich der Client erneut
  verbindet und anmeldet. Der Handler für `Login` auf dem Server ruft `reclaim` auf, und die Konversation geht in `Shopping`
  weiter. Jedes Pack `Order` erreicht den Server einmal und in der richtigen Reihenfolge, auch eine Bestellung, die unterwegs verloren ging.
- **Kein Byte-Array für die ganze Nachricht.** Der generierte Code schreibt jedes Pack direkt in den Sendepuffer des Sockets und
  liest es direkt aus dem Empfangspuffer, portionsweise. Keine Seite belegt Speicher für ein ganzes serialisiertes Pack. Daher
  kann ein Puffer von 256 Byte (die Mindestgröße) ein Pack beliebiger Größe übertragen. `Catalog.photos` nutzt die zwei festen
  Puffer der Verbindung, um bis zu 1 GB von Ihrer Quelle zu Ihrer Senke zu senden. Gleichzeitig gehen die Bestellungen des
  Clients weiter in die andere Richtung.
- **Komprimiert und verschlüsselt mit zwei Attributen.** `[Zstd, ChaCha20]` setzt zwei Stufen auf die Fotos: Zstd komprimiert
  die Bytes, und danach verschlüsselt ChaCha20 sie portionsweise, während sie durch den Puffer gehen. Der Empfänger führt beide
  Stufen in umgekehrter Reihenfolge aus. Die Chiffre nimmt ihren Schlüssel aus dem Schlüsselbund der Sitzung, und Ihr Code fügt
  im Voraus auf beiden Seiten denselben Schlüssel hinzu. ChaCha20 allein authentifiziert die Bytes nicht, deshalb setzen Sie für
  authentifizierte Records `[Noise]` statt `[ChaCha20]` auf die Verbindung. Wenn Sie `[Zstd]` auf ein kurzes Pack wie
  `Order` setzen, das höchstens 787 Byte groß ist, entfernt AdHocAgent die Komprimierungsstufe mit einer Warnung. Bei einem so
  kurzen Pack erhöht die Komprimierung nur die Kosten.
- **Aufrufe neben der Konversation.** `ping` deklariert eine Anfrage und ihre Antwort in einer Zeile. Jeder Aufruf läuft als
  eigener Actor, daher können viele Aufrufe gleichzeitig laufen. Jedes Pack `Pong` geht an den Code, der die Anfrage gesendet
  hat.

Die Beschreibung deklariert nur, was jede Seite sendet, und jede Seite empfängt, was die andere Seite senden kann. Ihr Code legt
fest, was ein empfangenes Pack bedeutet und was startet, wenn die Konversation einen Zustand betritt. AdHoc generiert den
gesamten Code, der die Bytes bewegt.

Jede dieser Funktionen braucht nur eine zusätzliche Zeile in der Beschreibung:

- UDP mit garantierten Packs,
- Relays, die nicht lesen können, was sie transportieren,
- Datenspeicher, die Bytes aufbewahren, die sie nie parsen,
- ein Port für viele Dienste.

Siehe [Der Code, den Sie nicht mehr schreiben](#the-code-you-no-longer-write).

AdHocAgent prüft die Beschreibungsdateien, die Sie angeben, und sendet nichts, bis die Beschreibung keine Fehler mehr hat. Der
Generator ist ein Clouddienst, der den Code jedes Programms in jeder Sprache schreibt, die die Beschreibung für dieses Programm
auswählt. Die Sprachen sind C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart und Python. Auf Anfrage erhalten Sie denselben
Generator auch als Gerät für Ihr eigenes Netzwerk. Dann bleiben Ihre Beschreibungen und der generierte Code in Ihrem Netzwerk.

**Auf dieser Seite:** [Wo Sie beginnen](#where-to-start) · [Erste Schritte](#getting-started) ·
[Welche Probleme AdHoc löst](#what-adhoc-solves) · [Wie AdHoc aufgebaut ist](#how-adhoc-is-organized) ·
[Warum ein Binärprotokoll und nicht HTTP](#why-a-binary-protocol-not-http) · [Packs, die fast nichts kosten](#packs-that-cost-almost-nothing) ·
[Virtuelle Verbindungen](#virtual-connections-through-hosts-that-cannot-read) · [Warum Code aus einer Beschreibung generieren](#why-generate-code-from-a-description) ·
[Fertige Lösungen](#ready-solutions) · [Funktionen](#capabilities) · [Wann AdHoc nicht das richtige Werkzeug ist](#when-adhoc-is-not-the-right-tool) ·
[Weitere Informationen](#learn-more)

**Das vollständige Handbuch:** [MANUAL.md](MANUAL.de-DE.md). Es erklärt, wie Sie eine Beschreibung schreiben, was der Generator
daraus macht und wie der generierte Code zur Laufzeit arbeitet.

<a id="where-to-start"></a>
## Wo Sie beginnen

*Vier Wege zum Einstieg, je nach Ihrer Erfahrung*

<details>
<summary>Neu in der Netzwerkprogrammierung</summary>

Sie beschreiben, was Ihre Programme einander senden: C#-Klassen deklarieren die Packs, und Attribute deklarieren, wer was wann
sendet. Sie schreiben nie eine Socketschleife, einen Parser oder Code für das Neuverbinden, sondern nur, was Ihr Programm mit den
empfangenen Daten macht. [Erste Schritte](#getting-started) weiter unten führt Sie in fünf Schritten von einem leeren Ordner zu
generiertem Code. Danach erklärt [Wie AdHoc aufgebaut ist](#how-adhoc-is-organized) das Ergebnis mit drei Bildern und geht den
Shop von oben Zeile für Zeile durch.

</details>

<details>
<summary>Sie haben Netzwerkcode bisher von Hand geschrieben</summary>

Sie kennen Serialisierer für jede Sprache, einen Dispatch-`switch`, Anfrage-IDs, Warteschlangen für Neuverbinden und erneutes
Senden, die Aufteilung in Chunks und einen Router vor dem Port. [Der Code, den Sie nicht mehr schreiben](#the-code-you-no-longer-write)
zeigt die Zeile, die jeden Teil ersetzt.
[Die Laufzeit](#the-runtime-generated-code-on-two-buffers-per-connection) zeigt, wie der generierte Code läuft: zwei feste Puffer
je Verbindung und ein Ereignis nach dem anderen in jeder Richtung. [Warum ein Binärprotokoll und nicht HTTP](#why-a-binary-protocol-not-http)
vergleicht die Bytes mit einem Textprotokoll. [Wann AdHoc nicht das richtige Werkzeug ist](#when-adhoc-is-not-the-right-tool)
nennt, was AdHoc nicht tut.

</details>

<details>
<summary>Sie schreiben Firmware für Mikrocontroller</summary>

Ein Host in C, C++ oder Rust läuft auf einem Mikrocontroller, auch ohne Betriebssystem. Er übernimmt nur den Serialisierungskern
der Laufzeitbibliothek, und der Netzwerkteil bleibt draußen. Sie erhalten die Packs, die Konversation mit ihren Zuständen sowie
die Rollen und Rechte über Ihren eigenen UART-, Funk- oder Netzwerkstack. Ein Host erhält nur Code für das, was seine
Beschreibung nutzt: Zum Beispiel hat ein Pack ohne String-Feld keinen String-Code.
[Hosts auf Mikrocontrollern](MANUAL.de-DE.md#hosts-on-microcontrollers) erklärt die Buildeinstellungen, Ihren eigenen Transport
und die Codegröße. [Serielle Strecken](#serial-links-framing-that-recovers-after-a-damaged-byte) zeigt das Framing, das sich nach
einem beschädigten Byte erholt.

</details>

<details>
<summary>Sie nutzen Protocol Buffers, Avro, OpenAPI oder ein ähnliches Schema</summary>

Schreiben Sie Ihre Nachrichten nicht neu.
[Ein Konverter](#start-from-a-schema-you-already-have) macht aus Ihrem Schema eine AdHoc-Beschreibung, mit der Sie beginnen
können. Es gibt Konverter für diese Formate: OpenAPI und Swagger, Protocol Buffers und gRPC, Thrift, Avro, FlatBuffers, ASN.1,
FIX, ROS 2, MAVLink, DSDL, CRSF/MSP, CAN DBC, Matter und LwM2M.

</details>

AdHoc erweitert diese Formate nicht, und es ist auch kein weiteres Format derselben Art. Ein Nachrichtenschema beschreibt nur die
Nachrichten. Alle anderen Operationen mit einer Nachricht, vor und nach ihrer Kodierung, bleiben in Ihrem Code oder in einem
anderen Framework. Eine AdHoc-Beschreibung deklariert auch diese Operationen, und der Generator schreibt ihren Code:

| | Ein Nachrichtenschema | Eine AdHoc-Beschreibung |
|:--|:--|:--|
| **Was sie beschreibt** | die Nachrichten und die Aufrufe, die sie transportieren | das ganze System: die Nachrichten, die Programme und ihre Sprachen, die Verbindungen zwischen ihnen, die Konversation auf jeder Verbindung, die Zustellungsregeln |
| **Was generiert wird** | die Kodierung jeder Nachricht und Aufruf-Stubs | die Netzwerkschicht jedes Programms: Transport, Dispatch, der Zustandsautomat der Konversation, Sitzungen, garantierte Zustellung, Streams, Komprimierung und Verschlüsselung, Relays, gemeinsame Ports.<br>AdHocAgent stellt diesen Code in Ihren Projekten bereit und behält Ihren Code. |
| **Die Reihenfolge der Nachrichten** | nicht Teil des Schemas | ein generierter Zustandsautomat für beide Enden. Eine Nachricht außer der Reihe wird abgewiesen, bevor sie gesendet wird. |
| **Eine verlorene Verbindung** | nicht Teil des Schemas | Die Sitzung wartet und geht dann weiter. Die Packs, die Sie auswählen, kommen einmal und in der richtigen Reihenfolge an. |
| **Auf der Leitung** | vom Format festgelegt: Felder mit Tags, Text oder ein Schema, das der Leser haben muss | nur Werte, jeder in den Bits, die sein deklarierter Bereich braucht |
| **Speicher für eine Nachricht** | die ganze Nachricht, vor dem Senden in ein Byte-Array serialisiert und vor dem Dekodieren vollständig gesammelt | keiner für die serialisierte Nachricht. Ein Pack wird in den Puffer des Sockets geschrieben und portionsweise aus ihm gelesen, über einen Puffer von nur 256 Byte. |
| **Eine neue Version** | die Nachrichten ändern sich an Ort und Stelle | Eine neue Generation ist ein neuer Host. Der alte Host behält sein Protokoll, und beide Hosts können einen Port nutzen. |

Die Zeile zum Speicher ist so wichtig wie die Zeile zur Leitung. Bei Protocol Buffers und ähnlichen Formaten liegt eine Nachricht
auf ihrem Weg zweimal im Speicher. Eine Kopie ist das Objekt, die andere ist das ganze Byte-Array, in das das Objekt serialisiert
oder aus dem es geparst wird. In AdHoc existiert nur das Pack-Objekt, und seine Bytes gehen portionsweise durch den Socketpuffer
([Die Laufzeit](#the-runtime-generated-code-on-two-buffers-per-connection)). Wenn das Pack aus
[Ihren eigenen Strukturen](#packs-without-implementation-straight-into-your-own-structures) liest, gibt es überhaupt kein
Pack-Objekt.

Da ein Nachrichtenschema nur die Nachrichten deklariert, ist ein konvertiertes Schema nur ein Anfang. Seine Nachrichten werden
zu Packs. Danach fügen Sie hinzu, was das Quellschema nicht deklarieren kann: die Hosts und ihre Sprachen, die Verbindungen, die
Zustände jeder Konversation, Sitzungen und Transformationsketten.

Die letzte Zeile der Tabelle ist auch eine Grenze: AdHoc ändert ein Pack nicht an Ort und Stelle. Eine neue Version ist ein
neuer Host, und das funktioniert nur für Clients, die Sie kennen. Wenn Clients, die Sie nicht kennen, weiter funktionieren
müssen, während sich die Nachrichten ändern, lesen Sie [Wann AdHoc nicht das richtige Werkzeug ist](#when-adhoc-is-not-the-right-tool).

<a id="getting-started"></a>
## Erste Schritte

Diese fünf Schritte führen Sie von einem leeren Ordner zu generiertem Code in Ihrem eigenen Projekt. Jeder Schritt verweist auf
die Schritte der Anleitung `GETTING_STARTED.md`, die ihn vollständig erklären, und das Bild verwendet die Schrittnummern dieser
Anleitung.

![Der erste Lauf als U aus nummerierten Schritten. Die obere Reihe verläuft von links nach rechts. Schritt 2: Der Befehl AdHocAgent mit Ihrer flüchtigen UUID speichert die UUID als PersonalVolatileUUID in AdHocAgent.toml, neben der ausführbaren Datei. Schritt 4: Sie führen AdHocAgent ohne Argumente im Ordner Ihres Beschreibungsprojekts aus. Er schreibt die Vorlage MyProtocolDescription.cs in diesen Ordner, aber nie über eine Datei mit diesem Namen. Schritt 5: Sie verfassen Ihr Protokoll. Sie bearbeiten diese Datei in Ihrer IDE: Packs und ihre Felder, Hosts und ihre Sprachen, Verbindungen, Zustände und Zweige. Die IDE prüft den C#-Code während der Eingabe. Ein Pfeil führt an der rechten Seite hinab zur unteren Reihe, die von rechts nach links verläuft. Schritt 6: AdHocAgent MyProtocolDescription.cs (mit oder ohne den Ordner der Datei) fügt der Beschreibung die Nummerntabellen hinzu. Er füllt den Empfangsordner MyProtocolDescription mit .description und mit den Hostordnern in InCS, InJAVA und InTS. Dann schreibt er MyProtocolDescription.md und beendet sich. Eine Notiz besagt, dass AdHocAgent ein Argument in Form einer UUID als UUID liest und jedes andere Argument als Datei. AdHocAgent meldet eine fehlende Datei. Schritt 7: Sie fügen eine Route zu {projects}/server/protocol/ und das Verbotszeichen für die Hosts hinzu, die Sie nicht nutzen. Dann kopiert AdHocAgent MyProtocolDescription.md gen, lib und LICENSE-GRANT.md des Hosts in diesen Ordner. Dieser Ordner ist nur für generierten Code.](docs/img/dev-02-first-run.de-DE.svg)

1. **Installieren.** Installieren Sie das .NET 10 SDK und eine C#-IDE. Installieren Sie dann AdHocAgent mit einem Befehl:
   - unter Linux und macOS: `curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash`
   - unter Windows, in PowerShell: `irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex`

   Sie können auch einen fertigen Build von der [Release-Seite](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)
   herunterladen oder AdHocAgent aus diesem Repository erstellen.
   → [Schritt 1](GETTING_STARTED.de-DE.md#step-1-install-net-and-adhocagent)
2. **Persönliche flüchtige UUID erhalten.** Schreiben Sie eine Nachricht in der
   [Sign-Up-Diskussion](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up). Danach kommt an Ihre
   GitHub-E-Mail-Adresse eine Einladung zu Ihrem privaten Repository, und das Repository zeigt Ihre flüchtige UUID. Speichern Sie
   die UUID einmal: `AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`. → [Schritt 2](GETTING_STARTED.de-DE.md#step-2-get-your-personal-volatile-uuid)
3. **Beschreibungsprojekt erstellen und Vorlage erhalten.** Erstellen Sie eine C#-Klassenbibliothek, die das AdHoc-Vokabular
   kennt. Fügen Sie dazu der Bibliothek [`Meta.cs`](src/Meta.cs) hinzu, oder fügen Sie einen Verweis auf `AdHocAgent.dll` hinzu.
   Dann prüft Ihre IDE die Beschreibung während der Eingabe. Führen Sie im Ordner des Projekts `AdHocAgent` ohne Argumente aus.
   Er schreibt die Vorlage `MyProtocolDescription.cs`, aber nie über eine Datei mit diesem Namen. Die Vorlage besteht alle
   Prüfungen ohne Änderungen.
   → [Schritt 3](GETTING_STARTED.de-DE.md#step-3-create-the-description-project), [Schritt 4](GETTING_STARTED.de-DE.md#step-4-get-the-template)
4. **Protokoll verfassen.** Deklarieren Sie die Packs und ihre Felder, die Hosts und ihre Sprachen sowie die Verbindungen mit
   ihren Zuständen und Zweigen. Die IDE prüft den C#-Code während der Eingabe. AdHocAgent prüft die AdHoc-Regeln im nächsten
   Schritt.
   → [Schritt 5](GETTING_STARTED.de-DE.md#step-5-compose-your-protocol)
5. **Generieren und bereitstellen.** Führen Sie `AdHocAgent .\MyProtocolDescription.cs` aus. Er prüft die Beschreibung, fügt die
   Nummerntabellen hinzu, lädt die Beschreibung hoch und empfängt den Code jedes Hosts. Beim ersten Lauf schreibt er außerdem die
   Anweisungsdatei `MyProtocolDescription.md` und beendet sich. Fügen Sie in dieser Datei am Ende der Zeile jedes Hosts, den Sie
   nutzen, eine Route hinzu. Eine Route ist ein Markdown-Link zu einem Ordner Ihres Projekts. Fügen Sie `⛔` am Ende der Zeilen
   der anderen Hosts hinzu:

   ```markdown
   - 📁[InCS](/{work}/MyProtocolDescription/InCS)
   	- 📁[Client](/{work}/MyProtocolDescription/InCS/Client) ⛔
   	- 📁[Server](/{work}/MyProtocolDescription/InCS/Server) [](/{projects}/server/protocol/)
   ```

   Führen Sie dann `AdHocAgent .\MyProtocolDescription.md` aus. AdHocAgent kopiert `gen`, `lib` und die Lizenzdatei des Hosts
   `Server` nach `{projects}\server\protocol\`. Fügen Sie `protocol/gen` und `protocol/lib` zu den Quellordnern Ihres Builds
   hinzu. Danach verwendet jede Generierung dieselben Routen für die Bereitstellung. → [Schritt 6](GETTING_STARTED.de-DE.md#step-6-generate-the-first-code),
   [Schritt 7](GETTING_STARTED.de-DE.md#step-7-deploy-the-first-code-into-your-project)

> [!IMPORTANT]
> - Geben Sie AdHocAgent nur Ihre Beschreibungsdateien. Geben Sie ihm nicht `Meta.cs`: Das Vokabular ist in AdHocAgent integriert.
> - Legen Sie für jeden Host eine Route zu einem Ordner fest, der nur generierten Code enthält, zum Beispiel zu einem Ordner
>   `protocol` neben Ihren Quellen.

<a id="start-from-a-schema-you-already-have"></a>
### Mit einem Schema beginnen, das Sie schon haben

Wenn eine andere Schemasprache Ihre Nachrichten schon beschreibt, beginnen Sie mit einem Konverter. Die Organisation
AdHoc-Protocol hat [fertige Konverter](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol), die ein solches Schema
in eine AdHoc-Beschreibung umwandeln, und jeder Konverter ist ein eigenes Open-Source-Repository. Verwenden Sie in Schritt 4 das
Ergebnis statt der Vorlage. Das Ergebnis ist ein Anfang, den Sie von Hand verbessern, kein fertiges Protokoll. Prüfen Sie, was
der Konverter geschrieben hat, und fügen Sie dann hinzu, was das Quellschema nicht deklarieren kann, zum Beispiel Hosts und
Sprachen, Verbindungszustände, Sitzungen und Transformationsketten.

| Konverter | Liest | Wo solche Schemas vorkommen |
|:--|:--|:--|
| [OpenAPI-to-AdHoc](https://github.com/AdHoc-Protocol/OpenAPI-to-AdHoc) | Dokumente in OpenAPI 3.x und Swagger 2.0 | REST-APIs |
| [Protobuf-to-AdHoc](https://github.com/AdHoc-Protocol/Protobuf-to-AdHoc) | Protocol Buffers `.proto` und gRPC-Dienste | RPC-Dienste |
| [Thrift-to-AdHoc](https://github.com/AdHoc-Protocol/Thrift-to-AdHoc) | Apache Thrift IDL | Dienste, der Hadoop-Stack |
| [Avro-to-AdHoc](https://github.com/AdHoc-Protocol/Avro-to-AdHoc) | Schemas und Protokolle von Apache Avro (`.avsc`, `.avpr`) | Datenpipelines, Kafka |
| [FlatBuffers-to-AdHoc](https://github.com/AdHoc-Protocol/FlatBuffers-to-AdHoc) | FlatBuffers-Schemas (`.fbs`) | Spiele, Apache Arrow |
| [ASN1-to-AdHoc](https://github.com/AdHoc-Protocol/ASN1-to-AdHoc) | ASN.1-Module, einschließlich X.880-Operationen | Telekommunikation, PKI, X.500 |
| [FIX-to-AdHoc](https://github.com/AdHoc-Protocol/FIX-to-AdHoc) | FIX-SBE-Schemas und QuickFIX-Wörterbücher | elektronischer Handel |
| [ROS2-to-AdHoc](https://github.com/AdHoc-Protocol/ROS2-to-AdHoc) | Schnittstellen von ROS 2: `.msg`, `.srv` und `.action` | Robotik |
| [MAVLink-to-AdHoc](https://github.com/AdHoc-Protocol/MAVLink-to-AdHoc) | MAVLink-Dialekte als XML | Drohnen, Flight-Stacks |
| [DSDL-to-AdHoc](https://github.com/AdHoc-Protocol/DSDL-to-AdHoc) | DSDL von OpenCyphal und DroneCAN | Fahrzeugbusse |
| [CRSF-MSP-to-AdHoc](https://github.com/AdHoc-Protocol/CRSF-MSP-to-AdHoc) | Firmware-Header von CRSF und MSP | RC-Funkstrecken, Flugcontroller |
| [DBC-to-AdHoc](https://github.com/AdHoc-Protocol/DBC-to-AdHoc) | CAN-Datenbanken von Vector (`.dbc`) | CAN-Busse in Fahrzeugen |
| [Matter-to-AdHoc](https://github.com/AdHoc-Protocol/Matter-to-AdHoc) | Cluster-XML von Matter (CSA) | Smart-Home-Geräte |
| [LwM2M-to-AdHoc](https://github.com/AdHoc-Protocol/LwM2M-to-AdHoc) | Objekt-XML von OMA LwM2M | Verwaltung von IoT-Geräten |

Jeder Konverter hat das GitHub-Topic [`adhoc-converter`](https://github.com/topics/adhoc-converter).
→ MANUAL: [Beschreibungen aus anderen Schemasprachen](MANUAL.de-DE.md#descriptions-from-other-schema-languages)

<a id="what-adhoc-solves"></a>
## Welche Probleme AdHoc löst

*Der Code, den ein vernetztes System zusätzlich zu seiner eigenen Logik braucht, und die Deklarationen, die diesen Code ersetzen*

Der größte Teil des Codes in einem vernetzten System ist keine Geschäftslogik, sondern Code, der Daten bewegt:

- Serialisierer und Parser in jeder Sprache,
- ein Dispatch-`switch` auf jeder Verbindung,
- Prüfungen, ob eine Nachricht jetzt ankommen darf,
- Neuverbinden und erneutes Senden,
- erneute Übertragung auf Strecken, die Daten verlieren,
- Router vor Ports,
- Verzweigungen nach Version,
- Proxys, die parsen und erneut kodieren,
- die Aufteilung in Chunks für Nutzlasten, die zu groß für den Speicher sind.

Programmierer schreiben diesen ganzen Code von Hand, getrennt auf jeder Seite und in jeder Sprache, und nur ihre Disziplin hält
die Seiten synchron. In AdHoc deklarieren Sie, was Sie brauchen, und der Generator schreibt diesen Code für jede Seite und jede
Sprache.

![Von Hand geschriebener Infrastrukturcode im Vergleich zu AdHoc-Deklarationen. Links steht ein hoher grauer Stapel aus elf Blöcken mit dem Titel „Von Hand geschrieben: je Nachricht, je Seite, je Sprache“. Hinter dem Stapel liegen zwei versetzte Kopien. Der Stapel hat einen Reiter für jede Sprache: C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart und Python. Die Blöcke sind von oben nach unten diese. Ein Encoder und ein Decoder für jede Nachricht. Ein Dispatch-switch und Flags „darf das jetzt ankommen?“. Korrelations-IDs und eine Map der ausstehenden Aufrufe. Neuverbinden, Wiederherstellung der Sitzung und eine Warteschlange für erneutes Senden. Sequenznummern, Bestätigungen und ein Fenster für die erneute Übertragung. Aufteilung in Chunks und temporäre Dateien für große Nutzlasten. Wrapper für Komprimierung und Chiffre. Ein Datenspeicher, der entschlüsselt, dekodiert und erneut kodiert. Ein Proxy, der parst und die Schlüssel hält. Ein Router davor oder ein Port für jeden Dienst. Ein Versionsfeld mit Verzweigungen if (version >= 3). Eine Notiz unter dem Stapel besagt, dass sich all das mit beiden Seiten jeder Verbindung multipliziert und von Hand synchron gehalten wird. Rechts steht eine orange Karte mit dem Titel „Einmal deklariert: eine Zeile in der Beschreibung“. Sie hat eine Zeile für jeden Block, und ein Pfeil verbindet jeden Block mit seiner Zeile. Die Zeilen sind diese. class Order { [MinMax(1, 100)] byte quantity; }. [L____________<Shopping, Login>] struct Start { }. (L____________, Pong) ping(Ping req). [Resumable(30 * 60)] und Resumable<Client, Order>. [UDP<Samples>(10 * 60)]. [S(200_000)] Stream feed. [Zstd, ChaCha20]. [ToStream<FromCamera>] Snapshot snapshot. VirtuallyConnects<Operator, Fleet, Edge>. Multiplex<(Telemetry, TelemetryV2, Console)>. struct VehicleV2 : Host, eine neue Generation. Ein Pfeil führt von der Karte zu einem gelben Band unten. Das Band sagt: generiert für jeden Host, in jeder Sprache dieses Hosts, mit denselben Bytes auf der Leitung. Ihr Code legt fest, was ein Pack bedeutet und was ein Zustand startet, in Einfügepunkten, die das intelligente Zusammenführen behält.](docs/img/readme-hand-vs-declared.de-DE.svg)

<a id="the-code-you-no-longer-write"></a>
### Der Code, den Sie nicht mehr schreiben

| Was das System braucht | Von Hand geschrieben | In AdHoc deklariert | Mehr |
|:--|:--|:--|:--|
| **Nachrichten als Bytes, in jeder Sprache** | ein Encoder und ein Decoder für jede Nachricht und Sprache, durch Tests synchron gehalten | `class Order { long item; [MinMax(1, 100)] byte quantity; }`: der Code beider Enden, in jeder Sprache jedes Hosts. `quantity` belegt 7 Bit auf der Leitung. | [Entworfene Bytes](#designed-bytes-encodings-that-follow-your-declarations) |
| **Dispatch und Reihenfolge der Nachrichten** | ein `switch` über ein Typfeld und Flags, die jeder Handler prüft, auf beiden Seiten | `[L____________<Shopping, Login>] struct Start { }`: ein Zustandsautomat, für beide Enden generiert. Ein Pack, das der Zustand nicht erlaubt, wird abgewiesen. | [Konversationen](#conversations-connections-actors-states-rpc) |
| **Anfragen und Antworten** | Korrelations-IDs, eine Map der ausstehenden Aufrufe, Aufräumen | `(L____________, Pong) ping(Ping req);`: Die Antwort wird gegen den Zustand geprüft und geht an den Code, der die Anfrage gesendet hat | [Konversationen](#conversations-connections-actors-states-rpc) |
| **Eine abgebrochene Verbindung** | Neuverbinden, Wiederherstellung der Sitzung, Bestätigungen, eine Warteschlange für erneutes Senden, Deduplizierung | `[Resumable(30 * 60)]` parkt eine verlorene Sitzung bis zu 30 Minuten. `Resumable<Client, Client.Order>` sorgt dafür, dass die Bestellungen einmal und in der richtigen Reihenfolge ankommen. | [Sitzungen](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **Verlustbehaftete Funkstrecken** | Sequenznummern, Bestätigungen, ein Fenster für die erneute Übertragung | `[UDP<Samples>(10 * 60)]`: Über UDP sind alle Packs außer den Samples garantiert | [Sitzungen](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **Große Nutzlasten und Live-Nutzlasten** | ganze Inhalte im Speicher, temporäre Dateien, Aufteilung in Chunks von Hand | `[S(200_000)] Stream feed;`: bis zur Obergrenze, die Sie deklarieren (hier 200 000 Byte). Die Daten gehen von Ihrer Quelle zu Ihrer Senke durch die zwei festen Puffer der Verbindung und liegen nie als Ganzes im Speicher. | [Streams](#streams-any-size-through-fixed-buffers) |
| **Komprimierung und Verschlüsselung** | Wrapper-Code an jeder Aufrufstelle | `[Zstd, ChaCha20]` an einem Pack, auf einem Feld, das ein Pack, einen String oder einen `Stream` enthält, oder auf einer ganzen Verbindung | [Transformationsketten](#transform-chains-compression-and-encryption-as-attributes) |
| **Datenspeicher und Archive** | entschlüsseln, dekodieren, speichern und auf dem Weg nach außen erneut kodieren. Deshalb braucht der Datenspeicher das Schema und die Schlüssel. | `[ToStream<FromCamera>] Snapshot snapshot;`: Der Datenspeicher erhält rohe Bytes, die er nie parst. `[FromStream<…>]` sendet sie weiter, und das ferne Ende erhält den `Snapshot`. | [Trims](#trims-stores-that-keep-bytes-they-never-parse) |
| **Gateways und Proxys** | ein Proxy, der parst und erneut serialisiert, die Schlüssel hält und nach jeder Änderung neu erstellt werden muss | `VirtuallyConnects<Operator, Fleet, Edge>`: Ein generiertes Relay auf `Edge` leitet die Bytes weiter und dekodiert sie nicht | [Virtuelle Verbindungen](#virtual-connections-and-relays-middle-tiers-that-cannot-read) |
| **Viele Dienste auf einem Port** | ein Router davor oder ein Port für jeden Dienst | `Multiplex<(Telemetry, TelemetryV2, Console)>`: Das erste Byte eines Sockets wählt die Verbindung. Mit `HTTP<Host>` darin bedient derselbe Port auch die Seite und WebSocket für einen Browser | [Multiplexing](#multiplexing-one-port-many-peers-many-generations) |
| **Versionen im Einsatz** | ein Versionsfeld und `if (version >= 3)` in jedem Handler | Eine neue Generation ist ein neuer Host mit eigener Verbindung. Der alte Host bleibt eingefroren. Beide Hosts nutzen einen Port. | [Weiterentwicklung](#evolution-a-new-generation-is-a-new-host) |
| **Das eigene Protokoll eines Clusters** | ein zweites, internes Protokoll für den Verkehr zwischen den Servern des Clusters | `Connects<Fleet, Fleet>`: zwei Hosts eines Typs, neben ihren Clients | [Fertige Lösung R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) |
| **Ihr Code nach der Neugenerierung** | Kopieren und Einfügen in jede neue Version und Vermutungen, welche Programme nach einer Änderung nicht mehr funktionieren | Einfügepunkte und das intelligente Zusammenführen behalten Ihren Code, mit Sicherungen. `AdHocAgent .\MyProtocol.cs~` nennt die Hosts, die eine Änderung betrifft. | [Bereitstellung](#deployment-routes-smart-merge-backups) · [Auswirkungsbericht](#impact-report-which-hosts-an-edit-reaches) |

Sie schreiben nur den Code, den niemand sonst schreiben kann:

- was ein empfangenes Pack bedeutet,
- was startet, wenn die Konversation einen Zustand betritt,
- was ein Timeout bewirkt,
- Ihre eigenen Datenstrukturen.

AdHoc kann auch direkt aus diesen Strukturen serialisieren, ohne Kopie in generierte Objekte
([Hosts](#hosts-generated-objects-or-your-own-structures)).

Ein Pack ist nicht nur für das Netzwerk da. Der generierte Code, der Packs über eine Verbindung sendet, kann sie auch in Ihr
eigenes Speicherformat schreiben und wieder daraus lesen.

<a id="where-adhoc-pays-off"></a>
### Wo sich AdHoc lohnt

![Dieselben Deklarationen in drei Welten. Es gibt drei Spalten mit alltäglichen Problemen, und jedes Problem trägt die Nummer seiner fertigen Lösung. Spalte 1: Geräte vor Ort, mit C, C++, Rust, Go, C# oder Java auf den Geräten. Jedes Byte kostet Sendezeit (R13). Kein Ereignis geht bei einem Ausfall verloren (R4). Sichere Befehle, aktuelle Messwerte (R5). Generationen, kein Versionsfeld (R2). OTA-Updates jeder Größe (R10). Bewegt sich nur, wenn scharf geschaltet (R14). Video, das Alarmen Vorrang lässt (R19). Serielle Strecken, die neu synchronisieren (R22). Spalte 2: Backends und Cluster, mit Servern in jeder Sprache außer TypeScript. Ein öffentlicher Port, viele Dienste (R3). Cluster-Protokoll auf demselben Port (R16). Ein Datenspeicher hält Bytes, die er nicht lesen kann (R1). Einmal komprimieren, per Fan-out verteilen (R11). Audit ohne die Nutzlast (R17). Jede Rolle sieht ihre eigenen Nachrichten (R12). In Ihre Strukturen einlesen (R15). Ein Pack, viele Empfänger (R20). Gleichzeitig speichern und per Broadcast senden (R21). Spalte 3: Apps und Browser, mit Clients in jeder Sprache. Live-Dashboards, Push in beide Richtungen (R7). Jobs mit Fortschritt, Abbruch und Frist (R8). Abonnements mit Leases (R9). Räume, Anwesenheit, Zugfolge (R18). Private Hosts über ein Gateway (R6). Bestellungen überstehen ein unzuverlässiges Netzwerk (R4). Video mit Befehlen, die nie warten (R19). Ein Tick an jeden Spieler (R20). Unter den Spalten speist ein oranger Balken (eine Beschreibung, eine C#-Datei) einen gelben Balken (generierter Code in zehn Sprachen, ein Protokoll, dieselben Bytes). Der gelbe Balken speist alle drei Spalten. Eine Fußnote sagt: Geräte (Firmware, Gateways, Industrie-PCs, Fahrzeugrechner) in C, C++, Rust, Go, C# oder Java. Ein TypeScript-Host wählt immer an.](docs/img/readme-domains.de-DE.svg)

Dieselbe kleine Menge an Deklarationen löst Probleme auf Geräten, in Backends und in Apps. Für jedes Problem unten gibt es eine
[fertige Lösung](#ready-solutions) mit der Deklaration, dem Verhalten zur Laufzeit und den Grenzen:

- **Geräte vor Ort.** [Telemetrie in sehr wenigen Bytes](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
  [kein verlorenes Ereignis bei einem Mobilfunkausfall](#r4-a-client-that-never-loses-an-order-or-an-event) ·
  [UDP, das die wichtigen Packs garantiert](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
  [Firmware-Generationen ohne Versionsfelder](#r2-versioning-without-version-fields) ·
  [OTA-Updates jeder Größe](#r10-files-media-and-ota-updates-of-any-size-resumable) ·
  [kein Befehl außer der Reihe](#r14-protocol-enforced-workflows-no-command-out-of-order). Auf der Geräteseite ist der Host
  Firmware, ein Gateway, ein Industrie-PC, ein Fahrzeugrechner oder ein Service-Laptop. Er ist in C, C++, Rust, Go, C# oder Java
  geschrieben.
- **Backends und Cluster.** [Ein öffentlicher Port](#r3-one-public-port-for-many-services) ·
  [ein Cluster-Mesh auf demselben Port](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
  [ein Objektspeicher, der Bytes aufbewahrt, die er nicht lesen kann](#r1-object-storage-that-keeps-bytes-it-cannot-read) ·
  [ein Log-Broker, der einmal komprimiert](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
  [eine Audit-Schicht, die die Nutzlast nicht sieht](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
  [Hosts, die nur kennen, was sie brauchen](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
  [Einlesen in Ihre eigenen Strukturen](#r15-ingest-straight-into-your-own-data-structures).
- **Apps und Browser.** [Live-Dashboards](#r7-live-dashboards-and-consoles-in-the-browser) ·
  [lange Jobs](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
  [Abonnements mit Fan-out](#r9-fan-out-subscriptions-with-leases) ·
  [Chat und Zusammenarbeit](#r18-chat-and-collaboration-rooms-presence-turn-taking) ·
  [ein Gateway, das nie eine Schemaaktualisierung braucht](#r6-a-gateway-that-never-needs-a-schema-update).

AdHoc ist für Systeme gemacht, die große Datenmengen zwischen Peers senden, die Sie bereitstellen und auflisten können. Typische
Einsatzgebiete sind Handel und Marktdaten, Spieleserver, Telemetrie und das IoT sowie industrielle und wissenschaftliche
Messdatenerfassung. Weitere typische Einsatzgebiete sind Echtzeitanalyse, Streaming-Medien, Telekommunikation, Back-Office-Systeme
und Dienste, die miteinander kommunizieren. Das eigene Protokoll von AdHoc (die Strecke zwischen AdHocAgent und dem Generator)
ist ebenfalls eine AdHoc-Beschreibung: [`AdhocProtocol.cs`](AdhocProtocol.cs).
[Wann AdHoc nicht das richtige Werkzeug ist](#when-adhoc-is-not-the-right-tool) nennt, wo AdHoc die falsche Wahl ist.

<a id="how-adhoc-is-organized"></a>
## Wie AdHoc aufgebaut ist

*Pipeline: **Beschreibung → AdHocAgent → Generator → Code je Host → Bereitstellung → Laufzeit** · Modell: **Projekt → Host →
Verbindung → Actor → Zustand → Zweig → Pack → Feld → Bytes***

Drei Bilder erklären AdHoc als Ganzes:

- die Pipeline, die eine Beschreibung in Code umwandelt,
- das Modell, das die Teile einer Beschreibung zeigt,
- die Laufzeit, in der der generierte Code läuft.

Nach den drei Bildern wird eine vollständige Beschreibung Zeile für Zeile erklärt.

<a id="the-pipeline-a-description-in-code-for-every-host-out"></a>
### Die Pipeline: eine Beschreibung hinein, Code für jeden Host heraus

![Die AdHoc-Pipeline als U. Ihr Computer ist links, die AdHoc-Cloud rechts. Die obere Reihe führt zum Server. 1: die Beschreibungsdatei MyProtocol.cs, eine normale C#-Datei in einem .NET-Projekt, die Ihre IDE prüft. 2: AdHocAgent. Er kompiliert die Datei mit Roslyn und prüft die AdHoc-Regeln. Er bricht beim ersten Fehler ab und schreibt die Nummerntabellen zurück in die Datei. Ein Pfeil mit der Beschriftung „Hochladen: Beschreibung + UUID“ führt zur Cloud. Seine Notiz sagt „nichts verlässt Ihren Rechner, bevor die Beschreibung die Prüfung besteht“. 3: der Generator, ein Clouddienst. Er generiert Code für jeden Host in jeder Sprache dieses Hosts, in zehn Sprachen von C bis Python. Die untere Reihe führt zurück. 4: der Empfangsordner, mit einem Ordner für jede Sprache und jeden Host. Ein Hostordner enthält gen, lib und demo. 5: die Bereitstellung, die MyProtocol.md steuert. Sie leitet die Dateien in Ihre Ordner, behält Ihren Code durch intelligentes Zusammenführen und erstellt Sicherungen mit Wiederherstellungsskripten. 6: Ihre Projekte. Sie erstellen jedes Projekt aus gen, lib und Ihrem Code. Ein gestrichelter Pfeil führt von Ihren Projekten zurück zur Beschreibung, mit dem Text: Beschreibung geändert? Schritte 2 bis 5 erneut ausführen. Unten, zur Laufzeit, senden ein Server in C# und ein Client in TypeScript einander Packs als Bytes über eine Verbindung. Farben zeigen den Eigentümer: Orange gehört Ihnen, Grau gehört AdHocAgent, Violett gehört dem AdHoc-Dienst, Gelb ist generiert.](docs/img/dev-01-pipeline.de-DE.svg)

| Schritt | Wo | Was passiert |
|:--|:--|:--|
| **1. Beschreibung** | Ihre IDE | Eine normale C#-Datei in einem .NET-Projekt. Sie schreiben sie mit dem AdHoc-Vokabular aus [`Meta.cs`](src/Meta.cs): `Host`, `Connects<L, R>`, Zweigattribute und Feldattribute. Ihre IDE kompiliert und prüft sie während der Eingabe. |
| **2. AdHocAgent** | Ihr Computer | AdHocAgent kompiliert die Beschreibung mit Roslyn, prüft sie gegen alle AdHoc-Regeln und bricht beim ersten Fehler ab. Er sendet nichts von Ihrem Computer, bis die Beschreibung keine Fehler mehr hat.<br>AdHocAgent schreibt außerdem die **Nummerntabellen** zurück in die Datei: die Identitäten von Packs, Hosts, Verbindungen, Actors und Zuständen. |
| **3. Generator** | die AdHoc-Cloud oder auf Anfrage ein Gerät in Ihrem Netzwerk | AdHocAgent meldet sich mit Ihrer persönlichen flüchtigen UUID an und lädt die Beschreibung hoch. Der Generator schreibt den Code jedes Hosts in jeder Sprache dieses Hosts.<br>Das Gerät führt denselben Generator aus, und Ihre Beschreibungen und der generierte Code bleiben in Ihrem Netzwerk. |
| **4. Empfangsordner** | Ihr Computer | Ein Ordner für jede Sprache (`InCS`, `InJAVA`, `InTS`), der einen Ordner für jeden Host in dieser Sprache enthält. Ein Hostordner enthält `gen/` (den Protokollcode), `lib/` (die Laufzeitbibliothek) und `LICENSE-GRANT.md`. |
| **5. Bereitstellung** | Ihre Projekte | Eine Anweisungsdatei in Markdown leitet die empfangenen Dateien in Ihre Projekte. Das **intelligente Zusammenführen** überträgt Ihren Code in **Einfügepunkten** in die neuen Dateien. Bevor eine Bereitstellung Dateien überschreibt oder löscht, erstellt AdHocAgent Sicherungskopien davon, mit Wiederherstellungsskripten. |
| **6. Laufzeit** | Ihre Programme | Jeder Host ist Ihr Programm. Sie erstellen es aus dem generierten Code, der Laufzeitbibliothek und Ihrem Code. |

Wenn sich die Beschreibung ändert, führen Sie die Schritte 2 bis 5 erneut aus. Vorher kann Ihnen `AdHocAgent .\MyProtocol.cs~`
sagen, welche Hosts die Änderung betrifft ([Auswirkungsbericht](#impact-report-which-hosts-an-edit-reaches)).

→ MANUAL: [Die Pipeline](MANUAL.de-DE.md#the-pipeline-from-a-description-to-running-code) · [AdHocAgent](MANUAL.de-DE.md#adhocagent) ·
[Was AdHoc für jeden Host generiert](MANUAL.de-DE.md#what-adhoc-generates-for-each-host) ·
[Bereitstellung und intelligentes Zusammenführen](MANUAL.de-DE.md#deployment-and-smart-merge)

<a id="the-model-nine-layers-from-the-project-down-to-the-bytes"></a>
### Das Modell: neun Schichten, vom Projekt bis zu den Bytes

![Das AdHoc-Modell als Leiter aus neun Schichten, von oben nach unten. Jede Schicht zeigt das C#-Konstrukt, das sie deklariert. Projekt: interface Telemetry, das ganze System. Host: struct Sensor : Host, ein Programm und seine Sprachen. Verbindung: interface Link : Connects<Sensor, Collector>, die Strecke zwischen zwei Hosts. Actor: interface Name : Actor, eine Konversation (viele laufen gleichzeitig). Zustand: struct Idle { }, ein Schritt, der sagt, wer jetzt was senden kann. Zweig: [L____________<Waiting, Sensor.Reading>], die Packs, die eine Seite senden kann, und der nächste Zustand. Pack: class Reading, die Einheit, die auf die Leitung geht. Feld: [MinMax(-40, 125)] short celsius, ein typisierter Wert, der an seiner Position erkannt wird. Bytes: ein Streifen mit einer Wire-ID und danach den Feldern. Klammern teilen die Sprossen in drei Gruppen: Topologie (wer existiert, wer spricht), Konversation (was wann gesendet werden kann) und Daten (was gesendet wird). Zwei gestrichelte violette Pfeile enden an der Sprosse Pack. Einer kommt von der Sprosse Zweig, mit der Beschriftung „wählt Packs aus“. Der andere kommt von der Sprosse Host, mit der Beschriftung „deklariert Packs (oder das Projekt tut es)“. Eine Notiz sagt: Ein Zweig enthält keine Packs. Er wählt Packs aus, die im Projekt oder in einem Host deklariert sind, außerhalb aller Verbindungen.](docs/img/dev-01-model-layers.de-DE.svg)

| | Schicht | Deklariert als | Was es ist |
|:--|:--|:--|:--|
| **Topologie** | Projekt | ein `interface` der obersten Ebene in einem Namespace | das ganze System und das Protokoll aller seiner Teile |
| | Host | `struct Server : Host`, mit seinen Sprachen im Dokumentationskommentar | ein Programm des Systems |
| | Verbindung | `interface Link : Connects<Client, Server>` | die Strecke zwischen zwei Hosts und alles, was über sie gesendet wird |
| **Konversation** | Actor | die Zustände im Rumpf einer Verbindung oder `interface Job : Actor` | eine unabhängige Konversation. Viele Actors können gleichzeitig auf einer Verbindung laufen. |
| | Zustand | ein leeres `struct` | ein Schritt einer Konversation: welche Packs jede Seite jetzt senden kann |
| | Zweig | ein Attribut an einem Zustand: `[L____________<Next, Packs>]`, `[____________r<Packs>]` | die Packs, die eine Seite in dem Zustand senden kann, und der Zustand, der folgt, nachdem das Pack gesendet wurde |
| **Daten** | Pack | eine `class` | die Einheit, die gesendet, empfangen oder gespeichert wird |
| | Feld | ein Instanzfeld: `[MinMax(-40, 125)] short celsius;` | ein typisierter Wert in einem Pack |
| | Bytes | generiert | die Wire-ID des Packs, dann seine Felder |

Die Leiter ist mehr als eine Verschachtelung von Schichten. Außerdem gelten zwei Regeln:

- **Packs sind Daten.** Sie deklarieren Packs im Projekt oder in einem Host, außerhalb aller Verbindungen, und ein Zweig verweist
  nur auf sie. Wenn ein Zweig ein Pack sendet, erhält das Pack eine **Wire-ID**: die Nummer, die auf der Leitung vor dem Pack
  steht. Ein Pack, das kein Zweig sendet, kann trotzdem der Typ eines Felds sein.
- **Felder werden an ihrer Position erkannt, und Namen werden nicht gesendet.** Ein Feld hat auch kein Tag. Der Generator
  führt zwei Folgen von Feldern:
  - einzelne primitive Typen (Zahlen, `bool`, Enums, Value Packs),
  - Strings, Sammlungen, Felder eines Pack-Typs und Nullable-Felder.

  Die Reihenfolge der Felder in jeder Folge ist das Wire-Format, und die Identitäten von Packs und Hosts stehen in den
  Nummerntabellen. Wenn Sie deshalb ein Pack oder einen Host mit der IDE umbenennen, ändert sich auf der Leitung nichts:

  ```csharp
  class Position { float lat; float lon; }                 // bereitgestellt
  class Position { float lon; float lat; }                 // ✗ ein anderes Pack: beide Enden lesen die Breite der Gegenseite als Länge
  class Position { float lat; string? name; float lon; }   // ✗ ein anderes Pack: ein neues Feld, an beliebiger Position
  class Place    { float lat; float lon; }                 // ✓ in der IDE umbenannt: dasselbe Pack auf der Leitung
  ```

→ MANUAL: [Das Modell](MANUAL.de-DE.md#the-model-from-the-project-down-to-the-bytes) ·
[Von C#-Konstrukten zu AdHoc-Entitäten](MANUAL.de-DE.md#from-c-constructs-to-adhoc-entities) ·
[Was die Bytes auf der Leitung ändert und was nicht](MANUAL.de-DE.md#what-changes-the-wire-and-what-does-not) ·
[Glossar](MANUAL.de-DE.md#glossary-of-adhoc-terms)

<a id="the-runtime-generated-code-on-two-buffers-per-connection"></a>
### Die Laufzeit: generierter Code auf zwei Puffern je Verbindung

![Ein Host zur Laufzeit, in drei Schichten. Oben ruft Ihr Code send(pack) auf und hat Ihre Handler. In der Mitte ist der generierte Code. Er hat eine Sendewarteschlange für Packs, einen Sender und einen Empfänger. Der Empfänger ordnet die ID einem Pack-Handler zu und liest die Felder an Ort und Stelle. Der generierte Code hat auch die Verbindung mit ihrem Actor in seinem aktuellen Zustand, mit #region-Slots für Ihren Code. Unten ist die Laufzeitbibliothek. Sie hat den Transport (TCP, WebSocket oder UDP) mit einem Sendepuffer und einem Empfangspuffer von bufferSize Byte und den Socket. Die Sendeschleife beginnt am Socket, der Bytes anfordert. Sie geht durch den Sender und zurück zum Socket. Der Sender schreibt die ID und die Felder des ersten Packs in der Warteschlange in den Sendepuffer. Die Empfangsschleife geht vom Socket durch den Empfangspuffer und den Empfänger zum Actor und zu Ihren Handlern. Ein Pack geht als Chunks in Puffergröße zum Peer-Host: Chunk 1, Chunk 2, Chunk 3. Es ist nie ein einziges Byte-Array. Eine Legende sagt: Jede Schleife verarbeitet ein Ereignis nach dem anderen und schließt es ab. Die beiden Schleifen können auf verschiedenen Threads laufen. Ein Handler, der blockiert, hält seine Schleife an. Die Bildunterschrift sagt: Auf diesem Pfad besteht der residente Speicher aus 2 Puffern je Verbindung und einem kleinen Zustand des Serialisierers und des Parsers. Das gilt für alle Pack-Größen. Zusätzlicher Speicher ist für konkrete Pack-Objekte, das Journal der garantierten Zustellung und die Codec-Kontexte.](docs/img/dev-01-runtime.de-DE.svg)

- **Der Socket holt die zu sendenden Bytes.** `send(pack)` stellt das Pack nur in die Warteschlange. Wenn der Socket Bytes
  aufnehmen kann, schreibt der generierte Sender die ID und die Felder des Packs direkt in den Sendepuffer. Das nächste Füllen
  macht dort weiter, wo das letzte aufgehört hat, wenn nötig mitten in einem Feld. Ein Pack existiert nie als ein einziges Byte-Array.
- **Der Empfänger beginnt mit den ersten Bytes.** Der Empfänger liest die Pack-ID und wählt den generierten Handler dieses Packs,
  der die Felder an ihrer Stelle im Empfangspuffer liest. Wenn der Puffer mitten in einem Wert endet, wartet der angekommene Teil
  in einem kleinen Parser-Zustand.
- **Der Speicher wächst nicht mit der Größe des Packs.** Eine Verbindung hat einen Sendepuffer, einen Empfangspuffer und einen
  kleinen Zustand. Ihr Code legt die Größe der Puffer fest (in C# ist der Standardwert 1024 Byte). Ein Status von 64 Byte und ein
  `Stream` von einem Gigabyte gehen durch dieselben zwei Puffer. Pack-Objekte, das Journal der garantierten Zustellung und die
  Kontexte der Komprimierungs- und Chiffrestufen werden getrennt gezählt.
- **Zwei Schleifen, ein Ereignis nach dem anderen.** Jede Richtung verarbeitet ihre Ereignisse (Packs und Timeouts) einzeln und
  schließt jedes Ereignis vor dem nächsten ab. Die Handler einer Richtung konkurrieren nie miteinander und brauchen keine Sperren.
  Nur der Zustand, den beide Richtungen teilen, braucht Koordination.
- **`send` gibt einen booleschen Wert zurück. Prüfen Sie ihn.** `true` bedeutet, dass das Pack in der Sendewarteschlange ist.
  `false` bedeutet, dass das Pack nicht in die Warteschlange kam und nicht gesendet wird. Meist ist die Warteschlange voll. Die
  Verbindung kann auch geschlossen sein oder gerade schließen. Ignorieren Sie `false` nie. Manchmal ist es richtig, in einer
  Schleife zu warten, bis die Warteschlange einen freien Slot hat. Schließt die Verbindung, hören Sie auf zu warten. Tun Sie das nur
  in einem eigenen Thread, nie in einem Handler. In vielen Laufzeitbibliotheken (Java, TypeScript, ein Host ohne Betriebssystem)
  sendet der Thread, der die Handler einer Verbindung ausführt, auch ihre Bytes. Ein Handler, der auf einen freien Slot wartet,
  wartet dann auf sich selbst, und der Prozess hängt.
- **Eine Lawine von Packs geht als ein Pack.** Die Sendewarteschlange hat eine feste Zahl von Slots (`[SendQueue]`: standardmäßig
  128, in TypeScript und Dart 32). Manche Ereignisse erzeugen auf einmal eine Lawine von Packs: Ein Spieler teleportiert sich in
  eine Menschenmenge, ein Client verbindet sich mit tausend Abonnements neu, ein Durchlauf findet viele Änderungen. Übergeben Sie
  eine solche Lawine nicht Pack für Pack an `send`, und verlängern Sie die Warteschlange nicht für eine seltene Spitze. Erkennen Sie
  solche Ereignisse beim Entwurf des Protokolls und deklarieren Sie ein Pack, das die ganze Lawine in seinen Sammlungen trägt, ein
  Array für jede Art von Element. Dieses Pack belegt einen Slot der Warteschlange, und seine ID wird einmal gesendet. Wie groß es
  auch ist, es geht wie jedes andere Pack in Teilen durch den Sendepuffer.

Das Programm eines Hosts hat vier Teile:

- der generierte Code, den jede Generierung ersetzt,
- die Laufzeitbibliothek, die ohne Änderungen kopiert wird,
- Ihr Code in Einfügepunkten, den das intelligente Zusammenführen behält,
- Ihr Code um den generierten Code herum, der Ihnen bleibt.

Siehe [Was Sie schreiben und was generiert wird](#what-you-write-and-what-is-generated).
[Lesen an Ort und Stelle, konstanter Speicher](#read-in-place-constant-memory) vergleicht dieses Modell mit ganzen Text-Bodys.
[Die Laufzeit-Engine](#the-runtime-engine-bytes-pulled-through-two-buffers) erklärt Zeitverhalten und Threads.

→ MANUAL: [Das Laufzeitmodell: ein Puffer je Richtung](MANUAL.de-DE.md#the-runtime-model-one-buffer-per-direction) ·
[Generierter Code und Ihr Code zur Laufzeit](MANUAL.de-DE.md#generated-code-and-your-code-at-runtime)

<a id="what-a-description-looks-like"></a>
### Wie eine Beschreibung aussieht

Der [Shop oben auf dieser Seite](#adhoc) ist eine vollständige Beschreibung, die alle Prüfungen von AdHocAgent besteht. Die Liste
unten zeigt, was aus jedem Teil wird und was zur Laufzeit geschieht:

![Was aus der Beschreibung Shop wird. Links ist die Beschreibung in Kurzform, ohne geschweifte Klammern, Dokumentationskommentare und Nummerntabellen. Sie ist eine orangefarbene Codekarte mit dem Titel „Shop.cs: das ganze System“ und sieben nummerierten Markierungen. 1: struct Client : Host, InTS und InCS. 2: struct Server : Host, InJAVA. 3: [MinMax(1, 100)] byte quantity in class Order. 4: [Resumable(30 * 60)] an interface Link : Connects<Client, Server>. 5: das Zweigattribut des Zustands Start, [L____________<Shopping, Client.Login>]. 6: die RPC-Zeile (L____________, Pong) ping(Ping req). 7: interface Orders : Resumable<Client, Client.Order>. Rechts ist, was generiert wird und was zur Laufzeit geschieht. Oben sind drei gelbe Hostkarten: Client in TypeScript, Client in C#, Server in Java. Jede Karte hat die Packs, die Verbindung Link, ihren Zustandsautomaten und den Actor ping. In der Mitte ist ein Zustandsautomat, der in beide Hosts generiert wird. Von Start führt Login vom Client zu Shopping. In Shopping halten eine Schleife für Order vom Client und eine Schleife für Welcome und Accepted vom Server den Zustand. Alle anderen Packs werden abgewiesen, bevor sie gesendet werden. Daneben ist ping: ein Actor für jeden Aufruf, aus einem Pool, der Call, Ping, Reply, Pong, End durchläuft. Die Antwort geht an den Aufrufer. Darunter ist ein Pack Order ohne note auf der Leitung, als Streifen. Es hat die ID, item in 8 Byte, quantity in einem Byte, von dem 7 Bit genutzt werden, und ein Byte Nullbits. Das sind 10 Byte nach der ID, ohne Namen und ohne Tags. Ein fehlendes note kostet 1 Bit. Ganz unten ist eine Zeitachse. Auf Socket 1 gehen die Bestellungen O1 und O2 durch, und O3 geht unterwegs verloren. Die Sitzung wird höchstens 30 Minuten geparkt, mit ihren Actors, Zuständen, Ihren Objekten und dem Journal. Auf Socket 2 sendet der Client Login mit seiner Sitzungs-ID, und der Server ruft reclaim auf. Die Konversation ist wieder in Shopping, und O3 wird einmal erneut gesendet. Der Code des Servers sieht O1, O2 und O3, jede einmal, in der richtigen Reihenfolge.](docs/img/readme-shop-walkthrough.de-DE.svg)

- **Projekt und Hosts.** `Shop` ist das Projekt. Sein Namespace wird zum Stammnamespace (oder Package) des generierten Codes.
  `Client` und `Server` sind Hosts: die Programme des Systems. Die Dokumentationskommentare der Hosts nennen ihre Sprachen:
  TypeScript und C# für den Client, Java für den Server.
- **Packs.** Jede Klasse hier ist ein Pack, und jeder Host deklariert die Packs, die er sendet. `Ping` und `Pong` sind eine
  Ausnahme: Sie sind im Projekt deklariert, also sind sie gemeinsame Packs, die jeder Host verwenden kann. `[MinMax(1, 100)]` gibt
  `quantity` 100 mögliche Werte, darum belegt das Feld 7 Bit. Wie alle Strings kann `note` fehlen, und ein fehlendes `note` kostet
  ein Nullbit. Ein Pack `Order` ohne Notiz ist nach seiner Pack-ID 10 Byte groß, ohne Feldnamen oder Tags. Das sind 8 Byte für
  `item`, eines für die Bits von `quantity` und eines für die Nullbits.
- **Verbindung und Zweige.** `Link` verbindet `Client`, den linken Host, und `Server`, den rechten Host. In einem Zweignamen
  bedeutet `L` oder `l`, dass der linke Host sendet, und `R` oder `r`, dass der rechte Host sendet. Ein Großbuchstabe bringt die
  Konversation in den Zustand, der zuerst genannt ist, und ein Kleinbuchstabe behält den Zustand. Diese fünf Formen setzen Sie auf
  einen Zustand:

  | Zweig | Wer sendet | Nach dem Pack |
  |:--|:--|:--|
  | `[l____________<Packs>]` | der linke Host | der Zustand bleibt |
  | `[L____________<Next, Packs>]` | der linke Host | beide Seiten wechseln zu `Next` |
  | `[____________r<Packs>]` | der rechte Host | der Zustand bleibt |
  | `[____________R<Next, Packs>]` | der rechte Host | beide Seiten wechseln zu `Next` |
  | `[_____lr_____<Packs>]` | jeder der beiden Hosts | der Zustand bleibt |

  `Packs` ist ein Pack oder ein Tupel, zum Beispiel `(Order, Cancel)`. `Next` kann auch `End` sein (die Instanz eines Actors
  endet) oder `Close` (die Verbindung wird geschlossen).
- **Zustände.** Die Konversation beginnt in `Start`, dem ersten deklarierten Zustand. In `Start` kann nur der Client senden, und er
  kann nur `Login` senden, das beide Seiten zu `Shopping` bringt. In `Shopping` sendet der Client Bestellungen, und der Server
  sendet `Welcome`, `Accepted` und `Catalog`, so oft wie nötig. Beide Hosts erhalten diesen Zustandsautomaten, und ein Pack, das
  der aktuelle Zustand nicht erlaubt, wird abgewiesen, bevor es gesendet wird.
- **RPC.** `ping` deklariert eine Anfrage und ihre Antwort in einer Zeile. AdHocAgent macht daraus einen eigenen Actor mit den
  Zuständen `Call` und `Reply`. Jeder Aufruf ist eine Instanz aus einem Pool, darum können viele Aufrufe gleichzeitig mit der
  Shop-Konversation laufen. Jedes `Pong` geht an den Code, der die Anfrage gesendet hat.
- **Sitzung.** Mit `[Resumable(30 * 60)]` beendet ein verlorener Socket die Sitzung nicht. Eine identifizierte Sitzung wird bis
  zu 30 Minuten geparkt, mit ihren Actors, ihren Zuständen und den Objekten, die Ihr Code angehängt hat. Der Client verbindet sich
  erneut und meldet sich erneut mit der Sitzungs-ID an, die er in `Welcome` erhalten hat. Der Handler für `Login` auf dem Server
  ruft `reclaim` auf, und die Konversation geht in `Shopping` weiter.
- **Garantierte Bestellungen.** `Resumable<Client, Client.Order>` lässt den Client jedes Pack `Order` in einem Journal behalten,
  bis der Server es bestätigt. Nach dem Zurückholen sendet der Client die Bestellungen erneut, die unterwegs verloren gingen. Der
  Code des Servers sieht jede Bestellung einmal, in der richtigen Reihenfolge.
- **Nummerntabellen.** Beim ersten Lauf schreibt AdHocAgent zwei Tabellen über `interface Shop`. Die erste Tabelle gibt den Packs
  Nummern und den sieben Packs, die Zweige senden, Wire-IDs. Die zweite Tabelle gibt dem Projekt, seinen Hosts, seiner Verbindung
  und seinen Actors Nummern. Das Listing oben zeigt weder die zwei Tabellen noch die kurzen Markierungen, die AdHocAgent den
  Zweigattributen hinzufügt.

`AdHocAgent .\Shop.cs` erhält drei Hostordner: `InTS/Client`, `InCS/Client` und `InJAVA/Server`. Jeder Ordner enthält `gen/`,
`lib/` und `LICENSE-GRANT.md`. Jeder Teil dieser Datei hat einen Abschnitt in [Funktionen](#capabilities).
[Erste Schritte](#getting-started) zeigt den ersten Lauf Schritt für Schritt.

→ MANUAL: [Die Beschreibungsdatei](MANUAL.de-DE.md#the-description-file) · [Packs](MANUAL.de-DE.md#packs) ·
[Ein Feld mit MinMax einengen](MANUAL.de-DE.md#narrowing-a-primitive-field-with-minmax) ·
[Zweige und die Zweigattribute](MANUAL.de-DE.md#branches-and-the-branch-attributes) · [RPC-Methoden](MANUAL.de-DE.md#rpc-methods) ·
[Identität und Zurückholen](MANUAL.de-DE.md#identity-and-reclaim) · [Garantierte Zustellung](MANUAL.de-DE.md#guaranteed-delivery) ·
[Nummerntabellen](MANUAL.de-DE.md#numbers-tables)

<a id="why-a-binary-protocol-not-http"></a>
## Warum ein Binärprotokoll und nicht HTTP

*Ein Vergleich zweier Ansätze: Anfrage/Antwort mit Text-Bodys und die binären Packs von AdHoc auf langlebigen Verbindungen. Jede
AdHoc-Zahl unten ist aus den Regeln in [MANUAL.md](MANUAL.de-DE.md) berechnet.*

Anfrage/Antwort mit einem Text-Body ist leicht zu lesen und schnell einzurichten, aber jede Nachricht zahlt dafür einen Preis:

- die Feldnamen gehen in jede Nachricht,
- ein Parser liest jedes Byte viele Male,
- der ganze Body ist im Speicher,
- der Server kann nur antworten,
- nach einer abgebrochenen Verbindung ist das Ergebnis mancher Anfragen unbekannt.

AdHoc geht einen anderen Weg. Packs sind binär, beide Enden kennen ihr Layout im Voraus, und eine Verbindung trägt ganze
Konversationen. AdHoc generiert den Code, mit dem dies so einfach ist wie der Textansatz.

| | Anfrage/Antwort, Text-Body | AdHoc |
|:--|:--|:--|
| Ein Feld auf der Leitung | sein Name, dann sein Wert als Text | nur sein Wert, in den Bits, die sein deklarierter Bereich braucht |
| Wie eine Nachricht gelesen wird | Body puffern, in Tokens zerlegen, Namen abgleichen, Ziffern umwandeln, Objekte bauen | jedes Feld wird aus dem Empfangspuffer gelesen, wenn es ankommt |
| Speicher für eine Nachricht | wächst mit der Nachricht | zwei feste Puffer je Verbindung, für alle Größen |
| Wer senden kann | der Client fragt, der Server antwortet | jede Seite, in vielen Konversationen gleichzeitig |
| Regeln des Austauschs | in jedem Handler erneut von Hand geprüft | ein generierter Zustandsautomat, auf beiden Enden gleich |
| Eine abgebrochene Verbindung | Anfragen mit unbekanntem Ergebnis, Wiederholungen, Duplikate | die Sitzung wird geparkt und geht dann weiter. Die Packs, die Sie auswählen, kommen einmal an, in der richtigen Reihenfolge. |
| Große oder endlose Daten | ein ganzer Body. Binärer Inhalt wird erneut als Text kodiert. | ein Feld vom Typ `Stream` in Chunks, durch dieselben zwei Puffer |
| Routing und Versionen | Host, Pfad und Version bei jeder Anfrage | auf einem gemeinsamen Port ein Byte je Socket. Auf einem eigenen Port keines. |

<a id="fewer-bytes-on-the-wire"></a>
### Weniger Bytes auf der Leitung

Auf der Leitung ist ein Pack seine ID, gefolgt von seinen Feldern, ohne Lücken, ohne Namen, ohne Tags und ohne Länge. Ein Feld
ist an seiner Position erkennbar, und sein deklarierter Bereich legt seine Breite fest. Das Pack `Reading` unten ist ein
durchgerechnetes Beispiel aus MANUAL:

```csharp
class Reading
{
    string?                 label;
    ushort                  sensor;
    [MinMax(-11, 75)] short celsius;   // 87 Werte: 7 Bit
    bool                    alarm;     // 1 Bit
    [X(2_000, 20_000)] int  pressure;  // ein Varint, gemessen ab 20 000
    uint?                   sequence;  // fehlt: ein Nullbit
    [D(16)] ushort[,]       samples;   // höchstens 16 Elemente: eine Länge von 1 Byte
}
```

Setzen Sie `label = "ok"`, `sensor = 513`, `celsius = 20`, `alarm = true`, `pressure = 20 001`, `samples = [1, 2]`, und lassen
Sie `sequence` weg. Dann ist das Pack **15 Byte** groß, mit einer Pack-ID von einem Byte. Dieselben Daten als Text-Body sind
**86 Byte** groß:
`{"label":"ok","sensor":513,"celsius":20,"alarm":true,"pressure":20001,"samples":[1,2]}`. Davon sind 56 Byte die Feldnamen mit
ihren Anführungszeichen und Doppelpunkten. Als Anfrage gesendet braucht dieser Body auch eine minimale Anfragezeile und Header:
`POST /r HTTP/1.1`, `Host: h`, `Content-Length: 86` (49 Byte). Die minimale Antwort auf die Anfrage ist `HTTP/1.1 204 No Content`
(27 Byte). Die Summe ist **162 Byte**, mehr als zehnmal so viel.

![Ein Pack Reading, auf zwei Arten gesendet, maßstabsgetreu gezeichnet. Oben ist ein Anfrage/Antwort-Austausch von 162 Byte. Er hat eine minimale Anfragezeile und Header von 49 Byte, einen Text-Body von 86 Byte und eine minimale Antwort von 27 Byte. Im Text-Body sind 56 Byte die Feldnamen mit ihren Anführungszeichen und Doppelpunkten. Unten ist dasselbe Reading als AdHoc-Pack von 15 Byte, Byte für Byte vergrößert. Es hat die Pack-ID, sensor in 2 Byte sowie celsius und alarm in einem Bitfeld-Byte. Dann hat es ein zweites Bitfeld-Byte mit dem Längenbit von pressure, das eine Nutzlast-Byte von pressure und ein Byte Nullbits. Zuletzt kommen label „ok“ in 3 Byte und samples in 5 Byte. AdHoc sendet keine Antwort, wenn das Protokoll keine deklariert.](docs/img/readme-bytes-vs-text.de-DE.svg)

Diese Regeln ergeben die 15 Byte:

- **Der Bereich eines primitiven Felds legt seine Breite fest, nicht sein Typ.** `[MinMax]` speichert `value - min`. Eine Spanne
  unter 128 wird zu einem Bitfeld aus wenigen Bits, das mit den anderen Bitfeldern des Packs zusammengepackt wird. Eine Spanne bis
  255 belegt ein Byte. Eine breitere Spanne belegt genau so viele Bytes, wie sie braucht: 80 000 Werte belegen 3 Byte.
- **Ein Varint wird ab dem Punkt gemessen, an dem sich seine Werte häufen.** `[A]`, `[V]` und `[X]` nennen eine Untergrenze, eine
  Obergrenze oder eine Mitte. Nur der Abstand von diesem Punkt geht auf die Leitung. `pressure = 20 001` kostet ein Nutzlast-Byte
  und ein Längenbit, aber der Text `20001` kostet fünf Byte. Der deklarierte Bereich ist eine harte Grenze. In `[X]` kommt die
  Grenze zuerst und die Mitte als Zweites:

  ```csharp
  [A(1_000, 9_000)]  short chunk_len;   // meist nahe der Untergrenze 1 000, gesendet als value - 1 000
  [V(30_000, 0)]     int   lease;       // meist nahe der Obergrenze 30 000, gesendet als 30 000 - value
  [X(2_000, 20_000)] int   pressure;    // ✓ 18 000 … 22 000 um 20 000
  [X(50, 20_000)]    int   pressure;    // ✗ nur 19 950 … 20 050, und abgewiesen: Eine Spanne, die in ein Byte passt, verlangt [MinMax]
  ```
- **Werte behalten ihre natürliche Breite.** Ein `DateTime` ist 6 Byte groß, aber der Text `2026-10-04T20:57:49.014Z` ist 24 Byte
  groß. Ein `DateTimeDef` für 50 Jahre mit einer Genauigkeit von einer Sekunde ist 4 Byte groß. Ein SHA-256 in `[D(32)] Binary[]`
  ist genau 32 Byte groß, aber als Hex-Text 64 Byte. Ein fehlender Wert kostet ein Nullbit oder einen freien Code in einem Bitfeld.
- **Ein kleines Pack wird zu einer Ganzzahl.** Wenn die Felder eines Packs in 64 Bit passen, ist das Pack ein Value Pack. Der
  Generator implementiert es als einen einzigen primitiven Wert, ohne Objekt (in TypeScript nur, solange es in 53 Bit passt). Ein
  Value Pack schreibt in jeder Sprache dieselben Bytes.

→ MANUAL: [Der Aufbau eines Packs auf der Leitung](MANUAL.de-DE.md#the-layout-of-a-pack-on-the-wire) ·
[Ein Feld mit MinMax einengen](MANUAL.de-DE.md#narrowing-a-primitive-field-with-minmax) ·
[Varint](MANUAL.de-DE.md#varint-declaring-where-values-cluster) · [Zeittypen](MANUAL.de-DE.md#time-types) · [Binary](MANUAL.de-DE.md#binary) ·
[Fehlende Werte](MANUAL.de-DE.md#absent-values-on-the-wire) · [Value Packs](MANUAL.de-DE.md#value-packs)

<a id="read-in-place-constant-memory"></a>
### Lesen an Ort und Stelle, konstanter Speicher

Üblicherweise liest ein Empfänger einen Text-Body in vielen Durchläufen. Der Empfänger:

- wartet auf den ganzen Body,
- zerlegt ihn in Tokens,
- findet die Schlüssel über ihren Namen,
- wandelt die Ziffern um,
- hebt die Maskierung der Strings auf,
- baut einen generischen Baum,
- kopiert den Baum in typisierte Objekte.

Jeder Durchlauf liest jedes Byte erneut, und die meisten Durchläufe belegen Speicher.

Ein AdHoc-Empfänger macht einen Durchlauf. Er liest die Pack-ID und wählt den generierten Handler, der jedes Feld direkt aus dem
Empfangspuffer liest, an seiner deklarierten Stelle. Das Dekodieren wartet nie auf das ganze Pack. Ein String geht als seine
UTF-16-Codeeinheiten auf die Leitung, jede als kleiner Varint, darum wird er nie in UTF-8 und zurück umgewandelt.

Der Sender arbeitet genauso, in der Gegenrichtung. `send` stellt das Pack nur in die Warteschlange, und der Sender schreibt das
Pack in den Sendepuffer, wenn der Socket Bytes aufnehmen kann. Die Laufzeitbibliothek erstellt nie ein Byte-Array für das ganze
serialisierte Pack, weder vor dem Senden noch nach dem Empfangen. Beide Richtungen arbeiten in Portionen des Socketpuffers, und
dieser Puffer kann so klein sein wie **256 Byte**. Ein Pack von 1 GB geht durch einen Puffer von 256 Byte genauso wie ein Pack
von 10 Byte.

Ein abstraktes Pack hat überhaupt kein generiertes Objekt. Wenn das Pack gesendet wird, liest der generierte Code jedes Feld aus
Ihrer eigenen Struktur. Wenn das Pack empfangen wird, schreibt der generierte Code jedes Feld in Ihre Struktur.

![Zwei Empfangspfade, von links nach rechts. Der Textpfad hat diese Stufen: Socket, der ganze Body in einem Puffer, Tokenizer, Schlüsselabgleich über den Namen, Ziffernumwandlung und Aufheben der Maskierung. Dann kommen ein generischer Baum, ein typisiertes Objekt und die Validierung. Ein roter Punkt ist auf jeder Stufe, die Speicher belegt oder die Bytes erneut kopiert. Der AdHoc-Pfad hat diese Stufen: Socket, ein Empfangspuffer, der wiederverwendet wird, und die Pack-ID, die den generierten Handler wählt. Dann wird jedes Feld an seiner deklarierten Stelle gelesen, in Ihr Objekt oder über Ihre eigenen Setter. Wenn der Puffer mitten in einem Wert endet, wartet der angekommene Teil in einem kleinen Parser-Zustand.](docs/img/readme-parse-paths.de-DE.svg)

Darum hängt der Speicher von der Verbindung ab, nicht vom Pack. Eine Verbindung hat einen Sendepuffer und einen Empfangspuffer,
und Ihr Code wählt ihre Größe (in C# ist der Standardwert 1024 Byte). Die Laufzeitbibliothek belegt nie einen Puffer in der Größe
eines Packs, in keiner Richtung. Ein Feld vom Typ `Stream` mit 1 GB nutzt dieselben zwei Puffer wie das Pack `Reading` mit
15 Byte. Auf dem Serialisierungspfad belegen 10 000 Verbindungen mit Puffern von 1 KB etwa 20 MB.

Ein Pack kann größer sein als der Speicher jedes Hosts. Damit das möglich ist, legen Sie den Großteil des Packs in Felder vom Typ
`Stream` oder in ein abstraktes Pack, das Ihr Code Stück für Stück füllt. Wenn eine Senke keine weiteren Daten aufnehmen kann,
stoppt der Transport das Lesen vom Socket. Die ungelesenen Daten warten dann im Netzwerk, nicht im Speicher.

![Belegter Speicher für eine Nachricht, verglichen mit der Größe der Nachricht. Beide Achsen haben logarithmische Skalen von 1 KB bis 1 GB. Ein ganzer Text-Body ist eine diagonale Linie, die ansteigt: Der Speicher wächst mit der Nachricht. AdHoc ist eine flache Linie bei zwei Puffern je Verbindung. Ein seitlicher Bereich nennt diese Fakten. 10 000 Verbindungen mit Puffern von 1 KB belegen etwa 20 MB. Ein Feld vom Typ Stream mit 1 GB nutzt dieselben zwei Puffer. Eine volle Senke stoppt das Lesen, darum warten die Daten im Netzwerk. Pack-Objekte, Zustellungsjournale und Codec-Kontexte werden getrennt gezählt.](docs/img/readme-constant-memory.de-DE.svg)

Ein Teil des Speichers liegt außerhalb dieses Pfads, und MANUAL führt ihn auf:

- die Objekte konkreter Packs,
- die Journale der garantierten Zustellung,
- die Kontexte der Komprimierungs- und Chiffrestufen.

→ MANUAL: [Das Laufzeitmodell: ein Puffer je Richtung](MANUAL.de-DE.md#the-runtime-model-one-buffer-per-direction) ·
[Empfangen](MANUAL.de-DE.md#receiving-bytes-are-consumed-where-they-land) · [Senden](MANUAL.de-DE.md#sending-the-transport-pulls-the-bytes) ·
[Speicher auf dem Serialisierungspfad](MANUAL.de-DE.md#memory-on-the-serialization-path) ·
[Strings auf der Leitung](MANUAL.de-DE.md#strings-and-lengths-on-the-wire) ·
[Abstrakte Packs](MANUAL.de-DE.md#abstract---your-code-holds-the-data)

<a id="both-sides-speak-many-conversations-at-once"></a>
### Beide Seiten sprechen, viele Konversationen gleichzeitig

Bei Anfrage/Antwort kann nur der Client zuerst senden. Um die Ereignisse des Servers zu erhalten, muss der Client pollen, Anfragen
offen halten oder einen zweiten Kanal mit eigenem Protokoll und eigener Anmeldung nutzen. Parallele Operationen werden zu
parallelen Anfragen, und Ihr Code muss sie von Hand ihren Antworten zuordnen.

Auf einer AdHoc-Verbindung nennt jeder Zweig die Seite, die sendet. `l`/`L` ist der linke Host, `r`/`R` ist der rechte Host, und
`_____lr_____` ist jeder der beiden Hosts. Ein Funktionsgruppen-Actor gibt jeder Seite Einweg-Funktionen, die jederzeit verfügbar
sind, ohne eine Actor-Instanz, die Sie erstellen oder verfolgen müssen:

```csharp
interface Notify : Actor
{
    [____________r<(Note, Alert)>]   // der Server sendet per Push, wann immer er will
    struct Messages { }

    [l____________<Flag>]            // das Gerät sendet, wann immer es will
    struct Flags { }
}
```

Viele Actors auf einer Verbindung sind unabhängige Konversationen. Zum Beispiel kann eine Dateiübertragung in einem Actor laufen
und ein Chat in einem anderen, auf demselben Socket.

Wo Anfrage/Antwort passt, verwenden Sie eine RPC-Methode wie `(L____________, Pong) ping(Ping req);`. Wenn der Pool bereite
Instanzen hat, legt keine Seite ein Actor-Objekt je Aufruf an. Der Server kann auch die Seite sein, die die Anfrage sendet.

![Zwei Zeitachsen. Links ist Anfrage/Antwort. Der Client pollt den Server immer wieder. Ein Poll findet nichts Neues. Dann tritt auf dem Server ein Ereignis ein, und das Ereignis wartet (eine Sanduhr zeigt das), bis der nächste Poll es holt. Die Alternative ist ein zweiter Kanal mit eigenem Protokoll und eigener Anmeldung. Rechts ist eine AdHoc-Verbindung zwischen einem Gerät und einem Server. Packs gehen in beide Richtungen, gemischt, mit einer Farbe für jede Konversation. Eine Anmeldung und ein Reading sind in Actor0. Note und Alert vom Server und ein Flag vom Gerät sind in der Funktionsgruppe Notify. Job, Progress und Done sind in einem zustandsbehafteten Job. Ein Aufruf von ping hat seine Antwort Pong. All das geht über einen Socket, mit einer Anmeldung und ohne Polling.](docs/img/readme-push-vs-request.de-DE.svg)

→ MANUAL: [Zweige und die Zweigattribute](MANUAL.de-DE.md#branches-and-the-branch-attributes) ·
[Funktionsgruppen-Actor](MANUAL.de-DE.md#function-group-actor) ·
[Actors: unabhängige Konversationen](MANUAL.de-DE.md#actors-independent-conversations-on-one-connection) ·
[RPC-Methoden](MANUAL.de-DE.md#rpc-methods) · [Vier Actor-Arten](MANUAL.de-DE.md#four-kinds-of-actor)

<a id="a-conversation-with-rules-not-stateless-calls"></a>
### Eine Konversation mit Regeln statt zustandsloser Aufrufe

Ein zustandsloser Aufruf trägt seinen eigenen Kontext, darum muss jeder Handler dieselben Prüfungen erneut von Hand machen. Ist
dieser Client angemeldet? Ist dieser Schritt jetzt erlaubt? Ist das eine späte Kopie eines früheren Schritts?

In AdHoc sind die Regeln Teil der Beschreibung. Zustände sind leere Strukturen, und Zweige deklarieren, welche Packs jede Seite
senden kann und zu welchem Zustand jedes Pack führt. Beide Hosts erhalten denselben generierten Zustandsautomaten und wechseln beim
selben Pack in den nächsten Zustand, ohne zusätzliches Pack:

```csharp
interface Work : Actor
{
    int Actor.MaxActiveInstances => 4;   // bis zu vier Jobs gleichzeitig auf einer Verbindung

    [____________R<Running, Job>]        // der Server startet einen Job
    struct Start { }

    [l____________<Progress>]            // das Gerät meldet den Fortschritt, beliebig oft
    [L____________<End, Done>]           // ... und beendet den Job
    struct Running { }
}
```

Der aktuelle Zustand prüft jedes Pack, bevor es gesendet wird. Wenn der Zustand das Pack nicht erlaubt, weist er das Pack als
`DISCARDED_BYSTATE` ab. Auf der Empfangsseite geht eine unerwartete ID an den Fehlerhandler des Empfängers. In einem Actor mit
Instanzen hat jedes Pack eine 4-Bit-Epoch, und der Empfänger verwirft mit der Epoch späte Packs aus einem früheren Zustand. Ein
Handler erhält den Sender des nächsten Zustands, darum kann er nur mit den Packs antworten, die der nächste Zustand erlaubt.
`[Deadline]` und `[Idle]` beenden eine hängende Instanz, lassen die Verbindung aber unverändert.

Nur die Seite, die einen Zustand **führt**, kann die Konversation in den nächsten Zustand bringen. Die führende Seite ist die
Seite, deren Zweige in diesem Zustand einen Großbuchstaben haben. Die andere Seite kann nur die Verweil-Packs des Zustands senden.
Zwei führende Seiten in einem Zustand verursachen eine Race Condition, und AdHocAgent weist einen solchen Zustand ab:

```csharp
[l____________<Progress>]
[L____________<End, Done>]
[____________R<End, Abort>]    // ✗ "has transitions of both sides, L____________ and ____________R: one side leads a state"
struct Running { }

[l____________<Progress>]
[____________r<Abort>]         // ✓ der Server bittet nur: Abort ist ein Verweil-Pack
[L____________<End, Done>]     //   und das Gerät, das Running führt, beendet ihn
struct Running { }
```

![Links sind zustandslose Aufrufe: drei Anfragen (start, progress, done). Jede Anfrage macht dieselben handgeschriebenen Schritte in Orange um eine graue Aktion herum: Sitzung laden, Anmeldung prüfen, Phase prüfen, handeln, speichern. Rechts ist ein AdHoc-Actor. Das Gerät und der Server haben je ein Replikat desselben generierten Zustandsautomaten: Start, Running, End. Beide Seiten wechseln beim einen Pack Job von Start zu Running. Bei Progress bleiben sie in Running. Bei Done wechseln sie zu End, das das Paar freigibt. Darunter sind zwei rote Kreuze. Erstens: Ein Done, das gesendet wird, während der Actor noch in Start ist, wird als DISCARDED_BYSTATE abgewiesen, bevor es abgeht. Zweitens: Ein spätes Pack aus einem früheren Zustand hat eine alte Epoch, und der Empfänger verwirft es.](docs/img/readme-conversation-vs-calls.de-DE.svg)

→ MANUAL: [Zustände](MANUAL.de-DE.md#states-the-phases-of-a-conversation) ·
[Die Seite, die einen Zustand führt](MANUAL.de-DE.md#the-side-that-leads-a-state) ·
[Was der Generator für Actors und Zustände generiert](MANUAL.de-DE.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline und Idle](MANUAL.de-DE.md#per-instance-timers-deadline-and-idle)

<a id="sessions-and-delivery-that-survive-a-lost-socket"></a>
### Sitzungen und Zustellung, die einen verlorenen Socket überstehen

Wenn eine Anfrage/Antwort-Verbindung abbricht, ist das Ergebnis mancher Anfragen unbekannt. Hat der Server sie empfangen? Hat er
sie angewendet? Jede Wiederholung kann ein Duplikat verursachen, darum fügen Dienste Idempotenzschlüssel, Deduplizierungstabellen
und eine neue Anmeldung bei jedem Neuverbinden hinzu.

`[Resumable(seconds)]` trennt eine Sitzung von ihrem Socket. Wenn der Socket eines identifizierten Peers verloren geht und Ihr Code
ihn nicht geschlossen hat, wird die Sitzung geparkt. Die Actors der Sitzung, ihre Zustände und alles, was Ihr Code an sie angehängt
hat, bleiben erhalten, ohne Socket und ohne Puffer. Der Peer verbindet sich erneut, meldet sich wie üblich an, holt die Sitzung
zurück und macht im selben Zustand weiter.

`Resumable<HOST, PACKS>` fügt garantierte Zustellung für die Packs hinzu, die Sie nennen: Diese Packs kommen einmal und in der
richtigen Reihenfolge an, auch über einen verlorenen Socket hinweg. Auf einer Verbindung mit `[UDP(seconds)]` sind alle Packs in
beide Richtungen garantiert, und Sie führen nur die Packs auf, die verloren gehen dürfen.

```csharp
[Resumable(30 * 60)]                                                // eine verlorene Sitzung wartet 30 Minuten auf ihren Peer
interface Link : Connects<Device, Server>
{
    // ... Zustände und Actors ...
    interface FromDevice : Resumable<Device, (Reading, Done)> { }   // diese kommen einmal an, in der richtigen Reihenfolge
}
```

Der generierte Code erkennt und repariert eine verlorene Strecke ohne Hilfe Ihres Codes:

```csharp
[ReceiveTimeout(30)]                    // ein Peer, der 30 s auf dem Socket schweigt, ist weg (60 s, wenn nicht deklariert)
interface Chat : Connects<Client, Server> { /* ... */ }
```

- **Eine stille Strecke ist keine tote Strecke.** Sie schreiben keinen Heartbeat. Auf einer Strecke im Leerlauf teilt das
  generierte Dienst-Pack `Pulse_` (ein Byte) dem Peer mit, dass die Strecke lebt. Eine Strecke, die Packs trägt, sendet kein
  `Pulse_`.
- **Der Client verbindet sich automatisch erneut.** Ein Client wählt mit Backoff erneut an, wenn seine geparkte Sitzung noch
  garantierte Bytes senden muss. Er wählt auch erneut an, wenn seine Strecke fast zu langsam für die Nutzung wird, während die
  Sitzung sie braucht.

→ MANUAL: [Verbindungstimeouts](MANUAL.de-DE.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[Wenn der Client von selbst erneut anwählt](MANUAL.de-DE.md#when-the-client-dials-again-by-itself)

![Eine Sitzung über zwei Sockets. Socket 1 geht verloren, während die Packs 4 und 5 unterwegs sind. Die Sitzung, mit ihrem Actor im Zustand Working, wird bis zur deklarierten Anzahl von Sekunden geparkt. Auf Socket 2 meldet sich der Peer an und holt die Sitzung zurück. Der Actor macht im selben Zustand weiter. Die Packs 4 und 5 werden aus dem Journal des Senders erneut gesendet, vor 6 und 7. Ihr Code sieht jedes Pack einmal, in der richtigen Reihenfolge.](docs/img/tldr-session.de-DE.svg)

Die Garantie hat bekannte Kosten. Der Sender kopiert jedes garantierte Pack in ein Journal. Die neuesten Bytes liegen im Speicher,
und das System bildet sie auf eine Datei ab. Die anderen Bytes gehen in Dateien von 4 MB, bis zu `resumable_megabytes`
(standardmäßig 100 MB).

Auf der Leitung sendet der Empfänger ein `Confirm_` je 64 KiB garantierter Packs. `Confirm_` ist ein Dienst-Pack, das nur aus
seiner ID besteht: 1 Byte bei einer ID von einem Byte, etwa 0,002 %. Die Dienst-Packs werden automatisch für das Projekt
generiert, darum deklarieren Sie sie nicht. Das garantierte Pack selbst trägt keine Bytes für die Garantie. Bei Anfrage/Antwort
sind dieselben 64 KiB aus Messwerten von 15 Byte 4 369 Anfragen, und jede Anfrage wartet auf ihre eigene Antwort.

<details>
<summary>Das Journal nach einem Absturz oder einem Stromausfall</summary>

Das Journal liegt ab dem ersten Socket einer identifizierten Sitzung in Dateien. Nach einem Absturz, einem Kill oder einem Neustart
kann der nächste Prozess die Sitzung aus diesen Dateien wieder aufnehmen. Die Sitzung macht dann an dem Punkt weiter, an dem der
letzte Prozess aufgehört hat. Wenn Sie `int resumable_sync_ms => 10;` neben `resumable_megabytes` setzen, kann eine Sitzung sogar
nach einem Stromausfall fortgesetzt werden. Dann schreibt die Laufzeitbibliothek das Journal synchron auf den Datenträger:

- wenn ein Pack vollständig ist und die letzte Synchronisierung 10 ms alt oder älter ist,
- wenn die Warteschlange leer wird.

Auf einem NVMe-Datenträger kostet eine Synchronisierung 0,3 bis 0,5 ms, und nichts wartet darauf. Mit `resumable_sync_ms` kann
ein Stromausfall nur die Packs der letzten 10 ms verlieren, und der Empfänger erfährt, dass diese Packs verloren sind. Ohne
`resumable_sync_ms` beendet ein Stromausfall die Sitzung.

</details>

![Die Kosten, um 64 KiB garantierter Packs von 15 Byte zu bestätigen, als zwei Balken auf einer Skala von 1 px für 160 Byte. Anfrage/Antwort: 4 369 Antworten von je mindestens 27 Byte, insgesamt 117 963 Byte. AdHoc: ein Dienst-Pack Confirm_, das nur die Pack-ID ist. Das ist 1 Byte, etwa 0,002 Prozent der Daten, und es ist bei diesem Maßstab dünner als ein Pixel. Die Dienst-Packs werden für das Projekt generiert, und die Packs selbst tragen keine Bytes für die Garantie.](docs/img/readme-ack-cost.de-DE.svg)

→ MANUAL: [Was eine Sitzung ist](MANUAL.de-DE.md#what-a-session-is) · [Eine Sitzung parken](MANUAL.de-DE.md#parking-a-session) ·
[Identität und Zurückholen](MANUAL.de-DE.md#identity-and-reclaim) · [Garantierte Zustellung](MANUAL.de-DE.md#guaranteed-delivery) ·
[Was die Garantie kostet](MANUAL.de-DE.md#what-the-guarantee-costs) · [UDP-Verbindungen](MANUAL.de-DE.md#udp-connections)

<a id="streams-instead-of-whole-bodies"></a>
### Streams statt ganzer Bodys

Ein Anfrage/Antwort-Body ist eine ganze Einheit. Binärer Inhalt in einem Text-Body muss erneut kodiert werden, und base64 macht aus
1 GiB etwa 1,33 GiB. Ein Live-Feed ohne Ende passt überhaupt nicht in eine Anfrage.

Ein Feld vom Typ `Stream` geht als Chunks auf die Leitung: `[len][data] … [0x0000]`. Die Laufzeitbibliothek liest Ihre Quelle
direkt in den Socketpuffer und schreibt in Ihre Senke. Der Sender braucht die Gesamtgröße am Anfang nicht, und der Stream endet,
wenn seine Quelle endet. Weil das Framing allein das Ende des Streams zeigt, kann ein Relay ihn weiterleiten und ein Datenspeicher
ihn behalten, und keiner von beiden dekodiert etwas. Das Framing kostet 2 Byte je Chunk, etwa 0,2 % bei Puffern von 1 KB.
`[S(N)]` setzt eine Obergrenze für den Stream, und beide Seiten wenden die Obergrenze an.

```csharp
class Upload
{
    [D(+255)]          string name;
    [S(1_000_000_000)] Stream bytes;   // bis zu 1 GB, durch dieselben zwei Socketpuffer
}
```

![Links ist eine Datei von 1 GiB als Text-Body. Der Balken wird um ein Drittel länger, wenn base64 sie erneut kodiert. Der ganze Body ist in einem Speicherkasten, oder er geht in eine temporäre Datei. Rechts ist dieselbe Datei als AdHoc-Feld vom Typ Stream. Ihre Quelle speist einen Socketpuffer fester Größe. Ein Zug von Chunks geht zu Ihrer Senke, und der Zug endet mit der Endmarke 0x0000. Jeder Chunk ist eine Länge von 2 Byte und etwa ein Puffer Daten. Ein Tor für die Größenobergrenze, S(N), steht vor der Senke. Mehr als N Byte verursachen einen Fehlschlag, und beide Seiten prüfen das.](docs/img/readme-stream-vs-body.de-DE.svg)

→ MANUAL: [Framing von `Stream`](MANUAL.de-DE.md#stream-framing---chunked-and-interruptible) ·
[Die Größenobergrenze](MANUAL.de-DE.md#the-size-cap-of-a-conduit---sn) ·
[Ausführliches Beispiel: ein Archiv beliebiger Größe](MANUAL.de-DE.md#worked-example---delivering-an-archive-of-any-size)

<a id="the-checks-a-server-would-write-by-hand"></a>
### Die Prüfungen, die ein Server von Hand schreiben würde

Ein Text-Endpunkt nimmt jede Eingabe an, darum müssen seine Handler vieles prüfen:

- die Art der Nachricht,
- ob die Felder vorhanden sind und den richtigen Typ haben,
- die Längen von Strings und Listen,
- die Größe des Bodys,
- ob der Aufruf jetzt erlaubt ist,
- wie viele Operationen ein Client gleichzeitig ausführt,
- die Timeouts.

Der Client macht die Hälfte dieser Prüfungen noch einmal.

In AdHoc werden die Deklarationen zu Prüfungen, die laufen, bevor Ihr Handler das Pack erhält:

| Prüfung | Woher sie kommt |
|:--|:--|
| welche Nachricht das ist | die Pack-ID.<br>Wenn der Empfänger eine ID nicht dispatchen kann, schließt er die Verbindung wie eine verlorene Strecke, und eine fortsetzbare Sitzung wird geparkt.<br>Auf einer seriellen Leitung verwirft der Empfänger nur diesen Frame. |
| Felder vorhanden, mit richtigem Typ | das Layout selbst: Die Beschreibung legt die Positionen, Typen und Nullbits fest |
| Längen von Strings und Sammlungen | `[D(+N)]` und `[D(N)]`, standardmäßig 255.<br>Die C#-Laufzeitbibliothek weist einen zu langen String ab, bevor sie Speicher für ihn belegt. |
| Größe eines rohen Streams | `[S(N)]`, auf beiden Seiten |
| jetzt erlaubt, nicht veraltet | der Zustandswächter (`DISCARDED_BYSTATE`, wenn ein Pack gesendet wird) und die Epoch |
| Nebenläufigkeit | `MaxActiveInstances`.<br>Wenn ein Peer eine Instanz mehr öffnet, als die Grenze erlaubt, gilt der Peer als feindlich, und die Verbindung wird abgebrochen. |
| ein hängender Peer oder Schritt | `[ReceiveTimeout]` an der Verbindung (ein Peer ist weg) und auf einem Zustand (ein Schritt ist nicht erledigt), `[TransmitTimeout]`, `[Deadline]`, `[Idle]` |
| Wertebereiche | als Konstanten `MIN` / `MAX` veröffentlicht.<br>Ihr Code muss die Eingabe trotzdem vor einem Setter prüfen. |

![Eine vereinfachte Empfangs-Pipeline aus generierten Toren, von links nach rechts, zwischen den ankommenden Bytes und Ihrem Handler. Tor 1: Ist die Pack-ID bekannt? Tor 2: Ist das Pack im aktuellen Zustand erlaubt? Tor 3: Ist die Actor-Instanz innerhalb von MaxActiveInstances und auf der aktuellen Epoch? Tor 4: Sind Strings, Sammlungen und Streams innerhalb ihrer deklarierten Grenzen? Jedes Tor hat darunter einen roten Ausgang. Ausgang 1: Die Verbindung wird wie eine verlorene Strecke geschlossen. Eine fortsetzbare Sitzung wird geparkt. Auf einer seriellen Leitung wird nur dieser Frame verworfen. Ausgang 2: Der Fehlerhandler erhält einen Bericht. Ausgang 3: Die Verbindung wird abgebrochen, oder ein veraltetes Pack wird verworfen. Ausgang 4: als Überlauf abgewiesen. Darunter ist ein Timer-Streifen: ReceiveTimeout, TransmitTimeout, Deadline, Idle. Am Ende erhält Ihr Handler ein typisiertes Pack und den Sender des nächsten Zustands.](docs/img/readme-checks.de-DE.svg)

→ MANUAL: [Dispatch nach Wire-ID](MANUAL.de-DE.md#dispatch-by-wire-id-and-uniqueness) · [Strings](MANUAL.de-DE.md#strings) ·
[Grenzen von Sammlungen](MANUAL.de-DE.md#collection-limits-_defaultmaxlengthof) ·
[Eine Actor-Instanz öffnen und ihre Grenze](MANUAL.de-DE.md#opening-an-actor-instance-and-its-limit) ·
[Verbindungstimeouts](MANUAL.de-DE.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[Bereichskonstanten](MANUAL.de-DE.md#range-constants-in-the-generated-code)

<a id="routing-paid-once-per-socket"></a>
### Routing, einmal je Socket bezahlt

Anfrage/Antwort routet jede Anfrage nach Host und Pfad, und die Version steht in einem Pfadsegment oder einem Header. Ein Handler,
der zwei Versionen bedient, muss nach der Version verzweigen.

Ein AdHoc-Multiplexer bedient viele Verbindungen eines Hosts auf einem Port. Jeder Socket beginnt mit einem Byte: der Mux-ID des
Hosts, der anwählt. Dieses Byte wird einmal je Socket gesendet, nie je Pack. Nach diesem Byte ist der Socket eine gewöhnliche
Strecke seiner Verbindung.

Eine neue Generation eines Peers ist ein neuer Host mit eigener Verbindung. Die alte Generation bleibt eingefroren, und ein Port
bedient beide Generationen. Darum muss ein Handler nie fragen, welche Version auf der anderen Seite ist.

```csharp
interface Port : Multiplex<(Link, LinkV1)> { }   // Device und DeviceV1 wählen denselben Port an
```

Derselbe Port kann auch einen Browser bedienen. Fügen Sie dem Multiplexer `HTTP<Host>` hinzu: Das ist keine Verbindung, es sagt,
dass der Port auch die Seite des Hosts sendet und seinen WebSocket annimmt. Ein Browser und die nativen Peers verwenden dann einen
Port.

```csharp
interface LampPort : Multiplex<(Control, HTTP<Lamp>)> { }   // die Seite und WebSocket für einen Browser, einfaches TCP für Panel
```

![Oben ist Anfrage/Antwort: eine Reihe von Anfragen. Jede Anfrage beginnt vor ihrem Body mit demselben grauen Routing-Block: Methode, Pfad mit einem Versionssegment, Host. Unten ist AdHoc. Ein Multiplex-Port liest ein Byte je Socket, die Mux-ID des anwählenden Hosts, und gibt den Socket an seine Verbindung. Das Byte von Device geht an Link, und das Byte von DeviceV1 geht an das eingefrorene LinkV1. Danach trägt der Socket nur Packs.](docs/img/readme-route-once.de-DE.svg)

→ MANUAL: [Das erste Byte eines gemultiplexten Sockets](MANUAL.de-DE.md#the-first-byte-of-a-multiplexed-socket) ·
[Die Mux-ID eines Hosts](MANUAL.de-DE.md#the-mux-id-of-a-host) ·
[HTTP auf einem Multiplex-Port](MANUAL.de-DE.md#http-on-a-multiplexed-port) ·
[Mehrere Generationen hinter einem Port](MANUAL.de-DE.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[Eine neue Generation ist ein neuer Host](MANUAL.de-DE.md#a-new-generation-is-a-new-host)

<a id="middle-tiers-that-carry-what-they-cannot-read"></a>
### Mittlere Schichten, die tragen, was sie nicht lesen können

Bei Anfrage/Antwort entschlüsselt ein Proxy in der Mitte üblicherweise den Verkehr und liest alle Daten, die durch ihn gehen. Ein
Datenspeicher, der Nachrichten behält, parst sie oder behält sie als Text und parst sie bei jedem Lesen erneut.

AdHoc macht das anders:

- **Ein Attribut verschlüsselt den Transport.** Setzen Sie `[Noise]` auf eine Verbindung: `[Noise(NoiseAttribute.Pattern.NK)]`,
  `IK`, `XX` oder `KK`. Beide Enden der Verbindung handeln dann mit einem Noise-Handshake Schlüssel aus und versiegeln jeden Record
  mit ChaCha20-Poly1305. Die statischen Schlüssel gehören Ihnen: Die generierte Region „The keys of Noise“ gibt sie zurück, aus
  einer Datei oder aus der Umgebung. Ohne `[Noise]` hat der Transport keine zusätzlichen Kosten. TLS liegt unter dem Transport und
  auch unter `[Noise]`. Ihr Code wählt TLS für jede Verbindung:
  [Verschlüsselung und Authentifizierung](MANUAL.de-DE.md#encryption-and-authentication).
- **TLS oder Noise ist eine Frage des Vertrauens, nicht der Kryptografie.** TLS ist eine gute Wahl, wenn die Seiten sich nicht
  kennen. Dann beziehen sie ihr Vertrauen von einem Dritten: Zertifikate, Zertifizierungsstellen, Domänennamen. Noise ist eine gute
  Wahl, wenn beide Enden Ihnen gehören und Sie die Schlüssel selbst vergeben. Die Schlüssel sind in den Client integriert oder
  kommen mit der Adresse, die der Client anwählt. Dann müssen Sie keine Zertifikate erneuern und keine Versionen und Chiffren
  aushandeln. TLS mit einem gepinnten Zertifikat gibt dieselbe Art von Vertrauen, braucht aber mehr Wartung:
  [Auswählen, was Sie einschalten](MANUAL.de-DE.md#choosing-what-to-switch-on).
- **Komprimierung und Verschlüsselung des Inhalts sind Deklarationen.** `[Zstd]`, `[ChaCha20]` und Ihre eigenen Stufen sind
  Attribute an einem Feld, einem Pack oder einer Verbindung. Wenn ein Pack nie länger als 1024 Byte sein kann (die Standardgrenze),
  entfernt AdHocAgent seine Komprimierungsstufe.
- **Ein Relay leitet versiegelte Bytes weiter.** Auf einer virtuellen Verbindung läuft die Kette von Ende zu Ende. Das generierte
  Relay leitet die Bytes ohne Schema, ohne Schlüssel und mit konstantem Speicher weiter.
- **Ein Datenspeicher behält, was er nicht lesen kann.** Mit einem Trim kann ein Datenspeicher eine Nutzlast als rohe Bytes
  behalten, auch wenn die Nutzlast komprimiert und verschlüsselt ist. Die ferne Seite erhält trotzdem das typisierte Objekt.
- **Die Kosten sind bekannt.** Eine Chiffre je Pack fügt jedem Pack 12 unverschlüsselte Bytes hinzu. `[ChaCha20]` allein gibt
  Vertraulichkeit, aber keine Integrität.

→ MANUAL: [Schlüssel einer Chiffre](MANUAL.de-DE.md#keys-of-a-cipher) · [Integrierte Stufen](MANUAL.de-DE.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[Was die integrierten Stufen garantieren](MANUAL.de-DE.md#what-the-built-in-stages-guarantee) ·
[Virtuelle Verbindungen und Relays](MANUAL.de-DE.md#virtual-connections-and-relays) · [Trims](MANUAL.de-DE.md#trims)

<a id="where-text-and-requestresponse-still-win"></a>
### Wo Text und Anfrage/Antwort weiterhin gewinnen

Ein Binärprotokoll, dessen Felder an ihrer Position erkannt werden, hat echte Kosten:

- **Die Bytes beschreiben sich nicht selbst.** Auf der Leitung identifizieren nur eine Pack-ID und die Feldpositionen die Daten.
  Auf einem Multiplex-Port identifiziert außerdem ein Byte, die Mux-ID des Hosts, den Peer. Ohne die Beschreibung können Sie ein mitgeschnittenes
  Paket nicht lesen.
- **Sie können ein Feld nicht an Ort und Stelle hinzufügen.** Wenn Sie ein Feld hinzufügen, entfernen oder umordnen, erhalten Sie
  ein anderes Pack, und Sie müssen beide Enden zusammen neu generieren und bereitstellen. Peers, die Sie nicht aktualisieren können,
  bleiben auf einer eingefrorenen Generation. Das funktioniert für Peers, die Sie aufzählen können, aber nicht für ein offenes
  Ökosystem mit beliebig vielen Generationen.
- **Ein Varint braucht seine Basis an der richtigen Stelle.** Mit seiner Basis an der falschen Stelle kann ein Varint mehr kosten
  als ein Feld fester Breite. Für Werte, die gleichmäßig über einen Bereich verteilt sind, verwenden Sie `[MinMax]`, keinen Varint.
  Ein Varint bringt nur dort einen Vorteil, wo sich Werte häufen ([Weniger Bytes auf der Leitung](#fewer-bytes-on-the-wire) zeigt
  beides).

In diesen Fällen ist Text-Anfrage/Antwort die einfachere Wahl:

- öffentliche APIs für Clients, die Sie nicht kennen,
- Verkehr, den Menschen mit generischen Werkzeugen untersuchen,
- kleine, seltene Aufrufe.

Siehe [Wann AdHoc nicht das richtige Werkzeug ist](#when-adhoc-is-not-the-right-tool).

→ MANUAL: [Wie Packs und Peers auf der Leitung unterschieden werden](MANUAL.de-DE.md#how-packs-and-peers-are-told-apart-on-the-wire) ·
[Die Reihenfolge der Felder ist Teil des Wire-Formats](MANUAL.de-DE.md#the-order-of-fields-is-part-of-the-wire-format) ·
[Wann getrennte Generationen passen](MANUAL.de-DE.md#when-separate-generations-fit) · [Wann Varint verliert](MANUAL.de-DE.md#when-varint-loses)

<a id="packs-that-cost-almost-nothing"></a>
## Packs, die fast nichts kosten

*Wie AdHoc ein Pack günstig macht. Ein Pack kann nur aus seiner ID bestehen, seine kleinen Werte können sich Bits teilen, und es
kann eine Zahl sein oder kein Objekt haben.*

Normalerweise ist ein Pack ein Objekt: Der Sender belegt Speicher dafür, füllt und serialisiert es, und der Empfänger parst die
Bytes in ein anderes Objekt. Wo die Daten es zulassen, entfernt AdHoc diese Kosten, und der Generator trifft die meisten dieser
Entscheidungen für Sie.

| Was | Was es ist | Auf der Leitung | Im Speicher |
|:--|:--|:--|:--|
| [Leeres Pack](#empty-packs-a-message-that-is-only-its-id) | ein Pack ohne Felder, das ein Zweig sendet | nur seine Pack-ID | keine Speicherbelegung je Pack |
| [Bitfelder](#bit-fields-small-values-share-the-packs-bits) | jedes Feld, dessen Codes in 7 Bit passen: `bool`, `bool?`, kleine Enums und Bereiche | je 1 bis 7 Bit, zusammengepackt | im Pack, als gewöhnliche Werte gelesen |
| [Value Pack](#value-packs-a-pack-that-is-a-number) | ein Pack, dessen Felder in 64 Bit passen | seine ID und seine Bits, auf volle Bytes aufgerundet | eine Ganzzahl: kein Objekt, kein Zeiger |
| [Leeres Pack mit Header](#beyond-64-bits-an-empty-pack-with-a-header) | Werte, die für ein Value Pack zu breit sind, allein als Headerfelder eines leeren Packs gesendet | seine ID und die Headerbits | kein Objekt<br>Werte in der Sendewarteschlange<br>eine Sicht auf den Empfangspuffer |
| [Pack ohne Implementierung](#packs-without-implementation-straight-into-your-own-structures) | eine Schnittstelle über Ihren eigenen Objekten | dieselben Bytes wie jedes Pack | kein generiertes Objekt: Die Bytes gehen direkt in Ihre Strukturen |

<a id="empty-packs-a-message-that-is-only-its-id"></a>
### Leere Packs: eine Nachricht, die nur ihre ID ist

Ein **leeres Pack** ist eine Klasse ohne Felder, die ein Zweig sendet. Oft ist die einzige Information, dass etwas geschehen ist:
ein Ereignis, ein Befehl, eine Bestätigung oder ein Zustandsübergang. In einem solchen Fall ist das leere Pack selbst die
Information:

```csharp
/// <see cref="InCS"/>
struct Server : Host
{
    public class Shipped { }        // ein leeres Pack: das Ereignis selbst
}

interface Link : Connects<Client, Server>
{
    [L____________<Waiting, Client.Order>]
    struct Start { }

    [____________R<Start, Server.Shipped>]      // das leere Pack bringt die Konversation weiter
    struct Waiting { }
}
```

![Drei Bereiche. Sie deklarieren public class Shipped { } ohne Felder und den Zweig [____________R<Start, Server.Shipped>] im Zustand Waiting. Dieser Zweig ist ein Übergang ohne Daten. Auf der Leitung ist ein gewöhnliches Pack eine ID und danach seine Felder. Ein leeres Pack ist nur die ID: ein Byte, solange die IDs der Verbindung hineinpassen. Der generierte Empfänger ist Shipped.Handler.ONE, die einzige Instanz, und es gibt nichts zu lesen. Das Pack bringt den Zustandsautomaten von Waiting nach Start, ohne Speicherbelegung je Pack. Unten: Eine Million Packs Shipped kosten eine Million IDs auf der Leitung und keine Objekte. Als Feldtyp wird ein leeres Pack zu einem bool: vorhanden oder nicht vorhanden. Eine leere Klasse, die kein Zweig sendet, ist ein Konstantensatz, kein Pack.](docs/img/readme-empty-pack.de-DE.svg)

- **Nur die ID geht auf die Leitung.** Alle Pack-IDs einer Verbindung haben dieselbe feste Breite: ein Byte, solange die größte
  ID in ein Byte passt. Ein leeres Pack fügt nach der ID nichts hinzu.
- **Es wird kein Speicher belegt.** Eine Million Packs `Shipped` kosten eine Million IDs auf der Leitung und keine Objekte im
  Speicher.
- **Ein leeres Pack bringt den Zustandsautomaten weiter.** In einem Zweig ist ein leeres Pack ein Übergang ohne Daten (oben
  `Waiting` → `Start`). Der generierte Code an beiden Enden prüft es wie jedes andere Pack.
- **Als Feldtyp wird ein leeres Pack zu `bool`.** Ein Feld, dessen Typ ein leeres Pack ist, kann nur vorhanden oder nicht
  vorhanden sein, also ersetzt AdHocAgent den Typ durch `bool` und zeigt eine Warnung an. Eine leere Klasse, die kein Zweig
  sendet, ist kein Pack, sondern ein Konstantensatz: ein Ort für Konstanten und verschachtelte Deklarationen.

→ MANUAL: [Leere Packs](MANUAL.de-DE.md#empty-packs) · [Ein leeres Pack als Feldtyp](MANUAL.de-DE.md#an-empty-pack-as-a-field-type)

<a id="bit-fields-small-values-share-the-packs-bits"></a>
### Bitfelder: Kleine Werte teilen sich die Bits des Packs

In **jedem** Pack bekommt ein kleines Feld kein eigenes Byte. Ein Feld ist klein, wenn alle seine Werte in 7 Bit passen, und bei
einem optionalen Feld zählt „kein Wert“ als ein weiterer Wert. Kleine Felder kommen in den **Bitspeicher** des Packs, wo ihre Bits
zusammengepackt werden. Die Summe wird nur einmal auf volle Bytes aufgerundet, für das ganze Pack.

```csharp
enum Gear { Park, Drive, Reverse }

public class Status
{
    long                    at;         // 8 Byte, fest
    bool                    ignition;   // 1 Bit
    bool?                   door_open;  // 2 Bit: false, true, kein Wert
    Gear                    gear;       // 2 Bit: 3 Werte
    Gear?                   wanted;     // 2 Bit: 3 Werte + kein Wert
    [MinMax(0, 100)] byte   fuel_pct;   // 7 Bit: 101 Werte
    [MinMax(-20, 20)] sbyte tilt;       // 6 Bit: 41 Werte
    [D(+32)] string         driver;     // ein String: kein Bitfeld
}
```

![Oben: das Pack Status auf der Leitung. Es hat seine ID und die 8 Byte des Felds at vom Typ long. Dann folgen 3 Byte Bitspeicher, ein Byte mit Nullbits und der String driver. Darunter zeigt eine vergrößerte Ansicht den Bitspeicher als 24 Bit in drei Bytes. Bit 0 kommt zuerst, und die Felder stehen in der Reihenfolge der Deklaration. Feld ignition: 1 Bit (bool). Feld door_open: 2 Bit (bool?: false, true, kein Wert). Feld gear: 2 Bit (Gear). Feld wanted: 2 Bit (Gear?). Feld fuel_pct: 7 Bit (0 bis 100), die in Byte 1 weiterlaufen. Feld tilt: 6 Bit (-20 bis 20), die in Byte 2 weiterlaufen. Dann werden 4 Bit nicht genutzt. Jedes Feld enthält seinen Code, das heißt den Wert minus min. „Kein Wert“ ist ein weiterer Code im Feld. Unten: Sechs kleine Felder mit je einem Byte würden 6 Byte belegen. Im Bitspeicher belegen sie 3 Byte, und 20 Bit werden genutzt.](docs/img/readme-bit-storage.de-DE.svg)

- **Was zu einem Bitfeld wird:**
  - `bool` (1 Bit),
  - `bool?` (2 Bit: false, true, kein Wert),
  - ein Enum mit höchstens 128 Codes (bei einem optionalen Enum ist der Code für „kein Wert“ einer dieser 128),
  - eine Zahl, deren Spanne aus `[MinMax]`, plus eins für „kein Wert“, wenn die Zahl optional ist, unter 128 bleibt.

  Das Feld belegt die kleinste Anzahl Bits, die seinen größten Code aufnimmt.
- **„Kein Wert“ kostet einen Code, kein Byte.** Ein optionales Bitfeld hält sein Fehlen als weiteren Code in seinen eigenen Bits.
  `Gear?` mit drei Werten belegt trotzdem 2 Bit.
- **Das Pack bestimmt die Anzahl der Bytes, nicht das Feld.** Die sechs kleinen Felder oben belegen 20 Bit, also belegen sie
  zusammen 3 Byte auf der Leitung.
- **Ihr Code sieht gewöhnliche Typen.** Die Getter und Setter verwenden `bool`, `bool?`, `Gear` und `byte`. Die Bits bleiben im
  generierten Code und auf der Leitung.

→ MANUAL: [Bitfelder](MANUAL.de-DE.md#bit-fields-small-values-share-the-packs-bits) ·
[Ein primitives Feld mit MinMax einengen](MANUAL.de-DE.md#narrowing-a-primitive-field-with-minmax) ·
[Fehlende Werte auf der Leitung](MANUAL.de-DE.md#absent-values-on-the-wire) ·
[Der Aufbau eines Packs auf der Leitung](MANUAL.de-DE.md#the-layout-of-a-pack-on-the-wire)

<a id="value-packs-a-pack-that-is-a-number"></a>
### Value Packs: ein Pack, das eine Zahl ist

Ein Pack, dessen Felder zusammen in 64 Bit passen, ist ein **Value Pack**. Der Generator macht daraus eine Ganzzahl, ohne Objekt,
ohne Speicherbelegung auf dem Heap und ohne Indirektion. Das gilt immer in C#, Java, Rust, Go, C++ und C, und in TypeScript,
solange das Pack in 53 Bit passt. Sie markieren ein Value Pack nicht selbst: Der Generator findet es.

```csharp
class Position                      // 48 Bit: ein Value Pack
{
    float x;
    byte  layer;
    byte  flags;
}

class Status                        // 6 Bit: ein Value Pack
{
    [MinMax(0, 7)] byte priority;   // 3 Bit
    bool                is_leader;  // 1 Bit
    [MinMax(0, 3)] byte mode;       // 2 Bit
}

public class Order
{
    ulong              id;
    Status             status;      // 6 Bit innerhalb von Order
    Position           at;
    [D(16)] Position[] route;       // bis zu 16 Value Packs: 16 Zahlen, keine Objekte
}
```

![Links: ein gewöhnliches Pack Point3 mit drei floats, 96 Bit. Ein Array dieser Packs hält eine Referenz je Element. Jede Referenz zeigt auf ein eigenes Objekt mit einem Header und den Feldern x, y und z. Jedes Element kostet eine Speicherbelegung, einen Header und einen zu verfolgenden Zeiger. Rechts: das Value Pack Position mit einem float x, einem byte layer und einem byte flags, 48 Bit. Ein Array dieser Packs ist ein Array von 64-Bit-Zahlen, mit x, layer und flags in festen Slots und 16 nicht genutzten Bits. Jedes Element ist eine Ganzzahl, ohne Objekt und ohne Zeiger, und es wird als Wert kopiert. Unten: dasselbe Value Pack in drei Sprachen, mit denselben Bytes auf der Leitung: die Pack-ID und 6 Byte. In C# ist es eine partial struct Position über einem ulong Value, mit einer Eigenschaft für jedes Feld. In Java ist es @Position long pos, mit statischen get, set und New, und es gibt nie ein Objekt. In TypeScript ist es type Position = number, und eine Klasse nur über 53 Bit.](docs/img/readme-value-pack.de-DE.svg)

- **Was zählt:**
  - `bool`: 1 Bit,
  - Ganzzahlen, `float` und `double`: ihre Breite, oder weniger mit `[MinMax]`,
  - `char`: 16 Bit,
  - ein Enum: die Breite seines Codes,
  - `DateTime`: 64 Bit,
  - ein anderes Value Pack: seine eigene Breite.

  Ein Pack, das nur dank seiner Bereiche aus `[MinMax]` in 64 Bit passt, ist ebenfalls ein Value Pack. Strings, Sammlungen,
  `Binary` und Streams sind nie Teil eines Value Packs.
- **Auf der Leitung.** Wenn Sie ein Value Pack allein senden, geht es als seine ID und seine Bits, auf volle Bytes aufgerundet,
  auf die Leitung. Zum Beispiel belegt das eigene 23-Bit-Pack `Progress` von AdHoc eine ID und 3 Byte.
- **Dasselbe Pack in allen Sprachen, mit denselben Bytes.** Zum Beispiel:
  - C#: eine `partial struct` über einer vorzeichenlosen Ganzzahl, mit einer Eigenschaft für jedes Feld.
  - Java: Das Pack ist eine Annotation an einem primitiven Typ, `@Position long`, mit statischen Zugriffsfunktionen. Der generierte Code legt nie ein Objekt dafür an.
  - TypeScript: Das Pack *ist* eine `number` (eine Klasse nur über 53 Bit).

  Code, der das Pack verwendet, sieht in Java und TypeScript gleich aus:

  ```java
  @Position long pos = Position.New.of( 1.5f, (char) 3, (char) 4 );   // Felder in der Reihenfolge der Deklaration
  pos = Position.set.x( pos, 2.5f );                                   // ein Wert: Der Setter gibt das neue Pack zurück
  float x = Position.get.x( pos );
  ```

- **Überall, wo ein Typ stehen kann.** Ein Value Pack kann ein Feld, ein Array-Element, ein Schlüssel oder Wert einer Map oder ein
  Element eines Sets sein. Ein Array von Value Packs ist ein Array von Zahlen. Ein Nullable-Value-Pack erhält einen Code `NULL`, der
  außerhalb seines Bereichs liegt.
- **Intelligentes Abflachen.** Ein Feld, dessen Typ ein Value Pack mit nur einem Feld ist, erhält den Typ dieses einen Felds. Wenn
  Sie zum Beispiel `class Temperature { float celsius; }` als `Temperature measurement;` verwenden, macht der Generator daraus
  `float measurement`. Ein Nullable-Feld bleibt ein Nullable-Feld.

→ MANUAL: [Value Packs](MANUAL.de-DE.md#value-packs) · [Wie ein Value Pack aufgebaut ist](MANUAL.de-DE.md#how-a-value-pack-is-laid-out) ·
[Intelligentes Abflachen](MANUAL.de-DE.md#smart-flattening) ·
[Das generierte Value Pack in jeder Sprache](MANUAL.de-DE.md#the-generated-value-pack-in-each-language) ·
[Mit einem Value Pack in Java und TypeScript arbeiten](MANUAL.de-DE.md#working-with-a-value-pack-in-java-and-typescript)

<a id="beyond-64-bits-an-empty-pack-with-a-header"></a>
### Über 64 Bit hinaus: ein leeres Pack mit Header

Ein Value Pack kann höchstens 64 Bit haben. Drei Koordinaten (`float x, y, z`, 12 Byte) ergeben ein gewöhnliches Pack, das für
jedes gesendete Pack ein Objekt kostet. Um diese Kosten zu vermeiden, verwenden Sie ein **leeres Pack**, das die Werte in einem
**Header** trägt.

```csharp
class Position { }                              // ein leeres Pack: Nur seine ID wird übertragen

interface Link : Connects<Station, Drone>
{
    class XYZ : HeaderFor<Position>             // die Koordinaten fahren im Header mit
    {
        public float x;
        public float y;
        public float z;
    }

    [____________r<Position>]
    struct Live { }
}
```

![Zwei Zeilen. Oben: ein gewöhnliches Pack Point3 mit drei floats. Der Sender legt new Point3() an, ein Objekt je Nachricht, und die Warteschlange hält eine Referenz. Die Leitung trägt die Pack-ID und x, y, z. Der Empfänger legt vor dem Handler ein weiteres new Point3() an. Unten: ein leeres Pack Position mit dem Header XYZ : HeaderFor<Position>, der float x, y und z enthält. Der Aufruf send(x, y, z, ...) übergibt drei Zahlen, und die Warteschlange hält die Werte. Die Leitung trägt dieselben Bytes: die Pack-ID und 12 Byte. Der Empfänger übergibt dem Handler eine Sicht des Headers XYZ auf den Empfangspuffer, und der Handler liest daraus x(), y() und z(). Darunter: Auf keiner Seite gibt es ein Objekt. Headerfelder sind einzelne primitive Typen, die nicht `null` sein können, und MinMax ist erlaubt. Lesen Sie die Werte im Handler, denn das nächste Pack überschreibt die Sicht.](docs/img/readme-header-trick.de-DE.svg)

- **Als Zahlen gesendet.** Das generierte `send` von `Position` nimmt `x`, `y` und `z` als Parameter und legt sie als Werte in die
  Sendewarteschlange der Verbindung. Es wird kein Pack-Objekt angelegt, denn ein leeres Pack hat kein Objekt.
- **Als Sicht empfangen.** Auch die empfangende Seite legt kein Objekt an. Ihr Handler erhält den Header als Sicht auf den
  Empfangspuffer und liest `x()`, `y()` und `z()` direkt daraus. Lesen Sie die Werte im Handler, denn das nächste Pack
  überschreibt sie.
- **Dieselben Bytes.** Auf der Leitung ist das Pack seine ID und 12 Byte, dieselben Kosten wie ein Pack `{ float x, y, z; }`. Wie
  jedes Feld kann ein Headerfeld mit `[MinMax]` schmaler werden.
- **Die Regeln für Header gelten.** Headerfelder sind einzelne primitive Typen, die nicht `null` sein können: `bool`, Ganzzahlen,
  `float`, `double`. Strings, Arrays und verschachtelte Packs sind nicht erlaubt. Ein Header, den Sie in einer Verbindung
  deklarieren, gilt in beiden Richtungen dieser Verbindung.

→ MANUAL: [Ein leeres Pack mit einem Header](MANUAL.de-DE.md#an-empty-pack-with-a-header-values-without-an-object) ·
[Pack-Header](MANUAL.de-DE.md#pack-headers-headerfor) · [Leere Packs](MANUAL.de-DE.md#empty-packs)

<a id="packs-without-implementation-straight-into-your-own-structures"></a>
### Packs ohne Implementierung: direkt in Ihre eigenen Strukturen

Sie können jedes Pack **mit** einer Implementierung oder **ohne** eine erhalten, und Sie wählen das für jeden Host, jede Sprache,
jedes Pack und sogar jedes Feld. Mit einer Implementierung (`+`, der Standardwert) liefert der Generator eine Klasse, die die Daten
hält. Ohne Implementierung (`-`) liefert der Generator nur eine Schnittstelle, und Ihre eigenen Objekte implementieren sie:

- Wenn ein Pack empfangen wird, ruft der Parser für jedes Feld einen Ihrer **Setter** auf, während er das Feld aus dem Socketpuffer
  dekodiert.
- Wenn ein Pack gesendet wird, ruft der Serialisierer für jedes Feld einen Ihrer **Getter** auf, während er das Feld in den
  Socketpuffer schreibt.

Es wird kein generiertes Objekt angelegt, und keine Seite behält eine Kopie des Packs. Die Daten gehen aus dem Socketpuffer direkt
in Ihre Strukturen: Ihre Datensätze, Spalten, Ringpuffer und Sammlungen. Wenn Sie senden, gehen die Daten aus diesen Strukturen
direkt zurück in den Socketpuffer.

![Zwei Zeilen. Jede Zeile zeigt beide Richtungen eines Packs. Obere Zeile, konkret (+): Der Empfangspuffer gibt die Bytes an den generierten Parser. Der Parser füllt ein generiertes Pack-Objekt, und dann liest Ihr Code es. Zum Senden füllt Ihr Code ein generiertes Pack-Objekt, und der Serialisierer kopiert es in den Sendepuffer. Untere Zeile, abstrakt (-): Der Parser ruft Setter an Ihrem eigenen Objekt auf, Feld für Feld, wenn die Bytes ankommen. Zum Senden ruft der Serialisierer Getter an Ihrem Objekt auf, Feld für Feld. In beiden Richtungen gibt es kein generiertes Pack-Objekt.](docs/img/dev-10-impl-modes.de-DE.svg)

```csharp
/// <see cref='InJAVA'/>--          // Java: jedes Pack dieses Hosts ohne Implementierung
struct Broker : Host { }
```

Das erste Zeichen nach dem Marker legt fest, wer die Daten hält, und das zweite legt fest, ob der Generator die Methoden für
Gleichheit und Hash liefert. `++` und `+-` sind konkret, und `-+` und `--` sind abstrakt. Dann teilt Ihr Code dem generierten
`_Allocator` mit, welches Ihrer Objekte jedes Pack empfängt:

```java
Broker._Allocator.DEFAULT.new_Producer_Append = receiver -> myLog.nextSlot();   // ein eingehendes Producer.Append landet in Ihrem Objekt
```

- **Arrays kommen in Fenstern an.** Ihr Code erhält ein Array aus Ein-Byte-Elementen (`Binary`, `byte`, ein Ein-Byte-Enum) als
  Fenster des Empfangspuffers selbst. Ihr Code kann dann einen vollen Block in einem Vorgang in seinen Ringpuffer, seine Spalte
  oder seine Datei kopieren. Arrays aus breiteren Elementen, die so auf die Leitung gehen, wie sie gespeichert sind, kommen in
  Fenstern aus vollen Elementen an. Bitgepackte Elemente kommen in vollen Gruppen zu acht an.
- **Ein Modell, nicht zwei.** Ein Datenbankhost, ein Broker oder eine Clientbibliothek behält die eigenen Strukturen und erhält
  eine Netzwerkschicht. Es ist kein zweites Modell nötig, das synchron bleiben muss, und keine Umwandlung jedes Packs in jeder
  Richtung.
- **Je Host, nicht je Protokoll.** Dasselbe Pack kann auf dem Host, der es mit einem bestehenden System verbindet, abstrakt sein
  und auf einem neuen Client konkret. Die Bytes auf der Leitung sind in beiden Fällen dieselben.

→ MANUAL: [Implementierungsmodifizierer](MANUAL.de-DE.md#implementation-modifiers-who-holds-the-data) ·
[+ oder - wählen](MANUAL.de-DE.md#choosing--or---generated-objects-or-your-own-structures) ·
[Implementierung steuern](MANUAL.de-DE.md#implementation-management-host-pack-and-field-rules) ·
Rezept [R15. Direkt in Ihre eigenen Datenstrukturen einlesen](#r15-ingest-straight-into-your-own-data-structures)

<a id="virtual-connections-through-hosts-that-cannot-read"></a>
## Virtuelle Verbindungen: durch Hosts, die nicht lesen können

*Zwei Hosts kommunizieren, als hätten sie eine direkte Verbindung, aber ihre Bytes gehen durch Relays, die sie weder parsen noch
die Schlüssel halten.*

Manche Hosts erreichen ihren Peer nur über einen mittleren Host. Zum Beispiel:

- Ein Browser erreicht einen Server nur über ein Gateway.
- Ein Techniker erreicht ein Fahrzeug nur über das Backend.
- Ein Gerät hinter NAT ist nur über einen Broker erreichbar.

Normalerweise dekodiert der mittlere Host jede Nachricht und kodiert sie erneut, also braucht er jedes Schema, jeden Schlüssel und
Speicher für die größte Nachricht. Außerdem müssen Sie ihn nach jeder Änderung des Protokolls neu erstellen. In AdHoc deklarieren
Sie beide Enden und die Hosts dazwischen. Jeder mittlere Host erhält ein generiertes **Relay**, das die Bytes weiterleitet, aber
nicht liest:

```csharp
interface ViewerToEdge : Connects<Viewer, Edge> { [_____lr_____<Beat>] struct One { } }   // physische Abschnitte
interface EdgeToHub    : Connects<Edge, Hub>    { [_____lr_____<Beat>] struct One { } }
interface HubToServer  : Connects<Hub, Server>  { [_____lr_____<Beat>] struct One { } }

[Zstd, ChaCha20]                                                        // Ende-zu-Ende: Die Relays tragen Chiffretext
interface ViewerToServer : VirtuallyConnects<Viewer, Server, (Edge, Hub)>
{
    [L____________<Live, WatchSub>]
    struct Start { }

    [____________r<WatchEvent>]
    [L____________<Start, WatchUnsub>]
    struct Live { }
}
```

Mit `ADHOC_VERBOSE=1` zeigt AdHocAgent die Route, die er gefunden hat: `The virtual connection ViewerToServer (…) is routed Viewer → Edge →
Hub → Server over ViewerToEdge + EdgeToHub + HubToServer`.

![Vier Hosts in einer Reihe. Viewer: ein Browser in TypeScript. Edge: ein öffentliches Gateway in Java. Hub: ein interner Router in Java. Server: privat, in Java. Physische Abschnitte: WebSocket von Viewer zu Edge und TCP von Edge zu Hub und von Hub zu Server. Edge und Hub führen je ein generiertes Relay aus. Darüber verbindet ein gestrichelter violetter Bogen Viewer und Server. Das ist ViewerToServer, eine Verbindung von Ende zu Ende, mit denselben Actors, Zustandsautomaten, RPC und Sitzungen wie auf einer direkten Strecke. Beide Endpunkte halten die Actors, Zustände und Packs, und sie führen die Kette aus Zstd und ChaCha20 aus. Unter den Abschnitten: Jeder physische Abschnitt trägt versiegelte Chunks vieler Tunnel. Jeder Chunk beginnt mit einer Tunnel-ID (ein Byte bei MaxTunnels 256). Nach der ID folgen Bytes, die das Relay nie dekodiert. Drei Fakten. Erstens: Das Relay hält kein Schema und keine Schlüssel, und es verwendet einen einzigen Speicherbereich für eine Nutzlast beliebiger Größe. Zweitens: Nach einer Protokolländerung erstellen Sie beide Endpunkte neu, und die Relays bleiben, wie sie sind. Drittens: Eine Kette auf der Verbindung läuft nur an ihren beiden Enden: ChaCha20 verbirgt, und ein MAC fügt Integrität hinzu.](docs/img/readme-vc-overview.de-DE.svg)

- **Eine gewöhnliche Verbindung, von Ende zu Ende.** `Viewer` und `Server` erhalten dieselben Packs, Actors, Zustandsautomaten,
  RPC, Fristen, Gruppen und garantierte Zustellung wie auf einer direkten Verbindung. Die mittleren Hosts sind nicht Teil der
  Konversation.
- **Relays, die nicht lesen können.** Jeder Host auf dem `PATH` erhält ein generiertes `Relay`. Das Relay bewegt die Chunks des
  Tunnels von einer Verbindung zur anderen und dekodiert sie nicht. Es hat kein Schema der Packs darin, keine Schlüssel und keinen
  Puffer für eine volle Nachricht. Eine Nutzlast beliebiger Größe geht mit konstantem Speicher hindurch. Ein langsames fernes Ende
  bremst auch das nahe Ende, also füllt sich der mittlere Host nicht mit Daten.
- **Nach einer Protokolländerung nur die Endpunkte neu erstellen.** Die Relays wissen nichts über die Packs, die durch sie gehen,
  also generieren Sie die Relays nicht neu und stellen sie nicht neu bereit, wenn sich diese Packs ändern.
- **Ende-zu-Ende-Komprimierung und -Verschlüsselung.** Eine Kette auf der virtuellen Verbindung läuft nur an ihren beiden Enden,
  also tragen die Relays mit `[Zstd, ChaCha20]` oben komprimierten Chiffretext. `ChaCha20` verbirgt, authentifiziert aber nicht.
  Für Integrität fügen Sie eine eigene MAC-Stufe hinzu.
- **Viele Tunnel auf einer Trägerverbindung.** Die Bytes einer virtuellen Verbindung zwischen ihren beiden Hosts bilden einen
  **Tunnel**, und viele Tunnel teilen sich die physischen Abschnitte. `MaxTunnels` legt fest, wie viele Tunnel gleichzeitig offen
  sein können, und auch die Breite der Tunnel-ID auf der Leitung:

  | `MaxTunnels` | Tunnel-ID |
  |:--|:--|
  | 1 | keine ID |
  | 256 (der Standardwert) | ein Byte |
  | 65 536 | zwei Byte |

- **Viele Hops, in beliebiger Reihenfolge.** `PATH` ist ein Host oder ein Tupel von Hosts, in beliebiger Reihenfolge. Aus diesen
  Hosts findet AdHocAgent die eine physische Kette von `L` nach `R`. AdHocAgent bricht den Lauf ab, wenn die Kette nicht existiert,
  mehrdeutig ist oder zweimal durch einen Host geht.
- **Nur eine Pipe.** Ein `VirtuallyConnects` mit leerem Rumpf ist ein roher Bytetunnel für ein eigenes Protokoll.

Wo es nützlich ist: [R6. Ein Gateway, das nie eine Schemaaktualisierung braucht](#r6-a-gateway-that-never-needs-a-schema-update) ·
[R3. Ein öffentlicher Port für viele Dienste](#r3-one-public-port-for-many-services) ·
[R17. Eine nutzlastblinde mittlere Schicht](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing).

→ MANUAL: [Virtuelle Verbindungen und Relays](MANUAL.de-DE.md#virtual-connections-and-relays) ·
[Eine virtuelle Verbindung deklarieren](MANUAL.de-DE.md#declaring-a-virtual-connection) ·
[Wie der Agent die Route findet](MANUAL.de-DE.md#how-the-agent-finds-the-route) ·
[MaxTunnels und MaxStream_KiloBytes](MANUAL.de-DE.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay: das Laufzeitprimitiv auf einem Relay-Host](MANUAL.de-DE.md#relay-the-runtime-primitive-on-a-relay-host) ·
[Transformationsketten über einen Tunnel](MANUAL.de-DE.md#transform-chains-over-a-tunnel)

<a id="why-generate-code-from-a-description"></a>
## Warum Code aus einer Beschreibung generieren

*Wie andere Codegeneratoren generiert AdHoc Code aus einer Beschreibung in einer domänenspezifischen Sprache (DSL), und die
bekannten Vorteile dieser Methode gelten. Aber eine AdHoc-Beschreibung deckt das ganze System ab, nicht nur seine Nachrichten,
also gehen die Vorteile weiter.*

Wenn Sie ein Protokoll von Hand schreiben, schreiben Sie es viele Male:

- einen Encoder und einen Decoder für jede Nachricht in jeder Sprache,
- einen Dispatch-`switch` für jede Verbindung,
- einen Zustandsautomaten auf jeder Seite,
- den Code für Neuverbinden und erneutes Senden.

Dieser ganze Code muss übereinstimmen. Mit einer Beschreibung deklarieren Sie alles einmal, und ein Generator schreibt den Code.
Die Tabelle zeigt, was die vier üblichen Vorteile von Code, der aus einer DSL-Beschreibung generiert wird, in AdHoc bedeuten:

| Üblicher Vorteil | In AdHoc |
|:--|:--|
| Weniger Code, den Sie von Hand schreiben | Sie schreiben Serialisierer, Parser, Dispatch, Zustandsautomaten und Sitzungsverwaltung nicht von Hand. Ihr Code kommt in markierte Einfügepunkte. |
| Weniger Fehler | Bevor etwas Ihren Computer verlässt, kompiliert AdHocAgent die Beschreibung und prüft sie gegen alle AdHoc-Regeln. Der Generator generiert beide Enden einer Verbindung aus derselben Deklaration. |
| Dieselbe Implementierung überall | Eine Beschreibung liefert Code für jeden Host, in jeder Sprache dieses Hosts (C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart und Python). Dieser ganze Code schreibt dieselben Bytes. |
| Ein Ort für Änderungen | Sie bearbeiten die Beschreibung, sehen, welche Hosts die Bearbeitung betrifft, generieren den Code neu und stellen ihn bereit. Ihr eigener Code bleibt erhalten. |

![Eine Beschreibung, von links nach rechts. Eine orange Karte: MyProtocol.cs, eine C#-Datei. Sie deklariert Packs und Felder, Hosts und Sprachen, Verbindungen, Actors, Zustände und Zweige, Sitzungen und garantierte Packs, Streams, Ketten und Trims, virtuelle Verbindungen und Ports. Ein grauer Kasten AdHocAgent: Auf Ihrem Computer kompiliert Roslyn die Datei. AdHocAgent prüft sie gegen alle AdHoc-Regeln und schreibt die Nummerntabellen in die Datei. Beim ersten Fehler stoppt der Lauf, und nichts wird hochgeladen. Ein violetter Kasten Generator in der Cloud: Code für jeden Host in jeder Sprache dieses Hosts. Drei gelbe Hostkarten: Device in C#, Server in Java, Browser in TypeScript. Jede Karte hat dasselbe Pack Reading, dieselben Konstanten MIN, MAX und STR_LEN_MAX, denselben Zustandsautomaten und denselben 15-Byte-Streifen. Unten führt ein gestrichelter Pfad bei jeder späteren Änderung von der Beschreibung zurück zu den Hosts. Sie bearbeiten MyProtocol.cs, AdHocAgent .cs~ zeigt die Hosts, die die Bearbeitung betrifft, Sie generieren den Code neu und stellen ihn bereit. Das intelligente Zusammenführen behält Ihren Code.](docs/img/readme-one-description.de-DE.svg)

<a id="what-you-write-and-what-is-generated"></a>
### Was Sie schreiben und was generiert wird

Der Code eines Hosts hat drei Teile:

| Teil | Was er enthält |
|:--|:--|
| der generierte Code | die Packs mit ihren Serialisierern und Parsern, die Verbindungsklassen mit ihrem Sender und Empfänger, die Actors mit ihren Zuständen und dem Dispatch der Packs, die Konstanten |
| die Laufzeitbibliothek | die Transporte (TCP, WebSocket, UDP), die Puffer, die Sammlungen, Komprimierung und Chiffren |
| Ihr Code | zwei Orte: die Einfügepunkte in den generierten Dateien und der Code um den generierten Code herum |

In den Einfügepunkten legt Ihr Code fest:

- was ein empfangenes Pack bedeutet,
- was startet, wenn der Actor in einen Zustand wechselt,
- was ein Timeout tut.

Um den generierten Code herum legt Ihr Code die Transporte an, baut Verbindungen auf, sendet Packs und besitzt Ihre
Datenstrukturen. Das Beispiel unten ist ein Einfügepunkt im generierten C#-Code des eigenen Protokolls von AdHoc:

```csharp
case Agent.AdHocProtocol.Server_.Info.__id_:
    actor.OnNewState(conn, CLOSE_.ONE);     // generiert: Der Zustandsautomat ist weitergegangen
#region> Info OnReceived Event
    // Ihr Code: was der Empfang von Info hier bedeutet
#endregion> ĀĄÿĀĄ.OnReceivedEvent
```

Die Zeilen zwischen `#region>` und `#endregion>` gehören Ihnen. Die nächste Bereitstellung verwendet die Zeichen nach
`#endregion>`, um diese Zeilen wiederzufinden.

Um zu sehen, wo Sie beginnen, fordern Sie bei der Bereitstellung das **Demoprogramm** eines Hosts an: `demo.cs` in C#, `demo.ts` in
TypeScript, einen Ordner `demo/` in Java. Das Demoprogramm zeigt die Methoden, die Sie liefern müssen, einen sofort nutzbaren
Transport und die Packs, die das Demoprogramm sendet
([Was AdHoc für jeden Host generiert](MANUAL.de-DE.md#what-adhoc-generates-for-each-host)).

Sie können auch ohne generierte Objekte arbeiten: Für jeden Host, jede Sprache, jedes Pack und jedes Feld wählen Sie konkret oder
abstrakt. Ein konkretes Pack ist eine Klasse, die die Daten hält, und ein abstraktes Pack ist eine Schnittstelle, die Ihre eigenen
Strukturen implementieren. Bei einem abstrakten Pack liest der generierte Code direkt aus Ihren Objekten und schreibt direkt in
sie. Die Bytes auf der Leitung sind in beiden Fällen dieselben.

![Ein Hostprogramm als Stapel von Blöcken. Eine dünne orange Schicht oben: Ihr Code um den generierten Code herum. Er legt Transporte an, baut Verbindungen auf, sendet und hält Ihre Datenstrukturen. Ein großer gelber Block: der generierte Code. Er enthält Packs mit Serialisierern und Parsern, die Verbindung mit Sender und Empfänger sowie Actors mit Zuständen und Dispatch. Er enthält auch Zustandswächter, Epochs und Timeouts, Sitzungen und garantierte Zustellung sowie Konstanten wie MIN, MAX und STR_LEN_MAX. Drei dieser Teile haben kleine orange Kerben. Das sind die Einfügepunkte, in denen Ihr Code festlegt, was ein Pack bedeutet, was ein Zustand startet und was ein Timeout tut. Ein grauer Block unten: die Laufzeitbibliothek mit den Transporten TCP, WebSocket und UDP, Puffern, Sammlungen, Zstd und ChaCha20. Rechts, orange umrandet, steht der Code, den Sie ohne AdHoc von Hand schreiben müssen. Dieser Code umfasst einen Encoder und einen Decoder für jede Nachricht und Sprache sowie einen Dispatch-switch für jede Verbindung. Er umfasst auch einen Zustandsautomaten auf jeder Seite, und diese Zustandsautomaten müssen übereinstimmen. Die Liste umfasst außerdem Neuverbinden, Wiederholen und Bestätigungen, Prüfungen von Länge und Größe sowie Konstanten, die in jeden Host kopiert werden. Ein gelber Pfeil führt von dieser Liste in den generierten Block: All das wird zu Deklarationen.](docs/img/readme-who-writes-what.de-DE.svg)

→ MANUAL: [Generierter Code und Ihr Code zur Laufzeit](MANUAL.de-DE.md#generated-code-and-your-code-at-runtime) ·
[Was AdHoc für jeden Host generiert](MANUAL.de-DE.md#what-adhoc-generates-for-each-host) · [Einfügepunkte](MANUAL.de-DE.md#injection-points) ·
[Generierte Objekte oder Ihre eigenen Strukturen](MANUAL.de-DE.md#choosing--or---generated-objects-or-your-own-structures)

<a id="errors-stopped-before-any-code-exists"></a>
### Fehler werden gestoppt, bevor es Code gibt

Eine Beschreibung durchläuft zwei Schranken, bevor generierter Code Ihr Projekt erreicht:

1. **Der C#-Compiler.** Eine Beschreibung ist gewöhnlicher C#-Code, also zeigt Ihre IDE Kompilierfehler, während Sie tippen.
   AdHocAgent kompiliert die Beschreibung mit Roslyn.
2. **Die AdHoc-Regeln.** AdHocAgent prüft die Beschreibungsdateien, die Sie angeben, und bricht den Lauf beim ersten Fehler ab.
   Nichts verlässt Ihren Computer, bis die Beschreibung keine Fehler hat. Einige der Regeln:
   - Nur eine Seite kann einen Zustand führen.
   - Eine Seite kann ein Pack in einem Zustand nur einmal beanspruchen.
   - Ein Bereich aus einem einzigen Wert wird abgewiesen.
   - Ein Varint, dessen Spanne in ein Byte passt, wird abgewiesen, mit dem Hinweis, `[MinMax]` zu verwenden.
   - Ein garantierter Abschnitt braucht eine Verbindung, die ihre Sitzung behält.

   Zwei dieser Fehler mit ihren Korrekturen:

   ```csharp
   [MinMax(5, 5)]         byte  level;    // ✗ "declares a range of a single value": deklarieren Sie stattdessen eine Konstante
   [A(1_000, 1_100)]      int   offset;   // ✗ "declares a value span that fits in a single byte ... Use [MinMax(min, max)]"
   [MinMax(1_000, 1_100)] int   offset;   // ✓ 101 Werte: 7 Bit auf der Leitung
   ```

Der Generator generiert beide Enden jeder Verbindung aus einer Deklaration, also kann ein Feld auf einem Host und auf seinem Peer
keine unterschiedlichen Typen haben.

![Ein waagerechter Weg von der Beschreibung zum generierten Code, durch zwei Schranken. Schranke 1: der C#-Compiler (Roslyn), mit denselben Fehlern, die Ihre IDE zeigt, während Sie tippen. Zum Beispiel ist ein Hostname mit der falschen Schreibweise Colector in einer Deklaration Connects ein unbekannter Typ. Schranke 2: die AdHoc-Regeln, die AdHocAgent auf Ihrem Computer prüft. Vier rote Beispiele bleiben an dieser Schranke stehen. Zwei davon sind ein Zustand, den beide Seiten führen, und ein Pack, das in einem Zustand zweimal beansprucht wird. Die anderen beiden sind MinMax(5, 5) als Bereich aus einem Wert und A(1_000, 1_100) als Varint, dessen Spanne in ein Byte passt. Nach Schranke 2 gibt es eine gestrichelte Grenze: Nichts verlässt Ihren Computer, bis die Beschreibung keine Fehler hat. Am Ende: generierter Code für jeden Host.](docs/img/readme-gates.de-DE.svg)

→ MANUAL: [Die Pipeline](MANUAL.de-DE.md#the-pipeline-from-a-description-to-running-code) ·
[Eine Beschreibung ist kompiliertes C#](MANUAL.de-DE.md#a-description-is-compiled-c) ·
[Regeln für Actors, Zustände und Zweige](MANUAL.de-DE.md#actor-state-and-branch-rules-at-a-glance) · [Die Ein-Byte-Regel](MANUAL.de-DE.md#the-one-byte-rule)

<a id="one-description-every-language-the-same-bytes"></a>
### Eine Beschreibung, jede Sprache, dieselben Bytes

Ein Host nennt seine Sprachen in seinem Dokumentationskommentar, und eine Beschreibung liefert dem Host seinen Code in jeder dieser
Sprachen:

```csharp
/// <see cref="InCS"/>
struct Device : Host { }    // in C# generiert

/// <see cref="InJAVA"/>
struct Server : Host { }    // in Java generiert

/// <see cref="InTS"/>
struct Browser : Host { }   // in TypeScript generiert
```

Daher verwenden ein C#-Gerät, ein Java-Backend und ein TypeScript-Browserclient dasselbe Protokoll, nicht drei Implementierungen
davon:

- Bereiche und Grenzen werden in allen Sprachen zu denselben generierten Konstanten (`MIN`, `MAX`, `NULL`, `ZERO`, `STR_LEN_MAX`).
- Value Packs schreiben in allen Sprachen dieselben Bytes.
- Ihre Dokumentationskommentare werden zur Dokumentation des generierten Codes.

Das gilt auch für einen Host in C++, Rust, Go, Swift, C, Dart oder Python: `InCPP`, `InRS`, `InGO`, `InSwift`, `InC`, `InDart`, `InPy`.

→ MANUAL: [Zielsprachen](MANUAL.de-DE.md#target-languages-of-adhoc) ·
[Bereichskonstanten](MANUAL.de-DE.md#range-constants-in-the-generated-code) ·
[Das generierte Value Pack in jeder Sprache](MANUAL.de-DE.md#the-generated-value-pack-in-each-language) ·
[Dokumentation im generierten Code](MANUAL.de-DE.md#documentation-in-the-generated-code)

<a id="one-place-to-change-with-a-report-of-its-reach"></a>
### Ein Ort für Änderungen, mit einem Bericht über ihre Reichweite

Von Hand bedeutet eine Änderung des Protokolls eine Änderung in jedem Programm, das es verwendet: in der Firmware des Geräts, im
Backend, im Browserclient. Außerdem müssen Sie suchen, um sicherzugehen, dass Sie kein Programm vergessen haben. Mit einer
Beschreibung ist die Änderung eine einzige Bearbeitung.

Bevor der Generator Code generiert, vergleicht `AdHocAgent MyProtocol.cs~` die Beschreibung mit ihrer vorherigen Version,
standardmäßig mit der Version, die Ihre letzte Bereitstellung gespeichert hat. Der Bericht nennt jeden Host, den die Bearbeitung
betrifft, und den Grund. Er ist eine Seite für Sie und JSON für eine Pipeline, die dann eine Bearbeitung abweisen kann, die eine
eingefrorene Generation betrifft.

Dann führen Sie dieselben Schritte aus wie beim ersten Mal: Sie generieren den Code neu und stellen ihn in Ihren Projekten bereit.
Das intelligente Zusammenführen überträgt den Code Ihrer Einfügepunkte in die neuen Dateien. Bevor eine Bereitstellung Dateien
überschreibt, erstellt AdHocAgent Sicherungskopien davon und Skripte, die sie wiederherstellen.

Wenn Sie ein Pack, einen Host, eine Verbindung, einen Actor oder einen Zustand umbenennen oder verschieben, ändert sich auf der
Leitung nichts. Die Identitäten stehen in den Nummerntabellen, nicht in den Namen. Wenn Sie aber Felder hinzufügen, entfernen oder
umordnen, ändern sich die Bytes auf der Leitung, und der Bericht zeigt, welche Hosts die Änderung betrifft.

![Eine Protokolländerung, zwei Wege. Links, ohne Generator: Die Änderung wird zu drei Bearbeitungen von Hand in drei Repositorys, für ein C#-Gerät, ein Java-Backend und einen TypeScript-Client. Eine dieser Bearbeitungen fehlt und ist rot markiert, und die Bearbeitung legt eine ältere Gerätegeneration lahm. Rechts, mit AdHoc: eine Bearbeitung von MyProtocol.cs. AdHocAgent .cs~ zeigt die Hosts, die die Bearbeitung betrifft: Device und Server müssen aktualisiert werden, aber die Bearbeitung betrifft weder Browser noch das eingefrorene DeviceV1. Ein neuer Lauf des Generators liefert den Code jedes betroffenen Hosts in jeder Sprache dieses Hosts. Die Bereitstellung bringt den Code in diese Projekte. Dort behält das intelligente Zusammenführen Ihren Code, und vorher wird eine Sicherung erstellt.](docs/img/readme-one-place-to-change.de-DE.svg)

→ MANUAL: [Der Auswirkungsbericht .cs~](MANUAL.de-DE.md#the-cs-impact-report) ·
[Eine eingefrorene Generation in einer Pipeline schützen](MANUAL.de-DE.md#guarding-a-frozen-generation-in-a-pipeline) ·
[Was die Bytes auf der Leitung ändert und was nicht](MANUAL.de-DE.md#what-changes-the-wire-and-what-does-not) · [Intelligentes Zusammenführen](MANUAL.de-DE.md#smart-merge) ·
[Automatische Sicherungen](MANUAL.de-DE.md#automated-backups-and-restoration) ·
[Identität in einer Tabelle, Position in einem Pack](MANUAL.de-DE.md#identity-in-a-table-position-in-a-pack)

<a id="the-description-is-c-and-describes-the-whole-system"></a>
### Die Beschreibung ist C# und beschreibt das ganze System

Eine Beschreibung ist eine C#-Datei in einem .NET-Projekt, also funktionieren die Werkzeuge, die Sie schon verwenden, auch mit ihr.
Die IDE kompiliert die Beschreibung, lässt Sie darin navigieren und benennt ein Element in der ganzen Beschreibung um. Eine solche
Umbenennung behält die Wire-ID, denn die Nummer bleibt in der Nummerntabelle. Eine eigene Schemasprache bräuchte eigene Werkzeuge.

Eine Beschreibung enthält mehr als Nachrichten:

- Packs und Felder,
- Hosts und ihre Sprachen,
- Verbindungen, Actors, Zustände und Zweige,
- Sitzungen und garantierte Abschnitte,
- Streams, Transformationsketten und Trims,
- virtuelle Verbindungen und Multiplexer.

Welcher Host mit welchem Host spricht, in welcher Reihenfolge, und was geschieht, wenn ein Socket ausfällt, sind Deklarationen,
kein Text in einem Designdokument. Das Design ist die Eingabe des Generators, also kann es nicht veralten. AdHocAgent und der
AdHoc-Generator kommunizieren ebenfalls über ein Protokoll, das auf diese Weise beschrieben und generiert wird (siehe
[Wie AdHoc aufgebaut ist](#how-adhoc-is-organized)).

Die Codegenerierung läuft als Clouddienst, und Sie erhalten Zugang dazu mit einer persönlichen flüchtigen UUID. Die Prüfung einer
Beschreibung (`ADHOC_PARSE_ONLY=1`) und der Auswirkungsbericht `.cs~` laufen auf Ihrem Computer, und nichts wird hochgeladen.

Auf Anfrage ist derselbe Generator auch als Gerät erhältlich, das Sie in Ihr eigenes Netzwerk stellen. Dann verlassen Ihre
Beschreibungen und der generierte Code Ihr Netzwerk nicht, also kann niemand außerhalb davon sehen oder erfahren, was Sie
generieren. Um das Gerät anzufordern, eröffnen Sie ein Issue in dem privaten Repository, das Sie bei der
[Registrierung](GETTING_STARTED.de-DE.md#step-2-get-your-personal-volatile-uuid) erhalten.

→ MANUAL: [Eine Beschreibung ist kompiliertes C#](MANUAL.de-DE.md#a-description-is-compiled-c) ·
[Das Modell: vom Projekt bis zu den Bytes](MANUAL.de-DE.md#the-model-from-the-project-down-to-the-bytes) ·
[UUID](MANUAL.de-DE.md#uuid) · [Umgebungsvariablen von AdHocAgent](MANUAL.de-DE.md#environment-variables-of-adhocagent)

<a id="ready-solutions"></a>
## Fertige Lösungen

Echte Probleme brauchen viele Funktionen gleichzeitig. Jedes Rezept unten nimmt ein Problem, das Teams immer wieder von Hand
lösen, auf Geräten, in Backends und in Apps. Dann löst es das Problem mit wenigen Deklarationen. Jedes Rezept enthält:

- das Problem,
- was Teams üblicherweise von Hand bauen,
- die AdHoc-Deklaration,
- was zur Laufzeit geschieht,
- die Grenzen.

Die Übersichtskarte zeigt, wo jedes Rezept in ein System passt, und die Tabelle zeigt, welche Funktionen jedes Rezept kombiniert.

![Ein System in drei Zonen: vor Ort und Internet, Edge, privates Netzwerk. Orange Rezept-Tags R1 bis R22 stehen an den Hosts und Strecken, um die es in ihnen geht. Fahrzeuge zweier Firmware-Generationen, 3.x und eine eingefrorene 2.x, und eine Smartphone-App wählen Port 443 eines Edge-Hosts an. Jeder Socket beginnt mit dem Byte des anwählenden Hosts, seiner Mux-ID. Ein Multiplexer im Edge-Host liest dieses Byte und hält die Verbindungen Telemetry, TelemetryLegacy und Shop (R2, R3, R4, R10, R13, R18). Eine Browserkonsole erreicht das Backend über einen Relay-Hub. Eine gestrichelte violette Linie neben den physischen Strecken zeigt ihre virtuelle Verbindung (R6, R7, R14). Dieselbe Bedienkonsole wählt auch eine Drohne direkt darunter an. Die Drohne ist ein C#-Host mit Live-Video. Auf dieser einen Strecke geht das Video nach oben, und die Befehle gehen nach unten (R19). Sensoren erreichen das Backend über ein Gateway, das nur weiterleitet, und dann über den Hub. Das ist eine virtuelle Verbindung über zwei Relays (R6, R13). Direkt über diesem Gateway ist ein Controller vor Ort in C# oder Java über eine serielle Leitung mit dem Gateway verbunden. Die RS-485-Leitung ist ein Adernpaar, mit Framing, damit sich die Strecke nach einem beschädigten Byte erholt (R22). Ein Roboter oder Spielclient spricht über UDP mit einem Spielserver, der einen eigenen Port hat (R5). Im privaten Netzwerk sind Backend-Hosts durch Connects<Node, Node> miteinander verbunden (R16). Sie führen Jobs, Abonnements, nach Rolle eingeschränkte Konversationen, Workflows und Chaträume aus. Sie senden ein Pack an viele Abonnenten und kopieren es nicht (R8, R9, R12, R14, R18, R20). Neben ihnen stehen ein Objektspeicher, der Bytes aufbewahrt, die er nicht lesen kann (R1), und ein Log-Broker, der an viele Verbraucher sendet (R11). Außerdem gibt es einen Einlese-Host, der in Ihre eigenen Strukturen schreibt (R15), und eine Audit-Schicht, die Header liest, keine Nutzlasten (R17). Die Strecke des Spielservers führt auch weiter ins private Netzwerk, zu einem Überwachungshost. Dieser Host speichert, was er empfängt, und sendet es im selben Durchgang per Broadcast an drei Beobachter (R21). Eine Legende: Durchgezogene Linien sind TCP- oder WebSocket-Verbindungen, und gepunktete Linien sind UDP. Gestrichelte violette Linien sind virtuelle Verbindungen über ein Relay, und eine Doppellinie ist eine serielle Leitung, UART oder RS-485. Orange Tags sind Rezepte, und ein gelbes Quadrat ist das Byte des anwählenden Hosts.](docs/img/readme-recipes-map.de-DE.svg)

| Rezept | Kombiniert | Wo es vorkommt |
|:--|:--|:--|
| [R1. Objektspeicher, der Bytes aufbewahrt, die er nicht lesen kann](#r1-object-storage-that-keeps-bytes-it-cannot-read) | dieselben Streams in Chunks<br>ein Trim je Feld: das ganze Objekt oder ein Teil davon unverändert aufbewahrt, mit `Zstd` komprimiert oder komprimiert und mit einer eigenen Chiffre verschlüsselt<br>Datenflüsse | Blackbox-Rekorder, Archive, Datenspeicher für Nachrichten und Anhänge, aufgezeichnete Medien |
| [R2. Versionierung ohne Versionsfelder](#r2-versioning-without-version-fields) | Generationen als Hosts, Multiplexing, der Auswirkungsbericht `.cs~` in CI | Firmware vor Ort, App-Versionen, Servergenerationen |
| [R3. Ein öffentlicher Port für viele Dienste](#r3-one-public-port-for-many-services) | Multiplexing, über Relays geführte Verbindungen, der verschlüsselte Transport | Edge-Server, Web- und Mobilclients, Admin-Werkzeuge |
| [R4. Ein Client, der nie eine Bestellung oder ein Ereignis verliert](#r4-a-client-that-never-loses-an-order-or-an-event) | Sitzungen (`[Resumable]`), garantierte Zustellung, Identität und Zurückholen | Smartphones, Mobilfunk-Tracker, Apps für den Außendienst |
| [R5. Garantiert, wo es zählt, aktuell nach einem Neuverbinden](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) | `[UDP<…>]`, garantierte Zustellung, Ketten je Pack, Value Packs | Multiplayer-Spiele, Roboter und Drohnen auf Funkstrecken |
| [R6. Ein Gateway, das nie eine Schemaaktualisierung braucht](#r6-a-gateway-that-never-needs-a-schema-update) | virtuelle Verbindungen, das generierte Relay, Ende-zu-Ende-Ketten | IoT-Gateways, NAT-Broker, Browser und Werkzeuge, die private Hosts erreichen |
| [R7. Live-Dashboards und Konsolen im Browser](#r7-live-dashboards-and-consoles-in-the-browser) | Funktionsgruppen-Actors, RPC in beide Richtungen, zustandsbehaftete Actors, TypeScript über WebSocket | Bedienkonsolen, Admin-Oberflächen, Überwachung |
| [R8. Lang laufende Jobs mit Fortschritt, Abbruch und Fristen](#r8-long-running-jobs-with-progress-cancel-and-deadlines) | zustandsbehaftete Actors, `MaxActiveInstances`, Zustände, `[Deadline]` | Exporte, Builds, Stapelverarbeitung |
| [R9. Fan-out-Abonnements mit Leases](#r9-fan-out-subscriptions-with-leases) | Actors mit `[Grouped]`, Leases mit `[Idle]`, Gruppen über Verbindungen und Tunnel hinweg | Marktdaten, flottenweite Konfiguration und Alarme |
| [R10. Dateien, Medien und OTA-Updates jeder Größe, fortsetzbar](#r10-files-media-and-ota-updates-of-any-size-resumable) | Felder vom Typ `Stream` und `File`, Obergrenzen `[S(N)]`, ein Puffer je Richtung, garantierte Zustellung | Anhänge, Firmware-Updates, Archive |
| [R11. Ein Log-Broker, der einmal komprimiert und per Fan-out verteilt](#r11-a-log-broker-that-compresses-once-and-fans-out) | ein Trim in einer gewählten Tiefe einer Kette, `[Zstd]`, `[ChaCha20]` | Ereignislogs, Analyse-Pipelines |
| [R12. Hosts mit minimalem Wissen](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) | Pack Sets mit Namens- und Tag-Filtern, Zweige je Zustand, Trims | Systeme mit mehreren Rollen, Partnerintegrationen |
| [R13. Jedes Byte kostet Sendezeit](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) | `[MinMax]`, Varint, Zeittypen, Value Packs, eigene Attribute | Telemetrie über Mobilfunk, Satellit, Funk mit geringer Leistung |
| [R14. Workflows, die das Protokoll erzwingt](#r14-protocol-enforced-workflows-no-command-out-of-order) | Zustände und Zweige, die führende Seite, `[Deadline]`, `[Idle]` | Roboter, Ventile, Bedienkonsolen |
| [R15. Direkt in Ihre eigenen Datenstrukturen einlesen](#r15-ingest-straight-into-your-own-data-structures) | abstrakte Packs (`-`), ein Puffer je Richtung, kompakte Kodierungen | Messdatenerfassung, kleine Gateways mit großen Nutzlasten |
| [R16. Ein internes Cluster-Protokoll und ein Server-Mesh auf demselben Port](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) | `Connects<Node, Node>`, Multiplexing, Timeouts der Verbindung | Broker, Meshes aus Chat- und Spielservern |
| [R17. Eine mittlere Schicht, die nach Metadaten routet und die Nutzlast nicht liest](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) | Pack-Header (`HeaderFor`), Trims, Zeittypen | Audit-Trails, Tracing |
| [R18. Chat und Zusammenarbeit](#r18-chat-and-collaboration-rooms-presence-turn-taking) | Actors für Räume mit `[Grouped]`, Anwesenheit mit `[Idle]`, Zustände für die Zugfolge | Chat, gemeinsames Bearbeiten, Bots |
| [R19. Live-Video und -Audio, die für einen dringenden Befehl anhalten](#r19-live-video-and-audio-that-stop-for-an-urgent-command) | benannte `Stream`-Packs als Segmente, unterbrechbares Framing, der Sender, der ein Pack nach dem anderen sendet, unabhängige Richtungen | Drohnen und Roboter, die Video streamen, Gegensprechanlagen, Kameras vor Ort |
| [R20. Ein Pack, viele Empfänger, keine Kopien](#r20-one-pack-many-recipients-no-copies) | `send` legt eine Referenz in die Warteschlange, und jede Verbindung serialisiert dasselbe Objekt mit ihrem eigenen Cursor | Ereignisse für alle Abonnenten, Einstellungen für eine Flotte, Spiel-Ticks |
| [R21. Empfangen, speichern und per Broadcast senden in einem Durchgang](#r21-receive-store-and-broadcast-in-one-pass) | ein Pack ohne Implementierung, `Receiver.BytesCopy`, `Transmitter.Broadcaster`, ein garantierter eingehender Abschnitt | Überwachungs-Backends, Hubs für Marktdaten, Chatserver, die speichern |
| [R22. Serielle Strecken, die sich nach einem beschädigten Byte erholen](#r22-serial-links-that-recover-after-a-damaged-byte) | `Receiver.Framing` und `Transmitter.Framing`: ein Frame je Pack, eine CRC-32C, Neusynchronisierung an der nächsten Marke | UART- und RS-485-Strecken, Funkmodems |
| [R23. Rollen und Rechte: wer was auf einem Host verwenden darf](#r23-roles-and-rights-who-may-use-what-on-one-host) | ein Enum mit `[Role]`, `[Can<…>]` und `[Role(…)]` an Packs, Actors und RPC, `[Modify<…>]` in erweiternden Beschreibungen, Einfügepunkte | Mitarbeiterkonsolen, Admin-Werkzeuge, Ausbaustufen einer Client-App |
| [R24. Ein Server, über Cloudflare und direkt erreichbar](#r24-one-server-reached-through-cloudflare-and-directly) | `chooseChain` nach Adresse, TLS 1.3 auf dem Server, Noise innen | ein Webclient über ein CDN und Ihre eigenen Hosts direkt, auf einem Port |

<a id="r1-object-storage-that-keeps-bytes-it-cannot-read"></a>
### R1. Objektspeicher, der Bytes aufbewahrt, die er nicht lesen kann

*Einsatz: die Fahrt-Logs eines Fahrzeugs in einem Archiv · Chatnachrichten und Anhänge in einem Datenspeicher für Medien ·
Telemetriemesswerte in einem Monitoring-Backend · aufgezeichnetes Video · jedes Objekt, das in einer Datenbankspalte liegt.*

**Problem.** Ein Datenspeicher zwischen Erzeugern und Verbrauchern bewahrt Objekte für später auf. Es gibt zwei übliche Wege, und
jeder hat ein Problem:

- Der Datenspeicher versteht jeden Objekttyp. Dann müssen Sie den Datenspeicher nach jeder Schemaänderung neu erstellen, und der
  Datenspeicher hält die Schlüssel, weil er entschlüsseln muss.
- Der Datenspeicher erhält Blobs, die von Hand außerhalb des Protokolls serialisiert, komprimiert und verschlüsselt werden.

**Von Hand gebaut.**

- ein Umschlag mit Länge, Typ und Version,
- Komprimierung und Verschlüsselung auf Anwendungsebene, jede mit ihrer eigenen Verteilung der Schlüssel,
- ein Datenspeicher, der parst, oder ein Datenspeicher mit Blobs, die niemand prüfen kann,
- dann die Umkehrung von alldem auf der Seite des Verbrauchers, in jeder Sprache.

**AdHoc: Der Datenspeicher bewahrt Streams auf, die er nicht liest.** Das sind dieselben Streams wie überall sonst in AdHoc. Ein
**Trim** an einem Feld weist den generierten Code eines Abschnitts an, an einem gewählten Punkt anzuhalten. An diesem Punkt liefert
der generierte Code die Nutzlast als rohe Bytes, mit dem Framing jedes `Stream`: `[len][data] … [0]`.

Der Code des Datenspeichers legt diese Bytes in Ihre eigene Senke, sobald sie ankommen. Später nimmt der Datenspeicher sie aus Ihrer
eigenen Quelle, wenn sein Socket zum Senden bereit ist. Das funktioniert für einen Blob jeder Größe, mit konstantem Speicher. Video
bewegt sich auf dieselbe Weise in [R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command), Dateien in [R10](#r10-files-media-and-ota-updates-of-any-size-resumable).

Zwei Entscheidungen beschreiben jedes gespeicherte Objekt: wie viel des Objekts ein Blob ist und in welcher Form der Datenspeicher
den Blob aufbewahrt.

| | **unverändert** aufbewahrt | **komprimiert** aufbewahrt | **komprimiert und verschlüsselt** aufbewahrt |
|:--|:--|:--|:--|
| **das ganze Objekt ist ein Blob** | `[Stream<In, Out>] Body doc;` | `[Zstd, Stream<In, Out>] Body doc;` | `[Zstd, AesCtr, Stream<In, Out>] Body doc;` |
| **ein Teil des Objekts ist ein Blob** (der Datenspeicher liest die anderen Felder) | dieselben Trims an einigen Feldern des Objekts | dasselbe | dasselbe |

Jedes getrimmte Feld hat seine eigene Kette, daher kann ein Objekt alle drei Formen zugleich haben. Der Datenspeicher liest weiterhin
die gewöhnlichen Felder des Objekts und nutzt sie zum Indizieren und Filtern:

```csharp
public class AesCtrAttribute : StreamCipherStageAttribute {    // eine eigene Chiffrierstufe
    public AesCtrAttribute() { }
    public AesCtrAttribute(Binary[,] key, Binary[,] iv) { }     // zur Laufzeit vom Erzeuger und vom Verbraucher eingefügt
}

interface FromProducer : IfSendingFrom<Producer, ProducerToStore> { }   // der Abschnitt in den Datenspeicher
interface FromStore    : IfSendingFrom<Store,    StoreToConsumer> { }   // der Abschnitt aus ihm heraus

public class Body      { [D(+4096)] string title; [D(1_000_000)] Binary[,] text; }
public class Thumbnail { [D(200_000)] Binary[,] png; }
public class Secret    { [D(+256)] string iban; [D(+256)] string passport; }

// das ganze Objekt als ein Blob aufbewahrt, in jeder der drei Formen
public class PutPlain      { ulong object_id; [Stream<FromProducer, FromStore>]               Body doc; }
public class PutCompressed { ulong object_id; [Zstd, Stream<FromProducer, FromStore>]         Body doc; }
public class PutSealed     { ulong object_id; [Zstd, AesCtr, Stream<FromProducer, FromStore>] Body doc; }

// ein Objekt, teils als Felder aufbewahrt, die der Datenspeicher liest, teils als Blobs
public class Record
{
    ulong           object_id;                                           // der Datenspeicher liest diese Felder:
    long            created;                                             // er indiziert und filtert nach ihnen
    [D(+64)] string owner;
    [Stream<FromProducer, FromStore>]               Thumbnail thumbnail; // ein unverändert aufbewahrter Blob
    [Zstd, Stream<FromProducer, FromStore>]         Body      body;      // ein komprimierter Blob
    [Zstd, AesCtr, Stream<FromProducer, FromStore>] Secret    secret;    // ein komprimierter und verschlüsselter Blob
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Drei Hosts in einer Reihe: Producer, Store (ein Zylinder) und Consumer. Producer und Consumer halten je eine typisierte Karte Document und den Schlüssel der eigenen Stufe AesCtr. Der Store hält einen Stapel Bytebausteine, nach object_id indiziert, und drei Chips mit einem Kreuz: kein Schema, kein Schlüssel, führt keine Stufe aus. Zwei Bahnen der Leitung tragen dieselben schraffierten, versiegelten Chunks im Framing in Chunks: Put, vom Producer zum Store, und Found, vom Store zum Consumer. Über dem Datenspeicher sagt ein Gleichheitszeichen zwischen zwei schraffierten Mustern: byteidentisch, was gespeichert wird, ist genau das, was wiedergegeben wird. Neben dem Datenspeicher: Senke, die Bytes gehen hinein, wenn sie ankommen, und der Datenspeicher hält nie die ganze Nutzlast. Quelle: Die Bytes gehen hinaus, wenn der Socket bereit ist, ohne Dekodieren und ohne neues Kodieren. Unter jedem Host ist seine Kette. Der Producer führt seine volle Kette aus: Document, Zstd, AesCtr, Leitung. Die Kette des Store ist bis zum Schnittpunkt grau, der direkt vor der Leitung liegt, weil der Store auf seinen Abschnitten nichts ausführt. Der Consumer führt die umgekehrte Kette aus, von der Leitung zurück zu einem typisierten Document. Fußzeile: Document erhält ein neues Feld, und Sie erstellen den Datenspeicher nicht neu. Die gespeicherten Bytes bleiben an die Stufen links vom Schnittpunkt gebunden.](docs/img/readme-object-store.de-DE.svg)


AdHocAgent zeigt jede Kette so, wie er sie verstanden hat. Für `Record.secret`:
`leaf -> Zstd -> AesCtr -> |cut ToStream(Producer@ProducerToStore) FromStream(Store@StoreToConsumer)| -> wire`.

![Was ein AdHoc-Datenspeicher aufbewahrt, als Raster. Drei Spalten: unverändert ([Stream<In, Out>]), komprimiert ([Zstd, Stream<In, Out>]) sowie komprimiert und verschlüsselt ([Zstd, AesCtr, Stream<In, Out>]). Zeile eins, das ganze Objekt ist ein Blob: eine typisierte object_id neben dem Blob doc. Der Blob ist unverändert breit und gestreift, komprimiert schmaler und gelb und versiegelt ebenso schmal, schraffiert und verschlossen. Zeile zwei, ein Teil des Objekts ist ein Blob: Ein Record geht über alle Spalten. Er hat typisierte Felder object_id, created und owner, die der Datenspeicher liest und zum Indizieren und Filtern nutzt. Dann hat er ein unverändert aufbewahrtes thumbnail, ein komprimiert aufbewahrtes body und ein komprimiert und verschlüsselt aufbewahrtes secret: ein Objekt, drei Formen. Unter den Spalten: wer einen gespeicherten Blob dekodieren kann. In der ersten Spalte jeder Host mit dem Schema. In der zweiten Spalte ein Host mit dem Schema und dem Dekompressor. In der dritten Spalte nur der Erzeuger und der Verbraucher, die den Schlüssel halten: Der Datenspeicher kann den Blob nicht lesen. Ein Band unten: dieselben Streams. Jeder Blob geht als Chunks (len data len data und ein Nullterminator) in Ihre Senke und aus Ihrer Quelle. Ein Blob jeder Größe braucht konstanten Speicher, und was empfangen wird, ist Byte für Byte gleich dem, was wiedergegeben wird. In jeder Spalte führt der Datenspeicher keine Stufe aus und hält keinen Schlüssel.](docs/img/readme-object-store-forms.de-DE.svg)

Zur Laufzeit:

- Der Erzeuger serialisiert typisierte Objekte. Jedes getrimmte Feld führt seine eigene Kette aus: nichts, `Zstd` oder `Zstd` und
  dann Ihre Chiffre.
- Der Schnittpunkt liegt am Leitungsende jeder Kette, daher führt der Datenspeicher in allen drei Formen keine Stufe aus und hält
  keinen Schlüssel. Er nimmt jeden Blob als die Bytes, die von der Leitung kamen, und gibt später genau diese Bytes wieder. Was er
  empfängt, ist byteidentisch mit dem, was er sendet.
- Der Verbraucher führt die umgekehrten Ketten aus und hält genau den `Record`, den der Erzeuger gesendet hat. `Thumbnail` kommt
  unverändert an, `Body` wird dekomprimiert, und `Secret` wird entschlüsselt und dekomprimiert.
- Der Datenspeicher erhält keinen Code für die Blob-Typen und braucht nur die Felder, die er liest. Wenn `Body`, `Thumbnail` und
  `Secret` neue Felder erhalten, ändern Sie den Datenspeicher nicht und erstellen ihn nicht neu.
- AdHoc selbst funktioniert so: Der Generator speichert das Beschreibungsarchiv, das AdHocAgent hochlädt, genau so, wie es von der
  Leitung kam. Ein Datenspeicher für Telemetrie funktioniert genauso. Er bewahrt seine Messwerte als Bytes auf und sendet sie mit
  `[FromStream<…>]` hinaus.

**Die Formen im Vergleich.**

| Der Datenspeicher bewahrt auf | Größe im Ruhezustand | Wer einen gespeicherten Blob dekodieren kann | Was der Datenspeicher ausführt und hält |
|:--|:--|:--|:--|
| unverändert | das serialisierte Objekt | jeder Host, der sein Schema hat | nichts |
| komprimiert | kleiner: einmal komprimiert, vom Erzeuger | ein Host mit dem Schema und dem Dekompressor | nichts |
| komprimiert und verschlüsselt | die komprimierte Größe, versiegelt | nur der Erzeuger und der Verbraucher (sie halten den Schlüssel) | nichts, keinen Schlüssel |

Sie können den Schnittpunkt auch verschieben. Wenn Sie ihn in die Mitte einer Kette legen, kann ein Datenspeicher komprimierte Bytes
aufbewahren, und die Strecke selbst bleibt verschlüsselt. Zum Beispiel werden die Bytes mit `[Zstd, Stream<In, Out>, ChaCha20]` auf
der Leitung mit den Schlüsseln der Verbindung verschlüsselt und im Ruhezustand komprimiert aufbewahrt. In diesem Fall führt der
Datenspeicher die Umkehrung der Stufen rechts vom Schnittpunkt aus. Wo auch immer der Schnittpunkt liegt, braucht der Datenspeicher
das Schema des Blobs nicht.

**Warum es funktioniert.**

- Der Datenspeicher hängt nur von den Feldern ab, die er liest, nie vom Schema der Blobs.
- Auf dem Pfad durch den Datenspeicher gibt es kein Dekodieren, kein neues Kodieren und keine neue Komprimierung. Der Speicher des
  Datenspeichers hält nie einen ganzen Blob.
- Mit Ihrer Chiffre kann der Datenspeicher nicht lesen, was er aufbewahrt. Nur der Erzeuger und der Verbraucher halten den Schlüssel.
- Das ganze Objekt oder ein Teil davon, unverändert, komprimiert oder versiegelt: Jedes davon ist eine Deklaration an einem Feld,
  kein anderer Datenspeicher.

**Grenzen.**

- Ein Trim kann an einem Feld mit einem Pack-Typ, einem Feld vom Typ `Stream`, einem benannten `Stream`-Pack oder einem einzelnen
  `string` stehen. Er kann nicht an einem primitiven Typ oder einer Sammlung stehen, daher legen Sie solche Daten in ein Pack und
  trimmen das Pack.
- Die gespeicherten Bytes sind an die Stufen links vom Schnittpunkt und an das Layout der Nutzlast gebunden. Geben Sie der
  gespeicherten Kette deshalb einmal einen Namen in einem [Flow](MANUAL.de-DE.md#flows---a-chain-declared-once), und halten Sie diesen
  Flow und das archivierte Pack eingefroren. Für ein neues Format deklarieren Sie daneben einen neuen Flow und ein neues Pack.
- Eine Stromchiffre verbirgt, authentifiziert aber nicht. Für Integrität fügen Sie eine eigene Stufe hinzu, die die Bytes
  authentifiziert (einen MAC).
- Halten Sie das integrierte `[ChaCha20]` rechts von einem wiedergegebenen Schnittpunkt. Es versiegelt Bytes mit dem
  Sitzungsschlüssel einer Verbindung, daher nutzt ein Datenspeicher, der seine Nutzlasten nicht lesen darf, eine eigene Chiffre.
  - ✗ `[ChaCha20, Stream<In, Out>]`: Die gespeicherten Bytes sind mit einem Schlüssel versiegelt, den die Verbindung des
    Verbrauchers nicht hat.
  - ✓ `[Zstd, AesCtr, Stream<In, Out>]` oder `[Zstd, Stream<In, Out>, ChaCha20]`.

→ MANUAL: [Trims](MANUAL.de-DE.md#trims) · [Warum eine gespeicherte Nutzlast einen Trim braucht](MANUAL.de-DE.md#why-a-stored-payload-needs-a-trim) ·
[Die drei Trims und wer was hält](MANUAL.de-DE.md#the-three-trims-and-who-holds-what) ·
[Einen Trim an ein Feld oder an ein Pack schreiben](MANUAL.de-DE.md#writing-a-trim-on-a-field-or-on-a-pack) ·
[Eine Kette in einer gewählten Tiefe schneiden](MANUAL.de-DE.md#cutting-a-chain-at-a-chosen-depth) ·
[Die Tiefe entscheidet, was der Datenspeicher ausführen muss](MANUAL.de-DE.md#the-depth-decides-what-the-store-must-run) ·
[Speichern und Wiedergeben mit Trims](MANUAL.de-DE.md#store-and-replay-with-trims) · [Trims an benannten Stream-Packs](MANUAL.de-DE.md#trims-on-named-stream-packs) ·
[Stream-Framing](MANUAL.de-DE.md#stream-framing---chunked-and-interruptible) · [Eigene Transformationsstufen](MANUAL.de-DE.md#custom-transform-stages) ·
[Flows](MANUAL.de-DE.md#flows---a-chain-declared-once)

</details>

<a id="r2-versioning-without-version-fields"></a>
### R2. Versionierung ohne Versionsfelder

*Einsatz: Firmware-Generationen im Feldeinsatz · App-Versionen, die Benutzer nie aktualisieren · eine neue Backend-Generation neben
der alten.*

**Problem.** Alte Firmware und alte Apps bleiben jahrelang in Gebrauch, daher trägt jede Nachricht eine Version, und jeder Handler
hat Verzweigungen für die Versionen. Niemand entfernt ein Feld, weil das gefährlich ist. Eine neue Serverversion bedeutet einen neuen
Port und ein Zeitfenster für die Migration.

**Von Hand gebaut.**

- ein Versionsfeld in jeder Nachricht und `switch (version)` in jedem Handler,
- Felder, die für immer „optional wegen Kompatibilität“ bleiben,
- Ports oder Pfade mit Versionen und Regeln für den Load Balancer,
- Testmatrizen für die Kompatibilität.

**AdHoc.** Eine bereitgestellte Generation, die Sie nicht aktualisieren können, **bearbeiten Sie nicht**. Die neue Generation ist ein
**neuer Host** mit eigener Verbindung, den Sie neben dem alten deklarieren. Ein Multiplexer stellt beide Generationen hinter einen
Port:

```csharp
class PositionV2 { float lat; float lon; }                // wofür Firmware 2.x erstellt wurde
class Position   { double lat; double lon; float speed; }

/// <see cref="InJAVA"/>
struct Fleet : Host { }                                    // das Backend
/// <see cref="InCS"/>
struct VehicleLegacy : Host { }                            // Firmware 2.x, noch im Feldeinsatz
/// <see cref="InCS"/>
struct Vehicle : Host { }                                  // Firmware 3.x

interface TelemetryLegacy : Connects<VehicleLegacy, Fleet> { [l____________<PositionV2>] struct Start { } }   // eingefroren
interface Telemetry       : Connects<Vehicle, Fleet>       { [l____________<Position>]   struct Start { } }   // frei änderbar

interface FleetPort : Multiplex<(Telemetry, TelemetryLegacy)> { }   // beide Generationen, ein Port
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

Zur Laufzeit:

- Jeder Socket am Port beginnt mit einem Byte: der Mux-ID des Hosts, der anwählt. Bevor das erste Pack ankommt, übergibt das generierte
  `FleetPort.apply(id)` den Socket an die Verbindung dieser Generation. Nach diesem Byte wird keinem Pack etwas hinzugefügt.
- Alte Geräte behalten die Packs und den Zustandsautomaten, für die sie erstellt wurden, und neue Geräte erhalten alle Änderungen von
  `Telemetry`. Ein Handler fragt nie, mit welcher Version er spricht.
- CI hält die alte Generation eingefroren. `AdHocAgent ./FleetProtocol.cs~` zeigt die Hosts, die eine Bearbeitung betrifft, und legt
  das Ergebnis als JSON `adhoc-impact` in die Berichtsseite. Nachdem Sie dieses JSON nach `impact.json` extrahiert haben, lässt eine
  Zeile den Build fehlschlagen, wenn der eingefrorene Host in der Liste steht:

  ```shell
  jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json || exit 1
  ```

- Server erhalten Generationen auf dieselbe Weise: `FleetV2` mit eigenem Multiplexer. Die zwei generierten Multiplexer werden hinter
  demselben Port zu einer Funktion zusammengefasst.

![Eine Zeitachse in drei Phasen, mit gestrichelten Linien dazwischen. Phase 1: Die Geräte 2.x, Host Vehicle, wählen Port 443 von Fleet an. Dort übergibt der Multiplexer FleetPort.apply(id), als Drehschalter dargestellt, sie an die Verbindung Telemetry. Console teilt sich den Port, daher ist der Port vom ersten Tag an gemultiplext. Jedes Gerät beginnt seinen Socket mit dem ersten Byte, der Mux-ID des Hosts, der anwählt. Phase 2: Die Geräte 2.x sind jetzt VehicleLegacy (in der IDE umbenannt, dasselbe Byte). Sie haben ein Vorhängeschloss: eingefroren, nie bearbeitet. Daneben sind die freien Geräte 3.x Vehicle. Beide wählen denselben Port an. In Fleet sendet das erste Byte jeden Socket an TelemetryLegacy mit PositionV2 oder an Telemetry mit Position. Darunter führt eine CI-Schranke AdHocAgent FleetProtocol.cs~ aus und liest das JSON adhoc-impact. Die Schranke schlägt fehl, wenn VehicleLegacy in update oder removed steht. Phase 3: Vehicle 3.x wird die eingefrorene Generation. Geräte 4.x, der neue Host VehicleV4, kommen über die neue Verbindung TelemetryV4. Die Spalte 2.x wird blass: außer Betrieb, nur wenige Geräte 2.x sind übrig. VehicleLegacy und TelemetryLegacy bleiben im Port, daher wird ihr Byte keinem neuen Host gegeben. TelemetryLegacy ist im Port blass, und CI bewacht jetzt Vehicle. Ein Band über den unteren Rand: kein Versionsfeld in irgendeinem Pack und kein switch nach Version in irgendeinem Handler. Ein Byte je Socket und nie je Pack.](docs/img/readme-generations-timeline.de-DE.svg)

**Warum es funktioniert.**

- Es gibt kein Versionsfeld auf der Leitung und keine Versionsverzweigung im Code. Das erste Byte gibt die Antwort, einmal je Socket.
- Der alte Dialekt ist eingefroren. Der neue Dialekt kann Packs entfernen, Zustände umbenennen und Typen ändern.
- Um eine Generation außer Betrieb zu nehmen, löschen Sie ihren Host, ihre Verbindung und ihre Packs, mit ihren Zeilen in den
  Nummerntabellen. Tun Sie das, wenn kein Gerät dieses Hosts mehr anwählen kann. Die Bytes der anderen Hosts ändern sich nicht.
- Bei jeder Änderung stellt eine automatische Prüfung sicher, dass keine Bearbeitung die eingefrorene Generation geändert hat.
- Alle Generationen von Clients und Servern teilen sich einen Listener, ein Zertifikat und ein NAT-Loch.

**Grenzen.**

- Diese Methode eignet sich für einen bekannten Bestand: Geräte, die Sie ausgeliefert haben, mit einem Datum der Außerbetriebnahme,
  das Sie steuern. Sie eignet sich nicht für ein offenes Ökosystem ohne Grenze für die Zahl der Generationen.
- „Eingefroren“ heißt genau eingefroren. Packs haben keine Feld-Tags, daher ergibt ein irgendwo hinzugefügtes Feld, ein breiterer
  Typ oder eine andere Reihenfolge der Felder ein anderes Pack.
- Das Byte ist die Mux-ID des Hosts, die die Nummerntabelle der Beschreibung hält. Wenn Sie einen Host hinzufügen oder löschen,
  bleiben die Bytes der anderen Hosts. Aber das Byte eines gelöschten Hosts ist frei, und ein neuer Host, der beginnt, einen
  Multiplexer anzuwählen, kann es bekommen. Ein Gerät im Feld sendet weiter das Byte, mit dem es erstellt wurde. Behalten Sie einen
  außer Betrieb genommenen Host und seine Verbindung im Multiplexer, solange Geräte dieses Hosts anwählen können.
- AdHocAgent gibt eine Mux-ID nur einem Host, der einen Multiplexer anwählt und keine hat, und er gibt nie eine frei. Zwei Zweige
  einer Beschreibung, die einander nicht sehen, können ein Byte an zwei Hosts geben. Solche Konflikte und die Bytes, die nicht mehr
  verwendet werden, klären Sie selbst ([Die Mux-ID eines Hosts](MANUAL.de-DE.md#the-mux-id-of-a-host)).
- Ein Multiplexer muss mindestens zwei Verbindungen haben. Wenn nach einer Außerbetriebnahme nur eine Verbindung bleibt, behalten Sie
  die außer Betrieb genommene Verbindung im Tupel.

→ MANUAL: [Ein Protokoll weiterentwickeln](MANUAL.de-DE.md#evolving-a-protocol) ·
[Eine neue Generation ist ein neuer Host](MANUAL.de-DE.md#a-new-generation-is-a-new-host) ·
[Was die Bytes auf der Leitung ändert und was nicht](MANUAL.de-DE.md#what-changes-the-wire-and-what-does-not) ·
[Wann getrennte Generationen passen](MANUAL.de-DE.md#when-separate-generations-fit) ·
[Mehrere Generationen hinter einem Port](MANUAL.de-DE.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[Servergenerationen hinter einem Port](MANUAL.de-DE.md#server-generations-behind-one-port) ·
[Eine eingefrorene Generation in einer Pipeline schützen](MANUAL.de-DE.md#guarding-a-frozen-generation-in-a-pipeline)

</details>

<a id="r3-one-public-port-for-many-services"></a>
### R3. Ein öffentlicher Port für viele Dienste

*Einsatz: ein Edge-Server vor Browsern, mobilen Apps und Admin-Werkzeugen · ein Backend, das nie im Internet sein darf.*

**Problem.** Jeder Dienst braucht seinen eigenen Port, seine eigene Firewallregel und sein eigenes Zertifikat. Mobile Clients müssen
ein Backend erreichen, das nicht exponiert sein darf. Deshalb dekodiert ein Proxy vor dem Backend alle Daten und kodiert sie erneut.

**Von Hand gebaut.**

- ein Port je Dienst oder ein Proxy, der jede Anfrage untersucht, um sie zu routen,
- ein Gateway, das das Protokoll des Clients beendet und jeden Aufruf erneut absetzt,
- Zertifikate und Firewallregeln für jeden Endpunkt.

**AdHoc.** Listen Sie in einem Multiplexer die Verbindungen auf, die sich den Port teilen. Die Liste kann auch eine Verbindung
enthalten, an der der Edge-Host nicht beteiligt ist:

```csharp
// Sprachmarker der Hosts weggelassen
struct Browser : Host { }  struct Admin : Host { }  struct Mobile : Host { }
struct Edge    : Host { }   // besitzt den öffentlichen Port
struct Backend : Host { }   // nur von Edge erreichbar

interface Console     : Connects<Browser, Edge>    { /* Zustände und Zweige */ }
interface AdminLink   : Connects<Admin,   Edge>    { /* ... */ }
interface EdgeBackend : Connects<Edge,    Backend> { /* ... */ }   // die Trägerverbindung
interface Query       : Connects<Mobile,  Backend> { /* ... */ }   // Edge ist daran nicht beteiligt

interface EdgePort : Multiplex<(Console, AdminLink, Query)> { }
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

Zur Laufzeit:

- Das erste Byte jedes Sockets nennt den Host, der anwählt. Browser und Admin gehen an Verbindungen, die Edge selbst bedient.
- Mobile wählt denselben Port an, aber `Query` verbindet Mobile und Backend. Edge trägt die Bytes von `Query` in einem Tunnel über
  `EdgeBackend` und dekodiert sie nicht. Backend ist nie exponiert, und Mobile und Backend brauchen keine direkte Strecke.
- Mit `[Noise]` an einer Verbindung sind alle Verbindungen dieses Typs zur Laufzeit verschlüsselt: zuerst ein Noise-Handshake, dann
  ChaCha20-Poly1305-Records. Das erste Byte ist nicht verschlüsselt: Es geht vor dem Handshake.
- Bei der Bereitstellung wählen Sie einen gemeinsamen Port oder einen Port je Verbindung, und derselbe generierte Code bedient beide
  Varianten. Eine gemischte Variante kann zum Beispiel die Admin-Verbindung auf einem Port halten, den nur das LAN erreicht.

![Zwei Bereiche. Links, abgedunkelt: ein Port je Dienst. Browser und Admin wählen zwei Ports von Edge an, und Mobile wählt einen Port von Backend an. Es gibt drei Ports, drei Zertifikat-Badges und drei Firewall-Tags. Backend ist im Internet exponiert, unter einem roten Warndreieck. Rechts: ein Port. Browser, Admin und Mobile wählen je den einzigen Port 443 von Edge an. Jeder Pfeil hat an seinem Ende ein kleines gelbes Quadrat für sein erstes Byte: das Byte von Browser, von Admin und von Mobile. Ein Schloss ist am Port. Die Notiz: X25519-Schlüssel auf Edge, ein Noise-Handshake NK, dann ChaCha20-Poly1305-Records auf jeder Verbindung, und das erste Byte geht vor dem Handshake, nicht verschlüsselt. In Edge übergibt der Multiplexer EdgePort.apply(id), als Drehschalter dargestellt, Browser und Admin an die Verbindungen Console und AdminLink, die Edge selbst bedient. Query, die Verbindung von Mobile, geht als gestrichelter violetter Tunnel entlang des physischen Abschnitts EdgeBackend zu Backend weiter. Backend steht hinter einer Mauer mit der Beschriftung privates Netzwerk, nicht exponiert. Edge dekodiert Query nicht. Fußzeile: ein Listener, eine Adresse, ein Zertifikat, ein NAT-Loch. Gemeinsame oder getrennte Ports wählen Sie bei der Bereitstellung, mit demselben generierten Code.](docs/img/readme-edge-port.de-DE.svg)

**Warum es funktioniert.**

- Ein Listener, eine Adresse zum Veröffentlichen, ein Zertifikat zum Erneuern, ein Loch, das durch ein NAT zu öffnen ist.
- Das Backend bleibt privat. Der Edge-Server leitet `Query` weiter und implementiert es nicht erneut.
- Peers, die nur die Adresse teilen, die sie anwählen, behalten ihre eigenen Verbindungen, Packs und Zustandsautomaten.
- Den Packs wird nichts hinzugefügt: Das Byte wird nur einmal je Socket gesendet.

**Grenzen.**

- Eine weitergeleitete Verbindung braucht genau eine Trägerverbindung: eine physische Verbindung zwischen dem Host des Ports und
  einem Host der weitergeleiteten Verbindung. Wenn es keine Trägerverbindung gibt oder zwei, stoppt AdHocAgent und sagt Ihnen, was
  zu ändern ist.
- Ein gemultiplexter Port ist TCP oder WebSocket. Die Liste kann keine Verbindung mit `[UDP]` und keine virtuelle Verbindung
  enthalten.
- Beide Seiten müssen sich einig sein, dass der Port gemultiplext ist.
- Ein gepooltes Verbindungsobjekt bedient einen Aufrufer nach dem anderen, daher setzen Sie Ihre eigenen Felder in seiner Region
  `Connection Release` und beim Schließen zurück.

→ MANUAL: [Multiplexing](MANUAL.de-DE.md#multiplexing) · [Einen Multiplexer deklarieren](MANUAL.de-DE.md#declaring-a-multiplexer) ·
[Das erste Byte eines gemultiplexten Sockets](MANUAL.de-DE.md#the-first-byte-of-a-multiplexed-socket) ·
[Einmal deklariert, bei der Bereitstellung gewählt](MANUAL.de-DE.md#declared-once-chosen-at-deployment) ·
[Weitergeleitete Verbindungen in einem Multiplexer](MANUAL.de-DE.md#relayed-connections-in-a-multiplexer) ·
[Einen Multiplex-Port verdrahten](MANUAL.de-DE.md#wiring-a-multiplexed-port) · [Schlüssel einer Chiffre](MANUAL.de-DE.md#keys-of-a-cipher)

</details>

<a id="r4-a-client-that-never-loses-an-order-or-an-event"></a>
### R4. Ein Client, der nie eine Bestellung oder ein Ereignis verliert

*Einsatz: ein Telefon, das in einem Aufzug bezahlt · ein Tracker auf einer Mobilfunkstrecke, die alle paar Minuten ausfällt · eine
Außendienst-App in einem Keller.*

**Problem.** Der Socket fällt aus, wenn erst die Hälfte einer Bestellung oder eines Alarms gesendet ist. Wenn Sie die Daten erneut
senden, kann der Peer sie zweimal erhalten, und wenn nicht, gehen sie verloren. Nach dem Neuverbinden melden sich beide Seiten erneut
an und suchen, wo sie aufgehört haben.

**Von Hand gebaut.**

- eine Outbox, Sequenznummern und Bestätigungen, eine Wiederholungsschleife,
- Idempotenzschlüssel und eine Deduplizierungstabelle auf dem Server,
- ein Zustandsautomat für das Neuverbinden mit einem Handshake „wo war ich“.

**AdHoc.** Deklarieren Sie, wie lange eine Sitzung bleibt, nachdem ihr Socket geschlossen wurde, und welche Packs jede Seite mit
Garantie sendet:

```csharp
[Resumable(30 * 60)]
interface Shop : Connects<App, Backend> {
    [Resumable(0)] [L____________<Authorizing, App.Login>] struct Start { }       // vor der Anmeldung nichts aufzubewahren
    [Resumable(0)] [____________R<Working, Backend.Welcome>]
                   [____________R<Close, Backend.Denied>]  struct Authorizing { }

    [Resumable(60 * 60 * 24)]                                // eine arbeitende Sitzung wartet einen Tag auf ihr Telefon
    [l____________<(App.Order, App.Location)>]               // Location: eine Momentaufnahme, die nächste ersetzt sie
    [____________r<(Backend.Receipt, Backend.Welcome)>]      // auch Welcome: eine zurückgeholte Sitzung beantwortet die neue Anmeldung
    struct Working { }

    interface FromApp     : Resumable<App, App.Order>         { int resumable_megabytes => 10; }   // einmal, in der richtigen Reihenfolge
    interface FromBackend : Resumable<Backend, Backend.Receipt> { int resumable_megabytes => 4; }
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

Auf dem Backend ist die Wiederaufnahme ein Aufruf im gewöhnlichen Handler der Anmeldung (C#):

```csharp
var ext = conn.ext_connection;
long session_id = pack.resume_token != 0 ? ext.reclaim(pack.resume_token, account_id)   // eine geparkte Sitzung dieses verifizierten Kontos wechselt auf diesen Socket
                                         : ext.identify(account_id);         // eine erste Anmeldung
// mit Welcome(session_id) über ext.Internal antworten: nach dem Zurückholen ist das die geparkte Sitzung
```

Zur Laufzeit:

1. Wenn der Socket verloren geht, wird eine identifizierte Sitzung **geparkt**. Die Actors der Sitzung, deren Zustände, Ihre Objekte
   und das Journal bleiben erhalten. Der Socket und die Puffer gehen in ihre Pools zurück.
2. Offline kann die App weiter Bestellungen senden. Jede Bestellung geht sofort in das Journal (bis zur Grenze von 10 MB) und geht
   nach dem Neuverbinden hinaus. Eine `Location`, die die App in dieser Zeit sendet, wird verworfen.
3. Auf dem neuen Socket läuft die gewöhnliche Anmeldung. Auf dem Backend verschiebt `reclaim` die geparkte Sitzung auf den neuen
   Socket, noch in `Working`. Dann wird `resume` an beiden Enden ausgelöst.
4. Der Empfänger meldet seine Position, und der Sender gibt die Packs ab dort wieder. Jede Bestellung kommt **einmal, in
   Reihenfolge** an. Eine halb gesendete Bestellung wird ab dem Byte fortgesetzt, an dem der Socket aufhörte.

Die Kosten:

- eine Journalkopie jedes garantierten Packs bei jedem Senden,
- ein `Confirm_` je 64 KiB garantierter Packs, die der Empfänger erhält. `Confirm_` ist ein Dienst-Pack, das nur aus der Pack-ID
  besteht.

Die Packs selbst tragen keine zusätzlichen Daten, und Packs ohne Garantie werden nicht kopiert. Die Dienst-Packs werden für Sie
generiert, daher deklarieren Sie für sie nichts.

![Eine Zeitachse mit drei Bahnen: App oben, die Leitung in der Mitte, Backend unten. Es gibt drei Bänder: Socket 1, kein Netzwerk, Socket 2. Auf Socket 1 kommt Order 41 mit einem Häkchen an, und Receipt 41 kommt zurück. Eine Momentaufnahme Location geht durch. Eine rote Markierung schneidet Order 42 dort, wo der Socket ausfällt: verloren. In der Lücke, unter der Bahn App, hält das Journal 42 und 43. Order 43 wird offline gesendet und geht in das Journal. Order 41 wird nach der Bestätigung freigegeben. Eine offline gesendete Location wird verworfen. In der Lücke zeigt die Bahn Backend ein Kästchen für die geparkte Sitzung. Es hält den Actor, noch in Working, Ihre Objekte und das Journal der Sitzung, ohne Socket und ohne Puffer. Es wartet bis zu Resumable(60 * 60 * 24) Sekunden. Auf Socket 2: Login mit dem Token, dann reclaim auf dem Backend. Die geparkte Sitzung wechselt auf Socket 2, und resume wird an beiden Enden ausgelöst. Das Backend sendet ein Dienst-Pack Continue_ zurück. Dann werden Order 42 und 43 aus dem Journal wiedergegeben und einmal, in der richtigen Reihenfolge, abgehakt. Fußzeile: Sie deklarieren Resumable und Resumable<App, App.Order> und schreiben einen Aufruf von reclaim. Nicht abgedeckt: ein Neustart ohne resumable_sync_ms oder ein Sender ohne Journaldateien. Das führt zu resume(null) und einer neuen Synchronisierung.](docs/img/readme-never-lose.de-DE.svg)

**Warum es funktioniert.**

- Zwei Arten von Deklarationen und ein Aufruf ersetzen eine Outbox, ein Protokoll für die Neuübertragung, einen Deduplizierer und
  einen Zustandsautomaten für das Neuverbinden.
- Die Wiederaufnahme ist kein zweites Protokoll. Sie ist dieselbe Anmeldung und ein Aufruf von `reclaim`. Die Konversation auf dem
  Server geht in denselben Objekten weiter wie zuvor.
- Sie wählen die Zuverlässigkeit je Pack. Momentaufnahmen bleiben außerhalb des Journals.
- Wenn das Journal an seiner Grenze ist, hält die Sendewarteschlange an. Das ist Backpressure, kein Wachstum ohne Grenze.

**Grenzen.**

- Die Garantie hält so lange wie die Journaldateien des Senders. Nach einem Neustart wird die Sitzung nur mit `resumable_sync_ms`
  fortgesetzt. Sonst erhält der Empfänger `resume(null)` und synchronisiert neu.
- Wenn ein Zustand den Verlust der Journaldateien überstehen muss, beschreiben Sie ihn als Packs und speichern Sie diese. In einer
  Datei oder in einer Datenbankzeile ist ein Pack dieselben Bytes wie auf der Leitung. Bauen Sie den Zustand beim Start aus diesen
  Packs neu auf.
- Jede Seite, auch die App, identifiziert ihre Verbindung, bevor sie ein garantiertes Pack sendet.
- Die Sitzungs-ID ist kein Geheimnis. Authentifizieren Sie den Peer vor `reclaim`.

→ MANUAL: [Sitzungen, garantierte Zustellung, UDP](MANUAL.de-DE.md#sessions-guaranteed-delivery-udp) ·
[Eine Sitzung parken](MANUAL.de-DE.md#parking-a-session) · [Packs unterwegs im Moment des Verlusts](MANUAL.de-DE.md#packs-in-flight-at-the-moment-of-loss) ·
[Fortsetzen auf der annehmenden Seite: reclaim](MANUAL.de-DE.md#continuing-on-the-accepting-side-reclaim) ·
[Garantierte Zustellung](MANUAL.de-DE.md#guaranteed-delivery) · [Wie das Journal funktioniert](MANUAL.de-DE.md#how-the-journal-works) ·
[Was die Garantie kostet](MANUAL.de-DE.md#what-the-guarantee-costs) ·
[Wenn der Sender sein Journal verloren hat](MANUAL.de-DE.md#when-the-sender-has-lost-its-journal) ·
[Fallen bei der Identität von Sitzungen](MANUAL.de-DE.md#pitfalls-of-session-identity)

</details>

<a id="r5-guaranteed-where-it-matters-fresh-after-a-reconnect"></a>
### R5. Garantiert, wo es zählt, aktuell nach einem Neuverbinden

*Einsatz: Mehrspielerspiele · Roboter, Drohnen und Landmaschinen auf Funk- oder Mobilfunkstrecken, die von Zeit zu Zeit ausfallen.*

**Problem.** Eingaben, Befehle und Chat müssen einmal und in der richtigen Reihenfolge ankommen, aber Positionen und Akkuwerte müssen aktuell statt
zuverlässig sein. TCP hält bei jedem Verlust an, um bereits veraltete Daten erneut zu senden, und reines UDP verliert Befehle. Die
Strecke geht außerdem durch NAT und muss verschlüsselt sein.

**Von Hand gebaut.**

- Wiederherstellung der Sitzung und ein Pfad für das Neuverbinden,
- Sequenznummern, Bestätigungen und eine Warteschlange für das erneute Senden der Befehle,
- ein zweiter Pfad für Messwerte, der all das nicht nutzt,
- NAT-Keepalives und die TLS-Konfiguration auf beiden Seiten.

**AdHoc.** Über UDP ist jedes Pack standardmäßig garantiert, und Sie benennen die Packs, die verloren gehen dürfen:

```csharp
interface Volatile : _<(Client.PlayerPosition, Server.Telemetry)> { }   // Momentaufnahmen: die nächste ersetzt die letzte

[UDP<Volatile>(30 * 60)]                          // über UDP. Eine geparkte Sitzung wartet bis zu 30 Minuten
interface GameLink : Connects<Client, Server> {   // hier kein Resumable<...>: alles andere ist bereits garantiert
    [l____________<(Client.Input, Client.PlayerPosition, Chat)>]
    [____________r<(Server.Score, Server.Telemetry, Chat)>]
    struct Play { }
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

Zur Laufzeit:

- AdHocAgent deklariert für jeden Host einen garantierten Abschnitt. Der Abschnitt umfasst alles, was der Host sendet, außer
  `Volatile`. Wenn der Empfänger ein verlorenes Datagramm findet, gibt der Sender die garantierten Packs dieses Datagramms aus seinem
  Journal wieder. Eine verlorene Position ist weg, und die nächste Position ist bereits unterwegs.
- Jedes Datagramm kostet einen Header von 9 Byte, der auch die Bestätigungen trägt.
- Die Laufzeitbibliothek hält die NAT-Bindung mit einem Ping nach 15 s ohne Senden aktiv. Sie steuert auch die Geschwindigkeit mit
  Überlastkontrolle und sendet Nutzlasten von Datagrammen bis zu 1200 Byte.
- Mit `[Noise]` (NK, IK oder KK) an der Verbindung wird jedes Datagramm verschlüsselt und authentifiziert (ein Tag von 16 Byte).
- Eine Kette an der Verbindung (`[Zstd]`, `[ChaCha20]`) gilt für jedes Pack, daher kann ein verlorenes Datagramm den Kompressor
  oder die Chiffre für die nächsten Packs nicht beschädigen.
- Wenn ein Peer jede Kommunikation einstellt, wird seine identifizierte Sitzung geparkt, genauso wie über TCP. Ein Spieler, der
  offline geht, kann dann in dieselbe Sitzung zurückkehren.
- `PlayerPosition` (zwei Floats, 64 Bit) ist ein Value Pack: eine 64-Bit-Zahl in C# und Java, ohne Objekt je Messwert.

![Client links, Server rechts. Dazwischen liegt eine Reihe aus sechs Datagrammen auf einer gepunkteten UDP-Linie. Jedes Datagramm beginnt mit einem kurzen Header-Segment, das seine Nummer trägt. Eine Beschriftung erklärt es: Header von 9 Byte, mit Flags, Verbindungs-ID, Serie, Nummer. In den Datagrammen sind durchgehend orangefarbene Packs Input und Chat, mit den Nummern 1 bis 5 und einem kleinen Journalsymbol, garantiert. Gestrichelte graue Packs Position sind nicht garantiert. Eine rote Markierung trifft das dritte Datagramm, mit Input 3, Chat 4 und einer Position: verloren. Das vierte Datagramm, nur mit einer Position, zeigt die Lücke in den Nummern, und der Empfänger bittet um Fortsetzung. Zeile eins, garantiert, was Server empfängt: Input 3 und Chat 4 kommen im fünften Datagramm erneut, mit der Kennzeichnung: aus dem Journal wiedergegeben. Die Packs kommen einmal, in der richtigen Reihenfolge, an: 1 2 3 4 5. Zeile zwei, nicht garantiert: Die verlorene Position hat ein Kreuz, und die nächste Position kommt an. Die nächste ersetzt sie, ohne Wiedergabe. Unten links in Orange: UDP<Volatile>(30 * 60), mit der Beschriftung: Bei TCP benennen Sie die Packs, die nicht verloren gehen dürfen. Bei UDP benennen Sie die Packs, die verloren gehen dürfen. Eine Notiz: Position ist PlayerPosition mit den Feldern float x und float y. Sie hat 64 Bit, eine Zahl: ein Value Pack. Eine Karte mit Einstellungen: keepalive 15 s für NAT, idle 30 s, mtu 1200 Byte, window 256 KiB, Überlastkontrolle an, X25519-Schlüssel. Jedes Datagramm wird mit einem Tag von 16 Byte verschlüsselt und authentifiziert.](docs/img/readme-udp-selective.de-DE.svg)

**Warum es funktioniert.** Zuverlässigkeit ist eine Deklaration je Pack, nach Namen:

- *Bei TCP wählen Sie die Packs, die nicht verloren gehen dürfen.*
- *Bei UDP wählen Sie die Packs, die verloren gehen dürfen.*

Ein Socket, ein Zustandsautomat und ein Satz Handler tragen beide Arten von Packs. Wiederherstellung nach Verlust, NAT-Keepalive,
Überlastkontrolle und Verschlüsselung sind Teil der Laufzeitbibliothek, und ihre Einstellungen passen sie an. Sie pflegen sie nicht
als eigene Schicht.

**Grenzen.**

- Nicht in TypeScript: Ein Browser kann keinen UDP-Socket öffnen, daher ist ein Spieler im Browser ein eigener Host auf einer
  WebSocket-Verbindung.
- Dart hat UDP in `dart:io`, aber nicht in einem Web-Build.
- Eine Verbindung mit `[UDP]` hat ihren eigenen Port und kann nicht in einem Multiplexer sein.
- Die Journale einer Verbindung mit `[UDP]` haben eine feste Größe von 100 MB je sendendem Host.
- Identifizieren Sie die Verbindung, bevor Sie garantierte Packs senden.

→ MANUAL: [UDP-Verbindungen](MANUAL.de-DE.md#udp-connections) · [Jedes Pack garantiert, in beide Richtungen](MANUAL.de-DE.md#every-pack-guaranteed-both-ways) ·
[Packs über UDP ungeschützt lassen](MANUAL.de-DE.md#leaving-packs-unguarded-on-udp) · [Regeln für UDP-Verbindungen](MANUAL.de-DE.md#rules-for-udp-connections) ·
[Ketten je Pack auf Verbindungen, die Packs garantieren](MANUAL.de-DE.md#per-pack-chains-on-connections-that-guarantee-packs) ·
[Value Packs](MANUAL.de-DE.md#value-packs)

</details>

<a id="r6-a-gateway-that-never-needs-a-schema-update"></a>
### R6. Ein Gateway, das nie eine Schemaaktualisierung braucht

*Einsatz: Sensoren hinter einem Gateway · Geräte hinter NAT, die die Cloud über einen Rendezvous-Broker erreichen ·
Browser-Dashboards, die private Dienste über einen Hub erreichen · ein Werkzeug eines Technikers, das ein Fahrzeug über das Backend
erreicht, das das Fahrzeug angewählt hat.*

**Problem.** Der mittlere Host dekodiert jede Nachricht und kodiert sie erneut, was zwei Durchläufe und ein Heap-Objekt je Nachricht
kostet. Der mittlere Host sieht außerdem Klartext. Wenn eine Nachricht ein neues Feld erhält, müssen Sie jedes Gateway neu erstellen
und bereitstellen.

**Von Hand gebaut.**

- eine Brücke mit ihrer eigenen Kopie jedes Nachrichtentyps,
- ein eigenes Verfahren, um viele Geräte über einen Uplink zu multiplexen,
- Verschlüsselung, die am Gateway endet,
- Warteschlangen ohne Ende-zu-Ende-Backpressure.

**AdHoc.** Deklarieren Sie eine **virtuelle Verbindung** zwischen den beiden Endpunkthosts, mit dem Gateway nur auf ihrem Pfad:

```csharp
interface SensorToGateway : Connects<Sensor, Gateway> { [_____lr_____<Ping>] struct One { } }   // die physischen Abschnitte
interface GatewayToCloud  : Connects<Gateway, Cloud>  { [_____lr_____<Ping>] struct One { } }

[Zstd(6), ChaCha20]                                   // Ende zu Ende: einmal komprimiert, über das Gateway hinweg versiegelt
interface SensorToCloud : VirtuallyConnects<Sensor, Cloud, Gateway> {
    int VirtuallyConnects<Sensor, Cloud, Gateway>.MaxTunnels => 65536;   // viele Sensoren, ein Uplink: eine tunnel_id von 2 Byte
    [l____________<(Sensor.Reading, Sensor.Alarm)>]
    [____________r<Cloud.Config>]
    struct Run { }
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

Zur Laufzeit:

- Sensor und Cloud erhalten die volle Verbindung (Packs, Actor, Zustandsautomat) auf einem Tunnel. Das Gateway erhält ein generiertes
  **Relay** und einen Router. In der Region `Tunneling` des Routers ordnet Ihr Code eine `tunnel_id` der ausgehenden Verbindung zu.
- Das Relay leitet die Bytes jedes Tunnels weiter, dekodiert sie aber nicht und setzt sie nicht zusammen, und es hat das Schema
  nicht. Ein Tunnel mit 1 GB und ein Tunnel mit 64 Byte kosten es denselben Speicher.
- Wenn der Uplink langsam ist, stoppt das Relay seine Lesevorgänge, und die TCP-Backpressure erreicht den ursprünglichen Sender. Im
  Gateway wächst keine Warteschlange.
- Wenn ein Sensor mitten in einem Frame verschwindet, endet nur sein eigener Tunnel, mit `ABORT`. Der Uplink und die anderen Tunnel
  laufen weiter. Actors, Fristen, `[Grouped]` und garantierte Zustellung funktionieren durch einen Tunnel wie auf einer direkten
  Strecke.
- Die Kette läuft nur an den beiden Endpunkten, daher leitet das Gateway komprimierte, verschlüsselte Chunks weiter und hält keinen
  Schlüssel. Sie können auch eine Kette auf dem Funkabschnitt hinzufügen: Ketten auf den Hops schützen die Strecken, und eine
  Tunnelkette schützt die Konversation.

![Vier Sensoren links (Tunnel 1 bis 4), ein Gateway in der Mitte, die Cloud rechts. Kurze blaue Funkabschnitte gehen von den Sensoren zum Gateway, jeder in einer dünnen Hülle. Ein Abschnitt hat Schlüsselsymbole an seinen beiden Enden, mit der Beschriftung: optionale Hop-Kette je Funkabschnitt, schützt nur die Strecke. Ein dicker blauer Uplink geht vom Gateway zur Cloud. Er trägt die Tunnel-Frames aller Sensoren, gemischt, mit der Beschriftung frame = [id][tid][len][data]…[0]. Die tunnel_id jedes Frames ist violett, und die Daten sind als versiegelt schraffiert. Oben geht ein verschachteltes Bündel gestrichelter violetter Linien von jedem Sensor über das Gateway direkt hinunter in die Cloud. Seine Beschriftung ist SensorToCloud: VirtuallyConnects<Sensor, Cloud, Gateway> mit [Zstd(6), ChaCha20] Ende zu Ende. Auf dem Bündel liegt ein versiegelter Umschlag, mit einer Notiz: versiegelte Chunks, das Gateway hält keinen Schlüssel. Im Gateway gibt es nur einen Trichter, eine kleine Router-Tabelle und drei Chips. Der Trichter ist das Relay: Es liest die Pack-ID und die tunnel_id und leitet Regionen weiter. Die Router-Tabelle ist Tunneling (Ihr Code): tunnel_id zum Uplink. Die Chips: kein Schema, kein Schlüssel, eine Region im Speicher. Ein orangefarbener Hinweis: Sensor.Reading erhält ein neues Feld, und Sie erstellen das Gateway nicht neu. Der Funkabschnitt von Sensor 3 ist durchtrennt (weg). Sein Frame auf dem Uplink endet mit einem roten ABORT statt dem Terminator. Nur Tunnel 3 endet. Der Uplink und die anderen Tunnel laufen weiter. Unten geht ein blasser orangefarbener Backpressure-Pfeil vom Uplink zurück unter dem Gateway zu einem Sensor. Der Uplink ist langsam, das Relay stoppt seine Lesevorgänge, das TCP-Fenster schließt sich, und der Sender wird langsamer. Das ist Ende-zu-Ende-Backpressure, und im Gateway wächst keine Warteschlange.](docs/img/readme-gateway-relay.de-DE.svg)

**Warum es funktioniert.**

- Das Gateway kennt das Schema nicht. Wenn sich Sensor-Packs ändern, ändern Sie das Gateway nicht und stellen es nicht neu bereit.
- Konstanter Speicher und Ende-zu-Ende-Backpressure ersetzen wachsende Warteschlangen.
- Die Nutzlast bleibt über den Hop hinweg vertraulich, weil das Relay keinen Code für Stufen hat und keinen Klartext sieht.
- Eine Deklaration liefert den Code des Gateways und den Code der Endpunkte. AdHocAgent prüft die Route gegen die physischen
  Abschnitte.

Ein Relay ist nur dann die richtige Wahl, wenn der mittlere Host nicht lesen darf, was er trägt. Wählen Sie danach, was der mittlere
Host tun muss:

| Der mittlere Host muss… | Verwendung | Rezept |
|:--|:--|:--|
| Bytes zwischen Verbindungen routen und sie nie lesen | eine virtuelle Verbindung und ihr generiertes Relay | dieses |
| der eine öffentliche Port vor einem verborgenen Host sein | eine weitergeleitete Verbindung in einem Multiplexer | [R3](#r3-one-public-port-for-many-services) |
| eine Nutzlast aufbewahren und später wiedergeben, ohne ihr Schema | ein Trim | [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read), [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) |
| nach Metadaten routen und die Nutzlast opak lassen | Pack-Header und ein Trim | [R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) |
| einen Aufruf beantworten, indem er weiter aufruft | ein kaskadierender RPC | [MANUAL](MANUAL.de-DE.md#cascading-rpc-multi-hop-relay) |
| den Inhalt untersuchen, transformieren oder per Fan-out verteilen | eine intelligente mittlere Schicht (Smart middle), die Sie aus der Stream-API bauen (AdHoc generiert keine) | [MANUAL](MANUAL.de-DE.md#choosing-what-the-middle-tier-does) |

**Grenzen.**

- `[ChaCha20]` verbirgt, authentifiziert aber nicht. Ein Relay kann den Tunnel nicht lesen, aber es kann die Bytes ändern, und die
  Endpunkte erkennen diese Änderung nicht. Für Integrität fügen Sie eine MAC-Stufe hinzu.
- Für eine Kette auf einem Tunnel fügt Ihr Code den Schlüssel an beiden Endpunkten ein, mit einem neuen Schlüssel für jeden Stream.
- Während ein Relay auf eine langsame ausgehende Verbindung wartet, empfängt seine eingehende Verbindung nichts anderes.
- Eine virtuelle Verbindung geht nur über physische Abschnitte und steht nie in der Liste eines Multiplexers.

→ MANUAL: [Virtuelle Verbindungen und Relays](MANUAL.de-DE.md#virtual-connections-and-relays) ·
[Eine virtuelle Verbindung deklarieren](MANUAL.de-DE.md#declaring-a-virtual-connection) ·
[Reine Tunnel und strukturierte virtuelle Verbindungen](MANUAL.de-DE.md#tunnel-only-and-structured-virtual-connections) ·
[MaxTunnels](MANUAL.de-DE.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay: das Primitiv der Laufzeitbibliothek](MANUAL.de-DE.md#relay-the-runtime-primitive-on-a-relay-host) · [Einen Tunnel schließen](MANUAL.de-DE.md#closing-a-tunnel) ·
[Transformationsketten über einen Tunnel](MANUAL.de-DE.md#transform-chains-over-a-tunnel) ·
[Auswählen, was die mittlere Schicht tut](MANUAL.de-DE.md#choosing-what-the-middle-tier-does)

</details>

<a id="r7-live-dashboards-and-consoles-in-the-browser"></a>
### R7. Live-Dashboards und Konsolen im Browser

*Einsatz: Web-Apps · Bedienerkonsolen · Flotten- und Monitoring-Dashboards.*

**Problem.** Ein Browser-Dashboard in TypeScript braucht all dies über eine Verbindung:

- Live-Daten, die der Server an das Dashboard pusht,
- typisierte Aufrufe an den Server,
- manchmal eine Frage vom Server zurück an den Browser,
- Abonnements, die enden, wenn der Tab geschlossen wird.

**Von Hand gebaut.**

- ein Abfrage-Endpunkt und ein separater Push-Kanal,
- ein Textumschlag mit einem Typ-String und einer Anfrage-ID,
- eine Map offener Anfragen mit Timeouts,
- eine Abonnententabelle mit einem Aufräumer,
- TypeScript-Schnittstellen, die aus Serverklassen kopiert sind,
- 64-Bit-IDs, die als Strings gesendet werden.

**AdHoc.** Eine Verbindung und drei Actor-Formen, jede mit ihren eigenen Kosten. `Dashboard` ist ein Host mit `InTS`, und `Server`
ist ein Host mit `InJAVA`:

```csharp
class Sample { int metric; longJS at; float value; }   // longJS: ein 64-Bit-Feld im Bereich ±2⁵², exakt in einer TypeScript-number

interface Console : Connects<Dashboard, Server>
{
    interface Notify : Actor                            // Funktionsgruppe: Fire-and-Forget, in beide Richtungen
    {
        [____________r<(Note, Alert)>] struct Messages { }
        [l____________<Flag>]          struct Flags    { }
    }

    (L____________, CpuList) getCpu(ForPeriod req);     // RPC: der Browser fragt den Server
    (____________R, Status)  status(NoArg _);           // RPC: der Server fragt den Browser

    [Idle(120)]                                         // ein Tab, der nicht mehr erneuert, wird freigegeben
    interface Feed : Actor                              // zustandsbehaftet: bis zu 16 Live-Abonnements je Tab
    {
        int Actor.MaxActiveInstances => 16;

        [L____________<Live, Subscribe>]
        struct Start { }

        [____________r<Sample>]                         // vom Server gepusht
        [l____________<Subscribe>]                      // erneuert die Lease
        [L____________<End, Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Ein Browser-Dashboard in TypeScript und ein Java-Server, verbunden über einen einzigen WebSocket, mit drei Bahnen für drei Formen der Konversation. Orange zeigt Packs, die der Browser sendet, Blau zeigt Packs, die der Server sendet, und Gelb zeigt, was generiert wird. Notify, eine Funktionsgruppe: Der Server pusht Note und Alert, und der Browser sendet Flag. Ein gemeinsames Objekt auf jedem Host bedient sie, und es gibt nichts zu holen, zu verfolgen oder freizugeben. Der RPC getCpu: Die aufrufende Instanz des Browsers durchläuft Call, Reply und End, während ForPeriod hinausgeht und CpuList zurückkommt. Der Server antwortet über einen gepoolten Kontext, den er nicht registriert. Der RPC status hat dieselbe Form in der Gegenrichtung: Der Server fragt, und der Browser antwortet. Feed: bis zu sechzehn zustandsbehaftete Abonnements unter Idle 120, jedes ein Instanzpaar mit eigener Adresse. Subscribe öffnet ein Abonnement, und der Server pusht Packs vom Typ Sample. Eine Erneuerung vom Browser hält das Abonnement aktiv. Auf dem Server beendet eine Sanduhr eine Instanz, wenn der Browser sie nicht rechtzeitig erneuert. Die eigenen Samples des Servers zählen nicht als Erneuerungen. Der Socket dispatcht nach Pack-ID und Actor-Adresse. Ein Vorhängeschloss zeigt, dass der Serverschlüssel jeden Record versiegelt (Noise NK, ChaCha20-Poly1305), und der Browser pinnt diesen Schlüssel. Ein Chip sagt: keine Typ-Strings, keine Korrelations-IDs, kein switch, kein Aufräumer.](docs/img/readme-recipe-dashboard.de-DE.svg)


**Zur Laufzeit.**

- Alle Daten gehen über einen WebSocket, den der Browser anwählt. Der Empfänger dispatcht nach Pack-ID und Actor-Adresse, nie
  nach einem Typ-String.
- `Notify` ist ein gemeinsames Objekt je Host. Der Browser ruft `Notify.Flags.send_Flag(flag, conn)` jederzeit auf, und es gibt
  nichts zu holen, zu verfolgen oder freizugeben.
- `getCpu`: Die Antwort erreicht den Code, der gefragt hat, und Ihr Code sendet keine Anfrage-ID. Wenn der Pool freie Objekte hat,
  belegt keine Seite bei einem Aufruf Speicher für ein Actor-Objekt.
- `Feed`: Jedes Abonnement ist ein Instanzpaar mit eigener Adresse. Nur Packs vom Browser erneuern `[Idle(120)]`, nicht die Packs
  `Sample`, die der Server pusht. Dadurch enden die Abonnements eines eingefrorenen Tabs automatisch. Ein geschlossener Tab schließt
  die Verbindung und alle ihre Instanzen.
- Mit `[Noise(NoiseAttribute.Pattern.NK)]` an der Verbindung ist jede Laufzeitverbindung dieses Typs verschlüsselt, auf `ws://` und
  auf `wss://`. Die Verbindung führt zuerst einen Noise-NK-Handshake aus und verwendet dann ChaCha20-Poly1305 für jeden Record. Der
  TypeScript-Client pinnt den Schlüssel des Servers in der generierten Region „The keys of Noise“.

**Warum es funktioniert.**

- Eine Beschreibung ist der Vertrag zwischen TypeScript und Java: Typen, Push, Aufrufe in beide Richtungen und der Lebenszyklus
  eines Abonnements. Der Generator generiert passenden Code für beide Enden, und Sie ändern den Vertrag an einer Stelle.
- Jede Form zahlt nur für das, was sie braucht:
  - Eine Funktionsgruppe legt nichts an und verfolgt nichts.
  - Ein RPC braucht keine Map von Anfrage-IDs, und sein Antwortender registriert nichts.
  - Ein Abonnement ist ein gepooltes Instanzpaar.
- `longJS` hält IDs bis 2⁵² − 2 exakt in einem einfachen `number` von TypeScript. Auf der Leitung macht es sie schmaler, wie jedes
  Feld mit `[MinMax]`.

**Grenzen.**

- Ein TypeScript-Host wählt nur an. Er kann keine Verbindungen annehmen.
- Die RPC-Kurzform setzt keine Grenze für gleichzeitige Aufrufe. Um eine Grenze zu setzen, schreiben Sie den vollständigen Actor
  mit `MaxActiveInstances`.
- Handler laufen auf den Schleifen der Verbindung, daher hält ein langsamer Handler seine Richtung an. Geben Sie lange Arbeit an
  einen anderen Thread ab.

→ MANUAL: [Vier Actor-Arten](MANUAL.de-DE.md#four-kinds-of-actor) · [Actor als Funktionsgruppe](MANUAL.de-DE.md#function-group-actor) ·
[RPC-Methoden](MANUAL.de-DE.md#rpc-methods) · [\[Deadline\] und \[Idle\]](MANUAL.de-DE.md#per-instance-timers-deadline-and-idle) ·
[longJS](MANUAL.de-DE.md#longjs-and-ulongjs) · [Schlüssel einer Chiffre](MANUAL.de-DE.md#keys-of-a-cipher) ·
[Die zwei Schleifen](MANUAL.de-DE.md#the-two-loops-threads-and-actor-handlers)

</details>

<a id="r8-long-running-jobs-with-progress-cancel-and-deadlines"></a>
### R8. Lang laufende Jobs mit Fortschritt, Abbruch und Fristen

*Einsatz: Exporte, Renderings und Berichte in Apps · Batch-Importe auf einem Backend · Testroutinen auf einem Feldcontroller.*

**Problem.** Ein Job dauert Minuten, und der Benutzer will seinen Fortschritt sehen, ihn abbrechen und mehrere Jobs gleichzeitig
ausführen. Der Server muss die Anzahl der Jobs je Client begrenzen und die Jobs anhalten, die hängen. Eine verspätete Nachricht darf
einen beendeten Job nie wieder starten.

**Von Hand gebaut.**

- ein Start-Endpunkt, der eine Job-ID zurückgibt,
- ein Polling-Endpunkt oder ein Push-Kanal für den Fortschritt,
- eine Jobtabelle mit einer Statusspalte und ein Abbruch-Endpunkt,
- ein Timer je Job und ein Zähler je Client,
- Sondercode für jede Race Condition.

**AdHoc.** Der Job ist ein zustandsbehafteter Actor: ein kleiner Zustandsautomat, den beide Hosts ausführen.

```csharp
interface Export : Actor
{
    int Actor.MaxActiveInstances => 8;                    // acht Jobs je Client gleichzeitig

    [L____________<Reply, ExportRequest>]
    struct Call { }

    [____________R<Running, ExportAccepted>]
    [____________R<End, ExportRejected>]
    struct Reply { }

    [Deadline(600)]                                       // eigene zehn Minuten für jeden Job
    [____________r<ExportProgress>]                       // der Server meldet, der Zustand bleibt
    [l____________<ExportCancel>]                         // der Client fragt nach einem Abbruch
    [____________R<End, (ExportResult, ExportCancelled)>]
    struct Running { }
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Links ist der Zustandsautomat Export, den beide Hosts ausführen. Er hat vier Kästen: Call, Reply, Running und End. Die Farbe jedes Pfeils zeigt den Sender. ExportRequest kommt vom Client. ExportAccepted oder ExportRejected kommt vom Server. ExportProgress vom Server und ExportCancel vom Client sind Schleifen, die in Running bleiben. ExportResult oder ExportCancelled geht vom Server zu End. Eine Sanduhr in Running zeigt Deadline 600 Sekunden. Eine Beschriftung sagt, dass der Server Running führt und dass der Client nur anfragen kann. Rechts ist eine Verbindung mit drei Instanzpaaren, einem je Job, unter einem Zähler 3 von 8 (MaxActiveInstances). Jedes Paar hat seine eigene Adresse und seinen eigenen Zustand. Zwei Paare sind in Running, jedes mit seiner eigenen Sanduhr in einem anderen Füllstand. Ein Paar ist noch in Reply. Ein neuntes Acquire endet in einem grauen Kasten: null, abgelehnt, nichts gesendet. Wenn ein Peer eine neunte Instanz öffnet, wird seine Verbindung abgebrochen. Unten ist die Race Condition, die die Epoch schließt. Das ExportCancel des Clients mit Epoch 2 kreuzt das ExportResult des Servers. Die Serverinstanz ist schon freigegeben, daher kommt der Abbruch für eine unbekannte Instanz mit einer Epoch ungleich 0 an, und der Server verwirft ihn. Der Client empfängt das Ergebnis, und der Job ist fertig.](docs/img/readme-recipe-long-jobs.de-DE.svg)


**Zur Laufzeit.**

- `Export.Acquire(conn)` (`acquire` in TypeScript) öffnet einen Job. Jeder Job ist ein Instanzpaar mit eigener Adresse, daher können
  acht Jobs gleichzeitig auf einem Socket laufen.
- Ein neuntes `Acquire` gibt `null` zurück (`undefined` in TypeScript) und sendet nichts. Wenn ein Peer einen neunten Job öffnet,
  behandelt der Host den Peer als feindlich und bricht die Verbindung ab. Schreiben Sie Ihre eigene Zulassungsregel (zum Beispiel ein
  Kontingent je Konto) in den Einfügepunkt `Check limit`.
- Nur der Server führt `Running`, daher kann der Client nur anfragen: `ExportCancel` ist ein Verweil-Pack. Der Server entscheidet mit
  `ExportCancelled` oder `ExportResult`. Der generierte Code lehnt es ab, ein Pack zu senden, das der aktuelle Zustand nicht erlaubt.
- Jeder Übergang erhöht die 4-Bit-Epoch der Instanz, und jedes Pack trägt diese Epoch. Ein Abbruch, der das Ergebnis kreuzt, kommt für
  eine Serverinstanz an, die nicht mehr existiert. Die Epoch des Abbruchs ist nicht 0, daher verwirft der Server ihn, und der Client
  empfängt das Ergebnis wie gewohnt.
- `[Deadline(600)]` kostet ein Feld je Instanz und kein Timer-Objekt. Wenn die Zeit abläuft, gibt `OnDeadline` nur diesen Job frei,
  und die Verbindung und die anderen Jobs laufen weiter.
- Geben Sie in `END OnActivate` das Ergebnis an ein Objekt, das länger lebt als die Konversation. Dann geht die Instanz für den
  nächsten Job in ihren Pool zurück.

**Warum es funktioniert.** Der Lebenszyklus eines Jobs ist ein deklarierter Zustandsautomat, den beide Hosts ausführen und
durchsetzen. Die üblichen Race Conditions können nicht auftreten, weil jeder Zustand eine führende Seite hat und die Epoch alte Packs
verwirft. Ein Job kostet eine Instanz aus einem Pool und ein Feld für die Frist. Sie brauchen keine Jobtabelle, kein Polling und kein
Aufräumen.

**Grenzen.** In einem Zustand, den der Server führt, ist ein Abbruch nur eine Anfrage, die der Server beantwortet, und die
Beschreibung zeigt das. `[Deadline]` und `[Idle]` beenden eine Instanz, aber `[ReceiveTimeout]` und `[TransmitTimeout]` beenden die
ganze Verbindung.

→ MANUAL: [Wenn die RPC-Kurzform nicht reicht](MANUAL.de-DE.md#when-the-rpc-shorthand-is-not-enough) ·
[Die Seite, die einen Zustand führt](MANUAL.de-DE.md#the-side-that-leads-a-state) ·
[Eine Instanz öffnen und ihre Grenze](MANUAL.de-DE.md#opening-an-actor-instance-and-its-limit) ·
[Wie eine Instanz endet](MANUAL.de-DE.md#how-an-actor-instance-ends) ·
[\[Deadline\] und \[Idle\]](MANUAL.de-DE.md#per-instance-timers-deadline-and-idle) ·
[Ihr Code lebt im Actor](MANUAL.de-DE.md#your-code-lives-in-the-actor)

</details>

<a id="r9-fan-out-subscriptions-with-leases"></a>
### R9. Fan-out-Abonnements mit Leases

*Einsatz: Marktdaten für Trader · eine neue Konfiguration oder ein Alarm an jedes Fahrzeug eines Modells · Chaträume · Watcher
einer Live-Liste.*

**Problem.** Ein Ereignis muss jeden Abonnenten eines Feeds erreichen, über jede Verbindung oder jedes Relay. Abonnenten kommen und
gehen, und manche von ihnen verschwinden, ohne das Abonnement zu beenden.

**Von Hand gebaut.**

- Maps von Abonnenten nach Verbindungs-ID, unter einer Sperre,
- Lease-Zeitstempel und ein Aufräumer-Thread,
- Bereinigungscode auf jedem Pfad, der eine Verbindung schließt,
- ein separater Pfad für Abonnenten, die über ein Gateway kommen.

**AdHoc.** Ein Abonnement ist ein zustandsbehafteter Actor mit dem Attribut `[Grouped]`, und `[Idle]` ist seine Lease:

```csharp
interface Telemetry : Connects<Vehicle, Backend>
{
    [Idle(300)]                                   // ein Fahrzeug, das nicht mehr erneuert, wird freigegeben
    [Grouped]                                     // das Backend sammelt Instanzen aller Verbindungen in Gruppen
    interface Subscription : Actor
    {
        int Actor.MaxActiveInstances => 4;

        [L____________<Live, Vehicle.Subscribe>] // "Modell X, Region Y"
        struct Start { }

        [____________r<(Backend.ConfigUpdate, Backend.RegionAlert)>]
        [l____________<Vehicle.Subscribe>]        // Erneuerungen verlängern die Lease
        [L____________<End, Vehicle.Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Der Speicher des Backends hält Connection.Groups, eine Liste von drei Gruppen: Modell X Region Y, Modell X Region Z und Etage 3. Jede Gruppe ist eine Kette von Abonnementinstanzen, verknüpft über ihre eigenen Felder prev und next. Am Kopf jeder Kette ist eine Sperre: Die Gruppe ist ihre eigene Sperre. Ein ConfigUpdate geht in die erste Gruppe und läuft ihre Kette entlang. Von jedem Mitglied geht ein Pack in die Sendewarteschlange des Fahrzeugs dieses Mitglieds, daher verzögert ein langsames Fahrzeug die anderen nicht. Rechts sind sechs Fahrzeuge, jedes mit seiner eigenen Strecke zum Backend. Drei Mitglieder gehen von selbst. V4 verlässt die erste Gruppe, nachdem sein Unsubscribe die Instanz beendet. V3 verblasst aus der zweiten Gruppe, wenn Idle 300 abläuft, weil V3 seine Erneuerungen eingestellt hat. V6 fällt aus der dritten Gruppe, wenn ein Blitz seine Verbindung unterbricht. Die Fußzeile sagt: keine Abonnenten-Map, kein Aufräumer, Beitreten und Verlassen in O(1) ohne Speicherbelegung, und Idle zählt nur, was das Fahrzeug sendet.](docs/img/readme-recipe-fanout.de-DE.svg)


Ihr Code auf dem Backend (Java). Ein Abonnement tritt einer Gruppe bei, und ein Push durchläuft eine Gruppe:

```java
// ein Abonnement kommt an: die Instanz tritt der Gruppe ihres Modells und ihrer Region bei (groupFor gehört Ihnen)
Subscription.State.Start.OnReceived.Vehicle_Subscribe.handlers.add(
        (pack, conn, actor, transmitter) -> actor.join(conn, groupFor(pack)));

// ein Push an eine Gruppe: unter ihrer eigenen Sperre durchlaufen (jedes Senden stellt nur in die Warteschlange)
g.acquire();
try { for (Subscription s = g.head; s != null; s = s.next) Subscription.State.Live.ONE.transmitter.send(update, s.connection, s); }
finally { g.release(); }
```

**Zur Laufzeit.**

- Einer Gruppe beizutreten oder sie zu verlassen kostet O(1) und belegt keinen Speicher. Durchlaufen Sie eine Gruppe unter ihrer
  eigenen Sperre, mit `acquire` und `release` wie oben. TypeScript hat nur einen Thread, daher durchläuft es eine Gruppe ohne Sperre.
- Der Durchlauf hält die Sperre nur, während er Packs in Warteschlangen stellt, weil ein Senden ein Pack nur in die Warteschlange
  seiner Verbindung stellt. Eine volle Warteschlange lehnt das Pack mit `false` ab, daher verzögert ein langsames Fahrzeug nie die
  anderen.
- Eine Instanz verlässt ihre Gruppe von selbst, in ihrem `Release`. Das geschieht nach `Unsubscribe`, wenn `[Idle]` oder eine
  `[Deadline]` abläuft oder wenn ihre Verbindung oder ihr Tunnel geschlossen wird. Dadurch hält eine Gruppe nie einen Abonnenten, der
  weg ist.
- `[Idle]` zählt nur die Packs, die vom Fahrzeug kommen. Updates, die Sie an einen verschwundenen Abonnenten pushen, halten ihn nicht
  am Leben.
- Auf dieselbe Weise hält `Connection.Groups` Listen von Gruppen anderer Arten: Instrumente, Modelle, Regionen oder Räume.
- Abonnenten hinter Relay-Hosts funktionieren auf dieselbe Weise. Wenn Sie den Actor auf einer virtuellen Verbindung deklarieren,
  stellt der Server die Instanzen aus allen seinen Relays in seine Gruppen. Wenn ein Tunnel geschlossen wird, verlassen seine
  Mitglieder ihre Gruppen.
- Innerhalb einer Verbindung fügt ein Multicast-Actor (`MaxActiveInstances => +4`) auf der Leitung eine Gruppenadresse hinzu.
  `cast(pack, connection)` sendet das Pack einmal, und der Peer gibt es an jedes Mitglied.

**Warum es funktioniert.** Jede Art, auf die die Konversation enden kann, beendet auch die Mitgliedschaft. Daher brauchen Sie keine
Abonnententabelle, keinen Aufräumer und keine Lease-Einträge. Die Daten, die Sie für einen Abonnenten halten, sind in der Instanz, und
jeder Handler empfängt die Instanz. Bei Marktdaten werden die Ticks mit `[MinMax]`, Varints und `TimeSpanDef` für jüngste Zeitpunkte
kleiner ([R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes)). Aufträge gehen über einen garantierten Abschnitt auf
derselben Verbindung ([R4](#r4-a-client-that-never-loses-an-order-or-an-event)).

**Grenzen.** Eine Gruppe ist eine Liste im Speicher eines Hostprozesses. Wenn ein Backend mehrere Prozesse hat, muss Ihr Code
zwischen ihnen routen. Ein Schwarm mit `UNLIMITED` setzt keine Grenze für die Anzahl der Instanzen, die ein Peer öffnen kann.
Verwenden Sie ihn nur zwischen vertrauenswürdigen Hosts.

→ MANUAL: [Actors vieler Verbindungen: \[Grouped\]](MANUAL.de-DE.md#actors-of-many-connections-grouped) ·
[\[Deadline\] und \[Idle\]](MANUAL.de-DE.md#per-instance-timers-deadline-and-idle) · [Die Gruppenadresse](MANUAL.de-DE.md#the-group-address) ·
[Wie eine Instanz endet](MANUAL.de-DE.md#how-an-actor-instance-ends) · [Nebenläufigkeitsmodi](MANUAL.de-DE.md#concurrency-modes)

</details>

<a id="r10-files-media-and-ota-updates-of-any-size-resumable"></a>
### R10. Dateien, Medien und OTA-Updates jeder Größe, fortsetzbar

*Einsatz: Firmware für Fahrzeuge und Feldcontroller · Videoanhänge in einer Chat- oder Außendienst-App · Archive zwischen Diensten.*

**Problem.** Hunderte Megabyte müssen über eine Strecke mit Aussetzern in einen Host gehen, der sie nicht im Speicher halten kann.
Nach einem Aussetzer darf eine Übertragung nicht wieder bei null beginnen, und sie darf nicht ewig warten. Der Empfänger muss die
Daten prüfen, bevor er sie verwendet.

**Von Hand gebaut.**

- Multipart- oder Range-Download-Endpunkte,
- ein Protokoll zur Wiederaufnahme mit Chunks und Offsets,
- temporäre Dateien auf jedem Hop,
- ein Prüfsummenschritt und ein Timeout je Übertragung,
- Größenprüfungen, nachdem die Daten angekommen sind.

**AdHoc.** Wählen Sie das Werkzeug nach der Form der Übertragung:

| Die Übertragung | Deklarieren | Was Sie erhalten |
|:--|:--|:--|
| eine Datei oder ein Archiv mit bekannter Länge | ein Feld `[S(N)] File` | eine Varint-Länge, dann die Bytes, die von Ihrer Quelle zum Socket und vom Socket in Ihre Senke gehen.<br>Wenn die Summe größer als `N` ist, lehnt der Empfänger sie ab, bevor er ein Byte der Nutzlast liest |
| ein Live-Feed oder Daten mit einer Länge, die am Anfang nicht bekannt ist | ein Feld `[S(N)] Stream` | Chunks `[len][data] … [0x0000]`, jede Länge in zwei Byte.<br>Die Quelle kann früh oder nie aufhören.<br>Beide Seiten setzen `[S(N)]` durch |
| Hunderte MB über eine Strecke mit Aussetzern | Chunk-Packs in einem zustandsbehafteten Actor + `Resumable<Sender, Chunk>` | ein verlorener Socket parkt die Sitzung.<br>Nach dem Neuverbinden sendet das Journal genau die Daten erneut, die der Empfänger nicht vollständig erhalten hat |
| ein Neustart oder ein Ausfall, der länger als die Sitzung dauert | ein Offset in einem Pack, den der Empfänger im persistenten Speicher hält | eine neue Sitzung setzt ab diesem Offset fort |

AdHoc überträgt seine eigenen Projekte auf diese Weise: Jedes Hochladen einer Beschreibung und jedes Herunterladen von generiertem
Code ist eine Liste von Einträgen `(path, [S(0x5_000_000)] Stream)`. AdHoc komprimiert sie während der Übertragung, und kein Puffer
hat irgendwo die Größe des Archivs.

Ein OTA-Update über eine Mobilfunkstrecke verwendet die letzten zwei Zeilen zusammen:

```csharp
/**
<see cref = 'InJAVA'/>-                                  // auf dem Fahrzeug ist FirmwareChunk abstrakt...
<see cref = 'FirmwareChunk'/>
<see cref = 'InJAVA'/>                                   // ...und jedes andere Pack konkret
*/
struct Vehicle : Host { }

class FirmwareChunk { uint offset; [D(65_536)] Binary[,] data; }   // bis zu 64 KiB je Chunk

[Resumable(60 * 60 * 24)]                                // eine geparkte Sitzung wartet einen Tag
interface Telemetry : Connects<Vehicle, Fleet>
{
    /* ... Ihre Anmeldezustände ... */

    interface Update : Actor
    {
        int Actor.MaxActiveInstances => 1;               // ein Update gleichzeitig je Fahrzeug

        [____________R<Offered, FirmwareOffer>]          // Größe, ein [D(32)] Binary[] sha256, ein [D(64)] Binary[] signature
        struct Start { }

        [L____________<Downloading, Accept>]             // Accept { uint from_offset; }
        [L____________<End, Decline>]
        struct Offered { }

        [Deadline(6 * 3600)]                             // höchstens sechs Stunden
        [____________r<FirmwareChunk>]
        [l____________<Progress>]
        [L____________<End, (Installed, Rejected)>]
        struct Downloading { }
    }

    interface FromFleet : Resumable<Fleet, FirmwareChunk> { int resumable_megabytes => 128; }
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Oberer Streifen: Das Backend liest ein Image von 100 MB in Blöcken vom Datenträger in einen kleinen Socketpuffer. Ein Zug von Packs FirmwareChunk geht über die Leitung. Jedes Pack hat einen Offset und bis zu 64 KiB Daten. Auf dem Fahrzeug kommen die Daten jedes Chunks als Fenster des Empfangspuffers. Sie gehen direkt in den Flash, ohne Array von 64 KiB. Jeder Host hat eine flache Speicheranzeige: ein Puffer je Richtung, für Daten jeder Größe. Mittlerer Streifen: der Zustandsautomat Update mit den Zuständen Start, Offered, Downloading und End. FirmwareOffer (ein sha256 von 32 Byte und eine Signatur von 64 Byte) kommt vom Backend. Accept mit from_offset oder Decline kommt vom Fahrzeug. FirmwareChunk und Progress sind Schleifen auf Downloading. Installed oder Rejected geht zu End. Downloading hat eine Sanduhr mit einer Deadline von sechs Stunden und ein Badge: MaxActiveInstances 1, ein Update gleichzeitig. Unterer Streifen: ein Fortschrittsbalken mit einer Zelle je Chunk. An einem Blitz geht der Socket verloren, und das Backend parkt die Sitzung. Nach dem Neuverbinden, der Anmeldung und dem Zurückholen nennt das Fahrzeug seine Position. Die zwei Zellen nach dieser Position haben einen Umriss: Das Journal sendet sie erneut, jede einmal und in der richtigen Reihenfolge. Der Chunk, den der Verlust unterbrochen hat, setzt ab dem Byte fort, an dem er stoppte. An einem Ein-/Aus-Symbol startet das Fahrzeug neu, und seine Sitzung ist weg. Eine orange Markierung, Accept mit from_offset, zeigt eine neue Sitzung, die ab dem Offset fortsetzt, den das Fahrzeug gehalten hat.](docs/img/readme-recipe-big-transfers.de-DE.svg)


**Zur Laufzeit.**

- Der Speicherverbrauch wächst nicht. Eine Durchleitung vom Typ `File` oder `Stream` bewegt Bytes in Blöcken zwischen Ihrer Quelle
  oder Senke und dem einen Socketpuffer ihrer Richtung. Beim OTA ist `FirmwareChunk` auf dem Fahrzeug abstrakt, daher kommen die Daten
  jedes Chunks als Fenster des Empfangspuffers. Ihr Code schreibt diese Fenster direkt in den Flash, ohne Array von 64 KiB.
- Kurze Aussetzer: Das Backend parkt die Sitzung, mit `Update` in `Downloading`. Das Fahrzeug kommt zurück, und Ihre Anmeldung holt
  die Sitzung zurück. Dann nennt das Fahrzeug die Position, bis zu der seine Daten vollständig sind. Das Backend sendet sein Journal
  ab dieser Position erneut: jeden Chunk einmal, in der richtigen Reihenfolge. Ein Chunk, den der Verlust in der Mitte unterbrochen hat, setzt ab
  dem Byte fort, an dem der Socket stoppte.
- Neustarts und lange Ausfälle: Das Journal besteht nur so lange wie die geparkte Sitzung (hier einen Tag). Nach einem Neustart hat
  das Fahrzeug seine Seite des Journals nicht mehr. Für diesen Fall hält das Fahrzeug seinen Offset im persistenten Speicher und
  antwortet in einer neuen Sitzung mit `Accept { from_offset }`. Das Backend geht in seiner Image-Datei an diese Position. Ohne
  `FromFleet` ergibt dieser Offset allein eine Variante ohne Journal.
- `sha256` und `signature` sind Arrays vom Typ `Binary` mit fester Größe und ohne Längenpräfix. Ihr Code prüft sie, bevor er mit
  `Installed` antwortet. `[Deadline]` beendet einen Download, der hängt. `MaxActiveInstances => 1` lehnt ein zweites Update ab.

**Warum es funktioniert.** Sie deklarieren die Wiederaufnahme und bauen sie nicht. Für Aussetzer brauchen Sie ein Chunk-Pack und
einen garantierten Abschnitt. Für Neustarts brauchen Sie ein Offset-Feld. Der Ablauf des Updates ist ein Zustandsautomat, den beide
Seiten ausführen: anbieten, annehmen oder ablehnen, mit Fortschritt herunterladen, installieren oder zurückweisen.

Ein Image von 1 GB verwendet dieselben Socketpuffer wie ein Status-Pack von 64 Byte. Die Beschreibung legt die einzigen
Zusatzkosten fest: auf dem Backend bis zu 128 MB nicht bestätigtes Journal je Fahrzeugverbindung. Dieses Journal ist zuerst im
Speicher, dann in Dateien von 4 MB auf dem Datenträger. Die Variante nur mit einem Offset hat diese Kosten nicht.

**Grenzen.** Eine Durchleitung vom Typ `Stream` oder `File` kann im Moment eines Verlusts unterwegs sein. Sie setzt nur dann ab dem
Byte fort, an dem sie stoppte, wenn ihr Pack garantiert ist und das Journal noch verfügbar ist. Ein Neustart verliert das Journal,
daher verwenden Strecken mit Aussetzern Chunk-Packs: Ihr Offset bleibt, nachdem das Journal verloren ist. Eine Quelle einer
Durchleitung läuft auf der Sendeschleife und muss `Read` schnell beantworten. Die anwählende Seite stellt ihren eigenen Zustand wieder
her, wenn `resume` ausgelöst wird.

→ MANUAL: [Rohe Durchleitungen](MANUAL.de-DE.md#raw-conduits---stream-and-file) · [Die Größenobergrenze \[S(N)\]](MANUAL.de-DE.md#the-size-cap-of-a-conduit---sn) ·
[Ein Archiv jeder Größe zustellen](MANUAL.de-DE.md#worked-example---delivering-an-archive-of-any-size) ·
[Binary, File oder Stream](MANUAL.de-DE.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes) ·
[Garantierte Zustellung](MANUAL.de-DE.md#guaranteed-delivery) · [Packs unterwegs bei einem Verlust](MANUAL.de-DE.md#packs-in-flight-at-the-moment-of-loss) ·
[Abstrakte Packs](MANUAL.de-DE.md#abstract---your-code-holds-the-data) ·
[Eine empfangende Seite wiederherstellen](MANUAL.de-DE.md#restoring-the-state-of-a-receiving-side)

</details>

<a id="r11-a-log-broker-that-compresses-once-and-fans-out"></a>
### R11. Ein Log-Broker, der einmal komprimiert und per Fan-out verteilt

*Einsatz: Ereignis- und Audit-Logs · Telemetrieverlauf · Fahrtenlogs von Geräten.*

**Problem.** Erzeuger senden Ereignisse, und ein Broker schreibt sie auf den Datenträger und gibt sie an viele Verbraucher. Eines von
zwei Problemen tritt auf:

- Der Broker dekomprimiert jeden Batch und komprimiert ihn für jeden Verbraucher erneut.
- Die Komprimierung geschieht außerhalb des Protokolls, und die typisierten Nachrichten gehen verloren.

Der Broker hängt außerdem von jedem Ereignisschema ab.

**Von Hand gebaut.**

- Batch-Umschläge mit einem Komprimierungsflag,
- ein Broker, der Datensätze dekodiert, um sie anzuhängen, und sie für jeden Verbraucher erneut kodiert,
- eine Schema-Registry, die der Broker liest.

**AdHoc.** Setzen Sie einen Trim in eine Transformationskette: `Zstd` links vom Schnittpunkt, `ChaCha20` rechts davon. Das ist das
ausgearbeitete Beispiel aus MANUAL:

```csharp
interface FromProducer : IfSendingFrom<Producer, ProducerToBroker> { }
interface FromBroker   : IfSendingFrom<Broker,   BrokerToConsumer> { }

// komprimiert gespeichert: der Broker entschlüsselt die Strecke, hält den Zstd-Blob und sieht nie ein Event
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
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Ein Erzeuger hält ein typisiertes Event. Er komprimiert das Event einmal mit Zstd und verschlüsselt es mit ChaCha20 für seine Strecke. Der Broker führt nur die inverse Chiffre mit dem Schlüssel dieser Strecke aus. Er hängt den komprimierten Blob an ein reines Anhänge-Log aus Ziegeln mit dem Buchstaben z an. Die Beschriftung des Logs sagt: Zstd-Blobs, nie ein Event. Der Broker hat kein Schema, keinen Kompressor und keinen Event-Code. Auf dem Weg hinaus verschlüsselt der Broker dieselben Bytes mit dem Streckenschlüssel jedes Verbrauchers. Vier Verbraucher entschlüsseln und dekomprimieren die Bytes und erhalten ein typisiertes Event. Eine Tabelle darunter zeigt: 1-mal komprimieren beim Erzeuger, 0-mal erneut komprimieren im Broker, N-mal dekomprimieren bei den Verbrauchern. Ein Lineal zeigt die Kette: Blatt, Zstd, die Schnittmarke, ChaCha20, Leitung. Der Broker führt nur den Teil rechts vom Schnittpunkt aus. Der Teil links vom Schnittpunkt ist die gespeicherte Form, ein Zstd-Blob.](docs/img/readme-recipe-log-broker.de-DE.svg)


**Zur Laufzeit.**

- Producer → Broker: Der Erzeuger serialisiert und komprimiert das `Event` einmal und verschlüsselt es dann für diese Verbindung. Der
  Broker führt nur `ChaCha20⁻¹` aus und hängt die komprimierten Bytes an sein Log an: `store(bytes)`.
- Broker → Consumer: Der Broker gibt dieselben Bytes zurück, `replay(bytes)`, verschlüsselt mit dem Verbindungsschlüssel dieses
  Verbrauchers. Der Verbraucher entschlüsselt und dekomprimiert die Bytes und erhält ein typisiertes `Event`.
- Auf dem Broker gehen bei `Event` Bytes hinein und Bytes hinaus. Der Broker baut nie ein `Event` und kodiert nie eines erneut. Aus
  diesem Grund gibt der Generator dem Broker keinen Code für den Typ `Event`.
- Alle anderen Abschnitte führen die vollständige Kette aus, mit einem typisierten `Event` an beiden Enden.

**Warum es funktioniert.** N Verbraucher kosten eine Komprimierung, nicht N. Der Datenträger bleibt klein, und der Broker hat keinen
Kompressor und kein Schema. Wenn Ereignisse neue Felder erhalten, ändern Sie den Broker nicht und erstellen ihn nicht neu. Jede
Strecke hat ihren eigenen Sitzungsschlüssel für die Verschlüsselung, und das Log bleibt kompakt. Aufbewahrung und Wiedergabe verwenden
die Bytes auf dem Datenträger, wie sie sind. Sie können die Live-Verbraucher als Actor mit `[Grouped]` und einer Lease über `[Idle]`
halten ([R9](#r9-fan-out-subscriptions-with-leases)).

**Grenzen.**

- Beide Strecken brauchen einen verschlüsselten Transport: `ChaCha20` auf Pack-Ebene verwendet die Sitzungsschlüssel jeder
  Verbindung. Der Broker hält diese Schlüssel und sieht den komprimierten Klartext.
- Wenn der Broker den Klartext nicht sehen darf, verwenden Sie eine eigene Chiffre-Stufe mit einem Schlüssel, den nur Erzeuger und
  Verbraucher teilen. Schneiden Sie dann am Leitungsende: Das ist der Datenspeicher ohne Schlüssel aus
  [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read).
- Die Kette links vom Schnittpunkt (`Zstd` und sein Level) ist das persistente Format des Logs. Benennen Sie sie einmal in einem Flow.
  Um sie zu ändern, deklarieren Sie einen neuen Flow neben dem alten und bearbeiten Sie den alten Flow nicht.

→ MANUAL: [Ein schemablinder Log-Broker](MANUAL.de-DE.md#worked-example---a-schema-blind-log-broker) ·
[Die Tiefe entscheidet, was der Datenspeicher ausführen muss](MANUAL.de-DE.md#the-depth-decides-what-the-store-must-run) ·
[Die drei Trims](MANUAL.de-DE.md#the-three-trims-and-who-holds-what) · [Schlüssel einer Chiffre](MANUAL.de-DE.md#keys-of-a-cipher) ·
[Fallen bei Trims](MANUAL.de-DE.md#trim-pitfalls)

</details>

<a id="r12-least-knowledge-hosts-every-role-sees-only-its-own-messages"></a>
### R12. Hosts mit minimalem Wissen: Jede Rolle sieht nur ihre eigenen Nachrichten

*Einsatz: Client-Ebenen für Test und Bezahlung · Mitarbeiterkonsolen · Partner- und Analysedienste · Geräteklassen mit
unterschiedlichen Rechten.*

**Problem.** Jeder Dienst und jeder Client bindet dieselbe Nachrichtenbibliothek ein. Dadurch hat ein Gast-Client den Code, um
Mitarbeiternachrichten zu bauen, und ein Analysedienst hat die Typen der Anmeldedaten. Die Handler prüfen von Hand, „wer was senden
darf und wann“.

**Von Hand gebaut.**

- eine gemeinsame Nachrichtenbibliothek auf allen Hosts,
- Autorisierungs-Middleware, die die Nachrichtentypen für jede Rolle prüft,
- Reihenfolgeprüfungen in Handlern („nicht vor der Anmeldung“),
- DTO-Teilmengen für jede Client-Ebene,
- Sondergrenzen gegen Peers, die zu viel öffnen oder zu viel senden.

**AdHoc.** Eine Verbindung listet die Packs auf, die jede Seite in jedem Zustand senden kann, und Tags und Filtervorlagen wählen die
Packs nach Rolle aus:

```csharp
public class Catalog
{
    public class Item  { int sku; string title; }
    public class Price { int sku; long cents; }

    /// 🔒 nur für Mitarbeiter
    public class Margin { int sku; int percent; }
}

[SkipDoc(@"🔒")]
interface NoStaff<SCOPE> { }                    // eine Richtlinie, einmal geschrieben, überall angewendet

interface GuestLink : Connects<Shop, Guest>
{
    [l____________<NoStaff<@Catalog>>]          // Item und Price: Margin ist nicht im Code von Guest
    [____________r<Guest.Browse>]
    struct Start { }
}

interface StaffLink : Connects<Staff, Shop>
{
    [L____________<Authorizing, Staff.Login>]   // vor der Anmeldung: Login, nichts anderes
    struct Start { }

    [____________R<Working, Welcome>]
    [____________R<Close, Denied>]
    struct Authorizing { }

    [l____________<Staff.SetPrice>]
    [____________r<@Catalog>]                   // Mitarbeiter sehen den ganzen Katalog, einschließlich Margin
    struct Working { }
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Eine Matrix. Die Zeilen sind die Hosts: Guest in TypeScript, Staff in C# und Shop in Java. Die Spalten sind die Packs: Item, Price, Margin mit einem Vorhängeschloss-Tag, Browse, Login, Welcome und Denied, SetPrice. Eine gefüllte Zelle bedeutet, dass das Pack in diesem Host generiert wird. Eine leere Zelle bedeutet, dass das Pack nicht im Code dieses Hosts ist. Guest hat nur Item, Price und Browse. Staff hat alle Packs außer Browse. Shop hat alle. Ein Trichter mit der Beschriftung SkipDoc Vorhängeschloss hält Margin von der Gast-Strecke fern und streicht die Zelle Guest Margin durch. Links sind die Zustände der Mitarbeiter-Strecke. Start nimmt nur Login von Staff an. In Authorizing antwortet Shop mit Welcome oder Denied. Denied geht zu Close, und Welcome geht zu Working. In Working sendet Staff SetPrice, und Shop sendet den Katalog. Ein durchgestrichenes SetPrice in Start wird abgelehnt, bevor es hinausgeht, und als DISCARDED_BYSTATE gemeldet. Rechts sind vier Leitplanken. Ein Pack, das der Zustand nicht erlaubt, wird abgelehnt und gemeldet. Eine unbekannte Pack-ID schließt die Verbindung wie eine verlorene Strecke. Eine Instanz mehr als MaxActiveInstances bricht die Verbindung ab. Eine Durchleitung über ihrer Obergrenze S(N) löst eine Ausnahme aus.](docs/img/readme-recipe-least-knowledge.de-DE.svg)


| Host | Sein generierter Code enthält | Nicht in seinem Code |
|:--|:--|:--|
| `Guest` (TypeScript) | `Item`, `Price`, `Browse` | `Margin`, `Login`, `SetPrice`, `Welcome`, `Denied` |
| `Staff` (C#) | `Login`, `Welcome`, `Denied`, `SetPrice`, `Item`, `Price`, `Margin` | `Browse` |
| `Shop` (Java) | alle acht Packs | - |

**Zur Laufzeit.**

- Der Code eines Hosts enthält nur die Teile, die der Host nutzt. Das sind seine Verbindungen, die Packs, die er sendet oder
  empfängt, und die Typen, aus denen diese Packs bestehen. Ein Pack, das eine Rolle nicht senden oder parsen darf, ist nicht im Code
  des Hosts für diese Rolle.
- Bevor ein Pack hinausgeht, prüft der aktuelle Zustand seine ID. Ein `SetPrice` vor der Anmeldung wird abgelehnt und gemeldet
  (`DISCARDED_BYSTATE`). Eine unerwartete ID, die ankommt, geht an den Fehlerhandler des Empfängers.
- Wenn der Empfänger eine Pack-ID gar nicht dispatchen kann, schließt er die Verbindung wie eine verlorene Strecke, und eine
  fortsetzbare Sitzung wird geparkt. Auf einer seriellen Leitung verwirft der Empfänger nur diesen Frame. Wenn ein Peer eine
  Actor-Instanz mehr als `MaxActiveInstances` öffnet, wird seine Verbindung abgebrochen. Eine Durchleitung über ihrer `[S(N)]`
  schlägt mit einer Ausnahme fehl.
- Ein Host, der eine Nutzlast hinter einem Trim nur aufbewahrt, erhält keinen Code für den Typ der Nutzlast
  ([R1](#r1-object-storage-that-keeps-bytes-it-cannot-read)).

**Warum es funktioniert.** Die Struktur des generierten Codes gibt jedem Host die geringsten Rechte. Ein Pack, das ein Host nicht
senden oder parsen darf, ist nicht in seinem generierten Code. Die generierten Zustandsautomaten beider Seiten setzen die Reihenfolge
des Protokolls durch, nicht Ihr Handler-Code. Tags machen eine große Beschreibung leicht verwaltbar: Ein neues Pack in `Catalog` mit
dem Tag 🔒 bleibt von selbst von der Gast-Strecke fern.

**Grenzen.**

- Das ist keine Authentifizierung. Um zu wissen, wer der Peer ist, brauchen Sie weiterhin Ihre Anmeldung und das Pinnen des
  Serverschlüssels im Transport.
- Ein Pack, das zwei Ebenen teilen, ist im Code beider Ebenen. Wenn die Ebenen unterschiedliche Packs haben müssen, teilen Sie das
  Pack auf.
- Filtermuster sind reguläre Ausdrücke, die Groß- und Kleinschreibung unterscheiden und nicht verankert sind. Ein Emoji-Tag muss
  Codepunkt für Codepunkt übereinstimmen.
- Personen mit unterschiedlichen Rechten auf einem Host sind Rollen, keine Hosts: siehe
  [R23](#r23-roles-and-rights-who-may-use-what-on-one-host).

→ MANUAL: [Eine Verbindung deklarieren](MANUAL.de-DE.md#declaring-a-connection) · [Pack Sets](MANUAL.de-DE.md#pack-sets) ·
[Nach Name und Dokumentation filtern](MANUAL.de-DE.md#filtering-a-set-by-name-and-by-documentation) ·
[Filtervorlagen](MANUAL.de-DE.md#filter-templates-f) ·
[Was der Generator für Actors und Zustände generiert](MANUAL.de-DE.md#what-the-generator-produces-for-actors-and-states) ·
[Wann ein Host aktualisiert werden muss](MANUAL.de-DE.md#what-makes-a-host-one-to-update) · [Verlust oder Absicht](MANUAL.de-DE.md#loss-versus-intent)

</details>

<a id="r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes"></a>
### R13. Jedes Byte kostet Sendezeit: Telemetrie in einer Handvoll Bytes

*Einsatz: Tracker und Fahrzeuge auf Mobilfunk- oder Satellitenstrecken · Funk mit geringer Leistung · mobile Apps mit getakteter
Datenverbindung · jeder Stream von Messwerten, der nie aufhört.*

**Problem.** Tausende Geräte senden jede Sekunde einen Messwert, und jedes Byte kostet Sendezeit, Akku und Geld. Ein Textformat
wiederholt die Feldnamen und schreibt Zahlen als Ziffern. Von Hand gepackte Layouts passen zwischen Firmware und Backend nicht mehr
zusammen, und niemand erinnert sich an den Offset oder die Skalierung eines Rohwerts.

**Von Hand gebaut.**

- Bit-Packing für jede Nachricht und jede Sprache,
- Konventionen wie „Wert × 10 in einem short“ in einem Wiki,
- Sondertricks für Zeitstempel.

**AdHoc.** Deklarieren Sie, was Sie über jeden Wert wissen: seinen Bereich, wo sich seine Werte häufen und wie aktuell er ist. Der
Generator wählt dann die Form auf der Leitung. Ihr Code verwendet weiterhin den physischen Wert (die exTernal-Schicht), und die Codes
bleiben im generierten Code und auf der Leitung.

```csharp
class SecondsADay : TimeSpanDef                       // ein jüngster Zeitpunkt: 3 Byte, Schritte von 6 ms
{
    public TimeSpan interval  => TimeSpan.FromDays(1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
enum Gear { P, R, N, D }                              // 4 Werte: ein 2-Bit-Code
class UnitAttribute : Attribute { public UnitAttribute(string symbol) { } }   // Ihre eigenen Metadaten

class Sample
{
    SecondsADay                          taken;       // 3 Byte statt 6 für ein DateTime
    [Unit("degC"), MinMax(-40, 125)] short coolant;   // 166 Werte: 1 Byte, gesendet als Wert + 40
    [MinMax(0, 100)]                 byte  fuel_pct;  // 101 Werte: ein 7-Bit-Feld
    Gear                                   gear;      // 2 Bit
    bool                                   ignition;  // 1 Bit
    [X(1_000)]                       int   accel;     // ZigZag um 0: innerhalb von ±127 ein Längenbit + 1 Byte
    [V(30_000, 0)]                   int   lease;     // meist nahe 30 000: gesendet als 30 000 - Wert
    ushort?                                dtc;       // fehlt: ein Nullbit, sonst nichts
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Sie deklarieren, was Sie wissen, und der Generator wählt die Bits. Die acht Felder eines Telemetrie-Samples stehen in drei Spalten: die Deklaration, was sie über die Werte sagt, und die Kosten auf der Leitung. Ein TimeSpanDef-Fenster von etwa den letzten 28 Stunden kostet 3 Byte. Eine Temperatur mit MinMax(-40, 125) kostet 1 Byte und geht als Wert + 40. Ein Prozentwert mit MinMax(0, 100) kostet 7 Bit. Ein Enum mit vier Werten kostet 2 Bit. Ein bool kostet 1 Bit. Diese Bitfelder werden zusammengepackt und auf ganze Bytes aufgerundet. Ein Varint mit X(1_000) hat Werte, die meist klein sind, positiv oder negativ. Innerhalb von ±127 kostet er ein Längenbit und ein Byte. Ein Varint mit V(30_000, 0) hat Werte, die meist nahe seinem Maximum liegen. Nahe 30 000 kostet er ein Längenbit und ein Byte, und weit von 30 000 entfernt kostet er zwei Byte. Die Längenbits gehen in die Bytes der Bitfelder. Ein fehlendes Nullable-ushort kostet ein Nullbit. Ein Band darunter zeigt drei Schichten. Das sind die exTernal-Werte, die Ihr Code sieht, die inTernal-Codes im generierten Objekt und die ioT-Bits und -Bytes auf der Leitung. Ein Hinweis sagt, dass das eigene Attribut Unit und der Bereich in allen Sprachen zu Konstanten werden und nie auf die Leitung gehen. Ein anderer Hinweis sagt, dass das ausgearbeitete Pack Reading aus MANUAL nach seiner Pack-ID 14 Byte hat.](docs/img/readme-airtime-bits.de-DE.svg)


**Zur Laufzeit.**

- **Bereiche.** `[MinMax]` speichert `value - min`, daher bestimmt nur die Spanne die Breite. Eine Spanne unter 128 ist ein Bitfeld,
  das Bytes mit den anderen Bitfeldern des Packs teilt. Eine Spanne bis 255 belegt ein Byte. Eine größere Spanne belegt genau die
  Bytes, die sie braucht, daher sind auch 3, 5, 6 oder 7 Byte möglich.
- **Verteilungen.** `[A]`, `[V]` und `[X]` sagen, wo sich die Werte häufen: nahe einem Minimum, einem Maximum oder einer Mitte. Der
  Generator zieht diesen Punkt ab, daher geht eine kleine Zahl auf die Leitung. Ein AdHoc-Varint trägt kein Vorzeichen: Eine kleine
  negative Änderung kostet nie 10 Byte.
- **Zeit und kleine Packs.** `DateTime` hat 6 Byte. `TimeSpanDef` zahlt nur für ein Fenster jüngster Zeitpunkte und `DateTimeDef` nur
  für einen deklarierten Bereich. Ein Pack mit Feldern, die in 64 Bit passen, ist ein Value Pack: eine Ganzzahl, kein Objekt
  (TypeScript: bis zu 53 Bit).
- **Keine Namen, keine Tags.** Ein Pack ist seine ID und seine Felder nach Position. Das ausgearbeitete Pack `Reading` aus MANUAL hat
  nach seiner Pack-ID 14 Byte. Es hat eine Sensor-ID, eine Temperatur mit Bereich, ein Alarmbit, einen Druck-Varint, eine optionale
  Sequenz, ein Label und zwei Messwerte.
- **Einheiten als Konstanten.** `[Unit("degC")]` wird in allen Sprachen zu einer Konstante des Felds und geht nie auf die Leitung.
  Mit dieser Konstante und den generierten `MIN` / `MAX` setzt ein TypeScript-Dashboard die Größe seiner Anzeige ohne kopierte Zahl.

**Warum es funktioniert.** Der Generator generiert ein Bit-Layout für alle Hosts und Sprachen, daher stimmen Firmware und Dashboard
bei Offsets und Skalierungen immer überein. Sie schreiben Ihr Wissen über die Domäne einmal, und es wird zur Kodierung. AdHocAgent
prüft diese Deklarationen und lehnt ab:

- einen Bereich mit nur einem Wert,
- zwei Bereichsattribute an einem Feld,
- einen Varint mit einer Spanne, die in ein Byte passt.

**Grenzen.** Ein deklarierter Bereich ist eine harte Grenze: Sie können keinen Wert außerhalb davon senden. Die Reihenfolge der
Felder ist Teil des Wire-Formats. `TimeSpanDef` ist nur für jüngste Zeitpunkte. Wenn das `[MinMax]` eines `double` in einen `float`
passt, wird das Feld zu einem `float`.

→ MANUAL: [Wie Werte zu Bytes werden](MANUAL.de-DE.md#how-values-become-bytes) ·
[Mit MinMax schmaler machen](MANUAL.de-DE.md#narrowing-a-primitive-field-with-minmax) ·
[Die Varint-Attribute](MANUAL.de-DE.md#the-varint-attributes-a-v-and-x) ·
[TimeSpanDef](MANUAL.de-DE.md#timespandef-a-recent-moment) · [Value Packs](MANUAL.de-DE.md#value-packs) ·
[Das Layout eines Packs auf der Leitung](MANUAL.de-DE.md#the-layout-of-a-pack-on-the-wire) ·
[Bereichskonstanten](MANUAL.de-DE.md#range-constants-in-the-generated-code) · [Eigene Attribute](MANUAL.de-DE.md#custom-attributes)

</details>

<a id="r14-protocol-enforced-workflows-no-command-out-of-order"></a>
### R14. Workflows, die das Protokoll erzwingt: kein Befehl außer der Reihe

*Einsatz: ein Roboterarm, ein FTS oder ein Kran, der sich nur im scharf geschalteten Zustand bewegt · Bedienkonsolen für
Gerätesteuerung, Zahlungs-Backoffices und Bereitstellungen · jeder Ort, an dem ein gefährlicher Befehl einer Reihenfolge folgen muss.*

**Problem.** Bewegung ist erst nach einem ausdrücklichen Schritt zum Scharfschalten erlaubt. Der Roboter muss einen Jog-Befehl
ablehnen, der ankommt, während er nicht scharf geschaltet ist. Er muss anhalten, wenn die Konsole nichts sendet (ein Totmannschalter).
Eine zweite Bewegungssitzung darf sich auf der Strecke nie öffnen.

**Von Hand gebaut.**

- ein Zustandsautomat auf jeder Seite, den Code-Reviews gleich halten,
- Prüfungen in jedem Handler,
- Heartbeat-Timer,
- Sperrtabellen.

**AdHoc.** Die Konversation ist ein Zustandsautomat in der Beschreibung. Attribute an den Zuständen legen das Zeitverhalten fest:

```csharp
interface Control : Connects<Console, Robot>
{
    interface Motion : Actor
    {
        int Actor.MaxActiveInstances => 1;                  // eine Bewegungssitzung je Strecke

        [L____________<Arming, Console.Arm>]                 // nur ein Arm verlässt Safe
        struct Safe { }

        [Deadline(3)]                                        // der Roboter antwortet innerhalb von 3 s
        [____________R<Armed, Robot.ArmedAck>]
        [____________R<End, Robot.Refused>]
        struct Arming { }

        [Idle(1)]                                            // Totmann-Lease: der Robot hält sie
        [l____________<(Console.Jog, Console.Heartbeat)>]
        [____________r<Robot.Pose>]
        [L____________<End, Console.Disarm>]
        struct Armed { }
    }

    (L____________, Robot.Status) status(Console.StatusQuery q);   // ein einmaliges Lesen neben dem Workflow
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Der Zustandsautomat Motion von Control zwischen Console und Robot. Console führt Safe, das bei Console.Arm zu Arming wechselt. Robot führt Arming, das Deadline(3) begrenzt. Arming wechselt bei Robot.ArmedAck zu Armed oder endet bei Robot.Refused. Console führt Armed. Armed bleibt bei Jog und Heartbeat von Console und bei Pose von Robot, und es endet bei Console.Disarm. Robot hält die Lease Idle(1) von Armed. Unten links: die generierten Sender von Console, mit einer Sendemethode für jedes Pack, das der Zustand erlaubt. Safe hat Arm, Arming hat keine, und Armed hat Jog, Heartbeat und Disarm. Eine gestrichelte Karte zeigt, dass Safe keine Methode für Jog hat. Unten in der Mitte: Wenn ein Jog in Safe gesendet wird, wird es abgelehnt, bevor es hinausgeht, als DISCARDED_BYSTATE. Ein zweiter Motion, den der Peer öffnet, bricht die Verbindung ab. Ein zweites lokales Acquire gibt null zurück. Die Epoch verwirft ein verspätetes Pack aus einem früheren Zustand. Unten rechts: die Zeitachse von Robot in Armed. Ticks von Jog und Heartbeat kommen, dann eine Sekunde Stille. Dann wird OnDeadline ausgelöst, und Ihr Code führt einen sicheren Halt aus, während die Verbindung offen bleibt. Nur empfangene Packs zählen.](docs/img/readme-guarded-workflow.de-DE.svg)


**Zur Laufzeit.**

- **Beide Hosts führen denselben Automaten aus.** Jeder Zustand hat einen generierten Sender mit einer Sendemethode nur für die Packs,
  die dieser Host in diesem Zustand senden kann. Auf der Konsole hat der Sender von `Safe` eine Sendemethode für `Arm` und keine für `Jog`.
- **Jeder Zustand schützt seine Packs.** Wenn Ihr Code trotzdem ein `Jog` sendet, lehnt der generierte Code es ab, bevor es hinausgeht
  (`DISCARDED_BYSTATE`). Eine unerwartete ID, die ankommt, geht an den Fehlerhandler des Empfängers. Nur die Seite, die einen Zustand
  führt, kann ihn in den nächsten Zustand bringen. Eine 4-Bit-Epoch verwirft ein verspätetes Pack.
- **Timer für jede Instanz.** `[Deadline(3)]` begrenzt die Zeit, die eine Instanz in `Arming` bleibt. Der Roboter hält die Lease
  `[Idle(1)]`, weil der Roboter `Armed` nicht führt. Wenn eine Sekunde lang kein `Jog` und kein `Heartbeat` kommt, wird `OnDeadline`
  ausgelöst, und Ihr Code hält dort die Achsen an, während die Verbindung offen bleibt.
- **Eine Zahl begrenzt jede Strecke auf eine Sitzung.** Mit `MaxActiveInstances => 1` gibt ein zweites lokales `Acquire` `null` zurück.
  Wenn ein Peer eine Instanz mehr öffnet, behandelt der Host den Peer als feindlich und bricht die Verbindung ab. Die Grenze gilt je
  Verbindung. Für eine Regel über viele Konsolen hinweg schreiben Sie Ihren Code in den Einfügepunkt `Check limit`.

**Warum es funktioniert.** Der Workflow ist ein geprüftes Artefakt in der Beschreibung, und beide Seiten erzwingen ihn. Beide Replikate
wechseln den Zustand beim selben Pack, ohne Synchronisierungsnachricht. Ein Timer kostet ein Feld je Instanz (zwei mit `[Idle]`) und
kein Timer-Objekt. Eine Änderung des Ablaufs ist eine Änderung des Protokolls, und der Auswirkungsbericht `.cs~` nennt genau die Hosts,
die die Änderung betrifft.

**Grenzen.**

- Timer zählen in Sekunden. Die Seite, die den Zustand nicht führt, hält die Lease `[Idle]`. Entscheiden Sie also, welche Seite führt.
- Actors auf einer Verbindung sind unabhängig. Für eine Regel wie „nur nach der Anmeldung“ bilden Sie eine Kette im Actor der
  Verbindung selbst. Sie können Ihre Regel auch in den Einfügepunkt `Check limit` schreiben.
- Eine Protokollschicht ergänzt eine zertifizierte Hardware-Sicherheitskette, aber sie ersetzt sie nicht.

→ MANUAL: [Zustände](MANUAL.de-DE.md#states-the-phases-of-a-conversation) ·
[Die Seite, die einen Zustand führt](MANUAL.de-DE.md#the-side-that-leads-a-state) ·
[Was der Generator für Actors und Zustände generiert](MANUAL.de-DE.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline und Idle](MANUAL.de-DE.md#per-instance-timers-deadline-and-idle) ·
[Eine Instanz öffnen und ihre Grenze](MANUAL.de-DE.md#opening-an-actor-instance-and-its-limit) ·
[Ihr Code lebt im Actor](MANUAL.de-DE.md#your-code-lives-in-the-actor) ·
[Ein echter Zustandsautomat](MANUAL.de-DE.md#a-real-state-machine-adhocs-communication-connection)

</details>

<a id="r15-ingest-straight-into-your-own-data-structures"></a>
### R15. Direkt in Ihre eigenen Datenstrukturen einlesen

*Einsatz: Speicher-Engines, Datenspeicher für Metriken und Broker mit eigenen Zeilen, Spalten und Logs · Prüfstände, die Ringpuffer
füllen · Gateways mit wenig RAM, die Kameraclips und Crash-Dumps für Hunderte von Verbindungen übertragen.*

**Problem.** Die Netzwerkschicht parst jede Nachricht in ein Objekt, und dann kopiert Ihr Code das Objekt in die Strukturen, die er
wirklich nutzt. Dadurch wird jede Nachricht zweimal kopiert, und Sie müssen zwei Modelle gleich halten. Große Nutzlasten werden
vollständig im Speicher aufgebaut, und eine kleine Box hat nicht genug RAM.

**Von Hand gebaut.**

- Nachrichtenklassen und Mapper,
- Verfahren für das Aufteilen in Chunks („Teil 17 von 312“),
- eine „maximale Nachrichtengröße“, die Sie für jede Bereitstellung einstellen.

**AdHoc.** Kennzeichnen Sie den Host als abstrakt: Setzen Sie `-` hinter seinen Sprachmarker (`--` entfernt außerdem die Gleichheits-
und Hashmethoden). Dann wird jedes Pack zu einer Schnittstelle über Ihren eigenen Objekten:

```csharp
/// <see cref='InJAVA'/>--                       // abstrakt: Ihr Code hält die Daten
struct Engine : Host { }

class Block
{
    ulong                        sequence;
    [D(4096)] short[]            samples;        // genau 4096 Samples: keine Länge auf der Leitung
    [D(64), MinMax(0, 7)] byte[] channel_state;  // 8 Werte: 3 Bit je Element, bitgepackt
}

class Capture                                    // offen: die Länge ist beim Start nicht bekannt
{
    ulong                    sequence;
    [S(500_000_000)] Stream  raw;                // auf beiden Seiten begrenzt
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Zwei Reihen. Oben, abgeblendet: das zu vermeidende Muster. Ein Socketpuffer geht durch einen Parser in ein Nachrichtenobjekt auf dem Heap (Kopie 1). Dann geht er durch einen Mapper in Ihre Strukturen (Kopie 2). Neben diesem Pfad ist ein Speicherbalken mit der Größe der ganzen Nachricht. Darunter: ein abstrakter Host. Ein Block bewegt sich durch einen Empfangspuffer von 1 KB. Eine Füllung enthält sequence und Fenster 1 der Samples, und eine gestrichelte nächste Füllung bringt Fenster 2. Der generierte Parser ruft Ihre Setter auf, und so gehen die Daten direkt in Ihren Ringpuffer und Ihre Spalten. Ein durchgestrichenes generiertes Block-Objekt zeigt, dass dieses Objekt nie erstellt wird. Rechts: Capture.raw, ein Stream, dargestellt als Chunks mit Längenpräfix, die mit einer Länge null enden. Er fließt in Ihre Dateisenke. Seine Länge ist beim Start nicht bekannt, und beide Seiten prüfen seine Größenobergrenze. Unterer Streifen: Jede Verbindung hat einen Sendepuffer von 1 KB, einen Empfangspuffer von 1 KB und einen kleinen Parserzustand, für Packs jeder Größe. Eine volle Senke stoppt das Lesen vom Socket. Dadurch warten die Daten, die nicht gelesen werden, im Netzwerk. 64 Zustände von 3 Bit belegen 24 Byte, nicht 64.](docs/img/readme-ingest-direct.de-DE.svg)


**Zur Laufzeit.**

- **Feld für Feld in Ihre Objekte.** Der Parser ruft Ihre Setter auf, während er den Empfangspuffer dekodiert, und der Serialisierer
  ruft Ihre Getter auf, während er den Sendepuffer füllt. Es gibt kein generiertes Objekt und keine Kopie. Der generierte `_Allocator`
  hat eine Factory für jedes empfangene Pack. Diese Factory wählt Ihr Objekt.
- **Arrays kommen als Fenster** des Empfangspuffers. Ein-Byte-Elemente kommen als der Puffer selbst, `samples` in ganzen Elementen und
  die 3-Bit-Zustände in ganzen Achtergruppen. Ihr Code kopiert jedes Fenster direkt in Ihren Ringpuffer, Ihre Spalte oder Ihre Datei.
- **Offene Daten sind ein Stream.** `Capture.raw` beginnt, bevor seine Länge bekannt ist. Die Laufzeitbibliothek liest Ihre Quelle in
  den freien Teil des Sendepuffers und schreibt die ankommenden Daten in Ihre Senke.
- **Der Speicher besteht aus zwei Puffern je Verbindung** und einem kleinen Parserzustand, für Packs jeder Größe. Der Standardwert des
  Puffers in C# ist 1024 Byte, üblich sind 1 bis 8 KB. Eine volle Senke stoppt das Lesen vom Socket: Die Daten, die nicht
  gelesen werden, warten im Netzwerk, nicht im Speicher.

**Warum es funktioniert.** Sie haben ein Modell, und nichts wird zweimal umgewandelt. Dasselbe Pack kann auf der Engine abstrakt und auf
einem neuen Client konkret sein, mit denselben Bytes auf der Leitung. Um den Speicher zu bemessen, rechnen Sie „Verbindungen × zwei
Puffer“. Kein Puffer hat die Größe der größten Nachricht, und Sie schreiben keinen Code für das Aufteilen in Chunks. Ein Pack in einer
Datei oder einer Datenbankspalte hat ebenfalls dieselben Bytes wie auf der Leitung.

**Grenzen.** Handler und Stream-Quellen laufen in den Schleifen der Verbindung, also muss eine Quelle `Read` schnell beantworten.
Verlagern Sie aufwendige Arbeit in einen anderen Thread. Weisen Sie die Factory jedes abstrakten empfangenen Packs zu, bevor das erste
Pack dieses Typs ankommt, denn die Standard-Factory löst eine Ausnahme aus.

→ MANUAL: [Abstrakt: Ihr Code hält die Daten](MANUAL.de-DE.md#abstract---your-code-holds-the-data) ·
[+ oder - wählen](MANUAL.de-DE.md#choosing--or---generated-objects-or-your-own-structures) ·
[Ein Puffer je Richtung](MANUAL.de-DE.md#the-runtime-model-one-buffer-per-direction) ·
[Speicher auf dem Serialisierungspfad](MANUAL.de-DE.md#memory-on-the-serialization-path) ·
[Arrays](MANUAL.de-DE.md#arrays-constant-fixed-and-dynamic-length) ·
[Quellen, Senken und das Ende eines Streams](MANUAL.de-DE.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[Die Größenobergrenze einer Durchleitung](MANUAL.de-DE.md#the-size-cap-of-a-conduit---sn)

</details>

<a id="r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port"></a>
### R16. Ein internes Cluster-Protokoll und ein Server-Mesh auf demselben Port

*Einsatz: Broker, die auf Broker replizieren · Cluster-Knoten, die Gossip austauschen · Chat- und Spieleserver, die mehrere Knoten nutzen.*

**Problem.** Knoten eines Programms müssen miteinander kommunizieren. Das Peer-Protokoll wird zweimal geschrieben, für den Knoten, der
anwählt, und für den Knoten, der annimmt, und es läuft auf einem zweiten Port. Beide Enden eines Sockets öffnen Konversationen, und die
IDs dieser Konversationen kollidieren.

**Von Hand gebaut.**

- künstliche Rollen „Primär/Replikat“,
- ein zweiter Listener mit eigener Firewallregel und eigenem Zertifikat.

**AdHoc.** Verbinden Sie zwei Hosts eines Typs, und stellen Sie Clients und Peers hinter einen Port:

```csharp
/// <see cref='InJAVA'/>
struct Node : Host
{
    public class Append { long offset; [D(+4096)] string record; }
    public class Ack    { long offset; }
}

[ReceiveTimeout(30)]                                       // ein ausgefallener Peer wird in 30 s erkannt, eine Strecke im Leerlauf bleibt bestehen
interface InterNode : Connects<Node, Node>                // zwei verschiedene Node-Prozesse, kein Knoten mit sich selbst
{
    [l____________<Node.Append>]                           // der Knoten, der angewählt hat, repliziert
    [____________r<Node.Ack>]                              // der Knoten, der angenommen hat, bestätigt
    struct Replicating { }
}

interface ClientNode : Connects<Client, Node> { /* das Client-Protokoll */ }
interface NodePort   : Multiplex<(ClientNode, InterNode)> { }   // Byte von Client -> ClientNode, Byte von Node -> InterNode
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Drei Prozesse A, B und C in einem Dreieck. Jeder Prozess ist dasselbe generierte Modul des Hosts Node. InterNode-Sockets verbinden jedes Paar von Prozessen. An jedem Socket hat das anwählende Ende die Marke L, angewählt, und das annehmende Ende die Marke R, angenommen. A hat B angewählt, und C hat A und B angewählt. Dadurch ist A auf einem Socket Left und auf einem anderen Right. Auf dem Socket A-B fließt Append von A nach B, und Ack fließt zurück. Der ID-Raum der Actor-Instanzen ist in eine Hälfte für A und eine Hälfte für B geteilt. Das geschieht einmal, wenn sich der Socket verbindet, und fügt jedem Pack nichts hinzu. Auf der Außenseite von A liest sein einziger Port, NodePort, das erste Byte. Ein TypeScript-Client kommt mit dem Byte von Client und geht zu ClientNode. Ein anderer Node kommt mit dem Byte von Node und geht zu InterNode. Bei C wird ein RoomEvent von einem Client per Fan-out an die lokale Raumgruppe von C verteilt. Ihr Code leitet es über InterNode an A und B weiter, die eigene Raumgruppen haben.](docs/img/readme-cluster-mesh.de-DE.svg)


**Zur Laufzeit.**

- **Ein Modul für beide Enden.** Der Generator generiert den Code eines Hosts, und dieser Code sendet und empfängt alle Packs von
  `InterNode`. Der Knoten, der angewählt hat, ist die linke Seite, und der Knoten, der angenommen hat, ist die rechte Seite. Dadurch
  behalten Zustände, RPC-Rollen und Header-Richtungen ihre Bedeutung.
- **Keine ID-Kollisionen.** Konversationen, die beide Enden eines Sockets öffnen, kollidieren nie, und das fügt jedem Pack nichts hinzu.
- **Ein Port.** Ein Socket auf dem Port beginnt mit einem Byte, der Mux-ID des anwählenden Hosts. Das Byte von `Client` wählt `ClientNode`, und
  das Byte von `Node` wählt `InterNode`. Sie zahlen das einmal je Socket, nie je Pack.
- **Lebenszeichen und parallele Arbeit.** Die Strecke braucht keinen Heartbeat von Ihrem Code: Auf einer Strecke im Leerlauf sorgt das
  generierte `Pulse_` dafür, dass der Peer weiterhin etwas empfängt. Dadurch läuft das `[ReceiveTimeout]` an der Verbindung nur ab,
  wenn der Peer ausgefallen ist. Ein Schwarm-Actor (`MaxActiveInstances => N`) trägt auf jeder Peer-Strecke bis zu N Übertragungen
  gleichzeitig, jede mit eigenem `[Deadline]`.

**Warum es funktioniert.** Sie schreiben das Peer-Protokoll einmal, und der Generator generiert es einmal. Die Rollen ergeben sich aus
der Seite, die angewählt hat. Clients und Peers teilen sich einen Listener und ein Zertifikat, und jeder hat seine eigene typisierte
Verbindung. Ein Chat-Knoten verteilt ein Raumereignis per Fan-out an seine lokalen Mitglieder
([R18](#r18-chat-and-collaboration-rooms-presence-turn-taking)) und leitet das Ereignis dann über `InterNode` an die anderen Knoten
weiter.

**Grenzen.** Erstellen Sie keinen zweiten Hosttyp, der nur als Aufrufer handelt: Zwei generierte Module für ein Programm verwenden
dieselben Klassennamen. Gruppen liegen in einem Prozess, also muss Ihr Code zwischen Knoten weiterleiten. Wenn Knoten einander nur über
ein Relay erreichen, verwenden Sie eine virtuelle Verbindung derselben Form: `VirtuallyConnects<Node, Node, Relay>`.

→ MANUAL: [Zwei Hosts eines Typs verbinden](MANUAL.de-DE.md#connecting-two-hosts-of-one-type) ·
[Das erste Byte eines gemultiplexten Sockets](MANUAL.de-DE.md#the-first-byte-of-a-multiplexed-socket) ·
[Timeouts der Verbindung](MANUAL.de-DE.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[Nebenläufigkeitsmodi](MANUAL.de-DE.md#concurrency-modes) · [Gruppierte Actors](MANUAL.de-DE.md#actors-of-many-connections-grouped)

</details>

<a id="r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing"></a>
### R17. Eine mittlere Schicht, die nach Metadaten routet und die Nutzlast nicht liest: Audit und Tracing

*Einsatz: Audit-Trails und Datenspeicher für Beweise · Tracing · Routing und Archivierung je Mandant · jede Schicht, die eine Nachricht
nach ihren Metadaten ablegt und sie genau so aufbewahren muss, wie sie gesendet wurde.*

**Problem.** Jede Nachricht muss mit ihrer Trace-ID und ihrem Mandanten in das Audit-Log. Der Audit-Dienst parst jede Nachricht, um
den Mandanten zu finden, und serialisiert sie für die Speicherung erneut. Dadurch sind die gespeicherten Bytes nicht dieselben wie die
gesendeten Bytes.

**Von Hand gebaut.**

- ein Textumschlag, den der Auditor für jede Nachricht parst,
- ein Trace-Kontext, der in jeden Nachrichtentyp kopiert wird,
- ein Auditor, den Sie nach jeder Schemaänderung neu erstellen.

**AdHoc.** Drei Funktionen arbeiten zusammen:

- ein Pack-Header für die Metadaten,
- ein Trim, mit dem der Auditor die Nutzlast als rohe Bytes behält,
- ein kompaktes `DateTimeDef`.

Jeder Teil ist ein Muster aus MANUAL, und dieses Rezept verbindet sie.

```csharp
class Seconds50Years : DateTimeDef                         // jede Sekunde von 2000 bis 2050 in 4 Byte
{
    public DateTime min       => new(2000, 1, 1);
    public DateTime max       => new(2050, 1, 1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
interface FromService : IfSendingFrom<Service, ServiceToAuditor> { }
interface FromAuditor : IfSendingFrom<Auditor, AuditorToInvestigator> { }

public class AuditRecord { Seconds50Years at; [ToStream<FromService>]   public Payment payment; }   // der Auditor behält die Bytes
public class Evidence    {                    [FromStream<FromAuditor>] public Payment payment; }   // wiedergegeben, wieder typisiert

interface ServiceToAuditor : Connects<Service, Auditor>
{
    class AuditMeta : HeaderFor<AuditRecord>                // Metadaten, vor der Nutzlast gelesen
    {
        public ulong        trace_id;
        public uint         tenant;
        [MinMax(0, 7)] byte severity;                       // 3 Bit
    }

    [l____________<AuditRecord>]
    struct Start { }
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Ein AuditRecord auf der Leitung, dargestellt als Streifen. Zuerst kommt die Pack-ID. Dann folgt der Header AuditMeta, bitgepackt als trace_id 64 Bit, tenant 32 Bit und severity 3 Bit: 99 Bit in 13 Byte. Dann folgen der 4-Byte-Zeitstempel und ein Byte mit Nullbits. Zuletzt kommt payment, als schraffierte opake Bytes in Chunks mit Längenpräfix, die mit einer Länge null enden. Eine gestrichelte Linie nach dem Header zeigt, wo OnReceiving läuft, bevor die Nutzlast geparst wird. Darunter sind drei Hosts. Service hält eine typisierte Payment-Karte und sendet AuditRecord. Auditor hat keinen Typ Payment und keinen Parser. Er lässt Ihren Code ein Fach nach Mandant wählen und legt die unveränderten schraffierten Bytes darauf. Dieselben Bytes gehen als Evidence, FromStream, an Investigator. Sein generierter Parser wandelt sie wieder in eine typisierte Payment-Karte um. Eine Klammer verbindet die beiden Karten: dieselben Bytes, dasselbe Payment, ein Beweis, der Byte für Byte gleich ist.](docs/img/readme-audit-headers.de-DE.svg)


**Zur Laufzeit.**

- **Metadaten außerhalb des Packs.** Headerfelder liegen an der Verbindung, und `send` nimmt ihre Werte vor dem Argument der
  Verbindung. Dadurch tragen die Packs keine Trace-Felder, und ein Pack-Objekt kann mit verschiedenen Metadaten hinausgehen.
- **Zuerst lesen.** Die Leitung trägt die Pack-ID, dann die Headerbits (64 + 32 + 3 = 99 Bit, aufgerundet auf 13 Byte), dann die
  Nutzlast. Der Hook `OnReceiving` des Auditors läuft, bevor die Nutzlast geparst wird, und Ihr Code liest dort den Mandanten und die
  Trace-ID.
- **Als Bytes behalten.** Wenn die Zahlung als Nächstes auf der Leitung ist, gibt Ihr Code eine Senke zurück: die Datei oder Zeile
  dieses Mandanten. Die Laufzeitbibliothek schreibt die Bytes in die Senke, während sie ankommen, und das Framing der Chunks markiert
  das Ende ohne Parsen.
- **Als Bytes wiedergegeben.** Für `Evidence` liefert der Auditor die gespeicherten Bytes, und der Ermittler erstellt daraus ein
  typisiertes `Payment`. Dieses `Payment` ist genau das, was der Dienst gesendet hat.

**Warum es funktioniert.** Jedes auditierte Pack trägt den Trace und den Mandanten, und die Pack-Typen ändern sich nicht. Headerbits
kosten genau ihre Breite. Die Audit-Schicht kennt das Schema nicht und behält die Bytes, wie sie sind: Keine neue Kodierung kann den
Beweis verändern. Der generierte Code des Auditors enthält keinen Typ `Payment`. Wenn `Payment` neue Felder bekommt, ändern Sie den
Auditor nicht und erstellen ihn nicht neu. Die Bytes, die schon gespeichert sind, behalten ihr altes Layout.

**Grenzen.**

- Ein Headerfeld ist ein primitiver Wert fester Größe. Es kann nicht `null` sein, aber es kann `[MinMax]` haben. Der Name eines
  Headerfelds muss über alle Header hinweg eindeutig sein.
- Empfangene Headerobjekte sind Ansichten auf den Empfangspuffer. Kopieren Sie die Werte, die Sie brauchen.
- Der Auditor muss `AuditRecord.payment` auf jedem Abschnitt, der es bringt, roh empfangen (eine Form auf der Leitung je Host und
  Richtung).
- Gespeicherte Bytes lassen sich nur mit dem Layout dekodieren, mit dem sie geschrieben wurden. Ändern Sie `Payment` nicht, solange
  sein Archiv lesbar bleiben muss.

→ MANUAL: [Pack-Header](MANUAL.de-DE.md#pack-headers-headerfor) ·
[Was der Generator für Header generiert](MANUAL.de-DE.md#what-the-generator-produces-for-headers) ·
[Header auf der Leitung](MANUAL.de-DE.md#headers-on-the-wire) · [Regeln für Headerfelder](MANUAL.de-DE.md#rules-for-header-fields-and-names) ·
[Die drei Trims](MANUAL.de-DE.md#the-three-trims-and-who-holds-what) · [Speichern und wiedergeben](MANUAL.de-DE.md#store-and-replay-with-trims) ·
[Eine Form auf der Leitung je Host und Richtung](MANUAL.de-DE.md#one-wire-form-per-host-and-direction) ·
[DateTimeDef](MANUAL.de-DE.md#datetimedef-a-moment-within-a-declared-range) · [Fallen bei Trims](MANUAL.de-DE.md#trim-pitfalls)

</details>

<a id="r18-chat-and-collaboration-rooms-presence-turn-taking"></a>
### R18. Chat und Zusammenarbeit: Räume, Anwesenheit, Zugfolge

*Einsatz: Chaträume und Support-Desks · kollaborative Editoren mit einem Überprüfungsschritt · Multiplayer-Lobbys · jede App, in der
Menschen gemeinsamen Räumen beitreten und abwechselnd an der Reihe sind.*

**Problem.** Die App braucht Räume, Anwesenheit, Tippanzeigen und Bearbeitungen von beiden Seiten. Sie braucht außerdem einen
Überprüfungsschritt, in dem niemand bearbeiten kann. Nach einer Trennung bleiben Benutzer als Geister online, und beim Neuverbinden gehen
Nachrichten verloren oder kommen doppelt an.

**Von Hand gebaut.**

- Mitgliedermengen mit Aufräumen bei einer Trennung,
- Aufräumer für die Anwesenheit,
- Bestätigungen und Deduplizierung,
- Prüfungen „Ist es in Überprüfung?“ in jedem Handler.

**AdHoc.** Räume sind ein gruppierter Actor mit einer Lease, die Zugfolge ist ein Zustandsautomat, und Nachrichten gehen über einen
garantierten Abschnitt:

```csharp
[Resumable(10 * 60)]                                       // ein getrenntes Mitglied wird 10 Minuten geparkt, nicht entfernt
interface Talk : Connects<Member, Hub>
{
    // die Anmeldung (Zustände der Verbindung selbst, deren Handler identify oder reclaim aufruft) ist weggelassen
    [Idle(60)]                                             // Anwesenheit: ein Mitglied, das 60 s schweigt, wird freigegeben
    [Grouped]                                              // der Hub sammelt Mitglieder aller Verbindungen in Räumen
    interface Room : Actor
    {
        int Actor.MaxActiveInstances => 8;                 // bis zu 8 offene Räume je Mitglied

        [L____________<Inside, Member.Join>]
        struct Start { }

        [l____________<(Member.Say, Member.Typing, Member.Here)>]   // die Packs des Mitglieds erneuern die Lease
        [____________r<(Hub.Said, Hub.Presence)>]                   // die Pushes des Hubs nicht
        [L____________<End, Member.Leave>]
        struct Inside { }
    }

    interface Edit : Actor                                 // Zugfolge
    {
        int Actor.MaxActiveInstances => 5;

        [_____lr_____<(TextInsert, TextDelete, CursorMove)>]   // beide Seiten bearbeiten
        [L____________<Reviewing, Member.FinalizeDoc>]         // nur das Mitglied schließt ab
        struct Editing { }

        [____________R<Editing, (Hub.Approved, Hub.NeedsChanges)>]   // nur der Hub entscheidet
        struct Reviewing { }
    }

    interface FromMember : Resumable<Member, Member.Say> { }       // Nachrichten kommen einmal und in der richtigen Reihenfolge an, Typing kommt nicht ins Journal
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Links der Hub. Connection.Groups listet die Räume #general und #design. Jeder Raum ist eine Kette von Mitgliedsinstanzen, verbunden über prev und next, mit der eigenen Sperre der Gruppe an ihrem Kopf. Ein Said am Kopf von #general wird per Fan-out zu einer Kopie in der Warteschlange je Mitglied. Ein Sendevorgang stellt das Pack nur in eine Warteschlange, also bestimmt ein langsames Mitglied nicht die Geschwindigkeit der anderen. Die Instanzen des Mitglieds M3 verlassen die beiden Räume und gehen zu einer Notiz. Die Notiz sagt, dass eine Instanz ihren Raum von selbst verlässt, wenn sie endet. Sie endet durch Leave in ihrem Zustandsautomaten oder durch Idle(60) nach 60 s ohne Say, Typing oder Here. Sie endet auch, wenn ihre Sitzung endet, nach der Wartezeit im geparkten Zustand, die einem verlorenen Socket folgt. Die Notiz sagt außerdem: Release, keine Geister, kein Aufräumer. Rechts: der Zustandsautomat Edit. Das Mitglied führt Editing. Editing bleibt bei TextInsert, TextDelete und CursorMove von beiden Seiten und wechselt bei FinalizeDoc zu Reviewing. Der Hub führt Reviewing, das bei Approved oder NeedsChanges zurückwechselt. Ein durchgestrichenes TextInsert in Reviewing wird abgelehnt, bevor es hinausgeht, mit DISCARDED_BYSTATE. Unterer Streifen: Say ist ein garantierter Abschnitt, einmal und in der richtigen Reihenfolge zugestellt, auch über einen verlorenen Socket hinweg. Typing kommt nicht ins Journal. Mit Resumable(10 * 60) wird ein identifiziertes Mitglied geparkt und behält seine Räume, wenn sein Socket abbricht.](docs/img/readme-chat-rooms.de-DE.svg)


**Zur Laufzeit.**

- **Räume über Verbindungen hinweg.** Der Handler von `Join` stellt die Instanz in die Gruppe ihres Raums (O(1), ohne
  Speicherbelegung). `Connection.Groups` listet die Räume. Ein Durchlauf über einen Raum stellt ein `Said` in die Warteschlange jedes
  Mitglieds. Ein Sendevorgang stellt das Pack nur in eine Warteschlange, also bestimmt ein langsames Mitglied nicht die Geschwindigkeit
  der anderen.
- **Anwesenheit ist eine Lease.** Der Hub hält die Lease `[Idle(60)]`, weil das Mitglied `Inside` führt. Nur die Packs des Mitglieds
  erneuern die Lease, also halten die Pushes des Hubs nie ein Mitglied am Leben, das verschwunden ist.
- **Keine Geister.** Eine Instanz verlässt ihre Gruppe von selbst, wenn sie endet: nach `Leave`, nach `[Idle]` oder wenn ihre
  Verbindung geschlossen wird. Wenn der Socket eines identifizierten Mitglieds abbricht, wird das Mitglied geparkt und behält seine
  Räume. Wenn das Mitglied nicht innerhalb von 10 Minuten zurückkommt, endet seine Sitzung, und seine Instanzen verlassen alle Räume.
- **Die Zugfolge wird erzwungen.** In `Reviewing` lehnt der generierte Code ein `TextInsert` ab, bevor es hinausgeht
  (`DISCARDED_BYSTATE`). Nachdem die Anmeldung das Mitglied identifiziert hat, kommt jedes `Say` einmal und in der richtigen Reihenfolge an, auch über
  verlorene Sockets hinweg. Tippanzeigen kommen nicht ins Journal.

**Warum es funktioniert.** Mitgliedschaft und Anwesenheit sind Fakten des Lebenszyklus, die die Laufzeitbibliothek schon kennt.
Dadurch brauchen Sie keine Mitgliedertabelle neben den Actors, keinen Aufräumer und kein Aufräumen bei einer Trennung. Die Regeln der
Überprüfung stehen in der Beschreibung, und beide Seiten erzwingen sie. Sie wählen die Zuverlässigkeit für jedes Pack.

**Grenzen.** Gruppen liegen in einem Prozess, also muss ein Chat, der mehrere Knoten nutzt, zwischen ihnen weiterleiten
([R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port)). Ein Übergang gehört immer zu einer Seite: `_____lr_____`
gibt beiden Seiten nur Verweil-Packs. `SwapHosts` kopiert nur die eigenen Zustände einer Verbindung, nicht ihre benannten Actors. Wenn
ein Bot an der Stelle des Mitglieds handelt, deklariert der Bot `Room` und `Edit` in seiner eigenen Verbindung.

→ MANUAL: [Ausführliche Beispiele für Zustandsautomaten](MANUAL.de-DE.md#worked-state-machine-examples) ·
[Gruppierte Actors](MANUAL.de-DE.md#actors-of-many-connections-grouped) ·
[Deadline und Idle](MANUAL.de-DE.md#per-instance-timers-deadline-and-idle) ·
[Wie eine Actor-Instanz endet](MANUAL.de-DE.md#how-an-actor-instance-ends) ·
[Eine Sitzung über eine verlorene Verbindung hinweg erhalten](MANUAL.de-DE.md#keeping-a-session-across-a-lost-connection) ·
[Einen garantierten Abschnitt deklarieren](MANUAL.de-DE.md#declaring-a-guaranteed-leg) ·
[Verbindungen zusammensetzen und SwapHosts](MANUAL.de-DE.md#composing-connections-and-swaphosts)

</details>

<a id="r19-live-video-and-audio-that-stop-for-an-urgent-command"></a>
### R19. Live-Video und -Audio, die für einen dringenden Befehl anhalten

*Einsatz: Drohnen und Roboter, die Video an einen Bediener streamen · Gegensprechanlagen und Feldkameras · jeder endlose Medien-Feed,
der sich eine Strecke mit Befehlen und Alarmen teilt.*

**Problem.** Eine Drohne streamt Video über eine Strecke an ihren Bediener. Dieselbe Strecke muss die Alarme der Drohne (Akku schwach,
ein Hindernis) in dem Moment tragen, in dem sie auftreten, und die Befehle des Bedieners (landen, nach Hause zurückkehren) sofort.
Aber ein endloser Stream blockiert alle Daten hinter sich, also öffnen Teams einen zweiten Kanal für die Steuerung und halten die beiden
Kanäle synchron.

**Von Hand gebaut.**

- eine Framing-Schicht, die das Video in Chunks schneidet,
- ein Prioritätsschema, das Steuernachrichten zwischen die Chunks setzt,
- das Wiederzusammensetzen auf der anderen Seite,
- oder ein separater Steuersocket mit eigener Logik für das Neuverbinden.

**AdHoc.** Der Feed ist eine Folge von Segmenten vom Typ `Stream`. Ein Segment endet, wenn Ihre Quelle ihm sagt, dass es enden soll:

```csharp
/// <see cref="InCS"/>
struct Drone : Host
{
    [S(64_000_000)] public class VideoSegment : Stream { }  // ein Segment des endlosen Feeds, höchstens 64 MB

    public class Alert                                       // dringend: geht zwischen zwei Segmenten hinaus
    {
        byte code;
        [MinMax(0, 100)] byte battery;
    }
}

/// <see cref="InTS"/>
struct Operator : Host
{
    public class Command { [MinMax(-100, 100)] sbyte pitch; [MinMax(-100, 100)] sbyte roll; }
    public class Land { }                                    // dringender Befehl
}

interface Link : Connects<Operator, Drone>
{
    [l____________<(Operator.Command, Operator.Land)>]
    [____________r<(Drone.VideoSegment, Drone.Alert)>]
    struct Flying { }
}
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Eine Zeitachse einer Verbindung, mit der Zeit von links nach rechts, zwischen einer Drone (C#) links und einem Operator (TypeScript) rechts. Obere Bahn, von Drone zu Operator, ein Pack nach dem anderen: VideoSegment-Packs, dargestellt als Folgen von Chunk-Zellen. Ein Null-Abschluss schließt jede Folge. Während des zweiten Segments stellt send(Alert) das Alert in die Warteschlange. Das nächste Read gibt 0 zurück, also endet das Segment früh mit einem orangefarbenen Abschluss. Etwa einen Socketpuffer später geht das orangefarbene Alert hinaus. Dann setzt ein neues VideoSegment den Feed fort. Untere Bahn, von Operator zu Drone, in ihrer eigenen Schleife: Command-Packs und ein dringendes orangefarbenes Land gehen hinüber, während noch ein Segment in die andere Richtung geht. Notizen: Ein Segment ist ein benanntes Stream-Pack mit [S(64_000_000)]. Es ist in Chunks aufgeteilt, seine Länge ist beim Start nicht bekannt, und es kann an jedem Byte enden. Der Feed hat kein Ende: Segment folgt auf Segment. Die Schnitte liegen dort, wo der Decoder fortsetzen kann (ein Frame oder eine Gruppe von Frames). Der Speicher bleibt bei zwei Socketpuffern je Verbindung, für einen Flug beliebiger Länge.](docs/img/readme-media-pause.de-DE.svg)


**Zur Laufzeit.**

- **Ein endloser Feed in Segmenten begrenzter Größe.** `VideoSegment` ist ein benanntes `Stream`-Pack. Es ist in Chunks aufgeteilt,
  seine Länge ist beim Start nicht bekannt, und ein Segment ist höchstens 64 MB groß. Segment folgt auf Segment während des ganzen
  Flugs. Jedes Segment bewegt sich durch denselben Socketpuffer, und kein Segment wird je vollständig im Speicher gehalten.
- **An jedem Byte anhalten.** Ein `Stream` endet, wenn seine Quelle ihm sagt, dass er enden soll. Das nächste `Read` gibt 0 zurück, die
  Laufzeitbibliothek schreibt den 2-Byte-Abschluss, und der Empfänger behält alle Bytes des Segments. Der Sender schreibt ein Pack nach
  dem anderen, also geht das Pack in der Warteschlange hinter dem Segment (das `Alert`) als Nächstes hinaus. Es geht innerhalb von etwa
  einem Socketpuffer an Bytes hinaus, und dann setzt das nächste `VideoSegment` den Feed fort.
- **Befehle warten nie auf Video.** Die Empfangsrichtung und die Senderichtung laufen in getrennten Schleifen. `Land` geht vom Bediener
  zur Drohne, in die andere Richtung, also wartet es nie in einer Warteschlange hinter einem Segment.
- **Der Empfänger bekommt vollständige Elemente.** Jedes Segment fließt in Ihre eigene Senke (einen Decoder, einen Recorder) und
  schließt mit einem normalen Streamende. Jedes `Alert` kommt als typisiertes Pack zwischen zwei Segmenten an, in der Reihenfolge, in
  der die Drohne es gesendet hat.

**Warum es funktioniert.** Video, Alarme und Befehle teilen sich eine Verbindung, eine Sitzung und einen Zustandsautomaten. Sie brauchen
keinen zweiten Socket, keine Prioritätsschicht und keinen Code für das Wiederzusammensetzen. Für einen Flug beliebiger Länge hält die
Verbindung zwei Socketpuffer.

**Grenzen.**

- Ein Segment pausiert nicht, um dann als dasselbe Pack fortzufahren: Es endet, und der Feed geht im nächsten Segment weiter. Schneiden
  Sie Segmente deshalb dort, wo Ihr Decoder wieder beginnen kann: an einem Frame oder einer Gruppe von Frames.
- Eine Quelle darf nicht auf den Encoder warten, denn ein `Read`, das wartet, stoppt die ganze Senderichtung. Wenn keine Daten bereit
  sind, beenden Sie das Segment.
- Garantieren Sie die Alarme und die Befehle, nicht das Video. Der Sender kopiert jedes garantierte Pack in sein Journal.

→ MANUAL: [Einen endlosen Stream für dringende Packs anhalten](MANUAL.de-DE.md#pausing-an-endless-stream-for-urgent-packs) ·
[Framing von Streams](MANUAL.de-DE.md#stream-framing---chunked-and-interruptible) ·
[Eine Durchleitung zur Laufzeit](MANUAL.de-DE.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[Benannte Durchleitungs-Packs](MANUAL.de-DE.md#named-conduit-packs) ·
[Threads: die Empfangsschleife und die Sendeschleife](MANUAL.de-DE.md#threads-the-receive-loop-and-the-transmit-loop)

</details>

<a id="r20-one-pack-many-recipients-no-copies"></a>
### R20. Ein Pack, viele Empfänger, keine Kopien

*Einsatz: ein Ereignis für jeden Abonnenten · eine Einstellung für jedes Gerät eines Modells · ein Spiel-Tick für jeden Spieler · jede
Nachricht, die Ihr Host einmal erstellt und an viele Peers sendet.*

**Problem.** Dieselbe Nachricht geht an Hunderte von Peers. Sie können sie einmal in ein Byte-Array serialisieren und dieses Array in
jeden Socket kopieren, aber das kostet Speicher für jeden Empfänger. Sie können sie für jeden Empfänger von Hand serialisieren, aber das
verdoppelt Arbeit und Code.

**Von Hand gebaut.**

- ein Puffer, der im Voraus kodiert ist und einen Referenzzähler hat,
- oder eine Kopie für jeden Peer.

**AdHoc.** Erstellen Sie ein Pack-Objekt, und senden Sie es auf jeder Verbindung:

```java
Tick tick = new Tick();                                    // ein Objekt, einmal gefüllt
for( Watch w = WATCHERS.head; w != null; w = w.next )      // ein Actor mit [Grouped] sammelt die Abonnenten aller Verbindungen
    Watch.State.Live.ONE.transmitter.send( tick, w.connection, w );
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Ihr Code füllt ein Tick-Objekt einmal und sendet es auf jeder Verbindung eines Abonnenten. Jede der vier Verbindungen hält nur eine Referenz auf dieses eine Objekt, in einem Slot ihrer Sendewarteschlange. Gestrichelte gelbe Linien führen zum Objekt zurück. Der Sender jeder Verbindung schreibt das Objekt mit seinem eigenen Cursor in seinen eigenen Sendepuffer. Jeder Cursor steht an einer anderen Stelle. Die Bytes gehen weiter an Viewer 1 bis Viewer 4. Das Objekt wird nie kopiert. Notizen: send stellt eine Referenz in eine Warteschlange und serialisiert noch nichts. Ändern Sie das Objekt nicht, bis jede Verbindung OnSerialized erreicht. Ein Value Pack ist eine Zahl, also bekommt jeder Slot der Warteschlange seine eigene Kopie.](docs/img/readme-fanout-one-object.de-DE.svg)


**Zur Laufzeit.**

- **Per Referenz in der Warteschlange.** `send` stellt eine Referenz auf das Pack in die Warteschlange jeder Verbindung und kehrt
  zurück. In diesem Moment wird nichts serialisiert oder kopiert.
- **N-mal gelesen, nie kopiert.** Wenn ein Socket Platz hat, schreibt sein Sender das Pack direkt aus dem Objekt in seinen eigenen
  Sendepuffer, mit seinem eigenen Cursor. Ein Objekt bedient beliebig viele Verbindungen.
- **Langsame Peers bremsen die anderen nicht.** Jede Verbindung leert ihre eigene Warteschlange in ihrer eigenen Geschwindigkeit. Ein
  Durchlauf über die Abonnenten stellt Packs nur in Warteschlangen.

**Warum es funktioniert.** Der Speicher für jeden Empfänger ist ein Slot der Warteschlange, keine Kopie der Nachricht. Der Code ist eine
Schleife aus `send`.

**Grenzen.**

- Das Objekt ist geteilt, bis die letzte Verbindung es schreibt. Ändern Sie das Objekt nicht, und verwenden Sie es nicht erneut, bevor
  jede Verbindung das Ereignis `OnSerialized` des Packs erreicht. Erstellen Sie für jedes Ereignis ein neues Objekt.
- Ein Pack mit Gettern, die einen Datenbank-Cursor lesen, kann nur einmal gelesen werden und lässt sich nicht teilen. Dasselbe gilt für
  ein Pack mit einem Feld vom Typ `Stream`.
- Ein Value Pack ist eine Zahl: Jede Warteschlange bekommt ihre eigene Kopie davon, und das kostet nichts.

→ MANUAL: [Fan-out eines typisierten Packs](MANUAL.de-DE.md#fan-out-of-a-typed-pack-one-object-many-queues) ·
[Senden: der Transport holt die Bytes](MANUAL.de-DE.md#sending-the-transport-pulls-the-bytes) ·
[Actors vieler Verbindungen: Grouped](MANUAL.de-DE.md#actors-of-many-connections-grouped)

</details>

<a id="r21-receive-store-and-broadcast-in-one-pass"></a>
### R21. Empfangen, speichern und per Broadcast senden in einem Durchgang

*Einsatz: ein Monitoring-Backend, das Ereignisse aufzeichnet und live anzeigt · ein Hub für Marktdaten · ein Chatserver, der Nachrichten
speichert und zustellt · jeder Relay-Host, der behält, was er empfängt, und es weitersendet.*

**Problem.** Ein Host empfängt Ereignisse von Quellen, schreibt jedes Ereignis in seine Datenbank und pusht es an Live-Abonnenten. Eine
einfache Implementierung dekodiert das Ereignis in ein Objekt und kopiert die Werte in den Datenbankbefehl. Dann kodiert sie das Objekt
erneut, einmal für jeden Abonnenten.

**Von Hand gebaut.**

- ein Decoder,
- eine Mapping-Schicht zur Datenbank,
- ein Encoder,
- eine Fan-out-Warteschlange mit eigener Speicherverwaltung.

**AdHoc.** Die Laufzeitbibliothek erfasst die Bytes eines ankommenden Packs, während sie das Pack dekodiert, und alle Abonnenten
bekommen diese eine Erfassung. In diesem Beispiel speichert ein Hub für Marktdaten die Trades einer Börse und sendet sie an Trader
weiter (C#):

```csharp
_Allocator.DEFAULT.new_Exchange_Trade = receiver =>
{
    Feed.ONE.PrepareBroadcastIfAnySubscriber(receiver, Trade.__id_);   // nur erfassen, solange jemand abonniert hat
    return pool.Acquire();                                             // ein abstraktes Pack: seine Setter füllen den DB-Befehl
};

// wenn das Pack angekommen ist
try     { insert.ExecuteNonQuery(); }                     // die Werte sind schon in den Parametern des Befehls
catch( Exception e ) { Console.WriteLine(e.Message); }
finally { Feed.ONE.Broadcast(conn.receiver); }            // eine Erfassung, in die Warteschlange jedes Abonnenten gestellt
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Eine Source sendet Packs über einen garantierten Abschnitt in den Host Hub. Der Decoder macht einen Durchgang über den Empfangspuffer. Er ruft Ihre Setter auf, die die Werte direkt in die Parameter des Datenbankbefehls schreiben. Das Insert läuft in OnReceived. Der Decoder erfasst außerdem die Bytes, die er liest, einmal in ein BytesCopy.InMemory aus einem Pool. Diese Erfassung enthält den Rumpf des Packs und hat drei Referenzen. Nach dem Insert stellt Broadcast(receiver) die eine Erfassung in die Warteschlange jedes Abonnenten. Der Sender jedes Abonnenten kopiert sie mit seinem eigenen Cursor an Subscriber 1, 2 und 3. Die Warteschlange von Subscriber 4 ist voll, also verpasst Subscriber 4 dieses Ereignis, bleibt aber Abonnent, und niemand wartet. Wenn es keinen Abonnenten gibt, gibt es keine Erfassung. Das Pack wird nie erneut kodiert. Eine Zeitachse darunter zeigt die Schritte: Das Pack kommt an, dekodieren und erfassen, Insert in OnReceived, Broadcast, jeder Abonnent sendet. Der letzte Abonnent gibt die Erfassung an den Pool zurück. Erst speichern, dann weiterleiten.](docs/img/readme-store-broadcast.de-DE.svg)


**Zur Laufzeit.**

- **Ein Durchgang über die Bytes.** Das Pack ist [ohne Implementierung](#packs-without-implementation-straight-into-your-own-structures).
  Der Decoder ruft Setter auf, die direkt in die Parameter des Datenbankbefehls schreiben. Er kopiert außerdem jeden Teil des
  Empfangspuffers, den er liest, in die Erfassung. Es gibt kein Objekt, keine Mapping-Schicht und kein zweites Dekodieren.
- **Nie erneut kodiert.** `Broadcast` gibt die erfassten Bytes an die Warteschlange jedes Abonnenten. Jeder Sender kopiert sie in
  seinen eigenen Sendepuffer, mit seinem eigenen Cursor.
- **Kein Aufwand, wenn niemand zuhört.** Wenn es keinen Abonnenten gibt, erstellt die Laufzeitbibliothek keine Erfassung.
- **Ein langsamer Abonnent verpasst ein Ereignis, und niemand wartet.** Ein Broadcast blockiert nie. Wenn die Warteschlange eines
  Abonnenten voll ist, bekommt der Abonnent dieses Ereignis nicht, aber er bleibt Abonnent. Die Quelle und die anderen Abonnenten machen
  weiter. Machen Sie den Abschnitt *in* den Host zu einem garantierten Abschnitt, damit der Datenspeicher nie etwas verpasst.

**Warum es funktioniert.** Der Host dekodiert einmal in den Datenspeicher und kodiert nie erneut. Die Kosten für jeden Abonnenten sind
eine Kopie von Bytes in einen Socketpuffer.

**Grenzen.**

- Abonnenten bekommen ein Pack erst, nachdem es vollständig angekommen ist und der Host es gespeichert hat: erst speichern, dann
  weiterleiten.
- Die Erfassung hält den ganzen Rumpf des Packs in einem Array aus einem Pool, bis der langsamste Abonnent ihn sendet.
- Die Verbindung der Abonnenten muss dasselbe Pack tragen (eigene Header sind erlaubt).
- Rufen Sie `Broadcast` in `finally` auf: Es leert außerdem den Slot der Erfassung.
- Packs mit Feldern vom Typ `Stream` oder mit Transformationsketten werden nicht erfasst. Um ein Value Pack per Fan-out zu verteilen,
  verwenden Sie eine Schleife aus Sendevorgängen.

→ MANUAL: [Broadcast eines empfangenen Packs](MANUAL.de-DE.md#broadcast-of-a-received-pack-the-bytes-captured-once) ·
[Ein Pack an viele Verbindungen](MANUAL.de-DE.md#one-pack-to-many-connections) ·
[Implementierungsmodifizierer](MANUAL.de-DE.md#implementation-modifiers-who-holds-the-data) ·
[Einen garantierten Abschnitt deklarieren](MANUAL.de-DE.md#declaring-a-guaranteed-leg)

</details>

<a id="r22-serial-links-that-recover-after-a-damaged-byte"></a>
### R22. Serielle Strecken, die sich nach einem beschädigten Byte erholen

*Einsatz: UART- und RS-485-Strecken zu Controllern und Sensoren · Funkmodems · jeder Bytestream ohne eigenes Framing.*

**Problem.** Eine serielle Leitung liefert Bytes, keine Nachrichten. Eine Störung auf der Leitung verändert ein Byte, oder ein
Pufferüberlauf verwirft eines. Dann verliert ein Protokoll ohne Marken seine Position: Alle Daten nach dem Fehler sind unbrauchbar, bis
jemand die Strecke zurücksetzt.

**Von Hand gebaut.**

- ein Startbyte und Byte-Stuffing,
- eine CRC und ein Zustandsautomat für die Neusynchronisierung,
- ein Decoder, der nicht auf eine Nachricht reagieren darf, bevor ihre CRC ankommt.

**AdHoc.** Zwei Klassen der Laufzeitbibliothek stehen zwischen der generierten Verbindung und dem Port:

```csharp
var rx = new AdHoc.Connection.Receiver.Framing(connection.receiver);        // vor dem generierten Empfänger
var tx = new AdHoc.Connection.Transmitter.Framing(connection.transmitter);  // hinter dem generierten Sender

int n = port.Read(inBuffer, 0, inBuffer.Length);  if (0 < n) rx.Write(inBuffer, 0, n);
int m = tx.Read(outBuffer, 0, outBuffer.Length);  if (0 < m) port.Write(outBuffer, 0, m);
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

![Eine serielle Leitung, die sich nach einem beschädigten Byte erholt. Oben: ein Frame für jedes Pack. Er hat die Marke FF, dann COBS-Blöcke. Jeder Block beginnt mit einem Code c. Die Blöcke tragen die Pack-ID, die Felder wie auf jeder Verbindung und eine CRC-32C von 4 Byte. Nach der Marke kommt kein Byte 0xFF. Ein Frame ist höchstens 6 Byte länger als sein Pack, plus höchstens 3 Byte je 254 Byte. Mitte: Auf der Leitung liegen die Frames Status, Command, Status und Alarm, und jeder beginnt mit FF. Ein Blitz beschädigt ein Byte von Command: CRC_ERROR, verworfen. Der Empfänger springt zum nächsten FF, also kommt das nächste Status unversehrt an: CRC ok, dispatcht. Unten: Der Empfangspfad führt über UART-Bytes, Receiver.Framing, den generierten Empfänger, eine CRC-Sperre und OnReceived. Die COBS-Kodierung wird an Ort und Stelle entfernt, und die Felder werden einzeln dekodiert, während die Bytes ankommen. Die Handler laufen nur, wenn die CRC übereinstimmt. Der Sendepfad führt über send(pack), den generierten Sender, Transmitter.Framing und UART-Bytes. Die Frame-Marke, die COBS-Codes und die CRC werden an Ort und Stelle in denselben Puffer geschrieben. Alle Laufzeitbibliotheken außer TypeScript haben dieses Framing. Die Beschreibung, die Actors und die Packs sind dieselben wie auf TCP.](docs/img/readme-serial-framing.de-DE.svg)


**Zur Laufzeit.**

- **Ein Frame für jedes Pack.** Ein Frame hat die Marke `0xFF`, die Bytes des Packs und eine CRC-32C von 4 Byte. Die COBS-Kodierung
  entfernt jedes `0xFF` aus den Bytes des Frames. Ein Frame ist höchstens 6 Byte länger als sein Pack, plus höchstens 3 Byte je
  254 Byte.
- **Beim Eintreffen dekodiert, nur unversehrt dispatcht.** Die Laufzeitbibliothek dekodiert das Pack Feld für Feld, während seine Bytes
  ankommen. Aber seine Handler `OnReceived` laufen erst, wenn die CRC übereinstimmt. Darum erreicht ein beschädigtes Pack Ihren Code nie.
- **Erholung bei der nächsten Marke.** Ein beschädigter Frame verliert nur sein Pack. Der Empfänger verwirft den Frame, springt zum
  nächsten `0xFF` und empfängt das nächste Pack wie gewohnt. Fehler (`CRC_ERROR`, `BYTES_DISTORTION`) gehen an einen Handler, den Sie
  ersetzen können.
- **Sonst ändert sich nichts.** Die Beschreibung, die Actors, die Zustände und die Packs sind dieselben, die der Host über TCP
  verwendet. Nur die Bytes auf der Leitung sind anders. Das Framing arbeitet an Ort und Stelle, in denselben Puffern.

**Warum es funktioniert.** Eine serielle Strecke bekommt dasselbe Protokoll, denselben generierten Code und denselben Zustandsautomaten
wie eine TCP-Strecke. Framing, CRC und Neusynchronisierung sind einige Zeilen Verdrahtung, kein Projekt.

**Grenzen.** Nicht in TypeScript: TypeScript-Hosts laufen dort, wo TCP oder WebSocket die Bytes trägt. Die CRC findet Schäden, aber
repariert sie nicht. Ein verworfenes Pack ist verloren, wenn es nicht auf einem garantierten Abschnitt liegt. Jedes Pack bezahlt seinen
Frame: eine Marke, vier CRC-Bytes und die COBS-Codes.

→ MANUAL: [Serielle Strecken und schnelle Wiederherstellung: Framing](MANUAL.de-DE.md#serial-links-and-fast-recovery-framing) ·
[Die Verbindung zur Laufzeit](MANUAL.de-DE.md#the-connection-at-runtime) ·
[Einen garantierten Abschnitt deklarieren](MANUAL.de-DE.md#declaring-a-guaranteed-leg)

</details>

<a id="r23-roles-and-rights-who-may-use-what-on-one-host"></a>
### R23. Rollen und Rechte: wer was auf einem Host verwenden darf

*Einsatz: Konsolen für Mitarbeiter · Admin-Werkzeuge · kostenlose und kostenpflichtige Stufen einer Client-App · jede Stelle, an der sich
Rechte ändern, während die Verbindung offen ist.*

**Problem.** Ein Betrachter, ein Bearbeiter und ein Administrator verwenden eine Konsole. Die Zustände einer Verbindung entscheiden,
*wann* ein Pack gehen kann, aber nicht, *wer* es senden kann.

**Von Hand gebaut.**

- eine Berechtigungstabelle und eine Abfrage in jedem Handler,
- eine Prüfung auf der sendenden Seite, die nicht mehr zur Prüfung auf der empfangenden Seite passt,
- eine Bibliothek, die Ihre erweitert und eine weitere Rolle braucht.

**AdHoc.** Die Rollen sind ein Enum in der Beschreibung, und Sie schreiben die Rechte dorthin, wo die Packs sind. Den Rest erstellt der
Generator:

```csharp
[Role] enum Staff
{
    [Can<@Catalog>]                 Viewer,
    [Can<(SetPrice, Catalog.Item)>] Editor  = Viewer,           // steht über Viewer
    [Can<Finance>]                  Auditor = Viewer - Editor,  // nie zusammen mit Editor
                                    Admin   = Editor + Auditor,
                                    Writers = Editor | Admin,   // eine benannte Menge
}

[Role(Staff.Admin)] (L____________, Done) wipe(Wipe req);       // eine RPC-Methode, die nur Admin aufrufen darf
```

```csharp
connection.roles_Staff = Desk.Staff.Editor;   // nach der Anmeldung; bis dahin wird alles abgelehnt, für das eine Regel gilt
```

<details>
<summary>Zur Laufzeit, warum es funktioniert, Grenzen</summary>

**Zur Laufzeit.**

- **Rechte von beiden Seiten.** `[Can<…>]` an einer Rolle nimmt jeden Pack-Set-Ausdruck an: ein Pack, einen Gültigkeitsbereich, einen
  Tag-Filter oder `X<…>`, um ein Recht wegzunehmen. `[Role(…)]` steht an einem Pack, einem Pack Set, einem Actor oder einer
  RPC-Methode. Eine Rolle hat alle Rechte der Rollen unter ihr.
- **Früh geprüft, fast ohne Kosten.** Ein empfangenes Pack wird sofort nach dem Lesen seiner ID geprüft, bevor es geparst oder
  Speicher dafür belegt wird. Ein Pack zum Senden wird geprüft, bevor es in die Warteschlange geht. In einem Actor erfolgt die Prüfung,
  bevor der Actor etwas verarbeitet. Jede Prüfung ist ein AND mit einer Konstante. Ein Pack, das von keiner Regel genannt wird, wird nicht geprüft.
- **Jede Ablehnung wird gemeldet.** Sie geht an den Handler für Fehlschläge des Transports (in C mit dem Pack, seiner ID und den
  Rollen). Wenn die Rollen ein empfangenes Pack nicht erlauben, wird die Verbindung sofort zurückgesetzt. Wenn die Rollen ein Senden
  nicht erlauben, erfolgt das Senden nicht, und `send` gibt false zurück. Auf der Leitung ändert sich nichts: Rechte werden nie
  gesendet.
- **AdHocAgent schreibt die Matrix für Sie.** In den Nummerntabellen schreibt AdHocAgent unter den Packs, wer was verwenden kann: `●`
  gegeben, `↑` durch Rangordnung, `✎` durch einen Modifikator geändert, `A ⨯ B` nie zusammen.
- **Standardwerte, keine festen Regeln.** Jede Prüfung ist ein generierter Block in einem Einfügepunkt des Hosts. Sie können eine
  Bedingung hinzufügen oder die Reaktion ändern, und das intelligente Zusammenführen behält Ihre Änderung.
- **Bibliotheken bleiben Bibliotheken.** Eine Beschreibung, die eine andere Beschreibung erweitert, kann Rollen hinzufügen, Rechte geben
  und wegnehmen und die Regel eines Packs ersetzen. Dafür verwendet sie `[Modify<Staff>] enum` und `[Role(…)] class M : Modify<Pack>`.
  Die oberste Schicht gewinnt. Wenn zwei Geschwister dasselbe Recht ändern, stoppt der Lauf.

**Warum es funktioniert.** Sie deklarieren die Rechte einmal, neben den Packs. Beide Enden prüfen sie in allen Sprachen auf dieselbe
Weise, zum Preis eines AND.

**Grenzen.** Eine Rollenfamilie hat bis zu 64 Rollen. Rollen sind keine Authentifizierung: Ihre Anmeldung muss trotzdem feststellen,
wer der Peer ist. Der Code eines abgelehnten Packs ist trotzdem im Host. Wenn ein Client diesen Code überhaupt nicht haben darf, machen
Sie den Client zu einem anderen Host ([R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages)). Die Prüfung sieht die
Pack-ID, nicht die Felder. Setzen Sie darum eine Regel für den Inhalt in den Handler.

→ MANUAL: [Rollen und Rechte](MANUAL.de-DE.md#roles-and-rights) · [Pack Sets](MANUAL.de-DE.md#pack-sets) ·
[Einfügepunkte](MANUAL.de-DE.md#injection-points) · [Beschreibungen wiederverwenden](MANUAL.de-DE.md#reusing-descriptions)

</details>

<a id="r24-one-server-reached-through-cloudflare-and-directly"></a>
### R24. Ein Server, über Cloudflare und direkt erreichbar

**Problem.** Sie möchten, dass Browser über ein CDN kommen, wegen seines TLS, seiner Adressen und seines Schutzes. Sie möchten, dass
Ihre eigenen Hosts und Telefone direkt kommen, denn ein CDN fügt einen Zwischenschritt hinzu, und die Leitung dorthin kann schlecht
sein. Normalerweise braucht das zwei Ports, zwei Konfigurationen und einen TLS-Proxy davor.

**Von Hand gebaut.**

- nginx, das TLS für den direkten Pfad beendet, während die Anwendung dahinter ohne TLS lauscht,
- ein zweiter Listener für die Daten, die vom CDN kommen.

Die Daten liegen an jedem Punkt des Pfads, an dem TLS endet, im Klartext vor.

**AdHoc.** Ein Port bedient beide Pfade. Für jede Verbindung entscheidet die Adresse, von der sie kommt, ob TLS verwendet wird. Noise
läuft auf beiden Pfaden im Inneren:

```java
final Chain tls = new Chain( ).tlsServer( certificateChainPem, keyPem );
server.chooseChain = address -> cloudflare( address ) ? null : tls; // Cloudflare hat TLS selbst beendet; alle anderen bekommen unseres
                                                                    // [Noise] der Verbindung läuft auf beiden Wegen im Inneren
```

```java
client.connect( URI.create( "wss://cf.example.com/" ), 5000, onConnected );          // über Cloudflare
client.connect( URI.create( "wss://direct.example.com:8443/" ), 5000, onConnected ); // direkt
```

<details>
<summary>Zur Laufzeit und Grenzen</summary>

**Zur Laufzeit.** Der Server wählt die Kette aus, bevor er ein Byte liest. Eine Verbindung ohne TLS bezahlt nichts für TLS, und ein
Host, der kein TLS verwendet, lädt die Kryptobibliothek nicht. Cloudflare trägt verschlüsselte Bytes und hat keinen Schlüssel. Eine
Sitzung mit `[Resumable]` wird auf dem Pfad des nächsten Sockets fortgesetzt, über Cloudflare oder direkt. Das ist in allen Sprachen gleich.

**Grenzen.**

- Der Server trifft die Wahl einmal, wenn die Verbindung geöffnet wird, denn TLS 1.3 kann nicht mitten in einer Verbindung
  abgeschaltet werden.
- Eine Adresse auf der Liste von Cloudflare zeigt nur, dass die Verbindung über Cloudflare gekommen ist, und diese Adressen bedienen
  alle Kunden von Cloudflare. Darum schützt Sie dort Noise, nicht die Liste.
- Der Server sieht die Adresse von Cloudflare, nicht die Adresse des Besuchers.
- Sie müssen die Liste der Adressen selbst pflegen.
- Nur WebSocket kann über Cloudflare gehen.

→ MANUAL: [Über Cloudflare und direkt](MANUAL.de-DE.md#through-cloudflare-and-directly) · [Eine Konfiguration wählen](MANUAL.de-DE.md#choosing-a-configuration)

</details>

<a id="capabilities"></a>
## Funktionen

Jede Funktion ist ein paar Deklarationen in der Beschreibung oder eine Eigenschaft der Laufzeitbibliothek, auf der der generierte Code
läuft. Jede Karte erklärt, was Ihnen die Funktion bringt, und verweist auf weitere Informationen:

- die Abschnitte oben, die die Funktion zeigen,
- die [fertigen Lösungen](#ready-solutions), die sie verwenden,
- das Kapitel von [MANUAL.md](MANUAL.de-DE.md), das sie vollständig erklärt.

![Wo jede Funktion wirkt. Das Bild ist eine Leiter mit Sprossen: Pipeline, Projekt, Host, Verbindung, Actor-Zustand-Zweig, Pack, Feld, Bytes auf der Leitung, Laufzeit. Nummerierte Funktionsmarken stehen neben der Sprosse, auf die sie wirken. Pipeline: 1 Eine Beschreibung, 18 Auswirkungsbericht, 20 AdHocAgent, 21 Bereitstellung, 22 AdHoc Observer. Projekt: 16 Identität, 19 Wiederverwendung, 5 Zusammensetzen und Pack Sets. Host: 6 Hosts, 17 Weiterentwicklung, 15 Multiplexing. Verbindung: 8 Sitzungen und UDP, 14 Virtuelle Verbindungen, 12 Transformationsketten. Actor-Zustand-Zweig: 7 Konversationen. Pack: 3 Daten, 13 Trims. Feld: 4 Entworfene Bytes, 11 Streams. Bytes auf der Leitung: 10 Serielle Strecken (ein Frame und eine CRC für jedes Pack, auch an der Verbindung). Daneben sagt ein Hinweis, dass jede Deklaration darüber hier endet: eine Pack-ID, dann Felder, die an ihrer Position erkannt werden. Laufzeit, zwei Puffer für jede Verbindung: 2 Laufzeit-Engine, 9 Fan-out und Broadcast (ein Pack, viele Verbindungen). Farben teilen die Marken in Gruppen: beschreiben und generieren, Daten und Bytes, Konversation und Übertragung, Laufzeit.](docs/img/readme-capability-map.de-DE.svg)

| # | Funktion | Was sie Ihnen bringt |
|:--|:--|:--|
| 1 | [Eine Beschreibung](#one-description-the-whole-system-in-c) | das ganze System in C# und der Code jedes Hosts in jeder seiner Sprachen |
| 2 | [Die Laufzeit-Engine](#the-runtime-engine-bytes-pulled-through-two-buffers) | zwei feste Puffer für jede Verbindung, Bytes, die der Socket zieht, keine Sperren in einer Richtung |
| 3 | [Daten](#data-packs-types-constants-your-own-metadata) | Typen für echte Daten, jeder mit einem deklarierten Maximum, und Konstanten und Metadaten, die nie gesendet werden |
| 4 | [Entworfene Bytes](#designed-bytes-encodings-that-follow-your-declarations) | Bereiche, Verteilungen und Enums werden zu den wenigsten Bits, und ein kleines Pack wird zu einer Ganzzahl |
| 5 | [Packs zusammensetzen und Pack Sets](#composing-packs-and-pack-sets-define-once-select-by-rule) | ein Feld, das einmal definiert ist, wo auch immer es verwendet wird, und eine Auswahlsprache für jede Regel |
| 6 | [Hosts](#hosts-generated-objects-or-your-own-structures) | generierte Objekte oder Ihre eigenen Strukturen, für jeden Host, jede Sprache, jedes Pack und jedes Feld |
| 7 | [Konversationen](#conversations-connections-actors-states-rpc) | derselbe Zustandsautomat an beiden Enden, RPC in einer Zeile, viele Konversationen auf einem Socket |
| 8 | [Sitzungen, garantierte Zustellung, UDP](#sessions-that-outlive-sockets-guaranteed-delivery-udp) | eine Sitzung, die länger lebt als ihr Socket, ausgewählte Packs einmal und in der richtigen Reihenfolge zugestellt, UDP mit Garantien |
| 9 | [Fan-out und Broadcast](#fan-out-and-broadcast-one-pack-many-connections) | ein Pack an viele Verbindungen ohne Kopie für jeden Peer, und ein empfangenes Pack ohne zweites Kodieren weitergesendet |
| 10 | [Serielle Strecken](#serial-links-framing-that-recovers-after-a-damaged-byte) | UART-, RS-485- und Funkstrecken: ein Frame für jedes Pack, eine CRC, Erholung bei der nächsten Marke |
| 11 | [Streams](#streams-any-size-through-fixed-buffers) | Nutzlasten jeder Größe, auch endlose, durch dieselben zwei Puffer |
| 12 | [Transformationsketten](#transform-chains-compression-and-encryption-as-attributes) | Komprimierung und Verschlüsselung als Attribute: an einem Feld, einem Pack, einer Verbindung oder Ende-zu-Ende |
| 13 | [Trims](#trims-stores-that-keep-bytes-they-never-parse) | Datenspeicher, die Bytes behalten und wiedergeben, die sie nie parsen |
| 14 | [Virtuelle Verbindungen und Relays](#virtual-connections-and-relays-middle-tiers-that-cannot-read) | Hosts, die so kommunizieren, als hätten sie eine direkte Verbindung, über Relays, die nicht lesen können |
| 15 | [Multiplexing](#multiplexing-one-port-many-peers-many-generations) | viele Arten von Peers und viele Generationen hinter einem Port, ein Byte für jeden Socket |
| 16 | [Identität](#identity-numbers-instead-of-field-tags) | frei umbenennen und verschieben: Entitäten werden an Nummern erkannt, nicht an Namen |
| 17 | [Weiterentwicklung](#evolution-a-new-generation-is-a-new-host) | eine neue Generation ist ein neuer Host, und die alte bleibt eingefroren |
| 18 | [Auswirkungsbericht](#impact-report-which-hosts-an-edit-reaches) | welche Hosts eine Änderung erreicht, bevor etwas generiert wird |
| 19 | [Wiederverwendung](#reuse-extend-import-modify) | eine andere Beschreibung als Basis Ihrer Beschreibung, ohne einen Fork davon |
| 20 | [AdHocAgent](#adhocagent-one-command-line-tool-for-every-task) | ein Befehlszeilenprogramm: lokale Prüfungen, Generierung, Pipelines |
| 21 | [Bereitstellung](#deployment-routes-smart-merge-backups) | generierte Dateien kommen über Routen in Ihre Projekte, Ihr Code bleibt, und alles bekommt eine Sicherung |
| 22 | [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | die Beschreibung als Live-Diagramme, die Sie anklicken können |
| 23 | [Rollen und Rechte](#roles-and-rights-who-may-use-a-pack-an-actor-an-rpc) | wer ein Pack, einen Actor, einen RPC verwenden kann: ein AND für jedes Pack, an beiden Enden |
| 24 | [Netzwerkkonfigurationen](#network-configurations-every-way-in-chosen-per-connection) | TCP, WebSocket, UDP, TLS, vier Noise-Muster, Multiplex: in jeder Sprache gleich, für jede Verbindung ausgewählt |

<a id="one-description-the-whole-system-in-c"></a>
### Eine Beschreibung: das ganze System in C#

Eine C#-Beschreibung enthält die Daten, die Programme und ihre Sprachen, die Konversationen und die Regeln der Übertragung. Die
Beschreibung ist eine Datei oder mehrere Dateien, die einander erweitern.

Jedes C#-Konstrukt entspricht einer AdHoc-Entität:

- ein `interface` auf der obersten Ebene eines Namespace ist das Projekt,
- `struct Server : Host` ist ein Programm,
- eine `class` ist ein Pack,
- `interface Link : Connects<Client, Server>` ist eine Verbindung,
- eine leere `struct` mit Zweigattributen ist ein Zustand.

Ihre IDE prüft die Datei, während Sie tippen, und AdHocAgent prüft jede AdHoc-Regel, bevor er etwas hochlädt. Der Generator gibt einen
Ordner für jeden Host und jede Sprache zurück. Jeder Ordner enthält:

- `gen/`, der bei jeder Generierung ersetzt wird,
- `lib/`, die Laufzeitbibliothek,
- `LICENSE-GRANT.md`.

![Ein Modell für die ganze Konversation. Ihre C#-Protokollbeschreibung enthält vier Karten. Daten listet Packs, Felder, Typen und Grenzen auf. Teilnehmer listet Hosts, Sprachen und Verbindungen auf. Verhalten listet Actors, RPC, Zustände und Zweige auf. Übertragungsregeln listet Sitzungen, Streams, Tunnel und gemeinsame Ports auf. AdHocAgent und der Cloud-Generator machen aus der Beschreibung generierten Protokollcode. Der Code ist für ein Device in Java, ein Backend in C# und einen Browser in TypeScript. Ihre Anwendung fügt Authentifizierung, Geschäftslogik und Routing hinzu.](docs/img/tldr-overview.de-DE.svg)

→ Oben: [Wie AdHoc aufgebaut ist](#how-adhoc-is-organized) · MANUAL: [Eine Beschreibung ist kompiliertes C#](MANUAL.de-DE.md#a-description-is-compiled-c) ·
[Von C#-Konstrukten zu AdHoc-Entitäten](MANUAL.de-DE.md#from-c-constructs-to-adhoc-entities) ·
[Mehrere Projekte in einer Beschreibung](MANUAL.de-DE.md#several-projects-in-one-description) ·
[Was AdHoc für jeden Host generiert](MANUAL.de-DE.md#what-adhoc-generates-for-each-host)

<a id="the-runtime-engine-bytes-pulled-through-two-buffers"></a>
### Die Laufzeit-Engine: Bytes, durch zwei Puffer gezogen

Jede Verbindung hat einen Sendepuffer und einen Empfangspuffer, und Ihr Code wählt ihre Größe. In C# ist die Standardgröße
1024 Byte. Die Mindestgröße ist 256 Byte. Jedes Pack geht in Teilen durch diese Puffer:

- `send` stellt ein Pack nur in die Warteschlange. Es gibt `false` zurück, wenn das Pack nicht in die Warteschlange kam: Prüfen Sie
  das, und senden Sie eine Lawine von Packs als ein Pack
  ([Die Laufzeit](#the-runtime-generated-code-on-two-buffers-per-connection)).
- Der Socket zieht Bytes, wenn er sie aufnehmen kann.
- Eine Senke, die keine weiteren Bytes aufnehmen kann, stoppt das Lesen vom Socket. Darum warten ungelesene Daten im Netzwerk, nicht
  im Speicher.

Jede Richtung führt ihre Ereignisse einzeln nacheinander aus. Darum brauchen die Handler einer Seite keine Sperren. Aber ein Handler,
der blockiert, stoppt alle Arbeit in seiner Richtung.

Die Transporte sind TCP, WebSocket und UDP. UDP gibt es in jeder Laufzeitbibliothek außer TypeScript. In Dart gibt es UDP nur auf
`dart:io`.

**Kleine Maschinen.** Die Laufzeitbibliothek hält den Netzwerkteil vom Serialisierungskern getrennt. Ein C-, C++- oder Rust-Host auf
einem Mikrocontroller nimmt nur den Kern: etwa 53 bis 92 KB Code auf Cortex-M4. Ihr Code setzt die Verbindung über die Schnittstelle
`External` auf seinen eigenen UART-, Funk- oder Netzwerkstack. Die Packs, die Actors und ihre Zustände sowie die Rollen und Rechte
arbeiten ohne Änderung. Ein Host, der nur Serialisierung braucht, schreibt ein Pack in ein Byte-Array und liest es zurück, ohne
Verbindung.

![Oben: eine Zeitachse mit Bahnen. Die Bahnen sind Ihr Code, die Sendewarteschlange, der Sender, ein Sendepuffer von 1024 Byte und der Socket. Die Aufrufe send(A) und send(B) kehren sofort zurück und stellen die Packs nur in die Warteschlange. Jedes Mal, wenn der Socket Platz hat, füllt der Sender denselben Puffer erneut. Füllung 1 stoppt mitten in einem Feld von A. Füllung 2 beendet A und beginnt B. Füllung 3 beendet B. Jede Füllung geht als ein Chunk hinaus: Pack A war nie ein Byte-Array. Unten: die Empfangsschleife und die Sendeschleife einer Verbindung. Jede Schleife verarbeitet Packs und Timeouts einzeln nacheinander, bis zum Abschluss. Der Zustand, den beide Schleifen berühren, ist die einzige Stelle zur Koordination. Eine volle Senke pausiert das Lesen vom Socket.](docs/img/readme-pull-and-loops.de-DE.svg)

→ Oben: [Die Laufzeit](#the-runtime-generated-code-on-two-buffers-per-connection) ·
[Lesen an Ort und Stelle, konstanter Speicher](#read-in-place-constant-memory) ·
MANUAL: [Das Laufzeitmodell](MANUAL.de-DE.md#the-runtime-model-one-buffer-per-direction) ·
[Die Größe des Socketpuffers](MANUAL.de-DE.md#the-socket-buffer-size) · [Threads](MANUAL.de-DE.md#threads-the-receive-loop-and-the-transmit-loop)

<a id="data-packs-types-constants-your-own-metadata"></a>
### Daten: Packs, Typen, Konstanten, Ihre eigenen Metadaten

Die Feldtypen sind:

- jeder numerische C#-Typ außer `decimal`, dazu `bool` und `char`,
- optionale Werte,
- Strings,
- Arrays mit konstanter, fester oder dynamischer Länge,
- `Map` und `Set`,
- mehrdimensionale Arrays,
- `Binary`,
- Packs und Enums,
- benannte Aliasse (`TYPEDEF`),
- vier Zeittypen,
- `longJS` und `ulongJS` für 64-Bit-Werte, die der TypeScript-Typ `number` exakt aufnimmt.

![Was ein Feld auf der Leitung kostet. Sechzehn Karten zeigen eine Art von Wert, seine Deklaration und seine Kosten. Ein bool: 1 Bit. Ein MinMax(-40, 125) short: 1 Byte. Ein fehlendes uint?: 1 Bit. Ein Enum mit drei Werten: 2 Bit. Ein String: eine Varint-Anzahl und 1 bis 3 Byte je UTF-16-Codeeinheit, laut Deklaration höchstens 64 Codeeinheiten. D(32) Binary[]: genau 32 Byte ohne Länge. Eine Liste von höchstens 100 Packs: eine Länge von 1 Byte und die Elemente. Ein Set (oder eine Map) von höchstens 16 Elementen: eine Anzahl und die Elemente. Ein verschachteltes Pack: an Ort und Stelle, ohne ID. Eine von mehreren Alternativen: 1 Bit für jede nicht gesetzte. Ein leeres Ereignis-Pack: nur seine ID. DateTime: 6 Byte. Ein DateTimeDef für 2000 bis 2050 mit Sekundengenauigkeit: 4 Byte. Eine Duration von höchstens 30 000 Schritten zu 19 ms: 2 Byte. Ein Stream: in Chunks durch konstanten Speicher, mit seiner Obergrenze auf beiden Seiten durchgesetzt. Eine Konstante und ein eigenes Attribut: 0 Byte, in jeden Host kompiliert. Orange Badges markieren deklarierte Maxima.](docs/img/readme-type-palette.de-DE.svg)

```csharp
enum Payment { Card, Cash, Voucher }                          // geht als 2-Bit-Code auf die Leitung

class RetentionAttribute : Attribute { public RetentionAttribute(int days) { } }   // Ihre eigenen Metadaten

struct Limits { public const byte MAX_ITEMS = 100; }          // ein Konstantensatz: einkompiliert, nie gesendet

class Item { uint sku; ushort qty; }                          // ein Pack als Feldtyp

[Retention(30)]                                               // wird zur Konstante Retention = 30 von Purchase
class Purchase
{
    [D(Limits.MAX_ITEMS)] Item[,,] items;                     // eine Liste von höchstens 100 Elementen
    Payment                        payment;
    [D(+64)] string                note;                      // höchstens 64 Zeichen
    [D(32)] Binary[]               signature;                 // genau 32 rohe Bytes: keine Länge auf der Leitung
    [D(+16)] Map<string, string>   tags;                      // höchstens 16 Einträge
    DateTime                       placed;                    // 6 Byte
    ulong?                         voucher_id;                // optional: ein Bit, wenn nicht vorhanden

    static string[] PAYMENT_TEXT = { "card", "cash", "voucher" };   // eine Nachschlagetabelle, in jeden Host kompiliert
}

class Shipped { }                                             // ein leeres Pack, das ein Zweig sendet: ein Ereignis, nur seine ID geht auf die Leitung
```

Die Kommas in den Klammern eines Arrays sind keine Formatierung. Sie wählen die Form des Arrays, und `[D(N)]` bedeutet für jede Form
etwas anderes. `+N` begrenzt die Anzahl der Zeichen in einem String oder der Elemente in einem `Set` oder einer `Map`:

| Deklaration | Was sie aufnimmt | Länge auf der Leitung |
|:--|:--|:--|
| `[D(32)] Binary[] hash;` | genau 32 Elemente | nie gesendet |
| `[D(16)] ushort[,] samples;` | höchstens 16 Elemente, die Länge wird beim Erstellen des Felds festgelegt | einmal gesendet |
| `[D(100)] Item[,,] items;` | eine Liste: jeder Wert hat seine eigene Länge, höchstens 100 | mit jedem Wert gesendet |
| `[D(+64)] string note;` · `[D(+16)] Set<int> ids;` | höchstens 64 Zeichen · höchstens 16 Elemente | gesendet |

Jeder String und jede Sammlung hat ein Maximum. Es ist 255, wenn das zugehörige `[D(...)]` keinen anderen Wert festlegt. Konstanten und
Tabellen `static` werden in jeden Host kompiliert und nie gesendet. Eine eigene Attributklasse wird zu Konstanten der Entität, die sie
markiert.

→ MANUAL: [Packs](MANUAL.de-DE.md#packs) · [Die Feldtypen im Überblick](MANUAL.de-DE.md#the-field-types-at-a-glance) ·
[Alternativen: genau eine von mehreren](MANUAL.de-DE.md#alternatives-exactly-one-of-several) · [Zeittypen](MANUAL.de-DE.md#time-types) ·
[Grenzen von Sammlungen](MANUAL.de-DE.md#collection-limits-_defaultmaxlengthof) · [Konstanten und Enums](MANUAL.de-DE.md#constants-and-enums) ·
[Eigene Attribute](MANUAL.de-DE.md#custom-attributes)

<a id="designed-bytes-encodings-that-follow-your-declarations"></a>
### Entworfene Bytes: Kodierungen, die Ihren Deklarationen folgen

Die Form eines Felds auf der Leitung folgt seiner Deklaration, nicht seinem C#-Typ:

- `[MinMax]` wählt die Breite aus der Spanne des Bereichs:
  - eine Spanne unter 128 ist ein Bitfeld, das mit den anderen kleinen Werten des Packs geteilt wird,
  - eine Spanne bis 255 ist ein Byte,
  - eine größere Spanne nimmt genau die Bytes, die sie braucht (auch 3, 5, 6 oder 7 Byte).
- `[A]`, `[V]` und `[X]` bilden einen Varint um eine Untergrenze, eine Obergrenze oder eine Mitte.
- Ein Enum wird als Code gesendet.
- Ein Null-Wert wird als freier Code oder als ein Bit gesendet.
- Ein Pack, dessen Felder in 64 Bit passen, wird zu einer Ganzzahl: ein Value Pack.

Ihr Code bekommt die Konstanten `MIN`, `MAX` und `NULL`. Ein deklarierter Bereich ist eine harte Grenze: Sie können keinen Wert außerhalb
davon senden.

![Ein Feld eines primitiven Typs, dessen Werte von 40 000 000 000 bis 40 000 000 093 reichen, in seinen drei Schichten. Beim exT, dem Typ, den Ihr Code sieht, ist das Feld ein long von 8 Byte. Beim inT, der Speicherung, und beim ioT, der Leitung, ist es 0 bis 93. Der Schritt vom exT zum inT läuft, wenn Ihr Code das Feld berührt, und er macht nur die Speicherung kleiner. Der Schritt vom inT zum ioT läuft bei jedem Senden und Empfangen.](docs/img/value-layers-transform.de-DE.svg)

<details>
<summary>Weitere Bilder</summary>

![Wie ein Enum zu einem Code wird, in drei Zeilen. Das zusammenhängende Enum MID, 1001 bis 1008, wird als Wert minus 1001 gesendet, also ist 1004 die 3 Bit 011. Das dünn besetzte Enum hat LOW = -7, MID = 0 und HIGH = 300. Es wird als Index 0, 1 oder 2 gesendet, in 2 Bit statt 9. Das Flags-Enum B4 = 16, B5 = 32, B6 = 64 wird als seine Maske gesendet, um 4 nach unten verschoben. Zum Beispiel ist B4 oder B6 die 3 Bit 101. Schraffierte Balken zeigen die Breite, die jedes Enum sonst braucht. Diese Breiten sind 32 Bit als int, 9 Bit als Offset von -7 und 7 Bit ohne Verschiebung. Die generierten Zugriffsfunktionen konvertieren in beide Richtungen, also sieht Ihr Code nur die deklarierten Werte.](docs/img/readme-enum-codes.de-DE.svg)

![Das 23-Bit-Value-Pack Progress aus dem eigenen Protokoll von AdHoc. Sechs MinMax-Felder liegen in festen Bit-Slots eines 32-Bit-Trägers, das breiteste zuerst. Auf der Leitung sind die Pack-ID und 3 Byte. Drei Bahnen zeigen auf dieselben Bytes: eine C#-Struktur über einem uint, ein Java-int mit dem Tag @Progress, eine TypeScript-number. Eine Ganzzahl, kein Objekt.](docs/img/dev-07-value-pack-bits.de-DE.svg)

</details>

→ Oben: [Weniger Bytes auf der Leitung](#fewer-bytes-on-the-wire) · [Packs, die fast nichts kosten](#packs-that-cost-almost-nothing) ·
Rezept: [R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
MANUAL: [Wie Werte zu Bytes werden](MANUAL.de-DE.md#how-values-become-bytes) ·
[Die Varint-Attribute](MANUAL.de-DE.md#the-varint-attributes-a-v-and-x) · [Value Packs](MANUAL.de-DE.md#value-packs)

<a id="composing-packs-and-pack-sets-define-once-select-by-rule"></a>
### Packs zusammensetzen und Pack Sets: einmal definieren, per Regel auswählen

**Komposition** baut Packs aus Packs. Ein Feld wird an einer Stelle deklariert, und beliebig viele Packs können es tragen:

| Ziel | Schreiben Sie |
|:--|:--|
| die Felder eines anderen Packs erben | C#-Vererbung, `class Order : Tracing`, oder `_<(...)>` in der Basisliste |
| ein Feld importieren oder entfernen | `/// <see cref="Pack.field"/>+` oder `-` im Dokumentationskommentar des Packs |
| Felder an eine ganze Familie von Packs anhängen | `class Stamp : FieldsInjectInto<...>` |
| Metadaten zwischen der Pack-ID und der Nutzlast hinzufügen | `class Meta : HeaderFor<...>` |

**Pack Sets** wählen Packs nach Name, Gültigkeitsbereich (`@`: alles Verschachtelte), Tag oder Kommentar aus, in einer
einzigen Ausdruckssprache. Jede Regel verwendet diese Sprache: Zweige, RPC, Header, Injektoren, garantierte Zustellung, UDP-Ausnahmen und
Hostkonfiguration. AdHocAgent löst Pack Sets auf, wenn er die Beschreibung liest. Darum bleibt zur Laufzeit kein Pack Set übrig.

![Wie AdHocAgent die Feldliste eines Packs zusammenstellt, in vier Schritten. 1: die eigenen Felder version und note. 2: Die Feldinjektion hängt stamp an. 3: XML-Direktiven im Dokumentationskommentar fügen id hinzu. Sie überspringen ein zweites version, denn das erste Feld mit einem Namen gewinnt. 4: Die Basisliste fügt trace_id hinzu. Die Basisliste ist die C#-Basisklasse, dann die Elemente von _<(A, B)>, mit der Entfernung X<C>. Modify<Pack> aus einem anderen Projekt kann die Liste später ändern. Die endgültige Liste, nach Quelle gefärbt: version, note, stamp, id, trace_id.](docs/img/dev-08-field-composition.de-DE.svg)

```csharp
class Tracing { ulong trace_id; }                             // ein Feld, einmal definiert ...
class Order : Tracing { long id; public class Line { int sku; int qty; } }   // ... hier geerbt

class Stamp : FieldsInjectInto<(Order, @Order)> { uint request_id; }         // an Order und jedes Pack darin angehängt

[SkipDoc(@"⛔")] interface ActiveOnly<SCOPE> { }              // eine Filtervorlage: eine Richtlinie, einmal geschrieben
```

<details>
<summary>Weitere Bilder</summary>

![Eine Auswahlsprache, sieben Verbraucher. Links: die Teile eines Pack-Set-Ausdrucks. Sie sind ein Pack, ein Gültigkeitsbereich mit @ für alles Verschachtelte, _<...> und X<...>, eine benannte Menge und eine Filtervorlage. Eine Filtervorlage passt auf volle Pfade (KeepName, SkipName) oder auf Kommentare und Tags (KeepDoc, SkipDoc). Die Teile verbinden sich als Vereinigung, Schnittmenge und Differenz. Mitte: AdHocAgent löst ActiveOnly<(Order, @Order)> auf, wenn er die Beschreibung liest. Das Ergebnis ist die Liste Order, Order.Line, Order.Cancel. LineV1 mit dem Tag legacy wird herausgefiltert. Rechts: Dieselbe Art von Ausdruck geht an einen Zweig, eine RPC-Methode, HeaderFor und FieldsInjectInto. Sie geht auch an Resumable<HOST, PACKS>, die UDP-Ausnahmeliste und die Implementierungsgruppen eines Hosts. Der generierte Code enthält nur die Listen, die sich ergeben.](docs/img/readme-packset-hub.de-DE.svg)

</details>

→ Rezepte: [R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
[R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
MANUAL: [Packs aus Packs bauen](MANUAL.de-DE.md#building-packs-from-packs) · [Pack-Header](MANUAL.de-DE.md#pack-headers-headerfor) ·
[Pack Sets](MANUAL.de-DE.md#pack-sets) · [Filtervorlagen](MANUAL.de-DE.md#filter-templates-f)

<a id="hosts-generated-objects-or-your-own-structures"></a>
### Hosts: generierte Objekte oder Ihre eigenen Strukturen

Ein Host ist eine Art von Programm, und beliebig viele laufende Programme können Instanzen eines Hosts sein. Für jedes Pack, das ein
Host verarbeitet, wählen Sie, wer die Daten hält:

- **Konkret** (`+`): eine generierte Klasse, die Sie füllen und senden.
- **Abstrakt** (`-`): eine Schnittstelle, die Ihr eigener Typ implementiert. Der Parser ruft für jedes Feld einen Setter auf, wenn die
  Bytes ankommen, und der Serialisierer ruft einen Getter auf, wenn er schreibt. Es gibt kein generiertes Objekt und keine Kopie.

Sie treffen diese Wahl für jeden Host, jede Sprache, jedes Pack oder einzelne Feld. Die Bytes sind in beiden Modi gleich:

![Wer die Daten hält, als Matrix über dem Pack Frame, mit den Spalten Frame, timestamp, channel und samples. Broker in Java, markiert mit --, sendet es: Jede Zelle ist violett, aus den eigenen Objekten des Brokers gelesen. Router in C# empfängt es: Ein gelbes generiertes Objekt speichert Frame, timestamp und channel, aber samples ist lila, beim Eintreffen an Ihren Code übergeben. Dashboard in TypeScript empfängt es: Jede Zelle ist gelb, ein einfaches generiertes Objekt. Unter der Matrix ist ein Streifen von Frame auf der Leitung: Pack-ID, timestamp 8 Byte, channel 4 Byte, Nullbits, samples. Die samples sind eine Länge von 3 Byte und 4 Byte für jedes Element. Eine Klammer über allen drei Zeilen zeigt darauf: dieselben Bytes für jede Zeile. Eine Feldregel gewinnt gegen eine Pack-Regel, und eine Pack-Regel gewinnt gegen den Standardwert des Hosts.](docs/img/readme-impl-matrix.de-DE.svg)

```csharp
/// <see cref='InJAVA'/>--          // der Broker: jedes Pack ist eine Schnittstelle über seinen eigenen Objekten
struct Broker : Host { }

/// <see cref='InTS'/>              // ein neues Dashboard: einfache generierte Objekte
struct Dashboard : Host { }
```

Ein empfangenes abstraktes Pack geht in ein Objekt, das Ihr Code bereitstellt. Bevor das erste solche Pack ankommt, weisen Sie seine
Factory `new_<Pack>` im generierten `_Allocator` zu, denn die Standard-Factory löst eine Ausnahme aus.

Rust, C++, C und Swift haben keinen Garbage Collector. Darum hat `_Allocator` in diesen Sprachen auch `free_<Pack>`. Diese Funktion
nimmt den Speicher zurück, wenn die Arbeit mit dem Pack fertig ist. Sie kann den Speicher freigeben, ihn an eine Arena zurückgeben oder
ihn für das nächste Pack behalten.

<details>
<summary>Weitere Bilder</summary>

![Konkret (+), obere Zeile: Der Empfangspuffer gibt Bytes an den generierten Parser, der ein generiertes Pack-Objekt füllt. Ihr Code liest dieses Objekt. Zum Senden füllt Ihr Code ein generiertes Objekt, und der Serialisierer kopiert es in den Sendepuffer. Abstrakt (-), untere Zeile: Der Parser ruft für jedes Feld einen Setter direkt in Ihre eigenen Strukturen auf, wenn die Bytes ankommen. Der Serialisierer ruft für jedes Feld einen Getter an Ihrem Objekt auf. In keiner Richtung gibt es ein generiertes Objekt. Die Bytes auf der Leitung sind in beiden Modi gleich.](docs/img/dev-10-impl-modes.de-DE.svg)

</details>

→ Oben: [Packs ohne Implementierung](#packs-without-implementation-straight-into-your-own-structures) ·
Rezept: [R15](#r15-ingest-straight-into-your-own-data-structures) ·
MANUAL: [Implementierungsmodifizierer](MANUAL.de-DE.md#implementation-modifiers-who-holds-the-data) ·
[+ oder - wählen](MANUAL.de-DE.md#choosing--or---generated-objects-or-your-own-structures)

<a id="conversations-connections-actors-states-rpc"></a>
### Konversationen: Verbindungen, Actors, Zustände, RPC

Eine Verbindung ist die typisierte Pipe zwischen zwei Hosts. Ein Actor ist eine Konversation auf einer Verbindung, mit seinem eigenen
Zustandsautomaten. Ein Zustand ist eine leere `struct`, deren Zweigattribute zeigen, welche Seite welche Packs senden kann und zu
welchem Zustand jedes Pack führt. Der Code beider Hosts wird aus demselben Zustandsautomaten generiert:

![Eine Verbindung zwischen einem Client und einem Server trägt vier Konversationen, jede auf einer Bahn. Actor0 geht Start, Authorizing, Ready mit Login und Welcome, mit einer Beat-Schleife. Notify ist eine Funktionsgruppe, über die der Server jederzeit Note und Alert sendet. Der RPC ping geht Call, Reply, End mit Ping und Pong. Job ist ein Schwarm von bis zu 8 Instanzpaaren (drei sind gezeigt), jedes mit seiner eigenen Deadline-Uhr. Darunter ist ein Streifen auf der Leitung, auf dem sich die Packs aller vier Konversationen abwechseln, nach Actor gefärbt. Bildunterschrift: Jedes Pack trägt seinen Actor und, bei einem Actor mit Instanzen, seine Instanz. Keine Konversation wartet auf eine andere.](docs/img/readme-conversations.de-DE.svg)

| Sie deklarieren | Was der generierte Code auf beiden Hosts tut |
|:--|:--|
| Zweige an Zuständen | sendet und akzeptiert nur die Packs, die der aktuelle Zustand erlaubt.<br>Ein Handler erhält den Sender des nächsten Zustands, also kann er nur mit Packs antworten, die dieser Zustand zulässt |
| Übergangszweige einer Seite | diese Seite führt den Zustand und ist die einzige Seite, die ihn weiterschalten kann. Darum können die beiden Seiten ihn nie gleichzeitig weiterschalten.<br>Eine 4-Bit-Epoch an den Packs eines Actors mit Instanzen verwirft ein verspätetes Pack aus dem vorherigen Zustand |
| mehrere Actors | unabhängige Konversationen auf einem Socket: eine Dateiübertragung in einem Actor, ein Chat in einem anderen |
| eine RPC-Methode | die Antwort erreicht den Code, der gefragt hat.<br>Mit einem vorgewärmten Pool wird kein Actor-Objekt für jeden Aufruf belegt.<br>Ohne Richtungsmarker kann jede Seite aufrufen, in zwei Actors, die nie kollidieren |
| `MaxActiveInstances` | `1`, `N`, `UNLIMITED` oder Multicast `+N`.<br>An der Grenze gibt `Acquire` `null` zurück.<br>Wenn ein Peer eine Instanz zu viel öffnet, bricht der generierte Code die Verbindung dieses Peers ab |
| `[Deadline]`, `[Idle]` | beenden eine hängende Instanz, und die Verbindung und ihre anderen Actors laufen weiter.<br>`[Idle]` ist eine Lease, die nur vom Peer empfangene Packs erneuern |
| `[Grouped]` | stellt die Instanzen aller Verbindungen in Gruppen, die Ihr Code durchläuft, um ein Ereignis per Fan-out zu verteilen.<br>Beitreten und Verlassen sind O(1), und eine Instanz verlässt ihre Gruppe von selbst, wenn sie endet |
| `[ReceiveTimeout]` an der Verbindung | die Grenze der Strecke: wie lange der Peer auf dem Socket schweigen darf.<br>`Pulse_` hält eine Strecke im Leerlauf am Leben |
| `[TransmitTimeout]`, `[ReceiveTimeout]` an einem Zustand | Grenzen einer Stufe für die ganze Verbindung, gesetzt beim Eintritt in den Zustand.<br>`[ReceiveTimeout]` begrenzt das Warten auf das nächste Pack des Peers.<br>`[TransmitTimeout]` begrenzt das Warten darauf, dass der Peer die geschriebenen Bytes abnimmt |

Eine RPC-Methode ist eine Zeile im Rumpf einer Verbindung. Der Marker im Rückgabetupel nennt die Seite, die fragt, und die andere Seite
antwortet:

```csharp
(L____________, Pong)               ping(Ping req);                        // der linke Host fragt, der rechte antwortet
(____________R, Status)             status(NoArg _);                       // der rechte Host fragt; NoArg ist ein leeres Pack
(L____________, FileData, NotFound) FetchFile((FileName, FileId) query);   // genau eine von zwei Anfragen, eine von zwei Antworten
(Found, Nope)                       lookup(Query q);                       // kein Marker: jede Seite fragt - zwei Actors, lookupL und lookupR
```

<details>
<summary>Weitere Bilder</summary>

![Was auf jedem Host für jede Actor-Art existiert, mit dem Client links und dem Server rechts. Actor0: ein Paar für die ganze Verbindung. Actor einer Funktionsgruppe: ein gemeinsames statisches Objekt für jeden Host, Notify.one, das jede Verbindung bedient. Es gibt keine Instanz für jede Konversation. RPC-Actor: Eine registrierte ping-Instanz wartet beim Aufrufer in Reply, und ein gepoolter, nicht registrierter Kontext liegt beim Antwortenden. Ping trägt die Adresse des Aufrufers, und Pong geht an sie zurück. Schwarm mit Zustand, MaxActiveInstances => 8: die Paare Job #1 bis #3, jedes mit seiner eigenen Adresse. Multicast, +4: Room-Paare und eine Gruppenadresse, die eine Gruppensendung in einem Pack erreicht.](docs/img/dev-13-actor-kinds.de-DE.svg)

![Der Actor Upload (Start, Sending, Review, End) läuft auf beiden Hosts. Das Bild zeigt ihn als Sequenz zwischen einer Lebenslinie des Clients und einer Lebenslinie des Servers. 1: Begin schaltet beide Replikate nach Sending, Epoch 1. 2: ein Verweil-Pack Chunk, und der Zustand bleibt. 3: Der Server, der Sending führt, sendet Done und schaltet nach Review, Epoch 2. Gleichzeitig kreuzt ein Chunk mit der Epoch 1 das Pack Done. Der Server verwirft diesen Chunk beim Eintreffen als veraltet. 4: In Review versucht der Code des Clients, einen Chunk zu senden. Der generierte Code lehnt ihn ab, bevor er hinausgeht, als DISCARDED_BYSTATE. Fußzeile: Nur die führende Seite schaltet einen Zustand weiter, und beide Enden führen einen generierten Automaten aus.](docs/img/readme-state-guard.de-DE.svg)

</details>

→ Oben: [Beide Seiten sprechen](#both-sides-speak-many-conversations-at-once) ·
[Eine Konversation mit Regeln](#a-conversation-with-rules-not-stateless-calls) ·
Rezepte: [R7](#r7-live-dashboards-and-consoles-in-the-browser) · [R8](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
[R14](#r14-protocol-enforced-workflows-no-command-out-of-order) ·
MANUAL: [Actors, Zustände, Zweige](MANUAL.de-DE.md#actors-states-branches) · [RPC-Methoden](MANUAL.de-DE.md#rpc-methods) ·
[Nebenläufigkeitsmodi](MANUAL.de-DE.md#concurrency-modes)

<a id="sessions-that-outlive-sockets-guaranteed-delivery-udp"></a>
### Sitzungen, die Sockets überdauern, garantierte Zustellung, UDP

Eine **Sitzung** ist die lebende Instanz einer Verbindung: ihre Actors, deren Zustände und das, was Ihr Code an sie gehängt hat. Der
Socket trägt die Sitzung nur. Drei Deklarationen machen die Sitzung vom Socket unabhängig:

![Eine Sitzung über zwei Sockets. Auf Socket 1 ist der Actor im Zustand Working, und die Packs 1 bis 5 werden gesendet. Der Socket geht verloren, während die Packs 4 und 5 unterwegs sind. Die Sitzung wartet geparkt bis zu [Resumable(seconds)]. Auf einem neuen Socket 2 meldet sich der Peer an und ruft reclaim(session_id) auf. Derselbe Actor läuft im selben Zustand weiter. Die Packs 4 und 5 werden vor den Packs 6 und 7 aus dem Journal des Senders erneut gesendet. Fußzeile: Auf TCP garantieren Sie die Packs, die nicht verloren gehen dürfen. Auf UDP ist jedes Pack garantiert, und Sie schließen die Packs aus, die verloren gehen dürfen.](docs/img/tldr-session.de-DE.svg)

| Deklaration | Was sie bringt |
|:--|:--|
| `[Resumable(seconds)]` an einer Verbindung oder einem Zustand | ein verlorener Socket **parkt** die Sitzung.<br>Ein Peer, der rechtzeitig zurückkommt und beweist, wer er ist, setzt die Sitzung fort: dieselben Actors in denselben Zuständen |
| `Resumable<HOST, PACKS>` im Rumpf einer Verbindung | die Packs, die `HOST` dort sendet, kommen **einmal und in der richtigen Reihenfolge** an, auch über verlorene Sockets hinweg |
| `[UDP(seconds)]` an einer Verbindung | die Verbindung läuft über UDP, und **jedes** Pack ist in beiden Richtungen garantiert.<br>`[UDP<EXCLUDE_PACKS_SET>(seconds)]` lässt die Packs, die Sie nennen, ohne Garantie |

Die Identität ist Ihre eigene Anmeldung: Der Handler, der den Peer erkennt, ruft `reclaim` oder `identify` auf, und dann sendet die
Laufzeitbibliothek erneut, was verloren gegangen ist. Die drei Zeilen C# stehen in [R4](#r4-a-client-that-never-loses-an-order-or-an-event).

Die Dienst-Packs, die „wo war ich“ sagen, werden für das Projekt generiert, und Sie deklarieren sie nicht. Die Sitzungs-ID ist kein
Geheimnis. Authentifizieren Sie darum den Peer, bevor Sie `reclaim` aufrufen.

<details>
<summary>Weitere Bilder</summary>

![Der Preis von Resumable<Client, (Order, Cancel)>. Auf der Leitung vom Client zum Server gehen die garantierten Packs Order und Cancel (mit G markiert) zwischen gewöhnlichen Packs. Eine Beschriftung sagt: plus 0 Byte im Pack. Unter dem Client behält das Journal eine Kopie jedes garantierten Packs, wenn es hinausgeht, im Speicher und dann in Dateien zu 4 MB. Die Obergrenze ist resumable_megabytes (Standardwert 100). Gewöhnliche Packs gehen nicht ins Journal. Zurück vom Server gibt ein Dienst-Pack Confirm_ (nur die Pack-ID) je 64 KiB garantierter Packs das Journal unterhalb dieses Schritts frei. Nach einem Neuverbinden startet Continue_(position) das erneute Senden.](docs/img/readme-guarantee-cost.de-DE.svg)

![UDP mit jedem Pack garantiert, als Sequenz von einem Client zu einem Server. Datagramm 41 trägt Input 101 und eine Position. Datagramm 42 mit Input 102 und einer Position geht verloren. Datagramm 43 trägt Input 103. Der Empfänger sieht die Lücke an den Datagrammnummern und bittet, ab seiner Position fortzusetzen. Der Sender sendet Input 102 und 103 erneut aus seinem Journal. Die verlorene Position ist in der Menge Volatile: Sie geht nie ins Journal, sie wird nicht erneut gesendet, und die nächste ersetzt sie. Der Code des Empfängers sieht Input 101, 102, 103 einmal und in der richtigen Reihenfolge. Ein Streifen zeigt den Datagramm-Header von 9 Byte: Flags, Verbindungs-ID, Serie, Datagrammnummer.](docs/img/readme-udp-gap-replay.de-DE.svg)

</details>

→ Oben: [Sitzungen und Zustellung, die einen verlorenen Socket überstehen](#sessions-and-delivery-that-survive-a-lost-socket) ·
Rezepte: [R4](#r4-a-client-that-never-loses-an-order-or-an-event) · [R5](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
MANUAL: [Sitzungen, garantierte Zustellung, UDP](MANUAL.de-DE.md#sessions-guaranteed-delivery-udp) ·
[Identität und Zurückholen](MANUAL.de-DE.md#identity-and-reclaim) · [Was die Garantie kostet](MANUAL.de-DE.md#what-the-guarantee-costs)

<a id="fan-out-and-broadcast-one-pack-many-connections"></a>
### Fan-out und Broadcast: ein Pack, viele Verbindungen

Um dasselbe Pack an Hunderte von Peers zu senden, brauchen Sie keine Kopie je Peer und keine zweite Kodierung. `send` legt eine
Referenz auf das Pack in die Warteschlange jeder Verbindung. Jeder Sender schreibt das Pack aus dem Objekt, mit seinem eigenen Cursor.

Ein Host kann auch weitersenden, was er empfängt. Er erfasst die Bytes eines eingehenden Packs, während er das Pack dekodiert
(`Connection.Receiver.BytesCopy`). Dann gibt er diese eine Erfassung an jeden Abonnenten (`Connection.Transmitter.Broadcaster`).
Dadurch wird das Pack einmal dekodiert und nie wieder kodiert.

→ Rezepte: [R20](#r20-one-pack-many-recipients-no-copies) · [R21](#r21-receive-store-and-broadcast-in-one-pass) ·
MANUAL: [Ein Pack an viele Verbindungen](MANUAL.de-DE.md#one-pack-to-many-connections)

<a id="serial-links-framing-that-recovers-after-a-damaged-byte"></a>
### Serielle Strecken: Framing, das sich nach einem beschädigten Byte erholt

`Connection.Receiver.Framing` und `Connection.Transmitter.Framing` legen jedes Pack in einen Frame. Ein Frame hat die Marke `0xFF`,
die Bytes des Packs und eine CRC-32C von 4 Byte. Die COBS-Kodierung entfernt jedes `0xFF` aus den Bytes des Frames. Dadurch
überträgt ein UART, ein RS-485-Bus oder ein Funkmodem dasselbe Protokoll wie TCP.

Der Empfänger dispatcht ein Pack nur, wenn seine CRC korrekt ist. Nach einem beschädigten Byte springt der Empfänger zur nächsten
Marke, und der Fehler kostet nur dieses eine Pack. Framing gibt es in den Laufzeitbibliotheken von C#, Java, Rust, Go, C++, C,
Swift und Dart. Ein Python-Host nutzt das Framing seines C-Teils. TypeScript hat kein Framing, weil es über TCP und WebSocket
arbeitet.

→ Rezept: [R22](#r22-serial-links-that-recover-after-a-damaged-byte) ·
MANUAL: [Serielle Strecken und schnelle Wiederherstellung: Framing](MANUAL.de-DE.md#serial-links-and-fast-recovery-framing)

<a id="streams-any-size-through-fixed-buffers"></a>
### Streams: jede Größe durch feste Puffer

Ein Feld vom Typ `Stream` oder `File` fügt eine Durchleitung hinzu. Die Laufzeitbibliothek liest Ihre Quelle direkt in den
Sendepuffer und schreibt die empfangenen Bytes direkt in Ihre Senke. Dadurch nutzt ein Gigabyte dieselben zwei Puffer wie ein
Status-Pack:

- `Stream` braucht die Gesamtlänge nicht vor dem Start und kann endlos sein. Er kostet 2 Byte je Chunk.
- `File` sendet zuerst eine Länge.
- `[S(N)]` setzt eine Obergrenze für beide, auf beiden Seiten.

Das Framing allein zeigt das Ende eines Streams in Chunks, und Relays und Trims bauen auf dieser Eigenschaft auf. Eine
Durchleitung kann nicht in einer Sammlung sein. Eine Quelle, deren `Read` wartet, hält die Sendeschleife ihrer Verbindung an.

![Byte-Layouts der Framings der Durchleitungen. Stream: Längen von 2 Byte in Little-Endian, auf jede folgen bis zu 65 534 Datenbytes, abgeschlossen durch 0x0000 oder verworfen durch 0xFFFF (ABORT). Die Gesamtlänge ist vor dem Start nicht bekannt, und der Stream kann unterbrochen werden. File: eine Gesamtlänge als Varint, dann genau so viele Bytes, vor dem ersten Datenbyte gegen S(N) geprüft. Die Gesamtlänge ist notwendig, und die Datei kann nicht unterbrochen werden. Ein getrimmtes Pack geht in Chunks wie ein Stream, aber es kann nicht unterbrochen werden. Ein getrimmter String nutzt das Layout von File mit UTF-8-Bytes.](docs/img/dev-15-conduit-framing.de-DE.svg)

<details>
<summary>Weitere Bilder</summary>

![Ein Archiv beliebiger Größe geht mit konstantem Speicher von Datenträger zu Datenträger, wie wenn AdHocAgent generierten Code empfängt. Sender: Jede Datei wird in Blöcken vom Datenträger gelesen, Eintrag für Eintrag. Die Zstd-Stufe des Flows SrcZip mit ihrem festen Zwischenpuffer komprimiert die Blöcke, während sie in einen festen Sendepuffer gehen. Sie gehen als Chunks mit vorangestellter Länge auf die Leitung, abgeschlossen durch 0x0000. Empfänger: ein fester Empfangspuffer, inverses Zstd und ein wieder bereitgemachter FileEntry (ein Pfad und ein Stream). Die Senke des Streams, ein FileStream, schreibt jeden Eintrag auf den Datenträger. Zwischen den beiden Seiten ist ein Diagramm. Der Speicher, den jede Seite hält (Puffer und Codec-Kontexte), bleibt flach, während die Archivgröße ohne Grenze steigt. Beschriftung: FileEntry ist ein Pfad und ein Stream mit [S(0x5_000_000)], bis zu 80 MiB je Eintrag und 65 535 Einträge. Die Obergrenze wird auf beiden Seiten geprüft.](docs/img/readme-archive-stream.de-DE.svg)

![Schichtenstapel des Streamings in AdHoc, von Ihren Daten bis zum Socket. Pack-Felder: konkret oder abstrakt je Host, Sprache, Pack und Feld. Durchleitungen Stream und File, mit einer Obergrenze durch S(N). Transformationsketten, die die serialisierten Bytes eines Felds, eines Packs oder einer Verbindung umhüllen. Trims, die eine Kette in einer Tiefe für einen Endpunkt schneiden. Verbindungen: Eine Kette auf Connects umhüllt einen Hop, und VirtuallyConnects mit einem Relay trägt eine Konversation Ende-zu-Ende. Unten: ein wiederverwendbarer Socketpuffer je Richtung, mit fester Größe für jede Nutzlast.](docs/img/dev-15-streaming-layers.de-DE.svg)

</details>

→ Oben: [Streams statt ganzer Bodys](#streams-instead-of-whole-bodies) ·
Rezepte: [R10](#r10-files-media-and-ota-updates-of-any-size-resumable) · [R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command) ·
MANUAL: [Streams](MANUAL.de-DE.md#streams) · [Die Größenobergrenze `[S(N)]`](MANUAL.de-DE.md#the-size-cap-of-a-conduit---sn) ·
[Binary, File oder Stream](MANUAL.de-DE.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes)

<a id="transform-chains-compression-and-encryption-as-attributes"></a>
### Transformationsketten: Komprimierung und Verschlüsselung als Attribute

Eine Kette ist eine Liste von Stufen von Bytes zu Bytes, als Attribute in der Reihenfolge des Datenflusses geschrieben.
`[Zstd, ChaCha20]` komprimiert und verschlüsselt dann, und der Empfänger führt die inversen Stufen in umgekehrter Reihenfolge aus.
Das Ziel behält seinen Typ.

Sie können eine Kette auf ein Feld, ein Pack, eine Verbindung oder Ende-zu-Ende auf eine virtuelle Verbindung setzen. Eine Kette
kann auch Ihre eigenen Stufen enthalten. Wenn Sie eine Kette an mehreren Stellen verwenden, geben Sie ihr einmal einen Namen, als
**Flow**:

```csharp
[Zstd(6), ChaCha20]
public class CipherAndFastCompress : StreamFlowAttribute { }   // der Flow: ein Name für die Kette

class Orders {
    [CipherAndFastCompress] Order payload;   // weiterhin ein Order: Blatt → Zstd(6) → ChaCha20 → Leitung
}
```

Wenn gespeicherte Daten von einem Flow abhängen, ist der Flow ein Format: Ändern Sie ihn nicht, sondern deklarieren Sie daneben
einen neuen Flow. Standardmäßig entfernt AdHocAgent `[Zstd]` von Packs, die nicht länger als 1024 Byte sein können.

`[ChaCha20]` verbirgt die Daten, authentifiziert sie aber nicht. `[Noise]` an einer Verbindung gibt ihr einen verschlüsselten,
authentifizierten Transport: einen Noise-Handshake, dann ChaCha20-Poly1305 auf jedem Record.

![Eine Attributzeile, [Zstd(6), ChaCha20] Order secured;, erklärt. Zstd(6) ist die Komprimierung, näher an den Daten. ChaCha20 ist die Chiffre, näher an der Leitung. Zeile Senden: das typisierte Order, serialisiert, durch Zstd(6), dann ChaCha20, dann Framing in Chunks, auf die Leitung. Zeile Empfangen, von rechts nach links: Frames zerlegen, inverses ChaCha20, inverses Zstd, Parsen und wieder das typisierte Order. Ein Badge je Sprache zeigt, dass dieselbe Kette für jede Sprache generiert wird, ohne Codec-Code zum Schreiben. Die Sprachen sind C++, Rust, C#, Java, Go, Swift, C, Dart, Python und TypeScript. Fußzeile: Zstd ist verlustfrei. ChaCha20 verbirgt die Bytes, erkennt aber keine Manipulation. Eine Kette auf einem Pack, das nicht länger als 1024 Byte sein kann, verliert ihre Zstd-Stufe automatisch. Eine Kette auf einem Feld bleibt wie geschrieben.](docs/img/readme-chain-line.de-DE.svg)

<details>
<summary>Weitere Bilder</summary>

![Vier Stellen, an denen eine Kette Bytes umhüllen kann. Auf einem Feld oder einem Pack: Die Stufen umhüllen einen Wert im Stream von Host A zu Host B. Auf jedem physischen Connects: Device zu Gateway und Gateway zu Cloud führen jeweils ihre eigene Kette aus. Dadurch hält das Gateway beide Schlüssel und sieht Klartext. Auf VirtuallyConnects<Device, Cloud, Broker>: Die Kette läuft nur an den zwei Endpunkten, und das Relay Broker leitet versiegelte Chunks ohne Schema und ohne Schlüssel weiter. Auf einer Verbindung mit [UDP] oder Resumable: Die Kette wird auf jedes Pack angewendet, mit 12 Klartext-Bytes aus Schlüssel-ID und Sequenz davor.](docs/img/dev-16-chain-scope.de-DE.svg)

</details>

→ Oben: [der Shop ganz oben](#adhoc) · [Mittlere Schichten, die tragen, was sie nicht lesen können](#middle-tiers-that-carry-what-they-cannot-read) ·
Rezept: [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
MANUAL: [Transformationsketten](MANUAL.de-DE.md#transform-chains) · [Was die integrierten Stufen garantieren](MANUAL.de-DE.md#what-the-built-in-stages-guarantee) ·
[Schlüssel einer Chiffre](MANUAL.de-DE.md#keys-of-a-cipher)

<a id="trims-stores-that-keep-bytes-they-never-parse"></a>
### Trims: Datenspeicher, die Bytes halten, die sie nie parsen

Ein Trim lässt einen Abschnitt einer Verbindung eine Nutzlast als rohe Bytes halten. Das Framing zeigt, wo die Nutzlast endet.
Deshalb kann eine Seite das Ende finden und muss die Nutzlast nicht parsen:

![Ein Trim benennt einen Abschnitt: einen sendenden Host über eine Verbindung. Auf dem Abschnitt IfSendingFrom<Camera, CameraToRecorder>, markiert mit ToStream, hält die Camera einen typisierten Snapshot, und der Recorder hält rohe Bytes. Auf dem Abschnitt IfSendingFrom<Recorder, RecorderToViewer>, markiert mit FromStream, hält der Recorder rohe Bytes, und der Viewer hält einen typisierten Snapshot. Die umgekehrten Abschnitte sind nicht benannt und tragen an beiden Enden typisierte Snapshots. Auf jedem Abschnitt gehen dieselben Bytes. Der Recorder speichert Bytes und spielt sie wieder ab, ohne sie je zu parsen. Ein getrimmter String geht auf seinem geschnittenen Abschnitt als UTF-8.](docs/img/dev-17-trim-legs.de-DE.svg)

| Trim | Auf dem Abschnitt, den `E` benennt |
|:--|:--|
| `[ToStream<E>]` | Der Sender serialisiert einen typisierten Wert, und der Empfänger nimmt rohe Bytes. |
| `[FromStream<E>]` | Der Sender liefert rohe Bytes (vom Datenträger, aus einer Datenbank), und der Empfänger erhält einen typisierten Wert. |
| `[Stream<To, From>]` | Beides, in einer Tiefe: Was ein Datenspeicher empfängt, ist byteidentisch mit dem, was er wiedergibt. |

Sie können den Trim zwischen die Stufen einer Kette schreiben. Dann markiert der Trim die Tiefe, bis zu der die Bytes ausgepackt
werden. Zum Beispiel kann ein Broker komprimierte Bytes halten, die er nie dekomprimiert. Der Datenspeicher braucht kein Schema, und
Sie bauen ihn nicht neu, wenn sich die Nutzlast ändert. Die Leitung ist auf jedem Abschnitt dieselbe.

<details>
<summary>Weitere Bilder</summary>

![Die Position der Trim-Markierung entscheidet, was der Datenspeicher ausführt, für drei Ketten, gelesen vom Blatt bis zur Leitung. Schnittpunkt am Blatt, [Stream<To,From>, Zstd, ChaCha20]: Der Datenspeicher hält das einfache serialisierte Pack und führt inverses ChaCha20 und inverses Zstd aus. Er hält den Schlüssel und beide Stufen. Schnittpunkt zwischen den Stufen, [Zstd, Stream<To,From>, ChaCha20]: Der Datenspeicher hält den komprimierten Blob, führt nur inverses ChaCha20 aus und hält den Schlüssel. Schnittpunkt an der Leitung, [Zstd, ToStream<E>], das eigene Project.source von AdHoc: Der Datenspeicher hält die Bytes auf der Leitung, führt nichts aus und hält nichts. Fußzeile: Jeder andere Abschnitt führt die ganze Kette aus. Halten Sie das integrierte ChaCha20 rechts von einem Schnittpunkt, dessen Bytes wiedergegeben werden.](docs/img/dev-17-trim-depth.de-DE.svg)

</details>

→ Rezepte: [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read) · [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
MANUAL: [Trims](MANUAL.de-DE.md#trims) · [Die drei Trims](MANUAL.de-DE.md#the-three-trims-and-who-holds-what) ·
[Die Tiefe entscheidet, was der Datenspeicher ausführen muss](MANUAL.de-DE.md#the-depth-decides-what-the-store-must-run)

<a id="virtual-connections-and-relays-middle-tiers-that-cannot-read"></a>
### Virtuelle Verbindungen und Relays: mittlere Schichten, die nicht lesen können

`VirtuallyConnects<L, R, PATH>` verbindet zwei Hosts, die keine direkte Verbindung haben. Die zwei Hosts nutzen Packs, Actors und
RPC, als hätten sie eine direkte Verbindung. Ihre Bytes gehen über physische Verbindungen, durch die Relay-Hosts auf `PATH`.

Ein generiertes **Relay** leitet jeden Tunnel mit konstantem Speicher und ohne Schema weiter. Mit einer Ende-zu-Ende-Kette hat das
Relay auch keine Schlüssel. Bis zu `MaxTunnels` Tunnel (standardmäßig 256) teilen sich eine physische Verbindung, und AdHocAgent
findet die Route. `[ChaCha20]` hindert ein Relay daran, die Daten zu lesen, aber nicht daran, sie zu ändern.

![Ein Viewer im Browser, in TypeScript, und ein Server in Java, verbunden durch einen gestrichelten Bogen: VirtuallyConnects<Viewer, Server, Hub>. Sie kommunizieren wie direkt verdrahtet: Packs, Actors, Zustandsautomaten, RPC. Die physischen Abschnitte ViewerToHub und HubToServer gehen durch den Hub. Sein generiertes Relay hält kein Schema, keine Schlüssel und eine Speicherregion, dieselbe für 64 Byte oder 1 GB. Auf beiden Abschnitten gehen versiegelte Chunks. [Zstd(6), ChaCha20] läuft am Viewer, und die Umkehrung läuft am Server. Unter dem Hub: Ein Frame ist Wire-ID, tunnel_id, Chunks, mit bis zu 256 Tunneln je Strecke. Fußzeile: Wenn Sie die Packs ändern, bauen Sie den Hub nicht neu. Die Backpressure wirkt Ende-zu-Ende. ABORT beendet einen Tunnel, nicht die Strecke. ChaCha20 hindert das Relay am Lesen, aber nicht am Ändern.](docs/img/readme-virtual-connection.de-DE.svg)

<details>
<summary>Weitere Bilder</summary>

![Eine Entscheidungskarte für den Host in der Mitte, mit vier Zeilen. Relay: Bytes routen und nie lesen. Es hält kein Schema, keine Schlüssel und eine Speicherregion. Vorgehen: VirtuallyConnects<L, R, PATH> mit einem generierten Relay. Trim: eine Nutzlast halten und später wiedergeben. Er hält Bytes in der Tiefe, die Sie wählen, und kein Schema. Vorgehen: ToStream, FromStream, Stream<To, From>. Intelligente mittlere Schicht (Smart middle): einen Stream untersuchen, transformieren, filtern oder per Fan-out verteilen. Sie hält das Schema, einen Spiegelpuffer und einen Slicer je Abonnent. Vorgehen: Sie bauen sie aus der Stream-API. Kaskadierender RPC: einen Aufruf mit einem weiteren Aufruf beantworten. Er hat einen Kontext des Antwortenden und eine Instanz des Aufrufers je Aufruf. Vorgehen: eine RPC-Methode, auf beiden Verbindungen deklariert.](docs/img/readme-middle-roles.de-DE.svg)

</details>

→ Oben: [Virtuelle Verbindungen](#virtual-connections-through-hosts-that-cannot-read) ·
Rezept: [R6](#r6-a-gateway-that-never-needs-a-schema-update) ·
MANUAL: [Virtuelle Verbindungen und Relays](MANUAL.de-DE.md#virtual-connections-and-relays) ·
[Wählen, was die mittlere Schicht tut](MANUAL.de-DE.md#choosing-what-the-middle-tier-does)

<a id="multiplexing-one-port-many-peers-many-generations"></a>
### Multiplexing: ein Port, viele Peers, viele Generationen

Mit `Multiplex<(C1, C2, ...)>` bedient ein Host mehrere seiner Verbindungen auf einem Port. Jeder Socket beginnt mit einem Byte:
der Mux-ID des anwählenden Hosts, einer Zahl, die die Nummerntabelle der Beschreibung für den Host hält. Sie bezahlen dieses Byte
einmal je Socket, nie je Pack. Mit `[Noise]` ist das Byte nicht verschlüsselt: Es geht vor dem Handshake.

Mit einem Multiplexer können Sie Folgendes haben:

- eine Adresse, ein Zertifikat und eine Firewallregel für jede Art von Peer,
- alte und neue Generationen eines Geräts hinter einem Port,
- einen öffentlichen Edge-Server, der eine Verbindung per Tunnel zu einem privaten Backend führt.

Beide Seiten müssen sich einig sein, ob ein Port gemultiplext ist. Ein Multiplex-Port ist TCP oder WebSocket. Generieren Sie alle
Hosts des Ports aus einem Projekt, das den Multiplexer sieht. Jeder Host behält seine Mux-ID, wenn Sie andere Hosts hinzufügen
oder löschen ([Die Mux-ID eines Hosts](MANUAL.de-DE.md#the-mux-id-of-a-host)).

![Vier Peer-Hosts wählen einen Host, Fleet, über einen einzigen Port 443 an. Vehicle mit Firmware 3.x und VehicleLegacy mit Firmware 2.x sind zwei Generationen, zwei Hosts und zwei Verbindungen. Dashboard ist eine Bedienerkonsole, und Service ist ein Diagnosewerkzeug. Hinter dem Port gibt ein TCP/WebSocket-Server jeden Socket an FleetPort. FleetPort liest das erste Byte, die Mux-ID des anwählenden Hosts, und legt den Socket auf eine gepoolte Verbindung Telemetry, TelemetryLegacy, Console oder Diagnostics.](docs/img/multiplex-one-port.de-DE.svg)

<details>
<summary>Weitere Bilder</summary>

![Ein Host, Fleet, auf drei Arten bereitgestellt. Erstens: ein Port und eine Serverinstanz je Verbindung, ohne Multiplexer. Zweitens: ein Multiplex-Port 443, an dem FleetPort das erste Byte liest und Telemetry oder Console auswählt. Drittens: eine Mischung, bei der sich die öffentlichen Vehicle und Dashboard den Port 443 teilen, aber Service den Port 8443 für Diagnostics behält. Nur das Service-LAN kann Diagnostics erreichen.](docs/img/multiplex-shapes.de-DE.svg)

![Der Fall eines Multiplexers mit Relay. Browser und Admin wählen den Port 443 von Edge an und landen auf Console und AdminLink, die Edge selbst bedient. Mobile wählt denselben Port mit dem Byte von Mobile für Query an, eine Verbindung zwischen Mobile und Backend. Edge trägt die Bytes von Query in einem Tunnel über EdgeBackend, seine eine physische Verbindung zum Backend. Nur Edge kann das Backend erreichen.](docs/img/dev-19-mux-relayed.de-DE.svg)

</details>

→ Oben: [Routing, einmal je Socket bezahlt](#routing-paid-once-per-socket) ·
Rezepte: [R2](#r2-versioning-without-version-fields) · [R3](#r3-one-public-port-for-many-services) ·
[R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
MANUAL: [Multiplexing](MANUAL.de-DE.md#multiplexing) · [Einen Multiplex-Port verdrahten](MANUAL.de-DE.md#wiring-a-multiplexed-port)

<a id="identity-numbers-instead-of-field-tags"></a>
### Identität: Nummern statt Feld-Tags

Jede Entität (das Projekt, Hosts, Verbindungen, Actors, Zustände, Zweige und Packs) erhält eine Nummer, wenn AdHocAgent sie zum
ersten Mal findet. AdHocAgent hält diese Nummern in zwei **Nummerntabellen** am Anfang Ihrer Datei.

Sie können mit Ihrer IDE ein Pack umbenennen oder einen Host verschieben. Die Wire-ID, das Byte eines Hosts auf einem Multiplex-Port und die
Regionen mit Ihrem Code bleiben gleich. Es gibt keine Feld-Tags, die Sie vergeben oder stilllegen müssen, weil ein Feld an seinem Platz im Pack erkannt wird.
Deshalb erzeugen Sie ein anderes Pack, wenn Sie zwei Felder desselben Typs vertauschen.

- ✓ Benennen Sie mit dem Umbenennungsbefehl der IDE um. Er benennt auch die Referenz in der Tabellenzeile um.
- ✗ Benennen Sie von Hand um. Dann stoppt der nächste Lauf von AdHocAgent, bis Sie die Tabellenzeile korrigieren.
- ✗ Ändern Sie die Nummern oder die kurzen Marken wie `/*Ā*/` nach Zweigattributen. Sie gehören AdHocAgent. Nur der Text nach den
  Nummern eines Packs gehört Ihnen: seine Tags. Zweige können Packs nach diesen Tags auswählen. Auch die Mux-ID nach der Nummer
  eines Hosts gehört Ihnen: AdHocAgent vergibt sie einmal und ändert sie nie ([Die Mux-ID eines Hosts](MANUAL.de-DE.md#the-mux-id-of-a-host)).

![Zwei Spalten. Die linke Spalte mit dem Titel „nummeriert: Identität“ listet Projekt, Host, Verbindung, Actor, Zustand, Zweig und Pack auf. Jedes hat ein kleines Nummern-Badge. Ein Hinweis sagt: Wenn Sie diese Deklarationen umbenennen, verschieben oder neu anordnen, ändert sich nichts. Pfeile gehen von den Badges zu dem, wofür die Nummer der Schlüssel ist. Das sind das Byte eines Hosts auf einem Multiplex-Port, die benutzerdefinierten Coderegionen in generierten Dateien und die Wire-ID eines Packs. Die rechte Spalte mit dem Titel „positionell: Reihenfolge“ zeigt das Pack PositionV2 mit den Feldern float lat und float lon. Ein Pfeil geht zu einem Streifen von Bytes auf der Leitung in derselben Reihenfolge: id, lat, lon. Mit den zwei vertauschten Feldern lautet der Streifen id, lon, lat, markiert als ein anderes Pack auf der Leitung.](docs/img/dev-20-identity-vs-order.de-DE.svg)

→ MANUAL: [Nummerntabellen](MANUAL.de-DE.md#numbers-tables) ·
[Identität in einer Tabelle, Position in einem Pack](MANUAL.de-DE.md#identity-in-a-table-position-in-a-pack) ·
[Fallen bei den Nummerntabellen](MANUAL.de-DE.md#pitfalls-of-the-numbers-tables)

<a id="evolution-a-new-generation-is-a-new-host"></a>
### Weiterentwicklung: Eine neue Generation ist ein neuer Host

AdHoc ändert ein Pack nicht an Ort und Stelle, um eine neue Version davon zu erstellen. Eine Generation, die bereitgestellt ist und
nicht aktualisiert werden kann, ist **eingefroren**. Die nächste Generation ist ein neuer Host mit seiner eigenen Verbindung,
deklariert neben der eingefrorenen. Ein Multiplexer legt beide auf einen Port.

Es gibt keine Versionsfelder und keine Versionszweige. Die Verbindung oder das erste Byte auf einem gemeinsamen Port sagt einem
Handler, mit welcher Generation er kommuniziert. Um eine Generation stillzulegen, löschen Sie sie. Dieser Ansatz passt zu Peers, die
Sie auflisten können, nicht zu einem offenen Ökosystem.

![Zwei Spalten in einer Beschreibung. Links ist die eingefrorene Generation: Host VehicleLegacy mit Mux-ID 1, Verbindung TelemetryLegacy und Pack PositionV2. Sie hat ein Schloss und den Hinweis „bereitgestellt, nie geändert: Eine Änderung hier erreicht Geräte im Feld“. Rechts ist die freie Generation: Host Vehicle mit Mux-ID 2, Verbindung Telemetry und die Packs Position und Alarm. Ihr Hinweis ist „frei änderbar: Felder hinzufügen, Typen ändern, Zustände hinzufügen“. Beide Verbindungen enden am Backend-Host Fleet. Dort liest ein Port mit dem Multiplexer FleetPort das erste Byte jedes Sockets und gibt den Socket an TelemetryLegacy oder Telemetry. Ein gestrichelter Rahmen um die eingefrorene Spalte hat die Beschriftung „AdHocAgent .cs~ darf VehicleLegacy nicht auflisten“.](docs/img/dev-21-generations.de-DE.svg)

<details>
<summary>Weitere Bilder</summary>

![Welche Änderungen die Leitung ändern, in zwei Spalten. Darüber sagt eine Zeile: Ein Pack auf der Leitung ist die Wire-ID und die Felder in Deklarationsreihenfolge. Die Zeile sagt auch, dass Entitäten Nummern haben und Felder Plätze. Links, in Grün: Die Leitung bleibt gleich, und alte und neue Peers verstehen einander weiterhin. Diese Änderungen sind: ein Pack, einen Host, eine Verbindung, einen Actor oder einen Zustand in der IDE umbenennen. Ein Feld umbenennen und seinen Typ und Platz behalten. Deklarationen in der Datei neu anordnen. Einen Kommentar ändern, der keinen Host erreicht. Ein benutzerdefiniertes Attribut ändern, das zu einer Konstante im Code wird. Einem Host eine Sprache hinzufügen. Ein primitives Feld über einen String hinweg verschieben, was beide Sequenzen unverändert lässt. Rechts, in Orange: Die Leitung ändert sich, also generieren Sie beide Enden neu und stellen Sie sie zusammen bereit. Diese Änderungen sind: ein Feld an einer beliebigen Position hinzufügen oder entfernen. Den Typ, den Bereich oder die Kodierung eines Felds ändern. Zwei Felder einer Sequenz vertauschen, zum Beispiel lat und lon. Jede dieser drei Änderungen erzeugt ein anderes Pack. Die Transformationskette eines Packs ändern: andere Bytes. Ein Zweig beginnt, ein Pack zu senden, oder sendet es nicht mehr: andere Wire-IDs. Ein Enum oder einen Konstantensatz ändern: andere Werte. Die Zustände oder Zweige einer Verbindung ändern: ein anderer Ablauf. Ein blauer Streifen unten: AdHocAgent .\FleetProtocol.cs~ listet jeden Host auf, den eine Änderung erreicht, bevor etwas generiert wird. Neben einem Vorhängeschloss: Eine eingefrorene Generation darf nicht in der Liste sein.](docs/img/readme-edit-impact.de-DE.svg)

</details>

→ Rezept: [R2](#r2-versioning-without-version-fields) · MANUAL: [Ein Protokoll weiterentwickeln](MANUAL.de-DE.md#evolving-a-protocol) ·
[Was die Bytes auf der Leitung ändert und was nicht](MANUAL.de-DE.md#what-changes-the-wire-and-what-does-not) ·
[Eine neue Generation ist ein neuer Host](MANUAL.de-DE.md#a-new-generation-is-a-new-host)

<a id="impact-report-which-hosts-an-edit-reaches"></a>
### Auswirkungsbericht: welche Hosts eine Änderung erreicht

`AdHocAgent .\MyProtocol.cs~` vergleicht die Beschreibung mit ihrer vorherigen Version. Standardmäßig ist die vorherige Version die,
die die letzte Bereitstellung gespeichert hat. Der Befehl schreibt eine HTML-Seite, die zeigt, welche Hosts aktualisiert werden
müssen und warum. Er findet Umbenennungen über die Nummerntabellen und läuft auf Ihrem Rechner, ohne Hochladen und ohne flüchtige
UUID.

Die Seite enthält dieselbe Antwort auch als eine Zeile JSON. Dadurch kann eine Pipeline den Build fehlschlagen lassen, wenn eine
Änderung eine eingefrorene Generation betrifft:

![Ablauf von links nach rechts. Es gibt zwei Beschreibungskästen. Der erste ist „aktuell: FleetProtocol.cs mit seinen Importen“. Der zweite ist „vorherig: eine Datei, ein Ordner oder der Ordner .description der neuesten abweichenden Sicherung der Bereitstellung“. Beide gehen in einen Kasten: „AdHocAgent .cs~: der Parser der Aufgabe .cs, lokal, nichts hochgeladen, keine Datei wird geschrieben, keine UUID nötig“. Daraus kommen zwei Ausgaben. Ein Konsolenkasten listet „have to be updated (3): Fleet, Vehicle, VehicleLegacy“. Ein Seitenkasten „FleetProtocol.changes.html“ hat vier Kacheln mit den Beschriftungen update, new, removed, not reached, und eingeklappte Abschnitte. Unten im Seitenkasten ist ein verborgener Streifen mit der Beschriftung „script id adhoc-impact: eine Zeile JSON“. Ein Pfeil geht davon zu einem Kasten „CI-Skript: jq / ConvertFrom-Json, fehlschlagen, wenn ein eingefrorener Host in update oder removed ist“.](docs/img/dev-21-impact-report.de-DE.svg)

```shell
AdHocAgent ./FleetProtocol.cs~ > impact.log    # umgeleitet: kein Browser
grep -o '<script type="application/json" id="adhoc-impact">.*</script>' FleetProtocol.changes.html \
  | sed 's/<[^>]*>//g' > impact.json
jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json \
  || { echo "the frozen generation VehicleLegacy is reached"; exit 1; }
```

→ MANUAL: [Der Auswirkungsbericht .cs~](MANUAL.de-DE.md#the-cs-impact-report) ·
[Eine eingefrorene Generation in einer Pipeline schützen](MANUAL.de-DE.md#guarding-a-frozen-generation-in-a-pipeline)

<a id="reuse-extend-import-modify"></a>
### Wiederverwendung: erweitern, importieren, modifizieren

Eine Beschreibung kann eine andere Beschreibung als ihre Basis nutzen, ohne eine Kopie davon. Die Basis kann eine gemeinsame
Bibliothek von Packs sein, das Protokoll eines Herstellers oder das öffentliche Protokoll Ihres eigenen Dienstes:

![Ein Bibliotheksprojekt und ein Projekt, das es erweitert. Unten ist interface Library in Library.cs, die Beschreibung eines anderen, deren Deklarationen nicht geändert werden. Sie hat die Hosts Server mit Nummer 0 und Client mit Nummer 1 und die Verbindung Link. Ihre Packs sind Hello id 0, Stamp id 1, Info id 2 und Trace, markiert mit Zstd. Ein dicker blauer Pfeil geht nach oben, beschriftet mit „erweitert: alles kommt herein“ (Hosts, Verbindungen, Packs, Enums, mit ihren Nummern und Wire-IDs). Er geht zu interface MyProject : Library in MyProject.cs, als Ihres dargestellt. MyProject hat einen neuen Host Metrics mit Nummer 0 in seinem eigenen Projekt und ein neues Pack Sample mit id 2. Es hat auch eine neue Verbindung ServerToMetrics von Server zu Metrics und zwei Modifikatoren. Die Modifikatoren sind TraceCut : Modify<Trace> mit entferntem hops und TraceChain : Modify<Trace> mit Zstd(9). Gestrichelte Pfeile mit der Beschriftung „Modify<> ändert an Ort und Stelle“ gehen von den zwei Modifikatoren nach rechts, zum zusammengesetzten Projekt, wie es generiert wird. Es hat die Hosts Server, Client und Metrics und die Verbindungen Link und ServerToMetrics. Seine Packs sind Hello 0, Stamp 1, Info 2 und Sample 2, die neuen in Grün. Trace hat nur das Feld origin, hops ist durchgestrichen. Trace wird für jeden Host mit Zstd(9) komprimiert, auch für Client und Server von Library. Darunter: Felder werden zusammengeführt, Attribute werden ersetzt, und die oberste Schicht gewinnt. AdHocAgent schreibt jede Ersetzung ins Log, von Zstd zu Zstd(9). Unten entlang sind drei Badges. „: Library“ erweitert ein ganzes Projekt. „_<X>“ importiert eine Verbindung oder verteilt ein Enum oder einen Konstantensatz. „Modify<T>“ ändert ein importiertes Pack, Enum, einen Konstantensatz oder Host.](docs/img/readme-reuse.de-DE.svg)

| Mechanismus | Deklariert als | Was er tut |
|:--|:--|:--|
| ein Projekt **erweitern** | `interface MyProject : Library` | übernimmt jeden Host, jede Verbindung, jeden Multiplexer, jedes Pack, jedes Enum und jeden Konstantensatz von `Library` und von den Projekten, die es erweitert |
| eine Deklaration **importieren** | `_<...>` in der Basisliste des Projekts | fügt eine Verbindung hinzu oder verteilt ein Enum oder einen Konstantensatz an jeden Host |
| eine importierte Deklaration **modifizieren** | `class M : Modify<Target> { }` | ändert die Felder eines Packs und ersetzt seine Attribute<br>entfernt Member eines Enums oder eines Konstantensatzes<br>fügt einem Host Sprachen hinzu<br>fügt einer Verbindung Actors und Zustände hinzu |

Importierte Hosts und Packs behalten ihre Nummern und Wire-IDs. Ihr Projekt nummeriert seine eigenen Hosts ab 0, und Ihre
Packs erhalten die niedrigste freie Wire-ID über den importierten Packs, auf die sie treffen. Der eigene Generatordienst von AdHoc
erweitert [`AdhocProtocol.cs`](AdhocProtocol.cs) auf diese Weise.

→ MANUAL: [Beschreibungen wiederverwenden](MANUAL.de-DE.md#reusing-descriptions) · [Ein Projekt erweitern](MANUAL.de-DE.md#extending-a-project) ·
[Importierte Deklarationen modifizieren: `Modify<>`](MANUAL.de-DE.md#modifying-imported-declarations-modify)

<a id="adhocagent-one-command-line-tool-for-every-task"></a>
### AdHocAgent: ein Befehlszeilenprogramm für jede Aufgabe

![Das erste Argument von AdHocAgent wählt die Aufgabe. Links zeigt eine Terminalspalte sechs Befehlszeilen, jede mit einem Pfeil zu ihrem Ergebnis. AdHocAgent ohne Argumente gibt die Hilfe aus und schreibt die Vorlage MyProtocolDescription.cs. AdHocAgent, gefolgt von Ihrer flüchtigen UUID, speichert PersonalVolatileUUID in AdHocAgent.toml. AdHocAgent .\MyProtocol.cs, in Blau dargestellt, prüft die Beschreibung lokal und lädt sie hoch, und der Code geht in den Empfangsordner und wird bereitgestellt. AdHocAgent .\MyProtocol.cs~ schreibt den Auswirkungsbericht MyProtocol.changes.html und JSON für Skripte. AdHocAgent .\MyProtocol.md stellt den Empfangsordner erneut bereit, nachdem Sie die Routen geändert haben. AdHocAgent .\MyProtocol.cs? startet den AdHoc Observer, interaktive Diagramme unter localhost:4321. Jedes Ergebnis außer dem von .cs hat ein grünes Badge „lokal“. Eine gestrichelte Grenze trennt „Ihr Rechner“ von „Netzwerk“. Die einzigen Linien, die sie kreuzen, verbinden das Ergebnis von .cs mit einem gelben Kasten: dem Generator, einem Clouddienst. Die Beschreibung geht hinaus, und der generierte Code kommt zurück. Nur die Aufgabe .cs kreuzt diese Linie, nach der lokalen Prüfung. Ein Hinweis unten: AdHocAgent MyProtocol.cs akzeptiert den Dateinamen mit oder ohne seinen Ordner. AdHocAgent erkennt eine UUID an ihrer Form und meldet eine fehlende Datei. Ein kleiner Hinweis: ADHOC_PARSE_ONLY=1 in CI prüft einen Pull Request ohne Hochladen.](docs/img/readme-agent-tasks.de-DE.svg)

| Befehl | Aufgabe | Verlässt Ihren Rechner |
|:--|:--|:--|
| `AdHocAgent` | die Hilfe ausgeben und die Vorlage `MyProtocolDescription.cs` schreiben | - |
| `AdHocAgent <your-volatile-uuid>` | Ihre persönliche flüchtige UUID in `AdHocAgent.toml` speichern | - |
| `AdHocAgent .\MyProtocol.cs` | die Beschreibung prüfen, hochladen, den generierten Code empfangen, bereitstellen | **die Beschreibung**, nachdem sie die lokale Prüfung bestanden hat |
| `AdHocAgent .\MyProtocol.cs~` | der [Auswirkungsbericht](#impact-report-which-hosts-an-edit-reaches) | - |
| `AdHocAgent .\MyProtocol.md` | den empfangenen Code erneut bereitstellen, nachdem Sie die Routen geändert haben | - |
| `AdHocAgent .\MyProtocol.cs?` | der [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | - |

In einer Pipeline validiert `ADHOC_PARSE_ONLY=1` eine Beschreibung und lädt sie nicht hoch. `NO_COLOR` entfernt die Farben aus der
Ausgabe.

→ Oben: [Erste Schritte](#getting-started) · MANUAL: [AdHocAgent](MANUAL.de-DE.md#adhocagent) ·
[AdHocAgent in einer Pipeline ausführen](MANUAL.de-DE.md#running-adhocagent-in-a-pipeline) · [UUID](MANUAL.de-DE.md#uuid)

<a id="deployment-routes-smart-merge-backups"></a>
### Bereitstellung: Routen, intelligentes Zusammenführen, Sicherungen

Nach jeder Generierung stellt AdHocAgent den empfangenen Code so bereit, wie es die Anweisungsdatei für die Bereitstellung angibt.
AdHocAgent schreibt diese Markdown-Datei einmal, und dann ändern Sie sie:

- Setzen Sie eine Route an das Ende der Zeile jedes Hosts.
- Setzen Sie `⛔` auf die Hosts, die Sie nicht verwenden.

Ihr Code liegt in **Einfügepunkten** der generierten Dateien, und das **intelligente Zusammenführen** überträgt Ihren Code in jede
neue Version. Wenn eine Region verschwindet, stoppt die Bereitstellung, bevor sie etwas schreibt. Bevor eine Bereitstellung eine
Datei überschreibt oder löscht, erstellt AdHocAgent eine Sicherung davon, mit Wiederherstellungsskripten.

![Die Schleife der Neugenerierung, im Uhrzeigersinn, in fünf nummerierten Stationen. 1: MyProtocol.cs ändern, Ihre Beschreibung. 2: AdHocAgent .\MyProtocol.cs~ zeigt lokal, welche Hosts die Änderung erreicht. 3: AdHocAgent .\MyProtocol.cs prüft und lädt hoch, und der Generator generiert. 4: Bereitstellung: Routen aus MyProtocol.md, Verarbeitungsschritte wie Formatierer, intelligentes Zusammenführen in Ihre Dateien, Sicherung und Wiederherstellungsskripte. 5: Ihr Projekt erstellen und ausführen (gen, lib und Ihr Code), dann zurück zur Änderung. In der Mitte der Schleife ist ein Einfügepunkt einer generierten Datei. Er zeigt #region> Actor, Ihren Code und #endregion>, gefolgt von der Nummer der Entität Āÿÿ und .Actor. Seine Beschriftung sagt, dass die Nummer der Entität der Schlüssel ist. Deshalb übersteht der Einfügepunkt Neugenerierung und Umbenennungen. Ein geänderter generierter Block wird behalten, mit einem TODO-Hinweis, wenn der Generator ihn geändert hat. Eine gestrichelte Linie geht vom Einfügepunkt zum Schritt des intelligenten Zusammenführens. Ein roter Hinweiskasten unter der Station Bereitstellung: Eine Region mit Ihrem Code fehlt in der neuen Datei. Die Bereitstellung stoppt, bevor sie schreibt, und fragt Remove it and go on? (y/N). Ein violetter Hinweiskasten ist mit dem Schritt Sicherung verbunden: der Sicherungsordner MyProtocol_5 mit restore.bat, restore.ps1, restore.sh und .description, der Quellbeschreibung. Eine Legende der Farben: Ihres, lokale Prüfung, Generator, Bereitstellung, Sicherung, Abfrage mit Halt.](docs/img/readme-regenerate-loop.de-DE.svg)

> [!WARNING]
> Leiten Sie jeden Host in einen Ordner, der nur generierten Code enthält, zum Beispiel einen Ordner `protocol` neben Ihrem Quellcode.
> Leiten Sie einen Host nie in das Stammverzeichnis eines Projekts. Ein Zielordner gehört dem Generator. Wenn diese Bereitstellung eine
> Datei nicht schreibt, die eine frühere Bereitstellung in diesen Ordner geschrieben hat, erstellt AdHocAgent eine Sicherung der
> Datei und löscht sie. Bei der ersten Bereitstellung gilt das für jede Datei im Ordner.

<details>
<summary>Wie das intelligente Zusammenführen jeden Block eines Einfügepunkts behandelt</summary>

![Ein Einfügepunkt über eine Bereitstellung hinweg, in drei Spalten: die empfangene Version, Ihre Datei davor, Ihre Datei danach. Ein unberührter generierter Block wird durch die neue Version vom Generator ersetzt. Ein Block, den Sie geändert haben, wird behalten, mit einem Stiftzeichen in seinem Tag. Er erhält auch einen TODO-Hinweis mit der neuen Version vom Generator. Ein Block, den Sie gelöscht haben, kommt nach Ihrem letzten Block zurück. Ein Block, den der Generator entfernt hat und der Ihren Code enthält, bleibt auskommentiert unter einem TODO-Hinweis. Ihre eigenen Zeilen zwischen Blöcken gehen unverändert durch. Darunter: Eine Region, deren id in der empfangenen Datei fehlt, führt zur Abfrage zum verwaisten Code Remove it and go on? (y/N).](docs/img/dev-25-smart-merge.de-DE.svg)

</details>

→ MANUAL: [Bereitstellung und intelligentes Zusammenführen](MANUAL.de-DE.md#deployment-and-smart-merge) · [Intelligentes Zusammenführen](MANUAL.de-DE.md#smart-merge) ·
[Einfügepunkte](MANUAL.de-DE.md#injection-points) · [Automatische Sicherungen und Wiederherstellung](MANUAL.de-DE.md#automated-backups-and-restoration)

<a id="adhoc-observer-the-description-as-live-diagrams"></a>
### AdHoc Observer: die Beschreibung als Live-Diagramme

`AdHocAgent .\MyProtocol.cs?` zeichnet die Beschreibung als interaktive Diagramme in Ihrem Browser unter `http://localhost:4321/`.
Die Diagramme zeigen:

- die Hosts und die Verbindungen zwischen ihnen,
- die Felder jedes Packs,
- den Zustandsautomaten jeder Verbindung.

Das Diagramm folgt Ihren Änderungen, öffnet Ihre IDE an einer Deklaration und behält sein Layout, wenn Sie Entitäten umbenennen.
Der Observer läuft auf Ihrem Rechner: Er lädt nichts hoch und braucht keine flüchtige UUID. Die vollständige Anleitung ist
[OBSERVER.md](OBSERVER.md).

![Der AdHoc Observer bei der Arbeit. Links sind die Beschreibungsdatei MyProtocol.cs mit ihren Importen und der Befehl AdHocAgent .\MyProtocol.cs? mit drei grünen Badges: lokal, nichts hochgeladen, keine UUID. Darunter ein Hinweis: Der Browser empfängt das geparste Modell, dasselbe Pack Project, das der Generator erhält. Ein blauer Doppelpfeil mit der Beschriftung „WebSocket: AdHoc-Packs“ verbindet den Befehl mit einem Browserfenster unter localhost:4321. Ein orangefarbener Pfeil von der Datei zum Browser lautet „speichern → neu zeichnen“, und ein blauer Pfeil zurück zur Datei lautet „in Ihrer IDE öffnen“. Im Fenster ist eine Seitenleiste mit einem Suchfeld, einem einklappbaren Baum aus Hosts, Packs und Verbindungen und einer Schaltfläche Save Diagram. Eine Zeichenfläche zeigt die Hosts Vehicle und VehicleLegacy, generiert in C#, und Fleet, generiert in Java, als Kästen, die ihre Packs auflisten. Die Verbindungen Telemetry und TelemetryLegacy verbinden sie. Ein Popup „Rechtsklick auf eine Verbindung: ihr Zustandsautomat“ zeigt den Zustand Start mit einer Schleife, beschriftet mit „l: Position, Alarm“. Ein Popup „Linksklick auf ein Pack: seine Felder“ listet Position: double lat, double lon, float speed. Es gibt auch einen gelben Sticker „Doppelklick auf den Hintergrund“. Darunter sind drei Hinweiskästen. Erstens: Speichern Sie die Datei, und das Diagramm folgt. Die Seite fragt, AdHocAgent liest die Dateien erneut, und die Seite zeigt Parse-Fehler. Zweitens: zur Quelle springen. Ihre IDE öffnet sich an Zeile und Zeichen, festgelegt durch show_code_exe und show_code_args. Drittens, mit einem Ordnersymbol: Der Ausgabeordner behält das Layout und die Sticker, zugeordnet über die Nummern der Entitäten. Deshalb behalten Umbenennungen das Layout.](docs/img/readme-observer.de-DE.svg)

<details>
<summary>Ein Screenshot des AdHoc Observer</summary>

![Screenshot des AdHoc Observer in einem Browser unter localhost:4321. Er zeigt eine minimale Beschreibung: die Hosts Server, generiert in TypeScript, und Client, generiert in Java, als Kästen dargestellt, verbunden durch ihre Verbindung mit dem Namen Channel. Jeder Host listet die Packs PacketToClient, PacketToServer und SharedPack. Pfeile zeigen, ob der Host das Pack sendet, empfängt oder beides, beschriftet mit „transmittable“, „receivable“ und „transmittable and receivable“. Ein Bereich rechts listet die Packs.](https://github.com/AdHoc-Protocol/AdHoc-protocol/assets/29354319/acc420a1-b2bf-4579-9ee6-5336ad155d4f)

</details>

<a id="roles-and-rights-who-may-use-a-pack-an-actor-an-rpc"></a>
### Rollen und Rechte: wer ein Pack, einen Actor, einen RPC verwenden darf

Eine Rollenfamilie ist ein Enum mit `[Role]`:

- `Editor = Viewer` steht über `Viewer`.
- `Auditor = Viewer - Editor` wird nie zusammen mit `Editor` vergeben.
- `Writers = Editor | Admin` ist eine benannte Menge.

Sie schreiben Rechte an zwei Stellen:

- an die Rollen: `[Can<Pack Set>]`,
- an das, was die Rechte schützen: `[Role(Staff.Editor)]` an einem Pack, einem Pack Set, einem Actor oder einer RPC-Methode.

AdHocAgent schreibt die Rechtematrix in die Nummerntabellen. Der generierte Code prüft ein Pack mit einem AND, bevor das Pack
geparst und bevor es gesendet wird. Jede Ablehnung geht an den Handler für Fehlschläge:

- Ein empfangenes Pack, das die Rollen nicht erlauben, setzt die Verbindung zurück.
- Ein Senden, das die Rollen nicht erlauben, findet nicht statt, und `send` gibt false zurück.

Eine Beschreibung, die eine andere Beschreibung erweitert, ändert die Rollen mit `[Modify<Staff>]`. Jeder Host kann jede Prüfung in
einem Einfügepunkt überschreiben.

→ Rezept: [R23](#r23-roles-and-rights-who-may-use-what-on-one-host) · MANUAL: [Rollen und Rechte](MANUAL.de-DE.md#roles-and-rights)

<a id="network-configurations-every-way-in-chosen-per-connection"></a>
### Netzwerkkonfigurationen: jeder Zugang, je Verbindung gewählt

Eine Verbindung kann über Folgendes laufen:

- **Transporte:** TCP, WebSocket und UDP.
- **Verschlüsselung:**
  - TLS 1.3 auf dem Client und auf dem Server,
  - Noise NK, IK, XX und KK, mit dem nachgewiesenen Schlüssel des Peers,
  - ein Pack, das für sich allein versiegelt und signiert ist.

  TLS, WebSocket-Frames und Noise arbeiten an Ort und Stelle im Socketpuffer, ohne Kopie der Daten.
- **Multiplex** unter jeder dieser Varianten.

Verwenden Sie TLS für eine Seite, die nicht Ihnen gehört und bei der eine Zertifizierungsstelle den Server bestätigt. Verwenden Sie
Noise, wenn beide Enden Ihnen gehören und der Schlüssel mit dem Client verteilt wird. Noise braucht keine Zertifikate, und beim
Start der Verbindung gibt es nichts auszuhandeln.

Ein Server trifft die Wahl für jede Verbindung, nach der Adresse, von der die Verbindung kommt. Dadurch bedient ein Port direkte
Clients mit TLS und auch ein CDN, das TLS selbst beendet hat. [R24](#r24-one-server-reached-through-cloudflare-and-directly) zeigt
die drei Zeilen. Diese Konfigurationen sind in jeder Sprache und auf der Leitung gleich, und ein Host, der nicht verschlüsselt,
bezahlt nichts für Verschlüsselung.

→ Rezept: [R24](#r24-one-server-reached-through-cloudflare-and-directly) ·
MANUAL: [Netzwerkkonfigurationen](MANUAL.de-DE.md#network-configurations)

<a id="when-adhoc-is-not-the-right-tool"></a>
## Wann AdHoc nicht das richtige Werkzeug ist

AdHoc ist für Systeme mit bekannten Peers. Sie stellen diese Peers bereit und können sie auflisten, und die Kosten jedes Bytes und
jedes Puffers sind für Sie wichtig. Für andere Systeme ist ein einfaches textbasiertes Design mit Anfrage und Antwort oft die bessere Wahl.
Wenn Sie das früh wissen, sparen Sie Zeit.

![Wo AdHoc passt, als zwei Karten nebeneinander. Die linke Karte ist „AdHoc passt“, mit einem Häkchen. Ihre Punkte: Peers, die Sie bereitstellen und auflisten können (Dienste, Geräte, Apps, Konsolen). Hohe Nachrichtenraten, bei denen Bytes und CPU wichtig sind. Große Nutzlasten oder Live-Nutzlasten (Dateien, Medien, Streams). Konversationen mit Phasen, mit Push-Nachrichten von beiden Seiten. Mittlere Schichten, die die Daten nicht lesen dürfen, sie aber ohne das Schema routen oder speichern. Ein Protokoll in mehreren Sprachen (C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart, Python). Die rechte Karte ist „Text mit Anfrage und Antwort passt besser“, mit einem Seitensymbol. Ihre Punkte: offene öffentliche APIs, mit Clients, die Sie nie treffen werden. Peers, die sich unabhängig ändern, für immer, ohne Grenze für ihre Generationen. Verkehr, den Menschen mit dem Auge lesen oder den generische Vermittler parsen. Seltene, kleine Aufrufe, bei denen Bytes nicht wichtig sind. Ein Streifen unter den zwei Karten: AdHoc hält Generationen als getrennte Hosts. Das ist richtig für eine bekannte Menge von Peers, aber nicht für ein Ökosystem ohne Grenzen.](docs/img/readme-fit.de-DE.svg)

<a id="where-adhoc-does-not-fit"></a>
### Wo AdHoc nicht passt

- **Offene Ökosysteme.** AdHoc ändert ein Pack nicht an Ort und Stelle: Wenn Sie an einer beliebigen Position ein Feld hinzufügen,
  erhalten Sie ein anderes Pack. AdHoc hält eine eingefrorene Generation als getrennten Host. Das funktioniert für Geräte, die Sie
  ausgeliefert haben, und für Clients, die Sie kontrollieren. Es funktioniert nicht für eine öffentliche API mit Clients, die Sie
  nie treffen werden, und ohne Grenze für ihre Generationen.
- **Verkehr, den Menschen mit dem Auge lesen.** Auf der Leitung ist ein Pack seine ID und seine Felder nach Position, ohne Namen,
  ohne Tags und ohne Länge davor. Ohne die Beschreibung hat ein mitgeschnittenes Paket keine Bedeutung, und ein generischer Proxy
  kann es nicht untersuchen.
- **Seltene, kleine Aufrufe.** Manche Systeme machen nur wenige kleine Aufrufe pro Minute. Für sie ist die Verringerung von Bytes,
  Speicher und Parse-Zeit zu klein, um eine Beschreibung, einen Generator und generierten Code zu rechtfertigen.

<a id="limits-of-adhoc-today"></a>
### Grenzen von AdHoc heute

| Grenze | Was sie für Sie bedeutet |
|:--|:--|
| **TypeScript wählt nur an** | Ein TypeScript-Host (zum Beispiel ein Dashboard im Browser) hat keine Serverseite und keinen UDP-Transport. Deshalb öffnet er immer die Verbindung.<br>Die anderen Sprachen haben lauschende Ports und UDP (Dart hat UDP nur auf `dart:io`). |
| **Der Generator ist ein Clouddienst** | Um Code zu generieren, brauchen Sie eine Netzwerkverbindung und eine persönliche flüchtige UUID.<br>Diese Vorgänge laufen auf Ihrem Computer: die Prüfung einer Beschreibung (`ADHOC_PARSE_ONLY=1`), der Auswirkungsbericht und die erneute Bereitstellung.<br>Auf Anfrage ist derselbe Generator auch als Gerät in Ihrem eigenen Netzwerk verfügbar. |
| **Die Reihenfolge der Felder ist das Wire-Format** | Wenn Sie die Reihenfolge von zwei Feldern desselben Typs ändern oder ein Feld hinzufügen, ändert sich das Protokoll. Dann müssen Sie beide Enden des Packs neu generieren und zusammen bereitstellen. |
| **`[ChaCha20]` verbirgt, authentifiziert aber nicht** | Wenn ein Chiffretext geändert wird, erkennt der Empfänger das nicht.<br>Der verschlüsselte Transport authentifiziert jeden Record, aber getrennt auf jeder physischen Verbindung. Dadurch hindert eine Ende-zu-Ende-Chiffre durch ein Relay das Relay daran, die Daten zu lesen, aber nicht daran, sie zu ändern.<br>Für Integrität schreiben Sie `[Noise]` auf die Verbindung oder, für einen Tunnel durch ein Relay, auf die virtuelle Verbindung. Eine eigene MAC-Stufe funktioniert auch. |
| **Garantierte Zustellung hat ihren Preis** | Der Sender hält eine Kopie jedes garantierten Packs, bis der Empfänger es bestätigt: im Speicher, dann auf dem Datenträger, mit einer Grenze von standardmäßig 100 MB.<br>Die Garantie gilt nur so lange wie die Sitzung des Senders. Wenn ein Sender abstürzt und sein Journal verliert, muss der Empfänger neu synchronisieren. |
| **Handler dürfen nicht blockieren** | Ihre Handler laufen auf der Empfangsschleife und der Sendeschleife. Ein Handler, der blockiert, hält seine ganze Richtung an und auch die anderen Verbindungen, die sich seine Threads teilen. Geben Sie lange Arbeit an einen anderen Thread. |
| **Relays lesen nie** | Ein generiertes Relay leitet Bytes weiter, die es nicht lesen kann. Ein mittlerer Host, der Inhalte messen, filtern oder transkodieren muss, muss den Stream mit Ihrem Code konsumieren. AdHoc generiert einen solchen Host nicht. |
| **Keine integrierten Stufen ohne Betriebssystem** | `[Zstd]`, `[ChaCha20]`, `[Envelope]` und `[Noise]` nutzen eine native Bibliothek, die die Laufzeitbibliothek über das Betriebssystem lädt. Ein Host auf einem Mikrocontroller ohne Betriebssystem kann sie nicht nutzen.<br>Auf einem solchen Host stellt Ihr Code den Transport bereit. In Rust und C++ stellt er auch den Allokator bereit. Eine Uhr ist nur für Timeouts und Fristen notwendig. |

Die Vor- und Nachteile von binären Packs und Text-Nutzlasten finden Sie unter
[Warum ein Binärprotokoll und nicht HTTP](#why-a-binary-protocol-not-http).

→ MANUAL: [Wann getrennte Generationen passen](MANUAL.de-DE.md#when-separate-generations-fit) ·
[Zielsprachen von AdHoc](MANUAL.de-DE.md#target-languages-of-adhoc) · [UDP-Verbindungen](MANUAL.de-DE.md#udp-connections) ·
[Die Reihenfolge der Felder ist Teil des Wire-Formats](MANUAL.de-DE.md#the-order-of-fields-is-part-of-the-wire-format) ·
[Integrierte Stufen: Zstd, ChaCha20, Envelope und Noise](MANUAL.de-DE.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[Garantierte Zustellung](MANUAL.de-DE.md#guaranteed-delivery) ·
[Threads: die Empfangsschleife und die Sendeschleife](MANUAL.de-DE.md#threads-the-receive-loop-and-the-transmit-loop) ·
[Wählen, was die mittlere Schicht tut](MANUAL.de-DE.md#choosing-what-the-middle-tier-does)

<a id="learn-more"></a>
## Weitere Informationen

<a id="manualmd-part-by-part"></a>
### MANUAL.md, Teil für Teil

[MANUAL.md](MANUAL.de-DE.md) ist das vollständige Handbuch für Entwickler. Es erklärt:

- wie Sie eine Beschreibung schreiben,
- was der Generator daraus macht,
- wie der generierte Code zur Laufzeit arbeitet.

Es verwendet dasselbe Modell und dieselbe Pipeline wie diese Seite.

![Eine Karte von MANUAL.md. Oben ist die Pipeline, als sechs Kästen von links nach rechts: Beschreibung, AdHocAgent, Generator, Code je Host, Bereitstellung, Laufzeit. Jeder Kasten hat die Nummern der Kapitel, die ihn erklären. Beschreibung: 2 und 22. AdHocAgent: 23. Generator: 1 und 23. Code je Host: 9. Bereitstellung: 24. Laufzeit: 1, 12 und 26. Darunter ist das Modell, als Stapel von Bändern vom Projekt bis zu den Bytes. Jedes Band hat seine Kapitel. Projekt: 2 Beschreibungsdatei, 19 Nummerntabellen, 20 Weiterentwicklung, 21 Wiederverwendung. Host: 9 Hosts, Sprachen. Verbindung: 10 Verbindungen, 13 Sitzungen und UDP, 17 virtuelle Verbindungen, 18 Multiplexing. Actor, Zustand, Zweig: 11 Actors, Zustände, Zweige, 12 Actor-Arten, 25 Rollen und Rechte. Pack: 3 Packs, 7 Packs bauen, 8 Pack Sets, 16 Trims. Feld: 4 Felder und Typen, 5 Konstanten und Enums. Bytes: 6 Werte zu Bytes, 14 Streams, 15 Transformationsketten, 27 Verschlüsselung. Rechts ist ein Bereich „hier beginnen“. Es zeigt 1 Wie AdHoc funktioniert und einen Pfeil zu Erste Schritte, einer eigenen Anleitung, und dann zu dem Teil, den Sie brauchen. Zum Nachschlagen zeigt es 22 Attribute (der Katalog), 1 Glossar der AdHoc-Begriffe und 23 jede Option von AdHocAgent.](docs/img/readme-manual-map.de-DE.svg)

| Teil | Kapitel | Wofür Sie es lesen |
|:--|:--|:--|
| **I. Orientierung** | [Wie AdHoc funktioniert](MANUAL.de-DE.md#how-adhoc-works) · [Erste Schritte](GETTING_STARTED.de-DE.md) · [Die Beschreibungsdatei](MANUAL.de-DE.md#the-description-file) | die Pipeline, das Modell, die Laufzeit mit einem Puffer je Richtung, der erste Lauf, ein [Glossar](MANUAL.de-DE.md#glossary-of-adhoc-terms) |
| **II. Daten** | [Packs](MANUAL.de-DE.md#packs) · [Felder und Typen](MANUAL.de-DE.md#fields-and-types) · [Konstanten und Enums](MANUAL.de-DE.md#constants-and-enums) · [Wie Werte zu Bytes werden](MANUAL.de-DE.md#how-values-become-bytes) | was ein Pack tragen kann, und die genauen Bytes auf der Leitung |
| **III. Daten zusammensetzen** | [Packs aus Packs bauen](MANUAL.de-DE.md#building-packs-from-packs) · [Pack Sets](MANUAL.de-DE.md#pack-sets) | gemeinsame Felder, Header, Auswahl von Packs nach Name, Tag und Gültigkeitsbereich |
| **IV. Hosts** | [Hosts, Sprachen, generierter Code](MANUAL.de-DE.md#hosts-languages-generated-code) | Sprachen und generierte Objekte oder Ihre eigenen Strukturen |
| **V. Konversationen** | [Verbindungen](MANUAL.de-DE.md#connections) · [Actors, Zustände, Zweige](MANUAL.de-DE.md#actors-states-branches) · [Actor-Arten und der Actor zur Laufzeit](MANUAL.de-DE.md#actor-kinds-and-the-actor-at-runtime) | Zustandsautomaten, RPC, Timer, Gruppen, Threads |
| **VI. Zustellung und Transport** | [Sitzungen, garantierte Zustellung, UDP](MANUAL.de-DE.md#sessions-guaranteed-delivery-udp) · [Streams](MANUAL.de-DE.md#streams) · [Transformationsketten](MANUAL.de-DE.md#transform-chains) · [Trims](MANUAL.de-DE.md#trims) · [Virtuelle Verbindungen und Relays](MANUAL.de-DE.md#virtual-connections-and-relays) · [Multiplexing](MANUAL.de-DE.md#multiplexing) | Zustellung über verlorene Sockets hinweg, Nutzlasten jeder Größe, Komprimierung und Verschlüsselung, Datenspeicher, Relays, gemeinsame Ports |
| **VII. Identität, Weiterentwicklung, Wiederverwendung** | [Nummerntabellen](MANUAL.de-DE.md#numbers-tables) · [Ein Protokoll weiterentwickeln](MANUAL.de-DE.md#evolving-a-protocol) · [Beschreibungen wiederverwenden](MANUAL.de-DE.md#reusing-descriptions) | Identitäten, Generationen, der Auswirkungsbericht, Projekte erweitern |
| **VIII. Referenz und Werkzeuge** | [Attribute](MANUAL.de-DE.md#attributes) · [AdHocAgent](MANUAL.de-DE.md#adhocagent) · [Bereitstellung und intelligentes Zusammenführen](MANUAL.de-DE.md#deployment-and-smart-merge) | jedes Attribut, jeder Befehl und jede Option, Bereitstellung |
| **IX. Zugriffssteuerung** | [Rollen und Rechte](MANUAL.de-DE.md#roles-and-rights) | Rollen, ihre Rechte, Modifikatoren, die Rechtematrix, die generierten Prüfungen |
| **X. Netzwerk** | [Netzwerkkonfigurationen](MANUAL.de-DE.md#network-configurations) · [Verschlüsselung und Authentifizierung](MANUAL.de-DE.md#encryption-and-authentication) | Transporte, Aufbau der Verbindung, Verschlüsselung und Authentifizierung |

**AI.md, für KI-Assistenten.** [AI.md](AI.md) enthält die Fakten von MANUAL.md in kompakter Form für KI-Modelle. Wenn Sie einen
KI-Assistenten mit AdHoc verwenden, weisen Sie ihn an, AI.md zu lesen. Mit seinem Index kann der Assistent nur die Abschnitte lesen,
die er braucht.

<a id="code-releases-and-forums"></a>
### Code, Releases und Foren

- [`AdhocProtocol.cs`](AdhocProtocol.cs): das Protokoll von AdHoc selbst, als AdHoc-Beschreibung. Es enthält die Verbindung von
  AdHocAgent zum Generator und die anderen Verbindungen von AdHocAgent. Es ist eine echte, vollständige Beschreibung, die Sie lesen
  können.
- [`src/Meta.cs`](src/Meta.cs): das Vokabular einer Beschreibung. Es enthält alle Schnittstellen und Attribute, die Sie verwenden
  können.
- [Releases](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases): die Downloads von AdHocAgent.
- [Sign-Up Discussion](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up): Hier erhalten Sie Ihre persönliche
  flüchtige UUID.
- [Konverter zum AdHoc-Protokoll](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol): Sie konvertieren Schemas in
  anderen Sprachen in AdHoc-Beschreibungen. Die vollständige Liste steht [in „Erste Schritte“](#start-from-a-schema-you-already-have).
- Foren für Fragen und Ideen: [AdHocAgent und Allgemeines](https://github.com/AdHoc-Protocol/AdHoc-protocol/discussions) ·
  [TypeScript-Generator](https://github.com/AdHoc-Protocol/InTS/discussions) · [Java-Generator](https://github.com/AdHoc-Protocol/InJAVA/discussions) ·
  [C#-Generator](https://github.com/AdHoc-Protocol/InCS/discussions)
