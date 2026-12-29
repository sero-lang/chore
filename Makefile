OUT ?= dist/chore

.PHONY: build install test test-sero fmt vet check release-snapshot clean

build:
	CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o $(OUT) .

install:
	go install .

test:
	go test ./...

test-sero:
	sero test

fmt:
	go fmt ./...

vet:
	go vet ./...

check:
	@unformatted=$$(gofmt -l .); \
	if [ -n "$$unformatted" ]; then \
		echo "Unformatted Go files:"; \
		echo "$$unformatted"; \
		exit 1; \
	fi
	go vet ./...
	go test ./...

release-snapshot:
	goreleaser release --snapshot --clean

clean:
	rm -rf dist
