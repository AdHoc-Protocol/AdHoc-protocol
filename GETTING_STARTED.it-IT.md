[English](GETTING_STARTED.md) | [简体中文](GETTING_STARTED.zh-CN.md) | [日本語](GETTING_STARTED.ja-JP.md) | [한국어](GETTING_STARTED.ko-KR.md) | [Deutsch](GETTING_STARTED.de-DE.md) | [Français](GETTING_STARTED.fr-FR.md) | [Español](GETTING_STARTED.es-ES.md) | Italiano · [README](README.it-IT.md) · [Manuale](MANUAL.it-IT.md)

<a id="getting-started-with-adhoc"></a>
# Primi passi con AdHoc

*Pipeline: **descrizione → AdHocAgent → generatore → cartella ricevuta → distribuzione**. Questa guida mostra la prima esecuzione di ogni passaggio.*

Questa guida inizia con una cartella vuota e termina con il codice generato nel tuo progetto. Svolgi queste attività:

- installare gli strumenti,
- ottenere l'accesso al generatore,
- ottenere il template,
- comporre il tuo protocollo,
- generare il codice,
- distribuire il codice.

Ogni passaggio rimanda al capitolo con le informazioni complete.

![I passaggi di questa guida che esegui o svolgi, disegnati a forma di U, con gli stessi numeri del testo. La riga superiore va da sinistra a destra. Passaggio 2: esegui AdHocAgent seguito dal tuo UUID volatile, e AdHocAgent conserva l'UUID come PersonalVolatileUUID in AdHocAgent.toml, accanto all'eseguibile. Passaggio 4: nella cartella del tuo progetto di descrizione, esegui AdHocAgent senza argomenti. AdHocAgent scrive lì il template MyProtocolDescription.cs, ma mai sopra un file con quel nome. Passaggio 5: componi il tuo protocollo quando modifichi quel file nel tuo IDE. Aggiungi i pack e i loro campi, gli host e i loro linguaggi, le connessioni, gli stati e i rami, e l'IDE verifica il C# mentre scrivi. Una freccia scende lungo il lato destro fino alla riga inferiore, che va da destra a sinistra. Passaggio 6: esegui AdHocAgent MyProtocolDescription.cs, con o senza la cartella del file. AdHocAgent aggiunge le tabelle dei numeri alla descrizione e riempie la cartella ricevuta MyProtocolDescription con .description e le cartelle degli host sotto InCS, InJAVA e InTS. Poi scrive MyProtocolDescription.md e si ferma. Una nota sotto questo passaggio dice che AdHocAgent riconosce un UUID dalla sua forma e considera tutti gli altri argomenti come file. Se un file manca, AdHocAgent te lo segnala. Passaggio 7: nel file .md, aggiungi una route verso /D:/Projects/server/protocol/ e il segno di divieto per gli host che non usi. Poi il comando AdHocAgent MyProtocolDescription.md copia gen, lib e LICENSE-GRANT.md dell'host in D:/Projects/server/protocol, una cartella solo per il codice generato.](docs/img/dev-02-first-run.it-IT.svg)

<a id="what-you-need-for-adhoc"></a>
## Cosa serve per AdHoc

