# shellcheck shell=bash
# --- preset review: what a preset does, and what tends to make it look worse -----
# An effect's kind, from its file name (order matters: the first match wins).
FX_KIND_JQ='def kind: ascii_downcase as $f
  | if   ($f | test("lilium|convertcolorspace|monitorgamma|autohdr|sdr_trc|inverse_tone|hdr_converter|hdr_black")) then "gamma"
    elif ($f | test("^(smaa|fxaa|cmaa|nfaa|daa|dlaa|temporal_aa|pirate_fxaa|cfxaa|cdlaa)|martysmods_smaa")) then "aa"
    elif ($f | test("mxao|ssao|ssdo|dof|nglighting|radiantgi|rtgi|_gi\\.|zn_gi|ssr|ssrt|fog|depth|gloomao|neogi|pirate_depth")) then "depth"
    elif ($f | test("grain|chromatic|^ca\\.|flexibleca|vignette|noise|letterbox|lens|anamorph|scanline|crt|vhs|halftone|prism")) then "film"
    elif ($f | test("bloom|glow|godrays|flare|halation|magichdr|fakehdr|hdrbloom")) then "bloom"
    elif ($f | test("clarity|localcontrast|_lc\\.|quark_local")) then "detail"
    elif ($f | test("sharp|^cas\\.|rcas|unsharp|deblur|finesharp|filmicanamorph")) then "sharpen"
    elif ($f | test("colou?r|technicolor|levels|curves|vibrance|lut|tonemap|lightroom|grading|satur|matrix|tint|sepia|pd80_0[34]|lift|dpx|cross|emphasize|pcolors|hsl|hue|balance|contrast|exposure|gamma|dehaze|filmic")) then "color"
    else "other" end;'

# fx review <preset.ini> → {effects:[{technique,file,kind}], count:{kind:n}, flags:[{t,tone,why,off:[files]}], verdict, suggestOff:[files]}
fx_review() {
    local techs
    techs="$(tr -d '\r' < "$1" | grep -m1 -E '^Techniques=' | cut -d= -f2-)"
    jq -nc --arg techs "$techs" --arg ini "$(tr -d '\r' < "$1")" "$FX_KIND_JQ"'
      ($ini | split("\n")) as $l
      # a numeric setting of an effect: [<file>] … key=value
      | def setting($file; $key): ([range(0; $l | length) as $i | select($l[$i] == "[" + $file + "]") | $i] | first) as $s
            | if $s == null then null else
              ([$l[$s + 1:][] ] | (to_entries | map(select(.value | startswith("["))) | first | .key // length) as $e
               | .[0:$e] | map(select(startswith($key + "="))) | first // null
               | if . == null then null else (split("=")[1] | split(",")[0] | tonumber? ) end) end;
      [$techs | split(",")[] | select(contains("@")) | split("@") | {technique:.[0], file:.[1], kind:(.[1] | kind)}] as $e
      | ($e | group_by(.kind) | map({key:.[0].kind, value:length}) | from_entries) as $c
      | ([$e[] | select(.kind == "sharpen")]) as $sh
      # the one to keep: CAS (contrast-adaptive, the cleanest) when there is one
      | (([$sh[] | select(.file | test("^(CAS|RCAS)\\.fx$"; "i"))] | first) // $sh[0]) as $keep
      | ($c.detail // 0) as $det
      | (setting("CAS.fx"; "Sharpening") // 0) as $cas
      | [ (if ($sh | length) >= 2 then {t:"\($sh | length) SHARPENERS", tone:"bad",
              why:"\($sh | length) sharpening effects stacked (\($sh | map(.technique) | join(", "))): halos and grain. One is enough.",
              off:[$sh[] | select(.file != $keep.file) | .file]} else empty end),
          (if ($sh | length) + $det >= 3 then {t:"OVER-SHARP", tone:"warn",
              why:"\($sh | length) sharpener(s) + \($det) local-contrast effect(s) (Clarity…): too much detail enhancement, the image gets harsh.", off:[]} else empty end),
          (if ($sh | length) >= 1 and $cas >= 0.9 then {t:"SHARP 100 %", tone:"warn",
              why:"CAS at full strength: set the game'"'"'s own sharpening to 0 so it isn'"'"'t sharpened twice.", off:[]} else empty end),
          (if ($c.gamma // 0) > 0 then {t:"GAMMA", tone:"bad",
              why:"Gamma / colour-space tools (\([$e[] | select(.kind == "gamma") | .technique] | join(", "))) are made for one monitor or HDR setup: on another they wash out or darken the picture.",
              off:[$e[] | select(.kind == "gamma") | .file]} else empty end),
          (if ($c.color // 0) >= 4 then {t:"STRONG COLOUR", tone:"warn",
              why:"\($c.color) colour effects: a strong style of its own, not a fix — very different from the game'"'"'s look.", off:[]} else empty end),
          (if ($c.film // 0) > 0 then {t:"FILM FX", tone:"info",
              why:"Grain / chromatic aberration / vignette (\([$e[] | select(.kind == "film") | .technique] | join(", "))): a taste, many find them worse.",
              off:[$e[] | select(.kind == "film") | .file]} else empty end),
          (if ($c.depth // 0) > 0 then {t:"NEEDS DEPTH", tone:"info",
              why:"\([$e[] | select(.kind == "depth") | .technique] | join(", ")) read the depth buffer: if you see halos or shading on the UI, turn them off.", off:[]} else empty end),
          (if ($e | length) >= 10 then {t:"\($e | length) EFFECTS", tone:"info", why:"Many effects: more GPU cost and more ways to look off.", off:[]} else empty end) ] as $fl
      | {effects:$e, count:$c, flags:$fl,
         suggestOff:([$fl[].off[]] | unique),
         verdict:(if ($e | length) == 0 then "empty"
                  elif any($fl[]; .tone == "bad") or ($e | length) >= 10 then "strong"
                  elif any($fl[]; .tone == "warn") or ($e | length) >= 6 then "moderate" else "light" end)}'
}
