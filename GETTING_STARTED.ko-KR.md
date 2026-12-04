[English](GETTING_STARTED.md) | [简体中文](GETTING_STARTED.zh-CN.md) | [日本語](GETTING_STARTED.ja-JP.md) | 한국어 | [Deutsch](GETTING_STARTED.de-DE.md) | [Français](GETTING_STARTED.fr-FR.md) | [Español](GETTING_STARTED.es-ES.md) | [Italiano](GETTING_STARTED.it-IT.md) · [README](README.ko-KR.md) · [매뉴얼](MANUAL.ko-KR.md)

<a id="getting-started-with-adhoc"></a>
# AdHoc 시작하기

*파이프라인: **명세 → AdHocAgent → 생성기 → 수신 폴더 → 배포**. 이 가이드는 각 단계를 처음 한 번 거치는 과정을 보여 줍니다.*

이 가이드는 빈 폴더에서 시작하여 사용자 프로젝트 안의 생성된 코드로 끝납니다. 다음 작업을 합니다:

- 도구 설치,
- 생성기 접근 권한 받기,
- 템플릿 받기,
- 프로토콜 작성,
- 코드 생성,
- 코드 배포.

각 단계에는 전체 정보가 있는 장으로 가는 링크가 있습니다.

![사용자가 실행하거나 수행하는 이 가이드의 단계를 U자 모양으로 그린 그림이며, 번호는 본문과 같습니다. 위쪽 줄은 왼쪽에서 오른쪽으로 진행합니다. 2단계: AdHocAgent 뒤에 휘발성 UUID를 붙여 실행하면, AdHocAgent가 실행 파일 근처의 AdHocAgent.toml에 UUID를 PersonalVolatileUUID로 보관합니다. 4단계: 명세 프로젝트 폴더에서 인수 없이 AdHocAgent를 실행합니다. AdHocAgent는 그곳에 템플릿 MyProtocolDescription.cs를 쓰지만, 같은 이름의 파일을 덮어쓰지는 않습니다. 5단계: IDE에서 그 파일을 편집하여 프로토콜을 작성합니다. pack과 그 필드, 호스트와 그 언어, 연결, 상태, 분기를 추가하며, 입력하는 동안 IDE가 C#을 검사합니다. 화살표가 오른쪽을 따라 아래쪽 줄로 내려가며, 아래쪽 줄은 오른쪽에서 왼쪽으로 진행합니다. 6단계: 파일의 폴더를 붙이거나 붙이지 않고 AdHocAgent MyProtocolDescription.cs를 실행합니다. AdHocAgent는 명세에 번호 테이블을 추가하고, 수신 폴더 MyProtocolDescription을 .description과 InCS, InJAVA, InTS 아래의 호스트 폴더로 채웁니다. 그다음 MyProtocolDescription.md를 쓰고 멈춥니다. 이 단계 아래의 메모는 AdHocAgent가 UUID를 형태로 알아보고 다른 모든 인수를 파일로 받는다고 설명합니다. 파일이 없으면 AdHocAgent가 알려 줍니다. 7단계: .md 파일에 /D:/Projects/server/protocol/로 가는 라우트를 추가하고, 사용하지 않는 호스트에 진입 금지 표시를 추가합니다. 그다음 AdHocAgent MyProtocolDescription.md 명령이 호스트의 gen, lib, LICENSE-GRANT.md를 생성된 코드 전용 폴더인 D:/Projects/server/protocol에 복사합니다.](docs/img/dev-02-first-run.ko-KR.svg)

<a id="what-you-need-for-adhoc"></a>
## AdHoc에 필요한 것

| 필요한 것                     | 이유                                                                                   | 얻는 곳                                                                                                                                                            |
|:------------------------------|:---------------------------------------------------------------------------------------|:-------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| .NET 10                       | AdHocAgent는 .NET 10에서 실행됩니다. SDK는 명세 프로젝트도 빌드합니다.                 | .NET 10 SDK를 설치하세요                                                                                                                                           |
| C# IDE                        | 입력하는 동안 명세를 검사합니다: 구문, 타입, AdHoc 어휘에 대한 참조.                   | [Rider](https://www.jetbrains.com/rider/), [Visual Studio Code](https://code.visualstudio.com/), [Visual Studio](https://visualstudio.microsoft.com/vs/community/) |
| AdHocAgent                    | 검사, 업로드, 수신, 배포를 하는 명령줄 유틸리티                                       | [릴리스](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)                                                                                                |
| `Meta.cs` 또는 `AdHocAgent.dll` | IDE용 AdHoc 어휘(`Host`, `Connects<L, R>`, 특성)                                     | [`Meta.cs`](https://github.com/AdHoc-Protocol/AdHoc-protocol/blob/main/src/Meta.cs) 또는 릴리스의 `AdHocAgent.dll`                                                 |
| 개인 휘발성 UUID              | AdHocAgent에 클라우드 서비스인 생성기에 대한 접근 권한을 줍니다.                       | 아래의 가입                                                                                                                                                        |

> [!NOTE]
> 요청 시 같은 생성기를 사용자 네트워크 안의 장치로도 사용할 수 있습니다. 이 장치를 사용하면 명세와 생성된 코드가 사용자
> 네트워크 안에 머뭅니다. 장치를 요청하려면 [2단계](#step-2-get-your-personal-volatile-uuid)에서 받는 프라이빗 리포지토리에
> issue를 여세요.

<a id="step-1-install-net-and-adhocagent"></a>
## 1단계: .NET과 AdHocAgent 설치

1. .NET 10 SDK를 설치하세요.
2. AdHocAgent를 받으세요. 다음 세 방법 중 하나를 사용하세요:
   
   - 명령 하나로 설치,
   - 준비된 빌드 다운로드,
   - 직접 빌드.
   
   **명령 하나로 설치.** Linux와 macOS에서는 다음을 실행하세요:
   
   ```shell
   curl -fsSL https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.sh | bash
   ```
   
   Windows에서는 PowerShell에서 다음을 실행하세요:
   
   ```powershell
   irm https://raw.githubusercontent.com/AdHoc-Protocol/AdHoc-protocol/main/install.ps1 | iex
   ```
   
   스크립트는 다음 단계를 수행합니다:
   
   - 최신 릴리스에서 사용자의 시스템과 CPU에 맞는 빌드를 선택합니다.
   - 릴리스의 `SHA256SUMS.txt` 파일로 빌드를 검사합니다.
   - `AdHocAgent` 명령을 PATH에 넣습니다.
   
   Linux와 macOS에서는 agent가 `~/.local/share/adhoc-agent`에, 명령이 `~/.local/bin`에 들어갑니다. Windows에서는 둘 다
   `%LOCALAPPDATA%\Programs\AdHocAgent`에 들어갑니다. AdHocAgent를 업데이트하려면 같은 명령을 다시 실행하세요.
   
   AdHocAgent는 구성 파일인 `AdHocAgent.toml`을 실행 파일 근처에 보관합니다. 이 파일은 AdHocAgent가 개인 휘발성 UUID를
   저장할 때 생깁니다. 업데이트는 이 파일을 바꾸지 않으므로 휘발성 UUID가 유지됩니다.
   
   스크립트의 동작을 바꾸려면 스크립트를 실행하기 전에 다음 환경 변수를 설정하세요:
   
   | 변수                     | 바뀌는 것                                                           |
   |:-------------------------|:--------------------------------------------------------------------|
   | `ADHOC_VERSION`          | 설치할 릴리스, 예를 들어 `v1.2.3`(기본값은 최신 릴리스)              |
   | `ADHOC_INSTALL_DIR`      | agent의 폴더                                                        |
   | `ADHOC_BIN_DIR`          | Linux와 macOS: `AdHocAgent` 명령의 폴더                             |
   | `ADHOC_DOWNLOAD_URL`     | 릴리스 파일이 있는 미러                                             |
   | `ADHOC_NO_MODIFY_PATH=1` | Windows: PATH를 바꾸지 않음                                         |
   
   **준비된 빌드 다운로드.** [릴리스 페이지](https://github.com/AdHoc-Protocol/AdHoc-protocol/releases)에는 시스템과
   CPU별로 최신 버전 아카이브 `AdHocAgent-<win|linux|osx>-<x64|arm64>.zip`이 있고, 아카이브 옆에 `SHA256SUMS.txt` 파일이
   있습니다. 아카이브를 별도의 폴더에 풀고, 그 폴더에서 `AdHocAgent`를 실행하세요.
   
   **직접 빌드.** 리포지토리에는 빌드에 필요한 모든 것이 있습니다. 다음을 실행하세요:
   
   ```shell
   git clone https://github.com/AdHoc-Protocol/AdHoc-protocol
   cd AdHoc-protocol
   dotnet publish AdHocAgent.csproj -c Release --use-current-runtime --self-contained false -o publish
   ```
   
   빌드는 agent를 `publish` 폴더에 넣습니다. 버전 태그마다 리포지토리의 워크플로가 각 시스템에 대해 같은 빌드를 수행하고
   결과를 릴리스 페이지에 올립니다.
3. C# IDE가 없으면 하나 설치하세요.

<a id="step-2-get-your-personal-volatile-uuid"></a>
## 2단계: 개인 휘발성 UUID 받기

생성기는 서버에서 실행됩니다. AdHocAgent는 로그인 ID와 비밀번호 대신 개인 휘발성 UUID로 이 서버에 사용자의 신원을 알립니다.
휘발성 UUID에는 대화형 로그인이 필요 없으므로, 사람이 없는 빌드 파이프라인에서도 AdHocAgent를 실행할 수 있습니다.

1. GitHub에 로그인하세요.
2. [Sign-Up 토론](https://github.com/orgs/AdHoc-Protocol/discussions/categories/sign-up)에 메시지를 게시하세요.
3. 2~3분 기다리세요.

   게시물이 사라지고, AdHoc-Protocol 조직에 있는 사용자의 프라이빗 리포지토리 초대장이 GitHub 이메일로 옵니다.
4. 초대를 수락하세요.

   리포지토리가 열리고 휘발성 UUID를 보여 줍니다.
5. 휘발성 UUID를 붙여 AdHocAgent를 한 번 실행하세요:
   
   ```shell
   AdHocAgent 100b9fd2-e593-485b-a2fe-9b9c82bc1e3f
   ```

AdHocAgent는 UUID를 `AdHocAgent.toml` 파일에 `PersonalVolatileUUID`로 저장합니다. UUID는 *휘발성*입니다: 서버는 생성 중에
UUID를 교체할 수 있으며, 그러면 AdHocAgent가 새 UUID를 같은 파일에 저장합니다. 이 파일을 보관하세요. 서버가 휘발성 UUID를
받아들이지 않으면 [AdHocAgent](MANUAL.ko-KR.md#adhocagent)를 참조하세요.

<a id="step-3-create-the-description-project"></a>
## 3단계: 명세 프로젝트 만들기

명세는 C# 소스 파일이며, IDE는 AdHoc 어휘를 아는 C# 프로젝트 안에서만 명세를 검사합니다. 이 프로젝트는 절대 실행하지 않습니다:
이 프로젝트는 IDE를 위해서만 있습니다.

1. IDE에서 C# 프로젝트를 만드세요. 클래스 라이브러리면 충분합니다.
2. IDE의 일반 도구로 다음 두 방법 중 하나를 사용하여 프로젝트에 어휘를 추가하세요:
	- [`Meta.cs`](https://github.com/AdHoc-Protocol/AdHoc-protocol/blob/main/src/Meta.cs)를 기존 파일로 프로젝트에 추가
	  (또는 그 파일을 보관하는 위치에 대한 링크로 추가),
	- AdHocAgent와 함께 받은 `AdHocAgent.dll`에 대한 참조 추가.

<details>
<summary>프로젝트 파일에서 같은 작업(스크립트와 AI 도구용)</summary>

프로젝트 근처 폴더에 있는 `Meta.cs`에 대한 링크를 사용하는 경우:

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

`AdHocAgent.dll`에 대한 참조를 사용하는 경우:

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

어휘는 제네릭 특성(예: `[l____________<PACKS>]`)을 사용하며, 이 특성에는 C# 11 이상이 필요합니다. .NET 7 이상용
프로젝트는 이미 C# 11 이상을 사용합니다.

> [!IMPORTANT]
> AdHocAgent에는 명세 파일만 주세요. `Meta.cs` 파일이나 `Meta.cs`를 컴파일하는 `.csproj` 파일은 절대 주지 마세요.
> AdHocAgent에는 이미 어휘가 들어 있으며, AdHocAgent는 받은 각 파일을 명세의 일부로 컴파일합니다. `Meta.cs`를 받으면
> AdHocAgent는 `Meta.cs`를 명세의 일부로 검사하고, `Meta.cs` 안의 이름에 대한 오류로 실행이 멈춥니다.

<a id="step-4-get-the-template"></a>
## 4단계: 템플릿 받기

명세 프로젝트 폴더에서 인수 없이 AdHocAgent를 실행하세요:

```shell
AdHocAgent
```

AdHocAgent는 다음 단계를 수행합니다:

1. 도움말을 보여 줍니다.
2. 템플릿 `MyProtocolDescription.cs`를 현재 폴더에 씁니다.
3. Enter 키를 기다립니다.

그 이름의 파일이 이미 있으면 AdHocAgent는 그 파일을 유지하고 템플릿을 쓰지 않습니다. SDK 스타일 프로젝트는 폴더 안의 모든
`.cs` 파일을 포함하므로, IDE가 새 파일을 바로 인식합니다.

템플릿은 표준 첫 명세이며, 변경 없이 AdHocAgent의 검사를 통과합니다. 다음은 템플릿의 코드이며, 주석은 템플릿보다
짧습니다:

```csharp
using org.unirail.Meta; // AdHoc 어휘

namespace com.my.company // 필수
{
    public interface MyProject // 프로젝트
    {
        enum Mood : byte { Calm, Happy, Angry } // 열거형: 와이어에서 2비트

        class Style // Value Pack: 8비트, 정수 하나로 보관
        {
            Mood                 mood;
            bool                 bold;
            bool                 italic;
            [MinMax(0, 15)] byte color;  // 4비트
        }

        class Message // 프로젝트에 선언: 모든 호스트에 공통
        {
            public const int MAX_TEXT = 1000;

            string?                author; // 선택 사항
            [D(+MAX_TEXT)] string  text;   // 최대 MAX_TEXT자
            Style                  style;  // 필드로 쓰는 Value Pack
            long                   time;
        }

        /// <see cref="InCS"/>   C#: 구체 코드
        /// <see cref="InJAVA"/> Java: 구체 코드
        /// <see cref="InTS"/>-  TypeScript: 추상 코드
        struct Server : Host // 호스트
        {
            public class Welcome
            {
                [D(100)] Message[,,] recent; // 최대 100개의 메시지
            }

            public class Refused
            {
                string reason;
            }

            public class Online // 단독으로 보내는 Value Pack
            {
                [MinMax(0, 10_000)] ushort people; // 선언된 범위: 14비트
                [MinMax(0, 10_000)] ushort typing;
            }

            public class Accepted { }

            public class History
            {
                [D(100)] Message[,,] older;
            }
        }

        /// <see cref="InTS"/>   TypeScript: 구체 코드
        /// <see cref="InCS"/>-  C#: 추상 코드
        /// <see cref="InJAVA"/> Java: 구체 코드
        struct Client : Host // 호스트
        {
            public class SignIn
            {
                [D(+32)] string name;
                string?         password;
            }

            public class SignOut{ } // 빈 pack

            public class FileOffer
            {
                [D(+255)]                      string name;
                [MinMax(1, FileData.MAX_SIZE)] int    size;
            }

            public class FileData
            {
                public const int MAX_SIZE = 1_000_000;

                [D(MAX_SIZE)] Binary[,] bytes; // 원시 바이트
            }

            public class HistoryRequest
            {
                long before;
            }
        }

        // 연결: Client는 왼쪽 호스트, Server는 오른쪽 호스트입니다.
        interface Chat : Connects<Client, Server>
        {
            // Actor0: 연결 안에 바로 작성한 상태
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

            interface Upload : Actor // 명명된 Actor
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

            // RPC 메서드
            (L____________, Server.History) history(Client.HistoryRequest request);
        }
    }
}
```

템플릿은 작은 채팅입니다:

- `Client`가 로그인합니다.
- `Server`는 최근 메시지와 함께 그 `Client`를 맞이하거나, 그 `Client`를 거부합니다.
- 그다음 `Client`가 로그아웃할 때까지 두 호스트가 대화합니다.
- 채팅과 병렬로, 같은 연결에서 `Client`는 파일을 업로드하고(여러 파일을 동시에) 이전 메시지를 요청합니다.

템플릿의 각 부분은 다음과 같이 동작합니다:

- `using org.unirail.Meta;` 문은 어휘를 추가합니다. 네임스페이스가 필요합니다: AdHocAgent는 네임스페이스 밖의 프로젝트를
  받아들이지 않습니다. 프로젝트는 최상위 인터페이스 `MyProject`입니다. [명세 파일](MANUAL.ko-KR.md#the-description-file)을 참조하세요.
- `Message`, `Style`, 열거형 `Mood`는 프로젝트에 선언되므로 모든 호스트가 사용할 수 있습니다. 다른 pack은 각각 호스트에
  선언되며 그 호스트에 속합니다. `SignOut`과 `Accepted`는 빈 pack입니다: 필드가 없습니다. `FileOffer`는 `size`의 한계를
  상수 `FileData.MAX_SIZE`에서 가져옵니다. [Pack](MANUAL.ko-KR.md#packs),
  [필드와 타입](MANUAL.ko-KR.md#fields-and-types), [상수와 열거형](MANUAL.ko-KR.md#constants-and-enums)을 참조하세요.
- `Style`은 Value Pack입니다: 모든 필드를 합쳐 64비트에 들어갑니다(여기서는 8비트). 그래서 생성된 코드는 이 pack을 객체
  없이 정수 하나로 보관합니다. 생성기가 필드를 보고 Value Pack임을 알기 때문에, 이 pack을 Value Pack으로 표시하지 않습니다.
  `Online`도 Value Pack이며 단독으로 보냅니다: 와이어 ID와 4바이트. [Value Pack](MANUAL.ko-KR.md#value-packs)을 참조하세요.
- `Server`와 `Client`는 호스트입니다. 문서 주석의 각 줄은 마커로 언어 하나를 지정합니다. 마커 바로 뒤의 `-`는 그 언어의
  *추상* 코드를 만들고, `-`가 없으면 코드는 *구체* 코드입니다. 결과는 다음과 같습니다:
  - `Server`는 추상 TypeScript, 구체 C#, 구체 Java 코드를 받고,
  - `Client`는 구체 TypeScript, 추상 C#, 구체 Java 코드를 받습니다.
  
  구체 pack은 값을 보관하는 클래스입니다. 추상 pack은 사용자 타입이 구현하는 인터페이스입니다.
  [호스트, 언어, 생성된 코드](MANUAL.ko-KR.md#hosts-languages-generated-code)를 참조하세요.
- `Chat`은 왼쪽 호스트인 `Client`와 오른쪽 호스트인 `Server`를 연결합니다. [연결](MANUAL.ko-KR.md#connections)을 참조하세요.
- `Start`, `Answer`, `Talk`는 대화의 상태입니다. 분기 특성에서 `l`은 왼쪽 호스트이고 `r`은 오른쪽 호스트입니다:
  - 대문자는 대화를 분기가 처음 지정하는 상태로 옮깁니다. 예를 들어 `SignIn`은 대화를 `Start`에서 `Answer`로 옮기고,
    `Close`는 연결을 끝냅니다.
  - 소문자는 대화를 같은 상태에 유지합니다. `Talk`에서 양쪽은 `Message`를 몇 번이든 보냅니다.
  
  대문자가 있는 쪽이 상태를 주도합니다: 이 쪽만 대화를 다른 상태로 옮깁니다.
  `Answer`의 `[ReceiveTimeout(10)]` 특성은 `Client`가 응답을 최대 10초 동안 기다린다는 뜻입니다. 이 시간 안에 응답이 오지
  않으면 연결이 닫힙니다. [Actor, 상태, 분기](MANUAL.ko-KR.md#actors-states-branches)와 [연결](MANUAL.ko-KR.md#connections)을 참조하세요.
- 이 세 상태는 연결 자체의 대화인 `Actor0`에 속하며, 이 대화는 처음 선언한 상태에서 시작합니다.
  `Upload`는 명명된 Actor입니다: `Actor0` 대화와 병렬로 진행되는 별도의 대화입니다. 연결 하나는 `Upload` Actor를 동시에
  최대 4개까지 실행할 수 있습니다. `Client`는 `Start`와 `Sending`을 주도하고, `Server`는 `Offered`를 주도합니다. `End`는
  이 업로드만 끝내지만, `Close`는 연결 전체를 끝냅니다.
- `history`는 RPC 메서드입니다: 요청 하나와 회신 하나. 생성기는 이 메서드를 Actor `Call → Reply → End`로도 만듭니다.
  명명된 Actor와 RPC 메서드는 `Actor0`의 로그인을 기다리지 않습니다. 로그인 전까지 이들을 닫아 두려면 역할 아래에 두세요.
  [Actor 종류와 런타임의 Actor](MANUAL.ko-KR.md#actor-kinds-and-the-actor-at-runtime)와
  [역할과 권한](MANUAL.ko-KR.md#roles-and-rights)을 참조하세요.

템플릿의 주석은 이 모든 것을 다이어그램으로 보는 방법도 설명합니다: `AdHocAgent MyProtocolDescription.cs?` 명령은
`http://localhost:4321/`에서 [Observer](OBSERVER.md)를 시작합니다.

<a id="step-5-compose-your-protocol"></a>
## 5단계: 프로토콜 작성

템플릿은 출발점입니다. 자체 프로토콜을 작성하려면 IDE에서 `MyProtocolDescription.cs`를 편집하세요:

1. 프로젝트와 네임스페이스의 이름을 바꾸세요.
2. 프로그램끼리 서로 보내는 pack과 그 필드를 선언하세요.
3. 호스트와 각 호스트의 언어를 선언하세요.
4. 연결과 그 상태, 분기를 선언하세요.

입력하는 동안 IDE가 C#을 검사합니다: 구문, 타입, AdHoc 어휘에 대한 참조. AdHocAgent는 다음 단계에서 AdHoc 규칙을
검사합니다.

첫 변경으로 `Client`에 새 pack을 추가하고 `Talk`의 분기에 그 pack을 나열하세요:

```csharp
struct Client : Host
{
    // SignIn과 SignOut은 그대로

    public class Typing                 // Client 호스트의 새 pack
    {
        [MinMax(1, 100)] int room;      // 선언된 범위가 있는 필드
    }
}

// 그리고 Chat의 상태 Talk 안에서:
[l____________<(Message, Client.Typing)>]
```

어떤 분기도 나열하지 않는 pack은 절대 단독으로 보내지 않으므로, 새 pack은 분기가 그 pack을 지정할 때만 효과가 있습니다.

이 표는 선언할 수 있는 것과 그것을 설명하는 장을 보여 줍니다:

| 선언하는 것                              | 장                                                                                                                                                                                                                                 |
|:-----------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| pack, 그 필드와 필드 타입                | [Pack](MANUAL.ko-KR.md#packs), [필드와 타입](MANUAL.ko-KR.md#fields-and-types)                                                                                                                                                    |
| 상수와 열거형                            | [상수와 열거형](MANUAL.ko-KR.md#constants-and-enums)                                                                                                                                                                               |
| 호스트와 그 언어                         | [호스트, 언어, 생성된 코드](MANUAL.ko-KR.md#hosts-languages-generated-code)                                                                                                                                                        |
| 연결, Actor, 상태, 분기                  | [연결](MANUAL.ko-KR.md#connections), [Actor, 상태, 분기](MANUAL.ko-KR.md#actors-states-branches)                                                                                                                                   |
| 세션, 스트림, 터널, 공유 포트            | [세션, 전달 보장, UDP](MANUAL.ko-KR.md#sessions-guaranteed-delivery-udp), [스트림](MANUAL.ko-KR.md#streams), [가상 연결과 릴레이](MANUAL.ko-KR.md#virtual-connections-and-relays), [다중화](MANUAL.ko-KR.md#multiplexing) |

다음 단계는 모든 명세에서 같습니다. 그 예제는 템플릿의 파일 이름을 사용합니다.

<a id="step-6-generate-the-first-code"></a>
## 6단계: 첫 코드 생성

명세 파일을 지정하여 AdHocAgent를 실행하세요. 파일은 폴더와 함께 써도 되고 폴더 없이 써도 됩니다:

```shell
AdHocAgent MyProtocolDescription.cs
AdHocAgent .\MyProtocolDescription.cs        # 같은 명령, 폴더 포함
```

전체 경로도 사용할 수 있습니다.

AdHocAgent는 휘발성 UUID를 파일 이름에는 절대 없는 형태(예: `100b9fd2-e593-485b-a2fe-9b9c82bc1e3f`)로 알아봅니다.
파일이 없으면 AdHocAgent의 메시지가 그 파일의 전체 경로를 보여 줍니다.

실행은 다음 단계로 진행됩니다:

1. AdHocAgent가 명세를 컴파일하고 검사합니다. 오류를 찾으면 실행이 멈추고, 메시지가 파일, 줄, 고칠 내용을 보여 줍니다.
   명세가 검사를 통과할 때까지 AdHocAgent는 아무것도 보내지 않습니다.
2. AdHocAgent가 명세 파일에 번호 테이블을 씁니다. 이 테이블에는 pack, 호스트, 연결, Actor, 상태의 식별 번호가 있습니다.
   AdHocAgent는 분기 뒤에 짧은 `/*…*/` 표시도 씁니다. 템플릿의 경우 파일은 이제 다음과 같이 시작합니다(프로젝트 자체의
   번호는 프로젝트마다 다릅니다):
   
   ```csharp
   namespace com.my.company // 필수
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
       public interface MyProject // 프로젝트
   ```
   
   이제 분기는 `[l____________<Message>/*Ā*/]`처럼 보입니다. 십진수 열은 각 pack의 와이어 ID입니다. `Mood`와 `Style`은
   절대 단독으로 보내지 않으므로 와이어 ID가 없습니다. 이 번호는 사용자의 엔터티를 식별하므로, 변경된 파일을 버전 관리에
   두고 번호나 표시를 절대 편집하지 마세요. [번호 테이블](MANUAL.ko-KR.md#numbers-tables)을 참조하세요.
3. AdHocAgent가 프로젝트를 업로드하고, 서버에서 코드를 만드는 생성기의 진행 상황을 보여 줍니다.
4. 생성된 파일은 명세 파일의 이름을 가진 **수신 폴더** `MyProtocolDescription`으로 들어옵니다. AdHocAgent는 이 폴더를 출력
   폴더에 만듭니다: 출력 폴더는 마지막 인수가 지정하는 폴더이고, 그런 인수가 없으면 현재 폴더입니다. 각 생성을 시작할 때
   AdHocAgent는 수신 폴더의 모든 파일을 삭제하므로, 그곳의 파일을 절대 편집하지 마세요.
5. 첫 실행에서는 배포 지침 파일이 아직 없습니다. AdHocAgent는 수신 폴더 근처에 `MyProtocolDescription.md`를 쓰고, 그
   사실을 알리고, 멈춥니다.

업로드 없이 명세를 검사하는 방법과 다른 모든 인수와 옵션은 [AdHocAgent](MANUAL.ko-KR.md#adhocagent)를 참조하세요.

<a id="what-comes-back-from-the-generator"></a>
## 생성기가 돌려주는 것

템플릿의 경우 이제 출력 폴더에는 다음 주요 항목이 있습니다:

```text
MyProtocolDescription.cs           번호 테이블이 들어간 명세
MyProtocolDescription.md           배포 지침, 첫 실행에서 작성
MyProtocolDescription/             수신 폴더
├─ .description/                   이 생성의 명세 파일 사본
├─ InCS/
│  ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo.cs, Project.csproj
│  └─ Server/                      Server 호스트에 대해 같은 내용
├─ InJAVA/
│  ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo/
│  └─ Server/
└─ InTS/
   ├─ Client/                      gen/, lib/, LICENSE-GRANT.md, demo.ts, package.json, tsconfig.json
   └─ Server/
```

- `gen`은 호스트의 생성된 코드입니다.
- `lib`은 AdHoc 런타임 라이브러리입니다.
- `demo`는 호스트의 뼈대 코드입니다. 이 코드를 출발점으로 사용할 수 있습니다.

각 부분의 용도는 [AdHoc이 호스트마다 생성하는 것](MANUAL.ko-KR.md#what-adhoc-generates-for-each-host)을 참조하세요.

<a id="step-7-deploy-the-first-code-into-your-project"></a>
## 7단계: 첫 코드를 프로젝트에 배포

1. `MyProtocolDescription.md`를 여세요.

   이 파일은 언어 폴더와 각 언어 폴더 안의 호스트 폴더를 나열합니다. 파일의 빠른 시작이 파일 사용법을 설명합니다.
2. 호스트를 배포하려면 그 호스트의 줄 끝에 **라우트**를 쓰세요. 라우트는 사용자 프로젝트의 폴더로 가는 Markdown 링크입니다.
3. 사용하지 않는 각 호스트의 줄 끝에 `⛔` 표시를 넣으세요:

```markdown
- 📁[InCS](/D:/Work/MyProtocolDescription/InCS)
	- 📁[Client](/D:/Work/MyProtocolDescription/InCS/Client) ⛔
	- 📁[Server](/D:/Work/MyProtocolDescription/InCS/Server) [](/D:/Projects/server/protocol/)
```

4. 받은 파일을 배포하세요:

```shell
AdHocAgent .\MyProtocolDescription.md
```

AdHocAgent는 수행할 작업을 보여 줍니다. 다음 두 경우에는 무엇이든 쓰기 전에 `y` 입력을 요청합니다:

- 받은 파일 목록이 바뀐 경우,
- 대상에 AdHocAgent가 삭제할 파일이 있는 경우.

그다음 호스트의 `gen` 폴더, `lib` 폴더, 라이선스 파일이 `D:\Projects\server\protocol\` 폴더로 들어갑니다.

5. 빌드의 소스 폴더에 `protocol/gen`과 `protocol/lib`을 추가하세요.

이후 이 명세의 각 생성은 같은 라우트로 배포됩니다.

> [!WARNING]
> 각 호스트는 생성된 코드 전용 폴더(예: 소스 근처의 `protocol` 폴더)로만 라우팅하세요. 프로젝트 루트로는 절대 라우팅하지
> 마세요. 대상 폴더는 생성기의 것입니다. 배포가 이 폴더의 어떤 파일을 쓰지 않으면, AdHocAgent는 그 파일의 백업 사본을 만든
> 다음 그 파일을 삭제합니다.

AdHoc 자체의 서비스도 이 배치를 사용합니다: 각 서비스에는 `gen`, `lib`, `LICENSE-GRANT.md`만 담은 `protocol` 폴더가
있습니다. 다음 주제는 [배포와 스마트 병합](MANUAL.ko-KR.md#deployment-and-smart-merge)을 참조하세요:

- `demo`나 프로젝트 파일도 배포하는 방법,
- 필터가 있는 라우트,
- 스마트 병합,
- 백업.

<a id="where-to-go-next-with-adhoc"></a>
## 다음 단계

- 명세 파일(프로젝트, C# 구성 요소, 이름 규칙): [명세 파일](MANUAL.ko-KR.md#the-description-file).
- 데이터(pack, 필드와 그 타입, 상수, 와이어 상의 바이트): [Pack](MANUAL.ko-KR.md#packs),
  [필드와 타입](MANUAL.ko-KR.md#fields-and-types), [상수와 열거형](MANUAL.ko-KR.md#constants-and-enums),
  [값이 바이트가 되는 방식](MANUAL.ko-KR.md#how-values-become-bytes).
- 호스트와 그 언어: [호스트, 언어, 생성된 코드](MANUAL.ko-KR.md#hosts-languages-generated-code).
- 대화(연결, Actor, 상태, 분기): [연결](MANUAL.ko-KR.md#connections),
  [Actor, 상태, 분기](MANUAL.ko-KR.md#actors-states-branches).
- 명령줄 유틸리티의 모든 작업과 옵션: [AdHocAgent](MANUAL.ko-KR.md#adhocagent).
