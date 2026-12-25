[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja-JP.md) | 한국어 | [Deutsch](README.de-DE.md) | [Français](README.fr-FR.md) | [Español](README.es-ES.md) | [Italiano](README.it-IT.md) · [매뉴얼](MANUAL.ko-KR.md)

<a id="adhoc"></a>
# AdHoc

**시스템 전체를 C# 파일에 기술하세요. AdHoc은 사용자가 선택한 언어로 사용자 프로젝트의 네트워크 코드를 생성합니다.**

AdHoc은 바이너리 프로토콜용 코드 생성기입니다. AdHoc 명세는 메시지만이 아니라 시스템 전체의 네트워크 계층을 선언합니다.
아래의 상점에는 TypeScript와 C#으로 된 클라이언트, Java로 된 서버, 로그인, 잃어버리면 안 되는 주문, ping이 있습니다.

```csharp
using org.unirail.Meta;

namespace com.my.company
{
    public interface Shop                                  // 프로젝트: 시스템 하나
    {
        /// <see cref="InTS"/>
        /// <see cref="InCS"/>
        struct Client : Host                               // 프로그램 하나, TypeScript와 C#으로 생성
        {
            public class Login { string token; long session; } // session: 처음에는 0, 그 다음에는 Welcome에서 받은 값

            public class Order
            {
                long                  item;
                [MinMax(1, 100)] byte quantity;            // 값 100개: 와이어에서 7비트
                string                note;                // 모든 문자열처럼 선택 사항
            }
        }

        /// <see cref="InJAVA"/>
        struct Server : Host                               // 프로그램 하나, Java로 생성
        {
            public class Welcome  { long session; }        // 소켓을 잃은 뒤 제시하는 ID
            public class Accepted { long item; }
            public class Catalog  { [S(1_000_000_000), Zstd, ChaCha20] Stream photos; } // 최대 1 GB, 압축, 암호화
        }

        class Ping { long stamp; }
        class Pong { long stamp; }

        [Resumable(30 * 60)]                               // 연결을 잃은 클라이언트는 30분 안에 돌아올 수 있음
        interface Link : Connects<Client, Server>          // 연결: Client는 왼쪽, Server는 오른쪽
        {
            [L____________<Shopping, Client.Login>]        // Start: 클라이언트가 로그인하고, 양쪽이 Shopping으로 이동
            struct Start { }

            [l____________<Client.Order>]                  // Shopping: 주문은 개수 제한 없음, 상태는 그대로
            [____________r<(Server.Welcome, Server.Accepted, Server.Catalog)>] // 서버가 환영하고, 확인하고, 사진을 보냄
            struct Shopping { }

            (L____________, Pong) ping(Ping req);          // RPC: 클라이언트가 요청하고, 서버가 응답

            interface Orders : Resumable<Client, Client.Order> { } // 소켓을 잃어도 주문은 한 번, 순서대로 도착
        }
    }
}
```

이 파일의 각 클래스는 **pack**(메시지를 가리키는 AdHoc 용어)이고, 각 `struct ... : Host`는 프로그램입니다. 이 파일 하나에서
AdHoc은 다음을 생성합니다:

- **프로그램 두 개, 언어 세 개.** TypeScript와 C#으로 된 `Client`, Java로 된 `Server`를 받습니다. 각 프로그램은 pack, pack을
  쓰고 읽는 코드, 연결과 그 연결의 대화를 받습니다. AdHocAgent는 코드를 사용자 프로젝트에 배포하고, 새 세대마다 다시 생성된
  파일 안에 사용자가 작성한 코드를 유지합니다.
- **순서를 어길 수 없는 대화.** 양 끝은 생성된 같은 상태 머신을 실행합니다. `Start`에서는 클라이언트만 보낼 수 있고,
  `Login`만 보낼 수 있습니다. 현재 상태가 pack을 허용하지 않으면 그 pack은 보내기 전에 거부됩니다.
- **와이어에 필드 이름 없음.** note가 없는 `Order`는 ID 뒤에 10바이트이며, 필드 이름도 태그도 없습니다. `quantity`는 가능한
  값이 100개이므로 7비트를 사용합니다. 센서 측정값 하나는 텍스트 요청과 그 회신으로 162바이트를 차지하지만, AdHoc에서는
  15바이트뿐입니다([와이어에서 더 적은 바이트](#fewer-bytes-on-the-wire)).
- **소켓을 잃어도 주문은 잃지 않음.** 세션은 클라이언트가 다시 연결하고 로그인할 때까지 최대 30분 동안 기다립니다. 서버의
  `Login` 처리기가 `reclaim` 메서드를 호출하고, 대화는 `Shopping`에서 계속됩니다. 각 `Order`는 전송 중에 잃어버린 주문이라도
  서버에 한 번, 순서대로 도착합니다.
- **메시지 전체를 위한 바이트 배열 없음.** 생성된 코드는 각 pack을 소켓의 송신 버퍼에 직접 쓰고 수신 버퍼에서 직접 읽으며,
  한 번에 한 부분씩 처리합니다. 어느 쪽도 직렬화된 pack 전체를 위한 메모리를 할당하지 않으므로, 256바이트(최소 크기) 버퍼로
  어떤 크기의 pack이든 운반할 수 있습니다. `Catalog.photos` 필드는 연결의 고정 버퍼 두 개를 사용하여 사용자의 데이터 소스에서
  사용자의 데이터 싱크로 최대 1 GB를 보냅니다. 그동안 클라이언트의 주문은 반대 방향으로 계속 갑니다.
- **특성 두 개로 압축과 암호화.** `[Zstd, ChaCha20]` 특성은 사진에 단계 두 개를 붙입니다. 바이트가 버퍼를 지나가는 동안
  Zstd가 한 부분씩 압축하고, 이어서 ChaCha20 알고리즘이 암호화합니다. 수신기는 두 단계를 역순으로 수행합니다. 암호화
  알고리즘은 세션의 키링에서 키를 가져오고, 사용자 코드가 같은 키를 양쪽에 미리 추가합니다. ChaCha20만으로는 바이트를 인증하지
  않으므로, 인증된 레코드가 필요하면 연결에 `[ChaCha20]` 대신 `[Noise]`를 붙이세요. 최대 787바이트인 `Order`처럼 짧은 pack에
  `[Zstd]`를 붙이면, AdHocAgent는 경고와 함께 압축 단계를 제거합니다. 이렇게 짧은 pack에서는 압축이 비용만 늘립니다.
- **대화와 나란히 있는 호출.** `ping`은 요청과 그 회신을 한 줄로 선언합니다. 각 호출은 별도의 Actor로 실행되므로, 여러 호출이
  동시에 진행될 수 있습니다. 각 `Pong`은 요청을 보낸 코드로 갑니다.

명세는 각 쪽이 보내는 것만 선언하고, 각 쪽은 다른 쪽이 보낼 수 있는 것을 받습니다. 받은 pack이 무엇을 뜻하는지, 대화가 어떤
상태에 들어갈 때 무엇이 시작되는지는 사용자 코드가 정의합니다. 바이트를 옮기는 코드는 모두 AdHoc이 생성합니다.

다음 기능은 각각 명세에 한 줄만 더 있으면 됩니다:

- 전달이 보장된 pack을 쓰는 UDP,
- 운반하는 내용을 읽지 못하는 릴레이,
- 파싱하지 않는 바이트를 보관하는 저장소,
- 여러 서비스를 위한 포트 하나.

[더 이상 작성하지 않는 코드](#the-code-you-no-longer-write)를 참조하세요.

AdHocAgent는 사용자가 제공한 명세 파일을 검사하고, 명세에 오류가 없을 때까지 아무것도 보내지 않습니다. 생성기는 클라우드
서비스이며, 각 프로그램의 코드를 명세가 그 프로그램에 선택한 각 언어로 작성합니다. 언어는 C++, Rust, C#, Java, Go,
TypeScript, Swift, C, Dart, Python입니다. 요청 시 같은 생성기를 사용자 네트워크 안의 장치로 받을 수도 있습니다. 그러면 명세와
생성된 코드가 사용자 네트워크 안에 머뭅니다.

**이 페이지:** [출발점 고르기](#where-to-start) · [시작하기](#getting-started) ·
[AdHoc이 해결하는 문제](#what-adhoc-solves) · [AdHoc의 구성](#how-adhoc-is-organized) ·
[HTTP가 아닌 바이너리 프로토콜을 쓰는 이유](#why-a-binary-protocol-not-http) · [비용이 거의 없는 pack](#packs-that-cost-almost-nothing) ·
[가상 연결](#virtual-connections-through-hosts-that-cannot-read) · [명세에서 코드를 생성하는 이유](#why-generate-code-from-a-description) ·
[바로 쓰는 해법](#ready-solutions) · [기능](#capabilities) · [AdHoc이 맞지 않는 경우](#when-adhoc-is-not-the-right-tool) ·
[자세히 알아보기](#learn-more)

**전체 매뉴얼:** [MANUAL.md](MANUAL.ko-KR.md). 매뉴얼은 명세를 작성하는 방법, 생성기가 명세로 만드는 것, 생성된 코드가 런타임에
동작하는 방식을 설명합니다.

<a id="where-to-start"></a>
## 출발점 고르기

*경험에 따라 고르는 네 가지 시작 방법*

<details>
<summary>네트워크 프로그래밍이 처음인 경우</summary>

프로그램끼리 서로 보내는 것을 기술합니다. C# 클래스가 pack을 선언하고, 특성이 누가 무엇을 언제 보내는지 선언합니다. 소켓
루프, 파서, 재연결 코드는 전혀 작성하지 않고, 프로그램이 받은 데이터로 하는 일만 작성합니다. 아래의
[시작하기](#getting-started)는 빈 폴더에서 생성된 코드까지 다섯 단계로 안내합니다. 이어서
[AdHoc의 구성](#how-adhoc-is-organized)은 그림 세 개로 결과를 설명하고, 위의 상점을 한 줄씩 살펴봅니다.

</details>

<details>
<summary>네트워크 코드를 직접 작성해 본 경우</summary>

언어마다 만드는 직렬화기, 디스패치 switch, 요청 ID, 재연결과 재전송을 위한 큐, 청크 분할, 포트 앞의 라우터를 알고 있을
것입니다. [더 이상 작성하지 않는 코드](#the-code-you-no-longer-write)는 각 부분을 교체하는 한 줄을 보여 줍니다.
[런타임](#the-runtime-generated-code-on-two-buffers-per-connection)은 생성된 코드가 실행되는 방식을 보여 줍니다. 연결마다 고정
버퍼 두 개를 쓰고, 방향마다 한 번에 이벤트 하나를 처리합니다. [HTTP가 아닌 바이너리 프로토콜을 쓰는 이유](#why-a-binary-protocol-not-http)는
바이트를 텍스트 프로토콜과 비교합니다. [AdHoc이 맞지 않는 경우](#when-adhoc-is-not-the-right-tool)는 AdHoc이 하지 않는 일을
밝힙니다.

</details>

<details>
<summary>마이크로컨트롤러용 펌웨어를 작성하는 경우</summary>

C, C++ 또는 Rust로 작성한 호스트는 운영 체제가 없어도 마이크로컨트롤러에서 실행됩니다. 이 호스트는 런타임 라이브러리의 직렬화
코어만 가져가고, 네트워크 부분은 포함하지 않습니다. 자체 UART, 무선 또는 네트워크 스택 위에서 pack, 상태가 있는 대화, 역할과
권한을 얻습니다. 호스트는 명세가 사용하는 것에 대한 코드만 받습니다. 예를 들어 문자열 필드가 없는 pack에는 문자열 코드가
없습니다. [마이크로컨트롤러의 호스트](MANUAL.ko-KR.md#hosts-on-microcontrollers)는 빌드 설정, 자체 전송 계층, 코드 크기를
설명합니다. [직렬 링크](#serial-links-framing-that-recovers-after-a-damaged-byte)는 손상된 바이트 뒤에 복구되는 프레이밍을
보여 줍니다.

</details>

<details>
<summary>Protocol Buffers, Avro, OpenAPI 또는 비슷한 schema를 사용하는 경우</summary>

메시지를 다시 작성하지 마세요.
[변환기](#start-from-a-schema-you-already-have)가 사용자의 schema를 출발점으로 쓸 수 있는 AdHoc 명세로 바꿉니다. 변환기가
있는 형식은 다음과 같습니다: OpenAPI와 Swagger, Protocol Buffers와 gRPC, Thrift, Avro, FlatBuffers, ASN.1, FIX, ROS 2, MAVLink,
DSDL, CRSF/MSP, CAN DBC, Matter, LwM2M.

</details>

AdHoc은 이 형식들을 확장하지 않으며, 같은 종류의 또 다른 형식도 아닙니다. 메시지 schema는 메시지만 기술합니다.
메시지를 인코딩하기 전과 후의 다른 모든 처리는 사용자 코드나 다른 프레임워크에 남습니다. AdHoc 명세는 이 처리도 선언하며,
생성기가 그 코드를 작성합니다:

| | 메시지 schema | AdHoc 명세 |
|:--|:--|:--|
| **기술하는 것** | 메시지, 그리고 메시지를 운반하는 호출 | 시스템 전체: 메시지, 프로그램과 그 언어, 프로그램 사이의 연결, 각 연결의 대화, 전달 규칙 |
| **생성되는 것** | 각 메시지의 인코딩, 그리고 호출 스텁 | 각 프로그램의 네트워크 계층: 전송 계층, 디스패치, 대화의 상태 머신, 세션, 전달 보장, 스트림, 압축과 암호화, 릴레이, 공유 포트.<br>AdHocAgent는 이 코드를 사용자 프로젝트에 배포하고 사용자 코드를 유지합니다. |
| **메시지 순서** | schema에 포함되지 않음 | 양 끝을 위해 생성되는 상태 머신 하나. 차례가 아닌 메시지는 보내기 전에 거부됩니다. |
| **연결 끊김** | schema에 포함되지 않음 | 세션이 기다렸다가 계속됩니다. 사용자가 선택한 pack은 한 번, 순서대로 도착합니다. |
| **와이어에서** | 형식이 정함: 태그가 붙은 필드, 텍스트, 또는 읽는 쪽이 가지고 있어야 하는 schema | 값만 있음. 각 값은 선언된 범위에 필요한 비트에 들어갑니다 |
| **메시지를 위한 메모리** | 메시지 전체. 보내기 전에 바이트 배열로 직렬화하고, 디코딩하기 전에 전체를 모읍니다 | 직렬화된 메시지를 위한 메모리는 없음. pack은 256바이트까지 작을 수 있는 버퍼를 통해 부분 단위로 소켓 버퍼에 쓰이고 소켓 버퍼에서 읽힙니다. |
| **새 버전** | 메시지가 제자리에서 바뀜 | 새 세대는 새 호스트입니다. 이전 호스트는 자신의 프로토콜을 유지하고, 두 호스트는 포트 하나를 함께 쓸 수 있습니다. |

메모리 행은 와이어 행만큼 중요합니다. Protocol Buffers와 비슷한 형식에서는 메시지가 전달되는 동안 메모리에 두 번 있습니다.
한 사본은 객체이고, 다른 사본은 객체를 직렬화해 넣거나 객체를 파싱해 내는 바이트 배열 전체입니다. AdHoc에서는 pack 객체만
있고, 그 바이트는 한 번에 한 부분씩 소켓 버퍼를 지나갑니다
([런타임](#the-runtime-generated-code-on-two-buffers-per-connection)). pack이
[사용자 자체 데이터 구조](#packs-without-implementation-straight-into-your-own-structures)에서 읽으면 pack 객체는 아예 없습니다.

메시지 schema는 메시지만 선언하므로, 변환된 schema는 출발점일 뿐입니다. 그 메시지는 pack이 됩니다. 그 다음 사용자가 원본
schema가 선언할 수 없는 것을 추가합니다: 호스트와 그 언어, 연결, 각 대화의 상태, 세션, 변환 체인.

표의 마지막 행은 한계이기도 합니다. AdHoc은 pack을 제자리에서 바꾸지 않습니다. 새 버전은 새 호스트이며, 이 방식은 사용자가
아는 클라이언트에만 통합니다. 메시지가 바뀌는 동안 사용자가 모르는 클라이언트도 계속 동작해야 한다면
[AdHoc이 맞지 않는 경우](#when-adhoc-is-not-the-right-tool)를 참조하세요.

<a id="getting-started"></a>
## 시작하기

다음 다섯 단계는 빈 폴더에서 사용자 프로젝트 안의 생성된 코드까지 안내합니다. 각 단계는 그 단계를 자세히 설명하는
`GETTING_STARTED.md` 가이드의 단계로 연결되며, 그림은 그 가이드의 단계 번호를 사용합니다.

![첫 실행을 번호가 붙은 단계의 U자 모양으로 나타낸 그림. 위쪽 줄은 왼쪽에서 오른쪽으로 갑니다. 2단계: 휘발성 UUID를 붙인 AdHocAgent 명령은 그 UUID를 실행 파일 옆의 AdHocAgent.toml에 PersonalVolatileUUID로 저장합니다. 4단계: 명세 프로젝트 폴더에서 인수 없이 AdHocAgent를 실행합니다. AdHocAgent는 템플릿 MyProtocolDescription.cs를 그 폴더에 쓰지만, 같은 이름의 파일을 덮어쓰지는 않습니다. 5단계: 프로토콜을 작성합니다. IDE에서 그 파일을 편집합니다: pack과 그 필드, 호스트와 그 언어, 연결, 상태, 분기. IDE는 입력하는 동안 C#을 검사합니다. 화살표 하나가 오른쪽을 따라 아래쪽 줄로 내려가며, 아래쪽 줄은 오른쪽에서 왼쪽으로 갑니다. 6단계: AdHocAgent MyProtocolDescription.cs(파일의 폴더를 붙이거나 붙이지 않고)는 명세에 번호 테이블을 추가합니다. 수신 폴더 MyProtocolDescription을 .description과 InCS, InJAVA, InTS 안의 호스트 폴더로 채웁니다. 그 다음 MyProtocolDescription.md를 쓰고 멈춥니다. 메모 하나는 AdHocAgent가 UUID 형식의 인수는 UUID로, 다른 인수는 모두 파일로 읽는다고 알려 줍니다. AdHocAgent는 없는 파일을 보고합니다. 7단계: {projects}/server/protocol/로 가는 라우트를 추가하고, 사용하지 않는 호스트에는 진입 금지 표시를 추가합니다. 그러면 AdHocAgent MyProtocolDescription.md가 호스트의 gen, lib, LICENSE-GRANT.md를 그 폴더에 복사합니다. 그 폴더는 생성된 코드 전용입니다.](docs/img/dev-02-first-run.ko-KR.svg)

1. **설치.** .NET 10 SDK와 C# IDE를 설치하세요. 그 다음 명령 하나로 AdHocAgent를 설치하세요:
   - Linux와 macOS에서: `curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash`
   - Windows의 PowerShell에서: `irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex`

   [릴리스 페이지](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)에서 미리 만든 빌드를 내려받거나, 이 리포지토리에서
   AdHocAgent를 빌드할 수도 있습니다.
   → [1단계](GETTING_STARTED.ko-KR.md#step-1-install-net-and-adhocagent)
2. **개인 휘발성 UUID 받기.**
   [Sign-Up Discussion](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up)에 메시지를 게시하세요. 그러면
   사용자의 프라이빗 리포지토리 초대장이 GitHub 이메일 주소로 오고, 그 리포지토리에 휘발성 UUID가 표시됩니다. UUID를 한 번
   저장하세요: `AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`. → [2단계](GETTING_STARTED.ko-KR.md#step-2-get-your-personal-volatile-uuid)
3. **명세 프로젝트 만들기와 템플릿 받기.** AdHoc 어휘를 아는 C# 클래스 라이브러리를 만드세요. 이렇게 하려면
   [`Meta.cs`](src/Meta.cs) 파일을 라이브러리에 추가하거나 `AdHocAgent.dll` 참조를 추가하세요. 그러면 IDE가 입력하는 동안
   명세를 검사합니다. 프로젝트 폴더에서 인수 없이 `AdHocAgent`를 실행하세요. AdHocAgent는 템플릿 `MyProtocolDescription.cs`
   파일을 쓰지만, 같은 이름의 파일을 덮어쓰지는 않습니다. 템플릿은 변경 없이 모든 검사를 통과합니다.
   → [3단계](GETTING_STARTED.ko-KR.md#step-3-create-the-description-project), [4단계](GETTING_STARTED.ko-KR.md#step-4-get-the-template)
4. **프로토콜 작성.** pack과 그 필드, 호스트와 그 언어, 상태와 분기가 있는 연결을 선언하세요. IDE는 입력하는 동안 C#을
   검사합니다. AdHoc 규칙은 다음 단계에서 AdHocAgent가 검사합니다.
   → [5단계](GETTING_STARTED.ko-KR.md#step-5-compose-your-protocol)
5. **생성과 배포.** `AdHocAgent .\MyProtocolDescription.cs` 명령을 실행하세요. AdHocAgent는 명세를 검사하고, 번호 테이블을
   추가하고, 명세를 업로드하고, 각 호스트의 코드를 받습니다. 첫 실행에서는 지침 파일 `MyProtocolDescription.md`도 쓰고
   멈춥니다. 이 파일에서 사용하는 각 호스트의 줄 끝에 라우트를 추가하세요. 라우트는 사용자 프로젝트의 폴더를 가리키는
   Markdown 링크입니다. 다른 호스트의 줄 끝에는 `⛔` 표시를 추가하세요:

   ```markdown
   - 📁[InCS](/{work}/MyProtocolDescription/InCS)
   	- 📁[Client](/{work}/MyProtocolDescription/InCS/Client) ⛔
   	- 📁[Server](/{work}/MyProtocolDescription/InCS/Server) [](/{projects}/server/protocol/)
   ```

   그 다음 `AdHocAgent .\MyProtocolDescription.md` 명령을 실행하세요. AdHocAgent는 `Server`의 `gen`, `lib`, 라이선스 파일을
   `{projects}\server\protocol\` 폴더에 복사합니다. `protocol/gen`과 `protocol/lib` 폴더를 빌드의 소스 폴더에 추가하세요. 이후로는
   생성할 때마다 같은 라우트로 배포합니다. → [6단계](GETTING_STARTED.ko-KR.md#step-6-generate-the-first-code),
   [7단계](GETTING_STARTED.ko-KR.md#step-7-deploy-the-first-code-into-your-project)

> [!IMPORTANT]
> - AdHocAgent에는 명세 파일만 주세요. `Meta.cs` 파일은 주지 마세요. 어휘가 AdHocAgent에 내장되어 있습니다.
> - 각 호스트를 생성된 코드만 담는 폴더(예: 소스 옆의 `protocol` 폴더)로 라우팅하세요.

<a id="start-from-a-schema-you-already-have"></a>
### 이미 있는 schema에서 시작하기

다른 schema 언어가 이미 메시지를 기술하고 있다면 변환기에서 시작하세요. AdHoc-Protocol 조직에는 그런 schema를 AdHoc 명세로
바꾸는 [바로 쓰는 변환기](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol)가 있으며, 각 변환기는 별도의 오픈 소스
리포지토리입니다. 4단계에서 템플릿 대신 그 결과를 사용하세요. 결과는 완성된 프로토콜이 아니라 직접 다듬어 나갈 출발점입니다.
변환기가 작성한 내용을 살펴본 다음, 원본 schema가 선언할 수 없는 것(예: 호스트와 언어, 연결 상태, 세션, 변환 체인)을
추가하세요.

| 변환기 | 읽는 것 | 이런 schema가 쓰이는 곳 |
|:--|:--|:--|
| [OpenAPI-to-AdHoc](https://github.com/AdHoc-Protocol/OpenAPI-to-AdHoc) | OpenAPI 3.x와 Swagger 2.0 문서 | REST API |
| [Protobuf-to-AdHoc](https://github.com/AdHoc-Protocol/Protobuf-to-AdHoc) | Protocol Buffers `.proto`와 gRPC 서비스 | RPC 서비스 |
| [Thrift-to-AdHoc](https://github.com/AdHoc-Protocol/Thrift-to-AdHoc) | Apache Thrift IDL | 서비스, Hadoop 스택 |
| [Avro-to-AdHoc](https://github.com/AdHoc-Protocol/Avro-to-AdHoc) | Apache Avro schema와 프로토콜(`.avsc`, `.avpr`) | 데이터 파이프라인, Kafka |
| [FlatBuffers-to-AdHoc](https://github.com/AdHoc-Protocol/FlatBuffers-to-AdHoc) | FlatBuffers schema(`.fbs`) | 게임, Apache Arrow |
| [ASN1-to-AdHoc](https://github.com/AdHoc-Protocol/ASN1-to-AdHoc) | ASN.1 모듈(X.880 연산 포함) | 통신, PKI, X.500 |
| [FIX-to-AdHoc](https://github.com/AdHoc-Protocol/FIX-to-AdHoc) | FIX SBE schema와 QuickFIX 사전 | 전자 거래 |
| [ROS2-to-AdHoc](https://github.com/AdHoc-Protocol/ROS2-to-AdHoc) | ROS 2 `.msg`, `.srv`, `.action` 인터페이스 | 로보틱스 |
| [MAVLink-to-AdHoc](https://github.com/AdHoc-Protocol/MAVLink-to-AdHoc) | MAVLink 방언 XML | 드론, 비행 스택 |
| [DSDL-to-AdHoc](https://github.com/AdHoc-Protocol/DSDL-to-AdHoc) | OpenCyphal과 DroneCAN DSDL | 차량 버스 |
| [CRSF-MSP-to-AdHoc](https://github.com/AdHoc-Protocol/CRSF-MSP-to-AdHoc) | CRSF와 MSP 펌웨어 헤더 | RC 링크, 비행 컨트롤러 |
| [DBC-to-AdHoc](https://github.com/AdHoc-Protocol/DBC-to-AdHoc) | Vector CAN 데이터베이스(`.dbc`) | 자동차 CAN 버스 |
| [Matter-to-AdHoc](https://github.com/AdHoc-Protocol/Matter-to-AdHoc) | Matter(CSA) 클러스터 XML | 스마트 홈 장치 |
| [LwM2M-to-AdHoc](https://github.com/AdHoc-Protocol/LwM2M-to-AdHoc) | OMA LwM2M 객체 XML | IoT 장치 관리 |

모든 변환기에는 GitHub 토픽 [`adhoc-converter`](https://github.com/topics/adhoc-converter)가 붙어 있습니다.
→ MANUAL: [다른 schema 언어로 된 명세](MANUAL.ko-KR.md#descriptions-from-other-schema-languages)

<a id="what-adhoc-solves"></a>
## AdHoc이 해결하는 문제

*네트워크 시스템이 자체 로직 외에 필요로 하는 코드, 그리고 이 코드를 교체하는 선언*

네트워크 시스템 코드의 대부분은 비즈니스 로직이 아니라 데이터를 옮기는 코드입니다:

- 언어마다 있는 직렬화기와 파서,
- 연결마다 있는 디스패치 switch,
- 메시지가 지금 도착해도 되는지 확인하는 검사,
- 재연결과 재생,
- 데이터를 잃는 링크에서의 재전송,
- 포트 앞의 라우터,
- 버전별 분기 코드,
- 파싱한 뒤 다시 인코딩하는 프록시,
- 메모리에 비해 너무 큰 페이로드를 위한 청크 분할.

프로그래머는 이 코드를 모두 직접, 각 쪽과 각 언어마다 따로 작성하며, 양쪽을 맞춰 주는 것은 프로그래머의 규율뿐입니다.
AdHoc에서는 필요한 것을 선언하면, 생성기가 각 쪽과 각 언어에 맞게 이 코드를 작성합니다.

![직접 작성하는 배관 코드와 AdHoc 선언의 비교. 왼쪽에는 블록 열한 개로 된 높은 회색 더미가 있고, 제목은 “직접 작성 - 메시지마다, 쪽마다, 언어마다”입니다. 더미 뒤에는 조금씩 어긋난 사본 두 개가 있습니다. 더미에는 언어마다 탭이 있습니다: C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart, Python. 블록은 위에서 아래로 다음과 같습니다. 메시지마다 인코더와 디코더. 디스패치 switch와 “이것이 지금 도착해도 되는가?” 플래그. 상관 ID와 대기 중인 호출의 맵. 재연결, 세션 복원, 재전송 큐. 순서 번호, 확인 응답, 재전송 윈도. 큰 페이로드를 위한 청크 분할과 임시 파일. 압축 래퍼와 암호화 래퍼. 복호화하고 디코딩한 뒤 다시 인코딩하는 저장소. 파싱하고 키를 보관하는 프록시. 앞단의 라우터, 또는 서비스마다 포트 하나. if (version >= 3) 분기가 있는 버전 필드. 더미 아래의 메모는 이 모든 것이 각 연결의 양쪽만큼 곱해지고 직접 맞춰 유지된다고 말합니다. 오른쪽에는 제목이 “한 번 선언 - 명세에 한 줄”인 주황색 카드가 있습니다. 카드에는 블록마다 한 줄이 있고, 화살표가 각 블록을 그 줄에 연결합니다. 줄은 다음과 같습니다. class Order { [MinMax(1, 100)] byte quantity; }. [L____________<Shopping, Login>] struct Start { }. (L____________, Pong) ping(Ping req). [Resumable(30 * 60)] 및 Resumable<Client, Order>. [UDP<Samples>(10 * 60)]. [S(200_000)] Stream feed. [Zstd, ChaCha20]. [ToStream<FromCamera>] Snapshot snapshot. VirtuallyConnects<Operator, Fleet, Edge>. Multiplex<(Telemetry, TelemetryV2, Console)>. struct VehicleV2 : Host, 새 세대. 화살표 하나가 카드에서 아래쪽의 노란색 띠로 갑니다. 띠에는 이렇게 적혀 있습니다: 각 호스트를 위해 그 호스트의 각 언어로 생성되며, 와이어의 바이트는 같습니다. 사용자 코드는 스마트 병합이 유지하는 주입 지점 안에서 pack이 무엇을 뜻하는지, 상태가 무엇을 시작하는지 정의합니다.](docs/img/readme-hand-vs-declared.ko-KR.svg)

<a id="the-code-you-no-longer-write"></a>
### 더 이상 작성하지 않는 코드

| 시스템에 필요한 것 | 직접 작성할 때 | AdHoc에서 선언 | 더 보기 |
|:--|:--|:--|:--|
| **모든 언어에서 바이트가 되는 메시지** | 메시지와 언어마다 인코더와 디코더를 만들고, 테스트로 서로 맞춰 유지 | `class Order { long item; [MinMax(1, 100)] byte quantity; }`: 각 호스트의 각 언어로 된 양 끝의 코드. `quantity`는 와이어에서 7비트를 사용합니다. | [설계된 바이트](#designed-bytes-encodings-that-follow-your-declarations) |
| **디스패치와 메시지 순서** | 양쪽에 타입 필드에 대한 switch, 그리고 각 처리기가 검사하는 플래그 | `[L____________<Shopping, Login>] struct Start { }`: 양 끝을 위해 생성되는 상태 머신 하나. 상태가 허용하지 않는 pack은 거부됩니다. | [대화](#conversations-connections-actors-states-rpc) |
| **요청과 회신** | 상관 ID, 대기 중인 호출의 맵, 정리 | `(L____________, Pong) ping(Ping req);`: 회신은 상태에 맞는지 검사된 뒤 요청을 보낸 코드로 갑니다 | [대화](#conversations-connections-actors-states-rpc) |
| **끊긴 연결** | 재연결, 세션 복원, 확인 응답, 재전송 큐, 중복 제거 | `[Resumable(30 * 60)]` 특성은 잃어버린 세션을 최대 30분 동안 일시 중단합니다. `Resumable<Client, Client.Order>` 선언은 주문이 한 번, 순서대로 도착하게 합니다. | [세션](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **손실이 있는 무선 링크** | 순서 번호, 확인 응답, 재전송 윈도 | `[UDP<Samples>(10 * 60)]`: UDP에서 샘플을 제외한 모든 pack의 전달이 보장됩니다 | [세션](#sessions-that-outlive-sockets-guaranteed-delivery-udp) |
| **크고 실시간인 페이로드** | 메모리에 올린 본문 전체, 임시 파일, 직접 하는 청크 분할 | `[S(200_000)] Stream feed;`: 선언한 상한(여기서는 200 000바이트)까지. 데이터는 사용자의 데이터 소스에서 연결의 고정 버퍼 두 개를 거쳐 사용자의 데이터 싱크로 가며, 메모리에 한꺼번에 있지 않습니다. | [스트림](#streams-any-size-through-fixed-buffers) |
| **압축과 암호화** | 각 호출 지점의 래퍼 코드 | pack, pack이나 문자열이나 `Stream`을 담는 필드, 또는 연결 전체에 붙이는 `[Zstd, ChaCha20]` | [변환 체인](#transform-chains-compression-and-encryption-as-attributes) |
| **저장소와 아카이브** | 복호화, 디코딩, 저장, 그리고 내보낼 때 다시 인코딩. 그 결과 저장소에 schema와 키가 필요합니다. | `[ToStream<FromCamera>] Snapshot snapshot;`: 저장소는 파싱하지 않는 원시 바이트를 받습니다. `[FromStream<…>]` 특성은 그 바이트를 다시 보내고, 반대쪽 끝은 `Snapshot`을 받습니다. | [Trim](#trims-stores-that-keep-bytes-they-never-parse) |
| **게이트웨이와 프록시** | 파싱한 뒤 다시 직렬화하고, 키를 보관하고, 변경할 때마다 다시 빌드해야 하는 프록시 | `VirtuallyConnects<Operator, Fleet, Edge>`: `Edge`에서 생성된 릴레이가 바이트를 디코딩하지 않고 전달합니다 | [가상 연결](#virtual-connections-and-relays-middle-tiers-that-cannot-read) |
| **포트 하나에 여러 서비스** | 앞단의 라우터, 또는 서비스마다 포트 하나 | `Multiplex<(Telemetry, TelemetryV2, Console)>`: 소켓의 첫 바이트가 연결을 선택합니다. `HTTP<Host>`를 넣으면 같은 포트가 브라우저용 페이지와 WebSocket도 처리합니다 | [다중화](#multiplexing-one-port-many-peers-many-generations) |
| **현장의 버전** | 버전 필드, 그리고 각 처리기의 `if (version >= 3)` | 새 세대는 자체 연결을 가진 새 호스트입니다. 이전 호스트는 동결된 상태로 남습니다. 두 호스트는 포트 하나를 사용합니다. | [발전](#evolution-a-new-generation-is-a-new-host) |
| **클러스터 자체 프로토콜** | 클러스터 서버 사이의 트래픽을 위한 두 번째 내부 프로토콜 | `Connects<Fleet, Fleet>`: 클라이언트와 나란히 있는 같은 타입의 호스트 두 개 | [바로 쓰는 해법 R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) |
| **재생성 후의 사용자 코드** | 새 버전마다 복사해 붙여 넣기, 그리고 어떤 수정이 어떤 프로그램을 망가뜨리는지 추측 | 주입 지점과 스마트 병합이 백업과 함께 사용자 코드를 유지합니다. `AdHocAgent .\MyProtocol.cs~` 명령은 수정이 영향을 미치는 호스트를 알려 줍니다. | [배포](#deployment-routes-smart-merge-backups) · [영향 보고서](#impact-report-which-hosts-an-edit-reaches) |

사용자는 다른 누구도 작성할 수 없는 코드만 작성합니다:

- 받은 pack이 무엇을 뜻하는지,
- 대화가 어떤 상태에 들어갈 때 무엇이 시작되는지,
- 시간 제한이 무엇을 하는지,
- 사용자 자체 데이터 구조.

AdHoc은 생성된 객체로 복사하지 않고 이 데이터 구조에서 직접 직렬화할 수도 있습니다
([호스트](#hosts-generated-objects-or-your-own-structures)).

pack은 네트워크 전용이 아닙니다. 연결을 통해 pack을 보내는 생성된 코드는 pack을 사용자 자체 저장 형식으로 쓰고 다시 읽을 수도
있습니다.

<a id="where-adhoc-pays-off"></a>
### AdHoc이 효과를 내는 곳

![세 세계에 적용된 같은 선언. 일상적인 문제를 담은 열이 세 개 있고, 각 문제에는 해당하는 바로 쓰는 해법의 번호가 있습니다. 1열은 장치와 현장이며, 장치에서는 C, C++, Rust, Go, C# 또는 Java를 씁니다. 바이트마다 무선 점유 시간이 듦(R13). 연결이 끊겨도 잃는 이벤트 없음(R4). 확실한 명령, 최신 샘플(R5). 세대, 버전 필드 없음(R2). 어떤 크기든 OTA 업데이트(R10). 작동 준비 상태일 때만 움직임(R14). 경보에 양보하는 비디오(R19). 다시 동기화되는 직렬 링크(R22). 2열은 백엔드와 클러스터이며, 서버는 TypeScript를 제외한 모든 언어로 작성합니다. 공개 포트 하나, 여러 서비스(R3). 같은 포트의 클러스터 프로토콜(R16). 저장소가 읽을 수 없는 바이트를 저장(R1). 한 번 압축하고 팬아웃(R11). 페이로드 없는 감사(R17). 각 역할은 자신의 메시지만 봄(R12). 사용자 데이터 구조로 수집(R15). pack 하나, 수신자 여럿(R20). 저장과 브로드캐스트를 동시에(R21). 3열은 앱과 브라우저이며, 클라이언트는 모든 언어로 작성합니다. 실시간 대시보드, 양방향 푸시(R7). 진행률, 취소, 기한이 있는 작업(R8). 임대가 있는 구독(R9). 방, 접속 상태, 교대(R18). 게이트웨이를 거치는 비공개 호스트(R6). 불안정한 네트워크에서도 살아남는 주문(R4). 비디오와 함께, 기다리지 않는 명령(R19). 각 플레이어에게 틱 하나(R20). 열 아래에서 주황색 막대(명세 하나, C# 파일 하나)가 노란색 막대(언어 열 개로 생성된 코드, 프로토콜 하나, 같은 바이트)에 연결됩니다. 노란색 막대는 세 열 모두에 연결됩니다. 각주는 이렇게 말합니다: 장치(펌웨어, 게이트웨이, 산업용 PC, 차량 컴퓨터)는 C, C++, Rust, Go, C# 또는 Java로 작성합니다. TypeScript 호스트는 항상 연결을 건 쪽입니다.](docs/img/readme-domains.ko-KR.svg)

같은 작은 선언 집합이 장치, 백엔드, 앱의 문제를 해결합니다. 아래의 각 문제에는 선언, 런타임 동작, 한계를 알려 주는
[바로 쓰는 해법](#ready-solutions)이 있습니다:

- **장치와 현장.** [아주 적은 바이트로 보내는 텔레메트리](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
  [셀룰러 연결이 끊겨도 잃지 않는 이벤트](#r4-a-client-that-never-loses-an-order-or-an-event) ·
  [중요한 pack의 전달을 보장하는 UDP](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
  [버전 필드 없는 펌웨어 세대](#r2-versioning-without-version-fields) ·
  [어떤 크기든 OTA 업데이트](#r10-files-media-and-ota-updates-of-any-size-resumable) ·
  [순서를 어기는 명령 없음](#r14-protocol-enforced-workflows-no-command-out-of-order). 장치 쪽에서 호스트는 펌웨어, 게이트웨이,
  산업용 PC, 차량 컴퓨터 또는 서비스용 노트북입니다. 호스트는 C, C++, Rust, Go, C# 또는 Java로 작성합니다.
- **백엔드와 클러스터.** [공개 포트 하나](#r3-one-public-port-for-many-services) ·
  [같은 포트의 클러스터 메시](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
  [읽을 수 없는 바이트를 보관하는 객체 스토리지](#r1-object-storage-that-keeps-bytes-it-cannot-read) ·
  [한 번만 압축하는 로그 브로커](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
  [페이로드를 보지 않는 감사 계층](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
  [필요한 것만 아는 호스트](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
  [사용자 자체 데이터 구조로 수집](#r15-ingest-straight-into-your-own-data-structures).
- **앱과 브라우저.** [실시간 대시보드](#r7-live-dashboards-and-consoles-in-the-browser) ·
  [오래 걸리는 작업](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
  [팬아웃 구독](#r9-fan-out-subscriptions-with-leases) ·
  [채팅과 협업](#r18-chat-and-collaboration-rooms-presence-turn-taking) ·
  [schema 업데이트가 필요 없는 게이트웨이](#r6-a-gateway-that-never-needs-a-schema-update).

AdHoc은 사용자가 배포하고 목록으로 만들 수 있는 피어 사이에서 많은 양의 데이터를 보내는 시스템을 위해 만들어졌습니다. 대표적인
사용 분야는 거래와 시장 데이터, 게임 서버, 텔레메트리와 IoT, 산업 및 과학 데이터 획득입니다. 그 밖의 대표적인 분야는 실시간
분석, 스트리밍 미디어, 통신, 백오피스 시스템, 서로 통신하는 서비스입니다. AdHoc 자체의 프로토콜(AdHocAgent와 생성기 사이의
연결)도 AdHoc 명세입니다: [`AdhocProtocol.cs`](AdhocProtocol.cs).
[AdHoc이 맞지 않는 경우](#when-adhoc-is-not-the-right-tool)는 AdHoc이 잘못된 선택인 곳을 밝힙니다.

<a id="how-adhoc-is-organized"></a>
## AdHoc의 구성

*파이프라인: **명세 → AdHocAgent → 생성기 → 호스트별 코드 → 배포 → 런타임** · 모델: **프로젝트 → 호스트 → 연결 →
Actor → 상태 → 분기 → pack → 필드 → 바이트***

그림 세 개가 AdHoc 전체를 설명합니다:

- 명세를 코드로 바꾸는 파이프라인,
- 명세의 각 부분을 보여 주는 모델,
- 생성된 코드가 실행되는 런타임.

세 그림 다음에는 완전한 명세 하나를 한 줄씩 설명합니다.

<a id="the-pipeline-a-description-in-code-for-every-host-out"></a>
### 파이프라인: 명세를 넣으면 모든 호스트의 코드가 나옴

![AdHoc 파이프라인을 U자 모양으로 나타낸 그림. 왼쪽은 사용자 컴퓨터, 오른쪽은 AdHoc 클라우드입니다. 위쪽 줄은 서버로 갑니다. 1: 명세 파일 MyProtocol.cs. .NET 프로젝트 안의 일반 C# 파일이며, IDE가 검사합니다. 2: AdHocAgent. Roslyn으로 파일을 컴파일하고 AdHoc 규칙을 검사합니다. 첫 오류에서 멈추며, 번호 테이블을 파일에 다시 씁니다. 레이블이 “업로드: 명세 + UUID”인 화살표가 클라우드로 갑니다. 그 메모는 “명세가 통과할 때까지 아무것도 사용자 컴퓨터를 떠나지 않음”이라고 말합니다. 3: 생성기, 클라우드 서비스. 각 호스트를 위해 그 호스트의 각 언어로, C부터 Python까지 언어 열 개로 코드를 만듭니다. 아래쪽 줄은 돌아옵니다. 4: 수신 폴더. 언어마다, 호스트마다 폴더가 하나씩 있습니다. 호스트 폴더에는 gen, lib, demo가 있습니다. 5: 배포. MyProtocol.md가 제어합니다. 파일을 사용자 폴더로 라우팅하고, 스마트 병합으로 사용자 코드를 유지하며, 복원 스크립트가 있는 백업을 만듭니다. 6: 사용자 프로젝트. 각 프로젝트는 gen, lib, 사용자 코드로 빌드합니다. 점선 화살표 하나가 사용자 프로젝트에서 명세로 돌아가며, 텍스트는 “명세가 바뀌었나요? 2~5단계를 다시 실행하세요”입니다. 아래쪽 런타임에서는 C#으로 된 Server와 TypeScript로 된 Client가 연결을 통해 서로 pack을 바이트로 보냅니다. 색은 소유자를 나타냅니다: 주황색은 사용자, 회색은 AdHocAgent, 보라색은 AdHoc 서비스, 노란색은 생성된 것입니다.](docs/img/dev-01-pipeline.ko-KR.svg)

| 단계 | 위치 | 일어나는 일 |
|:--|:--|:--|
| **1. 명세** | 사용자 IDE | .NET 프로젝트 안의 일반 C# 파일입니다. [`Meta.cs`](src/Meta.cs)의 AdHoc 어휘(`Host`, `Connects<L, R>`, 분기 특성, 필드 특성)로 작성합니다. IDE는 입력하는 동안 이 파일을 컴파일하고 검사합니다. |
| **2. AdHocAgent** | 사용자 컴퓨터 | AdHocAgent는 Roslyn으로 명세를 컴파일하고, 모든 AdHoc 규칙에 맞는지 검사하며, 첫 오류에서 멈춥니다. 명세에 오류가 없을 때까지 사용자 컴퓨터에서 아무것도 보내지 않습니다.<br>AdHocAgent는 **번호 테이블**도 파일에 다시 씁니다: pack, 호스트, 연결, Actor, 상태의 식별 번호입니다. |
| **3. 생성기** | AdHoc 클라우드, 또는 요청 시 사용자 네트워크 안의 장치 | AdHocAgent는 개인 휘발성 UUID로 로그인하고 명세를 업로드합니다. 생성기는 각 호스트의 코드를 그 호스트의 각 언어로 작성합니다.<br>장치는 같은 생성기를 실행하며, 명세와 생성된 코드는 사용자 네트워크 안에 머뭅니다. |
| **4. 수신 폴더** | 사용자 컴퓨터 | 언어마다 폴더가 하나(`InCS`, `InJAVA`, `InTS`) 있고, 그 안에 해당 언어의 호스트마다 폴더가 하나씩 있습니다. 호스트 폴더에는 `gen/`(프로토콜 코드), `lib/`(런타임 라이브러리), `LICENSE-GRANT.md`가 있습니다. |
| **5. 배포** | 사용자 프로젝트 | Markdown 지침 파일이 받은 파일을 사용자 프로젝트로 라우팅합니다. **스마트 병합**은 **주입 지점** 안의 사용자 코드를 새 파일로 옮깁니다. 배포가 파일을 덮어쓰거나 삭제하기 전에, AdHocAgent는 그 파일의 백업 사본을 복원 스크립트와 함께 만듭니다. |
| **6. 런타임** | 사용자 프로그램 | 각 호스트는 사용자의 프로그램입니다. 생성된 코드, 런타임 라이브러리, 사용자 코드로 빌드합니다. |

명세가 바뀌면 2~5단계를 다시 수행하세요. 그 전에 `AdHocAgent .\MyProtocol.cs~` 명령으로 변경이 영향을 미치는 호스트를 알 수
있습니다([영향 보고서](#impact-report-which-hosts-an-edit-reaches)).

→ MANUAL: [파이프라인](MANUAL.ko-KR.md#the-pipeline-from-a-description-to-running-code) · [AdHocAgent](MANUAL.ko-KR.md#adhocagent) ·
[AdHoc이 호스트마다 생성하는 것](MANUAL.ko-KR.md#what-adhoc-generates-for-each-host) ·
[배포와 스마트 병합](MANUAL.ko-KR.md#deployment-and-smart-merge)

<a id="the-model-nine-layers-from-the-project-down-to-the-bytes"></a>
### 모델: 프로젝트부터 바이트까지 아홉 계층

![AdHoc 모델을 위에서 아래로 아홉 계층의 사다리로 나타낸 그림. 각 계층은 그 계층을 선언하는 C# 구문을 보여 줍니다. 프로젝트: interface Telemetry, 시스템 전체. 호스트: struct Sensor : Host, 프로그램 하나와 그 언어. 연결: interface Link : Connects<Sensor, Collector>, 두 호스트 사이의 연결. Actor: interface Name : Actor, 대화 하나(여러 대화가 동시에 실행됨). 상태: struct Idle { }, 지금 누가 무엇을 보낼 수 있는지 알려 주는 단계. 분기: [L____________<Waiting, Sensor.Reading>], 한쪽이 보낼 수 있는 pack과 다음 상태. Pack: class Reading, 와이어로 나가는 단위. 필드: [MinMax(-40, 125)] short celsius, 위치로 식별되는 타입이 있는 값. 바이트: 와이어 ID 뒤에 필드가 오는 띠. 괄호가 가로대를 세 그룹으로 묶습니다: 토폴로지(누가 있고 누가 통신하는가), 대화(언제 무엇을 보낼 수 있는가), 데이터(무엇을 보내는가). 보라색 점선 화살표 두 개가 pack 가로대에서 끝납니다. 하나는 분기 가로대에서 오며, 레이블은 “pack을 선택”입니다. 다른 하나는 호스트 가로대에서 오며, 레이블은 “pack을 선언(또는 프로젝트가 선언)”입니다. 메모는 이렇게 말합니다: 분기는 pack을 포함하지 않습니다. 분기는 모든 연결 밖에서 프로젝트나 호스트에 선언된 pack을 선택합니다.](docs/img/dev-01-model-layers.ko-KR.svg)

| | 계층 | 선언 방법 | 무엇인가 |
|:--|:--|:--|:--|
| **토폴로지** | 프로젝트 | 네임스페이스 안의 최상위 `interface` | 시스템 전체, 그리고 그 모든 부분의 프로토콜 |
| | 호스트 | 문서 주석에 언어를 적은 `struct Server : Host` | 시스템의 프로그램 하나 |
| | 연결 | `interface Link : Connects<Client, Server>` | 두 호스트 사이의 연결, 그리고 그 연결로 보내는 모든 것 |
| **대화** | Actor | 연결 본문의 상태들, 또는 `interface Job : Actor` | 독립적인 대화 하나. 한 연결에서 여러 Actor가 동시에 실행될 수 있습니다. |
| | 상태 | 빈 `struct` | 대화의 한 단계: 지금 각 쪽이 어떤 pack을 보낼 수 있는지 |
| | 분기 | 상태에 붙는 특성: `[L____________<Next, Packs>]`, `[____________r<Packs>]` | 그 상태에서 한쪽이 보낼 수 있는 pack, 그리고 pack을 보낸 뒤에 오는 상태 |
| **데이터** | Pack | `class` | 보내고, 받고, 저장하는 단위 |
| | 필드 | 인스턴스 필드: `[MinMax(-40, 125)] short celsius;` | pack 안의 타입이 있는 값 |
| | 바이트 | 생성됨 | pack의 와이어 ID, 그 다음 필드 |

사다리는 단순한 계층의 중첩이 아닙니다. 규칙 두 가지도 적용됩니다:

- **pack은 데이터입니다.** pack은 모든 연결 밖에서 프로젝트나 호스트에 선언하며, 분기는 pack을 참조하기만 합니다. 분기가
  pack을 보내면 그 pack은 **와이어 ID**를 받습니다: 와이어에서 pack 앞에 오는 번호입니다. 어떤 분기도 보내지 않는 pack도
  필드의 타입은 될 수 있습니다.
- **필드는 위치로 식별되며, 이름은 보내지 않습니다.** 필드에는 태그도 없습니다. 생성기는 필드의 시퀀스 두 개를
  유지합니다:
  - 단일 원시 타입(숫자, `bool`, 열거형, Value Pack),
  - 문자열, 컬렉션, pack 타입의 필드, nullable 필드.

  각 시퀀스 안의 필드 순서가 와이어 형식이며, pack과 호스트의 식별 번호는 번호 테이블에 있습니다. 이 때문에 IDE로 pack이나
  호스트의 이름을 바꾸어도 와이어에서는 아무것도 바뀌지 않습니다:

  ```csharp
  class Position { float lat; float lon; }                 // 배포됨
  class Position { float lon; float lat; }                 // ✗ 다른 pack: 양 끝이 서로의 위도를 경도로 읽음
  class Position { float lat; string? name; float lon; }   // ✗ 다른 pack: 새 필드, 위치와 상관없음
  class Place    { float lat; float lon; }                 // ✓ IDE에서 이름 변경: 와이어에서는 같은 pack
  ```

→ MANUAL: [모델](MANUAL.ko-KR.md#the-model-from-the-project-down-to-the-bytes) ·
[C# 구문에서 AdHoc 엔터티로](MANUAL.ko-KR.md#from-c-constructs-to-adhoc-entities) ·
[와이어를 바꾸는 것과 바꾸지 않는 것](MANUAL.ko-KR.md#what-changes-the-wire-and-what-does-not) ·
[용어집](MANUAL.ko-KR.md#glossary-of-adhoc-terms)

<a id="the-runtime-generated-code-on-two-buffers-per-connection"></a>
### 런타임: 연결마다 버퍼 두 개로 동작하는 생성된 코드

![실행 중인 호스트 하나를 세 계층으로 나타낸 그림입니다. 맨 위에는 사용자 코드가 있습니다. 사용자 코드는 send(pack)을 호출하고 사용자의 처리기를 가집니다. 가운데에는 생성된 코드가 있습니다. 생성된 코드에는 pack의 송신 큐, 송신기, 수신기가 있습니다. 수신기는 ID를 pack 처리기에 대응시키고 필드를 제자리에서 읽습니다. 생성된 코드에는 현재 상태에 있는 Actor와 함께 연결도 있으며, 사용자 코드를 위한 #region 슬롯이 있습니다. 맨 아래에는 런타임 라이브러리가 있습니다. 런타임 라이브러리에는 bufferSize바이트 크기의 송신 버퍼 하나와 수신 버퍼 하나를 가진 전송 계층(TCP, WebSocket 또는 UDP)과 소켓이 있습니다. 송신 루프는 소켓에서 시작하며, 소켓이 바이트를 요청합니다. 송신 루프는 송신기를 거쳐 소켓으로 돌아갑니다. 송신기는 큐의 첫 번째 pack의 ID와 필드를 송신 버퍼에 씁니다. 수신 루프는 소켓에서 수신 버퍼와 수신기를 거쳐 Actor와 사용자의 처리기로 갑니다. pack 하나는 버퍼 크기의 청크(청크 1, 청크 2, 청크 3)로 피어 호스트에 갑니다. pack은 절대 하나의 바이트 배열이 되지 않습니다. 범례에 따르면 각 루프는 한 번에 이벤트 하나를 처리하고 그 이벤트를 완료합니다. 두 루프는 서로 다른 스레드에서 실행될 수 있습니다. 블로킹하는 처리기는 자기 루프를 멈춥니다. 캡션 내용은 다음과 같습니다. 이 경로에서 상주 메모리는 연결마다 버퍼 2개와 직렬화기 및 파서의 작은 상태입니다. 이는 모든 pack 크기에 해당합니다. 추가 메모리는 구체 pack 객체, 전달 보장 저널, 코덱 컨텍스트에 쓰입니다.](docs/img/dev-01-runtime.ko-KR.svg)

- **소켓이 보낼 바이트를 끌어옵니다.** `send(pack)` 호출은 pack을 큐에 넣기만 합니다. 소켓이 바이트를 받을 수 있으면 생성된
  송신기가 pack의 ID와 필드를 송신 버퍼에 직접 씁니다. 다음 채우기는 지난 채우기가 멈춘 곳에서 이어지며, 필요하면 필드 중간에서
  이어집니다. pack은 절대 하나의 바이트 배열로 존재하지 않습니다.
- **수신기는 첫 바이트부터 시작합니다.** 수신기는 pack ID를 읽고 그 pack의 생성된 처리기를 선택합니다. 이 처리기는 수신 버퍼
  안의 제자리에서 필드를 읽습니다. 버퍼가 값의 중간에서 끝나면, 도착한 부분은 작은 파서 상태에서 기다립니다.
- **메모리는 pack 크기에 따라 늘어나지 않습니다.** 연결 하나에는 송신 버퍼 하나, 수신 버퍼 하나, 작은 상태가 있습니다.
  버퍼 크기는 사용자 코드가 정합니다(C#에서 기본값은 1024바이트). 64바이트 상태 메시지와 1기가바이트 `Stream`은 같은 두 버퍼를
  거칩니다. pack 객체, 전달 보장 저널, 압축 단계와 암호화 단계의 컨텍스트는 따로 계산합니다.
- **루프 두 개, 한 번에 이벤트 하나.** 각 방향은 자기 이벤트(pack과 시간 제한)를 한 번에 하나씩 처리하며, 다음 이벤트 전에
  각 이벤트를 완료합니다. 한 방향의 처리기는 절대 경합하지 않으며 잠금이 필요 없습니다. 두 방향이 공유하는 상태만 조정이
  필요합니다.
- **`send`는 boolean 값을 반환합니다. 반드시 확인하세요.** `true`는 pack이 송신 큐에 들어갔다는 뜻입니다. `false`는 pack이
  큐에 들어가지 못했고 보내지지 않는다는 뜻입니다. 대개는 큐가 가득 찬 경우입니다. 연결이 닫혔거나 닫히는 중일 수도 있습니다.
  `false`를 절대 무시하지 마세요. 큐에 빈 슬롯이 생길 때까지 루프에서 기다리는 것이 옳은 경우도 있습니다. 연결이 닫히면
  기다림을 멈춥니다. 이렇게 기다리는 일은 사용자 자신의 스레드에서만 하고, 처리기 안에서는 절대 하지 마세요. 많은
  런타임(Java, TypeScript, 운영 체제가 없는 호스트)에서는 연결의 처리기를 실행하는 스레드가 그 연결의 바이트도 보냅니다. 빈
  슬롯을 기다리는 처리기는 자기 자신을 기다리게 되고, 프로세스는 멈춥니다.
- **pack의 눈사태는 pack 하나로 보냅니다.** 송신 큐의 슬롯 수는 고정되어 있습니다(`[SendQueue]`, 기본값 128, TypeScript와
  Dart에서는 32). 어떤 이벤트는 한꺼번에 pack의 눈사태를 만듭니다. 플레이어가 군중 속으로 순간 이동하거나, 클라이언트가 구독
  천 개와 함께 다시 연결하거나, 검사에서 많은 변경이 발견되는 경우입니다. 이런 눈사태를 pack 하나씩 `send`에 넘기지 마세요.
  드물게 생기는 최대 부하를 위해 큐를 늘리지도 마세요. 프로토콜을 설계할 때 이런 이벤트를 찾아내고, 눈사태 전체를 컬렉션에
  담는 pack을 선언하세요. 항목 종류마다 배열을 하나씩 둡니다. 이 pack은 큐의 슬롯을 하나만 차지하고, ID도 한 번만 보냅니다.
  아무리 커도 다른 pack과 똑같이 송신 버퍼를 부분 단위로 통과합니다.

호스트의 프로그램은 네 부분으로 구성됩니다:

- 생성할 때마다 교체되는 생성된 코드,
- 변경 없이 복사되는 런타임 라이브러리,
- 스마트 병합이 유지하는, 주입 지점 안의 사용자 코드,
- 계속 사용자의 것으로 남는, 생성된 코드 주변의 사용자 코드.

[사용자가 작성하는 것과 생성되는 것](#what-you-write-and-what-is-generated)을 참조하세요.
[제자리에서 읽기, 일정한 메모리](#read-in-place-constant-memory)에서는 이 모델을 텍스트 본문 전체를 쓰는 방식과 비교합니다.
[런타임 엔진](#the-runtime-engine-bytes-pulled-through-two-buffers)은 타이밍과 스레드를 설명합니다.

→ MANUAL: [런타임 모델: 방향마다 버퍼 하나](MANUAL.ko-KR.md#the-runtime-model-one-buffer-per-direction) ·
[런타임의 생성된 코드와 사용자 코드](MANUAL.ko-KR.md#generated-code-and-your-code-at-runtime)

<a id="what-a-description-looks-like"></a>
### 명세의 모습

[이 페이지 맨 위의 상점](#adhoc)은 AdHocAgent의 모든 검사를 통과하는 완전한 명세입니다. 아래 목록은 각 부분이 무엇이 되는지,
그리고 런타임에 무슨 일이 일어나는지 보여 줍니다:

![Shop 명세가 무엇이 되는지 보여 주는 그림입니다. 왼쪽에는 중괄호, 문서 주석, 번호 테이블을 뺀 짧은 형태의 명세가 있습니다. 이것은 제목이 “Shop.cs - 시스템 전체”인 주황색 코드 카드이며, 번호 표시 일곱 개가 있습니다. 1: struct Client : Host, InTS 및 InCS. 2: struct Server : Host, InJAVA. 3: class Order 안의 [MinMax(1, 100)] byte quantity. 4: interface Link : Connects<Client, Server>에 붙은 [Resumable(30 * 60)]. 5: 상태 Start의 분기 특성 [L____________<Shopping, Client.Login>]. 6: RPC 줄 (L____________, Pong) ping(Ping req). 7: interface Orders : Resumable<Client, Client.Order>. 오른쪽에는 생성되는 것과 런타임에 일어나는 일이 있습니다. 맨 위에는 노란색 호스트 카드 세 개가 있습니다: TypeScript의 Client, C#의 Client, Java의 Server. 각 카드에는 pack, Link 연결, 그 상태 머신, ping Actor가 있습니다. 가운데에는 두 호스트에 모두 생성되는 상태 머신 하나가 있습니다. Start에서 클라이언트의 Login이 Shopping으로 이어집니다. Shopping에서는 클라이언트의 Order에 대한 루프와 서버의 Welcome 및 Accepted에 대한 루프가 상태를 유지합니다. 다른 모든 pack은 보내기 전에 거부됩니다. 그 옆에는 ping이 있습니다: 호출마다 풀에서 꺼낸 Actor 하나가 Call, Ping, Reply, Pong, End를 거칩니다. 회신은 호출한 쪽으로 갑니다. 그 아래에는 note가 없는 Order가 와이어에서 띠 모양으로 표시됩니다. 띠에는 ID, 8바이트의 item, 7비트를 쓰는 1바이트의 quantity, null 비트 1바이트가 있습니다. 이는 ID 뒤로 10바이트이며, 이름도 태그도 없습니다. 없는 note는 1비트를 차지합니다. 맨 아래에는 타임라인이 있습니다. 소켓 1에서 주문 O1과 O2는 전달되고, O3은 전송 중에 손실됩니다. 세션은 Actor, 상태, 사용자의 객체, 저널과 함께 최대 30분 동안 일시 중단됩니다. 소켓 2에서 클라이언트는 세션 ID와 함께 Login을 보내고, 서버는 reclaim을 호출합니다. 대화는 다시 Shopping에 있으며, O3은 한 번 다시 보내집니다. 서버 코드는 O1, O2, O3을 각각 한 번씩 순서대로 봅니다.](docs/img/readme-shop-walkthrough.ko-KR.svg)

- **프로젝트와 호스트.** `Shop`은 프로젝트입니다. 그 네임스페이스는 생성된 코드의 루트 네임스페이스(또는 패키지)가 됩니다.
  `Client`와 `Server`는 호스트, 즉 시스템의 프로그램입니다. 호스트의 문서 주석은 그 언어를 지정합니다: 클라이언트는
  TypeScript와 C#, 서버는 Java입니다.
- **Pack.** 여기서 각 클래스는 pack이며, 각 호스트는 자기가 보내는 pack을 선언합니다. `Ping`과 `Pong`은 예외입니다: 이 둘은
  프로젝트에 선언되므로, 각 호스트가 사용할 수 있는 공통 pack입니다. `[MinMax(1, 100)]` 특성은 `quantity`에 가능한 값
  100개를 주므로, `quantity`는 7비트를 사용합니다. 모든 문자열과 마찬가지로 `note`는 없을 수 있으며, 없는 `note`는 null 비트
  하나를 차지합니다. note가 없는 `Order`는 pack ID 뒤로 10바이트이며, 필드 이름이나 태그가 없습니다. 그중 8바이트는 `item`,
  1바이트는 `quantity`의 비트, 1바이트는 null 비트입니다.
- **연결과 분기.** `Link`는 왼쪽 호스트인 `Client`와 오른쪽 호스트인 `Server`를 연결합니다. 분기 이름에서 `L` 또는 `l`은
  왼쪽 호스트가 보낸다는 뜻이고, `R` 또는 `r`은 오른쪽 호스트가 보낸다는 뜻입니다. 대문자는 대화를 처음에 이름이 나온 상태로
  옮기고, 소문자는 상태를 유지합니다. 상태에는 다음 다섯 가지 형태를 붙입니다:

  | 분기 | 보내는 쪽 | pack 이후 |
  |:--|:--|:--|
  | `[l____________<Packs>]` | 왼쪽 호스트 | 상태가 유지됩니다 |
  | `[L____________<Next, Packs>]` | 왼쪽 호스트 | 양쪽이 `Next`로 이동합니다 |
  | `[____________r<Packs>]` | 오른쪽 호스트 | 상태가 유지됩니다 |
  | `[____________R<Next, Packs>]` | 오른쪽 호스트 | 양쪽이 `Next`로 이동합니다 |
  | `[_____lr_____<Packs>]` | 어느 쪽 호스트든 | 상태가 유지됩니다 |

  `Packs`는 pack 하나 또는 튜플입니다(예: `(Order, Cancel)`). `Next`는 `End`(Actor의 인스턴스가 끝남) 또는
  `Close`(연결이 닫힘)일 수도 있습니다.
- **상태.** 대화는 처음 선언된 상태인 `Start`에서 시작합니다. `Start`에서는 클라이언트만 보낼 수 있으며, 보낼 수 있는 것은
  `Login`뿐입니다. `Login`은 양쪽을 `Shopping`으로 옮깁니다. `Shopping`에서는 클라이언트가 주문을 보내고, 서버는 `Welcome`,
  `Accepted`, `Catalog`를 필요한 만큼 자주 보냅니다. 두 호스트 모두 이 상태 머신을 받으며, 현재 상태가 허용하지 않는 pack은
  보내기 전에 거부됩니다.
- **RPC.** `ping`은 요청과 그 회신을 한 줄로 선언합니다. AdHocAgent는 이를 `Call`과 `Reply` 상태를 가진 별도의 Actor로
  바꿉니다. 각 호출은 풀에서 꺼낸 인스턴스이므로, 많은 호출이 상점 대화와 동시에 진행될 수 있습니다. 각 `Pong`은 요청을
  보낸 코드로 갑니다.
- **세션.** `[Resumable(30 * 60)]` 특성이 있으면 소켓을 잃어도 세션이 끝나지 않습니다. 식별된 세션은 그 Actor, 상태, 사용자
  코드가 붙인 객체와 함께 최대 30분 동안 일시 중단됩니다. 클라이언트는 다시 연결하고, `Welcome`에서 받은 세션 ID로 다시
  로그인합니다. 서버의 `Login` 처리기가 `reclaim` 메서드를 호출하면, 대화는 `Shopping`에서 계속됩니다.
- **전달이 보장된 주문.** `Resumable<Client, Client.Order>` 선언은 서버가 각 `Order`를 확인할 때까지 클라이언트가 그 `Order`를
  저널에 보관하게 합니다. 세션을 되찾은 후, 클라이언트는 전송 중에 손실된 주문을 다시 보냅니다. 서버 코드는 각 주문을 한 번씩
  순서대로 봅니다.
- **번호 테이블.** 처음 실행할 때 AdHocAgent는 `interface Shop` 위에 테이블 두 개를 씁니다. 첫 번째 테이블은 pack에 번호를
  주고, 분기가 보내는 pack 일곱 개에 와이어 ID를 줍니다. 두 번째 테이블은 프로젝트, 호스트, 연결, Actor에 번호를 줍니다.
  위의 코드에는 이 두 테이블과, AdHocAgent가 분기 특성에 추가하는 짧은 표시가 나오지 않습니다.

`AdHocAgent .\Shop.cs` 명령은 호스트 폴더 세 개를 받습니다: `InTS/Client`, `InCS/Client`, `InJAVA/Server`. 각 폴더에는 `gen/`,
`lib/`, `LICENSE-GRANT.md`가 들어 있습니다. 이 파일의 각 부분에는 [기능](#capabilities)에 해당 섹션이 있습니다.
[시작하기](#getting-started)는 첫 실행을 단계별로 보여 줍니다.

→ MANUAL: [명세 파일](MANUAL.ko-KR.md#the-description-file) · [Pack](MANUAL.ko-KR.md#packs) ·
[MinMax로 필드 좁히기](MANUAL.ko-KR.md#narrowing-a-primitive-field-with-minmax) ·
[분기와 분기 특성](MANUAL.ko-KR.md#branches-and-the-branch-attributes) · [RPC 메서드](MANUAL.ko-KR.md#rpc-methods) ·
[신원과 되찾기](MANUAL.ko-KR.md#identity-and-reclaim) · [전달 보장](MANUAL.ko-KR.md#guaranteed-delivery) ·
[번호 테이블](MANUAL.ko-KR.md#numbers-tables)

<a id="why-a-binary-protocol-not-http"></a>
## HTTP가 아닌 바이너리 프로토콜을 쓰는 이유

*두 가지 접근 방식의 비교입니다: 텍스트 본문을 쓰는 요청/응답, 그리고 수명이 긴 연결 위의 AdHoc 바이너리 pack. 아래의 각
AdHoc 수치는 [MANUAL.md](MANUAL.ko-KR.md)의 규칙으로 계산한 것입니다.*

텍스트 본문을 쓰는 요청/응답은 읽기 쉽고 빨리 시작할 수 있지만, 모든 메시지가 그 대가를 치릅니다:

- 필드 이름이 메시지마다 들어갑니다.
- 파서가 각 바이트를 여러 번 읽습니다.
- 본문 전체가 메모리에 있습니다.
- 서버는 응답만 할 수 있습니다.
- 연결이 끊어진 후에는 일부 요청의 결과를 알 수 없습니다.

AdHoc은 다른 접근 방식을 사용합니다. pack은 바이너리이고, 양 끝은 pack의 배치를 미리 알며, 연결 하나가 대화 전체를
운반합니다. AdHoc은 이 방식을 텍스트 방식만큼 쉽게 만드는 코드를 생성합니다.

| | 요청/응답, 텍스트 본문 | AdHoc |
|:--|:--|:--|
| 와이어에서의 필드 | 필드 이름, 그다음 텍스트로 쓴 값 | 선언된 범위가 필요로 하는 비트에 담긴 값만 |
| 메시지를 읽는 방식 | 본문 버퍼링, 토큰화, 이름 대조, 숫자 변환, 객체 생성 | 각 필드는 도착하면 수신 버퍼에서 읽힙니다 |
| 메시지에 필요한 메모리 | 메시지에 따라 늘어납니다 | 연결마다 고정 버퍼 두 개, 모든 크기에 대해 |
| 보낼 수 있는 쪽 | 클라이언트가 요청하고, 서버가 응답합니다 | 양쪽 모두, 여러 대화에서 동시에 |
| 교환 규칙 | 각 처리기에서 직접 다시 검사합니다 | 생성된 상태 머신 하나, 양 끝에서 동일 |
| 끊어진 연결 | 결과를 알 수 없는 요청, 재시도, 중복 | 세션이 일시 중단된 후 계속됩니다. 선택한 pack은 한 번씩 순서대로 도착합니다. |
| 크거나 끝없는 데이터 | 본문 전체. 바이너리 콘텐츠는 텍스트로 다시 인코딩됩니다. | 청크로 나뉜 `Stream` 필드, 같은 두 버퍼를 거칩니다 |
| 라우팅과 버전 | 요청마다 호스트, 경로, 버전 | 공유 포트에서는 소켓마다 1바이트. 전용 포트에서는 없습니다. |

<a id="fewer-bytes-on-the-wire"></a>
### 와이어에서 더 적은 바이트

와이어에서 pack은 ID 뒤에 필드가 이어진 것이며, 틈도, 이름도, 태그도, 길이도 없습니다. 필드는 위치로 식별되며, 선언된 범위가
필드의 폭을 정합니다. 아래의 `Reading` pack은 MANUAL에 나오는 풀이 예제입니다:

```csharp
class Reading
{
    string?                 label;
    ushort                  sensor;
    [MinMax(-11, 75)] short celsius;   // 값 87개: 7비트
    bool                    alarm;     // 1비트
    [X(2_000, 20_000)] int  pressure;  // 20 000을 기준으로 재는 varint
    uint?                   sequence;  // 없음: null 비트 하나
    [D(16)] ushort[,]       samples;   // 최대 항목 16개: 1바이트 길이
}
```

`label = "ok"`, `sensor = 513`, `celsius = 20`, `alarm = true`, `pressure = 20 001`, `samples = [1, 2]`로 설정하고, `sequence`는
없는 상태로 두세요. 그러면 pack은 1바이트 pack ID를 포함해 **15바이트**입니다. 같은 데이터를 텍스트 본문으로 쓰면 **86바이트**입니다:
`{"label":"ok","sensor":513,"celsius":20,"alarm":true,"pressure":20001,"samples":[1,2]}`. 이 중 56바이트는 따옴표와 콜론을 포함한
필드 이름입니다. 이 본문을 요청으로 보내면 최소한의 요청 줄과 헤더도 필요합니다: `POST /r HTTP/1.1`,
`Host: h`, `Content-Length: 86`(49바이트). 이 요청에 대한 최소 회신은 `HTTP/1.1 204 No Content`(27바이트)입니다. 합계는
**162바이트**로, 10배가 넘습니다.

![같은 Reading 하나를 두 가지 방식으로 보낸 모습을 축척에 맞게 그린 그림입니다. 위에는 162바이트의 요청/응답 교환이 있습니다. 여기에는 49바이트의 최소 요청 줄과 헤더, 86바이트의 텍스트 본문, 27바이트의 최소 회신이 있습니다. 텍스트 본문에서 56바이트는 따옴표와 콜론을 포함한 필드 이름입니다. 아래에는 같은 Reading이 15바이트의 AdHoc pack으로 있으며, 바이트 단위로 확대되어 있습니다. 여기에는 pack ID, 2바이트의 sensor, 비트 필드 바이트 하나에 든 celsius와 alarm이 있습니다. 그다음에는 pressure의 길이 비트가 든 두 번째 비트 필드 바이트, pressure의 페이로드 바이트 하나, null 비트 바이트 하나가 있습니다. 마지막은 3바이트의 label “ok”와 5바이트의 samples입니다. 프로토콜이 회신을 선언하지 않으면 AdHoc은 회신을 보내지 않습니다.](docs/img/readme-bytes-vs-text.ko-KR.svg)

다음 규칙이 15바이트를 만듭니다:

- **원시 타입 필드의 범위는 타입이 아니라 폭을 정합니다.** `[MinMax]` 특성은 `value - min`을 저장합니다. 128 미만의 범위 크기는
  몇 비트짜리 비트 필드가 되며, 이 비트 필드는 pack의 다른 비트 필드와 함께 묶입니다. 255까지의 범위 크기는 1바이트를
  사용합니다. 그보다 큰 범위 크기는 필요한 바이트 수만큼 정확히 사용합니다: 값 80 000개는 3바이트를 사용합니다.
- **varint는 값이 몰리는 지점을 기준으로 잽니다.** `[A]`, `[V]`, `[X]` 특성은 하한, 상한 또는 중심을 지정합니다. 와이어로는
  그 지점으로부터의 거리만 나갑니다. `pressure = 20 001`에는 페이로드 1바이트와 길이 비트 하나가 들지만, 텍스트 `20001`에는
  5바이트가 듭니다. 선언된 범위는 엄격한 한계입니다. `[X]` 특성에서는 경계가 첫 번째, 중심이 두 번째입니다:

  ```csharp
  [A(1_000, 9_000)]  short chunk_len;   // 주로 하한 1 000 근처이며, value - 1 000으로 보냅니다
  [V(30_000, 0)]     int   lease;       // 주로 상한 30 000 근처이며, 30 000 - value로 보냅니다
  [X(2_000, 20_000)] int   pressure;    // ✓ 20 000 주변의 18 000 … 22 000
  [X(50, 20_000)]    int   pressure;    // ✗ 19 950 … 20 050뿐이며, 거부됩니다: 1바이트에 들어가는 범위 크기에는 [MinMax]가 필요합니다
  ```
- **값은 자연스러운 폭을 유지합니다.** `DateTime`은 6바이트이지만, 텍스트 `2026-10-04T20:57:49.014Z`는 24바이트입니다.
  정밀도 1초로 50년을 다루는 `DateTimeDef`는 4바이트입니다. `[D(32)] Binary[]`에 담은 SHA-256은 정확히 32바이트이지만,
  16진수 텍스트로는 64바이트입니다. 없는 값은 null 비트 하나 또는 비트 필드의 예비 코드 하나를 차지합니다.
- **작은 pack은 정수 하나가 됩니다.** pack의 필드가 64비트에 들어가면 그 pack은 Value Pack입니다. 생성기는 Value Pack을 객체
  없이 원시 타입 값 하나로 구현합니다(TypeScript에서는 53비트에 들어가는 동안만). Value Pack은 모든 언어에서 같은 바이트를
  씁니다.

→ MANUAL: [와이어에서 pack의 배치](MANUAL.ko-KR.md#the-layout-of-a-pack-on-the-wire) ·
[MinMax로 필드 좁히기](MANUAL.ko-KR.md#narrowing-a-primitive-field-with-minmax) ·
[Varint](MANUAL.ko-KR.md#varint-declaring-where-values-cluster) · [시간 타입](MANUAL.ko-KR.md#time-types) · [Binary](MANUAL.ko-KR.md#binary) ·
[없는 값](MANUAL.ko-KR.md#absent-values-on-the-wire) · [Value Pack](MANUAL.ko-KR.md#value-packs)

<a id="read-in-place-constant-memory"></a>
### 제자리에서 읽기, 일정한 메모리

보통 수신기는 텍스트 본문을 여러 패스로 읽습니다. 수신기는:

- 본문 전체를 기다리고,
- 본문을 토큰화하고,
- 키를 이름으로 찾고,
- 숫자를 변환하고,
- 문자열의 이스케이프를 풀고,
- 범용 트리를 만들고,
- 트리를 타입이 있는 객체로 복사합니다.

각 패스는 각 바이트를 다시 읽으며, 대부분의 패스는 메모리를 할당합니다.

AdHoc 수신기는 패스 한 번으로 읽습니다. 수신기는 pack ID를 읽고 생성된 처리기를 선택하며, 이 처리기는 각 필드를 수신 버퍼의
선언된 위치에서 직접 읽습니다. 디코딩은 절대 pack 전체를 기다리지 않습니다. 문자열은 UTF-16 코드 단위로 와이어에 나가며,
각 코드 단위는 작은 varint로 나갑니다. 그래서 문자열은 절대 UTF-8로 변환되었다가 다시 돌아오지 않습니다.

송신기는 같은 방식으로, 반대 방향으로 동작합니다. `send` 호출은 pack을 큐에 넣기만 하며, 송신기는 소켓이 바이트를 받을 수
있을 때 pack을 송신 버퍼에 씁니다. 런타임은 보내기 전에도, 받은 후에도 직렬화된 pack 전체를 위한 바이트 배열을 절대 만들지
않습니다. 두 방향 모두 소켓 버퍼 크기의 부분 단위로 동작하며, 이 버퍼는 **256바이트**까지 작아질 수 있습니다. 1 GB pack은
10바이트 pack과 같은 방식으로 256바이트 버퍼를 거칩니다.

추상 pack에는 생성된 객체가 전혀 없습니다. pack을 보낼 때 생성된 코드는 각 필드를 사용자 자신의 데이터 구조에서 읽습니다.
pack을 받을 때 생성된 코드는 각 필드를 사용자의 데이터 구조에 씁니다.

![두 수신 경로를 왼쪽에서 오른쪽으로 보여 주는 그림입니다. 텍스트 경로에는 다음 단계가 있습니다: 소켓, 버퍼 안의 본문 전체, 토크나이저, 이름으로 키 대조, 숫자 변환과 이스케이프 해제. 그다음에 범용 트리, 타입이 있는 객체, 유효성 검사가 옵니다. 메모리를 할당하거나 바이트를 다시 복사하는 각 단계에는 빨간 점이 있습니다. AdHoc 경로에는 다음 단계가 있습니다: 소켓, 재사용되는 수신 버퍼 하나, 생성된 처리기를 선택하는 pack ID. 그다음 각 필드가 선언된 위치에서 읽혀, 사용자의 객체로 들어가거나 사용자 자신의 setter를 거칩니다. 버퍼가 값의 중간에서 끝나면, 도착한 부분은 작은 파서 상태에서 기다립니다.](docs/img/readme-parse-paths.ko-KR.svg)

이 때문에 메모리는 pack이 아니라 연결에 따라 정해집니다. 연결 하나에는 송신 버퍼 하나와 수신 버퍼 하나가 있으며, 그 크기는
사용자 코드가 선택합니다(C#에서 기본값은 1024바이트). 런타임은 어느 방향에서도 pack 크기의 버퍼를 절대 할당하지 않습니다.
1 GB `Stream` 필드는 15바이트 `Reading`과 같은 두 버퍼를 사용합니다. 직렬화 경로에서 1 KB 버퍼를 쓰는 연결 10 000개는
약 20 MB를 사용합니다.

pack은 각 호스트의 메모리보다 클 수 있습니다. 이를 허용하려면 pack의 대부분을 `Stream` 필드에 넣거나, 사용자 코드가 조금씩
채우는 추상 pack에 넣으세요. 데이터 싱크가 더 이상 데이터를 받을 수 없으면 전송 계층이 소켓에서 읽기를 멈춥니다. 그러면
읽지 않은 데이터는 메모리가 아니라 네트워크에서 기다립니다.

![메시지 하나에 쓰이는 메모리를 메시지 크기와 비교한 그림입니다. 두 축 모두 1 KB에서 1 GB까지의 로그 눈금입니다. 텍스트 본문 전체는 위로 올라가는 대각선입니다: 메모리가 메시지에 따라 늘어납니다. AdHoc은 연결마다 버퍼 두 개 높이의 평평한 선입니다. 옆 패널에는 다음 사실이 있습니다. 1 KB 버퍼를 쓰는 연결 10 000개는 약 20 MB를 사용합니다. 1 GB Stream 필드는 같은 두 버퍼를 사용합니다. 가득 찬 데이터 싱크는 읽기를 멈추므로, 데이터는 네트워크에서 기다립니다. pack 객체, 전달 보장 저널, 코덱 컨텍스트는 따로 계산합니다.](docs/img/readme-constant-memory.ko-KR.svg)

일부 메모리는 이 경로 밖에 있으며, MANUAL에 그 목록이 있습니다:

- 구체 pack의 객체,
- 전달 보장 저널,
- 압축 단계와 암호화 단계의 컨텍스트.

→ MANUAL: [런타임 모델: 방향마다 버퍼 하나](MANUAL.ko-KR.md#the-runtime-model-one-buffer-per-direction) ·
[수신](MANUAL.ko-KR.md#receiving-bytes-are-consumed-where-they-land) · [송신](MANUAL.ko-KR.md#sending-the-transport-pulls-the-bytes) ·
[직렬화 경로의 메모리](MANUAL.ko-KR.md#memory-on-the-serialization-path) ·
[와이어에서의 문자열](MANUAL.ko-KR.md#strings-and-lengths-on-the-wire) ·
[추상 pack](MANUAL.ko-KR.md#abstract---your-code-holds-the-data)

<a id="both-sides-speak-many-conversations-at-once"></a>
### 양쪽 모두 보내기, 동시에 여러 대화

요청/응답에서는 클라이언트만 먼저 보낼 수 있습니다. 서버의 이벤트를 받으려면 클라이언트는 폴링하거나, 요청을 열어 두거나, 자체
프로토콜과 로그인을 가진 두 번째 채널을 사용해야 합니다. 병렬 작업은 병렬 요청이 되며, 사용자 코드는 그 요청을 회신과 직접
짝지어야 합니다.

AdHoc 연결에서는 각 분기가 보내는 쪽을 지정합니다. `l`/`L`은 왼쪽 호스트, `r`/`R`은 오른쪽 호스트이며, `_____lr_____` 특성은
어느 쪽 호스트든 됩니다. 함수 그룹 Actor는 각 쪽에 언제든 사용할 수 있는 단방향 함수를 주며, 만들거나 추적할 Actor
인스턴스가 없습니다:

```csharp
interface Notify : Actor
{
    [____________r<(Note, Alert)>]   // 서버가 원할 때마다 푸시합니다
    struct Messages { }

    [l____________<Flag>]            // 장치가 원할 때마다 보냅니다
    struct Flags { }
}
```

한 연결 위의 여러 Actor는 서로 독립된 대화입니다. 예를 들어 같은 소켓 위에서 파일 전송은 한 Actor에서, 채팅은 다른 Actor에서
실행될 수 있습니다.

요청/응답이 맞는 곳에서는 `(L____________, Pong) ping(Ping req);` 같은 RPC 메서드를 사용하세요. 풀에 준비된 인스턴스가
있으면, 어느 쪽도 호출마다 Actor 객체를 할당하지 않습니다. 서버도 요청을 보내는 쪽이 될 수 있습니다.

![타임라인 두 개입니다. 왼쪽은 요청/응답입니다. 클라이언트는 서버를 계속해서 다시 폴링합니다. 폴링은 새로운 것을 찾지 못합니다. 그다음 서버에서 이벤트가 일어나고, 그 이벤트는 다음 폴링이 가져갈 때까지 기다립니다(모래시계가 이를 나타냅니다). 대안은 자체 프로토콜과 로그인을 가진 두 번째 채널입니다. 오른쪽은 장치와 서버 사이의 AdHoc 연결 하나입니다. pack은 양방향으로 섞여서 가며, 대화마다 색이 있습니다. 로그인과 Reading은 Actor0에 있습니다. 서버의 Note와 Alert, 장치의 Flag는 Notify 함수 그룹에 있습니다. Job, Progress, Done은 상태 저장 작업에 있습니다. ping 호출에는 Pong 회신이 있습니다. 이 모든 것이 소켓 하나에서, 로그인 한 번으로, 폴링 없이 오갑니다.](docs/img/readme-push-vs-request.ko-KR.svg)

→ MANUAL: [분기와 분기 특성](MANUAL.ko-KR.md#branches-and-the-branch-attributes) ·
[함수 그룹 Actor](MANUAL.ko-KR.md#function-group-actor) ·
[Actor: 독립된 대화](MANUAL.ko-KR.md#actors-independent-conversations-on-one-connection) ·
[RPC 메서드](MANUAL.ko-KR.md#rpc-methods) · [Actor의 네 가지 종류](MANUAL.ko-KR.md#four-kinds-of-actor)

<a id="a-conversation-with-rules-not-stateless-calls"></a>
### 상태 없는 호출이 아닌, 규칙이 있는 대화

상태 없는 호출은 자기 컨텍스트를 직접 운반하므로, 각 처리기는 같은 검사를 직접 다시 해야 합니다. 이 클라이언트가
로그인했습니까? 이 단계가 지금 허용됩니까? 이것이 이전 단계의 늦은 사본입니까?

AdHoc에서는 규칙이 명세의 일부입니다. 상태는 빈 구조체이며, 분기는 각 쪽이 보낼 수 있는 pack과 각 pack이 이어지는 상태를
선언합니다. 두 호스트는 같은 생성된 상태 머신을 받으며, 추가 pack 없이 같은 pack에서 다음 상태로 이동합니다:

```csharp
interface Work : Actor
{
    int Actor.MaxActiveInstances => 4;   // 연결 하나에서 동시에 최대 작업 4개

    [____________R<Running, Job>]        // 서버가 작업을 시작합니다
    struct Start { }

    [l____________<Progress>]            // 장치가 진행 상황을 횟수 제한 없이 보고합니다
    [L____________<End, Done>]           // ... 그리고 작업을 끝냅니다
    struct Running { }
}
```

현재 상태는 각 pack을 보내기 전에 검사합니다. 상태가 pack을 허용하지 않으면 그 pack을 `DISCARDED_BYSTATE`로 거부합니다. 받는
쪽에서는 예상하지 못한 ID가 수신기의 오류 처리기로 갑니다. 인스턴스가 있는 Actor에서는 각 pack에 4비트 epoch가 있으며,
수신기는 epoch를 사용해 이전 상태의 늦은 pack을 버립니다. 처리기는 다음 상태의 송신기를 받으므로, 다음 상태가 허용하는
pack으로만 응답할 수 있습니다. `[Deadline]` 특성과 `[Idle]` 특성은 멈춘 인스턴스를 끝내지만, 연결은 그대로 둡니다.

상태를 **주도하는** 쪽만 대화를 다음 상태로 옮길 수 있습니다. 주도하는 쪽은 그 상태에서 대문자가 있는 분기를 가진 쪽입니다.
다른 쪽은 그 상태의 제자리 pack만 보낼 수 있습니다. 한 상태에 주도하는 쪽이 둘이면 경합이 생기므로, AdHocAgent는 그런 상태를
거부합니다:

```csharp
[l____________<Progress>]
[L____________<End, Done>]
[____________R<End, Abort>]    // ✗ "has transitions of both sides, L____________ and ____________R: one side leads a state"
struct Running { }

[l____________<Progress>]
[____________r<Abort>]         // ✓ 서버는 요청만 합니다: Abort는 제자리 pack입니다
[L____________<End, Done>]     //   그리고 Running을 주도하는 장치가 이 상태를 끝냅니다
struct Running { }
```

![왼쪽은 상태 없는 호출입니다: 요청 세 개(시작, 진행, 완료). 각 요청은 회색 동작 하나를 둘러싸고 주황색으로 표시된 같은 수작업 단계를 거칩니다: 세션 로드, 로그인 검사, 진행 단계 검사, 동작, 저장. 오른쪽은 AdHoc Actor 하나입니다. 장치와 서버는 각각 같은 생성된 상태 머신의 복제본을 가집니다: Start, Running, End. 양쪽은 Job pack 하나로 Start에서 Running으로 이동합니다. Progress에서는 Running에 머무릅니다. Done에서는 End로 이동하며, End는 이 쌍을 해제합니다. 아래에는 빨간 X 표시가 두 개 있습니다. 첫째, Actor가 아직 Start에 있을 때 보낸 Done은 나가기 전에 DISCARDED_BYSTATE로 거부됩니다. 둘째, 이전 상태의 늦은 pack은 오래된 epoch를 가지며, 수신기가 이 pack을 버립니다.](docs/img/readme-conversation-vs-calls.ko-KR.svg)

→ MANUAL: [상태](MANUAL.ko-KR.md#states-the-phases-of-a-conversation) ·
[상태를 주도하는 쪽](MANUAL.ko-KR.md#the-side-that-leads-a-state) ·
[생성기가 Actor와 상태에 대해 만드는 것](MANUAL.ko-KR.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline과 Idle](MANUAL.ko-KR.md#per-instance-timers-deadline-and-idle)

<a id="sessions-and-delivery-that-survive-a-lost-socket"></a>
### 소켓을 잃어도 살아남는 세션과 전달

요청/응답 연결이 끊어지면 일부 요청의 결과를 알 수 없습니다. 서버가 그 요청을 받았습니까? 서버가 그 요청을 적용했습니까?
재시도할 때마다 중복이 생길 수 있으므로, 서비스는 멱등성 키, 중복 제거 테이블, 재연결할 때마다 새 로그인을 추가합니다.

`[Resumable(seconds)]` 특성은 세션을 소켓에서 분리합니다. 식별된 피어의 소켓을 잃었고 사용자 코드가 그 소켓을 닫지 않았다면,
세션은 일시 중단됩니다. 세션의 Actor, 그 상태, 사용자 코드가 거기에 붙인 모든 것은 소켓도 버퍼도 없이 유지됩니다. 피어는
다시 연결하고, 평소처럼 로그인하고, 세션을 되찾아 같은 상태에서 계속합니다.

`Resumable<HOST, PACKS>` 선언은 지정한 pack에 전달 보장을 추가합니다: 이 pack은 소켓을 잃더라도 한 번씩 순서대로 도착합니다.
`[UDP(seconds)]` 연결에서는 모든 pack이 양방향으로 보장되며, 손실되어도 되는 pack만 나열합니다.

```csharp
[Resumable(30 * 60)]                                                // 잃은 세션은 피어를 30분 동안 기다립니다
interface Link : Connects<Device, Server>
{
    // ... 상태와 Actor ...
    interface FromDevice : Resumable<Device, (Reading, Done)> { }   // 이 pack은 한 번씩 순서대로 도착합니다
}
```

생성된 코드는 사용자 코드의 도움 없이 잃은 링크를 찾아 복구합니다:

```csharp
[ReceiveTimeout(30)]                    // 소켓에서 30 s 동안 아무것도 보내지 않는 피어는 사라진 것입니다(선언하지 않으면 60 s)
interface Chat : Connects<Client, Server> { /* ... */ }
```

- **조용한 링크는 죽은 링크가 아닙니다.** 하트비트는 작성하지 않습니다. 유휴 링크에서는 생성된 서비스 pack `Pulse_`(1바이트)가
  링크가 살아 있음을 피어에게 알립니다. pack을 운반하는 링크는 `Pulse_`를 보내지 않습니다.
- **클라이언트는 자동으로 다시 연결합니다.** 일시 중단된 세션이 아직 전달이 보장된 바이트를 보내야 하면, 클라이언트는 백오프를
  적용하며 다시 연결을 겁니다. 세션이 링크를 필요로 하는 동안 링크가 거의 쓸 수 없을 만큼 느려져도 클라이언트는 다시 연결을
  겁니다.

→ MANUAL: [연결 시간 제한](MANUAL.ko-KR.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[클라이언트가 스스로 다시 연결을 걸 때](MANUAL.ko-KR.md#when-the-client-dials-again-by-itself)

![소켓 두 개 위의 세션을 보여 주는 그림입니다. pack 4와 5가 전송 중일 때 소켓 1을 잃습니다. 상태 Working에 있는 Actor를 가진 세션은 선언된 초 수까지 일시 중단됩니다. 소켓 2에서 피어는 로그인하고 세션을 되찾습니다. Actor는 같은 상태에서 계속합니다. pack 4와 5는 6과 7보다 먼저 보내는 쪽의 저널에서 다시 보내집니다. 사용자 코드는 각 pack을 한 번씩 순서대로 봅니다.](docs/img/tldr-session.ko-KR.svg)

이 보장에는 알려진 비용이 있습니다. 보내는 쪽은 전달이 보장된 각 pack을 저널에 복사합니다. 가장 새로운 바이트는 메모리에 있으며,
시스템이 이 바이트를 파일에 매핑합니다. 나머지 바이트는 4 MB 파일로 가며, 최대 `resumable_megabytes`(기본적으로 100 MB)까지입니다.

와이어에서 수신기는 전달이 보장된 pack 64 KiB마다 `Confirm_` 하나를 보냅니다. `Confirm_`은 ID만으로 이루어진 서비스
pack입니다: ID가 1바이트이면 1바이트이며, 약 0.002 %입니다. 서비스 pack은 프로젝트용으로 자동 생성되므로 선언하지 않습니다.
전달이 보장된 pack 자체는 보장을 위한 바이트를 운반하지 않습니다. 요청/응답에서는 15바이트 측정값으로 된 같은 64 KiB가 요청
4 369개이며, 각 요청은 자기 회신을 기다립니다.

<details>
<summary>크래시나 정전 후의 저널</summary>

저널은 식별된 세션의 첫 소켓부터 파일에 있습니다. 크래시, 강제 종료 또는 재시작 후 다음 프로세스는 이 파일에서 세션을 이어받을
수 있습니다. 그러면 세션은 이전 프로세스가 멈춘 지점부터 계속됩니다. `resumable_megabytes` 옆에
`int resumable_sync_ms => 10;` 선언을 두면, 정전 후에도 세션이 계속될 수 있습니다. 그러면 런타임은 다음 경우에 저널을 디스크에
동기 기록합니다:

- pack이 완료되었고 마지막 동기화 후 10 ms 이상 지났을 때,
- 큐가 비었을 때.

NVMe 디스크에서 동기화 한 번에는 0.3-0.5 ms가 들며, 아무것도 동기화를 기다리지 않습니다. `resumable_sync_ms`가 있으면 정전으로
잃을 수 있는 것은 마지막 10 ms의 pack뿐이며, 수신기는 이 pack이 손실되었다는 통지를 받습니다. `resumable_sync_ms`가 없으면
정전은 세션을 끝냅니다.

</details>

![전달이 보장된 15바이트 pack 64 KiB를 확인하는 비용을, 160바이트당 1 px인 같은 눈금 위의 막대 두 개로 보여 주는 그림입니다. 요청/응답: 각각 최소 27바이트인 회신 4 369개, 합계 117 963바이트. AdHoc: pack ID만으로 된 Confirm_ 서비스 pack 하나. 이는 1바이트로, 데이터의 약 0.002퍼센트이며, 이 눈금에서는 1픽셀보다 가늡니다. 서비스 pack은 프로젝트용으로 생성되며, pack 자체는 보장을 위한 바이트를 운반하지 않습니다.](docs/img/readme-ack-cost.ko-KR.svg)

→ MANUAL: [세션이란](MANUAL.ko-KR.md#what-a-session-is) · [세션 일시 중단](MANUAL.ko-KR.md#parking-a-session) ·
[신원과 되찾기](MANUAL.ko-KR.md#identity-and-reclaim) · [전달 보장](MANUAL.ko-KR.md#guaranteed-delivery) ·
[보장의 비용](MANUAL.ko-KR.md#what-the-guarantee-costs) · [UDP 연결](MANUAL.ko-KR.md#udp-connections)

<a id="streams-instead-of-whole-bodies"></a>
### 본문 전체 대신 스트림

요청/응답 본문은 하나의 전체 단위입니다. 텍스트 본문 안의 바이너리 콘텐츠는 다시 인코딩해야 하며, base64는 1 GiB를 약
1.33 GiB로 만듭니다. 끝이 없는 라이브 피드는 요청에 전혀 들어갈 수 없습니다.

`Stream` 필드는 청크로 와이어에 나갑니다: `[len][data] … [0x0000]`. 런타임은 사용자의 데이터 소스를 소켓 버퍼로 직접 읽어
들이고, 사용자의 데이터 싱크에 씁니다. 보내는 쪽은 시작할 때 전체 크기를 알 필요가 없으며, 스트림은 데이터 소스가 끝날 때
끝납니다. 프레이밍만으로 스트림의 끝을 알 수 있으므로, 릴레이는 스트림을 전달하고 저장소는 스트림을 보관할 수 있으며, 둘 다
아무것도 디코딩하지 않습니다. 프레이밍 비용은 청크마다 2바이트로, 1 KB 버퍼에서는 약 0.2 %입니다. `[S(N)]` 특성은 스트림에
상한을 정하며, 양쪽 모두 이 상한을 적용합니다.

```csharp
class Upload
{
    [D(+255)]          string name;
    [S(1_000_000_000)] Stream bytes;   // 최대 1 GB, 같은 두 소켓 버퍼를 거칩니다
}
```

![왼쪽은 텍스트 본문으로 보낸 1 GiB 파일입니다. base64가 파일을 다시 인코딩하면 막대가 3분의 1만큼 길어집니다. 본문 전체는 메모리 상자 하나에 있거나 임시 파일로 갑니다. 오른쪽은 같은 파일을 AdHoc Stream 필드로 보낸 것입니다. 사용자의 데이터 소스가 고정 크기의 소켓 버퍼 하나에 데이터를 공급합니다. 청크의 열이 사용자의 데이터 싱크로 가며, 이 열은 0x0000 종료 표시로 끝납니다. 각 청크는 2바이트 길이와 약 버퍼 하나 분량의 데이터입니다. 데이터 싱크 앞에는 크기 상한 관문 S(N)이 있습니다. N바이트를 넘으면 실패가 일어나며, 양쪽이 이를 검사합니다.](docs/img/readme-stream-vs-body.ko-KR.svg)

→ MANUAL: [Stream 프레이밍](MANUAL.ko-KR.md#stream-framing---chunked-and-interruptible) ·
[크기 상한](MANUAL.ko-KR.md#the-size-cap-of-a-conduit---sn) ·
[풀이 예제: 임의 크기의 아카이브](MANUAL.ko-KR.md#worked-example---delivering-an-archive-of-any-size)

<a id="the-checks-a-server-would-write-by-hand"></a>
### 서버가 직접 작성해야 할 검사

텍스트 엔드포인트는 어떤 입력이든 받으므로, 그 처리기는 많은 것을 검사해야 합니다:

- 메시지 타입,
- 필드가 있는지, 그리고 올바른 타입인지,
- 문자열과 리스트의 길이,
- 본문 크기,
- 지금 이 호출이 허용되는지,
- 클라이언트 하나가 동시에 실행하는 작업 수,
- 시간 제한.

클라이언트는 이 검사의 절반을 다시 합니다.

AdHoc에서는 선언이 검사가 되며, 이 검사는 사용자의 처리기가 pack을 받기 전에 실행됩니다:

| 검사 | 출처 |
|:--|:--|
| 어떤 메시지인지 | pack ID.<br>수신기가 ID를 디스패치할 수 없으면, 연결을 잃은 링크로 보고 닫으며, 재개 가능한 세션은 일시 중단됩니다.<br>직렬 회선에서는 수신기가 그 프레임만 버립니다. |
| 필드 존재, 올바른 타입 | 배치 자체: 명세가 위치, 타입, null 비트를 정합니다 |
| 문자열과 컬렉션 길이 | `[D(+N)]` 특성과 `[D(N)]` 특성, 기본값 255.<br>C# 런타임은 너무 긴 문자열을 할당하기 전에 거부합니다. |
| 원시 스트림의 크기 | 양쪽의 `[S(N)]` 특성 |
| 지금 허용됨, 오래되지 않음 | 상태 가드(pack을 보낼 때 `DISCARDED_BYSTATE`)와 epoch |
| 동시성 | `MaxActiveInstances`.<br>피어가 한도보다 인스턴스를 하나 더 열면, 그 피어는 적대적인 것으로 간주되며 연결이 중단됩니다. |
| 멈춘 피어 또는 단계 | 연결의 `[ReceiveTimeout]`(피어가 사라짐)과 상태의 `[ReceiveTimeout]`(단계가 끝나지 않음), `[TransmitTimeout]`, `[Deadline]`, `[Idle]` |
| 값 범위 | `MIN` / `MAX` 상수로 공개됩니다.<br>그래도 사용자 코드는 setter를 호출하기 전에 입력을 검사해야 합니다. |

![도착하는 바이트와 사용자의 처리기 사이에서, 생성된 관문으로 이루어진 단순화한 수신 파이프라인을 왼쪽에서 오른쪽으로 보여 주는 그림입니다. 관문 1: pack ID를 알고 있습니까? 관문 2: 현재 상태에서 pack이 허용됩니까? 관문 3: Actor 인스턴스가 MaxActiveInstances 안에 있고 현재 epoch에 있습니까? 관문 4: 문자열, 컬렉션, 스트림이 선언된 한도 안에 있습니까? 각 관문 아래에는 빨간 출구가 있습니다. 출구 1: 연결이 잃은 링크로 닫힙니다. 재개 가능한 세션은 일시 중단됩니다. 직렬 회선에서는 그 프레임만 버려집니다. 출구 2: 오류 처리기가 보고를 받습니다. 출구 3: 연결이 중단되거나, 오래된 pack이 버려집니다. 출구 4: 오버플로로 거부됩니다. 아래에는 타이머 띠가 있습니다: ReceiveTimeout, TransmitTimeout, Deadline, Idle. 끝에서 사용자의 처리기는 타입이 있는 pack과 다음 상태의 송신기를 받습니다.](docs/img/readme-checks.ko-KR.svg)

→ MANUAL: [와이어 ID로 디스패치](MANUAL.ko-KR.md#dispatch-by-wire-id-and-uniqueness) · [문자열](MANUAL.ko-KR.md#strings) ·
[컬렉션 한도](MANUAL.ko-KR.md#collection-limits-_defaultmaxlengthof) ·
[Actor 인스턴스 열기와 그 한도](MANUAL.ko-KR.md#opening-an-actor-instance-and-its-limit) ·
[연결 시간 제한](MANUAL.ko-KR.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[범위 상수](MANUAL.ko-KR.md#range-constants-in-the-generated-code)

<a id="routing-paid-once-per-socket"></a>
### 소켓마다 한 번만 치르는 라우팅 비용

요청/응답은 각 요청을 호스트와 경로로 라우팅하며, 버전은 경로 세그먼트나 헤더에 들어갑니다. 두 버전을 처리하는 처리기는
버전을 확인해 처리를 나눠야 합니다.

AdHoc 다중화기는 한 호스트의 여러 연결을 포트 하나에서 처리합니다. 각 소켓은 1바이트로 시작합니다: 연결을 거는 호스트의
mux id입니다. 이 바이트는 소켓마다 한 번 보내며, pack마다 보내는 일은 절대 없습니다. 이 바이트 뒤로 소켓은 해당 연결의 일반
링크입니다.

피어의 새 세대는 자기 연결을 가진 새 호스트입니다. 이전 세대는 동결된 채로 남으며, 포트 하나가 두 세대를 모두 처리합니다.
따라서 처리기는 반대쪽에 어떤 버전이 있는지 물을 필요가 전혀 없습니다.

```csharp
interface Port : Multiplex<(Link, LinkV1)> { }   // Device와 DeviceV1이 같은 포트로 연결을 겁니다
```

같은 포트는 브라우저도 처리할 수 있습니다. 다중화기에 `HTTP<Host>`를 추가하세요. `HTTP<Host>`는 연결이 아니며, 이 포트가
호스트의 페이지도 보내고 호스트의 WebSocket도 받는다는 뜻입니다. 그러면 브라우저와 네이티브 피어가 포트 하나를 사용합니다.

```csharp
interface LampPort : Multiplex<(Control, HTTP<Lamp>)> { }   // 브라우저에는 페이지와 WebSocket, Panel에는 일반 TCP
```

![위에는 요청/응답이 있습니다: 요청이 한 줄로 늘어서 있습니다. 각 요청은 본문 앞에 같은 회색 라우팅 블록으로 시작합니다: 메서드, 버전 세그먼트가 있는 경로, 호스트. 아래에는 AdHoc이 있습니다. 다중화 포트는 소켓마다 바이트 하나, 즉 연결을 거는 호스트의 mux id를 읽고, 그 소켓을 해당 연결에 넘깁니다. Device의 바이트는 Link로 가고, DeviceV1의 바이트는 동결된 LinkV1로 갑니다. 그 뒤로 소켓은 pack만 운반합니다.](docs/img/readme-route-once.ko-KR.svg)

→ MANUAL: [다중화된 소켓의 첫 바이트](MANUAL.ko-KR.md#the-first-byte-of-a-multiplexed-socket) ·
[호스트의 mux id](MANUAL.ko-KR.md#the-mux-id-of-a-host) ·
[다중화 포트의 HTTP](MANUAL.ko-KR.md#http-on-a-multiplexed-port) ·
[포트 하나 뒤의 여러 세대](MANUAL.ko-KR.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[새 세대는 새 호스트](MANUAL.ko-KR.md#a-new-generation-is-a-new-host)

<a id="middle-tiers-that-carry-what-they-cannot-read"></a>
### 읽을 수 없는 것을 운반하는 중간 계층

요청/응답에서는 중간의 프록시가 보통 트래픽을 복호화하고, 거쳐 가는 모든 데이터를 읽습니다. 메시지를 보관하는 저장소는
메시지를 파싱하거나, 텍스트로 보관했다가 읽을 때마다 다시 파싱합니다.

AdHoc은 이를 다르게 처리합니다:

- **특성 하나가 전송 계층을 암호화합니다.** 연결에 `[Noise]` 특성을 붙이세요: `[Noise(NoiseAttribute.Pattern.NK)]`, `IK`,
  `XX` 또는 `KK`. 그러면 연결의 양 끝이 Noise 핸드셰이크로 키를 합의하고, 각 레코드를 ChaCha20-Poly1305로 봉인합니다. 정적
  키는 사용자의 것입니다: 생성된 region “The keys of Noise”가 파일이나 환경에서 키를 반환합니다. `[Noise]` 특성이 없으면 전송
  계층에 추가 비용이 없습니다. TLS는 전송 계층 아래에 들어가며, `[Noise]` 아래에도 들어갑니다. TLS는 사용자 코드가 연결마다
  선택합니다: [암호화와 인증](MANUAL.ko-KR.md#encryption-and-authentication).
- **TLS냐 Noise냐는 암호학이 아니라 신뢰의 문제입니다.** TLS는 양쪽이 서로 모를 때 좋은 선택입니다. 그때 양쪽은 제3자로부터
  신뢰를 얻습니다: 인증서, 인증 기관, 도메인 이름. Noise는 양 끝을 모두 사용자가 소유하고, 사용자가 키를 직접 나눠 줄 때 좋은
  선택입니다. 키는 클라이언트에 내장되거나, 클라이언트가 연결을 거는 주소와 함께 옵니다. 그러면 갱신할 인증서도 없고, 합의할
  버전과 암호화 알고리즘도 없습니다. 고정된 인증서를 쓰는 TLS도 같은 종류의 신뢰를 주지만, 유지 관리가 더 필요합니다:
  [무엇을 켤지 고르기](MANUAL.ko-KR.md#choosing-what-to-switch-on).
- **콘텐츠의 압축과 암호화는 선언입니다.** `[Zstd]`, `[ChaCha20]`, 사용자 자신의 단계는 필드, pack 또는 연결에 붙는
  특성입니다. pack이 절대 1024바이트(기본 한도)보다 길어질 수 없으면, AdHocAgent는 그 pack의 압축 단계를 제거합니다.
- **릴레이는 봉인된 바이트를 전달합니다.** 가상 연결에서는 변환 체인이 종단 간으로 이어집니다. 생성된 릴레이는 schema
  없이, 키 없이, 일정한 메모리로 바이트를 전달합니다.
- **저장소는 읽을 수 없는 것을 보관합니다.** trim이 있으면 저장소는 페이로드가 압축되고 암호화되어 있어도 페이로드를 원시
  바이트로 보관할 수 있습니다. 반대쪽 끝은 여전히 타입이 있는 객체를 받습니다.
- **비용이 알려져 있습니다.** pack 단위 암호화는 각 pack에 평문 바이트 12개를 추가합니다. `[ChaCha20]` 특성만으로는 기밀성은
  얻지만, 무결성은 얻지 못합니다.

→ MANUAL: [암호화 알고리즘의 키](MANUAL.ko-KR.md#keys-of-a-cipher) · [기본 제공 단계](MANUAL.ko-KR.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[기본 제공 단계가 보장하는 것](MANUAL.ko-KR.md#what-the-built-in-stages-guarantee) ·
[가상 연결과 릴레이](MANUAL.ko-KR.md#virtual-connections-and-relays) · [Trim](MANUAL.ko-KR.md#trims)

<a id="where-text-and-requestresponse-still-win"></a>
### 텍스트와 요청/응답이 여전히 유리한 경우

위치로 식별되는 필드를 쓰는 바이너리 프로토콜에는 실제 비용이 있습니다:

- **바이트는 스스로를 기술하지 않습니다.** 와이어에서는 pack ID와 필드 위치만 데이터를 식별합니다. 다중화 포트에서는 바이트
  하나, 즉 호스트의 mux id가 피어도 식별합니다. 명세가 없으면 캡처한 패킷을 읽을 수 없습니다.
- **필드를 제자리에 추가할 수 없습니다.** 필드를 추가, 제거 또는 재정렬하면 다른 pack이 되며, 양 끝을 함께 다시 생성하고
  배포해야 합니다. 업데이트할 수 없는 피어는 동결된 세대에 남습니다. 이 방식은 나열할 수 있는 피어에는 통하지만, 세대 수에
  제한이 없는 개방형 생태계에는 통하지 않습니다.
- **varint는 기준점이 올바른 곳에 있어야 합니다.** 기준점이 잘못된 곳에 있으면, varint는 고정 폭 필드보다 비용이 더 들 수
  있습니다. 범위 전체에 고르게 퍼진 값에는 varint가 아니라 `[MinMax]` 특성을 사용하세요. varint는 값이 몰리는 곳에서만
  이점이 있습니다([와이어에서 더 적은 바이트](#fewer-bytes-on-the-wire)에서 두 경우를 모두 보여 줍니다).

다음 경우에는 텍스트 요청/응답이 더 단순한 선택입니다:

- 모르는 클라이언트를 위한 공개 API,
- 사람이 범용 도구로 살펴보는 트래픽,
- 작고 드문 호출.

[AdHoc이 맞지 않는 경우](#when-adhoc-is-not-the-right-tool)를 참조하세요.

→ MANUAL: [와이어에서 pack과 피어를 구별하는 방법](MANUAL.ko-KR.md#how-packs-and-peers-are-told-apart-on-the-wire) ·
[와이어 형식의 일부인 필드 순서](MANUAL.ko-KR.md#the-order-of-fields-is-part-of-the-wire-format) ·
[별도 세대가 맞는 경우](MANUAL.ko-KR.md#when-separate-generations-fit) · [varint가 손해를 보는 경우](MANUAL.ko-KR.md#when-varint-loses)

<a id="packs-that-cost-almost-nothing"></a>
## 비용이 거의 없는 pack

*AdHoc이 pack의 비용을 낮추는 방법입니다. pack은 ID만으로 이루어질 수 있고, 작은 값끼리 비트를 공유할 수 있으며, 숫자가 되거나
객체 없이 존재할 수 있습니다.*

보통 pack은 객체입니다: 보내는 쪽은 이 객체를 할당하고 채우고 직렬화하며, 받는 쪽은 바이트를 파싱하여 다른 객체로 만듭니다.
데이터가 허용하는 경우 AdHoc은 이 비용을 없애며, 이러한 결정의 대부분은 생성기가 대신 내립니다.

| 대상 | 설명 | 와이어에서 | 메모리에서 |
|:--|:--|:--|:--|
| [빈 pack](#empty-packs-a-message-that-is-only-its-id) | 분기가 보내는, 필드가 없는 pack | pack ID만 | pack마다 할당 없음 |
| [비트 필드](#bit-fields-small-values-share-the-packs-bits) | 코드값이 7비트에 들어가는 각 필드: `bool`, `bool?`, 작은 열거형과 범위 | 필드마다 1~7비트, 서로 붙여서 채움 | pack 안에 있으며, 일반 값으로 읽음 |
| [Value Pack](#value-packs-a-pack-that-is-a-number) | 필드가 64비트에 들어가는 pack | ID와 비트, 바이트 단위로 올림 | 정수 하나: 객체 없음, 포인터 없음 |
| [헤더가 있는 빈 pack](#beyond-64-bits-an-empty-pack-with-a-header) | Value Pack에 담기에는 너무 넓어서, 빈 pack의 헤더 필드로만 보내는 값 | ID와 헤더 비트 | 객체 없음<br>송신 큐 안의 값<br>수신 버퍼 위의 뷰 |
| [구현이 없는 pack](#packs-without-implementation-straight-into-your-own-structures) | 사용자 객체 위의 인터페이스 | 다른 pack과 같은 바이트 | 생성된 객체 없음: 바이트가 사용자 데이터 구조로 바로 들어감 |

<a id="empty-packs-a-message-that-is-only-its-id"></a>
### 빈 pack: ID만으로 이루어진 메시지

**빈 pack**은 분기가 보내는, 필드가 없는 클래스입니다. 무언가가 일어났다는 사실이 유일한 정보인 경우가 많습니다: 이벤트, 명령,
확인 응답, 상태 전이가 그렇습니다. 이런 경우에는 빈 pack 자체가 정보입니다:

```csharp
/// <see cref="InCS"/>
struct Server : Host
{
    public class Shipped { }        // 빈 pack: 이벤트 그 자체
}

interface Link : Connects<Client, Server>
{
    [L____________<Waiting, Client.Order>]
    struct Start { }

    [____________R<Start, Server.Shipped>]      // 빈 pack이 대화를 다음으로 진행시킵니다
    struct Waiting { }
}
```

![세 개의 패널. 필드가 없는 public class Shipped { }를 선언하고, 상태 Waiting에 분기 [____________R<Start, Server.Shipped>]를 선언합니다. 이 분기는 데이터가 없는 전이입니다. 와이어에서 일반 pack은 ID 다음에 필드가 옵니다. 빈 pack은 ID뿐입니다: 연결의 ID가 1바이트에 들어가는 동안은 1바이트입니다. 생성된 수신기는 유일한 인스턴스인 Shipped.Handler.ONE이며, 읽을 것이 없습니다. 이 pack은 상태 머신을 Waiting에서 Start로 옮기며, pack마다 할당하지 않습니다. 아래: Shipped pack 100만 개는 와이어에서 ID 100만 개만큼의 비용이 들고 객체는 없습니다. 필드 타입으로 쓰면 빈 pack은 bool이 됩니다: 있음 또는 없음. 어떤 분기도 보내지 않는 빈 클래스는 pack이 아니라 상수 집합입니다.](docs/img/readme-empty-pack.ko-KR.svg)

- **ID만 와이어로 나갑니다.** 한 연결의 모든 pack ID는 같은 고정 폭을 가집니다: 가장 큰 ID가 1바이트에 들어가는 동안은
  1바이트입니다. 빈 pack은 ID 뒤에 아무것도 추가하지 않습니다.
- **할당되는 것이 없습니다.** `Shipped` pack 100만 개는 와이어에서 ID 100만 개만큼의 비용이 들고, 메모리에는 객체가 없습니다.
- **빈 pack은 상태 머신을 진행시킵니다.** 분기에서 빈 pack은 데이터가 없는 전이(위의 `Waiting` → `Start`)입니다.
  양 끝의 생성된 코드는 다른 pack과 마찬가지로 이 pack을 검사합니다.
- **필드 타입으로 쓰면 빈 pack은 `bool` 타입이 됩니다.** 타입이 빈 pack인 필드는 있음 또는 없음만 나타낼 수 있으므로,
  AdHocAgent는 타입을 `bool`로 바꾸고 경고를 표시합니다. 어떤 분기도 보내지 않는 빈 클래스는 pack이 아니라 상수
  집합입니다: 상수와 중첩 선언을 두는 곳입니다.

→ MANUAL: [빈 pack](MANUAL.ko-KR.md#empty-packs) · [필드 타입으로 쓰는 빈 pack](MANUAL.ko-KR.md#an-empty-pack-as-a-field-type)

<a id="bit-fields-small-values-share-the-packs-bits"></a>
### 비트 필드: pack의 비트를 공유하는 작은 값

**모든** pack에서 작은 필드는 자기만의 바이트를 받지 않습니다. 모든 값이 7비트에 들어가는 필드는 작은 필드이며, 선택적
필드에서는 “없음”도 값 하나로 셉니다. 작은 필드는 pack의 **비트 저장 영역**에 들어가며, 그곳에서 비트가 서로 붙어 채워집니다.
합계는 pack 전체에 대해 한 번만 바이트 단위로 올림합니다.

```csharp
enum Gear { Park, Drive, Reverse }

public class Status
{
    long                    at;         // 8바이트, 고정
    bool                    ignition;   // 1비트
    bool?                   door_open;  // 2비트: false, true, 없음
    Gear                    gear;       // 2비트: 값 3개
    Gear?                   wanted;     // 2비트: 값 3개 + 없음
    [MinMax(0, 100)] byte   fuel_pct;   // 7비트: 값 101개
    [MinMax(-20, 20)] sbyte tilt;       // 6비트: 값 41개
    [D(+32)] string         driver;     // 문자열: 비트 필드가 아님
}
```

![위: 와이어 상의 pack Status. ID와 long 필드 at의 8바이트가 있습니다. 그 뒤에 비트 저장 영역 3바이트, null 비트 1바이트, 문자열 driver가 옵니다. 아래의 확대 그림은 비트 저장 영역을 3바이트 안의 24비트로 보여 줍니다. 비트 0이 처음이며, 필드는 선언 순서대로 놓입니다. 필드 ignition: 1비트(bool). 필드 door_open: 2비트(bool?: false, true, 없음). 필드 gear: 2비트(Gear). 필드 wanted: 2비트(Gear?). 필드 fuel_pct: 7비트(0~100), 바이트 1로 이어집니다. 필드 tilt: 6비트(-20~20), 바이트 2로 이어집니다. 그다음 4비트는 사용하지 않습니다. 각 필드는 자기 코드값을 담으며, 코드값은 값에서 min을 뺀 것입니다. “없음”은 필드 안에서 코드값 하나를 더 차지합니다. 맨 아래: 작은 필드 6개가 각각 1바이트를 쓰면 6바이트가 필요합니다. 비트 저장 영역에서는 3바이트를 차지하며, 그중 20비트를 사용합니다.](docs/img/readme-bit-storage.ko-KR.svg)

- **비트 필드가 되는 것:**
  - `bool`(1비트),
  - `bool?`(2비트: false, true, 없음),
  - 코드값이 최대 128개인 열거형(선택적 열거형에서는 “없음”의 코드값이 이 128개 중 하나입니다),
  - `[MinMax]` 범위 크기(선택적 숫자이면 “없음”을 위한 1을 더한 값)이 128 미만인 숫자.

  필드는 가장 큰 코드값을 담을 수 있는 최소 비트 수를 차지합니다.
- **“없음”의 비용은 바이트가 아니라 코드값 하나입니다.** 선택적 비트 필드는 값이 없다는 사실을 자기 비트 안의 추가
  코드값 하나로 저장합니다. 값이 3개인 `Gear?` 타입도 여전히 2비트를 차지합니다.
- **바이트 수는 필드가 아니라 pack이 정합니다.** 위의 작은 필드 6개는 20비트를 차지하므로, 와이어에서 모두 합쳐 3바이트를
  차지합니다.
- **사용자 코드에는 일반 타입이 보입니다.** getter와 setter는 `bool`, `bool?`, `Gear`, `byte` 타입을 사용합니다. 비트는 생성된
  코드 안과 와이어에만 있습니다.

→ MANUAL: [비트 필드](MANUAL.ko-KR.md#bit-fields-small-values-share-the-packs-bits) ·
[MinMax로 원시 타입 필드 좁히기](MANUAL.ko-KR.md#narrowing-a-primitive-field-with-minmax) ·
[와이어에서 없는 값](MANUAL.ko-KR.md#absent-values-on-the-wire) ·
[와이어에서 pack의 배치](MANUAL.ko-KR.md#the-layout-of-a-pack-on-the-wire)

<a id="value-packs-a-pack-that-is-a-number"></a>
### Value Pack: 숫자인 pack

필드를 모두 합쳐 64비트에 들어가는 pack은 **Value Pack**입니다. 생성기는 이 pack을 정수 하나로 바꾸며, 객체도, 힙 할당도,
간접 참조도 없습니다. 이는 C#, Java, Rust, Go, C++, C에서는 항상 성립하며, TypeScript에서는 pack이 53비트에 들어가는 동안
성립합니다. Value Pack은 사용자가 직접 표시하지 않습니다: 생성기가 찾아냅니다.

```csharp
class Position                      // 48비트: Value Pack
{
    float x;
    byte  layer;
    byte  flags;
}

class Status                        // 6비트: Value Pack
{
    [MinMax(0, 7)] byte priority;   // 3비트
    bool                is_leader;  // 1비트
    [MinMax(0, 3)] byte mode;       // 2비트
}

public class Order
{
    ulong              id;
    Status             status;      // Order 안의 6비트
    Position           at;
    [D(16)] Position[] route;       // 최대 16개의 Value Pack: 숫자 16개, 객체 없음
}
```

![왼쪽: float 3개를 가진 일반 pack Point3, 96비트. 이 pack의 배열은 항목마다 참조 하나를 담습니다. 각 참조는 헤더와 필드 x, y, z를 가진 별도의 객체를 가리킵니다. 항목마다 할당 하나, 헤더 하나, 따라가야 할 포인터 하나의 비용이 듭니다. 오른쪽: float x, byte layer, byte flags를 가진 Value Pack Position, 48비트. 이 pack의 배열은 64비트 숫자의 배열이며, x, layer, flags는 고정 슬롯에 있고 16비트는 사용하지 않습니다. 각 항목은 객체도 포인터도 없는 정수 하나이며, 값으로 복사됩니다. 아래: 세 언어의 같은 Value Pack, 와이어 상의 바이트도 같습니다: pack ID와 6바이트. C#에서는 ulong Value 위의 partial struct Position이며, 필드마다 속성이 있습니다. Java에서는 @Position long pos이며, 정적 get, set, New가 있고 객체는 절대 없습니다. TypeScript에서는 type Position = number이며, 53비트를 넘을 때만 클래스입니다.](docs/img/readme-value-pack.ko-KR.svg)

- **계산에 들어가는 것:**
  - `bool`: 1비트,
  - 정수, `float`, `double`: 자기 폭, 또는 `[MinMax]`를 쓰면 더 적게,
  - `char`: 16비트,
  - 열거형: 코드값의 폭,
  - `DateTime`: 64비트,
  - 다른 Value Pack: 그 pack의 폭.

  `[MinMax]` 범위 덕분에만 64비트에 들어가는 pack도 Value Pack입니다. 문자열, 컬렉션, `Binary`, 스트림은 절대
  Value Pack의 일부가 되지 않습니다.
- **와이어에서.** Value Pack을 단독으로 보내면, ID와 비트가 바이트 단위로 올림되어 와이어로 나갑니다. 예를 들어
  AdHoc 자체의 23비트 `Progress` pack은 ID와 3바이트를 차지합니다.
- **모든 언어에서 같은 pack, 같은 바이트.** 예:
  - C#: 부호 없는 정수 하나 위의 `partial struct`이며, 필드마다 속성이 있습니다.
  - Java: pack은 원시 타입에 붙는 애너테이션 `@Position long`이며, 정적 접근자가 있습니다. 생성된 코드는 이 pack의 객체를 절대 만들지 않습니다.
  - TypeScript: pack은 *그 자체로* `number`입니다(53비트를 넘을 때만 클래스).

  pack을 사용하는 코드는 Java와 TypeScript에서 같은 모양입니다:

  ```java
  @Position long pos = Position.New.of( 1.5f, (char) 3, (char) 4 );   // 선언 순서의 필드
  pos = Position.set.x( pos, 2.5f );                                   // 값: setter가 새 pack을 돌려줍니다
  float x = Position.get.x( pos );
  ```

- **타입이 올 수 있는 곳이면 어디든.** Value Pack은 필드, 배열 항목, Map의 키나 값, Set 항목이 될 수 있습니다. Value Pack의
  배열은 숫자의 배열입니다. nullable Value Pack은 범위 밖의 `NULL` 코드값을 받습니다.
- **스마트 평탄화.** 필드가 하나뿐인 Value Pack을 타입으로 쓰는 필드는 그 하나의 필드의 타입을 받습니다. 예를 들어
  `class Temperature { float celsius; }` 클래스를 `Temperature measurement;` 필드로 쓰면, 생성기는 `float measurement` 필드를
  만듭니다. nullable 필드는 nullable로 남습니다.

→ MANUAL: [Value Pack](MANUAL.ko-KR.md#value-packs) · [Value Pack의 배치](MANUAL.ko-KR.md#how-a-value-pack-is-laid-out) ·
[스마트 평탄화](MANUAL.ko-KR.md#smart-flattening) ·
[각 언어에서 생성된 Value Pack](MANUAL.ko-KR.md#the-generated-value-pack-in-each-language) ·
[Java와 TypeScript에서 Value Pack 다루기](MANUAL.ko-KR.md#working-with-a-value-pack-in-java-and-typescript)

<a id="beyond-64-bits-an-empty-pack-with-a-header"></a>
### 64비트를 넘을 때: 헤더가 있는 빈 pack

Value Pack은 64비트를 넘을 수 없습니다. 좌표 3개(`float x, y, z`, 12바이트)는 일반 pack이 되며, 보내는 pack마다 객체 하나의
비용이 듭니다. 이 비용을 피하려면 값을 **헤더**에 담아 나르는 **빈 pack**을 사용하세요.

```csharp
class Position { }                              // 빈 pack: ID만 전달됩니다

interface Link : Connects<Station, Drone>
{
    class XYZ : HeaderFor<Position>             // 좌표는 헤더에 실려 갑니다
    {
        public float x;
        public float y;
        public float z;
    }

    [____________r<Position>]
    struct Live { }
}
```

![두 줄. 위: float 3개를 가진 일반 pack Point3. 보내는 쪽은 메시지마다 객체 하나인 new Point3()를 만들고, 큐는 참조를 담습니다. 와이어는 pack ID와 x, y, z를 나릅니다. 받는 쪽은 처리기 전에 또 다른 new Point3()를 만듭니다. 아래: float x, y, z를 담은 헤더 XYZ : HeaderFor<Position>을 가진 빈 pack Position. 호출 send(x, y, z, ...)는 숫자 3개를 넘기고, 큐는 값을 담습니다. 와이어는 같은 바이트를 나릅니다: pack ID와 12바이트. 받는 쪽은 처리기에 수신 버퍼 위의 XYZ 헤더 뷰를 주고, 처리기는 그 뷰에서 x(), y(), z()를 읽습니다. 맨 아래: 어느 쪽에도 객체가 없습니다. 헤더 필드는 nullable이 아닌 단일 원시 타입이며, MinMax를 쓸 수 있습니다. 다음 pack이 뷰를 덮어쓰므로, 값은 처리기 안에서 읽으세요.](docs/img/readme-header-trick.ko-KR.svg)

- **숫자로 보냅니다.** `Position`의 생성된 `send` 메서드는 `x`, `y`, `z`를 매개 변수로 받아 연결의 송신 큐에 값으로
  넣습니다. 빈 pack에는 객체가 없으므로 pack 객체를 만들지 않습니다.
- **뷰로 받습니다.** 받는 쪽도 객체를 만들지 않습니다. 받는 쪽의 처리기는 헤더를 수신 버퍼 위의 뷰로 받아, 그 뷰에서
  `x()`, `y()`, `z()`를 직접 읽습니다. 다음 pack이 값을 덮어쓰므로, 값은 처리기 안에서 읽으세요.
- **같은 바이트.** 와이어에서 이 pack은 ID와 12바이트이며, pack `{ float x, y, z; }`와 비용이 같습니다. 다른 필드와
  마찬가지로 헤더 필드도 `[MinMax]`로 더 좁힐 수 있습니다.
- **헤더 규칙이 적용됩니다.** 헤더 필드는 nullable이 아닌 단일 원시 타입입니다: `bool`, 정수, `float`, `double`.
  문자열, 배열, 중첩 pack은 허용되지 않습니다. 연결 안에서 선언한 헤더는 그 연결에서 양방향으로 쓰입니다.

→ MANUAL: [헤더가 있는 빈 pack](MANUAL.ko-KR.md#an-empty-pack-with-a-header-values-without-an-object) ·
[pack 헤더](MANUAL.ko-KR.md#pack-headers-headerfor) · [빈 pack](MANUAL.ko-KR.md#empty-packs)

<a id="packs-without-implementation-straight-into-your-own-structures"></a>
### 구현이 없는 pack: 사용자 데이터 구조로 직접

각 pack은 구현이 **있는** 형태나 **없는** 형태로 받을 수 있으며, 이 선택은 호스트, 언어, pack마다, 심지어 필드마다 할 수
있습니다. 구현이 있으면(`+`, 기본값) 생성기는 데이터를 담는 클래스를 만듭니다. 구현이 없으면(`-`) 생성기는 인터페이스만
만들고, 사용자 객체가 그 인터페이스를 구현합니다:

- pack을 받을 때 파서는 소켓 버퍼에서 각 필드를 디코딩하면서 필드마다 사용자의 **setter**를 하나씩 호출합니다.
- pack을 보낼 때 직렬화기는 각 필드를 소켓 버퍼에 쓰면서 필드마다 사용자의 **getter**를 하나씩 호출합니다.

생성된 객체는 할당되지 않으며, 어느 쪽도 pack의 복사본을 보관하지 않습니다. 데이터는 소켓 버퍼에서 사용자 데이터 구조로
바로 들어갑니다: 사용자의 레코드, 열, 링 버퍼, 컬렉션입니다. 보낼 때는 데이터가 이 구조에서 소켓 버퍼로 바로 돌아갑니다.

![두 줄. 각 줄은 한 pack의 양방향을 보여 줍니다. 위 줄, 구체(+): 수신 버퍼가 바이트를 생성된 파서에 넘깁니다. 파서는 생성된 pack 객체를 채우고, 그다음 사용자 코드가 그 객체를 읽습니다. 보낼 때는 사용자 코드가 생성된 pack 객체를 채우고, 직렬화기가 그 객체를 송신 버퍼에 복사합니다. 아래 줄, 추상(-): 바이트가 도착하면 파서가 사용자 객체의 setter를 필드별로 호출합니다. 보낼 때는 직렬화기가 사용자 객체의 getter를 필드별로 호출합니다. 양방향 모두 생성된 pack 객체가 없습니다.](docs/img/dev-10-impl-modes.ko-KR.svg)

```csharp
/// <see cref='InJAVA'/>--          // Java: 이 호스트의 모든 pack을 구현 없이
struct Broker : Host { }
```

마커 뒤의 첫 번째 문자는 누가 데이터를 담을지 정하고, 두 번째 문자는 생성기가 동등성 메서드와 해시 메서드를 만들지 정합니다.
구체 형태는 `++`, `+-`이고, 추상 형태는 `-+`, `--`입니다. 그다음 사용자 코드는 생성된 `_Allocator` 클래스에 어떤 사용자
객체가 각 pack을 받을지 알려 줍니다:

```java
Broker._Allocator.DEFAULT.new_Producer_Append = receiver -> myLog.nextSlot();   // 들어오는 Producer.Append가 사용자 객체에 들어갑니다
```

- **배열은 윈도로 도착합니다.** 사용자 코드는 1바이트 요소의 배열(`Binary`, `byte`, 1바이트 열거형)을 수신 버퍼 자체의
  윈도로 받습니다. 그러면 사용자 코드는 블록 전체를 한 번의 연산으로 자기 링 버퍼, 열 또는 파일에 복사할 수 있습니다.
  저장된 그대로 와이어로 나가는 더 넓은 요소의 배열은 온전한 요소 단위의 윈도로 도착합니다. 비트로 묶인 항목은 8개씩
  온전한 그룹으로 도착합니다.
- **모델은 둘이 아니라 하나.** 데이터베이스 호스트, 브로커, 클라이언트 라이브러리는 자기 데이터 구조를 유지하면서 네트워크
  계층을 얻습니다. 동기화를 유지해야 하는 두 번째 모델도, 방향마다 pack마다 필요한 변환도 없습니다.
- **프로토콜 단위가 아니라 호스트 단위.** 같은 pack이 기존 시스템과 연결하는 호스트에서는 추상이고, 새 클라이언트에서는
  구체일 수 있습니다. 두 경우 모두 와이어 상의 바이트는 같습니다.

→ MANUAL: [구현 한정자](MANUAL.ko-KR.md#implementation-modifiers-who-holds-the-data) ·
[+ 또는 - 선택](MANUAL.ko-KR.md#choosing--or---generated-objects-or-your-own-structures) ·
[구현 관리](MANUAL.ko-KR.md#implementation-management-host-pack-and-field-rules) ·
해법 [R15. 사용자 데이터 구조로 바로 수집](#r15-ingest-straight-into-your-own-data-structures)

<a id="virtual-connections-through-hosts-that-cannot-read"></a>
## 가상 연결: 읽지 못하는 호스트를 거쳐서

*두 호스트는 직접 연결된 것처럼 통신하지만, 그 바이트는 바이트를 파싱하지도 않고 키를 갖지도 않는 릴레이를 거쳐 갑니다.*

어떤 호스트는 중간 호스트를 거쳐야만 피어에 닿을 수 있습니다. 예:

- 브라우저는 게이트웨이를 거쳐야만 서버에 닿습니다.
- 기술자는 백엔드를 거쳐야만 차량에 닿습니다.
- NAT 뒤의 장치는 브로커를 거쳐야만 닿을 수 있습니다.

보통 중간 호스트는 각 메시지를 디코딩하고 다시 인코딩하므로, 모든 schema, 모든 키, 가장 큰 메시지를 위한 메모리가
필요합니다. 또한 프로토콜이 바뀔 때마다 중간 호스트를 다시 빌드해야 합니다. AdHoc에서는 양 끝과 그 사이의 호스트를
선언합니다. 각 중간 호스트는 바이트를 전달하지만 읽지는 않는, 생성된 **Relay**를 받습니다:

```csharp
interface ViewerToEdge : Connects<Viewer, Edge> { [_____lr_____<Beat>] struct One { } }   // 물리 구간
interface EdgeToHub    : Connects<Edge, Hub>    { [_____lr_____<Beat>] struct One { } }
interface HubToServer  : Connects<Hub, Server>  { [_____lr_____<Beat>] struct One { } }

[Zstd, ChaCha20]                                                        // 종단 간: 릴레이는 암호문을 나릅니다
interface ViewerToServer : VirtuallyConnects<Viewer, Server, (Edge, Hub)>
{
    [L____________<Live, WatchSub>]
    struct Start { }

    [____________r<WatchEvent>]
    [L____________<Start, WatchUnsub>]
    struct Live { }
}
```

`ADHOC_VERBOSE=1` 설정에서는 AdHocAgent가 찾은 라우트를 보여 줍니다: `The virtual connection ViewerToServer (…) is routed Viewer → Edge →
Hub → Server over ViewerToEdge + EdgeToHub + HubToServer`.

![한 줄로 놓인 호스트 4개. Viewer: TypeScript로 된 브라우저. Edge: Java로 된 공개 게이트웨이. Hub: Java로 된 내부 라우터. Server: 비공개, Java. 물리 구간: Viewer에서 Edge까지는 WebSocket, Edge에서 Hub까지와 Hub에서 Server까지는 TCP. Edge와 Hub는 각각 생성된 Relay를 실행합니다. 위쪽의 보라색 파선 호가 Viewer와 Server를 잇습니다. 이것이 ViewerToServer이며, 종단 간 연결 하나로, 직접 링크와 같은 Actor, 상태 머신, RPC, 세션을 가집니다. 두 엔드포인트가 Actor, 상태, pack을 가지며, Zstd와 ChaCha20 체인을 실행합니다. 구간 아래: 각 물리 구간은 여러 터널의 봉인된 청크를 나릅니다. 각 청크는 터널 ID(MaxTunnels 256이면 1바이트)로 시작합니다. ID 다음에는 릴레이가 절대 디코딩하지 않는 바이트가 옵니다. 세 가지 사실. 첫째, 릴레이는 schema도 키도 갖지 않으며, 어떤 크기의 페이로드에도 메모리 영역 하나를 씁니다. 둘째, 프로토콜이 바뀌면 두 엔드포인트를 다시 빌드하며, 릴레이는 그대로 둡니다. 셋째, 연결의 체인은 두 끝에서만 실행됩니다: ChaCha20은 내용을 숨기고, MAC은 무결성을 더합니다.](docs/img/readme-vc-overview.ko-KR.svg)

- **종단 간 일반 연결.** `Viewer`와 `Server`는 직접 연결과 같은 pack, Actor, 상태 머신, RPC, 기한, 그룹, 전달 보장을
  얻습니다. 중간 호스트는 대화에 참여하지 않습니다.
- **읽지 못하는 릴레이.** `PATH`에 있는 각 호스트는 생성된 `Relay`를 받습니다. 릴레이는 터널의 청크를 한 연결에서 다른
  연결로 옮기며, 청크를 디코딩하지 않습니다. 릴레이에는 안에 든 pack의 schema도, 키도, 전체 메시지를 담을 버퍼도 없습니다.
  어떤 크기의 페이로드도 일정한 메모리로 통과합니다. 반대쪽 끝이 느리면 가까운 끝도 느려지므로, 중간 호스트에 데이터가
  쌓이지 않습니다.
- **프로토콜이 바뀐 뒤에는 엔드포인트만 다시 빌드하세요.** 릴레이는 자신을 거쳐 가는 pack에 대해 아무것도 모르므로, 이 pack이
  바뀌어도 릴레이를 다시 생성하거나 배포하지 않습니다.
- **종단 간 압축과 암호화.** 가상 연결의 체인은 두 끝에서만 실행되므로, 위의 `[Zstd, ChaCha20]`에서는 릴레이가 압축된
  암호문을 나릅니다. `ChaCha20`은 내용을 숨기지만 인증하지는 않습니다. 무결성이 필요하면 자체 MAC 단계를 추가하세요.
- **운반 연결 하나 위의 여러 터널.** 두 호스트 사이의 가상 연결 하나의 바이트가 **터널** 하나를 이루며, 여러 터널이 물리
  구간을 공유합니다. `MaxTunnels`는 동시에 열 수 있는 터널 수와 와이어 상의 터널 ID 폭을 정합니다:

  | `MaxTunnels` | 터널 ID |
  |:--|:--|
  | 1 | ID 없음 |
  | 256(기본값) | 1바이트 |
  | 65 536 | 2바이트 |

- **여러 홉, 순서는 자유.** `PATH`는 호스트 하나 또는 임의 순서의 호스트 튜플입니다. AdHocAgent는 이 호스트들에서 `L`부터
  `R`까지 이어지는 물리 체인 하나를 찾습니다. 체인이 없거나, 모호하거나, 한 호스트를 두 번 거치면 AdHocAgent는 실행을
  멈춥니다.
- **파이프만.** 본문이 비어 있는 `VirtuallyConnects` 선언은 자체 프로토콜을 위한 가공하지 않은 바이트 터널입니다.

쓸모 있는 곳: [R6. schema 업데이트가 필요 없는 게이트웨이](#r6-a-gateway-that-never-needs-a-schema-update) ·
[R3. 여러 서비스를 위한 공개 포트 하나](#r3-one-public-port-for-many-services) ·
[R17. 페이로드를 보지 않는 중간 계층](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing).

→ MANUAL: [가상 연결과 릴레이](MANUAL.ko-KR.md#virtual-connections-and-relays) ·
[가상 연결 선언](MANUAL.ko-KR.md#declaring-a-virtual-connection) ·
[agent가 라우트를 찾는 방식](MANUAL.ko-KR.md#how-the-agent-finds-the-route) ·
[MaxTunnels와 MaxStream_KiloBytes](MANUAL.ko-KR.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay: 릴레이 호스트의 런타임 기본 요소](MANUAL.ko-KR.md#relay-the-runtime-primitive-on-a-relay-host) ·
[터널 위의 변환 체인](MANUAL.ko-KR.md#transform-chains-over-a-tunnel)

<a id="why-generate-code-from-a-description"></a>
## 명세에서 코드를 생성하는 이유

*다른 코드 생성기처럼 AdHoc은 도메인 특화 언어(DSL)로 쓴 명세에서 코드를 생성하며, 이 방법의 잘 알려진 이점이 그대로
적용됩니다. 하지만 AdHoc 명세는 메시지만이 아니라 시스템 전체를 다루므로, 이점이 더 큽니다.*

프로토콜을 직접 작성하면 같은 것을 여러 번 작성합니다:

- 언어마다, 메시지마다 인코더와 디코더,
- 연결마다 디스패치 switch,
- 각 쪽의 상태 머신,
- 재연결과 재전송 코드.

이 코드는 모두 서로 일치한 상태를 유지해야 합니다. 명세를 쓰면 모든 것을 한 번만 선언하고, 코드는 생성기가 작성합니다.
다음 표는 DSL 명세에서 생성한 코드의 일반적인 이점 네 가지가 AdHoc에서 무엇을 뜻하는지 보여 줍니다:

| 일반적인 이점 | AdHoc에서 |
|:--|:--|
| 직접 작성할 코드 감소 | 직렬화기, 파서, 디스패치, 상태 머신, 세션 처리를 직접 작성하지 않습니다. 사용자 코드는 표시된 주입 지점에 들어갑니다. |
| 버그 감소 | 무엇이든 사용자 컴퓨터를 떠나기 전에 AdHocAgent가 명세를 컴파일하고 모든 AdHoc 규칙에 따라 검사합니다. 생성기는 연결의 양 끝을 같은 선언에서 만듭니다. |
| 어디서나 같은 구현 | 명세 하나가 각 호스트의 코드를 그 호스트의 각 언어(C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart, Python)로 만들어 줍니다. 이 코드는 모두 같은 바이트를 씁니다. |
| 변경은 한 곳에서 | 명세를 수정하고, 수정이 영향을 미치는 호스트를 확인하고, 코드를 다시 생성하여 배포합니다. 사용자 코드는 그대로 남습니다. |

![왼쪽에서 오른쪽으로, 명세 하나. 주황색 카드: C# 파일 하나인 MyProtocol.cs. 이 파일은 pack과 필드, 호스트와 언어, 연결, Actor, 상태와 분기, 세션과 전달이 보장된 pack, 스트림, 체인과 trim, 가상 연결과 포트를 선언합니다. 회색 AdHocAgent 상자: 사용자 컴퓨터에서 Roslyn이 파일을 컴파일합니다. AdHocAgent는 파일을 모든 AdHoc 규칙에 따라 검사하고, 번호 테이블을 파일에 씁니다. 첫 오류에서 실행이 멈추고 아무것도 업로드하지 않습니다. 클라우드의 보라색 생성기 상자: 각 호스트의 코드를 그 호스트의 각 언어로. 노란색 호스트 카드 3개: C#의 Device, Java의 Server, TypeScript의 Browser. 각 카드에는 같은 Reading pack, 같은 MIN, MAX, STR_LEN_MAX 상수, 같은 상태 머신, 같은 15바이트 띠가 있습니다. 맨 아래: 이후의 각 변경마다 명세에서 호스트로 돌아가는 파선 경로가 있습니다. MyProtocol.cs를 수정하면 AdHocAgent .cs~가 수정이 영향을 미치는 호스트를 보여 주고, 코드를 다시 생성하여 배포합니다. 스마트 병합이 사용자 코드를 유지합니다.](docs/img/readme-one-description.ko-KR.svg)

<a id="what-you-write-and-what-is-generated"></a>
### 사용자가 작성하는 것과 생성되는 것

호스트의 코드는 세 부분으로 이루어집니다:

| 부분 | 담는 것 |
|:--|:--|
| 생성된 코드 | 직렬화기와 파서를 가진 pack, 송신기와 수신기를 가진 연결 클래스, 상태와 pack 디스패치를 가진 Actor, 상수 |
| 런타임 라이브러리 | 전송 계층(TCP, WebSocket, UDP), 버퍼, 컬렉션, 압축과 암호화 알고리즘 |
| 사용자 코드 | 두 곳: 생성된 파일 안의 주입 지점, 생성된 코드를 둘러싼 코드 |

주입 지점에서 사용자 코드는 다음을 정의합니다:

- 받은 pack이 무엇을 뜻하는지,
- Actor가 어떤 상태에 들어갈 때 무엇이 시작되는지,
- 시간 제한이 무엇을 하는지.

생성된 코드의 바깥에서 사용자 코드는 전송 계층을 만들고, 연결하고, pack을 보내고, 사용자 데이터 구조를 소유합니다. 아래 예는
AdHoc 자체 프로토콜의 생성된 C# 코드에 있는 주입 지점입니다:

```csharp
case Agent.AdHocProtocol.Server_.Info.__id_:
    actor.OnNewState(conn, CLOSE_.ONE);     // 생성된 코드: 상태 머신이 다음으로 진행했습니다
#region> Info OnReceived Event
    // 사용자 코드: 여기서 Info를 받는 것이 무엇을 뜻하는지
#endregion> ĀĄÿĀĄ.OnReceivedEvent
```

`#region>` 표시와 `#endregion>` 표시 사이의 줄은 사용자의 것입니다. 다음 배포는 `#endregion>` 뒤의 문자를 사용하여 이 줄을
다시 찾습니다.

어디서 시작할지 알아보려면 배포에 호스트의 **데모**를 요청하세요: C#에서는 `demo.cs`, TypeScript에서는 `demo.ts`, Java에서는
`demo/` 폴더입니다. 데모는 사용자가 제공해야 하는 메서드, 바로 쓸 수 있는 전송 계층, 데모가 보내는 pack을 보여 줍니다
([AdHoc이 호스트마다 생성하는 것](MANUAL.ko-KR.md#what-adhoc-generates-for-each-host)).

생성된 객체 없이 작업할 수도 있습니다: 호스트, 언어, pack, 필드마다 구체나 추상을 선택합니다. 구체 pack은 데이터를 담는
클래스이고, 추상 pack은 사용자 데이터 구조가 구현하는 인터페이스입니다. 추상 pack에서는 생성된 코드가 사용자 객체에서 직접
읽고 사용자 객체에 직접 씁니다. 두 경우 모두 와이어 상의 바이트는 같습니다.

![블록을 쌓은 호스트 프로그램 하나. 맨 위의 얇은 주황색 층: 생성된 코드를 둘러싼 사용자 코드. 이 코드는 전송 계층을 만들고, 연결하고, 보내고, 사용자 데이터 구조를 가집니다. 큰 노란색 블록: 생성된 코드. 직렬화기와 파서를 가진 pack, 송신기와 수신기를 가진 연결, 상태와 디스패치를 가진 Actor를 담습니다. 상태 가드, epoch와 시간 제한, 세션과 전달 보장, MIN, MAX, STR_LEN_MAX 같은 상수도 담습니다. 이 중 세 부분에는 작은 주황색 홈이 있습니다. 이것이 주입 지점이며, 여기서 사용자 코드가 pack의 의미, 상태가 시작하는 것, 시간 제한이 하는 일을 정의합니다. 맨 아래의 회색 블록: TCP, WebSocket, UDP 전송 계층, 버퍼, 컬렉션, Zstd, ChaCha20을 가진 런타임 라이브러리. 오른쪽의 주황색 윤곽선 안에는 AdHoc 없이 직접 작성해야 하는 코드가 있습니다. 이 코드에는 메시지와 언어마다 인코더와 디코더, 연결마다 디스패치 switch가 들어갑니다. 각 쪽의 상태 머신도 들어가며, 이 상태 머신들은 서로 일치한 상태를 유지해야 합니다. 목록에는 재연결, 재생, 확인 응답, 길이와 크기 검사, 각 호스트에 복사한 상수도 들어갑니다. 노란색 화살표가 이 목록에서 생성된 블록으로 이어집니다: 이 모든 것이 선언이 됩니다.](docs/img/readme-who-writes-what.ko-KR.svg)

→ MANUAL: [런타임의 생성된 코드와 사용자 코드](MANUAL.ko-KR.md#generated-code-and-your-code-at-runtime) ·
[AdHoc이 호스트마다 생성하는 것](MANUAL.ko-KR.md#what-adhoc-generates-for-each-host) · [주입 지점](MANUAL.ko-KR.md#injection-points) ·
[생성된 객체 또는 사용자 데이터 구조](MANUAL.ko-KR.md#choosing--or---generated-objects-or-your-own-structures)

<a id="errors-stopped-before-any-code-exists"></a>
### 코드가 생기기 전에 멈추는 오류

생성된 코드가 사용자 프로젝트에 닿기 전에 명세는 관문 두 개를 거칩니다:

1. **C# 컴파일러.** 명세는 일반 C# 코드이므로, 입력하는 동안 IDE가 컴파일 오류를 보여 줍니다. AdHocAgent는 Roslyn으로
   명세를 컴파일합니다.
2. **AdHoc 규칙.** AdHocAgent는 사용자가 제공한 명세 파일을 검사하고 첫 오류에서 실행을 멈춥니다. 명세에 오류가 없어질
   때까지 아무것도 사용자 컴퓨터를 떠나지 않습니다. 규칙의 일부:
   - 한 상태는 한쪽만 주도할 수 있습니다.
   - 한쪽은 한 상태에서 같은 pack을 한 번만 차지할 수 있습니다.
   - 값이 하나뿐인 범위는 거부됩니다.
   - 범위 크기가 1바이트에 들어가는 varint는 거부되며, `[MinMax]`를 쓰라는 힌트가 나옵니다.
   - 전달 보장 구간에는 세션을 유지하는 연결이 필요합니다.

   이 오류 중 두 가지와 그 수정:

   ```csharp
   [MinMax(5, 5)]         byte  level;    // ✗ "declares a range of a single value": 대신 상수를 선언하세요
   [A(1_000, 1_100)]      int   offset;   // ✗ "declares a value span that fits in a single byte ... Use [MinMax(min, max)]"
   [MinMax(1_000, 1_100)] int   offset;   // ✓ 값 101개: 와이어에서 7비트
   ```

생성기는 각 연결의 양 끝을 하나의 선언에서 만들므로, 한 필드가 호스트와 그 피어에서 서로 다른 타입을 가질 수 없습니다.

![명세에서 생성된 코드까지 관문 두 개를 거치는 가로 트랙. 관문 1: C# 컴파일러(Roslyn), 입력하는 동안 IDE가 보여 주는 것과 같은 오류. 예를 들어 Connects 선언에서 철자가 틀린 호스트 이름 Colector는 알 수 없는 타입입니다. 관문 2: AdHocAgent가 사용자 컴퓨터에서 검사하는 AdHoc 규칙. 빨간색 예 4개가 이 관문에서 멈춥니다. 그중 두 개는 양쪽이 모두 주도하는 상태와 한 상태에서 두 번 차지한 pack입니다. 나머지 두 개는 값이 하나뿐인 범위인 MinMax(5, 5)와 범위 크기가 1바이트에 들어가는 varint인 A(1_000, 1_100)입니다. 관문 2 다음에는 파선 경계가 있습니다: 명세에 오류가 없어질 때까지 아무것도 사용자 컴퓨터를 떠나지 않습니다. 끝: 호스트마다 생성된 코드.](docs/img/readme-gates.ko-KR.svg)

→ MANUAL: [파이프라인](MANUAL.ko-KR.md#the-pipeline-from-a-description-to-running-code) ·
[명세는 컴파일되는 C# 코드](MANUAL.ko-KR.md#a-description-is-compiled-c) ·
[Actor, 상태, 분기 규칙](MANUAL.ko-KR.md#actor-state-and-branch-rules-at-a-glance) · [1바이트 규칙](MANUAL.ko-KR.md#the-one-byte-rule)

<a id="one-description-every-language-the-same-bytes"></a>
### 하나의 명세, 모든 언어, 같은 바이트

호스트는 문서 주석에서 자기 언어를 지정하며, 명세 하나가 이 언어 각각으로 호스트의 코드를 만들어 줍니다:

```csharp
/// <see cref="InCS"/>
struct Device : Host { }    // C#으로 생성

/// <see cref="InJAVA"/>
struct Server : Host { }    // Java로 생성

/// <see cref="InTS"/>
struct Browser : Host { }   // TypeScript로 생성
```

그 결과 C# 장치, Java 백엔드, TypeScript 브라우저 클라이언트는 프로토콜 구현 세 개가 아니라 같은 프로토콜 하나를 사용합니다:

- 범위와 한계는 모든 언어에서 같은 생성된 상수(`MIN`, `MAX`, `NULL`, `ZERO`, `STR_LEN_MAX`)가 됩니다.
- Value Pack은 모든 언어에서 같은 바이트를 씁니다.
- 사용자의 문서 주석은 생성된 코드의 문서가 됩니다.

C++, Rust, Go, Swift, C, Dart, Python 호스트에도 마찬가지입니다: `InCPP`, `InRS`, `InGO`, `InSwift`, `InC`, `InDart`, `InPy`.

→ MANUAL: [대상 언어](MANUAL.ko-KR.md#target-languages-of-adhoc) ·
[범위 상수](MANUAL.ko-KR.md#range-constants-in-the-generated-code) ·
[각 언어에서 생성된 Value Pack](MANUAL.ko-KR.md#the-generated-value-pack-in-each-language) ·
[생성된 코드의 문서](MANUAL.ko-KR.md#documentation-in-the-generated-code)

<a id="one-place-to-change-with-a-report-of-its-reach"></a>
### 변경은 한 곳에서, 영향 범위 보고서와 함께

직접 작성하면 프로토콜 변경 하나는 그 프로토콜을 사용하는 각 프로그램의 변경을 뜻합니다: 장치 펌웨어, 백엔드, 브라우저
클라이언트. 또한 빠뜨린 프로그램이 없는지 확인하려고 찾아봐야 합니다. 명세를 쓰면 변경은 수정 한 번입니다.

생성기가 코드를 만들기 전에 `AdHocAgent MyProtocol.cs~` 명령은 명세를 이전 버전(기본적으로 마지막 배포가 저장한 버전)과
비교합니다. 보고서는 수정이 영향을 미치는 각 호스트와 그 이유를 알려 줍니다. 보고서는 사용자에게는 페이지로, 파이프라인에는
JSON으로 나오며, 파이프라인은 이를 보고 동결된 세대에 영향을 미치는 수정을 거부할 수 있습니다.

그다음 처음과 같은 단계를 따릅니다: 코드를 다시 생성하고 사용자 프로젝트에 배포합니다. 스마트 병합이 주입 지점의 사용자
코드를 새 파일로 옮깁니다. 배포가 파일을 덮어쓰기 전에 AdHocAgent는 그 파일의 백업 복사본과 복원 스크립트를 만듭니다.

pack, 호스트, 연결, Actor, 상태의 이름을 바꾸거나 위치를 옮겨도 와이어에서는 아무것도 바뀌지 않습니다. 식별 정보는 이름이
아니라 번호 테이블에 있습니다. 하지만 필드를 추가, 제거하거나 순서를 바꾸면 와이어가 바뀌며, 보고서는 그 변경이 영향을
미치는 호스트를 보여 줍니다.

![프로토콜 변경 하나, 두 가지 방식. 왼쪽, 생성기 없이: 변경은 C# 장치, Java 백엔드, TypeScript 클라이언트를 위한 리포지토리 세 곳에서 직접 하는 수정 세 번이 됩니다. 이 수정 중 하나가 빠져서 빨간색으로 표시되며, 수정이 이전 세대의 장치를 망가뜨립니다. 오른쪽, AdHoc 사용: MyProtocol.cs 수정 한 번. AdHocAgent .cs~가 수정이 영향을 미치는 호스트를 보여 줍니다: Device와 Server는 업데이트해야 하지만, 수정은 Browser나 동결된 DeviceV1에는 영향을 미치지 않습니다. 생성기를 새로 한 번 실행하면 영향을 받는 각 호스트의 코드가 그 호스트의 각 언어로 나옵니다. 배포가 이 코드를 해당 프로젝트에 넣습니다. 그곳에서 스마트 병합이 사용자 코드를 유지하며, 먼저 백업을 만듭니다.](docs/img/readme-one-place-to-change.ko-KR.svg)

→ MANUAL: [.cs~ 영향 보고서](MANUAL.ko-KR.md#the-cs-impact-report) ·
[파이프라인에서 동결된 세대 지키기](MANUAL.ko-KR.md#guarding-a-frozen-generation-in-a-pipeline) ·
[와이어를 바꾸는 것과 바꾸지 않는 것](MANUAL.ko-KR.md#what-changes-the-wire-and-what-does-not) · [스마트 병합](MANUAL.ko-KR.md#smart-merge) ·
[자동 백업](MANUAL.ko-KR.md#automated-backups-and-restoration) ·
[테이블의 식별 정보, pack 안의 위치](MANUAL.ko-KR.md#identity-in-a-table-position-in-a-pack)

<a id="the-description-is-c-and-describes-the-whole-system"></a>
### C#으로 시스템 전체를 기술하는 명세

명세는 .NET 프로젝트 안의 C# 파일이므로, 이미 사용하는 도구가 명세에도 그대로 동작합니다. IDE는 명세를 컴파일하고, 명세 안을
탐색하게 해 주며, 명세 전체에서 항목의 이름을 바꿉니다. 번호가 번호 테이블에 남으므로, 이렇게 이름을 바꿔도 와이어 ID는
유지됩니다. 별도의 schema 언어라면 전용 도구가 필요할 것입니다.

명세는 메시지보다 많은 것을 담습니다:

- pack과 필드,
- 호스트와 그 언어,
- 연결, Actor, 상태, 분기,
- 세션과 전달 보장 구간,
- 스트림, 변환 체인, trim,
- 가상 연결과 다중화기.

어떤 호스트가 어떤 호스트와 어떤 순서로 통신하는지, 소켓이 실패하면 무슨 일이 일어나는지는 설계 문서의 글이 아니라
선언입니다. 설계가 곧 생성기의 입력이므로, 설계가 낡을 수 없습니다. AdHocAgent와 AdHoc 생성기도 이 방식으로 기술하고
생성한 프로토콜로 통신합니다([AdHoc의 구성](#how-adhoc-is-organized)을 참조하세요).

코드 생성은 클라우드 서비스로 실행되며, 개인 휘발성 UUID로 이 서비스에 접근합니다. 명세 검사(`ADHOC_PARSE_ONLY=1`)와
`.cs~` 영향 보고서는 사용자 컴퓨터에서 실행되며, 아무것도 업로드하지 않습니다.

요청 시 같은 생성기를 사용자 네트워크 안에 두는 장치로도 받을 수 있습니다. 그러면 명세와 생성된 코드가 사용자 네트워크를
떠나지 않으므로, 네트워크 밖의 누구도 사용자가 무엇을 생성하는지 보거나 알 수 없습니다. 장치를 요청하려면
[가입](GETTING_STARTED.ko-KR.md#step-2-get-your-personal-volatile-uuid) 때 받는 사용자의 프라이빗 리포지토리에서 issue를 여세요.

→ MANUAL: [명세는 컴파일되는 C# 코드](MANUAL.ko-KR.md#a-description-is-compiled-c) ·
[모델: 프로젝트에서 바이트까지](MANUAL.ko-KR.md#the-model-from-the-project-down-to-the-bytes) ·
[UUID](MANUAL.ko-KR.md#uuid) · [AdHocAgent의 환경 변수](MANUAL.ko-KR.md#environment-variables-of-adhocagent)

<a id="ready-solutions"></a>
## 바로 쓰는 해법

실제 문제에는 여러 기능이 동시에 필요합니다. 아래의 각 해법은 팀이 장치, 백엔드, 앱에서 직접 반복해서 해결하는 문제 하나를
다룹니다. 그리고 그 문제를 선언 몇 개로 해결합니다. 각 해법은 다음을 제공합니다:

- 문제,
- 팀이 보통 직접 만드는 것,
- AdHoc 선언,
- 런타임에 일어나는 일,
- 한계.

지도는 각 해법이 한 시스템의 어디에 들어맞는지 보여 주고, 표는 각 해법이 어떤 기능을 결합하는지 보여 줍니다.

![세 영역으로 나뉜 시스템 하나: 현장과 인터넷, 에지, 사설 네트워크. 주황색 해법 태그 R1~R22가 각 태그가 다루는 호스트와 링크 위에 있습니다. 두 펌웨어 세대(3.x와 동결된 2.x)의 차량과 휴대폰 앱이 Edge 호스트의 포트 443으로 연결을 겁니다. 각 소켓은 연결을 거는 호스트의 바이트, 즉 그 호스트의 mux id로 시작합니다. Edge 안의 다중화기가 이 바이트를 읽고 연결 Telemetry, TelemetryLegacy, Shop을 담습니다(R2, R3, R4, R10, R13, R18). 브라우저 콘솔은 릴레이 허브를 거쳐 백엔드에 닿습니다. 물리 링크 옆의 보라색 파선이 그 가상 연결을 나타냅니다(R6, R7, R14). 같은 운영자 콘솔은 바로 아래에 있는 드론에도 직접 연결을 겁니다. 드론은 실시간 영상을 가진 C# 호스트입니다. 이 링크 하나에서 영상은 위로, 명령은 아래로 갑니다(R19). 센서는 릴레이만 하는 게이트웨이를 거친 다음 허브를 거쳐 백엔드에 닿습니다. 이것은 릴레이 두 개를 거치는 가상 연결입니다(R6, R13). 이 게이트웨이 바로 위에는 C# 또는 Java로 된 현장 컨트롤러가 게이트웨이와 직렬 회선으로 이어져 있습니다. RS-485 회선은 전선 한 쌍이며, 손상된 바이트 뒤에 링크가 복구되도록 프레이밍을 씁니다(R22). 로봇이나 게임 클라이언트는 UDP로 자체 포트를 가진 게임 서버와 통신합니다(R5). 사설 네트워크에서는 백엔드 호스트가 Connects<Node, Node>로 서로 연결됩니다(R16). 이 호스트들은 작업, 구독, 역할로 제한된 대화, 워크플로, 채팅방을 실행합니다. pack 하나를 복사하지 않고 여러 구독자에게 보냅니다(R8, R9, R12, R14, R18, R20). 그 옆에는 읽을 수 없는 바이트를 보관하는 객체 저장소(R1)와 여러 소비자에게 보내는 로그 브로커(R11)가 있습니다. 사용자 데이터 구조에 쓰는 수집 호스트(R15)와 페이로드가 아니라 헤더를 읽는 감사 계층(R17)도 있습니다. 게임 서버의 링크는 사설 네트워크 안의 모니터링 호스트까지도 이어집니다. 이 호스트는 받은 것을 저장하고, 같은 처리 과정에서 관찰자 세 곳에 브로드캐스트합니다(R21). 범례: 실선은 TCP 또는 WebSocket 연결이고, 점선은 UDP입니다. 보라색 파선은 릴레이를 거치는 가상 연결이고, 이중선은 직렬 회선(UART 또는 RS-485)입니다. 주황색 태그는 해법이고, 노란색 사각형은 연결을 거는 호스트의 바이트입니다.](docs/img/readme-recipes-map.ko-KR.svg)

| 해법 | 결합하는 기능 | 쓰이는 곳 |
|:--|:--|:--|
| [R1. 읽을 수 없는 바이트를 보관하는 객체 스토리지](#r1-object-storage-that-keeps-bytes-it-cannot-read) | 같은 청크 스트림<br>필드마다 trim: 객체 전체나 일부를 그대로 보관, `Zstd`로 압축, 또는 압축하고 자체 암호화 알고리즘으로 암호화<br>플로 | 블랙박스 기록 장치, 아카이브, 메시지와 첨부 파일 저장소, 녹화된 미디어 |
| [R2. 버전 필드 없는 버전 관리](#r2-versioning-without-version-fields) | 호스트로서의 세대, 다중화, CI의 `.cs~` 영향 보고서 | 현장의 펌웨어, 앱 버전, 서버 세대 |
| [R3. 여러 서비스를 위한 공개 포트 하나](#r3-one-public-port-for-many-services) | 다중화, 릴레이를 거치는 연결, 암호화된 전송 계층 | 에지 서버, 웹과 모바일 클라이언트, 관리 도구 |
| [R4. 주문이나 이벤트를 절대 잃지 않는 클라이언트](#r4-a-client-that-never-loses-an-order-or-an-event) | 세션(`[Resumable]`), 전달 보장, 신원과 되찾기 | 휴대폰, 셀룰러 추적기, 현장 서비스 앱 |
| [R5. 중요한 곳에는 전달 보장, 재연결 후에도 최신](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) | `[UDP<…>]`, 전달 보장, pack별 체인, Value Pack | 멀티플레이어 게임, 무선 링크의 로봇과 드론 |
| [R6. schema 업데이트가 필요 없는 게이트웨이](#r6-a-gateway-that-never-needs-a-schema-update) | 가상 연결, 생성된 Relay, 종단 간 체인 | IoT 게이트웨이, NAT 브로커, 비공개 호스트에 닿는 브라우저와 도구 |
| [R7. 브라우저의 실시간 대시보드와 콘솔](#r7-live-dashboards-and-consoles-in-the-browser) | 함수 그룹 Actor, 양방향 RPC, 상태 저장 Actor, WebSocket 위의 TypeScript | 운영자 콘솔, 관리 UI, 모니터링 |
| [R8. 진행 상황, 취소, 기한이 있는 장기 실행 작업](#r8-long-running-jobs-with-progress-cancel-and-deadlines) | 상태 저장 Actor, `MaxActiveInstances`, 상태, `[Deadline]` | 내보내기, 빌드, 일괄 처리 |
| [R9. 임대가 있는 팬아웃 구독](#r9-fan-out-subscriptions-with-leases) | `[Grouped]` Actor, `[Idle]` 임대, 연결과 터널에 걸친 그룹 | 시장 데이터, 장비군 전체의 구성과 경보 |
| [R10. 크기 제한 없는 파일, 미디어, OTA 업데이트, 이어받기 가능](#r10-files-media-and-ota-updates-of-any-size-resumable) | `Stream`과 `File` 필드, `[S(N)]` 상한, 방향마다 버퍼 하나, 전달 보장 | 첨부 파일, 펌웨어 업데이트, 아카이브 |
| [R11. 한 번 압축하여 팬아웃하는 로그 브로커](#r11-a-log-broker-that-compresses-once-and-fans-out) | 체인의 선택한 깊이에서의 trim, `[Zstd]`, `[ChaCha20]` | 이벤트 로그, 분석 파이프라인 |
| [R12. 최소 지식 호스트](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) | 이름 필터와 태그 필터가 있는 Pack Set, 상태별 분기, trim | 다중 역할 시스템, 파트너 통합 |
| [R13. 바이트마다 드는 무선 점유 시간](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) | `[MinMax]`, varint, 시간 타입, Value Pack, 사용자 지정 특성 | 셀룰러, 위성, 저전력 무선을 통한 텔레메트리 |
| [R14. 프로토콜이 강제하는 워크플로](#r14-protocol-enforced-workflows-no-command-out-of-order) | 상태와 분기, 주도하는 쪽, `[Deadline]`, `[Idle]` | 로봇, 밸브, 운영자 콘솔 |
| [R15. 사용자 데이터 구조로 바로 수집](#r15-ingest-straight-into-your-own-data-structures) | 추상(`-`) pack, 방향마다 버퍼 하나, 간결한 인코딩 | 데이터 획득, 큰 페이로드를 다루는 소형 게이트웨이 |
| [R16. 같은 포트의 내부 클러스터 프로토콜과 서버 메시](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) | `Connects<Node, Node>`, 다중화, 연결 시간 제한 | 브로커, 채팅 서버와 게임 서버 메시 |
| [R17. 메타데이터로 라우팅하고 페이로드를 보지 않는 중간 계층](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) | pack 헤더(`HeaderFor`), trim, 시간 타입 | 감사 추적, 트레이싱 |
| [R18. 채팅과 협업](#r18-chat-and-collaboration-rooms-presence-turn-taking) | `[Grouped]` 방 Actor, `[Idle]` 접속 상태, 교대 상태 | 채팅, 공동 편집, 봇 |
| [R19. 긴급 명령에 멈추는 실시간 영상과 음성](#r19-live-video-and-audio-that-stop-for-an-urgent-command) | 세그먼트로 쓰는 명명된 `Stream` pack, 중단 가능한 프레이밍, 한 번에 pack 하나를 보내는 송신기, 서로 독립된 방향 | 영상을 스트리밍하는 드론과 로봇, 인터콤, 현장 카메라 |
| [R20. pack 하나, 여러 수신자, 복사 없음](#r20-one-pack-many-recipients-no-copies) | `send`는 큐에 참조를 넣고, 각 연결은 자기 커서로 같은 객체를 직렬화합니다 | 모든 구독자를 위한 이벤트, 장비군 설정, 게임 틱 |
| [R21. 한 번의 처리로 수신, 저장, 브로드캐스트](#r21-receive-store-and-broadcast-in-one-pass) | 구현이 없는 pack, `Receiver.BytesCopy`, `Transmitter.Broadcaster`, 들어오는 쪽의 전달 보장 구간 | 모니터링 백엔드, 시장 데이터 허브, 데이터를 저장하는 채팅 서버 |
| [R22. 손상된 바이트 뒤에 복구되는 직렬 링크](#r22-serial-links-that-recover-after-a-damaged-byte) | `Receiver.Framing`과 `Transmitter.Framing`: pack마다 프레임 하나, CRC-32C, 다음 표시에서 재동기화 | UART와 RS-485 링크, 무선 모뎀 |
| [R23. 역할과 권한: 한 호스트에서 누가 무엇을 쓸 수 있는가](#r23-roles-and-rights-who-may-use-what-on-one-host) | `[Role]` 열거형, pack, Actor, RPC에 붙는 `[Can<…>]` 및 `[Role(…)]`, 확장 명세의 `[Modify<…>]`, 주입 지점 | 직원 콘솔, 관리 도구, 한 클라이언트 앱의 등급 |
| [R24. Cloudflare를 거쳐서도, 직접도 닿는 서버 하나](#r24-one-server-reached-through-cloudflare-and-directly) | 주소에 따른 `chooseChain`, 서버의 TLS 1.3, 그 안의 Noise | 포트 하나에서 CDN을 거치는 웹 클라이언트와 바로 들어오는 사용자 호스트 |

<a id="r1-object-storage-that-keeps-bytes-it-cannot-read"></a>
### R1. 읽을 수 없는 바이트를 보관하는 객체 스토리지

*적용 분야: 아카이브에 보관하는 차량 운행 로그 · 미디어 저장소의 채팅 메시지와 첨부 파일 · 모니터링 백엔드의 텔레메트리
샘플 · 녹화된 동영상 · 데이터베이스 열에 보관하는 모든 객체.*

**문제.** 생산자와 소비자 사이의 저장소는 객체를 나중을 위해 보관합니다. 일반적인 방법은 두 가지이며, 각각 문제가 있습니다:

- 저장소가 각 객체 타입을 이해합니다. 이 경우 schema가 바뀔 때마다 저장소를 다시 빌드해야 하고, 저장소는 복호화해야 하므로
  키를 보유합니다.
- 저장소가 프로토콜 밖에서 직접 직렬화, 압축, 암호화한 blob을 받습니다.

**직접 만들 때.**

- 길이, 타입, 버전을 담은 봉투,
- 애플리케이션 수준의 압축과 암호화, 그리고 각각 키를 나눠 주는 고유한 방식,
- 파싱하는 저장소, 또는 아무도 검사할 수 없는 blob을 가진 저장소,
- 그리고 소비자 쪽에서 언어마다 이 모든 과정을 거꾸로 수행하는 처리.

**AdHoc: 저장소는 자신이 읽지 않는 스트림을 보관합니다.** 이 스트림은 AdHoc의 다른 모든 곳에 있는 스트림과 같습니다. 필드의
**trim**은 한 구간의 생성된 코드에 선택한 지점에서 멈추라고 알립니다. 그 지점에서 생성된 코드는 페이로드를 원시 바이트로
넘겨줍니다. 프레이밍은 모든 `Stream`과 같습니다: `[len][data] … [0]`.

저장소의 코드는 이 바이트를 도착하는 대로 사용자의 데이터 싱크에 넣습니다. 나중에 저장소는 소켓이 송신할 준비가 되면 사용자의
데이터 소스에서 이 바이트를 꺼냅니다. 이 방식은 크기와 상관없이 모든 blob에 대해 일정한 메모리로 동작합니다.
[R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command)에서는 동영상이, [R10](#r10-files-media-and-ota-updates-of-any-size-resumable)에서는 파일이 같은 방식으로 이동합니다.

저장된 각 객체는 두 가지 선택으로 정해집니다: 객체의 어느 부분이 blob인가, 그리고 저장소가 blob을 어떤 형태로 보관하는가.

| | **그대로** 보관 | **압축하여** 보관 | **압축하고 암호화하여** 보관 |
|:--|:--|:--|:--|
| **객체 전체가 하나의 blob** | `[Stream<In, Out>] Body doc;` | `[Zstd, Stream<In, Out>] Body doc;` | `[Zstd, AesCtr, Stream<In, Out>] Body doc;` |
| **객체의 일부가 blob**(저장소는 다른 필드를 읽음) | 객체의 일부 필드에 같은 trim | 같음 | 같음 |

trim된 각 필드에는 고유한 체인이 있으므로, 객체 하나가 세 가지 형태를 모두 함께 가질 수 있습니다. 저장소는 여전히 객체의 일반
필드를 읽고, 이 필드로 인덱싱과 필터링을 합니다:

```csharp
public class AesCtrAttribute : StreamCipherStageAttribute {    // 사용자 고유의 암호화 단계
    public AesCtrAttribute() { }
    public AesCtrAttribute(Binary[,] key, Binary[,] iv) { }     // 런타임에 생산자와 소비자가 주입합니다
}

interface FromProducer : IfSendingFrom<Producer, ProducerToStore> { }   // 저장소로 들어가는 구간
interface FromStore    : IfSendingFrom<Store,    StoreToConsumer> { }   // 저장소에서 나가는 구간

public class Body      { [D(+4096)] string title; [D(1_000_000)] Binary[,] text; }
public class Thumbnail { [D(200_000)] Binary[,] png; }
public class Secret    { [D(+256)] string iban; [D(+256)] string passport; }

// 객체 전체를 하나의 blob으로 보관합니다(세 가지 형태 각각)
public class PutPlain      { ulong object_id; [Stream<FromProducer, FromStore>]               Body doc; }
public class PutCompressed { ulong object_id; [Zstd, Stream<FromProducer, FromStore>]         Body doc; }
public class PutSealed     { ulong object_id; [Zstd, AesCtr, Stream<FromProducer, FromStore>] Body doc; }

// 일부는 저장소가 읽는 필드로, 일부는 blob으로 보관하는 객체
public class Record
{
    ulong           object_id;                                           // 저장소는 이 필드를 읽고:
    long            created;                                             // 이 필드로 인덱싱과 필터링을 합니다
    [D(+64)] string owner;
    [Stream<FromProducer, FromStore>]               Thumbnail thumbnail; // 그대로 보관하는 blob
    [Zstd, Stream<FromProducer, FromStore>]         Body      body;      // 압축된 blob
    [Zstd, AesCtr, Stream<FromProducer, FromStore>] Secret    secret;    // 압축되고 암호화된 blob
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![세 호스트가 한 줄로 있습니다: Producer, Store(원통), Consumer. Producer와 Consumer는 각각 타입이 있는 Document 카드와 사용자 정의 AesCtr 단계의 키를 가집니다. Store는 object_id로 인덱싱된 바이트 벽돌 더미와 X 표시가 있는 칩 세 개를 가집니다: schema 없음, 키 없음, 단계를 실행하지 않음. 와이어 레인 두 개가 빗금 친 같은 봉인된 청크를 청크 프레이밍으로 운반합니다: Producer에서 Store로 가는 Put, Store에서 Consumer로 가는 Found. 저장소 위에는 빗금 친 두 견본 사이에 등호가 있고, 이렇게 적혀 있습니다: 바이트 단위로 동일, 저장한 것이 그대로 재생됩니다. 저장소 옆: 데이터 싱크, 바이트는 도착할 때 들어가며 저장소는 전체 페이로드를 보유하지 않습니다. 데이터 소스: 바이트는 소켓이 준비되면 나가며, 디코딩도 새 인코딩도 없습니다. 각 호스트 아래에는 그 호스트의 체인이 있습니다. Producer는 전체 체인을 실행합니다: Document, Zstd, AesCtr, 와이어. Store의 체인은 절단 지점까지 회색입니다. 절단 지점은 와이어 바로 앞에 있는데, Store는 자신의 구간에서 아무것도 실행하지 않기 때문입니다. Consumer는 반대 체인을 와이어에서 타입이 있는 Document까지 거꾸로 실행합니다. 하단: Document에 새 필드가 생겨도 저장소를 다시 빌드하지 않습니다. 저장된 바이트는 절단 지점 왼쪽의 단계에 묶인 상태로 남습니다.](docs/img/readme-object-store.ko-KR.svg)


AdHocAgent는 자신이 이해한 대로 각 체인을 보여 줍니다. `Record.secret`의 경우:
`leaf -> Zstd -> AesCtr -> |cut ToStream(Producer@ProducerToStore) FromStream(Store@StoreToConsumer)| -> wire`.

![AdHoc 저장소가 보관하는 것을 격자로 나타낸 그림. 열 세 개: 그대로([Stream<In, Out>]), 압축([Zstd, Stream<In, Out>]), 압축과 암호화([Zstd, AesCtr, Stream<In, Out>]). 1행, 객체 전체가 하나의 blob: 타입이 있는 object_id 옆에 doc blob이 있습니다. blob은 그대로일 때 넓고 줄무늬이며, 압축되면 더 좁고 노란색이며, 봉인되면 똑같이 좁고 빗금이 있으며 잠겨 있습니다. 2행, 객체의 일부가 blob: Record 하나가 열을 가로지릅니다. Record에는 타입이 있는 object_id, created, owner가 있으며, 저장소는 이 필드를 읽고 인덱싱과 필터링에 사용합니다. 그다음에 그대로 보관하는 thumbnail, 압축하여 보관하는 body, 압축하고 암호화하여 보관하는 secret이 있습니다: 객체 하나, 형태 세 가지. 열 아래: 저장된 blob을 디코딩할 수 있는 쪽. 첫째 열에서는 schema를 가진 모든 호스트. 둘째 열에서는 schema와 압축 해제기를 가진 호스트. 셋째 열에서는 키를 보유한 생산자와 소비자만: 저장소는 blob을 읽을 수 없습니다. 하단의 띠: 같은 스트림. 각 blob은 청크(len data len data와 0 종료 표시)로 사용자의 데이터 싱크에 들어가고 사용자의 데이터 소스에서 나옵니다. 어떤 크기의 blob이든 일정한 메모리를 사용하며, 받은 것과 재생하는 것은 바이트 단위로 같습니다. 모든 열에서 저장소는 단계를 실행하지 않고 키를 보유하지 않습니다.](docs/img/readme-object-store-forms.ko-KR.svg)

런타임에서:

- 생산자는 타입이 있는 객체를 직렬화합니다. trim된 각 필드는 고유한 체인을 실행합니다: 아무것도 없음, `Zstd`, 또는 `Zstd` 다음에
  사용자의 암호화 알고리즘.
- 절단 지점은 각 체인의 와이어 쪽 끝에 있으므로, 세 형태 모두에서 저장소는 단계를 실행하지 않고 키를 보유하지 않습니다. 저장소는
  각 blob을 와이어에서 온 바이트 그대로 받고, 나중에 정확히 이 바이트를 재생합니다. 저장소가 받는 것은 보내는 것과 바이트 단위로
  같습니다.
- 소비자는 반대 체인을 실행하고, 생산자가 보낸 `Record`와 정확히 같은 것을 가집니다. `Thumbnail`은 변경 없이 도착하고, `Body`는
  압축이 해제되며, `Secret`은 복호화된 다음 압축이 해제됩니다.
- 저장소는 blob 타입의 코드를 받지 않으며, 자신이 읽는 필드만 필요합니다. `Body`, `Thumbnail`, `Secret`에 새 필드가 생겨도
  저장소를 변경하거나 다시 빌드하지 않습니다.
- AdHoc 자체도 이렇게 동작합니다: 생성기는 AdHocAgent가 업로드하는 명세 아카이브를 와이어에서 온 그대로 저장합니다. 텔레메트리
  저장소도 같은 방식으로 동작합니다. 이 저장소는 샘플을 바이트로 보관하고 `[FromStream<…>]` 특성으로 보냅니다.

**형태 비교.**

| 저장소가 보관하는 형태 | 저장 시 크기 | 저장된 blob을 디코딩할 수 있는 쪽 | 저장소가 실행하고 보유하는 것 |
|:--|:--|:--|:--|
| 그대로 | 직렬화된 객체 | 그 schema를 가진 모든 호스트 | 없음 |
| 압축 | 더 작음: 생산자가 한 번 압축 | schema와 압축 해제기를 가진 호스트 | 없음 |
| 압축과 암호화 | 압축된 크기, 봉인됨 | 생산자와 소비자만(키를 보유) | 없음, 키 없음 |

절단 지점을 옮길 수도 있습니다. 절단 지점을 체인 중간에 두면, 저장소는 압축된 바이트를 보관할 수 있고 링크 자체는 암호화된 상태로
남습니다. 예를 들어 `[Zstd, Stream<In, Out>, ChaCha20]` 체인을 쓰면, 바이트는 와이어에서 연결의 키로 암호화되고 저장 시에는 압축된
상태로 보관됩니다. 이 경우 저장소는 절단 지점 오른쪽 단계의 반대 과정을 실행합니다. 절단 지점이 어디에 있든 저장소에는 blob의
schema가 필요하지 않습니다.

**동작하는 이유.**

- 저장소는 자신이 읽는 필드에만 의존하며, blob의 schema에는 절대 의존하지 않습니다.
- 저장소를 거치는 경로에는 디코딩도, 새 인코딩도, 새 압축도 없습니다. 저장소의 메모리는 blob 전체를 보유하지 않습니다.
- 사용자의 암호화 알고리즘을 쓰면 저장소는 자신이 보관하는 것을 읽을 수 없습니다. 생산자와 소비자만 키를 보유합니다.
- 객체 전체 또는 일부, 그대로, 압축, 봉인: 각각은 필드에 쓰는 선언이며, 다른 저장소가 아닙니다.

**한계.**

- trim은 pack 타입 필드, `Stream` 필드, 명명된 `Stream` pack, 단일 `string`에 둘 수 있습니다. 원시 타입이나 컬렉션에는 둘 수
  없으므로, 그런 데이터는 pack에 넣고 그 pack을 trim하세요.
- 저장된 바이트는 절단 지점 왼쪽의 단계와 페이로드의 레이아웃에 묶여 있습니다. 따라서 저장 체인에
  [플로](MANUAL.ko-KR.md#flows---a-chain-declared-once)로 이름을 한 번 붙이고, 이 플로와 아카이브된 pack을 동결 상태로 유지하세요.
  새 형식에는 새 플로와 새 pack을 그 옆에 선언하세요.
- 키스트림 암호화 알고리즘은 내용을 숨기지만 인증하지 않습니다. 무결성을 위해서는 바이트를 인증하는 사용자 고유의 단계(MAC)를
  추가하세요.
- 기본 제공 `[ChaCha20]` 특성은 재생되는 절단 지점의 오른쪽에 두세요. 이 특성은 연결 하나의 세션 키로 바이트를 봉인하므로,
  페이로드를 읽으면 안 되는 저장소는 사용자 고유의 암호화 알고리즘을 사용합니다.
  - ✗ `[ChaCha20, Stream<In, Out>]`: 저장된 바이트가 소비자의 연결에 없는 키로 봉인됩니다.
  - ✓ `[Zstd, AesCtr, Stream<In, Out>]` 또는 `[Zstd, Stream<In, Out>, ChaCha20]`.

→ MANUAL: [Trim](MANUAL.ko-KR.md#trims) · [저장된 페이로드에 trim이 필요한 이유](MANUAL.ko-KR.md#why-a-stored-payload-needs-a-trim) ·
[세 가지 trim과 각각이 보유하는 것](MANUAL.ko-KR.md#the-three-trims-and-who-holds-what) ·
[필드 또는 pack에 trim 쓰기](MANUAL.ko-KR.md#writing-a-trim-on-a-field-or-on-a-pack) ·
[선택한 깊이에서 체인 자르기](MANUAL.ko-KR.md#cutting-a-chain-at-a-chosen-depth) ·
[깊이가 정하는 저장소의 실행 범위](MANUAL.ko-KR.md#the-depth-decides-what-the-store-must-run) ·
[trim을 사용한 저장 후 재생](MANUAL.ko-KR.md#store-and-replay-with-trims) · [명명된 Stream pack의 trim](MANUAL.ko-KR.md#trims-on-named-stream-packs) ·
[Stream 프레이밍](MANUAL.ko-KR.md#stream-framing---chunked-and-interruptible) · [사용자 정의 변환 단계](MANUAL.ko-KR.md#custom-transform-stages) ·
[플로](MANUAL.ko-KR.md#flows---a-chain-declared-once)

</details>

<a id="r2-versioning-without-version-fields"></a>
### R2. 버전 필드 없는 버전 관리

*적용 분야: 현장에서 쓰이는 펌웨어 세대 · 사용자가 업데이트하지 않는 앱 버전 · 이전 세대 옆의 새 백엔드 세대.*

**문제.** 오래된 펌웨어와 오래된 앱은 수년 동안 사용되므로, 각 메시지는 버전을 담고 각 처리기에는 버전별 분기가 있습니다. 필드
제거는 위험하므로 아무도 필드를 제거하지 않습니다. 새 서버 버전은 새 포트와 마이그레이션을 위한 시간 창을 의미합니다.

**직접 만들 때.**

- 각 메시지의 버전 필드와 각 처리기의 `switch (version)`,
- 영원히 “호환성을 위한 선택 사항”으로 남는 필드,
- 버전이 붙은 포트나 경로, 그리고 밸런서 규칙,
- 호환성 테스트 매트릭스.

**AdHoc.** 업데이트할 수 없는 배포된 세대는 **수정하지 마세요**. 새 세대는 자체 연결을 가진 **새 호스트**이며, 이 호스트는 이전
세대 옆에 선언합니다. 다중화기는 두 세대를 하나의 포트 뒤에 둡니다:

```csharp
class PositionV2 { float lat; float lon; }                // 펌웨어 2.x 빌드의 기준
class Position   { double lat; double lon; float speed; }

/// <see cref="InJAVA"/>
struct Fleet : Host { }                                    // 백엔드
/// <see cref="InCS"/>
struct VehicleLegacy : Host { }                            // 펌웨어 2.x, 아직 현장에서 사용 중
/// <see cref="InCS"/>
struct Vehicle : Host { }                                  // 펌웨어 3.x

interface TelemetryLegacy : Connects<VehicleLegacy, Fleet> { [l____________<PositionV2>] struct Start { } }   // 동결됨
interface Telemetry       : Connects<Vehicle, Fleet>       { [l____________<Position>]   struct Start { } }   // 자유롭게 변경 가능

interface FleetPort : Multiplex<(Telemetry, TelemetryLegacy)> { }   // 두 세대, 포트 하나
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

런타임에서:

- 포트의 각 소켓은 1바이트로 시작합니다: 연결을 거는 호스트의 mux id. 첫 pack이 도착하기 전에, 생성된 `FleetPort.apply(id)`
  메서드가 소켓을 해당 세대의 연결에 넘깁니다. 이 바이트 다음에는 어떤 pack에도 아무것도 추가되지 않습니다.
- 이전 장치는 자신이 빌드된 기준인 pack과 상태 머신을 유지하고, 새 장치는 `Telemetry`의 모든 변경을 받습니다. 처리기는 자신이
  어느 버전과 통신하는지 묻지 않습니다.
- CI는 이전 세대를 동결 상태로 유지합니다. `AdHocAgent ./FleetProtocol.cs~` 명령은 수정이 영향을 미치는 호스트를 보여 주고,
  결과를 보고서 페이지에 `adhoc-impact` JSON으로 넣습니다. 이 JSON을 `impact.json` 파일로 추출한 다음에는, 동결된 호스트가 목록에
  있을 때 다음 한 줄이 빌드를 실패시킵니다:

  ```shell
  jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json || exit 1
  ```

- 서버도 같은 방식으로 세대를 가집니다: 자체 다중화기를 가진 `FleetV2`. 생성된 두 다중화기는 같은 포트 뒤에서 하나의 함수로
  합쳐집니다.

![세 시기로 된 타임라인이며, 시기 사이에 점선이 있습니다. 1시기: 2.x 장치(호스트 Vehicle)가 Fleet의 443 포트로 연결을 겁니다. 거기서 회전 스위치로 표시된 다중화기 FleetPort.apply(id)가 장치를 Telemetry 연결에 넘깁니다. Console이 이 포트를 공유하므로, 포트는 첫날부터 다중화됩니다. 각 장치는 첫 바이트, 즉 연결을 거는 호스트의 mux id로 소켓을 시작합니다. 2시기: 2.x 장치는 이제 VehicleLegacy입니다(IDE에서 이름 변경, 같은 바이트). 이 장치에는 자물쇠가 있습니다: 동결됨, 수정하지 않음. 그 옆에는 자유로운 3.x Vehicle 장치가 있습니다. 둘 다 같은 포트로 연결을 겁니다. Fleet 안에서 첫 바이트는 각 소켓을 PositionV2를 쓰는 TelemetryLegacy 또는 Position을 쓰는 Telemetry로 보냅니다. 아래에서는 CI 게이트가 AdHocAgent FleetProtocol.cs~를 실행하고 adhoc-impact JSON을 읽습니다. VehicleLegacy가 update 또는 removed에 있으면 게이트가 실패합니다. 3시기: 3.x Vehicle이 동결된 세대가 됩니다. 4.x 장치(새 호스트 VehicleV4)는 새 연결 TelemetryV4로 들어옵니다. 2.x 열은 흐려집니다: 퇴역, 2.x 장치는 몇 대만 남았습니다. VehicleLegacy와 TelemetryLegacy는 포트에 남으므로, 그 바이트는 새 호스트에게 주어지지 않습니다. 포트에서 TelemetryLegacy는 흐리게 표시되고, CI는 이제 Vehicle을 지킵니다. 하단을 가로지르는 리본: 어떤 pack에도 버전 필드가 없고, 어떤 처리기에도 버전에 대한 switch가 없습니다. 소켓마다 1바이트, pack마다는 절대 없음.](docs/img/readme-generations-timeline.ko-KR.svg)

**동작하는 이유.**

- 와이어에는 버전 필드가 없고 코드에는 버전 분기가 없습니다. 첫 바이트가 소켓마다 한 번 답을 줍니다.
- 이전 방언은 동결됩니다. 새 방언은 pack을 제거하고, 상태 이름을 바꾸고, 타입을 변경할 수 있습니다.
- 세대를 퇴역시키려면 그 세대의 호스트, 연결, pack을 번호 테이블의 해당 줄과 함께 삭제하세요. 이 호스트의 장치가 더 이상
  연결을 걸 수 없을 때 이렇게 하세요. 다른 호스트의 바이트는 바뀌지 않습니다.
- 변경할 때마다 자동 검사가 어떤 수정도 동결된 세대를 바꾸지 않았는지 확인합니다.
- 클라이언트와 서버의 모든 세대가 리스너 하나, 인증서 하나, NAT 구멍 하나를 공유합니다.

**한계.**

- 이 방법은 알려진 장치 집단에 적합합니다: 사용자가 출하했고 퇴역 날짜를 사용자가 정하는 장치. 세대 수에 제한이 없는 개방형
  생태계에는 적합하지 않습니다.
- “동결”은 정확히 동결을 의미합니다. pack에는 필드 태그가 없으므로, 어디에든 추가된 필드, 더 넓은 타입, 다른 필드 순서는 다른
  pack을 만듭니다.
- 바이트는 명세의 번호 테이블에 보관되는 그 호스트의 mux id입니다. 호스트를 추가하거나 삭제해도 다른 호스트의 바이트는
  그대로입니다. 하지만 삭제된 호스트의 바이트는 비게 되고, 다중화기에 연결을 걸기 시작하는 새 호스트가 그것을 받을 수 있습니다.
  현장의 장치는 빌드될 때의 바이트를 계속 보냅니다. 이 호스트의 장치가 연결을 걸 수 있는 동안에는 퇴역한 호스트와 그 연결을
  다중화기에 유지하세요.
- AdHocAgent는 다중화기에 연결을 걸면서 mux id가 없는 호스트에게만 mux id를 주며, mux id를 해제하는 일은 절대 없습니다. 서로를
  보지 못하는 한 명세의 두 갈래는 두 호스트에 같은 바이트를 줄 수 있습니다. 이런 충돌과 더 이상 쓰이지 않는 바이트는 사용자가
  해결합니다([호스트의 mux id](MANUAL.ko-KR.md#the-mux-id-of-a-host)).
- 다중화기에는 연결이 두 개 이상 있어야 합니다. 퇴역 후 연결이 하나만 남으면, 퇴역한 연결을 튜플에 유지하세요.

→ MANUAL: [프로토콜의 발전](MANUAL.ko-KR.md#evolving-a-protocol) ·
[새 세대는 새 호스트](MANUAL.ko-KR.md#a-new-generation-is-a-new-host) ·
[와이어를 바꾸는 것과 바꾸지 않는 것](MANUAL.ko-KR.md#what-changes-the-wire-and-what-does-not) ·
[별도 세대가 맞는 경우](MANUAL.ko-KR.md#when-separate-generations-fit) ·
[포트 하나 뒤의 여러 세대](MANUAL.ko-KR.md#several-kinds-of-peer-several-generations-behind-one-port) ·
[한 포트 뒤의 서버 세대](MANUAL.ko-KR.md#server-generations-behind-one-port) ·
[파이프라인에서 동결된 세대 지키기](MANUAL.ko-KR.md#guarding-a-frozen-generation-in-a-pipeline)

</details>

<a id="r3-one-public-port-for-many-services"></a>
### R3. 여러 서비스를 위한 공개 포트 하나

*적용 분야: 브라우저, 모바일 앱, 관리 도구 앞의 에지 서버 · 절대 인터넷에 노출되면 안 되는 백엔드.*

**문제.** 각 서비스에는 고유한 포트, 방화벽 규칙, 인증서가 필요합니다. 모바일 클라이언트는 노출되면 안 되는 백엔드에 도달해야
합니다. 이 때문에 백엔드 앞의 프록시가 모든 데이터를 디코딩하고 다시 인코딩합니다.

**직접 만들 때.**

- 서비스마다 포트 하나, 또는 라우팅을 위해 각 요청을 검사하는 프록시,
- 클라이언트의 프로토콜을 종료하고 각 호출을 다시 수행하는 게이트웨이,
- 엔드포인트마다 인증서와 방화벽 규칙.

**AdHoc.** 다중화기에 포트를 공유하는 연결을 나열하세요. 이 목록에는 에지 호스트가 포함되지 않는 연결도 넣을 수 있습니다:

```csharp
// 호스트의 언어 마커는 생략
struct Browser : Host { }  struct Admin : Host { }  struct Mobile : Host { }
struct Edge    : Host { }   // 공개 포트를 소유합니다
struct Backend : Host { }   // Edge에서만 도달할 수 있습니다

interface Console     : Connects<Browser, Edge>    { /* 상태와 분기 */ }
interface AdminLink   : Connects<Admin,   Edge>    { /* ... */ }
interface EdgeBackend : Connects<Edge,    Backend> { /* ... */ }   // 운반 연결
interface Query       : Connects<Mobile,  Backend> { /* ... */ }   // Edge는 이 연결의 당사자가 아닙니다

interface EdgePort : Multiplex<(Console, AdminLink, Query)> { }
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

런타임에서:

- 각 소켓의 첫 바이트는 연결을 거는 호스트를 나타냅니다. Browser와 Admin은 Edge가 직접 처리하는 연결로 갑니다.
- Mobile도 같은 포트로 연결을 걸지만, `Query`는 Mobile과 Backend를 연결합니다. Edge는 `Query`의 바이트를 `EdgeBackend` 위의
  터널로 운반하며, 이 바이트를 디코딩하지 않습니다. Backend는 절대 노출되지 않으며, Mobile과 Backend 사이에는 직접 링크가 필요
  없습니다.
- 연결에 `[Noise]` 특성이 있으면, 이 타입의 모든 런타임 연결이 암호화됩니다: 먼저 Noise 핸드셰이크, 그다음 ChaCha20-Poly1305
  레코드. 첫 바이트는 암호화되지 않습니다: 핸드셰이크 전에 갑니다.
- 배포할 때 공유 포트 하나 또는 연결마다 포트 하나를 선택하며, 같은 생성된 코드가 두 구성을 모두 처리합니다. 예를 들어 혼합
  구성에서는 관리 연결을 LAN에서만 도달할 수 있는 포트에 둘 수 있습니다.

![두 패널. 왼쪽(흐리게): 서비스마다 포트 하나. Browser와 Admin은 Edge의 두 포트로 연결을 걸고, Mobile은 Backend의 포트로 연결을 겁니다. 포트 세 개, 인증서 배지 세 개, 방화벽 태그 세 개가 있습니다. Backend는 빨간 경고 삼각형 아래에서 인터넷에 노출되어 있습니다. 오른쪽: 포트 하나. Browser, Admin, Mobile은 각각 Edge의 단일 포트 443으로 연결을 겁니다. 각 화살표 끝에는 그 첫 바이트를 나타내는 작은 노란 사각형이 있습니다: Browser의 바이트, Admin의 바이트, Mobile의 바이트. 포트에 자물쇠가 있습니다. 메모: Edge의 X25519 키, Noise NK 핸드셰이크, 그다음 각 연결의 ChaCha20-Poly1305 레코드, 그리고 첫 바이트는 핸드셰이크 전에 가며 암호화되지 않습니다. Edge 안에서는 회전 스위치로 표시된 다중화기 EdgePort.apply(id)가 Browser와 Admin을 Edge가 직접 처리하는 Console 연결과 AdminLink 연결에 넘깁니다. Mobile의 연결인 Query는 보라색 점선 터널로 이어져 물리 구간 EdgeBackend를 따라 Backend까지 갑니다. Backend는 사설 네트워크라는 레이블이 붙은 벽 뒤에 있으며, 노출되지 않습니다. Edge는 Query를 디코딩하지 않습니다. 하단: 리스너 하나, 주소 하나, 인증서 하나, NAT 구멍 하나. 공유 포트와 별도 포트는 배포할 때 선택하며, 생성된 코드는 같습니다.](docs/img/readme-edge-port.ko-KR.svg)

**동작하는 이유.**

- 리스너 하나, 공개할 주소 하나, 갱신할 인증서 하나, NAT에 뚫을 구멍 하나.
- 백엔드는 사설로 남습니다. 에지는 `Query`를 릴레이하며, 다시 구현하지 않습니다.
- 연결을 거는 주소만 공유하는 피어는 각자의 연결, pack, 상태 머신을 유지합니다.
- pack에는 아무것도 추가되지 않습니다: 바이트는 소켓마다 한 번만 보냅니다.

**한계.**

- 릴레이되는 연결에는 운반 연결이 정확히 하나 필요합니다: 포트의 호스트와 릴레이되는 연결의 한 호스트 사이의 물리 연결. 운반
  연결이 없거나 두 개이면, AdHocAgent는 멈추고 무엇을 바꿔야 하는지 알려 줍니다.
- 다중화 포트는 TCP 또는 WebSocket입니다. 목록에는 `[UDP]` 연결이나 가상 연결을 넣을 수 없습니다.
- 양쪽은 포트가 다중화된다는 데 합의해야 합니다.
- 풀링된 연결 객체는 호출자를 차례로 처리하므로, 사용자 고유의 필드는 그 객체의 `Connection Release` region에서, 그리고 연결을
  닫을 때 지우세요.

→ MANUAL: [다중화](MANUAL.ko-KR.md#multiplexing) · [다중화기 선언](MANUAL.ko-KR.md#declaring-a-multiplexer) ·
[다중화된 소켓의 첫 바이트](MANUAL.ko-KR.md#the-first-byte-of-a-multiplexed-socket) ·
[한 번 선언하고 배포할 때 선택](MANUAL.ko-KR.md#declared-once-chosen-at-deployment) ·
[다중화기 안의 릴레이되는 연결](MANUAL.ko-KR.md#relayed-connections-in-a-multiplexer) ·
[다중화 포트 구성하기](MANUAL.ko-KR.md#wiring-a-multiplexed-port) · [암호화 알고리즘의 키](MANUAL.ko-KR.md#keys-of-a-cipher)

</details>

<a id="r4-a-client-that-never-loses-an-order-or-an-event"></a>
### R4. 주문과 이벤트를 절대 잃지 않는 클라이언트

*적용 분야: 엘리베이터 안에서 결제하는 휴대폰 · 몇 분마다 끊기는 셀룰러 링크의 추적기 · 지하실에서 쓰는 현장 서비스 앱.*

**문제.** 주문이나 경보의 절반만 보냈을 때 소켓이 실패합니다. 다시 보내면 피어가 두 번 받을 수 있고, 보내지 않으면 데이터를
잃습니다. 재연결 후 양쪽은 다시 로그인하고 어디서 멈췄는지 찾습니다.

**직접 만들 때.**

- 아웃박스, 시퀀스 번호와 확인 응답, 재시도 루프,
- 멱등성 키와 서버의 중복 제거 테이블,
- “어디까지 했지” 핸드셰이크가 있는 재연결 상태 머신.

**AdHoc.** 소켓이 닫힌 뒤 세션이 얼마나 오래 남는지, 그리고 각 쪽이 어떤 pack을 전달 보장으로 보내는지 선언하세요:

```csharp
[Resumable(30 * 60)]
interface Shop : Connects<App, Backend> {
    [Resumable(0)] [L____________<Authorizing, App.Login>] struct Start { }       // 로그인 전에는 보관할 것이 없습니다
    [Resumable(0)] [____________R<Working, Backend.Welcome>]
                   [____________R<Close, Backend.Denied>]  struct Authorizing { }

    [Resumable(60 * 60 * 24)]                                // 작업 중인 세션은 휴대폰을 하루 동안 기다립니다
    [l____________<(App.Order, App.Location)>]               // Location: 스냅숏, 다음 것이 이것을 교체합니다
    [____________r<(Backend.Receipt, Backend.Welcome)>]      // Welcome도 포함: 되찾은 세션이 새 로그인에 응답합니다
    struct Working { }

    interface FromApp     : Resumable<App, App.Order>         { int resumable_megabytes => 10; }   // 한 번, 순서대로
    interface FromBackend : Resumable<Backend, Backend.Receipt> { int resumable_megabytes => 4; }
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

백엔드에서 재개는 일반 로그인 처리기 안의 호출 하나입니다(C#):

```csharp
var ext = conn.ext_connection;
long session_id = pack.resume_token != 0 ? ext.reclaim(pack.resume_token, account_id)   // 증명된 이 계정의 일시 중단된 세션이 이 소켓으로 옮겨집니다
                                         : ext.identify(account_id);         // 첫 로그인
// ext.Internal을 통해 Welcome(session_id)로 응답합니다: reclaim 후에는 이것이 일시 중단되었던 세션입니다
```

런타임에서:

1. 소켓을 잃으면, 식별된 세션은 **일시 중단됩니다**. 세션의 Actor, Actor의 상태, 사용자 객체, 저널은 남습니다. 소켓과 버퍼는
   각자의 풀로 돌아갑니다.
2. 오프라인에서도 앱은 계속 주문을 보낼 수 있습니다. 각 주문은 즉시 저널에 들어가고(최대 10 MB 한도까지) 재연결 후에 나갑니다.
   이 시간 동안 앱이 보내는 `Location`은 버려집니다.
3. 새 소켓에서 일반 로그인이 실행됩니다. 백엔드에서 `reclaim` 메서드가 일시 중단된 세션을 새 소켓으로 옮기며, 세션은 여전히
   `Working` 상태입니다. 그다음 양 끝에서 `resume`이 발생합니다.
4. 수신기는 자신의 위치를 알리고, 송신기는 거기서부터 재생합니다. 각 주문은 **한 번, 순서대로** 도착합니다. 절반만 보낸 주문은
   소켓이 멈춘 바이트부터 이어집니다.

비용:

- 보낼 때마다 전달이 보장된 각 pack의 저널 사본,
- 수신기가 받는 전달이 보장된 pack 64 KiB마다 `Confirm_` 하나. `Confirm_`은 pack ID만으로 된 서비스 pack입니다.

pack 자체에는 추가 데이터가 없으며, 전달이 보장되지 않는 pack은 복사되지 않습니다. 서비스 pack은 자동으로 생성되므로, 이를 위해
선언할 것은 없습니다.

![레인 세 개가 있는 타임라인: 위에 App, 가운데에 와이어, 아래에 Backend. 띠는 세 개입니다: 소켓 1, 네트워크 없음, 소켓 2. 소켓 1에서 Order 41이 체크 표시와 함께 도착하고 Receipt 41이 돌아옵니다. Location 스냅숏이 지나갑니다. 소켓이 실패하는 곳에서 빨간 표시가 Order 42를 자릅니다: 손실. 공백 구간에서 App 레인 아래의 저널은 42와 43을 보유합니다. Order 43은 오프라인에서 보내져 저널에 들어갑니다. Order 41은 확인 응답 후에 해제됩니다. 오프라인에서 보낸 Location은 버려집니다. 공백 구간에서 Backend 레인에는 일시 중단된 세션의 상자가 있습니다. 이 상자는 여전히 Working 상태인 Actor, 사용자 객체, 세션의 저널을 보유하며, 소켓과 버퍼는 없습니다. 세션은 최대 Resumable(60 * 60 * 24)초 동안 기다립니다. 소켓 2에서: 토큰과 함께 Login, 그다음 Backend에서 reclaim. 일시 중단된 세션이 소켓 2로 옮겨지고, 양 끝에서 resume이 발생합니다. Backend는 Continue_ 서비스 pack을 돌려보냅니다. 그다음 Order 42와 43이 저널에서 재생되고, 순서대로 한 번씩 체크 표시됩니다. 하단: Resumable과 Resumable<App, App.Order>를 선언하고 reclaim 호출 하나를 작성합니다. 다루지 않는 경우: resumable_sync_ms 없는 재부팅, 또는 저널 파일이 없는 송신기. 이 경우 resume(null)이 발생하고 새로 동기화합니다.](docs/img/readme-never-lose.ko-KR.svg)

**동작하는 이유.**

- 선언 두 종류와 호출 하나가 아웃박스, 재전송 프로토콜, 중복 제거기, 재연결 상태 머신을 대신합니다.
- 재개는 두 번째 프로토콜이 아닙니다. 같은 로그인과 `reclaim` 호출 하나입니다. 서버의 대화는 이전과 같은 객체에서 이어집니다.
- 신뢰성은 pack마다 선택합니다. 스냅숏은 저널에 들어가지 않습니다.
- 저널이 한도에 이르면 송신 큐가 멈춥니다. 이것은 백프레셔이며, 제한 없는 증가가 아닙니다.

**한계.**

- 보장은 송신기의 저널 파일이 있는 동안 유지됩니다. 재부팅 후에는 `resumable_sync_ms`가 있을 때만 세션이 이어집니다. 그렇지
  않으면 수신기는 `resume(null)`을 받고 다시 동기화합니다.
- 일부 상태가 저널 파일을 잃은 뒤에도 남아야 한다면, 그 상태를 pack으로 기술하고 저장하세요. 파일이나 데이터베이스 행 안에서
  pack은 와이어에서와 같은 바이트입니다. 시작할 때 이 pack으로 상태를 다시 만드세요.
- 앱을 포함한 각 쪽은 전달이 보장된 pack을 보내기 전에 자신의 연결을 식별합니다.
- 세션 ID는 비밀이 아닙니다. `reclaim` 호출 전에 피어를 인증하세요.

→ MANUAL: [세션, 전달 보장, UDP](MANUAL.ko-KR.md#sessions-guaranteed-delivery-udp) ·
[세션 일시 중단](MANUAL.ko-KR.md#parking-a-session) · [손실 순간에 전송 중이던 pack](MANUAL.ko-KR.md#packs-in-flight-at-the-moment-of-loss) ·
[연결을 수락한 쪽에서 이어가기: reclaim](MANUAL.ko-KR.md#continuing-on-the-accepting-side-reclaim) ·
[전달 보장](MANUAL.ko-KR.md#guaranteed-delivery) · [저널의 동작 방식](MANUAL.ko-KR.md#how-the-journal-works) ·
[보장의 비용](MANUAL.ko-KR.md#what-the-guarantee-costs) ·
[보내는 쪽이 저널을 잃었을 때](MANUAL.ko-KR.md#when-the-sender-has-lost-its-journal) ·
[세션 신원의 함정](MANUAL.ko-KR.md#pitfalls-of-session-identity)

</details>

<a id="r5-guaranteed-where-it-matters-fresh-after-a-reconnect"></a>
### R5. 필요한 곳에는 전달 보장, 재연결 후에도 최신

*적용 분야: 멀티플레이어 게임 · 때때로 끊기는 무선 링크나 모바일 링크를 쓰는 로봇, 드론, 농기계.*

**문제.** 입력, 명령, 채팅은 한 번, 순서대로 도착해야 하지만, 위치와 배터리 측정값은 신뢰성보다 최신성이 중요합니다. TCP는
손실이 있을 때마다 멈추고 이미 오래된 데이터를 재전송하며, 일반 UDP는 명령을 잃습니다. 링크는 NAT도 거치며, 암호화되어야
합니다.

**직접 만들 때.**

- 세션 복원과 재연결 경로,
- 명령을 위한 시퀀스 번호, 확인 응답, 재전송 큐,
- 이 모든 것을 쓰지 않는 샘플용 두 번째 경로,
- NAT keepalive와 양쪽의 TLS 구성.

**AdHoc.** UDP에서는 기본적으로 모든 pack의 전달이 보장되며, 잃어도 되는 pack은 이름으로 지정합니다:

```csharp
interface Volatile : _<(Client.PlayerPosition, Server.Telemetry)> { }   // 스냅숏: 다음 것이 마지막 것을 교체합니다

[UDP<Volatile>(30 * 60)]                          // UDP 사용, 일시 중단된 세션은 최대 30분 기다립니다
interface GameLink : Connects<Client, Server> {   // 여기에는 Resumable<...>이 없습니다: 나머지는 모두 이미 전달이 보장됩니다
    [l____________<(Client.Input, Client.PlayerPosition, Chat)>]
    [____________r<(Server.Score, Server.Telemetry, Chat)>]
    struct Play { }
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

런타임에서:

- AdHocAgent는 호스트마다 전달 보장 구간을 선언합니다. 이 구간은 호스트가 보내는 것 중 `Volatile`을 제외한 전부를 다룹니다.
  수신기가 손실된 데이터그램을 발견하면, 송신기는 그 데이터그램의 전달이 보장된 pack을 저널에서 재생합니다. 손실된 위치는
  사라지며, 다음 위치는 이미 오는 중입니다.
- 각 데이터그램에는 9바이트 헤더의 비용이 들며, 이 헤더는 확인 응답도 운반합니다.
- 런타임은 15 s 동안 송신이 없으면 ping을 보내 NAT 바인딩을 활성 상태로 유지합니다. 또한 혼잡 제어로 속도를 조절하고, 최대
  1200바이트의 데이터그램 페이로드를 보냅니다.
- 연결에 `[Noise]`(NK, IK 또는 KK) 특성이 있으면, 각 데이터그램은 암호화되고 인증됩니다(16바이트 태그).
- 연결의 체인(`[Zstd]`, `[ChaCha20]`)은 pack마다 적용되므로, 손실된 데이터그램이 다음 pack의 압축기나 암호화 알고리즘을 망가뜨릴
  수 없습니다.
- 피어가 모든 통신을 멈추면, 그 피어의 식별된 세션은 TCP에서와 같이 일시 중단됩니다. 그러면 오프라인이 된 플레이어는 같은 세션으로
  돌아올 수 있습니다.
- `PlayerPosition`(float 두 개, 64비트)은 Value Pack입니다: C#과 Java에서 64비트 숫자 하나이며, 샘플마다 객체가 없습니다.

![왼쪽에 Client, 오른쪽에 Server. 그 사이의 UDP 점선 위에 데이터그램 여섯 개가 한 줄로 있습니다. 각 데이터그램은 번호를 담은 짧은 헤더 구간으로 시작합니다. 레이블 하나가 이를 설명합니다: 9바이트 헤더, 플래그, 연결 ID, 시리즈, 번호 포함. 데이터그램 안에서 번호 1~5와 작은 저널 기호가 있는 실선 주황색 Input pack과 Chat pack은 전달이 보장됩니다. 회색 점선 Position pack은 전달이 보장되지 않습니다. 빨간 표시가 Input 3, Chat 4, Position 하나가 든 셋째 데이터그램에 닿습니다: 손실. Position만 든 넷째 데이터그램은 번호의 공백을 보여 주며, 수신기는 계속하라고 요청합니다. 1행, 전달 보장, Server가 받는 것: Input 3과 Chat 4가 다섯째 데이터그램에서 다시 오며, 저널에서 재생되었다는 태그가 붙습니다. pack은 한 번, 순서대로 도착합니다: 1 2 3 4 5. 2행, 전달 보장 없음: 손실된 Position에는 X 표시가 있고, 다음 Position이 도착합니다. 다음 것이 이를 교체하며, 재생은 없습니다. 왼쪽 아래 주황색: UDP<Volatile>(30 * 60), 설명 문구: TCP에서는 잃으면 안 되는 pack의 이름을 지정합니다. UDP에서는 잃어도 되는 pack의 이름을 지정합니다. 메모: Position은 float x 필드와 float y 필드를 가진 PlayerPosition입니다. 64비트, 숫자 하나: Value Pack. 설정 카드: NAT용 keepalive 15 s, 유휴 30 s, mtu 1200바이트, 윈도 256 KiB, 혼잡 제어 켜짐, X25519 키. 각 데이터그램은 16바이트 태그로 암호화되고 인증됩니다.](docs/img/readme-udp-selective.ko-KR.svg)

**동작하는 이유.** 신뢰성은 pack마다 이름으로 하는 선언입니다:

- *TCP에서는 잃으면 안 되는 pack을 선택합니다.*
- *UDP에서는 잃어도 되는 pack을 선택합니다.*

소켓 하나, 상태 머신 하나, 처리기 집합 하나가 두 종류의 pack을 모두 운반합니다. 손실 복구, NAT keepalive, 혼잡 제어, 암호화는
런타임의 일부이며, 런타임 설정으로 이를 조정합니다. 이를 별도 계층으로 유지 관리하지 않습니다.

**한계.**

- TypeScript에서는 지원하지 않습니다: 브라우저는 UDP 소켓을 열 수 없으므로, 브라우저 플레이어는 WebSocket 연결을 쓰는 별도
  호스트입니다.
- Dart는 `dart:io`에서 UDP를 지원하지만, 웹 빌드에서는 지원하지 않습니다.
- `[UDP]` 연결은 자체 포트를 가지며, 다중화기에 넣을 수 없습니다.
- `[UDP]` 연결의 저널은 송신 호스트마다 100 MB의 고정 크기를 가집니다.
- 전달이 보장된 pack을 보내기 전에 연결을 식별하세요.

→ MANUAL: [UDP 연결](MANUAL.ko-KR.md#udp-connections) · [모든 pack의 전달 보장, 양방향](MANUAL.ko-KR.md#every-pack-guaranteed-both-ways) ·
[UDP에서 pack을 보호하지 않고 두기](MANUAL.ko-KR.md#leaving-packs-unguarded-on-udp) · [UDP 연결 규칙](MANUAL.ko-KR.md#rules-for-udp-connections) ·
[pack을 보장하는 연결의 pack별 체인](MANUAL.ko-KR.md#per-pack-chains-on-connections-that-guarantee-packs) ·
[Value Pack](MANUAL.ko-KR.md#value-packs)

</details>

<a id="r6-a-gateway-that-never-needs-a-schema-update"></a>
### R6. schema 업데이트가 필요 없는 게이트웨이

*적용 분야: 게이트웨이 뒤의 센서 · 랑데부 브로커를 거쳐 클라우드에 도달하는 NAT 뒤의 장치 · 허브를 거쳐 사설 서비스에 도달하는
브라우저 대시보드 · 차량이 연결을 건 백엔드를 거쳐 차량 한 대에 도달하는 기술자의 도구.*

**문제.** 중간 호스트는 각 메시지를 디코딩하고 다시 인코딩하며, 이 때문에 메시지마다 두 번의 처리와 힙 객체 하나의 비용이 듭니다.
중간 호스트는 평문도 봅니다. 메시지에 새 필드가 생기면 모든 게이트웨이를 다시 빌드하고 배포해야 합니다.

**직접 만들 때.**

- 각 메시지 타입의 사본을 따로 가진 브리지,
- 업링크 하나로 많은 장치를 다중화하는 자체 방식,
- 게이트웨이에서 멈추는 암호화,
- 종단 간 백프레셔가 없는 큐.

**AdHoc.** 두 엔드포인트 호스트 사이에 **가상 연결**을 선언하고, 게이트웨이는 그 경로에만 두세요:

```csharp
interface SensorToGateway : Connects<Sensor, Gateway> { [_____lr_____<Ping>] struct One { } }   // 물리 구간
interface GatewayToCloud  : Connects<Gateway, Cloud>  { [_____lr_____<Ping>] struct One { } }

[Zstd(6), ChaCha20]                                   // 종단 간: 한 번 압축하고, 게이트웨이를 지나도 봉인된 상태
interface SensorToCloud : VirtuallyConnects<Sensor, Cloud, Gateway> {
    int VirtuallyConnects<Sensor, Cloud, Gateway>.MaxTunnels => 65536;   // 많은 센서, 업링크 하나: 2바이트 tunnel_id
    [l____________<(Sensor.Reading, Sensor.Alarm)>]
    [____________r<Cloud.Config>]
    struct Run { }
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

런타임에서:

- Sensor와 Cloud는 터널 위에서 전체 연결(pack, Actor, 상태 머신)을 받습니다. 게이트웨이는 생성된 **Relay**와 라우터를 받습니다.
  라우터의 `Tunneling` region에서 사용자 코드가 `tunnel_id`를 나가는 연결에 매핑합니다.
- 릴레이는 각 터널의 바이트를 전달하지만, 이 바이트를 디코딩하거나 조립하지 않으며, schema도 가지지 않습니다. 1 GB 터널과
  64바이트 터널은 릴레이에서 같은 메모리 비용이 듭니다.
- 업링크가 느리면 릴레이는 읽기를 멈추고, TCP 백프레셔가 원래 송신기까지 도달합니다. 게이트웨이에서 커지는 큐는 없습니다.
- 센서가 프레임 중간에 사라지면, 그 센서의 터널만 `ABORT`로 끝납니다. 업링크와 다른 터널은 계속됩니다. Actor, 기한,
  `[Grouped]`, 전달 보장은 직접 링크에서와 같이 터널을 통해서도 동작합니다.
- 체인은 두 엔드포인트에서만 실행되므로, 게이트웨이는 압축되고 암호화된 청크를 전달하며 키를 보유하지 않습니다. 무선 구간에
  체인을 추가할 수도 있습니다: 홉의 체인은 링크를 보호하고, 터널 체인은 대화를 보호합니다.

![왼쪽에 센서 네 개(터널 1~4), 가운데에 Gateway, 오른쪽에 Cloud. 센서에서 게이트웨이로 짧은 파란색 무선 구간이 가며, 각 구간은 얇은 슬리브 안에 있습니다. 한 구간의 양 끝에는 키 기호가 있으며, 레이블은 이렇습니다: 무선 구간마다 선택적 홉 체인, 링크만 보호. 굵은 파란색 업링크 하나가 게이트웨이에서 Cloud로 갑니다. 이 업링크는 모든 센서의 터널 프레임을 함께 섞어 운반하며, 레이블은 frame = [id][tid][len][data]…[0]입니다. 각 프레임의 tunnel_id는 보라색이고, 데이터는 봉인된 것으로 빗금이 쳐져 있습니다. 위에서는 보라색 점선의 중첩된 묶음이 각 센서에서 게이트웨이 위를 지나 Cloud로 바로 내려갑니다. 묶음의 레이블은 종단 간 [Zstd(6), ChaCha20]이 있는 SensorToCloud: VirtuallyConnects<Sensor, Cloud, Gateway>입니다. 묶음 위에는 봉인된 봉투가 있으며, 메모는 이렇습니다: 봉인된 청크, 게이트웨이는 키를 보유하지 않음. 게이트웨이 안에는 깔때기, 작은 라우터 테이블, 칩 세 개만 있습니다. 깔때기는 Relay입니다: pack ID와 tunnel_id를 읽고 영역을 전달합니다. 라우터 테이블은 Tunneling(사용자 코드)입니다: tunnel_id에서 업링크로. 칩: schema 없음, 키 없음, 메모리에 영역 하나. 주황색 설명선: Sensor.Reading에 새 필드가 생겨도 게이트웨이를 다시 빌드하지 않습니다. 센서 3의 무선 구간이 끊어집니다(사라짐). 업링크에 있는 그 센서의 프레임은 종료 표시 대신 빨간 ABORT로 끝납니다. 터널 3만 끝납니다. 업링크와 다른 터널은 계속됩니다. 아래에서는 연한 주황색 백프레셔 화살표가 업링크에서 게이트웨이 아래를 거쳐 센서로 돌아갑니다. 업링크가 느리면 릴레이는 읽기를 멈추고, TCP 윈도가 닫히며, 송신기는 느려집니다. 이것은 종단 간 백프레셔이며, 게이트웨이에서 커지는 큐는 없습니다.](docs/img/readme-gateway-relay.ko-KR.svg)

**동작하는 이유.**

- 게이트웨이는 schema를 모릅니다. 센서 pack이 바뀌어도 게이트웨이를 변경하거나 다시 배포하지 않습니다.
- 일정한 메모리와 종단 간 백프레셔가 커지는 큐를 대신합니다.
- 릴레이에는 단계 코드가 없고 릴레이는 평문을 보지 않으므로, 페이로드는 홉을 지나도 기밀로 유지됩니다.
- 선언 하나가 게이트웨이 코드와 엔드포인트 코드를 제공합니다. AdHocAgent는 경로를 물리 구간과 대조하여 검사합니다.

릴레이는 중간 호스트가 자신이 운반하는 것을 읽으면 안 될 때만 올바른 선택입니다. 중간 호스트가 해야 하는 일에 따라 선택하세요:

| 중간 호스트가 해야 하는 일… | 사용할 것 | 해법 |
|:--|:--|:--|
| 연결 사이에서 바이트를 라우팅하고 절대 읽지 않음 | 가상 연결과 그 연결의 생성된 Relay | 이 해법 |
| 숨겨진 호스트 앞의 유일한 공개 포트가 됨 | 다중화기 안의 릴레이되는 연결 | [R3](#r3-one-public-port-for-many-services) |
| 페이로드를 보관하고 나중에 schema 없이 재생 | trim | [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read), [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) |
| 메타데이터로 라우팅하고 페이로드는 불투명하게 둠 | pack 헤더와 trim | [R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) |
| 호출을 받으면 더 나아가 호출하여 응답 | 연쇄 RPC | [MANUAL](MANUAL.ko-KR.md#cascading-rpc-multi-hop-relay) |
| 내용을 검사, 변환하거나 팬아웃 | 스트림 API로 직접 만드는 스마트 중간 계층(Smart middle). AdHoc은 이 계층을 생성하지 않음 | [MANUAL](MANUAL.ko-KR.md#choosing-what-the-middle-tier-does) |

**한계.**

- `[ChaCha20]` 특성은 내용을 숨기지만 인증하지 않습니다. 릴레이는 터널을 읽을 수 없지만 바이트를 바꿀 수는 있으며, 엔드포인트는
  이 변경을 감지하지 못합니다. 무결성을 위해서는 MAC 단계를 추가하세요.
- 터널의 체인에서는 사용자 코드가 두 엔드포인트에 키를 주입하며, 스트림마다 새 키를 사용합니다.
- 릴레이가 느린 나가는 연결을 기다리는 동안, 그 릴레이의 들어오는 연결은 다른 것을 받지 않습니다.
- 가상 연결은 물리 구간만 거치며, 다중화기의 목록에 절대 들어가지 않습니다.

→ MANUAL: [가상 연결과 릴레이](MANUAL.ko-KR.md#virtual-connections-and-relays) ·
[가상 연결 선언](MANUAL.ko-KR.md#declaring-a-virtual-connection) ·
[터널 전용 가상 연결과 구조화된 가상 연결](MANUAL.ko-KR.md#tunnel-only-and-structured-virtual-connections) ·
[MaxTunnels](MANUAL.ko-KR.md#maxtunnels-and-maxstream_kilobytes) ·
[Relay: 런타임 기본 요소](MANUAL.ko-KR.md#relay-the-runtime-primitive-on-a-relay-host) · [터널 닫기](MANUAL.ko-KR.md#closing-a-tunnel) ·
[터널 위의 변환 체인](MANUAL.ko-KR.md#transform-chains-over-a-tunnel) ·
[중간 계층이 할 일 고르기](MANUAL.ko-KR.md#choosing-what-the-middle-tier-does)

</details>

<a id="r7-live-dashboards-and-consoles-in-the-browser"></a>
### R7. 브라우저의 실시간 대시보드와 콘솔

*적용 분야: 웹 앱 · 운영자 콘솔 · 플릿 및 모니터링 대시보드.*

**문제.** TypeScript로 만든 브라우저 대시보드는 연결 하나로 다음을 모두 처리해야 합니다:

- 서버가 대시보드로 푸시하는 실시간 데이터,
- 서버에 대한 타입이 지정된 호출,
- 때로는 서버가 브라우저에 되묻는 질문,
- 탭이 닫히면 끝나는 구독.

**직접 만들 때.**

- 조회 엔드포인트와 별도의 푸시 채널,
- 타입 문자열과 요청 ID를 담은 텍스트 봉투,
- 시간 제한이 있는 대기 중 요청의 맵,
- 정리기가 있는 구독자 테이블,
- 서버 클래스에서 복사한 TypeScript 인터페이스,
- 문자열로 보내는 64비트 ID.

**AdHoc.** 연결 하나와 Actor 형태 세 가지를 사용하며, 형태마다 비용이 다릅니다. `Dashboard`는 `InTS` 호스트이고 `Server`는
`InJAVA` 호스트입니다:

```csharp
class Sample { int metric; longJS at; float value; }   // longJS: ±2⁵² 범위 안에 유지되는 64비트 필드, TypeScript number에서 정확함

interface Console : Connects<Dashboard, Server>
{
    interface Notify : Actor                            // 함수 그룹: 응답 없이 보내기, 양방향
    {
        [____________r<(Note, Alert)>] struct Messages { }
        [l____________<Flag>]          struct Flags    { }
    }

    (L____________, CpuList) getCpu(ForPeriod req);     // RPC: 브라우저가 서버에 묻습니다
    (____________R, Status)  status(NoArg _);           // RPC: 서버가 브라우저에 묻습니다

    [Idle(120)]                                         // 갱신을 멈춘 탭은 해제됩니다
    interface Feed : Actor                              // 상태 저장: 탭마다 실시간 구독 최대 16개
    {
        int Actor.MaxActiveInstances => 16;

        [L____________<Live, Subscribe>]
        struct Start { }

        [____________r<Sample>]                         // 서버가 푸시합니다
        [l____________<Subscribe>]                      // 임대를 갱신합니다
        [L____________<End, Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![TypeScript로 만든 브라우저 대시보드 하나와 Java 서버 하나가 WebSocket 하나로 연결되어 있고, 대화 형태 세 가지를 위한 레인 세 개가 있습니다. 주황색은 브라우저가 보내는 pack, 파란색은 서버가 보내는 pack, 노란색은 생성되는 것을 나타냅니다. 함수 그룹인 Notify: 서버는 Note와 Alert를 푸시하고, 브라우저는 Flag를 보냅니다. 각 호스트에서 공유 객체 하나가 이들을 처리하며, 얻거나 추적하거나 해제할 것이 없습니다. RPC getCpu: ForPeriod가 나가고 CpuList가 돌아오는 동안 브라우저의 호출하는 쪽 인스턴스는 Call, Reply, End를 차례로 거칩니다. 서버는 등록하지 않는 풀링된 컨텍스트를 통해 응답합니다. RPC status는 같은 형태이고 방향만 반대입니다: 서버가 묻고 브라우저가 응답합니다. Feed: Idle 120 아래에서 상태 저장 구독이 최대 16개 있으며, 각 구독은 자체 주소를 가진 인스턴스 쌍입니다. Subscribe가 구독을 열고, 서버는 Sample pack을 푸시합니다. 브라우저의 갱신이 구독을 활성 상태로 유지합니다. 서버에서는 브라우저가 제때 갱신하지 않으면 모래시계가 인스턴스를 끝냅니다. 서버 자신의 Sample은 갱신으로 세지 않습니다. 소켓은 pack ID와 Actor 주소로 디스패치합니다. 자물쇠는 서버 키가 각 레코드를 봉인하고(Noise NK, ChaCha20-Poly1305) 브라우저가 이 키를 고정한다는 것을 나타냅니다. 칩에는 다음과 같이 적혀 있습니다: 타입 문자열 없음, 상관 ID 없음, switch 없음, 정리기 없음.](docs/img/readme-recipe-dashboard.ko-KR.svg)


**런타임에서.**

- 모든 데이터는 브라우저가 연결을 건 WebSocket 하나로 갑니다. 수신기는 pack ID와 Actor 주소로 디스패치하며, 타입 문자열로는
  절대 디스패치하지 않습니다.
- `Notify`는 호스트마다 공유 객체 하나입니다. 브라우저는 언제든지 `Notify.Flags.send_Flag(flag, conn)` 메서드를 호출하며,
  얻거나 추적하거나 해제할 것이 없습니다.
- `getCpu`: 회신은 요청한 코드에 도달하며, 사용자 코드는 요청 ID를 보내지 않습니다. 풀에 빈 객체가 있으면 어느 쪽도 호출마다
  Actor 객체를 할당하지 않습니다.
- `Feed`: 각 구독은 자체 주소를 가진 인스턴스 쌍입니다. `[Idle(120)]` 타이머를 갱신하는 것은 브라우저에서 온 pack뿐이며, 서버가
  푸시하는 `Sample`은 갱신하지 않습니다. 그 결과 멈춘 탭의 구독은 자동으로 끝납니다. 탭을 닫으면 연결과 그 연결의 모든
  인스턴스가 닫힙니다.
- 연결에 `[Noise(NoiseAttribute.Pattern.NK)]` 특성이 있으면 이 타입의 각 런타임 연결은 `ws://`에서도 `wss://`에서도
  암호화됩니다. 연결은 먼저 Noise NK 핸드셰이크를 하고, 그다음 각 레코드에 ChaCha20-Poly1305를 사용합니다. TypeScript
  클라이언트는 생성된 region “The keys of Noise”에 서버의 키를 고정합니다.

**동작하는 이유.**

- 명세 하나가 TypeScript와 Java 사이의 계약입니다: 타입, 푸시, 양방향 호출, 구독의 수명 주기. 생성기는 양 끝에 서로 맞는
  코드를 만들며, 계약은 한 곳에서 변경합니다.
- 각 형태는 필요한 것에 대해서만 비용을 냅니다:
  - 함수 그룹은 아무것도 만들거나 추적하지 않습니다.
  - RPC에는 요청 ID의 맵이 필요 없으며, 회신하는 쪽은 아무것도 등록하지 않습니다.
  - 구독은 풀링된 인스턴스 쌍 하나입니다.
- `longJS`는 2⁵² − 2까지의 ID를 일반 TypeScript `number`에서 정확하게 유지합니다. 와이어에서는 다른 `[MinMax]` 필드와 마찬가지로 ID를 더 좁게 만듭니다.

**한계.**

- TypeScript 호스트는 연결을 걸기만 합니다. 연결을 수락할 수 없습니다.
- RPC 축약형은 동시 호출 수를 제한하지 않습니다. 제한하려면 `MaxActiveInstances`를 쓴 전체 Actor를 작성하세요.
- 처리기는 연결의 루프에서 실행되므로 느린 처리기는 자기 방향을 멈춥니다. 오래 걸리는 작업은 다른 스레드에 맡기세요.

→ MANUAL: [Actor의 네 가지 종류](MANUAL.ko-KR.md#four-kinds-of-actor) · [함수 그룹 Actor](MANUAL.ko-KR.md#function-group-actor) ·
[RPC 메서드](MANUAL.ko-KR.md#rpc-methods) · [\[Deadline\]과 \[Idle\]](MANUAL.ko-KR.md#per-instance-timers-deadline-and-idle) ·
[longJS](MANUAL.ko-KR.md#longjs-and-ulongjs) · [암호화 알고리즘의 키](MANUAL.ko-KR.md#keys-of-a-cipher) ·
[두 루프](MANUAL.ko-KR.md#the-two-loops-threads-and-actor-handlers)

</details>

<a id="r8-long-running-jobs-with-progress-cancel-and-deadlines"></a>
### R8. 진행 상황, 취소, 기한이 있는 장기 실행 작업

*적용 분야: 앱의 내보내기, 렌더링, 보고서 · 백엔드의 일괄 가져오기 · 현장 컨트롤러의 테스트 루틴.*

**문제.** 작업 하나에 몇 분이 걸리며, 사용자는 진행 상황을 보고, 작업을 취소하고, 여러 작업을 동시에 실행하려고 합니다.
서버는 클라이언트마다 작업 수를 제한하고 멈춘 작업을 중지해야 합니다. 늦게 도착한 메시지가 끝난 작업을 다시 시작해서는 절대
안 됩니다.

**직접 만들 때.**

- 작업 ID를 반환하는 시작 엔드포인트,
- 진행 상황을 위한 폴링 엔드포인트 또는 푸시 채널,
- 상태 열이 있는 작업 테이블과 취소 엔드포인트,
- 작업마다 타이머, 클라이언트마다 카운터,
- 경쟁 조건마다 특별한 코드.

**AdHoc.** 작업은 상태 저장 Actor입니다: 두 호스트가 모두 실행하는 작은 상태 머신입니다.

```csharp
interface Export : Actor
{
    int Actor.MaxActiveInstances => 8;                    // 클라이언트마다 동시에 작업 8개

    [L____________<Reply, ExportRequest>]
    struct Call { }

    [____________R<Running, ExportAccepted>]
    [____________R<End, ExportRejected>]
    struct Reply { }

    [Deadline(600)]                                       // 작업마다 자체 10분
    [____________r<ExportProgress>]                       // 서버가 보고하고, 상태는 그대로입니다
    [l____________<ExportCancel>]                         // 클라이언트가 중지를 요청합니다
    [____________R<End, (ExportResult, ExportCancelled)>]
    struct Running { }
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![왼쪽에는 두 호스트가 모두 실행하는 Export 상태 머신이 있습니다. 상자는 Call, Reply, Running, End 네 개입니다. 각 화살표의 색은 보내는 쪽을 나타냅니다. ExportRequest는 클라이언트에서 옵니다. ExportAccepted 또는 ExportRejected는 서버에서 옵니다. 서버의 ExportProgress와 클라이언트의 ExportCancel은 Running에 머무는 루프입니다. ExportResult 또는 ExportCancelled는 서버에서 End로 갑니다. Running 안의 모래시계는 Deadline 600초를 나타냅니다. 캡션은 서버가 Running을 주도하고 클라이언트는 요청만 할 수 있다고 설명합니다. 오른쪽에는 8개 중 3개(MaxActiveInstances) 카운터 아래에 연결 하나가 있고, 그 안에 작업마다 하나씩 인스턴스 쌍 세 개가 있습니다. 각 쌍에는 자체 주소와 상태가 있습니다. 두 쌍은 Running에 있으며, 각 쌍에는 채워진 정도가 서로 다른 자체 모래시계가 있습니다. 한 쌍은 아직 Reply에 있습니다. 아홉 번째 Acquire는 회색 상자에서 끝납니다: null, 거부됨, 아무것도 보내지 않음. 피어가 아홉 번째 인스턴스를 열면 그 연결은 중단됩니다. 아래쪽에는 epoch가 막는 경쟁 조건이 있습니다. epoch 2를 가진 클라이언트의 ExportCancel이 서버의 ExportResult와 엇갈립니다. 서버 인스턴스는 이미 해제되었으므로, 취소는 epoch가 0이 아닌 상태로 알 수 없는 인스턴스에 도착하고, 서버는 이를 버립니다. 클라이언트는 결과를 받고, 작업이 끝납니다.](docs/img/readme-recipe-long-jobs.ko-KR.svg)


**런타임에서.**

- `Export.Acquire(conn)` 메서드(TypeScript에서는 `acquire`)가 작업을 엽니다. 각 작업은 자체 주소를 가진 인스턴스 쌍이므로
  소켓 하나에서 작업 8개가 동시에 실행될 수 있습니다.
- 아홉 번째 `Acquire` 호출은 `null`(TypeScript에서는 `undefined`)을 반환하고 아무것도 보내지 않습니다. 피어가 아홉 번째 작업을
  열면 호스트는 그 피어를 적대적인 피어로 간주하고 연결을 중단합니다. 사용자 자체의 허용 규칙(예: 계정마다 할당량)은
  `Check limit` 주입 지점에 넣으세요.
- `Running` 상태는 서버만 주도하므로 클라이언트는 요청만 할 수 있습니다: `ExportCancel`은 제자리 pack입니다. 서버는
  `ExportCancelled` 또는 `ExportResult`로 결정합니다. 생성된 코드는 현재 상태가 허용하지 않는 pack의 송신을 거부합니다.
- 각 전이는 인스턴스의 4비트 epoch를 증가시키며, 각 pack은 이 epoch를 싣고 갑니다. 결과와 엇갈린 취소는 더 이상 존재하지 않는
  서버 인스턴스에 도착합니다. 취소의 epoch는 0이 아니므로 서버는 이를 버리고, 클라이언트는 평소처럼 결과를 받습니다.
- `[Deadline(600)]` 특성의 비용은 인스턴스마다 필드 하나이며, 타이머 객체는 없습니다. 시간이 다 되면 `OnDeadline`이 그 작업만
  해제하고, 연결과 다른 작업은 계속됩니다.
- `END OnActivate`에서 결과를 대화보다 오래 사는 객체에 넘기세요. 그러면 인스턴스는 다음 작업을 위해 풀로 돌아갑니다.

**동작하는 이유.** 작업의 수명 주기는 선언된 상태 머신 하나이며, 두 호스트가 모두 이를 실행하고 강제합니다. 각 상태에는
주도하는 쪽이 하나뿐이고 epoch가 오래된 pack을 버리므로, 일반적인 경쟁 조건은 발생할 수 없습니다. 작업 하나의 비용은 풀의
인스턴스 하나와 기한 필드 하나입니다. 작업 테이블, 폴링, 정리 작업이 필요 없습니다.

**한계.** 서버가 주도하는 상태에서 취소는 서버가 응답하는 요청일 뿐이며, 명세가 이를 보여 줍니다.
`[Deadline]` 특성과 `[Idle]` 특성은 인스턴스 하나를 끝내지만, `[ReceiveTimeout]` 특성과 `[TransmitTimeout]` 특성은 연결 전체를 끝냅니다.

→ MANUAL: [RPC 축약형으로 부족할 때](MANUAL.ko-KR.md#when-the-rpc-shorthand-is-not-enough) ·
[상태를 주도하는 쪽](MANUAL.ko-KR.md#the-side-that-leads-a-state) ·
[인스턴스 열기와 그 한도](MANUAL.ko-KR.md#opening-an-actor-instance-and-its-limit) ·
[인스턴스가 끝나는 방식](MANUAL.ko-KR.md#how-an-actor-instance-ends) ·
[\[Deadline\]과 \[Idle\]](MANUAL.ko-KR.md#per-instance-timers-deadline-and-idle) ·
[사용자 코드는 Actor 안에 있습니다](MANUAL.ko-KR.md#your-code-lives-in-the-actor)

</details>

<a id="r9-fan-out-subscriptions-with-leases"></a>
### R9. 임대가 있는 팬아웃 구독

*적용 분야: 트레이더에게 가는 시장 데이터 · 한 모델의 모든 차량에 가는 새 설정이나 경보 · 채팅방 · 실시간 목록의 감시자.*

**문제.** 이벤트 하나가 어떤 연결이나 릴레이를 거치든 피드의 모든 구독자에게 도달해야 합니다. 구독자는 들어오고 나가며, 일부는
구독 해지 없이 사라집니다.

**직접 만들 때.**

- 잠금 아래에서 연결 ID별로 관리하는 구독자 맵,
- 임대 타임스탬프와 정리기 스레드,
- 연결을 닫는 경로마다 있는 정리 코드,
- 게이트웨이를 거쳐 오는 구독자를 위한 별도 경로.

**AdHoc.** 구독은 `[Grouped]` 특성이 있는 상태 저장 Actor이며, `[Idle]` 특성이 그 임대입니다:

```csharp
interface Telemetry : Connects<Vehicle, Backend>
{
    [Idle(300)]                                   // 갱신을 멈춘 차량은 해제됩니다
    [Grouped]                                     // Backend가 모든 연결의 인스턴스를 그룹으로 모읍니다
    interface Subscription : Actor
    {
        int Actor.MaxActiveInstances => 4;

        [L____________<Live, Vehicle.Subscribe>] // "모델 X, 지역 Y"
        struct Start { }

        [____________r<(Backend.ConfigUpdate, Backend.RegionAlert)>]
        [l____________<Vehicle.Subscribe>]        // 갱신이 임대를 연장합니다
        [L____________<End, Vehicle.Unsubscribe>]
        struct Live { }
    }
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![백엔드의 메모리에는 그룹 세 개의 목록인 Connection.Groups가 있습니다: 모델 X 지역 Y, 모델 X 지역 Z, 3층. 각 그룹은 구독 인스턴스의 체인이며, 인스턴스는 자체 prev 필드와 next 필드로 연결됩니다. 각 체인의 머리에는 잠금이 있습니다: 그룹 자체가 잠금입니다. ConfigUpdate가 첫 번째 그룹에 들어가 체인을 따라 이동합니다. 각 멤버에서 pack 하나가 그 멤버 차량의 송신 큐로 들어가므로, 느린 차량이 다른 차량을 지연시키지 않습니다. 오른쪽에는 차량 여섯 대가 있으며, 각 차량에는 백엔드로 가는 자체 링크가 있습니다. 멤버 세 개가 스스로 떠납니다. V4는 Unsubscribe가 인스턴스를 끝낸 뒤 첫 번째 그룹에서 나갑니다. V3는 갱신을 멈췄으므로 Idle 300이 만료되면 두 번째 그룹에서 흐려지며 사라집니다. V6는 번개가 연결을 끊으면 세 번째 그룹에서 빠집니다. 하단에는 다음과 같이 적혀 있습니다: 구독자 맵 없음, 정리기 없음, 할당 없이 O(1)로 참여와 이탈, Idle은 차량이 보내는 것만 셉니다.](docs/img/readme-recipe-fanout.ko-KR.svg)


백엔드(Java)의 사용자 코드입니다. 구독은 그룹에 참여하고, 푸시는 그룹을 순회합니다:

```java
// 구독이 도착합니다: 인스턴스가 자기 모델과 지역의 그룹에 참여합니다(groupFor는 사용자 코드)
Subscription.State.Start.OnReceived.Vehicle_Subscribe.handlers.add(
        (pack, conn, actor, transmitter) -> actor.join(conn, groupFor(pack)));

// 그룹 하나로 푸시: 그룹 자체의 잠금 아래에서 순회합니다. 각 송신은 큐에 넣기만 합니다
g.acquire();
try { for (Subscription s = g.head; s != null; s = s.next) Subscription.State.Live.ONE.transmitter.send(update, s.connection, s); }
finally { g.release(); }
```

**런타임에서.**

- 그룹 참여와 이탈의 비용은 O(1)이며, 아무것도 할당하지 않습니다. 위와 같이 `acquire`와 `release`를 사용해 그룹 자체의 잠금
  아래에서 그룹을 순회하세요. TypeScript에는 스레드가 하나뿐이므로 잠금 없이 그룹을 순회합니다.
- 송신은 pack을 그 연결의 큐에 넣기만 하므로, 순회는 pack을 큐에 넣는 동안에만 잠금을 유지합니다. 가득 찬 큐는 `false`로
  pack을 거부하므로 느린 차량이 다른 차량을 절대 지연시키지 않습니다.
- 인스턴스는 자기 `Release`에서 스스로 그룹을 떠납니다. 이는 `Unsubscribe` 후, `[Idle]` 또는 `[Deadline]` 시간이 만료될 때,
  또는 연결이나 터널이 닫힐 때 일어납니다. 그 결과 그룹에는 사라진 구독자가 절대 남지 않습니다.
- `[Idle]` 특성은 차량에서 오는 pack만 셉니다. 사라진 구독자에게 푸시하는 업데이트는 그 구독자를 살려 두지 않습니다.
- 같은 방식으로 `Connection.Groups`는 다른 종류의 그룹 목록도 유지합니다: 종목, 모델, 지역, 방.
- 릴레이 호스트 뒤의 구독자도 같은 방식으로 동작합니다. 가상 연결에 Actor를 선언하면 서버는 모든 릴레이에서 온 인스턴스를 자기
  그룹에 넣습니다. 터널이 닫히면 그 터널의 멤버는 그룹을 떠납니다.
- 연결 하나 안에서 멀티캐스트 Actor(`MaxActiveInstances => +4`)는 와이어에 그룹 주소를 추가합니다. `cast(pack, connection)`
  메서드는 pack을 한 번 보내고, 피어가 이를 각 멤버에게 전달합니다.

**동작하는 이유.** 대화가 끝나는 모든 경우에 멤버십도 끝나므로 구독자 테이블, 정리기, 임대 기록이 필요 없습니다. 구독자를 위해
유지하는 데이터는 인스턴스 안에 있으며, 각 처리기는 그 인스턴스를 받습니다. 시장 데이터의 경우 `[MinMax]`, varint, 최근 시점을
위한 `TimeSpanDef`로 틱이 더 작아집니다
([R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes)). 주문은 같은 연결의 전달 보장 구간으로 갑니다
([R4](#r4-a-client-that-never-loses-an-order-or-an-event)).

**한계.** 그룹은 호스트 프로세스 하나의 메모리 안에 있는 목록입니다. 백엔드에 프로세스가 여러 개 있으면 사용자 코드가 그 사이를 라우팅해야 합니다.
`UNLIMITED` 군집은 피어가 열 수 있는 인스턴스 수를 제한하지 않습니다. 신뢰할 수 있는 호스트 사이에서만 사용하세요.

→ MANUAL: [여러 연결의 Actor: \[Grouped\]](MANUAL.ko-KR.md#actors-of-many-connections-grouped) ·
[\[Deadline\]과 \[Idle\]](MANUAL.ko-KR.md#per-instance-timers-deadline-and-idle) · [그룹 주소](MANUAL.ko-KR.md#the-group-address) ·
[인스턴스가 끝나는 방식](MANUAL.ko-KR.md#how-an-actor-instance-ends) · [동시성 모드](MANUAL.ko-KR.md#concurrency-modes)

</details>

<a id="r10-files-media-and-ota-updates-of-any-size-resumable"></a>
### R10. 재개 가능한 임의 크기의 파일, 미디어, OTA 업데이트

*적용 분야: 차량과 현장 컨트롤러용 펌웨어 · 채팅 앱이나 현장 서비스 앱의 동영상 첨부 파일 · 서비스 간 아카이브.*

**문제.** 수백 메가바이트가 끊기는 링크를 거쳐, 그 데이터를 메모리에 담을 수 없는 호스트로 가야 합니다. 끊긴 뒤에 전송이
처음부터 다시 시작되어서는 안 되며, 무한정 기다려서도 안 됩니다. 수신기는 데이터를 사용하기 전에 검사해야 합니다.

**직접 만들 때.**

- 멀티파트 또는 범위 다운로드 엔드포인트,
- 청크와 오프셋을 쓰는 재개 프로토콜,
- 홉마다 임시 파일,
- 전송마다 체크섬 단계와 시간 제한,
- 데이터가 도착한 뒤의 크기 검사.

**AdHoc.** 전송 형태에 따라 도구를 고르세요:

| 전송 | 선언 | 얻는 것 |
|:--|:--|:--|
| 길이를 아는 파일 또는 아카이브 | `[S(N)] File` 필드 | varint 길이 하나, 그다음 바이트. 바이트는 사용자의 데이터 소스에서 소켓으로, 소켓에서 사용자의 데이터 싱크로 갑니다.<br>전체 크기가 `N`보다 크면 수신기는 페이로드 바이트를 읽기 전에 거부합니다 |
| 실시간 피드, 또는 시작할 때 길이를 모르는 데이터 | `[S(N)] Stream` 필드 | 청크 `[len][data] … [0x0000]`, 각 길이는 2바이트.<br>데이터 소스는 일찍 멈추거나 끝까지 멈추지 않을 수 있습니다.<br>양쪽 모두 `[S(N)]` 상한을 강제합니다 |
| 끊기는 링크를 거치는 수백 MB | 상태 저장 Actor의 청크 pack + `Resumable<Sender, Chunk>` | 소켓을 잃으면 세션이 일시 중단됩니다.<br>재연결 후 저널은 수신기가 온전히 받지 못한 데이터를 정확히 다시 보냅니다 |
| 재부팅, 또는 세션보다 긴 중단 | 수신기가 영구 저장 장치에 보관하는, pack 안의 오프셋 | 새 세션이 그 오프셋부터 계속합니다 |

AdHoc은 자체 프로젝트를 이 방식으로 옮깁니다: 명세의 각 업로드와 생성된 코드의 각 다운로드는 `(path, [S(0x5_000_000)] Stream)`
항목의 목록 하나입니다. AdHoc은 항목을 옮기는 동안 압축하며, 어디에도 아카이브 크기의 버퍼는 없습니다.

셀룰러 링크를 거치는 OTA 업데이트는 마지막 두 행을 함께 사용합니다:

```csharp
/**
<see cref = 'InJAVA'/>-                                  // 차량에서 FirmwareChunk는 추상입니다...
<see cref = 'FirmwareChunk'/>
<see cref = 'InJAVA'/>                                   // ...다른 모든 pack은 구체입니다
*/
struct Vehicle : Host { }

class FirmwareChunk { uint offset; [D(65_536)] Binary[,] data; }   // 청크마다 최대 64 KiB

[Resumable(60 * 60 * 24)]                                // 일시 중단된 세션은 하루 동안 기다립니다
interface Telemetry : Connects<Vehicle, Fleet>
{
    /* ... 사용자의 로그인 상태 ... */

    interface Update : Actor
    {
        int Actor.MaxActiveInstances => 1;               // 차량마다 한 번에 업데이트 하나

        [____________R<Offered, FirmwareOffer>]          // 크기, [D(32)] Binary[] sha256, [D(64)] Binary[] signature
        struct Start { }

        [L____________<Downloading, Accept>]             // Accept { uint from_offset; }
        [L____________<End, Decline>]
        struct Offered { }

        [Deadline(6 * 3600)]                             // 최대 6시간
        [____________r<FirmwareChunk>]
        [l____________<Progress>]
        [L____________<End, (Installed, Rejected)>]
        struct Downloading { }
    }

    interface FromFleet : Resumable<Fleet, FirmwareChunk> { int resumable_megabytes => 128; }
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![위쪽 띠: 백엔드가 디스크에서 100 MB 이미지를 블록 단위로 읽어 작은 소켓 버퍼 하나에 넣습니다. FirmwareChunk pack이 줄지어 와이어를 따라 이동합니다. 각 pack에는 오프셋 하나와 최대 64 KiB의 데이터가 있습니다. 차량에서 각 청크의 데이터는 수신 버퍼의 윈도로 들어옵니다. 데이터는 64 KiB 배열 없이 플래시로 바로 갑니다. 각 호스트에는 평평한 메모리 게이지가 있습니다: 크기와 상관없이 모든 데이터에 대해 방향마다 버퍼 하나. 가운데 띠: Start, Offered, Downloading, End 상태가 있는 Update 상태 머신. FirmwareOffer(32바이트 sha256과 64바이트 signature)는 백엔드에서 옵니다. from_offset이 있는 Accept 또는 Decline은 차량에서 옵니다. FirmwareChunk와 Progress는 Downloading의 루프입니다. Installed 또는 Rejected는 End로 갑니다. Downloading에는 6시간 Deadline 모래시계와 배지가 있습니다: MaxActiveInstances 1, 한 번에 업데이트 하나. 아래쪽 띠: 청크마다 칸이 하나 있는 진행 막대. 번개 표시에서 소켓을 잃고, 백엔드는 세션을 일시 중단합니다. 재연결, 로그인, 되찾기 후 차량은 자기 위치를 알립니다. 이 위치 뒤의 두 칸에는 윤곽선이 있습니다: 저널이 이 칸을 각각 한 번씩 순서대로 다시 보냅니다. 손실로 잘린 청크는 멈춘 바이트부터 계속됩니다. 전원 기호에서 차량이 재부팅되고 세션이 사라집니다. 주황색 표시인 from_offset이 있는 Accept는 차량이 보관한 오프셋부터 계속하는 새 세션을 나타냅니다.](docs/img/readme-recipe-big-transfers.ko-KR.svg)


**런타임에서.**

- 메모리 사용량은 늘지 않습니다. `File` 통로나 `Stream` 통로는 사용자의 데이터 소스 또는 데이터 싱크와 그 방향의 소켓 버퍼
  하나 사이에서 바이트를 블록 단위로 옮깁니다. OTA에서 `FirmwareChunk`는 차량에서 추상이므로 각 청크의 데이터는
  수신 버퍼의 윈도로 들어옵니다. 사용자 코드는 64 KiB 배열 없이 이 윈도를 플래시에 바로 씁니다.
- 짧은 끊김: 백엔드는 `Update`가 `Downloading` 상태인 채로 세션을 일시 중단합니다. 차량이 돌아오고, 사용자의 로그인이 세션을
  되찾습니다. 그다음 차량은 데이터가 온전한 위치를 알립니다. 백엔드는 그 위치부터 저널을 다시 보냅니다: 각 청크를 한 번씩,
  순서대로. 손실로 중간이 잘린 청크는 소켓이 멈춘 바이트부터 계속됩니다.
- 재부팅과 긴 중단: 저널은 일시 중단된 세션이 유지되는 동안만(여기서는 하루) 남아 있습니다. 재부팅 후 차량에는 자기 쪽 저널이
  더 이상 없습니다. 이 경우를 위해 차량은 오프셋을 영구 저장 장치에 보관하고, 새 세션에서 `Accept { from_offset }` pack으로
  응답합니다. 백엔드는 이미지 파일에서 그 위치로 이동합니다. `FromFleet`이 없으면 이 오프셋만으로 저널 없는 변형이
  됩니다.
- `sha256` 필드와 `signature` 필드는 길이 접두사가 없는 고정 크기 `Binary` 배열입니다. 사용자 코드는 `Installed`로 응답하기 전에 이 필드를 검사합니다.
  `[Deadline]` 특성은 멈춘 다운로드를 끝냅니다. `MaxActiveInstances => 1` 설정은 두 번째 업데이트를 거부합니다.

**동작하는 이유.** 재개는 선언하는 것이며, 직접 만들지 않습니다. 끊김에는 청크 pack과 전달 보장 구간이 필요합니다. 재부팅에는
오프셋 필드 하나가 필요합니다. 업데이트 흐름은 양쪽이 모두 실행하는 상태 머신 하나입니다: 제안, 수락 또는 거절, 진행 상황이
있는 다운로드, 설치 또는 거부.

1 GB 이미지도 64바이트 상태 pack과 같은 소켓 버퍼를 사용합니다. 유일한 추가 비용은 명세가 정합니다: 백엔드에서 차량 연결마다
확인 응답되지 않은 저널 최대 128 MB. 이 저널은 먼저 메모리에 있고, 그다음 디스크의 4 MB
파일에 있습니다. 오프셋만 쓰는 변형에는 이 비용이 없습니다.

**한계.** 손실 시점에 `Stream` 또는 `File`이 전송 중일 수 있습니다. 이 데이터는 그 pack의 전달이 보장되고 저널이 아직 남아
있을 때만 멈춘 바이트부터 계속됩니다. 재부팅하면 저널을 잃으므로, 끊기는 링크에는 청크 pack을 사용합니다: 저널을 잃어도 청크
pack의 오프셋은 남습니다. 통로의 데이터 소스는 송신 루프에서 실행되며 `Read`에 빠르게 응답해야 합니다. 연결을 건 쪽은
`resume`이 실행될 때 자기 상태를 직접 복원합니다.

→ MANUAL: [원시 통로](MANUAL.ko-KR.md#raw-conduits---stream-and-file) · [크기 상한 \[S(N)\]](MANUAL.ko-KR.md#the-size-cap-of-a-conduit---sn) ·
[임의 크기의 아카이브 전달](MANUAL.ko-KR.md#worked-example---delivering-an-archive-of-any-size) ·
[Binary, File 또는 Stream](MANUAL.ko-KR.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes) ·
[전달 보장](MANUAL.ko-KR.md#guaranteed-delivery) · [손실 시점에 전송 중인 pack](MANUAL.ko-KR.md#packs-in-flight-at-the-moment-of-loss) ·
[추상 pack](MANUAL.ko-KR.md#abstract---your-code-holds-the-data) ·
[받는 쪽 복원](MANUAL.ko-KR.md#restoring-the-state-of-a-receiving-side)

</details>

<a id="r11-a-log-broker-that-compresses-once-and-fans-out"></a>
### R11. 한 번 압축하고 팬아웃하는 로그 브로커

*적용 분야: 이벤트 로그와 감사 로그 · 텔레메트리 기록 · 장치 운행 로그.*

**문제.** 생산자가 이벤트를 보내면 브로커는 이를 디스크에 쓰고 여러 소비자에게 전달합니다. 두 가지 문제 중 하나가 발생합니다:

- 브로커가 각 배치의 압축을 풀고 소비자마다 다시 압축합니다.
- 압축이 프로토콜 밖에서 일어나며, 타입이 지정된 메시지가 사라집니다.

브로커는 각 이벤트 schema에도 의존합니다.

**직접 만들 때.**

- 압축 플래그가 있는 배치 봉투,
- 레코드를 추가하려고 디코딩하고 소비자마다 다시 인코딩하는 브로커,
- 브로커가 읽는 schema 레지스트리.

**AdHoc.** 변환 체인 안에 trim을 넣으세요: 절단 지점 왼쪽에 `Zstd`, 오른쪽에 `ChaCha20`. 다음은 MANUAL의
예제입니다:

```csharp
interface FromProducer : IfSendingFrom<Producer, ProducerToBroker> { }
interface FromBroker   : IfSendingFrom<Broker,   BrokerToConsumer> { }

// 압축된 채로 저장: 브로커는 링크를 복호화하고 Zstd blob을 보관하며, Event를 절대 보지 않습니다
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
<summary>동작 방식, 동작하는 이유, 한계</summary>

![생산자는 타입이 지정된 Event를 가지고 있습니다. 생산자는 Event를 Zstd로 한 번 압축하고, 자기 링크용으로 ChaCha20으로 암호화합니다. 브로커는 그 링크의 키로 역방향 암호화 알고리즘만 실행합니다. 브로커는 압축된 blob을 z 글자가 적힌 벽돌로 이루어진 추가 전용 로그에 추가합니다. 로그의 레이블에는 다음과 같이 적혀 있습니다: Zstd blob, Event는 절대 없음. 브로커에는 schema도, 압축기도, Event 코드도 없습니다. 나가는 길에 브로커는 같은 바이트를 각 소비자의 링크 키로 암호화합니다. 소비자 네 개가 바이트를 복호화하고 압축을 풀어 타입이 지정된 Event를 얻습니다. 아래 표는 다음을 보여 줍니다: 생산자에서 한 번 압축, 브로커에서 0번 재압축, 소비자에서 N번 압축 해제. 눈금자는 체인을 보여 줍니다: 리프, Zstd, 절단 지점 표시, ChaCha20, 와이어. 브로커는 절단 지점 오른쪽 부분만 실행합니다. 절단 지점 왼쪽 부분은 저장 형식인 Zstd blob입니다.](docs/img/readme-recipe-log-broker.ko-KR.svg)


**런타임에서.**

- Producer → Broker: 생산자는 `Event`를 한 번 직렬화하고 압축한 다음, 이 연결용으로 암호화합니다. 브로커는
  `ChaCha20⁻¹`만 실행하고, 압축된 바이트를 자기 로그에 추가합니다: `store(bytes)`.
- Broker → Consumer: 브로커는 같은 바이트를 그 소비자의 연결 키로 암호화해 돌려줍니다: `replay(bytes)`. 소비자는 바이트를
  복호화하고 압축을 풀어 타입이 지정된 `Event`를 얻습니다.
- 브로커에서 `Event`는 들어오는 바이트이자 나가는 바이트입니다. 브로커는 `Event`를 절대 만들지 않으며, 다시 인코딩하지도
  않습니다. 이 때문에 생성기는 브로커에 `Event` 타입의 코드를 주지 않습니다.
- 다른 모든 구간은 양 끝에 타입이 지정된 `Event`를 두고 전체 체인을 실행합니다.

**동작하는 이유.** 소비자가 N개여도 압축 비용은 N번이 아니라 한 번입니다. 디스크 사용량은 작게 유지되며, 브로커에는 압축기도
schema도 없습니다. 이벤트에 새 필드가 생겨도 브로커를 변경하거나 다시 빌드하지 않습니다. 각 링크에는 암호화용 자체 세션 키가
있으며, 로그는 작게 유지됩니다. 보존과 재생은 디스크의 바이트를 그대로 사용합니다. 실시간 소비자는 `[Idle]` 임대가 있는
`[Grouped]` Actor로 유지할 수 있습니다([R9](#r9-fan-out-subscriptions-with-leases)).

**한계.**

- 두 링크 모두 암호화된 전송 계층이 필요합니다: pack 수준의 `ChaCha20`은 각 연결의 세션 키를 사용합니다. 브로커는 그 키를
  가지고 있으며, 압축된 평문을 봅니다.
- 브로커가 평문을 보면 안 되면, 생산자와 소비자만 공유하는 키를 쓰는 자체 암호화 단계를 사용하세요. 그다음 와이어 쪽 끝에서
  자르세요: 이것이 [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read)의 키 없는 저장소입니다.
- 절단 지점 왼쪽의 체인(`Zstd`와 그 수준)은 로그의 영구 형식입니다. 이 체인에 플로로 이름을 한 번 붙이세요. 변경하려면 기존 플로
  옆에 새 플로를 선언하고, 기존 플로는 편집하지 마세요.

→ MANUAL: [schema를 보지 않는 로그 브로커](MANUAL.ko-KR.md#worked-example---a-schema-blind-log-broker) ·
[깊이가 정하는 저장소의 실행 범위](MANUAL.ko-KR.md#the-depth-decides-what-the-store-must-run) ·
[세 가지 trim](MANUAL.ko-KR.md#the-three-trims-and-who-holds-what) · [암호화 알고리즘의 키](MANUAL.ko-KR.md#keys-of-a-cipher) ·
[trim의 함정](MANUAL.ko-KR.md#trim-pitfalls)

</details>

<a id="r12-least-knowledge-hosts-every-role-sees-only-its-own-messages"></a>
### R12. 최소 지식 호스트: 각 역할은 자기 메시지만 봅니다

*적용 분야: 체험판 및 유료 클라이언트 등급 · 직원 콘솔 · 파트너 및 분석 서비스 · 권한이 서로 다른 장치 유형.*

**문제.** 모든 서비스와 모든 클라이언트가 같은 메시지 라이브러리를 링크합니다. 그 결과 게스트 클라이언트에 직원 메시지를 만드는
코드가 있고, 분석 서비스에 자격 증명 타입이 있습니다. 처리기는 “누가 무엇을 언제 보낼 수 있는가”를 직접 검사합니다.

**직접 만들 때.**

- 모든 호스트에 있는 공유 메시지 라이브러리,
- 역할마다 메시지 타입을 검사하는 권한 부여 미들웨어,
- 처리기 안의 순서 검사(“로그인 전에는 안 됨”),
- 클라이언트 등급마다 DTO 하위 집합,
- 너무 많이 열거나 너무 많이 보내는 피어에 대한 특별한 제한.

**AdHoc.** 연결은 각 상태에서 각 쪽이 보낼 수 있는 pack을 나열하며, 태그와 필터 템플릿이 역할별로 pack을 선택합니다:

```csharp
public class Catalog
{
    public class Item  { int sku; string title; }
    public class Price { int sku; long cents; }

    /// 🔒 직원 전용
    public class Margin { int sku; int percent; }
}

[SkipDoc(@"🔒")]
interface NoStaff<SCOPE> { }                    // 한 번 작성하고 어디에나 적용하는 정책

interface GuestLink : Connects<Shop, Guest>
{
    [l____________<NoStaff<@Catalog>>]          // Item과 Price: Margin은 Guest의 코드에 없습니다
    [____________r<Guest.Browse>]
    struct Start { }
}

interface StaffLink : Connects<Staff, Shop>
{
    [L____________<Authorizing, Staff.Login>]   // 로그인 전: Login만, 다른 것은 없음
    struct Start { }

    [____________R<Working, Welcome>]
    [____________R<Close, Denied>]
    struct Authorizing { }

    [l____________<Staff.SetPrice>]
    [____________r<@Catalog>]                   // 직원은 Margin을 포함한 전체 카탈로그를 봅니다
    struct Working { }
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![행렬입니다. 행은 호스트입니다: TypeScript의 Guest, C#의 Staff, Java의 Shop. 열은 pack입니다: Item, Price, 자물쇠 태그가 있는 Margin, Browse, Login, Welcome과 Denied, SetPrice. 채워진 칸은 그 pack이 그 호스트에 생성된다는 뜻입니다. 빈 칸은 그 pack이 그 호스트의 코드에 없다는 뜻입니다. Guest에는 Item, Price, Browse만 있습니다. Staff에는 Browse를 제외한 모든 pack이 있습니다. Shop에는 모든 pack이 있습니다. SkipDoc 자물쇠 레이블이 붙은 깔때기가 Margin을 게스트 링크에서 제외하고, Guest의 Margin 칸에 줄을 긋습니다. 왼쪽에는 직원 링크의 상태가 있습니다. Start는 Staff에서 오는 Login만 받습니다. Authorizing에서 Shop은 Welcome 또는 Denied로 응답합니다. Denied는 Close로 가고, Welcome은 Working으로 갑니다. Working에서 Staff는 SetPrice를 보내고, Shop은 카탈로그를 보냅니다. Start에서 줄이 그어진 SetPrice는 나가기 전에 거부되고 DISCARDED_BYSTATE로 보고됩니다. 오른쪽에는 보호 장치 네 개가 있습니다. 상태가 허용하지 않는 pack은 거부되고 보고됩니다. 알 수 없는 pack ID는 링크 손실로 간주되어 연결을 닫습니다. MaxActiveInstances보다 인스턴스가 하나 더 많으면 연결이 중단됩니다. S(N) 상한을 넘는 통로는 예외를 일으킵니다.](docs/img/readme-recipe-least-knowledge.ko-KR.svg)


| 호스트 | 생성된 코드에 있는 것 | 코드에 없는 것 |
|:--|:--|:--|
| `Guest` (TypeScript) | `Item`, `Price`, `Browse` | `Margin`, `Login`, `SetPrice`, `Welcome`, `Denied` |
| `Staff` (C#) | `Login`, `Welcome`, `Denied`, `SetPrice`, `Item`, `Price`, `Margin` | `Browse` |
| `Shop` (Java) | pack 8개 모두 | - |

**런타임에서.**

- 호스트의 코드에는 그 호스트가 사용하는 부분만 들어 있습니다. 이는 호스트의 연결, 호스트가 보내거나 받는 pack, 그리고 그
  pack을 이루는 타입입니다. 어떤 역할이 보내거나 파싱하면 안 되는 pack은 그 역할의 호스트 코드에 없습니다.
- pack이 나가기 전에 현재 상태가 그 ID를 검사합니다. 로그인 전의 `SetPrice`는 거부되고 보고됩니다(`DISCARDED_BYSTATE`).
  도착한 예상하지 못한 ID는 수신기의 오류 처리기로 갑니다.
- 수신기가 pack ID를 전혀 디스패치할 수 없으면 링크 손실로 간주해 연결을 닫고, 재개 가능한 세션은 일시 중단됩니다. 직렬
  회선에서는 수신기가 그 프레임만 버립니다. 피어가 `MaxActiveInstances`보다 Actor 인스턴스를 하나 더 열면 그 연결은
  중단됩니다. `[S(N)]` 상한을 넘는 통로는 예외와 함께 실패합니다.
- trim 뒤의 페이로드를 보관만 하는 호스트는 그 페이로드 타입의 코드를 받지 않습니다
  ([R1](#r1-object-storage-that-keeps-bytes-it-cannot-read)).

**동작하는 이유.** 생성된 코드의 구조가 각 호스트에 최소 권한을 부여합니다. 호스트가 보내거나 파싱하면 안 되는 pack은 그
호스트의 생성된 코드에 없습니다. 프로토콜의 순서는 사용자의 처리기 코드가 아니라 양쪽의 생성된 상태 머신이 강제합니다.
태그는 큰 명세를 관리하기 쉽게 만듭니다: `Catalog`에 🔒 태그를 붙인 새 pack은 자동으로 게스트 링크에서 제외됩니다.

**한계.**

- 이것은 인증이 아닙니다. 피어가 누구인지 알려면 여전히 사용자의 로그인과 전송 계층의 서버 키 고정이 필요합니다.
- 두 등급이 공유하는 pack은 두 등급의 코드에 모두 있습니다. 등급마다 다른 pack이 있어야 하면 그 pack을 나누세요.
- 필터 패턴은 대소문자를 구분하고 앵커가 없는 정규식입니다. 이모지 태그는 코드 포인트 단위로 정확히 일치해야 합니다.
- 한 호스트에서 권한이 서로 다른 사람은 호스트가 아니라 역할입니다: [R23](#r23-roles-and-rights-who-may-use-what-on-one-host)을 참조하세요.

→ MANUAL: [연결 선언](MANUAL.ko-KR.md#declaring-a-connection) · [Pack Set](MANUAL.ko-KR.md#pack-sets) ·
[이름과 문서로 필터링](MANUAL.ko-KR.md#filtering-a-set-by-name-and-by-documentation) ·
[필터 템플릿](MANUAL.ko-KR.md#filter-templates-f) ·
[생성기가 Actor와 상태에 대해 만드는 것](MANUAL.ko-KR.md#what-the-generator-produces-for-actors-and-states) ·
[호스트를 업데이트해야 하는 조건](MANUAL.ko-KR.md#what-makes-a-host-one-to-update) · [끊김과 의도](MANUAL.ko-KR.md#loss-versus-intent)

</details>

<a id="r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes"></a>
### R13. 모든 바이트는 무선 점유 시간을 씁니다: 몇 바이트로 보내는 텔레메트리

*적용 분야: 셀룰러 또는 위성 링크의 추적기와 차량 · 저전력 무선 · 종량제 데이터를 쓰는 모바일 앱 · 멈추지 않는 모든 샘플
스트림.*

**문제.** 수천 대의 장치가 매초 샘플을 하나씩 보내며, 각 바이트는 무선 점유 시간, 배터리, 비용을 씁니다. 텍스트 형식은 필드
이름을 반복하고 숫자를 자릿수 문자로 씁니다. 직접 짠 레이아웃은 펌웨어와 백엔드 사이에서 어긋나게 되고, 원시 값의 오프셋이나
배율을 아무도 기억하지 못합니다.

**직접 만들 때.**

- 메시지마다, 언어마다 비트 패킹,
- 위키에 적힌 “short에 값 × 10” 같은 규칙,
- 타임스탬프를 위한 특별한 기법.

**AdHoc.** 각 값에 대해 아는 것을 선언하세요: 범위, 값이 몰리는 위치, 값이 얼마나 최근인지. 그러면 생성기가 와이어 형식을
선택합니다. 사용자 코드는 계속 물리 값(exTernal 계층)을 사용하며, 코드값은 생성된 코드 안과 와이어에
머뭅니다.

```csharp
class SecondsADay : TimeSpanDef                       // 최근 시점: 3바이트, 6 ms 단위
{
    public TimeSpan interval  => TimeSpan.FromDays(1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
enum Gear { P, R, N, D }                              // 값 4개: 2비트 코드값
class UnitAttribute : Attribute { public UnitAttribute(string symbol) { } }   // 사용자 자체 메타데이터

class Sample
{
    SecondsADay                          taken;       // DateTime의 6바이트 대신 3바이트
    [Unit("degC"), MinMax(-40, 125)] short coolant;   // 값 166개: 1바이트, value + 40으로 보냄
    [MinMax(0, 100)]                 byte  fuel_pct;  // 값 101개: 7비트 필드
    Gear                                   gear;      // 2비트
    bool                                   ignition;  // 1비트
    [X(1_000)]                       int   accel;     // 0 주변 ZigZag: ±127 이내에서 길이 비트 + 1바이트
    [V(30_000, 0)]                   int   lease;     // 보통 30 000 근처: 30 000 - value로 보냄
    ushort?                                dtc;       // 없을 때: null 비트 하나, 그 외에는 없음
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![사용자는 아는 것을 선언하고, 생성기는 비트를 선택합니다. 텔레메트리 Sample의 필드 8개가 세 열에 있습니다: 선언, 선언이 값에 대해 말하는 것, 와이어에서의 비용. 최근 약 28시간의 TimeSpanDef 창은 3바이트입니다. MinMax(-40, 125) 온도는 1바이트이며 value + 40으로 갑니다. MinMax(0, 100) 백분율은 7비트입니다. 값이 4개인 열거형은 2비트입니다. bool은 1비트입니다. 이 비트 필드는 함께 패킹되고, 바이트 단위로 올림됩니다. X(1_000) varint의 값은 보통 작은 양수나 음수입니다. ±127 이내에서는 길이 비트 하나와 1바이트입니다. V(30_000, 0) varint의 값은 보통 상한 근처에 있습니다. 30 000 근처에서는 길이 비트 하나와 1바이트이고, 30 000에서 멀면 2바이트입니다. 길이 비트는 비트 필드의 바이트에 들어갑니다. 값이 없는 nullable ushort는 null 비트 하나입니다. 아래 띠는 세 계층을 보여 줍니다. 사용자 코드가 보는 exTernal 값, 생성된 객체 안의 inTernal 코드값, 와이어의 ioT 비트와 바이트입니다. 한 설명선은 사용자 정의 Unit 특성과 범위가 모든 언어에서 상수가 되며 와이어로 절대 나가지 않는다고 말합니다. 다른 설명선은 MANUAL의 예제 Reading pack이 pack ID 뒤에 14바이트라고 말합니다.](docs/img/readme-airtime-bits.ko-KR.svg)


**런타임에서.**

- **범위.** `[MinMax]` 특성은 `value - min`을 저장하므로 폭은 구간 크기만으로 정해집니다. 128 미만의 구간은 pack의 다른 비트
  필드와 바이트를 공유하는 비트 필드입니다. 255까지의 구간은 1바이트를 차지합니다. 더 큰 구간은 필요한 바이트만큼 정확히
  차지하므로 3, 5, 6, 7바이트도 가능합니다.
- **분포.** `[A]`, `[V]`, `[X]` 특성은 값이 몰리는 위치를 알려 줍니다: 하한, 상한 또는 중심 근처. 생성기는 그 지점을 빼므로
  작은 수가 와이어로 나갑니다. AdHoc varint는 부호를 싣지 않습니다: 작은 음수 변화도 절대 10바이트가 되지 않습니다.
- **시간과 작은 pack.** `DateTime`은 6바이트입니다. `TimeSpanDef`는 최근 시점의 창에 대해서만, `DateTimeDef`는 선언된
  범위에 대해서만 비용을 냅니다. 필드가 64비트에 들어가는 pack은 Value Pack입니다: 정수 하나, 객체 없음(TypeScript: 최대 53비트).
- **이름도 태그도 없음.** pack은 ID와 위치 순서의 필드로 이루어집니다. MANUAL의 예제 `Reading` pack은 pack ID 뒤에
  14바이트입니다. 이 pack에는 센서 ID, 범위가 있는 온도, 경보 비트, 압력 varint, 선택적 시퀀스, 레이블, 샘플 두 개가 있습니다.
- **상수로서의 단위.** `[Unit("degC")]` 특성은 모든 언어에서 필드의 상수가 되며, 와이어로 절대 나가지 않습니다. 이 상수와
  생성된 `MIN` / `MAX`로 TypeScript 대시보드는 복사한 숫자 없이 게이지 크기를 정합니다.

**동작하는 이유.** 생성기는 모든 호스트와 언어에 대해 비트 레이아웃 하나를 만들므로, 펌웨어와 대시보드는 오프셋과 배율에서
항상 일치합니다. 도메인 지식은 한 번 작성하며, 그 지식이 인코딩이 됩니다. AdHocAgent는
이 선언을 검사하고 다음을 거부합니다:

- 값이 하나뿐인 범위,
- 한 필드의 범위 특성 두 개,
- 구간이 1바이트에 들어가는 varint.

**한계.** 선언된 범위는 엄격한 한도입니다: 범위 밖의 값은 보낼 수 없습니다. 필드 순서는 와이어 형식의 일부입니다.
`TimeSpanDef`는 최근 시점 전용입니다. `double` 필드의 `[MinMax]` 범위가 `float`에 들어가면 그 필드는 `float`가 됩니다.

→ MANUAL: [값이 바이트가 되는 방식](MANUAL.ko-KR.md#how-values-become-bytes) ·
[MinMax로 좁히기](MANUAL.ko-KR.md#narrowing-a-primitive-field-with-minmax) ·
[varint 특성](MANUAL.ko-KR.md#the-varint-attributes-a-v-and-x) ·
[TimeSpanDef](MANUAL.ko-KR.md#timespandef-a-recent-moment) · [Value Pack](MANUAL.ko-KR.md#value-packs) ·
[와이어에서 pack의 배치](MANUAL.ko-KR.md#the-layout-of-a-pack-on-the-wire) ·
[범위 상수](MANUAL.ko-KR.md#range-constants-in-the-generated-code) · [사용자 지정 특성](MANUAL.ko-KR.md#custom-attributes)

</details>

<a id="r14-protocol-enforced-workflows-no-command-out-of-order"></a>
### R14. 프로토콜이 강제하는 워크플로: 순서를 벗어난 명령 없음

*적용 분야: 활성화된 동안에만 움직이는 로봇 팔, AGV, 크레인 · 장치 제어, 결제 백오피스, 배포를 위한 운영자 콘솔 · 위험한
명령이 정해진 순서를 따라야 하는 모든 곳.*

**문제.** 동작은 명시적인 활성화 단계 다음에만 허용됩니다. 로봇은 비활성화 상태에서 도착한 조그를 거부해야 하고, 콘솔이
아무것도 보내지 않으면 정지해야 합니다(데드맨 핸들). 링크에서 두 번째 모션 세션이 열리면 절대 안 됩니다.

**직접 만들 때.**

- 각 쪽의 상태 머신(코드 리뷰로 양쪽을 같게 유지),
- 각 처리기의 가드 코드,
- 하트비트 타이머,
- 잠금 테이블.

**AdHoc.** 대화는 명세 안의 상태 머신입니다. 상태에 붙인 특성이 타이밍을 정합니다:

```csharp
interface Control : Connects<Console, Robot>
{
    interface Motion : Actor
    {
        int Actor.MaxActiveInstances => 1;                  // 링크당 모션 세션 하나

        [L____________<Arming, Console.Arm>]                 // Arm만 Safe에서 나갑니다
        struct Safe { }

        [Deadline(3)]                                        // 로봇은 3 s 안에 응답합니다
        [____________R<Armed, Robot.ArmedAck>]
        [____________R<End, Robot.Refused>]
        struct Arming { }

        [Idle(1)]                                            // 데드맨 임대: Robot이 보유합니다
        [l____________<(Console.Jog, Console.Heartbeat)>]
        [____________r<Robot.Pose>]
        [L____________<End, Console.Disarm>]
        struct Armed { }
    }

    (L____________, Robot.Status) status(Console.StatusQuery q);   // 워크플로 옆의 일회성 읽기
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![Console과 Robot 사이에 있는 Control의 Motion 상태 머신. Console이 Safe를 주도하며, Safe는 Console.Arm에서 Arming으로 갑니다. Robot이 Arming을 주도하며, Deadline(3)이 Arming을 제한합니다. Arming은 Robot.ArmedAck에서 Armed로 가거나 Robot.Refused에서 끝납니다. Console이 Armed를 주도합니다. Armed는 Console의 Jog와 Heartbeat, Robot의 Pose에서 제자리에 머물고, Console.Disarm에서 끝납니다. Robot이 Armed의 Idle(1) 임대를 보유합니다. 왼쪽 아래: Console의 생성된 송신기. 상태가 허용하는 pack마다 송신 메서드가 하나씩 있습니다. Safe에는 Arm이 있고, Arming에는 없으며, Armed에는 Jog, Heartbeat, Disarm이 있습니다. 점선 카드는 Safe에 Jog용 메서드가 없음을 보여 줍니다. 가운데 아래: Safe에서 Jog를 보내면 나가기 전에 DISCARDED_BYSTATE로 거부됩니다. 피어가 여는 두 번째 Motion은 연결을 중단시킵니다. 두 번째 로컬 Acquire는 null을 반환합니다. epoch는 이전 상태의 늦은 pack을 버립니다. 오른쪽 아래: Armed 상태에 있는 Robot의 타임라인. Jog와 Heartbeat 틱이 오고, 그다음 1초 동안 침묵이 이어집니다. 그러면 OnDeadline이 발생하고, 사용자 코드가 안전 정지를 수행하며, 연결은 열린 채로 유지됩니다. 받은 pack만 계산에 들어갑니다.](docs/img/readme-guarded-workflow.ko-KR.svg)


**런타임에서.**

- **두 호스트가 같은 상태 머신을 실행합니다.** 각 상태에는 생성된 송신기가 있습니다. 이 송신기에는 그 상태에서 이 호스트가
  보낼 수 있는 pack에 대해서만 송신 메서드가 있습니다. 콘솔에서 `Safe` 상태의 송신기에는 `Arm` 송신 메서드가 있고 `Jog` 송신
  메서드는 없습니다.
- **각 상태가 자기 pack을 지킵니다.** 사용자 코드가 그래도 `Jog`를 보내면, 생성된 코드가 그 pack을 나가기 전에 거부합니다
  (`DISCARDED_BYSTATE`). 도착한 예상하지 못한 ID는 수신기의 오류 처리기로 갑니다. 상태를 주도하는 쪽만 그 상태를 다음 상태로
  옮길 수 있습니다. 4비트 epoch가 늦은 pack을 버립니다.
- **인스턴스마다 타이머.** `[Deadline(3)]` 특성은 한 인스턴스가 `Arming` 상태에 머무는 시간을 제한합니다. 로봇은 `Armed` 상태를
  주도하지 않으므로 `[Idle(1)]` 임대를 보유합니다. 1초 동안 `Jog` 또는 `Heartbeat`가 오지 않으면 `OnDeadline`이 발생하고,
  사용자 코드가 그 자리에서 축을 정지시키며, 연결은 열린 채로 유지됩니다.
- **숫자 하나가 링크마다 세션을 하나로 제한합니다.** `MaxActiveInstances => 1`이면 두 번째 로컬 `Acquire`는 `null`을 반환합니다.
  피어가 인스턴스를 하나 더 열면, 호스트는 그 피어를 적대적인 피어로 보고 연결을 중단합니다. 이 제한은 연결마다 적용됩니다.
  여러 콘솔에 걸친 규칙이 필요하면 `Check limit` 주입 지점에 코드를 작성하세요.

**동작하는 이유.** 워크플로는 명세 안에서 리뷰를 거친 산출물이며, 양쪽이 모두 이를 강제합니다. 두 복제본은 동기화 메시지 없이
같은 pack에서 상태를 바꿉니다. 타이머 비용은 인스턴스마다 필드 하나(`[Idle]` 특성이 있으면 두 개)이며, 타이머 객체는 없습니다.
흐름을 바꾸는 것은 프로토콜을 바꾸는 것이며, `.cs~` 영향 보고서는 그 변경이 영향을 미치는 호스트를 정확히 알려 줍니다.

**한계.**

- 타이머 단위는 초입니다. 상태를 주도하지 않는 쪽이 `[Idle]` 임대를 보유하므로, 어느 쪽이 주도할지 정하세요.
- 한 연결의 Actor는 서로 독립적입니다. “로그인 후에만” 같은 규칙이 필요하면 연결 자체의 Actor 안에 체인을 만드세요.
  `Check limit` 주입 지점에 규칙을 작성할 수도 있습니다.
- 프로토콜 계층은 인증된 하드웨어 안전 체인을 보완하지만, 그 체인을 교체하지는 않습니다.

→ MANUAL: [상태](MANUAL.ko-KR.md#states-the-phases-of-a-conversation) ·
[상태를 주도하는 쪽](MANUAL.ko-KR.md#the-side-that-leads-a-state) ·
[생성기가 Actor와 상태에 대해 만드는 것](MANUAL.ko-KR.md#what-the-generator-produces-for-actors-and-states) ·
[Deadline과 Idle](MANUAL.ko-KR.md#per-instance-timers-deadline-and-idle) ·
[인스턴스 열기와 그 한도](MANUAL.ko-KR.md#opening-an-actor-instance-and-its-limit) ·
[사용자 코드는 Actor 안에 있습니다](MANUAL.ko-KR.md#your-code-lives-in-the-actor) ·
[실제 상태 머신](MANUAL.ko-KR.md#a-real-state-machine-adhocs-communication-connection)

</details>

<a id="r15-ingest-straight-into-your-own-data-structures"></a>
### R15. 사용자 데이터 구조로 바로 수집

*적용 분야: 자체 행, 열, 로그를 가진 스토리지 엔진, 메트릭 저장소, 브로커 · 링 버퍼를 채우는 테스트 벤치 · 수백 개 연결의
카메라 클립과 크래시 덤프를 옮기는, RAM이 적은 게이트웨이.*

**문제.** 네트워크 계층은 각 메시지를 객체로 파싱하고, 그다음 사용자 코드가 그 객체를 실제로 쓰는 구조로 복사합니다. 그 결과
각 메시지가 두 번 복사되며, 두 모델을 같게 유지해야 합니다. 큰 페이로드는 메모리 안에서 통째로 만들어지며, 작은 장비에는 RAM이
충분하지 않습니다.

**직접 만들 때.**

- 메시지 클래스와 매퍼,
- 청크 분할 방식(“312개 중 17번째 부분”),
- 배포마다 조정하는 “최대 메시지 크기”.

**AdHoc.** 호스트를 추상 호스트로 표시하세요: 언어 마커 뒤에 `-` 기호를 넣으세요(`--` 기호는 동등성 메서드와 해시 메서드도
제거합니다). 그러면 각 pack이 사용자 객체 위의 인터페이스가 됩니다:

```csharp
/// <see cref='InJAVA'/>--                       // 추상: 사용자 코드가 데이터를 보유합니다
struct Engine : Host { }

class Block
{
    ulong                        sequence;
    [D(4096)] short[]            samples;        // 정확히 4096개 샘플: 와이어에 길이 없음
    [D(64), MinMax(0, 7)] byte[] channel_state;  // 8개 값: 항목당 3비트, 비트 패킹
}

class Capture                                    // 끝이 열려 있음: 시작할 때 길이를 알 수 없습니다
{
    ulong                    sequence;
    [S(500_000_000)] Stream  raw;                // 양쪽에서 상한 적용
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![두 줄. 위, 흐리게: 피해야 할 패턴. 소켓 버퍼가 파서를 거쳐 힙의 메시지 객체가 됩니다(복사 1). 그다음 매퍼를 거쳐 사용자 구조로 갑니다(복사 2). 이 경로 옆에는 메시지 전체 크기의 메모리 막대가 있습니다. 아래: 추상 호스트. Block이 1 KB 수신 버퍼를 지나갑니다. 한 번 채운 버퍼에는 sequence와 samples의 윈도 1이 들어 있고, 점선으로 표시된 다음 채우기가 윈도 2를 가져옵니다. 생성된 파서가 사용자 setter를 호출하므로, 데이터는 사용자 링 버퍼와 열로 바로 들어갑니다. X 표시된 생성된 Block 객체는 이 객체가 절대 만들어지지 않음을 보여 줍니다. 오른쪽: Stream인 Capture.raw. 길이 접두사가 붙은 청크로 표시되며, 길이 0으로 끝납니다. Capture.raw는 사용자 파일 데이터 싱크로 흘러갑니다. 시작할 때 길이를 알 수 없으며, 양쪽이 크기 상한을 검사합니다. 아래 띠: 각 연결에는 1 KB 송신 버퍼, 1 KB 수신 버퍼, 작은 파서 상태가 있으며, pack 크기와 관계없이 같습니다. 데이터 싱크가 가득 차면 소켓 읽기가 멈춥니다. 그 결과 읽지 않은 데이터는 네트워크에서 기다립니다. 3비트 상태 64개는 64바이트가 아니라 24바이트를 차지합니다.](docs/img/readme-ingest-direct.ko-KR.svg)


**런타임에서.**

- **필드 단위로 사용자 객체에.** 파서는 수신 버퍼를 디코딩하는 동안 사용자 setter를 호출하고, 직렬화기는 송신 버퍼를 채우는 동안
  사용자 getter를 호출합니다. 생성된 객체도 복사도 없습니다. 생성된 `_Allocator` 클래스에는 받는 pack마다 팩터리가 있습니다. 이
  팩터리가 사용자 객체를 선택합니다.
- **배열은 수신 버퍼의 윈도로 옵니다.** 1바이트 요소는 버퍼 자체로, `samples` 필드는 온전한 요소 단위로, 3비트 상태는 8개씩
  온전한 묶음 단위로 옵니다. 사용자 코드는 각 윈도를 사용자 링 버퍼, 열, 파일로 바로 복사합니다.
- **끝이 열린 데이터는 Stream입니다.** `Capture.raw` 필드는 길이를 알기 전에 시작합니다. 런타임은 사용자 데이터 소스를 송신
  버퍼의 빈 부분으로 읽어 들이고, 도착하는 데이터를 사용자 데이터 싱크에 씁니다.
- **메모리는 연결마다 버퍼 두 개**와 작은 파서 상태뿐이며, pack 크기와 관계없이 같습니다. C#의 기본 버퍼는 1024바이트이며,
  보통 1-8 KB입니다. 데이터 싱크가 가득 차면 소켓 읽기가 멈춥니다: 읽지 않은 데이터는 메모리가 아니라 네트워크에서 기다립니다.

**동작하는 이유.** 모델은 하나이며, 아무것도 두 번 변환되지 않습니다. 같은 pack이 엔진에서는 추상이고 새 클라이언트에서는
구체일 수 있으며, 와이어의 바이트는 같습니다. 메모리 크기는 “연결 수 × 버퍼 두 개”로 계산합니다. 가장 큰 메시지 크기의 버퍼는
없으며, 청크 분할 코드도 작성하지 않습니다. 파일이나 데이터베이스 열에 있는 pack도 와이어에서와 같은 바이트를 가집니다.

**한계.** 처리기와 스트림 데이터 소스는 연결의 루프에서 실행되므로, 데이터 소스는 `Read` 호출에 빨리 응답해야 합니다. 무거운
작업은 다른 스레드로 옮기세요. 기본 팩터리는 예외를 발생시키므로, 받는 추상 pack마다 그 타입의 첫 pack이 도착하기 전에
팩터리를 지정하세요.

→ MANUAL: [추상: 사용자 코드가 데이터를 보유](MANUAL.ko-KR.md#abstract---your-code-holds-the-data) ·
[+ 또는 - 선택](MANUAL.ko-KR.md#choosing--or---generated-objects-or-your-own-structures) ·
[방향마다 버퍼 하나](MANUAL.ko-KR.md#the-runtime-model-one-buffer-per-direction) ·
[직렬화 경로의 메모리](MANUAL.ko-KR.md#memory-on-the-serialization-path) ·
[배열](MANUAL.ko-KR.md#arrays-constant-fixed-and-dynamic-length) ·
[데이터 소스, 데이터 싱크, 스트림의 끝](MANUAL.ko-KR.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[통로의 크기 상한](MANUAL.ko-KR.md#the-size-cap-of-a-conduit---sn)

</details>

<a id="r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port"></a>
### R16. 같은 포트의 내부 클러스터 프로토콜과 서버 메시

*적용 분야: 다른 브로커로 복제하는 브로커 · 가십을 교환하는 클러스터 노드 · 여러 노드를 쓰는 채팅 서버와 게임 서버.*

**문제.** 한 프로그램의 노드들이 서로 통신해야 합니다. 피어 프로토콜은 연결을 거는 노드용과 연결을 수락하는 노드용으로 두 번
작성되며, 두 번째 포트에서 실행됩니다. 한 소켓의 양 끝이 모두 대화를 열고, 이 대화들의 ID가 충돌합니다.

**직접 만들 때.**

- 인위적인 “프라이머리/레플리카” 역할,
- 자체 방화벽 규칙과 인증서를 가진 두 번째 리스너.

**AdHoc.** 같은 타입의 두 호스트를 연결하고, 클라이언트와 피어를 포트 하나 뒤에 두세요:

```csharp
/// <see cref='InJAVA'/>
struct Node : Host
{
    public class Append { long offset; [D(+4096)] string record; }
    public class Ack    { long offset; }
}

[ReceiveTimeout(30)]                                       // 사라진 피어는 30 s 안에 감지되고, 유휴 링크는 유지됩니다
interface InterNode : Connects<Node, Node>                // 자기 자신과 연결된 노드가 아니라 서로 다른 Node 프로세스 두 개
{
    [l____________<Node.Append>]                           // 연결을 건 노드가 복제합니다
    [____________r<Node.Ack>]                              // 연결을 수락한 노드가 확인 응답합니다
    struct Replicating { }
}

interface ClientNode : Connects<Client, Node> { /* 클라이언트 프로토콜 */ }
interface NodePort   : Multiplex<(ClientNode, InterNode)> { }   // Client의 바이트 -> ClientNode, Node의 바이트 -> InterNode
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![삼각형으로 놓인 세 프로세스 A, B, C. 각 프로세스는 호스트 Node의 같은 생성된 모듈입니다. InterNode 소켓이 프로세스의 각 쌍을 연결합니다. 각 소켓에서 연결을 거는 끝에는 L 표시(연결을 건 쪽)가 있고, 연결을 수락하는 끝에는 R 표시(연결을 수락한 쪽)가 있습니다. A는 B에 연결을 걸었고, C는 A와 B에 연결을 걸었습니다. 그 결과 A는 한 소켓에서는 왼쪽이고 다른 소켓에서는 오른쪽입니다. A-B 소켓에서 Append는 A에서 B로 흐르고, Ack은 반대로 돌아옵니다. Actor 인스턴스의 ID 공간은 A의 절반과 B의 절반으로 나뉩니다. 이 분할은 소켓이 연결될 때 한 번 일어나며, 각 pack에는 아무것도 더하지 않습니다. A의 바깥쪽에서는 A의 유일한 포트인 NodePort가 첫 바이트를 읽습니다. TypeScript Client는 Client의 바이트와 함께 와서 ClientNode로 갑니다. 다른 Node는 Node의 바이트와 함께 와서 InterNode로 갑니다. C에서는 클라이언트의 RoomEvent가 C의 로컬 방 그룹으로 팬아웃됩니다. 사용자 코드는 이 이벤트를 InterNode를 통해 A와 B로 전달하며, A와 B에는 각자의 방 그룹이 있습니다.](docs/img/readme-cluster-mesh.ko-KR.svg)


**런타임에서.**

- **양 끝에 모듈 하나.** 생성기는 한 호스트의 코드를 만들며, 이 코드가 `InterNode` 연결의 모든 pack을 보내고 받습니다. 연결을
  건 노드가 왼쪽이고, 연결을 수락한 노드가 오른쪽입니다. 그 결과 상태, RPC 역할, 헤더 방향의 의미가 유지됩니다.
- **ID 충돌 없음.** 한 소켓의 양 끝이 여는 대화는 절대 충돌하지 않으며, 이를 위해 각 pack에 더해지는 것은 없습니다.
- **포트 하나.** 포트의 소켓은 바이트 하나, 즉 연결을 거는 호스트의 mux id로 시작합니다. `Client`의 바이트는 `ClientNode` 연결을
  선택하고, `Node`의 바이트는 `InterNode` 연결을 선택합니다. 이 비용은 소켓마다 한 번 내며, pack마다 내지 않습니다.
- **생존 확인과 병렬 작업.** 링크에는 사용자 코드의 하트비트가 필요하지 않습니다: 유휴 링크에서는 생성된 `Pulse_` pack이 피어가
  계속 무언가를 받도록 보장합니다. 그 결과 연결의 `[ReceiveTimeout]` 시간 제한은 피어가 사라졌을 때만 만료됩니다. 군집
  Actor(`MaxActiveInstances => N`)는 각 피어 링크에서 최대 N개의 전송을 동시에 운반하며, 각 전송에는 자체 `[Deadline]` 특성이
  있습니다.

**동작하는 이유.** 피어 프로토콜은 한 번만 작성하며, 생성기도 한 번만 만듭니다. 역할은 연결을 건 쪽에서 정해집니다. 클라이언트와
피어는 리스너 하나와 인증서 하나를 공유하며, 각각 타입이 지정된 자체 연결을 가집니다. 채팅 노드는 방 이벤트를 로컬 멤버에게
팬아웃하고([R18](#r18-chat-and-collaboration-rooms-presence-turn-taking)), 그다음 `InterNode` 연결을 통해 다른 노드로 그 이벤트를
전달합니다.

**한계.** 호출자 역할만 하는 두 번째 호스트 타입을 만들지 마세요: 한 프로그램용으로 생성된 두 모듈은 같은 클래스 이름을 씁니다.
그룹은 한 프로세스 안에 있으므로, 노드 간 전달은 사용자 코드가 해야 합니다. 노드들이 릴레이를 통해서만 서로 닿을 수 있으면, 같은
모양의 가상 연결을 사용하세요: `VirtuallyConnects<Node, Node, Relay>`.

→ MANUAL: [같은 타입의 두 호스트 연결](MANUAL.ko-KR.md#connecting-two-hosts-of-one-type) ·
[다중화된 소켓의 첫 바이트](MANUAL.ko-KR.md#the-first-byte-of-a-multiplexed-socket) ·
[연결 시간 제한](MANUAL.ko-KR.md#connection-timeouts-transmittimeout-and-receivetimeout) ·
[동시성 모드](MANUAL.ko-KR.md#concurrency-modes) · [그룹화된 Actor](MANUAL.ko-KR.md#actors-of-many-connections-grouped)

</details>

<a id="r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing"></a>
### R17. 메타데이터로 라우팅하고 페이로드를 보지 않는 중간 계층: 감사와 추적

*적용 분야: 감사 기록과 증거 저장소 · 추적 · 테넌트별 라우팅과 보관 · 메시지를 메타데이터로 분류해 보관하고 보낸 그대로
유지해야 하는 모든 계층.*

**문제.** 각 메시지는 추적 ID, 테넌트와 함께 감사 로그로 가야 합니다. 감사 서비스는 테넌트를 찾으려고 각 메시지를 파싱하고,
저장하려고 메시지를 다시 직렬화합니다. 그 결과 저장된 바이트는 보낸 바이트와 같지 않습니다.

**직접 만들 때.**

- 감사기가 메시지마다 파싱하는 텍스트 봉투,
- 메시지 타입마다 복사해 넣은 추적 컨텍스트,
- schema가 바뀔 때마다 다시 빌드하는 감사기.

**AdHoc.** 세 가지 기능이 함께 동작합니다:

- 메타데이터를 위한 pack 헤더,
- 감사기가 페이로드를 원시 바이트로 보관하게 하는 trim,
- 크기가 작은 `DateTimeDef`.

각 부분은 MANUAL의 패턴이며, 이 해법은 이들을 결합합니다.

```csharp
class Seconds50Years : DateTimeDef                         // 2000-2050년의 모든 초를 4바이트로
{
    public DateTime min       => new(2000, 1, 1);
    public DateTime max       => new(2050, 1, 1);
    public TimeSpan precision => TimeSpan.FromSeconds(1);
}
interface FromService : IfSendingFrom<Service, ServiceToAuditor> { }
interface FromAuditor : IfSendingFrom<Auditor, AuditorToInvestigator> { }

public class AuditRecord { Seconds50Years at; [ToStream<FromService>]   public Payment payment; }   // 감사기는 바이트를 보관합니다
public class Evidence    {                    [FromStream<FromAuditor>] public Payment payment; }   // 재생되며 다시 타입이 지정됩니다

interface ServiceToAuditor : Connects<Service, Auditor>
{
    class AuditMeta : HeaderFor<AuditRecord>                // 메타데이터: 페이로드보다 먼저 읽힙니다
    {
        public ulong        trace_id;
        public uint         tenant;
        [MinMax(0, 7)] byte severity;                       // 3비트
    }

    [l____________<AuditRecord>]
    struct Start { }
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![와이어 위의 AuditRecord 하나를 띠로 표시한 그림. 맨 앞은 pack ID입니다. 그다음 AuditMeta 헤더가 trace_id 64비트, tenant 32비트, severity 3비트로 비트 패킹되어 옵니다: 99비트가 13바이트에 들어갑니다. 그다음 4바이트 타임스탬프와 null 비트 1바이트가 옵니다. 마지막은 payment로, 길이 접두사가 붙은 청크에 담긴 빗금 친 불투명 바이트이며 길이 0으로 끝납니다. 헤더 뒤의 점선은 페이로드를 파싱하기 전에 OnReceiving이 실행되는 위치를 보여 줍니다. 아래에는 호스트 세 개가 있습니다. Service는 타입이 지정된 Payment 카드를 가지고 AuditRecord를 보냅니다. Auditor에는 Payment 타입도 파서도 없습니다. Auditor는 사용자 코드가 테넌트에 따라 선반을 선택하게 하고, 바뀌지 않은 빗금 바이트를 그 선반에 놓습니다. 같은 바이트가 Evidence(FromStream)으로 Investigator에게 갑니다. Investigator의 생성된 파서는 이 바이트를 다시 타입이 지정된 Payment 카드로 바꿉니다. 괄호가 두 카드를 잇습니다: 같은 바이트, 같은 Payment, 바이트 단위로 같은 증거.](docs/img/readme-audit-headers.ko-KR.svg)


**런타임에서.**

- **pack 바깥의 메타데이터.** 헤더 필드는 연결에 있으며, `send` 메서드는 연결 인수 앞에서 헤더 필드 값을 받습니다. 그 결과
  pack에는 추적 필드가 없으며, pack 객체 하나가 서로 다른 메타데이터와 함께 나갈 수 있습니다.
- **먼저 읽기.** 와이어는 pack ID, 그다음 헤더 비트(64 + 32 + 3 = 99비트, 13바이트로 올림), 그다음 페이로드를 운반합니다.
  감사기의 `OnReceiving` 후크는 페이로드를 파싱하기 전에 실행되며, 사용자 코드는 그 후크에서 테넌트와 추적 ID를 읽습니다.
- **바이트로 보관.** payment가 와이어에서 다음 차례가 되면, 사용자 코드는 데이터 싱크(그 테넌트의 파일이나 행)를 반환합니다.
  런타임은 바이트가 도착하는 대로 데이터 싱크에 쓰며, 청크 프레이밍이 파싱 없이 끝을 표시합니다.
- **바이트로 재생.** `Evidence` pack의 경우 감사기가 저장된 바이트를 제공하고, 조사기가 그 바이트로 타입이 지정된 `Payment`
  객체를 만듭니다. 이 `Payment` 객체는 서비스가 보낸 것과 정확히 같습니다.

**동작하는 이유.** 감사되는 각 pack은 추적 정보와 테넌트를 운반하며, pack 타입은 바뀌지 않습니다. 헤더 비트의 비용은 정확히 그
비트 폭입니다. 감사 계층은 schema를 모르며 바이트를 있는 그대로 보관합니다: 새 인코딩이 증거를 바꿀 수 없습니다. 감사기의 생성된
코드에는 `Payment` 타입이 없습니다. `Payment` 타입에 새 필드가 생겨도 감사기를 바꾸거나 다시 빌드하지 않습니다. 이미 저장된
바이트는 이전 레이아웃을 유지합니다.

**한계.**

- 헤더 필드는 고정 크기의 원시 타입 값 하나입니다. nullable일 수는 없지만 `[MinMax]` 특성을 가질 수 있습니다. 헤더 필드 이름은
  모든 헤더에 걸쳐 고유해야 합니다.
- 받은 헤더 객체는 수신 버퍼 위의 뷰입니다. 필요한 값은 복사하세요.
- 감사기는 `AuditRecord.payment` 필드를 가져오는 각 구간에서 그 필드를 원시 바이트로 받아야 합니다(호스트와 방향마다 와이어 형식
  하나).
- 저장된 바이트는 그 바이트를 쓸 때 사용한 레이아웃으로만 디코딩됩니다. 아카이브를 계속 읽을 수 있어야 하는 동안에는 `Payment`
  타입을 바꾸지 마세요.

→ MANUAL: [pack 헤더](MANUAL.ko-KR.md#pack-headers-headerfor) ·
[생성기가 헤더에 대해 만드는 것](MANUAL.ko-KR.md#what-the-generator-produces-for-headers) ·
[와이어에서의 헤더](MANUAL.ko-KR.md#headers-on-the-wire) · [헤더 필드 규칙](MANUAL.ko-KR.md#rules-for-header-fields-and-names) ·
[세 가지 trim](MANUAL.ko-KR.md#the-three-trims-and-who-holds-what) · [저장 후 재생](MANUAL.ko-KR.md#store-and-replay-with-trims) ·
[호스트와 방향마다 와이어 형식 하나](MANUAL.ko-KR.md#one-wire-form-per-host-and-direction) ·
[DateTimeDef](MANUAL.ko-KR.md#datetimedef-a-moment-within-a-declared-range) · [trim의 함정](MANUAL.ko-KR.md#trim-pitfalls)

</details>

<a id="r18-chat-and-collaboration-rooms-presence-turn-taking"></a>
### R18. 채팅과 협업: 방, 접속 상태, 교대

*적용 분야: 채팅방과 지원 데스크 · 리뷰 단계가 있는 공동 편집기 · 멀티플레이어 로비 · 사람들이 공유 공간에 참여하고 교대로
행동하는 모든 앱.*

**문제.** 앱에는 방, 접속 상태, 입력 중 표시, 양쪽에서 하는 편집이 필요합니다. 아무도 편집할 수 없는 리뷰 단계도 필요합니다.
연결이 끊긴 뒤에도 사용자가 유령으로 온라인에 남고, 재연결할 때 메시지가 사라지거나 중복됩니다.

**직접 만들 때.**

- 연결이 끊길 때 정리하는 멤버십 집합,
- 접속 상태 정리기,
- 확인 응답과 중복 제거,
- 각 처리기의 “리뷰 중인가?” 검사.

**AdHoc.** 방은 임대를 가진 그룹화된 Actor이고, 교대는 상태 머신이며, 메시지는 전달 보장 구간으로 갑니다:

```csharp
[Resumable(10 * 60)]                                       // 끊긴 멤버는 제거되지 않고 10분 동안 일시 중단됩니다
interface Talk : Connects<Member, Hub>
{
    // 로그인(처리기가 identify 또는 reclaim을 호출하는, 연결 자체의 상태)은 생략했습니다
    [Idle(60)]                                             // 접속 상태: 60 s 동안 조용한 멤버는 해제됩니다
    [Grouped]                                              // 허브가 모든 연결의 멤버를 방으로 모읍니다
    interface Room : Actor
    {
        int Actor.MaxActiveInstances => 8;                 // 멤버당 열린 방 최대 8개

        [L____________<Inside, Member.Join>]
        struct Start { }

        [l____________<(Member.Say, Member.Typing, Member.Here)>]   // 멤버의 pack은 임대를 갱신합니다
        [____________r<(Hub.Said, Hub.Presence)>]                   // 허브의 푸시는 갱신하지 않습니다
        [L____________<End, Member.Leave>]
        struct Inside { }
    }

    interface Edit : Actor                                 // 교대
    {
        int Actor.MaxActiveInstances => 5;

        [_____lr_____<(TextInsert, TextDelete, CursorMove)>]   // 양쪽이 편집합니다
        [L____________<Reviewing, Member.FinalizeDoc>]         // 멤버만 확정합니다
        struct Editing { }

        [____________R<Editing, (Hub.Approved, Hub.NeedsChanges)>]   // 허브만 결정합니다
        struct Reviewing { }
    }

    interface FromMember : Resumable<Member, Member.Say> { }       // 메시지는 한 번, 순서대로 도착합니다. Typing은 저널에 기록되지 않습니다
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![왼쪽은 Hub. Connection.Groups에 방 #general과 #design이 나열됩니다. 각 방은 prev와 next로 연결된 멤버 인스턴스의 체인이며, 맨 앞에 그룹 자체의 잠금이 있습니다. #general 맨 앞의 Said 하나는 멤버마다 큐에 넣은 사본 하나로 팬아웃됩니다. 송신은 pack을 큐에 넣기만 하므로, 느린 멤버가 다른 멤버의 속도를 정하지 않습니다. 멤버 M3의 인스턴스는 두 방을 떠나 메모로 갑니다. 메모에는 인스턴스가 끝나면 스스로 방을 떠난다고 쓰여 있습니다. 인스턴스는 상태 머신의 Leave로 끝나거나, Say, Typing, Here 없이 60 s가 지난 뒤 Idle(60)으로 끝납니다. 인스턴스는 세션이 끝날 때도 끝나며, 이는 소켓을 잃은 뒤의 일시 중단 대기가 지난 다음입니다. 메모에는 이렇게도 쓰여 있습니다: Release, 유령 없음, 정리기 없음. 오른쪽: Edit 상태 머신. 멤버가 Editing을 주도합니다. Editing은 양쪽의 TextInsert, TextDelete, CursorMove에서 제자리에 머물고, FinalizeDoc에서 Reviewing으로 갑니다. 허브가 Reviewing을 주도하며, Reviewing은 Approved 또는 NeedsChanges에서 되돌아갑니다. Reviewing에서 X 표시된 TextInsert는 나가기 전에 DISCARDED_BYSTATE로 거부됩니다. 아래 띠: Say는 전달 보장 구간이며, 소켓을 잃어도 한 번, 순서대로 전달됩니다. Typing은 저널에 들어가지 않습니다. Resumable(10 * 60)에서는 식별된 멤버의 소켓이 끊기면 그 멤버는 일시 중단되고 방을 유지합니다.](docs/img/readme-chat-rooms.ko-KR.svg)


**런타임에서.**

- **연결을 가로지르는 방.** `Join` 처리기는 인스턴스를 그 방의 그룹에 넣습니다(O(1), 할당 없음). `Connection.Groups`에 방이
  나열됩니다. 방을 순회하면 각 멤버의 큐에 `Said` pack이 하나씩 들어갑니다. 송신은 pack을 큐에 넣기만 하므로, 느린 멤버가 다른
  멤버의 속도를 정하지 않습니다.
- **접속 상태는 임대입니다.** 멤버가 `Inside` 상태를 주도하므로, 허브가 `[Idle(60)]` 임대를 보유합니다. 멤버의 pack만 임대를
  갱신하므로, 허브의 푸시는 사라진 멤버를 절대 살려 두지 않습니다.
- **유령 없음.** 인스턴스는 끝날 때 스스로 그룹을 떠납니다: `Leave` 뒤, `[Idle]` 뒤, 또는 연결이 닫힐 때입니다. 식별된 멤버의
  소켓이 끊기면 그 멤버는 일시 중단되고 방을 유지합니다. 멤버가 10분 안에 돌아오지 않으면 세션이 끝나고, 그 멤버의 인스턴스는
  모든 방을 떠납니다.
- **교대가 강제됩니다.** `Reviewing` 상태에서 생성된 코드는 `TextInsert` pack을 나가기 전에 거부합니다(`DISCARDED_BYSTATE`).
  로그인이 멤버를 식별한 뒤에는 소켓을 잃어도 각 `Say` pack이 한 번, 순서대로 도착합니다. 입력 중 표시는 저널에 들어가지 않습니다.

**동작하는 이유.** 멤버십과 접속 상태는 런타임이 이미 아는 수명 주기의 사실입니다. 그 결과 Actor 옆의 멤버십 테이블도, 정리기도,
연결이 끊길 때의 정리 코드도 필요하지 않습니다. 리뷰 규칙은 명세에 있으며, 양쪽이 모두 이를 강제합니다. 신뢰성은 pack마다
선택합니다.

**한계.** 그룹은 한 프로세스 안에 있으므로, 여러 노드를 쓰는 채팅은 노드 사이에서 전달해야 합니다
([R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port)). 전이는 항상 한쪽에 속합니다: `_____lr_____` 분기
특성은 양쪽에 제자리 pack만 줍니다. `SwapHosts`는 연결 자체의 상태만 복사하며, 명명된 Actor는 복사하지 않습니다. 봇이 멤버 역할을
하면, 봇은 자체 연결에 `Room` Actor와 `Edit` Actor를 선언합니다.

→ MANUAL: [상태 머신 예제](MANUAL.ko-KR.md#worked-state-machine-examples) ·
[그룹화된 Actor](MANUAL.ko-KR.md#actors-of-many-connections-grouped) ·
[Deadline과 Idle](MANUAL.ko-KR.md#per-instance-timers-deadline-and-idle) ·
[Actor 인스턴스가 끝나는 방식](MANUAL.ko-KR.md#how-an-actor-instance-ends) ·
[연결을 잃어도 세션 유지](MANUAL.ko-KR.md#keeping-a-session-across-a-lost-connection) ·
[전달 보장 구간 선언](MANUAL.ko-KR.md#declaring-a-guaranteed-leg) ·
[연결 구성과 SwapHosts](MANUAL.ko-KR.md#composing-connections-and-swaphosts)

</details>

<a id="r19-live-video-and-audio-that-stop-for-an-urgent-command"></a>
### R19. 긴급 명령을 위해 멈추는 라이브 비디오와 오디오

*적용 분야: 운영자에게 비디오를 스트리밍하는 드론과 로봇 · 인터폰과 현장 카메라 · 명령 및 경보와 링크 하나를 공유하는 모든 끝없는
미디어 피드.*

**문제.** 드론은 링크 하나로 운영자에게 비디오를 스트리밍합니다. 같은 링크가 드론의 경보(배터리 부족, 장애물)를 발생하는 즉시
운반하고, 운영자의 명령(착륙, 귀환)을 바로 운반해야 합니다. 그러나 끝없는 스트림은 그 뒤의 모든 데이터를 막으므로, 팀들은 제어용
두 번째 채널을 열고 두 채널을 동기화된 상태로 유지합니다.

**직접 만들 때.**

- 비디오를 청크로 자르는 프레이밍 계층,
- 청크 사이에 제어 메시지를 넣는 우선순위 방식,
- 반대쪽에서 하는 재조립,
- 또는 자체 재연결 로직을 가진 별도 제어 소켓.

**AdHoc.** 피드는 `Stream` 세그먼트의 시퀀스입니다. 세그먼트는 사용자 데이터 소스가 끝내라고 할 때 끝납니다:

```csharp
/// <see cref="InCS"/>
struct Drone : Host
{
    [S(64_000_000)] public class VideoSegment : Stream { }  // 끝없는 피드의 세그먼트 하나, 최대 64 MB

    public class Alert                                       // 긴급: 두 세그먼트 사이에 나갑니다
    {
        byte code;
        [MinMax(0, 100)] byte battery;
    }
}

/// <see cref="InTS"/>
struct Operator : Host
{
    public class Command { [MinMax(-100, 100)] sbyte pitch; [MinMax(-100, 100)] sbyte roll; }
    public class Land { }                                    // 긴급 명령
}

interface Link : Connects<Operator, Drone>
{
    [l____________<(Operator.Command, Operator.Land)>]
    [____________r<(Drone.VideoSegment, Drone.Alert)>]
    struct Flying { }
}
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![연결 하나의 타임라인. 시간은 왼쪽에서 오른쪽으로 흐르며, 왼쪽의 Drone(C#)과 오른쪽의 Operator(TypeScript) 사이의 연결입니다. 위 레인은 Drone에서 Operator로 가며, 한 번에 pack 하나씩 갑니다: VideoSegment pack이 청크 셀의 줄로 표시됩니다. 각 줄은 0 종료 표시로 닫힙니다. 두 번째 세그먼트 동안 send(Alert) 호출이 Alert pack을 큐에 넣습니다. 다음 Read가 0을 반환하므로, 세그먼트는 주황색 종료 표시와 함께 일찍 끝납니다. 소켓 버퍼 하나 정도 뒤에 주황색 Alert pack이 나갑니다. 그다음 새 VideoSegment가 피드를 이어 갑니다. 아래 레인은 Operator에서 Drone으로 가며, 자체 루프에서 동작합니다: 세그먼트가 아직 반대 방향으로 가는 동안 Command pack과 긴급한 주황색 Land pack이 건너갑니다. 메모: 세그먼트는 [S(64_000_000)]이 붙은 명명된 Stream pack입니다. 세그먼트는 청크로 나뉘고, 시작할 때 길이를 알 수 없으며, 어느 바이트에서든 끝날 수 있습니다. 피드에는 끝이 없습니다: 세그먼트 뒤에 세그먼트가 이어집니다. 절단 지점은 디코더가 이어서 처리할 수 있는 곳입니다(프레임 또는 프레임 그룹). 비행 길이와 관계없이 메모리는 연결마다 소켓 버퍼 두 개로 유지됩니다.](docs/img/readme-media-pause.ko-KR.svg)


**런타임에서.**

- **크기가 제한된 세그먼트로 나뉜 끝없는 피드.** `VideoSegment`는 명명된 `Stream` pack입니다. 이 pack은 청크로 나뉘고, 시작할 때
  길이를 알 수 없으며, 세그먼트 하나는 최대 64 MB입니다. 비행 내내 세그먼트 뒤에 세그먼트가 이어집니다. 각 세그먼트는 같은 소켓
  버퍼를 지나가며, 어떤 세그먼트도 메모리에 통째로 보관되지 않습니다.
- **어느 바이트에서든 멈춤.** `Stream`은 데이터 소스가 끝내라고 할 때 끝납니다. 다음 `Read` 호출이 0을 반환하면 런타임이 2바이트
  종료 표시를 쓰고, 수신기는 세그먼트의 모든 바이트를 유지합니다. 송신기는 한 번에 pack 하나를 쓰므로, 큐에서 세그먼트 뒤에 있던
  pack(`Alert`)이 다음에 나갑니다. 이 pack은 대략 소켓 버퍼 하나 분량의 바이트 안에 나가며, 그다음 `VideoSegment` pack이 피드를
  이어 갑니다.
- **명령은 비디오를 절대 기다리지 않습니다.** 수신 방향과 송신 방향은 별도 루프에서 실행됩니다. `Land` pack은 운영자에서 드론으로,
  반대 방향으로 가므로 큐에서 세그먼트 뒤에 절대 기다리지 않습니다.
- **수신기는 완전한 항목을 받습니다.** 각 세그먼트는 사용자 데이터 싱크(디코더, 녹화기)로 흘러 들어가고 일반적인 스트림 끝으로
  닫힙니다. 각 `Alert` pack은 두 세그먼트 사이에 타입이 지정된 pack으로 도착하며, 드론이 보낸 순서를 따릅니다.

**동작하는 이유.** 비디오, 경보, 명령은 연결 하나, 세션 하나, 상태 머신 하나를 공유합니다. 두 번째 소켓도, 우선순위 계층도, 재조립
코드도 필요하지 않습니다. 비행 길이와 관계없이 연결은 소켓 버퍼 두 개를 보유합니다.

**한계.**

- 세그먼트는 멈췄다가 같은 pack으로 이어지지 않습니다: 세그먼트는 끝나고, 피드는 다음 세그먼트에서 이어집니다. 그러므로 디코더가
  다시 시작할 수 있는 곳, 즉 프레임이나 프레임 그룹에서 세그먼트를 자르세요.
- 기다리는 `Read` 호출은 송신 방향 전체를 멈추므로, 데이터 소스는 인코더를 기다리면 안 됩니다. 준비된 데이터가 없으면 세그먼트를
  끝내세요.
- 비디오가 아니라 경보와 명령의 전달을 보장하세요. 보내는 쪽은 전달이 보장된 각 pack을 자기 저널에 복사합니다.

→ MANUAL: [긴급 pack을 위한 끝없는 스트림 일시 정지](MANUAL.ko-KR.md#pausing-an-endless-stream-for-urgent-packs) ·
[스트림 프레이밍](MANUAL.ko-KR.md#stream-framing---chunked-and-interruptible) ·
[런타임의 통로](MANUAL.ko-KR.md#a-conduit-at-runtime---sources-sinks-and-the-end-of-a-stream) ·
[명명된 통로 pack](MANUAL.ko-KR.md#named-conduit-packs) ·
[스레드: 수신 루프와 송신 루프](MANUAL.ko-KR.md#threads-the-receive-loop-and-the-transmit-loop)

</details>

<a id="r20-one-pack-many-recipients-no-copies"></a>
### R20. pack 하나, 수신자 여럿, 사본 없음

*적용 분야: 구독자마다 보내는 이벤트 · 한 모델의 장치마다 보내는 설정 · 플레이어마다 보내는 게임 틱 · 호스트가 한 번 만들어 많은
피어에게 보내는 모든 메시지.*

**문제.** 같은 메시지가 수백 개 피어로 갑니다. 메시지를 바이트 배열로 한 번 직렬화하고 그 배열을 각 소켓에 복사할 수 있지만, 이
방법은 수신자마다 메모리를 씁니다. 수신자마다 직접 직렬화할 수도 있지만, 이 방법은 작업과 코드를 중복시킵니다.

**직접 만들 때.**

- 미리 인코딩되고 참조 횟수를 가진 버퍼,
- 또는 피어마다 만드는 사본.

**AdHoc.** pack 객체를 하나 만들고 각 연결에서 보내세요:

```java
Tick tick = new Tick();                                    // 객체 하나, 한 번 채움
for( Watch w = WATCHERS.head; w != null; w = w.next )      // [Grouped] Actor가 모든 연결의 구독자를 모읍니다
    Watch.State.Live.ONE.transmitter.send( tick, w.connection, w );
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![사용자 코드가 Tick 객체 하나를 한 번 채우고 각 구독자 연결에서 보냅니다. 네 연결은 각각 송신 큐의 슬롯에 그 객체 하나에 대한 참조만 보유합니다. 노란 점선이 객체로 되돌아갑니다. 각 연결의 송신기는 자체 커서로 객체를 자기 송신 버퍼에 씁니다. 커서마다 위치가 다릅니다. 바이트는 Viewer 1부터 Viewer 4까지 이어서 갑니다. 객체는 절대 복사되지 않습니다. 메모: send는 큐에 참조를 넣으며 아직 아무것도 직렬화하지 않습니다. 각 연결이 OnSerialized에 도달할 때까지 객체를 바꾸지 마세요. Value Pack은 숫자이므로, 큐 슬롯마다 자체 사본을 받습니다.](docs/img/readme-fanout-one-object.ko-KR.svg)


**런타임에서.**

- **참조로 큐에 넣기.** `send` 메서드는 각 연결의 큐에 pack 참조를 넣고 반환합니다. 그 시점에는 아무것도 직렬화되거나 복사되지
  않습니다.
- **N번 읽고, 절대 복사하지 않음.** 소켓에 공간이 생기면 그 소켓의 송신기는 자체 커서로 pack을 객체에서 바로 자기 송신 버퍼로
  씁니다. 객체 하나가 연결 수와 관계없이 모든 연결에 쓰입니다.
- **느린 피어가 다른 피어를 늦추지 않습니다.** 각 연결은 자기 속도로 자기 큐를 비웁니다. 구독자 순회는 pack을 큐에 넣기만 합니다.

**동작하는 이유.** 수신자마다 드는 메모리는 메시지 사본이 아니라 큐 슬롯 하나입니다. 코드는 `send` 호출 루프 하나입니다.

**한계.**

- 객체는 마지막 연결이 그 객체를 쓸 때까지 공유됩니다. 각 연결이 pack의 `OnSerialized` 이벤트에 도달하기 전에는 객체를 바꾸거나
  다시 사용하지 마세요. 이벤트마다 새 객체를 만드세요.
- 데이터베이스 커서를 읽는 getter를 가진 pack은 한 번만 읽을 수 있으며 공유할 수 없습니다. `Stream` 필드를 가진 pack도
  마찬가지입니다.
- Value Pack은 숫자입니다: 각 큐가 자체 사본을 받으며, 이 사본에는 비용이 들지 않습니다.

→ MANUAL: [타입이 지정된 pack의 팬아웃](MANUAL.ko-KR.md#fan-out-of-a-typed-pack-one-object-many-queues) ·
[송신: 전송 계층이 바이트를 가져감](MANUAL.ko-KR.md#sending-the-transport-pulls-the-bytes) ·
[여러 연결의 Actor: Grouped](MANUAL.ko-KR.md#actors-of-many-connections-grouped)

</details>

<a id="r21-receive-store-and-broadcast-in-one-pass"></a>
### R21. 한 번의 패스로 수신, 저장, 브로드캐스트

*적용 분야: 이벤트를 기록하고 실시간으로 보여 주는 모니터링 백엔드 · 시장 데이터 허브 · 메시지를 저장하고 전달하는 채팅 서버 ·
받은 것을 보관하고 다시 보내는 모든 릴레이 호스트.*

**문제.** 호스트는 데이터 소스에서 이벤트를 받아, 각 이벤트를 데이터베이스에 쓰고 실시간 구독자에게 푸시합니다. 단순한 구현은
이벤트를 객체로 디코딩하고 값을 데이터베이스 명령으로 복사합니다. 그다음 구독자마다 한 번씩 객체를 다시 인코딩합니다.

**직접 만들 때.**

- 디코더,
- 데이터베이스로 가는 매핑 계층,
- 인코더,
- 자체 메모리 관리를 가진 팬아웃 큐.

**AdHoc.** 런타임은 들어오는 pack을 디코딩하는 동안 그 pack의 바이트를 캡처하며, 모든 구독자가 이 캡처 하나를 받습니다.
이 예제에서는 시장 데이터 허브가 거래소의 체결을 저장하고 트레이더에게 전달합니다(C#):

```csharp
_Allocator.DEFAULT.new_Exchange_Trade = receiver =>
{
    Feed.ONE.PrepareBroadcastIfAnySubscriber(receiver, Trade.__id_);   // 누군가 구독 중일 때만 캡처합니다
    return pool.Acquire();                                             // 추상 pack: setter가 DB 명령을 채웁니다
};

// pack이 도착했을 때
try     { insert.ExecuteNonQuery(); }                     // 값은 이미 명령의 매개 변수에 들어 있습니다
catch( Exception e ) { Console.WriteLine(e.Message); }
finally { Feed.ONE.Broadcast(conn.receiver); }            // 캡처 하나를 모든 구독자의 큐에 넣습니다
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![Source가 전달 보장 구간으로 Hub 호스트에 pack을 보냅니다. 디코더는 수신 버퍼를 한 번 지나갑니다. 디코더는 사용자 setter를 호출하며, setter는 값을 데이터베이스 명령의 매개 변수에 바로 넣습니다. insert는 OnReceived에서 실행됩니다. 디코더는 읽는 바이트를 풀에서 가져온 BytesCopy.InMemory에 한 번 캡처하기도 합니다. 이 캡처는 pack 본문을 담으며 참조 세 개를 가집니다. insert 뒤에 Broadcast(receiver)가 캡처 하나를 각 구독자의 큐에 넣습니다. 각 구독자의 송신기는 자체 커서로 캡처를 복사해 Subscriber 1, 2, 3으로 보냅니다. Subscriber 4의 큐는 가득 차 있으므로, Subscriber 4는 이 이벤트를 놓치지만 구독은 유지되며, 아무도 기다리지 않습니다. 구독자가 없으면 캡처도 없습니다. pack은 절대 다시 인코딩되지 않습니다. 아래 타임라인은 단계를 보여 줍니다: pack 도착, 디코딩과 캡처, OnReceived insert, Broadcast, 각 구독자 송신. 마지막 구독자가 캡처를 풀에 돌려줍니다. 저장 후 전달.](docs/img/readme-store-broadcast.ko-KR.svg)


**런타임에서.**

- **바이트를 한 번 지나감.** 이 pack은 [구현이 없는 pack](#packs-without-implementation-straight-into-your-own-structures)입니다.
  디코더는 데이터베이스 명령의 매개 변수에 바로 쓰는 setter를 호출합니다. 디코더는 읽는 수신 버퍼의 각 부분을 캡처에도 복사합니다.
  객체도, 매핑 계층도, 두 번째 디코딩도 없습니다.
- **다시 인코딩하지 않음.** `Broadcast` 메서드는 캡처한 바이트를 각 구독자의 큐에 줍니다. 각 송신기는 자체 커서로 그 바이트를 자기
  송신 버퍼에 복사합니다.
- **듣는 구독자가 없으면 비용도 없음.** 구독자가 없으면 런타임은 캡처를 만들지 않습니다.
- **느린 구독자는 이벤트를 놓치고, 아무도 기다리지 않습니다.** 브로드캐스트는 절대 블록하지 않습니다. 구독자의 큐가 가득 차 있으면
  그 구독자는 그 이벤트를 받지 못하지만, 구독은 유지됩니다. 데이터 소스와 다른 구독자는 계속 진행합니다. 저장소가 아무것도 놓치지
  않도록, 호스트*로 들어오는* 구간을 전달 보장 구간으로 만드세요.

**동작하는 이유.** 호스트는 저장소로 한 번 디코딩하고 다시 인코딩하지 않습니다. 구독자마다 드는 비용은 소켓 버퍼로 하는 바이트
복사 한 번입니다.

**한계.**

- 구독자는 pack이 완전히 도착하고 호스트가 그 pack을 저장한 뒤에만 pack을 받습니다: 저장 후 전달.
- 캡처는 가장 느린 구독자가 보낼 때까지 pack 본문 전체를 풀에서 가져온 배열 하나에 보관합니다.
- 구독자의 연결은 같은 pack을 운반해야 합니다(그 연결 자체의 헤더는 허용됩니다).
- `finally` 블록에서 `Broadcast` 메서드를 호출하세요: 이 호출은 캡처 슬롯도 비웁니다.
- `Stream` 필드나 변환 체인이 있는 pack은 캡처되지 않습니다. Value Pack을 팬아웃하려면 송신 루프를 사용하세요.

→ MANUAL: [받은 pack의 브로드캐스트](MANUAL.ko-KR.md#broadcast-of-a-received-pack-the-bytes-captured-once) ·
[한 pack을 여러 연결로](MANUAL.ko-KR.md#one-pack-to-many-connections) ·
[구현 한정자](MANUAL.ko-KR.md#implementation-modifiers-who-holds-the-data) ·
[전달 보장 구간 선언](MANUAL.ko-KR.md#declaring-a-guaranteed-leg)

</details>

<a id="r22-serial-links-that-recover-after-a-damaged-byte"></a>
### R22. 손상된 바이트 뒤에도 복구되는 직렬 링크

*적용 분야: 컨트롤러와 센서로 가는 UART 및 RS-485 링크 · 무선 모뎀 · 자체 프레이밍이 없는 모든 바이트 스트림.*

**문제.** 직렬 회선은 메시지가 아니라 바이트를 전달합니다. 회선의 간섭이 바이트 하나를 바꾸거나, 버퍼 오버런이 바이트 하나를
잃게 합니다. 그러면 표시가 없는 프로토콜은 위치를 잃습니다. 누군가 링크를 재설정할 때까지 오류 뒤의 모든 데이터는 쓸모없는
데이터입니다.

**직접 만들 때.**

- 시작 바이트와 바이트 스터핑,
- CRC와 재동기화를 위한 상태 머신,
- CRC가 도착하기 전에는 메시지를 처리하면 안 되는 디코더.

**AdHoc.** 런타임 클래스 두 개가 생성된 연결과 포트 사이에 들어갑니다.

```csharp
var rx = new AdHoc.Connection.Receiver.Framing(connection.receiver);        // 생성된 수신기 앞
var tx = new AdHoc.Connection.Transmitter.Framing(connection.transmitter);  // 생성된 송신기 뒤

int n = port.Read(inBuffer, 0, inBuffer.Length);  if (0 < n) rx.Write(inBuffer, 0, n);
int m = tx.Read(outBuffer, 0, outBuffer.Length);  if (0 < m) port.Write(outBuffer, 0, m);
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

![손상된 바이트 뒤에도 복구되는 직렬 회선. 위: pack 하나마다 프레임 하나. 프레임은 표시 FF로 시작하고, 그 뒤에 COBS 블록이 옵니다. 각 블록은 코드값 c로 시작합니다. 블록에는 pack ID, 다른 모든 연결과 같은 필드, 4바이트 CRC-32C가 들어 있습니다. 표시 뒤에는 0xFF 바이트가 오지 않습니다. 프레임은 pack보다 최대 6바이트 길고, 254바이트마다 최대 3바이트가 더해집니다. 가운데: 회선에 Status, Command, Status, Alarm 프레임이 있고, 각 프레임은 FF로 시작합니다. 번개가 Command의 바이트 하나를 손상시킵니다: CRC_ERROR, 버려짐. 수신기는 다음 FF로 건너뛰므로 다음 Status는 손상 없이 도착합니다: CRC ok, 디스패치됨. 아래: 수신 경로는 UART 바이트, Receiver.Framing, 생성된 수신기, CRC 게이트, OnReceived를 거칩니다. COBS 인코딩은 제자리에서 제거되고, 바이트가 오는 동안 필드가 하나씩 디코딩됩니다. 처리기는 CRC가 일치할 때만 실행됩니다. 송신 경로는 send(pack), 생성된 송신기, Transmitter.Framing, UART 바이트를 거칩니다. 프레임 표시, COBS 코드값, CRC는 같은 버퍼 안의 그 자리에 기록됩니다. TypeScript를 제외한 모든 런타임에 이 프레이밍이 있습니다. 명세, Actor, pack은 TCP에서와 같습니다.](docs/img/readme-serial-framing.ko-KR.svg)


**런타임에서.**

- **pack 하나마다 프레임 하나.** 프레임에는 표시 `0xFF`, pack의 바이트, 4바이트 CRC-32C가 있습니다. COBS 인코딩은 프레임의
  바이트에서 모든 `0xFF`를 제거합니다. 프레임은 pack보다 최대 6바이트 길고, 254바이트마다 최대 3바이트가 더해집니다.
- **도착하는 동안 디코딩하고, 손상이 없을 때만 디스패치합니다.** 런타임은 바이트가 오는 동안 pack을 필드 단위로 디코딩합니다.
  그러나 `OnReceived` 처리기는 CRC가 일치한 뒤에만 실행됩니다. 따라서 깨진 pack은 사용자 코드에 절대 도달하지 않습니다.
- **다음 표시에서 복구.** 손상된 프레임은 자기 pack만 잃습니다. 수신기는 그 프레임을 버리고, 다음 `0xFF`로 건너뛰고, 다음
  pack을 평소처럼 받습니다. 오류(`CRC_ERROR`, `BYTES_DISTORTION`)는 교체할 수 있는 처리기로 갑니다.
- **다른 것은 바뀌지 않습니다.** 명세, Actor, 상태, pack은 호스트가 TCP에서 사용하는 것과 같습니다. 회선의 바이트만 다릅니다.
  프레이밍은 같은 버퍼 안의 제자리에서 동작합니다.

**동작하는 이유.** 직렬 링크는 TCP 링크와 같은 프로토콜, 같은 생성된 코드, 같은 상태 머신을 사용합니다. 프레이밍, CRC,
재동기화는 프로젝트가 아니라 몇 줄의 연결 코드입니다.

**한계.** TypeScript에는 없습니다. TypeScript 호스트는 TCP나 WebSocket이 바이트를 운반하는 곳에서 실행됩니다. CRC는 손상을
찾지만 복구하지는 않습니다. 버려진 pack은 전달 보장 구간에 있지 않으면 사라집니다. 각 pack은 자기 프레임의 비용을 냅니다.
표시 하나, CRC 4바이트, COBS 코드값입니다.

→ MANUAL: [직렬 링크와 빠른 복구: 프레이밍](MANUAL.ko-KR.md#serial-links-and-fast-recovery-framing) ·
[런타임의 연결](MANUAL.ko-KR.md#the-connection-at-runtime) ·
[전달 보장 구간 선언](MANUAL.ko-KR.md#declaring-a-guaranteed-leg)

</details>

<a id="r23-roles-and-rights-who-may-use-what-on-one-host"></a>
### R23. 역할과 권한: 한 호스트에서 누가 무엇을 사용할 수 있는가

*적용 분야: 직원용 콘솔 · 관리 도구 · 한 클라이언트 앱의 무료 등급과 유료 등급 · 연결이 열려 있는 동안 권한이 바뀌는 모든 곳.*

**문제.** 조회자, 편집자, 관리자가 콘솔 하나를 사용합니다. 연결의 상태는 pack을 *언제* 보낼 수 있는지 결정하지만, *누가* 보낼 수
있는지는 결정하지 않습니다.

**직접 만들 때.**

- 권한 테이블과 각 처리기 안의 조회,
- 받는 쪽 검사와 더 이상 일치하지 않게 되는 보내는 쪽 검사,
- 사용자 라이브러리를 확장하고 역할이 하나 더 필요한 라이브러리.

**AdHoc.** 역할은 명세 안의 열거형이고, 권한은 pack이 있는 곳에 씁니다. 나머지는 생성기가 만듭니다.

```csharp
[Role] enum Staff
{
    [Can<@Catalog>]                 Viewer,
    [Can<(SetPrice, Catalog.Item)>] Editor  = Viewer,           // Viewer보다 상위
    [Can<Finance>]                  Auditor = Viewer - Editor,  // Editor와 함께 부여 불가
                                    Admin   = Editor + Auditor,
                                    Writers = Editor | Admin,   // 명명된 집합
}

[Role(Staff.Admin)] (L____________, Done) wipe(Wipe req);       // Admin만 호출할 수 있는 RPC 메서드
```

```csharp
connection.roles_Staff = Desk.Staff.Editor;   // 로그인 뒤. 그 전에는 규칙이 걸린 모든 것이 거부됩니다
```

<details>
<summary>동작 방식, 동작하는 이유, 한계</summary>

**런타임에서.**

- **양쪽에서 정하는 권한.** 역할의 `[Can<…>]` 특성은 모든 Pack Set 식을 받습니다. pack, 범위, 태그 필터, 또는 권한을 빼앗는
  `X<…>`입니다. `[Role(…)]` 특성은 pack, Pack Set, Actor, RPC 메서드에 붙습니다. 역할은 하위 역할의 모든 권한을 가집니다.
- **비용이 거의 없는 조기 검사.** 받은 pack은 ID를 읽은 직후, 파싱이나 할당 전에 검사합니다. 보낼 pack은 큐에 들어가기 전에
  검사합니다. Actor 안에서는 Actor가 무엇이든 처리하기 전에 검사가 일어납니다. 각 검사는 상수와의 AND 하나입니다. 어떤 규칙도
  지정하지 않은 pack은 검사하지 않습니다.
- **모든 거부를 보고합니다.** 거부는 전송 계층의 실패 처리기로 갑니다(C에서는 pack, 그 ID, 역할과 함께). 역할이 받은 pack을
  허용하지 않으면 연결은 즉시 재설정됩니다. 역할이 송신을 허용하지 않으면 송신은 일어나지 않고 `send`는 false를 반환합니다.
  와이어는 바뀌지 않습니다. 권한은 절대 보내지 않습니다.
- **AdHocAgent가 매트릭스를 써 줍니다.** 번호 테이블의 pack 아래에 AdHocAgent가 누가 무엇을 사용할 수 있는지 씁니다. `●` 부여됨,
  `↑` 상하 관계에 따름, `✎` 변경자로 바뀜, `A ⨯ B` 함께 부여 불가.
- **고정 규칙이 아니라 기본값.** 각 검사는 호스트의 주입 지점 안에 있는 생성된 블록입니다. 조건을 추가하거나 반응을 바꿀 수
  있고, 스마트 병합이 그 변경을 유지합니다.
- **라이브러리는 라이브러리로 남습니다.** 다른 명세를 확장하는 명세는 역할을 추가하고, 권한을 주고 빼앗고, pack의 규칙을
  교체할 수 있습니다. 이를 위해 `[Modify<Staff>] enum`과 `[Role(…)] class M : Modify<Pack>`을 사용합니다. 가장 위 계층이
  우선합니다. 형제 두 개가 같은 권한을 수정하면 실행이 멈춥니다.

**동작하는 이유.** 권한은 pack 옆에 한 번 선언합니다. 양 끝은 모든 언어에서 같은 방식으로, AND 하나의 비용으로 권한을
검사합니다.

**한계.** 역할군 하나에는 역할이 최대 64개 있습니다. 역할은 인증이 아닙니다. 피어가 누구인지는 여전히 사용자의 로그인이 찾아야
합니다. 거부된 pack의 코드는 여전히 호스트 안에 있습니다. 클라이언트가 이 코드를 아예 가지면 안 된다면 클라이언트를 다른 호스트로
만드세요([R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages)). 검사는 pack의 필드가 아니라 pack ID를
봅니다. 따라서 내용에 대한 규칙은 처리기에 넣으세요.

→ MANUAL: [역할과 권한](MANUAL.ko-KR.md#roles-and-rights) · [Pack Set](MANUAL.ko-KR.md#pack-sets) ·
[주입 지점](MANUAL.ko-KR.md#injection-points) · [명세 재사용](MANUAL.ko-KR.md#reusing-descriptions)

</details>

<a id="r24-one-server-reached-through-cloudflare-and-directly"></a>
### R24. Cloudflare를 거쳐서도, 직접도 접속하는 서버 하나

**문제.** 브라우저는 CDN의 TLS, 주소, 보호를 이용하려고 CDN을 거쳐 들어오게 하고 싶습니다. 사용자 자신의 호스트와 휴대폰은
직접 들어오게 하고 싶습니다. CDN은 홉을 하나 더하고, CDN까지의 회선이 나쁠 수 있기 때문입니다. 보통 이를 위해서는 포트 두 개,
구성 두 개, 앞단의 TLS 프록시가 필요합니다.

**직접 만들 때.**

- 직접 경로의 TLS를 종료하는 nginx, 그리고 그 뒤에서 TLS 없이 수신 대기하는 애플리케이션,
- CDN에서 오는 데이터를 위한 두 번째 리스너.

TLS가 종료되는 경로상의 모든 지점에서 데이터는 평문입니다.

**AdHoc.** 포트 하나가 두 경로를 모두 처리합니다. 각 연결마다 연결이 오는 주소가 TLS 사용 여부를 결정하고, 두 경로 모두에서
안쪽에서는 Noise가 실행됩니다.

```java
final Chain tls = new Chain( ).tlsServer( certificateChainPem, keyPem );
server.chooseChain = address -> cloudflare( address ) ? null : tls; // Cloudflare가 TLS를 스스로 종료했음. 그 밖의 모두는 우리 TLS를 받음
                                                                    // 연결의 [Noise]는 두 경로 모두에서 안쪽에서 실행됨
```

```java
client.connect( URI.create( "wss://cf.example.com/" ), 5000, onConnected );          // Cloudflare를 거쳐서
client.connect( URI.create( "wss://direct.example.com:8443/" ), 5000, onConnected ); // 직접
```

<details>
<summary>동작 방식과 한계</summary>

**런타임에서.** 서버는 바이트를 하나 읽기 전에 체인을 선택합니다. TLS가 없는 연결은 TLS 비용을 전혀 내지 않고, TLS를 사용하지
않는 호스트는 암호화 라이브러리를 로드하지 않습니다. Cloudflare는 암호화된 바이트를 운반하고 키를 가지지 않습니다.
`[Resumable]` 세션은 다음 소켓의 경로에서 계속됩니다. Cloudflare를 거치든 직접이든 마찬가지입니다. 이는 모든 언어에서
같습니다.

**한계.**

- TLS 1.3은 연결 도중에 끌 수 없으므로 서버는 연결이 열릴 때 한 번 선택합니다.
- Cloudflare 목록에 있는 주소는 연결이 Cloudflare를 거쳐 왔다는 것만 보여 주고, 이 주소들은 Cloudflare의 모든 고객에게
  사용됩니다. 그러므로 그곳에서 보호를 제공하는 것은 목록이 아니라 Noise입니다.
- 서버는 방문자의 주소가 아니라 Cloudflare의 주소를 봅니다.
- 주소 목록은 사용자가 직접 관리해야 합니다.
- Cloudflare를 거칠 수 있는 것은 WebSocket뿐입니다.

→ MANUAL: [Cloudflare를 거쳐서, 그리고 직접](MANUAL.ko-KR.md#through-cloudflare-and-directly) · [구성 고르기](MANUAL.ko-KR.md#choosing-a-configuration)

</details>

<a id="capabilities"></a>
## 기능

각 기능은 명세 안의 선언 몇 개이거나, 생성된 코드가 그 위에서 실행되는 런타임의 속성입니다. 각 카드는 그 기능이 제공하는 것을
설명하고, 더 많은 정보로 연결합니다.

- 그 기능을 보여 주는 위의 섹션,
- 그 기능을 사용하는 [바로 쓰는 해법](#ready-solutions),
- 그 기능을 자세히 설명하는 [MANUAL.md](MANUAL.ko-KR.md)의 장.

![각 기능이 작용하는 곳. 그림은 사다리이고, 가로대는 파이프라인, 프로젝트, 호스트, 연결, Actor-상태-분기, pack, 필드, 와이어 바이트, 런타임입니다. 번호가 붙은 기능 칩은 그 기능이 작용하는 가로대 옆에 있습니다. 파이프라인: 1 명세 하나, 18 영향 보고서, 20 AdHocAgent, 21 배포, 22 AdHoc Observer. 프로젝트: 16 식별, 19 재사용, 5 구성과 Pack Set. 호스트: 6 호스트, 17 발전, 15 다중화. 연결: 8 세션과 UDP, 14 가상 연결, 12 변환 체인. Actor-상태-분기: 7 대화. pack: 3 데이터, 13 Trim. 필드: 4 설계된 바이트, 11 스트림. 와이어 바이트: 10 직렬 링크(pack마다 프레임 하나와 CRC 하나, 연결에도 있음). 그 옆의 메모는 위의 모든 선언이 여기서 끝난다고 말합니다. pack ID, 그다음 위치로 식별되는 필드입니다. 런타임, 연결마다 버퍼 두 개: 2 런타임 엔진, 9 팬아웃과 브로드캐스트(pack 하나, 많은 연결). 색은 칩을 그룹으로 나눕니다. 기술과 생성, 데이터와 바이트, 대화와 전송, 런타임입니다.](docs/img/readme-capability-map.ko-KR.svg)

| # | 기능 | 제공하는 것 |
|:--|:--|:--|
| 1 | [명세 하나](#one-description-the-whole-system-in-c) | C#으로 기술한 시스템 전체, 그리고 모든 호스트의 각 언어별 코드 |
| 2 | [런타임 엔진](#the-runtime-engine-bytes-pulled-through-two-buffers) | 연결마다 고정 버퍼 두 개, 소켓이 끌어가는 바이트, 한 방향 안에서는 잠금 없음 |
| 3 | [데이터](#data-packs-types-constants-your-own-metadata) | 실제 데이터를 위한 타입(각각 선언된 최댓값이 있음), 그리고 절대 보내지 않는 상수와 메타데이터 |
| 4 | [설계된 바이트](#designed-bytes-encodings-that-follow-your-declarations) | 범위, 분포, 열거형은 가장 적은 비트가 되고, 작은 pack은 정수 하나가 됨 |
| 5 | [pack 구성과 Pack Set](#composing-packs-and-pack-sets-define-once-select-by-rule) | 어디에서 사용하든 한 번만 정의하는 필드, 그리고 모든 규칙을 위한 선택 언어 하나 |
| 6 | [호스트](#hosts-generated-objects-or-your-own-structures) | 호스트, 언어, pack, 필드마다 생성된 객체 또는 사용자 자신의 구조체 |
| 7 | [대화](#conversations-connections-actors-states-rpc) | 양 끝의 같은 상태 머신, 한 줄로 된 RPC, 소켓 하나 위의 많은 대화 |
| 8 | [세션, 전달 보장, UDP](#sessions-that-outlive-sockets-guaranteed-delivery-udp) | 소켓보다 오래 사는 세션, 한 번씩 순서대로 전달되는 선택한 pack, 보장이 있는 UDP |
| 9 | [팬아웃과 브로드캐스트](#fan-out-and-broadcast-one-pack-many-connections) | 피어마다 복사하지 않고 많은 연결로 가는 pack 하나, 그리고 두 번째 인코딩 없이 다시 보내는 받은 pack |
| 10 | [직렬 링크](#serial-links-framing-that-recovers-after-a-damaged-byte) | UART, RS-485, 무선 링크: pack마다 프레임 하나, CRC, 다음 표시에서 복구 |
| 11 | [스트림](#streams-any-size-through-fixed-buffers) | 같은 버퍼 두 개를 통과하는 모든 크기의 페이로드(끝없는 페이로드도 포함) |
| 12 | [변환 체인](#transform-chains-compression-and-encryption-as-attributes) | 특성으로 지정하는 압축과 암호화: 필드, pack, 연결 또는 종단 간 |
| 13 | [Trim](#trims-stores-that-keep-bytes-they-never-parse) | 파싱하지 않는 바이트를 보관하고 재생하는 저장소 |
| 14 | [가상 연결과 릴레이](#virtual-connections-and-relays-middle-tiers-that-cannot-read) | 읽지 못하는 릴레이를 거쳐 직접 연결된 것처럼 통신하는 호스트 |
| 15 | [다중화](#multiplexing-one-port-many-peers-many-generations) | 포트 하나 뒤의 여러 종류의 피어와 여러 세대, 소켓마다 1바이트 |
| 16 | [식별](#identity-numbers-instead-of-field-tags) | 자유로운 이름 변경과 이동: 엔터티는 이름이 아니라 번호로 식별됨 |
| 17 | [발전](#evolution-a-new-generation-is-a-new-host) | 새 세대는 새 호스트이고, 이전 세대는 동결된 채로 남음 |
| 18 | [영향 보고서](#impact-report-which-hosts-an-edit-reaches) | 무엇이든 생성하기 전에 수정이 파급되는 호스트 |
| 19 | [재사용](#reuse-extend-import-modify) | 포크 없이 다른 명세를 사용자 명세의 기반으로 사용 |
| 20 | [AdHocAgent](#adhocagent-one-command-line-tool-for-every-task) | 명령줄 도구 하나: 로컬 검사, 생성, 파이프라인 |
| 21 | [배포](#deployment-routes-smart-merge-backups) | 생성된 파일은 라우트에 따라 사용자 프로젝트로 들어가고, 사용자 코드는 유지되고, 모든 것이 백업됨 |
| 22 | [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | 클릭할 수 있는 실시간 다이어그램으로 보는 명세 |
| 23 | [역할과 권한](#roles-and-rights-who-may-use-a-pack-an-actor-an-rpc) | 누가 pack, Actor, RPC를 사용할 수 있는가: pack마다 AND 하나, 양 끝에서 |
| 24 | [네트워크 구성](#network-configurations-every-way-in-chosen-per-connection) | TCP, WebSocket, UDP, TLS, Noise의 네 가지 패턴, Multiplex: 모든 언어에서 같고, 연결마다 선택 |

<a id="one-description-the-whole-system-in-c"></a>
### 명세 하나: C#으로 기술한 시스템 전체

C# 명세에는 데이터, 프로그램과 그 언어, 대화, 전송 규칙이 들어 있습니다. 명세는 파일 하나이거나, 서로 확장하는 여러 파일입니다.

각 C# 구문은 AdHoc 엔터티 하나에 대응합니다.

- 네임스페이스 최상위의 `interface`는 프로젝트입니다.
- `struct Server : Host`는 프로그램입니다.
- `class`는 pack입니다.
- `interface Link : Connects<Client, Server>`는 연결입니다.
- 분기 특성이 있는 빈 `struct`는 상태입니다.

IDE는 입력하는 동안 파일을 검사하고, AdHocAgent는 무엇이든 업로드하기 전에 모든 AdHoc 규칙을 검사합니다. 생성기는 호스트와
언어마다 폴더 하나를 돌려줍니다. 각 폴더에는 다음이 들어 있습니다.

- 생성할 때마다 교체되는 `gen/`,
- 런타임 라이브러리인 `lib/`,
- `LICENSE-GRANT.md`.

![대화 전체를 위한 모델 하나. 사용자의 C# 프로토콜 명세에는 카드 네 장이 있습니다. 데이터 카드에는 pack, 필드, 타입, 한계가 있습니다. 참여자 카드에는 호스트, 언어, 연결이 있습니다. 동작 카드에는 Actor, RPC, 상태, 분기가 있습니다. 전송 규칙 카드에는 세션, 스트림, 터널, 공유 포트가 있습니다. AdHocAgent와 클라우드 생성기가 명세를 생성된 프로토콜 코드로 바꿉니다. 코드는 Java의 Device, C#의 Backend, TypeScript의 Browser를 위한 것입니다. 사용자 애플리케이션은 인증, 비즈니스 로직, 라우팅을 추가합니다.](docs/img/tldr-overview.ko-KR.svg)

→ 위: [AdHoc의 구성](#how-adhoc-is-organized) · MANUAL: [명세는 컴파일되는 C# 코드](MANUAL.ko-KR.md#a-description-is-compiled-c) ·
[C# 구문에서 AdHoc 엔터티로](MANUAL.ko-KR.md#from-c-constructs-to-adhoc-entities) ·
[명세 하나에 있는 여러 프로젝트](MANUAL.ko-KR.md#several-projects-in-one-description) ·
[AdHoc이 호스트마다 생성하는 것](MANUAL.ko-KR.md#what-adhoc-generates-for-each-host)

<a id="the-runtime-engine-bytes-pulled-through-two-buffers"></a>
### 런타임 엔진: 버퍼 두 개를 통해 끌어가는 바이트

각 연결에는 송신 버퍼 하나와 수신 버퍼 하나가 있고, 그 크기는 사용자 코드가 선택합니다. C#에서 기본 크기는 1024바이트입니다.
최소 크기는 256바이트입니다. 모든 pack은 이 버퍼들을 부분 단위로 통과합니다.

- `send`는 pack을 큐에 넣기만 합니다. pack이 큐에 들어가지 못하면 `false`를 반환하므로 반드시 확인하고, pack의 눈사태는 pack
  하나로 보내세요([런타임](#the-runtime-generated-code-on-two-buffers-per-connection)).
- 소켓은 바이트를 받을 수 있을 때 바이트를 끌어갑니다.
- 더 이상 바이트를 받을 수 없는 데이터 싱크는 소켓 읽기를 멈춥니다. 따라서 읽지 않은 데이터는 메모리가 아니라 네트워크에서
  기다립니다.

각 방향은 이벤트를 한 번에 하나씩 실행하므로 한쪽의 처리기에는 잠금이 필요 없습니다. 그러나 차단되는 처리기는 그 방향의 모든
작업을 멈춥니다.

전송 계층은 TCP, WebSocket, UDP입니다. UDP는 TypeScript를 제외한 모든 런타임에 있습니다. Dart에서 UDP는 `dart:io`에만
있습니다.

**소형 기기.** 런타임 라이브러리는 네트워크 부분을 직렬화 코어와 분리해 둡니다. 마이크로컨트롤러의 C, C++, Rust 호스트는
코어만 가져갑니다. Cortex-M4에서 코드는 약 53~92 KB입니다. 사용자 코드는 `External` 인터페이스를 통해 연결을 자체 UART,
무선 또는 네트워크 스택에 올립니다. pack, Actor와 그 상태, 역할과 권한은 변경 없이 동작합니다. 직렬화만 필요한 호스트는 연결
없이 pack을 바이트 배열에 쓰고 다시 읽습니다.

![위: 레인이 있는 타임라인. 레인은 사용자 코드, 송신 큐, 송신기, 1024바이트 송신 버퍼, 소켓입니다. send(A)와 send(B) 호출은 즉시 반환되고 pack을 큐에 넣기만 합니다. 소켓에 공간이 생길 때마다 송신기는 같은 버퍼를 다시 채웁니다. 채우기 1은 A의 필드 중간에서 멈춥니다. 채우기 2는 A를 끝내고 B를 시작합니다. 채우기 3은 B를 끝냅니다. 각 채우기는 청크 하나로 나갑니다. pack A는 한 번도 바이트 배열 하나였던 적이 없습니다. 아래: 연결의 수신 루프와 송신 루프. 각 루프는 pack과 시간 제한을 한 번에 하나씩 끝까지 처리합니다. 두 루프가 모두 건드리는 상태가 조정이 필요한 유일한 곳입니다. 가득 찬 데이터 싱크는 소켓 읽기를 일시 정지합니다.](docs/img/readme-pull-and-loops.ko-KR.svg)

→ 위: [런타임](#the-runtime-generated-code-on-two-buffers-per-connection) ·
[제자리에서 읽기, 일정한 메모리](#read-in-place-constant-memory) ·
MANUAL: [런타임 모델](MANUAL.ko-KR.md#the-runtime-model-one-buffer-per-direction) ·
[소켓 버퍼 크기](MANUAL.ko-KR.md#the-socket-buffer-size) · [스레드](MANUAL.ko-KR.md#threads-the-receive-loop-and-the-transmit-loop)

<a id="data-packs-types-constants-your-own-metadata"></a>
### 데이터: pack, 타입, 상수, 사용자 자신의 메타데이터

필드 타입은 다음과 같습니다.

- `decimal`을 제외한 모든 C# 숫자 타입, 그리고 `bool`과 `char`,
- 선택적 값,
- 문자열,
- 상수 길이, 고정 길이, 동적 길이의 배열,
- `Map`과 `Set`,
- 다차원 배열,
- `Binary`,
- pack과 열거형,
- 명명된 별칭(`TYPEDEF`),
- 시간 타입 네 가지,
- TypeScript `number`가 정확히 담는 64비트 값을 위한 `longJS`와 `ulongJS`.

![필드가 와이어에서 드는 비용. 카드 열여섯 장이 값의 종류, 그 선언, 그 비용을 보여 줍니다. bool: 1비트. MinMax(-40, 125) short: 1바이트. 값이 없는 uint?: 1비트. 값이 세 개인 열거형: 2비트. 문자열: varint 개수, 그리고 UTF-16 코드 단위마다 1~3바이트, 선언대로 최대 64 UTF-16 코드 단위. D(32) Binary[]: 길이 없이 정확히 32바이트. 최대 100개 pack의 목록: 1바이트 길이와 항목. 최대 16개 항목의 집합(또는 맵): 개수와 항목. 중첩된 pack: ID 없이 그 자리에. 여러 선택적 대안 중 하나: 설정되지 않은 대안마다 1비트. 빈 이벤트 pack: ID만. DateTime: 6바이트. 2000-2050년, 1초 단위의 DateTimeDef: 4바이트. 19 ms 단계가 최대 30 000개인 Duration: 2바이트. Stream: 일정한 메모리를 통과하는 청크 단위, 상한은 양쪽에서 강제됨. 상수와 사용자 지정 특성: 0바이트, 각 호스트에 컴파일되어 들어감. 주황색 배지는 선언된 최댓값을 표시합니다.](docs/img/readme-type-palette.ko-KR.svg)

```csharp
enum Payment { Card, Cash, Voucher }                          // 2비트 코드값으로 전송됨

class RetentionAttribute : Attribute { public RetentionAttribute(int days) { } }   // 사용자 자신의 메타데이터

struct Limits { public const byte MAX_ITEMS = 100; }          // 상수 집합: 컴파일되어 들어가고, 절대 보내지 않음

class Item { uint sku; ushort qty; }                          // 필드 타입으로 사용하는 pack

[Retention(30)]                                               // Purchase의 상수 Retention = 30이 됨
class Purchase
{
    [D(Limits.MAX_ITEMS)] Item[,,] items;                     // 최대 100개 항목의 목록
    Payment                        payment;
    [D(+64)] string                note;                      // 최대 64문자
    [D(32)] Binary[]               signature;                 // 정확히 32개의 원시 바이트: 와이어에 길이 없음
    [D(+16)] Map<string, string>   tags;                      // 최대 16개 항목
    DateTime                       placed;                    // 6바이트
    ulong?                         voucher_id;                // 선택적: 값이 없을 때 1비트

    static string[] PAYMENT_TEXT = { "card", "cash", "voucher" };   // 각 호스트에 컴파일되어 들어가는 조회 테이블
}

class Shipped { }                                             // 분기가 보내는 빈 pack: 이벤트, ID만 전송됨
```

배열 대괄호 안의 쉼표는 서식이 아닙니다. 쉼표는 배열의 형태를 선택하고, `[D(N)]`의 의미는 형태마다 다릅니다. `+N`은 문자열의
문자 수, 또는 `Set`이나 `Map`의 항목 수를 제한합니다.

| 선언 | 담는 것 | 와이어 상의 길이 |
|:--|:--|:--|
| `[D(32)] Binary[] hash;` | 정확히 32개 항목 | 보내지 않음 |
| `[D(16)] ushort[,] samples;` | 최대 16개 항목, 길이는 필드를 만들 때 설정 | 한 번 보냄 |
| `[D(100)] Item[,,] items;` | 목록: 각 값에 자기 길이가 있음, 최대 100 | 모든 값과 함께 보냄 |
| `[D(+64)] string note;` · `[D(+16)] Set<int> ids;` | 최대 64문자 · 최대 16개 항목 | 보냄 |

모든 문자열과 모든 컬렉션에는 최댓값이 있습니다. `[D(...)]`가 다른 값을 설정하지 않으면 최댓값은 255입니다. 상수와 `static`
테이블은 모든 호스트에 컴파일되어 들어가고, 절대 보내지 않습니다. 사용자 자신의 특성 클래스는 그 특성이 표시하는 엔터티의
상수가 됩니다.

→ MANUAL: [Pack](MANUAL.ko-KR.md#packs) · [필드 타입 한눈에 보기](MANUAL.ko-KR.md#the-field-types-at-a-glance) ·
[선택적 대안: 여러 개 중 정확히 하나](MANUAL.ko-KR.md#alternatives-exactly-one-of-several) · [시간 타입](MANUAL.ko-KR.md#time-types) ·
[컬렉션 한계](MANUAL.ko-KR.md#collection-limits-_defaultmaxlengthof) · [상수와 열거형](MANUAL.ko-KR.md#constants-and-enums) ·
[사용자 지정 특성](MANUAL.ko-KR.md#custom-attributes)

<a id="designed-bytes-encodings-that-follow-your-declarations"></a>
### 설계된 바이트: 선언을 따르는 인코딩

필드의 와이어 형식은 C# 타입이 아니라 선언을 따릅니다.

- `[MinMax]` 특성은 범위의 폭에서 너비를 선택합니다.
  - 폭이 128 미만이면 비트 필드이고, pack의 다른 작은 값과 공유합니다.
  - 폭이 255 이하이면 1바이트입니다.
  - 폭이 더 크면 필요한 바이트만 정확히 차지합니다(3, 5, 6, 7바이트도 가능).
- `[A]`, `[V]`, `[X]`는 하한, 상한 또는 중심을 기준으로 varint를 만듭니다.
- 열거형은 코드값으로 보냅니다.
- null은 예비 코드 또는 1비트로 보냅니다.
- 필드가 64비트에 들어가는 pack은 정수 하나가 됩니다. 이것이 Value Pack입니다.

사용자 코드는 `MIN`, `MAX`, `NULL` 상수를 받습니다. 선언된 범위는 엄격한 한계입니다. 범위 밖의 값은 보낼 수 없습니다.

![값의 범위가 40 000 000 000에서 40 000 000 093까지인 원시 타입 필드의 세 계층. 사용자 코드가 보는 타입인 exT에서 필드는 8바이트 long입니다. 저장 영역인 inT와 와이어인 ioT에서는 0에서 93까지입니다. exT에서 inT로 가는 단계는 사용자 코드가 필드를 건드릴 때 실행되고, 저장 영역을 작게 만들 뿐입니다. inT에서 ioT로 가는 단계는 송신과 수신 때마다 실행됩니다.](docs/img/value-layers-transform.ko-KR.svg)

<details>
<summary>그림 더 보기</summary>

![열거형이 코드값이 되는 방식, 세 행. 1001부터 1008까지인 연속 열거형 MID는 값에서 1001을 뺀 값으로 보내므로 1004는 3비트 011입니다. 희소 열거형에는 LOW = -7, MID = 0, HIGH = 300이 있습니다. 이 열거형은 인덱스 0, 1, 2로, 9비트 대신 2비트로 보냅니다. 플래그 열거형 B4 = 16, B5 = 32, B6 = 64는 마스크를 4만큼 아래로 시프트해서 보냅니다. 예를 들어 B4 또는 B6은 3비트 101입니다. 빗금 막대는 그렇게 하지 않을 때 각 열거형이 차지하는 너비를 보여 줍니다. 이 너비는 int로 32비트, -7로부터의 오프셋으로 9비트, 시프트 없이 7비트입니다. 생성된 접근자가 양방향으로 변환하므로 사용자 코드는 선언된 값만 봅니다.](docs/img/readme-enum-codes.ko-KR.svg)

![AdHoc 자체 프로토콜의 23비트 Progress Value Pack. MinMax 필드 여섯 개가 32비트 운반 타입 하나의 고정 비트 슬롯에 가장 넓은 것부터 들어 있습니다. 와이어에는 pack ID와 3바이트가 있습니다. 레인 세 개가 같은 바이트를 가리킵니다. uint 위의 C# 구조체, @Progress 태그가 붙은 Java int, TypeScript number입니다. 정수 하나, 객체 없음.](docs/img/dev-07-value-pack-bits.ko-KR.svg)

</details>

→ 위: [와이어에서 더 적은 바이트](#fewer-bytes-on-the-wire) · [비용이 거의 없는 pack](#packs-that-cost-almost-nothing) ·
해법: [R13](#r13-every-byte-costs-airtime-telemetry-in-a-handful-of-bytes) ·
MANUAL: [값이 바이트가 되는 방식](MANUAL.ko-KR.md#how-values-become-bytes) ·
[varint 특성](MANUAL.ko-KR.md#the-varint-attributes-a-v-and-x) · [Value Pack](MANUAL.ko-KR.md#value-packs)

<a id="composing-packs-and-pack-sets-define-once-select-by-rule"></a>
### pack 구성과 Pack Set: 한 번 정의하고 규칙으로 선택

**구성**은 pack으로 pack을 만듭니다. 필드는 한 곳에서 선언하고, pack 몇 개든 그 필드를 담을 수 있습니다.

| 목적 | 작성 방법 |
|:--|:--|
| 다른 pack의 필드 상속 | C# 상속 `class Order : Tracing` 또는 기본 클래스 목록의 `_<(...)>` |
| 필드 하나 가져오기 또는 제외 | pack 문서 주석의 `/// <see cref="Pack.field"/>+` 또는 `-` |
| pack 계열 전체에 필드 덧붙이기 | `class Stamp : FieldsInjectInto<...>` |
| pack ID와 페이로드 사이에 메타데이터 추가 | `class Meta : HeaderFor<...>` |

**Pack Set**은 이름, 범위(`@`: 중첩된 모든 것), 태그 또는 주석으로 pack을 선택하며, 식 언어 하나를 사용합니다. 모든 규칙이 이
언어를 사용합니다. 분기, RPC, 헤더, 주입기, 전달 보장, UDP 제외, 호스트 구성입니다. AdHocAgent는 명세를 읽을 때 Pack Set을
해석하므로 런타임에는 Pack Set이 남지 않습니다.

![AdHocAgent가 pack의 필드 목록을 조립하는 방식, 네 단계. 1: 자체 필드 version과 note. 2: 필드 주입이 stamp를 덧붙입니다. 3: 문서 주석의 XML 지시문이 id를 추가합니다. 이름이 같은 필드는 첫 번째 것이 우선하므로 두 번째 version은 건너뜁니다. 4: 기본 클래스 목록이 trace_id를 추가합니다. 기본 클래스 목록은 C# 기본 클래스, 그다음 _<(A, B)> 항목이고, X<C>로 제거합니다. 다른 프로젝트의 Modify<Pack>이 나중에 목록을 바꿀 수 있습니다. 출처별로 색을 칠한 최종 목록: version, note, stamp, id, trace_id.](docs/img/dev-08-field-composition.ko-KR.svg)

```csharp
class Tracing { ulong trace_id; }                             // 한 번 정의한 필드 ...
class Order : Tracing { long id; public class Line { int sku; int qty; } }   // ... 여기서 상속

class Stamp : FieldsInjectInto<(Order, @Order)> { uint request_id; }         // Order와 그 안의 모든 pack에 덧붙임

[SkipDoc(@"⛔")] interface ActiveOnly<SCOPE> { }              // 필터 템플릿: 한 번 작성한 정책
```

<details>
<summary>그림 더 보기</summary>

![선택 언어 하나, 사용처 일곱 곳. 왼쪽: Pack Set 식의 구성 요소. pack, 중첩된 모든 것을 뜻하는 @가 붙은 범위, _<...>와 X<...>, 명명된 집합, 필터 템플릿입니다. 필터 템플릿은 전체 경로(KeepName, SkipName) 또는 주석과 태그(KeepDoc, SkipDoc)와 일치시킵니다. 구성 요소는 합집합, 교집합, 차집합으로 결합합니다. 가운데: AdHocAgent는 명세를 읽을 때 ActiveOnly<(Order, @Order)>를 해석합니다. 결과는 Order, Order.Line, Order.Cancel 목록입니다. legacy 태그가 붙은 LineV1은 걸러집니다. 오른쪽: 같은 종류의 식이 분기, RPC 메서드, HeaderFor, FieldsInjectInto로 갑니다. Resumable<HOST, PACKS>, UDP 제외 목록, 호스트의 구현 그룹으로도 갑니다. 생성된 코드에는 결과 목록만 있습니다.](docs/img/readme-packset-hub.ko-KR.svg)

</details>

→ 해법: [R12](#r12-least-knowledge-hosts-every-role-sees-only-its-own-messages) ·
[R17](#r17-a-metadata-routed-payload-blind-middle-tier-audit-and-tracing) ·
MANUAL: [pack으로 pack 만들기](MANUAL.ko-KR.md#building-packs-from-packs) · [pack 헤더](MANUAL.ko-KR.md#pack-headers-headerfor) ·
[Pack Set](MANUAL.ko-KR.md#pack-sets) · [필터 템플릿](MANUAL.ko-KR.md#filter-templates-f)

<a id="hosts-generated-objects-or-your-own-structures"></a>
### 호스트: 생성된 객체 또는 사용자 자신의 구조체

호스트는 프로그램의 타입이고, 실행 중인 프로그램 몇 개든 한 호스트의 인스턴스가 될 수 있습니다. 호스트가 처리하는 pack마다
누가 데이터를 가질지 선택합니다.

- **구체**(`+`): 사용자가 채워서 보내는 생성된 클래스.
- **추상**(`-`): 사용자 자신의 타입이 구현하는 인터페이스. 바이트가 도착하면 파서가 필드마다 setter를 호출하고, 직렬화기는
  쓸 때 getter를 호출합니다. 생성된 객체도 없고 복사도 없습니다.

이 선택은 호스트, 언어, pack 또는 개별 필드마다 합니다. 두 모드에서 바이트는 같습니다.

![누가 데이터를 가지는가를 pack Frame에 대한 매트릭스로 보여 줍니다. 열은 Frame, timestamp, channel, samples입니다. --가 표시된 Java의 Broker가 Frame을 보냅니다. 모든 셀이 보라색이고, 브로커 자신의 객체에서 읽습니다. C#의 Router가 Frame을 받습니다. 노란색 생성된 객체가 Frame, timestamp, channel을 저장하지만, samples는 보라색이고 도착할 때 사용자 코드에 전달됩니다. TypeScript의 Dashboard가 Frame을 받습니다. 모든 셀이 노란색이고, 평범한 생성된 객체입니다. 매트릭스 아래에 Frame의 와이어 띠 하나가 있습니다. pack ID, timestamp 8바이트, channel 4바이트, null 비트, samples. samples는 3바이트 길이와 항목마다 4바이트입니다. 세 행 전체에 걸친 괄호가 이 띠를 가리킵니다. 모든 행에서 바이트가 같습니다. 필드 규칙은 pack 규칙보다 우선하고, pack 규칙은 호스트 기본값보다 우선합니다.](docs/img/readme-impl-matrix.ko-KR.svg)

```csharp
/// <see cref='InJAVA'/>--          // 브로커: 모든 pack은 브로커 자신의 객체 위의 인터페이스
struct Broker : Host { }

/// <see cref='InTS'/>              // 새 대시보드: 평범한 생성된 객체
struct Dashboard : Host { }
```

받은 추상 pack은 사용자 코드가 제공하는 객체로 들어갑니다. 이런 pack이 처음 도착하기 전에 생성된 `_Allocator`에서 그 팩터리
`new_<Pack>`을 지정하세요. 기본 팩터리는 예외를 던지기 때문입니다.

Rust, C++, C, Swift에는 가비지 수집기가 없으므로 이 언어들에서는 `_Allocator`에 `free_<Pack>`도 있습니다. 이 함수는 pack으로
하는 작업이 끝나면 메모리를 돌려받습니다. 이 함수는 메모리를 해제하거나, arena로 돌려주거나, 다음 pack을 위해 보관할 수
있습니다.

<details>
<summary>그림 더 보기</summary>

![구체(+), 위 행: 수신 버퍼가 생성된 파서에 바이트를 주고, 파서는 생성된 pack 객체를 채웁니다. 사용자 코드가 이 객체를 읽습니다. 보낼 때는 사용자 코드가 생성된 객체를 채우고, 직렬화기가 그 객체를 송신 버퍼에 복사합니다. 추상(-), 아래 행: 바이트가 도착하면 파서가 필드마다 setter를 호출해 사용자 자신의 구조체에 직접 씁니다. 직렬화기는 사용자 객체에서 필드마다 getter를 호출합니다. 어느 방향에도 생성된 객체가 없습니다. 와이어의 바이트는 두 모드에서 같습니다.](docs/img/dev-10-impl-modes.ko-KR.svg)

</details>

→ 위: [구현 없는 pack](#packs-without-implementation-straight-into-your-own-structures) ·
해법: [R15](#r15-ingest-straight-into-your-own-data-structures) ·
MANUAL: [구현 한정자](MANUAL.ko-KR.md#implementation-modifiers-who-holds-the-data) ·
[+ 또는 - 선택](MANUAL.ko-KR.md#choosing--or---generated-objects-or-your-own-structures)

<a id="conversations-connections-actors-states-rpc"></a>
### 대화: 연결, Actor, 상태, RPC

연결은 두 호스트 사이의 타입이 지정된 파이프입니다. Actor는 연결 위의 대화 하나이고, 자기 상태 머신을 가집니다. 상태는 빈
`struct`이고, 그 분기 특성은 어느 쪽이 어떤 pack을 보낼 수 있는지, 각 pack이 어느 상태로 이어지는지 보여 줍니다. 두 호스트의
코드는 같은 상태 머신에서 생성됩니다.

![Client와 Server 사이의 연결 하나가 대화 네 개를 운반하고, 대화마다 레인이 하나입니다. Actor0은 Login과 Welcome으로 Start, Authorizing, Ready를 거치고, Beat 루프가 있습니다. Notify는 함수 그룹이고, Server는 이를 통해 언제든지 Note와 Alert를 밀어 보냅니다. RPC ping은 Ping과 Pong으로 Call, Reply, End를 거칩니다. Job은 인스턴스 쌍이 최대 8개인 군집이고(세 개를 표시), 각 쌍에 자기 Deadline 시계가 있습니다. 아래에 와이어 띠 하나가 있고, 그 안에서 네 대화의 pack이 Actor별로 색이 칠해진 채 섞여 있습니다. 캡션: 모든 pack은 자기 Actor를 담고, 인스턴스가 있는 Actor라면 자기 인스턴스도 담습니다. 어떤 대화도 다른 대화를 기다리지 않습니다.](docs/img/readme-conversations.ko-KR.svg)

| 선언하는 것 | 생성된 코드가 두 호스트에서 하는 일 |
|:--|:--|
| 상태의 분기 | 현재 상태가 허용하는 pack만 보내고 받습니다.<br>처리기는 다음 상태의 송신기를 받으므로 그 상태가 허용하는 pack으로만 응답할 수 있습니다 |
| 한쪽의 전이 분기 | 그쪽이 상태를 주도하고, 상태를 옮길 수 있는 유일한 쪽입니다. 따라서 양쪽이 동시에 상태를 옮길 수 없습니다.<br>인스턴스가 있는 Actor의 pack에 붙는 4비트 epoch는 이전 상태에서 늦게 온 pack을 버립니다 |
| Actor 여러 개 | 소켓 하나 위의 독립적인 대화: 한 Actor에서는 파일 전송, 다른 Actor에서는 채팅 |
| RPC 메서드 | 회신은 요청한 코드에 도달합니다.<br>웜 풀이 있으면 호출마다 Actor 객체를 할당하지 않습니다.<br>방향 마커가 없으면 어느 쪽이든 호출할 수 있고, 서로 충돌하지 않는 Actor 두 개를 사용합니다 |
| `MaxActiveInstances` | `1`, `N`, `UNLIMITED` 또는 멀티캐스트 `+N`.<br>한계에 도달하면 `Acquire`는 `null`을 반환합니다.<br>피어가 인스턴스를 하나 더 많이 열면 생성된 코드가 그 피어의 연결을 중단합니다 |
| `[Deadline]`, `[Idle]` | 멈춘 인스턴스 하나를 끝내고, 연결과 그 밖의 Actor는 계속됩니다.<br>`[Idle]`은 피어에게서 받은 pack만 갱신하는 임대입니다 |
| `[Grouped]` | 모든 연결의 인스턴스를 그룹에 넣고, 사용자 코드는 그룹을 순회하며 이벤트를 팬아웃합니다.<br>참가와 탈퇴는 O(1)이고, 인스턴스는 끝나면 스스로 탈퇴합니다 |
| 연결의 `[ReceiveTimeout]` | 링크 한계: 피어가 소켓에서 침묵할 수 있는 시간.<br>`Pulse_`는 유휴 링크를 살려 둡니다 |
| 상태의 `[TransmitTimeout]`, `[ReceiveTimeout]` | 연결 전체에 대한 단계의 한계이고, 상태에 들어갈 때 설정됩니다.<br>`[ReceiveTimeout]`은 피어의 다음 pack을 기다리는 시간을 제한합니다.<br>`[TransmitTimeout]`은 피어가 기록된 바이트를 가져가기를 기다리는 시간을 제한합니다 |

RPC 메서드는 연결 본문 안의 한 줄입니다. 반환 튜플 안의 마커가 요청하는 쪽을 지정하고, 다른 쪽이 응답합니다.

```csharp
(L____________, Pong)               ping(Ping req);                        // 왼쪽 호스트가 요청하고, 오른쪽 호스트가 응답함
(____________R, Status)             status(NoArg _);                       // 오른쪽 호스트가 요청함. NoArg는 빈 pack
(L____________, FileData, NotFound) FetchFile((FileName, FileId) query);   // 요청 두 개 중 정확히 하나, 회신 두 개 중 하나
(Found, Nope)                       lookup(Query q);                       // 마커 없음: 어느 쪽이든 요청함. Actor 두 개, lookupL과 lookupR
```

<details>
<summary>그림 더 보기</summary>

![Actor 종류마다 각 호스트에 존재하는 것. 왼쪽은 Client, 오른쪽은 Server입니다. Actor0: 연결 전체에 쌍 하나. 함수 그룹 Actor: 호스트마다 공유되는 정적 객체 하나 Notify.one이 모든 연결을 처리합니다. 대화마다 인스턴스가 있지 않습니다. RPC Actor: 등록된 ping 인스턴스가 호출하는 쪽에서 Reply 상태로 기다리고, 회신하는 쪽에는 풀링된 미등록 컨텍스트가 있습니다. Ping은 호출하는 쪽의 주소를 담고, Pong은 그 주소로 돌아갑니다. 상태 저장 군집, MaxActiveInstances => 8: Job #1부터 #3까지의 쌍, 각 쌍에 자기 주소가 있습니다. 멀티캐스트, +4: Room 쌍들과 그룹 주소 하나. 그룹 전송은 pack 하나로 이 주소에 도달합니다.](docs/img/dev-13-actor-kinds.ko-KR.svg)

![Upload Actor(Start, Sending, Review, End)는 두 호스트에서 실행됩니다. 그림은 이를 Client 생명선과 Server 생명선 사이의 시퀀스로 보여 줍니다. 1: Begin이 두 복제본을 모두 Sending, epoch 1로 옮깁니다. 2: Chunk 제자리 pack, 상태는 그대로입니다. 3: Sending을 주도하는 Server가 Done을 보내고 Review, epoch 2로 옮깁니다. 같은 시점에 epoch 1이 찍힌 Chunk가 Done과 엇갈립니다. Server는 이 Chunk가 도착하면 오래된 것으로 버립니다. 4: Review에서 Client의 코드가 Chunk를 보내려고 합니다. 생성된 코드는 그것이 나가기 전에 DISCARDED_BYSTATE로 거부합니다. 바닥글: 상태를 옮기는 것은 주도하는 쪽뿐이고, 양 끝은 생성된 머신 하나를 실행합니다.](docs/img/readme-state-guard.ko-KR.svg)

</details>

→ 위: [양쪽 모두 말하기](#both-sides-speak-many-conversations-at-once) ·
[규칙이 있는 대화](#a-conversation-with-rules-not-stateless-calls) ·
해법: [R7](#r7-live-dashboards-and-consoles-in-the-browser) · [R8](#r8-long-running-jobs-with-progress-cancel-and-deadlines) ·
[R14](#r14-protocol-enforced-workflows-no-command-out-of-order) ·
MANUAL: [Actor, 상태, 분기](MANUAL.ko-KR.md#actors-states-branches) · [RPC 메서드](MANUAL.ko-KR.md#rpc-methods) ·
[동시성 모드](MANUAL.ko-KR.md#concurrency-modes)

<a id="sessions-that-outlive-sockets-guaranteed-delivery-udp"></a>
### 소켓보다 오래 사는 세션, 전달 보장, UDP

**세션**은 연결의 살아 있는 인스턴스입니다. 즉 연결의 Actor, 그 상태, 그리고 사용자 코드가 거기에 붙인 것입니다. 소켓은 세션을
운반할 뿐입니다. 선언 세 개가 세션을 소켓에서 독립시킵니다.

![소켓 두 개 위의 세션 하나. 소켓 1에서 Actor는 Working 상태이고, pack 1~5를 보냅니다. pack 4와 5가 전송 중일 때 소켓이 끊깁니다. 세션은 일시 중단된 채 최대 [Resumable(seconds)] 동안 기다립니다. 새 소켓 2에서 피어가 로그인하고 reclaim(session_id)을 호출합니다. 같은 Actor가 같은 상태에서 계속됩니다. pack 4와 5는 pack 6과 7보다 먼저 보내는 쪽의 저널에서 재생됩니다. 바닥글: TCP에서는 잃으면 안 되는 pack을 보장합니다. UDP에서는 모든 pack이 보장되고, 잃어도 되는 pack을 제외합니다.](docs/img/tldr-session.ko-KR.svg)

| 선언 | 제공하는 것 |
|:--|:--|
| 연결 또는 상태의 `[Resumable(seconds)]` | 소켓이 끊기면 세션이 **일시 중단됩니다**.<br>제시간에 돌아와 자신이 누구인지 증명한 피어는 세션을 계속합니다. 같은 상태의 같은 Actor입니다 |
| 연결 본문의 `Resumable<HOST, PACKS>` | `HOST`가 그 연결에서 보내는 pack은 소켓이 끊겨도 **한 번씩, 순서대로** 도착합니다 |
| 연결의 `[UDP(seconds)]` | 연결이 UDP 위에서 실행되고, 양방향에서 **모든** pack이 보장됩니다.<br>`[UDP<EXCLUDE_PACKS_SET>(seconds)]`는 지정한 pack을 보장 없이 둡니다 |

식별은 사용자 자신의 로그인입니다. 피어를 인식한 처리기가 `reclaim` 또는 `identify`를 호출하면, 런타임이 잃은 것을 재생합니다.
C# 세 줄은 [R4](#r4-a-client-that-never-loses-an-order-or-an-event)에 있습니다.

“어디까지 했는가”를 알리는 서비스 pack은 프로젝트를 위해 생성되며, 사용자가 선언하지 않습니다. 세션 ID는 비밀이 아닙니다.
따라서 `reclaim`을 호출하기 전에 피어를 인증하세요.

<details>
<summary>그림 더 보기</summary>

![Resumable<Client, (Order, Cancel)>의 비용. Client에서 Server로 가는 와이어에서 전달이 보장된 pack Order와 Cancel(G로 표시)이 일반 pack 사이를 지나갑니다. 설명선: pack에 0바이트 추가. Client 아래에서 저널은 전달이 보장된 pack이 나갈 때마다 그 복사본을 먼저 메모리에, 그다음 4 MB 파일에 보관합니다. 상한은 resumable_megabytes(기본값 100)입니다. 일반 pack은 저널에 들어가지 않습니다. Server에서 돌아오는 방향으로는 전달이 보장된 pack 64 KiB마다 Confirm_ 서비스 pack(pack ID만) 하나가 그 지점 아래의 저널을 비웁니다. 재연결 뒤에는 Continue_(position)가 재생을 시작합니다.](docs/img/readme-guarantee-cost.ko-KR.svg)

![모든 pack이 보장되는 UDP를 Client에서 Server로 가는 시퀀스로 보여 줍니다. 데이터그램 41은 Input 101과 Position을 운반합니다. Input 102와 Position이 든 데이터그램 42는 사라집니다. 데이터그램 43은 Input 103을 운반합니다. 수신기는 데이터그램 번호에서 빈틈을 보고 자기 위치부터 계속하라고 요청합니다. 보내는 쪽은 저널에서 Input 102와 103을 재생합니다. 사라진 Position은 Volatile 집합에 있습니다. 이 pack은 저널에 절대 들어가지 않고, 재생되지 않으며, 다음 Position이 이를 교체합니다. 수신기의 코드는 Input 101, 102, 103을 한 번씩 순서대로 봅니다. 띠 하나가 9바이트 데이터그램 헤더를 보여 줍니다. 플래그, 연결 ID, 시리즈, 데이터그램 번호입니다.](docs/img/readme-udp-gap-replay.ko-KR.svg)

</details>

→ 위: [소켓을 잃어도 살아남는 세션과 전달](#sessions-and-delivery-that-survive-a-lost-socket) ·
해법: [R4](#r4-a-client-that-never-loses-an-order-or-an-event) · [R5](#r5-guaranteed-where-it-matters-fresh-after-a-reconnect) ·
MANUAL: [세션, 전달 보장, UDP](MANUAL.ko-KR.md#sessions-guaranteed-delivery-udp) ·
[식별과 reclaim](MANUAL.ko-KR.md#identity-and-reclaim) · [보장의 비용](MANUAL.ko-KR.md#what-the-guarantee-costs)

<a id="fan-out-and-broadcast-one-pack-many-connections"></a>
### 팬아웃과 브로드캐스트: pack 하나, 연결 여러 개

같은 pack을 수백 개의 피어에 보낼 때 피어마다 복사본을 만들 필요가 없고, 두 번 인코딩할 필요도 없습니다. `send`는 각 연결의
큐에 pack 참조를 넣습니다. 각 송신기는 자체 커서를 사용하여 객체에서 pack을 씁니다.

호스트는 받은 것을 다시 보낼 수도 있습니다. 호스트는 들어오는 pack을 디코딩하는 동안 그 pack의 바이트를
캡처하고(`Connection.Receiver.BytesCopy`), 이 캡처 하나를 모든 구독자에게 줍니다(`Connection.Transmitter.Broadcaster`). 그
결과 pack은 한 번 디코딩되고 다시 인코딩되지 않습니다.

→ 해법: [R20](#r20-one-pack-many-recipients-no-copies) · [R21](#r21-receive-store-and-broadcast-in-one-pass) ·
MANUAL: [한 pack을 여러 연결로](MANUAL.ko-KR.md#one-pack-to-many-connections)

<a id="serial-links-framing-that-recovers-after-a-damaged-byte"></a>
### 직렬 링크: 손상된 바이트 뒤에 복구되는 프레이밍

`Connection.Receiver.Framing`과 `Connection.Transmitter.Framing`은 모든 pack을 프레임에 넣습니다. 프레임에는 표시 `0xFF`, pack의
바이트, 4바이트 CRC-32C가 있습니다. COBS 인코딩은 프레임의 바이트에서 모든 `0xFF`를 없앱니다. 그 결과 UART, RS-485 버스 또는
무선 모뎀이 TCP와 같은 프로토콜을 전달합니다.

수신기는 CRC가 올바를 때만 pack을 디스패치합니다. 손상된 바이트가 있으면 수신기는 다음 표시로 건너뛰고, 이 오류로 잃는 것은
그 pack 하나뿐입니다. 프레이밍은 C#, Java, Rust, Go, C++, C, Swift, Dart 런타임에 있습니다. Python 호스트는 자기 C 부분의
프레이밍을 사용합니다. TypeScript는 TCP와 WebSocket 위에서 동작하므로 프레이밍이 없습니다.

→ 해법: [R22](#r22-serial-links-that-recover-after-a-damaged-byte) ·
MANUAL: [직렬 링크와 빠른 복구: 프레이밍](MANUAL.ko-KR.md#serial-links-and-fast-recovery-framing)

<a id="streams-any-size-through-fixed-buffers"></a>
### 스트림: 어떤 크기든 고정 버퍼로

`Stream` 필드나 `File` 필드는 통로를 추가합니다. 런타임은 사용자의 데이터 소스에서 송신 버퍼로 직접 읽고, 받은 바이트를 사용자의
데이터 싱크에 직접 씁니다. 그 결과 1기가바이트도 상태 pack과 같은 버퍼 두 개를 사용합니다:

- `Stream`은 시작 전에 전체 길이가 필요 없고, 끝이 없을 수도 있습니다. 청크마다 2바이트가 듭니다.
- `File`은 먼저 길이 하나를 보냅니다.
- `[S(N)]` 특성은 둘 모두에 대해 양쪽에서 상한을 정합니다.

청크로 나뉜 스트림의 끝은 프레이밍만으로 알 수 있으며, 릴레이와 trim은 이 성질 위에 만들어집니다. 통로는 컬렉션 안에 둘 수
없습니다. `Read`가 대기하는 데이터 소스는 해당 연결의 송신 루프를 멈춥니다.

![통로 프레이밍의 바이트 배치. Stream: 2바이트 리틀 엔디언 길이 뒤에 각각 최대 65 534바이트의 데이터가 오고, 0x0000으로 닫히거나 0xFFFF(ABORT)로 무효화됩니다. 전체 길이는 시작 전에 알 수 없고, 스트림은 중단될 수 있습니다. File: varint로 된 전체 길이 하나 뒤에 정확히 그만큼의 바이트가 오며, 첫 데이터 바이트 전에 S(N)과 비교하여 검사합니다. 전체 길이가 반드시 필요하고, 파일은 중단될 수 없습니다. trim된 pack은 Stream처럼 청크로 나뉘지만 중단될 수 없습니다. trim된 문자열은 UTF-8 바이트로 File 배치를 사용합니다.](docs/img/dev-15-conduit-framing.ko-KR.svg)

<details>
<summary>그림 더 보기</summary>

![임의 크기의 아카이브가 일정한 메모리로 디스크에서 디스크로 이동합니다. AdHocAgent가 생성된 코드를 받을 때와 같습니다. 보내는 쪽: 각 파일을 항목 순서대로 디스크에서 블록 단위로 읽습니다. 고정 스테이징 버퍼를 가진 SrcZip 플로의 Zstd 단계가, 블록이 고정 송신 버퍼로 이동하는 동안 블록을 압축합니다. 블록은 길이가 앞에 붙은 청크로 와이어로 나가고, 0x0000으로 닫힙니다. 받는 쪽: 고정 수신 버퍼, 역 Zstd, 다시 준비된 FileEntry 하나(경로와 Stream). Stream의 데이터 싱크인 FileStream이 각 항목을 디스크에 씁니다. 양쪽 사이에 차트가 있습니다. 각 쪽이 차지하는 메모리(버퍼와 코덱 컨텍스트)는 평평하게 유지되고, 아카이브 크기는 제한 없이 증가합니다. 캡션: FileEntry는 경로와 [S(0x5_000_000)] Stream이며, 항목당 최대 80 MiB, 항목은 최대 65 535개입니다. 상한은 양쪽에서 검사합니다.](docs/img/readme-archive-stream.ko-KR.svg)

![사용자 데이터에서 소켓까지 내려가는 AdHoc 스트리밍의 계층 스택. pack 필드: 호스트, 언어, pack, 필드마다 구체 또는 추상. Stream 통로와 File 통로: S(N)으로 정한 상한이 있습니다. 변환 체인: 필드, pack 또는 연결의 직렬화된 바이트를 감쌉니다. Trim: 엔드포인트 하나에 대해 한 깊이에서 체인을 자릅니다. 연결: Connects의 체인은 홉 하나를 감싸고, 릴레이를 둔 VirtuallyConnects는 대화를 종단 간으로 전달합니다. 맨 아래: 방향마다 재사용하는 소켓 버퍼 하나. 페이로드와 관계없이 크기가 고정됩니다.](docs/img/dev-15-streaming-layers.ko-KR.svg)

</details>

→ 위: [본문 전체 대신 스트림](#streams-instead-of-whole-bodies) ·
해법: [R10](#r10-files-media-and-ota-updates-of-any-size-resumable) · [R19](#r19-live-video-and-audio-that-stop-for-an-urgent-command) ·
MANUAL: [스트림](MANUAL.ko-KR.md#streams) · [크기 상한 `[S(N)]`](MANUAL.ko-KR.md#the-size-cap-of-a-conduit---sn) ·
[Binary, File 또는 Stream](MANUAL.ko-KR.md#binary-file-or-stream---choosing-by-the-shape-of-the-bytes)

<a id="transform-chains-compression-and-encryption-as-attributes"></a>
### 변환 체인: 특성으로 지정하는 압축과 암호화

체인은 바이트를 바이트로 바꾸는 단계의 목록이며, 데이터 흐름 순서대로 특성으로 씁니다. `[Zstd, ChaCha20]` 체인은 압축한 다음
암호화하고, 수신기는 역단계를 역순으로 실행합니다. 대상은 자기 타입을 유지합니다.

체인은 필드, pack, 연결에 둘 수 있고, 가상 연결에서는 종단 간으로 둘 수 있습니다. 체인에는 사용자 자체 단계도 넣을 수 있습니다.
체인을 여러 곳에서 사용하면 체인에 이름을 한 번 붙여 **플로(flow)로** 만드세요:

```csharp
[Zstd(6), ChaCha20]
public class CipherAndFastCompress : StreamFlowAttribute { }   // 플로: 체인에 붙인 이름 하나

class Orders {
    [CipherAndFastCompress] Order payload;   // 여전히 Order 타입: 리프 → Zstd(6) → ChaCha20 → 와이어
}
```

저장된 데이터가 플로에 의존하면 그 플로는 형식입니다. 그 플로를 수정하지 말고, 그 옆에 새 플로를 선언하세요. 기본적으로
AdHocAgent는 1024바이트보다 길어질 수 없는 pack에서 `[Zstd]` 특성을 제거합니다.

`[ChaCha20]` 특성은 데이터를 숨기지만 데이터를 인증하지는 않습니다. 연결에 `[Noise]` 특성을 두면 그 연결은 암호화되고 인증된
전송 계층을 갖습니다: Noise 핸드셰이크 후 모든 레코드에 ChaCha20-Poly1305를 적용합니다.

![특성 한 줄 [Zstd(6), ChaCha20] Order secured;의 설명. Zstd(6)은 압축이며 데이터에 더 가깝습니다. ChaCha20은 암호화 알고리즘이며 와이어에 더 가깝습니다. 송신 행: 타입이 지정된 Order가 직렬화되어 Zstd(6), ChaCha20, 청크 프레이밍을 차례로 거쳐 와이어로 나갑니다. 수신 행(오른쪽에서 왼쪽으로): 프레임 해제, 역 ChaCha20, 역 Zstd, 파싱을 거쳐 다시 타입이 지정된 Order가 됩니다. 언어마다 있는 배지는 같은 체인이 언어마다 생성되며 작성할 코덱 코드가 없다는 것을 보여 줍니다. 언어는 C++, Rust, C#, Java, Go, Swift, C, Dart, Python, TypeScript입니다. 바닥글: Zstd는 무손실입니다. ChaCha20은 바이트를 숨기지만 변조를 감지하지 않습니다. 1024바이트보다 길어질 수 없는 pack의 체인은 Zstd 단계를 자동으로 잃습니다. 필드의 체인은 작성한 그대로 유지됩니다.](docs/img/readme-chain-line.ko-KR.svg)

<details>
<summary>그림 더 보기</summary>

![체인이 바이트를 감쌀 수 있는 네 곳. 필드 또는 pack: 단계가 Host A에서 Host B로 가는 스트림 안의 값 하나를 감쌉니다. 각 물리 Connects: Device에서 Gateway로 가는 연결과 Gateway에서 Cloud로 가는 연결이 각자 자기 체인을 실행합니다. 그 결과 Gateway는 두 키를 모두 가지고 평문을 봅니다. VirtuallyConnects<Device, Cloud, Broker>: 체인은 두 엔드포인트에서만 실행되고, Broker 릴레이는 schema도 키도 없이 봉인된 청크를 전달합니다. [UDP] 또는 Resumable 연결: 체인은 pack마다 적용되며, 앞에 키 ID와 시퀀스로 된 암호화되지 않은 12바이트가 붙습니다.](docs/img/dev-16-chain-scope.ko-KR.svg)

</details>

→ 위: [맨 위의 상점](#adhoc) · [읽을 수 없는 것을 운반하는 중간 계층](#middle-tiers-that-carry-what-they-cannot-read) ·
해법: [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
MANUAL: [변환 체인](MANUAL.ko-KR.md#transform-chains) · [기본 제공 단계가 보장하는 것](MANUAL.ko-KR.md#what-the-built-in-stages-guarantee) ·
[암호화 알고리즘의 키](MANUAL.ko-KR.md#keys-of-a-cipher)

<a id="trims-stores-that-keep-bytes-they-never-parse"></a>
### Trim: 파싱하지 않는 바이트를 보관하는 저장소

trim은 연결의 한 구간이 페이로드를 원시 바이트로 보관하게 합니다. 프레이밍이 페이로드의 끝을 보여 주므로, 어느 쪽이든
페이로드를 파싱하지 않고 끝을 찾을 수 있습니다:

![trim은 구간 하나를 지정합니다: 연결 하나 위에서 송신 호스트입니다. ToStream으로 표시된 구간 IfSendingFrom<Camera, CameraToRecorder>에서는 Camera가 타입이 지정된 Snapshot을 가지고, Recorder가 원시 바이트를 가집니다. FromStream으로 표시된 구간 IfSendingFrom<Recorder, RecorderToViewer>에서는 Recorder가 원시 바이트를 가지고, Viewer가 타입이 지정된 Snapshot을 가집니다. 반대 방향 구간은 지정되지 않으며, 양 끝에서 타입이 지정된 Snapshot을 운반합니다. 모든 구간에 같은 바이트가 갑니다. Recorder는 파싱하지 않는 바이트를 저장하고 재생합니다. trim된 문자열은 잘린 구간에서 UTF-8로 갑니다.](docs/img/dev-17-trim-legs.ko-KR.svg)

| Trim | `E`가 지정하는 구간에서 |
|:--|:--|
| `[ToStream<E>]` | 보내는 쪽은 타입이 지정된 값을 직렬화하고, 받는 쪽은 원시 바이트를 받습니다 |
| `[FromStream<E>]` | 보내는 쪽은 원시 바이트(디스크나 데이터베이스에서)를 제공하고, 받는 쪽은 타입이 지정된 값을 얻습니다 |
| `[Stream<To, From>]` | 둘 다, 한 깊이에서: 저장소가 받는 것과 재생하는 것은 바이트 단위로 같습니다 |

trim은 체인의 단계들 사이에 쓸 수 있으며, 이때 trim은 바이트를 어느 깊이까지 풀지 표시합니다.
예를 들어 브로커는 압축을 풀지 않는 압축된 바이트를 보관할 수 있습니다. 저장소에는 schema가 필요 없고, 페이로드가 바뀌어도
저장소를 다시 빌드하지 않습니다. 와이어는 모든 구간에서 같습니다.

<details>
<summary>그림 더 보기</summary>

![trim 마커의 위치가 저장소가 실행할 것을 결정합니다. 리프에서 와이어 방향으로 읽는 체인 세 개. 리프에서 절단, [Stream<To,From>, Zstd, ChaCha20]: 저장소는 직렬화된 평문 pack을 보관하고 역 ChaCha20과 역 Zstd를 실행합니다. 키와 두 단계를 모두 가집니다. 단계 사이에서 절단, [Zstd, Stream<To,From>, ChaCha20]: 저장소는 압축된 blob을 보관하고, 역 ChaCha20만 실행하며, 키를 가집니다. 와이어에서 절단, [Zstd, ToStream<E>], AdHoc 자체의 Project.source: 저장소는 와이어 바이트를 보관하고, 아무것도 실행하지 않으며, 아무것도 가지지 않습니다. 바닥글: 다른 모든 구간은 체인 전체를 실행합니다. 바이트를 재생하는 절단 지점의 오른쪽에 기본 제공 ChaCha20을 두세요.](docs/img/dev-17-trim-depth.ko-KR.svg)

</details>

→ 해법: [R1](#r1-object-storage-that-keeps-bytes-it-cannot-read) · [R11](#r11-a-log-broker-that-compresses-once-and-fans-out) ·
MANUAL: [Trim](MANUAL.ko-KR.md#trims) · [세 가지 trim](MANUAL.ko-KR.md#the-three-trims-and-who-holds-what) ·
[깊이가 정하는 저장소의 실행 범위](MANUAL.ko-KR.md#the-depth-decides-what-the-store-must-run)

<a id="virtual-connections-and-relays-middle-tiers-that-cannot-read"></a>
### 가상 연결과 릴레이: 읽지 못하는 중간 계층

`VirtuallyConnects<L, R, PATH>` 선언은 직접 연결이 없는 두 호스트를 잇습니다. 두 호스트는 직접 연결된 것처럼 pack, Actor, RPC를
사용합니다. 두 호스트의 바이트는 `PATH`에 있는 릴레이 호스트를 거쳐 물리 연결로 전달됩니다.

생성된 **Relay**는 일정한 메모리로, schema 없이 각 터널을 전달합니다. 종단 간 체인을 쓰면 Relay에는 키도 없습니다. 최대
`MaxTunnels`개(기본값 256)의 터널이 물리 연결 하나를 공유하고, AdHocAgent가 라우트를 찾습니다. `[ChaCha20]` 특성은 릴레이가
데이터를 읽지 못하게 하지만, 데이터를 변경하는 것은 막지 못합니다.

![브라우저 안의 TypeScript Viewer와 Java로 된 Server가 점선 호로 이어져 있습니다: VirtuallyConnects<Viewer, Server, Hub>. 둘은 직접 연결된 것처럼 대화합니다: pack, Actor, 상태 머신, RPC. 물리 구간 ViewerToHub와 HubToServer는 Hub를 거칩니다. Hub의 생성된 Relay는 schema도 키도 없고, 메모리 영역 하나만 가지며, 이는 64바이트든 1 GB든 같습니다. 두 구간 모두에 봉인된 청크가 갑니다. [Zstd(6), ChaCha20]은 Viewer에서 실행되고, 역변환은 Server에서 실행됩니다. Hub 아래: 프레임은 와이어 ID, tunnel_id, 청크로 구성되며, 링크마다 터널은 최대 256개입니다. 바닥글: pack을 바꿔도 Hub를 다시 빌드하지 않습니다. 백프레셔는 종단 간으로 동작합니다. ABORT는 링크가 아니라 터널 하나를 끝냅니다. ChaCha20은 릴레이가 읽지 못하게 하지만, 변경하는 것은 막지 못합니다.](docs/img/readme-virtual-connection.ko-KR.svg)

<details>
<summary>그림 더 보기</summary>

![중간 호스트를 위한 결정 카드, 행 네 개. Relay: 바이트를 라우팅하고 절대 읽지 않습니다. schema도 키도 없고, 메모리 영역 하나만 가집니다. 방법: 생성된 Relay와 VirtuallyConnects<L, R, PATH>. Trim: 페이로드를 보관하고 나중에 재생합니다. 사용자가 고른 깊이의 바이트를 가지며, schema는 없습니다. 방법: ToStream, FromStream, Stream<To, From>. 스마트 중간 계층(Smart middle): 스트림 하나를 검사, 변환, 필터링하거나 팬아웃합니다. schema, 미러 버퍼 하나, 구독자마다 슬라이서 하나를 가집니다. 방법: 스트림 API로 직접 만듭니다. 연쇄 RPC: 호출에 다른 호출로 응답합니다. 호출마다 회신하는 쪽 컨텍스트와 호출하는 쪽 인스턴스를 가집니다. 방법: 두 연결 모두에 선언한 RPC 메서드 하나.](docs/img/readme-middle-roles.ko-KR.svg)

</details>

→ 위: [가상 연결](#virtual-connections-through-hosts-that-cannot-read) ·
해법: [R6](#r6-a-gateway-that-never-needs-a-schema-update) ·
MANUAL: [가상 연결과 릴레이](MANUAL.ko-KR.md#virtual-connections-and-relays) ·
[중간 계층이 할 일 고르기](MANUAL.ko-KR.md#choosing-what-the-middle-tier-does)

<a id="multiplexing-one-port-many-peers-many-generations"></a>
### 다중화: 포트 하나, 피어 여러 개, 세대 여러 개

`Multiplex<(C1, C2, ...)>` 선언을 사용하면 호스트가 자기 연결 여러 개를 포트 하나에서 처리할 수 있습니다. 모든 소켓은 1바이트로
시작합니다: 연결을 거는 호스트의 mux id, 즉 명세의 번호 테이블이 그 호스트에 대해 보관하는 숫자입니다. 이 바이트의 비용은
소켓마다 한 번만 들고, pack마다 들지 않습니다. `[Noise]`가 있으면 이 바이트는 암호화되지 않습니다: 핸드셰이크 전에 갑니다.

다중화기를 사용하면 다음이 가능합니다:

- 모든 종류의 피어에 주소 하나, 인증서 하나, 방화벽 규칙 하나,
- 포트 하나 뒤에 장치의 이전 세대와 새 세대,
- 연결을 프라이빗 백엔드로 터널링하는 공개 에지.

포트를 다중화하는지에 대해 양쪽이 합의해야 합니다. 다중화 포트는 TCP 또는 WebSocket입니다. 포트의 모든 호스트를
다중화기를 보는 프로젝트에서 생성하세요. 다른 호스트를 추가하거나 삭제해도 각 호스트는 자기 mux id를 유지합니다
([호스트의 mux id](MANUAL.ko-KR.md#the-mux-id-of-a-host)).

![피어 호스트 네 개가 단일 포트 443을 통해 호스트 하나(Fleet)에 연결을 겁니다. 펌웨어 3.x의 Vehicle과 펌웨어 2.x의 VehicleLegacy는 두 세대, 두 호스트, 두 연결입니다. Dashboard는 운영자 콘솔이고, Service는 진단 도구입니다. 포트 뒤에서 TCP/WebSocket 서버 하나가 모든 소켓을 FleetPort에 넘깁니다. FleetPort는 첫 바이트, 즉 연결을 거는 호스트의 mux id를 읽고, 소켓을 풀링된 Telemetry, TelemetryLegacy, Console 또는 Diagnostics 연결에 둡니다.](docs/img/multiplex-one-port.ko-KR.svg)

<details>
<summary>그림 더 보기</summary>

![호스트 하나(Fleet)를 세 가지 방식으로 배포합니다. 첫째: 다중화기 없이 연결마다 포트 하나와 서버 인스턴스 하나. 둘째: 다중화 포트 443 하나. FleetPort가 첫 바이트를 읽고 Telemetry 또는 Console을 선택합니다. 셋째: 혼합. 공개된 Vehicle과 Dashboard는 포트 443을 공유하지만, Service는 Diagnostics용으로 포트 8443을 유지합니다. 서비스 LAN에서만 Diagnostics에 도달할 수 있습니다.](docs/img/multiplex-shapes.ko-KR.svg)

![릴레이를 거치는 다중화기의 경우. Browser와 Admin은 Edge의 포트 443에 연결을 걸고, Edge가 직접 처리하는 Console과 AdminLink에 도달합니다. Mobile은 같은 포트에 Mobile의 바이트로 연결을 걸어 Mobile과 Backend 사이의 연결인 Query를 사용합니다. Edge는 Backend로 가는 유일한 물리 연결인 EdgeBackend 위의 터널로 Query의 바이트를 운반합니다. Edge만 Backend에 도달할 수 있습니다.](docs/img/dev-19-mux-relayed.ko-KR.svg)

</details>

→ 위: [소켓마다 한 번만 치르는 라우팅 비용](#routing-paid-once-per-socket) ·
해법: [R2](#r2-versioning-without-version-fields) · [R3](#r3-one-public-port-for-many-services) ·
[R16](#r16-an-internal-cluster-protocol-and-a-server-mesh-on-the-same-port) ·
MANUAL: [다중화](MANUAL.ko-KR.md#multiplexing) · [다중화 포트 구성하기](MANUAL.ko-KR.md#wiring-a-multiplexed-port)

<a id="identity-numbers-instead-of-field-tags"></a>
### 식별: 필드 태그 대신 번호

모든 엔터티(프로젝트, 호스트, 연결, Actor, 상태, 분기, pack)는 AdHocAgent가 처음 발견할 때 번호를 받습니다. AdHocAgent는 이
번호를 사용자 파일 맨 위의 **번호 테이블** 두 개에 보관합니다.

IDE로 pack의 이름을 바꾸거나 호스트를 옮길 수 있습니다. 와이어 ID, 다중화 포트에 있는 호스트의 바이트, 사용자 코드가 있는 region은 그대로 유지됩니다.
필드는 pack 안의 위치로 식별되므로, 할당하거나 퇴역시킬 필드 태그가 없습니다. 그래서 같은 타입의 두 필드를 맞바꾸면 다른 pack이
됩니다.

- ✓ IDE의 이름 바꾸기 명령으로 이름을 바꾸세요. 이 명령은 테이블 줄의 참조도 바꿉니다.
- ✗ 손으로 이름을 바꾸지 마세요. 손으로 바꾸면 테이블 줄을 고칠 때까지 AdHocAgent의 다음 실행이 멈춥니다.
- ✗ 번호나, 분기 특성 뒤의 `/*Ā*/` 같은 짧은 표시를 수정하지 마세요. 이것은 AdHocAgent의 것입니다. 사용자의 것은 pack 번호
  뒤의 텍스트, 즉 태그뿐입니다. 분기는 이 태그로 pack을 선택할 수 있습니다. 호스트 번호 뒤의 mux id도 사용자의 것입니다:
  AdHocAgent는 그것을 한 번 주고 절대 바꾸지 않습니다([호스트의 mux id](MANUAL.ko-KR.md#the-mux-id-of-a-host)).

![두 열. 제목이 “번호 - 식별”인 왼쪽 열은 프로젝트, 호스트, 연결, Actor, 상태, 분기, pack을 나열합니다. 각각에 작은 번호 배지가 있습니다. 메모에 따르면 이 선언의 이름을 바꾸거나, 옮기거나, 순서를 바꿔도 아무것도 바뀌지 않습니다. 화살표는 배지에서 그 번호가 키 역할을 하는 대상으로 갑니다. 대상은 다중화 포트에 있는 호스트의 바이트, 생성된 파일 안의 사용자 지정 코드 region, pack의 와이어 ID입니다. 제목이 “위치 - 순서”인 오른쪽 열은 필드 float lat와 float lon을 가진 pack PositionV2를 보여 줍니다. 화살표는 같은 순서의 와이어 바이트 띠로 갑니다: id, lat, lon. 두 필드를 맞바꾸면 띠는 id, lon, lat가 되고, 와이어에서 다른 pack으로 표시됩니다.](docs/img/dev-20-identity-vs-order.ko-KR.svg)

→ MANUAL: [번호 테이블](MANUAL.ko-KR.md#numbers-tables) ·
[테이블의 식별 정보, pack 안의 위치](MANUAL.ko-KR.md#identity-in-a-table-position-in-a-pack) ·
[번호 테이블의 함정](MANUAL.ko-KR.md#pitfalls-of-the-numbers-tables)

<a id="evolution-a-new-generation-is-a-new-host"></a>
### 발전: 새 세대는 새 호스트

AdHoc은 pack의 새 버전을 만들기 위해 pack을 제자리에서 변경하지 않습니다. 배포되었고 업데이트할 수 없는 세대는 **동결된
세대**입니다. 다음 세대는 자기 연결을 가진 새 호스트이며, 동결된 세대 옆에 선언합니다. 다중화기는 두 세대를 포트 하나에 둡니다.

버전 필드도 버전 분기도 없습니다. 연결, 또는 공유 포트의 첫 바이트가 처리기에 어느 세대와 대화하는지 알려 줍니다. 세대를
퇴역시키려면 그 세대를 삭제하세요. 이 방식은 목록으로 나열할 수 있는 피어에 맞고, 개방형 생태계에는 맞지 않습니다.

![명세 하나 안의 두 열. 왼쪽은 동결된 세대입니다: mux id 1인 호스트 VehicleLegacy, 연결 TelemetryLegacy, pack PositionV2. 여기에는 자물쇠와 “배포됨, 수정하지 않음 - 여기를 수정하면 현장의 장치에 파급됩니다”라는 메모가 있습니다. 오른쪽은 자유로운 세대입니다: mux id 2인 호스트 Vehicle, 연결 Telemetry, pack Position과 Alarm. 메모는 “자유롭게 변경: 필드 추가, 타입 변경, 상태 추가”입니다. 두 연결 모두 백엔드 호스트 Fleet에서 끝납니다. 그곳에서 다중화기 FleetPort가 있는 포트 하나가 각 소켓의 첫 바이트를 읽고, 소켓을 TelemetryLegacy 또는 Telemetry에 넘깁니다. 동결된 열을 둘러싼 점선 상자에는 “AdHocAgent .cs~ 목록에 VehicleLegacy가 있으면 안 됩니다”라는 레이블이 있습니다.](docs/img/dev-21-generations.ko-KR.svg)

<details>
<summary>그림 더 보기</summary>

![어떤 수정이 와이어를 바꾸는지 두 열로 보여 줍니다. 그 위의 한 줄: 와이어 상의 pack은 와이어 ID와 선언 순서대로의 필드입니다. 이 줄은 엔터티에는 번호가 있고 필드에는 위치가 있다는 것도 말합니다. 왼쪽, 초록색: 와이어는 그대로이고, 이전 피어와 새 피어가 여전히 서로를 이해합니다. 이 수정은 다음과 같습니다. IDE에서 pack, 호스트, 연결, Actor 또는 상태의 이름 바꾸기. 타입과 위치를 유지한 채 필드 이름 바꾸기. 파일 안 선언의 순서 바꾸기. 주석 수정(어떤 호스트에도 파급되지 않음). 사용자 지정 특성 변경(코드에서 상수가 됨). 호스트에 언어 추가. 원시 타입 필드를 문자열 너머로 옮기기(두 시퀀스 모두 변하지 않음). 오른쪽, 주황색: 와이어가 바뀌므로 양 끝을 다시 생성하고 함께 배포하세요. 이 수정은 다음과 같습니다. 위치와 관계없이 필드 추가 또는 제거. 필드의 타입, 범위 또는 인코딩 변경. lat와 lon처럼 한 시퀀스의 두 필드 맞바꾸기. 이 세 수정은 각각 다른 pack을 만듭니다. pack의 변환 체인 변경: 다른 바이트. 분기가 pack을 보내기 시작하거나 더 이상 보내지 않음: 다른 와이어 ID. 열거형이나 상수 집합 변경: 다른 값. 연결의 상태나 분기 변경: 다른 흐름. 맨 아래의 파란 띠: AdHocAgent .\FleetProtocol.cs~는 무엇이든 생성하기 전에 수정이 파급되는 모든 호스트를 나열합니다. 자물쇠 옆: 동결된 세대는 목록에 있으면 안 됩니다.](docs/img/readme-edit-impact.ko-KR.svg)

</details>

→ 해법: [R2](#r2-versioning-without-version-fields) · MANUAL: [프로토콜의 발전](MANUAL.ko-KR.md#evolving-a-protocol) ·
[와이어를 바꾸는 것과 바꾸지 않는 것](MANUAL.ko-KR.md#what-changes-the-wire-and-what-does-not) ·
[새 세대는 새 호스트](MANUAL.ko-KR.md#a-new-generation-is-a-new-host)

<a id="impact-report-which-hosts-an-edit-reaches"></a>
### 영향 보고서: 수정이 파급되는 호스트

`AdHocAgent .\MyProtocol.cs~` 명령은 명세를 이전 버전과 비교합니다. 기본적으로 이전 버전은 마지막 배포가 저장한 버전입니다. 이
명령은 어떤 호스트를 업데이트해야 하는지와 그 이유를 보여 주는 HTML 페이지 하나를 씁니다. 이 명령은 번호 테이블로 이름 변경을
찾고, 업로드 없이, 휘발성 UUID 없이 사용자 컴퓨터에서 실행됩니다.

페이지에는 같은 답이 JSON 한 줄로도 들어 있습니다. 그 결과 수정이 동결된 세대에 영향을 미치면 파이프라인이 빌드를 실패시킬 수
있습니다:

![왼쪽에서 오른쪽으로의 흐름. 명세 상자가 두 개 있습니다. 첫째는 “현재: FleetProtocol.cs와 그 가져오기”입니다. 둘째는 “이전: 파일, 폴더, 또는 내용이 다른 가장 최근 배포 백업의 .description 폴더”입니다. 둘 다 상자 하나로 들어갑니다: “AdHocAgent .cs~: .cs 작업의 파서, 로컬, 업로드 없음, 두 파일 모두 쓰지 않음, UUID 필요 없음”. 여기서 출력 두 개가 나옵니다. 콘솔 상자는 “have to be updated (3): Fleet, Vehicle, VehicleLegacy”를 나열합니다. 페이지 상자 “FleetProtocol.changes.html”에는 update, new, removed, not reached 레이블이 붙은 타일 네 개와 접힌 섹션이 있습니다. 페이지 상자 맨 아래에는 “script id adhoc-impact: JSON 한 줄” 레이블이 붙은 숨겨진 띠가 있습니다. 여기서 화살표가 “CI 스크립트: jq / ConvertFrom-Json - 동결된 호스트가 update 또는 removed에 있으면 실패” 상자로 갑니다.](docs/img/dev-21-impact-report.ko-KR.svg)

```shell
AdHocAgent ./FleetProtocol.cs~ > impact.log    # 리디렉션됨: 브라우저 없음
grep -o '<script type="application/json" id="adhoc-impact">.*</script>' FleetProtocol.changes.html \
  | sed 's/<[^>]*>//g' > impact.json
jq -e '(.update + .removed) | index("VehicleLegacy") | not' impact.json \
  || { echo "the frozen generation VehicleLegacy is reached"; exit 1; }
```

→ MANUAL: [.cs~ 영향 보고서](MANUAL.ko-KR.md#the-cs-impact-report) ·
[파이프라인에서 동결된 세대 지키기](MANUAL.ko-KR.md#guarding-a-frozen-generation-in-a-pipeline)

<a id="reuse-extend-import-modify"></a>
### 재사용: 확장, 가져오기, 변경

명세는 다른 명세를 복사하지 않고 기반으로 사용할 수 있습니다. 기반은 공유 pack 라이브러리, 공급업체의 프로토콜, 또는 사용자
서비스의 공개 프로토콜일 수 있습니다:

![라이브러리 프로젝트와 그것을 확장하는 프로젝트. 맨 아래에는 Library.cs의 interface Library가 있습니다. 다른 사람의 명세이며, 그 선언은 수정하지 않습니다. 여기에는 번호 0인 호스트 Server와 번호 1인 Client, 연결 Link가 있습니다. pack은 Hello id 0, Stamp id 1, Info id 2, 그리고 Zstd로 표시된 Trace입니다. 굵은 파란 화살표가 위로 향하며, “extends: 모든 것이 들어옴”(호스트, 연결, pack, 열거형, 그 번호와 와이어 ID와 함께) 레이블이 붙어 있습니다. 이 화살표는 사용자의 것으로 그려진 MyProject.cs의 interface MyProject : Library로 갑니다. MyProject에는 자기 프로젝트에서 번호 0인 새 호스트 Metrics와 id 2인 새 pack Sample이 있습니다. 또 Server에서 Metrics로 가는 새 연결 ServerToMetrics와 변경자 두 개가 있습니다. 변경자는 hops를 제거한 TraceCut : Modify<Trace>와 Zstd(9)를 쓰는 TraceChain : Modify<Trace>입니다. “Modify<>는 제자리에서 수정” 레이블이 붙은 점선 화살표가 두 변경자에서 오른쪽으로, 생성된 그대로의 구성된 프로젝트로 갑니다. 이 프로젝트에는 호스트 Server, Client, Metrics와 연결 Link, ServerToMetrics가 있습니다. pack은 Hello 0, Stamp 1, Info 2, Sample 2이며, 새것은 초록색입니다. Trace에는 필드 origin만 있고, hops에는 취소선이 그어져 있습니다. Trace는 모든 호스트에서, Library의 Client와 Server에서도 Zstd(9)로 압축됩니다. 그 아래: 필드는 병합되고, 특성은 교체되며, 가장 위 계층이 우선합니다. AdHocAgent는 모든 교체(Zstd에서 Zstd(9)로)를 로그에 기록합니다. 맨 아래에 배지 세 개가 있습니다. “: Library”는 프로젝트 전체를 확장합니다. “_<X>”는 연결 하나를 가져오거나 열거형 또는 상수 집합을 브로드캐스트합니다. “Modify<T>”는 가져온 pack, 열거형, 상수 집합 또는 호스트를 수정합니다.](docs/img/readme-reuse.ko-KR.svg)

| 메커니즘 | 선언 방식 | 하는 일 |
|:--|:--|:--|
| 프로젝트 **확장하기** | `interface MyProject : Library` | `Library`와 `Library`가 확장하는 프로젝트의 모든 호스트, 연결, 다중화기, pack, 열거형, 상수 집합을 포함합니다 |
| 선언 하나 **가져오기** | 프로젝트의 기본 클래스 목록에 있는 `_<...>` | 연결 하나를 추가하거나, 열거형 또는 상수 집합을 모든 호스트에 브로드캐스트합니다 |
| 가져온 선언 **변경하기** | `class M : Modify<Target> { }` | pack의 필드를 수정하고 특성을 교체합니다<br>열거형 또는 상수 집합의 멤버를 제거합니다<br>호스트에 언어를 추가합니다<br>연결에 Actor와 상태를 추가합니다 |

가져온 호스트와 pack은 자기 번호와 와이어 ID를 유지합니다. 사용자 프로젝트는 자기 호스트에 0부터 번호를 매기고, 사용자 pack은 자신이
만나는 가져온 pack의 와이어 ID보다 위에서 가장 낮은 빈 와이어 ID를 받습니다. AdHoc 자체의 생성기 서비스도 이 방식으로
[`AdhocProtocol.cs`](AdhocProtocol.cs) 파일을 확장합니다.

→ MANUAL: [명세 재사용](MANUAL.ko-KR.md#reusing-descriptions) · [프로젝트 확장하기](MANUAL.ko-KR.md#extending-a-project) ·
[가져온 선언 변경하기: `Modify<>`](MANUAL.ko-KR.md#modifying-imported-declarations-modify)

<a id="adhocagent-one-command-line-tool-for-every-task"></a>
### AdHocAgent: 모든 작업을 위한 명령줄 도구 하나

![AdHocAgent의 첫 인수가 작업을 선택합니다. 왼쪽의 터미널 열에는 명령줄 여섯 개가 있고, 각각 결과로 가는 화살표가 있습니다. 인수 없는 AdHocAgent는 도움말을 출력하고 템플릿 MyProtocolDescription.cs를 씁니다. 휘발성 UUID를 붙인 AdHocAgent는 AdHocAgent.toml에 PersonalVolatileUUID를 저장합니다. 파란색으로 그려진 AdHocAgent .\MyProtocol.cs는 명세를 로컬에서 검사하고 업로드하며, 코드는 수신 폴더로 와서 배포됩니다. AdHocAgent .\MyProtocol.cs~는 영향 보고서 MyProtocol.changes.html과 스크립트용 JSON을 씁니다. AdHocAgent .\MyProtocol.md는 라우트를 수정한 후 수신 폴더를 다시 배포합니다. AdHocAgent .\MyProtocol.cs?는 AdHoc Observer, 즉 localhost:4321의 대화형 다이어그램을 시작합니다. .cs 결과를 제외한 모든 결과에는 초록색 “로컬” 배지가 있습니다. 점선 경계가 “사용자 컴퓨터”와 “네트워크”를 나눕니다. 경계를 넘는 선은 .cs 결과와 노란 상자, 즉 클라우드 서비스인 생성기를 잇는 선뿐입니다. 명세가 나가고, 생성된 코드가 돌아옵니다. 로컬 검사 후 이 선을 넘는 것은 .cs 작업뿐입니다. 맨 아래의 메모: AdHocAgent MyProtocol.cs는 폴더가 있든 없든 파일 이름을 받습니다. AdHocAgent는 UUID를 형태로 알아보고, 없는 파일을 보고합니다. 작은 메모: CI의 ADHOC_PARSE_ONLY=1은 업로드 없이 끌어오기 요청을 검사합니다.](docs/img/readme-agent-tasks.ko-KR.svg)

| 명령 | 작업 | 사용자 컴퓨터 밖으로 나가는 것 |
|:--|:--|:--|
| `AdHocAgent` | 도움말 출력, 템플릿 `MyProtocolDescription.cs` 작성 | - |
| `AdHocAgent <your-volatile-uuid>` | `AdHocAgent.toml` 파일에 개인 휘발성 UUID 저장 | - |
| `AdHocAgent .\MyProtocol.cs` | 명세 검사, 업로드, 생성된 코드 수신, 배포 | 로컬 검사를 통과한 **명세** |
| `AdHocAgent .\MyProtocol.cs~` | [영향 보고서](#impact-report-which-hosts-an-edit-reaches) | - |
| `AdHocAgent .\MyProtocol.md` | 라우트 변경 후 받은 코드 재배포 | - |
| `AdHocAgent .\MyProtocol.cs?` | [AdHoc Observer](#adhoc-observer-the-description-as-live-diagrams) | - |

파이프라인에서 `ADHOC_PARSE_ONLY=1`은 명세를 검증하고 업로드하지 않습니다. `NO_COLOR`는 출력에서 색을 없앱니다.

→ 위: [시작하기](#getting-started) · MANUAL: [AdHocAgent](MANUAL.ko-KR.md#adhocagent) ·
[파이프라인에서 AdHocAgent 실행](MANUAL.ko-KR.md#running-adhocagent-in-a-pipeline) · [UUID](MANUAL.ko-KR.md#uuid)

<a id="deployment-routes-smart-merge-backups"></a>
### 배포: 라우트, 스마트 병합, 백업

코드를 생성할 때마다 AdHocAgent는 배포 지침 파일에 지정된 대로 받은 코드를 배포합니다. AdHocAgent는 이 Markdown 파일을 한 번
쓰고, 그다음에는 사용자가 이 파일을 수정합니다:

- 각 호스트 줄의 끝에 라우트를 쓰세요.
- 사용하지 않는 호스트에는 `⛔` 표시를 붙이세요.

사용자 코드는 생성된 파일의 **주입 지점**에 있고, **스마트 병합**은 사용자 코드를 새 버전마다 옮겨 넣습니다. region이 사라지면
배포는 아무것도 쓰기 전에 멈춥니다. 배포가 파일을 덮어쓰거나 삭제하기 전에 AdHocAgent는 그 파일의 백업을 복원 스크립트와 함께
만듭니다.

![재생성 루프, 시계 방향, 번호가 붙은 다섯 칸. 1: 사용자 명세인 MyProtocol.cs 수정. 2: AdHocAgent .\MyProtocol.cs~가 수정이 파급되는 호스트를 로컬에서 보여 줍니다. 3: AdHocAgent .\MyProtocol.cs가 검사하고 업로드하며, 생성기가 생성합니다. 4: 배포: MyProtocol.md의 라우트, 포매터 같은 처리 단계, 사용자 파일로의 스마트 병합, 백업과 복원 스크립트. 5: 사용자 프로젝트(gen, lib, 사용자 코드)를 빌드하고 실행한 다음, 다시 수정으로 돌아갑니다. 루프 가운데에는 생성된 파일의 주입 지점 하나가 있습니다. 여기에는 #region> Actor, 사용자 코드, 그리고 뒤에 엔터티 번호 Āÿÿ와 .Actor가 붙은 #endregion>이 보입니다. 레이블에 따르면 엔터티 번호가 키이므로, 주입 지점은 재생성과 이름 변경 후에도 살아남습니다. 수정된 생성 블록은 유지되며, 생성기가 그 블록을 바꿨으면 todo 메모가 붙습니다. 점선이 주입 지점에서 스마트 병합 단계로 갑니다. 배포 칸 아래의 빨간 설명선: 사용자 코드가 있는 region이 새 파일에서 사라졌습니다. 배포는 쓰기 전에 멈추고 Remove it and go on? (y/N)이라고 묻습니다. 보라색 설명선이 백업 단계에 이어져 있습니다: 백업 폴더 MyProtocol_5와 restore.bat, restore.ps1, restore.sh, 그리고 원본 명세인 .description. 색 범례: 사용자의 것, 로컬 검사, 생성기, 배포, 백업, 멈춤 프롬프트.](docs/img/readme-regenerate-loop.ko-KR.svg)

> [!WARNING]
> 각 호스트는 생성된 코드만 있는 폴더(예: 소스 옆의 `protocol` 폴더)로 라우팅하세요. 호스트를 프로젝트 루트로 절대 라우팅하지
> 마세요. 대상 폴더는 생성기의 것입니다. 이전 배포가 이 폴더에 쓴 파일을 이번 배포가 쓰지 않으면 AdHocAgent는 그 파일을
> 백업하고 삭제합니다. 첫 배포에서는 이 규칙이 폴더의 각 파일에 적용됩니다.

<details>
<summary>스마트 병합이 주입 지점의 각 블록을 처리하는 방식</summary>

![배포 전후의 주입 지점 하나를 세 열로 보여 줍니다: 받은 버전, 배포 전 사용자 파일, 배포 후 사용자 파일. 손대지 않은 생성 블록은 생성기의 새 버전으로 교체됩니다. 사용자가 수정한 블록은 유지되고, 태그에 연필 표시가 붙습니다. 이 블록에는 생성기의 새 버전이 담긴 todo 메모도 붙습니다. 사용자가 삭제한 블록은 사용자의 마지막 블록 뒤에 다시 나타납니다. 생성기가 없앴지만 사용자 코드가 있는 블록은 주석 처리되어 todo 메모 아래에 남습니다. 블록 사이의 사용자 자체 줄은 바뀌지 않고 그대로 통과합니다. 아래: 받은 파일에서 ID가 사라진 region은 고아 코드 프롬프트 Remove it and go on? (y/N)으로 이어집니다.](docs/img/dev-25-smart-merge.ko-KR.svg)

</details>

→ MANUAL: [배포와 스마트 병합](MANUAL.ko-KR.md#deployment-and-smart-merge) · [스마트 병합](MANUAL.ko-KR.md#smart-merge) ·
[주입 지점](MANUAL.ko-KR.md#injection-points) · [자동 백업과 복원](MANUAL.ko-KR.md#automated-backups-and-restoration)

<a id="adhoc-observer-the-description-as-live-diagrams"></a>
### AdHoc Observer: 실시간 다이어그램으로 보는 명세

`AdHocAgent .\MyProtocol.cs?` 명령은 명세를 브라우저의 `http://localhost:4321/`에 대화형 다이어그램으로 그립니다. 다이어그램은
다음을 보여 줍니다:

- 호스트와 호스트 사이의 연결,
- 모든 pack의 필드,
- 모든 연결의 상태 머신.

다이어그램은 사용자의 수정을 따라가고, 선언 위치에서 IDE를 열며, 엔터티의 이름을 바꿔도 레이아웃을 유지합니다. Observer는
사용자 컴퓨터에서 실행됩니다: 아무것도 업로드하지 않고, 휘발성 UUID도 필요 없습니다. 전체 가이드는 [OBSERVER.md](OBSERVER.md)입니다.

![동작 중인 AdHoc Observer. 왼쪽에는 가져오기와 함께 명세 파일 MyProtocol.cs가 있고, 초록 배지 세 개(로컬, 업로드 없음, UUID 없음)가 붙은 명령 AdHocAgent .\MyProtocol.cs?가 있습니다. 그 아래의 메모: 브라우저는 파싱된 모델, 즉 생성기가 받는 것과 같은 Project pack을 받습니다. “WebSocket - AdHoc pack” 레이블이 붙은 파란 양방향 화살표가 명령과 localhost:4321의 브라우저 창을 잇습니다. 파일에서 브라우저로 가는 주황 화살표에는 “저장 → 다시 그리기”, 파일로 돌아가는 파란 화살표에는 “IDE에서 열기”라고 쓰여 있습니다. 창에는 검색 필드, 호스트와 pack과 연결의 접을 수 있는 트리, Save Diagram 버튼이 있는 사이드바가 있습니다. 캔버스는 C#으로 생성된 호스트 Vehicle과 VehicleLegacy, Java로 생성된 Fleet을 자기 pack을 나열하는 상자로 보여 줍니다. 연결 Telemetry와 TelemetryLegacy가 이들을 잇습니다. 팝업 “연결을 오른쪽 클릭: 상태 머신”은 “l: Position, Alarm” 레이블이 붙은 루프가 있는 상태 Start를 보여 줍니다. 팝업 “pack을 왼쪽 클릭: 필드”는 Position: double lat, double lon, float speed를 나열합니다. 노란 스티커 “배경을 두 번 클릭”도 있습니다. 아래에 설명선 세 개가 있습니다. 첫째: 파일을 저장하면 다이어그램이 따라옵니다. 페이지가 요청하고, AdHocAgent가 파일을 다시 읽고, 페이지가 파싱 오류를 보여 줍니다. 둘째: 소스로 이동. IDE가 show_code_exe와 show_code_args로 설정한 줄과 문자 위치에서 열립니다. 셋째(폴더 아이콘): 출력 폴더는 엔터티 번호를 키로 레이아웃과 스티커를 보관하므로, 이름을 바꿔도 레이아웃이 유지됩니다.](docs/img/readme-observer.ko-KR.svg)

<details>
<summary>AdHoc Observer 스크린샷</summary>

![localhost:4321의 브라우저에서 본 AdHoc Observer 스크린샷. 최소 명세를 보여 줍니다: TypeScript로 생성된 호스트 Server와 Java로 생성된 Client가 상자로 그려지고, Channel이라는 연결로 이어져 있습니다. 각 호스트는 pack PacketToClient, PacketToServer, SharedPack을 나열합니다. 화살표는 호스트가 pack을 보내는지, 받는지, 둘 다인지를 보여 주며, “transmittable”, “receivable”, “transmittable and receivable”이라는 주석이 달려 있습니다. 오른쪽 창은 pack을 나열합니다.](https://github.com/AdHoc-Protocol/AdHoc-protocol/assets/29354319/acc420a1-b2bf-4579-9ee6-5336ad155d4f)

</details>

<a id="roles-and-rights-who-may-use-a-pack-an-actor-an-rpc"></a>
### 역할과 권한: 누가 pack, Actor, RPC를 사용할 수 있는가

역할군은 `[Role]` 열거형입니다:

- `Editor = Viewer`는 `Viewer`보다 상위입니다.
- `Auditor = Viewer - Editor`는 `Editor`와 함께 부여되지 않습니다.
- `Writers = Editor | Admin`은 명명된 집합입니다.

권한은 두 곳에 씁니다:

- 역할에: `[Can<Pack Set>]`,
- 권한이 보호하는 대상에: pack, Pack Set, Actor 또는 RPC 메서드에 붙이는 `[Role(Staff.Editor)]`.

AdHocAgent는 권한 매트릭스를 번호 테이블에 씁니다. 생성된 코드는 pack을 파싱하기 전과 보내기 전에 AND 연산 하나로 pack을
검사합니다. 모든 거부는 실패 처리기로 갑니다:

- 역할이 허용하지 않는 pack을 받으면 연결이 재설정됩니다.
- 역할이 허용하지 않는 송신은 일어나지 않고, `send`는 false를 반환합니다.

다른 명세를 확장하는 명세는 `[Modify<Staff>]`로 역할을 수정합니다. 각 호스트는 주입 지점에서 어떤 검사든 재정의할 수 있습니다.

→ 해법: [R23](#r23-roles-and-rights-who-may-use-what-on-one-host) · MANUAL: [역할과 권한](MANUAL.ko-KR.md#roles-and-rights)

<a id="network-configurations-every-way-in-chosen-per-connection"></a>
### 네트워크 구성: 연결마다 선택하는 모든 진입 경로

연결은 다음 위에서 동작할 수 있습니다:

- **전송 계층:** TCP, WebSocket, UDP.
- **암호화:**
  - 클라이언트와 서버의 TLS 1.3,
  - 피어의 증명된 키를 사용하는 Noise NK, IK, XX, KK,
  - 자체적으로 봉인되고 서명된 pack.

  TLS, WebSocket 프레임, Noise는 데이터를 복사하지 않고 소켓 버퍼에서 제자리로 동작합니다.
- 위의 어느 것 아래에도 둘 수 있는 **Multiplex**.

사용자가 소유하지 않은 쪽에는 TLS를 사용하세요. 이 경우 인증 기관이 서버를 확인합니다. 양 끝을 모두 사용자가 소유하고 키가
클라이언트와 함께 나가면 Noise를 사용하세요. Noise에는 인증서가 필요 없고, 연결이 시작될 때 합의할 것도 없습니다.

서버는 연결이 들어오는 주소에 따라 연결마다 선택합니다. 그 결과 포트 하나가 TLS를 쓰는 직접 클라이언트와, TLS를 스스로 종료한
CDN을 모두 처리합니다. [R24](#r24-one-server-reached-through-cloudflare-and-directly)는 이 세 줄을 보여 줍니다. 이 구성은 모든
언어에서, 그리고 와이어에서 같으며, 암호화하지 않는 호스트는 암호화 비용을 전혀 내지 않습니다.

→ 해법: [R24](#r24-one-server-reached-through-cloudflare-and-directly) ·
MANUAL: [네트워크 구성](MANUAL.ko-KR.md#network-configurations)

<a id="when-adhoc-is-not-the-right-tool"></a>
## AdHoc이 맞지 않는 경우

AdHoc은 피어가 알려진 시스템을 위한 것입니다. 이런 피어는 사용자가 배포하고 목록으로 나열할 수 있으며, 바이트 하나하나와 버퍼
하나하나의 비용이 사용자에게 중요합니다. 다른 시스템에는 일반 텍스트 요청/응답 설계가 더 나은 선택인 경우가 많습니다. 이것을
일찍 알면 시간을 절약할 수 있습니다.

![AdHoc이 맞는 곳을 나란히 놓인 카드 두 장으로 보여 줍니다. 왼쪽 카드는 체크 표시가 있는 “AdHoc이 맞음”입니다. 항목: 사용자가 배포하고 목록으로 나열할 수 있는 피어(서비스, 장치, 앱, 콘솔). 바이트와 CPU가 중요한 높은 메시지 속도. 크거나 실시간인 페이로드(파일, 미디어, 스트림). 단계가 있고 양쪽에서 푸시가 오는 대화. 데이터를 읽으면 안 되지만 schema 없이 라우팅하거나 저장하는 중간 계층. 여러 언어(C++, Rust, C#, Java, Go, TypeScript, Swift, C, Dart, Python)로 된 프로토콜 하나. 오른쪽 카드는 페이지 아이콘이 있는 “텍스트 요청/응답이 더 맞음”입니다. 항목: 만날 일이 없는 클라이언트가 있는 개방형 공개 API. 세대 수에 제한 없이, 영원히, 독립적으로 바뀌는 피어. 사람이 눈으로 읽거나 범용 중개자가 파싱하는 트래픽. 바이트가 중요하지 않은 드물고 작은 호출. 두 카드 아래의 띠: AdHoc은 세대를 별도 호스트로 유지합니다. 이것은 알려진 피어 집단에는 맞지만, 제한 없는 생태계에는 맞지 않습니다.](docs/img/readme-fit.ko-KR.svg)

<a id="where-adhoc-does-not-fit"></a>
### AdHoc이 맞지 않는 곳

- **개방형 생태계.** AdHoc은 pack을 제자리에서 변경하지 않습니다: 어느 위치에든 필드를 추가하면 다른 pack이 됩니다. AdHoc은
  동결된 세대를 별도 호스트로 유지합니다. 이 방식은 출시한 장치와 사용자가 제어하는 클라이언트에는 통합니다. 만날 일이 없는
  클라이언트가 있고 세대 수에 제한이 없는 공개 API에는 통하지 않습니다.
- **눈으로 읽는 트래픽.** 와이어에서 pack은 ID와 위치 순서의 필드일 뿐이며, 이름도, 태그도, 앞에 붙는 길이도 없습니다. 명세가
  없으면 캡처한 패킷은 의미가 없고, 범용 프록시는 그 패킷을 검사할 수 없습니다.
- **드물고 작은 호출.** 어떤 시스템은 1분에 작은 호출을 몇 번만 합니다. 이런 시스템에서는 바이트, 메모리, 파싱 시간이 줄어드는
  효과가 너무 작아서 명세, 생성기, 생성된 코드의 비용을 감당할 수 없습니다.

<a id="limits-of-adhoc-today"></a>
### 현재 AdHoc의 한계

| 한계 | 사용자에게 의미하는 것 |
|:--|:--|
| **TypeScript는 연결을 걸기만 합니다** | TypeScript 호스트(예: 브라우저 대시보드)에는 서버 쪽도 UDP 전송 계층도 없으므로, 항상 이 호스트가 연결을 엽니다.<br>다른 언어에는 수신 대기 포트와 UDP가 있습니다(Dart는 `dart:io`에서만 UDP를 지원합니다). |
| **생성기는 클라우드 서비스입니다** | 코드를 생성하려면 네트워크 연결과 개인 휘발성 UUID가 필요합니다.<br>다음 작업은 사용자 컴퓨터에서 실행됩니다: 명세 검사(`ADHOC_PARSE_ONLY=1`), 영향 보고서, 재배포.<br>요청 시 같은 생성기를 사용자 네트워크 안의 장치로도 사용할 수 있습니다. |
| **필드 순서가 곧 와이어 형식입니다** | 같은 타입의 두 필드 순서를 바꾸거나 필드를 추가하면 프로토콜이 바뀝니다. 그러면 pack의 양 끝을 다시 생성하고 함께 배포해야 합니다. |
| **`[ChaCha20]` 특성은 숨기지만 인증하지 않습니다** | 암호문이 변경되어도 수신기는 이를 감지하지 못합니다.<br>암호화된 전송 계층은 각 레코드를 인증하지만, 물리 연결마다 따로 인증합니다. 그 결과 릴레이를 거치는 종단 간 암호화 알고리즘은 릴레이가 데이터를 읽지 못하게 하지만, 데이터를 변경하는 것은 막지 못합니다.<br>무결성이 필요하면 연결에 `[Noise]`를 쓰거나, 릴레이를 거치는 터널이면 가상 연결에 쓰세요. 사용자 자체 MAC 단계도 사용할 수 있습니다. |
| **전달 보장에는 비용이 듭니다** | 보내는 쪽은 받는 쪽이 확인할 때까지 전달이 보장된 각 pack의 복사본을 보관합니다: 먼저 메모리에, 그다음 디스크에 보관하며, 한도는 기본적으로 100 MB입니다.<br>보장은 보내는 쪽의 세션이 유지되는 동안만 지속됩니다. 보내는 쪽이 비정상 종료되어 저널을 잃으면 받는 쪽은 재동기화해야 합니다. |
| **처리기는 차단되면 안 됩니다** | 사용자 처리기는 수신 루프와 송신 루프에서 실행됩니다. 차단되는 처리기는 자기 방향 전체를 멈추고, 같은 스레드를 공유하는 다른 연결도 멈춥니다. 오래 걸리는 작업은 다른 스레드에 맡기세요. |
| **릴레이는 절대 읽지 않습니다** | 생성된 릴레이는 읽을 수 없는 바이트를 전달합니다. 내용을 측정, 필터링 또는 트랜스코딩해야 하는 중간 호스트는 사용자 코드로 스트림을 소비해야 합니다. AdHoc은 그런 호스트를 생성하지 않습니다. |
| **운영 체제가 없으면 기본 제공 단계도 없습니다** | `[Zstd]`, `[ChaCha20]`, `[Envelope]`, `[Noise]`는 런타임이 운영 체제를 통해 로드하는 네이티브 라이브러리를 사용합니다. 운영 체제가 없는 마이크로컨트롤러의 호스트는 이들을 사용할 수 없습니다.<br>그런 호스트에서는 사용자 코드가 전송 계층을 제공합니다. Rust와 C++에서는 사용자 코드가 메모리 할당자도 제공합니다. 시계는 시간 제한과 기한에만 필요합니다. |

바이너리 pack과 텍스트 페이로드의 장단점은
[HTTP가 아닌 바이너리 프로토콜을 쓰는 이유](#why-a-binary-protocol-not-http)를 참조하세요.

→ MANUAL: [별도 세대가 맞는 경우](MANUAL.ko-KR.md#when-separate-generations-fit) ·
[AdHoc의 대상 언어](MANUAL.ko-KR.md#target-languages-of-adhoc) · [UDP 연결](MANUAL.ko-KR.md#udp-connections) ·
[와이어 형식의 일부인 필드 순서](MANUAL.ko-KR.md#the-order-of-fields-is-part-of-the-wire-format) ·
[기본 제공 단계 - Zstd, ChaCha20, Envelope, Noise](MANUAL.ko-KR.md#built-in-stages---zstd-chacha20-envelope-and-noise) ·
[전달 보장](MANUAL.ko-KR.md#guaranteed-delivery) ·
[스레드: 수신 루프와 송신 루프](MANUAL.ko-KR.md#threads-the-receive-loop-and-the-transmit-loop) ·
[중간 계층이 할 일 고르기](MANUAL.ko-KR.md#choosing-what-the-middle-tier-does)

<a id="learn-more"></a>
## 자세히 알아보기

<a id="manualmd-part-by-part"></a>
### MANUAL.md 부별 안내

[MANUAL.md](MANUAL.ko-KR.md)는 전체 개발자 매뉴얼입니다. 이 매뉴얼은 다음을 설명합니다:

- 명세를 작성하는 방법,
- 생성기가 명세로 만드는 것,
- 생성된 코드가 런타임에 동작하는 방식.

이 매뉴얼은 이 페이지와 같은 모델과 파이프라인을 사용합니다.

![MANUAL.md 지도. 맨 위에는 파이프라인이 왼쪽에서 오른쪽으로 상자 여섯 개로 있습니다: 명세, AdHocAgent, 생성기, 호스트별 코드, 배포, 런타임. 각 상자에는 그것을 설명하는 장 번호가 있습니다. 명세: 2, 22. AdHocAgent: 23. 생성기: 1, 23. 호스트별 코드: 9. 배포: 24. 런타임: 1, 12, 26. 그 아래에는 모델이 프로젝트에서 바이트까지 내려가는 띠의 스택으로 있습니다. 각 띠에는 해당 장이 있습니다. 프로젝트: 2 명세 파일, 19 번호 테이블, 20 발전, 21 재사용. 호스트: 9 호스트, 언어. 연결: 10 연결, 13 세션과 UDP, 17 가상 연결, 18 다중화. Actor, 상태, 분기: 11 Actor, 상태, 분기, 12 Actor 종류, 25 역할과 권한. pack: 3 pack, 7 pack 만들기, 8 Pack Set, 16 trim. 필드: 4 필드와 타입, 5 상수와 열거형. 바이트: 6 값에서 바이트로, 14 스트림, 15 변환 체인, 27 암호화. 오른쪽에는 “여기서 시작” 패널이 있습니다. 이 패널은 1 AdHoc의 동작 방식, 별도 가이드인 시작하기로 가는 화살표, 그다음 필요한 부분을 보여 줍니다. 참조용으로는 22 특성(카탈로그), 1 AdHoc 용어집, 23 모든 AdHocAgent 옵션을 보여 줍니다.](docs/img/readme-manual-map.ko-KR.svg)

| 부 | 장 | 다루는 내용 |
|:--|:--|:--|
| **I. 개요** | [AdHoc의 동작 방식](MANUAL.ko-KR.md#how-adhoc-works) · [시작하기](GETTING_STARTED.ko-KR.md) · [명세 파일](MANUAL.ko-KR.md#the-description-file) | 파이프라인, 모델, 방향마다 버퍼 하나를 쓰는 런타임, 첫 실행, [용어집](MANUAL.ko-KR.md#glossary-of-adhoc-terms) |
| **II. 데이터** | [Pack](MANUAL.ko-KR.md#packs) · [필드와 타입](MANUAL.ko-KR.md#fields-and-types) · [상수와 열거형](MANUAL.ko-KR.md#constants-and-enums) · [값이 바이트가 되는 방식](MANUAL.ko-KR.md#how-values-become-bytes) | pack이 운반할 수 있는 것, 와이어 상의 정확한 바이트 |
| **III. 데이터 구성** | [pack으로 pack 만들기](MANUAL.ko-KR.md#building-packs-from-packs) · [Pack Set](MANUAL.ko-KR.md#pack-sets) | 공유 필드, 헤더, 이름과 태그와 범위로 pack 선택하기 |
| **IV. 호스트** | [호스트, 언어, 생성된 코드](MANUAL.ko-KR.md#hosts-languages-generated-code) | 언어, 그리고 생성된 객체 또는 사용자 자체 구조체 |
| **V. 대화** | [연결](MANUAL.ko-KR.md#connections) · [Actor, 상태, 분기](MANUAL.ko-KR.md#actors-states-branches) · [Actor 종류와 런타임의 Actor](MANUAL.ko-KR.md#actor-kinds-and-the-actor-at-runtime) | 상태 머신, RPC, 타이머, 그룹, 스레드 |
| **VI. 전달과 전송 계층** | [세션, 전달 보장, UDP](MANUAL.ko-KR.md#sessions-guaranteed-delivery-udp) · [스트림](MANUAL.ko-KR.md#streams) · [변환 체인](MANUAL.ko-KR.md#transform-chains) · [Trim](MANUAL.ko-KR.md#trims) · [가상 연결과 릴레이](MANUAL.ko-KR.md#virtual-connections-and-relays) · [다중화](MANUAL.ko-KR.md#multiplexing) | 소켓을 잃어도 이어지는 전달, 임의 크기의 페이로드, 압축과 암호화, 저장소, 릴레이, 공유 포트 |
| **VII. 식별, 발전, 재사용** | [번호 테이블](MANUAL.ko-KR.md#numbers-tables) · [프로토콜의 발전](MANUAL.ko-KR.md#evolving-a-protocol) · [명세 재사용](MANUAL.ko-KR.md#reusing-descriptions) | 식별 번호, 세대, 영향 보고서, 프로젝트 확장 |
| **VIII. 참조와 도구** | [특성](MANUAL.ko-KR.md#attributes) · [AdHocAgent](MANUAL.ko-KR.md#adhocagent) · [배포와 스마트 병합](MANUAL.ko-KR.md#deployment-and-smart-merge) | 모든 특성, 모든 명령과 옵션, 배포 |
| **IX. 접근 제어** | [역할과 권한](MANUAL.ko-KR.md#roles-and-rights) | 역할, 역할의 권한, 변경자, 권한 매트릭스, 생성된 검사 |
| **X. 네트워크** | [네트워크 구성](MANUAL.ko-KR.md#network-configurations) · [암호화와 인증](MANUAL.ko-KR.md#encryption-and-authentication) | 전송 계층, 연결 설정, 암호화와 인증 |

**AI 어시스턴트용 AI.md.** [AI.md](AI.md)에는 MANUAL.md의 사실이 AI 모델용으로 압축된 형태로 들어 있습니다. AdHoc과 함께 AI
어시스턴트를 사용하면 어시스턴트에게 AI.md를 읽으라고 지시하세요. AI.md의 색인 덕분에 어시스턴트는 필요한 섹션만 읽을 수 있습니다.

<a id="code-releases-and-forums"></a>
### 코드, 릴리스, 포럼

- [`AdhocProtocol.cs`](AdhocProtocol.cs): AdHoc 명세로 작성한 AdHoc 자체의 프로토콜입니다. AdHocAgent와 생성기 사이의 연결과
  AdHocAgent의 다른 연결이 들어 있습니다. 읽어 볼 수 있는 실제 전체 명세입니다.
- [`src/Meta.cs`](src/Meta.cs): 명세의 어휘입니다. 사용할 수 있는 모든 인터페이스와 특성이 들어 있습니다.
- [릴리스](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases): AdHocAgent 다운로드.
- [가입 토론](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up): 여기서 개인 휘발성 UUID를 받으세요.
- [AdHoc 프로토콜 변환기](https://github.com/AdHoc-Protocol#converters-to-adhoc-protocol): 다른 언어의 schema를 AdHoc 명세로
  변환합니다. 전체 목록은 [시작하기](#start-from-a-schema-you-already-have)에 있습니다.
- 질문과 아이디어를 위한 포럼: [AdHocAgent와 일반](https://github.com/AdHoc-Protocol/AdHoc-protocol/discussions) ·
  [TypeScript 생성기](https://github.com/AdHoc-Protocol/InTS/discussions) · [Java 생성기](https://github.com/AdHoc-Protocol/InJAVA/discussions) ·
  [C# 생성기](https://github.com/AdHoc-Protocol/InCS/discussions)
