# astrill-lsp-fix.ps1 - takes the registration of the LSP of Astrill VPN ( ASProxy64.dll, ASProxy.dll ) out of Windows. Windows only.
#
# WHAT GOES WRONG
#   Astrill VPN registers its library ASProxy64.dll ( and ASProxy.dll for 32-bit programs ) in the catalog of Winsock as an LSP,
#   a layered service provider. Windows then loads it into every program that opens a socket, also when Astrill does not run,
#   and it crashes them ( EXCEPTION_ACCESS_VIOLATION at ASProxy64.dll+0xc275 ) as soon as they wait for their sockets: the
#   Selector of Java ( NIO, Netty ) and its virtual threads, mio and tokio of Rust, wepoll, libuv. The language does not
#   matter: Java, Rust, Go, Node, Python programs and IDEs crash the same way. Turning Astrill off does not help.
#
# WHAT THIS SCRIPT DOES
#   It takes the entries of this library out of both catalogs of Winsock, the 64-bit one and the 32-bit one, with
#   WSCDeinstallProvider - the function of Windows for this; the menu of Astrill does the same ( hold Ctrl and click its menu,
#   Help, LSP Uninstall ). From then on Windows loads the library into no program, in any language. Astrill goes on working
#   through its own adapter; only its filter of applications, which works through the LSP, stops. A restart of Windows is not
#   necessary: close and start again the programs that run now. The library stays on the disk.
#
#   Do NOT delete or rename the library instead: the catalog still names it, and then no program gets a socket at all
#   ( error 10106 ).
#
#   An installation or an update of Astrill registers its LSP again: run this script again then.
#
# HOW TO USE IT
#   .\astrill-lsp-fix.ps1            take the registration out; asks for the rights of an administrator
#   .\astrill-lsp-fix.ps1 -Check     show the entries of the library in the catalogs, change nothing
#
#   To see the catalog yourself: netsh winsock show catalog | findstr /i asproxy
#
# THE SAME CRASH ELSEWHERE ( the same library, the same place in it )
#   OpenAI Codex ( Rust, tokio )      https://github.com/openai/codex/issues/25600
#                                     https://github.com/openai/codex/issues/30884
#   JetBrains IDEs ( Java )           https://youtrack.jetbrains.com/issue/JBR-8076
#   RustDesk ( Rust )                 https://github.com/rustdesk/rustdesk/discussions/7010
#                                     https://github.com/rustdesk/rustdesk/issues/16537
#   LocalSend ( Dart, Flutter )       https://github.com/localsend/localsend/issues/2936
#   VS Code ( Node, Electron )        https://github.com/microsoft/vscode/issues/324141
#                                     https://github.com/microsoft/vscode/issues/323715
#   Tailscale ( Go )                  https://github.com/tailscale/tailscale/issues/20534
#                                     https://github.com/tailscale/tailscale/issues/22377
#   WSL                               https://github.com/microsoft/WSL/issues/4177
#                                     https://github.com/microsoft/WSL/issues/5351
#   LM Studio                         https://github.com/lmstudio-ai/lmstudio-bug-tracker/issues/1860
#   Discobox ( Go, WSL )              https://github.com/discobox-ai/discobox/issues/1566
#   OBS Studio blocks the library     https://github.com/obsproject/obs-studio/blob/master/frontend/utility/win-dll-blocklist.c
#
# MORE TO READ
#   The menu of Astrill, LSP Uninstall   https://www.astrill.com/wiki/Astrill_Application:Other_menus_and_options
#   WSCDeinstallProvider                 https://learn.microsoft.com/windows/win32/api/ws2spi/nf-ws2spi-wscdeinstallprovider
#   LSPs: their categories, and that they are deprecated since Windows 8 ( the Windows Filtering Platform replaces them )
#                                        https://learn.microsoft.com/windows/win32/winsock/categorizing-layered-service-providers-and-applications

param([switch]$Check)

