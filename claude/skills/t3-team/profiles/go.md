# Profile: Go backend

- Split tasks by package. One package per task where possible.
- Hot files the orchestrator owns: `go.mod`, `go.sum`, `main.go`/`cmd/*` wiring, shared interfaces, migration index, config structs used across packages.
- Setup in a new worktree: `go mod download`.
- Checks (run all that apply): `gofmt -l .` (must print nothing), `go build ./...`, `go vet ./...`, `go test -race ./...`; `golangci-lint run` if `.golangci.yml` exists.
- Reviewer focus: error wrapping and handling, `context` propagation and cancellation, goroutine and channel leaks, data races, SQL injection and transaction handling, nil maps and pointers, resource closing (`defer rows.Close()`).
- QA: table-driven tests; `httptest` for handlers; test error paths.
