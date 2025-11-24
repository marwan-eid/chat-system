# Chat System - A High-Performance, Concurrent Chat API

This document provides a comprehensive overview of the chat system, its architecture, features, and instructions for setup, usage, and testing.
This project was done as part of a backend challenge for a company application.

## Table of Contents

- [Project Overview](#project-overview)
- [Features](#features)
- [Architecture and Design](#architecture-and-design)
  - [Technology Stack](#technology-stack)
  - [System Architecture Diagram](#system-architecture-diagram)
  - [Asynchronous Write-Heavy Operations](#asynchronous-write-heavy-operations)
- [Getting Started](#getting-started)
  - [Prerequisites](#prerequisites)
  - [Installation](#installation)
  - [Services](#services)
- [Usage](#usage)
  - [API Endpoints](#api-endpoints)
    - [Applications](#applications)
    - [Chats](#chats)
    - [Messages](#messages)
- [Database](#database)
  - [Schema](#schema)
  - [Indexes](#indexes)
- [Concurrency and Queuing](#concurrency-and-queuing)
  - [Atomic Numbering](#atomic-numbering)
  - [Background Processing with Sidekiq](#background-processing-with-sidekiq)
  - [Count Caching](#count-caching)
- [Testing](#testing)
  - [Unit and Integration Tests (RSpec)](#unit-and-integration-tests-rspec)
  - [Unit Tests (Go)](#unit-tests-go)
  - [End-to-End (E2E) Tests](#end-to-end-e2e-tests)
- [Code Style](#code-style)
- [Performance & Load Testing](#performance--load-testing)
  - [JMeter Test Plan](#jmeter-test-plan)
  - [JMeter Test Results](#jmeter-test-results)
  - [Sidekiq Metrics under Load](#sidekiq-metrics-under-load)
- [Known Limitations & Future Improvements](#known-limitations--future-improvements)

## Project Overview

This project is a robust and high-performance chat system API designed to handle a large volume of concurrent requests. It allows clients to create applications, which act as containers for chats. Each chat, in turn, contains messages. The system is built with a focus on scalability, performance, and data integrity.

A key architectural feature is the use of a hybrid system: a **Go** service handles high-throughput chat and message creation endpoints, while a **Ruby on Rails** API provides the main business logic for reading data and managing applications. This design ensures that write-heavy operations are fast and don't block the main application, while leveraging the power and speed of Rails for other operations.

## Features

- **Application Management**: Create, read, and update applications. Each application is identified by a unique, system-generated token.
- **Chat Management**: Create and read chats within an application. Chats are numbered sequentially, starting from 1 for each application.
- **Message Management**: Create, read, and update messages within a chat. Messages are also numbered sequentially, starting from 1 for each chat.
- **High-Performance Write Endpoints**: A dedicated Go service handles the creation of chats and messages for maximum performance and concurrency.
- **Asynchronous Persistence**: Chat and message creation requests are processed asynchronously using Sidekiq, allowing for immediate server responses.
- **Powerful Search**: Full-text search for messages within a chat, powered by Elasticsearch.
- **Scalable and Concurrent**: Designed to run on multiple servers, with race conditions handled through atomic operations in Redis.
- **Cached Counters**: `chats_count` for applications and `messages_count` for chats are cached and updated periodically to minimize database load.
- **Containerized**: The entire stack is containerized with Docker and can be run with a single command.

## Architecture and Design

### Technology Stack

- **Backend API**: Ruby on Rails 7.1
- **High-Performance Writer**: Go 1.22
- **Database**: MySQL 8.0
- **In-Memory Store/Queue**: Redis 7.2
- **Search**: Elasticsearch 8.13.4
- **Background Jobs**: Sidekiq
- **Containerization**: Docker & Docker Compose

### System Architecture Diagram

The following diagram illustrates the flow of requests for creating a chat:

```
   Client
     |
     | POST /applications/{token}/chats
     |
+----v----+
|         |
| Go API  |
|         |
+----+----+
     | 1. Validates token with MySQL
     | 2. Increments chat number in Redis (atomic)
     | 3. Enqueues job in Redis for Sidekiq
     |
+----v----+
|         |
|  Redis  |
|         |
+----+----+
     |
     | 4. Sidekiq worker picks up the job
     |
+----v----+
|         |
| Sidekiq |-----> 5. Writes chat to MySQL
|         |
+--------+
```

### Asynchronous Write-Heavy Operations

To handle high-throughput scenarios, the creation of chats and messages is offloaded to a lightweight Go service. This service performs the critical, fast operations:

1.  **Validates** the request by checking the existence of the application/chat in MySQL.
2.  **Atomically increments** a counter in Redis to get the next chat/message number. This is a key part of the design to prevent race conditions and ensure unique numbering even with many concurrent requests.
3.  **Enqueues a background job** for a Sidekiq worker.
4.  **Immediately returns a `202 Accepted`** response to the client with the allocated number.

The actual writing to the MySQL database is then handled by a Sidekiq worker in the background. This means the client gets a very fast response and the main request thread is not blocked by database writes.

## Getting Started

### Prerequisites

- [Docker](https://docs.docker.com/get-docker/)
- [Docker Compose](https://docs.docker.com/compose/install/)

### Installation

1.  Clone the repository.
2.  From the root of the project, run:

    ```bash
    docker-compose up --build
    ```

This command will build the Docker images, start all the services, and automatically run database migrations.

**Note on Rerunning:** If you stop the containers and want to run `docker-compose up` again from a clean state, you should first run `docker-compose down -v`. The `-v` flag is important as it removes the named volumes used for the database and other stateful services, ensuring a fresh start.

### Services

The following services will be available:

- **Rails API**: `http://localhost:3000`
- **Go Writer API**: `http://localhost:8080`
- **Sidekiq Dashboard**: `http://localhost:3000/sidekiq`
- **Elasticsearch**: `http://localhost:9200`
- **MySQL**: `localhost:3306`
- **Redis**: `localhost:6379`

## Usage

### API Endpoints

An OpenAPI 3.0 Specification Document is available in the project's root directory.
Here are also some examples of how to use the API with `curl`.

#### Pagination

All `GET` endpoints that return a list of items (e.g., listing applications, chats, or messages) support pagination. You can use the following query parameters:

- `page`: The page number to retrieve.
- `items`: The number of items to display per page (default is 10).

Example:
```bash
curl "http://localhost:3000/applications?page=2&items=20"
```

The response for paginated endpoints will include a `pagy` object with metadata about the current page, total pages, and more. 

#### Applications

- **Create an Application**

  ```bash
  curl -X POST http://localhost:3000/applications \
       -H "Content-Type: application/json" \
       -d '{"name":"My New App"}'
  ```

  _Response:_
  ```json
  {
    "name": "My New App",
    "token": "a_unique_token_string",
    "chats_count": 0
  }
  ```

- **List Applications**

  ```bash
  curl http://localhost:3000/applications
  ```
  This endpoint is paginated. See the [Pagination](#pagination) section for details.

- **Get an Application**

  ```bash
  curl http://localhost:3000/applications/{application_token}
  ```

- **Update an Application**

  ```bash
  curl -X PUT http://localhost:3000/applications/{application_token} \
       -H "Content-Type: application/json" \
       -d '{"name":"My Updated App"}'
  ```

#### Chats

- **Create a Chat** (via Go writer for high performance)

  ```bash
  curl -X POST http://localhost:8080/applications/{application_token}/chats
  ```

  _Response (`202 Accepted`):_
  ```json
  {
    "number": 1
  }
  ```
  **Note**: Since chat creation is asynchronous, a client should poll the `GET /applications/{token}/chats/{number}` endpoint until a `200 OK` is received before trying to add messages to it.

- **List Chats in an Application**

  ```bash
  curl http://localhost:3000/applications/{application_token}/chats
  ```
  This endpoint is paginated. See the [Pagination](#pagination) section for details.

- **Get a Chat**

  ```bash
  curl http://localhost:3000/applications/{application_token}/chats/{chat_number}
  ```

#### Messages

- **Create a Message** (via Go writer for high performance)

  ```bash
  curl -X POST http://localhost:8080/applications/{application_token}/chats/{chat_number}/messages \
       -H "Content-Type: application/json" \
       -d '{"body":"This is my first message!"}'
  ```

  _Response (`202 Accepted`):_
  ```json
  {
    "number": 1
  }
  ```

- **List Messages in a Chat**

  ```bash
  curl http://localhost:3000/applications/{application_token}/chats/{chat_number}/messages
  ```
  This endpoint is paginated. See the [Pagination](#pagination) section for details.

- **Get a Message**

  ```bash
  curl http://localhost:3000/applications/{application_token}/chats/{chat_number}/messages/{message_number}
  ```

- **Update a Message**

  ```bash
  curl -X PUT http://localhost:3000/applications/{application_token}/chats/{chat_number}/messages/{message_number} \
       -H "Content-Type: application/json" \
       -d '{"body":"This is the updated message."}'
  ```

- **Search Messages**

  ```bash
  curl "http://localhost:3000/applications/{application_token}/chats/{chat_number}/messages/search?q=first"
  ```

  _Response:_
  ```json
  [
    {
      "number": 1,
      "body": "This is my first message!",
      "created_at": "...",
      "updated_at": "..."
    }
  ]
  ```

## Database

### Schema

The database schema is designed for performance and data integrity.

- **`applications`**
  - `id` (PK)
  - `name` (string, not null)
  - `token` (string, not null, unique)
  - `chats_count` (integer, default 0)

- **`chats`**
  - `id` (PK)
  - `application_id` (FK, not null)
  - `number` (integer, not null)
  - `messages_count` (integer, default 0)

- **`messages`**
  - `id` (PK)
  - `chat_id` (FK, not null)
  - `number` (integer, not null)
  - `body` (text, not null)

### Indexes

Appropriate indexes are in place to optimize queries.

- `index_applications_on_token` (unique): For fast application lookups by token.
- `index_chats_on_application_id_and_number` (unique): For fast chat lookups and to enforce that chat numbers are unique per application.
- `index_messages_on_chat_id_and_number` (unique): For fast message lookups and to enforce that message numbers are unique per chat.
- `index_messages_on_created_at`: To optimize sorting messages by creation time.

## Concurrency and Queuing

### Atomic Numbering

To ensure that chat and message numbers are unique and sequential even under heavy concurrent load, we use Redis's atomic `INCR` command.

- For a new chat, the Go service calls `INCR application:{application_id}:next_chat_number`.
- For a new message, it calls `INCR chat:{chat_id}:next_message_number`.

This operation is atomic, meaning Redis guarantees that even if thousands of requests come in at the same time, each one will get a unique, incremented number.

### Background Processing with Sidekiq

Sidekiq, backed by Redis, is used to manage background jobs. The Go writer enqueues jobs, and Rails/Sidekiq workers process them. This decouples the request-response cycle from slower operations like database writes.

The main workers are:
- `CreateChatWorker`: Creates a new chat record in the database.
- `CreateMessageWorker`: Creates a new message record and indexes it in Elasticsearch.
- `AppCountsSyncWorker` & `ChatCountsSyncWorker`: Periodically update the cached counts.

You can monitor the jobs in the Sidekiq dashboard at `http://localhost:3000/sidekiq`.

### Count Caching

The `chats_count` and `messages_count` columns are not updated in real-time to avoid database contention. Instead, they are updated by background workers. A Rake task (`counts:sync`) is also available to force a sync, which is scheduled to run periodically via a cron job each 15 minutes to ensure the counts do not lag too far behind.

## Testing

### Unit and Integration Tests (RSpec)

To run the RSpec test suite for the Rails API, ensure the containers are running in the background using the `-d` option: 
```bash
docker-compose up -d
```
and then run the following command:

```bash
docker-compose run api bundle exec rspec
```

This will set up the test database and run all the specs in the `spec` directory.

### Unit Tests (Go)

To run the unit tests for the Go writer service, navigate to the `cmd/server` directory (`cd cmd/server`) and use the following commands:

```bash
go mod tidy
go test
```

To get more detailed (vebose) output, run `go test -v`.
### End-to-End (E2E) Tests

The project includes E2E tests that validate the entire flow, from the Go writer to the Rails API and the database.

1.  Ensure the full stack is running:
    ```bash
    docker-compose up -d
    ```
2.  Execute the E2E tests:
    ```bash
    docker-compose exec api bundle exec rspec spec/e2e
    ```

## Code Style

This project uses RuboCop to enforce a consistent Ruby code style and guidelines.

To run RuboCop and check for offenses from within the Docker environment, navigate to the `api` directory (`cd api`) and use the following command:

```bash
bundle exec rubocop
```

Many offenses can be automatically corrected by using the `-A` flag:

```bash
bundle exec rubocop -A
```

## Performance & Load Testing

### JMeter Test Plan

The project includes a JMeter test plan (`JMeter_TestPlan.jmx`) designed to simulate a high-concurrency load. The test plan simulates 1,000 concurrent users over a one-hour period, with a 30-second ramp-up time.

The test flow is as follows:
1.  Create one application.
2.  In a loop, each user:
    a. Creates a chat.
    b. Polls the API until the chat is found (confirming it has been persisted).
    c. Creates a message in that chat.

To run the test, you can open the `JMeter_TestPlan.jmx` file in JMeter and execute it. You will need to pass the application token as a property.

### JMeter Test Results

Here is a summary of the results from a sample test run, demonstrating the high performance of the write endpoints:

| Request            | Sample Count | Error % | Throughput (req/sec) | Avg. Response Time (ms) |
| ------------------ | ------------ | ------- | -------------------- | ----------------------- |
| **Create Chat**    | 875          | 0.0%    | 14.58                | 3.50                    |
| **Create Message** | 836          | 0.0%    | 14.05                | 4.63                    |
| **Poll for Chat**  | 1364         | 0.0%    | 22.28                | 1145.81                 |
| **Total**          | **3076**     | **0.0%**| **49.07**            | **510.39**              |

These results show extremely fast response times for chat and message creation, validating the effectiveness of the Go writer and asynchronous architecture. The longer time for "Poll for Chat" is expected, as it includes the time waiting for the background job to complete.

### Sidekiq Metrics under Load

The following image shows the Sidekiq dashboard during a load test, processing thousands of jobs with high efficiency.

![Sidekiq Metrics](Sidekiq_Metrics.png)

## Known Limitations & Future Improvements

- **Security**: The current setup is for development. For production, API rate limiting, authentication, and authorization should be implemented. The Sidekiq dashboard should also be secured.
- **Configuration**: Credentials and other sensitive information should be managed through a secure secret management system (e.g., Vault, AWS Secrets Manager) instead of environment variables.
- **Go Writer Robustness**: The Go writer could be made more robust with more comprehensive error handling and logging.
- **Count Synchronization**: The count synchronization could be made more real-time using Redis counters and a less frequent database sync, or by using database triggers if the performance impact is acceptable.
- **API Versioning**: For a production system, the API should be versioned (e.g., `/api/v1/...`) to allow for future changes without breaking client integrations.