$Library = @('asproxy64.dll', 'asproxy.dll') # the files of the LSP of Astrill, 64-bit and 32-bit

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $Check -and -not $admin) {
    # the same script again, as administrator, in a window that stays open to show what it did
    Start-Process -FilePath (Get-Process -Id $PID).Path -Verb RunAs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-File', "`"$PSCommandPath`"")
    return
}

Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class Winsock {
    [DllImport("ws2_32.dll")] static extern int WSCEnumProtocols(IntPtr protocols, IntPtr buffer, ref uint length, out int error);
    [DllImport("ws2_32.dll")] static extern int WSCEnumProtocols32(IntPtr protocols, IntPtr buffer, ref uint length, out int error);
    [DllImport("ws2_32.dll", CharSet = CharSet.Unicode)] static extern int WSCGetProviderPath(ref Guid id, System.Text.StringBuilder path, ref int length, out int error);
    [DllImport("ws2_32.dll", CharSet = CharSet.Unicode)] static extern int WSCGetProviderPath32(ref Guid id, System.Text.StringBuilder path, ref int length, out int error);
    [DllImport("ws2_32.dll")] static extern int WSCDeinstallProvider(ref Guid id, out int error);
    [DllImport("ws2_32.dll")] static extern int WSCDeinstallProvider32(ref Guid id, out int error);

    // an entry of a catalog ( WSAPROTOCOL_INFOW, 628 bytes ): its provider, number, chain length ( 0 - the layered entry,
    // 2 and more - a chain over a base protocol ), name and library
    public sealed class Entry { public bool Is32; public Guid Provider; public uint Id; public int Chain; public string Name; public string Path; }

    public static List<Entry> Catalog(bool is32) {
        var all = new List<Entry>();
        uint length = 0; int error;
        if (is32) WSCEnumProtocols32(IntPtr.Zero, IntPtr.Zero, ref length, out error); else WSCEnumProtocols(IntPtr.Zero, IntPtr.Zero, ref length, out error);
        if (length == 0) return all;
        IntPtr buffer = Marshal.AllocHGlobal((int)length);
        try {
            int n = is32 ? WSCEnumProtocols32(IntPtr.Zero, buffer, ref length, out error) : WSCEnumProtocols(IntPtr.Zero, buffer, ref length, out error);
            for (int i = 0; i < n; i++) {
                IntPtr p = buffer + i * 628;
                var e = new Entry { Is32 = is32 };
                byte[] id = new byte[16]; Marshal.Copy(p + 20, id, 0, 16); e.Provider = new Guid(id);
                e.Id = (uint)Marshal.ReadInt32(p + 36);
                e.Chain = Marshal.ReadInt32(p + 40);
                e.Name = Marshal.PtrToStringUni(p + 116);
                var path = new System.Text.StringBuilder(520); int len = 520; Guid g = e.Provider;
                if ((is32 ? WSCGetProviderPath32(ref g, path, ref len, out error) : WSCGetProviderPath(ref g, path, ref len, out error)) == 0) e.Path = Environment.ExpandEnvironmentVariables(path.ToString());
                all.Add(e);
            }
        } finally { Marshal.FreeHGlobal(buffer); }
        return all;
    }

    public static int Deinstall(bool is32, Guid provider) {
        int error;
        return (is32 ? WSCDeinstallProvider32(ref provider, out error) : WSCDeinstallProvider(ref provider, out error)) == 0 ? 0 : error;
    }
}
'@

# the entries of the library in both catalogs
function Get-Entries {
    foreach ($is32 in @($false, $true)) {
        [Winsock]::Catalog($is32) | Where-Object { $_.Path -and $Library -contains (Split-Path -Leaf $_.Path).ToLowerInvariant() }
    }
}

$entries = @(Get-Entries)
if ($entries.Count -eq 0) { 'The LSP of Astrill is not registered in Winsock: nothing to do.'; return }

''
'The entries of the LSP of Astrill in Winsock:'
foreach ($e in $entries) { '  {0}  [{1}] {2}  ( {3} )' -f $(if ($e.Is32) { '32-bit' } else { '64-bit' }), $e.Id, $e.Name, $e.Path }
if ($Check) { return }

# the chains first, then the layered entries they stand on: each provider once, by its GUID
$done = @{}
''
foreach ($e in @($entries | Sort-Object @{ Expression = { $_.Chain -eq 0 } }, Is32)) {
    $key = "$($e.Is32)/$($e.Provider)"
    if ($done.ContainsKey($key)) { continue }
    $done[$key] = $true
    $bits = if ($e.Is32) { '32-bit' } else { '64-bit' }
    $code = [Winsock]::Deinstall($e.Is32, $e.Provider)
    if ($code -eq 0) { '  taken out  {0}  {1}' -f $bits, $e.Name } else { '  FAILED     {0}  {1}  ( error {2} )' -f $bits, $e.Name, $code }
}
''
if (@(Get-Entries).Count) { 'Some entries are still there - see the errors above.' }
else { 'Done. Close and start again the programs that run now: Windows loads ASProxy into no new program.' }
