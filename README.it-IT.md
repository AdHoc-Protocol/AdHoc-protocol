[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja-JP.md) | [한국어](README.ko-KR.md) | [Deutsch](README.de-DE.md) | [Français](README.fr-FR.md) | [Español](README.es-ES.md) | Italiano · [Manuale](MANUAL.it-IT.md)

<a id="adhoc"></a>
# AdHoc

**Descrivi tutto il tuo sistema in un file C#. AdHoc genera il codice di rete per i tuoi progetti nei linguaggi che selezioni.**

AdHoc è un generatore di codice per protocolli binari. La sua descrizione dichiara il livello di rete di un intero sistema, non
solo i messaggi. Il negozio qui sotto ha un client in TypeScript e C#, un server in Java, un login, ordini che non devono andare
persi e un ping.

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface Shop                                  // il progetto: un solo sistema
    {
        /// <see cref="InTS"/>
        /// <see cref="InCS"/>
        struct Client : Host                               // un programma, generato in TypeScript e in C#
        {
            public class Login { string token; long session; } // session: 0 all'inizio, poi quella di Welcome

            public class Order
            {
                long                  item;
                [MinMax(1, 100)] byte quantity;            // 100 valori: 7 bit sul filo
                string                note;                // facoltativo, come ogni stringa
            }
        }

        /// <see cref="InJAVA"/>
        struct Server : Host                               // un programma, generato in Java
        {
            public class Welcome  { long session; }        // l'ID da presentare dopo un socket perso
            public class Accepted { long item; }
            public class Catalog  { [S(1_000_000_000), Zstd, ChaCha20] Stream photos; } // fino a 1 GB, compresso, crittografato
        }

        class Ping { long stamp; }
        class Pong { long stamp; }

        [Resumable(30 * 60)]                               // un client perso ha 30 minuti per tornare
        interface Link : Connects<Client, Server>          // la connessione: Client è a sinistra, Server a destra
        {
            [L____________<Shopping, Client.Login>]        // Start: il client esegue il login, poi entrambi i lati passano a Shopping
            struct Start { }

            [l____________<Client.Order>]                  // Shopping: ordini, in qualsiasi numero. Lo stato non cambia
            [____________r<(Server.Welcome, Server.Accepted, Server.Catalog)>] // il server dà il benvenuto, conferma, invia le foto
            struct Shopping { }

            (L____________, Pong) ping(Ping req);          // RPC: il client chiede, il server risponde

            interface Orders : Resumable<Client, Client.Order> { } // gli ordini arrivano una sola volta e in ordine, anche dopo socket persi
        }
    }
}
```

Ogni classe in questo file è un **pack** (il termine AdHoc per un messaggio), e ogni `struct ... : Host` è un programma. Da questo
unico file, AdHoc genera:

- **Due programmi, tre linguaggi.** Ottieni `Client` in TypeScript e in C#, e `Server` in Java. Ogni programma riceve i pack, il
  codice che li scrive e li legge, la connessione e la sua conversazione. AdHocAgent distribuisce il codice nei tuoi progetti e, a
  ogni nuova generazione, mantiene nei file rigenerati il codice che hai scritto.
- **Una conversazione che non può andare fuori ordine.** Entrambe le estremità eseguono la stessa macchina a stati generata. In
  `Start` solo il client può inviare, e può inviare solo `Login`. Se lo stato corrente non consente un pack, il pack viene rifiutato
  prima di essere inviato.
- **Nessun nome di campo sul filo.** Un `Order` senza nota occupa 10 byte dopo il suo ID, senza nomi di campo e senza tag.
  `quantity` ha 100 valori possibili, quindi usa 7 bit. Una lettura di un sensore occupa 162 byte come richiesta di testo con la sua
  risposta, ma solo 15 byte in AdHoc ([Meno byte sul filo](#fewer-bytes-on-the-wire)).
- **Un socket perso che non perde ordini.** La sessione attende fino a 30 minuti che il client si riconnetta ed esegua il login. Il
  gestore di `Login` del server chiama `reclaim`, e la conversazione continua in `Shopping`. Ogni `Order` arriva al server una sola
  volta e in ordine, anche un ordine che è andato perso durante il trasferimento.
- **Nessun array di byte per l'intero messaggio.** Il codice generato scrive ogni pack direttamente nel buffer di invio del socket
  e lo legge direttamente dal buffer di ricezione, una porzione alla volta. Nessuno dei due lati alloca memoria per un intero pack
  serializzato, quindi un buffer di 256 byte (la dimensione minima) può trasportare un pack di qualsiasi dimensione.
  `Catalog.photos` usa i due buffer fissi della connessione per inviare fino a 1 GB dalla tua sorgente al tuo sink. Allo stesso
  tempo, gli ordini del client continuano ad andare nell'altra direzione.
- **Compresso e crittografato con due attributi.** `[Zstd, ChaCha20]` mette due stadi sulle foto: Zstd comprime i byte e poi
  ChaCha20 li crittografa, porzione per porzione, mentre passano attraverso il buffer. Il ricevitore esegue entrambi gli stadi in
  ordine inverso. Il cifrario prende la sua chiave dal portachiavi della sessione, e il tuo codice aggiunge in anticipo la stessa
  chiave su entrambi i lati. ChaCha20 da solo non autentica i byte, quindi per record autenticati metti `[Noise]` sulla connessione
  al posto di `[ChaCha20]`. Se metti `[Zstd]` su un pack corto come `Order`, che occupa al massimo 787 byte, AdHocAgent rimuove lo
  stadio di compressione con un avviso. Per un pack così corto, la compressione aggiunge solo costi.
- **Chiamate accanto alla conversazione.** `ping` dichiara una richiesta e la sua risposta in una riga. Ogni chiamata viene
  eseguita come un attore separato, quindi molte chiamate possono essere in corso contemporaneamente. Ogni `Pong` va al codice che
  ha inviato la richiesta.

La descrizione dichiara solo ciò che ogni lato invia, e ogni lato riceve ciò che l'altro lato può inviare. Il tuo codice definisce
il significato di un pack ricevuto e ciò che si avvia quando la conversazione entra in uno stato. AdHoc genera tutto il codice che
sposta i byte.

Ognuna di queste funzionalità richiede solo una riga in più nella descrizione:

- UDP con pack a consegna garantita,
- relay che non possono leggere ciò che trasportano,
- archivi che conservano byte che non analizzano mai,
- una porta per molti servizi.

Vedi [Il codice che non scrivi più](#the-code-you-no-longer-write).

AdHocAgent verifica i file di descrizione che fornisci e non invia nulla finché nella descrizione restano errori. Il generatore è
un servizio cloud che scrive il codice di ogni programma in ogni linguaggio che la descrizione seleziona per quel programma. I
linguaggi sono C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart e Python. Su richiesta, puoi anche ottenere lo stesso generatore
come dispositivo per la tua rete. In questo caso le tue descrizioni e il codice generato restano nella tua rete.

**In questa pagina:** [Da dove iniziare](#where-to-start) · [Primi passi](#getting-started) ·
[Cosa risolve AdHoc](#what-adhoc-solves) · [Come è organizzato AdHoc](#how-adhoc-is-organized) ·
[Perché un protocollo binario e non HTTP](#why-a-binary-protocol-not-http) · [Pack che non costano quasi nulla](#packs-that-cost-almost-nothing) ·
[Connessioni virtuali](#virtual-connections-through-hosts-that-cannot-read) · [Perché generare codice da una descrizione](#why-generate-code-from-a-description) ·
[Soluzioni pronte](#ready-solutions) · [Funzionalità](#capabilities) · [Quando AdHoc non è lo strumento giusto](#when-adhoc-is-not-the-right-tool) ·
[Altre informazioni](#learn-more)

**Il manuale completo:** [MANUAL.md](MANUAL.it-IT.md). Spiega come scrivere una descrizione, cosa ne ricava il generatore e come
funziona il codice generato in fase di esecuzione.

<a id="where-to-start"></a>
## Da dove iniziare

*Quattro modi per iniziare, in base alla tua esperienza*

<details>
<summary>Sei alle prime armi con la programmazione di rete</summary>

Descrivi ciò che i tuoi programmi si inviano a vicenda: le classi C# dichiarano i pack, e gli attributi dichiarano chi invia cosa e
quando. Non scrivi mai un ciclo del socket, un parser o codice di riconnessione, ma solo ciò che il tuo programma fa con i dati che
riceve. [Primi passi](#getting-started), più sotto, ti porta da una cartella vuota al codice generato in cinque passaggi. Poi
[Come è organizzato AdHoc](#how-adhoc-is-organized) spiega il risultato con tre immagini e analizza riga per riga il negozio qui
sopra.

</details>

<details>
<summary>Hai già scritto codice di rete a mano</summary>

Conosci i serializzatori per ogni linguaggio, lo switch di smistamento, gli ID di richiesta, le code per la riconnessione e il
reinvio, la suddivisione in blocchi e il router davanti alla porta. [Il codice che non scrivi più](#the-code-you-no-longer-write)
mostra la riga che sostituisce ogni parte.
[Il runtime](#the-runtime-generated-code-on-two-buffers-per-connection) mostra come viene eseguito il codice generato: due buffer
fissi per ogni connessione, e un evento alla volta in ogni direzione. [Perché un protocollo binario e non HTTP](#why-a-binary-protocol-not-http)
confronta i byte con un protocollo di testo. [Quando AdHoc non è lo strumento giusto](#when-adhoc-is-not-the-right-tool) indica ciò
che AdHoc non fa.

</details>

<details>
<summary>Scrivi firmware per microcontrollori</summary>

Un host in C, C++ o Rust viene eseguito su un microcontrollore, anche senza sistema operativo. Prende solo il nucleo di
serializzazione della libreria di runtime, e la parte di rete resta fuori. Ottieni i pack, la conversazione con i suoi stati, e i
ruoli e i diritti, sopra la tua UART, la tua radio o il tuo stack di rete. Un host riceve codice solo per ciò che la sua descrizione
usa: ad esempio, un pack senza campi stringa non ha codice per le stringhe.
[Host su microcontrollori](MANUAL.it-IT.md#hosts-on-microcontrollers) spiega le impostazioni di build, il tuo trasporto e la
dimensione del codice. [Collegamenti seriali](#serial-links-framing-that-recovers-after-a-damaged-byte) mostra il framing che si
ristabilisce dopo un byte danneggiato.

</details>

<details>
<summary>Usi Protocol Buffers, Avro, OpenAPI o uno schema simile</summary>

Non riscrivere i tuoi messaggi.
[Un convertitore](#start-from-a-schema-you-already-have) trasforma il tuo schema in una descrizione AdHoc da cui puoi partire.
Esistono convertitori per questi formati: OpenAPI e Swagger, Protocol Buffers e gRPC, Thrift, Avro, FlatBuffers, ASN.1, FIX, ROS 2,
MAVLink, DSDL, CRSF/MSP, CAN DBC, Matter e LwM2M.

</details>

AdHoc non estende questi formati, e non è un ulteriore formato dello stesso tipo. Uno schema dei messaggi descrive solo i messaggi.
Tutte le altre operazioni su un messaggio, prima e dopo la sua codifica, restano nel tuo codice o in un altro framework. Una
descrizione AdHoc dichiara anche queste operazioni, e il generatore ne scrive il codice:

| | Uno schema dei messaggi | Una descrizione AdHoc |
|:--|:--|:--|
| **Cosa descrive** | i messaggi, e le chiamate che li trasportano | l'intero sistema: i messaggi, i programmi e i loro linguaggi, le connessioni tra di essi, la conversazione su ogni connessione, le regole di consegna |
| **Cosa viene generato** | la codifica di ogni messaggio, e gli stub di chiamata | il livello di rete di ogni programma: trasporto, smistamento, la macchina a stati della conversazione, sessioni, consegna garantita, flussi, compressione e crittografia, relay, porte condivise.<br>AdHocAgent distribuisce questo codice nei tuoi progetti e mantiene il tuo codice. |
| **L'ordine dei messaggi** | non fa parte dello schema | una sola macchina a stati generata per entrambe le estremità. Un messaggio fuori turno viene rifiutato prima di essere inviato. |
| **Una connessione persa** | non fa parte dello schema | la sessione attende e poi continua. I pack che selezioni arrivano una sola volta e in ordine. |
| **Sul filo** | stabilito dal formato: campi con tag, testo, o uno schema che il lettore deve avere | solo valori, ciascuno nei bit che servono al suo intervallo dichiarato |
| **Memoria per un messaggio** | l'intero messaggio, serializzato in un array di byte prima di essere inviato, e raccolto per intero prima di essere decodificato | nessuna per il messaggio serializzato. Un pack viene scritto nel buffer del socket e letto da esso in porzioni, attraverso un buffer anche di soli 256 byte. |
| **Una nuova versione** | i messaggi cambiano sul posto | una nuova generazione è un nuovo host. Il vecchio host mantiene il suo protocollo, ed entrambi gli host possono usare una sola porta. |

La riga «Memoria» è importante quanto la riga «Sul filo». Con Protocol Buffers e formati simili, un messaggio si trova in memoria
due volte durante il suo percorso. Una copia è l'oggetto, e l'altra è l'intero array di byte in cui l'oggetto viene serializzato o
da cui viene analizzato. In AdHoc esiste solo l'oggetto pack, e i suoi byte passano attraverso il buffer del socket una porzione
alla volta ([Il runtime](#the-runtime-generated-code-on-two-buffers-per-connection)). Se il pack legge dalle
[tue strutture](#packs-without-implementation-straight-into-your-own-structures), non esiste alcun oggetto pack.

Poiché uno schema dei messaggi dichiara solo i messaggi, uno schema convertito è solo un punto di partenza. I suoi messaggi
diventano pack. Poi aggiungi ciò che lo schema di origine non può dichiarare: gli host e i loro linguaggi, le connessioni, gli
stati di ogni conversazione, le sessioni e le catene di trasformazione.

Anche l'ultima riga della tabella è un limite: AdHoc non modifica un pack sul posto. Una nuova versione è un nuovo host, e questo
funziona solo per client che conosci. Se client che non conosci devono continuare a funzionare mentre i messaggi cambiano, vedi
[Quando AdHoc non è lo strumento giusto](#when-adhoc-is-not-the-right-tool).

<a id="getting-started"></a>
## Primi passi

Questi cinque passaggi ti portano da una cartella vuota al codice generato nel tuo progetto. Ogni passaggio rimanda ai passaggi
della guida `GETTING_STARTED.md` che lo spiegano per intero, e l'immagine usa i numeri dei passaggi di quella guida.

![La prima esecuzione, come una U di passaggi numerati. La riga superiore va da sinistra a destra. Passaggio 2: il comando AdHocAgent con il tuo UUID volatile memorizza l'UUID come PersonalVolatileUUID in AdHocAgent.toml, accanto al file eseguibile. Passaggio 4: esegui AdHocAgent senza argomenti nella cartella del tuo progetto di descrizione. AdHocAgent scrive il template MyProtocolDescription.cs in quella cartella, ma mai sopra un file con quel nome. Passaggio 5: componi il tuo protocollo. Modifichi quel file nel tuo IDE: i pack e i loro campi, gli host e i loro linguaggi, le connessioni, gli stati e i rami. L'IDE verifica il C# mentre scrivi. Una freccia scende lungo il lato destro fino alla riga inferiore, che va da destra a sinistra. Passaggio 6: AdHocAgent MyProtocolDescription.cs (con o senza la cartella del file) aggiunge le tabelle dei numeri alla descrizione. Riempie la cartella ricevuta MyProtocolDescription con .description e con le cartelle degli host in InCS, InJAVA e InTS. Poi scrive MyProtocolDescription.md e si ferma. Una nota dice che AdHocAgent legge un argomento in forma di UUID come UUID e qualsiasi altro argomento come file. AdHocAgent segnala un file mancante. Passaggio 7: aggiungi una route a {projects}/server/protocol/ e il segno di divieto per gli host che non usi. Poi AdHocAgent MyProtocolDescription.md copia gen, lib e LICENSE-GRANT.md dell'host in quella cartella. Quella cartella è solo per il codice generato.](docs/img/dev-02-first-run.it-IT.svg)

1. **Installa.** Installa l'SDK .NET 10 e un IDE C#. Poi installa AdHocAgent con un solo comando:
   - su Linux e macOS: `curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash`
   - su Windows, in PowerShell: `irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex`

   Puoi anche scaricare una build pronta dalla [pagina delle release](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases),
   oppure compilare AdHocAgent da questo repository.
   → [Passaggio 1](GETTING_STARTED.it-IT.md#step-1-install-net-and-adhocagent)
2. **Ottieni il tuo UUID volatile personale.** Pubblica un messaggio nella
   [discussione Sign-Up](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up). Poi al tuo indirizzo email di
   GitHub arriva un invito al tuo repository privato, e il repository mostra il tuo UUID volatile. Memorizza l'UUID una sola volta:
   `AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`. → [Passaggio 2](GETTING_STARTED.it-IT.md#step-2-get-your-personal-volatile-uuid)
3. **Crea il progetto di descrizione e ottieni il template.** Crea una libreria di classi C# che conosce il vocabolario AdHoc. Per
   farlo, aggiungi [`Meta.cs`](src/Meta.cs) alla libreria oppure aggiungi un riferimento ad `AdHocAgent.dll`. Così il tuo IDE
   verifica la descrizione mentre scrivi. Nella cartella del progetto, esegui `AdHocAgent` senza argomenti. AdHocAgent scrive il
   template `MyProtocolDescription.cs`, ma mai sopra un file con quel nome. Il template supera tutte le verifiche senza modifiche.
   → [Passaggio 3](GETTING_STARTED.it-IT.md#step-3-create-the-description-project), [Passaggio 4](GETTING_STARTED.it-IT.md#step-4-get-the-template)
4. **Componi il tuo protocollo.** Dichiara i pack e i loro campi, gli host e i loro linguaggi, e le connessioni con i loro stati e
   rami. L'IDE verifica il C# mentre scrivi. AdHocAgent verifica le regole AdHoc nel passaggio successivo.
   → [Passaggio 5](GETTING_STARTED.it-IT.md#step-5-compose-your-protocol)
5. **Genera e distribuisci.** Esegui `AdHocAgent .\MyProtocolDescription.cs`. AdHocAgent verifica la descrizione, aggiunge le
   tabelle dei numeri, carica la descrizione e riceve il codice di ogni host. Alla prima esecuzione scrive anche il file di
   istruzioni `MyProtocolDescription.md` e si ferma. In questo file, aggiungi una route alla fine della riga di ogni host che usi.
   Una route è un link Markdown a una cartella del tuo progetto. Aggiungi `⛔` alla fine delle righe degli altri host:

   ```markdown
   - 📁[InCS](/{work}/MyProtocolDescription/InCS)
   	- 📁[Client](/{work}/MyProtocolDescription/InCS/Client) ⛔
   	- 📁[Server](/{work}/MyProtocolDescription/InCS/Server) [](/{projects}/server/protocol/)
   ```

   Poi esegui `AdHocAgent .\MyProtocolDescription.md`. AdHocAgent copia `gen`, `lib` e il file di licenza di `Server` in
   `{projects}\server\protocol\`. Aggiungi `protocol/gen` e `protocol/lib` alle cartelle dei sorgenti della tua build. Da questo
   momento, ogni generazione usa le stesse route per la distribuzione. → [Passaggio 6](GETTING_STARTED.it-IT.md#step-6-generate-the-first-code),
   [Passaggio 7](GETTING_STARTED.it-IT.md#step-7-deploy-the-first-code-into-your-project)

> [!IMPORTANT]
> - Dai ad AdHocAgent solo i tuoi file di descrizione. Non dargli `Meta.cs`: il vocabolario è integrato in AdHocAgent.
> - Assegna a ogni host una route verso una cartella che contiene solo codice generato, ad esempio una cartella `protocol` accanto
>   ai tuoi sorgenti.

<a id="start-from-a-schema-you-already-have"></a>
### Parti da uno schema che hai già

Se un altro linguaggio di schema descrive già i tuoi messaggi, parti da un convertitore. L'organizzazione AdHoc-Protocol ha
[convertitori pronti](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol) che trasformano uno schema di questo tipo in
una descrizione AdHoc, e ogni convertitore è un repository open source separato. Nel passaggio 4, usa il risultato al posto del
template. Il risultato è un punto di partenza da migliorare a mano, non un protocollo finito. Esamina ciò che ha scritto il
convertitore, poi aggiungi ciò che lo schema di origine non può dichiarare, ad esempio host e linguaggi, stati della connessione,
sessioni e catene di trasformazione.

| Convertitore | Legge | Dove si trovano questi schemi |
|:--|:--|:--|
| [OpenAPI-to-AdHoc](https://github.com/AdHoc-Protocol/OpenAPI-to-AdHoc) | documenti OpenAPI 3.x e Swagger 2.0 | API REST |
| [Protobuf-to-AdHoc](https://github.com/AdHoc-Protocol/Protobuf-to-AdHoc) | Protocol Buffers `.proto` e servizi gRPC | servizi RPC |
| [Thrift-to-AdHoc](https://github.com/AdHoc-Protocol/Thrift-to-AdHoc) | IDL di Apache Thrift | servizi, lo stack Hadoop |
| [Avro-to-AdHoc](https://github.com/AdHoc-Protocol/Avro-to-AdHoc) | schemi e protocolli Apache Avro (`.avsc`, `.avpr`) | pipeline di dati, Kafka |
| [FlatBuffers-to-AdHoc](https://github.com/AdHoc-Protocol/FlatBuffers-to-AdHoc) | schemi FlatBuffers (`.fbs`) | giochi, Apache Arrow |
| [ASN1-to-AdHoc](https://github.com/AdHoc-Protocol/ASN1-to-AdHoc) | moduli ASN.1, operazioni X.880 incluse | telecomunicazioni, PKI, X.500 |
| [FIX-to-AdHoc](https://github.com/AdHoc-Protocol/FIX-to-AdHoc) | schemi FIX SBE e dizionari QuickFIX | trading elettronico |
| [ROS2-to-AdHoc](https://github.com/AdHoc-Protocol/ROS2-to-AdHoc) | interfacce ROS 2 `.msg`, `.srv` e `.action` | robotica |
| [MAVLink-to-AdHoc](https://github.com/AdHoc-Protocol/MAVLink-to-AdHoc) | XML dei dialetti MAVLink | droni, stack di volo |
| [DSDL-to-AdHoc](https://github.com/AdHoc-Protocol/DSDL-to-AdHoc) | DSDL di OpenCyphal e DroneCAN | bus dei veicoli |
| [CRSF-MSP-to-AdHoc](https://github.com/AdHoc-Protocol/CRSF-MSP-to-AdHoc) | header del firmware CRSF e MSP | collegamenti RC, controller di volo |
| [DBC-to-AdHoc](https://github.com/AdHoc-Protocol/DBC-to-AdHoc) | database CAN di Vector (`.dbc`) | bus CAN automobilistici |
| [Matter-to-AdHoc](https://github.com/AdHoc-Protocol/Matter-to-AdHoc) | XML dei cluster Matter (CSA) | dispositivi per la casa intelligente |
| [LwM2M-to-AdHoc](https://github.com/AdHoc-Protocol/LwM2M-to-AdHoc) | XML degli oggetti OMA LwM2M | gestione dei dispositivi IoT |

Ogni convertitore ha il topic GitHub [`adhoc-converter`](https://github.com/topics/adhoc-converter).
→ MANUAL: [Descrizioni da altri linguaggi di schema](MANUAL.it-IT.md#descriptions-from-other-schema-languages)

<a id="what-adhoc-solves"></a>
## Cosa risolve AdHoc

*Il codice di cui un sistema in rete ha bisogno oltre alla propria logica, e le dichiarazioni che sostituiscono questo codice*

La maggior parte del codice in un sistema in rete non è logica di business, ma codice che sposta dati:

- serializzatori e parser in ogni linguaggio,
- uno switch di smistamento su ogni connessione,
- verifiche che un messaggio possa arrivare adesso,
- riconnessione e riproduzione,
- ritrasmissione sui collegamenti che perdono dati,
- router davanti alle porte,
- rami per le versioni,
- proxy che analizzano e codificano di nuovo,
- suddivisione in blocchi per payload troppo grandi per la memoria.

I programmatori scrivono tutto questo codice a mano, separatamente su ogni lato e in ogni linguaggio, e solo la loro disciplina
mantiene allineati i lati. In AdHoc dichiari ciò che ti serve, e il generatore scrive questo codice per ogni lato e ogni linguaggio.

![Il codice di infrastruttura scritto a mano confrontato con le dichiarazioni AdHoc. A sinistra c'è un'alta pila grigia di undici blocchi, con il titolo «Scritto a mano - per messaggio, per lato, per linguaggio». Dietro la pila ci sono due copie sfalsate. La pila ha una linguetta per ogni linguaggio: C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart e Python. I blocchi, dall'alto in basso, sono questi. Un encoder e un decoder per ogni messaggio. Uno switch di smistamento e i flag «può arrivare adesso?». ID di correlazione e una mappa delle chiamate in sospeso. Riconnessione, ripristino della sessione e una coda di reinvio. Numeri di sequenza, conferme e una finestra di ritrasmissione. Suddivisione in blocchi e file temporanei per payload grandi. Wrapper per la compressione e per il cifrario. Un archivio che decrittografa, decodifica e codifica di nuovo. Un proxy che analizza e detiene le chiavi. Un router davanti, oppure una porta per ogni servizio. Un campo versione con rami if (version >= 3). Una nota sotto la pila dice che tutto questo si moltiplica per entrambi i lati di ogni connessione e viene mantenuto allineato a mano. A destra c'è una scheda arancione con il titolo «Dichiarato una volta - una riga nella descrizione». La scheda ha una riga per ogni blocco, e una freccia collega ogni blocco alla sua riga. Le righe sono queste. class Order { [MinMax(1, 100)] byte quantity; }. [L____________<Shopping, Login>] struct Start { }. (L____________, Pong) ping(Ping req). [Resumable(30 * 60)] e Resumable<Client, Order>. [UDP<Samples>(10 * 60)]. [S(200_000)] Stream feed. [Zstd, ChaCha20]. [ToStream<FromCamera>] Snapshot snapshot. VirtuallyConnects<Operator, Fleet, Edge>. Multiplex<(Telemetry, TelemetryV2, Console)>. struct VehicleV2 : Host, una nuova generazione. Una freccia va dalla scheda a una fascia gialla in basso. La fascia dice: generato per ogni host, in ogni linguaggio di quell'host, con gli stessi byte sul filo. Il tuo codice definisce il significato di un pack e ciò che avvia uno stato, in punti di inserimento che lo smart merge mantiene.](docs/img/readme-hand-vs-declared.it-IT.svg)

<a id="the-code-you-no-longer-write"></a>
### Il codice che non scrivi più

| Ciò che serve al sistema | Scritto a mano | Dichiarato in AdHoc | Dettagli |
|:--|:--|:--|:--|
| **Messaggi come byte, in ogni linguaggio** | un encoder e un decoder per ogni messaggio e linguaggio, mantenuti allineati dai test | `class Order { long item; [MinMax(1, 100)] byte quantity; }`: il codice di entrambe le estremità, in ogni linguaggio di ogni host. `quantity` usa 7 bit sul filo. | [Byte progettati](#designed-bytes-encodings-that-follow-your-declarations) |
| **Smistamento e ordine dei messaggi** | uno switch su un campo di tipo, e flag che ogni gestore verifica, su entrambi i lati | `[L____________<Shopping, Login>] struct Start { }`: una sola macchina a stati, generata per entrambe le estremità. Un pack che lo stato non consente viene rifiutato. | [Conversazioni](#conversations-connections-actors-states-rpc) |
| **Richieste e risposte** | ID di correlazione, una mappa delle chiamate in sospeso, pulizia | `(L____________, Pong) ping(Ping req);`: la risposta viene verificata rispetto allo stato e va al codice che ha inviato la richiesta | [Conversazioni](#conversations-connections-actors-states-rpc) |
| **Una connessione caduta** | riconnessione, ripristino della sessione, conferme, una coda di reinvio, deduplicazione | `[Resumable(30 * 60)]` sospende una sessione persa per un massimo di 30 minuti. `Resumable<Client, Client.Order>` fa arrivare gli ordini una sola volta e in ordine. | [Sessioni](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **Collegamenti radio con perdite** | numeri di sequenza, conferme, una finestra di ritrasmissione | `[UDP<Samples>(10 * 60)]`: su UDP, tutti i pack tranne i campioni sono a consegna garantita | [Sessioni](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **Payload grandi e in diretta** | corpi interi in memoria, file temporanei, suddivisione in blocchi a mano | `[S(200_000)] Stream feed;`: fino al limite che dichiari (qui 200.000 byte). I dati vanno dalla tua sorgente al tuo sink attraverso i due buffer fissi della connessione, e non sono mai in memoria per intero. | [Flussi](#streams-any-size-through-fixed-buffers) |
| **Compressione e crittografia** | codice wrapper in ogni punto di chiamata | `[Zstd, ChaCha20]` su un pack, su un campo che contiene un pack, una stringa o uno `Stream`, oppure su un'intera connessione | [Catene di trasformazione](#transform-chains-compression-and-encryption-as-attributes) |
| **Archivi e archivi storici** | decrittografare, decodificare, archiviare, e codificare di nuovo in uscita. Di conseguenza, l'archivio ha bisogno dello schema e delle chiavi. | `[ToStream<FromCamera>] Snapshot snapshot;`: l'archivio riceve byte grezzi che non analizza mai. `[FromStream<…>]` li invia oltre, e l'estremità remota riceve lo `Snapshot`. | [Trim](#trims-stores-that-keep-bytes-they-never-parse) |
| **Gateway e proxy** | un proxy che analizza e serializza di nuovo, detiene le chiavi e deve essere ricompilato dopo ogni modifica | `VirtuallyConnects<Operator, Fleet, Edge>`: un relay generato su `Edge` inoltra i byte e non li decodifica | [Connessioni virtuali](#virtual-connections-and-relays-middle-tiers-that-cannot-read) |
| **Molti servizi su una porta** | un router davanti, oppure una porta per ogni servizio | `Multiplex<(Telemetry, TelemetryV2, Console)>`: il primo byte di un socket seleziona la connessione. Con `HTTP<Host>` al suo interno, la stessa porta serve anche la pagina e il WebSocket per un browser | [Multiplexing](#multiplexing-one-port-many-peers-many-generations) |
| **Versioni già sul campo** | un campo versione e `if (version >= 3)` in ogni gestore | una nuova generazione è un nuovo host con la propria connessione. Il vecchio host resta congelato. Entrambi gli host usano una sola porta. | [Evoluzione](#evolution-a-new-generation-is-a-new-host) |
| **Il protocollo proprio di un cluster** | un secondo protocollo, interno, per il traffico tra i server del cluster | `Connects<Fleet, Fleet>`: due host dello stesso tipo, accanto ai loro client | [Soluzione pronta R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) |
| **Il tuo codice dopo la rigenerazione** | copia e incolla in ogni nuova versione, e ipotesi su quali programmi una modifica rompe | i punti di inserimento e lo smart merge mantengono il tuo codice, con backup. `AdHocAgent .\MyProtocol.cs~` indica gli host che una modifica interessa. | [Distribuzione](#deployment-routes-smart-merge-backups) · [Report di impatto](#impact-report-which-hosts-an-edit-reaches) |

Scrivi solo il codice che nessun altro può scrivere:

- il significato di un pack ricevuto,
- ciò che si avvia quando la conversazione entra in uno stato,
- ciò che fa un timeout,
- le tue strutture dati.

AdHoc può anche serializzare direttamente da queste strutture, senza copiarle in oggetti generati
([Host](#hosts-generated-objects-or-your-own-structures)).

Un pack non serve solo per la rete. Il codice generato che invia i pack attraverso una connessione può anche scriverli nel tuo
formato di archiviazione e rileggerli.

<a id="where-adhoc-pays-off"></a>
### Dove AdHoc conviene

![Le stesse dichiarazioni in tre mondi. Ci sono tre colonne di problemi quotidiani, e ogni problema ha il numero della sua soluzione pronta. Colonna 1, dispositivi e campo, con C, C++, Rust, Go, C# o Java sui dispositivi. Ogni byte costa tempo di trasmissione (R13). Nessun evento perso in un'interruzione (R4). Comandi sicuri, campioni aggiornati (R5). Generazioni, nessun campo versione (R2). Aggiornamenti OTA di qualsiasi dimensione (R10). Si muove solo quando è armato (R14). Video che cede il passo agli allarmi (R19). Collegamenti seriali che si risincronizzano (R22). Colonna 2, backend e cluster, con server in qualsiasi linguaggio tranne TypeScript. Una porta pubblica, molti servizi (R3). Protocollo del cluster sulla stessa porta (R16). Archivio di byte che non può leggere (R1). Comprimi una volta, fan-out (R11). Audit senza il payload (R17). Ogni ruolo vede i propri messaggi (R12). Ingestione nelle tue strutture (R15). Un pack, molti destinatari (R20). Archiviazione e broadcast allo stesso tempo (R21). Colonna 3, app e browser, con client in ogni linguaggio. Dashboard in tempo reale, push in entrambe le direzioni (R7). Job con avanzamento, annullamento e scadenza (R8). Sottoscrizioni con lease (R9). Stanze, presenza, alternanza dei turni (R18). Host privati attraverso un gateway (R6). Gli ordini sopravvivono a una rete inaffidabile (R4). Video, con comandi che non attendono mai (R19). Un tick a ogni giocatore (R20). Sotto le colonne, una barra arancione (una descrizione, un file C#) alimenta una barra gialla (codice generato in dieci linguaggi, un protocollo, gli stessi byte). La barra gialla alimenta tutte e tre le colonne. Una nota a piè di pagina dice: dispositivi (firmware, gateway, PC industriali, computer di bordo) in C, C++, Rust, Go, C# o Java. Un host TypeScript avvia sempre la connessione.](docs/img/readme-domains.it-IT.svg)

Lo stesso piccolo insieme di dichiarazioni risolve problemi sui dispositivi, nei backend e nelle app. Ogni problema qui sotto ha
una [soluzione pronta](#ready-solutions) che fornisce la dichiarazione, il comportamento in fase di esecuzione e i limiti:

- **Dispositivi e campo.** [Telemetria in pochissimi byte](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
  [nessun evento perso in un'interruzione della rete cellulare](#r4-a-client-that-never-loses-an-order-or-an-event) ·
  [UDP che garantisce i pack importanti](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
  [generazioni di firmware senza campi versione](#r2-versioning-without-version-fields) ·
  [aggiornamenti OTA di qualsiasi dimensione](#r10-files-media-and-ota-updates-of-any-size-resumable) ·
  [nessun comando fuori ordine](#r14-protocol-enforced-workflows-no-command-out-of-order). Sul lato dei dispositivi, l'host è un
  firmware, un gateway, un PC industriale, un computer di bordo o un portatile di servizio. È scritto in C, C++, Rust, Go, C# o Java.
- **Backend e cluster.** [Una porta pubblica](#r3-one-public-port-for-many-services) ·
  [una mesh di cluster sulla stessa porta](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
  [un'archiviazione di oggetti che conserva byte che non può leggere](#r1-object-storage-that-keeps-bytes-it-cannot-read) ·
  [un broker di log che comprime una sola volta](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
  [un livello di audit che non vede il payload](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
  [host che sanno solo ciò di cui hanno bisogno](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
  [ingestione nelle tue strutture](#r15-ingest-straight-into-your-own-data-structures).
- **App e browser.** [Dashboard in tempo reale](#r7-live-dashboards-and-consoles-in-the-browser) ·
  [job lunghi](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
  [sottoscrizioni con fan-out](#r9-fan-out-subscriptions-with-leases) ·
  [chat e collaborazione](#r18-chat-and-collaboration-rooms-presence-turn-taking) ·
  [un gateway che non ha mai bisogno di aggiornare lo schema](#r6-a-gateway-that-never-needs-a-schema-update).

AdHoc è fatto per sistemi che inviano grandi quantità di dati tra peer che distribuisci e che puoi elencare. Campi di utilizzo
tipici sono il trading e i dati di mercato, i server di gioco, la telemetria e l'IoT, e l'acquisizione di dati industriali e
scientifici. Altri campi tipici sono l'analisi in tempo reale, lo streaming multimediale, le telecomunicazioni, i sistemi di
back-office e i servizi che comunicano tra loro. Anche il protocollo di AdHoc stesso (il collegamento tra AdHocAgent e il
generatore) è una descrizione AdHoc: [`AdhocProtocol.cs`](AdhocProtocol.cs).
[Quando AdHoc non è lo strumento giusto](#when-adhoc-is-not-the-right-tool) indica dove AdHoc è la scelta sbagliata.

<a id="how-adhoc-is-organized"></a>
## Come è organizzato AdHoc

*Pipeline: **descrizione → AdHocAgent → generatore → codice per host → distribuzione → runtime** · Modello: **progetto → host →
connessione → attore → stato → ramo → pack → campo → byte***

Tre immagini spiegano AdHoc nel suo insieme:

- la pipeline, che trasforma una descrizione in codice,
- il modello, che mostra le parti di una descrizione,
- il runtime, su cui viene eseguito il codice generato.

Dopo le tre immagini, una descrizione completa viene spiegata riga per riga.

<a id="the-pipeline-a-description-in-code-for-every-host-out"></a>
### La pipeline: entra una descrizione, esce il codice per ogni host

![La pipeline AdHoc come una U. Il tuo computer è a sinistra, e il cloud AdHoc è a destra. La riga superiore va verso il server. 1: il file di descrizione MyProtocol.cs, un normale file C# in un progetto .NET, che il tuo IDE verifica. 2: AdHocAgent. Compila il file con Roslyn e verifica le regole AdHoc. Si ferma al primo errore, e riscrive le tabelle dei numeri nel file. Una freccia con l'etichetta «caricamento: descrizione + UUID» va verso il cloud. La sua nota dice «nulla lascia la tua macchina finché la descrizione non supera le verifiche». 3: il generatore, un servizio cloud. Crea il codice per ogni host in ogni linguaggio di quell'host, in dieci linguaggi da C a Python. La riga inferiore torna indietro. 4: la cartella ricevuta, con una cartella per ogni linguaggio e per ogni host. Una cartella dell'host contiene gen, lib e demo. 5: la distribuzione, che MyProtocol.md controlla. Porta i file nelle tue cartelle, mantiene il tuo codice con lo smart merge e crea backup con script di ripristino. 6: i tuoi progetti. Costruisci ogni progetto da gen, lib e dal tuo codice. Una freccia tratteggiata va dai tuoi progetti di nuovo alla descrizione, con il testo: descrizione modificata? esegui di nuovo i passaggi 2-5. Sotto, in fase di esecuzione, un Server in C# e un Client in TypeScript si inviano pack come byte attraverso una connessione. I colori mostrano il proprietario: arancione è tuo, grigio è AdHocAgent, viola è il servizio AdHoc, giallo è generato.](docs/img/dev-01-pipeline.it-IT.svg)

| Passaggio | Dove | Cosa succede |
|:--|:--|:--|
| **1. Descrizione** | il tuo IDE | Un normale file C# in un progetto .NET. Lo scrivi con il vocabolario AdHoc di [`Meta.cs`](src/Meta.cs): `Host`, `Connects<L, R>`, attributi di ramo e attributi di campo. Il tuo IDE lo compila e lo verifica mentre scrivi. |
| **2. AdHocAgent** | il tuo computer | AdHocAgent compila la descrizione con Roslyn, la verifica rispetto a tutte le regole AdHoc e si ferma al primo errore. Non invia nulla dal tuo computer finché nella descrizione restano errori.<br>AdHocAgent riscrive anche le **tabelle dei numeri** nel file: le identità di pack, host, connessioni, attori e stati. |
| **3. Generatore** | il cloud AdHoc, o su richiesta un dispositivo nella tua rete | AdHocAgent accede con il tuo UUID volatile personale e carica la descrizione. Il generatore scrive il codice di ogni host, in ogni linguaggio di quell'host.<br>Il dispositivo esegue lo stesso generatore, e le tue descrizioni e il codice generato restano nella tua rete. |
| **4. Cartella ricevuta** | il tuo computer | Una cartella per ogni linguaggio (`InCS`, `InJAVA`, `InTS`) che contiene una cartella per ogni host in quel linguaggio. Una cartella dell'host contiene `gen/` (il codice del protocollo), `lib/` (la libreria di runtime) e `LICENSE-GRANT.md`. |
| **5. Distribuzione** | i tuoi progetti | Un file di istruzioni Markdown porta i file ricevuti nei tuoi progetti. Lo **smart merge** sposta nei nuovi file il tuo codice che si trova nei **punti di inserimento**. Prima che una distribuzione sovrascriva o elimini dei file, AdHocAgent ne crea copie di backup, con script di ripristino. |
| **6. Runtime** | i tuoi programmi | Ogni host è un tuo programma. Lo costruisci dal codice generato, dalla libreria di runtime e dal tuo codice. |

Quando la descrizione cambia, esegui di nuovo i passaggi da 2 a 5. Prima di farlo, `AdHocAgent .\MyProtocol.cs~` può dirti quali
host interessa la modifica ([Report di impatto](#impact-report-which-hosts-an-edit-reaches)).

→ MANUAL: [La pipeline](MANUAL.it-IT.md#the-pipeline-from-a-description-to-running-code) · [AdHocAgent](MANUAL.it-IT.md#adhocagent) ·
[Cosa genera AdHoc per ogni host](MANUAL.it-IT.md#what-adhoc-generates-for-each-host) ·
[Distribuzione e smart merge](MANUAL.it-IT.md#deployment-and-smart-merge)

<a id="the-model-nine-layers-from-the-project-down-to-the-bytes"></a>
### Il modello: nove livelli, dal progetto fino ai byte

![Il modello AdHoc come una scala di nove livelli, dall'alto in basso. Ogni livello mostra il costrutto C# che lo dichiara. Progetto: interface Telemetry, l'intero sistema. Host: struct Sensor : Host, un programma e i suoi linguaggi. Connessione: interface Link : Connects<Sensor, Collector>, il collegamento tra due host. Attore: interface Name : Actor, una conversazione (molte vengono eseguite contemporaneamente). Stato: struct Idle { }, un passaggio che indica chi può inviare cosa adesso. Ramo: [L____________<Waiting, Sensor.Reading>], i pack che un lato può inviare, e lo stato successivo. Pack: class Reading, l'unità che va sul filo. Campo: [MinMax(-40, 125)] short celsius, un valore tipizzato che si riconosce dalla sua posizione. Byte: una striscia con un ID di trasmissione e poi i campi. Delle parentesi raggruppano i pioli in tre gruppi: topologia (chi esiste, chi parla), conversazione (cosa si può inviare e quando) e dati (cosa viene inviato). Due frecce viola tratteggiate terminano sul piolo del pack. Una viene dal piolo del ramo, con l'etichetta «seleziona i pack». L'altra viene dal piolo dell'host, con l'etichetta «dichiara i pack (o lo fa il progetto)». Una nota dice: un ramo non contiene pack. Seleziona pack che sono dichiarati nel progetto o in un host, fuori da tutte le connessioni.](docs/img/dev-01-model-layers.it-IT.svg)

| | Livello | Dichiarato come | Cos'è |
|:--|:--|:--|:--|
| **Topologia** | Progetto | un'`interface` di primo livello in un namespace | l'intero sistema, e il protocollo di tutte le sue parti |
| | Host | `struct Server : Host`, con i suoi linguaggi nel commento di documentazione | un programma del sistema |
| | Connessione | `interface Link : Connects<Client, Server>` | il collegamento tra due host, e tutto ciò che viene inviato attraverso di esso |
| **Conversazione** | Attore | gli stati del corpo di una connessione, oppure `interface Job : Actor` | una conversazione indipendente. Molti attori possono essere eseguiti contemporaneamente su una connessione. |
| | Stato | una `struct` vuota | un passaggio di una conversazione: quali pack ogni lato può inviare adesso |
| | Ramo | un attributo su uno stato: `[L____________<Next, Packs>]`, `[____________r<Packs>]` | i pack che un lato può inviare nello stato, e lo stato che segue dopo l'invio del pack |
| **Dati** | Pack | una `class` | l'unità che viene inviata, ricevuta o archiviata |
| | Campo | un campo di istanza: `[MinMax(-40, 125)] short celsius;` | un valore tipizzato all'interno di un pack |
| | Byte | generati | l'ID di trasmissione del pack, poi i suoi campi |

La scala è più di un annidamento di livelli. Valgono anche due regole:

- **I pack sono dati.** Dichiari i pack nel progetto o in un host, fuori da tutte le connessioni, e un ramo si limita a riferirsi a
  essi. Se un ramo invia un pack, il pack riceve un **ID di trasmissione**: il numero che va prima del pack sul filo. Un pack che
  nessun ramo invia può comunque essere il tipo di un campo.
- **I campi si riconoscono dalla loro posizione, e i nomi non vengono inviati.** Un campo non ha nemmeno un tag. Il generatore
  mantiene due sequenze di campi:
  - tipi primitivi singoli (numeri, `bool`, enumerazioni, Value Pack (pack valore)),
  - stringhe, raccolte, campi di tipo pack e campi nullable.

  L'ordine dei campi in ogni sequenza è il formato sul filo, e le identità di pack e host si trovano nelle tabelle dei numeri.
  Per questo motivo, se rinomini un pack o un host con l'IDE, sul filo non cambia nulla:

  ```csharp
  class Position { float lat; float lon; }                 // distribuito
  class Position { float lon; float lat; }                 // ✗ un altro pack: ogni estremità legge la latitudine dell'altra come longitudine
  class Position { float lat; string? name; float lon; }   // ✗ un altro pack: un nuovo campo, in qualsiasi posizione
  class Place    { float lat; float lon; }                 // ✓ rinominato nell'IDE: lo stesso pack sul filo
  ```

→ MANUAL: [Il modello](MANUAL.it-IT.md#the-model-from-the-project-down-to-the-bytes) ·
[Dai costrutti C# alle entità AdHoc](MANUAL.it-IT.md#from-c-constructs-to-adhoc-entities) ·
[Cosa cambia il filo e cosa no](MANUAL.it-IT.md#what-changes-the-wire-and-what-does-not) ·
[Glossario](MANUAL.it-IT.md#glossary-of-adhoc-terms)

<a id="the-runtime-generated-code-on-two-buffers-per-connection"></a>
### Il runtime: codice generato su due buffer per connessione

![Un host in fase di esecuzione, su tre livelli. In alto, il tuo codice chiama send(pack) e contiene i tuoi gestori. Al centro c'è il codice generato. Contiene una coda di invio dei pack, un trasmettitore e un ricevitore. Il ricevitore associa l'ID a un gestore del pack e legge i campi sul posto. Il codice generato contiene anche la connessione con il suo attore nello stato corrente, con gli slot #region per il tuo codice. In basso c'è la libreria di runtime. Contiene il trasporto (TCP, WebSocket o UDP) con un buffer di invio e un buffer di ricezione di bufferSize byte, e il socket. Il ciclo di trasmissione parte dal socket, che chiede byte. Passa per il trasmettitore e torna al socket. Il trasmettitore scrive l'ID e i campi del primo pack della coda nel buffer di invio. Il ciclo di ricezione va dal socket, attraverso il buffer di ricezione e il ricevitore, fino all'attore e ai tuoi gestori. Un pack va all'host peer come blocchi della dimensione del buffer: blocco 1, blocco 2, blocco 3. Non è mai un unico array di byte. Una legenda dice che ogni ciclo gestisce un evento alla volta e lo completa. I due cicli possono essere eseguiti su thread diversi. Un gestore che si blocca ferma il suo ciclo. La didascalia dice: su questo percorso, la memoria residente è di 2 buffer per ogni connessione più un piccolo stato del serializzatore e del parser. Questo vale per tutte le dimensioni dei pack. La memoria aggiuntiva serve per gli oggetti dei pack concreti, per il journal della consegna garantita e per i contesti dei codec.](docs/img/dev-01-runtime.it-IT.svg)

- **Il socket preleva i byte da inviare.** `send(pack)` mette solo il pack nella coda. Quando il socket può accettare byte, il
  trasmettitore generato scrive l'ID e i campi del pack direttamente nel buffer di invio. Il riempimento successivo continua dal
  punto in cui si è fermato il precedente, se necessario a metà di un campo. Un pack non esiste mai come un unico array di byte.
- **Il ricevitore inizia dai primi byte.** Il ricevitore legge l'ID del pack e seleziona il gestore generato di quel pack, che legge
  i campi nella loro posizione nel buffer di ricezione. Se il buffer finisce a metà di un valore, la parte arrivata attende in un
  piccolo stato del parser.
- **La memoria non aumenta con la dimensione del pack.** Una connessione ha un buffer di invio, un buffer di ricezione e un piccolo
  stato. Il tuo codice imposta la dimensione dei buffer (in C#, il valore predefinito è 1.024 byte). Uno status di 64 byte e uno
  `Stream` di un gigabyte passano per gli stessi due buffer. Gli oggetti dei pack, il journal della consegna garantita e i contesti
  degli stadi di compressione e di crittografia sono conteggiati a parte.
- **Due cicli, un evento alla volta.** Ogni direzione gestisce i propri eventi (pack e timeout) uno alla volta, e completa ogni
  evento prima del successivo. I gestori di una direzione non entrano mai in concorrenza e non richiedono lock. Solo lo stato che
  le due direzioni condividono richiede coordinamento.
- **`send` restituisce un booleano. Controllalo.** `true` significa che il pack è nella coda di invio. `false` significa che il pack
  non è entrato nella coda e non verrà inviato. Il più delle volte la coda è piena. La connessione può anche essere chiusa o in
  chiusura. Non ignorare mai `false`. A volte la risposta giusta è attendere in un ciclo finché la coda non ha uno slot libero. Se
  la connessione si chiude, smetti di attendere. Fallo solo su un thread tuo, mai dentro un gestore. In molti runtime (Java,
  TypeScript, un host senza sistema operativo), il thread che esegue i gestori di una connessione invia anche i suoi byte. Un
  gestore che attende uno slot libero attende sé stesso, e il processo si blocca.
- **Una valanga di pack viaggia come un solo pack.** La coda di invio ha un numero fisso di slot (`[SendQueue]`: 128 per
  impostazione predefinita, 32 in TypeScript e Dart). Alcuni eventi producono in un colpo solo una valanga di pack: un giocatore si
  teletrasporta in mezzo a una folla, un client si riconnette con mille sottoscrizioni, una scansione trova molte modifiche. Non
  consegnare questa valanga a `send` un pack alla volta, e non allungare la coda per un picco raro. Individua questi eventi quando
  progetti il protocollo e dichiara un pack che porti l'intera valanga nelle sue raccolte, un array per ogni tipo di elemento.
  Questo pack occupa un solo slot della coda, e il suo ID viene inviato una volta sola. Per quanto sia grande, passa per il buffer
  di invio a porzioni, come qualsiasi altro pack.

Il programma di un host ha quattro parti:

- il codice generato, che ogni generazione sostituisce,
- la libreria di runtime, che viene copiata senza modifiche,
- il tuo codice nei punti di inserimento, che lo smart merge conserva,
- il tuo codice intorno al codice generato, che resta tuo.

Vedi [Cosa scrivi tu e cosa viene generato](#what-you-write-and-what-is-generated).
[Lettura sul posto, memoria costante](#read-in-place-constant-memory) confronta questo modello con i corpi di testo interi.
[Il motore di runtime](#the-runtime-engine-bytes-pulled-through-two-buffers) spiega i tempi e i thread.

→ MANUAL: [Il modello di runtime: un buffer per direzione](MANUAL.it-IT.md#the-runtime-model-one-buffer-per-direction) ·
[Codice generato e il tuo codice in fase di esecuzione](MANUAL.it-IT.md#generated-code-and-your-code-at-runtime)

<a id="what-a-description-looks-like"></a>
### Com'è fatta una descrizione

Il [negozio all'inizio di questa pagina](#adhoc) è una descrizione completa che supera tutte le verifiche di AdHocAgent. L'elenco
seguente mostra cosa diventa ogni parte e cosa succede in fase di esecuzione:

![Cosa diventa la descrizione Shop. A sinistra c'è la descrizione in forma breve, senza parentesi graffe, commenti di documentazione e tabelle dei numeri. È una scheda di codice arancione con il titolo «Shop.cs - l'intero sistema» e sette indicatori numerati. 1: struct Client : Host, InTS e InCS. 2: struct Server : Host, InJAVA. 3: [MinMax(1, 100)] byte quantity in class Order. 4: [Resumable(30 * 60)] su interface Link : Connects<Client, Server>. 5: l'attributo di ramo dello stato Start, [L____________<Shopping, Client.Login>]. 6: la riga RPC (L____________, Pong) ping(Ping req). 7: interface Orders : Resumable<Client, Client.Order>. A destra c'è cosa viene generato e cosa succede in fase di esecuzione. In alto ci sono tre schede gialle degli host: Client in TypeScript, Client in C#, Server in Java. Ogni scheda contiene i pack, la connessione Link, la sua macchina a stati e l'attore ping. Al centro c'è una macchina a stati, generata in entrambi gli host. Da Start, Login dal client porta a Shopping. In Shopping, un ciclo per Order dal client e un ciclo per Welcome e Accepted dal server mantengono lo stato. Tutti gli altri pack vengono rifiutati prima dell'invio. Accanto c'è ping: un attore per ogni chiamata, preso da un pool, che passa per Call, Ping, Reply, Pong, End. La risposta va al chiamante. Sotto c'è un Order senza nota sul filo, come una striscia. Contiene l'ID, item in 8 byte, quantity in un byte con 7 bit usati e un byte di bit null. Sono 10 byte dopo l'ID, senza nomi e senza tag. Una nota assente costa 1 bit. In basso c'è una linea temporale. Sul socket 1 gli ordini O1 e O2 arrivano, e O3 va perso durante il transito. La sessione viene sospesa per 30 minuti al massimo, con i suoi attori, gli stati, i tuoi oggetti e il journal. Sul socket 2 il client invia Login con il suo ID di sessione, e il server chiama reclaim. La conversazione è di nuovo in Shopping, e O3 viene inviato di nuovo una volta. Il codice del server vede O1, O2 e O3, ciascuno una volta, in ordine.](docs/img/readme-shop-walkthrough.it-IT.svg)

- **Progetto e host.** `Shop` è il progetto. Il suo namespace diventa il namespace radice (o il package) del codice generato.
  `Client` e `Server` sono host: i programmi del sistema. I commenti di documentazione degli host indicano i loro linguaggi:
  TypeScript e C# per il client, Java per il server.
- **Pack.** Ogni classe qui è un pack, e ogni host dichiara i pack che invia. `Ping` e `Pong` sono un'eccezione: sono dichiarati
  nel progetto, quindi sono pack comuni che ogni host può usare. `[MinMax(1, 100)]` dà a `quantity` 100 valori possibili, quindi
  usa 7 bit. Come tutte le stringhe, `note` può essere assente, e un `note` assente costa un bit null. Un `Order` senza nota occupa
  10 byte dopo il suo ID del pack, senza nomi di campo né tag. Sono 8 byte per `item`, uno per i bit di `quantity` e uno per i bit
  null.
- **Connessione e rami.** `Link` collega `Client`, l'host sinistro, e `Server`, l'host destro. Nel nome di un ramo, `L` o `l`
  significa che invia l'host sinistro, e `R` o `r` significa che invia l'host destro. Una lettera maiuscola porta la conversazione
  allo stato indicato per primo, e una lettera minuscola mantiene lo stato. Su uno stato metti queste cinque forme:

  | Ramo | Chi invia | Dopo il pack |
  |:--|:--|:--|
  | `[l____________<Packs>]` | l'host sinistro | lo stato resta |
  | `[L____________<Next, Packs>]` | l'host sinistro | entrambi i lati passano a `Next` |
  | `[____________r<Packs>]` | l'host destro | lo stato resta |
  | `[____________R<Next, Packs>]` | l'host destro | entrambi i lati passano a `Next` |
  | `[_____lr_____<Packs>]` | uno dei due host | lo stato resta |

  `Packs` è un pack o una tupla, ad esempio `(Order, Cancel)`. `Next` può essere anche `End` (l'istanza di un attore termina) o
  `Close` (la connessione si chiude).
- **Stati.** La conversazione inizia in `Start`, il primo stato dichiarato. In `Start` solo il client può inviare, e può inviare
  solo `Login`, che porta entrambi i lati a `Shopping`. In `Shopping` il client invia ordini, e il server invia `Welcome`,
  `Accepted` e `Catalog`, tutte le volte che serve. Entrambi gli host ricevono questa macchina a stati, e un pack che lo stato
  corrente non consente viene rifiutato prima dell'invio.
- **RPC.** `ping` dichiara una richiesta e la sua risposta in una riga. AdHocAgent la trasforma in un attore separato con gli stati
  `Call` e `Reply`. Ogni chiamata è un'istanza presa da un pool, quindi molte chiamate possono essere in corso insieme alla
  conversazione del negozio. Ogni `Pong` va al codice che ha inviato la richiesta.
- **Sessione.** Con `[Resumable(30 * 60)]`, un socket perso non termina la sessione. Una sessione identificata viene sospesa per un
  massimo di 30 minuti, con i suoi attori, i suoi stati e gli oggetti che il tuo codice ha associato. Il client si riconnette ed
  esegue di nuovo il login con l'ID di sessione che ha ricevuto in `Welcome`. Il gestore `Login` del server chiama `reclaim`, e la
  conversazione continua in `Shopping`.
- **Ordini garantiti.** `Resumable<Client, Client.Order>` fa sì che il client conservi ogni `Order` in un journal finché il server
  non lo conferma. Dopo la rivendicazione, il client reinvia gli ordini persi durante il transito. Il codice del server vede ogni
  ordine una volta, in ordine.
- **Tabelle dei numeri.** Alla prima esecuzione, AdHocAgent scrive due tabelle sopra `interface Shop`. La prima tabella assegna i
  numeri ai pack, e gli ID di trasmissione ai sette pack che i rami inviano. La seconda tabella assegna i numeri al progetto, ai
  suoi host, alla sua connessione e ai suoi attori. Il listato sopra non mostra le due tabelle né i brevi segni che AdHocAgent
  aggiunge agli attributi di ramo.

`AdHocAgent .\Shop.cs` riceve tre cartelle degli host: `InTS/Client`, `InCS/Client` e `InJAVA/Server`. Ogni cartella contiene `gen/`,
`lib/` e `LICENSE-GRANT.md`. Ogni parte di questo file ha una sezione in [Funzionalità](#capabilities).
[Primi passi](#getting-started) mostra la prima esecuzione passaggio per passaggio.

→ MANUAL: [Il file di descrizione](MANUAL.it-IT.md#the-description-file) · [Pack](MANUAL.it-IT.md#packs) ·
[Restringere un campo con MinMax](MANUAL.it-IT.md#narrowing-a-primitive-field-with-minmax) ·
[Rami e attributi di ramo](MANUAL.it-IT.md#branches-and-the-branch-attributes) · [Metodi RPC](MANUAL.it-IT.md#rpc-methods) ·
[Identità e rivendicazione](MANUAL.it-IT.md#identity-and-reclaim) · [Consegna garantita](MANUAL.it-IT.md#guaranteed-delivery) ·
[Tabelle dei numeri](MANUAL.it-IT.md#numbers-tables)

<a id="why-a-binary-protocol-not-http"></a>
## Perché un protocollo binario e non HTTP

*Un confronto tra due approcci: richiesta/risposta con corpi di testo, e i pack binari di AdHoc su connessioni di lunga durata. Ogni
numero di AdHoc qui sotto è calcolato in base alle regole di [MANUAL.md](MANUAL.it-IT.md).*

Richiesta/risposta con un corpo di testo è facile da leggere e permette di iniziare rapidamente, ma ogni messaggio ne paga il costo:

- i nomi dei campi vanno in ogni messaggio,
- un parser legge ogni byte molte volte,
- l'intero corpo è in memoria,
- il server può solo rispondere,
- dopo una connessione interrotta, il risultato di alcune richieste non è noto.

AdHoc usa un approccio diverso. I pack sono binari, entrambe le estremità conoscono il loro layout in anticipo, e una connessione
trasporta conversazioni intere. AdHoc genera il codice che rende tutto questo facile quanto l'approccio testuale.

| | Richiesta/risposta, corpo di testo | AdHoc |
|:--|:--|:--|
| Un campo sul filo | il suo nome, poi il suo valore scritto come testo | solo il suo valore, nei bit che servono al suo intervallo dichiarato |
| Come si legge un messaggio | mettere il corpo in un buffer, suddividerlo in token, confrontare i nomi, convertire le cifre, costruire gli oggetti | ogni campo viene letto dal buffer di ricezione quando arriva |
| Memoria per un messaggio | aumenta con il messaggio | due buffer fissi per ogni connessione, per tutte le dimensioni |
| Chi può inviare | il client chiede, il server risponde | ogni lato, in molte conversazioni contemporaneamente |
| Regole dello scambio | verificate di nuovo a mano in ogni gestore | una macchina a stati generata, la stessa su entrambe le estremità |
| Una connessione interrotta | richieste con risultato sconosciuto, tentativi ripetuti, duplicati | la sessione viene sospesa e poi continua. I pack che selezioni arrivano una volta, in ordine. |
| Dati grandi o senza fine | un corpo intero. Il contenuto binario viene codificato di nuovo come testo. | un campo `Stream` a blocchi, attraverso gli stessi due buffer |
| Instradamento e versioni | host, percorso e versione in ogni richiesta | su una porta condivisa, un byte per ogni socket. Su una porta dedicata, nessuno. |

<a id="fewer-bytes-on-the-wire"></a>
### Meno byte sul filo

Sul filo, un pack è il suo ID seguito dai suoi campi, senza spazi vuoti, senza nomi, senza tag e senza lunghezza. Un campo si
riconosce dalla sua posizione, e il suo intervallo dichiarato ne imposta la larghezza. Il pack `Reading` qui sotto è un esempio
svolto del MANUAL:

```csharp
class Reading
{
    string?                 label;
    ushort                  sensor;
    [MinMax(-11, 75)] short celsius;   // 87 valori: 7 bit
    bool                    alarm;     // 1 bit
    [X(2_000, 20_000)] int  pressure;  // un varint misurato da 20 000
    uint?                   sequence;  // assente: un bit null
    [D(16)] ushort[,]       samples;   // al massimo 16 elementi: una lunghezza di 1 byte
}
```

Imposta `label = "ok"`, `sensor = 513`, `celsius = 20`, `alarm = true`, `pressure = 20 001`, `samples = [1, 2]`, e lascia
`sequence` assente. Allora il pack occupa **15 byte**, con un ID del pack di un byte. Gli stessi dati come corpo di testo occupano
**86 byte**: `{"label":"ok","sensor":513,"celsius":20,"alarm":true,"pressure":20001,"samples":[1,2]}`. Di questi byte, 56 sono i
nomi dei campi con le virgolette e i due punti. Inviato come richiesta, questo corpo richiede anche una riga di richiesta minima e
le intestazioni: `POST /r HTTP/1.1`, `Host: h`, `Content-Length: 86` (49 byte). La risposta minima alla richiesta è
`HTTP/1.1 204 No Content` (27 byte). Il totale è di **162 byte**, più di dieci volte tanto.

![Un Reading inviato in due modi, disegnato in scala. In alto c'è uno scambio richiesta/risposta di 162 byte. Contiene una riga di richiesta minima e le intestazioni di 49 byte, un corpo di testo di 86 byte e una risposta minima di 27 byte. Nel corpo di testo, 56 byte sono i nomi dei campi con le virgolette e i due punti. In basso c'è lo stesso Reading come pack AdHoc di 15 byte, ingrandito byte per byte. Contiene l'ID del pack, sensor in 2 byte, e celsius e alarm in un byte di campi di bit. Poi contiene un secondo byte di campi di bit con il bit di lunghezza di pressure, l'unico byte di payload di pressure e un byte di bit null. Per ultimi ci sono label «ok» in 3 byte e samples in 5 byte. AdHoc non invia alcuna risposta se il protocollo non ne dichiara una.](docs/img/readme-bytes-vs-text.it-IT.svg)

Queste regole danno i 15 byte:

- **L'intervallo di un campo primitivo ne imposta la larghezza, non il tipo.** `[MinMax]` memorizza `value - min`. Un'estensione
  inferiore a 128 diventa un campo di bit di pochi bit, impacchettato insieme agli altri campi di bit del pack. Un'estensione fino a
  255 usa un byte. Un'estensione più ampia usa esattamente il numero di byte che le serve: 80.000 valori usano 3 byte.
- **Un varint si misura dal punto in cui si concentrano i suoi valori.** `[A]`, `[V]` e `[X]` indicano un minimo, un massimo o un
  centro. Sul filo va solo la distanza da quel punto. `pressure = 20 001` costa un byte di payload e un bit di lunghezza, mentre il
  testo `20001` costa cinque byte. L'intervallo dichiarato è un limite rigido. In `[X]`, prima viene il limite e poi il centro:

  ```csharp
  [A(1_000, 9_000)]  short chunk_len;   // per lo più vicino al minimo 1 000: inviato come value - 1 000
  [V(30_000, 0)]     int   lease;       // per lo più vicino al massimo 30 000: inviato come 30 000 - value
  [X(2_000, 20_000)] int   pressure;    // ✓ 18 000 … 22 000 intorno a 20 000
  [X(50, 20_000)]    int   pressure;    // ✗ solo 19 950 … 20 050, e rifiutato: un'estensione che sta in un byte richiede [MinMax]
  ```
- **I valori mantengono la loro larghezza naturale.** Un `DateTime` occupa 6 byte, mentre il testo `2026-10-04T20:57:49.014Z`
  occupa 24 byte. Un `DateTimeDef` per 50 anni con una precisione di un secondo occupa 4 byte. Uno SHA-256 in `[D(32)] Binary[]`
  occupa esattamente 32 byte, ma 64 byte come testo esadecimale. Un valore assente costa un bit null, o un codice libero in un
  campo di bit.
- **Un pack piccolo diventa un intero.** Se i campi di un pack stanno in 64 bit, il pack è un Value Pack. Il generatore lo
  implementa come un singolo tipo primitivo, senza oggetto (in TypeScript, solo finché sta in 53 bit). Un Value Pack scrive gli
  stessi byte in ogni linguaggio.

→ MANUAL: [Il layout di un pack sul filo](MANUAL.it-IT.md#the-layout-of-a-pack-on-the-wire) ·
[Restringere un campo con MinMax](MANUAL.it-IT.md#narrowing-a-primitive-field-with-minmax) ·
[Varint](MANUAL.it-IT.md#varint-declaring-where-values-cluster) · [Tipi di tempo](MANUAL.it-IT.md#time-types) · [Binary](MANUAL.it-IT.md#binary) ·
[Valori assenti](MANUAL.it-IT.md#absent-values-on-the-wire) · [Value Pack](MANUAL.it-IT.md#value-packs)

<a id="read-in-place-constant-memory"></a>
### Lettura sul posto, memoria costante

Di solito, un ricevitore legge un corpo di testo in molti passaggi. Il ricevitore:

- attende l'intero corpo,
- lo suddivide in token,
- trova le chiavi per nome,
- converte le cifre,
- rimuove l'escape dalle stringhe,
- costruisce un albero generico,
- copia l'albero in oggetti tipizzati.

Ogni passaggio legge di nuovo ogni byte, e la maggior parte dei passaggi alloca memoria.

Un ricevitore AdHoc fa una sola passata. Legge l'ID del pack e seleziona il gestore generato, che legge ogni campo
direttamente dal buffer di ricezione, nella sua posizione dichiarata. La decodifica non attende mai l'intero pack. Una stringa va
sul filo come le sue unità di codice UTF-16, ciascuna come un piccolo varint, quindi non viene mai convertita in UTF-8 e viceversa.

Il trasmettitore funziona allo stesso modo, nella direzione opposta. `send` mette solo il pack nella coda, e il trasmettitore
scrive il pack nel buffer di invio quando il socket può accettare byte. Il runtime non crea mai un array di byte per l'intero pack
serializzato, né prima dell'invio né dopo la ricezione. Entrambe le direzioni lavorano a porzioni del buffer del socket, e questo
buffer può essere di soli **256 byte**. Un pack di 1 GB passa per un buffer di 256 byte allo stesso modo di un pack di
10 byte.

Un pack astratto non ha alcun oggetto generato. Quando il pack viene inviato, il codice generato legge ogni campo dalla tua
struttura. Quando il pack viene ricevuto, il codice generato scrive ogni campo nella tua struttura.

![Due percorsi di ricezione, da sinistra a destra. Il percorso testuale ha questi stadi: socket, l'intero corpo in un buffer, tokenizer, ricerca delle chiavi per nome, conversione delle cifre e rimozione dell'escape. Poi vengono un albero generico, un oggetto tipizzato e la convalida. Un punto rosso si trova su ogni stadio che alloca memoria o copia di nuovo i byte. Il percorso AdHoc ha questi stadi: socket, un buffer di ricezione riutilizzato, e l'ID del pack che seleziona il gestore generato. Poi ogni campo viene letto nella sua posizione dichiarata, nel tuo oggetto o attraverso i tuoi setter. Se il buffer finisce a metà di un valore, la parte arrivata attende in un piccolo stato del parser.](docs/img/readme-parse-paths.it-IT.svg)

Per questo motivo, la memoria dipende dalla connessione, non dal pack. Una connessione ha un buffer di invio e un buffer di
ricezione, e il tuo codice ne seleziona la dimensione (in C#, il valore predefinito è 1.024 byte). Il runtime non alloca mai un
buffer della dimensione di un pack, in nessuna delle due direzioni. Un campo `Stream` di 1 GB usa gli stessi due buffer del
`Reading` di 15 byte. Sul percorso di serializzazione, 10.000 connessioni con buffer di 1 KB usano circa 20 MB.

Un pack può essere più grande della memoria di ogni host. Per consentirlo, metti la parte principale del pack in campi `Stream`, o
in un pack astratto che il tuo codice riempie pezzo per pezzo. Quando un sink non può accettare altri dati, il trasporto ferma le
letture dal socket. I dati non letti allora attendono nella rete, non in memoria.

![Memoria usata per un messaggio, confrontata con la dimensione del messaggio. Entrambi gli assi hanno scale logaritmiche da 1 KB a 1 GB. Un corpo di testo intero è una linea diagonale che sale: la memoria aumenta con il messaggio. AdHoc è una linea piatta all'altezza di due buffer per ogni connessione. Un pannello laterale riporta questi fatti. 10.000 connessioni con buffer di 1 KB usano circa 20 MB. Un campo Stream di 1 GB usa gli stessi due buffer. Un sink pieno ferma le letture, quindi i dati attendono nella rete. Gli oggetti dei pack, i journal di consegna e i contesti dei codec sono conteggiati a parte.](docs/img/readme-constant-memory.it-IT.svg)

Una parte della memoria è fuori da questo percorso, e il MANUAL la elenca:

- gli oggetti dei pack concreti,
- i journal della consegna garantita,
- i contesti degli stadi di compressione e di crittografia.

→ MANUAL: [Il modello di runtime: un buffer per direzione](MANUAL.it-IT.md#the-runtime-model-one-buffer-per-direction) ·
[Ricezione](MANUAL.it-IT.md#receiving-bytes-are-consumed-where-they-land) · [Invio](MANUAL.it-IT.md#sending-the-transport-pulls-the-bytes) ·
[Memoria sul percorso di serializzazione](MANUAL.it-IT.md#memory-on-the-serialization-path) ·
[Stringhe sul filo](MANUAL.it-IT.md#strings-and-lengths-on-the-wire) ·
[Pack astratti](MANUAL.it-IT.md#abstract---your-code-holds-the-data)

<a id="both-sides-speak-many-conversations-at-once"></a>
### Entrambi i lati parlano, molte conversazioni contemporaneamente

In richiesta/risposta, solo il client può inviare per primo. Per ricevere gli eventi del server, il client deve eseguire il
polling, tenere aperte delle richieste o usare un secondo canale con un proprio protocollo e un proprio login. Le operazioni
parallele diventano richieste parallele, e il tuo codice deve associarle a mano alle loro risposte.

Su una connessione AdHoc, ogni ramo indica il lato che invia. `l`/`L` è l'host sinistro, `r`/`R` è l'host destro, e
`_____lr_____` è uno dei due host. Un attore gruppo di funzioni dà a ogni lato funzioni unidirezionali sempre disponibili, senza
istanze di attore da creare o seguire:

```csharp
interface Notify : Actor
{
    [____________r<(Note, Alert)>]   // il server invia di sua iniziativa, quando vuole
    struct Messages { }

    [l____________<Flag>]            // il dispositivo invia, quando vuole
    struct Flags { }
}
```

Molti attori su una connessione sono conversazioni indipendenti. Ad esempio, un trasferimento di file può essere eseguito in un
attore e una chat in un altro, sullo stesso socket.

Dove richiesta/risposta è adatto, usa un metodo RPC come `(L____________, Pong) ping(Ping req);`. Quando il pool ha istanze pronte,
nessuno dei due lati alloca un oggetto attore per ogni chiamata. Anche il server può essere il lato che invia la richiesta.

![Due linee temporali. A sinistra c'è richiesta/risposta. Il client interroga il server più e più volte. Un'interrogazione non trova nulla di nuovo. Poi sul server si verifica un evento, e l'evento attende (lo mostra una clessidra) finché l'interrogazione successiva non lo riceve. L'alternativa è un secondo canale con un proprio protocollo e un proprio login. A destra c'è una connessione AdHoc tra un dispositivo e un server. I pack vanno in entrambe le direzioni, mescolati, con un colore per ogni conversazione. Un login e un Reading sono in Actor0. Note e Alert dal server e un Flag dal dispositivo sono nel gruppo di funzioni Notify. Job, Progress e Done sono in un job con stati. Una chiamata ping ha la sua risposta Pong. Tutto questo passa su un solo socket, con un solo login e senza polling.](docs/img/readme-push-vs-request.it-IT.svg)

→ MANUAL: [Rami e attributi di ramo](MANUAL.it-IT.md#branches-and-the-branch-attributes) ·
[Attore gruppo di funzioni](MANUAL.it-IT.md#function-group-actor) ·
[Attori: conversazioni indipendenti](MANUAL.it-IT.md#actors-independent-conversations-on-one-connection) ·
[Metodi RPC](MANUAL.it-IT.md#rpc-methods) · [Quattro tipi di attore](MANUAL.it-IT.md#four-kinds-of-actor)

<a id="a-conversation-with-rules-not-stateless-calls"></a>
### Una conversazione con regole, non chiamate senza stato

Una chiamata senza stato porta con sé il proprio contesto, quindi ogni gestore deve ripetere a mano le stesse verifiche. Questo
client ha eseguito il login? Questo passaggio è consentito ora? È una copia in ritardo di un passaggio precedente?

In AdHoc, le regole fanno parte della descrizione. Gli stati sono struct vuote, e i rami dichiarano quali pack può inviare ogni
lato e a quale stato porta ogni pack. Entrambi gli host ricevono la stessa macchina a stati generata e passano allo stato
successivo con lo stesso pack, senza pack aggiuntivi:

```csharp
interface Work : Actor
{
    int Actor.MaxActiveInstances => 4;   // fino a quattro job contemporaneamente su una connessione

    [____________R<Running, Job>]        // il server avvia un job
    struct Start { }

    [l____________<Progress>]            // il dispositivo segnala l'avanzamento, un numero qualsiasi di volte
    [L____________<End, Done>]           // ... e termina il job
    struct Running { }
}
```

Lo stato corrente verifica ogni pack prima dell'invio. Se lo stato non consente il pack, rifiuta il pack come
`DISCARDED_BYSTATE`. Sul lato ricevente, un ID inatteso va al gestore degli errori del ricevitore. In un attore con istanze, ogni
pack ha un'epoch di 4 bit, e il ricevitore usa l'epoch per scartare i pack in ritardo di uno stato precedente. Un gestore riceve il
trasmettitore dello stato successivo, quindi può rispondere solo con i pack che lo stato successivo consente. `[Deadline]` e
`[Idle]` terminano un'istanza bloccata, ma lasciano la connessione com'è.

Solo il lato che **guida** uno stato può portare la conversazione allo stato successivo. Il leader è il lato i cui rami in quello
stato hanno una lettera maiuscola. L'altro lato può inviare solo i pack stazionari dello stato. Due leader in uno stato causano una
race condition, e AdHocAgent rifiuta uno stato di questo tipo:

```csharp
[l____________<Progress>]
[L____________<End, Done>]
[____________R<End, Abort>]    // ✗ "has transitions of both sides, L____________ and ____________R: one side leads a state"
struct Running { }

[l____________<Progress>]
[____________r<Abort>]         // ✓ il server chiede soltanto: Abort è un pack stazionario
[L____________<End, Done>]     //   e il dispositivo, che guida Running, lo termina
struct Running { }
```

![A sinistra ci sono le chiamate senza stato: tre richieste (start, progress, done). Ogni richiesta esegue gli stessi passaggi scritti a mano, in arancione, intorno a un'unica azione grigia: caricare la sessione, verificare il login, verificare la fase, agire, salvare. A destra c'è un attore AdHoc. Il dispositivo e il server hanno ciascuno una replica della stessa macchina a stati generata: Start, Running, End. Entrambi i lati passano da Start a Running con l'unico pack Job. Restano in Running con Progress. Con Done passano a End, che libera la coppia. Sotto ci sono due croci rosse. Primo: un Done inviato mentre l'attore è ancora in Start viene rifiutato come DISCARDED_BYSTATE prima di partire. Secondo: un pack in ritardo di uno stato precedente ha un'epoch vecchia, e il ricevitore lo scarta.](docs/img/readme-conversation-vs-calls.it-IT.svg)

→ MANUAL: [Stati](MANUAL.it-IT.md#states-the-phases-of-a-conversation) ·
[Il lato che guida uno stato](MANUAL.it-IT.md#the-side-that-leads-a-state) ·
[Cosa produce il generatore per attori e stati](MANUAL.it-IT.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline e Idle](MANUAL.it-IT.md#per-instance-timers-deadline-and-idle)

<a id="sessions-and-delivery-that-survive-a-lost-socket"></a>
### Sessioni e consegna che sopravvivono a un socket perso

Quando una connessione richiesta/risposta si interrompe, il risultato di alcune richieste non è noto. Il server le ha ricevute? Le
ha applicate? Ogni nuovo tentativo può causare un duplicato, quindi i servizi aggiungono chiavi di idempotenza, tabelle di
deduplicazione e un nuovo login a ogni riconnessione.

`[Resumable(seconds)]` separa una sessione dal suo socket. Se il socket di un peer identificato va perso e il tuo codice non lo ha
chiuso, la sessione viene sospesa. Gli attori della sessione, i loro stati e tutto ciò che il tuo codice ha associato a essi
restano, senza socket e senza buffer. Il peer si riconnette, esegue il login come al solito, rivendica la sessione e continua nello
stesso stato.

`Resumable<HOST, PACKS>` aggiunge la consegna garantita per i pack che indichi: questi pack arrivano una volta e in ordine, anche
attraverso un socket perso. Su una connessione `[UDP(seconds)]`, tutti i pack sono a consegna garantita in entrambe le direzioni, e tu elenchi
solo i pack che possono andare persi.

```csharp
[Resumable(30 * 60)]                                                // una sessione persa attende il suo peer per 30 minuti
interface Link : Connects<Device, Server>
{
    // ... stati e attori ...
    interface FromDevice : Resumable<Device, (Reading, Done)> { }   // questi arrivano una volta, in ordine
}
```

Il codice generato rileva e ripara un collegamento perso senza l'aiuto del tuo codice:

```csharp
[ReceiveTimeout(30)]                    // un peer silenzioso sul socket per 30 s non c'è più (60 s se non dichiarato)
interface Chat : Connects<Client, Server> { /* ... */ }
```

- **Un collegamento silenzioso non è un collegamento morto.** Non scrivi un heartbeat. Su un collegamento inattivo, il pack di
  servizio generato `Pulse_` (un byte) fa sapere al peer che il collegamento è attivo. Un collegamento che trasporta pack non invia
  `Pulse_`.
- **Il client si riconnette automaticamente.** Un client avvia di nuovo la connessione, con backoff, se la sua sessione sospesa
  deve ancora inviare byte garantiti. Avvia di nuovo la connessione anche se il suo collegamento diventa quasi troppo lento da
  usare mentre la sessione ne ha bisogno.

→ MANUAL: [Timeout della connessione](MANUAL.it-IT.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[Quando il client avvia di nuovo la connessione da solo](MANUAL.it-IT.md#when-the-client-dials-again-by-itself)

![Una sessione sopra due socket. Il socket 1 va perso mentre i pack 4 e 5 sono in transito. La sessione, con il suo attore nello stato Working, viene sospesa per un massimo del numero di secondi dichiarato. Sul socket 2, il peer esegue il login e rivendica la sessione. L'attore continua nello stesso stato. I pack 4 e 5 vengono inviati di nuovo dal journal del mittente, prima di 6 e 7. Il tuo codice vede ogni pack una volta, in ordine.](docs/img/tldr-session.it-IT.svg)

La garanzia ha un costo noto. Il mittente copia ogni pack garantito in un journal. I byte più recenti sono in memoria, e il sistema
li mappa su un file. Gli altri byte vanno in file di 4 MB, fino a `resumable_megabytes` (per impostazione predefinita, 100 MB).

Sul filo, il ricevitore invia un `Confirm_` per ogni 64 KiB di pack garantiti. `Confirm_` è un pack di servizio composto solo dal
suo ID: 1 byte con un ID di un byte, circa lo 0,002 %. I pack di servizio vengono generati per il progetto automaticamente, quindi
non li dichiari. Il pack garantito in sé non trasporta byte per la garanzia. In richiesta/risposta, gli stessi 64 KiB di letture da
15 byte sono 4.369 richieste, e ogni richiesta attende la propria risposta.

<details>
<summary>Il journal dopo un crash o un'interruzione di corrente</summary>

Il journal è in file a partire dal primo socket di una sessione identificata. Dopo un crash, una terminazione forzata o un riavvio,
il processo successivo può riprendere la sessione da questi file. La sessione allora continua dal punto in cui si è fermato
l'ultimo processo. Se imposti `int resumable_sync_ms => 10;` accanto a `resumable_megabytes`, una sessione può continuare anche
dopo un'interruzione di corrente. Allora il runtime scrive il journal fino al disco:

- quando un pack è completo e l'ultima sincronizzazione risale a 10 ms fa o prima,
- quando la coda diventa vuota.

Su un disco NVMe, una sincronizzazione costa 0,3-0,5 ms, e nulla la attende. Con `resumable_sync_ms`, un'interruzione di corrente
può far perdere solo i pack degli ultimi 10 ms, e il ricevitore viene informato che questi pack sono persi. Senza
`resumable_sync_ms`, un'interruzione di corrente termina la sessione.

</details>

![Il costo per confermare 64 KiB di pack garantiti da 15 byte, come due barre su un'unica scala di 1 px per 160 byte. Richiesta/risposta: 4.369 risposte di almeno 27 byte ciascuna, 117.963 byte in totale. AdHoc: un pack di servizio Confirm_, composto solo dall'ID del pack. È 1 byte, circa lo 0,002 percento dei dati, ed è più sottile di un pixel in questa scala. I pack di servizio vengono generati per il progetto, e i pack stessi non trasportano byte per la garanzia.](docs/img/readme-ack-cost.it-IT.svg)

→ MANUAL: [Che cos'è una sessione](MANUAL.it-IT.md#what-a-session-is) · [Sospensione di una sessione](MANUAL.it-IT.md#parking-a-session) ·
[Identità e rivendicazione](MANUAL.it-IT.md#identity-and-reclaim) · [Consegna garantita](MANUAL.it-IT.md#guaranteed-delivery) ·
[Quanto costa la garanzia](MANUAL.it-IT.md#what-the-guarantee-costs) · [Connessioni UDP](MANUAL.it-IT.md#udp-connections)

<a id="streams-instead-of-whole-bodies"></a>
### Flussi invece di corpi interi

Un corpo richiesta/risposta è un'unica unità intera. Il contenuto binario in un corpo di testo deve essere codificato di nuovo, e
base64 trasforma 1 GiB in circa 1,33 GiB. Un feed in diretta senza fine non può entrare affatto in una richiesta.

Un campo `Stream` va sul filo come blocchi: `[len][data] … [0x0000]`. Il runtime legge la tua sorgente direttamente nel buffer del
socket e scrive nel tuo sink. Il mittente non ha bisogno della dimensione totale all'inizio, e il flusso termina quando termina la
sua sorgente. Poiché il solo framing indica la fine del flusso, un relay può inoltrarlo e un archivio può conservarlo, e nessuno
dei due decodifica nulla. Il framing costa 2 byte per ogni blocco, circa lo 0,2 % con buffer di 1 KB. `[S(N)]` imposta un limite
massimo sul flusso, ed entrambi i lati applicano il limite.

```csharp
class Upload
{
    [D(+255)]          string name;
    [S(1_000_000_000)] Stream bytes;   // fino a 1 GB, attraverso gli stessi due buffer del socket
}
```

![A sinistra c'è un file di 1 GiB come corpo di testo. La barra diventa più lunga di un terzo quando base64 lo codifica di nuovo. L'intero corpo è in un unico riquadro di memoria, oppure va in un file temporaneo. A destra c'è lo stesso file come campo Stream di AdHoc. La tua sorgente alimenta un buffer del socket di dimensione fissa. Una sequenza di blocchi va al tuo sink, e la sequenza termina con il terminatore 0x0000. Ogni blocco è una lunghezza di 2 byte e circa un buffer di dati. Un varco del limite di dimensione, S(N), si trova davanti al sink. Più di N byte causano un errore, ed entrambi i lati lo verificano.](docs/img/readme-stream-vs-body.it-IT.svg)

→ MANUAL: [Framing di Stream](MANUAL.it-IT.md#stream-framing---chunked-and-interruptible) ·
[Il limite di dimensione](MANUAL.it-IT.md#the-size-cap-of-a-conduit---sn) ·
[Esempio svolto: un archivio di qualsiasi dimensione](MANUAL.it-IT.md#worked-example---delivering-an-archive-of-any-size)

<a id="the-checks-a-server-would-write-by-hand"></a>
### Le verifiche che un server scriverebbe a mano

Un endpoint testuale accetta qualsiasi input, quindi i suoi gestori devono verificare molte cose:

- il tipo di messaggio,
- se i campi sono presenti e del tipo corretto,
- le lunghezze di stringhe ed elenchi,
- la dimensione del corpo,
- se la chiamata è consentita ora,
- quante operazioni un client esegue contemporaneamente,
- i timeout.

Il client ripete metà di queste verifiche.

In AdHoc, le dichiarazioni diventano verifiche che vengono eseguite prima che il tuo gestore riceva il pack:

| Verifica | Deriva da |
|:--|:--|
| quale messaggio è | l'ID del pack.<br>Se il ricevitore non può smistare un ID, chiude la connessione come collegamento perso, e una sessione riprendibile viene sospesa.<br>Su una linea seriale, il ricevitore scarta solo quel frame. |
| campi presenti, del tipo corretto | il layout stesso: la descrizione imposta le posizioni, i tipi e i bit null |
| lunghezze di stringhe e raccolte | `[D(+N)]` e `[D(N)]`, 255 per impostazione predefinita.<br>Il runtime C# rifiuta una stringa troppo lunga prima di allocarla. |
| dimensione di un flusso grezzo | `[S(N)]`, su entrambi i lati |
| consentito ora, non obsoleto | la guardia di stato (`DISCARDED_BYSTATE` quando un pack viene inviato) e l'epoch |
| concorrenza | `MaxActiveInstances`.<br>Se un peer apre un'istanza oltre il limite, il peer viene considerato ostile, e la connessione viene interrotta. |
| un peer o un passaggio bloccato | `[ReceiveTimeout]` sulla connessione (un peer non c'è più) e su uno stato (un passaggio non è completato), `[TransmitTimeout]`, `[Deadline]`, `[Idle]` |
| intervalli dei valori | pubblicati come costanti `MIN` / `MAX`.<br>Il tuo codice deve comunque verificare l'input prima di un setter. |

![Una pipeline di ricezione semplificata di varchi generati, da sinistra a destra, tra i byte che arrivano e il tuo gestore. Varco 1: l'ID del pack è noto? Varco 2: il pack è consentito nello stato corrente? Varco 3: l'istanza dell'attore è entro MaxActiveInstances e sull'epoch corrente? Varco 4: stringhe, raccolte e flussi sono entro i loro limiti dichiarati? Ogni varco ha un'uscita rossa sotto di sé. Uscita 1: la connessione viene chiusa come collegamento perso. Una sessione riprendibile viene sospesa. Su una linea seriale, viene scartato solo quel frame. Uscita 2: il gestore degli errori riceve un report. Uscita 3: la connessione viene interrotta, oppure un pack obsoleto viene scartato. Uscita 4: rifiutato come overflow. Sotto c'è una striscia di timer: ReceiveTimeout, TransmitTimeout, Deadline, Idle. Alla fine, il tuo gestore riceve un pack tipizzato e il trasmettitore dello stato successivo.](docs/img/readme-checks.it-IT.svg)

→ MANUAL: [Smistamento per ID di trasmissione](MANUAL.it-IT.md#dispatch-by-wire-id-and-uniqueness) · [Stringhe](MANUAL.it-IT.md#strings) ·
[Limiti delle raccolte](MANUAL.it-IT.md#collection-limits-_defaultmaxlengthof) ·
[Apertura di un'istanza di attore e il suo limite](MANUAL.it-IT.md#opening-an-actor-instance-and-its-limit) ·
[Timeout della connessione](MANUAL.it-IT.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[Costanti di intervallo](MANUAL.it-IT.md#range-constants-in-the-generated-code)

<a id="routing-paid-once-per-socket"></a>
### Instradamento pagato una volta per socket

Richiesta/risposta instrada ogni richiesta per host e percorso, e la versione va in un segmento del percorso o in
un'intestazione. Un gestore che serve due versioni deve diramarsi in base alla versione.

Un multiplexer AdHoc serve molte connessioni di un host su una porta. Ogni socket inizia con un byte: il mux id dell'host che avvia la
connessione. Questo byte viene inviato una volta per ogni socket, mai per ogni pack. Dopo questo byte, il socket è un normale
collegamento della sua connessione.

Una nuova generazione di un peer è un nuovo host con una propria connessione. La vecchia generazione resta congelata, e una porta
serve entrambe le generazioni. Di conseguenza, un gestore non deve mai chiedersi quale versione c'è dall'altro lato.

```csharp
interface Port : Multiplex<(Link, LinkV1)> { }   // Device e DeviceV1 avviano la connessione sulla stessa porta
```

La stessa porta può servire anche un browser. Aggiungi `HTTP<Host>` al multiplexer: non è una connessione, dice che la porta
invia anche la pagina dell'host e accetta il suo WebSocket. Un browser e i peer nativi usano allora una sola porta.

```csharp
interface LampPort : Multiplex<(Control, HTTP<Lamp>)> { }   // la pagina e il WebSocket per un browser, TCP semplice per Panel
```

![In alto c'è richiesta/risposta: una fila di richieste. Ogni richiesta inizia con lo stesso riquadro grigio di instradamento prima del suo corpo: metodo, percorso con un segmento di versione, host. In basso c'è AdHoc. Una porta multiplexata legge un byte, il mux id dell'host che avvia la connessione, per ogni socket e assegna il socket alla sua connessione. Il byte di Device va a Link, e il byte di DeviceV1 va al LinkV1 congelato. Dopo di che, il socket trasporta solo pack.](docs/img/readme-route-once.it-IT.svg)

→ MANUAL: [Il primo byte di un socket multiplexato](MANUAL.it-IT.md#the-first-byte-of-a-multiplexed-socket) ·
[Il mux id di un host](MANUAL.it-IT.md#the-mux-id-of-a-host) ·
[HTTP su una porta multiplexata](MANUAL.it-IT.md#http-on-a-multiplexed-port) ·
[Più generazioni dietro una porta](MANUAL.it-IT.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[Una nuova generazione è un nuovo host](MANUAL.it-IT.md#a-new-generation-is-a-new-host)

<a id="middle-tiers-that-carry-what-they-cannot-read"></a>
### Livelli intermedi che trasportano ciò che non possono leggere

In richiesta/risposta, un proxy intermedio di solito decrittografa il traffico e legge tutti i dati che lo attraversano. Un
archivio che conserva i messaggi li analizza, oppure li conserva come testo e li analizza di nuovo a ogni lettura.

AdHoc lo fa in modo diverso:

- **Un attributo crittografa il trasporto.** Metti `[Noise]` su una connessione: `[Noise(NoiseAttribute.Pattern.NK)]`, `IK`, `XX`
  o `KK`. Entrambe le estremità della connessione allora concordano le chiavi con un handshake Noise e sigillano ogni record con
  ChaCha20-Poly1305. Le chiavi statiche sono tue: la regione generata «The keys of Noise» le restituisce, da un file o
  dall'ambiente. Senza `[Noise]`, il trasporto non ha costi aggiuntivi. TLS sta sotto il trasporto, e anche sotto `[Noise]`. Il
  tuo codice seleziona TLS per ogni connessione: [Crittografia e autenticazione](MANUAL.it-IT.md#encryption-and-authentication).
- **TLS o Noise è una questione di fiducia, non di crittografia.** TLS è una buona scelta quando i lati non si conoscono. Allora
  ricevono la fiducia da una terza parte: certificati, autorità di certificazione, nomi di dominio. Noise è una buona scelta quando
  entrambe le estremità sono tue e consegni tu stesso le chiavi. Le chiavi sono incorporate nel client, oppure arrivano con
  l'indirizzo a cui il client avvia la connessione. Allora non hai certificati da rinnovare, né versioni e cifrari da concordare.
  TLS con un certificato fissato dà lo stesso tipo di fiducia, ma richiede più manutenzione:
  [Scegliere cosa attivare](MANUAL.it-IT.md#choosing-what-to-switch-on).
- **La compressione e la crittografia del contenuto sono dichiarazioni.** `[Zstd]`, `[ChaCha20]` e i tuoi stadi sono attributi su
  un campo, un pack o una connessione. Se un pack non può mai superare 1.024 byte (il limite predefinito), AdHocAgent rimuove il
  suo stadio di compressione.
- **Un relay inoltra byte sigillati.** Su una connessione virtuale, la catena va da un'estremità all'altra. Il relay generato
  inoltra i byte senza schema, senza chiave e con memoria costante.
- **Un archivio conserva ciò che non può leggere.** Con un trim, un archivio può conservare un payload come byte grezzi, anche
  quando il payload è compresso e crittografato. Il lato remoto riceve comunque l'oggetto tipizzato.
- **I costi sono noti.** Un cifrario per pack aggiunge 12 byte in chiaro a ogni pack. `[ChaCha20]` da solo dà riservatezza, ma non
  integrità.

→ MANUAL: [Chiavi di un cifrario](MANUAL.it-IT.md#keys-of-a-cipher) · [Stadi integrati](MANUAL.it-IT.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[Cosa garantiscono gli stadi integrati](MANUAL.it-IT.md#what-the-built-in-stages-guarantee) ·
[Connessioni virtuali e relay](MANUAL.it-IT.md#virtual-connections-and-relays) · [Trim](MANUAL.it-IT.md#trims)

<a id="where-text-and-requestresponse-still-win"></a>
### Dove il testo e richiesta/risposta vincono ancora

Un protocollo binario con campi riconosciuti dalla posizione ha costi reali:

- **I byte non descrivono se stessi.** Sul filo, solo un ID del pack e le posizioni dei campi identificano i dati. Su una porta
  multiplexata, anche un byte, il mux id dell'host, identifica il peer. Senza la descrizione, non puoi leggere un pacchetto catturato.
- **Non puoi aggiungere un campo sul posto.** Se aggiungi, rimuovi o riordini un campo, ottieni un altro pack, e devi rigenerare e
  distribuire entrambe le estremità insieme. I peer che non puoi aggiornare restano su una generazione congelata. Questo funziona
  per i peer che puoi elencare, ma non per un ecosistema aperto con un numero qualsiasi di generazioni.
- **Un varint ha bisogno della sua base nel punto giusto.** Con la base nel punto sbagliato, un varint può costare più di un campo
  a larghezza fissa. Per valori distribuiti in modo uniforme su un intervallo, usa `[MinMax]`, non un varint. Un varint dà un
  vantaggio solo dove i valori si concentrano ([Meno byte sul filo](#fewer-bytes-on-the-wire) mostra entrambi i casi).

Richiesta/risposta testuale è la scelta più semplice in questi casi:

- API pubbliche per client che non conosci,
- traffico che le persone esaminano con strumenti generici,
- chiamate piccole e rare.

Vedi [Quando AdHoc non è lo strumento giusto](#when-adhoc-is-not-the-right-tool).

→ MANUAL: [Come si distinguono pack e peer](MANUAL.it-IT.md#how-packs-and-peers-are-told-apart-on-the-wire) ·
[L'ordine dei campi fa parte del formato sul filo](MANUAL.it-IT.md#the-order-of-fields-is-part-of-the-wire-format) ·
[Quando conviene separare le generazioni](MANUAL.it-IT.md#when-separate-generations-fit) · [Quando il varint perde](MANUAL.it-IT.md#when-varint-loses)

<a id="packs-that-cost-almost-nothing"></a>
## Pack che non costano quasi nulla

*Come AdHoc rende economico un pack. Un pack può essere solo il suo ID, i suoi valori piccoli possono condividere i bit, e il
pack può essere un numero o non avere alcun oggetto.*

Di solito un pack è un oggetto: il lato che invia lo alloca, lo riempie e lo serializza, e il lato che riceve analizza i byte e ne
ricava un altro oggetto. Dove i dati lo permettono, AdHoc elimina questo costo, e il generatore prende per te la maggior parte di
queste decisioni.

| Cosa | Che cos'è | Sul filo | In memoria |
|:--|:--|:--|:--|
| [Pack vuoto](#empty-packs-a-message-that-is-only-its-id) | un pack senza campi che un ramo invia | solo l'ID del pack | nessuna allocazione per ogni pack |
| [Campi di bit](#bit-fields-small-values-share-the-packs-bits) | ogni campo i cui codici stanno in 7 bit: `bool`, `bool?`, enumerazioni e intervalli piccoli | da 1 a 7 bit ciascuno, impacchettati insieme | dentro il pack, letti come valori ordinari |
| [Value Pack](#value-packs-a-pack-that-is-a-number) | un pack i cui campi stanno in 64 bit | il suo ID e i suoi bit, arrotondati a byte interi | un solo intero: nessun oggetto, nessun puntatore |
| [Pack vuoto con intestazione](#beyond-64-bits-an-empty-pack-with-a-header) | valori troppo larghi per un Value Pack, inviati da soli come campi dell'intestazione di un pack vuoto | il suo ID e i bit dell'intestazione | nessun oggetto<br>valori nella coda di invio<br>una vista sul buffer di ricezione |
| [Pack senza implementazione](#packs-without-implementation-straight-into-your-own-structures) | un'interfaccia sopra i tuoi oggetti | gli stessi byte di qualsiasi pack | nessun oggetto generato: i byte vanno direttamente nelle tue strutture |

<a id="empty-packs-a-message-that-is-only-its-id"></a>
### Pack vuoti: un messaggio che è solo il suo ID

Un **pack vuoto** è una classe senza campi che un ramo invia. Spesso l'unica informazione è che qualcosa è accaduto: un evento, un
comando, una conferma o una transizione di stato. In questo caso il pack vuoto stesso è l'informazione:

```csharp
/// <see cref="InCS"/>
struct Server : Host
{
    public class Shipped { }        // un pack vuoto: l'evento stesso
}

interface Link : Connects<Client, Server>
{
    [L____________<Waiting, Client.Order>]
    struct Start { }

    [____________R<Start, Server.Shipped>]      // il pack vuoto fa avanzare la conversazione
    struct Waiting { }
}
```

![Tre pannelli. Dichiari public class Shipped { } senza campi, e il ramo [____________R<Start, Server.Shipped>] sullo stato Waiting. Questo ramo è una transizione senza dati. Sul filo, un pack ordinario è un ID seguito dai suoi campi. Un pack vuoto è solo l'ID: un byte finché gli ID della connessione ci stanno. Il ricevitore generato è Shipped.Handler.ONE, l'unica istanza, senza niente da leggere. Il pack porta la macchina a stati da Waiting a Start, senza allocazione per ogni pack. Sotto: un milione di pack Shipped costano un milione di ID di trasmissione e nessun oggetto. Come tipo di campo, un pack vuoto diventa un bool: presente o assente. Una classe vuota che nessun ramo invia è un insieme di costanti, non un pack.](docs/img/readme-empty-pack.it-IT.svg)

- **Sul filo va solo l'ID.** Tutti gli ID dei pack di una connessione hanno la stessa larghezza fissa: un byte finché l'ID più
  grande sta in un byte. Un pack vuoto non aggiunge nulla dopo l'ID.
- **Non si alloca nulla.** Un milione di pack `Shipped` costano un milione di ID di trasmissione e nessun oggetto in memoria.
- **Un pack vuoto fa avanzare la macchina a stati.** In un ramo, un pack vuoto è una transizione senza dati (`Waiting` → `Start`
  sopra). Il codice generato su entrambe le estremità lo verifica come qualsiasi altro pack.
- **Come tipo di campo, un pack vuoto diventa `bool`.** Un campo il cui tipo è un pack vuoto può essere solo presente o assente,
  quindi AdHocAgent sostituisce il tipo con `bool` e mostra un avviso. Una classe vuota che nessun ramo invia non è un pack ma un
  insieme di costanti: un posto per costanti e dichiarazioni annidate.

→ MANUAL: [Pack vuoti](MANUAL.it-IT.md#empty-packs) · [Un pack vuoto come tipo di campo](MANUAL.it-IT.md#an-empty-pack-as-a-field-type)

<a id="bit-fields-small-values-share-the-packs-bits"></a>
### Campi di bit: i valori piccoli condividono i bit del pack

In **qualsiasi** pack, un campo piccolo non riceve un byte proprio. Un campo è piccolo quando tutti i suoi valori stanno in 7 bit,
e per un campo facoltativo «nessuno» conta come un valore in più. I campi piccoli vanno nell'**area di bit** del pack, dove i loro
bit sono impacchettati insieme. Il totale viene arrotondato a byte interi una sola volta, per l'intero pack.

```csharp
enum Gear { Park, Drive, Reverse }

public class Status
{
    long                    at;         // 8 byte, fisso
    bool                    ignition;   // 1 bit
    bool?                   door_open;  // 2 bit: false, true, nessuno
    Gear                    gear;       // 2 bit: 3 valori
    Gear?                   wanted;     // 2 bit: 3 valori + nessuno
    [MinMax(0, 100)] byte   fuel_pct;   // 7 bit: 101 valori
    [MinMax(-20, 20)] sbyte tilt;       // 6 bit: 41 valori
    [D(+32)] string         driver;     // una stringa: non è un campo di bit
}
```

![In alto: il pack Status sul filo. Ha il suo ID e gli 8 byte del campo long at. Poi vengono 3 byte di area di bit, un byte di bit null e la stringa driver. Sotto, una vista ingrandita mostra l'area di bit come 24 bit in tre byte. Il bit 0 è il primo, e i campi sono nell'ordine di dichiarazione. Campo ignition: 1 bit (bool). Campo door_open: 2 bit (bool?: false, true, nessuno). Campo gear: 2 bit (Gear). Campo wanted: 2 bit (Gear?). Campo fuel_pct: 7 bit (da 0 a 100), che continuano nel byte 1. Campo tilt: 6 bit (da -20 a 20), che continuano nel byte 2. Poi 4 bit non sono usati. Ogni campo contiene il suo codice, cioè il valore meno min. «Nessuno» è un codice in più dentro il campo. In basso: sei campi piccoli con un byte ciascuno occuperebbero 6 byte. Nell'area di bit occupano 3 byte, e si usano 20 bit.](docs/img/readme-bit-storage.it-IT.svg)

- **Cosa diventa un campo di bit:**
  - `bool` (1 bit),
  - `bool?` (2 bit: false, true, nessuno),
  - un'enumerazione con al massimo 128 codici (per un'enumerazione facoltativa, il codice per «nessuno» è uno di questi 128),
  - un numero la cui estensione `[MinMax]`, più uno per «nessuno» se il numero è facoltativo, resta sotto 128.

  Il campo occupa il numero minimo di bit che contiene il suo codice più grande.
- **«Nessuno» costa un codice, non un byte.** Un campo di bit facoltativo conserva la sua assenza come un codice in più dentro i
  propri bit. `Gear?` con tre valori occupa comunque 2 bit.
- **Il numero di byte lo stabilisce il pack, non il campo.** I sei campi piccoli sopra occupano 20 bit, quindi insieme occupano
  3 byte sul filo.
- **Il tuo codice vede tipi ordinari.** I getter e i setter usano `bool`, `bool?`, `Gear` e `byte`. I bit restano dentro il codice
  generato e sul filo.

→ MANUAL: [Campi di bit](MANUAL.it-IT.md#bit-fields-small-values-share-the-packs-bits) ·
[Restringere un campo primitivo con MinMax](MANUAL.it-IT.md#narrowing-a-primitive-field-with-minmax) ·
[Valori assenti sul filo](MANUAL.it-IT.md#absent-values-on-the-wire) ·
[Il layout di un pack sul filo](MANUAL.it-IT.md#the-layout-of-a-pack-on-the-wire)

<a id="value-packs-a-pack-that-is-a-number"></a>
### Value Pack: un pack che è un numero

Un pack i cui campi stanno insieme in 64 bit è un **Value Pack**. Il generatore lo trasforma in un solo intero, senza oggetto,
senza allocazione nell'heap e senza indirezione. Questo vale sempre in C#, Java, Rust, Go, C++ e C, e in TypeScript finché il
pack sta in 53 bit. Non contrassegni tu un Value Pack: lo trova il generatore.

```csharp
class Position                      // 48 bit: un Value Pack
{
    float x;
    byte  layer;
    byte  flags;
}

class Status                        // 6 bit: un Value Pack
{
    [MinMax(0, 7)] byte priority;   // 3 bit
    bool                is_leader;  // 1 bit
    [MinMax(0, 3)] byte mode;       // 2 bit
}

public class Order
{
    ulong              id;
    Status             status;      // 6 bit dentro l'ordine
    Position           at;
    [D(16)] Position[] route;       // fino a 16 Value Pack: 16 numeri, nessun oggetto
}
```

![A sinistra: un pack ordinario Point3 con tre float, 96 bit. Un array di questi pack contiene un riferimento per ogni elemento. Ogni riferimento punta a un oggetto separato con un'intestazione e i campi x, y e z. Ogni elemento costa un'allocazione, un'intestazione e un puntatore da seguire. A destra: il Value Pack Position con un float x, un byte layer e un byte flags, 48 bit. Un array di questi pack è un array di numeri a 64 bit, con x, layer e flags in slot fissi e 16 bit non usati. Ogni elemento è un solo intero, senza oggetto e senza puntatore, e si copia per valore. In basso: lo stesso Value Pack in tre linguaggi, con gli stessi byte sul filo: l'ID del pack e 6 byte. In C# è una partial struct Position su un ulong Value, con una proprietà per ogni campo. In Java è @Position long pos, con get, set e New statici, e non c'è mai un oggetto. In TypeScript è type Position = number, e una classe solo sopra 53 bit.](docs/img/readme-value-pack.it-IT.svg)

- **Cosa conta:**
  - `bool`: 1 bit,
  - interi, `float` e `double`: la loro larghezza, o meno con `[MinMax]`,
  - `char`: 16 bit,
  - un'enumerazione: la larghezza del suo codice,
  - `DateTime`: 64 bit,
  - un altro Value Pack: la sua larghezza.

  Anche un pack che sta in 64 bit solo grazie ai suoi intervalli `[MinMax]` è un Value Pack. Stringhe, raccolte, `Binary` e
  flussi non fanno mai parte di un Value Pack.
- **Sul filo.** Quando invii un Value Pack da solo, va sul filo come il suo ID e i suoi bit, arrotondati a byte interi. Ad esempio,
  il pack `Progress` a 23 bit di AdHoc stesso occupa un ID e 3 byte.
- **Lo stesso pack in tutti i linguaggi, con gli stessi byte.** Ad esempio:
  - C#: una `partial struct` su un solo intero senza segno, con una proprietà per ogni campo.
  - Java: il pack è un'annotazione su un tipo primitivo, `@Position long`, con funzioni di accesso statiche. Il codice generato non crea mai un oggetto per il pack.
  - TypeScript: il pack *è* un `number` (una classe solo sopra 53 bit).

  Il codice che usa il pack ha lo stesso aspetto in Java e in TypeScript:

  ```java
  @Position long pos = Position.New.of( 1.5f, (char) 3, (char) 4 );   // campi nell'ordine di dichiarazione
  pos = Position.set.x( pos, 2.5f );                                   // un valore: il setter restituisce il nuovo pack
  float x = Position.get.x( pos );
  ```

- **Ovunque può stare un tipo.** Un Value Pack può essere un campo, un elemento di array, una chiave o un valore di una Map, o un
  elemento di un Set. Un array di Value Pack è un array di numeri. Un Value Pack nullable riceve un codice `NULL` che sta fuori dal
  suo intervallo.
- **Appiattimento intelligente.** Un campo il cui tipo è un Value Pack con un solo campo riceve il tipo di quell'unico campo. Ad
  esempio, se usi `class Temperature { float celsius; }` come `Temperature measurement;`, il generatore crea `float measurement`.
  Un campo nullable resta nullable.

→ MANUAL: [Value Pack](MANUAL.it-IT.md#value-packs) · [Come è disposto un Value Pack](MANUAL.it-IT.md#how-a-value-pack-is-laid-out) ·
[Appiattimento intelligente](MANUAL.it-IT.md#smart-flattening) ·
[Il Value Pack generato in ogni linguaggio](MANUAL.it-IT.md#the-generated-value-pack-in-each-language) ·
[Lavorare con un Value Pack in Java e TypeScript](MANUAL.it-IT.md#working-with-a-value-pack-in-java-and-typescript)

<a id="beyond-64-bits-an-empty-pack-with-a-header"></a>
### Oltre 64 bit: un pack vuoto con intestazione

Un Value Pack non può avere più di 64 bit. Tre coordinate (`float x, y, z`, 12 byte) formano un pack ordinario, che costa un
oggetto per ogni pack che invii. Per evitare questo costo, usa un **pack vuoto** che porta i valori in un'**intestazione**.

```csharp
class Position { }                              // un pack vuoto: viaggia solo il suo ID

interface Link : Connects<Station, Drone>
{
    class XYZ : HeaderFor<Position>             // le coordinate viaggiano nell'intestazione
    {
        public float x;
        public float y;
        public float z;
    }

    [____________r<Position>]
    struct Live { }
}
```

![Due righe. In alto: un pack ordinario Point3 con tre float. Il lato che invia crea new Point3(), un oggetto per ogni messaggio, e la coda contiene un riferimento. Il filo porta l'ID del pack e x, y, z. Il lato che riceve crea un altro new Point3() prima del gestore. In basso: un pack vuoto Position con l'intestazione XYZ : HeaderFor<Position>, che contiene float x, y e z. La chiamata send(x, y, z, ...) passa tre numeri, e la coda contiene i valori. Il filo porta gli stessi byte: l'ID del pack e 12 byte. Il lato che riceve dà al gestore una vista dell'intestazione XYZ sul buffer di ricezione, e il gestore legge da essa x(), y() e z(). Sotto: non c'è alcun oggetto su nessuno dei due lati. I campi dell'intestazione sono singoli tipi primitivi non nullable, e MinMax è permesso. Leggi i valori nel gestore, perché il pack successivo sovrascrive la vista.](docs/img/readme-header-trick.it-IT.svg)

- **Inviati come numeri.** Il `send` generato di `Position` riceve `x`, `y` e `z` come parametri e li mette come valori nella coda
  di invio della connessione. Non si crea alcun oggetto pack, perché un pack vuoto non ha oggetto.
- **Ricevuti come vista.** Neanche il lato che riceve crea un oggetto. Il suo gestore riceve l'intestazione come vista sul buffer
  di ricezione e legge `x()`, `y()` e `z()` direttamente da essa. Leggi i valori nel gestore, perché il pack successivo li
  sovrascrive.
- **Gli stessi byte.** Sul filo, il pack è il suo ID e 12 byte, lo stesso costo di un pack `{ float x, y, z; }`. Come qualsiasi
  campo, un campo dell'intestazione può essere più stretto con `[MinMax]`.
- **Valgono le regole delle intestazioni.** I campi dell'intestazione sono singoli tipi primitivi non nullable: `bool`, interi,
  `float`, `double`. Stringhe, array e pack annidati non sono permessi. Un'intestazione che dichiari in una connessione va in
  entrambe le direzioni su quella connessione.

→ MANUAL: [Un pack vuoto con intestazione](MANUAL.it-IT.md#an-empty-pack-with-a-header-values-without-an-object) ·
[Intestazioni dei pack](MANUAL.it-IT.md#pack-headers-headerfor) · [Pack vuoti](MANUAL.it-IT.md#empty-packs)

<a id="packs-without-implementation-straight-into-your-own-structures"></a>
### Pack senza implementazione: direttamente nelle tue strutture

Puoi ottenere ogni pack **con** un'implementazione o **senza**, e lo scegli per ogni host, linguaggio, pack e perfino campo. Con
un'implementazione (`+`, il valore predefinito), il generatore crea una classe che contiene i dati. Senza implementazione (`-`), il
generatore crea solo un'interfaccia, e i tuoi oggetti la implementano:

- Quando si riceve un pack, il parser chiama uno dei tuoi **setter** per ogni campo, mentre decodifica il campo dal buffer del socket.
- Quando si invia un pack, il serializzatore chiama uno dei tuoi **getter** per ogni campo, mentre scrive il campo nel buffer del socket.

Non si alloca alcun oggetto generato, e nessuno dei due lati tiene una copia del pack. I dati vanno dal buffer del socket
direttamente nelle tue strutture: i tuoi record, colonne, buffer circolari e raccolte. Quando invii, i dati tornano da queste
strutture direttamente nel buffer del socket.

![Due righe. Ogni riga mostra entrambe le direzioni di un pack. Riga in alto, concreto (+): il buffer di ricezione dà i byte al parser generato. Il parser riempie un oggetto pack generato, e poi il tuo codice lo legge. Per inviare, il tuo codice riempie un oggetto pack generato, e il serializzatore lo copia nel buffer di invio. Riga in basso, astratto (-): il parser chiama i setter sul tuo oggetto, campo per campo, quando arrivano i byte. Per inviare, il serializzatore chiama i getter sul tuo oggetto, campo per campo. In entrambe le direzioni non c'è alcun oggetto pack generato.](docs/img/dev-10-impl-modes.it-IT.svg)

```csharp
/// <see cref='InJAVA'/>--          // Java: ogni pack di questo host senza implementazione
struct Broker : Host { }
```

Il primo carattere dopo il marcatore stabilisce chi contiene i dati, e il secondo stabilisce se il generatore crea i metodi di
uguaglianza e di hash. `++` e `+-` sono concreti, e `-+` e `--` sono astratti. Poi il tuo codice indica all'`_Allocator` generato
quale dei tuoi oggetti riceve ogni pack:

```java
Broker._Allocator.DEFAULT.new_Producer_Append = receiver -> myLog.nextSlot();   // un Producer.Append in arrivo finisce nel tuo oggetto
```

- **Gli array arrivano in finestre.** Il tuo codice riceve un array di elementi da un byte (`Binary`, `byte`, un'enumerazione da un
  byte) come finestre del buffer di ricezione stesso. Il tuo codice può poi copiare un blocco intero nel suo buffer circolare,
  colonna o file in una sola operazione. Gli array di elementi più larghi che vanno sul filo così come sono memorizzati arrivano in
  finestre di elementi interi. Gli elementi impacchettati in bit arrivano in gruppi completi di otto.
- **Un modello, non due.** Un host di database, un broker o una libreria client mantiene le proprie strutture e riceve un livello
  di rete. Non gli serve un secondo modello da tenere sincronizzato né una conversione di ogni pack in ogni direzione.
- **Per ogni host, non per ogni protocollo.** Lo stesso pack può essere astratto sull'host che lo collega a un sistema esistente e
  concreto su un nuovo client. I byte sul filo sono gli stessi in entrambi i casi.

→ MANUAL: [Suffissi di implementazione](MANUAL.it-IT.md#implementation-modifiers-who-holds-the-data) ·
[Scegliere + o -](MANUAL.it-IT.md#choosing--or---generated-objects-or-your-own-structures) ·
[Gestione dell'implementazione](MANUAL.it-IT.md#implementation-management-host-pack-and-field-rules) ·
ricetta [R15. Ingestione diretta nelle tue strutture dati](#r15-ingest-straight-into-your-own-data-structures)

<a id="virtual-connections-through-hosts-that-cannot-read"></a>
## Connessioni virtuali: attraverso host che non possono leggere

*Due host comunicano come se avessero una connessione diretta, ma i loro byte passano attraverso relay che non li analizzano e non
hanno le chiavi.*

Alcuni host possono raggiungere il loro peer solo attraverso un host intermedio. Ad esempio:

- Un browser raggiunge un server solo attraverso un gateway.
- Un tecnico raggiunge un veicolo solo attraverso il backend.
- Un dispositivo dietro un NAT è raggiungibile solo attraverso un broker.

Di solito l'host intermedio decodifica ogni messaggio e lo codifica di nuovo, quindi gli servono ogni schema, ogni chiave e la
memoria per il messaggio più grande. Devi anche compilarlo di nuovo dopo ogni modifica del protocollo. In AdHoc dichiari entrambe
le estremità e gli host tra di esse. Ogni host intermedio riceve un **Relay** generato che inoltra i byte ma non li legge:

```csharp
interface ViewerToEdge : Connects<Viewer, Edge> { [_____lr_____<Beat>] struct One { } }   // tratte fisiche
interface EdgeToHub    : Connects<Edge, Hub>    { [_____lr_____<Beat>] struct One { } }
interface HubToServer  : Connects<Hub, Server>  { [_____lr_____<Beat>] struct One { } }

[Zstd, ChaCha20]                                                        // da un'estremità all'altra: i relay portano testo cifrato
interface ViewerToServer : VirtuallyConnects<Viewer, Server, (Edge, Hub)>
{
    [L____________<Live, WatchSub>]
    struct Start { }

    [____________r<WatchEvent>]
    [L____________<Start, WatchUnsub>]
    struct Live { }
}
```

Con `ADHOC_VERBOSE=1`, AdHocAgent mostra il percorso che ha trovato: `The virtual connection ViewerToServer (…) is routed Viewer → Edge →
Hub → Server over ViewerToEdge + EdgeToHub + HubToServer`.

![Quattro host in fila. Viewer: un browser in TypeScript. Edge: un gateway pubblico in Java. Hub: un router interno in Java. Server: privato, in Java. Tratte fisiche: WebSocket da Viewer a Edge, e TCP da Edge a Hub e da Hub a Server. Edge e Hub eseguono ciascuno un Relay generato. Sopra, un arco viola tratteggiato collega Viewer e Server. È ViewerToServer, una sola connessione da un'estremità all'altra, con gli stessi attori, macchine a stati, RPC e sessioni di un collegamento diretto. Entrambi gli endpoint contengono gli attori, gli stati e i pack, ed eseguono la catena Zstd e ChaCha20. Sotto le tratte: ogni tratta fisica porta blocchi sigillati di molti tunnel. Ogni blocco inizia con un ID del tunnel (un byte per MaxTunnels 256). Dopo l'ID vengono byte che il relay non decodifica mai. Tre fatti. Primo, il relay non contiene né schemi né chiavi, e usa una sola area di memoria per un payload di qualsiasi dimensione. Secondo, dopo una modifica del protocollo, compili di nuovo entrambi gli endpoint, e i relay restano come sono. Terzo, una catena sulla connessione viene eseguita solo alle sue due estremità: ChaCha20 nasconde i dati, e un MAC aggiunge integrità.](docs/img/readme-vc-overview.it-IT.svg)

- **Una connessione ordinaria, da un'estremità all'altra.** `Viewer` e `Server` ricevono gli stessi pack, attori, macchine a stati,
  RPC, scadenze, gruppi e consegna garantita di una connessione diretta. Gli host intermedi non fanno parte della conversazione.
- **Relay che non possono leggere.** Ogni host nel `PATH` riceve un `Relay` generato. Il relay sposta i blocchi del tunnel da una
  connessione all'altra e non li decodifica. Non ha lo schema dei pack contenuti, né chiavi, né un buffer per un messaggio intero.
  Un payload di qualsiasi dimensione passa in memoria costante. Un'estremità remota lenta rallenta anche l'estremità vicina, quindi
  l'host intermedio non si riempie di dati.
- **Dopo una modifica del protocollo, compila di nuovo solo gli endpoint.** I relay non sanno nulla dei pack che passano attraverso
  di loro, quindi non generi né distribuisci di nuovo i relay quando questi pack cambiano.
- **Compressione e crittografia da un'estremità all'altra.** Una catena sulla connessione virtuale viene eseguita solo alle sue due
  estremità, quindi con `[Zstd, ChaCha20]` sopra, i relay portano testo cifrato compresso. `ChaCha20` nasconde i dati ma non li
  autentica. Per l'integrità, aggiungi uno stadio MAC tuo.
- **Molti tunnel su una sola connessione portante.** I byte di una connessione virtuale tra i suoi due host formano un **tunnel**, e
  molti tunnel condividono le tratte fisiche. `MaxTunnels` stabilisce quanti tunnel possono essere aperti nello stesso momento, e
  anche la larghezza dell'ID del tunnel sul filo:

  | `MaxTunnels` | ID del tunnel |
  |:--|:--|
  | 1 | nessun ID |
  | 256 (il valore predefinito) | un byte |
  | 65.536 | due byte |

- **Molti hop, in qualsiasi ordine.** `PATH` è un host o una tupla di host, in qualsiasi ordine. Da questi host, AdHocAgent trova
  l'unica catena fisica da `L` a `R`. Ferma l'esecuzione se la catena non esiste, è ambigua o passa due volte per un host.
- **Solo una pipe.** Un `VirtuallyConnects` con corpo vuoto è un tunnel di byte grezzi per un tuo protocollo.

Dove è utile: [R6. Un gateway che non richiede mai un aggiornamento dello schema](#r6-a-gateway-that-never-needs-a-schema-update) ·
[R3. Una sola porta pubblica per molti servizi](#r3-one-public-port-for-many-services) ·
[R17. Un livello intermedio che ignora il payload](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing).

→ MANUAL: [Connessioni virtuali e relay](MANUAL.it-IT.md#virtual-connections-and-relays) ·
[Dichiarare una connessione virtuale](MANUAL.it-IT.md#declaring-a-virtual-connection) ·
[Come l'agente trova il percorso](MANUAL.it-IT.md#how-the-agent-finds-the-route) ·
[MaxTunnels e MaxStream_KiloBytes](MANUAL.it-IT.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay: la primitiva di runtime su un host di relay](MANUAL.it-IT.md#relay-the-runtime-primitive-on-a-relay-host) ·
[Catene di trasformazione su un tunnel](MANUAL.it-IT.md#transform-chains-over-a-tunnel)

<a id="why-generate-code-from-a-description"></a>
## Perché generare codice da una descrizione

*Come altri generatori di codice, AdHoc genera codice da una descrizione in un linguaggio specifico di dominio (DSL), e valgono i
benefici noti di questo metodo. Ma una descrizione AdHoc copre l'intero sistema, non solo i suoi messaggi, quindi i benefici vanno
oltre.*

Quando scrivi un protocollo a mano, lo scrivi molte volte:

- un encoder e un decoder per ogni messaggio in ogni linguaggio,
- uno switch di smistamento per ogni connessione,
- una macchina a stati su ogni lato,
- il codice per la riconnessione e la ritrasmissione.

Tutto questo codice deve restare coerente. Con una descrizione, dichiari tutto una sola volta, e un generatore scrive il codice.
La tabella mostra cosa significano in AdHoc i quattro benefici comuni del codice generato da una descrizione DSL:

| Beneficio comune | In AdHoc |
|:--|:--|
| Meno codice da scrivere a mano | Non scrivi a mano serializzatori, parser, smistamento, macchine a stati o gestione delle sessioni. Il tuo codice va in punti di inserimento contrassegnati. |
| Meno bug | Prima che qualcosa lasci il tuo computer, AdHocAgent compila la descrizione e la verifica rispetto a tutte le regole di AdHoc. Il generatore crea entrambe le estremità di una connessione dalla stessa dichiarazione. |
| La stessa implementazione ovunque | Una descrizione dà il codice per ogni host, in ogni linguaggio di quell'host (C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart e Python). Tutto questo codice scrive gli stessi byte. |
| Un solo posto da modificare | Modifichi la descrizione, vedi quali host la modifica interessa, generi di nuovo il codice e lo distribuisci. Il tuo codice resta. |

![Una descrizione, da sinistra a destra. Una scheda arancione: MyProtocol.cs, un solo file C#. Dichiara pack e campi, host e linguaggi, connessioni, attori, stati e rami, sessioni e pack a consegna garantita, flussi, catene e trim, connessioni virtuali e porte. Un riquadro grigio AdHocAgent: sul tuo computer, Roslyn compila il file. AdHocAgent lo verifica rispetto a tutte le regole di AdHoc e scrive le tabelle dei numeri nel file. Al primo errore l'esecuzione si ferma e non si carica nulla. Un riquadro viola del generatore nel cloud: codice per ogni host in ogni linguaggio di quell'host. Tre schede gialle degli host: Device in C#, Server in Java, Browser in TypeScript. Ogni scheda ha lo stesso pack Reading, le stesse costanti MIN, MAX e STR_LEN_MAX, la stessa macchina a stati e la stessa striscia di 15 byte. In basso, un percorso tratteggiato torna dalla descrizione agli host per ogni modifica successiva. Modifichi MyProtocol.cs, AdHocAgent .cs~ mostra gli host che la modifica interessa, generi di nuovo il codice e lo distribuisci. Lo smart merge mantiene il tuo codice.](docs/img/readme-one-description.it-IT.svg)

<a id="what-you-write-and-what-is-generated"></a>
### Cosa scrivi tu e cosa viene generato

Il codice di un host ha tre parti:

| Parte | Cosa contiene |
|:--|:--|
| il codice generato | i pack con i loro serializzatori e parser, le classi di connessione con il loro trasmettitore e ricevitore, gli attori con i loro stati e lo smistamento dei pack, le costanti |
| la libreria di runtime | i trasporti (TCP, WebSocket, UDP), i buffer, le raccolte, la compressione e i cifrari |
| il tuo codice | due posti: i punti di inserimento dentro i file generati, e il codice intorno al codice generato |

Nei punti di inserimento, il tuo codice definisce:

- cosa significa un pack ricevuto,
- cosa si avvia quando l'attore entra in uno stato,
- cosa fa un timeout.

Intorno al codice generato, il tuo codice crea i trasporti, si connette, invia i pack e possiede le tue strutture dati. L'esempio
qui sotto è un punto di inserimento nel codice C# generato del protocollo di AdHoc stesso:

```csharp
case Agent.AdHocProtocol.Server_.Info.__id_:
    actor.OnNewState(conn, CLOSE_.ONE);     // generato: la macchina a stati è andata avanti
#region> Info OnReceived Event
    // il tuo codice: cosa significa qui ricevere Info
#endregion> ĀĄÿĀĄ.OnReceivedEvent
```

Le righe tra `#region>` e `#endregion>` sono tue. La distribuzione successiva usa i caratteri dopo `#endregion>` per ritrovare
queste righe.

Per vedere da dove iniziare, chiedi alla distribuzione il **programma demo** di un host: `demo.cs` in C#, `demo.ts` in TypeScript,
una cartella `demo/` in Java. Il programma demo mostra i metodi che devi fornire, un trasporto pronto all'uso e i pack che il
programma demo invia ([Cosa genera AdHoc per ogni host](MANUAL.it-IT.md#what-adhoc-generates-for-each-host)).

Puoi anche lavorare senza oggetti generati: per ogni host, linguaggio, pack e campo, scegli concreto o astratto. Un pack concreto è
una classe che contiene i dati, e un pack astratto è un'interfaccia che le tue strutture implementano. Per un pack astratto, il
codice generato legge dai tuoi oggetti e scrive direttamente in essi. I byte sul filo sono gli stessi in entrambi i casi.

![Un programma host come pila di blocchi. Un livello arancione sottile in alto: il tuo codice intorno al codice generato. Crea i trasporti, si connette, invia e contiene le tue strutture dati. Un grande blocco giallo: il codice generato. Contiene i pack con serializzatori e parser, la connessione con trasmettitore e ricevitore, e gli attori con stati e smistamento. Contiene anche le guardie di stato, le epoch e i timeout, le sessioni e la consegna garantita, e costanti come MIN, MAX e STR_LEN_MAX. Tre di queste parti hanno piccole tacche arancioni. Sono i punti di inserimento, dove il tuo codice definisce cosa significa un pack, cosa avvia uno stato e cosa fa un timeout. Un blocco grigio in basso: la libreria di runtime con i trasporti TCP, WebSocket e UDP, i buffer, le raccolte, Zstd e ChaCha20. A destra, con contorni arancioni, c'è il codice che devi scrivere a mano senza AdHoc. Questo codice include un encoder e un decoder per ogni messaggio e linguaggio, e uno switch di smistamento per ogni connessione. Include anche una macchina a stati su ogni lato, e queste macchine a stati devono restare coerenti. L'elenco include anche riconnessione, riproduzione e conferme, verifiche di lunghezza e dimensione, e costanti copiate in ogni host. Una freccia gialla va da questo elenco al blocco generato: tutto questo diventa dichiarazioni.](docs/img/readme-who-writes-what.it-IT.svg)

→ MANUAL: [Codice generato e il tuo codice in fase di esecuzione](MANUAL.it-IT.md#generated-code-and-your-code-at-runtime) ·
[Cosa genera AdHoc per ogni host](MANUAL.it-IT.md#what-adhoc-generates-for-each-host) · [Punti di inserimento](MANUAL.it-IT.md#injection-points) ·
[Oggetti generati o le tue strutture](MANUAL.it-IT.md#choosing--or---generated-objects-or-your-own-structures)

<a id="errors-stopped-before-any-code-exists"></a>
### Errori fermati prima che esista il codice

Una descrizione passa per due varchi prima che il codice generato arrivi nel tuo progetto:

1. **Il compilatore C#.** Una descrizione è codice C# ordinario, quindi il tuo IDE mostra gli errori di compilazione mentre scrivi.
   AdHocAgent compila la descrizione con Roslyn.
2. **Le regole di AdHoc.** AdHocAgent verifica i file di descrizione che fornisci e ferma l'esecuzione al primo errore.
   Nulla lascia il tuo computer finché la descrizione non è priva di errori. Alcune delle regole:
   - Solo un lato può guidare uno stato.
   - Un lato può prendere in carico un pack solo una volta in uno stato.
   - Un intervallo di un solo valore viene rifiutato.
   - Un varint la cui estensione sta in un byte viene rifiutato, con un suggerimento a usare `[MinMax]`.
   - Una tratta garantita richiede una connessione che mantenga la propria sessione.

   Due di questi errori, con le loro correzioni:

   ```csharp
   [MinMax(5, 5)]         byte  level;    // ✗ "declares a range of a single value": dichiara invece una costante
   [A(1_000, 1_100)]      int   offset;   // ✗ "declares a value span that fits in a single byte ... Use [MinMax(min, max)]"
   [MinMax(1_000, 1_100)] int   offset;   // ✓ 101 valori: 7 bit sul filo
   ```

Il generatore crea entrambe le estremità di ogni connessione da una sola dichiarazione, quindi un campo non può avere tipi diversi
su un host e sul suo peer.

![Un percorso orizzontale dalla descrizione al codice generato, attraverso due varchi. Varco 1: il compilatore C# (Roslyn), con gli stessi errori che il tuo IDE mostra mentre scrivi. Ad esempio, un nome di host scritto in modo errato, Colector, in una dichiarazione Connects è un tipo sconosciuto. Varco 2: le regole di AdHoc, che AdHocAgent verifica sul tuo computer. Quattro esempi rossi si fermano a questo varco. Due di essi sono uno stato in cui entrambi i lati guidano e un pack preso in carico due volte in un solo stato. Gli altri due sono MinMax(5, 5) come intervallo di un solo valore e A(1_000, 1_100) come varint la cui estensione sta in un byte. Dopo il varco 2 c'è un confine tratteggiato: nulla lascia il tuo computer finché la descrizione non è priva di errori. Alla fine: il codice generato per ogni host.](docs/img/readme-gates.it-IT.svg)

→ MANUAL: [La pipeline](MANUAL.it-IT.md#the-pipeline-from-a-description-to-running-code) ·
[Una descrizione è C# compilato](MANUAL.it-IT.md#a-description-is-compiled-c) ·
[Regole di attori, stati e rami](MANUAL.it-IT.md#actor-state-and-branch-rules-at-a-glance) · [La regola del byte singolo](MANUAL.it-IT.md#the-one-byte-rule)

<a id="one-description-every-language-the-same-bytes"></a>
### Una descrizione, ogni linguaggio, gli stessi byte

Un host nomina i suoi linguaggi nel suo commento di documentazione, e una descrizione dà all'host il suo codice in ciascuno di
questi linguaggi:

```csharp
/// <see cref="InCS"/>
struct Device : Host { }    // generato in C#

/// <see cref="InJAVA"/>
struct Server : Host { }    // generato in Java

/// <see cref="InTS"/>
struct Browser : Host { }   // generato in TypeScript
```

Di conseguenza, un dispositivo C#, un backend Java e un client browser TypeScript usano lo stesso protocollo, non tre sue
implementazioni:

- Intervalli e limiti diventano le stesse costanti generate in tutti i linguaggi (`MIN`, `MAX`, `NULL`, `ZERO`, `STR_LEN_MAX`).
- I Value Pack scrivono gli stessi byte in tutti i linguaggi.
- I tuoi commenti di documentazione diventano la documentazione del codice generato.

Questo vale anche per un host in C++, Rust, Go, Swift, C, Dart o Python: `InCPP`, `InRS`, `InGO`, `InSwift`, `InC`, `InDart`, `InPy`.

→ MANUAL: [Linguaggi di destinazione](MANUAL.it-IT.md#target-languages-of-adhoc) ·
[Costanti di intervallo](MANUAL.it-IT.md#range-constants-in-the-generated-code) ·
[Il Value Pack generato in ogni linguaggio](MANUAL.it-IT.md#the-generated-value-pack-in-each-language) ·
[Documentazione nel codice generato](MANUAL.it-IT.md#documentation-in-the-generated-code)

<a id="one-place-to-change-with-a-report-of-its-reach"></a>
### Un solo posto da modificare, con un report della sua portata

A mano, una modifica del protocollo significa una modifica in ogni programma che lo usa: il firmware del dispositivo, il backend,
il client browser. Devi anche cercare per essere sicuro di non aver dimenticato un programma. Con una descrizione, la modifica si fa
una sola volta.

Prima che il generatore crei il codice, `AdHocAgent MyProtocol.cs~` confronta la descrizione con la sua versione precedente, per
impostazione predefinita la versione che la tua ultima distribuzione ha salvato. Il report indica ogni host che la modifica
interessa e il motivo. È una pagina per te e JSON per una pipeline, che può quindi rifiutare una modifica che interessa una
generazione congelata.

Poi esegui gli stessi passaggi della prima volta: generi di nuovo il codice e lo distribuisci nei tuoi progetti. Lo smart merge
sposta il codice dei tuoi punti di inserimento nei nuovi file. Prima che una distribuzione sovrascriva i file, AdHocAgent ne crea
copie di backup e script che li ripristinano.

Quando rinomini o sposti un pack, un host, una connessione, un attore o uno stato, sul filo non cambia nulla. Le identità sono
nelle tabelle dei numeri, non nei nomi. Ma quando aggiungi, rimuovi o riordini campi, cambia ciò che va sul filo, e il report
mostra quali host la modifica interessa.

![Una modifica del protocollo, in due modi. A sinistra, senza un generatore: la modifica diventa tre modifiche a mano in tre repository, per un dispositivo C#, un backend Java e un client TypeScript. Una di queste modifiche manca ed è segnata in rosso, e la modifica rompe una generazione di dispositivi più vecchia. A destra, con AdHoc: una sola modifica di MyProtocol.cs. AdHocAgent .cs~ mostra gli host che la modifica interessa: Device e Server devono essere aggiornati, ma la modifica non interessa Browser né il DeviceV1 congelato. Una nuova esecuzione del generatore dà il codice di ogni host interessato in ogni linguaggio di quell'host. La distribuzione mette il codice in questi progetti. Lì lo smart merge mantiene il tuo codice, e prima si crea un backup.](docs/img/readme-one-place-to-change.it-IT.svg)

→ MANUAL: [Il report di impatto .cs~](MANUAL.it-IT.md#the-cs-impact-report) ·
[Proteggere una generazione congelata in una pipeline](MANUAL.it-IT.md#guarding-a-frozen-generation-in-a-pipeline) ·
[Cosa cambia il filo e cosa no](MANUAL.it-IT.md#what-changes-the-wire-and-what-does-not) · [Smart merge](MANUAL.it-IT.md#smart-merge) ·
[Backup automatici](MANUAL.it-IT.md#automated-backups-and-restoration) ·
[Identità in una tabella, posizione in un pack](MANUAL.it-IT.md#identity-in-a-table-position-in-a-pack)

<a id="the-description-is-c-and-describes-the-whole-system"></a>
### La descrizione è C# e descrive l'intero sistema

Una descrizione è un file C# in un progetto .NET, quindi gli strumenti che usi già funzionano su di essa. L'IDE compila la
descrizione, ti permette di spostarti al suo interno e rinomina un elemento in tutta la descrizione. Una tale ridenominazione
mantiene l'ID di trasmissione, perché il numero resta nella tabella dei numeri. Un linguaggio di schema separato richiederebbe
strumenti propri.

Una descrizione contiene più dei messaggi:

- pack e campi,
- host e i loro linguaggi,
- connessioni, attori, stati e rami,
- sessioni e tratte garantite,
- flussi, catene di trasformazione e trim,
- connessioni virtuali e multiplexer.

Quale host parla con quale host, in quale ordine, e cosa succede quando un socket fallisce sono dichiarazioni, non testo in un
documento di progettazione. La progettazione è l'input del generatore, quindi non può diventare obsoleta. Anche AdHocAgent e il
generatore AdHoc comunicano attraverso un protocollo descritto e generato in questo modo (vedi
[Come è organizzato AdHoc](#how-adhoc-is-organized)).

La generazione del codice viene eseguita come servizio cloud, e vi accedi con un UUID volatile personale. La verifica di una
descrizione (`ADHOC_PARSE_ONLY=1`) e il report di impatto `.cs~` vengono eseguiti sul tuo computer, e non si carica nulla.

Su richiesta, lo stesso generatore è disponibile anche come dispositivo da mettere nella tua rete. In questo caso le tue
descrizioni e il codice generato non lasciano la tua rete, quindi nessuno al di fuori di essa può vedere o sapere cosa generi. Per
richiedere il dispositivo, apri una issue nel repository privato che ottieni alla
[registrazione](GETTING_STARTED.it-IT.md#step-2-get-your-personal-volatile-uuid).

→ MANUAL: [Una descrizione è C# compilato](MANUAL.it-IT.md#a-description-is-compiled-c) ·
[Il modello: dal progetto fino ai byte](MANUAL.it-IT.md#the-model-from-the-project-down-to-the-bytes) ·
[UUID](MANUAL.it-IT.md#uuid) · [Variabili di ambiente di AdHocAgent](MANUAL.it-IT.md#environment-variables-of-adhocagent)

<a id="ready-solutions"></a>
## Soluzioni pronte

I problemi reali richiedono molte funzionalità nello stesso momento. Ogni ricetta qui sotto prende un problema che i team risolvono
a mano più e più volte, su dispositivi, nei backend e nelle app. Poi risolve il problema con poche dichiarazioni. Ogni ricetta
indica:

- il problema,
- cosa i team di solito costruiscono a mano,
- la dichiarazione AdHoc,
- cosa succede in fase di esecuzione,
- i limiti.

La mappa mostra dove si colloca ogni ricetta in un unico sistema, e la tabella mostra quali funzionalità combina ogni ricetta.

![Un sistema in tre zone: campo e internet, edge, rete privata. Le etichette arancioni delle ricette, da R1 a R22, stanno sugli host e sui collegamenti a cui si riferiscono. Veicoli di due generazioni di firmware, 3.x e una 2.x congelata, e un'app per telefono avviano la connessione verso la porta 443 di un host Edge. Ogni socket inizia con il byte dell'host che avvia la connessione, il suo mux id. Un multiplexer dentro Edge legge questo byte e contiene le connessioni Telemetry, TelemetryLegacy e Shop (R2, R3, R4, R10, R13, R18). Una console browser raggiunge il backend attraverso un hub di relay. Una linea viola tratteggiata accanto ai collegamenti fisici mostra la sua connessione virtuale (R6, R7, R14). La stessa console dell'operatore avvia anche una connessione diretta verso un drone che si trova sotto di essa. Il drone è un host C# con video dal vivo. Su questo unico collegamento il video sale e i comandi scendono (R19). I sensori raggiungono il backend attraverso un gateway che fa solo da relay, e poi attraverso l'hub. È una connessione virtuale attraverso due relay (R6, R13). Direttamente sopra questo gateway, un controller di campo in C# o Java è su una linea seriale verso il gateway. La linea RS-485 è una coppia di fili, con framing affinché il collegamento si ristabilisca dopo un byte danneggiato (R22). Un robot o un client di gioco usa UDP per parlare con un server di gioco che ha una porta propria (R5). Nella rete privata, gli host del backend sono collegati tra loro da Connects<Node, Node> (R16). Eseguono job, sottoscrizioni, conversazioni limitate dal ruolo, flussi di lavoro e stanze di chat. Inviano un pack a molti sottoscrittori e non lo copiano (R8, R9, R12, R14, R18, R20). Accanto a loro ci sono un archivio di oggetti che conserva byte che non può leggere (R1) e un broker di log che invia a molti consumatori (R11). Ci sono anche un host di ingestione che scrive nelle tue strutture (R15) e un livello di audit che legge le intestazioni, non i payload (R17). Il collegamento del server di gioco continua anche nella rete privata, verso un host di monitoraggio. Questo host memorizza ciò che riceve e lo invia in broadcast a tre osservatori nella stessa passata (R21). Una legenda: le linee continue sono connessioni TCP o WebSocket, e le linee punteggiate sono UDP. Le linee viola tratteggiate sono connessioni virtuali attraverso un relay, e una linea doppia è una linea seriale, UART o RS-485. Le etichette arancioni sono ricette, e un quadrato giallo è il byte dell'host che avvia la connessione.](docs/img/readme-recipes-map.it-IT.svg)

| Ricetta | Combina | Dove si usa |
|:--|:--|:--|
| [R1. Archiviazione di oggetti che conserva byte che non può leggere](#r1-object-storage-that-keeps-bytes-it-cannot-read) | gli stessi flussi suddivisi in blocchi<br>un trim per ogni campo: l'oggetto intero o una sua parte conservati così come sono, compressi con `Zstd`, o compressi e crittografati con un tuo cifrario<br>flussi | registratori a scatola nera, archivi, archivi di messaggi e di allegati, media registrati |
| [R2. Gestione delle versioni senza campi di versione](#r2-versioning-without-version-fields) | generazioni come host, multiplexing, il report di impatto `.cs~` nella CI | firmware sul campo, versioni delle app, generazioni di server |
| [R3. Una sola porta pubblica per molti servizi](#r3-one-public-port-for-many-services) | multiplexing, connessioni in relay, il trasporto crittografato | server edge, client web e mobili, strumenti di amministrazione |
| [R4. Un client che non perde mai un ordine o un evento](#r4-a-client-that-never-loses-an-order-or-an-event) | sessioni (`[Resumable]`), consegna garantita, identità e rivendicazione | telefoni, tracker cellulari, app per l'assistenza sul campo |
| [R5. Garantito dove conta, aggiornato dopo una riconnessione](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) | `[UDP<…>]`, consegna garantita, catene per pack, Value Pack | giochi multigiocatore, robot e droni su collegamenti radio |
| [R6. Un gateway che non richiede mai un aggiornamento dello schema](#r6-a-gateway-that-never-needs-a-schema-update) | connessioni virtuali, il Relay generato, catene da un'estremità all'altra | gateway IoT, broker NAT, browser e strumenti che raggiungono host privati |
| [R7. Dashboard e console dal vivo nel browser](#r7-live-dashboards-and-consoles-in-the-browser) | attori gruppo di funzioni, RPC in entrambe le direzioni, attori con stato, TypeScript su WebSocket | console degli operatori, interfacce di amministrazione, monitoraggio |
| [R8. Job di lunga durata con avanzamento, annullamento e scadenze](#r8-long-running-jobs-with-progress-cancel-and-deadlines) | attori con stato, `MaxActiveInstances`, stati, `[Deadline]` | esportazioni, build, elaborazione batch |
| [R9. Sottoscrizioni fan-out con lease](#r9-fan-out-subscriptions-with-leases) | attori `[Grouped]`, lease `[Idle]`, gruppi attraverso connessioni e tunnel | dati di mercato, configurazione e avvisi per l'intera flotta |
| [R10. File, media e aggiornamenti OTA di qualsiasi dimensione, riprendibili](#r10-files-media-and-ota-updates-of-any-size-resumable) | campi `Stream` e `File`, limiti `[S(N)]`, un buffer per direzione, consegna garantita | allegati, aggiornamenti del firmware, archivi |
| [R11. Un broker di log che comprime una sola volta e invia in fan-out](#r11-a-log-broker-that-compresses-once-and-fans-out) | un trim a una profondità scelta di una catena, `[Zstd]`, `[ChaCha20]` | log di eventi, pipeline di analisi |
| [R12. Host con conoscenza minima](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) | Pack Set con filtri per nome e per tag, rami per stato, trim | sistemi a più ruoli, integrazioni con partner |
| [R13. Ogni byte costa tempo di trasmissione](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) | `[MinMax]`, varint, tipi di tempo, Value Pack, attributi personalizzati | telemetria su rete cellulare, satellite, radio a basso consumo |
| [R14. Flussi di lavoro imposti dal protocollo](#r14-protocol-enforced-workflows-no-command-out-of-order) | stati e rami, il lato guida, `[Deadline]`, `[Idle]` | robot, valvole, console degli operatori |
| [R15. Ingestione diretta nelle tue strutture dati](#r15-ingest-straight-into-your-own-data-structures) | pack astratti (`-`), un buffer per direzione, codifiche compatte | acquisizione dati, piccoli gateway con payload grandi |
| [R16. Un protocollo di cluster interno e una mesh di server sulla stessa porta](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) | `Connects<Node, Node>`, multiplexing, timeout di connessione | broker, mesh di server di chat e di gioco |
| [R17. Un livello intermedio instradato dai metadati che ignora il payload](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) | intestazioni dei pack (`HeaderFor`), trim, tipi di tempo | tracce di audit, tracciamento |
| [R18. Chat e collaborazione](#r18-chat-and-collaboration-rooms-presence-turn-taking) | attori stanza `[Grouped]`, presenza `[Idle]`, stati per l'alternanza dei turni | chat, modifica collaborativa, bot |
| [R19. Video e audio dal vivo che si fermano per un comando urgente](#r19-live-video-and-audio-that-stop-for-an-urgent-command) | pack `Stream` con nome come segmenti, framing interrompibile, il trasmettitore a un pack alla volta, direzioni indipendenti | droni e robot che trasmettono video in streaming, citofoni, telecamere sul campo |
| [R20. Un pack, molti destinatari, nessuna copia](#r20-one-pack-many-recipients-no-copies) | `send` mette un riferimento nella coda, e ogni connessione serializza lo stesso oggetto con il proprio cursore | eventi per tutti i sottoscrittori, impostazioni per una flotta, tick di gioco |
| [R21. Ricevere, memorizzare e inviare in broadcast in una sola passata](#r21-receive-store-and-broadcast-in-one-pass) | un pack senza implementazione, `Receiver.BytesCopy`, `Transmitter.Broadcaster`, una tratta garantita in ingresso | backend di monitoraggio, hub di dati di mercato, server di chat con persistenza |
| [R22. Collegamenti seriali che si ristabiliscono dopo un byte danneggiato](#r22-serial-links-that-recover-after-a-damaged-byte) | `Receiver.Framing` e `Transmitter.Framing`: un frame per pack, un CRC-32C, risincronizzazione al segno successivo | collegamenti UART e RS-485, modem radio |
| [R23. Ruoli e diritti: chi può usare cosa su un host](#r23-roles-and-rights-who-may-use-what-on-one-host) | un'enumerazione `[Role]`, `[Can<…>]` e `[Role(…)]` su pack, attori e RPC, `[Modify<…>]` nelle descrizioni che estendono, punti di inserimento | console del personale, strumenti di amministrazione, livelli di un'app client |
| [R24. Un server, raggiunto tramite Cloudflare e direttamente](#r24-one-server-reached-through-cloudflare-and-directly) | `chooseChain` per indirizzo, TLS 1.3 sul server, Noise all'interno | un client web tramite una CDN e i tuoi host direttamente, su una sola porta |

<a id="r1-object-storage-that-keeps-bytes-it-cannot-read"></a>
### R1. Archiviazione di oggetti che conserva byte che non può leggere

*Dove: i log di viaggio di un veicolo in un archivio · messaggi e allegati di chat in un archivio multimediale · campioni di
telemetria in un backend di monitoraggio · video registrati · qualsiasi oggetto conservato in una colonna di database.*

**Problema.** Un archivio tra produttori e consumatori conserva oggetti per un uso successivo. Esistono due soluzioni comuni, e
ognuna ha un problema:

- L'archivio comprende ogni tipo di oggetto. In questo caso devi compilare di nuovo l'archivio dopo ogni modifica dello schema, e
  l'archivio detiene le chiavi perché deve decrittografare.
- L'archivio riceve blob serializzati, compressi e crittografati a mano, fuori dal protocollo.

**Fatto a mano.**

- una busta con una lunghezza, un tipo e una versione,
- compressione e crittografia a livello di applicazione, ciascuna con la propria consegna delle chiavi,
- un archivio che analizza i dati, oppure un archivio con blob che nessuno può verificare,
- poi il contrario di tutto questo sul lato del consumatore, in ogni linguaggio.

**AdHoc: l'archivio conserva flussi che non legge.** Sono gli stessi flussi usati ovunque in AdHoc. Un **trim** su un campo
indica al codice generato di una tratta di fermarsi in un punto selezionato. In quel punto il codice generato fornisce il payload
come byte grezzi, con il framing di qualsiasi `Stream`: `[len][data] … [0]`.

Il codice dell'archivio scrive questi byte nel tuo sink man mano che arrivano. In seguito l'archivio li prende dalla tua sorgente
quando il suo socket è pronto a inviare. Questo funziona per un blob di qualsiasi dimensione, con memoria costante. Il video viaggia
allo stesso modo in [R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command), e i file in [R10](#r10-files-media-and-ota-updates-of-any-size-resumable).

Due scelte descrivono ogni oggetto conservato: quanta parte dell'oggetto è un blob, e in quale forma l'archivio conserva il blob.

| | conservato **così com'è** | conservato **compresso** | conservato **compresso e crittografato** |
|:--|:--|:--|:--|
| **l'intero oggetto è un blob** | `[Stream<In, Out>] Body doc;` | `[Zstd, Stream<In, Out>] Body doc;` | `[Zstd, AesCtr, Stream<In, Out>] Body doc;` |
| **una parte dell'oggetto è un blob** (l'archivio legge gli altri campi) | gli stessi trim su alcuni campi dell'oggetto | gli stessi | gli stessi |

Ogni campo con trim ha la propria catena, quindi un oggetto può avere tutte e tre le forme insieme. L'archivio legge comunque i
campi ordinari dell'oggetto e li usa per indicizzare e filtrare:

```csharp
public class AesCtrAttribute : StreamCipherStageAttribute {    // un tuo stadio di cifrario
    public AesCtrAttribute() { }
    public AesCtrAttribute(Binary[,] key, Binary[,] iv) { }     // inseriti in fase di esecuzione dal produttore e dal consumatore
}

interface FromProducer : IfSendingFrom<Producer, ProducerToStore> { }   // la tratta verso l'archivio
interface FromStore    : IfSendingFrom<Store,    StoreToConsumer> { }   // la tratta in uscita dall'archivio

public class Body      { [D(+4096)] string title; [D(1_000_000)] Binary[,] text; }
public class Thumbnail { [D(200_000)] Binary[,] png; }
public class Secret    { [D(+256)] string iban; [D(+256)] string passport; }

// l'intero oggetto conservato come un solo blob, in ciascuna delle tre forme
public class PutPlain      { ulong object_id; [Stream<FromProducer, FromStore>]               Body doc; }
public class PutCompressed { ulong object_id; [Zstd, Stream<FromProducer, FromStore>]         Body doc; }
public class PutSealed     { ulong object_id; [Zstd, AesCtr, Stream<FromProducer, FromStore>] Body doc; }

// un oggetto conservato in parte come campi che l'archivio legge, in parte come blob
public class Record
{
    ulong           object_id;                                           // l'archivio legge questi campi:
    long            created;                                             // indicizza e filtra in base a essi
    [D(+64)] string owner;
    [Stream<FromProducer, FromStore>]               Thumbnail thumbnail; // un blob conservato così com'è
    [Zstd, Stream<FromProducer, FromStore>]         Body      body;      // un blob compresso
    [Zstd, AesCtr, Stream<FromProducer, FromStore>] Secret    secret;    // un blob compresso e crittografato
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![Tre host in fila: Producer, Store (un cilindro) e Consumer. Producer e Consumer hanno ciascuno una scheda Document tipizzata e la chiave dello stadio personalizzato AesCtr. Lo Store contiene una pila di mattoncini di byte indicizzati per object_id e tre chip con una croce: nessuno schema, nessuna chiave, non esegue alcuno stadio. Due corsie sul filo portano gli stessi blocchi retinati e sigillati in framing a blocchi: Put, dal Producer allo Store, e Found, dallo Store al Consumer. Sopra l'archivio, un segno di uguale tra due campioni retinati dice: identici byte per byte, ciò che viene conservato è ciò che viene riprodotto. Accanto all'archivio: sink, i byte entrano quando arrivano, e l'archivio non contiene mai il payload completo. Sorgente: i byte escono quando il socket è pronto, senza decodifica e senza nuova codifica. Sotto ogni host c'è la sua catena. Il Producer esegue la sua catena completa: Document, Zstd, AesCtr, filo. La catena dello Store è grigia fino al taglio, che è subito prima del filo, perché lo Store non esegue nulla sulle sue tratte. Il Consumer esegue la catena opposta, dal filo di nuovo a un Document tipizzato. Piè di pagina: Document riceve un nuovo campo, e non compili di nuovo l'archivio. I byte conservati restano legati agli stadi a sinistra del taglio.](docs/img/readme-object-store.it-IT.svg)


AdHocAgent mostra ogni catena come l'ha compresa. Per `Record.secret`:
`leaf -> Zstd -> AesCtr -> |cut ToStream(Producer@ProducerToStore) FromStream(Store@StoreToConsumer)| -> wire`.

![Cosa conserva un archivio AdHoc, come griglia. Tre colonne: così com'è ([Stream<In, Out>]), compresso ([Zstd, Stream<In, Out>]) e compresso e crittografato ([Zstd, AesCtr, Stream<In, Out>]). Riga uno, l'intero oggetto è un blob: un object_id tipizzato accanto al blob doc. Il blob è largo e a strisce così com'è, più stretto e giallo quando è compresso, e altrettanto stretto, retinato e chiuso con un lucchetto quando è sigillato. Riga due, una parte dell'oggetto è un blob: un Record attraversa le colonne. Ha object_id, created e owner tipizzati, che l'archivio legge e usa per indicizzare e filtrare. Poi ha un thumbnail conservato così com'è, un body conservato compresso e un secret conservato compresso e crittografato: un oggetto, tre forme. Sotto le colonne: chi può decodificare un blob conservato. Nella prima colonna, qualsiasi host con lo schema. Nella seconda colonna, un host con lo schema e il decompressore. Nella terza colonna, solo il produttore e il consumatore, che detengono la chiave: l'archivio non può leggerlo. Una fascia in basso: gli stessi flussi. Ogni blob passa come blocchi (len data len data e un terminatore zero) nel tuo sink e fuori dalla tua sorgente. Un blob di qualsiasi dimensione occupa memoria costante, e ciò che viene ricevuto è uguale a ciò che viene riprodotto, byte per byte. In ogni colonna, l'archivio non esegue alcuno stadio e non detiene alcuna chiave.](docs/img/readme-object-store-forms.it-IT.svg)

In fase di esecuzione:

- Il produttore serializza oggetti tipizzati. Ogni campo con trim esegue la propria catena: niente, `Zstd`, oppure `Zstd` e poi il
  tuo cifrario.
- Il taglio è all'estremità di ogni catena verso il filo, quindi in tutte e tre le forme l'archivio non esegue alcuno stadio e non
  detiene alcuna chiave. Prende ogni blob come i byte arrivati dal filo e in seguito riproduce esattamente questi byte. Ciò che
  riceve è identico byte per byte a ciò che invia.
- Il consumatore esegue le catene opposte e detiene esattamente il `Record` che il produttore ha inviato. `Thumbnail` arriva
  invariato, `Body` viene decompresso e `Secret` viene decrittografato e decompresso.
- L'archivio non riceve codice per i tipi dei blob e ha bisogno solo dei campi che legge. Quando `Body`, `Thumbnail` e `Secret`
  ricevono nuovi campi, non modifichi l'archivio e non lo compili di nuovo.
- AdHoc stesso funziona in questo modo: il generatore conserva l'archivio della descrizione che AdHocAgent carica esattamente come
  è arrivato dal filo. Un archivio di telemetria funziona allo stesso modo. Conserva i suoi campioni come byte e li invia con
  `[FromStream<…>]`.

**Le forme a confronto.**

| L'archivio conserva | Dimensione a riposo | Chi può decodificare un blob conservato | Cosa esegue e detiene l'archivio |
|:--|:--|:--|:--|
| così com'è | l'oggetto serializzato | qualsiasi host che ha il suo schema | niente |
| compresso | più piccola: compresso una sola volta, dal produttore | un host con lo schema e il decompressore | niente |
| compresso e crittografato | la dimensione compressa, sigillato | solo il produttore e il consumatore (detengono la chiave) | niente, nessuna chiave |

Puoi anche spostare il taglio. Se lo metti a metà di una catena, un archivio può conservare byte compressi, e il collegamento
stesso resta crittografato. Ad esempio, con `[Zstd, Stream<In, Out>, ChaCha20]`, i byte sono crittografati sul filo con le chiavi
della connessione e conservati compressi a riposo. In questo caso l'archivio esegue l'opposto degli stadi a destra del taglio.
Ovunque sia il taglio, l'archivio non ha bisogno dello schema del blob.

**Perché funziona.**

- L'archivio dipende solo dai campi che legge, mai dallo schema dei blob.
- Sul percorso attraverso l'archivio non c'è decodifica, né nuova codifica, né nuova compressione. La memoria dell'archivio non
  contiene mai un blob completo.
- Con il tuo cifrario, l'archivio non può leggere ciò che conserva. Solo il produttore e il consumatore detengono la chiave.
- L'intero oggetto o una sua parte, così com'è, compresso o sigillato: ognuno è una dichiarazione su un campo, non un archivio
  diverso.

**Limiti.**

- Un trim può stare su un campo di tipo pack, su un campo `Stream`, su un pack `Stream` con nome o su una singola `string`. Non può
  stare su un tipo primitivo o su una raccolta, quindi metti questi dati in un pack e applica il trim al pack.
- I byte conservati sono legati agli stadi a sinistra del taglio e alla struttura del payload. Per questo motivo, dai un nome alla
  catena conservata una sola volta in un [flow](MANUAL.it-IT.md#flows---a-chain-declared-once), e mantieni congelati questo flow e
  il pack archiviato. Per un nuovo formato, dichiara un nuovo flow e un nuovo pack accanto a essi.
- Un cifrario a flusso di chiave nasconde ma non autentica. Per l'integrità, aggiungi un tuo stadio che autentica i byte (un MAC).
- Mantieni il `[ChaCha20]` integrato a destra di un taglio riprodotto. Sigilla i byte con la chiave di sessione di una connessione,
  quindi un archivio che non deve leggere i suoi payload usa un tuo cifrario.
  - ✗ `[ChaCha20, Stream<In, Out>]`: i byte conservati sono sigillati con una chiave che la connessione del consumatore non ha.
  - ✓ `[Zstd, AesCtr, Stream<In, Out>]` oppure `[Zstd, Stream<In, Out>, ChaCha20]`.

→ MANUAL: [Trim](MANUAL.it-IT.md#trims) · [Perché un payload memorizzato ha bisogno di un trim](MANUAL.it-IT.md#why-a-stored-payload-needs-a-trim) ·
[I tre trim e chi detiene cosa](MANUAL.it-IT.md#the-three-trims-and-who-holds-what) ·
[Scrivere un trim su un campo o su un pack](MANUAL.it-IT.md#writing-a-trim-on-a-field-or-on-a-pack) ·
[Tagliare una catena a una profondità scelta](MANUAL.it-IT.md#cutting-a-chain-at-a-chosen-depth) ·
[La profondità decide cosa deve eseguire l'archivio](MANUAL.it-IT.md#the-depth-decides-what-the-store-must-run) ·
[Conservare e riprodurre con i trim](MANUAL.it-IT.md#store-and-replay-with-trims) · [Trim su pack Stream con nome](MANUAL.it-IT.md#trims-on-named-stream-packs) ·
[Framing di Stream](MANUAL.it-IT.md#stream-framing---chunked-and-interruptible) · [Stadi di trasformazione personalizzati](MANUAL.it-IT.md#custom-transform-stages) ·
[Flow](MANUAL.it-IT.md#flows---a-chain-declared-once)

</details>

<a id="r2-versioning-without-version-fields"></a>
### R2. Gestione delle versioni senza campi di versione

*Dove: generazioni di firmware sul campo · versioni di app che gli utenti non aggiornano mai · una nuova generazione di backend
accanto a quella vecchia.*

**Problema.** Firmware e app vecchi restano in uso per anni, quindi ogni messaggio porta una versione, e ogni gestore ha rami di
codice per le versioni. Nessuno rimuove un campo, perché è pericoloso. Una nuova versione del server significa una nuova porta e una
finestra temporale per la migrazione.

**Fatto a mano.**

- un campo di versione in ogni messaggio e `switch (version)` in ogni gestore,
- campi che restano «facoltativi per compatibilità» per sempre,
- porte o percorsi con versioni, e regole per il bilanciatore di carico,
- matrici di test per la compatibilità.

**AdHoc.** **Non modificare** una generazione distribuita che non puoi aggiornare. La nuova generazione è un **nuovo host** con la
propria connessione, che dichiari accanto a quella vecchia. Un multiplexer mette entrambe le generazioni dietro una sola porta:

```csharp
class PositionV2 { float lat; float lon; }                // ciò con cui è stato compilato il firmware 2.x
class Position   { double lat; double lon; float speed; }

/// <see cref="InJAVA"/>
struct Fleet : Host { }                                    // il backend
/// <see cref="InCS"/>
struct VehicleLegacy : Host { }                            // firmware 2.x, ancora sul campo
/// <see cref="InCS"/>
struct Vehicle : Host { }                                  // firmware 3.x

interface TelemetryLegacy : Connects<VehicleLegacy, Fleet> { [l____________<PositionV2>] struct Start { } }   // congelata
interface Telemetry       : Connects<Vehicle, Fleet>       { [l____________<Position>]   struct Start { } }   // modificabile liberamente

interface FleetPort : Multiplex<(Telemetry, TelemetryLegacy)> { }   // entrambe le generazioni, una sola porta
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

In fase di esecuzione:

- Ogni socket sulla porta inizia con un byte: il mux id dell'host che avvia la connessione. Prima che arrivi il primo pack, il
  `FleetPort.apply(id)` generato passa il socket alla connessione di quella generazione. Dopo questo byte, a nessun pack si
  aggiunge nulla.
- I vecchi dispositivi mantengono i pack e la macchina a stati per cui sono stati compilati, e i nuovi dispositivi ricevono tutte
  le modifiche di `Telemetry`. Un gestore non chiede mai con quale versione parla.
- La CI mantiene congelata la vecchia generazione. `AdHocAgent ./FleetProtocol.cs~` mostra gli host che una modifica interessa e
  mette il risultato nella pagina del report come JSON `adhoc-impact`. Dopo che hai estratto questo JSON in `impact.json`, una riga
  fa fallire la build quando l'host congelato è nell'elenco:

  ```shell
  jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json || exit 1
  ```

- I server ricevono generazioni allo stesso modo: `FleetV2` con il proprio multiplexer. I due multiplexer generati vengono
  combinati in una sola funzione dietro la stessa porta.

![Una linea temporale in tre fasi, con linee tratteggiate tra di esse. Fase 1: i dispositivi 2.x, host Vehicle, avviano la connessione verso la porta 443 di Fleet. Lì il multiplexer FleetPort.apply(id), mostrato come un commutatore rotativo, li passa alla connessione Telemetry. Console condivide la porta, quindi la porta è multiplexata dal primo giorno. Ogni dispositivo inizia il suo socket con il primo byte, il mux id dell'host che avvia la connessione. Fase 2: i dispositivi 2.x ora sono VehicleLegacy (rinominato nell'IDE, stesso byte). Hanno un lucchetto: congelati, mai modificati. Accanto a loro ci sono i dispositivi Vehicle 3.x, liberi. Entrambi avviano la connessione verso la stessa porta. Dentro Fleet, il primo byte invia ogni socket a TelemetryLegacy con PositionV2 oppure a Telemetry con Position. Sotto, un gate di CI esegue AdHocAgent FleetProtocol.cs~ e legge il JSON adhoc-impact. Il gate fallisce quando VehicleLegacy è in update o in removed. Fase 3: Vehicle 3.x diventa la generazione congelata. I dispositivi 4.x, il nuovo host VehicleV4, arrivano sulla nuova connessione TelemetryV4. La colonna 2.x diventa pallida: ritirata, restano pochi dispositivi 2.x. VehicleLegacy e TelemetryLegacy restano nella porta, quindi il loro byte non viene dato a un nuovo host. TelemetryLegacy è pallida nella porta, e ora la CI protegge Vehicle. Un nastro sul fondo: nessun campo di versione in alcun pack e nessuno switch su una versione in alcun gestore. Un byte per ogni socket, e mai per ogni pack.](docs/img/readme-generations-timeline.it-IT.svg)

**Perché funziona.**

- Sul filo non c'è alcun campo di versione e nel codice non c'è alcun ramo di versione. Il primo byte dà la risposta, una sola volta
  per ogni socket.
- Il vecchio dialetto è congelato. Il nuovo dialetto può rimuovere pack, rinominare stati e cambiare tipi.
- Per ritirare una generazione, elimina il suo host, la sua connessione e i suoi pack, con le loro righe nelle tabelle dei numeri.
  Fallo quando nessun dispositivo di questo host può ancora avviare la connessione. I byte degli altri host non cambiano.
- A ogni cambiamento, una verifica automatica si assicura che nessuna modifica abbia cambiato la generazione congelata.
- Tutte le generazioni di client e server condividono un solo listener, un solo certificato e un solo varco nel NAT.

**Limiti.**

- Questo metodo va bene per una popolazione nota: dispositivi che hai spedito, con una data di ritiro che controlli tu. Non va
  bene per un ecosistema aperto senza limite al numero di generazioni.
- «Congelato» significa esattamente congelato. I pack non hanno tag dei campi, quindi un campo aggiunto in qualsiasi punto, un tipo
  più ampio o un ordine diverso dei campi produce un pack diverso.
- Il byte è il mux id dell'host, conservato nella tabella dei numeri della descrizione. Quando aggiungi o elimini un host, i byte
  degli altri host restano. Ma il byte di un host eliminato è libero, e un nuovo host che inizia ad avviare la connessione verso un
  multiplexer può riceverlo. Un dispositivo sul campo continua a inviare il byte con cui è stato compilato. Mantieni un host
  ritirato e la sua connessione nel multiplexer finché i dispositivi di questo host possono avviare la connessione.
- AdHocAgent dà un mux id solo a un host che avvia la connessione verso un multiplexer e non ne ha uno, e non ne libera mai uno.
  Due rami di una descrizione che non si vedono a vicenda possono dare uno stesso byte a due host. Questi conflitti e i byte che
  non sono più usati li risolvi tu ([Il mux id di un host](MANUAL.it-IT.md#the-mux-id-of-a-host)).
- Un multiplexer deve avere almeno due connessioni. Se un ritiro lascia una sola connessione, mantieni la connessione
  ritirata nella tupla.

→ MANUAL: [Evoluzione di un protocollo](MANUAL.it-IT.md#evolving-a-protocol) ·
[Una nuova generazione è un nuovo host](MANUAL.it-IT.md#a-new-generation-is-a-new-host) ·
[Cosa cambia il filo e cosa no](MANUAL.it-IT.md#what-changes-the-wire-and-what-does-not) ·
[Quando conviene separare le generazioni](MANUAL.it-IT.md#when-separate-generations-fit) ·
[Più generazioni dietro una sola porta](MANUAL.it-IT.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[Generazioni di server dietro una sola porta](MANUAL.it-IT.md#server-generations-behind-one-port) ·
[Proteggere una generazione congelata in una pipeline](MANUAL.it-IT.md#guarding-a-frozen-generation-in-a-pipeline)

</details>

<a id="r3-one-public-port-for-many-services"></a>
### R3. Una sola porta pubblica per molti servizi

*Dove: un server edge davanti a browser, app mobili e strumenti di amministrazione · un backend che non deve mai essere su
internet.*

**Problema.** Ogni servizio ha bisogno della propria porta, della propria regola del firewall e del proprio certificato. I client
mobili devono raggiungere un backend che non deve essere esposto. Per questo motivo, un proxy davanti al backend decodifica tutti i
dati e li codifica di nuovo.

**Fatto a mano.**

- una porta per ogni servizio, oppure un proxy che esamina ogni richiesta per instradarla,
- un gateway che termina il protocollo del client ed esegue di nuovo ogni chiamata,
- certificati e regole del firewall per ogni endpoint.

**AdHoc.** In un multiplexer, elenca le connessioni che condividono la porta. L'elenco può contenere anche una connessione che non
include l'host edge:

```csharp
// marcatori di linguaggio degli host omessi
struct Browser : Host { }  struct Admin : Host { }  struct Mobile : Host { }
struct Edge    : Host { }   // possiede la porta pubblica
struct Backend : Host { }   // raggiungibile solo da Edge

interface Console     : Connects<Browser, Edge>    { /* stati e rami */ }
interface AdminLink   : Connects<Admin,   Edge>    { /* ... */ }
interface EdgeBackend : Connects<Edge,    Backend> { /* ... */ }   // la connessione portante
interface Query       : Connects<Mobile,  Backend> { /* ... */ }   // Edge non ne fa parte

interface EdgePort : Multiplex<(Console, AdminLink, Query)> { }
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

In fase di esecuzione:

- Il primo byte di ogni socket indica l'host che avvia la connessione. Browser e Admin vanno a connessioni che Edge serve
  direttamente.
- Mobile avvia la connessione verso la stessa porta, ma `Query` collega Mobile e Backend. Edge trasporta i byte di `Query` in un
  tunnel su `EdgeBackend` e non li decodifica. Backend non è mai esposto, e Mobile e Backend non hanno bisogno di un collegamento
  diretto.
- Con `[Noise]` su una connessione, tutte le connessioni di questo tipo in fase di esecuzione sono crittografate: prima un handshake Noise, poi
  record ChaCha20-Poly1305. Il primo byte non è crittografato: va prima dell'handshake.
- Alla distribuzione, selezioni una porta condivisa oppure una porta per ogni connessione, e lo stesso codice generato serve
  entrambe le forme. Una forma mista può, ad esempio, mantenere la connessione di amministrazione su una porta che solo la LAN
  raggiunge.

![Due pannelli. A sinistra, attenuato: una porta per ogni servizio. Browser e Admin avviano la connessione verso due porte di Edge, e Mobile avvia la connessione verso una porta di Backend. Ci sono tre porte, tre badge di certificato e tre etichette del firewall. Backend è esposto a internet, sotto un triangolo di avviso rosso. A destra: una sola porta. Browser, Admin e Mobile avviano ciascuno la connessione verso l'unica porta 443 di Edge. Ogni freccia ha un piccolo quadrato giallo alla sua estremità per il suo primo byte: il byte di Browser, di Admin e di Mobile. Un lucchetto è sulla porta. La nota: chiave X25519 su Edge, un handshake Noise NK, poi record ChaCha20-Poly1305 su ogni connessione, e il primo byte va prima dell'handshake, non crittografato. Dentro Edge, il multiplexer EdgePort.apply(id), mostrato come un commutatore rotativo, passa Browser e Admin alle connessioni Console e AdminLink, che Edge serve direttamente. Query, la connessione di Mobile, continua come un tunnel viola tratteggiato lungo la tratta fisica EdgeBackend fino a Backend. Backend è dietro un muro con l'etichetta rete privata, non esposto. Edge non decodifica Query. Piè di pagina: un solo listener, un solo indirizzo, un solo certificato, un solo varco nel NAT. Selezioni porte condivise o separate alla distribuzione, con lo stesso codice generato.](docs/img/readme-edge-port.it-IT.svg)

**Perché funziona.**

- Un solo listener, un solo indirizzo da pubblicare, un solo certificato da rinnovare, un solo varco da aprire attraverso un NAT.
- Il backend resta privato. L'host edge fa da relay per `Query` e non la implementa di nuovo.
- I peer che condividono solo l'indirizzo verso cui avviano la connessione mantengono le proprie connessioni, i propri pack e le
  proprie macchine a stati.
- Ai pack non si aggiunge nulla: il byte viene inviato una sola volta per ogni socket.

**Limiti.**

- Una connessione in relay ha bisogno esattamente di una connessione portante: una connessione fisica tra l'host della porta e un
  host della connessione in relay. Se non c'è una connessione portante, oppure ce ne sono due, AdHocAgent si ferma e ti dice cosa
  cambiare.
- Una porta multiplexata è TCP o WebSocket. L'elenco non può contenere una connessione `[UDP]` o una connessione virtuale.
- Entrambi i lati devono concordare che la porta è multiplexata.
- Un oggetto connessione in pool serve un chiamante dopo l'altro, quindi azzera i tuoi campi nella sua regione
  `Connection Release` e alla chiusura.

→ MANUAL: [Multiplexing](MANUAL.it-IT.md#multiplexing) · [Dichiarare un multiplexer](MANUAL.it-IT.md#declaring-a-multiplexer) ·
[Il primo byte di un socket multiplexato](MANUAL.it-IT.md#the-first-byte-of-a-multiplexed-socket) ·
[Dichiarato una volta, scelto alla distribuzione](MANUAL.it-IT.md#declared-once-chosen-at-deployment) ·
[Connessioni in relay in un multiplexer](MANUAL.it-IT.md#relayed-connections-in-a-multiplexer) ·
[Cablare una porta multiplexata](MANUAL.it-IT.md#wiring-a-multiplexed-port) · [Chiavi di un cifrario](MANUAL.it-IT.md#keys-of-a-cipher)

</details>

<a id="r4-a-client-that-never-loses-an-order-or-an-event"></a>
### R4. Un client che non perde mai un ordine o un evento

*Dove: un telefono che paga in un ascensore · un tracker su un collegamento cellulare che cade ogni pochi minuti · un'app
di assistenza sul campo in uno scantinato.*

**Problema.** Il socket cade quando è stata inviata solo metà di un ordine o di un allarme. Se lo invii di nuovo, il peer può
riceverlo due volte, e se non lo fai, va perso. Dopo la riconnessione, entrambi i lati eseguono di nuovo il login e cercano il punto
in cui si erano fermati.

**Fatto a mano.**

- un outbox, numeri di sequenza e conferme, un ciclo di nuovi tentativi,
- chiavi di idempotenza e una tabella di deduplicazione sul server,
- una macchina a stati di riconnessione con un handshake «dove ero rimasto».

**AdHoc.** Dichiara per quanto tempo una sessione resta dopo la chiusura del suo socket e quali pack ogni lato invia con una
garanzia:

```csharp
[Resumable(30 * 60)]
interface Shop : Connects<App, Backend> {
    [Resumable(0)] [L____________<Authorizing, App.Login>] struct Start { }       // niente da conservare prima del login
    [Resumable(0)] [____________R<Working, Backend.Welcome>]
                   [____________R<Close, Backend.Denied>]  struct Authorizing { }

    [Resumable(60 * 60 * 24)]                                // una sessione in Working attende il suo telefono per un giorno
    [l____________<(App.Order, App.Location)>]               // Location: uno snapshot, il successivo lo sostituisce
    [____________r<(Backend.Receipt, Backend.Welcome)>]      // anche Welcome: una sessione rivendicata risponde al nuovo login
    struct Working { }

    interface FromApp     : Resumable<App, App.Order>         { int resumable_megabytes => 10; }   // una sola volta, in ordine
    interface FromBackend : Resumable<Backend, Backend.Receipt> { int resumable_megabytes => 4; }
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

Sul backend, la ripresa è una sola chiamata nel normale gestore del login (C#):

```csharp
var ext = conn.ext_connection;
long session_id = pack.resume_token != 0 ? ext.reclaim(pack.resume_token, account_id)   // una sessione sospesa di questo account verificato passa su questo socket
                                         : ext.identify(account_id);         // un primo login
// rispondi con Welcome(session_id) tramite ext.Internal: dopo una rivendicazione, è la sessione sospesa
```

In fase di esecuzione:

1. Quando il socket viene perso, una sessione identificata viene **sospesa**. I suoi attori, i loro stati, i tuoi oggetti e il
   journal restano. Il socket e i buffer tornano nei loro pool.
2. Offline, l'app può continuare a inviare ordini. Ogni ordine va subito nel journal (fino al limite di 10 MB) e parte dopo la
   riconnessione. Un `Location` che l'app invia in questo periodo viene scartato.
3. Sul nuovo socket viene eseguito il login ordinario. Sul backend, `reclaim` sposta la sessione sospesa sul nuovo socket, ancora in
   `Working`. Poi `resume` si attiva su entrambe le estremità.
4. Il ricevitore comunica la sua posizione, e il mittente riproduce da lì. Ogni ordine arriva **una sola volta, in ordine**. Un
   ordine inviato a metà continua dal byte in cui il socket si è fermato.

Il costo:

- una copia nel journal di ogni pack a consegna garantita a ogni invio,
- un `Confirm_` per ogni 64 KiB di pack a consegna garantita che il ricevitore riceve. `Confirm_` è un pack di servizio che
  contiene solo l'ID del pack.

I pack stessi non portano dati aggiuntivi, e i pack senza consegna garantita non vengono copiati. I pack di servizio vengono
generati per te, quindi non dichiari nulla per loro.

![Una linea temporale con tre corsie: App in alto, il filo al centro, Backend in basso. Ci sono tre fasce: socket 1, nessuna rete, socket 2. Sul socket 1, Order 41 arriva con un segno di spunta e Receipt 41 torna indietro. Uno snapshot Location passa. Un segno rosso taglia Order 42 dove il socket cade: perso. Nell'intervallo, sotto la corsia App, il journal contiene 42 e 43. Order 43 viene inviato offline e va nel journal. Order 41 viene liberato dopo la conferma. Un Location inviato offline viene scartato. Nell'intervallo, la corsia Backend mostra un riquadro per la sessione sospesa. Contiene l'attore, ancora in Working, i tuoi oggetti e il suo journal, senza socket e senza buffer. Attende fino a Resumable(60 * 60 * 24) secondi. Sul socket 2: Login con il token, poi reclaim sul Backend. La sessione sospesa passa sul socket 2, e resume si attiva su entrambe le estremità. Il Backend rimanda un pack di servizio Continue_. Poi gli Order 42 e 43 vengono riprodotti dal journal e spuntati una sola volta, in ordine. Piè di pagina: dichiari Resumable e Resumable<App, App.Order> e scrivi una sola chiamata reclaim. Non coperti: un riavvio senza resumable_sync_ms, oppure un mittente senza file di journal. Questo causa resume(null) e una nuova sincronizzazione.](docs/img/readme-never-lose.it-IT.svg)

**Perché funziona.**

- Due tipi di dichiarazione e una sola chiamata sostituiscono un outbox, un protocollo di ritrasmissione, un deduplicatore e una
  macchina a stati di riconnessione.
- La ripresa non è un secondo protocollo. È lo stesso login e una sola chiamata `reclaim`. La conversazione sul server continua
  negli stessi oggetti di prima.
- Selezioni l'affidabilità per ogni pack. Gli snapshot restano fuori dal journal.
- Quando il journal è al suo limite, la coda di invio si ferma. Questa è backpressure, non una crescita senza limite.

**Limiti.**

- La garanzia dura quanto i file di journal del mittente. Dopo un riavvio, la sessione continua solo con `resumable_sync_ms`.
  Altrimenti il ricevitore riceve `resume(null)` e si sincronizza di nuovo.
- Se una parte dello stato deve sopravvivere alla perdita dei file di journal, descrivila come pack e conservali. In un file o in una
  riga di database, un pack è costituito dagli stessi byte che ha sul filo. All'avvio, ricostruisci lo stato da questi pack.
- Ogni lato, app compresa, identifica la propria connessione prima di inviare un pack a consegna garantita.
- L'ID di sessione non è un segreto. Autentica il peer prima di `reclaim`.

→ MANUAL: [Sessioni, consegna garantita, UDP](MANUAL.it-IT.md#sessions-guaranteed-delivery-udp) ·
[Sospensione di una sessione](MANUAL.it-IT.md#parking-a-session) · [Pack in transito al momento della perdita](MANUAL.it-IT.md#packs-in-flight-at-the-moment-of-loss) ·
[Continuare sul lato che accetta la connessione: reclaim](MANUAL.it-IT.md#continuing-on-the-accepting-side-reclaim) ·
[Consegna garantita](MANUAL.it-IT.md#guaranteed-delivery) · [Come funziona il journal](MANUAL.it-IT.md#how-the-journal-works) ·
[Quanto costa la garanzia](MANUAL.it-IT.md#what-the-guarantee-costs) ·
[Quando il mittente ha perso il suo journal](MANUAL.it-IT.md#when-the-sender-has-lost-its-journal) ·
[Insidie dell'identità di sessione](MANUAL.it-IT.md#pitfalls-of-session-identity)

</details>

<a id="r5-guaranteed-where-it-matters-fresh-after-a-reconnect"></a>
### R5. Garantito dove conta, aggiornato dopo una riconnessione

*Dove: giochi multigiocatore · robot, droni e macchine agricole su collegamenti radio o mobili che cadono di tanto in tanto.*

**Problema.** Input, comandi e chat devono arrivare una sola volta e in ordine, ma le posizioni e le letture della batteria devono
essere aggiornate piuttosto che affidabili. TCP si ferma a ogni perdita per reinviare dati già vecchi, e UDP semplice perde i
comandi. Il collegamento passa inoltre attraverso il NAT e deve essere crittografato.

**Fatto a mano.**

- ripristino della sessione e un percorso di riconnessione,
- numeri di sequenza, conferme e una coda di reinvio per i comandi,
- un secondo percorso per i campioni che non usa nulla di tutto questo,
- i keepalive per il NAT e la configurazione TLS su entrambi i lati.

**AdHoc.** Su UDP, ogni pack è a consegna garantita per impostazione predefinita, e tu indichi i pack che possono andare persi:

```csharp
interface Volatile : _<(Client.PlayerPosition, Server.Telemetry)> { }   // snapshot: il successivo sostituisce l'ultimo

[UDP<Volatile>(30 * 60)]                          // su UDP, una sessione sospesa attende fino a 30 minuti
interface GameLink : Connects<Client, Server> {   // qui nessun Resumable<...>: tutto il resto è già a consegna garantita
    [l____________<(Client.Input, Client.PlayerPosition, Chat)>]
    [____________r<(Server.Score, Server.Telemetry, Chat)>]
    struct Play { }
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

In fase di esecuzione:

- AdHocAgent dichiara una tratta garantita per ogni host. La tratta copre tutto ciò che l'host invia tranne `Volatile`. Quando il
  ricevitore trova un datagramma perso, il mittente riproduce dal suo journal i pack a consegna garantita di quel datagramma. Una
  posizione persa è persa definitivamente, e la posizione successiva è già in viaggio.
- Ogni datagramma costa un'intestazione di 9 byte, che porta anche le conferme.
- Il runtime mantiene attiva l'associazione NAT con un ping dopo 15 s senza invii. Controlla anche la velocità con il controllo
  della congestione e invia payload di datagramma fino a 1.200 byte.
- Con `[Noise]` (NK, IK o KK) sulla connessione, ogni datagramma è crittografato e autenticato (un tag di 16 byte).
- Una catena sulla connessione (`[Zstd]`, `[ChaCha20]`) si applica a ogni pack, quindi un datagramma perso non può compromettere il
  compressore o il cifrario per i pack successivi.
- Quando un peer smette di comunicare del tutto, la sua sessione identificata viene sospesa, come su TCP. Un giocatore che va
  offline può poi tornare alla stessa sessione.
- `PlayerPosition` (due float, 64 bit) è un Value Pack: un solo numero a 64 bit in C# e Java, senza un oggetto per ogni campione.

![Client a sinistra, Server a destra. Tra di loro c'è una fila di sei datagrammi su una linea UDP punteggiata. Ogni datagramma inizia con un breve segmento di intestazione che porta il suo numero. Un'etichetta lo spiega: intestazione di 9 byte, con flag, ID della connessione, serie, numero. Dentro i datagrammi, i pack Input e Chat arancioni pieni, con i numeri da 1 a 5 e un piccolo simbolo del journal, sono a consegna garantita. I pack Position grigi tratteggiati non sono a consegna garantita. Un segno rosso colpisce il terzo datagramma, con Input 3, Chat 4 e una Position: perso. Il quarto datagramma, con solo una Position, mostra il vuoto nei numeri, e il ricevitore chiede di continuare. Riga uno, a consegna garantita, ciò che il Server riceve: Input 3 e Chat 4 arrivano di nuovo nel quinto datagramma, con l'etichetta riprodotti dal journal. I pack arrivano una sola volta, in ordine: 1 2 3 4 5. Riga due, senza consegna garantita: la Position persa ha una croce, e arriva la Position successiva. La successiva la sostituisce, senza riproduzione. In basso a sinistra in arancione: UDP<Volatile>(30 * 60), con la didascalia: su TCP, indichi i pack che non devono andare persi. Su UDP, indichi i pack che possono andare persi. Una nota: Position è PlayerPosition con i campi float x e float y. Sono 64 bit, un solo numero: un Value Pack. Una scheda delle impostazioni: keepalive 15 s per il NAT, inattività 30 s, mtu 1.200 byte, finestra 256 KiB, controllo della congestione attivo, chiave X25519. Ogni datagramma è crittografato e autenticato con un tag di 16 byte.](docs/img/readme-udp-selective.it-IT.svg)

**Perché funziona.** L'affidabilità è una dichiarazione per ogni pack, per nome:

- *Su TCP, selezioni i pack che non devono andare persi.*
- *Su UDP, selezioni i pack che possono andare persi.*

Un solo socket, una sola macchina a stati e un solo insieme di gestori trasportano entrambi i tipi di pack. Il recupero delle
perdite, il keepalive per il NAT, il controllo della congestione e la crittografia fanno parte del runtime, e le sue impostazioni li
regolano. Non li mantieni come un livello separato.

**Limiti.**

- Non in TypeScript: un browser non può aprire un socket UDP, quindi un giocatore da browser è un host separato su una connessione
  WebSocket.
- Dart ha UDP in `dart:io`, ma non in una build web.
- Una connessione `[UDP]` ha la propria porta e non può stare in un multiplexer.
- I journal di una connessione `[UDP]` hanno una dimensione fissa di 100 MB per ogni host mittente.
- Identifica la connessione prima di inviare pack a consegna garantita.

→ MANUAL: [Connessioni UDP](MANUAL.it-IT.md#udp-connections) · [Ogni pack a consegna garantita, in entrambe le direzioni](MANUAL.it-IT.md#every-pack-guaranteed-both-ways) ·
[Lasciare pack senza garanzia su UDP](MANUAL.it-IT.md#leaving-packs-unguarded-on-udp) · [Regole per le connessioni UDP](MANUAL.it-IT.md#rules-for-udp-connections) ·
[Catene per pack su connessioni che garantiscono i pack](MANUAL.it-IT.md#per-pack-chains-on-connections-that-guarantee-packs) ·
[Value Pack](MANUAL.it-IT.md#value-packs)

</details>

<a id="r6-a-gateway-that-never-needs-a-schema-update"></a>
### R6. Un gateway che non ha mai bisogno di aggiornare lo schema

*Dove: sensori dietro un gateway · dispositivi dietro un NAT che raggiungono il cloud tramite un broker di rendezvous · dashboard nel
browser che raggiungono servizi privati tramite un hub · lo strumento di un tecnico che raggiunge un veicolo tramite il backend
verso cui il veicolo ha avviato la connessione.*

**Problema.** L'host intermedio decodifica ogni messaggio e lo codifica di nuovo, il che costa due passate e un oggetto nell'heap
per ogni messaggio. L'host intermedio vede anche il testo in chiaro. Quando un messaggio riceve un nuovo campo, devi compilare di
nuovo ogni gateway e distribuirlo.

**Fatto a mano.**

- un bridge con la propria copia di ogni tipo di messaggio,
- un meccanismo tuo per fare il multiplexing di molti dispositivi su un solo uplink,
- crittografia che si ferma al gateway,
- code senza backpressure end-to-end.

**AdHoc.** Dichiara una **connessione virtuale** tra i due host endpoint, con il gateway solo sul suo percorso:

```csharp
interface SensorToGateway : Connects<Sensor, Gateway> { [_____lr_____<Ping>] struct One { } }   // le tratte fisiche
interface GatewayToCloud  : Connects<Gateway, Cloud>  { [_____lr_____<Ping>] struct One { } }

[Zstd(6), ChaCha20]                                   // end-to-end: compresso una sola volta, sigillato oltre il gateway
interface SensorToCloud : VirtuallyConnects<Sensor, Cloud, Gateway> {
    int VirtuallyConnects<Sensor, Cloud, Gateway>.MaxTunnels => 65536;   // molti sensori, un solo uplink: un tunnel_id di 2 byte
    [l____________<(Sensor.Reading, Sensor.Alarm)>]
    [____________r<Cloud.Config>]
    struct Run { }
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

In fase di esecuzione:

- Sensor e Cloud ricevono la connessione completa (pack, attore, macchina a stati) su un tunnel. Il gateway riceve un **Relay**
  generato e un router. Nella regione `Tunneling` del router, il tuo codice associa un `tunnel_id` alla connessione in uscita.
- Il relay inoltra i byte di ogni tunnel ma non li decodifica né li assembla, e non ha lo schema. Un tunnel da 1 GB e un tunnel da
  64 byte gli costano la stessa memoria.
- Quando l'uplink è lento, il relay smette di leggere, e la backpressure di TCP raggiunge il mittente originale. Nel gateway non
  cresce alcuna coda.
- Quando un sensore scompare a metà di un frame, termina solo il suo tunnel, con `ABORT`. L'uplink e gli altri tunnel continuano.
  Attori, scadenze, `[Grouped]` e consegna garantita funzionano attraverso un tunnel come su un collegamento diretto.
- La catena viene eseguita solo alle due estremità, quindi il gateway inoltra blocchi compressi e crittografati e non detiene alcuna
  chiave. Puoi anche aggiungere una catena sulla tratta radio: le catene sugli hop proteggono i collegamenti, e una catena del tunnel
  protegge la conversazione.

![Quattro sensori a sinistra (tunnel da 1 a 4), un Gateway al centro, il Cloud a destra. Brevi tratte radio blu vanno dai sensori al gateway, ciascuna dentro una guaina sottile. Una tratta ha simboli di chiave alle sue due estremità, con l'etichetta: catena di hop facoltativa per ogni tratta radio, protegge solo il collegamento. Un uplink blu spesso va dal gateway al Cloud. Porta i frame dei tunnel di tutti i sensori, mescolati insieme, con l'etichetta frame = [id][tid][len][data]…[0]. Il tunnel_id di ogni frame è viola, e i dati sono retinati come sigillati. Sopra, un fascio annidato di linee viola tratteggiate va da ogni sensore oltre il gateway direttamente giù nel Cloud. La sua etichetta è SensorToCloud: VirtuallyConnects<Sensor, Cloud, Gateway> con [Zstd(6), ChaCha20] end-to-end. Sul fascio c'è una busta sigillata, con una nota: blocchi sigillati, il gateway non detiene alcuna chiave. Dentro il gateway ci sono solo un imbuto, una piccola tabella del router e tre chip. L'imbuto è il Relay: legge l'ID del pack e il tunnel_id e inoltra regioni. La tabella del router è Tunneling (il tuo codice): da tunnel_id all'uplink. I chip: nessuno schema, nessuna chiave, una sola regione in memoria. Un richiamo arancione: Sensor.Reading riceve un nuovo campo, e non compili di nuovo il gateway. La tratta radio del sensore 3 è tagliata (scomparsa). Il suo frame sull'uplink termina con un ABORT rosso invece del terminatore. Termina solo il tunnel 3. L'uplink e gli altri tunnel continuano. In basso, una freccia arancione chiaro di backpressure va dall'uplink indietro, sotto il gateway, fino a un sensore. L'uplink è lento, il relay smette di leggere, la finestra TCP si chiude e il mittente rallenta. Questa è backpressure end-to-end, e nel gateway non cresce alcuna coda.](docs/img/readme-gateway-relay.it-IT.svg)

**Perché funziona.**

- Il gateway non conosce lo schema. Quando i pack dei sensori cambiano, non modifichi il gateway e non lo distribuisci di nuovo.
- Memoria costante e backpressure end-to-end sostituiscono code che crescono.
- Il payload resta riservato attraverso l'hop, perché il relay non ha codice di stadio e non vede testo in chiaro.
- Una sola dichiarazione fornisce il codice del gateway e il codice degli endpoint. AdHocAgent verifica il percorso rispetto alle
  tratte fisiche.

Un relay è la scelta giusta solo quando l'host intermedio non deve leggere ciò che trasporta. Seleziona in base a ciò che l'host
intermedio deve fare:

| L'host intermedio deve… | Usa | Ricetta |
|:--|:--|:--|
| instradare byte tra connessioni senza mai leggerli | una connessione virtuale e il suo Relay generato | questa |
| essere l'unica porta pubblica davanti a un host nascosto | una connessione in relay in un multiplexer | [R3](#r3-one-public-port-for-many-services) |
| conservare un payload e riprodurlo più tardi, senza il suo schema | un trim | [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read), [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) |
| instradare in base ai metadati e lasciare il payload opaco | intestazioni dei pack e un trim | [R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) |
| rispondere a una chiamata chiamando a sua volta più avanti | una RPC a cascata | [MANUAL](MANUAL.it-IT.md#cascading-rpc-multi-hop-relay) |
| esaminare, trasformare o inviare in fan-out il contenuto | un livello intermedio intelligente (Smart middle) che costruisci con l'API dei flussi (AdHoc non ne genera) | [MANUAL](MANUAL.it-IT.md#choosing-what-the-middle-tier-does) |

**Limiti.**

- `[ChaCha20]` nasconde ma non autentica. Un relay non può leggere il tunnel, ma può modificare i byte, e gli endpoint non rilevano
  questa modifica. Per l'integrità, aggiungi uno stadio MAC.
- Per una catena su un tunnel, il tuo codice inserisce la chiave a entrambi gli endpoint, con una nuova chiave per ogni flusso.
- Mentre un relay attende una connessione in uscita lenta, la sua connessione in entrata non riceve nient'altro.
- Una connessione virtuale passa solo su tratte fisiche e non è mai nell'elenco di un multiplexer.

→ MANUAL: [Connessioni virtuali e relay](MANUAL.it-IT.md#virtual-connections-and-relays) ·
[Dichiarare una connessione virtuale](MANUAL.it-IT.md#declaring-a-virtual-connection) ·
[Connessioni virtuali solo tunnel e strutturate](MANUAL.it-IT.md#tunnel-only-and-structured-virtual-connections) ·
[MaxTunnels](MANUAL.it-IT.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay: la primitiva di runtime](MANUAL.it-IT.md#relay-the-runtime-primitive-on-a-relay-host) · [Chiudere un tunnel](MANUAL.it-IT.md#closing-a-tunnel) ·
[Catene di trasformazione su un tunnel](MANUAL.it-IT.md#transform-chains-over-a-tunnel) ·
[Scegliere cosa fa il livello intermedio](MANUAL.it-IT.md#choosing-what-the-middle-tier-does)

</details>

<a id="r7-live-dashboards-and-consoles-in-the-browser"></a>
### R7. Dashboard e console in tempo reale nel browser

*Dove: app web · console per operatori · dashboard di flotte e di monitoraggio.*

**Problema.** Una dashboard del browser in TypeScript ha bisogno di tutto questo su una sola connessione:

- dati in tempo reale che il server le invia in push,
- chiamate tipizzate al server,
- a volte una domanda dal server al browser,
- sottoscrizioni che terminano quando la scheda si chiude.

**Fatto a mano.**

- un endpoint di query e un canale push separato,
- una busta di testo con una stringa di tipo e un ID di richiesta,
- una mappa delle richieste in sospeso con i timeout,
- una tabella dei sottoscrittori con un thread di pulizia,
- interfacce TypeScript copiate dalle classi del server,
- ID a 64 bit inviati come stringhe.

**AdHoc.** Una sola connessione e tre forme di attore, ognuna con il proprio costo. `Dashboard` è un host `InTS` e `Server` è
un host `InJAVA`:

```csharp
class Sample { int metric; longJS at; float value; }   // longJS: un campo a 64 bit mantenuto entro ±2⁵², esatto in un number TypeScript

interface Console : Connects<Dashboard, Server>
{
    interface Notify : Actor                            // gruppo di funzioni: fire-and-forget, in entrambe le direzioni
    {
        [____________r<(Note, Alert)>] struct Messages { }
        [l____________<Flag>]          struct Flags    { }
    }

    (L____________, CpuList) getCpu(ForPeriod req);     // RPC: il browser chiede al server
    (____________R, Status)  status(NoArg _);           // RPC: il server chiede al browser

    [Idle(120)]                                         // una scheda che smette di rinnovare viene rilasciata
    interface Feed : Actor                              // con stato: fino a 16 sottoscrizioni attive per scheda
    {
        int Actor.MaxActiveInstances => 16;

        [L____________<Live, Subscribe>]
        struct Start { }

        [____________r<Sample>]                         // inviato in push dal server
        [l____________<Subscribe>]                      // rinnova il lease
        [L____________<End, Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![Una dashboard del browser in TypeScript e un server Java, collegati da un solo WebSocket, con tre corsie per tre forme di conversazione. L'arancione indica i pack che invia il browser, il blu i pack che invia il server e il giallo ciò che viene generato. Notify, un gruppo di funzioni: il server invia in push Note e Alert, e il browser invia Flag. Un solo oggetto condiviso su ogni host li gestisce, e non c'è niente da ottenere, tracciare o rilasciare. La RPC getCpu: l'istanza chiamante del browser passa per Call, Reply ed End mentre ForPeriod esce e CpuList ritorna. Il server risponde tramite un contesto in pool che non registra. La RPC status ha la stessa forma nella direzione opposta: il server chiede e il browser risponde. Feed: fino a sedici sottoscrizioni con stato sotto Idle 120, ognuna una coppia di istanze con il proprio indirizzo. Subscribe apre una sottoscrizione, e il server invia in push pack Sample. Un rinnovo dal browser mantiene attiva la sottoscrizione. Sul server, una clessidra termina un'istanza quando il browser non la rinnova in tempo. I Sample propri del server non contano come rinnovi. Il socket smista per ID del pack e indirizzo dell'attore. Un lucchetto indica che la chiave del server sigilla ogni record (Noise NK, ChaCha20-Poly1305), e il browser fissa questa chiave. Un chip indica: niente stringhe di tipo, niente ID di correlazione, niente switch, niente thread di pulizia.](docs/img/readme-recipe-dashboard.it-IT.svg)


**In fase di esecuzione.**

- Tutti i dati passano su un solo WebSocket, di cui il browser avvia la connessione. Il ricevitore smista per ID del pack e indirizzo
  dell'attore, mai per una stringa di tipo.
- `Notify` è un solo oggetto condiviso per ogni host. Il browser chiama `Notify.Flags.send_Flag(flag, conn)` in qualsiasi momento, e
  non c'è niente da ottenere, tracciare o rilasciare.
- `getCpu`: la risposta arriva al codice che ha chiesto, e il tuo codice non invia alcun ID di richiesta. Quando il pool ha oggetti
  liberi, nessuno dei due lati alloca un oggetto attore per una chiamata.
- `Feed`: ogni sottoscrizione è una coppia di istanze con il proprio indirizzo. Solo i pack dal browser rinnovano `[Idle(120)]`, non i
  `Sample` che il server invia in push. Di conseguenza, le sottoscrizioni di una scheda bloccata terminano automaticamente. Una scheda
  chiusa chiude la connessione e tutte le sue istanze.
- Con `[Noise(NoiseAttribute.Pattern.NK)]` sulla connessione, ogni connessione di questo tipo in fase di esecuzione è crittografata, su
  `ws://` e su `wss://`. Prima esegue un handshake Noise NK, poi usa ChaCha20-Poly1305 per ogni record. Il client TypeScript fissa la
  chiave del server nella regione generata «The keys of Noise».

**Perché funziona.**

- Una sola descrizione è il contratto tra TypeScript e Java: tipi, push, chiamate in entrambe le direzioni e il ciclo di vita di una
  sottoscrizione. Il generatore produce codice corrispondente per le due estremità, e il contratto si cambia in un solo punto.
- Ogni forma paga solo ciò che le serve:
  - Un gruppo di funzioni non crea e non traccia nulla.
  - Una RPC non ha bisogno di una mappa degli ID di richiesta, e chi risponde non registra nulla.
  - Una sottoscrizione è una sola coppia di istanze in pool.
- `longJS` mantiene esatti gli ID fino a 2⁵² − 2 in un semplice `number` TypeScript. Sul filo li rende più stretti, come qualsiasi campo
  `[MinMax]`.

**Limiti.**

- Un host TypeScript avvia solo connessioni. Non può accettare connessioni.
- La forma abbreviata RPC non imposta alcun limite alle chiamate concorrenti. Per impostare un limite, scrivi l'attore completo con
  `MaxActiveInstances`.
- I gestori vengono eseguiti sui cicli della connessione, quindi un gestore lento blocca la sua direzione. Affida il lavoro lungo a un
  altro thread.

→ MANUAL: [Quattro tipi di attore](MANUAL.it-IT.md#four-kinds-of-actor) · [Attore gruppo di funzioni](MANUAL.it-IT.md#function-group-actor) ·
[Metodi RPC](MANUAL.it-IT.md#rpc-methods) · [\[Deadline\] e \[Idle\]](MANUAL.it-IT.md#per-instance-timers-deadline-and-idle) ·
[longJS](MANUAL.it-IT.md#longjs-and-ulongjs) · [Chiavi di un cifrario](MANUAL.it-IT.md#keys-of-a-cipher) ·
[I due cicli](MANUAL.it-IT.md#the-two-loops-threads-and-actor-handlers)

</details>

<a id="r8-long-running-jobs-with-progress-cancel-and-deadlines"></a>
### R8. Job di lunga durata con avanzamento, annullamento e scadenze

*Dove: esportazioni, rendering e report nelle app · importazioni batch su un backend · routine di test su un controller sul campo.*

**Problema.** Un job dura minuti, e l'utente vuole vederne l'avanzamento, annullarlo ed eseguire più job contemporaneamente. Il
server deve limitare il numero di job per ogni client e fermare i job bloccati. Un messaggio in ritardo non deve mai avviare di nuovo
un job terminato.

**Fatto a mano.**

- un endpoint di avvio che restituisce un ID del job,
- un endpoint di polling o un canale push per l'avanzamento,
- una tabella dei job con una colonna di stato, e un endpoint di annullamento,
- un timer per ogni job e un contatore per ogni client,
- codice speciale per ogni race condition.

**AdHoc.** Il job è un attore con stato: una piccola macchina a stati che entrambi gli host eseguono.

```csharp
interface Export : Actor
{
    int Actor.MaxActiveInstances => 8;                    // otto job per client contemporaneamente

    [L____________<Reply, ExportRequest>]
    struct Call { }

    [____________R<Running, ExportAccepted>]
    [____________R<End, ExportRejected>]
    struct Reply { }

    [Deadline(600)]                                       // i dieci minuti propri di ogni job
    [____________r<ExportProgress>]                       // il server riferisce, lo stato resta
    [l____________<ExportCancel>]                         // il client chiede di fermare
    [____________R<End, (ExportResult, ExportCancelled)>]
    struct Running { }
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![A sinistra c'è la macchina a stati Export che entrambi gli host eseguono. Ha quattro riquadri: Call, Reply, Running ed End. Il colore di ogni freccia indica il mittente. ExportRequest arriva dal client. ExportAccepted o ExportRejected arriva dal server. ExportProgress dal server ed ExportCancel dal client sono cicli che restano in Running. ExportResult o ExportCancelled va dal server a End. Una clessidra in Running indica Deadline 600 secondi. Una didascalia dice che il server guida Running e che il client può solo chiedere. A destra c'è una connessione con tre coppie di istanze, una per ogni job, sotto un contatore di 3 su 8 (MaxActiveInstances). Ogni coppia ha il proprio indirizzo e il proprio stato. Due coppie sono in Running, ognuna con la propria clessidra a un livello di riempimento diverso. Una coppia è ancora in Reply. Un nono Acquire termina in un riquadro grigio: null, rifiutato, niente inviato. Se un peer apre una nona istanza, la sua connessione viene interrotta. In basso c'è la race che l'epoch chiude. L'ExportCancel del client, con epoch 2, si incrocia con l'ExportResult del server. L'istanza del server è già rilasciata, quindi l'annullamento arriva per un'istanza sconosciuta con un'epoch diversa da 0, e il server lo scarta. Il client riceve il risultato, e il job è completato.](docs/img/readme-recipe-long-jobs.it-IT.svg)


**In fase di esecuzione.**

- `Export.Acquire(conn)` (`acquire` in TypeScript) apre un job. Ogni job è una coppia di istanze con il proprio indirizzo, quindi otto
  job possono essere eseguiti contemporaneamente su un solo socket.
- Un nono `Acquire` restituisce `null` (`undefined` in TypeScript) e non invia nulla. Se un peer apre un nono job, l'host considera il
  peer ostile e interrompe la connessione. Inserisci la tua regola di ammissione (ad esempio, una quota per ogni account) nel punto di
  inserimento `Check limit`.
- Solo il server guida `Running`, quindi il client può solo chiedere: `ExportCancel` è un pack stazionario. Il server decide con
  `ExportCancelled` o `ExportResult`. Il codice generato rifiuta di inviare un pack che lo stato corrente non consente.
- Ogni transizione incrementa l'epoch a 4 bit dell'istanza, e ogni pack porta questa epoch. Un annullamento che si incrocia con il
  risultato arriva per un'istanza del server che non esiste più. L'epoch dell'annullamento non è 0, quindi il server lo scarta, e il
  client riceve il risultato come al solito.
- `[Deadline(600)]` costa un campo per ogni istanza e nessun oggetto timer. Quando il tempo scade, `OnDeadline` rilascia solo quel job,
  e la connessione e gli altri job continuano.
- In `END OnActivate`, consegna il risultato a un oggetto che vive più a lungo della conversazione. Poi l'istanza torna nel suo pool per
  il job successivo.

**Perché funziona.** Il ciclo di vita di un job è una sola macchina a stati dichiarata, che entrambi gli host eseguono e fanno
rispettare. Le solite race condition non possono verificarsi, perché ogni stato ha un solo leader e l'epoch scarta i pack vecchi. Un
job costa un'istanza da un pool e un campo di scadenza. Non servono una tabella dei job, il polling o la pulizia.

**Limiti.** In uno stato che il server guida, un annullamento è solo una richiesta a cui il server risponde, e la descrizione lo
mostra. `[Deadline]` e `[Idle]` terminano un'istanza, ma `[ReceiveTimeout]` e `[TransmitTimeout]` terminano l'intera connessione.

→ MANUAL: [Quando la forma breve RPC non basta](MANUAL.it-IT.md#when-the-rpc-shorthand-is-not-enough) ·
[Il lato che guida uno stato](MANUAL.it-IT.md#the-side-that-leads-a-state) ·
[Apertura di un'istanza e il suo limite](MANUAL.it-IT.md#opening-an-actor-instance-and-its-limit) ·
[Come termina un'istanza](MANUAL.it-IT.md#how-an-actor-instance-ends) ·
[\[Deadline\] e \[Idle\]](MANUAL.it-IT.md#per-instance-timers-deadline-and-idle) ·
[Il tuo codice vive nell'attore](MANUAL.it-IT.md#your-code-lives-in-the-actor)

</details>

<a id="r9-fan-out-subscriptions-with-leases"></a>
### R9. Sottoscrizioni fan-out con lease

*Dove: dati di mercato ai trader · una nuova configurazione o un avviso a ogni veicolo di un modello · chat room · chi osserva una lista in tempo reale.*

**Problema.** Un evento deve raggiungere ogni sottoscrittore di un feed, attraverso qualsiasi connessione o relay. I sottoscrittori
arrivano e se ne vanno, e alcuni di loro spariscono senza annullare la sottoscrizione.

**Fatto a mano.**

- mappe dei sottoscrittori per ID di connessione, sotto un lock,
- timestamp dei lease e un thread di pulizia,
- codice di pulizia su ogni percorso che chiude una connessione,
- un percorso separato per i sottoscrittori che arrivano tramite un gateway.

**AdHoc.** Una sottoscrizione è un attore con stato con l'attributo `[Grouped]`, e `[Idle]` è il suo lease:

```csharp
interface Telemetry : Connects<Vehicle, Backend>
{
    [Idle(300)]                                   // un veicolo che smette di rinnovare viene rilasciato
    [Grouped]                                     // il Backend raccoglie in gruppi le istanze di tutte le connessioni
    interface Subscription : Actor
    {
        int Actor.MaxActiveInstances => 4;

        [L____________<Live, Vehicle.Subscribe>] // «modello X, regione Y»
        struct Start { }

        [____________r<(Backend.ConfigUpdate, Backend.RegionAlert)>]
        [l____________<Vehicle.Subscribe>]        // i rinnovi spostano in avanti il lease
        [L____________<End, Vehicle.Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![La memoria del backend contiene Connection.Groups, una lista di tre gruppi: modello X regione Y, modello X regione Z e piano 3. Ogni gruppo è una catena di istanze di sottoscrizione, collegate tramite i propri campi prev e next. In testa a ogni catena c'è un lock: il gruppo è il proprio lock. Un ConfigUpdate entra nel primo gruppo e percorre la sua catena. Da ogni membro, un pack va nella coda di invio del veicolo di quel membro, quindi un veicolo lento non ritarda gli altri. A destra ci sono sei veicoli, ognuno con il proprio collegamento al backend. Tre membri escono da soli. V4 esce dal primo gruppo dopo che il suo Unsubscribe termina l'istanza. V3 svanisce dal secondo gruppo quando Idle 300 scade, perché V3 ha fermato i suoi rinnovi. V6 cade fuori dal terzo gruppo quando un fulmine interrompe la sua connessione. Il piè di pagina dice: niente mappa dei sottoscrittori, niente thread di pulizia, ingresso e uscita in O(1) senza allocazione, e Idle conta solo ciò che invia il veicolo.](docs/img/readme-recipe-fanout.it-IT.svg)


Il tuo codice sul backend (Java). Una sottoscrizione entra in un gruppo, e un push percorre un gruppo:

```java
// arriva una sottoscrizione: l'istanza entra nel gruppo del suo modello e della sua regione (groupFor è tuo)
Subscription.State.Start.OnReceived.Vehicle_Subscribe.handlers.add(
        (pack, conn, actor, transmitter) -> actor.join(conn, groupFor(pack)));

// un push a un gruppo: percorrilo sotto il suo lock - ogni invio mette solo in coda
g.acquire();
try { for (Subscription s = g.head; s != null; s = s.next) Subscription.State.Live.ONE.transmitter.send(update, s.connection, s); }
finally { g.release(); }
```

**In fase di esecuzione.**

- Entrare in un gruppo o uscirne costa O(1) e non alloca nulla. Percorri un gruppo sotto il suo lock, con `acquire` e `release` come
  sopra. TypeScript ha un solo thread, quindi percorre un gruppo senza lock.
- Lo scorrimento del gruppo tiene il lock solo mentre mette i pack nelle code, perché un invio mette solo un pack nella coda della sua connessione.
  Una coda piena rifiuta il pack con `false`, quindi un veicolo lento non ritarda mai gli altri.
- Un'istanza esce da sola dal suo gruppo, nel suo `Release`. Questo avviene dopo `Unsubscribe`, quando `[Idle]` o una `[Deadline]`
  scade, o quando la sua connessione o il suo tunnel si chiude. Di conseguenza, un gruppo non contiene mai un sottoscrittore che non
  c'è più.
- `[Idle]` conta solo i pack che arrivano dal veicolo. Gli aggiornamenti che invii in push a un sottoscrittore sparito non lo mantengono
  attivo.
- Allo stesso modo, `Connection.Groups` tiene liste di gruppi di altri tipi: strumenti, modelli, regioni o stanze.
- I sottoscrittori dietro host di relay funzionano allo stesso modo. Se dichiari l'attore su una connessione virtuale, il server mette
  nei suoi gruppi le istanze di tutti i suoi relay. Quando un tunnel si chiude, i suoi membri escono dai loro gruppi.
- All'interno di una connessione, un attore multicast (`MaxActiveInstances => +4`) aggiunge un indirizzo di gruppo sul filo.
  `cast(pack, connection)` invia il pack una sola volta, e il peer lo consegna a ogni membro.

**Perché funziona.** Ogni modo in cui la conversazione può terminare termina anche l'appartenenza, quindi non servono una tabella dei
sottoscrittori, un thread di pulizia o record di lease. I dati che tieni per un sottoscrittore sono nell'istanza, e ogni gestore riceve
l'istanza. Per i dati di mercato, i tick diventano più piccoli con `[MinMax]`, i varint e `TimeSpanDef` per i momenti recenti
([R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes)). Gli ordini passano su una tratta garantita sulla stessa
connessione ([R4](#r4-a-client-that-never-loses-an-order-or-an-event)).

**Limiti.** Un gruppo è una lista nella memoria di un solo processo host. Se un backend ha più processi, il tuo codice deve
instradare tra di essi. Uno sciame `UNLIMITED` non imposta alcun limite al numero di istanze che un peer può aprire. Usalo solo tra
host fidati.

→ MANUAL: [Attori di molte connessioni: \[Grouped\]](MANUAL.it-IT.md#actors-of-many-connections-grouped) ·
[\[Deadline\] e \[Idle\]](MANUAL.it-IT.md#per-instance-timers-deadline-and-idle) · [L'indirizzo di gruppo](MANUAL.it-IT.md#the-group-address) ·
[Come termina un'istanza](MANUAL.it-IT.md#how-an-actor-instance-ends) · [Modalità di concorrenza](MANUAL.it-IT.md#concurrency-modes)

</details>

<a id="r10-files-media-and-ota-updates-of-any-size-resumable"></a>
### R10. File, contenuti multimediali e aggiornamenti OTA di qualsiasi dimensione, riprendibili

*Dove: firmware per veicoli e controller sul campo · allegati video in una chat o in un'app per l'assistenza sul campo · archivi tra servizi.*

**Problema.** Centinaia di megabyte devono passare attraverso un collegamento che cade, verso un host che non può tenerli in memoria.
Dopo una caduta, un trasferimento non deve ricominciare da zero e non deve attendere all'infinito. Il ricevitore deve verificare i dati
prima di usarli.

**Fatto a mano.**

- endpoint multipart o di download per intervalli,
- un protocollo di ripresa con blocchi e offset,
- file temporanei su ogni hop,
- un passaggio di checksum e un timeout per ogni trasferimento,
- verifiche della dimensione dopo l'arrivo dei dati.

**AdHoc.** Scegli lo strumento in base alla forma del trasferimento:

| Il trasferimento | Dichiara | Cosa ottieni |
|:--|:--|:--|
| un file o un archivio di lunghezza nota | un campo `[S(N)] File` | una lunghezza varint, poi i byte, che vanno dalla tua sorgente al socket e dal socket al tuo sink.<br>Se il totale supera `N`, il ricevitore lo rifiuta prima di leggere un byte del payload |
| un feed in tempo reale, o dati la cui lunghezza non è nota all'inizio | un campo `[S(N)] Stream` | blocchi `[len][data] … [0x0000]`, ogni lunghezza in due byte.<br>La sorgente può fermarsi in anticipo o non fermarsi mai.<br>Entrambi i lati fanno rispettare `[S(N)]` |
| centinaia di MB attraverso un collegamento che cade | pack di blocchi in un attore con stato + `Resumable<Sender, Chunk>` | un socket perso sospende la sessione.<br>Dopo la riconnessione, il journal invia di nuovo esattamente i dati che il ricevitore non ha ricevuto interi |
| un riavvio, o un'interruzione più lunga della sessione | un offset in un pack, che il ricevitore conserva in un'archiviazione persistente | una nuova sessione continua da quell'offset |

AdHoc trasferisce così i propri progetti: ogni caricamento di una descrizione e ogni download di codice generato è una lista di voci
`(path, [S(0x5_000_000)] Stream)`. AdHoc le comprime durante il trasferimento, e nessun buffer ha da nessuna parte la dimensione
dell'archivio.

Un aggiornamento OTA attraverso un collegamento cellulare usa insieme le ultime due righe:

```csharp
/**
<see cref = 'InJAVA'/>-                                  // sul veicolo, FirmwareChunk è astratto...
<see cref = 'FirmwareChunk'/>
<see cref = 'InJAVA'/>                                   // ...e ogni altro pack è concreto
*/
struct Vehicle : Host { }

class FirmwareChunk { uint offset; [D(65_536)] Binary[,] data; }   // fino a 64 KiB per blocco

[Resumable(60 * 60 * 24)]                                // una sessione sospesa attende un giorno
interface Telemetry : Connects<Vehicle, Fleet>
{
    /* ... i tuoi stati di login ... */

    interface Update : Actor
    {
        int Actor.MaxActiveInstances => 1;               // un aggiornamento alla volta per veicolo

        [____________R<Offered, FirmwareOffer>]          // dimensione, uno sha256 [D(32)] Binary[], una firma [D(64)] Binary[]
        struct Start { }

        [L____________<Downloading, Accept>]             // Accept { uint from_offset; }
        [L____________<End, Decline>]
        struct Offered { }

        [Deadline(6 * 3600)]                             // al massimo sei ore
        [____________r<FirmwareChunk>]
        [l____________<Progress>]
        [L____________<End, (Installed, Rejected)>]
        struct Downloading { }
    }

    interface FromFleet : Resumable<Fleet, FirmwareChunk> { int resumable_megabytes => 128; }
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![Fascia superiore: il backend legge un'immagine di 100 MB dal disco a blocchi in un solo piccolo buffer del socket. Un treno di pack FirmwareChunk percorre il filo. Ogni pack ha un offset e fino a 64 KiB di dati. Sul veicolo, i dati di ogni blocco arrivano come una finestra del buffer di ricezione. Vanno direttamente nella flash, senza un array da 64 KiB. Ogni host ha un indicatore di memoria piatto: un buffer per ogni direzione, per dati di qualsiasi dimensione. Fascia centrale: la macchina a stati Update, con gli stati Start, Offered, Downloading ed End. FirmwareOffer (uno sha256 da 32 byte e una firma da 64 byte) arriva dal backend. Accept con from_offset, o Decline, arriva dal veicolo. FirmwareChunk e Progress sono cicli su Downloading. Installed o Rejected va a End. Downloading ha una clessidra con una Deadline di sei ore e un badge: MaxActiveInstances 1, un aggiornamento alla volta. Fascia inferiore: una barra di avanzamento con una cella per ogni blocco. In corrispondenza di un fulmine, il socket viene perso e il backend sospende la sessione. Dopo la riconnessione, il login e la rivendicazione, il veicolo indica la sua posizione. Le due celle dopo questa posizione hanno un contorno: il journal le invia di nuovo, una volta ciascuna e in ordine. Il blocco che la perdita ha interrotto continua dal byte in cui si è fermato. In corrispondenza di un simbolo di alimentazione, il veicolo si riavvia e la sua sessione non c'è più. Un indicatore arancione, Accept con from_offset, mostra una nuova sessione che continua dall'offset che il veicolo ha conservato.](docs/img/readme-recipe-big-transfers.it-IT.svg)


**In fase di esecuzione.**

- L'uso della memoria non cresce. Un condotto `File` o `Stream` sposta i byte a blocchi tra la tua sorgente o il tuo sink e l'unico
  buffer del socket della sua direzione. Nell'OTA, `FirmwareChunk` è astratto sul veicolo, quindi i dati di ogni blocco arrivano
  come finestre del buffer di ricezione. Il tuo codice scrive queste finestre direttamente nella flash, senza un array da 64 KiB.
- Interruzioni brevi: il backend sospende la sessione, con `Update` in `Downloading`. Il veicolo torna, e il tuo login rivendica la
  sessione. Poi il veicolo indica la posizione fino alla quale i suoi dati sono interi. Il backend invia di nuovo il suo journal da
  quella posizione: ogni blocco una sola volta, in ordine. Un blocco che la perdita ha interrotto a metà continua dal byte in cui il
  socket si è fermato.
- Riavvii e interruzioni lunghe: il journal dura solo quanto la sessione sospesa (qui, un giorno). Dopo un riavvio, il veicolo non ha
  più il suo lato del journal. Per questo caso, il veicolo conserva il suo offset in un'archiviazione persistente e risponde
  `Accept { from_offset }` in una nuova sessione. Il backend si sposta a quella posizione nel suo file immagine. Senza `FromFleet`,
  questo offset da solo dà una variante senza journal.
- `sha256` e `signature` sono array `Binary` di dimensione fissa senza prefisso di lunghezza. Il tuo codice li verifica prima di
  rispondere `Installed`. `[Deadline]` termina un download bloccato. `MaxActiveInstances => 1` rifiuta un secondo aggiornamento.

**Perché funziona.** La ripresa si dichiara, non si costruisce. Per le interruzioni servono un pack di blocchi e una tratta garantita.
Per i riavvii serve un campo offset. Il processo di aggiornamento è una sola macchina a stati che entrambi i lati eseguono: offerta,
accettazione o rifiuto, download con avanzamento, installazione o rigetto.

Un'immagine da 1 GB usa gli stessi buffer del socket di un pack di stato da 64 byte. La descrizione determina l'unico costo in più:
sul backend, fino a 128 MB di journal non confermato, per ogni connessione di un veicolo. Questo journal è prima in memoria, poi in
file da 4 MB sul disco. La variante con il solo offset non ha questo costo.

**Limiti.** Uno `Stream` o un `File` può essere in transito al momento di una perdita. Continua dal byte in cui si è fermato solo se
il suo pack è a consegna garantita e il journal è ancora disponibile. Un riavvio perde il journal, quindi i collegamenti che cadono
usano pack di blocchi: il loro offset resta dopo la perdita del journal. Una sorgente di un condotto viene eseguita sul ciclo di
trasmissione e deve rispondere rapidamente a `Read`. Il lato che avvia la connessione ripristina il proprio stato quando scatta
`resume`.

→ MANUAL: [Condotti grezzi](MANUAL.it-IT.md#raw-conduits---stream-and-file) · [Il limite di dimensione \[S(N)\]](MANUAL.it-IT.md#the-size-cap-of-a-conduit---sn) ·
[Consegna di un archivio di qualsiasi dimensione](MANUAL.it-IT.md#worked-example---delivering-an-archive-of-any-size) ·
[Binary, File o Stream](MANUAL.it-IT.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes) ·
[Consegna garantita](MANUAL.it-IT.md#guaranteed-delivery) · [Pack in transito al momento di una perdita](MANUAL.it-IT.md#packs-in-flight-at-the-moment-of-loss) ·
[Pack astratti](MANUAL.it-IT.md#abstract---your-code-holds-the-data) ·
[Ripristino di un lato ricevente](MANUAL.it-IT.md#restoring-the-state-of-a-receiving-side)

</details>

<a id="r11-a-log-broker-that-compresses-once-and-fans-out"></a>
### R11. Un broker di log che comprime una sola volta e invia in fan-out

*Dove: log di eventi e di audit · cronologia della telemetria · log di viaggio dei dispositivi.*

**Problema.** I produttori inviano eventi, e un broker li scrive sul disco e li consegna a molti consumatori. Si verifica uno di due
problemi:

- Il broker decomprime ogni batch e lo comprime di nuovo per ogni consumatore.
- La compressione avviene fuori dal protocollo, e i messaggi tipizzati vanno persi.

Inoltre il broker dipende dallo schema di ogni evento.

**Fatto a mano.**

- buste di batch con un flag di compressione,
- un broker che decodifica i record per aggiungerli e li codifica di nuovo per ogni consumatore,
- un registro degli schemi che il broker legge.

**AdHoc.** Metti un trim dentro una catena di trasformazione: `Zstd` a sinistra del taglio, `ChaCha20` a destra. Questo è l'esempio
svolto del MANUAL:

```csharp
interface FromProducer : IfSendingFrom<Producer, ProducerToBroker> { }
interface FromBroker   : IfSendingFrom<Broker,   BrokerToConsumer> { }

// memorizzato compresso: il broker decrittografa il collegamento, conserva il blob Zstd e non vede mai un Event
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
<summary>Come viene eseguito, perché funziona, limiti</summary>

![Un produttore ha un Event tipizzato. Comprime l'Event una sola volta con Zstd e lo crittografa con ChaCha20 per il suo collegamento. Il broker esegue solo il cifrario inverso con la chiave di quel collegamento. Aggiunge il blob compresso a un log di sola aggiunta fatto di mattoni con la lettera z. L'etichetta del log dice: blob Zstd, mai un Event. Il broker non ha schema, compressore né codice Event. In uscita, il broker crittografa gli stessi byte con la chiave del collegamento di ogni consumatore. Quattro consumatori decrittografano e decomprimono i byte e ottengono un Event tipizzato. Una tabella sotto mostra: compressione 1 volta nel produttore, nuova compressione 0 volte nel broker, decompressione N volte nei consumatori. Un righello mostra la catena: foglia, Zstd, il segno del taglio, ChaCha20, filo. Il broker esegue solo la parte a destra del taglio. La parte a sinistra del taglio è la forma memorizzata, un blob Zstd.](docs/img/readme-recipe-log-broker.it-IT.svg)


**In fase di esecuzione.**

- Producer → Broker: il produttore serializza e comprime l'`Event` una sola volta, poi lo crittografa per questa connessione. Il broker
  esegue solo `ChaCha20⁻¹` e aggiunge i byte compressi al suo log: `store(bytes)`.
- Broker → Consumer: il broker restituisce gli stessi byte, `replay(bytes)`, crittografati con la chiave della connessione di quel
  consumatore. Il consumatore decrittografa e decomprime i byte e ottiene un `Event` tipizzato.
- Sul broker, `Event` è byte in ingresso e byte in uscita. Il broker non costruisce mai un `Event` e non ne codifica mai uno di nuovo.
  Per questo motivo, il generatore non dà al broker codice per il tipo `Event`.
- Tutte le altre tratte eseguono la catena completa, con un `Event` tipizzato a entrambe le estremità.

**Perché funziona.** N consumatori costano una compressione, non N. Il disco resta piccolo, e il broker non ha compressore né schema.
Quando gli eventi ricevono nuovi campi, non modifichi il broker e non lo compili di nuovo. Ogni collegamento ha la propria chiave di
sessione per la crittografia, e il log resta compatto. La conservazione e la riproduzione usano i byte sul disco così come sono. Puoi
tenere i consumatori attivi come attore `[Grouped]` con un lease `[Idle]` ([R9](#r9-fan-out-subscriptions-with-leases)).

**Limiti.**

- Entrambi i collegamenti richiedono un trasporto crittografato: il `ChaCha20` a livello di pack usa le chiavi di sessione di ogni
  connessione. Il broker detiene queste chiavi e vede il testo in chiaro compresso.
- Se il broker non deve vedere il testo in chiaro, usa uno stadio di cifrario tuo con una chiave che solo produttori e consumatori
  condividono. Poi taglia all'estremità verso il filo: questo è l'archivio senza chiavi di [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read).
- La catena a sinistra del taglio (`Zstd` e il suo livello) è il formato persistente del log. Dalle un nome una sola volta in un flow. Per
  cambiarla, dichiara un nuovo flow accanto a quello vecchio, e non modificare il flow vecchio.

→ MANUAL: [Un broker di log che ignora lo schema](MANUAL.it-IT.md#worked-example---a-schema-blind-log-broker) ·
[La profondità decide cosa deve eseguire l'archivio](MANUAL.it-IT.md#the-depth-decides-what-the-store-must-run) ·
[I tre trim](MANUAL.it-IT.md#the-three-trims-and-who-holds-what) · [Chiavi di un cifrario](MANUAL.it-IT.md#keys-of-a-cipher) ·
[Insidie dei trim](MANUAL.it-IT.md#trim-pitfalls)

</details>

<a id="r12-least-knowledge-hosts-every-role-sees-only-its-own-messages"></a>
### R12. Host a conoscenza minima: ogni ruolo vede solo i propri messaggi

*Dove: livelli di client di prova e a pagamento · console del personale · servizi per partner e di analisi · classi di dispositivi con diritti diversi.*

**Problema.** Ogni servizio e ogni client include la stessa libreria di messaggi. Di conseguenza, un client ospite ha il codice per
costruire i messaggi del personale, e un servizio di analisi ha i tipi delle credenziali. I gestori verificano a mano «chi può inviare
cosa, e quando».

**Fatto a mano.**

- una libreria di messaggi condivisa su tutti gli host,
- un middleware di autorizzazione che esamina i tipi di messaggio per ogni ruolo,
- verifiche dell'ordine nei gestori («non prima del login»),
- sottoinsiemi di DTO per ogni livello di client,
- limiti speciali contro i peer che aprono troppo o inviano troppo.

**AdHoc.** Una connessione elenca i pack che ogni lato può inviare in ogni stato, e i tag e i template di filtro selezionano i pack
per ruolo:

```csharp
public class Catalog
{
    public class Item  { int sku; string title; }
    public class Price { int sku; long cents; }

    /// 🔒 solo per il personale
    public class Margin { int sku; int percent; }
}

[SkipDoc(@"🔒")]
interface NoStaff<SCOPE> { }                    // una regola scritta una volta, applicata ovunque

interface GuestLink : Connects<Shop, Guest>
{
    [l____________<NoStaff<@Catalog>>]          // Item e Price: Margin non è nel codice di Guest
    [____________r<Guest.Browse>]
    struct Start { }
}

interface StaffLink : Connects<Staff, Shop>
{
    [L____________<Authorizing, Staff.Login>]   // prima del login: Login, nient'altro
    struct Start { }

    [____________R<Working, Welcome>]
    [____________R<Close, Denied>]
    struct Authorizing { }

    [l____________<Staff.SetPrice>]
    [____________r<@Catalog>]                   // il personale vede tutto il catalogo, Margin incluso
    struct Working { }
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![Una matrice. Le righe sono gli host: Guest in TypeScript, Staff in C# e Shop in Java. Le colonne sono i pack: Item, Price, Margin con un tag a lucchetto, Browse, Login, Welcome e Denied, SetPrice. Una cella piena indica che il pack viene generato in quell'host. Una cella vuota indica che il pack non è nel codice di quell'host. Guest ha solo Item, Price e Browse. Staff ha tutti i pack tranne Browse. Shop li ha tutti. Un imbuto con l'etichetta SkipDoc lucchetto tiene Margin fuori dal collegamento dell'ospite e barra la cella Guest Margin. A sinistra ci sono gli stati del collegamento del personale. Start accetta solo Login da Staff. In Authorizing, Shop risponde Welcome o Denied. Denied va a Close, e Welcome va a Working. In Working, Staff invia SetPrice, e Shop invia il catalogo. Un SetPrice barrato in Start viene rifiutato prima di uscire e segnalato come DISCARDED_BYSTATE. A destra ci sono quattro barriere di protezione. Un pack che lo stato non consente viene rifiutato e segnalato. Un ID del pack sconosciuto chiude la connessione come collegamento perso. Un'istanza oltre MaxActiveInstances interrompe la connessione. Un condotto oltre il suo limite S(N) causa un'eccezione.](docs/img/readme-recipe-least-knowledge.it-IT.svg)


| Host | Il suo codice generato contiene | Non nel suo codice |
|:--|:--|:--|
| `Guest` (TypeScript) | `Item`, `Price`, `Browse` | `Margin`, `Login`, `SetPrice`, `Welcome`, `Denied` |
| `Staff` (C#) | `Login`, `Welcome`, `Denied`, `SetPrice`, `Item`, `Price`, `Margin` | `Browse` |
| `Shop` (Java) | tutti gli otto pack | - |

**In fase di esecuzione.**

- Il codice di un host contiene solo le parti che l'host usa. Queste sono le sue connessioni, i pack che invia o riceve e i tipi di
  cui sono fatti questi pack. Un pack che un ruolo non deve inviare né analizzare non è nel codice dell'host per quel ruolo.
- Prima che un pack esca, lo stato corrente verifica il suo ID. Un `SetPrice` prima del login viene rifiutato e segnalato
  (`DISCARDED_BYSTATE`). Un ID inatteso che arriva va al gestore degli errori del ricevitore.
- Se il ricevitore non riesce affatto a smistare un ID del pack, chiude la connessione come collegamento perso, e una sessione
  riprendibile viene sospesa. Su una linea seriale, il ricevitore scarta solo quel frame. Se un peer apre un'istanza di attore oltre
  `MaxActiveInstances`, la sua connessione viene interrotta. Un condotto oltre il suo `[S(N)]` fallisce con un'eccezione.
- Un host che conserva soltanto un payload dietro un trim non riceve codice per il tipo del payload
  ([R1](#r1-object-storage-that-keeps-bytes-it-cannot-read)).

**Perché funziona.** La struttura del codice generato dà a ogni host il privilegio minimo. Un pack che un host non deve inviare né
analizzare non è nel suo codice generato. Sono le macchine a stati generate dei due lati a far rispettare l'ordine del protocollo,
non il codice dei tuoi gestori. I tag rendono facile gestire una descrizione grande: un nuovo pack in `Catalog` con il tag 🔒 resta
da solo fuori dal collegamento dell'ospite.

**Limiti.**

- Questa non è autenticazione. Per sapere chi è il peer, servono comunque il tuo login e il fissaggio della chiave del server nel
  trasporto.
- Un pack che due livelli condividono è nel codice di entrambi i livelli. Se i livelli devono avere pack diversi, dividi il pack.
- I pattern di filtro sono espressioni regolari che distinguono tra maiuscole e minuscole e non sono ancorate. Un tag emoji deve
  corrispondere code point per code point.
- Le persone con diritti diversi su un solo host sono ruoli, non host: vedi [R23](#r23-roles-and-rights-who-may-use-what-on-one-host).

→ MANUAL: [Dichiarare una connessione](MANUAL.it-IT.md#declaring-a-connection) · [Pack Set](MANUAL.it-IT.md#pack-sets) ·
[Filtrare per nome e per documentazione](MANUAL.it-IT.md#filtering-a-set-by-name-and-by-documentation) ·
[Template di filtro](MANUAL.it-IT.md#filter-templates-f) ·
[Cosa produce il generatore per attori e stati](MANUAL.it-IT.md#what-the-generator-produces-for-actors-and-states) ·
[Cosa rende un host da aggiornare](MANUAL.it-IT.md#what-makes-a-host-one-to-update) · [Perdita e intenzione](MANUAL.it-IT.md#loss-versus-intent)

</details>

<a id="r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes"></a>
### R13. Ogni byte costa tempo di trasmissione: telemetria in una manciata di byte

*Dove: tracker e veicoli su collegamenti cellulari o satellitari · radio a basso consumo · app mobili con dati a consumo · qualsiasi
flusso di campioni che non si ferma mai.*

**Problema.** Migliaia di dispositivi inviano un campione al secondo, e ogni byte costa tempo di trasmissione, batteria e denaro. Un
formato di testo ripete i nomi dei campi e scrive i numeri come cifre. I layout impacchettati a mano smettono di coincidere tra il
firmware e il backend, e nessuno ricorda l'offset o la scala di un valore grezzo.

**Fatto a mano.**

- impacchettamento dei bit per ogni messaggio e ogni linguaggio,
- convenzioni «valore × 10 in uno short» in una wiki,
- trucchi speciali per i timestamp.

**AdHoc.** Dichiara ciò che sai di ogni valore: il suo intervallo, dove si concentrano i suoi valori e quanto è recente. Poi il
generatore sceglie la forma sul filo. Il tuo codice continua a usare il valore fisico (il livello exTernal), e i codici restano
all'interno del codice generato e sul filo.

```csharp
class SecondsADay : TimeSpanDef                       // un momento recente: 3 byte, passi di 6 ms
{
    public TimeSpan interval  => TimeSpan.FromDays(1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
enum Gear { P, R, N, D }                              // 4 valori: un codice a 2 bit
class UnitAttribute : Attribute { public UnitAttribute(string symbol) { } }   // i tuoi metadati

class Sample
{
    SecondsADay                          taken;       // 3 byte invece di 6 per un DateTime
    [Unit("degC"), MinMax(-40, 125)] short coolant;   // 166 valori: 1 byte, inviato come valore + 40
    [MinMax(0, 100)]                 byte  fuel_pct;  // 101 valori: un campo a 7 bit
    Gear                                   gear;      // 2 bit
    bool                                   ignition;  // 1 bit
    [X(1_000)]                       int   accel;     // ZigZag intorno a 0: entro ±127, un bit di lunghezza + 1 byte
    [V(30_000, 0)]                   int   lease;     // di solito vicino a 30 000: inviato come 30 000 - valore
    ushort?                                dtc;       // assente: un bit null, nient'altro
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![Tu dichiari ciò che sai, e il generatore sceglie i bit. Gli otto campi di un Sample di telemetria sono in tre colonne: la dichiarazione, cosa dice dei valori e il costo sul filo. Una finestra TimeSpanDef di circa le ultime 28 ore costa 3 byte. Una temperatura MinMax(-40, 125) costa 1 byte e va come valore + 40. Una percentuale MinMax(0, 100) costa 7 bit. Un'enumerazione con quattro valori costa 2 bit. Un bool costa 1 bit. Questi campi di bit sono impacchettati insieme e arrotondati per eccesso a byte interi. Un varint X(1_000) ha valori di solito piccoli, positivi o negativi. Entro ±127 costa un bit di lunghezza e un byte. Un varint V(30_000, 0) ha valori di solito vicini al suo limite superiore. Vicino a 30.000 costa un bit di lunghezza e un byte, e lontano da 30.000 costa due byte. I bit di lunghezza vanno nei byte dei campi di bit. Un ushort nullable assente costa un bit null. Un nastro sotto mostra tre livelli. Sono i valori exTernal che vede il tuo codice, i codici inTernal nell'oggetto generato e i bit e i byte ioT sul filo. Un richiamo dice che l'attributo personalizzato Unit e l'intervallo diventano costanti in tutti i linguaggi e non vanno mai sul filo. Un altro richiamo dice che il pack di esempio Reading del MANUAL occupa 14 byte dopo il suo ID del pack.](docs/img/readme-airtime-bits.it-IT.svg)


**In fase di esecuzione.**

- **Intervalli.** `[MinMax]` memorizza `value - min`, quindi solo l'estensione dell'intervallo determina la larghezza. Un'estensione
  inferiore a 128 è un campo di bit che condivide i byte con gli altri campi di bit del pack. Un'estensione fino a 255 occupa un byte.
  Un'estensione maggiore occupa esattamente i byte che le servono, quindi sono possibili anche 3, 5, 6 o 7 byte.
- **Distribuzioni.** `[A]`, `[V]` e `[X]` indicano dove si concentrano i valori: vicino a un limite inferiore, a un limite superiore o a
  un centro. Il generatore sottrae quel punto, quindi sul filo va un numero piccolo. Un varint AdHoc non porta il segno: una piccola
  variazione negativa non costa mai 10 byte.
- **Tempo e pack piccoli.** `DateTime` occupa 6 byte. `TimeSpanDef` paga solo per una finestra di momenti recenti, e `DateTimeDef` solo
  per un intervallo dichiarato. Un pack con campi che stanno in 64 bit è un Value Pack: un intero, nessun oggetto (TypeScript: fino a
  53 bit).
- **Niente nomi, niente tag.** Un pack è il suo ID e i suoi campi per posizione. Il pack di esempio `Reading` del MANUAL occupa 14 byte
  dopo il suo ID del pack. Ha un ID del sensore, una temperatura con un intervallo, un bit di allarme, un varint di pressione, una
  sequenza facoltativa, un'etichetta e due campioni.
- **Unità come costanti.** `[Unit("degC")]` diventa una costante del campo in tutti i linguaggi e non va mai sul filo. Con questa
  costante e i `MIN` / `MAX` generati, una dashboard TypeScript imposta la dimensione del suo indicatore senza numeri copiati.

**Perché funziona.** Il generatore crea un solo layout dei bit per tutti gli host e i linguaggi, quindi il firmware e la dashboard
concordano sempre su offset e scale. Scrivi una sola volta la tua conoscenza del dominio, e questa diventa la codifica. AdHocAgent
verifica queste dichiarazioni e rifiuta:

- un intervallo con un solo valore,
- due attributi di intervallo su un campo,
- un varint con un'estensione che sta in un byte.

**Limiti.** Un intervallo dichiarato è un limite rigido: non puoi inviare un valore fuori da esso. L'ordine dei campi fa parte del
formato sul filo. `TimeSpanDef` è solo per i momenti recenti. Se il `[MinMax]` di un `double` sta in un `float`, il campo diventa un
`float`.

→ MANUAL: [Come i valori diventano byte](MANUAL.it-IT.md#how-values-become-bytes) ·
[Restringere con MinMax](MANUAL.it-IT.md#narrowing-a-primitive-field-with-minmax) ·
[Gli attributi varint](MANUAL.it-IT.md#the-varint-attributes-a-v-and-x) ·
[TimeSpanDef](MANUAL.it-IT.md#timespandef-a-recent-moment) · [Value Pack](MANUAL.it-IT.md#value-packs) ·
[Il layout di un pack sul filo](MANUAL.it-IT.md#the-layout-of-a-pack-on-the-wire) ·
[Costanti di intervallo](MANUAL.it-IT.md#range-constants-in-the-generated-code) · [Attributi personalizzati](MANUAL.it-IT.md#custom-attributes)

</details>

<a id="r14-protocol-enforced-workflows-no-command-out-of-order"></a>
### R14. Flussi di lavoro imposti dal protocollo: nessun comando fuori sequenza

*Dove: un braccio robotico, un AGV o una gru che si muove solo quando è armato · console di operatore per il controllo di dispositivi,
back office di pagamento e distribuzioni · qualsiasi caso in cui un comando pericoloso deve seguire una sequenza.*

**Problema.** Il movimento è consentito solo dopo un passaggio esplicito di armamento. Il robot deve rifiutare un jog che arriva
mentre è disarmato, e deve fermarsi quando la console non invia nulla (un dispositivo di uomo morto). Una seconda sessione di
movimento non deve mai aprirsi sul collegamento.

**Fatto a mano.**

- una macchina a stati su ogni lato, che le revisioni del codice mantengono uguale,
- clausole di guardia in ogni gestore,
- timer di heartbeat,
- tabelle di lock.

**AdHoc.** La conversazione è una macchina a stati nella descrizione. Gli attributi sugli stati impostano i tempi:

```csharp
interface Control : Connects<Console, Robot>
{
    interface Motion : Actor
    {
        int Actor.MaxActiveInstances => 1;                  // una sola sessione di movimento per collegamento

        [L____________<Arming, Console.Arm>]                 // solo un Arm esce da Safe
        struct Safe { }

        [Deadline(3)]                                        // il robot risponde entro 3 s
        [____________R<Armed, Robot.ArmedAck>]
        [____________R<End, Robot.Refused>]
        struct Arming { }

        [Idle(1)]                                            // lease di uomo morto: lo tiene il Robot
        [l____________<(Console.Jog, Console.Heartbeat)>]
        [____________r<Robot.Pose>]
        [L____________<End, Console.Disarm>]
        struct Armed { }
    }

    (L____________, Robot.Status) status(Console.StatusQuery q);   // una lettura singola accanto al flusso di lavoro
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![La macchina a stati Motion di Control tra Console e Robot. La Console guida Safe, che passa ad Arming con Console.Arm. Il Robot guida Arming, che Deadline(3) limita. Arming passa ad Armed con Robot.ArmedAck o termina con Robot.Refused. La Console guida Armed. Armed resta in Armed con Jog e Heartbeat dalla Console e con Pose dal Robot, e termina con Console.Disarm. Il Robot tiene il lease Idle(1) di Armed. In basso a sinistra: i trasmettitori generati della Console, con un metodo di invio per ogni pack che lo stato consente. Safe ha Arm, Arming non ne ha nessuno, e Armed ha Jog, Heartbeat e Disarm. Una scheda tratteggiata mostra che Safe non ha un metodo per Jog. In basso al centro: se un Jog viene inviato in Safe, viene rifiutato prima che parta, come DISCARDED_BYSTATE. Un secondo Motion che il peer apre interrompe la connessione. Un secondo Acquire locale restituisce null. L'epoch scarta un pack in ritardo di uno stato precedente. In basso a destra: la sequenza temporale del Robot in Armed. Arrivano i tick di Jog e Heartbeat, poi un secondo di silenzio. Poi scatta OnDeadline, e il tuo codice esegue un arresto sicuro, mentre la connessione resta aperta. Contano solo i pack ricevuti.](docs/img/readme-guarded-workflow.it-IT.svg)


**In fase di esecuzione.**

- **Entrambi gli host eseguono la stessa macchina.** Ogni stato ha un trasmettitore generato con un metodo di invio solo per i pack
  che questo host può inviare in quello stato. Sulla console, il trasmettitore di `Safe` ha un invio per `Arm` e nessuno per `Jog`.
- **Ogni stato protegge i propri pack.** Se il tuo codice invia comunque un `Jog`, il codice generato lo rifiuta prima che parta
  (`DISCARDED_BYSTATE`). Un ID inatteso che arriva va al gestore degli errori del ricevitore. Solo il lato che guida uno stato può
  portarlo allo stato successivo. Un'epoch di 4 bit scarta un pack in ritardo.
- **Timer per ogni istanza.** `[Deadline(3)]` limita il tempo in cui un'istanza resta in `Arming`. Il robot tiene il lease
  `[Idle(1)]`, perché il robot non guida `Armed`. Se per un secondo non arriva nessun `Jog` o `Heartbeat`, scatta `OnDeadline`, e lì
  il tuo codice ferma gli assi, mentre la connessione resta aperta.
- **Un solo numero limita ogni collegamento a una sessione.** Con `MaxActiveInstances => 1`, un secondo `Acquire` locale restituisce
  `null`. Se un peer apre un'istanza in più, l'host considera il peer ostile e interrompe la connessione. Il limite vale per ogni
  connessione. Per una regola su molte console, scrivi il tuo codice nel punto di inserimento `Check limit`.

**Perché funziona.** Il flusso di lavoro è un artefatto revisionato nella descrizione, ed entrambi i lati lo impongono. Entrambe le
repliche cambiano stato sullo stesso pack, senza messaggio di sincronizzazione. Un timer costa un campo per ogni istanza (due con
`[Idle]`) e nessun oggetto timer. Una modifica del flusso di lavoro è una modifica del protocollo, e il report di impatto `.cs~` indica
esattamente gli host che la modifica interessa.

**Limiti.**

- I timer sono in secondi. Il lato che non guida lo stato tiene il lease `[Idle]`, quindi decidi quale lato guida.
- Gli attori su una connessione sono indipendenti. Per una regola come «solo dopo il login», crea una catena nell'attore della
  connessione stessa. Puoi anche scrivere la tua regola nel punto di inserimento `Check limit`.
- Un livello di protocollo si aggiunge a una catena di sicurezza hardware certificata, ma non la sostituisce.

→ MANUAL: [Stati](MANUAL.it-IT.md#states-the-phases-of-a-conversation) ·
[Il lato che guida uno stato](MANUAL.it-IT.md#the-side-that-leads-a-state) ·
[Cosa produce il generatore per attori e stati](MANUAL.it-IT.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline e Idle](MANUAL.it-IT.md#per-instance-timers-deadline-and-idle) ·
[Apertura di un'istanza e il suo limite](MANUAL.it-IT.md#opening-an-actor-instance-and-its-limit) ·
[Il tuo codice vive nell'attore](MANUAL.it-IT.md#your-code-lives-in-the-actor) ·
[Una vera macchina a stati](MANUAL.it-IT.md#a-real-state-machine-adhocs-communication-connection)

</details>

<a id="r15-ingest-straight-into-your-own-data-structures"></a>
### R15. Ingestione diretta nelle tue strutture dati

*Dove: motori di archiviazione, archivi di metriche e broker con righe, colonne e log propri · banchi di prova che riempiono buffer
circolari · gateway con poca RAM che spostano clip di telecamere e crash dump per centinaia di connessioni.*

**Problema.** Il livello di rete analizza ogni messaggio in un oggetto, e poi il tuo codice copia l'oggetto nelle strutture che usa
davvero. Di conseguenza, ogni messaggio viene copiato due volte, e devi mantenere uguali due modelli. I payload grandi vengono
costruiti interi in memoria, e un dispositivo piccolo non ha abbastanza RAM.

**Fatto a mano.**

- classi di messaggio e mapper,
- meccanismi di suddivisione in blocchi («parte 17 di 312»),
- una «dimensione massima del messaggio» che regoli per ogni distribuzione.

**AdHoc.** Contrassegna l'host come astratto: metti `-` dopo il suo marcatore di linguaggio (`--` rimuove anche i metodi di
uguaglianza e di hash). Poi ogni pack diventa un'interfaccia sui tuoi oggetti:

```csharp
/// <see cref='InJAVA'/>--                       // astratto: i dati li tiene il tuo codice
struct Engine : Host { }

class Block
{
    ulong                        sequence;
    [D(4096)] short[]            samples;        // esattamente 4096 campioni: nessuna lunghezza sul filo
    [D(64), MinMax(0, 7)] byte[] channel_state;  // 8 valori: 3 bit per elemento, compattati a livello di bit
}

class Capture                                    // a lunghezza aperta: la lunghezza non è nota all'inizio
{
    ulong                    sequence;
    [S(500_000_000)] Stream  raw;                // con limite su entrambi i lati
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![Due righe. In alto, attenuato: il pattern da evitare. Un buffer del socket passa attraverso un parser in un oggetto messaggio nell'heap (copia 1). Poi passa attraverso un mapper nelle tue strutture (copia 2). Accanto a questo percorso c'è una barra di memoria con la dimensione dell'intero messaggio. Sotto: un host astratto. Un Block passa attraverso un buffer di ricezione di 1 KB. Un riempimento contiene sequence e la finestra 1 dei campioni, e un riempimento successivo tratteggiato porta la finestra 2. Il parser generato chiama i tuoi setter, quindi i dati vanno direttamente nel tuo buffer circolare e nelle tue colonne. Un oggetto Block generato barrato mostra che questo oggetto non viene mai creato. A destra: Capture.raw, uno Stream, mostrato come blocchi con un prefisso di lunghezza che terminano con una lunghezza zero. Scorre nel tuo sink su file. La sua lunghezza non è nota all'inizio, ed entrambi i lati verificano il suo limite di dimensione. Striscia in basso: ogni connessione ha un buffer di invio di 1 KB, un buffer di ricezione di 1 KB e un piccolo stato del parser, per pack di qualsiasi dimensione. Un sink pieno ferma le letture dal socket. Di conseguenza, i dati non letti attendono nella rete. 64 stati di 3 bit occupano 24 byte, non 64.](docs/img/readme-ingest-direct.it-IT.svg)


**In fase di esecuzione.**

- **Campo per campo nei tuoi oggetti.** Il parser chiama i tuoi setter mentre decodifica il buffer di ricezione, e il serializzatore
  chiama i tuoi getter mentre riempie il buffer di invio. Non ci sono oggetti generati né copie. L'`_Allocator` generato ha una factory
  per ogni pack ricevuto. Questa factory seleziona il tuo oggetto.
- **Gli array arrivano come finestre** del buffer di ricezione. Gli elementi di un byte arrivano come il buffer stesso, `samples` in
  elementi interi, e gli stati di 3 bit in gruppi interi di otto. Il tuo codice copia ogni finestra direttamente nel tuo buffer
  circolare, nella colonna o nel file.
- **I dati a lunghezza aperta sono uno Stream.** `Capture.raw` inizia prima che la sua lunghezza sia nota. Il runtime legge la tua
  sorgente nella parte libera del buffer di invio e scrive i dati che arrivano nel tuo sink.
- **La memoria è due buffer per ogni connessione** e un piccolo stato del parser, per pack di qualsiasi dimensione. Il buffer
  predefinito in C# è di 1024 byte, e 1-8 KB è il valore abituale. Un sink pieno ferma le letture dal socket: i dati non letti
  attendono nella rete, non in memoria.

**Perché funziona.** Hai un solo modello, e nulla viene convertito due volte. Lo stesso pack può essere astratto sul motore e concreto
su un nuovo client, con gli stessi byte sul filo. Per dimensionare la memoria, calcoli «connessioni × due buffer». Nessun buffer ha la
dimensione del messaggio più grande, e non scrivi codice di suddivisione in blocchi. Anche un pack in un file o in una colonna di un
database ha gli stessi byte che ha sul filo.

**Limiti.** I gestori e le sorgenti dei flussi vengono eseguiti sui cicli della connessione, quindi una sorgente deve rispondere
rapidamente a `Read`. Sposta il lavoro pesante su un altro thread. Assegna la factory di ogni pack ricevuto astratto prima che arrivi il
primo pack di quel tipo, perché la factory predefinita genera un'eccezione.

→ MANUAL: [Astratto: i dati li tiene il tuo codice](MANUAL.it-IT.md#abstract---your-code-holds-the-data) ·
[Scegliere + o -](MANUAL.it-IT.md#choosing--or---generated-objects-or-your-own-structures) ·
[Un buffer per direzione](MANUAL.it-IT.md#the-runtime-model-one-buffer-per-direction) ·
[Memoria sul percorso di serializzazione](MANUAL.it-IT.md#memory-on-the-serialization-path) ·
[Array](MANUAL.it-IT.md#arrays-constant-fixed-and-dynamic-length) ·
[Sorgenti, sink e fine di un flusso](MANUAL.it-IT.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[Il limite di dimensione di un condotto](MANUAL.it-IT.md#the-size-cap-of-a-conduit---sn)

</details>

<a id="r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port"></a>
### R16. Un protocollo interno di cluster e una mesh di server sulla stessa porta

*Dove: broker che replicano su altri broker · nodi di cluster che si scambiano gossip · server di chat e di gioco che usano più
nodi.*

**Problema.** I nodi di un programma devono comunicare tra loro. Il protocollo tra peer viene scritto due volte, per il nodo che avvia
la connessione e per il nodo che la accetta, e funziona su una seconda porta. Entrambe le estremità di un socket aprono conversazioni,
e gli ID di queste conversazioni entrano in collisione.

**Fatto a mano.**

- ruoli artificiali «primario/replica»,
- un secondo listener con la propria regola del firewall e il proprio certificato.

**AdHoc.** Connetti due host di uno stesso tipo, e metti client e peer dietro una sola porta:

```csharp
/// <see cref='InJAVA'/>
struct Node : Host
{
    public class Append { long offset; [D(+4096)] string record; }
    public class Ack    { long offset; }
}

[ReceiveTimeout(30)]                                       // un peer scomparso viene rilevato in 30 s, un collegamento inattivo resta in vita
interface InterNode : Connects<Node, Node>                // due processi Node diversi, non un nodo con se stesso
{
    [l____________<Node.Append>]                           // il nodo che ha avviato la connessione replica
    [____________r<Node.Ack>]                              // il nodo che ha accettato la connessione conferma
    struct Replicating { }
}

interface ClientNode : Connects<Client, Node> { /* il protocollo del client */ }
interface NodePort   : Multiplex<(ClientNode, InterNode)> { }   // byte di Client -> ClientNode, byte di Node -> InterNode
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![Tre processi A, B e C in un triangolo. Ogni processo è lo stesso modulo generato dell'host Node. I socket InterNode collegano ogni coppia di processi. In ogni socket, l'estremità che avvia la connessione ha il segno L, dialed, e l'estremità che la accetta ha il segno R, accepted. A ha avviato la connessione con B, e C con A e B. Di conseguenza, A è Left su un socket e Right su un altro. Sul socket A-B, Append va da A a B, e Ack torna indietro. Lo spazio degli ID delle istanze degli attori è diviso in una metà per A e una metà per B. Questo avviene una volta, quando il socket si connette, e non aggiunge nulla a ogni pack. Sul lato esterno di A, la sua unica porta, NodePort, legge il primo byte. Un Client TypeScript arriva con il byte di Client e va a ClientNode. Un altro Node arriva con il byte di Node e va a InterNode. In C, un RoomEvent da un client viene inviato in fan-out al gruppo locale della stanza di C. Il tuo codice lo inoltra attraverso InterNode ad A e B, che hanno i propri gruppi di stanza.](docs/img/readme-cluster-mesh.it-IT.svg)


**In fase di esecuzione.**

- **Un solo modulo per entrambe le estremità.** Il generatore crea il codice di un solo host, e questo codice invia e riceve tutti i
  pack di `InterNode`. Il nodo che ha avviato la connessione è il lato sinistro, e il nodo che l'ha accettata è il lato destro. Di
  conseguenza, stati, ruoli RPC e direzioni delle intestazioni mantengono il loro significato.
- **Nessuna collisione di ID.** Le conversazioni che entrambe le estremità di un socket aprono non entrano mai in collisione, e questo
  non aggiunge nulla a ogni pack.
- **Una sola porta.** Un socket sulla porta inizia con un byte, il mux id dell'host che avvia la connessione. Il byte di `Client`
  seleziona `ClientNode`, e il byte di `Node` seleziona `InterNode`. Paghi questo costo una volta per ogni socket, mai per ogni pack.
- **Vitalità e lavoro in parallelo.** Il collegamento non ha bisogno di heartbeat dal tuo codice: su un collegamento inattivo, il
  `Pulse_` generato fa in modo che il peer riceva ancora qualcosa. Di conseguenza, il `[ReceiveTimeout]` sulla connessione scade solo
  quando il peer è scomparso. Un attore sciame (`MaxActiveInstances => N`) porta fino a N trasferimenti contemporanei su ogni
  collegamento tra peer, ognuno con la propria `[Deadline]`.

**Perché funziona.** Scrivi il protocollo tra peer una volta, e il generatore lo crea una volta. I ruoli derivano dal lato che ha
avviato la connessione. Client e peer condividono un solo listener e un solo certificato, e ognuno ha la propria connessione
tipizzata. Un nodo di chat invia in fan-out un evento di stanza ai propri membri locali
([R18](#r18-chat-and-collaboration-rooms-presence-turn-taking)), poi inoltra l'evento agli altri nodi attraverso `InterNode`.

**Limiti.** Non creare un secondo tipo di host che agisce solo come chiamante: due moduli generati per un programma usano gli stessi
nomi di classe. I gruppi sono in un solo processo, quindi il tuo codice deve inoltrare tra i nodi. Se i nodi possono raggiungersi solo
attraverso un relay, usa una connessione virtuale della stessa forma: `VirtuallyConnects<Node, Node, Relay>`.

→ MANUAL: [Connettere due host di uno stesso tipo](MANUAL.it-IT.md#connecting-two-hosts-of-one-type) ·
[Il primo byte di un socket multiplexato](MANUAL.it-IT.md#the-first-byte-of-a-multiplexed-socket) ·
[Timeout della connessione](MANUAL.it-IT.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[Modalità di concorrenza](MANUAL.it-IT.md#concurrency-modes) · [Attori raggruppati](MANUAL.it-IT.md#actors-of-many-connections-grouped)

</details>

<a id="r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing"></a>
### R17. Un livello intermedio instradato dai metadati e cieco al payload: audit e tracciamento

*Dove: tracce di audit e archivi di prove · tracciamento · instradamento e archiviazione per ogni tenant · qualsiasi livello che
archivia un messaggio in base ai suoi metadati e deve conservarlo esattamente come è stato inviato.*

**Problema.** Ogni messaggio deve andare nel log di audit con il suo ID di traccia e il suo tenant. Il servizio di audit analizza ogni
messaggio per trovare il tenant e lo serializza di nuovo per l'archiviazione. Di conseguenza, i byte memorizzati non sono uguali ai
byte che sono stati inviati.

**Fatto a mano.**

- una busta di testo che l'auditor analizza per ogni messaggio,
- un contesto di traccia copiato in ogni tipo di messaggio,
- un auditor che compili di nuovo dopo ogni modifica dello schema.

**AdHoc.** Tre funzionalità lavorano insieme:

- un'intestazione del pack per i metadati,
- un trim che consente all'auditor di conservare il payload come byte grezzi,
- un `DateTimeDef` compatto.

Ogni parte è un pattern del MANUAL, e questa ricetta li unisce.

```csharp
class Seconds50Years : DateTimeDef                         // qualsiasi secondo del 2000-2050 in 4 byte
{
    public DateTime min       => new(2000, 1, 1);
    public DateTime max       => new(2050, 1, 1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
interface FromService : IfSendingFrom<Service, ServiceToAuditor> { }
interface FromAuditor : IfSendingFrom<Auditor, AuditorToInvestigator> { }

public class AuditRecord { Seconds50Years at; [ToStream<FromService>]   public Payment payment; }   // l'auditor conserva i byte
public class Evidence    {                    [FromStream<FromAuditor>] public Payment payment; }   // riprodotto, di nuovo tipizzato

interface ServiceToAuditor : Connects<Service, Auditor>
{
    class AuditMeta : HeaderFor<AuditRecord>                // metadati, letti prima del payload
    {
        public ulong        trace_id;
        public uint         tenant;
        [MinMax(0, 7)] byte severity;                       // 3 bit
    }

    [l____________<AuditRecord>]
    struct Start { }
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![Un AuditRecord sul filo, mostrato come una striscia. Prima c'è l'ID del pack. Poi viene l'intestazione AuditMeta, compattata a livello di bit come trace_id 64 bit, tenant 32 bit e severity 3 bit: 99 bit in 13 byte. Poi vengono il timestamp di 4 byte e un byte di bit null. Per ultimo c'è payment, come byte opachi retinati in blocchi con un prefisso di lunghezza che terminano con una lunghezza zero. Una linea tratteggiata dopo l'intestazione mostra dove viene eseguito OnReceiving, prima che il payload venga analizzato. Sotto ci sono tre host. Il Service tiene una scheda Payment tipizzata e invia AuditRecord. L'Auditor non ha il tipo Payment né un parser. Consente al tuo codice di selezionare uno scaffale in base al tenant e vi mette i byte retinati invariati. Gli stessi byte vanno come Evidence, FromStream, all'Investigator. Il suo parser generato li trasforma di nuovo in una scheda Payment tipizzata. Una parentesi unisce le due schede: gli stessi byte, lo stesso Payment, una prova identica byte per byte.](docs/img/readme-audit-headers.it-IT.svg)


**In fase di esecuzione.**

- **Metadati fuori dal pack.** I campi dell'intestazione sono sulla connessione, e `send` prende i loro valori prima dell'argomento
  della connessione. Di conseguenza, i pack non portano campi di traccia, e un solo oggetto pack può partire con metadati diversi.
- **Letti per primi.** Il filo porta l'ID del pack, poi i bit dell'intestazione (64 + 32 + 3 = 99 bit, arrotondati per eccesso a
  13 byte), poi il payload. L'hook `OnReceiving` dell'auditor viene eseguito prima che il payload venga analizzato, e lì il tuo codice
  legge il tenant e l'ID di traccia.
- **Conservato come byte.** Quando payment è il successivo sul filo, il tuo codice restituisce un sink: il file o la riga di quel
  tenant. Il runtime scrive i byte nel sink mentre arrivano, e il framing a blocchi segna la fine senza analisi.
- **Riprodotto come byte.** Per `Evidence`, l'auditor fornisce i byte memorizzati, e l'investigatore crea da essi un `Payment`
  tipizzato. Questo `Payment` è esattamente quello che il servizio ha inviato.

**Perché funziona.** Ogni pack sottoposto ad audit porta la traccia e il tenant, e i tipi di pack non cambiano. I bit
dell'intestazione costano esattamente la loro ampiezza. Il livello di audit non conosce lo schema e conserva i byte come sono: nessuna
nuova codifica può modificare la prova. Il codice generato dell'auditor non contiene il tipo `Payment`. Quando `Payment` riceve nuovi
campi, non modifichi l'auditor e non lo compili di nuovo. I byte già memorizzati mantengono il loro vecchio layout.

**Limiti.**

- Un campo dell'intestazione è un solo valore primitivo di dimensione fissa. Non può essere nullable, ma può avere `[MinMax]`. Il nome
  di un campo dell'intestazione deve essere univoco in tutte le intestazioni.
- Gli oggetti intestazione ricevuti sono viste sul buffer di ricezione. Copia i valori che ti servono.
- L'auditor deve ricevere `AuditRecord.payment` grezzo su ogni tratta che lo porta (una forma sul filo per ogni host e direzione).
- I byte memorizzati si decodificano solo con il layout usato per scriverli. Non modificare `Payment` finché il suo archivio deve
  restare leggibile.

→ MANUAL: [Intestazioni dei pack](MANUAL.it-IT.md#pack-headers-headerfor) ·
[Cosa produce il generatore per le intestazioni](MANUAL.it-IT.md#what-the-generator-produces-for-headers) ·
[Le intestazioni sul filo](MANUAL.it-IT.md#headers-on-the-wire) · [Regole per i campi delle intestazioni](MANUAL.it-IT.md#rules-for-header-fields-and-names) ·
[I tre trim](MANUAL.it-IT.md#the-three-trims-and-who-holds-what) · [Conservare e riprodurre](MANUAL.it-IT.md#store-and-replay-with-trims) ·
[Una forma sul filo per host e direzione](MANUAL.it-IT.md#one-wire-form-per-host-and-direction) ·
[DateTimeDef](MANUAL.it-IT.md#datetimedef-a-moment-within-a-declared-range) · [Insidie dei trim](MANUAL.it-IT.md#trim-pitfalls)

</details>

<a id="r18-chat-and-collaboration-rooms-presence-turn-taking"></a>
### R18. Chat e collaborazione: stanze, presenza, alternanza dei turni

*Dove: chat room e help desk · editor collaborativi con un passaggio di revisione · lobby multigiocatore · qualsiasi app in cui le
persone entrano in spazi condivisi e si alternano a turno.*

**Problema.** L'app ha bisogno di stanze, presenza, indicatori di digitazione e modifiche da entrambi i lati. Ha bisogno anche di un
passaggio di revisione in cui nessuno può modificare. Dopo una disconnessione, gli utenti restano online come fantasmi, e a una
riconnessione i messaggi vanno persi o duplicati.

**Fatto a mano.**

- insiemi di appartenenza con pulizia a ogni disconnessione,
- thread di pulizia della presenza,
- conferme e deduplicazione,
- controlli «è in revisione?» in ogni gestore.

**AdHoc.** Le stanze sono un attore raggruppato con un lease, l'alternanza dei turni è una macchina a stati, e i messaggi vanno su una
tratta garantita:

```csharp
[Resumable(10 * 60)]                                       // un membro caduto viene sospeso per 10 minuti, non rimosso
interface Talk : Connects<Member, Hub>
{
    // il login (stati della connessione stessa, il cui gestore chiama identify o reclaim) è omesso
    [Idle(60)]                                             // presenza: un membro silenzioso per 60 s viene rilasciato
    [Grouped]                                              // l'hub raccoglie in stanze i membri di tutte le connessioni
    interface Room : Actor
    {
        int Actor.MaxActiveInstances => 8;                 // fino a 8 stanze aperte per membro

        [L____________<Inside, Member.Join>]
        struct Start { }

        [l____________<(Member.Say, Member.Typing, Member.Here)>]   // i pack del membro rinnovano il lease
        [____________r<(Hub.Said, Hub.Presence)>]                   // gli invii dell'hub no
        [L____________<End, Member.Leave>]
        struct Inside { }
    }

    interface Edit : Actor                                 // alternanza dei turni
    {
        int Actor.MaxActiveInstances => 5;

        [_____lr_____<(TextInsert, TextDelete, CursorMove)>]   // entrambi i lati modificano
        [L____________<Reviewing, Member.FinalizeDoc>]         // solo il membro finalizza
        struct Editing { }

        [____________R<Editing, (Hub.Approved, Hub.NeedsChanges)>]   // solo l'hub decide
        struct Reviewing { }
    }

    interface FromMember : Resumable<Member, Member.Say> { }       // i messaggi arrivano una volta, in ordine. Typing non va nel journal
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![A sinistra, l'Hub. Connection.Groups elenca le stanze #general e #design. Ogni stanza è una catena di istanze dei membri, collegate da prev e next, con il lock proprio del gruppo in testa. Un Said in testa a #general viene inviato in fan-out come una copia in coda per ogni membro. Un invio mette solo il pack in una coda, quindi un membro lento non determina la velocità degli altri. Le istanze del membro M3 lasciano le due stanze e vanno a una nota. La nota dice che un'istanza lascia la propria stanza da sola quando termina. Termina con Leave nella sua macchina a stati, o con Idle(60) dopo 60 s senza Say, Typing o Here. Termina anche quando termina la sua sessione, dopo l'attesa in stato sospeso che segue la perdita di un socket. La nota dice anche: Release, nessun fantasma, nessun thread di pulizia. A destra: la macchina a stati Edit. Il membro guida Editing. Editing resta in Editing con TextInsert, TextDelete e CursorMove da entrambi i lati e passa a Reviewing con FinalizeDoc. L'hub guida Reviewing, che torna indietro con Approved o NeedsChanges. Un TextInsert barrato in Reviewing viene rifiutato prima che parta, con DISCARDED_BYSTATE. Striscia in basso: Say è una tratta garantita, consegnata una volta e in ordine anche dopo la perdita di un socket. Typing non va nel journal. Con Resumable(10 * 60), se il socket di un membro identificato cade, il membro viene sospeso e mantiene le proprie stanze.](docs/img/readme-chat-rooms.it-IT.svg)


**In fase di esecuzione.**

- **Stanze tra le connessioni.** Il gestore di `Join` mette l'istanza nel gruppo della sua stanza (O(1), nessuna allocazione).
  `Connection.Groups` elenca le stanze. Un'iterazione su una stanza mette un `Said` nella coda di ogni membro. Un invio mette solo il
  pack in una coda, quindi un membro lento non determina la velocità degli altri.
- **La presenza è un lease.** L'hub tiene il lease `[Idle(60)]`, perché il membro guida `Inside`. Solo i pack del membro rinnovano il
  lease, quindi gli invii dell'hub non tengono mai in vita un membro che è scomparso.
- **Nessun fantasma.** Un'istanza lascia il proprio gruppo da sola quando termina: dopo `Leave`, dopo `[Idle]`, o quando la sua
  connessione si chiude. Se il socket di un membro identificato cade, il membro viene sospeso e mantiene le proprie stanze. Se il
  membro non torna entro 10 minuti, la sua sessione termina, e le sue istanze lasciano tutte le stanze.
- **I turni sono imposti.** In `Reviewing`, il codice generato rifiuta un `TextInsert` prima che parta (`DISCARDED_BYSTATE`). Dopo che
  il login identifica il membro, ogni `Say` arriva una volta e in ordine, anche dopo la perdita di socket. Gli indicatori di digitazione
  non vanno nel journal.

**Perché funziona.** Appartenenza e presenza sono fatti del ciclo di vita che il runtime conosce già. Di conseguenza, non ti servono
una tabella di appartenenza accanto agli attori, un thread di pulizia o una pulizia a ogni disconnessione. Le regole di revisione sono
nella descrizione, ed entrambi i lati le impongono. Selezioni l'affidabilità per ogni pack.

**Limiti.** I gruppi sono in un solo processo, quindi una chat che usa più nodi deve inoltrare tra di essi
([R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port)). Una transizione appartiene sempre a un solo lato:
`_____lr_____` dà a entrambi i lati solo pack stazionari. `SwapHosts` copia solo gli stati propri di una connessione, non i suoi
attori con nome. Se un bot fa la parte del membro, il bot dichiara `Room` e `Edit` nella propria connessione.

→ MANUAL: [Esempi svolti di macchine a stati](MANUAL.it-IT.md#worked-state-machine-examples) ·
[Attori raggruppati](MANUAL.it-IT.md#actors-of-many-connections-grouped) ·
[Deadline e Idle](MANUAL.it-IT.md#per-instance-timers-deadline-and-idle) ·
[Come termina un'istanza di attore](MANUAL.it-IT.md#how-an-actor-instance-ends) ·
[Mantenere una sessione dopo la perdita della connessione](MANUAL.it-IT.md#keeping-a-session-across-a-lost-connection) ·
[Dichiarare una tratta garantita](MANUAL.it-IT.md#declaring-a-guaranteed-leg) ·
[Comporre connessioni e SwapHosts](MANUAL.it-IT.md#composing-connections-and-swaphosts)

</details>

<a id="r19-live-video-and-audio-that-stop-for-an-urgent-command"></a>
### R19. Video e audio dal vivo che si fermano per un comando urgente

*Dove: droni e robot che trasmettono video in streaming a un operatore · citofoni e telecamere da campo · qualsiasi feed multimediale
infinito che condivide un collegamento con comandi e allarmi.*

**Problema.** Un drone trasmette video in streaming al suo operatore attraverso un collegamento. Lo stesso collegamento deve portare gli
allarmi del drone (batteria scarica, un ostacolo) nel momento in cui si verificano e i comandi dell'operatore (atterraggio, ritorno
alla base) immediatamente. Ma un flusso infinito blocca tutti i dati dietro di sé, quindi i team aprono un secondo canale per il
controllo e mantengono sincronizzati i due canali.

**Fatto a mano.**

- un livello di framing che taglia il video in blocchi,
- un meccanismo di priorità che mette i messaggi di controllo tra i blocchi,
- il riassemblaggio sull'altro lato,
- oppure un socket di controllo separato con la propria logica di riconnessione.

**AdHoc.** Il feed è una sequenza di segmenti `Stream`. Un segmento termina quando la tua sorgente gli dice di terminare:

```csharp
/// <see cref="InCS"/>
struct Drone : Host
{
    [S(64_000_000)] public class VideoSegment : Stream { }  // un segmento del feed infinito, al massimo 64 MB

    public class Alert                                       // urgente: parte tra due segmenti
    {
        byte code;
        [MinMax(0, 100)] byte battery;
    }
}

/// <see cref="InTS"/>
struct Operator : Host
{
    public class Command { [MinMax(-100, 100)] sbyte pitch; [MinMax(-100, 100)] sbyte roll; }
    public class Land { }                                    // comando urgente
}

interface Link : Connects<Operator, Drone>
{
    [l____________<(Operator.Command, Operator.Land)>]
    [____________r<(Drone.VideoSegment, Drone.Alert)>]
    struct Flying { }
}
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![La sequenza temporale di una connessione, con il tempo da sinistra a destra, tra un Drone (C#) a sinistra e un Operator (TypeScript) a destra. Corsia superiore, dal Drone all'Operator, un pack alla volta: pack VideoSegment, mostrati come serie di celle di blocchi. Un terminatore zero chiude ogni serie. Durante il secondo segmento, send(Alert) mette l'Alert in coda. Il Read successivo restituisce 0, quindi il segmento termina in anticipo con un terminatore arancione. Circa un buffer del socket dopo, parte l'Alert arancione. Poi un nuovo VideoSegment continua il feed. Corsia inferiore, dall'Operator al Drone, sul proprio ciclo: pack Command e un Land arancione urgente passano mentre un segmento va ancora nell'altra direzione. Note: un segmento è un pack Stream con nome con [S(64_000_000)]. È suddiviso in blocchi, la sua lunghezza non è nota all'inizio, e può terminare a qualsiasi byte. Il feed non ha fine: un segmento segue l'altro. I tagli sono dove il decoder può continuare (un frame o un gruppo di frame). La memoria resta a due buffer del socket per ogni connessione, per un volo di qualsiasi durata.](docs/img/readme-media-pause.it-IT.svg)


**In fase di esecuzione.**

- **Un feed infinito in segmenti di dimensione limitata.** `VideoSegment` è un pack `Stream` con nome. È suddiviso in blocchi, la sua
  lunghezza non è nota all'inizio, e un segmento è al massimo di 64 MB. Un segmento segue l'altro per tutto il volo. Ogni segmento
  passa attraverso lo stesso buffer del socket, e nessun segmento viene mai tenuto intero in memoria.
- **Arresto a qualsiasi byte.** Uno `Stream` termina quando la sua sorgente gli dice di terminare. Il `Read` successivo restituisce 0,
  il runtime scrive il terminatore di due byte, e il ricevitore conserva tutti i byte del segmento. Il trasmettitore scrive un pack
  alla volta, quindi il pack in coda dietro il segmento (l'`Alert`) parte subito dopo. Parte entro circa un buffer del socket di byte,
  e poi il `VideoSegment` successivo continua il feed.
- **I comandi non attendono mai il video.** La direzione di ricezione e la direzione di trasmissione vengono eseguite su cicli
  separati. `Land` va dall'operatore al drone, nell'altra direzione, quindi non attende mai in una coda dietro un segmento.
- **Il ricevitore riceve elementi completi.** Ogni segmento scorre nel tuo sink (un decoder, un registratore) e si chiude con una
  normale fine del flusso. Ogni `Alert` arriva come pack tipizzato tra due segmenti, nell'ordine in cui il drone l'ha inviato.

**Perché funziona.** Video, allarmi e comandi condividono una connessione, una sessione e una macchina a stati. Non ti servono un
secondo socket, un livello di priorità o codice di riassemblaggio. Per un volo di qualsiasi durata, la connessione tiene due buffer
del socket.

**Limiti.**

- Un segmento non si mette in pausa per poi continuare come lo stesso pack: termina, e il feed continua nel segmento successivo. Per
  questo motivo, taglia i segmenti dove il tuo decoder può ripartire: a un frame o a un gruppo di frame.
- Una sorgente non deve attendere l'encoder, perché un `Read` che attende ferma l'intera direzione di invio. Quando nessun dato è
  pronto, termina il segmento.
- Usa la consegna garantita per gli allarmi e i comandi, non per il video. Il mittente copia ogni pack a consegna garantita nel suo
  journal.

→ MANUAL: [Mettere in pausa un flusso infinito per i pack urgenti](MANUAL.it-IT.md#pausing-an-endless-stream-for-urgent-packs) ·
[Framing degli Stream](MANUAL.it-IT.md#stream-framing---chunked-and-interruptible) ·
[Un condotto in fase di esecuzione](MANUAL.it-IT.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[Pack condotto con nome](MANUAL.it-IT.md#named-conduit-packs) ·
[Thread: il ciclo di ricezione e il ciclo di trasmissione](MANUAL.it-IT.md#threads-the-receive-loop-and-the-transmit-loop)

</details>

<a id="r20-one-pack-many-recipients-no-copies"></a>
### R20. Un pack, molti destinatari, nessuna copia

*Dove: un evento per ogni sottoscrittore · un'impostazione per ogni dispositivo di un modello · un tick di gioco per ogni giocatore ·
qualsiasi messaggio che il tuo host crea una volta e invia a molti peer.*

**Problema.** Lo stesso messaggio va a centinaia di peer. Puoi serializzarlo una volta in un array di byte e copiare quell'array in
ogni socket, ma questo costa memoria per ogni destinatario. Puoi serializzarlo a mano per ogni destinatario, ma questo duplica lavoro
e codice.

**Fatto a mano.**

- un buffer codificato in anticipo e con un conteggio dei riferimenti,
- oppure una copia per ogni peer.

**AdHoc.** Crea un solo oggetto pack e invialo su ogni connessione:

```java
Tick tick = new Tick();                                    // un solo oggetto, riempito una volta
for( Watch w = WATCHERS.head; w != null; w = w.next )      // un attore [Grouped] raccoglie i sottoscrittori di tutte le connessioni
    Watch.State.Live.ONE.transmitter.send( tick, w.connection, w );
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![Il tuo codice riempie un solo oggetto Tick una volta e lo invia su ogni connessione dei sottoscrittori. Ognuna delle quattro connessioni tiene solo un riferimento a quell'unico oggetto, in uno slot della sua coda di invio. Linee gialle tratteggiate tornano all'oggetto. Il trasmettitore di ogni connessione scrive l'oggetto nel proprio buffer di invio con il proprio cursore. Ogni cursore è in un punto diverso. I byte proseguono verso Viewer 1 fino a Viewer 4. L'oggetto non viene mai copiato. Note: send mette un riferimento in una coda e non serializza ancora nulla. Non modificare l'oggetto finché ogni connessione non arriva a OnSerialized. Un Value Pack è un numero, quindi ogni slot della coda riceve la propria copia.](docs/img/readme-fanout-one-object.it-IT.svg)


**In fase di esecuzione.**

- **In coda per riferimento.** `send` mette un riferimento al pack nella coda di ogni connessione e ritorna. In quel momento, nulla
  viene serializzato o copiato.
- **Letto N volte, mai copiato.** Quando un socket ha spazio, il suo trasmettitore scrive il pack direttamente dall'oggetto nel proprio
  buffer di invio, con il proprio cursore. Un solo oggetto serve qualsiasi numero di connessioni.
- **I peer lenti non rallentano gli altri.** Ogni connessione svuota la propria coda alla propria velocità. Un'iterazione sui
  sottoscrittori mette solo i pack nelle code.

**Perché funziona.** La memoria per ogni destinatario è uno slot della coda, non una copia del messaggio. Il codice è un ciclo di
`send`.

**Limiti.**

- L'oggetto è condiviso finché l'ultima connessione non lo scrive. Non modificare l'oggetto e non usarlo di nuovo prima che ogni
  connessione raggiunga l'evento `OnSerialized` del pack. Crea un nuovo oggetto per ogni evento.
- Un pack con getter che leggono un cursore di database può essere letto solo una volta e non può essere condiviso. Lo stesso vale per
  un pack con un campo `Stream`.
- Un Value Pack è un numero: ogni coda riceve la propria copia, e questo non costa nulla.

→ MANUAL: [Fan-out di un pack tipizzato](MANUAL.it-IT.md#fan-out-of-a-typed-pack-one-object-many-queues) ·
[Invio: il trasporto preleva i byte](MANUAL.it-IT.md#sending-the-transport-pulls-the-bytes) ·
[Attori di molte connessioni: Grouped](MANUAL.it-IT.md#actors-of-many-connections-grouped)

</details>

<a id="r21-receive-store-and-broadcast-in-one-pass"></a>
### R21. Ricevere, memorizzare e inviare in broadcast in una sola passata

*Dove: un backend di monitoraggio che registra eventi e li mostra dal vivo · un hub di dati di mercato · un server di chat che
memorizza e consegna messaggi · qualsiasi host di relay che conserva ciò che riceve e lo inoltra.*

**Problema.** Un host riceve eventi da sorgenti, scrive ogni evento nel suo database e lo invia ai sottoscrittori attivi.
Un'implementazione semplice decodifica l'evento in un oggetto e copia i valori nel comando del database. Poi codifica di nuovo l'oggetto,
una volta per ogni sottoscrittore.

**Fatto a mano.**

- un decoder,
- un livello di mapping verso il database,
- un encoder,
- una coda di fan-out con la propria gestione della memoria.

**AdHoc.** Il runtime cattura i byte di un pack in arrivo mentre decodifica il pack, e tutti i sottoscrittori ricevono questa unica
cattura. In questo esempio, un hub di dati di mercato memorizza le negoziazioni di una borsa e le inoltra ai trader (C#):

```csharp
_Allocator.DEFAULT.new_Exchange_Trade = receiver =>
{
    Feed.ONE.PrepareBroadcastIfAnySubscriber(receiver, Trade.__id_);   // cattura solo finché qualcuno è sottoscritto
    return pool.Acquire();                                             // un pack astratto: i suoi setter riempiono il comando del DB
};

// quando il pack è arrivato
try     { insert.ExecuteNonQuery(); }                     // i valori sono già nei parametri del comando
catch( Exception e ) { Console.WriteLine(e.Message); }
finally { Feed.ONE.Broadcast(conn.receiver); }            // una sola cattura, messa in coda su ogni sottoscrittore
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![Una Source invia pack su una tratta garantita nell'host Hub. Il decoder fa una sola passata sul buffer di ricezione. Chiama i tuoi setter, che mettono i valori direttamente nei parametri del comando del database. L'insert viene eseguito in OnReceived. Il decoder cattura anche i byte che legge, una volta, in un BytesCopy.InMemory preso da un pool. Questa cattura contiene il corpo del pack e ha tre riferimenti. Dopo l'insert, Broadcast(receiver) mette l'unica cattura nella coda di ogni sottoscrittore. Il trasmettitore di ogni sottoscrittore la copia con il proprio cursore verso Subscriber 1, 2 e 3. La coda di Subscriber 4 è piena, quindi Subscriber 4 perde questo evento ma resta sottoscritto, e nessuno attende. Se non c'è nessun sottoscrittore, non c'è nessuna cattura. Il pack non viene mai codificato di nuovo. Una sequenza temporale sotto mostra i passaggi: il pack arriva, decodifica e cattura, insert in OnReceived, Broadcast, ogni sottoscrittore invia. L'ultimo sottoscrittore restituisce la cattura al pool. Memorizza, poi inoltra.](docs/img/readme-store-broadcast.it-IT.svg)


**In fase di esecuzione.**

- **Una sola passata sui byte.** Il pack è [senza implementazione](#packs-without-implementation-straight-into-your-own-structures).
  Il decoder chiama setter che scrivono direttamente nei parametri del comando del database. Copia anche nella cattura ogni parte del
  buffer di ricezione che legge. Non ci sono oggetti, livelli di mapping né una seconda decodifica.
- **Mai codificato di nuovo.** `Broadcast` dà i byte catturati alla coda di ogni sottoscrittore. Ogni trasmettitore li copia nel
  proprio buffer di invio, con il proprio cursore.
- **Nessuna spesa quando nessuno ascolta.** Se non c'è nessun sottoscrittore, il runtime non fa nessuna cattura.
- **Un sottoscrittore lento perde un evento, e nessuno attende.** Un broadcast non blocca mai. Se la coda di un sottoscrittore è piena,
  il sottoscrittore non riceve quell'evento, ma resta sottoscritto. La sorgente e gli altri sottoscrittori continuano. Rendi la tratta
  *verso* l'host una tratta garantita, in modo che l'archivio non perda mai nulla.

**Perché funziona.** L'host decodifica una volta nell'archivio e non codifica mai di nuovo. Il costo per ogni sottoscrittore è una
copia di byte in un buffer del socket.

**Limiti.**

- I sottoscrittori ricevono un pack solo dopo che è arrivato completamente e l'host lo ha memorizzato: memorizza, poi inoltra.
- La cattura tiene l'intero corpo del pack in un array preso da un pool, finché il sottoscrittore più lento non lo invia.
- La connessione dei sottoscrittori deve portare lo stesso pack (sono consentite intestazioni proprie).
- Chiama `Broadcast` in `finally`: svuota anche lo slot di cattura.
- I pack con campi `Stream` o catene di trasformazione non vengono catturati. Per inviare in fan-out un Value Pack, usa un ciclo di
  invii.

→ MANUAL: [Broadcast di un pack ricevuto](MANUAL.it-IT.md#broadcast-of-a-received-pack-the-bytes-captured-once) ·
[Un pack verso molte connessioni](MANUAL.it-IT.md#one-pack-to-many-connections) ·
[Suffissi di implementazione](MANUAL.it-IT.md#implementation-modifiers-who-holds-the-data) ·
[Dichiarare una tratta garantita](MANUAL.it-IT.md#declaring-a-guaranteed-leg)

</details>

<a id="r22-serial-links-that-recover-after-a-damaged-byte"></a>
### R22. Collegamenti seriali con recupero dopo un byte danneggiato

*Dove: collegamenti UART e RS-485 verso controller e sensori · modem radio · qualsiasi flusso di byte senza un framing proprio.*

**Problema.** Una linea seriale consegna byte, non messaggi. Un'interferenza sulla linea modifica un byte, oppure un overrun del buffer
ne scarta uno. Poi un protocollo senza segni di inizio perde la propria posizione: tutti i dati dopo il guasto sono spazzatura finché
qualcuno non reimposta il collegamento.

**Fatto a mano.**

- un byte di inizio e il byte stuffing,
- un CRC e una macchina a stati per la risincronizzazione,
- un decoder che non deve agire su un messaggio prima che arrivi il suo CRC.

**AdHoc.** Due classi del runtime si collocano tra la connessione generata e la porta:

```csharp
var rx = new AdHoc.Connection.Receiver.Framing(connection.receiver);        // davanti al ricevitore generato
var tx = new AdHoc.Connection.Transmitter.Framing(connection.transmitter);  // dietro il trasmettitore generato

int n = port.Read(inBuffer, 0, inBuffer.Length);  if (0 < n) rx.Write(inBuffer, 0, n);
int m = tx.Read(outBuffer, 0, outBuffer.Length);  if (0 < m) port.Write(outBuffer, 0, m);
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

![Una linea seriale con recupero dopo un byte danneggiato. In alto: un frame per ogni pack. Ha il segno FF, poi blocchi COBS. Ogni blocco inizia con un codice c. I blocchi portano l'ID del pack, i campi come su qualsiasi connessione e un CRC-32C di 4 byte. Dopo il segno non c'è alcun byte 0xFF. Un frame supera il suo pack al massimo di 6 byte, più al massimo 3 byte per ogni 254 byte. Al centro: sulla linea ci sono i frame Status, Command, Status e Alarm, e ognuno inizia con FF. Un fulmine danneggia un byte di Command: CRC_ERROR, scartato. Il ricevitore salta al FF successivo, quindi lo Status successivo arriva intatto: CRC ok, smistato. In basso: il percorso di ricezione passa per i byte UART, Receiver.Framing, il ricevitore generato, una verifica del CRC e OnReceived. La codifica COBS viene rimossa sul posto, e i campi vengono decodificati uno per uno mentre arrivano i byte. I gestori vengono eseguiti solo quando il CRC corrisponde. Il percorso di invio passa per send(pack), il trasmettitore generato, Transmitter.Framing e i byte UART. Il segno del frame, i codici COBS e il CRC vengono scritti sul posto nello stesso buffer. Tutti i runtime tranne TypeScript hanno questo framing. La descrizione, gli attori e i pack sono gli stessi che su TCP.](docs/img/readme-serial-framing.it-IT.svg)


**In fase di esecuzione.**

- **Un frame per ogni pack.** Un frame ha il segno `0xFF`, i byte del pack e un CRC-32C di 4 byte. La codifica COBS rimuove ogni
  `0xFF` dai byte del frame. Un frame supera il suo pack al massimo di 6 byte, più al massimo 3 byte per ogni 254 byte.
- **Decodificato mentre arriva, smistato solo se intatto.** Il runtime decodifica il pack campo per campo mentre arrivano i suoi byte,
  ma i suoi gestori `OnReceived` vengono eseguiti solo dopo che il CRC corrisponde. Di conseguenza, un pack danneggiato non arriva mai
  al tuo codice.
- **Recupero al segno successivo.** Un frame danneggiato perde solo il suo pack. Il ricevitore scarta il frame, salta al `0xFF`
  successivo e riceve il pack successivo come di consueto. Gli errori (`CRC_ERROR`, `BYTES_DISTORTION`) vanno a un gestore che puoi
  sostituire.
- **Nient'altro cambia.** La descrizione, gli attori, gli stati e i pack sono gli stessi che l'host usa su TCP. Cambiano solo i byte
  sulla linea. Il framing opera sul posto, negli stessi buffer.

**Perché funziona.** Un collegamento seriale riceve lo stesso protocollo, lo stesso codice generato e la stessa macchina a stati di un
collegamento TCP. Framing, CRC e risincronizzazione sono poche righe di cablaggio, non un progetto.

**Limiti.** Non in TypeScript: gli host TypeScript vengono eseguiti dove TCP o WebSocket trasportano i byte. Il CRC rileva il danno, ma
non lo ripara. Un pack scartato va perso se non si trova su una tratta garantita. Ogni pack paga il proprio frame: un segno, quattro
byte di CRC e i codici COBS.

→ MANUAL: [Collegamenti seriali e recupero rapido: Framing](MANUAL.it-IT.md#serial-links-and-fast-recovery-framing) ·
[La connessione in fase di esecuzione](MANUAL.it-IT.md#the-connection-at-runtime) ·
[Dichiarare una tratta garantita](MANUAL.it-IT.md#declaring-a-guaranteed-leg)

</details>

<a id="r23-roles-and-rights-who-may-use-what-on-one-host"></a>
### R23. Ruoli e diritti: chi può usare cosa su un host

*Dove: console del personale · strumenti di amministrazione · livelli gratuiti e a pagamento di un'unica app client · qualsiasi punto in
cui i diritti cambiano mentre la connessione è aperta.*

**Problema.** Un visualizzatore, un editor e un amministratore usano un'unica console. Gli stati di una connessione decidono *quando* un
pack può partire, ma non *chi* può inviarlo.

**Fatto a mano.**

- una tabella dei permessi e una ricerca in ogni gestore,
- una verifica sul lato di invio che smette di corrispondere alla verifica sul lato di ricezione,
- una libreria che estende la tua e ha bisogno di un ruolo in più.

**AdHoc.** I ruoli sono un'enumerazione nella descrizione, e scrivi i diritti dove si trovano i pack. Il generatore fa il resto:

```csharp
[Role] enum Staff
{
    [Can<@Catalog>]                 Viewer,
    [Can<(SetPrice, Catalog.Item)>] Editor  = Viewer,           // superiore a Viewer
    [Can<Finance>]                  Auditor = Viewer - Editor,  // mai insieme a Editor
                                    Admin   = Editor + Auditor,
                                    Writers = Editor | Admin,   // un insieme con nome
}

[Role(Staff.Admin)] (L____________, Done) wipe(Wipe req);       // un metodo RPC che solo Admin può chiamare
```

```csharp
connection.roles_Staff = Desk.Staff.Editor;   // dopo il login. Fino ad allora, tutto ciò che ricade sotto una regola viene rifiutato
```

<details>
<summary>Come viene eseguito, perché funziona, limiti</summary>

**In fase di esecuzione.**

- **Diritti da entrambi i lati.** `[Can<…>]` su un ruolo accetta qualsiasi espressione di Pack Set: un pack, un ambito, un filtro per
  tag, oppure `X<…>` per togliere un diritto. `[Role(…)]` si applica a un pack, a un Pack Set, a un attore o a un metodo RPC. Un ruolo
  ha tutti i diritti dei ruoli a esso inferiori.
- **Verifica anticipata, a costo quasi nullo.** Un pack ricevuto viene verificato subito dopo la lettura del suo ID, prima di essere
  analizzato o allocato. Un pack da inviare viene verificato prima di entrare nella coda. In un attore, la verifica avviene prima che
  l'attore gestisca qualsiasi cosa. Ogni verifica è un AND con una costante. Un pack che nessuna regola nomina non riceve alcuna
  verifica.
- **Ogni rifiuto viene segnalato.** Va al gestore dei fallimenti del trasporto (in C, con il pack, il suo ID e i ruoli). Se i ruoli non
  consentono un pack ricevuto, la connessione viene reimpostata immediatamente. Se i ruoli non consentono un invio, l'invio non avviene
  e `send` restituisce false. La forma sul filo non cambia: i diritti non vengono mai inviati.
- **AdHocAgent scrive la matrice per te.** Nelle tabelle dei numeri, sotto i pack, AdHocAgent scrive chi può usare cosa: `●`
  concesso, `↑` per gerarchia, `✎` modificato da un modificatore, `A ⨯ B` mai insieme.
- **Comportamenti predefiniti, non regole fisse.** Ogni verifica è un blocco generato in un punto di inserimento dell'host. Puoi
  aggiungere una condizione o cambiare la reazione, e lo smart merge conserva la tua modifica.
- **Le librerie restano librerie.** Una descrizione che estende un'altra descrizione può aggiungere ruoli, concedere e togliere diritti
  e sostituire la regola di un pack. Per farlo, usa `[Modify<Staff>] enum` e `[Role(…)] class M : Modify<Pack>`. Vince il livello più
  alto. Se due descrizioni sorelle modificano lo stesso diritto, l'esecuzione si ferma.

**Perché funziona.** Dichiari i diritti una sola volta, accanto ai pack. Entrambe le estremità li verificano allo stesso modo in tutti i
linguaggi, al costo di un AND.

**Limiti.** Una famiglia ha al massimo 64 ruoli. I ruoli non sono autenticazione: il tuo login deve comunque stabilire chi è il peer.
Il codice di un pack rifiutato resta comunque nell'host. Se un client non deve avere affatto questo codice, rendi il client un host
diverso ([R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages)). La verifica vede l'ID del pack, non i suoi campi,
quindi metti una regola sul contenuto nel gestore.

→ MANUAL: [Ruoli e diritti](MANUAL.it-IT.md#roles-and-rights) · [Pack Set](MANUAL.it-IT.md#pack-sets) ·
[Punti di inserimento](MANUAL.it-IT.md#injection-points) · [Riutilizzo delle descrizioni](MANUAL.it-IT.md#reusing-descriptions)

</details>

<a id="r24-one-server-reached-through-cloudflare-and-directly"></a>
### R24. Un solo server, raggiunto tramite Cloudflare e direttamente

**Problema.** Vuoi che i browser passino da una CDN, per il suo TLS, i suoi indirizzi e la sua protezione. Vuoi che i tuoi host e i
tuoi telefoni entrino direttamente, perché una CDN aggiunge un hop e la linea verso di essa può essere scadente. Di solito servono due
porte, due configurazioni e un proxy TLS davanti.

**Fatto a mano.**

- nginx, che termina il TLS per il percorso diretto, mentre l'applicazione dietro di esso resta in ascolto senza TLS,
- un secondo listener per i dati che arrivano dalla CDN.

I dati sono in chiaro in ogni punto del percorso in cui il TLS termina.

**AdHoc.** Una sola porta serve entrambi i percorsi. Per ogni connessione, l'indirizzo da cui proviene decide se si usa il TLS, e Noise
viene eseguito all'interno su entrambi i percorsi:

```java
final Chain tls = new Chain( ).tlsServer( certificateChainPem, keyPem );
server.chooseChain = address -> cloudflare( address ) ? null : tls; // Cloudflare ha terminato il TLS da sé. Tutti gli altri ricevono il nostro
                                                                    // Il [Noise] della connessione viene eseguito all'interno su entrambe le vie
```

```java
client.connect( URI.create( "wss://cf.example.com/" ), 5000, onConnected );          // tramite Cloudflare
client.connect( URI.create( "wss://direct.example.com:8443/" ), 5000, onConnected ); // direttamente
```

<details>
<summary>Come viene eseguito e i suoi limiti</summary>

**In fase di esecuzione.** Il server seleziona la catena prima di leggere un byte. Una connessione senza TLS non paga nulla per il TLS,
e un host che non usa TLS non carica la libreria crittografica. Cloudflare trasporta byte crittografati e non detiene alcuna chiave. Una
sessione `[Resumable]` continua sul percorso del socket successivo, tramite Cloudflare o direttamente. Questo vale in tutti i
linguaggi.

**Limiti.**

- Il server fa la scelta una sola volta, quando la connessione si apre, perché il TLS 1.3 non si può disattivare a metà di una
  connessione.
- Un indirizzo nell'elenco di Cloudflare mostra solo che la connessione è passata da Cloudflare, e questi indirizzi servono tutti i
  clienti di Cloudflare. Per questo motivo, lì ti protegge Noise, non l'elenco.
- Il server vede l'indirizzo di Cloudflare, non l'indirizzo del visitatore.
- Devi mantenere tu l'elenco degli indirizzi.
- Solo WebSocket può passare tramite Cloudflare.

→ MANUAL: [Tramite Cloudflare e direttamente](MANUAL.it-IT.md#through-cloudflare-and-directly) · [Scegliere una configurazione](MANUAL.it-IT.md#choosing-a-configuration)

</details>

<a id="capabilities"></a>
## Funzionalità

Ogni funzionalità è costituita da poche dichiarazioni nella descrizione, oppure è una proprietà del runtime su cui viene eseguito il
codice generato. Ogni scheda spiega cosa ti offre la funzionalità e rimanda ad altre informazioni:

- le sezioni precedenti che mostrano la funzionalità,
- le [soluzioni pronte](#ready-solutions) che la usano,
- il capitolo di [MANUAL.md](MANUAL.it-IT.md) che la spiega in modo completo.

![Dove agisce ogni funzionalità. L'immagine è una scala a pioli: pipeline, progetto, host, connessione, attore-stato-ramo, pack, campo, byte sul filo, runtime. Le etichette numerate delle funzionalità si trovano accanto al piolo su cui agiscono. Pipeline: 1 Una descrizione, 18 Report di impatto, 20 AdHocAgent, 21 Distribuzione, 22 AdHoc Observer. Progetto: 16 Identità, 19 Riutilizzo, 5 Composizione e Pack Set. Host: 6 Host, 17 Evoluzione, 15 Multiplexing. Connessione: 8 Sessioni e UDP, 14 Connessioni virtuali, 12 Catene di trasformazione. Attore-stato-ramo: 7 Conversazioni. Pack: 3 Dati, 13 Trim. Campo: 4 Byte progettati, 11 Flussi. Byte sul filo: 10 Collegamenti seriali (un frame e un CRC per ogni pack, anche sulla connessione). Accanto, una nota dice che ogni dichiarazione sopra finisce qui: un ID del pack, poi campi riconosciuti dalla loro posizione. Runtime, due buffer per ogni connessione: 2 Motore di runtime, 9 Fan-out e broadcast (un pack, molte connessioni). I colori raggruppano le etichette: descrivere e generare, dati e byte, conversazione e trasferimento, runtime.](docs/img/readme-capability-map.it-IT.svg)

| # | Funzionalità | Cosa ti offre |
|:--|:--|:--|
| 1 | [Una descrizione](#one-description-the-whole-system-in-c) | l'intero sistema in C#, e il codice di ogni host in ciascuno dei suoi linguaggi |
| 2 | [Il motore di runtime](#the-runtime-engine-bytes-pulled-through-two-buffers) | due buffer fissi per ogni connessione, byte che il socket preleva, nessun lock in una direzione |
| 3 | [Dati](#data-packs-types-constants-your-own-metadata) | tipi per dati reali, ognuno con un massimo dichiarato, e costanti e metadati che non vengono mai inviati |
| 4 | [Byte progettati](#designed-bytes-encodings-that-follow-your-declarations) | intervalli, distribuzioni ed enumerazioni diventano il minor numero di bit, e un pack piccolo diventa un intero |
| 5 | [Composizione di pack e Pack Set](#composing-packs-and-pack-sets-define-once-select-by-rule) | un campo definito una sola volta, ovunque venga usato, e un unico linguaggio di selezione per ogni regola |
| 6 | [Host](#hosts-generated-objects-or-your-own-structures) | oggetti generati o le tue strutture, per ogni host, linguaggio, pack e campo |
| 7 | [Conversazioni](#conversations-connections-actors-states-rpc) | la stessa macchina a stati su entrambe le estremità, RPC in una riga, molte conversazioni su un socket |
| 8 | [Sessioni, consegna garantita, UDP](#sessions-that-outlive-sockets-guaranteed-delivery-udp) | una sessione che vive più a lungo del suo socket, pack selezionati consegnati una sola volta e in ordine, UDP con garanzie |
| 9 | [Fan-out e broadcast](#fan-out-and-broadcast-one-pack-many-connections) | un pack verso molte connessioni senza una copia per ogni peer, e un pack ricevuto inoltrato senza una seconda codifica |
| 10 | [Collegamenti seriali](#serial-links-framing-that-recovers-after-a-damaged-byte) | collegamenti UART, RS-485 e radio: un frame per ogni pack, un CRC, recupero al segno successivo |
| 11 | [Flussi](#streams-any-size-through-fixed-buffers) | payload di qualsiasi dimensione, anche senza fine, attraverso gli stessi due buffer |
| 12 | [Catene di trasformazione](#transform-chains-compression-and-encryption-as-attributes) | compressione e crittografia come attributi: su un campo, un pack, una connessione o end-to-end |
| 13 | [Trim](#trims-stores-that-keep-bytes-they-never-parse) | archivi che conservano e riproducono byte che non analizzano mai |
| 14 | [Connessioni virtuali e relay](#virtual-connections-and-relays-middle-tiers-that-cannot-read) | host che comunicano come se avessero una connessione diretta, attraverso relay che non possono leggere |
| 15 | [Multiplexing](#multiplexing-one-port-many-peers-many-generations) | molti tipi di peer e molte generazioni dietro una porta, un byte per ogni socket |
| 16 | [Identità](#identity-numbers-instead-of-field-tags) | rinomina e sposta liberamente: le entità sono riconosciute da numeri, non da nomi |
| 17 | [Evoluzione](#evolution-a-new-generation-is-a-new-host) | una nuova generazione è un nuovo host, e quella vecchia resta congelata |
| 18 | [Report di impatto](#impact-report-which-hosts-an-edit-reaches) | quali host raggiunge una modifica, prima che venga generata qualsiasi cosa |
| 19 | [Riutilizzo](#reuse-extend-import-modify) | un'altra descrizione come base della tua, senza farne un fork |
| 20 | [AdHocAgent](#adhocagent-one-command-line-tool-for-every-task) | un'unica utilità da riga di comando: verifiche locali, generazione, pipeline |
| 21 | [Distribuzione](#deployment-routes-smart-merge-backups) | i file generati entrano nei tuoi progetti tramite route, il tuo codice resta e tutto riceve un backup |
| 22 | [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | la descrizione come diagrammi dinamici su cui puoi fare clic |
| 23 | [Ruoli e diritti](#roles-and-rights-who-may-use-a-pack-an-actor-an-rpc) | chi può usare un pack, un attore, una RPC: un AND per ogni pack, su entrambe le estremità |
| 24 | [Configurazioni di rete](#network-configurations-every-way-in-chosen-per-connection) | TCP, WebSocket, UDP, TLS, quattro pattern di Noise, Multiplex: uguali in ogni linguaggio, scelti per ogni connessione |

<a id="one-description-the-whole-system-in-c"></a>
### Una descrizione: l'intero sistema in C#

Una descrizione C# contiene i dati, i programmi e i loro linguaggi, le conversazioni e le regole di trasferimento. La descrizione è
un solo file, oppure più file che si estendono a vicenda.

Ogni costrutto C# corrisponde a un'entità AdHoc:

- un `interface` al livello superiore di un namespace è il progetto,
- `struct Server : Host` è un programma,
- una `class` è un pack,
- `interface Link : Connects<Client, Server>` è una connessione,
- una `struct` vuota con attributi di ramo è uno stato.

Il tuo IDE verifica il file mentre scrivi, e AdHocAgent verifica ogni regola AdHoc prima di caricare qualsiasi cosa. Il generatore
restituisce una cartella per ogni host e linguaggio. Ogni cartella contiene:

- `gen/`, che viene sostituita a ogni generazione,
- `lib/`, la libreria di runtime,
- `LICENSE-GRANT.md`.

![Un unico modello per l'intera conversazione. La tua descrizione del protocollo in C# contiene quattro schede. Dati elenca pack, campi, tipi e limiti. Partecipanti elenca host, linguaggi e connessioni. Comportamento elenca attori, RPC, stati e rami. Regole di trasferimento elenca sessioni, flussi, tunnel e porte condivise. AdHocAgent e il generatore cloud trasformano la descrizione in codice del protocollo generato. Il codice è per un Device in Java, un Backend in C# e un Browser in TypeScript. La tua applicazione aggiunge autenticazione, logica di business e instradamento.](docs/img/tldr-overview.it-IT.svg)

→ Sopra: [Come è organizzato AdHoc](#how-adhoc-is-organized) · MANUAL: [Una descrizione è C# compilato](MANUAL.it-IT.md#a-description-is-compiled-c) ·
[Dai costrutti C# alle entità AdHoc](MANUAL.it-IT.md#from-c-constructs-to-adhoc-entities) ·
[Più progetti in una descrizione](MANUAL.it-IT.md#several-projects-in-one-description) ·
[Cosa genera AdHoc per ogni host](MANUAL.it-IT.md#what-adhoc-generates-for-each-host)

<a id="the-runtime-engine-bytes-pulled-through-two-buffers"></a>
### Il motore di runtime: byte prelevati attraverso due buffer

Ogni connessione ha un buffer di invio e un buffer di ricezione, e il tuo codice ne sceglie la dimensione. In C#, la dimensione
predefinita è 1.024 byte. La dimensione minima è 256 byte. Ogni pack passa attraverso questi buffer a porzioni:

- `send` mette solo un pack nella coda. Restituisce `false` quando il pack non è entrato nella coda: controllalo, e invia una
  valanga di pack come un solo pack ([Il runtime](#the-runtime-generated-code-on-two-buffers-per-connection)).
- Il socket preleva i byte quando può accettarli.
- Un sink che non può accettare altri byte ferma le letture dal socket. Di conseguenza, i dati non letti attendono nella rete, non in
  memoria.

Ogni direzione esegue i propri eventi uno alla volta, quindi i gestori di un lato non hanno bisogno di lock. Però un gestore che si
blocca ferma tutto il lavoro nella sua direzione.

I trasporti sono TCP, WebSocket e UDP. UDP è presente in ogni runtime tranne TypeScript. In Dart, UDP è disponibile solo su `dart:io`.

**Macchine piccole.** La libreria di runtime tiene la parte di rete separata dal nucleo di serializzazione. Un host C, C++ o Rust su un
microcontrollore prende solo il nucleo: da circa 53 a 92 KB di codice su Cortex-M4. Il tuo codice collega la connessione alla propria
UART, alla propria radio o al proprio stack di rete tramite l'interfaccia `External`. I pack, gli attori e i loro stati, i ruoli e i
diritti funzionano senza modifiche. Un host che ha bisogno solo della serializzazione scrive un pack in un array di byte e lo rilegge,
senza alcuna connessione.

![In alto: una linea temporale con corsie. Le corsie sono il tuo codice, la coda di invio, il trasmettitore, un buffer di invio da 1.024 byte e il socket. Le chiamate send(A) e send(B) ritornano subito e mettono solo i pack nella coda. Ogni volta che il socket ha spazio, il trasmettitore riempie di nuovo lo stesso buffer. Il riempimento 1 si ferma a metà di un campo di A. Il riempimento 2 completa A e inizia B. Il riempimento 3 completa B. Ogni riempimento esce come un unico blocco: il pack A non è mai stato un unico array di byte. In basso: il ciclo di ricezione e il ciclo di trasmissione di una connessione. Ogni ciclo gestisce pack e timeout uno alla volta, fino al completamento. Lo stato che entrambi i cicli toccano è l'unico punto da coordinare. Un sink pieno mette in pausa le letture dal socket.](docs/img/readme-pull-and-loops.it-IT.svg)

→ Sopra: [Il runtime](#the-runtime-generated-code-on-two-buffers-per-connection) ·
[Lettura sul posto, memoria costante](#read-in-place-constant-memory) ·
MANUAL: [Il modello di runtime](MANUAL.it-IT.md#the-runtime-model-one-buffer-per-direction) ·
[La dimensione del buffer del socket](MANUAL.it-IT.md#the-socket-buffer-size) · [Thread](MANUAL.it-IT.md#threads-the-receive-loop-and-the-transmit-loop)

<a id="data-packs-types-constants-your-own-metadata"></a>
### Dati: pack, tipi, costanti, i tuoi metadati

I tipi dei campi sono:

- ogni tipo numerico C# tranne `decimal`, e anche `bool` e `char`,
- valori facoltativi,
- stringhe,
- array di lunghezza costante, fissa o dinamica,
- `Map` e `Set`,
- array multidimensionali,
- `Binary`,
- pack ed enumerazioni,
- alias con nome (`TYPEDEF`),
- quattro tipi di tempo,
- `longJS` e `ulongJS`, per valori a 64 bit che un `number` TypeScript contiene in modo esatto.

![Quanto costa un campo sul filo. Sedici schede mostrano un tipo di valore, la sua dichiarazione e il suo costo. Un bool: 1 bit. Uno short MinMax(-40, 125): 1 byte. Un uint? assente: 1 bit. Un'enumerazione a tre valori: 2 bit. Una stringa: un conteggio varint e da 1 a 3 byte per ogni unità di codice UTF-16, al massimo 64 unità di codice come dichiarato. D(32) Binary[]: esattamente 32 byte senza lunghezza. Un elenco di al massimo 100 pack: una lunghezza di 1 byte e gli elementi. Un insieme (o una mappa) di al massimo 16 elementi: un conteggio e gli elementi. Un pack annidato: sul posto, senza ID. Una tra più alternative: 1 bit per ognuna non impostata. Un pack evento vuoto: solo il suo ID. DateTime: 6 byte. Un DateTimeDef per 2000-2050 al secondo: 4 byte. Una Duration di al massimo 30.000 passi da 19 ms: 2 byte. Uno Stream: a blocchi attraverso memoria costante, con il suo limite imposto su entrambi i lati. Una costante e un attributo personalizzato: 0 byte, compilati in ogni host. I badge arancioni indicano i massimi dichiarati.](docs/img/readme-type-palette.it-IT.svg)

```csharp
enum Payment { Card, Cash, Voucher }                          // viaggia come codice a 2 bit

class RetentionAttribute : Attribute { public RetentionAttribute(int days) { } }   // i tuoi metadati

struct Limits { public const byte MAX_ITEMS = 100; }          // un insieme di costanti: compilato, mai inviato

class Item { uint sku; ushort qty; }                          // un pack usato come tipo di campo

[Retention(30)]                                               // diventa la costante Retention = 30 di Purchase
class Purchase
{
    [D(Limits.MAX_ITEMS)] Item[,,] items;                     // un elenco di al massimo 100 elementi
    Payment                        payment;
    [D(+64)] string                note;                      // al massimo 64 caratteri
    [D(32)] Binary[]               signature;                 // esattamente 32 byte grezzi: nessuna lunghezza sul filo
    [D(+16)] Map<string, string>   tags;                      // al massimo 16 voci
    DateTime                       placed;                    // 6 byte
    ulong?                         voucher_id;                // facoltativo: un bit se assente

    static string[] PAYMENT_TEXT = { "card", "cash", "voucher" };   // una tabella di ricerca compilata in ogni host
}

class Shipped { }                                             // un pack vuoto che un ramo invia: un evento, viaggia solo il suo ID
```

Le virgole tra le parentesi di un array non sono formattazione. Selezionano la forma dell'array, e `[D(N)]` ha un significato diverso
per ogni forma. `+N` limita il numero di caratteri in una stringa, o di elementi in un `Set` o in una `Map`:

| Dichiarazione | Cosa contiene | Lunghezza sul filo |
|:--|:--|:--|
| `[D(32)] Binary[] hash;` | esattamente 32 elementi | mai inviata |
| `[D(16)] ushort[,] samples;` | al massimo 16 elementi, con la lunghezza impostata quando il campo viene creato | inviata una volta |
| `[D(100)] Item[,,] items;` | un elenco: ogni valore ha la propria lunghezza, al massimo 100 | inviata con ogni valore |
| `[D(+64)] string note;` · `[D(+16)] Set<int> ids;` | al massimo 64 caratteri · al massimo 16 elementi | inviata |

Ogni stringa e ogni raccolta ha un massimo, che è 255 se il suo `[D(...)]` non imposta un valore diverso. Le costanti e le tabelle
`static` vengono compilate in ogni host e non vengono mai inviate. Una tua classe di attributo diventa costanti dell'entità che
contrassegna.

→ MANUAL: [Pack](MANUAL.it-IT.md#packs) · [I tipi di campo in sintesi](MANUAL.it-IT.md#the-field-types-at-a-glance) ·
[Alternative: esattamente una tra più](MANUAL.it-IT.md#alternatives-exactly-one-of-several) · [Tipi di tempo](MANUAL.it-IT.md#time-types) ·
[Limiti delle raccolte](MANUAL.it-IT.md#collection-limits-_defaultmaxlengthof) · [Costanti ed enumerazioni](MANUAL.it-IT.md#constants-and-enums) ·
[Attributi personalizzati](MANUAL.it-IT.md#custom-attributes)

<a id="designed-bytes-encodings-that-follow-your-declarations"></a>
### Byte progettati: codifiche che seguono le tue dichiarazioni

La forma sul filo di un campo segue la sua dichiarazione, non il suo tipo C#:

- `[MinMax]` sceglie la larghezza in base all'estensione dell'intervallo:
  - un'estensione inferiore a 128 è un campo di bit, condiviso con gli altri valori piccoli del pack,
  - un'estensione fino a 255 occupa un byte,
  - un'estensione maggiore occupa esattamente i byte che le servono (anche 3, 5, 6 o 7 byte).
- `[A]`, `[V]` e `[X]` creano un varint attorno a un limite inferiore, a un limite superiore o a un centro.
- Un'enumerazione viene inviata come codice.
- Un null viene inviato come codice libero o come un bit.
- Un pack i cui campi stanno in 64 bit diventa un intero: un Value Pack.

Il tuo codice riceve le costanti `MIN`, `MAX` e `NULL`. Un intervallo dichiarato è un limite rigido: non puoi inviare un valore al di
fuori di esso.

![Un campo primitivo i cui valori vanno da 40.000.000.000 a 40.000.000.093, nei suoi tre livelli. In exT, il tipo che il tuo codice vede, il campo è un long di 8 byte. In inT, l'archiviazione, e in ioT, il filo, va da 0 a 93. Il passaggio da exT a inT avviene quando il tuo codice tocca il campo, e rende solo più piccola l'archiviazione. Il passaggio da inT a ioT avviene a ogni invio e ricezione.](docs/img/value-layers-transform.it-IT.svg)

<details>
<summary>Altre immagini</summary>

![Come un'enumerazione diventa un codice, in tre righe. L'enumerazione contigua MID, da 1001 a 1008, viene inviata come valore meno 1001, quindi 1004 corrisponde ai 3 bit 011. L'enumerazione sparsa ha LOW = -7, MID = 0 e HIGH = 300. Viene inviata come indice 0, 1 o 2, in 2 bit invece di 9. L'enumerazione di flag B4 = 16, B5 = 32, B6 = 64 viene inviata come la sua maschera spostata in basso di 4. Ad esempio, B4 o B6 corrisponde ai 3 bit 101. Le barre tratteggiate mostrano la larghezza che ogni enumerazione occupa altrimenti. Queste larghezze sono 32 bit come int, 9 bit come offset da -7 e 7 bit senza spostamento. Le funzioni di accesso generate convertono in entrambe le direzioni, quindi il tuo codice vede solo i valori dichiarati.](docs/img/readme-enum-codes.it-IT.svg)

![Il Value Pack Progress a 23 bit del protocollo di AdHoc stesso. Sei campi MinMax si trovano in slot di bit fissi di un unico valore portante a 32 bit, prima il più largo. Sul filo ci sono l'ID del pack e 3 byte. Tre corsie puntano agli stessi byte: una struct C# su un uint, un int Java contrassegnato con @Progress, un number TypeScript. Un intero, nessun oggetto.](docs/img/dev-07-value-pack-bits.it-IT.svg)

</details>

→ Sopra: [Meno byte sul filo](#fewer-bytes-on-the-wire) · [Pack che non costano quasi nulla](#packs-that-cost-almost-nothing) ·
Ricetta: [R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
MANUAL: [Come i valori diventano byte](MANUAL.it-IT.md#how-values-become-bytes) ·
[Gli attributi varint](MANUAL.it-IT.md#the-varint-attributes-a-v-and-x) · [Value Pack](MANUAL.it-IT.md#value-packs)

<a id="composing-packs-and-pack-sets-define-once-select-by-rule"></a>
### Composizione di pack e Pack Set: definisci una volta, seleziona per regola

La **composizione** costruisce pack da altri pack. Un campo viene dichiarato in un solo punto, e qualsiasi numero di pack può portarlo:

| Per | Scrivi |
|:--|:--|
| ereditare i campi di un altro pack | ereditarietà C#, `class Order : Tracing`, oppure `_<(...)>` nell'elenco delle basi |
| importare o scartare un campo | `/// <see cref="Pack.field"/>+` o `-` nel commento di documentazione del pack |
| aggiungere campi a un'intera famiglia di pack | `class Stamp : FieldsInjectInto<...>` |
| aggiungere metadati tra l'ID del pack e il payload | `class Meta : HeaderFor<...>` |

I **Pack Set** selezionano i pack per nome, ambito (`@`: tutto ciò che è annidato), tag o commento, in un unico linguaggio di
espressioni. Ogni regola usa questo linguaggio: rami, RPC, intestazioni, iniettori, consegna garantita, esclusioni UDP e configurazione
dell'host. AdHocAgent risolve i Pack Set quando legge la descrizione, quindi in fase di esecuzione non resta alcun Pack Set.

![Come AdHocAgent compone l'elenco dei campi di un pack, in quattro passaggi. 1: i campi nativi version e note. 2: l'iniezione dei campi aggiunge stamp. 3: le direttive XML nel commento di documentazione aggiungono id. Saltano una seconda version, perché vince il primo campo con un dato nome. 4: l'elenco delle basi aggiunge trace_id. L'elenco delle basi è la classe base C#, poi gli elementi _<(A, B)>, con la rimozione X<C>. Modify<Pack> da un altro progetto può cambiare l'elenco in seguito. L'elenco finale, colorato per origine: version, note, stamp, id, trace_id.](docs/img/dev-08-field-composition.it-IT.svg)

```csharp
class Tracing { ulong trace_id; }                             // un campo definito una volta ...
class Order : Tracing { long id; public class Line { int sku; int qty; } }   // ... ereditato qui

class Stamp : FieldsInjectInto<(Order, @Order)> { uint request_id; }         // aggiunto a Order e a ogni pack al suo interno

[SkipDoc(@"⛔")] interface ActiveOnly<SCOPE> { }              // un template di filtro: un criterio scritto una volta
```

<details>
<summary>Altre immagini</summary>

![Un unico linguaggio di selezione, sette consumatori. A sinistra: le parti di un'espressione di Pack Set. Sono un pack, un ambito con @ per tutto ciò che è annidato, _<...> e X<...>, un insieme con nome e un template di filtro. Un template di filtro confronta percorsi completi (KeepName, SkipName) oppure commenti e tag (KeepDoc, SkipDoc). Le parti si combinano come unione, intersezione e differenza. Al centro: AdHocAgent risolve ActiveOnly<(Order, @Order)> quando legge la descrizione. Il risultato è l'elenco Order, Order.Line, Order.Cancel. LineV1, con il tag legacy, viene escluso dal filtro. A destra: lo stesso tipo di espressione va a un ramo, a un metodo RPC, a HeaderFor e a FieldsInjectInto. Va anche a Resumable<HOST, PACKS>, all'elenco delle esclusioni UDP e ai gruppi di implementazione di un host. Il codice generato contiene solo gli elenchi risultanti.](docs/img/readme-packset-hub.it-IT.svg)

</details>

→ Ricette: [R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
[R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
MANUAL: [Costruire pack da altri pack](MANUAL.it-IT.md#building-packs-from-packs) · [Intestazioni dei pack](MANUAL.it-IT.md#pack-headers-headerfor) ·
[Pack Set](MANUAL.it-IT.md#pack-sets) · [Template di filtro](MANUAL.it-IT.md#filter-templates-f)

<a id="hosts-generated-objects-or-your-own-structures"></a>
### Host: oggetti generati o le tue strutture

Un host è un tipo di programma, e qualsiasi numero di programmi in esecuzione può essere istanza di un unico host. Per ogni pack che un
host gestisce, scegli chi contiene i dati:

- **Concreto** (`+`): una classe generata che riempi e invii.
- **Astratto** (`-`): un'interfaccia che il tuo tipo implementa. Il parser chiama un setter per ogni campo quando arrivano i byte, e
  il serializzatore chiama un getter quando scrive. Non ci sono né oggetti generati né copie.

Fai questa scelta per ogni host, linguaggio, pack o singolo campo. I byte sono gli stessi in entrambe le modalità:

![Chi contiene i dati, come matrice sul pack Frame, con le colonne Frame, timestamp, channel e samples. Broker in Java, contrassegnato con --, lo invia: ogni cella è viola, letta dagli oggetti del broker stesso. Router in C# lo riceve: un oggetto generato giallo memorizza Frame, timestamp e channel, ma samples è viola, consegnato al tuo codice quando arriva. Dashboard in TypeScript lo riceve: ogni cella è gialla, un semplice oggetto generato. Sotto la matrice c'è una striscia sul filo di Frame: ID del pack, timestamp 8 byte, channel 4 byte, bit null, samples. I samples sono una lunghezza di 3 byte e 4 byte per ogni elemento. Una parentesi su tutte e tre le righe punta alla striscia: gli stessi byte per ogni riga. Una regola di campo prevale su una regola di pack, e una regola di pack prevale sul valore predefinito dell'host.](docs/img/readme-impl-matrix.it-IT.svg)

```csharp
/// <see cref='InJAVA'/>--          // il broker: ogni pack è un'interfaccia sui propri oggetti
struct Broker : Host { }

/// <see cref='InTS'/>              // una nuova dashboard: semplici oggetti generati
struct Dashboard : Host { }
```

Un pack astratto ricevuto va in un oggetto che il tuo codice fornisce. Prima che arrivi il primo pack di questo tipo, assegna la sua
factory `new_<Pack>` nell'`_Allocator` generato, perché la factory predefinita lancia un'eccezione.

Rust, C++, C e Swift non hanno un garbage collector, quindi in questi linguaggi `_Allocator` ha anche `free_<Pack>`. Questa funzione
recupera la memoria quando il lavoro con il pack è finito. Può liberare la memoria, restituirla a un'arena o conservarla per il pack
successivo.

<details>
<summary>Altre immagini</summary>

![Concreto (+), riga in alto: il buffer di ricezione passa i byte al parser generato, che riempie un oggetto pack generato. Il tuo codice legge questo oggetto. Per inviare, il tuo codice riempie un oggetto generato, e il serializzatore lo copia nel buffer di invio. Astratto (-), riga in basso: il parser chiama un setter per ogni campo direttamente nelle tue strutture quando arrivano i byte. Il serializzatore chiama un getter per ogni campo sul tuo oggetto. Non c'è alcun oggetto generato in nessuna delle due direzioni. I byte sul filo sono gli stessi in entrambe le modalità.](docs/img/dev-10-impl-modes.it-IT.svg)

</details>

→ Sopra: [Pack senza implementazione](#packs-without-implementation-straight-into-your-own-structures) ·
Ricetta: [R15](#r15-ingest-straight-into-your-own-data-structures) ·
MANUAL: [Suffissi di implementazione](MANUAL.it-IT.md#implementation-modifiers-who-holds-the-data) ·
[Scegliere + o -](MANUAL.it-IT.md#choosing--or---generated-objects-or-your-own-structures)

<a id="conversations-connections-actors-states-rpc"></a>
### Conversazioni: connessioni, attori, stati, RPC

Una connessione è la pipe tipizzata tra due host. Un attore è una conversazione su una connessione, con la propria macchina a stati. Uno
stato è una `struct` vuota i cui attributi di ramo mostrano quale lato può inviare quali pack, e a quale stato porta ogni pack. Il
codice di entrambi gli host viene generato dalla stessa macchina a stati:

![Una connessione tra un Client e un Server porta quattro conversazioni, una corsia ciascuna. Actor0 passa per Start, Authorizing, Ready con Login e Welcome, con un ciclo Beat. Notify è un gruppo di funzioni, tramite il quale il Server invia Note e Alert in qualsiasi momento. La RPC ping passa per Call, Reply, End con Ping e Pong. Job è uno sciame di al massimo 8 coppie di istanze (ne sono mostrate tre), ognuna con il proprio orologio Deadline. Sotto c'è una striscia sul filo, dove i pack di tutte e quattro le conversazioni si intercalano, colorati per attore. Didascalia: ogni pack porta il suo attore e, per un attore con istanze, la sua istanza. Nessuna conversazione ne attende un'altra.](docs/img/readme-conversations.it-IT.svg)

| Dichiari | Cosa fa il codice generato su entrambi gli host |
|:--|:--|
| rami sugli stati | invia e accetta solo i pack che lo stato corrente consente.<br>Un gestore riceve il trasmettitore dello stato successivo, quindi può rispondere solo con pack che questo stato permette |
| rami di transizione di un lato | quel lato guida lo stato ed è l'unico lato che può spostarlo, quindi i due lati non possono mai spostarlo nello stesso momento.<br>Un'epoch a 4 bit sui pack di un attore con istanze scarta un pack in ritardo dello stato precedente |
| più attori | conversazioni indipendenti su un socket: un trasferimento di file in un attore, una chat in un altro |
| un metodo RPC | la risposta raggiunge il codice che ha chiesto.<br>Con un pool preriscaldato, non viene allocato alcun oggetto attore per ogni chiamata.<br>Senza un marcatore di direzione, entrambi i lati possono chiamare, in due attori che non entrano mai in conflitto |
| `MaxActiveInstances` | `1`, `N`, `UNLIMITED` o multicast `+N`.<br>Al limite, `Acquire` restituisce `null`.<br>Se un peer apre un'istanza di troppo, il codice generato interrompe la connessione di questo peer |
| `[Deadline]`, `[Idle]` | terminano un'istanza bloccata, e la connessione e i suoi altri attori continuano.<br>`[Idle]` è un lease che solo i pack ricevuti dal peer rinnovano |
| `[Grouped]` | mette le istanze di tutte le connessioni in gruppi che il tuo codice percorre per inviare un evento in fan-out.<br>Ingresso e uscita costano O(1), e un'istanza esce da sola quando termina |
| `[ReceiveTimeout]` sulla connessione | il limite del collegamento: per quanto tempo il peer può restare in silenzio sul socket.<br>`Pulse_` mantiene attivo un collegamento inattivo |
| `[TransmitTimeout]`, `[ReceiveTimeout]` su uno stato | limiti di uno stadio per l'intera connessione, impostati quando si entra nello stato.<br>`[ReceiveTimeout]` limita l'attesa del pack successivo del peer.<br>`[TransmitTimeout]` limita l'attesa che il peer prelevi i byte scritti |

Un metodo RPC è una riga nel corpo di una connessione. Il marcatore nella tupla di ritorno indica il lato che chiede, e l'altro lato
risponde:

```csharp
(L____________, Pong)               ping(Ping req);                        // l'host sinistro chiede, quello destro risponde
(____________R, Status)             status(NoArg _);                       // l'host destro chiede. NoArg è un pack vuoto
(L____________, FileData, NotFound) FetchFile((FileName, FileId) query);   // esattamente una tra due richieste, una tra due risposte
(Found, Nope)                       lookup(Query q);                       // nessun marcatore: chiede l'uno o l'altro lato - due attori, lookupL e lookupR
```

<details>
<summary>Altre immagini</summary>

![Cosa esiste su ogni host per ogni tipo di attore, con il Client a sinistra e il Server a destra. Actor0: una coppia per l'intera connessione. Attore gruppo di funzioni: un oggetto statico condiviso per ogni host, Notify.one, che serve ogni connessione. Non c'è un'istanza per ogni conversazione. Attore RPC: un'istanza ping registrata attende in Reply sul chiamante, e un contesto in pool non registrato si trova su chi risponde. Ping porta l'indirizzo del chiamante, e Pong torna a esso. Sciame con stato, MaxActiveInstances => 8: le coppie da Job #1 a #3, ognuna con il proprio indirizzo. Multicast, +4: coppie Room e un indirizzo di gruppo, che un invio al gruppo raggiunge con un solo pack.](docs/img/dev-13-actor-kinds.it-IT.svg)

![L'attore Upload (Start, Sending, Review, End) viene eseguito su entrambi gli host. L'immagine lo mostra come sequenza tra una linea di vita del Client e una linea di vita del Server. 1: Begin sposta entrambe le repliche in Sending, epoch 1. 2: un pack stazionario Chunk, e lo stato resta. 3: il Server, che guida Sending, invia Done e passa a Review, epoch 2. Nello stesso momento, un Chunk marcato con epoch 1 incrocia Done. Il Server scarta questo Chunk all'arrivo perché obsoleto. 4: in Review, il codice del Client tenta di inviare un Chunk. Il codice generato lo rifiuta prima che parta, come DISCARDED_BYSTATE. Piè di pagina: solo il lato guida sposta uno stato, ed entrambe le estremità eseguono un'unica macchina generata.](docs/img/readme-state-guard.it-IT.svg)

</details>

→ Sopra: [Entrambi i lati parlano](#both-sides-speak-many-conversations-at-once) ·
[Una conversazione con regole](#a-conversation-with-rules-not-stateless-calls) ·
Ricette: [R7](#r7-live-dashboards-and-consoles-in-the-browser) · [R8](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
[R14](#r14-protocol-enforced-workflows-no-command-out-of-order) ·
MANUAL: [Attori, stati, rami](MANUAL.it-IT.md#actors-states-branches) · [Metodi RPC](MANUAL.it-IT.md#rpc-methods) ·
[Modalità di concorrenza](MANUAL.it-IT.md#concurrency-modes)

<a id="sessions-that-outlive-sockets-guaranteed-delivery-udp"></a>
### Sessioni che sopravvivono ai socket, consegna garantita, UDP

Una **sessione** è l'istanza attiva di una connessione: i suoi attori, i loro stati e ciò che il tuo codice vi ha associato. Il socket
trasporta solo la sessione. Tre dichiarazioni rendono la sessione indipendente dal socket:

![Una sessione sopra due socket. Sul socket 1, l'attore è nello stato Working, e vengono inviati i pack da 1 a 5. Il socket va perso mentre i pack 4 e 5 sono in transito. La sessione attende, sospesa, per al massimo [Resumable(seconds)]. Su un nuovo socket 2, il peer esegue il login e chiama reclaim(session_id). Lo stesso attore continua nello stesso stato. I pack 4 e 5 vengono riprodotti dal journal del mittente prima dei pack 6 e 7. Piè di pagina: su TCP, garantisci i pack che non devono andare persi. Su UDP, ogni pack è garantito, ed escludi i pack che possono andare persi.](docs/img/tldr-session.it-IT.svg)

| Dichiarazione | Cosa offre |
|:--|:--|
| `[Resumable(seconds)]` su una connessione o uno stato | un socket perso **sospende** la sessione.<br>Un peer che torna in tempo e dimostra chi è continua la sessione: gli stessi attori negli stessi stati |
| `Resumable<HOST, PACKS>` nel corpo di una connessione | i pack che `HOST` invia lì arrivano **una sola volta, in ordine**, anche attraverso socket persi |
| `[UDP(seconds)]` su una connessione | la connessione funziona su UDP, e **ogni** pack è garantito in entrambe le direzioni.<br>`[UDP<EXCLUDE_PACKS_SET>(seconds)]` lascia senza garanzia i pack che nomini |

L'identità è il tuo login: il gestore che riconosce il peer chiama `reclaim` o `identify`, e poi il runtime riproduce ciò che è andato
perso. Le tre righe di C# sono in [R4](#r4-a-client-that-never-loses-an-order-or-an-event).

I pack di servizio che dicono «dove ero rimasto» vengono generati per il progetto, e non li dichiari. L'ID di sessione non è un
segreto, quindi autentica il peer prima di chiamare `reclaim`.

<details>
<summary>Altre immagini</summary>

![Il prezzo di Resumable<Client, (Order, Cancel)>. Sul filo dal Client al Server, i pack garantiti Order e Cancel (marcati G) passano tra pack ordinari. Un richiamo dice: più 0 byte nel pack. Sotto il Client, il journal conserva una copia di ogni pack garantito quando esce, in memoria e poi in file da 4 MB. Il limite è resumable_megabytes (predefinito 100). I pack ordinari non entrano nel journal. Di ritorno dal Server, un pack di servizio Confirm_ (solo l'ID del pack) per ogni 64 KiB di pack garantiti libera il journal al di sotto di quel punto. Dopo una riconnessione, Continue_(position) avvia la riproduzione.](docs/img/readme-guarantee-cost.it-IT.svg)

![UDP con ogni pack garantito, come sequenza da un Client a un Server. Il datagramma 41 porta Input 101 e una Position. Il datagramma 42, con Input 102 e una Position, va perso. Il datagramma 43 porta Input 103. Il ricevitore vede la lacuna dai numeri dei datagrammi e chiede di continuare dalla sua posizione. Il mittente riproduce Input 102 e 103 dal suo journal. La Position persa è nell'insieme Volatile: non entra mai nel journal, non viene riprodotta, e la successiva la sostituisce. Il codice del ricevitore vede Input 101, 102, 103 una sola volta, in ordine. Una striscia mostra l'intestazione del datagramma di 9 byte: flag, ID della connessione, serie, numero del datagramma.](docs/img/readme-udp-gap-replay.it-IT.svg)

</details>

→ Sopra: [Sessioni e consegna che sopravvivono a un socket perso](#sessions-and-delivery-that-survive-a-lost-socket) ·
Ricette: [R4](#r4-a-client-that-never-loses-an-order-or-an-event) · [R5](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
MANUAL: [Sessioni, consegna garantita, UDP](MANUAL.it-IT.md#sessions-guaranteed-delivery-udp) ·
[Identità e rivendicazione](MANUAL.it-IT.md#identity-and-reclaim) · [Quanto costa la garanzia](MANUAL.it-IT.md#what-the-guarantee-costs)

<a id="fan-out-and-broadcast-one-pack-many-connections"></a>
### Fan-out e broadcast: un pack, molte connessioni

Per inviare lo stesso pack a centinaia di peer, non serve una copia per ogni peer né una seconda codifica. `send` mette un
riferimento al pack nella coda di ogni connessione. Ogni trasmettitore scrive il pack dall'oggetto, con il proprio cursore.

Un host può anche inoltrare ciò che riceve. Cattura i byte di un pack in arrivo mentre lo decodifica
(`Connection.Receiver.BytesCopy`), poi dà questa unica cattura a ogni sottoscrittore (`Connection.Transmitter.Broadcaster`). Di
conseguenza, il pack viene decodificato una volta e non viene mai codificato di nuovo.

→ Ricette: [R20](#r20-one-pack-many-recipients-no-copies) · [R21](#r21-receive-store-and-broadcast-in-one-pass) ·
MANUAL: [Un pack verso molte connessioni](MANUAL.it-IT.md#one-pack-to-many-connections)

<a id="serial-links-framing-that-recovers-after-a-damaged-byte"></a>
### Collegamenti seriali: framing con recupero dopo un byte danneggiato

`Connection.Receiver.Framing` e `Connection.Transmitter.Framing` mettono ogni pack in un frame. Un frame contiene il segno
`0xFF`, i byte del pack e un CRC-32C di 4 byte. La codifica COBS rimuove ogni `0xFF` dai byte del frame. Di conseguenza, una UART,
un bus RS-485 o un modem radio trasportano lo stesso protocollo di TCP.

Il ricevitore smista un pack solo quando il suo CRC è corretto. Dopo un byte danneggiato, il ricevitore salta al segno successivo,
e il guasto costa solo quel pack. Il framing è presente nei runtime di C#, Java, Rust, Go, C++, C, Swift e Dart. Un host Python
usa il framing della sua parte in C. TypeScript non ha framing, perché funziona su TCP e WebSocket.

→ Ricetta: [R22](#r22-serial-links-that-recover-after-a-damaged-byte) ·
MANUAL: [Collegamenti seriali e recupero rapido: Framing](MANUAL.it-IT.md#serial-links-and-fast-recovery-framing)

<a id="streams-any-size-through-fixed-buffers"></a>
### Flussi: qualsiasi dimensione attraverso buffer fissi

Un campo `Stream` o `File` aggiunge un condotto. Il runtime legge la tua sorgente direttamente nel buffer di invio e scrive i byte
ricevuti direttamente nel tuo sink. Di conseguenza, un gigabyte usa gli stessi due buffer di un pack di stato:

- `Stream` non ha bisogno della lunghezza totale prima dell'inizio e può essere infinito. Costa 2 byte per ogni blocco.
- `File` invia prima una lunghezza.
- `[S(N)]` imposta un limite per entrambi, su entrambi i lati.

Il framing da solo indica la fine di un flusso suddiviso in blocchi, e i relay e i trim si basano su questa proprietà. Un condotto
non può stare in una raccolta. Una sorgente il cui `Read` resta in attesa ferma il ciclo di trasmissione della sua connessione.

![Layout dei byte dei framing dei condotti. Stream: lunghezze little-endian di 2 byte, ognuna seguita da un massimo di 65.534 byte di dati, chiuse da 0x0000 o annullate da 0xFFFF (ABORT). Il totale non è noto prima dell'inizio e il flusso può essere interrotto. File: un totale varint, poi esattamente quel numero di byte, verificato rispetto a S(N) prima del primo byte di dati. Il totale è necessario e il file non può essere interrotto. Un pack con trim viene suddiviso in blocchi come uno Stream, ma non può essere interrotto. Una stringa con trim usa il layout di File con byte UTF-8.](docs/img/dev-15-conduit-framing.it-IT.svg)

<details>
<summary>Altre immagini</summary>

![Un archivio di qualsiasi dimensione passa da disco a disco con memoria costante, come quando AdHocAgent riceve il codice generato. Mittente: ogni file viene letto dal disco a blocchi, una voce dopo l'altra. Lo stadio Zstd del flow SrcZip, con il suo buffer intermedio fisso, comprime i blocchi mentre passano in un buffer di invio fisso. Vanno sul filo come blocchi con prefisso di lunghezza, chiusi da 0x0000. Ricevitore: un buffer di ricezione fisso, Zstd inverso e un unico FileEntry riarmato (un percorso e uno Stream). Il sink dello Stream, un FileStream, scrive ogni voce sul disco. Tra i due lati c'è un grafico. La memoria che ogni lato occupa (buffer e contesti dei codec) resta piatta, mentre la dimensione dell'archivio cresce senza limite. Didascalia: FileEntry è un percorso e uno Stream [S(0x5_000_000)], fino a 80 MiB per ogni voce e 65.535 voci. Il limite viene verificato su entrambi i lati.](docs/img/readme-archive-stream.it-IT.svg)

![Pila dei livelli dello streaming AdHoc, dai tuoi dati fino al socket. Campi dei pack: concreti o astratti per ogni host, linguaggio, pack e campo. Condotti Stream e File, con un limite impostato da S(N). Catene di trasformazione, che avvolgono i byte serializzati di un campo, di un pack o di una connessione. Trim, che tagliano una catena a una profondità per un endpoint. Connessioni: una catena su Connects avvolge un hop, e VirtuallyConnects con un relay trasporta una conversazione da un'estremità all'altra. In basso: un buffer del socket riutilizzabile per ogni direzione, con una dimensione fissa per qualsiasi payload.](docs/img/dev-15-streaming-layers.it-IT.svg)

</details>

→ Sopra: [Flussi invece di corpi interi](#streams-instead-of-whole-bodies) ·
Ricette: [R10](#r10-files-media-and-ota-updates-of-any-size-resumable) · [R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command) ·
MANUAL: [Flussi](MANUAL.it-IT.md#streams) · [Il limite di dimensione `[S(N)]`](MANUAL.it-IT.md#the-size-cap-of-a-conduit---sn) ·
[Binary, File o Stream](MANUAL.it-IT.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes)

<a id="transform-chains-compression-and-encryption-as-attributes"></a>
### Catene di trasformazione: compressione e crittografia come attributi

Una catena è un elenco di stadi da byte a byte, scritti come attributi nell'ordine in cui passano i dati. `[Zstd, ChaCha20]` comprime,
poi crittografa, e il ricevitore esegue gli stadi inversi in ordine contrario. Il target mantiene il suo tipo.

Puoi mettere una catena su un campo, un pack, una connessione, oppure da un'estremità all'altra su una connessione virtuale. Una
catena può contenere anche stadi tuoi. Se usi una catena in più punti, dalle un nome una sola volta, come **flow**:

```csharp
[Zstd(6), ChaCha20]
public class CipherAndFastCompress : StreamFlowAttribute { }   // il flow: un solo nome per la catena

class Orders {
    [CipherAndFastCompress] Order payload;   // resta un Order: foglia → Zstd(6) → ChaCha20 → filo
}
```

Se i dati memorizzati dipendono da un flow, il flow è un formato: non modificarlo, ma dichiara un nuovo flow accanto. Per
impostazione predefinita, AdHocAgent rimuove `[Zstd]` dai pack che non possono superare 1.024 byte.

`[ChaCha20]` nasconde i dati, ma non li autentica. `[Noise]` su una connessione le dà un trasporto crittografato e autenticato:
un handshake Noise, poi ChaCha20-Poly1305 su ogni record.

![Una riga di attributi, [Zstd(6), ChaCha20] Order secured;, spiegata. Zstd(6) è la compressione, più vicina ai dati. ChaCha20 è il cifrario, più vicino al filo. Riga di trasmissione: l'Order tipizzato, serializzato, passa per Zstd(6), poi per ChaCha20, poi per il framing a blocchi, e va sul filo. Riga di ricezione, da destra a sinistra: estrazione dal frame, ChaCha20 inverso, Zstd inverso, analisi, e di nuovo l'Order tipizzato. Un badge per ogni linguaggio mostra che la stessa catena viene generata per ognuno, senza codice di codec da scrivere. I linguaggi sono C++, Rust, C#, Java, Go, Swift, C, Dart, Python e TypeScript. Piè di pagina: Zstd è senza perdita. ChaCha20 nasconde i byte, ma non rileva le manomissioni. Una catena su un pack che non può superare 1.024 byte perde automaticamente il suo stadio Zstd. Una catena su un campo resta come è scritta.](docs/img/readme-chain-line.it-IT.svg)

<details>
<summary>Altre immagini</summary>

![Quattro punti in cui una catena può avvolgere i byte. Su un campo o un pack: gli stadi avvolgono un valore nel flusso da Host A a Host B. Su ogni Connects fisico: Device verso Gateway e Gateway verso Cloud eseguono ognuno la propria catena. Di conseguenza, il Gateway tiene entrambe le chiavi e vede il testo in chiaro. Su VirtuallyConnects<Device, Cloud, Broker>: la catena viene eseguita solo ai due endpoint, e il relay Broker inoltra blocchi sigillati senza schema e senza chiave. Su una connessione [UDP] o Resumable: la catena viene applicata a ogni pack, con 12 byte in chiaro di ID della chiave e di sequenza davanti.](docs/img/dev-16-chain-scope.it-IT.svg)

</details>

→ Sopra: [il negozio in cima](#adhoc) · [Livelli intermedi che trasportano ciò che non possono leggere](#middle-tiers-that-carry-what-they-cannot-read) ·
Ricetta: [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
MANUAL: [Catene di trasformazione](MANUAL.it-IT.md#transform-chains) · [Cosa garantiscono gli stadi integrati](MANUAL.it-IT.md#what-the-built-in-stages-guarantee) ·
[Chiavi di un cifrario](MANUAL.it-IT.md#keys-of-a-cipher)

<a id="trims-stores-that-keep-bytes-they-never-parse"></a>
### Trim: archivi che conservano byte che non analizzano mai

Un trim fa sì che una tratta di una connessione tenga un payload come byte grezzi. Il framing indica dove finisce il payload, quindi
un lato può trovarne la fine e non ha bisogno di analizzare il payload:

![Un trim indica una tratta: un host che invia su una connessione. Sulla tratta IfSendingFrom<Camera, CameraToRecorder>, marcata ToStream, la Camera tiene uno Snapshot tipizzato e il Recorder tiene byte grezzi. Sulla tratta IfSendingFrom<Recorder, RecorderToViewer>, marcata FromStream, il Recorder tiene byte grezzi e il Viewer tiene uno Snapshot tipizzato. Le tratte inverse non sono indicate e trasportano Snapshot tipizzati a entrambe le estremità. Gli stessi byte vanno su ogni tratta. Il Recorder memorizza e riproduce byte che non analizza mai. Una stringa con trim va come UTF-8 sulla sua tratta tagliata.](docs/img/dev-17-trim-legs.it-IT.svg)

| Trim | Sulla tratta indicata da `E` |
|:--|:--|
| `[ToStream<E>]` | il mittente serializza un valore tipizzato e il ricevitore prende byte grezzi |
| `[FromStream<E>]` | il mittente fornisce byte grezzi (dal disco, da un database) e il ricevitore ottiene un valore tipizzato |
| `[Stream<To, From>]` | entrambi, a una sola profondità: ciò che un archivio riceve è identico byte per byte a ciò che riproduce |

Puoi scrivere il trim tra gli stadi di una catena, e allora il trim indica la profondità fino a cui i byte vengono spacchettati.
Ad esempio, un broker può conservare byte compressi che non decomprime mai. L'archivio non ha bisogno di uno schema, e non lo
ricompili quando il payload cambia. Il filo è lo stesso su ogni tratta.

<details>
<summary>Altre immagini</summary>

![La posizione del marcatore di trim decide cosa esegue l'archivio, per tre catene lette dalla foglia al filo. Taglio alla foglia, [Stream<To,From>, Zstd, ChaCha20]: l'archivio conserva il pack serializzato semplice ed esegue ChaCha20 inverso e Zstd inverso. Tiene la chiave ed entrambi gli stadi. Taglio tra gli stadi, [Zstd, Stream<To,From>, ChaCha20]: l'archivio conserva il blob compresso, esegue solo ChaCha20 inverso e tiene la chiave. Taglio al filo, [Zstd, ToStream<E>], il Project.source di AdHoc stesso: l'archivio conserva i byte del filo, non esegue nulla e non tiene nulla. Piè di pagina: ogni altra tratta esegue l'intera catena. Tieni il ChaCha20 integrato a destra di un taglio i cui byte vengono riprodotti.](docs/img/dev-17-trim-depth.it-IT.svg)

</details>

→ Ricette: [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read) · [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
MANUAL: [Trim](MANUAL.it-IT.md#trims) · [I tre trim](MANUAL.it-IT.md#the-three-trims-and-who-holds-what) ·
[La profondità decide cosa deve eseguire l'archivio](MANUAL.it-IT.md#the-depth-decides-what-the-store-must-run)

<a id="virtual-connections-and-relays-middle-tiers-that-cannot-read"></a>
### Connessioni virtuali e relay: livelli intermedi che non possono leggere

`VirtuallyConnects<L, R, PATH>` unisce due host che non hanno una connessione diretta. I due host usano pack, attori e RPC come se
avessero una connessione diretta. I loro byte passano su connessioni fisiche, attraverso gli host di relay in `PATH`.

Un **Relay** generato inoltra ogni tunnel con memoria costante e senza schema. Con una catena da un'estremità all'altra, il Relay
non ha nemmeno le chiavi. Fino a `MaxTunnels` tunnel (256 per impostazione predefinita) condividono una connessione fisica, e
AdHocAgent trova il percorso. `[ChaCha20]` impedisce a un relay di leggere i dati, ma non di modificarli.

![Un Viewer nel browser, in TypeScript, e un Server in Java, uniti da un arco tratteggiato: VirtuallyConnects<Viewer, Server, Hub>. Comunicano come se fossero collegati direttamente: pack, attori, macchine a stati, RPC. Le tratte fisiche ViewerToHub e HubToServer passano attraverso l'Hub. Il suo Relay generato non tiene schema, né chiavi, e tiene una sola regione di memoria, la stessa per 64 byte o per 1 GB. Blocchi sigillati vanno su entrambe le tratte. [Zstd(6), ChaCha20] viene eseguito sul Viewer, e l'inverso viene eseguito sul Server. Sotto l'Hub: un frame è ID di trasmissione, tunnel_id, blocchi, con un massimo di 256 tunnel per ogni collegamento. Piè di pagina: se modifichi i pack, non ricompili l'Hub. La backpressure funziona da un'estremità all'altra. ABORT termina un tunnel, non il collegamento. ChaCha20 impedisce al relay di leggere, ma non di modificare.](docs/img/readme-virtual-connection.it-IT.svg)

<details>
<summary>Altre immagini</summary>

![Una scheda di decisione per l'host nel mezzo, con quattro righe. Relay: instrada i byte e non li legge mai. Non tiene schema, né chiavi, e tiene una sola regione di memoria. Come: VirtuallyConnects<L, R, PATH> con un Relay generato. Trim: conserva un payload e lo riproduce più tardi. Tiene i byte alla profondità che scegli, e nessuno schema. Come: ToStream, FromStream, Stream<To, From>. Livello intermedio intelligente (Smart middle): ispeziona, trasforma, filtra o invia in fan-out un flusso. Tiene lo schema, un buffer mirror e uno slicer per ogni sottoscrittore. Come: lo costruisci con l'API dei flussi. RPC a cascata: risponde a una chiamata con un'altra chiamata. Ha un contesto di risposta e un'istanza chiamante per ogni chiamata. Come: un metodo RPC dichiarato su entrambe le connessioni.](docs/img/readme-middle-roles.it-IT.svg)

</details>

→ Sopra: [Connessioni virtuali](#virtual-connections-through-hosts-that-cannot-read) ·
Ricetta: [R6](#r6-a-gateway-that-never-needs-a-schema-update) ·
MANUAL: [Connessioni virtuali e relay](MANUAL.it-IT.md#virtual-connections-and-relays) ·
[Scegliere cosa fa il livello intermedio](MANUAL.it-IT.md#choosing-what-the-middle-tier-does)

<a id="multiplexing-one-port-many-peers-many-generations"></a>
### Multiplexing: una porta, molti peer, molte generazioni

`Multiplex<(C1, C2, ...)>` permette a un host di servire più delle sue connessioni su una sola porta. Ogni socket inizia con un byte:
il mux id dell'host che avvia la connessione, un numero che la tabella dei numeri della descrizione conserva per l'host. Paghi
questo byte una volta per ogni socket, mai per ogni pack. Con `[Noise]`, il byte non è crittografato: va prima dell'handshake.

Con un multiplexer, puoi avere:

- un indirizzo, un certificato e una regola del firewall per ogni tipo di peer,
- generazioni vecchie e nuove di un dispositivo dietro una sola porta,
- un edge pubblico che porta una connessione in un tunnel verso un backend privato.

Entrambi i lati devono concordare se una porta è multiplexata. Una porta multiplexata è TCP o WebSocket. Genera tutti gli host della
porta da un progetto che vede il multiplexer. Ogni host conserva il suo mux id quando aggiungi o elimini altri host
([Il mux id di un host](MANUAL.it-IT.md#the-mux-id-of-a-host)).

![Quattro host peer avviano la connessione verso un host, Fleet, attraverso un'unica porta 443. Vehicle con firmware 3.x e VehicleLegacy con firmware 2.x sono due generazioni, due host e due connessioni. Dashboard è una console per l'operatore e Service è uno strumento di diagnostica. Dietro la porta, un server TCP/WebSocket dà ogni socket a FleetPort. FleetPort legge il primo byte, il mux id dell'host che avvia la connessione, e mette il socket su una connessione Telemetry, TelemetryLegacy, Console o Diagnostics in pool.](docs/img/multiplex-one-port.it-IT.svg)

<details>
<summary>Altre immagini</summary>

![Un host, Fleet, distribuito in tre modi. Primo: una porta e un'istanza del server per ogni connessione, senza multiplexer. Secondo: un'unica porta multiplexata 443, dove FleetPort legge il primo byte e seleziona Telemetry o Console. Terzo: un misto, dove Vehicle e Dashboard pubblici condividono la porta 443, ma Service mantiene la porta 8443 per Diagnostics. Solo la LAN di servizio può raggiungere Diagnostics.](docs/img/multiplex-shapes.it-IT.svg)

![Il caso di un multiplexer con relay. Browser e Admin avviano la connessione verso la porta 443 di Edge e arrivano su Console e AdminLink, che Edge serve da solo. Mobile avvia la connessione verso la stessa porta con il byte di Mobile per Query, una connessione tra Mobile e Backend. Edge trasporta i byte di Query in un tunnel su EdgeBackend, la sua unica connessione fisica verso il Backend. Solo Edge può raggiungere il Backend.](docs/img/dev-19-mux-relayed.it-IT.svg)

</details>

→ Sopra: [Instradamento pagato una volta per socket](#routing-paid-once-per-socket) ·
Ricette: [R2](#r2-versioning-without-version-fields) · [R3](#r3-one-public-port-for-many-services) ·
[R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
MANUAL: [Multiplexing](MANUAL.it-IT.md#multiplexing) · [Cablare una porta multiplexata](MANUAL.it-IT.md#wiring-a-multiplexed-port)

<a id="identity-numbers-instead-of-field-tags"></a>
### Identità: numeri invece di tag dei campi

Ogni entità (il progetto, gli host, le connessioni, gli attori, gli stati, i rami e i pack) riceve un numero quando AdHocAgent la
trova per la prima volta. AdHocAgent conserva questi numeri in due **tabelle dei numeri** all'inizio del tuo file.

Puoi rinominare un pack o spostare un host con il tuo IDE. L'ID di trasmissione, il byte di un host su una porta multiplexata e le
regioni che contengono il tuo codice restano gli stessi. Non ci sono tag dei campi da assegnare o ritirare, perché un campo è riconosciuto dalla sua posizione
nel pack. Per questo motivo, se scambi due campi dello stesso tipo, crei un pack diverso.

- ✓ Rinomina con il comando di ridenominazione dell'IDE. Rinomina anche il riferimento nella riga della tabella.
- ✗ Rinomina a mano. Poi la successiva esecuzione di AdHocAgent si ferma finché non correggi la riga della tabella.
- ✗ Modifica i numeri, o i segni brevi come `/*Ā*/` dopo gli attributi di ramo. Appartengono ad AdHocAgent. Solo il testo dopo
  i numeri di un pack è tuo: i suoi tag. I rami possono selezionare i pack in base a questi tag. Anche il mux id dopo il numero di
  un host è tuo: AdHocAgent lo assegna una volta e non lo cambia mai ([Il mux id di un host](MANUAL.it-IT.md#the-mux-id-of-a-host)).

![Due colonne. La colonna sinistra, con il titolo «numerato - identità», elenca progetto, host, connessione, attore, stato, ramo e pack. Ognuno ha un piccolo badge con un numero. Una nota dice che se rinomini, sposti o riordini queste dichiarazioni, non cambia nulla. Le frecce vanno dai badge a ciò di cui il numero è la chiave. Sono il byte di un host su una porta multiplexata, le regioni di codice personalizzato nei file generati e l'ID di trasmissione di un pack. La colonna destra, con il titolo «posizionale - ordine», mostra il pack PositionV2 con i campi float lat e float lon. Una freccia va a una striscia di byte sul filo nello stesso ordine: id, lat, lon. Con i due campi scambiati, la striscia diventa id, lon, lat, marcata come un altro pack sul filo.](docs/img/dev-20-identity-vs-order.it-IT.svg)

→ MANUAL: [Tabelle dei numeri](MANUAL.it-IT.md#numbers-tables) ·
[Identità in una tabella, posizione in un pack](MANUAL.it-IT.md#identity-in-a-table-position-in-a-pack) ·
[Insidie delle tabelle dei numeri](MANUAL.it-IT.md#pitfalls-of-the-numbers-tables)

<a id="evolution-a-new-generation-is-a-new-host"></a>
### Evoluzione: una nuova generazione è un nuovo host

AdHoc non modifica un pack sul posto per farne una nuova versione. Una generazione distribuita che non può essere aggiornata è
**congelata**. La generazione successiva è un nuovo host con la propria connessione, dichiarato accanto a quello congelato. Un
multiplexer mette entrambi su una sola porta.

Non ci sono campi di versione né rami di versione. La connessione, o il primo byte su una porta condivisa, dice a un gestore con
quale generazione comunica. Per ritirare una generazione, eliminala. Questo approccio è adatto a peer che puoi elencare, non a un
ecosistema aperto.

![Due colonne in una descrizione. A sinistra c'è la generazione congelata: host VehicleLegacy con mux id 1, connessione TelemetryLegacy e pack PositionV2. Ha un lucchetto e la nota «distribuito, mai modificato - una modifica qui raggiunge i dispositivi sul campo». A destra c'è la generazione libera: host Vehicle con mux id 2, connessione Telemetry e pack Position e Alarm. La sua nota è «libero di cambiare: aggiungere campi, cambiare tipi, aggiungere stati». Entrambe le connessioni terminano sull'host di backend Fleet. Lì, una porta con il multiplexer FleetPort legge il primo byte di ogni socket e dà il socket a TelemetryLegacy o a Telemetry. Una casella tratteggiata attorno alla colonna congelata ha l'etichetta «AdHocAgent .cs~ non deve elencare VehicleLegacy».](docs/img/dev-21-generations.it-IT.svg)

<details>
<summary>Altre immagini</summary>

![Quali modifiche cambiano il filo, in due colonne. Sopra di esse, una riga dice: un pack sul filo è l'ID di trasmissione e i campi nell'ordine di dichiarazione. La riga dice anche che le entità hanno numeri e i campi hanno posizioni. A sinistra, in verde: il filo resta lo stesso, e i peer vecchi e nuovi si capiscono ancora. Queste modifiche sono: rinominare un pack, un host, una connessione, un attore o uno stato nell'IDE. Rinominare un campo mantenendo il suo tipo e la sua posizione. Riordinare le dichiarazioni nel file. Modificare un commento, che non raggiunge nessun host. Cambiare un attributo personalizzato, che diventa una costante nel codice. Aggiungere un linguaggio a un host. Spostare un campo primitivo oltre una stringa, il che lascia invariate entrambe le sequenze. A destra, in arancione: il filo cambia, quindi rigenera e distribuisci entrambe le estremità insieme. Queste modifiche sono: aggiungere o rimuovere un campo in qualsiasi posizione. Cambiare il tipo, l'intervallo o la codifica di un campo. Scambiare due campi di una sequenza, come lat e lon. Ognuna di queste tre modifiche crea un altro pack. Cambiare la catena di trasformazione di un pack: altri byte. Un ramo inizia a inviare un pack, o non lo invia più: altri ID di trasmissione. Cambiare un'enumerazione o un insieme di costanti: altri valori. Cambiare gli stati o i rami di una connessione: altra sequenza della conversazione. Una striscia blu in basso: AdHocAgent .\FleetProtocol.cs~ elenca ogni host che una modifica raggiunge, prima che venga generato qualcosa. Accanto a un lucchetto: una generazione congelata non deve essere nell'elenco.](docs/img/readme-edit-impact.it-IT.svg)

</details>

→ Ricetta: [R2](#r2-versioning-without-version-fields) · MANUAL: [Evoluzione di un protocollo](MANUAL.it-IT.md#evolving-a-protocol) ·
[Cosa cambia il filo e cosa no](MANUAL.it-IT.md#what-changes-the-wire-and-what-does-not) ·
[Una nuova generazione è un nuovo host](MANUAL.it-IT.md#a-new-generation-is-a-new-host)

<a id="impact-report-which-hosts-an-edit-reaches"></a>
### Report di impatto: quali host raggiunge una modifica

`AdHocAgent .\MyProtocol.cs~` confronta la descrizione con la sua versione precedente. Per impostazione predefinita, la versione
precedente è quella salvata dall'ultima distribuzione. Il comando scrive una pagina HTML che mostra quali host devono essere
aggiornati, e perché. Trova le ridenominazioni tramite le tabelle dei numeri e viene eseguito sulla tua macchina, senza
caricamento e senza UUID volatile.

La pagina contiene anche la stessa risposta come una riga di JSON. Di conseguenza, una pipeline può far fallire la build quando
una modifica tocca una generazione congelata:

![Diagramma di flusso da sinistra a destra. Ci sono due caselle di descrizione. La prima è «attuale: FleetProtocol.cs più le sue importazioni». La seconda è «precedente: un file, una cartella o la cartella .description del backup di distribuzione diverso più recente». Entrambe entrano in una casella: «AdHocAgent .cs~: il parser dell'attività .cs, locale, nulla caricato, nessuno dei due file viene scritto, nessun UUID necessario». Ne escono due output. Una casella della console elenca «have to be updated (3): Fleet, Vehicle, VehicleLegacy». Una casella della pagina «FleetProtocol.changes.html» ha quattro riquadri con le etichette update, new, removed, not reached, e sezioni compresse. Una striscia nascosta è in fondo alla casella della pagina, con l'etichetta «script id adhoc-impact: una riga di JSON». Una freccia va da essa a una casella «script di CI: jq / ConvertFrom-Json - fallisce quando un host congelato è in update o removed».](docs/img/dev-21-impact-report.it-IT.svg)

```shell
AdHocAgent ./FleetProtocol.cs~ > impact.log    # reindirizzato: nessun browser
grep -o '<script type="application/json" id="adhoc-impact">.*</script>' FleetProtocol.changes.html \
  | sed 's/<[^>]*>//g' > impact.json
jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json \
  || { echo "the frozen generation VehicleLegacy is reached"; exit 1; }
```

→ MANUAL: [Il report di impatto .cs~](MANUAL.it-IT.md#the-cs-impact-report) ·
[Proteggere una generazione congelata in una pipeline](MANUAL.it-IT.md#guarding-a-frozen-generation-in-a-pipeline)

<a id="reuse-extend-import-modify"></a>
### Riutilizzo: estendere, importare, modificare

Una descrizione può usare un'altra descrizione come base, senza copiarla. La base può essere una libreria condivisa di pack, il
protocollo di un fornitore o il protocollo pubblico del tuo servizio:

![Un progetto di libreria e un progetto che lo estende. In basso c'è interface Library in Library.cs, la descrizione di qualcun altro, le cui dichiarazioni non vengono modificate. Ha gli host Server con numero 0 e Client con numero 1 e la connessione Link. I suoi pack sono Hello id 0, Stamp id 1, Info id 2 e Trace marcato Zstd. Una spessa freccia blu va verso l'alto, con l'etichetta «estende: entra tutto» (host, connessioni, pack, enumerazioni, con i loro numeri e ID di trasmissione). Va a interface MyProject : Library in MyProject.cs, disegnato come tuo. MyProject ha un nuovo host Metrics con numero 0 nel proprio progetto e un nuovo pack Sample con id 2. Ha anche una nuova connessione ServerToMetrics da Server a Metrics, e due modificatori. I modificatori sono TraceCut : Modify<Trace> con hops rimosso, e TraceChain : Modify<Trace> con Zstd(9). Frecce tratteggiate con l'etichetta «Modify<> modifica sul posto» vanno dai due modificatori verso destra, al progetto composto come viene generato. Ha gli host Server, Client e Metrics, e le connessioni Link e ServerToMetrics. I suoi pack sono Hello 0, Stamp 1, Info 2 e Sample 2, con quelli nuovi in verde. Trace ha solo il campo origin, con hops barrato. Trace è compresso con Zstd(9) per ogni host, anche per il Client e il Server di Library. Sotto: i campi si uniscono, gli attributi si sostituiscono e vince il livello più in alto. AdHocAgent registra ogni sostituzione, da Zstd a Zstd(9). Lungo il fondo ci sono tre badge. «: Library» estende un intero progetto. «_<X>» importa una connessione o invia in broadcast un'enumerazione o un insieme di costanti. «Modify<T>» modifica un pack, un'enumerazione, un insieme di costanti o un host importato.](docs/img/readme-reuse.it-IT.svg)

| Meccanismo | Dichiarato come | Cosa fa |
|:--|:--|:--|
| **estendere** un progetto | `interface MyProject : Library` | prende ogni host, connessione, multiplexer, pack, enumerazione e insieme di costanti di `Library` e dei progetti che estende |
| **importare** una dichiarazione | `_<...>` nell'elenco delle basi del progetto | aggiunge una connessione, oppure invia in broadcast un'enumerazione o un insieme di costanti a ogni host |
| **modificare** una dichiarazione importata | `class M : Modify<Target> { }` | modifica i campi di un pack e ne sostituisce gli attributi<br>rimuove membri di un'enumerazione o di un insieme di costanti<br>aggiunge linguaggi a un host<br>aggiunge attori e stati a una connessione |

Gli host e i pack importati mantengono i loro numeri e ID di trasmissione. Il tuo progetto numera i propri host
da 0, e i tuoi pack prendono il più basso ID di trasmissione libero sopra i pack importati che incontrano. Il servizio generatore di
AdHoc stesso estende [`AdhocProtocol.cs`](AdhocProtocol.cs) in questo modo.

→ MANUAL: [Riutilizzo delle descrizioni](MANUAL.it-IT.md#reusing-descriptions) · [Estendere un progetto](MANUAL.it-IT.md#extending-a-project) ·
[Modificare le dichiarazioni importate: `Modify<>`](MANUAL.it-IT.md#modifying-imported-declarations-modify)

<a id="adhocagent-one-command-line-tool-for-every-task"></a>
### AdHocAgent: un solo strumento da riga di comando per ogni attività

![Il primo argomento di AdHocAgent seleziona l'attività. A sinistra, una colonna del terminale mostra sei righe di comando, ognuna con una freccia verso il suo risultato. AdHocAgent senza argomenti stampa la guida e scrive il template MyProtocolDescription.cs. AdHocAgent seguito dal tuo UUID volatile memorizza PersonalVolatileUUID in AdHocAgent.toml. AdHocAgent .\MyProtocol.cs, disegnato in blu, verifica la descrizione in locale e la carica, e il codice va nella cartella ricevuta e viene distribuito. AdHocAgent .\MyProtocol.cs~ scrive il report di impatto MyProtocol.changes.html e JSON per gli script. AdHocAgent .\MyProtocol.md distribuisce di nuovo la cartella ricevuta dopo che hai modificato le route. AdHocAgent .\MyProtocol.cs? avvia AdHoc Observer, diagrammi interattivi su localhost:4321. Ogni risultato tranne quello .cs ha un badge verde «locale». Un confine tratteggiato separa «la tua macchina» dalla «rete». Le uniche linee che lo attraversano uniscono il risultato .cs a una casella gialla: il generatore, un servizio cloud. La descrizione esce e il codice generato ritorna. Solo l'attività .cs attraversa questa linea, dopo la verifica locale. Una nota in basso: AdHocAgent MyProtocol.cs accetta il nome del file con o senza la sua cartella. AdHocAgent riconosce un UUID dalla sua forma e segnala un file mancante. Una piccola nota: ADHOC_PARSE_ONLY=1 nella CI verifica una pull request senza caricamento.](docs/img/readme-agent-tasks.it-IT.svg)

| Comando | Attività | Esce dalla tua macchina |
|:--|:--|:--|
| `AdHocAgent` | stampa la guida e scrive il template `MyProtocolDescription.cs` | - |
| `AdHocAgent <your-volatile-uuid>` | memorizza il tuo UUID volatile personale in `AdHocAgent.toml` | - |
| `AdHocAgent .\MyProtocol.cs` | verifica la descrizione, la carica, riceve il codice generato, lo distribuisce | **la descrizione**, dopo che ha superato la verifica locale |
| `AdHocAgent .\MyProtocol.cs~` | il [report di impatto](#impact-report-which-hosts-an-edit-reaches) | - |
| `AdHocAgent .\MyProtocol.md` | distribuisce di nuovo il codice ricevuto, dopo che hai cambiato le route | - |
| `AdHocAgent .\MyProtocol.cs?` | [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | - |

In una pipeline, `ADHOC_PARSE_ONLY=1` convalida una descrizione e non la carica. `NO_COLOR` rimuove i colori dall'output.

→ Sopra: [Primi passi](#getting-started) · MANUAL: [AdHocAgent](MANUAL.it-IT.md#adhocagent) ·
[Eseguire AdHocAgent in una pipeline](MANUAL.it-IT.md#running-adhocagent-in-a-pipeline) · [UUID](MANUAL.it-IT.md#uuid)

<a id="deployment-routes-smart-merge-backups"></a>
### Distribuzione: route, smart merge, backup

Dopo ogni generazione, AdHocAgent distribuisce il codice ricevuto come indica il file di istruzioni di distribuzione. AdHocAgent
scrive questo file Markdown una sola volta, poi lo modifichi tu:

- Metti una route alla fine della riga di ogni host.
- Metti `⛔` sugli host che non usi.

Il tuo codice si trova nei **punti di inserimento** dei file generati, e lo **smart merge** sposta il tuo codice in ogni nuova
versione. Se una regione scompare, la distribuzione si ferma prima di scrivere qualcosa. Prima che una distribuzione sovrascriva o
elimini un file, AdHocAgent ne fa un backup, con script di ripristino.

![Il ciclo di rigenerazione, in senso orario, in cinque stazioni numerate. 1: modifica MyProtocol.cs, la tua descrizione. 2: AdHocAgent .\MyProtocol.cs~ mostra in locale quali host raggiunge la modifica. 3: AdHocAgent .\MyProtocol.cs verifica e carica, e il generatore genera. 4: distribuzione: route da MyProtocol.md, passaggi di elaborazione come i formattatori, smart merge nei tuoi file, backup e script di ripristino. 5: compila ed esegui il tuo progetto (gen, lib e il tuo codice), poi torna alla modifica. Al centro del ciclo c'è un punto di inserimento di un file generato. Mostra #region> Actor, il tuo codice, e #endregion> seguito dal numero dell'entità Āÿÿ e da .Actor. La sua etichetta dice che il numero dell'entità è la chiave, quindi il punto di inserimento sopravvive alla rigenerazione e alle ridenominazioni. Un blocco generato modificato viene mantenuto, con una nota todo se il generatore lo ha cambiato. Una linea tratteggiata va dal punto di inserimento al passaggio di smart merge. Un richiamo rosso sotto la stazione di distribuzione: una regione con il tuo codice non c'è più nel nuovo file. La distribuzione si ferma prima di scrivere e chiede Remove it and go on? (y/N). Un richiamo viola è unito al passaggio di backup: la cartella di backup MyProtocol_5 con restore.bat, restore.ps1, restore.sh e .description, la descrizione sorgente. Una legenda dei colori: tuo, verifica locale, generatore, distribuzione, backup, richiesta di arresto.](docs/img/readme-regenerate-loop.it-IT.svg)

> [!WARNING]
> Indirizza ogni host verso una cartella che contiene solo codice generato, ad esempio una cartella `protocol` accanto ai tuoi
> sorgenti. Non indirizzare mai un host verso la radice di un progetto. Una cartella di destinazione appartiene al generatore. Se
> questa distribuzione non scrive un file che una distribuzione precedente ha scritto in questa cartella, AdHocAgent fa un backup
> del file e lo elimina. Alla prima distribuzione, questo vale per ogni file della cartella.

<details>
<summary>Come lo smart merge tratta ogni blocco di un punto di inserimento</summary>

![Un punto di inserimento attraverso una distribuzione, in tre colonne: la versione ricevuta, il tuo file prima, il tuo file dopo. Un blocco generato non toccato viene sostituito dalla nuova versione del generatore. Un blocco che hai modificato viene mantenuto, con il segno di una matita nel suo tag. Riceve anche una nota todo con la nuova versione del generatore. Un blocco che hai eliminato ritorna dopo il tuo ultimo blocco. Un blocco che il generatore ha scartato e che contiene il tuo codice resta, commentato, sotto una nota todo. Le tue righe tra i blocchi passano invariate. Sotto: una regione il cui id non c'è più nel file ricevuto porta alla richiesta per il codice orfano Remove it and go on? (y/N).](docs/img/dev-25-smart-merge.it-IT.svg)

</details>

→ MANUAL: [Distribuzione e smart merge](MANUAL.it-IT.md#deployment-and-smart-merge) · [Smart merge](MANUAL.it-IT.md#smart-merge) ·
[Punti di inserimento](MANUAL.it-IT.md#injection-points) · [Backup automatici e ripristino](MANUAL.it-IT.md#automated-backups-and-restoration)

<a id="adhoc-observer-the-description-as-live-diagrams"></a>
### AdHoc Observer: la descrizione come diagrammi dinamici

`AdHocAgent .\MyProtocol.cs?` disegna la descrizione come diagrammi interattivi nel tuo browser su `http://localhost:4321/`. I
diagrammi mostrano:

- gli host e le connessioni tra di loro,
- i campi di ogni pack,
- la macchina a stati di ogni connessione.

Il diagramma segue le tue modifiche, apre il tuo IDE su una dichiarazione e mantiene il suo layout quando rinomini le entità.
L'Observer viene eseguito sulla tua macchina: non carica nulla e non ha bisogno di un UUID volatile. La guida completa è
[OBSERVER.md](OBSERVER.md).

![AdHoc Observer in funzione. A sinistra ci sono il file di descrizione MyProtocol.cs con le sue importazioni e il comando AdHocAgent .\MyProtocol.cs? con tre badge verdi: locale, nulla caricato, nessun UUID. Sotto, una nota: il browser riceve il modello analizzato, lo stesso pack Project che riceve il generatore. Una doppia freccia blu con l'etichetta «WebSocket - pack AdHoc» unisce il comando a una finestra del browser su localhost:4321. Una freccia arancione dal file al browser dice «salva → ridisegna», e una freccia blu che torna al file dice «apri nel tuo IDE». Nella finestra c'è una barra laterale con un campo di ricerca, un albero comprimibile di host, pack e connessioni, e un pulsante Save Diagram. Un'area di disegno mostra gli host Vehicle e VehicleLegacy, generati in C#, e Fleet, generato in Java, come caselle che elencano i loro pack. Le connessioni Telemetry e TelemetryLegacy li uniscono. Un popup «clic destro su una connessione: la sua macchina a stati» mostra lo stato Start con un ciclo con l'etichetta «l: Position, Alarm». Un popup «clic sinistro su un pack: i suoi campi» elenca Position: double lat, double lon, float speed. C'è anche un adesivo giallo, «doppio clic sullo sfondo». Sotto ci sono tre richiami. Primo: salva il file, e il diagramma segue. La pagina chiede, AdHocAgent legge di nuovo i file e la pagina mostra gli errori di analisi. Secondo: salta al sorgente. Il tuo IDE si apre alla riga e al carattere, impostati da show_code_exe e show_code_args. Terzo, con l'icona di una cartella: la cartella di output conserva il layout e gli adesivi, indicizzati per numeri di entità, quindi le ridenominazioni mantengono il layout.](docs/img/readme-observer.it-IT.svg)

<details>
<summary>Uno screenshot di AdHoc Observer</summary>

![Screenshot di AdHoc Observer in un browser su localhost:4321. Mostra una descrizione minima: gli host Server, generato in TypeScript, e Client, generato in Java, disegnati come caselle unite dalla loro connessione, di nome Channel. Ogni host elenca i pack PacketToClient, PacketToServer e SharedPack. Le frecce mostrano se l'host invia il pack, lo riceve o entrambe le cose, con le annotazioni «transmittable», «receivable» e «transmittable and receivable». Un pannello a destra elenca i pack.](https://github.com/AdHoc-Protocol/AdHoc-protocol/assets/29354319/acc420a1-b2bf-4579-9ee6-5336ad155d4f)

</details>

<a id="roles-and-rights-who-may-use-a-pack-an-actor-an-rpc"></a>
### Ruoli e diritti: chi può usare un pack, un attore, una RPC

Una famiglia di ruoli è un'enumerazione `[Role]`:

- `Editor = Viewer` è superiore a `Viewer`.
- `Auditor = Viewer - Editor` non viene mai concesso insieme a `Editor`.
- `Writers = Editor | Admin` è un insieme con nome.

Scrivi i diritti in due punti:

- sui ruoli: `[Can<Pack Set>]`,
- su ciò che i diritti proteggono: `[Role(Staff.Editor)]` su un pack, un Pack Set, un attore o un metodo RPC.

AdHocAgent scrive la matrice dei diritti nelle tabelle dei numeri. Il codice generato verifica un pack con un solo AND, prima che il
pack venga analizzato e prima che venga inviato. Ogni rifiuto va al gestore dei fallimenti:

- Un pack ricevuto che i ruoli non permettono reimposta la connessione.
- Un invio che i ruoli non permettono non avviene, e `send` restituisce false.

Una descrizione che estende un'altra descrizione modifica i ruoli con `[Modify<Staff>]`. Ogni host può sostituire qualsiasi verifica
in un punto di inserimento.

→ Ricetta: [R23](#r23-roles-and-rights-who-may-use-what-on-one-host) · MANUAL: [Ruoli e diritti](MANUAL.it-IT.md#roles-and-rights)

<a id="network-configurations-every-way-in-chosen-per-connection"></a>
### Configurazioni di rete: ogni via d'accesso, scelta per connessione

Una connessione può funzionare su:

- **Trasporti:** TCP, WebSocket e UDP.
- **Crittografia:**
  - TLS 1.3 sul client e sul server,
  - Noise NK, IK, XX e KK, con la chiave comprovata del peer,
  - un pack sigillato e firmato in modo autonomo.

  TLS, i frame WebSocket e Noise lavorano sul posto nel buffer del socket, senza copiare i dati.
- **Multiplex** sotto ognuno di essi.

Usa TLS per un lato che non è tuo, dove un'autorità di certificazione conferma il server. Usa Noise quando entrambe le estremità
sono tue e la chiave viene consegnata con il client. Noise non ha bisogno di certificati, e non c'è nulla da concordare quando la
connessione inizia.

Un server fa la scelta per ogni connessione, in base all'indirizzo da cui arriva la connessione. Di conseguenza, una porta serve i
client diretti con TLS e anche una CDN che ha terminato TLS da sola. [R24](#r24-one-server-reached-through-cloudflare-and-directly)
mostra le tre righe. Queste configurazioni sono le stesse in ogni linguaggio e sul filo, e un host che non crittografa non paga
nulla per la crittografia.

→ Ricetta: [R24](#r24-one-server-reached-through-cloudflare-and-directly) ·
MANUAL: [Configurazioni di rete](MANUAL.it-IT.md#network-configurations)

<a id="when-adhoc-is-not-the-right-tool"></a>
## Quando AdHoc non è lo strumento giusto

AdHoc è per sistemi con peer noti. Distribuisci tu questi peer e puoi elencarli, e il costo di ogni byte e di ogni buffer è
importante per te. Per altri sistemi, un design testuale a richiesta/risposta è spesso la scelta migliore. Se lo sai presto,
risparmi tempo.

![Dove AdHoc è adatto, come due schede affiancate. La scheda sinistra è «AdHoc è adatto», con un segno di spunta. I suoi elementi: peer che distribuisci e puoi elencare (servizi, dispositivi, app, console). Frequenze di messaggi elevate, dove i byte e la CPU sono importanti. Payload grandi o in tempo reale (file, contenuti multimediali, flussi). Conversazioni con fasi, con invii spontanei da entrambi i lati. Livelli intermedi che non devono leggere i dati, ma li instradano o li memorizzano senza lo schema. Un protocollo in più linguaggi (C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart, Python). La scheda destra è «il testo a richiesta/risposta è più adatto», con l'icona di una pagina. I suoi elementi: API pubbliche aperte, con client che non incontrerai mai. Peer che cambiano in modo indipendente, per sempre, senza limite alle loro generazioni. Traffico che le persone leggono a occhio, o che intermediari generici analizzano. Chiamate rare e piccole, dove i byte non sono importanti. Una striscia sotto le due schede: AdHoc mantiene le generazioni come host separati. Questo è corretto per una popolazione nota di peer, ma non per un ecosistema senza limiti.](docs/img/readme-fit.it-IT.svg)

<a id="where-adhoc-does-not-fit"></a>
### Dove AdHoc non è adatto

- **Ecosistemi aperti.** AdHoc non modifica un pack sul posto: se aggiungi un campo in qualsiasi posizione, ottieni un pack
  diverso. AdHoc mantiene una generazione congelata come host separato. Questo funziona per i dispositivi che hai consegnato e per i
  client che controlli. Non funziona per un'API pubblica con client che non incontrerai mai e senza limite alle loro generazioni.
- **Traffico letto a occhio.** Sul filo, un pack è il suo ID e i suoi campi per posizione, senza nomi, senza tag e senza lunghezza
  davanti. Senza la descrizione, un pacchetto catturato non ha significato, e un proxy generico non può esaminarlo.
- **Chiamate rare e piccole.** Alcuni sistemi fanno solo poche chiamate piccole al minuto. Per loro, la riduzione di byte, memoria
  e tempo di analisi è troppo piccola per giustificare una descrizione, un generatore e codice generato.

<a id="limits-of-adhoc-today"></a>
### Limiti attuali di AdHoc

| Limite | Cosa significa per te |
|:--|:--|
| **TypeScript avvia soltanto la connessione** | Un host TypeScript (ad esempio, una dashboard nel browser) non ha un lato server né un trasporto UDP, quindi apre sempre la connessione.<br>Gli altri linguaggi hanno porte in ascolto e UDP (Dart ha UDP solo su `dart:io`). |
| **Il generatore è un servizio cloud** | Per generare codice, ti servono una connessione di rete e un UUID volatile personale.<br>Queste operazioni vengono eseguite sul tuo computer: la verifica di una descrizione (`ADHOC_PARSE_ONLY=1`), il report di impatto e la ridistribuzione.<br>Su richiesta, lo stesso generatore è disponibile anche come dispositivo nella tua rete. |
| **L'ordine dei campi è il formato sul filo** | Se cambi l'ordine di due campi dello stesso tipo, o aggiungi un campo, il protocollo cambia. Allora devi rigenerare entrambe le estremità del pack e distribuirle insieme. |
| **`[ChaCha20]` nasconde, non autentica** | Se un testo cifrato viene modificato, il ricevitore non lo rileva.<br>Il trasporto crittografato autentica ogni record, ma separatamente su ogni connessione fisica. Di conseguenza, un cifrario da un'estremità all'altra attraverso un relay impedisce al relay di leggere i dati, ma non di modificarli.<br>Per l'integrità, scrivi `[Noise]` sulla connessione, o sulla connessione virtuale per un tunnel attraverso un relay. Funziona anche uno stadio MAC tuo. |
| **La consegna garantita ha un costo** | Il mittente conserva una copia di ogni pack a consegna garantita finché il ricevitore non la conferma: in memoria, poi sul disco, con un limite di 100 MB per impostazione predefinita.<br>La garanzia dura solo quanto la sessione del mittente. Se un mittente va in crash e perde il suo journal, il ricevitore deve risincronizzarsi. |
| **I gestori non devono bloccarsi** | I tuoi gestori vengono eseguiti sul ciclo di ricezione e sul ciclo di trasmissione. Un gestore che si blocca ferma tutta la sua direzione, e anche le altre connessioni che condividono i suoi thread. Affida i lavori lunghi a un altro thread. |
| **I relay non leggono mai** | Un relay generato inoltra byte che non può leggere. Un host intermedio che deve misurare, filtrare o transcodificare il contenuto deve consumare il flusso con il tuo codice. AdHoc non genera un host di questo tipo. |
| **Nessuno stadio integrato senza sistema operativo** | `[Zstd]`, `[ChaCha20]`, `[Envelope]` e `[Noise]` usano una libreria nativa che il runtime carica tramite il sistema operativo. Un host su un microcontrollore senza sistema operativo non può usarli.<br>Su un host di questo tipo, il tuo codice fornisce il trasporto. In Rust e C++, fornisce anche l'allocatore di memoria. Un orologio è necessario solo per i timeout e le scadenze. |

Per i vantaggi e gli svantaggi dei pack binari e dei payload testuali, vedi
[Perché un protocollo binario e non HTTP](#why-a-binary-protocol-not-http).

→ MANUAL: [Quando conviene separare le generazioni](MANUAL.it-IT.md#when-separate-generations-fit) ·
[Linguaggi di destinazione di AdHoc](MANUAL.it-IT.md#target-languages-of-adhoc) · [Connessioni UDP](MANUAL.it-IT.md#udp-connections) ·
[L'ordine dei campi fa parte del formato sul filo](MANUAL.it-IT.md#the-order-of-fields-is-part-of-the-wire-format) ·
[Stadi integrati - Zstd, ChaCha20, Envelope e Noise](MANUAL.it-IT.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[Consegna garantita](MANUAL.it-IT.md#guaranteed-delivery) ·
[Thread: il ciclo di ricezione e il ciclo di trasmissione](MANUAL.it-IT.md#threads-the-receive-loop-and-the-transmit-loop) ·
[Scegliere cosa fa il livello intermedio](MANUAL.it-IT.md#choosing-what-the-middle-tier-does)

<a id="learn-more"></a>
## Altre informazioni

<a id="manualmd-part-by-part"></a>
### MANUAL.md, parte per parte

[MANUAL.md](MANUAL.it-IT.md) è il manuale completo per gli sviluppatori. Spiega:

- come scrivere una descrizione,
- cosa crea il generatore a partire da essa,
- come funziona il codice generato in fase di esecuzione.

Usa lo stesso modello e la stessa pipeline di questa pagina.

![Una mappa di MANUAL.md. In alto c'è la pipeline, come sei caselle da sinistra a destra: descrizione, AdHocAgent, generatore, codice per host, distribuzione, runtime. Ogni casella ha i numeri dei capitoli che la spiegano. Descrizione: 2 e 22. AdHocAgent: 23. Generatore: 1 e 23. Codice per host: 9. Distribuzione: 24. Runtime: 1, 12 e 26. Sotto c'è il modello, come una pila di fasce dal progetto fino ai byte. Ogni fascia ha i suoi capitoli. Progetto: 2 file di descrizione, 19 tabelle dei numeri, 20 evoluzione, 21 riutilizzo. Host: 9 host, linguaggi. Connessione: 10 connessioni, 13 sessioni e UDP, 17 connessioni virtuali, 18 multiplexing. Attore, stato, ramo: 11 attori, stati, rami, 12 tipi di attore, 25 ruoli e diritti. Pack: 3 pack, 7 costruire pack, 8 Pack Set, 16 trim. Campo: 4 campi e tipi, 5 costanti ed enumerazioni. Byte: 6 dai valori ai byte, 14 flussi, 15 catene di trasformazione, 27 crittografia. A destra c'è un pannello «inizia da qui». Mostra 1 Come funziona AdHoc e una freccia verso Primi passi, una guida separata, e poi la parte che ti serve. Come riferimento, mostra 22 Attributi (il catalogo), 1 Glossario dei termini AdHoc e 23 ogni opzione di AdHocAgent.](docs/img/readme-manual-map.it-IT.svg)

| Parte | Capitoli | Leggila per |
|:--|:--|:--|
| **I. Orientamento** | [Come funziona AdHoc](MANUAL.it-IT.md#how-adhoc-works) · [Primi passi](GETTING_STARTED.it-IT.md) · [Il file di descrizione](MANUAL.it-IT.md#the-description-file) | la pipeline, il modello, il runtime con un buffer per direzione, la prima esecuzione, un [glossario](MANUAL.it-IT.md#glossary-of-adhoc-terms) |
| **II. Dati** | [Pack](MANUAL.it-IT.md#packs) · [Campi e tipi](MANUAL.it-IT.md#fields-and-types) · [Costanti ed enumerazioni](MANUAL.it-IT.md#constants-and-enums) · [Come i valori diventano byte](MANUAL.it-IT.md#how-values-become-bytes) | cosa può trasportare un pack, e i byte esatti sul filo |
| **III. Composizione dei dati** | [Costruire pack da altri pack](MANUAL.it-IT.md#building-packs-from-packs) · [Pack Set](MANUAL.it-IT.md#pack-sets) | campi condivisi, intestazioni, selezione dei pack per nome, tag e ambito |
| **IV. Host** | [Host, linguaggi, codice generato](MANUAL.it-IT.md#hosts-languages-generated-code) | linguaggi, e oggetti generati o le tue strutture |
| **V. Conversazioni** | [Connessioni](MANUAL.it-IT.md#connections) · [Attori, stati, rami](MANUAL.it-IT.md#actors-states-branches) · [Tipi di attore e l'attore in fase di esecuzione](MANUAL.it-IT.md#actor-kinds-and-the-actor-at-runtime) | macchine a stati, RPC, timer, gruppi, thread |
| **VI. Consegna e trasporto** | [Sessioni, consegna garantita, UDP](MANUAL.it-IT.md#sessions-guaranteed-delivery-udp) · [Flussi](MANUAL.it-IT.md#streams) · [Catene di trasformazione](MANUAL.it-IT.md#transform-chains) · [Trim](MANUAL.it-IT.md#trims) · [Connessioni virtuali e relay](MANUAL.it-IT.md#virtual-connections-and-relays) · [Multiplexing](MANUAL.it-IT.md#multiplexing) | consegna attraverso socket persi, payload di qualsiasi dimensione, compressione e crittografia, archivi, relay, porte condivise |
| **VII. Identità, evoluzione, riutilizzo** | [Tabelle dei numeri](MANUAL.it-IT.md#numbers-tables) · [Evoluzione di un protocollo](MANUAL.it-IT.md#evolving-a-protocol) · [Riutilizzo delle descrizioni](MANUAL.it-IT.md#reusing-descriptions) | identità, generazioni, il report di impatto, estensione dei progetti |
| **VIII. Riferimento e strumenti** | [Attributi](MANUAL.it-IT.md#attributes) · [AdHocAgent](MANUAL.it-IT.md#adhocagent) · [Distribuzione e smart merge](MANUAL.it-IT.md#deployment-and-smart-merge) | ogni attributo, ogni comando e opzione, distribuzione |
| **IX. Controllo di accesso** | [Ruoli e diritti](MANUAL.it-IT.md#roles-and-rights) | i ruoli, i loro diritti, i modificatori, la matrice dei diritti, le verifiche generate |
| **X. Rete** | [Configurazioni di rete](MANUAL.it-IT.md#network-configurations) · [Crittografia e autenticazione](MANUAL.it-IT.md#encryption-and-authentication) | trasporti, impostazione della connessione, crittografia e autenticazione |

**AI.md, per gli assistenti IA.** [AI.md](AI.md) contiene i fatti di MANUAL.md in forma compatta per i modelli di IA. Se usi un
assistente IA con AdHoc, digli di leggere AI.md. Il suo indice permette all'assistente di leggere solo le sezioni che gli servono.

<a id="code-releases-and-forums"></a>
### Codice, release e forum

- [`AdhocProtocol.cs`](AdhocProtocol.cs): il protocollo di AdHoc stesso, come descrizione AdHoc. Contiene la connessione di
  AdHocAgent al generatore e le altre connessioni di AdHocAgent. È una descrizione reale e completa che puoi leggere.
- [`src/Meta.cs`](src/Meta.cs): il vocabolario di una descrizione. Contiene tutte le interfacce e gli attributi che puoi usare.
- [Release](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases): i download di AdHocAgent.
- [Sign-Up Discussion](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up): ottieni qui il tuo UUID volatile personale.
- [Convertitori verso il protocollo AdHoc](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol): convertono schemi in
  altri linguaggi in descrizioni AdHoc. L'elenco completo è [in Primi passi](#start-from-a-schema-you-already-have).
- Forum per domande e idee: [AdHocAgent e argomenti generali](https://github.com/AdHoc-Protocol/AdHoc-protocol/discussions) ·
  [Generatore TypeScript](https://github.com/AdHoc-Protocol/InTS/discussions) · [Generatore Java](https://github.com/AdHoc-Protocol/InJAVA/discussions) ·
  [Generatore C#](https://github.com/AdHoc-Protocol/InCS/discussions)
