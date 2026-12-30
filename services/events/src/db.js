// The only file that talks to Postgres.
//
// TODO: Connect using settings from environment variables.
// TODO: Save an event using a parameterized query, never string-built SQL.
// TODO: Ignore an event ID that was already saved, so retries aren't counted twice.
// TODO: Provide a simple connection check for GET /health.
