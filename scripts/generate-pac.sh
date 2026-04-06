#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SERVICES_FILE="$ROOT_DIR/services.json"

if [ ! -f "$SERVICES_FILE" ]; then
  echo "Error: $SERVICES_FILE not found."
  exit 1
fi

# Extract enabled domains from services.json using python3
DOMAINS=$(python3 -c "
import json, sys
with open('$SERVICES_FILE') as f:
    data = json.load(f)
domains = []
for key, svc in data['services'].items():
    if svc.get('enabled', False):
        domains.extend(svc['domains'])
for d in domains:
    print(d)
")

if [ -z "$DOMAINS" ]; then
  echo "Warning: No enabled domains found in $SERVICES_FILE"
fi

# Build the JS array entries
JS_ARRAY=""
while IFS= read -r domain; do
  [ -z "$domain" ] && continue
  JS_ARRAY="${JS_ARRAY}    \"${domain}\",
"
done <<< "$DOMAINS"

# Remove trailing comma+newline, add newline
JS_ARRAY=$(echo "$JS_ARRAY" | sed '$ s/,$//')

# Also build a grouped/commented version for readability
GROUPED_JS=$(python3 -c "
import json
with open('$SERVICES_FILE') as f:
    data = json.load(f)
lines = []
for key, svc in data['services'].items():
    if not svc.get('enabled', False):
        continue
    lines.append('    // ' + svc['name'])
    for d in svc['domains']:
        lines.append('    \"' + d + '\",')
    lines.append('')
# Remove trailing empty line and trailing comma
if lines and lines[-1] == '':
    lines.pop()
if lines:
    lines[-1] = lines[-1].rstrip(',')
print('\n'.join(lines))
")

generate_pac() {
  local output_file="$1"
  local proxy_target="$2"

  cat > "$output_file" << PACEOF
function FindProxyForURL(url, host) {
  // Auto-generated from services.json — do not edit manually.
  // Regenerate with: bash scripts/generate-pac.sh
  var proxyDomains = [
${GROUPED_JS}
  ];

  for (var i = 0; i < proxyDomains.length; i++) {
    if (dnsDomainIs(host, proxyDomains[i])) {
      return "${proxy_target}";
    }
  }

  return "DIRECT";
}
PACEOF
  echo "Generated: $output_file"
}

# Generate root proxy.pac (uses placeholder — user replaces or env substitutes)
generate_pac "$ROOT_DIR/proxy.pac" 'PROXY " + "PROXY_SERVER_IP" + ":3128'

# Generate dist/macos/proxy.pac (uses <PROXY_HOST> placeholder for installer)
if [ -d "$ROOT_DIR/dist/macos" ]; then
  generate_pac "$ROOT_DIR/dist/macos/proxy.pac" 'PROXY <PROXY_HOST>:3128'
fi

# Summary
echo ""
echo "Services enabled:"
python3 -c "
import json
with open('$SERVICES_FILE') as f:
    data = json.load(f)
for key, svc in data['services'].items():
    status = 'ON' if svc.get('enabled', False) else 'OFF'
    domains = ', '.join(svc['domains'])
    print(f'  [{status:>3}] {svc[\"name\"]}: {domains}')
"
