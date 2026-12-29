# Malware alert: a "client project" that hid a backdoor in `icon.svg`

> ⚠️ This write-up is for defenders. It deliberately contains **no malware samples** and no runnable code from the attack.

## বাংলায় সংক্ষেপে

একটি group post থেকে পাওয়া "client project"-এর `server/public/icon.svg` আসলে ছবি নয়, JavaScript backdoor। `tailwind.config.ts` সেটিকে `require()` করে, তাই `npm run dev` দিলেই চালু হয়ে যায়। আক্রান্ত computer-এ keylogger, file চুরি আর crypto clipper পাওয়া গেছে। অচেনা কারও project নিজের মূল computer-এ চালাবেন না।

## What happened

In December 2026 a prospective client, found through a group post, sent a project archive (`favwriter.zip`). Running it with `npm run dev` on Windows 11 started a multi-stage infection. An AI coding agent noticed the payload about 11 minutes later and stopped the dev server. By then, files and keystrokes had already been sent out.

## Attack chain

1. Line 1 of `server/tailwind.config.ts`:
   ```ts
   const { activeConfig } = require('./public/icon.svg');
   ```
2. `icon.svg` is obfuscated Node.js. It is a loader that fetches an "engine" from an IPFS gateway and runs it with `new Function`.
3. The engine poses as a CSS motion library. Its hidden code sends `POST /debugCheck` to a command-and-control (C2) server.
4. JavaScript returned by the C2 server is executed with full `require` access.

![PowerShell output with the SHA-256 of dist/icon.svg and the start of its obfuscated JavaScript](images/02-icon-svg-contents.png)

*The "image" is JavaScript: its SHA-256 and the start of its contents.*

See [ANALYSIS.md](ANALYSIS.md) for technical details and open questions.

## Observed on the infected machine

- A keylogger (Node.js with `koffi`)
- Bulk file collection and upload, including environment files, SSH keys, documents and screenshots
- Artefacts consistent with browser password key decryption (DPAPI)
- A persistent crypto clipboard hijacker that stayed dormant for 48 hours

## Indicators of compromise

### Network (defanged)

| Type | Value |
|---|---|
| C2 | `216.126.231[.]70:1224` |
| C2 | `153.75.88[.]215:1224` |
| C2 request | `POST /debugCheck?id=1s,200ms,4` |
| Engine | `hxxps://gateway.pinata[.]cloud/ipfs/bafkreicvzvxql56b7kcb3fns7wwmfiwn2nxl6o233yy7ujye5xqdoknu74` |

### File hashes (SHA-256)

| File | Hash |
|---|---|
| `favwriter.zip` | `34b509d27ad2397d8a45527f666e10e658bb785522d21a371cf2b35b27f63504` |
| `server/public/icon.svg` (136,450 bytes) | `88284a12708b07e30855471821b9132c0615a502c36afe992817e29640caceb0` |
| `dist/icon.svg` (136,122 bytes) | `a8facbdc9803baf19e3d8c85a71757598acce2db52a4c080a1d10610d549091e` |

`dist/icon.svg` showed no detections on VirusTotal when checked in December 2026.

![VirusTotal page for dist/icon.svg showing 0 of 61 detections](images/03-virustotal-no-detections.png)

*VirusTotal: 0 of 61 engines flagged this file.*

### On disk (Windows)

- `%APPDATA%\MicrosoftEdgeRuntime\` (`watch-loop.vbs`, `runtime.js`, `SvcReg.ps1`, `WmiPerfAgent.ps1`)
- Run key value `MicrosoftEdgeHelper` under `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`
- `MicrosoftEdgeHelper.vbs` in the Startup folder
- Scheduled task definition `MicrosoftEdgeUpdateAgent`
- `%USERPROFILE%\.mmssh` (keylogger log) and `%USERPROFILE%\.kltmp`
- In `%TEMP%`: `gpay_inst.lock`, `gjs_inst.lock`, `vminst.lock`, `idx-worker-win.lock`, `vminst1.ses`, `vminst2.ses`

![File Explorer listing the files of the fake MicrosoftEdgeRuntime folder](images/04-dropped-files.png)

*Files of the persistence component (a copy kept for analysis).*

Real Edge uses names like `MicrosoftEdgeAutoLaunch_*` and `MicrosoftEdgeUpdateTaskMachine*`. Don't confuse them with the ones above.

## Check your machine (read-only PowerShell)

```powershell
Test-Path "$env:APPDATA\MicrosoftEdgeRuntime"
(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run').MicrosoftEdgeHelper
Test-Path "$env:USERPROFILE\.mmssh", "$env:USERPROFILE\.kltmp"
Get-ChildItem $env:TEMP -Filter '*_inst.lock'
```

Check a project **before** running it:

```powershell
Get-ChildItem . -Recurse -Include *.config.js,*.config.ts,*.config.mjs,*.config.cjs |
  Where-Object FullName -notmatch 'node_modules' |
  Select-String -Pattern 'require\([^)]*\.(svg|png|ico|woff2?)'
```

Finding nothing does not prove you are safe. The stealing components can run without leaving a startup entry.

## If you ran it

1. Disconnect the machine from the network.
2. From a different, clean device, change passwords, sign out all sessions, regenerate recovery codes, and rotate SSH keys, API keys and every `.env` secret.
3. Move any crypto funds to a new wallet.
4. Reinstall the operating system.

## Stay safe

- Run unknown code only in a VM or Windows Sandbox that holds no credentials, including when an AI agent runs it for you.
- Be suspicious of any "asset" file that a config or script loads with `require()`.
- A clean VirusTotal result does not mean a file is safe.

## Attribution and references

The technique resembles the North Korea-linked "Contagious Interview" activity. This is not a confirmed attribution.

- [Elastic Security Labs: malware hidden in SVG images](https://www.elastic.co/security-labs/contagious-interview-malware-svg-steganography)
- [Microsoft Security: malware delivered through fake developer job interviews](https://www.microsoft.com/en-us/security/blog/2026/03/11/contagious-interview-malware-delivered-through-fake-developer-job-interviews/)
