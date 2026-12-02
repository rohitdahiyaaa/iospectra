<!--
Copyright 2026 Rohit Dahiya
SPDX-License-Identifier: Apache-2.0
-->

# Third-party tools and publication checklist

iOSpectra source is licensed under Apache-2.0; see the root `LICENSE`. The copyright notice applies to original project contributions only. iOSpectra invokes separately installed tools and does not bundle them in the source tree. The summaries below identify upstream stated licenses; they do not replace review of exact binary releases, included components, vendor terms, or applicable local law.

| Dependency | Use | Upstream license / notice to review |
| --- | --- | --- |
| Python | Standard-library SQLite parser runtime | PSF license for the Python distribution and notices for any redistributed Python runtime. This project currently has no third-party Python package dependency. |
| Ghidra | Headless reverse engineering | NSA Ghidra states Apache License 2.0 as its primary license. Its distribution also contains per-module third-party licenses and standalone GPL support programs; retain and review the installed distribution's `LICENSE`, `NOTICE`, and module `LICENSE.txt` files. |
| BinExport | Ghidra exporter extension | Upstream license bundle includes Apache License 2.0 plus third-party notices/licenses including Boost Software License 1.0, Spirit 1.3, Hewlett-Packard, and Silicon Graphics notices. Review the exact release, dependency attribution, and extension redistribution terms before bundling. The project does not redistribute the extension. |
| BinDiff | Binary comparison CLI | Google BinDiff states Apache License 2.0; review its release `LICENSE` and any included notices/components. |
| `ipsw` | Firmware/archive and shared-cache inspection | Upstream states MIT; review the exact release and third-party notices. |
| 7-Zip | Optional archive handling | Review the selected release's license/conditions, including distinctions between 7-Zip components and any bundled unRAR restrictions. |
| Java runtime | Runs Ghidra | The Java vendor and distribution determine license and redistribution obligations. iOSpectra does not bundle a runtime. |
| Windows PowerShell 5.1 / Windows | Host platform | Microsoft platform terms apply; not redistributed by this repository. |
| MinGW GCC | Locally generated integration fixtures only | Not a runtime dependency. Review GCC runtime exception and compiler distribution terms if redistributing compiled fixture binaries; exclude generated fixture executables from release archives. |

Primary upstream references: [Ghidra license](https://github.com/NationalSecurityAgency/ghidra/blob/master/LICENSE), [Ghidra notices](https://github.com/NationalSecurityAgency/ghidra/blob/master/NOTICE), [BinExport license bundle](https://github.com/google/binexport/blob/main/LICENSE), [BinDiff license](https://github.com/google/bindiff/blob/main/LICENSE), [ipsw project](https://github.com/blacktop/ipsw/), [7-Zip license information](https://www.7-zip.org/license.txt), and [Python license](https://docs.python.org/3/license.html).

## Resolve before public release

- Confirm authorship, permission, and contribution provenance for original project files before publication; the supplied copyright header does not determine ownership of third-party material.
- Verify permission to publish all included source and fixtures and preserve notices on any third-party code added later.
- Review BinExport's exact selected release license and extension contents. Do not package the installed extension without confirming redistribution conditions.
- If redistributing BinExport, review all bundled third-party notices in its license bundle; Apache 2.0 is not its only included license notice.
- Review installed Ghidra bundled module notices and GPL support-program obligations if redistributing Ghidra itself. A source-only iOSpectra archive should not contain Ghidra binaries.
- Confirm BinDiff, Python, Java, 7-Zip, `ipsw`, and MinGW versions selected for any binary release and provide required attribution/notices if any are bundled.
- Audit generated fixture binaries, reports, logs, configuration, and integration artifacts for personal paths, tool metadata, and redistribution rights. Exclude host-specific outputs from source archives by default.
- If using the BinDiff Java UI or building from source, its upstream documentation mentions a separately licensed yFiles dependency; do not assume it is covered by BinDiff's license. The iOSpectra CLI adapter uses the BinDiff CLI and does not require yFiles UI features.
- No root `NOTICE` was added: the repository does not bundle third-party software or carry a bundled third-party NOTICE requiring reproduction. Add notices if redistribution contents change.
