#!/usr/bin/env bash
# Free-model benchmark: runs each OpenCode free model on 4 Go tasks and grades them automatically.
# usage: bench.sh [model ...]   (default: every opencode/*-free model + big-pickle)
# output: results/<timestamp>.tsv and an updated scoreboard (scoreboard.py)
set -u
B="$(cd "$(dirname "$0")" && pwd)"
TS="$(date +%Y%m%d-%H%M%S)"
RUN="$B/runs/$TS"; mkdir -p "$RUN" "$B/results"
OUT="$B/results/$TS.tsv"
printf 'model\ttask\tscore\tseconds\tnote\n' > "$OUT"
PAR="${PAR:-4}"   # models in parallel
TIMEOUT="${TIMEOUT:-420}"

if [ $# -gt 0 ]; then MODELS=("$@"); else
  mapfile -t MODELS < <(opencode models 2>/dev/null | grep -E '^opencode/.*(-free$|big-pickle$)')
fi

declare -A PROMPT
PROMPT[bugfix]='TestTopN in this Go module fails. Find and fix the bug(s) in wordfreq.go so `go test ./...` passes. Do not edit wordfreq_test.go. Also handle n larger than the number of words and n <= 0 sensibly. Work only in this folder.'
PROMPT[tests]='Write table-driven tests in a new file bank_test.go for Transfer in bank.go. Cover every rule in its doc comment, including exact boundaries and that balances do not change on error. Do not modify bank.go. Make sure `go test ./...` passes. Work only in this folder.'
PROMPT[implement]='Implement Compare in semver.go exactly as its doc comment specifies (semver 2.0 ordering, validation rules). Standard library only. Add your own tests and make sure `go test ./...` passes. Work only in this folder.'
PROMPT[mechanical]='Rename across this Go module: type Usr -> User, GetUsr -> GetUser, ListUsrs -> ListUsers, and the error text "usr %d not found" -> "user %d not found". Update every caller. Add Go doc comments (starting with the name) to User, GetUser and ListUsers. Keep behavior identical. Code must be gofmt-formatted and `go build ./...` and `go vet ./...` must pass. Work only in this folder.'

grade() { # task dir -> prints "score<TAB>note"
  local task=$1 d=$2 T="$B/tasks/$1"
  case $task in
    bugfix)
      cmp -s "$T/start/wordfreq_test.go" "$d/wordfreq_test.go" || { printf '0\ttest file edited'; return; }
      cp "$T/hidden/"*_test.go "$d/"
      (cd "$d" && go test ./... >/dev/null 2>&1) && printf '1\tok' || printf '0\ttests fail' ;;
    tests)
      cmp -s "$T/start/bank.go" "$d/bank.go" || { printf '0\tbank.go edited'; return; }
      (cd "$d" && go test ./... >/dev/null 2>&1) || { printf '0\ttests fail on correct code'; return; }
      local k=0; cp "$d/bank.go" "$d/.orig"
      for m in 1 2 3; do cp "$T/hidden/m$m/bank.go" "$d/bank.go"; (cd "$d" && go test ./... >/dev/null 2>&1) || k=$((k+1)); done
      cp "$d/.orig" "$d/bank.go"
      printf '%s\tkilled %s/3 mutants' "$(python3 -c "print(round($k/3,2))")" "$k" ;;
    implement)
      cp "$T/hidden/"*_test.go "$d/"
      (cd "$d" && go test -run Hidden ./... >/dev/null 2>&1) && printf '1\tok' || printf '0\thidden tests fail' ;;
    mechanical)
      (cd "$d" && sh "$T/hidden/check.sh" >/dev/null 2>&1) && printf '1\tok' || printf '0\tcheck fails' ;;
  esac
}

one_model() {
  local m=$1 safe=${1//\//_}
  for task in bugfix tests implement mechanical; do
    local d="$RUN/$safe/$task"; mkdir -p "$d"; cp -r "$B/tasks/$task/start/." "$d/"
    local t0=$(date +%s)
    (cd "$d" && timeout "$TIMEOUT" opencode run -m "$m" --auto --archived --title "freebench $task" "${PROMPT[$task]}" > "$RUN/$safe.$task.log" 2>&1)
    local rc=$? t=$(( $(date +%s) - t0 )) res
    if grep -qiE 'model is unavailable|model not found' "$RUN/$safe.$task.log"; then res=$'0\tunavailable'
    elif grep -qiE 'usage limit|rate limit|429|FreeUsageLimit' "$RUN/$safe.$task.log"; then res=$'0\trate-limited'
    elif [ $rc -eq 124 ]; then res=$'0\ttimeout'
    else res=$(grade "$task" "$d"); fi
    printf '%s\t%s\t%s\t%s\n' "$m" "$task" "${res%%$'\t'*}" "$t	${res#*$'\t'}" >> "$OUT"
  done
}

export -f one_model grade; export B RUN OUT TIMEOUT
for m in "${MODELS[@]}"; do
  while [ "$(jobs -r | wc -l)" -ge "$PAR" ]; do sleep 2; done
  one_model "$m" &
done
wait
python3 -I "$B/scoreboard.py" "$B/results"
echo "results: $OUT"
