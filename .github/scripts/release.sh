#!/usr/bin/env bash
# Releases every addon whose .toc Version has no matching git tag yet.
# For each addon folder <Name>/<Name>.toc:
#   - version  = "## Version:" line (a leading "v" is dropped)
#   - project  = "## X-Curse-Project-ID:" line
#   - tag      = <name-lowercase>-v<version>
# If the tag doesn't exist: zip the folder, upload it to CurseForge, push the tag.
# On a push (BEFORE set) only addons whose .toc changed are considered; a manual
# run checks every addon.
set -euo pipefail

: "${CF_API_TOKEN:?Add a CF_API_TOKEN repository secret (CurseForge > My API Tokens)}"
CF_GAME_VERSION="${CF_GAME_VERSION:-1.60.1}"   # WoW Forever's game version on CurseForge
API="https://wow.curseforge.com/api"

git fetch --tags --quiet

game_version_id() {
  curl -fsS -H "X-Api-Token: $CF_API_TOKEN" "$API/game/version-types" > /tmp/types.json
  curl -fsS -H "X-Api-Token: $CF_API_TOKEN" "$API/game/versions" > /tmp/versions.json
  # Prefer a version named CF_GAME_VERSION whose type mentions "forever"; else any with that name.
  jq -r --arg v "$CF_GAME_VERSION" --slurpfile t /tmp/types.json '
    ($t[0] | map(select((.name + " " + .slug) | test("forever"; "i")) | .id)) as $ft
    | (map(select(.name == $v and ((.gameVersionTypeID) as $id | $ft | index($id)))) +
       map(select(.name == $v))) | .[0].id // empty' /tmp/versions.json
}

# On a push, only look at addons whose .toc changed in that push.
changed=""
if [ -n "${BEFORE:-}" ] && git cat-file -e "$BEFORE^{commit}" 2>/dev/null; then
  changed="$(git diff --name-only "$BEFORE" HEAD -- '*/*.toc')"
fi

GV_ID=""
released=0
for toc in */*.toc; do
  if [ -n "${BEFORE:-}" ] && ! grep -qxF "$toc" <<<"$changed"; then
    continue
  fi
  dir="${toc%%/*}"
  [ "$toc" = "$dir/$dir.toc" ] || continue
  version="$(sed -n 's/^## Version:[[:space:]]*v\{0,1\}\([^[:space:]]*\).*/\1/p' "$toc" | head -1)"
  project="$(sed -n 's/^## X-Curse-Project-ID:[[:space:]]*\([0-9]*\).*/\1/p' "$toc" | head -1)"
  tag="$(echo "$dir" | tr '[:upper:]' '[:lower:]')-v$version"
  if [ -z "$version" ] || [ -z "$project" ]; then
    echo "skip $dir: needs ## Version and ## X-Curse-Project-ID in $toc"; continue
  fi
  if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
    echo "skip $dir: $tag already released"; continue
  fi

  if [ -z "$GV_ID" ]; then
    GV_ID="$(game_version_id)"
    if [ -z "$GV_ID" ]; then
      echo "No CurseForge game version named $CF_GAME_VERSION. Forever versions available:"
      jq -r --slurpfile t /tmp/types.json '
        ($t[0] | map(select((.name + " " + .slug) | test("forever"; "i")) | .id)) as $ft
        | map(select(.gameVersionTypeID as $id | $ft | index($id))) | .[].name' /tmp/versions.json
      exit 1
    fi
  fi

  zip="$dir-$version.zip"
  git archive --format=zip --prefix="$dir/" -o "$zip" "HEAD:$dir"
  changelog="$(git log -20 --pretty='- %s' -- "$dir")"
  metadata="$(jq -n --arg n "$dir $version" --arg c "$changelog" --argjson gv "$GV_ID" \
    '{displayName:$n, changelog:$c, changelogType:"markdown", gameVersions:[$gv], releaseType:"release"}')"

  echo "upload $zip to CurseForge project $project (game version id $GV_ID)"
  curl -fsS -H "X-Api-Token: $CF_API_TOKEN" \
    --form-string "metadata=$metadata" -F "file=@$zip" \
    "$API/projects/$project/upload-file"
  echo

  git tag "$tag"
  git push origin "$tag"
  released=$((released + 1))
done
echo "released $released addon(s)"
