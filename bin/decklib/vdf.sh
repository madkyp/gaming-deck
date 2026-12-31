# shellcheck shell=bash
# --- Valve KeyValues (.vdf) --------------------------------------------------
# Steam rewrites localconfig.vdf / config.vdf on exit, so every write below
# refuses to run while Steam is open. Keys are matched case-insensitively,
# like Steam does. BLOCK paths are "/"-separated (Root/Software/Valve/…).
vdf_escape() { local v="${1//\\/\\\\}"; printf '%s' "${v//\"/\\\"}"; }

# vdf_get <file> <block path> <key>
vdf_get() {
    awk -v P="$2" -v K="$3" '
        BEGIN { n = split(tolower(P), want, "/") }
        function here(   i) { if (d != n) return 0; for (i = 1; i <= n; i++) if (st[i] != want[i]) return 0; return 1 }
        /^[ \t]*"[^"]*"[ \t]*(\/\/.*)?$/ { match($0, /"[^"]*"/); pend = tolower(substr($0, RSTART + 1, RLENGTH - 2)); next }
        /^[ \t]*\{/ { st[++d] = pend; next }
        /^[ \t]*\}/ { d--; next }
        here() && match($0, /^[ \t]*"[^"]*"/) {
            k = substr($0, RSTART, RLENGTH); gsub(/^[ \t]*"|"$/, "", k)
            if (tolower(k) == tolower(K)) {
                v = substr($0, RLENGTH + 1); sub(/^[ \t]*"/, "", v); sub(/"[ \t]*$/, "", v)
                gsub(/\\"/, "\"", v); gsub(/\\\\/, "\\", v); print v; exit
            }
        }' "$1"
}

# vdf_set <file> <block path> KEY=VALUE…  — creates missing blocks; writes in place
vdf_set() {
    local file="$1" path="$2" kv sets tmp; shift 2
    sets="$(mktemp)"; tmp="$(mktemp)"
    for kv in "$@"; do printf '%s\t%s\n' "${kv%%=*}" "$(vdf_escape "${kv#*=}")"; done > "$sets"
    awk -v P="$path" -v SETS="$sets" '
        BEGIN {
            n = split(P, wantc, "/"); for (i = 1; i <= n; i++) want[i] = tolower(wantc[i])
            while ((getline l < SETS) > 0) { i = index(l, "\t"); key[++m] = substr(l, 1, i - 1); val[m] = substr(l, i + 1) }
        }
        function tabs(k,   s) { s = ""; while (k-- > 0) s = s "\t"; return s }
        function prefix(k,   i) { for (i = 1; i <= k; i++) if (st[i] != want[i]) return 0; return 1 }
        function emit_keys(ind,   j) { for (j = 1; j <= m; j++) if (!done[j]) { print tabs(ind) "\"" key[j] "\"\t\t\"" val[j] "\""; done[j] = 1 } }
        /^[ \t]*"[^"]*"[ \t]*(\/\/.*)?$/ { match($0, /"[^"]*"/); pend = tolower(substr($0, RSTART + 1, RLENGTH - 2)); print; next }
        /^[ \t]*\{/ { st[++d] = pend; print; next }
        /^[ \t]*\}/ {
            if (!finished && d == n && prefix(n)) { emit_keys(d); finished = 1 }
            else if (!finished && d < n && prefix(d)) {
                # the rest of the path doesn'"'"'t exist yet: create it here
                for (i = d + 1; i <= n; i++) { print tabs(i - 1) "\"" wantc[i] "\""; print tabs(i - 1) "{" }
                emit_keys(n)
                for (i = n; i > d; i--) print tabs(i - 1) "}"
                finished = 1
            }
            d--; print; next
        }
        d == n && prefix(n) && match($0, /^[ \t]*"[^"]*"/) {
            k = substr($0, RSTART, RLENGTH); gsub(/^[ \t]*"|"$/, "", k)
            for (j = 1; j <= m; j++) if (!done[j] && tolower(k) == tolower(key[j])) {
                print tabs(d) "\"" k "\"\t\t\"" val[j] "\""; done[j] = 1; next_line = 1
            }
            if (next_line) { next_line = 0; next }
        }
        { print }' "$file" > "$tmp" || { rm -f "$sets" "$tmp"; return 1; }
    rm -f "$sets"
    replace_file "$tmp" "$file"; rm -f "$tmp"
}

# vdf_del <file> <block path> [key]  — remove a key, or the whole block
vdf_del() {
    local file="$1" tmp; tmp="$(mktemp)"
    awk -v P="$2" -v K="$3" '
        BEGIN { n = split(tolower(P), want, "/") }
        function here(k,   i) { if (d != k) return 0; for (i = 1; i <= k; i++) if (st[i] != want[i]) return 0; return 1 }
        skip { if ($0 ~ /^[ \t]*\{/) depth++; else if ($0 ~ /^[ \t]*\}/ && --depth == 0) skip = 0; next }
        /^[ \t]*"[^"]*"[ \t]*(\/\/.*)?$/ {
            match($0, /"[^"]*"/); nm = tolower(substr($0, RSTART + 1, RLENGTH - 2))
            if (K == "" && here(n - 1) && nm == want[n]) { skip = 1; depth = 0; next }
            pend = nm; print; next
        }
        /^[ \t]*\{/ { st[++d] = pend; print; next }
        /^[ \t]*\}/ { d--; print; next }
        K != "" && here(n) && match($0, /^[ \t]*"[^"]*"/) {
            k = substr($0, RSTART, RLENGTH); gsub(/^[ \t]*"|"$/, "", k)
            if (tolower(k) == tolower(K)) next
        }
        { print }' "$file" > "$tmp" && replace_file "$tmp" "$file"
    rm -f "$tmp"
}