| Cosa                          | Perché                                                                                 | Dove                                                                                                                                                               |
|:------------------------------|:---------------------------------------------------------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| .NET 10                       | AdHocAgent viene eseguito su .NET 10. L'SDK compila anche il tuo progetto di descrizione. | installa l'SDK di .NET 10                                                                                                                                          |
| un IDE C#                     | Verifica la descrizione mentre scrivi: sintassi, tipi, riferimenti al vocabolario AdHoc. | [Rider](https://www.jetbrains.com/rider/), [Visual Studio Code](https://code.visualstudio.com/), [Visual Studio](https://visualstudio.microsoft.com/vs/community/) |
| AdHocAgent                    | l'utilità da riga di comando che verifica, carica, riceve e distribuisce               | [release](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)                                                                                               |
| `Meta.cs` o `AdHocAgent.dll`  | il vocabolario AdHoc per il tuo IDE (`Host`, `Connects<L, R>`, gli attributi)          | [`Meta.cs`](https://github.com/AdHoc-Protocol/AdHoc-protocol/blob/main/src/Meta.cs), oppure l'`AdHocAgent.dll` della release                                       |
| un UUID volatile personale    | Dà ad AdHocAgent l'accesso al generatore, che è un servizio cloud.                     | la registrazione qui sotto                                                                                                                                         |

> [!NOTE]
> Su richiesta, lo stesso generatore è disponibile anche come dispositivo nella tua rete. Con questo dispositivo, le tue
> descrizioni e il codice generato restano nella tua rete. Per richiedere il dispositivo, apri una issue nel repository privato
> che ottieni nel [Passaggio 2](#step-2-get-your-personal-volatile-uuid).

<a id="step-1-install-net-and-adhocagent"></a>
## Passaggio 1: installa .NET e AdHocAgent

1. Installa l'SDK di .NET 10.
2. Ottieni AdHocAgent. Usa uno di questi tre metodi:
   
   - installalo con un solo comando,
   - scarica una build pronta,
   - compilalo tu stesso.
   
   **Installa con un solo comando.** Su Linux e macOS, esegui:
   
   ```shell
   curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash
   ```
   
   Su Windows, esegui in PowerShell:
   
   ```powershell
   irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex
   ```
   
   Lo script esegue questi passaggi:
   
   - Seleziona dall'ultima release la build per il tuo sistema e la tua CPU.
   - Verifica la build con il file `SHA256SUMS.txt` della release.
   - Aggiunge il comando `AdHocAgent` al tuo PATH.
   
   Su Linux e macOS, l'agente va in `~/.local/share/adhoc-agent` e il comando va in `~/.local/bin`. Su Windows, entrambi
   vanno in `%LOCALAPPDATA%\Programs\AdHocAgent`. Per aggiornare AdHocAgent, esegui di nuovo lo stesso comando.
   
   AdHocAgent conserva il suo file di configurazione, `AdHocAgent.toml`, accanto al suo eseguibile. Il file compare quando
   AdHocAgent memorizza il tuo UUID volatile personale. Un aggiornamento non modifica questo file, quindi il tuo UUID volatile resta.
   
   Per modificare ciò che fa lo script, imposta queste variabili d'ambiente prima di eseguirlo:
   
   | Variabile                | Cosa modifica                                                       |
   |:-------------------------|:--------------------------------------------------------------------|
   | `ADHOC_VERSION`          | la release da installare, ad esempio `v1.2.3` (per impostazione predefinita, l'ultima release) |
   | `ADHOC_INSTALL_DIR`      | la cartella dell'agente                                             |
   | `ADHOC_BIN_DIR`          | Linux e macOS: la cartella del comando `AdHocAgent`                 |
   | `ADHOC_DOWNLOAD_URL`     | un mirror che contiene i file della release                         |
   | `ADHOC_NO_MODIFY_PATH=1` | Windows: non modificare PATH                                        |
   
   **Scarica una build pronta.** La [pagina delle release](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases) contiene
   l'ultima versione come archivio per ogni sistema e CPU: `AdHocAgent-<win|linux|osx>-<x64|arm64>.zip`, con il file
   `SHA256SUMS.txt` accanto agli archivi. Estrai l'archivio in una cartella separata ed esegui `AdHocAgent` da quella cartella.
   
   **Compilalo tu stesso.** Il repository contiene tutto ciò che serve alla build. Esegui:
   
   ```shell
   git clone https://github.com/AdHoc-Protocol/AdHoc-protocol
   cd AdHoc-protocol
   dotnet publish AdHocAgent.csproj -c Release --use-current-runtime --self-contained false -o publish
   ```
   
   La build mette l'agente nella cartella `publish`. A ogni tag di versione, il flusso di lavoro del repository esegue la stessa
   build per ogni sistema e mette i risultati nella pagina delle release.
3. Se non hai un IDE C#, installane uno.

<a id="step-2-get-your-personal-volatile-uuid"></a>
## Passaggio 2: ottieni il tuo UUID volatile personale

Il generatore viene eseguito su un server. AdHocAgent ti identifica presso questo server con un UUID volatile personale invece
di un nome utente e una password. Un UUID volatile non richiede un accesso interattivo, quindi AdHocAgent può essere eseguito
anche in una pipeline di build in cui non è presente nessuna persona.

1. Accedi a GitHub.
2. Pubblica un messaggio nella [discussione Sign-Up](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up).
3. Attendi 2-3 minuti.

   Il tuo post scompare, e un invito al tuo repository privato nell'organizzazione AdHoc-Protocol arriva all'indirizzo email
   del tuo account GitHub.
4. Accetta l'invito.

   Il repository si apre e mostra il tuo UUID volatile.
5. Esegui AdHocAgent una volta con l'UUID volatile:
   
   ```shell
   AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f
   ```

AdHocAgent memorizza l'UUID come `PersonalVolatileUUID` in `AdHocAgent.toml`. L'UUID è *volatile*: il server può sostituirlo
durante una generazione, e AdHocAgent salva poi il nuovo UUID nello stesso file. Conserva quel file. Se il server non accetta un
UUID volatile, vedi [AdHocAgent](MANUAL.it-IT.md#adhocagent).

<a id="step-3-create-the-description-project"></a>
## Passaggio 3: crea il progetto di descrizione

Una descrizione è un file sorgente C#, e il tuo IDE la verifica solo all'interno di un progetto C# che conosce il vocabolario
AdHoc. Non esegui mai questo progetto: esiste solo per l'IDE.

1. Nel tuo IDE, crea un progetto C#. Una libreria di classi è sufficiente.
2. Con gli strumenti ordinari del tuo IDE, aggiungi il vocabolario al progetto in uno di questi due modi:
	- aggiungi [`Meta.cs`](https://github.com/AdHoc-Protocol/AdHoc-protocol/blob/main/src/Meta.cs) al progetto come file esistente
	  (o come collegamento alla posizione in cui lo conservi),
	- aggiungi un riferimento all'`AdHocAgent.dll` fornito con AdHocAgent.

<details>
<summary>Lo stesso nel file di progetto (per script e strumenti di IA)</summary>

Con un collegamento a `Meta.cs` in una cartella accanto al progetto:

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

Con un riferimento ad `AdHocAgent.dll`:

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

Il vocabolario usa attributi generici, ad esempio `[l____________<PACKS>]`, che richiedono C# 11 o successivo. Un progetto per
.NET 7 o successivo ha già C# 11 o successivo.

> [!IMPORTANT]
> Passa ad AdHocAgent solo i tuoi file di descrizione. Non passargli mai `Meta.cs` o un `.csproj` che compila `Meta.cs`.
> AdHocAgent contiene già il vocabolario e compila ogni file che riceve come parte della descrizione. Se riceve `Meta.cs`,
> verifica `Meta.cs` come parte della descrizione, e l'esecuzione si ferma con un errore sui nomi in `Meta.cs`.

<a id="step-4-get-the-template"></a>
## Passaggio 4: ottieni il template

Nella cartella del tuo progetto di descrizione, esegui AdHocAgent senza argomenti:

```shell
AdHocAgent
```

AdHocAgent esegue questi passaggi:

1. Mostra il suo testo di aiuto.
2. Scrive il template `MyProtocolDescription.cs` nella cartella corrente.
3. Attende il tasto Invio.

Se esiste già un file con quel nome, AdHocAgent lo mantiene e non scrive il template. Un progetto in stile SDK include tutti i
file `.cs` della sua cartella, quindi l'IDE vede subito il nuovo file.

Il template è la prima descrizione standard, e supera le verifiche di AdHocAgent senza modifiche. Questo è il suo codice, con
commenti più brevi che nel template:

```csharp
using org.unirail.Meta; // il vocabolario AdHoc

namespace com.my.company // obbligatorio
{
    public interface MyProject // il progetto
    {
        enum Mood : byte { Calm, Happy, Angry } // un'enumerazione: 2 bit sul filo

        class Style // un Value Pack: 8 bit, conservato come un solo intero
        {
            Mood                 mood;
            bool                 bold;
            bool                 italic;
            [MinMax(0, 15)] byte color;  // 4 bit
        }

        class Message // dichiarato nel progetto: comune a tutti gli host
        {
            public const int MAX_TEXT = 1000;

            string?                author; // facoltativo
            [D(+MAX_TEXT)] string  text;   // al massimo MAX_TEXT caratteri
            Style                  style;  // un Value Pack come campo
            long                   time;
        }

        /// <see cref="InCS"/>   C#: codice concreto
        /// <see cref="InJAVA"/> Java: codice concreto
        /// <see cref="InTS"/>-  TypeScript: codice astratto
        struct Server : Host // un host
        {
            public class Welcome
            {
                [D(100)] Message[,,] recent; // fino a 100 messaggi
            }

            public class Refused
            {
                string reason;
            }

            public class Online // un Value Pack inviato da solo
            {
                [MinMax(0, 10_000)] ushort people; // un intervallo dichiarato: 14 bit
                [MinMax(0, 10_000)] ushort typing;
            }

            public class Accepted { }

            public class History
            {
                [D(100)] Message[,,] older;
            }
        }

        /// <see cref="InTS"/>   TypeScript: codice concreto
        /// <see cref="InCS"/>-  C#: codice astratto
        /// <see cref="InJAVA"/> Java: codice concreto
        struct Client : Host // un host
        {
            public class SignIn
            {
                [D(+32)] string name;
                string?         password;
            }

            public class SignOut{ } // un pack vuoto

            public class FileOffer
            {
                [D(+255)]                      string name;
                [MinMax(1, FileData.MAX_SIZE)] int    size;
            }

            public class FileData
            {
                public const int MAX_SIZE = 1_000_000;

                [D(MAX_SIZE)] Binary[,] bytes; // byte grezzi
            }

            public class HistoryRequest
            {
                long before;
            }
        }

        // La connessione: Client è l'host sinistro, Server l'host destro.
        interface Chat : Connects<Client, Server>
        {
            // Actor0: gli stati scritti direttamente nella connessione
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

            interface Upload : Actor // un attore con nome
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

            // un metodo RPC
            (L____________, Server.History) history(Client.HistoryRequest request);
        }
    }
}
```

Il template è una piccola chat:

- Un `Client` accede.
- Il `Server` lo accoglie con i messaggi recenti, oppure lo rifiuta.
- Poi i due host conversano finché il `Client` non esce.
- In parallelo alla chat, sulla stessa connessione, il `Client` carica file (diversi contemporaneamente) e chiede i messaggi
  più vecchi.

Le parti del template funzionano così:

- `using org.unirail.Meta;` aggiunge il vocabolario. Il namespace è necessario: AdHocAgent non accetta un progetto fuori da un
  namespace. Il progetto è l'interfaccia di primo livello `MyProject`. Vedi [Il file di descrizione](MANUAL.it-IT.md#the-description-file).
- `Message`, `Style` e l'enumerazione `Mood` sono dichiarati nel progetto, quindi tutti gli host possono usarli. Ciascuno degli
  altri pack è dichiarato in un host e appartiene a quell'host. `SignOut` e `Accepted` sono pack vuoti: non hanno campi.
  `FileOffer` prende il limite del suo `size` dalla costante `FileData.MAX_SIZE`. Vedi [Pack](MANUAL.it-IT.md#packs),
  [Campi e tipi](MANUAL.it-IT.md#fields-and-types) e [Costanti ed enumerazioni](MANUAL.it-IT.md#constants-and-enums).
- `Style` è un Value Pack (pack valore): tutti i suoi campi insieme stanno in 64 bit (qui, 8 bit). Per questo motivo, il codice
  generato lo conserva come un solo intero, senza oggetto. Non lo contrassegni come Value Pack, perché il generatore lo
  riconosce dai suoi campi. Anche `Online` è un Value Pack, e viene inviato da solo: il suo ID di trasmissione e 4 byte. Vedi
  [Value Pack](MANUAL.it-IT.md#value-packs).
- `Server` e `Client` sono host. Ogni riga di commento di documentazione indica un linguaggio con un marcatore. Un `-` subito
  dopo il marcatore dà codice *astratto* in quel linguaggio, e senza di esso il codice è *concreto*. Di conseguenza:
  - `Server` riceve TypeScript astratto, C# concreto e Java concreto,
  - `Client` riceve TypeScript concreto, C# astratto e Java concreto.
  
  I pack concreti sono classi che contengono i loro valori. I pack astratti sono interfacce che i tuoi tipi implementano.
  Vedi [Host, linguaggi, codice generato](MANUAL.it-IT.md#hosts-languages-generated-code).
- `Chat` connette `Client`, il suo host sinistro, con `Server`, il suo host destro. Vedi [Connessioni](MANUAL.it-IT.md#connections).
- `Start`, `Answer` e `Talk` sono gli stati della conversazione. In un attributo di ramo, `l` è l'host sinistro e `r` è l'host
  destro:
  - Una lettera maiuscola porta la conversazione allo stato che il ramo nomina per primo. Ad esempio, `SignIn` la porta da
    `Start` ad `Answer`, e `Close` termina la connessione.
  - Una lettera minuscola mantiene la conversazione nello stesso stato. In `Talk`, entrambi i lati inviano `Message` un numero
    qualsiasi di volte.
  
  Il lato con la lettera maiuscola guida lo stato: solo questo lato porta la conversazione in un altro stato.
  `[ReceiveTimeout(10)]` su `Answer` significa che il `Client` attende la risposta al massimo 10 secondi. Se in questo tempo
  non arriva nessuna risposta, la connessione si chiude. Vedi [Attori, stati, rami](MANUAL.it-IT.md#actors-states-branches) e [Connessioni](MANUAL.it-IT.md#connections).
- Questi tre stati appartengono ad `Actor0`, la conversazione della connessione stessa, che inizia nello stato dichiarato per
  primo. `Upload` è un attore con nome: una conversazione separata in parallelo con `Actor0`. Una connessione può eseguire fino
  a 4 attori `Upload` contemporaneamente. Il `Client` guida `Start` e `Sending`, e il `Server` guida `Offered`. `End` termina
  solo questo caricamento, ma `Close` termina l'intera connessione.
- `history` è un metodo RPC: una richiesta e una risposta. Il generatore ne fa anche un attore, `Call → Reply → End`.
  Gli attori con nome e i metodi RPC non attendono l'accesso in `Actor0`. Per tenerli chiusi fino all'accesso, mettili sotto
  un ruolo. Vedi [Tipi di attore e l'attore in fase di esecuzione](MANUAL.it-IT.md#actor-kinds-and-the-actor-at-runtime) e
  [Ruoli e diritti](MANUAL.it-IT.md#roles-and-rights).

I commenti nel template spiegano anche come vedere tutto questo come diagramma: `AdHocAgent MyProtocolDescription.cs?` avvia
l'[Observer](OBSERVER.md) su `http://localhost:4321/`.

<a id="step-5-compose-your-protocol"></a>
## Passaggio 5: componi il tuo protocollo

Il template è un punto di partenza. Per comporre il tuo protocollo, modifica `MyProtocolDescription.cs` nel tuo IDE:

1. Cambia i nomi del progetto e del namespace.
2. Dichiara i pack che i tuoi programmi si inviano a vicenda, e i loro campi.
3. Dichiara gli host e i linguaggi di ogni host.
4. Dichiara le connessioni, con i loro stati e rami.

L'IDE verifica il C# mentre scrivi: sintassi, tipi, riferimenti al vocabolario AdHoc. AdHocAgent verifica le regole AdHoc nel
passaggio successivo.

Come prima modifica, aggiungi un nuovo pack al `Client` ed elencalo nel ramo di `Talk`:

```csharp
struct Client : Host
{
    // SignIn e SignOut così come sono

    public class Typing                 // un nuovo pack dell'host Client
    {
        [MinMax(1, 100)] int room;      // un campo con un intervallo dichiarato
    }
}

// e nello stato Talk di Chat:
[l____________<(Message, Client.Typing)>]
```

Un pack che nessun ramo elenca non viene mai inviato da solo, quindi un nuovo pack ha effetto solo quando un ramo lo nomina.

Questa tabella mostra cosa puoi dichiarare e quale capitolo lo spiega:

| Dichiari                                 | Capitolo                                                                                                                                                                                                                           |
|:-----------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| pack, i loro campi e i tipi dei campi    | [Pack](MANUAL.it-IT.md#packs), [Campi e tipi](MANUAL.it-IT.md#fields-and-types)                                                                                                                                                    |
| costanti ed enumerazioni                 | [Costanti ed enumerazioni](MANUAL.it-IT.md#constants-and-enums)                                                                                                                                                                    |
| host e i loro linguaggi                  | [Host, linguaggi, codice generato](MANUAL.it-IT.md#hosts-languages-generated-code)                                                                                                                                                 |
| connessioni, attori, stati, rami         | [Connessioni](MANUAL.it-IT.md#connections), [Attori, stati, rami](MANUAL.it-IT.md#actors-states-branches)                                                                                                                          |
| sessioni, flussi, tunnel, porte condivise | [Sessioni, consegna garantita, UDP](MANUAL.it-IT.md#sessions-guaranteed-delivery-udp), [Flussi](MANUAL.it-IT.md#streams), [Connessioni virtuali e relay](MANUAL.it-IT.md#virtual-connections-and-relays), [Multiplexing](MANUAL.it-IT.md#multiplexing) |

I passaggi successivi sono gli stessi per ogni descrizione. I loro esempi usano i nomi di file del template.

<a id="step-6-generate-the-first-code"></a>
## Passaggio 6: genera il primo codice

Esegui AdHocAgent con il file di descrizione. Puoi scrivere il file con la sua cartella o senza:

```shell
AdHocAgent MyProtocolDescription.cs
AdHocAgent .\MyProtocolDescription.cs        # lo stesso, con la cartella
```

Funziona anche un percorso completo.

AdHocAgent riconosce un UUID volatile dalla sua forma, ad esempio `100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`, che un nome di file
non ha mai. Se un file non esiste, il messaggio di AdHocAgent mostra il suo percorso completo.

L'esecuzione svolge questi passaggi:

1. AdHocAgent compila la descrizione e la verifica. Se trova un errore, l'esecuzione si ferma, e il messaggio mostra il file,
   la riga e cosa correggere. AdHocAgent non invia nulla finché la descrizione non supera la verifica.
2. AdHocAgent scrive le tabelle dei numeri nel tuo file di descrizione. Queste tabelle contengono i numeri di identità dei pack,
   degli host, delle connessioni, degli attori e degli stati. AdHocAgent scrive anche brevi segni `/*…*/` dopo i rami. Per il
   template, il tuo file ora inizia così (il numero del progetto stesso è diverso per ogni progetto):
   
   ```csharp
   namespace com.my.company // obbligatorio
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
       public interface MyProject // il progetto
   ```
   
   I rami ora hanno la forma `[l____________<Message>/*Ā*/]`. La colonna decimale è l'ID di trasmissione di ogni pack. `Mood`
   e `Style` non hanno un ID di trasmissione, perché non vengono mai inviati da soli. Questi numeri identificano le tue entità,
   quindi tieni il file modificato sotto controllo di versione e non modificare mai i numeri o i segni. Vedi
   [Tabelle dei numeri](MANUAL.it-IT.md#numbers-tables).
3. AdHocAgent carica il progetto e mostra l'avanzamento del generatore, che crea il codice sul server.
4. I file generati arrivano nella **cartella ricevuta** `MyProtocolDescription`, che ha il nome del file di descrizione.
   AdHocAgent crea questa cartella nella cartella di output: la cartella indicata dall'ultimo argomento, altrimenti la cartella
   corrente. All'inizio di ogni generazione, AdHocAgent elimina tutti i file nella cartella ricevuta, quindi non modificare mai
   i file in questa cartella.
5. Alla prima esecuzione, non esiste ancora un file di istruzioni di distribuzione. AdHocAgent scrive `MyProtocolDescription.md`
   accanto alla cartella ricevuta, te lo comunica e si ferma.

Per verificare una descrizione senza caricamento, e per tutti gli altri argomenti e opzioni, vedi [AdHocAgent](MANUAL.it-IT.md#adhocagent).

<a id="what-comes-back-from-the-generator"></a>
## Cosa restituisce il generatore

Per il template, la cartella di output ora contiene questi elementi principali:

```text
MyProtocolDescription.cs           la tua descrizione, con le sue tabelle dei numeri
MyProtocolDescription.md           le istruzioni di distribuzione, scritte alla prima esecuzione
MyProtocolDescription/             la cartella ricevuta
├─ .description/                   una copia dei file di descrizione di questa generazione
├─ InCS/
│  ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo.cs, Project.csproj
│  └─ Server/                      lo stesso per l'host Server
├─ InJAVA/
│  ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo/
│  └─ Server/
└─ InTS/
   ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo.ts, package.json, tsconfig.json
   └─ Server/
```

- `gen` è il codice generato dell'host.
- `lib` è la libreria di runtime AdHoc.
- `demo` è uno scheletro dell'host. Puoi usarlo come punto di partenza.

Per lo scopo di ogni parte, vedi [Cosa genera AdHoc per ogni host](MANUAL.it-IT.md#what-adhoc-generates-for-each-host).

<a id="step-7-deploy-the-first-code-into-your-project"></a>
## Passaggio 7: distribuisci il primo codice nel tuo progetto

1. Apri `MyProtocolDescription.md`.

   Il file elenca le cartelle dei linguaggi e, in ciascuna, le cartelle degli host. Il suo avvio rapido spiega come usare il file.
2. Per distribuire un host, scrivi una **route** alla fine della sua riga. Una route è un link Markdown a una cartella del tuo
   progetto.
3. Alla fine della riga di ogni host che non usi, metti `⛔`:

```markdown
- 📁[InCS](/D:/Work/MyProtocolDescription/InCS)
	- 📁[Client](/D:/Work/MyProtocolDescription/InCS/Client) ⛔
	- 📁[Server](/D:/Work/MyProtocolDescription/InCS/Server) [](/D:/Projects/server/protocol/)
```

4. Distribuisci i file che hai ricevuto:

```shell
AdHocAgent .\MyProtocolDescription.md
```

AdHocAgent mostra cosa farà. In due casi, chiede una `y` prima di scrivere qualsiasi cosa:

- l'elenco dei file ricevuti è cambiato,
- una destinazione contiene file che AdHocAgent eliminerà.

Poi le cartelle `gen` e `lib` e il file di licenza dell'host vanno in `D:\Projects\server\protocol\`.

5. Aggiungi `protocol/gen` e `protocol/lib` alle cartelle dei sorgenti della tua build.

Da questo momento, ogni generazione di questa descrizione viene distribuita con le stesse route.

> [!WARNING]
> Imposta la route di ogni host solo verso una cartella per il codice generato, ad esempio una cartella `protocol` accanto ai
> tuoi sorgenti. Non impostarla mai verso la radice di un progetto. Una cartella di destinazione appartiene al generatore. Se la
> distribuzione non scrive un file in questa cartella, AdHocAgent crea una copia di backup del file e poi lo elimina.

I servizi di AdHoc stesso usano questa struttura: ogni servizio ha una cartella `protocol` che contiene solo `gen`, `lib` e
`LICENSE-GRANT.md`. Per questi argomenti, vedi [Distribuzione e smart merge](MANUAL.it-IT.md#deployment-and-smart-merge):

- come distribuire anche una `demo` o i file di progetto,
- route con filtri,
- smart merge,
- backup.

<a id="where-to-go-next-with-adhoc"></a>
## Come proseguire con AdHoc

- Il file di descrizione (progetti, i costrutti C#, le regole per i nomi): [Il file di descrizione](MANUAL.it-IT.md#the-description-file).
- Dati (pack, campi e i loro tipi, costanti, i byte sul filo): [Pack](MANUAL.it-IT.md#packs),
  [Campi e tipi](MANUAL.it-IT.md#fields-and-types), [Costanti ed enumerazioni](MANUAL.it-IT.md#constants-and-enums),
  [Come i valori diventano byte](MANUAL.it-IT.md#how-values-become-bytes).
- Host e i loro linguaggi: [Host, linguaggi, codice generato](MANUAL.it-IT.md#hosts-languages-generated-code).
- Conversazioni (connessioni, attori, stati, rami): [Connessioni](MANUAL.it-IT.md#connections),
  [Attori, stati, rami](MANUAL.it-IT.md#actors-states-branches).
- Tutte le attività e le opzioni dell'utilità da riga di comando: [AdHocAgent](MANUAL.it-IT.md#adhocagent).
