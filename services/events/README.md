# Events service

Records listening activity from the website (plays, pauses, listening time). These are not station events like concerts.

**Status: skeleton only.** The files describe what to build. Nothing runs yet, and the service is not in Compose or Caddy.

**Owner:** TBD

## How it works

Website -> Caddy -> `server.js` -> `validate.js` -> `db.js` -> Postgres

## Routes

| Route | Purpose |
| --- | --- |
| `POST /events` | Check one event and save it |
| `GET /health` | Report whether the service can reach its database |

## Files

| File | Job |
| --- | --- |
| `src/server.js` | Receive requests and send responses |
| `src/validate.js` | Decide whether an event is valid |
| `src/db.js` | Talk to Postgres |
| `test/events.test.js` | Test the behavior above |
| `Dockerfile` | Package the service as a container |
| `/db/events/migrations/` | Create and change the database tables |

## To do

- [ ] Agree on event names and fields with the website team
- [ ] Write the first migration
- [ ] Get one event type working from request to database
- [ ] Add `package.json` with an `npm test` command
- [ ] Write the Dockerfile
- [ ] Add the service, its database and its login to both Compose files
- [ ] Add a route in the local and production Caddyfiles
- [ ] Allow requests only from our site and preview URLs, and add size and rate limits
- [ ] Document environment variables here and in `.env.example`
