#!/bin/bash

# Recon Farm Kit - Enhanced Offensive Security Recon Script
# Author: @evanricafort

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
RESET='\033[0m'

# ASCII Banner
RECON_FARM_KIT="
▗▄▄▖ ▗▞▀▚▖▗▞▀▘ ▄▄▄  ▄▄▄▄       ▗▄▄▄▖▗▞▀▜▌ ▄▄▄ ▄▄▄▄       ▗▖ ▗▖▄    ■
▐▌ ▐▌▐▛▀▀▘▝▚▄▖█   █ █   █      ▐▌   ▝▚▄▟▌█    █ █ █      ▐▌▗▞▘▄ ▗▄▟▙▄▖
▐▛▀▚▖▝▚▄▄▖    ▀▄▄▄▀ █   █      ▐▛▀▀▘     █    █   █      ▐▛▚▖ █   ▐▌
▐▌ ▐▌                          ▐▌                        ▐▌ ▐▌█   ▐▌
                                                                  ▐▌
                          by @evanricafort
"

# Variables
OUTPUT_DIR="results"
THREADS=10
DIRSEARCH_WORDLIST="/usr/share/wordlists/dirsearch.txt"
REQUIRED_TOOLS=("subfinder" "sublist3r" "assetfinder" "httpx" "katana" "waybackurls" "nuclei" "dirsearch" "curl" "uro")
NUCLEI_TEMPLATE_DIR="$HOME/nuclei-templates"
DISCORD_WEBHOOK="https://discord.com/api/webhooks/1325507149496979486/OSR63BDkR7I3MrSrA2sdjJGfQ6ubgvstK8cqVG1yXfPHno6_3w0_o-pY9cV3Uvs7P6NE"  # Replace with your Discord webhook

# Function: Send message to Discord
discord_notify() {
  local content="$1"
  if [[ -n "$DISCORD_WEBHOOK" ]]; then
    curl -s -H "Content-Type: application/json" \
      -X POST -d "{\"content\": \"$content\"}" "$DISCORD_WEBHOOK" > /dev/null
  fi
}

# Function: Install missing tools
install_tool() {
  case "$1" in
    subfinder) go install -v github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest ;;
    sublist3r) pip3 install sublist3r ;;
    assetfinder) go install github.com/tomnomnom/assetfinder@latest ;;
    httpx) go install -v github.com/projectdiscovery/httpx/cmd/httpx@latest ;;
    katana) go install -v github.com/projectdiscovery/katana/cmd/katana@latest ;;
    waybackurls) go install -v github.com/tomnomnom/waybackurls@latest ;;
    nuclei) go install -v github.com/projectdiscovery/nuclei/v2/cmd/nuclei@latest ;;
    dirsearch) git clone https://github.com/maurosoria/dirsearch.git && ln -s dirsearch/dirsearch.py /usr/local/bin/dirsearch ;;
    uro) pip3 install uro ;;
    curl) echo -e "${RED}[-] curl is not installed. Please install it manually.${RESET}" && exit 1 ;;
    *) echo -e "${RED}[-] Unknown tool $1. Install it manually.${RESET}" && exit 1 ;;
  esac
}

# Function: Check and install tools
check_tools() {
  echo -e "${YELLOW}[!] Checking for required tools...${RESET}"
  for tool in "${REQUIRED_TOOLS[@]}"; do
    if ! command -v "$tool" &>/dev/null; then
      echo -e "${RED}[-] '$tool' not found. Installing...${RESET}"
      install_tool "$tool"
      export PATH="$PATH:$(go env GOPATH)/bin"
    fi
  done
  echo -e "${GREEN}[+] All tools are available.${RESET}"
}

# Function: Usage
usage() {
  echo -e "${CYAN}Usage: $0 -d <domain> | -f <file> [-o <output_dir>] [-w <wordlist>] [-temp <nuclei_templates>]${RESET}"
  exit 1
}

# Parse arguments
while [[ $# -gt 0 ]]; do
  case $1 in
    -d) DOMAIN=$2; shift 2 ;;
    -f) FILE=$2; shift 2 ;;
    -o) OUTPUT_DIR=$2; shift 2 ;;
    -w) DIRSEARCH_WORDLIST=$2; shift 2 ;;
    -temp) NUCLEI_TEMPLATE_DIR=$2; shift 2 ;;
    -h|--help) usage ;;
    *) echo -e "${RED}Unknown option: $1${RESET}"; usage ;;
  esac
done

[[ -z "$DOMAIN" && -z "$FILE" ]] && usage

# Check and install required tools
check_tools

# Display Banner
echo -e "${CYAN}$RECON_FARM_KIT${RESET}"
mkdir -p "$OUTPUT_DIR"

