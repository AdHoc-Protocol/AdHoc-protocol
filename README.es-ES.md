[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja-JP.md) | [한국어](README.ko-KR.md) | [Deutsch](README.de-DE.md) | [Français](README.fr-FR.md) | Español | [Italiano](README.it-IT.md) · [Manual](MANUAL.es-ES.md)

<a id="adhoc"></a>
# AdHoc

**Describe todo tu sistema en un archivo C#. AdHoc genera el código de red de tus proyectos en los lenguajes que seleccionas.**

AdHoc es un generador de código para protocolos binarios. Su descripción declara la capa de red de un sistema completo, no solo
los mensajes. La tienda de abajo tiene un cliente en TypeScript y C#, un servidor en Java, un inicio de sesión, pedidos que no se
deben perder y un ping.

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface Shop                                  // el proyecto: un sistema
    {
        /// <see cref="InTS"/>
        /// <see cref="InCS"/>
        struct Client : Host                               // un programa, generado en TypeScript y en C#
        {
            public class Login { string token; long session; } // session: 0 al principio, después la de Welcome

            public class Order
            {
                long                  item;
                [MinMax(1, 100)] byte quantity;            // 100 valores: 7 bits en la transmisión
                string                note;                // opcional, como toda cadena
            }
        }

        /// <see cref="InJAVA"/>
        struct Server : Host                               // un programa, generado en Java
        {
            public class Welcome  { long session; }        // el id que se presenta tras un socket perdido
            public class Accepted { long item; }
            public class Catalog  { [S(1_000_000_000), Zstd, ChaCha20] Stream photos; } // hasta 1 GB, comprimido, cifrado
        }

        class Ping { long stamp; }
        class Pong { long stamp; }

        [Resumable(30 * 60)]                               // un cliente perdido tiene 30 minutos para volver
        interface Link : Connects<Client, Server>          // la conexión: Client es el izquierdo, Server el derecho
        {
            [L____________<Shopping, Client.Login>]        // Start: el cliente inicia sesión; los dos lados pasan a Shopping
            struct Start { }

            [l____________<Client.Order>]                  // Shopping: pedidos, cualquier número; el estado se mantiene
            [____________r<(Server.Welcome, Server.Accepted, Server.Catalog)>] // el servidor da la bienvenida, confirma, envía fotos
            struct Shopping { }

            (L____________, Pong) ping(Ping req);          // RPC: el cliente pregunta, el servidor responde

            interface Orders : Resumable<Client, Client.Order> { } // los pedidos llegan una vez y en orden, aunque se pierdan sockets
        }
    }
}
```

Cada clase de este archivo es un **pack** (el término de AdHoc para un mensaje), y cada `struct ... : Host` es un programa. A
partir de este único archivo, AdHoc genera:

- **Dos programas, tres lenguajes.** Obtienes `Client` en TypeScript y en C#, y `Server` en Java. Cada programa recibe los packs,
  el código que los escribe y los lee, la conexión y su conversación. AdHocAgent despliega el código en tus proyectos y, en cada
  nueva generación, conserva en los archivos regenerados el código que escribiste.
- **Una conversación que no puede desordenarse.** Los dos extremos ejecutan la misma máquina de estados generada. En `Start`,
  solo el cliente puede enviar, y solo puede enviar `Login`. Si el estado actual no permite un pack, el pack se rechaza antes de
  enviarse.
- **Sin nombres de campo en la transmisión.** Un `Order` sin nota ocupa 10 bytes después de su id, sin nombres de campo y sin
  etiquetas. `quantity` tiene 100 valores posibles, por eso usa 7 bits. Una lectura de sensor ocupa 162 bytes como solicitud de
  texto con su respuesta, pero solo 15 bytes en AdHoc ([Menos bytes en la transmisión](#fewer-bytes-on-the-wire)).
- **Un socket perdido que no pierde pedidos.** La sesión espera hasta 30 minutos a que el cliente se conecte de nuevo e inicie
  sesión. El manejador de `Login` del servidor llama a `reclaim`, y la conversación continúa en `Shopping`. Cada `Order` llega al
  servidor una sola vez y en orden, incluso un pedido que se perdió en tránsito.
- **Sin array de bytes para el mensaje completo.** El código generado escribe cada pack directamente en el búfer de envío del
  socket y lo lee directamente del búfer de recepción, una porción cada vez. Ninguno de los dos lados asigna memoria para un pack
  serializado completo, por eso un búfer de 256 bytes (el tamaño mínimo) puede transportar un pack de cualquier tamaño.
  `Catalog.photos` usa los dos búferes fijos de la conexión para enviar hasta 1 GB desde tu fuente hasta tu sumidero. Al mismo
  tiempo, los pedidos del cliente siguen circulando en la otra dirección.
- **Comprimido y cifrado con dos atributos.** `[Zstd, ChaCha20]` pone dos etapas en las fotos: Zstd comprime los bytes y después
  ChaCha20 los cifra, porción a porción, a medida que pasan por el búfer. El receptor ejecuta las dos etapas en orden inverso.
  El algoritmo de cifrado toma su clave del llavero de la sesión, y tu código agrega de antemano la misma clave en los dos lados.
  ChaCha20 por sí solo no autentica los bytes, por eso, para registros autenticados, pon `[Noise]` en la conexión en lugar de
  `[ChaCha20]`. Si pones `[Zstd]` en un pack corto como `Order`, que ocupa 787 bytes como máximo, AdHocAgent elimina la etapa de
  compresión con una advertencia. En un pack tan corto, la compresión solo agrega costo.
- **Llamadas junto a la conversación.** `ping` declara una solicitud y su respuesta en una línea. Cada llamada se ejecuta como un
  actor separado, por eso muchas llamadas pueden estar en curso al mismo tiempo. Cada `Pong` va al código que envió la solicitud.

La descripción declara solo lo que envía cada lado, y cada lado recibe lo que el otro lado puede enviar. Tu código define qué
significa un pack recibido y qué se inicia cuando la conversación entra en un estado. AdHoc genera todo el código que mueve los
bytes.

Cada una de estas funcionalidades necesita solo una línea más en la descripción:

- UDP con packs garantizados,
- retransmisores que no pueden leer lo que transportan,
- almacenes que guardan bytes que nunca analizan,
- un puerto para muchos servicios.

Consulta [El código que ya no escribes](#the-code-you-no-longer-write).

AdHocAgent comprueba los archivos de descripción que le das y no envía nada mientras la descripción tenga errores. El generador es
un servicio en la nube que escribe el código de cada programa en cada lenguaje que la descripción selecciona para ese programa.
Los lenguajes son C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart y Python. A petición, también puedes obtener el mismo
generador como un dispositivo de tu propia red. Entonces tus descripciones y el código generado se quedan en tu red.

**En esta página:** [Por dónde empezar](#where-to-start) · [Primeros pasos](#getting-started) ·
[Qué resuelve AdHoc](#what-adhoc-solves) · [Cómo se organiza AdHoc](#how-adhoc-is-organized) ·
[Por qué un protocolo binario y no HTTP](#why-a-binary-protocol-not-http) · [Packs que casi no cuestan nada](#packs-that-cost-almost-nothing) ·
[Conexiones virtuales](#virtual-connections-through-hosts-that-cannot-read) · [Por qué generar código a partir de una descripción](#why-generate-code-from-a-description) ·
[Soluciones listas para usar](#ready-solutions) · [Funcionalidades](#capabilities) · [Cuándo AdHoc no es la herramienta adecuada](#when-adhoc-is-not-the-right-tool) ·
[Más información](#learn-more)

**El manual completo:** [MANUAL.md](MANUAL.es-ES.md). Explica cómo escribir una descripción, qué crea el generador a partir de
ella y cómo funciona el código generado en tiempo de ejecución.

<a id="where-to-start"></a>
## Por dónde empezar

*Cuatro formas de empezar, según tu experiencia*

<details>
<summary>Eres nuevo en la programación de redes</summary>

Describes lo que tus programas se envían entre sí: las clases C# declaran los packs, y los atributos declaran quién envía qué y
cuándo. Nunca escribes un bucle de socket, un analizador ni código de reconexión, solo lo que tu programa hace con los datos que
recibe. [Primeros pasos](#getting-started), más abajo, te lleva de una carpeta vacía a código generado en cinco pasos. Después,
[Cómo se organiza AdHoc](#how-adhoc-is-organized) explica el resultado con tres imágenes y recorre la tienda de arriba, línea
por línea.

</details>

<details>
<summary>Ya escribiste código de red a mano</summary>

Conoces los serializadores para cada lenguaje, el switch de despacho, los id de solicitud, las colas de reconexión y reenvío, la
fragmentación y el enrutador delante del puerto. [El código que ya no escribes](#the-code-you-no-longer-write) muestra la línea
que reemplaza cada parte.
[La biblioteca de tiempo de ejecución](#the-runtime-generated-code-on-two-buffers-per-connection) muestra cómo se ejecuta el código generado: dos
búferes fijos para cada conexión y un evento cada vez en cada dirección. [Por qué un protocolo binario y no HTTP](#why-a-binary-protocol-not-http)
compara los bytes con un protocolo de texto. [Cuándo AdHoc no es la herramienta adecuada](#when-adhoc-is-not-the-right-tool)
indica lo que AdHoc no hace.

</details>

<details>
<summary>Escribes firmware para microcontroladores</summary>

Un host en C, C++ o Rust se ejecuta en un microcontrolador, incluso sin sistema operativo. Toma solo el núcleo de serialización
de la biblioteca de tiempo de ejecución, y la parte de red queda fuera. Obtienes los packs, la conversación con sus estados y los
roles y permisos, sobre tu propia UART, radio o pila de red. Un host recibe código solo para lo que usa su descripción: por
ejemplo, un pack sin campo de cadena no tiene código de cadenas. [Hosts en microcontroladores](MANUAL.es-ES.md#hosts-on-microcontrollers)
explica la configuración de compilación, tu propio transporte y el tamaño del código. [Enlaces serie](#serial-links-framing-that-recovers-after-a-damaged-byte)
muestra el entramado que se recupera después de un byte dañado.

</details>

<details>
<summary>Usas Protocol Buffers, Avro, OpenAPI o un esquema similar</summary>

No vuelvas a escribir tus mensajes.
[Un convertidor](#start-from-a-schema-you-already-have) convierte tu esquema en una descripción AdHoc desde la que puedes
empezar. Hay convertidores para estos formatos: OpenAPI y Swagger, Protocol Buffers y gRPC, Thrift, Avro, FlatBuffers, ASN.1,
FIX, ROS 2, MAVLink, DSDL, CRSF/MSP, CAN DBC, Matter y LwM2M.

</details>

AdHoc no extiende estos formatos y no es un formato más de la misma categoría. Un esquema de mensajes describe solo los mensajes.
Todas las demás operaciones sobre un mensaje, antes y después de su codificación, quedan en tu código o en otro framework. Una
descripción AdHoc declara también estas operaciones, y el generador escribe su código:

| | Un esquema de mensajes | Una descripción AdHoc |
|:--|:--|:--|
| **Qué describe** | los mensajes y las llamadas que los transportan | el sistema completo: los mensajes, los programas y sus lenguajes, las conexiones entre ellos, la conversación en cada conexión, las reglas de entrega |
| **Qué se genera** | la codificación de cada mensaje y los stubs de llamada | la capa de red de cada programa: transporte, despacho, la máquina de estados de la conversación, sesiones, entrega garantizada, flujos, compresión y cifrado, retransmisores, puertos compartidos.<br>AdHocAgent despliega este código en tus proyectos y conserva tu código. |
| **El orden de los mensajes** | no forma parte del esquema | una sola máquina de estados generada para los dos extremos. Un mensaje fuera de turno se rechaza antes de enviarse. |
| **Una conexión perdida** | no forma parte del esquema | la sesión espera y después continúa. Los packs que seleccionas llegan una sola vez y en orden. |
| **En la transmisión** | lo fija el formato: campos con etiqueta, texto o un esquema que el lector debe tener | solo valores, cada uno en los bits que necesita su rango declarado |
| **Memoria para un mensaje** | el mensaje completo, serializado en un array de bytes antes de enviarse y reunido completo antes de decodificarse | ninguna para el mensaje serializado. Un pack se escribe en el búfer del socket y se lee de él por porciones, a través de un búfer de tan solo 256 bytes. |
| **Una nueva versión** | se modifican los mismos mensajes | una nueva generación es un nuevo host. El host antiguo conserva su protocolo, y los dos hosts pueden usar un mismo puerto. |

La fila de la memoria es tan importante como la fila de la transmisión. Con Protocol Buffers y formatos similares, un mensaje está
dos veces en memoria en su camino. Una copia es el objeto, y la otra es el array de bytes completo en el que el objeto se serializa
o desde el que se analiza. En AdHoc, solo existe el objeto del pack, y sus bytes pasan por el búfer del socket una porción cada vez
([La biblioteca de tiempo de ejecución](#the-runtime-generated-code-on-two-buffers-per-connection)). Si el pack lee de
[tus propias estructuras](#packs-without-implementation-straight-into-your-own-structures), no existe ningún objeto del pack.

Como un esquema de mensajes declara solo los mensajes, un esquema convertido es solo un punto de partida. Sus mensajes se
convierten en packs. Después agregas lo que el esquema de origen no puede declarar: los hosts y sus lenguajes, las conexiones, los
estados de cada conversación, las sesiones y las cadenas de transformación.

La última fila de la tabla es también un límite: AdHoc no modifica un pack existente. Una nueva versión es un nuevo host, y esto
solo funciona para clientes que conoces. Si clientes que no conoces deben seguir funcionando mientras los mensajes cambian,
consulta [Cuándo AdHoc no es la herramienta adecuada](#when-adhoc-is-not-the-right-tool).

<a id="getting-started"></a>
## Primeros pasos

Estos cinco pasos te llevan de una carpeta vacía a código generado en tu propio proyecto. Cada paso tiene vínculos a los pasos de
la guía `GETTING_STARTED.md` que lo explican por completo, y la imagen usa los números de paso de esa guía.

![La primera ejecución, como una U de pasos numerados. La fila superior va de izquierda a derecha. Paso 2: el comando AdHocAgent con tu UUID volátil almacena el UUID como PersonalVolatileUUID en AdHocAgent.toml, junto al archivo ejecutable. Paso 4: ejecutas AdHocAgent sin argumentos en la carpeta de tu proyecto de descripción. Escribe la plantilla MyProtocolDescription.cs en esa carpeta, pero nunca sobre un archivo con ese nombre. Paso 5: compones tu protocolo. Editas ese archivo en tu IDE: packs y sus campos, hosts y sus lenguajes, conexiones, estados y ramas. El IDE comprueba el C# mientras escribes. Una flecha baja por el lado derecho hasta la fila inferior, que va de derecha a izquierda. Paso 6: AdHocAgent MyProtocolDescription.cs (con o sin la carpeta del archivo) agrega las tablas de numeración a la descripción. Llena la carpeta de recepción MyProtocolDescription con .description y con las carpetas de los hosts en InCS, InJAVA e InTS. Después escribe MyProtocolDescription.md y se detiene. Una nota dice que AdHocAgent lee un argumento con forma de UUID como un UUID y cualquier otro argumento como un archivo. AdHocAgent informa de un archivo que falta. Paso 7: agregas una ruta a {projects}/server/protocol/ y la marca de prohibido para los hosts que no usas. Después AdHocAgent MyProtocolDescription.md copia gen, lib y LICENSE-GRANT.md del host en esa carpeta. Esa carpeta es solo para código generado.](docs/img/dev-02-first-run.es-ES.svg)

1. **Instala.** Instala el SDK de .NET 10 y un IDE de C#. Después instala AdHocAgent con un comando:
   - en Linux y macOS: `curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash`
   - en Windows, en PowerShell: `irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex`

   También puedes descargar una compilación lista de la [página de Releases](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases),
   o compilar AdHocAgent desde este repositorio.
   → [Paso 1](GETTING_STARTED.es-ES.md#step-1-install-net-and-adhocagent)
2. **Obtén tu UUID volátil personal.** Publica un mensaje en la categoría
   [Sign-Up de Discussions](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up). Después llega a tu dirección
   de correo de GitHub una invitación a tu repositorio privado, y el repositorio muestra tu UUID volátil. Almacena el UUID una sola
   vez: `AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`. → [Paso 2](GETTING_STARTED.es-ES.md#step-2-get-your-personal-volatile-uuid)
3. **Crea el proyecto de descripción y obtén la plantilla.** Crea una biblioteca de clases C# que conozca el vocabulario de AdHoc.
   Para ello, agrega [`Meta.cs`](src/Meta.cs) a la biblioteca o agrega una referencia a `AdHocAgent.dll`. Así tu IDE comprueba la
   descripción mientras escribes. En la carpeta del proyecto, ejecuta `AdHocAgent` sin argumentos. Escribe la plantilla
   `MyProtocolDescription.cs`, pero nunca sobre un archivo con ese nombre. La plantilla pasa todas las comprobaciones sin cambios.
   → [Paso 3](GETTING_STARTED.es-ES.md#step-3-create-the-description-project), [Paso 4](GETTING_STARTED.es-ES.md#step-4-get-the-template)
4. **Compón tu protocolo.** Declara los packs y sus campos, los hosts y sus lenguajes, y las conexiones con sus estados y ramas.
   El IDE comprueba el C# mientras escribes. AdHocAgent comprueba las reglas de AdHoc en el paso siguiente.
   → [Paso 5](GETTING_STARTED.es-ES.md#step-5-compose-your-protocol)
5. **Genera y despliega.** Ejecuta `AdHocAgent .\MyProtocolDescription.cs`. Comprueba la descripción, agrega las tablas de
   numeración, sube la descripción y recibe el código de cada host. En la primera ejecución, también escribe el archivo de
   instrucciones `MyProtocolDescription.md` y se detiene. En este archivo, agrega una ruta al final de la línea de cada host que
   usas. Una ruta es un vínculo Markdown a una carpeta de tu proyecto. Agrega `⛔` al final de las líneas de los demás hosts:

   ```markdown
   - 📁[InCS](/{work}/MyProtocolDescription/InCS)
   	- 📁[Client](/{work}/MyProtocolDescription/InCS/Client) ⛔
   	- 📁[Server](/{work}/MyProtocolDescription/InCS/Server) [](/{projects}/server/protocol/)
   ```

   Después ejecuta `AdHocAgent .\MyProtocolDescription.md`. AdHocAgent copia `gen`, `lib` y el archivo de licencia de `Server` en
   `{projects}\server\protocol\`. Agrega `protocol/gen` y `protocol/lib` a las carpetas de código fuente de tu compilación. A
   partir de entonces, cada generación usa las mismas rutas para el despliegue. → [Paso 6](GETTING_STARTED.es-ES.md#step-6-generate-the-first-code),
   [Paso 7](GETTING_STARTED.es-ES.md#step-7-deploy-the-first-code-into-your-project)

> [!IMPORTANT]
> - Da a AdHocAgent solo tus archivos de descripción. No le des `Meta.cs`: el vocabulario está integrado en AdHocAgent.
> - Dirige la ruta de cada host a una carpeta que contenga solo código generado, por ejemplo una carpeta `protocol` junto a tu
>   código fuente.

<a id="start-from-a-schema-you-already-have"></a>
### Empezar a partir de un esquema que ya tienes

Si otro lenguaje de esquemas ya describe tus mensajes, empieza con un convertidor. La organización AdHoc-Protocol tiene
[convertidores listos para usar](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol) que convierten un esquema así en
una descripción AdHoc, y cada convertidor es un repositorio de código abierto separado. En el paso 4, usa el resultado en lugar de
la plantilla. El resultado es un punto de partida que mejoras a mano, no un protocolo terminado. Examina lo que escribió el
convertidor y después agrega lo que el esquema de origen no puede declarar, por ejemplo hosts y lenguajes, estados de conexión,
sesiones y cadenas de transformación.

| Convertidor | Lee | Dónde se encuentran estos esquemas |
|:--|:--|:--|
| [OpenAPI-to-AdHoc](https://github.com/AdHoc-Protocol/OpenAPI-to-AdHoc) | documentos OpenAPI 3.x y Swagger 2.0 | API REST |
| [Protobuf-to-AdHoc](https://github.com/AdHoc-Protocol/Protobuf-to-AdHoc) | Protocol Buffers `.proto` y servicios gRPC | servicios RPC |
| [Thrift-to-AdHoc](https://github.com/AdHoc-Protocol/Thrift-to-AdHoc) | Apache Thrift IDL | servicios, la pila de Hadoop |
| [Avro-to-AdHoc](https://github.com/AdHoc-Protocol/Avro-to-AdHoc) | esquemas y protocolos de Apache Avro (`.avsc`, `.avpr`) | canalizaciones de datos, Kafka |
| [FlatBuffers-to-AdHoc](https://github.com/AdHoc-Protocol/FlatBuffers-to-AdHoc) | esquemas FlatBuffers (`.fbs`) | juegos, Apache Arrow |
| [ASN1-to-AdHoc](https://github.com/AdHoc-Protocol/ASN1-to-AdHoc) | módulos ASN.1, incluidas las operaciones X.880 | telecomunicaciones, PKI, X.500 |
| [FIX-to-AdHoc](https://github.com/AdHoc-Protocol/FIX-to-AdHoc) | esquemas FIX SBE y diccionarios QuickFIX | trading electrónico |
| [ROS2-to-AdHoc](https://github.com/AdHoc-Protocol/ROS2-to-AdHoc) | interfaces `.msg`, `.srv` y `.action` de ROS 2 | robótica |
| [MAVLink-to-AdHoc](https://github.com/AdHoc-Protocol/MAVLink-to-AdHoc) | XML de dialectos MAVLink | drones, pilas de vuelo |
| [DSDL-to-AdHoc](https://github.com/AdHoc-Protocol/DSDL-to-AdHoc) | DSDL de OpenCyphal y DroneCAN | buses de vehículos |
| [CRSF-MSP-to-AdHoc](https://github.com/AdHoc-Protocol/CRSF-MSP-to-AdHoc) | encabezados de firmware CRSF y MSP | enlaces de radiocontrol, controladores de vuelo |
| [DBC-to-AdHoc](https://github.com/AdHoc-Protocol/DBC-to-AdHoc) | bases de datos CAN de Vector (`.dbc`) | buses CAN de automoción |
| [Matter-to-AdHoc](https://github.com/AdHoc-Protocol/Matter-to-AdHoc) | XML de clústeres de Matter (CSA) | dispositivos de hogar inteligente |
| [LwM2M-to-AdHoc](https://github.com/AdHoc-Protocol/LwM2M-to-AdHoc) | XML de objetos OMA LwM2M | gestión de dispositivos IoT |

Cada convertidor tiene el topic de GitHub [`adhoc-converter`](https://github.com/topics/adhoc-converter).
→ MANUAL: [Descripciones desde otros lenguajes de esquema](MANUAL.es-ES.md#descriptions-from-other-schema-languages)

<a id="what-adhoc-solves"></a>
## Qué resuelve AdHoc

*El código que un sistema en red necesita además de su propia lógica, y las declaraciones que reemplazan este código*

La mayor parte del código de un sistema en red no es lógica de negocio, sino código que mueve datos:

- serializadores y analizadores en cada lenguaje,
- un switch de despacho en cada conexión,
- comprobaciones de que un mensaje puede llegar ahora,
- reconexión y repetición,
- retransmisión en enlaces que pierden datos,
- enrutadores delante de los puertos,
- ramas por versión,
- proxies que analizan y codifican de nuevo,
- fragmentación para cargas útiles demasiado grandes para la memoria.

Los programadores escriben todo este código a mano, por separado en cada lado y en cada lenguaje, y solo su disciplina mantiene
sincronizados los lados. En AdHoc, declaras lo que necesitas, y el generador escribe este código para cada lado y cada lenguaje.

![Código de infraestructura escrito a mano comparado con las declaraciones de AdHoc. A la izquierda hay una pila gris alta de once bloques, con el título «Escrito a mano: por mensaje, por lado, por lenguaje». Detrás de la pila hay dos copias desplazadas. La pila tiene una pestaña para cada lenguaje: C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart y Python. Los bloques, de arriba abajo, son estos. Un codificador y un decodificador para cada mensaje. Un switch de despacho e indicadores «¿puede llegar esto ahora?». Id de correlación y un mapa de llamadas pendientes. Reconexión, restauración de la sesión y una cola de reenvío. Números de secuencia, confirmaciones y una ventana de retransmisión. Fragmentación y archivos temporales para cargas útiles grandes. Envoltorios de compresión y de cifrado. Un almacén que descifra, decodifica y codifica de nuevo. Un proxy que analiza y guarda las claves. Un enrutador delante, o un puerto para cada servicio. Un campo de versión con ramas if (version >= 3). Una nota bajo la pila dice que todo esto se multiplica por los dos lados de cada conexión y se mantiene sincronizado a mano. A la derecha hay una tarjeta naranja con el título «Declarado una vez: una línea en la descripción». Tiene una línea para cada bloque, y una flecha une cada bloque con su línea. Las líneas son estas. class Order { [MinMax(1, 100)] byte quantity; }. [L____________<Shopping, Login>] struct Start { }. (L____________, Pong) ping(Ping req). [Resumable(30 * 60)] y Resumable<Client, Order>. [UDP<Samples>(10 * 60)]. [S(200_000)] Stream feed. [Zstd, ChaCha20]. [ToStream<FromCamera>] Snapshot snapshot. VirtuallyConnects<Operator, Fleet, Edge>. Multiplex<(Telemetry, TelemetryV2, Console)>. struct VehicleV2 : Host, una nueva generación. Una flecha va de la tarjeta a una banda amarilla en la parte inferior. La banda dice: generado para cada host, en cada lenguaje de ese host, con los mismos bytes en la transmisión. Tu código define qué significa un pack y qué inicia un estado, en puntos de inyección que conserva la fusión inteligente.](docs/img/readme-hand-vs-declared.es-ES.svg)

<a id="the-code-you-no-longer-write"></a>
### El código que ya no escribes

| Qué necesita el sistema | Escrito a mano | Declarado en AdHoc | Más |
|:--|:--|:--|:--|
| **Mensajes como bytes, en cada lenguaje** | un codificador y un decodificador para cada mensaje y lenguaje, sincronizados mediante pruebas | `class Order { long item; [MinMax(1, 100)] byte quantity; }`: el código de los dos extremos, en cada lenguaje de cada host. `quantity` usa 7 bits en la transmisión. | [Bytes diseñados](#designed-bytes-encodings-that-follow-your-declarations) |
| **Despacho y orden de los mensajes** | un switch sobre un campo de tipo, e indicadores que cada manejador comprueba, en los dos lados | `[L____________<Shopping, Login>] struct Start { }`: una máquina de estados, generada para los dos extremos. Un pack que el estado no permite se rechaza. | [Conversaciones](#conversations-connections-actors-states-rpc) |
| **Solicitudes y respuestas** | id de correlación, un mapa de llamadas pendientes, limpieza | `(L____________, Pong) ping(Ping req);`: la respuesta se comprueba según el estado y va al código que envió la solicitud | [Conversaciones](#conversations-connections-actors-states-rpc) |
| **Una conexión caída** | reconexión, restauración de la sesión, confirmaciones, una cola de reenvío, eliminación de duplicados | `[Resumable(30 * 60)]` suspende una sesión perdida durante hasta 30 minutos. `Resumable<Client, Client.Order>` hace que los pedidos lleguen una sola vez y en orden. | [Sesiones](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **Enlaces de radio con pérdidas** | números de secuencia, confirmaciones, una ventana de retransmisión | `[UDP<Samples>(10 * 60)]`: sobre UDP, todos los packs excepto las muestras son garantizados | [Sesiones](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **Cargas útiles grandes y en vivo** | cuerpos completos en memoria, archivos temporales, fragmentación a mano | `[S(200_000)] Stream feed;`: hasta el límite que declaras (aquí 200 000 bytes). Los datos van desde tu fuente hasta tu sumidero a través de los dos búferes fijos de la conexión, y nunca están completos en memoria. | [Flujos](#streams-any-size-through-fixed-buffers) |
| **Compresión y cifrado** | código envoltorio en cada punto de llamada | `[Zstd, ChaCha20]` en un pack, en un campo que contiene un pack, una cadena o un `Stream`, o en una conexión completa | [Cadenas de transformación](#transform-chains-compression-and-encryption-as-attributes) |
| **Almacenes y archivos históricos** | descifrar, decodificar, almacenar y codificar de nuevo a la salida. Como resultado, el almacén necesita el esquema y las claves. | `[ToStream<FromCamera>] Snapshot snapshot;`: el almacén recibe bytes sin procesar que nunca analiza. `[FromStream<…>]` los reenvía, y el extremo remoto recibe el `Snapshot`. | [Trims](#trims-stores-that-keep-bytes-they-never-parse) |
| **Puertas de enlace y proxies** | un proxy que analiza y serializa de nuevo, guarda las claves y se debe compilar de nuevo después de cada cambio | `VirtuallyConnects<Operator, Fleet, Edge>`: un retransmisor generado en `Edge` reenvía los bytes y no los decodifica | [Conexiones virtuales](#virtual-connections-and-relays-middle-tiers-that-cannot-read) |
| **Muchos servicios en un puerto** | un enrutador delante, o un puerto para cada servicio | `Multiplex<(Telemetry, TelemetryV2, Console)>`: el primer byte de un socket selecciona la conexión. Con `HTTP<Host>` dentro, el mismo puerto también atiende la página y el WebSocket para un navegador | [Multiplexación](#multiplexing-one-port-many-peers-many-generations) |
| **Versiones ya desplegadas** | un campo de versión e `if (version >= 3)` en cada manejador | una nueva generación es un nuevo host con su propia conexión. El host antiguo queda congelado. Los dos hosts usan un mismo puerto. | [Evolución](#evolution-a-new-generation-is-a-new-host) |
| **El protocolo propio de un clúster** | un segundo protocolo interno para el tráfico entre los servidores del clúster | `Connects<Fleet, Fleet>`: dos hosts de un mismo tipo, junto a sus clientes | [Solución lista para usar R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) |
| **Tu código después de la regeneración** | copiar y pegar en cada nueva versión, y suposiciones sobre qué programas rompe una edición | los puntos de inyección y la fusión inteligente conservan tu código, con copias de seguridad. `AdHocAgent .\MyProtocol.cs~` nombra los hosts a los que afecta una edición. | [Despliegue](#deployment-routes-smart-merge-backups) · [Informe de impacto](#impact-report-which-hosts-an-edit-reaches) |

Solo escribes el código que nadie más puede escribir:

- qué significa un pack recibido,
- qué se inicia cuando la conversación entra en un estado,
- qué hace un tiempo de espera,
- tus propias estructuras de datos.

AdHoc también puede serializar directamente desde estas estructuras, sin copiarlas a objetos generados
([Hosts](#hosts-generated-objects-or-your-own-structures)).

Un pack no es solo para la red. El código generado que envía packs a través de una conexión también puede escribirlos en tu propio
formato de almacenamiento y leerlos de nuevo.

<a id="where-adhoc-pays-off"></a>
### Dónde compensa usar AdHoc

![Las mismas declaraciones en tres mundos. Hay tres columnas de problemas cotidianos, y cada problema tiene el número de su solución lista para usar. Columna 1, dispositivos sobre el terreno, con C, C++, Rust, Go, C# o Java en los dispositivos. Cada byte cuesta tiempo en el aire (R13). Ningún evento se pierde en un corte (R4). Comandos seguros, muestras actualizadas (R5). Generaciones, sin campo de versión (R2). Actualizaciones OTA de cualquier tamaño (R10). Solo se mueve si está armado (R14). Video que cede el paso a las alertas (R19). Enlaces serie que se resincronizan (R22). Columna 2, backends y clústeres, con servidores en cualquier lenguaje excepto TypeScript. Un puerto público, muchos servicios (R3). Protocolo de clúster en el mismo puerto (R16). Almacenar bytes que no puede leer (R1). Comprimir una vez, distribuir en abanico (R11). Auditoría sin la carga útil (R17). Cada rol ve sus propios mensajes (R12). Ingesta en tus estructuras (R15). Un pack, muchos destinatarios (R20). Almacenar y difundir al mismo tiempo (R21). Columna 3, aplicaciones y navegadores, con clientes en cada lenguaje. Paneles en vivo, envío en las dos direcciones (R7). Trabajos con progreso, cancelación y plazo (R8). Suscripciones con concesiones (R9). Salas, presencia, turnos (R18). Hosts privados a través de una puerta de enlace (R6). Los pedidos sobreviven a una red poco fiable (R4). Video, con comandos que nunca esperan (R19). Un tic para cada jugador (R20). Bajo las columnas, una barra naranja (una descripción, un archivo C#) alimenta una barra amarilla (código generado en diez lenguajes, un protocolo, los mismos bytes). La barra amarilla alimenta las tres columnas. Una nota al pie dice: dispositivos (firmware, puertas de enlace, PC industriales, computadoras de vehículos) en C, C++, Rust, Go, C# o Java. Un host TypeScript siempre inicia la conexión.](docs/img/readme-domains.es-ES.svg)

El mismo pequeño conjunto de declaraciones resuelve problemas en dispositivos, en backends y en aplicaciones. Cada problema de
abajo tiene una [solución lista para usar](#ready-solutions) que da la declaración, el comportamiento en tiempo de ejecución y los
límites:

- **Dispositivos sobre el terreno.** [Telemetría en muy pocos bytes](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
  [ningún evento perdido en un corte de la red móvil](#r4-a-client-that-never-loses-an-order-or-an-event) ·
  [UDP que garantiza los packs importantes](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
  [generaciones de firmware sin campos de versión](#r2-versioning-without-version-fields) ·
  [actualizaciones OTA de cualquier tamaño](#r10-files-media-and-ota-updates-of-any-size-resumable) ·
  [ningún comando fuera de orden](#r14-protocol-enforced-workflows-no-command-out-of-order). En el lado del dispositivo, el host es
  un firmware, una puerta de enlace, un PC industrial, una computadora de vehículo o una computadora portátil de servicio. Está
  escrito en C, C++, Rust, Go, C# o Java.
- **Backends y clústeres.** [Un puerto público](#r3-one-public-port-for-many-services) ·
  [una malla de clúster en el mismo puerto](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
  [almacenamiento de objetos que guarda bytes que no puede leer](#r1-object-storage-that-keeps-bytes-it-cannot-read) ·
  [un broker de logs que comprime una vez](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
  [una capa de auditoría que no ve la carga útil](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
  [hosts que solo saben lo que necesitan](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
  [ingesta en tus propias estructuras](#r15-ingest-straight-into-your-own-data-structures).
- **Aplicaciones y navegadores.** [Paneles en vivo](#r7-live-dashboards-and-consoles-in-the-browser) ·
  [trabajos largos](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
  [suscripciones con distribución en abanico](#r9-fan-out-subscriptions-with-leases) ·
  [chat y colaboración](#r18-chat-and-collaboration-rooms-presence-turn-taking) ·
  [una puerta de enlace que nunca necesita actualizar el esquema](#r6-a-gateway-that-never-needs-a-schema-update).

AdHoc está hecho para sistemas que envían grandes cantidades de datos entre pares que tú despliegas y puedes enumerar. Áreas de uso
típicas son el trading y los datos de mercado, los servidores de juegos, la telemetría y el IoT, y la adquisición de datos
industriales y científicos. Otras áreas típicas son la analítica en tiempo real, el envío de multimedia en flujo, las
telecomunicaciones, los sistemas de back-office y los servicios que se comunican entre sí. El propio protocolo de AdHoc (el enlace
entre AdHocAgent y el generador) también es una descripción AdHoc: [`AdhocProtocol.cs`](AdhocProtocol.cs).
[Cuándo AdHoc no es la herramienta adecuada](#when-adhoc-is-not-the-right-tool) indica dónde AdHoc es la elección equivocada.

<a id="how-adhoc-is-organized"></a>
## Cómo se organiza AdHoc

*Canalización: **descripción → AdHocAgent → generador → código por host → despliegue → tiempo de ejecución** · Modelo: **proyecto →
host → conexión → actor → estado → rama → pack → campo → bytes***

Tres imágenes explican AdHoc en su conjunto:

- la canalización, que convierte una descripción en código,
- el modelo, que muestra las partes de una descripción,
- la biblioteca de tiempo de ejecución, sobre la que se ejecuta el código generado.

Después de las tres imágenes, se explica línea por línea una descripción completa.

<a id="the-pipeline-a-description-in-code-for-every-host-out"></a>
### La canalización: entra una descripción, sale código para cada host

![La canalización de AdHoc como una U. Tu computadora está a la izquierda, y la nube de AdHoc está a la derecha. La fila superior va hacia el servidor. 1: el archivo de descripción MyProtocol.cs, un archivo C# normal en un proyecto .NET, que tu IDE comprueba. 2: AdHocAgent. Compila el archivo con Roslyn y comprueba las reglas de AdHoc. Se detiene en el primer error y escribe las tablas de numeración de vuelta en el archivo. Una flecha con la etiqueta «subida: descripción + UUID» va a la nube. Su nota dice «nada sale de tu máquina hasta que la descripción pase las comprobaciones». 3: el generador, un servicio en la nube. Crea código para cada host en cada lenguaje de ese host, en diez lenguajes, de C a Python. La fila inferior vuelve. 4: la carpeta de recepción, con una carpeta para cada lenguaje y cada host. Una carpeta de host contiene gen, lib y demo. 5: el despliegue, que controla MyProtocol.md. Dirige los archivos a tus carpetas, conserva tu código con la fusión inteligente y hace copias de seguridad con scripts de restauración. 6: tus proyectos. Compilas cada proyecto a partir de gen, lib y tu código. Una flecha discontinua va de tus proyectos de vuelta a la descripción, con el texto: ¿cambió la descripción? Ejecuta de nuevo los pasos 2-5. Abajo, en tiempo de ejecución, un Server en C# y un Client en TypeScript se envían packs entre sí como bytes a través de una conexión. Los colores muestran el propietario: naranja es tuyo, gris es AdHocAgent, morado es el servicio AdHoc, amarillo es generado.](docs/img/dev-01-pipeline.es-ES.svg)

| Paso | Dónde | Qué ocurre |
|:--|:--|:--|
| **1. Descripción** | tu IDE | Un archivo C# normal en un proyecto .NET. Lo escribes con el vocabulario de AdHoc de [`Meta.cs`](src/Meta.cs): `Host`, `Connects<L, R>`, atributos de rama y atributos de campo. Tu IDE lo compila y lo comprueba mientras escribes. |
| **2. AdHocAgent** | tu computadora | AdHocAgent compila la descripción con Roslyn, la comprueba con todas las reglas de AdHoc y se detiene en el primer error. No envía nada desde tu computadora mientras la descripción tenga errores.<br>AdHocAgent también escribe las **tablas de numeración** de vuelta en el archivo: las identidades de los packs, hosts, conexiones, actores y estados. |
| **3. Generador** | la nube de AdHoc o, a petición, un dispositivo de tu red | AdHocAgent inicia sesión con tu UUID volátil personal y sube la descripción. El generador escribe el código de cada host, en cada lenguaje de ese host.<br>El dispositivo ejecuta el mismo generador, y tus descripciones y el código generado se quedan en tu red. |
| **4. Carpeta de recepción** | tu computadora | Una carpeta para cada lenguaje (`InCS`, `InJAVA`, `InTS`) que contiene una carpeta para cada host en ese lenguaje. Una carpeta de host contiene `gen/` (el código del protocolo), `lib/` (la biblioteca de tiempo de ejecución) y `LICENSE-GRANT.md`. |
| **5. Despliegue** | tus proyectos | Un archivo de instrucciones Markdown dirige los archivos recibidos a tus proyectos. La **fusión inteligente** traslada a los archivos nuevos tu código de los **puntos de inyección**. Antes de que un despliegue sobrescriba o elimine archivos, AdHocAgent hace copias de seguridad de ellos, con scripts de restauración. |
| **6. Tiempo de ejecución** | tus programas | Cada host es tu programa. Lo compilas a partir del código generado, la biblioteca de tiempo de ejecución y tu código. |

Cuando la descripción cambia, repite los pasos 2 a 5. Antes de hacerlo, `AdHocAgent .\MyProtocol.cs~` puede decirte a qué hosts
afecta el cambio ([Informe de impacto](#impact-report-which-hosts-an-edit-reaches)).

→ MANUAL: [La canalización](MANUAL.es-ES.md#the-pipeline-from-a-description-to-running-code) · [AdHocAgent](MANUAL.es-ES.md#adhocagent) ·
[Qué genera AdHoc para cada host](MANUAL.es-ES.md#what-adhoc-generates-for-each-host) ·
[Despliegue y fusión inteligente](MANUAL.es-ES.md#deployment-and-smart-merge)

<a id="the-model-nine-layers-from-the-project-down-to-the-bytes"></a>
### El modelo: nueve capas, desde el proyecto hasta los bytes

![El modelo de AdHoc como una escalera de nueve capas, de arriba abajo. Cada capa muestra la construcción C# que la declara. Proyecto: interface Telemetry, el sistema completo. Host: struct Sensor : Host, un programa y sus lenguajes. Conexión: interface Link : Connects<Sensor, Collector>, el enlace entre dos hosts. Actor: interface Name : Actor, una conversación (muchas se ejecutan al mismo tiempo). Estado: struct Idle { }, un paso que indica quién puede enviar qué ahora. Rama: [L____________<Waiting, Sensor.Reading>], los packs que un lado puede enviar y el estado siguiente. Pack: class Reading, la unidad que se transmite. Campo: [MinMax(-40, 125)] short celsius, un valor tipado que se identifica por su posición. Bytes: una tira con un id de transmisión y después los campos. Unos corchetes agrupan los peldaños en tres grupos: topología (quién existe, quién habla), conversación (qué se puede enviar y cuándo) y datos (qué se envía). Dos flechas moradas discontinuas terminan en el peldaño del pack. Una sale del peldaño de la rama, con la etiqueta «selecciona packs». La otra sale del peldaño del host, con la etiqueta «declara packs (o lo hace el proyecto)». Una nota dice: una rama no contiene packs. Selecciona packs que se declaran en el proyecto o en un host, fuera de todas las conexiones.](docs/img/dev-01-model-layers.es-ES.svg)

| | Capa | Se declara como | Qué es |
|:--|:--|:--|:--|
| **Topología** | Proyecto | una `interface` de nivel superior en un espacio de nombres | el sistema completo y el protocolo de todas sus partes |
| | Host | `struct Server : Host`, con sus lenguajes en el comentario de documentación | un programa del sistema |
| | Conexión | `interface Link : Connects<Client, Server>` | el enlace entre dos hosts y todo lo que se envía a través de él |
| **Conversación** | Actor | los estados del cuerpo de una conexión, o `interface Job : Actor` | una conversación independiente. Muchos actores pueden ejecutarse al mismo tiempo en una conexión. |
| | Estado | un `struct` vacío | un paso de una conversación: qué packs puede enviar ahora cada lado |
| | Rama | un atributo en un estado: `[L____________<Next, Packs>]`, `[____________r<Packs>]` | los packs que un lado puede enviar en el estado y el estado que sigue después de enviar el pack |
| **Datos** | Pack | una `class` | la unidad que se envía, se recibe o se almacena |
| | Campo | un campo de instancia: `[MinMax(-40, 125)] short celsius;` | un valor tipado dentro de un pack |
| | Bytes | generado | el id de transmisión del pack y después sus campos |

La escalera es más que un anidamiento de capas. También se aplican dos reglas:

- **Los packs son datos.** Declaras los packs en el proyecto o en un host, fuera de todas las conexiones, y una rama solo hace
  referencia a ellos. Si una rama envía un pack, el pack recibe un **id de transmisión**: el número que va delante del pack en la
  transmisión. Un pack que ninguna rama envía puede seguir siendo el tipo de un campo.
- **Los campos se identifican por su posición, y los nombres no se envían.** Un campo tampoco tiene etiqueta. El generador mantiene
  dos secuencias de campos:
  - tipos primitivos individuales (números, `bool`, enumeraciones, Value Packs: packs que son valores),
  - cadenas, colecciones, campos de tipo pack y campos anulables.

  El orden de los campos en cada secuencia es el formato de transmisión, y las identidades de los packs y los hosts están en las
  tablas de numeración. Por esta razón, si renombras un pack o un host con el IDE, nada cambia en la transmisión:

  ```csharp
  class Position { float lat; float lon; }                 // desplegado
  class Position { float lon; float lat; }                 // ✗ otro pack: cada extremo lee la latitud del otro como longitud
  class Position { float lat; string? name; float lon; }   // ✗ otro pack: un campo nuevo, en cualquier posición
  class Place    { float lat; float lon; }                 // ✓ renombrado en el IDE: el mismo pack en la transmisión
  ```

→ MANUAL: [El modelo](MANUAL.es-ES.md#the-model-from-the-project-down-to-the-bytes) ·
[De las construcciones de C# a las entidades de AdHoc](MANUAL.es-ES.md#from-c-constructs-to-adhoc-entities) ·
[Qué cambia el formato de transmisión y qué no](MANUAL.es-ES.md#what-changes-the-wire-and-what-does-not) ·
[Glosario](MANUAL.es-ES.md#glossary-of-adhoc-terms)

<a id="the-runtime-generated-code-on-two-buffers-per-connection"></a>
### La biblioteca de tiempo de ejecución: código generado sobre dos búferes por conexión

![Un host en tiempo de ejecución, en tres capas. Arriba, tu código llama a send(pack) y tiene tus manejadores. En el medio está el código generado. Tiene una cola de envío de packs, un transmisor y un receptor. El receptor asigna el id a un manejador de pack y lee los campos en su lugar. El código generado también tiene la conexión con su actor en su estado actual, con ranuras #region para tu código. Abajo está la biblioteca de tiempo de ejecución. Tiene el transporte (TCP, WebSocket o UDP) con un búfer de envío y un búfer de recepción de bufferSize bytes, y el socket. El bucle de envío empieza en el socket, que pide bytes. Pasa por el transmisor y vuelve al socket. El transmisor escribe el id y los campos del primer pack de la cola en el búfer de envío. El bucle de recepción va del socket, a través del búfer de recepción y del receptor, al actor y a tus manejadores. Un pack va al host par en fragmentos del tamaño del búfer: fragmento 1, fragmento 2, fragmento 3. Nunca es un único array de bytes. Una leyenda dice que cada bucle procesa un evento cada vez y lo completa. Los dos bucles pueden ejecutarse en hilos distintos. Un manejador que se bloquea detiene su bucle. El pie de figura dice: en esta ruta, la memoria residente es de 2 búferes por conexión y un pequeño estado del serializador y del analizador. Esto vale para todos los tamaños de pack. La memoria adicional es para los objetos de packs concretos, el diario de entrega garantizada y los contextos de los códecs.](docs/img/dev-01-runtime.es-ES.svg)

- **El socket extrae los bytes que se envían.** `send(pack)` solo pone el pack en la cola. Cuando el socket puede aceptar bytes, el
  transmisor generado escribe el id y los campos del pack directamente en el búfer de envío. El siguiente llenado continúa donde se
  detuvo el anterior, si es necesario en el medio de un campo. Un pack nunca existe como un único array de bytes.
- **El receptor empieza con los primeros bytes.** El receptor lee el id del pack y selecciona el manejador generado de ese pack,
  que lee los campos en su lugar del búfer de recepción. Si el búfer termina en el medio de un valor, la parte que llegó espera en
  un pequeño estado del analizador.
- **La memoria no aumenta con el tamaño del pack.** Una conexión tiene un búfer de envío, un búfer de recepción y un pequeño estado.
  Tu código fija el tamaño de los búferes (en C#, el valor predeterminado es 1024 bytes). Un mensaje de estado de 64 bytes y un `Stream` de un
  gigabyte pasan por los mismos dos búferes. Los objetos de los packs, el diario de entrega garantizada y los contextos de las etapas
  de compresión y de cifrado se cuentan aparte.
- **Dos bucles, un evento cada vez.** Cada dirección procesa sus eventos (packs y tiempos de espera) uno cada vez, y completa cada
  evento antes del siguiente. Los manejadores de una dirección nunca compiten entre sí y no necesitan bloqueos. Solo el estado que
  comparten las dos direcciones necesita coordinación.
- **`send` devuelve un booleano. Compruébalo.** `true` significa que el pack está en la cola de envío. `false` significa que el pack
  no entró en la cola y no se enviará. Lo más frecuente es que la cola esté llena. La conexión también puede estar cerrada o
  cerrándose. No ignores nunca `false`. A veces lo correcto es esperar en un bucle hasta que la cola tenga una ranura libre. Si la
  conexión se cierra, deja de esperar. Hazlo solo en un hilo propio, nunca dentro de un manejador. En muchas bibliotecas de tiempo
  de ejecución (Java, TypeScript, un host sin sistema operativo), el hilo que ejecuta los manejadores de una conexión también envía
  sus bytes. Un manejador que espera una ranura libre se espera a sí mismo, y el proceso se cuelga.
- **Una ráfaga de packs viaja como un solo pack.** La cola de envío tiene un número fijo de ranuras (`[SendQueue]`: 128 de forma
  predeterminada, 32 en TypeScript y Dart). Algunos eventos producen de golpe una avalancha de packs: un jugador se
  teletransporta a una multitud, un cliente se reconecta con mil suscripciones, un recorrido encuentra muchos cambios. No entregues
  esa avalancha a `send` pack por pack, y no alargues la cola por un pico poco frecuente. Detecta estos eventos al diseñar el
  protocolo y declara un pack que lleve toda la avalancha en sus colecciones, un array por cada categoría de elemento. Este pack ocupa
  una ranura de la cola, y su id se envía una sola vez. Por grande que sea, pasa por el búfer de envío en porciones, como cualquier
  otro pack.

El programa de un host tiene cuatro partes:

- el código generado, que cada generación reemplaza,
- la biblioteca de tiempo de ejecución, que se copia sin cambios,
- tu código en los puntos de inyección, que la fusión inteligente conserva,
- tu código alrededor del código generado, que sigue siendo tuyo.

Consulta [Qué escribes tú y qué se genera](#what-you-write-and-what-is-generated).
[Lectura en el lugar, memoria constante](#read-in-place-constant-memory) compara este modelo con los cuerpos de texto completos.
[El motor de tiempo de ejecución](#the-runtime-engine-bytes-pulled-through-two-buffers) explica la temporización y los hilos.

→ MANUAL: [El modelo de tiempo de ejecución: un búfer por dirección](MANUAL.es-ES.md#the-runtime-model-one-buffer-per-direction) ·
[El código generado y tu código en tiempo de ejecución](MANUAL.es-ES.md#generated-code-and-your-code-at-runtime)

<a id="what-a-description-looks-like"></a>
### Cómo es una descripción

La [tienda del principio de esta página](#adhoc) es una descripción completa que pasa todas las comprobaciones de AdHocAgent. La
lista siguiente muestra en qué se convierte cada parte y qué ocurre en tiempo de ejecución:

![En qué se convierte la descripción Shop. A la izquierda está la descripción en forma abreviada, sin llaves, comentarios de documentación ni tablas de numeración. Es una tarjeta de código naranja con el título «Shop.cs: todo el sistema» y siete marcadores numerados. 1: struct Client : Host, InTS e InCS. 2: struct Server : Host, InJAVA. 3: [MinMax(1, 100)] byte quantity en class Order. 4: [Resumable(30 * 60)] en interface Link : Connects<Client, Server>. 5: el atributo de rama del estado Start, [L____________<Shopping, Client.Login>]. 6: la línea RPC (L____________, Pong) ping(Ping req). 7: interface Orders : Resumable<Client, Client.Order>. A la derecha está lo que se genera y lo que ocurre en tiempo de ejecución. Arriba hay tres tarjetas amarillas de hosts: Client en TypeScript, Client en C#, Server en Java. Cada tarjeta tiene los packs, la conexión Link, su máquina de estados y el actor ping. En el medio hay una máquina de estados, que se genera en los dos hosts. Desde Start, Login del cliente lleva a Shopping. En Shopping, un bucle para Order del cliente y un bucle para Welcome y Accepted del servidor mantienen el estado. Todos los demás packs se rechazan antes de enviarse. Al lado está ping: un actor por cada llamada, tomado de un pool, que pasa por Call, Ping, Reply, Pong, End. La respuesta va al llamador. Debajo hay un Order sin nota en la transmisión, como una franja. Tiene el id, item en 8 bytes, quantity en un byte con 7 bits usados y un byte de bits de nulo. Son 10 bytes después del id, sin nombres ni etiquetas. Una nota ausente cuesta 1 bit. Abajo hay una línea de tiempo. En el socket 1, los pedidos O1 y O2 llegan, y O3 se pierde en tránsito. La sesión se suspende durante 30 minutos como máximo, con sus actores, estados, tus objetos y el diario. En el socket 2, el cliente envía Login con su id de sesión, y el servidor llama a reclaim. La conversación está de nuevo en Shopping, y O3 se envía de nuevo una vez. El código del servidor ve O1, O2 y O3, cada uno una vez, en orden.](docs/img/readme-shop-walkthrough.es-ES.svg)

- **Proyecto y hosts.** `Shop` es el proyecto. Su espacio de nombres se convierte en el espacio de nombres raíz (o paquete) del
  código generado. `Client` y `Server` son hosts: los programas del sistema. Los comentarios de documentación de los hosts nombran
  sus lenguajes: TypeScript y C# para el cliente, Java para el servidor.
- **Packs.** Cada clase de aquí es un pack, y cada host declara los packs que envía. `Ping` y `Pong` son una excepción: están
  declarados en el proyecto, por lo que son packs comunes que cada host puede usar. `[MinMax(1, 100)]` da a `quantity` 100 valores
  posibles, por lo que usa 7 bits. Como todas las cadenas, `note` puede estar ausente, y un `note` ausente cuesta un bit de nulo. Un
  `Order` sin nota ocupa 10 bytes después de su id de pack, sin nombres de campos ni etiquetas. Son 8 bytes para `item`, uno para
  los bits de `quantity` y uno para los bits de nulo.
- **Conexión y ramas.** `Link` conecta `Client`, el host izquierdo, y `Server`, el host derecho. En el nombre de una rama, `L` o `l`
  significa que envía el host izquierdo, y `R` o `r` significa que envía el host derecho. Una letra mayúscula lleva la conversación
  al estado que se nombra primero, y una letra minúscula mantiene el estado. Pones estas cinco formas en un estado:

  | Rama | Quién envía | Después del pack |
  |:--|:--|:--|
  | `[l____________<Packs>]` | el host izquierdo | el estado se mantiene |
  | `[L____________<Next, Packs>]` | el host izquierdo | los dos lados pasan a `Next` |
  | `[____________r<Packs>]` | el host derecho | el estado se mantiene |
  | `[____________R<Next, Packs>]` | el host derecho | los dos lados pasan a `Next` |
  | `[_____lr_____<Packs>]` | cualquiera de los dos hosts | el estado se mantiene |

  `Packs` es un pack o una tupla, por ejemplo `(Order, Cancel)`. `Next` también puede ser `End` (la instancia de un actor termina)
  o `Close` (la conexión se cierra).
- **Estados.** La conversación empieza en `Start`, el primer estado declarado. En `Start`, solo el cliente puede enviar, y solo
  puede enviar `Login`, que lleva los dos lados a `Shopping`. En `Shopping`, el cliente envía pedidos, y el servidor envía
  `Welcome`, `Accepted` y `Catalog`, tantas veces como sea necesario. Los dos hosts reciben esta máquina de estados, y un pack que
  el estado actual no permite se rechaza antes de enviarse.
- **RPC.** `ping` declara una solicitud y su respuesta en una línea. AdHocAgent la convierte en un actor aparte con los estados
  `Call` y `Reply`. Cada llamada es una instancia tomada de un pool, por lo que muchas llamadas pueden estar en curso al mismo tiempo
  que la conversación de la tienda. Cada `Pong` va al código que envió la solicitud.
- **Sesión.** Con `[Resumable(30 * 60)]`, un socket perdido no termina la sesión. Una sesión identificada se suspende durante 30
  minutos como máximo, con sus actores, sus estados y los objetos que tu código le asoció. El cliente se conecta de nuevo e inicia sesión
  de nuevo con el id de sesión que recibió en `Welcome`. El manejador de `Login` del servidor llama a `reclaim`, y la
  conversación continúa en `Shopping`.
- **Pedidos garantizados.** `Resumable<Client, Client.Order>` hace que el cliente guarde cada `Order` en un diario hasta que el
  servidor lo confirma. Después de reclamar la sesión, el cliente reenvía los pedidos que se perdieron en tránsito. El código del
  servidor ve cada pedido una vez, en orden.
- **Tablas de numeración.** En la primera ejecución, AdHocAgent escribe dos tablas encima de `interface Shop`. La primera tabla da
  números a los packs, e id de transmisión a los siete packs que envían las ramas. La segunda tabla da números al proyecto, a sus
  hosts, a su conexión y a sus actores. El listado de arriba no muestra las dos tablas ni las marcas cortas que AdHocAgent agrega
  a los atributos de rama.

`AdHocAgent .\Shop.cs` recibe tres carpetas de hosts: `InTS/Client`, `InCS/Client` e `InJAVA/Server`. Cada carpeta contiene
`gen/`, `lib/` y `LICENSE-GRANT.md`. Cada parte de este archivo tiene una sección en [Funcionalidades](#capabilities).
[Primeros pasos](#getting-started) muestra la primera ejecución paso a paso.

→ MANUAL: [El archivo de descripción](MANUAL.es-ES.md#the-description-file) · [Packs](MANUAL.es-ES.md#packs) ·
[Restringir un campo con MinMax](MANUAL.es-ES.md#narrowing-a-primitive-field-with-minmax) ·
[Ramas y atributos de rama](MANUAL.es-ES.md#branches-and-the-branch-attributes) · [Métodos RPC](MANUAL.es-ES.md#rpc-methods) ·
[Identidad y reclamación](MANUAL.es-ES.md#identity-and-reclaim) · [Entrega garantizada](MANUAL.es-ES.md#guaranteed-delivery) ·
[Tablas de numeración](MANUAL.es-ES.md#numbers-tables)

<a id="why-a-binary-protocol-not-http"></a>
## Por qué un protocolo binario y no HTTP

*Una comparación de dos enfoques: solicitud/respuesta con cuerpos de texto, y los packs binarios de AdHoc sobre conexiones de larga
duración. Cada cifra de AdHoc de más abajo se calcula a partir de las reglas de [MANUAL.md](MANUAL.es-ES.md).*

Solicitud/respuesta con un cuerpo de texto es fácil de leer y permite empezar rápido, pero cada mensaje paga un costo por ello:

- los nombres de los campos van en cada mensaje,
- un analizador lee cada byte muchas veces,
- el cuerpo completo está en memoria,
- el servidor solo puede responder,
- después de una conexión caída, no se conoce el resultado de algunas solicitudes.

AdHoc usa un enfoque distinto. Los packs son binarios, los dos extremos conocen su disposición de antemano, y una conexión lleva
conversaciones completas. AdHoc genera el código que hace esto tan fácil como el enfoque de texto.

| | Solicitud/respuesta, cuerpo de texto | AdHoc |
|:--|:--|:--|
| Un campo en la transmisión | su nombre y después su valor escrito como texto | solo su valor, en los bits que necesita su rango declarado |
| Cómo se lee un mensaje | guardar el cuerpo en un búfer, tokenizar, buscar los nombres, convertir los dígitos, construir los objetos | cada campo se lee del búfer de recepción cuando llega |
| Memoria para un mensaje | aumenta con el mensaje | dos búferes fijos por conexión, para todos los tamaños |
| Quién puede enviar | el cliente pregunta, el servidor responde | cada lado, en muchas conversaciones al mismo tiempo |
| Reglas del intercambio | se comprueban de nuevo a mano en cada manejador | una máquina de estados generada, la misma en los dos extremos |
| Una conexión caída | solicitudes con resultado desconocido, reintentos, duplicados | la sesión se suspende y después continúa. Los packs que seleccionas llegan una vez, en orden. |
| Datos grandes o sin fin | un cuerpo completo. El contenido binario se codifica de nuevo como texto. | un campo `Stream` en fragmentos, a través de los mismos dos búferes |
| Enrutamiento y versiones | host, ruta y versión en cada solicitud | en un puerto compartido, un byte por socket. En un puerto propio, ninguno. |

<a id="fewer-bytes-on-the-wire"></a>
### Menos bytes en la transmisión

En la transmisión, un pack es su id seguido de sus campos, sin huecos, sin nombres, sin etiquetas y sin longitud. Un campo se
reconoce por su posición, y su rango declarado fija su ancho. El pack `Reading` de abajo es un ejemplo práctico del MANUAL:

```csharp
class Reading
{
    string?                 label;
    ushort                  sensor;
    [MinMax(-11, 75)] short celsius;   // 87 valores: 7 bits
    bool                    alarm;     // 1 bit
    [X(2_000, 20_000)] int  pressure;  // un varint medido desde 20 000
    uint?                   sequence;  // ausente: un bit de nulo
    [D(16)] ushort[,]       samples;   // 16 elementos como máximo: una longitud de 1 byte
}
```

Asigna `label = "ok"`, `sensor = 513`, `celsius = 20`, `alarm = true`, `pressure = 20 001`, `samples = [1, 2]`, y deja `sequence`
ausente. Entonces el pack ocupa **15 bytes**, con un id de pack de un byte. Los mismos datos como cuerpo de texto ocupan **86 bytes**:
`{"label":"ok","sensor":513,"celsius":20,"alarm":true,"pressure":20001,"samples":[1,2]}`. De estos bytes, 56 son los nombres de los
campos con sus comillas y sus dos puntos. Si se envía como solicitud, este cuerpo también necesita una línea de solicitud y unos
encabezados mínimos: `POST /r HTTP/1.1`, `Host: h`, `Content-Length: 86` (49 bytes). La respuesta mínima a la solicitud es
`HTTP/1.1 204 No Content` (27 bytes). El total es de **162 bytes**, más de diez veces más.

![Un Reading enviado de dos maneras, dibujado a escala. Arriba hay un intercambio de solicitud/respuesta de 162 bytes. Tiene una línea de solicitud y unos encabezados mínimos de 49 bytes, un cuerpo de texto de 86 bytes y una respuesta mínima de 27 bytes. En el cuerpo de texto, 56 bytes son los nombres de los campos con sus comillas y sus dos puntos. Abajo está el mismo Reading como un pack de AdHoc de 15 bytes, ampliado byte a byte. Tiene el id del pack, sensor en 2 bytes, y celsius y alarm en un byte de campo de bits. Después tiene un segundo byte de campo de bits con el bit de longitud de pressure, el único byte de carga útil de pressure y un byte de bits de nulo. Al final están label «ok» en 3 bytes y samples en 5 bytes. AdHoc no envía ninguna respuesta si el protocolo no la declara.](docs/img/readme-bytes-vs-text.es-ES.svg)

Estas reglas dan los 15 bytes:

- **El rango de un campo primitivo fija su ancho, no su tipo.** `[MinMax]` almacena `value - min`. Una amplitud de menos de 128
  se convierte en un campo de bits de pocos bits, que se empaqueta junto con los demás campos de bits del pack. Una amplitud de
  hasta 255 usa un byte. Una amplitud mayor usa exactamente el número de bytes que necesita: 80 000 valores usan 3 bytes.
- **Un varint se mide desde el punto donde se agrupan sus valores.** `[A]`, `[V]` y `[X]` nombran un límite inferior, un límite
  superior o un centro. Solo la distancia desde ese punto se transmite. `pressure = 20 001` cuesta un byte de carga útil y un bit
  de longitud, pero el texto `20001` cuesta cinco bytes. El rango declarado es un límite estricto. En `[X]`, el límite va primero
  y el centro después:

  ```csharp
  [A(1_000, 9_000)]  short chunk_len;   // casi siempre cerca del límite inferior 1 000; se envía como value - 1 000
  [V(30_000, 0)]     int   lease;       // casi siempre cerca del límite superior 30 000; se envía como 30 000 - value
  [X(2_000, 20_000)] int   pressure;    // ✓ 18 000 … 22 000 alrededor de 20 000
  [X(50, 20_000)]    int   pressure;    // ✗ solo 19 950 … 20 050, y se rechaza: una amplitud que cabe en un byte requiere [MinMax]
  ```
- **Los valores conservan su ancho natural.** Un `DateTime` ocupa 6 bytes, pero el texto `2026-10-04T20:57:49.014Z` ocupa 24 bytes.
  Un `DateTimeDef` para 50 años con una precisión de un segundo ocupa 4 bytes. Un SHA-256 en `[D(32)] Binary[]` ocupa exactamente
  32 bytes, pero 64 bytes como texto hexadecimal. Un valor ausente cuesta un bit de nulo, o un código libre en un campo de bits.
- **Un pack pequeño se convierte en un entero.** Si los campos de un pack caben en 64 bits, el pack es un Value Pack. El generador
  lo implementa como un único tipo primitivo, sin objeto (en TypeScript, solo mientras quepa en 53 bits). Un Value Pack escribe los
  mismos bytes en cada lenguaje.

→ MANUAL: [La disposición de un pack en la transmisión](MANUAL.es-ES.md#the-layout-of-a-pack-on-the-wire) ·
[Restringir un campo con MinMax](MANUAL.es-ES.md#narrowing-a-primitive-field-with-minmax) ·
[Varint](MANUAL.es-ES.md#varint-declaring-where-values-cluster) · [Tipos de tiempo](MANUAL.es-ES.md#time-types) · [Binary](MANUAL.es-ES.md#binary) ·
[Valores ausentes](MANUAL.es-ES.md#absent-values-on-the-wire) · [Value Packs](MANUAL.es-ES.md#value-packs)

<a id="read-in-place-constant-memory"></a>
### Lectura en el lugar, memoria constante

Normalmente, un receptor lee un cuerpo de texto en muchas pasadas. El receptor:

- espera el cuerpo completo,
- lo tokeniza,
- busca las claves por nombre,
- convierte los dígitos,
- elimina las secuencias de escape de las cadenas,
- construye un árbol genérico,
- copia el árbol en objetos tipados.

Cada pasada lee cada byte de nuevo, y la mayoría de las pasadas asignan memoria.

Un receptor de AdHoc hace una sola pasada. Lee el id del pack y selecciona el manejador generado, que lee cada campo directamente
del búfer de recepción, en su lugar declarado. La decodificación nunca espera el pack completo. Una cadena se transmite como sus
unidades de código UTF-16, cada una como un varint pequeño, por lo que nunca se convierte a UTF-8 y de vuelta.

El transmisor funciona del mismo modo, en la dirección opuesta. `send` solo pone el pack en la cola, y el transmisor escribe el
pack en el búfer de envío cuando el socket puede aceptar bytes. La biblioteca de tiempo de ejecución nunca crea un array de bytes
para todo el pack serializado, ni antes de enviarlo ni después de recibirlo. Las dos direcciones trabajan en porciones del búfer
del socket, y este búfer puede ser de solo **256 bytes**. Un pack de 1 GB pasa por un búfer de 256 bytes del mismo modo que un pack
de 10 bytes.

Un pack abstracto no tiene ningún objeto generado. Cuando se envía el pack, el código generado lee cada campo de tu propia
estructura. Cuando se recibe el pack, el código generado escribe cada campo en tu estructura.

![Dos rutas de recepción, de izquierda a derecha. La ruta de texto tiene estas etapas: socket, el cuerpo completo en un búfer, tokenizador, búsqueda de claves por nombre, conversión de dígitos y eliminación de secuencias de escape. Después vienen un árbol genérico, un objeto tipado y la validación. Hay un punto rojo en cada etapa que asigna memoria o copia los bytes de nuevo. La ruta de AdHoc tiene estas etapas: socket, un búfer de recepción que se reutiliza, y el id del pack que selecciona el manejador generado. Después cada campo se lee en su lugar declarado, en tu objeto o a través de tus propios setters. Si el búfer termina en el medio de un valor, la parte que llegó espera en un pequeño estado del analizador.](docs/img/readme-parse-paths.es-ES.svg)

Por eso la memoria depende de la conexión, no del pack. Una conexión tiene un búfer de envío y un búfer de recepción, y tu código
selecciona su tamaño (en C#, el valor predeterminado es 1024 bytes). La biblioteca de tiempo de ejecución nunca asigna un búfer del
tamaño de un pack, en ninguna de las dos direcciones. Un campo `Stream` de 1 GB usa los mismos dos búferes que el `Reading` de 15
bytes. En la ruta de serialización, 10 000 conexiones con búferes de 1 KB usan unos 20 MB.

Un pack puede ser más grande que la memoria de cada host. Para permitirlo, pon la mayor parte del pack en campos `Stream`, o en un
pack abstracto que tu código llena parte por parte. Cuando un sumidero no puede aceptar más datos, el transporte detiene las
lecturas del socket. Los datos no leídos esperan entonces en la red, no en la memoria.

![Memoria usada para un mensaje, comparada con el tamaño del mensaje. Los dos ejes tienen escalas logarítmicas de 1 KB a 1 GB. Un cuerpo de texto completo es una línea diagonal que sube: la memoria aumenta con el mensaje. AdHoc es una línea plana a la altura de dos búferes por conexión. Un panel lateral dice estos hechos. 10 000 conexiones con búferes de 1 KB usan unos 20 MB. Un campo Stream de 1 GB usa los mismos dos búferes. Un sumidero lleno detiene las lecturas, por lo que los datos esperan en la red. Los objetos de los packs, los diarios de entrega y los contextos de los códecs se cuentan aparte.](docs/img/readme-constant-memory.es-ES.svg)

Una parte de la memoria está fuera de esta ruta, y el MANUAL la enumera:

- los objetos de los packs concretos,
- los diarios de entrega garantizada,
- los contextos de las etapas de compresión y de cifrado.

→ MANUAL: [El modelo de tiempo de ejecución: un búfer por dirección](MANUAL.es-ES.md#the-runtime-model-one-buffer-per-direction) ·
[Recepción](MANUAL.es-ES.md#receiving-bytes-are-consumed-where-they-land) · [Envío](MANUAL.es-ES.md#sending-the-transport-pulls-the-bytes) ·
[Memoria en la ruta de serialización](MANUAL.es-ES.md#memory-on-the-serialization-path) ·
[Cadenas en la transmisión](MANUAL.es-ES.md#strings-and-lengths-on-the-wire) ·
[Packs abstractos](MANUAL.es-ES.md#abstract---your-code-holds-the-data)

<a id="both-sides-speak-many-conversations-at-once"></a>
### Los dos lados hablan, muchas conversaciones a la vez

En solicitud/respuesta, solo el cliente puede enviar primero. Para recibir los eventos del servidor, el cliente debe sondear,
mantener solicitudes abiertas o usar un segundo canal con su propio protocolo y su propio inicio de sesión. Las operaciones paralelas
se convierten en solicitudes paralelas, y tu código debe emparejarlas a mano con sus respuestas.

En una conexión de AdHoc, cada rama nombra el lado que envía. `l`/`L` es el host izquierdo, `r`/`R` es el host derecho, y
`_____lr_____` es cualquiera de los dos hosts. Un actor de grupo de funciones da a cada lado funciones unidireccionales que están
disponibles en todo momento, sin ninguna instancia de actor que crear o seguir:

```csharp
interface Notify : Actor
{
    [____________r<(Note, Alert)>]   // el servidor envía por iniciativa propia, cuando quiere
    struct Messages { }

    [l____________<Flag>]            // el dispositivo envía cuando quiere
    struct Flags { }
}
```

Muchos actores en una conexión son conversaciones independientes. Por ejemplo, una transferencia de archivos puede ejecutarse en un
actor y un chat en otro, en el mismo socket.

Donde encaja solicitud/respuesta, usa un método RPC como `(L____________, Pong) ping(Ping req);`. Cuando el pool tiene instancias
listas, ningún lado asigna un objeto de actor por cada llamada. El servidor también puede ser el lado que envía la solicitud.

![Dos líneas de tiempo. A la izquierda está solicitud/respuesta. El cliente sondea el servidor una y otra vez. Un sondeo no encuentra nada nuevo. Después ocurre un evento en el servidor, y el evento espera (un reloj de arena lo muestra) hasta que el siguiente sondeo lo recibe. La alternativa es un segundo canal con su propio protocolo y su propio inicio de sesión. A la derecha hay una conexión de AdHoc entre un dispositivo y un servidor. Los packs van en las dos direcciones, mezclados, con un color para cada conversación. Un inicio de sesión y un Reading están en Actor0. Note y Alert del servidor y un Flag del dispositivo están en el grupo de funciones Notify. Job, Progress y Done están en un trabajo con estado. Una llamada ping tiene su respuesta Pong. Todo esto va por un solo socket, con un solo inicio de sesión y sin sondeo.](docs/img/readme-push-vs-request.es-ES.svg)

→ MANUAL: [Ramas y atributos de rama](MANUAL.es-ES.md#branches-and-the-branch-attributes) ·
[Actor de grupo de funciones](MANUAL.es-ES.md#function-group-actor) ·
[Actores: conversaciones independientes](MANUAL.es-ES.md#actors-independent-conversations-on-one-connection) ·
[Métodos RPC](MANUAL.es-ES.md#rpc-methods) · [Cuatro categorías de actor](MANUAL.es-ES.md#four-kinds-of-actor)

<a id="a-conversation-with-rules-not-stateless-calls"></a>
### Una conversación con reglas, no llamadas sin estado

Una llamada sin estado lleva su propio contexto, por lo que cada manejador debe hacer de nuevo a mano las mismas comprobaciones.
¿Este cliente inició sesión? ¿Este paso está permitido ahora? ¿Es una copia tardía de un paso anterior?

En AdHoc, las reglas forman parte de la descripción. Los estados son estructuras vacías, y las ramas declaran qué packs puede
enviar cada lado y a qué estado lleva cada pack. Los dos hosts reciben la misma máquina de estados generada y pasan al estado
siguiente con el mismo pack, sin ningún pack adicional:

```csharp
interface Work : Actor
{
    int Actor.MaxActiveInstances => 4;   // hasta cuatro trabajos a la vez en una conexión

    [____________R<Running, Job>]        // el servidor inicia un trabajo
    struct Start { }

    [l____________<Progress>]            // el dispositivo informa del progreso, cualquier número de veces
    [L____________<End, Done>]           // ... y termina el trabajo
    struct Running { }
}
```

El estado actual comprueba cada pack antes de que se envíe. Si el estado no permite el pack, rechaza el pack como
`DISCARDED_BYSTATE`. En el lado receptor, un id inesperado va al manejador de errores del receptor. En un actor con instancias,
cada pack tiene una epoch de 4 bits, y el receptor usa la epoch para descartar los packs tardíos de un estado anterior. Un manejador
recibe el transmisor del estado siguiente, por lo que solo puede responder con los packs que permite el estado siguiente.
`[Deadline]` e `[Idle]` terminan una instancia detenida, pero dejan la conexión como está.

Solo el lado que **lidera** un estado puede llevar la conversación al estado siguiente. El líder es el lado cuyas ramas en ese
estado tienen una letra mayúscula. El otro lado solo puede enviar los packs de permanencia del estado. Dos líderes en un estado
provocan una condición de carrera, y AdHocAgent rechaza ese estado:

```csharp
[l____________<Progress>]
[L____________<End, Done>]
[____________R<End, Abort>]    // ✗ "has transitions of both sides, L____________ and ____________R: one side leads a state"
struct Running { }

[l____________<Progress>]
[____________r<Abort>]         // ✓ el servidor solo pide: Abort es un pack de permanencia
[L____________<End, Done>]     //   y el dispositivo, que lidera Running, lo termina
struct Running { }
```

![A la izquierda hay llamadas sin estado: tres solicitudes (start, progress, done). Cada solicitud hace los mismos pasos escritos a mano en naranja alrededor de una acción gris: cargar la sesión, comprobar el inicio de sesión, comprobar la fase, actuar, guardar. A la derecha hay un actor de AdHoc. El dispositivo y el servidor tienen cada uno una réplica de la misma máquina de estados generada: Start, Running, End. Los dos lados pasan de Start a Running con el único pack Job. Se mantienen en Running con Progress. Con Done, pasan a End, que libera la pareja. Debajo hay dos cruces rojas. Primera: un Done enviado mientras el actor sigue en Start se rechaza como DISCARDED_BYSTATE antes de salir. Segunda: un pack tardío de un estado anterior tiene una epoch antigua, y el receptor lo descarta.](docs/img/readme-conversation-vs-calls.es-ES.svg)

→ MANUAL: [Estados](MANUAL.es-ES.md#states-the-phases-of-a-conversation) ·
[El lado que lidera un estado](MANUAL.es-ES.md#the-side-that-leads-a-state) ·
[Qué produce el generador para actores y estados](MANUAL.es-ES.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline e Idle](MANUAL.es-ES.md#per-instance-timers-deadline-and-idle)

<a id="sessions-and-delivery-that-survive-a-lost-socket"></a>
### Sesiones y entrega que sobreviven a un socket perdido

Cuando se cae una conexión de solicitud/respuesta, no se conoce el resultado de algunas solicitudes. ¿Las recibió el servidor?
¿Las aplicó? Cada reintento puede provocar un duplicado, por lo que los servicios agregan claves de idempotencia, tablas de
deduplicación y un nuevo inicio de sesión en cada reconexión.

`[Resumable(seconds)]` separa una sesión de su socket. Si se pierde el socket de un par identificado y tu código no lo cerró, la
sesión se suspende. Los actores de la sesión, sus estados y todo lo que tu código les asoció se conservan, sin socket y sin
búferes. El par se conecta de nuevo, inicia sesión como de costumbre, reclama la sesión y continúa en el mismo estado.

`Resumable<HOST, PACKS>` agrega entrega garantizada para los packs que nombras: estos packs llegan una vez y en orden, incluso a
través de un socket perdido. En una conexión `[UDP(seconds)]`, todos los packs están garantizados en las dos direcciones, y solo
enumeras los packs que se pueden perder.

```csharp
[Resumable(30 * 60)]                                                // una sesión perdida espera 30 minutos a su par
interface Link : Connects<Device, Server>
{
    // ... estados y actores ...
    interface FromDevice : Resumable<Device, (Reading, Done)> { }   // estos llegan una vez, en orden
}
```

El código generado detecta y repara un enlace perdido sin ayuda de tu código:

```csharp
[ReceiveTimeout(30)]                    // un par en silencio en el socket durante 30 s se considera desaparecido (60 s si no se declara)
interface Chat : Connects<Client, Server> { /* ... */ }
```

- **Un enlace silencioso no es un enlace caído.** No escribes ningún latido. En un enlace inactivo, el pack de servicio generado
  `Pulse_` (un byte) indica al par que el enlace está vivo. Un enlace que lleva packs no envía ningún `Pulse_`.
- **El cliente se conecta de nuevo automáticamente.** Un cliente inicia la conexión de nuevo, con espera entre reintentos, si su
  sesión suspendida todavía debe enviar bytes garantizados. También inicia la conexión de nuevo si su enlace se vuelve tan lento
  que casi no se puede usar mientras la sesión lo necesita.

→ MANUAL: [Tiempos de espera de la conexión](MANUAL.es-ES.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[Cuando el cliente inicia la conexión de nuevo por sí mismo](MANUAL.es-ES.md#when-the-client-dials-again-by-itself)

![Una sesión encima de dos sockets. El socket 1 se pierde mientras los packs 4 y 5 están en tránsito. La sesión, con su actor en el estado Working, se suspende como máximo durante el número de segundos declarado. En el socket 2, el par inicia sesión y reclama la sesión. El actor continúa en el mismo estado. Los packs 4 y 5 se envían de nuevo desde el diario del emisor, antes de 6 y 7. Tu código ve cada pack una vez, en orden.](docs/img/tldr-session.es-ES.svg)

La garantía tiene un costo conocido. El emisor copia cada pack garantizado en un diario. Los bytes más recientes están en memoria,
y el sistema los asigna a un archivo. Los demás bytes van a archivos de 4 MB, hasta `resumable_megabytes` (de forma predeterminada,
100 MB).

En la transmisión, el receptor envía un `Confirm_` por cada 64 KiB de packs garantizados. `Confirm_` es un pack de servicio que es
solo su id: 1 byte con un id de un byte, aproximadamente un 0.002 %. Los packs de servicio se generan para el proyecto
automáticamente, por lo que no los declaras. El propio pack garantizado no lleva ningún byte para la garantía. En
solicitud/respuesta, los mismos 64 KiB de lecturas de 15 bytes son 4 369 solicitudes, y cada solicitud espera su propia respuesta.

<details>
<summary>El diario después de un fallo o de un corte de energía</summary>

El diario está en archivos desde el primer socket de una sesión identificada. Después de un fallo, de una terminación forzada o de
un reinicio, el proceso siguiente puede retomar la sesión desde estos archivos. La sesión continúa entonces desde el punto donde se
detuvo el último proceso. Si escribes `int resumable_sync_ms => 10;` junto a `resumable_megabytes`, una sesión puede continuar incluso
después de un corte de energía. Entonces la biblioteca de tiempo de ejecución escribe el diario en el disco de forma síncrona:

- cuando un pack está completo y la última sincronización tiene 10 ms o más,
- cuando la cola se vacía.

En un disco NVMe, una sincronización cuesta 0.3-0.5 ms, y nada la espera. Con `resumable_sync_ms`, un corte de energía solo puede
perder los packs de los últimos 10 ms, y el receptor recibe un aviso de que esos packs se perdieron. Sin `resumable_sync_ms`, un
corte de energía termina la sesión.

</details>

![El costo de confirmar 64 KiB de packs garantizados de 15 bytes, como dos barras en una escala de 1 px por 160 bytes. Solicitud/respuesta: 4 369 respuestas de al menos 27 bytes cada una, 117 963 bytes en total. AdHoc: un pack de servicio Confirm_, que es solo el id del pack. Es 1 byte, aproximadamente un 0.002 por ciento de los datos, y es más fino que un píxel a esta escala. Los packs de servicio se generan para el proyecto, y los propios packs no llevan ningún byte para la garantía.](docs/img/readme-ack-cost.es-ES.svg)

→ MANUAL: [Qué es una sesión](MANUAL.es-ES.md#what-a-session-is) · [Suspender una sesión](MANUAL.es-ES.md#parking-a-session) ·
[Identidad y reclamación](MANUAL.es-ES.md#identity-and-reclaim) · [Entrega garantizada](MANUAL.es-ES.md#guaranteed-delivery) ·
[Cuánto cuesta la garantía](MANUAL.es-ES.md#what-the-guarantee-costs) · [Conexiones UDP](MANUAL.es-ES.md#udp-connections)

<a id="streams-instead-of-whole-bodies"></a>
### Flujos en lugar de cuerpos completos

Un cuerpo de solicitud/respuesta es una única unidad completa. El contenido binario en un cuerpo de texto se debe codificar de
nuevo, y base64 convierte 1 GiB en aproximadamente 1.33 GiB. Una emisión en vivo sin fin no puede ir en una solicitud de ninguna manera.

Un campo `Stream` se transmite en fragmentos: `[len][data] … [0x0000]`. La biblioteca de tiempo de ejecución lee tu fuente
directamente en el búfer del socket y escribe en tu sumidero. El emisor no necesita el tamaño total al principio, y el flujo
termina cuando termina su fuente. Como el entramado por sí solo muestra el final del flujo, un retransmisor puede reenviarlo y un
almacén puede guardarlo, y ninguno de los dos decodifica nada. El entramado cuesta 2 bytes por fragmento, aproximadamente un 0.2 %
con búferes de 1 KB. `[S(N)]` fija un límite para el flujo, y los dos lados aplican el límite.

```csharp
class Upload
{
    [D(+255)]          string name;
    [S(1_000_000_000)] Stream bytes;   // hasta 1 GB, a través de los mismos dos búferes del socket
}
```

![A la izquierda hay un archivo de 1 GiB como cuerpo de texto. La barra se alarga un tercio cuando base64 lo codifica de nuevo. El cuerpo completo está en un bloque de memoria, o va a un archivo temporal. A la derecha está el mismo archivo como campo Stream de AdHoc. Tu fuente alimenta un búfer del socket de tamaño fijo. Un tren de fragmentos va a tu sumidero, y el tren termina con el terminador 0x0000. Cada fragmento es una longitud de 2 bytes y aproximadamente un búfer de datos. Una compuerta de límite de tamaño, S(N), está delante del sumidero. Más de N bytes provocan un fallo, y los dos lados lo comprueban.](docs/img/readme-stream-vs-body.es-ES.svg)

→ MANUAL: [Entramado de Stream](MANUAL.es-ES.md#stream-framing---chunked-and-interruptible) ·
[El límite de tamaño](MANUAL.es-ES.md#the-size-cap-of-a-conduit---sn) ·
[Ejemplo práctico: un archivo comprimido de cualquier tamaño](MANUAL.es-ES.md#worked-example---delivering-an-archive-of-any-size)

<a id="the-checks-a-server-would-write-by-hand"></a>
### Las comprobaciones que un servidor escribiría a mano

Un punto de conexión de texto acepta cualquier entrada, por lo que sus manejadores deben comprobar muchas cosas:

- el tipo de mensaje,
- si los campos están presentes y son del tipo correcto,
- las longitudes de las cadenas y de las listas,
- el tamaño del cuerpo,
- si la llamada está permitida ahora,
- cuántas operaciones ejecuta un cliente al mismo tiempo,
- los tiempos de espera.

El cliente hace de nuevo la mitad de estas comprobaciones.

En AdHoc, las declaraciones se convierten en comprobaciones que se ejecutan antes de que tu manejador reciba el pack:

| Comprobación | De dónde viene |
|:--|:--|
| qué mensaje es | el id del pack.<br>Si el receptor no puede despachar un id, cierra la conexión como un enlace perdido, y una sesión reanudable se suspende.<br>En una línea serie, el receptor descarta solo esa trama. |
| campos presentes, del tipo correcto | la propia disposición: la descripción fija las posiciones, los tipos y los bits de nulo |
| longitudes de cadenas y colecciones | `[D(+N)]` y `[D(N)]`, 255 de forma predeterminada.<br>La biblioteca de tiempo de ejecución de C# rechaza una cadena demasiado larga antes de asignarla. |
| tamaño de un flujo sin procesar | `[S(N)]`, en los dos lados |
| permitido ahora, no obsoleto | la guarda de estado (`DISCARDED_BYSTATE` cuando se envía un pack) y la epoch |
| concurrencia | `MaxActiveInstances`.<br>Si un par abre una instancia más que el límite, el par se trata como hostil, y la conexión se aborta. |
| un par o un paso detenido | `[ReceiveTimeout]` en la conexión (un par desapareció) y en un estado (un paso no se completó), `[TransmitTimeout]`, `[Deadline]`, `[Idle]` |
| rangos de valores | publicados como constantes `MIN` / `MAX`.<br>Tu código debe comprobar de todos modos la entrada antes de un setter. |

![Una canalización de recepción simplificada de compuertas generadas, de izquierda a derecha, entre los bytes que llegan y tu manejador. Compuerta 1: ¿se conoce el id del pack? Compuerta 2: ¿está permitido el pack en el estado actual? Compuerta 3: ¿está la instancia del actor dentro de MaxActiveInstances y en la epoch actual? Compuerta 4: ¿están las cadenas, las colecciones y los flujos dentro de sus límites declarados? Cada compuerta tiene una salida roja debajo. Salida 1: la conexión se cierra como un enlace perdido. Una sesión reanudable se suspende. En una línea serie, solo se descarta esa trama. Salida 2: el manejador de errores recibe un informe. Salida 3: la conexión se aborta, o se descarta un pack obsoleto. Salida 4: se rechaza como desbordamiento. Debajo hay una franja de temporizadores: ReceiveTimeout, TransmitTimeout, Deadline, Idle. Al final, tu manejador recibe un pack tipado y el transmisor del estado siguiente.](docs/img/readme-checks.es-ES.svg)

→ MANUAL: [Despacho por id de transmisión](MANUAL.es-ES.md#dispatch-by-wire-id-and-uniqueness) · [Cadenas](MANUAL.es-ES.md#strings) ·
[Límites de las colecciones](MANUAL.es-ES.md#collection-limits-_defaultmaxlengthof) ·
[Abrir una instancia de actor y su límite](MANUAL.es-ES.md#opening-an-actor-instance-and-its-limit) ·
[Tiempos de espera de la conexión](MANUAL.es-ES.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[Constantes de rango](MANUAL.es-ES.md#range-constants-in-the-generated-code)

<a id="routing-paid-once-per-socket"></a>
### El enrutamiento se paga una vez por socket

Solicitud/respuesta enruta cada solicitud por host y ruta, y la versión va en un segmento de la ruta o en un encabezado. Un
manejador que atiende dos versiones debe ramificar su código según la versión.

Un multiplexor de AdHoc atiende muchas conexiones de un host en un puerto. Cada socket empieza con un byte: el mux id del host que
inicia la conexión. Este byte se envía una vez por socket, nunca por cada pack. Después de este byte, el socket es un enlace
ordinario de su conexión.

Una nueva generación de un par es un nuevo host con su propia conexión. La generación antigua se queda congelada, y un puerto
atiende las dos generaciones. Por ello, un manejador nunca necesita preguntar qué versión está al otro lado.

```csharp
interface Port : Multiplex<(Link, LinkV1)> { }   // Device y DeviceV1 inician la conexión en el mismo puerto
```

El mismo puerto también puede atender a un navegador. Agrega `HTTP<Host>` al multiplexor: no es una conexión, indica que el puerto
también envía la página del host y acepta su WebSocket. Entonces un navegador y los pares nativos usan un solo puerto.

```csharp
interface LampPort : Multiplex<(Control, HTTP<Lamp>)> { }   // la página y el WebSocket para un navegador, TCP sin cifrar para Panel
```

![Arriba está solicitud/respuesta: una fila de solicitudes. Cada solicitud empieza con el mismo bloque gris de enrutamiento antes de su cuerpo: método, ruta con un segmento de versión, host. Abajo está AdHoc. Un puerto multiplexado lee un byte, el mux id del host que inicia la conexión, por cada socket y entrega el socket a su conexión. El byte de Device va a Link, y el byte de DeviceV1 va al LinkV1 congelado. Después de esto, el socket solo lleva packs.](docs/img/readme-route-once.es-ES.svg)

→ MANUAL: [El primer byte de un socket multiplexado](MANUAL.es-ES.md#the-first-byte-of-a-multiplexed-socket) ·
[El mux id de un host](MANUAL.es-ES.md#the-mux-id-of-a-host) ·
[HTTP en un puerto multiplexado](MANUAL.es-ES.md#http-on-a-multiplexed-port) ·
[Varias generaciones detrás de un puerto](MANUAL.es-ES.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[Una nueva generación es un host nuevo](MANUAL.es-ES.md#a-new-generation-is-a-new-host)

<a id="middle-tiers-that-carry-what-they-cannot-read"></a>
### Capas intermedias que llevan lo que no pueden leer

En solicitud/respuesta, un proxy intermedio normalmente descifra el tráfico y lee todos los datos que pasan por él. Un almacén que
guarda mensajes los analiza, o los guarda como texto y los analiza de nuevo en cada lectura.

AdHoc lo hace de otro modo:

- **Un atributo cifra el transporte.** Pon `[Noise]` en una conexión: `[Noise(NoiseAttribute.Pattern.NK)]`, `IK`, `XX` o `KK`.
  Entonces los dos extremos de la conexión acuerdan las claves con un handshake de Noise y sellan cada registro con
  ChaCha20-Poly1305. Las claves estáticas son tuyas: la región generada «The keys of Noise» las devuelve, desde un archivo o desde
  el entorno. Sin `[Noise]`, el transporte no tiene ningún costo adicional. TLS va debajo del transporte, y también debajo de
  `[Noise]`. Tu código selecciona TLS para cada conexión: [Cifrado y autenticación](MANUAL.es-ES.md#encryption-and-authentication).
- **TLS o Noise es una cuestión de confianza, no de criptografía.** TLS es una buena elección cuando los lados no se conocen.
  Entonces obtienen su confianza de un tercero: certificados, autoridades de certificación, nombres de dominio. Noise es una buena
  elección cuando los dos extremos son tuyos y tú mismo distribuyes las claves. Las claves están integradas en el cliente, o llegan
  con la dirección a la que el cliente inicia la conexión. Entonces no tienes certificados que renovar, ni versiones ni algoritmos de
  cifrado que acordar. TLS con un certificado fijado da el mismo tipo de confianza, pero necesita más mantenimiento:
  [Elegir qué activar](MANUAL.es-ES.md#choosing-what-to-switch-on).
- **La compresión y el cifrado del contenido son declaraciones.** `[Zstd]`, `[ChaCha20]` y tus propias etapas son atributos de un
  campo, de un pack o de una conexión. Si un pack nunca puede tener más de 1024 bytes (el límite predeterminado), AdHocAgent quita
  su etapa de compresión.
- **Un retransmisor reenvía bytes sellados.** En una conexión virtual, la cadena va de extremo a extremo. El retransmisor generado
  reenvía los bytes sin esquema, sin clave y con memoria constante.
- **Un almacén guarda lo que no puede leer.** Con un trim, un almacén puede guardar una carga útil como bytes sin procesar, incluso
  cuando la carga útil está comprimida y cifrada. El extremo remoto recibe de todos modos el objeto tipado.
- **Los costos se conocen.** Un cifrado por pack agrega 12 bytes sin cifrar a cada pack. `[ChaCha20]` por sí solo da
  confidencialidad, pero no integridad.

→ MANUAL: [Claves de un algoritmo de cifrado](MANUAL.es-ES.md#keys-of-a-cipher) · [Etapas integradas](MANUAL.es-ES.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[Qué garantizan las etapas integradas](MANUAL.es-ES.md#what-the-built-in-stages-guarantee) ·
[Conexiones virtuales y retransmisores](MANUAL.es-ES.md#virtual-connections-and-relays) · [Trims](MANUAL.es-ES.md#trims)

<a id="where-text-and-requestresponse-still-win"></a>
### Dónde el texto y solicitud/respuesta siguen ganando

Un protocolo binario con campos reconocidos por su posición tiene costos reales:

- **Los bytes no se describen a sí mismos.** En la transmisión, solo un id de pack y las posiciones de los campos identifican los
  datos. En un puerto multiplexado, un byte, el mux id del host, también identifica al par. Sin la descripción, no puedes leer un
  paquete capturado.
- **No puedes agregar un campo a un pack existente.** Si agregas, quitas o reordenas un campo, obtienes otro pack, y debes regenerar y
  desplegar los dos extremos juntos. Los pares que no puedes actualizar se quedan en una generación congelada. Esto funciona para
  pares que puedes enumerar, pero no para un ecosistema abierto con cualquier número de generaciones.
- **Un varint necesita su base en el lugar correcto.** Con su base en el lugar incorrecto, un varint puede costar más que un campo
  de ancho fijo. Para valores repartidos de forma uniforme en un rango, usa `[MinMax]`, no un varint. Un varint da una ventaja solo
  donde los valores se agrupan ([Menos bytes en la transmisión](#fewer-bytes-on-the-wire) muestra los dos casos).

Solicitud/respuesta de texto es la elección más simple en estos casos:

- API públicas para clientes que no conoces,
- tráfico que las personas examinan con herramientas genéricas,
- llamadas pequeñas y poco frecuentes.

Consulta [Cuándo AdHoc no es la herramienta adecuada](#when-adhoc-is-not-the-right-tool).

→ MANUAL: [Cómo se distinguen los packs y los pares](MANUAL.es-ES.md#how-packs-and-peers-are-told-apart-on-the-wire) ·
[El orden de los campos forma parte del formato de transmisión](MANUAL.es-ES.md#the-order-of-fields-is-part-of-the-wire-format) ·
[Cuándo convienen las generaciones separadas](MANUAL.es-ES.md#when-separate-generations-fit) · [Cuándo pierde varint](MANUAL.es-ES.md#when-varint-loses)

<a id="packs-that-cost-almost-nothing"></a>
## Packs que casi no cuestan nada

*Cómo AdHoc abarata un pack. Un pack puede ser solo su id, sus valores pequeños pueden compartir bits y puede ser un número o no
tener ningún objeto.*

Normalmente un pack es un objeto: el emisor lo asigna, lo rellena y lo serializa, y el receptor analiza los bytes y forma otro objeto.
Donde los datos lo permiten, AdHoc elimina este costo, y el generador toma la mayoría de estas decisiones por ti.

| Qué | Qué es | En la transmisión | En memoria |
|:--|:--|:--|:--|
| [Pack vacío](#empty-packs-a-message-that-is-only-its-id) | un pack sin campos que envía una rama | solo su id de pack | ninguna asignación por cada pack |
| [Campos de bits](#bit-fields-small-values-share-the-packs-bits) | cada campo cuyos códigos caben en 7 bits: `bool`, `bool?`, enumeraciones pequeñas y rangos pequeños | de 1 a 7 bits cada uno, empaquetados juntos | dentro del pack, se leen como valores ordinarios |
| [Value Pack](#value-packs-a-pack-that-is-a-number) | un pack cuyos campos caben en 64 bits | su id y sus bits, redondeados a bytes completos | un entero: sin objeto, sin puntero |
| [Pack vacío con encabezado](#beyond-64-bits-an-empty-pack-with-a-header) | valores demasiado anchos para un Value Pack, enviados solos como campos del encabezado de un pack vacío | su id y los bits del encabezado | sin objeto<br>valores en la cola de envío<br>una vista sobre el búfer de recepción |
| [Pack sin implementación](#packs-without-implementation-straight-into-your-own-structures) | una interfaz sobre tus propios objetos | los mismos bytes que cualquier pack | ningún objeto generado: los bytes van directamente a tus estructuras |

<a id="empty-packs-a-message-that-is-only-its-id"></a>
### Packs vacíos: un mensaje que es solo su id

Un **pack vacío** es una clase sin campos que envía una rama. A menudo la única información es que algo ocurrió: un evento, un
comando, una confirmación o una transición de estado. En ese caso, el propio pack vacío es la información:

```csharp
/// <see cref="InCS"/>
struct Server : Host
{
    public class Shipped { }        // un pack vacío: el propio evento
}

interface Link : Connects<Client, Server>
{
    [L____________<Waiting, Client.Order>]
    struct Start { }

    [____________R<Start, Server.Shipped>]      // el pack vacío hace avanzar la conversación
    struct Waiting { }
}
```

![Tres paneles. Declaras public class Shipped { } sin campos y la rama [____________R<Start, Server.Shipped>] en el estado Waiting. Esta rama es una transición sin datos. En la transmisión, un pack ordinario es un id y después sus campos. Un pack vacío es solo el id: un byte mientras los id de la conexión quepan en él. El receptor generado es Shipped.Handler.ONE, la única instancia, sin nada que leer. El pack hace pasar la máquina de estados de Waiting a Start, sin ninguna asignación por cada pack. Debajo: un millón de packs Shipped cuestan un millón de id de transmisión y ningún objeto. Como tipo de campo, un pack vacío se convierte en un bool: presente o ausente. Una clase vacía que ninguna rama envía es un conjunto de constantes, no un pack.](docs/img/readme-empty-pack.es-ES.svg)

- **Solo el id se transmite.** Todos los id de pack de una conexión tienen el mismo ancho fijo: un byte mientras el id más grande
  quepa en un byte. Un pack vacío no agrega nada después del id.
- **No se asigna nada.** Un millón de packs `Shipped` cuestan un millón de id de transmisión y ningún objeto en memoria.
- **Un pack vacío hace avanzar la máquina de estados.** En una rama, un pack vacío es una transición sin datos (`Waiting` → `Start`
  arriba). El código generado en los dos extremos lo comprueba como cualquier otro pack.
- **Como tipo de campo, un pack vacío se convierte en `bool`.** Un campo cuyo tipo es un pack vacío solo puede estar presente o
  ausente, por eso AdHocAgent reemplaza el tipo por `bool` y muestra una advertencia. Una clase vacía que ninguna rama envía no es
  un pack, sino un conjunto de constantes: un lugar para constantes y declaraciones anidadas.

→ MANUAL: [Packs vacíos](MANUAL.es-ES.md#empty-packs) · [Un pack vacío como tipo de campo](MANUAL.es-ES.md#an-empty-pack-as-a-field-type)

<a id="bit-fields-small-values-share-the-packs-bits"></a>
### Campos de bits: los valores pequeños comparten los bits del pack

En **cualquier** pack, un campo pequeño no recibe su propio byte. Un campo es pequeño cuando todos sus valores caben en 7 bits, y
en un campo opcional, «ninguno» cuenta como un valor más. Los campos pequeños van al **almacenamiento de bits** del pack, donde sus
bits se empaquetan juntos. El total se redondea a bytes completos una sola vez, para todo el pack.

```csharp
enum Gear { Park, Drive, Reverse }

public class Status
{
    long                    at;         // 8 bytes, fijo
    bool                    ignition;   // 1 bit
    bool?                   door_open;  // 2 bits: false, true, ninguno
    Gear                    gear;       // 2 bits: 3 valores
    Gear?                   wanted;     // 2 bits: 3 valores + ninguno
    [MinMax(0, 100)] byte   fuel_pct;   // 7 bits: 101 valores
    [MinMax(-20, 20)] sbyte tilt;       // 6 bits: 41 valores
    [D(+32)] string         driver;     // una cadena: no es un campo de bits
}
```

![Arriba: el pack Status en la transmisión. Tiene su id y los 8 bytes del campo long at. Después vienen 3 bytes de almacenamiento de bits, un byte de bits de nulo y la cadena driver. Debajo, una vista ampliada muestra el almacenamiento de bits como 24 bits en tres bytes. El bit 0 es el primero, y los campos están en el orden de declaración. Campo ignition: 1 bit (bool). Campo door_open: 2 bits (bool?: false, true, ninguno). Campo gear: 2 bits (Gear). Campo wanted: 2 bits (Gear?). Campo fuel_pct: 7 bits (de 0 a 100), que continúan en el byte 1. Campo tilt: 6 bits (de -20 a 20), que continúan en el byte 2. Después hay 4 bits sin usar. Cada campo contiene su código, que es el valor menos min. «Ninguno» es un código más dentro del campo. Abajo: seis campos pequeños con un byte cada uno ocuparían 6 bytes. En el almacenamiento de bits ocupan 3 bytes, y se usan 20 bits.](docs/img/readme-bit-storage.es-ES.svg)

- **Qué se convierte en campo de bits:**
  - `bool` (1 bit),
  - `bool?` (2 bits: false, true, ninguno),
  - una enumeración con 128 códigos como máximo (en una enumeración opcional, el código de «ninguno» es uno de estos 128),
  - un número cuya amplitud `[MinMax]`, más uno para «ninguno» si el número es opcional, queda por debajo de 128.

  El campo ocupa el menor número de bits que contiene su código más grande.
- **«Ninguno» cuesta un código, no un byte.** Un campo de bits opcional guarda su ausencia como un código más dentro de sus propios
  bits. `Gear?` con tres valores sigue ocupando 2 bits.
- **El pack fija el número de bytes, no el campo.** Los seis campos pequeños de arriba ocupan 20 bits, así que juntos ocupan
  3 bytes en la transmisión.
- **Tu código ve tipos ordinarios.** Los getters y setters usan `bool`, `bool?`, `Gear` y `byte`. Los bits se quedan dentro del
  código generado y en la transmisión.

→ MANUAL: [Campos de bits](MANUAL.es-ES.md#bit-fields-small-values-share-the-packs-bits) ·
[Restringir un campo primitivo con MinMax](MANUAL.es-ES.md#narrowing-a-primitive-field-with-minmax) ·
[Valores ausentes en la transmisión](MANUAL.es-ES.md#absent-values-on-the-wire) ·
[La disposición de un pack en la transmisión](MANUAL.es-ES.md#the-layout-of-a-pack-on-the-wire)

<a id="value-packs-a-pack-that-is-a-number"></a>
### Value Packs: un pack que es un número

Un pack cuyos campos caben juntos en 64 bits es un **Value Pack**. El generador lo convierte en un entero, sin objeto, sin
asignación en el heap y sin indirección. Esto se cumple siempre en C#, Java, Rust, Go, C++ y C, y en TypeScript mientras el pack
quepa en 53 bits. Tú no marcas un Value Pack: el generador lo encuentra.

```csharp
class Position                      // 48 bits: un Value Pack
{
    float x;
    byte  layer;
    byte  flags;
}

class Status                        // 6 bits: un Value Pack
{
    [MinMax(0, 7)] byte priority;   // 3 bits
    bool                is_leader;  // 1 bit
    [MinMax(0, 3)] byte mode;       // 2 bits
}

public class Order
{
    ulong              id;
    Status             status;      // 6 bits dentro del pedido
    Position           at;
    [D(16)] Position[] route;       // hasta 16 Value Packs: 16 números, sin objetos
}
```

![Izquierda: un pack ordinario Point3 con tres float, 96 bits. Un array de estos packs contiene una referencia por cada elemento. Cada referencia apunta a un objeto separado con un encabezado y los campos x, y y z. Cada elemento cuesta una asignación, un encabezado y un puntero que seguir. Derecha: el Value Pack Position con un float x, un byte layer y un byte flags, 48 bits. Un array de estos packs es un array de números de 64 bits, con x, layer y flags en ranuras fijas y 16 bits sin usar. Cada elemento es un entero, sin objeto y sin puntero, y se copia por valor. Abajo: el mismo Value Pack en tres lenguajes, con los mismos bytes en la transmisión: el id del pack y 6 bytes. En C#, es una estructura parcial Position sobre un ulong Value, con una propiedad por cada campo. En Java, es @Position long pos, con get, set y New estáticos, y nunca hay un objeto. En TypeScript, es type Position = number, y una clase solo por encima de 53 bits.](docs/img/readme-value-pack.es-ES.svg)

- **Qué cuenta:**
  - `bool`: 1 bit,
  - enteros, `float` y `double`: su ancho, o menos con `[MinMax]`,
  - `char`: 16 bits,
  - una enumeración: el ancho de su código,
  - `DateTime`: 64 bits,
  - otro Value Pack: su propio ancho.

  Un pack que cabe en 64 bits solo gracias a sus rangos `[MinMax]` también es un Value Pack. Las cadenas, las colecciones, `Binary`
  y los flujos nunca forman parte de un Value Pack.
- **En la transmisión.** Cuando envías un Value Pack solo, se transmite como su id y sus bits, redondeados a bytes completos. Por
  ejemplo, el pack `Progress` de 23 bits del propio AdHoc ocupa un id y 3 bytes.
- **El mismo pack en todos los lenguajes, con los mismos bytes.** Por ejemplo:
  - C#: un `partial struct` sobre un entero sin signo, con una propiedad por cada campo.
  - Java: el pack es una anotación sobre un tipo primitivo, `@Position long`, con funciones de acceso estáticas. El código generado nunca crea un objeto para él.
  - TypeScript: el pack *es* un `number` (una clase solo por encima de 53 bits).

  El código que usa el pack se ve igual en Java y en TypeScript:

  ```java
  @Position long pos = Position.New.of( 1.5f, (char) 3, (char) 4 );   // campos en el orden de declaración
  pos = Position.set.x( pos, 2.5f );                                   // un valor: el setter devuelve el nuevo pack
  float x = Position.get.x( pos );
  ```

- **En cualquier lugar donde pueda ir un tipo.** Un Value Pack puede ser un campo, un elemento de array, una clave o un valor de
  Map, o un elemento de Set. Un array de Value Packs es un array de números. Un Value Pack anulable recibe un código `NULL` que está
  fuera de su rango.
- **Aplanamiento inteligente.** Un campo cuyo tipo es un Value Pack con un solo campo recibe el tipo de ese único campo. Por
  ejemplo, si usas `class Temperature { float celsius; }` como `Temperature measurement;`, el generador crea `float measurement`. Un
  campo anulable sigue siendo anulable.

→ MANUAL: [Value Packs](MANUAL.es-ES.md#value-packs) · [Cómo se distribuye un Value Pack](MANUAL.es-ES.md#how-a-value-pack-is-laid-out) ·
[Aplanamiento inteligente](MANUAL.es-ES.md#smart-flattening) ·
[El Value Pack generado en cada lenguaje](MANUAL.es-ES.md#the-generated-value-pack-in-each-language) ·
[Trabajar con un Value Pack en Java y TypeScript](MANUAL.es-ES.md#working-with-a-value-pack-in-java-and-typescript)

<a id="beyond-64-bits-an-empty-pack-with-a-header"></a>
### Más allá de 64 bits: un pack vacío con encabezado

Un Value Pack no puede tener más de 64 bits. Tres coordenadas (`float x, y, z`, 12 bytes) forman un pack ordinario, que cuesta un
objeto por cada pack que envías. Para evitar este costo, usa un **pack vacío** que lleve los valores en un **encabezado**.

```csharp
class Position { }                              // un pack vacío: solo viaja su id

interface Link : Connects<Station, Drone>
{
    class XYZ : HeaderFor<Position>             // las coordenadas viajan en el encabezado
    {
        public float x;
        public float y;
        public float z;
    }

    [____________r<Position>]
    struct Live { }
}
```

![Dos filas. Arriba: un pack ordinario Point3 con tres float. El emisor crea new Point3(), un objeto por cada mensaje, y la cola contiene una referencia. En la transmisión van el id del pack y x, y, z. El receptor crea otro new Point3() antes del manejador. Abajo: un pack vacío Position con el encabezado XYZ : HeaderFor<Position>, que contiene float x, y y z. La llamada send(x, y, z, ...) entrega tres números, y la cola contiene los valores. En la transmisión van los mismos bytes: el id del pack y 12 bytes. El receptor entrega al manejador una vista del encabezado XYZ sobre el búfer de recepción, y el manejador lee x(), y() y z() de ella. Debajo: no hay ningún objeto en ninguno de los dos lados. Los campos del encabezado son tipos primitivos individuales que no son anulables, y MinMax está permitido. Lee los valores en el manejador, porque el siguiente pack sobrescribe la vista.](docs/img/readme-header-trick.es-ES.svg)

- **Se envía como números.** El `send` generado de `Position` recibe `x`, `y` y `z` como parámetros y los pone en la cola de envío
  de la conexión como valores. No se crea ningún objeto de pack, porque un pack vacío no tiene objeto.
- **Se recibe como una vista.** El lado receptor tampoco crea ningún objeto. Su manejador recibe el encabezado como una vista sobre
  el búfer de recepción y lee `x()`, `y()` y `z()` directamente de ella. Lee los valores en el manejador, porque el siguiente pack
  los sobrescribe.
- **Los mismos bytes.** En la transmisión, el pack es su id y 12 bytes, el mismo costo que un pack `{ float x, y, z; }`. Como
  cualquier campo, un campo del encabezado puede ser más estrecho con `[MinMax]`.
- **Se aplican las reglas de los encabezados.** Los campos del encabezado son tipos primitivos individuales que no son anulables: `bool`,
  enteros, `float`, `double`. No se permiten cadenas, arrays ni packs anidados. Un encabezado que declaras en una conexión va en las
  dos direcciones de esa conexión.

→ MANUAL: [Un pack vacío con encabezado](MANUAL.es-ES.md#an-empty-pack-with-a-header-values-without-an-object) ·
[Encabezados de pack](MANUAL.es-ES.md#pack-headers-headerfor) · [Packs vacíos](MANUAL.es-ES.md#empty-packs)

<a id="packs-without-implementation-straight-into-your-own-structures"></a>
### Packs sin implementación: directamente en tus propias estructuras

Puedes obtener cada pack **con** implementación o **sin** ella, y lo eliges para cada host, lenguaje, pack e incluso campo. Con
implementación (`+`, el valor predeterminado), el generador crea una clase que contiene los datos. Sin implementación (`-`), el
generador crea solo una interfaz, y tus propios objetos la implementan:

- Cuando se recibe un pack, el analizador llama a uno de tus **setters** por cada campo, a medida que decodifica el campo del búfer
  del socket.
- Cuando se envía un pack, el serializador llama a uno de tus **getters** por cada campo, a medida que escribe el campo en el búfer
  del socket.

No se asigna ningún objeto generado, y ninguno de los dos lados guarda una copia del pack. Los datos van del búfer del socket
directamente a tus estructuras: tus registros, columnas, búferes circulares y colecciones. Cuando envías, los datos vuelven de estas
estructuras directamente al búfer del socket.

![Dos filas. Cada fila muestra las dos direcciones de un pack. Fila superior, concreto (+): el búfer de recepción entrega los bytes al analizador generado. El analizador rellena un objeto de pack generado, y después tu código lo lee. Para enviar, tu código rellena un objeto de pack generado, y el serializador lo copia en el búfer de envío. Fila inferior, abstracto (-): el analizador llama a los setters de tu propio objeto, campo por campo, cuando llegan los bytes. Para enviar, el serializador llama a los getters de tu objeto, campo por campo. En las dos direcciones, no hay ningún objeto de pack generado.](docs/img/dev-10-impl-modes.es-ES.svg)

```csharp
/// <see cref='InJAVA'/>--          // Java: todos los packs de este host sin implementación
struct Broker : Host { }
```

El primer carácter después del marcador fija quién contiene los datos, y el segundo fija si el generador crea los métodos de
igualdad y de hash. `++` y `+-` son concretos, y `-+` y `--` son abstractos. Después tu código indica al `_Allocator` generado cuál
de tus objetos recibe cada pack:

```java
Broker._Allocator.DEFAULT.new_Producer_Append = receiver -> myLog.nextSlot();   // un Producer.Append entrante llega a tu objeto
```

- **Los arrays llegan en ventanas.** Tu código recibe un array de elementos de un byte (`Binary`, `byte`, una enumeración de un
  byte) como ventanas del propio búfer de recepción. Así tu código puede copiar un bloque completo a su búfer circular, columna o
  archivo en una sola operación. Los arrays de elementos más anchos que se transmiten tal como se almacenan llegan en ventanas de
  elementos completos. Los elementos empaquetados en bits llegan en grupos completos de ocho.
- **Un modelo, no dos.** Un host de base de datos, un broker o una biblioteca cliente conserva sus propias estructuras y obtiene una
  capa de red. No necesita un segundo modelo que mantener sincronizado ni una conversión de cada pack en cada dirección.
- **Para cada host, no para cada protocolo.** El mismo pack puede ser abstracto en el host que lo conecta a un sistema existente y
  concreto en un cliente nuevo. Los bytes en la transmisión son los mismos en los dos casos.

→ MANUAL: [Modificadores de implementación](MANUAL.es-ES.md#implementation-modifiers-who-holds-the-data) ·
[Elegir + o -](MANUAL.es-ES.md#choosing--or---generated-objects-or-your-own-structures) ·
[Gestión de la implementación](MANUAL.es-ES.md#implementation-management-host-pack-and-field-rules) ·
receta [R15. Ingesta directa en tus propias estructuras de datos](#r15-ingest-straight-into-your-own-data-structures)

<a id="virtual-connections-through-hosts-that-cannot-read"></a>
## Conexiones virtuales: a través de hosts que no pueden leer

*Dos hosts se comunican como si tuvieran una conexión directa, pero sus bytes pasan por retransmisores que no los analizan ni
tienen las claves.*

Algunos hosts solo pueden llegar a su par a través de un host intermedio. Por ejemplo:

- Un navegador llega a un servidor solo a través de una puerta de enlace.
- Un técnico llega a un vehículo solo a través del backend.
- Un dispositivo detrás de una NAT solo es accesible a través de un broker.

Normalmente el host intermedio decodifica cada mensaje y lo vuelve a codificar, por eso necesita todos los esquemas, todas las
claves y memoria para el mensaje más grande. Además, debes compilarlo de nuevo después de cada cambio del protocolo. En AdHoc,
declaras los dos extremos y los hosts que hay entre ellos. Cada host intermedio recibe un **Relay** generado que reenvía los bytes,
pero no los lee:

```csharp
interface ViewerToEdge : Connects<Viewer, Edge> { [_____lr_____<Beat>] struct One { } }   // tramos físicos
interface EdgeToHub    : Connects<Edge, Hub>    { [_____lr_____<Beat>] struct One { } }
interface HubToServer  : Connects<Hub, Server>  { [_____lr_____<Beat>] struct One { } }

[Zstd, ChaCha20]                                                        // de extremo a extremo: los retransmisores llevan texto cifrado
interface ViewerToServer : VirtuallyConnects<Viewer, Server, (Edge, Hub)>
{
    [L____________<Live, WatchSub>]
    struct Start { }

    [____________r<WatchEvent>]
    [L____________<Start, WatchUnsub>]
    struct Live { }
}
```

Con `ADHOC_VERBOSE=1`, AdHocAgent muestra la ruta que encontró: `The virtual connection ViewerToServer (…) is routed Viewer → Edge →
Hub → Server over ViewerToEdge + EdgeToHub + HubToServer`.

![Cuatro hosts en fila. Viewer: un navegador en TypeScript. Edge: una puerta de enlace pública en Java. Hub: un enrutador interno en Java. Server: privado, en Java. Tramos físicos: WebSocket de Viewer a Edge, y TCP de Edge a Hub y de Hub a Server. Edge y Hub ejecutan cada uno un Relay generado. Arriba, un arco morado discontinuo une Viewer y Server. Es ViewerToServer, una sola conexión de extremo a extremo, con los mismos actores, máquinas de estados, RPC y sesiones que en un enlace directo. Los dos extremos contienen los actores, los estados y los packs, y ejecutan la cadena Zstd y ChaCha20. Debajo de los tramos: cada tramo físico lleva fragmentos sellados de muchos túneles. Cada fragmento empieza con un id de túnel (un byte para MaxTunnels 256). Después del id vienen bytes que el retransmisor nunca decodifica. Tres hechos. Primero, el retransmisor no tiene ningún esquema ni ninguna clave, y usa una sola región de memoria para una carga útil de cualquier tamaño. Segundo, después de un cambio del protocolo, compilas de nuevo los dos extremos, y los retransmisores se quedan como están. Tercero, una cadena en la conexión se ejecuta solo en sus dos extremos: ChaCha20 oculta, y un MAC agrega integridad.](docs/img/readme-vc-overview.es-ES.svg)

- **Una conexión ordinaria, de extremo a extremo.** `Viewer` y `Server` obtienen los mismos packs, actores, máquinas de estados,
  RPC, plazos, grupos y entrega garantizada que en una conexión directa. Los hosts intermedios no forman parte de la conversación.
- **Retransmisores que no pueden leer.** Cada host del `PATH` recibe un `Relay` generado. El retransmisor mueve los fragmentos del
  túnel de una conexión a la otra y no los decodifica. No tiene el esquema de los packs que van dentro, ni claves, ni un búfer para
  un mensaje completo. Una carga útil de cualquier tamaño pasa con memoria constante. Un extremo remoto lento también frena el
  extremo cercano, así que el host intermedio no se llena de datos.
- **Después de un cambio del protocolo, compila de nuevo solo los extremos.** Los retransmisores no saben nada de los packs que
  pasan por ellos, así que no generas ni despliegas de nuevo los retransmisores cuando estos packs cambian.
- **Compresión y cifrado de extremo a extremo.** Una cadena en la conexión virtual se ejecuta solo en sus dos extremos, así que con
  `[Zstd, ChaCha20]` de arriba, los retransmisores llevan texto cifrado comprimido. `ChaCha20` oculta, pero no autentica. Para la
  integridad, agrega una etapa MAC propia.
- **Muchos túneles sobre una conexión portadora.** Los bytes de una conexión virtual entre sus dos hosts forman un **túnel**, y
  muchos túneles comparten los tramos físicos. `MaxTunnels` fija cuántos túneles pueden estar abiertos al mismo tiempo, y también
  el ancho del id de túnel en la transmisión:

  | `MaxTunnels` | Id de túnel |
  |:--|:--|
  | 1 | sin id |
  | 256 (el valor predeterminado) | un byte |
  | 65 536 | dos bytes |

- **Muchos saltos, en cualquier orden.** `PATH` es un host o una tupla de hosts, en cualquier orden. A partir de estos hosts,
  AdHocAgent encuentra la única cadena física de `L` a `R`. Detiene la ejecución si la cadena no existe, es ambigua o pasa dos
  veces por un host.
- **Solo una tubería.** Un `VirtuallyConnects` con el cuerpo vacío es un túnel de bytes en bruto para tu propio protocolo.

Dónde es útil: [R6. Una puerta de enlace que nunca necesita actualizar el esquema](#r6-a-gateway-that-never-needs-a-schema-update) ·
[R3. Un puerto público para muchos servicios](#r3-one-public-port-for-many-services) ·
[R17. Una capa intermedia que no lee la carga útil](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing).

→ MANUAL: [Conexiones virtuales y retransmisores](MANUAL.es-ES.md#virtual-connections-and-relays) ·
[Declarar una conexión virtual](MANUAL.es-ES.md#declaring-a-virtual-connection) ·
[Cómo encuentra el agente la ruta](MANUAL.es-ES.md#how-the-agent-finds-the-route) ·
[MaxTunnels y MaxStream_KiloBytes](MANUAL.es-ES.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay: la primitiva de tiempo de ejecución en un host retransmisor](MANUAL.es-ES.md#relay-the-runtime-primitive-on-a-relay-host) ·
[Cadenas de transformación sobre un túnel](MANUAL.es-ES.md#transform-chains-over-a-tunnel)

<a id="why-generate-code-from-a-description"></a>
## Por qué generar código a partir de una descripción

*Como otros generadores de código, AdHoc genera código a partir de una descripción en un lenguaje específico de dominio (DSL), y se
aplican las ventajas conocidas de este método. Pero una descripción de AdHoc abarca el sistema completo, no solo sus mensajes, así
que las ventajas van más allá.*

Cuando escribes un protocolo a mano, lo escribes muchas veces:

- un codificador y un decodificador para cada mensaje en cada lenguaje,
- un switch de despacho para cada conexión,
- una máquina de estados en cada lado,
- el código de reconexión y reenvío.

Todo este código debe mantenerse coherente. Con una descripción, declaras todo una sola vez, y un generador escribe el código.
La tabla muestra qué significan en AdHoc las cuatro ventajas comunes del código generado a partir de una descripción DSL:

| Ventaja común | En AdHoc |
|:--|:--|
| Menos código que escribir a mano | No escribes a mano serializadores, analizadores, despacho, máquinas de estados ni manejo de sesiones. Tu código va en puntos de inyección marcados. |
| Menos errores | Antes de que nada salga de tu computadora, AdHocAgent compila la descripción y la comprueba con todas las reglas de AdHoc. El generador crea los dos extremos de una conexión a partir de la misma declaración. |
| La misma implementación en todas partes | Una descripción da código para cada host, en cada lenguaje de ese host (C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart y Python). Todo este código escribe los mismos bytes. |
| Un solo lugar que cambiar | Editas la descripción, ves a qué hosts afecta la edición, generas el código de nuevo y lo despliegas. Tu propio código se conserva. |

![Una descripción, de izquierda a derecha. Una tarjeta naranja: MyProtocol.cs, un solo archivo C#. Declara packs y campos, hosts y lenguajes, conexiones, actores, estados y ramas, sesiones y packs garantizados, flujos, cadenas y trims, conexiones virtuales y puertos. Un cuadro gris AdHocAgent: en tu computadora, Roslyn compila el archivo. AdHocAgent lo comprueba con todas las reglas de AdHoc y escribe las tablas de numeración en el archivo. En el primer error, la ejecución se detiene y no se sube nada. Un cuadro morado del generador en la nube: código para cada host en cada lenguaje de ese host. Tres tarjetas amarillas de host: Device en C#, Server en Java, Browser en TypeScript. Cada tarjeta tiene el mismo pack Reading, las mismas constantes MIN, MAX y STR_LEN_MAX, la misma máquina de estados y la misma franja de 15 bytes. Abajo, un camino discontinuo va de la descripción de vuelta a los hosts para cada cambio posterior. Editas MyProtocol.cs, AdHocAgent .cs~ muestra los hosts a los que afecta la edición, generas el código de nuevo y lo despliegas. La fusión inteligente conserva tu código.](docs/img/readme-one-description.es-ES.svg)

<a id="what-you-write-and-what-is-generated"></a>
### Qué escribes tú y qué se genera

El código de un host tiene tres partes:

| Parte | Qué contiene |
|:--|:--|
| el código generado | los packs con sus serializadores y analizadores, las clases de conexión con su transmisor y su receptor, los actores con sus estados y el despacho de packs, las constantes |
| la biblioteca de tiempo de ejecución | los transportes (TCP, WebSocket, UDP), los búferes, las colecciones, la compresión y los algoritmos de cifrado |
| tu código | dos lugares: los puntos de inyección dentro de los archivos generados y el código alrededor del código generado |

En los puntos de inyección, tu código define:

- qué significa un pack recibido,
- qué empieza cuando el actor entra en un estado,
- qué hace un tiempo de espera.

Alrededor del código generado, tu código crea los transportes, se conecta, envía packs y es dueño de tus estructuras de datos. El
ejemplo de abajo es un punto de inyección en el código C# generado del propio protocolo de AdHoc:

```csharp
case Agent.AdHocProtocol.Server_.Info.__id_:
    actor.OnNewState(conn, CLOSE_.ONE);     // generado: la máquina de estados ha avanzado
#region> Info OnReceived Event
    // tu código: qué significa aquí recibir Info
#endregion> ĀĄÿĀĄ.OnReceivedEvent
```

Las líneas entre `#region>` y `#endregion>` son tuyas. El siguiente despliegue usa los caracteres después de `#endregion>` para
volver a encontrar estas líneas.

Para ver por dónde empezar, pide al despliegue el **programa de demostración** de un host: `demo.cs` en C#, `demo.ts` en
TypeScript, una carpeta `demo/` en Java. El programa de demostración muestra los métodos que debes proporcionar, un transporte
listo para usar y los packs que envía el programa de demostración
([Qué genera AdHoc para cada host](MANUAL.es-ES.md#what-adhoc-generates-for-each-host)).

También puedes trabajar sin objetos generados: para cada host, lenguaje, pack y campo, eliges concreto o abstracto. Un pack
concreto es una clase que contiene los datos, y un pack abstracto es una interfaz que implementan tus propias estructuras. En un
pack abstracto, el código generado lee de tus objetos y escribe en ellos directamente. Los bytes en la transmisión son los mismos
en los dos casos.

![Un programa de host como una pila de bloques. Una capa naranja delgada arriba: tu código alrededor del código generado. Crea transportes, se conecta, envía y contiene tus estructuras de datos. Un bloque amarillo grande: el código generado. Contiene packs con serializadores y analizadores, la conexión con transmisor y receptor, y actores con estados y despacho. También contiene guardas de estado, epochs y tiempos de espera, sesiones y entrega garantizada, y constantes como MIN, MAX y STR_LEN_MAX. Tres de estas partes tienen pequeñas muescas naranjas. Son los puntos de inyección, donde tu código define qué significa un pack, qué inicia un estado y qué hace un tiempo de espera. Un bloque gris abajo: la biblioteca de tiempo de ejecución con los transportes TCP, WebSocket y UDP, búferes, colecciones, Zstd y ChaCha20. A la derecha, con contornos naranjas, está el código que debes escribir a mano sin AdHoc. Este código incluye un codificador y un decodificador para cada mensaje y lenguaje, y un switch de despacho para cada conexión. También incluye una máquina de estados en cada lado, y estas máquinas de estados deben mantenerse coherentes. La lista también incluye reconexión, repetición y confirmaciones, comprobaciones de longitud y tamaño, y constantes copiadas en cada host. Una flecha amarilla va de esta lista al bloque generado: todo esto se convierte en declaraciones.](docs/img/readme-who-writes-what.es-ES.svg)

→ MANUAL: [El código generado y tu código en tiempo de ejecución](MANUAL.es-ES.md#generated-code-and-your-code-at-runtime) ·
[Qué genera AdHoc para cada host](MANUAL.es-ES.md#what-adhoc-generates-for-each-host) · [Puntos de inyección](MANUAL.es-ES.md#injection-points) ·
[Objetos generados o tus propias estructuras](MANUAL.es-ES.md#choosing--or---generated-objects-or-your-own-structures)

<a id="errors-stopped-before-any-code-exists"></a>
### Errores detenidos antes de que exista código

Una descripción pasa por dos compuertas antes de que el código generado llegue a tu proyecto:

1. **El compilador de C#.** Una descripción es código C# ordinario, así que tu IDE muestra los errores de compilación mientras
   escribes. AdHocAgent compila la descripción con Roslyn.
2. **Las reglas de AdHoc.** AdHocAgent comprueba los archivos de descripción que proporcionas y detiene la ejecución en el primer
   error. Nada sale de tu computadora mientras la descripción tenga errores. Algunas de las reglas:
   - Solo un lado puede liderar un estado.
   - Un lado puede atribuirse un pack solo una vez en un estado.
   - Se rechaza un rango de un solo valor.
   - Se rechaza un varint cuya amplitud cabe en un byte, con una sugerencia para usar `[MinMax]`.
   - Un tramo garantizado necesita una conexión que conserve su sesión.

   Dos de estos errores, con sus correcciones:

   ```csharp
   [MinMax(5, 5)]         byte  level;    // ✗ "declares a range of a single value": declara una constante en su lugar
   [A(1_000, 1_100)]      int   offset;   // ✗ "declares a value span that fits in a single byte ... Use [MinMax(min, max)]"
   [MinMax(1_000, 1_100)] int   offset;   // ✓ 101 valores: 7 bits en la transmisión
   ```

El generador crea los dos extremos de cada conexión a partir de una sola declaración, así que un campo no puede tener tipos
distintos en un host y en su par.

![Una pista horizontal desde la descripción hasta el código generado, a través de dos compuertas. Compuerta 1: el compilador de C# (Roslyn), con los mismos errores que tu IDE muestra mientras escribes. Por ejemplo, un nombre de host mal escrito, Colector, en una declaración Connects es un tipo desconocido. Compuerta 2: las reglas de AdHoc, que AdHocAgent comprueba en tu computadora. Cuatro ejemplos rojos se detienen en esta compuerta. Dos de ellos son un estado donde los dos lados lideran y un pack atribuido dos veces en un estado. Los otros dos son MinMax(5, 5) como rango de un solo valor y A(1_000, 1_100) como varint cuya amplitud cabe en un byte. Después de la compuerta 2 hay un límite discontinuo: nada sale de tu computadora mientras la descripción tenga errores. Al final: código generado para cada host.](docs/img/readme-gates.es-ES.svg)

→ MANUAL: [La canalización](MANUAL.es-ES.md#the-pipeline-from-a-description-to-running-code) ·
[Una descripción es C# compilado](MANUAL.es-ES.md#a-description-is-compiled-c) ·
[Reglas de actor, estado y rama](MANUAL.es-ES.md#actor-state-and-branch-rules-at-a-glance) · [La regla de un byte](MANUAL.es-ES.md#the-one-byte-rule)

<a id="one-description-every-language-the-same-bytes"></a>
### Una descripción, todos los lenguajes, los mismos bytes

Un host nombra sus lenguajes en su comentario de documentación, y una sola descripción da al host su código en cada uno de estos
lenguajes:

```csharp
/// <see cref="InCS"/>
struct Device : Host { }    // generado en C#

/// <see cref="InJAVA"/>
struct Server : Host { }    // generado en Java

/// <see cref="InTS"/>
struct Browser : Host { }   // generado en TypeScript
```

Como resultado, un dispositivo en C#, un backend en Java y un cliente de navegador en TypeScript usan el mismo protocolo, no tres
implementaciones de él:

- Los rangos y los límites se convierten en las mismas constantes generadas en todos los lenguajes (`MIN`, `MAX`, `NULL`, `ZERO`,
  `STR_LEN_MAX`).
- Los Value Packs escriben los mismos bytes en todos los lenguajes.
- Tus comentarios de documentación se convierten en la documentación del código generado.

Esto también se cumple para un host en C++, Rust, Go, Swift, C, Dart o Python: `InCPP`, `InRS`, `InGO`, `InSwift`, `InC`, `InDart`,
`InPy`.

→ MANUAL: [Lenguajes de destino](MANUAL.es-ES.md#target-languages-of-adhoc) ·
[Constantes de rango](MANUAL.es-ES.md#range-constants-in-the-generated-code) ·
[El Value Pack generado en cada lenguaje](MANUAL.es-ES.md#the-generated-value-pack-in-each-language) ·
[Documentación en el código generado](MANUAL.es-ES.md#documentation-in-the-generated-code)

<a id="one-place-to-change-with-a-report-of-its-reach"></a>
### Un solo lugar que cambiar, con un informe de su alcance

A mano, un cambio del protocolo significa un cambio en cada programa que lo usa: el firmware del dispositivo, el backend, el
cliente de navegador. Además, debes buscar para asegurarte de que no olvidaste ningún programa. Con una descripción, el cambio es
una sola edición.

Antes de que el generador cree código, `AdHocAgent MyProtocol.cs~` compara la descripción con su versión anterior, de forma
predeterminada la versión que guardó tu último despliegue. El informe nombra cada host al que afecta la edición y el motivo. Es una
página para ti y JSON para una canalización, que entonces puede rechazar una edición que afecta a una generación congelada.

Después haces los mismos pasos que la primera vez: generas el código de nuevo y lo despliegas en tus proyectos. La fusión
inteligente mueve el código de tus puntos de inyección a los archivos nuevos. Antes de que un despliegue sobrescriba archivos,
AdHocAgent hace copias de seguridad de ellos y scripts que los restauran.

Cuando cambias el nombre de un pack, host, conexión, actor o estado, o lo mueves, nada cambia en la transmisión. Las identidades
están en las tablas de numeración, no en los nombres. Pero cuando agregas, quitas o reordenas campos, lo que se transmite cambia, y
el informe muestra a qué hosts afecta el cambio.

![Un cambio del protocolo, de dos maneras. Izquierda, sin generador: el cambio se convierte en tres ediciones a mano en tres repositorios, para un dispositivo en C#, un backend en Java y un cliente en TypeScript. Una de estas ediciones falta y está marcada en rojo, y la edición rompe una generación anterior de dispositivos. Derecha, con AdHoc: una sola edición de MyProtocol.cs. AdHocAgent .cs~ muestra los hosts a los que afecta la edición: Device y Server se deben actualizar, pero la edición no afecta a Browser ni al DeviceV1 congelado. Una nueva ejecución del generador da el código de cada host afectado en cada lenguaje de ese host. El despliegue pone el código en estos proyectos. Allí, la fusión inteligente conserva tu código, y antes se hace una copia de seguridad.](docs/img/readme-one-place-to-change.es-ES.svg)

→ MANUAL: [El informe de impacto .cs~](MANUAL.es-ES.md#the-cs-impact-report) ·
[Proteger una generación congelada en una canalización](MANUAL.es-ES.md#guarding-a-frozen-generation-in-a-pipeline) ·
[Qué cambia el formato de transmisión y qué no](MANUAL.es-ES.md#what-changes-the-wire-and-what-does-not) · [Fusión inteligente](MANUAL.es-ES.md#smart-merge) ·
[Copias de seguridad automáticas](MANUAL.es-ES.md#automated-backups-and-restoration) ·
[Identidad en una tabla, posición en un pack](MANUAL.es-ES.md#identity-in-a-table-position-in-a-pack)

<a id="the-description-is-c-and-describes-the-whole-system"></a>
### La descripción es C# y describe todo el sistema

Una descripción es un archivo C# en un proyecto .NET, así que las herramientas que ya usas funcionan con ella. El IDE compila la
descripción, te permite navegar por ella y cambia el nombre de un elemento en toda la descripción. Ese cambio de nombre conserva el
id de transmisión, porque el número se queda en la tabla de numeración. Un lenguaje de esquemas separado necesitaría sus propias
herramientas.

Una descripción contiene más que mensajes:

- packs y campos,
- hosts y sus lenguajes,
- conexiones, actores, estados y ramas,
- sesiones y tramos garantizados,
- flujos, cadenas de transformación y trims,
- conexiones virtuales y multiplexores.

Qué host habla con qué host, en qué orden y qué ocurre cuando falla un socket son declaraciones, no texto en un documento de
diseño. El diseño es la entrada del generador, así que no puede quedar desactualizado. AdHocAgent y el generador de AdHoc también
se comunican mediante un protocolo descrito y generado de esta manera (consulta [Cómo se organiza AdHoc](#how-adhoc-is-organized)).

La generación de código funciona como un servicio en la nube, y accedes a ella con un UUID volátil personal. La comprobación de una
descripción (`ADHOC_PARSE_ONLY=1`) y el informe de impacto `.cs~` se ejecutan en tu computadora, y no se sube nada.

A petición, el mismo generador también está disponible como un dispositivo que pones en tu propia red. Entonces tus descripciones y
el código generado no salen de tu red, así que nadie de fuera puede ver ni saber qué generas. Para pedir el dispositivo, abre un
issue en el repositorio privado que obtienes [al inscribirte](GETTING_STARTED.es-ES.md#step-2-get-your-personal-volatile-uuid).

→ MANUAL: [Una descripción es C# compilado](MANUAL.es-ES.md#a-description-is-compiled-c) ·
[El modelo: del proyecto a los bytes](MANUAL.es-ES.md#the-model-from-the-project-down-to-the-bytes) ·
[UUID](MANUAL.es-ES.md#uuid) · [Variables de entorno de AdHocAgent](MANUAL.es-ES.md#environment-variables-of-adhocagent)

<a id="ready-solutions"></a>
## Soluciones listas para usar

Los problemas reales necesitan muchas funcionalidades al mismo tiempo. Cada receta de abajo toma un problema que los equipos
resuelven a mano una y otra vez, en dispositivos, en backends y en aplicaciones. Después resuelve el problema con unas pocas
declaraciones. Cada receta da:

- el problema,
- lo que los equipos suelen construir a mano,
- la declaración de AdHoc,
- lo que ocurre en tiempo de ejecución,
- los límites.

El mapa muestra dónde encaja cada receta en un sistema, y la tabla muestra qué funcionalidades combina cada receta.

![Un sistema en tres zonas: campo e internet, perímetro, red privada. Las etiquetas naranjas de receta R1 a R22 están en los hosts y los enlaces a los que se refieren. Vehículos de dos generaciones de firmware, 3.x y una 2.x congelada, y una aplicación de teléfono inician la conexión con el puerto 443 de un host Edge. Cada socket empieza con el byte del host que inicia la conexión, su mux id. Un multiplexor dentro de Edge lee este byte y contiene las conexiones Telemetry, TelemetryLegacy y Shop (R2, R3, R4, R10, R13, R18). Una consola de navegador llega al backend a través de un hub retransmisor. Una línea morada discontinua junto a los enlaces físicos muestra su conexión virtual (R6, R7, R14). La misma consola de operador también inicia una conexión directa con un dron que está justo debajo de ella. El dron es un host C# con video en vivo. En este único enlace, el video sube y los comandos bajan (R19). Los sensores llegan al backend a través de una puerta de enlace que solo retransmite, y después a través del hub. Es una conexión virtual a través de dos retransmisores (R6, R13). Justo encima de esta puerta de enlace, un controlador de campo en C# o Java está en una línea serie hacia la puerta de enlace. La línea RS-485 son dos cables, con entramado para que el enlace se recupere después de un byte dañado (R22). Un robot o un cliente de juego usa UDP para hablar con un servidor de juego que tiene su propio puerto (R5). En la red privada, los hosts de backend están conectados entre sí mediante Connects<Node, Node> (R16). Ejecutan trabajos, suscripciones, conversaciones limitadas por rol, flujos de trabajo y salas de chat. Envían un pack a muchos suscriptores y no lo copian (R8, R9, R12, R14, R18, R20). Junto a ellos hay un almacén de objetos que guarda bytes que no puede leer (R1) y un broker de logs que envía a muchos consumidores (R11). También hay un host de ingesta que escribe en tus propias estructuras (R15) y una capa de auditoría que lee encabezados, no cargas útiles (R17). El enlace del servidor de juego también continúa hacia la red privada, hasta un host de supervisión. Este host almacena lo que recibe y lo difunde a tres observadores en la misma pasada (R21). Una leyenda: las líneas continuas son conexiones TCP o WebSocket, y las líneas punteadas son UDP. Las líneas moradas discontinuas son conexiones virtuales a través de un retransmisor, y una línea doble es una línea serie, UART o RS-485. Las etiquetas naranjas son recetas, y un cuadrado amarillo es el byte del host que inicia la conexión.](docs/img/readme-recipes-map.es-ES.svg)

| Receta | Combina | Dónde aparece |
|:--|:--|:--|
| [R1. Almacenamiento de objetos que guarda bytes que no puede leer](#r1-object-storage-that-keeps-bytes-it-cannot-read) | los mismos flujos fragmentados<br>un trim para cada campo: el objeto entero o una parte de él guardada tal cual, comprimida con `Zstd`, o comprimida y cifrada con un algoritmo de cifrado propio<br>secuencias de estados | registradores de caja negra, archivos históricos, almacenes de mensajes y de adjuntos, contenido multimedia grabado |
| [R2. Versionado sin campos de versión](#r2-versioning-without-version-fields) | generaciones como hosts, multiplexación, el informe de impacto `.cs~` en CI | firmware en servicio, versiones de aplicaciones, generaciones de servidores |
| [R3. Un puerto público para muchos servicios](#r3-one-public-port-for-many-services) | multiplexación, conexiones retransmitidas, el transporte cifrado | servidores perimetrales, clientes web y móviles, herramientas de administración |
| [R4. Un cliente que nunca pierde un pedido ni un evento](#r4-a-client-that-never-loses-an-order-or-an-event) | sesiones (`[Resumable]`), entrega garantizada, identidad y reclamación | teléfonos, rastreadores por red móvil, aplicaciones de servicio de campo |
| [R5. Garantizado donde importa, actualizado tras una reconexión](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) | `[UDP<…>]`, entrega garantizada, cadenas por pack, Value Packs | juegos multijugador, robots y drones en enlaces de radio |
| [R6. Una puerta de enlace que nunca necesita actualizar el esquema](#r6-a-gateway-that-never-needs-a-schema-update) | conexiones virtuales, el Relay generado, cadenas de extremo a extremo | puertas de enlace IoT, brokers NAT, navegadores y herramientas que llegan a hosts privados |
| [R7. Paneles y consolas en vivo en el navegador](#r7-live-dashboards-and-consoles-in-the-browser) | actores de grupo de funciones, RPC en las dos direcciones, actores con estado, TypeScript sobre WebSocket | consolas de operador, interfaces de administración, supervisión |
| [R8. Trabajos de larga duración con progreso, cancelación y plazos](#r8-long-running-jobs-with-progress-cancel-and-deadlines) | actores con estado, `MaxActiveInstances`, estados, `[Deadline]` | exportaciones, compilaciones, procesamiento por lotes |
| [R9. Suscripciones con distribución en abanico y concesiones](#r9-fan-out-subscriptions-with-leases) | actores `[Grouped]`, concesiones `[Idle]`, grupos entre conexiones y túneles | datos de mercado, configuración y alertas para toda la flota |
| [R10. Archivos, multimedia y actualizaciones OTA de cualquier tamaño, reanudables](#r10-files-media-and-ota-updates-of-any-size-resumable) | campos `Stream` y `File`, límites `[S(N)]`, un búfer por dirección, entrega garantizada | adjuntos, actualizaciones de firmware, archivos históricos |
| [R11. Un broker de logs que comprime una vez y distribuye en abanico](#r11-a-log-broker-that-compresses-once-and-fans-out) | un trim a una profundidad elegida de una cadena, `[Zstd]`, `[ChaCha20]` | logs de eventos, canalizaciones de análisis |
| [R12. Hosts de mínimo conocimiento](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) | Pack Sets con filtros de nombre y de etiqueta, ramas por estado, trims | sistemas con varios roles, integraciones con socios |
| [R13. Cada byte cuesta tiempo en el aire](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) | `[MinMax]`, varint, tipos de tiempo, Value Packs, atributos personalizados | telemetría por red móvil, satélite, radio de bajo consumo |
| [R14. Flujos de trabajo que impone el protocolo](#r14-protocol-enforced-workflows-no-command-out-of-order) | estados y ramas, el lado líder, `[Deadline]`, `[Idle]` | robots, válvulas, consolas de operador |
| [R15. Ingesta directa en tus propias estructuras de datos](#r15-ingest-straight-into-your-own-data-structures) | packs abstractos (`-`), un búfer por dirección, codificaciones compactas | adquisición de datos, puertas de enlace pequeñas con cargas útiles grandes |
| [R16. Un protocolo interno de clúster y una malla de servidores en el mismo puerto](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) | `Connects<Node, Node>`, multiplexación, tiempos de espera de conexión | brokers, mallas de servidores de chat y de juego |
| [R17. Una capa intermedia enrutada por metadatos y que no lee la carga útil](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) | encabezados de pack (`HeaderFor`), trims, tipos de tiempo | registros de auditoría, trazado |
| [R18. Chat y colaboración](#r18-chat-and-collaboration-rooms-presence-turn-taking) | actores de sala `[Grouped]`, presencia `[Idle]`, estados de turnos | chat, edición colaborativa, bots |
| [R19. Video y audio en vivo que se detienen ante un comando urgente](#r19-live-video-and-audio-that-stop-for-an-urgent-command) | packs `Stream` con nombre como segmentos, entramado interrumpible, el transmisor de un pack cada vez, direcciones independientes | drones y robots que envían video en flujo, intercomunicadores, cámaras de campo |
| [R20. Un pack, muchos destinatarios, ninguna copia](#r20-one-pack-many-recipients-no-copies) | `send` pone una referencia en la cola, y cada conexión serializa el mismo objeto con su propio cursor | eventos para todos los suscriptores, configuración para una flota, tics del juego |
| [R21. Recibir, almacenar y difundir en una sola pasada](#r21-receive-store-and-broadcast-in-one-pass) | un pack sin implementación, `Receiver.BytesCopy`, `Transmitter.Broadcaster`, un tramo garantizado de entrada | backends de supervisión, hubs de datos de mercado, servidores de chat con persistencia |
| [R22. Enlaces serie que se recuperan tras un byte dañado](#r22-serial-links-that-recover-after-a-damaged-byte) | `Receiver.Framing` y `Transmitter.Framing`: una trama por pack, un CRC-32C, resincronización en la siguiente marca | enlaces UART y RS-485, módems de radio |
| [R23. Roles y permisos: quién puede usar qué en un host](#r23-roles-and-rights-who-may-use-what-on-one-host) | una enumeración `[Role]`, `[Can<…>]` y `[Role(…)]` en packs, actores y RPC, `[Modify<…>]` en descripciones que extienden, puntos de inyección | consolas del personal, herramientas de administración, capas de una aplicación cliente |
| [R24. Un servidor, accesible a través de Cloudflare y directamente](#r24-one-server-reached-through-cloudflare-and-directly) | `chooseChain` por dirección, TLS 1.3 en el servidor, Noise dentro | un cliente web a través de una CDN y tus propios hosts directamente, en un puerto |

<a id="r1-object-storage-that-keeps-bytes-it-cannot-read"></a>
### R1. Almacenamiento de objetos que guarda bytes que no puede leer

*Dónde: los logs de viaje de un vehículo en un archivo histórico · mensajes de chat y adjuntos en un almacén multimedia · muestras de
telemetría en un backend de supervisión · video grabado · cualquier objeto guardado en una columna de una base de datos.*

**Problema.** Un almacén entre productores y consumidores guarda objetos para más tarde. Hay dos formas habituales, y cada una tiene
un problema:

- El almacén entiende cada tipo de objeto. Entonces debes compilar el almacén de nuevo después de cada cambio de esquema, y el almacén
  tiene las claves porque debe descifrar.
- El almacén recibe blobs serializados, comprimidos y cifrados a mano, fuera del protocolo.

**Hecho a mano.**

- un sobre con una longitud, un tipo y una versión,
- compresión y cifrado en el nivel de la aplicación, cada uno con su propia distribución de claves,
- un almacén que analiza los datos, o un almacén con blobs que nadie puede comprobar,
- después, todo esto a la inversa en el lado del consumidor, en cada lenguaje.

**AdHoc: el almacén guarda flujos que no lee.** Son los mismos flujos que en el resto de AdHoc. Un **trim** en un campo indica al
código generado de un tramo que se detenga en un punto seleccionado. En ese punto, el código generado entrega la carga útil como
bytes sin procesar, con el entramado de cualquier `Stream`: `[len][data] … [0]`.

El código del almacén pone estos bytes en tu propio sumidero a medida que llegan. Más tarde, el almacén los toma de tu propia fuente
cuando su socket está listo para enviar. Esto funciona para un blob de cualquier tamaño, con memoria constante. El video se mueve de
la misma forma en [R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command), y los archivos en [R10](#r10-files-media-and-ota-updates-of-any-size-resumable).

Dos decisiones describen cada objeto almacenado: qué parte del objeto es un blob y en qué forma guarda el almacén el blob.

| | guardado **tal cual** | guardado **comprimido** | guardado **comprimido y cifrado** |
|:--|:--|:--|:--|
| **todo el objeto es un blob** | `[Stream<In, Out>] Body doc;` | `[Zstd, Stream<In, Out>] Body doc;` | `[Zstd, AesCtr, Stream<In, Out>] Body doc;` |
| **una parte del objeto es un blob** (el almacén lee los otros campos) | los mismos trims en algunos campos del objeto | lo mismo | lo mismo |

Cada campo con trim tiene su propia cadena, por eso un objeto puede tener las tres formas a la vez. El almacén sigue leyendo los
campos ordinarios del objeto y los usa para indexar y filtrar:

```csharp
public class AesCtrAttribute : StreamCipherStageAttribute {    // una etapa de cifrado propia
    public AesCtrAttribute() { }
    public AesCtrAttribute(Binary[,] key, Binary[,] iv) { }     // el productor y el consumidor los inyectan en tiempo de ejecución
}

interface FromProducer : IfSendingFrom<Producer, ProducerToStore> { }   // el tramo que entra en el almacén
interface FromStore    : IfSendingFrom<Store,    StoreToConsumer> { }   // el tramo que sale de él

public class Body      { [D(+4096)] string title; [D(1_000_000)] Binary[,] text; }
public class Thumbnail { [D(200_000)] Binary[,] png; }
public class Secret    { [D(+256)] string iban; [D(+256)] string passport; }

// todo el objeto guardado como un blob, en cada una de las tres formas
public class PutPlain      { ulong object_id; [Stream<FromProducer, FromStore>]               Body doc; }
public class PutCompressed { ulong object_id; [Zstd, Stream<FromProducer, FromStore>]         Body doc; }
public class PutSealed     { ulong object_id; [Zstd, AesCtr, Stream<FromProducer, FromStore>] Body doc; }

// un objeto guardado en parte como campos que el almacén lee, en parte como blobs
public class Record
{
    ulong           object_id;                                           // el almacén lee estos campos:
    long            created;                                             // indexa y filtra por ellos
    [D(+64)] string owner;
    [Stream<FromProducer, FromStore>]               Thumbnail thumbnail; // un blob guardado tal cual
    [Zstd, Stream<FromProducer, FromStore>]         Body      body;      // un blob comprimido
    [Zstd, AesCtr, Stream<FromProducer, FromStore>] Secret    secret;    // un blob comprimido y cifrado
}
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![Tres hosts en fila: Producer, Store (un cilindro) y Consumer. Producer y Consumer tienen cada uno una tarjeta de Document tipado y la clave de la etapa personalizada AesCtr. Store tiene una pila de ladrillos de bytes indexados por object_id y tres chips con una cruz: sin esquema, sin clave, no ejecuta ninguna etapa. Dos carriles de transmisión llevan los mismos fragmentos sellados y rayados con entramado fragmentado: Put, de Producer a Store, y Found, de Store a Consumer. Encima del almacén, un signo igual entre dos muestras rayadas dice: idéntico byte a byte, lo que se almacena es lo que se reproduce. Junto al almacén: sumidero, los bytes entran cuando llegan, y el almacén nunca tiene la carga útil completa. Fuente: los bytes salen cuando el socket está listo, sin decodificar y sin codificar de nuevo. Debajo de cada host está su cadena. Producer ejecuta su cadena completa: Document, Zstd, AesCtr, transmisión. La cadena de Store es gris hasta el corte, que está justo antes de la transmisión, porque Store no ejecuta nada en sus tramos. Consumer ejecuta la cadena opuesta, desde la transmisión de vuelta a un Document tipado. Pie: Document recibe un campo nuevo, y no compilas el almacén de nuevo. Los bytes almacenados siguen vinculados a las etapas a la izquierda del corte.](docs/img/readme-object-store.es-ES.svg)


AdHocAgent muestra cada cadena tal como la entendió. Para `Record.secret`:
`leaf -> Zstd -> AesCtr -> |cut ToStream(Producer@ProducerToStore) FromStream(Store@StoreToConsumer)| -> wire`.

![Lo que guarda un almacén AdHoc, como una cuadrícula. Tres columnas: tal cual ([Stream<In, Out>]), comprimido ([Zstd, Stream<In, Out>]) y comprimido y cifrado ([Zstd, AesCtr, Stream<In, Out>]). Fila uno, todo el objeto es un blob: un object_id tipado junto al blob doc. El blob es ancho y con franjas tal cual, más estrecho y amarillo cuando está comprimido, e igual de estrecho, rayado y con candado cuando está sellado. Fila dos, una parte del objeto es un blob: un Record cruza las columnas. Tiene object_id, created y owner tipados, que el almacén lee y usa para indexar y filtrar. Después tiene un thumbnail guardado tal cual, un body guardado comprimido y un secret guardado comprimido y cifrado: un objeto, tres formas. Debajo de las columnas: quién puede decodificar un blob almacenado. En la primera columna, cualquier host con el esquema. En la segunda columna, un host con el esquema y el descompresor. En la tercera columna, solo el productor y el consumidor, que tienen la clave: el almacén no puede leerlo. Una banda en la parte inferior: los mismos flujos. Cada blob pasa como fragmentos (len data len data y un terminador cero) a tu sumidero y sale de tu fuente. Un blob de cualquier tamaño ocupa memoria constante, y lo que se recibe es igual a lo que se reproduce, byte a byte. En cada columna, el almacén no ejecuta ninguna etapa y no tiene ninguna clave.](docs/img/readme-object-store-forms.es-ES.svg)

En tiempo de ejecución:

- El productor serializa objetos tipados. Cada campo con trim ejecuta su propia cadena: nada, `Zstd`, o `Zstd` y después tu algoritmo
  de cifrado.
- El corte está en el extremo de transmisión de cada cadena, por eso en las tres formas el almacén no ejecuta ninguna etapa y no tiene
  ninguna clave. Toma cada blob como los bytes que llegaron de la transmisión y más tarde reproduce exactamente estos bytes. Lo que
  recibe es idéntico byte a byte a lo que envía.
- El consumidor ejecuta las cadenas opuestas y tiene exactamente el `Record` que envió el productor. `Thumbnail` llega sin cambios,
  `Body` se descomprime, y `Secret` se descifra y se descomprime.
- El almacén no recibe código para los tipos de los blobs y solo necesita los campos que lee. Cuando `Body`, `Thumbnail` y `Secret`
  reciben campos nuevos, no cambias el almacén ni lo compilas de nuevo.
- AdHoc mismo funciona así: el generador almacena el archivo comprimido de la descripción que sube AdHocAgent exactamente como llegó
  de la transmisión. Un almacén de telemetría funciona de la misma forma. Guarda sus muestras como bytes y las envía con
  `[FromStream<…>]`.

**Comparación de las formas.**

| El almacén guarda | Tamaño en reposo | Quién puede decodificar un blob almacenado | Qué ejecuta y qué tiene el almacén |
|:--|:--|:--|:--|
| tal cual | el objeto serializado | cualquier host que tenga su esquema | nada |
| comprimido | menor: comprimido una sola vez, por el productor | un host con el esquema y el descompresor | nada |
| comprimido y cifrado | el tamaño comprimido, sellado | solo el productor y el consumidor (tienen la clave) | nada, ninguna clave |

También puedes mover el corte. Si lo pones en medio de una cadena, un almacén puede guardar bytes comprimidos, y el enlace mismo
sigue cifrado. Por ejemplo, con `[Zstd, Stream<In, Out>, ChaCha20]`, los bytes se cifran en la transmisión con las claves de la
conexión y se guardan comprimidos en reposo. En este caso, el almacén ejecuta lo opuesto de las etapas a la derecha del corte. Esté
donde esté el corte, el almacén no necesita el esquema del blob.

**Por qué funciona.**

- El almacén depende solo de los campos que lee, nunca del esquema de los blobs.
- En la ruta a través del almacén no hay decodificación, ni nueva codificación, ni nueva compresión. La memoria del almacén nunca
  tiene un blob completo.
- Con tu algoritmo de cifrado, el almacén no puede leer lo que guarda. Solo el productor y el consumidor tienen la clave.
- Todo el objeto o una parte de él, tal cual, comprimido o sellado: cada caso es una declaración en un campo, no un almacén distinto.

**Límites.**

- Un trim puede ir en un campo con un tipo de pack, un campo `Stream`, un pack `Stream` con nombre o un único `string`. No puede ir
  en un tipo primitivo ni en una colección, por eso pon esos datos en un pack y aplica el trim al pack.
- Los bytes almacenados están vinculados a las etapas a la izquierda del corte y a la disposición de la carga útil. Por esta razón,
  da un nombre a la cadena almacenada una sola vez en un [flow](MANUAL.es-ES.md#flows---a-chain-declared-once), y mantén congelados
  este flow y el pack archivado. Para un formato nuevo, declara un flow nuevo y un pack nuevo junto a ellos.
- Un algoritmo de cifrado de flujo oculta el contenido, pero no lo autentica. Para la integridad, agrega una etapa propia que
  autentique los bytes (un MAC).
- Mantén el `[ChaCha20]` integrado a la derecha de un corte que se reproduce. Sella los bytes con la clave de sesión de una conexión,
  por eso un almacén que no debe leer sus cargas útiles usa un algoritmo de cifrado propio.
  - ✗ `[ChaCha20, Stream<In, Out>]`: los bytes almacenados están sellados con una clave que la conexión del consumidor no tiene.
  - ✓ `[Zstd, AesCtr, Stream<In, Out>]` o `[Zstd, Stream<In, Out>, ChaCha20]`.

→ MANUAL: [Trims](MANUAL.es-ES.md#trims) · [Por qué una carga útil almacenada necesita un trim](MANUAL.es-ES.md#why-a-stored-payload-needs-a-trim) ·
[Los tres trims y qué tiene cada lado](MANUAL.es-ES.md#the-three-trims-and-who-holds-what) ·
[Escribir un trim en un campo o en un pack](MANUAL.es-ES.md#writing-a-trim-on-a-field-or-on-a-pack) ·
[Cortar una cadena a una profundidad elegida](MANUAL.es-ES.md#cutting-a-chain-at-a-chosen-depth) ·
[La profundidad decide lo que debe ejecutar el almacén](MANUAL.es-ES.md#the-depth-decides-what-the-store-must-run) ·
[Almacenar y reproducir con trims](MANUAL.es-ES.md#store-and-replay-with-trims) · [Trims en packs Stream con nombre](MANUAL.es-ES.md#trims-on-named-stream-packs) ·
[Entramado de Stream](MANUAL.es-ES.md#stream-framing---chunked-and-interruptible) · [Etapas de transformación personalizadas](MANUAL.es-ES.md#custom-transform-stages) ·
[Flows](MANUAL.es-ES.md#flows---a-chain-declared-once)

</details>

<a id="r2-versioning-without-version-fields"></a>
### R2. Versionado sin campos de versión

*Dónde: generaciones de firmware en servicio · versiones de aplicaciones que los usuarios nunca actualizan · una nueva generación de
backend junto a la anterior.*

**Problema.** El firmware antiguo y las aplicaciones antiguas siguen en uso durante años, por eso cada mensaje lleva una versión y cada
manejador tiene ramas para las versiones. Nadie elimina un campo, porque es peligroso. Una nueva versión del servidor significa un
puerto nuevo y un periodo de tiempo para la migración.

**Hecho a mano.**

- un campo de versión en cada mensaje y `switch (version)` en cada manejador,
- campos que quedan «opcionales por compatibilidad» para siempre,
- puertos o rutas con versiones, y reglas para el balanceador,
- matrices de pruebas de compatibilidad.

**AdHoc.** **No edites** una generación desplegada que no puedes actualizar. La nueva generación es un **host nuevo** con su propia
conexión, que declaras junto a la anterior. Un multiplexor pone las dos generaciones detrás de un puerto:

```csharp
class PositionV2 { float lat; float lon; }                // con lo que se compiló el firmware 2.x
class Position   { double lat; double lon; float speed; }

/// <see cref="InJAVA"/>
struct Fleet : Host { }                                    // el backend
/// <see cref="InCS"/>
struct VehicleLegacy : Host { }                            // firmware 2.x, todavía en servicio
/// <see cref="InCS"/>
struct Vehicle : Host { }                                  // firmware 3.x

interface TelemetryLegacy : Connects<VehicleLegacy, Fleet> { [l____________<PositionV2>] struct Start { } }   // congelada
interface Telemetry       : Connects<Vehicle, Fleet>       { [l____________<Position>]   struct Start { } }   // libre para cambiar

interface FleetPort : Multiplex<(Telemetry, TelemetryLegacy)> { }   // las dos generaciones, un puerto
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

En tiempo de ejecución:

- Cada socket del puerto empieza con un byte: el mux id del host que inicia la conexión. Antes de que llegue el primer pack, el
  `FleetPort.apply(id)` generado entrega el socket a la conexión de esa generación. Después de este byte, no se agrega nada a ningún
  pack.
- Los dispositivos antiguos conservan los packs y la máquina de estados para los que se compilaron, y los dispositivos nuevos reciben
  todos los cambios de `Telemetry`. Un manejador nunca pregunta con qué versión habla.
- La CI mantiene congelada la generación antigua. `AdHocAgent ./FleetProtocol.cs~` muestra los hosts a los que afecta una edición y
  pone el resultado en la página del informe como JSON `adhoc-impact`. Después de extraer este JSON a `impact.json`, una línea hace
  fallar la compilación cuando el host congelado está en la lista:

  ```shell
  jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json || exit 1
  ```

- Los servidores reciben generaciones de la misma forma: `FleetV2` con su propio multiplexor. Los dos multiplexores generados se
  combinan en una función detrás del mismo puerto.

![Una línea de tiempo en tres fases, con líneas discontinuas entre ellas. Fase 1: los dispositivos 2.x, host Vehicle, inician la conexión con el puerto 443 de Fleet. Allí, el multiplexor FleetPort.apply(id), dibujado como un conmutador giratorio, los entrega a la conexión Telemetry. Console comparte el puerto, por eso el puerto está multiplexado desde el primer día. Cada dispositivo empieza su socket con el primer byte, el mux id del host que inicia la conexión. Fase 2: los dispositivos 2.x son ahora VehicleLegacy (renombrado en el IDE, mismo byte). Tienen un candado: congelados, nunca editados. Junto a ellos están los dispositivos 3.x Vehicle, libres. Los dos inician la conexión con el mismo puerto. Dentro de Fleet, el primer byte envía cada socket a TelemetryLegacy con PositionV2 o a Telemetry con Position. Debajo, una barrera de CI ejecuta AdHocAgent FleetProtocol.cs~ y lee el JSON adhoc-impact. La barrera falla cuando VehicleLegacy está en update o removed. Fase 3: 3.x Vehicle pasa a ser la generación congelada. Los dispositivos 4.x, el host nuevo VehicleV4, llegan por la conexión nueva TelemetryV4. La columna 2.x se vuelve pálida: retirada, quedan pocos dispositivos 2.x. VehicleLegacy y TelemetryLegacy se quedan en el puerto, por eso su byte no se da a un host nuevo. TelemetryLegacy está pálida en el puerto, y la CI ahora protege Vehicle. Una cinta en la parte inferior: ningún campo de versión en ningún pack y ningún switch sobre una versión en ningún manejador. Un byte por cada socket, y nunca por cada pack.](docs/img/readme-generations-timeline.es-ES.svg)

**Por qué funciona.**

- No hay ningún campo de versión en la transmisión ni ninguna rama de versión en el código. El primer byte da la respuesta, una vez por
  cada socket.
- El dialecto antiguo está congelado. El dialecto nuevo puede eliminar packs, renombrar estados y cambiar tipos.
- Para retirar una generación, elimina su host, su conexión y sus packs, con sus líneas en las tablas de numeración. Hazlo cuando
  ningún dispositivo de este host pueda todavía iniciar la conexión. Los bytes de los demás hosts no cambian.
- En cada cambio, una comprobación automática asegura que ninguna edición cambió la generación congelada.
- Todas las generaciones de clientes y servidores comparten un listener, un certificado y un agujero en la NAT.

**Límites.**

- Este método es bueno para una población conocida: dispositivos que entregaste, con una fecha de retirada que controlas. No es bueno
  para un ecosistema abierto sin límite en el número de generaciones.
- «Congelado» significa exactamente congelado. Los packs no tienen etiquetas de campo, por eso un campo agregado en cualquier lugar,
  un tipo más ancho o un orden distinto de los campos produce un pack distinto.
- El byte es el mux id del host, guardado en la tabla de numeración de la descripción. Cuando agregas o eliminas un host, los bytes
  de los demás hosts se mantienen. Pero el byte de un host eliminado queda libre, y un host nuevo que empiece a iniciar la conexión
  con un multiplexor puede recibirlo. Un dispositivo en servicio sigue enviando el byte con el que se compiló. Mantén un host
  retirado y su conexión en el multiplexor mientras puedan iniciar la conexión dispositivos de este host.
- AdHocAgent da un mux id solo a un host que inicia la conexión con un multiplexor y no tiene ninguno, y nunca libera uno. Dos ramas
  de una descripción que no se ven entre sí pueden dar un mismo byte a dos hosts. Esos conflictos y los bytes que ya no se usan los
  resuelves tú ([El mux id de un host](MANUAL.es-ES.md#the-mux-id-of-a-host)).
- Un multiplexor debe tener al menos dos conexiones. Si una retirada deja solo una conexión, mantén la conexión retirada en la tupla.

→ MANUAL: [Evolucionar un protocolo](MANUAL.es-ES.md#evolving-a-protocol) ·
[Una nueva generación es un host nuevo](MANUAL.es-ES.md#a-new-generation-is-a-new-host) ·
[Qué cambia el formato de transmisión y qué no](MANUAL.es-ES.md#what-changes-the-wire-and-what-does-not) ·
[Cuándo convienen las generaciones separadas](MANUAL.es-ES.md#when-separate-generations-fit) ·
[Varias generaciones detrás de un puerto](MANUAL.es-ES.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[Generaciones del servidor detrás de un puerto](MANUAL.es-ES.md#server-generations-behind-one-port) ·
[Proteger una generación congelada en una canalización](MANUAL.es-ES.md#guarding-a-frozen-generation-in-a-pipeline)

</details>

<a id="r3-one-public-port-for-many-services"></a>
### R3. Un puerto público para muchos servicios

*Dónde: un servidor perimetral delante de navegadores, aplicaciones móviles y herramientas de administración · un backend que nunca
debe estar en internet.*

**Problema.** Cada servicio necesita su propio puerto, su regla de firewall y su certificado. Los clientes móviles deben llegar a un
backend que no debe estar expuesto. Por esta razón, un proxy delante del backend decodifica todos los datos y los codifica de nuevo.

**Hecho a mano.**

- un puerto por cada servicio, o un proxy que examina cada solicitud para enrutarla,
- una puerta de enlace que termina el protocolo del cliente y hace cada llamada de nuevo,
- certificados y reglas de firewall para cada extremo.

**AdHoc.** En un multiplexor, enumera las conexiones que comparten el puerto. La lista también puede tener una conexión que no
incluye el host perimetral:

```csharp
// marcadores de lenguaje de los hosts omitidos
struct Browser : Host { }  struct Admin : Host { }  struct Mobile : Host { }
struct Edge    : Host { }   // es dueño del puerto público
struct Backend : Host { }   // accesible solo desde Edge

interface Console     : Connects<Browser, Edge>    { /* estados y ramas */ }
interface AdminLink   : Connects<Admin,   Edge>    { /* ... */ }
interface EdgeBackend : Connects<Edge,    Backend> { /* ... */ }   // la conexión portadora
interface Query       : Connects<Mobile,  Backend> { /* ... */ }   // Edge no participa en ella

interface EdgePort : Multiplex<(Console, AdminLink, Query)> { }
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

En tiempo de ejecución:

- El primer byte de cada socket nombra el host que inicia la conexión. Browser y Admin van a conexiones que Edge atiende por sí mismo.
- Mobile inicia la conexión con el mismo puerto, pero `Query` conecta Mobile y Backend. Edge lleva los bytes de `Query` en un túnel
  sobre `EdgeBackend` y no los decodifica. Backend nunca está expuesto, y Mobile y Backend no necesitan ningún enlace directo.
- Con `[Noise]` en una conexión, todas las conexiones de este tipo en tiempo de ejecución están cifradas: primero un handshake de
  Noise, después registros ChaCha20-Poly1305. El primer byte no está cifrado: va antes del handshake.
- En el despliegue, seleccionas un puerto compartido o un puerto por cada conexión, y el mismo código generado sirve para las dos
  configuraciones. Una configuración mixta puede, por ejemplo, mantener la conexión de administración en un puerto al que solo llega la
  LAN.

![Dos paneles. Izquierda, atenuado: un puerto por cada servicio. Browser y Admin inician la conexión con dos puertos de Edge, y Mobile inicia la conexión con un puerto de Backend. Hay tres puertos, tres distintivos de certificado y tres etiquetas de firewall. Backend está expuesto a internet, debajo de un triángulo rojo de advertencia. Derecha: un puerto. Browser, Admin y Mobile inician cada uno la conexión con el único puerto 443 de Edge. Cada flecha tiene un pequeño cuadrado amarillo en su extremo para su primer byte: el byte de Browser, el de Admin y el de Mobile. Hay un candado en el puerto. La nota: clave X25519 en Edge, un handshake Noise NK, después registros ChaCha20-Poly1305 en cada conexión, y el primer byte va antes del handshake, sin cifrar. Dentro de Edge, el multiplexor EdgePort.apply(id), dibujado como un conmutador giratorio, entrega Browser y Admin a las conexiones Console y AdminLink, que Edge atiende por sí mismo. Query, la conexión de Mobile, continúa como un túnel morado discontinuo a lo largo del tramo físico EdgeBackend hasta Backend. Backend está detrás de un muro con la etiqueta red privada, no expuesto. Edge no decodifica Query. Pie: un listener, una dirección, un certificado, un agujero en la NAT. Seleccionas puertos compartidos o separados en el despliegue, con el mismo código generado.](docs/img/readme-edge-port.es-ES.svg)

**Por qué funciona.**

- Un listener, una dirección que publicar, un certificado que renovar, un agujero que abrir en una NAT.
- El backend sigue siendo privado. El host perimetral retransmite `Query` y no lo implementa de nuevo.
- Los pares que solo comparten la dirección con la que inician la conexión conservan sus propias conexiones, packs y máquinas de
  estados.
- No se agrega nada a los packs: el byte se envía solo una vez por cada socket.

**Límites.**

- Una conexión retransmitida necesita exactamente una conexión portadora: una conexión física entre el host del puerto y un host de la
  conexión retransmitida. Si no hay ninguna conexión portadora, o hay dos, AdHocAgent se detiene y te indica qué cambiar.
- Un puerto multiplexado es TCP o WebSocket. La lista no puede tener una conexión `[UDP]` ni una conexión virtual.
- Los dos lados deben estar de acuerdo en que el puerto está multiplexado.
- Un objeto de conexión del pool sirve a un llamador tras otro, por eso limpia tus propios campos en su región `Connection Release` y
  al cerrar.

→ MANUAL: [Multiplexación](MANUAL.es-ES.md#multiplexing) · [Declarar un multiplexor](MANUAL.es-ES.md#declaring-a-multiplexer) ·
[El primer byte de un socket multiplexado](MANUAL.es-ES.md#the-first-byte-of-a-multiplexed-socket) ·
[Declarado una vez, elegido en el despliegue](MANUAL.es-ES.md#declared-once-chosen-at-deployment) ·
[Conexiones retransmitidas en un multiplexor](MANUAL.es-ES.md#relayed-connections-in-a-multiplexer) ·
[Conectar un puerto multiplexado](MANUAL.es-ES.md#wiring-a-multiplexed-port) · [Claves de un algoritmo de cifrado](MANUAL.es-ES.md#keys-of-a-cipher)

</details>

<a id="r4-a-client-that-never-loses-an-order-or-an-event"></a>
### R4. Un cliente que nunca pierde un pedido ni un evento

*Dónde: un teléfono que paga en un ascensor · un rastreador en un enlace de red móvil que falla cada pocos minutos · una aplicación de
servicio técnico en un sótano.*

**Problema.** El socket falla cuando solo se ha enviado la mitad de un pedido o de una alarma. Si lo envías de nuevo, el par puede
recibirlo dos veces, y si no lo envías, se pierde. Después de la reconexión, los dos lados inician sesión de nuevo y buscan dónde se
detuvieron.

**Hecho a mano.**

- una bandeja de salida, números de secuencia y confirmaciones, un bucle de reintentos,
- claves de idempotencia y una tabla de deduplicación en el servidor,
- una máquina de estados de reconexión con un handshake de «¿dónde me quedé?».

**AdHoc.** Declara cuánto tiempo se mantiene una sesión después de que se cierra su socket y qué packs envía cada lado con garantía:

```csharp
[Resumable(30 * 60)]
interface Shop : Connects<App, Backend> {
    [Resumable(0)] [L____________<Authorizing, App.Login>] struct Start { }       // nada que guardar antes del inicio de sesión
    [Resumable(0)] [____________R<Working, Backend.Welcome>]
                   [____________R<Close, Backend.Denied>]  struct Authorizing { }

    [Resumable(60 * 60 * 24)]                                // una sesión de trabajo espera un día a su teléfono
    [l____________<(App.Order, App.Location)>]               // Location: una instantánea, la siguiente la reemplaza
    [____________r<(Backend.Receipt, Backend.Welcome)>]      // también Welcome: una sesión reclamada responde al nuevo inicio de sesión
    struct Working { }

    interface FromApp     : Resumable<App, App.Order>         { int resumable_megabytes => 10; }   // una vez, en orden
    interface FromBackend : Resumable<Backend, Backend.Receipt> { int resumable_megabytes => 4; }
}
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

En el backend, la reanudación es una llamada en el manejador de inicio de sesión ordinario (C#):

```csharp
var ext = conn.ext_connection;
long session_id = pack.resume_token != 0 ? ext.reclaim(pack.resume_token, account_id)   // una sesión suspendida de esta cuenta verificada pasa a este socket
                                         : ext.identify(account_id);         // un primer inicio de sesión
// responde con Welcome(session_id) a través de ext.Internal: después de reclamarla, es la sesión suspendida
```

En tiempo de ejecución:

1. Cuando se pierde el socket, una sesión identificada queda **suspendida**. Sus actores, sus estados, tus objetos y el diario se
   mantienen. El socket y los búferes vuelven a sus pools.
2. Sin conexión, la aplicación puede seguir enviando pedidos. Cada pedido entra en el diario inmediatamente (hasta el límite de 10 MB)
   y sale después de la reconexión. Un `Location` que la aplicación envía durante este tiempo se descarta.
3. En el socket nuevo se ejecuta el inicio de sesión ordinario. En el backend, `reclaim` pasa la sesión suspendida al socket nuevo,
   todavía en `Working`. Después se dispara `resume` en los dos extremos.
4. El receptor informa de su posición, y el emisor reproduce desde ahí. Cada pedido llega **una vez, en orden**. Un pedido que se envió
   a medias continúa desde el byte donde se detuvo el socket.

El costo:

- una copia en el diario de cada pack garantizado en cada envío,
- un `Confirm_` por cada 64 KiB de packs garantizados que recibe el receptor. `Confirm_` es un pack de servicio que es solo el id del
  pack.

Los packs mismos no llevan datos adicionales, y los packs que no son garantizados no se copian. Los packs de servicio se generan para
ti, por eso no declaras nada para ellos.

![Una línea de tiempo con tres carriles: App arriba, la transmisión en el medio, Backend abajo. Hay tres bandas: socket 1, sin red, socket 2. En el socket 1, Order 41 llega con una marca de verificación y Receipt 41 vuelve. Una instantánea Location pasa. Una marca roja corta Order 42 donde falla el socket: perdido. En el intervalo, debajo del carril App, el diario tiene 42 y 43. Order 43 se envía sin conexión y entra en el diario. Order 41 se libera después de la confirmación. Un Location enviado sin conexión se descarta. En el intervalo, el carril Backend muestra una caja para la sesión suspendida. Tiene el actor, todavía en Working, tus objetos y su diario, sin socket y sin búferes. Espera hasta Resumable(60 * 60 * 24) segundos. En el socket 2: Login con el token, después reclaim en Backend. La sesión suspendida pasa al socket 2, y resume se dispara en los dos extremos. Backend devuelve un pack de servicio Continue_. Después, Orders 42 y 43 se reproducen desde el diario y se marcan una vez, en orden. Pie: declaras Resumable y Resumable<App, App.Order> y escribes una llamada a reclaim. No cubierto: un reinicio sin resumable_sync_ms, o un emisor sin archivos de diario. Esto provoca resume(null) y una nueva sincronización.](docs/img/readme-never-lose.es-ES.svg)

**Por qué funciona.**

- Dos tipos de declaración y una llamada reemplazan una bandeja de salida, un protocolo de retransmisión, un deduplicador y una máquina
  de estados de reconexión.
- La reanudación no es un segundo protocolo. Es el mismo inicio de sesión y una llamada a `reclaim`. La conversación en el servidor
  continúa en los mismos objetos que antes.
- Seleccionas la fiabilidad para cada pack. Las instantáneas quedan fuera del diario.
- Cuando el diario está en su límite, la cola de envío se detiene. Esto es contrapresión, no crecimiento sin límite.

**Límites.**

- La garantía dura lo mismo que los archivos de diario del emisor. Después de un reinicio, la sesión continúa solo con
  `resumable_sync_ms`. Si no, el receptor recibe `resume(null)` y se sincroniza de nuevo.
- Si algún estado debe sobrevivir a la pérdida de los archivos de diario, descríbelo como packs y almacénalos. En un archivo o en una
  fila de una base de datos, un pack son los mismos bytes que en la transmisión. Al arrancar, reconstruye el estado a partir de estos
  packs.
- Cada lado, incluida la aplicación, identifica su conexión antes de enviar un pack garantizado.
- El id de sesión no es un secreto. Autentica el par antes de `reclaim`.

→ MANUAL: [Sesiones, entrega garantizada, UDP](MANUAL.es-ES.md#sessions-guaranteed-delivery-udp) ·
[Suspender una sesión](MANUAL.es-ES.md#parking-a-session) · [Packs en tránsito en el momento de la pérdida](MANUAL.es-ES.md#packs-in-flight-at-the-moment-of-loss) ·
[Continuar en el lado que acepta la conexión: reclaim](MANUAL.es-ES.md#continuing-on-the-accepting-side-reclaim) ·
[Entrega garantizada](MANUAL.es-ES.md#guaranteed-delivery) · [Cómo funciona el diario](MANUAL.es-ES.md#how-the-journal-works) ·
[Cuánto cuesta la garantía](MANUAL.es-ES.md#what-the-guarantee-costs) ·
[Cuando el emisor ha perdido su diario](MANUAL.es-ES.md#when-the-sender-has-lost-its-journal) ·
[Trampas de la identidad de sesión](MANUAL.es-ES.md#pitfalls-of-session-identity)

</details>

<a id="r5-guaranteed-where-it-matters-fresh-after-a-reconnect"></a>
### R5. Garantizado donde importa, actualizado tras una reconexión

*Dónde: juegos multijugador · robots, drones y máquinas agrícolas en enlaces de radio o de red móvil que fallan de vez en cuando.*

**Problema.** Las entradas, los comandos y el chat deben llegar una vez y en orden, pero las posiciones y las lecturas de batería deben
estar actualizadas más que ser fiables. TCP se detiene en cada pérdida para reenviar datos que ya son antiguos, y UDP sin más pierde
comandos. El enlace también pasa por NAT y debe estar cifrado.

**Hecho a mano.**

- restauración de la sesión y una ruta de reconexión,
- números de secuencia, confirmaciones y una cola de reenvío para los comandos,
- una segunda ruta para las muestras que no usa nada de esto,
- keepalives de NAT y la configuración de TLS en los dos lados.

**AdHoc.** Sobre UDP, cada pack es garantizado de forma predeterminada, y nombras los packs que se pueden perder:

```csharp
interface Volatile : _<(Client.PlayerPosition, Server.Telemetry)> { }   // instantáneas: la siguiente reemplaza a la última

[UDP<Volatile>(30 * 60)]                          // sobre UDP; una sesión suspendida espera hasta 30 minutos
interface GameLink : Connects<Client, Server> {   // aquí no hay Resumable<...>: todo lo demás ya es garantizado
    [l____________<(Client.Input, Client.PlayerPosition, Chat)>]
    [____________r<(Server.Score, Server.Telemetry, Chat)>]
    struct Play { }
}
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

En tiempo de ejecución:

- AdHocAgent declara un tramo garantizado para cada host. El tramo cubre todo lo que envía el host excepto `Volatile`. Cuando el
  receptor detecta un datagrama perdido, el emisor reproduce desde su diario los packs garantizados de ese datagrama. Una posición
  perdida desaparece, y la siguiente posición ya está en camino.
- Cada datagrama cuesta un encabezado de 9 bytes, que también lleva las confirmaciones.
- La biblioteca de tiempo de ejecución mantiene activa la asignación de NAT con un ping después de 15 s sin envíos. También controla la
  velocidad con control de congestión y envía cargas útiles de datagrama de hasta 1200 bytes.
- Con `[Noise]` (NK, IK o KK) en la conexión, cada datagrama se cifra y se autentica (una etiqueta de 16 bytes).
- Una cadena en la conexión (`[Zstd]`, `[ChaCha20]`) se aplica a cada pack, por eso un datagrama perdido no puede romper el compresor
  ni el algoritmo de cifrado para los packs siguientes.
- Cuando un par detiene toda la comunicación, su sesión identificada queda suspendida, igual que sobre TCP. Un jugador que se queda sin
  conexión puede volver después a la misma sesión.
- `PlayerPosition` (dos floats, 64 bits) es un Value Pack: un número de 64 bits en C# y Java, sin ningún objeto por cada muestra.

![Client a la izquierda, Server a la derecha. Entre ellos hay una fila de seis datagramas en una línea UDP punteada. Cada datagrama empieza con un segmento corto de encabezado que lleva su número. Una etiqueta lo explica: encabezado de 9 bytes, con indicadores, id de conexión, serie, número. Dentro de los datagramas, los packs Input y Chat en naranja sólido, con los números 1 a 5 y un pequeño símbolo de diario, son garantizados. Los packs Position en gris discontinuo no son garantizados. Una marca roja alcanza el tercer datagrama, con Input 3, Chat 4 y un Position: perdido. El cuarto datagrama, con solo un Position, muestra el hueco en los números, y el receptor pide continuar. Fila uno, garantizados, lo que recibe Server: Input 3 y Chat 4 llegan de nuevo en el quinto datagrama, con la etiqueta: reproducido desde el diario. Los packs llegan una vez, en orden: 1 2 3 4 5. Fila dos, no garantizados: el Position perdido tiene una cruz, y llega el Position siguiente. El siguiente lo reemplaza, sin reproducción. Abajo a la izquierda en naranja: UDP<Volatile>(30 * 60), con el texto: en TCP, nombras los packs que no se deben perder. En UDP, nombras los packs que se pueden perder. Una nota: Position es PlayerPosition con los campos float x y float y. Tiene 64 bits, un número: un Value Pack. Una tarjeta de configuración: keepalive 15 s para NAT, inactividad 30 s, mtu 1200 bytes, ventana 256 KiB, control de congestión activado, clave X25519. Cada datagrama se cifra y se autentica con una etiqueta de 16 bytes.](docs/img/readme-udp-selective.es-ES.svg)

**Por qué funciona.** La fiabilidad es una declaración para cada pack, por nombre:

- *En TCP, seleccionas los packs que no se deben perder.*
- *En UDP, seleccionas los packs que se pueden perder.*

Un socket, una máquina de estados y un conjunto de manejadores llevan los dos tipos de packs. La recuperación de pérdidas, el keepalive
de NAT, el control de congestión y el cifrado son parte de la biblioteca de tiempo de ejecución, y su configuración los ajusta. No los
mantienes como una capa separada.

**Límites.**

- No en TypeScript: un navegador no puede abrir un socket UDP, por eso un jugador en un navegador es un host separado en una conexión
  WebSocket.
- Dart tiene UDP en `dart:io`, pero no en una compilación web.
- Una conexión `[UDP]` tiene su propio puerto y no puede estar en un multiplexor.
- Los diarios de una conexión `[UDP]` tienen un tamaño fijo de 100 MB para cada host emisor.
- Identifica la conexión antes de enviar packs garantizados.

→ MANUAL: [Conexiones UDP](MANUAL.es-ES.md#udp-connections) · [Cada pack garantizado, en ambos sentidos](MANUAL.es-ES.md#every-pack-guaranteed-both-ways) ·
[Dejar packs sin protección en UDP](MANUAL.es-ES.md#leaving-packs-unguarded-on-udp) · [Reglas de las conexiones UDP](MANUAL.es-ES.md#rules-for-udp-connections) ·
[Cadenas por pack en conexiones que garantizan los packs](MANUAL.es-ES.md#per-pack-chains-on-connections-that-guarantee-packs) ·
[Value Packs](MANUAL.es-ES.md#value-packs)

</details>

<a id="r6-a-gateway-that-never-needs-a-schema-update"></a>
### R6. Una puerta de enlace que nunca necesita actualizar el esquema

*Dónde: sensores detrás de una puerta de enlace · dispositivos detrás de NAT que llegan a la nube a través de un broker de encuentro ·
paneles en el navegador que llegan a servicios privados a través de un hub · una herramienta de un técnico que llega a un vehículo a
través del backend con el que el vehículo inició la conexión.*

**Problema.** El host intermedio decodifica cada mensaje y lo codifica de nuevo, lo que cuesta dos pasadas y un objeto en el heap por
cada mensaje. El host intermedio también ve el texto sin cifrar. Cuando un mensaje recibe un campo nuevo, debes compilar cada puerta
de enlace de nuevo y desplegarla.

**Hecho a mano.**

- un puente con su propia copia de cada tipo de mensaje,
- un método propio para multiplexar muchos dispositivos sobre un enlace ascendente,
- cifrado que se detiene en la puerta de enlace,
- colas sin contrapresión de extremo a extremo.

**AdHoc.** Declara una **conexión virtual** entre los dos hosts de los extremos, con la puerta de enlace solo en su ruta:

```csharp
interface SensorToGateway : Connects<Sensor, Gateway> { [_____lr_____<Ping>] struct One { } }   // los tramos físicos
interface GatewayToCloud  : Connects<Gateway, Cloud>  { [_____lr_____<Ping>] struct One { } }

[Zstd(6), ChaCha20]                                   // de extremo a extremo: comprimido una vez, sellado más allá de la puerta de enlace
interface SensorToCloud : VirtuallyConnects<Sensor, Cloud, Gateway> {
    int VirtuallyConnects<Sensor, Cloud, Gateway>.MaxTunnels => 65536;   // muchos sensores, un enlace ascendente: un tunnel_id de 2 bytes
    [l____________<(Sensor.Reading, Sensor.Alarm)>]
    [____________r<Cloud.Config>]
    struct Run { }
}
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

En tiempo de ejecución:

- Sensor y Cloud reciben la conexión completa (packs, actor, máquina de estados) en un túnel. La puerta de enlace recibe un **Relay**
  generado y un enrutador. En la región `Tunneling` del enrutador, tu código asigna un `tunnel_id` a la conexión de salida.
- El retransmisor reenvía los bytes de cada túnel, pero no los decodifica ni los ensambla, y no tiene el esquema. Un túnel de 1 GB y un
  túnel de 64 bytes le cuestan la misma memoria.
- Cuando el enlace ascendente es lento, el retransmisor detiene sus lecturas, y la contrapresión de TCP llega al emisor original. No
  crece ninguna cola en la puerta de enlace.
- Cuando un sensor desaparece en medio de una trama, solo termina su propio túnel, con `ABORT`. El enlace ascendente y los otros túneles
  continúan. Los actores, los plazos, `[Grouped]` y la entrega garantizada funcionan a través de un túnel como en un enlace directo.
- La cadena se ejecuta solo en los dos extremos, por eso la puerta de enlace reenvía fragmentos comprimidos y cifrados y no tiene
  ninguna clave. También puedes agregar una cadena en el tramo de radio: las cadenas en los saltos protegen los enlaces, y una cadena
  de túnel protege la conversación.

![Cuatro sensores a la izquierda (túneles 1 a 4), un Gateway en el medio, Cloud a la derecha. Tramos de radio cortos y azules van de los sensores a la puerta de enlace, cada uno dentro de una funda fina. Un tramo tiene símbolos de clave en sus dos extremos, con la etiqueta: cadena de salto opcional para cada tramo de radio, protege solo el enlace. Un enlace ascendente azul y grueso va de la puerta de enlace a Cloud. Lleva las tramas de túnel de todos los sensores, mezcladas, con la etiqueta frame = [id][tid][len][data]…[0]. El tunnel_id de cada trama es morado, y los datos están rayados como sellados. Arriba, un haz anidado de líneas moradas discontinuas va de cada sensor por encima de la puerta de enlace y baja directamente a Cloud. Su etiqueta es SensorToCloud: VirtuallyConnects<Sensor, Cloud, Gateway> con [Zstd(6), ChaCha20] de extremo a extremo. Un sobre sellado está en el haz, con una nota: fragmentos sellados, la puerta de enlace no tiene ninguna clave. Dentro de la puerta de enlace solo hay un embudo, una pequeña tabla de enrutador y tres chips. El embudo es el Relay: lee el id del pack y el tunnel_id y reenvía regiones. La tabla de enrutador es Tunneling (tu código): de tunnel_id al enlace ascendente. Los chips: sin esquema, sin clave, una región en memoria. Un recuadro naranja: Sensor.Reading recibe un campo nuevo, y no compilas la puerta de enlace de nuevo. El tramo de radio del sensor 3 está cortado (desaparecido). Su trama en el enlace ascendente termina con un ABORT rojo en lugar del terminador. Solo termina el túnel 3. El enlace ascendente y los otros túneles continúan. En la parte inferior, una flecha naranja pálida de contrapresión va desde el enlace ascendente, por debajo de la puerta de enlace, de vuelta a un sensor. El enlace ascendente es lento, el retransmisor detiene sus lecturas, la ventana TCP se cierra y el emisor se vuelve más lento. Esto es contrapresión de extremo a extremo, y no crece ninguna cola en la puerta de enlace.](docs/img/readme-gateway-relay.es-ES.svg)

**Por qué funciona.**

- La puerta de enlace no conoce el esquema. Cuando cambian los packs de los sensores, no cambias ni despliegas de nuevo la puerta de
  enlace.
- La memoria constante y la contrapresión de extremo a extremo reemplazan las colas que crecen.
- La carga útil sigue siendo confidencial a través del salto, porque el retransmisor no tiene código de etapas y no ve texto sin cifrar.
- Una declaración da el código de la puerta de enlace y el código de los extremos. AdHocAgent comprueba la ruta con los tramos físicos.

Un retransmisor es la decisión correcta solo cuando el host intermedio no debe leer lo que lleva. Elige según lo que debe hacer el host
intermedio:

| El host intermedio debe… | Qué usar | Receta |
|:--|:--|:--|
| enrutar bytes entre conexiones y nunca leerlos | una conexión virtual y su Relay generado | esta |
| ser el único puerto público delante de un host oculto | una conexión retransmitida en un multiplexor | [R3](#r3-one-public-port-for-many-services) |
| guardar una carga útil y reproducirla más tarde, sin su esquema | un trim | [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read), [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) |
| enrutar por metadatos y dejar opaca la carga útil | encabezados de pack y un trim | [R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) |
| responder a una llamada haciendo a su vez otra llamada | una RPC en cascada | [MANUAL](MANUAL.es-ES.md#cascading-rpc-multi-hop-relay) |
| examinar, transformar o distribuir en abanico el contenido | una capa intermedia inteligente (Smart middle) que construyes con la API de flujos (AdHoc no genera ninguna) | [MANUAL](MANUAL.es-ES.md#choosing-what-the-middle-tier-does) |

**Límites.**

- `[ChaCha20]` oculta el contenido, pero no lo autentica. Un retransmisor no puede leer el túnel, pero puede cambiar los bytes, y los
  extremos no detectan este cambio. Para la integridad, agrega una etapa MAC.
- Para una cadena en un túnel, tu código inyecta la clave en los dos extremos, con una clave nueva para cada flujo.
- Mientras un retransmisor espera a una conexión de salida lenta, su conexión de entrada no recibe nada más.
- Una conexión virtual pasa solo por tramos físicos y nunca está en la lista de un multiplexor.

→ MANUAL: [Conexiones virtuales y retransmisores](MANUAL.es-ES.md#virtual-connections-and-relays) ·
[Declarar una conexión virtual](MANUAL.es-ES.md#declaring-a-virtual-connection) ·
[Conexiones virtuales de solo túnel y estructuradas](MANUAL.es-ES.md#tunnel-only-and-structured-virtual-connections) ·
[MaxTunnels](MANUAL.es-ES.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay: la primitiva de tiempo de ejecución](MANUAL.es-ES.md#relay-the-runtime-primitive-on-a-relay-host) · [Cerrar un túnel](MANUAL.es-ES.md#closing-a-tunnel) ·
[Cadenas de transformación sobre un túnel](MANUAL.es-ES.md#transform-chains-over-a-tunnel) ·
[Elegir qué hace la capa intermedia](MANUAL.es-ES.md#choosing-what-the-middle-tier-does)

</details>

<a id="r7-live-dashboards-and-consoles-in-the-browser"></a>
### R7. Paneles y consolas en vivo en el navegador

*Dónde: aplicaciones web · consolas de operador · paneles de flota y de monitorización.*

**Problema.** Un panel de navegador en TypeScript necesita todo esto a través de una sola conexión:

- datos en vivo que el servidor le envía por iniciativa propia,
- llamadas tipadas al servidor,
- a veces, una pregunta del servidor de vuelta al navegador,
- suscripciones que terminan cuando se cierra la pestaña.

**Hecho a mano.**

- un punto de conexión de consultas y un canal push separado,
- un sobre de texto con una cadena de tipo y un id de solicitud,
- un mapa de solicitudes pendientes con tiempos de espera,
- una tabla de suscriptores con un limpiador,
- interfaces TypeScript copiadas de las clases del servidor,
- id de 64 bits enviados como cadenas.

**AdHoc.** Una conexión y tres formas de actor, cada una con su propio costo. `Dashboard` es un host `InTS`, y `Server` es
un host `InJAVA`:

```csharp
class Sample { int metric; longJS at; float value; }   // longJS: un campo de 64 bits dentro de ±2⁵², exacto en un number de TypeScript

interface Console : Connects<Dashboard, Server>
{
    interface Notify : Actor                            // grupo de funciones: enviar y olvidar, en los dos sentidos
    {
        [____________r<(Note, Alert)>] struct Messages { }
        [l____________<Flag>]          struct Flags    { }
    }

    (L____________, CpuList) getCpu(ForPeriod req);     // RPC: el navegador pregunta al servidor
    (____________R, Status)  status(NoArg _);           // RPC: el servidor pregunta al navegador

    [Idle(120)]                                         // una pestaña que deja de renovar se libera
    interface Feed : Actor                              // con estado: hasta 16 suscripciones en vivo por pestaña
    {
        int Actor.MaxActiveInstances => 16;

        [L____________<Live, Subscribe>]
        struct Start { }

        [____________r<Sample>]                         // lo envía el servidor por iniciativa propia
        [l____________<Subscribe>]                      // renueva la concesión
        [L____________<End, Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![Un panel de navegador en TypeScript y un servidor Java, conectados por un solo WebSocket, con tres carriles para tres formas de conversación. El naranja muestra los packs que envía el navegador, el azul muestra los packs que envía el servidor y el amarillo muestra lo que se genera. Notify, un grupo de funciones: el servidor envía Note y Alert por iniciativa propia, y el navegador envía Flag. Un objeto compartido en cada host los atiende, y no hay nada que obtener, seguir ni liberar. La RPC getCpu: la instancia llamadora del navegador pasa por Call, Reply y End mientras ForPeriod sale y CpuList vuelve. El servidor responde a través de un contexto del pool que no registra. La RPC status tiene la misma forma en la dirección contraria: el servidor pregunta y el navegador responde. Feed: hasta dieciséis suscripciones con estado bajo Idle 120, cada una es una pareja de instancias con su propia dirección. Subscribe abre una suscripción, y el servidor envía packs Sample por iniciativa propia. Una renovación del navegador mantiene activa la suscripción. En el servidor, un reloj de arena termina una instancia cuando el navegador no la renueva a tiempo. Los Sample del propio servidor no cuentan como renovaciones. El socket despacha por id de pack y por dirección de actor. Un candado indica que la clave del servidor sella cada registro (Noise NK, ChaCha20-Poly1305), y el navegador fija esta clave. Un chip indica: sin cadenas de tipo, sin id de correlación, sin switch, sin limpiador.](docs/img/readme-recipe-dashboard.es-ES.svg)


**En tiempo de ejecución.**

- Todos los datos van por un solo WebSocket, y la conexión la inicia el navegador. El receptor despacha por id de pack y por dirección
  de actor, nunca por una cadena de tipo.
- `Notify` es un objeto compartido en cada host. El navegador llama a `Notify.Flags.send_Flag(flag, conn)` en cualquier momento, y no
  hay nada que obtener, seguir ni liberar.
- `getCpu`: la respuesta llega al código que preguntó, y tu código no envía ningún id de solicitud. Cuando el pool tiene objetos
  libres, ningún lado asigna un objeto de actor para una llamada.
- `Feed`: cada suscripción es una pareja de instancias con su propia dirección. Solo los packs del navegador renuevan `[Idle(120)]`,
  no los envíos de `Sample` del servidor. Por eso, las suscripciones de una pestaña congelada terminan automáticamente. Una pestaña
  cerrada cierra la conexión y todas sus instancias.
- Con `[Noise(NoiseAttribute.Pattern.NK)]` en la conexión, cada conexión en tiempo de ejecución de este tipo está cifrada, en `ws://`
  y en `wss://`. Primero hace un handshake Noise NK y después usa ChaCha20-Poly1305 para cada registro. El cliente TypeScript fija la
  clave del servidor en la región generada «The keys of Noise».

**Por qué funciona.**

- Una descripción es el contrato entre TypeScript y Java: tipos, envíos push, llamadas en las dos direcciones y el ciclo de vida de una
  suscripción. El generador crea código coincidente para los dos extremos, y cambias el contrato en un solo lugar.
- Cada forma paga solo por lo que necesita:
  - Un grupo de funciones no crea ni sigue nada.
  - Una RPC no necesita ningún mapa de id de solicitud, y el lado que responde no registra nada.
  - Una suscripción es una pareja de instancias del pool.
- `longJS` mantiene exactos los id de hasta 2⁵² − 2 en un `number` normal de TypeScript. En la transmisión, los hace más estrechos,
  como cualquier campo `[MinMax]`.

**Límites.**

- Un host TypeScript solo inicia conexiones. No puede aceptar conexiones.
- La forma abreviada de RPC no fija ningún límite de llamadas concurrentes. Para fijar un límite, escribe el actor completo con
  `MaxActiveInstances`.
- Los manejadores se ejecutan en los bucles de la conexión, por eso un manejador lento detiene su dirección. Da el trabajo largo a otro
  hilo.

→ MANUAL: [Cuatro categorías de actor](MANUAL.es-ES.md#four-kinds-of-actor) · [Actor de grupo de funciones](MANUAL.es-ES.md#function-group-actor) ·
[Métodos RPC](MANUAL.es-ES.md#rpc-methods) · [\[Deadline\] e \[Idle\]](MANUAL.es-ES.md#per-instance-timers-deadline-and-idle) ·
[longJS](MANUAL.es-ES.md#longjs-and-ulongjs) · [Claves de un algoritmo de cifrado](MANUAL.es-ES.md#keys-of-a-cipher) ·
[Los dos bucles](MANUAL.es-ES.md#the-two-loops-threads-and-actor-handlers)

</details>

<a id="r8-long-running-jobs-with-progress-cancel-and-deadlines"></a>
### R8. Trabajos de larga duración con progreso, cancelación y plazos

*Dónde: exportaciones, renderizados e informes en aplicaciones · importaciones por lotes en un backend · rutinas de prueba en un controlador de campo.*

**Problema.** Un trabajo dura minutos, y el usuario quiere ver su progreso, cancelarlo y ejecutar varios trabajos a la vez. El
servidor debe limitar el número de trabajos de cada cliente y detener los trabajos que se quedan bloqueados. Un mensaje tardío nunca
debe volver a iniciar un trabajo terminado.

**Hecho a mano.**

- un punto de conexión de inicio que devuelve un id de trabajo,
- un punto de conexión de sondeo o un canal push para el progreso,
- una tabla de trabajos con una columna de estado, y un punto de conexión de cancelación,
- un temporizador para cada trabajo y un contador para cada cliente,
- código especial para cada condición de carrera.

**AdHoc.** El trabajo es un actor con estado: una pequeña máquina de estados que ejecutan los dos hosts.

```csharp
interface Export : Actor
{
    int Actor.MaxActiveInstances => 8;                    // ocho trabajos por cliente a la vez

    [L____________<Reply, ExportRequest>]
    struct Call { }

    [____________R<Running, ExportAccepted>]
    [____________R<End, ExportRejected>]
    struct Reply { }

    [Deadline(600)]                                       // diez minutos propios para cada trabajo
    [____________r<ExportProgress>]                       // el servidor informa, el estado no cambia
    [l____________<ExportCancel>]                         // el cliente pide detener
    [____________R<End, (ExportResult, ExportCancelled)>]
    struct Running { }
}
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![A la izquierda está la máquina de estados Export que ejecutan los dos hosts. Tiene cuatro cuadros: Call, Reply, Running y End. El color de cada flecha muestra el emisor. ExportRequest viene del cliente. ExportAccepted o ExportRejected viene del servidor. ExportProgress del servidor y ExportCancel del cliente son bucles que permanecen en Running. ExportResult o ExportCancelled va del servidor a End. Un reloj de arena en Running muestra Deadline de 600 segundos. Un rótulo indica que el servidor lidera Running y que el cliente solo puede pedir. A la derecha hay una conexión con tres parejas de instancias, una para cada trabajo, bajo un contador de 3 de 8 (MaxActiveInstances). Cada pareja tiene su propia dirección y su propio estado. Dos parejas están en Running, cada una con su propio reloj de arena con un nivel de llenado distinto. Una pareja todavía está en Reply. Un noveno Acquire termina en un cuadro gris: null, rechazado, no se envía nada. Si un par abre una novena instancia, su conexión se aborta. Abajo está la condición de carrera que cierra la epoch. El ExportCancel del cliente, con la epoch 2, se cruza con el ExportResult del servidor. La instancia del servidor ya está liberada, por eso la cancelación llega para una instancia desconocida con una epoch distinta de 0, y el servidor la descarta. El cliente recibe el resultado, y el trabajo está hecho.](docs/img/readme-recipe-long-jobs.es-ES.svg)


**En tiempo de ejecución.**

- `Export.Acquire(conn)` (`acquire` en TypeScript) abre un trabajo. Cada trabajo es una pareja de instancias con su propia dirección,
  por eso ocho trabajos se pueden ejecutar a la vez en un socket.
- Un noveno `Acquire` devuelve `null` (`undefined` en TypeScript) y no envía nada. Si un par abre un noveno trabajo, el host trata al par
  como hostil y aborta la conexión. Pon tu propia regla de admisión (por ejemplo, una cuota para cada cuenta) en el punto de inyección
  `Check limit`.
- Solo el servidor lidera `Running`, por eso el cliente solo puede pedir: `ExportCancel` es un pack de permanencia. El servidor decide
  con `ExportCancelled` o `ExportResult`. El código generado se niega a enviar un pack que el estado actual no permite.
- Cada transición incrementa la epoch de 4 bits de la instancia, y cada pack lleva esta epoch. Una cancelación que se cruza con el
  resultado llega para una instancia del servidor que ya no existe. La epoch de la cancelación no es 0, por eso el servidor la descarta,
  y el cliente recibe el resultado como siempre.
- `[Deadline(600)]` cuesta un campo por instancia y ningún objeto temporizador. Cuando se agota el tiempo, `OnDeadline` libera solo ese
  trabajo, y la conexión y los demás trabajos continúan.
- En `END OnActivate`, da el resultado a un objeto que vive más que la conversación. Después, la instancia vuelve a su pool para el
  siguiente trabajo.

**Por qué funciona.** El ciclo de vida de un trabajo es una máquina de estados declarada, que los dos hosts ejecutan y hacen cumplir.
Las condiciones de carrera habituales no pueden ocurrir, porque cada estado tiene un líder y la epoch descarta los packs antiguos. Un
trabajo cuesta una instancia de un pool y un campo de plazo. No necesitas ninguna tabla de trabajos, ningún sondeo ni ningún barrido.

**Límites.** En un estado que lidera el servidor, una cancelación es solo una solicitud que el servidor responde, y la descripción lo
muestra. `[Deadline]` e `[Idle]` terminan una instancia, pero `[ReceiveTimeout]` y `[TransmitTimeout]` terminan toda la conexión.

→ MANUAL: [Cuándo no basta la forma abreviada de RPC](MANUAL.es-ES.md#when-the-rpc-shorthand-is-not-enough) ·
[El lado que lidera un estado](MANUAL.es-ES.md#the-side-that-leads-a-state) ·
[Abrir una instancia y su límite](MANUAL.es-ES.md#opening-an-actor-instance-and-its-limit) ·
[Cómo termina una instancia](MANUAL.es-ES.md#how-an-actor-instance-ends) ·
[\[Deadline\] e \[Idle\]](MANUAL.es-ES.md#per-instance-timers-deadline-and-idle) ·
[Tu código vive en el actor](MANUAL.es-ES.md#your-code-lives-in-the-actor)

</details>

<a id="r9-fan-out-subscriptions-with-leases"></a>
### R9. Suscripciones con distribución en abanico y concesiones

*Dónde: datos de mercado para operadores bursátiles · una configuración nueva o una alerta para cada vehículo de un modelo · salas de chat · usuarios que siguen una lista en vivo.*

**Problema.** Un evento debe llegar a cada suscriptor de una emisión, a través de cualquier conexión o retransmisor. Los suscriptores
llegan y se van, y algunos desaparecen sin cancelar la suscripción.

**Hecho a mano.**

- mapas de suscriptores por id de conexión, bajo un bloqueo,
- marcas de tiempo de concesión y un hilo limpiador,
- código de limpieza en cada ruta que cierra una conexión,
- una ruta separada para los suscriptores que llegan a través de una puerta de enlace.

**AdHoc.** Una suscripción es un actor con estado con el atributo `[Grouped]`, e `[Idle]` es su concesión:

```csharp
interface Telemetry : Connects<Vehicle, Backend>
{
    [Idle(300)]                                   // un vehículo que deja de renovar se libera
    [Grouped]                                     // el Backend reúne en grupos instancias de todas las conexiones
    interface Subscription : Actor
    {
        int Actor.MaxActiveInstances => 4;

        [L____________<Live, Vehicle.Subscribe>] // "modelo X, región Y"
        struct Start { }

        [____________r<(Backend.ConfigUpdate, Backend.RegionAlert)>]
        [l____________<Vehicle.Subscribe>]        // las renovaciones prolongan la concesión
        [L____________<End, Vehicle.Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![La memoria del backend contiene Connection.Groups, una lista de tres grupos: modelo X región Y, modelo X región Z y planta 3. Cada grupo es una cadena de instancias de suscripción, enlazadas a través de sus propios campos prev y next. Un bloqueo está en la cabeza de cada cadena: el grupo es su propio bloqueo. Un ConfigUpdate entra en el primer grupo y recorre su cadena. Desde cada miembro, un pack entra en la cola de envío del vehículo de ese miembro, por eso un vehículo lento no retrasa a los demás. A la derecha hay seis vehículos, cada uno con su propio enlace al backend. Tres miembros salen por sí mismos. V4 sale del primer grupo después de que su Unsubscribe termina la instancia. V3 se desvanece del segundo grupo cuando se agota Idle 300, porque V3 dejó de enviar renovaciones. V6 cae del tercer grupo cuando un rayo rompe su conexión. El pie indica: sin mapa de suscriptores, sin limpiador, entrar y salir en O(1) sin asignación, e Idle cuenta solo lo que envía el vehículo.](docs/img/readme-recipe-fanout.es-ES.svg)


Tu código en el backend (Java). Una suscripción entra en un grupo, y un envío recorre un grupo:

```java
// llega una suscripción: la instancia entra en el grupo de su modelo y su región (groupFor es tuyo)
Subscription.State.Start.OnReceived.Vehicle_Subscribe.handlers.add(
        (pack, conn, actor, transmitter) -> actor.join(conn, groupFor(pack)));

// un envío a un grupo: recórrelo bajo su propio bloqueo: cada envío solo pone el pack en la cola
g.acquire();
try { for (Subscription s = g.head; s != null; s = s.next) Subscription.State.Live.ONE.transmitter.send(update, s.connection, s); }
finally { g.release(); }
```

**En tiempo de ejecución.**

- Entrar en un grupo o salir de él cuesta O(1) y no asigna nada. Recorre un grupo bajo su propio bloqueo, con `acquire` y `release`,
  como arriba. TypeScript tiene un solo hilo, por eso recorre un grupo sin bloqueo.
- El recorrido mantiene el bloqueo solo mientras pone packs en las colas, porque un envío solo pone un pack en la cola de su conexión.
  Una cola llena rechaza el pack con `false`, por eso un vehículo lento nunca retrasa a los demás.
- Una instancia sale de su grupo por sí misma, en su `Release`. Esto ocurre después de `Unsubscribe`, cuando se agota `[Idle]` o un
  `[Deadline]`, o cuando se cierra su conexión o su túnel. Por eso, un grupo nunca contiene un suscriptor que ya no está.
- `[Idle]` cuenta solo los packs que vienen del vehículo. Las actualizaciones que envías a un suscriptor que desapareció no lo mantienen
  vivo.
- Del mismo modo, `Connection.Groups` mantiene listas de grupos de otras categorías: instrumentos, modelos, regiones o salas.
- Los suscriptores detrás de hosts retransmisores funcionan del mismo modo. Si declaras el actor en una conexión virtual, el servidor
  pone en sus grupos las instancias de todos sus retransmisores. Cuando se cierra un túnel, sus miembros salen de sus grupos.
- Dentro de una conexión, un actor de multidifusión (`MaxActiveInstances => +4`) agrega una dirección de grupo en la transmisión.
  `cast(pack, connection)` envía el pack una sola vez, y el par lo entrega a cada miembro.

**Por qué funciona.** Cada forma en que puede terminar la conversación también termina la pertenencia al grupo, por eso no necesitas
ninguna tabla de suscriptores, ningún limpiador ni ningún registro de concesiones. Los datos que guardas para un suscriptor están en la
instancia, y cada manejador recibe la instancia. Para los datos de mercado, los tics se hacen más pequeños con `[MinMax]`, varints y
`TimeSpanDef` para momentos recientes ([R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes)). Las órdenes van por un
tramo garantizado en la misma conexión ([R4](#r4-a-client-that-never-loses-an-order-or-an-event)).

**Límites.** Un grupo es una lista en la memoria de un proceso de host. Si un backend tiene varios procesos, tu código debe enrutar
entre ellos. Un enjambre `UNLIMITED` no fija ningún límite al número de instancias que puede abrir un par. Úsalo solo entre hosts de
confianza.

→ MANUAL: [Actores de muchas conexiones: \[Grouped\]](MANUAL.es-ES.md#actors-of-many-connections-grouped) ·
[\[Deadline\] e \[Idle\]](MANUAL.es-ES.md#per-instance-timers-deadline-and-idle) · [La dirección de grupo](MANUAL.es-ES.md#the-group-address) ·
[Cómo termina una instancia](MANUAL.es-ES.md#how-an-actor-instance-ends) · [Modos de concurrencia](MANUAL.es-ES.md#concurrency-modes)

</details>

<a id="r10-files-media-and-ota-updates-of-any-size-resumable"></a>
### R10. Archivos, multimedia y actualizaciones OTA de cualquier tamaño, reanudables

*Dónde: firmware para vehículos y controladores de campo · adjuntos de video en una aplicación de chat o de servicio técnico de campo · archivos comprimidos entre servicios.*

**Problema.** Cientos de megabytes deben pasar por un enlace que se cae, hasta un host que no puede guardarlos en memoria. Después de
una caída, una transferencia no debe empezar otra vez desde cero, y no debe esperar para siempre. El receptor debe comprobar los datos
antes de usarlos.

**Hecho a mano.**

- puntos de conexión multiparte o de descarga por rangos,
- un protocolo de reanudación con fragmentos y desplazamientos,
- archivos temporales en cada salto,
- un paso de suma de comprobación y un tiempo de espera para cada transferencia,
- comprobaciones de tamaño después de que llegan los datos.

**AdHoc.** Elige la herramienta según la forma de la transferencia:

| La transferencia | Declara | Qué obtienes |
|:--|:--|:--|
| un archivo o un archivo comprimido de longitud conocida | un campo `[S(N)] File` | una longitud varint y después los bytes, que van de tu fuente al socket y del socket a tu sumidero.<br>Si el total es mayor que `N`, el receptor lo rechaza antes de leer un byte de la carga útil |
| una emisión en vivo, o datos cuya longitud no se conoce al inicio | un campo `[S(N)] Stream` | fragmentos `[len][data] … [0x0000]`, cada longitud en dos bytes.<br>La fuente puede detenerse antes o nunca.<br>Los dos lados hacen cumplir `[S(N)]` |
| cientos de MB por un enlace que se cae | packs de fragmento en un actor con estado + `Resumable<Sender, Chunk>` | un socket perdido suspende la sesión.<br>Después de la reconexión, el diario envía otra vez exactamente los datos que el receptor no recibió completos |
| un reinicio, o una interrupción más larga que la sesión | un desplazamiento en un pack, que el receptor guarda en almacenamiento persistente | una sesión nueva continúa desde ese desplazamiento |

AdHoc mueve sus propios proyectos de este modo: cada subida de una descripción y cada descarga de código generado es una lista de
entradas `(path, [S(0x5_000_000)] Stream)`. AdHoc las comprime mientras se mueven, y ningún búfer en ninguna parte tiene el tamaño del
archivo comprimido.

Una actualización OTA por un enlace de red móvil usa juntas las dos últimas filas:

```csharp
/**
<see cref = 'InJAVA'/>-                                  // en el vehículo, FirmwareChunk es abstracto...
<see cref = 'FirmwareChunk'/>
<see cref = 'InJAVA'/>                                   // ...y todos los demás packs son concretos
*/
struct Vehicle : Host { }

class FirmwareChunk { uint offset; [D(65_536)] Binary[,] data; }   // hasta 64 KiB por fragmento

[Resumable(60 * 60 * 24)]                                // una sesión suspendida espera un día
interface Telemetry : Connects<Vehicle, Fleet>
{
    /* ... tus estados de inicio de sesión ... */

    interface Update : Actor
    {
        int Actor.MaxActiveInstances => 1;               // una actualización a la vez por vehículo

        [____________R<Offered, FirmwareOffer>]          // tamaño, un sha256 [D(32)] Binary[], una firma [D(64)] Binary[]
        struct Start { }

        [L____________<Downloading, Accept>]             // Accept { uint from_offset; }
        [L____________<End, Decline>]
        struct Offered { }

        [Deadline(6 * 3600)]                             // seis horas como máximo
        [____________r<FirmwareChunk>]
        [l____________<Progress>]
        [L____________<End, (Installed, Rejected)>]
        struct Downloading { }
    }

    interface FromFleet : Resumable<Fleet, FirmwareChunk> { int resumable_megabytes => 128; }
}
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![Franja superior: el backend lee una imagen de 100 MB del disco en bloques y la pasa a un búfer de socket pequeño. Un tren de packs FirmwareChunk avanza por la transmisión. Cada pack tiene un desplazamiento y hasta 64 KiB de datos. En el vehículo, los datos de cada fragmento llegan como una ventana del búfer de recepción. Van directamente a la memoria flash, sin ningún array de 64 KiB. Cada host tiene un indicador de memoria plano: un búfer para cada dirección, para datos de cualquier tamaño. Franja central: la máquina de estados Update, con los estados Start, Offered, Downloading y End. FirmwareOffer (un sha256 de 32 bytes y una firma de 64 bytes) viene del backend. Accept con from_offset, o Decline, viene del vehículo. FirmwareChunk y Progress son bucles en Downloading. Installed o Rejected va a End. Downloading tiene un reloj de arena con un Deadline de seis horas y un distintivo: MaxActiveInstances 1, una actualización a la vez. Franja inferior: una barra de progreso con una celda para cada fragmento. En un rayo, el socket se pierde y el backend suspende la sesión. Después de la reconexión, el inicio de sesión y la reclamación, el vehículo indica su posición. Las dos celdas después de esta posición tienen un contorno: el diario las envía otra vez, una vez cada una y en orden. El fragmento que cortó la pérdida continúa desde el byte donde se detuvo. En un símbolo de encendido, el vehículo se reinicia y su sesión desaparece. Un marcador naranja, Accept con from_offset, muestra una sesión nueva que continúa desde el desplazamiento que guardó el vehículo.](docs/img/readme-recipe-big-transfers.es-ES.svg)


**En tiempo de ejecución.**

- El uso de memoria no crece. Un conducto `File` o `Stream` mueve bytes en bloques entre tu fuente o tu sumidero y el único búfer de
  socket de su dirección. En la OTA, `FirmwareChunk` es abstracto en el vehículo, por eso los datos de cada fragmento llegan
  como ventanas del búfer de recepción. Tu código escribe estas ventanas directamente en la memoria flash, sin ningún array de 64 KiB.
- Cortes breves: el backend suspende la sesión, con `Update` en `Downloading`. El vehículo vuelve, y tu inicio de sesión reclama la
  sesión. Después, el vehículo indica la posición hasta la que sus datos están completos. El backend envía otra vez su diario desde esa
  posición: cada fragmento una vez, en orden. Un fragmento que la pérdida cortó por la mitad continúa desde el byte donde se detuvo el
  socket.
- Reinicios e interrupciones largas: el diario dura solo lo que dura la sesión suspendida (aquí, un día). Después de un reinicio, el
  vehículo ya no tiene su lado del diario. Para este caso, el vehículo guarda su desplazamiento en almacenamiento persistente y responde
  `Accept { from_offset }` en una sesión nueva. El backend se mueve a esa posición en su archivo de imagen. Sin `FromFleet`, este
  desplazamiento por sí solo da una variante sin diario.
- `sha256` y `signature` son arrays `Binary` de tamaño fijo sin prefijo de longitud. Tu código los comprueba antes de responder
  `Installed`. `[Deadline]` termina una descarga que se queda bloqueada. `MaxActiveInstances => 1` rechaza una segunda actualización.

**Por qué funciona.** Declaras la reanudación, y no la construyes. Para los cortes, necesitas un pack de fragmento y un tramo
garantizado. Para los reinicios, necesitas un campo de desplazamiento. El proceso de actualización es una máquina de estados que
ejecutan los dos lados: ofrecer, aceptar o declinar, descargar con progreso, instalar o rechazar.

Una imagen de 1 GB usa los mismos búferes de socket que un pack de estado de 64 bytes. La descripción fija el único costo adicional: en
el backend, hasta 128 MB de diario sin confirmar, para cada conexión de vehículo. Este diario está primero en memoria y después en
archivos de 4 MB en el disco. La variante que solo tiene un desplazamiento no tiene este costo.

**Límites.** Un `Stream` o un `File` puede estar en tránsito en el momento de una pérdida. Continúa desde el byte donde se detuvo solo
si su pack es garantizado y el diario todavía está disponible. Un reinicio pierde el diario, por eso los enlaces que se caen usan packs
de fragmento: su desplazamiento se conserva después de perder el diario. Una fuente de conducto se ejecuta en el bucle de envío y debe
responder a `Read` rápidamente. El lado que inicia la conexión restaura su propio estado cuando se dispara `resume`.

→ MANUAL: [Conductos en bruto](MANUAL.es-ES.md#raw-conduits---stream-and-file) · [El límite de tamaño \[S(N)\]](MANUAL.es-ES.md#the-size-cap-of-a-conduit---sn) ·
[Entregar un archivo comprimido de cualquier tamaño](MANUAL.es-ES.md#worked-example---delivering-an-archive-of-any-size) ·
[Binary, File o Stream](MANUAL.es-ES.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes) ·
[Entrega garantizada](MANUAL.es-ES.md#guaranteed-delivery) · [Packs en tránsito en una pérdida](MANUAL.es-ES.md#packs-in-flight-at-the-moment-of-loss) ·
[Packs abstractos](MANUAL.es-ES.md#abstract---your-code-holds-the-data) ·
[Restaurar un lado receptor](MANUAL.es-ES.md#restoring-the-state-of-a-receiving-side)

</details>

<a id="r11-a-log-broker-that-compresses-once-and-fans-out"></a>
### R11. Un broker de logs que comprime una vez y distribuye en abanico

*Dónde: logs de eventos y de auditoría · historial de telemetría · logs de viajes de dispositivos.*

**Problema.** Los productores envían eventos, y un broker los escribe en el disco y los entrega a muchos consumidores. Ocurre uno de dos
problemas:

- El broker descomprime cada lote y lo comprime otra vez para cada consumidor.
- La compresión ocurre fuera del protocolo, y se pierden los mensajes tipados.

Además, el broker depende de cada esquema de eventos.

**Hecho a mano.**

- sobres de lote con un indicador de compresión,
- un broker que decodifica los registros para anexarlos y los codifica otra vez para cada consumidor,
- un registro de esquemas que lee el broker.

**AdHoc.** Pon un trim dentro de una cadena de transformación: `Zstd` a la izquierda del corte, `ChaCha20` a la derecha. Este es el
ejemplo práctico del MANUAL:

```csharp
interface FromProducer : IfSendingFrom<Producer, ProducerToBroker> { }
interface FromBroker   : IfSendingFrom<Broker,   BrokerToConsumer> { }

// se almacena comprimido: el broker descifra el enlace, guarda el blob Zstd y nunca ve un Event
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
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![Un productor tiene un Event tipado. Comprime el Event una vez con Zstd y lo cifra con ChaCha20 para su enlace. El broker ejecuta solo el cifrado inverso con la clave de ese enlace. Anexa el blob comprimido a un log de solo anexado hecho de ladrillos con la letra z. La etiqueta del log indica: blobs Zstd, nunca un Event. El broker no tiene esquema, ni compresor, ni código de Event. A la salida, el broker cifra los mismos bytes con la clave del enlace de cada consumidor. Cuatro consumidores descifran y descomprimen los bytes y obtienen un Event tipado. Una tabla debajo muestra: comprimir 1 vez en el productor, comprimir otra vez 0 veces en el broker, descomprimir N veces en los consumidores. Una regla muestra la cadena: hoja, Zstd, la marca del corte, ChaCha20, transmisión. El broker ejecuta solo la parte a la derecha del corte. La parte a la izquierda del corte es la forma almacenada, un blob Zstd.](docs/img/readme-recipe-log-broker.es-ES.svg)


**En tiempo de ejecución.**

- Producer → Broker: el productor serializa y comprime el `Event` una vez y después lo cifra para esta conexión. El broker ejecuta
  solo `ChaCha20⁻¹` y anexa los bytes comprimidos a su log: `store(bytes)`.
- Broker → Consumer: el broker devuelve los mismos bytes, `replay(bytes)`, cifrados con la clave de conexión de ese consumidor. El
  consumidor descifra y descomprime los bytes y obtiene un `Event` tipado.
- En el broker, `Event` es bytes de entrada y bytes de salida. El broker nunca construye un `Event` y nunca codifica uno otra vez. Por
  esta razón, el generador no da al broker ningún código para el tipo `Event`.
- Todos los demás tramos ejecutan la cadena completa, con un `Event` tipado en los dos extremos.

**Por qué funciona.** N consumidores cuestan una compresión, no N. El disco se mantiene pequeño, y el broker no tiene compresor ni
esquema. Cuando los eventos reciben campos nuevos, no cambias el broker ni lo compilas otra vez. Cada enlace tiene su propia clave de
sesión para el cifrado, y el log se mantiene compacto. La retención y la reproducción usan los bytes del disco tal como están. Puedes
mantener los consumidores en vivo como un actor `[Grouped]` con una concesión `[Idle]` ([R9](#r9-fan-out-subscriptions-with-leases)).

**Límites.**

- Los dos enlaces necesitan un transporte cifrado: el `ChaCha20` a nivel de pack usa las claves de sesión de cada conexión. El broker
  tiene esas claves y ve el texto sin cifrar comprimido.
- Si el broker no debe ver el texto sin cifrar, usa una etapa de cifrado propia con una clave que solo comparten los productores y los
  consumidores. Después, corta en el extremo de la transmisión: este es el almacén sin claves de [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read).
- La cadena a la izquierda del corte (`Zstd` y su nivel) es el formato persistente del log. Nómbrala una sola vez en un flow. Para
  cambiarla, declara un flow nuevo junto al antiguo, y no edites el flow antiguo.

→ MANUAL: [Un broker de logs que no lee el esquema](MANUAL.es-ES.md#worked-example---a-schema-blind-log-broker) ·
[La profundidad decide lo que debe ejecutar el almacén](MANUAL.es-ES.md#the-depth-decides-what-the-store-must-run) ·
[Los tres trims](MANUAL.es-ES.md#the-three-trims-and-who-holds-what) · [Claves de un algoritmo de cifrado](MANUAL.es-ES.md#keys-of-a-cipher) ·
[Trampas de los trims](MANUAL.es-ES.md#trim-pitfalls)

</details>

<a id="r12-least-knowledge-hosts-every-role-sees-only-its-own-messages"></a>
### R12. Hosts de mínimo conocimiento: cada rol ve solo sus propios mensajes

*Dónde: niveles de cliente de prueba y de pago · consolas del personal · servicios de socios y de analítica · clases de dispositivos con permisos distintos.*

**Problema.** Cada servicio y cada cliente enlaza la misma biblioteca de mensajes. Por eso, un cliente invitado tiene el código para
construir mensajes del personal, y un servicio de analítica tiene los tipos de credenciales. Los manejadores comprueban a mano «quién
puede enviar qué, y cuándo».

**Hecho a mano.**

- una biblioteca de mensajes compartida en todos los hosts,
- middleware de autorización que examina los tipos de mensaje para cada rol,
- comprobaciones de orden en los manejadores («no antes del inicio de sesión»),
- subconjuntos de DTO para cada nivel de cliente,
- límites especiales contra pares que abren demasiado o envían demasiado.

**AdHoc.** Una conexión enumera los packs que cada lado puede enviar en cada estado, y las etiquetas y las plantillas de filtro
seleccionan los packs por rol:

```csharp
public class Catalog
{
    public class Item  { int sku; string title; }
    public class Price { int sku; long cents; }

    /// 🔒 solo para el personal
    public class Margin { int sku; int percent; }
}

[SkipDoc(@"🔒")]
interface NoStaff<SCOPE> { }                    // una política escrita una vez y aplicada en cualquier lugar

interface GuestLink : Connects<Shop, Guest>
{
    [l____________<NoStaff<@Catalog>>]          // Item y Price: Margin no está en el código de Guest
    [____________r<Guest.Browse>]
    struct Start { }
}

interface StaffLink : Connects<Staff, Shop>
{
    [L____________<Authorizing, Staff.Login>]   // antes del inicio de sesión: Login, nada más
    struct Start { }

    [____________R<Working, Welcome>]
    [____________R<Close, Denied>]
    struct Authorizing { }

    [l____________<Staff.SetPrice>]
    [____________r<@Catalog>]                   // el personal ve todo el catálogo, Margin incluido
    struct Working { }
}
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![Una matriz. Las filas son los hosts: Guest en TypeScript, Staff en C# y Shop en Java. Las columnas son los packs: Item, Price, Margin con una etiqueta de candado, Browse, Login, Welcome y Denied, SetPrice. Una celda llena significa que el pack se genera en ese host. Una celda vacía significa que el pack no está en el código de ese host. Guest tiene solo Item, Price y Browse. Staff tiene todos los packs excepto Browse. Shop los tiene todos. Un embudo con la etiqueta SkipDoc candado mantiene Margin fuera del enlace del invitado y tacha la celda Margin de Guest. A la izquierda están los estados del enlace del personal. Start acepta solo Login de Staff. En Authorizing, Shop responde Welcome o Denied. Denied va a Close, y Welcome va a Working. En Working, Staff envía SetPrice, y Shop envía el catálogo. Un SetPrice tachado en Start se rechaza antes de salir y se notifica como DISCARDED_BYSTATE. A la derecha hay cuatro barreras de protección. Un pack que el estado no permite se rechaza y se notifica. Un id de pack desconocido cierra la conexión como un enlace perdido. Una instancia más que MaxActiveInstances aborta la conexión. Un conducto por encima de su límite S(N) provoca una excepción.](docs/img/readme-recipe-least-knowledge.es-ES.svg)


| Host | Su código generado contiene | No está en su código |
|:--|:--|:--|
| `Guest` (TypeScript) | `Item`, `Price`, `Browse` | `Margin`, `Login`, `SetPrice`, `Welcome`, `Denied` |
| `Staff` (C#) | `Login`, `Welcome`, `Denied`, `SetPrice`, `Item`, `Price`, `Margin` | `Browse` |
| `Shop` (Java) | los ocho packs | - |

**En tiempo de ejecución.**

- El código de un host contiene solo las partes que usa el host. Son sus conexiones, los packs que envía o recibe y los tipos de los que
  están hechos estos packs. Un pack que un rol no debe enviar ni analizar no está en el código del host de ese rol.
- Antes de que un pack salga, el estado actual comprueba su id. Un `SetPrice` antes del inicio de sesión se rechaza y se notifica
  (`DISCARDED_BYSTATE`). Un id inesperado que llega va al manejador de errores del receptor.
- Si el receptor no puede despachar un id de pack de ningún modo, cierra la conexión como un enlace perdido, y una sesión reanudable se
  suspende. En una línea serie, el receptor descarta solo esa trama. Si un par abre una instancia de actor más que `MaxActiveInstances`,
  su conexión se aborta. Un conducto por encima de su `[S(N)]` falla con una excepción.
- Un host que solo guarda una carga útil detrás de un trim no recibe código para el tipo de la carga útil
  ([R1](#r1-object-storage-that-keeps-bytes-it-cannot-read)).

**Por qué funciona.** La estructura del código generado da a cada host el mínimo privilegio. Un pack que un host no debe enviar ni
analizar no está en su código generado. Las máquinas de estados generadas de los dos lados hacen cumplir el orden del protocolo, no el
código de tus manejadores. Las etiquetas hacen fácil de gestionar una descripción grande: un pack nuevo en `Catalog` con la etiqueta 🔒
queda fuera del enlace del invitado por sí solo.

**Límites.**

- Esto no es autenticación. Para saber quién es el par, todavía necesitas tu inicio de sesión y la fijación de la clave del servidor en
  el transporte.
- Un pack que comparten dos niveles está en el código de los dos niveles. Si los niveles deben tener packs distintos, divide el pack.
- Los patrones de filtro son expresiones regulares que distinguen mayúsculas de minúsculas y no están ancladas. Una etiqueta emoji debe
  coincidir punto de código por punto de código.
- Las personas con permisos distintos en un host son roles, no hosts: consulta [R23](#r23-roles-and-rights-who-may-use-what-on-one-host).

→ MANUAL: [Declarar una conexión](MANUAL.es-ES.md#declaring-a-connection) · [Pack Sets](MANUAL.es-ES.md#pack-sets) ·
[Filtrar por nombre y por documentación](MANUAL.es-ES.md#filtering-a-set-by-name-and-by-documentation) ·
[Plantillas de filtro](MANUAL.es-ES.md#filter-templates-f) ·
[Qué produce el generador para actores y estados](MANUAL.es-ES.md#what-the-generator-produces-for-actors-and-states) ·
[Qué hace que un host se deba actualizar](MANUAL.es-ES.md#what-makes-a-host-one-to-update) · [Pérdida frente a intención](MANUAL.es-ES.md#loss-versus-intent)

</details>

<a id="r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes"></a>
### R13. Cada byte cuesta tiempo en el aire: telemetría en un puñado de bytes

*Dónde: rastreadores y vehículos en enlaces de red móvil o por satélite · radio de baja potencia · aplicaciones móviles con datos de
pago por consumo · cualquier flujo de muestras que nunca se detiene.*

**Problema.** Miles de dispositivos envían una muestra cada segundo, y cada byte cuesta tiempo en el aire, batería y dinero. Un formato
de texto repite los nombres de los campos y escribe los números como dígitos. Las disposiciones empaquetadas a mano dejan de coincidir
entre el firmware y el backend, y nadie recuerda el desplazamiento ni la escala de un valor en bruto.

**Hecho a mano.**

- empaquetado de bits para cada mensaje y cada lenguaje,
- convenciones del tipo «valor × 10 en un short» en una wiki,
- trucos especiales para las marcas de tiempo.

**AdHoc.** Declara lo que sabes de cada valor: su rango, dónde se concentran sus valores y lo reciente que es. Después, el generador
selecciona la forma de transmisión. Tu código sigue usando el valor físico (la capa exTernal), y los códigos se quedan dentro del código
generado y en la transmisión.

```csharp
class SecondsADay : TimeSpanDef                       // un momento reciente: 3 bytes, pasos de 6 ms
{
    public TimeSpan interval  => TimeSpan.FromDays(1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
enum Gear { P, R, N, D }                              // 4 valores: un código de 2 bits
class UnitAttribute : Attribute { public UnitAttribute(string symbol) { } }   // tus propios metadatos

class Sample
{
    SecondsADay                          taken;       // 3 bytes en lugar de 6 de un DateTime
    [Unit("degC"), MinMax(-40, 125)] short coolant;   // 166 valores: 1 byte, se envía como valor + 40
    [MinMax(0, 100)]                 byte  fuel_pct;  // 101 valores: un campo de 7 bits
    Gear                                   gear;      // 2 bits
    bool                                   ignition;  // 1 bit
    [X(1_000)]                       int   accel;     // ZigZag alrededor de 0: dentro de ±127, un bit de longitud + 1 byte
    [V(30_000, 0)]                   int   lease;     // normalmente cerca de 30 000: se envía como 30 000 - valor
    ushort?                                dtc;       // ausente: un bit de nulo, nada más
}
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![Declaras lo que sabes, y el generador selecciona los bits. Los ocho campos de un Sample de telemetría están en tres columnas: la declaración, lo que dice de los valores y el costo en la transmisión. Una ventana TimeSpanDef de aproximadamente las últimas 28 horas cuesta 3 bytes. Una temperatura MinMax(-40, 125) cuesta 1 byte y se transmite como valor + 40. Un porcentaje MinMax(0, 100) cuesta 7 bits. Una enumeración con cuatro valores cuesta 2 bits. Un bool cuesta 1 bit. Estos campos de bits se empaquetan juntos y se redondean hacia arriba a bytes completos. Un varint X(1_000) tiene valores que normalmente son pequeños, positivos o negativos. Dentro de ±127, cuesta un bit de longitud y un byte. Un varint V(30_000, 0) tiene valores que normalmente están cerca de su techo. Cerca de 30 000, cuesta un bit de longitud y un byte, y lejos de 30 000 cuesta dos bytes. Los bits de longitud van en los bytes de los campos de bits. Un ushort anulable ausente cuesta un bit de nulo. Una franja debajo muestra tres capas. Son los valores exTernal que ve tu código, los códigos inTernal en el objeto generado y los bits y bytes ioT en la transmisión. Una nota indica que el atributo personalizado Unit y el rango se convierten en constantes en todos los lenguajes y nunca se transmiten. Otra nota indica que el pack de ejemplo Reading del MANUAL ocupa 14 bytes después de su id de pack.](docs/img/readme-airtime-bits.es-ES.svg)


**En tiempo de ejecución.**

- **Rangos.** `[MinMax]` almacena `value - min`, por eso solo la amplitud del rango fija el ancho. Un rango con una amplitud menor que
  128 es un campo de bits que comparte bytes con los demás campos de bits del pack. Una amplitud de hasta 255 ocupa un byte. Una
  amplitud mayor ocupa exactamente los bytes que necesita, por eso también son posibles 3, 5, 6 o 7 bytes.
- **Distribuciones.** `[A]`, `[V]` y `[X]` indican dónde se concentran los valores: cerca de un suelo, de un techo o de un centro. El
  generador resta ese punto, por eso se transmite un número pequeño. Un varint de AdHoc no lleva signo: un cambio negativo pequeño nunca
  cuesta 10 bytes.
- **Tiempo y packs pequeños.** `DateTime` ocupa 6 bytes. `TimeSpanDef` paga solo por una ventana de momentos recientes, y `DateTimeDef`
  solo por un rango declarado. Un pack cuyos campos caben en 64 bits es un Value Pack: un entero, ningún objeto (TypeScript: hasta 53
  bits).
- **Sin nombres, sin etiquetas.** Un pack es su id y sus campos por posición. El pack de ejemplo `Reading` del MANUAL ocupa 14 bytes
  después de su id de pack. Tiene un id de sensor, una temperatura con un rango, un bit de alarma, un varint de presión, una secuencia
  opcional, una etiqueta y dos muestras.
- **Unidades como constantes.** `[Unit("degC")]` se convierte en una constante del campo en todos los lenguajes y nunca se transmite.
  Con esta constante y los `MIN` / `MAX` generados, un panel TypeScript fija el tamaño de su indicador sin ningún número copiado.

**Por qué funciona.** El generador crea una disposición de bits para todos los hosts y lenguajes, por eso el firmware y el panel
siempre coinciden en los desplazamientos y las escalas. Escribes una sola vez lo que sabes del dominio, y eso se convierte en la
codificación. AdHocAgent comprueba estas declaraciones y rechaza:

- un rango con un solo valor,
- dos atributos de rango en un campo,
- un varint con una amplitud que cabe en un byte.

**Límites.** Un rango declarado es un límite estricto: no puedes enviar un valor fuera de él. El orden de los campos forma parte del
formato de transmisión. `TimeSpanDef` es solo para momentos recientes. Si el `[MinMax]` de un `double` cabe en un `float`, el campo se
convierte en un `float`.

→ MANUAL: [Cómo los valores se convierten en bytes](MANUAL.es-ES.md#how-values-become-bytes) ·
[Restringir con MinMax](MANUAL.es-ES.md#narrowing-a-primitive-field-with-minmax) ·
[Los atributos varint](MANUAL.es-ES.md#the-varint-attributes-a-v-and-x) ·
[TimeSpanDef](MANUAL.es-ES.md#timespandef-a-recent-moment) · [Value Packs](MANUAL.es-ES.md#value-packs) ·
[La disposición de un pack en la transmisión](MANUAL.es-ES.md#the-layout-of-a-pack-on-the-wire) ·
[Constantes de rango](MANUAL.es-ES.md#range-constants-in-the-generated-code) · [Atributos personalizados](MANUAL.es-ES.md#custom-attributes)

</details>

<a id="r14-protocol-enforced-workflows-no-command-out-of-order"></a>
### R14. Flujos de trabajo que impone el protocolo: ningún comando fuera de orden

*Dónde: un brazo robótico, un AGV o una grúa que solo se mueve cuando está armado · consolas de operador para el control de
dispositivos, back offices de pagos y despliegues · cualquier lugar donde un comando peligroso debe seguir una secuencia.*

**Problema.** El movimiento solo está permitido después de un paso de armado explícito. El robot debe rechazar un jog que llega
mientras está desarmado, y debe detenerse cuando la consola no envía nada (un dispositivo de hombre muerto). Nunca debe abrirse una
segunda sesión de movimiento en el enlace.

**Hecho a mano.**

- una máquina de estados en cada lado, que las revisiones de código mantienen idénticas,
- guardas en cada manejador,
- temporizadores de latido,
- tablas de bloqueos.

**AdHoc.** La conversación es una máquina de estados en la descripción. Los atributos de los estados fijan los tiempos:

```csharp
interface Control : Connects<Console, Robot>
{
    interface Motion : Actor
    {
        int Actor.MaxActiveInstances => 1;                  // una sesión de movimiento por enlace

        [L____________<Arming, Console.Arm>]                 // solo un Arm sale de Safe
        struct Safe { }

        [Deadline(3)]                                        // el robot responde en 3 s como máximo
        [____________R<Armed, Robot.ArmedAck>]
        [____________R<End, Robot.Refused>]
        struct Arming { }

        [Idle(1)]                                            // concesión de hombre muerto: la retiene el Robot
        [l____________<(Console.Jog, Console.Heartbeat)>]
        [____________r<Robot.Pose>]
        [L____________<End, Console.Disarm>]
        struct Armed { }
    }

    (L____________, Robot.Status) status(Console.StatusQuery q);   // una lectura única junto al flujo de trabajo
}
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![La máquina de estados Motion de Control entre Console y Robot. Console lidera Safe, que pasa a Arming con Console.Arm. Robot lidera Arming, que Deadline(3) limita. Arming pasa a Armed con Robot.ArmedAck o termina con Robot.Refused. Console lidera Armed. Armed permanece con Jog y Heartbeat de Console y con Pose de Robot, y termina con Console.Disarm. Robot retiene la concesión Idle(1) de Armed. Abajo a la izquierda: los transmisores generados de Console, con un método de envío por cada pack que el estado permite. Safe tiene Arm, Arming no tiene ninguno y Armed tiene Jog, Heartbeat y Disarm. Una tarjeta discontinua muestra que Safe no tiene método para Jog. Abajo en el centro: si se envía un Jog en Safe, se rechaza antes de salir, como DISCARDED_BYSTATE. Un segundo Motion que abre el par aborta la conexión. Un segundo Acquire local devuelve null. La epoch descarta un pack tardío de un estado anterior. Abajo a la derecha: la línea de tiempo de Robot en Armed. Llegan tics de Jog y Heartbeat y después un segundo de silencio. Entonces se dispara OnDeadline, y tu código hace una parada segura mientras la conexión sigue abierta. Solo cuentan los packs recibidos.](docs/img/readme-guarded-workflow.es-ES.svg)


**En tiempo de ejecución.**

- **Los dos hosts ejecutan la misma máquina.** Cada estado tiene un transmisor generado con un método de envío solo para los packs que
  este host puede enviar en ese estado. En la consola, el transmisor de `Safe` tiene un envío para `Arm` y ninguno para `Jog`.
- **Cada estado protege sus packs.** Si tu código envía un `Jog` de todos modos, el código generado lo rechaza antes de que salga
  (`DISCARDED_BYSTATE`). Un id inesperado que llega va al manejador de errores del receptor. Solo el lado que lidera un estado puede
  pasarlo al estado siguiente. Una epoch de 4 bits descarta un pack tardío.
- **Temporizadores para cada instancia.** `[Deadline(3)]` limita el tiempo que una instancia permanece en `Arming`. El robot retiene la
  concesión `[Idle(1)]`, porque el robot no lidera `Armed`. Si no llega ningún `Jog` ni `Heartbeat` durante un segundo, se dispara
  `OnDeadline`, y tu código detiene los ejes allí, mientras la conexión sigue abierta.
- **Un número limita cada enlace a una sesión.** Con `MaxActiveInstances => 1`, un segundo `Acquire` local devuelve `null`. Si un par
  abre una instancia más, el host trata al par como hostil y aborta la conexión. El límite es para cada conexión. Para una regla que
  abarque muchas consolas, escribe tu código en el punto de inyección `Check limit`.

**Por qué funciona.** El flujo de trabajo es un artefacto revisado en la descripción, y los dos lados lo imponen. Las dos réplicas
cambian de estado con el mismo pack, sin mensaje de sincronización. Un temporizador cuesta un campo por cada instancia (dos con
`[Idle]`) y ningún objeto temporizador. Un cambio de la secuencia de estados es un cambio del protocolo, y el informe de impacto `.cs~`
nombra exactamente los hosts que el cambio afecta.

**Límites.**

- Los temporizadores están en segundos. El lado que no lidera el estado retiene la concesión `[Idle]`, así que decide qué lado lidera.
- Los actores de una conexión son independientes. Para una regla como «solo después del inicio de sesión», crea una cadena en el actor
  de la propia conexión. También puedes escribir tu regla en el punto de inyección `Check limit`.
- Una capa de protocolo se suma a una cadena de seguridad de hardware certificada, pero no la sustituye.

→ MANUAL: [Estados](MANUAL.es-ES.md#states-the-phases-of-a-conversation) ·
[El lado que lidera un estado](MANUAL.es-ES.md#the-side-that-leads-a-state) ·
[Qué produce el generador para actores y estados](MANUAL.es-ES.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline e Idle](MANUAL.es-ES.md#per-instance-timers-deadline-and-idle) ·
[Abrir una instancia y su límite](MANUAL.es-ES.md#opening-an-actor-instance-and-its-limit) ·
[Tu código vive en el actor](MANUAL.es-ES.md#your-code-lives-in-the-actor) ·
[Una máquina de estados real](MANUAL.es-ES.md#a-real-state-machine-adhocs-communication-connection)

</details>

<a id="r15-ingest-straight-into-your-own-data-structures"></a>
### R15. Ingesta directa en tus propias estructuras de datos

*Dónde: motores de almacenamiento, almacenes de métricas y brokers con sus propias filas, columnas y logs · bancos de pruebas que
llenan búferes circulares · puertas de enlace con poca RAM que mueven clips de cámara y volcados de fallos para cientos de conexiones.*

**Problema.** La capa de red analiza cada mensaje y lo convierte en un objeto, y después tu código copia el objeto en las estructuras
que realmente usa. Como resultado, cada mensaje se copia dos veces, y debes mantener iguales dos modelos. Las cargas útiles grandes se
construyen enteras en memoria, y un dispositivo pequeño no tiene suficiente RAM.

**Hecho a mano.**

- clases de mensaje y mapeadores,
- mecanismos de fragmentación («parte 17 de 312»),
- un «tamaño máximo de mensaje» que ajustas para cada despliegue.

**AdHoc.** Marca el host como abstracto: pon `-` después de su marcador de lenguaje (`--` también elimina los métodos de igualdad y de
hash). Entonces cada pack se convierte en una interfaz sobre tus propios objetos:

```csharp
/// <see cref='InJAVA'/>--                       // abstracto: tu código guarda los datos
struct Engine : Host { }

class Block
{
    ulong                        sequence;
    [D(4096)] short[]            samples;        // exactamente 4096 muestras: sin longitud en la transmisión
    [D(64), MinMax(0, 7)] byte[] channel_state;  // 8 valores: 3 bits por elemento, empaquetados en bits
}

class Capture                                    // de longitud abierta: la longitud no se conoce al empezar
{
    ulong                    sequence;
    [S(500_000_000)] Stream  raw;                // con límite en los dos lados
}
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![Dos filas. Arriba, atenuado: el patrón que hay que evitar. Un búfer de socket pasa por un analizador a un objeto de mensaje en el heap (copia 1). Después pasa por un mapeador a tus estructuras (copia 2). Junto a esta ruta hay una barra de memoria con el tamaño del mensaje entero. Abajo: un host abstracto. Un Block pasa por un búfer de recepción de 1 KB. Un llenado contiene la secuencia y la ventana 1 de las muestras, y un llenado siguiente, discontinuo, trae la ventana 2. El analizador generado llama a tus setters, así que los datos van directamente a tu búfer circular y a tus columnas. Un objeto Block generado y tachado muestra que este objeto nunca se crea. A la derecha: Capture.raw, un Stream, mostrado como fragmentos con un prefijo de longitud que terminan con una longitud cero. Fluye a tu sumidero de archivo. Su longitud no se conoce al inicio, y los dos lados comprueban su límite de tamaño. Franja inferior: cada conexión tiene un búfer de envío de 1 KB, un búfer de recepción de 1 KB y un pequeño estado del analizador, para packs de cualquier tamaño. Un sumidero lleno detiene las lecturas del socket. Como resultado, los datos que no se leen esperan en la red. 64 estados de 3 bits ocupan 24 bytes, no 64.](docs/img/readme-ingest-direct.es-ES.svg)


**En tiempo de ejecución.**

- **Campo a campo en tus objetos.** El analizador llama a tus setters mientras decodifica el búfer de recepción, y el serializador
  llama a tus getters mientras llena el búfer de envío. No hay objeto generado ni copia. El `_Allocator` generado tiene una fábrica para
  cada pack recibido. Esta fábrica selecciona tu objeto.
- **Los arrays llegan como ventanas** del búfer de recepción. Los elementos de un byte llegan como el propio búfer, `samples` en
  elementos completos, y los estados de 3 bits en grupos completos de ocho. Tu código copia cada ventana directamente en tu búfer
  circular, columna o archivo.
- **Los datos de longitud abierta son un Stream.** `Capture.raw` empieza antes de que se conozca su longitud. La biblioteca de tiempo de
  ejecución lee tu fuente en la parte libre del búfer de envío y escribe en tu sumidero los datos que llegan.
- **La memoria son dos búferes para cada conexión** y un pequeño estado del analizador, para packs de cualquier tamaño. El búfer
  predeterminado de C# es de 1024 bytes, y lo habitual es 1-8 KB. Un sumidero lleno detiene las lecturas del socket: los datos que no se
  leen esperan en la red, no en la memoria.

**Por qué funciona.** Tienes un solo modelo, y nada se convierte dos veces. El mismo pack puede ser abstracto en el motor y concreto en
un cliente nuevo, con los mismos bytes en la transmisión. Para dimensionar la memoria, calculas «conexiones × dos búferes». Ningún búfer
tiene el tamaño del mensaje más grande, y no escribes código de fragmentación. Un pack en un archivo o en una columna de base de datos
también tiene los mismos bytes que en la transmisión.

**Límites.** Los manejadores y las fuentes de flujo se ejecutan en los bucles de la conexión, así que una fuente debe responder rápido a
`Read`. Pasa el trabajo pesado a otro hilo. Asigna la fábrica de cada pack recibido abstracto antes de que llegue el primer pack de ese
tipo, porque la fábrica predeterminada lanza una excepción.

→ MANUAL: [Abstracto: tu código guarda los datos](MANUAL.es-ES.md#abstract---your-code-holds-the-data) ·
[Elegir + o -](MANUAL.es-ES.md#choosing--or---generated-objects-or-your-own-structures) ·
[Un búfer por dirección](MANUAL.es-ES.md#the-runtime-model-one-buffer-per-direction) ·
[Memoria en la ruta de serialización](MANUAL.es-ES.md#memory-on-the-serialization-path) ·
[Arrays](MANUAL.es-ES.md#arrays-constant-fixed-and-dynamic-length) ·
[Fuentes, sumideros y el final de un flujo](MANUAL.es-ES.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[El límite de tamaño de un conducto](MANUAL.es-ES.md#the-size-cap-of-a-conduit---sn)

</details>

<a id="r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port"></a>
### R16. Un protocolo interno de clúster y una malla de servidores en el mismo puerto

*Dónde: brokers que replican a otros brokers · nodos de clúster que intercambian gossip · servidores de chat y de juegos que usan
varios nodos.*

**Problema.** Los nodos de un mismo programa deben comunicarse entre sí. El protocolo entre pares se escribe dos veces, para el nodo que
inicia la conexión y para el nodo que la acepta, y se ejecuta en un segundo puerto. Los dos extremos de un socket abren conversaciones,
y los id de estas conversaciones colisionan.

**Hecho a mano.**

- roles artificiales «primario/réplica»,
- un segundo listener con su propia regla de firewall y su propio certificado.

**AdHoc.** Conecta dos hosts de un mismo tipo, y pon los clientes y los pares detrás de un puerto:

```csharp
/// <see cref='InJAVA'/>
struct Node : Host
{
    public class Append { long offset; [D(+4096)] string record; }
    public class Ack    { long offset; }
}

[ReceiveTimeout(30)]                                       // un par caído se detecta en 30 s; un enlace inactivo sigue vivo
interface InterNode : Connects<Node, Node>                // dos procesos Node distintos, no un nodo consigo mismo
{
    [l____________<Node.Append>]                           // el nodo que inició la conexión replica
    [____________r<Node.Ack>]                              // el nodo que aceptó la conexión confirma
    struct Replicating { }
}

interface ClientNode : Connects<Client, Node> { /* el protocolo del cliente */ }
interface NodePort   : Multiplex<(ClientNode, InterNode)> { }   // byte de Client -> ClientNode, byte de Node -> InterNode
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![Tres procesos A, B y C en un triángulo. Cada proceso es el mismo módulo generado del host Node. Los sockets InterNode conectan cada pareja de procesos. En cada socket, el extremo que inicia la conexión tiene la marca L (inició la conexión), y el extremo que acepta tiene la marca R (aceptó la conexión). A inició la conexión con B, y C la inició con A y con B. Como resultado, A es el lado izquierdo en un socket y el lado derecho en otro. En el socket A-B, Append fluye de A a B, y Ack vuelve. El espacio de id de las instancias de actor se divide en una mitad para A y una mitad para B. Esto ocurre una vez, cuando el socket se conecta, y no agrega nada a cada pack. En el lado exterior de A, su único puerto, NodePort, lee el primer byte. Un Client TypeScript llega con el byte de Client y va a ClientNode. Otro Node llega con el byte de Node y va a InterNode. En C, un RoomEvent de un cliente se distribuye en abanico al grupo de sala local de C. Tu código lo reenvía por InterNode a A y B, que tienen sus propios grupos de sala.](docs/img/readme-cluster-mesh.es-ES.svg)


**En tiempo de ejecución.**

- **Un módulo para los dos extremos.** El generador crea el código de un host, y este código envía y recibe todos los packs de
  `InterNode`. El nodo que inició la conexión es el lado izquierdo, y el nodo que la aceptó es el lado derecho. Como resultado, los
  estados, los roles RPC y las direcciones de los encabezados conservan su significado.
- **Sin colisiones de id.** Las conversaciones que abren los dos extremos de un socket nunca colisionan, y esto no agrega nada a cada
  pack.
- **Un puerto.** Un socket en el puerto empieza con un byte, el mux id del host que inicia la conexión. El byte de `Client`
  selecciona `ClientNode`, y el byte de `Node` selecciona `InterNode`. Pagas esto una vez por cada socket, nunca por cada pack.
- **Comprobación de vida y trabajo en paralelo.** El enlace no necesita ningún latido de tu código: en un enlace inactivo, el `Pulse_`
  generado asegura que el par sigue recibiendo algo. Como resultado, el `[ReceiveTimeout]` de la conexión vence solo cuando el par ha
  desaparecido. Un actor de enjambre (`MaxActiveInstances => N`) lleva hasta N transferencias a la vez en cada enlace con un par, cada
  una con su propio `[Deadline]`.

**Por qué funciona.** Escribes el protocolo entre pares una vez, y el generador lo crea una vez. Los roles vienen del lado que inició la
conexión. Los clientes y los pares comparten un listener y un certificado, y cada uno tiene su propia conexión tipada. Un nodo de chat
distribuye en abanico un evento de sala a sus miembros locales ([R18](#r18-chat-and-collaboration-rooms-presence-turn-taking)), y
después reenvía el evento a los otros nodos por `InterNode`.

**Límites.** No crees un segundo tipo de host que solo actúe como llamador: dos módulos generados para un programa usan los mismos
nombres de clase. Los grupos están en un proceso, así que tu código debe reenviar entre nodos. Si los nodos solo pueden alcanzarse
entre sí a través de un retransmisor, usa una conexión virtual de la misma forma: `VirtuallyConnects<Node, Node, Relay>`.

→ MANUAL: [Conectar dos hosts del mismo tipo](MANUAL.es-ES.md#connecting-two-hosts-of-one-type) ·
[El primer byte de un socket multiplexado](MANUAL.es-ES.md#the-first-byte-of-a-multiplexed-socket) ·
[Tiempos de espera de la conexión](MANUAL.es-ES.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[Modos de concurrencia](MANUAL.es-ES.md#concurrency-modes) · [Actores \[Grouped\]](MANUAL.es-ES.md#actors-of-many-connections-grouped)

</details>

<a id="r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing"></a>
### R17. Una capa intermedia enrutada por metadatos y que no lee la carga útil: auditoría y trazado

*Dónde: pistas de auditoría y almacenes de evidencias · trazado · enrutamiento y archivado para cada inquilino · cualquier capa que
clasifica un mensaje por sus metadatos y debe guardarlo exactamente como se envió.*

**Problema.** Cada mensaje debe ir al log de auditoría con su id de traza y su inquilino. El servicio de auditoría analiza cada mensaje
para encontrar el inquilino y lo serializa de nuevo para almacenarlo. Como resultado, los bytes almacenados no son los mismos que los
bytes que se enviaron.

**Hecho a mano.**

- un sobre de texto que el auditor analiza para cada mensaje,
- un contexto de traza copiado en cada tipo de mensaje,
- un auditor que vuelves a compilar después de cada cambio de esquema.

**AdHoc.** Tres funcionalidades trabajan juntas:

- un encabezado de pack para los metadatos,
- un trim que permite al auditor guardar la carga útil como bytes sin procesar,
- un `DateTimeDef` compacto.

Cada parte es un patrón del MANUAL, y esta receta las une.

```csharp
class Seconds50Years : DateTimeDef                         // cualquier segundo de 2000-2050 en 4 bytes
{
    public DateTime min       => new(2000, 1, 1);
    public DateTime max       => new(2050, 1, 1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
interface FromService : IfSendingFrom<Service, ServiceToAuditor> { }
interface FromAuditor : IfSendingFrom<Auditor, AuditorToInvestigator> { }

public class AuditRecord { Seconds50Years at; [ToStream<FromService>]   public Payment payment; }   // el auditor guarda bytes
public class Evidence    {                    [FromStream<FromAuditor>] public Payment payment; }   // reproducido, tipado de nuevo

interface ServiceToAuditor : Connects<Service, Auditor>
{
    class AuditMeta : HeaderFor<AuditRecord>                // metadatos, se leen antes de la carga útil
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
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![Un AuditRecord en la transmisión, mostrado como una franja. Primero está el id del pack. Después viene el encabezado AuditMeta, empaquetado en bits como trace_id de 64 bits, tenant de 32 bits y severity de 3 bits: 99 bits en 13 bytes. Después vienen la marca de tiempo de 4 bytes y un byte de bits de nulo. Al final está payment, como bytes opacos rayados en fragmentos con un prefijo de longitud que terminan con una longitud cero. Una línea discontinua después del encabezado muestra dónde se ejecuta OnReceiving, antes de que se analice la carga útil. Debajo hay tres hosts. Service contiene una tarjeta Payment tipada y envía AuditRecord. Auditor no tiene ningún tipo Payment ni analizador. Permite que tu código seleccione un estante por inquilino y pone en él los bytes rayados sin cambios. Los mismos bytes van como Evidence, FromStream, a Investigator. Su analizador generado los convierte de nuevo en una tarjeta Payment tipada. Una llave une las dos tarjetas: los mismos bytes, el mismo Payment, una evidencia idéntica byte a byte.](docs/img/readme-audit-headers.es-ES.svg)


**En tiempo de ejecución.**

- **Metadatos fuera del pack.** Los campos de encabezado están en la conexión, y `send` toma sus valores antes del argumento de la
  conexión. Como resultado, los packs no llevan campos de traza, y un mismo objeto pack puede salir con metadatos distintos.
- **Se leen primero.** La transmisión lleva el id del pack, después los bits del encabezado (64 + 32 + 3 = 99 bits, redondeados hacia arriba a
  13 bytes) y después la carga útil. El hook `OnReceiving` del auditor se ejecuta antes de que se analice la carga útil, y tu código lee
  allí el inquilino y el id de traza.
- **Se guarda como bytes.** Cuando el pago es lo siguiente en la transmisión, tu código devuelve un sumidero: el archivo o la fila de
  ese inquilino. La biblioteca de tiempo de ejecución escribe los bytes en el sumidero a medida que llegan, y el entramado de fragmentos
  marca el final sin análisis.
- **Se reproduce como bytes.** Para `Evidence`, el auditor proporciona los bytes almacenados, y el investigador crea un `Payment` tipado
  a partir de ellos. Este `Payment` es exactamente lo que envió el servicio.

**Por qué funciona.** Cada pack auditado lleva la traza y el inquilino, y los tipos de pack no cambian. Los bits del encabezado cuestan
exactamente su ancho. La capa de auditoría no conoce el esquema y guarda los bytes tal como son: ninguna codificación nueva puede
cambiar la evidencia. El código generado del auditor no contiene ningún tipo `Payment`. Cuando `Payment` recibe campos nuevos, no
cambias el auditor ni lo vuelves a compilar. Los bytes que ya están almacenados conservan su disposición antigua.

**Límites.**

- Un campo de encabezado es un valor primitivo de tamaño fijo. No puede ser anulable, pero puede tener `[MinMax]`. El nombre de un campo
  de encabezado debe ser único en todos los encabezados.
- Los objetos de encabezado recibidos son vistas sobre el búfer de recepción. Copia los valores que necesitas.
- El auditor debe recibir `AuditRecord.payment` sin procesar en cada tramo que lo trae (una forma de transmisión para cada host y
  dirección).
- Los bytes almacenados solo se decodifican con la disposición que se usó para escribirlos. No cambies `Payment` mientras sus datos
  archivados deban seguir legibles.

→ MANUAL: [Encabezados de pack](MANUAL.es-ES.md#pack-headers-headerfor) ·
[Qué produce el generador para los encabezados](MANUAL.es-ES.md#what-the-generator-produces-for-headers) ·
[Los encabezados en la transmisión](MANUAL.es-ES.md#headers-on-the-wire) · [Reglas para los campos de los encabezados](MANUAL.es-ES.md#rules-for-header-fields-and-names) ·
[Los tres trims](MANUAL.es-ES.md#the-three-trims-and-who-holds-what) · [Almacenar y reproducir](MANUAL.es-ES.md#store-and-replay-with-trims) ·
[Una forma de transmisión por host y dirección](MANUAL.es-ES.md#one-wire-form-per-host-and-direction) ·
[DateTimeDef](MANUAL.es-ES.md#datetimedef-a-moment-within-a-declared-range) · [Trampas de los trims](MANUAL.es-ES.md#trim-pitfalls)

</details>

<a id="r18-chat-and-collaboration-rooms-presence-turn-taking"></a>
### R18. Chat y colaboración: salas, presencia, turnos

*Dónde: salas de chat y servicios de soporte · editores colaborativos con un paso de revisión · salas de espera multijugador ·
cualquier aplicación donde las personas se unen a espacios compartidos y se turnan.*

**Problema.** La aplicación necesita salas, presencia, indicadores de escritura y ediciones de los dos lados. También necesita un paso
de revisión en el que nadie puede editar. Después de una desconexión, los usuarios siguen en línea como fantasmas, y en una reconexión
los mensajes se pierden o se duplican.

**Hecho a mano.**

- conjuntos de miembros con limpieza en una desconexión,
- limpiadores de presencia,
- confirmaciones y eliminación de duplicados,
- comprobaciones «¿está en revisión?» en cada manejador.

**AdHoc.** Las salas son un actor agrupado con una concesión, los turnos son una máquina de estados y los mensajes van por un tramo
garantizado:

```csharp
[Resumable(10 * 60)]                                       // un miembro caído queda suspendido 10 minutos, no se elimina
interface Talk : Connects<Member, Hub>
{
    // se omite el inicio de sesión (estados de la propia conexión, cuyo manejador llama a identify o reclaim)
    [Idle(60)]                                             // presencia: un miembro en silencio durante 60 s se libera
    [Grouped]                                              // el hub reúne en salas a los miembros de todas las conexiones
    interface Room : Actor
    {
        int Actor.MaxActiveInstances => 8;                 // hasta 8 salas abiertas por miembro

        [L____________<Inside, Member.Join>]
        struct Start { }

        [l____________<(Member.Say, Member.Typing, Member.Here)>]   // los packs del miembro renuevan la concesión
        [____________r<(Hub.Said, Hub.Presence)>]                   // los envíos del hub no
        [L____________<End, Member.Leave>]
        struct Inside { }
    }

    interface Edit : Actor                                 // turnos
    {
        int Actor.MaxActiveInstances => 5;

        [_____lr_____<(TextInsert, TextDelete, CursorMove)>]   // los dos lados editan
        [L____________<Reviewing, Member.FinalizeDoc>]         // solo el miembro finaliza
        struct Editing { }

        [____________R<Editing, (Hub.Approved, Hub.NeedsChanges)>]   // solo el hub decide
        struct Reviewing { }
    }

    interface FromMember : Resumable<Member, Member.Say> { }       // los mensajes llegan una vez, en orden; Typing no va al diario
}
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![A la izquierda, Hub. Connection.Groups enumera las salas #general y #design. Cada sala es una cadena de instancias de miembros, enlazadas por prev y next, con el bloqueo propio del grupo en su cabeza. Un Said en la cabeza de #general se distribuye en abanico en una copia en cola para cada miembro. Un envío solo pone el pack en una cola, así que un miembro lento no fija la velocidad de los demás. Las instancias del miembro M3 salen de las dos salas y van a una nota. La nota dice que una instancia sale de su sala por sí misma cuando termina. Termina mediante Leave en su máquina de estados, o mediante Idle(60) después de 60 s sin Say, Typing ni Here. También termina cuando termina su sesión, después de la espera en suspensión que sigue a un socket perdido. La nota también dice: Release, sin fantasmas, sin limpiador. A la derecha: la máquina de estados Edit. El miembro lidera Editing. Editing permanece con TextInsert, TextDelete y CursorMove de los dos lados y pasa a Reviewing con FinalizeDoc. El hub lidera Reviewing, que vuelve con Approved o NeedsChanges. Un TextInsert tachado en Reviewing se rechaza antes de salir, con DISCARDED_BYSTATE. Franja inferior: Say es un tramo garantizado, entregado una vez y en orden a través de un socket perdido. Typing no va al diario. Con Resumable(10 * 60), si cae el socket de un miembro identificado, el miembro queda suspendido y conserva sus salas.](docs/img/readme-chat-rooms.es-ES.svg)


**En tiempo de ejecución.**

- **Salas entre conexiones.** El manejador de `Join` pone la instancia en el grupo de su sala (O(1), sin asignación de memoria).
  `Connection.Groups` enumera las salas. Un recorrido por una sala pone un `Said` en la cola de cada miembro. Un envío solo pone el pack
  en una cola, así que un miembro lento no fija la velocidad de los demás.
- **La presencia es una concesión.** El hub retiene la concesión `[Idle(60)]`, porque el miembro lidera `Inside`. Solo los packs del
  miembro renuevan la concesión, así que los envíos del hub nunca mantienen vivo a un miembro que ha desaparecido.
- **Sin fantasmas.** Una instancia sale de su grupo por sí misma cuando termina: después de `Leave`, después de `[Idle]` o cuando se
  cierra su conexión. Si cae el socket de un miembro identificado, el miembro queda suspendido y conserva sus salas. Si el miembro no
  vuelve en 10 minutos, su sesión termina, y sus instancias salen de todas las salas.
- **Los turnos se imponen.** En `Reviewing`, el código generado rechaza un `TextInsert` antes de que salga (`DISCARDED_BYSTATE`).
  Después de que el inicio de sesión identifica al miembro, cada `Say` llega una vez y en orden, incluso a través de sockets perdidos.
  Los indicadores de escritura no van al diario.

**Por qué funciona.** La pertenencia y la presencia son hechos del ciclo de vida que la biblioteca de tiempo de ejecución ya conoce. Como
resultado, no necesitas ninguna tabla de pertenencia junto a los actores, ningún limpiador ni ninguna limpieza en una desconexión. Las
reglas de revisión están en la descripción, y los dos lados las imponen. Tú seleccionas la fiabilidad para cada pack.

**Límites.** Los grupos están en un proceso, así que un chat que usa varios nodos debe reenviar entre ellos
([R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port)). Una transición siempre pertenece a un lado:
`_____lr_____` da a los dos lados solo packs de permanencia. `SwapHosts` copia solo los estados propios de una conexión, no sus actores
con nombre. Si un bot hace el papel del miembro, el bot declara `Room` y `Edit` en su propia conexión.

→ MANUAL: [Ejemplos prácticos de máquinas de estados](MANUAL.es-ES.md#worked-state-machine-examples) ·
[Actores \[Grouped\]](MANUAL.es-ES.md#actors-of-many-connections-grouped) ·
[Deadline e Idle](MANUAL.es-ES.md#per-instance-timers-deadline-and-idle) ·
[Cómo termina una instancia de actor](MANUAL.es-ES.md#how-an-actor-instance-ends) ·
[Conservar una sesión tras perder la conexión](MANUAL.es-ES.md#keeping-a-session-across-a-lost-connection) ·
[Declarar un tramo garantizado](MANUAL.es-ES.md#declaring-a-guaranteed-leg) ·
[Componer conexiones y SwapHosts](MANUAL.es-ES.md#composing-connections-and-swaphosts)

</details>

<a id="r19-live-video-and-audio-that-stop-for-an-urgent-command"></a>
### R19. Video y audio en vivo que se detienen ante un comando urgente

*Dónde: drones y robots que envían video en flujo a un operador · intercomunicadores y cámaras de campo · cualquier emisión multimedia
sin fin que comparte un enlace con comandos y alertas.*

**Problema.** Un dron envía video en flujo a su operador por un enlace. El mismo enlace debe llevar las alertas del dron (batería baja,
un obstáculo) en el momento en que ocurren y los comandos del operador (aterrizar, volver a casa) de inmediato. Pero un flujo sin fin
bloquea todos los datos que vienen detrás, así que los equipos abren un segundo canal para el control y mantienen sincronizados los dos
canales.

**Hecho a mano.**

- una capa de entramado que corta el video en fragmentos,
- un sistema de prioridades que pone los mensajes de control entre los fragmentos,
- el reensamblado en el otro lado,
- o un socket de control separado con su propia lógica de reconexión.

**AdHoc.** La emisión es una secuencia de segmentos `Stream`. Un segmento termina cuando tu fuente le indica que termine:

```csharp
/// <see cref="InCS"/>
struct Drone : Host
{
    [S(64_000_000)] public class VideoSegment : Stream { }  // un segmento de la emisión sin fin, 64 MB como máximo

    public class Alert                                       // urgente: sale entre dos segmentos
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
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![Una línea de tiempo de una conexión, con el tiempo de izquierda a derecha, entre un Drone (C#) a la izquierda y un Operator (TypeScript) a la derecha. Carril superior, de Drone a Operator, un pack cada vez: packs VideoSegment, mostrados como series de celdas de fragmento. Un terminador cero cierra cada serie. Durante el segundo segmento, send(Alert) pone el Alert en la cola. El siguiente Read devuelve 0, así que el segmento termina antes de tiempo con un terminador naranja. Aproximadamente un búfer de socket después, sale el Alert naranja. Después un nuevo VideoSegment continúa la emisión. Carril inferior, de Operator a Drone, en su propio bucle: packs Command y un Land urgente naranja pasan mientras un segmento todavía va en la otra dirección. Notas: un segmento es un pack Stream con nombre con [S(64_000_000)]. Está fragmentado, su longitud no se conoce al inicio y puede terminar en cualquier byte. La emisión no tiene fin: un segmento sigue a otro. Los cortes están donde el decodificador puede continuar (un fotograma o un grupo de fotogramas). La memoria se mantiene en dos búferes de socket para cada conexión, para un vuelo de cualquier duración.](docs/img/readme-media-pause.es-ES.svg)


**En tiempo de ejecución.**

- **Una emisión sin fin en segmentos de tamaño limitado.** `VideoSegment` es un pack `Stream` con nombre. Está fragmentado, su longitud
  no se conoce al inicio, y un segmento ocupa como máximo 64 MB. Un segmento sigue a otro durante todo el vuelo. Cada segmento pasa por
  el mismo búfer de socket, y ningún segmento se guarda nunca entero en memoria.
- **Parada en cualquier byte.** Un `Stream` termina cuando su fuente le indica que termine. El siguiente `Read` devuelve 0, la biblioteca
  de tiempo de ejecución escribe el terminador de dos bytes, y el receptor conserva todos los bytes del segmento. El transmisor escribe
  un pack cada vez, así que el pack que está en la cola detrás del segmento (el `Alert`) sale a continuación. Sale en aproximadamente un
  búfer de socket de bytes, y después el siguiente `VideoSegment` continúa la emisión.
- **Los comandos nunca esperan al video.** La dirección de recepción y la dirección de envío se ejecutan en bucles separados. `Land` va
  del operador al dron, en la otra dirección, así que nunca espera en una cola detrás de un segmento.
- **El receptor recibe elementos completos.** Cada segmento fluye a tu propio sumidero (un decodificador, una grabadora) y se cierra con
  un final de flujo normal. Cada `Alert` llega como un pack tipado entre dos segmentos, en el orden en que el dron lo envió.

**Por qué funciona.** El video, las alertas y los comandos comparten una conexión, una sesión y una máquina de estados. No necesitas un
segundo socket, ni una capa de prioridades, ni código de reensamblado. Para un vuelo de cualquier duración, la conexión mantiene dos
búferes de socket.

**Límites.**

- Un segmento no se pausa para continuar después como el mismo pack: termina, y la emisión continúa en el siguiente segmento. Por esta
  razón, corta los segmentos donde tu decodificador puede empezar de nuevo: en un fotograma o en un grupo de fotogramas.
- Una fuente no debe esperar al codificador, porque un `Read` que espera detiene toda la dirección de envío. Cuando no hay datos listos,
  termina el segmento.
- Garantiza las alertas y los comandos, no el video. El lado que envía copia cada pack garantizado en su diario.

→ MANUAL: [Pausar un flujo sin fin para packs urgentes](MANUAL.es-ES.md#pausing-an-endless-stream-for-urgent-packs) ·
[Entramado de Stream](MANUAL.es-ES.md#stream-framing---chunked-and-interruptible) ·
[Un conducto en tiempo de ejecución](MANUAL.es-ES.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[Packs de conducto con nombre](MANUAL.es-ES.md#named-conduit-packs) ·
[Hilos: el bucle de recepción y el bucle de envío](MANUAL.es-ES.md#threads-the-receive-loop-and-the-transmit-loop)

</details>

<a id="r20-one-pack-many-recipients-no-copies"></a>
### R20. Un pack, muchos destinatarios, ninguna copia

*Dónde: un evento para cada suscriptor · una configuración para cada dispositivo de un modelo · un tic del juego para cada jugador ·
cualquier mensaje que tu host crea una vez y envía a muchos pares.*

**Problema.** El mismo mensaje va a cientos de pares. Puedes serializarlo una vez en un array de bytes y copiar ese array en cada
socket, pero esto cuesta memoria para cada destinatario. Puedes serializarlo a mano para cada destinatario, pero esto duplica trabajo y
código.

**Hecho a mano.**

- un búfer que se codifica de antemano y tiene un contador de referencias,
- o una copia para cada par.

**AdHoc.** Crea un objeto pack y envíalo en cada conexión:

```java
Tick tick = new Tick();                                    // un objeto, llenado una vez
for( Watch w = WATCHERS.head; w != null; w = w.next )      // un actor [Grouped] reúne a los suscriptores de todas las conexiones
    Watch.State.Live.ONE.transmitter.send( tick, w.connection, w );
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![Tu código llena un objeto Tick una vez y lo envía en cada conexión de suscriptor. Cada una de las cuatro conexiones contiene solo una referencia a ese único objeto, en una ranura de su cola de envío. Unas líneas amarillas discontinuas vuelven al objeto. El transmisor de cada conexión escribe el objeto en su propio búfer de envío con su propio cursor. Cada cursor está en un punto distinto. Los bytes siguen hacia Viewer 1 a Viewer 4. El objeto nunca se copia. Notas: send pone una referencia en una cola y todavía no serializa nada. No cambies el objeto hasta que cada conexión llegue a OnSerialized. Un Value Pack es un número, así que cada ranura de la cola recibe su propia copia.](docs/img/readme-fanout-one-object.es-ES.svg)


**En tiempo de ejecución.**

- **En cola por referencia.** `send` pone una referencia al pack en la cola de cada conexión y retorna. En ese momento no se serializa
  ni se copia nada.
- **Leído N veces, nunca copiado.** Cuando un socket tiene espacio, su transmisor escribe el pack directamente desde el objeto en su
  propio búfer de envío, con su propio cursor. Un objeto sirve a cualquier número de conexiones.
- **Los pares lentos no frenan a los demás.** Cada conexión vacía su propia cola a su propia velocidad. Un recorrido por los suscriptores
  solo pone packs en colas.

**Por qué funciona.** La memoria para cada destinatario es una ranura de cola, no una copia del mensaje. El código es un bucle de `send`.

**Límites.**

- El objeto está compartido hasta que la última conexión lo escribe. No cambies ni vuelvas a usar el objeto antes de que cada conexión
  llegue al evento `OnSerialized` del pack. Crea un objeto nuevo para cada evento.
- Un pack con getters que leen un cursor de base de datos solo se puede leer una vez y no se puede compartir. Lo mismo ocurre con un pack
  con un campo `Stream`.
- Un Value Pack es un número: cada cola recibe su propia copia, y esto no cuesta nada.

→ MANUAL: [Distribución en abanico de un pack tipado](MANUAL.es-ES.md#fan-out-of-a-typed-pack-one-object-many-queues) ·
[Envío: el transporte extrae los bytes](MANUAL.es-ES.md#sending-the-transport-pulls-the-bytes) ·
[Actores de muchas conexiones: Grouped](MANUAL.es-ES.md#actors-of-many-connections-grouped)

</details>

<a id="r21-receive-store-and-broadcast-in-one-pass"></a>
### R21. Recibir, almacenar y difundir en una sola pasada

*Dónde: un backend de monitorización que registra eventos y los muestra en vivo · un hub de datos de mercado · un servidor de chat que
almacena y entrega mensajes · cualquier host retransmisor que guarda lo que recibe y lo reenvía.*

**Problema.** Un host recibe eventos de fuentes, escribe cada evento en su base de datos y lo envía a los suscriptores en vivo. Una
implementación simple decodifica el evento en un objeto y copia los valores en el comando de base de datos. Después codifica el objeto
de nuevo, una vez para cada suscriptor.

**Hecho a mano.**

- un decodificador,
- una capa de mapeo a la base de datos,
- un codificador,
- una cola de distribución en abanico con su propia gestión de memoria.

**AdHoc.** La biblioteca de tiempo de ejecución captura los bytes de un pack entrante mientras lo decodifica, y todos los suscriptores
reciben esta única captura. En este ejemplo, un hub de datos de mercado almacena las operaciones de una bolsa y las reenvía a los
operadores bursátiles (C#):

```csharp
_Allocator.DEFAULT.new_Exchange_Trade = receiver =>
{
    Feed.ONE.PrepareBroadcastIfAnySubscriber(receiver, Trade.__id_);   // capturar solo mientras alguien está suscrito
    return pool.Acquire();                                             // un pack abstracto: sus setters llenan el comando de la BD
};

// cuando el pack ha llegado
try     { insert.ExecuteNonQuery(); }                     // los valores ya están en los parámetros del comando
catch( Exception e ) { Console.WriteLine(e.Message); }
finally { Feed.ONE.Broadcast(conn.receiver); }            // una captura, en la cola de cada suscriptor
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![Un Source envía packs por un tramo garantizado al host Hub. El decodificador hace una pasada sobre el búfer de recepción. Llama a tus setters, que ponen los valores directamente en los parámetros del comando de base de datos. La inserción se ejecuta en OnReceived. El decodificador también captura los bytes que lee, una vez, en un BytesCopy.InMemory de un pool. Esta captura contiene el cuerpo del pack y tiene tres referencias. Después de la inserción, Broadcast(receiver) pone la única captura en la cola de cada suscriptor. El transmisor de cada suscriptor la copia con su propio cursor a Subscriber 1, 2 y 3. La cola de Subscriber 4 está llena, así que Subscriber 4 pierde este evento pero sigue suscrito, y nadie espera. Si no hay ningún suscriptor, no hay captura. El pack nunca se codifica de nuevo. Una línea de tiempo debajo muestra los pasos: el pack llega, decodificación y captura, inserción en OnReceived, Broadcast, cada suscriptor envía. El último suscriptor devuelve la captura al pool. Almacenar y después reenviar.](docs/img/readme-store-broadcast.es-ES.svg)


**En tiempo de ejecución.**

- **Una pasada sobre los bytes.** El pack es [sin implementación](#packs-without-implementation-straight-into-your-own-structures).
  El decodificador llama a setters que escriben directamente en los parámetros del comando de base de datos. También copia en la captura
  cada parte del búfer de recepción que lee. No hay objeto, ni capa de mapeo, ni segunda decodificación.
- **Nunca se codifica de nuevo.** `Broadcast` da los bytes capturados a la cola de cada suscriptor. Cada transmisor los copia en su
  propio búfer de envío, con su propio cursor.
- **Nada se gasta cuando nadie escucha.** Si no hay ningún suscriptor, la biblioteca de tiempo de ejecución no hace ninguna captura.
- **Un suscriptor lento pierde un evento, y nadie espera.** Una difusión nunca bloquea. Si la cola de un suscriptor está llena, el
  suscriptor no recibe ese evento, pero sigue suscrito. La fuente y los demás suscriptores continúan. Haz que el tramo *hacia* el host
  sea un tramo garantizado, para que el almacén nunca pierda nada.

**Por qué funciona.** El host decodifica una vez hacia el almacén y nunca codifica de nuevo. Cada suscriptor cuesta una copia de bytes
en un búfer de socket.

**Límites.**

- Los suscriptores reciben un pack solo después de que llega por completo y el host lo almacena: almacenar y después reenviar.
- La captura contiene todo el cuerpo del pack en un array de un pool, hasta que el suscriptor más lento lo envía.
- La conexión de los suscriptores debe llevar el mismo pack (se permiten sus propios encabezados).
- Llama a `Broadcast` en `finally`: también vacía la ranura de captura.
- Los packs con campos `Stream` o con cadenas de transformación no se capturan. Para distribuir en abanico un Value Pack, usa un bucle de
  envíos.

→ MANUAL: [Difusión de un pack recibido](MANUAL.es-ES.md#broadcast-of-a-received-pack-the-bytes-captured-once) ·
[Un pack a muchas conexiones](MANUAL.es-ES.md#one-pack-to-many-connections) ·
[Modificadores de implementación](MANUAL.es-ES.md#implementation-modifiers-who-holds-the-data) ·
[Declarar un tramo garantizado](MANUAL.es-ES.md#declaring-a-guaranteed-leg)

</details>

<a id="r22-serial-links-that-recover-after-a-damaged-byte"></a>
### R22. Enlaces serie que se recuperan tras un byte dañado

*Dónde: enlaces UART y RS-485 con controladores y sensores · módems de radio · cualquier flujo de bytes sin entramado propio.*

**Problema.** Una línea serie entrega bytes, no mensajes. Una interferencia en la línea cambia un byte, o un desbordamiento del búfer
descarta uno. Entonces un protocolo sin marcadores pierde su posición: todos los datos después del fallo son basura hasta que alguien
restablezca el enlace.

**Hecho a mano.**

- un byte de inicio y relleno de bytes,
- un CRC y una máquina de estados para la resincronización,
- un decodificador que no debe actuar sobre un mensaje antes de que llegue su CRC.

**AdHoc.** Dos clases de la biblioteca de tiempo de ejecución van entre la conexión generada y el puerto:

```csharp
var rx = new AdHoc.Connection.Receiver.Framing(connection.receiver);        // delante del receptor generado
var tx = new AdHoc.Connection.Transmitter.Framing(connection.transmitter);  // detrás del transmisor generado

int n = port.Read(inBuffer, 0, inBuffer.Length);  if (0 < n) rx.Write(inBuffer, 0, n);
int m = tx.Read(outBuffer, 0, outBuffer.Length);  if (0 < m) port.Write(outBuffer, 0, m);
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

![Una línea serie que se recupera tras un byte dañado. Arriba: una trama por cada pack. Tiene la marca FF y después bloques COBS. Cada bloque empieza con un código c. Los bloques llevan el id del pack, los campos como en cualquier conexión y un CRC-32C de 4 bytes. Después de la marca no aparece ningún byte 0xFF. Una trama tiene como máximo 6 bytes más que su pack, más un máximo de 3 bytes por cada 254 bytes. En el centro: en la línea están las tramas Status, Command, Status y Alarm, y cada una empieza con FF. Un rayo daña un byte de Command: CRC_ERROR, descartado. El receptor salta al siguiente FF, así que el siguiente Status llega intacto: CRC ok, despachado. Abajo: la ruta de recepción pasa por los bytes UART, Receiver.Framing, el receptor generado, una compuerta de CRC y OnReceived. La codificación COBS se quita en el lugar, y los campos se decodifican uno a uno mientras llegan los bytes. Los manejadores se ejecutan solo cuando el CRC coincide. La ruta de envío pasa por send(pack), el transmisor generado, Transmitter.Framing y los bytes UART. La marca de trama, los códigos COBS y el CRC se escriben en el lugar, en el mismo búfer. Todas las bibliotecas de tiempo de ejecución excepto la de TypeScript tienen este entramado. La descripción, los actores y los packs son los mismos que en TCP.](docs/img/readme-serial-framing.es-ES.svg)


**En tiempo de ejecución.**

- **Una trama por cada pack.** Una trama tiene la marca `0xFF`, los bytes del pack y un CRC-32C de 4 bytes. La codificación COBS quita
  cada `0xFF` de los bytes de la trama. Una trama tiene como máximo 6 bytes más que su pack, más un máximo de 3 bytes por cada 254
  bytes.
- **Se decodifica mientras llega, se despacha solo si está intacto.** La biblioteca de tiempo de ejecución decodifica el pack campo a
  campo mientras llegan sus bytes, pero sus manejadores `OnReceived` se ejecutan solo después de que el CRC coincida. Como resultado,
  un pack roto nunca llega a tu código.
- **Recuperación en la siguiente marca.** Una trama dañada pierde solo su pack. El receptor descarta la trama, salta al siguiente `0xFF`
  y recibe el siguiente pack de forma normal. Los errores (`CRC_ERROR`, `BYTES_DISTORTION`) van a un manejador que puedes reemplazar.
- **Nada más cambia.** La descripción, los actores, los estados y los packs son los mismos que el host usa sobre TCP. Solo son
  diferentes los bytes en la línea. El entramado opera en el lugar, en los mismos búferes.

**Por qué funciona.** Un enlace serie obtiene el mismo protocolo, el mismo código generado y la misma máquina de estados que un enlace
TCP. El entramado, el CRC y la resincronización son unas pocas líneas de cableado, no un proyecto.

**Límites.** No disponible en TypeScript: los hosts TypeScript se ejecutan donde TCP o WebSocket transportan los bytes. El CRC encuentra
el daño, pero no lo repara. Un pack descartado se pierde si no está en un tramo garantizado. Cada pack paga por su trama: una marca,
cuatro bytes de CRC y los códigos COBS.

→ MANUAL: [Enlaces serie y recuperación rápida: Framing](MANUAL.es-ES.md#serial-links-and-fast-recovery-framing) ·
[La conexión en tiempo de ejecución](MANUAL.es-ES.md#the-connection-at-runtime) ·
[Declarar un tramo garantizado](MANUAL.es-ES.md#declaring-a-guaranteed-leg)

</details>

<a id="r23-roles-and-rights-who-may-use-what-on-one-host"></a>
### R23. Roles y permisos: quién puede usar qué en un host

*Dónde: consolas del personal · herramientas de administración · niveles gratuito y de pago de una aplicación cliente · cualquier lugar
donde los permisos cambian mientras la conexión está abierta.*

**Problema.** Un lector, un editor y un administrador usan una misma consola. Los estados de una conexión deciden *cuándo* puede ir un
pack, pero no *quién* puede enviarlo.

**Hecho a mano.**

- una tabla de permisos y una consulta en cada manejador,
- una comprobación en el lado que envía que deja de coincidir con la comprobación en el lado que recibe,
- una biblioteca que extiende la tuya y necesita un rol más.

**AdHoc.** Los roles son una enumeración en la descripción, y escribes los permisos donde están los packs. El generador hace el resto:

```csharp
[Role] enum Staff
{
    [Can<@Catalog>]                 Viewer,
    [Can<(SetPrice, Catalog.Item)>] Editor  = Viewer,           // superior a Viewer
    [Can<Finance>]                  Auditor = Viewer - Editor,  // nunca junto con Editor
                                    Admin   = Editor + Auditor,
                                    Writers = Editor | Admin,   // un conjunto con nombre
}

[Role(Staff.Admin)] (L____________, Done) wipe(Wipe req);       // un método RPC que solo Admin puede llamar
```

```csharp
connection.roles_Staff = Desk.Staff.Editor;   // después del inicio de sesión; hasta entonces se rechaza todo lo que está bajo una regla
```

<details>
<summary>Cómo se ejecuta, por qué funciona, límites</summary>

**En tiempo de ejecución.**

- **Permisos desde los dos lados.** `[Can<…>]` en un rol acepta cualquier expresión de Pack Set: un pack, un ámbito, un filtro de
  etiquetas o `X<…>` para quitar un permiso. `[Role(…)]` va en un pack, un Pack Set, un actor o un método RPC. Un rol tiene todos los
  permisos de sus roles inferiores.
- **Se comprueba pronto, casi sin costo.** Un pack recibido se comprueba inmediatamente después de leer su id, antes de analizarlo y
  antes de asignar memoria para él. Un pack que se va a enviar se comprueba antes de entrar en la cola. En un actor, la comprobación
  ocurre antes de que el actor maneje nada. Cada comprobación es un AND con una constante. Un pack que ninguna regla nombra no tiene
  comprobación.
- **Cada rechazo se informa.** Va al manejador de fallos del transporte (en C, con el pack, su id y los roles). Si los roles no
  permiten un pack recibido, la conexión se restablece inmediatamente. Si los roles no permiten un envío, el envío no ocurre y `send`
  devuelve false. El formato de transmisión no cambia: los permisos nunca se envían.
- **AdHocAgent escribe la matriz por ti.** En las tablas de numeración, debajo de los packs, AdHocAgent escribe quién puede usar qué:
  `●` concedido, `↑` por jerarquía, `✎` cambiado por un modificador, `A ⨯ B` nunca juntos.
- **Valores predeterminados, no reglas fijas.** Cada comprobación es un bloque generado en un punto de inyección del host. Puedes
  agregar una condición o cambiar la reacción, y la fusión inteligente conserva tu cambio.
- **Las bibliotecas siguen siendo bibliotecas.** Una descripción que extiende otra descripción puede agregar roles, conceder y quitar
  permisos y reemplazar la regla de un pack. Para ello usa `[Modify<Staff>] enum` y `[Role(…)] class M : Modify<Pack>`. Gana la capa
  superior. Si dos descripciones hermanas editan el mismo permiso, la ejecución se detiene.

**Por qué funciona.** Declaras los permisos una vez, junto a los packs. Los dos extremos los comprueban de la misma forma en todos los
lenguajes, con el costo de un AND.

**Límites.** Una familia tiene hasta 64 roles. Los roles no son autenticación: tu inicio de sesión todavía debe averiguar quién es el
par. El código de un pack rechazado sigue en el host. Si un cliente no debe tener este código en absoluto, haz del cliente un host
diferente ([R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages)). La comprobación ve el id del pack, no sus campos,
así que pon una regla sobre el contenido en el manejador.

→ MANUAL: [Roles y permisos](MANUAL.es-ES.md#roles-and-rights) · [Pack Sets](MANUAL.es-ES.md#pack-sets) ·
[Puntos de inyección](MANUAL.es-ES.md#injection-points) · [Reutilizar descripciones](MANUAL.es-ES.md#reusing-descriptions)

</details>

<a id="r24-one-server-reached-through-cloudflare-and-directly"></a>
### R24. Un servidor, accesible a través de Cloudflare y directamente

**Problema.** Quieres que los navegadores lleguen a través de una CDN, por su TLS, sus direcciones y su protección. Quieres que tus
propios hosts y teléfonos entren directamente, porque una CDN agrega un salto y la línea hasta ella puede ser mala. Normalmente, esto
necesita dos puertos, dos configuraciones y un proxy TLS delante.

**Hecho a mano.**

- nginx, que termina TLS en la ruta directa, mientras la aplicación que está detrás escucha sin TLS,
- un segundo listener para los datos que llegan de la CDN.

Los datos están en claro en cada punto de la ruta donde termina TLS.

**AdHoc.** Un puerto sirve las dos rutas. Para cada conexión, la dirección de la que llega decide si se usa TLS, y Noise se ejecuta
dentro en las dos rutas:

```java
final Chain tls = new Chain( ).tlsServer( certificateChainPem, keyPem );
server.chooseChain = address -> cloudflare( address ) ? null : tls; // Cloudflare terminó TLS por sí mismo; todos los demás reciben el nuestro
                                                                    // el [Noise] de la conexión se ejecuta dentro en las dos rutas
```

```java
client.connect( URI.create( "wss://cf.example.com/" ), 5000, onConnected );          // a través de Cloudflare
client.connect( URI.create( "wss://direct.example.com:8443/" ), 5000, onConnected ); // directamente
```

<details>
<summary>Cómo se ejecuta y sus límites</summary>

**En tiempo de ejecución.** El servidor selecciona la cadena antes de leer un byte. Una conexión sin TLS no paga nada por TLS, y un
host que no usa TLS no carga la biblioteca criptográfica. Cloudflare transporta bytes cifrados y no tiene ninguna clave. Una sesión
`[Resumable]` continúa por la ruta del siguiente socket, a través de Cloudflare o directamente. Esto es igual en todos los lenguajes.

**Límites.**

- El servidor hace la elección una vez, cuando se abre la conexión, porque TLS 1.3 no se puede desactivar a mitad de una conexión.
- Una dirección de la lista de Cloudflare solo muestra que la conexión llegó a través de Cloudflare, y estas direcciones sirven a todos
  los clientes de Cloudflare. Por esta razón, ahí te protege Noise, no la lista.
- El servidor ve la dirección de Cloudflare, no la dirección del visitante.
- Debes mantener tú mismo la lista de direcciones.
- Solo WebSocket puede pasar a través de Cloudflare.

→ MANUAL: [A través de Cloudflare y directamente](MANUAL.es-ES.md#through-cloudflare-and-directly) · [Elegir una configuración](MANUAL.es-ES.md#choosing-a-configuration)

</details>

<a id="capabilities"></a>
## Funcionalidades

Cada funcionalidad es unas pocas declaraciones en la descripción, o una propiedad de la biblioteca de tiempo de ejecución sobre la que
se ejecuta el código generado. Cada tarjeta explica qué te da la funcionalidad y tiene vínculos a más información:

- las secciones anteriores que muestran la funcionalidad,
- las [soluciones listas para usar](#ready-solutions) que la usan,
- el capítulo de [MANUAL.md](MANUAL.es-ES.md) que la explica por completo.

![Dónde actúa cada funcionalidad. La imagen es una escalera de peldaños: canalización, proyecto, host, conexión, actor-estado-rama, pack, campo, bytes de transmisión, tiempo de ejecución. Las fichas numeradas de las funcionalidades están junto al peldaño sobre el que actúan. Canalización: 1 Una descripción, 18 Informe de impacto, 20 AdHocAgent, 21 Despliegue, 22 AdHoc Observer. Proyecto: 16 Identidad, 19 Reutilización, 5 Composición y Pack Sets. Host: 6 Hosts, 17 Evolución, 15 Multiplexación. Conexión: 8 Sesiones y UDP, 14 Conexiones virtuales, 12 Cadenas de transformación. Actor-estado-rama: 7 Conversaciones. Pack: 3 Datos, 13 Trims. Campo: 4 Bytes diseñados, 11 Flujos. Bytes de transmisión: 10 Enlaces serie (una trama y un CRC por cada pack, también en la conexión). Al lado, una nota dice que cada declaración de arriba termina aquí: un id del pack y después campos conocidos por su posición. Tiempo de ejecución, dos búferes por cada conexión: 2 Motor de tiempo de ejecución, 9 Distribución en abanico y difusión (un pack, muchas conexiones). Los colores agrupan las fichas: describir y generar, datos y bytes, conversación y transferencia, tiempo de ejecución.](docs/img/readme-capability-map.es-ES.svg)

| # | Funcionalidad | Qué te da |
|:--|:--|:--|
| 1 | [Una descripción](#one-description-the-whole-system-in-c) | todo el sistema en C#, y el código de cada host en cada uno de sus lenguajes |
| 2 | [El motor de tiempo de ejecución](#the-runtime-engine-bytes-pulled-through-two-buffers) | dos búferes fijos por cada conexión, bytes que extrae el socket, sin bloqueos en una dirección |
| 3 | [Datos](#data-packs-types-constants-your-own-metadata) | tipos para datos reales, cada uno con un máximo declarado, y constantes y metadatos que nunca se envían |
| 4 | [Bytes diseñados](#designed-bytes-encodings-that-follow-your-declarations) | los rangos, las distribuciones y las enumeraciones se convierten en el menor número de bits, y un pack pequeño se convierte en un entero |
| 5 | [Composición de packs y Pack Sets](#composing-packs-and-pack-sets-define-once-select-by-rule) | un campo definido una vez, dondequiera que se use, y un lenguaje de selección para cada regla |
| 6 | [Hosts](#hosts-generated-objects-or-your-own-structures) | objetos generados o tus propias estructuras, para cada host, lenguaje, pack y campo |
| 7 | [Conversaciones](#conversations-connections-actors-states-rpc) | la misma máquina de estados en los dos extremos, RPC en una línea, muchas conversaciones en un socket |
| 8 | [Sesiones, entrega garantizada, UDP](#sessions-that-outlive-sockets-guaranteed-delivery-udp) | una sesión que vive más que su socket, packs seleccionados que se entregan una vez y en orden, UDP con garantías |
| 9 | [Distribución en abanico y difusión](#fan-out-and-broadcast-one-pack-many-connections) | un pack a muchas conexiones sin una copia por cada par, y un pack recibido que se reenvía sin una segunda codificación |
| 10 | [Enlaces serie](#serial-links-framing-that-recovers-after-a-damaged-byte) | enlaces UART, RS-485 y de radio: una trama por cada pack, un CRC, recuperación en la siguiente marca |
| 11 | [Flujos](#streams-any-size-through-fixed-buffers) | cargas útiles de cualquier tamaño, incluso sin fin, a través de los mismos dos búferes |
| 12 | [Cadenas de transformación](#transform-chains-compression-and-encryption-as-attributes) | compresión y cifrado como atributos: en un campo, un pack, una conexión o de extremo a extremo |
| 13 | [Trims](#trims-stores-that-keep-bytes-they-never-parse) | almacenes que guardan y reproducen bytes que nunca analizan |
| 14 | [Conexiones virtuales y retransmisores](#virtual-connections-and-relays-middle-tiers-that-cannot-read) | hosts que se comunican como si tuvieran una conexión directa, a través de retransmisores que no pueden leer |
| 15 | [Multiplexación](#multiplexing-one-port-many-peers-many-generations) | muchas categorías de par y muchas generaciones detrás de un puerto, un byte por cada socket |
| 16 | [Identidad](#identity-numbers-instead-of-field-tags) | renombra y mueve con libertad: las entidades se conocen por números, no por nombres |
| 17 | [Evolución](#evolution-a-new-generation-is-a-new-host) | una nueva generación es un nuevo host, y el antiguo queda congelado |
| 18 | [Informe de impacto](#impact-report-which-hosts-an-edit-reaches) | qué hosts alcanza una edición, antes de que se genere nada |
| 19 | [Reutilización](#reuse-extend-import-modify) | otra descripción como base de la tuya, sin hacer un fork de ella |
| 20 | [AdHocAgent](#adhocagent-one-command-line-tool-for-every-task) | una herramienta de línea de comandos: comprobaciones locales, generación, canalizaciones |
| 21 | [Despliegue](#deployment-routes-smart-merge-backups) | los archivos generados van a tus proyectos por rutas, tu código se conserva y todo recibe una copia de seguridad |
| 22 | [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | la descripción como diagramas en vivo en los que puedes hacer clic |
| 23 | [Roles y permisos](#roles-and-rights-who-may-use-a-pack-an-actor-an-rpc) | quién puede usar un pack, un actor, una RPC: un AND por cada pack, en los dos extremos |
| 24 | [Configuraciones de red](#network-configurations-every-way-in-chosen-per-connection) | TCP, WebSocket, UDP, TLS, cuatro patrones de Noise, Multiplex: lo mismo en cada lenguaje, elegido para cada conexión |

<a id="one-description-the-whole-system-in-c"></a>
### Una descripción: todo el sistema en C#

Una descripción en C# contiene los datos, los programas y sus lenguajes, las conversaciones y las reglas de transferencia. La
descripción es un archivo, o varios archivos que se extienden entre sí.

Cada construcción de C# corresponde a una entidad de AdHoc:

- una `interface` en el nivel superior de un espacio de nombres es el proyecto,
- `struct Server : Host` es un programa,
- una `class` es un pack,
- `interface Link : Connects<Client, Server>` es una conexión,
- una `struct` vacía con atributos de rama es un estado.

Tu IDE comprueba el archivo mientras escribes, y AdHocAgent comprueba cada regla de AdHoc antes de subir nada. El generador devuelve
una carpeta por cada host y lenguaje. Cada carpeta contiene:

- `gen/`, que se reemplaza en cada generación,
- `lib/`, la biblioteca de tiempo de ejecución,
- `LICENSE-GRANT.md`.

![Un modelo para toda la conversación. Tu descripción del protocolo en C# contiene cuatro tarjetas. Datos enumera packs, campos, tipos y límites. Participantes enumera hosts, lenguajes y conexiones. Comportamiento enumera actores, RPC, estados y ramas. Reglas de transferencia enumera sesiones, flujos, túneles y puertos compartidos. AdHocAgent y el generador en la nube convierten la descripción en código de protocolo generado. El código es para un Device en Java, un Backend en C# y un Browser en TypeScript. Tu aplicación agrega autenticación, lógica de negocio y enrutamiento.](docs/img/tldr-overview.es-ES.svg)

→ Arriba: [Cómo se organiza AdHoc](#how-adhoc-is-organized) · MANUAL: [Una descripción es C# compilado](MANUAL.es-ES.md#a-description-is-compiled-c) ·
[De las construcciones de C# a las entidades de AdHoc](MANUAL.es-ES.md#from-c-constructs-to-adhoc-entities) ·
[Varios proyectos en una descripción](MANUAL.es-ES.md#several-projects-in-one-description) ·
[Qué genera AdHoc para cada host](MANUAL.es-ES.md#what-adhoc-generates-for-each-host)

<a id="the-runtime-engine-bytes-pulled-through-two-buffers"></a>
### El motor de tiempo de ejecución: bytes extraídos a través de dos búferes

Cada conexión tiene un búfer de envío y un búfer de recepción, y tu código elige su tamaño. En C#, el tamaño predeterminado es 1024
bytes. El tamaño mínimo es 256 bytes. Cada pack pasa por estos búferes en porciones:

- `send` solo pone un pack en la cola. Devuelve `false` cuando el pack no entró en la cola: compruébalo, y envía una ráfaga de
  packs como un solo pack ([La biblioteca de tiempo de ejecución](#the-runtime-generated-code-on-two-buffers-per-connection)).
- El socket extrae bytes cuando puede aceptarlos.
- Un sumidero que no puede aceptar más bytes detiene las lecturas del socket. Como resultado, los datos no leídos esperan en la red,
  no en la memoria.

Cada dirección ejecuta sus eventos de uno en uno, así que los manejadores de un lado no necesitan bloqueos. Pero un manejador que se
bloquea detiene todo el trabajo en su dirección.

Los transportes son TCP, WebSocket y UDP. UDP está en todas las bibliotecas de tiempo de ejecución excepto la de TypeScript. En Dart,
UDP solo está en `dart:io`.

**Máquinas pequeñas.** La biblioteca de tiempo de ejecución mantiene la parte de red separada del núcleo de serialización. Un host C,
C++ o Rust en un microcontrolador toma solo el núcleo: de unos 53 a 92 KB de código en Cortex-M4. Tu código pone la conexión sobre su
propia UART, radio o pila de red mediante la interfaz `External`. Los packs, los actores y sus estados, y los roles y permisos
funcionan sin cambios. Un host que solo necesita serialización escribe un pack en un array de bytes y lo vuelve a leer, sin conexión.

![Arriba: una línea de tiempo con carriles. Los carriles son tu código, la cola de envío, el transmisor, un búfer de envío de 1024 bytes y el socket. Las llamadas send(A) y send(B) regresan de inmediato y solo ponen los packs en la cola. Cada vez que el socket tiene espacio, el transmisor llena otra vez el mismo búfer. El llenado 1 se detiene a mitad de un campo de A. El llenado 2 termina A y empieza B. El llenado 3 termina B. Cada llenado sale como un fragmento: el pack A nunca fue un array de bytes. Abajo: el bucle de recepción y el bucle de envío de una conexión. Cada bucle maneja packs y tiempos de espera de uno en uno, hasta completarlos. El estado que tocan los dos bucles es el único lugar que hay que coordinar. Un sumidero lleno pausa las lecturas del socket.](docs/img/readme-pull-and-loops.es-ES.svg)

→ Arriba: [La biblioteca de tiempo de ejecución](#the-runtime-generated-code-on-two-buffers-per-connection) ·
[Lectura en el lugar, memoria constante](#read-in-place-constant-memory) ·
MANUAL: [El modelo de tiempo de ejecución](MANUAL.es-ES.md#the-runtime-model-one-buffer-per-direction) ·
[El tamaño del búfer del socket](MANUAL.es-ES.md#the-socket-buffer-size) · [Hilos](MANUAL.es-ES.md#threads-the-receive-loop-and-the-transmit-loop)

<a id="data-packs-types-constants-your-own-metadata"></a>
### Datos: packs, tipos, constantes, tus propios metadatos

Los tipos de campo son:

- todos los tipos numéricos de C# excepto `decimal`, y también `bool` y `char`,
- valores opcionales,
- cadenas,
- arrays de longitud constante, fija o dinámica,
- `Map` y `Set`,
- arrays multidimensionales,
- `Binary`,
- packs y enumeraciones,
- alias con nombre (`TYPEDEF`),
- cuatro tipos de tiempo,
- `longJS` y `ulongJS`, para valores de 64 bits que un `number` de TypeScript contiene con exactitud.

![Lo que cuesta un campo en la transmisión. Dieciséis tarjetas muestran una categoría de valor, su declaración y su costo. Un bool: 1 bit. Un short MinMax(-40, 125): 1 byte. Un uint? ausente: 1 bit. Una enumeración de tres valores: 2 bits. Una cadena: un recuento varint y de 1 a 3 bytes por cada unidad de código UTF-16, como máximo 64 unidades de código según la declaración. D(32) Binary[]: exactamente 32 bytes sin longitud. Una lista de como máximo 100 packs: una longitud de 1 byte y los elementos. Un conjunto (o un mapa) de como máximo 16 elementos: un recuento y los elementos. Un pack anidado: en el lugar, sin id. Una de varias alternativas: 1 bit por cada una que no está establecida. Un pack de evento vacío: solo su id. DateTime: 6 bytes. Un DateTimeDef para 2000-2050 con precisión de un segundo: 4 bytes. Una Duration de como máximo 30 000 pasos de 19 ms: 2 bytes. Un Stream: en fragmentos a través de memoria constante, con su límite aplicado en los dos lados. Una constante y un atributo personalizado: 0 bytes, compilados en cada host. Los distintivos naranjas marcan los máximos declarados.](docs/img/readme-type-palette.es-ES.svg)

```csharp
enum Payment { Card, Cash, Voucher }                          // viaja como un código de 2 bits

class RetentionAttribute : Attribute { public RetentionAttribute(int days) { } }   // tus propios metadatos

struct Limits { public const byte MAX_ITEMS = 100; }          // un conjunto de constantes: se compila dentro, nunca se envía

class Item { uint sku; ushort qty; }                          // un pack usado como tipo de campo

[Retention(30)]                                               // se convierte en la constante Retention = 30 de Purchase
class Purchase
{
    [D(Limits.MAX_ITEMS)] Item[,,] items;                     // una lista de como máximo 100 elementos
    Payment                        payment;
    [D(+64)] string                note;                      // como máximo 64 caracteres
    [D(32)] Binary[]               signature;                 // exactamente 32 bytes sin procesar: sin longitud en la transmisión
    [D(+16)] Map<string, string>   tags;                      // como máximo 16 entradas
    DateTime                       placed;                    // 6 bytes
    ulong?                         voucher_id;                // opcional: un bit cuando está ausente

    static string[] PAYMENT_TEXT = { "card", "cash", "voucher" };   // una tabla de consulta compilada en cada host
}

class Shipped { }                                             // un pack vacío que envía una rama: un evento, solo viaja su id
```

Las comas entre los corchetes de un array no son formato. Seleccionan la forma del array, y `[D(N)]` significa algo diferente para
cada forma. `+N` limita el número de caracteres de una cadena, o de elementos de un `Set` o un `Map`:

| Declaración | Qué contiene | Longitud en la transmisión |
|:--|:--|:--|
| `[D(32)] Binary[] hash;` | exactamente 32 elementos | nunca se envía |
| `[D(16)] ushort[,] samples;` | como máximo 16 elementos, con la longitud fijada al crear el campo | se envía una vez |
| `[D(100)] Item[,,] items;` | una lista: cada valor tiene su propia longitud, como máximo 100 | se envía con cada valor |
| `[D(+64)] string note;` · `[D(+16)] Set<int> ids;` | como máximo 64 caracteres · como máximo 16 elementos | se envía |

Cada cadena y cada colección tiene un máximo, que es 255 si su `[D(...)]` no establece otro valor. Las constantes y las tablas `static`
se compilan en cada host y nunca se envían. Una clase de atributo propia se convierte en constantes de la entidad que marca.

→ MANUAL: [Packs](MANUAL.es-ES.md#packs) · [Los tipos de campo de un vistazo](MANUAL.es-ES.md#the-field-types-at-a-glance) ·
[Alternativas: exactamente una de varias](MANUAL.es-ES.md#alternatives-exactly-one-of-several) · [Tipos de tiempo](MANUAL.es-ES.md#time-types) ·
[Límites de las colecciones](MANUAL.es-ES.md#collection-limits-_defaultmaxlengthof) · [Constantes y enumeraciones](MANUAL.es-ES.md#constants-and-enums) ·
[Atributos personalizados](MANUAL.es-ES.md#custom-attributes)

<a id="designed-bytes-encodings-that-follow-your-declarations"></a>
### Bytes diseñados: codificaciones que siguen tus declaraciones

La forma de transmisión de un campo sigue su declaración, no su tipo de C#:

- `[MinMax]` selecciona el ancho a partir de la amplitud del rango:
  - una amplitud menor que 128 es un campo de bits, compartido con los demás valores pequeños del pack,
  - una amplitud de hasta 255 es un byte,
  - una amplitud mayor toma exactamente los bytes que necesita (incluso 3, 5, 6 o 7 bytes).
- `[A]`, `[V]` y `[X]` crean un varint alrededor de un límite inferior, un límite superior o un centro.
- Una enumeración se envía como un código.
- Un null se envía como un código libre o como un bit.
- Un pack cuyos campos caben en 64 bits se convierte en un entero: un Value Pack.

Tu código obtiene las constantes `MIN`, `MAX` y `NULL`. Un rango declarado es un límite estricto: no puedes enviar un valor fuera de él.

![Un campo primitivo cuyos valores van de 40 000 000 000 a 40 000 000 093, en sus tres capas. En exT, el tipo que ve tu código, el campo es un long de 8 bytes. En inT, el almacenamiento, y en ioT, la transmisión, va de 0 a 93. El paso de exT a inT se ejecuta cuando tu código toca el campo, y solo hace más pequeño el almacenamiento. El paso de inT a ioT se ejecuta en cada envío y en cada recepción.](docs/img/value-layers-transform.es-ES.svg)

<details>
<summary>Más imágenes</summary>

![Cómo una enumeración se convierte en un código, en tres filas. La enumeración contigua MID, de 1001 a 1008, se envía como el valor menos 1001, así que 1004 son los 3 bits 011. La enumeración dispersa tiene LOW = -7, MID = 0 y HIGH = 300. Se envía como el índice 0, 1 o 2, en 2 bits en lugar de 9. La enumeración de indicadores B4 = 16, B5 = 32, B6 = 64 se envía como su máscara desplazada 4 bits hacia abajo. Por ejemplo, B4 o B6 son los 3 bits 101. Las barras rayadas muestran el ancho que cada enumeración ocupa de otro modo. Estos anchos son 32 bits como int, 9 bits como desplazamiento desde -7 y 7 bits sin desplazar la máscara. Las funciones de acceso generadas convierten en las dos direcciones, así que tu código ve solo los valores declarados.](docs/img/readme-enum-codes.es-ES.svg)

![El Value Pack Progress de 23 bits del propio protocolo de AdHoc. Seis campos MinMax están en ranuras de bits fijas de un portador de 32 bits, el más ancho primero. En la transmisión van el id del pack y 3 bytes. Tres carriles apuntan a los mismos bytes: una estructura de C# sobre un uint, un int de Java etiquetado con @Progress, un number de TypeScript. Un entero, ningún objeto.](docs/img/dev-07-value-pack-bits.es-ES.svg)

</details>

→ Arriba: [Menos bytes en la transmisión](#fewer-bytes-on-the-wire) · [Packs que casi no cuestan nada](#packs-that-cost-almost-nothing) ·
Receta: [R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
MANUAL: [Cómo los valores se convierten en bytes](MANUAL.es-ES.md#how-values-become-bytes) ·
[Los atributos varint](MANUAL.es-ES.md#the-varint-attributes-a-v-and-x) · [Value Packs](MANUAL.es-ES.md#value-packs)

<a id="composing-packs-and-pack-sets-define-once-select-by-rule"></a>
### Composición de packs y Pack Sets: definir una vez, seleccionar por regla

La **composición** construye packs a partir de packs. Un campo se declara en un lugar, y cualquier número de packs puede llevarlo:

| Para | Escribe |
|:--|:--|
| heredar los campos de otro pack | herencia de C#, `class Order : Tracing`, o `_<(...)>` en la lista base |
| importar o quitar un campo | `/// <see cref="Pack.field"/>+` o `-` en el comentario de documentación del pack |
| anexar campos a toda una familia de packs | `class Stamp : FieldsInjectInto<...>` |
| agregar metadatos entre el id del pack y la carga útil | `class Meta : HeaderFor<...>` |

Los **Pack Sets** seleccionan packs por nombre, ámbito (`@`: todo lo anidado), etiqueta o comentario, en un lenguaje de expresiones.
Cada regla usa este lenguaje: ramas, RPC, encabezados, inyectores, entrega garantizada, exclusiones de UDP y configuración de hosts.
AdHocAgent resuelve los Pack Sets cuando lee la descripción, así que no queda ningún Pack Set en tiempo de ejecución.

![Cómo arma AdHocAgent la lista de campos de un pack, en cuatro pasos. 1: los campos nativos version y note. 2: la inyección de campos anexa stamp. 3: las directivas XML del comentario de documentación agregan id. Omiten una segunda version, porque gana el primer campo con ese nombre. 4: la lista base agrega trace_id. La lista base es la clase base de C#, después los elementos _<(A, B)>, con la eliminación X<C>. Modify<Pack> de otro proyecto puede cambiar la lista más tarde. La lista final, coloreada por origen: version, note, stamp, id, trace_id.](docs/img/dev-08-field-composition.es-ES.svg)

```csharp
class Tracing { ulong trace_id; }                             // un campo definido una vez ...
class Order : Tracing { long id; public class Line { int sku; int qty; } }   // ... heredado aquí

class Stamp : FieldsInjectInto<(Order, @Order)> { uint request_id; }         // anexado a Order y a cada pack dentro de él

[SkipDoc(@"⛔")] interface ActiveOnly<SCOPE> { }              // una plantilla de filtro: una política escrita una vez
```

<details>
<summary>Más imágenes</summary>

![Un lenguaje de selección, siete consumidores. Izquierda: las partes de una expresión de Pack Set. Son un pack, un ámbito con @ para todo lo anidado, _<...> y X<...>, un conjunto con nombre y una plantilla de filtro. Una plantilla de filtro coincide con rutas completas (KeepName, SkipName) o con comentarios y etiquetas (KeepDoc, SkipDoc). Las partes se combinan como unión, intersección y diferencia. Centro: AdHocAgent resuelve ActiveOnly<(Order, @Order)> cuando lee la descripción. El resultado es la lista Order, Order.Line, Order.Cancel. LineV1, etiquetado como legacy, queda fuera del filtro. Derecha: una expresión de la misma categoría va a una rama, un método RPC, HeaderFor y FieldsInjectInto. También va a Resumable<HOST, PACKS>, a la lista de exclusión de UDP y a los grupos de implementación de un host. El código generado contiene solo las listas resultantes.](docs/img/readme-packset-hub.es-ES.svg)

</details>

→ Recetas: [R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
[R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
MANUAL: [Construir packs a partir de packs](MANUAL.es-ES.md#building-packs-from-packs) · [Encabezados de pack](MANUAL.es-ES.md#pack-headers-headerfor) ·
[Pack Sets](MANUAL.es-ES.md#pack-sets) · [Plantillas de filtro](MANUAL.es-ES.md#filter-templates-f)

<a id="hosts-generated-objects-or-your-own-structures"></a>
### Hosts: objetos generados o tus propias estructuras

Un host es un tipo de programa, y cualquier número de programas en ejecución pueden ser instancias de un host. Para cada pack que maneja
un host, eliges quién contiene los datos:

- **Concreto** (`+`): una clase generada que llenas y envías.
- **Abstracto** (`-`): una interfaz que implementa tu propio tipo. El analizador llama a un setter para cada campo cuando llegan los
  bytes, y el serializador llama a un getter cuando escribe. No hay objeto generado ni copia.

Haces esta elección para cada host, lenguaje, pack o campo individual. Los bytes son los mismos en los dos modos:

![Quién contiene los datos, como una cuadrícula sobre el pack Frame, con las columnas Frame, timestamp, channel y samples. Broker en Java, marcado --, lo envía: cada celda es morada, leída de los propios objetos del broker. Router en C# lo recibe: un objeto generado amarillo almacena Frame, timestamp y channel, pero samples es morado, entregado a tu código cuando llega. Dashboard en TypeScript lo recibe: cada celda es amarilla, un objeto generado simple. Debajo de la cuadrícula hay una tira de transmisión de Frame: id del pack, timestamp 8 bytes, channel 4 bytes, bits de nulo, samples. Los samples son una longitud de 3 bytes y 4 bytes por cada elemento. Un corchete sobre las tres filas apunta a ella: los mismos bytes para cada fila. Una regla de campo gana a una regla de pack, y una regla de pack gana al valor predeterminado del host.](docs/img/readme-impl-matrix.es-ES.svg)

```csharp
/// <see cref='InJAVA'/>--          // el broker: cada pack es una interfaz sobre sus propios objetos
struct Broker : Host { }

/// <see cref='InTS'/>              // un nuevo panel: objetos generados simples
struct Dashboard : Host { }
```

Un pack abstracto recibido va a un objeto que proporciona tu código. Antes de que llegue el primer pack de este tipo, establece su
fábrica `new_<Pack>` en el `_Allocator` generado, porque la fábrica predeterminada lanza una excepción.

Rust, C++, C y Swift no tienen recolector de basura, así que en estos lenguajes `_Allocator` también tiene `free_<Pack>`. Esta función
recibe de vuelta la memoria cuando termina el trabajo con el pack. Puede liberar la memoria, devolverla a una arena o guardarla para el
siguiente pack.

<details>
<summary>Más imágenes</summary>

![Concreto (+), fila superior: el búfer de recepción da bytes al analizador generado, que llena un objeto pack generado. Tu código lee este objeto. Para enviar, tu código llena un objeto generado, y el serializador lo copia en el búfer de envío. Abstracto (-), fila inferior: el analizador llama a un setter para cada campo directamente en tus propias estructuras cuando llegan los bytes. El serializador llama a un getter para cada campo de tu objeto. No hay objeto generado en ninguna dirección. Los bytes en la transmisión son los mismos en los dos modos.](docs/img/dev-10-impl-modes.es-ES.svg)

</details>

→ Arriba: [Packs sin implementación](#packs-without-implementation-straight-into-your-own-structures) ·
Receta: [R15](#r15-ingest-straight-into-your-own-data-structures) ·
MANUAL: [Modificadores de implementación](MANUAL.es-ES.md#implementation-modifiers-who-holds-the-data) ·
[Elegir + o -](MANUAL.es-ES.md#choosing--or---generated-objects-or-your-own-structures)

<a id="conversations-connections-actors-states-rpc"></a>
### Conversaciones: conexiones, actores, estados, RPC

Una conexión es la tubería tipada entre dos hosts. Un actor es una conversación en una conexión, con su propia máquina de estados. Un
estado es una `struct` vacía cuyos atributos de rama muestran qué lado puede enviar qué packs y a qué estado lleva cada pack. El código
de los dos hosts se genera a partir de la misma máquina de estados:

![Una conexión entre un Client y un Server lleva cuatro conversaciones, un carril cada una. Actor0 pasa por Start, Authorizing y Ready con Login y Welcome, con un bucle Beat. Notify es un grupo de funciones, a través del cual el Server envía Note y Alert en cualquier momento. La RPC ping pasa por Call, Reply y End con Ping y Pong. Job es un enjambre de hasta 8 parejas de instancias (se muestran tres), cada una con su propio reloj Deadline. Debajo hay una tira de transmisión, donde los packs de las cuatro conversaciones se intercalan, coloreados por actor. Leyenda: cada pack lleva su actor y, para un actor con instancias, su instancia. Ninguna conversación espera a otra.](docs/img/readme-conversations.es-ES.svg)

| Declaras | Qué hace el código generado en los dos hosts |
|:--|:--|
| ramas en estados | envía y acepta solo los packs que permite el estado actual.<br>Un manejador recibe el transmisor del siguiente estado, así que solo puede responder con packs que ese estado permite |
| ramas de transición de un lado | ese lado lidera el estado y es el único lado que puede moverlo, así que los dos lados nunca pueden moverlo al mismo tiempo.<br>Una epoch de 4 bits en los packs de un actor con instancias descarta un pack tardío del estado anterior |
| varios actores | conversaciones independientes en un socket: una transferencia de archivos en un actor, un chat en otro |
| un método RPC | la respuesta llega al código que hizo la solicitud.<br>Con un pool precalentado, no se asigna ningún objeto actor por cada llamada.<br>Sin un marcador de dirección, cualquiera de los dos lados puede llamar, en dos actores que nunca colisionan |
| `MaxActiveInstances` | `1`, `N`, `UNLIMITED` o multidifusión `+N`.<br>En el límite, `Acquire` devuelve `null`.<br>Si un par abre una instancia de más, el código generado aborta la conexión de ese par |
| `[Deadline]`, `[Idle]` | terminan una instancia atascada, y la conexión y sus otros actores continúan.<br>`[Idle]` es una concesión que solo renuevan los packs recibidos del par |
| `[Grouped]` | pone las instancias de todas las conexiones en grupos que tu código recorre para distribuir un evento en abanico.<br>Unirse y salir son O(1), y una instancia sale por sí sola cuando termina |
| `[ReceiveTimeout]` en la conexión | el límite del enlace: cuánto tiempo puede estar en silencio el par en el socket.<br>`Pulse_` mantiene vivo un enlace inactivo |
| `[TransmitTimeout]`, `[ReceiveTimeout]` en un estado | límites de una etapa para toda la conexión, fijados al entrar en el estado.<br>`[ReceiveTimeout]` limita la espera del siguiente pack del par.<br>`[TransmitTimeout]` limita la espera a que el par tome los bytes escritos |

Un método RPC es una línea en el cuerpo de una conexión. El marcador de la tupla de retorno nombra el lado que hace la solicitud, y el
otro lado responde:

```csharp
(L____________, Pong)               ping(Ping req);                        // el host izquierdo solicita, el derecho responde
(____________R, Status)             status(NoArg _);                       // el host derecho solicita; NoArg es un pack vacío
(L____________, FileData, NotFound) FetchFile((FileName, FileId) query);   // exactamente una de dos solicitudes, una de dos respuestas
(Found, Nope)                       lookup(Query q);                       // sin marcador: solicita cualquiera de los dos lados (dos actores, lookupL y lookupR)
```

<details>
<summary>Más imágenes</summary>

![Lo que existe en cada host para cada categoría de actor, con el Client a la izquierda y el Server a la derecha. Actor0: una pareja para toda la conexión. Actor de grupo de funciones: un objeto estático compartido por cada host, Notify.one, que sirve a todas las conexiones. No hay instancia por cada conversación. Actor RPC: una instancia ping registrada espera en Reply en el llamador, y un contexto no registrado del pool está en el lado que responde. Ping lleva la dirección del llamador, y Pong vuelve a ella. Enjambre con estado, MaxActiveInstances => 8: las parejas Job #1 a #3, cada una con su propia dirección. Multidifusión, +4: parejas Room y una dirección de grupo, a la que un envío al grupo llega en un pack.](docs/img/dev-13-actor-kinds.es-ES.svg)

![El actor Upload (Start, Sending, Review, End) se ejecuta en los dos hosts. La imagen lo muestra como una secuencia entre una línea de vida del Client y una línea de vida del Server. 1: Begin mueve las dos réplicas a Sending, epoch 1. 2: un pack de permanencia Chunk, y el estado se mantiene. 3: el Server, que lidera Sending, envía Done y pasa a Review, epoch 2. Al mismo tiempo, un Chunk marcado con la epoch 1 se cruza con Done. El Server descarta este Chunk al llegar, por obsoleto. 4: en Review, el código del Client intenta enviar un Chunk. El código generado lo rechaza antes de que salga, como DISCARDED_BYSTATE. Pie: solo el lado líder mueve un estado, y los dos extremos ejecutan una máquina generada.](docs/img/readme-state-guard.es-ES.svg)

</details>

→ Arriba: [Los dos lados hablan](#both-sides-speak-many-conversations-at-once) ·
[Una conversación con reglas](#a-conversation-with-rules-not-stateless-calls) ·
Recetas: [R7](#r7-live-dashboards-and-consoles-in-the-browser) · [R8](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
[R14](#r14-protocol-enforced-workflows-no-command-out-of-order) ·
MANUAL: [Actores, estados, ramas](MANUAL.es-ES.md#actors-states-branches) · [Métodos RPC](MANUAL.es-ES.md#rpc-methods) ·
[Modos de concurrencia](MANUAL.es-ES.md#concurrency-modes)

<a id="sessions-that-outlive-sockets-guaranteed-delivery-udp"></a>
### Sesiones que sobreviven a los sockets, entrega garantizada, UDP

Una **sesión** es la instancia viva de una conexión: sus actores, los estados de estos y lo que tu código les adjuntó. El socket solo
transporta la sesión. Tres declaraciones hacen que la sesión sea independiente del socket:

![Una sesión por encima de dos sockets. En el socket 1, el actor está en el estado Working, y se envían los packs 1 a 5. El socket se pierde mientras los packs 4 y 5 están en tránsito. La sesión espera, suspendida, hasta [Resumable(seconds)]. En un nuevo socket 2, el par inicia sesión y llama a reclaim(session_id). El mismo actor continúa en el mismo estado. Los packs 4 y 5 se reenvían desde el diario del emisor antes de los packs 6 y 7. Pie: en TCP, garantizas los packs que no se deben perder. En UDP, cada pack está garantizado, y excluyes los packs que se pueden perder.](docs/img/tldr-session.es-ES.svg)

| Declaración | Qué da |
|:--|:--|
| `[Resumable(seconds)]` en una conexión o un estado | un socket perdido **suspende** la sesión.<br>Un par que vuelve a tiempo y demuestra quién es continúa la sesión: los mismos actores en los mismos estados |
| `Resumable<HOST, PACKS>` en el cuerpo de una conexión | los packs que `HOST` envía ahí llegan **una vez, en orden**, incluso a través de sockets perdidos |
| `[UDP(seconds)]` en una conexión | la conexión se ejecuta sobre UDP, y **cada** pack está garantizado en las dos direcciones.<br>`[UDP<EXCLUDE_PACKS_SET>(seconds)]` deja sin garantía los packs que nombras |

La identidad es tu propio inicio de sesión: el manejador que reconoce al par llama a `reclaim` o `identify`, y después la biblioteca de
tiempo de ejecución reenvía lo que se perdió. Las tres líneas de C# están en [R4](#r4-a-client-that-never-loses-an-order-or-an-event).

Los packs de servicio que dicen «dónde estaba» se generan para el proyecto, y no los declaras. El id de sesión no es un secreto, así que
autentica al par antes de llamar a `reclaim`.

<details>
<summary>Más imágenes</summary>

![El precio de Resumable<Client, (Order, Cancel)>. En la transmisión del Client al Server, los packs garantizados Order y Cancel (marcados con G) van entre packs ordinarios. Una nota dice: 0 bytes más en el pack. Debajo del Client, el diario guarda una copia de cada pack garantizado cuando sale, en memoria y después en archivos de 4 MB. El límite es resumable_megabytes (100 de forma predeterminada). Los packs ordinarios no van al diario. De vuelta desde el Server, un pack de servicio Confirm_ (solo el id del pack) por cada 64 KiB de packs garantizados libera el diario por debajo de ese paso. Después de una reconexión, Continue_(position) inicia el reenvío.](docs/img/readme-guarantee-cost.es-ES.svg)

![UDP con cada pack garantizado, como una secuencia de un Client a un Server. El datagrama 41 lleva Input 101 y un Position. El datagrama 42, con Input 102 y un Position, se pierde. El datagrama 43 lleva Input 103. El receptor ve el hueco por los números de datagrama y pide continuar desde su posición. El emisor reenvía Input 102 y 103 desde su diario. El Position perdido está en el conjunto Volatile: nunca va al diario, no se reenvía, y el siguiente lo reemplaza. El código del receptor ve Input 101, 102, 103 una vez, en orden. Una tira muestra el encabezado de datagrama de 9 bytes: indicadores, id de conexión, serie, número de datagrama.](docs/img/readme-udp-gap-replay.es-ES.svg)

</details>

→ Arriba: [Sesiones y entrega que sobreviven a un socket perdido](#sessions-and-delivery-that-survive-a-lost-socket) ·
Recetas: [R4](#r4-a-client-that-never-loses-an-order-or-an-event) · [R5](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
MANUAL: [Sesiones, entrega garantizada, UDP](MANUAL.es-ES.md#sessions-guaranteed-delivery-udp) ·
[Identidad y reclamación](MANUAL.es-ES.md#identity-and-reclaim) · [Cuánto cuesta la garantía](MANUAL.es-ES.md#what-the-guarantee-costs)

<a id="fan-out-and-broadcast-one-pack-many-connections"></a>
### Distribución en abanico y difusión: un pack, muchas conexiones

Para enviar el mismo pack a cientos de pares, no necesitas una copia para cada par ni una segunda codificación. `send` pone una
referencia al pack en la cola de cada conexión. Cada transmisor escribe el pack desde el objeto, con su propio cursor.

Un host también puede reenviar lo que recibe. Captura los bytes de un pack entrante mientras decodifica el pack
(`Connection.Receiver.BytesCopy`) y después da esta única captura a cada suscriptor (`Connection.Transmitter.Broadcaster`). Como
resultado, el pack se decodifica una sola vez y nunca se vuelve a codificar.

→ Recetas: [R20](#r20-one-pack-many-recipients-no-copies) · [R21](#r21-receive-store-and-broadcast-in-one-pass) ·
MANUAL: [Un pack a muchas conexiones](MANUAL.es-ES.md#one-pack-to-many-connections)

<a id="serial-links-framing-that-recovers-after-a-damaged-byte"></a>
### Enlaces serie: entramado que se recupera tras un byte dañado

`Connection.Receiver.Framing` y `Connection.Transmitter.Framing` ponen cada pack en una trama. Una trama tiene la marca `0xFF`,
los bytes del pack y un CRC-32C de 4 bytes. La codificación COBS quita cada `0xFF` de los bytes de la trama. Como resultado, una
UART, un bus RS-485 o un módem de radio transportan el mismo protocolo que TCP.

El receptor despacha un pack solo cuando su CRC es correcto. Tras un byte dañado, el receptor salta a la marca siguiente, y el
fallo cuesta solo ese pack. El entramado está en las bibliotecas de tiempo de ejecución de C#, Java, Rust, Go, C++, C, Swift y
Dart. Un host Python usa el entramado de su parte en C. TypeScript no tiene entramado, porque funciona sobre TCP y WebSocket.

→ Receta: [R22](#r22-serial-links-that-recover-after-a-damaged-byte) ·
MANUAL: [Enlaces serie y recuperación rápida: Framing](MANUAL.es-ES.md#serial-links-and-fast-recovery-framing)

<a id="streams-any-size-through-fixed-buffers"></a>
### Flujos: cualquier tamaño a través de búferes fijos

Un campo `Stream` o `File` agrega un conducto. La biblioteca de tiempo de ejecución lee tu fuente directamente en el búfer de envío
y escribe los bytes recibidos directamente en tu sumidero. Como resultado, un gigabyte usa los mismos dos búferes que un pack de
estado:

- `Stream` no necesita la longitud total antes del inicio, y puede no tener fin. Cuesta 2 bytes por cada fragmento.
- `File` envía primero una longitud.
- `[S(N)]` fija un límite de tamaño para los dos, en los dos lados.

El entramado por sí solo muestra el fin de un flujo fragmentado, y los retransmisores y los trims se basan en esta propiedad. Un
conducto no puede estar en una colección. Una fuente cuyo `Read` espera detiene el bucle de envío de su conexión.

![Disposición de los bytes en los entramados de conducto. Stream: longitudes de 2 bytes en little-endian, cada una seguida de hasta 65 534 bytes de datos, cerrado por 0x0000 o anulado por 0xFFFF (ABORT). El total no se conoce antes del inicio, y el flujo se puede interrumpir. File: un total varint y después exactamente esa cantidad de bytes, comprobado contra S(N) antes del primer byte de datos. El total es necesario, y el archivo no se puede interrumpir. Un pack con trim se fragmenta como un Stream, pero no se puede interrumpir. Una cadena con trim usa la disposición de File con bytes UTF-8.](docs/img/dev-15-conduit-framing.es-ES.svg)

<details>
<summary>Más imágenes</summary>

![Un archivo comprimido de cualquier tamaño pasa de disco a disco con memoria constante, como cuando AdHocAgent recibe el código generado. Emisor: cada archivo se lee del disco en bloques, entrada tras entrada. La etapa Zstd del flow SrcZip, con su búfer de preparación fijo, comprime los bloques mientras pasan a un búfer de envío fijo. Se transmiten como fragmentos con prefijo de longitud, cerrados por 0x0000. Receptor: un búfer de recepción fijo, Zstd inverso y un único FileEntry que se rearma (una ruta y un Stream). El sumidero del Stream, un FileStream, escribe cada entrada en el disco. Entre los dos lados hay un gráfico. La memoria que ocupa cada lado (búferes y contextos de códec) se mantiene plana, mientras el tamaño del archivo comprimido crece sin límite. Leyenda: FileEntry es una ruta y un Stream [S(0x5_000_000)], hasta 80 MiB por cada entrada y 65 535 entradas. El límite se comprueba en los dos lados.](docs/img/readme-archive-stream.es-ES.svg)

![Pila de capas del envío en flujo de AdHoc, desde tus datos hasta el socket. Campos de pack: concretos o abstractos para cada host, lenguaje, pack y campo. Conductos Stream y File, con un límite fijado por S(N). Cadenas de transformación, que envuelven los bytes serializados de un campo, un pack o una conexión. Trims, que cortan una cadena a una profundidad para un punto de conexión. Conexiones: una cadena en Connects envuelve un salto, y VirtuallyConnects con un retransmisor lleva una conversación de extremo a extremo. Abajo: un búfer de socket reutilizable para cada dirección, con un tamaño fijo para cualquier carga útil.](docs/img/dev-15-streaming-layers.es-ES.svg)

</details>

→ Arriba: [Flujos en lugar de cuerpos completos](#streams-instead-of-whole-bodies) ·
Recetas: [R10](#r10-files-media-and-ota-updates-of-any-size-resumable) · [R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command) ·
MANUAL: [Flujos](MANUAL.es-ES.md#streams) · [El límite de tamaño `[S(N)]`](MANUAL.es-ES.md#the-size-cap-of-a-conduit---sn) ·
[Binary, File o Stream](MANUAL.es-ES.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes)

<a id="transform-chains-compression-and-encryption-as-attributes"></a>
### Cadenas de transformación: compresión y cifrado como atributos

Una cadena es una lista de etapas de bytes a bytes, escritas como atributos en el orden del flujo de datos. `[Zstd, ChaCha20]`
comprime y después cifra, y el receptor ejecuta las etapas inversas en el orden inverso. El destino conserva su tipo.

Puedes poner una cadena en un campo, en un pack, en una conexión o de extremo a extremo en una conexión virtual. Una cadena también
puede contener tus propias etapas. Si usas una cadena en varios lugares, dale un nombre una sola vez, como un **flow**:

```csharp
[Zstd(6), ChaCha20]
public class CipherAndFastCompress : StreamFlowAttribute { }   // el flow: un nombre para la cadena

class Orders {
    [CipherAndFastCompress] Order payload;   // sigue siendo un Order: hoja → Zstd(6) → ChaCha20 → transmisión
}
```

Si los datos almacenados dependen de un flow, el flow es un formato: no lo edites y, en su lugar, declara un flow nuevo a su lado.
De forma predeterminada, AdHocAgent quita `[Zstd]` de los packs que no pueden superar los 1024 bytes.

`[ChaCha20]` oculta los datos, pero no los autentica. `[Noise]` en una conexión le da un transporte cifrado y autenticado: un
handshake de Noise y después ChaCha20-Poly1305 en cada registro.

![Una línea de atributos, [Zstd(6), ChaCha20] Order secured;, explicada. Zstd(6) es la compresión, más cerca de los datos. ChaCha20 es el algoritmo de cifrado, más cerca de la transmisión. Fila de envío: el Order tipado, serializado, pasa por Zstd(6), después por ChaCha20, después por el entramado fragmentado, y se transmite. Fila de recepción, de derecha a izquierda: desentramado, ChaCha20 inverso, Zstd inverso, análisis y de nuevo el Order tipado. Un distintivo para cada lenguaje muestra que se genera la misma cadena para cada uno, sin código de códec que escribir. Los lenguajes son C++, Rust, C#, Java, Go, Swift, C, Dart, Python y TypeScript. Pie: Zstd es sin pérdida. ChaCha20 oculta los bytes, pero no detecta manipulaciones. Una cadena en un pack que no puede superar los 1024 bytes pierde su etapa Zstd automáticamente. Una cadena en un campo se queda como está escrita.](docs/img/readme-chain-line.es-ES.svg)

<details>
<summary>Más imágenes</summary>

![Cuatro lugares donde una cadena puede envolver bytes. En un campo o un pack: las etapas envuelven un valor en el flujo de Host A a Host B. En cada Connects físico: Device a Gateway y Gateway a Cloud ejecutan cada uno su propia cadena. Como resultado, el Gateway tiene las dos claves y ve el texto sin cifrar. En VirtuallyConnects<Device, Cloud, Broker>: la cadena se ejecuta solo en los dos extremos, y el retransmisor Broker reenvía fragmentos sellados sin esquema y sin clave. En una conexión [UDP] o Resumable: la cadena se aplica a cada pack, con 12 bytes en claro de id de clave y secuencia delante.](docs/img/dev-16-chain-scope.es-ES.svg)

</details>

→ Arriba: [la tienda del principio](#adhoc) · [Capas intermedias que llevan lo que no pueden leer](#middle-tiers-that-carry-what-they-cannot-read) ·
Receta: [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
MANUAL: [Cadenas de transformación](MANUAL.es-ES.md#transform-chains) · [Qué garantizan las etapas integradas](MANUAL.es-ES.md#what-the-built-in-stages-guarantee) ·
[Claves de un algoritmo de cifrado](MANUAL.es-ES.md#keys-of-a-cipher)

<a id="trims-stores-that-keep-bytes-they-never-parse"></a>
### Trims: almacenes que guardan bytes que nunca analizan

Un trim hace que un tramo de una conexión tenga una carga útil como bytes en bruto. El entramado muestra dónde termina la carga
útil, así que un lado puede encontrar el final y no necesita analizar la carga útil:

![Un trim nombra un tramo: un host que envía sobre una conexión. En el tramo IfSendingFrom<Camera, CameraToRecorder>, marcado ToStream, Camera tiene un Snapshot tipado y Recorder tiene bytes en bruto. En el tramo IfSendingFrom<Recorder, RecorderToViewer>, marcado FromStream, Recorder tiene bytes en bruto y Viewer tiene un Snapshot tipado. Los tramos inversos no se nombran, y llevan Snapshots tipados en los dos extremos. Los mismos bytes se transmiten en todos los tramos. Recorder almacena y reproduce bytes que nunca analiza. Una cadena con trim se transmite como UTF-8 en su tramo cortado.](docs/img/dev-17-trim-legs.es-ES.svg)

| Trim | En el tramo que nombra `E` |
|:--|:--|
| `[ToStream<E>]` | el emisor serializa un valor tipado, y el receptor toma bytes en bruto |
| `[FromStream<E>]` | el emisor proporciona bytes en bruto (del disco, de una base de datos), y el receptor obtiene un valor tipado |
| `[Stream<To, From>]` | los dos, a una profundidad: lo que recibe un almacén es idéntico byte a byte a lo que reproduce |

Puedes escribir el trim entre las etapas de una cadena, y entonces el trim marca la profundidad hasta la que se desenvuelven los
bytes. Por ejemplo, un broker puede guardar bytes comprimidos que nunca descomprime. El almacén no necesita esquema, y no lo vuelves
a compilar cuando cambia la carga útil. Los bytes de transmisión son los mismos en todos los tramos.

<details>
<summary>Más imágenes</summary>

![La posición del marcador de trim decide lo que ejecuta el almacén, para tres cadenas leídas de la hoja a la transmisión. Corte en la hoja, [Stream<To,From>, Zstd, ChaCha20]: el almacén guarda el pack serializado en claro y ejecuta ChaCha20 inverso y Zstd inverso. Tiene la clave y las dos etapas. Corte entre las etapas, [Zstd, Stream<To,From>, ChaCha20]: el almacén guarda el blob comprimido, ejecuta solo ChaCha20 inverso y tiene la clave. Corte en la transmisión, [Zstd, ToStream<E>], el propio Project.source de AdHoc: el almacén guarda los bytes de transmisión, no ejecuta nada y no tiene nada. Pie: todos los demás tramos ejecutan la cadena completa. Mantén el ChaCha20 integrado a la derecha de un corte cuyos bytes se reproducen.](docs/img/dev-17-trim-depth.es-ES.svg)

</details>

→ Recetas: [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read) · [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
MANUAL: [Trims](MANUAL.es-ES.md#trims) · [Los tres trims](MANUAL.es-ES.md#the-three-trims-and-who-holds-what) ·
[La profundidad decide lo que debe ejecutar el almacén](MANUAL.es-ES.md#the-depth-decides-what-the-store-must-run)

<a id="virtual-connections-and-relays-middle-tiers-that-cannot-read"></a>
### Conexiones virtuales y retransmisores: capas intermedias que no pueden leer

`VirtuallyConnects<L, R, PATH>` une dos hosts que no tienen conexión directa. Los dos hosts usan packs, actores y RPC como si
tuvieran una conexión directa. Sus bytes pasan por conexiones físicas, a través de los hosts retransmisores de `PATH`.

Un **Relay** generado reenvía cada túnel con memoria constante y sin esquema. Con una cadena de extremo a extremo, el Relay tampoco
tiene claves. Hasta `MaxTunnels` túneles (256 de forma predeterminada) comparten una conexión física, y AdHocAgent encuentra la
ruta. `[ChaCha20]` impide que un retransmisor lea los datos, pero no que los cambie.

![Un Viewer en el navegador, en TypeScript, y un Server en Java, unidos por un arco discontinuo: VirtuallyConnects<Viewer, Server, Hub>. Hablan como si estuvieran conectados directamente: packs, actores, máquinas de estados, RPC. Los tramos físicos ViewerToHub y HubToServer pasan por el Hub. Su Relay generado no tiene esquema ni claves, y ocupa una región de memoria, la misma para 64 bytes o para 1 GB. En los dos tramos se transmiten fragmentos sellados. [Zstd(6), ChaCha20] se ejecuta en el Viewer, y la cadena inversa en el Server. Bajo el Hub: una trama es id de transmisión, tunnel_id, fragmentos, con hasta 256 túneles por cada enlace. Pie: si cambias los packs, no vuelves a compilar el Hub. La contrapresión funciona de extremo a extremo. ABORT termina un túnel, no el enlace. ChaCha20 impide que el retransmisor lea, pero no que cambie.](docs/img/readme-virtual-connection.es-ES.svg)

<details>
<summary>Más imágenes</summary>

![Una tarjeta de decisión para el host intermedio, con cuatro filas. Retransmisor: encamina bytes y nunca los lee. No tiene esquema ni claves, y ocupa una región de memoria. Cómo: VirtuallyConnects<L, R, PATH> con un Relay generado. Trim: guarda una carga útil y la reproduce después. Tiene bytes a la profundidad que eliges, y ningún esquema. Cómo: ToStream, FromStream, Stream<To, From>. Capa intermedia inteligente (Smart middle): inspecciona, transforma, filtra o distribuye en abanico un flujo. Tiene el esquema, un búfer espejo y un segmentador para cada suscriptor. Cómo: lo construyes con la API de flujos. RPC en cascada: responde a una llamada con otra llamada. Tiene un contexto del que responde y una instancia de llamador para cada llamada. Cómo: un método RPC declarado en las dos conexiones.](docs/img/readme-middle-roles.es-ES.svg)

</details>

→ Arriba: [Conexiones virtuales](#virtual-connections-through-hosts-that-cannot-read) ·
Receta: [R6](#r6-a-gateway-that-never-needs-a-schema-update) ·
MANUAL: [Conexiones virtuales y retransmisores](MANUAL.es-ES.md#virtual-connections-and-relays) ·
[Elegir lo que hace la capa intermedia](MANUAL.es-ES.md#choosing-what-the-middle-tier-does)

<a id="multiplexing-one-port-many-peers-many-generations"></a>
### Multiplexación: un puerto, muchos pares, muchas generaciones

`Multiplex<(C1, C2, ...)>` permite que un host atienda varias de sus conexiones en un puerto. Cada socket empieza con un byte: el
mux id del host que inicia la conexión, un número que la tabla de numeración de la descripción guarda para el host. Pagas este byte
una vez por cada socket, nunca por cada pack. Con `[Noise]`, el byte no está cifrado: va antes del handshake.

Con un multiplexor, puedes tener:

- una dirección, un certificado y una regla de firewall para todas las categorías de par,
- generaciones antiguas y nuevas de un dispositivo detrás de un puerto,
- un host perimetral público que pasa una conexión por un túnel hasta un backend privado.

Los dos lados deben estar de acuerdo en si un puerto está multiplexado. Un puerto multiplexado es TCP o WebSocket. Genera todos los
hosts del puerto a partir de un proyecto que ve el multiplexor. Cada host conserva su mux id cuando agregas o eliminas otros hosts
([El mux id de un host](MANUAL.es-ES.md#the-mux-id-of-a-host)).

![Cuatro hosts pares inician la conexión con un host, Fleet, a través de un único puerto 443. Vehicle con firmware 3.x y VehicleLegacy con firmware 2.x son dos generaciones, dos hosts y dos conexiones. Dashboard es una consola de operador, y Service es una herramienta de diagnóstico. Detrás del puerto, un servidor TCP/WebSocket da cada socket a FleetPort. FleetPort lee el primer byte, el mux id del host que inicia la conexión, y pone el socket en una conexión Telemetry, TelemetryLegacy, Console o Diagnostics del pool.](docs/img/multiplex-one-port.es-ES.svg)

<details>
<summary>Más imágenes</summary>

![Un host, Fleet, desplegado de tres formas. Primera: un puerto y una instancia de servidor para cada conexión, sin multiplexor. Segunda: un puerto multiplexado 443, donde FleetPort lee el primer byte y selecciona Telemetry o Console. Tercera: una mezcla, donde Vehicle y Dashboard, que son públicos, comparten el puerto 443, pero Service conserva el puerto 8443 para Diagnostics. Solo la LAN de servicio puede llegar a Diagnostics.](docs/img/multiplex-shapes.es-ES.svg)

![El caso retransmitido de un multiplexor. Browser y Admin inician la conexión con el puerto 443 de Edge y llegan a Console y AdminLink, que Edge atiende por sí mismo. Mobile inicia la conexión con el mismo puerto con el byte de Mobile para Query, una conexión entre Mobile y Backend. Edge lleva los bytes de Query en un túnel sobre EdgeBackend, su única conexión física con el Backend. Solo Edge puede llegar al Backend.](docs/img/dev-19-mux-relayed.es-ES.svg)

</details>

→ Arriba: [El enrutamiento se paga una vez por socket](#routing-paid-once-per-socket) ·
Recetas: [R2](#r2-versioning-without-version-fields) · [R3](#r3-one-public-port-for-many-services) ·
[R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
MANUAL: [Multiplexación](MANUAL.es-ES.md#multiplexing) · [Conectar un puerto multiplexado](MANUAL.es-ES.md#wiring-a-multiplexed-port)

<a id="identity-numbers-instead-of-field-tags"></a>
### Identidad: números en lugar de etiquetas de campo

Cada entidad (el proyecto, los hosts, las conexiones, los actores, los estados, las ramas y los packs) recibe un número cuando
AdHocAgent la encuentra por primera vez. AdHocAgent guarda estos números en dos **tablas de numeración** al principio de tu archivo.

Puedes cambiar el nombre de un pack o mover un host con tu IDE. El id de transmisión, el byte de un host en un puerto multiplexado y
las regiones que contienen tu código no cambian. No hay etiquetas de campo que asignar o retirar, porque un campo se conoce por su lugar en el pack. Por esta
razón, si intercambias dos campos del mismo tipo, creas un pack diferente.

- ✓ Cambia el nombre con el comando de cambio de nombre del IDE. También cambia el nombre de la referencia en la línea de la tabla.
- ✗ Cambia el nombre a mano. Entonces la siguiente ejecución de AdHocAgent se detiene hasta que corrijas la línea de la tabla.
- ✗ Edita los números o las marcas cortas como `/*Ā*/` después de los atributos de rama. Pertenecen a AdHocAgent. Solo el texto
  después de los números de un pack es tuyo: sus etiquetas. Las ramas pueden seleccionar packs por estas etiquetas. El mux id que va después del número de un host
  también es tuyo: AdHocAgent lo da una vez y nunca lo cambia ([El mux id de un host](MANUAL.es-ES.md#the-mux-id-of-a-host)).

![Dos columnas. La columna izquierda, titulada «numerado: identidad», enumera proyecto, host, conexión, actor, estado, rama y pack. Cada uno tiene un pequeño distintivo con un número. Una nota dice que si cambias el nombre, mueves o reordenas estas declaraciones, nada cambia. Unas flechas van de los distintivos a aquello de lo que el número es la clave. Son el byte de un host en un puerto multiplexado, las regiones de código personalizado en los archivos generados y el id de transmisión de un pack. La columna derecha, titulada «posicional: orden», muestra el pack PositionV2 con los campos float lat y float lon. Una flecha va a una franja de bytes de transmisión en el mismo orden: id, lat, lon. Con los dos campos intercambiados, la franja dice id, lon, lat, marcada como otro pack en la transmisión.](docs/img/dev-20-identity-vs-order.es-ES.svg)

→ MANUAL: [Tablas de numeración](MANUAL.es-ES.md#numbers-tables) ·
[Identidad en una tabla, posición en un pack](MANUAL.es-ES.md#identity-in-a-table-position-in-a-pack) ·
[Trampas de las tablas de numeración](MANUAL.es-ES.md#pitfalls-of-the-numbers-tables)

<a id="evolution-a-new-generation-is-a-new-host"></a>
### Evolución: una nueva generación es un host nuevo

AdHoc no cambia un pack en el lugar para hacer una nueva versión de él. Una generación que está desplegada y no se puede actualizar
está **congelada**. La siguiente generación es un host nuevo con su propia conexión, declarado junto al congelado. Un multiplexor
pone los dos en un puerto.

No hay campos de versión ni ramas de versión. La conexión, o el primer byte en un puerto compartido, le dice a un manejador con qué
generación habla. Para retirar una generación, elimínala. Este enfoque sirve para pares que puedes enumerar, no para un ecosistema
abierto.

![Dos columnas en una descripción. A la izquierda está la generación congelada: host VehicleLegacy con mux id 1, conexión TelemetryLegacy y pack PositionV2. Tiene un candado y la nota «desplegada, nunca editada: una edición aquí alcanza a los dispositivos en servicio». A la derecha está la generación libre: host Vehicle con mux id 2, conexión Telemetry y packs Position y Alarm. Su nota es «libre para cambiar: agregar campos, cambiar tipos, agregar estados». Las dos conexiones terminan en el host de backend Fleet. Allí, un puerto con el multiplexor FleetPort lee el primer byte de cada socket y da el socket a TelemetryLegacy o a Telemetry. Un recuadro discontinuo alrededor de la columna congelada tiene la etiqueta «AdHocAgent .cs~ no debe enumerar VehicleLegacy».](docs/img/dev-21-generations.es-ES.svg)

<details>
<summary>Más imágenes</summary>

![Qué ediciones cambian el formato de transmisión, en dos columnas. Encima de ellas, una línea dice: un pack en la transmisión es el id de transmisión y los campos en el orden de declaración. La línea también dice que las entidades tienen números y los campos tienen lugares. A la izquierda, en verde: el formato de transmisión no cambia, y los pares antiguos y nuevos se siguen entendiendo. Estas ediciones son: cambiar el nombre de un pack, host, conexión, actor o estado en el IDE. Cambiar el nombre de un campo y conservar su tipo y su lugar. Reordenar declaraciones en el archivo. Editar un comentario, que no alcanza ningún host. Cambiar un atributo personalizado, que se convierte en una constante en el código. Agregar un lenguaje a un host. Mover un campo primitivo más allá de una cadena, lo que deja las dos secuencias sin cambios. A la derecha, en naranja: el formato de transmisión cambia, así que vuelve a generar y despliega los dos extremos juntos. Estas ediciones son: agregar o quitar un campo en cualquier posición. Cambiar el tipo, el rango o la codificación de un campo. Intercambiar dos campos de una secuencia, como lat y lon. Cada una de estas tres ediciones crea otro pack. Cambiar la cadena de transformación de un pack: otros bytes. Una rama empieza a enviar un pack, o deja de enviarlo: otros id de transmisión. Cambiar una enumeración o un conjunto de constantes: otros valores. Cambiar los estados o las ramas de una conexión: otra secuencia de estados. Una franja azul abajo: AdHocAgent .\FleetProtocol.cs~ enumera todos los hosts que alcanza una edición, antes de generar nada. Junto a un candado: una generación congelada no debe estar en la lista.](docs/img/readme-edit-impact.es-ES.svg)

</details>

→ Receta: [R2](#r2-versioning-without-version-fields) · MANUAL: [Evolucionar un protocolo](MANUAL.es-ES.md#evolving-a-protocol) ·
[Qué cambia el formato de transmisión y qué no](MANUAL.es-ES.md#what-changes-the-wire-and-what-does-not) ·
[Una nueva generación es un host nuevo](MANUAL.es-ES.md#a-new-generation-is-a-new-host)

<a id="impact-report-which-hosts-an-edit-reaches"></a>
### Informe de impacto: qué hosts alcanza una edición

`AdHocAgent .\MyProtocol.cs~` compara la descripción con su versión anterior. De forma predeterminada, la versión anterior es la que
guardó el último despliegue. El comando escribe una página HTML que muestra qué hosts se deben actualizar y por qué. Encuentra los
cambios de nombre mediante las tablas de numeración y se ejecuta en tu computadora, sin subir nada y sin UUID volátil.

La página también contiene la misma respuesta como una línea de JSON. Como resultado, una canalización puede hacer fallar la
compilación cuando una edición afecta a una generación congelada:

![Diagrama de flujo de izquierda a derecha. Hay dos recuadros de descripción. El primero es «actual: FleetProtocol.cs más sus importaciones». El segundo es «anterior: un archivo, una carpeta o la carpeta .description de la copia de seguridad de despliegue más reciente que difiere». Los dos entran en un recuadro: «AdHocAgent .cs~: el analizador de la tarea .cs, local, no se sube nada, no se escribe ninguno de los dos archivos, no se necesita UUID». De él salen dos resultados. Un recuadro de consola enumera «have to be updated (3): Fleet, Vehicle, VehicleLegacy». Un recuadro de página «FleetProtocol.changes.html» tiene cuatro mosaicos con las etiquetas update, new, removed, not reached, y secciones plegadas. Al pie del recuadro de página hay una franja oculta con la etiqueta «script id adhoc-impact: una línea de JSON». Una flecha va de ella a un recuadro «script de CI: jq / ConvertFrom-Json: falla cuando un host congelado está en update o en removed».](docs/img/dev-21-impact-report.es-ES.svg)

```shell
AdHocAgent ./FleetProtocol.cs~ > impact.log    # redirigido: sin navegador
grep -o '<script type="application/json" id="adhoc-impact">.*</script>' FleetProtocol.changes.html \
  | sed 's/<[^>]*>//g' > impact.json
jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json \
  || { echo "the frozen generation VehicleLegacy is reached"; exit 1; }
```

→ MANUAL: [El informe de impacto .cs~](MANUAL.es-ES.md#the-cs-impact-report) ·
[Proteger una generación congelada en una canalización](MANUAL.es-ES.md#guarding-a-frozen-generation-in-a-pipeline)

<a id="reuse-extend-import-modify"></a>
### Reutilización: extender, importar, modificar

Una descripción puede usar otra descripción como su base, sin copiarla. La base puede ser una biblioteca compartida de packs, el
protocolo de un proveedor o el protocolo público de tu propio servicio:

![Un proyecto de biblioteca y un proyecto que lo extiende. Abajo está interface Library en Library.cs, la descripción de otra persona, cuyas declaraciones no se editan. Tiene los hosts Server con número 0 y Client con número 1 y la conexión Link. Sus packs son Hello id 0, Stamp id 1, Info id 2 y Trace, marcado con Zstd. Una flecha azul gruesa sube, con la etiqueta «extiende: entra todo» (hosts, conexiones, packs, enumeraciones, con sus números e id de transmisión). Llega a interface MyProject : Library en MyProject.cs, dibujado como tuyo. MyProject tiene un host nuevo Metrics con número 0 en su propio proyecto y un pack nuevo Sample con id 2. También tiene una conexión nueva ServerToMetrics de Server a Metrics, y dos modificadores. Los modificadores son TraceCut : Modify<Trace>, con hops quitado, y TraceChain : Modify<Trace>, con Zstd(9). Unas flechas discontinuas con la etiqueta «Modify<> edita en el lugar» van de los dos modificadores hacia la derecha, al proyecto compuesto tal como se genera. Tiene los hosts Server, Client y Metrics, y las conexiones Link y ServerToMetrics. Sus packs son Hello 0, Stamp 1, Info 2 y Sample 2, con los nuevos en verde. Trace solo tiene el campo origin, con hops tachado. Trace se comprime con Zstd(9) para todos los hosts, incluso para el Client y el Server de Library. Debajo: los campos se fusionan, los atributos se reemplazan y gana la capa superior. AdHocAgent registra cada reemplazo, de Zstd a Zstd(9). A lo largo de la parte inferior hay tres distintivos. «: Library» extiende un proyecto completo. «_<X>» importa una conexión o difunde una enumeración o un conjunto de constantes. «Modify<T>» edita un pack, una enumeración, un conjunto de constantes o un host importados.](docs/img/readme-reuse.es-ES.svg)

| Mecanismo | Se declara como | Qué hace |
|:--|:--|:--|
| **extender** un proyecto | `interface MyProject : Library` | incorpora todos los hosts, conexiones, multiplexores, packs, enumeraciones y conjuntos de constantes de `Library` y de los proyectos que extiende |
| **importar** una declaración | `_<...>` en la lista base del proyecto | agrega una conexión, o difunde una enumeración o un conjunto de constantes a todos los hosts |
| **modificar** una declaración importada | `class M : Modify<Target> { }` | edita los campos de un pack y reemplaza sus atributos<br>quita miembros de una enumeración o de un conjunto de constantes<br>agrega lenguajes a un host<br>agrega actores y estados a una conexión |

Los hosts y los packs importados conservan sus números e id de transmisión. Tu proyecto numera sus propios hosts desde 0, y tus
packs toman el id de transmisión libre más bajo por encima de los packs importados con los que se encuentran. El
propio servicio generador de AdHoc extiende [`AdhocProtocol.cs`](AdhocProtocol.cs) de esta forma.

→ MANUAL: [Reutilizar descripciones](MANUAL.es-ES.md#reusing-descriptions) · [Extender un proyecto](MANUAL.es-ES.md#extending-a-project) ·
[Modificar declaraciones importadas: `Modify<>`](MANUAL.es-ES.md#modifying-imported-declarations-modify)

<a id="adhocagent-one-command-line-tool-for-every-task"></a>
### AdHocAgent: una herramienta de línea de comandos para todas las tareas

![El primer argumento de AdHocAgent selecciona la tarea. A la izquierda, una columna de terminal muestra seis líneas de comandos, cada una con una flecha a su resultado. AdHocAgent sin argumentos imprime la ayuda y escribe la plantilla MyProtocolDescription.cs. AdHocAgent seguido de tu UUID volátil almacena PersonalVolatileUUID en AdHocAgent.toml. AdHocAgent .\MyProtocol.cs, dibujado en azul, comprueba la descripción localmente y la sube, y el código va a la carpeta de recepción y se despliega. AdHocAgent .\MyProtocol.cs~ escribe el informe de impacto MyProtocol.changes.html y JSON para scripts. AdHocAgent .\MyProtocol.md vuelve a desplegar la carpeta de recepción después de editar las rutas. AdHocAgent .\MyProtocol.cs? inicia el AdHoc Observer, diagramas interactivos en localhost:4321. Todos los resultados excepto el de .cs tienen un distintivo verde «local». Una frontera discontinua separa «tu computadora» de «red». Las únicas líneas que la cruzan unen el resultado de .cs a un recuadro amarillo: el generador, un servicio en la nube. La descripción sale y el código generado vuelve. Solo la tarea .cs cruza esta línea, después de la comprobación local. Una nota abajo: AdHocAgent MyProtocol.cs acepta el nombre del archivo con su carpeta o sin ella. AdHocAgent reconoce un UUID por su forma e informa de un archivo que falta. Una nota pequeña: ADHOC_PARSE_ONLY=1 en CI comprueba una pull request sin subir nada.](docs/img/readme-agent-tasks.es-ES.svg)

| Comando | Tarea | Sale de tu computadora |
|:--|:--|:--|
| `AdHocAgent` | imprimir la ayuda y escribir la plantilla `MyProtocolDescription.cs` | - |
| `AdHocAgent <your-volatile-uuid>` | almacenar tu UUID volátil personal en `AdHocAgent.toml` | - |
| `AdHocAgent .\MyProtocol.cs` | comprobar la descripción, subirla, recibir el código generado, desplegarlo | **la descripción**, después de pasar la comprobación local |
| `AdHocAgent .\MyProtocol.cs~` | el [informe de impacto](#impact-report-which-hosts-an-edit-reaches) | - |
| `AdHocAgent .\MyProtocol.md` | volver a desplegar el código recibido, después de cambiar las rutas | - |
| `AdHocAgent .\MyProtocol.cs?` | el [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | - |

En una canalización, `ADHOC_PARSE_ONLY=1` valida una descripción y no la sube. `NO_COLOR` quita los colores de la salida.

→ Arriba: [Primeros pasos](#getting-started) · MANUAL: [AdHocAgent](MANUAL.es-ES.md#adhocagent) ·
[Ejecutar AdHocAgent en una canalización](MANUAL.es-ES.md#running-adhocagent-in-a-pipeline) · [UUID](MANUAL.es-ES.md#uuid)

<a id="deployment-routes-smart-merge-backups"></a>
### Despliegue: rutas, fusión inteligente, copias de seguridad

Después de cada generación, AdHocAgent despliega el código recibido como indica el archivo de instrucciones de despliegue.
AdHocAgent escribe este archivo Markdown una sola vez, y después lo editas tú:

- Pon una ruta al final de la línea de cada host.
- Pon `⛔` en los hosts que no usas.

Tu código está en **puntos de inyección** de los archivos generados, y la **fusión inteligente** mueve tu código a cada versión
nueva. Si una región desaparece, el despliegue se detiene antes de escribir nada. Antes de que un despliegue sobrescriba o elimine un
archivo, AdHocAgent hace una copia de seguridad de él, con scripts de restauración.

![El ciclo de regeneración, en el sentido de las agujas del reloj, en cinco estaciones numeradas. 1: edita MyProtocol.cs, tu descripción. 2: AdHocAgent .\MyProtocol.cs~ muestra localmente qué hosts alcanza la edición. 3: AdHocAgent .\MyProtocol.cs comprueba y sube, y el generador genera. 4: despliegue: rutas de MyProtocol.md, pasos de procesamiento como formateadores, fusión inteligente en tus archivos, copia de seguridad y scripts de restauración. 5: compila y ejecuta tu proyecto (gen, lib y tu código), y después vuelve a la edición. En el centro del ciclo hay un punto de inyección de un archivo generado. Muestra #region> Actor, tu código y #endregion> seguido del número de la entidad Āÿÿ y .Actor. Su etiqueta dice que el número de la entidad es la clave, de modo que el punto de inyección sobrevive a la regeneración y a los cambios de nombre. Un bloque generado editado se conserva, con una nota todo si el generador lo cambió. Una línea discontinua va del punto de inyección al paso de fusión inteligente. Un globo rojo bajo la estación de despliegue: una región con tu código ya no está en el archivo nuevo. El despliegue se detiene antes de escribir y pregunta Remove it and go on? (y/N). Un globo morado está unido al paso de copia de seguridad: la carpeta de copia de seguridad MyProtocol_5 con restore.bat, restore.ps1, restore.sh y .description, la descripción de origen. Una leyenda de los colores: lo tuyo, comprobación local, generador, despliegue, copia de seguridad, pregunta de parada.](docs/img/readme-regenerate-loop.es-ES.svg)

> [!WARNING]
> Dirige cada host a una carpeta que solo contenga código generado, por ejemplo una carpeta `protocol` junto a tu código fuente.
> Nunca dirijas un host a la raíz de un proyecto. Una carpeta de destino pertenece al generador. Si este despliegue no escribe un
> archivo que un despliegue anterior escribió en esta carpeta, AdHocAgent hace una copia de seguridad del archivo y lo elimina.
> En el primer despliegue, esto se aplica a cada archivo de la carpeta.

<details>
<summary>Cómo trata la fusión inteligente cada bloque de un punto de inyección</summary>

![Un punto de inyección a lo largo de un despliegue, en tres columnas: la versión recibida, tu archivo antes, tu archivo después. Un bloque generado sin tocar se reemplaza por la versión nueva del generador. Un bloque que editaste se conserva, con una marca de lápiz en su etiqueta. También recibe una nota todo con la versión nueva del generador. Un bloque que eliminaste vuelve después de tu último bloque. Un bloque que el generador quitó y que contiene tu código se queda, comentado, bajo una nota todo. Tus propias líneas entre bloques pasan sin cambios. Abajo: una región cuyo id ya no está en el archivo recibido lleva a la pregunta de código huérfano Remove it and go on? (y/N).](docs/img/dev-25-smart-merge.es-ES.svg)

</details>

→ MANUAL: [Despliegue y fusión inteligente](MANUAL.es-ES.md#deployment-and-smart-merge) · [Fusión inteligente](MANUAL.es-ES.md#smart-merge) ·
[Puntos de inyección](MANUAL.es-ES.md#injection-points) · [Copias de seguridad automáticas y restauración](MANUAL.es-ES.md#automated-backups-and-restoration)

<a id="adhoc-observer-the-description-as-live-diagrams"></a>
### AdHoc Observer: la descripción como diagramas en vivo

`AdHocAgent .\MyProtocol.cs?` dibuja la descripción como diagramas interactivos en tu navegador, en `http://localhost:4321/`. Los
diagramas muestran:

- los hosts y las conexiones entre ellos,
- los campos de cada pack,
- la máquina de estados de cada conexión.

El diagrama sigue tus ediciones, abre tu IDE en una declaración y conserva su disposición cuando cambias el nombre de entidades. El
Observer se ejecuta en tu computadora: no sube nada y no necesita UUID volátil. La guía completa es [OBSERVER.md](OBSERVER.md).

![El AdHoc Observer en funcionamiento. A la izquierda están el archivo de descripción MyProtocol.cs con sus importaciones y el comando AdHocAgent .\MyProtocol.cs? con tres distintivos verdes: local, no se sube nada, sin UUID. Debajo, una nota: el navegador recibe el modelo analizado, el mismo pack Project que recibe el generador. Una flecha doble azul con la etiqueta «WebSocket: packs de AdHoc» une el comando a una ventana del navegador en localhost:4321. Una flecha naranja del archivo al navegador dice «guardar → redibujar», y una flecha azul de vuelta al archivo dice «abrir en tu IDE». En la ventana hay una barra lateral con un campo de búsqueda, un árbol plegable de hosts, packs y conexiones, y un botón Save Diagram. Un lienzo muestra los hosts Vehicle y VehicleLegacy, generados en C#, y Fleet, generado en Java, como recuadros que enumeran sus packs. Las conexiones Telemetry y TelemetryLegacy los unen. Una ventana emergente «clic derecho en una conexión: su máquina de estados» muestra el estado Start con un bucle con la etiqueta «l: Position, Alarm». Una ventana emergente «clic izquierdo en un pack: sus campos» enumera Position: double lat, double lon, float speed. También hay un adhesivo amarillo, «doble clic en el fondo». Debajo hay tres globos. Primero: guarda el archivo, y el diagrama lo sigue. La página pregunta, AdHocAgent vuelve a leer los archivos y la página muestra los errores de análisis. Segundo: salta al código fuente. Tu IDE se abre en la línea y el carácter, según show_code_exe y show_code_args. Tercero, con un icono de carpeta: la carpeta de salida conserva la disposición y los adhesivos, con los números de entidad como claves, así que los cambios de nombre conservan la disposición.](docs/img/readme-observer.es-ES.svg)

<details>
<summary>Una captura de pantalla del AdHoc Observer</summary>

![Captura de pantalla del AdHoc Observer en un navegador en localhost:4321. Muestra una descripción mínima: los hosts Server, generado en TypeScript, y Client, generado en Java, dibujados como recuadros unidos por su conexión, llamada Channel. Cada host enumera los packs PacketToClient, PacketToServer y SharedPack. Unas flechas muestran si el host envía el pack, lo recibe o las dos cosas, con las anotaciones «transmittable», «receivable» y «transmittable and receivable». Un panel a la derecha enumera los packs.](https://github.com/AdHoc-Protocol/AdHoc-protocol/assets/29354319/acc420a1-b2bf-4579-9ee6-5336ad155d4f)

</details>

<a id="roles-and-rights-who-may-use-a-pack-an-actor-an-rpc"></a>
### Roles y permisos: quién puede usar un pack, un actor, una RPC

Una familia de roles es una enumeración `[Role]`:

- `Editor = Viewer` es superior a `Viewer`.
- `Auditor = Viewer - Editor` nunca se concede junto con `Editor`.
- `Writers = Editor | Admin` es un conjunto con nombre.

Escribes los permisos en dos lugares:

- en los roles: `[Can<Pack Set>]`,
- en lo que protegen los permisos: `[Role(Staff.Editor)]` en un pack, un Pack Set, un actor o un método RPC.

AdHocAgent escribe la matriz de permisos en las tablas de numeración. El código generado comprueba un pack con un solo AND, antes de
analizar el pack y antes de enviarlo. Cada rechazo va al manejador de fallos:

- Un pack recibido que los roles no permiten restablece la conexión.
- Un envío que los roles no permiten no se produce, y `send` devuelve false.

Una descripción que extiende otra descripción edita los roles con `[Modify<Staff>]`. Cada host puede redefinir cualquier comprobación
en un punto de inyección.

→ Receta: [R23](#r23-roles-and-rights-who-may-use-what-on-one-host) · MANUAL: [Roles y permisos](MANUAL.es-ES.md#roles-and-rights)

<a id="network-configurations-every-way-in-chosen-per-connection"></a>
### Configuraciones de red: todas las vías de entrada, elegidas por conexión

Una conexión puede funcionar sobre:

- **Transportes:** TCP, WebSocket y UDP.
- **Cifrado:**
  - TLS 1.3 en el cliente y en el servidor,
  - Noise NK, IK, XX y KK, con la clave verificada del par,
  - un pack que se sella y se firma por sí mismo.

  TLS, las tramas de WebSocket y Noise trabajan en el lugar sobre el búfer del socket, sin copiar los datos.
- **Multiplex** bajo cualquiera de ellos.

Usa TLS para un lado que no es tuyo, donde una entidad de certificación confirma el servidor. Usa Noise cuando los dos extremos son
tuyos y la clave se distribuye con el cliente. Noise no necesita certificados, y no hay nada que acordar al iniciar la conexión.

Un servidor hace la elección para cada conexión, por la dirección de la que viene la conexión. Como resultado, un puerto atiende a
clientes directos con TLS y también a una CDN que ya terminó TLS por sí misma. [R24](#r24-one-server-reached-through-cloudflare-and-directly)
muestra las tres líneas. Estas configuraciones son iguales en todos los lenguajes y en la transmisión, y un host que no cifra no
paga nada por el cifrado.

→ Receta: [R24](#r24-one-server-reached-through-cloudflare-and-directly) ·
MANUAL: [Configuraciones de red](MANUAL.es-ES.md#network-configurations)

<a id="when-adhoc-is-not-the-right-tool"></a>
## Cuándo AdHoc no es la herramienta adecuada

AdHoc es para sistemas con pares conocidos. Tú despliegas estos pares y puedes enumerarlos, y el costo de cada byte y de cada búfer
es importante para ti. Para otros sistemas, un diseño de solicitud/respuesta en texto plano suele ser la mejor opción. Si lo sabes
pronto, ahorras tiempo.

![Dónde encaja AdHoc, como dos tarjetas una junto a otra. La tarjeta izquierda es «AdHoc encaja», con una marca de verificación. Sus elementos: pares que despliegas y puedes enumerar (servicios, dispositivos, aplicaciones, consolas). Tasas altas de mensajes, donde los bytes y la CPU son importantes. Cargas útiles grandes o en vivo (archivos, multimedia, flujos). Conversaciones con fases, con envíos por iniciativa de los dos lados. Capas intermedias que no deben leer los datos, pero que los encaminan o los almacenan sin el esquema. Un protocolo en varios lenguajes (C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart, Python). La tarjeta derecha es «encaja mejor solicitud/respuesta en texto», con un icono de página. Sus elementos: API públicas abiertas, con clientes que nunca conocerás. Pares que cambian de forma independiente, para siempre, sin límite en sus generaciones. Tráfico que las personas leen a simple vista, o que analizan intermediarios genéricos. Llamadas poco frecuentes y pequeñas, donde los bytes no son importantes. Una franja bajo las dos tarjetas: AdHoc mantiene las generaciones como hosts separados. Esto es correcto para una población conocida de pares, pero no para un ecosistema sin límites.](docs/img/readme-fit.es-ES.svg)

<a id="where-adhoc-does-not-fit"></a>
### Dónde AdHoc no encaja

- **Ecosistemas abiertos.** AdHoc no cambia un pack en el lugar: si agregas un campo en cualquier posición, obtienes un pack
  diferente. AdHoc mantiene una generación congelada como un host separado. Esto funciona para dispositivos que ya entregaste y para
  clientes que controlas. No funciona para una API pública con clientes que nunca conocerás y sin límite en sus generaciones.
- **Tráfico que se lee a simple vista.** En la transmisión, un pack es su id y sus campos por posición, sin nombres, sin etiquetas y
  sin longitud delante. Sin la descripción, un paquete capturado no tiene significado, y un proxy genérico no puede examinarlo.
- **Llamadas poco frecuentes y pequeñas.** Algunos sistemas hacen solo unas pocas llamadas pequeñas por minuto. Para ellos, la
  reducción de bytes, de memoria y de tiempo de análisis es demasiado pequeña para compensar una descripción, un generador y el
  código generado.

<a id="limits-of-adhoc-today"></a>
### Límites actuales de AdHoc

| Límite | Qué significa para ti |
|:--|:--|
| **TypeScript solo inicia la conexión** | Un host TypeScript (por ejemplo, un panel en el navegador) no tiene lado servidor ni transporte UDP, así que siempre abre la conexión.<br>Los demás lenguajes tienen puertos de escucha y UDP (Dart tiene UDP solo en `dart:io`). |
| **El generador es un servicio en la nube** | Para generar código, necesitas una conexión de red y un UUID volátil personal.<br>Estas operaciones se ejecutan en tu computadora: la comprobación de una descripción (`ADHOC_PARSE_ONLY=1`), el informe de impacto y el nuevo despliegue.<br>A petición, el mismo generador también está disponible como un dispositivo de tu propia red. |
| **El orden de los campos es el formato de transmisión** | Si cambias el orden de dos campos del mismo tipo, o agregas un campo, el protocolo cambia. Entonces debes volver a generar los dos extremos del pack y desplegarlos juntos. |
| **`[ChaCha20]` oculta, no autentica** | Si se cambia un texto cifrado, el receptor no lo detecta.<br>El transporte cifrado autentica cada registro, pero por separado en cada conexión física. Como resultado, un algoritmo de cifrado de extremo a extremo a través de un retransmisor impide que el retransmisor lea los datos, pero no que los cambie.<br>Para la integridad, escribe `[Noise]` en la conexión, o en la conexión virtual para un túnel a través de un retransmisor. Una etapa MAC propia también funciona. |
| **La entrega garantizada tiene un costo** | El emisor guarda una copia de cada pack garantizado hasta que el receptor lo confirma: en memoria y después en disco, con un límite de 100 MB de forma predeterminada.<br>La garantía dura solo mientras dura la sesión del emisor. Si un emisor falla y pierde su diario, el receptor debe resincronizarse. |
| **Los manejadores no deben bloquearse** | Tus manejadores se ejecutan en el bucle de recepción y en el bucle de envío. Un manejador que se bloquea detiene toda su dirección, y también las demás conexiones que comparten sus hilos. Pasa el trabajo largo a otro hilo. |
| **Los retransmisores nunca leen** | Un retransmisor generado reenvía bytes que no puede leer. Un host intermedio que debe medir, filtrar o transcodificar contenido debe consumir el flujo con tu código. AdHoc no genera un host así. |
| **Sin etapas integradas sin sistema operativo** | `[Zstd]`, `[ChaCha20]`, `[Envelope]` y `[Noise]` usan una biblioteca nativa que la biblioteca de tiempo de ejecución carga a través del sistema operativo. Un host en un microcontrolador sin sistema operativo no puede usarlas.<br>En un host así, tu código proporciona el transporte. En Rust y C++, también proporciona el asignador de memoria. Un reloj solo es necesario para los tiempos de espera y los plazos. |

Para las ventajas y las desventajas de los packs binarios y de las cargas útiles de texto, consulta
[Por qué un protocolo binario y no HTTP](#why-a-binary-protocol-not-http).

→ MANUAL: [Cuándo convienen las generaciones separadas](MANUAL.es-ES.md#when-separate-generations-fit) ·
[Lenguajes de destino de AdHoc](MANUAL.es-ES.md#target-languages-of-adhoc) · [Conexiones UDP](MANUAL.es-ES.md#udp-connections) ·
[El orden de los campos forma parte del formato de transmisión](MANUAL.es-ES.md#the-order-of-fields-is-part-of-the-wire-format) ·
[Etapas integradas: Zstd, ChaCha20, Envelope y Noise](MANUAL.es-ES.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[Entrega garantizada](MANUAL.es-ES.md#guaranteed-delivery) ·
[Hilos: el bucle de recepción y el bucle de envío](MANUAL.es-ES.md#threads-the-receive-loop-and-the-transmit-loop) ·
[Elegir lo que hace la capa intermedia](MANUAL.es-ES.md#choosing-what-the-middle-tier-does)

<a id="learn-more"></a>
## Más información

<a id="manualmd-part-by-part"></a>
### MANUAL.md, parte por parte

[MANUAL.md](MANUAL.es-ES.md) es el manual completo para desarrolladores. Explica:

- cómo escribir una descripción,
- qué hace el generador a partir de ella,
- cómo funciona el código generado en tiempo de ejecución.

Usa el mismo modelo y la misma canalización que esta página.

![Un mapa de MANUAL.md. Arriba está la canalización, como seis recuadros de izquierda a derecha: descripción, AdHocAgent, generador, código por host, despliegue, tiempo de ejecución. Cada recuadro tiene los números de los capítulos que lo explican. Descripción: 2 y 22. AdHocAgent: 23. Generador: 1 y 23. Código por host: 9. Despliegue: 24. Tiempo de ejecución: 1, 12 y 26. Debajo está el modelo, como una pila de bandas desde el proyecto hasta los bytes. Cada banda tiene sus capítulos. Proyecto: 2 archivo de descripción, 19 tablas de numeración, 20 evolución, 21 reutilización. Host: 9 hosts, lenguajes. Conexión: 10 conexiones, 13 sesiones y UDP, 17 conexiones virtuales, 18 multiplexación. Actor, estado, rama: 11 actores, estados, ramas, 12 categorías de actor, 25 roles y permisos. Pack: 3 packs, 7 construir packs, 8 Pack Sets, 16 trims. Campo: 4 campos y tipos, 5 constantes y enumeraciones. Bytes: 6 de valores a bytes, 14 flujos, 15 cadenas de transformación, 27 cifrado. A la derecha hay un panel «empieza aquí». Muestra 1 Cómo funciona AdHoc y una flecha a Primeros pasos, una guía aparte, y después la parte que necesitas. Como referencia, muestra 22 Atributos (el catálogo), 1 Glosario de términos de AdHoc y 23 todas las opciones de AdHocAgent.](docs/img/readme-manual-map.es-ES.svg)

| Parte | Capítulos | Léela para conocer |
|:--|:--|:--|
| **I. Orientación** | [Cómo funciona AdHoc](MANUAL.es-ES.md#how-adhoc-works) · [Primeros pasos](GETTING_STARTED.es-ES.md) · [El archivo de descripción](MANUAL.es-ES.md#the-description-file) | la canalización, el modelo, la biblioteca de tiempo de ejecución con un búfer por dirección, la primera ejecución, un [glosario](MANUAL.es-ES.md#glossary-of-adhoc-terms) |
| **II. Datos** | [Packs](MANUAL.es-ES.md#packs) · [Campos y tipos](MANUAL.es-ES.md#fields-and-types) · [Constantes y enumeraciones](MANUAL.es-ES.md#constants-and-enums) · [Cómo los valores se convierten en bytes](MANUAL.es-ES.md#how-values-become-bytes) | qué puede llevar un pack, y los bytes exactos en la transmisión |
| **III. Composición de datos** | [Construir packs a partir de packs](MANUAL.es-ES.md#building-packs-from-packs) · [Pack Sets](MANUAL.es-ES.md#pack-sets) | campos compartidos, encabezados, selección de packs por nombre, etiqueta y ámbito |
| **IV. Hosts** | [Hosts, lenguajes, código generado](MANUAL.es-ES.md#hosts-languages-generated-code) | lenguajes, y objetos generados o tus propias estructuras |
| **V. Conversaciones** | [Conexiones](MANUAL.es-ES.md#connections) · [Actores, estados, ramas](MANUAL.es-ES.md#actors-states-branches) · [Categorías de actor y el actor en tiempo de ejecución](MANUAL.es-ES.md#actor-kinds-and-the-actor-at-runtime) | máquinas de estados, RPC, temporizadores, grupos, hilos |
| **VI. Entrega y transporte** | [Sesiones, entrega garantizada, UDP](MANUAL.es-ES.md#sessions-guaranteed-delivery-udp) · [Flujos](MANUAL.es-ES.md#streams) · [Cadenas de transformación](MANUAL.es-ES.md#transform-chains) · [Trims](MANUAL.es-ES.md#trims) · [Conexiones virtuales y retransmisores](MANUAL.es-ES.md#virtual-connections-and-relays) · [Multiplexación](MANUAL.es-ES.md#multiplexing) | entrega a pesar de los sockets perdidos, cargas útiles de cualquier tamaño, compresión y cifrado, almacenes, retransmisores, puertos compartidos |
| **VII. Identidad, evolución, reutilización** | [Tablas de numeración](MANUAL.es-ES.md#numbers-tables) · [Evolucionar un protocolo](MANUAL.es-ES.md#evolving-a-protocol) · [Reutilizar descripciones](MANUAL.es-ES.md#reusing-descriptions) | identidades, generaciones, el informe de impacto, la extensión de proyectos |
| **VIII. Referencia y herramientas** | [Atributos](MANUAL.es-ES.md#attributes) · [AdHocAgent](MANUAL.es-ES.md#adhocagent) · [Despliegue y fusión inteligente](MANUAL.es-ES.md#deployment-and-smart-merge) | todos los atributos, todos los comandos y opciones, el despliegue |
| **IX. Control de acceso** | [Roles y permisos](MANUAL.es-ES.md#roles-and-rights) | los roles, sus permisos, los modificadores, la matriz de permisos, las comprobaciones generadas |
| **X. Red** | [Configuraciones de red](MANUAL.es-ES.md#network-configurations) · [Cifrado y autenticación](MANUAL.es-ES.md#encryption-and-authentication) | transportes, establecimiento de la conexión, cifrado y autenticación |

**AI.md, para asistentes de IA.** [AI.md](AI.md) contiene los hechos de MANUAL.md en una forma compacta para modelos de IA. Si usas
un asistente de IA con AdHoc, dile que lea AI.md. Su índice permite que el asistente lea solo las secciones que necesita.

<a id="code-releases-and-forums"></a>
### Código, versiones y foros

- [`AdhocProtocol.cs`](AdhocProtocol.cs): el protocolo del propio AdHoc, como una descripción de AdHoc. Contiene la conexión de
  AdHocAgent con el generador y las demás conexiones de AdHocAgent. Es una descripción real y completa que puedes leer.
- [`src/Meta.cs`](src/Meta.cs): el vocabulario de una descripción. Contiene todas las interfaces y todos los atributos que puedes usar.
- [Releases](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases): las descargas de AdHocAgent.
- [Discusión Sign-Up](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up): obtén aquí tu UUID volátil personal.
- [Convertidores al protocolo AdHoc](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol): convierten esquemas de otros
  lenguajes en descripciones de AdHoc. La lista completa está [en Primeros pasos](#start-from-a-schema-you-already-have).
- Foros para preguntas e ideas: [AdHocAgent y general](https://github.com/AdHoc-Protocol/AdHoc-protocol/discussions) ·
  [Generador de TypeScript](https://github.com/AdHoc-Protocol/InTS/discussions) · [Generador de Java](https://github.com/AdHoc-Protocol/InJAVA/discussions) ·
  [Generador de C#](https://github.com/AdHoc-Protocol/InCS/discussions)
