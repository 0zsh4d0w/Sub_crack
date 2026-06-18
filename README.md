# Sub Crack — Subdomain Discovery Tool

![Bash](https://img.shields.io/badge/Made%20with-Bash-1f425f.svg?logo=gnu-bash&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Linux-success.svg?logo=linux&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-red.svg)
![Status](https://img.shields.io/badge/Status-Active-brightgreen.svg)
![Purpose](https://img.shields.io/badge/Built%20for-Bug%20Bounty%20%26%20Pentesting-orange.svg)

Sub Crack is a Bash-based subdomain enumeration wrapper built for bug bounty hunting and penetration testing reconnaissance. It runs multiple active CLI tools and passive web-based sources against a target domain, merges every result into a single deduplicated list, and (optionally) checks which discovered subdomains are actually alive.

Instead of running ten different tools by hand and manually combining the output, Sub Crack does it in one command and gives you one clean file to work from.

```
 ____        _      ____               _
/ ___| _   _| |__  / ___|_ __ __ _  ___| | __
\___ \| | | | '_ \| |   | '__/ _` |/ __| |/ /
 ___) | |_| | |_) | |___| | | (_| | (_|   <
|____/ \__,_|_.__/ \____|_|  \__,_|\___|_|\_\

        Subdomain Discovery & Aggregation Tool
```

## Features

- **Aggregates 10+ sources** in a single run — active tools and passive APIs combined.
- **Deduplicates automatically** — case-insensitive merge so the same subdomain found by three tools only appears once.
- **Graceful degradation** — if a tool isn't installed, Sub Crack skips it with a clear message and an install hint, instead of crashing.
- **Liveness checking (optional)** — probe every discovered subdomain with `httpx` (or a `curl` fallback) to see which ones actually respond.
- **Raw output preserved** — every source's untouched output is saved separately under `raw/` in case you want to review what each tool contributed.
- **Optional active brute-force mode** — `amass -brute`, `gobuster dns`, and the full `bbot` active preset are off by default (since they're slow and noisy) and only run when explicitly enabled.
- **bbot integration** — bbot is one of the most thorough open-source recon frameworks available and is known to surface significantly more subdomains than single-purpose tools, especially on larger targets, thanks to its mutation and correlation engine.

## Sources Used

| Type | Tool / API | Requires |
|---|---|---|
| 🟢 Active CLI | [subfinder](https://github.com/projectdiscovery/subfinder) | Go install |
| 🟢 Active CLI | [assetfinder](https://github.com/tomnomnom/assetfinder) | Go install |
| 🟢 Active CLI | [amass](https://github.com/owasp-amass/amass) (passive mode) | apt / snap |
| 🟢 Active CLI | [Sublist3r](https://github.com/aboul3la/Sublist3r) | Python3 + pip |
| 🟢 Active CLI | [findomain](https://github.com/Findomain/Findomain) | Binary release |
| 🟢 Active CLI | [bbot](https://github.com/blacklanternsecurity/bbot) (passive subdomain-enum preset) | pipx |
| 🟢 Active CLI | [chaos](https://github.com/projectdiscovery/chaos-client) | Go install + API key |
| 🔵 Passive API | [crt.sh](https://crt.sh/) (Certificate Transparency logs) | curl + jq |
| 🔵 Passive API | [AlienVault OTX](https://otx.alienvault.com/) Passive DNS | curl + jq |
| 🔵 Passive API | [urlscan.io](https://urlscan.io/) | curl + jq |
| 🔵 Passive API | [Wayback Machine](https://web.archive.org/) CDX API | curl + jq |
| 🔴 Brute-force (`-a` flag) | `amass enum -brute`, `gobuster dns`, `bbot` (full active preset) | Wordlist required |
| 🟡 Liveness check (`-c` flag) | [httpx](https://github.com/projectdiscovery/httpx) or curl fallback | Go install (optional) |

Sub Crack checks for each tool with `command -v` before running it. If a tool is missing, it prints a skip message with the exact install command — the script never fails because of a missing dependency.

## Requirements

Minimum to run the passive web sources (works even with zero extra tools installed):

```bash
sudo apt install curl jq
```

For full coverage, install whichever of the active tools you want:

```bash
# Go-based tools
go install -v github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest
go install github.com/tomnomnom/assetfinder@latest
go install github.com/projectdiscovery/httpx/cmd/httpx@latest
go install github.com/projectdiscovery/chaos-client/cmd/chaos@latest

# amass
sudo snap install amass

# bbot
pipx install bbot

# Sublist3r
git clone https://github.com/aboul3la/Sublist3r
cd Sublist3r && pip3 install -r requirements.txt

# gobuster
sudo apt install gobuster
```

You don't need all of these. Sub Crack will simply use whatever is available on your system.

## Installation

```bash
git clone https://github.com/0zsh4d0w/Sub_crack.git
cd Sub_crack
chmod +x sub_crack.sh
```

## Usage

```bash
./sub_crack.sh -d <domain> [options]
```

### Options

| Flag | Description |
|---|---|
| `-d <domain>` | Target domain (required), e.g. `example.com` |
| `-o <dir>` | Output directory (default: `./results/<domain>`) |
| `-a` | Also run active brute-force tools (`amass -brute`, `gobuster dns`, full `bbot` active preset). Slow — off by default. |
| `-c` | Check which discovered subdomains are alive (HTTP probe) |
| `-w <wordlist>` | Wordlist for gobuster (default: `/usr/share/wordlists/subdomain_megalist.txt`) |
| `-h` | Show help |

### Examples

Basic scan using passive sources and whatever active tools are installed:

```bash
./sub_crack.sh -d example.com
```

Scan and check which subdomains are alive:

```bash
./sub_crack.sh -d example.com -c
```

Full scan including slow active brute-force modules, with a custom wordlist:

```bash
./sub_crack.sh -d example.com -a -c -w /usr/share/wordlists/dns.txt
```

Save output to a custom directory:

```bash
./sub_crack.sh -d example.com -o /home/user/recon/example
```

## Output

Each run creates the following structure:

```
results/example.com/
├── all_subdomains.txt      # Final deduplicated list — the main deliverable
├── alive_subdomains.txt    # Only present if -c was used
└── raw/
    ├── subfinder.txt
    ├── assetfinder.txt
    ├── amass_passive.txt
    ├── findomain.txt
    ├── bbot.txt
    ├── crtsh.txt
    ├── alienvault.txt
    ├── urlscan.txt
    ├── wayback.txt
    └── ... (one file per source that ran)
```

`all_subdomains.txt` is the file you'd typically feed into the next stage of your recon pipeline (port scanning, screenshotting, nuclei templates, etc).

## How Deduplication Works

All raw output from every source is combined, then passed through this pipeline:

```bash
grep -Eo "([a-zA-Z0-9_-]+\.)+example.com"   # keep only valid hostnames for the target domain
  | tr '[:upper:]' '[:lower:]'              # normalize case
  | sed 's/\.$//'                           # strip trailing dots
  | sort -u                                 # remove exact duplicates
```

This means `WWW.example.com`, `www.example.com.`, and `www.example.com` from three different tools all collapse into a single line: `www.example.com`.

## Notes on Optional API Keys

- `chaos` requires a free API key from [ProjectDiscovery](https://chaos.projectdiscovery.io/). Export it before running:
  ```bash
  export CHAOS_KEY="your_api_key_here"
  ```
  If `CHAOS_KEY` isn't set, Sub Crack skips this source automatically.

## Disclaimer

This tool is intended for authorized security testing, bug bounty programs, and educational use only. Always ensure you have explicit permission to test a domain before running enumeration or active brute-force modules against it. The author is not responsible for misuse.

## Author

**Prakash K**
GitHub: [@0zsh4d0w](https://github.com/0zsh4d0w)
