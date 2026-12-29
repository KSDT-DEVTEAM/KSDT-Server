const http = require("node:http");

const port = Number(process.env.PORT || 8080);

http.createServer((request, response) => {
  // Not new URL(): it throws on request targets such as "//", which would stop the process.
  const path = request.url.split("?", 1)[0];
  if (request.method === "GET" && path === "/health") {
    response.writeHead(200, { "content-type": "application/json" });
    response.end(JSON.stringify({ status: "ok" }));
    return;
  }

  response.writeHead(404, { "content-type": "application/json" });
  response.end(JSON.stringify({ error: "not_found" }));
}).listen(port, "0.0.0.0", () => {
  console.log(`Health service listening on ${port}`);
});
