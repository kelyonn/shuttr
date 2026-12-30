#!/bin/bash
# hand_over.sh SHOTS_DIR NAME : puts the walk's pictures and logs on the branch
# emulator-walk-NAME, one plain commit on top of the last, so they can be read
# without downloading an artifact. Runs in the workflow, more than once a walk.
set -e
SHOTS=$(realpath "$1"); BRANCH="emulator-walk-$2"; DIR=/tmp/hand_over
command -v convert > /dev/null || sudo apt-get install -yqq imagemagick > /dev/null
URL=${HAND_OVER_URL:-https://x-access-token:${GITHUB_TOKEN}@github.com/${GITHUB_REPOSITORY}.git}
if [ ! -d $DIR ]; then
  git clone -q --depth 1 --branch "$BRANCH" "$URL" $DIR 2>/dev/null || {
    git init -q $DIR
    git -C $DIR checkout -q --orphan "$BRANCH"
    git -C $DIR remote add origin "$URL"
  }
  git -C $DIR rm -rqf . 2>/dev/null || true
fi
cd "$SHOTS"
find . -type f | while read -r f; do
  mkdir -p "$DIR/$(dirname "$f")"
  case $f in
    *.png)
      to="$DIR/${f%.png}.jpg"
      # The newest file may still be on its way from the phone.
      [ -s "$to" ] || convert "$f" -resize '1800x1800>' -quality 88 "$to" 2>/dev/null || rm -f "$to" ;;
    *) cp "$f" "$DIR/$f" ;;
  esac
done
cd $DIR
git add -A
git -c user.name=kelyonn -c user.email=204604048+kelyonn@users.noreply.github.com \
  commit -qm "Walk of ${GITHUB_SHA:0:7}" || exit 0
git push -q origin "HEAD:$BRANCH"
