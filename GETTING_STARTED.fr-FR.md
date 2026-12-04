[English](GETTING_STARTED.md) | [简体中文](GETTING_STARTED.zh-CN.md) | [日本語](GETTING_STARTED.ja-JP.md) | [한국어](GETTING_STARTED.ko-KR.md) | [Deutsch](GETTING_STARTED.de-DE.md) | Français | [Español](GETTING_STARTED.es-ES.md) | [Italiano](GETTING_STARTED.it-IT.md) · [README](README.fr-FR.md) · [Manuel](MANUAL.fr-FR.md)

<a id="getting-started-with-adhoc"></a>
# Prise en main d'AdHoc

*Pipeline : **description → AdHocAgent → générateur → dossier de réception → déploiement**. Ce guide montre le premier passage par chaque étape.*

Ce guide commence avec un dossier vide et se termine avec du code généré dans votre propre projet. Vous effectuez ces tâches :

- installer les outils,
- obtenir l'accès au générateur,
- obtenir le modèle,
- composer votre protocole,
- générer le code,
- déployer le code.

Chaque étape renvoie au chapitre qui donne toutes les informations.

![Les étapes de ce guide que vous exécutez ou effectuez, dessinées en U, avec les mêmes numéros que dans le texte. La rangée du haut va de gauche à droite. Étape 2 : vous exécutez AdHocAgent suivi de votre UUID volatil, et AdHocAgent conserve l'UUID sous le nom PersonalVolatileUUID dans AdHocAgent.toml, près de l'exécutable. Étape 4 : dans le dossier de votre projet de description, vous exécutez AdHocAgent sans arguments. Il y écrit le modèle MyProtocolDescription.cs, mais jamais par-dessus un fichier de ce nom. Étape 5 : vous composez votre protocole quand vous modifiez ce fichier dans votre IDE. Vous ajoutez des packs et leurs champs, des hôtes et leurs langages, des connexions, des états et des branches, et l'IDE vérifie le C# pendant que vous tapez. Une flèche descend le long du côté droit vers la rangée du bas, qui va de droite à gauche. Étape 6 : vous exécutez AdHocAgent MyProtocolDescription.cs, avec ou sans le dossier du fichier. AdHocAgent ajoute les tables de numéros à la description et remplit le dossier de réception MyProtocolDescription avec .description et les dossiers des hôtes sous InCS, InJAVA et InTS. Ensuite, il écrit MyProtocolDescription.md et s'arrête. Une note sous cette étape indique qu'AdHocAgent reconnaît un UUID à sa forme et considère tous les autres arguments comme des fichiers. Si un fichier manque, AdHocAgent vous le signale. Étape 7 : dans le fichier .md, vous ajoutez une route vers /D:/Projects/server/protocol/ et la marque d'interdiction pour les hôtes que vous n'utilisez pas. Ensuite, la commande AdHocAgent MyProtocolDescription.md copie gen, lib et LICENSE-GRANT.md de l'hôte dans D:/Projects/server/protocol, un dossier réservé au code généré.](docs/img/dev-02-first-run.fr-FR.svg)

<a id="what-you-need-for-adhoc"></a>
## Ce qu'il faut pour AdHoc

