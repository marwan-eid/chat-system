FROM golang:1.22 as builder
WORKDIR /src
COPY go.mod ./
RUN go mod download
COPY . .
RUN go mod tidy
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -o /bin/go-writer ./cmd/server

FROM gcr.io/distroless/base-debian12
ENV PORT=8080
COPY --from=builder /bin/go-writer /go-writer
USER nonroot:nonroot
EXPOSE 8080
ENTRYPOINT ["/go-writer"]
