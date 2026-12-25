[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja-JP.md) | [한국어](README.ko-KR.md) | [Deutsch](README.de-DE.md) | Français | [Español](README.es-ES.md) | [Italiano](README.it-IT.md) · [Manuel](MANUAL.fr-FR.md)

<a id="adhoc"></a>
# AdHoc

**Décrivez tout votre système dans un fichier C#. AdHoc génère le code réseau de vos projets dans les langages que vous sélectionnez.**

AdHoc est un générateur de code pour les protocoles binaires. Sa description déclare la couche réseau de tout un système, et pas
seulement les messages. La boutique ci-dessous a un client en TypeScript et en C#, un serveur en Java, une authentification, des
commandes qui ne doivent pas se perdre, et un ping.

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface Shop                                  // le projet : un système
    {
        /// <see cref="InTS"/>
        /// <see cref="InCS"/>
        struct Client : Host                               // un programme, généré en TypeScript et en C#
        {
            public class Login { string token; long session; } // session : 0 au début, puis celle de Welcome

            public class Order
            {
                long                  item;
                [MinMax(1, 100)] byte quantity;            // 100 valeurs : 7 bits sur le fil
                string                note;                // facultative, comme toute chaîne
            }
        }

        /// <see cref="InJAVA"/>
        struct Server : Host                               // un programme, généré en Java
        {
            public class Welcome  { long session; }        // l'ID à présenter après la perte du socket
            public class Accepted { long item; }
            public class Catalog  { [S(1_000_000_000), Zstd, ChaCha20] Stream photos; } // jusqu'à 1 GB, compressé, chiffré
        }

        class Ping { long stamp; }
        class Pong { long stamp; }

        [Resumable(30 * 60)]                               // un client perdu a 30 minutes pour revenir
        interface Link : Connects<Client, Server>          // la connexion : Client à gauche, Server à droite
        {
            [L____________<Shopping, Client.Login>]        // Start : le client s'authentifie ; les deux côtés passent à Shopping
            struct Start { }

            [l____________<Client.Order>]                  // Shopping : des commandes, en nombre quelconque ; l'état reste
            [____________r<(Server.Welcome, Server.Accepted, Server.Catalog)>] // le serveur accueille, confirme, envoie les photos
            struct Shopping { }

            (L____________, Pong) ping(Ping req);          // RPC : le client demande, le serveur répond

            interface Orders : Resumable<Client, Client.Order> { } // les commandes arrivent une fois et dans l'ordre, malgré les sockets perdus
        }
    }
}
```

Chaque classe de ce fichier est un **pack** (le terme AdHoc pour un message), et chaque `struct ... : Host` est un programme. À
partir de ce seul fichier, AdHoc génère :

- **Deux programmes, trois langages.** Vous obtenez `Client` en TypeScript et en C#, et `Server` en Java. Chaque programme reçoit
  les packs, le code qui les écrit et les lit, la connexion et sa conversation. AdHocAgent déploie le code dans vos projets et, à
  chaque nouvelle génération, il conserve dans les fichiers régénérés le code que vous avez écrit.
- **Une conversation qui ne peut pas se dérouler dans le désordre.** Les deux extrémités exécutent la même machine à états générée. Dans
  `Start`, seul le client peut envoyer, et il ne peut envoyer que `Login`. Si l'état courant n'autorise pas un pack, le pack est
  refusé avant son envoi.
- **Aucun nom de champ sur le fil.** Un `Order` sans note occupe 10 octets après son ID, sans noms de champs et sans étiquettes.
  `quantity` a 100 valeurs possibles, il utilise donc 7 bits. Une mesure de capteur occupe 162 octets sous forme de requête
  texte avec sa réponse, mais seulement 15 octets dans AdHoc ([Moins d'octets sur le fil](#fewer-bytes-on-the-wire)).
- **Un socket perdu qui ne perd aucune commande.** La session attend jusqu'à 30 minutes que le client se reconnecte et
  s'authentifie. Le gestionnaire `Login` du serveur appelle `reclaim`, et la conversation continue dans `Shopping`. Chaque
  `Order` parvient au serveur une seule fois et dans l'ordre, même une commande perdue en transit.
- **Aucun tableau d'octets pour le message entier.** Le code généré écrit chaque pack directement dans le tampon d'envoi du
  socket et le lit directement depuis le tampon de réception, une portion à la fois. Aucun côté n'alloue de mémoire pour un pack
  sérialisé entier, si bien qu'un tampon de 256 octets (la taille minimale) peut transporter un pack de n'importe quelle taille.
  `Catalog.photos` utilise les deux tampons fixes de la connexion pour envoyer jusqu'à 1 GB de votre source vers votre puits. En
  même temps, les commandes du client continuent d'aller dans l'autre sens.
- **Compressé et chiffré avec deux attributs.** `[Zstd, ChaCha20]` place deux étages sur les photos : Zstd compresse les octets,
  puis ChaCha20 les chiffre, portion par portion, pendant leur passage dans le tampon. Le récepteur exécute les deux étages dans
  l'ordre inverse. L'algorithme de chiffrement prend sa clé dans le trousseau de clés de la session, et votre code ajoute à
  l'avance la même clé des deux côtés. ChaCha20 seul n'authentifie pas les octets, donc pour des enregistrements authentifiés,
  placez `[Noise]` sur la connexion à la place de `[ChaCha20]`. Si vous placez `[Zstd]` sur un pack court comme `Order`, qui
  fait 787 octets au maximum, AdHocAgent retire l'étage de compression avec un avertissement. Pour un pack aussi court, la
  compression ne fait qu'ajouter un coût.
- **Des appels à côté de la conversation.** `ping` déclare une requête et sa réponse en une ligne. Chaque appel s'exécute comme
  un acteur distinct, si bien que de nombreux appels peuvent être en cours en même temps. Chaque `Pong` va au code qui a envoyé
  la requête.

La description déclare seulement ce que chaque côté envoie, et chaque côté reçoit ce que l'autre côté peut envoyer. Votre code
définit ce que signifie un pack reçu et ce qui démarre quand la conversation entre dans un état. AdHoc génère tout le code qui
déplace les octets.

Chacune de ces fonctionnalités ne demande qu'une ligne de plus dans la description :

- UDP avec des packs garantis,
- des relais qui ne peuvent pas lire ce qu'ils transportent,
- des magasins qui conservent des octets qu'ils n'analysent jamais,
- un seul port pour de nombreux services.

Voir [Le code que vous n'écrivez plus](#the-code-you-no-longer-write).

AdHocAgent vérifie les fichiers de description que vous fournissez et n'envoie rien tant que la description contient des
erreurs. Le générateur est un service cloud qui écrit le code de chaque programme dans chaque langage que la description
sélectionne pour ce programme. Les langages sont C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart et Python. Sur demande, vous
pouvez aussi obtenir le même générateur sous forme d'appareil de votre propre réseau. Vos descriptions et le code généré restent
alors dans votre réseau.

**Sur cette page :** [Par où commencer](#where-to-start) · [Prise en main](#getting-started) ·
[Ce que résout AdHoc](#what-adhoc-solves) · [Organisation d'AdHoc](#how-adhoc-is-organized) ·
[Pourquoi un protocole binaire et non HTTP](#why-a-binary-protocol-not-http) · [Des packs qui ne coûtent presque rien](#packs-that-cost-almost-nothing) ·
[Connexions virtuelles](#virtual-connections-through-hosts-that-cannot-read) · [Pourquoi générer le code à partir d'une description](#why-generate-code-from-a-description) ·
[Solutions prêtes à l'emploi](#ready-solutions) · [Fonctionnalités](#capabilities) · [Quand AdHoc n'est pas le bon outil](#when-adhoc-is-not-the-right-tool) ·
[En savoir plus](#learn-more)

**Le manuel complet :** [MANUAL.md](MANUAL.fr-FR.md). Il explique comment écrire une description, ce que le générateur crée à
partir de celle-ci et comment le code généré fonctionne à l'exécution.

<a id="where-to-start"></a>
## Par où commencer

*Quatre façons de commencer, selon votre expérience*

<details>
<summary>Vous débutez en programmation réseau</summary>

Vous décrivez ce que vos programmes s'envoient : des classes C# déclarent les packs, et des attributs déclarent qui envoie quoi
et quand. Vous n'écrivez jamais de boucle de socket, d'analyseur ou de code de reconnexion, seulement ce que votre programme fait
des données qu'il reçoit. [Prise en main](#getting-started), ci-dessous, vous mène d'un dossier vide au code généré en cinq
étapes. Ensuite, [Organisation d'AdHoc](#how-adhoc-is-organized) explique le résultat avec trois illustrations et parcourt la
boutique ci-dessus, ligne par ligne.

</details>

<details>
<summary>Vous avez déjà écrit du code réseau à la main</summary>

Vous connaissez les sérialiseurs pour chaque langage, le `switch` de répartition, les ID de requête, les files pour la
reconnexion et le renvoi, le découpage en fragments et le routeur devant le port. [Le code que vous n'écrivez plus](#the-code-you-no-longer-write)
montre la ligne qui remplace chaque partie.
[L'exécution](#the-runtime-generated-code-on-two-buffers-per-connection) montre comment le code généré s'exécute : deux tampons
fixes pour chaque connexion, et un événement à la fois dans chaque sens. [Pourquoi un protocole binaire et non HTTP](#why-a-binary-protocol-not-http)
compare les octets avec ceux d'un protocole texte. [Quand AdHoc n'est pas le bon outil](#when-adhoc-is-not-the-right-tool) indique
ce qu'AdHoc ne fait pas.

</details>

<details>
<summary>Vous écrivez des microprogrammes pour microcontrôleurs</summary>

Un hôte en C, C++ ou Rust s'exécute sur un microcontrôleur, même sans système d'exploitation. Il ne prend que le cœur de
sérialisation de la bibliothèque d'exécution, et la partie réseau reste à l'écart. Vous obtenez les packs, la conversation avec
ses états, ainsi que les rôles et les droits, sur votre propre UART, radio ou pile réseau. Un hôte reçoit du code uniquement pour
ce que sa description utilise : par exemple, un pack sans champ de chaîne n'a pas de code de chaînes.
[Hôtes sur microcontrôleurs](MANUAL.fr-FR.md#hosts-on-microcontrollers) explique les paramètres de build, votre propre transport
et la taille du code. [Liaisons série](#serial-links-framing-that-recovers-after-a-damaged-byte) montre le tramage qui se rétablit
après un octet endommagé.

</details>

<details>
<summary>Vous utilisez Protocol Buffers, Avro, OpenAPI ou un schéma similaire</summary>

N'écrivez pas vos messages une deuxième fois.
[Un convertisseur](#start-from-a-schema-you-already-have) transforme votre schéma en une description AdHoc qui vous sert de point
de départ. Il existe des convertisseurs pour ces formats : OpenAPI et Swagger, Protocol Buffers et gRPC, Thrift, Avro,
FlatBuffers, ASN.1, FIX, ROS 2, MAVLink, DSDL, CRSF/MSP, CAN DBC, Matter et LwM2M.

</details>

AdHoc n'étend pas ces formats, et ce n'est pas un format de plus du même genre. Un schéma de messages décrit seulement les
messages. Toutes les autres opérations sur un message, avant et après son encodage, restent dans votre code ou dans un autre
framework. Une description AdHoc déclare aussi ces opérations, et le générateur écrit leur code :

| | Un schéma de messages | Une description AdHoc |
|:--|:--|:--|
| **Ce qui est décrit** | les messages, et les appels qui les transportent | tout le système : les messages, les programmes et leurs langages, les connexions entre eux, la conversation sur chaque connexion, les règles de remise |
| **Ce qui est généré** | l'encodage de chaque message, et des stubs d'appel | la couche réseau de chaque programme : transport, répartition, machine à états de la conversation, sessions, remise garantie, flux, compression et chiffrement, relais, ports partagés.<br>AdHocAgent déploie ce code dans vos projets et conserve votre code. |
| **L'ordre des messages** | ne fait pas partie du schéma | une seule machine à états générée pour les deux extrémités. Un message hors de son tour est refusé avant son envoi. |
| **Une connexion perdue** | ne fait pas partie du schéma | la session attend, puis continue. Les packs que vous sélectionnez arrivent une seule fois et dans l'ordre. |
| **Sur le fil** | fixé par le format : champs avec étiquettes, texte, ou schéma que le lecteur doit avoir | uniquement les valeurs, chacune dans les bits dont sa plage déclarée a besoin |
| **Mémoire pour un message** | le message entier, sérialisé dans un tableau d'octets avant son envoi, et rassemblé en entier avant son décodage | aucune pour le message sérialisé. Un pack est écrit dans le tampon du socket et lu depuis ce tampon par portions, via un tampon qui peut ne faire que 256 octets. |
| **Une nouvelle version** | les messages changent sur place | une nouvelle génération est un nouvel hôte. L'ancien hôte conserve son protocole, et les deux hôtes peuvent utiliser un seul port. |

La ligne sur la mémoire est aussi importante que la ligne sur le fil. Avec Protocol Buffers et les formats similaires, un message
est deux fois en mémoire sur son parcours. Une copie est l'objet, et l'autre est le tableau d'octets entier dans lequel l'objet
est sérialisé ou à partir duquel il est analysé. Dans AdHoc, seul l'objet pack existe, et ses octets passent par le tampon du
socket une portion à la fois ([L'exécution](#the-runtime-generated-code-on-two-buffers-per-connection)). Si le pack lit depuis
[vos propres structures](#packs-without-implementation-straight-into-your-own-structures), il n'existe aucun objet pack.

Comme un schéma de messages ne déclare que les messages, un schéma converti n'est qu'un point de départ. Ses messages deviennent
des packs. Ensuite, vous ajoutez ce que le schéma source ne peut pas déclarer : les hôtes et leurs langages, les connexions, les
états de chaque conversation, les sessions et les chaînes de transformation.

La dernière ligne du tableau est aussi une limite : AdHoc ne modifie pas un pack sur place. Une nouvelle version est un nouvel
hôte, et cela ne fonctionne que pour des clients que vous connaissez. Si des clients que vous ne connaissez pas doivent continuer
à fonctionner pendant que les messages changent, voir
[Quand AdHoc n'est pas le bon outil](#when-adhoc-is-not-the-right-tool).

<a id="getting-started"></a>
## Prise en main

Ces cinq étapes vous mènent d'un dossier vide au code généré dans votre propre projet. Chaque étape renvoie aux étapes du guide
`GETTING_STARTED.md` qui l'expliquent en détail, et l'illustration utilise les numéros d'étapes de ce guide.

![Le premier lancement, sous forme de U d'étapes numérotées. La rangée du haut va de gauche à droite. Étape 2 : la commande AdHocAgent avec votre UUID volatil enregistre l'UUID comme PersonalVolatileUUID dans AdHocAgent.toml, à côté du fichier exécutable. Étape 4 : vous exécutez AdHocAgent sans argument dans le dossier de votre projet de description. Il écrit le modèle MyProtocolDescription.cs dans ce dossier, mais jamais par-dessus un fichier de ce nom. Étape 5 : vous composez votre protocole. Vous modifiez ce fichier dans votre IDE : les packs et leurs champs, les hôtes et leurs langages, les connexions, les états et les branches. L'IDE vérifie le C# pendant la saisie. Une flèche descend le long du côté droit vers la rangée du bas, qui va de droite à gauche. Étape 6 : AdHocAgent MyProtocolDescription.cs (avec ou sans le dossier du fichier) ajoute les tables de numéros à la description. Il remplit le dossier de réception MyProtocolDescription avec .description et avec les dossiers des hôtes dans InCS, InJAVA et InTS. Ensuite, il écrit MyProtocolDescription.md et s'arrête. Une note indique qu'AdHocAgent lit un argument qui a la forme d'un UUID comme un UUID, et tout autre argument comme un fichier. AdHocAgent signale un fichier manquant. Étape 7 : vous ajoutez une route vers {projects}/server/protocol/ et la marque d'interdiction pour les hôtes que vous n'utilisez pas. Ensuite, AdHocAgent MyProtocolDescription.md copie gen, lib et LICENSE-GRANT.md de l'hôte dans ce dossier. Ce dossier est réservé au code généré.](docs/img/dev-02-first-run.fr-FR.svg)

1. **Installer.** Installez le SDK .NET 10 et un IDE C#. Ensuite, installez AdHocAgent avec une seule commande :
   - sous Linux et macOS : `curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash`
   - sous Windows, dans PowerShell : `irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex`

   Vous pouvez aussi télécharger un build prêt à l'emploi depuis la [page des versions](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases),
   ou construire AdHocAgent à partir de ce dépôt.
   → [Étape 1](GETTING_STARTED.fr-FR.md#step-1-install-net-and-adhocagent)
2. **Obtenir votre UUID volatil personnel.** Publiez un message dans la
   [discussion Sign-Up](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up). Une invitation à votre dépôt
   privé arrive ensuite à votre adresse e-mail GitHub, et le dépôt affiche votre UUID volatil. Enregistrez l'UUID une seule fois :
   `AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`. → [Étape 2](GETTING_STARTED.fr-FR.md#step-2-get-your-personal-volatile-uuid)
3. **Créer le projet de description et obtenir le modèle.** Créez une bibliothèque de classes C# qui connaît le vocabulaire
   AdHoc. Pour cela, ajoutez [`Meta.cs`](src/Meta.cs) à la bibliothèque ou ajoutez une référence à `AdHocAgent.dll`. Votre IDE
   vérifie alors la description pendant la saisie. Dans le dossier du projet, exécutez `AdHocAgent` sans argument. Il écrit le
   modèle `MyProtocolDescription.cs`, mais jamais par-dessus un fichier de ce nom. Le modèle passe toutes les vérifications sans
   modification.
   → [Étape 3](GETTING_STARTED.fr-FR.md#step-3-create-the-description-project), [Étape 4](GETTING_STARTED.fr-FR.md#step-4-get-the-template)
4. **Composer votre protocole.** Déclarez les packs et leurs champs, les hôtes et leurs langages, ainsi que les connexions avec
   leurs états et leurs branches. L'IDE vérifie le C# pendant la saisie. AdHocAgent vérifie les règles AdHoc à l'étape suivante.
   → [Étape 5](GETTING_STARTED.fr-FR.md#step-5-compose-your-protocol)
5. **Générer et déployer.** Exécutez `AdHocAgent .\MyProtocolDescription.cs`. Il vérifie la description, ajoute les tables de
   numéros, téléverse la description et reçoit le code de chaque hôte. Lors de la première exécution, il écrit aussi le fichier
   d'instructions `MyProtocolDescription.md` et s'arrête. Dans ce fichier, ajoutez une route à la fin de la ligne de chaque hôte
   que vous utilisez. Une route est un lien Markdown vers un dossier de votre projet. Ajoutez `⛔` à la fin des lignes des autres
   hôtes :

   ```markdown
   - 📁[InCS](/{work}/MyProtocolDescription/InCS)
   	- 📁[Client](/{work}/MyProtocolDescription/InCS/Client) ⛔
   	- 📁[Server](/{work}/MyProtocolDescription/InCS/Server) [](/{projects}/server/protocol/)
   ```

   Ensuite, exécutez `AdHocAgent .\MyProtocolDescription.md`. AdHocAgent copie `gen`, `lib` et le fichier de licence de `Server`
   dans `{projects}\server\protocol\`. Ajoutez `protocol/gen` et `protocol/lib` aux dossiers sources de votre build. Après cela,
   chaque génération utilise les mêmes routes pour le déploiement. → [Étape 6](GETTING_STARTED.fr-FR.md#step-6-generate-the-first-code),
   [Étape 7](GETTING_STARTED.fr-FR.md#step-7-deploy-the-first-code-into-your-project)

> [!IMPORTANT]
> - Ne donnez à AdHocAgent que vos fichiers de description. Ne lui donnez pas `Meta.cs` : le vocabulaire est intégré à AdHocAgent.
> - Attribuez à chaque hôte une route vers un dossier qui ne contient que du code généré, par exemple un dossier `protocol` à côté
>   de vos sources.

<a id="start-from-a-schema-you-already-have"></a>
### Partir d'un schéma que vous avez déjà

Si un autre langage de schéma décrit déjà vos messages, partez d'un convertisseur. L'organisation AdHoc-Protocol propose des
[convertisseurs prêts à l'emploi](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol) qui transforment un tel schéma
en description AdHoc, et chaque convertisseur est un dépôt open source distinct. À l'étape 4, utilisez le résultat à la place du
modèle. Le résultat est un point de départ que vous améliorez à la main, pas un protocole terminé. Examinez ce que le
convertisseur a écrit, puis ajoutez ce que le schéma source ne peut pas déclarer, par exemple les hôtes et les langages, les
états de connexion, les sessions et les chaînes de transformation.

| Convertisseur | Lit | Où se trouvent ces schémas |
|:--|:--|:--|
| [OpenAPI-to-AdHoc](https://github.com/AdHoc-Protocol/OpenAPI-to-AdHoc) | documents OpenAPI 3.x et Swagger 2.0 | API REST |
| [Protobuf-to-AdHoc](https://github.com/AdHoc-Protocol/Protobuf-to-AdHoc) | Protocol Buffers `.proto` et services gRPC | services RPC |
| [Thrift-to-AdHoc](https://github.com/AdHoc-Protocol/Thrift-to-AdHoc) | IDL Apache Thrift | services, la pile Hadoop |
| [Avro-to-AdHoc](https://github.com/AdHoc-Protocol/Avro-to-AdHoc) | schémas et protocoles Apache Avro (`.avsc`, `.avpr`) | pipelines de données, Kafka |
| [FlatBuffers-to-AdHoc](https://github.com/AdHoc-Protocol/FlatBuffers-to-AdHoc) | schémas FlatBuffers (`.fbs`) | jeux, Apache Arrow |
| [ASN1-to-AdHoc](https://github.com/AdHoc-Protocol/ASN1-to-AdHoc) | modules ASN.1, opérations X.880 comprises | télécoms, PKI, X.500 |
| [FIX-to-AdHoc](https://github.com/AdHoc-Protocol/FIX-to-AdHoc) | schémas FIX SBE et dictionnaires QuickFIX | trading électronique |
| [ROS2-to-AdHoc](https://github.com/AdHoc-Protocol/ROS2-to-AdHoc) | interfaces ROS 2 `.msg`, `.srv` et `.action` | robotique |
| [MAVLink-to-AdHoc](https://github.com/AdHoc-Protocol/MAVLink-to-AdHoc) | XML de dialectes MAVLink | drones, piles logicielles de vol |
| [DSDL-to-AdHoc](https://github.com/AdHoc-Protocol/DSDL-to-AdHoc) | DSDL OpenCyphal et DroneCAN | bus de véhicules |
| [CRSF-MSP-to-AdHoc](https://github.com/AdHoc-Protocol/CRSF-MSP-to-AdHoc) | en-têtes de microprogramme CRSF et MSP | liaisons RC, contrôleurs de vol |
| [DBC-to-AdHoc](https://github.com/AdHoc-Protocol/DBC-to-AdHoc) | bases de données CAN de Vector (`.dbc`) | bus CAN automobiles |
| [Matter-to-AdHoc](https://github.com/AdHoc-Protocol/Matter-to-AdHoc) | XML de clusters Matter (CSA) | appareils de maison connectée |
| [LwM2M-to-AdHoc](https://github.com/AdHoc-Protocol/LwM2M-to-AdHoc) | XML d'objets OMA LwM2M | gestion d'appareils IoT |

Chaque convertisseur porte le sujet GitHub [`adhoc-converter`](https://github.com/topics/adhoc-converter).
→ MANUAL : [Descriptions issues d'autres langages de schéma](MANUAL.fr-FR.md#descriptions-from-other-schema-languages)

<a id="what-adhoc-solves"></a>
## Ce que résout AdHoc

*Le code dont un système en réseau a besoin en plus de sa propre logique, et les déclarations qui remplacent ce code*

La plus grande partie du code d'un système en réseau n'est pas de la logique métier, mais du code qui déplace des données :

- des sérialiseurs et des analyseurs dans chaque langage,
- un `switch` de répartition sur chaque connexion,
- des vérifications qu'un message peut arriver maintenant,
- la reconnexion et le rejeu,
- la retransmission sur les liaisons qui perdent des données,
- des routeurs devant les ports,
- des branches de version,
- des proxys qui analysent et encodent de nouveau,
- le découpage en fragments pour les charges utiles trop grandes pour la mémoire.

Les programmeurs écrivent tout ce code à la main, séparément de chaque côté et dans chaque langage, et seule leur discipline
maintient les côtés synchronisés. Dans AdHoc, vous déclarez ce dont vous avez besoin, et le générateur écrit ce code pour chaque
côté et chaque langage.

![La plomberie écrite à la main comparée aux déclarations AdHoc. À gauche se trouve une haute pile grise de onze blocs, avec le titre « Écrit à la main - par message, par côté, par langage ». Deux copies décalées se trouvent derrière la pile. La pile a un onglet pour chaque langage : C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart et Python. Les blocs, de haut en bas, sont les suivants. Un encodeur et un décodeur pour chaque message. Un switch de répartition et des indicateurs « ce message peut-il arriver maintenant ? ». Des ID de corrélation et une table des appels en attente. La reconnexion, la restauration de session et une file de renvoi. Des numéros de séquence, des accusés de réception et une fenêtre de retransmission. Le découpage en fragments et des fichiers temporaires pour les grosses charges utiles. Du code d'encapsulation pour la compression et le chiffrement. Un magasin qui déchiffre, décode et encode de nouveau. Un proxy qui analyse et détient les clés. Un routeur en façade, ou un port pour chaque service. Un champ de version avec des branches if (version >= 3). Une note sous la pile indique que tout cela est multiplié par les deux côtés de chaque connexion et maintenu synchronisé à la main. À droite se trouve une carte orange avec le titre « Déclaré une fois - une ligne dans la description ». Elle a une ligne pour chaque bloc, et une flèche relie chaque bloc à sa ligne. Les lignes sont les suivantes. class Order { [MinMax(1, 100)] byte quantity; }. [L____________<Shopping, Login>] struct Start { }. (L____________, Pong) ping(Ping req). [Resumable(30 * 60)] et Resumable<Client, Order>. [UDP<Samples>(10 * 60)]. [S(200_000)] Stream feed. [Zstd, ChaCha20]. [ToStream<FromCamera>] Snapshot snapshot. VirtuallyConnects<Operator, Fleet, Edge>. Multiplex<(Telemetry, TelemetryV2, Console)>. struct VehicleV2 : Host, une nouvelle génération. Une flèche va de la carte vers une bande jaune en bas. La bande indique : généré pour chaque hôte, dans chaque langage de cet hôte, avec les mêmes octets sur le fil. Votre code définit ce que signifie un pack et ce que démarre un état, dans des points d'injection que la fusion intelligente conserve.](docs/img/readme-hand-vs-declared.fr-FR.svg)

<a id="the-code-you-no-longer-write"></a>
### Le code que vous n'écrivez plus

| Ce dont le système a besoin | Écrit à la main | Déclaré dans AdHoc | Détails |
|:--|:--|:--|:--|
| **Des messages en octets, dans chaque langage** | un encodeur et un décodeur pour chaque message et chaque langage, maintenus synchronisés par des tests | `class Order { long item; [MinMax(1, 100)] byte quantity; }` : le code des deux extrémités, dans chaque langage de chaque hôte. `quantity` utilise 7 bits sur le fil. | [Octets conçus](#designed-bytes-encodings-that-follow-your-declarations) |
| **La répartition et l'ordre des messages** | un switch sur un champ de type, et des indicateurs que chaque gestionnaire vérifie, des deux côtés | `[L____________<Shopping, Login>] struct Start { }` : une seule machine à états, générée pour les deux extrémités. Un pack que l'état n'autorise pas est refusé. | [Conversations](#conversations-connections-actors-states-rpc) |
| **Requêtes et réponses** | des ID de corrélation, une table des appels en attente, le nettoyage | `(L____________, Pong) ping(Ping req);` : la réponse est vérifiée par rapport à l'état et va au code qui a envoyé la requête | [Conversations](#conversations-connections-actors-states-rpc) |
| **Une connexion coupée** | reconnexion, restauration de session, accusés de réception, file de renvoi, déduplication | `[Resumable(30 * 60)]` suspend une session perdue jusqu'à 30 minutes. `Resumable<Client, Client.Order>` fait arriver les commandes une seule fois et dans l'ordre. | [Sessions](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **Liaisons radio avec pertes** | numéros de séquence, accusés de réception, fenêtre de retransmission | `[UDP<Samples>(10 * 60)]` : sur UDP, tous les packs sauf les échantillons sont garantis | [Sessions](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **Charges utiles volumineuses et en direct** | corps entiers en mémoire, fichiers temporaires, découpage à la main | `[S(200_000)] Stream feed;` : jusqu'au plafond que vous déclarez (ici 200 000 octets). Les données vont de votre source à votre puits via les deux tampons fixes de la connexion, et ne sont jamais entières en mémoire. | [Flux](#streams-any-size-through-fixed-buffers) |
| **Compression et chiffrement** | du code d'encapsulation à chaque site d'appel | `[Zstd, ChaCha20]` sur un pack, sur un champ qui contient un pack, une chaîne ou un `Stream`, ou sur une connexion entière | [Chaînes de transformation](#transform-chains-compression-and-encryption-as-attributes) |
| **Magasins et archives** | déchiffrer, décoder, stocker, puis encoder de nouveau à la sortie. Par conséquent, le magasin a besoin du schéma et des clés. | `[ToStream<FromCamera>] Snapshot snapshot;` : le magasin reçoit des octets bruts qu'il n'analyse jamais. `[FromStream<…>]` les envoie plus loin, et l'extrémité distante reçoit le `Snapshot`. | [Trims](#trims-stores-that-keep-bytes-they-never-parse) |
| **Passerelles et proxys** | un proxy qui analyse et sérialise de nouveau, détient les clés et doit être reconstruit après chaque modification | `VirtuallyConnects<Operator, Fleet, Edge>` : un relais généré sur `Edge` transfère les octets et ne les décode pas | [Connexions virtuelles](#virtual-connections-and-relays-middle-tiers-that-cannot-read) |
| **De nombreux services sur un seul port** | un routeur en façade, ou un port pour chaque service | `Multiplex<(Telemetry, TelemetryV2, Console)>` : le premier octet d'un socket sélectionne la connexion. Avec `HTTP<Host>` dedans, le même port sert aussi la page et le WebSocket pour un navigateur | [Multiplexage](#multiplexing-one-port-many-peers-many-generations) |
| **Des versions sur le terrain** | un champ de version et `if (version >= 3)` dans chaque gestionnaire | une nouvelle génération est un nouvel hôte avec sa propre connexion. L'ancien hôte reste figé. Les deux hôtes utilisent un seul port. | [Évolution](#evolution-a-new-generation-is-a-new-host) |
| **Le protocole propre d'un cluster** | un deuxième protocole, interne, pour le trafic entre les serveurs du cluster | `Connects<Fleet, Fleet>` : deux hôtes d'un même type, à côté de leurs clients | [Solution prête à l'emploi R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) |
| **Votre code après la régénération** | copier-coller dans chaque nouvelle version, et des suppositions sur les programmes qu'une modification casse | les points d'injection et la fusion intelligente conservent votre code, avec des sauvegardes. `AdHocAgent .\MyProtocol.cs~` nomme les hôtes qu'une modification affecte. | [Déploiement](#deployment-routes-smart-merge-backups) · [Rapport d'impact](#impact-report-which-hosts-an-edit-reaches) |

Vous écrivez uniquement le code que personne d'autre ne peut écrire :

- ce que signifie un pack reçu,
- ce qui démarre quand la conversation entre dans un état,
- ce que fait un délai d'expiration,
- vos propres structures de données.

AdHoc peut aussi sérialiser directement depuis ces structures, sans copie dans des objets générés
([Hôtes](#hosts-generated-objects-or-your-own-structures)).

Un pack ne sert pas qu'au réseau. Le code généré qui envoie des packs par une connexion peut aussi les écrire dans votre propre
format de stockage et les relire.

<a id="where-adhoc-pays-off"></a>
### Là où AdHoc est rentable

![Les mêmes déclarations dans trois mondes. Il y a trois colonnes de problèmes courants, et chaque problème porte le numéro de sa solution prête à l'emploi. Colonne 1, les appareils et le terrain, avec C, C++, Rust, Go, C# ou Java sur les appareils. Chaque octet coûte du temps d'antenne (R13). Aucun événement perdu lors d'une coupure (R4). Commandes sûres, échantillons frais (R5). Des générations, sans champ de version (R2). Mises à jour OTA de toute taille (R10). Mouvement uniquement une fois armé (R14). Une vidéo qui cède la place aux alertes (R19). Des liaisons série qui se resynchronisent (R22). Colonne 2, les backends et les clusters, avec des serveurs dans tout langage sauf TypeScript. Un port public, de nombreux services (R3). Protocole de cluster sur le même port (R16). Un magasin qui stocke des octets qu'il ne peut pas lire (R1). Compresser une seule fois, distribuer en éventail (R11). Audit sans la charge utile (R17). Chaque rôle voit ses propres messages (R12). Ingestion dans vos structures (R15). Un pack, de nombreux destinataires (R20). Stocker et diffuser en même temps (R21). Colonne 3, les applications et les navigateurs, avec des clients dans chaque langage. Tableaux de bord en direct, envoi spontané dans les deux sens (R7). Tâches avec progression, annulation et échéance (R8). Abonnements avec baux (R9). Salons, présence, tour de rôle (R18). Hôtes privés derrière une passerelle (R6). Des commandes qui survivent à un réseau peu fiable (R4). Vidéo, avec des commandes qui n'attendent jamais (R19). Une itération de jeu pour chaque joueur (R20). Sous les colonnes, une barre orange (une description, un fichier C#) alimente une barre jaune (code généré en dix langages, un protocole, les mêmes octets). La barre jaune alimente les trois colonnes. Une note de bas de page indique : appareils (microprogrammes, passerelles, PC industriels, ordinateurs de véhicule) en C, C++, Rust, Go, C# ou Java. Un hôte TypeScript est toujours le côté appelant.](docs/img/readme-domains.fr-FR.svg)

Le même petit ensemble de déclarations résout des problèmes sur les appareils, dans les backends et dans les applications. Chaque
problème ci-dessous a une [solution prête à l'emploi](#ready-solutions) qui donne la déclaration, le comportement à l'exécution et
les limites :

- **Les appareils et le terrain.** [Télémétrie en très peu d'octets](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
  [aucun événement perdu lors d'une coupure du réseau cellulaire](#r4-a-client-that-never-loses-an-order-or-an-event) ·
  [UDP qui garantit les packs importants](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
  [des générations de microprogramme sans champs de version](#r2-versioning-without-version-fields) ·
  [des mises à jour OTA de toute taille](#r10-files-media-and-ota-updates-of-any-size-resumable) ·
  [aucune commande dans le désordre](#r14-protocol-enforced-workflows-no-command-out-of-order). Côté appareil, l'hôte est un
  microprogramme, une passerelle, un PC industriel, un ordinateur de véhicule ou un ordinateur portable de maintenance. Il est écrit
  en C, C++, Rust, Go, C# ou Java.
- **Les backends et les clusters.** [Un port public](#r3-one-public-port-for-many-services) ·
  [un maillage de cluster sur le même port](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
  [un stockage d'objets qui conserve des octets qu'il ne peut pas lire](#r1-object-storage-that-keeps-bytes-it-cannot-read) ·
  [un courtier de journaux qui compresse une seule fois](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
  [un niveau d'audit qui ne voit pas la charge utile](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
  [des hôtes qui ne savent que ce dont ils ont besoin](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
  [l'ingestion dans vos propres structures](#r15-ingest-straight-into-your-own-data-structures).
- **Les applications et les navigateurs.** [Tableaux de bord en direct](#r7-live-dashboards-and-consoles-in-the-browser) ·
  [tâches longues](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
  [abonnements avec distribution en éventail](#r9-fan-out-subscriptions-with-leases) ·
  [discussion et collaboration](#r18-chat-and-collaboration-rooms-presence-turn-taking) ·
  [une passerelle qui n'a jamais besoin de mise à jour de schéma](#r6-a-gateway-that-never-needs-a-schema-update).

AdHoc est conçu pour les systèmes qui envoient de grandes quantités de données entre des pairs que vous déployez et pouvez
énumérer. Les domaines d'utilisation typiques sont le trading et les données de marché, les serveurs de jeu, la télémétrie et
l'IoT, ainsi que l'acquisition de données industrielles et scientifiques. D'autres domaines typiques sont l'analytique en temps
réel, le streaming multimédia, les télécoms, les systèmes de back-office et les services qui communiquent entre eux. Le protocole
propre d'AdHoc (la liaison entre AdHocAgent et le générateur) est lui aussi une description AdHoc : [`AdhocProtocol.cs`](AdhocProtocol.cs).
[Quand AdHoc n'est pas le bon outil](#when-adhoc-is-not-the-right-tool) indique les cas où AdHoc est le mauvais choix.

<a id="how-adhoc-is-organized"></a>
## Organisation d'AdHoc

*Pipeline : **description → AdHocAgent → générateur → code par hôte → déploiement → exécution** · Modèle : **projet → hôte →
connexion → acteur → état → branche → pack → champ → octets***

Trois illustrations expliquent AdHoc dans son ensemble :

- le pipeline, qui transforme une description en code,
- le modèle, qui montre les parties d'une description,
- l'exécution, sur laquelle repose le code généré.

Après les trois illustrations, une description complète est expliquée ligne par ligne.

<a id="the-pipeline-a-description-in-code-for-every-host-out"></a>
### Le pipeline : une description en entrée, du code pour chaque hôte en sortie

![Le pipeline AdHoc sous forme de U. Votre ordinateur est à gauche, et le cloud AdHoc est à droite. La rangée du haut va vers le serveur. 1 : le fichier de description MyProtocol.cs, un fichier C# normal dans un projet .NET, que votre IDE vérifie. 2 : AdHocAgent. Il compile le fichier avec Roslyn et vérifie les règles AdHoc. Il s'arrête à la première erreur, et il réécrit les tables de numéros dans le fichier. Une flèche avec l'étiquette « téléversement : description + UUID » va vers le cloud. Sa note indique « rien ne quitte votre machine tant que la description ne passe pas les vérifications ». 3 : le générateur, un service cloud. Il crée le code de chaque hôte dans chaque langage de cet hôte, dans dix langages, de C à Python. La rangée du bas revient. 4 : le dossier de réception, avec un dossier pour chaque langage et chaque hôte. Un dossier d'hôte contient gen, lib et demo. 5 : le déploiement, que MyProtocol.md contrôle. Il dirige les fichiers vers vos dossiers, conserve votre code avec la fusion intelligente et fait des sauvegardes avec des scripts de restauration. 6 : vos projets. Vous construisez chaque projet à partir de gen, de lib et de votre code. Une flèche en pointillés va de vos projets vers la description, avec le texte : description modifiée ? exécutez de nouveau les étapes 2-5. En bas, à l'exécution, un Server en C# et un Client en TypeScript s'envoient des packs sous forme d'octets par une connexion. Les couleurs indiquent le propriétaire : l'orange est à vous, le gris à AdHocAgent, le violet au service AdHoc, le jaune est généré.](docs/img/dev-01-pipeline.fr-FR.svg)

| Étape | Où | Ce qui se passe |
|:--|:--|:--|
| **1. Description** | votre IDE | Un fichier C# normal dans un projet .NET. Vous l'écrivez avec le vocabulaire AdHoc de [`Meta.cs`](src/Meta.cs) : `Host`, `Connects<L, R>`, les attributs de branche et les attributs de champ. Votre IDE le compile et le vérifie pendant la saisie. |
| **2. AdHocAgent** | votre ordinateur | AdHocAgent compile la description avec Roslyn, la vérifie par rapport à toutes les règles AdHoc et s'arrête à la première erreur. Il n'envoie rien depuis votre ordinateur tant que la description contient des erreurs.<br>AdHocAgent réécrit aussi les **tables de numéros** dans le fichier : les identités des packs, des hôtes, des connexions, des acteurs et des états. |
| **3. Générateur** | le cloud AdHoc ou, sur demande, un appareil de votre réseau | AdHocAgent s'authentifie avec votre UUID volatil personnel et téléverse la description. Le générateur écrit le code de chaque hôte, dans chaque langage de cet hôte.<br>L'appareil exécute le même générateur, et vos descriptions et le code généré restent dans votre réseau. |
| **4. Dossier de réception** | votre ordinateur | Un dossier pour chaque langage (`InCS`, `InJAVA`, `InTS`), qui contient un dossier pour chaque hôte dans ce langage. Un dossier d'hôte contient `gen/` (le code du protocole), `lib/` (la bibliothèque d'exécution) et `LICENSE-GRANT.md`. |
| **5. Déploiement** | vos projets | Un fichier d'instructions Markdown dirige les fichiers reçus vers vos projets. La **fusion intelligente** déplace votre code, situé dans des **points d'injection**, vers les nouveaux fichiers. Avant qu'un déploiement écrase ou supprime des fichiers, AdHocAgent en fait des copies de sauvegarde, avec des scripts de restauration. |
| **6. Exécution** | vos programmes | Chaque hôte est votre programme. Vous le construisez à partir du code généré, de la bibliothèque d'exécution et de votre code. |

Quand la description change, refaites les étapes 2 à 5. Avant cela, `AdHocAgent .\MyProtocol.cs~` peut vous indiquer quels hôtes
la modification affecte ([Rapport d'impact](#impact-report-which-hosts-an-edit-reaches)).

→ MANUAL : [Le pipeline](MANUAL.fr-FR.md#the-pipeline-from-a-description-to-running-code) · [AdHocAgent](MANUAL.fr-FR.md#adhocagent) ·
[Ce qu'AdHoc génère pour chaque hôte](MANUAL.fr-FR.md#what-adhoc-generates-for-each-host) ·
[Déploiement et fusion intelligente](MANUAL.fr-FR.md#deployment-and-smart-merge)

<a id="the-model-nine-layers-from-the-project-down-to-the-bytes"></a>
### Le modèle : neuf couches, du projet jusqu'aux octets

![Le modèle AdHoc sous forme d'échelle de neuf couches, de haut en bas. Chaque couche montre la construction C# qui la déclare. Projet : interface Telemetry, tout le système. Hôte : struct Sensor : Host, un programme et ses langages. Connexion : interface Link : Connects<Sensor, Collector>, la liaison entre deux hôtes. Acteur : interface Name : Actor, une conversation (plusieurs s'exécutent en même temps). État : struct Idle { }, une étape qui indique qui peut envoyer quoi maintenant. Branche : [L____________<Waiting, Sensor.Reading>], les packs qu'un côté peut envoyer, et l'état suivant. Pack : class Reading, l'unité qui passe sur le fil. Champ : [MinMax(-40, 125)] short celsius, une valeur typée connue par sa place. Octets : une bande avec un ID sur le fil, puis les champs. Des crochets regroupent les échelons en trois groupes : topologie (qui existe, qui communique), conversation (ce qui peut être envoyé et quand) et données (ce qui est envoyé). Deux flèches violettes en pointillés aboutissent à l'échelon du pack. L'une vient de l'échelon de la branche, avec l'étiquette « sélectionne les packs ». L'autre vient de l'échelon de l'hôte, avec l'étiquette « déclare les packs (ou le projet le fait) ». Une note indique : une branche ne contient pas de packs. Elle sélectionne des packs qui sont déclarés dans le projet ou dans un hôte, en dehors de toutes les connexions.](docs/img/dev-01-model-layers.fr-FR.svg)

| | Couche | Déclarée comme | Ce que c'est |
|:--|:--|:--|:--|
| **Topologie** | Projet | une `interface` de premier niveau dans un espace de noms | tout le système, et le protocole de toutes ses parties |
| | Hôte | `struct Server : Host`, avec ses langages dans le commentaire de documentation | un programme du système |
| | Connexion | `interface Link : Connects<Client, Server>` | la liaison entre deux hôtes, et tout ce qui est envoyé par elle |
| **Conversation** | Acteur | les états du corps d'une connexion, ou `interface Job : Actor` | une conversation indépendante. Plusieurs acteurs peuvent s'exécuter en même temps sur une connexion. |
| | État | une `struct` vide | une étape d'une conversation : quels packs chaque côté peut envoyer maintenant |
| | Branche | un attribut sur un état : `[L____________<Next, Packs>]`, `[____________r<Packs>]` | les packs qu'un côté peut envoyer dans l'état, et l'état qui suit l'envoi du pack |
| **Données** | Pack | une `class` | l'unité qui est envoyée, reçue ou stockée |
| | Champ | un champ d'instance : `[MinMax(-40, 125)] short celsius;` | une valeur typée dans un pack |
| | Octets | générés | l'ID sur le fil du pack, puis ses champs |

L'échelle est plus qu'une imbrication de couches. Deux règles s'appliquent aussi :

- **Les packs sont des données.** Vous déclarez les packs dans le projet ou dans un hôte, en dehors de toutes les connexions, et
  une branche ne fait que s'y référer. Si une branche envoie un pack, le pack reçoit un **ID sur le fil** : le numéro qui précède
  le pack sur le fil. Un pack qu'aucune branche n'envoie peut quand même être le type d'un champ.
- **Les champs sont connus par leur place, et les noms ne sont pas envoyés.** Un champ n'a pas non plus d'étiquette. Le générateur
  tient deux séquences de champs :
  - les types primitifs simples (nombres, `bool`, énumérations, Value Packs (packs-valeurs)),
  - les chaînes, les collections, les champs d'un type pack et les champs nullables.

  L'ordre des champs dans chaque séquence est le format sur le fil, et les identités des packs et des hôtes se trouvent dans les
  tables de numéros. C'est pourquoi, si vous renommez un pack ou un hôte avec l'IDE, rien ne change sur le fil :

  ```csharp
  class Position { float lat; float lon; }                 // déployé
  class Position { float lon; float lat; }                 // ✗ un autre pack : chaque extrémité lit la latitude de l'autre comme une longitude
  class Position { float lat; string? name; float lon; }   // ✗ un autre pack : un nouveau champ, à n'importe quelle position
  class Place    { float lat; float lon; }                 // ✓ renommé dans l'IDE : le même pack sur le fil
  ```

→ MANUAL : [Le modèle](MANUAL.fr-FR.md#the-model-from-the-project-down-to-the-bytes) ·
[Des constructions C# aux entités AdHoc](MANUAL.fr-FR.md#from-c-constructs-to-adhoc-entities) ·
[Ce qui change le fil et ce qui ne le change pas](MANUAL.fr-FR.md#what-changes-the-wire-and-what-does-not) ·
[Glossaire](MANUAL.fr-FR.md#glossary-of-adhoc-terms)

<a id="the-runtime-generated-code-on-two-buffers-per-connection"></a>
### L'exécution : le code généré sur deux tampons par connexion

![Un hôte à l'exécution, en trois couches. En haut, votre code appelle send(pack) et contient vos gestionnaires. Au milieu se trouve le code généré. Il contient une file d'envoi de packs, un émetteur et un récepteur. Le récepteur associe l'ID à un gestionnaire de pack et lit les champs sur place. Le code généré contient aussi la connexion avec son acteur dans son état courant, avec des emplacements #region pour votre code. En bas se trouve la bibliothèque d'exécution. Elle contient le transport (TCP, WebSocket ou UDP) avec un tampon d'envoi et un tampon de réception de bufferSize octets, et le socket. La boucle d'émission commence au socket, qui demande des octets. Elle passe par l'émetteur et revient au socket. L'émetteur écrit l'ID et les champs du premier pack de la file dans le tampon d'envoi. La boucle de réception va du socket au tampon de réception, puis au récepteur, puis à l'acteur et à vos gestionnaires. Un pack va vers l'hôte pair sous forme de fragments de la taille du tampon : fragment 1, fragment 2, fragment 3. Ce n'est jamais un seul tableau d'octets. Une légende indique que chaque boucle traite un événement à la fois et le termine. Les deux boucles peuvent s'exécuter sur des threads différents. Un gestionnaire qui bloque arrête sa boucle. Le texte sous le schéma indique : sur ce chemin, la mémoire résidente est de 2 tampons par connexion et d'un petit état du sérialiseur et de l'analyseur. Cela est vrai pour toutes les tailles de pack. La mémoire supplémentaire concerne les objets de packs concrets, le journal de remise garantie et les contextes des codecs.](docs/img/dev-01-runtime.fr-FR.svg)

- **Le socket tire les octets à envoyer.** `send(pack)` place seulement le pack dans la file. Quand le socket peut prendre des
  octets, l'émetteur généré écrit l'ID et les champs du pack directement dans le tampon d'envoi. Le remplissage suivant continue là
  où le précédent s'est arrêté, si nécessaire au milieu d'un champ. Un pack n'existe jamais sous forme d'un seul tableau d'octets.
- **Le récepteur commence dès les premiers octets.** Le récepteur lit l'ID du pack et sélectionne le gestionnaire généré de ce
  pack, qui lit les champs à leur place dans le tampon de réception. Si le tampon se termine au milieu d'une valeur, la partie
  arrivée attend dans un petit état de l'analyseur.
- **La mémoire n'augmente pas avec la taille du pack.** Une connexion a un tampon d'envoi, un tampon de réception et un petit
  état. Votre code fixe la taille des tampons (en C#, la valeur par défaut est de 1024 octets). Un statut de 64 octets et un
  `Stream` d'un gigaoctet passent par les mêmes deux tampons. Les objets de packs, le journal de remise garantie et les contextes
  des étages de compression et de chiffrement sont comptés à part.
- **Deux boucles, un événement à la fois.** Chaque direction traite ses événements (packs et délais d'expiration) un par un, et
  termine chaque événement avant le suivant. Les gestionnaires d'une même direction ne sont jamais en concurrence et n'ont besoin
  d'aucun verrou. Seul l'état que les deux directions partagent demande une coordination.
- **`send` renvoie un booléen. Vérifiez-le.** `true` signifie que le pack est dans la file d'envoi. `false` signifie que le pack
  n'est pas entré dans la file et ne sera pas envoyé. Le plus souvent, la file est pleine. La connexion peut aussi être fermée ou
  en train de se fermer. N'ignorez jamais `false`. Parfois, la bonne réponse est d'attendre dans une boucle qu'un emplacement de la
  file se libère. Si la connexion se ferme, cessez d'attendre. Faites-le seulement sur un thread à vous, jamais dans un
  gestionnaire. Dans beaucoup de bibliothèques d'exécution (Java, TypeScript, un hôte sans système d'exploitation), le thread qui
  exécute les gestionnaires d'une connexion envoie aussi ses octets. Un gestionnaire qui attend un emplacement libre s'attend alors
  lui-même, et le processus se bloque.
- **Une rafale de packs voyage comme un seul pack.** La file d'envoi a un nombre fixe d'emplacements (`[SendQueue]` : 128 par
  défaut, 32 en TypeScript et en Dart). Certains événements produisent d'un coup une avalanche de packs : un joueur se téléporte
  dans une foule, un client se reconnecte avec mille abonnements, un parcours trouve de nombreux changements. Ne confiez pas cette
  avalanche à `send` pack par pack, et n'allongez pas la file pour un pic rare. Repérez ces événements en concevant le protocole et
  déclarez un pack qui porte toute l'avalanche dans ses collections, un tableau pour chaque sorte d'élément. Ce pack occupe un seul
  emplacement de la file, et son ID est envoyé une seule fois. Quelle que soit sa taille, il traverse le tampon d'envoi par
  portions, comme tout autre pack.

Le programme d'un hôte a quatre parties :

- le code généré, que chaque génération remplace,
- la bibliothèque d'exécution, copiée sans modification,
- votre code dans les points d'injection, que la fusion intelligente conserve,
- votre code autour du code généré, qui reste le vôtre.

Voir [Ce que vous écrivez et ce qui est généré](#what-you-write-and-what-is-generated).
[Lecture sur place, mémoire constante](#read-in-place-constant-memory) compare ce modèle avec des corps de texte entiers.
[Le moteur d'exécution](#the-runtime-engine-bytes-pulled-through-two-buffers) explique le déroulement dans le temps et les threads.

→ MANUAL : [Le modèle d'exécution : un tampon par direction](MANUAL.fr-FR.md#the-runtime-model-one-buffer-per-direction) ·
[Code généré et votre code à l'exécution](MANUAL.fr-FR.md#generated-code-and-your-code-at-runtime)

<a id="what-a-description-looks-like"></a>
### À quoi ressemble une description

La [boutique en haut de cette page](#adhoc) est une description complète qui passe toutes les vérifications d'AdHocAgent. La
liste ci-dessous montre ce que devient chaque partie et ce qui se passe à l'exécution :

![Ce que devient la description Shop. À gauche se trouve la description sous une forme courte, sans accolades, commentaires de documentation ni tables de numéros. C'est une carte de code orange avec le titre « Shop.cs - tout le système » et sept marqueurs numérotés. 1 : struct Client : Host, InTS et InCS. 2 : struct Server : Host, InJAVA. 3 : [MinMax(1, 100)] byte quantity dans class Order. 4 : [Resumable(30 * 60)] sur interface Link : Connects<Client, Server>. 5 : l'attribut de branche de l'état Start, [L____________<Shopping, Client.Login>]. 6 : la ligne RPC (L____________, Pong) ping(Ping req). 7 : interface Orders : Resumable<Client, Client.Order>. À droite se trouvent ce qui est généré et ce qui se passe à l'exécution. En haut se trouvent trois cartes d'hôtes jaunes : Client en TypeScript, Client en C#, Server en Java. Chaque carte contient les packs, la connexion Link, sa machine à états et l'acteur ping. Au milieu se trouve une machine à états, générée dans les deux hôtes. Depuis Start, Login du client mène à Shopping. Dans Shopping, une boucle pour Order du client et une boucle pour Welcome et Accepted du serveur conservent l'état. Tous les autres packs sont refusés avant leur envoi. À côté se trouve ping : un acteur pour chaque appel, issu d'un pool, qui passe par Call, Ping, Reply, Pong, End. La réponse va à l'appelant. En dessous se trouve un Order sans note sur le fil, sous forme de bande. Il contient l'ID, item sur 8 octets, quantity sur un octet dont 7 bits sont utilisés, et un octet de bits de nullité. Cela fait 10 octets après l'ID, sans noms et sans étiquettes. Une note absente coûte 1 bit. En bas se trouve une chronologie. Sur le socket 1, les commandes O1 et O2 passent, et O3 est perdue en transit. La session est suspendue 30 minutes au plus, avec ses acteurs, ses états, vos objets et le journal. Sur le socket 2, le client envoie Login avec son ID de session, et le serveur appelle reclaim. La conversation est de nouveau dans Shopping, et O3 est envoyée de nouveau une seule fois. Le code du serveur voit O1, O2 et O3, chacune une seule fois, dans l'ordre.](docs/img/readme-shop-walkthrough.fr-FR.svg)

- **Projet et hôtes.** `Shop` est le projet. Son espace de noms devient l'espace de noms racine (ou le package) du code généré.
  `Client` et `Server` sont des hôtes : les programmes du système. Les commentaires de documentation des hôtes nomment leurs
  langages : TypeScript et C# pour le client, Java pour le serveur.
- **Packs.** Ici, chaque classe est un pack, et chaque hôte déclare les packs qu'il envoie. `Ping` et `Pong` sont une exception :
  ils sont déclarés dans le projet, ce sont donc des packs communs que chaque hôte peut utiliser. `[MinMax(1, 100)]` donne à
  `quantity` 100 valeurs possibles, `quantity` utilise donc 7 bits. Comme toutes les chaînes, `note` peut être absent, et un
  `note` absent coûte un bit de nullité. Un `Order` sans note fait 10 octets après son ID de pack, sans noms de champs ni étiquettes.
  Cela fait 8 octets pour `item`, un pour les bits de `quantity` et un pour les bits de nullité.
- **Connexion et branches.** `Link` relie `Client`, l'hôte gauche, et `Server`, l'hôte droit. Dans un nom de branche, `L` ou `l`
  signifie que l'hôte gauche envoie, et `R` ou `r` signifie que l'hôte droit envoie. Une majuscule fait passer la conversation
  dans l'état nommé en premier, et une minuscule conserve l'état. Vous placez ces cinq formes sur un état :

  | Branche | Qui envoie | Après le pack |
  |:--|:--|:--|
  | `[l____________<Packs>]` | l'hôte gauche | l'état reste |
  | `[L____________<Next, Packs>]` | l'hôte gauche | les deux côtés passent à `Next` |
  | `[____________r<Packs>]` | l'hôte droit | l'état reste |
  | `[____________R<Next, Packs>]` | l'hôte droit | les deux côtés passent à `Next` |
  | `[_____lr_____<Packs>]` | l'un ou l'autre hôte | l'état reste |

  `Packs` est un pack ou un tuple, par exemple `(Order, Cancel)`. `Next` peut aussi être `End` (l'instance d'un acteur se
  termine) ou `Close` (la connexion se ferme).
- **États.** La conversation commence dans `Start`, le premier état déclaré. Dans `Start`, seul le client peut envoyer, et il ne
  peut envoyer que `Login`, qui fait passer les deux côtés à `Shopping`. Dans `Shopping`, le client envoie des commandes, et le
  serveur envoie `Welcome`, `Accepted` et `Catalog`, aussi souvent que nécessaire. Les deux hôtes reçoivent cette machine à
  états, et un pack que l'état courant n'autorise pas est refusé avant son envoi.
- **RPC.** `ping` déclare une requête et sa réponse en une seule ligne. AdHocAgent en fait un acteur séparé avec les états `Call`
  et `Reply`. Chaque appel est une instance issue d'un pool, donc de nombreux appels peuvent être en cours en même temps que la
  conversation de la boutique. Chaque `Pong` va au code qui a envoyé la requête.
- **Session.** Avec `[Resumable(30 * 60)]`, la perte d'un socket ne termine pas la session. Une session identifiée est suspendue
  jusqu'à 30 minutes, avec ses acteurs, ses états et les objets que votre code y a attachés. Le client se reconnecte et
  s'authentifie de nouveau avec l'ID de session qu'il a reçu dans `Welcome`. Le gestionnaire `Login` du serveur appelle `reclaim`,
  et la conversation continue dans `Shopping`.
- **Commandes garanties.** Avec `Resumable<Client, Client.Order>`, le client conserve chaque `Order` dans un journal jusqu'à ce
  que le serveur le confirme. Après la revendication, le client envoie de nouveau les commandes perdues en transit. Le code du
  serveur voit chaque commande une seule fois, dans l'ordre.
- **Tables de numéros.** À la première exécution, AdHocAgent écrit deux tables au-dessus d'`interface Shop`. La première table
  donne des numéros aux packs, et des ID sur le fil aux sept packs que les branches envoient. La seconde table donne des numéros
  au projet, à ses hôtes, à sa connexion et à ses acteurs. Le listing ci-dessus ne montre pas les deux tables ni les marques
  courtes qu'AdHocAgent ajoute aux attributs de branche.

`AdHocAgent .\Shop.cs` reçoit trois dossiers d'hôtes : `InTS/Client`, `InCS/Client` et `InJAVA/Server`. Chaque dossier contient
`gen/`, `lib/` et `LICENSE-GRANT.md`. Chaque partie de ce fichier a une section dans [Fonctionnalités](#capabilities).
[Prise en main](#getting-started) montre la première exécution étape par étape.

→ MANUAL : [Le fichier de description](MANUAL.fr-FR.md#the-description-file) · [Packs](MANUAL.fr-FR.md#packs) ·
[Restreindre un champ avec MinMax](MANUAL.fr-FR.md#narrowing-a-primitive-field-with-minmax) ·
[Branches et attributs de branche](MANUAL.fr-FR.md#branches-and-the-branch-attributes) · [Méthodes RPC](MANUAL.fr-FR.md#rpc-methods) ·
[Identité et revendication](MANUAL.fr-FR.md#identity-and-reclaim) · [Remise garantie](MANUAL.fr-FR.md#guaranteed-delivery) ·
[Tables de numéros](MANUAL.fr-FR.md#numbers-tables)

<a id="why-a-binary-protocol-not-http"></a>
## Pourquoi un protocole binaire et non HTTP

*Une comparaison de deux approches : requête/réponse avec des corps de texte, et les packs binaires d'AdHoc sur des connexions
de longue durée. Chaque nombre AdHoc ci-dessous est calculé à partir des règles de [MANUAL.md](MANUAL.fr-FR.md).*

Le modèle requête/réponse avec un corps de texte est facile à lire et rapide à mettre en place, mais chaque message en paie le
prix :

- les noms des champs passent dans chaque message,
- un analyseur lit chaque octet de nombreuses fois,
- le corps entier est en mémoire,
- le serveur peut seulement répondre,
- après une connexion coupée, le résultat de certaines requêtes est inconnu.

AdHoc utilise une autre approche. Les packs sont binaires, les deux extrémités connaissent leur disposition à l'avance, et une
connexion transporte des conversations entières. AdHoc génère le code qui rend cela aussi facile que l'approche texte.

| | Requête/réponse, corps de texte | AdHoc |
|:--|:--|:--|
| Un champ sur le fil | son nom, puis sa valeur écrite en texte | seulement sa valeur, sur les bits dont sa plage déclarée a besoin |
| Comment un message est lu | mettre le corps en tampon, le découper en lexèmes, comparer les noms, convertir les chiffres, construire des objets | chaque champ est lu dans le tampon de réception dès son arrivée |
| Mémoire pour un message | augmente avec le message | deux tampons fixes par connexion, pour toutes les tailles |
| Qui peut envoyer | le client demande, le serveur répond | chaque côté, dans de nombreuses conversations en même temps |
| Règles de l'échange | vérifiées de nouveau à la main dans chaque gestionnaire | une machine à états générée, la même aux deux extrémités |
| Une connexion coupée | requêtes au résultat inconnu, nouvelles tentatives, doublons | la session est suspendue, puis continue. Les packs que vous sélectionnez arrivent une seule fois, dans l'ordre. |
| Données volumineuses ou sans fin | un corps entier. Le contenu binaire est encodé de nouveau en texte. | un champ `Stream` en fragments, à travers les mêmes deux tampons |
| Routage et versions | hôte, chemin et version dans chaque requête | sur un port partagé, un octet par socket. Sur un port dédié, aucun. |

<a id="fewer-bytes-on-the-wire"></a>
### Moins d'octets sur le fil

Sur le fil, un pack est son ID suivi de ses champs, sans trous, sans noms, sans étiquettes et sans longueur. Un champ est identifié par
sa position, et sa plage déclarée fixe sa largeur. Le pack `Reading` ci-dessous est un exemple détaillé tiré de MANUAL :

```csharp
class Reading
{
    string?                 label;
    ushort                  sensor;
    [MinMax(-11, 75)] short celsius;   // 87 valeurs : 7 bits
    bool                    alarm;     // 1 bit
    [X(2_000, 20_000)] int  pressure;  // un varint mesuré à partir de 20 000
    uint?                   sequence;  // absent : un bit de nullité
    [D(16)] ushort[,]       samples;   // au plus 16 éléments : une longueur de 1 octet
}
```

Affectez `label = "ok"`, `sensor = 513`, `celsius = 20`, `alarm = true`, `pressure = 20 001`, `samples = [1, 2]`, et laissez
`sequence` absent. Le pack fait alors **15 octets**, avec un ID de pack d'un octet. Les mêmes données sous forme de corps de
texte font **86 octets** :
`{"label":"ok","sensor":513,"celsius":20,"alarm":true,"pressure":20001,"samples":[1,2]}`. Parmi ces octets, 56 sont les noms des
champs avec leurs guillemets et leurs deux-points. Envoyé comme requête, ce corps a aussi besoin d'une ligne de requête et
d'en-têtes minimaux : `POST /r HTTP/1.1`, `Host: h`, `Content-Length: 86` (49 octets). La réponse minimale à la requête est
`HTTP/1.1 204 No Content` (27 octets). Le total est de **162 octets**, plus de dix fois plus.

![Un Reading envoyé de deux manières, à l'échelle. En haut se trouve un échange requête/réponse de 162 octets. Il contient une ligne de requête et des en-têtes minimaux de 49 octets, un corps de texte de 86 octets et une réponse minimale de 27 octets. Dans le corps de texte, 56 octets sont les noms des champs avec leurs guillemets et leurs deux-points. En bas se trouve le même Reading sous forme de pack AdHoc de 15 octets, agrandi octet par octet. Il contient l'ID du pack, sensor sur 2 octets, puis celsius et alarm dans un octet de champ de bits. Il contient ensuite un second octet de champ de bits avec le bit de longueur de pressure, l'unique octet de charge utile de pressure, et un octet de bits de nullité. Viennent enfin label « ok » sur 3 octets et samples sur 5 octets. AdHoc n'envoie aucune réponse si le protocole n'en déclare pas.](docs/img/readme-bytes-vs-text.fr-FR.svg)

Ces règles donnent les 15 octets :

- **La plage d'un champ primitif fixe sa largeur, pas son type.** `[MinMax]` stocke `value - min`. Une étendue inférieure à 128
  devient un champ de bits de quelques bits, regroupé avec les autres champs de bits du pack. Une étendue jusqu'à 255 utilise un
  octet. Une étendue plus large utilise exactement le nombre d'octets dont elle a besoin : 80 000 valeurs utilisent 3 octets.
- **Un varint se mesure à partir du point où ses valeurs se regroupent.** `[A]`, `[V]` et `[X]` nomment un plancher, un plafond
  ou un centre. Seule la distance à ce point passe sur le fil. `pressure = 20 001` coûte un octet de charge utile et un bit de
  longueur, mais le texte `20001` coûte cinq octets. La plage déclarée est une limite stricte. Dans `[X]`, la borne vient en
  premier et le centre en second :

  ```csharp
  [A(1_000, 9_000)]  short chunk_len;   // surtout près du plancher 1 000 ; envoyé comme value - 1 000
  [V(30_000, 0)]     int   lease;       // surtout près du plafond 30 000 ; envoyé comme 30 000 - value
  [X(2_000, 20_000)] int   pressure;    // ✓ 18 000 … 22 000 autour de 20 000
  [X(50, 20_000)]    int   pressure;    // ✗ seulement 19 950 … 20 050, et refusé : une étendue qui tient dans un octet demande [MinMax]
  ```
- **Les valeurs gardent leur largeur naturelle.** Un `DateTime` fait 6 octets, mais le texte `2026-10-04T20:57:49.014Z` fait
  24 octets. Un `DateTimeDef` sur 50 ans avec une précision d'une seconde fait 4 octets. Un SHA-256 dans `[D(32)] Binary[]` fait
  exactement 32 octets, mais 64 octets en texte hexadécimal. Une valeur absente coûte un bit de nullité, ou un code libre dans un
  champ de bits.
- **Un petit pack devient un seul entier.** Si les champs d'un pack tiennent dans 64 bits, le pack est un Value Pack. Le
  générateur l'implémente comme un seul type primitif, sans objet (en TypeScript, seulement tant qu'il tient dans 53 bits). Un
  Value Pack écrit les mêmes octets dans chaque langage.

→ MANUAL : [La disposition d'un pack sur le fil](MANUAL.fr-FR.md#the-layout-of-a-pack-on-the-wire) ·
[Restreindre un champ avec MinMax](MANUAL.fr-FR.md#narrowing-a-primitive-field-with-minmax) ·
[Varint](MANUAL.fr-FR.md#varint-declaring-where-values-cluster) · [Types temporels](MANUAL.fr-FR.md#time-types) · [Binary](MANUAL.fr-FR.md#binary) ·
[Valeurs absentes](MANUAL.fr-FR.md#absent-values-on-the-wire) · [Value Packs](MANUAL.fr-FR.md#value-packs)

<a id="read-in-place-constant-memory"></a>
### Lecture sur place, mémoire constante

En général, un récepteur lit un corps de texte en plusieurs passes. Le récepteur :

- attend le corps entier,
- le découpe en lexèmes,
- trouve les clés par leur nom,
- convertit les chiffres,
- supprime l'échappement des chaînes,
- construit un arbre générique,
- copie l'arbre dans des objets typés.

Chaque passe lit de nouveau chaque octet, et la plupart des passes allouent de la mémoire.

Un récepteur AdHoc fait une seule passe. Il lit l'ID du pack et sélectionne le gestionnaire généré, qui lit chaque champ
directement dans le tampon de réception, à sa place déclarée. Le décodage n'attend jamais le pack entier. Une chaîne passe sur le
fil sous forme de ses unités de code UTF-16, chacune comme un petit varint, elle n'est donc jamais convertie en UTF-8 puis
inversement.

L'émetteur fonctionne de la même manière, dans la direction opposée. `send` place seulement le pack dans la file, et l'émetteur
écrit le pack dans le tampon d'envoi quand le socket peut prendre des octets. La bibliothèque d'exécution ne crée jamais de
tableau d'octets pour le pack sérialisé entier, ni avant l'envoi ni après la réception. Les deux directions travaillent par
portions du tampon du socket, et ce tampon peut ne faire que **256 octets**. Un pack de 1 GB passe par un tampon de 256 octets
de la même manière qu'un pack de 10 octets.

Un pack abstrait n'a aucun objet généré. Quand le pack est envoyé, le code généré lit chaque champ dans votre propre structure.
Quand le pack est reçu, le code généré écrit chaque champ dans votre structure.

![Deux chemins de réception, de gauche à droite. Le chemin texte a ces étages : socket, le corps entier dans un tampon, analyseur lexical, recherche des clés par nom, conversion des chiffres et suppression de l'échappement. Viennent ensuite un arbre générique, un objet typé et la validation. Un point rouge marque chaque étage qui alloue de la mémoire ou copie de nouveau les octets. Le chemin AdHoc a ces étages : socket, un tampon de réception réutilisé, et l'ID du pack qui sélectionne le gestionnaire généré. Ensuite, chaque champ est lu à sa place déclarée, dans votre objet ou par vos propres setters. Si le tampon se termine au milieu d'une valeur, la partie arrivée attend dans un petit état de l'analyseur.](docs/img/readme-parse-paths.fr-FR.svg)

Pour cette raison, la mémoire dépend de la connexion, pas du pack. Une connexion a un tampon d'envoi et un tampon de réception,
et votre code choisit leur taille (en C#, la valeur par défaut est de 1024 octets). La bibliothèque d'exécution n'alloue jamais
de tampon de la taille d'un pack, dans aucune direction. Un champ `Stream` de 1 GB utilise les mêmes deux tampons que le
`Reading` de 15 octets. Sur le chemin de sérialisation, 10 000 connexions avec des tampons de 1 KB utilisent environ 20 MB.

Un pack peut être plus grand que la mémoire de chaque hôte. Pour cela, placez l'essentiel du pack dans des champs `Stream`, ou
dans un pack abstrait que votre code remplit morceau par morceau. Quand un puits ne peut plus prendre de données, le transport
arrête les lectures sur le socket. Les données non lues attendent alors dans le réseau, pas en mémoire.

![Mémoire utilisée pour un message, comparée à la taille du message. Les deux axes ont des échelles logarithmiques de 1 KB à 1 GB. Un corps de texte entier est une diagonale qui monte : la mémoire augmente avec le message. AdHoc est une ligne plate à deux tampons par connexion. Un panneau latéral indique ces faits. 10 000 connexions avec des tampons de 1 KB utilisent environ 20 MB. Un champ Stream de 1 GB utilise les mêmes deux tampons. Un puits plein arrête les lectures, les données attendent donc dans le réseau. Les objets de packs, les journaux de remise et les contextes des codecs sont comptés à part.](docs/img/readme-constant-memory.fr-FR.svg)

Une partie de la mémoire est hors de ce chemin, et MANUAL l'énumère :

- les objets des packs concrets,
- les journaux de remise garantie,
- les contextes des étages de compression et de chiffrement.

→ MANUAL : [Le modèle d'exécution : un tampon par direction](MANUAL.fr-FR.md#the-runtime-model-one-buffer-per-direction) ·
[Réception](MANUAL.fr-FR.md#receiving-bytes-are-consumed-where-they-land) · [Envoi](MANUAL.fr-FR.md#sending-the-transport-pulls-the-bytes) ·
[Mémoire sur le chemin de sérialisation](MANUAL.fr-FR.md#memory-on-the-serialization-path) ·
[Chaînes sur le fil](MANUAL.fr-FR.md#strings-and-lengths-on-the-wire) ·
[Packs abstraits](MANUAL.fr-FR.md#abstract---your-code-holds-the-data)

<a id="both-sides-speak-many-conversations-at-once"></a>
### Les deux côtés parlent, de nombreuses conversations à la fois

En requête/réponse, seul le client peut envoyer en premier. Pour obtenir les événements du serveur, le client doit interroger le
serveur périodiquement, garder des requêtes ouvertes ou utiliser un second canal avec son propre protocole et sa propre
authentification. Les opérations parallèles deviennent des requêtes parallèles, et votre code doit les associer à leurs réponses
à la main.

Sur une connexion AdHoc, chaque branche nomme le côté qui envoie. `l`/`L` est l'hôte gauche, `r`/`R` est l'hôte droit, et
`_____lr_____` est l'un ou l'autre hôte. Un acteur de type groupe de fonctions donne à chaque côté des fonctions à sens unique,
disponibles à tout moment, sans instance d'acteur à créer ni à suivre :

```csharp
interface Notify : Actor
{
    [____________r<(Note, Alert)>]   // le serveur pousse, quand il le veut
    struct Messages { }

    [l____________<Flag>]            // l'appareil envoie, quand il le veut
    struct Flags { }
}
```

Plusieurs acteurs sur une connexion sont des conversations indépendantes. Par exemple, un transfert de fichier peut s'exécuter
dans un acteur et une discussion dans un autre, sur le même socket.

Là où le modèle requête/réponse convient, utilisez une méthode RPC comme `(L____________, Pong) ping(Ping req);`. Quand le pool a
des instances prêtes, aucun des deux côtés n'alloue d'objet acteur pour chaque appel. Le serveur peut aussi être le côté qui
envoie la requête.

![Deux chronologies. À gauche se trouve le modèle requête/réponse. Le client interroge le serveur encore et encore. Une interrogation ne trouve rien de nouveau. Puis un événement se produit sur le serveur, et l'événement attend (un sablier le montre) jusqu'à ce que l'interrogation suivante l'obtienne. L'alternative est un second canal avec son propre protocole et sa propre authentification. À droite se trouve une connexion AdHoc entre un appareil et un serveur. Les packs circulent dans les deux directions, mélangés, avec une couleur par conversation. Une authentification et un Reading sont dans Actor0. Note et Alert du serveur et un Flag de l'appareil sont dans le groupe de fonctions Notify. Job, Progress et Done sont dans une tâche avec états. Un appel ping a sa réponse Pong. Tout cela passe sur un seul socket, avec une seule authentification et sans interrogation périodique.](docs/img/readme-push-vs-request.fr-FR.svg)

→ MANUAL : [Branches et attributs de branche](MANUAL.fr-FR.md#branches-and-the-branch-attributes) ·
[Acteur de type groupe de fonctions](MANUAL.fr-FR.md#function-group-actor) ·
[Acteurs : des conversations indépendantes](MANUAL.fr-FR.md#actors-independent-conversations-on-one-connection) ·
[Méthodes RPC](MANUAL.fr-FR.md#rpc-methods) · [Quatre catégories d'acteur](MANUAL.fr-FR.md#four-kinds-of-actor)

<a id="a-conversation-with-rules-not-stateless-calls"></a>
### Une conversation avec des règles, pas des appels sans état

Un appel sans état transporte son propre contexte, donc chaque gestionnaire doit refaire les mêmes vérifications à la main. Ce
client est-il authentifié ? Cette étape est-elle autorisée maintenant ? S'agit-il d'une copie tardive d'une étape antérieure ?

Dans AdHoc, les règles font partie de la description. Les états sont des structures vides, et les branches déclarent quels packs
chaque côté peut envoyer et vers quel état mène chaque pack. Les deux hôtes reçoivent la même machine à états générée et passent
à l'état suivant sur le même pack, sans pack supplémentaire :

```csharp
interface Work : Actor
{
    int Actor.MaxActiveInstances => 4;   // jusqu'à quatre tâches à la fois sur une connexion

    [____________R<Running, Job>]        // le serveur démarre une tâche
    struct Start { }

    [l____________<Progress>]            // l'appareil signale la progression, autant de fois que nécessaire
    [L____________<End, Done>]           // ... et termine la tâche
    struct Running { }
}
```

L'état courant vérifie chaque pack avant son envoi. Si l'état n'autorise pas le pack, il refuse le pack avec
`DISCARDED_BYSTATE`. Côté réception, un ID inattendu va au gestionnaire d'erreurs du récepteur. Dans un acteur avec instances,
chaque pack a un epoch de 4 bits, et le récepteur utilise l'epoch pour abandonner les packs tardifs d'un état antérieur. Un
gestionnaire reçoit l'émetteur de l'état suivant, il ne peut donc répondre qu'avec les packs que l'état suivant autorise.
`[Deadline]` et `[Idle]` terminent une instance bloquée, mais laissent la connexion telle quelle.

Seul le côté qui **mène** un état peut faire passer la conversation à l'état suivant. Le meneur est le côté dont les branches
dans cet état ont une majuscule. L'autre côté ne peut envoyer que les packs de maintien de l'état. Deux meneurs dans un même état
provoquent une situation de concurrence, et AdHocAgent refuse un tel état :

```csharp
[l____________<Progress>]
[L____________<End, Done>]
[____________R<End, Abort>]    // ✗ "has transitions of both sides, L____________ and ____________R: one side leads a state"
struct Running { }

[l____________<Progress>]
[____________r<Abort>]         // ✓ le serveur demande seulement : Abort est un pack de maintien
[L____________<End, Done>]     //   et l'appareil, qui mène Running, le termine
struct Running { }
```

![À gauche se trouvent des appels sans état : trois requêtes (start, progress, done). Chaque requête fait les mêmes étapes écrites à la main, en orange, autour d'une action grise : charger la session, vérifier l'authentification, vérifier la phase, agir, enregistrer. À droite se trouve un acteur AdHoc. L'appareil et le serveur ont chacun une réplique de la même machine à états générée : Start, Running, End. Les deux côtés passent de Start à Running sur l'unique pack Job. Ils restent dans Running sur Progress. Sur Done, ils passent à End, ce qui libère la paire. En dessous se trouvent deux croix rouges. D'abord, un Done envoyé alors que l'acteur est encore dans Start est refusé avec DISCARDED_BYSTATE avant de partir. Ensuite, un pack tardif d'un état antérieur a un ancien epoch, et le récepteur l'abandonne.](docs/img/readme-conversation-vs-calls.fr-FR.svg)

→ MANUAL : [États](MANUAL.fr-FR.md#states-the-phases-of-a-conversation) ·
[Le côté qui mène un état](MANUAL.fr-FR.md#the-side-that-leads-a-state) ·
[Ce que le générateur produit pour les acteurs et les états](MANUAL.fr-FR.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline et Idle](MANUAL.fr-FR.md#per-instance-timers-deadline-and-idle)

<a id="sessions-and-delivery-that-survive-a-lost-socket"></a>
### Des sessions et une remise qui survivent à la perte d'un socket

Quand une connexion requête/réponse est coupée, le résultat de certaines requêtes est inconnu. Le serveur les a-t-il reçues ? Les
a-t-il appliquées ? Chaque nouvelle tentative peut causer un doublon, donc les services ajoutent des clés d'idempotence, des
tables de déduplication et une nouvelle authentification à chaque reconnexion.

`[Resumable(seconds)]` sépare une session de son socket. Si le socket d'un pair identifié est perdu et que votre code ne l'a pas
fermé, la session est suspendue. Les acteurs de la session, leurs états et tout ce que votre code leur a attaché restent, sans
socket et sans tampons. Le pair se reconnecte, s'authentifie comme d'habitude, revendique la session et continue dans le même
état.

`Resumable<HOST, PACKS>` ajoute la remise garantie pour les packs que vous nommez : ces packs arrivent une seule fois et dans
l'ordre, même après la perte d'un socket. Sur une connexion `[UDP(seconds)]`, tous les packs sont garantis dans les deux
directions, et vous listez seulement les packs qui peuvent être perdus.

```csharp
[Resumable(30 * 60)]                                                // une session perdue attend son pair 30 minutes
interface Link : Connects<Device, Server>
{
    // ... états et acteurs ...
    interface FromDevice : Resumable<Device, (Reading, Done)> { }   // ceux-ci arrivent une seule fois, dans l'ordre
}
```

Le code généré détecte et répare une liaison perdue sans aide de votre code :

```csharp
[ReceiveTimeout(30)]                    // un pair silencieux sur le socket pendant 30 s est parti (60 s si non déclaré)
interface Chat : Connects<Client, Server> { /* ... */ }
```

- **Une liaison calme n'est pas une liaison morte.** Vous n'écrivez pas de pulsation. Sur une liaison inactive, le pack de
  service généré `Pulse_` (un octet) indique au pair que la liaison est vivante. Une liaison qui transporte des packs n'envoie pas
  de `Pulse_`.
- **Le client se reconnecte automatiquement.** Un client appelle de nouveau, avec temporisation, si sa session suspendue doit
  encore envoyer des octets garantis. Il appelle aussi de nouveau si sa liaison devient presque trop lente pour être utilisée
  alors que la session en a besoin.

→ MANUAL : [Délais d'expiration de connexion](MANUAL.fr-FR.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[Quand le client rappelle de lui-même](MANUAL.fr-FR.md#when-the-client-dials-again-by-itself)

![Une session au-dessus de deux sockets. Le socket 1 est perdu alors que les packs 4 et 5 sont en transit. La session, avec son acteur dans l'état Working, est suspendue au plus pendant le nombre de secondes déclaré. Sur le socket 2, le pair s'authentifie et revendique la session. L'acteur continue dans le même état. Les packs 4 et 5 sont envoyés de nouveau depuis le journal de l'expéditeur, avant 6 et 7. Votre code voit chaque pack une seule fois, dans l'ordre.](docs/img/tldr-session.fr-FR.svg)

La garantie a un coût connu. L'expéditeur copie chaque pack garanti dans un journal. Les octets les plus récents sont en mémoire,
et le système les mappe sur un fichier. Les autres octets vont dans des fichiers de 4 MB, jusqu'à `resumable_megabytes` (par
défaut, 100 MB).

Sur le fil, le récepteur envoie un `Confirm_` pour chaque tranche de 64 KiB de packs garantis. `Confirm_` est un pack de service
qui n'est que son ID : 1 octet avec un ID d'un octet, environ 0.002 %. Les packs de service sont générés automatiquement pour le
projet, vous ne les déclarez donc pas. Le pack garanti lui-même ne transporte aucun octet pour la garantie. En requête/réponse,
les mêmes 64 KiB de mesures de 15 octets représentent 4 369 requêtes, et chaque requête attend sa propre réponse.

<details>
<summary>Le journal après un plantage ou une coupure de courant</summary>

Le journal est dans des fichiers dès le premier socket d'une session identifiée. Après un plantage, un arrêt forcé ou un
redémarrage, le processus suivant peut reprendre la session à partir de ces fichiers. La session continue alors à partir du point
où le dernier processus s'est arrêté. Si vous définissez `int resumable_sync_ms => 10;` à côté de `resumable_megabytes`, une
session peut continuer même après une coupure de courant. La bibliothèque d'exécution écrit alors le journal jusqu'au disque :

- quand un pack est complet et que la dernière synchronisation date de 10 ms ou plus,
- quand la file devient vide.

Sur un disque NVMe, une synchronisation coûte 0.3-0.5 ms, et rien ne l'attend. Avec `resumable_sync_ms`, une coupure de courant
ne peut faire perdre que les packs des 10 dernières ms, et le récepteur est informé que ces packs sont perdus. Sans
`resumable_sync_ms`, une coupure de courant termine la session.

</details>

![Le coût de la confirmation de 64 KiB de packs garantis de 15 octets, sous forme de deux barres sur une même échelle de 1 px pour 160 octets. Requête/réponse : 4 369 réponses d'au moins 27 octets chacune, 117 963 octets au total. AdHoc : un pack de service Confirm_, qui n'est que l'ID du pack. Cela fait 1 octet, environ 0.002 pour cent des données, et c'est plus fin qu'un pixel à cette échelle. Les packs de service sont générés pour le projet, et les packs eux-mêmes ne transportent aucun octet pour la garantie.](docs/img/readme-ack-cost.fr-FR.svg)

→ MANUAL : [Ce qu'est une session](MANUAL.fr-FR.md#what-a-session-is) · [Suspendre une session](MANUAL.fr-FR.md#parking-a-session) ·
[Identité et revendication](MANUAL.fr-FR.md#identity-and-reclaim) · [Remise garantie](MANUAL.fr-FR.md#guaranteed-delivery) ·
[Ce que coûte la garantie](MANUAL.fr-FR.md#what-the-guarantee-costs) · [Connexions UDP](MANUAL.fr-FR.md#udp-connections)

<a id="streams-instead-of-whole-bodies"></a>
### Des flux au lieu de corps entiers

Un corps requête/réponse est une unité entière. Le contenu binaire dans un corps de texte doit être encodé de nouveau, et base64
transforme 1 GiB en environ 1.33 GiB. Un flux en direct sans fin ne peut pas du tout entrer dans une requête.

Un champ `Stream` passe sur le fil sous forme de fragments : `[len][data] … [0x0000]`. La bibliothèque d'exécution lit votre
source directement dans le tampon du socket et écrit dans votre puits. L'expéditeur n'a pas besoin de la taille totale au départ,
et le flux se termine quand sa source se termine. Comme le tramage seul indique la fin du flux, un relais peut le transférer et
un magasin peut le conserver, et aucun des deux ne décode quoi que ce soit. Le tramage coûte 2 octets par fragment, environ
0.2 % avec des tampons de 1 KB. `[S(N)]` fixe un plafond pour le flux, et les deux côtés appliquent ce plafond.

```csharp
class Upload
{
    [D(+255)]          string name;
    [S(1_000_000_000)] Stream bytes;   // jusqu'à 1 GB, à travers les mêmes deux tampons du socket
}
```

![À gauche se trouve un fichier de 1 GiB sous forme de corps de texte. La barre devient un tiers plus longue quand base64 l'encode de nouveau. Le corps entier est dans une seule zone de mémoire, ou va dans un fichier temporaire. À droite se trouve le même fichier sous forme de champ Stream AdHoc. Votre source alimente un tampon de socket de taille fixe. Un train de fragments va vers votre puits, et le train se termine par le terminateur 0x0000. Chaque fragment est une longueur de 2 octets et environ un tampon de données. Une barrière de plafond de taille, S(N), se trouve devant le puits. Plus de N octets provoquent un échec, et les deux côtés le vérifient.](docs/img/readme-stream-vs-body.fr-FR.svg)

→ MANUAL : [Tramage des flux](MANUAL.fr-FR.md#stream-framing---chunked-and-interruptible) ·
[Le plafond de taille](MANUAL.fr-FR.md#the-size-cap-of-a-conduit---sn) ·
[Exemple détaillé : une archive de toute taille](MANUAL.fr-FR.md#worked-example---delivering-an-archive-of-any-size)

<a id="the-checks-a-server-would-write-by-hand"></a>
### Les vérifications qu'un serveur écrirait à la main

Un point de terminaison texte accepte n'importe quelle entrée, donc ses gestionnaires doivent vérifier beaucoup de choses :

- le type de message,
- si les champs sont présents et du bon type,
- les longueurs des chaînes et des listes,
- la taille du corps,
- si l'appel est autorisé maintenant,
- combien d'opérations un client exécute en même temps,
- les délais d'expiration.

Le client refait la moitié de ces vérifications.

Dans AdHoc, les déclarations deviennent des vérifications qui s'exécutent avant que votre gestionnaire reçoive le pack :

| Vérification | Provient de |
|:--|:--|
| quel message c'est | l'ID du pack.<br>Si le récepteur ne peut pas répartir un ID, il ferme la connexion comme une liaison perdue, et une session avec reprise est suspendue.<br>Sur une ligne série, le récepteur abandonne seulement cette trame. |
| champs présents, du bon type | la disposition elle-même : la description fixe les positions, les types et les bits de nullité |
| longueurs des chaînes et des collections | `[D(+N)]` et `[D(N)]`, 255 par défaut.<br>La bibliothèque d'exécution C# refuse une chaîne trop longue avant de l'allouer. |
| taille d'un flux brut | `[S(N)]`, des deux côtés |
| autorisé maintenant, non périmé | la garde d'état (`DISCARDED_BYSTATE` à l'envoi d'un pack) et l'epoch |
| concurrence | `MaxActiveInstances`.<br>Si un pair ouvre une instance de plus que la limite, le pair est considéré comme hostile, et la connexion est interrompue. |
| un pair ou une étape bloqués | `[ReceiveTimeout]` sur la connexion (un pair est parti) et sur un état (une étape n'est pas terminée), `[TransmitTimeout]`, `[Deadline]`, `[Idle]` |
| plages de valeurs | publiées comme constantes `MIN` / `MAX`.<br>Votre code doit quand même vérifier l'entrée avant un setter. |

![Un pipeline de réception simplifié, fait de barrières générées, de gauche à droite, entre les octets qui arrivent et votre gestionnaire. Barrière 1 : l'ID du pack est-il connu ? Barrière 2 : le pack est-il autorisé dans l'état courant ? Barrière 3 : l'instance d'acteur est-elle dans la limite MaxActiveInstances et sur l'epoch courant ? Barrière 4 : les chaînes, les collections et les flux sont-ils dans leurs limites déclarées ? Chaque barrière a une sortie rouge en dessous. Sortie 1 : la connexion est fermée comme une liaison perdue. Une session avec reprise est suspendue. Sur une ligne série, seule cette trame est abandonnée. Sortie 2 : le gestionnaire d'erreurs reçoit un rapport. Sortie 3 : la connexion est interrompue, ou un pack périmé est abandonné. Sortie 4 : refusé comme un dépassement. Une bande de minuteries se trouve en dessous : ReceiveTimeout, TransmitTimeout, Deadline, Idle. À la fin, votre gestionnaire reçoit un pack typé et l'émetteur de l'état suivant.](docs/img/readme-checks.fr-FR.svg)

→ MANUAL : [Répartition par ID sur le fil](MANUAL.fr-FR.md#dispatch-by-wire-id-and-uniqueness) · [Chaînes](MANUAL.fr-FR.md#strings) ·
[Limites des collections](MANUAL.fr-FR.md#collection-limits-_defaultmaxlengthof) ·
[Ouvrir une instance d'acteur et sa limite](MANUAL.fr-FR.md#opening-an-actor-instance-and-its-limit) ·
[Délais d'expiration de connexion](MANUAL.fr-FR.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[Constantes de plage](MANUAL.fr-FR.md#range-constants-in-the-generated-code)

<a id="routing-paid-once-per-socket"></a>
### Un routage payé une seule fois par socket

Le modèle requête/réponse route chaque requête par hôte et par chemin, et la version va dans un segment du chemin ou dans un
en-tête. Un gestionnaire qui sert deux versions doit faire un branchement sur la version.

Un multiplexeur AdHoc sert de nombreuses connexions d'un hôte sur un seul port. Chaque socket commence par un octet : le mux id
de l'hôte qui appelle. Cet octet est envoyé une seule fois par socket, jamais pour chaque pack. Après cet octet, le socket est une
liaison ordinaire de sa connexion.

Une nouvelle génération d'un pair est un nouvel hôte avec sa propre connexion. L'ancienne génération reste figée, et un seul port
sert les deux générations. Par conséquent, un gestionnaire n'a jamais besoin de demander quelle version se trouve de l'autre côté.

```csharp
interface Port : Multiplex<(Link, LinkV1)> { }   // Device et DeviceV1 appellent le même port
```

Le même port peut aussi servir un navigateur. Ajoutez `HTTP<Host>` au multiplexeur : ce n'est pas une connexion, il indique que le
port envoie aussi la page de l'hôte et accepte son WebSocket. Un navigateur et les pairs natifs utilisent alors un seul port.

```csharp
interface LampPort : Multiplex<(Control, HTTP<Lamp>)> { }   // la page et le WebSocket pour un navigateur, TCP simple pour Panel
```

![En haut se trouve le modèle requête/réponse : une rangée de requêtes. Chaque requête commence par le même bloc de routage gris avant son corps : méthode, chemin avec un segment de version, hôte. En bas se trouve AdHoc. Un port multiplexé lit un octet, le mux id de l'hôte appelant, pour chaque socket et donne le socket à sa connexion. L'octet de Device va à Link, et l'octet de DeviceV1 va au LinkV1 figé. Ensuite, le socket ne transporte que des packs.](docs/img/readme-route-once.fr-FR.svg)

→ MANUAL : [Le premier octet d'un socket multiplexé](MANUAL.fr-FR.md#the-first-byte-of-a-multiplexed-socket) ·
[Le mux id d'un hôte](MANUAL.fr-FR.md#the-mux-id-of-a-host) ·
[HTTP sur un port multiplexé](MANUAL.fr-FR.md#http-on-a-multiplexed-port) ·
[Plusieurs générations derrière un seul port](MANUAL.fr-FR.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[Une nouvelle génération est un nouvel hôte](MANUAL.fr-FR.md#a-new-generation-is-a-new-host)

<a id="middle-tiers-that-carry-what-they-cannot-read"></a>
### Des niveaux intermédiaires qui transportent ce qu'ils ne peuvent pas lire

En requête/réponse, un proxy au milieu déchiffre généralement le trafic et lit toutes les données qui le traversent. Un magasin
qui conserve des messages les analyse, ou les conserve en texte et les analyse de nouveau à chaque lecture.

AdHoc procède autrement :

- **Un seul attribut chiffre le transport.** Placez `[Noise]` sur une connexion : `[Noise(NoiseAttribute.Pattern.NK)]`, `IK`,
  `XX` ou `KK`. Les deux extrémités de la connexion conviennent alors de clés lors d'une négociation Noise et scellent chaque
  enregistrement avec ChaCha20-Poly1305. Les clés statiques vous appartiennent : la région générée « The keys of Noise » les
  renvoie, depuis un fichier ou depuis l'environnement. Sans `[Noise]`, le transport n'a aucun coût supplémentaire. TLS se place
  sous le transport, et aussi sous `[Noise]`. Votre code choisit TLS pour chaque connexion :
  [Chiffrement et authentification](MANUAL.fr-FR.md#encryption-and-authentication).
- **TLS ou Noise est une question de confiance, pas de cryptographie.** TLS est un bon choix quand les côtés ne se connaissent
  pas. Ils tirent alors leur confiance d'un tiers : certificats, autorités de certification, noms de domaine. Noise est un bon
  choix quand les deux extrémités vous appartiennent et que vous fournissez vous-même les clés. Les clés sont intégrées au client,
  ou arrivent avec l'adresse que le client appelle. Vous n'avez alors aucun certificat à renouveler, et aucune version ni aucun
  algorithme de chiffrement dont il faut convenir. TLS avec un certificat épinglé donne le même type de confiance, mais demande
  plus de maintenance : [Choisir ce qu'il faut activer](MANUAL.fr-FR.md#choosing-what-to-switch-on).
- **La compression et le chiffrement du contenu sont des déclarations.** `[Zstd]`, `[ChaCha20]` et vos propres étages sont des
  attributs sur un champ, un pack ou une connexion. Si un pack ne peut jamais dépasser 1024 octets (la limite par défaut),
  AdHocAgent retire son étage de compression.
- **Un relais transfère des octets scellés.** Sur une connexion virtuelle, la chaîne s'étend d'une extrémité à l'autre. Le
  relais généré transfère les octets sans schéma, sans clé et avec une mémoire constante.
- **Un magasin conserve ce qu'il ne peut pas lire.** Avec un trim, un magasin peut conserver une charge utile sous forme
  d'octets bruts, même quand la charge utile est compressée et chiffrée. Le côté distant reçoit quand même l'objet typé.
- **Les coûts sont connus.** Un algorithme de chiffrement par pack ajoute 12 octets en clair à chaque pack. `[ChaCha20]` seul
  donne la confidentialité, mais pas l'intégrité.

→ MANUAL : [Clés d'un algorithme de chiffrement](MANUAL.fr-FR.md#keys-of-a-cipher) · [Étages intégrés](MANUAL.fr-FR.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[Ce que garantissent les étages intégrés](MANUAL.fr-FR.md#what-the-built-in-stages-guarantee) ·
[Connexions virtuelles et relais](MANUAL.fr-FR.md#virtual-connections-and-relays) · [Trims](MANUAL.fr-FR.md#trims)

<a id="where-text-and-requestresponse-still-win"></a>
### Là où le texte et le modèle requête/réponse restent gagnants

Un protocole binaire avec des champs identifiés par leur position a des coûts réels :

- **Les octets ne se décrivent pas eux-mêmes.** Sur le fil, seuls un ID de pack et les positions des champs identifient les
  données. Sur un port multiplexé, un octet, le mux id de l'hôte, identifie aussi le pair. Sans la description, vous ne pouvez pas lire un paquet
  capturé.
- **Vous ne pouvez pas ajouter un champ sur place.** Si vous ajoutez, supprimez ou réordonnez un champ, vous obtenez un autre
  pack, et vous devez générer de nouveau et déployer les deux extrémités ensemble. Les pairs que vous ne pouvez pas mettre à jour
  restent sur une génération figée. Cela fonctionne pour des pairs que vous pouvez énumérer, mais pas pour un écosystème ouvert
  avec un nombre quelconque de générations.
- **Un varint a besoin de sa base au bon endroit.** Avec sa base au mauvais endroit, un varint peut coûter plus qu'un champ de
  largeur fixe. Pour des valeurs réparties uniformément sur une plage, utilisez `[MinMax]`, pas un varint. Un varint n'apporte un
  avantage que là où les valeurs se regroupent ([Moins d'octets sur le fil](#fewer-bytes-on-the-wire) montre les deux cas).

Le modèle requête/réponse en texte est le choix le plus simple dans ces cas :

- les API publiques pour des clients que vous ne connaissez pas,
- le trafic que des personnes examinent avec des outils génériques,
- les appels petits et rares.

Voir [Quand AdHoc n'est pas le bon outil](#when-adhoc-is-not-the-right-tool).

→ MANUAL : [Comment les packs et les pairs sont distingués](MANUAL.fr-FR.md#how-packs-and-peers-are-told-apart-on-the-wire) ·
[L'ordre des champs fait partie du format sur le fil](MANUAL.fr-FR.md#the-order-of-fields-is-part-of-the-wire-format) ·
[Quand des générations séparées conviennent](MANUAL.fr-FR.md#when-separate-generations-fit) · [Quand varint perd](MANUAL.fr-FR.md#when-varint-loses)

<a id="packs-that-cost-almost-nothing"></a>
## Des packs qui ne coûtent presque rien

*Comment AdHoc rend un pack peu coûteux. Un pack peut se réduire à son ID, ses petites valeurs peuvent partager des bits, et il
peut être un nombre ou n'avoir aucun objet.*

D'habitude, un pack est un objet : l'expéditeur l'alloue, le remplit et le sérialise, puis le récepteur analyse les octets pour
en faire un autre objet. Là où les données le permettent, AdHoc supprime ce coût, et le générateur prend la plupart de ces
décisions pour vous.

| Quoi | Ce que c'est | Sur le fil | En mémoire |
|:--|:--|:--|:--|
| [Pack vide](#empty-packs-a-message-that-is-only-its-id) | un pack sans champs qu'une branche envoie | uniquement son ID de pack | aucune allocation pour chaque pack |
| [Champs de bits](#bit-fields-small-values-share-the-packs-bits) | chaque champ dont les codes tiennent sur 7 bits : `bool`, `bool?`, petites énumérations et plages | 1 à 7 bits chacun, regroupés | dans le pack, lus comme des valeurs ordinaires |
| [Value Pack](#value-packs-a-pack-that-is-a-number) | un pack dont les champs tiennent sur 64 bits | son ID et ses bits, arrondis à des octets entiers | un seul entier : aucun objet, aucun pointeur |
| [Pack vide avec en-tête](#beyond-64-bits-an-empty-pack-with-a-header) | des valeurs trop larges pour un Value Pack, envoyées seules comme champs d'en-tête d'un pack vide | son ID et les bits de l'en-tête | aucun objet<br>les valeurs dans la file d'envoi<br>une vue sur le tampon de réception |
| [Pack sans implémentation](#packs-without-implementation-straight-into-your-own-structures) | une interface sur vos propres objets | les mêmes octets que tout autre pack | aucun objet généré : les octets vont directement dans vos structures |

<a id="empty-packs-a-message-that-is-only-its-id"></a>
### Packs vides : un message réduit à son ID

Un **pack vide** est une classe sans champs qu'une branche envoie. Souvent, la seule information est qu'une chose s'est produite :
un événement, une commande, un accusé de réception ou une transition d'état. Dans ce cas, le pack vide lui-même est l'information :

```csharp
/// <see cref="InCS"/>
struct Server : Host
{
    public class Shipped { }        // un pack vide : l'événement lui-même
}

interface Link : Connects<Client, Server>
{
    [L____________<Waiting, Client.Order>]
    struct Start { }

    [____________R<Start, Server.Shipped>]      // le pack vide fait avancer la conversation
    struct Waiting { }
}
```

![Trois panneaux. Vous déclarez public class Shipped { } sans champs, et la branche [____________R<Start, Server.Shipped>] sur l'état Waiting. Cette branche est une transition sans données. Sur le fil, un pack ordinaire est un ID suivi de ses champs. Un pack vide n'est que l'ID : un octet tant que les ID de la connexion y tiennent. Le récepteur généré est Shipped.Handler.ONE, l'unique instance, sans rien à lire. Le pack fait passer la machine à états de Waiting à Start, sans allocation pour chaque pack. En dessous : un million de packs Shipped coûtent un million d'ID sur le fil et aucun objet. Comme type de champ, un pack vide devient un bool : présent ou absent. Une classe vide qu'aucune branche n'envoie est un ensemble de constantes, pas un pack.](docs/img/readme-empty-pack.fr-FR.svg)

- **Seul l'ID passe sur le fil.** Tous les ID de pack d'une connexion ont la même largeur fixe : un octet tant que le plus grand ID
  tient sur un octet. Un pack vide n'ajoute rien après l'ID.
- **Rien n'est alloué.** Un million de packs `Shipped` coûtent un million d'ID sur le fil et aucun objet en mémoire.
- **Un pack vide fait avancer la machine à états.** Dans une branche, un pack vide est une transition sans données (`Waiting` →
  `Start` ci-dessus). Le code généré aux deux extrémités le vérifie comme tout autre pack.
- **Comme type de champ, un pack vide devient `bool`.** Un champ dont le type est un pack vide ne peut être que présent ou absent,
  donc AdHocAgent remplace le type par `bool` et affiche un avertissement. Une classe vide qu'aucune branche n'envoie n'est pas un
  pack mais un ensemble de constantes : un endroit pour des constantes et des déclarations imbriquées.

→ MANUAL : [Packs vides](MANUAL.fr-FR.md#empty-packs) · [Un pack vide comme type de champ](MANUAL.fr-FR.md#an-empty-pack-as-a-field-type)

<a id="bit-fields-small-values-share-the-packs-bits"></a>
### Champs de bits : les petites valeurs partagent les bits du pack

Dans **n'importe quel** pack, un petit champ n'a pas son propre octet. Un champ est petit quand toutes ses valeurs tiennent sur
7 bits, et pour un champ optionnel, « absence » compte comme une valeur de plus. Les petits champs vont dans le **stockage de
bits** du pack, où leurs bits sont regroupés. Le total n'est arrondi à des octets entiers qu'une seule fois, pour tout le pack.

```csharp
enum Gear { Park, Drive, Reverse }

public class Status
{
    long                    at;         // 8 octets, fixe
    bool                    ignition;   // 1 bit
    bool?                   door_open;  // 2 bits : false, true, absence
    Gear                    gear;       // 2 bits : 3 valeurs
    Gear?                   wanted;     // 2 bits : 3 valeurs + absence
    [MinMax(0, 100)] byte   fuel_pct;   // 7 bits : 101 valeurs
    [MinMax(-20, 20)] sbyte tilt;       // 6 bits : 41 valeurs
    [D(+32)] string         driver;     // une chaîne : pas un champ de bits
}
```

![En haut : le pack Status sur le fil. Il a son ID et les 8 octets du champ long at. Viennent ensuite 3 octets de stockage de bits, un octet de bits de nullité et la chaîne driver. En dessous, une vue agrandie montre le stockage de bits : 24 bits sur trois octets. Le bit 0 est le premier, et les champs sont dans l'ordre de déclaration. Champ ignition : 1 bit (bool). Champ door_open : 2 bits (bool? : false, true, absence). Champ gear : 2 bits (Gear). Champ wanted : 2 bits (Gear?). Champ fuel_pct : 7 bits (0 à 100), qui continuent dans l'octet 1. Champ tilt : 6 bits (-20 à 20), qui continuent dans l'octet 2. Ensuite, 4 bits ne sont pas utilisés. Chaque champ contient son code, qui est la valeur moins min. « Absence » est un code de plus dans le champ. En bas : six petits champs d'un octet chacun prendraient 6 octets. Dans le stockage de bits, ils prennent 3 octets, et 20 bits sont utilisés.](docs/img/readme-bit-storage.fr-FR.svg)

- **Ce qui devient un champ de bits :**
  - `bool` (1 bit),
  - `bool?` (2 bits : false, true, absence),
  - une énumération d'au plus 128 codes (pour une énumération optionnelle, le code de l'« absence » est l'un de ces 128),
  - un nombre dont l'étendue `[MinMax]`, plus un pour l'« absence » si le nombre est optionnel, reste inférieure à 128.

  Le champ prend le plus petit nombre de bits qui contient son plus grand code.
- **L'« absence » coûte un code, pas un octet.** Un champ de bits optionnel garde son absence comme un code de plus dans ses propres
  bits. `Gear?` avec trois valeurs prend toujours 2 bits.
- **C'est le pack qui fixe le nombre d'octets, pas le champ.** Les six petits champs ci-dessus prennent 20 bits, donc ensemble ils
  prennent 3 octets sur le fil.
- **Votre code voit des types ordinaires.** Les getters et les setters utilisent `bool`, `bool?`, `Gear` et `byte`. Les bits restent
  dans le code généré et sur le fil.

→ MANUAL : [Champs de bits](MANUAL.fr-FR.md#bit-fields-small-values-share-the-packs-bits) ·
[Restreindre un champ primitif avec MinMax](MANUAL.fr-FR.md#narrowing-a-primitive-field-with-minmax) ·
[Valeurs absentes sur le fil](MANUAL.fr-FR.md#absent-values-on-the-wire) ·
[La disposition d'un pack sur le fil](MANUAL.fr-FR.md#the-layout-of-a-pack-on-the-wire)

<a id="value-packs-a-pack-that-is-a-number"></a>
### Value Packs : un pack qui est un nombre

Un pack dont les champs tiennent ensemble sur 64 bits est un **Value Pack**. Le générateur le transforme en un seul entier, sans
objet, sans allocation sur le tas et sans indirection. C'est toujours vrai en C#, Java, Rust, Go, C++ et C, et en TypeScript tant
que le pack tient sur 53 bits. Vous ne marquez pas vous-même un Value Pack : le générateur le trouve.

```csharp
class Position                      // 48 bits : un Value Pack
{
    float x;
    byte  layer;
    byte  flags;
}

class Status                        // 6 bits : un Value Pack
{
    [MinMax(0, 7)] byte priority;   // 3 bits
    bool                is_leader;  // 1 bit
    [MinMax(0, 3)] byte mode;       // 2 bits
}

public class Order
{
    ulong              id;
    Status             status;      // 6 bits dans la commande
    Position           at;
    [D(16)] Position[] route;       // jusqu'à 16 Value Packs : 16 nombres, aucun objet
}
```

![À gauche : un pack ordinaire Point3 avec trois float, 96 bits. Un tableau de ces packs contient une référence pour chaque élément. Chaque référence pointe vers un objet distinct avec un en-tête et les champs x, y et z. Chaque élément coûte une allocation, un en-tête et un pointeur à suivre. À droite : le Value Pack Position avec un float x, un byte layer et un byte flags, 48 bits. Un tableau de ces packs est un tableau de nombres de 64 bits, avec x, layer et flags dans des emplacements fixes et 16 bits non utilisés. Chaque élément est un seul entier, sans objet ni pointeur, et il est copié par valeur. En bas : le même Value Pack dans trois langages, avec les mêmes octets sur le fil : l'ID du pack et 6 octets. En C#, c'est une partial struct Position sur un ulong Value, avec une propriété pour chaque champ. En Java, c'est @Position long pos, avec static get, set et New, et il n'y a jamais d'objet. En TypeScript, c'est type Position = number, et une classe seulement au-delà de 53 bits.](docs/img/readme-value-pack.fr-FR.svg)

- **Ce qui compte :**
  - `bool` : 1 bit,
  - les entiers, `float` et `double` : leur largeur, ou moins avec `[MinMax]`,
  - `char` : 16 bits,
  - une énumération : la largeur de son code,
  - `DateTime` : 64 bits,
  - un autre Value Pack : sa propre largeur.

  Un pack qui tient sur 64 bits uniquement grâce à ses plages `[MinMax]` est aussi un Value Pack. Les chaînes, les collections,
  `Binary` et les flux ne font jamais partie d'un Value Pack.
- **Sur le fil.** Quand vous envoyez un Value Pack seul, il passe sur le fil sous la forme de son ID et de ses bits, arrondis à des
  octets entiers. Par exemple, le propre pack `Progress` d'AdHoc, de 23 bits, prend un ID et 3 octets.
- **Le même pack dans tous les langages, avec les mêmes octets.** Par exemple :
  - C# : une `partial struct` sur un seul entier non signé, avec une propriété pour chaque champ.
  - Java : le pack est une annotation sur un type primitif, `@Position long`, avec des fonctions d'accès statiques. Le code généré ne crée jamais d'objet pour lui.
  - TypeScript : le pack *est* un `number` (une classe seulement au-delà de 53 bits).

  Le code qui utilise le pack est le même en Java et en TypeScript :

  ```java
  @Position long pos = Position.New.of( 1.5f, (char) 3, (char) 4 );   // champs dans l'ordre de déclaration
  pos = Position.set.x( pos, 2.5f );                                   // une valeur : le setter renvoie le nouveau pack
  float x = Position.get.x( pos );
  ```

- **Partout où un type peut aller.** Un Value Pack peut être un champ, un élément de tableau, une clé ou une valeur de Map, ou un
  élément de Set. Un tableau de Value Packs est un tableau de nombres. Un Value Pack nullable reçoit un code `NULL` situé hors de sa
  plage.
- **Aplatissement intelligent.** Un champ dont le type est un Value Pack à un seul champ reçoit le type de ce champ unique. Par
  exemple, si vous utilisez `class Temperature { float celsius; }` sous la forme `Temperature measurement;`, le générateur crée
  `float measurement`. Un champ nullable reste nullable.

→ MANUAL : [Value Packs](MANUAL.fr-FR.md#value-packs) · [Disposition d'un Value Pack](MANUAL.fr-FR.md#how-a-value-pack-is-laid-out) ·
[Aplatissement intelligent](MANUAL.fr-FR.md#smart-flattening) ·
[Le Value Pack généré dans chaque langage](MANUAL.fr-FR.md#the-generated-value-pack-in-each-language) ·
[Utiliser un Value Pack en Java et en TypeScript](MANUAL.fr-FR.md#working-with-a-value-pack-in-java-and-typescript)

<a id="beyond-64-bits-an-empty-pack-with-a-header"></a>
### Au-delà de 64 bits : un pack vide avec un en-tête

Un Value Pack ne peut pas dépasser 64 bits. Trois coordonnées (`float x, y, z`, 12 octets) forment un pack ordinaire, qui coûte un
objet pour chaque pack que vous envoyez. Pour éviter ce coût, utilisez un **pack vide** qui transporte les valeurs dans un
**en-tête**.

```csharp
class Position { }                              // un pack vide : seul son ID circule

interface Link : Connects<Station, Drone>
{
    class XYZ : HeaderFor<Position>             // les coordonnées voyagent dans l'en-tête
    {
        public float x;
        public float y;
        public float z;
    }

    [____________r<Position>]
    struct Live { }
}
```

![Deux rangées. En haut : un pack ordinaire Point3 avec trois float. L'expéditeur crée new Point3(), un objet pour chaque message, et la file contient une référence. Le fil transporte l'ID du pack et x, y, z. Le récepteur crée un autre new Point3() avant le gestionnaire. En bas : un pack vide Position avec l'en-tête XYZ : HeaderFor<Position>, qui contient float x, y et z. L'appel send(x, y, z, ...) fournit trois nombres, et la file contient les valeurs. Le fil transporte les mêmes octets : l'ID du pack et 12 octets. Le récepteur donne au gestionnaire une vue d'en-tête XYZ sur le tampon de réception, et le gestionnaire y lit x(), y() et z(). En dessous : il n'y a d'objet d'aucun côté. Les champs d'en-tête sont des types primitifs simples qui ne sont pas nullables, et MinMax est permis. Lisez les valeurs dans le gestionnaire, car le pack suivant écrase la vue.](docs/img/readme-header-trick.fr-FR.svg)

- **Envoyé sous forme de nombres.** Le `send` généré de `Position` prend `x`, `y` et `z` comme paramètres et les place sous forme de
  valeurs dans la file d'envoi de la connexion. Aucun objet pack n'est créé, car un pack vide n'a pas d'objet.
- **Reçu sous forme de vue.** Le côté récepteur ne crée pas non plus d'objet. Son gestionnaire reçoit l'en-tête sous forme de vue sur
  le tampon de réception et y lit directement `x()`, `y()` et `z()`. Lisez les valeurs dans le gestionnaire, car le pack suivant les
  écrase.
- **Les mêmes octets.** Sur le fil, le pack est son ID et 12 octets, le même coût qu'un pack `{ float x, y, z; }`. Comme tout champ,
  un champ d'en-tête peut être plus étroit avec `[MinMax]`.
- **Les règles des en-têtes s'appliquent.** Les champs d'en-tête sont des types primitifs simples qui ne sont pas nullables : `bool`,
  entiers, `float`, `double`. Les chaînes, les tableaux et les packs imbriqués ne sont pas permis. Un en-tête que vous déclarez dans
  une connexion va dans les deux sens sur cette connexion.

→ MANUAL : [Un pack vide avec un en-tête](MANUAL.fr-FR.md#an-empty-pack-with-a-header-values-without-an-object) ·
[En-têtes de pack](MANUAL.fr-FR.md#pack-headers-headerfor) · [Packs vides](MANUAL.fr-FR.md#empty-packs)

<a id="packs-without-implementation-straight-into-your-own-structures"></a>
### Packs sans implémentation : directement dans vos propres structures

Vous pouvez obtenir chaque pack **avec** une implémentation ou **sans**, et vous faites ce choix pour chaque hôte, langage, pack et
même champ. Avec une implémentation (`+`, par défaut), le générateur crée une classe qui contient les données. Sans implémentation
(`-`), le générateur crée seulement une interface, et vos propres objets l'implémentent :

- Quand un pack est reçu, l'analyseur appelle l'un de vos **setters** pour chaque champ, au moment où il décode ce champ depuis le
  tampon du socket.
- Quand un pack est envoyé, le sérialiseur appelle l'un de vos **getters** pour chaque champ, au moment où il écrit ce champ dans le
  tampon du socket.

Aucun objet généré n'est alloué, et aucun des deux côtés ne garde de copie du pack. Les données vont du tampon du socket directement
dans vos structures : vos enregistrements, colonnes, tampons circulaires et collections. Quand vous envoyez, les données reviennent
de ces structures directement dans le tampon du socket.

![Deux rangées. Chaque rangée montre les deux sens d'un pack. Rangée du haut, concret (+) : le tampon de réception donne les octets à l'analyseur généré. L'analyseur remplit un objet pack généré, puis votre code le lit. Pour envoyer, votre code remplit un objet pack généré, et le sérialiseur le copie dans le tampon d'envoi. Rangée du bas, abstrait (-) : l'analyseur appelle des setters sur votre propre objet, champ par champ, à l'arrivée des octets. Pour envoyer, le sérialiseur appelle des getters sur votre objet, champ par champ. Dans les deux sens, il n'y a pas d'objet pack généré.](docs/img/dev-10-impl-modes.fr-FR.svg)

```csharp
/// <see cref='InJAVA'/>--          // Java : tous les packs de cet hôte sans implémentation
struct Broker : Host { }
```

Le premier caractère après le marqueur de langage fixe qui détient les données, et le second fixe si le générateur crée les méthodes
d'égalité et de hachage. `++` et `+-` sont concrets, et `-+` et `--` sont abstraits. Ensuite, votre code indique à l'`_Allocator`
généré lequel de vos objets reçoit chaque pack :

```java
Broker._Allocator.DEFAULT.new_Producer_Append = receiver -> myLog.nextSlot();   // un Producer.Append entrant arrive dans votre objet
```

- **Les tableaux arrivent par fenêtres.** Votre code reçoit un tableau d'éléments d'un octet (`Binary`, `byte`, une énumération d'un
  octet) sous forme de fenêtres du tampon de réception lui-même. Votre code peut alors copier un bloc complet dans son tampon
  circulaire, sa colonne ou son fichier en une seule opération. Les tableaux d'éléments plus larges qui passent sur le fil tels qu'ils
  sont stockés arrivent par fenêtres d'éléments complets. Les éléments regroupés en bits arrivent par groupes complets de huit.
- **Un seul modèle, pas deux.** Un hôte de base de données, un courtier ou une bibliothèque cliente garde ses propres structures et
  reçoit une couche réseau. Il n'a besoin ni d'un second modèle à synchroniser ni d'une conversion de chaque pack dans chaque sens.
- **Pour chaque hôte, pas pour chaque protocole.** Le même pack peut être abstrait sur l'hôte qui le relie à un système existant et
  concret sur un nouveau client. Les octets sur le fil sont les mêmes dans les deux cas.

→ MANUAL : [Modificateurs d'implémentation](MANUAL.fr-FR.md#implementation-modifiers-who-holds-the-data) ·
[Choisir + ou -](MANUAL.fr-FR.md#choosing--or---generated-objects-or-your-own-structures) ·
[Gestion de l'implémentation](MANUAL.fr-FR.md#implementation-management-host-pack-and-field-rules) ·
recette [R15. Ingérer directement dans vos propres structures de données](#r15-ingest-straight-into-your-own-data-structures)

<a id="virtual-connections-through-hosts-that-cannot-read"></a>
## Connexions virtuelles : à travers des hôtes qui ne peuvent pas lire

*Deux hôtes communiquent comme s'ils avaient une connexion directe, mais leurs octets passent par des relais qui ne les analysent
pas et ne détiennent pas les clés.*

Certains hôtes ne peuvent atteindre leur pair qu'à travers un hôte intermédiaire. Par exemple :

- Un navigateur n'atteint un serveur qu'à travers une passerelle.
- Un technicien n'atteint un véhicule qu'à travers le backend.
- Un appareil derrière un NAT n'est joignable qu'à travers un courtier.

D'habitude, l'hôte intermédiaire décode chaque message et l'encode de nouveau, donc il lui faut chaque schéma, chaque clé et de la
mémoire pour le plus grand message. Vous devez aussi le reconstruire après chaque modification du protocole. Avec AdHoc, vous
déclarez les deux extrémités et les hôtes entre elles. Chaque hôte intermédiaire reçoit un **Relay** généré qui transfère les octets
mais ne les lit pas :

```csharp
interface ViewerToEdge : Connects<Viewer, Edge> { [_____lr_____<Beat>] struct One { } }   // tronçons physiques
interface EdgeToHub    : Connects<Edge, Hub>    { [_____lr_____<Beat>] struct One { } }
interface HubToServer  : Connects<Hub, Server>  { [_____lr_____<Beat>] struct One { } }

[Zstd, ChaCha20]                                                        // de bout en bout : les relais transportent du texte chiffré
interface ViewerToServer : VirtuallyConnects<Viewer, Server, (Edge, Hub)>
{
    [L____________<Live, WatchSub>]
    struct Start { }

    [____________r<WatchEvent>]
    [L____________<Start, WatchUnsub>]
    struct Live { }
}
```

Avec `ADHOC_VERBOSE=1`, AdHocAgent affiche la route qu'il a trouvée : `The virtual connection ViewerToServer (…) is routed Viewer → Edge →
Hub → Server over ViewerToEdge + EdgeToHub + HubToServer`.

![Quatre hôtes alignés. Viewer : un navigateur en TypeScript. Edge : une passerelle publique en Java. Hub : un routeur interne en Java. Server : privé, en Java. Tronçons physiques : WebSocket de Viewer à Edge, et TCP d'Edge à Hub et de Hub à Server. Edge et Hub exécutent chacun un Relay généré. Au-dessus, un arc violet en tirets relie Viewer et Server. C'est ViewerToServer, une seule connexion de bout en bout, avec les mêmes acteurs, machines à états, RPC et sessions que sur une liaison directe. Les deux points de terminaison détiennent les acteurs, les états et les packs, et ils exécutent la chaîne Zstd et ChaCha20. Sous les tronçons : chaque tronçon physique transporte des fragments scellés de nombreux tunnels. Chaque fragment commence par un ID de tunnel (un octet pour MaxTunnels 256). Après l'ID viennent des octets que le relais ne décode jamais. Trois faits. Premièrement, le relais ne détient ni schéma ni clés, et il utilise une seule zone de mémoire pour une charge utile de toute taille. Deuxièmement, après une modification du protocole, vous reconstruisez les deux points de terminaison, et les relais restent tels quels. Troisièmement, une chaîne sur la connexion ne s'exécute qu'à ses deux extrémités : ChaCha20 dissimule, et un MAC ajoute l'intégrité.](docs/img/readme-vc-overview.fr-FR.svg)

- **Une connexion ordinaire, de bout en bout.** `Viewer` et `Server` reçoivent les mêmes packs, acteurs, machines à états, RPC,
  échéances, groupes et remise garantie que sur une connexion directe. Les hôtes intermédiaires ne font pas partie de la conversation.
- **Des relais qui ne peuvent pas lire.** Chaque hôte du `PATH` reçoit un `Relay` généré. Le relais déplace les fragments du tunnel
  d'une connexion à l'autre et ne les décode pas. Il n'a ni schéma des packs transportés, ni clés, ni tampon pour un message complet.
  Une charge utile de toute taille passe en mémoire constante. Une extrémité distante lente ralentit aussi l'extrémité proche, donc
  l'hôte intermédiaire ne se remplit pas de données.
- **Après une modification du protocole, reconstruisez seulement les points de terminaison.** Les relais ne savent rien des packs qui les
  traversent, donc vous ne générez ni ne déployez à nouveau les relais quand ces packs changent.
- **Compression et chiffrement de bout en bout.** Une chaîne sur la connexion virtuelle ne s'exécute qu'à ses deux extrémités, donc
  avec `[Zstd, ChaCha20]` ci-dessus, les relais transportent du texte chiffré compressé. `ChaCha20` dissimule mais n'authentifie
  pas. Pour l'intégrité, ajoutez votre propre étage MAC.
- **De nombreux tunnels sur une même connexion porteuse.** Les octets d'une connexion virtuelle entre ses deux hôtes forment un
  **tunnel**, et de nombreux tunnels partagent les tronçons physiques. `MaxTunnels` fixe combien de tunnels peuvent être ouverts en
  même temps, ainsi que la largeur de l'ID de tunnel sur le fil :

  | `MaxTunnels` | ID de tunnel |
  |:--|:--|
  | 1 | pas d'ID |
  | 256 (par défaut) | un octet |
  | 65 536 | deux octets |

- **De nombreux sauts, dans n'importe quel ordre.** `PATH` est un hôte ou un tuple d'hôtes, dans n'importe quel ordre. À partir de
  ces hôtes, AdHocAgent trouve l'unique chaîne physique de `L` à `R`. Il arrête l'exécution si la chaîne n'existe pas, est ambiguë
  ou passe deux fois par un même hôte.
- **Uniquement un tube.** Un `VirtuallyConnects` au corps vide est un tunnel d'octets bruts pour un protocole qui vous est propre.

Où c'est utile : [R6. Une passerelle qui n'a jamais besoin d'une mise à jour de schéma](#r6-a-gateway-that-never-needs-a-schema-update) ·
[R3. Un seul port public pour de nombreux services](#r3-one-public-port-for-many-services) ·
[R17. Un niveau intermédiaire aveugle à la charge utile](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing).

→ MANUAL : [Connexions virtuelles et relais](MANUAL.fr-FR.md#virtual-connections-and-relays) ·
[Déclarer une connexion virtuelle](MANUAL.fr-FR.md#declaring-a-virtual-connection) ·
[Comment l'agent trouve la route](MANUAL.fr-FR.md#how-the-agent-finds-the-route) ·
[MaxTunnels et MaxStream_KiloBytes](MANUAL.fr-FR.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay : la primitive d'exécution sur un hôte relais](MANUAL.fr-FR.md#relay-the-runtime-primitive-on-a-relay-host) ·
[Chaînes de transformation sur un tunnel](MANUAL.fr-FR.md#transform-chains-over-a-tunnel)

<a id="why-generate-code-from-a-description"></a>
## Pourquoi générer le code à partir d'une description

*Comme d'autres générateurs de code, AdHoc génère du code à partir d'une description dans un langage dédié (DSL), et les avantages
connus de cette méthode s'appliquent. Mais une description AdHoc couvre tout le système, pas seulement ses messages, donc les
avantages vont plus loin.*

Quand vous écrivez un protocole à la main, vous l'écrivez de nombreuses fois :

- un encodeur et un décodeur pour chaque message dans chaque langage,
- un switch de répartition pour chaque connexion,
- une machine à états de chaque côté,
- le code de reconnexion et de retransmission.

Tout ce code doit rester en accord. Avec une description, vous déclarez tout une seule fois, et un générateur écrit le code. Le
tableau montre ce que signifient dans AdHoc les quatre avantages habituels du code généré à partir d'une description en DSL :

| Avantage habituel | Dans AdHoc |
|:--|:--|
| Moins de code à écrire à la main | Vous n'écrivez à la main ni sérialiseurs, ni analyseurs, ni répartition, ni machines à états, ni gestion des sessions. Votre code va dans des points d'injection marqués. |
| Moins de bugs | Avant que quoi que ce soit ne quitte votre ordinateur, AdHocAgent compile la description et la vérifie par rapport à toutes les règles d'AdHoc. Le générateur crée les deux extrémités d'une connexion à partir de la même déclaration. |
| La même implémentation partout | Une seule description fournit le code de chaque hôte, dans chaque langage de cet hôte (C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart et Python). Tout ce code écrit les mêmes octets. |
| Un seul endroit à modifier | Vous modifiez la description, voyez quels hôtes la retouche affecte, générez de nouveau le code et le déployez. Votre propre code reste en place. |

![Une seule description, de gauche à droite. Une carte orange : MyProtocol.cs, un seul fichier C#. Il déclare les packs et les champs, les hôtes et les langages, les connexions, les acteurs, les états et les branches, les sessions et les packs garantis, les flux, les chaînes et les trims, les connexions virtuelles et les ports. Un cadre gris AdHocAgent : sur votre ordinateur, Roslyn compile le fichier. AdHocAgent le vérifie par rapport à toutes les règles d'AdHoc et écrit les tables de numéros dans le fichier. À la première erreur, l'exécution s'arrête et rien n'est téléversé. Un cadre violet de générateur dans le cloud : du code pour chaque hôte dans chaque langage de cet hôte. Trois cartes jaunes d'hôte : Device en C#, Server en Java, Browser en TypeScript. Chaque carte a le même pack Reading, les mêmes constantes MIN, MAX et STR_LEN_MAX, la même machine à états et la même bande de 15 octets. En bas, un chemin en tirets revient de la description vers les hôtes pour chaque modification ultérieure. Vous modifiez MyProtocol.cs, AdHocAgent .cs~ affiche les hôtes que la retouche affecte, vous générez de nouveau le code et vous le déployez. La fusion intelligente conserve votre code.](docs/img/readme-one-description.fr-FR.svg)

<a id="what-you-write-and-what-is-generated"></a>
### Ce que vous écrivez et ce qui est généré

Le code d'un hôte a trois parties :

| Partie | Ce qu'elle contient |
|:--|:--|
| le code généré | les packs avec leurs sérialiseurs et leurs analyseurs, les classes de connexion avec leur émetteur et leur récepteur, les acteurs avec leurs états et la répartition des packs, les constantes |
| la bibliothèque d'exécution | les transports (TCP, WebSocket, UDP), les tampons, les collections, la compression et les algorithmes de chiffrement |
| votre code | deux endroits : les points d'injection dans les fichiers générés, et le code autour du code généré |

Dans les points d'injection, votre code définit :

- ce que signifie un pack reçu,
- ce qui démarre quand l'acteur entre dans un état,
- ce que fait un délai d'expiration.

Autour du code généré, votre code crée les transports, se connecte, envoie des packs et possède vos structures de données.
L'exemple ci-dessous est un point d'injection dans le code C# généré du propre protocole d'AdHoc :

```csharp
case Agent.AdHocProtocol.Server_.Info.__id_:
    actor.OnNewState(conn, CLOSE_.ONE);     // généré : la machine à états a avancé
#region> Info OnReceived Event
    // votre code : ce que signifie ici la réception de Info
#endregion> ĀĄÿĀĄ.OnReceivedEvent
```

Les lignes entre `#region>` et `#endregion>` sont à vous. Le déploiement suivant utilise les caractères après `#endregion>` pour
retrouver ces lignes.

Pour savoir par où commencer, demandez au déploiement la **démo** d'un hôte : `demo.cs` en C#, `demo.ts` en TypeScript, un dossier
`demo/` en Java. La démo montre les méthodes que vous devez fournir, un transport prêt à l'emploi et les packs que la démo envoie
([Ce qu'AdHoc génère pour chaque hôte](MANUAL.fr-FR.md#what-adhoc-generates-for-each-host)).

Vous pouvez aussi travailler sans objets générés : pour chaque hôte, langage, pack et champ, vous choisissez concret ou abstrait. Un
pack concret est une classe qui contient les données, et un pack abstrait est une interface que vos propres structures implémentent.
Pour un pack abstrait, le code généré lit vos objets et écrit directement dans ceux-ci. Les octets sur le fil sont les mêmes dans les
deux cas.

![Un programme hôte sous forme de pile de blocs. Une fine couche orange en haut : votre code autour du code généré. Il crée les transports, se connecte, envoie et détient vos structures de données. Un grand bloc jaune : le code généré. Il contient les packs avec les sérialiseurs et les analyseurs, la connexion avec l'émetteur et le récepteur, et les acteurs avec les états et la répartition. Il contient aussi les gardes d'état, les epochs et les délais d'expiration, les sessions et la remise garantie, et des constantes telles que MIN, MAX et STR_LEN_MAX. Trois de ces parties ont de petites encoches orange. Ce sont les points d'injection, où votre code définit ce que signifie un pack, ce que démarre un état et ce que fait un délai d'expiration. Un bloc gris en bas : la bibliothèque d'exécution avec les transports TCP, WebSocket et UDP, les tampons, les collections, Zstd et ChaCha20. À droite, en contours orange, se trouve le code que vous devez écrire à la main sans AdHoc. Ce code comprend un encodeur et un décodeur pour chaque message et langage, et un switch de répartition pour chaque connexion. Il comprend aussi une machine à états de chaque côté, et ces machines à états doivent rester en accord. La liste comprend aussi la reconnexion, le rejeu et les accusés de réception, les vérifications de longueur et de taille, et des constantes copiées dans chaque hôte. Une flèche jaune va de cette liste vers le bloc généré : tout cela devient des déclarations.](docs/img/readme-who-writes-what.fr-FR.svg)

→ MANUAL : [Code généré et votre code à l'exécution](MANUAL.fr-FR.md#generated-code-and-your-code-at-runtime) ·
[Ce qu'AdHoc génère pour chaque hôte](MANUAL.fr-FR.md#what-adhoc-generates-for-each-host) · [Points d'injection](MANUAL.fr-FR.md#injection-points) ·
[Objets générés ou vos propres structures](MANUAL.fr-FR.md#choosing--or---generated-objects-or-your-own-structures)

<a id="errors-stopped-before-any-code-exists"></a>
### Des erreurs arrêtées avant que le moindre code n'existe

Une description passe par deux barrières avant que le code généré n'arrive dans votre projet :

1. **Le compilateur C#.** Une description est du code C# ordinaire, donc votre IDE affiche les erreurs de compilation pendant que
   vous tapez. AdHocAgent compile la description avec Roslyn.
2. **Les règles d'AdHoc.** AdHocAgent vérifie les fichiers de description que vous fournissez et arrête l'exécution à la première
   erreur. Rien ne quitte votre ordinateur tant que la description contient des erreurs. Quelques-unes des règles :
   - Un seul côté peut mener un état.
   - Un côté ne peut s'attribuer un pack qu'une seule fois dans un état.
   - Une plage d'une seule valeur est refusée.
   - Un varint dont l'étendue tient sur un octet est refusé, avec une indication d'utiliser `[MinMax]`.
   - Un tronçon garanti nécessite une connexion qui conserve sa session.

   Deux de ces erreurs, avec leurs corrections :

   ```csharp
   [MinMax(5, 5)]         byte  level;    // ✗ "declares a range of a single value" : déclarez plutôt une constante
   [A(1_000, 1_100)]      int   offset;   // ✗ "declares a value span that fits in a single byte ... Use [MinMax(min, max)]"
   [MinMax(1_000, 1_100)] int   offset;   // ✓ 101 valeurs : 7 bits sur le fil
   ```

Le générateur crée les deux extrémités de chaque connexion à partir d'une seule déclaration, donc un champ ne peut pas avoir des
types différents sur un hôte et sur son pair.

![Une piste horizontale de la description au code généré, à travers deux barrières. Barrière 1 : le compilateur C# (Roslyn), avec les mêmes erreurs que votre IDE affiche pendant que vous tapez. Par exemple, un nom d'hôte mal orthographié, Colector, dans une déclaration Connects est un type inconnu. Barrière 2 : les règles d'AdHoc, qu'AdHocAgent vérifie sur votre ordinateur. Quatre exemples rouges s'arrêtent à cette barrière. Deux d'entre eux sont un état que les deux côtés mènent et un pack attribué deux fois dans un même état. Les deux autres sont MinMax(5, 5) comme plage d'une seule valeur et A(1_000, 1_100) comme varint dont l'étendue tient sur un octet. Après la barrière 2, il y a une limite en tirets : rien ne quitte votre ordinateur tant que la description contient des erreurs. À la fin : le code généré pour chaque hôte.](docs/img/readme-gates.fr-FR.svg)

→ MANUAL : [Le pipeline](MANUAL.fr-FR.md#the-pipeline-from-a-description-to-running-code) ·
[Une description est du C# compilé](MANUAL.fr-FR.md#a-description-is-compiled-c) ·
[Règles des acteurs, des états et des branches](MANUAL.fr-FR.md#actor-state-and-branch-rules-at-a-glance) · [La règle de l'octet unique](MANUAL.fr-FR.md#the-one-byte-rule)

<a id="one-description-every-language-the-same-bytes"></a>
### Une seule description, tous les langages, les mêmes octets

Un hôte nomme ses langages dans son commentaire de documentation, et une seule description donne à l'hôte son code dans chacun de
ces langages :

```csharp
/// <see cref="InCS"/>
struct Device : Host { }    // généré en C#

/// <see cref="InJAVA"/>
struct Server : Host { }    // généré en Java

/// <see cref="InTS"/>
struct Browser : Host { }   // généré en TypeScript
```

Par conséquent, un appareil en C#, un backend en Java et un client navigateur en TypeScript utilisent le même protocole, et non trois
implémentations de ce protocole :

- Les plages et les limites deviennent les mêmes constantes générées dans tous les langages (`MIN`, `MAX`, `NULL`, `ZERO`, `STR_LEN_MAX`).
- Les Value Packs écrivent les mêmes octets dans tous les langages.
- Vos commentaires de documentation deviennent la documentation du code généré.

C'est aussi vrai pour un hôte en C++, Rust, Go, Swift, C, Dart ou Python : `InCPP`, `InRS`, `InGO`, `InSwift`, `InC`, `InDart`, `InPy`.

→ MANUAL : [Langages cibles](MANUAL.fr-FR.md#target-languages-of-adhoc) ·
[Constantes de plage](MANUAL.fr-FR.md#range-constants-in-the-generated-code) ·
[Le Value Pack généré dans chaque langage](MANUAL.fr-FR.md#the-generated-value-pack-in-each-language) ·
[Documentation dans le code généré](MANUAL.fr-FR.md#documentation-in-the-generated-code)

<a id="one-place-to-change-with-a-report-of-its-reach"></a>
### Un seul endroit à modifier, avec un rapport d'impact

À la main, une modification du protocole signifie une modification dans chaque programme qui l'utilise : le microprogramme de
l'appareil, le backend, le client navigateur. Vous devez aussi chercher pour vous assurer que vous n'avez oublié aucun programme. Avec
une description, la modification est une seule retouche.

Avant que le générateur ne crée le code, `AdHocAgent MyProtocol.cs~` compare la description avec sa version précédente, par défaut
la version que votre dernier déploiement a sauvegardée. Le rapport nomme chaque hôte que la retouche affecte, avec la raison. C'est
une page pour vous et du JSON pour un pipeline, qui peut alors refuser une retouche qui affecte une génération figée.

Ensuite, vous faites les mêmes étapes que la première fois : vous générez de nouveau le code et vous le déployez dans vos projets.
La fusion intelligente déplace le code de vos points d'injection dans les nouveaux fichiers. Avant qu'un déploiement n'écrase des
fichiers, AdHocAgent en fait des copies de sauvegarde, ainsi que des scripts qui les restaurent.

Quand vous renommez ou déplacez un pack, un hôte, une connexion, un acteur ou un état, rien ne change sur le fil. Les identités sont
dans les tables de numéros, pas dans les noms. Mais quand vous ajoutez, supprimez ou réordonnez des champs, le fil change, et le
rapport montre quels hôtes la modification affecte.

![Une modification du protocole, deux façons de faire. À gauche, sans générateur : la modification devient trois retouches à la main dans trois dépôts, pour un appareil en C#, un backend en Java et un client en TypeScript. L'une de ces retouches manque et est marquée en rouge, et la modification casse une ancienne génération d'appareils. À droite, avec AdHoc : une seule retouche de MyProtocol.cs. AdHocAgent .cs~ affiche les hôtes que la retouche affecte : Device et Server doivent être mis à jour, mais la retouche n'affecte ni Browser ni le DeviceV1 figé. Une nouvelle exécution du générateur fournit le code de chaque hôte affecté dans chaque langage de cet hôte. Le déploiement place le code dans ces projets. Là, la fusion intelligente conserve votre code, et une sauvegarde est faite d'abord.](docs/img/readme-one-place-to-change.fr-FR.svg)

→ MANUAL : [Le rapport d'impact .cs~](MANUAL.fr-FR.md#the-cs-impact-report) ·
[Protéger une génération figée dans un pipeline](MANUAL.fr-FR.md#guarding-a-frozen-generation-in-a-pipeline) ·
[Ce qui change le fil et ce qui ne le change pas](MANUAL.fr-FR.md#what-changes-the-wire-and-what-does-not) · [Fusion intelligente](MANUAL.fr-FR.md#smart-merge) ·
[Sauvegardes automatiques](MANUAL.fr-FR.md#automated-backups-and-restoration) ·
[Identité dans une table, position dans un pack](MANUAL.fr-FR.md#identity-in-a-table-position-in-a-pack)

<a id="the-description-is-c-and-describes-the-whole-system"></a>
### La description est du C# et décrit tout le système

Une description est un fichier C# dans un projet .NET, donc les outils que vous utilisez déjà fonctionnent avec elle. L'IDE compile
la description, vous permet de vous y déplacer et renomme un élément dans toute la description. Un tel renommage conserve l'ID sur
le fil, car le numéro reste dans la table de numéros. Un langage de schéma séparé aurait besoin de ses propres outils.

Une description contient plus que des messages :

- les packs et les champs,
- les hôtes et leurs langages,
- les connexions, les acteurs, les états et les branches,
- les sessions et les tronçons garantis,
- les flux, les chaînes de transformation et les trims,
- les connexions virtuelles et les multiplexeurs.

Quel hôte parle à quel hôte, dans quel ordre, et ce qui se passe quand un socket échoue sont des déclarations, pas du texte dans un
document de conception. La conception est l'entrée du générateur, donc elle ne peut pas devenir obsolète. AdHocAgent et le
générateur AdHoc communiquent aussi par un protocole décrit et généré de cette façon (voir [Organisation d'AdHoc](#how-adhoc-is-organized)).

La génération de code s'exécute comme un service cloud, et vous y accédez avec un UUID volatil personnel. La vérification d'une
description (`ADHOC_PARSE_ONLY=1`) et le rapport d'impact `.cs~` s'exécutent sur votre ordinateur, et rien n'est téléversé.

Sur demande, le même générateur est aussi disponible sous forme d'appareil que vous placez sur votre propre réseau. Vos descriptions
et le code généré ne quittent alors pas votre réseau, donc personne à l'extérieur ne peut voir ni apprendre ce que vous générez. Pour
demander l'appareil, ouvrez une issue dans le dépôt privé que vous recevez à l'[inscription](GETTING_STARTED.fr-FR.md#step-2-get-your-personal-volatile-uuid).

→ MANUAL : [Une description est du C# compilé](MANUAL.fr-FR.md#a-description-is-compiled-c) ·
[Le modèle : du projet jusqu'aux octets](MANUAL.fr-FR.md#the-model-from-the-project-down-to-the-bytes) ·
[UUID](MANUAL.fr-FR.md#uuid) · [Variables d'environnement d'AdHocAgent](MANUAL.fr-FR.md#environment-variables-of-adhocagent)

<a id="ready-solutions"></a>
## Solutions prêtes à l'emploi

Les problèmes réels nécessitent de nombreuses fonctionnalités en même temps. Chaque recette ci-dessous prend un problème que les
équipes résolvent à la main encore et encore, sur des appareils, dans des backends et dans des applications. Elle résout ensuite ce
problème avec quelques déclarations. Chaque recette donne :

- le problème,
- ce que les équipes construisent habituellement à la main,
- la déclaration AdHoc,
- ce qui se passe à l'exécution,
- les limites.

La carte montre où chaque recette se place dans un même système, et le tableau montre quelles fonctionnalités chaque recette combine.

![Un seul système en trois zones : terrain et internet, périphérie, réseau privé. Des étiquettes orange de recettes R1 à R22 sont placées sur les hôtes et les liaisons qu'elles concernent. Des véhicules de deux générations de microprogramme, 3.x et un 2.x figé, ainsi qu'une application téléphone, appellent le port 443 d'un hôte Edge. Chaque socket commence par l'octet de l'hôte qui appelle, son mux id. Un multiplexeur dans l'Edge lit cet octet et détient les connexions Telemetry, TelemetryLegacy et Shop (R2, R3, R4, R10, R13, R18). Une console de navigateur atteint le backend à travers un hub relais. Une ligne violette en tirets à côté des liaisons physiques montre sa connexion virtuelle (R6, R7, R14). La même console d'opérateur appelle aussi directement un drone situé juste en dessous. Le drone est un hôte C# avec de la vidéo en direct. Sur cette seule liaison, la vidéo monte et les commandes descendent (R19). Des capteurs atteignent le backend à travers une passerelle qui ne fait que relayer, puis à travers le hub. C'est une connexion virtuelle à travers deux relais (R6, R13). Juste au-dessus de cette passerelle, un contrôleur de terrain en C# ou en Java est relié à la passerelle par une ligne série. La ligne RS-485 est une paire de fils, avec un tramage qui permet à la liaison de se rétablir après un octet endommagé (R22). Un robot ou un client de jeu utilise UDP pour parler à un serveur de jeu qui a son propre port (R5). Dans le réseau privé, des hôtes backend sont reliés entre eux par Connects<Node, Node> (R16). Ils exécutent des tâches, des abonnements, des conversations limitées par rôle, des workflows et des salons de discussion. Ils envoient un pack à de nombreux abonnés sans le copier (R8, R9, R12, R14, R18, R20). À côté d'eux se trouvent un magasin d'objets qui conserve des octets qu'il ne peut pas lire (R1) et un courtier de journaux qui envoie à de nombreux consommateurs (R11). Il y a aussi un hôte d'ingestion qui écrit dans vos propres structures (R15) et un niveau d'audit qui lit les en-têtes, pas les charges utiles (R17). La liaison du serveur de jeu continue aussi dans le réseau privé, jusqu'à un hôte de surveillance. Cet hôte stocke ce qu'il reçoit et le diffuse à trois observateurs dans la même passe (R21). Une légende : les lignes pleines sont des connexions TCP ou WebSocket, et les lignes pointillées sont UDP. Les lignes violettes en tirets sont des connexions virtuelles à travers un relais, et une double ligne est une ligne série, UART ou RS-485. Les étiquettes orange sont des recettes, et un carré jaune est l'octet de l'hôte qui appelle.](docs/img/readme-recipes-map.fr-FR.svg)

| Recette | Combine | Où elle apparaît |
|:--|:--|:--|
| [R1. Un stockage d'objets qui conserve des octets qu'il ne peut pas lire](#r1-object-storage-that-keeps-bytes-it-cannot-read) | les mêmes flux fragmentés<br>un trim pour chaque champ : l'objet entier ou une partie de cet objet conservé tel quel, compressé avec `Zstd`, ou compressé et chiffré avec votre propre algorithme de chiffrement<br>flows | enregistreurs de type boîte noire, archives, magasins de messages et de pièces jointes, médias enregistrés |
| [R2. Le versionnage sans champs de version](#r2-versioning-without-version-fields) | les générations comme hôtes, le multiplexage, le rapport d'impact `.cs~` dans la CI | microprogrammes sur le terrain, versions d'applications, générations de serveurs |
| [R3. Un seul port public pour de nombreux services](#r3-one-public-port-for-many-services) | le multiplexage, les connexions relayées, le transport chiffré | serveurs de périphérie, clients web et mobiles, outils d'administration |
| [R4. Un client qui ne perd jamais une commande ni un événement](#r4-a-client-that-never-loses-an-order-or-an-event) | les sessions (`[Resumable]`), la remise garantie, l'identité et la revendication | téléphones, traceurs cellulaires, applications d'intervention sur le terrain |
| [R5. Garanti là où c'est important, à jour après une reconnexion](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) | `[UDP<…>]`, la remise garantie, les chaînes par pack, les Value Packs | jeux multijoueurs, robots et drones sur des liaisons radio |
| [R6. Une passerelle qui n'a jamais besoin d'une mise à jour de schéma](#r6-a-gateway-that-never-needs-a-schema-update) | les connexions virtuelles, le Relay généré, les chaînes de bout en bout | passerelles IoT, courtiers NAT, navigateurs et outils qui atteignent des hôtes privés |
| [R7. Tableaux de bord et consoles en direct dans le navigateur](#r7-live-dashboards-and-consoles-in-the-browser) | les acteurs de type groupe de fonctions, le RPC dans les deux sens, les acteurs avec état, TypeScript sur WebSocket | consoles d'opérateur, interfaces d'administration, surveillance |
| [R8. Tâches de longue durée avec progression, annulation et échéances](#r8-long-running-jobs-with-progress-cancel-and-deadlines) | les acteurs avec état, `MaxActiveInstances`, les états, `[Deadline]` | exports, builds, traitements par lots |
| [R9. Abonnements distribués en éventail, avec baux](#r9-fan-out-subscriptions-with-leases) | les acteurs `[Grouped]`, les baux `[Idle]`, les groupes à travers les connexions et les tunnels | données de marché, configuration et alertes pour toute une flotte |
| [R10. Fichiers, médias et mises à jour OTA de toute taille, avec reprise](#r10-files-media-and-ota-updates-of-any-size-resumable) | les champs `Stream` et `File`, les plafonds `[S(N)]`, un tampon par sens, la remise garantie | pièces jointes, mises à jour du microprogramme, archives |
| [R11. Un courtier de journaux qui compresse une seule fois et distribue en éventail](#r11-a-log-broker-that-compresses-once-and-fans-out) | un trim à une profondeur choisie d'une chaîne, `[Zstd]`, `[ChaCha20]` | journaux d'événements, pipelines d'analyse |
| [R12. Des hôtes à connaissance minimale](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) | les Pack Sets avec filtres par nom et par étiquette, les branches par état, les trims | systèmes à plusieurs rôles, intégrations de partenaires |
| [R13. Chaque octet coûte du temps d'antenne](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) | `[MinMax]`, varint, les types temporels, les Value Packs, les attributs personnalisés | télémétrie par réseau cellulaire, par satellite, par radio basse consommation |
| [R14. Des workflows imposés par le protocole](#r14-protocol-enforced-workflows-no-command-out-of-order) | les états et les branches, le côté meneur, `[Deadline]`, `[Idle]` | robots, vannes, consoles d'opérateur |
| [R15. Ingérer directement dans vos propres structures de données](#r15-ingest-straight-into-your-own-data-structures) | les packs abstraits (`-`), un tampon par sens, les encodages compacts | acquisition de données, petites passerelles avec de grosses charges utiles |
| [R16. Un protocole de cluster interne et un maillage de serveurs sur le même port](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) | `Connects<Node, Node>`, le multiplexage, les délais d'expiration de connexion | courtiers, maillages de serveurs de discussion et de jeu |
| [R17. Un niveau intermédiaire routé par métadonnées et aveugle à la charge utile](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) | les en-têtes de pack (`HeaderFor`), les trims, les types temporels | pistes d'audit, traçage |
| [R18. Discussion et collaboration](#r18-chat-and-collaboration-rooms-presence-turn-taking) | les acteurs de salon `[Grouped]`, la présence `[Idle]`, les états de tour de rôle | discussion, édition collaborative, bots |
| [R19. Vidéo et audio en direct qui s'interrompent pour une commande urgente](#r19-live-video-and-audio-that-stop-for-an-urgent-command) | les packs `Stream` nommés comme segments, le tramage interruptible, l'émetteur qui traite un pack à la fois, les sens indépendants | drones et robots qui envoient un flux vidéo, interphones, caméras de terrain |
| [R20. Un pack, de nombreux destinataires, aucune copie](#r20-one-pack-many-recipients-no-copies) | `send` place une référence dans la file, et chaque connexion sérialise le même objet avec son propre curseur | événements pour tous les abonnés, paramètres pour une flotte, itérations de jeu |
| [R21. Recevoir, stocker et diffuser en une seule passe](#r21-receive-store-and-broadcast-in-one-pass) | un pack sans implémentation, `Receiver.BytesCopy`, `Transmitter.Broadcaster`, un tronçon garanti en entrée | backends de surveillance, hubs de données de marché, serveurs de discussion avec persistance |
| [R22. Des liaisons série qui se rétablissent après un octet endommagé](#r22-serial-links-that-recover-after-a-damaged-byte) | `Receiver.Framing` et `Transmitter.Framing` : une trame par pack, un CRC-32C, une resynchronisation à la marque suivante | liaisons UART et RS-485, modems radio |
| [R23. Rôles et droits : qui peut utiliser quoi sur un hôte](#r23-roles-and-rights-who-may-use-what-on-one-host) | une énumération `[Role]`, `[Can<…>]` et `[Role(…)]` sur les packs, les acteurs et le RPC, `[Modify<…>]` dans les descriptions qui étendent, les points d'injection | consoles du personnel, outils d'administration, niveaux d'une même application cliente |
| [R24. Un seul serveur, atteint par Cloudflare et directement](#r24-one-server-reached-through-cloudflare-and-directly) | `chooseChain` selon l'adresse, TLS 1.3 sur le serveur, Noise à l'intérieur | un client web à travers un CDN et vos propres hôtes en direct, sur un seul port |

<a id="r1-object-storage-that-keeps-bytes-it-cannot-read"></a>
### R1. Stockage d'objets qui conserve des octets qu'il ne peut pas lire

*Cas d'usage : les journaux de trajet d'un véhicule dans une archive · les messages de chat et les pièces jointes dans un magasin de
médias · les échantillons de télémétrie dans un backend de supervision · la vidéo enregistrée · tout objet conservé dans une colonne
de base de données.*

**Problème.** Un magasin entre des producteurs et des consommateurs conserve des objets pour plus tard. Il existe deux méthodes
courantes, et chacune a un problème :

- Le magasin comprend chaque type d'objet. Dans ce cas, vous devez reconstruire le magasin après chaque modification de schéma, et
  le magasin détient les clés, car il doit déchiffrer.
- Le magasin reçoit des blobs sérialisés, compressés et chiffrés à la main, en dehors du protocole.

**Fait à la main.**

- une enveloppe avec une longueur, un type et une version,
- une compression et un chiffrement au niveau de l'application, chacun avec sa propre distribution de clés,
- un magasin qui analyse, ou un magasin avec des blobs que personne ne peut vérifier,
- puis l'inverse de tout cela côté consommateur, dans chaque langage.

**AdHoc : le magasin conserve des flux qu'il ne lit pas.** Ce sont les mêmes flux que partout ailleurs dans AdHoc. Un **trim** sur
un champ indique au code généré d'un tronçon de s'arrêter à un point choisi. À ce point, le code généré fournit la charge utile sous
forme d'octets bruts, avec le tramage de tout `Stream` : `[len][data] … [0]`.

Le code du magasin place ces octets dans votre propre puits à mesure qu'ils arrivent. Plus tard, le magasin les prend dans votre
propre source quand son socket est prêt à envoyer. Cela fonctionne pour un blob de toute taille, en mémoire constante. La vidéo
circule de la même manière dans [R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command), et les fichiers dans [R10](#r10-files-media-and-ota-updates-of-any-size-resumable).

Deux choix décrivent chaque objet stocké : quelle part de l'objet est un blob, et sous quelle forme le magasin conserve le blob.

| | conservé **tel quel** | conservé **compressé** | conservé **compressé et chiffré** |
|:--|:--|:--|:--|
| **l'objet entier est un seul blob** | `[Stream<In, Out>] Body doc;` | `[Zstd, Stream<In, Out>] Body doc;` | `[Zstd, AesCtr, Stream<In, Out>] Body doc;` |
| **une partie de l'objet est un blob** (le magasin lit les autres champs) | les mêmes trims sur certains champs de l'objet | les mêmes | les mêmes |

Chaque champ avec trim a sa propre chaîne, donc un seul objet peut avoir les trois formes ensemble. Le magasin lit toujours les
champs ordinaires de l'objet et les utilise pour indexer et filtrer :

```csharp
public class AesCtrAttribute : StreamCipherStageAttribute {    // votre propre étage de chiffrement
    public AesCtrAttribute() { }
    public AesCtrAttribute(Binary[,] key, Binary[,] iv) { }     // injectés à l'exécution par le producteur et le consommateur
}

interface FromProducer : IfSendingFrom<Producer, ProducerToStore> { }   // le tronçon vers le magasin
interface FromStore    : IfSendingFrom<Store,    StoreToConsumer> { }   // le tronçon qui en sort

public class Body      { [D(+4096)] string title; [D(1_000_000)] Binary[,] text; }
public class Thumbnail { [D(200_000)] Binary[,] png; }
public class Secret    { [D(+256)] string iban; [D(+256)] string passport; }

// l'objet entier conservé comme un seul blob, sous chacune des trois formes
public class PutPlain      { ulong object_id; [Stream<FromProducer, FromStore>]               Body doc; }
public class PutCompressed { ulong object_id; [Zstd, Stream<FromProducer, FromStore>]         Body doc; }
public class PutSealed     { ulong object_id; [Zstd, AesCtr, Stream<FromProducer, FromStore>] Body doc; }

// un objet conservé en partie comme des champs que le magasin lit, en partie comme des blobs
public class Record
{
    ulong           object_id;                                           // le magasin lit ces champs :
    long            created;                                             // il indexe et filtre selon eux
    [D(+64)] string owner;
    [Stream<FromProducer, FromStore>]               Thumbnail thumbnail; // un blob conservé tel quel
    [Zstd, Stream<FromProducer, FromStore>]         Body      body;      // un blob compressé
    [Zstd, AesCtr, Stream<FromProducer, FromStore>] Secret    secret;    // un blob compressé et chiffré
}
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![Trois hôtes alignés : Producer, Store (un cylindre) et Consumer. Producer et Consumer détiennent chacun une carte Document typée et la clé de l'étage personnalisé AesCtr. Le Store détient une pile de briques d'octets indexées par object_id et trois puces barrées d'une croix : pas de schéma, pas de clé, n'exécute aucun étage. Deux couloirs du fil transportent les mêmes fragments hachurés et scellés, en tramage par fragments : Put, de Producer vers Store, et Found, de Store vers Consumer. Au-dessus du magasin, un signe égal entre deux échantillons hachurés indique : identiques à l'octet près, ce qui est stocké est ce qui est rejoué. À côté du magasin : puits, les octets entrent quand ils arrivent, et le magasin ne détient jamais la charge utile complète. Source : les octets sortent quand le socket est prêt, sans décodage ni nouvel encodage. Sous chaque hôte se trouve sa chaîne. Le Producer exécute sa chaîne complète : Document, Zstd, AesCtr, fil. La chaîne du Store est grise jusqu'au point de coupe, qui se trouve juste avant le fil, car le Store n'exécute rien sur ses tronçons. Le Consumer exécute la chaîne inverse, du fil jusqu'à un Document typé. Pied de page : Document reçoit un nouveau champ, et vous ne reconstruisez pas le magasin. Les octets stockés restent liés aux étages à gauche du point de coupe.](docs/img/readme-object-store.fr-FR.svg)


AdHocAgent affiche chaque chaîne telle qu'il l'a comprise. Pour `Record.secret` :
`leaf -> Zstd -> AesCtr -> |cut ToStream(Producer@ProducerToStore) FromStream(Store@StoreToConsumer)| -> wire`.

![Ce que conserve un magasin AdHoc, sous forme de grille. Trois colonnes : tel quel ([Stream<In, Out>]), compressé ([Zstd, Stream<In, Out>]) et compressé et chiffré ([Zstd, AesCtr, Stream<In, Out>]). Ligne un, l'objet entier est un seul blob : un object_id typé à côté du blob doc. Le blob est large et rayé tel quel, plus étroit et jaune une fois compressé, et aussi étroit, hachuré et verrouillé une fois scellé. Ligne deux, une partie de l'objet est un blob : un seul Record traverse les colonnes. Il a des champs typés object_id, created et owner, que le magasin lit et utilise pour indexer et filtrer. Ensuite, il a un thumbnail conservé tel quel, un body conservé compressé et un secret conservé compressé et chiffré : un objet, trois formes. Sous les colonnes : qui peut décoder un blob stocké. Dans la première colonne, tout hôte qui a le schéma. Dans la deuxième colonne, un hôte avec le schéma et le décompresseur. Dans la troisième colonne, seuls le producteur et le consommateur, qui détiennent la clé : le magasin ne peut pas le lire. Une bande en bas : les mêmes flux. Chaque blob passe sous forme de fragments (len data len data et un terminateur zéro) dans votre puits et sort de votre source. Un blob de toute taille occupe une mémoire constante, et ce qui est reçu est égal à ce qui est rejoué, octet pour octet. Dans chaque colonne, le magasin n'exécute aucun étage et ne détient aucune clé.](docs/img/readme-object-store-forms.fr-FR.svg)

À l'exécution :

- Le producteur sérialise des objets typés. Chaque champ avec trim exécute sa propre chaîne : rien, `Zstd`, ou `Zstd` puis votre
  algorithme de chiffrement.
- Le point de coupe se trouve à l'extrémité côté fil de chaque chaîne, donc sous les trois formes le magasin n'exécute aucun étage et
  ne détient aucune clé. Il prend chaque blob sous forme des octets venus du fil et rejoue plus tard exactement ces octets. Ce qu'il
  reçoit est identique à l'octet près à ce qu'il envoie.
- Le consommateur exécute les chaînes inverses et détient exactement le `Record` que le producteur a envoyé. `Thumbnail` arrive
  inchangé, `Body` est décompressé, et `Secret` est déchiffré et décompressé.
- Le magasin ne reçoit aucun code pour les types de blobs et n'a besoin que des champs qu'il lit. Quand `Body`, `Thumbnail` et
  `Secret` reçoivent de nouveaux champs, vous ne modifiez pas le magasin et ne le reconstruisez pas.
- AdHoc lui-même fonctionne ainsi : le générateur stocke l'archive de description qu'AdHocAgent téléverse exactement telle qu'elle
  est venue du fil. Un magasin de télémétrie fonctionne de la même manière. Il conserve ses échantillons sous forme d'octets et les
  envoie avec `[FromStream<…>]`.

**Comparaison des formes.**

| Le magasin conserve | Taille au repos | Qui peut décoder un blob stocké | Ce que le magasin exécute et détient |
|:--|:--|:--|:--|
| tel quel | l'objet sérialisé | tout hôte qui a son schéma | rien |
| compressé | plus petite : compressé une seule fois, par le producteur | un hôte avec le schéma et le décompresseur | rien |
| compressé et chiffré | la taille compressée, scellé | seuls le producteur et le consommateur (ils détiennent la clé) | rien, aucune clé |

Vous pouvez aussi déplacer le point de coupe. Si vous le placez au milieu d'une chaîne, un magasin peut conserver des octets
compressés, et la liaison elle-même reste chiffrée. Par exemple, avec `[Zstd, Stream<In, Out>, ChaCha20]`, les octets sont chiffrés
sur le fil avec les clés de la connexion et conservés compressés au repos. Dans ce cas, le magasin exécute l'inverse des étages à
droite du point de coupe. Quel que soit l'emplacement du point de coupe, le magasin n'a pas besoin du schéma du blob.

**Pourquoi cela fonctionne.**

- Le magasin dépend uniquement des champs qu'il lit, jamais du schéma des blobs.
- Sur le chemin à travers le magasin, il n'y a ni décodage, ni nouvel encodage, ni nouvelle compression. La mémoire du magasin ne
  détient jamais un blob complet.
- Avec votre algorithme de chiffrement, le magasin ne peut pas lire ce qu'il conserve. Seuls le producteur et le consommateur
  détiennent la clé.
- L'objet entier ou une partie de celui-ci, tel quel, compressé ou scellé : chaque cas est une déclaration sur un champ, pas un
  magasin différent.

**Limites.**

- Un trim peut se placer sur un champ de type pack, un champ `Stream`, un pack `Stream` nommé ou une seule `string`. Il ne peut pas
  se placer sur un type primitif ni sur une collection, donc placez ces données dans un pack et appliquez le trim au pack.
- Les octets stockés sont liés aux étages à gauche du point de coupe et à la disposition de la charge utile. Pour cette raison,
  nommez une seule fois la chaîne stockée dans un [flow](MANUAL.fr-FR.md#flows---a-chain-declared-once), et gardez ce flow et le pack
  archivé figés. Pour un nouveau format, déclarez un nouveau flow et un nouveau pack à côté d'eux.
- Un algorithme de chiffrement par flot cache le contenu, mais ne l'authentifie pas. Pour l'intégrité, ajoutez votre propre étage
  qui authentifie les octets (un MAC).
- Gardez le `[ChaCha20]` intégré à droite d'un point de coupe rejoué. Il scelle les octets avec la clé de session d'une seule
  connexion, donc un magasin qui ne doit pas lire ses charges utiles utilise votre propre algorithme de chiffrement.
  - ✗ `[ChaCha20, Stream<In, Out>]` : les octets stockés sont scellés avec une clé que la connexion du consommateur n'a pas.
  - ✓ `[Zstd, AesCtr, Stream<In, Out>]` ou `[Zstd, Stream<In, Out>, ChaCha20]`.

→ MANUAL : [Trims](MANUAL.fr-FR.md#trims) · [Pourquoi une charge utile stockée a besoin d'un trim](MANUAL.fr-FR.md#why-a-stored-payload-needs-a-trim) ·
[Les trois trims et qui détient quoi](MANUAL.fr-FR.md#the-three-trims-and-who-holds-what) ·
[Écrire un trim sur un champ ou sur un pack](MANUAL.fr-FR.md#writing-a-trim-on-a-field-or-on-a-pack) ·
[Couper une chaîne à une profondeur choisie](MANUAL.fr-FR.md#cutting-a-chain-at-a-chosen-depth) ·
[La profondeur décide de ce que le magasin doit exécuter](MANUAL.fr-FR.md#the-depth-decides-what-the-store-must-run) ·
[Stocker et rejouer avec des trims](MANUAL.fr-FR.md#store-and-replay-with-trims) · [Trims sur les packs Stream nommés](MANUAL.fr-FR.md#trims-on-named-stream-packs) ·
[Tramage des flux](MANUAL.fr-FR.md#stream-framing---chunked-and-interruptible) · [Étages de transformation personnalisés](MANUAL.fr-FR.md#custom-transform-stages) ·
[Flows](MANUAL.fr-FR.md#flows---a-chain-declared-once)

</details>

<a id="r2-versioning-without-version-fields"></a>
### R2. Gestion des versions sans champs de version

*Cas d'usage : des générations de microprogramme sur le terrain · des versions d'application que les utilisateurs ne mettent jamais à
jour · une nouvelle génération de backend à côté de l'ancienne.*

**Problème.** Les anciens microprogrammes et les anciennes applications restent en service pendant des années, donc chaque message
porte une version, et chaque gestionnaire contient des branches pour les versions. Personne ne supprime un champ, car c'est
dangereux. Une nouvelle version du serveur signifie un nouveau port et une fenêtre de temps pour la migration.

**Fait à la main.**

- un champ de version dans chaque message et `switch (version)` dans chaque gestionnaire,
- des champs qui restent « optionnels pour la compatibilité » pour toujours,
- des ports ou des chemins avec des versions, et des règles pour l'équilibreur de charge,
- des matrices de tests de compatibilité.

**AdHoc.** Ne **modifiez pas** une génération déployée que vous ne pouvez pas mettre à jour. La nouvelle génération est un **nouvel
hôte** avec sa propre connexion, que vous déclarez à côté de l'ancienne. Un multiplexeur place les deux générations derrière un seul
port :

```csharp
class PositionV2 { float lat; float lon; }                // ce avec quoi le microprogramme 2.x a été construit
class Position   { double lat; double lon; float speed; }

/// <see cref="InJAVA"/>
struct Fleet : Host { }                                    // le backend
/// <see cref="InCS"/>
struct VehicleLegacy : Host { }                            // microprogramme 2.x, toujours sur le terrain
/// <see cref="InCS"/>
struct Vehicle : Host { }                                  // microprogramme 3.x

interface TelemetryLegacy : Connects<VehicleLegacy, Fleet> { [l____________<PositionV2>] struct Start { } }   // figée
interface Telemetry       : Connects<Vehicle, Fleet>       { [l____________<Position>]   struct Start { } }   // modifiable librement

interface FleetPort : Multiplex<(Telemetry, TelemetryLegacy)> { }   // les deux générations, un seul port
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

À l'exécution :

- Chaque socket sur le port commence par un octet : le mux id de l'hôte appelant. Avant l'arrivée du premier pack, le code généré
  `FleetPort.apply(id)` donne le socket à la connexion de cette génération. Après cet octet, rien n'est ajouté à aucun pack.
- Les anciens appareils gardent les packs et la machine à états pour lesquels ils ont été construits, et les nouveaux appareils
  reçoivent toutes les modifications de `Telemetry`. Un gestionnaire ne demande jamais avec quelle version il communique.
- La CI garde l'ancienne génération figée. `AdHocAgent ./FleetProtocol.cs~` affiche les hôtes qu'une modification affecte et place
  le résultat dans la page de rapport sous forme de JSON `adhoc-impact`. Après avoir extrait ce JSON dans `impact.json`, une seule
  ligne fait échouer le build quand l'hôte figé est dans la liste :

  ```shell
  jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json || exit 1
  ```

- Les serveurs reçoivent des générations de la même manière : `FleetV2` avec son propre multiplexeur. Les deux multiplexeurs générés
  sont combinés en une seule fonction derrière le même port.

![Une chronologie en trois phases, avec des lignes pointillées entre elles. Phase 1 : les appareils 2.x, hôte Vehicle, appellent le port 443 de Fleet. Là, le multiplexeur FleetPort.apply(id), représenté par un commutateur rotatif, les donne à la connexion Telemetry. Console partage le port, donc le port est multiplexé dès le premier jour. Chaque appareil commence son socket par le premier octet, le mux id de l'hôte appelant. Phase 2 : les appareils 2.x sont maintenant VehicleLegacy (renommé dans l'IDE, même octet). Ils portent un cadenas : figés, jamais modifiés. À côté d'eux se trouvent les appareils Vehicle 3.x, libres. Les deux appellent le même port. Dans Fleet, le premier octet envoie chaque socket vers TelemetryLegacy avec PositionV2 ou vers Telemetry avec Position. En dessous, un contrôle de CI exécute AdHocAgent FleetProtocol.cs~ et lit le JSON adhoc-impact. Le contrôle échoue quand VehicleLegacy est dans update ou removed. Phase 3 : Vehicle 3.x devient la génération figée. Les appareils 4.x, le nouvel hôte VehicleV4, arrivent sur la nouvelle connexion TelemetryV4. La colonne 2.x devient pâle : retirée, il reste peu d'appareils 2.x. VehicleLegacy et TelemetryLegacy restent dans le port, donc leur octet n'est pas donné à un nouvel hôte. TelemetryLegacy est pâle dans le port, et la CI protège maintenant Vehicle. Un ruban en bas : aucun champ de version dans aucun pack et aucun switch sur une version dans aucun gestionnaire. Un octet pour chaque socket, et jamais pour chaque pack.](docs/img/readme-generations-timeline.fr-FR.svg)

**Pourquoi cela fonctionne.**

- Il n'y a aucun champ de version sur le fil et aucune branche de version dans le code. Le premier octet donne la réponse, une seule
  fois pour chaque socket.
- L'ancien dialecte est figé. Le nouveau dialecte peut supprimer des packs, renommer des états et changer des types.
- Pour retirer une génération, supprimez son hôte, sa connexion et ses packs, avec leurs lignes dans les tables de numéros. Faites-le
  quand aucun appareil de cet hôte ne peut encore appeler. Les octets des autres hôtes ne changent pas.
- À chaque modification, une vérification automatique s'assure qu'aucune modification n'a changé la génération figée.
- Toutes les générations de clients et de serveurs partagent un seul écouteur, un seul certificat et un seul trou dans le NAT.

**Limites.**

- Cette méthode convient à une population connue : des appareils que vous avez expédiés, avec une date de retrait que vous
  contrôlez. Elle ne convient pas à un écosystème ouvert sans limite sur le nombre de générations.
- « Figé » signifie exactement figé. Les packs n'ont pas d'étiquettes de champ, donc un champ ajouté n'importe où, un type plus large
  ou un ordre de champs différent donne un pack différent.
- L'octet est le mux id de l'hôte, gardé dans la table de numéros de la description. Quand vous ajoutez ou supprimez un hôte, les
  octets des autres hôtes restent. Mais l'octet d'un hôte supprimé est libre, et un nouvel hôte qui commence à appeler un
  multiplexeur peut le recevoir. Un appareil sur le terrain continue d'envoyer l'octet avec lequel il a été construit. Gardez un hôte
  retiré et sa connexion dans le multiplexeur tant que des appareils de cet hôte peuvent appeler.
- AdHocAgent donne un mux id seulement à un hôte qui appelle un multiplexeur et n'en a pas, et il n'en libère jamais. Deux branches
  d'une description qui ne se voient pas peuvent donner un même octet à deux hôtes. Ces conflits et les octets qui ne sont plus
  utilisés, c'est à vous de les régler ([Le mux id d'un hôte](MANUAL.fr-FR.md#the-mux-id-of-a-host)).
- Un multiplexeur doit avoir au moins deux connexions. Si un retrait ne laisse qu'une seule connexion, gardez la connexion retirée
  dans le tuple.

→ MANUAL : [Faire évoluer un protocole](MANUAL.fr-FR.md#evolving-a-protocol) ·
[Une nouvelle génération est un nouvel hôte](MANUAL.fr-FR.md#a-new-generation-is-a-new-host) ·
[Ce qui change le fil et ce qui ne le change pas](MANUAL.fr-FR.md#what-changes-the-wire-and-what-does-not) ·
[Quand des générations séparées conviennent](MANUAL.fr-FR.md#when-separate-generations-fit) ·
[Plusieurs générations derrière un seul port](MANUAL.fr-FR.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[Générations de serveur derrière un port](MANUAL.fr-FR.md#server-generations-behind-one-port) ·
[Protéger une génération figée dans un pipeline](MANUAL.fr-FR.md#guarding-a-frozen-generation-in-a-pipeline)

</details>

<a id="r3-one-public-port-for-many-services"></a>
### R3. Un seul port public pour de nombreux services

*Cas d'usage : un serveur de périphérie devant des navigateurs, des applications mobiles et des outils d'administration · un backend
qui ne doit jamais être sur Internet.*

**Problème.** Chaque service a besoin de son propre port, de sa propre règle de pare-feu et de son propre certificat. Les clients
mobiles doivent atteindre un backend qui ne doit pas être exposé. Pour cette raison, un proxy devant le backend décode toutes les
données et les encode à nouveau.

**Fait à la main.**

- un port pour chaque service, ou un proxy qui examine chaque requête pour la router,
- une passerelle qui termine le protocole du client et refait chaque appel,
- des certificats et des règles de pare-feu pour chaque point de terminaison.

**AdHoc.** Dans un multiplexeur, listez les connexions qui partagent le port. La liste peut aussi contenir une connexion qui
n'inclut pas l'hôte de périphérie :

```csharp
// marqueurs de langage des hôtes omis
struct Browser : Host { }  struct Admin : Host { }  struct Mobile : Host { }
struct Edge    : Host { }   // détient le port public
struct Backend : Host { }   // accessible uniquement depuis Edge

interface Console     : Connects<Browser, Edge>    { /* états et branches */ }
interface AdminLink   : Connects<Admin,   Edge>    { /* ... */ }
interface EdgeBackend : Connects<Edge,    Backend> { /* ... */ }   // la connexion porteuse
interface Query       : Connects<Mobile,  Backend> { /* ... */ }   // Edge n'en fait pas partie

interface EdgePort : Multiplex<(Console, AdminLink, Query)> { }
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

À l'exécution :

- Le premier octet de chaque socket nomme l'hôte appelant. Browser et Admin vont vers des connexions qu'Edge sert lui-même.
- Mobile appelle le même port, mais `Query` connecte Mobile et Backend. Edge transporte les octets de `Query` dans un tunnel sur
  `EdgeBackend` et ne les décode pas. Backend n'est jamais exposé, et Mobile et Backend n'ont besoin d'aucune liaison directe.
- Avec `[Noise]` sur une connexion, toutes les connexions de ce type à l'exécution sont chiffrées : d'abord une négociation Noise,
  puis des enregistrements ChaCha20-Poly1305. Le premier octet n'est pas chiffré : il passe avant la négociation.
- Au déploiement, vous choisissez un port partagé ou un port pour chaque connexion, et le même code généré sert les deux formes. Une
  forme mixte peut, par exemple, garder la connexion d'administration sur un port que seul le LAN atteint.

![Deux panneaux. À gauche, atténué : un port pour chaque service. Browser et Admin appellent deux ports d'Edge, et Mobile appelle un port de Backend. Il y a trois ports, trois badges de certificat et trois étiquettes de pare-feu. Backend est exposé à Internet, sous un triangle d'avertissement rouge. À droite : un seul port. Browser, Admin et Mobile appellent chacun le port unique 443 d'Edge. Chaque flèche a un petit carré jaune à son extrémité pour son premier octet : l'octet de Browser, d'Admin et de Mobile. Un cadenas est sur le port. La note : clé X25519 sur Edge, une négociation Noise NK, puis des enregistrements ChaCha20-Poly1305 sur chaque connexion, et le premier octet passe avant la négociation, non chiffré. Dans Edge, le multiplexeur EdgePort.apply(id), représenté par un commutateur rotatif, donne Browser et Admin aux connexions Console et AdminLink, qu'Edge sert lui-même. Query, la connexion de Mobile, continue sous forme de tunnel violet en pointillés le long du tronçon physique EdgeBackend jusqu'à Backend. Backend est derrière un mur portant l'étiquette réseau privé, non exposé. Edge ne décode pas Query. Pied de page : un seul écouteur, une seule adresse, un seul certificat, un seul trou dans le NAT. Vous choisissez des ports partagés ou séparés au déploiement, avec le même code généré.](docs/img/readme-edge-port.fr-FR.svg)

**Pourquoi cela fonctionne.**

- Un seul écouteur, une seule adresse à publier, un seul certificat à renouveler, un seul trou à percer dans un NAT.
- Le backend reste privé. L'hôte de périphérie relaie `Query` et ne l'implémente pas une seconde fois.
- Les pairs qui partagent seulement l'adresse qu'ils appellent gardent leurs propres connexions, packs et machines à états.
- Rien n'est ajouté aux packs : l'octet n'est envoyé qu'une seule fois pour chaque socket.

**Limites.**

- Une connexion relayée a besoin d'exactement une connexion porteuse : une connexion physique entre l'hôte du port et un hôte de la
  connexion relayée. S'il n'y a aucune connexion porteuse, ou s'il y en a deux, AdHocAgent s'arrête et vous indique ce qu'il faut
  changer.
- Un port multiplexé est TCP ou WebSocket. La liste ne peut contenir ni connexion `[UDP]`, ni connexion virtuelle.
- Les deux côtés doivent convenir que le port est multiplexé.
- Un objet de connexion issu du pool sert un appelant après l'autre, donc effacez vos propres champs dans sa région
  `Connection Release` et à la fermeture.

→ MANUAL : [Multiplexage](MANUAL.fr-FR.md#multiplexing) · [Déclarer un multiplexeur](MANUAL.fr-FR.md#declaring-a-multiplexer) ·
[Le premier octet d'un socket multiplexé](MANUAL.fr-FR.md#the-first-byte-of-a-multiplexed-socket) ·
[Déclaré une fois, choisi au déploiement](MANUAL.fr-FR.md#declared-once-chosen-at-deployment) ·
[Connexions relayées dans un multiplexeur](MANUAL.fr-FR.md#relayed-connections-in-a-multiplexer) ·
[Câbler un port multiplexé](MANUAL.fr-FR.md#wiring-a-multiplexed-port) · [Clés d'un algorithme de chiffrement](MANUAL.fr-FR.md#keys-of-a-cipher)

</details>

<a id="r4-a-client-that-never-loses-an-order-or-an-event"></a>
### R4. Un client qui ne perd jamais une commande ni un événement

*Cas d'usage : un téléphone qui paie dans un ascenseur · un traceur sur une liaison cellulaire qui se coupe toutes les quelques
minutes · une application d'intervention sur le terrain dans un sous-sol.*

**Problème.** Le socket se coupe alors que seule la moitié d'une commande ou d'une alarme est envoyée. Si vous la renvoyez, le
pair peut la recevoir deux fois, et si vous ne la renvoyez pas, elle est perdue. Après la reconnexion, les deux côtés s'authentifient
à nouveau et cherchent où ils se sont arrêtés.

**Fait à la main.**

- une boîte d'envoi, des numéros de séquence et des accusés de réception, une boucle de nouvelles tentatives,
- des clés d'idempotence et une table de déduplication sur le serveur,
- une machine à états de reconnexion avec une négociation « où en étais-je ».

**AdHoc.** Déclarez combien de temps une session reste après la fermeture de son socket et quels packs chaque côté envoie avec une
garantie :

```csharp
[Resumable(30 * 60)]
interface Shop : Connects<App, Backend> {
    [Resumable(0)] [L____________<Authorizing, App.Login>] struct Start { }       // rien à conserver avant l'authentification
    [Resumable(0)] [____________R<Working, Backend.Welcome>]
                   [____________R<Close, Backend.Denied>]  struct Authorizing { }

    [Resumable(60 * 60 * 24)]                                // une session en cours attend son téléphone pendant un jour
    [l____________<(App.Order, App.Location)>]               // Location : un instantané, le suivant le remplace
    [____________r<(Backend.Receipt, Backend.Welcome)>]      // Welcome aussi : une session revendiquée répond à la nouvelle authentification
    struct Working { }

    interface FromApp     : Resumable<App, App.Order>         { int resumable_megabytes => 10; }   // une seule fois, dans l'ordre
    interface FromBackend : Resumable<Backend, Backend.Receipt> { int resumable_megabytes => 4; }
}
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

Côté backend, la reprise est un seul appel dans le gestionnaire d'authentification ordinaire (C#) :

```csharp
var ext = conn.ext_connection;
long session_id = pack.resume_token != 0 ? ext.reclaim(pack.resume_token, account_id)   // une session suspendue de ce compte prouvé passe sur ce socket
                                         : ext.identify(account_id);         // une première authentification
// répondez avec Welcome(session_id) via ext.Internal : après un appel à reclaim, c'est la session suspendue
```

À l'exécution :

1. Quand le socket est perdu, une session identifiée est **suspendue**. Ses acteurs, leurs états, vos objets et le journal restent.
   Le socket et les tampons retournent dans leurs pools.
2. Hors ligne, l'application peut continuer à envoyer des commandes. Chaque commande entre immédiatement dans le journal (jusqu'à la
   limite de 10 MB) et part après la reconnexion. Un pack `Location` que l'application envoie pendant ce temps est abandonné.
3. Sur le nouveau socket, l'authentification ordinaire s'exécute. Côté backend, `reclaim` déplace la session suspendue sur le nouveau
   socket, toujours dans `Working`. Ensuite, `resume` se déclenche aux deux extrémités.
4. Le récepteur indique sa position, et l'expéditeur rejoue à partir de là. Chaque commande arrive **une seule fois, dans l'ordre**. Une
   commande envoyée à moitié reprend à l'octet où le socket s'est arrêté.

Le coût :

- une copie dans le journal de chaque pack garanti à chaque envoi,
- un `Confirm_` pour chaque tranche de 64 KiB de packs garantis que le récepteur reçoit. `Confirm_` est un pack de service qui ne
  contient que l'ID du pack.

Les packs eux-mêmes ne portent aucune donnée supplémentaire, et les packs qui ne sont pas garantis ne sont pas copiés. Les packs de
service sont générés pour vous, donc vous ne déclarez rien pour eux.

![Une chronologie avec trois couloirs : App en haut, le fil au milieu, Backend en bas. Il y a trois bandes : socket 1, pas de réseau, socket 2. Sur le socket 1, Order 41 arrive avec une coche et Receipt 41 revient. Un instantané Location passe. Une marque rouge coupe Order 42 là où le socket se coupe : perdu. Dans l'intervalle, sous le couloir App, le journal contient 42 et 43. Order 43 est envoyé hors ligne et entre dans le journal. Order 41 est libéré après l'accusé de réception. Un Location envoyé hors ligne est abandonné. Dans l'intervalle, le couloir Backend montre une boîte pour la session suspendue. Elle contient l'acteur, toujours dans Working, vos objets et son journal, sans socket ni tampons. Elle attend jusqu'à Resumable(60 * 60 * 24) secondes. Sur le socket 2 : Login avec le jeton, puis reclaim sur le Backend. La session suspendue passe sur le socket 2, et resume se déclenche aux deux extrémités. Le Backend renvoie un pack de service Continue_. Ensuite, les Orders 42 et 43 sont rejoués depuis le journal et cochés une seule fois, dans l'ordre. Pied de page : vous déclarez Resumable et Resumable<App, App.Order> et écrivez un seul appel reclaim. Non couvert : un redémarrage sans resumable_sync_ms, ou un expéditeur sans fichiers de journal. Cela provoque resume(null) et une nouvelle synchronisation.](docs/img/readme-never-lose.fr-FR.svg)

**Pourquoi cela fonctionne.**

- Deux types de déclaration et un seul appel remplacent une boîte d'envoi, un protocole de retransmission, un module de déduplication
  et une machine à états de reconnexion.
- La reprise n'est pas un second protocole. C'est la même authentification et un seul appel `reclaim`. La conversation sur le
  serveur continue dans les mêmes objets qu'avant.
- Vous choisissez la fiabilité pour chaque pack. Les instantanés restent hors du journal.
- Quand le journal atteint sa limite, la file d'envoi s'arrête. C'est de la contre-pression, pas une croissance sans limite.

**Limites.**

- La garantie dure aussi longtemps que les fichiers de journal de l'expéditeur. Après un redémarrage, la session ne continue qu'avec
  `resumable_sync_ms`. Sinon, le récepteur reçoit `resume(null)` et se synchronise à nouveau.
- Si un état doit survivre à la perte des fichiers de journal, décrivez-le sous forme de packs et stockez-les. Dans un fichier ou
  dans une ligne de base de données, un pack est constitué des mêmes octets que sur le fil. Au démarrage, reconstruisez l'état à
  partir de ces packs.
- Chaque côté, application comprise, identifie sa connexion avant d'envoyer un pack garanti.
- L'ID de session n'est pas un secret. Authentifiez le pair avant `reclaim`.

→ MANUAL : [Sessions, remise garantie, UDP](MANUAL.fr-FR.md#sessions-guaranteed-delivery-udp) ·
[Suspendre une session](MANUAL.fr-FR.md#parking-a-session) · [Packs en transit au moment de la perte](MANUAL.fr-FR.md#packs-in-flight-at-the-moment-of-loss) ·
[Continuer du côté qui accepte : reclaim](MANUAL.fr-FR.md#continuing-on-the-accepting-side-reclaim) ·
[Remise garantie](MANUAL.fr-FR.md#guaranteed-delivery) · [Fonctionnement du journal](MANUAL.fr-FR.md#how-the-journal-works) ·
[Ce que coûte la garantie](MANUAL.fr-FR.md#what-the-guarantee-costs) ·
[Quand l'expéditeur a perdu son journal](MANUAL.fr-FR.md#when-the-sender-has-lost-its-journal) ·
[Pièges de l'identité de session](MANUAL.fr-FR.md#pitfalls-of-session-identity)

</details>

<a id="r5-guaranteed-where-it-matters-fresh-after-a-reconnect"></a>
### R5. Garanti là où c'est important, à jour après une reconnexion

*Cas d'usage : jeux multijoueurs · robots, drones et machines agricoles sur des liaisons radio ou mobiles qui se coupent de temps en
temps.*

**Problème.** Les entrées, les commandes et le chat doivent arriver une seule fois et dans l'ordre, mais les positions et les relevés
de batterie doivent être à jour plutôt que fiables. TCP s'arrête à chaque perte pour renvoyer des données déjà anciennes, et UDP
simple perd des commandes. La liaison passe aussi par un NAT et doit être chiffrée.

**Fait à la main.**

- la restauration de session et un chemin de reconnexion,
- des numéros de séquence, des accusés de réception et une file de renvoi pour les commandes,
- un second chemin pour les échantillons, qui n'utilise rien de tout cela,
- des keepalives NAT et la configuration TLS des deux côtés.

**AdHoc.** Sur UDP, chaque pack est garanti par défaut, et vous nommez les packs qui peuvent être perdus :

```csharp
interface Volatile : _<(Client.PlayerPosition, Server.Telemetry)> { }   // instantanés : le suivant remplace le précédent

[UDP<Volatile>(30 * 60)]                          // sur UDP ; une session suspendue attend jusqu'à 30 minutes
interface GameLink : Connects<Client, Server> {   // pas de Resumable<...> ici : tout le reste est déjà garanti
    [l____________<(Client.Input, Client.PlayerPosition, Chat)>]
    [____________r<(Server.Score, Server.Telemetry, Chat)>]
    struct Play { }
}
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

À l'exécution :

- AdHocAgent déclare un tronçon garanti pour chaque hôte. Le tronçon couvre tout ce que l'hôte envoie, sauf `Volatile`. Quand le
  récepteur détecte un datagramme perdu, l'expéditeur rejoue les packs garantis de ce datagramme depuis son journal. Une position
  perdue disparaît, et la position suivante est déjà en route.
- Chaque datagramme coûte un en-tête de 9 octets, qui porte aussi les accusés de réception.
- La bibliothèque d'exécution maintient l'association NAT active avec un ping après 15 s sans envoi. Elle contrôle aussi le débit
  avec le contrôle de congestion et envoie des charges utiles de datagramme d'au plus 1200 octets.
- Avec `[Noise]` (NK, IK ou KK) sur la connexion, chaque datagramme est chiffré et authentifié (une étiquette de 16 octets).
- Une chaîne sur la connexion (`[Zstd]`, `[ChaCha20]`) s'applique à chaque pack, donc un datagramme perdu ne peut pas casser le
  compresseur ou l'algorithme de chiffrement pour les packs suivants.
- Quand un pair cesse toute communication, sa session identifiée est suspendue, comme sur TCP. Un joueur qui passe hors ligne peut
  alors revenir à la même session.
- `PlayerPosition` (deux floats, 64 bits) est un Value Pack : un seul nombre de 64 bits en C# et en Java, sans objet pour chaque
  échantillon.

![Client à gauche, Server à droite. Entre eux, une rangée de six datagrammes sur une ligne UDP pointillée. Chaque datagramme commence par un court segment d'en-tête qui porte son numéro. Une étiquette l'explique : en-tête de 9 octets, avec indicateurs, ID de connexion, série, numéro. Dans les datagrammes, les packs Input et Chat orange pleins, avec les numéros 1 à 5 et un petit symbole de journal, sont garantis. Les packs Position gris en pointillés ne sont pas garantis. Une marque rouge frappe le troisième datagramme, avec Input 3, Chat 4 et un Position : perdu. Le quatrième datagramme, avec seulement un Position, montre le trou dans les numéros, et le récepteur demande à continuer. Ligne un, garanti, ce que Server reçoit : Input 3 et Chat 4 reviennent dans le cinquième datagramme, avec l'étiquette « rejoué depuis le journal ». Les packs arrivent une seule fois, dans l'ordre : 1 2 3 4 5. Ligne deux, non garanti : le Position perdu porte une croix, et le Position suivant arrive. Le suivant le remplace, sans rejeu. En bas à gauche en orange : UDP<Volatile>(30 * 60), avec la légende : sur TCP, vous nommez les packs qui ne doivent pas être perdus. Sur UDP, vous nommez les packs qui peuvent être perdus. Une note : Position est PlayerPosition avec les champs float x et float y. Il fait 64 bits, un seul nombre : un Value Pack. Une carte de paramètres : keepalive 15 s pour le NAT, inactivité 30 s, mtu 1200 octets, fenêtre 256 KiB, contrôle de congestion activé, clé X25519. Chaque datagramme est chiffré et authentifié avec une étiquette de 16 octets.](docs/img/readme-udp-selective.fr-FR.svg)

**Pourquoi cela fonctionne.** La fiabilité est une déclaration pour chaque pack, par son nom :

- *Sur TCP, vous choisissez les packs qui ne doivent pas être perdus.*
- *Sur UDP, vous choisissez les packs qui peuvent être perdus.*

Un seul socket, une seule machine à états et un seul ensemble de gestionnaires transportent les deux types de packs. La récupération
des pertes, le keepalive NAT, le contrôle de congestion et le chiffrement font partie de la bibliothèque d'exécution, et ses
paramètres les ajustent. Vous ne les maintenez pas comme une couche séparée.

**Limites.**

- Pas en TypeScript : un navigateur ne peut pas ouvrir de socket UDP, donc un joueur dans un navigateur est un hôte séparé sur une
  connexion WebSocket.
- Dart prend en charge UDP dans `dart:io`, mais pas dans un build web.
- Une connexion `[UDP]` a son propre port et ne peut pas être dans un multiplexeur.
- Les journaux d'une connexion `[UDP]` ont une taille fixe de 100 MB pour chaque hôte émetteur.
- Identifiez la connexion avant d'envoyer des packs garantis.

→ MANUAL : [Connexions UDP](MANUAL.fr-FR.md#udp-connections) · [Chaque pack garanti, dans les deux sens](MANUAL.fr-FR.md#every-pack-guaranteed-both-ways) ·
[Laisser des packs non protégés sur UDP](MANUAL.fr-FR.md#leaving-packs-unguarded-on-udp) · [Règles des connexions UDP](MANUAL.fr-FR.md#rules-for-udp-connections) ·
[Chaînes par pack sur les connexions qui garantissent les packs](MANUAL.fr-FR.md#per-pack-chains-on-connections-that-guarantee-packs) ·
[Value Packs](MANUAL.fr-FR.md#value-packs)

</details>

<a id="r6-a-gateway-that-never-needs-a-schema-update"></a>
### R6. Une passerelle qui n'a jamais besoin d'une mise à jour de schéma

*Cas d'usage : des capteurs derrière une passerelle · des appareils derrière un NAT qui atteignent le cloud via un courtier de
rendez-vous · des tableaux de bord dans un navigateur qui atteignent des services privés via un hub · l'outil d'un technicien qui
atteint un véhicule via le backend que le véhicule a appelé.*

**Problème.** L'hôte intermédiaire décode chaque message et l'encode à nouveau, ce qui coûte deux passes et un objet sur le tas pour
chaque message. L'hôte intermédiaire voit aussi le texte en clair. Quand un message reçoit un nouveau champ, vous devez reconstruire
chaque passerelle et la déployer à nouveau.

**Fait à la main.**

- un pont avec sa propre copie de chaque type de message,
- votre propre procédé pour multiplexer de nombreux appareils sur une seule liaison montante,
- un chiffrement qui s'arrête à la passerelle,
- des files sans contre-pression de bout en bout.

**AdHoc.** Déclarez une **connexion virtuelle** entre les deux hôtes de terminaison, avec la passerelle seulement sur son chemin :

```csharp
interface SensorToGateway : Connects<Sensor, Gateway> { [_____lr_____<Ping>] struct One { } }   // les tronçons physiques
interface GatewayToCloud  : Connects<Gateway, Cloud>  { [_____lr_____<Ping>] struct One { } }

[Zstd(6), ChaCha20]                                   // de bout en bout : compressé une seule fois, scellé au-delà de la passerelle
interface SensorToCloud : VirtuallyConnects<Sensor, Cloud, Gateway> {
    int VirtuallyConnects<Sensor, Cloud, Gateway>.MaxTunnels => 65536;   // de nombreux capteurs, une seule liaison montante : un tunnel_id de 2 octets
    [l____________<(Sensor.Reading, Sensor.Alarm)>]
    [____________r<Cloud.Config>]
    struct Run { }
}
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

À l'exécution :

- Sensor et Cloud reçoivent la connexion complète (packs, acteur, machine à états) sur un tunnel. La passerelle reçoit un **Relay**
  généré et un routeur. Dans la région `Tunneling` du routeur, votre code associe un `tunnel_id` à la connexion sortante.
- Le relais transmet les octets de chaque tunnel, mais ne les décode pas et ne les assemble pas, et il n'a pas le schéma. Un tunnel
  de 1 GB et un tunnel de 64 octets lui coûtent la même mémoire.
- Quand la liaison montante est lente, le relais arrête ses lectures, et la contre-pression TCP atteint l'expéditeur d'origine. Aucune
  file ne grandit dans la passerelle.
- Quand un capteur disparaît au milieu d'une trame, seul son propre tunnel se termine, avec `ABORT`. La liaison montante et les
  autres tunnels continuent. Les acteurs, les échéances, `[Grouped]` et la remise garantie fonctionnent à travers un tunnel comme sur
  une liaison directe.
- La chaîne s'exécute seulement aux deux points de terminaison, donc la passerelle transmet des fragments compressés et chiffrés et ne détient
  aucune clé. Vous pouvez aussi ajouter une chaîne sur le tronçon radio : les chaînes sur les sauts protègent les liaisons, et une
  chaîne de tunnel protège la conversation.

![Quatre capteurs à gauche (tunnels 1 à 4), Gateway au milieu, Cloud à droite. De courts tronçons radio bleus vont des capteurs à la passerelle, chacun dans une fine gaine. Un tronçon porte des symboles de clé à ses deux extrémités, avec l'étiquette : chaîne de saut optionnelle pour chaque tronçon radio, protège seulement la liaison. Une épaisse liaison montante bleue va de la passerelle au Cloud. Elle transporte les trames de tunnel de tous les capteurs, mélangées, avec l'étiquette frame = [id][tid][len][data]…[0]. Le tunnel_id de chaque trame est violet, et les données sont hachurées comme scellées. Au-dessus, un faisceau imbriqué de lignes violettes en pointillés va de chaque capteur, par-dessus la passerelle, directement jusque dans le Cloud. Son étiquette est SensorToCloud: VirtuallyConnects<Sensor, Cloud, Gateway> avec [Zstd(6), ChaCha20] de bout en bout. Une enveloppe scellée se trouve sur le faisceau, avec une note : fragments scellés, la passerelle ne détient aucune clé. Dans la passerelle, il n'y a qu'un entonnoir, une petite table de routeur et trois puces. L'entonnoir est le Relay : il lit l'ID du pack et le tunnel_id et transmet des régions. La table de routeur est Tunneling (votre code) : tunnel_id vers la liaison montante. Les puces : pas de schéma, pas de clé, une seule région en mémoire. Une bulle orange : Sensor.Reading reçoit un nouveau champ, et vous ne reconstruisez pas la passerelle. Le tronçon radio du capteur 3 est coupé (disparu). Sa trame sur la liaison montante se termine par un ABORT rouge au lieu du terminateur. Seul le tunnel 3 se termine. La liaison montante et les autres tunnels continuent. En bas, une flèche de contre-pression orange pâle revient de la liaison montante, sous la passerelle, jusqu'à un capteur. La liaison montante est lente, le relais arrête ses lectures, la fenêtre TCP se ferme et l'expéditeur ralentit. C'est une contre-pression de bout en bout, et aucune file ne grandit dans la passerelle.](docs/img/readme-gateway-relay.fr-FR.svg)

**Pourquoi cela fonctionne.**

- La passerelle ne connaît pas le schéma. Quand les packs des capteurs changent, vous ne modifiez pas la passerelle et ne la
  déployez pas à nouveau.
- Une mémoire constante et une contre-pression de bout en bout remplacent des files qui grandissent.
- La charge utile reste confidentielle à travers le saut, car le relais n'a aucun code d'étage et ne voit aucun texte en clair.
- Une seule déclaration donne le code de la passerelle et le code des points de terminaison. AdHocAgent vérifie la route par rapport aux
  tronçons physiques.

Un relais est le bon choix seulement quand l'hôte intermédiaire ne doit pas lire ce qu'il transporte. Choisissez selon ce que l'hôte
intermédiaire doit faire :

| L'hôte intermédiaire doit… | Utilisez | Recette |
|:--|:--|:--|
| router des octets entre des connexions et ne jamais les lire | une connexion virtuelle et son Relay généré | celle-ci |
| être le seul port public devant un hôte caché | une connexion relayée dans un multiplexeur | [R3](#r3-one-public-port-for-many-services) |
| conserver une charge utile et la rejouer plus tard, sans son schéma | un trim | [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read), [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) |
| router selon les métadonnées et laisser la charge utile opaque | des en-têtes de pack et un trim | [R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) |
| répondre à un appel en appelant plus loin | un RPC en cascade | [MANUAL](MANUAL.fr-FR.md#cascading-rpc-multi-hop-relay) |
| examiner, transformer ou distribuer en éventail le contenu | un intermédiaire intelligent (Smart middle) que vous construisez à partir de l'API de flux (AdHoc n'en génère aucun) | [MANUAL](MANUAL.fr-FR.md#choosing-what-the-middle-tier-does) |

**Limites.**

- `[ChaCha20]` cache le contenu, mais ne l'authentifie pas. Un relais ne peut pas lire le tunnel, mais il peut modifier les octets,
  et les points de terminaison ne détectent pas cette modification. Pour l'intégrité, ajoutez un étage MAC.
- Pour une chaîne sur un tunnel, votre code injecte la clé aux deux points de terminaison, avec une nouvelle clé pour chaque flux.
- Pendant qu'un relais attend une connexion sortante lente, sa connexion entrante ne reçoit rien d'autre.
- Une connexion virtuelle passe seulement par des tronçons physiques et n'est jamais dans la liste d'un multiplexeur.

→ MANUAL : [Connexions virtuelles et relais](MANUAL.fr-FR.md#virtual-connections-and-relays) ·
[Déclarer une connexion virtuelle](MANUAL.fr-FR.md#declaring-a-virtual-connection) ·
[Connexions virtuelles en tunnel seul et structurées](MANUAL.fr-FR.md#tunnel-only-and-structured-virtual-connections) ·
[MaxTunnels](MANUAL.fr-FR.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay : la primitive d'exécution](MANUAL.fr-FR.md#relay-the-runtime-primitive-on-a-relay-host) · [Fermer un tunnel](MANUAL.fr-FR.md#closing-a-tunnel) ·
[Chaînes de transformation sur un tunnel](MANUAL.fr-FR.md#transform-chains-over-a-tunnel) ·
[Choisir ce que fait le niveau intermédiaire](MANUAL.fr-FR.md#choosing-what-the-middle-tier-does)

</details>

<a id="r7-live-dashboards-and-consoles-in-the-browser"></a>
### R7. Tableaux de bord et consoles en direct dans le navigateur

*Cas d'usage : applications web · consoles d'opérateur · tableaux de bord de flotte et de supervision.*

**Problème.** Un tableau de bord de navigateur en TypeScript a besoin de tout ceci sur une seule connexion :

- des données en direct que le serveur lui pousse,
- des appels typés vers le serveur,
- parfois une question du serveur en retour vers le navigateur,
- des abonnements qui prennent fin quand l'onglet se ferme.

**Fait à la main.**

- un point de terminaison de requêtes et un canal push séparé,
- une enveloppe texte avec une chaîne de type et un ID de requête,
- une map des requêtes en attente avec des délais d'expiration,
- une table des abonnés avec un balayeur,
- des interfaces TypeScript copiées depuis les classes du serveur,
- des ID de 64 bits envoyés sous forme de chaînes.

**AdHoc.** Une seule connexion et trois formes d'acteur, chacune avec son propre coût. `Dashboard` est un hôte `InTS`, et
`Server` est un hôte `InJAVA` :

```csharp
class Sample { int metric; longJS at; float value; }   // longJS : un champ de 64 bits maintenu dans ±2⁵², exact dans un number TypeScript

interface Console : Connects<Dashboard, Server>
{
    interface Notify : Actor                            // groupe de fonctions : envoi sans attente de réponse, dans les deux sens
    {
        [____________r<(Note, Alert)>] struct Messages { }
        [l____________<Flag>]          struct Flags    { }
    }

    (L____________, CpuList) getCpu(ForPeriod req);     // RPC : le navigateur interroge le serveur
    (____________R, Status)  status(NoArg _);           // RPC : le serveur interroge le navigateur

    [Idle(120)]                                         // un onglet qui cesse de renouveler est libéré
    interface Feed : Actor                              // avec état : jusqu'à 16 abonnements en direct par onglet
    {
        int Actor.MaxActiveInstances => 16;

        [L____________<Live, Subscribe>]
        struct Start { }

        [____________r<Sample>]                         // poussé par le serveur
        [l____________<Subscribe>]                      // renouvelle le bail
        [L____________<End, Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![Un tableau de bord de navigateur en TypeScript et un serveur Java, reliés par un seul WebSocket, avec trois couloirs pour trois formes de conversation. L'orange montre les packs que le navigateur envoie, le bleu montre les packs que le serveur envoie, et le jaune montre ce qui est généré. Notify, un groupe de fonctions : le serveur pousse Note et Alert, et le navigateur envoie Flag. Un seul objet partagé sur chaque hôte les sert, et il n'y a rien à obtenir, à suivre ni à libérer. Le RPC getCpu : l'instance appelante du navigateur passe par Call, Reply et End pendant que ForPeriod part et que CpuList revient. Le serveur répond par un contexte issu du pool, qu'il n'enregistre pas. Le RPC status a la même forme dans le sens opposé : le serveur demande et le navigateur répond. Feed : jusqu'à seize abonnements avec état sous Idle 120, chacun étant une paire d'instances avec sa propre adresse. Subscribe ouvre un abonnement, et le serveur pousse des packs Sample. Un renouvellement venant du navigateur garde l'abonnement actif. Sur le serveur, un sablier termine une instance quand le navigateur ne la renouvelle pas à temps. Les Samples du serveur lui-même ne comptent pas comme des renouvellements. Le socket répartit par ID de pack et par adresse d'acteur. Un cadenas indique que la clé du serveur scelle chaque enregistrement (Noise NK, ChaCha20-Poly1305), et le navigateur épingle cette clé. Une pastille indique : pas de chaînes de type, pas d'ID de corrélation, pas de switch, pas de balayeur.](docs/img/readme-recipe-dashboard.fr-FR.svg)


**À l'exécution.**

- Toutes les données passent sur un seul WebSocket, et le navigateur est le côté appelant. Le récepteur répartit par ID de pack et
  par adresse d'acteur, jamais par une chaîne de type.
- `Notify` est un seul objet partagé pour chaque hôte. Le navigateur appelle `Notify.Flags.send_Flag(flag, conn)` à tout moment, et
  il n'y a rien à obtenir, à suivre ni à libérer.
- `getCpu` : la réponse atteint le code qui a fait la demande, et votre code n'envoie aucun ID de requête. Quand le pool a des objets
  libres, aucun des deux côtés n'alloue d'objet acteur pour un appel.
- `Feed` : chaque abonnement est une paire d'instances avec sa propre adresse. Seuls les packs du navigateur renouvellent
  `[Idle(120)]`, pas les `Sample` que pousse le serveur. Par conséquent, les abonnements d'un onglet figé prennent fin
  automatiquement. Un onglet fermé ferme la connexion et toutes ses instances.
- Avec `[Noise(NoiseAttribute.Pattern.NK)]` sur la connexion, chaque connexion de ce type à l'exécution est chiffrée, sur `ws://`
  et sur `wss://`. Elle fait d'abord une négociation Noise NK, puis utilise ChaCha20-Poly1305 pour chaque enregistrement. Le client
  TypeScript épingle la clé du serveur dans la région générée « The keys of Noise ».

**Pourquoi cela fonctionne.**

- Une seule description est le contrat entre TypeScript et Java : types, push, appels dans les deux sens et cycle de vie d'un
  abonnement. Le générateur génère un code correspondant pour les deux extrémités, et vous modifiez le contrat à un seul endroit.
- Chaque forme ne paie que ce dont elle a besoin :
  - Un groupe de fonctions ne crée rien et ne suit rien.
  - Un RPC n'a besoin d'aucune map d'ID de requête, et le répondeur n'enregistre rien.
  - Un abonnement est une seule paire d'instances issue du pool.
- `longJS` garde les ID jusqu'à 2⁵² − 2 exacts dans un simple `number` TypeScript. Sur le fil, il les rend plus étroits, comme tout
  champ `[MinMax]`.

**Limites.**

- Un hôte TypeScript ne fait qu'appeler. Il ne peut pas accepter de connexions.
- La forme abrégée RPC ne fixe aucune limite au nombre d'appels simultanés. Pour fixer une limite, écrivez l'acteur complet avec
  `MaxActiveInstances`.
- Les gestionnaires s'exécutent sur les boucles de la connexion, donc un gestionnaire lent arrête son sens de circulation. Confiez
  les travaux longs à un autre thread.

→ MANUAL : [Quatre catégories d'acteur](MANUAL.fr-FR.md#four-kinds-of-actor) · [Acteur groupe de fonctions](MANUAL.fr-FR.md#function-group-actor) ·
[Méthodes RPC](MANUAL.fr-FR.md#rpc-methods) · [\[Deadline\] et \[Idle\]](MANUAL.fr-FR.md#per-instance-timers-deadline-and-idle) ·
[longJS](MANUAL.fr-FR.md#longjs-and-ulongjs) · [Clés d'un algorithme de chiffrement](MANUAL.fr-FR.md#keys-of-a-cipher) ·
[Les deux boucles](MANUAL.fr-FR.md#the-two-loops-threads-and-actor-handlers)

</details>

<a id="r8-long-running-jobs-with-progress-cancel-and-deadlines"></a>
### R8. Tâches de longue durée avec progression, annulation et échéances

*Cas d'usage : exports, rendus et rapports dans les applications · imports par lots sur un backend · routines de test sur un
contrôleur de terrain.*

**Problème.** Une tâche dure plusieurs minutes, et l'utilisateur veut voir sa progression, l'annuler et exécuter plusieurs tâches
en même temps. Le serveur doit limiter le nombre de tâches de chaque client et arrêter les tâches bloquées. Un message en retard ne
doit jamais relancer une tâche terminée.

**Fait à la main.**

- un point de terminaison de démarrage qui renvoie un ID de tâche,
- un point de terminaison d'interrogation périodique ou un canal push pour la progression,
- une table des tâches avec une colonne de statut, et un point de terminaison d'annulation,
- un minuteur pour chaque tâche et un compteur pour chaque client,
- du code spécial pour chaque condition de concurrence.

**AdHoc.** La tâche est un acteur avec état : une petite machine à états que les deux hôtes exécutent.

```csharp
interface Export : Actor
{
    int Actor.MaxActiveInstances => 8;                    // huit tâches par client à la fois

    [L____________<Reply, ExportRequest>]
    struct Call { }

    [____________R<Running, ExportAccepted>]
    [____________R<End, ExportRejected>]
    struct Reply { }

    [Deadline(600)]                                       // dix minutes propres à chaque tâche
    [____________r<ExportProgress>]                       // le serveur rend compte, l'état reste
    [l____________<ExportCancel>]                         // le client demande l'arrêt
    [____________R<End, (ExportResult, ExportCancelled)>]
    struct Running { }
}
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![À gauche se trouve la machine à états Export que les deux hôtes exécutent. Elle a quatre cases : Call, Reply, Running et End. La couleur de chaque flèche montre l'expéditeur. ExportRequest vient du client. ExportAccepted ou ExportRejected vient du serveur. ExportProgress du serveur et ExportCancel du client sont des boucles qui restent dans Running. ExportResult ou ExportCancelled va du serveur à End. Un sablier dans Running montre Deadline 600 secondes. Une légende indique que le serveur mène Running et que le client peut seulement demander. À droite se trouve une connexion avec trois paires d'instances, une pour chaque tâche, sous un compteur de 3 sur 8 (MaxActiveInstances). Chaque paire a sa propre adresse et son propre état. Deux paires sont dans Running, chacune avec son propre sablier à un niveau de remplissage différent. Une paire est encore dans Reply. Un neuvième Acquire aboutit à une case grise : null, refusé, rien n'est envoyé. Si un pair ouvre une neuvième instance, sa connexion est interrompue. En bas se trouve la condition de concurrence que l'epoch élimine. L'ExportCancel du client, avec l'epoch 2, croise l'ExportResult du serveur. L'instance du serveur est déjà libérée, donc l'annulation arrive pour une instance inconnue avec un epoch différent de 0, et le serveur l'abandonne. Le client reçoit le résultat, et la tâche est terminée.](docs/img/readme-recipe-long-jobs.fr-FR.svg)


**À l'exécution.**

- `Export.Acquire(conn)` (`acquire` en TypeScript) ouvre une tâche. Chaque tâche est une paire d'instances avec sa propre adresse,
  donc huit tâches peuvent s'exécuter en même temps sur un seul socket.
- Un neuvième `Acquire` renvoie `null` (`undefined` en TypeScript) et n'envoie rien. Si un pair ouvre une neuvième tâche, l'hôte
  considère ce pair comme hostile et interrompt la connexion. Placez votre propre règle d'admission (par exemple, un quota pour
  chaque compte) dans le point d'injection `Check limit`.
- Seul le serveur mène `Running`, donc le client peut seulement demander : `ExportCancel` est un pack de maintien. Le serveur décide
  avec `ExportCancelled` ou `ExportResult`. Le code généré refuse d'envoyer un pack que l'état courant n'autorise pas.
- Chaque transition incrémente l'epoch de 4 bits de l'instance, et chaque pack porte cet epoch. Une annulation qui croise le
  résultat arrive pour une instance du serveur qui n'existe plus. L'epoch de l'annulation n'est pas 0, donc le serveur l'abandonne,
  et le client reçoit le résultat comme d'habitude.
- `[Deadline(600)]` coûte un champ pour chaque instance et aucun objet minuteur. Quand le temps est écoulé, `OnDeadline` libère
  uniquement cette tâche, et la connexion et les autres tâches continuent.
- Dans `END OnActivate`, transmettez le résultat à un objet qui vit plus longtemps que la conversation. Ensuite, l'instance retourne
  dans son pool pour la tâche suivante.

**Pourquoi cela fonctionne.** Le cycle de vie d'une tâche est une seule machine à états déclarée, que les deux hôtes exécutent et
font respecter. Les conditions de concurrence habituelles ne peuvent pas se produire, car chaque état a un seul meneur et l'epoch
abandonne les anciens packs. Une tâche coûte une instance d'un pool et un champ d'échéance. Vous n'avez besoin ni de table des
tâches, ni d'interrogation périodique, ni de balayage.

**Limites.** Dans un état que le serveur mène, une annulation n'est qu'une requête à laquelle le serveur répond, et la description
le montre. `[Deadline]` et `[Idle]` terminent une seule instance, mais `[ReceiveTimeout]` et `[TransmitTimeout]` terminent toute la
connexion.

→ MANUAL : [Quand la forme courte RPC ne suffit pas](MANUAL.fr-FR.md#when-the-rpc-shorthand-is-not-enough) ·
[Le côté qui mène un état](MANUAL.fr-FR.md#the-side-that-leads-a-state) ·
[Ouvrir une instance et sa limite](MANUAL.fr-FR.md#opening-an-actor-instance-and-its-limit) ·
[Comment une instance se termine](MANUAL.fr-FR.md#how-an-actor-instance-ends) ·
[\[Deadline\] et \[Idle\]](MANUAL.fr-FR.md#per-instance-timers-deadline-and-idle) ·
[Votre code vit dans l'acteur](MANUAL.fr-FR.md#your-code-lives-in-the-actor)

</details>

<a id="r9-fan-out-subscriptions-with-leases"></a>
### R9. Abonnements distribués en éventail avec baux

*Cas d'usage : données de marché pour les traders · une nouvelle configuration ou une alerte pour chaque véhicule d'un modèle ·
salons de discussion · spectateurs d'une liste en direct.*

**Problème.** Un événement doit atteindre chaque abonné d'une alimentation, par n'importe quelle connexion ou n'importe quel
relais. Les abonnés arrivent et partent, et certains d'entre eux disparaissent sans désabonnement.

**Fait à la main.**

- des maps d'abonnés par ID de connexion, sous un verrou,
- des horodatages de bail et un thread balayeur,
- du code de nettoyage sur chaque chemin qui ferme une connexion,
- un chemin séparé pour les abonnés qui passent par une passerelle.

**AdHoc.** Un abonnement est un acteur avec état qui porte l'attribut `[Grouped]`, et `[Idle]` est son bail :

```csharp
interface Telemetry : Connects<Vehicle, Backend>
{
    [Idle(300)]                                   // un véhicule qui cesse de renouveler est libéré
    [Grouped]                                     // le Backend rassemble en groupes les instances de toutes les connexions
    interface Subscription : Actor
    {
        int Actor.MaxActiveInstances => 4;

        [L____________<Live, Vehicle.Subscribe>] // "modèle X, région Y"
        struct Start { }

        [____________r<(Backend.ConfigUpdate, Backend.RegionAlert)>]
        [l____________<Vehicle.Subscribe>]        // les renouvellements prolongent le bail
        [L____________<End, Vehicle.Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![La mémoire du backend contient Connection.Groups, une liste de trois groupes : modèle X région Y, modèle X région Z, et étage 3. Chaque groupe est une chaîne d'instances d'abonnement, liées par leurs propres champs prev et next. Un verrou se trouve en tête de chaque chaîne : le groupe est son propre verrou. Un ConfigUpdate entre dans le premier groupe et parcourt sa chaîne. Depuis chaque membre, un pack va dans la file d'envoi du véhicule de ce membre, donc un véhicule lent ne retarde pas les autres. À droite se trouvent six véhicules, chacun avec sa propre liaison vers le backend. Trois membres partent d'eux-mêmes. V4 sort du premier groupe après que son Unsubscribe a terminé l'instance. V3 s'efface du deuxième groupe quand Idle 300 expire, car V3 a cessé ses renouvellements. V6 tombe du troisième groupe quand un éclair coupe sa connexion. Le pied de page indique : pas de map d'abonnés, pas de balayeur, entrée et sortie en O(1) sans allocation, et Idle ne compte que ce que le véhicule envoie.](docs/img/readme-recipe-fanout.fr-FR.svg)


Votre code sur le backend (Java). Un abonnement rejoint un groupe, et un push parcourt un groupe :

```java
// un abonnement arrive : l'instance rejoint le groupe de son modèle et de sa région (groupFor est à vous)
Subscription.State.Start.OnReceived.Vehicle_Subscribe.handlers.add(
        (pack, conn, actor, transmitter) -> actor.join(conn, groupFor(pack)));

// un push vers un groupe : parcourez-le sous son propre verrou - chaque envoi ne fait que mettre en file
g.acquire();
try { for (Subscription s = g.head; s != null; s = s.next) Subscription.State.Live.ONE.transmitter.send(update, s.connection, s); }
finally { g.release(); }
```

**À l'exécution.**

- Rejoindre ou quitter un groupe coûte O(1) et n'alloue rien. Parcourez un groupe sous son propre verrou, avec `acquire` et
  `release` comme ci-dessus. TypeScript n'a qu'un seul thread, donc il parcourt un groupe sans verrou.
- Le parcours ne garde le verrou que pendant qu'il met des packs dans des files, car un envoi ne fait que mettre un pack dans la file
  de sa connexion. Une file pleine refuse le pack avec `false`, donc un véhicule lent ne retarde jamais les autres.
- Une instance quitte son groupe d'elle-même, dans son `Release`. Cela se produit après `Unsubscribe`, quand `[Idle]` ou un
  `[Deadline]` expire, ou quand sa connexion ou son tunnel se ferme. Par conséquent, un groupe ne contient jamais un abonné disparu.
- `[Idle]` ne compte que les packs qui viennent du véhicule. Les mises à jour que vous poussez vers un abonné disparu ne le
  maintiennent pas en vie.
- De la même manière, `Connection.Groups` garde des listes de groupes d'autres catégories : instruments, modèles, régions ou salons.
- Les abonnés derrière des hôtes relais fonctionnent de la même manière. Si vous déclarez l'acteur sur une connexion virtuelle, le
  serveur place dans ses groupes les instances de tous ses relais. Quand un tunnel se ferme, ses membres quittent leurs groupes.
- À l'intérieur d'une connexion, un acteur en multidiffusion (`MaxActiveInstances => +4`) ajoute une adresse de groupe sur le fil.
  `cast(pack, connection)` envoie le pack une seule fois, et le pair le remet à chaque membre.

**Pourquoi cela fonctionne.** Chaque façon dont la conversation peut se terminer met aussi fin à l'appartenance, donc vous n'avez
besoin ni de table des abonnés, ni de balayeur, ni d'enregistrements de bail. Les données que vous gardez pour un abonné sont dans
l'instance, et chaque gestionnaire reçoit l'instance. Pour les données de marché, les cotations deviennent plus petites avec
`[MinMax]`, les varints et `TimeSpanDef` pour les moments récents
([R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes)). Les ordres passent sur un tronçon garanti de la même
connexion ([R4](#r4-a-client-that-never-loses-an-order-or-an-event)).

**Limites.** Un groupe est une liste dans la mémoire d'un seul processus hôte. Si un backend a plusieurs processus, votre code doit
faire le routage entre eux. Un essaim `UNLIMITED` ne fixe aucune limite au nombre d'instances qu'un pair peut ouvrir. Utilisez-le
uniquement entre des hôtes de confiance.

→ MANUAL : [Acteurs de nombreuses connexions : \[Grouped\]](MANUAL.fr-FR.md#actors-of-many-connections-grouped) ·
[\[Deadline\] et \[Idle\]](MANUAL.fr-FR.md#per-instance-timers-deadline-and-idle) · [L'adresse de groupe](MANUAL.fr-FR.md#the-group-address) ·
[Comment une instance se termine](MANUAL.fr-FR.md#how-an-actor-instance-ends) · [Modes de concurrence](MANUAL.fr-FR.md#concurrency-modes)

</details>

<a id="r10-files-media-and-ota-updates-of-any-size-resumable"></a>
### R10. Fichiers, médias et mises à jour OTA de toute taille, avec reprise

*Cas d'usage : microprogramme pour véhicules et contrôleurs de terrain · pièces jointes vidéo dans une application de discussion ou
d'intervention sur le terrain · archives entre services.*

**Problème.** Des centaines de mégaoctets doivent passer par une liaison qui se coupe, vers un hôte qui ne peut pas les garder en
mémoire. Après une coupure, un transfert ne doit pas recommencer de zéro, et il ne doit pas attendre indéfiniment. Le récepteur doit
vérifier les données avant de les utiliser.

**Fait à la main.**

- des points de terminaison multipart ou de téléchargement par plages,
- un protocole de reprise avec des fragments et des décalages,
- des fichiers temporaires à chaque saut,
- une étape de somme de contrôle et un délai d'expiration pour chaque transfert,
- des vérifications de taille après l'arrivée des données.

**AdHoc.** Choisissez l'outil selon la forme du transfert :

| Le transfert | Déclarez | Ce que vous obtenez |
|:--|:--|:--|
| un fichier ou une archive de longueur connue | un champ `[S(N)] File` | une longueur varint, puis les octets, qui vont de votre source au socket et du socket à votre puits.<br>Si le total dépasse `N`, le récepteur le refuse avant de lire un octet de charge utile |
| une alimentation en direct, ou des données dont la longueur n'est pas connue au départ | un champ `[S(N)] Stream` | des fragments `[len][data] … [0x0000]`, chaque longueur sur deux octets.<br>La source peut s'arrêter tôt ou jamais.<br>Les deux côtés font respecter `[S(N)]` |
| des centaines de MB par une liaison qui se coupe | des packs de fragment dans un acteur avec état + `Resumable<Sender, Chunk>` | un socket perdu suspend la session.<br>Après la reconnexion, le journal renvoie exactement les données que le récepteur n'a pas reçues entières |
| un redémarrage, ou une panne plus longue que la session | un décalage dans un pack, que le récepteur garde dans un stockage persistant | une nouvelle session continue à partir de ce décalage |

AdHoc transfère ses propres projets de cette manière : chaque téléversement d'une description et chaque téléchargement de code
généré est une liste d'entrées `(path, [S(0x5_000_000)] Stream)`. AdHoc les compresse pendant qu'elles circulent, et aucun tampon,
nulle part, n'a la taille de l'archive.

Une mise à jour OTA par une liaison cellulaire utilise les deux dernières lignes ensemble :

```csharp
/**
<see cref = 'InJAVA'/>-                                  // sur le véhicule, FirmwareChunk est abstrait...
<see cref = 'FirmwareChunk'/>
<see cref = 'InJAVA'/>                                   // ...et tous les autres packs sont concrets
*/
struct Vehicle : Host { }

class FirmwareChunk { uint offset; [D(65_536)] Binary[,] data; }   // jusqu'à 64 KiB par fragment

[Resumable(60 * 60 * 24)]                                // une session suspendue attend un jour
interface Telemetry : Connects<Vehicle, Fleet>
{
    /* ... vos états d'authentification ... */

    interface Update : Actor
    {
        int Actor.MaxActiveInstances => 1;               // une seule mise à jour à la fois par véhicule

        [____________R<Offered, FirmwareOffer>]          // taille, un sha256 [D(32)] Binary[], une signature [D(64)] Binary[]
        struct Start { }

        [L____________<Downloading, Accept>]             // Accept { uint from_offset; }
        [L____________<End, Decline>]
        struct Offered { }

        [Deadline(6 * 3600)]                             // six heures au maximum
        [____________r<FirmwareChunk>]
        [l____________<Progress>]
        [L____________<End, (Installed, Rejected)>]
        struct Downloading { }
    }

    interface FromFleet : Resumable<Fleet, FirmwareChunk> { int resumable_megabytes => 128; }
}
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![Bande du haut : le backend lit sur le disque une image de 100 MB, par blocs, dans un seul petit tampon de socket. Un train de packs FirmwareChunk passe le long du fil. Chaque pack a un décalage et jusqu'à 64 KiB de données. Sur le véhicule, les données de chaque fragment arrivent comme une fenêtre du tampon de réception. Elles vont directement en flash, sans tableau de 64 KiB. Chaque hôte a une jauge de mémoire plate : un tampon pour chaque sens, pour des données de toute taille. Bande du milieu : la machine à états Update, avec les états Start, Offered, Downloading et End. FirmwareOffer (un sha256 de 32 octets et une signature de 64 octets) vient du backend. Accept avec from_offset, ou Decline, vient du véhicule. FirmwareChunk et Progress sont des boucles sur Downloading. Installed ou Rejected va à End. Downloading a un sablier avec une Deadline de six heures et un badge : MaxActiveInstances 1, une seule mise à jour à la fois. Bande du bas : une barre de progression avec une cellule pour chaque fragment. À un éclair, le socket est perdu et le backend suspend la session. Après la reconnexion, l'authentification et la revendication, le véhicule indique sa position. Les deux cellules après cette position ont un contour : le journal les renvoie, une fois chacune et dans l'ordre. Le fragment que la perte a coupé continue à partir de l'octet où il s'est arrêté. À un symbole marche/arrêt, le véhicule redémarre et sa session disparaît. Un marqueur orange, Accept avec from_offset, montre une nouvelle session qui continue à partir du décalage que le véhicule a gardé.](docs/img/readme-recipe-big-transfers.fr-FR.svg)


**À l'exécution.**

- L'utilisation de la mémoire n'augmente pas. Un conduit `File` ou `Stream` déplace les octets par blocs entre votre source ou votre
  puits et l'unique tampon de socket de son sens. Dans la mise à jour OTA, `FirmwareChunk` est abstrait sur le véhicule, donc les
  données de chaque fragment arrivent sous forme de fenêtres du tampon de réception. Votre code écrit ces fenêtres directement en
  flash, sans tableau de 64 KiB.
- Coupures courtes : le backend suspend la session, avec `Update` dans `Downloading`. Le véhicule revient, et votre authentification
  revendique la session. Ensuite, le véhicule indique la position jusqu'à laquelle ses données sont entières. Le backend renvoie son
  journal à partir de cette position : chaque fragment une seule fois, dans l'ordre. Un fragment que la perte a coupé au milieu
  continue à partir de l'octet où le socket s'est arrêté.
- Redémarrages et longues pannes : le journal ne dure que tant que dure la session suspendue (ici, un jour). Après un redémarrage, le
  véhicule n'a plus son côté du journal. Pour ce cas, le véhicule garde son décalage dans un stockage persistant et répond
  `Accept { from_offset }` dans une nouvelle session. Le backend se place à cette position dans son fichier image. Sans `FromFleet`,
  ce décalage seul donne une variante sans journal.
- `sha256` et `signature` sont des tableaux `Binary` de taille fixe sans préfixe de longueur. Votre code les vérifie avant de
  répondre `Installed`. `[Deadline]` termine un téléchargement bloqué. `MaxActiveInstances => 1` refuse une deuxième mise à jour.

**Pourquoi cela fonctionne.** Vous déclarez la reprise, et vous ne la construisez pas. Pour les coupures, il vous faut un pack de
fragment et un tronçon garanti. Pour les redémarrages, il vous faut un seul champ de décalage. Le déroulement de la mise à jour est
une seule machine à états que les deux côtés exécutent : offre, acceptation ou refus, téléchargement avec progression, installation
ou rejet.

Une image de 1 GB utilise les mêmes tampons de socket qu'un pack de statut de 64 octets. La description fixe le seul coût
supplémentaire : sur le backend, jusqu'à 128 MB de journal non acquitté, pour chaque connexion de véhicule. Ce journal est d'abord
en mémoire, puis dans des fichiers de 4 MB sur le disque. La variante avec un décalage seul n'a pas ce coût.

**Limites.** Un `Stream` ou un `File` peut être en transit au moment d'une perte. Il continue à partir de l'octet où il s'est arrêté
uniquement si son pack est garanti et si le journal est encore disponible. Un redémarrage perd le journal, donc les liaisons qui se
coupent utilisent des packs de fragment : leur décalage reste après la perte du journal. Une source de conduit s'exécute sur la
boucle d'émission et doit répondre rapidement à `Read`. Le côté appelant restaure son propre état quand `resume` se déclenche.

→ MANUAL : [Conduits bruts](MANUAL.fr-FR.md#raw-conduits---stream-and-file) · [Le plafond de taille \[S(N)\]](MANUAL.fr-FR.md#the-size-cap-of-a-conduit---sn) ·
[Remettre une archive de toute taille](MANUAL.fr-FR.md#worked-example---delivering-an-archive-of-any-size) ·
[Binary, File ou Stream](MANUAL.fr-FR.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes) ·
[Remise garantie](MANUAL.fr-FR.md#guaranteed-delivery) · [Packs en transit lors d'une perte](MANUAL.fr-FR.md#packs-in-flight-at-the-moment-of-loss) ·
[Packs abstraits](MANUAL.fr-FR.md#abstract---your-code-holds-the-data) ·
[Restaurer un côté récepteur](MANUAL.fr-FR.md#restoring-the-state-of-a-receiving-side)

</details>

<a id="r11-a-log-broker-that-compresses-once-and-fans-out"></a>
### R11. Un courtier de journaux qui compresse une seule fois et distribue en éventail

*Cas d'usage : journaux d'événements et d'audit · historique de télémétrie · journaux de trajets des appareils.*

**Problème.** Des producteurs envoient des événements, et un courtier les écrit sur le disque et les remet à de nombreux
consommateurs. L'un de deux problèmes se produit :

- Le courtier décompresse chaque lot et le compresse à nouveau pour chaque consommateur.
- La compression a lieu en dehors du protocole, et les messages typés sont perdus.

Le courtier dépend aussi de chaque schéma d'événement.

**Fait à la main.**

- des enveloppes de lot avec un indicateur de compression,
- un courtier qui décode les enregistrements pour les ajouter et les encode à nouveau pour chaque consommateur,
- un registre de schémas que le courtier lit.

**AdHoc.** Placez un trim dans une chaîne de transformation : `Zstd` à gauche du point de coupe, `ChaCha20` à droite. Voici
l'exemple détaillé du MANUAL :

```csharp
interface FromProducer : IfSendingFrom<Producer, ProducerToBroker> { }
interface FromBroker   : IfSendingFrom<Broker,   BrokerToConsumer> { }

// stocké compressé : le courtier déchiffre la liaison, garde le blob Zstd et ne voit jamais d'Event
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
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![Un producteur détient un Event typé. Il compresse l'Event une seule fois avec Zstd et le chiffre avec ChaCha20 pour sa liaison. Le courtier n'exécute que l'algorithme de chiffrement inverse, avec la clé de cette liaison. Il ajoute le blob compressé à un journal en ajout seul, fait de briques marquées de la lettre z. L'étiquette du journal indique : blobs Zstd, jamais un Event. Le courtier n'a ni schéma, ni compresseur, ni code Event. À la sortie, le courtier chiffre les mêmes octets avec la clé de liaison de chaque consommateur. Quatre consommateurs déchiffrent et décompressent les octets et obtiennent un Event typé. Un tableau en dessous montre : compression 1 fois chez le producteur, nouvelle compression 0 fois dans le courtier, décompression N fois chez les consommateurs. Une règle montre la chaîne : feuille, Zstd, le marqueur du point de coupe, ChaCha20, fil. Le courtier n'exécute que la partie à droite du point de coupe. La partie à gauche du point de coupe est la forme stockée, un blob Zstd.](docs/img/readme-recipe-log-broker.fr-FR.svg)


**À l'exécution.**

- Producteur → courtier : le producteur sérialise et compresse l'`Event` une seule fois, puis le chiffre pour cette connexion. Le
  courtier n'exécute que `ChaCha20⁻¹` et ajoute les octets compressés à son journal : `store(bytes)`.
- Courtier → consommateur : le courtier renvoie les mêmes octets, `replay(bytes)`, chiffrés avec la clé de connexion de ce
  consommateur. Le consommateur déchiffre et décompresse les octets et obtient un `Event` typé.
- Sur le courtier, `Event` correspond à des octets en entrée et à des octets en sortie. Le courtier ne construit jamais d'`Event` et
  n'en encode jamais à nouveau. Pour cette raison, le générateur ne donne au courtier aucun code pour le type `Event`.
- Tous les autres tronçons exécutent la chaîne complète, avec un `Event` typé aux deux extrémités.

**Pourquoi cela fonctionne.** N consommateurs coûtent une compression, pas N. Le disque reste petit, et le courtier n'a ni
compresseur ni schéma. Quand les événements reçoivent de nouveaux champs, vous ne modifiez pas le courtier et vous ne le
reconstruisez pas. Chaque liaison a sa propre clé de session pour le chiffrement, et le journal reste compact. La conservation et le
rejeu utilisent les octets du disque tels quels. Vous pouvez garder les consommateurs en direct sous forme d'acteur `[Grouped]`
avec un bail `[Idle]` ([R9](#r9-fan-out-subscriptions-with-leases)).

**Limites.**

- Les deux liaisons ont besoin d'un transport chiffré : le `ChaCha20` au niveau du pack utilise les clés de session de chaque
  connexion. Le courtier détient ces clés et voit le texte en clair compressé.
- Si le courtier ne doit pas voir le texte en clair, utilisez votre propre étage de chiffrement avec une clé que seuls les
  producteurs et les consommateurs partagent. Placez alors le point de coupe à l'extrémité côté fil : c'est le magasin sans clés de
  [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read).
- La chaîne à gauche du point de coupe (`Zstd` et son niveau) est le format persistant du journal. Nommez-la une seule fois dans un
  flow. Pour la modifier, déclarez un nouveau flow à côté de l'ancien, et ne modifiez pas l'ancien flow.

→ MANUAL : [Un courtier de journaux sans connaissance du schéma](MANUAL.fr-FR.md#worked-example---a-schema-blind-log-broker) ·
[La profondeur décide de ce que le magasin doit exécuter](MANUAL.fr-FR.md#the-depth-decides-what-the-store-must-run) ·
[Les trois trims](MANUAL.fr-FR.md#the-three-trims-and-who-holds-what) · [Clés d'un algorithme de chiffrement](MANUAL.fr-FR.md#keys-of-a-cipher) ·
[Pièges des trims](MANUAL.fr-FR.md#trim-pitfalls)

</details>

<a id="r12-least-knowledge-hosts-every-role-sees-only-its-own-messages"></a>
### R12. Hôtes à connaissance minimale : chaque rôle ne voit que ses propres messages

*Cas d'usage : niveaux de clients d'essai et payants · consoles du personnel · services partenaires et d'analytique · classes
d'appareils avec des droits différents.*

**Problème.** Chaque service et chaque client lie la même bibliothèque de messages. Par conséquent, un client invité a le code pour
construire les messages du personnel, et un service d'analytique a les types d'identifiants de connexion. Les gestionnaires
vérifient à la main « qui peut envoyer quoi, et quand ».

**Fait à la main.**

- une bibliothèque de messages partagée sur tous les hôtes,
- un middleware d'autorisation qui examine les types de messages pour chaque rôle,
- des vérifications d'ordre dans les gestionnaires (« pas avant l'authentification »),
- des sous-ensembles de DTO pour chaque niveau de client,
- des limites spéciales contre les pairs qui ouvrent trop ou envoient trop.

**AdHoc.** Une connexion liste les packs que chaque côté peut envoyer dans chaque état, et des étiquettes et des modèles de filtre
sélectionnent les packs par rôle :

```csharp
public class Catalog
{
    public class Item  { int sku; string title; }
    public class Price { int sku; long cents; }

    /// 🔒 personnel uniquement
    public class Margin { int sku; int percent; }
}

[SkipDoc(@"🔒")]
interface NoStaff<SCOPE> { }                    // une règle écrite une fois, appliquée partout

interface GuestLink : Connects<Shop, Guest>
{
    [l____________<NoStaff<@Catalog>>]          // Item et Price : Margin n'est pas dans le code de Guest
    [____________r<Guest.Browse>]
    struct Start { }
}

interface StaffLink : Connects<Staff, Shop>
{
    [L____________<Authorizing, Staff.Login>]   // avant l'authentification : Login, rien d'autre
    struct Start { }

    [____________R<Working, Welcome>]
    [____________R<Close, Denied>]
    struct Authorizing { }

    [l____________<Staff.SetPrice>]
    [____________r<@Catalog>]                   // le personnel voit tout le catalogue, Margin compris
    struct Working { }
}
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![Une matrice. Les lignes sont les hôtes : Guest en TypeScript, Staff en C# et Shop en Java. Les colonnes sont les packs : Item, Price, Margin avec une étiquette cadenas, Browse, Login, Welcome et Denied, SetPrice. Une cellule pleine signifie que le pack est généré dans cet hôte. Une cellule vide signifie que le pack n'est pas dans le code de cet hôte. Guest n'a que Item, Price et Browse. Staff a tous les packs sauf Browse. Shop les a tous. Un entonnoir portant l'étiquette SkipDoc cadenas garde Margin hors de la liaison des invités et barre la cellule Guest Margin. À gauche se trouvent les états de la liaison du personnel. Start n'accepte que Login venant de Staff. Dans Authorizing, Shop répond Welcome ou Denied. Denied va à Close, et Welcome va à Working. Dans Working, Staff envoie SetPrice, et Shop envoie le catalogue. Un SetPrice barré dans Start est refusé avant de partir et signalé comme DISCARDED_BYSTATE. À droite se trouvent quatre garde-fous. Un pack que l'état n'autorise pas est refusé et signalé. Un ID de pack inconnu ferme la connexion comme une liaison perdue. Une instance de plus que MaxActiveInstances interrompt la connexion. Un conduit au-dessus de son plafond S(N) provoque une exception.](docs/img/readme-recipe-least-knowledge.fr-FR.svg)


| Hôte | Son code généré contient | Absent de son code |
|:--|:--|:--|
| `Guest` (TypeScript) | `Item`, `Price`, `Browse` | `Margin`, `Login`, `SetPrice`, `Welcome`, `Denied` |
| `Staff` (C#) | `Login`, `Welcome`, `Denied`, `SetPrice`, `Item`, `Price`, `Margin` | `Browse` |
| `Shop` (Java) | les huit packs | - |

**À l'exécution.**

- Le code d'un hôte ne contient que les parties que l'hôte utilise. Ce sont ses connexions, les packs qu'il envoie ou reçoit, et les
  types dont ces packs sont faits. Un pack qu'un rôle ne doit pas envoyer ni analyser n'est pas dans le code de l'hôte de ce rôle.
- Avant qu'un pack ne parte, l'état courant vérifie son ID. Un `SetPrice` avant l'authentification est refusé et signalé
  (`DISCARDED_BYSTATE`). Un ID inattendu qui arrive va au gestionnaire d'erreurs du récepteur.
- Si le récepteur ne peut pas du tout répartir un ID de pack, il ferme la connexion comme une liaison perdue, et une session avec
  reprise est suspendue. Sur une ligne série, le récepteur abandonne uniquement cette trame. Si un pair ouvre une instance d'acteur
  de plus que `MaxActiveInstances`, sa connexion est interrompue. Un conduit au-dessus de son `[S(N)]` échoue avec une exception.
- Un hôte qui ne fait que garder une charge utile derrière un trim ne reçoit aucun code pour le type de la charge utile
  ([R1](#r1-object-storage-that-keeps-bytes-it-cannot-read)).

**Pourquoi cela fonctionne.** La structure du code généré donne à chaque hôte le moindre privilège. Un pack qu'un hôte ne doit pas
envoyer ni analyser n'est pas dans son code généré. Les machines à états générées des deux côtés font respecter l'ordre du
protocole, pas le code de vos gestionnaires. Les étiquettes rendent une grande description facile à gérer : un nouveau pack dans
`Catalog` avec l'étiquette 🔒 reste de lui-même hors de la liaison des invités.

**Limites.**

- Ce n'est pas de l'authentification. Pour savoir qui est le pair, il vous faut toujours votre authentification et l'épinglage de la
  clé du serveur par le transport.
- Un pack que deux niveaux partagent est dans le code des deux niveaux. Si les niveaux doivent avoir des packs différents, divisez
  le pack.
- Les motifs de filtre sont des expressions régulières sensibles à la casse et non ancrées. Une étiquette emoji doit correspondre point
  de code par point de code.
- Des personnes avec des droits différents sur un même hôte sont des rôles, pas des hôtes : voir
  [R23](#r23-roles-and-rights-who-may-use-what-on-one-host).

→ MANUAL : [Déclarer une connexion](MANUAL.fr-FR.md#declaring-a-connection) · [Pack Sets](MANUAL.fr-FR.md#pack-sets) ·
[Filtrer par nom et par documentation](MANUAL.fr-FR.md#filtering-a-set-by-name-and-by-documentation) ·
[Modèles de filtre](MANUAL.fr-FR.md#filter-templates-f) ·
[Ce que le générateur produit pour les acteurs et les états](MANUAL.fr-FR.md#what-the-generator-produces-for-actors-and-states) ·
[Ce qui fait qu'un hôte est à mettre à jour](MANUAL.fr-FR.md#what-makes-a-host-one-to-update) · [Perte et intention](MANUAL.fr-FR.md#loss-versus-intent)

</details>

<a id="r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes"></a>
### R13. Chaque octet coûte du temps d'antenne : la télémétrie en une poignée d'octets

*Cas d'usage : traceurs et véhicules sur des liaisons cellulaires ou satellite · radio basse consommation · applications mobiles
sur des données facturées à l'usage · tout flux d'échantillons qui ne s'arrête jamais.*

**Problème.** Des milliers d'appareils envoient un échantillon chaque seconde, et chaque octet coûte du temps d'antenne, de la
batterie et de l'argent. Un format texte répète les noms des champs et écrit les nombres sous forme de chiffres. Les dispositions
empaquetées à la main cessent de correspondre entre le microprogramme et le backend, et personne ne se souvient du décalage ou de
l'échelle d'une valeur brute.

**Fait à la main.**

- un empaquetage de bits pour chaque message et chaque langage,
- des conventions « valeur × 10 dans un short » dans un wiki,
- des astuces spéciales pour les horodatages.

**AdHoc.** Déclarez ce que vous savez de chaque valeur : sa plage, où ses valeurs se regroupent et à quel point elle est récente.
Le générateur choisit ensuite la forme sur le fil. Votre code continue d'utiliser la valeur physique (la couche exTernal), et les
codes restent dans le code généré et sur le fil.

```csharp
class SecondsADay : TimeSpanDef                       // un moment récent : 3 octets, par pas de 6 ms
{
    public TimeSpan interval  => TimeSpan.FromDays(1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
enum Gear { P, R, N, D }                              // 4 valeurs : un code de 2 bits
class UnitAttribute : Attribute { public UnitAttribute(string symbol) { } }   // vos propres métadonnées

class Sample
{
    SecondsADay                          taken;       // 3 octets au lieu de 6 pour un DateTime
    [Unit("degC"), MinMax(-40, 125)] short coolant;   // 166 valeurs : 1 octet, envoyé comme valeur + 40
    [MinMax(0, 100)]                 byte  fuel_pct;  // 101 valeurs : un champ de 7 bits
    Gear                                   gear;      // 2 bits
    bool                                   ignition;  // 1 bit
    [X(1_000)]                       int   accel;     // ZigZag autour de 0 : dans ±127, un bit de longueur + 1 octet
    [V(30_000, 0)]                   int   lease;     // en général près de 30 000 : envoyé comme 30 000 - valeur
    ushort?                                dtc;       // absent : un bit de nullité, rien d'autre
}
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![Vous déclarez ce que vous savez, et le générateur choisit les bits. Les huit champs d'un Sample de télémétrie sont répartis en trois colonnes : la déclaration, ce qu'elle dit des valeurs, et le coût sur le fil. Une fenêtre TimeSpanDef d'environ les 28 dernières heures coûte 3 octets. Une température MinMax(-40, 125) coûte 1 octet et passe comme valeur + 40. Un pourcentage MinMax(0, 100) coûte 7 bits. Une énumération à quatre valeurs coûte 2 bits. Un bool coûte 1 bit. Ces champs de bits sont regroupés et arrondis à des octets entiers. Un varint X(1_000) a des valeurs généralement petites, positives ou négatives. Dans ±127, il coûte un bit de longueur et un octet. Un varint V(30_000, 0) a des valeurs généralement proches de son plafond. Près de 30 000, il coûte un bit de longueur et un octet, et loin de 30 000 il coûte deux octets. Les bits de longueur vont dans les octets des champs de bits. Un ushort nullable absent coûte un bit de nullité. Un ruban en dessous montre trois couches. Ce sont les valeurs exTernal que votre code voit, les codes inTernal dans l'objet généré, et les bits et octets ioT sur le fil. Une bulle indique que l'attribut personnalisé Unit et la plage deviennent des constantes dans tous les langages et ne passent jamais sur le fil. Une autre bulle indique que le pack Reading détaillé du MANUAL fait 14 octets après son ID de pack.](docs/img/readme-airtime-bits.fr-FR.svg)


**À l'exécution.**

- **Plages.** `[MinMax]` stocke `value - min`, donc seule l'étendue fixe la largeur. Une étendue inférieure à 128 est un champ de
  bits qui partage des octets avec les autres champs de bits du pack. Une étendue jusqu'à 255 prend un octet. Une étendue plus
  grande prend exactement les octets dont elle a besoin, donc 3, 5, 6 ou 7 octets sont aussi possibles.
- **Distributions.** `[A]`, `[V]` et `[X]` indiquent où les valeurs se regroupent : près d'un plancher, d'un plafond ou d'un centre.
  Le générateur soustrait ce point, donc un petit nombre passe sur le fil. Un varint AdHoc ne porte pas de signe : une petite
  variation négative ne coûte jamais 10 octets.
- **Temps et petits packs.** `DateTime` fait 6 octets. `TimeSpanDef` ne paie que pour une fenêtre de moments récents, et
  `DateTimeDef` uniquement pour une plage déclarée. Un pack dont les champs tiennent dans 64 bits est un Value Pack : un seul
  entier, aucun objet (TypeScript : jusqu'à 53 bits).
- **Ni noms, ni étiquettes.** Un pack est son ID et ses champs par position. Le pack `Reading` détaillé du MANUAL fait 14 octets après
  son ID de pack. Il a un ID de capteur, une température avec une plage, un bit d'alarme, un varint de pression, une séquence
  facultative, une étiquette et deux échantillons.
- **Unités sous forme de constantes.** `[Unit("degC")]` devient une constante du champ dans tous les langages et ne passe jamais sur
  le fil. Avec cette constante et les `MIN` / `MAX` générés, un tableau de bord TypeScript dimensionne sa jauge sans aucun nombre
  copié.

**Pourquoi cela fonctionne.** Le générateur génère une seule disposition des bits pour tous les hôtes et tous les langages, donc le
microprogramme et le tableau de bord sont toujours d'accord sur les décalages et les échelles. Vous écrivez une seule fois votre
connaissance du domaine, et elle devient l'encodage. AdHocAgent vérifie ces déclarations et refuse :

- une plage avec une seule valeur,
- deux attributs de plage sur un même champ,
- un varint dont l'étendue tient dans un octet.

**Limites.** Une plage déclarée est une limite stricte : vous ne pouvez pas envoyer une valeur en dehors de celle-ci. L'ordre des
champs fait partie du format sur le fil. `TimeSpanDef` est uniquement pour les moments récents. Si le `[MinMax]` d'un `double` tient
dans un `float`, le champ devient un `float`.

→ MANUAL : [Comment les valeurs deviennent des octets](MANUAL.fr-FR.md#how-values-become-bytes) ·
[Réduire avec MinMax](MANUAL.fr-FR.md#narrowing-a-primitive-field-with-minmax) ·
[Les attributs varint](MANUAL.fr-FR.md#the-varint-attributes-a-v-and-x) ·
[TimeSpanDef](MANUAL.fr-FR.md#timespandef-a-recent-moment) · [Value Packs](MANUAL.fr-FR.md#value-packs) ·
[La disposition d'un pack sur le fil](MANUAL.fr-FR.md#the-layout-of-a-pack-on-the-wire) ·
[Constantes de plage](MANUAL.fr-FR.md#range-constants-in-the-generated-code) · [Attributs personnalisés](MANUAL.fr-FR.md#custom-attributes)

</details>

<a id="r14-protocol-enforced-workflows-no-command-out-of-order"></a>
### R14. Workflows imposés par le protocole : aucune commande hors séquence

*Cas d'usage : un bras robotisé, un AGV ou une grue qui ne bouge qu'une fois armé · consoles d'opérateur pour le pilotage d'appareils,
back-offices de paiement et déploiements · tout endroit où une commande dangereuse doit suivre une séquence.*

**Problème.** Le mouvement n'est autorisé qu'après une étape d'armement explicite. Le robot doit refuser un jog qui arrive pendant qu'il
est désarmé, et il doit s'arrêter quand la console n'envoie rien (un dispositif d'homme mort). Une deuxième session de mouvement ne doit
jamais s'ouvrir sur la liaison.

**Fait à la main.**

- une machine à états de chaque côté, que les revues de code maintiennent identiques,
- des gardes dans chaque gestionnaire,
- des minuteurs de pulsation,
- des tables de verrous.

**AdHoc.** La conversation est une machine à états dans la description. Des attributs sur les états fixent les délais :

```csharp
interface Control : Connects<Console, Robot>
{
    interface Motion : Actor
    {
        int Actor.MaxActiveInstances => 1;                  // une session de mouvement par liaison

        [L____________<Arming, Console.Arm>]                 // seul un Arm fait quitter Safe
        struct Safe { }

        [Deadline(3)]                                        // le robot répond sous 3 s
        [____________R<Armed, Robot.ArmedAck>]
        [____________R<End, Robot.Refused>]
        struct Arming { }

        [Idle(1)]                                            // bail d'homme mort : détenu par le Robot
        [l____________<(Console.Jog, Console.Heartbeat)>]
        [____________r<Robot.Pose>]
        [L____________<End, Console.Disarm>]
        struct Armed { }
    }

    (L____________, Robot.Status) status(Console.StatusQuery q);   // une lecture ponctuelle à côté du workflow
}
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![La machine à états Motion de Control entre Console et Robot. La Console mène Safe, qui passe à Arming sur Console.Arm. Le Robot mène Arming, que Deadline(3) limite. Arming passe à Armed sur Robot.ArmedAck ou se termine sur Robot.Refused. La Console mène Armed. Armed reste sur Jog et Heartbeat venant de la Console et sur Pose venant du Robot, et se termine sur Console.Disarm. Le Robot détient le bail Idle(1) d'Armed. En bas à gauche : les émetteurs générés de la Console, avec une méthode d'envoi pour chaque pack que l'état autorise. Safe a Arm, Arming n'en a aucune, et Armed a Jog, Heartbeat et Disarm. Une carte en pointillés montre que Safe n'a pas de méthode pour Jog. En bas au milieu : si un Jog est envoyé dans Safe, il est refusé avant de partir, avec DISCARDED_BYSTATE. Un deuxième Motion que le pair ouvre interrompt la connexion. Un deuxième Acquire local renvoie null. L'epoch abandonne un pack en retard venant d'un état précédent. En bas à droite : la chronologie du Robot dans Armed. Des impulsions Jog et Heartbeat arrivent, puis une seconde de silence. Ensuite OnDeadline se déclenche, et votre code effectue un arrêt sûr, pendant que la connexion reste ouverte. Seuls les packs reçus comptent.](docs/img/readme-guarded-workflow.fr-FR.svg)


**À l'exécution.**

- **Les deux hôtes exécutent la même machine.** Chaque état a un émetteur généré avec une méthode d'envoi uniquement pour les packs que
  cet hôte peut envoyer dans cet état. Sur la console, l'émetteur de `Safe` a un envoi pour `Arm` et aucun pour `Jog`.
- **Chaque état protège ses packs.** Si votre code envoie quand même un `Jog`, le code généré le refuse avant qu'il parte
  (`DISCARDED_BYSTATE`). Un ID inattendu qui arrive va au gestionnaire d'erreurs du récepteur. Seul le côté qui mène un état peut le
  faire passer à l'état suivant. Un epoch de 4 bits abandonne un pack en retard.
- **Des minuteurs pour chaque instance.** `[Deadline(3)]` limite le temps qu'une instance reste dans `Arming`. Le robot détient le bail
  `[Idle(1)]`, car le robot ne mène pas `Armed`. Si aucun `Jog` ni `Heartbeat` n'arrive pendant une seconde, `OnDeadline` se déclenche,
  et votre code arrête les axes à cet endroit, pendant que la connexion reste ouverte.
- **Un seul nombre limite chaque liaison à une session.** Avec `MaxActiveInstances => 1`, un deuxième `Acquire` local renvoie `null`.
  Si un pair ouvre une instance de plus, l'hôte considère le pair comme hostile et interrompt la connexion. La limite s'applique à
  chaque connexion. Pour une règle qui couvre de nombreuses consoles, écrivez votre code dans le point d'injection `Check limit`.

**Pourquoi cela fonctionne.** Le workflow est un artefact relu dans la description, et les deux côtés l'imposent. Les deux répliques
changent d'état sur le même pack, sans message de synchronisation. Un minuteur coûte un champ par instance (deux avec `[Idle]`) et aucun
objet minuteur. Une modification du déroulement est une modification du protocole, et le rapport d'impact `.cs~` nomme exactement les
hôtes que la modification affecte.

**Limites.**

- Les minuteurs comptent en secondes. Le côté qui ne mène pas l'état détient le bail `[Idle]`, alors décidez quel côté mène.
- Les acteurs d'une même connexion sont indépendants. Pour une règle comme « uniquement après l'authentification », créez une chaîne
  dans l'acteur de la connexion elle-même. Vous pouvez aussi écrire votre règle dans le point d'injection `Check limit`.
- Une couche protocolaire complète une chaîne de sécurité matérielle certifiée, mais elle ne la remplace pas.

→ MANUAL : [États](MANUAL.fr-FR.md#states-the-phases-of-a-conversation) ·
[Le côté qui mène un état](MANUAL.fr-FR.md#the-side-that-leads-a-state) ·
[Ce que le générateur produit pour les acteurs et les états](MANUAL.fr-FR.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline et Idle](MANUAL.fr-FR.md#per-instance-timers-deadline-and-idle) ·
[Ouvrir une instance et sa limite](MANUAL.fr-FR.md#opening-an-actor-instance-and-its-limit) ·
[Votre code vit dans l'acteur](MANUAL.fr-FR.md#your-code-lives-in-the-actor) ·
[Une vraie machine à états](MANUAL.fr-FR.md#a-real-state-machine-adhocs-communication-connection)

</details>

<a id="r15-ingest-straight-into-your-own-data-structures"></a>
### R15. Ingérer directement dans vos propres structures de données

*Cas d'usage : moteurs de stockage, magasins de métriques et courtiers avec leurs propres lignes, colonnes et journaux · bancs de test
qui remplissent des tampons circulaires · passerelles avec peu de RAM qui transfèrent des clips de caméra et des vidages après plantage
pour des centaines de connexions.*

**Problème.** La couche réseau analyse chaque message pour en faire un objet, puis votre code copie l'objet dans les structures qu'il
utilise réellement. Par conséquent, chaque message est copié deux fois, et vous devez maintenir deux modèles identiques. Les grosses
charges utiles sont construites entières en mémoire, et un petit boîtier n'a pas assez de RAM.

**Fait à la main.**

- des classes de messages et des mappeurs,
- des méthodes de découpage en fragments (« partie 17 sur 312 »),
- une « taille maximale de message » que vous ajustez pour chaque déploiement.

**AdHoc.** Marquez l'hôte comme abstrait : placez `-` après son marqueur de langage (`--` supprime aussi les méthodes d'égalité et de
hachage). Ensuite, chaque pack devient une interface sur vos propres objets :

```csharp
/// <see cref='InJAVA'/>--                       // abstrait : votre code détient les données
struct Engine : Host { }

class Block
{
    ulong                        sequence;
    [D(4096)] short[]            samples;        // exactement 4096 échantillons : aucune longueur sur le fil
    [D(64), MinMax(0, 7)] byte[] channel_state;  // 8 valeurs : 3 bits par élément, compactés en bits
}

class Capture                                    // ouvert : la longueur est inconnue au début
{
    ulong                    sequence;
    [S(500_000_000)] Stream  raw;                // plafonné des deux côtés
}
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![Deux rangées. En haut, en grisé : l'approche à éviter. Un tampon de socket passe par un analyseur et devient un objet message sur le tas (copie 1). Ensuite, il passe par un mappeur et va dans vos structures (copie 2). À côté de ce chemin se trouve une barre de mémoire de la taille du message entier. En dessous : un hôte abstrait. Un Block traverse un tampon de réception de 1 KB. Un remplissage contient la séquence et la fenêtre 1 des échantillons, et un remplissage suivant en pointillés apporte la fenêtre 2. L'analyseur généré appelle vos setters, donc les données vont directement dans votre tampon circulaire et dans vos colonnes. Un objet Block généré barré montre que cet objet n'est jamais créé. À droite : Capture.raw, un Stream, représenté comme des fragments avec un préfixe de longueur, qui se terminent par une longueur nulle. Il s'écoule dans votre puits de fichier. Sa longueur est inconnue au début, et les deux côtés vérifient son plafond de taille. Bande du bas : chaque connexion a un tampon d'envoi de 1 KB, un tampon de réception de 1 KB et un petit état d'analyseur, pour des packs de toute taille. Un puits plein arrête les lectures du socket. Par conséquent, les données non lues attendent dans le réseau. 64 états de 3 bits occupent 24 octets, pas 64.](docs/img/readme-ingest-direct.fr-FR.svg)


**À l'exécution.**

- **Champ par champ dans vos objets.** L'analyseur appelle vos setters pendant qu'il décode le tampon de réception, et le sérialiseur
  appelle vos getters pendant qu'il remplit le tampon d'envoi. Il n'y a ni objet généré ni copie. Le `_Allocator` généré a une fabrique
  pour chaque pack reçu. Cette fabrique sélectionne votre objet.
- **Les tableaux arrivent sous forme de fenêtres** du tampon de réception. Les éléments d'un octet arrivent comme le tampon lui-même,
  `samples` en éléments entiers, et les états de 3 bits en groupes entiers de huit. Votre code copie chaque fenêtre directement dans
  votre tampon circulaire, votre colonne ou votre fichier.
- **Les données de longueur indéterminée sont un Stream.** `Capture.raw` commence avant que sa longueur soit connue. La bibliothèque d'exécution lit
  votre source dans la partie libre du tampon d'envoi et écrit les données qui arrivent dans votre puits.
- **La mémoire, c'est deux tampons par connexion** et un petit état d'analyseur, pour des packs de toute taille. Le tampon par défaut
  en C# fait 1024 octets, et 1-8 KB est courant. Un puits plein arrête les lectures du socket : les données non lues attendent dans
  le réseau, pas en mémoire.

**Pourquoi cela fonctionne.** Vous avez un seul modèle, et rien n'est converti deux fois. Le même pack peut être abstrait sur le moteur
et concret sur un nouveau client, avec les mêmes octets sur le fil. Pour dimensionner la mémoire, vous calculez « connexions × deux
tampons ». Aucun tampon n'a la taille du plus gros message, et vous n'écrivez aucun code de découpage en fragments. Un pack dans un
fichier ou dans une colonne de base de données a aussi les mêmes octets que sur le fil.

**Limites.** Les gestionnaires et les sources de flux s'exécutent sur les boucles de la connexion, donc une source doit répondre
rapidement à `Read`. Déplacez le travail lourd vers un autre thread. Affectez la fabrique de chaque pack reçu abstrait avant l'arrivée
du premier pack de ce type, car la fabrique par défaut lève une exception.

→ MANUAL : [Abstrait : votre code détient les données](MANUAL.fr-FR.md#abstract---your-code-holds-the-data) ·
[Choisir + ou -](MANUAL.fr-FR.md#choosing--or---generated-objects-or-your-own-structures) ·
[Un tampon par sens](MANUAL.fr-FR.md#the-runtime-model-one-buffer-per-direction) ·
[Mémoire sur le chemin de sérialisation](MANUAL.fr-FR.md#memory-on-the-serialization-path) ·
[Tableaux](MANUAL.fr-FR.md#arrays-constant-fixed-and-dynamic-length) ·
[Sources, puits et fin d'un flux](MANUAL.fr-FR.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[Le plafond de taille d'un conduit](MANUAL.fr-FR.md#the-size-cap-of-a-conduit---sn)

</details>

<a id="r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port"></a>
### R16. Un protocole de cluster interne et un maillage de serveurs sur le même port

*Cas d'usage : courtiers qui répliquent vers des courtiers · nœuds de cluster qui échangent des messages de gossip · serveurs de chat
et de jeu qui utilisent plusieurs nœuds.*

**Problème.** Les nœuds d'un même programme doivent communiquer entre eux. Le protocole entre pairs est écrit deux fois, pour le nœud
qui appelle et pour le nœud qui accepte, et il s'exécute sur un deuxième port. Les deux extrémités d'un même socket ouvrent des
conversations, et les ID de ces conversations entrent en collision.

**Fait à la main.**

- des rôles artificiels « primaire/réplique »,
- un deuxième écouteur avec sa propre règle de pare-feu et son propre certificat.

**AdHoc.** Connectez deux hôtes d'un même type, et placez les clients et les pairs derrière un seul port :

```csharp
/// <see cref='InJAVA'/>
struct Node : Host
{
    public class Append { long offset; [D(+4096)] string record; }
    public class Ack    { long offset; }
}

[ReceiveTimeout(30)]                                       // un pair disparu est détecté en 30 s ; une liaison inactive reste en vie
interface InterNode : Connects<Node, Node>                // deux processus Node différents, pas un nœud avec lui-même
{
    [l____________<Node.Append>]                           // le nœud qui a appelé réplique
    [____________r<Node.Ack>]                              // le nœud qui a accepté accuse réception
    struct Replicating { }
}

interface ClientNode : Connects<Client, Node> { /* le protocole client */ }
interface NodePort   : Multiplex<(ClientNode, InterNode)> { }   // octet de Client -> ClientNode, octet de Node -> InterNode
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![Trois processus A, B et C en triangle. Chaque processus est le même module généré de l'hôte Node. Des sockets InterNode relient chaque paire de processus. Sur chaque socket, l'extrémité appelante porte la marque L, a appelé, et l'extrémité qui accepte porte la marque R, a accepté. A a appelé B, et C a appelé A et B. Par conséquent, A est Left sur un socket et Right sur un autre. Sur le socket A-B, Append va de A vers B, et Ack revient. L'espace des ID des instances d'acteurs est divisé en une moitié pour A et une moitié pour B. Cela se produit une seule fois, quand le socket se connecte, et n'ajoute rien à chaque pack. Du côté extérieur de A, son port unique, NodePort, lit le premier octet. Un Client TypeScript arrive avec l'octet de Client et va vers ClientNode. Un autre Node arrive avec l'octet de Node et va vers InterNode. Sur C, un RoomEvent venant d'un client est distribué en éventail au groupe de salon local de C. Votre code le transfère par InterNode à A et à B, qui ont leurs propres groupes de salon.](docs/img/readme-cluster-mesh.fr-FR.svg)


**À l'exécution.**

- **Un seul module pour les deux extrémités.** Le générateur génère le code d'un seul hôte, et ce code envoie et reçoit tous les packs
  d'`InterNode`. Le nœud qui a appelé est le côté gauche, et le nœud qui a accepté est le côté droit. Par conséquent, les états, les
  rôles RPC et les sens des en-têtes gardent leur signification.
- **Aucune collision d'ID.** Les conversations que les deux extrémités d'un même socket ouvrent n'entrent jamais en collision, et cela
  n'ajoute rien à chaque pack.
- **Un seul port.** Un socket sur le port commence par un octet, le mux id de l'hôte appelant. L'octet de `Client` sélectionne
  `ClientNode`, et l'octet de `Node` sélectionne `InterNode`. Vous payez cela une fois par socket, jamais pour chaque pack.
- **Vivacité et travail en parallèle.** La liaison n'a besoin d'aucune pulsation de votre code : sur une liaison inactive, le `Pulse_`
  généré garantit que le pair reçoit encore quelque chose. Par conséquent, le `[ReceiveTimeout]` de la connexion n'expire que lorsque le
  pair a disparu. Un acteur en essaim (`MaxActiveInstances => N`) transporte jusqu'à N transferts en même temps sur chaque liaison avec
  un pair, chacun avec son propre `[Deadline]`.

**Pourquoi cela fonctionne.** Vous écrivez le protocole entre pairs une seule fois, et le générateur le génère une seule fois. Les rôles
viennent du côté qui a appelé. Les clients et les pairs partagent un seul écouteur et un seul certificat, et chacun a sa propre
connexion typée. Un nœud de chat distribue en éventail un événement de salon à ses membres locaux
([R18](#r18-chat-and-collaboration-rooms-presence-turn-taking)), puis transfère l'événement aux autres nœuds par `InterNode`.

**Limites.** Ne créez pas un deuxième type d'hôte qui agit seulement comme appelant : deux modules générés pour un même programme
utilisent les mêmes noms de classes. Les groupes sont dans un seul processus, donc votre code doit transférer entre les nœuds. Si les
nœuds ne peuvent se joindre que par un relais, utilisez une connexion virtuelle de la même forme : `VirtuallyConnects<Node, Node, Relay>`.

→ MANUAL : [Connecter deux hôtes d'un même type](MANUAL.fr-FR.md#connecting-two-hosts-of-one-type) ·
[Le premier octet d'un socket multiplexé](MANUAL.fr-FR.md#the-first-byte-of-a-multiplexed-socket) ·
[Délais d'expiration de la connexion](MANUAL.fr-FR.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[Modes de concurrence](MANUAL.fr-FR.md#concurrency-modes) · [Acteurs groupés](MANUAL.fr-FR.md#actors-of-many-connections-grouped)

</details>

<a id="r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing"></a>
### R17. Un niveau intermédiaire routé par métadonnées et aveugle à la charge utile : audit et traçage

*Cas d'usage : pistes d'audit et magasins de preuves · traçage · routage et archivage pour chaque locataire · tout niveau qui classe un
message selon ses métadonnées et doit le conserver exactement tel qu'il a été envoyé.*

**Problème.** Chaque message doit aller dans le journal d'audit avec son ID de trace et son locataire. Le service d'audit analyse chaque
message pour trouver le locataire et le sérialise de nouveau pour le stockage. Par conséquent, les octets stockés ne sont pas les mêmes
que les octets envoyés.

**Fait à la main.**

- une enveloppe texte que l'auditeur analyse pour chaque message,
- un contexte de trace copié dans chaque type de message,
- un auditeur que vous reconstruisez après chaque modification de schéma.

**AdHoc.** Trois fonctionnalités travaillent ensemble :

- un en-tête de pack pour les métadonnées,
- un trim qui permet à l'auditeur de garder la charge utile sous forme d'octets bruts,
- un `DateTimeDef` compact.

Chaque partie est un procédé du MANUAL, et cette recette les réunit.

```csharp
class Seconds50Years : DateTimeDef                         // toute seconde de 2000-2050 sur 4 octets
{
    public DateTime min       => new(2000, 1, 1);
    public DateTime max       => new(2050, 1, 1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
interface FromService : IfSendingFrom<Service, ServiceToAuditor> { }
interface FromAuditor : IfSendingFrom<Auditor, AuditorToInvestigator> { }

public class AuditRecord { Seconds50Years at; [ToStream<FromService>]   public Payment payment; }   // l'auditeur garde les octets
public class Evidence    {                    [FromStream<FromAuditor>] public Payment payment; }   // rejoué, de nouveau typé

interface ServiceToAuditor : Connects<Service, Auditor>
{
    class AuditMeta : HeaderFor<AuditRecord>                // métadonnées, lues avant la charge utile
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
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![Un AuditRecord sur le fil, représenté comme une bande. D'abord vient l'ID du pack. Ensuite vient l'en-tête AuditMeta, compacté en bits : trace_id 64 bits, tenant 32 bits et severity 3 bits, soit 99 bits sur 13 octets. Ensuite viennent l'horodatage de 4 octets et un octet de bits de nullité. Enfin vient le paiement, sous forme d'octets opaques hachurés en fragments avec un préfixe de longueur, qui se terminent par une longueur nulle. Une ligne en pointillés après l'en-tête montre où OnReceiving s'exécute, avant l'analyse de la charge utile. En dessous se trouvent trois hôtes. Le Service détient une carte Payment typée et envoie AuditRecord. L'Auditor n'a ni type Payment ni analyseur. Il laisse votre code sélectionner une étagère selon le locataire et y pose les octets hachurés sans modification. Les mêmes octets partent comme Evidence, FromStream, vers l'Investigator. Son analyseur généré les retransforme en une carte Payment typée. Une accolade relie les deux cartes : les mêmes octets, le même Payment, une preuve identique octet par octet.](docs/img/readme-audit-headers.fr-FR.svg)


**À l'exécution.**

- **Des métadonnées hors du pack.** Les champs d'en-tête sont sur la connexion, et `send` prend leurs valeurs avant l'argument de
  connexion. Par conséquent, les packs ne transportent aucun champ de trace, et un même objet pack peut partir avec des métadonnées
  différentes.
- **Lu en premier.** Le fil transporte l'ID du pack, puis les bits de l'en-tête (64 + 32 + 3 = 99 bits, arrondis à 13 octets), puis
  la charge utile. Le hook `OnReceiving` de l'auditeur s'exécute avant l'analyse de la charge utile, et votre code y lit le locataire et
  l'ID de trace.
- **Gardé en octets.** Quand le paiement est le suivant sur le fil, votre code renvoie un puits : le fichier ou la ligne de ce
  locataire. La bibliothèque d'exécution écrit les octets dans le puits pendant qu'ils arrivent, et le tramage en fragments marque la
  fin sans aucune analyse.
- **Rejoué en octets.** Pour `Evidence`, l'auditeur fournit les octets stockés, et l'enquêteur en fait un `Payment` typé. Ce `Payment`
  est exactement ce que le service a envoyé.

**Pourquoi cela fonctionne.** Chaque pack audité transporte la trace et le locataire, et les types de packs ne changent pas. Les bits
d'en-tête coûtent exactement leur largeur. Le niveau d'audit ne connaît pas le schéma et garde les octets tels quels : aucun nouvel
encodage ne peut modifier la preuve. Le code généré de l'auditeur ne contient aucun type `Payment`. Quand `Payment` reçoit de nouveaux
champs, vous ne modifiez pas l'auditeur et vous ne le reconstruisez pas. Les octets déjà stockés gardent leur ancienne disposition.

**Limites.**

- Un champ d'en-tête est une seule valeur primitive de taille fixe. Il ne peut pas être nullable, mais il peut avoir `[MinMax]`. Le nom
  d'un champ d'en-tête doit être unique parmi tous les en-têtes.
- Les objets d'en-tête reçus sont des vues sur le tampon de réception. Copiez les valeurs dont vous avez besoin.
- L'auditeur doit recevoir `AuditRecord.payment` brut sur chaque tronçon qui l'apporte (une seule forme sur le fil par hôte et par sens).
- Les octets stockés ne se décodent qu'avec la disposition utilisée pour les écrire. Ne modifiez pas `Payment` tant que son archive doit
  rester lisible.

→ MANUAL : [En-têtes de pack](MANUAL.fr-FR.md#pack-headers-headerfor) ·
[Ce que produit le générateur pour les en-têtes](MANUAL.fr-FR.md#what-the-generator-produces-for-headers) ·
[Les en-têtes sur le fil](MANUAL.fr-FR.md#headers-on-the-wire) · [Règles des champs d'en-tête](MANUAL.fr-FR.md#rules-for-header-fields-and-names) ·
[Les trois trims](MANUAL.fr-FR.md#the-three-trims-and-who-holds-what) · [Stockage et rejeu](MANUAL.fr-FR.md#store-and-replay-with-trims) ·
[Une forme sur le fil par hôte et par sens](MANUAL.fr-FR.md#one-wire-form-per-host-and-direction) ·
[DateTimeDef](MANUAL.fr-FR.md#datetimedef-a-moment-within-a-declared-range) · [Pièges des trims](MANUAL.fr-FR.md#trim-pitfalls)

</details>

<a id="r18-chat-and-collaboration-rooms-presence-turn-taking"></a>
### R18. Chat et collaboration : salons, présence, tour de rôle

*Cas d'usage : salons de chat et services d'assistance · éditeurs collaboratifs avec une étape de relecture · lobbies multijoueurs ·
toute application où des personnes rejoignent des espaces partagés et agissent à tour de rôle.*

**Problème.** L'application a besoin de salons, de présence, d'indicateurs de saisie et de modifications venant des deux côtés. Elle a
aussi besoin d'une étape de relecture pendant laquelle personne ne peut modifier. Après une déconnexion, les utilisateurs restent en
ligne comme des fantômes, et à une reconnexion, des messages sont perdus ou dupliqués.

**Fait à la main.**

- des ensembles d'appartenance avec un nettoyage à la déconnexion,
- des balayeurs de présence,
- des accusés de réception et une déduplication,
- des vérifications « est-ce en relecture ? » dans chaque gestionnaire.

**AdHoc.** Les salons sont un acteur groupé avec un bail, le tour de rôle est une machine à états, et les messages passent sur un
tronçon garanti :

```csharp
[Resumable(10 * 60)]                                       // un membre déconnecté est suspendu pendant 10 minutes, pas supprimé
interface Talk : Connects<Member, Hub>
{
    // l'authentification (états de la connexion elle-même, dont le gestionnaire appelle identify ou reclaim) est omise
    [Idle(60)]                                             // présence : un membre silencieux pendant 60 s est libéré
    [Grouped]                                              // le hub réunit les membres de toutes les connexions dans des salons
    interface Room : Actor
    {
        int Actor.MaxActiveInstances => 8;                 // jusqu'à 8 salons ouverts par membre

        [L____________<Inside, Member.Join>]
        struct Start { }

        [l____________<(Member.Say, Member.Typing, Member.Here)>]   // les packs du membre renouvellent le bail
        [____________r<(Hub.Said, Hub.Presence)>]                   // les envois du hub ne le renouvellent pas
        [L____________<End, Member.Leave>]
        struct Inside { }
    }

    interface Edit : Actor                                 // tour de rôle
    {
        int Actor.MaxActiveInstances => 5;

        [_____lr_____<(TextInsert, TextDelete, CursorMove)>]   // les deux côtés modifient
        [L____________<Reviewing, Member.FinalizeDoc>]         // seul le membre finalise
        struct Editing { }

        [____________R<Editing, (Hub.Approved, Hub.NeedsChanges)>]   // seul le hub décide
        struct Reviewing { }
    }

    interface FromMember : Resumable<Member, Member.Say> { }       // les messages arrivent une fois, dans l'ordre ; Typing n'est pas journalisé
}
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![À gauche, le Hub. Connection.Groups liste les salons #general et #design. Chaque salon est une chaîne d'instances de membres, reliées par prev et next, avec le verrou propre du groupe en tête. Un Said en tête de #general est distribué en éventail en une copie en file pour chaque membre. Un envoi place seulement le pack dans une file, donc un membre lent n'impose pas sa vitesse aux autres. Les instances du membre M3 quittent les deux salons et vont vers une note. La note dit qu'une instance quitte son salon d'elle-même quand elle se termine. Elle se termine par Leave dans sa machine à états, ou par Idle(60) après 60 s sans Say, Typing ni Here. Elle se termine aussi quand sa session se termine, après l'attente en suspension qui suit un socket perdu. La note dit aussi : Release, aucun fantôme, aucun balayeur. À droite : la machine à états Edit. Le membre mène Editing. Editing reste sur TextInsert, TextDelete et CursorMove venant des deux côtés et passe à Reviewing sur FinalizeDoc. Le hub mène Reviewing, qui revient en arrière sur Approved ou NeedsChanges. Un TextInsert barré dans Reviewing est refusé avant de partir, avec DISCARDED_BYSTATE. Bande du bas : Say est un tronçon garanti, remis une seule fois et dans l'ordre malgré un socket perdu. Typing ne va pas dans le journal. Avec Resumable(10 * 60), si le socket d'un membre identifié tombe, le membre est suspendu et garde ses salons.](docs/img/readme-chat-rooms.fr-FR.svg)


**À l'exécution.**

- **Des salons à travers les connexions.** Le gestionnaire de `Join` place l'instance dans le groupe de son salon (O(1), sans
  allocation). `Connection.Groups` liste les salons. Un parcours d'un salon place un `Said` dans la file de chaque membre. Un envoi
  place seulement le pack dans une file, donc un membre lent n'impose pas sa vitesse aux autres.
- **La présence est un bail.** Le hub détient le bail `[Idle(60)]`, car le membre mène `Inside`. Seuls les packs du membre renouvellent
  le bail, donc les envois du hub ne maintiennent jamais en vie un membre qui a disparu.
- **Aucun fantôme.** Une instance quitte son groupe d'elle-même quand elle se termine : après `Leave`, après `[Idle]`, ou quand sa
  connexion se ferme. Si le socket d'un membre identifié tombe, le membre est suspendu et garde ses salons. Si le membre ne revient pas
  dans les 10 minutes, sa session se termine, et ses instances quittent tous les salons.
- **Les tours sont imposés.** Dans `Reviewing`, le code généré refuse un `TextInsert` avant qu'il parte (`DISCARDED_BYSTATE`). Une fois
  que l'authentification a identifié le membre, chaque `Say` arrive une seule fois et dans l'ordre, même malgré des sockets perdus. Les
  indicateurs de saisie ne vont pas dans le journal.

**Pourquoi cela fonctionne.** L'appartenance et la présence sont des faits du cycle de vie que la bibliothèque d'exécution connaît déjà.
Par conséquent, vous n'avez besoin d'aucune table d'appartenance à côté des acteurs, d'aucun balayeur et d'aucun nettoyage à la
déconnexion. Les règles de relecture sont dans la description, et les deux côtés les imposent. Vous choisissez la fiabilité pour chaque
pack.

**Limites.** Les groupes sont dans un seul processus, donc un chat qui utilise plusieurs nœuds doit transférer entre eux
([R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port)). Une transition appartient toujours à un seul côté :
`_____lr_____` donne aux deux côtés uniquement des packs de maintien. `SwapHosts` copie uniquement les états propres d'une connexion,
pas ses acteurs nommés. Si un bot joue le rôle du membre, le bot déclare `Room` et `Edit` dans sa propre connexion.

→ MANUAL : [Exemples détaillés de machines à états](MANUAL.fr-FR.md#worked-state-machine-examples) ·
[Acteurs groupés](MANUAL.fr-FR.md#actors-of-many-connections-grouped) ·
[Deadline et Idle](MANUAL.fr-FR.md#per-instance-timers-deadline-and-idle) ·
[Comment se termine une instance d'acteur](MANUAL.fr-FR.md#how-an-actor-instance-ends) ·
[Conserver une session malgré une connexion perdue](MANUAL.fr-FR.md#keeping-a-session-across-a-lost-connection) ·
[Déclarer un tronçon garanti](MANUAL.fr-FR.md#declaring-a-guaranteed-leg) ·
[Composer des connexions et SwapHosts](MANUAL.fr-FR.md#composing-connections-and-swaphosts)

</details>

<a id="r19-live-video-and-audio-that-stop-for-an-urgent-command"></a>
### R19. Vidéo et audio en direct qui s'interrompent pour une commande urgente

*Cas d'usage : drones et robots qui transmettent de la vidéo en continu à un opérateur · interphones et caméras de terrain · toute
alimentation multimédia sans fin qui partage une seule liaison avec des commandes et des alertes.*

**Problème.** Un drone transmet de la vidéo en continu à son opérateur par une seule liaison. La même liaison doit transporter les
alertes du drone (batterie faible, un obstacle) au moment où elles se produisent et les commandes de l'opérateur (atterrir, revenir au
point de départ) immédiatement. Mais un flux sans fin bloque toutes les données derrière lui, donc les équipes ouvrent un deuxième canal
pour le contrôle et maintiennent les deux canaux synchronisés.

**Fait à la main.**

- une couche de tramage qui découpe la vidéo en fragments,
- un système de priorités qui place les messages de contrôle entre les fragments,
- un réassemblage de l'autre côté,
- ou un socket de contrôle séparé avec sa propre logique de reconnexion.

**AdHoc.** L'alimentation est une suite de segments `Stream`. Un segment se termine quand votre source lui dit de se terminer :

```csharp
/// <see cref="InCS"/>
struct Drone : Host
{
    [S(64_000_000)] public class VideoSegment : Stream { }  // un segment de l'alimentation sans fin, 64 MB au plus

    public class Alert                                       // urgent : part entre deux segments
    {
        byte code;
        [MinMax(0, 100)] byte battery;
    }
}

/// <see cref="InTS"/>
struct Operator : Host
{
    public class Command { [MinMax(-100, 100)] sbyte pitch; [MinMax(-100, 100)] sbyte roll; }
    public class Land { }                                    // commande urgente
}

interface Link : Connects<Operator, Drone>
{
    [l____________<(Operator.Command, Operator.Land)>]
    [____________r<(Drone.VideoSegment, Drone.Alert)>]
    struct Flying { }
}
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![La chronologie d'une connexion, avec le temps de gauche à droite, entre un Drone (C#) à gauche et un Operator (TypeScript) à droite. Couloir du haut, du Drone vers l'Operator, un pack à la fois : des packs VideoSegment, représentés comme des suites de cellules de fragments. Un terminateur nul ferme chaque suite. Pendant le deuxième segment, send(Alert) place l'Alert dans la file. Le Read suivant renvoie 0, donc le segment se termine plus tôt avec un terminateur orange. Environ un tampon de socket plus tard, l'Alert orange part. Ensuite, un nouveau VideoSegment poursuit l'alimentation. Couloir du bas, de l'Operator vers le Drone, sur sa propre boucle : des packs Command et un Land urgent orange passent pendant qu'un segment circule encore dans l'autre sens. Notes : un segment est un pack Stream nommé avec [S(64_000_000)]. Il est découpé en fragments, sa longueur est inconnue au début, et il peut se terminer à n'importe quel octet. L'alimentation n'a pas de fin : les segments se suivent. Les coupures sont aux endroits où le décodeur peut continuer (une image ou un groupe d'images). La mémoire reste à deux tampons de socket par connexion, pour un vol de toute durée.](docs/img/readme-media-pause.fr-FR.svg)


**À l'exécution.**

- **Une alimentation sans fin en segments de taille limitée.** `VideoSegment` est un pack `Stream` nommé. Il est découpé en fragments,
  sa longueur est inconnue au début, et un segment fait au plus 64 MB. Les segments se suivent pendant tout le vol. Chaque segment
  traverse le même tampon de socket, et aucun segment n'est jamais conservé entier en mémoire.
- **Arrêt à n'importe quel octet.** Un `Stream` se termine quand sa source lui dit de se terminer. Le `Read` suivant renvoie 0, la
  bibliothèque d'exécution écrit le terminateur de deux octets, et le récepteur garde tous les octets du segment. L'émetteur écrit un
  pack à la fois, donc le pack en file derrière le segment (l'`Alert`) part ensuite. Il part après au plus environ un tampon de socket
  d'octets, puis le `VideoSegment` suivant poursuit l'alimentation.
- **Les commandes n'attendent jamais la vidéo.** Le sens de réception et le sens d'émission s'exécutent sur des boucles séparées.
  `Land` va de l'opérateur vers le drone, dans l'autre sens, donc il n'attend jamais dans une file derrière un segment.
- **Le récepteur obtient des éléments complets.** Chaque segment s'écoule dans votre propre puits (un décodeur, un enregistreur) et se
  ferme par une fin de flux normale. Chaque `Alert` arrive comme un pack typé entre deux segments, dans l'ordre dans lequel le drone
  l'a envoyé.

**Pourquoi cela fonctionne.** La vidéo, les alertes et les commandes partagent une seule connexion, une seule session et une seule
machine à états. Vous n'avez besoin d'aucun deuxième socket, d'aucune couche de priorités et d'aucun code de réassemblage. Pour un vol
de toute durée, la connexion occupe deux tampons de socket.

**Limites.**

- Un segment ne fait pas de pause pour continuer ensuite comme le même pack : il se termine, et l'alimentation continue dans le segment
  suivant. Pour cette raison, coupez les segments là où votre décodeur peut redémarrer : à une image ou à un groupe d'images.
- Une source ne doit pas attendre l'encodeur, car un `Read` qui attend arrête tout le sens d'envoi. Quand aucune donnée n'est prête,
  terminez le segment.
- Garantissez les alertes et les commandes, pas la vidéo. L'expéditeur copie chaque pack garanti dans son journal.

→ MANUAL : [Mettre en pause un flux sans fin pour des packs urgents](MANUAL.fr-FR.md#pausing-an-endless-stream-for-urgent-packs) ·
[Tramage des flux](MANUAL.fr-FR.md#stream-framing---chunked-and-interruptible) ·
[Un conduit à l'exécution](MANUAL.fr-FR.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[Packs conduits nommés](MANUAL.fr-FR.md#named-conduit-packs) ·
[Threads : la boucle de réception et la boucle d'émission](MANUAL.fr-FR.md#threads-the-receive-loop-and-the-transmit-loop)

</details>

<a id="r20-one-pack-many-recipients-no-copies"></a>
### R20. Un pack, de nombreux destinataires, aucune copie

*Cas d'usage : un événement pour chaque abonné · un paramètre pour chaque appareil d'un modèle · une itération de jeu pour chaque
joueur · tout message que votre hôte crée une seule fois et envoie à de nombreux pairs.*

**Problème.** Le même message va à des centaines de pairs. Vous pouvez le sérialiser une seule fois dans un tableau d'octets et copier
ce tableau dans chaque socket, mais cela coûte de la mémoire pour chaque destinataire. Vous pouvez le sérialiser à la main pour chaque
destinataire, mais cela duplique le travail et le code.

**Fait à la main.**

- un tampon encodé à l'avance et doté d'un compteur de références,
- ou une copie pour chaque pair.

**AdHoc.** Créez un seul objet pack et envoyez-le sur chaque connexion :

```java
Tick tick = new Tick();                                    // un seul objet, rempli une fois
for( Watch w = WATCHERS.head; w != null; w = w.next )      // un acteur [Grouped] réunit les abonnés de toutes les connexions
    Watch.State.Live.ONE.transmitter.send( tick, w.connection, w );
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![Votre code remplit un seul objet Tick une seule fois et l'envoie sur chaque connexion d'abonné. Chacune des quatre connexions détient seulement une référence à cet objet unique, dans un emplacement de sa file d'envoi. Des lignes jaunes en pointillés remontent vers l'objet. L'émetteur de chaque connexion écrit l'objet dans son propre tampon d'envoi avec son propre curseur. Chaque curseur est à un point différent. Les octets continuent vers Viewer 1 à Viewer 4. L'objet n'est jamais copié. Notes : send place une référence dans une file et ne sérialise encore rien. Ne modifiez pas l'objet tant que chaque connexion n'a pas atteint OnSerialized. Un Value Pack est un nombre, donc chaque emplacement de file reçoit sa propre copie.](docs/img/readme-fanout-one-object.fr-FR.svg)


**À l'exécution.**

- **Mis en file par référence.** `send` place une référence au pack dans la file de chaque connexion et retourne. À ce moment, rien
  n'est sérialisé ni copié.
- **Lu N fois, jamais copié.** Quand un socket a de la place, son émetteur écrit le pack directement depuis l'objet dans son propre
  tampon d'envoi, avec son propre curseur. Un seul objet sert un nombre quelconque de connexions.
- **Les pairs lents ne ralentissent pas les autres.** Chaque connexion vide sa propre file à sa propre vitesse. Un parcours des abonnés
  place seulement des packs dans des files.

**Pourquoi cela fonctionne.** La mémoire pour chaque destinataire est un emplacement de file, pas une copie du message. Le code est une
boucle de `send`.

**Limites.**

- L'objet est partagé jusqu'à ce que la dernière connexion l'écrive. Ne modifiez pas et ne réutilisez pas l'objet avant que chaque
  connexion atteigne l'événement `OnSerialized` du pack. Créez un nouvel objet pour chaque événement.
- Un pack dont les getters lisent un curseur de base de données ne peut être lu qu'une seule fois et ne peut pas être partagé. Il en va
  de même pour un pack avec un champ `Stream`.
- Un Value Pack est un nombre : chaque file en reçoit sa propre copie, et cela ne coûte rien.

→ MANUAL : [Distribution en éventail d'un pack typé](MANUAL.fr-FR.md#fan-out-of-a-typed-pack-one-object-many-queues) ·
[Envoi : le transport tire les octets](MANUAL.fr-FR.md#sending-the-transport-pulls-the-bytes) ·
[Acteurs de nombreuses connexions : Grouped](MANUAL.fr-FR.md#actors-of-many-connections-grouped)

</details>

<a id="r21-receive-store-and-broadcast-in-one-pass"></a>
### R21. Recevoir, stocker et diffuser en une seule passe

*Cas d'usage : un backend de supervision qui enregistre les événements et les affiche en direct · un hub de données de marché · un
serveur de chat qui stocke et remet les messages · tout hôte relais qui garde ce qu'il reçoit et le réexpédie.*

**Problème.** Un hôte reçoit des événements de sources, écrit chaque événement dans sa base de données et le pousse vers des abonnés en
direct. Une implémentation simple décode l'événement en un objet et copie les valeurs dans la commande de base de données. Ensuite, elle
encode de nouveau l'objet, une fois pour chaque abonné.

**Fait à la main.**

- un décodeur,
- une couche de mappage vers la base de données,
- un encodeur,
- une file de distribution en éventail avec sa propre gestion de la mémoire.

**AdHoc.** La bibliothèque d'exécution capture les octets d'un pack entrant pendant qu'elle décode le pack, et tous les abonnés
reçoivent cette capture unique. Dans cet exemple, un hub de données de marché stocke les transactions d'une bourse et les réexpédie à
des traders (C#) :

```csharp
_Allocator.DEFAULT.new_Exchange_Trade = receiver =>
{
    Feed.ONE.PrepareBroadcastIfAnySubscriber(receiver, Trade.__id_);   // capturer seulement tant que quelqu'un est abonné
    return pool.Acquire();                                             // un pack abstrait : ses setters remplissent la commande de BD
};

// quand le pack est arrivé
try     { insert.ExecuteNonQuery(); }                     // les valeurs sont déjà dans les paramètres de la commande
catch( Exception e ) { Console.WriteLine(e.Message); }
finally { Feed.ONE.Broadcast(conn.receiver); }            // une seule capture, mise en file chez chaque abonné
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![Une Source envoie des packs sur un tronçon garanti vers l'hôte Hub. Le décodeur fait une seule passe sur le tampon de réception. Il appelle vos setters, qui placent les valeurs directement dans les paramètres de la commande de base de données. L'insertion s'exécute dans OnReceived. Le décodeur capture aussi les octets qu'il lit, une seule fois, dans un BytesCopy.InMemory issu d'un pool. Cette capture contient le corps du pack et a trois références. Après l'insertion, Broadcast(receiver) place la capture unique dans la file de chaque abonné. L'émetteur de chaque abonné la copie avec son propre curseur vers Subscriber 1, 2 et 3. La file de Subscriber 4 est pleine, donc Subscriber 4 manque cet événement mais reste abonné, et personne n'attend. S'il n'y a aucun abonné, il n'y a aucune capture. Le pack n'est jamais encodé de nouveau. Une chronologie en dessous montre les étapes : le pack arrive, décodage et capture, insertion dans OnReceived, Broadcast, chaque abonné envoie. Le dernier abonné rend la capture au pool. Stocker, puis transférer.](docs/img/readme-store-broadcast.fr-FR.svg)


**À l'exécution.**

- **Une seule passe sur les octets.** Le pack est [sans implémentation](#packs-without-implementation-straight-into-your-own-structures).
  Le décodeur appelle des setters qui écrivent directement dans les paramètres de la commande de base de données. Il copie aussi dans la
  capture chaque partie du tampon de réception qu'il lit. Il n'y a ni objet, ni couche de mappage, ni deuxième décodage.
- **Jamais encodé de nouveau.** `Broadcast` donne les octets capturés à la file de chaque abonné. Chaque émetteur les copie dans son
  propre tampon d'envoi, avec son propre curseur.
- **Rien de dépensé quand personne n'écoute.** S'il n'y a aucun abonné, la bibliothèque d'exécution ne fait aucune capture.
- **Un abonné lent manque un événement, et personne n'attend.** Une diffusion ne bloque jamais. Si la file d'un abonné est pleine,
  l'abonné ne reçoit pas cet événement, mais il reste abonné. La source et les autres abonnés continuent. Faites du tronçon *vers*
  l'hôte un tronçon garanti, afin que le magasin ne manque jamais rien.

**Pourquoi cela fonctionne.** L'hôte décode une seule fois vers le magasin et n'encode plus jamais. Le coût pour chaque abonné est une
copie d'octets dans un tampon de socket.

**Limites.**

- Les abonnés ne reçoivent un pack qu'après son arrivée complète et son stockage par l'hôte : stocker, puis transférer.
- La capture contient tout le corps du pack dans un seul tableau issu d'un pool, jusqu'à ce que l'abonné le plus lent l'envoie.
- La connexion des abonnés doit transporter le même pack (ses propres en-têtes sont autorisés).
- Appelez `Broadcast` dans `finally` : il vide aussi l'emplacement de capture.
- Les packs avec des champs `Stream` ou des chaînes de transformation ne sont pas capturés. Pour distribuer en éventail un Value Pack,
  utilisez une boucle d'envois.

→ MANUAL : [Diffusion d'un pack reçu](MANUAL.fr-FR.md#broadcast-of-a-received-pack-the-bytes-captured-once) ·
[Un pack vers de nombreuses connexions](MANUAL.fr-FR.md#one-pack-to-many-connections) ·
[Modificateurs d'implémentation](MANUAL.fr-FR.md#implementation-modifiers-who-holds-the-data) ·
[Déclarer un tronçon garanti](MANUAL.fr-FR.md#declaring-a-guaranteed-leg)

</details>

<a id="r22-serial-links-that-recover-after-a-damaged-byte"></a>
### R22. Liaisons série qui se rétablissent après un octet endommagé

*Cas d'usage : liaisons UART et RS-485 vers des contrôleurs et des capteurs · modems radio · tout flux d'octets sans tramage propre.*

**Problème.** Une ligne série fournit des octets, pas des messages. Une interférence sur la ligne modifie un octet, ou un dépassement
de tampon en fait perdre un. Alors un protocole sans marques perd sa position : toutes les données après le défaut sont inexploitables
jusqu'à ce que quelqu'un réinitialise la liaison.

**Fait à la main.**

- un octet de début et un bourrage d'octets,
- un CRC et une machine à états pour la resynchronisation,
- un décodeur qui ne doit pas agir sur un message avant l'arrivée de son CRC.

**AdHoc.** Deux classes d'exécution se placent entre la connexion générée et le port :

```csharp
var rx = new AdHoc.Connection.Receiver.Framing(connection.receiver);        // devant le récepteur généré
var tx = new AdHoc.Connection.Transmitter.Framing(connection.transmitter);  // derrière l'émetteur généré

int n = port.Read(inBuffer, 0, inBuffer.Length);  if (0 < n) rx.Write(inBuffer, 0, n);
int m = tx.Read(outBuffer, 0, outBuffer.Length);  if (0 < m) port.Write(outBuffer, 0, m);
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

![Une ligne série qui se rétablit après un octet endommagé. En haut : une trame pour chaque pack. Elle a la marque FF, puis des blocs COBS. Chaque bloc commence par un code c. Les blocs portent l'ID du pack, les champs comme sur toute connexion et un CRC-32C de 4 octets. Aucun octet 0xFF ne vient après la marque. Une trame est plus longue que son pack de 6 octets au plus, plus 3 octets au plus pour chaque groupe de 254 octets. Au milieu : sur la ligne se trouvent les trames Status, Command, Status et Alarm, et chacune commence par FF. Un éclair endommage un octet de Command : CRC_ERROR, abandonnée. Le récepteur passe au FF suivant, donc le Status suivant arrive intact : CRC ok, réparti. En bas : le chemin de réception passe par les octets UART, Receiver.Framing, le récepteur généré, une barrière CRC et OnReceived. L'encodage COBS est retiré sur place, et les champs sont décodés un par un pendant l'arrivée des octets. Les gestionnaires s'exécutent seulement si le CRC correspond. Le chemin d'émission passe par send(pack), l'émetteur généré, Transmitter.Framing et les octets UART. La marque de trame, les codes COBS et le CRC sont écrits sur place dans le même tampon. Toutes les bibliothèques d'exécution sauf TypeScript ont ce tramage. La description, les acteurs et les packs sont les mêmes que sur TCP.](docs/img/readme-serial-framing.fr-FR.svg)


**À l'exécution.**

- **Une trame pour chaque pack.** Une trame a la marque `0xFF`, les octets du pack et un CRC-32C de 4 octets. L'encodage COBS retire
  chaque `0xFF` des octets de la trame. Une trame est plus longue que son pack de 6 octets au plus, plus 3 octets au plus pour chaque
  groupe de 254 octets.
- **Décodé pendant l'arrivée, réparti seulement s'il est intact.** La bibliothèque d'exécution décode le pack champ par champ pendant
  que ses octets arrivent, mais ses gestionnaires `OnReceived` s'exécutent seulement une fois que le CRC correspond. Ainsi, un pack
  défectueux n'atteint jamais votre code.
- **Rétablissement à la marque suivante.** Une trame endommagée ne perd que son pack. Le récepteur abandonne la trame, passe au `0xFF`
  suivant et reçoit le pack suivant normalement. Les erreurs (`CRC_ERROR`, `BYTES_DISTORTION`) vont à un gestionnaire que vous
  pouvez remplacer.
- **Rien d'autre ne change.** La description, les acteurs, les états et les packs sont les mêmes que ceux que l'hôte utilise sur TCP.
  Seuls les octets sur la ligne sont différents. Le tramage opère sur place, dans les mêmes tampons.

**Pourquoi cela fonctionne.** Une liaison série reçoit le même protocole, le même code généré et la même machine à états qu'une
liaison TCP. Le tramage, le CRC et la resynchronisation tiennent en quelques lignes de câblage, pas en un projet.

**Limites.** Pas en TypeScript : les hôtes TypeScript s'exécutent là où TCP ou WebSocket transporte les octets. Le CRC détecte les
dommages, mais ne les répare pas. Un pack abandonné est perdu s'il n'est pas sur un tronçon garanti. Chaque pack paie pour sa trame :
une marque, quatre octets de CRC et les codes COBS.

→ MANUAL : [Liaisons série et rétablissement rapide : tramage](MANUAL.fr-FR.md#serial-links-and-fast-recovery-framing) ·
[La connexion à l'exécution](MANUAL.fr-FR.md#the-connection-at-runtime) ·
[Déclarer un tronçon garanti](MANUAL.fr-FR.md#declaring-a-guaranteed-leg)

</details>

<a id="r23-roles-and-rights-who-may-use-what-on-one-host"></a>
### R23. Rôles et droits : qui peut utiliser quoi sur un hôte

*Cas d'usage : consoles du personnel · outils d'administration · niveaux gratuit et payant d'une même application cliente · tout
endroit où les droits changent pendant que la connexion est ouverte.*

**Problème.** Un lecteur, un éditeur et un administrateur utilisent une même console. Les états d'une connexion décident *quand* un
pack peut partir, mais pas *qui* peut l'envoyer.

**Fait à la main.**

- une table d'autorisations et une recherche dans chaque gestionnaire,
- une vérification côté envoi qui cesse de correspondre à la vérification côté réception,
- une bibliothèque qui étend la vôtre et a besoin d'un rôle de plus.

**AdHoc.** Les rôles sont une énumération dans la description, et vous écrivez les droits là où se trouvent les packs. Le générateur
fait le reste :

```csharp
[Role] enum Staff
{
    [Can<@Catalog>]                 Viewer,
    [Can<(SetPrice, Catalog.Item)>] Editor  = Viewer,           // supérieur à Viewer
    [Can<Finance>]                  Auditor = Viewer - Editor,  // jamais ensemble avec Editor
                                    Admin   = Editor + Auditor,
                                    Writers = Editor | Admin,   // un ensemble nommé
}

[Role(Staff.Admin)] (L____________, Done) wipe(Wipe req);       // une méthode RPC que seul Admin peut appeler
```

```csharp
connection.roles_Staff = Desk.Staff.Editor;   // après l'authentification ; avant cela, tout ce qui relève d'une règle est refusé
```

<details>
<summary>Exécution, pourquoi cela fonctionne, limites</summary>

**À l'exécution.**

- **Des droits des deux côtés.** `[Can<…>]` sur un rôle accepte toute expression de Pack Set : un pack, une portée, un filtre
  d'étiquettes, ou `X<…>` pour retirer un droit. `[Role(…)]` se place sur un pack, un Pack Set, un acteur ou une méthode RPC. Un rôle
  a tous les droits des rôles qui lui sont inférieurs.
- **Vérifié tôt, presque sans coût.** Un pack reçu est vérifié immédiatement après la lecture de son ID, avant son analyse ou son
  allocation. Un pack à envoyer est vérifié avant d'entrer dans la file. Dans un acteur, la vérification a lieu avant que l'acteur
  ne traite quoi que ce soit. Chaque vérification est un seul AND avec une constante. Un pack qu'aucune règle ne nomme n'a aucune
  vérification.
- **Chaque refus est signalé.** Il va au gestionnaire d'échec du transport (en C, avec le pack, son ID et les rôles). Si les rôles
  n'autorisent pas un pack reçu, la connexion est réinitialisée immédiatement. Si les rôles n'autorisent pas un envoi, l'envoi n'a
  pas lieu et `send` renvoie false. Rien ne change sur le fil : les droits ne sont jamais envoyés.
- **AdHocAgent écrit la matrice pour vous.** Dans les tables de numéros, sous les packs, AdHocAgent écrit qui peut utiliser quoi :
  `●` donné, `↑` par hiérarchie, `✎` modifié par un modificateur, `A ⨯ B` jamais ensemble.
- **Des valeurs par défaut, pas des règles figées.** Chaque vérification est un bloc généré dans un point d'injection de l'hôte. Vous
  pouvez ajouter une condition ou changer la réaction, et la fusion intelligente conserve votre modification.
- **Les bibliothèques restent des bibliothèques.** Une description qui étend une autre description peut ajouter des rôles, donner et
  retirer des droits, et remplacer la règle d'un pack. Pour cela, elle utilise `[Modify<Staff>] enum` et
  `[Role(…)] class M : Modify<Pack>`. La couche la plus haute l'emporte. Si deux couches sœurs modifient le même droit, l'exécution
  s'arrête.

**Pourquoi cela fonctionne.** Vous déclarez les droits une seule fois, à côté des packs. Les deux extrémités les vérifient de la même
manière dans tous les langages, au coût d'un seul AND.

**Limites.** Une famille a au plus 64 rôles. Les rôles ne sont pas une authentification : votre authentification doit toujours
établir qui est le pair. Le code d'un pack refusé reste dans l'hôte. Si un client ne doit pas du tout avoir ce code, faites du client
un hôte différent ([R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages)). La vérification voit l'ID du pack, pas
ses champs, donc placez une règle sur le contenu dans le gestionnaire.

→ MANUAL : [Rôles et droits](MANUAL.fr-FR.md#roles-and-rights) · [Pack Sets](MANUAL.fr-FR.md#pack-sets) ·
[Points d'injection](MANUAL.fr-FR.md#injection-points) · [Réutiliser des descriptions](MANUAL.fr-FR.md#reusing-descriptions)

</details>

<a id="r24-one-server-reached-through-cloudflare-and-directly"></a>
### R24. Un seul serveur, accessible via Cloudflare et directement

**Problème.** Vous voulez que les navigateurs passent par un CDN, pour son TLS, ses adresses et sa protection. Vous voulez que vos
propres hôtes et téléphones entrent directement, car un CDN ajoute un saut et la ligne vers lui peut être mauvaise. En général, cela
demande deux ports, deux configurations et un proxy TLS en frontal.

**Fait à la main.**

- nginx, qui termine TLS pour le chemin direct, pendant que l'application derrière lui écoute sans TLS,
- un second écouteur pour les données qui viennent du CDN.

Les données sont en clair à chaque point du chemin où TLS se termine.

**AdHoc.** Un seul port sert les deux chemins. Pour chaque connexion, l'adresse d'où elle vient décide si TLS est utilisé, et Noise
s'exécute à l'intérieur sur les deux chemins :

```java
final Chain tls = new Chain( ).tlsServer( certificateChainPem, keyPem );
server.chooseChain = address -> cloudflare( address ) ? null : tls; // Cloudflare a terminé TLS lui-même ; tous les autres reçoivent le nôtre
                                                                    // le [Noise] de la connexion s'exécute à l'intérieur sur les deux chemins
```

```java
client.connect( URI.create( "wss://cf.example.com/" ), 5000, onConnected );          // via Cloudflare
client.connect( URI.create( "wss://direct.example.com:8443/" ), 5000, onConnected ); // directement
```

<details>
<summary>Exécution et limites</summary>

**À l'exécution.** Le serveur choisit la chaîne avant de lire un octet. Une connexion sans TLS ne paie rien pour TLS, et un hôte qui
n'utilise pas TLS ne charge pas la bibliothèque cryptographique. Cloudflare transporte des octets chiffrés et ne détient aucune clé.
Une session `[Resumable]` continue sur le chemin du socket suivant, via Cloudflare ou directement. C'est la même chose dans tous les
langages.

**Limites.**

- Le serveur fait le choix une seule fois, à l'ouverture de la connexion, car TLS 1.3 ne peut pas être désactivé au milieu d'une
  connexion.
- Une adresse de la liste de Cloudflare montre seulement que la connexion est passée par Cloudflare, et ces adresses servent tous les
  clients de Cloudflare. Pour cette raison, c'est Noise qui vous protège ici, pas la liste.
- Le serveur voit l'adresse de Cloudflare, pas l'adresse du visiteur.
- Vous devez tenir à jour la liste d'adresses vous-même.
- Seul WebSocket peut passer par Cloudflare.

→ MANUAL : [Par Cloudflare et en direct](MANUAL.fr-FR.md#through-cloudflare-and-directly) · [Choisir une configuration](MANUAL.fr-FR.md#choosing-a-configuration)

</details>

<a id="capabilities"></a>
## Fonctionnalités

Chaque fonctionnalité tient en quelques déclarations dans la description, ou c'est une propriété de la bibliothèque d'exécution sur
laquelle s'exécute le code généré. Chaque carte explique ce que la fonctionnalité vous apporte et renvoie à plus d'informations :

- les sections ci-dessus qui montrent la fonctionnalité,
- les [solutions prêtes à l'emploi](#ready-solutions) qui l'utilisent,
- le chapitre de [MANUAL.md](MANUAL.fr-FR.md) qui l'explique en entier.

![Où agit chaque fonctionnalité. L'image est une échelle de barreaux : pipeline, projet, hôte, connexion, acteur-état-branche, pack, champ, octets sur le fil, exécution. Des pastilles numérotées de fonctionnalités sont à côté du barreau sur lequel elles agissent. Pipeline : 1 Une description, 18 Rapport d'impact, 20 AdHocAgent, 21 Déploiement, 22 AdHoc Observer. Projet : 16 Identité, 19 Réutilisation, 5 Composition et Pack Sets. Hôte : 6 Hôtes, 17 Évolution, 15 Multiplexage. Connexion : 8 Sessions et UDP, 14 Connexions virtuelles, 12 Chaînes de transformation. Acteur-état-branche : 7 Conversations. Pack : 3 Données, 13 Trims. Champ : 4 Octets sur mesure, 11 Flux. Octets sur le fil : 10 Liaisons série (une trame et un CRC pour chaque pack, aussi au niveau de la connexion). À côté, une note dit que chaque déclaration au-dessus se termine ici : un ID de pack, puis des champs connus par leur position. Exécution, deux tampons pour chaque connexion : 2 Moteur d'exécution, 9 Distribution en éventail et diffusion (un pack, de nombreuses connexions). Les couleurs regroupent les pastilles : décrire et générer, données et octets, conversation et transfert, exécution.](docs/img/readme-capability-map.fr-FR.svg)

| # | Fonctionnalité | Ce qu'elle vous apporte |
|:--|:--|:--|
| 1 | [Une description](#one-description-the-whole-system-in-c) | tout le système en C#, et le code de chaque hôte dans chacun de ses langages |
| 2 | [Le moteur d'exécution](#the-runtime-engine-bytes-pulled-through-two-buffers) | deux tampons fixes pour chaque connexion, des octets que le socket tire, aucun verrou dans une direction |
| 3 | [Données](#data-packs-types-constants-your-own-metadata) | des types pour des données réelles, chacun avec un maximum déclaré, et des constantes et des métadonnées qui ne sont jamais envoyées |
| 4 | [Octets sur mesure](#designed-bytes-encodings-that-follow-your-declarations) | les plages, les distributions et les énumérations deviennent le moins de bits possible, et un petit pack devient un seul entier |
| 5 | [Composer des packs et Pack Sets](#composing-packs-and-pack-sets-define-once-select-by-rule) | un champ défini une seule fois, partout où il est utilisé, et un seul langage de sélection pour chaque règle |
| 6 | [Hôtes](#hosts-generated-objects-or-your-own-structures) | des objets générés ou vos propres structures, pour chaque hôte, langage, pack et champ |
| 7 | [Conversations](#conversations-connections-actors-states-rpc) | la même machine à états aux deux extrémités, le RPC en une ligne, de nombreuses conversations sur un socket |
| 8 | [Sessions, remise garantie, UDP](#sessions-that-outlive-sockets-guaranteed-delivery-udp) | une session qui vit plus longtemps que son socket, des packs choisis remis une seule fois et dans l'ordre, UDP avec garanties |
| 9 | [Distribution en éventail et diffusion](#fan-out-and-broadcast-one-pack-many-connections) | un pack vers de nombreuses connexions sans copie pour chaque pair, et un pack reçu retransmis sans second encodage |
| 10 | [Liaisons série](#serial-links-framing-that-recovers-after-a-damaged-byte) | liaisons UART, RS-485 et radio : une trame pour chaque pack, un CRC, le rétablissement à la marque suivante |
| 11 | [Flux](#streams-any-size-through-fixed-buffers) | des charges utiles de toute taille, même sans fin, à travers les deux mêmes tampons |
| 12 | [Chaînes de transformation](#transform-chains-compression-and-encryption-as-attributes) | la compression et le chiffrement comme attributs : sur un champ, un pack, une connexion ou de bout en bout |
| 13 | [Trims](#trims-stores-that-keep-bytes-they-never-parse) | des magasins qui conservent et rejouent des octets qu'ils n'analysent jamais |
| 14 | [Connexions virtuelles et relais](#virtual-connections-and-relays-middle-tiers-that-cannot-read) | des hôtes qui communiquent comme s'ils avaient une connexion directe, à travers des relais qui ne peuvent pas lire |
| 15 | [Multiplexage](#multiplexing-one-port-many-peers-many-generations) | de nombreuses catégories de pairs et de nombreuses générations derrière un seul port, un octet pour chaque socket |
| 16 | [Identité](#identity-numbers-instead-of-field-tags) | renommez et déplacez librement : les entités sont connues par des numéros, pas par des noms |
| 17 | [Évolution](#evolution-a-new-generation-is-a-new-host) | une nouvelle génération est un nouvel hôte, et l'ancien reste figé |
| 18 | [Rapport d'impact](#impact-report-which-hosts-an-edit-reaches) | quels hôtes une modification atteint, avant toute génération |
| 19 | [Réutilisation](#reuse-extend-import-modify) | une autre description comme base de la vôtre, sans en faire un fork |
| 20 | [AdHocAgent](#adhocagent-one-command-line-tool-for-every-task) | un seul outil en ligne de commande : vérifications locales, génération, pipelines |
| 21 | [Déploiement](#deployment-routes-smart-merge-backups) | les fichiers générés vont dans vos projets par des routes, votre code reste, et tout reçoit une sauvegarde |
| 22 | [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | la description sous forme de diagrammes vivants sur lesquels vous pouvez cliquer |
| 23 | [Rôles et droits](#roles-and-rights-who-may-use-a-pack-an-actor-an-rpc) | qui peut utiliser un pack, un acteur, un RPC : un AND pour chaque pack, aux deux extrémités |
| 24 | [Configurations réseau](#network-configurations-every-way-in-chosen-per-connection) | TCP, WebSocket, UDP, TLS, quatre motifs Noise, Multiplex : la même chose dans chaque langage, choisie pour chaque connexion |

<a id="one-description-the-whole-system-in-c"></a>
### Une description : tout le système en C#

Une description C# contient les données, les programmes et leurs langages, les conversations et les règles de transfert. La
description est un seul fichier, ou plusieurs fichiers qui s'étendent les uns les autres.

Chaque construction C# correspond à une entité AdHoc :

- une `interface` au premier niveau d'un espace de noms est le projet,
- `struct Server : Host` est un programme,
- une `class` est un pack,
- `interface Link : Connects<Client, Server>` est une connexion,
- une `struct` vide avec des attributs de branche est un état.

Votre IDE vérifie le fichier pendant que vous tapez, et AdHocAgent vérifie chaque règle AdHoc avant de téléverser quoi que ce soit.
Le générateur renvoie un dossier pour chaque hôte et chaque langage. Chaque dossier contient :

- `gen/`, qui est remplacé à chaque génération,
- `lib/`, la bibliothèque d'exécution,
- `LICENSE-GRANT.md`.

![Un seul modèle pour toute la conversation. Votre description de protocole en C# contient quatre cartes. Données liste les packs, les champs, les types et les limites. Participants liste les hôtes, les langages et les connexions. Comportement liste les acteurs, le RPC, les états et les branches. Règles de transfert liste les sessions, les flux, les tunnels et les ports partagés. AdHocAgent et le générateur cloud transforment la description en code de protocole généré. Le code est destiné à un Device en Java, un Backend en C# et un Browser en TypeScript. Votre application ajoute l'authentification, la logique métier et le routage.](docs/img/tldr-overview.fr-FR.svg)

→ Plus haut : [Organisation d'AdHoc](#how-adhoc-is-organized) · MANUAL : [Une description est du C# compilé](MANUAL.fr-FR.md#a-description-is-compiled-c) ·
[Des constructions C# aux entités AdHoc](MANUAL.fr-FR.md#from-c-constructs-to-adhoc-entities) ·
[Plusieurs projets dans une description](MANUAL.fr-FR.md#several-projects-in-one-description) ·
[Ce qu'AdHoc génère pour chaque hôte](MANUAL.fr-FR.md#what-adhoc-generates-for-each-host)

<a id="the-runtime-engine-bytes-pulled-through-two-buffers"></a>
### Le moteur d'exécution : des octets tirés à travers deux tampons

Chaque connexion a un tampon d'envoi et un tampon de réception, et votre code choisit leur taille. En C#, la taille par défaut est
de 1024 octets. La taille minimale est de 256 octets. Chaque pack traverse ces tampons par portions :

- `send` met seulement un pack dans la file. Il renvoie `false` quand le pack n'est pas entré dans la file : vérifiez-le, et envoyez
  une rafale de packs comme un seul pack ([L'exécution](#the-runtime-generated-code-on-two-buffers-per-connection)).
- Le socket tire des octets quand il peut les prendre.
- Un puits qui ne peut plus prendre d'octets arrête les lectures sur le socket. Ainsi, les données non lues attendent dans le
  réseau, pas en mémoire.

Chaque direction exécute ses événements un par un, donc les gestionnaires d'un côté n'ont pas besoin de verrous. Mais un gestionnaire
qui bloque arrête tout le travail dans sa direction.

Les transports sont TCP, WebSocket et UDP. UDP existe dans toutes les bibliothèques d'exécution sauf TypeScript. En Dart, UDP existe
seulement sur `dart:io`.

**Petites machines.** La bibliothèque d'exécution sépare la partie réseau du cœur de sérialisation. Un hôte C, C++ ou Rust sur un
microcontrôleur prend seulement le cœur : environ 53 à 92 KB de code sur Cortex-M4. Votre code place la connexion sur son propre
UART, sa propre radio ou sa propre pile réseau via l'interface `External`. Les packs, les acteurs et leurs états, ainsi que les rôles
et les droits, fonctionnent sans changement. Un hôte qui n'a besoin que de la sérialisation écrit un pack dans un tableau
d'octets et le relit, sans connexion.

![En haut : une chronologie avec des couloirs. Les couloirs sont votre code, la file d'envoi, l'émetteur, un tampon d'envoi de 1024 octets et le socket. Les appels send(A) et send(B) reviennent immédiatement et mettent seulement les packs dans la file. Chaque fois que le socket a de la place, l'émetteur remplit de nouveau le même tampon. Le remplissage 1 s'arrête au milieu d'un champ de A. Le remplissage 2 termine A et commence B. Le remplissage 3 termine B. Chaque remplissage part en un seul fragment : le pack A n'a jamais été un tableau d'octets unique. En bas : la boucle de réception et la boucle d'émission d'une connexion. Chaque boucle traite les packs et les délais d'expiration un par un, jusqu'au bout. L'état que les deux boucles touchent est le seul endroit à coordonner. Un puits plein met en pause les lectures sur le socket.](docs/img/readme-pull-and-loops.fr-FR.svg)

→ Plus haut : [L'exécution](#the-runtime-generated-code-on-two-buffers-per-connection) ·
[Lecture sur place, mémoire constante](#read-in-place-constant-memory) ·
MANUAL : [Le modèle d'exécution](MANUAL.fr-FR.md#the-runtime-model-one-buffer-per-direction) ·
[Taille du tampon du socket](MANUAL.fr-FR.md#the-socket-buffer-size) · [Threads](MANUAL.fr-FR.md#threads-the-receive-loop-and-the-transmit-loop)

<a id="data-packs-types-constants-your-own-metadata"></a>
### Données : packs, types, constantes, vos propres métadonnées

Les types de champ sont :

- tous les types numériques C# sauf `decimal`, ainsi que `bool` et `char`,
- les valeurs optionnelles,
- les chaînes,
- les tableaux de longueur constante, fixe ou dynamique,
- `Map` et `Set`,
- les tableaux multidimensionnels,
- `Binary`,
- les packs et les énumérations,
- les alias nommés (`TYPEDEF`),
- quatre types temporels,
- `longJS` et `ulongJS`, pour les valeurs de 64 bits qu'un `number` TypeScript contient exactement.

![Ce que coûte un champ sur le fil. Seize cartes montrent une catégorie de valeur, sa déclaration et son coût. Un bool : 1 bit. Un short MinMax(-40, 125) : 1 octet. Un uint? absent : 1 bit. Une énumération à trois valeurs : 2 bits. Une chaîne : un compteur varint et 1 à 3 octets pour chaque unité de code UTF-16, au plus 64 unités de code comme déclaré. D(32) Binary[] : exactement 32 octets sans longueur. Une liste d'au plus 100 packs : une longueur de 1 octet et les éléments. Un ensemble (ou un dictionnaire) d'au plus 16 éléments : un compteur et les éléments. Un pack imbriqué : sur place, sans ID. Une alternative parmi plusieurs : 1 bit pour chaque alternative non définie. Un pack d'événement vide : seulement son ID. DateTime : 6 octets. Un DateTimeDef pour 2000-2050 à la seconde : 4 octets. Une Duration d'au plus 30 000 pas de 19 ms : 2 octets. Un Stream : par fragments à travers une mémoire constante, avec son plafond appliqué des deux côtés. Une constante et un attribut personnalisé : 0 octet, compilés dans chaque hôte. Des badges orange marquent les maximums déclarés.](docs/img/readme-type-palette.fr-FR.svg)

```csharp
enum Payment { Card, Cash, Voucher }                          // passe sous forme de code de 2 bits

class RetentionAttribute : Attribute { public RetentionAttribute(int days) { } }   // vos propres métadonnées

struct Limits { public const byte MAX_ITEMS = 100; }          // un ensemble de constantes : compilé, jamais envoyé

class Item { uint sku; ushort qty; }                          // un pack utilisé comme type de champ

[Retention(30)]                                               // devient la constante Retention = 30 de Purchase
class Purchase
{
    [D(Limits.MAX_ITEMS)] Item[,,] items;                     // une liste d'au plus 100 éléments
    Payment                        payment;
    [D(+64)] string                note;                      // au plus 64 caractères
    [D(32)] Binary[]               signature;                 // exactement 32 octets bruts : pas de longueur sur le fil
    [D(+16)] Map<string, string>   tags;                      // au plus 16 entrées
    DateTime                       placed;                    // 6 octets
    ulong?                         voucher_id;                // optionnel : un bit si absent

    static string[] PAYMENT_TEXT = { "card", "cash", "voucher" };   // une table de correspondance compilée dans chaque hôte
}

class Shipped { }                                             // un pack vide qu'une branche envoie : un événement, seul son ID passe
```

Les virgules entre les crochets d'un tableau ne sont pas de la mise en forme. Elles choisissent la forme du tableau, et `[D(N)]` a
un sens différent pour chaque forme. `+N` limite le nombre de caractères d'une chaîne, ou d'éléments d'un `Set` ou d'une `Map` :

| Déclaration | Ce qu'elle contient | Longueur sur le fil |
|:--|:--|:--|
| `[D(32)] Binary[] hash;` | exactement 32 éléments | jamais envoyée |
| `[D(16)] ushort[,] samples;` | au plus 16 éléments, avec la longueur fixée à la création du champ | envoyée une fois |
| `[D(100)] Item[,,] items;` | une liste : chaque valeur a sa propre longueur, au plus 100 | envoyée avec chaque valeur |
| `[D(+64)] string note;` · `[D(+16)] Set<int> ids;` | au plus 64 caractères · au plus 16 éléments | envoyée |

Chaque chaîne et chaque collection a un maximum, qui est 255 si son `[D(...)]` ne fixe pas une autre valeur. Les constantes et les
tables `static` sont compilées dans chaque hôte et ne sont jamais envoyées. Votre propre classe d'attribut devient des constantes de
l'entité qu'elle marque.

→ MANUAL : [Packs](MANUAL.fr-FR.md#packs) · [Les types de champ en un coup d'œil](MANUAL.fr-FR.md#the-field-types-at-a-glance) ·
[Alternatives : exactement une parmi plusieurs](MANUAL.fr-FR.md#alternatives-exactly-one-of-several) · [Types temporels](MANUAL.fr-FR.md#time-types) ·
[Limites des collections](MANUAL.fr-FR.md#collection-limits-_defaultmaxlengthof) · [Constantes et énumérations](MANUAL.fr-FR.md#constants-and-enums) ·
[Attributs personnalisés](MANUAL.fr-FR.md#custom-attributes)

<a id="designed-bytes-encodings-that-follow-your-declarations"></a>
### Octets sur mesure : des encodages qui suivent vos déclarations

La forme d'un champ sur le fil suit sa déclaration, pas son type C# :

- `[MinMax]` choisit la largeur d'après l'étendue de la plage :
  - une étendue inférieure à 128 est un champ de bits, partagé avec les autres petites valeurs du pack,
  - une étendue jusqu'à 255 occupe un octet,
  - une étendue plus grande prend exactement les octets dont elle a besoin (même 3, 5, 6 ou 7 octets).
- `[A]`, `[V]` et `[X]` produisent un varint autour d'un plancher, d'un plafond ou d'un centre.
- Une énumération est envoyée sous forme de code.
- Un null est envoyé sous forme de code libre ou d'un seul bit.
- Un pack dont les champs tiennent en 64 bits devient un seul entier : un Value Pack.

Votre code reçoit les constantes `MIN`, `MAX` et `NULL`. Une plage déclarée est une limite stricte : vous ne pouvez pas envoyer une
valeur hors de cette plage.

![Un champ primitif dont les valeurs vont de 40 000 000 000 à 40 000 000 093, dans ses trois couches. En exT, le type que voit votre code, le champ est un long de 8 octets. En inT, le stockage, et en ioT, le fil, il vaut de 0 à 93. Le passage d'exT à inT a lieu quand votre code touche le champ, et il ne fait que réduire le stockage. Le passage d'inT à ioT a lieu à chaque envoi et à chaque réception.](docs/img/value-layers-transform.fr-FR.svg)

<details>
<summary>Plus d'illustrations</summary>

![Comment une énumération devient un code, en trois lignes. L'énumération contiguë MID, de 1001 à 1008, est envoyée comme la valeur moins 1001, donc 1004 donne les 3 bits 011. L'énumération clairsemée a LOW = -7, MID = 0 et HIGH = 300. Elle est envoyée comme l'index 0, 1 ou 2, en 2 bits au lieu de 9. L'énumération d'indicateurs B4 = 16, B5 = 32, B6 = 64 est envoyée comme son masque décalé de 4 positions vers le bas. Par exemple, B4 ou B6 donne les 3 bits 101. Des barres hachurées montrent la largeur que chaque énumération prend sinon. Ces largeurs sont 32 bits en int, 9 bits en décalage depuis -7 et 7 bits sans décalage binaire. Les accesseurs générés convertissent dans les deux sens, donc votre code ne voit que les valeurs déclarées.](docs/img/readme-enum-codes.fr-FR.svg)

![Le Value Pack Progress de 23 bits du propre protocole d'AdHoc. Six champs MinMax occupent des emplacements de bits fixes d'un porteur de 32 bits, le plus large en premier. Sur le fil se trouvent l'ID du pack et 3 octets. Trois couloirs pointent vers les mêmes octets : une struct C# sur un uint, un int Java marqué @Progress, un number TypeScript. Un seul entier, aucun objet.](docs/img/dev-07-value-pack-bits.fr-FR.svg)

</details>

→ Plus haut : [Moins d'octets sur le fil](#fewer-bytes-on-the-wire) · [Des packs qui ne coûtent presque rien](#packs-that-cost-almost-nothing) ·
Recette : [R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
MANUAL : [Comment les valeurs deviennent des octets](MANUAL.fr-FR.md#how-values-become-bytes) ·
[Les attributs varint](MANUAL.fr-FR.md#the-varint-attributes-a-v-and-x) · [Value Packs](MANUAL.fr-FR.md#value-packs)

<a id="composing-packs-and-pack-sets-define-once-select-by-rule"></a>
### Composer des packs et Pack Sets : définir une fois, sélectionner par règle

**La composition** construit des packs à partir de packs. Un champ est déclaré à un seul endroit, et n'importe quel nombre de packs
peut le porter :

| Pour | Écrivez |
|:--|:--|
| hériter des champs d'un autre pack | l'héritage C#, `class Order : Tracing`, ou `_<(...)>` dans la liste de base |
| importer ou retirer un champ | `/// <see cref="Pack.field"/>+` ou `-` dans le commentaire de documentation du pack |
| ajouter des champs à la fin de toute une famille de packs | `class Stamp : FieldsInjectInto<...>` |
| ajouter des métadonnées entre l'ID du pack et la charge utile | `class Meta : HeaderFor<...>` |

**Les Pack Sets** sélectionnent des packs par nom, portée (`@` : tout ce qui est imbriqué), étiquette ou commentaire, dans un seul
langage d'expressions. Chaque règle utilise ce langage : branches, RPC, en-têtes, injecteurs, remise garantie, exclusions UDP et
configuration des hôtes. AdHocAgent résout les Pack Sets quand il lit la description, donc aucun Pack Set ne reste à l'exécution.

![Comment AdHocAgent assemble la liste des champs d'un pack, en quatre étapes. 1 : les champs natifs version et note. 2 : l'injection de champs ajoute stamp à la fin. 3 : les directives XML du commentaire de documentation ajoutent id. Elles ignorent une seconde version, car le premier champ qui porte un nom donné l'emporte. 4 : la liste de base ajoute trace_id. La liste de base est la classe de base C#, puis les éléments _<(A, B)>, avec le retrait X<C>. Modify<Pack> d'un autre projet peut modifier la liste plus tard. La liste finale, colorée par source : version, note, stamp, id, trace_id.](docs/img/dev-08-field-composition.fr-FR.svg)

```csharp
class Tracing { ulong trace_id; }                             // un champ défini une fois ...
class Order : Tracing { long id; public class Line { int sku; int qty; } }   // ... hérité ici

class Stamp : FieldsInjectInto<(Order, @Order)> { uint request_id; }         // ajouté à la fin d'Order et de chaque pack qu'il contient

[SkipDoc(@"⛔")] interface ActiveOnly<SCOPE> { }              // un modèle de filtre : une politique écrite une fois
```

<details>
<summary>Plus d'illustrations</summary>

![Un seul langage de sélection, sept consommateurs. À gauche : les parties d'une expression de Pack Set. Ce sont un pack, une portée avec @ pour tout ce qui est imbriqué, _<...> et X<...>, un ensemble nommé et un modèle de filtre. Un modèle de filtre correspond à des chemins complets (KeepName, SkipName) ou à des commentaires et des étiquettes (KeepDoc, SkipDoc). Les parties se combinent par union, intersection et différence. Au milieu : AdHocAgent résout ActiveOnly<(Order, @Order)> quand il lit la description. Le résultat est la liste Order, Order.Line, Order.Cancel. LineV1, qui porte l'étiquette legacy, est exclu par le filtre. À droite : la même sorte d'expression va à une branche, une méthode RPC, HeaderFor et FieldsInjectInto. Elle va aussi à Resumable<HOST, PACKS>, à la liste d'exclusion UDP et aux groupes d'implémentation d'un hôte. Le code généré contient seulement les listes qui en résultent.](docs/img/readme-packset-hub.fr-FR.svg)

</details>

→ Recettes : [R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
[R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
MANUAL : [Construire des packs à partir de packs](MANUAL.fr-FR.md#building-packs-from-packs) · [En-têtes de pack](MANUAL.fr-FR.md#pack-headers-headerfor) ·
[Pack Sets](MANUAL.fr-FR.md#pack-sets) · [Modèles de filtre](MANUAL.fr-FR.md#filter-templates-f)

<a id="hosts-generated-objects-or-your-own-structures"></a>
### Hôtes : objets générés ou vos propres structures

Un hôte est un type de programme, et n'importe quel nombre de programmes en cours d'exécution peuvent être des instances d'un même
hôte. Pour chaque pack qu'un hôte traite, vous choisissez qui détient les données :

- **Concret** (`+`) : une classe générée que vous remplissez et envoyez.
- **Abstrait** (`-`) : une interface que votre propre type implémente. L'analyseur appelle un setter pour chaque champ à l'arrivée
  des octets, et le sérialiseur appelle un getter quand il écrit. Il n'y a ni objet généré ni copie.

Vous faites ce choix pour chaque hôte, langage, pack ou champ isolé. Les octets sont les mêmes dans les deux modes :

![Qui détient les données, sous forme de matrice sur le pack Frame, avec les colonnes Frame, timestamp, channel et samples. Broker en Java, marqué --, l'envoie : chaque cellule est violette, lue dans les propres objets du courtier. Router en C# le reçoit : un objet généré jaune stocke Frame, timestamp et channel, mais samples est violet, donné à votre code à son arrivée. Dashboard en TypeScript le reçoit : chaque cellule est jaune, un simple objet généré. Sous la matrice, une bande montre Frame sur le fil : ID du pack, timestamp 8 octets, channel 4 octets, bits de nullité, samples. Les samples sont une longueur de 3 octets et 4 octets pour chaque élément. Une accolade sur les trois lignes pointe vers cette bande : les mêmes octets pour chaque ligne. Une règle de champ l'emporte sur une règle de pack, et une règle de pack l'emporte sur la valeur par défaut de l'hôte.](docs/img/readme-impl-matrix.fr-FR.svg)

```csharp
/// <see cref='InJAVA'/>--          // le courtier : chaque pack est une interface sur ses propres objets
struct Broker : Host { }

/// <see cref='InTS'/>              // un nouveau tableau de bord : de simples objets générés
struct Dashboard : Host { }
```

Un pack abstrait reçu va dans un objet que votre code fournit. Avant l'arrivée du premier pack de ce type, affectez sa fabrique
`new_<Pack>` dans le `_Allocator` généré, car la fabrique par défaut lève une exception.

Rust, C++, C et Swift n'ont pas de ramasse-miettes, donc dans ces langages `_Allocator` a aussi `free_<Pack>`. Cette fonction
récupère la mémoire quand le travail avec le pack est terminé. Elle peut libérer la mémoire, la rendre à une arena ou la garder pour
le pack suivant.

<details>
<summary>Plus d'illustrations</summary>

![Concret (+), ligne du haut : le tampon de réception donne des octets à l'analyseur généré, qui remplit un objet pack généré. Votre code lit cet objet. Pour envoyer, votre code remplit un objet généré, et le sérialiseur le copie dans le tampon d'envoi. Abstrait (-), ligne du bas : l'analyseur appelle un setter pour chaque champ directement dans vos propres structures à l'arrivée des octets. Le sérialiseur appelle un getter pour chaque champ sur votre objet. Il n'y a d'objet généré dans aucune direction. Les octets sur le fil sont les mêmes dans les deux modes.](docs/img/dev-10-impl-modes.fr-FR.svg)

</details>

→ Plus haut : [Packs sans implémentation](#packs-without-implementation-straight-into-your-own-structures) ·
Recette : [R15](#r15-ingest-straight-into-your-own-data-structures) ·
MANUAL : [Modificateurs d'implémentation](MANUAL.fr-FR.md#implementation-modifiers-who-holds-the-data) ·
[Choisir + ou -](MANUAL.fr-FR.md#choosing--or---generated-objects-or-your-own-structures)

<a id="conversations-connections-actors-states-rpc"></a>
### Conversations : connexions, acteurs, états, RPC

Une connexion est le tube typé entre deux hôtes. Un acteur est une conversation sur une connexion, avec sa propre machine à états.
Un état est une `struct` vide dont les attributs de branche montrent quel côté peut envoyer quels packs, et vers quel état chaque
pack mène. Le code des deux hôtes est généré à partir de la même machine à états :

![Une connexion entre un Client et un Server porte quatre conversations, un couloir pour chacune. Actor0 passe par Start, Authorizing, Ready sur Login et Welcome, avec une boucle Beat. Notify est un groupe de fonctions, par lequel le Server pousse Note et Alert à tout moment. Le RPC ping passe par Call, Reply, End sur Ping et Pong. Job est un essaim d'au plus 8 paires d'instances (trois sont montrées), chacune avec sa propre horloge Deadline. En dessous, une bande montre le fil, où les packs des quatre conversations s'entrelacent, colorés par acteur. Légende : chaque pack porte son acteur et, pour un acteur avec instances, son instance. Aucune conversation n'attend une autre.](docs/img/readme-conversations.fr-FR.svg)

| Vous déclarez | Ce que fait le code généré sur les deux hôtes |
|:--|:--|
| des branches sur les états | envoie et accepte seulement les packs que l'état courant autorise.<br>Un gestionnaire reçoit l'émetteur de l'état suivant, il ne peut donc répondre qu'avec les packs que cet état permet |
| des branches de transition d'un côté | ce côté mène l'état et est le seul côté qui peut le faire changer, donc les deux côtés ne peuvent jamais le faire changer en même temps.<br>Un epoch de 4 bits sur les packs d'un acteur avec instances abandonne un pack en retard de l'état précédent |
| plusieurs acteurs | des conversations indépendantes sur un socket : un transfert de fichier dans un acteur, un chat dans un autre |
| une méthode RPC | la réponse atteint le code qui a demandé.<br>Avec un pool préchauffé, aucun objet acteur n'est alloué pour chaque appel.<br>Sans marqueur de direction, l'un ou l'autre côté peut appeler, dans deux acteurs qui n'entrent jamais en collision |
| `MaxActiveInstances` | `1`, `N`, `UNLIMITED` ou la multidiffusion `+N`.<br>À la limite, `Acquire` renvoie `null`.<br>Si un pair ouvre une instance de trop, le code généré interrompt la connexion de ce pair |
| `[Deadline]`, `[Idle]` | termine une instance bloquée, et la connexion et ses autres acteurs continuent.<br>`[Idle]` est un bail que seuls les packs reçus du pair renouvellent |
| `[Grouped]` | place les instances de toutes les connexions dans des groupes que votre code parcourt pour distribuer un événement en éventail.<br>Rejoindre et quitter un groupe sont en O(1), et une instance quitte son groupe d'elle-même quand elle se termine |
| `[ReceiveTimeout]` sur la connexion | la limite de la liaison : combien de temps le pair peut rester silencieux sur le socket.<br>`Pulse_` garde en vie une liaison inactive |
| `[TransmitTimeout]`, `[ReceiveTimeout]` sur un état | des limites d'une phase pour toute la connexion, fixées à l'entrée dans l'état.<br>`[ReceiveTimeout]` limite l'attente du prochain pack du pair.<br>`[TransmitTimeout]` limite l'attente que le pair prenne les octets écrits |

Une méthode RPC est une ligne dans le corps d'une connexion. Le marqueur dans le tuple de retour nomme le côté qui demande, et
l'autre côté répond :

```csharp
(L____________, Pong)               ping(Ping req);                        // l'hôte gauche demande, l'hôte droit répond
(____________R, Status)             status(NoArg _);                       // l'hôte droit demande ; NoArg est un pack vide
(L____________, FileData, NotFound) FetchFile((FileName, FileId) query);   // exactement une requête parmi deux, une réponse parmi deux
(Found, Nope)                       lookup(Query q);                       // pas de marqueur : l'un ou l'autre côté demande - deux acteurs, lookupL et lookupR
```

<details>
<summary>Plus d'illustrations</summary>

![Ce qui existe sur chaque hôte pour chaque catégorie d'acteur, avec le Client à gauche et le Server à droite. Actor0 : une paire pour toute la connexion. Acteur groupe de fonctions : un objet statique partagé pour chaque hôte, Notify.one, qui sert chaque connexion. Il n'y a pas d'instance pour chaque conversation. Acteur RPC : une instance ping enregistrée attend dans Reply chez l'appelant, et un contexte non enregistré issu du pool se trouve chez le répondeur. Ping porte l'adresse de l'appelant, et Pong y retourne. Essaim avec état, MaxActiveInstances => 8 : les paires Job #1 à #3, chacune avec sa propre adresse. Multidiffusion, +4 : des paires Room et une adresse de groupe, qu'un envoi au groupe atteint en un seul pack.](docs/img/dev-13-actor-kinds.fr-FR.svg)

![L'acteur Upload (Start, Sending, Review, End) s'exécute sur les deux hôtes. L'image le montre comme une séquence entre une ligne de vie Client et une ligne de vie Server. 1 : Begin fait passer les deux répliques à Sending, epoch 1. 2 : un pack de maintien Chunk, et l'état reste le même. 3 : le Server, qui mène Sending, envoie Done et passe à Review, epoch 2. Au même moment, un Chunk marqué epoch 1 croise Done. Le Server abandonne ce Chunk à l'arrivée, car il est périmé. 4 : dans Review, le code du Client essaie d'envoyer un Chunk. Le code généré le refuse avant qu'il ne parte, avec DISCARDED_BYSTATE. Pied de page : seul le côté meneur fait changer un état, et les deux extrémités exécutent une même machine générée.](docs/img/readme-state-guard.fr-FR.svg)

</details>

→ Plus haut : [Les deux côtés parlent](#both-sides-speak-many-conversations-at-once) ·
[Une conversation avec des règles](#a-conversation-with-rules-not-stateless-calls) ·
Recettes : [R7](#r7-live-dashboards-and-consoles-in-the-browser) · [R8](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
[R14](#r14-protocol-enforced-workflows-no-command-out-of-order) ·
MANUAL : [Acteurs, états, branches](MANUAL.fr-FR.md#actors-states-branches) · [Méthodes RPC](MANUAL.fr-FR.md#rpc-methods) ·
[Modes de concurrence](MANUAL.fr-FR.md#concurrency-modes)

<a id="sessions-that-outlive-sockets-guaranteed-delivery-udp"></a>
### Sessions qui survivent aux sockets, remise garantie, UDP

Une **session** est l'instance vivante d'une connexion : ses acteurs, leurs états et ce que votre code leur a attaché. Le socket ne
fait que transporter la session. Trois déclarations rendent la session indépendante du socket :

![Une session au-dessus de deux sockets. Sur le socket 1, l'acteur est dans l'état Working, et les packs 1 à 5 sont envoyés. Le socket est perdu pendant que les packs 4 et 5 sont en transit. La session attend, suspendue, pendant au plus [Resumable(seconds)]. Sur un nouveau socket 2, le pair s'authentifie et appelle reclaim(session_id). Le même acteur continue dans le même état. Les packs 4 et 5 sont rejoués depuis le journal de l'expéditeur avant les packs 6 et 7. Pied de page : sur TCP, vous garantissez les packs qui ne doivent pas être perdus. Sur UDP, chaque pack est garanti, et vous excluez les packs qui peuvent être perdus.](docs/img/tldr-session.fr-FR.svg)

| Déclaration | Ce qu'elle apporte |
|:--|:--|
| `[Resumable(seconds)]` sur une connexion ou un état | un socket perdu **suspend** la session.<br>Un pair qui revient à temps et prouve son identité continue la session : les mêmes acteurs dans les mêmes états |
| `Resumable<HOST, PACKS>` dans le corps d'une connexion | les packs que `HOST` y envoie arrivent **une seule fois, dans l'ordre**, même à travers des sockets perdus |
| `[UDP(seconds)]` sur une connexion | la connexion fonctionne sur UDP, et **chaque** pack est garanti dans les deux directions.<br>`[UDP<EXCLUDE_PACKS_SET>(seconds)]` laisse sans garantie les packs que vous nommez |

L'identité, c'est votre propre authentification : le gestionnaire qui reconnaît le pair appelle `reclaim` ou `identify`, puis la
bibliothèque d'exécution rejoue ce qui a été perdu. Les trois lignes de C# sont dans [R4](#r4-a-client-that-never-loses-an-order-or-an-event).

Les packs de service qui disent « où en étais-je » sont générés pour le projet, et vous ne les déclarez pas. L'ID de session n'est
pas un secret, donc authentifiez le pair avant d'appeler `reclaim`.

<details>
<summary>Plus d'illustrations</summary>

![Le prix de Resumable<Client, (Order, Cancel)>. Sur le fil du Client vers le Server, les packs garantis Order et Cancel (marqués G) passent entre des packs ordinaires. Une bulle dit : plus 0 octet dans le pack. Sous le Client, le journal garde une copie de chaque pack garanti quand il part, en mémoire puis dans des fichiers de 4 MB. Le plafond est resumable_megabytes (100 par défaut). Les packs ordinaires ne vont pas dans le journal. Au retour du Server, un pack de service Confirm_ (l'ID du pack seul) pour chaque tranche de 64 KiB de packs garantis libère le journal sous ce palier. Après une reconnexion, Continue_(position) lance le rejeu.](docs/img/readme-guarantee-cost.fr-FR.svg)

![UDP avec chaque pack garanti, sous forme de séquence d'un Client vers un Server. Le datagramme 41 porte Input 101 et une Position. Le datagramme 42, avec Input 102 et une Position, est perdu. Le datagramme 43 porte Input 103. Le récepteur voit le trou d'après les numéros de datagramme et demande de continuer depuis sa position. L'expéditeur rejoue Input 102 et 103 depuis son journal. La Position perdue est dans l'ensemble Volatile : elle ne va jamais dans le journal, elle n'est pas rejouée, et la suivante la remplace. Le code du récepteur voit Input 101, 102, 103 une seule fois, dans l'ordre. Une bande montre l'en-tête de datagramme de 9 octets : indicateurs, ID de connexion, série, numéro de datagramme.](docs/img/readme-udp-gap-replay.fr-FR.svg)

</details>

→ Plus haut : [Des sessions et une remise qui survivent à la perte d'un socket](#sessions-and-delivery-that-survive-a-lost-socket) ·
Recettes : [R4](#r4-a-client-that-never-loses-an-order-or-an-event) · [R5](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
MANUAL : [Sessions, remise garantie, UDP](MANUAL.fr-FR.md#sessions-guaranteed-delivery-udp) ·
[Identité et revendication](MANUAL.fr-FR.md#identity-and-reclaim) · [Ce que coûte la garantie](MANUAL.fr-FR.md#what-the-guarantee-costs)

<a id="fan-out-and-broadcast-one-pack-many-connections"></a>
### Distribution en éventail et diffusion : un pack, de nombreuses connexions

Pour envoyer le même pack à des centaines de pairs, vous n'avez besoin ni d'une copie pour chaque pair, ni d'un second encodage.
`send` place une référence au pack dans la file de chaque connexion. Chaque émetteur écrit le pack à partir de l'objet, avec son
propre curseur.

Un hôte peut aussi envoyer plus loin ce qu'il reçoit. Il capture les octets d'un pack entrant pendant qu'il décode ce pack
(`Connection.Receiver.BytesCopy`), puis il donne cette capture unique à chaque abonné (`Connection.Transmitter.Broadcaster`).
Ainsi, le pack est décodé une seule fois et n'est jamais encodé à nouveau.

→ Recettes : [R20](#r20-one-pack-many-recipients-no-copies) · [R21](#r21-receive-store-and-broadcast-in-one-pass) ·
MANUAL : [Un pack vers de nombreuses connexions](MANUAL.fr-FR.md#one-pack-to-many-connections)

<a id="serial-links-framing-that-recovers-after-a-damaged-byte"></a>
### Liaisons série : un tramage qui se rétablit après un octet endommagé

`Connection.Receiver.Framing` et `Connection.Transmitter.Framing` placent chaque pack dans une trame. Une trame contient la marque
`0xFF`, les octets du pack et un CRC-32C de 4 octets. L'encodage COBS retire chaque `0xFF` des octets de la trame. Ainsi, un UART,
un bus RS-485 ou un modem radio transporte le même protocole que TCP.

Le récepteur répartit un pack uniquement si son CRC est correct. Après un octet endommagé, le récepteur passe à la marque suivante,
et le défaut ne coûte que ce seul pack. Le tramage existe dans les bibliothèques d'exécution de C#, Java, Rust, Go, C++, C, Swift et
Dart. Un hôte Python utilise le tramage de sa partie C. TypeScript n'a pas de tramage, car il fonctionne sur TCP et WebSocket.

→ Recette : [R22](#r22-serial-links-that-recover-after-a-damaged-byte) ·
MANUAL : [Liaisons série et rétablissement rapide : tramage](MANUAL.fr-FR.md#serial-links-and-fast-recovery-framing)

<a id="streams-any-size-through-fixed-buffers"></a>
### Flux : toute taille à travers des tampons fixes

Un champ `Stream` ou `File` ajoute un conduit. La bibliothèque d'exécution lit votre source directement dans le tampon d'envoi et
écrit les octets reçus directement dans votre puits. Ainsi, un gigaoctet utilise les deux mêmes tampons qu'un pack de statut :

- `Stream` n'a pas besoin de la longueur totale avant le début, et il peut être sans fin. Il coûte 2 octets par fragment.
- `File` envoie d'abord une seule longueur.
- `[S(N)]` fixe un plafond pour les deux, des deux côtés.

Le tramage seul indique la fin d'un flux fragmenté, et les relais et les trims reposent sur cette propriété. Un conduit ne peut pas
être dans une collection. Une source dont `Read` attend arrête la boucle d'émission de sa connexion.

![Disposition des octets dans les tramages des conduits. Stream : des longueurs de 2 octets en little-endian, chacune suivie d'au plus 65 534 octets de données, la suite étant terminée par 0x0000 ou annulée par 0xFFFF (ABORT). Le total n'est pas connu avant le début, et le flux peut être interrompu. File : un total en varint, puis exactement ce nombre d'octets, vérifié par rapport à S(N) avant le premier octet de données. Le total est nécessaire, et le fichier ne peut pas être interrompu. Un pack avec trim est fragmenté comme un Stream, mais il ne peut pas être interrompu. Une chaîne avec trim utilise la disposition de File avec des octets UTF-8.](docs/img/dev-15-conduit-framing.fr-FR.svg)

<details>
<summary>Plus d'illustrations</summary>

![Une archive de toute taille passe d'un disque à un autre avec une mémoire constante, comme quand AdHocAgent reçoit le code généré. Expéditeur : chaque fichier est lu sur le disque par blocs, entrée après entrée. L'étage Zstd du flow SrcZip, avec son tampon intermédiaire fixe, compresse les blocs pendant qu'ils passent dans un tampon d'envoi fixe. Ils passent sur le fil sous forme de fragments préfixés par leur longueur, terminés par 0x0000. Récepteur : un tampon de réception fixe, Zstd inverse et un seul FileEntry réarmé (un chemin et un Stream). Le puits du Stream, un FileStream, écrit chaque entrée sur le disque. Entre les deux côtés se trouve un graphique. La mémoire que chaque côté occupe (tampons et contextes de codec) reste constante, alors que la taille de l'archive augmente sans limite. Légende : FileEntry est un chemin et un Stream [S(0x5_000_000)], jusqu'à 80 MiB par entrée et 65 535 entrées. Le plafond est vérifié des deux côtés.](docs/img/readme-archive-stream.fr-FR.svg)

![Pile des couches des flux AdHoc, de vos données jusqu'au socket. Champs des packs : concrets ou abstraits pour chaque hôte, langage, pack et champ. Conduits Stream et File, avec un plafond fixé par S(N). Chaînes de transformation, qui encapsulent les octets sérialisés d'un champ, d'un pack ou d'une connexion. Trims, qui coupent une chaîne à une profondeur pour un point de terminaison. Connexions : une chaîne sur Connects encapsule un saut, et VirtuallyConnects avec un relais transporte une conversation de bout en bout. En bas : un tampon de socket réutilisable pour chaque direction, avec une taille fixe pour toute charge utile.](docs/img/dev-15-streaming-layers.fr-FR.svg)

</details>

→ Plus haut : [Des flux au lieu de corps entiers](#streams-instead-of-whole-bodies) ·
Recettes : [R10](#r10-files-media-and-ota-updates-of-any-size-resumable) · [R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command) ·
MANUAL : [Flux](MANUAL.fr-FR.md#streams) · [Le plafond de taille `[S(N)]`](MANUAL.fr-FR.md#the-size-cap-of-a-conduit---sn) ·
[Binary, File ou Stream](MANUAL.fr-FR.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes)

<a id="transform-chains-compression-and-encryption-as-attributes"></a>
### Chaînes de transformation : la compression et le chiffrement sous forme d'attributs

Une chaîne est une liste d'étages qui transforment des octets en octets, écrits sous forme d'attributs dans l'ordre de passage des
données. `[Zstd, ChaCha20]` compresse, puis chiffre, et le récepteur exécute les étages inverses dans l'ordre inverse. La cible
garde son type.

Vous pouvez placer une chaîne sur un champ, un pack, une connexion, ou de bout en bout sur une connexion virtuelle. Une chaîne peut
aussi contenir vos propres étages. Si vous utilisez une chaîne à plusieurs endroits, donnez-lui un nom une seule fois, sous forme
de **flow** :

```csharp
[Zstd(6), ChaCha20]
public class CipherAndFastCompress : StreamFlowAttribute { }   // le flow : un seul nom pour la chaîne

class Orders {
    [CipherAndFastCompress] Order payload;   // toujours un Order : feuille → Zstd(6) → ChaCha20 → fil
}
```

Si des données stockées dépendent d'un flow, ce flow est un format : ne le modifiez pas, mais déclarez un nouveau flow à côté de
lui. Par défaut, AdHocAgent retire `[Zstd]` des packs qui ne peuvent pas dépasser 1024 octets.

`[ChaCha20]` masque les données, mais il ne les authentifie pas. `[Noise]` sur une connexion lui donne un transport chiffré et
authentifié : une négociation Noise, puis ChaCha20-Poly1305 sur chaque enregistrement.

![Une ligne d'attributs, [Zstd(6), ChaCha20] Order secured;, expliquée. Zstd(6) est la compression, plus près des données. ChaCha20 est l'algorithme de chiffrement, plus près du fil. Ligne d'émission : l'Order typé, sérialisé, passe par Zstd(6), puis ChaCha20, puis le tramage en fragments, jusqu'au fil. Ligne de réception, de droite à gauche : détramage, ChaCha20 inverse, Zstd inverse, analyse, et de nouveau l'Order typé. Un badge pour chaque langage montre que la même chaîne est générée pour chacun, sans code de codec à écrire. Les langages sont C++, Rust, C#, Java, Go, Swift, C, Dart, Python et TypeScript. Pied de page : Zstd est sans perte. ChaCha20 masque les octets, mais il ne détecte pas une altération. Une chaîne sur un pack qui ne peut pas dépasser 1024 octets perd automatiquement son étage Zstd. Une chaîne sur un champ reste telle qu'elle est écrite.](docs/img/readme-chain-line.fr-FR.svg)

<details>
<summary>Plus d'illustrations</summary>

![Quatre endroits où une chaîne peut encapsuler des octets. Sur un champ ou un pack : les étages encapsulent une valeur dans le flux de Host A vers Host B. Sur chaque Connects physique : Device vers Gateway et Gateway vers Cloud exécutent chacun leur propre chaîne. Ainsi, Gateway détient les deux clés et voit le texte en clair. Sur VirtuallyConnects<Device, Cloud, Broker> : la chaîne s'exécute seulement aux deux points de terminaison, et le relais Broker transfère des fragments scellés sans schéma et sans clé. Sur une connexion [UDP] ou Resumable : la chaîne s'applique à chaque pack, avec devant lui 12 octets en clair d'ID de clé et de séquence.](docs/img/dev-16-chain-scope.fr-FR.svg)

</details>

→ Plus haut : [la boutique en haut de page](#adhoc) · [Des niveaux intermédiaires qui transportent ce qu'ils ne peuvent pas lire](#middle-tiers-that-carry-what-they-cannot-read) ·
Recette : [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
MANUAL : [Chaînes de transformation](MANUAL.fr-FR.md#transform-chains) · [Ce que garantissent les étages intégrés](MANUAL.fr-FR.md#what-the-built-in-stages-guarantee) ·
[Clés d'un algorithme de chiffrement](MANUAL.fr-FR.md#keys-of-a-cipher)

<a id="trims-stores-that-keep-bytes-they-never-parse"></a>
### Trims : des magasins qui gardent des octets qu'ils n'analysent jamais

Un trim fait qu'un tronçon d'une connexion détient une charge utile sous forme d'octets bruts. Le tramage indique où finit la charge
utile, donc un côté peut trouver la fin sans avoir besoin d'analyser la charge utile :

![Un trim nomme un tronçon : un hôte qui envoie, sur une connexion. Sur le tronçon IfSendingFrom<Camera, CameraToRecorder>, marqué ToStream, Camera détient un Snapshot typé, et Recorder détient des octets bruts. Sur le tronçon IfSendingFrom<Recorder, RecorderToViewer>, marqué FromStream, Recorder détient des octets bruts, et Viewer détient un Snapshot typé. Les tronçons inverses ne sont pas nommés, et ils transportent des Snapshots typés aux deux extrémités. Les mêmes octets passent sur chaque tronçon. Recorder stocke et rejoue des octets qu'il n'analyse jamais. Une chaîne avec trim passe en UTF-8 sur son tronçon coupé.](docs/img/dev-17-trim-legs.fr-FR.svg)

| Trim | Sur le tronçon qu'`E` nomme |
|:--|:--|
| `[ToStream<E>]` | l'expéditeur sérialise une valeur typée, et le récepteur prend des octets bruts |
| `[FromStream<E>]` | l'expéditeur fournit des octets bruts (depuis le disque, depuis une base de données), et le récepteur obtient une valeur typée |
| `[Stream<To, From>]` | les deux, à une seule profondeur : ce qu'un magasin reçoit est identique, octet pour octet, à ce qu'il rejoue |

Vous pouvez écrire le trim parmi les étages d'une chaîne, et le trim marque alors la profondeur jusqu'à laquelle les octets sont
désenveloppés. Par exemple, un courtier peut garder des octets compressés qu'il ne décompresse jamais. Le magasin n'a besoin
d'aucun schéma, et vous ne le reconstruisez pas quand la charge utile change. Le fil est le même sur chaque tronçon.

<details>
<summary>Plus d'illustrations</summary>

![La position du marqueur de trim décide de ce que le magasin exécute, pour trois chaînes lues de la feuille vers le fil. Point de coupe à la feuille, [Stream<To,From>, Zstd, ChaCha20] : le magasin garde le pack sérialisé en clair et exécute ChaCha20 inverse et Zstd inverse. Il détient la clé et les deux étages. Point de coupe entre les étages, [Zstd, Stream<To,From>, ChaCha20] : le magasin garde le blob compressé, exécute seulement ChaCha20 inverse et détient la clé. Point de coupe au fil, [Zstd, ToStream<E>], le Project.source d'AdHoc lui-même : le magasin garde les octets du fil, n'exécute rien et ne détient rien. Pied de page : chaque autre tronçon exécute toute la chaîne. Gardez le ChaCha20 intégré à droite d'un point de coupe dont les octets sont rejoués.](docs/img/dev-17-trim-depth.fr-FR.svg)

</details>

→ Recettes : [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read) · [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
MANUAL : [Trims](MANUAL.fr-FR.md#trims) · [Les trois trims](MANUAL.fr-FR.md#the-three-trims-and-who-holds-what) ·
[La profondeur décide de ce que le magasin doit exécuter](MANUAL.fr-FR.md#the-depth-decides-what-the-store-must-run)

<a id="virtual-connections-and-relays-middle-tiers-that-cannot-read"></a>
### Connexions virtuelles et relais : des niveaux intermédiaires qui ne peuvent pas lire

`VirtuallyConnects<L, R, PATH>` relie deux hôtes qui n'ont pas de connexion directe. Les deux hôtes utilisent des packs, des acteurs
et le RPC comme s'ils avaient une connexion directe. Leurs octets passent par des connexions physiques, à travers les hôtes relais
de `PATH`.

Un **Relay** généré transfère chaque tunnel avec une mémoire constante et sans schéma. Avec une chaîne de bout en bout, le Relay
n'a pas non plus de clés. Jusqu'à `MaxTunnels` tunnels (256 par défaut) partagent une connexion physique, et AdHocAgent trouve la
route. `[ChaCha20]` empêche un relais de lire les données, mais pas de les modifier.

![Un Viewer dans le navigateur, en TypeScript, et un Server en Java, reliés par un arc en pointillés : VirtuallyConnects<Viewer, Server, Hub>. Ils communiquent comme s'ils étaient reliés directement : packs, acteurs, machines à états, RPC. Les tronçons physiques ViewerToHub et HubToServer passent par Hub. Son Relay généré ne détient ni schéma ni clés, mais une seule zone de mémoire, la même pour 64 octets ou 1 GB. Des fragments scellés passent sur les deux tronçons. [Zstd(6), ChaCha20] s'exécute sur Viewer, et l'inverse s'exécute sur Server. Sous Hub : une trame est ID sur le fil, tunnel_id, fragments, avec jusqu'à 256 tunnels par liaison. Pied de page : si vous modifiez les packs, vous ne reconstruisez pas Hub. La contre-pression agit de bout en bout. ABORT termine un tunnel, pas la liaison. ChaCha20 empêche le relais de lire, mais pas de modifier.](docs/img/readme-virtual-connection.fr-FR.svg)

<details>
<summary>Plus d'illustrations</summary>

![Une carte de décision pour l'hôte intermédiaire, avec quatre lignes. Relais : acheminer les octets sans jamais les lire. Il ne détient ni schéma ni clés, mais une seule zone de mémoire. Méthode : VirtuallyConnects<L, R, PATH> avec un Relay généré. Trim : garder une charge utile et la rejouer plus tard. Il détient des octets à la profondeur que vous choisissez, et aucun schéma. Méthode : ToStream, FromStream, Stream<To, From>. Intermédiaire intelligent (Smart middle) : inspecter, transformer, filtrer ou distribuer en éventail un flux. Il détient le schéma, un tampon miroir et un découpeur pour chaque abonné. Méthode : vous le construisez à partir de l'API de flux. RPC en cascade : répondre à un appel par un autre appel. Il a un contexte de répondeur et une instance d'appelant pour chaque appel. Méthode : une méthode RPC déclarée sur les deux connexions.](docs/img/readme-middle-roles.fr-FR.svg)

</details>

→ Plus haut : [Connexions virtuelles](#virtual-connections-through-hosts-that-cannot-read) ·
Recette : [R6](#r6-a-gateway-that-never-needs-a-schema-update) ·
MANUAL : [Connexions virtuelles et relais](MANUAL.fr-FR.md#virtual-connections-and-relays) ·
[Choisir ce que fait le niveau intermédiaire](MANUAL.fr-FR.md#choosing-what-the-middle-tier-does)

<a id="multiplexing-one-port-many-peers-many-generations"></a>
### Multiplexage : un port, de nombreux pairs, de nombreuses générations

`Multiplex<(C1, C2, ...)>` permet à un hôte de servir plusieurs de ses connexions sur un seul port. Chaque socket commence par un
octet : le mux id de l'hôte appelant, un nombre que la table de numéros de la description garde pour l'hôte. Vous payez cet
octet une seule fois par socket, jamais pour chaque pack. Avec `[Noise]`, l'octet n'est pas chiffré : il passe avant la négociation.

Avec un multiplexeur, vous pouvez avoir :

- une adresse, un certificat et une règle de pare-feu pour chaque catégorie de pair,
- les anciennes et les nouvelles générations d'un appareil derrière un seul port,
- un hôte de périphérie public qui fait passer une connexion par un tunnel jusqu'à un backend privé.

Les deux côtés doivent convenir du fait qu'un port est multiplexé ou non. Un port multiplexé est en TCP ou en WebSocket. Générez
tous les hôtes du port à partir d'un projet qui voit le multiplexeur. Chaque hôte garde son mux id quand vous ajoutez ou supprimez
d'autres hôtes ([Le mux id d'un hôte](MANUAL.fr-FR.md#the-mux-id-of-a-host)).

![Quatre hôtes pairs appellent un hôte, Fleet, par un seul port 443. Vehicle avec le microprogramme 3.x et VehicleLegacy avec le microprogramme 2.x sont deux générations, deux hôtes et deux connexions. Dashboard est une console d'opérateur, et Service est un outil de diagnostic. Derrière le port, un seul serveur TCP/WebSocket donne chaque socket à FleetPort. FleetPort lit le premier octet, le mux id de l'hôte appelant, et place le socket sur une connexion Telemetry, TelemetryLegacy, Console ou Diagnostics issue du pool.](docs/img/multiplex-one-port.fr-FR.svg)

<details>
<summary>Plus d'illustrations</summary>

![Un hôte, Fleet, déployé de trois façons. Première : un port et une instance de serveur pour chaque connexion, sans multiplexeur. Deuxième : un seul port multiplexé 443, où FleetPort lit le premier octet et sélectionne Telemetry ou Console. Troisième : un mélange, où Vehicle et Dashboard, publics, partagent le port 443, mais Service garde le port 8443 pour Diagnostics. Seul le LAN de service peut atteindre Diagnostics.](docs/img/multiplex-shapes.fr-FR.svg)

![Le cas relayé d'un multiplexeur. Browser et Admin appellent le port 443 d'Edge et arrivent sur Console et AdminLink, qu'Edge sert lui-même. Mobile appelle le même port avec l'octet de Mobile pour Query, une connexion entre Mobile et Backend. Edge transporte les octets de Query dans un tunnel sur EdgeBackend, sa seule connexion physique vers Backend. Seul Edge peut atteindre Backend.](docs/img/dev-19-mux-relayed.fr-FR.svg)

</details>

→ Plus haut : [Un routage payé une seule fois par socket](#routing-paid-once-per-socket) ·
Recettes : [R2](#r2-versioning-without-version-fields) · [R3](#r3-one-public-port-for-many-services) ·
[R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
MANUAL : [Multiplexage](MANUAL.fr-FR.md#multiplexing) · [Câbler un port multiplexé](MANUAL.fr-FR.md#wiring-a-multiplexed-port)

<a id="identity-numbers-instead-of-field-tags"></a>
### Identité : des numéros au lieu d'étiquettes de champ

Chaque entité (le projet, les hôtes, les connexions, les acteurs, les états, les branches et les packs) reçoit un numéro quand
AdHocAgent la trouve pour la première fois. AdHocAgent garde ces numéros dans deux **tables de numéros** en haut de votre fichier.

Vous pouvez renommer un pack ou déplacer un hôte avec votre IDE. L'ID sur le fil, l'octet d'un hôte sur un port multiplexé et les
régions qui contiennent votre code restent les mêmes. Il n'y a pas d'étiquettes de champ à attribuer ou à retirer, car un champ est connu par sa place dans le pack.
Pour cette raison, si vous permutez deux champs du même type, vous créez un pack différent.

- ✓ Renommez avec la commande de renommage de l'IDE. Elle renomme aussi la référence dans la ligne de la table.
- ✗ Renommer à la main. La prochaine exécution d'AdHocAgent s'arrête alors jusqu'à ce que vous corrigiez la ligne de la table.
- ✗ Modifier les numéros, ou les marques courtes comme `/*Ā*/` après les attributs de branche. Ils appartiennent à AdHocAgent.
  Seul le texte après les numéros d'un pack est à vous : ses étiquettes. Les branches peuvent sélectionner des packs par ces étiquettes.
  Le mux id après le numéro d'un hôte est à vous aussi : AdHocAgent le donne une fois et ne le change jamais
  ([Le mux id d'un hôte](MANUAL.fr-FR.md#the-mux-id-of-a-host)).

![Deux colonnes. La colonne de gauche, intitulée « numéroté - identité », liste projet, hôte, connexion, acteur, état, branche et pack. Chacun a un petit badge de numéro. Une note indique que si vous renommez, déplacez ou réordonnez ces déclarations, rien ne change. Des flèches vont des badges vers ce dont le numéro est la clé. Ce sont l'octet d'un hôte sur un port multiplexé, les régions de code personnalisé dans les fichiers générés et l'ID sur le fil d'un pack. La colonne de droite, intitulée « positionnel - ordre », montre le pack PositionV2 avec les champs float lat et float lon. Une flèche va vers une bande d'octets du fil dans le même ordre : id, lat, lon. Avec les deux champs permutés, la bande indique id, lon, lat, marquée comme un autre pack sur le fil.](docs/img/dev-20-identity-vs-order.fr-FR.svg)

→ MANUAL : [Tables de numéros](MANUAL.fr-FR.md#numbers-tables) ·
[Identité dans une table, position dans un pack](MANUAL.fr-FR.md#identity-in-a-table-position-in-a-pack) ·
[Pièges des tables de numéros](MANUAL.fr-FR.md#pitfalls-of-the-numbers-tables)

<a id="evolution-a-new-generation-is-a-new-host"></a>
### Évolution : une nouvelle génération est un nouvel hôte

AdHoc ne modifie pas un pack sur place pour en faire une nouvelle version. Une génération déployée qui ne peut pas être mise à jour
est **figée**. La génération suivante est un nouvel hôte avec sa propre connexion, déclaré à côté de la génération figée. Un
multiplexeur place les deux sur un seul port.

Il n'y a ni champs de version, ni branches de version. La connexion, ou le premier octet sur un port partagé, indique à un
gestionnaire avec quelle génération il communique. Pour retirer une génération, supprimez-la. Cette approche convient à des pairs
que vous pouvez lister, pas à un écosystème ouvert.

![Deux colonnes dans une seule description. À gauche se trouve la génération figée : l'hôte VehicleLegacy avec le mux id 1, la connexion TelemetryLegacy et le pack PositionV2. Elle a un cadenas et la note « déployée, jamais modifiée - une modification ici atteint les appareils sur le terrain ». À droite se trouve la génération libre : l'hôte Vehicle avec le mux id 2, la connexion Telemetry et les packs Position et Alarm. Sa note est « libre de changer : ajouter des champs, changer des types, ajouter des états ». Les deux connexions aboutissent à l'hôte backend Fleet. Là, un port avec le multiplexeur FleetPort lit le premier octet de chaque socket et donne le socket à TelemetryLegacy ou à Telemetry. Un cadre en pointillés autour de la colonne figée porte l'étiquette « AdHocAgent .cs~ ne doit pas lister VehicleLegacy ».](docs/img/dev-21-generations.fr-FR.svg)

<details>
<summary>Plus d'illustrations</summary>

![Quelles modifications changent le fil, en deux colonnes. Au-dessus d'elles, une ligne indique : un pack sur le fil est l'ID sur le fil et les champs dans l'ordre de déclaration. La ligne indique aussi que les entités ont des numéros et que les champs ont des places. À gauche, en vert : le fil reste le même, et les anciens et les nouveaux pairs se comprennent toujours. Ces modifications sont : renommer un pack, un hôte, une connexion, un acteur ou un état dans l'IDE. Renommer un champ et garder son type et sa place. Réordonner les déclarations dans le fichier. Modifier un commentaire, qui n'atteint aucun hôte. Changer un attribut personnalisé, qui devient une constante dans le code. Ajouter un langage à un hôte. Déplacer un champ de type primitif au-delà d'une chaîne, ce qui laisse les deux séquences inchangées. À droite, en orange : le fil change, donc régénérez et déployez les deux extrémités ensemble. Ces modifications sont : ajouter ou supprimer un champ à n'importe quelle position. Changer le type, la plage ou l'encodage d'un champ. Permuter deux champs d'une même séquence, comme lat et lon. Chacune de ces trois modifications crée un autre pack. Changer la chaîne de transformation d'un pack : d'autres octets. Une branche commence à envoyer un pack, ou ne l'envoie plus : d'autres ID sur le fil. Changer une énumération ou un ensemble de constantes : d'autres valeurs. Changer les états ou les branches d'une connexion : un autre déroulement. Une bande bleue en bas : AdHocAgent .\FleetProtocol.cs~ liste chaque hôte qu'une modification atteint, avant que quoi que ce soit ne soit généré. À côté d'un cadenas : une génération figée ne doit pas être dans la liste.](docs/img/readme-edit-impact.fr-FR.svg)

</details>

→ Recette : [R2](#r2-versioning-without-version-fields) · MANUAL : [Faire évoluer un protocole](MANUAL.fr-FR.md#evolving-a-protocol) ·
[Ce qui change le fil et ce qui ne le change pas](MANUAL.fr-FR.md#what-changes-the-wire-and-what-does-not) ·
[Une nouvelle génération est un nouvel hôte](MANUAL.fr-FR.md#a-new-generation-is-a-new-host)

<a id="impact-report-which-hosts-an-edit-reaches"></a>
### Rapport d'impact : quels hôtes une modification atteint

`AdHocAgent .\MyProtocol.cs~` compare la description avec sa version précédente. Par défaut, la version précédente est celle que le
dernier déploiement a sauvegardée. La commande écrit une page HTML qui montre quels hôtes doivent être mis à jour, et pourquoi. Elle
trouve les renommages grâce aux tables de numéros et s'exécute sur votre machine, sans téléversement et sans UUID volatil.

La page contient aussi la même réponse sous forme d'une ligne de JSON. Ainsi, un pipeline peut faire échouer le build quand une
modification touche une génération figée :

![Déroulement de gauche à droite. Il y a deux cadres de description. Le premier est « actuelle : FleetProtocol.cs et ses imports ». Le second est « précédente : un fichier, un dossier ou le dossier .description de la sauvegarde de déploiement différente la plus récente ». Les deux vont dans un seul cadre : « AdHocAgent .cs~ : l'analyseur de la tâche .cs, local, rien n'est téléversé, aucun des deux fichiers n'est écrit, aucun UUID nécessaire ». Deux sorties en partent. Un cadre de console liste « have to be updated (3): Fleet, Vehicle, VehicleLegacy ». Un cadre de page « FleetProtocol.changes.html » a quatre vignettes intitulées update, new, removed, not reached, et des sections repliées. Une bande cachée se trouve en bas du cadre de page, avec l'étiquette « script id adhoc-impact : une ligne de JSON ». Une flèche va de cette bande vers un cadre « script CI : jq / ConvertFrom-Json - échec quand un hôte figé est dans update ou removed ».](docs/img/dev-21-impact-report.fr-FR.svg)

```shell
AdHocAgent ./FleetProtocol.cs~ > impact.log    # redirigé : pas de navigateur
grep -o '<script type="application/json" id="adhoc-impact">.*</script>' FleetProtocol.changes.html \
  | sed 's/<[^>]*>//g' > impact.json
jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json \
  || { echo "the frozen generation VehicleLegacy is reached"; exit 1; }
```

→ MANUAL : [Le rapport d'impact .cs~](MANUAL.fr-FR.md#the-cs-impact-report) ·
[Protéger une génération figée dans un pipeline](MANUAL.fr-FR.md#guarding-a-frozen-generation-in-a-pipeline)

<a id="reuse-extend-import-modify"></a>
### Réutilisation : étendre, importer, modifier

Une description peut utiliser une autre description comme base, sans la copier. La base peut être une bibliothèque partagée de
packs, le protocole d'un fournisseur ou le protocole public de votre propre service :

![Un projet bibliothèque et un projet qui l'étend. En bas se trouve interface Library dans Library.cs, la description de quelqu'un d'autre, dont les déclarations ne sont pas modifiées. Elle a les hôtes Server avec le numéro 0 et Client avec le numéro 1 et la connexion Link. Ses packs sont Hello id 0, Stamp id 1, Info id 2 et Trace marqué Zstd. Une épaisse flèche bleue monte, avec l'étiquette « extends : tout entre » (hôtes, connexions, packs, énumérations, avec leurs numéros et leurs ID sur le fil). Elle va vers interface MyProject : Library dans MyProject.cs, dessiné comme le vôtre. MyProject a un nouvel hôte Metrics avec le numéro 0 dans son propre projet et un nouveau pack Sample avec l'id 2. Il a aussi une nouvelle connexion ServerToMetrics de Server vers Metrics, et deux modificateurs. Les modificateurs sont TraceCut : Modify<Trace> avec hops supprimé, et TraceChain : Modify<Trace> avec Zstd(9). Des flèches en pointillés avec l'étiquette « Modify<> modifie sur place » vont des deux modificateurs vers la droite, jusqu'au projet composé tel qu'il est généré. Il a les hôtes Server, Client et Metrics, et les connexions Link et ServerToMetrics. Ses packs sont Hello 0, Stamp 1, Info 2 et Sample 2, les nouveaux en vert. Trace a seulement le champ origin, avec hops barré. Trace est compressé avec Zstd(9) pour chaque hôte, même pour Client et Server de Library. En dessous : les champs fusionnent, les attributs remplacent, et la couche la plus haute l'emporte. AdHocAgent consigne chaque remplacement, de Zstd à Zstd(9). Le long du bas se trouvent trois badges. « : Library » étend un projet entier. « _<X> » importe une connexion ou diffuse une énumération ou un ensemble de constantes. « Modify<T> » modifie un pack, une énumération, un ensemble de constantes ou un hôte importé.](docs/img/readme-reuse.fr-FR.svg)

| Mécanisme | Déclaré comme | Ce qu'il fait |
|:--|:--|:--|
| **étendre** un projet | `interface MyProject : Library` | intègre chaque hôte, connexion, multiplexeur, pack, énumération et ensemble de constantes de `Library` et des projets qu'il étend |
| **importer** une déclaration | `_<...>` dans la liste de base du projet | ajoute une connexion, ou diffuse une énumération ou un ensemble de constantes à chaque hôte |
| **modifier** une déclaration importée | `class M : Modify<Target> { }` | modifie les champs d'un pack et remplace ses attributs<br>supprime des membres d'une énumération ou d'un ensemble de constantes<br>ajoute des langages à un hôte<br>ajoute des acteurs et des états à une connexion |

Les hôtes et les packs importés gardent leurs numéros et leurs ID sur le fil. Votre projet numérote ses propres hôtes à partir de 0, et vos
packs prennent le plus petit ID sur le fil libre au-dessus des packs importés qu'ils rencontrent. Le service
générateur d'AdHoc lui-même étend [`AdhocProtocol.cs`](AdhocProtocol.cs) de cette façon.

→ MANUAL : [Réutiliser des descriptions](MANUAL.fr-FR.md#reusing-descriptions) · [Étendre un projet](MANUAL.fr-FR.md#extending-a-project) ·
[Modifier des déclarations importées : `Modify<>`](MANUAL.fr-FR.md#modifying-imported-declarations-modify)

<a id="adhocagent-one-command-line-tool-for-every-task"></a>
### AdHocAgent : un seul outil en ligne de commande pour chaque tâche

![Le premier argument d'AdHocAgent sélectionne la tâche. À gauche, une colonne de terminal montre six lignes de commande, chacune avec une flèche vers son résultat. AdHocAgent sans argument affiche l'aide et écrit le modèle MyProtocolDescription.cs. AdHocAgent suivi de votre UUID volatil stocke PersonalVolatileUUID dans AdHocAgent.toml. AdHocAgent .\MyProtocol.cs, dessiné en bleu, vérifie la description localement et la téléverse, puis le code va dans le dossier de réception et il est déployé. AdHocAgent .\MyProtocol.cs~ écrit le rapport d'impact MyProtocol.changes.html et du JSON pour les scripts. AdHocAgent .\MyProtocol.md déploie de nouveau le dossier de réception après que vous avez modifié les routes. AdHocAgent .\MyProtocol.cs? démarre l'AdHoc Observer, des diagrammes interactifs sur localhost:4321. Chaque résultat sauf celui de .cs a un badge vert « local ». Une limite en pointillés sépare « votre machine » de « réseau ». Les seules lignes qui la traversent relient le résultat de .cs à un cadre jaune : le générateur, un service cloud. La description sort, et le code généré revient. Seule la tâche .cs traverse cette ligne, après la vérification locale. Une note en bas : AdHocAgent MyProtocol.cs accepte le nom de fichier avec ou sans son dossier. AdHocAgent reconnaît un UUID à sa forme, et il signale un fichier manquant. Une petite note : ADHOC_PARSE_ONLY=1 en CI vérifie une pull request sans téléversement.](docs/img/readme-agent-tasks.fr-FR.svg)

| Commande | Tâche | Ce qui quitte votre machine |
|:--|:--|:--|
| `AdHocAgent` | afficher l'aide et écrire le modèle `MyProtocolDescription.cs` | - |
| `AdHocAgent <your-volatile-uuid>` | stocker votre UUID volatil personnel dans `AdHocAgent.toml` | - |
| `AdHocAgent .\MyProtocol.cs` | vérifier la description, la téléverser, recevoir le code généré, le déployer | **la description**, après qu'elle a passé la vérification locale |
| `AdHocAgent .\MyProtocol.cs~` | le [rapport d'impact](#impact-report-which-hosts-an-edit-reaches) | - |
| `AdHocAgent .\MyProtocol.md` | déployer de nouveau le code reçu, après que vous avez modifié les routes | - |
| `AdHocAgent .\MyProtocol.cs?` | l'[AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | - |

Dans un pipeline, `ADHOC_PARSE_ONLY=1` valide une description et ne la téléverse pas. `NO_COLOR` retire les couleurs de la sortie.

→ Plus haut : [Prise en main](#getting-started) · MANUAL : [AdHocAgent](MANUAL.fr-FR.md#adhocagent) ·
[Exécuter AdHocAgent dans un pipeline](MANUAL.fr-FR.md#running-adhocagent-in-a-pipeline) · [UUID](MANUAL.fr-FR.md#uuid)

<a id="deployment-routes-smart-merge-backups"></a>
### Déploiement : routes, fusion intelligente, sauvegardes

Après chaque génération, AdHocAgent déploie le code reçu comme l'indique le fichier d'instructions de déploiement. AdHocAgent écrit
ce fichier Markdown une seule fois, puis vous le modifiez :

- Placez une route à la fin de la ligne de chaque hôte.
- Placez `⛔` sur les hôtes que vous n'utilisez pas.

Votre code se trouve dans des **points d'injection** des fichiers générés, et la **fusion intelligente** déplace votre code dans
chaque nouvelle version. Si une région disparaît, le déploiement s'arrête avant d'écrire quoi que ce soit. Avant qu'un déploiement
écrase ou supprime un fichier, AdHocAgent en fait une sauvegarde, avec des scripts de restauration.

![La boucle de régénération, dans le sens des aiguilles d'une montre, en cinq stations numérotées. 1 : modifier MyProtocol.cs, votre description. 2 : AdHocAgent .\MyProtocol.cs~ montre localement quels hôtes la modification atteint. 3 : AdHocAgent .\MyProtocol.cs vérifie et téléverse, et le générateur génère. 4 : déploiement : routes de MyProtocol.md, étapes de traitement comme les formateurs, fusion intelligente dans vos fichiers, sauvegarde et scripts de restauration. 5 : construire et exécuter votre projet (gen, lib et votre code), puis revenir à la modification. Au milieu de la boucle se trouve un point d'injection d'un fichier généré. Il montre #region> Actor, votre code, et #endregion> suivi du numéro de l'entité Āÿÿ et de .Actor. Son étiquette indique que le numéro de l'entité est la clé, donc le point d'injection survit à la régénération et aux renommages. Un bloc généré modifié est gardé, avec une note todo si le générateur l'a changé. Une ligne en pointillés va du point d'injection à l'étape de fusion intelligente. Une bulle rouge sous la station de déploiement : une région avec votre code a disparu du nouveau fichier. Le déploiement s'arrête avant d'écrire et demande Remove it and go on? (y/N). Une bulle violette est reliée à l'étape de sauvegarde : le dossier de sauvegarde MyProtocol_5 avec restore.bat, restore.ps1, restore.sh et .description, la description source. Une légende des couleurs : le vôtre, vérification locale, générateur, déploiement, sauvegarde, invite d'arrêt.](docs/img/readme-regenerate-loop.fr-FR.svg)

> [!WARNING]
> Dirigez chaque hôte vers un dossier qui ne contient que du code généré, par exemple un dossier `protocol` à côté de vos sources.
> Ne dirigez jamais un hôte vers la racine d'un projet. Un dossier de destination appartient au générateur. Si ce déploiement
> n'écrit pas un fichier qu'un déploiement précédent a écrit dans ce dossier, AdHocAgent en fait une sauvegarde et le supprime. Au
> premier déploiement, cela s'applique à chaque fichier du dossier.

<details>
<summary>Comment la fusion intelligente traite chaque bloc d'un point d'injection</summary>

![Un point d'injection au cours d'un déploiement, en trois colonnes : la version reçue, votre fichier avant, votre fichier après. Un bloc généré non modifié est remplacé par la nouvelle version du générateur. Un bloc que vous avez modifié est gardé, avec une marque de crayon dans sa balise. Il reçoit aussi une note todo avec la nouvelle version du générateur. Un bloc que vous avez supprimé revient après votre dernier bloc. Un bloc que le générateur a abandonné et qui contient votre code reste, mis en commentaire, sous une note todo. Vos propres lignes entre les blocs passent sans changement. En dessous : une région dont l'ID a disparu du fichier reçu mène à l'invite de code orphelin Remove it and go on? (y/N).](docs/img/dev-25-smart-merge.fr-FR.svg)

</details>

→ MANUAL : [Déploiement et fusion intelligente](MANUAL.fr-FR.md#deployment-and-smart-merge) · [Fusion intelligente](MANUAL.fr-FR.md#smart-merge) ·
[Points d'injection](MANUAL.fr-FR.md#injection-points) · [Sauvegardes automatiques et restauration](MANUAL.fr-FR.md#automated-backups-and-restoration)

<a id="adhoc-observer-the-description-as-live-diagrams"></a>
### AdHoc Observer : la description sous forme de diagrammes vivants

`AdHocAgent .\MyProtocol.cs?` dessine la description sous forme de diagrammes interactifs dans votre navigateur, à l'adresse
`http://localhost:4321/`. Les diagrammes montrent :

- les hôtes et les connexions entre eux,
- les champs de chaque pack,
- la machine à états de chaque connexion.

Le diagramme suit vos modifications, ouvre votre IDE sur une déclaration et garde sa disposition quand vous renommez des entités.
L'Observer s'exécute sur votre machine : il ne téléverse rien et n'a besoin d'aucun UUID volatil. Le guide complet est
[OBSERVER.md](OBSERVER.md).

![L'AdHoc Observer au travail. À gauche se trouvent le fichier de description MyProtocol.cs avec ses imports, et la commande AdHocAgent .\MyProtocol.cs? avec trois badges verts : local, rien de téléversé, pas d'UUID. En dessous, une note : le navigateur reçoit le modèle analysé, le même pack Project que celui que reçoit le générateur. Une double flèche bleue avec l'étiquette « WebSocket - packs AdHoc » relie la commande à une fenêtre de navigateur sur localhost:4321. Une flèche orange du fichier vers le navigateur indique « enregistrer → redessiner », et une flèche bleue de retour vers le fichier indique « ouvrir dans votre IDE ». Dans la fenêtre se trouve une barre latérale avec un champ de recherche, une arborescence repliable d'hôtes, de packs et de connexions, et un bouton Save Diagram. Un canevas montre les hôtes Vehicle et VehicleLegacy, générés en C#, et Fleet, généré en Java, sous forme de cadres qui listent leurs packs. Les connexions Telemetry et TelemetryLegacy les relient. Une fenêtre contextuelle « clic droit sur une connexion : sa machine à états » montre l'état Start avec une boucle étiquetée « l: Position, Alarm ». Une fenêtre contextuelle « clic gauche sur un pack : ses champs » liste Position: double lat, double lon, float speed. Il y a aussi un autocollant jaune, « double-cliquez sur l'arrière-plan ». Trois bulles se trouvent en dessous. Première : enregistrez le fichier, et le diagramme suit. La page demande, AdHocAgent relit les fichiers, et la page montre les erreurs d'analyse. Deuxième : allez à la source. Votre IDE s'ouvre à la ligne et au caractère, définis par show_code_exe et show_code_args. Troisième, avec une icône de dossier : le dossier de sortie garde la disposition et les autocollants, indexés par les numéros des entités, donc les renommages gardent la disposition.](docs/img/readme-observer.fr-FR.svg)

<details>
<summary>Une capture d'écran de l'AdHoc Observer</summary>

![Capture d'écran de l'AdHoc Observer dans un navigateur sur localhost:4321. Elle montre une description minimale : les hôtes Server, généré en TypeScript, et Client, généré en Java, dessinés comme des cadres reliés par leur connexion, nommée Channel. Chaque hôte liste les packs PacketToClient, PacketToServer et SharedPack. Des flèches montrent si l'hôte envoie le pack, le reçoit ou les deux, annotées « transmittable », « receivable » et « transmittable and receivable ». Un volet à droite liste les packs.](https://github.com/AdHoc-Protocol/AdHoc-protocol/assets/29354319/acc420a1-b2bf-4579-9ee6-5336ad155d4f)

</details>

<a id="roles-and-rights-who-may-use-a-pack-an-actor-an-rpc"></a>
### Rôles et droits : qui peut utiliser un pack, un acteur, un RPC

Une famille de rôles est une énumération `[Role]` :

- `Editor = Viewer` est supérieur à `Viewer`.
- `Auditor = Viewer - Editor` n'est jamais accordé en même temps qu'`Editor`.
- `Writers = Editor | Admin` est un ensemble nommé.

Vous écrivez les droits à deux endroits :

- sur les rôles : `[Can<Pack Set>]`,
- sur ce que les droits protègent : `[Role(Staff.Editor)]` sur un pack, un Pack Set, un acteur ou une méthode RPC.

AdHocAgent écrit la matrice des droits dans les tables de numéros. Le code généré vérifie un pack avec un seul AND, avant que le pack
soit analysé et avant qu'il soit envoyé. Chaque refus va au gestionnaire d'échec :

- Un pack reçu que les rôles n'autorisent pas réinitialise la connexion.
- Un envoi que les rôles n'autorisent pas n'a pas lieu, et `send` renvoie false.

Une description qui étend une autre description modifie les rôles avec `[Modify<Staff>]`. Chaque hôte peut remplacer n'importe
quelle vérification dans un point d'injection.

→ Recette : [R23](#r23-roles-and-rights-who-may-use-what-on-one-host) · MANUAL : [Rôles et droits](MANUAL.fr-FR.md#roles-and-rights)

<a id="network-configurations-every-way-in-chosen-per-connection"></a>
### Configurations réseau : chaque voie d'accès, choisie par connexion

Une connexion peut fonctionner sur :

- **Transports :** TCP, WebSocket et UDP.
- **Chiffrement :**
  - TLS 1.3 côté client et côté serveur,
  - Noise NK, IK, XX et KK, avec la clé prouvée du pair,
  - un pack scellé et signé indépendamment.

  TLS, les trames WebSocket et Noise travaillent sur place dans le tampon du socket, sans copie des données.
- **Multiplex** sous n'importe lequel d'entre eux.

Utilisez TLS pour un côté qui ne vous appartient pas, où une autorité de certification confirme le serveur. Utilisez Noise quand les
deux extrémités vous appartiennent et que la clé est distribuée avec le client. Noise n'a besoin d'aucun certificat, et il n'y a rien
à convenir au démarrage de la connexion.

Un serveur fait le choix pour chaque connexion, selon l'adresse d'où vient la connexion. Ainsi, un seul port sert des clients directs
avec TLS et aussi un CDN qui a terminé TLS lui-même. [R24](#r24-one-server-reached-through-cloudflare-and-directly) montre les trois
lignes. Ces configurations sont les mêmes dans chaque langage et sur le fil, et un hôte qui ne chiffre pas ne paie rien pour le
chiffrement.

→ Recette : [R24](#r24-one-server-reached-through-cloudflare-and-directly) ·
MANUAL : [Configurations réseau](MANUAL.fr-FR.md#network-configurations)

<a id="when-adhoc-is-not-the-right-tool"></a>
## Quand AdHoc n'est pas le bon outil

AdHoc est fait pour des systèmes dont les pairs sont connus. Vous déployez ces pairs et pouvez les lister, et le coût de chaque octet
et de chaque tampon est important pour vous. Pour d'autres systèmes, une conception simple de requête/réponse en texte est souvent
le meilleur choix. Si vous le savez tôt, vous gagnez du temps.

![Où AdHoc convient, sous forme de deux cartes côte à côte. La carte de gauche est « AdHoc convient », avec une coche. Ses éléments : des pairs que vous déployez et pouvez lister (services, appareils, applications, consoles). Des débits de messages élevés, où les octets et le CPU sont importants. Des charges utiles volumineuses ou en direct (fichiers, médias, flux). Des conversations avec des phases, avec des envois spontanés des deux côtés. Des niveaux intermédiaires qui ne doivent pas lire les données, mais les acheminer ou les stocker sans le schéma. Un seul protocole dans plusieurs langages (C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart, Python). La carte de droite est « la requête/réponse en texte convient mieux », avec une icône de page. Ses éléments : des API publiques ouvertes, avec des clients que vous ne rencontrerez jamais. Des pairs qui changent indépendamment, pour toujours, sans limite sur leurs générations. Un trafic que des personnes lisent à l'œil, ou que des intermédiaires génériques analysent. Des appels rares et petits, où les octets ne sont pas importants. Une bande sous les deux cartes : AdHoc garde les générations comme des hôtes séparés. C'est correct pour une population connue de pairs, mais pas pour un écosystème sans limites.](docs/img/readme-fit.fr-FR.svg)

<a id="where-adhoc-does-not-fit"></a>
### Où AdHoc ne convient pas

- **Écosystèmes ouverts.** AdHoc ne modifie pas un pack sur place : si vous ajoutez un champ à n'importe quelle position, vous
  obtenez un pack différent. AdHoc garde une génération figée comme un hôte séparé. Cela fonctionne pour des appareils que vous avez
  expédiés et pour des clients que vous contrôlez. Cela ne fonctionne pas pour une API publique avec des clients que vous ne
  rencontrerez jamais et sans limite sur leurs générations.
- **Trafic lu à l'œil.** Sur le fil, un pack est son ID et ses champs par position, sans noms, sans étiquettes et sans longueur devant
  lui. Sans la description, un paquet capturé n'a aucun sens, et un proxy générique ne peut pas l'examiner.
- **Appels rares et petits.** Certains systèmes ne font que quelques petits appels par minute. Pour eux, la réduction en octets, en
  mémoire et en temps d'analyse est trop faible pour rentabiliser une description, un générateur et du code généré.

<a id="limits-of-adhoc-today"></a>
### Limites actuelles d'AdHoc

| Limite | Ce que cela signifie pour vous |
|:--|:--|
| **TypeScript ne fait qu'appeler** | Un hôte TypeScript (par exemple, un tableau de bord dans un navigateur) n'a ni côté serveur ni transport UDP, donc il ouvre toujours la connexion.<br>Les autres langages ont des ports d'écoute et UDP (Dart n'a UDP que sur `dart:io`). |
| **Le générateur est un service cloud** | Pour générer du code, vous avez besoin d'une connexion réseau et d'un UUID volatil personnel.<br>Ces opérations s'exécutent sur votre ordinateur : la vérification d'une description (`ADHOC_PARSE_ONLY=1`), le rapport d'impact et le redéploiement.<br>Sur demande, le même générateur est aussi disponible sous forme d'un appareil de votre propre réseau. |
| **L'ordre des champs est le format sur le fil** | Si vous changez l'ordre de deux champs du même type, ou si vous ajoutez un champ, le protocole change. Vous devez alors régénérer les deux extrémités du pack et les déployer ensemble. |
| **`[ChaCha20]` masque, il n'authentifie pas** | Si un texte chiffré est modifié, le récepteur ne le détecte pas.<br>Le transport chiffré authentifie chaque enregistrement, mais séparément sur chaque connexion physique. Ainsi, un chiffrement de bout en bout à travers un relais empêche le relais de lire les données, mais pas de les modifier.<br>Pour l'intégrité, écrivez `[Noise]` sur la connexion, ou sur la connexion virtuelle pour un tunnel à travers un relais. Votre propre étage MAC fonctionne aussi. |
| **La remise garantie a un coût** | L'expéditeur garde une copie de chaque pack garanti jusqu'à ce que le récepteur confirme ce pack : en mémoire, puis sur disque, avec une limite de 100 MB par défaut.<br>La garantie ne dure que tant que dure la session de l'expéditeur. Si un expéditeur plante et perd son journal, le récepteur doit se resynchroniser. |
| **Les gestionnaires ne doivent pas bloquer** | Vos gestionnaires s'exécutent sur la boucle de réception et la boucle d'émission. Un gestionnaire qui bloque arrête toute sa direction, et aussi les autres connexions qui partagent ses threads. Confiez les travaux longs à un autre thread. |
| **Les relais ne lisent jamais** | Un relais généré transfère des octets qu'il ne peut pas lire. Un hôte intermédiaire qui doit mesurer, filtrer ou transcoder un contenu doit consommer le flux avec votre code. AdHoc ne génère pas un tel hôte. |
| **Pas d'étages intégrés sans système d'exploitation** | `[Zstd]`, `[ChaCha20]`, `[Envelope]` et `[Noise]` utilisent une bibliothèque native que la bibliothèque d'exécution charge via le système d'exploitation. Un hôte sur un microcontrôleur sans système d'exploitation ne peut pas les utiliser.<br>Sur un tel hôte, votre code fournit le transport. En Rust et en C++, il fournit aussi l'allocateur de mémoire. Une horloge n'est nécessaire que pour les délais d'expiration et les échéances. |

Pour les avantages et les inconvénients des packs binaires et des charges utiles en texte, voir
[Pourquoi un protocole binaire et non HTTP](#why-a-binary-protocol-not-http).

→ MANUAL : [Quand des générations séparées conviennent](MANUAL.fr-FR.md#when-separate-generations-fit) ·
[Langages cibles d'AdHoc](MANUAL.fr-FR.md#target-languages-of-adhoc) · [Connexions UDP](MANUAL.fr-FR.md#udp-connections) ·
[L'ordre des champs fait partie du format sur le fil](MANUAL.fr-FR.md#the-order-of-fields-is-part-of-the-wire-format) ·
[Étages intégrés - Zstd, ChaCha20, Envelope et Noise](MANUAL.fr-FR.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[Remise garantie](MANUAL.fr-FR.md#guaranteed-delivery) ·
[Threads : la boucle de réception et la boucle d'émission](MANUAL.fr-FR.md#threads-the-receive-loop-and-the-transmit-loop) ·
[Choisir ce que fait le niveau intermédiaire](MANUAL.fr-FR.md#choosing-what-the-middle-tier-does)

<a id="learn-more"></a>
## En savoir plus

<a id="manualmd-part-by-part"></a>
### MANUAL.md, partie par partie

[MANUAL.md](MANUAL.fr-FR.md) est le manuel complet du développeur. Il explique :

- comment écrire une description,
- ce que le générateur en fait,
- comment le code généré fonctionne à l'exécution.

Il utilise le même modèle et le même pipeline que cette page.

![Une carte de MANUAL.md. En haut se trouve le pipeline, sous forme de six cadres de gauche à droite : description, AdHocAgent, générateur, code par hôte, déploiement, exécution. Chaque cadre porte les numéros des chapitres qui l'expliquent. Description : 2 et 22. AdHocAgent : 23. Générateur : 1 et 23. Code par hôte : 9. Déploiement : 24. Exécution : 1, 12 et 26. En dessous se trouve le modèle, sous forme d'une pile de bandes, du projet jusqu'aux octets. Chaque bande porte ses chapitres. Projet : 2 fichier de description, 19 tables de numéros, 20 évolution, 21 réutilisation. Hôte : 9 hôtes, langages. Connexion : 10 connexions, 13 sessions et UDP, 17 connexions virtuelles, 18 multiplexage. Acteur, état, branche : 11 acteurs, états, branches, 12 catégories d'acteurs, 25 rôles et droits. Pack : 3 packs, 7 construction de packs, 8 Pack Sets, 16 trims. Champ : 4 champs et types, 5 constantes et énumérations. Octets : 6 valeurs en octets, 14 flux, 15 chaînes de transformation, 27 chiffrement. À droite se trouve un panneau « commencez ici ». Il montre 1 Fonctionnement d'AdHoc et une flèche vers Prise en main, un guide séparé, puis vers la partie dont vous avez besoin. Comme référence, il montre 22 Attributs (le catalogue), 1 Glossaire des termes AdHoc et 23 chaque option d'AdHocAgent.](docs/img/readme-manual-map.fr-FR.svg)

| Partie | Chapitres | À lire pour |
|:--|:--|:--|
| **I. Orientation** | [Fonctionnement d'AdHoc](MANUAL.fr-FR.md#how-adhoc-works) · [Prise en main](GETTING_STARTED.fr-FR.md) · [Le fichier de description](MANUAL.fr-FR.md#the-description-file) | le pipeline, le modèle, l'exécution avec un seul tampon par direction, la première exécution, un [glossaire](MANUAL.fr-FR.md#glossary-of-adhoc-terms) |
| **II. Données** | [Packs](MANUAL.fr-FR.md#packs) · [Champs et types](MANUAL.fr-FR.md#fields-and-types) · [Constantes et énumérations](MANUAL.fr-FR.md#constants-and-enums) · [Comment les valeurs deviennent des octets](MANUAL.fr-FR.md#how-values-become-bytes) | ce qu'un pack peut transporter, et les octets exacts sur le fil |
| **III. Composer les données** | [Construire des packs à partir de packs](MANUAL.fr-FR.md#building-packs-from-packs) · [Pack Sets](MANUAL.fr-FR.md#pack-sets) | champs partagés, en-têtes, sélection des packs par nom, par étiquette et par portée |
| **IV. Hôtes** | [Hôtes, langages, code généré](MANUAL.fr-FR.md#hosts-languages-generated-code) | langages, et objets générés ou vos propres structures |
| **V. Conversations** | [Connexions](MANUAL.fr-FR.md#connections) · [Acteurs, états, branches](MANUAL.fr-FR.md#actors-states-branches) · [Catégories d'acteurs et l'acteur à l'exécution](MANUAL.fr-FR.md#actor-kinds-and-the-actor-at-runtime) | machines à états, RPC, minuteurs, groupes, threads |
| **VI. Remise et transport** | [Sessions, remise garantie, UDP](MANUAL.fr-FR.md#sessions-guaranteed-delivery-udp) · [Flux](MANUAL.fr-FR.md#streams) · [Chaînes de transformation](MANUAL.fr-FR.md#transform-chains) · [Trims](MANUAL.fr-FR.md#trims) · [Connexions virtuelles et relais](MANUAL.fr-FR.md#virtual-connections-and-relays) · [Multiplexage](MANUAL.fr-FR.md#multiplexing) | remise malgré la perte de sockets, charges utiles de toute taille, compression et chiffrement, magasins, relais, ports partagés |
| **VII. Identité, évolution, réutilisation** | [Tables de numéros](MANUAL.fr-FR.md#numbers-tables) · [Faire évoluer un protocole](MANUAL.fr-FR.md#evolving-a-protocol) · [Réutiliser des descriptions](MANUAL.fr-FR.md#reusing-descriptions) | identités, générations, rapport d'impact, extension de projets |
| **VIII. Référence et outils** | [Attributs](MANUAL.fr-FR.md#attributes) · [AdHocAgent](MANUAL.fr-FR.md#adhocagent) · [Déploiement et fusion intelligente](MANUAL.fr-FR.md#deployment-and-smart-merge) | chaque attribut, chaque commande et option, déploiement |
| **IX. Contrôle d'accès** | [Rôles et droits](MANUAL.fr-FR.md#roles-and-rights) | rôles, leurs droits, modificateurs, matrice des droits, vérifications générées |
| **X. Réseau** | [Configurations réseau](MANUAL.fr-FR.md#network-configurations) · [Chiffrement et authentification](MANUAL.fr-FR.md#encryption-and-authentication) | transports, établissement de la connexion, chiffrement et authentification |

**AI.md, pour les assistants IA.** [AI.md](AI.md) contient les faits de MANUAL.md sous une forme compacte pour les modèles d'IA.
Si vous utilisez un assistant IA avec AdHoc, demandez-lui de lire AI.md. Son index permet à l'assistant de lire seulement les
sections dont il a besoin.

<a id="code-releases-and-forums"></a>
### Code, versions publiées et forums

- [`AdhocProtocol.cs`](AdhocProtocol.cs) : le protocole d'AdHoc lui-même, sous forme de description AdHoc. Il contient la
  connexion d'AdHocAgent au générateur et les autres connexions d'AdHocAgent. C'est une description réelle et complète que vous
  pouvez lire.
- [`src/Meta.cs`](src/Meta.cs) : le vocabulaire d'une description. Il contient toutes les interfaces et tous les attributs que
  vous pouvez utiliser.
- [Versions publiées](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases) : les téléchargements d'AdHocAgent.
- [Discussion Sign-Up](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up) : obtenez ici votre UUID volatil
  personnel.
- [Convertisseurs vers le protocole AdHoc](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol) : ils convertissent
  des schémas d'autres langages en descriptions AdHoc. La liste complète se trouve
  [dans Prise en main](#start-from-a-schema-you-already-have).
- Forums pour les questions et les idées : [AdHocAgent et général](https://github.com/AdHoc-Protocol/AdHoc-protocol/discussions) ·
  [Générateur TypeScript](https://github.com/AdHoc-Protocol/InTS/discussions) · [Générateur Java](https://github.com/AdHoc-Protocol/InJAVA/discussions) ·
  [Générateur C#](https://github.com/AdHoc-Protocol/InCS/discussions)
