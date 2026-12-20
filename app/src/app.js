// A tiny in-memory "tasks" API. Kept small on purpose: the point of this
// project is the pipeline around it, not the app itself.
const crypto = require("node:crypto");
const express = require("express");
const helmet = require("helmet");

function createApp() {
  // CSRF protection (csurf) is not needed: this is a JSON API with no cookies or
  // sessions, so a browser can't be tricked into sending authenticated requests.
  // nosemgrep: express-check-csurf-middleware-usage
  const app = express();
  const tasks = new Map();

  app.disable("x-powered-by");          // don't advertise the framework
  app.use(helmet());                    // secure HTTP headers (CSP, HSTS, ...)
  app.use(express.json({ limit: "10kb" })); // reject huge bodies

  app.get("/healthz", (_req, res) => res.json({ status: "ok" }));

  app.get("/api/tasks", (_req, res) => res.json([...tasks.values()]));

  app.post("/api/tasks", (req, res) => {
    const title = typeof req.body?.title === "string" ? req.body.title.trim() : "";
    if (!title || title.length > 200) {
      return res.status(400).json({ error: "title must be a non-empty string up to 200 characters" });
    }
    const task = { id: crypto.randomUUID(), title, done: false };
    tasks.set(task.id, task);
    res.status(201).json(task);
  });

  app.patch("/api/tasks/:id", (req, res) => {
    const task = tasks.get(req.params.id);
    if (!task) return res.status(404).json({ error: "not found" });
    if (typeof req.body?.done !== "boolean") {
      return res.status(400).json({ error: "done must be true or false" });
    }
    task.done = req.body.done;
    res.json(task);
  });

  app.delete("/api/tasks/:id", (req, res) => {
    if (!tasks.delete(req.params.id)) return res.status(404).json({ error: "not found" });
    res.status(204).end();
  });

  // Generic error handler: never leak stack traces to clients.
  app.use((err, _req, res, _next) => {
    const status = err.status || 500;
    res.status(status).json({ error: status === 500 ? "internal error" : err.message });
  });

  return app;
}

module.exports = { createApp };