# Function: Process Domain
process_domain() {
  local domain="$1"
  local domain_dir="$OUTPUT_DIR/$domain"
  mkdir -p "$domain_dir/html"

  discord_notify ":compass: Starting recon for **$domain**"

  echo -e "${YELLOW}[!] Starting subdomain enumeration...${RESET}"
  subfinder -d "$domain" -silent > "$domain_dir/subfinder.txt"
  sleep 2
  sublist3r -d "$domain" -o "$domain_dir/sublist3r.txt"
  sleep 2
  assetfinder --subs-only "$domain" > "$domain_dir/assetfinder.txt"
  sleep 2

  cat "$domain_dir/"*.txt | sort -u > "$domain_dir/all_subdomains.txt"
  echo -e "${GREEN}[+] Subdomains collected.${RESET}"

  echo -e "${YELLOW}[!] Running httpx to check live subdomains...${RESET}"
  httpx -threads 10 -timeout 10 -retries 1 -silent -mc 200 -l "$domain_dir/all_subdomains.txt" -o "$domain_dir/live_subdomains.txt"
  sleep 3

  echo -e "${YELLOW}[!] Running dirsearch on live subdomains (one-by-one)...${RESET}"
  while read -r sub; do
    echo -e "${CYAN}[Dirsearch] Target: $sub${RESET}"
    nice -n 10 dirsearch -u "$sub" -w "$DIRSEARCH_WORDLIST" -x 301,404,500,502,429 -t 5 -q -o "$domain_dir/dirsearch_${sub//[^a-zA-Z0-9]/_}.txt"
    sleep 1
  done < "$domain_dir/live_subdomains.txt"

  echo -e "${YELLOW}[!] Crawling with using katana...${RESET}"
  katana -list "$domain_dir/live_subdomains.txt" -d 2 -o "$domain_dir/urls_katana.txt"
  sleep 3

  echo -e "${YELLOW}[!] Crawling with waybackurls...${RESET}"
  waybackurls "$domain" > "$domain_dir/wayback_main.txt"
  cat "$domain_dir/live_subdomains.txt" | waybackurls > "$domain_dir/wayback_live.txt"
  cat "$domain_dir/"wayback_*.txt | sort -u > "$domain_dir/waybackurls_combined.txt"
  sleep 2

  echo -e "${YELLOW}[!] Combining all URLs for scanning...${RESET}"
  cat "$domain_dir/"{dirsearch_*.txt,waybackurls_combined.txt,urls_katana.txt} 2>/dev/null | sort -u > "$domain_dir/combined_urls.txt"
  sleep 2

  echo -e "${YELLOW}[!] Running Nuclei on live subdomains...${RESET}"
  nice -n 10 nuclei -t "$NUCLEI_TEMPLATE_DIR" -l "$domain_dir/live_subdomains.txt" -o "$domain_dir/nuclei_live.txt" -c 5
  sleep 5

  echo -e "${YELLOW}[!] Running Nuclei on combined URLs...${RESET}"
  nice -n 10 nuclei -t "$NUCLEI_TEMPLATE_DIR" -l "$domain_dir/combined_urls.txt" -o "$domain_dir/nuclei_urls.txt" -c 5
  sleep 5

  echo -e "${YELLOW}[!] Fetching Web Archive snapshots...${RESET}"
  curl -sG "https://web.archive.org/cdx/search/cdx" \
    --data-urlencode "url=*.$domain" \
    --data-urlencode "output=text" \
    --data-urlencode "fl=original" \
    --data-urlencode "collapse=urlkey" > "$domain_dir/wbrecon.txt"
  sleep 1

  uro < "$domain_dir/wbrecon.txt" | grep -E '\.(xls|sql|json|docx?|zip|tar|log|ini|yaml|pem|key|db|bak|cfg|env)' > "$domain_dir/sensitive_files.txt"
  cat "$domain_dir/wbrecon.txt" | grep -oE "[A-Za-z0-9._%+-]+@$domain" | sort -u > "$domain_dir/leaked_emails.txt"
  sleep 2

  echo -e "${YELLOW}[!] Checking for Header-based SQLi scan with HTTPX...${RESET}"
  cat "$domain_dir/live_subdomains.txt" | httpx -silent -H "X-Forwarded-For: 'XOR(if(now()=sysdate(),sleep(13),0))OR" -rt -timeout 20 -mrt '>13' > "$domain_dir/sql_injection.txt"
  sleep 2

  echo -e "${GREEN}[+] Scan completed for $domain.${RESET}"
  # Prepare and send summary
  local total_subdomains=$(wc -l < "$domain_dir/all_subdomains.txt" 2>/dev/null || echo 0)
  local live_subdomains=$(wc -l < "$domain_dir/live_subdomains.txt" 2>/dev/null || echo 0)
  local total_urls=$(wc -l < "$domain_dir/combined_urls.txt" 2>/dev/null || echo 0)
  local nuclei_live=$(wc -l < "$domain_dir/nuclei_live.txt" 2>/dev/null || echo 0)
  local nuclei_urls=$(wc -l < "$domain_dir/nuclei_urls.txt" 2>/dev/null || echo 0)
  local sensitive_files=$(wc -l < "$domain_dir/sensitive_files.txt" 2>/dev/null || echo 0)
  local leaked_emails=$(wc -l < "$domain_dir/leaked_emails.txt" 2>/dev/null || echo 0)
  local summary=$(cat <<EOF
  📊 **Scan Summary for $domain**
  • 🌐 Subdomains found: \`$total_subdomains\`
  • ✅ Live subdomains: \`$live_subdomains\`
  • 📎 URLs discovered: \`$total_urls\`
  • ⚡ Nuclei (live): \`$nuclei_live\`
  • ⚡ Nuclei (URLs): \`$nuclei_urls\`
  • 🔐 Sensitive files: \`$sensitive_files\`
  • 📧 Leaked emails: \`$leaked_emails\`
EOF
  )
  discord_notify "$summary"

  cat > "$html_dir/report.html" <<EOF
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>Recon Report: $domain</title>
  <style>
    body { font-family: Arial, sans-serif; padding: 20px; background: #f4f4f4; color: #333; }
    h1 { color: #444; }
    .section { margin-bottom: 20px; }
    pre { background: #eee; padding: 10px; border-left: 4px solid #888; }
  </style>
</head>
<body>
  <h1>Recon Report for $domain</h1>

  <div class="section">
    <h2>Summary</h2>
    <ul>
      <li><strong>Subdomains found:</strong> $total_subdomains</li>
      <li><strong>Live subdomains:</strong> $live_subdomains</li>
      <li><strong>URLs discovered:</strong> $total_urls</li>
      <li><strong>Nuclei (live):</strong> $nuclei_live</li>
      <li><strong>Nuclei (URLs):</strong> $nuclei_urls</li>
      <li><strong>Sensitive files:</strong> $sensitive_files</li>
      <li><strong>Leaked emails:</strong> $leaked_emails</li>
    </ul>
  </div>

  <div class="section">
    <h2>Live Subdomains</h2>
    <pre>$(cat "$domain_dir/live_subdomains.txt" 2>/dev/null)</pre>
  </div>

  <div class="section">
    <h2>Leaked Emails</h2>
    <pre>$(cat "$domain_dir/leaked_emails.txt" 2>/dev/null)</pre>
  </div>

  <div class="section">
    <h2>Sensitive Files</h2>
    <pre>$(cat "$domain_dir/sensitive_files.txt" 2>/dev/null)</pre>
  </div>
</body>
</html>
EOF

}

# Process input
[[ -n "$DOMAIN" ]] && process_domain "$DOMAIN"
[[ -n "$FILE" ]] && while read -r d; do process_domain "$d"; done < "$FILE"

echo -e "${CYAN}[+] All recon tasks completed. Output saved in $OUTPUT_DIR${RESET}"
discord_notify ":sparkles: Recon tasks finished. Check output in **$OUTPUT_DIR**."

INDEX_HTML="$OUTPUT_DIR/index.html"
cat > "$INDEX_HTML" <<EOF
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>Recon Dashboard</title>
  <style>
    body { font-family: Arial, sans-serif; padding: 20px; background: #f8f8f8; }
    h1 { color: #444; }
    ul { list-style: none; padding: 0; }
    li { margin: 10px 0; }
    a { text-decoration: none; color: #1a73e8; }
    a:hover { text-decoration: underline; }
  </style>
</head>
<body>
  <h1>Recon Dashboard</h1>
  <ul>
EOF

# Add links for each domain
for domain_dir in "$OUTPUT_DIR"/*; do
  domain=$(basename "$domain_dir")
  report_path="$domain_dir/html/report.html"
  [[ -f "$report_path" ]] && echo "    <li><a href=\"$domain/html/report.html\">$domain</a></li>" >> "$INDEX_HTML"
done

cat >> "$INDEX_HTML" <<EOF
  </ul>
  <p>Generated on $(date)</p>
</body>
</html>
EOF

echo -e "${GREEN}[+] HTML reports generated. View them in a browser.${RESET}"
echo -e "${CYAN}    Local dashboard: file://$PWD/$OUTPUT_DIR/index.html${RESET}"
echo -e "${CYAN}    Or run: python3 -m http.server -d $OUTPUT_DIR${RESET}"
