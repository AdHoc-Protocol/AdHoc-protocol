[English](GETTING_STARTED.md) | [简体中文](GETTING_STARTED.zh-CN.md) | [日本語](GETTING_STARTED.ja-JP.md) | [한국어](GETTING_STARTED.ko-KR.md) | [Deutsch](GETTING_STARTED.de-DE.md) | [Français](GETTING_STARTED.fr-FR.md) | Español | [Italiano](GETTING_STARTED.it-IT.md) · [README](README.es-ES.md) · [Manual](MANUAL.es-ES.md)

<a id="getting-started-with-adhoc"></a>
# Primeros pasos con AdHoc

*Canalización: **descripción → AdHocAgent → generador → carpeta de recepción → despliegue**. Esta guía muestra la primera pasada por cada paso.*

Esta guía empieza con una carpeta vacía y termina con código generado en tu propio proyecto. Haces estas tareas:

- instalar las herramientas,
- obtener acceso al generador,
- obtener la plantilla,
- componer tu protocolo,
- generar el código,
- desplegar el código.

Cada paso tiene un vínculo al capítulo con la información completa.

![Los pasos de esta guía que ejecutas o haces, dibujados en forma de U, con los mismos números que en el texto. La fila superior va de izquierda a derecha. Paso 2: ejecutas AdHocAgent con tu UUID volátil a continuación, y AdHocAgent guarda el UUID como PersonalVolatileUUID en AdHocAgent.toml, cerca del ejecutable. Paso 4: en la carpeta de tu proyecto de descripción, ejecutas AdHocAgent sin argumentos. Escribe allí la plantilla MyProtocolDescription.cs, pero nunca sobre un archivo con ese nombre. Paso 5: compones tu protocolo cuando editas ese archivo en tu IDE. Agregas packs y sus campos, hosts y sus lenguajes, conexiones, estados y ramas, y el IDE comprueba el C# mientras escribes. Una flecha baja por el lado derecho hasta la fila inferior, que va de derecha a izquierda. Paso 6: ejecutas AdHocAgent MyProtocolDescription.cs, con o sin la carpeta del archivo. AdHocAgent agrega las tablas de numeración a la descripción y llena la carpeta de recepción MyProtocolDescription con .description y las carpetas de los hosts en InCS, InJAVA e InTS. Después escribe MyProtocolDescription.md y se detiene. Una nota debajo de este paso dice que AdHocAgent reconoce un UUID por su forma y toma todos los demás argumentos como archivos. Si falta un archivo, AdHocAgent te lo indica. Paso 7: en el archivo .md, agregas una ruta a /D:/Projects/server/protocol/ y la marca de prohibido para los hosts que no usas. Después el comando AdHocAgent MyProtocolDescription.md copia gen, lib y LICENSE-GRANT.md del host en D:/Projects/server/protocol, una carpeta solo para código generado.](docs/img/dev-02-first-run.es-ES.svg)

<a id="what-you-need-for-adhoc"></a>
## Qué necesitas para AdHoc

| Qué                           | Por qué                                                                                | Dónde                                                                                                                                                              |
|:------------------------------|:---------------------------------------------------------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| .NET 10                       | AdHocAgent se ejecuta en .NET 10. El SDK también compila tu proyecto de descripción.   | instala el SDK de .NET 10                                                                                                                                          |
| un IDE de C#                  | Comprueba la descripción mientras escribes: sintaxis, tipos, referencias al vocabulario de AdHoc. | [Rider](https://www.jetbrains.com/rider/), [Visual Studio Code](https://code.visualstudio.com/), [Visual Studio](https://visualstudio.microsoft.com/vs/community/) |
| AdHocAgent                    | la utilidad de línea de comandos que comprueba, sube, recibe y despliega               | [Releases](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)                                                                                              |
| `Meta.cs` o `AdHocAgent.dll`  | el vocabulario de AdHoc para tu IDE (`Host`, `Connects<L, R>`, los atributos)          | [`Meta.cs`](https://github.com/AdHoc-Protocol/AdHoc-protocol/blob/main/src/Meta.cs) o el `AdHocAgent.dll` de la versión publicada                                  |
| un UUID volátil personal      | Da a AdHocAgent acceso al generador, que es un servicio en la nube.                    | la inscripción de más abajo                                                                                                                                        |

> [!NOTE]
> A petición, el mismo generador también está disponible como un dispositivo de tu propia red. Con este dispositivo, tus
> descripciones y el código generado se quedan en tu red. Para pedir el dispositivo, abre un issue en el repositorio privado que
> obtienes en el [Paso 2](#step-2-get-your-personal-volatile-uuid).

<a id="step-1-install-net-and-adhocagent"></a>
## Paso 1: instalar .NET y AdHocAgent

1. Instala el SDK de .NET 10.
2. Obtén AdHocAgent. Usa uno de estos tres métodos:
   
   - instalarlo con un comando,
   - descargar una compilación lista,
   - compilarlo tú mismo.
   
   **Instalar con un comando.** En Linux y macOS, ejecuta:
   
   ```shell
   curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash
   ```
   
   En Windows, ejecuta en PowerShell:
   
   ```powershell
   irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex
   ```
   
   El script hace estos pasos:
   
   - Selecciona la compilación para tu sistema y tu procesador en la última versión publicada.
   - Comprueba la compilación con el archivo `SHA256SUMS.txt` de la versión publicada.
   - Pone el comando `AdHocAgent` en tu PATH.
   
   En Linux y macOS, el agente va a `~/.local/share/adhoc-agent` y el comando va a `~/.local/bin`. En Windows, los dos van
   a `%LOCALAPPDATA%\Programs\AdHocAgent`. Para actualizar AdHocAgent, ejecuta de nuevo el mismo comando.
   
   AdHocAgent guarda su archivo de configuración, `AdHocAgent.toml`, cerca de su ejecutable. El archivo aparece cuando AdHocAgent
   almacena tu UUID volátil personal. Una actualización no cambia este archivo, así que tu UUID volátil se conserva.
   
   Para cambiar lo que hace el script, define estas variables de entorno antes de ejecutarlo:
   
   | Variable                 | Qué cambia                                                          |
   |:-------------------------|:--------------------------------------------------------------------|
   | `ADHOC_VERSION`          | la versión publicada que se instala, por ejemplo `v1.2.3` (de forma predeterminada, la última versión publicada) |
   | `ADHOC_INSTALL_DIR`      | la carpeta del agente                                               |
   | `ADHOC_BIN_DIR`          | Linux y macOS: la carpeta del comando `AdHocAgent`                  |
   | `ADHOC_DOWNLOAD_URL`     | un servidor espejo que contiene los archivos de la versión publicada |
   | `ADHOC_NO_MODIFY_PATH=1` | Windows: no cambiar PATH                                            |
   
   **Descargar una compilación lista.** La [página Releases](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases) tiene
   la última versión como archivo comprimido para cada sistema y procesador: `AdHocAgent-<win|linux|osx>-<x64|arm64>.zip`, con el
   archivo `SHA256SUMS.txt` junto a los archivos comprimidos. Descomprime el archivo comprimido en una carpeta aparte y ejecuta
   `AdHocAgent` desde esa carpeta.
   
   **Compilarlo tú mismo.** El repositorio contiene todo lo que necesita la compilación. Ejecuta:
   
   ```shell
   git clone https://github.com/AdHoc-Protocol/AdHoc-protocol
   cd AdHoc-protocol
   dotnet publish AdHocAgent.csproj -c Release --use-current-runtime --self-contained false -o publish
   ```
   
   La compilación pone el agente en la carpeta `publish`. En cada etiqueta de versión, el flujo de trabajo del repositorio hace
   la misma compilación para cada sistema y pone los resultados en la página Releases.
3. Si no tienes un IDE de C#, instala uno.

<a id="step-2-get-your-personal-volatile-uuid"></a>
## Paso 2: obtener tu UUID volátil personal

El generador se ejecuta en un servidor. AdHocAgent te identifica ante este servidor con un UUID volátil personal en lugar de un
nombre de usuario y una contraseña. Un UUID volátil no necesita un inicio de sesión interactivo, así que AdHocAgent también puede
ejecutarse en una canalización de compilación donde no hay ninguna persona presente.

1. Inicia sesión en GitHub.
2. Publica un mensaje en la [discusión Sign-Up](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up).
3. Espera 2-3 minutos.

   Tu publicación desaparece y una invitación a tu repositorio privado en la organización AdHoc-Protocol llega al correo
   electrónico de tu cuenta de GitHub.
4. Acepta la invitación.

   El repositorio se abre y muestra tu UUID volátil.
5. Ejecuta AdHocAgent una vez con el UUID volátil:
   
   ```shell
   AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f
   ```

AdHocAgent almacena el UUID como `PersonalVolatileUUID` en `AdHocAgent.toml`. El UUID es *volátil*: el servidor puede
reemplazarlo durante una generación y AdHocAgent guarda entonces el nuevo UUID en el mismo archivo. Conserva ese archivo. Si el
servidor no acepta un UUID volátil, consulta [AdHocAgent](MANUAL.es-ES.md#adhocagent).

<a id="step-3-create-the-description-project"></a>
## Paso 3: crear el proyecto de descripción

Una descripción es un archivo de código fuente de C#, y tu IDE la comprueba solo dentro de un proyecto de C# que conoce el
vocabulario de AdHoc. Nunca ejecutas este proyecto: existe solo para el IDE.

1. En tu IDE, crea un proyecto de C#. Basta con una biblioteca de clases.
2. Con las herramientas habituales de tu IDE, agrega el vocabulario al proyecto de una de estas dos formas:
	- agrega [`Meta.cs`](https://github.com/AdHoc-Protocol/AdHoc-protocol/blob/main/src/Meta.cs) al proyecto como archivo existente
	  (o como vínculo al lugar donde lo guardas),
	- agrega una referencia al `AdHocAgent.dll` que vino con AdHocAgent.

<details>
<summary>Lo mismo en el archivo de proyecto (para scripts y herramientas de IA)</summary>

Con un vínculo a `Meta.cs` en una carpeta cerca del proyecto:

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

Con una referencia a `AdHocAgent.dll`:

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

El vocabulario usa atributos genéricos, por ejemplo `[l____________<PACKS>]`, que necesitan C# 11 o posterior. Un proyecto
para .NET 7 o posterior ya tiene C# 11 o posterior.

> [!IMPORTANT]
> Da a AdHocAgent solo tus archivos de descripción. Nunca le des `Meta.cs` ni un `.csproj` que compile `Meta.cs`. AdHocAgent
> ya contiene el vocabulario y compila cada archivo que recibe como parte de la descripción. Si recibe `Meta.cs`, comprueba
> `Meta.cs` como parte de la descripción y la ejecución se detiene con un error sobre los nombres de `Meta.cs`.

<a id="step-4-get-the-template"></a>
## Paso 4: obtener la plantilla

En la carpeta de tu proyecto de descripción, ejecuta AdHocAgent sin argumentos:

```shell
AdHocAgent
```

AdHocAgent hace estos pasos:

1. Muestra su ayuda.
2. Escribe la plantilla `MyProtocolDescription.cs` en la carpeta actual.
3. Espera la tecla Enter.

Si ya existe un archivo con ese nombre, AdHocAgent lo conserva y no escribe la plantilla. Un proyecto de estilo SDK incluye
todos los archivos `.cs` de su carpeta, así que el IDE ve el archivo nuevo inmediatamente.

La plantilla es la primera descripción estándar y pasa las comprobaciones de AdHocAgent sin cambios. Este es su código, con
comentarios más cortos que en la plantilla:

```csharp
using org.unirail.Meta; // el vocabulario de AdHoc

namespace com.my.company // obligatorio
{
    public interface MyProject // el proyecto
    {
        enum Mood : byte { Calm, Happy, Angry } // una enumeración: 2 bits en la transmisión

        class Style // un Value Pack: 8 bits, guardado como un entero
        {
            Mood                 mood;
            bool                 bold;
            bool                 italic;
            [MinMax(0, 15)] byte color;  // 4 bits
        }

        class Message // declarado en el proyecto: común a todos los hosts
        {
            public const int MAX_TEXT = 1000;

            string?                author; // opcional
            [D(+MAX_TEXT)] string  text;   // como máximo MAX_TEXT caracteres
            Style                  style;  // un Value Pack como campo
            long                   time;
        }

        /// <see cref="InCS"/>   C#: código concreto
        /// <see cref="InJAVA"/> Java: código concreto
        /// <see cref="InTS"/>-  TypeScript: código abstracto
        struct Server : Host // un host
        {
            public class Welcome
            {
                [D(100)] Message[,,] recent; // hasta 100 mensajes
            }

            public class Refused
            {
                string reason;
            }

            public class Online // un Value Pack que se envía por sí solo
            {
                [MinMax(0, 10_000)] ushort people; // un rango declarado: 14 bits
                [MinMax(0, 10_000)] ushort typing;
            }

            public class Accepted { }

            public class History
            {
                [D(100)] Message[,,] older;
            }
        }

        /// <see cref="InTS"/>   TypeScript: código concreto
        /// <see cref="InCS"/>-  C#: código abstracto
        /// <see cref="InJAVA"/> Java: código concreto
        struct Client : Host // un host
        {
            public class SignIn
            {
                [D(+32)] string name;
                string?         password;
            }

            public class SignOut{ } // un pack vacío

            public class FileOffer
            {
                [D(+255)]                      string name;
                [MinMax(1, FileData.MAX_SIZE)] int    size;
            }

            public class FileData
            {
                public const int MAX_SIZE = 1_000_000;

                [D(MAX_SIZE)] Binary[,] bytes; // bytes sin procesar
            }

            public class HistoryRequest
            {
                long before;
            }
        }

        // La conexión: Client es el host izquierdo, Server el host derecho.
        interface Chat : Connects<Client, Server>
        {
            // Actor0: los estados escritos directamente en la conexión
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

            interface Upload : Actor // un actor con nombre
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

            // un método RPC
            (L____________, Server.History) history(Client.HistoryRequest request);
        }
    }
}
```

La plantilla es un pequeño chat:

- Un `Client` inicia sesión.
- El `Server` le da la bienvenida con los mensajes recientes o lo rechaza.
- Después los dos hosts conversan hasta que el `Client` cierra la sesión.
- En paralelo con el chat, en la misma conexión, el `Client` sube archivos (varios a la vez) y pide mensajes más
  antiguos.

Las partes de la plantilla funcionan así:

- `using org.unirail.Meta;` agrega el vocabulario. El espacio de nombres es necesario: AdHocAgent no acepta un proyecto fuera de
  un espacio de nombres. El proyecto es la interfaz de nivel superior `MyProject`. Consulta [El archivo de descripción](MANUAL.es-ES.md#the-description-file).
- `Message`, `Style` y la enumeración `Mood` se declaran en el proyecto, así que todos los hosts pueden usarlos. Cada uno de los
  demás packs se declara en un host y pertenece a ese host. `SignOut` y `Accepted` son packs vacíos: no tienen campos.
  `FileOffer` obtiene el límite de su `size` de la constante `FileData.MAX_SIZE`. Consulta [Packs](MANUAL.es-ES.md#packs),
  [Campos y tipos](MANUAL.es-ES.md#fields-and-types) y [Constantes y enumeraciones](MANUAL.es-ES.md#constants-and-enums).
- `Style` es un Value Pack (pack que es un valor): todos sus campos juntos caben en 64 bits (aquí, 8 bits). Por esta razón, el
  código generado lo guarda como un entero, sin objeto. No lo marcas como Value Pack, porque el generador lo sabe por sus
  campos. `Online` también es un Value Pack y se envía por sí solo: su id de transmisión y 4 bytes. Consulta [Value Packs](MANUAL.es-ES.md#value-packs).
- `Server` y `Client` son hosts. Cada línea de comentario de documentación nombra un lenguaje con un marcador. Un `-`
  inmediatamente después del marcador da código *abstracto* en ese lenguaje y, sin él, el código es *concreto*. Como resultado:
  - `Server` obtiene TypeScript abstracto, C# concreto y Java concreto,
  - `Client` obtiene TypeScript concreto, C# abstracto y Java concreto.
  
  Los packs concretos son clases que contienen sus valores. Los packs abstractos son interfaces que implementan tus propios tipos.
  Consulta [Hosts, lenguajes, código generado](MANUAL.es-ES.md#hosts-languages-generated-code).
- `Chat` conecta `Client`, su host izquierdo, con `Server`, su host derecho. Consulta [Conexiones](MANUAL.es-ES.md#connections).
- `Start`, `Answer` y `Talk` son los estados de la conversación. En un atributo de rama, `l` es el host izquierdo y `r` es el
  host derecho:
  - Una letra mayúscula lleva la conversación al estado que la rama nombra primero. Por ejemplo, `SignIn` la lleva de
    `Start` a `Answer`, y `Close` termina la conexión.
  - Una letra minúscula mantiene la conversación en el mismo estado. En `Talk`, los dos lados envían `Message` cualquier número
    de veces.
  
  El lado con la letra mayúscula lidera el estado: solo este lado lleva la conversación a otro estado.
  `[ReceiveTimeout(10)]` en `Answer` significa que el `Client` espera la respuesta como máximo 10 segundos. Si no llega ninguna
  respuesta en este tiempo, la conexión se cierra. Consulta [Actores, estados, ramas](MANUAL.es-ES.md#actors-states-branches) y [Conexiones](MANUAL.es-ES.md#connections).
- Estos tres estados pertenecen a `Actor0`, la conversación de la propia conexión, que empieza en el estado declarado primero.
  `Upload` es un actor con nombre: una conversación aparte, en paralelo con `Actor0`. Una conexión puede ejecutar hasta
  4 actores `Upload` a la vez. El `Client` lidera `Start` y `Sending`, y el `Server` lidera `Offered`. `End` termina solo esta
  subida, pero `Close` termina toda la conexión.
- `history` es un método RPC: una solicitud y una respuesta. El generador también lo convierte en un actor, `Call → Reply → End`.
  Los actores con nombre y los métodos RPC no esperan el inicio de sesión en `Actor0`. Para mantenerlos cerrados hasta el inicio
  de sesión, ponlos bajo un rol. Consulta [Categorías de actor y el actor en tiempo de ejecución](MANUAL.es-ES.md#actor-kinds-and-the-actor-at-runtime) y
  [Roles y permisos](MANUAL.es-ES.md#roles-and-rights).

Los comentarios de la plantilla también explican cómo ver todo esto como un diagrama: `AdHocAgent MyProtocolDescription.cs?`
inicia el [Observer](OBSERVER.md) en `http://localhost:4321/`.

<a id="step-5-compose-your-protocol"></a>
## Paso 5: componer tu protocolo

La plantilla es un punto de partida. Para componer tu propio protocolo, edita `MyProtocolDescription.cs` en tu IDE:

1. Cambia los nombres del proyecto y del espacio de nombres.
2. Declara los packs que tus programas se envían entre sí y sus campos.
3. Declara los hosts y los lenguajes de cada host.
4. Declara las conexiones, con sus estados y ramas.

El IDE comprueba el C# mientras escribes: sintaxis, tipos, referencias al vocabulario de AdHoc. AdHocAgent comprueba las reglas
de AdHoc en el paso siguiente.

Como primer cambio, agrega un pack nuevo al `Client` e inclúyelo en la rama de `Talk`:

```csharp
struct Client : Host
{
    // SignIn y SignOut tal como están

    public class Typing                 // un pack nuevo del host Client
    {
        [MinMax(1, 100)] int room;      // un campo con un rango declarado
    }
}

// y en el estado Talk de Chat:
[l____________<(Message, Client.Typing)>]
```

Un pack que ninguna rama incluye nunca se envía por sí solo, así que un pack nuevo solo tiene efecto cuando una rama lo nombra.

Esta tabla muestra qué puedes declarar y qué capítulo lo explica:

| Declaras                                 | Capítulo                                                                                                                                                                                                                           |
|:-----------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| packs, sus campos y los tipos de los campos | [Packs](MANUAL.es-ES.md#packs), [Campos y tipos](MANUAL.es-ES.md#fields-and-types)                                                                                                                                                          |
| constantes y enumeraciones               | [Constantes y enumeraciones](MANUAL.es-ES.md#constants-and-enums)                                                                                                                                                                       |
| hosts y sus lenguajes                    | [Hosts, lenguajes, código generado](MANUAL.es-ES.md#hosts-languages-generated-code)                                                                                                                                                     |
| conexiones, actores, estados, ramas      | [Conexiones](MANUAL.es-ES.md#connections), [Actores, estados, ramas](MANUAL.es-ES.md#actors-states-branches)                                                                                                                                   |
| sesiones, flujos, túneles, puertos compartidos | [Sesiones, entrega garantizada, UDP](MANUAL.es-ES.md#sessions-guaranteed-delivery-udp), [Flujos](MANUAL.es-ES.md#streams), [Conexiones virtuales y retransmisores](MANUAL.es-ES.md#virtual-connections-and-relays), [Multiplexación](MANUAL.es-ES.md#multiplexing) |

Los pasos siguientes son los mismos para cada descripción. Sus ejemplos usan los nombres de archivo de la plantilla.

<a id="step-6-generate-the-first-code"></a>
## Paso 6: generar el primer código

Ejecuta AdHocAgent con el archivo de descripción. Puedes escribir el archivo con su carpeta o sin ella:

```shell
AdHocAgent MyProtocolDescription.cs
AdHocAgent .\MyProtocolDescription.cs        # lo mismo, con la carpeta
```

Una ruta de acceso completa también funciona.

AdHocAgent reconoce un UUID volátil por su forma, por ejemplo `100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`, que un nombre de archivo
nunca tiene. Si un archivo no existe, el mensaje de AdHocAgent muestra su ruta de acceso completa.

La ejecución hace estos pasos:

1. AdHocAgent compila la descripción y la comprueba. Si encuentra un error, la ejecución se detiene y el mensaje muestra el
   archivo, la línea y qué corregir. AdHocAgent no envía nada hasta que la descripción pasa la comprobación.
2. AdHocAgent escribe las tablas de numeración en tu archivo de descripción. Estas tablas contienen los números de identidad de
   los packs, los hosts, las conexiones, los actores y los estados. AdHocAgent también escribe marcas cortas `/*…*/` después de
   las ramas. Para la plantilla, tu archivo empieza ahora así (el número del propio proyecto es diferente para cada proyecto):
   
   ```csharp
   namespace com.my.company // obligatorio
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
       public interface MyProject // el proyecto
   ```
   
   Las ramas tienen ahora este aspecto: `[l____________<Message>/*Ā*/]`. La columna decimal es el id de transmisión de cada
   pack. `Mood` y `Style` no tienen id de transmisión, porque nunca se envían por sí solos. Estos números identifican tus
   entidades, así que mantén el archivo cambiado bajo control de versiones y nunca edites los números ni las marcas. Consulta
   [Tablas de numeración](MANUAL.es-ES.md#numbers-tables).
3. AdHocAgent sube el proyecto y muestra el progreso del generador, que crea el código en el servidor.
4. Los archivos generados llegan a la **carpeta de recepción** `MyProtocolDescription`, que tiene el nombre del archivo de
   descripción. AdHocAgent crea esta carpeta en la carpeta de salida: la carpeta que nombra el último argumento o, si no, la
   carpeta actual. Al inicio de cada generación, AdHocAgent elimina todos los archivos de la carpeta de recepción, así que nunca
   edites archivos allí.
5. En la primera ejecución, todavía no existe ningún archivo de instrucciones de despliegue. AdHocAgent escribe
   `MyProtocolDescription.md` cerca de la carpeta de recepción, te lo indica y se detiene.

Para comprobar una descripción sin subirla, y para todos los demás argumentos y opciones, consulta [AdHocAgent](MANUAL.es-ES.md#adhocagent).

<a id="what-comes-back-from-the-generator"></a>
## Qué devuelve el generador

Para la plantilla, la carpeta de salida contiene ahora estos elementos principales:

```text
MyProtocolDescription.cs           tu descripción, con sus tablas de numeración
MyProtocolDescription.md           las instrucciones de despliegue, escritas en la primera ejecución
MyProtocolDescription/             la carpeta de recepción
├─ .description/                   una copia de los archivos de descripción de esta generación
├─ InCS/
│  ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo.cs, Project.csproj
│  └─ Server/                      lo mismo para el host Server
├─ InJAVA/
│  ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo/
│  └─ Server/
└─ InTS/
   ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo.ts, package.json, tsconfig.json
   └─ Server/
```

- `gen` es el código generado del host.
- `lib` es la biblioteca de tiempo de ejecución de AdHoc.
- `demo` es un esqueleto del host. Puedes usarlo como punto de partida.

Para la finalidad de cada parte, consulta [Qué genera AdHoc para cada host](MANUAL.es-ES.md#what-adhoc-generates-for-each-host).

<a id="step-7-deploy-the-first-code-into-your-project"></a>
## Paso 7: desplegar el primer código en tu proyecto

1. Abre `MyProtocolDescription.md`.

   El archivo enumera las carpetas de lenguaje y las carpetas de host de cada una. Su inicio rápido explica cómo usar el archivo.
2. Para desplegar un host, escribe una **ruta** al final de su línea. Una ruta es un vínculo de Markdown a una carpeta de tu
   proyecto.
3. Al final de la línea de cada host que no usas, pon `⛔`:

```markdown
- 📁[InCS](/D:/Work/MyProtocolDescription/InCS)
	- 📁[Client](/D:/Work/MyProtocolDescription/InCS/Client) ⛔
	- 📁[Server](/D:/Work/MyProtocolDescription/InCS/Server) [](/D:/Projects/server/protocol/)
```

4. Despliega los archivos que recibiste:

```shell
AdHocAgent .\MyProtocolDescription.md
```

AdHocAgent muestra lo que va a hacer. En dos casos, pide una `y` antes de escribir nada:

- la lista de archivos recibidos cambió,
- un destino contiene archivos que AdHocAgent va a eliminar.

Después, las carpetas `gen` y `lib` y el archivo de licencia del host van a `D:\Projects\server\protocol\`.

5. Agrega `protocol/gen` y `protocol/lib` a las carpetas de código fuente de tu compilación.

Después de esto, cada generación de esta descripción se despliega con las mismas rutas.

> [!WARNING]
> Como ruta de cada host, escribe solo una carpeta para código generado, por ejemplo una carpeta `protocol` cerca de tu código
> fuente. Nunca escribas como ruta la raíz de un proyecto. Una carpeta de destino pertenece al generador. Si el despliegue no
> escribe un archivo en esta carpeta, AdHocAgent hace una copia de seguridad del archivo y después lo elimina.

Los servicios del propio AdHoc usan esta estructura: cada servicio tiene una carpeta `protocol` que contiene solo `gen`, `lib` y
`LICENSE-GRANT.md`. Para estos temas, consulta [Despliegue y fusión inteligente](MANUAL.es-ES.md#deployment-and-smart-merge):

- cómo desplegar también un `demo` o los archivos del proyecto,
- rutas con filtros,
- fusión inteligente,
- copias de seguridad.

<a id="where-to-go-next-with-adhoc"></a>
## Adónde ir después con AdHoc

- El archivo de descripción (proyectos, las construcciones de C#, las reglas para los nombres): [El archivo de descripción](MANUAL.es-ES.md#the-description-file).
- Datos (packs, campos y sus tipos, constantes, los bytes en la transmisión): [Packs](MANUAL.es-ES.md#packs),
  [Campos y tipos](MANUAL.es-ES.md#fields-and-types), [Constantes y enumeraciones](MANUAL.es-ES.md#constants-and-enums),
  [Cómo los valores se convierten en bytes](MANUAL.es-ES.md#how-values-become-bytes).
- Hosts y sus lenguajes: [Hosts, lenguajes, código generado](MANUAL.es-ES.md#hosts-languages-generated-code).
- Conversaciones (conexiones, actores, estados, ramas): [Conexiones](MANUAL.es-ES.md#connections),
  [Actores, estados, ramas](MANUAL.es-ES.md#actors-states-branches).
- Todas las tareas y opciones de la utilidad de línea de comandos: [AdHocAgent](MANUAL.es-ES.md#adhocagent).
