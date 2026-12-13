#!/usr/bin/env bash
# Small session flag for the zjstatus bar: "● <running>" plus "○ <exited>" when any can be resurrected.
list=$(/home/ali/.local/bin/zellij list-sessions --no-formatting 2>/dev/null)
running=$(grep -vc 'EXITED' <<<"$list")
exited=$(grep -c 'EXITED' <<<"$list")
out="● $running"
(( exited > 0 )) && out+="  ○ $exited"
printf '%s' "$out"
