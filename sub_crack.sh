#!/usr/bin/env bash
#
# Sub Crack - Subdomain Discovery Tool
# Aggregates results from multiple subdomain enumeration sources
# (active tools + passive APIs), deduplicates, and optionally
# checks which discovered subdomains are alive.
#
# Author : Prakash K
# GitHub : https://github.com/0zsh4d0w/Sub_crack
#

set -uo pipefail

# ──────────────────────────────────────────────────────────
# COLORS
# ──────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

banner() {
echo -e "${RED}${BOLD}"
cat << "EOF"
 ____        _      ____               _
/ ___| _   _| |__  / ___|_ __ __ _  ___| | __
\___ \| | | | '_ \| |   | '__/ _` |/ __| |/ /
 ___) | |_| | |_) | |___| | | (_| | (_|   <
|____/ \__,_|_.__/ \____|_|  \__,_|\___|_|\_\

EOF
echo -e "${NC}${CYAN}        Subdomain Discovery & Aggregation Tool${NC}"
echo -e "${YELLOW}        github.com/0zsh4d0w/Sub_crack${NC}"
echo ""
}

# ──────────────────────────────────────────────────────────
# USAGE
# ──────────────────────────────────────────────────────────
usage() {
    echo -e "${BOLD}Usage:${NC} $0 -d <domain> [options]"
    echo ""
    echo "Options:"
    echo "  -d <domain>     Target domain (required), e.g. example.com"
    echo "  -o <dir>        Output directory (default: ./results/<domain>)"
    echo "  -a              Also run active brute-force tools (amass -brute, gobuster, bbot active)"
    echo "                  WARNING: these are slow and noisy"
    echo "  -c              Check which discovered subdomains are alive (HTTP probe)"
    echo "  -w <wordlist>   Wordlist for gobuster (default: /usr/share/wordlists/subdomain_megalist.txt)"
    echo "  -h              Show this help message"
    echo ""
    echo "Example:"
    echo "  $0 -d example.com -c"
    echo "  $0 -d example.com -a -c -w /usr/share/wordlists/dns.txt"
    exit 1
}

# ──────────────────────────────────────────────────────────
# DEFAULTS
# ──────────────────────────────────────────────────────────
DOMAIN=""
OUTDIR=""
RUN_ACTIVE=false
CHECK_ALIVE=false
WORDLIST="/usr/share/wordlists/subdomain_megalist.txt"

while getopts "d:o:aw:ch" opt; do
    case "$opt" in
        d) DOMAIN="$OPTARG" ;;
        o) OUTDIR="$OPTARG" ;;
        a) RUN_ACTIVE=true ;;
        c) CHECK_ALIVE=true ;;
        w) WORDLIST="$OPTARG" ;;
        h) usage ;;
        *) usage ;;
    esac
done

if [[ -z "$DOMAIN" ]]; then
    echo -e "${RED}[!] Error: domain is required.${NC}"
    usage
fi

[[ -z "$OUTDIR" ]] && OUTDIR="./results/${DOMAIN}"
mkdir -p "$OUTDIR/raw"

MASTER_FILE="$OUTDIR/all_subdomains.txt"
ALIVE_FILE="$OUTDIR/alive_subdomains.txt"
SCRATCH="$OUTDIR/.scratch"
> "$SCRATCH"   # truncate/create combined scratch file

banner
echo -e "${CYAN}Target domain   :${NC} $DOMAIN"
echo -e "${CYAN}Output directory:${NC} $OUTDIR"
echo -e "${CYAN}Active modules  :${NC} $RUN_ACTIVE"
echo -e "${CYAN}Liveness check  :${NC} $CHECK_ALIVE"
echo ""

# ──────────────────────────────────────────────────────────
# HELPERS
# ──────────────────────────────────────────────────────────

# check_tool <tool_name>
# Returns 0 if installed, 1 if not. Never exits the script.
check_tool() {
    command -v "$1" &>/dev/null
}

# run_source <label> <command_to_eval> <raw_output_filename>
# Runs a command, appends its stdout into both a raw file and the scratch
# combined file. Skips silently (with a clear message) if the underlying
# tool isn't installed - this is handled by the caller via check_tool.
run_source() {
    local label="$1"
    local raw_file="$OUTDIR/raw/$2"
    shift 2
    echo -ne "${BLUE}[*] Running:${NC} ${label} ... "
    if "$@" > "$raw_file" 2>/dev/null; then
        local count
        count=$(wc -l < "$raw_file" | tr -d ' ')
        echo -e "${GREEN}done${NC} (${count} lines)"
        cat "$raw_file" >> "$SCRATCH"
    else
        echo -e "${YELLOW}finished with warnings${NC} (partial results kept)"
        cat "$raw_file" >> "$SCRATCH" 2>/dev/null
    fi
}

skip_msg() {
    echo -e "${YELLOW}[-] Skipping ${1}: not installed.${NC} Install with: ${2}"
}

# ──────────────────────────────────────────────────────────
# 1. ACTIVE / LOCAL CLI TOOLS
# ──────────────────────────────────────────────────────────
echo -e "${BOLD}== Active & CLI Tools ==${NC}"

# subfinder
if check_tool subfinder; then
    run_source "subfinder" "subfinder.txt" subfinder -d "$DOMAIN" -all -silent
else
    skip_msg "subfinder" "go install -v github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest"
fi

# assetfinder
if check_tool assetfinder; then
    run_source "assetfinder" "assetfinder.txt" assetfinder --subs-only "$DOMAIN"
else
    skip_msg "assetfinder" "go install github.com/tomnomnom/assetfinder@latest"
fi

# amass (passive - fast, always attempted if installed)
if check_tool amass; then
    run_source "amass (passive)" "amass_passive.txt" amass enum -passive -d "$DOMAIN"
else
    skip_msg "amass" "snap install amass  (or see github.com/owasp-amass/amass)"
fi

# sublist3r
if check_tool sublist3r.py || check_tool sublist3r; then
    SUB3_BIN=$(command -v sublist3r.py || command -v sublist3r)
    echo -ne "${BLUE}[*] Running:${NC} sublist3r ... "
    TMP_S3="$OUTDIR/raw/sublist3r.txt"
    python3 "$SUB3_BIN" -d "$DOMAIN" -o "$TMP_S3" &>/dev/null
    if [[ -s "$TMP_S3" ]]; then
        # sublist3r output sometimes includes a banner; strip non-domain lines
        grep -Eo "([a-zA-Z0-9_-]+\.)+${DOMAIN}" "$TMP_S3" > "$TMP_S3.clean" || true
        mv "$TMP_S3.clean" "$TMP_S3"
        count=$(wc -l < "$TMP_S3" | tr -d ' ')
        echo -e "${GREEN}done${NC} (${count} lines)"
        cat "$TMP_S3" >> "$SCRATCH"
    else
        echo -e "${YELLOW}no output${NC}"
    fi
else
    skip_msg "sublist3r" "git clone https://github.com/aboul3la/Sublist3r && pip3 install -r requirements.txt"
fi

# findomain
if check_tool findomain; then
    run_source "findomain" "findomain.txt" findomain -t "$DOMAIN" -q
else
    skip_msg "findomain" "see github.com/Findomain/Findomain/releases"
fi

# bbot (passive subdomain-enum preset)
if check_tool bbot; then
    echo -ne "${BLUE}[*] Running:${NC} bbot ... "
    BBOT_OUT="$OUTDIR/raw/bbot.txt"
    BBOT_SCANDIR="$OUTDIR/raw/bbot_scan"
    mkdir -p "$BBOT_SCANDIR"
    if bbot -t "$DOMAIN" -p subdomain-enum -rf passive -y -o "$BBOT_SCANDIR" -n sub_crack_bbot &>/dev/null; then
        # bbot writes a subdomains.txt inside its scan output folder
        find "$BBOT_SCANDIR" -iname "subdomains.txt" -exec cat {} \; > "$BBOT_OUT" 2>/dev/null
        count=$(wc -l < "$BBOT_OUT" | tr -d ' ')
        echo -e "${GREEN}done${NC} (${count} lines)"
        cat "$BBOT_OUT" >> "$SCRATCH"
    else
        echo -e "${YELLOW}finished with warnings${NC} (partial results kept)"
        find "$BBOT_SCANDIR" -iname "subdomains.txt" -exec cat {} \; > "$BBOT_OUT" 2>/dev/null
        cat "$BBOT_OUT" >> "$SCRATCH" 2>/dev/null
    fi
else
    skip_msg "bbot" "pipx install bbot   (see github.com/blacklanternsecurity/bbot)"
fi

# chaos (ProjectDiscovery - requires CHAOS_KEY env var)
if check_tool chaos; then
    if [[ -n "${CHAOS_KEY:-}" ]]; then
        run_source "chaos" "chaos.txt" chaos -d "$DOMAIN" -key "$CHAOS_KEY" -silent
    else
        echo -e "${YELLOW}[-] Skipping chaos: CHAOS_KEY environment variable not set.${NC}"
    fi
else
    skip_msg "chaos" "go install github.com/projectdiscovery/chaos-client/cmd/chaos@latest"
fi

echo ""

# ──────────────────────────────────────────────────────────
# 2. PASSIVE WEB-BASED SOURCES (no API key required)
# ──────────────────────────────────────────────────────────
echo -e "${BOLD}== Passive Web Sources (crt.sh, AlienVault, urlscan, Wayback) ==${NC}"

if ! check_tool curl || ! check_tool jq; then
    echo -e "${YELLOW}[-] curl and jq are required for passive web sources. Skipping this block.${NC}"
    echo -e "    Install with: sudo apt install curl jq"
else
    # crt.sh
    echo -ne "${BLUE}[*] Querying:${NC} crt.sh ... "
    CRTSH_FILE="$OUTDIR/raw/crtsh.txt"
    curl -s "https://crt.sh/?q=%.${DOMAIN}&output=json" \
        | jq -r '.[].name_value' 2>/dev/null \
        | sed 's/\*\.//g' \
        | sort -u > "$CRTSH_FILE"
    count=$(wc -l < "$CRTSH_FILE" | tr -d ' ')
    echo -e "${GREEN}done${NC} (${count} lines)"
    cat "$CRTSH_FILE" >> "$SCRATCH"

    # AlienVault OTX
    echo -ne "${BLUE}[*] Querying:${NC} AlienVault OTX ... "
    OTX_FILE="$OUTDIR/raw/alienvault.txt"
    curl -s "https://otx.alienvault.com/api/v1/indicators/hostname/${DOMAIN}/passive_dns" \
        | jq -r '.passive_dns[]?.hostname' 2>/dev/null \
        | grep -E "^[a-zA-Z0-9.-]+\.${DOMAIN}$" \
        | sort -u > "$OTX_FILE"
    count=$(wc -l < "$OTX_FILE" | tr -d ' ')
    echo -e "${GREEN}done${NC} (${count} lines)"
    cat "$OTX_FILE" >> "$SCRATCH"

    # urlscan.io
    echo -ne "${BLUE}[*] Querying:${NC} urlscan.io ... "
    URLSCAN_FILE="$OUTDIR/raw/urlscan.txt"
    curl -s "https://urlscan.io/api/v1/search/?q=domain:${DOMAIN}&size=10000" \
        | jq -r '.results[]?.page?.domain' 2>/dev/null \
        | grep -E "^[a-zA-Z0-9.-]+\.${DOMAIN}$" \
        | sort -u > "$URLSCAN_FILE"
    count=$(wc -l < "$URLSCAN_FILE" | tr -d ' ')
    echo -e "${GREEN}done${NC} (${count} lines)"
    cat "$URLSCAN_FILE" >> "$SCRATCH"

    # Wayback Machine (web.archive.org)
    echo -ne "${BLUE}[*] Querying:${NC} Wayback Machine ... "
    WAYBACK_FILE="$OUTDIR/raw/wayback.txt"
    curl -s "http://web.archive.org/cdx/search/cdx?url=*.${DOMAIN}/*&output=json&collapse=urlkey" \
        | jq -r '.[1:][] | .[2]' 2>/dev/null \
        | grep -Eo "([a-zA-Z0-9._-]+\.)?${DOMAIN}" \
        | sort -u > "$WAYBACK_FILE"
    count=$(wc -l < "$WAYBACK_FILE" | tr -d ' ')
    echo -e "${GREEN}done${NC} (${count} lines)"
    cat "$WAYBACK_FILE" >> "$SCRATCH"
fi

echo ""

# ──────────────────────────────────────────────────────────
# 3. ACTIVE BRUTE-FORCE MODULES (slow, optional, -a flag)
# ──────────────────────────────────────────────────────────
if [[ "$RUN_ACTIVE" == true ]]; then
    echo -e "${BOLD}== Active Brute-Force Modules (-a enabled) ==${NC}"
    echo -e "${YELLOW}[!] These modules are slow and generate significant DNS traffic.${NC}"

    # amass active brute force
    if check_tool amass; then
        run_source "amass (active brute-force)" "amass_brute.txt" amass enum -brute -d "$DOMAIN"
    fi

    # gobuster dns
    if check_tool gobuster; then
        if [[ -f "$WORDLIST" ]]; then
            run_source "gobuster dns" "gobuster.txt" gobuster dns -d "$DOMAIN" -w "$WORDLIST" -q
        else
            echo -e "${YELLOW}[-] Skipping gobuster: wordlist not found at ${WORDLIST}${NC}"
        fi
    else
        skip_msg "gobuster" "sudo apt install gobuster"
    fi

    # bbot (full active mode - includes DNS brute-force + mutations)
    if check_tool bbot; then
        echo -ne "${BLUE}[*] Running:${NC} bbot (active, full subdomain-enum) ... "
        BBOT_ACTIVE_OUT="$OUTDIR/raw/bbot_active.txt"
        BBOT_ACTIVE_SCANDIR="$OUTDIR/raw/bbot_active_scan"
        mkdir -p "$BBOT_ACTIVE_SCANDIR"
        bbot -t "$DOMAIN" -p subdomain-enum -y -o "$BBOT_ACTIVE_SCANDIR" -n sub_crack_bbot_active &>/dev/null
        find "$BBOT_ACTIVE_SCANDIR" -iname "subdomains.txt" -exec cat {} \; > "$BBOT_ACTIVE_OUT" 2>/dev/null
        count=$(wc -l < "$BBOT_ACTIVE_OUT" | tr -d ' ')
        echo -e "${GREEN}done${NC} (${count} lines)"
        cat "$BBOT_ACTIVE_OUT" >> "$SCRATCH" 2>/dev/null
    else
        skip_msg "bbot" "pipx install bbot"
    fi

    echo ""
else
    echo -e "${CYAN}[i] Active brute-force modules skipped (use -a to enable amass -brute / gobuster).${NC}"
    echo ""
fi

# ──────────────────────────────────────────────────────────
# 4. MERGE, CLEAN, DEDUPLICATE
# ──────────────────────────────────────────────────────────
echo -e "${BOLD}== Merging & Deduplicating ==${NC}"

# Keep only valid-looking hostnames that belong to the target domain,
# strip wildcards/whitespace, lowercase everything, then sort -u to
# remove exact duplicates.
grep -Eo "([a-zA-Z0-9_-]+\.)+${DOMAIN}" "$SCRATCH" \
    | tr '[:upper:]' '[:lower:]' \
    | sed 's/\.$//' \
    | sort -u > "$MASTER_FILE"

TOTAL=$(wc -l < "$MASTER_FILE" | tr -d ' ')
echo -e "${GREEN}[+] Unique subdomains found: ${TOTAL}${NC}"
echo -e "${GREEN}[+] Saved to: ${MASTER_FILE}${NC}"
echo ""

# ──────────────────────────────────────────────────────────
# 5. LIVENESS CHECK (-c flag)
# ──────────────────────────────────────────────────────────
if [[ "$CHECK_ALIVE" == true ]]; then
    echo -e "${BOLD}== Checking Live Hosts ==${NC}"

    if check_tool httpx; then
        echo -e "${CYAN}[i] Using httpx for fast, accurate liveness checks.${NC}"
        httpx -l "$MASTER_FILE" -silent -o "$ALIVE_FILE" 2>/dev/null
    else
        echo -e "${YELLOW}[-] httpx not found, falling back to curl-based check (slower).${NC}"
        echo -e "    For best results: go install github.com/projectdiscovery/httpx/cmd/httpx@latest"
        > "$ALIVE_FILE"
        while IFS= read -r host; do
            if curl -s -o /dev/null --max-time 5 -w "%{http_code}" "https://${host}" 2>/dev/null | grep -qE "^[2-3][0-9]{2}$"; then
                echo "https://${host}" | tee -a "$ALIVE_FILE"
            elif curl -s -o /dev/null --max-time 5 -w "%{http_code}" "http://${host}" 2>/dev/null | grep -qE "^[2-3][0-9]{2}$"; then
                echo "http://${host}" | tee -a "$ALIVE_FILE"
            fi
        done < "$MASTER_FILE"
    fi

    ALIVE_COUNT=$(wc -l < "$ALIVE_FILE" 2>/dev/null | tr -d ' ')
    echo -e "${GREEN}[+] Alive hosts: ${ALIVE_COUNT}${NC}"
    echo -e "${GREEN}[+] Saved to: ${ALIVE_FILE}${NC}"
    echo ""
fi

# ──────────────────────────────────────────────────────────
# CLEANUP & SUMMARY
# ──────────────────────────────────────────────────────────
rm -f "$SCRATCH"

echo -e "${BOLD}${CYAN}== Summary ==${NC}"
echo -e "Domain             : ${DOMAIN}"
echo -e "Total unique subs   : ${TOTAL}"
[[ "$CHECK_ALIVE" == true ]] && echo -e "Alive subs          : ${ALIVE_COUNT:-0}"
echo -e "All results saved in: ${OUTDIR}/"
echo -e "  - all_subdomains.txt    (master deduplicated list)"
[[ "$CHECK_ALIVE" == true ]] && echo -e "  - alive_subdomains.txt  (confirmed live hosts)"
echo -e "  - raw/                  (per-source raw output for review)"
echo ""
echo -e "${GREEN}Done.${NC}"
