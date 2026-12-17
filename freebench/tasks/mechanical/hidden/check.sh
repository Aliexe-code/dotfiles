#!/bin/sh
# run inside the task dir
set -e
go build ./... && go vet ./...
! grep -rqE '\bUsr\b|GetUsr|ListUsrs|"usr ' --include=*.go .
grep -rq 'func GetUser(' store/ && grep -rq 'func ListUsers(' store/ && grep -rq 'type User struct' store/
grep -rq 'user %d not found' store/
[ "$(gofmt -l . | wc -l)" = 0 ]
for f in GetUser ListUsers; do grep -B1 "^func $f" store/store.go | head -1 | grep -q "^// $f"; done
grep -B1 '^type User struct' store/store.go | head -1 | grep -q '^// User'
out=$(go run .); [ "$out" = "ann bob 2" ]