| Quoi                          | Pourquoi                                                                               | Où                                                                                                                                                                 |
|:------------------------------|:---------------------------------------------------------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| .NET 10                       | AdHocAgent s'exécute sur .NET 10. Le SDK construit aussi votre projet de description.  | installez le SDK .NET 10                                                                                                                                           |
| un IDE C#                     | Il vérifie la description pendant que vous tapez : syntaxe, types, références au vocabulaire AdHoc. | [Rider](https://www.jetbrains.com/rider/), [Visual Studio Code](https://code.visualstudio.com/), [Visual Studio](https://visualstudio.microsoft.com/vs/community/) |
| AdHocAgent                    | l'utilitaire en ligne de commande qui vérifie, téléverse, reçoit et déploie            | [versions publiées](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)                                                                                     |
| `Meta.cs` ou `AdHocAgent.dll` | le vocabulaire AdHoc pour votre IDE (`Host`, `Connects<L, R>`, les attributs)          | [`Meta.cs`](https://github.com/AdHoc-Protocol/AdHoc-protocol/blob/main/src/Meta.cs), ou l'`AdHocAgent.dll` de la version publiée                                   |
| un UUID volatil personnel     | Il donne à AdHocAgent l'accès au générateur, qui est un service cloud.                 | l'inscription ci-dessous                                                                                                                                           |

> [!NOTE]
> Sur demande, le même générateur est aussi disponible sous la forme d'un appareil de votre propre réseau. Avec cet appareil, vos
> descriptions et le code généré restent dans votre réseau. Pour demander l'appareil, ouvrez une issue dans le dépôt privé que
> vous obtenez à l'[étape 2](#step-2-get-your-personal-volatile-uuid).

<a id="step-1-install-net-and-adhocagent"></a>
## Étape 1 : installer .NET et AdHocAgent

1. Installez le SDK .NET 10.
2. Obtenez AdHocAgent. Utilisez l'une de ces trois méthodes :
   
   - installez-le avec une seule commande,
   - téléchargez un build prêt à l'emploi,
   - construisez-le vous-même.
   
   **Installer avec une seule commande.** Sous Linux et macOS, exécutez :
   
   ```shell
   curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash
   ```
   
   Sous Windows, exécutez dans PowerShell :
   
   ```powershell
   irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex
   ```
   
   Le script effectue ces étapes :
   
   - Il sélectionne le build pour votre système et votre processeur dans la dernière version publiée.
   - Il vérifie le build par rapport au fichier `SHA256SUMS.txt` de la version publiée.
   - Il ajoute la commande `AdHocAgent` à votre PATH.
   
   Sous Linux et macOS, l'agent va dans `~/.local/share/adhoc-agent`, et la commande va dans `~/.local/bin`. Sous Windows, les
   deux vont dans `%LOCALAPPDATA%\Programs\AdHocAgent`. Pour mettre à jour AdHocAgent, exécutez de nouveau la même commande.
   
   AdHocAgent conserve son fichier de configuration, `AdHocAgent.toml`, près de son exécutable. Le fichier apparaît quand
   AdHocAgent stocke votre UUID volatil personnel. Une mise à jour ne modifie pas ce fichier, donc votre UUID volatil est conservé.
   
   Pour modifier le comportement du script, définissez ces variables d'environnement avant de l'exécuter :
   
   | Variable                 | Ce qu'elle modifie                                                  |
   |:-------------------------|:--------------------------------------------------------------------|
   | `ADHOC_VERSION`          | la version publiée à installer, par exemple `v1.2.3` (par défaut, la dernière version publiée) |
   | `ADHOC_INSTALL_DIR`      | le dossier de l'agent                                               |
   | `ADHOC_BIN_DIR`          | Linux et macOS : le dossier de la commande `AdHocAgent`             |
   | `ADHOC_DOWNLOAD_URL`     | un miroir qui contient les fichiers de la version publiée           |
   | `ADHOC_NO_MODIFY_PATH=1` | Windows : PATH n'est pas modifié                                    |
   
   **Télécharger un build prêt à l'emploi.** La [page des versions publiées](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)
   propose la dernière version sous forme d'archive pour chaque système et processeur : `AdHocAgent-<win|linux|osx>-<x64|arm64>.zip`,
   avec le fichier `SHA256SUMS.txt` à côté des archives. Décompressez l'archive dans un dossier séparé, et exécutez `AdHocAgent`
   depuis ce dossier.
   
   **Le construire vous-même.** Le dépôt contient tout ce dont le build a besoin. Exécutez :
   
   ```shell
   git clone https://github.com/AdHoc-Protocol/AdHoc-protocol
   cd AdHoc-protocol
   dotnet publish AdHocAgent.csproj -c Release --use-current-runtime --self-contained false -o publish
   ```
   
   Le build place l'agent dans le dossier `publish`. À chaque étiquette de version, le workflow du dépôt effectue le même build pour
   chaque système et place les résultats sur la page des versions publiées.
3. Si vous n'avez pas d'IDE C#, installez-en un.

<a id="step-2-get-your-personal-volatile-uuid"></a>
## Étape 2 : obtenir votre UUID volatil personnel

Le générateur s'exécute sur un serveur. AdHocAgent vous identifie auprès de ce serveur avec un UUID volatil personnel au lieu
d'un identifiant et d'un mot de passe. Un UUID volatil ne demande aucune authentification interactive, donc AdHocAgent peut aussi
s'exécuter dans un pipeline de build où personne n'est présent.

1. Authentifiez-vous sur GitHub.
2. Publiez un message dans la [discussion Sign-Up](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up).
3. Attendez 2 à 3 minutes.

   Votre message disparaît, et une invitation à votre dépôt privé de l'organisation AdHoc-Protocol arrive à l'adresse e-mail de
   votre compte GitHub.
4. Acceptez l'invitation.

   Le dépôt s'ouvre et affiche votre UUID volatil.
5. Exécutez AdHocAgent une seule fois avec l'UUID volatil :
   
   ```shell
   AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f
   ```

AdHocAgent stocke l'UUID sous le nom `PersonalVolatileUUID` dans `AdHocAgent.toml`. L'UUID est *volatil* : le serveur peut le
remplacer pendant une génération, et AdHocAgent enregistre alors le nouvel UUID dans le même fichier. Conservez ce fichier. Si le
serveur n'accepte pas un UUID volatil, voir [AdHocAgent](MANUAL.fr-FR.md#adhocagent).

<a id="step-3-create-the-description-project"></a>
## Étape 3 : créer le projet de description

Une description est un fichier source C#, et votre IDE ne la vérifie qu'à l'intérieur d'un projet C# qui connaît le vocabulaire
AdHoc. Vous n'exécutez jamais ce projet : il existe uniquement pour l'IDE.

1. Dans votre IDE, créez un projet C#. Une bibliothèque de classes suffit.
2. Avec les outils habituels de votre IDE, ajoutez le vocabulaire au projet de l'une de ces deux façons :
	- ajoutez [`Meta.cs`](https://github.com/AdHoc-Protocol/AdHoc-protocol/blob/main/src/Meta.cs) au projet comme fichier existant
	  (ou comme lien vers l'emplacement où vous le conservez),
	- ajoutez une référence à l'`AdHocAgent.dll` fourni avec AdHocAgent.

<details>
<summary>La même chose dans le fichier de projet (pour les scripts et les outils d'IA)</summary>

Avec un lien vers `Meta.cs` dans un dossier près du projet :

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

Avec une référence à `AdHocAgent.dll` :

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

Le vocabulaire utilise des attributs génériques, par exemple `[l____________<PACKS>]`, qui nécessitent C# 11 ou une version
ultérieure. Un projet pour .NET 7 ou une version ultérieure a déjà C# 11 ou une version ultérieure.

> [!IMPORTANT]
> Ne donnez à AdHocAgent que vos fichiers de description. Ne lui donnez jamais `Meta.cs` ni un `.csproj` qui compile `Meta.cs`.
> AdHocAgent contient déjà le vocabulaire et compile chaque fichier qu'il reçoit comme une partie de la description. S'il reçoit
> `Meta.cs`, il vérifie `Meta.cs` comme une partie de la description, et l'exécution s'arrête avec une erreur sur les noms de
> `Meta.cs`.

<a id="step-4-get-the-template"></a>
## Étape 4 : obtenir le modèle

Dans le dossier de votre projet de description, exécutez AdHocAgent sans arguments :

```shell
AdHocAgent
```

AdHocAgent effectue ces étapes :

1. Il affiche son aide.
2. Il écrit le modèle `MyProtocolDescription.cs` dans le dossier courant.
3. Il attend la touche Entrée.

Si un fichier de ce nom existe déjà, AdHocAgent le conserve et n'écrit pas le modèle. Un projet de style SDK inclut tous les
fichiers `.cs` de son dossier, donc l'IDE voit immédiatement le nouveau fichier.

Le modèle est la première description standard, et il passe les vérifications d'AdHocAgent sans modification. Voici son code,
avec des commentaires plus courts que dans le modèle :

```csharp
using org.unirail.Meta; // le vocabulaire AdHoc

namespace com.my.company // obligatoire
{
    public interface MyProject // le projet
    {
        enum Mood : byte { Calm, Happy, Angry } // une énumération : 2 bits sur le fil

        class Style // un Value Pack : 8 bits, conservé sous la forme d'un seul entier
        {
            Mood                 mood;
            bool                 bold;
            bool                 italic;
            [MinMax(0, 15)] byte color;  // 4 bits
        }

        class Message // déclaré dans le projet : commun à tous les hôtes
        {
            public const int MAX_TEXT = 1000;

            string?                author; // facultatif
            [D(+MAX_TEXT)] string  text;   // au plus MAX_TEXT caractères
            Style                  style;  // un Value Pack comme champ
            long                   time;
        }

        /// <see cref="InCS"/>   C# : code concret
        /// <see cref="InJAVA"/> Java : code concret
        /// <see cref="InTS"/>-  TypeScript : code abstrait
        struct Server : Host // un hôte
        {
            public class Welcome
            {
                [D(100)] Message[,,] recent; // jusqu'à 100 messages
            }

            public class Refused
            {
                string reason;
            }

            public class Online // un Value Pack envoyé seul
            {
                [MinMax(0, 10_000)] ushort people; // une plage déclarée : 14 bits
                [MinMax(0, 10_000)] ushort typing;
            }

            public class Accepted { }

            public class History
            {
                [D(100)] Message[,,] older;
            }
        }

        /// <see cref="InTS"/>   TypeScript : code concret
        /// <see cref="InCS"/>-  C# : code abstrait
        /// <see cref="InJAVA"/> Java : code concret
        struct Client : Host // un hôte
        {
            public class SignIn
            {
                [D(+32)] string name;
                string?         password;
            }

            public class SignOut{ } // un pack vide

            public class FileOffer
            {
                [D(+255)]                      string name;
                [MinMax(1, FileData.MAX_SIZE)] int    size;
            }

            public class FileData
            {
                public const int MAX_SIZE = 1_000_000;

                [D(MAX_SIZE)] Binary[,] bytes; // octets bruts
            }

            public class HistoryRequest
            {
                long before;
            }
        }

        // La connexion : Client est l'hôte gauche, Server l'hôte droit.
        interface Chat : Connects<Client, Server>
        {
            // Actor0 : les états écrits directement dans la connexion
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

            interface Upload : Actor // un acteur nommé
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

            // une méthode RPC
            (L____________, Server.History) history(Client.HistoryRequest request);
        }
    }
}
```

Le modèle est un petit chat :

- Un `Client` s'authentifie.
- Le `Server` l'accueille avec les messages récents, ou le refuse.
- Ensuite, les deux hôtes dialoguent jusqu'à ce que le `Client` se déconnecte.
- En parallèle du chat, sur la même connexion, le `Client` téléverse des fichiers (plusieurs en même temps) et demande des
  messages plus anciens.

Les parties du modèle fonctionnent ainsi :

- `using org.unirail.Meta;` ajoute le vocabulaire. L'espace de noms est nécessaire : AdHocAgent n'accepte pas de projet hors
  d'un espace de noms. Le projet est l'interface de premier niveau `MyProject`. Voir [Le fichier de description](MANUAL.fr-FR.md#the-description-file).
- `Message`, `Style` et l'énumération `Mood` sont déclarés dans le projet, donc tous les hôtes peuvent les utiliser. Chacun des
  autres packs est déclaré dans un hôte et appartient à cet hôte. `SignOut` et `Accepted` sont des packs vides : ils n'ont pas
  de champs. `FileOffer` tire la limite de son champ `size` de la constante `FileData.MAX_SIZE`. Voir [Packs](MANUAL.fr-FR.md#packs),
  [Champs et types](MANUAL.fr-FR.md#fields-and-types) et [Constantes et énumérations](MANUAL.fr-FR.md#constants-and-enums).
- `Style` est un Value Pack (pack-valeur) : tous ses champs ensemble tiennent dans 64 bits (ici, 8 bits). Pour cette raison, le
  code généré le conserve sous la forme d'un seul entier, sans objet. Vous ne le marquez pas comme Value Pack, car le générateur
  le reconnaît à ses champs. `Online` est aussi un Value Pack, et il est envoyé seul : son ID sur le fil et 4 octets. Voir
  [Value Packs](MANUAL.fr-FR.md#value-packs).
- `Server` et `Client` sont des hôtes. Chaque ligne de commentaire de documentation nomme un langage avec un marqueur. Un `-`
  immédiatement après le marqueur donne du code *abstrait* dans ce langage, et sans lui le code est *concret*. Par conséquent :
  - `Server` reçoit du TypeScript abstrait, du C# concret et du Java concret,
  - `Client` reçoit du TypeScript concret, du C# abstrait et du Java concret.
  
  Les packs concrets sont des classes qui contiennent leurs valeurs. Les packs abstraits sont des interfaces que vos propres
  types implémentent. Voir [Hôtes, langages, code généré](MANUAL.fr-FR.md#hosts-languages-generated-code).
- `Chat` connecte `Client`, son hôte gauche, à `Server`, son hôte droit. Voir [Connexions](MANUAL.fr-FR.md#connections).
- `Start`, `Answer` et `Talk` sont les états de la conversation. Dans un attribut de branche, `l` est l'hôte gauche et `r` est
  l'hôte droit :
  - Une lettre majuscule fait passer la conversation à l'état que la branche nomme en premier. Par exemple, `SignIn` la fait
    passer de `Start` à `Answer`, et `Close` met fin à la connexion.
  - Une lettre minuscule maintient la conversation dans le même état. Dans `Talk`, les deux côtés envoient `Message` un nombre
    quelconque de fois.
  
  Le côté qui a la lettre majuscule mène l'état : seul ce côté fait passer la conversation à un autre état.
  `[ReceiveTimeout(10)]` sur `Answer` signifie que le `Client` attend la réponse au plus 10 secondes. Si aucune réponse n'arrive
  dans ce délai, la connexion se ferme. Voir [Acteurs, états, branches](MANUAL.fr-FR.md#actors-states-branches) et [Connexions](MANUAL.fr-FR.md#connections).
- Ces trois états appartiennent à `Actor0`, la conversation de la connexion elle-même, qui commence dans l'état déclaré en
  premier. `Upload` est un acteur nommé : une conversation séparée, en parallèle d'`Actor0`. Une connexion peut exécuter jusqu'à
  4 acteurs `Upload` en même temps. Le `Client` mène `Start` et `Sending`, et le `Server` mène `Offered`. `End` met fin
  uniquement à ce téléversement, mais `Close` met fin à toute la connexion.
- `history` est une méthode RPC : une requête et une réponse. Le générateur en fait aussi un acteur, `Call → Reply → End`.
  Les acteurs nommés et les méthodes RPC n'attendent pas l'authentification dans `Actor0`. Pour les garder fermés jusqu'à
  l'authentification, placez-les sous un rôle. Voir [Catégories d'acteurs et l'acteur à l'exécution](MANUAL.fr-FR.md#actor-kinds-and-the-actor-at-runtime) et
  [Rôles et droits](MANUAL.fr-FR.md#roles-and-rights).

Les commentaires du modèle expliquent aussi comment voir tout cela sous forme de diagramme : `AdHocAgent MyProtocolDescription.cs?`
démarre l'[Observer](OBSERVER.md) à l'adresse `http://localhost:4321/`.

<a id="step-5-compose-your-protocol"></a>
## Étape 5 : composer votre protocole

Le modèle est un point de départ. Pour composer votre propre protocole, modifiez `MyProtocolDescription.cs` dans votre IDE :

1. Changez les noms du projet et de l'espace de noms.
2. Déclarez les packs que vos programmes s'envoient, et leurs champs.
3. Déclarez les hôtes et les langages de chaque hôte.
4. Déclarez les connexions, avec leurs états et leurs branches.

L'IDE vérifie le C# pendant que vous tapez : syntaxe, types, références au vocabulaire AdHoc. AdHocAgent vérifie les règles
AdHoc à l'étape suivante.

Comme première modification, ajoutez un nouveau pack au `Client` et listez-le dans la branche de `Talk` :

```csharp
struct Client : Host
{
    // SignIn et SignOut tels quels

    public class Typing                 // un nouveau pack de l'hôte Client
    {
        [MinMax(1, 100)] int room;      // un champ avec une plage déclarée
    }
}

// et dans l'état Talk de Chat :
[l____________<(Message, Client.Typing)>]
```

Un pack qu'aucune branche ne liste n'est jamais envoyé seul, donc un nouveau pack n'a d'effet que quand une branche le nomme.

Ce tableau montre ce que vous pouvez déclarer et quel chapitre l'explique :

| Vous déclarez                                    | Chapitre                                                                                                                                                                                                                           |
|:-------------------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| packs, leurs champs et les types des champs      | [Packs](MANUAL.fr-FR.md#packs), [Champs et types](MANUAL.fr-FR.md#fields-and-types)                                                                                                                                                |
| constantes et énumérations                       | [Constantes et énumérations](MANUAL.fr-FR.md#constants-and-enums)                                                                                                                                                                  |
| hôtes et leurs langages                          | [Hôtes, langages, code généré](MANUAL.fr-FR.md#hosts-languages-generated-code)                                                                                                                                                     |
| connexions, acteurs, états, branches             | [Connexions](MANUAL.fr-FR.md#connections), [Acteurs, états, branches](MANUAL.fr-FR.md#actors-states-branches)                                                                                                                      |
| sessions, flux, tunnels, ports partagés          | [Sessions, remise garantie, UDP](MANUAL.fr-FR.md#sessions-guaranteed-delivery-udp), [Flux](MANUAL.fr-FR.md#streams), [Connexions virtuelles et relais](MANUAL.fr-FR.md#virtual-connections-and-relays), [Multiplexage](MANUAL.fr-FR.md#multiplexing) |

Les étapes suivantes sont les mêmes pour chaque description. Leurs exemples utilisent les noms de fichiers du modèle.

<a id="step-6-generate-the-first-code"></a>
## Étape 6 : générer le premier code

Exécutez AdHocAgent avec le fichier de description. Vous pouvez écrire le fichier avec son dossier ou sans lui :

```shell
AdHocAgent MyProtocolDescription.cs
AdHocAgent .\MyProtocolDescription.cs        # la même chose, avec le dossier
```

Un chemin complet fonctionne aussi.

AdHocAgent reconnaît un UUID volatil à sa forme, par exemple `100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`, qu'un nom de fichier n'a
jamais. Si un fichier n'existe pas, le message d'AdHocAgent affiche son chemin complet.

L'exécution effectue ces étapes :

1. AdHocAgent compile la description et la vérifie. S'il trouve une erreur, l'exécution s'arrête, et le message affiche le
   fichier, la ligne et ce qu'il faut corriger. AdHocAgent n'envoie rien tant que la description ne passe pas la vérification.
2. AdHocAgent écrit les tables de numéros dans votre fichier de description. Ces tables contiennent les numéros d'identité des
   packs, des hôtes, des connexions, des acteurs et des états. AdHocAgent écrit aussi de courtes marques `/*…*/` après les
   branches. Pour le modèle, votre fichier commence maintenant ainsi (le numéro du projet lui-même est différent pour chaque
   projet) :
   
   ```csharp
   namespace com.my.company // obligatoire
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
       public interface MyProject // le projet
   ```
   
   Les branches ressemblent maintenant à `[l____________<Message>/*Ā*/]`. La colonne décimale est l'ID sur le fil de chaque
   pack. `Mood` et `Style` n'ont pas d'ID sur le fil, car ils ne sont jamais envoyés seuls. Ces numéros identifient vos
   entités, donc conservez le fichier modifié sous gestion de versions et ne modifiez jamais les numéros ni les marques.
   Voir [Tables de numéros](MANUAL.fr-FR.md#numbers-tables).
3. AdHocAgent téléverse le projet et affiche la progression du générateur, qui crée le code sur le serveur.
4. Les fichiers générés arrivent dans le **dossier de réception** `MyProtocolDescription`, qui porte le nom du fichier de
   description. AdHocAgent crée ce dossier dans le dossier de sortie : le dossier que nomme le dernier argument, ou sinon le
   dossier courant. Au début de chaque génération, AdHocAgent supprime tous les fichiers du dossier de réception, donc ne
   modifiez jamais de fichiers à cet endroit.
5. À la première exécution, aucun fichier d'instructions de déploiement n'existe encore. AdHocAgent écrit
   `MyProtocolDescription.md` près du dossier de réception, vous en informe et s'arrête.

Pour vérifier une description sans téléversement, et pour tous les autres arguments et options, voir [AdHocAgent](MANUAL.fr-FR.md#adhocagent).

<a id="what-comes-back-from-the-generator"></a>
## Ce que renvoie le générateur

Pour le modèle, le dossier de sortie contient maintenant ces éléments principaux :

```text
MyProtocolDescription.cs           votre description, avec ses tables de numéros
MyProtocolDescription.md           les instructions de déploiement, écrites à la première exécution
MyProtocolDescription/             le dossier de réception
├─ .description/                   une copie des fichiers de description de cette génération
├─ InCS/
│  ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo.cs, Project.csproj
│  └─ Server/                      la même chose pour l'hôte Server
├─ InJAVA/
│  ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo/
│  └─ Server/
└─ InTS/
   ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo.ts, package.json, tsconfig.json
   └─ Server/
```

- `gen` est le code généré de l'hôte.
- `lib` est la bibliothèque d'exécution AdHoc.
- `demo` est un squelette de l'hôte. Vous pouvez l'utiliser comme point de départ.

Pour le rôle de chaque partie, voir [Ce qu'AdHoc génère pour chaque hôte](MANUAL.fr-FR.md#what-adhoc-generates-for-each-host).

<a id="step-7-deploy-the-first-code-into-your-project"></a>
## Étape 7 : déployer le premier code dans votre projet

1. Ouvrez `MyProtocolDescription.md`.

   Le fichier liste les dossiers de langage et, dans chacun d'eux, les dossiers d'hôte. Son démarrage rapide explique comment
   utiliser le fichier.
2. Pour déployer un hôte, écrivez une **route** à la fin de sa ligne. Une route est un lien Markdown vers un dossier de votre
   projet.
3. À la fin de la ligne de chaque hôte que vous n'utilisez pas, mettez `⛔` :

```markdown
- 📁[InCS](/D:/Work/MyProtocolDescription/InCS)
	- 📁[Client](/D:/Work/MyProtocolDescription/InCS/Client) ⛔
	- 📁[Server](/D:/Work/MyProtocolDescription/InCS/Server) [](/D:/Projects/server/protocol/)
```

4. Déployez les fichiers que vous avez reçus :

```shell
AdHocAgent .\MyProtocolDescription.md
```

AdHocAgent affiche ce qu'il va faire. Dans deux cas, il demande un `y` avant d'écrire quoi que ce soit :

- la liste des fichiers reçus a changé,
- une destination contient des fichiers qu'AdHocAgent va supprimer.

Ensuite, les dossiers `gen` et `lib` et le fichier de licence de l'hôte vont dans `D:\Projects\server\protocol\`.

5. Ajoutez `protocol/gen` et `protocol/lib` aux dossiers sources de votre build.

Après cela, chaque génération de cette description se déploie avec les mêmes routes.

> [!WARNING]
> Routez chaque hôte uniquement vers un dossier destiné au code généré, par exemple un dossier `protocol` près de vos sources.
> Ne le routez jamais vers la racine d'un projet. Un dossier de destination appartient au générateur. Si le déploiement n'écrit
> pas un fichier dans ce dossier, AdHocAgent fait une copie de sauvegarde du fichier, puis le supprime.

Les services d'AdHoc eux-mêmes utilisent cette disposition : chaque service a un dossier `protocol` qui ne contient que `gen`,
`lib` et `LICENSE-GRANT.md`. Pour ces sujets, voir [Déploiement et fusion intelligente](MANUAL.fr-FR.md#deployment-and-smart-merge) :

- comment déployer aussi une `demo` ou les fichiers de projet,
- les routes avec filtres,
- la fusion intelligente,
- les sauvegardes.

<a id="where-to-go-next-with-adhoc"></a>
## Pour aller plus loin avec AdHoc

- Le fichier de description (projets, constructions C#, règles de nommage) : [Le fichier de description](MANUAL.fr-FR.md#the-description-file).
- Les données (packs, champs et leurs types, constantes, octets sur le fil) : [Packs](MANUAL.fr-FR.md#packs),
  [Champs et types](MANUAL.fr-FR.md#fields-and-types), [Constantes et énumérations](MANUAL.fr-FR.md#constants-and-enums),
  [Comment les valeurs deviennent des octets](MANUAL.fr-FR.md#how-values-become-bytes).
- Les hôtes et leurs langages : [Hôtes, langages, code généré](MANUAL.fr-FR.md#hosts-languages-generated-code).
- Les conversations (connexions, acteurs, états, branches) : [Connexions](MANUAL.fr-FR.md#connections),
  [Acteurs, états, branches](MANUAL.fr-FR.md#actors-states-branches).
- Toutes les tâches et options de l'utilitaire en ligne de commande : [AdHocAgent](MANUAL.fr-FR.md#adhocagent).
