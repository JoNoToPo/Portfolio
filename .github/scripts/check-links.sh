#!/usr/bin/env bash
# Checks every external link on the site (index.html + projects/*.html).
# Exits 1 if any link is broken, so the scheduled run fails and GitHub emails the repo owner.
set -uo pipefail

# Hosts that are not real destinations (font preconnects) or that block bots.
SKIP='^https://fonts\.(googleapis|gstatic)\.com|linkedin\.com'
UA='Mozilla/5.0 (portfolio link checker)'

mapfile -t urls < <(grep -rhoE 'href="https?://[^"]+"' index.html projects/ \
  | sed -E 's/^href="//; s/"$//' | sort -u | grep -Ev "$SKIP")

broken=()
summary="| Status | Link |\n|---|---|\n"
for url in "${urls[@]}"; do
  code=000
  # Retry: Railway apps can cold-start slowly or hiccup.
  for attempt in 1 2 3; do
    code=$(curl -sSL -o /dev/null -w '%{http_code}' -A "$UA" --max-time 45 "$url" 2>/dev/null) || code=000
    [[ $code =~ ^(2|3) ]] && break
    sleep 10
  done
  if [[ $code =~ ^(2|3) ]]; then mark="✅ $code"; else mark="❌ $code"; broken+=("$code $url"); fi
  echo "$mark  $url"
  summary+="| $mark | $url |\n"
done

if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  { echo "## Link check: ${#broken[@]} broken of ${#urls[@]}"; echo; printf '%b' "$summary"; } >> "$GITHUB_STEP_SUMMARY"
fi

if (( ${#broken[@]} )); then
  echo; echo "Broken links:"; printf '  %s\n' "${broken[@]}"
  exit 1
fi
echo; echo "All ${#urls[@]} links OK."
